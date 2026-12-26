// Display firmware (promoted from bench T10, plus updates over BLE for itself and the remote).
// EE04 relay: remote (HA-Talk) -> EE04 -> phone / Pi (HA-Meeting).
// The EE04 is a BLE central to the remote and a BLE peripheral to the phone at the
// same time. Audio packets are passed through unchanged (no decode on the EE04) and
// buffered in PSRAM, so a phone that drops out loses nothing for up to ~8 min.
// The phone side uses the same service as T9, so tools/meeting_recv.py works as-is.
//
// Screen: the calendar, the tasks and the latest notes (calendar.h), in Latin or Arabic
// (text.h). The phone writes the text to SCREEN_UUID in chunks. First byte of each write:
// 1 = first chunk, 0 = more, 2 = last chunk (3 = first and last). The lines are listed at
// parse() in calendar.h. The phone sends a week, so the display moves on by itself at midnight.
//
// The bottom strip shows the links and "Listening..." or "REC mm:ss". KEY0 on the EE04
// (marked KEY1) shows the next page of the same section. KEY1 (marked KEY2), or "page 0" (calendar),
// "page 1" (tasks) or "page 2" (notes) from the phone, changes the section. KEY2 (marked KEY3) locks
// the screen, and so do 5 minutes without use, once the phone has set a code. See "lock" below.
//
// Needs: core 3.x, board XIAO_ESP32S3_PLUS, PSRAM = OPI, Partition Scheme
// "16M Flash (3MB APP/9.9MB FATFS)", GxEPD2 library.
// Set PANEL to the value that worked in Stage 4 (T3_display).

#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEClient.h>
#include <BLE2902.h>
#include <atomic>
#include <GxEPD2_BW.h>
#include <Preferences.h>
#include <esp_partition.h>
#include "calendar.h"

#ifndef PANEL
#define PANEL 5
#endif
// 5 = GxEPD2_583_T8, 6 = GxEPD2_583_GDEQ0583T31 (see T3_display)

#include "ota_ble.h"
#if PANEL == 6
#define FW_NAME "display-p6"
#else
#define FW_NAME "display-p5"
#endif

#define EPD_CS   44
#define EPD_DC   10
#define EPD_RST  38
#define EPD_BUSY 4
#define EPD_SCK  7
#define EPD_MOSI 9
#define EPD_PWR  43
#define KEY0     2       // marked KEY1: next page of the section, install an update
#define KEY1     3       // marked KEY2: next section
#define KEY2     5       // marked KEY3: lock the screen

#if PANEL == 6
GxEPD2_BW<GxEPD2_583_GDEQ0583T31, GxEPD2_583_GDEQ0583T31::HEIGHT> display(GxEPD2_583_GDEQ0583T31(EPD_CS, EPD_DC, EPD_RST, EPD_BUSY));
#else
GxEPD2_BW<GxEPD2_583_T8, GxEPD2_583_T8::HEIGHT> display(GxEPD2_583_T8(EPD_CS, EPD_DC, EPD_RST, EPD_BUSY));
#endif

// Remote side (R1_remote)
static BLEUUID R_SVC("7a1e0101-4d2b-4c1e-9b8a-6a5f00c0ffee");
static BLEUUID R_AUDIO("7a1e0102-4d2b-4c1e-9b8a-6a5f00c0ffee");
static BLEUUID R_STATUS("7a1e0103-4d2b-4c1e-9b8a-6a5f00c0ffee");
static BLEUUID R_CTRL("7a1e0104-4d2b-4c1e-9b8a-6a5f00c0ffee");
// Phone side (same as T9_meeting)
#define SVC_UUID    "7a1e0001-4d2b-4c1e-9b8a-6a5f00c0ffee"
#define AUDIO_UUID  "7a1e0002-4d2b-4c1e-9b8a-6a5f00c0ffee"
#define STATUS_UUID "7a1e0003-4d2b-4c1e-9b8a-6a5f00c0ffee"
#define CTRL_UUID   "7a1e0004-4d2b-4c1e-9b8a-6a5f00c0ffee"
#define SCREEN_UUID "7a1e0005-4d2b-4c1e-9b8a-6a5f00c0ffee"   // write: Today screen text (chunked)

