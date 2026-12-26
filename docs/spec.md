# Spec v0.4: display + remote + phone/hub, shared with Claude

Changes from v0.3:
- **A separate remote** (ESP32-S3 dev board, SPH0645 mic, one big button, its own battery).
  You talk into the remote, not at the screen, and the two can sit apart. The mic
  leaves the EE04, so **nothing is soldered on the XIAO / EE04**.
- The EE04 becomes the **display and relay**: Bluetooth central to the remote,
  peripheral to the phone.
- **A hub on the Pi 4B** stores tasks, events and meetings, runs the Claude
  extraction, and is a **Claude connector** (MCP). What you say on the remote can be
  read in a Claude chat, and what Claude adds or pins shows on the screen.
- A draft **iPhone app** (`app/`).

## 1. Requirements

| # | Requirement | Notes |
|---|---|---|
| R1 | Voice capture by push-to-talk | **Hold the remote's button** (> 400 ms) to talk, release to send. 30 s cap |
| R2 | English, Egyptian Arabic and mixed speech | Transcription on the phone or the hub, never on the remote |
| R3 | To-do list: add, complete, list | Spoken, in the app, or from a Claude chat |
| R4 | Calendar: add events, show today and upcoming | Its own store; no Google or Apple sync |
| R5 | E-ink screen readable across a meeting table | 5.83" 648×480 black/white |
| R6 | Desk / bag size | Display 133 × 107 × 15 mm; remote 86 × 44 × 33 mm |
| R7 | Lists viewable without the phone | The display keeps the last Today screen (e-ink holds it unpowered) |
| R8 | Battery: days for the display, a long meeting for the remote | one 650 mAh pouch cell in the remote; LiPo for the display later |
| R9 | Room for later development | Both boards are ESP32-S3 with 8 MB PSRAM |
| R10 | Record a whole meeting (up to 2 h) | **Tap** the remote's button (or use the app) to start/stop |
| R11 | Recording is visible | Red LED on the remote, **REC mm:ss** on the display. Tell people first: in many places everyone must agree to being recorded |
| R12 | A dropped link loses no audio | ~8 min of backlog on the remote *and* on the display, so either link can drop |
| **R13** | **Shared with Claude** | Claude can read and change tasks, events and meetings, and pin a note to the screen (MCP connector on the hub) |

Out of scope for v0.4: an on-device LLM, Google/Apple calendar sync, speaker
separation (diarisation).

## 2. System split

```
 Remote                    Display (EE04)              iPhone app                 Hub (Pi 4B)
 ─────────────────         ──────────────────          ──────────────────         ────────────────────
 button + mic              central to the remote       records clips/meetings     SQLite: tasks, events,
 ADPCM, 8 min ring  ─BLE─► 8 min relay ring    ─BLE─►  on-device STT (opt.) ─HTTPS─► meetings, pins
 LED green = talk   ◄───── status strip, REC   ◄─────  syncs with the hub   ◄─────  Claude extraction
     red   = meeting start/ Today screen        screen  pushes Today screen         MCP connector ◄── Claude
                    stop                        text
```

On the bench, `tools/meeting_recv.py` and `tools/screen_push.py` on the Pi stand
in for the app.

| Job | Where | Why |
|---|---|---|
| Button, mic, compress, buffer | Remote | Small, deterministic; works away from the screen |
| Show status, Today screen, REC timer | Display | E-ink holds the image with no power |
| Relay audio, hold a backlog if the phone is away | Display | The remote only needs to reach the display |
| Store meeting audio | Phone (or hub) | 1 h ≈ 29 MB ADPCM |
| Speech-to-text | Hub, through an online service (`hub/stt.py`) | A 32-bit Pi 4 can't run a good enough model; Stage 16 measures the accuracy |
| Turn text into tasks / events / meeting notes | Hub, one Claude call | Mixed language, relative dates, decisions and action items |
| Source of truth for data | **Hub** | The phone, the screen and Claude all read and write the same store |
| Date resolution ("بكرة الساعة خمسة") | Claude, in the hub's time zone (`HUB_TZ`) | The prompt gives today's date and the zone |

## 3. Remote firmware (`R1_remote`)

