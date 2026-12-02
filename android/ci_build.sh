#!/usr/bin/env bash
# Wait for the SDK install to finish, then build the APK.
set -u
ROOT=/mnt/d/androidtoolchain
export JAVA_HOME="$ROOT/jdk"
export ANDROID_HOME="$ROOT/android-sdk"
export ANDROID_SDK_ROOT="$ROOT/android-sdk"
export PATH="$JAVA_HOME/bin:$ROOT/gradle-8.7/bin:$PATH"

while pgrep -f "sdkmanager" > /dev/null; do sleep 15; done
echo "[wait] sdkmanager finished"
ls "$ANDROID_HOME/platforms" "$ANDROID_HOME/build-tools" 2>/dev/null

cd /mnt/d/rat-project/android
echo "sdk.dir=$ANDROID_HOME" > local.properties
echo "[build] starting gradle assembleDebug"
gradle --no-daemon assembleDebug 2>&1 | tail -60
echo "[build] exit=$?"
ls -la app/build/outputs/apk/debug/ 2>/dev/null
