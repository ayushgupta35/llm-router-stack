#!/usr/bin/env bash
set -euo pipefail
umask 077

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
RUNTIME_DIR="${LITELLM_RUNTIME_DIR:-$REPO_ROOT/.runtime}"
RESTART=0

usage() {
  echo "usage: $0 [--restart]" >&2
  exit 64
}

if [[ "${1:-}" == "--restart" ]]; then
  RESTART=1
elif [[ -n "${1:-}" ]]; then
  usage
fi

die() {
  echo "enable-adaptive: $*" >&2
  exit 1
}

[[ -r "$RUNTIME_DIR/config.yaml" ]] || die "runtime config is missing: $RUNTIME_DIR/config.yaml"
command -v python3 >/dev/null 2>&1 || die "python3 is required"

cp "$REPO_ROOT/scripts/adaptive_policy.py" "$RUNTIME_DIR/adaptive_policy.py"
cp "$REPO_ROOT/scripts/run-router.sh" "$RUNTIME_DIR/run-router.sh"
cp "$REPO_ROOT/scripts/prewarm-model.sh" "$RUNTIME_DIR/prewarm-model.sh"
chmod 700 "$RUNTIME_DIR/adaptive_policy.py"
chmod 700 "$RUNTIME_DIR/run-router.sh" "$RUNTIME_DIR/prewarm-model.sh"

python3 - "$RUNTIME_DIR/config.yaml" <<'PY'
from pathlib import Path
import shutil
import sys

path = Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
entry = "    - adaptive_policy.proxy_handler_instance"
if "adaptive_policy.proxy_handler_instance" not in text:
    marker = "  request_timeout: 900\n"
    if marker not in text:
        raise SystemExit("could not find litellm_settings.request_timeout in runtime config")
    shutil.copy2(path, path.with_name(path.name + ".bak-adaptive"))
    text = text.replace(marker, marker + "  callbacks:\n" + entry + "\n", 1)
    path.write_text(text, encoding="utf-8")
PY

echo "adaptive policy enabled in $RUNTIME_DIR"

if (( RESTART )); then
  command -v launchctl >/dev/null 2>&1 || die "launchctl is required for --restart"
  launchctl kickstart -k "gui/$(id -u)/local.litellm.router" >/dev/null 2>&1 ||
    die "could not restart LiteLLM"
  for _ in $(seq 1 90); do
    if curl -fsS --max-time 2 http://127.0.0.1:4000/health/liveliness >/dev/null 2>&1; then
      echo "LiteLLM: ready"
      exit 0
    fi
    sleep 1
  done
  die "LiteLLM did not become ready after restart"
fi
