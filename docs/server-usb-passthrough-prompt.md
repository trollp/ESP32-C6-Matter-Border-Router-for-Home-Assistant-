# Task: pass the XIAO ESP32C6 Thread radio through to the Home Assistant VM

You are working on the home server (NUC `troll-NUC8i7BEK`, Ubuntu 24.04). Home Assistant OS
runs there as the libvirt VM **`linux2024`** (`virsh -c qemu:///system`). Your job is only the
host/VM side: make the VM, not the host, own a newly plugged-in USB Thread radio. Another agent
configures Home Assistant itself afterwards; do not install add-ons or change HA settings.

## The device

- Seeed Studio XIAO ESP32C6 running OpenThread RCP firmware (already flashed and bench-tested).
- USB ID **`303a:1001`** (Espressif USB JTAG/serial debug unit), serial **`10:BD:A3:A1:01:A0`**.
  On the host it appears as `/dev/serial/by-id/usb-Espressif_USB_JTAG_serial_debug_unit_10:BD:A3:A1:01:A0-if00`.
- Bench testing showed that opening/closing the port and the RCP's own spinel reset do **not**
  make it re-enumerate on USB, so a passthrough attached once should stay attached.

## Existing setup you must not break

- The VM already has one USB passthrough: the **Zigbee coordinator (Nabu Casa SkyConnect,
  `10c4:ea60`)**, matched by vendor/product only. Home Assistant's whole Zigbee network depends
  on it. Do not modify, detach or reorder that `<hostdev>`.
- `ha-vm-watchdog.service` starts the VM if it is not running; it does not need changes.
- Other services on this host (Docker containers, Seafile, Immich, nginx, Tailscale, etc.) must
  not be touched.

## Rules

- Do not restart the VM, the host, libvirtd, or any service. The change below is done live.
- Do not install or upgrade packages, and do not change the kernel.
- Ask the user before every step that changes something (marked **[ASK]**), showing the
  exact command first. Read-only checks need no confirmation.
- Do not store any secret or token in files.
- If a step fails twice the same way, stop and report; do not try variations.

## Steps

1. **Check (read-only).**
   - `lsusb` shows exactly one `303a:1001` device and `ls -l /dev/serial/by-id/` shows the
     serial above. If there are zero or several `303a:1001` devices, stop and report.
   - `virsh -c qemu:///system domstate linux2024` is `running`.
   - Record the current hostdevs:
     `virsh -c qemu:///system dumpxml linux2024 | grep -A8 '<hostdev'`
     and `virsh -c qemu:///system dumpxml --inactive linux2024 | grep -A8 '<hostdev'`.

2. **Back up the VM definition (read-only on libvirt).**
   ```
   mkdir -p ~/ha-vm-backups
   TS=$(date +%Y%m%d-%H%M)
   virsh -c qemu:///system dumpxml --inactive linux2024 > ~/ha-vm-backups/linux2024-inactive-$TS.xml
   virsh -c qemu:///system dumpxml linux2024          > ~/ha-vm-backups/linux2024-live-$TS.xml
   ```

3. **Write the device definition** to `~/ha-vm-backups/xiao-thread-rcp-hostdev.xml`:
   ```xml
   <hostdev mode='subsystem' type='usb' managed='yes'>
     <source startupPolicy='optional'>
       <vendor id='0x303a'/>
       <product id='0x1001'/>
     </source>
   </hostdev>
   ```
   `startupPolicy='optional'` is important: without it, if the XIAO is ever unplugged or dead,
   libvirt refuses to start the VM, and Home Assistant and Zigbee would go down with it.

4. **[ASK] Attach it live and persistently** (no VM restart):
   ```
   virsh -c qemu:///system attach-device linux2024 ~/ha-vm-backups/xiao-thread-rcp-hostdev.xml --live --config
   ```

5. **Verify (read-only).**
   - Both the live and the `--inactive` XML now contain **two** `<hostdev>` entries: the
     unchanged SkyConnect one and the new `0x303a/0x1001` one.
   - `virsh -c qemu:///system qemu-monitor-command linux2024 --hmp 'info usb'` lists two
     USB devices passed through.
   - On the host, `/dev/serial/by-id/usb-Espressif_*` is gone (the host gave the device to
     the VM), while `lsusb` still lists `303a:1001`.
   - The VM is still `running`, and `journalctl -u libvirtd --since -10min` shows no errors.
   - Ask the user to confirm Zigbee still works in Home Assistant (e.g. toggle one Zigbee light).

6. **Report back**, with the exact outputs of step 5, the backup file names, and the commands
   used. Also report whether ModemManager logged anything about the device
   (`journalctl -u ModemManager --since -30min`). Do not change ModemManager; just report.

## Rollback

- Detach only the XIAO, live and persistently:
  `virsh -c qemu:///system detach-device linux2024 ~/ha-vm-backups/xiao-thread-rcp-hostdev.xml --live --config`
- Or restore the full previous persistent definition (takes effect at the next VM start):
  `virsh -c qemu:///system define ~/ha-vm-backups/linux2024-inactive-<TS>.xml`

## Not in scope (report suggestions instead of doing them)

- The SkyConnect's `<hostdev>` has no `startupPolicy`, so a dead or unplugged SkyConnect would
  also stop the VM from starting. You may suggest adding `startupPolicy='optional'` there, but
  do not change it.
- A test that the passthrough survives a VM or host reboot is wanted later, but only when
  the user schedules it.
