#!/usr/bin/env bash
# Build every MPC project under tests/DCPS except the already-tested directories.
#
# Usage:
#   bash mingw-official/build-all-dcps.sh
#   WORKERS=8 MAKE_JOBS=2 bash mingw-official/build-all-dcps.sh
#
# Progress can be watched live:
#   tail -f D:/dds/opendds-git/logs/dcps-all-build-*/progress.log
#   type D:\dds\opendds-git\logs\dcps-all-build-*\status.txt
#
# This script intentionally continues after build failures and records them.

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

WORKERS=${WORKERS:-8}
MAKE_JOBS=${MAKE_JOBS:-2}

export PATH="$MSYS2_ROOT/usr/bin:$MSYS2_ROOT/ucrt64/bin:$DDS_ROOT/lib:$ACE_ROOT/lib:$DDS_ROOT/bin:$ACE_ROOT/bin:$PATH"
TMP_DIR="$(cd "$ROOT/.." && pwd)/tmp"
mkdir -p "$TMP_DIR"
TMP_WIN=$(cygpath -m "$TMP_DIR")
export TMP="$TMP_WIN"
export TEMP="$TMP_WIN"
export TMPDIR="$TMP_DIR"

if [ ! -x "$PERL" ] || [ ! -x "$MAKE" ] || [ ! -f "$MPC" ]; then
  echo "ERROR: missing perl/make/mpc.pl" >&2
  exit 1
fi

TIMESTAMP=${RUN_ID:-$(date +%Y%m%d-%H%M%S)}
LOG_ROOT="$(cd "$ROOT/.." && pwd)/logs/dcps-all-build-$TIMESTAMP"
LOG_DIR="$LOG_ROOT/logs"
RESULT_DIR="$LOG_ROOT/results"
PROGRESS="$LOG_ROOT/progress.log"
STATUS="$LOG_ROOT/status.txt"
SUMMARY="$LOG_ROOT/summary.txt"
DONE_FILE="$LOG_ROOT/.done"
mkdir -p "$LOG_DIR" "$RESULT_DIR"
: > "$PROGRESS"
: > "$STATUS"

# Directories whose tests have already been built and exercised in the
# first/second/extended batches.
TESTED=(
  WaitSetLivelinessLost
  GuardCondition
  ReadCondition
  WaitForAckRace
  WriteDataContainer
  HelloWorld
  Messenger
  TransientLocalTest
  ContentFilteredTopic
  Deadline
  LargeSample
  RtpsMessages
  DpShutdown
  BuiltInTopic
  StatusCondition
  QueryCondition
  ZeroCopyRead
  Dispose
  RegisterInstance
  ViewState
  Lifespan
)

