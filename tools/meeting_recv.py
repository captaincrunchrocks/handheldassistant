#!/usr/bin/env python3
"""Receive a meeting stream from the T9_meeting sketch over Bluetooth LE.

Stands in for the iPhone app during bench tests. Runs on the Raspberry Pi 4B,
Linux, macOS or Windows.

    pip install bleak
    python3 meeting_recv.py            # connects to "HA-Meeting", records until Ctrl-C
    python3 meeting_recv.py --start    # also tells the device to start a meeting

Each meeting is saved as meeting_YYYYmmdd_HHMMSS.wav (16 kHz, mono, 16-bit).
Lost packets are filled with silence so the timing stays right, and counted.
If the link drops, the script reconnects; the device sends what it held back.
"""
import argparse
import asyncio
import struct
import sys
import time
import wave

try:
    from bleak import BleakClient, BleakScanner
except ImportError:
    sys.exit("Needs bleak:  pip install bleak")

AUDIO_UUID = "7a1e0002-4d2b-4c1e-9b8a-6a5f00c0ffee"
STATUS_UUID = "7a1e0003-4d2b-4c1e-9b8a-6a5f00c0ffee"
CTRL_UUID = "7a1e0004-4d2b-4c1e-9b8a-6a5f00c0ffee"
RATE, FRAME = 16000, 320
PKT = 6 + FRAME // 2

STEP = [
    7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45,
    50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230,
    253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963,
    1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327,
    3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487,
    12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767]
INDEX = [-1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8]


def ima_decode(pred, index, data):
    """IMA-ADPCM nibbles -> list of 16-bit samples. Low nibble first."""
    out = []
    for byte in data:
        for code in (byte & 0x0F, byte >> 4):
            step = STEP[index]
            delta = step >> 3
            if code & 4:
                delta += step
            if code & 2:
                delta += step >> 1
            if code & 1:
                delta += step >> 2
            pred = pred - delta if code & 8 else pred + delta
            pred = max(-32768, min(32767, pred))
            index = max(0, min(88, index + INDEX[code]))
            out.append(pred)
    return out


class Session:
    def __init__(self):
        self.wav = None
        self.expect = None      # next sequence number expected
        self.got = self.lost = self.late = self.dup = 0
        self.t0 = None
        self.bytes = 0
        self.stop_at = None     # "stop" seen: close once packets dry up

    def open(self):
        self.close()
        name = time.strftime("meeting_%Y%m%d_%H%M%S.wav")
        self.wav = wave.open(name, "wb")
        self.wav.setnchannels(1)
        self.wav.setsampwidth(2)
        self.wav.setframerate(RATE)
        self.expect = None
        self.stop_at = None
        self.got = self.lost = self.late = self.dup = self.bytes = 0
        self.t0 = time.time()
        print(f"\n>> recording to {name}")

    def close(self):
        if self.wav:
            secs = self.wav.getnframes() / RATE
            self.wav.close()
            self.wav = None
            print(f">> saved: {secs/60:.1f} min of audio, packets got={self.got} "
                  f"lost={self.lost} late={self.late} duplicate={self.dup}")

    def packet(self, data):
        if len(data) != PKT:
            print(f"!! packet of {len(data)} bytes, expected {PKT} (MTU too small?)")
            return
        if self.wav is None:
            self.open()      # joined mid-meeting
        if self.stop_at:
            self.stop_at = time.time()
        seq, pred, index, flags = struct.unpack_from("<HhBB", data)
        if self.expect is not None:
            gap = (seq - self.expect) & 0xFFFF
            if gap > 0x8000:          # older than expected: a repeat
                self.dup += 1
                return
            if gap:
                self.lost += gap
                self.wav.writeframes(b"\x00\x00" * FRAME * gap)
        self.expect = (seq + 1) & 0xFFFF
        self.got += 1
        self.late += flags & 1
        self.bytes += len(data)
        samples = ima_decode(pred, index, data[6:])
        self.wav.writeframes(struct.pack(f"<{FRAME}h", *samples))


async def run(args, sess):
    last_report = time.time()
    while True:
        print(f"Scanning for {args.name} ...")
        dev = await BleakScanner.find_device_by_name(args.name, timeout=15)
        if not dev:
            print("Not found; retrying (is T9 running and the antenna connected?)")
            continue
        disconnected = asyncio.Event()
        try:
            async with BleakClient(dev, disconnected_callback=lambda _c: disconnected.set()) as client:
                mtu = getattr(client, "mtu_size", None)
                print(f"Connected. MTU = {mtu} (needs at least {PKT + 3})")

                def on_status(_h, data):
                    text = data.decode(errors="replace")
                    if text.startswith("start"):
                        sess.open()
                    elif text.startswith("stop"):
                        # Status lines overtake queued audio, so the last packets may
                        # still be coming. The loop below closes the file.
                        print(f"\n   device: {text}")
                        if sess.wav:
                            sess.stop_at = time.time()
                        return
                    print(f"   device: {text}")

                def on_audio(_h, data):
                    sess.packet(bytes(data))

                await client.start_notify(STATUS_UUID, on_status)
                await client.start_notify(AUDIO_UUID, on_audio)
                if args.start:
                    await client.write_gatt_char(CTRL_UUID, b"start", response=True)
                    args.start = False
                while not disconnected.is_set():
                    await asyncio.sleep(0.25)
                    if sess.stop_at and time.time() - sess.stop_at >= 3:
                        sess.stop_at = None
                        sess.close()
                    if sess.wav and time.time() - last_report >= 5:
                        last_report = time.time()
                        el = time.time() - sess.t0
                        print(f"   rx {sess.got} pkts, {sess.bytes/el/1024:.1f} KB/s avg, "
                              f"lost {sess.lost}, late {sess.late}, "
                              f"audio {sess.wav.getnframes()/RATE/60:.1f} min")
                print("!! link dropped; reconnecting (the device keeps recording)")
        except Exception as e:      # bleak raises various errors on drop
            print(f"!! {e}; reconnecting")
        await asyncio.sleep(1)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--name", default="HA-Meeting")
    ap.add_argument("--start", action="store_true", help="send 'start' after connecting")
    args = ap.parse_args()
    sess = Session()
    try:
        asyncio.run(run(args, sess))
    except KeyboardInterrupt:
        print("\nStopped.")
    finally:
        sess.close()     # writes the WAV header, so the file plays


if __name__ == "__main__":
    main()
