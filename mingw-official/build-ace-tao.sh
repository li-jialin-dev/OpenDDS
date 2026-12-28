#!/usr/bin/env bash
# Build official ACE 6.5.21 / TAO 2.5.21 with MSYS2 UCRT64 MinGW.
# This script intentionally stops on the first build error.
# Run from an MSYS2 UCRT64 terminal:
#   bash mingw-official/build-ace-tao.sh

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

if [ ! -f "$ACE_ROOT/bin/mwc.pl" ]; then
  echo "ERROR: MPC not found at $ACE_ROOT/bin/mwc.pl" >&2
  exit 1
fi

cd "$ACE_ROOT"
perl bin/mwc.pl -type gnuace "$DDS_ROOT/ACE_TAO_for_OpenDDS.mwc"

cd "$DDS_ROOT"
make -j"${ACE_TAO_JOBS:-$(nproc 2>/dev/null || echo 4)}"

find "$ACE_ROOT" -name "*.dll.a" -not -path "$ACE_ROOT/lib/*" -exec cp -f {} "$ACE_ROOT/lib/" \;
find "$ACE_ROOT" -name "*.dll" -not -path "$ACE_ROOT/lib/*" -exec cp -f {} "$ACE_ROOT/lib/" \;

echo
echo "=== official ACE/TAO build finished ==="
ls -l "$ACE_ROOT/bin/tao_idl.exe" "$ACE_ROOT/bin/ace_gperf.exe" 2>/dev/null || true
ls -l "$ACE_ROOT/lib/libACE.dll" "$ACE_ROOT/lib/libACE.dll.a" "$ACE_ROOT/lib/libTAO.dll" "$ACE_ROOT/lib/libTAO.dll.a" 2>/dev/null || true