is_tested() {
  local rel="$1"
  local name="${rel#tests/DCPS/}"
  local t
  for t in "${TESTED[@]}"; do
    if [ "$name" = "$t" ]; then
      return 0
    fi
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
  local rel="$1"
  local safe
  safe=$(safe_name "$rel")
  local log="$LOG_DIR/$safe.log"
  local passfile="$RESULT_DIR/$safe.PASS"
  local failfile="$RESULT_DIR/$safe.FAIL"

  if [ -f "$passfile" ] || [ -f "$failfile" ]; then
    return 0
  fi

  local dir="$ROOT/$rel"
  if [ ! -d "$dir" ]; then
    log_line "SKIP missing $rel"
    touch "$failfile"
    echo "$rel: directory missing" >> "$SUMMARY"
    return 0
  fi

  log_line "START $rel"
  : > "$log"
  cd "$dir" || {
    touch "$failfile"
    echo "$rel: cd failed" >> "$SUMMARY"
    log_line "FAIL $rel cd"
    return 0
  }

  rm -f GNUmakefile.*
  local mpc_files=(*.mpc)
  if [ ${#mpc_files[@]} -eq 0 ]; then
    touch "$failfile"
    echo "$rel: no .mpc files" >> "$SUMMARY"
    log_line "FAIL $rel no-mpc"
    return 0
  fi

  local ok=1
  local m
  local fargs=()
  if [ -n "${MPC_FEATURES:-}" ]; then
    local feat
    for feat in $MPC_FEATURES; do
      fargs+=(-features "$feat")
    done
  fi
  for m in "${mpc_files[@]}"; do
    "$PERL" "$MPC" -type gnuace "${fargs[@]}" "$m" >> "$log" 2>&1 || { ok=0; break; }
  done

  if [ "$ok" -eq 1 ]; then
    local makefiles=(GNUmakefile.*)
    if [ ${#makefiles[@]} -eq 0 ]; then
      # MPC may intentionally skip a project because a feature is disabled.
      touch "$RESULT_DIR/$safe.SKIP"
      log_line "SKIP $rel (no makefile generated)"
      return 0
    else
      local f
      for f in "${makefiles[@]}"; do
        "$MAKE" -f "$f" -j"$MAKE_JOBS" >> "$log" 2>&1 || { ok=0; break; }
      done
    fi
  fi

  if [ "$ok" -eq 1 ]; then
    touch "$passfile"
    log_line "PASS $rel"
  else
    touch "$failfile"
    echo "$rel" >> "$SUMMARY"
    log_line "FAIL $rel (log: $log)"
  fi
}

# Build shared dependencies first.  Most are already built by the regression
# batches, but re-checking them is cheap and avoids ordering failures.
DEPS=(
  tests/DCPS/ConsolidatedMessengerIdl
  tests/DCPS/common
  tests/DCPS/FooType
  tests/DCPS/FooType3
  tests/DCPS/FooType3NoKey
  tests/DCPS/FooType3Unbounded
  tests/DCPS/FooType4
  tests/DCPS/FooType4_0
  tests/DCPS/FooType5
  tests/DCPS/FooType5_0
  tests/DCPS/TestFramework
  tests/Utils
  tests/transport/TestMsg
)
for d in "${DEPS[@]}"; do
  if [ -d "$ROOT/$d" ]; then
    build_dir "$d"
  fi
done

# Collect every directory containing an .mpc project, excluding tested tests.
mapfile -t ALL_DIRS < <(find "$ROOT/tests/DCPS" -name '*.mpc' -printf '%h\n' \
  | sed "s#^$ROOT/##" | sort -u)
WORK_DIRS=()
SKIPPED=0
for rel in "${ALL_DIRS[@]}"; do
  if is_tested "$rel"; then
    SKIPPED=$((SKIPPED + 1))
    continue
  fi
  WORK_DIRS+=("$rel")
done

TOTAL=${#WORK_DIRS[@]}
echo "workspace: $LOG_ROOT"
echo "total work dirs: $TOTAL (skipped tested: $SKIPPED)"
echo "workers: $WORKERS, make jobs per dir: $MAKE_JOBS"
echo "progress: $PROGRESS"
echo "status:   $STATUS"

# Status reporter.
(
  while [ ! -f "$DONE_FILE" ]; do
    pass=$(find "$RESULT_DIR" -maxdepth 1 -name '*.PASS' 2>/dev/null | wc -l)
    fail=$(find "$RESULT_DIR" -maxdepth 1 -name '*.FAIL' 2>/dev/null | wc -l)
    skip=$(find "$RESULT_DIR" -maxdepth 1 -name '*.SKIP' 2>/dev/null | wc -l)
    {
      echo "completed=$((pass + fail + skip))/$TOTAL pass=$pass fail=$fail skip=$skip"
      echo "workers=$WORKERS make_jobs=$MAKE_JOBS"
      echo "time=$(date +%H:%M:%S)"
    } > "$STATUS"
    sleep 2
  done
) &
STATUS_PID=$!
trap 'touch "$DONE_FILE"; kill "$STATUS_PID" 2>/dev/null' EXIT

running=0
for rel in "${WORK_DIRS[@]}"; do
  build_dir "$rel" &
  running=$((running + 1))
  if [ "$running" -ge "$WORKERS" ]; then
    wait -n
    running=$((running - 1))
  fi
done
touch "$DONE_FILE"
kill "$STATUS_PID" 2>/dev/null
wait

pass=0
fail=0
skip=0
for f in "$RESULT_DIR"/*.PASS; do
  [ -e "$f" ] && pass=$((pass + 1))
done
for f in "$RESULT_DIR"/*.FAIL; do
  [ -e "$f" ] && fail=$((fail + 1))
done
for f in "$RESULT_DIR"/*.SKIP; do
  [ -e "$f" ] && skip=$((skip + 1))
done

echo "=== build finished ==="
echo "passed: $pass"
echo "failed: $fail"
echo "skipped: $skip"
echo "logs:   $LOG_ROOT"
if [ "$fail" -ne 0 ]; then
  echo "failed dirs are recorded in $SUMMARY"
  exit 1
fi
exit 0