const int PKT = 166;
const uint32_t SLOTS = 24000;          // 8 min of 20 ms packets
const int SEND_GAP_MS = 4;
const uint32_t REC_DRAW_MS = 10000;    // meeting timer: each redraw is a visible e-ink refresh

uint8_t *ring = nullptr;
std::atomic<uint32_t> head{0}, tail{0};
std::atomic<uint32_t> fromRemote{0}, lostFull{0};
uint32_t sentTotal = 0;

// status lines from the remote, queued for the phone and the screen
QueueHandle_t statusQ;
struct Line { char s[160]; };

// link state
volatile bool phoneUp = false, remoteUp = false;
BLEClient *rClient = nullptr;
BLERemoteCharacteristic *rCtrl = nullptr;
BLEAdvertisedDevice *found = nullptr;
BLECharacteristic *audioCh, *statusCh;
volatile int pageCmd = 0;
// Keys are read by interrupts, because loop() can be busy for seconds. A press counts only after
// 50 ms without a change, so the contacts bouncing on release is not a second press.
struct Key { int pin; volatile bool hit; volatile uint32_t last; } keyMore{KEY0, false, 0}, keySection{KEY1, false, 0}, keyLock{KEY2, false, 0};
void IRAM_ATTR onKey(void *a) {
  Key *k = (Key *)a;
  uint32_t n = millis();
  if (digitalRead(k->pin) == LOW && n - k->last > 50) k->hit = true;
  k->last = n;
}
volatile int pendingPhoneCmd = 0;      // 1 start, 2 stop

// ---------- lock ----------
// The phone switches the lock on and checks the spoken code; the display never knows the code.
// It keeps "on" through a restart, and then starts locked. This hides the screen from people
// passing by. It is not protection against someone who opens the box or talks to it over Bluetooth.
#define LOCK_MS 300000                 // not used for 5 minutes
enum LockCmd { L_NONE, L_SET, L_OFF, L_NOW, L_OPEN, L_NO, L_NET };
volatile int lockCmd = L_NONE;
bool lockOn = false, locked = false, fullNext = false;
uint32_t usedAt = 0, sayAt = 0, sayFor = 0;
const char *say = nullptr;             // a short message in the strip, for `sayFor` ms
uint8_t *pic = nullptr, *picIn = nullptr;
size_t picLen = 0, picInLen = 0;
volatile bool picNew = false;

// what the screen should show
enum Ui { UI_IDLE, UI_PTT, UI_MEETING };
volatile Ui ui = UI_IDLE;
uint32_t uiSince = 0;
bool uiDirty = true;

// Today screen text from the phone
String screenBuf, screenText;
volatile bool screenDirty = false;
SemaphoreHandle_t screenLock;   // a mutex, not a spinlock: String allocates

// firmware updates: the remote's replies while the display passes an image on to it
BLERemoteCharacteristic *rOtaCtrl = nullptr, *rOtaData = nullptr;
QueueHandle_t rOtaQ;
std::atomic<uint32_t> rAck{0};
char remoteInfo[48] = "";
volatile bool infoDirty = false;
void onRemoteOta(BLERemoteCharacteristic *, uint8_t *data, size_t len, bool) {
  Line l;
  len = len < sizeof(l.s) - 1 ? len : sizeof(l.s) - 1;
  memcpy(l.s, data, len); l.s[len] = 0;
  if (!strncmp(l.s, "ack ", 4)) rAck = strtoul(l.s + 4, nullptr, 10) + 1;   // +1: 0 = none yet
  else xQueueSend(rOtaQ, &l, 0);
}

// ---------- remote (central) ----------
void onRemoteAudio(BLERemoteCharacteristic *, uint8_t *data, size_t len, bool) {
  if (len != PKT) return;
  uint32_t h = head.load(), t = tail.load();
  if (h - t >= SLOTS) { lostFull++; return; }
  memcpy(ring + (h % SLOTS) * PKT, data, PKT);
  head.store(h + 1);
  fromRemote++;
}
void onRemoteStatus(BLERemoteCharacteristic *, uint8_t *data, size_t len, bool) {
  Line l;
  len = len < sizeof(l.s) - 1 ? len : sizeof(l.s) - 1;
  memcpy(l.s, data, len); l.s[len] = 0;
  xQueueSend(statusQ, &l, 0);
}

