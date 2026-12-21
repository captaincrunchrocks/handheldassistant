#!/usr/bin/env python3
"""Catch clips sent by firmware/bench/T6_mic and save them as .wav files.

Install once:   pip install pyserial
Run:            python3 rec_to_wav.py /dev/ttyACM0        (Linux / Raspberry Pi)
                python3 rec_to_wav.py /dev/cu.usbmodem101  (macOS)
                python3 rec_to_wav.py COM5                 (Windows)

Hold KEY0 on the board, speak, release. Each clip is saved as clip_YYYYmmdd_HHMMSS.wav
in the current folder. Ctrl+C to stop.
"""
import struct
import sys
import time
import wave

import serial

RATE = 16000
MAGIC = b"@@WAV@@\n"


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    port = serial.Serial(sys.argv[1], 921600, timeout=1)
    print(f"Listening on {sys.argv[1]} - hold KEY0 to record")
    window = b""
    while True:
        b = port.read(1)
        if not b:
            continue
        window = (window + b)[-len(MAGIC):]
        # pass normal text through so you can see the level meter
        sys.stdout.write(b.decode("ascii", "replace"))
        sys.stdout.flush()
        if window != MAGIC:
            continue
        (nbytes,) = struct.unpack("<I", port.read(4))
        data = b""
        deadline = time.time() + 20
        while len(data) < nbytes and time.time() < deadline:
            data += port.read(nbytes - len(data))
        if len(data) != nbytes:
            print(f"\nIncomplete clip: got {len(data)} of {nbytes} bytes")
            continue
        name = time.strftime("clip_%Y%m%d_%H%M%S.wav")
        with wave.open(name, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(data)
        print(f"\nSaved {name}: {nbytes / 2 / RATE:.2f} s")
        window = b""


if __name__ == "__main__":
    main()
