#!/usr/bin/env bash
# Backward-compatible AWS-named wrapper for the original EKS app-only script.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
exec "$REPO_ROOT/scripts/deploy-eks-app-only.sh"
