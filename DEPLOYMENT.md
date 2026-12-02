# Deployment guide

How to put the relay on a public host and connect a real handset.

## 1. The relay on a cloud host

The relay is the only component that needs a public address. A 1 vCPU / 1 GB
instance is enough.

```bash
git clone <your-repo-url>
cd <repo>/relay
python3 relay.py --host 0.0.0.0 --port 8443
```

### TLS

Terminate TLS in front of the relay. The simplest option is Caddy, which
gets a certificate automatically:

```caddy
relay.example.com {
    reverse_proxy 127.0.0.1:8443
}
```

Or run the relay's own TLS wrapper:

```bash
# config.json
#   "cert_file": "/etc/letsencrypt/live/relay.example.com/fullchain.pem",
#   "key_file":  "/etc/letsencrypt/live/relay.example.com/privkey.pem"
python3 relay.py --host 0.0.0.0 --port 443 --tls
```

### Firewall

Only 443 (or 8443) needs to be open. The relay never needs an outbound
rule, because it never initiates a connection.

### Device allow-list

The relay accepts any device id when `allowed_devices` is empty. That is
convenient for a first run and unsafe for a deployed relay, because an
arbitrary device could register itself and start receiving commands.

After the phone registers once, take its id from the console and pin it:

```json
"allowed_devices": ["<device-id-from-console>"]
```

Restart the relay. Any other device id is now refused with HTTP 403.

### Change the operator token

Replace the placeholder `demo-operator-token-change-me` in `relay/config.json`
before deploying. The same value goes into the phone's setup screen and into
the operator console's config.

## 2. The operator console

Runs on your own machine:

```bash
cd relay
# config.json: set "relay_url" to the relay's public URL
python3 console.py
```

Open <http://127.0.0.1:8080>. It binds to loopback only.

## 3. The phone

```bash
cd android
./setup_and_build.sh
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

On the handset:

1. Open "Device Agent".
2. Enter the relay URL and the operator token.
3. Tap **Grant permissions** and accept everything.
4. Tap **Activate device administrator** and confirm.
5. Tap **Start agent service**.

The device appears in the console's device list within one poll interval.

### Where the two values come from

**The operator token** is the `operator_token` field in `relay/config.json`.
The same value goes on the phone and in the console's config. Change it
before any deployment - the shipped value is a placeholder.

**The relay URL** depends on where the relay is running:

| Where the relay is | URL to enter on the phone |
|---|---|
| On the same machine as the console | `http://127.0.0.1:8443` |
| On the same LAN as the phone | `http://<the machine's LAN IP>:8443` |
| On a public cloud host | `https://relay.example.com` |

Get the LAN IP with:

```bash
hostname -I | awk '{print $1}'
```

### Testing over a LAN without TLS

For a quick test against a relay on the same Wi-Fi, the relay has to listen
on more than loopback, and the payload has to be allowed to speak cleartext
to it:

```bash
# Terminal 1 - the relay, reachable from the phone
cd relay
python3 relay.py --host 0.0.0.0 --port 8443

# Terminal 2 - the console, still loopback-only
RAT_RELAY_URL=http://<LAN IP>:8443 python3 console.py
```

The payload's `network_security_config.xml` permits cleartext HTTP only for
private and loopback ranges - `127.0.0.1`, `10.0.0.0/8`, `172.16.0.0/12`,
`192.168.0.0/16` and `100.64.0.0/10` - plus the emulator's `10.0.2.2`
alias. A public hostname still has to use TLS, so a deployment that points
at a public address over HTTP fails loudly instead of leaking traffic.

Note that the relay's own `config.json` keeps `relay_host` as `127.0.0.1`.
The `--host` flag overrides it for that run, so the committed configuration
stays safe by default.

## 4. Verifying the deployment

```bash
cd relay
python3 test_relay.py
```

With `RELAY_URL` and `CONSOLE_URL` set, the same suite runs against a
deployed relay:

```bash
RELAY_URL=https://relay.example.com CONSOLE_URL=http://127.0.0.1:8080 \
  python3 test_relay.py
```

## 5. Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Device not in the console list | The phone cannot reach the relay | Check the URL, the certificate and the firewall |
| Device registers then disappears | The allow-list rejects it | Add the device id to `allowed_devices` |
| Commands queue but never run | The service was stopped | Open the app and tap **Start agent service** |
| Service stops after a few hours | Battery optimisation | Exempt the app in Settings > Battery > Unrestricted |
| Commands work, then stop after reboot | Boot receiver not firing | Confirm the app was not force-stopped; force-stop prevents BOOT_COMPLETED |
| `403 forbidden` in the console log | Wrong operator token | The token in `relay/config.json` and the console's config must match |
