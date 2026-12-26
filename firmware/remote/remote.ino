// Remote firmware (promoted from bench R1, plus updates over BLE).
// Remote mic: push-to-talk and meeting audio -> IMA-ADPCM -> BLE notify.
// Runs on the ESP32-S3-1N16R8 dev board (ESP32-S3-DevKitC-1 clone) with the
// SPH0645 mic and a 12 mm push button. The EE04 (T10_relay) connects to it.
//
// Button:
//   hold (> 400 ms)  push-to-talk: records while held, clip ends on release (30 s cap)
//   tap  (< 400 ms)  start a meeting; tap again to stop
// Recording starts on press, so push-to-talk never loses its first word. A tap
// throws away the few hundred ms it recorded and toggles the meeting instead.
//
// Board settings (Arduino IDE, core 3.x):
//   Board "ESP32S3 Dev Module", Flash Size 16MB, PSRAM "OPI PSRAM",
//   USB CDC On Boot "Enabled" when you use the port marked USB (native);
//   Partition Scheme "16M Flash (3MB APP/9.9MB FATFS)",
//   use the port marked COM/UART to see Serial with CDC disabled.
//
// Packet (166 bytes, one notify = 20 ms), same as T9:
//   uint16 seq | int16 pred | uint8 index | uint8 flags | 160 bytes ADPCM
//   flags bit0 = sent late (from backlog), bit1 = push-to-talk clip
// Status lines (text notify) start with "start" / "stop" so tools/meeting_recv.py
// opens and closes a WAV file for each clip or meeting.

#include <ESP_I2S.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLE2902.h>
#include <atomic>
#include "ima_adpcm.h"
#include "ota_ble.h"

#define FW_NAME "remote"

// Remote wiring (see docs/wiring.md, section 5)
#define PIN_BCLK 4
#define PIN_WS   5
#define PIN_DIN  6
#define PIN_BTN  7      // button to GND, internal pull-up

#define R_SVC_UUID    "7a1e0101-4d2b-4c1e-9b8a-6a5f00c0ffee"
#define R_AUDIO_UUID  "7a1e0102-4d2b-4c1e-9b8a-6a5f00c0ffee"   // notify: audio packets
#define R_STATUS_UUID "7a1e0103-4d2b-4c1e-9b8a-6a5f00c0ffee"   // notify: text status
#define R_CTRL_UUID   "7a1e0104-4d2b-4c1e-9b8a-6a5f00c0ffee"   // write: "start" / "stop"

const int RATE = 16000;
const int GAIN = 4;
const int FRAME = 320;
const int PKT = 6 + FRAME / 2;      // 166
const uint32_t SLOTS = 24000;       // 8 min backlog, ~4 MB PSRAM
const uint32_t TAP_MS = 400;
const uint32_t CLIP_MAX_MS = 30000;
const int SEND_GAP_MS = 4;

enum Mode : uint8_t { IDLE, PTT, MEETING };

I2SClass i2s;
uint8_t *ring = nullptr;
std::atomic<uint32_t> head{0}, tail{0};
std::atomic<uint8_t> mode{IDLE};
std::atomic<uint32_t> lostFull{0};
volatile int lastRms = 0;
uint16_t seq = 0;
uint32_t recStart = 0, sentTotal = 0;

BLECharacteristic *audioCh, *statusCh;
volatile bool connected = false;
volatile int pendingCmd = 0;

void led(uint8_t r, uint8_t g, uint8_t b) {
#ifdef RGB_BUILTIN
  rgbLedWrite(RGB_BUILTIN, r, g, b);   // on-board WS2812 (GPIO48 or 38 on most clones)
#endif
}

float dc = 0;
inline int16_t convert(int32_t raw) {
  float x = (float)(raw >> 14);
  dc += 0.0005f * (x - dc);
  float y = (x - dc) / 4.0f * GAIN;
  if (y > 32767) y = 32767;
  if (y < -32768) y = -32768;
  return (int16_t)y;
}

