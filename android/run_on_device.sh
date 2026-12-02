#!/usr/bin/env bash
# Install the APK on the emulator, start the agent, and confirm the device
# registers with the relay and executes a command.
set -u
ROOT=/mnt/d/androidtoolchain
export ANDROID_HOME="$ROOT/android-sdk"
export ANDROID_SDK_ROOT="$ROOT/android-sdk"
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"

ADB="$ANDROID_HOME/platform-tools/adb"
APK=/mnt/d/rat-project/android/app/build/outputs/apk/debug/app-debug.apk
RELAY="${RELAY_URL:-http://10.0.2.2:8443}"
TOKEN="${OPERATOR_TOKEN:-demo-operator-token-change-me}"
PKG=com.gna.rat

echo "==> Devices"
$ADB devices -l

if ! $ADB devices | grep -q "emulator-"; then
  echo "error: no emulator attached"
  exit 1
fi

echo "==> Installing $APK"
# Check the install: adb can report a failure in its output and still
# exit 0, and every later step then fails for the wrong reason.
INSTALL_OUT=$($ADB install -r "$APK" 2>&1)
echo "$INSTALL_OUT" | tail -3 | sed 's/^/    /'
if ! echo "$INSTALL_OUT" | grep -q "Success"; then
  echo "error: the APK did not install."
  echo "       If the device has not finished booting, wait and retry."
  exit 1
fi
if ! $ADB shell pm list packages 2>&1 | grep -q "$PKG"; then
  echo "error: $PKG is not in the package list after installing."
  exit 1
fi

echo "==> Granting runtime permissions"
for P in READ_SMS READ_CALL_LOG READ_CONTACTS ACCESS_FINE_LOCATION \
         ACCESS_COARSE_LOCATION CAMERA RECORD_AUDIO POST_NOTIFICATIONS; do
  OUT=$($ADB shell pm grant "$PKG" "android.permission.$P" 2>&1 | tr -d '\r')
  if echo "$OUT" | grep -qiE "error|exception|not found|denied"; then
    echo "    $P: NOT GRANTED ($OUT)"
  else
    echo "    $P: granted"
  fi
done

echo "==> Writing the relay config into the app"
# The relay address is stored in the app's private prefs. Push it via the
# shared-prefs file so no UI interaction is needed.
$ADB shell "run-as $PKG mkdir -p /data/data/$PKG/shared_prefs" 2>/dev/null || true
CONFIG=$(cat <<EOF
<?xml version='1.0' encoding='utf-8' standalone='yes' ?>
<map>
    <string name="relay_url">$RELAY</string>
    <string name="operator_token">$TOKEN</string>
    <int name="poll_min_seconds" value="5" />
    <int name="poll_max_seconds" value="60" />
    <boolean name="registered" value="false" />
</map>
EOF
)
$ADB shell "run-as $PKG sh -c 'cat > /data/data/$PKG/shared_prefs/rat_config.xml'" <<< "$CONFIG" 2>&1 | sed 's/^/    /'

echo "==> Starting the agent service"
$ADB shell am start-foreground-service -n "$PKG/.AgentService" 2>&1 | sed 's/^/    /'
sleep 3
$ADB shell am startservice -n "$PKG/.AgentService" 2>&1 | sed 's/^/    /'

echo "==> Logcat (RATAgent tag)"
$ADB logcat -d -s RATAgent:* 2>/dev/null | tail -30

echo "==> Is the device visible on the relay?"
curl -s -m 8 -H "X-Operator-Token: $TOKEN" "$RELAY/op/devices" \
  | python3 -m json.tool 2>/dev/null | head -30

echo "==> Device id on the handset:"
$ADB shell "run-as $PKG cat /data/data/$PKG/shared_prefs/rat_config.xml" 2>/dev/null | head -10