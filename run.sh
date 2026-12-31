#!/usr/bin/env bash
# Lifecycle CLI for Muse-Glimmer-1.5-30B-NVFP4 served by Hyperflare (flare) on GB10.
# Uses the official hyperflare-recipes `muse_glimmer` recipe for core export.
#
# Usage: ./run.sh export|start|stop|status|logs|check|help
#
# Environment overrides:
#   PORT=9000                       HTTP listen port (tofu gateway expects 9000)
#   HOST=0.0.0.0                    HTTP bind address
#   NAME=muse-glimmer-1.5-30b-flibustero-legacy-NVFP4 Served OpenAI model id
#   MAX_CONCURRENCY=16              Simultaneous requests (core limit: 32)
#   IMAGE_CONCURRENCY=16            Simultaneous image requests
#   KV_CACHE_LIMIT=context          Shared KV capacity (1M context)
#   KV_CACHE_EXTEND=auto            Device KV extension mode (auto|off)
#   FLARE_VERSION=v0.8.0            Release installed by setup.sh
#   CORE=                           Explicit core path or HF repo id; skips export when set
#   GPUS=0                          GPU index for ignition export
#   MEMORY_LIMIT=                   Passed to flare run as --memory-limit (e.g. 96G)
#   PREFIX_CACHE_DISK=              Optional NVMe prefix-cache directory
#   PREFIX_CACHE_DISK_LIMIT=4G      Disk limit for prefix cache
#   EXPORT_MAX_CONCURRENCY=16       Captured text concurrency in the exported core
#   EXTRA_EXPORT_ARGS=              Additional arguments to ignition export
#   EXTRA_FLARE_ARGS=               Additional arguments to flare run
#   FLARE_APPROVE_KEY=              --dangerously-approve-key for unattended first use
#   FLARE_ACCEPT_PUBLISHER=         --dangerously-accept-publisher for unattended first use
#   STARTUP_TIMEOUT=3600            Seconds to wait for /health and /v1/models
#   STATE_DIR=./.run                PID and log directory
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
cd "$here"

HOST="${HOST:-0.0.0.0}"
PORT="${PORT:-9000}"
NAME="${NAME:-muse-glimmer-1.5-30b-flibustero-legacy-NVFP4}"
CORE="${CORE:-}"
GPUS="${GPUS:-0}"
MAX_CONCURRENCY="${MAX_CONCURRENCY:-16}"
IMAGE_CONCURRENCY="${IMAGE_CONCURRENCY:-16}"
EXPORT_MAX_CONCURRENCY="${EXPORT_MAX_CONCURRENCY:-16}"
KV_CACHE_LIMIT="${KV_CACHE_LIMIT:-context}"
KV_CACHE_EXTEND="${KV_CACHE_EXTEND:-auto}"
MEMORY_LIMIT="${MEMORY_LIMIT:-}"
PREFIX_CACHE_DISK="${PREFIX_CACHE_DISK:-}"
PREFIX_CACHE_DISK_LIMIT="${PREFIX_CACHE_DISK_LIMIT:-4G}"
EXTRA_EXPORT_ARGS="${EXTRA_EXPORT_ARGS:-}"
EXTRA_FLARE_ARGS="${EXTRA_FLARE_ARGS:-}"
FLARE_APPROVE_KEY="${FLARE_APPROVE_KEY:-}"
FLARE_ACCEPT_PUBLISHER="${FLARE_ACCEPT_PUBLISHER:-}"
STARTUP_TIMEOUT="${STARTUP_TIMEOUT:-3600}"
STATE_DIR="${STATE_DIR:-$here/.run}"
BIN_DIR="${BIN_DIR:-$here/bin}"
CHECKPOINT_DIR="${CHECKPOINT_DIR:-$here/checkpoint}"
CACHE_ENTRY_FILE="$STATE_DIR/core-path"

FLARE_BIN="$BIN_DIR/flare"
IGNITION="$here/.venv/bin/ignition"
LOG_FILE="$STATE_DIR/flare.log"
PID_FILE="$STATE_DIR/flare.pid"

usage() {
  sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'
}

die() { echo "[flare-muse] $*" >&2; exit 1; }
say() { echo "[flare-muse] $*"; }

