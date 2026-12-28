#!/usr/bin/env bash
# Rebuild and retest the tests that failed in the parallel run.
#
# - Uses 12 parallel workers.
# - Rebuilds the failed test directories after installing gtest and
#   OpenDDS_Model.
# - Runs only directories that actually produced an executable.
# - Shows a Windows popup when finished.

set -u
shopt -s nullglob

MINGW_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
MSYS2_ROOT=${MSYS2_ROOT:-/d/msys64}
export PATH="$MSYS2_ROOT/usr/bin:$MSYS2_ROOT/ucrt64/bin:$PATH"
source "$MINGW_DIR/env.sh"

PERL="$MSYS2_ROOT/usr/bin/perl"
MAKE="$MSYS2_ROOT/usr/bin/make"
MPC="$ACE_ROOT/bin/mpc.pl"
ROOT="$DDS_ROOT"
WORKERS=${WORKERS:-12}
MAKE_JOBS=${MAKE_JOBS:-1}
MANIFEST=${1:-/d/dds/opendds-git/logs/dcps-failed-tests-manifest.txt}

if [ ! -f "$MANIFEST" ]; then
  echo "ERROR: failed-test manifest not found: $MANIFEST" >&2
  exit 1
fi

export PATH="$MSYS2_ROOT/usr/bin:$MSYS2_ROOT/ucrt64/bin:$DDS_ROOT/lib:$ACE_ROOT/lib:$DDS_ROOT/bin:$ACE_ROOT/bin:$PATH"
TMP_DIR="$(cd "$ROOT/.." && pwd)/tmp"
mkdir -p "$TMP_DIR"
export TMP="$(cygpath -m "$TMP_DIR")"
export TEMP="$TMP"
export TMPDIR="$TMP_DIR"

STAMP=$(date +%Y%m%d-%H%M%S)
OUT="$(cd "$ROOT/.." && pwd)/logs/dcps-retest-failed-$STAMP"
BUILD_LOGS="$OUT/build-logs"
BUILD_RESULTS="$OUT/build-results"
TEST_LOGS="$OUT/test-runs"
PROGRESS="$OUT/progress.log"
SUMMARY="$OUT/build-summary.txt"
RETEST_MANIFEST="$OUT/retest-manifest.txt"
mkdir -p "$BUILD_LOGS" "$BUILD_RESULTS" "$TEST_LOGS"
: > "$PROGRESS"
: > "$SUMMARY"
: > "$RETEST_MANIFEST"

OLD_BUILD="$(cd "$ROOT/.." && pwd)/logs/dcps-all-build-20261212-181700"
OLD_RETRY="$(cd "$ROOT/.." && pwd)/logs/dcps-retry-skipped-20261212-185859"

