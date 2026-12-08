#!/usr/bin/env bash
set -euo pipefail
umask 077

RUNTIME_DIR="${LITELLM_RUNTIME_DIR:-$HOME/litellm-router}"
LITELLM_BASE_URL="${LITELLM_BASE_URL:-http://127.0.0.1:4000}"
CONFIG_FILE="$RUNTIME_DIR/config.yaml"
BACKUP_FILE="$RUNTIME_DIR/config.yaml.bak-openrouter"
CREDENTIAL_NAME="${LITELLM_OPENROUTER_CREDENTIAL_NAME:-OpenRouter}"
ACTION="${1:-enable}"

die() {
  echo "configure-openrouter: $*" >&2
  exit 1
}

[[ "$(uname -s)" == "Darwin" ]] || die "this script supports macOS only"
command -v python3 >/dev/null 2>&1 || die "python3 is required"
command -v curl >/dev/null 2>&1 || die "curl is required"
[[ -r "$RUNTIME_DIR/.env" ]] || die "runtime env is missing: $RUNTIME_DIR/.env"
[[ -r "$CONFIG_FILE" ]] || die "runtime LiteLLM config is missing: $CONFIG_FILE"

# shellcheck disable=SC1091
set -a
. "$RUNTIME_DIR/.env"
set +a
[[ -n "${LITELLM_MASTER_KEY:-}" ]] || die "LITELLM_MASTER_KEY is missing from $RUNTIME_DIR/.env"

if [[ "$ACTION" == "rollback" ]]; then
  [[ -r "$BACKUP_FILE" ]] || die "no OpenRouter backup exists: $BACKUP_FILE"
  cp -p "$BACKUP_FILE" "$CONFIG_FILE"
  echo "restored $CONFIG_FILE from $BACKUP_FILE"
  exit 0
fi

[[ "$ACTION" == "enable" ]] || die "usage: $0 [enable|rollback]"

python3 - "$LITELLM_BASE_URL" "$CREDENTIAL_NAME" "$CONFIG_FILE" "$BACKUP_FILE" <<'PY'
import json
import os
import shutil
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

try:
    import yaml
except ImportError as exc:
    raise SystemExit(f"PyYAML is required: {exc}")

base_url, credential_name, config_path, backup_path = sys.argv[1:]
base_url = base_url.rstrip("/")
headers = {"Authorization": f"Bearer {os.environ['LITELLM_MASTER_KEY']}"}
credential_path = "/credentials/by_name/" + urllib.parse.quote(credential_name, safe="")

request = urllib.request.Request(base_url + credential_path, headers=headers)
try:
    with urllib.request.urlopen(request, timeout=15) as response:
        credential = json.load(response)
except (urllib.error.HTTPError, urllib.error.URLError, TimeoutError) as exc:
    raise SystemExit(f"could not verify LiteLLM credential {credential_name!r}: {type(exc).__name__}") from exc

if credential.get("display_name") != credential_name and credential.get("credential_name") != credential_name:
    raise SystemExit(f"LiteLLM credential {credential_name!r} was not found")

path = Path(config_path)
backup = Path(backup_path)
if not backup.exists():
    shutil.copy2(path, backup)

config = yaml.safe_load(path.read_text(encoding="utf-8")) or {}
model_list = config.get("model_list")
if not isinstance(model_list, list):
    raise SystemExit("runtime config model_list must be a YAML list")

cloud_models = [
    ("cloud-openrouter-amazon-ergo", "amazon/ergo-1.0"),
    ("cloud-openrouter-deepseek-v4-1-flash-1017", "deepseek/deepseek-v4.1-flash-1017"),
    ("cloud-openrouter-claude-haiku-5-5", "anthropic/claude-haiku-5.5"),
    ("cloud-openrouter-nemotron-3-5-lightning-free", "nvidia/nemotron-3.5-lightning:free"),
    ("cloud-openrouter-gpt-oss-120b", "openai/gpt-oss-120b"),
]
cloud_aliases = [alias for alias, _ in cloud_models]

existing_auto = next((row for row in model_list if row.get("model_name") == "auto"), None)
existing_local = next((row for row in model_list if row.get("model_name") == "local-auto"), None)
if existing_local is None and existing_auto:
    params = dict(existing_auto.get("litellm_params") or {})
    if not str(params.get("model", "")).startswith("ollama_chat/"):
        raise SystemExit("existing auto deployment is not an Ollama model and local-auto is absent")
    existing_local = {"model_name": "local-auto", "litellm_params": params}
    existing_local["model_info"] = {"id": "local-auto", "discoverable": False}
elif existing_local is None:
    raise SystemExit("could not find an existing local Ollama deployment to preserve")

local_params = dict(existing_local.get("litellm_params") or {})
if not str(local_params.get("model", "")).startswith("ollama_chat/"):
    raise SystemExit("local-auto must point to an Ollama deployment")
local_info = dict(existing_local.get("model_info") or {})
local_info.update({"id": "local-auto", "discoverable": False})
local_entry = {"model_name": "local-auto", "litellm_params": local_params, "model_info": local_info}

router_config = {
    "classifier_type": "heuristic",
    "default_model": "local-auto",
    "classifier_fallback": "default_model",
    "tiers": {
        "SIMPLE": "local-auto",
        "MEDIUM": "local-auto",
        "COMPLEX": cloud_aliases,
        "REASONING": cloud_aliases,
    },
    "keyword_tier_rules": [
        {"keywords": ["LITELLM CLOUD", "LITELLM ESCALATE"], "tier": "COMPLEX"},
    ],
}
router_entry = {
    "model_name": "auto",
    "litellm_params": {
        "model": "auto_router/complexity_router",
        "complexity_router_config": router_config,
    },
}

cloud_entries = []
for alias, model_id in cloud_models:
    cloud_entries.append(
        {
            "model_name": alias,
            "litellm_params": {
                "model": f"openrouter/{model_id}",
                "litellm_credential_name": credential_name,
                "timeout": 120,
                "drop_params": True,
            },
            "model_info": {"id": alias, "discoverable": False},
        }
    )

removed = {"auto", "local-auto", *cloud_aliases}
other_entries = [row for row in model_list if row.get("model_name") not in removed]
config["model_list"] = [router_entry, local_entry, *cloud_entries, *other_entries]

router_settings = dict(config.get("router_settings") or {})
router_settings.setdefault("routing_strategy", "simple-shuffle")
router_settings.setdefault("num_retries", 1)
fallbacks = list(router_settings.get("fallbacks") or [])
fallback_map = {}
for item in fallbacks:
    if isinstance(item, dict):
        fallback_map.update(item)
for alias in cloud_aliases:
    fallback_map[alias] = ["local-auto"]
router_settings["fallbacks"] = [{key: value} for key, value in fallback_map.items()]
config["router_settings"] = router_settings

path.write_text(yaml.safe_dump(config, sort_keys=False, width=140), encoding="utf-8")
print("configured auto complexity router with local-auto default and", len(cloud_entries), "OpenRouter deployments")
print("credential:", credential_name)
PY

echo "backup: $BACKUP_FILE"
echo "restart LiteLLM with scripts/start-router.sh, then verify /v1/models and the cloud aliases"
