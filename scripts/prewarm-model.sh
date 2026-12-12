#!/usr/bin/env bash
set -euo pipefail
umask 077

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
RUNTIME_DIR="${LITELLM_RUNTIME_DIR:-$REPO_ROOT/.runtime}"
LITELLM_BASE_URL="${LITELLM_BASE_URL:-http://127.0.0.1:4000}"
OLLAMA_BASE_URL="${OLLAMA_BASE_URL:-http://127.0.0.1:11434}"
KEEP_ALIVE="${LITELLM_PREWARM_KEEP_ALIVE:-4h}"
READY_TIMEOUT="${LITELLM_PREWARM_TIMEOUT_SECONDS:-90}"
ADAPTIVE_POLICY="${RUNTIME_DIR}/adaptive_policy.py"
ADAPTIVE_STATE="${LITELLM_ADAPTIVE_STATE:-$RUNTIME_DIR/adaptive-state.json}"
UID_="$(id -u)"
GUI_DOMAIN="gui/$UID_"

die() {
  echo "litellm-prewarm: $*" >&2
  exit 1
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || die "$1 is required"
}

loaded() {
  launchctl print "$GUI_DOMAIN/$1" >/dev/null 2>&1
}

wait_for_url() {
  local name="$1"
  local url="$2"
  local attempts="$READY_TIMEOUT"
  while (( attempts > 0 )); do
    if curl -fsS --max-time 2 "$url" >/dev/null 2>&1; then
      return 0
    fi
    sleep 1
    attempts=$((attempts - 1))
  done
  die "$name did not become ready within ${READY_TIMEOUT}s"
}

start_managed_service() {
  local label="$1"
  local plist="$RUNTIME_DIR/launchd/$label.plist"

  if ! loaded "$label"; then
    [[ -f "$plist" ]] || die "$label is not loaded and its generated plist is missing: $plist"
    if ! launchctl bootstrap "$GUI_DOMAIN" "$plist" >/dev/null 2>&1 && ! loaded "$label"; then
      die "could not load launchd service $label"
    fi
  fi

  launchctl enable "$GUI_DOMAIN/$label" >/dev/null 2>&1 || true
  launchctl kickstart "$GUI_DOMAIN/$label" >/dev/null 2>&1 ||
    die "could not kickstart launchd service $label"
}

ensure_ollama() {
  if curl -fsS --max-time 2 "$OLLAMA_BASE_URL/api/version" >/dev/null 2>&1; then
    return 0
  fi

  if loaded com.ollama.ollama; then
    start_managed_service com.ollama.ollama
  elif loaded local.ollama.serve; then
    start_managed_service local.ollama.serve
  else
    start_managed_service local.ollama.serve
  fi
  wait_for_url ollama "$OLLAMA_BASE_URL/api/version"
}

ensure_litellm() {
  if curl -fsS --max-time 2 "$LITELLM_BASE_URL/health/liveliness" >/dev/null 2>&1; then
    return 0
  fi

  start_managed_service local.litellm.router
  wait_for_url litellm "$LITELLM_BASE_URL/health/liveliness"
}

read_master_key() {
  if [[ -n "${LITELLM_MASTER_KEY:-}" ]]; then
    return 0
  fi

  local env_file="$RUNTIME_DIR/.env"
  [[ -r "$env_file" ]] || die "LITELLM_MASTER_KEY is unset and runtime env is missing: $env_file"
  LITELLM_MASTER_KEY="$(sed -n 's/^LITELLM_MASTER_KEY=//p' "$env_file" | head -n 1)"
  [[ -n "$LITELLM_MASTER_KEY" ]] || die "LITELLM_MASTER_KEY is missing from $env_file"
  export LITELLM_MASTER_KEY
}

