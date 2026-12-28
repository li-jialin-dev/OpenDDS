#!/usr/bin/env bash
# Build OpenDDS 3.31.0 with the official ACE 6.5.21 / TAO 2.5.21
# under MSYS2 UCRT64 MinGW.
#
# Run from an MSYS2 UCRT64 terminal:
#   bash mingw-official/build-opendds.sh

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

CM=/d/tools/cmake-3.31.6-windows-x86_64/bin/cmake.exe
if [ ! -x "$CM" ]; then
  echo "ERROR: standalone CMake not found: $CM" >&2
  exit 1
fi

LOG_DIR=${OPENDDS_LOG_DIR:-$(cd "$REPO_ROOT/.." && pwd)/logs}
mkdir -p "$LOG_DIR"
BUILD_DIR="$DDS_ROOT/build-mingw-official"

ACE_WIN=$(cygpath -m "$ACE_ROOT")
TAO_WIN=$(cygpath -m "$TAO_ROOT")
DDS_WIN=$(cygpath -m "$DDS_ROOT")

export PATH="$BUILD_DIR/bin:$BUILD_DIR/lib:$PATH"

cd "$DDS_ROOT"

"$CM" -S . -B "$BUILD_DIR" \
  -G "MinGW Makefiles" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER="$(cygpath -m "$(command -v gcc)")" \
  -DCMAKE_CXX_COMPILER="$(cygpath -m "$(command -v g++)")" \
  -DCMAKE_C_STANDARD=11 \
  -DCMAKE_CXX_STANDARD=17 \
  -DOPENDDS_ACE="$ACE_WIN" \
  -DOPENDDS_TAO="$TAO_WIN" \
  -DOPENDDS_BUILD_TESTS=OFF \
  -DOPENDDS_BUILD_EXAMPLES=ON \
  -DBUILD_SHARED_LIBS=ON \
  -DOPENDDS_CMAKE_VERBOSE=ON \
  -DCMAKE_CXX_STANDARD_LIBRARIES="-lkernel32 -luser32 -lgdi32 -lwinspool -lshell32 -lole32 -loleaut32 -luuid -lcomdlg32 -ladvapi32 -lws2_32 -lmswsock -liphlpapi -lnetapi32 -lwsock32" \
  -DCMAKE_C_STANDARD_LIBRARIES="-lkernel32 -luser32 -lgdi32 -lwinspool -lshell32 -lole32 -loleaut32 -luuid -lcomdlg32 -ladvapi32 -lws2_32 -lmswsock -liphlpapi -lnetapi32 -lwsock32"

"$CM" --build "$BUILD_DIR" --parallel "${OPENDDS_BUILD_JOBS:-4}"

echo
echo "=== OpenDDS official ACE/TAO build finished ==="
echo "build directory: $DDS_WIN/build-mingw-official"