**Board:** ESP32S3 Dev Module, 16 MB flash, OPI PSRAM, Arduino core 3.x.

| Pin | Use |
|---|---|
| GPIO4 / 5 / 6 | SPH0645 BCLK / LRCL / DOUT |
| GPIO7 | Button to GND (internal pull-up) |
| GPIO48 | RGB LED (`RGB_BUILTIN`) |

**Button:** pressing starts recording at once, so push-to-talk never loses its first
word. Then:
- **Held past 400 ms:** push-to-talk. The clip is announced (`start mode=ptt`) and
  sent; it ends on release or at 30 s. LED green.
- **Released before 400 ms:** a tap. The audio is thrown away and a meeting starts
  (`start mode=meeting`). LED red. Another tap stops it.

**BLE peripheral "HA-Talk"**, service `7a1e0101-4d2b-4c1e-9b8a-6a5f00c0ffee`:

| Characteristic | Dir | Content |
|---|---|---|
| `…0102` audio | notify | 166-byte packets (§ 5) |
| `…0103` status | notify | Text: `start mode=…`, `stop mode=… dur=…`, and every 2 s `rec t=… rms=… backlog=… sent=… lost_full=… heap=…` |
| `…0104` ctrl | write | `start` / `stop` a meeting (from the app) |

## 4. Display firmware (`T10_relay` now, main firmware later)

**Board:** XIAO_ESP32S3_PLUS, OPI PSRAM. Panel driver per bench Stage 4
(`#define PANEL 5` or `6`).

- **Central** to HA-Talk: scans for 3 s every 5 s until linked; subscribes to audio
  and status.
- **Peripheral "HA-Meeting"** to the phone, service
  `7a1e0001-4d2b-4c1e-9b8a-6a5f00c0ffee` (the same UUIDs as `T9_meeting`, so
  `meeting_recv.py` works unchanged):

| Characteristic | Dir | Content |
|---|---|---|
| `…0002` audio | notify | Remote packets, passed on unchanged through an 8 min PSRAM ring |
| `…0003` status | notify | Remote status lines, plus the relay's own |
| `…0004` ctrl | write | `start` / `stop`: forwarded to the remote |
| **`…0005` screen** | write | Today screen text, chunked (below) |

One phone connection at a time.

**SCREEN protocol.** UTF-8 text sent in writes of up to 180 bytes. Each write starts
with one flag byte: `1` first, `0` middle, `2` last, `3` only (first and last). One
line per item:

```
N <yyyy-mm-ddThh:mm>        local time now; first line
P <text>                    pinned note, shown on top (from the app or Claude)
V <start> <end or -> <title>  event; a date without a time is all day (sent for 7 days)
M <count>                   open tasks in all
T <title>                   open task ("! " in front = high priority; optional tab + due label), up to 36
S <when><tab><text>         latest notes, newest first, up to 12, 500 characters each
```

The display has three sections (`calendar.h`): the calendar (three days from 9:00 to 21:00, then the
three after), the tasks and the latest notes, each on as many pages as it needs. All-day
and earlier events go above the hours, later ones below. It keeps time itself and moves on at
midnight. `text.h` joins Arabic letters and puts mixed lines in the right order. The bottom 42 px
is its own strip (links, "Listening…", "REC mm:ss"). The older lines `D <date>` and
`E <time> <title>` still work and show as a plain list. `tests/screen` draws all this on a PC.

**KEY0** (marked KEY1) shows the next page of the same section, and after its last page the first
again. It also confirms a display update. **KEY1** (marked KEY2) goes to the next section: calendar,
tasks, notes. The phone can write `page 0` (calendar), `page 1` (tasks), `page 2` (notes) or `page`
(ask) to ctrl; the display answers `page 0|1|2` on status. KEY2 (marked KEY3) locks the screen. A meeting is
started and stopped with the remote or the app.

**Screen lock.** Off until the phone sets a code. The display then locks after 5 minutes without a key or
the remote, with KEY2 (marked KEY3), and after every restart, and shows a picture from the phone or a
padlock. While it is locked the keys do nothing, and the phone sends hold-to-talk recordings to the hub as
kind `code`: the hub only turns them into text, the phone compares that with its code, and then writes
`lock open` or `lock no`. Other words said to a locked display are kept on the phone but not used as a
command. Meetings can still be recorded. The phone page can always unlock it, for when there is no signal.