class ClientCB : public BLEClientCallbacks {
  void onConnect(BLEClient *) override {}
  void onDisconnect(BLEClient *) override { remoteUp = false; rCtrl = rOtaCtrl = rOtaData = nullptr; remoteInfo[0] = 0; infoDirty = true; uiDirty = true; }
};

class ScanCB : public BLEAdvertisedDeviceCallbacks {
  void onResult(BLEAdvertisedDevice dev) override {
    if (dev.haveServiceUUID() && dev.isAdvertisingService(R_SVC)) {
      BLEDevice::getScan()->stop();
      found = new BLEAdvertisedDevice(dev);
    }
  }
};

bool connectRemote() {
  if (!found) return false;
  if (!rClient) { rClient = BLEDevice::createClient(); rClient->setClientCallbacks(new ClientCB()); }
  bool ok = rClient->connect(found);
  delete found; found = nullptr;
  if (!ok) return false;
  rClient->setMTU(247);
  rClient->getServices();      // look again: after an update the remote may offer more than before
  BLERemoteService *svc = rClient->getService(R_SVC);
  if (!svc) { rClient->disconnect(); return false; }
  BLERemoteCharacteristic *a = svc->getCharacteristic(R_AUDIO);
  BLERemoteCharacteristic *s = svc->getCharacteristic(R_STATUS);
  rCtrl = svc->getCharacteristic(R_CTRL);
  if (!a || !s) { rClient->disconnect(); return false; }
  s->registerForNotify(onRemoteStatus);
  a->registerForNotify(onRemoteAudio);
  BLERemoteService *os = rClient->getService(BLEUUID(OTA_SVC_UUID));   // absent on older firmware
  if (os) {
    rOtaCtrl = os->getCharacteristic(BLEUUID(OTA_CTRL_UUID));
    rOtaData = os->getCharacteristic(BLEUUID(OTA_DATA_UUID));
    if (rOtaCtrl) rOtaCtrl->registerForNotify(onRemoteOta);
    BLERemoteCharacteristic *i = os->getCharacteristic(BLEUUID(OTA_INFO_UUID));
    if (i) strlcpy(remoteInfo, i->readValue().c_str(), sizeof(remoteInfo));
  }
  infoDirty = true;
  remoteUp = true; uiDirty = true;
  Serial.println("Remote connected");
  return true;
}

void remoteCmd(const char *c) {
  if (remoteUp && rCtrl) rCtrl->writeValue((uint8_t *)c, strlen(c), true);
}

// ---------- phone (peripheral) ----------
// The BLE library calls onStatus() from inside notify(), so sendOk says whether that
// packet was really handed over. It isn't when nobody has subscribed yet or the radio's
// queue is full; the packet then stays in the backlog and is tried again.
volatile bool sendOk = false;
class AudioCB : public BLECharacteristicCallbacks {
  void onStatus(BLECharacteristic *, Status s, uint32_t) override { sendOk = (s == SUCCESS_NOTIFY); }
};

class ServerCB : public BLEServerCallbacks {
  void onConnect(BLEServer *) override { phoneUp = true; uiDirty = true; Serial.println("Phone connected"); }
  void onDisconnect(BLEServer *s) override { phoneUp = false; uiDirty = true; s->startAdvertising(); }
};
class CtrlCB : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *c) override {
    String v = c->getValue();
    if (v == "start") pendingPhoneCmd = 1;
    else if (v == "stop") pendingPhoneCmd = 2;
    else if (v.startsWith("lock ")) {
      static const char *CMD[] = {"", "set", "off", "now", "open", "no", "net"};
      for (int i = 1; i <= L_NET; i++) if (v.substring(5) == CMD[i]) lockCmd = i;
    }
    else if (v == "page") pageCmd = 9;             // asks which section is showing
    else if (v.length() == 6 && v.startsWith("page ") && v[5] >= '0' && v[5] < '0' + SECTIONS) pageCmd = v[5] - '0' + 1;
  }
};

