package handlers

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"math/rand"
	"net/http"
	"strconv"
	"strings"
	"sync/atomic"
	"time"

	"github.com/DataDog/datadog-go/v5/statsd"
	"github.com/datadog/sample-app-go/internal/genai"
	"github.com/datadog/sample-app-go/internal/models"
	"github.com/datadog/sample-app-go/internal/store"
	"github.com/go-chi/chi/v5"
	httptrace "gopkg.in/DataDog/dd-trace-go.v1/contrib/net/http"
	"gopkg.in/DataDog/dd-trace-go.v1/ddtrace/tracer"
)

type Handlers struct {
	Store         *store.Store
	Statsd        *statsd.Client
	Role          string
	DownstreamURL string
	HTTPClient    *http.Client
	// GenAI is non-nil only for the role that makes mock LLM calls (the "ai" role).
	GenAI   *genai.Client
	Counter int64
}

type chainPayload struct {
	OrderID string   `json:"orderId"`
	Hops    []string `json:"hops"`
}

type chainResult struct {
	OrderID    string       `json:"orderId"`
	Service    string       `json:"service"`
	Hops       []string     `json:"hops"`
	Downstream *chainResult `json:"downstream,omitempty"`
}

// Config carries everything Handlers needs, so adding a dependency does not grow a
// positional argument list.
type Config struct {
	Store         *store.Store
	Statsd        *statsd.Client
	Role          string
	DownstreamURL string
	GenAI         *genai.Client
}

func New(cfg Config) *Handlers {
	return &Handlers{
		Store:         cfg.Store,
		Statsd:        cfg.Statsd,
		Role:          cfg.Role,
		DownstreamURL: strings.TrimRight(cfg.DownstreamURL, "/"),
		GenAI:         cfg.GenAI,
		HTTPClient: httptrace.WrapClient(&http.Client{
			Timeout: 3 * time.Second,
		}),
	}
}

func (h *Handlers) Health(w http.ResponseWriter, r *http.Request) {
	h.incr("health.checks", nil)
	slog.Debug("Health check endpoint called")
	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(map[string]any{
		"status":    "UP",
		"timestamp": time.Now().UTC().Format(time.RFC3339),
		"service":   "datadog-sample-app",
	})
}

func (h *Handlers) Ready(w http.ResponseWriter, r *http.Request) {
	h.incr("health.ready", nil)
	slog.Debug("Readiness check endpoint called")
	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(map[string]string{"status": "READY"})
}

func (h *Handlers) Live(w http.ResponseWriter, r *http.Request) {
	h.incr("health.live", nil)
	slog.Debug("Liveness check endpoint called")
	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(map[string]string{"status": "ALIVE"})
}

func (h *Handlers) GetUsers(w http.ResponseWriter, r *http.Request) {
	h.incr("users.requests", []string{"operation:list"})
	slog.Info("Fetching all users")
	users := h.Store.GetAllUsers()
	writeJSON(w, users)
}

func (h *Handlers) GetUser(w http.ResponseWriter, r *http.Request) {
	h.incr("users.requests", []string{"operation:get"})
	id, _ := strconv.ParseInt(chi.URLParam(r, "id"), 10, 64)
	slog.Info("Fetching user", "id", id)
	u := h.Store.GetUserByID(id)
	if u == nil {
		w.WriteHeader(http.StatusNotFound)
		return
	}
	writeJSON(w, u)
}

func (h *Handlers) CreateUser(w http.ResponseWriter, r *http.Request) {
	h.incr("users.requests", []string{"operation:create"})
	var u models.User
	if err := json.NewDecoder(r.Body).Decode(&u); err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}
	slog.Info("Creating new user", "name", u.Name)
	created := h.Store.CreateUser(&u)
	w.WriteHeader(http.StatusCreated)
	writeJSON(w, created)
}

func (h *Handlers) UpdateUser(w http.ResponseWriter, r *http.Request) {
	h.incr("users.requests", []string{"operation:update"})
	id, _ := strconv.ParseInt(chi.URLParam(r, "id"), 10, 64)
	var u models.User
	if err := json.NewDecoder(r.Body).Decode(&u); err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}
	slog.Info("Updating user", "id", id)
	updated := h.Store.UpdateUser(id, &u)
	if updated == nil {
		w.WriteHeader(http.StatusNotFound)
		return
	}
	writeJSON(w, updated)
}

