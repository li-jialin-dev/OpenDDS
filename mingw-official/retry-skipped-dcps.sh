#!/usr/bin/env bash
# Retry DCPS projects that were skipped because of MPC feature defaults.
#
# Usage:
#   bash mingw-official/retry-skipped-dcps.sh [old-build-log-dir]
#
# The two real build failures (FindTopic and FilterExpression) are excluded.
# Skips caused by no_cxx11, no_rapidjson, or xerces are retried with the
# corresponding MPC feature overrides.

set -u

MINGW_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
MSYS2_ROOT=${MSYS2_ROOT:-/d/msys64}
export PATH="$MSYS2_ROOT/usr/bin:$MSYS2_ROOT/ucrt64/bin:$PATH"
source "$MINGW_DIR/env.sh"

PERL="$MSYS2_ROOT/usr/bin/perl"
MAKE="$MSYS2_ROOT/usr/bin/make"
MPC="$ACE_ROOT/bin/mpc.pl"
ROOT="$DDS_ROOT"
OLD_DIR=${1:-$(ls -1dt "$ROOT/../logs"/dcps-all-build-* 2>/dev/null | head -1)}

if [ -z "${OLD_DIR:-}" ] || [ ! -f "$OLD_DIR/progress.log" ]; then
  echo "ERROR: old build log dir not found (pass it as the first argument)" >&2
  exit 1
fi

export PATH="$MSYS2_ROOT/usr/bin:$MSYS2_ROOT/ucrt64/bin:$DDS_ROOT/lib:$ACE_ROOT/lib:$DDS_ROOT/bin:$ACE_ROOT/bin:$PATH"
TMP_DIR="$(cd "$ROOT/.." && pwd)/tmp"
mkdir -p "$TMP_DIR"
export TMP="$(cygpath -m "$TMP_DIR")"
export TEMP="$TMP"
export TMPDIR="$TMP_DIR"
export RAPIDJSON_ROOT="$ROOT/build-mingw-official/_deps/rapidjson-src"

STAMP=${RUN_ID:-$(date +%Y%m%d-%H%M%S)}
OUT="$(cd "$ROOT/.." && pwd)/logs/dcps-retry-skipped-$STAMP"
WORKERS=${WORKERS:-8}
MAKE_JOBS=${MAKE_JOBS:-2}
mkdir -p "$OUT/logs"
PROGRESS="$OUT/progress.log"
SUMMARY="$OUT/summary.txt"
FAILED_LIST="$OUT/failed.txt"
: > "$PROGRESS"
: > "$SUMMARY"
: > "$FAILED_LIST"

SKIP_EXACT=(
  "tests/DCPS/FindTopic"
  "tests/DCPS/FilterExpression"
)

is_skipped_real() {
  local rel="$1" s
  for s in "${SKIP_EXACT[@]}"; do
    [ "$rel" = "$s" ] && return 0
  done
  return 1
}

safe_name() {
  printf '%s' "$1" | sed 's#[^A-Za-z0-9_.-]#_#g'
}

log_line() {
  printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*" >> "$PROGRESS"
}

build_dir() {
  local rel="$1" log="$2"
  shift 2
  local fargs=("$@")
  local dir="$ROOT/$rel"
  log_line "START $rel"
  cd "$dir" || { echo "$rel: cd failed" >> "$SUMMARY"; log_line "FAIL $rel cd"; return 1; }
  rm -f GNUmakefile.*
  local mpc_files=(*.mpc)
  if [ ${#mpc_files[@]} -eq 0 ]; then
    echo "$rel: no .mpc" >> "$SUMMARY"
    log_line "SKIP $rel no-mpc"
    return 0
  fi
  local ok=1 m
  for m in "${mpc_files[@]}"; do
    "$PERL" "$MPC" -type gnuace "${fargs[@]}" "$m" >> "$log" 2>&1 || { ok=0; break; }
  done
  if [ "$ok" -eq 1 ]; then
    local makefiles=(GNUmakefile.*)
    if [ ${#makefiles[@]} -eq 0 ]; then
      echo "$rel: skipped, no makefile" >> "$SUMMARY"
      log_line "SKIP $rel no-makefile"
      return 0
    fi
    local f
    for f in "${makefiles[@]}"; do
      "$MAKE" -f "$f" -j"$MAKE_JOBS" >> "$log" 2>&1 || { ok=0; break; }
    done
  fi
  if [ "$ok" -eq 1 ]; then
    log_line "PASS $rel"
    return 0
  else
    echo "$rel" >> "$SUMMARY"
    echo "$rel" >> "$FAILED_LIST"
    log_line "FAIL $rel (log: $log)"
    return 1
  fi
}

mapfile -t FAILED < <(grep 'FAIL ' "$OLD_DIR/progress.log" | sed 's/.*FAIL //' | sed 's/ (log:.*//' | sort -u)

retry_one() {
  local rel="$1"
  is_skipped_real "$rel" && return 0
  local safe oldlog log
  safe=$(safe_name "$rel")
  oldlog="$OLD_DIR/logs/$safe.log"
  local fargs=()
  if grep -q 'avoids no_cxx11' "$oldlog" 2>/dev/null; then
    fargs+=(-features no_cxx11=0)
  fi
  if grep -q 'avoids no_rapidjson' "$oldlog" 2>/dev/null; then
    fargs+=(-features no_rapidjson=0)
  fi
  if grep -q 'requires xerces' "$oldlog" 2>/dev/null; then
    fargs+=(-features xerces=1 -features xerces3=1)
  fi
  log="$OUT/logs/$safe.log"
  : > "$log"
  build_dir "$rel" "$log" "${fargs[@]}" || true
}

WORK=()
for rel in "${FAILED[@]}"; do
  is_skipped_real "$rel" && continue
  WORK+=("$rel")
done

count=${#WORK[@]}
echo "retried dirs: $count"
echo "workers: $WORKERS, make jobs per dir: $MAKE_JOBS"
echo "progress: $PROGRESS"

running=0
for rel in "${WORK[@]}"; do
  retry_one "$rel" &
  running=$((running + 1))
  if [ "$running" -ge "$WORKERS" ]; then
    wait -n
    running=$((running - 1))
  fi
done
wait

# Retry failures once more, serially, so dependency ordering has a chance
# to settle after the parallel pass.
if [ -s "$FAILED_LIST" ]; then
  mapfile -t RETRY_FAILED < "$FAILED_LIST"
  : > "$FAILED_LIST"
  echo "second pass: ${#RETRY_FAILED[@]} failed dirs"
  for rel in "${RETRY_FAILED[@]}"; do
    retry_one "$rel"
  done
fi

echo "summary: $SUMMARY"
echo "failed:"
cat "$SUMMARY"
