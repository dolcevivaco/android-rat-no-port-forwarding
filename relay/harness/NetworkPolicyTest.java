package com.gna.rat;


/**
 * Host-side test for the network policy and the transport's URL handling.
 *
 * The policy decides which hosts may be reached over plain HTTP. Getting
 * this wrong in the permissive direction would send the command channel
 * over the clear on a public network, so the boundaries are checked
 * explicitly.
 */
public final class NetworkPolicyTest {

    private static int passed = 0;
    private static int failed = 0;

    public static void main(String[] args) {
        System.out.println("=== 1. private and loopback hosts may use cleartext ===");
        allow("127.0.0.1");
        allow("127.1.2.3");
        allow("localhost");
        allow("10.0.2.2");
        allow("10.0.3.2");
        allow("10.1.2.3");
        allow("192.168.1.5");
        allow("192.168.255.254");
        allow("172.16.0.1");
        allow("172.31.255.254");
        allow("100.64.0.1");
        allow("100.127.255.254");

        System.out.println();
        System.out.println("=== 2. public hosts must NOT use cleartext ===");
        deny("8.8.8.8");
        deny("1.1.1.1");
        deny("172.15.0.1");     // just below 172.16/12
        deny("172.32.0.1");     // just above 172.16/12
        deny("192.167.1.1");
        deny("192.169.1.1");
        deny("100.63.255.255"); // just below 100.64/10
        deny("100.128.0.1");    // just above 100.64/10
        deny("11.0.0.1");
        deny("9.255.255.255");
        deny("223.255.255.255");

        System.out.println();
        System.out.println("=== 3. hostnames are never allowed over cleartext ===");
        deny("relay.example.com");
        deny("github.com");
        deny("localhost.localdomain");

        System.out.println();
        System.out.println("=== 4. malformed input is denied, not crashed on ===");
        deny("");
        deny(null);
        deny("999.999.999.999");
        deny("1.2.3");
        deny("1.2.3.4.5");
        deny("not-an-ip");
        deny("192.168.1");
        deny("::ffff:192.168.1.1");

        System.out.println();
        System.out.println("=== 5. the bracket-stripping path is reachable ===");
        // "[::1]" strips to "::1", which the policy allows explicitly.
        check("a bracketed IPv6 loopback is allowed",
                NetworkPolicy.cleartextAllowed("[::1]"));

        System.out.println();
        System.out.println("=== 6. the policy matches the shipped network config ===");
        // Every range the network security config permits must be permitted
        // here too, or the two would disagree.
        String[] permittedByConfig = {
                "127.0.0.1", "localhost", "10.0.2.2", "10.0.3.2",
                "10.1.2.3", "172.16.0.1", "192.168.1.5", "100.64.0.1"};
        for (String h : permittedByConfig) {
            check("the config and the policy agree about " + h,
                    NetworkPolicy.cleartextAllowed(h));
        }

        System.out.println();
        System.out.println("======================================================");
        System.out.println(passed + " passed, " + failed + " failed");
        System.exit(failed == 0 ? 0 : 1);
    }

    private static void allow(String host) {
        check("cleartext allowed for " + host,
                NetworkPolicy.cleartextAllowed(host));
    }

    private static void deny(String host) {
        check("cleartext denied for " + host,
                !NetworkPolicy.cleartextAllowed(host));
    }

    private static void check(String name, boolean cond) {
        System.out.printf("%-58s %s%n", name, cond ? "PASS" : "FAIL");
        if (cond) {
            passed++;
        } else {
            failed++;
        }
    }
}
