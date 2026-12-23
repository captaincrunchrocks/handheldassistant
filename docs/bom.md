# BOM v0.4: display + remote

Everything below except the "Later" section is **already bought**. Prices are what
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
| 4 | TP4056 USB-C Li-ion charger module | 5 | 15 each (75) | One for the remote, four spare. Check the pad count before use (bench Stage 14) |
| 5 | 18650 Li-ion cell, 1200 mAh (as labelled) | 1 | 85 | Low for an 18650; real capacity to be measured in Stage 14 |
| 6 | 18650 holder | 1 | 15 | |
| 7 | 12 mm Omron tactile switch, with cap | 2 | 10 each (20) | One for push-to-talk, one spare |
| 8 | Female-female jumper wires, 200 mm | 10 | 1.50 each (15) | |
| | **Subtotal** | | **700** | As ordered, before shipping |
| 9 | Adafruit SPH0645LM4H I2S mic breakout (moved from the display) | 1 | £6.30 | From The Pi Hut order |

## Hub

| # | Part | Notes |
|---|---|---|
| 10 | Raspberry Pi 4B 4 GB (owned) | Runs `hub/`, and the bench stand-ins for the phone (`tools/`). Any always-on PC works too |

## Later

| # | Part | Qty | Notes |
|---|---|---|---|
| 11 | 1-cell LiPo for the display, 3.7 V, JST-PH 2.0 | 1 | Room behind the panel for a flat cell of about 1500–2000 mAh. **Check polarity with a meter**: JST-PH has no standard |
| 12 | Black PLA | ~150 g | Both cases + the stand (enclosure/README.md) |
| 13 | M2 self-tapping screws: 4 × 6 mm, 2 × 16 mm, 2 × 5 mm | 8 | |
| 14 | 1 mm clear polycarbonate, 125.8 × 99.9 mm | 1 | Optional window over the panel |
| 15 | Foam tape 0.5 mm, Ø8 mm rubber feet ×8, Kapton tape | — | |
| 16 | Small perfboard (48 × 20 mm) | 1 | Holds the button in the remote's lid |
| 17 | ME6211-3.3 regulator, or a small 5 V boost module | 1 | **Only if** Stage 11/14 shows the dev board has an AMS1117 |

Not used: the 2.9" panel (keep as a spare) and the 4.26" HAT (it's on a Raspberry Pi
driver board, so keep it for a Pi project).

## Test kit (owned)

- USB-C data cable (not charge-only)
- Multimeter
- iPhone with **nRF Connect** (free)
