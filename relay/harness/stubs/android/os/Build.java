package android.os;

/**
 * Runtime stub for android.os.Build.
 *
 * The android.jar in the SDK contains classes whose methods throw "Stub!"
 * at runtime, so the payload's own register() cannot run off-device with
 * android.jar alone on the classpath. This class is compiled separately and
 * placed FIRST on the runtime classpath, shadowing android.jar's Build.
 *
 * Used ONLY by the host-side transport test. The APK uses the real
 * android.os.Build.
 */
public final class Build {
    public static final String MODEL = "Host-Harness";
    public static final String MANUFACTURER = "harness";
    public static final String BRAND = "harness";
    public static final String DEVICE = "harness";
    public static final String PRODUCT = "harness";
    public static final String BOARD = "harness";
    public static final String HARDWARE = "harness";
    public static final String ID = "HOST1";
    public static final String FINGERPRINT = "harness/harness/harness:14/HOST1/1:user/release-keys";
    public static final String SERIAL = "HOSTSERIAL";

    public static final class VERSION {
        public static final int SDK_INT = 34;
        public static final String RELEASE = "14";
    }
}
