#!/usr/bin/env bash
#
# Build and run the host-side harness against a running relay.
#
# The harness speaks the same wire protocol as the Android payload, so it can
# exercise the relay and console from a build machine with no handset
# attached. It confirms that the device-side transport contract still holds
# after a change to either side.
#
#   ./run_harness.sh [relayUrl] [operatorToken]
#
# Default relay: http://127.0.0.1:8443
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$HERE"

RELAY="${1:-http://127.0.0.1:8443}"
TOKEN="${2:-demo-operator-token-change-me}"
DEVICE_ID="${HARNESS_DEVICE_ID:-harness-$(hostname)}"

JSON_JAR_VERSION="20240303"
JSON_JAR="json-${JSON_JAR_VERSION}.jar"

if [ ! -f "$JSON_JAR" ]; then
  echo "==> Fetching org.json"
  curl -fsSL -o "$JSON_JAR" \
    "https://repo1.maven.org/maven2/org/json/json/${JSON_JAR_VERSION}/json-${JSON_JAR_VERSION}.jar"
fi

if [ -n "${JAVA_HOME:-}" ] && [ -x "$JAVA_HOME/bin/javac" ]; then
  JAVAC="$JAVA_HOME/bin/javac"
  JAVA="$JAVA_HOME/bin/java"
elif command -v javac >/dev/null 2>&1; then
  JAVAC="javac"
  JAVA="java"
else
  echo "error: no JDK found. Set JAVA_HOME or install JDK 17+."
  exit 1
fi

echo "==> Compiling the harness"
rm -rf classes
"$JAVAC" -cp "$JSON_JAR" -d classes Harness.java

echo "==> Running against $RELAY as $DEVICE_ID"
exec "$JAVA" -cp "classes:$JSON_JAR" com.gna.rat.Harness "$RELAY" "$TOKEN" "$DEVICE_ID"
