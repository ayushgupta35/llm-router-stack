# Architecture and measured behavior

```mermaid
flowchart LR
    Cline[Cline in VS Code] -->|OpenAI-compatible /v1| L[LiteLLM proxy :4000]
    W[opencode / claude / hermes wrappers] -->|ensure services and prewarm auto| L
    OpenCode[OpenCode CLI] -->|OpenAI-compatible /v1| L
    Hermes[Hermes Agent] -->|OpenAI-compatible /v1| L
    Claude[Claude Code CLI] -->|Anthropic Messages /v1| L
    L -->|ollama_chat| O[Ollama :11434]
    O --> M[Local model in RAM]
    L -->|spend logs and aggregates| P[(Homebrew PostgreSQL)]
    L -. optional placeholder .-> R[OpenRouter/cloud]
    D[launchd agents] --> L
    D --> O
    D --> P
```

## Request path

Cline, OpenCode, and Hermes send OpenAI-compatible requests to LiteLLM. Claude
Code sends Anthropic Messages requests to the same `/v1` listener. Claude
Code's `ANTHROPIC_BASE_URL` is the gateway root because the CLI appends
`/v1/messages`; the effective API endpoint remains `http://localhost:4000/v1`.
LiteLLM maps the stable `auto` alias to the configured Ollama model, then
Ollama performs local inference. LiteLLM records usage in PostgreSQL. OpenRouter
is only a commented configuration placeholder; local-only operation does not
require a cloud key.

The following measurements came from the M1 Pro 16 GB development Mac used to
build this stack. They are machine-specific observations, not guarantees:

| Observation | Measured result |
|---|---:|
| LiteLLM overhead for basic endpoints | roughly 10-50 ms |
| Warm short local call | about 1.6 s |
| Ollama generation speed | about 10-11 tok/s |
| Cold model load after idle | about 9.5 s |
| Large Cline-sized prompt, first call | about 37 s |
| Same prompt after prefix reuse | about 1.3 s |

The first request after the model is unloaded pays the model-load cost. A warm
request can reuse model state and prompt prefixes, which explains the large
difference between the first and subsequent Cline-sized calls.

The command wrappers in [prewarm.md](prewarm.md) pay that model-load cost
during `opencode`, `claude`, or `hermes` startup instead of during the first
interactive prompt. They use a 30-minute Ollama keep-alive by default and
skip the request when `/api/ps` already shows the registered model.

## Always-on services versus on-demand model memory

launchd keeps LiteLLM and the stack-owned Ollama server available at login.
The Ollama server is a lightweight HTTP process; the model is loaded into RAM
on demand and may be evicted after idle time. Keeping the server always on
avoids process startup overhead, while on-demand model loading avoids keeping a
large model resident continuously.

This trades lower idle RAM use for a cold-start delay. Larger models, longer
contexts, and concurrent requests increase memory pressure. The default 16k
context is chosen for Cline's large system prompt, not as a performance
guarantee.

## Concurrency and scaling

This repository targets one local model on one Mac. Requests share the local
CPU/GPU and memory bandwidth; concurrency can reduce per-request throughput and
may cause model swapping or queueing. LiteLLM can expose multiple deployments
under the same `auto` alias, add retries/fallbacks, or route complex prompts to
a cloud deployment, but those policies are deliberately placeholders until
their cost, privacy, and latency are validated.

## Persistence

Persisted outside this git repository:

- PostgreSQL spend logs and daily aggregates.
- The Ollama model files and its runtime cache.
- Runtime `.env`, generated config, launchd plists, and service logs.

The raw `LiteLLM_SpendLogs` and `SpendLogDelivery` request rows are pruned after
90 days. Daily aggregate token/request/spend tables are retained for year-long
queries. See [retention.md](retention.md).
