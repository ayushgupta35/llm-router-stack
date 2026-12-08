#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
RUNTIME_DIR="${LITELLM_RUNTIME_DIR:-$REPO_ROOT/.runtime}"
UID_="$(id -u)"
GUI_DOMAIN="gui/$UID_"
ok=0

show_agent() {
  local label="$1"
  local pid
  if launchctl print "$GUI_DOMAIN/$label" >/dev/null 2>&1; then
    pid="$(launchctl print "$GUI_DOMAIN/$label" | awk '/^[[:space:]]*pid = /{print $3; exit}')"
    if [[ -n "$pid" ]]; then
      printf '%s: running (pid %s)\n' "$label" "$pid"
    else
      printf '%s: loaded, not currently running\n' "$label"
      ok=1
    fi
  else
    printf '%s: not loaded\n' "$label"
    ok=1
  fi
}

show_agent local.litellm.router
if launchctl print "$GUI_DOMAIN/com.ollama.ollama" 2>/dev/null |
  grep -q 'state = running'; then
  show_agent com.ollama.ollama
else
  show_agent local.ollama.serve
fi

if command -v pg_isready >/dev/null 2>&1 && pg_isready -q -h 127.0.0.1 -p 5432; then
  echo "postgres: ready"
else
  echo "postgres: not ready"
  ok=1
fi

if curl -fsS -m 3 http://127.0.0.1:11434/api/version >/dev/null 2>&1; then
  echo "ollama: ready"
else
  echo "ollama: not ready"
  ok=1
fi

if curl -fsS -m 3 http://127.0.0.1:4000/health/liveliness >/dev/null 2>&1; then
  echo "litellm: ready"
else
  echo "litellm: not ready"
  ok=1
fi

exit "$ok"
