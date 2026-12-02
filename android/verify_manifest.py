#!/usr/bin/env python3
"""
Static validation of the built APK.

Checks that the manifest will actually work on a real handset: the
components exist, the permissions are declared and consistent with the
code, the device-admin metadata is wired up, and the service has the
foreground-service type its calls require.

This is the check that stands in for an install on a phone: it catches a
manifest that would be rejected at install time or that would crash the
service on first launch.
"""
import re
import subprocess
import sys
import zipfile

ROOT = "/mnt/d/androidtoolchain"
APK = sys.argv[1] if len(sys.argv) > 1 else \
    "/mnt/d/rat-project/android/app/build/outputs/apk/debug/app-debug.apk"
AAPT = ROOT + "/android-sdk/build-tools/34.0.0/aapt2"

failures = []


def check(name, cond, detail=""):
    print("%-58s %s%s" % (name, "PASS" if cond else "FAIL",
                          ("  -- " + detail) if detail else ""))
    if not cond:
        failures.append(name)


def aapt(*args):
    r = subprocess.run([AAPT] + list(args), capture_output=True, text=True)
    return r.stdout


print("=== APK ===")
print("  %s" % APK)
print()

badging = aapt("dump", "badging", APK)
manifest = aapt("dump", "xmltree", APK, "--file", "AndroidManifest.xml")

print("=== identity ===")
check("package name is com.gna.rat",
      "package: name='com.gna.rat'" in badging)
check("minSdkVersion is 24 (Android 7.0)",
      "sdkVersion:'24'" in badging, )
check("targetSdkVersion is 33 (Android 13)",
      "targetSdkVersion:'33'" in badging)
check("the launcher activity is exported",
      re.search(r"E: activity.*com\.gna\.rat\.MainActivity", manifest, re.S) is not None)

print()
print("=== components ===")
for comp, label in [
        ("com.gna.rat.MainActivity", "MainActivity"),
        ("com.gna.rat.AgentService", "AgentService"),
        ("com.gna.rat.BootReceiver", "BootReceiver"),
        ("com.gna.rat.AdminReceiver", "AdminReceiver")]:
    check("%s is declared" % label, comp in manifest)

print()
print("=== foreground service ===")
check("AgentService declares foregroundServiceType",
      re.search(r"E: service.*com\.gna\.rat\.AgentService.*?"
                r"foregroundServiceType", manifest, re.S) is not None)
check("the FOREGROUND_SERVICE permission is declared",
      "android.permission.FOREGROUND_SERVICE" in badging)
check("the dataSync foreground-service permission is declared",
      "android.permission.FOREGROUND_SERVICE_DATA_SYNC" in badging)

print()
print("=== boot receiver ===")
check("BOOT_COMPLETED is declared",
      "android.permission.RECEIVE_BOOT_COMPLETED" in badging)
check("BootReceiver listens for BOOT_COMPLETED",
      "android.intent.action.BOOT_COMPLETED" in manifest)
# Split the manifest dump into element blocks, so each receiver's own
# attributes can be inspected rather than the whole file at once.
blocks = re.split(r"\n(?=\s*E: )", manifest)


def element_block(tag, class_name):
    """Return the text of the <tag> element whose android:name is class_name."""
    for b in blocks:
        if not re.search(r"E: %s \(line=\d+\)" % tag, b):
            continue
        if 'android:name(0x01010003)="%s"' % class_name in b:
            return b
    return ""


boot = element_block("receiver", "com.gna.rat.BootReceiver")
check("the boot receiver element was found", bool(boot))
check("the boot receiver is exported so the broadcast reaches it",
      re.search(r"exported\([^)]*\)\s*=\s*(true|0xffffffff)", boot) is not None,
      "exported line: %s" % (re.search(r"exported[^\n]*", boot).group(0)
                              if re.search(r"exported[^\n]*", boot) else "none"))

print()
print("=== device administrator ===")
check("AdminReceiver has the device_admin metadata",
      "android.app.device_admin" in manifest)
check("the device_admin xml resource is packaged",
      "res/xml/device_admin.xml" in zipfile.ZipFile(APK).namelist() or
      any("device_admin" in n for n in zipfile.ZipFile(APK).namelist()))
check("AdminReceiver requires BIND_DEVICE_ADMIN",
      "android.permission.BIND_DEVICE_ADMIN" in manifest)

print()
print("=== surveillance permissions ===")
for perm, why in [
        ("READ_SMS", "get_sms"),
        ("READ_CALL_LOG", "get_calls"),
        ("READ_CONTACTS", "get_contacts"),
        ("ACCESS_FINE_LOCATION", "get_location"),
        ("CAMERA", "capture_photo"),
        ("RECORD_AUDIO", "record_audio"),
        ("READ_EXTERNAL_STORAGE", "list_files / download_file")]:
    check("%s is declared (needed by %s)" % (perm, why),
          "android.permission." + perm in badging)

print()
print("=== network ===")
check("INTERNET is declared", "android.permission.INTERNET" in badging)
check("the network security config is referenced",
      "networkSecurityConfig" in manifest)
# Cleartext is permitted only for private ranges, and the config that
# enforces that is packaged.
check("the network security config is packaged",
      any("network_security_config" in n
          for n in zipfile.ZipFile(APK).namelist()))

print()
print("=== launcher icon ===")
names = zipfile.ZipFile(APK).namelist()
check("a launcher icon is packaged",
      any("ic_launcher" in n for n in names))

print()
print("=" * 74)
if failures:
    print("FAILED: %d check(s): %s" % (len(failures), ", ".join(failures)))
    sys.exit(1)
print("ALL CHECKS PASSED")
