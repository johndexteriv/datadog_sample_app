// Package genai makes mock GenAI/LLM calls so groundcover's AI Observability view has
// data to show, without a real API key or any spend.
//
// Two complementary things happen on every Summarize call:
//
//  1. A real HTTPS POST to api.openai.com/v1/chat/completions carrying a deliberately
//     bogus key. It returns 401, but groundcover's eBPF sensor still classifies it as a
//     gen_ai span (detection is hostname+path gated, so the real host is required) and
//     extracts provider, model, and the prompt from the request body. This exercises the
//     zero-instrumentation path.
//
//  2. A Datadog span carrying the full gen_ai.* semantic conventions, including the token
//     counts and completion text that a 401 response can never provide. groundcover
//     classifies this as gen_ai too, and it reaches the sensor over the Datadog Agent's
//     existing dual-ship, so it lands in the same trace as the checkout chain.
//
// Why Datadog rather than OTLP: the sensor accepts direct OTLP on :4318 and acknowledges
// it with HTTP 200, but in this deployment those spans are silently dropped and never
// become queryable — verified with both SDK spans and a hand-crafted probe payload. The
// Datadog dual-ship path is what actually works here, and it has the side benefit of
// keeping the gen_ai span in the same trace as the surrounding chain for free.
//
// Duplicate spans across the two paths are expected; only this span carries token counts,
// since the 401 response has no usage block to parse.
package genai

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"math/rand"
	"net/http"
	"strings"
	"time"

	httptrace "gopkg.in/DataDog/dd-trace-go.v1/contrib/net/http"
	"gopkg.in/DataDog/dd-trace-go.v1/ddtrace/ext"
	"gopkg.in/DataDog/dd-trace-go.v1/ddtrace/tracer"
)

const (
	// DefaultURL must be the real provider host: groundcover's eBPF GenAI detection is
	// hostname-gated, so a self-hosted mock would only ever surface as a plain HTTP span.
	DefaultURL = "https://api.openai.com/v1/chat/completions"

	// DefaultModels are all present in the LiteLLM pricing table that groundcover uses for
	// cost enrichment, so gc.llm_cost.* resolves instead of reporting "unpriced".
	DefaultModels = "gpt-4o-mini,gpt-4o,gpt-4-turbo"

	systemInstructions = "You are a risk analyst. Answer with a one-line verdict."
)

// Client issues the mock LLM calls for a single service role.
type Client struct {
	HTTPClient *http.Client
	URL        string
	Models     []string
	APIKey     string
}

// Result reports what happened, for span tags and metrics on the caller's side.
type Result struct {
	Model        string
	InputTokens  int
	OutputTokens int
	Latency      time.Duration
	Status       string // "ok" or "error"
	ProviderCode int    // HTTP status actually returned by the provider (401 with a bogus key)
}

// New builds a Client. The HTTP client is deliberately separate from the one used for the
// service-chain hop: that one has a 3s timeout tuned for in-cluster calls, whereas this
// crosses the internet. It is still wrapped with httptrace so the outbound call carries
// trace headers, which the sensor reads off the decrypted request to correlate the eBPF
// span with this trace.
func New(url, models, apiKey string) *Client {
	if url == "" {
		url = DefaultURL
	}
	if models == "" {
		models = DefaultModels
	}
	var list []string
	for _, m := range strings.Split(models, ",") {
		if m = strings.TrimSpace(m); m != "" {
			list = append(list, m)
		}
	}
	if len(list) == 0 {
		list = []string{"gpt-4o-mini"}
	}
	return &Client{
		HTTPClient: httptrace.WrapClient(&http.Client{Timeout: 10 * time.Second}),
		URL:        url,
		Models:     list,
		APIKey:     apiKey,
	}
}

type chatRequest struct {
	Model       string        `json:"model"`
	Messages    []chatMessage `json:"messages"`
	MaxTokens   int           `json:"max_tokens"`
	Temperature float64       `json:"temperature"`
	Stream      bool          `json:"stream"`
}

type chatMessage struct {
	Role    string `json:"role"`
	Content string `json:"content"`
}

