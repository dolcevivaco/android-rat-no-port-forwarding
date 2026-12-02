# Android RAT without Port Forwarding

An academic study of a NAT-independent remote administration channel for
Android, implemented as a complete four-component system:

```
   ┌──────────────┐                            ┌─────────────────┐
   │  Android     │  outbound HTTPS            │   Cloud relay   │
   │  payload     │ ─────────────────────────► │  (public :443)  │
   │  (APK)       │                            │                 │
   └──────────────┘                            └─────────────────┘
          ▲                                           ▲
          │                                           │ outbound HTTPS
          │            commands queue here             │
          │                                           │
   ┌──────┴───────┐                            ┌──────┴──────────┐
   │  Operator    │ ─────────────────────────► │  Local agent    │
   │  console     │                            │  (127.0.0.1)    │
   │  (browser)   │                            └─────────────────┘
   └──────────────┘
```

Neither the operator machine nor the device accepts an inbound connection.
Both call out to the relay, which is the only public endpoint in the system.
That is what removes the port-forwarding requirement.

## Repository layout

| Path | What it is |
|---|---|
| `android/` | The Android payload - a normal APK, Java, no root required |
| `relay/relay.py` | The cloud relay - the sole public endpoint, SQLite-backed |
| `relay/console.py` | The operator-side local agent + web console |
| `relay/test_relay.py` | Functional regression tests for the relay and console |

## Quick start

### 1. Run the relay (on a machine the phone can reach)

```bash
cd relay
python3 relay.py --host 0.0.0.0 --port 8443
```

For a real deployment, terminate TLS in front of it, or use the built-in
wrapper:

```bash
# config.json:
#   "cert_file": "/etc/ssl/relay.crt",
#   "key_file":  "/etc/ssl/relay.key"
python3 relay.py --host 0.0.0.0 --port 443 --tls
```

### 2. Run the operator console (on your own machine)

```bash
cd relay
# config.json: set "relay_url" to the relay's public URL
python3 console.py
```

Open <http://127.0.0.1:8080>. The console binds to loopback only - no port on
your machine is reachable from any network.

### 3. Build and install the payload

```bash
cd android
./setup_and_build.sh          # installs a local toolchain, then builds
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

On the phone, open "Device Agent", enter the relay URL and operator token,
grant the permissions, activate the device administrator, and start the
service. The device then appears in the console's device list.

### 4. Run the tests

```bash
cd relay
python3 relay.py      # terminal 1
python3 console.py    # terminal 2
python3 test_relay.py # terminal 3
```

## Command set

| Command | Argument | Returns |
|---|---|---|
| `device_info` | - | Model, SDK, build, battery, root status |
| `get_sms` | limit | Messages with number, time, body |
| `get_calls` | limit | Calls with number, type, duration |
| `get_contacts` | - | Contact provider export |
| `list_files` | path | Directory listing with sizes |
| `download_file` | path | File contents, base64 encoded |
| `capture_photo` | camera id | JPEG image from the chosen camera |
| `record_audio` | seconds | AMR audio clip |
| `get_location` | - | Last known latitude and longitude |
| `shell` | command | Standard output of the command |
| `set_poll` | seconds | Acknowledgement of the new interval |

## Persistence

Three overlapping mechanisms, none of which requires root:

- **Device administrator** - uninstallation needs an explicit extra step in
  Settings.
- **Foreground service** - exempt from Android's background-execution
  limits, so the worker survives being backgrounded.
- **Boot receiver** - re-launches the service after a reboot.

## Security posture

- The relay's `/op/*` endpoints require the operator token.
- The relay carries a device allow-list (`allowed_devices` in `config.json`),
  so an arbitrary device cannot register itself and start receiving commands.
- The console binds to `127.0.0.1` only.
- The payload never listens; it only makes outbound requests.
- A result is destroyed on the relay only after the operator has rendered it.

## Scope and intended use

This is an academic security study, developed and evaluated on devices owned
by the author, with the defensive analysis written up alongside the
implementation. It is not intended for use against any device you do not own
or have explicit written authorisation to test.

The build is signed with the Android debug key and the configuration ships
with placeholder credentials. Change both before any real deployment.

## Licence

See `LICENSE`.
