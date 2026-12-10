#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
RUNTIME_DIR="${LITELLM_RUNTIME_DIR:-$REPO_ROOT/.runtime}"
UID_="$(id -u)"
GUI_DOMAIN="gui/$UID_"

stop_if_loaded() {
  local label="$1"
  if launchctl print "$GUI_DOMAIN/$label" >/dev/null 2>&1; then
    launchctl bootout "$GUI_DOMAIN/$label"
    echo "$label: stopped"
  else
    echo "$label: not loaded"
  fi
}

command -v launchctl >/dev/null 2>&1 || {
  echo "stop-router: launchctl is required on macOS" >&2
  exit 1
}

# Only unload the Ollama agent owned by this router. An app-managed
# com.ollama.ollama service is intentionally left alone.
stop_if_loaded local.litellm.router
stop_if_loaded local.ollama.serve
echo "router and router-managed Ollama service stopped"
