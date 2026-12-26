"""Speech to text for a WAV file of any length (16 kHz mono, 16 bit).

Two ways, chosen by what is set up on the hub:

  STT_KEY set              an online service with OpenAI's /audio/transcriptions format. Default:
                           OpenAI gpt-transcribe, which takes several language hints at once.
                           STT_URL and STT_MODEL choose another service, for example
                           https://api.groq.com/openai/v1 and whisper-large-v3.
  faster-whisper installed runs on this computer (64-bit only, so not on 32-bit Raspberry Pi OS).

With STT_KEY the recordings leave the house: they go to that service.
"""
from __future__ import annotations

import array
import io
import os
import wave

try:
    import httpx
except ImportError:                     # newer releases of the MCP library bring it under this name
    import httpx2 as httpx

RATE = 16000
PIECE = 600 * RATE                      # 10 min = 19 MB; services take 25 MB at most
LANGS = os.environ.get("STT_LANGUAGES", "ar,en").split(",")
PROMPT = ("Personal voice notes and meetings. The speakers mix Egyptian Arabic and English in one sentence. "
          "Write Arabic words in Arabic script and English words in Latin script. Do not translate.")
_model = None


class NotReady(Exception):
    """No speech-to-text is set up."""


def available() -> bool:
    if os.environ.get("STT_KEY"):
        return True
    try:
        import faster_whisper  # noqa: F401
        return True
    except ImportError:
        return False


def pieces(path: str, start: int = 0):
    """Yields (WAV bytes, position after it). Long audio is cut at the quietest moment of the
    last 30 s of each piece, so words stay whole."""
    with wave.open(path) as w:
        total = w.getnframes()
        while start < total:
            w.setpos(start)
            a = array.array("h", w.readframes(PIECE))
            if start + len(a) < total:
                win = RATE // 5
                a = a[:min(range(len(a) - 30 * RATE, len(a) - win, win),
                           key=lambda i: sum(map(abs, a[i:i + win:4]))) + win // 2]
            out = io.BytesIO()
            with wave.open(out, "wb") as o:
                o.setparams((1, 2, RATE, 0, "NONE", ""))
                o.writeframes(a.tobytes())
            start += len(a)
            yield out.getvalue(), start


def transcribe_piece(wav: bytes) -> str:
    global _model
    key = os.environ.get("STT_KEY", "")
    if key:
        url = os.environ.get("STT_URL", "https://api.openai.com/v1").rstrip("/") + "/audio/transcriptions"
        model = os.environ.get("STT_MODEL", "gpt-transcribe")
        data = {"model": model, "prompt": PROMPT, "response_format": "json"}
        if model.startswith("gpt-transcribe"):
            data["languages[]"] = LANGS
        r = httpx.post(url, headers={"Authorization": f"Bearer {key}"}, data=data,
                       files={"file": ("audio.wav", wav, "audio/wav")}, timeout=300)
        if r.status_code != 200:        # the answer's text can repeat part of the key, so only the number
            hint = {401: ": the key was refused", 403: ": the key was refused",
                    429: ": no credit left, or too many requests"}.get(r.status_code, "")
            raise RuntimeError(f"Speech-to-text answered {r.status_code}{hint}")
        return r.json().get("text", "").strip()
    if not available():
        raise NotReady("Speech-to-text is not set up on the hub")
    from faster_whisper import WhisperModel
    if _model is None:
        _model = WhisperModel(os.environ.get("HUB_WHISPER", "small"), compute_type="int8")
    segments, _info = _model.transcribe(io.BytesIO(wav), language=None, vad_filter=True)
    return " ".join(s.text.strip() for s in segments).strip()


def transcribe(path: str) -> str:
    return "\n".join(t for t in (transcribe_piece(w) for w, _ in pieces(path)) if t)