void audioTask(void *) {
  static int32_t raw[FRAME];
  static int16_t pcm[FRAME];
  ImaState st;
  size_t have = 0;
  for (;;) {
    size_t n = i2s.readBytes((char *)raw + have * 4, (FRAME - have) * 4) / 4;
    have += n;
    if (have < FRAME) continue;
    have = 0;
    double sum = 0;
    for (int i = 0; i < FRAME; i++) { pcm[i] = convert(raw[i]); sum += (double)pcm[i] * pcm[i]; }
    lastRms = (int)sqrt(sum / FRAME);
    uint8_t m = mode.load();
    if (m == IDLE) { st = ImaState(); continue; }

    uint32_t h = head.load(), t = tail.load();
    if (h - t >= SLOTS) { lostFull++; seq++; continue; }
    uint8_t *p = ring + (h % SLOTS) * PKT;
    p[0] = seq & 0xff; p[1] = seq >> 8;
    int16_t pr = (int16_t)st.pred;
    p[2] = pr & 0xff; p[3] = (uint16_t)pr >> 8;
    p[4] = (uint8_t)st.index;
    p[5] = (m == PTT) ? 2 : 0;
    ima_encode(st, pcm, FRAME, p + 6);
    seq++;
    head.store(h + 1);
  }
}

// The BLE library calls onStatus() from inside notify(), so sendOk says whether that
// packet was really handed over. It isn't when nobody has subscribed yet or the radio's
// queue is full; the packet then stays in the backlog and is tried again.
volatile bool sendOk = false;
class AudioCB : public BLECharacteristicCallbacks {
  void onStatus(BLECharacteristic *, Status s, uint32_t) override { sendOk = (s == SUCCESS_NOTIFY); }
};

class ServerCB : public BLEServerCallbacks {
  void onConnect(BLEServer *) override { connected = true; Serial.println("Display connected"); }
  void onDisconnect(BLEServer *s) override {
    connected = false;
    Serial.println("Display disconnected; audio stays in the backlog");
    s->startAdvertising();
  }
};
class CtrlCB : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *c) override {
    String v = c->getValue();
    if (v == "start") pendingCmd = 1;
    else if (v == "stop") pendingCmd = 2;
  }
};


// ---------- firmware update ----------
OtaImage ota;
BLECharacteristic *otaCtrl, *otaInfo;
char otaCmd[180];
std::atomic<bool> otaCmdNew{false}, otaAbort{false};
uint32_t otaReadyAt = 0;
class OtaCtrlCB : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *c) override {
    String v = c->getValue();
    if (v == "abort") { otaAbort = true; return; }
    if (otaCmdNew) return;
    strlcpy(otaCmd, v.c_str(), sizeof(otaCmd));
    otaCmdNew = true;
  }
};
class OtaDataCB : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *c) override { ota.onData(c->getData(), c->getLength()); }
};
void otaSay(const char *fmt, ...) {
  char b[120];
  va_list ap; va_start(ap, fmt); vsnprintf(b, sizeof(b), fmt, ap); va_end(ap);
  if (strncmp(b, "ack", 3)) Serial.printf("update: %s\n", b);
  otaCtrl->setValue((uint8_t *)b, strlen(b)); otaCtrl->notify();
}
void otaFail(const char *why) { otaSay("err %s", why); ota.reset(); }
void otaSetup(BLEServer *srv) {
  BLEService *s = srv->createService(OTA_SVC_UUID);
  otaCtrl = s->createCharacteristic(OTA_CTRL_UUID, BLECharacteristic::PROPERTY_WRITE | BLECharacteristic::PROPERTY_NOTIFY);
  otaCtrl->addDescriptor(new BLE2902());
  otaCtrl->setCallbacks(new OtaCtrlCB());
  BLECharacteristic *d = s->createCharacteristic(OTA_DATA_UUID, BLECharacteristic::PROPERTY_WRITE_NR | BLECharacteristic::PROPERTY_WRITE);   // Bluefy only writes with a response
  d->setCallbacks(new OtaDataCB());
  otaInfo = s->createCharacteristic(OTA_INFO_UUID, BLECharacteristic::PROPERTY_READ);
  otaInfo->setValue(FW_NAME " " FW_VERSION);
  s->start();
}

