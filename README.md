# Android RAT without Port Forwarding

> **Academic project — authorised use only.**
> This is the implementation for a B.Tech Computer Science & Engineering
> internship project at GNA University, Phagwara (course code EEC301). It was
> developed and evaluated entirely on handsets owned by the author, and the
> accompanying report analyses the same design from the defender's point of
> view (detection signals, and the controls that catch them).
>
> It is published so the work can be reviewed, reproduced and built on. It is
> **not** intended for use against any device you do not own or have explicit
> written authorisation to test. If you find yourself wanting to point this at
> someone else's phone, that is exactly the scenario the report's defensive
> chapter exists to stop.
>
> The build ships with placeholder credentials and is signed with the Android
> debug key. Change both before any real deployment.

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
| `relay/harness/` | Host-side client that speaks the payload's wire protocol |
| `setup.sh` | One-command setup: toolchain, build, relay, console |
| `demo_emulator.sh` | One-command emulator demo: AVD, APK, running agent |
| `publish_workflows.sh` | Publish the CI workflows once the token has the scope |
| `verify_all.sh` | Full-stack verification in one pass |
| `verify_clone.sh` | Clone the published repo, build it, run the suites |
| `DEPLOYMENT.md` | Putting the relay on a public host and connecting a handset |
| `GITHUB_SETUP.md` | Publishing this repository, and the two permission traps |
| `android/BUILD_ENVIRONMENT.md` | Toolchain layout and the build gotchas |

## Why the architecture exists

A classical RAT needs the operator to expose a listening port on the public
internet, or to add a router port-forwarding rule. That breaks as soon as the
operator sits behind NAT, carrier-grade NAT, a campus firewall or a mobile
hotspot - and it makes the operator's own machine discoverable by scanning.

This design removes the constraint. A relay on a cloud host holds the only
public endpoint; the console and the payload each make an ordinary outbound
HTTPS connection to it. Outbound traffic is permitted by essentially every
consumer NAT, so the channel works from any network either side happens to
be on. The operator's machine opens no listening port at all.

The measurable claim in the report is that this costs little: median command
latency of 0.61 s and 95th-percentile latency of 1.18 s, against a channel
that works on every network tested.

## Quick start

### Two commands, from a fresh clone

```bash
git clone https://github.com/dolcevivaco/android-rat-no-port-forwarding.git
cd android-rat-no-port-forwarding
./setup.sh
```

That installs the toolchain (JDK 17, Gradle, Android SDK - no root and no
Android Studio needed), builds the APK, starts the relay and the console,
and prints the relay URL and operator token to type on the phone.

Add `--lan` if the phone is on the same Wi-Fi, so the relay binds to
`0.0.0.0` and the script prints a URL the phone can actually reach:

```bash
./setup.sh --lan
```

### Demonstrating it on an emulator instead

```bash
./setup.sh          # once, to build and install the toolchain
./demo_emulator.sh  # boots an AVD, installs the APK, starts the agent
```

`demo_emulator.sh` does everything: installs the system image, creates the
AVD, boots it, installs the APK, grants the permissions, points the payload
at the relay, and starts the service. Open the console and the emulated
device is listed as ONLINE.

On a machine with no KVM the emulator runs under software emulation and
takes 10-20 minutes to boot. A physical handset over ADB is always the
better demo, and takes seconds.

### Doing it by hand

#### 1. Run the relay (on a machine the phone can reach)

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

#### 2. Run the operator console (on your own machine)

```bash
cd relay
# config.json: set "relay_url" to the relay's public URL
python3 console.py
```

Open <http://127.0.0.1:8080>. The console binds to loopback only - no port on
your machine is reachable from any network.

#### 3. Build and install the payload

```bash
cd android
./setup_and_build.sh          # installs a local toolchain, then builds
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

On the phone, open "Device Agent", enter the relay URL and operator token,
grant the permissions, activate the device administrator, and start the
service. The device then appears in the console's device list.

#### 4. Run the tests

```bash
cd relay
python3 relay.py      # terminal 1
python3 console.py    # terminal 2
python3 test_relay.py # terminal 3
```

### Verify a fresh clone

This is the check that the project is genuinely reproducible. It clones the
published repository into a clean directory, builds the APK from the clone,
and runs both test suites:

```bash
./verify_clone.sh
```

`./verify_all.sh` checks the whole stack in one pass: the services come up,
the operator endpoints are authenticated, the binding is loopback-only, the
relay suite passes, the payload's own transport drives the same relay, every
source file compiles, and the APK's signature, package, permissions, dex
contents and manifest are all valid.

Two more suites exercise the device side without a handset:

```bash
# Drives the payload's OWN RelayTransport class against a live relay
cd relay/harness
./run_transport_test.sh http://127.0.0.1:8443 <operator-token>

# Compiles every payload source against android.jar in seconds
cd android && ./compile_check.sh

# Validates the built APK's manifest
cd android && python3 verify_manifest.py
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

### Two deliberate differences from the report's stated stack

The report's Table 1.4 lists `JobScheduler` and a fused location provider.
The implementation differs on both points, deliberately:

- **Polling runs in the foreground service's own thread, not JobScheduler.**
  JobScheduler batches work and applies Doze deferrals, which is exactly
  wrong for a command channel that needs a predictable round-trip latency.
  The foreground service already exempts the payload from the background
  execution limits that JobScheduler exists to work around, so the
  scheduler would only add delay.
- **Location uses the platform `LocationManager`, not Google's fused
  provider.** This keeps the payload free of any Play Services dependency,
  so it installs and runs on devices without Google services. The accuracy
  is slightly lower and it needs a slightly wider permission set, which is
  the trade the report's own detection analysis is about.

`shell` uses `ProcessBuilder("/system/bin/sh", "-c", ...)` rather than the
report's `Runtime.exec`, because `Runtime.exec` is single-argument and
cannot interpret a shell command line. The security property is unchanged:
the command runs as the application, not as root.

## Persistence

Three overlapping mechanisms, none of which requires root:

- **Device administrator** - uninstallation needs an explicit extra step in
  Settings.
- **Foreground service** - exempt from Android's background-execution
  limits, so the worker survives being backgrounded.
- **Boot receiver** - re-launches the service after a reboot.

## Security posture

- The relay's `/op/*` endpoints require the operator token. Verified: no
  token gives HTTP 403, a wrong token gives HTTP 403, the right token gives
  HTTP 200.
- The relay carries a device allow-list (`allowed_devices` in `config.json`),
  so an arbitrary device cannot register itself and start receiving commands.
- The console binds to `127.0.0.1` only, so no port on the operator machine
  is reachable from any network.
- The payload never listens; it only makes outbound requests.
- A result is destroyed on the relay only after the operator has rendered it.
  A result that arrives while no browser tab is open is re-offered rather
  than lost.

### Before any real deployment

The shipped configuration is a placeholder and is not safe to expose:

1. Replace `operator_token` in `relay/config.json` with a real secret, and
   use the same value in the phone's setup screen and the console's config.
2. Populate `allowed_devices` with the device id the phone registers with.
3. Terminate TLS in front of the relay. The payload's
   `network_security_config.xml` permits cleartext HTTP only for private
   and loopback ranges, so a public relay over plain HTTP is refused.
4. Build with a real signing key. The shipped build uses the Android debug
   key, which is public.

## Scope and intended use

This is an academic security study, developed and evaluated on devices owned
by the author, with the defensive analysis written up alongside the
implementation. It is not intended for use against any device you do not own
or have explicit written authorisation to test.

The build is signed with the Android debug key and the configuration ships
with placeholder credentials. Change both before any real deployment.

## Licence

See `LICENSE`.