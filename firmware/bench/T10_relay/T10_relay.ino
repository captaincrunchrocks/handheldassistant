// T10 - EE04 relay: remote (HA-Talk) -> EE04 -> phone / Pi (HA-Meeting).
// The EE04 is a BLE central to the remote and a BLE peripheral to the phone at the
// same time. Audio packets are passed through unchanged (no decode on the EE04) and
// buffered in PSRAM, so a phone that drops out loses nothing for up to ~8 min.
// The phone side uses the same service as T9, so tools/meeting_recv.py works as-is.
//
// Today screen: the phone (or tools/screen_push.py on the Pi) writes the screen text
// to SCREEN_UUID in chunks. First byte of each write: 1 = first chunk, 0 = more,
// 2 = last chunk (3 = first and last). Text lines: "D <date>", "E <time> <title>",
// "T <title>", "P <pinned note>". Latin text only for now (Arabic needs other fonts).
//
// Screen: a status line shows Remote / Phone link state and "Listening..." or
// "REC mm:ss". KEY0 on the EE04 starts / stops a meeting through the remote.
//
// Needs: core 3.x, board XIAO_ESP32S3_PLUS, PSRAM = OPI, GxEPD2 library.
// Set PANEL to the value that worked in Stage 4 (T3_display).

#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEClient.h>
#include <BLE2902.h>
#include <atomic>
#include <GxEPD2_BW.h>
#include <Fonts/FreeSansBold18pt7b.h>
#include <Fonts/FreeSans12pt7b.h>

#define PANEL 5   // 5 = GxEPD2_583_T8, 6 = GxEPD2_583_GDEQ0583T31 (see T3_display)

#define EPD_CS   44
#define EPD_DC   10
#define EPD_RST  38
#define EPD_BUSY 4
#define EPD_SCK  7
#define EPD_MOSI 9
#define EPD_PWR  43
#define KEY0     2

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
volatile int pendingPhoneCmd = 0;      // 1 start, 2 stop

// what the screen should show
enum Ui { UI_IDLE, UI_PTT, UI_MEETING };
volatile Ui ui = UI_IDLE;
uint32_t uiSince = 0;
bool uiDirty = true;

// Today screen text from the phone
String screenBuf, screenText;
volatile bool screenDirty = false;
SemaphoreHandle_t screenLock;   // a mutex, not a spinlock: String allocates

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
  void onDisconnect(BLEClient *) override { remoteUp = false; rCtrl = nullptr; uiDirty = true; }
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
  BLERemoteService *svc = rClient->getService(R_SVC);
  if (!svc) { rClient->disconnect(); return false; }
  BLERemoteCharacteristic *a = svc->getCharacteristic(R_AUDIO);
  BLERemoteCharacteristic *s = svc->getCharacteristic(R_STATUS);
  rCtrl = svc->getCharacteristic(R_CTRL);
  if (!a || !s) { rClient->disconnect(); return false; }
  s->registerForNotify(onRemoteStatus);
  a->registerForNotify(onRemoteAudio);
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
  }
};

class ScreenCB : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *c) override {
    String v = c->getValue();
    if (v.length() < 1) return;
    uint8_t flag = (uint8_t)v[0];
    String part = v.substring(1);
    xSemaphoreTake(screenLock, portMAX_DELAY);
    if (flag & 1) screenBuf = "";
    if (screenBuf.length() < 4000) screenBuf += part;
    if (flag & 2) { screenText = screenBuf; screenDirty = true; }
    xSemaphoreGive(screenLock);
  }
};

void toPhone(const char *s) {
  Serial.println(s);
  if (phoneUp) { statusCh->setValue((uint8_t *)s, strlen(s)); statusCh->notify(); }
}

// ---------- screen ----------
String ascii(const String &in) {               // GFX fonts are Latin-only: show '?' for the rest
  String out;
  for (size_t i = 0; i < in.length(); i++) {
    uint8_t c = in[i];
    if (c < 0x80) out += (char)c;
    else if ((c & 0xC0) == 0xC0) out += '?';   // one '?' per UTF-8 character
  }
  return out;
}

void drawToday(const String &doc) {            // top 400 px: date, events, tasks, pin
  display.setPartialWindow(0, 0, display.width(), 400);
  display.firstPage();
  do {
    display.fillScreen(GxEPD_WHITE);
    int y = 44;
    int from = 0;
    while (from < (int)doc.length() && y < 392) {
      int nl = doc.indexOf('\n', from);
      if (nl < 0) nl = doc.length();
      String line = ascii(doc.substring(from, nl));
      from = nl + 1;
      if (line.length() < 2) continue;
      char k = line[0];
      String t = line.substring(2);
      if (k == 'D') {
        display.setFont(&FreeSansBold18pt7b); display.setCursor(16, y); display.print(t); y += 40;
      } else if (k == 'P') {
        display.setFont(&FreeSans12pt7b);
        display.drawRect(12, y - 22, display.width() - 24, 34, GxEPD_BLACK);
        display.setCursor(22, y + 2); display.print(t.substring(0, 52)); y += 44;
      } else if (k == 'E') {
        display.setFont(&FreeSans12pt7b); display.setCursor(16, y); display.print(t.substring(0, 50)); y += 32;
      } else if (k == 'T') {
        display.setFont(&FreeSans12pt7b);
        display.drawRect(18, y - 16, 16, 16, GxEPD_BLACK);
        display.setCursor(44, y); display.print(t.substring(0, 48)); y += 32;
      }
    }
  } while (display.nextPage());
}

