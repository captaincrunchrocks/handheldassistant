// The screen, 648x480. Three sections: the calendar (three days from 9 am to 9 pm, then the three
// after), the tasks and the latest notes, each on as many pages as it needs. On every page a strip at the bottom for the button hint, recording and links. Draws on anything with Adafruit GFX's
// drawPixel / fillRect / drawRect / drawFast?Line, so tests/screen can draw it on a PC.
#pragma once
#include <stdio.h>
#include <stdlib.h>
#include <string>
#include "text.h"

const int W = 648, H = 480, STRIP_Y = 438;
const int DAY0 = 9 * 60, DAY1 = 21 * 60;           // minutes shown
const int GUT = 42, COL = 202, CAL_W = GUT + 3 * COL;

inline int32_t dayNo(int y, int m, int d) {        // days since 1970-01-01
  y -= m <= 2;
  int e = y / 400, yo = y - e * 400, dy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1;
  return e * 146097 + yo * 365 + yo / 4 - yo / 100 + dy - 719468;
}
inline void civil(int32_t z, int &m, int &d) {
  z += 719468;
  int e = z / 146097, o = z - e * 146097, yo = (o - o / 1460 + o / 36524 - o / 146096) / 365, dy = o - (365 * yo + yo / 4 - yo / 100), mp = (5 * dy + 2) / 153;
  d = dy - (153 * mp + 2) / 5 + 1; m = mp < 10 ? mp + 3 : mp - 9;
}

struct Ev { int32_t s, e; bool all; std::string title; };             // minutes since 1970, local time
struct Task { bool high; std::string title, due; };
struct Note { std::string when, text; };
struct Doc {
  int32_t now = -1;                                // -1: a sender that doesn't know the calendar lines
  int open = 0;
  std::string date, pin;
  std::vector<Ev> ev;
  std::vector<Task> tasks;
  std::vector<Note> notes;
  std::vector<std::string> list;
};

inline bool stamp(const char *s, int32_t &min, bool &allDay) {
  int y, mo, d, h = 0, mi = 0, n = sscanf(s, "%d-%d-%dT%d:%d", &y, &mo, &d, &h, &mi);
  if (n < 3 || y < 2000 || y > 2100 || mo < 1 || mo > 12 || d < 1 || d > 31 || h < 0 || h > 23 || mi < 0 || mi > 59) return false;
  allDay = n < 5;
  min = dayNo(y, mo, d) * 1440 + (allDay ? 0 : h * 60 + mi);
  return true;
}

// Lines: N <now>, V <start> <end or -> <title>, T [! ]<task>[<tab><due>], M <open tasks>, S <when><tab><note>, P <pin>, D <date>, E <old event>.
inline Doc parse(const char *s) {
  Doc o;
  while (*s) {
    const char *nl = strchr(s, '\n');
    std::string l(s, nl ? nl - s : strlen(s));
    s += l.size() + (nl != nullptr);
    if (l.size() < 3 || l[1] != ' ') continue;
    std::string v = l.substr(2);
    bool ad;
    switch (l[0]) {
      case 'N': { int32_t n; if (stamp(v.c_str(), n, ad)) o.now = n; break; }
      case 'D': o.date = v; break;
      case 'P': o.pin = v; break;
      case 'M': o.open = atoi(v.c_str()); break;
      case 'E': o.list.push_back(v); break;
      case 'T': { bool hi = !v.compare(0, 2, "! ");
        if (hi) v = v.substr(2);
        size_t tab = v.find('\t');
        o.tasks.push_back({hi, v.substr(0, tab), tab == std::string::npos ? "" : v.substr(tab + 1)}); break; }
      case 'S': { size_t tab = v.find('\t');
        if (tab != std::string::npos && o.notes.size() < 40) o.notes.push_back({v.substr(0, tab), v.substr(tab + 1)});
        break; }
      case 'V': {
        size_t a = v.find(' '), b = a == std::string::npos ? a : v.find(' ', a + 1);
        if (b == std::string::npos || o.ev.size() >= 80) break;
        Ev e; bool ed;
        if (!stamp(v.substr(0, a).c_str(), e.s, e.all)) break;
        if (!stamp(v.substr(a + 1, b - a - 1).c_str(), e.e, ed) || e.e < e.s) e.e = e.all ? e.s : e.s + 60;
        if (e.all) e.e = e.e / 1440 * 1440 + 1440;              // the last day counts
        e.title = v.substr(b + 1);
        o.ev.push_back(e);
      }
    }
  }
  return o;
}

