// T4 - Battery voltage: GPIO1 reads VBAT through a 10k/10k divider, enabled by GPIO6
// (load switch, HIGH = on). Compare the printout with a multimeter on the battery.

#define VBAT_PIN 1
#define ADC_EN   6

float readVbat() {
  digitalWrite(ADC_EN, HIGH);
  delay(10);                                    // let the divider settle (Seeed wiki)
  uint32_t mv = 0;
  for (int i = 0; i < 16; i++) mv += analogReadMilliVolts(VBAT_PIN);
  digitalWrite(ADC_EN, LOW);                    // stop the divider draining the battery
  return (mv / 16.0f) * 2.0f / 1000.0f;         // 2:1 divider
}

float readVbatWiki() {                          // Seeed wiki's formula, for comparison
  digitalWrite(ADC_EN, HIGH);
  delay(10);
  analogReadResolution(12);
  int raw = analogRead(VBAT_PIN);
  digitalWrite(ADC_EN, LOW);
  return raw / 4096.0f * 7.16f;
}

void setup() {
  Serial.begin(115200);
  uint32_t t0 = millis();
  while (!Serial && millis() - t0 < 5000) delay(10);
  pinMode(ADC_EN, OUTPUT);
  digitalWrite(ADC_EN, LOW);
  Serial.println("=== T4 battery === every 5 s: calibrated mV method | wiki formula");
}

void loop() {
  Serial.printf("t=%5lus  VBAT=%.3f V  (wiki formula %.3f V)\n", millis() / 1000, readVbat(), readVbatWiki());
  delay(5000);
}
