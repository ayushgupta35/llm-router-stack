# Local model imports

The router's base install uses the small `qwen2.5-coder:3b` Ollama model.
Optional local models can be imported into Ollama without placing model files
in the repository.

## Qwen3 Hivemind import

`scripts/import-qwen3-hivemind.sh` imports this exact public Hugging Face file:

- Repository:
  `DavidAU/Qwen3-8B-Hivemind-Instruct-Heretic-Abliterated-Uncensored-NEO-Imatrix-GGUF`
- File: `Qwen3-8B-Hivemind-Inst-Hrtic-Ablit-Uncensored-Q4_K_M-imat.gguf`
- Source:
  <https://huggingface.co/DavidAU/Qwen3-8B-Hivemind-Instruct-Heretic-Abliterated-Uncensored-NEO-Imatrix-GGUF/resolve/main/Qwen3-8B-Hivemind-Inst-Hrtic-Ablit-Uncensored-Q4_K_M-imat.gguf>
- Expected size: 4,669,552,000 bytes
- SHA-256: `25c95fbfe74e0fca6527076546033f68c79b879c5a2c0c9252e937c59f251c26`

The original `hf.co/...:Q4_K_M` Ollama tag is not available. The script
therefore uses Ollama's supported local-GGUF flow: it creates a `Modelfile`
with `FROM <ignored-runtime-file>` and registers the local tag
`qwen3-hivemind-q4km:imported`. This is an imported local model, not the
unavailable `hf.co` tag.

Its LiteLLM public alias is:

```text
Qwen3 8B Hivemind Instruct Q4_K_M (Imported)
```

The alias has zero input/output/cache pricing. When the active runtime uses
the complexity router, the script adds it only to the `COMPLEX` and
`REASONING` local pool; the default model for simple and medium requests and
the public `auto` contract remain unchanged.

The script uses a 12,288-token context by default. Override it only after
checking memory headroom:

```bash
QWEN3_HIVEMIND_NUM_CTX=16384 ./scripts/import-qwen3-hivemind.sh
```

As a reference, one 16 GB macOS host loaded the imported Q4_K_M model in
about 8.5 seconds cold, answered a warm request in about 0.2 seconds, and
reported 6.7 GB resident at 100% GPU in `ollama ps`. Actual timing and
memory use vary by hardware and context length.

The GGUF, generated `Modelfile`, runtime config backup, and Ollama model
layers are ignored runtime state. To remove only the imported model:

```bash
ollama rm qwen3-hivemind-q4km:imported
```

Then remove its runtime config entry by restoring the
`.runtime/config.yaml.bak-qwen3-hivemind` backup or editing the generated
runtime config and restarting LiteLLM. Do not delete the managed launchd
services.
