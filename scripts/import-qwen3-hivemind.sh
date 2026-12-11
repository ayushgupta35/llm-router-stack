#!/usr/bin/env bash
set -euo pipefail
umask 077

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
RUNTIME_DIR="${LITELLM_RUNTIME_DIR:-$REPO_ROOT/.runtime}"
IMPORT_DIR="$RUNTIME_DIR/imports/qwen3-hivemind-q4km"
GGUF_FILE="$IMPORT_DIR/Qwen3-8B-Hivemind-Inst-Hrtic-Ablit-Uncensored-Q4_K_M-imat.gguf"
MODELFILE="$IMPORT_DIR/Modelfile"
CONFIG_FILE="$RUNTIME_DIR/config.yaml"
MODEL_TAG="qwen3-hivemind-q4km:imported"
FRIENDLY_NAME="Qwen3 8B Hivemind Instruct Q4_K_M (Imported)"
SOURCE_URL="https://huggingface.co/DavidAU/Qwen3-8B-Hivemind-Instruct-Heretic-Abliterated-Uncensored-NEO-Imatrix-GGUF/resolve/main/Qwen3-8B-Hivemind-Inst-Hrtic-Ablit-Uncensored-Q4_K_M-imat.gguf?download=true"
SOURCE_FILE="Qwen3-8B-Hivemind-Inst-Hrtic-Ablit-Uncensored-Q4_K_M-imat.gguf"
SOURCE_SHA256="25c95fbfe74e0fca6527076546033f68c79b879c5a2c0c9252e937c59f251c26"
SOURCE_SIZE=4669552000
NUM_CTX="${QWEN3_HIVEMIND_NUM_CTX:-12288}"
LITELLM_HEALTH_URL="${LITELLM_BASE_URL:-http://127.0.0.1:4000}/health/liveliness"

die() {
  echo "import-qwen3-hivemind: $*" >&2
  exit 1
}

[[ "$(uname -s)" == "Darwin" ]] || die "this script supports macOS only"
command -v curl >/dev/null 2>&1 || die "curl is required"
command -v ollama >/dev/null 2>&1 || die "ollama is required"
command -v python3 >/dev/null 2>&1 || die "python3 is required"
[[ -r "$CONFIG_FILE" ]] || die "runtime LiteLLM config is missing: $CONFIG_FILE"
[[ "$NUM_CTX" =~ ^[0-9]+$ && "$NUM_CTX" -ge 1024 ]] ||
  die "QWEN3_HIVEMIND_NUM_CTX must be an integer of at least 1024"

mkdir -p "$IMPORT_DIR"
available_kb="$(df -Pk "$RUNTIME_DIR" | awk 'NR == 2 { print $4 }')"
required_kb=$(( (SOURCE_SIZE + 8 * 1024 * 1024 * 1024) / 1024 ))
[[ "$available_kb" =~ ^[0-9]+$ && "$available_kb" -ge "$required_kb" ]] ||
  die "insufficient disk space for the imported model and Ollama copy"

if [[ -f "$GGUF_FILE" ]]; then
  current_size="$(stat -f '%z' "$GGUF_FILE")"
  if [[ "$current_size" -gt "$SOURCE_SIZE" ]]; then
    rm -f "$GGUF_FILE"
  fi
fi

if [[ ! -f "$GGUF_FILE" || "$(stat -f '%z' "$GGUF_FILE")" != "$SOURCE_SIZE" ]]; then
  echo "downloading $SOURCE_FILE"
  curl -L --fail --retry 3 --retry-delay 3 --continue-at - --output "$GGUF_FILE" "$SOURCE_URL"
fi

actual_size="$(stat -f '%z' "$GGUF_FILE")"
[[ "$actual_size" == "$SOURCE_SIZE" ]] ||
  die "downloaded file size $actual_size does not match expected $SOURCE_SIZE"
actual_sha256="$(shasum -a 256 "$GGUF_FILE" | awk '{ print $1 }')"
[[ "$actual_sha256" == "$SOURCE_SHA256" ]] ||
  die "downloaded file hash does not match the pinned source hash"

cat >"$MODELFILE" <<EOF
FROM $GGUF_FILE

PARAMETER num_ctx $NUM_CTX
EOF

if ! ollama show "$MODEL_TAG" >/dev/null 2>&1; then
  ollama create "$MODEL_TAG" -f "$MODELFILE"
fi

python3 - "$CONFIG_FILE" "$FRIENDLY_NAME" "$MODEL_TAG" "$SOURCE_URL" "$SOURCE_FILE" "$SOURCE_SHA256" "$NUM_CTX" <<'PY'
from pathlib import Path
import shutil
import sys

try:
    import yaml
except ImportError as exc:
    raise SystemExit(f"PyYAML is required: {exc}")

config_path, friendly_name, model_tag, source_url, source_file, source_sha256, num_ctx = sys.argv[1:]
config_path = Path(config_path)
config = yaml.safe_load(config_path.read_text(encoding="utf-8")) or {}
model_list = config.get("model_list")
if not isinstance(model_list, list):
    raise SystemExit("runtime config model_list must be a YAML list")

entry = {
    "model_name": friendly_name,
    "litellm_params": {
        "model": f"ollama_chat/{model_tag}",
        "api_base": "http://localhost:11434",
        "num_ctx": int(num_ctx),
        "additional_drop_params": ["reasoning_effort", "thinking"],
        "input_cost_per_token": 0,
        "output_cost_per_token": 0,
        "cache_read_input_token_cost": 0,
        "cache_creation_input_token_cost": 0,
    },
    "model_info": {
        "id": friendly_name,
        "discoverable": True,
        "imported_local": True,
        "source_url": source_url,
        "source_file": source_file,
        "source_sha256": source_sha256,
    },
}

replaced = False
new_model_list = []
for row in model_list:
    if row.get("model_name") == friendly_name:
        if not replaced:
            new_model_list.append(entry)
            replaced = True
        continue
    new_model_list.append(row)
if not replaced:
    insert_at = next(
        (index + 1 for index, row in enumerate(new_model_list)
         if row.get("model_name") == "Qwen 2.5 Coder 3B"),
        len(new_model_list),
    )
    new_model_list.insert(insert_at, entry)
config["model_list"] = new_model_list

auto = next((row for row in new_model_list if row.get("model_name") == "auto"), None)
auto_params = (auto or {}).get("litellm_params") or {}
router_config = auto_params.get("complexity_router_config")
if isinstance(router_config, dict):
    tiers = router_config.setdefault("tiers", {})
    for tier in ("COMPLEX", "REASONING"):
        values = tiers.setdefault(tier, [])
        if friendly_name not in values:
            values.append(friendly_name)

backup = config_path.with_name(config_path.name + ".bak-qwen3-hivemind")
if not backup.exists():
    shutil.copy2(config_path, backup)
config_path.write_text(yaml.safe_dump(config, sort_keys=False, width=140), encoding="utf-8")
print("registered:", friendly_name)
print("auto local pool:", "updated" if isinstance(router_config, dict) else "unchanged (no complexity router)")
PY

launchctl kickstart -k "gui/$(id -u)/local.litellm.router" >/dev/null 2>&1 ||
  die "could not restart LiteLLM after registering the imported model"
for _ in $(seq 1 90); do
  if curl -fsS --max-time 2 "$LITELLM_HEALTH_URL" >/dev/null 2>&1; then
    echo "imported model ready: $FRIENDLY_NAME"
    exit 0
  fi
  sleep 1
done
die "LiteLLM did not become ready after registration"
