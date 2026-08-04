# Historical OpenTelemetry Migration (dd2otel)

This document describes a previous migration from the Datadog SDK to OpenTelemetry using [dd2otel](https://github.com/groundcover-com/dd2otel). The app has since been re-instrumented with `dd-trace-go` and DogStatsD; see the root `README.md` and Terraform/Kubernetes manifests for the current Datadog Agent export path.

## What changed

- **Removed:** `gopkg.in/DataDog/dd-trace-go.v1`, `github.com/DataDog/datadog-go/v5` (statsd), Datadog tracer and chi middleware, all `DD_*` env vars in the app.
- **Added:** OpenTelemetry Go SDK, `otelhttp` for HTTP instrumentation, OTLP HTTP exporter. App uses `OTEL_*` environment variables.

## Running locally with OTel

Set the OTLP endpoint (e.g. to a local collector or Groundcover):

```bash
export OTEL_SERVICE_NAME=datadog-sample-app
export OTEL_EXPORTER_OTLP_ENDPOINT=http://localhost:4318   # or your collector
export OTEL_EXPORTER_OTLP_PROTOCOL=http/protobuf
go run .
```

## EKS / Kubernetes (Groundcover)

The Terraform deployment sets these env vars for the app container so traces go to the in-cluster Groundcover sensor:

- `OTEL_SERVICE_NAME=datadog-sample-app`
- `OTEL_EXPORTER_OTLP_ENDPOINT=http://groundcover-sensor.groundcover.svc.cluster.local:4318`
- `OTEL_EXPORTER_OTLP_PROTOCOL=http/protobuf`
- `OTEL_RESOURCE_ATTRIBUTES=deployment.environment=...,service.version=1.0.0`

After deploying (`make deploy-eks-app`), generate traffic and confirm traces in the Groundcover UI.

## Fixes applied during migration

1. **SpanFromContext return value:** OpenTelemetry Go `trace.SpanFromContext` returns a single `Span`; Datadog’s returns `(Span, bool)`. The dd2otel Go plugin was updated to emit `span := trace.SpanFromContext(...)` and to remove `if span != nil { ... }` wrappers.
2. **Chi middleware:** Datadog `chitrace.Middleware` was removed; HTTP tracing is provided by `otelhttp.NewHandler` in `main.go`. If `server.go` had a stray `)` after applying dd2otel, it was removed manually.
3. **Statsd removed:** DogStatsD was fully removed; the app no longer sends metrics to the Datadog agent. Metrics could be re-added later with OTel metrics SDK if needed.

## Rollback to Datadog

To revert to Datadog instrumentation, use dd2otel’s rollback (if you applied via `dd2otel apply`) or restore from git, then set the deployment env back to `DD_*` and redeploy.