// Returns true while an update owns the device (no recording, no status lines).
bool otaLoop() {
  otaMarkGood(connected, mode == IDLE);
  if (otaAbort.exchange(false)) { if (ota.state != OtaImage::IDLE) otaFail("cancelled"); }
  if (!connected && ota.state != OtaImage::IDLE) ota.reset();
  if (otaCmdNew) {
    OtaCmd c;
    if (!otaParse(otaCmd, c)) otaFail("bad request");
    else if (strcmp(c.name, FW_NAME)) otaFail("wrong firmware for this device");
    else if (mode != IDLE) otaFail("busy recording");
    else if (!ota.begin(c)) otaFail("no memory");
    otaCmdNew = false;
  }
  if (ota.state == OtaImage::RECV) {
    int64_t a = ota.ackNow();
    if (a >= 0) otaSay("ack %u", (unsigned)a);
    if (ota.stalled()) otaFail("timed out");
    else if (ota.complete()) {
      if (!otaShaOk(ota)) otaFail("checksum mismatch");
      else { ota.state = OtaImage::READY; otaReadyAt = millis(); otaSay("press"); }
    }
  } else if (ota.state == OtaImage::READY) {
    led(0, 0, (millis() / 300) % 2 ? 24 : 0);                // blinking blue: press to install
    static uint32_t downAt = 0;
    if (digitalRead(PIN_BTN) == HIGH) downAt = 0;
    else if (!downAt) downAt = millis();
    if (downAt && millis() - downAt > 50) {
      otaSay("flashing"); led(16, 8, 0);
      const char *e = otaFlash(ota);
      if (e) { otaFail(e); led(0, 0, 0); while (digitalRead(PIN_BTN) == LOW) delay(10); }
      else { otaSay("done"); delay(800); ESP.restart(); }
    } else if (millis() - otaReadyAt > OTA_PRESS_MS) otaFail("button not pressed");
    if (ota.state == OtaImage::IDLE) led(0, 0, 0);
  }
  return ota.state != OtaImage::IDLE;
}

void sendStatus(const char *fmt, ...) {
  char buf[160];
  va_list ap; va_start(ap, fmt); vsnprintf(buf, sizeof(buf), fmt, ap); va_end(ap);
  Serial.println(buf);
  if (connected) { statusCh->setValue((uint8_t *)buf, strlen(buf)); statusCh->notify(); }
}

void beginRec(Mode m) {
  seq = 0; lostFull = 0; sentTotal = 0;
  tail.store(head.load());
  recStart = millis();
  mode = m;
}

// The clip is announced only once it is known to be push-to-talk (held past TAP_MS),
// so a tap never produces an empty file on the receiver.
void announce(Mode m) {
  sendStatus("start mode=%s rate=%d codec=ima-adpcm frame=%d",
             m == PTT ? "ptt" : "meeting", RATE, FRAME);
}
void endRec() {
  Mode m = (Mode)mode.load();
  if (m == IDLE) return;
  mode = IDLE;
  sendStatus("stop mode=%s dur=%us packets=%u", m == PTT ? "ptt" : "meeting",
             (millis() - recStart) / 1000, seq);
  led(0, 0, 0);
}
void discardRec() {             // a tap: drop what the press recorded
  mode = IDLE;
  tail.store(head.load());
}

