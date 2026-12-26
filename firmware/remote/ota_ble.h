// Firmware update over BLE. The same file is in firmware/display and firmware/remote
// (CI checks that they match). Protocol: docs/spec.md, "Firmware updates".
//
// The whole image is received into PSRAM and its SHA-256 checked before flash is touched.
// Then the user must press the button on the device: anyone in radio range can connect,
// so nothing is installed without somebody at the device. After the restart the new
// firmware must link up again, or the bootloader goes back to the old one.
#pragma once
#include <Arduino.h>
#include <atomic>

#ifndef FW_VERSION
#define FW_VERSION "dev"
#endif

#define OTA_SVC_UUID  "7a1e0201-4d2b-4c1e-9b8a-6a5f00c0ffee"
#define OTA_CTRL_UUID "7a1e0202-4d2b-4c1e-9b8a-6a5f00c0ffee"   // write commands, notify replies
#define OTA_DATA_UUID "7a1e0203-4d2b-4c1e-9b8a-6a5f00c0ffee"   // write without response: u32 offset + bytes
#define OTA_INFO_UUID "7a1e0204-4d2b-4c1e-9b8a-6a5f00c0ffee"   // read: "display-p5 0.4.0;remote 0.4.0"

const uint32_t OTA_MAX = 0x300000;           // app partition size (app3M_fat9M_16MB)
const uint32_t OTA_ACK_EVERY = 1024;
const uint32_t OTA_IDLE_MS = 15000;          // no data for this long: give up
const uint32_t OTA_PRESS_MS = 120000;        // time to press the button

struct OtaCmd { char name[24]; char version[24]; uint32_t size; char sha[65]; };

inline bool otaParse(const char *s, OtaCmd &c) {
  memset(&c, 0, sizeof(c));
  unsigned long n = 0;
  if (sscanf(s, "begin name=%23s ver=%23s size=%lu sha256=%64s", c.name, c.version, &n, c.sha) != 4) return false;
  c.size = n;
  return n > 1024 && n <= OTA_MAX && strlen(c.sha) == 64;
}

// Holds one incoming image. onData() runs in the BLE task; everything else in loop().
class OtaImage {
 public:
  enum State : uint8_t { IDLE, RECV, READY };
  OtaCmd cmd;
  uint8_t *buf = nullptr;
  std::atomic<uint8_t> state{IDLE};
  std::atomic<uint32_t> got{0};
  std::atomic<bool> ackDue{false};
  uint32_t lastAck = 0;
  std::atomic<uint32_t> lastData{0};

  bool begin(const OtaCmd &c) {
    reset();
    cmd = c;
    buf = (uint8_t *)ps_malloc(c.size);
    if (!buf) return false;
    got = 0; lastAck = 0; lastData = millis();
    ackDue = true;
    state = RECV;
    return true;
  }
  void onData(const uint8_t *d, size_t len) {
    if (state != RECV || len < 5) return;
    uint32_t off = d[0] | d[1] << 8 | d[2] << 16 | (uint32_t)d[3] << 24;
    uint32_t n = len - 4, g = got.load();
    if (off != g || n > cmd.size - g) { ackDue = true; return; }  // lost or repeated: say where we are
    memcpy(buf + g, d + 4, n);
    got = g + n;
    lastData = millis();
  }
  // The offset to acknowledge now, or -1.
  int64_t ackNow() {
    uint32_t g = got.load();
    static uint32_t lastMs = 0;
    bool gap = ackDue.load() && millis() - lastMs > 100;
    if (g - lastAck < OTA_ACK_EVERY && g != cmd.size && !gap) return -1;
    if (g == lastAck && !gap) return -1;
    ackDue = false; lastAck = g; lastMs = millis();
    return g;
  }
  bool complete() { return state == RECV && got == cmd.size; }
  bool stalled() { return state == RECV && millis() - lastData > OTA_IDLE_MS; }
  void reset() {
    state = IDLE;
    if (buf) { delay(20); free(buf); buf = nullptr; }   // let a running onData() finish
  }
};

#ifdef ARDUINO_ARCH_ESP32
#include <Update.h>
#include <esp_ota_ops.h>
#include <esp_task_wdt.h>
#include <mbedtls/sha256.h>

// Arduino would mark a new image good at once. Here it must first run for 20 s AND have its
// Bluetooth link back, because that link is the only way to repair it without a PC. If the
// link hasn't come back in 10 minutes, restart: the bootloader then starts the old image.
extern "C" bool verifyRollbackLater() { return true; }

inline void otaMarkGood(bool linked, bool idle) {   // call from loop()
  static bool done = false;
  if (done || millis() < 20000) return;
  esp_ota_img_states_t st;
  if (esp_ota_get_state_partition(esp_ota_get_running_partition(), &st) != ESP_OK || st != ESP_OTA_IMG_PENDING_VERIFY) { done = true; return; }
  if (linked) { done = true; esp_ota_mark_app_valid_cancel_rollback(); Serial.println("update: confirmed"); }
  else if (idle && millis() > 600000) { Serial.println("update: no link, going back"); delay(100); ESP.restart(); }
}

// Restarts the board if loop() hangs for 90 s, since nobody can plug in a PC to look.
inline void hangGuard() {
  esp_task_wdt_config_t c = {.timeout_ms = 90000, .idle_core_mask = 1, .trigger_panic = true};
  esp_task_wdt_reconfigure(&c);
  enableLoopWDT();
}

inline bool otaShaOk(const OtaImage &im) {
  uint8_t h[32]; char hex[65];
  mbedtls_sha256(im.buf, im.cmd.size, h, 0);
  for (int i = 0; i < 32; i++) sprintf(hex + i * 2, "%02x", h[i]);
  return !strcasecmp(hex, im.cmd.sha);
}

// Writes the image to the spare slot. nullptr = fine, restart now.
inline const char *otaFlash(const OtaImage &im) {
  if (!Update.begin(im.cmd.size)) return Update.errorString();
  if (Update.write(im.buf, im.cmd.size) != im.cmd.size) { Update.abort(); return Update.errorString(); }
  if (!Update.end(true)) return Update.errorString();
  return nullptr;
}
#endif
