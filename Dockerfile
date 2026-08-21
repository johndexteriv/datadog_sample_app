# The builder is pinned to BUILDPLATFORM so it runs natively and cross-compiles via
# GOARCH. Building under QEMU emulation instead makes the Go toolchain SIGSEGV when
# targeting linux/amd64 from Apple Silicon.
FROM --platform=$BUILDPLATFORM golang:1.24-alpine AS build

ARG TARGETARCH
WORKDIR /src

COPY go.mod go.sum ./
RUN go mod download

COPY . .
RUN CGO_ENABLED=0 GOOS=linux GOARCH=$TARGETARCH \
    go build -ldflags="-w -s" -o /out/server .

# Static web assets are compiled in via go:embed (internal/server/server.go), so the
# runtime image needs nothing but the binary and CA certificates.
FROM gcr.io/distroless/static:nonroot

LABEL org.opencontainers.image.title="datadog-sample-app" \
      org.opencontainers.image.description="Go sample app emitting Datadog APM traces and DogStatsD metrics across a six-service chain." \
      org.opencontainers.image.source="https://github.com/johndexteriv/datadog_sample_app" \
      org.opencontainers.image.licenses="MIT"

COPY --from=build /out/server /server

EXPOSE 8080
USER nonroot:nonroot

# Datadog tracer and agent config via env (set by the Helm chart):
# DD_AGENT_HOST, DD_TRACE_AGENT_PORT=8126, DD_DOGSTATSD_PORT=8125, DD_SERVICE, DD_ENV, DD_VERSION
# APP_ROLE selects which service in the chain this replica acts as.
ENTRYPOINT ["/server"]
