#!/usr/bin/env bash
# Build and run the extended MinGW DCPS regression batch (batch 3) with one command.
#
# Usage:
#   bash mingw-official/test-dcps-many.sh
#   bash mingw-official/test-dcps-many.sh --rounds 3
#   bash mingw-official/test-dcps-many.sh --skip-build --rounds 1
#
# This is the convenience wrapper around:
#   build-tests.sh --batch 3
#   run-tests.sh --batch 3 --rounds N

set -u

MINGW_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
MSYS2_ROOT=${MSYS2_ROOT:-/d/msys64}
MSYS2_BASH="$MSYS2_ROOT/usr/bin/bash"
ROUNDS=1
SKIP_BUILD=0

while [ $# -gt 0 ]; do
  case "$1" in
    --rounds)
      ROUNDS="$2"
      shift 2
      ;;
    --skip-build)
      SKIP_BUILD=1
      shift
      ;;
    *)
      echo "ERROR: unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

if [ "$SKIP_BUILD" -eq 0 ]; then
  echo "=== building extended DCPS batch ==="
  if ! "$MSYS2_BASH" "$MINGW_DIR/build-tests.sh" --batch 3; then
    echo "ERROR: test build failed" >&2
    exit 1
  fi
fi

echo "=== running extended DCPS batch ($ROUNDS round(s)) ==="
exec "$MSYS2_BASH" "$MINGW_DIR/run-tests.sh" --batch 3 --rounds "$ROUNDS"
