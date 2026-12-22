# Spec v0.3: EE04 phone-tethered build, 5.83" screen, meeting recording

Changes from v0.2:
- The screen is now the 5.83" 648×480 panel, which gives the device more space.
  The device becomes a desk / bag device rather than a pocket one.
- New: record whole meetings, streamed to the phone.
- No new parts are needed.

## 1. Requirements

| # | Requirement | Notes |
|---|---|---|
| R1 | Voice capture by push-to-talk | Hold KEY0 to record, release to send |
| R2 | English, Egyptian Arabic and mixed speech | Transcription runs on the phone, not the device |
| R3 | To-do list: add, complete, list | Spoken and on-device (buttons) |
| R4 | Calendar: add events, show today and upcoming | Its own store; no Google or Apple sync needed |
| R5 | E-ink screen readable across a meeting table | 5.83" 648×480 black/white |
| R6 | Desk / bag size | About 133 × 108 × 15 mm (§6). Was "pocket size" in v0.2 |
| R7 | Lists viewable without the phone | Device keeps a local copy |
| R8 | Battery lasts days in normal use, and a 2 h meeting on top | E-ink + deep sleep; BLE only when needed |
| R9 | Room for later development | ESP32-S3 + 8 MB PSRAM, firmware over the air via the app |
| **R10** | **Record a whole meeting (up to 2 h)** | Audio streams live to the phone; the phone transcribes, then writes notes and action items. Action items become tasks |
| **R11** | **Recording is visible** | A clear "REC" indicator and timer on screen while recording. In many places everyone present must agree to being recorded: tell people first |
| **R12** | **A dropped link loses no audio** | Up to ~8 min is held in PSRAM and sent when the phone reconnects |

Out of scope for v0.3: an on-device LLM, Wi-Fi sync, cloud accounts, reminders that
buzz (no buzzer), and telling speakers apart (diarisation). That last one may come
later on the phone.

## 2. System split

| Job | Where | Why |
|---|---|---|
| Record audio, compress, buffer | Device | Small, deterministic, low power |
| Store meeting audio | iPhone | 1 h ≈ 29 MB; the device has 8 MB PSRAM |
| Speech-to-text | iPhone | Needs a large model; the phone has the compute |
| Meeting notes + action items | iPhone | LLM over the transcript |
| Turn text into actions (add task, add event, complete…) | iPhone | LLM or rule parser; easy to update |
| Date parsing ("next Thursday", "بكرة الصبح") | iPhone, in code | Deterministic; the LLM only labels the phrase |
| Source of truth for data | iPhone | Has the most storage and is backed up |
| Display, browse, tick off | Device | Works without the phone (R7) |

## 3. Device firmware (ESP32-S3)

**Toolchain:** Arduino core for ESP32 3.x (board "XIAO_ESP32S3_PLUS", PSRAM = OPI)
at first. Move to ESP-IDF only if BLE throughput or power needs it.

**Libraries:** GxEPD2 (proven in `T3_display`) or Seeed_GFX2; the ESP32 core's BLE
library; LittleFS.

### States

```
                   tap KEY0, confirm
            ┌──────────────────────────────► MEETING ──(tap KEY0, confirm)──┐
            │                                (stream to phone, backlog      │
            │                                 in PSRAM when out of range)   │
DEEP_SLEEP ─┴(any key)─► AWAKE_IDLE ◄───────────────────────────────────────┘
    ▲                      │   ▲
    │ 60 s idle            │   └──── done ◄─ SENDING ◄─ RECORDING ◄─ hold KEY0
    └──────────────────────┘                (clip → phone)  (release / 30 s cap)
```

KEY0 is both push-to-talk and meeting start/stop. Pressing KEY0 starts recording at
once. A release within 400 ms counts as a **tap**: the clip is thrown away and the
screen asks "Start meeting? Tap again". This stops a meeting being started by
accident, and push-to-talk never loses its first word.

