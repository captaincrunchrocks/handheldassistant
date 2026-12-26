#!/usr/bin/env python3
"""Update the display or the remote over Bluetooth from a PC or Pi (the iPhone app does the same).

  pip install bleak
  python fw_update.py                       show installed and newest versions
  python fw_update.py display               update the display from the newest GitHub release
  python fw_update.py remote                update the remote, through the display
  python fw_update.py display --file display-p5.bin --version test

Close the phone app and meeting_recv.py first: the display takes one phone or PC at a time.
"""
import argparse, asyncio, hashlib, json, struct, sys, time, urllib.request

try:
    from bleak import BleakClient, BleakScanner
except ImportError:
    sys.exit("Needs bleak:  pip install bleak")

U = "7a1e020%d-4d2b-4c1e-9b8a-6a5f00c0ffee"
CTRL, DATA, INFO = U % 2, U % 3, U % 4
REL = "https://github.com/captaincrunchrocks/handheldassistant/releases/latest/download/"
WINDOW = 4096


def fetch(name):
    with urllib.request.urlopen(REL + name, timeout=60) as r:
        return r.read()


async def send(cl, name, version, img, say=print):
    """Sends one image; returns when the device says done. Raises RuntimeError on failure."""
    st = {"ack": None, "moved": time.monotonic(), "end": None, "wait": False}

    def on(_, d):
        s = bytes(d).decode("utf-8", "replace")
        st["moved"] = time.monotonic()
        if s.startswith("ack "):
            st["ack"] = max(int(s[4:]), st["ack"] or 0)
        elif s.startswith("err "):
            st["end"] = s[4:]
        elif s == "done":
            st["end"] = ""
        elif s.startswith("press"):
            st["wait"] = True
            who = "the remote's button" if "remote" in s else "KEY1 on the display"
            say(f"\n>> Press {who} to install.")
        elif s == "flashing":
            say("Installing...")
        elif s.startswith("sending "):
            say(f"  to the remote: {int(s[8:]) * 100 // len(img)} %")

    await cl.start_notify(CTRL, on)
    sha = hashlib.sha256(img).hexdigest()
    await cl.write_gatt_char(CTRL, f"begin name={name} ver={version} size={len(img)} sha256={sha}".encode(), response=True)
    chunk = min(cl.mtu_size - 3, 244) - 4
    sent = shown = 0
    last_ack, moved = 0, time.monotonic()
    while st["end"] is None:
        if not cl.is_connected:
            raise RuntimeError("disconnected")
        a = st["ack"]
        if a is not None and a > last_ack:
            last_ack, moved = a, time.monotonic()
        if time.monotonic() - st["moved"] > (160 if st["wait"] else 40):
            raise RuntimeError("the device stopped answering")
        if a is None or sent - last_ack >= WINDOW or sent >= len(img):
            if a is not None and sent > last_ack and time.monotonic() - moved > 1:
                sent, moved = last_ack, time.monotonic()      # something was lost: go back
            await asyncio.sleep(0.005)
            continue
        part = img[sent:sent + chunk]
        await cl.write_gatt_char(DATA, struct.pack("<I", sent) + part, response=False)
        sent += len(part)
        if last_ack * 10 // len(img) > shown:
            shown = last_ack * 10 // len(img)
            say(f"  {shown * 10} %")
    if st["end"]:
        raise RuntimeError(st["end"])


async def main(a):
    print("Looking for the display (HA-Meeting) ...")
    dev = await BleakScanner.find_device_by_name("HA-Meeting", timeout=20)
    if not dev:
        sys.exit("Not found. Is it on, and is the phone app closed?")
    async with BleakClient(dev) as cl:
        try:
            info = bytes(await cl.read_gatt_char(INFO)).decode()
        except Exception:
            sys.exit("This display's firmware can't update over Bluetooth yet. Install it once over USB.")
        have = dict(x.split(" ", 1) for x in info.split(";"))
        print("Installed:", ", ".join(f"{k} {v}" for k, v in have.items()))
        man = None if a.file else json.loads(fetch("manifest.json"))
        if man:
            print("Newest release:", man["version"])
        if not a.device:
            return
        name = "remote" if a.device == "remote" else next(k for k in have if k.startswith("display"))
        if name not in have:
            sys.exit("The remote isn't linked to the display, or needs its first install over USB.")
        if a.file:
            img, ver = open(a.file, "rb").read(), a.version
        else:
            ver, e = man["version"], man["firmware"][name]
            if have[name] == ver:
                print("Already up to date.")
                return
            img = fetch(e["file"])
            if hashlib.sha256(img).hexdigest() != e["sha256"]:
                sys.exit("The download is damaged; try again.")
        t = time.monotonic()
        try:
            await send(cl, name, ver, img)
        except RuntimeError as x:
            sys.exit(f"Update failed: {x}. The old firmware is still installed.")
        print(f"Done in {time.monotonic() - t:.0f} s. The {a.device} is restarting.")


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("device", nargs="?", choices=["display", "remote"])
    p.add_argument("--file")
    p.add_argument("--version", default="local")
    asyncio.run(main(p.parse_args()))
