# OpenCode setup

OpenCode is configured as an OpenAI-compatible client of the local LiteLLM
proxy. It uses the same stable `auto` model alias as Cline. The example below
uses the V1 schema emitted by the current official installer.
The `provider` object intentionally contains exactly one provider (`litellm`)
and exactly one model (`auto`); do not add Ollama, OpenRouter, or
underlying-model entries here.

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
      "name": "Local LiteLLM",
      "env": ["LITELLM_MASTER_KEY"],
      "npm": "@ai-sdk/openai-compatible",
      "api": "http://localhost:4000/v1",
      "models": {
        "auto": {
          "name": "auto"
        }
      }
    }
  },
  "enabled_providers": ["litellm"]
}
```

`enabled_providers` is an OpenCode catalog allowlist, not just a default
selection. With the value above, built-in OpenCode free, Anthropic, OpenAI,
and other provider entries are not selectable; `opencode models` should print
only `litellm/auto`.

Export `LITELLM_MASTER_KEY` from the runtime `.env` created by the stack
installer before starting OpenCode. Keep the value out of this repository and
do not paste it into shell history or documentation.

## Verify

```bash
opencode --version
opencode run --model litellm/auto "Reply with exactly: OK"
```

The request should be routed through `http://localhost:4000/v1`; do not start a
second LiteLLM or Ollama service. When `opencode` resolves to the stack wrapper,
it ensures both services are ready and prewarms `auto` before the command
starts. See [prewarm.md](prewarm.md).
