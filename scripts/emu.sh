#!/usr/bin/env bash
# Local AWS emulator (Floci) lifecycle:  up | down | health | assert-local
# Bound to 127.0.0.1:16566 only (14566 and 15566 belong to the skeleton and keyedge labs).
set -euo pipefail
cd "$(dirname "$0")/.."
cmd=${1:?usage: emu.sh up|down|health|assert-local}
compose() { docker compose -f emulator/compose.yaml "$@"; }
health() {
  curl -sf -o /dev/null http://127.0.0.1:16566/_floci/info || curl -sf -o /dev/null http://127.0.0.1:16566/_localstack/health
}
case "$cmd" in
  up)
    compose up -d floci
    for _ in $(seq 60); do health 2>/dev/null && break; sleep 1; done
    health || { echo "emulator floci is not healthy" >&2; exit 1; }
    "$0" assert-local
    echo "emulator floci: healthy on 127.0.0.1:16566" ;;
  down)
    compose down --remove-orphans >/dev/null 2>&1 || true
    echo "emulator floci: stopped (in-memory state discarded)" ;;
  health)
    health && echo "emulator floci: healthy" ;;
  assert-local)
    # The guard against real AWS: the endpoint is loopback and the caller is the emulator's default account.
    account=$( ( . <(scripts/aws-env.sh) && aws sts get-caller-identity --query Account --output text ) )
    [ "$account" = "000000000000" ] || { echo "REFUSED: caller account is '$account', not the emulator's 000000000000" >&2; exit 1; }
    echo "assert-local: account 000000000000 at 127.0.0.1:16566" ;;
  *) echo "unknown command $cmd" >&2; exit 2 ;;
esac
