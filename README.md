# Galaxy Watch8 on the Jolla: OpenWatch (AppSupport) + WristLink (native) at once

Working since 28 Dec 2026 on a Jolla Phone (2026), Sailfish OS 5.2.0.22, AppSupport (Android 15),
bridge package `appsupport-bridge-bt-0.9.8-1.6.1.jolla.aarch64`.

- **OpenWatch** 0.12.1 (Android, in AppSupport) syncs health data over **classic Bluetooth** (RFCOMM)
  into Health Connect, read by OpenVitals.
- **WristLink** 0.7.2 (`harbour-wristlink`, native) sends notifications and calls over **Bluetooth LE**.

Both stacks share the phone's single Bluetooth controller through Jolla's bridge
(`appsupport-bridge-bt`). Both need their own bond with the watch, using **the same classic link key**.
The watch's pairing with the previous phone was removed first.

## Why it doesn't just work

1. **Android can't pair through the bridge.** Sailfish's "Pair with Android AppSupport" calls the
   bridge's `createBond`, whose call into Android fails (`BadParcelableException: Parcel data not
   fully consumed, unread size: 112` in `IBluetooth$Stub.onTransact`). Nothing visible happens.
2. **Pairing events go to BlueZ, even for an Android bond.** HCI events 0x16 (PIN request),
   0x17 (link key request), 0x31-0x33 (IO capability, user confirmation) and 0x3d (remote host
   features) are routed to BlueZ, even after "createBond: adding routing" and with
   `PairTargetAppSupport=true`. Android then times out, or drops to legacy PIN pairing.
3. **Android's Settings → Pair new device page stays empty** in AppSupport, and its confirmation
   dialog never appears, though logcat shows devices being found.
4. **Each side's pairing replaces the watch's key.** Pairing from Sailfish (which also gives LE keys
   through cross-transport key derivation) makes the watch forget the key Android holds.
5. **BlueZ grabs the classic link.** If BlueZ connects over classic Bluetooth, WristLink runs GATT
   over it and OpenWatch fails with `CONNECTION_ALREADY_EXISTS (0x0b)`.

## Files

| File | Runs on | What it does |
|---|---|---|
| `patch-bridge.py` | PC | Makes a patched copy of `/usr/sbin/appsupport-bridge-bt`: one branch (file offset 0x2acbc, `cbz` → `nop`) so pairing events reach Android. Checks the md5 before and after; refuses other builds. The Jolla binary itself is not included here. |
| `btbond/` | PC to build, AppSupport to run | Tiny Android app (`local.btbond`): calls `createBond()` on the watch through Android's normal API (works, unlike the bridge path), and answers a PIN request with `setPin("0000")`. `build.sh` builds it without Gradle; `btbond.apk` is a debug-signed build. |
| `pair-android.sh` | Jolla (root) | Bind-mounts the patched bridge (temporary), installs btbond, adds the bridge's routing entry, bonds from Android (3 tries), then restores the original bridge and removes btbond, even on failure. |
| `sync-key-to-android.sh` | Jolla (root) | Copies BlueZ's link key into AppSupport's `bt_config.conf` while Android Bluetooth is really off, then makes the stack reload it. Never prints keys. |
| `wristlink-le.sh` | Jolla (root) | Sets `PreferredBearer=le`, drops BlueZ's classic link, connects LE, restarts WristLink. |

## Steps (about 15 minutes)

Prerequisites: SSH as root (developer mode). `Experimental = true` under `[General]` in
`/etc/bluetooth/main.conf`, then `systemctl restart bluetooth` (WristLink needs `PreferredBearer`).
WristLink installed on phone and watch. OpenWatch installed in AppSupport and on the watch.

1. **On the PC:**
   `scp root@jolla:/usr/sbin/appsupport-bridge-bt bridge.orig`
   `python3 patch-bridge.py bridge.orig appsupport-bridge-bt.patched`
   then copy `appsupport-bridge-bt.patched`, `btbond/btbond.apk` and the three `.sh` files to `/root/` on the phone.
2. **Unpair the watch everywhere:** Sailfish Settings → Bluetooth (forget), and on the watch.
3. **Pair Android:** put the watch in pairing mode, then `sh /root/pair-android.sh AA:BB:CC:DD:EE:FF`. Confirm on the
   watch when asked. Wait for `BONDED`. The original bridge is put back automatically
   (check: `md5sum /usr/sbin/appsupport-bridge-bt` → `253d82af…`).
4. **Pair Sailfish:** Settings → Bluetooth → the watch (the `5C:…` entry, public address, not the
   random `6E…`/`79…` one) → confirm on both screens.
5. **Share the key:** `sh /root/sync-key-to-android.sh AA:BB:CC:DD:EE:FF` → `OK: Android now uses BlueZ's key`.
6. **Split the links:** `sh /root/wristlink-le.sh AA:BB:CC:DD:EE:FF` → `LE1 connected: b true`, `BREDR1 … false`.
7. **Open OpenWatch** → it should show *Connected* and sync. Send a WristLink test notification.

Done. The keys survive reboots. **After any new pairing on either side, repeat 5 and 6.**
A Sailfish OS update may reset `main.conf`; the `hh-reapply.sh` bundle (`../reapply/`) checks for that.

## Notes

- AppSupport's `/sdcard` caches files by name: copy an APK under a new name each time.
- With BLE apps installed (OpenWatch, Companion Device Manager), Android's Bluetooth process
  restarts in BLE mode within a second of `cmd bluetooth_manager disable` and writes its in-memory
  keys back to `bt_config.conf`. That's why the sync script force-stops OpenWatch/OpenVitals,
  switches `ble_scan_always_enabled` off for the duration and kills the process after editing.
- Adding a whole new device section to `bt_config.conf` did not work; Android ignored it. Only
  replacing the key of an existing bond works, so Android must be paired once for real (step 3).
- journald's rate limit hides the bridge's debug log (`setDebugEnabled true`); for debugging, a
  drop-in with `RateLimitIntervalSec=0` helps. Remove it afterwards.

