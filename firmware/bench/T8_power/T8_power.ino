// T8 - Power: measure current in 3 states with a multimeter in series with the battery
// (USB UNPLUGGED, battery switch ON).
//   State A, 0-15 s : awake, idle (CPU on, radio off)
//   State B, 15-30 s: BLE advertising
//   State C         : deep sleep. Press KEY0 to wake and start again.

#include <BLEDevice.h>
#include "driver/rtc_io.h"

#define KEY0     2
#define EPD_PWR  43
#define ADC_EN   6

void setup() {
  Serial.begin(115200);
  delay(500);
  pinMode(EPD_PWR, OUTPUT); digitalWrite(EPD_PWR, LOW);   // panel unpowered
  pinMode(ADC_EN, OUTPUT);  digitalWrite(ADC_EN, LOW);    // battery divider off
  pinMode(KEY0, INPUT_PULLUP);

  Serial.println("=== T8 power === State A: awake idle (15 s) - read the meter now");
  delay(15000);

  Serial.println("State B: BLE advertising (15 s) - read the meter now");
  BLEDevice::init("HA-Power");
  BLEDevice::startAdvertising();
  delay(15000);
  BLEDevice::deinit(true);

  Serial.println("State C: deep sleep - read the meter now. Press KEY0 to wake.");
  Serial.flush();
  // Hold the display-power and ADC-enable pins LOW during sleep
  gpio_hold_en((gpio_num_t)EPD_PWR);
  gpio_hold_en((gpio_num_t)ADC_EN);
  gpio_deep_sleep_hold_en();
  // KEY0 has an external pull-up; wake when it goes LOW
  esp_sleep_enable_ext0_wakeup((gpio_num_t)KEY0, 0);
  esp_deep_sleep_start();
}

void loop() {}
