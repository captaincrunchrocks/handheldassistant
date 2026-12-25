# Wiring v0.4: EE04 display + remote

**v0.4:** the mic has moved to a separate remote (§ 5). Nothing is soldered to the
EE04 any more: §§ 2–3 (a mic on the EE04) are kept only for reference.

Source: Seeed's **EE04 V1.2 KiCad files** (schematic + PCB), from the Seeed wiki →
Resources. Every pin below was checked against the PCB netlist.

## 1. XIAO ESP32-S3 Plus pins on the EE04

| GPIO | XIAO pad | EE04 net | Used for |
|---|---|---|---|
| 1 | D0 | BAT_ADC | Battery voltage (2:1 divider) |
| 2 | D1 | BUTON1 | KEY0 (active-low) |
| 3 | D2 | BUTON2 | KEY1 |
| 4 | D3 | EDP_BUSY | e-paper BUSY |
| 5 | D4 | BUTON3 | KEY2 |
| 6 | D5 | ADC_EN | Battery ADC enable |
| 43 | D6 | PWR_EN | e-paper panel power |
| 44 | D7 | SPI0_CS | e-paper CS |
| 7 | D8 | SPI0_CLK | e-paper SCK |
| **8** | **D9** | **not connected** | **Free: mic data (DOUT)** |
| 9 | D10 | SPI0_MOSI | e-paper MOSI |
| 38 | pad 15 | EDP_RES | e-paper RST |
| 39 | pad 16 | SPI1_CS0 | Font chip CS |
| 40 | pad 17 | SPI1_CS1 | Extra flash CS |
| **41** | **pad 18** | **NFC1 → R9 (0 Ω) → J4 pin 1, C64 300 pF to GND** | **Free (NFC not fitted): mic word select (LRCL)** |
| **42** | **pad 19** | **NFC2 → R10 (0 Ω) → J4 pin 2, C65 300 pF to GND** | **Free (NFC not fitted): mic clock (BCLK)** |
| 10 | pad 20 | EDP_DC | e-paper DC |
| 11, 12, 13 | pads 21–23 | SPI1 | Font chip + extra flash |

The PMIC (SY6974B) I2C is not wired to the XIAO, so firmware can't read charge
status from it. Battery level comes from the ADC only.

## 2. Microphone on the EE04: SPH0645 (I2S) (parked)

> Parked in v0.4: the mic is in the remote (§ 5).


| SPH0645 pin | Connect to | Where to solder |
|---|---|---|
| 3V | XIAO 3V3 | XIAO 3V3 pin (net XIAO_3V3). Not TP6: that is a different 3.3 V rail |
| GND | GND | TP5 or TP8 |
| BCLK | **GPIO42** | **J4 pin 2** (2.54 mm NFC header hole) |
| LRCL (WS) | **GPIO41** | **J4 pin 1** |
| DOUT | **GPIO8** | XIAO **D9** castellated pad (not connected on the EE04) |
| SEL | GND | Left channel |

### No rework (default)

GPIO41 and GPIO42 each have a **300 pF capacitor to GND** for NFC antenna
tuning: **C64** on J4 pin 1 and **C65** on J4 pin 2. They stay on. The pins are
mapped so that only the ESP32 drives them:

- **GPIO42 → BCLK** (1.024 MHz) and **GPIO41 → LRCL** (16 kHz) are outputs, set
  to the strongest drive (`GPIO_DRIVE_CAP_3`, nominally ~40 mA) in firmware.
  Charging 300 pF that hard takes tens of nanoseconds, a small fraction of the
  ~977 ns BCLK period. This is a calculation, not a measurement: Stage 7 checks it.
- The mic's weaker **DOUT** goes to **GPIO8 (D9)**, which has nothing attached.
- Cost: about **1 mA** extra while recording (C·V·f = 300 pF × 3.3 V × 1.024 MHz).

**Fallback:** if Stage 7 audio has crackle or noise that a gain change doesn't fix,
remove C64 and C65 (0402, near J4) and keep R9 and R10 (0 Ω links). The pin
mapping can stay as it is.

### Clocks

16 kHz × 32-bit slot × 2 channels gives a 1.024 MHz BCLK. Keep the three
signal wires under ~5 cm, which is easy because the mic sits right over J4.

### Firmware pin setup (ESP-IDF I2S std, RX)