mapfile -t FAILED < <(grep -v '^[[:space:]]*$' "$MANIFEST")
TOTAL=${#FAILED[@]}

safe_name() {
  printf '%s' "$1" | sed 's#[^A-Za-z0-9_.-]#_#g'
}

log_line() {
  printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*" >> "$PROGRESS"
}

feature_args() {
  local rel="$1" safe oldlog
  safe=$(safe_name "$rel")
  oldlog="$OLD_BUILD/logs/$safe.log"
  [ -f "$oldlog" ] || oldlog="$OLD_RETRY/logs/$safe.log"
  # Enable C++11 projects for all retries.
  printf '%s\n' "-features" "no_cxx11=0"
  if grep -q 'avoids no_rapidjson' "$oldlog" 2>/dev/null; then
    printf '%s\n' "-features" "no_rapidjson=0"
  fi
  if grep -q 'requires xerces' "$oldlog" 2>/dev/null; then
    printf '%s\n' "-features" "xerces=1" "-features" "xerces3=1"
  fi
  if grep -q 'avoids no_opendds_security' "$oldlog" 2>/dev/null; then
    printf '%s\n' "-features" "no_opendds_security=0"
  fi
}

build_one() {
  local rel="$1" safe dir log fargs=()
  safe=$(safe_name "$rel")
  dir="$ROOT/$rel"
  log="$BUILD_LOGS/$safe.log"
  : > "$log"
  log_line "BUILD START $rel"
  cd "$dir" || {
    echo "FAIL cd $rel" >> "$SUMMARY"
    log_line "BUILD FAIL $rel cd"
    return 0
  }
  mapfile -t fargs < <(feature_args "$rel")
  rm -f GNUmakefile.*
  local mpc_files=(*.mpc)
  if [ ${#mpc_files[@]} -eq 0 ]; then
    echo "SKIP no-mpc $rel" >> "$SUMMARY"
    log_line "BUILD SKIP $rel no-mpc"
    return 0
  fi
  local ok=1 m
  for m in "${mpc_files[@]}"; do
    "$PERL" "$MPC" -type gnuace "${fargs[@]}" "$m" >> "$log" 2>&1 || { ok=0; break; }
  done
  if [ "$ok" -eq 1 ]; then
    local makefiles=(GNUmakefile.*)
    if [ ${#makefiles[@]} -eq 0 ]; then
      echo "SKIP no-makefile $rel" >> "$SUMMARY"
      log_line "BUILD SKIP $rel no-makefile"
      return 0
    fi
    local f
    for f in "${makefiles[@]}"; do
      "$MAKE" -f "$f" -j"$MAKE_JOBS" >> "$log" 2>&1 || { ok=0; break; }
    done
  fi
  if [ "$ok" -ne 1 ]; then
    echo "FAIL $rel" >> "$SUMMARY"
    log_line "BUILD FAIL $rel (log: $log)"
    return 0
  fi
  if grep -q 'will not be built due to' "$log"; then
    echo "SKIP missing-lib $rel" >> "$SUMMARY"
    log_line "BUILD SKIP $rel missing-lib"
    return 0
  fi
  if ! find "$dir" -maxdepth 2 -name '*.exe' -print -quit | grep -q .; then
    echo "SKIP no-exe $rel" >> "$SUMMARY"
    log_line "BUILD SKIP $rel no-exe"
    return 0
  fi
  echo "PASS $rel" >> "$SUMMARY"
  log_line "BUILD PASS $rel"
  echo "$rel" >> "$RETEST_MANIFEST"
}

# Two parallel passes to allow dependencies to settle.
for pass in 1 2; do
  if [ "$pass" -eq 2 ]; then
    mapfile -t RETRY < <(grep '^FAIL ' "$SUMMARY" | awk '{print $2}')
    [ ${#RETRY[@]} -eq 0 ] && break
    FAILED=("${RETRY[@]}")
    echo "second build pass: ${#FAILED[@]} dirs"
    : > "$SUMMARY"
  fi
  running=0
  for rel in "${FAILED[@]}"; do
    build_one "$rel" &
    running=$((running + 1))
    if [ "$running" -ge "$WORKERS" ]; then
      wait -n
      running=$((running - 1))
    fi
  done
  wait
done

echo "retest manifest: $(wc -l < "$RETEST_MANIFEST") dirs"
echo "build summary:"
cat "$SUMMARY"
echo "progress: $PROGRESS"

TEST_STATUS=Failure
TEST_MESSAGE="构建阶段结束，准备运行测试"
TEST_RC=1
TEST_CONSOLE="$OUT/retest-console.log"
: > "$TEST_CONSOLE"

if [ -s "$RETEST_MANIFEST" ]; then
  echo "=== running retest with $WORKERS workers ==="
  "$MSYS2_ROOT/usr/bin/bash" -c "export WORKERS=$WORKERS; exec '$ROOT/mingw-official/run-all-dcps-tests.sh' '$RETEST_MANIFEST'" > "$TEST_CONSOLE" 2>&1
  TEST_RC=$?
  pass=$(grep -E '^passed: ' "$TEST_CONSOLE" | tail -1 | awk '{print $2}')
  fail=$(grep -E '^failed: ' "$TEST_CONSOLE" | tail -1 | awk '{print $2}')
  pass=${pass:-0}
  fail=${fail:-0}
  if [ "$TEST_RC" -eq 0 ]; then
    TEST_STATUS=Success
    TEST_MESSAGE="重新测试完成：$pass 通过，$fail 失败。日志：$OUT"
  else
    TEST_STATUS=Failure
    TEST_MESSAGE="重新测试完成：$pass 通过，$fail 失败。日志：$OUT"
  fi
else
  TEST_MESSAGE="没有可运行的重测 exe。构建日志：$OUT"
fi

echo "=== retest finished ==="
echo "build summary:"
cat "$SUMMARY"
echo "test console:"
tail -20 "$TEST_CONSOLE" 2>/dev/null || true
echo "logs: $OUT"

# Show a generic Windows popup without blocking this script.
PS='/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe'
if [ -x "$PS" ]; then
  "$PS" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden \
    -File 'D:\projects\claude\tools\Notify-TaskDone.ps1' \
    -Status "$TEST_STATUS" -Message "$TEST_MESSAGE" &
fi

exit "$TEST_RC"
