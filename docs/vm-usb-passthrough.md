# Passing the radio through to a Home Assistant OS VM

When Home Assistant OS runs as a virtual machine, the hypervisor host sees the XIAO first.
Hand it to the VM so the OpenThread Border Router add-on can use it. The XIAO's native
USB port shows up as **`303a:1001`** (Espressif USB JTAG/serial debug unit).

Before you start:

- Make sure exactly **one** `303a:1001` device is plugged into the host (`lsusb`). Every
  ESP32 with native USB has this ID, and a passthrough rule by vendor/product can't tell
  them apart.
- Leave existing passthroughs (e.g. a Zigbee stick) alone.
- The network setup matters too. The VM should sit on the LAN through a **bridge** (not
  NAT), so the phone and Home Assistant are on the same network for IPv6 and mDNS.

## libvirt / KVM (virsh, virt-manager)

Save this as `thread-rcp-hostdev.xml`:

```xml
<hostdev mode='subsystem' type='usb' managed='yes'>
  <source startupPolicy='optional'>
    <vendor id='0x303a'/>
    <product id='0x1001'/>
  </source>
</hostdev>
```

`startupPolicy='optional'` matters. Without it, libvirt refuses to **start the VM** when
the device is missing, so an unplugged or dead radio would take all of Home Assistant down.
Consider the same setting for any other USB passthrough you have.

```sh
VM=<your HA VM name>        # virsh -c qemu:///system list --all

# Back up the current definition
virsh -c qemu:///system dumpxml --inactive "$VM" > "$VM-backup-$(date +%Y%m%d-%H%M).xml"

# Attach live (no VM restart) and persistently
virsh -c qemu:///system attach-device "$VM" thread-rcp-hostdev.xml --live --config

# Check: the device is listed, and the host no longer has the serial port
virsh -c qemu:///system dumpxml "$VM" | grep -A6 "0x303a"
ls /dev/serial/by-id/ | grep -i espressif || echo "host released it (expected)"
```

Rollback:

```sh
virsh -c qemu:///system detach-device "$VM" thread-rcp-hostdev.xml --live --config
```

## Proxmox VE

In the web UI open your HA VM, then **Hardware → Add → USB Device → Use USB Vendor/Device
ID**, and pick `303a:1001` (*Espressif USB JTAG/serial debug unit*). From the shell:

```sh
qm set <vmid> -usb1 host=303a:1001
```

If the VM has to be restarted before it picks up the device, do it at a quiet moment.

## Check inside Home Assistant

Settings → System → Hardware → *All hardware* should list
`/dev/serial/by-id/usb-Espressif_USB_JTAG_serial_debug_unit_<MAC>-if00`. Use that path
in the OpenThread Border Router add-on.

## Notes

- The passthrough is stable in normal use. Opening and closing the port and restarting the
  border router don't make the XIAO re-enumerate on USB, so it stays attached to the VM.
  If you physically re-plug it, check that it came back to the VM: libvirt reattaches a
  vendor/product match on VM start, not always on a hot re-plug.
- To flash new firmware, detach the device (or move it to another computer), flash it,
  and attach it again.
