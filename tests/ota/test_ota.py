"""Runs the PC updater against the firmware's real receiver code, with packets lost and repeated."""
import asyncio, ctypes, os, random, subprocess, sys, tempfile, types
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(here, "..", "..", "tools"))
sys.modules.setdefault("bleak", types.SimpleNamespace(BleakClient=None, BleakScanner=None))
import fw_update as fw

so = os.path.join(tempfile.mkdtemp(), "ota.so")
subprocess.check_call(["g++", "-std=c++17", "-Wall", "-I", here, "-shared", "-fPIC", os.path.join(here, "shim.cpp"), "-o", so])
lib = ctypes.CDLL(so)
lib.ack.restype = ctypes.c_longlong
lib.image.restype = ctypes.POINTER(ctypes.c_uint8)


class Dev:
    mtu_size, is_connected = 247, True

    def __init__(self, size, loss):
        self.size, self.loss, self.sent = size, loss, 0

    async def start_notify(self, _, f):
        self.f = f

    async def write_gatt_char(self, u, d, response):
        if u == fw.CTRL:
            if not lib.begin(d):
                self.f(0, b"err bad request")
            else:
                asyncio.create_task(self.loop())
            return
        self.sent += 1
        if random.random() >= self.loss:
            lib.data(d, len(d))
            if random.random() < self.loss:
                lib.data(d, len(d))
        await asyncio.sleep(0)

    async def loop(self):
        while True:
            a = lib.ack()
            if a >= 0 and random.random() >= self.loss:
                self.f(0, b"ack %d" % a)
            if lib.complete():
                self.f(0, b"press display"); self.f(0, b"flashing"); self.f(0, b"done")
                return
            await asyncio.sleep(0.001)


async def main():
    random.seed(2)
    for size, loss in ((677952, 0), (40000, 0.02), (1025, 0)):
        img, d = random.randbytes(size), Dev(size, loss)
        await fw.send(d, "display-p5", "9.9.9", img, say=lambda *_: None)
        assert bytes(lib.image()[:size]) == img, "image differs"
        print(f"PASS {size} bytes, {loss:.0%} loss, {d.sent} packets")
        lib.reset()
    for bad in (b"begin name=x ver=1 size=99999999 sha256=" + b"0" * 64, b"begin name=x", b"hello",
                b"begin name=x ver=1 size=5000 sha256=abc"):
        assert not lib.begin(bad)
    print("PASS bad requests refused")

asyncio.run(asyncio.wait_for(main(), 60))
