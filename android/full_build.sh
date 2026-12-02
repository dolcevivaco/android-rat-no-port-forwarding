#!/usr/bin/env bash
# Full Gradle build with a clean log, then verify the APK.
set -u
ROOT=/mnt/d/androidtoolchain
export JAVA_HOME="$ROOT/jdk"
export ANDROID_HOME="$ROOT/android-sdk"
export ANDROID_SDK_ROOT="$ROOT/android-sdk"
export PATH="$JAVA_HOME/bin:$ROOT/gradle-8.7/bin:$PATH"

cd /mnt/d/rat-project/android
echo "sdk.dir=$ANDROID_HOME" > local.properties

echo "[build] gradle assembleDebug"
gradle --no-daemon assembleDebug > /tmp/gradle_full.log 2>&1
RC=$?
echo "[build] gradle exit=$RC"
if [ $RC -ne 0 ]; then
  echo "--- errors ---"
  grep -E "error:|FAILURE|What went wrong|Caused by" /tmp/gradle_full.log | head -40
  exit $RC
fi
echo "--- tail ---"
tail -15 /tmp/gradle_full.log
echo
echo "--- APK ---"
ls -la app/build/outputs/apk/debug/*.apk
