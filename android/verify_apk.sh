#!/usr/bin/env bash
# Verify the built APK: manifest contents, permissions, components, dex.
set -u
ROOT=/mnt/d/androidtoolchain
APK=${1:-/mnt/d/rat-project/android/app/build/outputs/apk/debug/app-debug.apk}
AAPT="$ROOT/android-sdk/build-tools/34.0.0/aapt2"

if [ ! -f "$APK" ]; then
  echo "error: APK not found: $APK"
  exit 1
fi

echo "=== APK ==="
ls -la "$APK"
echo "size: $(stat -c%s "$APK") bytes"
echo "sha256: $(sha256sum "$APK" | cut -d' ' -f1)"
echo

echo "=== badging ==="
"$AAPT" dump badging "$APK" 2>/dev/null | head -12
echo

echo "=== permissions ==="
"$AAPT" dump badging "$APK" 2>/dev/null | grep "uses-permission" | sed 's/^/  /'
echo

echo "=== components ==="
"$AAPT" dump xmltree "$APK" --file AndroidManifest.xml 2>/dev/null \
  | grep -E "E: (activity|service|receiver)|A: .*name.*com\.gna\.rat" \
  | grep -oE 'com\.gna\.rat\.[A-Za-z]+' | sort -u | sed 's/^/  /'
echo

echo "=== dex classes (payload) ==="
unzip -p "$APK" classes.dex > /tmp/apk_classes.dex 2>/dev/null
"$ROOT/build-tools/34.0.0/dexdump" /tmp/apk_classes.dex 2>/dev/null \
  | grep -oE "Lcom/gna/rat/[A-Za-z]+;" | sort -u | sed 's/^/  /'
echo

echo "=== signed? ==="
unzip -l "$APK" 2>/dev/null | grep -E "META-INF/.*\.(RSA|SF|MF)" | sed 's/^/  /'