pid_alive() {
  [ -f "$PID_FILE" ] || return 1
  local pid
  pid=$(cat "$PID_FILE")
  [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null
}

health_ok() {
  curl -fsS --max-time 3 "http://127.0.0.1:$PORT/health" >/dev/null 2>&1
}

cmd_check() {
  [ -x "$FLARE_BIN" ] || die "flare binary missing: $FLARE_BIN (run ./setup.sh)"
  [ -x "$IGNITION" ] || die "ignition missing: $IGNITION (run ./setup.sh)"
  [ -f "$CHECKPOINT_DIR/config.json" ] || die "checkpoint missing: $CHECKPOINT_DIR (run ./setup.sh)"
  [ -f "$CHECKPOINT_DIR/assistant/config.json" ] || die "DFlash-2 assistant missing: $CHECKPOINT_DIR/assistant (run ./setup.sh)"
  "$FLARE_BIN" doctor
}

cmd_export() {
  [ -x "$IGNITION" ] || die "ignition missing: $IGNITION (run ./setup.sh)"
  [ -f "$CHECKPOINT_DIR/config.json" ] || die "checkpoint missing: $CHECKPOINT_DIR (run ./setup.sh)"
  mkdir -p "$STATE_DIR"
  say "exporting core from $CHECKPOINT_DIR on GPU $GPUS (this needs the GPU to itself)"
  local log="$STATE_DIR/export.log"
  # shellcheck disable=SC2086
  "$IGNITION" export "$CHECKPOINT_DIR" --gpus "$GPUS" --max-concurrency "$EXPORT_MAX_CONCURRENCY" --image-concurrency "$IMAGE_CONCURRENCY" $EXTRA_EXPORT_ARGS 2>&1 | tee "$log"
  local entry
  entry=$(grep -E '^Exported cache entry: |^CACHE_ENTRY=' "$log" | tail -1 | sed -E 's/^(Exported cache entry: |CACHE_ENTRY=)//')
  [ -n "$entry" ] || die "no exported cache entry in export log; inspect $log"
  printf '%s\n' "$entry" > "$CACHE_ENTRY_FILE"
  say "core: $entry"
}

resolve_core() {
  if [ -n "$CORE" ]; then
    printf '%s\n' "$CORE"
  elif [ -f "$CACHE_ENTRY_FILE" ]; then
    cat "$CACHE_ENTRY_FILE"
  else
    die "no exported core yet; run ./run.sh export (or set CORE=<path|hf-repo>)"
  fi
}

cmd_start() {
  if pid_alive && health_ok; then
    say "already running: nothing to do (pid $(cat "$PID_FILE"), port $PORT)"
    return 0
  fi
  [ -x "$FLARE_BIN" ] || die "flare binary missing: $FLARE_BIN (run ./setup.sh)"
  local core
  core=$(resolve_core)
  mkdir -p "$STATE_DIR"

  local -a args=(run "$core" --host "$HOST" --port "$PORT" --served-model-name "$NAME" --no-advertise --max-concurrency "$MAX_CONCURRENCY" --kv-cache-limit "$KV_CACHE_LIMIT" --kv-cache-extend "$KV_CACHE_EXTEND")
  [ -n "$MEMORY_LIMIT" ] && args+=(--memory-limit "$MEMORY_LIMIT")
  [ -n "$PREFIX_CACHE_DISK" ] && args+=(--prefix-cache-disk "$PREFIX_CACHE_DISK" --prefix-cache-disk-limit "$PREFIX_CACHE_DISK_LIMIT")
  [ -n "$FLARE_APPROVE_KEY" ] && args+=(--dangerously-approve-key "$FLARE_APPROVE_KEY")
  [ -n "$FLARE_ACCEPT_PUBLISHER" ] && args+=(--dangerously-accept-publisher "$FLARE_ACCEPT_PUBLISHER")
  # shellcheck disable=SC2206
  args+=($EXTRA_FLARE_ARGS)

  say "starting flare on $HOST:$PORT with core $core"
  nohup "$FLARE_BIN" "${args[@]}" >"$LOG_FILE" 2>&1 </dev/null &
  echo $! > "$PID_FILE"

  local waited=0
  while [ "$waited" -lt "$STARTUP_TIMEOUT" ]; do
    if ! pid_alive; then
      die "flare exited during startup; see $LOG_FILE"
    fi
    if health_ok && curl -fsS --max-time 3 "http://127.0.0.1:$PORT/v1/models" >/dev/null 2>&1; then
      say "ready: http://$HOST:$PORT/v1 (model $NAME)"
      return 0
    fi
    sleep 5
    waited=$((waited + 5))
  done
  die "startup timed out after ${STARTUP_TIMEOUT}s; see $LOG_FILE"
}

cmd_stop() {
  if ! pid_alive; then
    say "not running"
    rm -f "$PID_FILE"
    return 0
  fi
  local pid
  pid=$(cat "$PID_FILE")
  say "stopping flare (pid $pid)"
  kill "$pid" 2>/dev/null || true
  local waited=0
  while kill -0 "$pid" 2>/dev/null && [ "$waited" -lt 60 ]; do
    sleep 1
    waited=$((waited + 1))
  done
  kill -9 "$pid" 2>/dev/null || true
  rm -f "$PID_FILE"
  say "stopped"
}

cmd_status() {
  if pid_alive; then
    say "server: running (pid $(cat "$PID_FILE"), port $PORT)"
    health_ok && say "health: ok" || say "health: not ready"
  else
    say "server: stopped"
  fi
  if [ -f "$CACHE_ENTRY_FILE" ]; then
    say "core: $(cat "$CACHE_ENTRY_FILE")"
  else
    say "core: not exported"
  fi
}

cmd_logs() {
  local lines="${1:-50}"
  [ -f "$LOG_FILE" ] || die "no log file yet: $LOG_FILE"
  tail -n "$lines" "$LOG_FILE"
}

main() {
  local cmd="${1:-help}"
  shift || true
  case "$cmd" in
    export) cmd_export ;;
    start)  cmd_start ;;
    stop)   cmd_stop ;;
    status) cmd_status ;;
    logs)   cmd_logs "${1:-50}" ;;
    check)  cmd_check ;;
    help|-h|--help) usage ;;
    *)      die "unknown command '$cmd' (use export|start|stop|status|logs|check|help)" ;;
  esac
}

main "$@"
