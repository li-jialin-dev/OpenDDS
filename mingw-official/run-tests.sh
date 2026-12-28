#!/usr/bin/env bash
# Run the first OpenDDS DCPS/RTPS regression batch under MinGW.
#
# Usage:
#   bash mingw-official/run-tests.sh
#   ROUNDS=5 bash mingw-official/run-tests.sh
#   bash mingw-official/run-tests.sh --rounds 5
#
# Build the tests first with mingw-official/build-tests.sh.

set -u

MINGW_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
MSYS2_ROOT=${MSYS2_ROOT:-/d/msys64}
export PATH="$MSYS2_ROOT/usr/bin:$MSYS2_ROOT/ucrt64/bin:$PATH"
source "$MINGW_DIR/env.sh"

PERL="$MSYS2_ROOT/usr/bin/perl"
TIMEOUT="$MSYS2_ROOT/usr/bin/timeout"
ROUNDS=${ROUNDS:-1}
BATCH=${BATCH:-1}

while [ $# -gt 0 ]; do
  case "$1" in
    --rounds)
      ROUNDS="$2"
      shift 2
      ;;
    --batch)
      BATCH="$2"
      shift 2
      ;;
    *)
      echo "ERROR: unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

export PATH="$MSYS2_ROOT/usr/bin:$MSYS2_ROOT/ucrt64/bin:$DDS_ROOT/lib:$ACE_ROOT/lib:$DDS_ROOT/bin:$ACE_ROOT/bin:$PATH"
TMP_DIR="$(cd "$REPO_ROOT/.." && pwd)/tmp"
mkdir -p "$TMP_DIR"
TMP_WIN=$(cygpath -m "$TMP_DIR")
export TMP="$TMP_WIN"
export TEMP="$TMP_WIN"
export TMPDIR="$TMP_DIR"

LOG_ROOT=${OPENDDS_TEST_LOG_DIR:-$(cd "$REPO_ROOT/.." && pwd)/logs}
STAMP=$(date +%Y%m%d-%H%M%S)
OUT_DIR="$LOG_ROOT/test-runs-batch${BATCH}-$STAMP"
mkdir -p "$OUT_DIR"
SUMMARY="$OUT_DIR/summary.txt"
: > "$SUMMARY"

case "$BATCH" in
  1)
    TESTS=(
      "WaitSetLivelinessLost|tests/DCPS/WaitSetLivelinessLost|"
      "GuardCondition|tests/DCPS/GuardCondition|"
      "ReadCondition|tests/DCPS/ReadCondition|"
      "WaitForAckRace-default|tests/DCPS/WaitForAckRace|"
      "WaitForAckRace-rtps-disc|tests/DCPS/WaitForAckRace|rtps_disc"
      "WriteDataContainer|tests/DCPS/WriteDataContainer|"
      "HelloWorld-default|tests/DCPS/HelloWorld|"
      "HelloWorld-rtps|tests/DCPS/HelloWorld|ini=rtps.ini"
      "transport-rtps|tests/transport/rtps|"
      "transport-spdp|tests/transport/spdp|"
    )
    ;;
  2)
    TESTS=(
      "Messenger-rtps-disc|tests/DCPS/Messenger|rtps_disc"
      "TransientLocalTest-rtps-disc|tests/DCPS/TransientLocalTest|rtps_disc"
      "ContentFilteredTopic-rtps-disc|tests/DCPS/ContentFilteredTopic|rtps_disc"
      "Deadline-rtps-disc|tests/DCPS/Deadline|rtps_disc"
      "LargeSample-rtps|tests/DCPS/LargeSample|rtps"
      "RtpsMessages|tests/DCPS/RtpsMessages|"
      "DpShutdown|tests/DCPS/DpShutdown|"
    )
    ;;
  3)
    TESTS=(
      "WaitSetLivelinessLost|tests/DCPS/WaitSetLivelinessLost|"
      "GuardCondition|tests/DCPS/GuardCondition|"
      "ReadCondition|tests/DCPS/ReadCondition|"
      "WaitForAckRace-default|tests/DCPS/WaitForAckRace|"
      "WaitForAckRace-rtps-disc|tests/DCPS/WaitForAckRace|rtps_disc"
      "WriteDataContainer|tests/DCPS/WriteDataContainer|"
      "HelloWorld-default|tests/DCPS/HelloWorld|"
      "HelloWorld-rtps|tests/DCPS/HelloWorld|ini=rtps.ini"
      "transport-rtps|tests/transport/rtps|"
      "transport-spdp|tests/transport/spdp|"
      "Messenger-rtps-disc|tests/DCPS/Messenger|rtps_disc"
      "TransientLocalTest-rtps-disc|tests/DCPS/TransientLocalTest|rtps_disc"
      "ContentFilteredTopic-rtps-disc|tests/DCPS/ContentFilteredTopic|rtps_disc"
      "Deadline-rtps-disc|tests/DCPS/Deadline|rtps_disc"
      "LargeSample-rtps|tests/DCPS/LargeSample|rtps"
      "RtpsMessages|tests/DCPS/RtpsMessages|"
      "DpShutdown|tests/DCPS/DpShutdown|"
      "BuiltInTopic|tests/DCPS/BuiltInTopic|"
      "StatusCondition|tests/DCPS/StatusCondition|"
      "QueryCondition|tests/DCPS/QueryCondition|"
      "ZeroCopyRead|tests/DCPS/ZeroCopyRead|"
      "Dispose|tests/DCPS/Dispose|"
      "RegisterInstance|tests/DCPS/RegisterInstance|"
      "ViewState|tests/DCPS/ViewState|"
      "Lifespan|tests/DCPS/Lifespan|"
    )
    ;;
  *)
    echo "ERROR: unknown test batch: $BATCH (expected 1, 2, or 3)" >&2
    exit 2
    ;;
esac

failures=0
for round in $(seq 1 "$ROUNDS"); do
  echo "===== round $round / $ROUNDS ====="
  for entry in "${TESTS[@]}"; do
    IFS='|' read -r name rel args <<< "$entry"
    log="$OUT_DIR/round-${round}-${name}.log"
    : > "$log"
    echo "--- $name ---"
    cd "$REPO_ROOT/$rel" || {
      echo "round=$round test=$name rc=chdir-failed FAIL" | tee -a "$SUMMARY"
      failures=$((failures + 1))
      continue
    }
    if [ -n "$args" ]; then
      "$TIMEOUT" 240 "$PERL" run_test.pl $args >"$log" 2>&1
    else
      "$TIMEOUT" 240 "$PERL" run_test.pl >"$log" 2>&1
    fi
    rc=$?
    status=FAIL
    if [ "$rc" -eq 0 ]; then
      status=PASS
    else
      failures=$((failures + 1))
    fi
    echo "round=$round test=$name rc=$rc $status" | tee -a "$SUMMARY"
  done
done

echo
echo "=== summary ==="
cat "$SUMMARY"
echo
echo "logs: $OUT_DIR"

if [ "$failures" -ne 0 ]; then
  exit 1
fi
exit 0
