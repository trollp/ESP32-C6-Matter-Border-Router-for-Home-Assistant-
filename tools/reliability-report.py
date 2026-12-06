#!/usr/bin/env python3
"""Reliability report for the Thread/Matter setup, from Home Assistant's own history.

Read-only. Reports, for each Matter entity, every period it was 'unavailable'
over the last N days, plus the current state of the OTBR and Matter Server
add-ons and the preferred Thread dataset.

Usage:
    tools/reliability-report.py TOKEN_FILE [DAYS] [--url ws://<your-ha-host>:8123/api/websocket]

TOKEN_FILE holds a Home Assistant long-lived access token. It is read, never
printed or stored. Needs the 'websockets' package.
"""
import asyncio
import json
import sys
from datetime import datetime, timedelta, timezone

import websockets

URL = "ws://homeassistant.local:8123/api/websocket"


class HA:
    def __init__(self, ws):
        self.ws, self.n = ws, 0

    async def call(self, **msg):
        self.n += 1
        msg["id"] = self.n
        await self.ws.send(json.dumps(msg))
        while True:
            r = json.loads(await self.ws.recv())
            if r.get("id") == self.n:
                if not r.get("success", True):
                    raise RuntimeError(f"{msg['type']}: {r.get('error')}")
                return r.get("result")


def fmt(sec):
    sec = int(sec)
    return f"{sec // 3600}h{sec % 3600 // 60:02d}m" if sec >= 3600 else f"{sec // 60}m{sec % 60:02d}s"


async def main(token, days, url):
    async with websockets.connect(url, max_size=2**25) as ws:
        await ws.recv()
        await ws.send(json.dumps({"type": "auth", "access_token": token}))
        if json.loads(await ws.recv())["type"] != "auth_ok":
            sys.exit("authentication failed")
        ha = HA(ws)

        now = datetime.now(timezone.utc)
        start = now - timedelta(days=days)
        print(f"Window: {start:%Y-%m-%d %H:%M} .. {now:%Y-%m-%d %H:%M} UTC ({days} days)\n")

        addons = (await ha.call(type="supervisor/api", endpoint="/addons", method="get"))["addons"]
        for a in addons:
            if a["slug"] in ("core_openthread_border_router", "core_matter_server"):
                print(f"add-on {a['slug']}: {a['version']} {a['state']}")
        for d in (await ha.call(type="thread/list_datasets"))["datasets"]:
            if d.get("preferred"):
                print(f"Thread preferred dataset: {d['network_name']} channel {d['channel']} "
                      f"ext PAN {d['extended_pan_id']}")
        print()

        entities = [e for e in await ha.call(type="config/entity_registry/list")
                    if e["platform"] == "matter" and not e.get("disabled_by")
                    and e["entity_id"].split(".")[0] in ("light", "switch", "sensor", "binary_sensor")]
        ids = [e["entity_id"] for e in entities]
        if not ids:
            print("No Matter entities found.")
            return
        hist = await ha.call(type="history/history_during_period",
                             start_time=start.isoformat(), end_time=now.isoformat(),
                             entity_ids=ids, minimal_response=True, no_attributes=True,
                             significant_changes_only=False)

        total_bad = 0
        for eid in ids:
            rows = hist.get(eid, [])
            # rows: {"s": state, "lu": last_updated epoch} (compressed format)
            changes = [(datetime.fromtimestamp(r.get("lu", r.get("lc", 0)), timezone.utc), r["s"]) for r in rows]
            first_seen = changes[0][0] if changes else None
            outages = []
            for i, (t, s) in enumerate(changes):
                if s == "unavailable":
                    end = changes[i + 1][0] if i + 1 < len(changes) else now
                    outages.append((t, end))
            down = sum((e - s).total_seconds() for s, e in outages)
            span = (now - max(first_seen, start)).total_seconds() if first_seen else 0
            avail = 100 * (1 - down / span) if span else 0
            total_bad += len(outages)
            print(f"{eid}: {len(changes)} state records since "
                  f"{first_seen:%Y-%m-%d %H:%M} UTC, {len(outages)} unavailable period(s), "
                  f"availability {avail:.3f}%")
            for s, e in outages:
                print(f"    unavailable {s:%Y-%m-%d %H:%M:%S} -> {e:%Y-%m-%d %H:%M:%S} UTC ({fmt((e - s).total_seconds())})")
        print(f"\nTotal unavailable periods: {total_bad}")


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    url = URL
    if "--url" in sys.argv:
        url = sys.argv[sys.argv.index("--url") + 1]
        args = [a for a in args if a != url]
    if not args:
        sys.exit(__doc__)
    token = open(args[0]).read().strip()
    asyncio.run(main(token, float(args[1]) if len(args) > 1 else 7, url))
