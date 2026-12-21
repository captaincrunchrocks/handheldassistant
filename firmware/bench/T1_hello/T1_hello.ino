// T1 - Hello: proves USB, flashing, serial, flash size and PSRAM.
// Board: XIAO_ESP32S3_PLUS, PSRAM: OPI PSRAM, USB CDC On Boot: Enabled.

void setup() {
  Serial.begin(115200);
  uint32_t t0 = millis();
  while (!Serial && millis() - t0 < 5000) delay(10);

  Serial.println();
  Serial.println("=== T1 hello ===");
  Serial.printf("Chip      : %s rev %d, %d cores, %d MHz\n",
                ESP.getChipModel(), ESP.getChipRevision(), ESP.getChipCores(), ESP.getCpuFreqMHz());
  Serial.printf("Flash     : %u MB\n", ESP.getFlashChipSize() / (1024 * 1024));
  Serial.printf("PSRAM     : %u KB total, %u KB free\n", ESP.getPsramSize() / 1024, ESP.getFreePsram() / 1024);
  Serial.printf("Heap      : %u KB free\n", ESP.getFreeHeap() / 1024);
  Serial.printf("MAC       : %s\n", String(ESP.getEfuseMac(), HEX).c_str());

  // PSRAM write/read check: 1 MB
  const size_t N = 1024 * 1024;
  uint8_t *p = (uint8_t *)ps_malloc(N);
  if (!p) {
    Serial.println("PSRAM test: FAIL (ps_malloc returned NULL - is PSRAM enabled in Tools?)");
  } else {
    for (size_t i = 0; i < N; i++) p[i] = (uint8_t)(i * 7 + 3);
    size_t bad = 0;
    for (size_t i = 0; i < N; i++) if (p[i] != (uint8_t)(i * 7 + 3)) bad++;
    Serial.printf("PSRAM test: %s (%u bad bytes)\n", bad ? "FAIL" : "PASS", bad);
    free(p);
  }
  Serial.println("Done. Expect: PSRAM ~8192 KB, test PASS.");
}

void loop() {
  static uint32_t n = 0;
  Serial.printf("alive %u\n", n++);
  delay(2000);
}
