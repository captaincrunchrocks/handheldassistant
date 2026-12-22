// T5 - Mic pin check (BEFORE wiring the mic). No rework needed: C64/C65 stay on.
// Drives one pin HIGH at a time for 4 s; the others LOW. Measure each with a
// multimeter to GND: J4 pin 1 = GPIO41, J4 pin 2 = GPIO42, XIAO D9 = GPIO8.

struct P { int gpio; const char *where; };
const P PINS[3] = {
  {41, "J4 pin 1 (mic LRCL/WS)"},
  {42, "J4 pin 2 (mic BCLK)"},
  {8,  "XIAO D9  (mic DOUT)"},
};

void setup() {
  Serial.begin(115200);
  uint32_t t0 = millis();
  while (!Serial && millis() - t0 < 5000) delay(10);
  for (auto &p : PINS) { pinMode(p.gpio, OUTPUT); digitalWrite(p.gpio, LOW); }
  Serial.println("=== T5 pins === expect ~3.3 V on the named pad, ~0 V on the other two");
}

void loop() {
  for (int i = 0; i < 3; i++) {
    for (int j = 0; j < 3; j++) digitalWrite(PINS[j].gpio, j == i ? HIGH : LOW);
    Serial.printf("HIGH now: GPIO%-2d -> %s\n", PINS[i].gpio, PINS[i].where);
    delay(4000);
  }
}
