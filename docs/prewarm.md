# Command-triggered model prewarm

The stack installs wrappers for `opencode`, `claude`, and `hermes` in
`~/.local/bin`. The existing zprofile already places that directory before the
client install directories; if it is not on `PATH`, add it before using the
wrappers:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

Install or refresh the wrappers with:

```bash
./scripts/install-wrappers.sh
```

The installer keeps the real launchers discoverable as
`~/.local/bin/opencode.real`, `~/.local/bin/claude.real`, and
`~/.local/bin/hermes.real`. Client arguments and the real CLI exit status are
passed through unchanged after prewarm completes.

## Invocation flow

Each wrapper invokes `~/litellm-router/prewarm-model.sh` before `exec`ing the
real client:

1. Check the existing LiteLLM and Ollama HTTP endpoints.
2. If either endpoint is unavailable, inspect the current user's launchd
   domain and kickstart only the existing managed service. If a stack-owned
   service is not loaded, bootstrap its generated plist first. No second
   daemon is started.
3. Read the `auto` deployment from the generated LiteLLM config and verify that
   its exact `ollama_chat/<tag>` target is installed in Ollama.
4. Check `/api/ps`. If the registered model is already resident, do not send a
   second request.
5. Otherwise send one minimal authenticated `auto` chat request through
   LiteLLM with `keep_alive: "30m"`, then wait until the exact model appears in
   Ollama `/api/ps`.

The wrapper fails with an actionable error if the service, config, registered
model, or prewarm request is unavailable. It never silently hands the first
prompt to a cold model. Set `LITELLM_PREWARM_SKIP=1` for an intentional
one-off bypass.

## Secrets and client compatibility

The helper uses `LITELLM_MASTER_KEY` from the existing environment or
`~/litellm-router/.env`. The key is placed in a private temporary curl config,
not in curl arguments, logs, or successful wrapper output; the file is removed
when the helper exits. The wrapper does not change `ANTHROPIC_BASE_URL`,
`ANTHROPIC_API_KEY`, `ANTHROPIC_MODEL`, OpenCode settings, or Hermes settings,
so Claude Code continues to use the gateway root
`http://localhost:4000` and appends `/v1/messages` as before.

## Latency and memory trade-off

The wrapper intentionally waits for model loading during command startup. On
the development Mac, a cold `opencode --version` wrapper launch measured
16.5 seconds end to end, including CLI startup; the model-load portion was
about 14 seconds. An already resident model added about 1.4 seconds for the
health, `/api/ps`, and CLI checks. The observed `/api/ps` entry reported
10.2 GB of VRAM and an expiry 30 minutes after the prewarm request, reducing
repeated cold starts while allowing Ollama to release that model memory after
idle expiry. Increase `LITELLM_PREWARM_KEEP_ALIVE` only when the additional RAM
residency is worth the trade-off.

Validate the repository changes without loading a model:

```bash
./scripts/validate.sh
./scripts/check-secrets.sh
git diff --check
```
