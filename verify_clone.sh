#!/usr/bin/env bash
#
# End-to-end verification: clone the published repository into a clean
# directory and build the APK from the clone, using a local toolchain.
#
# This proves that someone else can clone and build the project - the whole
# point of publishing it.
set -u
ROOT=/mnt/d/androidtoolchain
export JAVA_HOME="$ROOT/jdk"
export ANDROID_HOME="$ROOT/android-sdk"
export ANDROID_SDK_ROOT="$ROOT/android-sdk"
export PATH="$JAVA_HOME/bin:$ROOT/gradle-8.7/bin:$PATH"

REPO_URL="${1:-https://github.com/dolcevivaco/android-rat-no-port-forwarding.git}"
WORK="${2:-/tmp/clone-verify}"

echo "==> Removing any previous clone"
rm -rf "$WORK"

echo "==> Cloning $REPO_URL"
git clone --depth 1 "$REPO_URL" "$WORK" 2>&1 | tail -5
if [ ! -d "$WORK/.git" ]; then
  echo "error: clone failed"
  exit 1
fi

echo
echo "==> What came down"
cd "$WORK"
echo "    files: $(git ls-files | wc -l)"
git log --oneline | head -3
echo

echo "==> Building the APK from the clone"
cd "$WORK/android"
echo "sdk.dir=$ANDROID_HOME" > local.properties
gradle --no-daemon assembleDebug > /tmp/clone_build.log 2>&1
RC=$?
if [ $RC -ne 0 ]; then
  echo "    BUILD FAILED"
  grep -E "error:|FAILURE|What went wrong" /tmp/clone_build.log | head -20
  exit $RC
fi
echo "    BUILD OK"
ls -la app/build/outputs/apk/debug/*.apk

echo
echo "==> Verifying the freshly built APK"
APK="$WORK/android/app/build/outputs/apk/debug/app-debug.apk"
BT="$ROOT/android-sdk/build-tools/34.0.0"
"$BT/aapt2" dump badging "$APK" 2>/dev/null | head -3
echo "    sha256: $(sha256sum "$APK" | cut -d' ' -f1)"
echo "    permission count: $("$BT/aapt2" dump badging "$APK" 2>/dev/null | grep -c uses-permission)"

echo
echo "==> Running the relay test suite from the clone"
cd "$WORK/relay"
python3 relay.py > /tmp/clone_relay.log 2>&1 &
RELAY_PID=$!
sleep 3
python3 console.py > /tmp/clone_console.log 2>&1 &
CONSOLE_PID=$!
sleep 3
python3 test_relay.py
TEST_RC=$?
kill $RELAY_PID $CONSOLE_PID 2>/dev/null || true

echo
echo "==> Running the payload transport test from the clone"
cd "$WORK/relay/harness"
PAYLOAD_SRC="$WORK/android/app/src/main/java/com/gna/rat" \
  bash run_transport_test.sh http://127.0.0.1:8443 demo-operator-token-change-me 2>&1 | tail -5

echo
if [ $RC -eq 0 ] && [ $TEST_RC -eq 0 ]; then
  echo "======================================================"
  echo "CLONE VERIFICATION PASSED"
  echo "A fresh clone builds the APK and passes the relay tests."
  echo "======================================================"
else
  echo "CLONE VERIFICATION FAILED"
  exit 1
fi
