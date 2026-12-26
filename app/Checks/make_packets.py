"""Writes packets.bin and the expected pcm.bin, with 3 packets missing (filled with silence)."""
import os, random, struct, sys, types
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools"))
sys.modules.setdefault("bleak", types.SimpleNamespace(BleakClient=None, BleakScanner=None))
from meeting_recv import ima_decode
random.seed(1)
pk, pcm = b"", b""
for seq in list(range(65500, 65536)) + list(range(0, 10)) + list(range(13, 60)):
    if seq == 13:
        pcm += bytes(3 * 640)
    pred, idx, body = random.randint(-32768, 32767), random.randint(0, 88), random.randbytes(160)
    pk += struct.pack("<HhBB", seq, pred, idx, 0) + body
    pcm += struct.pack("<320h", *ima_decode(pred, idx, body))
open("packets.bin", "wb").write(pk)
open("pcm.bin", "wb").write(pcm)
