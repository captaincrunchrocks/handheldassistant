// The display's text and calendar code, built for a PC.
#include "../../firmware/display/calendar.h"
static uint8_t px[H][W];
struct G {
  void drawPixel(int x, int y, uint16_t c) { if (x >= 0 && y >= 0 && x < W && y < H) px[y][x] = c; else out++; }
  void fillRect(int x, int y, int w, int h, uint16_t c) { for (int j = 0; j < h; j++) for (int i = 0; i < w; i++) drawPixel(x + i, y + j, c); }
  void drawFastVLine(int x, int y, int h, uint16_t c) { fillRect(x, y, 1, h, c); }
  void drawRect(int x, int y, int w, int h, uint16_t c) { fillRect(x, y, w, 1, c); fillRect(x, y + h - 1, w, 1, c); fillRect(x, y, 1, h, c); fillRect(x + w - 1, y, 1, h, c); }
  int out = 0;
} g;
extern "C" {
int line(const char *s, uint16_t *o) { Text t = utf8(s), v = visual(shape(t), isRtl(t)); std::copy(v.begin(), v.end(), o); return v.size(); }
int screen(const char *doc, const char *text, const char *sub, int flags, int sec, int from, int *next) {
  g.out = 0; memset(px, 0, sizeof(px));
  Doc d = parse(doc);
  *next = drawSection(g, d, d.now / 1440, sec, from, 0, 1);
  Hints h = hints(d, sec, from, *next);
  drawStrip(g, {text, sub, h.key1, !!(flags & 1), !!(flags & 2), !!(flags & 4), h.key2}, 0, 1);
  return g.out;
}
int lockScreen(const uint8_t *pic, int n, const char *text) {
  g.out = 0; memset(px, 0, sizeof(px));
  drawLock(g, pic, n, 0, 1);
  drawStrip(g, {text, nullptr, nullptr, true, true, false}, 0, 1);
  return g.out;
}
const char *pages(const char *doc, int sec, int at) { static std::string s; s = pageLabel(parse(doc), sec, at); return s.c_str(); }
const uint8_t *pixels() { return &px[0][0]; }
}
