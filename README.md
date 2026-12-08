# Local LiteLLM + Ollama stack

This repository packages a reproducible macOS stack for routing Cline,
OpenCode, Claude Code, and Hermes Agent requests through LiteLLM to one local
Ollama model, with PostgreSQL-backed LiteLLM usage logging. The stable model id
exposed to clients is `auto`; the installer renders it to the selected Ollama
model tag.

This repository intentionally contains no secrets, model files, PostgreSQL
data, virtual environments, logs, or machine-specific launchd paths.

## Quick start

Prerequisites:

- macOS with a logged-in user session.
- Homebrew.
- Python 3.11 or newer available as `python3`.
- Ollama installed or permission to let the installer install it.
- VS Code with Cline, or one of the documented CLI clients.

Install and start:

```bash
git clone <your-future-repository-url> litellm-ollama-stack
cd litellm-ollama-stack
./scripts/install.sh
```

The installer creates the ignored runtime directory
`~/litellm-ollama-stack/.runtime`, generates a runtime-only LiteLLM master key
if needed, creates a local PostgreSQL database, installs the pinned LiteLLM
version in a virtualenv, renders launchd plists, and starts the services. It
preserves an existing runtime `.env` and refuses to modify one that is missing
required keys. Set `LITELLM_RUNTIME_DIR` to relocate the runtime while keeping
the repository as the source of truth.

The one-folder layout keeps tracked templates and documentation in the
repository and machine-specific state in `.runtime/` (ignored by git):
`.env`, `.venv`, rendered config/plists, logs, and backups. To relocate that
state, export `LITELLM_RUNTIME_DIR` before running the installer and keep the
same value in the login-shell environment used by the client wrappers.

The tracked [`dependencies.env`](dependencies.env) records this non-secret
package/runtime contract; it is not a copy of `.runtime/.env`.

The default active model is `qwen2.5-coder:3b`, selected to keep full
Cline-sized prompt TTFT under 30 seconds on a 16 GB M1 Pro. Clients see only
the stable LiteLLM model id `auto`; LiteLLM alone chooses the underlying
Ollama tag.

The authenticated LiteLLM model catalog exposes `auto` plus the registered
friendly explicit aliases. Client configuration must keep all requests on the
local LiteLLM provider; it must not add direct Ollama/OpenRouter credentials or
raw underlying model tags.

The provider catalogs are constrained where the clients support it:
OpenCode uses `enabled_providers: ["litellm"]`, and Hermes excludes its
built-in provider slugs through `model_catalog.excluded_providers`. Claude Code
has no supported catalog-hide setting, so its built-in picker entries may
remain visible even though its configured endpoint and effective model are
only LiteLLM/`auto`. See the client guides for the exact settings and
limitations.

To select another Ollama tag on first install:

```bash
OLLAMA_MODEL=qwen2.5-coder:14b ./scripts/install.sh
```

The rendered runtime config is at
`~/litellm-ollama-stack/.runtime/config.yaml`. Edit that file for a deliberate
runtime change; do not commit it if it contains private settings.

After installation, switch the active `auto` route without editing YAML:

```bash
~/litellm-ollama-stack/.runtime/set-active-model.sh qwen2.5-coder:7b 12288
~/litellm-ollama-stack/.runtime/set-active-model.sh qwen2.5-coder:3b 12288
```

The switch script validates that the model is installed, creates
`config.yaml.bak`, restarts only LiteLLM, and waits for readiness. This is an
internal rollback control; it does not add another client-visible model.

The installer also installs command-triggered prewarm wrappers for
`opencode`, `claude`, and `hermes` in `~/.local/bin`. The wrappers leave the
real launchers available as `*.real`, verify the registered `auto` model, and
wait for it to be resident before handing off to the client. See
[docs/prewarm.md](docs/prewarm.md).

## Client setup

All clients use the same local proxy and model alias:

| Client | Guide |
|---|---|
| Cline in VS Code | [docs/cline.md](docs/cline.md) |
| Lite CLI and PKCE login | [docs/lite-cli.md](docs/lite-cli.md) |
| OpenRouter cloud onboarding | [docs/openrouter.md](docs/openrouter.md) |
| OpenCode | [docs/opencode.md](docs/opencode.md) |
| Claude Code CLI | [docs/claude-code.md](docs/claude-code.md) |
| Hermes Agent | [docs/hermes.md](docs/hermes.md) |

### Cline values

In Cline's provider settings, enter exactly:

| Field | Value |
|---|---|
| API Provider | `OpenAI Compatible` |
| Base URL | `http://localhost:4000/v1` |
| API Key | The runtime `LITELLM_MASTER_KEY` from `~/litellm-ollama-stack/.runtime/.env` |
| Model ID | `auto` |

