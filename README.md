# ESP32-C6 Thread radio for Home Assistant (Matter over Thread)

Use a **Seeed Studio XIAO ESP32C6** (about €5) as the Thread radio for Home Assistant, so
you can add and control **Matter-over-Thread** devices such as IKEA's Matter bulbs, remotes
and sensors.

The XIAO runs OpenThread **RCP** (radio co-processor) firmware from this repo. All Thread
and Matter logic runs in Home Assistant's official **OpenThread Border Router** and
**Matter Server** add-ons, exactly as with Nabu Casa's own radios. So you can later swap the
XIAO for a Home Assistant Connect ZBT-1/ZBT-2 and only change one add-on setting.

Tested with: ESP-IDF v6.1.1, OpenThread Border Router add-on 3.5.0 (OTBR v2026.11.0),
Matter Server add-on 9.3.0, Home Assistant 2026.3, and an IKEA KAJPLATS bulb paired from
Android. Home Assistant OS ran as a VM with the radio passed through over USB.

```
 Matter-over-Thread device  ~~ Thread (IEEE 802.15.4) ~~  XIAO ESP32C6 (this firmware)
                                                               │ USB, spinel protocol
                                         Home Assistant OS (bare metal or VM with USB passthrough)
                                           ├─ OpenThread Border Router add-on
                                           ├─ Matter Server add-on
                                           └─ Thread / OTBR / Matter integrations
```

