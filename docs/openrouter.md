# OpenRouter cloud onboarding

The local clients continue to use only the public LiteLLM model `auto`. Cloud
models are internal LiteLLM deployments selected by the complexity router; they
are marked `discoverable: false` and do not become client picker entries.

## Exact catalog mapping

These IDs were resolved from `https://openrouter.ai/api/v1/models` on
2026-12-07:

| Requested name | OpenRouter model ID | Status |
|---|---|---|
| Amazon Ergo | `amazon/ergo-1.0` | Registered by the onboarding script |
| DeepSeek V4.1 Flash 1017 | `deepseek/deepseek-v4.1-flash-1017` | Registered by the onboarding script |
| Claude Haiku 5.5 | `anthropic/claude-haiku-5.5` | Registered by the onboarding script |
| Nemotron 3.5 Lightning (free) | `nvidia/nemotron-3.5-lightning:free` | Registered by the onboarding script |
| gpt-oss-120b | `openai/gpt-oss-120b` | Registered by the onboarding script |
| Gemini Hydrogen | — | Not registered: the catalog currently has both `~google/gemini-hydrogen-latest` and `google/gemini-4-hydrogen`, so the requested name is ambiguous |

## Enable

Add or verify the LiteLLM UI/database credential named exactly `OpenRouter`.
The key is never copied into this repository or passed as a command-line
argument. Then run:

```bash
~/litellm-ollama-stack/scripts/configure-openrouter.sh
~/litellm-router/start-router.sh
```

The script verifies the named credential through LiteLLM, preserves the current
local Ollama deployment as `local-auto`, adds the five exact OpenRouter model
IDs, and changes public `auto` to `auto_router/complexity_router`.

The policy is deliberately local-first:

- `SIMPLE` and `MEDIUM` use `local-auto`.
- `COMPLEX` and `REASONING` may select from all five registered cloud models.
- Classifier failure defaults to `local-auto`.
- A cloud provider failure falls back to `local-auto`.
- Prompts containing `LITELLM CLOUD` or `LITELLM ESCALATE` explicitly enter the cloud-eligible `COMPLEX` tier.

This is a deterministic heuristic router and does not call a second classifier
model. Cloud use is therefore limited to the configured complex/reasoning
policy rather than every trivial prompt.

## Verify and rollback

Use the stack master key already loaded by the wrapper environment; never print
it:

```bash
curl http://127.0.0.1:4000/v1/models
~/litellm-router/status.sh
```

The internal aliases intentionally reject direct client calls because they are
undiscoverable. Connection tests should therefore route a temporary `auto`
complexity tier to one alias at a time, with fallback disabled, and then restore
the runtime config. The public `/v1/models` catalog should continue to expose
only `auto`.

Before changing the runtime file, the script creates
`~/litellm-router/config.yaml.bak-openrouter`. To restore the previous local
configuration:

```bash
~/litellm-ollama-stack/scripts/configure-openrouter.sh rollback
~/litellm-router/start-router.sh
```

The runtime config and LiteLLM database are machine state and are intentionally
not committed.