func (h *Handlers) DeleteUser(w http.ResponseWriter, r *http.Request) {
	h.incr("users.requests", []string{"operation:delete"})
	id, _ := strconv.ParseInt(chi.URLParam(r, "id"), 10, 64)
	slog.Info("Deleting user", "id", id)
	if !h.Store.DeleteUser(id) {
		w.WriteHeader(http.StatusNotFound)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (h *Handlers) GetProducts(w http.ResponseWriter, r *http.Request) {
	h.incr("products.requests", []string{"operation:list"})
	slog.Info("Fetching all products")
	products := h.Store.GetAllProducts()
	for _, p := range products {
		h.gauge("products.stock_level", float64(p.Stock), []string{"product:" + p.Name})
	}
	writeJSON(w, products)
}

func (h *Handlers) GetProduct(w http.ResponseWriter, r *http.Request) {
	h.incr("products.requests", []string{"operation:get"})
	id, _ := strconv.ParseInt(chi.URLParam(r, "id"), 10, 64)
	slog.Info("Fetching product", "id", id)
	p := h.Store.GetProductByID(id)
	if p == nil {
		w.WriteHeader(http.StatusNotFound)
		return
	}
	writeJSON(w, p)
}

func (h *Handlers) CreateProduct(w http.ResponseWriter, r *http.Request) {
	h.incr("products.requests", []string{"operation:create"})
	var p models.Product
	if err := json.NewDecoder(r.Body).Decode(&p); err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}
	slog.Info("Creating new product", "name", p.Name)
	created := h.Store.CreateProduct(&p)
	w.WriteHeader(http.StatusCreated)
	writeJSON(w, created)
}

func (h *Handlers) SearchProducts(w http.ResponseWriter, r *http.Request) {
	h.incr("products.requests", []string{"operation:search"})
	query := r.URL.Query().Get("query")
	slog.Info("Searching products", "query", query)
	products := h.Store.SearchProducts(query)
	writeJSON(w, products)
}

func (h *Handlers) GetOrders(w http.ResponseWriter, r *http.Request) {
	h.incr("orders.requests", []string{"operation:list"})
	slog.Info("Fetching all orders")
	orders := h.Store.GetAllOrders()
	writeJSON(w, orders)
}

func (h *Handlers) GetOrder(w http.ResponseWriter, r *http.Request) {
	h.incr("orders.requests", []string{"operation:get"})
	id, _ := strconv.ParseInt(chi.URLParam(r, "id"), 10, 64)
	slog.Info("Fetching order", "id", id)
	o := h.Store.GetOrderByID(id)
	if o == nil {
		w.WriteHeader(http.StatusNotFound)
		return
	}
	writeJSON(w, o)
}

func (h *Handlers) CreateOrder(w http.ResponseWriter, r *http.Request) {
	h.incr("orders.requests", []string{"operation:create"})
	var o models.Order
	if err := json.NewDecoder(r.Body).Decode(&o); err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}
	slog.Info("Creating new order", "userId", o.UserID)
	created := h.Store.CreateOrder(&o)
	h.histogram("orders.value", created.TotalAmount, []string{"status:" + created.Status})
	w.WriteHeader(http.StatusCreated)
	writeJSON(w, created)
}

func (h *Handlers) UpdateOrderStatus(w http.ResponseWriter, r *http.Request) {
	h.incr("orders.requests", []string{"operation:update_status"})
	id, _ := strconv.ParseInt(chi.URLParam(r, "id"), 10, 64)
	status := r.URL.Query().Get("status")
	slog.Info("Updating order status", "id", id, "status", status)
	updated := h.Store.UpdateOrderStatus(id, status)
	if updated == nil {
		w.WriteHeader(http.StatusNotFound)
		return
	}
	writeJSON(w, updated)
}

func (h *Handlers) Checkout(w http.ResponseWriter, r *http.Request) {
	result, err := h.processChain(r.Context(), chainPayload{
		OrderID: fmt.Sprintf("order-%d", time.Now().UnixNano()),
	})
	if err != nil {
		slog.Error("Checkout chain failed", "role", h.Role, "err", err)
		http.Error(w, err.Error(), http.StatusBadGateway)
		return
	}
	writeJSON(w, result)
}

func (h *Handlers) ProcessStep(w http.ResponseWriter, r *http.Request) {
	var payload chainPayload
	if err := json.NewDecoder(r.Body).Decode(&payload); err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}

	result, err := h.processChain(r.Context(), payload)
	if err != nil {
		slog.Error("Service chain failed", "role", h.Role, "err", err)
		http.Error(w, err.Error(), http.StatusBadGateway)
		return
	}
	writeJSON(w, result)
}

func (h *Handlers) processChain(ctx context.Context, payload chainPayload) (chainResult, error) {
	span, ctx := tracer.StartSpanFromContext(ctx, "checkout."+h.Role)
	defer span.Finish()

	span.SetTag("service.role", h.Role)
	span.SetTag("downstream.url", h.DownstreamURL)

	payload.Hops = append(payload.Hops, h.Role)
	h.incr("checkout.hops", []string{"role:" + h.Role})
	h.gauge("checkout.hop_count", float64(len(payload.Hops)), []string{"role:" + h.Role})

	// Add small, visible work per service so the distributed trace has useful timing.
	time.Sleep(time.Duration(20+rand.Intn(40)) * time.Millisecond)

	h.callGenAI(ctx, span, payload.OrderID)

	result := chainResult{
		OrderID: payload.OrderID,
		Service: h.Role,
		Hops:    payload.Hops,
	}
	if h.DownstreamURL == "" {
		setSpanStatusCode(span, http.StatusOK)
		return result, nil
	}

	downstream, err := h.callDownstream(ctx, payload)
	if err != nil {
		span.SetTag("error", err)
		setSpanStatusCode(span, http.StatusBadGateway)
		h.incr("checkout.errors", []string{"role:" + h.Role})
		return result, err
	}
	result.Downstream = &downstream
	result.Hops = downstream.Hops
	setSpanStatusCode(span, http.StatusOK)
	return result, nil
}