The device stays awake during a meeting. The screen updates once a minute (timer)
with partial refresh.

### Audio

The SPH0645 outputs 18-bit data in a 32-bit I2S slot. Firmware shifts each sample
down and removes the DC offset before converting to 16-bit (`T6_mic`).

| Parameter | Value | Calculation |
|---|---|---|
| Sample rate / depth | 16 kHz, 16-bit mono | What speech models expect |
| Raw rate | 32 KB/s | 16 000 × 2 bytes |
| Codec | IMA-ADPCM, 4:1 | 8 KB/s (64 kbit/s) |
| **Push-to-talk clip** | ≤ 30 s → 240 KB | Sent after release |
| **Meeting stream** | 50 packets/s × 166 bytes = **8.3 KB/s** | Sent live |
| Meeting audio on the phone | 1 h ≈ 29 MB (ADPCM); 115 MB as WAV | 8 KB/s × 3600 s |
| PSRAM backlog | 24 000 packets ≈ 4 MB = **8 min** | Covers walking out of range or a phone hiccup |
| BLE headroom | 8.3 KB/s needed against an estimated 30–80 KB/s available | **Estimate, measure it in bench Stage 10** |

Each packet holds 20 ms of audio. The packet layout is:

```
uint16 seq | int16 predictor | uint8 step_index | uint8 flags | 160 bytes ADPCM (320 samples)
```

Each packet carries its own codec state. A lost packet costs only its own 20 ms
and the phone fills the gap with silence. 166 bytes fits the iPhone's usual ATT MTU
of 185.

### Screens (648×480, landscape)

At 648×480, Adafruit GFX's FreeSans fonts fit about 21 lines of ~70 characters at
9 pt (22 px line height), or about 16 lines of ~55 characters at 12 pt. That's
before a status bar.

1. **Today**: date, the next 4 events, the top 6 tasks, battery and BLE icons
2. **Tasks**: list with a scroll bar; KEY2 ticks the selected task
3. **Calendar**: the next 7 days as a week view
4. **Meeting**: a large "● REC" and timer, the meeting title (if the phone sends one),
   a level bar, BLE status ("live" / "8 s behind" / "out of range: holding 3 min")
5. **After a meeting**: the action items the phone found. Tick to accept them as tasks
6. **Status overlay**: "Listening…", "Sending…", the parsed result as confirmation

Partial refresh for list movement and the meeting timer. A full refresh every N
updates clears ghosting.

### Buttons (EE04 on-board)

| Key | Tap | Hold |
|---|---|---|
| KEY0 (GPIO2) | Start / stop a meeting (asks to confirm) | Push-to-talk |
| KEY1 (GPIO3) | Up / previous screen | Back to Today |
| KEY2 (GPIO5) | Down / next | Tick or select |

### Local storage

LittleFS file `/data.json` holds tasks and events, each with an `id`, `rev` and
`updated_at`. Ticks made on the device are queued and sent at the next connection.
Meeting audio is **not** stored in flash. The 8 MB PSRAM backlog is the only buffer,
and it's lost if the battery dies mid-meeting.

## 4. BLE protocol (draft)

One custom GATT service:

| Characteristic | Direction | Content |
|---|---|---|
| `audio_ctrl` | device → phone (notify) | `{start, mode:"clip"/"meeting", codec:"adpcm", rate:16000}` / `{end, packets}` |
| `audio_data` | device → phone (notify) | 166-byte packets as in §3 |
| `status` | device → phone (notify) | Battery, backlog size, recording time |
| `ctrl` | phone → device (write) | `start` / `stop` a meeting from the app |
| `result` | phone → device (write) | Transcript + parsed action for the confirmation screen; meeting action items |
| `sync` | both ways | Item diffs since the last `rev`; the phone wins on conflict, except device ticks, which win |
| `time` | phone → device | Unix time + time zone at every connection (the device has no RTC battery) |
| `ota` | phone → device | Firmware image, later |

