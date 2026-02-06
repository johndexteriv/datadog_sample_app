# Build stage
FROM golang:1.21-alpine AS build
WORKDIR /app
RUN apk add --no-cache git ca-certificates tzdata

COPY go.mod ./
COPY . .
# Generate go.sum if missing, then build
RUN go mod download && CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -ldflags="-s -w" -o server .

# Runtime stage
FROM alpine:3.19
WORKDIR /app
RUN apk add --no-cache ca-certificates tzdata
COPY --from=build /app/server .

EXPOSE 8080

# Datadog tracer and agent config via env (set in K8s/Terraform):
# DD_AGENT_HOST, DD_TRACE_AGENT_PORT=8126, DD_SERVICE, DD_ENV, DD_VERSION
# Agent dual-ships to Groundcover (see k8s/datadog-agent.yaml, terraform/datadog.tf)
ENTRYPOINT ["./server"]
CMD []
