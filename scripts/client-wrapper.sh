#!/usr/bin/env bash
set -euo pipefail

# litellm-ollama-stack prewarm wrapper
CLIENT_NAME="$(basename -- "$0")"
STACK_ROOT="${LITELLM_STACK_ROOT:-$HOME/litellm-ollama-stack}"
RUNTIME_DIR="${LITELLM_RUNTIME_DIR:-$STACK_ROOT/.runtime}"
REAL_BIN="$HOME/.local/bin/${CLIENT_NAME}.real"

case "$CLIENT_NAME" in
  opencode|claude|hermes) ;;
  *) echo "litellm-wrapper: unsupported command name: $CLIENT_NAME" >&2; exit 64 ;;
esac

[[ -x "$RUNTIME_DIR/prewarm-model.sh" ]] ||
  { echo "litellm-wrapper: prewarm helper is missing: $RUNTIME_DIR/prewarm-model.sh" >&2; exit 1; }
[[ -x "$REAL_BIN" ]] ||
  { echo "litellm-wrapper: real $CLIENT_NAME binary is missing: $REAL_BIN" >&2; exit 1; }

if [[ "${LITELLM_PREWARM_SKIP:-0}" != "1" ]]; then
  "$RUNTIME_DIR/prewarm-model.sh"
fi

exec "$REAL_BIN" "$@"
