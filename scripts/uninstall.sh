#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
RUNTIME_DIR="${LITELLM_RUNTIME_DIR:-$HOME/litellm-router}"

if [[ "${1:-}" != "--yes" ]]; then
  echo "Refusing to remove $RUNTIME_DIR without an explicit --yes." >&2
  echo "This removes the runtime venv, generated config, logs, launchd plists, and .env." >&2
  echo "It does not uninstall Homebrew or delete the PostgreSQL database." >&2
  exit 2
fi
case "$RUNTIME_DIR" in
  ""|"/"|"$HOME")
    echo "Refusing to remove an unsafe runtime path: $RUNTIME_DIR" >&2
    exit 1
    ;;
esac

if [[ -x "$RUNTIME_DIR/stop-router.sh" ]]; then
  "$RUNTIME_DIR/stop-router.sh"
fi
if [[ -x "$REPO_ROOT/scripts/uninstall-wrappers.sh" ]]; then
  "$REPO_ROOT/scripts/uninstall-wrappers.sh"
fi
if [[ -d "$RUNTIME_DIR" ]]; then
  rm -rf "$RUNTIME_DIR"
fi
echo "removed runtime directory: $RUNTIME_DIR"
echo "Homebrew packages and the litellm PostgreSQL database were left intact"
