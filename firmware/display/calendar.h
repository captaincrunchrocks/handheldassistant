// The main screen, 648x480: three days from 9 am to 9 pm, the task list, and a strip at the
// bottom for the button hint, recording and links. Draws on anything with Adafruit GFX's
// drawPixel / fillRect / drawRect / drawFast?Line, so tests/screen can draw it on a PC.
#pragma once
#include <stdio.h>
#include <stdlib.h>
#include <string>
#include "text.h"

const int W = 648, H = 480, STRIP_Y = 438;
const int DAY0 = 9 * 60, DAY1 = 21 * 60;           // minutes shown
const int GUT = 42, COL = 143, CAL_W = GUT + 3 * COL;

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
struct Task { bool high; std::string title; };
struct Doc {
  int32_t now = -1;                                // -1: a sender that doesn't know the calendar lines
  int open = 0;
  std::string date, pin;
  std::vector<Ev> ev;
  std::vector<Task> tasks;
  std::vector<std::string> list;
};

inline bool stamp(const char *s, int32_t &min, bool &allDay) {
  int y, mo, d, h = 0, mi = 0, n = sscanf(s, "%d-%d-%dT%d:%d", &y, &mo, &d, &h, &mi);
  if (n < 3 || y < 2000 || y > 2100 || mo < 1 || mo > 12 || d < 1 || d > 31 || h < 0 || h > 23 || mi < 0 || mi > 59) return false;
  allDay = n < 5;
  min = dayNo(y, mo, d) * 1440 + (allDay ? 0 : h * 60 + mi);
  return true;
}

// Lines: N <now>, V <start> <end or -> <title>, T [! ]<task>, M <open tasks>, P <pin>, D <date>, E <old event>.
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
      case 'T': { bool hi = !v.compare(0, 2, "! "); o.tasks.push_back({hi, hi ? v.substr(2) : v}); break; }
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

template <class D>
void drawCalendar(D &g, const Doc &doc, int32_t today, uint16_t BK, uint16_t WH) {
  static const char *WD[] = {"Thu", "Fri", "Sat", "Sun", "Mon", "Tue", "Wed"};
  static const char *MO[] = {"Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"};
  g.fillRect(0, 0, W, STRIP_Y, WH);
  int y = 0;
  if (!doc.pin.empty()) {
    g.fillRect(0, 0, W, 28, BK);
    drawText(g, F_BIG, 10, 1, W - 20, 1, doc.pin.c_str(), WH);
    y = 30;
  }
  const int top0 = y;

  // ---- tasks, on the right ----
  const int tx = CAL_W + 10, tw = W - tx - 6;
  int open = std::max(doc.open, (int)doc.tasks.size()), ty = top0 + 3;
  char b[48];
  snprintf(b, sizeof(b), "Tasks  %d", open);
  drawText(g, F_BODY, tx, ty, tw, 1, b, BK);
  g.fillRect(tx, top0 + 23, tw, 2, BK);
  ty = top0 + 30;
  size_t shown = 0;
  for (auto &t : doc.tasks) {
    Text tt = utf8(t.title.c_str());
    int h = wrap(F_BODY, tt, tw - 18, 2).size() * F_BODY.line;
    bool more = shown + 1 < (size_t)open;
    if (ty + h > STRIP_Y - (more ? 20 : 2)) break;
    bool rtl = isRtl(tt);                          // Arabic: the box goes on the right, before the text
    int bx = rtl ? tx + tw - 12 : tx;
    g.drawRect(bx, ty + 3, 12, 12, BK);
    if (t.high) g.fillRect(bx + 3, ty + 6, 6, 6, BK);
    drawText(g, F_BODY, rtl ? tx : tx + 18, ty, tw - 18, 2, tt, BK);
    ty += h + 6; shown++;
  }
  if (!open) drawText(g, F_SMALL, tx, ty, tw, 2, "Nothing to do", BK);
  if ((int)shown < open) { snprintf(b, sizeof(b), "+ %d more", open - (int)shown); drawText(g, F_SMALL, tx, STRIP_Y - 18, tw, 1, b, BK); }
  g.drawFastVLine(CAL_W + 2, top0, STRIP_Y - top0, BK);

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
    int x = GUT + d * COL, mo, dd;
    civil(today + d, mo, dd);
    snprintf(b, sizeof(b), "%s %d %s", WD[(today + d) % 7], dd, MO[mo - 1]);
    if (!d) g.fillRect(x, top0, COL, HEAD - 1, BK);
    drawText(g, F_BODY, x + (COL - widthOf(F_BODY, b)) / 2, top0 + 3, COL, 1, b, d ? BK : WH);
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

struct Strip { const char *text, *sub; bool remote, phone, rec; };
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
  drawText(g, F_SMALL, 460, STRIP_Y + 6, W - 472, 1, s.remote ? "Remote linked" : "Remote not found", ink, 1);
  drawText(g, F_SMALL, 460, STRIP_Y + 22, W - 472, 1, s.phone ? "Phone linked" : "Phone not linked", ink, 1);
}
