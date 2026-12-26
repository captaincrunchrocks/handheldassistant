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
int screen(const char *doc, const char *text, const char *sub, int flags, int from, int *next) {
  g.out = 0; memset(px, 0, sizeof(px));
  Doc d = parse(doc);
  *next = 0;
  if (from < 0) drawCalendar(g, d, d.now / 1440, 0, 1); else *next = drawTasks(g, d, d.now / 1440, from, 0, 1);
  drawStrip(g, {text, sub, from < 0 ? "KEY2: tasks (14)" : *next ? "KEY2: more tasks" : "KEY2: calendar", !!(flags & 1), !!(flags & 2), !!(flags & 4)}, 0, 1);
  return g.out;
}
const uint8_t *pixels() { return &px[0][0]; }
}
