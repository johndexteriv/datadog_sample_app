# Expects a pre-built binary at ./server (build with: GOOS=linux GOARCH=amd64 go build -o server .)
# This avoids running the Go toolchain inside Docker, which can SIGSEGV when building
# for linux/amd64 on Apple Silicon (QEMU emulation).
FROM alpine:3.19
WORKDIR /app
RUN apk add --no-cache ca-certificates tzdata
COPY server .

EXPOSE 8080

# Datadog tracer and agent config via env (set in K8s/Terraform):
# DD_AGENT_HOST, DD_TRACE_AGENT_PORT=8126, DD_SERVICE, DD_ENV, DD_VERSION
# Agent dual-ships to Groundcover (see k8s/datadog-agent.yaml and terraform/modules/kubernetes-app)
ENTRYPOINT ["./server"]
CMD []
