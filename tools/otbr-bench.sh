#!/usr/bin/env bash
# Bench test for the RCP on a workstation: starts otbr-agent (same OTBR
# release as the Home Assistant add-on) in an isolated container, forms a
# throw-away Thread network, and prints state and an energy scan.
#   tools/otbr-bench.sh [/dev/ttyACM0] [channel]
# Leaves the container "otbr-bench" running; remove with: podman rm -f otbr-bench
set -euo pipefail
DEV="${1:-/dev/ttyACM0}"
CH="${2:-15}"
IMG="${OTBR_IMAGE:-docker.io/openthread/border-router:v2026.11.0}"
ENGINE="${ENGINE:-$(command -v podman || command -v docker)}"

"$ENGINE" rm -f otbr-bench >/dev/null 2>&1 || true
"$ENGINE" run -d --name otbr-bench --privileged --group-add keep-groups \
  --device "$DEV:/dev/ttyRCP" --device /dev/net/tun \
  --sysctl net.ipv6.conf.all.disable_ipv6=0 \
  --entrypoint /usr/sbin/otbr-agent "$IMG" \
  -s -d 6 -v --vendor-name Bench --model-name XIAO-ESP32C6 -I wpan0 \
  "spinel+hdlc+uart:///dev/ttyRCP?uart-baudrate=460800" >/dev/null
sleep 6
c() { "$ENGINE" exec otbr-bench ot-ctl "$@" 2>&1 | grep -v '^Done$'; }
echo "rcp:     $(c rcp version)"
c dataset init new >/dev/null
c dataset channel "$CH" >/dev/null
c dataset networkname XIAO-BENCH >/dev/null
c dataset commit active >/dev/null
c ifconfig up >/dev/null
c thread start >/dev/null
sleep 15
echo "state:   $(c state)   channel: $(c channel)   txpower: $(c txpower)"
echo "energy scan (max RSSI dBm per channel, 500 ms each):"
c scan energy 500 | awk -F'|' '/^\| [0-9]/ {printf "  ch%s:%s", $2+0, $3} END {print ""}'
