# OpenCode setup

OpenCode is configured as an OpenAI-compatible client of the local LiteLLM
proxy. It exposes one LiteLLM provider with three labeled groups: LiteLLM
auto, local Ollama, and OpenRouter. Every choice still calls localhost
LiteLLM; the OpenRouter credential remains server-side.
The `provider` object intentionally contains exactly one provider (`litellm`)
with the eight friendly model entries shown below; do not add direct Ollama,
OpenRouter, or underlying-model providers here.

## Install

The official installer is:

```bash
curl -fsSL https://opencode.ai/install | bash
export PATH="$HOME/.opencode/bin:$PATH"
```

OpenCode also documents the Homebrew V2 tap and npm package at
<https://opencode.ai/docs/>.

## Configure

Create the user-level configuration file
`~/.config/opencode/opencode.json`:

```json
{
  "$schema": "https://opencode.ai/config.json",
  "model": "litellm/auto",
  "provider": {
    "litellm": {
      "name": "LiteLLM (auto, OpenRouter, Local Ollama)",
      "env": ["LITELLM_MASTER_KEY"],
      "npm": "@ai-sdk/openai-compatible",
      "api": "http://localhost:4000/v1",
      "models": {
        "auto": {
          "name": "LiteLLM auto"
        },
        "Qwen 2.5 Coder 3B": {
          "name": "Local Ollama: Qwen 2.5 Coder 3B"
        },
        "Qwen3 8B Hivemind Instruct Q4_K_M (Imported)": {
          "name": "Local Ollama: Qwen3 8B Hivemind Instruct Q4_K_M (Imported)"
        },
        "Qwen 2.5 Coder 7B Abliterated Q4_K_M": {
          "name": "Local Ollama: Qwen 2.5 Coder 7B Abliterated Q4_K_M"
        },
        "Qwen3.5 9B Abliterated Q4_K_S": {
          "name": "Local Ollama: Qwen3.5 9B Abliterated Q4_K_S"
        },
        "Amazon Ergo": {
          "name": "OpenRouter: Amazon Ergo"
        },
        "DeepSeek V4.1 Flash 1017": {
          "name": "OpenRouter: DeepSeek V4.1 Flash 1017"
        },
        "Claude Haiku 5.5": {
          "name": "OpenRouter: Claude Haiku 5.5"
        },
        "Nemotron 3.5 Lightning (Free)": {
          "name": "OpenRouter: Nemotron 3.5 Lightning (Free)"
        },
        "GPT-OSS 120B": {
          "name": "OpenRouter: GPT-OSS 120B"
        }
      }
    }
  },
  "enabled_providers": ["litellm"]
}
```

`enabled_providers` is an OpenCode catalog allowlist, not just a default
selection. With the value above, built-in OpenCode free, Anthropic, OpenAI,
and other provider entries are not selectable; `opencode models litellm`
should print the ten entries above when the optional models are enabled in
LiteLLM. The local GGUF entries are not direct providers and still call
LiteLLM.

Export `LITELLM_MASTER_KEY` from the runtime `.env` created by the router
installer before starting OpenCode. Keep the value out of this repository and
do not paste it into shell history or documentation.

## Verify

```bash
opencode --version
opencode run --model litellm/auto "Reply with exactly: OK"
```

The request should be routed through `http://localhost:4000/v1`; do not start a
second LiteLLM or Ollama service. When `opencode` resolves to the router wrapper,
it ensures both services are ready and prewarms `auto` before the command
starts. See [prewarm.md](prewarm.md).
