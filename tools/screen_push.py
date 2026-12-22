#!/usr/bin/env python3
"""Push the hub's Today screen to the EE04 (T10_relay) over Bluetooth LE.

Stands in for the iPhone app on the bench: fetches /api/screen from the hub and
writes it to the display's SCREEN characteristic. With --watch it repeats whenever
the hub's revision changes (e.g. after Claude calls pin_to_screen).

    pip install bleak
    export HUB_TOKEN=...            # same token the hub was started with
    python3 screen_push.py --hub http://localhost:8787            # once
    python3 screen_push.py --hub http://localhost:8787 --watch    # keep in step
    python3 screen_push.py --text "D Test\\nT Buy milk\\nP Hello from the Pi"  # no hub
"""
import argparse
import asyncio
import json
import os
import sys
import urllib.request

try:
    from bleak import BleakClient, BleakScanner
except ImportError:
    sys.exit("Needs bleak:  pip install bleak")

SCREEN_UUID = "7a1e0005-4d2b-4c1e-9b8a-6a5f00c0ffee"
CHUNK = 180          # payload bytes per write (MTU 247 leaves room)


def screen_text(doc: dict) -> str:
    """Hub /api/screen JSON -> the line format T10 draws."""
    lines = [f"D {doc['date']}"]
    if doc.get("pin"):
        lines.append(f"P {doc['pin']['text']}")
    for e in doc.get("events", []):
        t = e["start"][11:16] if len(e["start"]) > 10 else e["start"][5:10]
        lines.append(f"E {t}  {e['title']}")
    for t in doc.get("tasks", []):
        mark = "! " if t.get("priority") == 2 else ""
        lines.append(f"T {mark}{t['title']}")
    more = doc.get("tasks_open", 0) - len(doc.get("tasks", []))
    if more > 0:
        lines.append(f"T ... and {more} more")
    return "\n".join(lines)


def fetch(hub: str) -> dict:
    req = urllib.request.Request(hub.rstrip("/") + "/api/screen",
                                 headers={"Authorization": f"Bearer {os.environ.get('HUB_TOKEN', '')}"})
    with urllib.request.urlopen(req, timeout=10) as r:
        return json.load(r)


async def send(client: BleakClient, text: str) -> None:
    data = text.encode("utf-8")
    parts = [data[i:i + CHUNK] for i in range(0, len(data), CHUNK)] or [b""]
    for i, p in enumerate(parts):
        flag = (1 if i == 0 else 0) | (2 if i == len(parts) - 1 else 0)
        await client.write_gatt_char(SCREEN_UUID, bytes([flag]) + p, response=True)
    print(f"sent {len(data)} bytes in {len(parts)} writes")


async def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--hub", default="http://localhost:8787")
    ap.add_argument("--name", default="HA-Meeting")
    ap.add_argument("--watch", action="store_true")
    ap.add_argument("--text", help="send this text instead of asking the hub (\\n = new line)")
    args = ap.parse_args()

    dev = await BleakScanner.find_device_by_name(args.name, timeout=15)
    if not dev:
        sys.exit(f"{args.name} not found: is T10_relay running?")
    async with BleakClient(dev) as client:
        if args.text:
            await send(client, args.text.replace("\\n", "\n"))
            return
        last = None
        while True:
            doc = fetch(args.hub)
            key = (doc["rev"], doc["date"], (doc.get("pin") or {}).get("id"))
            if key != last:
                text = screen_text(doc)
                print(text)
                await send(client, text)
                last = key
            if not args.watch:
                return
            await asyncio.sleep(10)


if __name__ == "__main__":
    asyncio.run(main())
