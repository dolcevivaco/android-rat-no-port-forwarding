#!/usr/bin/env python3
"""
Regression tests for the relay and console (report Chapter 5, Table 5.5).

These cover the functional behaviour that the report's objectives depend on:

  O1  the relay accepts a registered device and refuses an unknown one
  O2  a command round-trips end to end and the result comes back
  O3  a result that nobody was watching is NOT destroyed
  O4  offline devices are marked offline and long-dead rows are pruned
  O5  the relay's operator endpoints require the operator token

Run with the relay and console already running:

    python3 relay.py        # terminal 1
    python3 console.py      # terminal 2
    python3 test_relay.py   # terminal 3
"""
import json
import os
import sqlite3
import sys
import time
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
RELAY = os.environ.get("RELAY_URL", "http://127.0.0.1:8443")
CONSOLE = os.environ.get("CONSOLE_URL", "http://127.0.0.1:8080")
TOKEN = "demo-operator-token-change-me"
# The database the relay under test is actually using. The override matters
# when a second relay is running against its own database.
DB = os.environ.get("RAT_RELAY_DB") or os.path.join(HERE, "relay_state.db")

failures = []


def check(name, cond, detail=""):
    print("%-60s %s%s" % (name, "PASS" if cond else "FAIL",
                          ("  -- " + detail) if detail else ""))
    if not cond:
        failures.append(name)


def relay_post(path, obj, token=TOKEN):
    req = urllib.request.Request(RELAY + path, data=json.dumps(obj).encode(),
                                 headers={"Content-Type": "application/json"})
    if token is not None:
        req.add_header("X-Operator-Token", token)
    with urllib.request.urlopen(req, timeout=8) as r:
        return json.loads(r.read().decode())


def relay_get(path, token=TOKEN):
    req = urllib.request.Request(RELAY + path)
    if token is not None:
        req.add_header("X-Operator-Token", token)
        req.add_header("X-Since", "0")
    with urllib.request.urlopen(req, timeout=8) as r:
        return json.loads(r.read().decode())


def console_get(path):
    with urllib.request.urlopen(CONSOLE + path, timeout=8) as r:
        return json.loads(r.read().decode())


def console_post(path, obj):
    req = urllib.request.Request(CONSOLE + path, data=json.dumps(obj).encode(),
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=8) as r:
        return json.loads(r.read().decode())


def db_rows(sql, args=()):
    conn = sqlite3.connect(DB)
    conn.row_factory = sqlite3.Row
    try:
        return [dict(r) for r in conn.execute(sql, args).fetchall()]
    finally:
        conn.close()


def db_exec(sql, args=()):
    conn = sqlite3.connect(DB)
    try:
        conn.execute(sql, args)
        conn.commit()
    finally:
        conn.close()


print("=== O5: the operator endpoints require the token ===")
try:
    relay_get("/op/devices", token="wrong-token")
    check("relay rejects a bad operator token", False, "request succeeded")
except urllib.error.HTTPError as e:
    check("relay rejects a bad operator token", e.code == 403, "HTTP %d" % e.code)

try:
    relay_post("/op/command", {"device_id": "x", "cmd_type": "shell",
                                "cmd_arg": "id"}, token="wrong-token")
    check("relay rejects a command with a bad token", False, "request succeeded")
except urllib.error.HTTPError as e:
    check("relay rejects a command with a bad token", e.code == 403,
          "HTTP %d" % e.code)

print("\n=== O1: a device can register and appears in the device list ===")
device_id = "test-device-%d" % int(time.time())
r = relay_post("/register", {"device_id": device_id, "model": "Test-Phone",
                              "sdk": 33, "battery": 77}, token=None)
check("device registers", r.get("ok") is True, json.dumps(r)[:120])
check("relay returns a poll interval", r.get("poll_interval", 0) > 0,
      "poll_interval=%r" % r.get("poll_interval"))

devs = relay_get("/op/devices").get("devices", [])
mine = [d for d in devs if d["device_id"] == device_id]
check("device appears in the device list", bool(mine))

print("\n=== O2: a command round-trips and the result comes back ===")
marker = "ROUND_TRIP_%d" % int(time.time())
r = relay_post("/op/command", {"device_id": device_id, "cmd_type": "shell",
                                "cmd_arg": "echo " + marker})
cmd_id = r.get("cmd_id")
check("command is queued", r.get("ok") is True and cmd_id is not None,
      "cmd_id=%r" % cmd_id)

# No device is actually polling this id, so nothing will collect the
# command. That is correct queue behaviour: commands wait for the device.
queued = db_rows("SELECT * FROM commands WHERE cmd_id=?", (cmd_id,))
check("command is queued in the relay's store", bool(queued))
check("command has not been collected yet",
      bool(queued) and queued[0]["collected"] is None,
      "collected=%r" % (queued[0]["collected"] if queued else None))

