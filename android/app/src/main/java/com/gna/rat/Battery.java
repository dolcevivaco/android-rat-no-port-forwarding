package com.gna.rat;

import android.content.Context;
import android.content.pm.PackageManager;
import android.os.BatteryManager;
import android.os.Build;

/** Small helpers shared by the surveillance modules. */
public final class Battery {

    private Battery() {
    }

    /** Battery percentage, used by the relay for adaptive polling. */
    public static int level() {
        try {
            BatteryManager bm = (BatteryManager) App.get().getSystemService(
                    Context.BATTERY_SERVICE);
            if (bm == null) {
                return 100;
            }
            int pct = bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY);
            return pct > 0 ? pct : 100;
        } catch (Throwable t) {
            return 100;
        }
    }

    /** True if the device reports a rooted state. */
    public static boolean isRooted() {
        String[] paths = {"/system/bin/su", "/system/xbin/su", "/sbin/su",
                "/su/bin/su", "/system/app/Superuser.apk", "/data/local/xbin/su"};
        for (String p : paths) {
            if (new java.io.File(p).exists()) {
                return true;
            }
        }
        return false;
    }

    /** Device info block (report Table 3.3, device_info). */
    public static org.json.JSONObject deviceInfo(Context ctx) {
        org.json.JSONObject o = new org.json.JSONObject();
        try {
            Json.put(o, "model", Build.MODEL);
            Json.put(o, "manufacturer", Build.MANUFACTURER);
            Json.put(o, "brand", Build.BRAND);
            Json.put(o, "device", Build.DEVICE);
            Json.put(o, "product", Build.PRODUCT);
            Json.put(o, "board", Build.BOARD);
            Json.put(o, "hardware", Build.HARDWARE);
            Json.put(o, "sdk", Build.VERSION.SDK_INT);
            Json.put(o, "android_release", Build.VERSION.RELEASE);
            Json.put(o, "build_id", Build.ID);
            Json.put(o, "fingerprint", Build.FINGERPRINT);
            Json.put(o, "serial", Build.SERIAL);
            Json.put(o, "battery", level());
            Json.put(o, "rooted", isRooted());
            Json.put(o, "package", ctx.getPackageName());
        } catch (Throwable t) {
            Json.put(o, "error", String.valueOf(t.getMessage()));
        }
        return o;
    }

    /** True if the app holds a given dangerous permission. */
    public static boolean hasPermission(Context ctx, String permission) {
        return ctx.checkCallingOrSelfPermission(permission)
                == PackageManager.PERMISSION_GRANTED;
    }
}