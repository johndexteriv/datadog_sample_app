#!/usr/bin/env bash
# Backward-compatible wrapper for the original AWS all-in-one deploy flow.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
exec "$REPO_ROOT/scripts/deploy-aws.sh"
