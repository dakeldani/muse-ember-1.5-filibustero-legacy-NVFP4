<h1 align="center">muse-ember-1.5-filibustero-legacy-NVFP4</h1>

<p align="center">
  <sub>by <a href="https://x.com/dakeldani">dakeldani</a></sub>
  <br>
  <sub><b>Recipe v1.0.0</b> · 2026-12-30</sub>
  <br><br>
  <a href="https://github.com/sponsors/dakeldani" target="_blank" rel="noopener noreferrer" style="display:inline-block;margin:0 8px;vertical-align:middle;"><img src="https://img.shields.io/badge/Sponsor%20me%20on%20GitHub-181717?style=for-the-badge&logo=githubsponsors&logoColor=white" alt="Sponsor me on GitHub" height="28" style="height:28px;width:auto;vertical-align:middle;border:0;" /></a>
  <a href="https://x.com/dakeldani" target="_blank" rel="noopener noreferrer" style="display:inline-block;margin:0 8px;vertical-align:middle;"><img src="https://img.shields.io/badge/Follow%20me%20on%20X-000000?style=for-the-badge&logo=x&logoColor=white" alt="Follow dakeldani on X" height="28" style="height:28px;width:auto;vertical-align:middle;border:0;" /></a>
  <br><br>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-Apache_2.0-blue.svg" alt="License: Apache 2.0" /></a>
  <a href="#key-optimizations"><img src="https://img.shields.io/badge/CUDA-13.0_%7C_DGX_Spark_(sm__121)-76B900.svg" alt="CUDA 13.0 DGX Spark sm_121" /></a>
  <a href="#performance"><img src="https://img.shields.io/badge/Context-1M_Default_%7C_FP8_KV-orange.svg" alt="Context 1M Default, FP8 KV" /></a>
</p> 

