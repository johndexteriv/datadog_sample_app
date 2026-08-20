package main

import (
	"log/slog"
	"net"
	"net/http"
	"os"

	"github.com/DataDog/datadog-go/v5/statsd"
	"github.com/datadog/sample-app-go/internal/genai"
	"github.com/datadog/sample-app-go/internal/handlers"
	"github.com/datadog/sample-app-go/internal/server"
	"github.com/datadog/sample-app-go/internal/store"
	"gopkg.in/DataDog/dd-trace-go.v1/ddtrace/tracer"
)

func main() {
	serviceName := getEnv("DD_SERVICE", "datadog-sample-app")
	env := getEnv("DD_ENV", "dev")
	version := getEnv("DD_VERSION", "1.0.0")

	tracer.Start(
		tracer.WithService(serviceName),
		tracer.WithEnv(env),
		tracer.WithServiceVersion(version),
	)
	defer tracer.Stop()

	statsdClient, err := statsd.New(
		net.JoinHostPort(getEnv("DD_AGENT_HOST", "127.0.0.1"), getEnv("DD_DOGSTATSD_PORT", "8125")),
		statsd.WithNamespace("datadog_sample_app."),
		statsd.WithTags([]string{
			"service:" + serviceName,
			"env:" + env,
			"version:" + version,
		}),
	)
	if err != nil {
		slog.Warn("DogStatsD client disabled", "err", err)
	}
	if statsdClient != nil {
		defer statsdClient.Close()
	}

	// Mock GenAI calls are enabled per-role, so only the "ai" service makes the outbound
	// provider call.
	var genaiClient *genai.Client
	if getEnv("GENAI_ENABLED", "false") == "true" {
		genaiClient = genai.New(
			getEnv("GENAI_URL", genai.DefaultURL),
			getEnv("GENAI_MODEL", genai.DefaultModels),
			getEnv("GENAI_API_KEY", "sk-fake-not-a-real-key"),
		)
		slog.Info("mock GenAI calls enabled", "url", genaiClient.URL, "models", genaiClient.Models)
	}

	st := store.New()
	h := handlers.New(handlers.Config{
		Store:         st,
		Statsd:        statsdClient,
		Role:          getEnv("APP_ROLE", "frontend"),
		DownstreamURL: getEnv("DOWNSTREAM_URL", ""),
		GenAI:         genaiClient,
	})
	srv := server.New(h, serviceName, statsdClient)

	port := getEnv("PORT", "8080")
	if p := os.Getenv("SERVER_PORT"); p != "" {
		port = p
	}
	addr := ":" + port
	slog.Info("Starting server", "addr", addr, "service", serviceName)
	if err := http.ListenAndServe(addr, srv); err != nil {
		slog.Error("Server failed", "err", err)
		os.Exit(1)
	}
}

func getEnv(key, def string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return def
}
