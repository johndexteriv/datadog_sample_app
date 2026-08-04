#!/usr/bin/env bash
# Build Terraform CLI args for cloud-agnostic runtime values.
# Requires REPO_ROOT to be set by the caller.

terraform_common_args=()

load_terraform_common_vars() {
  terraform_common_args=()

  local common_tfvars="$REPO_ROOT/terraform/common.tfvars"
  if [ -f "$common_tfvars" ]; then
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
