# Wiring v0.2: EE04

## 1. Pins already used by the EE04

Sources: Seeed EE04 wiki (buttons, battery) and the pin map that FrameOS took from
Seeed's schematic v1.2 (display).

| GPIO | XIAO pin | Used for | Source |
|---|---|---|---|
| 1 | D0 / A0 | Battery voltage (2:1 divider) | wiki |
| 2 | D1 | KEY0 (active-low, pull-up on board) | wiki |
| 3 | D2 | KEY1 | wiki |
| 4 | D3 | E-paper BUSY | schematic / FrameOS |
| 5 | D4 | KEY2 | wiki |
| 6 | D5 | Battery ADC enable (set HIGH before reading) | wiki |
| 7 | D8 | E-paper SCK | schematic / FrameOS |
| 9 | D10 | E-paper MOSI | schematic / FrameOS |
| 10 | back pad | E-paper DC | schematic / FrameOS |
| 38 | back pad | E-paper RST | schematic / FrameOS |
| 43 | D6 | E-paper panel power enable | schematic / FrameOS |
| 44 | D7 | E-paper CS | schematic / FrameOS |
| 12, 39 + others | back pads | SPI1 to on-board flash and font chip | schematic |

Battery voltage formula (from the wiki): `V = adc / 4096 × 7.16`, with 12-bit
resolution, GPIO6 HIGH and a 10 ms settle time.

## 2. Microphone: candidate pins (NOT YET CONFIRMED)

The I2S mic needs 3 signals. No edge pin is clearly free, so these are the
candidates:

| Candidate | Why it might be free | Risk |
|---|---|---|
| GPIO8 (D9, SPI0 MISO) | 24-pin mono panels don't send data back | May be routed to the 50-pin connector or jumper |
| GPIO41 | Routed to the "NFC1" net; Seeed says NFC isn't supported on this version | Need to find where the net lands on the carrier PCB so we can solder to it |
| GPIO42 | Routed to the "NFC2" net | Same as GPIO41 |

GPIO41 and GPIO42 are also the XIAO's PDM-mic pins (DATA and CLK), so they suit audio.

### Provisional SPH0645 wiring

| SPH0645 pin | Connect to | Note |
|---|---|---|
| 3V | XIAO 3V3 | |
| GND | GND | |
| BCLK | GPIO42 | |
| LRCL (WS) | GPIO8 | |
| DOUT | GPIO41 | |
| SEL | GND | Left channel |

**Don't solder this until §3 is done.**

### Fallback if only 2 pins are free

Swap the SPH0645 for a **PDM** MEMS mic (CLK → GPIO42, DATA → GPIO41). The
ESP32-S3 has a hardware PDM receiver, so the firmware change is small.

## 3. Verify before soldering

1. Open the EE04 schematic v1.2 + PCB (Seeed wiki → Resources) and trace GPIO8,
   GPIO41 and GPIO42 to their pads.
2. With the board unpowered, use a multimeter to check those pads don't connect to
   GND, 3V3 or each other.
3. Flash a test sketch that toggles each candidate pin. Probe it and check the
   panel still refreshes.

## 4. Other connections

| From | To |
|---|---|
| Panel FPC (24-pin) | EE04 24-pin connector, **jumper set to 24-pin** |
| LiPo (JST-PH 2.0) | EE04 battery connector (check polarity first) |
| Antenna (U.FL) | XIAO ESP32-S3 Plus |
| USB-C | Charging + flashing |
