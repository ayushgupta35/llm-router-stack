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
    L -->|complexity router for complex/reasoning prompts| R[OpenRouter/cloud]
    D[launchd agents] --> L
    D --> O
    D --> P
```

## Request path

Cline, OpenCode, and Hermes send OpenAI-compatible requests to LiteLLM. Claude
Code sends Anthropic Messages requests to the same `/v1` listener. Claude
Code's `ANTHROPIC_BASE_URL` is the gateway root because the CLI appends
`/v1/messages`; the effective API endpoint remains `http://localhost:4000/v1`.
LiteLLM exposes the stable `auto` alias through its supported complexity router.
Simple and medium requests use the local `Qwen 2.5 Coder 3B` Ollama deployment.
Complex and reasoning requests use a `simple-shuffle` pool containing that local
deployment and the registered OpenRouter deployments through the
existing LiteLLM credential named `OpenRouter`; provider failures fall back to
the local model. Those five cloud aliases are discoverable in the authenticated
LiteLLM model catalog, while `auto` remains the local-first default. LiteLLM
records usage in PostgreSQL.

The following measurements came from the M1 Pro 16 GB development Mac used to
build this stack. They are machine-specific observations, not guarantees:

| Observation | Measured result |
|---|---:|
| LiteLLM overhead for basic endpoints | roughly 10-50 ms |
| Warm short 3B streamed call through LiteLLM | about 0.4 s TTFT |
| 14B Cline-sized prompt, 6,834 input tokens | about 61.9 s prompt evaluation, 70.6 s total |
| 3B Cline-sized prompt, 6,807 input tokens | about 13.8 s TTFT |
| Same 3B prompt after exact prefix reuse | about 0.14 s TTFT |
| 3B model residency on this Mac | about 2.36 GB VRAM |

The first request after the model is unloaded pays the model-load cost. A warm
request can still spend most of its time evaluating a new long prompt; exact
prefix reuse is the much larger optimization when the serialized client prefix
is stable.

The command wrappers in [prewarm.md](prewarm.md) pay that model-load cost
during `opencode`, `claude`, or `hermes` startup instead of during the first
interactive prompt. They use a four-hour Ollama keep-alive by default and skip
the request when `/api/ps` already shows the registered model.

The active default is `qwen2.5-coder:3b` with a 12k context. Quality
experiments can change the private Ollama target behind `auto` with the
runtime model-switch script, but clients are never given another model id.

## Always-on services versus on-demand model memory

launchd keeps LiteLLM and the stack-owned Ollama server available at login.
The Ollama server is a lightweight HTTP process; the model is loaded into RAM
on demand and may be evicted after idle time. Keeping the server always on
avoids process startup overhead, while on-demand model loading avoids keeping a
large model resident continuously.

This trades lower idle RAM use for a cold-start delay. Larger models, longer
contexts, and concurrent requests increase memory pressure. The default 12k
context accommodates the observed Cline-sized prompt while reducing memory
pressure; see [prewarm.md](prewarm.md) for measured model trade-offs.

## Concurrency and scaling

This repository targets one local model on one Mac. Requests share the local
CPU/GPU and memory bandwidth; concurrency can reduce per-request throughput and
may cause model swapping or queueing. The optional OpenRouter onboarding adds
internal cloud deployments and an explicit complexity policy without changing
the public `auto` contract; see [openrouter.md](openrouter.md).

## Persistence

Persisted outside this git repository:

- PostgreSQL spend logs and daily aggregates.
- The Ollama model files and its runtime cache.
- Runtime `.env`, generated config, launchd plists, and service logs.

The raw `LiteLLM_SpendLogs` and `SpendLogDelivery` request rows are pruned after
90 days. Daily aggregate token/request/spend tables are retained for year-long
queries. See [retention.md](retention.md).
