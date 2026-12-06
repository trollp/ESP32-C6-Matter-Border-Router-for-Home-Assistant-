#!/usr/bin/env python3
"""Minimal spinel probe: ask an OpenThread RCP for its protocol and NCP version.

Usage: spinel_probe.py /dev/ttyACM0 [--no-dtr-rts]
Needs pyserial. Sends HDLC-lite framed spinel VALUE_GET requests and prints
whatever comes back, so a silent or misbehaving radio is easy to diagnose.
"""
import sys, time, serial

def crc16_x25(data):
    crc = 0xFFFF
    for b in data:
        crc ^= b
        for _ in range(8):
            crc = (crc >> 1) ^ 0x8408 if crc & 1 else crc >> 1
    return crc ^ 0xFFFF

def hdlc(frame):
    crc = crc16_x25(frame)
    raw = frame + bytes([crc & 0xFF, crc >> 8])
    out = bytearray([0x7E])
    for b in raw:
        if b in (0x7E, 0x7D, 0x11, 0x13, 0xF8):
            out += bytes([0x7D, b ^ 0x20])
        else:
            out.append(b)
    out.append(0x7E)
    return bytes(out)

def unhdlc(buf):
    frames, cur, esc = [], bytearray(), False
    for b in buf:
        if b == 0x7E:
            if len(cur) >= 3 and crc16_x25(bytes(cur[:-2])) == (cur[-2] | cur[-1] << 8):
                frames.append(bytes(cur[:-2]))
            cur = bytearray()
        elif b == 0x7D:
            esc = True
        else:
            cur.append(b ^ 0x20 if esc else b); esc = False
    return frames

port = sys.argv[1]
s = serial.Serial()
s.port, s.baudrate, s.timeout = port, 460800, 0.2
if "--no-dtr-rts" in sys.argv:
    s.dtr = False; s.rts = False
s.open()
time.sleep(0.5)
pre = s.read(4096)
print(f"unsolicited before request: {len(pre)} bytes {pre[:64].hex()}")
for tid, prop, name in ((1, 0x01, "PROTOCOL_VERSION"), (2, 0x02, "NCP_VERSION")):
    s.write(hdlc(bytes([0x80 | tid, 0x02, prop])))
    time.sleep(0.5)
    buf = s.read(4096)
    frames = unhdlc(buf)
    print(f"{name}: {len(buf)} bytes raw, {len(frames)} valid frames")
    for f in frames:
        payload = f[3:]
        if prop == 0x02:
            print("   ", payload.rstrip(b"\0").decode(errors="replace"))
        else:
            print("   ", payload.hex())
s.close()
