#!/usr/bin/env bash
#
# Run the payload's transport tests against a live relay.
#
# Compiles the REAL RelayTransport from the Android source tree - the same
# class the APK uses - and drives it through register -> poll -> postResult
# against a running relay. Only the Android-specific surveillance modules
# are unavailable off-device; the transport is the payload's own code.
#
# android.jar's classes are runtime stubs that throw, so two small host
# stubs (android.os.Build and android.os.BatteryManager) are compiled
# separately and placed FIRST on the runtime classpath, shadowing the
# throwing versions. The payload's own register() then runs unmodified.
#
#   ./run_transport_test.sh [relayUrl] [operatorToken]
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$HERE"

RELAY="${1:-http://127.0.0.1:8443}"
TOKEN="${2:-demo-operator-token-change-me}"
PAYLOAD_SRC="${PAYLOAD_SRC:-../../android/app/src/main/java/com/gna/rat}"

JSON_JAR_VERSION="20240303"
JSON_JAR="json-${JSON_JAR_VERSION}.jar"

if [ ! -f "$JSON_JAR" ]; then
  echo "==> Fetching org.json"
  curl -fsSL -o "$JSON_JAR" \
    "https://repo1.maven.org/maven2/org/json/json/${JSON_JAR_VERSION}/json-${JSON_JAR_VERSION}.jar"
fi

if [ -n "${JAVA_HOME:-}" ] && [ -x "$JAVA_HOME/bin/javac" ]; then
  JAVAC="$JAVA_HOME/bin/javac"; JAVA="$JAVA_HOME/bin/java"
elif command -v javac >/dev/null 2>&1; then
  JAVAC="javac"; JAVA="java"
else
  echo "error: no JDK found. Set JAVA_HOME or install JDK 17+."
  exit 1
fi

if [ ! -f "$PAYLOAD_SRC/RelayTransport.java" ]; then
  echo "error: payload sources not found at $PAYLOAD_SRC"
  exit 1
fi

# android.jar satisfies every android.* reference at COMPILE time.
ANDROID_JAR="${ANDROID_JAR:-/mnt/d/androidtoolchain/android-sdk/platforms/android-34/android.jar}"
if [ ! -f "$ANDROID_JAR" ]; then
  echo "error: android.jar not found at $ANDROID_JAR"
  echo "       set ANDROID_JAR to your SDK's platforms/android-34/android.jar"
  exit 1
fi

echo "==> Compiling the payload transport against android.jar"
rm -rf classes stub-classes
"$JAVAC" -nowarn -cp "$JSON_JAR:$ANDROID_JAR" -d classes \
  "$PAYLOAD_SRC/RelayTransport.java" \
  "$PAYLOAD_SRC/Battery.java" \
  "$PAYLOAD_SRC/Json.java" \
  "$PAYLOAD_SRC/App.java" \
  Harness.java TransportTest.java 2>&1 | grep -v "^Note:" || true

if [ ! -f classes/com/gna/rat/TransportTest.class ]; then
  echo "error: compilation failed"
  exit 1
fi

echo "==> Compiling the runtime stubs (shadow android.jar's throwing stubs)"
mkdir -p stub-classes
"$JAVAC" -nowarn -cp "$ANDROID_JAR" -d stub-classes \
  stubs/android/os/Build.java \
  stubs/android/os/BatteryManager.java 2>&1 | grep -v "^Note:" || true

echo "==> Running the network policy test"
rm -rf np-classes
mkdir -p np-classes
"$JAVAC" -nowarn -d np-classes \
  "$PAYLOAD_SRC/NetworkPolicy.java" \
  NetworkPolicyTest.java 2>&1 | grep -v "^Note:" || true
"$JAVA" -cp np-classes com.gna.rat.NetworkPolicyTest
NP_RC=$?

echo
echo "==> Running against $RELAY"
# stub-classes comes FIRST so it shadows android.jar's throwing stubs.
"$JAVA" -cp "stub-classes:classes:$JSON_JAR:$ANDROID_JAR" \
  com.gna.rat.TransportTest "$RELAY" "$TOKEN"
TR_RC=$?

if [ $NP_RC -ne 0 ] || [ $TR_RC -ne 0 ]; then
  echo "FAILED (network policy=$NP_RC transport=$TR_RC)"
  exit 1
fi
