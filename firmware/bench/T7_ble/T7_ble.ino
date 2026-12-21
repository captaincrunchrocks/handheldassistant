// T7 - Bluetooth LE smoke test. Check with the free "nRF Connect" app on the iPhone.
// Advertises as "HA-Bench". One service with:
//   counter  (read + notify): goes up once a second
//   echo     (write): whatever you write is printed on the Serial Monitor
// KEY0 sends a notify burst to give a rough throughput figure.

#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLE2902.h>

#define SVC_UUID  "6e400001-b5a3-f393-e0a9-e50e24dcca9e"
#define CNT_UUID  "6e400003-b5a3-f393-e0a9-e50e24dcca9e"
#define ECHO_UUID "6e400002-b5a3-f393-e0a9-e50e24dcca9e"
#define KEY0 2

BLECharacteristic *cnt;
bool connected = false;

class ServerCB : public BLEServerCallbacks {
  void onConnect(BLEServer *) override { connected = true; Serial.println("Phone connected"); }
  void onDisconnect(BLEServer *s) override {
    connected = false; Serial.println("Phone disconnected, advertising again");
    s->startAdvertising();
  }
};
class EchoCB : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *c) override {
    Serial.printf("Phone wrote: %s\n", c->getValue().c_str());
  }
};

void setup() {
  Serial.begin(115200);
  uint32_t t0 = millis();
  while (!Serial && millis() - t0 < 5000) delay(10);
  pinMode(KEY0, INPUT_PULLUP);

  BLEDevice::init("HA-Bench");
  BLEDevice::setMTU(247);
  BLEServer *srv = BLEDevice::createServer();
  srv->setCallbacks(new ServerCB());
  BLEService *svc = srv->createService(SVC_UUID);
  cnt = svc->createCharacteristic(CNT_UUID, BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_NOTIFY);
  cnt->addDescriptor(new BLE2902());
  BLECharacteristic *echo = svc->createCharacteristic(ECHO_UUID, BLECharacteristic::PROPERTY_WRITE);
  echo->setCallbacks(new EchoCB());
  svc->start();
  BLEAdvertising *adv = BLEDevice::getAdvertising();
  adv->addServiceUUID(SVC_UUID);
  BLEDevice::startAdvertising();
  Serial.println("=== T7 BLE === advertising as HA-Bench");
}

void loop() {
  static uint32_t n = 0, last = 0;
  if (millis() - last >= 1000) {
    last = millis();
    String s = String(n++);
    cnt->setValue(s.c_str());
    if (connected) cnt->notify();
  }
  if (connected && digitalRead(KEY0) == LOW) {
    // ~50 KB burst of 200-byte notifies; the phone must have notifications enabled
    static uint8_t pkt[200];
    uint32_t t0 = millis();
    for (int i = 0; i < 250; i++) { pkt[0] = i; cnt->setValue(pkt, sizeof(pkt)); cnt->notify(); delay(3); }
    uint32_t ms = millis() - t0;
    Serial.printf("Burst: 50000 bytes in %u ms = %.1f KB/s (upper bound; real figure in the app)\n", ms, 50000.0 / ms);
    while (digitalRead(KEY0) == LOW) delay(10);
  }
}
