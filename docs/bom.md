# BOM v0.3: EE04 build, 5.83" screen, meeting recording

**No new parts:** every electronic part below is already in your order. Prices are
from The Pi Hut cart (14 Dec 2026) and are not a current quote.

## Electronics

| # | Part | Qty | Price (GBP) | Notes |
|---|---|---|---|---|
| 1 | Seeed XIAO ePaper Display Board EE04 | 1 | 9.00 | XIAO ESP32-S3 Plus on board; includes FFC adapters and antenna |
| 2 | Waveshare 5.83" e-Paper raw panel, 648×480, B/W | 1 | 34.80 | 125.40 × 99.50 × 1.18 mm; viewing area 119.2 × 88.3 mm; 24-pin 0.5 mm FPC. Was in the inventory half of the order |
| 3 | Adafruit I2S MEMS microphone breakout, SPH0645LM4H | 1 | 6.30 | 3.3 V, I2S |
| | **Subtotal** | | **50.10** | |

Changed since v0.2: the 5.83" panel replaces the 2.9" (296×128). If you bought the
2.9", keep it as a spare; `T3_display` can still test it (PANEL 1–4). The 4.26"
HAT isn't used: it's the panel on a Raspberry Pi driver board, so keep it for a
Pi project.

## Later (not needed for the bench)

| # | Part | Qty | Notes |
|---|---|---|---|
| 4 | 1-cell LiPo, 3.7 V, JST 2.0 mm (PH) plug | 1 | Buy once the case is sized. The 5.83" case leaves room for a flat cell of about 1500–2000 mAh, which suits long meetings. **Check polarity with a multimeter before plugging in**: there's no standard for JST-PH polarity. Bench stages 5 and 9 wait for it |
| 5 | Wire, 30 AWG silicone or wire-wrap | ~30 cm | Mic connection (any thin wire you have works) |
| 6 | Kapton tape | — | Insulate the mic and battery |
| 7 | Case filament: PETG or ASA, plus TPU 95A for the bumper | — | When enclosure v0.3 is ready |
| 8 | M2 screws and heat-set inserts | ~4–6 | Final count from the enclosure design |

## Test kit (already owned)

- USB-C data cable (not charge-only)
- Multimeter
- Raspberry Pi 4B 4GB: stands in for the iPhone in the meeting-streaming test
  (`tools/meeting_recv.py`), and runs speech-to-text experiments. Any laptop with
  Bluetooth works too.
