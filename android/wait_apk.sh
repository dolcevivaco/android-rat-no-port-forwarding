#!/usr/bin/env bash
# Poll until the APK exists, then report the outcome.
set -u
APK=/mnt/d/rat-project/android/app/build/outputs/apk/debug/app-debug.apk
for i in $(seq 1 100); do
  if [ -f "$APK" ]; then
    echo "[wait] APK present"
    ls -la "$APK"
    exit 0
  fi
  if ! pgrep -f "gradle" >/dev/null; then
    echo "[wait] gradle exited without an APK"
    tail -50 /tmp/android_build.log
    exit 1
  fi
  sleep 6
done
echo "[wait] timed out"
exit 2