class ScreenCB : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *c) override {
    String v = c->getValue();
    if (v.length() < 1) return;
    uint8_t flag = (uint8_t)v[0];
    if (flag & 4) {                                  // a part of the lock screen's picture
      const uint8_t *d = c->getData();
      size_t n = c->getLength() - 1;
      if (picNew || !picIn) return;
      if (flag & 1) picInLen = 0;
      if (picInLen + n > PIC_MAX) { picInLen = PIC_MAX + 1; return; }
      memcpy(picIn + picInLen, d + 1, n); picInLen += n;
      if (flag & 2) picNew = true;
      return;
    }
    String part = v.substring(1);
    xSemaphoreTake(screenLock, portMAX_DELAY);
    if (flag & 1) screenBuf = "";
    if (screenBuf.length() < 24000) screenBuf += part;
    if (flag & 2) { screenText = screenBuf; screenDirty = true; }
    xSemaphoreGive(screenLock);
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
void toPhone(const char *s) {
  Serial.println(s);
  if (phoneUp) { statusCh->setValue((uint8_t *)s, strlen(s)); statusCh->notify(); }
}

// ---------- screen ----------
Doc doc;
int64_t clockAt = 0;                                  // esp_timer time when doc.now was right
int32_t dayShown = -1;
bool panelOn = false;

int32_t nowMin() { return doc.now < 0 ? -1 : doc.now + (int32_t)((esp_timer_get_time() - clockAt) / 60000000); }
int32_t today() { return doc.now < 0 ? 0 : nowMin() / 1440; }

// What is showing: a section, where its page starts, and where the page after it starts (drawSection()).
int section = CALENDAR, pageAt = 0, nextAt = 0;

// The picture sits at the start of the board's unused storage area, behind 8 bytes: length, checksum.
const esp_partition_t *picPart() { return esp_partition_find_first(ESP_PARTITION_TYPE_DATA, ESP_PARTITION_SUBTYPE_DATA_FAT, nullptr); }
uint32_t picSum(const uint8_t *p, size_t n) { uint32_t h = 2166136261u; while (n--) h = (h ^ *p++) * 16777619u; return h; }
void picLoad() {
  const esp_partition_t *f = picPart();
  uint32_t head[2]; int w, h;
  if (!f || !pic || esp_partition_read(f, 0, head, 8) != ESP_OK || head[0] > PIC_MAX) return;
  if (esp_partition_read(f, 8, pic, head[0]) == ESP_OK && picSum(pic, head[0]) == head[1] && picSize(pic, head[0], w, h)) picLen = head[0];
}
bool picSave() {
  const esp_partition_t *f = picPart();
  int w, h;
  bool ok = picSize(picIn, picInLen, w, h);
  if (ok) { memcpy(pic, picIn, picInLen); picLen = picInLen; }
  uint32_t head[2] = {(uint32_t)picLen, picSum(pic, picLen)};
  return ok && f && esp_partition_erase_range(f, 0, (PIC_MAX + 8 + 4095) / 4096 * 4096) == ESP_OK &&
         esp_partition_write(f, 8, pic, picLen) == ESP_OK && esp_partition_write(f, 0, head, 8) == ESP_OK;
}
void lockSay(const char *s, uint32_t ms) { say = s; sayAt = millis(); sayFor = ms; uiDirty = true; }
void lockTell() {
  char b[24]; snprintf(b, sizeof(b), "lock %d %d %d", locked, lockOn, picLen > 0);
  toPhone(b);
}

void paint(int x, int y, int w, int h, const Strip &s, bool full = false) {     // redraws one part
  if (full) display.setFullWindow(); else display.setPartialWindow(x, y, w, h);
  display.firstPage();
  do {
    if (y < STRIP_Y && locked) drawLock(display, pic, picLen, GxEPD_BLACK, GxEPD_WHITE);
    else if (y < STRIP_Y) drawSection(display, doc, today(), section, pageAt, GxEPD_BLACK, GxEPD_WHITE);
    drawStrip(display, s, GxEPD_BLACK, GxEPD_WHITE);
  } while (display.nextPage());
  panelOn = true;
}
Strip strip() {
  static char t[24];
  static Hints h;
  if (ui == UI_MEETING) {
    uint32_t s = (millis() - uiSince) / 1000;
    snprintf(t, sizeof(t), "REC  %02u:%02u", (unsigned)(s / 60), (unsigned)(s % 60));
    return {t, nullptr, nullptr, remoteUp, phoneUp, true};
  }
  if (say && ui == UI_IDLE) return {say, nullptr, nullptr, remoteUp, phoneUp, false};
  if (locked) return {ui == UI_PTT ? "Listening..." : "Hold the remote, say your code", nullptr, nullptr, remoteUp, phoneUp, ui == UI_PTT};
  h = hints(doc, section, pageAt, nextAt);
  return {ui == UI_PTT ? "Listening..." : "Hold the remote button to talk", nullptr, h.key1, remoteUp, phoneUp, ui == UI_PTT, h.key2};
}
void drawStatus() { paint(0, STRIP_Y, W, H - STRIP_Y, strip()); }
void drawTimer() { paint(0, STRIP_Y, 240, H - STRIP_Y, strip()); }     // just "REC mm:ss"
void drawUpdate(const char *a, const char *b) { paint(0, STRIP_Y, W, H - STRIP_Y, {a, b, nullptr, remoteUp, phoneUp, false}); }
void drawPage();
void drawToday() {
  pageAt = 0;                                        // the list changed: start at its top again
  if (locked) return;                                // it shows once unlocked
  drawPage();
}
// Partial redraws leave faint marks, so every 8th one, and each new day, is a full refresh.
void drawPage() {
  Dry dry;
  nextAt = drawSection(dry, doc, today(), section, pageAt, 0, 1);        // the strip's hint depends on it
  static int n = 0;
  bool full = fullNext || (ui == UI_IDLE && dayShown != today()) || (ui == UI_IDLE && ++n >= 8);
  fullNext = false;
  dayShown = today();
  if (full) n = 0;
  paint(0, 0, W, H, strip(), full);
}
void setLocked(bool on) {
  if (on == locked) return;
  locked = on; say = nullptr; usedAt = millis(); uiDirty = false;
  fullNext = true;                                   // so nothing of what was there stays faintly visible
  drawPage();
}

// Passes the checked image on to the remote. Blocks until the remote is done or fails.
// Audio can't arrive meanwhile: the remote refuses an update while it is recording.
const char *otaRelay() {
  static char err[100];
  if (!remoteUp || !rOtaCtrl || !rOtaData) return "remote not linked, or its firmware is too old";
  const uint32_t CHUNK = 236, WINDOW = 2048;
  static uint8_t pkt[4 + 236];
  Line l;
  while (xQueueReceive(rOtaQ, &l, 0) == pdTRUE) {}
  rAck = 0;
  char cmd[180];
  snprintf(cmd, sizeof(cmd), "begin name=%s ver=%s size=%u sha256=%s", ota.cmd.name, ota.cmd.version,
           (unsigned)ota.cmd.size, ota.cmd.sha);
  if (!rOtaCtrl->writeValue((uint8_t *)cmd, strlen(cmd), true)) return "remote did not answer";
  uint32_t sent = 0, acked = 0, moved = millis(), rewound = millis(), told = 0;
  bool started = false, pressed = false;
  for (;;) {
    if (!remoteUp || !rOtaCtrl) return "remote disconnected";
    if (otaAbort.exchange(false)) { rOtaCtrl->writeValue((uint8_t *)"abort", 5, true); return "cancelled"; }
    uint32_t a = rAck.load();
    if (a) {
      started = true;
      if (a - 1 > acked) { acked = a - 1; moved = rewound = millis(); }
    }
    while (xQueueReceive(rOtaQ, &l, 0) == pdTRUE) {
      if (!strncmp(l.s, "err ", 4)) { snprintf(err, sizeof(err), "remote: %s", l.s + 4); return err; }
      if (!strcmp(l.s, "press")) {
        pressed = true; moved = millis();
        otaSay("press remote");
        drawUpdate("Press the remote's button", "to install its update");
        moved = millis();
      } else if (!strcmp(l.s, "flashing")) { otaSay("flashing"); moved = millis(); }
      else if (!strcmp(l.s, "done")) return nullptr;
    }
    if (pressed) {
      feedLoopWDT();
      if (millis() - moved > OTA_PRESS_MS + 30000) return "remote timed out";
      delay(20);
      continue;
    }
    feedLoopWDT();
    if (millis() - moved > OTA_IDLE_MS) return "remote timed out";
    if (started && millis() - rewound > 1000 && sent > acked) { sent = acked; rewound = millis(); }
    if (started && sent < ota.cmd.size && sent - acked < WINDOW) {
      uint32_t n = min(CHUNK, ota.cmd.size - sent);
      pkt[0] = sent; pkt[1] = sent >> 8; pkt[2] = sent >> 16; pkt[3] = sent >> 24;
      memcpy(pkt + 4, ota.buf + sent, n);
      if (rOtaData->writeValue(pkt, n + 4, false)) sent += n;
    }
    if (acked - told >= 16384) { told = acked; otaSay("sending %u", (unsigned)acked); }
    delay(3);
  }
}

// Returns true while an update owns the device.
bool otaLoop() {
  otaMarkGood(phoneUp, ui == UI_IDLE);
  if (infoDirty) {
    infoDirty = false;
    String v = String(FW_NAME " " FW_VERSION) + (remoteInfo[0] ? String(";") + remoteInfo : String());
    otaInfo->setValue(v);
  }
  if (otaAbort.exchange(false)) { if (ota.state != OtaImage::IDLE) { otaFail("cancelled"); uiDirty = true; } }
  if (!phoneUp && ota.state != OtaImage::IDLE) { ota.reset(); uiDirty = true; }
  if (otaCmdNew) {
    OtaCmd c;
    if (!otaParse(otaCmd, c)) otaFail("bad request");
    else if (strcmp(c.name, FW_NAME) && strcmp(c.name, "remote")) otaFail("wrong firmware for this device");
    else if (ui != UI_IDLE) otaFail("busy recording");
    else if (!ota.begin(c)) otaFail("no memory");
    otaCmdNew = false;
  }
  if (ota.state == OtaImage::RECV) {
    int64_t a = ota.ackNow();
    if (a >= 0) otaSay("ack %u", (unsigned)a);
    if (ota.stalled()) otaFail("timed out");
    else if (ota.complete()) {
      if (!otaShaOk(ota)) otaFail("checksum mismatch");
      else if (!strcmp(ota.cmd.name, "remote")) {
        const char *e = otaRelay();
        if (e) otaFail(e); else { otaSay("done"); ota.reset(); }
      } else {
        otaSay("press display");
        char v[64]; snprintf(v, sizeof(v), "Update to %s is ready", ota.cmd.version);
        drawUpdate("Press KEY1 to install", v);
        ota.state = OtaImage::READY; otaReadyAt = millis();
      }
    }
    if (ota.state == OtaImage::IDLE) uiDirty = true;
  } else if (ota.state == OtaImage::READY) {
    static uint32_t downAt = 0;
    if (digitalRead(KEY0) == HIGH) downAt = 0;
    else if (!downAt) downAt = millis();
    if (downAt && millis() - downAt > 50) {
      otaSay("flashing");
      drawUpdate("Installing...", "Keep it powered. It restarts by itself.");
      const char *e = otaFlash(ota);
      if (e) { otaFail(e); while (digitalRead(KEY0) == LOW) delay(10); }
      else { otaSay("done"); delay(800); ESP.restart(); }
    } else if (millis() - otaReadyAt > OTA_PRESS_MS) otaFail("button not pressed");
    if (ota.state == OtaImage::IDLE) { uiDirty = true; keyMore.hit = false; }     // that press was for the update
  }
  return ota.state != OtaImage::IDLE;
}

void setup() {
  Serial.begin(115200);
  uint32_t t0 = millis();
  while (!Serial && millis() - t0 < 3000) delay(10);
  hangGuard();
  pinMode(KEY0, INPUT_PULLUP);
  pinMode(KEY1, INPUT_PULLUP);
  pinMode(KEY2, INPUT_PULLUP);
  for (Key *k : {&keyMore, &keySection, &keyLock}) attachInterruptArg(digitalPinToInterrupt(k->pin), onKey, k, CHANGE);

  ring = (uint8_t *)ps_malloc(SLOTS * PKT);
  if (!ring) { Serial.println("FAIL: no PSRAM (enable OPI PSRAM)"); while (1) delay(1000); }
  pic = (uint8_t *)ps_malloc(PIC_MAX); picIn = (uint8_t *)ps_malloc(PIC_MAX);
  picLoad();
  { Preferences p; if (p.begin("ha", true)) { lockOn = p.getBool("lock", false); p.end(); } }
  locked = lockOn;
  statusQ = xQueueCreate(16, sizeof(Line));
  rOtaQ = xQueueCreate(8, sizeof(Line));
  screenLock = xSemaphoreCreateMutex();

  pinMode(EPD_PWR, OUTPUT); digitalWrite(EPD_PWR, HIGH); delay(50);
  SPI.begin(EPD_SCK, -1, EPD_MOSI, EPD_CS);
  display.init(115200, true, 2, false);
  display.setRotation(0);
  paint(0, 0, W, H, {"Desk assistant " FW_VERSION, "Waiting for the phone. Open the page in Bluefy.", nullptr, false, false, false}, true);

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
  BLECharacteristic *scr = svc->createCharacteristic(SCREEN_UUID, BLECharacteristic::PROPERTY_WRITE);
  scr->setCallbacks(new ScreenCB());
  svc->start();
  otaSetup(srv);
  BLEDevice::getAdvertising()->addServiceUUID(SVC_UUID);
  BLEDevice::startAdvertising();

  BLEScan *scan = BLEDevice::getScan();
  scan->setAdvertisedDeviceCallbacks(new ScanCB());
  scan->setActiveScan(true);
  scan->setInterval(100);
  scan->setWindow(60);
  Serial.println("=== display " FW_VERSION " === looking for HA-Talk; advertising as HA-Meeting");
}

void loop() {
  if (otaLoop()) { delay(1); return; }
  // 1. find / reconnect the remote
  static uint32_t lastScan = 0;
  if (!remoteUp && !found && millis() - lastScan > 5000) {
    lastScan = millis();
    BLEDevice::getScan()->start(3, false);   // blocks up to 3 s; audio already buffered on the remote
    BLEDevice::getScan()->clearResults();
  }
  if (!remoteUp && found) connectRemote();

  // 2. the phone's "start" / "stop" go to the remote
  if (pendingPhoneCmd == 1) { pendingPhoneCmd = 0; remoteCmd("start"); }
  if (pendingPhoneCmd == 2) { pendingPhoneCmd = 0; remoteCmd("stop"); }

  // 3. status lines from the remote -> phone, and the screen state
  Line l;
  while (xQueueReceive(statusQ, &l, 0) == pdTRUE) {
    toPhone(l.s);
    if (!strncmp(l.s, "start", 5)) say = nullptr;
    if (!strncmp(l.s, "stop", 4) && locked && ui == UI_PTT) lockSay(phoneUp ? "Checking the code..." : "Open the page on the phone", 60000);
    if (!strncmp(l.s, "start mode=ptt", 14)) { ui = UI_PTT; uiSince = millis(); uiDirty = true; }
    else if (!strncmp(l.s, "start mode=meeting", 18)) { ui = UI_MEETING; uiSince = millis(); uiDirty = true; }
    else if (!strncmp(l.s, "stop", 4)) { ui = UI_IDLE; uiDirty = true; }
  }

  // 4. audio backlog -> phone
  if (phoneUp) {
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

  // 5. screen: the strip on a state change, the timer every REC_DRAW_MS in a meeting
  static uint32_t lastDraw = 0;
  if (uiDirty) {
    uiDirty = false; lastDraw = millis();
    drawStatus();                              // partial refresh, ~0.5-1.6 s; audio keeps buffering
  } else if (ui == UI_MEETING && millis() - lastDraw >= REC_DRAW_MS) {
    lastDraw = millis();
    drawTimer();
  }

  // 5b. calendar, tasks and notes from the phone; a new day redraws by itself
  if (screenDirty) {
    static String shown;
    xSemaphoreTake(screenLock, portMAX_DELAY);
    String in = screenText; screenDirty = false;
    xSemaphoreGive(screenLock);
    int at = in.startsWith("N ") ? in.indexOf('\n') : 0;      // the time alone changing needs no redraw
    String rest = in.substring(at < 0 ? in.length() : at);
    doc = parse(in.c_str());
    clockAt = esp_timer_get_time();
    if (rest != shown || (!locked && dayShown != today())) { shown = rest; drawToday(); }
    Serial.printf("Screen updated (%u bytes, %u events, %u tasks, %u notes)\n", in.length(), (unsigned)doc.ev.size(), (unsigned)doc.tasks.size(), (unsigned)doc.notes.size());
  } else if (doc.now >= 0 && ui == UI_IDLE && !locked && dayShown != today()) drawToday();

  // 5c. KEY1: next page of the section, then its first again. KEY2 or the phone: another section.
  int pc = pageCmd; pageCmd = 0;
  if (keyMore.hit || keySection.hit || (pc && pc <= SECTIONS)) usedAt = millis();
  if (locked) { keyMore.hit = keySection.hit = false; if (pc) pc = 9; }
  if (keyMore.hit || keySection.hit || pc) {
    int sec = section, at = pageAt;
    if (keySection.hit) { sec = (sec + 1) % SECTIONS; at = 0; }
    else if (keyMore.hit) at = nextAt;
    else if (pc <= SECTIONS) { sec = pc - 1; at = 0; }
    keyMore.hit = keySection.hit = false;
    if (sec != section || at != pageAt) { section = sec; pageAt = at; uiDirty = false; drawPage(); }
    char p[8]; snprintf(p, sizeof(p), "page %d", section);
    toPhone(p);
    if (pc == 9) lockTell();                         // the phone has just connected
  }

  // 5d. lock: KEY3, the phone, or 5 minutes without a key or the remote
  int lc = lockCmd; lockCmd = L_NONE;
  bool key3 = keyLock.hit; keyLock.hit = false;
  if (ui != UI_IDLE) usedAt = millis();
  if (lc == L_SET || lc == L_OFF) {
    lockOn = lc == L_SET;
    Preferences p; if (p.begin("ha", false)) { p.putBool("lock", lockOn); p.end(); }
    usedAt = millis();
  }
  if (key3 && !lockOn) lockSay("Set a lock code on the phone", 5000);
  if (lc == L_NO && locked) lockSay("Wrong code. Try again.", 8000);
  if (lc == L_NET && locked) lockSay("No signal. Use the phone.", 8000);
  if (lc == L_OPEN || lc == L_OFF) setLocked(false);
  else if (lockOn && (key3 || lc == L_NOW || (ui == UI_IDLE && millis() - usedAt >= LOCK_MS))) { if (!locked) { setLocked(true); lc = L_NOW; } }
  if (picNew) {
    bool ok = picSave(); picNew = false;
    toPhone(ok ? "lockpic ok" : "lockpic failed");
    if (locked) drawPage();
  }
  if (lc) lockTell();
  if (say && ui == UI_IDLE && millis() - sayAt >= sayFor) { say = nullptr; uiDirty = true; }

  // 5e. a panel left powered between refreshes wears out sooner
  static uint32_t quiet = 0;
  if (ui != UI_IDLE || uiDirty || screenDirty || !panelOn) quiet = millis();
  else if (millis() - quiet > 3000) { display.powerOff(); panelOn = false; }

  // 6. relay status every 5 s (Serial only, so it doesn't clutter the phone log)
  static uint32_t lastStat = 0;
  if (millis() - lastStat >= 5000) {
    lastStat = millis();
    Serial.printf("relay remote=%d phone=%d in=%u sent=%u backlog=%u lost_full=%u heap=%u\n",
                  remoteUp, phoneUp, (unsigned)fromRemote, sentTotal,
                  (unsigned)(head.load() - tail.load()), (unsigned)lostFull, (unsigned)ESP.getFreeHeap());
  }
  delay(1);
}
