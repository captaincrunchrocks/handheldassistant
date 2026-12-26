# Bench test manual: electronics bring-up

The goal is to prove every part works **on the bench, before anything goes into a
case**. Each stage adds one thing. Don't move on until the current stage passes.
If a stage fails, you then know exactly which part or joint is at fault.

| Stage | Tests | Sketch | Soldering? |
|---|---|---|---|
| 0 | Tools + software set up | — | No |
| 1 | Visual inspection, jumper | — | No |
| 2 | USB, flashing, PSRAM | `T1_hello` | No |
| 3 | 3 buttons | `T2_buttons` | No |
| 4 | e-paper display (5.83") | `T3_display` | No |
| 5 | Battery: polarity, voltage, charging (**when you have the battery**) | `T4_battery` | No |
| ~~6~~ | ~~Mic pins on the EE04~~ (**parked**: the mic moved to the remote) | `T5_pins` | — |
| ~~7~~ | ~~Microphone on the EE04~~ (**parked**) | `T6_mic` | — |
| 8 | Bluetooth to the iPhone | `T7_ble` | No |
| 9 | Current draw: awake, BLE, sleep (**when you have the battery**) | `T8_power` | No |
| ~~10~~ | ~~Meeting stream from the EE04 mic~~ (**replaced by Stage 13**) | `T9_meeting` | — |
| **11** | **Remote: dev board alive, flash, PSRAM, regulator** | `T1_hello` | No |
| **12** | **Remote: mic + button, LED, level** | `R1_remote` | Breadboard or perfboard; **nothing on the XIAO** |
| **13** | **Remote → display → Pi: push-to-talk, meeting, dropouts** | `R1_remote` + `T10_relay` + `tools/meeting_recv.py` | No |
| **14** | **Remote on its own battery (6-pad TP4056 + 650 mAh pouch cell)** | `R1_remote` | Yes: charger resistor, switch, diode, fuse and cell wires |
| **15** | **Hub on the Pi: tests, then a real Claude extraction** | `hub/` | No |
| **16** | **Speech-to-text: English, Egyptian Arabic, mixed** | Stage 13 clips + `hub/stt.py` | No |
| **17** | **Claude → screen: a pin from a Claude chat shows on the e-ink** | `T10_relay` + `tools/screen_push.py` | No |

**What changed (v0.4):** the mic is no longer on the EE04. It lives in a separate
remote (ESP32-S3 dev board + SPH0645 + one big button + a 650 mAh cell), so you don't talk
at the screen and the two can sit apart. The EE04 now relays: it connects to the
remote over Bluetooth, shows its status, and passes the audio on to the phone (or
the Pi). That also means **no soldering on the XIAO / EE04 at all**: Stages 6 and
7 are parked, and only the remote gets wired.

**No new parts are needed** beyond the remote parts you bought. Stages 5 and 9 need the
EE04's LiPo, which you'll buy later. Skip them for now; every other EE04 stage runs
on USB power.

**Running untethered before the LiPo arrives:** a USB power bank in the USB-C port
works as a stand-in battery for walk-around tests (Stage 8 range, Stage 10
out-of-range and the 1 h meeting). Limits:
- Many power banks **switch themselves off when the load is light** (often below
  roughly 50–100 mA). A board that's idle or asleep may draw less than that, so
  the bank may cut out. If it does, keep the board busy (streaming) or use a bank
  with an "always on" / low-current mode.
- The battery-voltage reading (`T4_battery`) means nothing without a LiPo: ignore it.
- Stage 9 (current draw) still needs the LiPo, because the meter goes in series
  with the battery lead.

Sketches are in `firmware/bench/`. Write the results in the log at the end of this
manual (§ Results log).

---

## Stage 0: tools and software

### Bench kit

| Item | Why |
|---|---|
| USB-C **data** cable | Charge-only cables power the board but can't flash it |
| Computer (Windows/macOS/Linux, or your Pi 4) | Arduino IDE + recordings |
| Multimeter | Battery polarity, pin checks, current |
| Fine-tip iron (≤ 1.5 mm), flux, 0.3 mm solder, tweezers, solder wick | Stages 6–7 |
| 30 AWG wire, Kapton tape | Mic wiring |
| Anti-static: touch a grounded metal object before handling boards | ESD protection |
| iPhone with **nRF Connect** (free, Nordic Semiconductor) | Stage 8 |
| Pi 4B or a laptop with Bluetooth, Python 3 + `bleak` | Stage 10 (stands in for the iPhone app) |
| A flat board or large book to rest the 5.83" panel on | Stage 4 onwards |

### Arduino IDE setup

1. Install **Arduino IDE 2**.
2. *File → Preferences → Additional boards manager URLs*, add:
   `https://espressif.github.io/arduino-esp32/package_esp32_index.json`
3. *Tools → Board → Boards Manager*: install **esp32 by Espressif Systems**,
   version **3.3.13** (any 3.3.x). **Not 4.0**: it has no `BLEDevice.h`, which T7, T9,
   T10 and R1 need. Don't accept the IDE's offer to update it.
4. *Tools → Manage Libraries*: install **GxEPD2** (by Jean-Marc Zingg). Accept
   **Adafruit GFX** when asked.
5. Board settings, every time:

| Setting | Value |
|---|---|
| Board | **XIAO_ESP32S3_PLUS** |
| PSRAM | **OPI PSRAM** |
| USB CDC On Boot | **Enabled** |
| Upload speed | 921600 (drop to 115200 if uploads fail) |

6. For recordings (Stage 7): install Python 3, then `pip install pyserial`.

---

## Stage 1: visual inspection (power OFF)

1. Unbox the EE04. Look at it under good light (a phone camera zoomed in works):
   no cracked parts, no solder bridges on the XIAO edge, and the U.FL antenna socket
   is intact.
2. **Jumper**: find the 24/50-pin jumper cap. Move it to the **24-pin** side.
   The wrong position can stop the panel working or damage it.
3. **Battery switch** (SW1, bottom corner of the control edge): set it to **OFF**.
4. Don't connect the panel or battery yet.
5. Fit the antenna: press the U.FL plug straight down onto the XIAO socket until it
   clicks. Don't run the radio without an antenna (Stage 8 onwards).

✅ **Pass:** board is clean, jumper on 24-pin, switch OFF.

---

## Stage 2: USB, flashing, PSRAM (`T1_hello`)

1. Plug the EE04 into the computer with the data cable. Nothing else connected.
2. In the IDE, pick the new port (*Tools → Port*). If none appears: hold the XIAO's
   **BOOT** button, tap **RESET**, release BOOT, and try again. On a new board this
   is often needed for the first upload.
3. Open `T1_hello`, upload, open the Serial Monitor at **115200**.

✅ **Pass:**
- `PSRAM : ~8192 KB total`
- `PSRAM test: PASS`
- `Flash` shows a size (record it)
- `alive N` keeps counting

❌ **If PSRAM shows 0 KB:** the PSRAM setting is wrong. Choose **OPI PSRAM** and
re-upload.

---

## Stage 3: buttons (`T2_buttons`)

1. Upload `T2_buttons`. Serial Monitor at 115200.
2. Check the startup lines: every key should report **idle HIGH (ok)**.
3. Press each key 5 times, then hold each for about 2 s.

✅ **Pass:** each press gives exactly one `DOWN` and one `UP`, with no double
counts. A 2 s hold reads about 2000 ms.

Keys (looking at the board): KEY0 is nearest the USB end, then KEY1, KEY2,
then RST. **If your board is marked KEY1–KEY3:** KEY1 is this guide's KEY0, KEY2 is
KEY1, and KEY3 is KEY2. The sketches print KEY0–KEY2.

---

## Stage 4: e-paper display (`T3_display`)

The panel is the 5.83" 648×480 (125 × 100 mm glass). It's larger and easier to crack
than a small panel, so:
- keep it **flat on a book or board** the whole time, face up on a soft cloth;
- never lift it by one corner, and never let it hang by its FPC tail;
- tape the panel down (masking tape on the edges, not on the viewing area) so it
  can't slide off while you work on the board.

1. **Unplug USB.** Never connect or disconnect the FPC with the board powered.
2. Connect the panel:
   - Open the EE04's **24-pin** FPC latch (flip the dark bar up gently).
   - Slide the panel's FPC in, **contacts facing the connector's contacts**,
     straight and fully home.
   - Close the latch.
   - If the panel's tail is too short or the angle is awkward, use Seeed's
     24-pin adapter + extension cable from the EE04 box.
3. Don't press on the glass or bend the tail sharply at the glass edge.
4. Check `#define PANEL 5` at the top of `T3_display`. Plug in USB, upload,
   Serial Monitor at 115200. It should print `Panel 5: 648 x 480`.

✅ **Pass:**
- The panel flashes a few times (normal), then shows "Handheld Assistant", a
  border, two corner squares, a striped bar, and a sample "Today" list with a
  "REC" line at the bottom.
- The sample list is readable from across a table (1–1.5 m). This checks the
  9 pt font size for meeting use.
- "partial 1/5 … 5/5" updates in place, without the full flashing.
- After the sketch ends, the image **stays**. e-paper keeps its image with no
  power.
- Record the full and partial refresh times from the Serial Monitor. GxEPD2's
  own figures are about 4.2 s full / 1.6 s partial for PANEL 5, and about
  1.2 s / 0.5 s for PANEL 6.

❌ **Blank, noise, or only half drawn:** 5.83" panels are made with two different
driver chips. Change `#define PANEL 5` to `6`, upload, and record which works.
Also re-check the jumper (24-pin) and the FPC orientation.

❌ **Image shifted, or parts missing at one edge:** the driver is close but wrong;
try the other PANEL number.

(PANEL 1–4 are for the old 2.9" panel, if you want to test a spare.)

---

## Stage 5: battery (`T4_battery`)

**LiPo safety:** don't puncture, bend or short it. Charge on a non-flammable
surface, and don't leave it unattended for the first charge. If the cell gets hot
or swells, unplug it and stop.

⚠️ **Never plug a 650 mAh remote cell into the EE04.** Its charger (SY6974B) can't be
set from firmware, and the SY6974 datasheet default is about 2 A, or 3 C for that cell.
The USB input limit may reduce it, but we haven't confirmed how the EE04 sets it. Stay
on USB power until the display has a cell rated for at least 2.04 A charging, or the
board's real charge current is known.

### 5a. Polarity check (critical)

JST-PH plugs aren't wired the same way by every seller. A reversed battery can
destroy the charger.

1. Multimeter on **DC V**. Probe the battery plug: **red probe on the red wire**.
   It should read **+3.6 to +4.2 V**. If it reads negative, the plug is reversed
   for most boards.
2. On the EE04's battery socket J3, find the **+** marking on the silkscreen
   (photograph it zoomed in).
3. The battery's **+ wire must go to the + pin**. If it doesn't, **stop**. Don't
   plug it in. Swap the pins in the plug (lift the tabs with a needle) or get a
   correctly wired cell.

### 5b. Voltage reading

1. Battery switch **OFF**. Plug the battery in.
2. Plug in USB, upload `T4_battery`, Serial Monitor at 115200.
3. Battery switch **ON**.
4. Measure the battery voltage with the multimeter at the same time.

✅ **Pass:** `VBAT` is within **±0.05 V** of the multimeter. Note how far the
"wiki formula" figure differs.

### 5c. Charging

Do this only once the seller's data allows at least 2.04 A and lists a built-in protection board. Start with the
cell partly charged, in the open on a non-flammable surface, and stay with it. An inline USB meter is a useful
cross-check, but not proof: it also counts what the board uses.

1. With USB in and the switch ON, log `VBAT` every 5 s for about 10 minutes.
2. The voltage should **rise slowly**.
3. Touch-check the board and cell every few minutes. Warm is fine; hot isn't.

### 5d. Battery only

1. Unplug USB. The board should keep running from the battery. The serial output
   stops because USB is gone; that's expected.
2. Plug USB back in and check that the output resumes.

✅ **Pass:** the voltage rises while charging, nothing gets hot, and the board
runs on battery alone.

---

## Stage 6: mic pin check (`T5_pins`): no soldering

> **Parked (v0.4).** The mic now lives in the remote (Stages 11–14), so nothing is
> soldered to the EE04. Keep this stage only in case you ever want a mic on the
> display itself.

![Stage 6 layout: J4, C64, C65, R9, R10 and the XIAO pads](img/stage6.png)

Drawn to scale from Seeed's EE04 V1.2 KiCad board file
([SVG version](img/stage6.svg)).

**Nothing comes off the board.** GPIO41 and GPIO42 reach the J4 holes with a
300 pF NFC capacitor to GND on each (C64, C65). The mic is wired so those two pins
carry only signals the ESP32 drives itself (the clock and word select), at full
drive strength. The mic's own data output goes to D9 (GPIO8), which has nothing on
it. See `docs/wiring.md` § 2 for the reasoning. Stage 7 proves it with real audio.

### 6a. Beep checks (unpowered)

Unplug USB. Multimeter on beep/continuity:

| Probe | To | Expect |
|---|---|---|
| J4 pin 1 | J4 pin 2 | No beep |
| XIAO D9 | GND, 3V3, D8, D10 | No beep |
| J4 pin 1, J4 pin 2 | GND | No steady beep. A very short chirp is normal (C64/C65 charging) |

### 6b. Pin toggle

1. Plug in USB, upload `T5_pins`, Serial Monitor at 115200.
2. Multimeter on DC V, black probe on GND (TP8 or the XIAO's GND pad).
3. Probe each point while the Serial Monitor names it:

| Serial says HIGH on | Probe | Expect |
|---|---|---|
| GPIO41 | J4 pin 1 | ~3.3 V (others ~0 V) |
| GPIO42 | J4 pin 2 | ~3.3 V |
| GPIO8 | XIAO D9 | ~3.3 V |

✅ **Pass:** each point reads 3.3 V only when its own GPIO is HIGH.

**Which J4 hole is pin 1?** The square pad, and the one that reads 3.3 V when
GPIO41 is HIGH. Mark it with a pen.

### Fallback (only if Stage 7 audio is bad)

If Stage 7 recordings crackle or buzz and changing `GAIN` doesn't fix it, the
capacitors may be the cause. Removing C64 and C65 is then the fix:
- flux both;
- heat each end at about 330 °C and nudge the part off;
- clean the pads with wick;
- keep R9 and R10.

If you'd rather not, a phone repair shop or makerspace can do it in a few minutes:
show them the drawing above.

---

## Stage 7: microphone (`T6_mic`)

> **Parked (v0.4).** The mic now lives in the remote (Stages 11–14), so nothing is
> soldered to the EE04. Keep this stage only in case you ever want a mic on the
> display itself.

### 7a. Wiring (power off)

Cut 5 wires about 5 cm long. Solder them to the mic breakout first, then to the
EE04:

| SPH0645 breakout | EE04 point |
|---|---|
| 3V | XIAO **3V3** pin (not TP6, which is a different 3.3 V rail) |
| GND | XIAO **GND** pin, or TP5/TP8 |
| BCLK | **J4 pin 2** (GPIO42) |
| LRCL | **J4 pin 1** (GPIO41) |
| DOUT | XIAO **D9** (GPIO8) |
| SEL | Bridge to the breakout's own GND pad |

- Put a piece of Kapton under the breakout so it can't short against the board.
- **Don't cover the mic's sound hole** with tape or glue.
- Before powering, beep 3V–GND on the breakout: **no beep**.

### 7b. Level meter

1. USB in, upload `T6_mic`. Serial Monitor at **921600**.
2. In a quiet room, the meter should sit low. Speak at 20–30 cm and it should
   jump. Tap near the mic and it should spike.

✅ **Pass:** the meter clearly follows your voice.

❌ **No change, or rms stuck at 0 or full scale:**
- Check the wires: BCLK on J4 pin 2, LRCL on J4 pin 1, DOUT on D9.
- Check SEL is on GND.
- Crackle or buzz that `GAIN` doesn't fix: see Stage 6, Fallback.

### 7c. Recordings

1. **Close the Serial Monitor** (it holds the port).
2. In a terminal, from the repo's `tools/` folder:
   ```bash
   python3 rec_to_wav.py /dev/ttyACM0
   ```
   On a Mac the port is `/dev/cu.usbmodem…`; on Windows it's `COM5` or similar.
   The Arduino IDE's port menu shows the name.
3. Hold **KEY0**, speak, release. A `clip_….wav` file is saved.
4. Record this test set:

| # | What to say | Distance |
|---|---|---|
| 1 | "Add buy milk to my list" | 20 cm |
| 2 | Same in Egyptian Arabic | 20 cm |
| 3 | A mixed sentence, e.g. "remind me بكرة الساعة ٣ to call the bank" | 20 cm |
| 4 | Sentence 1 | 50 cm |
| 5 | Sentence 1 with a TV or street noise in the background | 20 cm |
| 6 | Two people talking normally, as in a meeting | 1–2 m, board on the table |

5. Listen to each clip on the computer.

✅ **Pass:** clear and not distorted, with no clicking or buzzing. Speech fills
the clip without clipping.

- Too quiet: raise `GAIN` in `T6_mic` (4 → 8).
- Harsh or clipped: lower it (4 → 2).

**Keep these clips.** They're the test set for the speech-to-text comparison
(Whisper on the Pi 4 vs the iPhone).

---

## Stage 8: Bluetooth (`T7_ble`)

1. Upload `T7_ble`. Serial Monitor at 115200. The antenna must be connected.
2. On the iPhone, open **nRF Connect** → Scan → find **HA-Bench** → Connect.
3. Open the service. On the characteristic ending **…0003**, tap the triple-arrow
   to enable notifications. A number should count up every second.
4. On **…0002**, tap the up-arrow, choose UTF-8, write `hello`. The Serial Monitor
   should print `Phone wrote: hello`.
5. With notifications on, press **KEY0** (marked KEY1 on some boards) for a burst test and note the KB/s it
   prints.
6. Walk away with the phone and note where the connection drops (through one wall,
   at 5 m, at 10 m).

✅ **Pass:** connects, counter notifications arrive, write is received, and the
link holds at ≥ 5 m.

---

## Stage 9: current draw (`T8_power`)

This measures the real battery life budget.

1. **Upload `T8_power` first, with USB connected.**
2. Unplug USB and set the battery switch **OFF**.
3. Put the multimeter **in series with the battery**:
   - Meter on **mA** (red lead in the mA socket).
   - Battery + wire → red probe; black probe → the board's battery + pin.
   - The easiest way is a short JST-PH pigtail with the red wire cut and both ends
     brought out.
4. Switch the battery **ON**. The sketch runs automatically.

| State | When | Record |
|---|---|---|
| A: awake, idle | First 15 s | mA |
| B: BLE advertising | Next 15 s | mA (average; it jumps) |
| C: deep sleep | After 30 s | Switch the meter to **µA** if it reads under 1 mA |

5. Press **KEY0**: the board should wake and repeat.

Multimeter notes:
- Switching ranges may briefly cut power and reboot the board. That's fine;
  wait for state C again.
- The meter's own resistance can stop the board booting on the µA range. Boot on
  mA, then switch.

✅ **Pass:** all three states are recorded and KEY0 wakes the board.

**Battery-life estimate** (fill in after measuring):
`hours = capacity_mAh / average_mA`, where `average_mA` comes from your expected
use, e.g. 23.5 h asleep + 0.5 h awake per day.

---

## Stage 10: meeting recording (`T9_meeting` + `tools/meeting_recv.py`)

> **Replaced by Stage 13.** T9 recorded from a mic on the EE04. The same receiver
> (`meeting_recv.py`) and the same packet format are used in Stage 13, with the
> audio now coming from the remote through `T10_relay`. Read 10a for the Pi setup.

This proves the "record a whole meeting" path before any phone app exists. The Pi
4B (or any laptop with Bluetooth) plays the iPhone's part. The device records
continuously, compresses to 8 KB/s and streams over BLE. If the link drops, it
holds up to ~8 min in PSRAM and sends it when the receiver reconnects.

Needs: Stage 7 passed (mic works), Stage 8 passed (BLE works), the antenna
connected.

### 10a. Set up the receiver (Pi 4B)

1. On the Pi (Raspberry Pi OS; Bluetooth is built in), in a terminal:
   ```bash
   python3 -m venv ~/ha-venv
   ```
   ```bash
   ~/ha-venv/bin/pip install bleak
   ```
2. Copy `tools/meeting_recv.py` to the Pi (or clone the repo there).

On a laptop, `pip install bleak` is enough. On macOS, allow Bluetooth access for
the terminal app when asked.

### 10b. Short test (2 minutes)

1. Set `GAIN` in `T9_meeting` to the value that worked in Stage 7. Upload it. The
   Serial Monitor (115200) prints `advertising as HA-Meeting`.
2. On the Pi:
   ```bash
   ~/ha-venv/bin/python meeting_recv.py
   ```
   It should print `Connected. MTU = …`. The MTU must be at least 169.
3. Press **KEY0** on the board. The Pi prints `>> recording to meeting_….wav`, then
   a line every 5 s with packets received, KB/s, lost and late counts.
4. Talk for 2 minutes. Press **KEY0** again. The Pi prints `>> saved: …`.
5. Play the WAV.

✅ **Pass:** about 8.1 KB/s average, `lost 0`, and the audio sounds like Stage 7.

❌ **`MTU = 23`** (or anything under 169): packets won't fit. Update the Pi
(`sudo apt update && sudo apt full-upgrade`) and try again. If it persists,
note it, because the iPhone app will negotiate its own MTU.

### 10c. Out-of-range test

1. Start a meeting (KEY0) with the receiver running.
2. Carry the board out of range (or switch the Pi's Bluetooth off for 1–2 minutes)
   while talking.
3. Come back. The Pi reconnects by itself. The status lines show `backlog=…`
   climbing while you're away and falling back to 0 after you return. Late packets
   are counted as `late`.
4. Stop the meeting and play the WAV across the gap.

✅ **Pass:** after the reconnect, `lost 0` and the speech from the time you were
away is in the file.

### 10d. Full meeting (1 hour)

1. Put the board on a table where a real meeting (or a podcast from a speaker 1–2 m
   away) is happening. The Pi or laptop can be in the next room, if it's in range.
2. Run for **1 hour**, then stop.
3. Record from the Pi's output: total minutes, packets lost, packets late, any
   disconnects. Record `heap=` from the device's status line at the start and the
   end (it should stay flat).
4. Listen to a few minutes from the start, middle and end. Optionally run Whisper
   on the Pi or laptop over a 5-minute excerpt to judge whether speakers 1–2 m
   away are transcribable.

✅ **Pass:** 60 min of audio, < 0.1 % lost (fewer than 180 of 180 000 packets),
free heap steady, and voices across the table are understandable.

❌ **Voices across the table too quiet:** raise `GAIN` (try 8). If that makes it
noisy, note it: mic placement and the case's mic port are design questions for
enclosure v0.3.

---

## Stage 11: remote board bring-up (`T1_hello`)

The remote is the **ESP32-S3-1N16R8 dev board** (a DevKitC-1 clone: 16 MB flash,
8 MB OPI PSRAM, two USB-C ports).

1. Arduino IDE → Tools:
   - Board **ESP32S3 Dev Module**
   - Flash Size **16MB (128Mb)**
   - PSRAM **OPI PSRAM**
   - USB CDC On Boot **Enabled** if you plug into the port marked **USB**;
     **Disabled** if you use the one marked **COM** / UART.
2. Upload `T1_hello` (the same sketch as Stage 2). Serial Monitor at 115200.
3. **Regulator check (photo please).** Find the 3-pin regulator next to the
   USB ports and read its marking:

   | Marking | Means | On the battery (3.0–4.2 V, less about 0.3 V in the diode) |
   |---|---|---|
   | `AMS1117-3.3` / `1117` (big SOT-223) | ~1.1 V dropout | **Browns out** below about 4.4 V in: the remote would reset on battery |
   | `ME6211`, `HT7333`, `RT9013`, `SGM2019`, `AP2112` (small SOT-23-5) | 0.1–0.3 V dropout | Fine down to about 3.5 V |

   Stage 14 depends on this. Send me the photo if the marking isn't in the table.

✅ **Pass:** flash = 16 MB, PSRAM ≈ 8 MB, the regulator is identified.

---

## Stage 12: remote mic + button (`R1_remote`)

### 12a. Wiring (USB unplugged)

All on the dev board's header pins: breadboard, or Dupont jumpers to a small perfboard.
**Nothing is soldered to the XIAO or the EE04.**

| SPH0645 pin | Dev board |
|---|---|
| 3V | 3V3 |
| GND | GND |
| BCLK | GPIO4 |
| LRCL (WS) | GPIO5 |
| DOUT | GPIO6 |
| SEL | GND (left channel) |

| 12 mm button | Dev board |
|---|---|
| one leg | GPIO7 |
| the diagonal leg | GND |

Four-leg tactile switches have two pairs of legs that are always connected. Use two
**diagonal** legs, then you can't pick a pair that's always shorted. Beep it: open
when released, closed when pressed.

### 12b. Run

1. Upload `R1_remote` with the Stage 11 settings. Serial Monitor at 115200.
2. Expect `=== R1 remote === advertising as HA-Talk`. On boot the RGB LED goes
   dim blue, then off.
3. **Hold** the button for a second: the LED turns **green** (push-to-talk). Release:
   it goes off. **Tap** the button: the LED turns **red** (meeting); tap again: off.
4. Every 2 s the Serial Monitor shows a status line like
   `idle t=0s rms=12 backlog=0 ...`. Start a meeting and speak: `rms` should rise
   from a quiet-room value (tens) to hundreds or thousands when you talk 30 cm away.
5. Optional: in **nRF Connect**, connect to **HA-Talk** and enable notify on
   **…0103** to see the same status on the phone.

❌ **rms stays at 0 or a fixed value:** check BCLK/WS/DOUT aren't swapped, and SEL
is on GND. ❌ **LED never lights:** some clones put the RGB LED on GPIO38; the
sketch uses the board's `RGB_BUILTIN`, so the button still works. Note it in the log.

✅ **Pass:** hold → green, tap → red, and rms clearly follows your voice.

---

## Stage 13: remote → display → Pi (`R1_remote` + `T10_relay` + `meeting_recv.py`)

The full audio path: **remote** (mic, button) ─BLE→ **EE04** (relay, status on
screen) ─BLE→ **Pi** (stands in for the iPhone).

1. EE04: set `#define PANEL` in `T10_relay.ino` to the number that worked in
   Stage 4, then upload it (board **XIAO_ESP32S3_PLUS**, PSRAM **OPI**).
2. Power the remote. Within about 10 s the bottom strip on the e-ink should read
   **Remote: linked**.
3. On the Pi: `python3 tools/meeting_recv.py` (setup as in 10a; it looks for
   **HA-Meeting**). The strip should now also read **Phone: linked**.

### 13a. Push-to-talk clip

Hold the remote button, say a sentence, release. The Pi prints `>> recording to …`
then `>> saved: …`. Play the WAV. ✅ The first word is not cut off.

### 13b. Meeting, 2 minutes

Tap the button. The screen shows **REC 00:00**, updated about every 10 s. Talk for
2 minutes from 1–2 m away, then tap again. ✅ The WAV plays cleanly, and
`lost` is 0.

Also try **Start meeting** on the phone page: it starts and stops a meeting on
the remote too.

### 13c. Dropouts (both links)

During a meeting:
1. Walk the **remote** out of range for ~1 min, then come back. Audio is held in
   the remote's PSRAM and sent late.
2. Walk the **Pi/laptop** away (or stop `meeting_recv.py` for ~1 min, then restart
   it). The EE04 holds the audio.

✅ After each, the WAV has no gap, and the status shows the backlog draining back
to 0. Either buffer holds about 8 minutes.

### 13d. One hour

A real or simulated 1-hour meeting. Record in the log: lost, late, heap at the
start and the end (the heap should not keep falling).

---

## Stage 14: remote on its own battery (6-pad TP4056 + one 650 mAh pouch cell)

You need rows 9a–9f of `docs/bom.md`. **Don't charge the cell until step 3 is done**:
as sold, these chargers usually push about 1 A, which is 1.5 C for this cell.

**Work safely.** Do this on a clear, non-flammable surface, and don't leave a charging
cell alone. Never cut both cell wires at once, press on the cell, or solder on the
cell itself. If it gets hot, swells, hisses or smells, stop, move away and don't use it.

1. **Isolate it.** On the one that's already wired, both OUT wires are black and they
   are live. Tape over each bare end separately now. Then take the cell off the charger:
   unsolder one wire, tape its end, then the other. Later, use red for OUT+.
2. **Check the cell.** It should be flat, with no swelling, dents, punctures or smell.
   Compare its thickness with the other two, and clear away any loose strands of wire.
   If in doubt, use another one. Red to black should read 3.0–4.2 V. Below 3.0 V, don't
   charge it. Write the thickness down: the case allows 8 mm, plus room for swelling.
3. **Change the charge resistor, with no cell and no USB connected.**
   - Find the one that sets the current: it runs from **pin 2 (PROG)** of the chip marked
     4056 to ground, and usually reads about 1.2 kΩ. On your board it's probably R3.
     That's a guess from a photo, so confirm it with the meter.
   - Replace it with **3.9 kΩ**. Measure pin 2 to ground again: about 3.9 kΩ.
4. **Use only a 6-pad module** (B+, B−, OUT+, OUT−, IN+, IN−) with the DW01 and 8205
   chips. Four-pad ones have no protection, so don't use one here.
5. **Wire it with the cell unplugged and out of the case.** Solder and sleeve every joint.
   Jumper sockets don't fit under the board in the case. The cell gets a **2-pin plug**
   (row 9g), so its live wires are only soldered once: join one lead at a time with the
   other taped, the shrouded half on the cell side, and the fuse in + on the cell side.
   Check + and − with the meter before you plug it in for the first time.

   | From | To |
   |---|---|
   | charger OUT+ (red) | slide switch, middle leg |
   | slide switch, one end leg | Schottky diode, plain end |
   | diode, **striped** end | dev board **5V** pin |
   | charger OUT− (black) | dev board **GND** |
   | cell − (black) | plug, then charger **B−** |
   | cell + (red) | fuse, plug, then charger **B+** |

   Fill the B− hole completely: on the one in the photo it's only partly soldered.
   Before the cell goes on, check with the meter that OUT+ and OUT− aren't shorted and
   that the switch really opens the circuit. Then plug the cell in.
   If the output stays at 0 V, plug in the charger for a moment to wake the protection.

   ⚠️ **Never plug USB into the dev board while the cell is connected.** The diode is
   there as a backstop for that mistake, not as permission. To program it, open the case
   and unplug the cell first. The case has no opening for the board's USB ports.
6. **First charge, switch off.** Use an inline USB meter on the **charger's** USB-C: this
   charger's input current is about the same as its charge current. Don't put a
   multimeter in the cell's wires: left on its 10 A socket, it shorts the cell at the
   next voltage reading. No USB meter? Then rely on the 3.9 kΩ reading in step 3. Expect about **0.3 A** and never above 0.35 A. If it's
   higher, unplug it: the resistor is wrong. The cell should stay cool. From empty it
   takes about 2.5–3 hours, and it should end at 4.15–4.25 V.
   **Every charge:** switch off, indoors below about 35 °C, on a non-flammable surface,
   attended, and unplug when full. With the switch on, the charger never sees the
   current fall low enough to stop.
7. **Switch on.** Measure the **3V3 pin** while the remote is sending audio, with the cell
   at about 4.1 V and again at about 3.7 V. The diode takes about 0.3 V, so 3V3 will sag
   as the cell runs down:
   - 3.2 V or more both times: good.
   - 3.0–3.2 V at 3.7 V: it works, but you'll lose the last part of the charge.
   - Below 3.0 V, or it resets when you talk: probably the AMS1117 case (Stage 11). Fit an
     ME6211-3.3 regulator, or a small 5 V boost module after the switch. Keep the diode.
8. **Run a 1-hour meeting** on battery (Stage 13d). Note the cell voltage before and
   after. 650 mAh should last about 5–8 hours at 70–110 mA. That's an estimate.

✅ **Pass:** the charge current is 0.35 A or less, the cell stays cool, 3V3 stays at
3.0 V or more with no resets during a meeting, and the switch turns everything off.

---

## Stage 15: hub on the Pi (`hub/`)

The hub keeps the tasks, events and meetings, runs the Claude extraction, and is
what Claude connects to (the connector). Setup is in `hub/README.md`.

1. Offline test (no network, no Claude):
   ```bash
   cd hub && . .venv/bin/activate && python test_hub.py
   ```
   ✅ It ends with `all hub tests passed`.
2. Start the hub (`python app.py`) and check `curl localhost:8787/health`.
3. Real extraction: send a sentence the way the phone will:
   ```bash
   curl -s -X POST localhost:8787/api/transcript \
     -H "Authorization: Bearer $HUB_TOKEN" -H 'Content-Type: application/json' \
     -d '{"text":"remind me to call Karim tomorrow at 5 and add the dentist on Thursday 11am","kind":"ptt"}'
   ```
   ✅ The reply lists one task (due tomorrow) and one event (Thursday 11:00, your
   time zone), and `curl -H "Authorization: Bearer $HUB_TOKEN" localhost:8787/api/screen`
   shows them.
4. Try the same in Egyptian Arabic and mixed, e.g. «فكرني أكلم كريم بكرة الساعة
   خمسة». ✅ The dates are right, and the titles are kept as spoken.

---

## Stage 16: speech-to-text comparison

This decides where transcription runs. Record **10 clips** through Stage 13: 3
English, 3 Egyptian Arabic, 4 mixed. Make 3 of them at meeting distance (1–2 m).
For each, write down what you actually said.

| Engine | How |
|---|---|
| Pi: faster-whisper | `pip install faster-whisper`, then from `hub/`: `HUB_WHISPER=small python -c "import stt; print(stt.transcribe('clip.wav'))"` (`base` is faster, `small` is more accurate) |
| iPhone: Apple Speech | Once the app runs (`app/README.md`): it transcribes push-to-talk clips on the phone, locale ar-EG |

Score each clip by hand: words wrong ÷ words said. Also check whether the extraction
(Stage 15) still produced the right task. Record the scores in the log.
**Decide from these numbers**, not from claims: mixed speech at a distance is the
hard case.

---

## Stage 17: Claude → screen

1. No hub, no Claude: with `T10_relay` running and the Pi in range,
   ```bash
   python3 tools/screen_push.py --text "D Tue 22 Dec\nE 09:30 Design review\nT Call Karim\nP Hello from the Pi"
   ```
   ✅ The top of the e-ink redraws with the date, one event, one task and a boxed pin.
2. From the hub: `HUB_TOKEN=... python3 tools/screen_push.py --watch`.
   Add a task with curl (Stage 15): ✅ it appears within about 10 s.
3. From Claude: make the hub reachable over HTTPS (`hub/README.md` § Making it
   reachable), add it in claude.ai as a custom connector, then in a chat ask
   *"pin 'Flight moved to 18:40' to my screen"*. ✅ Claude calls `pin_to_screen`,
   and the pin shows on the e-ink within about 10 s.
4. Ask Claude *"what's on my list today?"* ✅ It answers from your hub (tool
   `list_tasks` / `get_screen`).

Run `meeting_recv.py` and `screen_push.py --watch` **one at a time**: the EE04 takes
one phone connection, and both scripts want it. The iPhone app does both jobs over
one connection.

---

## What's proven at the end

| Function | Stage |
|---|---|
| MCU, flash, PSRAM | 2 |
| User input | 3 |
| Display + which driver | 4 |
| Battery read + charge | 5 |
| Phone link | 8 |
| Power budget (display) | 9 |
| Remote board, regulator | 11 |
| Remote audio + button | 12 |
| Remote → display → phone, push-to-talk + meeting + dropout recovery | 13 |
| Remote battery life + charging | 14 |
| Hub storage + Claude extraction | 15 |
| Which speech-to-text to use (EN / AR / mixed) | 16 |
| Claude ↔ screen in both directions | 17 |

Next: the iPhone app on a real phone (`app/`), then print the v0.4 cases
(`enclosure/`) and fit the parts, using the measurements from this bench.

---

## Results log

Copy this into a new file, `docs/bench-results.md`, and fill it in.

| Stage | Date | Result | Notes / numbers |
|---|---|---|---|
| 1 Inspection | | ☐ pass ☐ fail | Jumper on 24-pin: ☐ |
| 2 T1 hello | | ☐ ☐ | PSRAM: ___ KB, Flash: ___ MB |
| 3 Buttons | | ☐ ☐ | |
| 4 Display | | ☐ ☐ | Working PANEL = ___ ; full ___ ms ; partial ___ ms ; readable at ___ m |
| 5 Battery | | ☐ ☐ | Meter ___ V vs sketch ___ V ; charging rise ☐ |
| 8 BLE | | ☑ ☐ | Burst 66.6 KB/s (sketch figure, upper bound) ; range OK (user report, distance not noted) |
| 9 Power | | ☐ ☐ | Idle ___ mA ; BLE ___ mA ; sleep ___ µA |
| 11 Remote board | | ☑ ☐ | Flash 16 MB ; PSRAM 8192 KB, test PASS ; regulator marking: still to check |
| 12 Remote mic | | ☑ ☐ | LED green/red ☐ ; rms quiet 14-58 / talking 864-1049 (15 s meeting, 776 packets, 0 dropped) ; LED pin if not 48: ___ |
| 13 Relay | | ☐ ☐ | PTT first word ☐ ; 16 s and 20 s clips: no gaps, no clipping, about 24-25 dB speech over noise ; 2 min lost ___ ; remote-away ☐ ; Pi-away ☐ ; 1 h lost ___ / late ___ ; heap start ___ end ___ |
| 14 Remote battery | | ☐ ☐ | Cell thickness ___ mm ; charge resistor ___ kΩ ; charge current ___ A ; 3V3 at 4.1 V ___ / at 3.7 V ___ ; 1 h: cell ___ → ___ V |
| 15 Hub | | ☐ ☐ | test_hub ☐ ; EN extraction ☐ ; AR ☐ ; mixed ☐ |
| 16 STT | | ☐ ☐ | First look (Whisper small, 2 clips, not scored): English good, Arabic partly right, mixed poor; auto language detection took an English sentence for Arabic ; Whisper ___ : EN ___ % / AR ___ % / mixed ___ % ; Apple: EN ___ / AR ___ / mixed ___ |
| 17 Claude ↔ screen | | ☐ ☐ | --text ☐ ; hub → screen ☐ ; Claude pin ☐ ; Claude reads list ☐ |

**Recording 035343 (97.5 s, 2026-12-26):** no missing packets, no clipping, speech about 22 dB
over noise. Whisper small: the English part had only small mistakes; Egyptian Arabic was partly right; sentences
that mix both came out wrong or invented. Whisper large-v3-turbo, tried on five hard parts:
Arabic clearly better ("كلمني مبارح وعايز يعرف الطلب هيوصل امتى"), mixed sentences still lose
some English words. Not scored against the script. The second file (035520) was empty: the PC
script opened a stray file for packets that arrived after "stop". Fixed in `meeting_recv.py`
and the app.

**Updatable firmware (`firmware/display`, `firmware/remote`, from 0.4.0):** compiles; the update
protocol passes `tests/ota/test_ota.py` on a PC with 2 % packet loss. **Not yet run on the
boards.** To do: first install over USB, then an update of each device, then pull power during
a transfer and check the old firmware still starts.