void setup() {
  Serial.begin(115200);
  uint32_t t0 = millis();
  while (!Serial && millis() - t0 < 3000) delay(10);
  hangGuard();
  pinMode(PIN_BTN, INPUT_PULLUP);
  led(0, 0, 8);

  ring = (uint8_t *)ps_malloc(SLOTS * PKT);
  if (!ring) { Serial.println("FAIL: no PSRAM (set PSRAM to OPI PSRAM)"); while (1) delay(1000); }

  i2s.setPins(PIN_BCLK, PIN_WS, -1, PIN_DIN);
  if (!i2s.begin(I2S_MODE_STD, RATE, I2S_DATA_BIT_WIDTH_32BIT, I2S_SLOT_MODE_MONO, I2S_STD_SLOT_LEFT)) {
    Serial.println("FAIL: I2S init"); while (1) delay(1000);
  }

  BLEDevice::init("HA-Talk");
  BLEDevice::setMTU(247);
  BLEServer *srv = BLEDevice::createServer();
  srv->setCallbacks(new ServerCB());
  BLEService *svc = srv->createService(R_SVC_UUID);
  audioCh = svc->createCharacteristic(R_AUDIO_UUID, BLECharacteristic::PROPERTY_NOTIFY);
  audioCh->addDescriptor(new BLE2902());
  audioCh->setCallbacks(new AudioCB());
  statusCh = svc->createCharacteristic(R_STATUS_UUID, BLECharacteristic::PROPERTY_NOTIFY);
  statusCh->addDescriptor(new BLE2902());
  BLECharacteristic *ctrl = svc->createCharacteristic(R_CTRL_UUID, BLECharacteristic::PROPERTY_WRITE);
  ctrl->setCallbacks(new CtrlCB());
  svc->start();
  otaSetup(srv);
  BLEDevice::getAdvertising()->addServiceUUID(R_SVC_UUID);
  BLEDevice::startAdvertising();

  xTaskCreatePinnedToCore(audioTask, "audio", 8192, nullptr, 5, nullptr, 1);
  Serial.println("=== remote " FW_VERSION " === advertising as HA-Talk; hold = talk, tap = meeting");
  led(0, 0, 0);
}

void loop() {
  if (otaLoop()) { delay(1); return; }
  // ---- button: press starts recording at once; release decides tap vs hold ----
  static bool last = HIGH, held = false;
  static uint32_t edgeT = 0, pressT = 0;
  bool b = digitalRead(PIN_BTN);
  if (b != last && millis() - edgeT > 30) {
    edgeT = millis(); last = b;
    if (b == LOW) {                                   // pressed
      pressT = millis(); held = false;
      if (mode == IDLE) beginRec(PTT);
    } else {                                          // released
      uint32_t dur = millis() - pressT;
      if (mode == MEETING) {
        if (dur < TAP_MS) endRec();                   // tap during a meeting: stop it
      } else if (mode == PTT) {
        if (held) endRec();                           // end of push-to-talk clip
        else { discardRec(); beginRec(MEETING); announce(MEETING); led(16, 0, 0); }
      }
    }
  }
  if (b == LOW && mode == PTT && !held && millis() - pressT >= TAP_MS) {
    held = true; announce(PTT); led(0, 16, 0);        // now known to be push-to-talk
  }
  if (mode == PTT && held && millis() - recStart > CLIP_MAX_MS) endRec();

  if (pendingCmd == 1) { pendingCmd = 0; if (mode == IDLE) { beginRec(MEETING); announce(MEETING); led(16, 0, 0); } }
  if (pendingCmd == 2) { pendingCmd = 0; endRec(); }

  // ---- send: hold back a PTT clip's packets until it is announced ----
  bool canSend = !(mode == PTT && !held);
  if (connected && canSend) {
    for (int i = 0; i < 4; i++) {
      uint32_t t = tail.load(), h = head.load();
      if (t == h) break;
      uint8_t *p = ring + (t % SLOTS) * PKT;
      if (h - t > 2) p[5] |= 1;
      audioCh->setValue(p, PKT);
      sendOk = false;
      audioCh->notify();
      if (!sendOk) break;                 // not sent: keep it and retry
      tail.store(t + 1);
      sentTotal++;
      delay(SEND_GAP_MS);
    }
  }

  static uint32_t lastStat = 0;
  if (millis() - lastStat >= 2000) {
    lastStat = millis();
    uint32_t backlog = head.load() - tail.load();
    const char *ms = mode == MEETING ? "rec" : mode == PTT ? "ptt" : "idle";
    sendStatus("%s t=%us rms=%d backlog=%u (%.1fs) sent=%u lost_full=%u heap=%u",
               ms, mode != IDLE ? (millis() - recStart) / 1000 : 0, lastRms, backlog,
               backlog * 0.02f, sentTotal, (unsigned)lostFull, (unsigned)ESP.getFreeHeap());
  }
  delay(1);
}
