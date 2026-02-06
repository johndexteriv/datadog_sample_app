# Groundcover sensor Helm chart

Store Groundcover sensor Helm values and overrides here.

## Usage

Per [Groundcover: Connect Kubernetes clusters](https://docs.groundcover.com/getting-started/installation-and-updating/connect-kubernetes-cluster):

**1. Add/update the Helm repo (use `helm.groundcover.com`, not charts.groundcover.com):**
```bash
helm repo add groundcover https://helm.groundcover.com --force-update
helm repo update groundcover
```

**2. Install or upgrade Groundcover (chart name is `groundcover/groundcover`, not groundcover-sensor):**
```bash
helm upgrade groundcover groundcover/groundcover -i \
  --create-namespace -n groundcover \
  -f helm/groundcover-sensor/values.yaml
```

From repo root. Add `-f helm/groundcover-sensor/values.local.yaml` if you keep secrets there (gitignored).

**Values:** Put your sensor ingestion key and BYOC endpoint in `values.yaml` or `values.local.yaml`. Get them from [Groundcover → Settings → Ingestion keys](https://app.groundcover.com/settings?selectedTab=ingestion-keys).

**Uninstall:**
```bash
helm uninstall groundcover -n groundcover
kubectl delete ns groundcover
```