inline std::string clock12(int32_t min, bool suffix) {
  int m = min % 1440, h = m / 60 % 12;
  char b[12];
  int n = snprintf(b, sizeof(b), m % 60 ? "%d:%02d" : "%d", h ? h : 12, m % 60);
  if (suffix) snprintf(b + n, sizeof(b) - n, "%s", m < 720 ? "am" : "pm");
  return b;
}

inline std::string dayName(int32_t day) {
  static const char *WD[] = {"Thu", "Fri", "Sat", "Sun", "Mon", "Tue", "Wed"};
  static const char *MO[] = {"Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"};
  int m, d; char b[24];
  civil(day, m, d);
  snprintf(b, sizeof(b), "%s %d %s", WD[day % 7], d, MO[m - 1]);
  return b;
}

template <class D>
int drawPin(D &g, const Doc &doc, uint16_t BK, uint16_t WH) {
  g.fillRect(0, 0, W, STRIP_Y, WH);
  if (doc.pin.empty()) return 0;
  g.fillRect(0, 0, W, 28, BK);
  drawText(g, F_BIG, 10, 1, W - 20, 1, doc.pin.c_str(), WH);
  return 30;
}

// Draws tasks from number `from` on. Returns the first one that didn't fit, or 0 when all are shown.
template <class D>
int drawTasks(D &g, const Doc &doc, int32_t today, int from, const char *pages, uint16_t BK, uint16_t WH) {
  int y = drawPin(g, doc, BK, WH) + 5, n = doc.tasks.size(), open = std::max(doc.open, n), i = from;
  char b[48];
  snprintf(b, sizeof(b), "Tasks  %d", open);
  drawText(g, F_BIG, 12, y, 300, 1, b, BK);
  drawText(g, F_BODY, 12 + widthOf(F_BIG, b) + 16, y + 5, 200, 1, pages, BK);
  if (doc.now >= 0) drawText(g, F_BODY, 330, y + 5, W - 342, 1, dayName(today).c_str(), BK, 1);
  y += 28;
  g.fillRect(12, y, W - 24, 2, BK);
  y += 9;
  for (; i < n; i++) {
    const Task &t = doc.tasks[i];
    Text tt = utf8(t.title.c_str());
    int dw = t.due.empty() ? 0 : widthOf(F_BODY, t.due.c_str()) + 14, w = W - 24 - 28 - dw;
    int h = wrap(F_BIG, tt, w, 2).size() * F_BIG.line;
    if (y + h > STRIP_Y - (i + 1 < open ? 19 : 2)) break;
    bool rtl = isRtl(tt);                          // Arabic: box on the right, due date on the left
    int bx = rtl ? W - 12 - 17 : 12;
    g.drawRect(bx, y + 4, 17, 17, BK); g.drawRect(bx + 1, y + 5, 15, 15, BK);
    if (t.high) g.fillRect(bx + 4, y + 8, 9, 9, BK);
    drawText(g, F_BIG, rtl ? 12 + dw : 40, y, w, 2, tt, BK);
    if (dw) drawText(g, F_BODY, rtl ? 12 : W - 12 - dw, y + 4, dw, 1, t.due.c_str(), BK, !rtl);
    y += h + 7;
  }
  if (!open) drawText(g, F_BIG, 12, y, W - 24, 1, "Nothing to do", BK);
  if (i < open) {
    snprintf(b, sizeof(b), i < n ? "+ %d more: press KEY1" : "+ %d more on the phone", open - i);
    drawText(g, F_SMALL, 12, STRIP_Y - 18, W - 24, 1, b, BK);
  }
  return i < n && i > from ? i : 0;
}

