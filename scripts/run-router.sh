#!/usr/bin/env bash
set -euo pipefail

RUNTIME_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$RUNTIME_DIR"

if [[ ! -r .env ]]; then
  echo "runtime .env is missing: $RUNTIME_DIR/.env" >&2
  exit 1
fi
if [[ ! -x .venv/bin/litellm ]]; then
  echo "LiteLLM is not installed in $RUNTIME_DIR/.venv" >&2
  exit 1
fi
if [[ ! -f config.yaml ]]; then
  echo "runtime config is missing: $RUNTIME_DIR/config.yaml" >&2
  exit 1
fi

wait_for() {
  local name="$1"
  shift
  local attempts=120
  while (( attempts > 0 )); do
    if "$@" >/dev/null 2>&1; then
      return 0
    fi
    sleep 1
    attempts=$((attempts - 1))
  done
  echo "timed out waiting for $name" >&2
  return 1
}

if command -v pg_isready >/dev/null 2>&1; then
  wait_for postgres pg_isready -q -h 127.0.0.1 -p 5432
else
  echo "pg_isready is not on PATH; check the Homebrew PostgreSQL service" >&2
  exit 1
fi
wait_for ollama curl -fsS -m 2 http://127.0.0.1:11434/api/version

# shellcheck disable=SC1091
set -a
. ./.env
set +a

export PYTHONPATH="$RUNTIME_DIR${PYTHONPATH:+:$PYTHONPATH}"
export LITELLM_ADAPTIVE_CONFIG="${LITELLM_ADAPTIVE_CONFIG:-$RUNTIME_DIR/config.yaml}"
export LITELLM_ADAPTIVE_STATE="${LITELLM_ADAPTIVE_STATE:-$RUNTIME_DIR/adaptive-state.json}"
export LITELLM_ADAPTIVE_ENABLED="${LITELLM_ADAPTIVE_ENABLED:-1}"

exec .venv/bin/litellm --config config.yaml --host 127.0.0.1 --port 4000