```c
i2s_std_gpio_config_t gpio = {
    .mclk = I2S_GPIO_UNUSED,
    .bclk = GPIO_NUM_42,
    .ws   = GPIO_NUM_41,
    .dout = I2S_GPIO_UNUSED,
    .din  = GPIO_NUM_8,
};
gpio_set_drive_capability(GPIO_NUM_42, GPIO_DRIVE_CAP_3);
gpio_set_drive_capability(GPIO_NUM_41, GPIO_DRIVE_CAP_3);
// Philips format, 32-bit slot, mono left. The SPH0645 gives 18-bit data:
// sample >> 14, then remove DC offset.
```

## 3. Check before soldering

1. Unpowered: beep J4-1 to J4-2, and D9 to GND and 3V3. All should read open.
   (J4-1 and J4-2 to GND may chirp for an instant as C64/C65 charge: that's normal.)
2. Flash `T5_pins`, which toggles GPIO41, 42 and 8 in turn. Probe J4-1, J4-2 and
   D9, and confirm the panel still refreshes.

## 4. Other connections

| From | To |
|---|---|
| 5.83" panel FPC (24-pin) | EE04 J2 (24-pin), directly, or through Seeed's 24-pin adapter + FFC extension if the tail is short or the angle is awkward. **Jumper on 24-pin** |
| LiPo (JST-PH 2.0) | EE04 J3 (**check polarity with a multimeter first**) |
| Antenna | XIAO U.FL |
| USB-C | Charging + flashing |

## 5. Remote (ESP32-S3-1N16R8 dev board)

The remote is a DevKitC-1 style board: 16 MB flash, 8 MB OPI PSRAM, two USB-C ports.
Everything connects to its header pins. GPIO 35–37 are taken by the OPI PSRAM, so
don't use them; 4–7 are free general-purpose pins on every DevKitC-1 layout.

```
 650 mAh pouch cell     TP4056 (6-pad)                ESP32-S3 dev board
  + ──[fuse 1–2 A]────── B+     OUT+ ──[switch]──►|────── 5V   (stripe towards 5V)
  − ──────────────────── B−     OUT− ──────────────────── GND
                         [USB-C: charge here]

 SPH0645                                                  ESP32-S3 dev board
  3V   ──────────────────────────────────────────────────── 3V3
  GND  ──────────────────────────────────────────────────── GND
  SEL  ──────────────────────────────────────────────────── GND
  BCLK ──────────────────────────────────────────────────── GPIO4
  LRCL ──────────────────────────────────────────────────── GPIO5
  DOUT ──────────────────────────────────────────────────── GPIO6

 12 mm button
  leg A ─────────────────────────────────────────────────── GPIO7
  leg C (diagonal to A) ─────────────────────────────────── GND
```

| From | To | Note |
|---|---|---|
| SPH0645 3V / GND | 3V3 / GND | |
| SPH0645 BCLK / LRCL / DOUT | GPIO4 / GPIO5 / GPIO6 | `R1_remote` sets these |
| SPH0645 SEL | GND | Left channel |
| Button | GPIO7 and GND | Internal pull-up; use diagonal legs |
| Cell + (through the fuse) / − | TP4056 B+ / B− | **Check polarity with a meter first.** Change the charge resistor to 3.9 kΩ before the first charge (bench Stage 14) |
| TP4056 OUT+ | Slide switch, Schottky diode, then board 5V | Goes through the board's own 3.3 V regulator |
| TP4056 OUT− | Board GND | |
| RGB LED | GPIO48 (on board) | Some clones use GPIO38 |

**Regulator check (bench Stage 11 and 14).** The cell gives 3.0–4.2 V into the 5V
pin, and the board's regulator has to make 3.3 V from that. A low-dropout part
(ME6211, HT7333, RT9013, AP2112) manages it down to about 3.8 V at the cell (the diode takes about
0.3 V), and then 3V3 sags with the cell. An **AMS1117**
needs about 4.4 V in, so the remote would brown out on battery. Read the marking
before you rely on the battery.

**Don't connect the dev board's USB while the cell is connected.** On most of
these boards USB 5 V goes straight to the 5V pin, so it would feed back into the
TP4056 output. The diode is only a backstop. Unplug the cell (2-pin plug, not JST-PH) to program; charge through the TP4056's own USB-C.
