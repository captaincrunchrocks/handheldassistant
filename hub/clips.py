"""Recordings from the phone: they arrive in small parts, then become text and tasks here.

The phone may lose its signal at any moment, so every step can be repeated: a part can be sent
twice, a finished recording can be announced twice, and the hub carries on after a restart.
The audio is deleted here once it has been turned into tasks; the phone keeps its copy.
"""
from __future__ import annotations

import json
import logging
import os
import re
import shutil
import struct
import threading
import time
import wave

import stt

log = logging.getLogger("uvicorn.error")
PKT, SAMPLES = 166, 320                 # see docs/spec.md, Audio
STEP = [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97,
        107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796,
        876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871,
        5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623,
        27086, 29794, 32767]
INDEX = [-1, -1, -1, -1, 2, 4, 6, 8] * 2


def _delta(s: int, c: int) -> int:
    d = (s >> 3) + (s if c & 4 else 0) + (s >> 1 if c & 2 else 0) + (s >> 2 if c & 1 else 0)
    return -d if c & 8 else d


# For each step index and 4-bit code: the change in level, and the next step index.
DELTA = [[_delta(s, c) for c in range(16)] for s in STEP]
NEXT = [[max(0, min(88, i + INDEX[c])) for c in range(16)] for i in range(89)]


def decode(packets: bytes, expect: int | None) -> tuple[bytes, int | None]:
    """166-byte packets to 16-bit samples. Missing packets become silence."""
    out = []
    for o in range(0, len(packets) - PKT + 1, PKT):
        seq, p, i = struct.unpack_from("<HhB", packets, o)
        gap = (seq - expect) & 0xFFFF if expect is not None else 0
        if 0 < gap < 3000:
            out.append(bytes(gap * SAMPLES * 2))
        expect = (seq + 1) & 0xFFFF
        i = min(i, 88)
        pcm = []
        for b in packets[o + 6:o + PKT]:
            c = b & 15
            p += DELTA[i][c]
            p = -32768 if p < -32768 else 32767 if p > 32767 else p
            i = NEXT[i][c]
            pcm.append(p)
            c = b >> 4
            p += DELTA[i][c]
            p = -32768 if p < -32768 else 32767 if p > 32767 else p
            i = NEXT[i][c]
            pcm.append(p)
        out.append(struct.pack(f"<{SAMPLES}h", *pcm))
    return b"".join(out), expect


def made(r: dict, id_: str) -> list[list[str]]:
    """What a recording became: [table, id] each. So it can be moved elsewhere later."""
    return ([["tasks", t["id"]] for t in r["tasks_added"]] + [["events", e["id"]] for e in r["events_added"]]
            + ([["meetings", r["meeting"]["id"]]] if r["meeting"] else []) + ([["notes", id_]] if r.get("note") else []))


