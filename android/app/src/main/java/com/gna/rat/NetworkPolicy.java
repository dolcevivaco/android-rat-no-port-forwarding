package com.gna.rat;

/**
 * Allows cleartext HTTP only for the private address ranges used on a LAN.
 *
 * The shipped manifest points at res/xml/network_security_config.xml, which
 * permits cleartext HTTP only for private and loopback ranges. This class
 * mirrors that policy in code so the rule can be unit-tested off-device,
 * and so the console can explain to the operator why a host was refused.
 *
 * A public hostname still requires TLS, so a misconfigured deployment that
 * points at a public IP over HTTP fails loudly instead of leaking traffic.
 */
public final class NetworkPolicy {

    private NetworkPolicy() {
    }

    /**
     * True if this host may be reached over plain HTTP.
     *
     * Permitted: loopback (127.0.0.0/8, ::1), and the RFC 1918 private
     * ranges (10/8, 172.16/12, 192.168/16), plus the carrier NAT range
     * 100.64/10 that mobile hotspots commonly hand out.
     */
    public static boolean cleartextAllowed(String host) {
        if (host == null || host.isEmpty()) {
            return false;
        }
        String h = host.trim().toLowerCase();

        // Strip brackets from an IPv6 literal.
        if (h.startsWith("[") && h.endsWith("]")) {
            h = h.substring(1, h.length() - 1);
        }

        if (h.equals("localhost") || h.equals("::1")) {
            return true;
        }
        // The emulator reaches the host machine through this alias.
        if (h.equals("10.0.2.2") || h.equals("10.0.3.2")) {
            return true;
        }

        // Only an IP literal can be judged here; a hostname must use TLS.
        if (!isIpv4(h)) {
            return false;
        }

        String[] parts = h.split("\\.");
        int a = Integer.parseInt(parts[0]);
        int b = Integer.parseInt(parts[1]);

        if (a == 127) {
            return true;                       // loopback
        }
        if (a == 10) {
            return true;                       // 10.0.0.0/8
        }
        if (a == 192 && b == 168) {
            return true;                       // 192.168.0.0/16
        }
        if (a == 172 && b >= 16 && b <= 31) {
            return true;                       // 172.16.0.0/12
        }
        if (a == 100 && b >= 64 && b <= 127) {
            return true;                       // 100.64.0.0/10, carrier NAT
        }
        return false;
    }

    private static boolean isIpv4(String h) {
        String[] parts = h.split("\\.");
        if (parts.length != 4) {
            return false;
        }
        for (String p : parts) {
            if (p.isEmpty() || p.length() > 3) {
                return false;
            }
            for (int i = 0; i < p.length(); i++) {
                if (!Character.isDigit(p.charAt(i))) {
                    return false;
                }
            }
            if (Integer.parseInt(p) > 255) {
                return false;
            }
        }
        return true;
    }
}
