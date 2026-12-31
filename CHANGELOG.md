# Changelog

Ledger of every change to this runner, newest first. Put unreleased work under `## Unreleased`;
when a version is tagged, move that block under `## <version> — <date>`.

## Unreleased

- Nothing yet.

## 1.0.0 — 2026-12-30

First tagged release: `muse_glimmer` on `dakeldani/muse-glimmer-1.5-30b-flibustero-legacy-NVFP4`
through Hyperflare (`flare` v0.8.0) on 1× NVIDIA GB10 (sm_121).

- Minimal vendored recipe from `local-inference-lab/hyperflare-blackwell-recipes` @ `d26b37a`
  (104 Python files); `recipes/__init__.py` registers only `muse_glimmer`.
- `setup.sh`: `uv sync --extra test`, installs the pinned `flare` release, builds the `checkpoint/`
  symlink farm with Meta's `Muse-Glimmer-1.5-30B-NVFP4-assistant` DFlash-2 draft, checks the four
  host prerequisites (`libssl-dev`, `protobuf-compiler`, `liburing-dev`, `ninja-build`).
- `run.sh export|start|stop|status|logs|check`: exports the core with `--max-concurrency 16` and
  `--image-concurrency 16`; starts `flare run` with `--max-concurrency 16`,
  `--kv-cache-limit context`, and `--kv-cache-extend auto`.
- 1,048,576-token context with FP8 KV (26,624 bytes per token).
- README with layout, host prerequisites, export, serve, caveats, attribution, and the
  `assets/legacy-muse.webp` banner; `AGENTS.md` with setup instructions for agents.
- SparkDash results on 1× GB10: quality 98.3% overall (qa 100%, reason 100%, arith 98.5%, track
  100%, gsm8k 100%, mmlupro 91%); prefill 2,374–2,513 tok/s at 4K–16K and 2,396 tok/s at 32K;
  decode 42.74 tok/s at 1 stream, 69.60 tok/s aggregate at 2, 130.65 tok/s aggregate at 4.
- Apache-2.0; vendored upstream `LICENSE` and `NOTICE` preserved.