// Draws notes from number `from` on, newest first. Returns the first one that didn't fit, or 0.
template <class D>
int drawNotes(D &g, const Doc &doc, int32_t today, int from, const char *pages, uint16_t BK, uint16_t WH) {
  int y = drawPin(g, doc, BK, WH) + 5, n = doc.notes.size(), i = from;
  char b[48];
  snprintf(b, sizeof(b), "Latest notes  %d", n);
  drawText(g, F_BIG, 12, y, 300, 1, b, BK);
  drawText(g, F_BODY, 12 + widthOf(F_BIG, b) + 16, y + 5, 200, 1, pages, BK);
  if (doc.now >= 0) drawText(g, F_BODY, 330, y + 5, W - 342, 1, dayName(today).c_str(), BK, 1);
  y += 28;
  g.fillRect(12, y, W - 24, 2, BK);
  y += 9;
  for (; i < n; i++) {
    Text t = utf8(doc.notes[i].text.c_str());
    int h = 19 + wrap(F_BIG, t, W - 24, 11).size() * F_BIG.line;
    if (i > from && y + h > STRIP_Y - (i + 1 < n ? 19 : 2)) break;       // the longest note fits a page
    if (i > from) for (int x = 12; x < W - 12; x += 4) g.drawPixel(x, y - 6, BK);
    drawText(g, F_BODY, 12, y, W - 24, 1, doc.notes[i].when.c_str(), BK, isRtl(t));
    drawText(g, F_BIG, 12, y + 19, W - 24, 11, t, BK);
    y += h + 12;
  }
  if (!n) drawText(g, F_BIG, 12, y, W - 24, 1, "No notes yet", BK);
  if (i < n) {
    snprintf(b, sizeof(b), "+ %d more: press KEY1", n - i);
    drawText(g, F_SMALL, 12, STRIP_Y - 18, W - 24, 1, b, BK);
  }
  return i < n ? i : 0;
}

// `ahead`: days to skip, 0 for today and the two days after it.
template <class D>
void drawCalendar(D &g, const Doc &doc, int32_t today, int ahead, uint16_t BK, uint16_t WH) {
  today += ahead;
  const int top0 = drawPin(g, doc, BK, WH);
  char b[24];
  if (doc.now < 0) {                               // older sender: a plain list
    int ly = top0 + 6;
    if (!doc.date.empty()) ly += drawText(g, F_BIG, 10, ly, CAL_W - 20, 1, doc.date.c_str(), BK) + 6;
    for (auto &e : doc.list) if (ly < STRIP_Y - 40) ly += drawText(g, F_BODY, 10, ly, CAL_W - 20, 2, e.c_str(), BK) + 6;
    return;
  }

  // ---- sort events into the days: above, on and below the hours ----
  struct Box { int s, e, lane, lanes; const Ev *ev; };
  std::vector<const Ev *> above[3], below[3];
  std::vector<Box> box[3];
  std::vector<const Ev *> ord;
  for (auto &e : doc.ev) ord.push_back(&e);
  std::stable_sort(ord.begin(), ord.end(), [](const Ev *a, const Ev *b) { return a->s < b->s; });
  size_t nA = 0, nB = 0;
  for (int d = 0; d < 3; d++) {
    int32_t d0 = (today + d) * 1440;
    for (auto e : ord) {
      if (e->s >= d0 + 1440 || std::max(e->e, e->s + 1) <= d0) continue;
      int s = e->s - d0, t = e->e - d0;
      if (e->all || (t <= DAY0 && s < DAY0)) above[d].push_back(e);
      else if (s >= DAY1) below[d].push_back(e);
      else {
        s = std::min(std::max(s, DAY0), DAY1 - 30);
        box[d].push_back({s, std::max(std::min(t, DAY1), s + 30), 0, 1, e});
      }
    }
    for (size_t i = 0; i < box[d].size();) {       // events that overlap share the width
      size_t j = i; int end = 0, busy[4] = {0, 0, 0, 0}, used = 1;
      for (; j < box[d].size() && (j == i || box[d][j].s < end); j++) {
        int l = 0;
        while (l < 3 && busy[l] > box[d][j].s) l++;
        busy[l] = box[d][j].e; box[d][j].lane = l;
        used = std::max(used, l + 1); end = std::max(end, box[d][j].e);
      }
      for (; i < j; i++) box[d][i].lanes = used;
    }
    nA = std::max(nA, above[d].size()); nB = std::max(nB, below[d].size());
  }
  nA = std::min(nA, (size_t)2); nB = std::min(nB, (size_t)1);
  const int RH = 18, HEAD = 25;
  const int gy = top0 + HEAD + nA * RH + (nA ? 2 : 0), gb = STRIP_Y - 4 - nB * RH;
  auto Y = [&](int m) { return gy + (m - DAY0) * (gb - gy) / (DAY1 - DAY0); };

  for (int m = DAY0; m <= DAY1; m += 60) {         // hours
    int hy = Y(m);
    if (m < DAY1) drawText(g, F_SMALL, 0, hy - (m == DAY0 ? 1 : 7), GUT - 4, 1, clock12(m, true).c_str(), BK, 1);
    if (m == DAY0 || m == DAY1) g.fillRect(GUT, hy, CAL_W - GUT, 1, BK);
    else for (int x = GUT; x < CAL_W; x += 4) g.drawPixel(x, hy, BK);
  }
  for (int d = 0; d < 3; d++) {
    int x = GUT + d * COL;
    std::string name = dayName(today + d);
    bool now = !d && !ahead;
    if (now) g.fillRect(x, top0, COL, HEAD - 1, BK);
    drawText(g, F_BODY, x + (COL - widthOf(F_BODY, name.c_str())) / 2, top0 + 3, COL, 1, name.c_str(), now ? WH : BK);
    if (d) g.drawFastVLine(x, top0, STRIP_Y - 4 - top0, BK);

    auto rows = [&](std::vector<const Ev *> &v, int y0, size_t n) {
      for (size_t i = 0; i < v.size() && i < n; i++) {
        int more = i + 1 == n ? v.size() - n : 0, w = COL - 8;
        if (more) { snprintf(b, sizeof(b), "+%d", more); drawText(g, F_SMALL, x + 4, y0 + i * RH + 1, w, 1, b, BK, 1); w -= 22; }
        if (!v[i]->all) {
          std::string t = clock12(v[i]->s, true);
          drawText(g, F_SMALL, x + 4, y0 + i * RH + 1, w, 1, t.c_str(), BK);
          int tw2 = widthOf(F_SMALL, t.c_str()) + 5;
          drawText(g, F_BODY, x + 4 + tw2, y0 + i * RH, w - tw2, 1, v[i]->title.c_str(), BK);
        } else drawText(g, F_BODY, x + 4, y0 + i * RH, w, 1, v[i]->title.c_str(), BK);
      }
    };
    rows(above[d], top0 + HEAD + 1, nA);
    rows(below[d], gb + 2, nB);

    for (auto &e : box[d]) {
      int lw = (COL - 3) / e.lanes, ex = x + 2 + e.lane * lw, ey = Y(e.s) + 1, eh = Y(e.e) - ey, ew = lw - 1;
      g.fillRect(ex, ey, ew, eh, WH);
      g.drawRect(ex, ey, ew, eh, BK);
      g.fillRect(ex, ey, 4, eh, BK);
      int ix = ex + 7, iw = ew - 10, L = F_BODY.line;
      Text title = utf8(e.ev->title.c_str());
      std::string t = clock12(e.ev->s, false) + "\xE2\x80\x93" + clock12(e.ev->e, false);
      if (widthOf(F_SMALL, t.c_str()) > iw) t = clock12(e.ev->s, false);
      int lines = std::max(1, (eh - 1) / L);
      if (lines > 1 && widthOf(F_SMALL, t.c_str()) <= iw) {
        drawText(g, F_SMALL, ix, ey + 1, iw, 1, t.c_str(), BK);
        drawText(g, F_BODY, ix, ey + L - 2, iw, lines - 1, title, BK);
      } else {                                     // half an hour: start time and title on one line
        const Font &f = eh < L ? F_SLOT : F_BODY, &ft = eh < L ? F_SLOT : F_SMALL;
        t = clock12(e.ev->s, false);
        int sw = widthOf(ft, t.c_str()) + 5, oy = (eh - f.line + 1) / 2;
        if (iw - sw < 40) sw = 0;
        else drawText(g, ft, ix, ey + oy + (eh >= L), sw, 1, t.c_str(), BK);
        drawText(g, f, ix + sw, ey + oy, iw - sw, 1, title, BK);
      }
    }
  }
}

