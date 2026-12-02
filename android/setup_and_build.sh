#!/usr/bin/env bash
#
# One-command setup: install a self-contained Android toolchain and build
# the APK. No root required. Everything lands under ./toolchain (or
# $TOOLCHAIN_DIR).
#
#   ./setup_and_build.sh
#
# Useful on a fresh clone where Android Studio is not installed.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLCHAIN_DIR="${TOOLCHAIN_DIR:-$HERE/../toolchain}"
cd "$HERE"

log() { echo; echo "==> $*"; }

mkdir -p "$TOOLCHAIN_DIR"
cd "$TOOLCHAIN_DIR"

# ---------- JDK 17 ----------
if [ ! -x "$TOOLCHAIN_DIR/jdk/bin/javac" ]; then
  log "Downloading JDK 17 (Temurin)"
  curl -fsSL --retry 3 -o jdk.tar.gz \
    "https://api.adoptium.net/v3/binary/latest/17/ga/linux/x64/jdk/hotspot/normal/eclipse"
  mkdir -p jdk_tmp && tar -xzf jdk.tar.gz -C jdk_tmp
  mv jdk_tmp/*/jdk jdk 2>/dev/null || mv jdk_tmp/* jdk
  rm -rf jdk_tmp jdk.tar.gz
fi
export JAVA_HOME="$TOOLCHAIN_DIR/jdk"
export PATH="$JAVA_HOME/bin:$PATH"

# ---------- Gradle ----------
if [ ! -x "$TOOLCHAIN_DIR/gradle-8.7/bin/gradle" ]; then
  log "Downloading Gradle 8.7"
  curl -fsSL --retry 3 -o gradle.zip \
    "https://services.gradle.org/distributions/gradle-8.7-bin.zip"
  unzip -q -o gradle.zip && rm -f gradle.zip
fi
export PATH="$TOOLCHAIN_DIR/gradle-8.7/bin:$PATH"

# ---------- Android SDK ----------
if [ ! -x "$TOOLCHAIN_DIR/android-sdk/cmdline-tools/latest/bin/sdkmanager" ]; then
  log "Downloading Android command line tools"
  CMDLINE_URL=$(curl -fsSL "https://dl.google.com/android/repository/repository2-3.xml" \
    | grep -o 'commandlinetools-linux-[0-9]*_latest.zip' | sort -V | tail -1)
  [ -z "$CMDLINE_URL" ] && CMDLINE_URL="commandlinetools-linux-11076708_latest.zip"
  curl -fsSL --retry 3 -o cmdline.zip "https://dl.google.com/android/repository/$CMDLINE_URL"
  mkdir -p "$TOOLCHAIN_DIR/android-sdk/cmdline-tools/tmp"
  unzip -q -o cmdline.zip -d "$TOOLCHAIN_DIR/android-sdk/cmdline-tools/tmp"
  mv "$TOOLCHAIN_DIR/android-sdk/cmdline-tools/tmp/cmdline-tools" \
     "$TOOLCHAIN_DIR/android-sdk/cmdline-tools/latest"
  rm -rf "$TOOLCHAIN_DIR/android-sdk/cmdline-tools/tmp" cmdline.zip
fi
export ANDROID_HOME="$TOOLCHAIN_DIR/android-sdk"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"

log "Installing SDK packages"
yes 2>/dev/null | sdkmanager --licenses > /dev/null 2>&1 || true
sdkmanager --install "platform-tools" "platforms;android-34" "build-tools;34.0.0" 2>&1 | tail -3

# ---------- Build ----------
cd "$HERE"
echo "sdk.dir=$ANDROID_HOME" > local.properties
log "Building the APK"
bash ./build.sh debug

log "Done"
echo "APK: $HERE/app/build/outputs/apk/debug/app-debug.apk"
