#include "Arduino.h"
#include "../../firmware/display/ota_ble.h"
static OtaImage im;
extern "C" {
int begin(const char *s) { OtaCmd c; return otaParse(s, c) && im.begin(c); }
void data(const uint8_t *d, int n) { im.onData(d, n); }
long long ack() { return im.ackNow(); }
int complete() { return im.complete(); }
const uint8_t *image() { return im.buf; }
void reset() { im.reset(); }
}