struct Strip { const char *text, *sub, *hint; bool remote, phone, rec; const char *hint2 = nullptr; };
template <class D>
void drawStrip(D &g, const Strip &s, uint16_t BK, uint16_t WH) {
  uint16_t bg = s.rec ? BK : WH, ink = s.rec ? WH : BK;
  g.fillRect(0, STRIP_Y, W, H - STRIP_Y, bg);
  g.fillRect(0, STRIP_Y, W, 2, BK);
  if (s.sub) {
    drawText(g, F_BODY, 12, STRIP_Y + 4, W - 24, 1, s.text, ink);
    drawText(g, F_SMALL, 12, STRIP_Y + 23, W - 24, 1, s.sub, ink);
    return;
  }
  drawText(g, F_BIG, 12, STRIP_Y + 9, 440, 1, s.text, ink);
  if (s.hint) drawText(g, F_SMALL, 384, STRIP_Y + 6, 150, 1, s.hint, ink);
  if (s.hint2) drawText(g, F_SMALL, 384, STRIP_Y + 22, 150, 1, s.hint2, ink);
  drawText(g, F_SMALL, 530, STRIP_Y + 6, W - 542, 1, s.remote ? "Remote linked" : "Remote not found", ink, 1);
  drawText(g, F_SMALL, 530, STRIP_Y + 22, W - 542, 1, s.phone ? "Phone linked" : "Phone not linked", ink, 1);
}