# Now simulate the device polling it, exactly as the payload would.
r = relay_post("/poll", {"device_id": device_id, "battery": 75}, token=None)
cmds = r.get("commands", [])
check("the poll returns the queued command", bool(cmds),
      "%d command(s) returned" % len(cmds))
if cmds:
    check("the returned command matches", cmds[0].get("cmd_id") == cmd_id,
          "got %r want %r" % (cmds[0].get("cmd_id"), cmd_id))
    # The payload posts the result back over the same channel.
    relay_post("/result", {"cmd_id": cmd_id, "device_id": device_id,
                           "status": "ok",
                           "payload": json.dumps({"stdout": marker})}, token=None)
    print("    (result posted as the device would)")

print("\n=== O3: a result nobody watched is NOT destroyed ===")
time.sleep(0.5)
got = relay_get("/op/results").get("results", [])
match = [x for x in got if x["cmd_id"] == cmd_id]
check("relay still serves the unread result", bool(match))
if match:
    check("result payload contains the marker", marker in match[0]["payload"],
          match[0]["payload"][:120])
    row = db_rows("SELECT delivered FROM results WHERE cmd_id=?", (cmd_id,))
    check("result is still undelivered after being polled",
          bool(row) and row[0]["delivered"] is None,
          "delivered=%r" % (row[0]["delivered"] if row else None))

print("\n=== O3b: the console serves it, and the ack retires it ===")
served = console_get("/api/results").get("results", [])
cmatch = [x for x in served if x["cmd_id"] == cmd_id]
check("console serves the result to the browser", bool(cmatch))
if cmatch:
    rid = cmatch[0]["result_id"]
    ack = console_post("/api/ack", {"result_ids": [rid]})
    check("console accepts the ack", ack.get("ok") is True, json.dumps(ack))
    time.sleep(0.3)
    row = db_rows("SELECT delivered FROM results WHERE result_id=?", (rid,))
    check("relay marks the result delivered after the ack",
          bool(row) and row[0]["delivered"] is not None,
          "delivered=%r" % (row[0]["delivered"] if row else None))
    again = [x for x in relay_get("/op/results").get("results", [])
             if x["result_id"] == rid]
    check("the acked result is no longer served", not again)

print("\n=== O4: offline devices are marked offline, dead rows are pruned ===")
now = time.time()
offline_id = "offline-device-%d" % int(now)
stale_id = "stale-device-%d" % int(now)
db_exec("INSERT OR REPLACE INTO devices VALUES (?,?,?,?,?,?)",
        (offline_id, "Zombie-1", 30, now - 300, now - 300, 12))
db_exec("INSERT OR REPLACE INTO devices VALUES (?,?,?,?,?,?)",
        (stale_id, "Zombie-2", 30, now - 7200, now - 7200, 3))

devs = relay_get("/op/devices").get("devices", [])
off = [d for d in devs if d["device_id"] == offline_id]
check("the offline device is still listed", bool(off))
if off:
    check("the offline device is flagged offline", off[0]["online"] is False,
          "online=%r" % off[0]["online"])

check("the long-dead device is pruned",
      not [d for d in devs if d["device_id"] == stale_id])
stale_rows = db_rows("SELECT COUNT(*) c FROM devices WHERE last_seen < ?",
                      (now - 3600,))[0]["c"]
check("no device rows older than 1h remain", stale_rows == 0,
      "%d stale row(s)" % stale_rows)

cd = console_get("/api/devices").get("devices", [])
n_online = len([d for d in cd if d.get("online")])
# The offline fixture must not be counted. The absolute count depends on
# whether other devices are attached, so assert the invariant rather than a
# fixed number: the console's count must equal the relay's count, and the
# offline device must be excluded from both.
relay_online = len([d for d in devs if d.get("online")])
check("the console and relay agree on the online count",
      n_online == relay_online,
      "console=%d relay=%d" % (n_online, relay_online))
check("the console does not count the offline device as online",
      not [d for d in cd if d["device_id"] == offline_id and d.get("online")])

print("\n=== cleanup ===")
db_exec("DELETE FROM devices WHERE device_id=?", (offline_id,))
db_exec("DELETE FROM commands WHERE cmd_id=?", (cmd_id,))
db_exec("DELETE FROM results WHERE cmd_id=?", (cmd_id,))
db_exec("DELETE FROM devices WHERE device_id=?", (device_id,))
print("removed test fixtures")

print("\n" + "=" * 74)
if failures:
    print("FAILED: %d check(s): %s" % (len(failures), ", ".join(failures)))
    sys.exit(1)
print("ALL CHECKS PASSED")
