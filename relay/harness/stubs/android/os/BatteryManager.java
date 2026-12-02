package android.os;

/**
 * Runtime stub for android.os.BatteryManager.
 *
 * The payload's Battery helper calls getSystemService(BATTERY_SERVICE) and
 * casts the result. On a host there is no such service, so this stub
 * returns a fixed capacity instead of throwing.
 *
 * Used ONLY by the host-side transport test.
 */
public class BatteryManager {
    public static final String BATTERY_SERVICE = "battery";
    public static final String BATTERY_PROPERTY_CAPACITY = "capacity";

    public int getIntProperty(int id) {
        return 100;
    }
}
