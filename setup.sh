#!/usr/bin/env bash
#
# One-command setup for a fresh clone.
#
#   git clone <repo>
#   cd <repo>
#   ./setup.sh
#
# It installs everything needed (JDK 17, Gradle, Android SDK), builds the
# APK, starts the relay and the console, and prints what to type on the
# phone. No root, no Android Studio, no manual steps.
#
# Options:
#   ./setup.sh              full setup, then start the services
#   ./setup.sh --build-only just build the APK
#   ./setup.sh --lan        also bind the relay to 0.0.0.0 so a phone on
#                           the same Wi-Fi can reach it
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$HERE"

TOOLCHAIN_DIR="${TOOLCHAIN_DIR:-$HERE/toolchain}"
BUILD_ONLY=0
LAN=0
for ARG in "$@"; do
  case "$ARG" in
    --build-only) BUILD_ONLY=1 ;;
    --lan)        LAN=1 ;;
    -h|--help)    sed -n '2,20p' "$0"; exit 0 ;;
  esac
done

log() { echo; echo "==> $*"; }

# ---------------------------------------------------------------- toolchain
log "Checking the toolchain"
if [ ! -x "$TOOLCHAIN_DIR/jdk/bin/javac" ] || \
   [ ! -x "$TOOLCHAIN_DIR/gradle-8.7/bin/gradle" ] || \
   [ ! -x "$TOOLCHAIN_DIR/android-sdk/cmdline-tools/latest/bin/sdkmanager" ]; then
  echo "    installing (first run only, a few minutes)"
  bash "$HERE/android/setup_and_build.sh"
else
  echo "    already present"
fi

export JAVA_HOME="$TOOLCHAIN_DIR/jdk"
export ANDROID_HOME="$TOOLCHAIN_DIR/android-sdk"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export PATH="$JAVA_HOME/bin:$TOOLCHAIN_DIR/gradle-8.7/bin:$PATH"

# --------------------------------------------------------------------- APK
log "Building the APK"
cd "$HERE/android"
echo "sdk.dir=$ANDROID_HOME" > local.properties
gradle --no-daemon assembleDebug > /tmp/setup_build.log 2>&1 || {
  echo "BUILD FAILED - see /tmp/setup_build.log"
  grep -E "error:|FAILURE|What went wrong" /tmp/setup_build.log | head -20
  exit 1
}
APK="$HERE/android/app/build/outputs/apk/debug/app-debug.apk"
ls -la "$APK"
echo "sha256: $(sha256sum "$APK" | cut -d' ' -f1)"

# ---------------------------------------------------------------- services
if [ "$BUILD_ONLY" = "1" ]; then
  log "Build only - done"
  echo "APK: $APK"
  exit 0
fi

log "Starting the relay and the console"
cd "$HERE/relay"

# A port already in use would otherwise produce a traceback from the
# server and a confusing failure later.
for P in 8443 8080; do
  if ss -tln 2>/dev/null | grep -qE ":$P\b"; then
    echo "error: port $P is already in use."
    echo "       Stop whatever is listening on it, or change relay_port and"
    echo "       console_port in relay/config.json."
    exit 1
  fi
done

if [ "$LAN" = "1" ]; then
  LAN_IP=$(hostname -I | awk '{print $1}')
  echo "    binding the relay to 0.0.0.0 (LAN IP $LAN_IP)"
  python3 relay.py --host 0.0.0.0 --port 8443 > "$HERE/relay.log" 2>&1 &
  RELAY_PID=$!
  RAT_RELAY_URL="http://$LAN_IP:8443" python3 console.py > "$HERE/console.log" 2>&1 &
  CONSOLE_PID=$!
  RELAY_URL_FOR_PHONE="http://$LAN_IP:8443"
else
  python3 relay.py > "$HERE/relay.log" 2>&1 &
  RELAY_PID=$!
  RAT_RELAY_URL="http://127.0.0.1:8443" python3 console.py > "$HERE/console.log" 2>&1 &
  CONSOLE_PID=$!
  RELAY_URL_FOR_PHONE="http://<this machine's IP>:8443"
fi

sleep 4

# ------------------------------------------------------------------- check
log "Checking the services"
curl -sf -m 5 http://127.0.0.1:8443/health > /dev/null && echo "    relay    OK" || {
  echo "    relay    FAILED"; tail -20 "$HERE/relay.log"; exit 1; }
curl -sf -m 5 http://127.0.0.1:8080/api/status > /dev/null && echo "    console OK" || {
  echo "    console FAILED"; tail -20 "$HERE/console.log"; exit 1; }

TOKEN=$(python3 -c "import json;print(json.load(open('$HERE/relay/config.json'))['operator_token'])")

cat <<EOF

======================================================
  READY
======================================================

  APK        $APK
  Console    http://127.0.0.1:8080
  Relay      http://127.0.0.1:8443

  On the phone, open "Device Agent" and enter:

      Relay URL      $RELAY_URL_FOR_PHONE
      Operator token $TOKEN

  Then tap:
      Grant permissions  ->  accept all
      Activate device administrator  ->  confirm
      Start agent service

  The phone appears in the console's device list within a few seconds.

  To stop the services:
      kill $RELAY_PID $CONSOLE_PID

  Logs:
      $HERE/relay.log
      $HERE/console.log

======================================================
EOF
