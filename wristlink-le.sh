#!/bin/sh
# Make BlueZ (WristLink) use Bluetooth LE only and free the classic link for
# OpenWatch in AppSupport. Without this, WristLink runs GATT over classic
# Bluetooth and OpenWatch fails with CONNECTION_ALREADY_EXISTS (0x0b).
# Needs Experimental = true under [General] in /etc/bluetooth/main.conf.
# Run on the Jolla as root. Usage: sh wristlink-le.sh [WATCH_MAC]
set -u
MAC=${1:?usage: $0 AA:BB:CC:DD:EE:FF (watch Bluetooth address)}
HCI=$(busctl tree org.bluez 2>/dev/null | grep -o '/org/bluez/hci[0-9]*/dev_'"$(echo $MAC | tr : _)" | head -1)
[ -n "$HCI" ] || { echo "watch not known to BlueZ; pair it in Settings -> Bluetooth"; exit 1; }
grep -Eq '^Experimental *= *true' /etc/bluetooth/main.conf || echo "WARNING: Experimental = true missing in main.conf (PreferredBearer won't exist)"
busctl set-property org.bluez "$HCI" org.bluez.Device1 PreferredBearer s le
busctl call org.bluez "$HCI" org.bluez.Bearer.BREDR1 Disconnect 2>/dev/null
busctl call org.bluez "$HCI" org.bluez.Bearer.LE1 Connect || echo "LE connect failed; is the watch app open and nearby?"
sleep 2
for b in LE1 BREDR1; do echo "$b connected: $(busctl get-property org.bluez "$HCI" org.bluez.Bearer.$b Connected)"; done
U=$(id -u defaultuser)
su defaultuser -c "XDG_RUNTIME_DIR=/run/user/$U DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$U/dbus/user_bus_socket systemctl --user restart harbour-wristlink"
echo "Now open OpenWatch in AppSupport; it should connect over classic Bluetooth."