// callGenAI issues the mock LLM call on the role configured for it, tagging the enclosing
// chain span and emitting DogStatsD metrics. It is a no-op elsewhere, and never fails the
// chain: the LLM is treated as a best-effort enrichment.
func (h *Handlers) callGenAI(ctx context.Context, span tracer.Span, orderID string) {
	if h.GenAI == nil {
		return
	}

	res := h.GenAI.Summarize(ctx, orderID)

	// Deliberately not gen_ai.* tags: those belong on the dedicated "chat <model>" child
	// span, and setting them here would make groundcover classify this chain span as a
	// GenAI call in its own right.
	span.SetTag("llm.model", res.Model)
	span.SetTag("llm.tokens.input", res.InputTokens)
	span.SetTag("llm.tokens.output", res.OutputTokens)
	span.SetTag("llm.status", res.Status)

	tags := []string{"model:" + res.Model, "status:" + res.Status, "role:" + h.Role}
	h.incr("genai.calls", tags)
	h.histogram("genai.tokens.input", float64(res.InputTokens), tags)
	h.histogram("genai.tokens.output", float64(res.OutputTokens), tags)
	h.histogram("genai.latency_ms", float64(res.Latency.Milliseconds()), tags)

	slog.Info("mock LLM call complete",
		"model", res.Model,
		"status", res.Status,
		"provider_status", res.ProviderCode,
		"input_tokens", res.InputTokens,
		"output_tokens", res.OutputTokens,
		"latency_ms", res.Latency.Milliseconds(),
	)
}

func (h *Handlers) callDownstream(ctx context.Context, payload chainPayload) (chainResult, error) {
	body, err := json.Marshal(payload)
	if err != nil {
		return chainResult{}, err
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, h.DownstreamURL+"/internal/process", bytes.NewReader(body))
	if err != nil {
		return chainResult{}, err
	}
	req.Header.Set("Content-Type", "application/json")

	resp, err := h.HTTPClient.Do(req)
	if err != nil {
		return chainResult{}, err
	}
	defer resp.Body.Close()

	if resp.StatusCode >= http.StatusBadRequest {
		return chainResult{}, fmt.Errorf("downstream %s returned %s", h.DownstreamURL, resp.Status)
	}

	var result chainResult
	if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
		return chainResult{}, err
	}
	return result, nil
}

func (h *Handlers) MetricsDemo(w http.ResponseWriter, r *http.Request) {
	if span, ok := tracer.SpanFromContext(r.Context()); ok {
		span.SetTag("resource.name", "metrics.demo")
	}
	slog.Info("Demo metrics endpoint called")
	counter := atomic.AddInt64(&h.Counter, 1)
	randomValue := rand.Intn(100)
	h.incr("metrics.demo.requests", nil)
	h.gauge("metrics.demo.random_value", float64(randomValue), nil)
	writeJSON(w, map[string]any{
		"message":     "Metrics demo endpoint",
		"counter":     counter,
		"randomValue": randomValue,
	})
}

func (h *Handlers) MetricsCustom(w http.ResponseWriter, r *http.Request) {
	if span, ok := tracer.SpanFromContext(r.Context()); ok {
		span.SetTag("resource.name", "metrics.custom")
	}
	name := r.URL.Query().Get("name")
	valStr := r.URL.Query().Get("value")
	if valStr == "" {
		valStr = "1"
	}
	value, _ := strconv.ParseFloat(valStr, 64)
	slog.Info("Custom metric", "name", name, "value", value)
	atomic.AddInt64(&h.Counter, 1)
	h.incr("metrics.custom.requests", nil)
	h.gauge("metrics.custom.value", value, []string{"metric_name:" + name})
	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(map[string]string{
		"status": "Metric recorded",
		"name":   name,
		"value":  strconv.FormatFloat(value, 'f', -1, 64),
	})
}

func writeJSON(w http.ResponseWriter, v any) {
	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(v)
}

func (h *Handlers) incr(name string, tags []string) {
	if h.Statsd == nil {
		return
	}
	h.Statsd.Incr(name, tags, 1)
}

func (h *Handlers) gauge(name string, value float64, tags []string) {
	if h.Statsd == nil {
		return
	}
	h.Statsd.Gauge(name, value, tags, 1)
}

func (h *Handlers) histogram(name string, value float64, tags []string) {
	if h.Statsd == nil {
		return
	}
	h.Statsd.Histogram(name, value, tags, 1)
}

func setSpanStatusCode(span tracer.Span, statusCode int) {
	if statusCode >= http.StatusBadRequest {
		span.SetTag("status_code", "Error")
	} else {
		span.SetTag("status_code", "Ok")
	}
	span.SetTag("http.status_code", statusCode)
	span.SetTag("http_status_code", statusCode)
	span.SetTag("http.response.status_code", statusCode)
}
