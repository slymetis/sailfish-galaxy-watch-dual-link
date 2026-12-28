#!/bin/sh
# Pair the watch with Android AppSupport (so OpenWatch can use classic
# Bluetooth), working around two bugs in appsupport-bridge-bt 0.9.8.
# Run on the Jolla as root. Needs, in the same folder or /root:
#   appsupport-bridge-bt.patched  (made with patch-bridge.py on a PC)
#   btbond.apk                    (helper: Android createBond + auto PIN)
# Before running: unpair the watch in Sailfish Settings -> Bluetooth, put the
# watch in pairing mode (Settings -> Connections -> Bluetooth on the watch, or
# its "pair new phone" screen) and keep both screens on. Confirm on the watch
# (and on the phone if Android shows a dialog) when asked.
# Usage: sh pair-android.sh [WATCH_MAC]
set -u
MAC=${1:?usage: $0 AA:BB:CC:DD:EE:FF (watch Bluetooth address)}
DIR=$(cd "$(dirname "$0")" && pwd)
PATCHED=$DIR/appsupport-bridge-bt.patched; [ -f "$PATCHED" ] || PATCHED=/root/appsupport-bridge-bt.patched
APK=$DIR/btbond.apk
BIN=/usr/sbin/appsupport-bridge-bt
ORIG_MD5=253d82af5e5a2b8734813128f90b9336
PATCHED_MD5=ffa4936cf392b883bfc6230dfe5612df
BR="gdbus call --system -d com.jolla.appsupport.bridge_bt -o /com/jolla/appsupport/bridge_bt -m com.jolla.appsupport.bridge_bt"
SD=/home/defaultuser/android_storage   # = /sdcard inside AppSupport

[ "$(md5sum $BIN | cut -d' ' -f1)" = "$ORIG_MD5" ] || { echo "bridge is not 0.9.8-1.6.1 (or already patched); stop"; exit 1; }
[ "$(md5sum "$PATCHED" | cut -d' ' -f1)" = "$PATCHED_MD5" ] || { echo "patched binary missing or wrong; run patch-bridge.py"; exit 1; }

restore() {
  echo "restoring original bridge"
  systemctl stop appsupport-bridge-bt
  grep -q " $BIN " /proc/mounts && umount $BIN
  systemctl start appsupport-bridge-bt
  sleep 2; systemctl start appsupport-bridge-bt-aidl
  $BR.changePairTargetToAppSupport false >/dev/null 2>&1
  appsupport-attach /system/bin/sh -c "pm uninstall local.btbond" >/dev/null 2>&1
  md5sum $BIN
}
trap restore EXIT INT TERM

echo "1/4 bind-mounting the patched bridge (temporary, gone on reboot)"
systemctl stop appsupport-bridge-bt
mount --bind "$PATCHED" $BIN
systemctl start appsupport-bridge-bt; sleep 2; systemctl start appsupport-bridge-bt-aidl
sleep 3

echo "2/4 installing the helper app"
# AppSupport's /sdcard caches by filename: always use a fresh name
N=btbond-$(date +%s).apk; cp "$APK" $SD/$N
appsupport-attach /system/bin/sh -c "pm install -r /sdcard/$N && pm grant local.btbond android.permission.BLUETOOTH_CONNECT && pm grant local.btbond android.permission.BLUETOOTH_SCAN"
rm -f $SD/$N

echo "3/4 asking the bridge to route this device to Android"
$BR.changePairTargetToAppSupport true
$BR.createBond "$MAC" || echo "(bridge createBond reported an error: expected, its AIDL call is broken; the routing entry is what matters)"

echo "4/4 bonding from Android (3 attempts, 40 s each)"
appsupport-attach /system/bin/sh -c "
for i in 1 2 3; do
  echo \"attempt \$i\"; logcat -c
  am start -n local.btbond/.MainActivity --es addr $MAC >/dev/null
  sleep 1
  am start -n com.android.settings/.SubSettings --es :settings:show_fragment com.android.settings.bluetooth.BluetoothPairingDetail >/dev/null
  n=0
  while [ \$n -lt 40 ]; do n=\$((n+1))
    if logcat -d | grep -q 'BOND_BONDING => BOND_BONDED'; then echo BONDED; exit 0; fi
    if logcat -d | grep -q 'BOND_BONDING => BOND_NONE'; then echo \"attempt \$i failed\"; break; fi
    sleep 1
  done
done
echo 'no bond'; exit 1"
RC=$?
[ $RC -eq 0 ] && echo "Android is bonded. Next: pair the watch in Sailfish Settings -> Bluetooth, then run sync-key-to-android.sh"
exit $RC
