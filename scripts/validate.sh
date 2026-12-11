#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
required=(
  README.md
  assets/ollama-litellm-router.svg
  CONTRIBUTING.md
  SECURITY.md
  LICENSE
  dependencies.env
  .env.example
  .gitignore
  requirements.txt
  config/config.example.yaml
  docs/architecture.md
  docs/local-models.md
  docs/lite-cli.md
  docs/openrouter.md
  docs/cline.md
  docs/opencode.md
  docs/claude-code.md
  docs/hermes.md
  docs/retention.md
  docs/discoverability.md
  deploy/launchd/local.ollama.serve.plist.template
  deploy/launchd/local.litellm.router.plist.template
  scripts/install.sh
  scripts/run-router.sh
  scripts/start-router.sh
  scripts/stop-router.sh
  scripts/status.sh
  scripts/uninstall.sh
  scripts/prewarm-model.sh
  scripts/client-wrapper.sh
  scripts/install-wrappers.sh
  scripts/uninstall-wrappers.sh
  scripts/set-active-model.sh
  scripts/configure-openrouter.sh
  scripts/import-qwen3-hivemind.sh
  scripts/check-secrets.sh
)

for relative in "${required[@]}"; do
  [[ -f "$ROOT/$relative" ]] || {
    echo "missing required file: $relative" >&2
    exit 1
  }
done

