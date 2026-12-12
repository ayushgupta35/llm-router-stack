<div align="center">
  <img src="assets/ollama-litellm-router.svg" alt="Ollama LiteLLM Router: a local-first model gateway for macOS" width="900">
</div>

<h1 align="center">Ollama LiteLLM Router</h1>

<p align="center">
  A local-first <strong>Ollama + LiteLLM</strong> gateway for macOS, with
  optional OpenRouter routing and one stable model contract for OpenCode,
  Claude Code, Hermes, Cline, and the Lite CLI.
</p>

<p align="center">
  <a href="https://github.com/ayushgupta35/ollama-litellm-router/actions/workflows/validate.yml"><img src="https://github.com/ayushgupta35/ollama-litellm-router/actions/workflows/validate.yml/badge.svg" alt="Validation workflow"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Apache--2.0-6f42c1.svg" alt="Apache License 2.0"></a>
  <a href="https://www.apple.com/macos/"><img src="https://img.shields.io/badge/platform-macOS-f05a28.svg" alt="macOS"></a>
</p>

This repository packages a reproducible **local LLM gateway** for Apple
Silicon Macs. Ollama runs local models, LiteLLM provides an OpenAI-compatible
and Anthropic-compatible API, OpenRouter supplies optional cloud fallbacks,
launchd keeps the services available, and PostgreSQL stores bounded usage
records. The default client-facing model is `auto`.

> **Scope:** tracked files contain source scripts, safe configuration
> templates, documentation, and validation. Credentials, generated runtime
> state, logs, databases, virtual environments, and model files are ignored.

## Why this project

| Capability | What it provides |
|---|---|
| Local-first gateway | Ollama inference behind LiteLLM at `localhost:4000` |
| Automatic routing | `auto` selects a local model and can use configured cloud fallbacks |
| Adaptive policy | Hardware-aware routing, bounded prefix reuse, context shaping, and safe prewarm decisions |
| Client compatibility | OpenCode, Claude Code, Hermes, Cline/VS Code, and Lite CLI |
| macOS operations | launchd-managed services, safe restarts, and no duplicate daemons |
| Low-latency sessions | command-triggered prewarming before supported CLIs start |
| Usage controls | PostgreSQL-backed records with 90-day exact-row retention |
| Open-source workflow | templates, secret scans, shell validation, and CI |

## Architecture

```mermaid
flowchart LR
    C[OpenCode / Claude Code / Hermes / Cline / Lite CLI] -->|local API| L[LiteLLM]
    L -->|ollama_chat| O[Ollama]
    O --> M[Local models]
    L -. optional fallback .-> R[OpenRouter]
    L -->|usage records| P[(PostgreSQL)]
    D[launchd] --> L
    D --> O
    W[CLI wrappers] -. service checks + prewarm .-> L
```

By default, `auto` uses the selected local Ollama deployment. The optional
OpenRouter onboarding script enables LiteLLM's heuristic complexity router:
simple and medium requests stay local, while complex or reasoning requests
can use the configured local/cloud pool. Cloud credentials remain server-side.
See [docs/architecture.md](docs/architecture.md) and
[docs/openrouter.md](docs/openrouter.md). The optional policy layer is
described in [docs/adaptive.md](docs/adaptive.md); LiteLLM remains the only
source of token, cost, and usage observability.

## Model catalog

These are the public-friendly IDs exposed by the packaged configuration. The
live runtime may expose only the models that have been installed or enabled.

| Public model ID | Route | Availability |
|---|---|---|
| `auto` | LiteLLM automatic routing | Default; always present |
| `Qwen 2.5 Coder 3B` | Local Ollama | Default local deployment |
| `Amazon Ergo` | OpenRouter | Optional cloud onboarding |
| `DeepSeek V4.1 Flash 1017` | OpenRouter | Optional cloud onboarding |
| `Claude Haiku 5.5` | OpenRouter | Optional cloud onboarding |
| `Nemotron 3.5 Lightning (Free)` | OpenRouter | Optional cloud onboarding |
| `GPT-OSS 120B` | OpenRouter | Optional cloud onboarding |

Clients use these friendly IDs and never need raw Ollama tags or an
OpenRouter credential. See [docs/local-models.md](docs/local-models.md) for
generic local imports and [docs/openrouter.md](docs/openrouter.md) for cloud
setup.

## Supported clients

| Client | Protocol | Guide |
|---|---|---|
| Cline in VS Code | OpenAI-compatible | [docs/cline.md](docs/cline.md) |
| OpenCode | OpenAI-compatible | [docs/opencode.md](docs/opencode.md) |
| Claude Code | Anthropic Messages | [docs/claude-code.md](docs/claude-code.md) |
| Hermes Agent | OpenAI-compatible | [docs/hermes.md](docs/hermes.md) |
| Lite CLI / Codex | LiteLLM CLI | [docs/lite-cli.md](docs/lite-cli.md) |

