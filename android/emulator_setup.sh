#!/usr/bin/env bash
# Install the emulator + a system image and try to boot an AVD.
# No KVM here, so this uses software rendering and may be very slow.
set -u
ROOT=/mnt/d/androidtoolchain
export ANDROID_HOME="$ROOT/android-sdk"
export ANDROID_SDK_ROOT="$ROOT/android-sdk"
export JAVA_HOME="$ROOT/jdk"
export PATH="$JAVA_HOME/bin:$ROOT/gradle-8.7/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"

AVD_HOME="$HOME/.cache/avd"
mkdir -p "$AVD_HOME"

echo "==> Installing emulator package"
sdkmanager --install "emulator" 2>&1 | tail -3

echo "==> Looking for a system image"
# Prefer the ATD (Automated Test Device) images: they are stripped of Play
# and most UI components, so they are smaller and far quicker to boot. That
# matters here because there is no KVM acceleration.
#
# The available packages are listed once into a file: sdkmanager --list is
# slow, and its deprecation banner is written to stderr, which would break
# a `sdkmanager --list | grep` pipeline.
SDK_LIST=/tmp/sdk_packages.txt
sdkmanager --list > "$SDK_LIST" 2>/dev/null

IMG=""
# The package listing uses slashes (system-images/android-30/aosp_atd/x86_64)
# while sdkmanager --install takes the same string with semicolons.
# A COMPLETE image, not an ATD one: the ATD images omit system services
# and stall before the package manager comes up on a software-emulated
# machine.
for CAND in "system-images/android-29/default/x86_64" \
            "system-images/android-30/default/x86_64" \
            "system-images/android-30/google_apis/x86_64" \
            "system-images/android-31/default/x86_64"; do
  if grep -q "$CAND" "$SDK_LIST"; then
    IMG=$(echo "$CAND" | tr '/' ';')
    break
  fi
done

if [ -z "$IMG" ]; then
  echo "==> No x86_64 image found; listing what is available"
  sdkmanager --list 2>/dev/null | grep "system-images" | head -20
  exit 1
fi

echo "==> Installing $IMG"
sdkmanager --install "$IMG" 2>&1 | tail -3

echo "==> Creating the AVD"
AVD_NAME="rat_test"
echo "no" | avdmanager delete avd -n "$AVD_NAME" 2>/dev/null || true
echo "no" | avdmanager create avd -n "$AVD_NAME" -k "$IMG" -d pixel_6 --force 2>&1 | tail -3

echo "==> Starting the emulator (software rendering, no KVM)"
# Without KVM the emulator needs an explicit opt-in for TCG software
# emulation; it refuses to start with "-accel off" otherwise.
export ANDROID_I_WANT_MY_TCG=yes
nohup emulator -avd "$AVD_NAME" \
  -no-window -no-audio -no-boot-anim \
  -gpu swiftshader_indirect -no-snapshot \
  -accel off \
  -partition-size 2048 \
  -memory 2048 \
  > /tmp/emulator.log 2>&1 &
echo "emulator pid $!"

echo "==> Waiting for boot (this can take a long time without KVM)"
adb start-server 2>/dev/null
BOOTED=0
for i in $(seq 1 120); do
  if adb devices | grep -q "emulator-"; then
    # The package manager answering is the reliable boot signal;
    # sys.boot_completed is not set on every image.
    OUT=$(adb shell 'pm list packages 2>&1 | head -1' 2>/dev/null | tr -d '\r')
    if echo "$OUT" | grep -q "package:"; then
      echo "==> BOOTED after ~$((i*15))s"
      BOOTED=1
      break
    fi
  fi
  sleep 15
done

if [ "$BOOTED" != "1" ]; then
  echo "==> DID NOT BOOT in 30 minutes"
  tail -20 /tmp/emulator.log
  exit 1
fi

echo "==> Device:"
adb devices -l
adb shell getprop ro.build.version.release
adb shell getprop ro.build.version.sdk