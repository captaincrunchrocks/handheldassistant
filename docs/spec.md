# Spec v0.2: EE04 phone-tethered build

## 1. Requirements

| # | Requirement | Notes |
|---|---|---|
| R1 | Voice capture by push-to-talk | Hold a button to record, release to send |
| R2 | English, Egyptian Arabic and mixed speech | Transcription runs on the phone, not the device |
| R3 | To-do list: add, complete, list | Spoken and on-device (buttons) |
| R4 | Calendar: add events, show today and upcoming | Its own store; no Google or Apple sync needed |
| R5 | E-ink screen readable at a glance | 2.9" 296×128 black/white |
| R6 | Pocket size, close to a cigarette pack | Target ≤ 90 × 55 × 18 mm (see §6) |
| R7 | Lists viewable without the phone | Device keeps a local copy |
| R8 | Battery lasts days, not hours | E-ink + deep sleep; BLE only when needed |
| R9 | Room for later development | ESP32-S3 + 8 MB PSRAM, firmware over the air via the app |

Out of scope for v0.2: an on-device LLM, Wi-Fi sync, cloud accounts, reminders that
buzz (no buzzer yet).

## 2. System split

| Job | Where | Why |
|---|---|---|
| Record audio, buffer, compress | Device | Small, deterministic, low power |
| Speech-to-text | iPhone | Needs a large model; the phone has the compute |
| Turn text into actions (add task, add event, complete…) | iPhone | LLM or rule parser; easy to update |
| Date parsing ("next Thursday", "بكرة الصبح") | iPhone, in code | Deterministic; the LLM only labels the phrase |
| Source of truth for data | iPhone | Has the most storage and is backed up |
| Display, browse, tick off | Device | Works without the phone (R7) |

## 3. Device firmware (ESP32-S3)

**Toolchain:** Arduino core for ESP32 (board "XIAO ESP32S3 Plus", PSRAM enabled) at
first; move to ESP-IDF only if BLE throughput or power needs it.

**Libraries:** Seeed_GFX2 (the EE04's official display library) or GxEPD2 as a
fallback; NimBLE-Arduino; LittleFS.

### States

```
DEEP_SLEEP ──(any key)──► AWAKE_IDLE ──(hold KEY0)──► RECORDING
    ▲                        │   ▲                       │ release / 30 s cap
    │ 60 s idle              │   └──── done ◄─ SENDING ◄─┘
    └────────────────────────┘          (BLE: audio → phone, then wait for result)
```

### Audio

| Parameter | Value | Calculation |
|---|---|---|
| Sample rate / depth | 16 kHz, 16-bit mono | What speech models expect |
| Raw rate | 32 KB/s | 16 000 × 2 bytes |
| Max clip | 30 s | Product decision |
| Raw buffer | 960 KB | 30 × 32 KB, in PSRAM (8 MB available) |
| After IMA-ADPCM (4:1) | 240 KB | 960 / 4 |
| BLE transfer time | ~3–8 s for 30 s of speech | Assumes 30–80 KB/s of real throughput, with 2M PHY and large MTU. **Estimate, measure it.** |

The SPH0645 outputs 18-bit data in a 32-bit I2S slot. Firmware shifts each sample
down and removes the DC offset before converting to 16-bit.

### Screens (296×128)

1. **Today**: date, next 2 events, top 3 tasks, battery and BLE icons
2. **Tasks**: scrolling list, KEY2 ticks the selected task
3. **Calendar**: next 7 days
4. **Status overlay**: "Listening…", "Sending…", the parsed result as confirmation

Partial refresh for list movement; full refresh every N updates to clear ghosting.

### Buttons (EE04 on-board)

| Key | Short press | Long press |
|---|---|---|
| KEY0 (GPIO2) | — | Hold to talk |
| KEY1 (GPIO3) | Up / previous screen | Back to Today |
| KEY2 (GPIO5) | Down / next | Tick or select |

The case extends these with plungers, so no extra buttons are needed in v0.2.

### Local storage

LittleFS file `/data.json` holds tasks and events, each with an `id`, `rev` and
`updated_at`. Ticks made on the device are queued and sent at the next connection.

## 4. BLE protocol (draft)

One custom GATT service:

| Characteristic | Direction | Content |
|---|---|---|
| `audio_ctrl` | device → phone (notify) | `{start, codec:"adpcm", rate:16000, len}` / `{end, crc32}` |
| `audio_data` | device → phone (notify) | 244-byte chunks (MTU 247), with a sequence number |
| `result` | phone → device (write) | Transcript + parsed action for the confirmation screen |
| `sync` | both ways | Item diffs since the last `rev`; the phone wins on conflict, except device ticks, which win |
| `time` | phone → device | Unix time + time zone at every connection (the device has no RTC battery) |
| `ota` | phone → device | Firmware image, later |

## 5. iPhone app (later phase)

- SwiftUI, CoreBluetooth.
- **Speech-to-text:** test Whisper-family on-device models (e.g. WhisperKit) against
  Apple's built-in recogniser on real mixed EN/Egyptian-Arabic clips before choosing.
  Mixed speech is the hard case. Decide from measured accuracy, not claims.
- **Intent parsing:** small on-device LLM with a fixed JSON schema
  (`add_task`, `complete_task`, `add_event`, `query`), with a rule-based fallback.
- Stores the data and shows the same lists in the app.

## 6. Size budget

The EE04 board is 41.2 × 80.0 mm (from Seeed's KiCad file) and has no mounting
holes. The panel is 79.0 × 36.7 × 1.05 mm. Enclosure v0.2 is **51.1 × 91.3 × 14.6 mm**,
or 54.9 × 95.1 × 17.6 mm with the TPU bumper; see `enclosure/README.md`.
Component heights and the battery are still estimates.

## 7. Milestones

| # | Milestone | Done when |
|---|---|---|
| M1 | Bring-up | Panel shows "hello", keys work, battery voltage reads |
| M2 | Audio | 10 s clip recorded to PSRAM and dumped over USB; it plays back clean |
| M3 | UI | Today / Tasks / Calendar screens from a hard-coded JSON |
| M4 | BLE | Clip sent to a test phone app or laptop script; time sync works |
| M5 | Phone pipeline | Spoken sentence → task appears on the device |
| M6 | Enclosure v0.2 | Printed, fits, buttons work |
| M7 | Power | Measured sleep and active current; battery life calculated |

## 8. Open questions

1. ~~Which EE04 pins are free for the mic?~~ Answered from the KiCad files: GPIO8
   (D9), GPIO41 and GPIO42 (via J4). C64 and C65 must be removed (see wiring.md).
2. Does Seeed_GFX2 drive the Waveshare 2.9" raw panel, or is GxEPD2 needed?
   The answer depends on the panel's driver IC revision.
3. EE04 sleep current with the battery switch on: measure it.
4. The PMIC's I2C isn't wired to the XIAO, so the firmware can't see "charging".
   Detect USB power another way (e.g. USB CDC connected), or live without it.
