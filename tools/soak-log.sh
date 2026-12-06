#!/usr/bin/env bash
# Soak test logger for the bench setup (tools/otbr-bench.sh must be running).
# Every INTERVAL seconds appends one CSV line:
#   time, usb_present, thread_state, rcp_responds, agent_restarts, rcp_error_lines
# Usage: tools/soak-log.sh LOGFILE [INTERVAL] [DEVICE]
#   DEVICE defaults to the first /dev/serial/by-id/usb-Espressif_USB_JTAG* port.
set -u
LOG="$1"; INTERVAL="${2:-60}"
ENGINE="${ENGINE:-$(command -v podman || command -v docker)}"
DEV_ID="${3:-$(ls /dev/serial/by-id/usb-Espressif_USB_JTAG_serial_debug_unit_*-if00 2>/dev/null | head -1)}"
[ -n "$DEV_ID" ] || { echo "no Espressif USB-Serial-JTAG device found; pass DEVICE" >&2; exit 1; }
[ -s "$LOG" ] || echo "time,usb_present,thread_state,rcp_responds,agent_restarts,rcp_error_lines" > "$LOG"
while true; do
  usb=$([ -e "$DEV_ID" ] && echo 1 || echo 0)
  state=$("$ENGINE" exec otbr-bench ot-ctl state 2>/dev/null | head -1 | tr -d '\r')
  rcp=$("$ENGINE" exec otbr-bench ot-ctl rcp version 2>/dev/null | grep -q openthread-esp32 && echo 1 || echo 0)
  restarts=$("$ENGINE" inspect otbr-bench --format '{{.RestartCount}}' 2>/dev/null || echo NA)
  errs=$("$ENGINE" logs otbr-bench 2>&1 | grep -ciE 'rcp.*(fail|timeout|reset)|spinel.*(fail|timeout)|\[C\]' || true)
  echo "$(date -Is),$usb,${state:-none},$rcp,$restarts,$errs" >> "$LOG"
  sleep "$INTERVAL"
done
