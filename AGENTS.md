# Setting up this Hyperflare Muse Glimmer runner

This directory is a minimal, vendored Hyperflare recipe runner for `muse_glimmer`
(`meta-models/Muse-Glimmer-1.5-30B-NVFP4@10be8b0a`) on an NVIDIA GB10 (SM121,
`sm_121`). `flare run` serves the exported runtime core through an
OpenAI-compatible API; preparation uses Python and `ignition`, serving does not.

## Ground rules

- Keep `README.md` and `AGENTS.md` portable: no workstation or fleet hostnames,
  private IPs, absolute local paths, or deployment-state notes. Apply the
  `scrub-local-refs` skill whenever you write or edit these two files.
- Report proposed config or file changes before applying them. Never stop,
  restart, or replace another GPU workload to make room for an export unless the
  operator explicitly grants a GPU window.
- Do not modify the vendored `hyperflare_recipes/` tree beyond what this minimal
  layout requires. Upstream `recipes/__init__.py` eagerly imports all 29 recipes;
  the local copy registers only `muse_glimmer` so the unused recipe packages can
  stay absent. Keep `recipes/__init__.py` and `pyproject.toml` in sync if you
  re-vendor from upstream.
- Attributions live in `README.md`, `LICENSE`, and `NOTICE`; preserve them.

## Host prerequisites

- Linux on an NVIDIA SM121 (GB10) or SM120 GPU, driver compatible with CUDA 13.x,
  CUDA toolkit (`nvcc` and CUPTI) for export, and `uv` on `PATH`.
- System packages: `libssl-dev` and `protobuf-compiler` (build `flare-heliopause`),
  `liburing-dev` (io_uring bounce support during export), `ninja-build`
  (FlashInfer JIT). `setup.sh` checks for all four.
- Checkpoint `meta-models/Muse-Glimmer-1.5-30B-NVFP4@10be8b0a` plus its
  `Muse-Glimmer-1.5-30B-NVFP4-assistant` DFlash-2 draft, either downloaded from
  Hugging Face or present locally. `setup.sh` expects them under `$HOME/models/`
  by default; override `BASE_MODEL_DIR` and `DRAFT_DIR` for other locations.

## Setup

Run from this directory:

```sh
./setup.sh
./run.sh check
```

`setup.sh` syncs `.venv` (`uv sync --extra test`), installs the `flare` binary
(`FLARE_VERSION`, default `v0.8.0`) into `bin/`, and builds `checkpoint/` as a
symlink farm of the base checkpoint plus `assistant ->` the DFlash-2 draft, so
export reads local files instead of downloading the draft. `run.sh check` runs
`flare doctor` and verifies the checkpoint and assistant links.

## Export (needs the GPU to itself)

```sh
./run.sh export
```

`export` calls `.venv/bin/ignition export checkpoint/ --gpus 0` and records the
resulting cache entry in `.run/core-path`. Use `GPUS`, `EXTRA_EXPORT_ARGS`, and
`STATE_DIR` to override the defaults. Confirm no other GPU process is active
before starting; stop any other serving workload first.

To skip export entirely, serve a published signed GB10 core instead:

```sh
CORE="<org>/<repo>" EXTRA_FLARE_ARGS="--revision gb10 --filename model.safetensors" ./run.sh start
```

## Serve

```sh
FLARE_APPROVE_KEY=<fingerprint> FLARE_ACCEPT_PUBLISHER=<namespace> ./run.sh start
./run.sh status
./run.sh logs -n 100
./run.sh stop
```

Defaults: `HOST=0.0.0.0`, `PORT=9000`, `NAME=Muse-Glimmer-1.5-30B-NVFP4`.
`start` is idempotent and waits for `/health` and `/v1/models`; override
`STARTUP_TIMEOUT`, `MEMORY_LIMIT`, `PREFIX_CACHE_DISK`, and
`PREFIX_CACHE_DISK_LIMIT` as needed. Unattended first use of a new signing key
requires `--dangerously-approve-key` and `--dangerously-accept-publisher`, which
`run.sh` passes from `FLARE_APPROVE_KEY` and `FLARE_ACCEPT_PUBLISHER`. Leave them
unset once the key has been accepted.

Verify the endpoint locally:

```sh
curl -fsS http://127.0.0.1:9000/v1/models
curl -fsS http://127.0.0.1:9000/v1/chat/completions \
  -H 'Content-Type: application/json' \
  -d '{"model":"Muse-Glimmer-1.5-30B-NVFP4","messages":[{"role":"user","content":"Say hi in one word."}],"max_tokens":256,"reasoning_effort":"low"}'
```

## Caveats

- `flare` is pinned to a release binary while `pyproject.toml` resolves `ignition`
  from upstream `main`; an exported core may require a matching `flare` release.
- Preparation pins PyTorch cu132 wheels and a Linux cuBLAS version; match the
  host CUDA toolkit before exporting.
- `flare run` serves one core per process. This runner is standalone and does
  not modify any gateway or lane configuration.