for script in "$ROOT"/scripts/*.sh; do
  bash -n "$script"
done

if command -v ruby >/dev/null 2>&1; then
  ruby -e 'require "yaml"; YAML.load_file(ARGV.fetch(0))' \
    "$ROOT/config/config.example.yaml"
else
  echo "ruby not found; skipped YAML parser check"
fi

if command -v plutil >/dev/null 2>&1; then
  plutil -lint "$ROOT/deploy/launchd/local.ollama.serve.plist.template" >/dev/null
  plutil -lint "$ROOT/deploy/launchd/local.litellm.router.plist.template" >/dev/null
else
  echo "plutil not found; skipped launchd plist parser check"
fi

grep -q 'model_name: auto' "$ROOT/config/config.example.yaml"
grep -q 'maximum_spend_logs_retention_period: "90d"' "$ROOT/config/config.example.yaml"
grep -q 'maximum_spend_logs_retention_interval: "1d"' "$ROOT/config/config.example.yaml"
grep -q 'num_ctx: 12288' "$ROOT/config/config.example.yaml"
grep -q 'request_timeout: 900' "$ROOT/config/config.example.yaml"
grep -q 'auto' "$ROOT/docs/cline.md"
grep -q 'localhost:4000/v1' "$ROOT/docs/opencode.md"
grep -q 'localhost:4000/v1' "$ROOT/docs/claude-code.md"
grep -q 'localhost:4000/v1' "$ROOT/docs/hermes.md"
grep -q 'Tracked files contain templates and scripts only' "$ROOT/docs/architecture.md"
grep -q 'docs/prewarm.md' "$ROOT/README.md"
grep -q 'docs/openrouter.md' "$ROOT/README.md"
grep -q 'docs/lite-cli.md' "$ROOT/README.md"
grep -q 'docs/discoverability.md' "$ROOT/README.md"
grep -q 'ayushgupta35/ollama-litellm-router' "$ROOT/README.md"
grep -q 'CONTRIBUTING.md' "$ROOT/README.md"
grep -q 'SECURITY.md' "$ROOT/README.md"
grep -q 'Apache License 2.0' "$ROOT/README.md"
grep -q 'Copyright 2026 Ayush Gupta' "$ROOT/LICENSE"
grep -q 'lite login --pkce' "$ROOT/docs/lite-cli.md"
grep -q 'macOS Keychain' "$ROOT/docs/lite-cli.md"
grep -q 'LITELLM_PROXY_API_KEY' "$ROOT/docs/lite-cli.md"
grep -q 'keep_alive' "$ROOT/scripts/prewarm-model.sh"
grep -q '/api/ps' "$ROOT/scripts/prewarm-model.sh"
grep -q 'prewarm wrapper' "$ROOT/scripts/client-wrapper.sh"
grep -q 'OLLAMA_CONTEXT_LENGTH' "$ROOT/deploy/launchd/local.ollama.serve.plist.template"
grep -q 'amazon/ergo-1.0' "$ROOT/config/config.example.yaml"
grep -q 'deepseek/deepseek-v4.1-flash-1017' "$ROOT/config/config.example.yaml"
grep -q 'anthropic/claude-haiku-5.5' "$ROOT/config/config.example.yaml"
grep -q 'nvidia/nemotron-3.5-lightning:free' "$ROOT/config/config.example.yaml"
grep -q 'openai/gpt-oss-120b' "$ROOT/config/config.example.yaml"
grep -q 'Qwen 2.5 Coder 3B' "$ROOT/config/config.example.yaml"
grep -q 'Amazon Ergo' "$ROOT/config/config.example.yaml"
grep -q 'DeepSeek V4.1 Flash 1017' "$ROOT/config/config.example.yaml"
grep -q 'Claude Haiku 5.5' "$ROOT/config/config.example.yaml"
grep -q 'Nemotron 3.5 Lightning (Free)' "$ROOT/config/config.example.yaml"
grep -q 'GPT-OSS 120B' "$ROOT/config/config.example.yaml"
grep -q 'Qwen3 8B Hivemind Instruct Q4_K_M (Imported)' "$ROOT/config/config.example.yaml"
grep -q 'Qwen3 8B Hivemind Instruct Q4_K_M (Imported)' "$ROOT/docs/local-models.md"
grep -q 'Qwen 2.5 Coder 7B Abliterated Q4_K_M' "$ROOT/README.md"
grep -q 'Qwen3.5 9B Abliterated Q4_K_S' "$ROOT/README.md"
grep -q 'Qwen 2.5 Coder 7B Abliterated Q4_K_M' "$ROOT/docs/opencode.md"
grep -q 'Qwen3.5 9B Abliterated Q4_K_S' "$ROOT/docs/opencode.md"
grep -q '25c95fbfe74e0fca6527076546033f68c79b879c5a2c0c9252e937c59f251c26' "$ROOT/scripts/import-qwen3-hivemind.sh"
grep -q 'Qwen3 8B Hivemind Instruct Q4_K_M (Imported)' "$ROOT/scripts/import-qwen3-hivemind.sh"
grep -q 'Gemini Hydrogen' "$ROOT/docs/openrouter.md"
grep -q 'litellm_credential_name' "$ROOT/scripts/configure-openrouter.sh"
grep -q '"discoverable": True' "$ROOT/scripts/configure-openrouter.sh"
grep -q 'qwen2.5-coder:3b' "$ROOT/config/config.example.yaml"
grep -q 'cache_read_input_token_cost: 0' "$ROOT/config/config.example.yaml"
grep -q 'https://openrouter.ai/api/v1/models' "$ROOT/config/config.example.yaml"
grep -q 'cache_creation_input_token_cost' "$ROOT/scripts/configure-openrouter.sh"
grep -q 'pricing_fetched_at' "$ROOT/scripts/configure-openrouter.sh"
[[ "$(grep -c '^  - model_name:' "$ROOT/config/config.example.yaml")" -eq 1 ]]
grep -q 'model_name: auto' "$ROOT/config/config.example.yaml"
grep -q '"model": "litellm/auto"' "$ROOT/docs/opencode.md"
grep -q '"auto": {' "$ROOT/docs/opencode.md"
grep -q '"enabled_providers": \["litellm"\]' "$ROOT/docs/opencode.md"
grep -q 'ANTHROPIC_MODEL="auto"' "$ROOT/docs/claude-code.md"
grep -q 'provider (`LiteLLM`) and the eight' "$ROOT/docs/hermes.md"
grep -q 'excluded_providers:' "$ROOT/docs/hermes.md"
grep -q 'does not expose a supported user setting' "$ROOT/docs/claude-code.md"
if grep -R -n -E 'auto-(3b|7b|14b)|local-qwen-coder' \
  "$ROOT/README.md" "$ROOT/config" "$ROOT/docs" "$ROOT/scripts" \
  --exclude='validate.sh' >/dev/null 2>&1; then
  echo "client-visible model aliases remain in package files" >&2
  exit 1
fi

echo "repository validation passed"
