#!/usr/bin/env bash
# Watch the Gradle build until the APK appears or it dies.
set -u
LOG=/tmp/android_build.log
for i in $(seq 1 120); do
  if ls /mnt/d/rat-project/android/app/build/outputs/apk/debug/*.apk >/dev/null 2>&1; then
    echo "[watch] APK appeared after ~$((i*10))s"
    ls -la /mnt/d/rat-project/android/app/build/outputs/apk/debug/*.apk
    exit 0
  fi
  if ! pgrep -f "gradle" >/dev/null && ! pgrep -f "ci_build.sh" >/dev/null; then
    echo "[watch] build process gone after ~$((i*10))s"
    echo "--- log tail ---"
    tail -40 "$LOG"
    exit 1
  fi
  sleep 10
done
echo "[watch] timed out after 20 minutes"
tail -40 "$LOG"
exit 2
