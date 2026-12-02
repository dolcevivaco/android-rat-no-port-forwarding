#!/usr/bin/env bash
#
# Build the Android payload APK.
#
# Works on any machine with JDK 17+ and the Android SDK. The SDK location is
# taken from ANDROID_HOME / ANDROID_SDK_ROOT, or from local.properties.
#
#   ./build.sh              debug APK
#   ./build.sh release      release APK (debug-signed, see note in build.gradle)
#
# Output: android/app/build/outputs/apk/{debug,release}/app-*.apk
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$HERE"

VARIANT="${1:-debug}"

if [ -z "${ANDROID_HOME:-}" ] && [ -z "${ANDROID_SDK_ROOT:-}" ]; then
  if [ -f local.properties ]; then
    # local.properties already carries sdk.dir
    :
  else
    echo "error: set ANDROID_HOME or create local.properties with sdk.dir=/path/to/sdk"
    exit 1
  fi
fi

echo "==> Building $VARIANT APK"
if [ -x "./gradlew" ]; then
  GRADLE="./gradlew"
elif command -v gradle >/dev/null 2>&1; then
  GRADLE="gradle"
else
  echo "error: no gradle wrapper and no gradle on PATH"
  exit 1
fi

"$GRADLE" --no-daemon "assemble${VARIANT^}"

APK_DIR="app/build/outputs/apk/$VARIANT"
echo
echo "==> Built artifacts:"
ls -la "$APK_DIR"/*.apk
echo
echo "Install with:"
echo "  adb install -r $APK_DIR/*.apk"