void drawStatus() {
  const int y0 = 400, h = 80;                         // bottom strip of the 648x480 panel
  display.setPartialWindow(0, y0, display.width(), h);
  display.firstPage();
  do {
    display.fillScreen(GxEPD_WHITE);
    display.drawFastHLine(0, y0, display.width(), GxEPD_BLACK);
    display.setFont(&FreeSans12pt7b);
    display.setCursor(12, y0 + 30);
    display.printf("Remote: %s    Phone: %s", remoteUp ? "linked" : "searching", phoneUp ? "linked" : "-");
    display.setFont(&FreeSansBold18pt7b);
    display.setCursor(12, y0 + 68);
    if (ui == UI_PTT) display.print("Listening...");
    else if (ui == UI_MEETING) {
      uint32_t s = (millis() - uiSince) / 1000;
      display.printf("REC  %02u:%02u", s / 60, s % 60);
      display.fillCircle(display.width() - 40, y0 + 56, 14, GxEPD_BLACK);
    } else display.print("Hold the remote button to talk");
  } while (display.nextPage());
}

void drawTimer() {                                    // just the "REC mm:ss" text, not the whole strip
  display.setPartialWindow(0, 438, 240, 40);
  display.firstPage();
  do {
    display.fillScreen(GxEPD_WHITE);
    display.setFont(&FreeSansBold18pt7b);
    display.setCursor(12, 468);
    uint32_t s = (millis() - uiSince) / 1000;
    display.printf("REC  %02u:%02u", s / 60, s % 60);
  } while (display.nextPage());
}

void setup() {
  Serial.begin(115200);
  uint32_t t0 = millis();
  while (!Serial && millis() - t0 < 3000) delay(10);
  pinMode(KEY0, INPUT_PULLUP);

  ring = (uint8_t *)ps_malloc(SLOTS * PKT);
  if (!ring) { Serial.println("FAIL: no PSRAM (enable OPI PSRAM)"); while (1) delay(1000); }
  statusQ = xQueueCreate(16, sizeof(Line));
  screenLock = xSemaphoreCreateMutex();

  pinMode(EPD_PWR, OUTPUT); digitalWrite(EPD_PWR, HIGH); delay(50);
  SPI.begin(EPD_SCK, -1, EPD_MOSI, EPD_CS);
  display.init(115200, true, 2, false);
  display.setRotation(0);
  display.setTextColor(GxEPD_BLACK);
  display.setFullWindow();
  display.firstPage();
  do {
    display.fillScreen(GxEPD_WHITE);
    display.setFont(&FreeSansBold18pt7b);
    display.setCursor(20, 60);
    display.print("T10 relay test");
    display.setFont(&FreeSans12pt7b);
    display.setCursor(20, 110);
    display.print("Remote HA-Talk  ->  EE04  ->  phone / Pi (HA-Meeting)");
  } while (display.nextPage());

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
  BLEDevice::getAdvertising()->addServiceUUID(SVC_UUID);
  BLEDevice::startAdvertising();

  BLEScan *scan = BLEDevice::getScan();
  scan->setAdvertisedDeviceCallbacks(new ScanCB());
  scan->setActiveScan(true);
  scan->setInterval(100);
  scan->setWindow(60);
  Serial.println("=== T10 relay === looking for HA-Talk; advertising as HA-Meeting");
}

void loop() {
  // 1. find / reconnect the remote
  static uint32_t lastScan = 0;
  if (!remoteUp && !found && millis() - lastScan > 5000) {
    lastScan = millis();
    BLEDevice::getScan()->start(3, false);   // blocks up to 3 s; audio already buffered on the remote
    BLEDevice::getScan()->clearResults();
  }
  if (!remoteUp && found) connectRemote();

  // 2. commands: phone "start"/"stop" and EE04 KEY0 both go to the remote
  if (pendingPhoneCmd == 1) { pendingPhoneCmd = 0; remoteCmd("start"); }
  if (pendingPhoneCmd == 2) { pendingPhoneCmd = 0; remoteCmd("stop"); }
  static bool lastKey = HIGH; static uint32_t keyT = 0;
  bool k = digitalRead(KEY0);
  if (k != lastKey && millis() - keyT > 50) {
    keyT = millis(); lastKey = k;
    if (k == LOW) remoteCmd(ui == UI_MEETING ? "stop" : "start");
  }

  // 3. status lines from the remote -> phone, and the screen state
  Line l;
  while (xQueueReceive(statusQ, &l, 0) == pdTRUE) {
    toPhone(l.s);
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

  // 5b. Today screen from the phone / Pi
  if (screenDirty) {
    xSemaphoreTake(screenLock, portMAX_DELAY);
    String doc = screenText; screenDirty = false;
    xSemaphoreGive(screenLock);
    drawToday(doc);
    Serial.printf("Today screen updated (%u bytes)\n", doc.length());
  }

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
