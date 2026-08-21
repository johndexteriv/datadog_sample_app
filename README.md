# Datadog Sample Application

A Go app that emits real distributed traces, custom metrics, logs, and mock LLM calls
across a six-service chain, for validating **Datadog** and **groundcover** ingestion side
by side. The Datadog Agent dual-ships everything to both backends, so you can compare the
same telemetry in each.

One command deploys the app, the Datadog Agent, and the groundcover sensor, then asserts
the data actually arrived. No Go toolchain, no image build, no registry credentials.

## Quickstart

```bash
cp .env.example .env      # add your Datadog and groundcover keys
```

Then pick the tier that matches what you already have:

| | Command | You need | Deploys |
|---|---|---|---|
| **Local** | `make demo-local` | Docker + kind | kind cluster, app, Agent |
| **Existing cluster** | `make demo-up` | a `kubectl` context | app, Agent, sensor |
| **From zero** | `make up CLOUD=aws` | a cloud CLI + Terraform | cluster, app, Agent, sensor |

Then prove it worked:

```bash
make e2e
```

`make e2e` drives traffic through the chain and queries the Datadog and groundcover APIs
to confirm spans and metrics arrived, printing a pass/fail line per check. It is the only
step that verifies the whole path; everything else stops at the cluster edge.

Tear down with `make demo-down` (releases only) or `make down CLOUD=aws` (the cluster too).

`make help` lists everything.

## Configuration

`.env` is the only file you edit. Every tier and the verifier read from it.

| Variable | Required for | Notes |
|---|---|---|
| `DD_API_KEY` | deploying the Agent | Empty skips Datadog entirely |
| `DD_APP_KEY` | `make e2e` | Reading data back needs an application key too |
| `DD_SITE` | | `datadoghq.com`, `datadoghq.eu`, `us5.datadoghq.com`, ... |
| `GC_INGESTION_KEY` | deploying the sensor | Must be a **Sensor** key; empty skips groundcover |
| `GC_API_KEY` | `make e2e` | Distinct from the ingestion key: keys that write cannot read |
| `GC_SITE` | | `app.groundcover.com`, or your BYOC endpoint |
| `GC_API_URL` | `make e2e` | Read API. Central even for BYOC, so it differs from `GC_SITE` |
| `GC_BACKEND_ID` | `make e2e` | Needed when the account has more than one backend |
| `CLUSTER_NAME` | | How the cluster is labelled in both backends |
| `KUBE_CONTEXT` | | When set, the installer refuses to run against any other context |
| `VERIFY_DATADOG` | | `false` skips asserting data reached Datadog; shipping is unaffected |

Versions are pinned separately in [`deploy/versions.env`](deploy/versions.env) (image tag,
all three chart versions, namespaces). Both the installer and Terraform read it, so every
run of every tier produces an identical stack. Any value there can be overridden from the
environment for a one-off, e.g. `IMAGE_TAG=sha-abc123 make demo-up`.

Terraform reads `.env` through `TF_VAR_*`, and there are deliberately no tfvars files.
That matters more than it looks: Terraform auto-loads `terraform.tfvars` and `*.auto.tfvars`,
and those **outrank** `TF_VAR_*`. A leftover one silently wins over `.env`, the deploy still
succeeds, and the only symptom is the verifier querying a cluster name that was never
deployed. `scripts/deploy-cloud.sh` refuses to run if it finds one; teardown only warns,
since refusing to destroy would leave a cluster billing.

## What gets deployed

Three independent Helm releases, installed in this order:

1. **groundcover sensor** into namespace `groundcover`
2. **Datadog Agent** into `datadog`, configured to dual-ship to the sensor
3. **the app** into `datadog-sample-app`

The order is load-bearing. The Agent posts to the sensor's Service, and an Agent that
starts first logs a `403 API Key invalid` that reads like a Datadog credentials problem
but is not.

They are separate releases rather than subcharts because the Agent and the sensor are
cluster-scoped singletons (DaemonSets, ClusterRoles, CRDs). Bundling them would put the
sensor in the app's namespace and collide on cluster-wide resources.

### Dual shipping

Configured on the Agent, never in the app:

```
DD_APM_ADDITIONAL_ENDPOINTS -> http://<release>-sensor.<ns>.svc.cluster.local:8126
DD_ADDITIONAL_ENDPOINTS     -> http://<release>-sensor.<ns>.svc.cluster.local:8126/datadog
```

