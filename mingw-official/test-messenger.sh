#!/usr/bin/env bash
# Run the Messenger RTPS example with OpenDDS built against the
# official ACE 6.5.21 / TAO 2.5.21 under MSYS2 UCRT64 MinGW.

set -euo pipefail

MINGW_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$MINGW_DIR/env.sh"

case "$(command -v gcc)" in
  /ucrt64/bin/gcc|/ucrt64/bin/gcc.exe) ;;
  *)
    echo "ERROR: expected MSYS2 UCRT64 gcc, got: $(command -v gcc)" >&2
    exit 1
    ;;
esac

BUILD_DIR="$DDS_ROOT/build-mingw-official"
export PATH="$BUILD_DIR/bin:$BUILD_DIR/lib:$PATH"
MESSENGER="$BUILD_DIR/DevGuideExamples/DCPS/Messenger"

if [ ! -x "$MESSENGER/publisher.exe" ] || [ ! -x "$MESSENGER/subscriber.exe" ]; then
  echo "ERROR: Messenger executables not found in $MESSENGER" >&2
  echo "Run mingw-official/build-opendds.sh first." >&2
  exit 1
fi

cd "$MESSENGER"
exec perl run_test.pl --rtps