`T9_meeting` already implements `audio_data`, `status` and `ctrl` in a simple form.

## 5. iPhone app (later phase)

- SwiftUI, CoreBluetooth.
- **Background:** the app needs the `bluetooth-central` background mode, so the
  stream keeps arriving with the phone locked in a pocket. Measure this over a full
  hour (open question 6).
- **Meeting:**
  - write the stream to a file as it arrives;
  - transcribe in chunks during the meeting, or all at once after it;
  - an LLM pass produces a summary, decisions and action items;
  - accepted action items become tasks and are synced to the device.
- **Speech-to-text:** test Whisper-family on-device models (e.g. WhisperKit) against
  Apple's built-in recogniser on real mixed EN/Egyptian-Arabic clips before
  choosing. Include a recording at meeting distance (1–2 m). Mixed speech at a
  distance is the hard case. Decide from measured accuracy, not claims.
- **Intent parsing:** small on-device LLM with a fixed JSON schema
  (`add_task`, `complete_task`, `add_event`, `query`), with a rule-based fallback.
- Stores the data and shows the same lists in the app.

## 6. Size budget

| Item | Size (mm) |
|---|---|
| 5.83" panel | 125.40 × 99.50 × 1.18 (viewing area 119.2 × 88.3) |
| EE04 board | 41.2 × 80.0, no mounting holes (from Seeed's KiCad file) |
| Estimated case | **~133 × 108 × 15**: the panel plus 2 mm walls and a small bezel. The board, mic and battery sit behind the panel, so the panel sets the outline |

That's about the size of a passport or a small paperback. Enclosure v0.2
(51 × 91 mm) was for the 2.9" panel and is now obsolete. Enclosure v0.3 comes after
the bench tests, using the real panel and FPC measurements.

## 7. Milestones

| # | Milestone | Done when |
|---|---|---|
| M1 | Bring-up | Panel shows "hello", keys work, battery voltage reads |
| M2 | Audio | 10 s clip recorded to PSRAM and dumped over USB; it plays back clean |
| M3 | UI | Today / Tasks / Calendar / Meeting screens from a hard-coded JSON |
| M4 | BLE | Clip sent to a laptop script; time sync works |
| **M4b** | **Meeting stream** | 1 h streamed to the Pi / laptop with < 0.1 % packets lost, including one walk out of range and back |
| M5 | Phone pipeline | Spoken sentence → task appears on the device |
| M6 | Meeting pipeline | 1 h meeting → transcript, notes and action items on the phone; items appear on the device |
| M7 | Enclosure v0.3 | Printed, fits, buttons work |
| M8 | Power | Measured sleep, idle and streaming current; battery life calculated |

## 8. Open questions

1. ~~Which EE04 pins are free for the mic?~~ Answered from the KiCad files: GPIO8
   (D9), GPIO41 and GPIO42 (via J4). No rework: the mic's data goes to GPIO8, and
   the ESP32 drives C64/C65 on GPIO41/42 (see wiring.md). Removing them is the
   fallback if audio is poor.
2. Which driver chip is in this 5.83" panel: EK79655/GD7965 (`T3` PANEL 5) or
   UC8179 (PANEL 6)? `T3_display` answers this.
3. EE04 sleep current with the battery switch on: measure it.
4. The PMIC's I2C isn't wired to the XIAO, so the firmware can't see "charging".
   Detect USB power another way (e.g. USB CDC connected), or live without it.
5. How well does one SPH0645 in a case pick up voices across a table (1–2 m)?
   Bench Stage 10 records this. If it's poor, a second mic or a better port
   design is a v0.4 question.
6. Does iOS keep a BLE stream going for an hour with the app in the background and
   the phone locked? Test once the app exists.
7. Current draw while streaming (estimated tens of mA; not measured). This sets the
   battery size for R8.
