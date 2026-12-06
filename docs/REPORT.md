# Report: IKEA Matter devices in Home Assistant via an ESP32-C6

Date: 2026-12-06. Work done by two agents: one on the workstation (firmware, testing,
HA read-only checks, this repo) and one on the NUC (VM passthrough, add-ons, IPv6, entity
swap). Every change to the server or Home Assistant was approved by the user first.

## Result

- IKEA **KAJPLATS E27 WS globe 1521 lm** (firmware 1.1.0) paired over Matter/Thread and
  controlled from Home Assistant as `light.hall_main_light` (area Hall). It replaced the
  dead Zigbee TRÅDFRI bulb that used the same entity id, so dashboards, automations and
  voice commands keep working.
- Zigbee (ZHA, SkyConnect, channel 25) unchanged and confirmed working by the user.
- No restart of the host, the VM, Home Assistant or any service was needed.

## What was found first

| Item | Finding |
|---|---|
| Server | NUC8i7BEK, Ubuntu 24.04.1, kernel 7.0.0-31; HA OS VM `linux2024` (libvirt, 6 GB, 4 vCPU), bridged on `br0` at 192.168.1.50 |
| HA | Core 2026.3.1, HAOS 16.0, Supervisor 2026.12.0. Zigbee via ZHA (EZSP) on channel 25 |
| Thread / Matter | None on the LAN before this work |
| Wi-Fi | Home AP on 2.4 GHz channel 1 (and 5 GHz 36); neighbours on 6 and 10 |
| Board | Seeed Studio XIAO ESP32C6 (ESP32-C6FH4, 4 MB flash), single native USB port, MAC 10:bd:a3:a1:01:a0 |
| Risk found | The SkyConnect is passed to the VM by vendor/product `10c4:ea60` only. A second device with that ID would stop the VM from starting. The XIAO's native USB (`303a:1001`) avoids this. |

## Options considered

| Option | Verdict |
|---|---|
| **XIAO as OpenThread RCP, passed into the VM, HA's OTBR + Matter Server add-ons** | **Chosen.** Thread/Matter logic stays in supported add-ons; same architecture as Nabu Casa's radios, so the XIAO can be swapped for a ZBT-2 later |
| SkyConnect multiprotocol (Zigbee + Thread) | Rejected: deprecated by HA and would endanger the working Zigbee |
| Buy a ZBT-2 / ZBT-1 | Fallback; plugs into the same setup |
| IKEA DIRIGERA as bridge | Works, but adds a hub; not needed |
| XIAO as stand-alone Wi-Fi + Thread border router | Rejected: one 2.4 GHz radio time-shared between Wi-Fi and Thread |

## Every change made

| # | Where | Change | Rollback |
|---|---|---|---|
| 1 | XIAO | Arduino firmware replaced by this repo's RCP firmware (merged image SHA-256 `4d25d698…`, ESP-IDF v6.1.1). Original flash backed up to `~/xiao-esp32c6-backups/original-flash-10bda3a101a0-20261206.bin` on the workstation (SHA-256 `80c94e25…`), **outside git** | `esptool write-flash 0x0 <that backup>` |
| 2 | NUC libvirt | Second `<hostdev>` for `303a:1001` with `startupPolicy='optional'`, attached live and persistently. Backups: `~/ha-vm-backups/linux2024-{inactive,live}-20261206-1508.xml` | `virsh -c qemu:///system detach-device linux2024 ~/ha-vm-backups/xiao-thread-rcp-hostdev.xml --live --config` |
| 3 | HA | OpenThread Border Router add-on 3.5.0 installed: XIAO by-id path, 460800 baud, flow control off, start on boot. Formed network `OpenThread-b51c`, channel 16, ext PAN `6b57772f59dce338` | Stop and uninstall the add-on. **This deletes the Thread network: every Thread device must then be factory-reset and paired again.** Restore from an HA backup that includes the add-on instead, if possible |
| 4 | HA | Matter Server add-on 9.3.0 installed, start on boot; Matter integration accepted | Remove the Matter integration and uninstall the add-on (removes all Matter devices) |
| 5 | HAOS network | IPv6 on `enp1s0` changed from **disabled** to **auto** (IPv4 static 192.168.1.50 unchanged). This was the cause of the failed pairing | `ha network update enp1s0 --ipv6-method disabled` (this breaks Matter commissioning again) |
| 6 | HA entities | New bulb named "Hall main", area Hall, entity `light.hall_main_light`; the old ZHA entity renamed to `light.hall_main_light_old`, disabled and hidden (not deleted). Snapshot: `~/.hermes/backups/home-assistant/hall-bulb-replacement-20261206-210405.json` on the NUC | Re-apply the snapshot (swap the entity ids back) |
| 7 | Phone | HA Thread credentials synced to Android (Google Play Services); HA app given a local internal URL | Nothing needed |

