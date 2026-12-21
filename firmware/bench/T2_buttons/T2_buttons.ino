// T2 - Buttons: KEY0 (GPIO2), KEY1 (GPIO3), KEY2 (GPIO5). Active-low, pull-ups on board.

const int KEYS[3] = {2, 3, 5};
const char *NAMES[3] = {"KEY0 (talk)", "KEY1 (up)", "KEY2 (down)"};
bool last[3];
uint32_t downAt[3];
uint32_t count[3] = {0, 0, 0};

void setup() {
  Serial.begin(115200);
  uint32_t t0 = millis();
  while (!Serial && millis() - t0 < 5000) delay(10);
  for (int i = 0; i < 3; i++) {
    pinMode(KEYS[i], INPUT_PULLUP);
    last[i] = digitalRead(KEYS[i]);
  }
  Serial.println("=== T2 buttons === press each key 5 times, then hold each for 2 s");
  for (int i = 0; i < 3; i++)
    Serial.printf("%s idle level: %s\n", NAMES[i], last[i] ? "HIGH (ok)" : "LOW (FAULT: stuck pressed?)");
}

void loop() {
  for (int i = 0; i < 3; i++) {
    bool now = digitalRead(KEYS[i]);
    if (now != last[i]) {
      delay(20);                       // debounce
      now = digitalRead(KEYS[i]);
      if (now == last[i]) continue;
      last[i] = now;
      if (now == LOW) {
        downAt[i] = millis();
        count[i]++;
        Serial.printf("%s DOWN  (#%u)\n", NAMES[i], count[i]);
      } else {
        Serial.printf("%s UP    held %u ms\n", NAMES[i], millis() - downAt[i]);
      }
    }
  }
}
