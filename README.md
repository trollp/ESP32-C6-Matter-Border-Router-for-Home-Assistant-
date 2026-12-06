# ESP32-C6 Thread radio for Home Assistant (IKEA Matter devices)

Goal: let Home Assistant add and control IKEA Matter-over-Thread devices, using a
Seeed Studio XIAO ESP32C6 as the Thread radio.

**Status: work in progress — firmware written, not yet built or tested.**

## Design

The XIAO runs OpenThread **RCP** (radio co-processor) firmware and talks spinel
over its native USB port (`303a:1001`). It is passed into the Home Assistant OS VM,
where the official *OpenThread Border Router* and *Matter Server* add-ons do all
the Thread/Matter work. The radio could later be swapped for a Home Assistant
Connect ZBT-2 without changing the rest.

The existing Zigbee radio (SkyConnect, `10c4:ea60`) is not touched.

## Layout

| Path | What |
|---|---|
| `firmware/ot-rcp-xiao-c6/` | RCP firmware, based on ESP-IDF `examples/openthread/ot_rcp` |
| `scripts/build-firmware.sh` | Builds it in the pinned `espressif/idf:v6.1.1` container (podman or docker) |

Firmware differences from the upstream example: spinel over USB-Serial-JTAG,
the XIAO's RF switch set to the on-board antenna (GPIO3 low, GPIO14 low), and no
console or log output on the USB port.

## Build

```sh
scripts/build-firmware.sh
# -> firmware/ot-rcp-xiao-c6/build/ot-rcp-xiao-c6-merged.bin (flash at 0x0)
```

Flashing, OTBR configuration, rollback and verification will be documented here
once tested.