| ctrl | Meaning |
|---|---|
| `lock set` / `lock off` | switch the lock on or off, kept through a restart |
| `lock now` / `lock open` | lock, unlock |
| `lock no` / `lock net` | show "Wrong code" / "No signal" |

The display answers `lock <locked> <on> <has picture>` on status, and also after `page`. A picture goes to
the screen characteristic with 4 added to each first byte: `P1`, width, height (16-bit, low byte first, at
most 624 x 420), then rows of 1 bit per dot, 1 = black. It answers `lockpic ok` or `lockpic failed`.

What it is not: the code is checked, not the voice, and anyone who hears the code can use it. Bluetooth
writes are not authenticated and the texts are not encrypted on the board. It keeps passers-by from reading
the screen; it does not protect against someone determined.

## 5. Audio

| Parameter | Value | Calculation |
|---|---|---|
| Sample rate / depth | 16 kHz, 16-bit mono | What speech models expect |
| Codec | IMA-ADPCM, 4:1 | 8 KB/s |
| Packet | 166 bytes = 20 ms | `uint16 seq · int16 pred · uint8 index · uint8 flags · 160 B ADPCM` |
| flags | bit0 = sent late (from a backlog), bit1 = push-to-talk clip | |
| Rate | 50 packets/s = **8.3 KB/s** | Headroom is measured in bench Stage 13 |
| Backlog | 24 000 packets ≈ 4 MB = **8 min**, on each board | |
| Push-to-talk clip | ≤ 30 s → ≤ 240 KB | |
| Meeting | 1 h ≈ 29 MB ADPCM, 115 MB as WAV | 8 KB/s × 3600 s |

Each packet carries its own codec state, so a lost packet costs only its 20 ms and
the receiver fills it with silence. 166 bytes + 3 fits the iPhone's usual ATT MTU
of 185.

## 6. Hub on the Pi (`hub/`) and the Claude connector

Python, one process (`python app.py`, port 8787). Setup in `hub/README.md`.

- **Store:** SQLite. Every change bumps a revision; deletes leave tombstones, so the
  phone syncs with `GET /api/sync?since=<rev>`.
- **REST** (bearer `HUB_TOKEN`), for the app and the Pi tools: `/api/sync`,
  `/api/screen`, `POST /api/{tasks,events,pins}`, `PATCH`/`DELETE
  /api/{table}/{id}`, `POST /api/transcript` (text), `POST /api/audio` (WAV, when
  the hub transcribes), `/api/clips/{id}` (recordings from the phone page, in parts, see `hub/clips.py`), `POST /api/meetings/{id}/items/{n}` (accept or undo an
  action item).
- **Extraction:** one Claude call per clip or meeting, with structured JSON output:
  `add_tasks`, `complete_task_ids`, `add_events`, `meeting {title, summary,
  decisions, action_items}` and a one-line `reply` for the e-ink. A meeting's action
  items are stored as suggestions and become tasks only when accepted. Titles stay in the language
  spoken.
- **MCP connector** at `/mcp` (Streamable HTTP, bearer key `HUB_MCP_SECRET`), 16 tools:
  - read: `list_tasks`, `list_events`, `list_meetings`, `get_meeting`, `search`,
    `get_screen`
  - write: `add_task`, `update_task`, `complete_task`, `add_event`,
    `update_event`, `pin_to_screen`, `accept_action_item`
  - delete: `delete_task`, `delete_event`, `unpin`

  Added in claude.ai as a custom connector, *"what did we decide in this morning's
  meeting?"* reads the hub, and *"pin 'leave by 4' to my screen"* shows on the
  e-ink at the next sync.
- **Reaching it:** claude.ai connects from the internet, so the hub needs public
  HTTPS. `hub/install.sh` sets up Tailscale Funnel. Claude sends the key in a header, stored
  in the connector as an "API key".

## 7. iPhone app (`app/`, draft)

SwiftUI + CoreBluetooth. Not yet compiled: there's no Xcode in this environment.