class Clips:
    MAX_PART = 2_000_000
    MAX_PARTS = 600                     # about 10 h
    TRIES = 12                          # over about 6 h; then it waits for "Try again" or a restart of the hub

    def __init__(self, store, folder: str, ingest, idle=None):
        """idle: called when no recording is waiting; True when it did something."""
        self.idle = idle
        self.moving = threading.Lock()
        self.store, self.folder, self.ingest = store, folder, ingest
        self.wake = threading.Event()
        os.makedirs(folder, exist_ok=True)
        store.write("UPDATE clips SET tries = 0, next_try = 0 WHERE state = 'waiting'")

    def _dir(self, id_: str) -> str:
        if not re.fullmatch(r"[a-z0-9]{1,40}", id_):
            raise ValueError("bad id")
        return os.path.join(self.folder, id_)

    def parts(self, id_: str) -> list[int]:
        try:
            return sorted(int(f[:-5]) for f in os.listdir(self._dir(id_)) if re.fullmatch(r"\d+\.part", f))
        except FileNotFoundError:
            return []

    def get(self, id_: str) -> dict:
        self._dir(id_)
        r = self.store.read("SELECT * FROM clips WHERE id = ?", id_)
        if not r:
            return {"id": id_, "state": "new", "parts": self.parts(id_)}
        return {**{k: r[k] for k in ("id", "kind", "state", "transcript", "reply", "error")}, "retry": r["tries"] < self.TRIES,
                "to": sorted({t for t, _ in json.loads(r["made"] or "[]")} & {"tasks", "events", "notes"})}

    def put(self, id_: str, n: int, body: bytes) -> None:
        if not 0 <= n < self.MAX_PARTS or not body or len(body) > self.MAX_PART or len(body) % PKT:
            raise ValueError("bad part")
        if self.get(id_)["state"] != "new":
            return                      # announced already: a late repeat
        d = self._dir(id_)
        os.makedirs(d, exist_ok=True)
        with open(f"{d}/{n}.tmp", "wb") as f:
            f.write(body)
        os.replace(f"{d}/{n}.tmp", f"{d}/{n}.part")

    def finish(self, id_: str, info: dict) -> dict:
        """All parts are here: queue it. Doing it again for a stuck recording tries at once."""
        c = self.get(id_)
        if c["state"] == "new":
            want = info.get("parts")
            if not isinstance(want, int) or want < 1 or c["parts"] != list(range(want)):
                raise ValueError("parts are missing")
            self.store.write(
                "INSERT INTO clips (id, kind, started_at, ended_at, state) VALUES (?, ?, ?, ?, 'waiting')",
                id_, info["kind"] if info.get("kind") in ("meeting", "note", "code") else "ptt",
                str(info.get("started_at", "")), str(info.get("ended_at", "")))
        elif c["state"] == "waiting":
            self.store.write("UPDATE clips SET tries = 0, next_try = 0 WHERE id = ?", id_)
        self.wake.set()
        return self.get(id_)

    def delete(self, id_: str) -> None:
        d = self._dir(id_)
        self.store.write("INSERT INTO clips (id, state) VALUES (?, 'deleted') "
                         "ON CONFLICT(id) DO UPDATE SET state = 'deleted', transcript = '', reply = '', error = ''", id_)
        shutil.rmtree(d, ignore_errors=True)

    # ---- the worker ----
    def _wav(self, id_: str) -> str:
        d = self._dir(id_)
        path = f"{d}/audio.wav"
        if not os.path.exists(path):
            expect = None
            with wave.open(path + ".tmp", "wb") as w:
                w.setparams((1, 2, stt.RATE, 0, "NONE", ""))
                for n in self.parts(id_):
                    with open(f"{d}/{n}.part", "rb") as f:
                        pcm, expect = decode(f.read(), expect)
                    w.writeframes(pcm)
            os.replace(path + ".tmp", path)
        return path

    def step(self) -> bool:
        """Works on one waiting recording. False when there is nothing to do now."""
        c = self.store.read("SELECT * FROM clips WHERE state = 'waiting' AND tries < ? AND next_try <= ? "
                            "ORDER BY kind != 'code', started_at LIMIT 1", self.TRIES, time.time())
        if not c:
            return False
        id_ = c["id"]
        try:
            if not c["heard"]:
                if not stt.available():
                    raise stt.NotReady("Speech-to-text is not set up on the hub")
                text = c["transcript"]
                for wav, pos in stt.pieces(self._wav(id_), c["pos"]):
                    text = "\n".join(t for t in (text, stt.transcribe_piece(wav)) if t)
                    self.store.write("UPDATE clips SET transcript = ?, pos = ? WHERE id = ?", text, pos, id_)
                self.store.write("UPDATE clips SET heard = 1, error = '' WHERE id = ?", id_)
                c = self.store.read("SELECT * FROM clips WHERE id = ?", id_)
            if c["state"] != "waiting":
                return True             # deleted on the phone meanwhile
            r = self.ingest(c["transcript"], c["kind"], c["started_at"], c["ended_at"], id_)
            self.store.write("UPDATE clips SET state = 'done', kind = ?, reply = ?, made = ?, error = '' WHERE id = ? AND state = 'waiting'",
                             "note" if r.get("note") else c["kind"], r["reply"], json.dumps(made(r, id_)), id_)
            shutil.rmtree(self._dir(id_), ignore_errors=True)
        except Exception as e:          # keep the recording and try again later
            log.warning("recording %s: %s: %s", id_, type(e).__name__, e)
            known = isinstance(e, (stt.NotReady, RuntimeError))
            self.store.write("UPDATE clips SET tries = tries + 1, next_try = ?, error = ? WHERE id = ?",
                             time.time() + min(3600, 30 * 2 ** c["tries"]),
                             str(e) if known else f"The hub could not finish this ({type(e).__name__})", id_)
        return True

    def run(self) -> None:
        while True:
            self.wake.clear()
            try:
                while self.step() or (self.idle and self.idle()):
                    pass
            except Exception:
                log.exception("recordings")
            self.wake.wait(15)

    def start(self) -> None:
        threading.Thread(target=self.run, daemon=True, name="clips").start()
