package com.gna.rat;

import org.json.JSONObject;

/**
 * JSON helpers that never throw.
 *
 * org.json's JSONObject.put declares JSONException, so a put inside an
 * error-handling catch block would have to be wrapped again - and a wrapped
 * put can still throw, which turns a handled failure into an unhandled one.
 * These helpers swallow the failure instead, because the only sensible
 * thing to do when the error object itself cannot be written is to drop it.
 */
public final class Json {

    private Json() {
    }

    /** Put a value, ignoring any JSON error. */
    public static void put(JSONObject target, String key, Object value) {
        if (target == null) {
            return;
        }
        try {
            target.put(key, value);
        } catch (Throwable ignored) {
        }
    }

    /** Build a single-key error object. */
    public static JSONObject error(String message) {
        JSONObject o = new JSONObject();
        put(o, "error", message);
        return o;
    }
}