- Connects to **HA-Meeting**, with state restoration so iOS can relaunch it for
  Bluetooth events in the background.
- Push-to-talk clips are decoded to WAV and transcribed on the phone (Apple Speech,
  ar-EG, on-device where supported). The text goes to `/api/transcript`.
- A push-to-talk clip that starts with "note" or "ملاحظة" is stored as it was said (`notes` table). It never goes to
  Claude, and the connector has no tool for notes. Notes can also be typed on the phone page.
- Meetings (or every clip, in "hub STT" mode): the WAV is uploaded to `/api/audio`.
- Syncs with the hub every 30 s. It pushes the Today screen only when its text
  changes, because each push is an e-ink refresh.
- Tabs: Today, Meetings, Device.

## 8. Open questions

1. Egyptian Arabic and mixed speech accuracy: the online service in `hub/stt.py`,
   near and at 1–2 m. **Bench Stage 16.**
2. Arabic on the e-ink: done in 0.5.0 (`text.h`); check it on the real panel.
3. Speech-to-text: built with an online service, not yet tried with a real key, and accuracy on mixed Egyptian
   Arabic and English is unmeasured. Turning text into
   tasks needs a Claude Console account (paid API). Until then the hub shares tasks, events and pins only.
4. iOS background: does a one-hour stream keep arriving with the phone locked? Test
   once the app runs on a phone.
5. The remote's regulator: low-dropout or AMS1117? **Bench Stages 11 and 14.**
6. The remote's charge current: is it about 0.3 A after the resistor change?
   **Bench Stage 14.**
7. Mic pickup through the remote's grille at 1–2 m (Stage 13b).
8. Display battery size and current draw (Stages 5 and 9, when the LiPo is bought).
9. Display driver chip: **PANEL 5** (confirmed by the user on their panel).

## 9. Milestones

| # | Milestone | Done when |
|---|---|---|
| M1 | Display bring-up | ✅ Stages 1–4 passed |
| M2 | Remote bring-up | Stages 11–12: button, LED, clean audio |
| M3 | Relay | Stage 13: push-to-talk + 1 h meeting through the display, < 0.1 % lost |
| M4 | Hub | Stage 15: a spoken sentence becomes a task on the hub |
| M5 | Claude | Stage 17: a pin from a Claude chat shows on the e-ink |
| M6 | STT choice | Stage 16 numbers recorded, engine chosen |
| M7 | App on a phone | Replaces the Pi scripts for one day of real use |
| M8 | Cases | Both printed, parts fit, buttons work |
| M9 | Power | Remote: 1 h meeting on the 650 mAh cell measured; display: LiPo life measured |

## Firmware updates

Change the number in `VERSION` and commit. `.github/workflows/release.yml` builds the display
firmware (one image per panel type), the remote firmware and the iPhone app, and makes a GitHub
release. The phone app (**Device → Software updates**) or `tools/fw_update.py` reads
`manifest.json` from the newest release, downloads the image, checks it and sends it to the
display. The display passes the remote's image on. The iPhone app can't update itself: a new
`.ipa` is installed from the PC (`app/README.md`).

Service `7a1e0201-…` on both devices:

| Characteristic | Use |
|---|---|
| `…0202` write / notify | `begin name=<image> ver=<v> size=<n> sha256=<hex>`, `abort` / `ack <offset>`, `sending <n>`, `press …`, `flashing`, `done`, `err <why>` |
| `…0203` write, with or without response | `u32 offset` + bytes. Up to 4 KB may be unacknowledged; after 1 s without progress the sender goes back to the last acknowledged offset |
| `…0204` read | `display-p5 0.5.1;remote 0.5.1` |

Safeguards: the image must be for that device and panel; it is held in PSRAM and its SHA-256
checked before flash is written; somebody must press the device's button to install; and the
new firmware must run for 20 s and have its Bluetooth link back, or the board returns to the old one (after 10 minutes at most). Images are not signed,
so whoever can commit to the repository can issue an update.

Both boards use the partition scheme **16M Flash (3MB APP/9.9MB FATFS)**. An update over BLE
can't change the partitions, so this has to be right in the first install over USB.
