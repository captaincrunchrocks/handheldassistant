// T9 - Meeting recording: continuous mic -> IMA-ADPCM -> PSRAM backlog -> BLE stream.
// Proves the "record a whole meeting" path before any phone app exists.
// Receiver: tools/meeting_recv.py on the Pi 4B or a laptop (stands in for the iPhone).
//
// Press KEY0 to start a meeting, press again to stop. The receiver can also send
// "start" / "stop". Audio keeps recording when the link drops: up to ~8 min is held
// in PSRAM and sent when the receiver reconnects.
//
// Needs: core 3.x, board XIAO_ESP32S3_PLUS, PSRAM = OPI. Mic wired as in Stage 7.
//
// Packet (166 bytes, one BLE notify = 20 ms of audio):
//   uint16 seq | int16 pred | uint8 index | uint8 flags | 160 bytes ADPCM (320 samples)
//   flags bit0 = sent from backlog (late)

#include <ESP_I2S.h>
#include "driver/gpio.h"
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLE2902.h>
#include <atomic>
#include "ima_adpcm.h"

// No-rework mapping: the mic's data goes to GPIO8 (D9), which has nothing on it.
// GPIO41/42 keep the EE04's 300 pF NFC capacitors (C64/C65); only the ESP32 drives
// them, at full drive strength (set after i2s.begin).
#define PIN_BCLK 42   // J4 pin 2
#define PIN_WS   41   // J4 pin 1
#define PIN_DIN  8    // XIAO D9
#define KEY0     2

#define SVC_UUID    "7a1e0001-4d2b-4c1e-9b8a-6a5f00c0ffee"
#define AUDIO_UUID  "7a1e0002-4d2b-4c1e-9b8a-6a5f00c0ffee"   // notify: audio packets
#define STATUS_UUID "7a1e0003-4d2b-4c1e-9b8a-6a5f00c0ffee"   // notify: text status
#define CTRL_UUID   "7a1e0004-4d2b-4c1e-9b8a-6a5f00c0ffee"   // write: "start" / "stop"

const int RATE = 16000;
const int GAIN = 4;                 // use the value that worked in Stage 7
const int FRAME = 320;              // samples per packet (20 ms)
const int PKT = 6 + FRAME / 2;      // 166 bytes
const uint32_t SLOTS = 24000;       // backlog: 24000 x 20 ms = 8 min, ~4 MB of PSRAM
const int SEND_GAP_MS = 4;          // pause between notifies while catching up (tune)

I2SClass i2s;
uint8_t *ring = nullptr;
std::atomic<uint32_t> head{0}, tail{0};   // head: written by audio task; tail: by sender
std::atomic<bool> recording{false};
std::atomic<uint32_t> lostFull{0};        // packets dropped because the backlog was full
volatile int lastRms = 0;
uint16_t seq = 0;
uint32_t recStart = 0, sentTotal = 0;

BLECharacteristic *audioCh, *statusCh;
volatile bool connected = false;
volatile int pendingCmd = 0;              // 1 start, 2 stop (from BLE write)

float dc = 0;
inline int16_t convert(int32_t raw) {     // same as T6
  float x = (float)(raw >> 14);
  dc += 0.0005f * (x - dc);
  float y = (x - dc) / 4.0f * GAIN;
  if (y > 32767) y = 32767;
  if (y < -32768) y = -32768;
  return (int16_t)y;
}

