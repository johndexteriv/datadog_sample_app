# Dual shipping from Datadog Agent to Groundcover

The **Terraform** and **k8s** Datadog Agent in this repo are configured for **dual shipping** to the in-cluster Groundcover sensor: primary = Datadog, with traces and custom metrics also sent to `groundcover-sensor` and `groundcover-custom-metrics`. See [Groundcover: Dual Shipping](https://docs.groundcover.com/integrations/data-sources/datadog/shipping-from-the-datadog-agent#dual-shipping).

**EKS (Terraform):** The Groundcover sensor is **installed by Terraform** when `groundcover_ingestion_key` is set (e.g. in `terraform/terraform.tfvars`). Run `terraform apply` to install or update the sensor. After the sensor is running, the Datadog agent will send traces to it; generate traffic (e.g. hit the app or `make generate-traces`) and check the Groundcover UI.

**If single shipping to Groundcover isn't working** (403 errors, no traces): switching to dual shipping is a good fallback. With dual shipping, the **primary** intake is Datadog (use a real Datadog API key, so no 403), and Groundcover is an **additional** endpoint. Traces appear in both Datadog and Groundcover; the additional endpoints often accept the placeholder `"apikey"` so you don't need a Groundcover ingestion key for traces.

You can send the same telemetry (traces, and optionally logs/metrics) from the **Datadog Agent** to both **Datadog** and **Groundcover** by configuring the agent’s “dual shipping” (additional endpoints).

## Where to configure it

Dual shipping is configured **on the Datadog Agent**, not in the app or in Groundcover.

| Deployment | Where to set it |
|------------|------------------|
| **Kubernetes (DaemonSet)** | Add env vars (or a ConfigMap) to the Datadog Agent pod spec. |
| **Helm (Datadog chart)** | `datadog.env` and/or `agents.customAgentConfig` in `values.yaml`. |
| **Bare host / Docker** | `datadog.yaml` and/or environment variables for the agent process. |

In this repo, the Datadog Agent is defined in:

- **Plain Kubernetes:** `k8s/datadog-agent.yaml` (DaemonSet in `datadog` namespace).
- **Terraform (EKS):** `terraform/datadog.tf` (DaemonSet in `datadog` namespace).

So you enable dual shipping to Groundcover by adding the appropriate settings to that **same** agent (env or `datadog.yaml`).

---

## 1. Traces (APM) to Groundcover

Groundcover accepts Datadog APM traces via the agent’s **APM additional endpoints**. You only need to point the agent at Groundcover’s trace endpoint; the literal value `"apikey"` is used as a placeholder (Groundcover doesn’t require a real API key for this).

### Get Groundcover’s endpoint

- **Kubernetes (same cluster):** Sensor service DNS name, e.g.  
  `groundcover-sensor.groundcover.svc.cluster.local`  
  (exact name from [Groundcover: Service endpoints](https://docs.groundcover.com/architecture/service-endpoints-inside-the-cluster#sensor)).
- **Different cluster / host:** Use the hostname or URL where the Groundcover sensor is reachable (e.g. a load balancer or ingress).

Replace `{GROUNDCOVER_SENSOR_ENDPOINT}` below with that value (without `http://` or port).

### Option A: Environment variable (recommended)

On the **Datadog Agent** (DaemonSet or Helm `datadog.env`):

```yaml
- name: DD_APM_ADDITIONAL_ENDPOINTS
  value: '{"http://groundcover-sensor.groundcover.svc.cluster.local:8126": ["apikey"]}'
```

Use your actual sensor hostname instead of `groundcover-sensor.groundcover.svc.cluster.local` if different.

### Option B: datadog.yaml (config file)

If the agent uses a custom `datadog.yaml` (e.g. ConfigMap or Helm `agents.customAgentConfig`), add under `apm_config`:

```yaml
apm_config:
  enabled: true
  # ... existing settings ...
  additional_endpoints:
    "http://groundcover-sensor.groundcover.svc.cluster.local:8126":
      - "apikey"
```

Again, replace the hostname with your Groundcover sensor endpoint.

### References

- Datadog: [Dual shipping – APM](https://docs.datadoghq.com/agent/configuration/dual-shipping/#apm)
- Groundcover: [Datadog traces – Dual shipping](https://docs.groundcover.com/integrations/data-sources/datadog/traces)

---

## 2. Logs and metrics (optional)

Datadog’s dual shipping also supports **logs** and **metrics** to additional endpoints. Groundcover’s docs focus on **traces**; if they support receiving logs/metrics from the Datadog Agent (e.g. via OTLP or an HTTP endpoint), you would configure:

- **Logs:** `DD_LOGS_CONFIG_ADDITIONAL_ENDPOINTS` or `logs_config.additional_endpoints` in `datadog.yaml`  
  ([Dual shipping – Logs](https://docs.datadoghq.com/agent/configuration/dual-shipping/#logs)).
- **Metrics:** `DD_ADDITIONAL_ENDPOINTS` or `additional_endpoints` in `datadog.yaml`  
  ([Dual shipping – Metrics](https://docs.datadoghq.com/agent/configuration/dual-shipping/#metrics-and-service-checks)).

The **place** to enable those is still the **Datadog Agent** (same as above: DaemonSet env, Helm values, or `datadog.yaml`). Exact endpoint URLs and format depend on what Groundcover exposes for logs/metrics; check their docs or support.

---

## 3. Example: enable in this repo

### Kubernetes (`k8s/datadog-agent.yaml`)

In the DaemonSet’s `env` list for the `datadog-agent` container, add:

```yaml
- name: DD_APM_ADDITIONAL_ENDPOINTS
  value: '{"http://groundcover-sensor.groundcover.svc.cluster.local:8126": ["apikey"]}'
```

Then re-apply:

```bash
kubectl apply -f k8s/datadog-agent.yaml
```

### Terraform (`terraform/datadog.tf`)

In the `env` block of the `kubernetes_daemonset.datadog` container, add:

```hcl
env {
  name  = "DD_APM_ADDITIONAL_ENDPOINTS"
  value = "{\"http://groundcover-sensor.groundcover.svc.cluster.local:8126\": [\"apikey\"]}"
}
```

Then:

```bash
terraform apply
```

Use a variable (e.g. `var.groundcover_sensor_endpoint`) if you want to switch endpoints per environment.

---

## 4. Switching from single shipping to dual shipping

If you're currently on **single shipping** (agent sends only to Groundcover) and you're getting 403s or no traces, switch to **dual shipping** so Datadog is primary and Groundcover is additional.

1. **Secret:** Set the agent secret to your **Datadog** API key (not Groundcover).  
   - k8s: `kubectl create secret generic datadog-secret -n datadog --from-literal=api-key='YOUR_DATADOG_API_KEY' --dry-run=client -o yaml | kubectl apply -f -`  
   - Terraform: set `datadog_api_key` (or `TF_VAR_datadog_api_key`) and use it for the agent secret instead of `groundcover_ingestion_key` (you may need to add a `datadog_api_key` variable and use it in `datadog.tf` for the secret when in dual-ship mode).

2. **Remove single-ship overrides:** Remove or do not set `DD_APM_DD_URL` and `DD_DD_URL` so the agent uses Datadog's default intake.

3. **Add additional endpoints:** Add these env vars so the same data is also sent to Groundcover (placeholder `"apikey"` is fine for dual ship):  
   - `DD_APM_ADDITIONAL_ENDPOINTS='{"http://groundcover-sensor.groundcover.svc.cluster.local:8126": ["apikey"]}'`  
   - `DD_ADDITIONAL_ENDPOINTS='{"http://groundcover-custom-metrics.groundcover.svc.cluster.local:8429/datadog": ["apikey"]}'`

4. **Restart the agent:** `kubectl rollout restart daemonset/datadog-agent -n datadog`

After that, traces (and optionally metrics) go to both Datadog and Groundcover; you can confirm in Datadog first, then in Groundcover.

---

## Summary

| What you want | Where to configure |
|---------------|--------------------|
| Dual ship **traces** to Groundcover | **Datadog Agent** – `DD_APM_ADDITIONAL_ENDPOINTS` or `apm_config.additional_endpoints` in `datadog.yaml`. |
| Dual ship **logs** (if supported by Groundcover) | **Datadog Agent** – `DD_LOGS_CONFIG_ADDITIONAL_ENDPOINTS` or `logs_config.additional_endpoints`. |
| Dual ship **metrics** (if supported by Groundcover) | **Datadog Agent** – `DD_ADDITIONAL_ENDPOINTS` or `additional_endpoints`. |

In this project, the agent is defined in **`k8s/datadog-agent.yaml`** and **`terraform/datadog.tf`**, so those are the files where you add or change these settings.