registered_model() {
  local config="$RUNTIME_DIR/config.yaml"
  [[ -r "$config" ]] || die "runtime LiteLLM config is missing: $config"

  awk '
    /^[[:space:]]*-[[:space:]]*model_name:/ {
      in_model = 1
      next
    }
    in_model && /model:[[:space:]]*ollama_chat\// {
      line = $0
      sub(/^.*ollama_chat\//, "", line)
      sub(/[[:space:]]+#.*$/, "", line)
      print line
      exit
    }
  ' "$config"
}

json_has_model() {
  local response="$1"
  local expected="$2"
  python3 - "$response" "$expected" <<'PY'
import json
import sys

path, expected = sys.argv[1:]
try:
    payload = json.loads(open(path, encoding="utf-8").read())
except (OSError, ValueError):
    raise SystemExit(1)

models = payload.get("models", [])
raise SystemExit(0 if any(item.get("name") == expected for item in models) else 1)
PY
}

model_loaded() {
  local response="$1"
  local expected="$2"
  python3 - "$response" "$expected" <<'PY'
import json
import sys

path, expected = sys.argv[1:]
try:
    payload = json.loads(open(path, encoding="utf-8").read())
except (OSError, ValueError):
    raise SystemExit(1)

models = payload.get("models", [])
raise SystemExit(0 if any(item.get("name") == expected for item in models) else 1)
PY
}

wait_for_loaded_model() {
  local ps_file="$1"
  local expected="$2"
  local attempts="$READY_TIMEOUT"
  while (( attempts > 0 )); do
    if curl -fsS --max-time 3 "$OLLAMA_BASE_URL/api/ps" >"$ps_file" 2>/dev/null &&
      model_loaded "$ps_file" "$expected"; then
      return 0
    fi
    sleep 1
    attempts=$((attempts - 1))
  done
  return 1
}

prewarm_via_litellm() {
  local model="$1"
  local temp_dir="$2"
  local curl_config
  local response
  local curl_error
  local status

  curl_config="$temp_dir/request.conf"
  response="$temp_dir/response.json"
  curl_error="$temp_dir/curl.err"

  cat >"$curl_config" <<EOF
url = "$LITELLM_BASE_URL/v1/chat/completions"
request = "POST"
header = "Authorization: Bearer $LITELLM_MASTER_KEY"
header = "Content-Type: application/json"
data = "{\"model\":\"auto\",\"messages\":[{\"role\":\"user\",\"content\":\"Reply with exactly: OK\"}],\"max_tokens\":1,\"temperature\":0,\"stream\":false,\"keep_alive\":\"$KEEP_ALIVE\"}"
output = "$response"
write-out = "%{http_code}"
connect-timeout = 5
max-time = "$READY_TIMEOUT"
silent
show-error
EOF

  status="$(curl --config "$curl_config" 2>"$curl_error" || true)"
  if [[ "$status" != 2* ]]; then
    if [[ -s "$curl_error" ]]; then
      die "LiteLLM prewarm request failed (HTTP ${status:-unknown}): $(head -n 1 "$curl_error")"
    fi
    die "LiteLLM prewarm request failed (HTTP ${status:-unknown})"
  fi

  if ! wait_for_loaded_model "$temp_dir/ps.json" "$model"; then
    die "prewarm returned HTTP $status, but $model did not appear in Ollama /api/ps within ${READY_TIMEOUT}s"
  fi
}

adaptive_plan() {
  [[ -x "$(command -v python3)" ]] || return 0
  [[ -r "$ADAPTIVE_POLICY" ]] || return 0
  python3 "$ADAPTIVE_POLICY" prewarm-plan \
    --config "$RUNTIME_DIR/config.yaml" \
    --state "$ADAPTIVE_STATE" \
    --registered-model "$REGISTERED_MODEL" \
    --json
}

unload_registered_model() {
  local curl_config="$1"
  cat >"$curl_config" <<EOF
url = "$OLLAMA_BASE_URL/api/generate"
request = "POST"
header = "Content-Type: application/json"
data = "{\"model\":\"$REGISTERED_MODEL\",\"keep_alive\":0,\"prompt\":\"\"}"
connect-timeout = 3
max-time = 10
silent
show-error
EOF
  curl --config "$curl_config" >/dev/null 2>&1 ||
    die "adaptive memory-pressure unload failed for $REGISTERED_MODEL"
}

require_command curl
require_command launchctl
require_command python3

[[ -d "$RUNTIME_DIR" ]] || die "runtime directory does not exist: $RUNTIME_DIR"
ensure_ollama
ensure_litellm

REGISTERED_MODEL="$(registered_model)"
[[ -n "$REGISTERED_MODEL" ]] || die "LiteLLM config has no registered model_name: auto Ollama mapping"

TEMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/litellm-prewarm-check.XXXXXX")" ||
  die "could not create a private temporary directory"
trap 'rm -rf "$TEMP_DIR"' EXIT
TAGS_FILE="$TEMP_DIR/tags.json"
PS_FILE="$TEMP_DIR/ps.json"

curl -fsS --max-time 5 "$OLLAMA_BASE_URL/api/tags" >"$TAGS_FILE" 2>/dev/null ||
  die "Ollama model inventory is unavailable"
json_has_model "$TAGS_FILE" "$REGISTERED_MODEL" ||
  die "registered auto model $REGISTERED_MODEL is not present in Ollama /api/tags"

if curl -fsS --max-time 3 "$OLLAMA_BASE_URL/api/ps" >"$PS_FILE" 2>/dev/null &&
  model_loaded "$PS_FILE" "$REGISTERED_MODEL"; then
  exit 0
fi

PLAN_FILE="$TEMP_DIR/adaptive-plan.json"
if adaptive_plan >"$PLAN_FILE" 2>/dev/null; then
  PLAN_ACTION="$(python3 - "$PLAN_FILE" <<'PY'
import json
import sys

try:
    payload = json.load(open(sys.argv[1], encoding="utf-8"))
except (OSError, ValueError):
    raise SystemExit(1)
print(payload.get("action", "prewarm"))
PY
  )" || PLAN_ACTION="prewarm"
  case "$PLAN_ACTION" in
    skip)
      exit 0
      ;;
    unload)
      unload_registered_model "$TEMP_DIR/unload.conf"
      exit 0
      ;;
    prewarm) ;;
    *) die "adaptive prewarm returned an invalid action: $PLAN_ACTION" ;;
  esac
fi

read_master_key
prewarm_via_litellm "$REGISTERED_MODEL" "$TEMP_DIR"
