# Handheld Assistant

A 5.83" e-ink device for a voice-driven to-do list and calendar, which can also
record whole meetings. Hold a button, speak (English, Egyptian Arabic, or both
mixed), let go. The phone turns the speech into tasks and events, then sends them
back to the device, which shows them on the e-ink screen. In meeting mode, the
device streams audio to the phone, which writes up notes and action items.

**Status: v0.3.** A phone-tethered EE04 build, using only parts already bought.
The screen is now the 5.83" 648×480 panel (v0.2 used a 2.9"), which makes it a
desk / bag device. Bench bring-up comes next, then enclosure v0.3.

## Architecture at a glance

```
 ┌──────────── Device (EE04) ────────────┐        BLE        ┌──────── iPhone app ────────┐
 │ hold KEY0 → record mic → PSRAM buffer │ ───── audio ────► │ speech-to-text (EN/AR/mix) │
 │ meeting: stream 8 KB/s, 8 min backlog │                   │ meeting notes, action items│
 │ ADPCM compress                        │                   │ intent parse → JSON        │
 │ e-ink: Today / Tasks / Calendar       │ ◄── items/diff ── │ store = source of truth    │
 │ local copy in flash (works offline)   │                   │ conflict merge             │
 └───────────────────────────────────────┘                   └────────────────────────────┘
```

## Hardware (v0.3)

| Part | Role |
|---|---|
| Seeed XIAO ePaper Display Board EE04 (XIAO ESP32-S3 Plus, 8 MB PSRAM) | MCU, BLE, battery charger, 3 buttons, e-paper connector |
| Waveshare 5.83" e-Paper raw panel, 648×480, black/white | Screen (24-pin FPC) |
| Adafruit SPH0645LM4H I2S MEMS mic breakout | Microphone |
| 1-cell LiPo, JST 2.0 mm (PH) plug | Battery (bought later) |

## Docs

- [docs/spec.md](docs/spec.md): requirements, architecture, firmware and app plan
- [docs/bom.md](docs/bom.md): bill of materials
- [docs/wiring.md](docs/wiring.md): EE04 pin map and mic wiring
- [docs/bench-test.md](docs/bench-test.md): step-by-step bench bring-up, with test sketches in `firmware/bench/`
- [enclosure/](enclosure/README.md): case v0.2 for the old 2.9" panel (obsolete);
  v0.3 for the 5.83" comes after the bench tests

## Repo layout

```
docs/        specs, BOM, wiring
firmware/    bench/ test sketches T1-T9; main firmware next
tools/       rec_to_wav.py (mic test clips), meeting_recv.py (meeting stream receiver)
app/         (later) iPhone app
enclosure/   3D-printed case (OpenSCAD + STL)
```
