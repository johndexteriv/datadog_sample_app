#!/usr/bin/env bash
# Backward-compatible wrapper for AWS teardown.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
exec "$REPO_ROOT/scripts/teardown-aws.sh"