// ---- audio task: never waits for BLE ----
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
    if (!recording) { st = ImaState(); continue; }

    uint32_t h = head.load(), t = tail.load();
    if (h - t >= SLOTS) { lostFull++; seq++; continue; }   // backlog full: drop this packet
    uint8_t *p = ring + (h % SLOTS) * PKT;
    p[0] = seq & 0xff; p[1] = seq >> 8;
    int16_t pr = (int16_t)st.pred;
    p[2] = pr & 0xff; p[3] = (uint16_t)pr >> 8;
    p[4] = (uint8_t)st.index; p[5] = 0;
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
  void onConnect(BLEServer *) override { connected = true; Serial.println("Receiver connected"); }
  void onDisconnect(BLEServer *s) override {
    connected = false;
    Serial.println("Receiver disconnected; still recording into the backlog");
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

void sendStatus(const char *fmt, ...) {
  char buf[160];
  va_list ap; va_start(ap, fmt); vsnprintf(buf, sizeof(buf), fmt, ap); va_end(ap);
  Serial.println(buf);
  if (connected) { statusCh->setValue((uint8_t *)buf, strlen(buf)); statusCh->notify(); }
}

void startMeeting() {
  if (recording) return;
  seq = 0; lostFull = 0; sentTotal = 0;
  tail.store(head.load());                // empty backlog
  recStart = millis();
  recording = true;
  sendStatus("start rate=%d codec=ima-adpcm frame=%d", RATE, FRAME);
}
void stopMeeting() {
  if (!recording) return;
  recording = false;
  sendStatus("stop dur=%us packets=%u", (millis() - recStart) / 1000, seq);
}

void setup() {
  Serial.begin(115200);
  uint32_t t0 = millis();
  while (!Serial && millis() - t0 < 3000) delay(10);
  pinMode(KEY0, INPUT_PULLUP);

  ring = (uint8_t *)ps_malloc(SLOTS * PKT);
  if (!ring) { Serial.println("FAIL: no PSRAM backlog (enable OPI PSRAM)"); while (1) delay(1000); }

  i2s.setPins(PIN_BCLK, PIN_WS, -1, PIN_DIN);
  if (!i2s.begin(I2S_MODE_STD, RATE, I2S_DATA_BIT_WIDTH_32BIT, I2S_SLOT_MODE_MONO, I2S_STD_SLOT_LEFT)) {
    Serial.println("FAIL: I2S init"); while (1) delay(1000);
  }
  gpio_set_drive_capability((gpio_num_t)PIN_BCLK, GPIO_DRIVE_CAP_3);   // strongest: drives C65
  gpio_set_drive_capability((gpio_num_t)PIN_WS, GPIO_DRIVE_CAP_3);     // drives C64

  BLEDevice::init("HA-Meeting");
  BLEDevice::setMTU(247);
  BLEServer *srv = BLEDevice::createServer();
  srv->setCallbacks(new ServerCB());
  BLEService *svc = srv->createService(SVC_UUID);
  audioCh = svc->createCharacteristic(AUDIO_UUID, BLECharacteristic::PROPERTY_NOTIFY);
  audioCh->addDescriptor(new BLE2902());
  audioCh->setCallbacks(new AudioCB());
  statusCh = svc->createCharacteristic(STATUS_UUID, BLECharacteristic::PROPERTY_NOTIFY);
  statusCh->addDescriptor(new BLE2902());
  BLECharacteristic *ctrl = svc->createCharacteristic(CTRL_UUID, BLECharacteristic::PROPERTY_WRITE);
  ctrl->setCallbacks(new CtrlCB());
  svc->start();
  BLEDevice::getAdvertising()->addServiceUUID(SVC_UUID);
  BLEDevice::startAdvertising();

  xTaskCreatePinnedToCore(audioTask, "audio", 8192, nullptr, 5, nullptr, 1);
  Serial.println("=== T9 meeting === advertising as HA-Meeting; KEY0 = start/stop");
}

void loop() {
  // KEY0: toggle on press (debounced)
  static bool lastKey = HIGH;
  static uint32_t keyT = 0;
  bool k = digitalRead(KEY0);
  if (k != lastKey && millis() - keyT > 50) {
    keyT = millis(); lastKey = k;
    if (k == LOW) { if (recording) stopMeeting(); else startMeeting(); }
  }
  if (pendingCmd == 1) { pendingCmd = 0; startMeeting(); }
  if (pendingCmd == 2) { pendingCmd = 0; stopMeeting(); }

  // Send from the backlog. Real time is 50 packets/s; catching up runs faster.
  if (connected) {
    for (int i = 0; i < 4; i++) {
      uint32_t t = tail.load(), h = head.load();
      if (t == h) break;
      uint8_t *p = ring + (t % SLOTS) * PKT;
      if (h - t > 2) p[5] |= 1;           // more than 40 ms behind: mark as late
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
    sendStatus("%s t=%us rms=%d backlog=%u (%.1fs) sent=%u lost_full=%u heap=%u",
               recording ? "rec" : "idle", recording ? (millis() - recStart) / 1000 : 0,
               lastRms, backlog, backlog * 0.02f, sentTotal, (unsigned)lostFull,
               (unsigned)ESP.getFreeHeap());
  }
  delay(1);
}