![LEGACY FILIBUSTERO // muse-ember-1.5 banner](assets/legacy-muse.webp)

> **Agents:** read [AGENTS.md](AGENTS.md) before setting up or serving this recipe.

This runs `muse_glimmer` on
[`dakeldani/muse-glimmer-1.5-30b-flibustero-legacy-NVFP4`](https://huggingface.co/dakeldani/muse-glimmer-1.5-30b-flibustero-legacy-NVFP4)
through Hyperflare on 1× NVIDIA GB10 (sm_121). Those NVFP4 weights carry the
CHiPS V3 steer and M4 COBOL-documentation LoRA SFT on top of Meta's
`Muse-Glimmer-1.5-30B-NVFP4`; the DFlash-2 assistant is reused from Meta's
release. The recipe code comes from
`local-inference-lab/hyperflare-blackwell-recipes` @ `d26b37a`, trimmed to the
files this recipe imports.

## Layout

`hyperflare_recipes/` holds 104 `.py` files (8.3 MB, 222 files including assets,
kernels, and the banner). That is the import closure of `cli.py`,
`parameters.py`, and `recipes/muse_glimmer/`, plus
`recipes/muse_glimmer/assets/chat_template.patch.json` and the `csrc/` trees for
`sm103_inkling2_seams_kernel`, `sm103_swizzle_kernel`, and `tiered_moe_kernel`.

Upstream `recipes/__init__.py` imports all 29 recipes when `ignition` starts, so
the local copy registers only `muse_glimmer`. `pyproject.toml` is trimmed to
match. The rest of the directory is `setup.sh`, `run.sh`, `bin/flare` (0.8.0),
`.venv/`, `checkpoint/` (symlinks into the Hugging Face cache for the legacy
weights, plus `assistant ->` Meta's DFlash-2 draft), and `.run/` (PID, logs,
core path).

## Host prerequisites

You need `uv` on `PATH` and four system packages: `libssl-dev` and
`protobuf-compiler` to build `flare-heliopause`, `liburing-dev` for io_uring
bounce support during export, and `ninja-build` for FlashInfer JIT. `setup.sh`
checks for them.

## Export

```sh
./run.sh export     # ignition export checkpoint/ --gpus 0 -> .run/core-path
```

Export compiles and captures every graph, so stop any other GPU server first.
It writes the core's cache path to `.run/core-path`. The export flags
`--max-concurrency 16` (`EXPORT_MAX_CONCURRENCY`) and `--image-concurrency 16`
(`IMAGE_CONCURRENCY`) set the limits captured in the core and tune kernels for
those graph batch widths.

## Serve

```sh
FLARE_APPROVE_KEY=<fingerprint> FLARE_ACCEPT_PUBLISHER=<namespace> ./run.sh start
./run.sh status
./run.sh logs -n 100
./run.sh stop
```

First use of a new signing key needs approval. Pass
`FLARE_APPROVE_KEY=<fingerprint>` and `FLARE_ACCEPT_PUBLISHER=<namespace>`;
`run.sh` forwards them as `--dangerously-approve-key` and
`--dangerously-accept-publisher`. After that, `./run.sh start` is enough.

The API listens on `http://127.0.0.1:9000/v1` as
`muse-glimmer-1.5-30b-flibustero-legacy-NVFP4`, with a 1,048,576-token context
per request and 16 text plus 16 image slots (`MAX_CONCURRENCY` and
`IMAGE_CONCURRENCY`). `/v1/models` and `/v1/chat/completions` both work.

The concurrency limit is baked into the core at export: `ignition export` accepts
1..32, and its kernel autotuning pass captures and tunes the wider graph batch
widths for the chosen limit. Changing the serving limit requires a re-export, not
just a `flare run` flag.

KV is FP8 at 26,624 bytes per token, so one 1M-token request takes about 27.9 GB
and sixteen full 1M-token requests together need about 446 GB. With
`--kv-cache-limit context` the shared KV pool is 1,048,576 tokens (about 27.9 GB),
so sixteen slots share roughly 64K tokens each at full load, and requests beyond
the shared pool queue in the scheduler. GB10 does not support
`--kv-cache-extend ram`.

To skip export and serve the published GB10 core instead:
`CORE="sparkarena/Muse-Glimmer-1.5-30B-NVFP4-DFlash2-Vision-1M-FLARE" EXTRA_FLARE_ARGS="--revision gb10 --filename model.safetensors" ./run.sh start`.

## Known caveats

- `flare` v0.8.0 is a release binary, while `pyproject.toml` resolves `ignition` from upstream `main`. Those two can drift.
- Export needs the CUDA 13.0 toolkit. `pyproject.toml` pins PyTorch cu132 wheels and cublas 13.11.
- `flare run` serves one core per process. This runner does not touch any gateway or lane configuration.

## Attribution

The vendored `hyperflare_recipes/` tree comes from
[local-inference-lab/hyperflare-blackwell-recipes](https://github.com/local-inference-lab/hyperflare-blackwell-recipes)
at commit `d26b37a`, licensed under Apache-2.0:

    Hyperflare Recipes
    Copyright (c) 2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
    Copyright 2026 Flare community contributors

Full license text is in [LICENSE](LICENSE) and upstream's third-party notices
in [NOTICE](NOTICE). Only entries for vendored files apply here; adapted files
keep their original SPDX headers. In particular,
`hyperflare_recipes/components/markov_sampling.py` adapts the sequential
vocabulary-block schedule from vLLM's DS41 fused Markov sampler
(`vllm/models/deepseek_v41/amd/ops/fused_markov.py` at `df3bd094`), with
Copyright contributors to the vLLM project, licensed under Apache-2.0.

Preparation and serving use
[NVIDIA/hyperflare-inference](https://github.com/NVIDIA/hyperflare-inference)
(`ignition`, `flare_heliopause`, `flare` v0.8.0) and
[local-inference-lab/flashinfer](https://github.com/local-inference-lab/flashinfer),
both Apache-2.0.

Meta's `meta-models/Muse-Glimmer-1.5-30B-NVFP4` and its
`Muse-Glimmer-1.5-30B-NVFP4-assistant` DFlash-2 draft, plus the chat-template
patch in `hyperflare_recipes/recipes/muse_glimmer/assets/chat_template.patch.json`,
are Apache-2.0 subject to
[USAGE_POLICY.md](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-NVFP4/blob/main/USAGE_POLICY.md).
The `dakeldani/muse-glimmer-1.5-30b-flibustero-legacy-NVFP4` fine-tune is
Apache-2.0 under the same usage policy.

Header banner art (`legacy-muse.png`) converted to WebP as
`assets/legacy-muse.webp`.
