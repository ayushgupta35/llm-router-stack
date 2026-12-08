#!/usr/bin/env bash
set -euo pipefail
umask 077

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
RUNTIME_DIR="${LITELLM_RUNTIME_DIR:-$REPO_ROOT/.runtime}"
CONFIG="$RUNTIME_DIR/config.yaml"
MODEL_TAG="${1:-}"
NUM_CTX="${2:-}"
UID_="$(id -u)"
GUI_DOMAIN="gui/$UID_"

die() {
  echo "set-active-model: $*" >&2
  exit 1
}

[[ "$MODEL_TAG" =~ ^[A-Za-z0-9._:/-]+$ ]] ||
  die "usage: $0 MODEL_TAG [NUM_CTX]"
[[ -r "$CONFIG" ]] || die "runtime config is missing: $CONFIG"

if [[ -z "$NUM_CTX" ]]; then
  case "$MODEL_TAG" in
    qwen2.5-coder:3b) NUM_CTX=12288 ;;
    qwen2.5-coder:7b) NUM_CTX=12288 ;;
    qwen2.5-coder:14b) NUM_CTX=16384 ;;
    *) NUM_CTX=12288 ;;
  esac
fi
[[ "$NUM_CTX" =~ ^[0-9]+$ && "$NUM_CTX" -ge 1024 ]] ||
  die "NUM_CTX must be an integer of at least 1024"

command -v curl >/dev/null 2>&1 || die "curl is required"
command -v python3 >/dev/null 2>&1 || die "python3 is required"
command -v launchctl >/dev/null 2>&1 || die "launchctl is required"

TAGS="$(mktemp "${TMPDIR:-/tmp}/set-active-model-tags.XXXXXX")"
trap 'rm -f "$TAGS"' EXIT
curl -fsS --max-time 5 http://127.0.0.1:11434/api/tags >"$TAGS" ||
  die "Ollama model inventory is unavailable"
python3 - "$TAGS" "$MODEL_TAG" <<'PY'
import json
import sys

payload = json.load(open(sys.argv[1], encoding="utf-8"))
expected = sys.argv[2]
if not any(item.get("name") == expected for item in payload.get("models", [])):
    raise SystemExit(f"requested model is not installed: {expected}")
PY

python3 - "$CONFIG" "$MODEL_TAG" "$NUM_CTX" <<'PY'
from pathlib import Path
import re
import shutil
import sys

config_path = Path(sys.argv[1])
model_tag = sys.argv[2]
num_ctx_value = sys.argv[3]
text = config_path.read_text(encoding="utf-8")
pattern = re.compile(r"(?ms)^  - model_name: auto\s*\n.*?(?=^  - model_name:|\Z)")
match = pattern.search(text)
if match is None:
    raise SystemExit("model_name: auto block not found")
block = match.group(0)
updated, model_count = re.subn(
    r"(?m)^(\s+model:\s+ollama_chat/)[^\s#]+",
    rf"\g<1>{model_tag}",
    block,
    count=1,
)
if model_count != 1:
    raise SystemExit("auto block does not contain one Ollama model mapping")
updated, ctx_count = re.subn(
    r"(?m)^(\s+num_ctx:\s*)\d+",
    rf"\g<1>{num_ctx_value}",
    updated,
    count=1,
)
if ctx_count != 1:
    raise SystemExit("auto block does not contain one num_ctx setting")
backup = config_path.with_name(config_path.name + ".bak")
shutil.copy2(config_path, backup)
config_path.write_text(text[:match.start()] + updated + text[match.end():], encoding="utf-8")
PY

launchctl kickstart -k "$GUI_DOMAIN/local.litellm.router" >/dev/null 2>&1 ||
  die "could not restart LiteLLM after changing the active model"
for _ in $(seq 1 90); do
  if curl -fsS --max-time 2 http://127.0.0.1:4000/health/liveliness >/dev/null 2>&1; then
    echo "active model: $MODEL_TAG (num_ctx=$NUM_CTX)"
    exit 0
  fi
  sleep 1
done
die "LiteLLM did not become ready after changing the active model"
