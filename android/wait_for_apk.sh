#!/usr/bin/env bash
# Block until the APK exists, the build dies, or 15 minutes pass.
set -u
APK=/mnt/d/rat-project/android/app/build/outputs/apk/debug/app-debug.apk
for i in $(seq 1 150); do
  if [ -f "$APK" ]; then
    echo "[wait] APK present"
    ls -la "$APK"
    exit 0
  fi
  if ! pgrep -f "gradle" >/dev/null; then
    echo "[wait] gradle exited with no APK"
    echo "--- errors ---"
    grep -E "error:|FAILURE|What went wrong|Caused by" /tmp/gradle_full.log | head -40
    exit 1
  fi
  sleep 6
done
echo "[wait] timed out after 15 min"
tail -20 /tmp/gradle_full.log
exit 2
