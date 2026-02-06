package main

import (
	"fmt"
	"log/slog"
	"net/http"
	"os"

	"github.com/DataDog/datadog-go/v5/statsd"
	"github.com/datadog/sample-app-go/internal/handlers"
	"github.com/datadog/sample-app-go/internal/server"
	"github.com/datadog/sample-app-go/internal/store"
	"gopkg.in/DataDog/dd-trace-go.v1/ddtrace/tracer"
)

func main() {
	// Datadog tracer (sends to agent; agent dual-ships to Groundcover via k8s config)
	service := getEnv("DD_SERVICE", "datadog-sample-app")
	env := getEnv("DD_ENV", "production")
	version := getEnv("DD_VERSION", "1.0.0")
	tracer.Start(
		tracer.WithService(service),
		tracer.WithEnv(env),
		tracer.WithServiceVersion(version),
		tracer.WithAnalytics(true),
		tracer.WithLogStartup(false),
	)
	defer tracer.Stop()

	// DogStatsD for metrics (agent receives and dual-ships to Datadog + Groundcover)
	agentHost := getEnv("DD_AGENT_HOST", "localhost")
	statsdPort := getEnv("DD_DOGSTATSD_PORT", "8125")
	statsdAddr := fmt.Sprintf("%s:%s", agentHost, statsdPort)
	statsdClient, err := statsd.New(statsdAddr,
		statsd.WithNamespace(""),
		statsd.WithTags([]string{
			"application:datadog-sample-app",
			"environment:" + env,
		}),
	)
	if err != nil {
		slog.Warn("StatsD unavailable, metrics will be in-process only", "err", err)
		statsdClient = nil
	} else {
		defer statsdClient.Close()
	}

	st := store.New()
	h := handlers.New(st, statsdClient)
	srv := server.New(h, service)

	port := getEnv("PORT", "8080")
	if p := os.Getenv("SERVER_PORT"); p != "" {
		port = p
	}
	addr := ":" + port
	slog.Info("Starting server", "addr", addr, "service", service)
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