An existing Zigbee setup on another radio is not affected. Pick a Thread channel away from
your Zigbee channel and your 2.4 GHz Wi-Fi channel (see [Channels](#channels)).

## What's in the repo

| Path | What |
|---|---|
| `firmware/ot-rcp-xiao-c6/` | RCP firmware, based on ESP-IDF `examples/openthread/ot_rcp` |
| `scripts/build-firmware.sh` | Builds it in the pinned `espressif/idf:v6.1.1` container (podman or docker) |
| `tools/spinel_probe.py` | Asks the radio for its spinel and firmware version |
| `tools/otbr-bench.sh` | Bench test: runs the same OTBR release as the add-on in a container and forms a test network |
| `tools/soak-log.sh` | Logs the bench network's health once a minute |
| `tools/reliability-report.py` | Availability of every Matter entity over N days, from Home Assistant's history |
| `tools/rx-check.sh` | Energy-scan experiment, kept for reference (see [Notes](#notes-and-pitfalls)) |
| `docs/vm-usb-passthrough.md` | Passing the radio through to a Home Assistant VM (libvirt/KVM, Proxmox) |

### Firmware changes from the upstream example

- Spinel runs over the chip's **native USB-Serial-JTAG** port, the XIAO's only USB port.
  It shows up as `303a:1001`, `/dev/ttyACM*`. No USB-to-UART chip is involved.
- The XIAO's **RF switch is powered and set to the on-board antenna** (GPIO3 low, GPIO14 low,
  as in Seeed's board definition). Without this the radio barely reaches anything. If you
  have fitted an external U.FL antenna, choose it in `menuconfig` → *XIAO ESP32C6 RCP* →
  *Antenna*, or build with `CONFIG_XIAO_ANTENNA_EXTERNAL=y`.
- **No console, bootloader or log output** on USB, so the border router only ever
  receives spinel frames.

Other ESP32-C6 or ESP32-H2 boards with native USB should work if you remove the
XIAO-specific antenna code (`CONFIG_XIAO_ANTENNA_UNTOUCHED=y`). Only the XIAO ESP32C6 has
been tested.

## 1. Build the firmware

Any Linux machine with podman or docker:

```sh
scripts/build-firmware.sh
# -> firmware/ot-rcp-xiao-c6/build/ot-rcp-xiao-c6-merged.bin   (flash at 0x0)
```

The build runs in Espressif's official image, so it doesn't depend on a local ESP-IDF
install. To build a variant, pass an extra sdkconfig fragment:
`EXTRA_DEFAULTS=diagnostics/antenna-external.defaults BUILD_DIR=build-ext scripts/build-firmware.sh`.

## 2. Flash the XIAO

Use a **data** USB-C cable: many cables only charge. Then:

```sh
python3 -m venv ~/esptool-venv && ~/esptool-venv/bin/pip install esptool pyserial
P=$(ls /dev/serial/by-id/usb-Espressif_USB_JTAG_serial_debug_unit_*-if00)
E=~/esptool-venv/bin/esptool

$E -p $P read-flash 0 ALL xiao-original-backup.bin   # optional: keep the old firmware
$E -p $P erase-flash
$E -p $P -b 921600 write-flash 0x0 firmware/ot-rcp-xiao-c6/build/ot-rcp-xiao-c6-merged.bin

~/esptool-venv/bin/python tools/spinel_probe.py $P
# expected:  NCP_VERSION ... openthread-esp32/<commit>; esp32c6; <build date>
```

If the probe prints `waiting for download` or gets no answer, the chip stayed in ROM
download mode. Unplug it for 3 seconds and plug it back in. If the board doesn't show up
at all, try a different cable, or hold **B** (BOOT) while plugging it in.

Optional bench test before going near Home Assistant: `tools/otbr-bench.sh $P` should end
with `state: leader`. Remove the container afterwards with `podman rm -f otbr-bench`.

## 3. Connect it to Home Assistant

- **Home Assistant OS on bare metal** (mini PC, Raspberry Pi): plug the XIAO in.
- **Home Assistant OS in a VM**: pass the USB device through to the VM. See
  [docs/vm-usb-passthrough.md](docs/vm-usb-passthrough.md) for libvirt/KVM and Proxmox,
  including a trap where a VM won't start if the device is missing.

Check that HA sees it: **Settings → System → Hardware → All hardware**. Look for
`/dev/serial/by-id/usb-Espressif_USB_JTAG_serial_debug_unit_<MAC>-if00`.

## 4. Set up Home Assistant

1. **IPv6 must be enabled.** Go to Settings → System → Network and set IPv6 on your main
   interface to **Automatic** (or Static). With IPv6 disabled, Thread devices fail to pair
   at "Checking connectivity to Thread network" with no clearer error. From the CLI:
   `ha network update <interface> --ipv6-method auto`. IPv4 is not affected, and no
   public IPv6 from your ISP is needed.
2. Install the **OpenThread Border Router** add-on and set its options:
   - `device`: the XIAO's `/dev/serial/by-id/...` path. Use the by-id path, not
     `/dev/ttyACM0`, which can change.
   - `baudrate`: `460800`
   - `flow_control`: **off**. The add-on defaults to on, and this firmware doesn't use
     hardware flow control.

   Start it and enable *Start on boot*. The log should show the radio URL and the role
   becoming `leader`. The **Thread** and **OpenThread Border Router** integrations are
   then discovered: accept them.
3. Install the **Matter Server** add-on, start it, enable *Start on boot*, then accept the
   **Matter** integration under Settings → Devices & services.
4. Settings → Devices & services → **Thread** → Configure: the OTBR network must be
   marked **preferred**.

The Thread network and its keys are stored in the OTBR add-on's data, not in the radio.
Make sure your Home Assistant backups include add-ons. Losing that data means pairing
every Thread device again.

## 5. Pair a Matter-over-Thread device (Android)

1. Put the phone on your home Wi-Fi and **turn off any VPN** (Tailscale, WireGuard, …)
   while pairing. Android's setup checks local reachability and fails behind a VPN with
   "Can't reach device". If you normally reach Home Assistant through the VPN, set the
   Companion app's internal URL to HA's LAN address for your home Wi-Fi first.
2. In the Companion app go to **Settings → Companion app → Troubleshooting → Sync Thread
   credentials**. This gives the phone HA's Thread network. The *Send credentials to Home
   Assistant* button in the Thread settings works the other way round and isn't needed.
3. Put the device in pairing mode. New devices are in pairing mode at first power-up;
   used ones need a factory reset (see the device's manual). Keep the phone close to it.
4. In HA: Settings → Devices & services → **Add device → Add Matter device → No, it's new**.
   Scan the QR code with the scanner HA opens, not with the camera app. The Google-styled
   setup screens that follow are normal: Android's Matter setup comes from Google Play
   Services, and you don't need the Google Home app.
5. Turn the VPN back on.

## Checking reliability

Home Assistant records whenever an entity becomes unavailable. This script turns that into
per-device availability:

```sh
pip install websockets
echo '<long-lived access token>' > ha-token.txt && chmod 600 ha-token.txt   # never commit it
tools/reliability-report.py ha-token.txt 7 --url ws://<your-ha-host>:8123/api/websocket
```

It is read-only and prints the add-on states, the preferred Thread network, and each
unavailable period of every Matter entity in the last 7 days.

## Updating the firmware

Home Assistant doesn't update this radio. To update it:
1. Stop the OTBR add-on.
2. Move the XIAO to a workstation and flash it as in step 2. If it's passed through to a
   VM, detach it from the VM first.
3. Plug it back in and start the add-on.

Paired devices stay paired, because the network lives in the add-on.

## Channels

Thread and Zigbee use the same 802.15.4 channels 11–26 in the 2.4 GHz band, shared with
2.4 GHz Wi-Fi:

| Wi-Fi channel | covers 802.15.4 channels |
|---|---|
| 1 | 11–14 |
| 6 | 16–19 |
| 11 | 21–24 |

Channels 15, 20, 25 and 26 sit between the common Wi-Fi channels. Keep Thread off your
Zigbee channel and away from your own access point's channel. You can change the Thread
channel later in the OTBR settings in Home Assistant.

## Notes and pitfalls

- **USB ID collisions in VMs.** Many Zigbee/Thread sticks and ESP32 dev boards use the same
  USB-to-UART chip ID (e.g. CP210x `10c4:ea60`). A VM that passes a device through by
  vendor/product ID refuses to start when two devices match. The XIAO's native USB has its
  own ID (`303a:1001`), but so does every ESP32 with native USB, so keep only one of those
  on the host.
- **Download mode after flashing.** On native USB the chip can stay in ROM download mode
  after esptool's reset. One unplug/replug fixes it. Normal use doesn't trigger it:
  opening and closing the port or restarting the border router doesn't reset the chip.
  Don't open the port with DTR/RTS forced low, because that sequence does reset it into
  download mode.
- **Energy scans look flat.** The ESP32-C6 802.15.4 driver averages energy detection over
  the scan window (`IEEE802154_ED_SAMPLE_AVG`). So `ot-ctl scan energy` stays near the
  noise floor (about −104 dBm) even next to busy Wi-Fi, and it can't be used to check the
  antenna. Judge range by whether devices stay available, or by their link quality.
- **Range.** The XIAO's PCB antenna is small. Mains-powered Thread devices (bulbs, plugs)
  act as routers and extend the mesh. If the host is in a metal case or a cupboard, a
  short USB extension cable to move the XIAO away from it helps.

## License

The firmware is derived from Espressif's ESP-IDF examples (CC0-1.0) and is released under
the same terms. See the SPDX headers in the source files.
