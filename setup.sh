#!/usr/bin/env bash
# One-time setup for the Hyperflare Muse Glimmer 1.5 runner.
# Clones/updates nothing; run from the recipes checkout in this directory.
# Installs .venv via uv, the matched flare binary, and a local checkpoint
# symlink farm that includes the pinned DFlash-2 assistant.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
cd "$here"

FLARE_VERSION="${FLARE_VERSION:-v0.8.0}"
UV="${UV:-$HOME/.local/bin/uv}"
BASE_MODEL_DIR="${BASE_MODEL_DIR:-$HOME/models/Muse-Glimmer-1.5-30B-NVFP4}"
DRAFT_DIR="${DRAFT_DIR:-$HOME/models/Muse-Glimmer-1.5-30B-NVFP4-assistant}"
BIN_DIR="${BIN_DIR:-$here/bin}"
CHECKPOINT_DIR="${CHECKPOINT_DIR:-$here/checkpoint}"

command -v "$UV" >/dev/null || { echo "uv not found at $UV" >&2; exit 1; }
[ -f /usr/include/openssl/ssl.h ] || { echo "libssl-dev required to build flare-heliopause (sudo apt-get install libssl-dev)" >&2; exit 1; }
command -v protoc >/dev/null || { echo "protobuf-compiler required to build flare-heliopause (sudo apt-get install protobuf-compiler)" >&2; exit 1; }
[ -f /usr/include/liburing.h ] || { echo "liburing-dev required for io_uring bounce support during export (sudo apt-get install liburing-dev)" >&2; exit 1; }
command -v ninja >/dev/null || { echo "ninja-build required by FlashInfer JIT (sudo apt-get install ninja-build)" >&2; exit 1; }
[ -d "$BASE_MODEL_DIR" ] || { echo "base checkpoint missing: $BASE_MODEL_DIR" >&2; exit 1; }
[ -d "$DRAFT_DIR" ] || { echo "draft checkpoint missing: $DRAFT_DIR" >&2; exit 1; }

echo "[setup] syncing Python environment ($UV sync --extra test)"
"$UV" sync --extra test

echo "[setup] installing flare $FLARE_VERSION (linux-arm64)"
mkdir -p "$BIN_DIR"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
curl -fsSL --max-time 300 \
  "https://github.com/NVIDIA/hyperflare-inference/releases/download/${FLARE_VERSION}/flare-linux-arm64.tgz" \
  -o "$tmp/flare.tgz"
tar -xzf "$tmp/flare.tgz" -C "$tmp"
install -D -m 755 "$tmp/flare/flare" "$BIN_DIR/flare"
"$BIN_DIR/flare" --version

echo "[setup] linking checkpoint + assistant into $CHECKPOINT_DIR"
mkdir -p "$CHECKPOINT_DIR"
for f in "$BASE_MODEL_DIR"/*; do
  name=$(basename "$f")
  [ "$name" = "assistant" ] && continue
  ln -sfn "$f" "$CHECKPOINT_DIR/$name"
done
ln -sfn "$DRAFT_DIR" "$CHECKPOINT_DIR/assistant"

echo "[setup] done; next: ./run.sh export (GPU window), then ./run.sh start"
