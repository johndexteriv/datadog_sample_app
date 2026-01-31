# Groundcover sensor Helm chart

Store Groundcover sensor Helm values and overrides here.

## Usage

Add the Groundcover Helm repo (see [Groundcover docs](https://docs.groundcover.com/)) and install the sensor, e.g.:

```bash
# Add repo and install (example; use official Groundcover install instructions)
helm repo add groundcover https://charts.groundcover.com
helm install groundcover-sensor groundcover/groundcover-sensor -n groundcover --create-namespace -f values.yaml
```

Place custom `values.yaml` (or `values-*.yaml`) in this directory.

**Secrets:** Put real tokens in `values.local.yaml` (gitignored) and install with `-f values.yaml -f values.local.yaml` so credentials are not committed.
