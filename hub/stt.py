"""Optional speech-to-text on the hub (Pi 4B or a PC), for when the phone sends audio
instead of text. Uses faster-whisper if it is installed:

    pip install faster-whisper

Model size is a trade-off on a Pi 4B: "base" is usable for short clips; "small"
is noticeably better on mixed Arabic/English but slow on a Pi. Measure on your own
clips (bench Stage 16) before choosing. The iPhone can also transcribe on-device and
send text, which skips this file entirely.
"""
from __future__ import annotations

import os

_model = None


def available() -> bool:
    try:
        import faster_whisper  # noqa: F401
        return True
    except ImportError:
        return False


def transcribe(wav_path: str) -> str:
    global _model
    from faster_whisper import WhisperModel
    if _model is None:
        _model = WhisperModel(os.environ.get("HUB_WHISPER", "base"), compute_type="int8")
    # language=None lets Whisper detect per file; mixed speech usually comes out as
    # Arabic script with English words in Latin script.
    segments, _info = _model.transcribe(wav_path, language=None, vad_filter=True)
    return " ".join(s.text.strip() for s in segments).strip()
