# Build environment notes

## Toolchain layout

`android/setup_and_build.sh` installs a self-contained toolchain under
`android/toolchain/` (or `$TOOLCHAIN_DIR`). No root is required. It
contains:

| Component | Version | Path |
|---|---|---|
| JDK | Temurin 17 | `toolchain/jdk` |
| Gradle | 8.7 | `toolchain/gradle-8.7` |
| Android SDK | platform-34, build-tools 34.0.0 | `toolchain/android-sdk` |

If you already have a JDK and the Android SDK installed, skip the script and
build directly:

```bash
cd android
export JAVA_HOME=/path/to/jdk17
export ANDROID_HOME=/path/to/android-sdk
echo "sdk.dir=$ANDROID_HOME" > local.properties
./build.sh debug
```

The build needs JDK 17 and `compileSdk 34`. The resulting APK runs on
Android 7.0 (API 24) and above.

## Gotchas found while setting this up

**`sdkmanager --list` prints package names with slashes, but `--install`
needs semicolons.**

```
listed:   system-images/android-30/aosp_atd/x86_64
install:  system-images;android-30;aosp_atd;x86_64
```

**`sdkmanager --list` writes a deprecation banner to stderr.** Piping it
into `grep` breaks the match. List once into a file and grep the file.

**The Android SDK's `android.jar` contains runtime stubs that throw
`"Stub!"`.** Compiling against it is fine; running against it is not. The
host-side transport test works around this by compiling two small stubs
(`android.os.Build`, `android.os.BatteryManager`) and placing them first on
the runtime classpath, so the payload's own `register()` runs unmodified.

**The APK is multidex.** The app's classes land in `classes2.dex` and
`classes3.dex`, not in `classes.dex`. Anything that inspects the dex has to
scan every `classes*.dex`.

**`aapt2 dump xmltree` prints booleans as `true`/`false`,** not as the raw
`0xffffffff` form. Parse the element blocks rather than matching one long
regex across the whole file.

## No KVM on this machine

There is no `/dev/kvm` here, so an emulator has to run with `-accel off` and
software rendering, and with `ANDROID_I_WANT_MY_TCG=yes` - without that
environment variable the emulator refuses to start and says so in its error
message.

**Use a complete system image, not an ATD one.** The `aosp_atd`
(Automated Test Device) images are stripped of many system services. They
boot faster, but on a software-emulated machine they stall before the
package manager comes up: `adb devices` shows the device, `adb shell`
connects, and then `pm list packages` answers "Can't find service:
package" forever. The APK cannot be installed and the demo cannot run.

Use `system-images;android-29;default;x86_64` instead - complete, and it
boots reliably, just slowly.

**Boot detection: check the package manager, not `sys.boot_completed`.**
That property is not set on every image. A reliable check is:

```bash
adb shell 'pm list packages 2>&1 | head -1' | grep -q "package:"
```

Give it 25-50 minutes on a machine with no KVM.

```bash
cd android
./emulator_setup.sh        # installs the image and boots an AVD
./run_on_device.sh         # installs the APK, grants permissions, starts it
```

With 3 GB of RAM and no acceleration this is slow, and the emulator is a
poor substitute for real hardware. A physical handset connected over ADB is
the meaningful test.

## Build times

A cold Gradle build takes about 4-5 minutes here, most of it downloading
the Android Gradle Plugin and its dependencies. For a fast syntax and type
check that takes seconds, use:

```bash
./compile_check.sh
```

It compiles every payload source against `android.jar` directly and prints
the exact javac diagnostics.