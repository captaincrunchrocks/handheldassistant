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
| 4 | e-paper display | `T3_display` | No |
| 5 | Battery: polarity, voltage, charging | `T4_battery` | No |
| 6 | Mic pins: rework + pin check | `T5_pins` | **Yes**: remove C64, C65 |
| 7 | Microphone: level + recordings | `T6_mic` + `tools/rec_to_wav.py` | **Yes**: 5 wires |
| 8 | Bluetooth to the iPhone | `T7_ble` | No |
| 9 | Current draw: awake, BLE, sleep | `T8_power` | No |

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

### Arduino IDE setup

1. Install **Arduino IDE 2**.
2. *File → Preferences → Additional boards manager URLs*, add:
   `https://espressif.github.io/arduino-esp32/package_esp32_index.json`
3. *Tools → Board → Boards Manager*: install **esp32 by Espressif Systems**,
   version **3.x**. T6 needs 3.x.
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
then RST.

---

## Stage 4: e-paper display (`T3_display`)

1. **Unplug USB.** Never connect or disconnect the FPC with the board powered.
2. Connect the panel:
   - Open the EE04's **24-pin** FPC latch (flip the dark bar up gently).
   - Slide the panel's FPC in, **contacts facing the connector's contacts**,
     straight and fully home.
   - Close the latch.
   - If the panel's tail is too short or the angle is awkward, use Seeed's
     24-pin adapter + extension cable from the EE04 box.
3. Put the panel face up on a soft cloth. The glass is thin: don't press on it or
   bend the tail sharply at the glass edge.
4. Plug in USB, upload `T3_display`, Serial Monitor at 115200.

✅ **Pass:**
- The panel flashes a few times (normal), then shows "Handheld Assistant", a
  border, two corner squares and a striped bar.
- "partial 1/5 … 5/5" updates in place, without the full flashing.
- After the sketch ends, the image **stays**. e-paper keeps its image with no
  power.
- Record the full and partial refresh times from the Serial Monitor.

❌ **Blank, noise, or only half drawn:** Waveshare has made this panel with
different driver chips. Change `#define PANEL 1` to 2, then 3, then 4, uploading
each time. Record which number works. Also re-check the jumper and FPC
orientation.

---

## Stage 5: battery (`T4_battery`)

**LiPo safety:** don't puncture, bend or short it. Charge on a non-flammable
surface, and don't leave it unattended for the first charge. If the cell gets hot
or swells, unplug it and stop.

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

## Stage 6: mic pins: rework and check (`T5_pins`)

GPIO41 and GPIO42 reach the J4 header through NFC-tuning capacitors **C64** and
**C65** (300 pF each to GND, 0402 size, next to J4). These must come off before
the mic can work.

### 6a. Remove C64 and C65

1. **Unplug USB and the battery.** Remove the panel FPC (open the latch, pull it
   straight out) so the glass is out of the way.
2. Find J4: two through-holes labelled for NFC, near the XIAO, at the top edge.
   C64 and C65 are the two tiny parts beside it. Zoom a photo to read the
   silkscreen.
3. Flux both parts. With the iron at about 330 °C, heat one end and then the other
   quickly, or use two irons/tweezers, and slide the part off. Clean the pads
   with wick.
4. Don't touch **R9 and R10** (0 Ω links, also next to J4). They must stay.

### 6b. Continuity checks (unpowered)

Multimeter on beep/continuity:

| Probe | To | Expect |
|---|---|---|
| J4 pin 1 | GND | **No beep** (proves C64 is gone and there's no bridge) |
| J4 pin 2 | GND | No beep |
| J4 pin 1 | J4 pin 2 | No beep |
| XIAO D9 | GND, 3V3, D8, D10 | No beep |

### 6c. Pin toggle

1. Plug in USB, upload `T5_pins`.
2. With the multimeter on DC V (black probe on GND), probe each point while the
   Serial Monitor names it:

| Serial says HIGH on | Probe | Expect |
|---|---|---|
| GPIO41 | J4 pin 1 | ~3.3 V (others ~0 V) |
| GPIO42 | J4 pin 2 | ~3.3 V |
| GPIO8 | XIAO D9 | ~3.3 V |

3. Reconnect the panel and run `T3_display` once more, to prove the rework didn't
   disturb the display.

✅ **Pass:** each pad reads 3.3 V only when its own GPIO is HIGH, and the display
still works.

**Which J4 hole is pin 1?** Find it by testing: whichever reads 3.3 V when GPIO41
is HIGH is pin 1. Mark it with a pen.

---

## Stage 7: microphone (`T6_mic`)

### 7a. Wiring (power off)

Cut 5 wires about 5 cm long. Solder them to the mic breakout first, then to the
EE04:

| SPH0645 breakout | EE04 point |
|---|---|
| 3V | XIAO **3V3** pin (not TP6, which is a different 3.3 V rail) |
| GND | XIAO **GND** pin, or TP5/TP8 |
| BCLK | **J4 pin 2** (GPIO42) |
| DOUT | **J4 pin 1** (GPIO41) |
| LRCL | XIAO **D9** (GPIO8) |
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
- Check BCLK/DOUT aren't swapped (J4 pin 1 vs 2).
- Check SEL is on GND.
- Re-check that C64/C65 are gone.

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
5. With notifications on, press **KEY0** for a burst test and note the KB/s it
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

## What's proven at the end

| Function | Stage |
|---|---|
| MCU, flash, PSRAM | 2 |
| User input | 3 |
| Display + which driver | 4 |
| Battery read + charge | 5 |
| Rework + free pins | 6 |
| Audio capture quality | 7 |
| Phone link | 8 |
| Power budget | 9 |

Next: firmware milestone M3, real screens from a JSON file. Then M4, sending a
clip to the phone over BLE.

---

## Results log

Copy this into a new file, `docs/bench-results.md`, and fill it in.

| Stage | Date | Result | Notes / numbers |
|---|---|---|---|
| 1 Inspection | | ☐ pass ☐ fail | Jumper on 24-pin: ☐ |
| 2 T1 hello | | ☐ ☐ | PSRAM: ___ KB, Flash: ___ MB |
| 3 Buttons | | ☐ ☐ | |
| 4 Display | | ☐ ☐ | Working PANEL = ___ ; full ___ ms ; partial ___ ms |
| 5 Battery | | ☐ ☐ | Meter ___ V vs sketch ___ V ; charging rise ☐ |
| 6 Rework + pins | | ☐ ☐ | J4 pin 1 marked: ☐ |
| 7 Mic | | ☐ ☐ | GAIN used: ___ ; clip quality: |
| 8 BLE | | ☐ ☐ | Burst ___ KB/s ; range ___ m |
| 9 Power | | ☐ ☐ | Idle ___ mA ; BLE ___ mA ; sleep ___ µA |
