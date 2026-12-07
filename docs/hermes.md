# Hermes Agent setup

This guide refers to **Hermes Agent** from Nous Research
(<https://github.com/NousResearch/hermes-agent>), not an unrelated package
named `hermes`.

## Install

The official macOS/Linux installer is:

```bash
curl -fsSL https://hermes-agent.nousresearch.com/install.sh | bash
```

Open a new login shell after installation so the installer-managed command
directory is on `PATH`.

## Configure

Hermes supports a custom OpenAI-compatible endpoint. Configure the user-level
profile with:

```bash
hermes config set model.provider custom
hermes config set model.default auto
hermes config set model.base_url http://localhost:4000/v1
hermes config set model.api_key '${LITELLM_MASTER_KEY}'
```

The key is referenced from the environment instead of being copied into the
repository. Load `LITELLM_MASTER_KEY` from the runtime `.env` created by the
stack installer before launching Hermes. `~/.hermes/config.yaml` should contain
the `custom` provider, model `auto`, and the exact base URL above.

## Verify

```bash
hermes --version
hermes config check
hermes -z "Reply with exactly: OK"
```

Hermes sends OpenAI-compatible requests through LiteLLM; it does not start a
second Ollama or LiteLLM service. The stack's `hermes` wrapper ensures the
services are ready and prewarms `auto` before launching the real client; see
[prewarm.md](prewarm.md).
