# Local model imports

The base install uses the small Ollama deployment selected by
`OLLAMA_MODEL`, defaulting to `qwen2.5-coder:3b`. Additional local models may
be downloaded and imported into Ollama without placing model files in the
repository.

## Safe local import pattern

1. Confirm the model format is supported by the installed Ollama version.
2. Inspect the complete file list, total size, license, and checksum before
   downloading.
3. Store downloads and generated `Modelfile` inputs under ignored runtime
   storage such as `.runtime/model-cache/` or `.runtime/imports/`.
4. Create a unique Ollama tag with `ollama create`; never overwrite an
   existing tag.
5. Register an explicit LiteLLM alias only in generated runtime config when
   the model has been tested locally.
6. Keep local pricing at zero and do not add an optional model to `auto`
   without a separate routing decision.

Example for a verified standalone GGUF:

```bash
mkdir -p .runtime/model-cache/example
cat > .runtime/model-cache/example/Modelfile <<'EOF'
FROM /absolute/path/to/verified-model.gguf
PARAMETER num_ctx 8192
EOF
ollama create example-local:latest -f .runtime/model-cache/example/Modelfile
```

The example path is intentionally illustrative; replace it only after
checking the source file and available memory. Model files, import metadata,
generated Modelfiles, runtime configuration, and Ollama layers are local
state and must remain ignored. Remove a tested model with its exact tag:

```bash
ollama rm example-local:latest
```

Do not delete the managed launchd services when removing a model.