Both endpoints are derived from the groundcover release name and namespace rather than
hardcoded, because the chart prefixes its Service names with the release name.

The key in those endpoints is the literal string `groundcover-nokeyneeded`, and that is
correct as-is: an in-cluster sensor does not authenticate the Agent, so no real credential
belongs on this path. Only the non-Kubernetes setup, where the Agent posts to a BYOC HTTPS
endpoint instead of a Service, needs a real key there. Two distinct credentials are easy to
conflate:

| | What it authenticates | Type |
|---|---|---|
| `GC_INGESTION_KEY` | the sensor to the groundcover backend | **Sensor** ingestion key |
| `groundcover-nokeyneeded` | nothing; a required-but-ignored placeholder | not a key |

See [groundcover's docs](https://docs.groundcover.com/integrations/data-sources/datadog/shipping-from-the-datadog-agent).

Datadog stays the primary intake with your real Datadog API key, so a broken sensor degrades
to "missing in groundcover" instead of stopping all telemetry.

### The service chain

`GET /api/checkout` walks six services, each a separate Deployment running the same image
with a different `APP_ROLE`:

```
frontend -> catalog -> inventory -> payment -> shipping -> ai
```

The terminal `ai` hop makes a mock LLM call so groundcover AI Observability and Datadog
LLM Observability both have data. It calls the real OpenAI host with a deliberately
invalid key, so every call 401s and nothing is ever billed. A real provider hostname is
required because groundcover's eBPF GenAI detection is hostname-gated.

The chain is data, not templates. To change it, edit `services` in
[`charts/datadog-sample-app/values.yaml`](charts/datadog-sample-app/values.yaml); the
templates render whatever is listed and the chart refuses to install if a `downstream`
names a service that does not exist.

## Verifying

Layers, because they catch different failures:

```bash
helm test datadog-sample-app -n datadog-sample-app   # in-cluster, runs automatically on install
make e2e                                             # queries both backends
make verify                                          # sensor health and Agent connectivity
make e2e-cloud CLOUD=aws                             # the whole lifecycle, then destroys it
```

`helm test` drives `/api/checkout` and asserts every hop appears in the response, so a
broken link fails the install instead of quietly under-reporting. Its expected hop list is
generated from the same values that built the Deployments, so it cannot drift.

`make e2e` asserts Datadog has spans for all six services plus a DogStatsD custom metric,
and that groundcover has metrics for this cluster including the dual-shipped ones. Traces
and metrics travel different ports (8126 vs 8125), so they are checked separately.

`make e2e-cloud` is the whole thing unattended: provision a cluster, deploy all three
releases from the published chart, assert the chain, assert the Agent's dual-ship endpoints
really point at the sensor, query both backends, then destroy everything. It needs all four
credentials and checks for them before provisioning, so a missing one fails in seconds
rather than twenty minutes in. Teardown runs from an exit trap, so a failure anywhere still
destroys the cluster; pass `KEEP=1` to keep it for debugging. Budget 25 to 35 minutes.

`make e2e-cloud NO_DD_VERIFY=1` keeps the Agent shipping and dual-shipping but stops
asserting the data arrived in Datadog, for when only groundcover matters or the Datadog org
cannot be queried. `DD_API_KEY` is still required, because the Agent is what forwards to the
sensor; only `DD_APP_KEY` becomes unnecessary. The Datadog checks report as skipped rather
than passed, so a run can never imply it verified something it did not.

Every groundcover assertion is scoped to `cluster="$CLUSTER_NAME"`. This matters on a shared
or multi-tenant backend, where an unscoped query matches other clusters' series and reports a
pass while nothing was actually forwarded.

## API endpoints

| | |
|---|---|
| `GET/POST /api/checkout` | Drives the full six-service trace |
| `/api/users` | `GET`, `POST`, and `GET/PUT/DELETE /{id}` |
| `/api/products` | `GET`, `POST`, `GET /{id}`, `GET /search?query=` |
| `/api/orders` | `GET`, `POST`, `GET /{id}`, `PUT /{id}/status?status=` |
| `/api/health` | plus `/ready` and `/live` for probes |
| `/api/metrics/demo` | emits assorted DogStatsD metrics |
| `POST /api/metrics/custom?name=&value=` | emits an arbitrary metric |
| `/` | web UI for users, products, orders, health, metrics |

## Local development

```bash
make build          # go build -o bin/server .
make run            # no Agent; serves on :8080
make run-datadog    # points at a local Agent
make test           # curls the local API
make docker-build   # self-contained; no host Go toolchain needed
make chart-lint     # helm lint + render
```

The Dockerfile is multi-stage: it compiles the binary itself, cross-compiling from
`$BUILDPLATFORM` to `$TARGETARCH` so the toolchain always runs natively. Emulating it
under QEMU makes the Go linker segfault when targeting amd64 from Apple Silicon. The
runtime stage is distroless with just the binary; the web UI is compiled in via `go:embed`.

## Datadog environment variables

Set by the chart on every service:

`DD_SERVICE` (per service), `DD_ENV`, `DD_VERSION`, `DD_AGENT_HOST` (node IP via a
`status.hostIP` field ref), `DD_TRACE_AGENT_PORT` 8126, `DD_DOGSTATSD_PORT` 8125,
`DD_ENTITY_ID` (pod UID, so DogStatsD metrics get pod tags), `DD_TRACE_ENABLED`,
`DD_LOGS_INJECTION`, `DD_PROFILING_ENABLED`, `DD_RUNTIME_METRICS_ENABLED`,
`DD_TRACE_SAMPLE_RATE`.

Because pods reach the Agent through the node IP, the Agent must expose host ports. The
upstream chart defaults `datadog.apm.portEnabled` and `datadog.dogstatsd.useHostPort` to
`false`; [`deploy/values/datadog.yaml`](deploy/values/datadog.yaml) turns both on. With the
defaults the app looks perfectly healthy and reports nothing.

## Troubleshooting

**`403 API Key invalid` in the Agent logs.** Usually the Agent started before the sensor
existed, so its forwarder had nothing to talk to; re-running the installer fixes the
ordering. Note that the dual-ship endpoints deliberately carry the literal placeholder
`groundcover-nokeyneeded` rather than a real key, because an in-cluster sensor does not
authenticate the Agent, so a 403 here is not about `GC_INGESTION_KEY`. If the message
mentions Datadog rather than the sensor, check `DD_API_KEY` and `DD_SITE`.

**The sensor pod will not start, or reports 403 to the groundcover backend.** This is where
`GC_INGESTION_KEY` matters. It must be a **Sensor** type ingestion key, which is what
`global.groundcover_token` expects. A *Third Party* key is write-only and will not work: the
sensor also needs the limited read capability that only a Sensor key carries, to pull remote
configuration. Create one at Settings → Access → Ingestion Keys with type *Sensor*.

**No traces in Datadog.** Check `DD_SITE` matches the org that issued the key, then
confirm the Agent is reachable: `kubectl logs -n datadog -l app.kubernetes.io/component=agent`.

**No custom metrics in either backend.** Metrics use DogStatsD on 8125, a different path
from traces. Confirm `datadog.dogstatsd.useHostPort` is true.

**`helm test` fails with a 502.** One service cannot reach the next. The test output names
the failing hop; `kubectl get pods -n datadog-sample-app` shows which is not running.

**Pods pending on a LoadBalancer.** kind and minikube have no LoadBalancer controller.
Use `make demo-local`, or pass `--local` to the installer, which disables it.

`make verify` runs these checks for you and exits non-zero on failure.

## Layout

```
charts/datadog-sample-app/   the app chart; the six-service chain is values-driven
deploy/values/               values for the upstream Datadog and groundcover charts
deploy/versions.env          every pinned version and namespace
scripts/install.sh           the three ordered Helm installs
scripts/e2e-verify.sh        backend assertions
scripts/e2e-cloud.sh         full lifecycle with guaranteed teardown
scripts/deploy-cloud.sh      Terraform wrapper: <cloud> in {aws,gcp,azure}
terraform/aws|gcp|azure/     cluster and network, then the same three releases
terraform/modules/kubernetes-app/
main.go, internal/           the Go app
```

Terraform state is local by default; see [terraform/BACKEND.md](terraform/BACKEND.md)
before sharing this with anyone, since state stores both API keys in plaintext.

Migrating this app to OpenTelemetry: [docs/OPENTELEMETRY_MIGRATION.md](docs/OPENTELEMETRY_MIGRATION.md).
