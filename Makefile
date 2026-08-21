# Pinned image, chart, and namespace values. Sourced by scripts/load-env.sh too, so Make,
# the installer, and Terraform can never disagree about what gets deployed.
include deploy/versions.env

CLOUD ?= aws
CHART := charts/datadog-sample-app

# The groundcover sensor is eBPF-based and unreliable under Docker Desktop on macOS, so
# the local tier skips it by default. On Linux, set SKIP_GC_LOCAL=false to include it.
SKIP_GC_LOCAL ?= true
KIND_CLUSTER ?= datadog-sample-app

.DEFAULT_GOAL := help
.PHONY: help config demo-local demo-up demo-down up down e2e e2e-cloud traces verify \
        build run run-datadog docker-build docker-buildx clean test \
        chart-lint chart-template chart-package port-forward \
        tf-plan tf-outputs tf-fmt tf-validate

help:
	@echo "Deploy the whole stack (app + Datadog Agent + groundcover sensor):"
	@echo "  make config          Create .env from the example, then edit it"
	@echo "  make demo-local      Tier 0: local kind cluster (app + Datadog Agent)"
	@echo "  make demo-up         Tier 1: an existing cluster you already have"
	@echo "  make up CLOUD=aws    Tier 2: from zero, provisions the cloud cluster too"
	@echo ""
	@echo "Verify:"
	@echo "  make e2e             Prove telemetry reached Datadog and groundcover"
	@echo "  make e2e-cloud       Full cycle: provision, deploy, verify, destroy"
	@echo "  make traces          Generate more API traffic"
	@echo "  make verify          Check sensor health and Agent connectivity"
	@echo ""
	@echo "Tear down:"
	@echo "  make demo-down       Remove the three releases from the current cluster"
	@echo "  make down CLOUD=aws  Destroy the cloud cluster and everything in it"
	@echo ""
	@echo "Develop:"
	@echo "  make build | run | run-datadog | test | clean"
	@echo "  make docker-build | docker-buildx"
	@echo "  make chart-lint | chart-template | chart-package"
	@echo "  make port-forward"
	@echo "  make tf-plan | tf-outputs | tf-fmt | tf-validate  (CLOUD=aws|gcp|azure)"

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------

config:
	@if [ -f .env ]; then \
		echo ".env already exists; leaving it alone."; \
	else \
		cp .env.example .env; \
		chmod 600 .env; \
		echo "Created .env (mode 600). Fill in DD_API_KEY and GC_INGESTION_KEY, then run: make demo-up"; \
	fi

# ---------------------------------------------------------------------------
# Tier 0: local kind cluster. No cloud account, no cost.
# ---------------------------------------------------------------------------

demo-local:
	@command -v kind >/dev/null 2>&1 || { echo "kind is required: brew install kind"; exit 1; }
	@kind get clusters 2>/dev/null | grep -qx "$(KIND_CLUSTER)" \
		|| kind create cluster --name "$(KIND_CLUSTER)"
	@kubectl config use-context "kind-$(KIND_CLUSTER)"
	KUBE_CONTEXT=kind-$(KIND_CLUSTER) bash scripts/install.sh --local \
		$(if $(filter true,$(SKIP_GC_LOCAL)),--skip-groundcover,)

# ---------------------------------------------------------------------------
# Tier 1: a cluster you already have. The fast path.
# ---------------------------------------------------------------------------

demo-up:
	bash scripts/install.sh

demo-down:
	-helm uninstall $(APP_RELEASE) -n $(APP_NAMESPACE)
	-helm uninstall $(DATADOG_RELEASE) -n $(DATADOG_NAMESPACE)
	-helm uninstall $(GROUNDCOVER_RELEASE) -n $(GROUNDCOVER_NAMESPACE)
	-kubectl delete namespace $(APP_NAMESPACE) $(DATADOG_NAMESPACE) $(GROUNDCOVER_NAMESPACE)

# ---------------------------------------------------------------------------
# Tier 2: from zero, including the cloud cluster.
# ---------------------------------------------------------------------------

up:
	bash scripts/deploy-cloud.sh $(CLOUD)

down:
	bash scripts/teardown-cloud.sh $(CLOUD)

# ---------------------------------------------------------------------------
# Verification
# ---------------------------------------------------------------------------

# Queries the Datadog and groundcover APIs to prove data actually arrived. This is the
# only check that covers the whole path; everything else stops at the cluster edge.
e2e:
	bash scripts/e2e-verify.sh

# Full lifecycle against a real cloud: provision, deploy all three releases, assert dual
# shipping and both backends, then destroy. Teardown runs even on failure, so a broken run
# does not leave a cluster billing. KEEP=1 skips it for debugging.
# NO_DD_VERIFY=1 keeps the Datadog Agent shipping and dual-shipping but stops asserting that
# the data arrived in Datadog, for when only groundcover matters.
e2e-cloud:
	bash scripts/e2e-cloud.sh --cloud $(CLOUD) $(if $(KEEP),--keep,) $(if $(LOCAL_CHART),--local-chart,) $(if $(NO_DD_VERIFY),--no-datadog-verify,)

traces:
	bash scripts/generate-traces.sh "$${BASE_URL:-}" "$${LOOPS:-5}"

verify:
	bash scripts/verify-groundcover.sh

port-forward:
	kubectl port-forward -n $(APP_NAMESPACE) svc/$(APP_RELEASE)-frontend 8080:80

# ---------------------------------------------------------------------------
# Local development
# ---------------------------------------------------------------------------

build:
	go build -o bin/server .

run: build
	./bin/server

run-datadog: build
	DD_AGENT_HOST=localhost DD_ENV=local DD_VERSION=$(IMAGE_TAG) ./bin/server

# The Dockerfile is self-contained: it compiles the binary in a builder stage, so no host
# Go toolchain and no pre-built ./server are needed.
docker-build:
	docker build -t datadog-sample-app:latest .

# Multi-arch build. CI uses this on tag; run locally with PUSH=1 to publish by hand.
docker-buildx:
	docker buildx build --platform linux/amd64,linux/arm64 \
		-t $(IMAGE_REPO):$(IMAGE_TAG) $(if $(PUSH),--push,--load) .

clean:
	rm -rf bin/ dist/
	go clean

# Local smoke test against `make run`.
test:
	@echo "Health:"   && curl -sf http://localhost:8080/api/health | jq .
	@echo "Users:"    && curl -sf http://localhost:8080/api/users | jq '. | length'
	@echo "Products:" && curl -sf http://localhost:8080/api/products | jq '. | length'
	@echo "Chain:"    && curl -sf http://localhost:8080/api/checkout | jq '.hops'

# ---------------------------------------------------------------------------
# Chart
# ---------------------------------------------------------------------------

chart-lint:
	helm lint $(CHART)
	helm template $(CHART) >/dev/null

chart-template:
	helm template $(APP_RELEASE) $(CHART) -n $(APP_NAMESPACE)

chart-package:
	helm package $(CHART) --destination dist/

# ---------------------------------------------------------------------------
# Terraform
# ---------------------------------------------------------------------------

tf-plan:
	bash -c 'source scripts/load-env.sh && terraform -chdir=terraform/$(CLOUD) init -input=false && terraform -chdir=terraform/$(CLOUD) plan'

tf-outputs:
	terraform -chdir=terraform/$(CLOUD) output

tf-fmt:
	terraform fmt -recursive terraform/

tf-validate:
	@for c in aws gcp azure; do \
		echo "==> $$c"; \
		terraform -chdir=terraform/$$c init -backend=false -input=false >/dev/null || exit 1; \
		terraform -chdir=terraform/$$c validate || exit 1; \
	done
