#!/usr/bin/env bash
# Build one MPC project (example or test) with MinGW.
#
# Usage:
#   bash mingw-official/build-one.sh DevGuideExamples/DCPS/Messenger
#   JOBS=12 bash mingw-official/build-one.sh tests/DCPS/HelloWorld
#
# Run from MSYS2 UCRT64 (or Git Bash with MSYS2 installed at /d/msys64).

set -euo pipefail

if [ $# -lt 1 ]; then
  echo "Usage: bash mingw-official/build-one.sh <project-dir> [mpc-file]" >&2
  exit 2
fi

MINGW_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
MSYS2_ROOT=${MSYS2_ROOT:-/d/msys64}
export PATH="$MSYS2_ROOT/usr/bin:$MSYS2_ROOT/ucrt64/bin:$PATH"

source "$MINGW_DIR/env.sh"

PERL="$MSYS2_ROOT/usr/bin/perl"
MAKE="$MSYS2_ROOT/usr/bin/make"
MPC="$ACE_ROOT/bin/mpc.pl"
JOBS=${JOBS:-8}

if [ ! -x "$PERL" ] || [ ! -x "$MAKE" ] || [ ! -f "$MPC" ]; then
  echo "ERROR: missing perl, make, or mpc.pl under MSYS2 UCRT64" >&2
  exit 1
fi

case "$(command -v g++)" in
  *ucrt64*) ;;
  *)
    echo "ERROR: expected MSYS2 UCRT64 g++, got: $(command -v g++)" >&2
    exit 1
    ;;
esac

TARGET="$1"
case "$TARGET" in
  /*|[A-Za-z]:[\\/]*) DIR="$TARGET" ;;
  *) DIR="$DDS_ROOT/$TARGET" ;;
esac
if [ ! -d "$DIR" ]; then
  echo "ERROR: project directory not found: $DIR" >&2
  exit 1
fi

if [ ! -f "$DDS_ROOT/user_macros.GNU" ]; then
  echo "ERROR: $DDS_ROOT/user_macros.GNU is missing." >&2
  echo "Run this once first: bash mingw-official/build-tests.sh --batch 1" >&2
  exit 1
fi

if [ ! -f "$DDS_ROOT/lib/libOpenDDS_Dcps.dll" ] || [ ! -f "$DDS_ROOT/bin/opendds_idl.exe" ]; then
  echo "ERROR: OpenDDS runtime/import libraries are not deployed to \$DDS_ROOT/lib and \$DDS_ROOT/bin." >&2
  echo "Run this once first: bash mingw-official/build-tests.sh --batch 1" >&2
  exit 1
fi

TMP_DIR="$(cd "$DDS_ROOT/.." && pwd)/tmp"
mkdir -p "$TMP_DIR"
TMP_WIN=$(cygpath -m "$TMP_DIR")
export TMP="$TMP_WIN"
export TEMP="$TMP_WIN"
export TMPDIR="$TMP_DIR"

export PATH="$DDS_ROOT/lib:$ACE_ROOT/lib:$DDS_ROOT/bin:$ACE_ROOT/bin:$PATH"

cd "$DIR"

if [ $# -ge 2 ]; then
  MPC_FILES=("$2")
else
  shopt -s nullglob
  MPC_FILES=(*.mpc)
  shopt -u nullglob
fi

if [ ${#MPC_FILES[@]} -eq 0 ]; then
  echo "ERROR: no .mpc file found in $DIR" >&2
  exit 1
fi

rm -f GNUmakefile.*

for m in "${MPC_FILES[@]}"; do
  echo "=== MPC: $m ==="
  "$PERL" "$MPC" -type gnuace "$m"
done

shopt -s nullglob
MAKEFILES=(GNUmakefile.*)
shopt -u nullglob

if [ ${#MAKEFILES[@]} -eq 0 ]; then
  echo "ERROR: MPC did not generate any GNUmakefile.* in $DIR" >&2
  exit 1
fi

for f in "${MAKEFILES[@]}"; do
  echo "=== make: $f ==="
  "$MAKE" -f "$f" -j"$JOBS"
done

echo "=== done: $DIR ==="
