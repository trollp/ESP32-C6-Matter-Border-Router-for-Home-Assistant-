# ESP32-C6 Thread radio for Home Assistant (IKEA Matter devices)

Home Assistant controls IKEA Matter-over-Thread devices (first one: a KAJPLATS bulb)
through a **Seeed Studio XIAO ESP32C6** used as the Thread radio.

**Status (2026-12-06):** working. One bulb paired and controlled from Home Assistant.
Reliability is being measured; see [docs/REPORT.md](docs/REPORT.md).

## How it fits together

```
 IKEA Matter bulb  ~~Thread (802.15.4, ch 16)~~  XIAO ESP32C6 (OpenThread RCP firmware, this repo)
                                                      │ USB 303a:1001 (spinel)
 NUC (Ubuntu) ── libvirt USB passthrough ──► Home Assistant OS VM "linux2024"
                                                      ├─ OpenThread Border Router add-on 3.5.0
                                                      ├─ Matter Server add-on 9.3.0
                                                      └─ Matter / Thread / OTBR integrations
 Zigbee is separate and unchanged: SkyConnect (10c4:ea60) → ZHA, channel 25.
```

The XIAO only runs the radio (RCP). All Thread and Matter logic runs in Home Assistant's
official add-ons, so the XIAO could later be replaced by a Home Assistant Connect ZBT-2
without touching anything else (only the add-on's device setting changes).

## Repository

| Path | What |
|---|---|
| `firmware/ot-rcp-xiao-c6/` | RCP firmware, based on ESP-IDF `examples/openthread/ot_rcp` |
| `scripts/build-firmware.sh` | Builds it in the pinned `espressif/idf:v6.1.1` container |
| `tools/spinel_probe.py` | Asks the radio for its spinel/firmware version (bench diagnostics) |
| `tools/otbr-bench.sh`, `tools/soak-log.sh` | Bench test with the same OTBR release as the add-on |
| `tools/reliability-report.py` | Availability report for all Matter entities, from HA history |
| `tools/rx-check.sh` | Kept for the record; energy scans are averaged on this chip, see REPORT |
| `docs/REPORT.md` | What was done, every change, rollback, verification, open issues |
| `docs/server-usb-passthrough-prompt.md` | The instructions used for the VM passthrough |

Firmware differences from the upstream example: spinel over the native USB-Serial-JTAG
port (the XIAO's only USB port), the XIAO's RF switch powered and set to the on-board
antenna (GPIO3 low, GPIO14 low; Kconfig `XIAO_ANTENNA`), and no console or log output on
USB, so only spinel reaches the border router.

## Rebuild from scratch

### 1. Build the firmware (any Linux machine with podman or docker)

```sh
scripts/build-firmware.sh
# -> firmware/ot-rcp-xiao-c6/build/ot-rcp-xiao-c6-merged.bin   (flash at 0x0)
```

### 2. Flash the XIAO (on a workstation, not the NUC)

```sh
python3 -m venv /tmp/esptool && /tmp/esptool/bin/pip install esptool
P=/dev/serial/by-id/usb-Espressif_USB_JTAG_serial_debug_unit_*-if00
/tmp/esptool/bin/esptool -p $P read-flash 0 ALL xiao-backup.bin      # keep the old firmware
/tmp/esptool/bin/esptool -p $P erase-flash
/tmp/esptool/bin/esptool -p $P -b 921600 write-flash 0x0 firmware/ot-rcp-xiao-c6/build/ot-rcp-xiao-c6-merged.bin
python3 tools/spinel_probe.py $P     # must print NCP_VERSION openthread-esp32/...
```

If the probe shows `waiting for download` or no answer, the chip stayed in ROM download
mode: unplug it for 3 seconds and plug it back in, then probe again. Never open the port
with DTR/RTS forced low; on this chip that sequence resets it into download mode.

Optional bench test: `tools/otbr-bench.sh $P` must end with `state: leader`.

### 3. Give the XIAO to the Home Assistant VM (on the NUC)

Plug it into the NUC, then attach it live and persistently. The file is
`~/ha-vm-backups/xiao-thread-rcp-hostdev.xml` on the NUC:

```xml
<hostdev mode='subsystem' type='usb' managed='yes'>
  <source startupPolicy='optional'>
    <vendor id='0x303a'/>
    <product id='0x1001'/>
  </source>
</hostdev>
```

```sh
virsh -c qemu:///system dumpxml --inactive linux2024 > ~/ha-vm-backups/linux2024-inactive-$(date +%Y%m%d-%H%M).xml
virsh -c qemu:///system attach-device linux2024 ~/ha-vm-backups/xiao-thread-rcp-hostdev.xml --live --config
```

`startupPolicy='optional'` keeps the VM starting even if the XIAO is missing. Only one
`303a:1001` device may be plugged into the NUC (any ESP32 with native USB has that ID).

### 4. Home Assistant

1. **Settings → System → Network**: IPv6 on `enp1s0` must be **Automatic**
   (`ha network update enp1s0 --ipv6-method auto`). With IPv6 disabled, phone
   commissioning fails at "Checking connectivity to Thread network".
2. Install the **OpenThread Border Router** add-on. Options:
   `device: /dev/serial/by-id/usb-Espressif_USB_JTAG_serial_debug_unit_10:BD:A3:A1:01:A0-if00`,
   `baudrate: 460800`, **`flow_control: false`**. Start it, enable start on boot.
   The Thread and OTBR integrations are discovered automatically.
3. Install the **Matter Server** add-on, start it, enable start on boot, then accept the
   **Matter** integration under Settings → Devices & services.
4. Settings → Devices & services → Thread: the OTBR network must be **preferred**.

### 5. Pair a device (Android, Home Assistant Companion app)

1. Phone on home Wi-Fi, **Tailscale/VPN off** for the duration of pairing. Use the local
   HA URL (`http://192.168.1.50:8123`) as the app's internal URL so the app still works.
2. Companion app: Settings → Companion app → Troubleshooting → **Sync Thread credentials**.
3. Put the device in pairing mode (new, or factory-reset), phone close to it.
4. HA: Settings → Devices & services → Add device → **Add Matter device** → "No, it's new"
   → scan the QR code with the scanner HA opens. A Google-styled setup screen is normal.
5. Turn Tailscale back on.

## Updating the firmware

Home Assistant does not update this radio. To update: build, stop the OTBR add-on,
detach the XIAO from the VM (`virsh ... detach-device ... --live --config`), flash it on a
workstation as in step 2, plug it back into the NUC, re-attach, start the add-on. The
Thread network itself lives in the add-on, not in the radio, so paired devices stay paired.

## Rollback

See [docs/REPORT.md](docs/REPORT.md#rollback).
