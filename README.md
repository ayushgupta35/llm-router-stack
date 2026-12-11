# Ollama LiteLLM Router

A reproducible macOS router for local and optional cloud model traffic
through [LiteLLM](https://github.com/BerriAI/litellm), with
[Ollama](https://ollama.com/) for local inference and PostgreSQL-backed usage
records.

The project gives Cline, OpenCode, Claude Code, Hermes, and the optional Lite
CLI one stable model contract: `auto`. LiteLLM keeps provider credentials and
model selection server-side, while the clients use an OpenAI-compatible or
Anthropic-compatible local endpoint.

> **Scope:** This repository contains source scripts, safe configuration
> templates, and documentation. Generated runtime state, credentials, logs,
> virtual environments, databases, and model files are intentionally ignored.

## Highlights

- **Local-first inference:** LiteLLM routes `auto` to an Ollama coding model.
- **Optional cloud fallback:** the OpenRouter onboarding script can add
  discoverable friendly aliases and a complexity-based cloud pool.
- **Command-triggered prewarm:** wrappers ensure launchd services are healthy
  and load the local model before `opencode`, `claude`, or `hermes` starts.
- **One-folder layout:** tracked source stays in the repository; generated
  state lives in an ignored runtime directory.
- **Operational safeguards:** no duplicate daemons, bounded model keep-alive,
  PostgreSQL retention limits, rollback backups, and secret scans.

## Architecture

```mermaid
flowchart LR
    Clients[Cline / OpenCode / Claude / Hermes / Lite CLI] -->|local API| L[LiteLLM proxy]
    L -->|ollama_chat| O[Ollama]
    O --> M[Local model]
    L -. optional complexity routing .-> R[OpenRouter]
    L -->|usage logs| P[(PostgreSQL)]
    D[launchd] --> L
    D --> O
```

By default, the router is local-only: `auto` points to the selected Ollama
deployment. OpenRouter is opt-in and requires a server-side LiteLLM credential
named `OpenRouter`. When enabled, simple and medium requests remain local;
complex and reasoning tiers can use the configured local/cloud pool, with local
fallbacks for provider failures. See [docs/openrouter.md](docs/openrouter.md).

## Supported clients

| Client | Protocol | Notes |
|---|---|---|
| Cline in VS Code | OpenAI-compatible | Configure the `OpenAI Compatible` provider. |
| OpenCode | OpenAI-compatible | One LiteLLM provider with `auto` and friendly aliases. |
| Claude Code | Anthropic Messages | Uses the gateway root; LiteLLM serves `/v1/messages`. |
| Hermes Agent | OpenAI-compatible | Custom provider, streaming enabled, reasoning disabled for the local route. |
| Lite CLI / Codex | LiteLLM CLI | Optional key-based or PKCE login; see [docs/lite-cli.md](docs/lite-cli.md). |

Client-specific setup is documented in [docs](docs/):
[Cline](docs/cline.md), [OpenCode](docs/opencode.md),
[Claude Code](docs/claude-code.md), and [Hermes](docs/hermes.md).

## Quick start

### Prerequisites

- macOS with a logged-in user session
- Homebrew
- Python 3.11 or newer
- `curl` and `launchctl`
- Ollama, or permission for the installer to install it
- One supported client, if you plan to use the client wrappers

PostgreSQL is installed or reused by the installer through Homebrew. The
installer does not download model weights unless Ollama needs them for the
selected model.

### Install

```bash
git clone https://github.com/ayushgupta35/ollama-litellm-router.git
cd ollama-litellm-router
./scripts/install.sh
```

The installer:

1. Creates an ignored `.runtime/` directory.
2. Generates a runtime-only LiteLLM key if one does not already exist.
3. Starts or reuses PostgreSQL and the router-managed launchd agents.
4. Creates a LiteLLM virtual environment and renders the runtime config.
5. Installs the `opencode`, `claude`, and `hermes` prewarm wrappers.

The default local deployment is `qwen2.5-coder:3b` behind the public model id
`auto`. To choose another installed or downloadable Ollama tag at first
install:

```bash
OLLAMA_MODEL=qwen2.5-coder:7b ./scripts/install.sh
```

The installer preserves an existing runtime environment and configuration. It
does not overwrite credentials or silently replace a running service.

### Verify

```bash
./.runtime/status.sh
./scripts/validate.sh
./scripts/check-secrets.sh
git diff --check
```

For a harmless authenticated completion, load the runtime key into the
environment without putting it in shell arguments:

```bash
set -a
source .runtime/.env
set +a
LITELLM_BASE_URL="${LITELLM_BASE_URL:-http://127.0.0.1:4000}"
curl -fsS "$LITELLM_BASE_URL/v1/chat/completions" \
  -H "Authorization: Bearer $LITELLM_MASTER_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model":"auto","messages":[{"role":"user","content":"Reply with exactly: OK"}],"stream":false}'
```

`LITELLM_BASE_URL` is optional in this example; set it to the proxy address
when using a non-default runtime location or port. Never paste the key into
tracked files, command history, issue reports, or screenshots.

## Configuration and runtime layout

The repository contains:

- `config/config.example.yaml`: safe LiteLLM configuration template.
- `deploy/launchd/*.template`: launchd templates rendered for the current host.
- `scripts/`: installer, lifecycle, prewarm, model-switch, and validation tools.
- `docs/`: client, routing, retention, and operational guides.
- `dependencies.env`: tracked, non-secret package and service contract.

The installer-generated `.runtime/` directory is ignored and contains:

- `.env` with the LiteLLM key and database URL
- `.venv` and generated launchd plists
- rendered `config.yaml`
- service logs, backups, and transient state

To keep runtime state elsewhere, set the same path for install and later
wrapper invocations:

```bash
export LITELLM_RUNTIME_DIR="$HOME/.local/share/ollama-litellm-router"
./scripts/install.sh
```

The root `.env` is also ignored and is useful as a user-editable credential
template. The live launchd service reads the runtime `.env`; do not assume the
root file changes a running installation.

## Model catalog and `auto`

The public contract is intentionally small:

- `auto`: local-first automatic routing.
- `Qwen 2.5 Coder 3B`: the default local alias after cloud onboarding.
- `Qwen3 8B Hivemind Instruct Q4_K_M (Imported)`: optional local GGUF import.
- `Amazon Ergo`
- `DeepSeek V4.1 Flash 1017`
- `Claude Haiku 5.5`
- `Nemotron 3.5 Lightning (Free)`
- `GPT-OSS 120B`

The five cloud aliases are available only after the opt-in OpenRouter setup.
Underlying Ollama and OpenRouter ids remain in LiteLLM configuration; clients
do not need provider credentials or raw upstream ids.

To import the optional Qwen3 local model from its pinned public Hugging Face
GGUF and add it to the explicit catalog and complexity router pool:

```bash
./scripts/import-qwen3-hivemind.sh
```

The import is documented in [docs/local-models.md](docs/local-models.md). The
GGUF is downloaded only into ignored runtime storage; it is never committed.

Change the private local deployment behind `auto` without changing clients:

```bash
./.runtime/set-active-model.sh qwen2.5-coder:3b 12288
./.runtime/set-active-model.sh qwen2.5-coder:7b 12288
```

The script validates the Ollama tag, backs up the runtime config, restarts only
LiteLLM, and leaves the public model id as `auto`.

## OpenRouter onboarding

1. Add an OpenRouter key to LiteLLM's credential store with the exact name
   `OpenRouter`.
2. Run the repository-managed onboarding script:

   ```bash
   ./scripts/configure-openrouter.sh enable
   ./.runtime/start-router.sh
   ```

3. Verify the authenticated `/v1/models` response and test explicit aliases
   with harmless prompts.

The script fetches current pricing from the official OpenRouter catalog,
preserves the local deployment, and creates a rollback backup before changing
the runtime config. Gemini Hydrogen is not included because the requested name
does not identify one unique current OpenRouter model. Details and rollback are
in [docs/openrouter.md](docs/openrouter.md).

## Prewarm and latency

`scripts/install-wrappers.sh` places wrappers before the real client binaries
in `PATH`. On invocation, each wrapper:

1. Reuses or kickstarts the existing launchd services.
2. Confirms the registered `auto` deployment.
3. Checks Ollama `/api/ps`.
4. Sends one minimal warm-up request only when the model is not resident.
5. Waits for residency before handing arguments to the real client.

The default keep-alive is four hours. This trades idle memory for lower first
prompt latency; set `LITELLM_PREWARM_KEEP_ALIVE` or
`LITELLM_PREWARM_SKIP=1` when appropriate. See [docs/prewarm.md](docs/prewarm.md).

## Observability and retention

LiteLLM records request usage in PostgreSQL. Exact request rows are retained
for 90 days and cleaned daily; aggregate usage tables are retained longer.
See [docs/retention.md](docs/retention.md).

Useful local checks:

```bash
./.runtime/status.sh
curl -fsS http://127.0.0.1:11434/api/version
curl -fsS http://127.0.0.1:4000/health/liveliness
pg_isready -h 127.0.0.1 -p 5432
```

The default listeners bind to loopback. Do not expose them directly to a
network without adding authentication, TLS, and an access-control boundary.

## Lite CLI and keyless login

The official `litellm[cli]` package can be installed in an isolated user-local
environment. It supports:

- API-key access through `LITELLM_PROXY_API_KEY`.
- Browser-based OAuth authorization-code + PKCE through
  `lite login --pkce`, with the credential stored in the operating system
  keychain when available.

PKCE requires the proxy's CLI-auth discovery endpoint and a configured identity
provider or LiteLLM login flow. It does not create another virtual key and does
not expose the OpenRouter credential. See [docs/lite-cli.md](docs/lite-cli.md).

## Troubleshooting

- **401 from a client:** verify the runtime key source and endpoint; do not
  copy the key into client config committed to git.
- **Slow first prompt:** confirm the wrapper resolves first with
  `type -a opencode`, `type -a claude`, or `type -a hermes`, then inspect
  `/api/ps` and [docs/prewarm.md](docs/prewarm.md).
- **Claude Code path errors:** keep `ANTHROPIC_BASE_URL` at the gateway root,
  not `/v1`; Claude appends `/v1/messages`.
- **Missing cloud models:** verify the LiteLLM credential is named
  `OpenRouter`, rerun the onboarding script, and inspect its rollback backup.
- **Service conflict:** use `.runtime/status.sh`; do not start a second
  Ollama or LiteLLM process manually.

## Security and privacy

Read [SECURITY.md](SECURITY.md) before reporting a vulnerability. Never commit
`.env`, `.runtime/`, logs, databases, model files, launchd output, or API
credentials. The OpenRouter key remains in LiteLLM's credential store and is
not copied into client configuration.

## Maintenance and cleanup

Update the pinned LiteLLM version in `requirements.txt` and
`dependencies.env` together, then rerun the repository checks. Refresh cloud
pricing by rerunning the OpenRouter onboarding script.

To remove generated router state without uninstalling Homebrew, Ollama, or
PostgreSQL:

```bash
./scripts/uninstall.sh --yes
```

This removes the ignored runtime directory and its credentials. Review the
script before running it on a shared machine.

## Contributing and license

See [CONTRIBUTING.md](CONTRIBUTING.md) for the documentation and validation
workflow. The repository is licensed under the
[Apache License 2.0](LICENSE), with copyright held by Ayush Gupta, 2026.
