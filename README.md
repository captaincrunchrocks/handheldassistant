# Handheld Assistant

A pocket-sized e-ink device for a voice-driven to-do list and calendar.
Hold a button, speak (English, Egyptian Arabic, or both mixed), let go. The
phone turns the speech into tasks and events, then sends them back to the
device, which shows them on the e-ink screen.

**Status: v0.2 restart.** We dropped the earlier Raspberry Pi CM5 standalone
design in favour of a much smaller build tethered to the phone.

## Architecture at a glance

```
 ┌──────────── Device (EE04) ────────────┐        BLE        ┌──────── iPhone app ────────┐
 │ hold KEY0 → record mic → PSRAM buffer │ ───── audio ────► │ speech-to-text (EN/AR/mix) │
 │ ADPCM compress                        │                   │ intent parse → JSON        │
 │ e-ink: Today / Tasks / Calendar       │ ◄── items/diff ── │ store = source of truth    │
 │ local copy in flash (works offline)   │                   │ conflict merge             │
 └───────────────────────────────────────┘                   └────────────────────────────┘
```

## Hardware (v0.2)

| Part | Role |
|---|---|
| Seeed XIAO ePaper Display Board EE04 (XIAO ESP32-S3 Plus, 8 MB PSRAM) | MCU, BLE, battery charger, 3 buttons, e-paper connector |
| Waveshare 2.9" e-Paper raw panel, 296×128, black/white | Screen (24-pin FPC) |
| Adafruit SPH0645LM4H I2S MEMS mic breakout | Microphone |
| 1-cell LiPo, JST 2.0 mm (PH) plug | Battery |

## Docs

- [docs/spec.md](docs/spec.md): requirements, architecture, firmware and app plan
- [docs/bom.md](docs/bom.md): bill of materials
- [docs/wiring.md](docs/wiring.md): EE04 pin map and mic wiring
- `enclosure/`: will be redone for the EE04 once its board outline is confirmed

## Repo layout

```
docs/        specs, BOM, wiring
firmware/    (next) ESP32-S3 firmware
app/         (later) iPhone app
enclosure/   (next) 3D-printed case for the EE04 build
```