// Summarize performs one mock LLM round trip. It never returns an error: a failure to reach
// the provider must not break the checkout chain, so problems are recorded on the span and
// reflected in the Result instead.
func (c *Client) Summarize(ctx context.Context, orderID string) Result {
	model := c.Models[rand.Intn(len(c.Models))]
	prompt := fmt.Sprintf(
		"Summarize fraud risk for order %s and recommend approve or review.", orderID)

	res := Result{Model: model, Status: "ok"}

	// Simulated-but-plausible usage. Input tracks the real prompt length (~4 chars/token);
	// output varies so the UI shows a realistic distribution rather than a flat line.
	res.InputTokens = (len(prompt)+len(systemInstructions))/4 + 8
	res.OutputTokens = 40 + rand.Intn(80)

	completion := completions[rand.Intn(len(completions))]

	// The operation name becomes span_name in groundcover, so "chat <model>" matches what
	// the eBPF path produces and both spans render identically in the AI view.
	span, ctx := tracer.StartSpanFromContext(ctx, "chat "+model,
		tracer.ResourceName("chat "+model),
		tracer.SpanType(ext.SpanTypeHTTP),
		tracer.Tag(ext.SpanKind, ext.SpanKindClient),
	)
	defer span.Finish()

	start := time.Now()
	providerCode, providerErr := c.callProvider(ctx, model, prompt)
	res.Latency = time.Since(start)
	res.ProviderCode = providerCode

	// One call in eight is reported as a rate-limit failure so error-rate and
	// error-attribution panels in the AI view have something to show.
	simulatedError := rand.Intn(8) == 0
	if simulatedError {
		res.Status = "error"
		res.OutputTokens = 0
	}

	// Required for groundcover to classify the span as gen_ai and to price it.
	span.SetTag("gen_ai.operation.name", "chat")
	span.SetTag("gen_ai.provider.name", "openai")
	span.SetTag("gen_ai.request.model", model)
	// Era-1 convention alias; groundcover normalizes across convention generations.
	span.SetTag("gen_ai.system", "openai")

	span.SetTag("gen_ai.response.model", model)
	span.SetTag("gen_ai.response.id", "chatcmpl-mock-"+orderID)
	span.SetTag("gen_ai.usage.input_tokens", res.InputTokens)
	span.SetTag("gen_ai.usage.output_tokens", res.OutputTokens)
	span.SetTag("gen_ai.conversation.id", orderID)
	span.SetTag("gen_ai.system_instructions", systemInstructions)
	span.SetTag("gen_ai.input.messages", inputMessages(prompt))
	span.SetTag("gen_ai.request.temperature", 0.2)
	span.SetTag("gen_ai.request.max_tokens", 256)
	span.SetTag("gen_ai.request.stream", false)
	span.SetTag("server.address", "api.openai.com")
	span.SetTag("server.port", 443)
	// Provider status from the real (bogus-key) call, kept distinct from the synthetic
	// outcome above so the mock stays auditable.
	span.SetTag("mock.provider.status_code", providerCode)
	span.SetTag("mock.synthetic_usage", true)

	if providerErr != nil {
		span.SetTag("mock.provider.error", providerErr.Error())
	}

	if simulatedError {
		span.SetTag("error.type", "rate_limit_error")
		span.SetTag("gen_ai.error.code", "rate_limit_exceeded")
		span.SetTag("gen_ai.error.message", "Rate limit reached for requests")
		span.SetTag("gen_ai.response.finish_reasons", "error")
		span.SetTag(ext.Error, fmt.Errorf("rate_limit_exceeded"))
		return res
	}

	span.SetTag("gen_ai.output.messages", outputMessages(completion))
	span.SetTag("gen_ai.response.finish_reasons", "stop")
	return res
}

// callProvider makes the real request. A bogus key means this reliably 401s, which is the
// point: the request body still reaches OpenAI's edge, so the sensor sees and parses it.
func (c *Client) callProvider(ctx context.Context, model, prompt string) (int, error) {
	body, err := json.Marshal(chatRequest{
		Model: model,
		Messages: []chatMessage{
			{Role: "system", Content: systemInstructions},
			{Role: "user", Content: prompt},
		},
		MaxTokens:   256,
		Temperature: 0.2,
	})
	if err != nil {
		return 0, err
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, c.URL, bytes.NewReader(body))
	if err != nil {
		return 0, err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer "+c.APIKey)

	resp, err := c.HTTPClient.Do(req)
	if err != nil {
		slog.Warn("mock LLM call failed", "err", err, "model", model)
		return 0, err
	}
	defer resp.Body.Close()
	// Drain so the sensor observes a complete response and the connection can be reused.
	io.Copy(io.Discard, resp.Body)
	return resp.StatusCode, nil
}

// inputMessages / outputMessages emit the role+parts JSON shape groundcover expects for
// prompt and completion rendering.
func inputMessages(prompt string) string {
	return mustJSON([]map[string]any{
		{"role": "system", "parts": []map[string]string{{"type": "text", "content": systemInstructions}}},
		{"role": "user", "parts": []map[string]string{{"type": "text", "content": prompt}}},
	})
}

func outputMessages(completion string) string {
	return mustJSON([]map[string]any{{
		"role":          "assistant",
		"parts":         []map[string]string{{"type": "text", "content": completion}},
		"finish_reason": "stop",
	}})
}

func mustJSON(v any) string {
	b, err := json.Marshal(v)
	if err != nil {
		return ""
	}
	return string(b)
}

var completions = []string{
	"Approve. Risk score 0.12 — billing and shipping addresses match, no velocity anomalies.",
	"Review. Risk score 0.63 — new device fingerprint and a mismatched billing country.",
	"Approve. Risk score 0.08 — returning customer with six prior settled orders.",
	"Review. Risk score 0.71 — four card attempts in two minutes suggests card testing.",
	"Approve. Risk score 0.21 — elevated basket value but consistent with account history.",
}
