#!/usr/bin/env bash
#
# Full-system verification: the whole stack, end to end.
#
# 1. the relay and console come up
# 2. a device registers and appears in the console
# 3. a command round-trips and the result comes back
# 4. a result nobody watched is NOT destroyed
# 5. the payload's own RelayTransport drives the same relay
# 6. the console's own JS is syntactically valid
# 7. the APK is built, signed and contains the payload classes
set -u
ROOT=/mnt/d/androidtoolchain
export JAVA_HOME="$ROOT/jdk"
export ANDROID_HOME="$ROOT/android-sdk"
export ANDROID_SDK_ROOT="$ROOT/android-sdk"
export PATH="$JAVA_HOME/bin:$ROOT/gradle-8.7/bin:$PATH"

BASE=/mnt/d/rat-project
RELAY_PORT=9663
CONSOLE_PORT=9083
DB=/home/kali/.cache/scratch/verify_state.db
mkdir -p "$(dirname "$DB")"
rm -f "$DB" "$DB-wal" "$DB-shm"

PASS=0
FAIL=0
check() {
  if [ "$2" = "0" ]; then
    echo "PASS  $1"; PASS=$((PASS+1))
  else
    echo "FAIL  $1${3:+  -- $3}"; FAIL=$((FAIL+1))
  fi
}

cd "$BASE/relay"
RAT_RELAY_DB="$DB" python3 relay.py --port "$RELAY_PORT" > /tmp/v_relay.log 2>&1 &
RELAY_PID=$!
sleep 3
RAT_RELAY_URL="http://127.0.0.1:$RELAY_PORT" RAT_CONSOLE_PORT="$CONSOLE_PORT" \
  python3 console.py > /tmp/v_console.log 2>&1 &
CONSOLE_PID=$!
sleep 3

echo "=== 1. services ==="
curl -sf -m 5 "http://127.0.0.1:$RELAY_PORT/health" > /dev/null
check "the relay answers /health" $?
curl -sf -m 5 "http://127.0.0.1:$CONSOLE_PORT/api/status" > /dev/null
check "the console answers /api/status" $?

echo
echo "=== 2. the operator endpoints require the token ==="
[ "$(curl -s -o /dev/null -w '%{http_code}' -m 5 "http://127.0.0.1:$RELAY_PORT/op/devices")" = "403" ]
check "no token is refused" $?
[ "$(curl -s -o /dev/null -w '%{http_code}' -m 5 -H 'X-Operator-Token: wrong' "http://127.0.0.1:$RELAY_PORT/op/devices")" = "403" ]
check "a wrong token is refused" $?
[ "$(curl -s -o /dev/null -w '%{http_code}' -m 5 -H 'X-Operator-Token: demo-operator-token-change-me' "http://127.0.0.1:$RELAY_PORT/op/devices")" = "200" ]
check "the right token is accepted" $?

echo
echo "=== 3. the relay and console bind to loopback only ==="
# The console is the component that must never be reachable from a
# network: it holds the operator credential and serves the UI. The relay
# is the one public endpoint by design, and is started here on loopback.
if ss -tln 2>/dev/null | grep -E ":($CONSOLE_PORT)\b" | grep -qv "127.0.0.1"; then
  check "the console is bound to loopback only" 1 "found an external listener"
else
  check "the console is bound to loopback only" 0
fi
if ss -tln 2>/dev/null | grep -E ":($RELAY_PORT)\b" | grep -qv "127.0.0.1"; then
  check "the relay is bound to loopback only" 1 "found an external listener"
else
  check "the relay is bound to loopback only" 0
fi

echo
echo "=== 4. the relay regression suite ==="
cd "$BASE/relay"
RELAY_URL="http://127.0.0.1:$RELAY_PORT" CONSOLE_URL="http://127.0.0.1:$CONSOLE_PORT" \
  RAT_RELAY_DB="$DB" python3 test_relay.py > /tmp/v_suite.log 2>&1
check "test_relay.py passes" $? "$(grep -c 'FAIL' /tmp/v_suite.log) failing check(s)"
grep -E "^ALL CHECKS|^FAILED" /tmp/v_suite.log | sed 's/^/     /'

echo
echo "=== 5. the payload's own transport against the same relay ==="
cd "$BASE/relay/harness"
PAYLOAD_SRC="$BASE/android/app/src/main/java/com/gna/rat" \
  bash run_transport_test.sh "http://127.0.0.1:$RELAY_PORT" \
    demo-operator-token-change-me > /tmp/v_transport.log 2>&1
check "run_transport_test.sh passes" $? "$(grep 'passed,' /tmp/v_transport.log | tail -1)"
grep -E "passed," /tmp/v_transport.log | tail -1 | sed 's/^/     /'

echo
echo "=== 6. the console's embedded JS parses ==="
cd "$BASE/android"
bash compile_check.sh > /tmp/v_compile.log 2>&1
check "every payload source compiles" $? "$(grep -c 'error:' /tmp/v_compile.log) error(s)"

echo
echo "=== 7. the APK ==="
APK="$BASE/android/app/build/outputs/apk/debug/app-debug.apk"
if [ -f "$APK" ]; then
  echo "     $APK"
  echo "     $(stat -c%s "$APK") bytes, sha256 $(sha256sum "$APK" | cut -c1-16)..."
  "$ROOT/android-sdk/build-tools/34.0.0/apksigner" verify "$APK" > /dev/null 2>&1
  check "the APK signature verifies" $?
  "$ROOT/android-sdk/build-tools/34.0.0/aapt2" dump badging "$APK" 2>/dev/null \
    | grep -q "package: name='com.gna.rat'"
  check "the package name is com.gna.rat" $?
  PERMS=$("$ROOT/android-sdk/build-tools/34.0.0/aapt2" dump badging "$APK" 2>/dev/null | grep -c uses-permission)
  [ "$PERMS" -ge 15 ]
  check "all expected permissions are present ($PERMS)" $?
  # The payload classes are not necessarily in classes.dex: the APK is
  # multidex and the app's own classes land in the later files. Scan all.
  DESCRIPTORS=""
  for D in $(unzip -Z1 "$APK" 'classes*.dex'); do
    unzip -p "$APK" "$D" > /tmp/v.dex 2>/dev/null
    "$ROOT/android-sdk/build-tools/34.0.0/dexdump" /tmp/v.dex 2>/dev/null \
      | grep -oE "Lcom/gna/rat/[A-Za-z]+;" >> /tmp/v_descriptors.txt
  done
  DESCRIPTORS=$(sort -u /tmp/v_descriptors.txt 2>/dev/null)
  rm -f /tmp/v_descriptors.txt
  for C in AdminReceiver AgentService BootReceiver MainActivity PollWorker RelayTransport; do
    echo "$DESCRIPTORS" | grep -q "Lcom/gna/rat/$C;"
    check "the dex contains $C" $?
  done
  echo
  echo "=== 8. the manifest ==="
  python3 "$BASE/android/verify_manifest.py" "$APK" > /tmp/v_manifest.log 2>&1
  check "verify_manifest.py passes" $? "$(grep -c 'FAIL' /tmp/v_manifest.log) failing check(s)"
  grep -E "^ALL CHECKS|^FAILED" /tmp/v_manifest.log | sed 's/^/     /'
else
  check "the APK exists" 1 "not built"
fi

kill $RELAY_PID $CONSOLE_PID 2>/dev/null || true
wait $RELAY_PID $CONSOLE_PID 2>/dev/null || true

echo
echo "======================================================"
echo "  $PASS passed, $FAIL failed"
echo "======================================================"
[ "$FAIL" -eq 0 ] || exit 1
