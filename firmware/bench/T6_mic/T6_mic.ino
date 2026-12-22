// T6 - Microphone: SPH0645 on I2S. BCLK=GPIO42 (J4-2), WS=GPIO41 (J4-1), DATA=GPIO8 (D9), SEL=GND (left).
// Needs Arduino-ESP32 core 3.x (ESP_I2S library is built in).
//
// Idle: prints a level meter twice a second. Speak and watch it move.
// Hold KEY0: records up to 10 s into PSRAM. Release: sends the clip over USB.
// On the computer, tools/rec_to_wav.py catches the clip and saves a .wav file.
// (Close the Arduino Serial Monitor first: only one program can open the port.)

#include <ESP_I2S.h>
#include "driver/gpio.h"

// No-rework mapping: the mic's data goes to GPIO8 (D9), which has nothing on it.
// GPIO41/42 keep the EE04's 300 pF NFC capacitors (C64/C65); only the ESP32 drives
// them, at full drive strength (set after i2s.begin).
#define PIN_BCLK 42   // J4 pin 2
#define PIN_WS   41   // J4 pin 1
#define PIN_DIN  8    // XIAO D9
#define KEY0     2

const int RATE = 16000;
const int MAX_SEC = 10;
const int GAIN = 4;              // digital gain after 18->16 bit; adjust if clips are quiet/clipping

I2SClass i2s;
int16_t *clip = nullptr;         // PSRAM buffer
float dc = 0;                    // DC-offset tracker

// One 32-bit slot -> one cleaned 16-bit sample
inline int16_t convert(int32_t raw) {
  float x = (float)(raw >> 14);            // SPH0645: 18-bit data, MSB-aligned in 32 bits
  dc += 0.0005f * (x - dc);                // slow high-pass: removes the mic's DC offset
  float y = (x - dc) / 4.0f * GAIN;        // 18 -> 16 bit, then gain
  if (y > 32767) y = 32767;
  if (y < -32768) y = -32768;
  return (int16_t)y;
}

void setup() {
  Serial.begin(921600);
  uint32_t t0 = millis();
  while (!Serial && millis() - t0 < 5000) delay(10);
  pinMode(KEY0, INPUT_PULLUP);

  clip = (int16_t *)ps_malloc(RATE * MAX_SEC * sizeof(int16_t));
  if (!clip) { Serial.println("FAIL: no PSRAM buffer (enable OPI PSRAM)"); while (1) delay(1000); }

  i2s.setPins(PIN_BCLK, PIN_WS, -1, PIN_DIN);
  if (!i2s.begin(I2S_MODE_STD, RATE, I2S_DATA_BIT_WIDTH_32BIT, I2S_SLOT_MODE_MONO, I2S_STD_SLOT_LEFT)) {
    Serial.println("FAIL: I2S init");
    while (1) delay(1000);
  }
  gpio_set_drive_capability((gpio_num_t)PIN_BCLK, GPIO_DRIVE_CAP_3);   // strongest: drives C65
  gpio_set_drive_capability((gpio_num_t)PIN_WS, GPIO_DRIVE_CAP_3);     // drives C64
  Serial.println("=== T6 mic === speak to see the meter; hold KEY0 to record");
}

void meter() {
  static int32_t buf[256];
  static uint32_t lastPrint = 0;
  size_t n = i2s.readBytes((char *)buf, sizeof(buf)) / 4;
  double sum = 0; int peak = 0;
  for (size_t i = 0; i < n; i++) {
    int s = convert(buf[i]);
    sum += (double)s * s;
    if (abs(s) > peak) peak = abs(s);
  }
  if (millis() - lastPrint > 500 && n) {
    lastPrint = millis();
    int rms = (int)sqrt(sum / n);
    int bars = constrain(rms / 200, 0, 40);
    Serial.printf("rms %5d peak %5d |%.*s\n", rms, peak, bars, "########################################");
  }
}

void record() {
  static int32_t buf[256];
  size_t len = 0, maxLen = (size_t)RATE * MAX_SEC;
  uint32_t t0 = millis();
  Serial.println("REC...");
  while (digitalRead(KEY0) == LOW && len < maxLen) {
    size_t n = i2s.readBytes((char *)buf, sizeof(buf)) / 4;
    for (size_t i = 0; i < n && len < maxLen; i++) clip[len++] = convert(buf[i]);
  }
  float secs = len / (float)RATE;
  Serial.printf("REC done: %.2f s (%u samples, %u ms wall)\n", secs, len, millis() - t0);
  // Binary transfer: magic line, length, raw 16-bit little-endian PCM
  Serial.print("@@WAV@@\n");
  uint32_t bytes = len * 2;
  Serial.write((uint8_t *)&bytes, 4);
  Serial.write((uint8_t *)clip, bytes);
  Serial.flush();
  Serial.println("\nSENT");
  while (digitalRead(KEY0) == LOW) delay(10);
}

void loop() {
  if (digitalRead(KEY0) == LOW) record();
  else meter();
}
