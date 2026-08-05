#!/usr/bin/env bash
# Build Terraform CLI args for cloud-agnostic runtime values.
# Requires REPO_ROOT to be set by the caller.

terraform_common_args=()

cloud_tfvars_declares_common_vars() {
  local file="${1:-}"

  [ -f "$file" ] || return 1

  while IFS= read -r line; do
    case "$line" in
      environment* | datadog_api_key* | datadog_site* | groundcover_ingestion_key* | groundcover_site* | app_image* | app_replicas*)
        return 0
        ;;
    esac
  done < "$file"

  return 1
}

validate_common_tfvars_shape() {
  local file="${1:-}"

  [ -f "$file" ] || return 0

  while IFS= read -r line; do
    case "$line" in
      *"= \"" )
        echo "Error: terraform/common.tfvars has a quoted value split across lines." >&2
        echo "Put each value on one line, rerun 'make configure', or use a standalone terraform/<cloud>/terraform.tfvars file and remove terraform/common.tfvars." >&2
        return 1
        ;;
    esac
  done < "$file"
}

load_terraform_common_vars() {
  terraform_common_args=()

  local cloud_tfvars="${TF_DIR:-}/terraform.tfvars"
  local common_tfvars="$REPO_ROOT/terraform/common.tfvars"

  if cloud_tfvars_declares_common_vars "$cloud_tfvars"; then
    echo "==> Using shared values from ${cloud_tfvars#$REPO_ROOT/}; skipping terraform/common.tfvars"
    return
  fi

  if [ -f "$common_tfvars" ]; then
    validate_common_tfvars_shape "$common_tfvars"
    terraform_common_args+=("-var-file=$common_tfvars")
  fi
}

is_terraform_output_value() {
  local value="${1:-}"
  [ -n "$value" ] &&
    [[ "$value" != *"No outputs found"* ]] &&
    [[ "$value" != *"Warning:"* ]] &&
    [[ "$value" != *"Error:"* ]]
}
