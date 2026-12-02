package com.gna.rat;

import android.content.Context;
import android.content.SharedPreferences;

import java.util.UUID;

/**
 * Device identity and configuration store.
 *
 * The device id is generated once on first run and persisted, so that a
 * reboot does not create a new identity on the relay (report Table 3.4:
 * "Random identifier generated at first run"). The relay keeps an
 * allow-list of registered device ids, so the id also acts as the
 * credential that binds this implant to one operator's relay.
 */
public final class Config {

    private static final String PREFS = "rat_config";

    private static final String KEY_DEVICE_ID = "device_id";
    private static final String KEY_RELAY_URL = "relay_url";
    private static final String KEY_OPERATOR_TOKEN = "operator_token";
    private static final String KEY_POLL_MIN = "poll_min_seconds";
    private static final String KEY_POLL_MAX = "poll_max_seconds";
    private static final String KEY_REGISTERED = "registered";

    /** Default relay: the public HTTPS endpoint of the cloud relay. */
    public static final String DEFAULT_RELAY_URL = "https://relay.example.com";

    /** Minimum poll interval, seconds. Report Algorithm 4.3 default: 5. */
    public static final int DEFAULT_POLL_MIN = 5;

    /** Maximum adaptive poll interval, seconds. Report Algorithm 4.3 cap: 60. */
    public static final int DEFAULT_POLL_MAX = 60;

    private Config() {
    }

    private static SharedPreferences prefs(Context ctx) {
        return ctx.getApplicationContext()
                .getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    /** Stable per-install device id. Generated on first call, then reused. */
    public static synchronized String deviceId(Context ctx) {
        SharedPreferences p = prefs(ctx);
        String id = p.getString(KEY_DEVICE_ID, null);
        if (id == null || id.isEmpty()) {
            id = UUID.randomUUID().toString();
            p.edit().putString(KEY_DEVICE_ID, id).apply();
        }
        return id;
    }

    public static String relayUrl(Context ctx) {
        return prefs(ctx).getString(KEY_RELAY_URL, DEFAULT_RELAY_URL);
    }

    public static void setRelayUrl(Context ctx, String url) {
        prefs(ctx).edit().putString(KEY_RELAY_URL, url).apply();
    }

    public static String operatorToken(Context ctx) {
        return prefs(ctx).getString(KEY_OPERATOR_TOKEN, "");
    }

    public static void setOperatorToken(Context ctx, String token) {
        prefs(ctx).edit().putString(KEY_OPERATOR_TOKEN, token).apply();
    }

    public static int pollMin(Context ctx) {
        return prefs(ctx).getInt(KEY_POLL_MIN, DEFAULT_POLL_MIN);
    }

    public static int pollMax(Context ctx) {
        return prefs(ctx).getInt(KEY_POLL_MAX, DEFAULT_POLL_MAX);
    }

    /** set_poll overrides the transport bounds (report Table 3.3). */
    public static void setPollBounds(Context ctx, int min, int max) {
        prefs(ctx).edit()
                .putInt(KEY_POLL_MIN, Math.max(1, min))
                .putInt(KEY_POLL_MAX, Math.max(min, max))
                .apply();
    }

    public static boolean isRegistered(Context ctx) {
        return prefs(ctx).getBoolean(KEY_REGISTERED, false);
    }

    public static void setRegistered(Context ctx, boolean registered) {
        prefs(ctx).edit().putBoolean(KEY_REGISTERED, registered).apply();
    }
}
