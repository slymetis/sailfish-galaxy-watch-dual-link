# Logs for the AppSupport Bluetooth bug report

Captured 2026-12-28 on a Jolla Phone (2026), Sailfish OS 5.2.0.22, `appsupport-bridge-bt-0.9.8-1.6.1`, with bridge debug on (`setDebugEnabled true`) and the journald rate limit lifted. Stock bridge binary.

Addresses are replaced: `AA:AA:AA:AA:AA:01` = the watch, `BB:BB:BB:BB:BB:01` = the phone's controller, `CC:…` = other nearby devices. Long HCI payloads are truncated.

| Time | Step | Where to look |
|---|---|---|
| 22:29:16 | Bridge `createBond` for an already-known device | `journal-bridge-debug.txt` lines 6–17 (bridge reports success); `logcat-bluetooth.txt` line 5: `BadParcelableException ... unread size: 112` in `IBluetooth$Stub.onTransact` |
| 22:29:25–52 | Android Settings → Pair new device open for 25 s | `logcat-bluetooth.txt`: `deviceFoundCallback` for nearby devices, Android starts a remote name request |
| 22:29:37 | Answer to that name request | `journal-bridge-debug.txt` ~line 573–582: `unexpected 3d event, falling back to BlueZ` and `unexpected remote name request complete; sending to BlueZ`. Android never gets the name, so Settings lists nothing. Same second in logcat: a second `BadParcelableException ... unread size: 32` |

`HH-MARK` lines are step markers added by the test script.
