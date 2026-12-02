package com.gna.rat;

import android.app.admin.DeviceAdminReceiver;
import android.content.Context;
import android.content.Intent;
import android.util.Log;
import android.widget.Toast;

/**
 * Device administrator receiver (report Section 4.3).
 *
 * Registration as a device administrator makes uninstallation require an
 * explicit extra step in Settings, which survives ordinary attempts to
 * remove the app. Needs no root, and it is visible in Settings - which is
 * one of the four detection signals the report identifies.
 */
public class AdminReceiver extends DeviceAdminReceiver {

    private static final String TAG = "RATAgent";

    @Override
    public void onEnabled(Context context, Intent intent) {
        Log.i(TAG, "device administrator enabled");
        AgentService.start(context);
    }

    @Override
    public void onDisabled(Context context, Intent intent) {
        Log.i(TAG, "device administrator disabled");
    }

    @Override
    public void onDisableRequested(Context context, Intent intent) {
        // The user is trying to revoke administration. Nothing is hidden:
        // the request is allowed to proceed, which is the honest behaviour.
        Log.i(TAG, "device administrator disable requested");
        Toast.makeText(context, "Device agent administrator being removed",
                Toast.LENGTH_SHORT).show();
    }

    @Override
    public CharSequence onDisableRequested(Context context, Intent intent) {
        return "Disabling the device agent stops its service.";
    }
}
