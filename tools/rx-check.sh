#!/usr/bin/env bash
# Receive-path check: energy-scan channels 15 and 26 with the laptop's Bluetooth
# off, then while it advertises every 20 ms (BLE adv channels 38 = 2426 MHz,
# next to Thread ch 15; 39 = 2480 MHz = Thread ch 26). A working antenna path
# shows a clear rise. Requires the otbr-bench container. Restores BT power state.
set -euo pipefail
ENGINE="${ENGINE:-$(command -v podman || command -v docker)}"
c() { "$ENGINE" exec otbr-bench ot-ctl "$@" 2>&1; }
scan() { for i in 1 2 3; do c scan energy 300 | awk -F'|' '$2+0==15||$2+0==26 {printf "ch%d:%s ", $2+0, $3}'; echo; done; }
was=$(bluetoothctl show | awk '/Powered:/ {print $2}')
echo "BT off:"; scan
( printf 'power on\nadvertise.interval 20 20\nadvertise on\n'; sleep 30; printf 'advertise off\n' ) | bluetoothctl >/dev/null 2>&1 &
sleep 6
echo "BT advertising:"; scan
wait
[ "$was" = "no" ] && bluetoothctl power off >/dev/null
echo "BT restored to Powered: $(bluetoothctl show | awk '/Powered:/ {print $2}')"
