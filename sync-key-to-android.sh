#!/bin/sh
# Copy BlueZ's classic link key for the watch into Android AppSupport's
# bt_config.conf, so both stacks share one bond. Needed after EVERY re-pair
# on the Sailfish side (pairing there makes the watch replace its key).
# Run on the Jolla as root. Keys are never printed.
# Usage: sh sync-key-to-android.sh [WATCH_MAC]
set -u
MAC=${1:?usage: $0 AA:BB:CC:DD:EE:FF (watch Bluetooth address)}
mac_l=$(echo "$MAC" | tr A-F a-f)
ADP=$(ls /var/lib/bluetooth | grep -E '^([0-9A-F]{2}:){5}[0-9A-F]{2}$' | head -1)
INFO=/var/lib/bluetooth/$ADP/$MAC/info
CONF=/home/.appsupport/instance/defaultuser/data/misc/bluedroid/bt_config.conf
A="appsupport-attach /system/bin/sh -c"

KEY=$(sed -n '/^\[LinkKey\]/,/^\[/p' "$INFO" | sed -n 's/^Key=//p' | tr A-F a-f)
[ ${#KEY} -eq 32 ] || { echo "no BlueZ link key for $MAC (pair it in Sailfish Settings first)"; exit 1; }
grep -q "^\[$mac_l\]" "$CONF" || { echo "Android has no bond for $MAC (run pair-android.sh first)"; exit 1; }
cur=$(sed -n "/^\[$mac_l\]/,/^\[/p" "$CONF" | sed -n 's/^LinkKey *= *//p')
[ "$cur" = "$KEY" ] && { echo "keys already match"; exit 0; }

OLDBLE=$($A "settings get global ble_scan_always_enabled")
echo "stopping Android Bluetooth (it restarts in BLE mode for OpenWatch unless these are stopped)"
$A "settings put global ble_scan_always_enabled 0; am force-stop tech.mmarca.openwatch; am force-stop tech.mmarca.openvitals; cmd bluetooth_manager disable; cmd bluetooth_manager wait-for-state:STATE_OFF"
sleep 3
cp -p "$CONF" "$CONF.bak-keysync"
# replace only the LinkKey line inside the watch's section
awk -v sec="[$mac_l]" -v k="$KEY" '
  /^\[/ { insec = ($0 == sec) }
  insec && /^LinkKey *=/ { print "LinkKey = " k; next }
  { print }' "$CONF.bak-keysync" > "$CONF.tmp" && cat "$CONF.tmp" > "$CONF" && rm -f "$CONF.tmp"
$A "cmd bluetooth_manager enable; cmd bluetooth_manager wait-for-state:STATE_ON"
sleep 2
# the running stack may have written its old key back: kill it so it reloads the file
$A 'kill $(pidof com.android.bluetooth)'
sleep 5
if [ "$OLDBLE" = "null" ]; then $A "settings delete global ble_scan_always_enabled"; else $A "settings put global ble_scan_always_enabled $OLDBLE"; fi
now=$(sed -n "/^\[$mac_l\]/,/^\[/p" "$CONF" | sed -n 's/^LinkKey *= *//p')
if [ "$now" = "$KEY" ]; then echo "OK: Android now uses BlueZ's key"; rm -f "$CONF.bak-keysync"
else echo "FAILED: Android kept its old key; backup at $CONF.bak-keysync"; exit 1; fi
echo "Next: run wristlink-le.sh, then open OpenWatch"