Not changed: host kernel and packages, the SkyConnect passthrough, ZHA, other services,
HA Core version.

## Verification

**Bench, before touching the server** (workstation, otbr-agent v2026.11.0 = the OTBR
release in add-on 3.5.0): the radio answers spinel 4.3, `openthread-esp32/051e4c4eb20;
esp32c6`; forms a network and becomes leader at 20 dBm; opening and closing the port and
restarting the border router do not reset the chip or make it drop off USB. 10 minutes of
per-minute logging: leader every sample, no radio errors.

**On the server** (checked independently of the NUC agent, read-only):
- VM running, 2 hostdevs in the persistent definition, the XIAO entry marked optional.
- Inside HA both radios visible under stable `/dev/serial/by-id/` paths.
- Both add-ons started; OTBR, Thread, Matter and ZHA integrations loaded.
- Thread dataset `OpenThread-b51c` preferred, channel 16: clear of Zigbee 25 and Wi-Fi 1.
- `light.hall_main_light` on and available.
- HA's daily backup includes all add-ons (so the Thread network's keys too), 5 copies,
  stored locally and on two WebDAV targets.

**Reliability.** Measured from HA's own history, which records every period an entity is
unavailable. Run:

```sh
tools/reliability-report.py <token file> 7
```

| Date | Window | Result |
|---|---|---|
| 2026-12-06 20:25 UTC | since pairing (~30 min) | 0 unavailable periods, 100 % |
| _2026-12-13_ | _7 days_ | _to be filled in_ |

The 7-day run is the actual evidence; 30 minutes only shows that it works at all.

## Lessons worth keeping

- **IPv6 must be enabled in HAOS** for Matter. It was explicitly disabled. The symptom was
  Android stopping at "Checking connectivity to Thread network" / "Can't reach device".
- Android commissioning needs the phone on the home Wi-Fi **with the VPN (Tailscale) off**.
- "Send credentials to Home Assistant" in the Thread settings imports a phone's network into
  HA, the opposite direction. The phone gets HA's network via the Companion app's
  "Sync Thread credentials".
- The ESP32-C6 802.15.4 driver averages energy-detect samples
  (`IEEE802154_ED_SAMPLE_AVG`), so `scan energy` sits at the noise floor (~-104 dBm) even
  next to busy Wi-Fi. It cannot check the antenna; link quality to real devices can.
- After flashing over native USB the chip can stay in ROM download mode; one power cycle
  fixes it. Never open the port with DTR/RTS forced low.

## Open issues

1. **7-day reliability run** still to do (see table above). Also wanted: a test that the
   setup survives a VM restart and a host reboot, at a time the user picks.
2. **The SkyConnect passthrough has no `startupPolicy='optional'`**: if it ever fails or is
   unplugged, the VM won't start. Suggested, not changed.
3. **The old ZHA "Hall main" device** still exists with its other (unavailable) entities.
   It can be removed from ZHA once the swap is settled; the snapshot in change 6 covers it.
4. **Range is not yet measured.** The XIAO's PCB antenna is small; with more Thread devices,
   mains-powered Matter devices (bulbs, plugs) act as routers and extend the mesh. If a
   distant device keeps dropping, the options are a USB extension cable to move the XIAO
   away from the NUC, or a ZBT-2.
5. **Firmware updates are manual** (see README); Home Assistant does not manage this radio.
6. **Only one `303a:1001` device on the NUC**: another ESP32 with native USB plugged in
   there would be ambiguous for the passthrough rule.
7. During this work the HA backup encryption key was printed in the workstation agent's
   session transcript (not in any file or in git). Rotating it in Settings → System →
   Backups is the user's call.
