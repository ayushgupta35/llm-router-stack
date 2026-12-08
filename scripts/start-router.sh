#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
RUNTIME_DIR="${LITELLM_RUNTIME_DIR:-$REPO_ROOT/.runtime}"
LAUNCHD_DIR="$RUNTIME_DIR/launchd"
UID_="$(id -u)"
GUI_DOMAIN="gui/$UID_"
OLLAMA_OWNED_LABEL="local.ollama.serve"
OLLAMA_APP_LABEL="com.ollama.ollama"
ROUTER_LABEL="local.litellm.router"

die() {
  echo "start-router: $*" >&2
  exit 1
}

loaded() {
  launchctl print "$GUI_DOMAIN/$1" >/dev/null 2>&1
}

bootstrap_if_needed() {
  local label="$1"
  local plist="$LAUNCHD_DIR/$label.plist"
  [[ -f "$plist" ]] || die "missing generated launchd plist: $plist"
  if ! loaded "$label"; then
    launchctl bootstrap "$GUI_DOMAIN" "$plist"
  fi
  launchctl enable "$GUI_DOMAIN/$label"
}

wait_for_url() {
  local name="$1"
  local url="$2"
  local attempts=30
  while (( attempts > 0 )); do
    if curl -fsS -m 2 "$url" >/dev/null 2>&1; then
      echo "$name: ready"
      return 0
    fi
    sleep 1
    attempts=$((attempts - 1))
  done
  die "$name did not become ready"
}

ensure_ollama() {
  if curl -fsS -m 2 http://127.0.0.1:11434/api/version >/dev/null 2>&1; then
    echo "ollama: already serving; no duplicate instance started"
    return 0
  fi

  if loaded "$OLLAMA_APP_LABEL"; then
    echo "ollama: using the existing Ollama app launchd service"
    launchctl kickstart "$GUI_DOMAIN/$OLLAMA_APP_LABEL"
  else
    bootstrap_if_needed "$OLLAMA_OWNED_LABEL"
    launchctl kickstart "$GUI_DOMAIN/$OLLAMA_OWNED_LABEL"
  fi
  wait_for_url ollama http://127.0.0.1:11434/api/version
}

[[ -d "$RUNTIME_DIR" ]] || die "runtime directory does not exist: $RUNTIME_DIR"
[[ -d "$LAUNCHD_DIR" ]] || die "generated launchd directory does not exist: $LAUNCHD_DIR (run install.sh)"
command -v launchctl >/dev/null 2>&1 || die "launchctl is required on macOS"
command -v curl >/dev/null 2>&1 || die "curl is required"

ensure_ollama
bootstrap_if_needed "$ROUTER_LABEL"
launchctl kickstart -k "$GUI_DOMAIN/$ROUTER_LABEL"
wait_for_url litellm http://127.0.0.1:4000/health/liveliness
