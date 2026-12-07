# Cline setup

Start the local stack with:

```bash
~/litellm-ollama-stack/scripts/install.sh
```

In Cline's provider settings, enter these four values:

| Cline field | Value |
|---|---|
| API Provider | OpenAI Compatible |
| Base URL | `http://127.0.0.1:4000/v1` |
| API Key | The `LITELLM_MASTER_KEY` value from `~/litellm-router/.env` |
| Model ID | `auto` |

Do not paste the key into this repository, a shell history, or a public issue.
This guide intentionally does not automate Cline's secret storage.

`auto` is a LiteLLM model alias. It currently maps to the one local
`ollama_chat` deployment selected by `OLLAMA_MODEL` during installation. Cline
can keep using `auto` while the deployment behind it changes.

If Cline sends provider-specific fields that the local model does not support,
the config drops `reasoning_effort` and `thinking` while preserving the
request. Increase or change the model context only in the rendered runtime
config after testing the memory cost.
