# Wiring v0.2: EE04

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
| **8** | **D9** | **not connected** | **Free: mic WS** |
| 9 | D10 | SPI0_MOSI | e-paper MOSI |
| 38 | pad 15 | EDP_RES | e-paper RST |
| 39 | pad 16 | SPI1_CS0 | Font chip CS |
| 40 | pad 17 | SPI1_CS1 | Extra flash CS |
| **41** | **pad 18** | **NFC1 → R9 (0 Ω) → J4 pin 1** | **Free (NFC not fitted): mic data** |
| **42** | **pad 19** | **NFC2 → R10 (0 Ω) → J4 pin 2** | **Free (NFC not fitted): mic clock** |
| 10 | pad 20 | EDP_DC | e-paper DC |
| 11, 12, 13 | pads 21–23 | SPI1 | Font chip + extra flash |

The PMIC (SY6974B) I2C is not wired to the XIAO, so firmware can't read charge
status from it. Battery level comes from the ADC only.

## 2. Microphone: SPH0645 (I2S)

| SPH0645 pin | Connect to | Where to solder |
|---|---|---|
| 3V | XIAO 3V3 | XIAO 3V3 pin (net XIAO_3V3). Not TP6: that is a different 3.3 V rail |
| GND | GND | TP5 or TP8 |
| BCLK | **GPIO42** | **J4 pin 2** (2.54 mm NFC header hole) |
| DOUT | **GPIO41** | **J4 pin 1** |
| LRCL (WS) | **GPIO8** | XIAO **D9** castellated pad (not connected on the EE04) |
| SEL | GND | Left channel |

### Rework needed first

GPIO41 and GPIO42 each have a **300 pF capacitor to GND** for NFC antenna
tuning: **C64** on J4 pin 1 and **C65** on J4 pin 2. At about 1 MHz they would
slow the I2S clock edges and load the mic's data output. **Remove C64 and C65**
(0402, near J4) before connecting the mic. R9 and R10 are 0 Ω links: leave them.

### Clocks

16 kHz × 32-bit slot × 2 channels gives a 1.024 MHz BCLK. Keep the three
signal wires under ~5 cm, which is easy because the mic sits right over J4.

### Firmware pin setup (ESP-IDF I2S std, RX)

```c
i2s_std_gpio_config_t gpio = {
    .mclk = I2S_GPIO_UNUSED,
    .bclk = GPIO_NUM_42,
    .ws   = GPIO_NUM_8,
    .dout = I2S_GPIO_UNUSED,
    .din  = GPIO_NUM_41,
};
// Philips format, 32-bit slot, mono left. The SPH0645 gives 18-bit data:
// sample >> 14, then remove DC offset.
```

## 3. Check before soldering

1. Remove C64 and C65.
2. Unpowered: beep J4-1, J4-2 and D9 to GND and 3V3. All should read open.
3. Flash a sketch that toggles GPIO41, 42 and 8 in turn. Probe J4-1, J4-2 and
   D9, and confirm the panel still refreshes.

## 4. Other connections

| From | To |
|---|---|
| 5.83" panel FPC (24-pin) | EE04 J2 (24-pin), directly, or through Seeed's 24-pin adapter + FFC extension if the tail is short or the angle is awkward. **Jumper on 24-pin** |
| LiPo (JST-PH 2.0) | EE04 J3 (**check polarity with a multimeter first**) |
| Antenna | XIAO U.FL |
| USB-C | Charging + flashing |
