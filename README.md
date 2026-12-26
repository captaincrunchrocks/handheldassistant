# Handheld Assistant

A voice-driven to-do list and calendar on a 5.83" e-ink screen, with whole-meeting
recording, shared with Claude.

You hold the button on a small **remote** and speak (English, Egyptian Arabic, or
both mixed). The remote sends the audio over Bluetooth to the **display**, which
passes it on to the phone. Claude turns it into tasks and events on your **hub**,
and the display shows today's list. Tap the remote's button to record a whole
meeting instead: you get the notes, the decisions and the action items. Claude can
read the same data in a chat through a connector, and pin things to the screen.

![display and remote, black PLA renders](enclosure/previews/hero.png)

**Status: v0.5.** Final install, then no PC: [docs/off-bench.md](docs/off-bench.md).
- **Display:** bench Stages 1–4 have passed on the EE04.
- **Remote:** bench Stages 11–13 have passed.
- **Hub:** runs offline tests; real extraction is the next step (Stage 15).
- **Phone page** (`web/`): opened in the Bluefy browser on the iPhone; passes its tests
  against a pretend display, not yet tried on a phone. See below.
- **Native iPhone app** (`app/`): builds, but needs signing to install, so the page is used instead.
- **Cases:** drafts, not yet printed.

## Architecture

```
 Remote ──BLE──► Display (EE04) ──BLE──► iPhone app ──HTTPS──► Hub (Pi 4B) ◄──MCP── Claude
 button, mic     relay, e-ink            STT, sync             tasks, events,
 650 mAh cell    Today + REC             screen push           meetings, pins
```

On the bench, the Pi runs `tools/meeting_recv.py` and `tools/screen_push.py` in
place of the app.

## Phone page

`web/` is a plain web page that does the phone's job: tasks, events and the pinned note,
recordings, the e-ink screen, and software updates for both devices.

1. Once: repo Settings → Pages → Deploy from a branch → `gh-pages`, `/ (root)`.
   `.github/workflows/web.yml` fills that branch with the page and the newest firmware.
2. On the iPhone, install Bluefy from the App Store and open
   `https://captaincrunchrocks.github.io/handheldassistant/` in it.
3. Tap **Connect display** and pick `HA-Meeting`.

The page must stay open with the screen on; iOS stops it in the background. Audio, tasks
and the hub token are stored only in Bluefy on that phone, so clearing Bluefy's website data deletes them.
Without a hub there is no speech-to-text. A hub needs an https:// address, and
`HUB_WEB_ORIGIN` if the page moves to another address.

Test it with `node tests/web/test_web.cjs` (needs Playwright), and the display's drawing with
`python3 tests/screen/test_screen.py`.

## Hardware

| Device | Parts |
|---|---|
| Display | Seeed EE04 (XIAO ESP32-S3 Plus, 8 MB PSRAM), Waveshare 5.83" 648×480 B/W panel, LiPo later |
| Remote | ESP32-S3-1N16R8 dev board, Adafruit SPH0645 I2S mic, 12 mm button, 6-pad TP4056 + 650 mAh pouch cell |
| Hub | Raspberry Pi 4B |

## Docs

- [docs/spec.md](docs/spec.md): requirements, architecture, BLE and screen protocols, hub + Claude connector
- [docs/bom.md](docs/bom.md): bill of materials
- [docs/wiring.md](docs/wiring.md): EE04 pin map, remote wiring
- [docs/bench-test.md](docs/bench-test.md): step-by-step bench bring-up (Stages 0–17)
- [enclosure/](enclosure/README.md): v0.4 cases for both devices + stand, black PLA
- [hub/](hub/README.md): the Pi hub and the Claude connector
- [app/](app/README.md): the iPhone app (draft)

## Repo layout

```
docs/        spec, BOM, wiring, bench manual
firmware/    bench/ test sketches: T1–T9 (display), T10_relay (display), R1_remote (remote)
tools/       rec_to_wav.py, meeting_recv.py (audio receiver), screen_push.py (Today screen)
hub/         Python hub: SQLite store, Claude extraction, REST + MCP connector
app/         iPhone app (SwiftUI, draft)
enclosure/   OpenSCAD sources, STLs, renders (archive_v0.2/ = old 2.9" case)
```