// One page of a section: `at` is where it starts (days ahead, or the first task or note).
// Returns where the section's next page starts, 0 when this was its last one.
enum { CALENDAR, TASKS, NOTES, SECTIONS };
struct Dry {                                       // draws nothing: only measures what fits
  void drawPixel(int, int, int) {}
  void fillRect(int, int, int, int, int) {}
  void drawRect(int, int, int, int, int) {}
  void drawFastVLine(int, int, int, int) {}
};
// "page 2 / 3" for the task and note pages; empty when there is nothing to show.
inline std::string pageLabel(const Doc &doc, int sec, int at) {
  if (sec == TASKS ? doc.tasks.empty() : doc.notes.empty()) return "";
  Dry dry;
  int page = 1, n = 0, p = 0;
  do {
    n++;
    if (p <= at) page = n;
    p = sec == TASKS ? drawTasks(dry, doc, 0, p, "", 0, 1) : drawNotes(dry, doc, 0, p, "", 0, 1);
  } while (p);
  char b[32];
  snprintf(b, sizeof(b), "page %d / %d", page, n);
  return b;
}
template <class D>
int drawSection(D &g, const Doc &doc, int32_t today, int sec, int at, uint16_t BK, uint16_t WH) {
  if (sec == TASKS) return drawTasks(g, doc, today, at, pageLabel(doc, sec, at).c_str(), BK, WH);
  if (sec == NOTES) return drawNotes(g, doc, today, at, pageLabel(doc, sec, at).c_str(), BK, WH);
  drawCalendar(g, doc, today, at, BK, WH);
  return doc.now >= 0 && !at ? 3 : 0;              // the phone sends a week: six days fill two pages
}
// The lock screen: the picture the phone sent, or a padlock. A picture is "P1", width and height
// (16-bit, low byte first), then its rows from the top, 8 dots per byte, 1 = black.
const int PIC_W = 624, PIC_H = 420, PIC_MAX = 6 + PIC_W / 8 * PIC_H;
inline bool picSize(const uint8_t *p, size_t n, int &w, int &h) {
  if (!p || n < 6 || p[0] != 'P' || p[1] != '1') return false;
  w = p[2] | p[3] << 8; h = p[4] | p[5] << 8;
  return w > 0 && h > 0 && w <= PIC_W && h <= PIC_H && n == 6 + (size_t)((w + 7) / 8) * h;
}
template <class D>
void drawLock(D &g, const uint8_t *pic, size_t n, uint16_t BK, uint16_t WH) {
  int w, h;
  g.fillRect(0, 0, W, STRIP_Y, WH);
  if (picSize(pic, n, w, h)) {
    const int x0 = (W - w) / 2, y0 = (STRIP_Y - h) / 2, row = (w + 7) / 8;
    for (int y = 0; y < h; y++) for (int x = 0; x < w; x++)
      if (pic[6 + y * row + x / 8] & (0x80 >> (x & 7))) g.drawPixel(x0 + x, y0 + y, BK);
    return;
  }
  const int x = W / 2 - 60, y = 190;
  g.fillRect(x + 20, y - 70, 80, 70, BK); g.fillRect(x + 34, y - 56, 52, 56, WH);
  g.fillRect(x, y, 120, 90, BK); g.fillRect(x + 54, y + 28, 12, 34, WH);
  drawText(g, F_BIG, W / 2 - widthOf(F_BIG, "Locked") / 2, y + 108, 200, 1, "Locked", BK);
}
struct Hints { char key1[32], key2[32]; };
inline Hints hints(const Doc &doc, int sec, int at, int next) {
  static const char *MORE[] = {"next 3 days", "more tasks", "more notes"}, *TOP[] = {"back to today", "first tasks", "first notes"};
  Hints h{};
  if (next || at) snprintf(h.key1, sizeof(h.key1), "KEY1: %s", next ? MORE[sec] : TOP[sec]);
  if (sec == CALENDAR) snprintf(h.key2, sizeof(h.key2), "KEY2: tasks (%d)", std::max(doc.open, (int)doc.tasks.size()));
  else strcpy(h.key2, sec == TASKS ? "KEY2: notes" : "KEY2: calendar");
  return h;
}