All supported clients call the local LiteLLM endpoint. The OpenCode catalog
uses one provider and mirrors the discoverable LiteLLM model IDs.

## Quick start

### Prerequisites

- macOS with a logged-in user session
- Homebrew and Python 3.11+
- `curl` and `launchctl`
- Ollama, or permission for the installer to install it
- PostgreSQL (the installer can install or reuse the Homebrew service)

### Install

```bash
git clone https://github.com/ayushgupta35/ollama-litellm-router.git
cd ollama-litellm-router
./scripts/install.sh
```

The installer creates an ignored `.runtime/` directory, renders LiteLLM
configuration, starts or reuses PostgreSQL and launchd agents, and can install
the `opencode`, `claude`, and `hermes` prewarm wrappers. It does not commit
credentials or download arbitrary model weights.

Choose a different local Ollama deployment during installation:

```bash
OLLAMA_MODEL=qwen2.5-coder:7b ./scripts/install.sh
```

### Verify

```bash
./.runtime/status.sh
./scripts/validate.sh
./scripts/check-secrets.sh
git diff --check
```

For a harmless authenticated completion, load the runtime key only into the
environment:

```bash
set -a
source .runtime/.env
set +a
curl -fsS http://127.0.0.1:4000/v1/chat/completions \
  -H "Authorization: Bearer $LITELLM_MASTER_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model":"auto","messages":[{"role":"user","content":"Reply with exactly: OK"}],"stream":false}'
```

Never paste credentials into tracked files, shell history, screenshots, or
issues.

## Configuration and runtime boundaries

- `config/config.example.yaml` is the safe LiteLLM template.
- `scripts/` contains installation, lifecycle, prewarm, import, and validation
  tools.
- `docs/` contains client, routing, retention, and operational guides.
- `docs/adaptive.md` documents the opt-in privacy controls and adaptive
  decision layer around LiteLLM.
- `.runtime/` is ignored generated state: environment files, virtualenv,
  rendered configuration, launchd plists, logs, backups, and transient data.
- Ollama model storage and PostgreSQL data remain outside Git.

To relocate generated state, set the same runtime directory for installation
and later wrapper invocations:

```bash
export LITELLM_RUNTIME_DIR="$HOME/.local/share/ollama-litellm-router"
./scripts/install.sh
```

The root `.env` is also ignored and can be used as a user-editable credential
file. The live launchd service reads the runtime `.env`.

## OpenRouter onboarding

OpenRouter is optional. Add a credential named `OpenRouter`, then run:

```bash
./scripts/configure-openrouter.sh enable
./.runtime/start-router.sh
```

The script fetches current official pricing, keeps the local route intact,
creates a rollback backup, and exposes friendly cloud aliases. Gemini
Hydrogen is intentionally not included because that name does not identify a
unique current OpenRouter model. See [docs/openrouter.md](docs/openrouter.md).

## Prewarm and operations

The wrappers reuse the launchd-managed LiteLLM and Ollama services, check
model residency, and send one minimal warm-up request only when needed before
starting the real client. The default bounded keep-alive is four hours; set
`LITELLM_PREWARM_KEEP_ALIVE` or `LITELLM_PREWARM_SKIP=1` when appropriate.
See [docs/prewarm.md](docs/prewarm.md).

LiteLLM records usage in PostgreSQL. Exact spend-log rows are retained for 90
days and cleaned daily; aggregate usage is retained separately. The default
listeners bind to loopback. Do not expose them to a network without adding
authentication, TLS, and an access-control boundary. See
[docs/retention.md](docs/retention.md).

## Lite CLI and keyless login

The optional official `litellm[cli]` package supports API-key access and
browser-based OAuth authorization-code + PKCE through `lite login --pkce`.
PKCE requires the proxy's supported login discovery flow; it does not copy an
OpenRouter key into a client. See [docs/lite-cli.md](docs/lite-cli.md).

## Security and privacy

Read [SECURITY.md](SECURITY.md) before reporting a vulnerability. Never commit
`.env`, `.runtime/`, logs, databases, virtual environments, model files,
launchd output, or API credentials. Provider credentials stay in LiteLLM, not
in client catalogs.

## Discoverability and canonical links

The canonical public repository is
<https://github.com/ayushgupta35/ollama-litellm-router>. Search engines may
take time to crawl a new or recently renamed public repository; no indexing
time is guaranteed. See [docs/discoverability.md](docs/discoverability.md) for
canonical links and release hygiene.

## Maintenance and contribution

Update the pinned LiteLLM version in `requirements.txt` and `dependencies.env`
together, then run the repository checks. See
[CONTRIBUTING.md](CONTRIBUTING.md) for the documentation, security, and
validation workflow.

To remove generated router state without uninstalling Homebrew, Ollama, or
PostgreSQL:

```bash
./scripts/uninstall.sh --yes
```

This repository is licensed under the
[Apache License 2.0](LICENSE), with copyright held by Ayush Gupta, 2026.