See [docs/cline.md](docs/cline.md). The guide does not automate Cline secret
storage.

The CLI guides use environment/configuration mechanisms that reference the
runtime key without adding it to this repository. The optional official
`lite` CLI can also use a browser-based PKCE credential stored in macOS
Keychain; see [docs/lite-cli.md](docs/lite-cli.md). This does not change the
public `auto` route or expose the OpenRouter credential.

## How `auto` works

`auto` is a LiteLLM `model_name`, not an Ollama model tag. The base config maps
it to `ollama_chat/<selected-tag>` and sends requests to
`http://127.0.0.1:11434`. After the opt-in OpenRouter onboarding script, `auto`
becomes a supported LiteLLM complexity-router entry whose simple/medium tiers
use `Qwen 2.5 Coder 3B` and whose complex/reasoning tiers use a
`simple-shuffle` pool containing the local model and registered cloud models.
`auto` remains the recommended local-first default, while the five registered
cloud aliases are also visible for explicit authenticated requests.

## Service lifecycle

The installer uses Homebrew for PostgreSQL and per-user launchd agents for the
stack-owned Ollama server and LiteLLM:

```bash
~/litellm-ollama-stack/.runtime/start-router.sh
~/litellm-ollama-stack/.runtime/status.sh
~/litellm-ollama-stack/.runtime/stop-router.sh
```

`start-router.sh` checks whether Ollama is already healthy and will not start a
duplicate server. If the official Ollama app service is loaded, it reuses that
service; otherwise it bootstraps the generated `local.ollama.serve` agent.
Stopping the stack only unloads the stack-owned agent, not an app-managed
`com.ollama.ollama` service. PostgreSQL is managed by Homebrew and is left
running independently.

The client wrappers use the same no-duplicate policy on demand. They only
kickstart a missing or unhealthy launchd service, then prewarm the exact
`auto` deployment through LiteLLM. A resident model is detected via Ollama
`/api/ps` and is not prewarmed again.

## Troubleshooting

- Check all endpoints with `~/litellm-ollama-stack/.runtime/status.sh`.
- Inspect `~/litellm-ollama-stack/.runtime/router.log` and
  `~/litellm-ollama-stack/.runtime/ollama.log`.
- Confirm PostgreSQL with `brew services list` and `pg_isready`.
- Confirm Ollama with `curl http://127.0.0.1:11434/api/version`.
- Confirm LiteLLM with `curl http://127.0.0.1:4000/health/liveliness`.
- If Cline receives a 401, use the exact key from the runtime `.env`.
- If a first request is slow, check that the command resolves to the wrapper
  with `type -a opencode`, `type -a claude`, or `type -a hermes`; see
  [docs/prewarm.md](docs/prewarm.md) for prewarm diagnostics.
- If context errors occur, verify `num_ctx: 16384` in the rendered config and
  confirm the selected Ollama model supports the requested context.

The LiteLLM request timeout is 900 seconds to tolerate long local generation.
The wrapper-triggered prewarm keeps the active model loaded for four hours by
default, so ordinary client launches do not repeatedly pay model-load latency.

## Security notes

The live master key and database URL are read from
`~/litellm-ollama-stack/.runtime/.env` with mode 600. The ignored root
`~/litellm-ollama-stack/.env` is a user-editable credentials file, but launchd
does not read it automatically; keep the runtime file authoritative. Do not
copy either file into tracked repository files or paste keys into public
issues. The default listeners bind to loopback only. Enabling OpenRouter or
other cloud routing changes the data and cost boundary; add a key only in the
runtime `.env` and review the routing policy first.

## Data retention

LiteLLM raw request rows in `LiteLLM_SpendLogs` and `SpendLogDelivery` are
pruned after 90 days by daily cleanup. Daily aggregate token, request, and
spend tables remain for year-long queries. Exact per-request detail expires;
long-term aggregate totals remain. See [docs/retention.md](docs/retention.md).

## Validation and cleanup

Run repository-only checks without downloading a model:

```bash
./scripts/validate.sh
./scripts/check-secrets.sh
git diff --check
```

To remove generated runtime files, use the explicit confirmation flag:

```bash
./scripts/uninstall.sh --yes
```

This removes `~/litellm-ollama-stack/.runtime`, including the runtime key and
virtualenv. It does not uninstall Homebrew, Ollama, PostgreSQL, or the
`litellm` PostgreSQL database. Remove those separately only when you are
certain they are unused.

No license is included automatically. Select and add a license before public
release unless the repository already has one.
