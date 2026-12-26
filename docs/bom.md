# BOM v0.5: display + remote

**v0.5:** the remote now runs on one flat 650 mAh cell you already own, in place of the
18650. That needs five small parts, listed under "Still to buy for the remote".

Everything else outside "Later" is **already bought**. Prices are what
you paid or saw in the carts (The Pi Hut, 14 Dec 2026; Future Electronics Egypt,
Dec 2026). They are not current quotes.

## Display (EE04)

| # | Part | Qty | Price | Notes |
|---|---|---|---|---|
| 1 | Seeed XIAO ePaper Display Board EE04 | 1 | £9.00 | XIAO ESP32-S3 Plus on board; FFC adapters and antenna included |
| 2 | Waveshare 5.83" e-Paper raw panel, 648×480, B/W | 1 | £34.80 | 125.40 × 99.50 × 1.18 mm; active area 119.2 × 88.3 mm; 24-pin FPC |

## Remote (Future Electronics, Egypt): received 23 Dec 2026

| # | Part | Qty | Price (LE) | Notes |
|---|---|---|---|---|
| 3 | ESP32-S3-1N16R8 dev board (DevKitC-1 type) | 1 | 490 | 16 MB flash, 8 MB OPI PSRAM, 2 × USB-C |
| 4 | TP4056 USB-C Li-ion charger module | 5 | 15 each (75) | One for the remote. The one photographed has 6 pads and the DW01 / 8205 protection chips; **use only 6-pad ones**, so check the other four. Its charge resistor must be changed before the first charge (row 9b) |
| 5 | 18650 Li-ion cell, 1200 mAh (as labelled) | 1 | 85 | **Not used since v0.5.** Store it in a case |
| 6 | 18650 holder | 1 | 15 | **Not used since v0.5** |
| 7 | 12 mm Omron tactile switch, with cap | 2 | 10 each (20) | One for push-to-talk, one spare |
| 8 | Female-female jumper wires, 200 mm | 10 | 1.50 each (15) | |
| | **Subtotal** | | **700** | As ordered, before shipping |
| 9 | Adafruit SPH0645LM4H I2S mic breakout (moved from the display) | 1 | £6.30 | From The Pi Hut order |
| 9a | DL802535 lithium pouch cell, 3.7 V 650 mAh (owned) | 3 | — | About 8 × 25 × 35 mm from its code [MEASURE]. **Use one. Never join two in parallel, and never plug one into the EE04**: it may charge at up to about 2 A |

### Still to buy for the remote

| # | Part | Qty | Notes |
|---|---|---|---|
| 9b | 3.9 kΩ resistor, SMD, to fit the charger's current-setting resistor | 1 | Sets the charge current to about 0.31 A (0.47 C). The usual 1.2 kΩ gives about 1 A, 1.5 C, too much for this cell |
| 9c | Slide switch, SS12D00 type, 4 mm lever | 1 | On/off, between the charger's OUT+ and the board. Body about 8.6 × 3.6 × 3.6 mm [MEASURE]. Check that it is rated for at least 0.5 A |
| 9d | Schottky diode, 1 A or more (1N5819, SS14) | 1 | After the switch, stripe towards the board |
| 9e | Fuse, 1–2 A, wire-ended or resettable | 1 | In the cell's + wire, close to the cell |
| 9g | 2-pin plug and socket pair with wires, Micro JST 1.25 mm type | 1 | Between the cell and the charger, so the cell can be unplugged. Not JST-PH 2.0: that would fit the EE04's battery socket. Check polarity with a meter |
| 9f | Heat-shrink sleeving, red and black thin wire | — | Every battery joint is soldered and sleeved |

## Hub

| # | Part | Notes |
|---|---|---|
| 10 | Raspberry Pi 4B 4 GB (owned) | Runs `hub/`, and the bench stand-ins for the phone (`tools/`). Any always-on PC works too |

## Later

| # | Part | Qty | Notes |
|---|---|---|---|
| 11 | LiPo for the display, 3.7 V 4000 mAh, marked 854985 (owned) | 1 | Bare wires: needs a JST-PH 2.0 plug. **Check polarity with a meter**, and measure the charge current (bench Stage 5) |
| 12 | Black PLA | ~150 g | Both cases + the stand (enclosure/README.md) |
| 13 | M2 self-tapping screws for the remote: 2 × 16 mm, 4 × 5 mm | 6 | |
| 13a | #4 × 1/2" flat-head wood screws for the display (owned) | 10 | From the 347-piece kit, item 67621 |
| 14 | 1 mm clear polycarbonate, 125.8 × 99.9 mm | 1 | Optional window over the panel, whose glass is bare without it. Set `win = 1` in display.scad **before printing**; the case gets 1 mm thicker |
| 15 | Foam tape 0.5 mm and 1 mm, Ø8 mm rubber feet ×8, Kapton tape | — | |
| 16 | Small perfboard (27 × 28 mm) | 1 | Holds the button in the remote's lid |
| 17 | ME6211-3.3 regulator, or a small 5 V boost module | 1 | **Only if** Stage 11/14 shows the dev board has an AMS1117 |

Not used: the 2.9" panel (keep as a spare) and the 4.26" HAT (it's on a Raspberry Pi
driver board, so keep it for a Pi project).

## Test kit (owned)

- USB-C data cable (not charge-only)
- Multimeter
- iPhone with **nRF Connect** (free)
