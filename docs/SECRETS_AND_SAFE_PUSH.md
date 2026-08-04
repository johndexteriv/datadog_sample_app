# Keeping secrets out of the repo when you push

When creating a new repo and pushing this project, follow this so no API keys or sensitive env vars are published.

## What’s already ignored (`.gitignore`)

These paths are ignored and **will not** be committed or pushed:

| Category | Ignored paths |
|----------|----------------|
| **Env / secrets** | `.env`, `.env.local`, `.env.*.local`, `*.env` |
| **Terraform** | `terraform/common.tfvars`, `terraform/**/*.tfvars`, `terraform/**/.terraform/`, `terraform/**/*.tfstate`, `**/*.tfvars` |
| **Helm** | `helm/**/values.local.yaml`, `helm/**/values.override.yaml`, `helm/**/secrets.yaml` |
| **Kubernetes** | `k8s/*-secrets.yaml`, `k8s/secrets/`, `k8s/datadog-secret.yaml`, `k8s/*-secret.yaml` |

So: put real API keys and tokens only in those files (or in env vars / `TF_VAR_*`), and they won’t be pushed.

## Before your first push (new repo)

1. **Don’t commit real secrets**
   - Use **placeholders** in committed files:
     - **K8s:** `k8s/datadog-agent.yaml` does not define the Datadog secret; create it with `kubectl create secret ...` (see top of that file). Do not commit any file that contains a real key.
     - `helm/groundcover-sensor/values.yaml`: uses `REPLACE_WITH_YOUR_GROUNDCOVER_TOKEN`.
   - Put real values in **ignored** files or env:
     - Terraform: `TF_VAR_datadog_api_key`, `TF_VAR_groundcover_ingestion_key`, `terraform/common.tfvars`, or a cloud-root `terraform.tfvars` file such as `terraform/aws/terraform.tfvars` (gitignored).
     - Helm: `helm/groundcover-sensor/values.local.yaml` (gitignored).
     - k8s: create the secret with `kubectl create secret ...`; don’t commit a file with the real key.

2. **Stop tracking any file that has secrets**
   If a secret-bearing Terraform file was ever committed, remove it from the index so future pushes don’t include it:
   ```bash
   git rm --cached terraform/aws/terraform.tfvars
   ```
   The file stays on disk but is ignored from then on. Commit this change.

3. **Quick check before push**
   ```bash
   git status
   git diff --cached --name-only
   ```
   Confirm no `.env`, `variables.tf`, `*.tfvars`, `values.local.yaml`, or other secret files are staged.

## Before every push

- Run `git status` and `git diff --cached`. Ensure no sensitive files are staged.
- Optional: use a pre-push hook or a scanner (e.g. [gitleaks](https://github.com/gitleaks/gitleaks), [git-secrets](https://github.com/awslabs/git-secrets)) to block commits that contain known secret patterns.

## If you already pushed secrets

- **Rotate those keys/tokens immediately** in Datadog, Groundcover, AWS, etc. (e.g. Datadog: Organization Settings → API Keys → create new, revoke old.)
- Remove the file from the index (`git rm --cached <file>`) and commit, so the secret is no longer in new commits. Note: the old commit(s) still contain the secret in history; for a new repo, the cleanest option is to create a fresh repo and push again without those files tracked.
