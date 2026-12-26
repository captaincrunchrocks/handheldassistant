// Text with joined Arabic letters and right-to-left order. Input is UTF-8 in reading order.
// Letters become their joined forms (U+FB50.., U+FE80..), then each line is put into screen
// order. Covers what one line of a task or event needs: Arabic, Latin and numbers mixed.
// Vowel marks and emoji are left out. tests/screen checks both steps against Python libraries.
#pragma once
#include <algorithm>
#include <stdint.h>
#include <string.h>
#include <vector>
#include "fonts.h"

typedef std::vector<uint16_t> Text;

inline Text utf8(const char *s) {
  Text o;
  for (const uint8_t *p = (const uint8_t *)s; *p;) {
    uint32_t c = *p++;
    int n = c >= 0xF0 ? 3 : c >= 0xE0 ? 2 : c >= 0xC0 ? 1 : 0;
    if (n) c &= 0x3F >> n;
    while (n-- && (*p & 0xC0) == 0x80) c = c << 6 | (*p++ & 0x3F);
    bool mark = (c >= 0x64B && c <= 0x65F) || c == 0x670 || (c >= 0x6D6 && c <= 0x6ED) || (c >= 0x200B && c <= 0x200F) ||
                (c >= 0x202A && c <= 0x202E) || (c >= 0x2066 && c <= 0x2069) || c == 0xFE0F || c == 0xFEFF;
    if (mark || c > 0xFFFF) continue;
    if (c == 0xA0 || c < 0x20) c = ' ';
    if (c >= 0x6F0 && c <= 0x6F9) c += 0x660 - 0x6F0;
    if (c == 0x671) c = 0x627;
    o.push_back(c);
  }
  return o;
}

// First of a letter's forms (alone, end, start, middle); dual: it also joins the next letter.
inline uint16_t arForm(uint16_t c, bool &dual) {
  static const uint8_t F[] = {0x80,0x81,0x83,0x85,0x87,0x89,0x8D,0x8F,0x93,0x95,0x99,0x9D,0xA1,0xA5,0xA9,0xAB,0xAD,0xAF,0xB1,0xB5,0xB9,0xBD,0xC1,0xC5,0xC9,0xCD};
  static const uint8_t G[] = {0xD1,0xD5,0xD9,0xDD,0xE1,0xE5,0xE9,0xED,0xEF,0xF1};
  static const uint16_t X[][3] = {{0x67E,0xFB56,1},{0x6A4,0xFB6A,1},{0x686,0xFB7A,1},{0x698,0xFB8A,0},{0x6A9,0xFB8E,1},{0x6AF,0xFB92,1},{0x6CC,0xFBFC,1}};
  uint16_t f = 0;
  if (c >= 0x621 && c <= 0x63A) f = 0xFE00 | F[c - 0x621];
  else if (c >= 0x641 && c <= 0x64A) f = 0xFE00 | G[c - 0x641];
  else for (auto &x : X) if (x[0] == c) { dual = x[2]; return x[1]; }
  dual = f && !strchr("\x21\x22\x23\x24\x25\x27\x29\x2F\x30\x31\x32\x48\x49", c & 0xFF);
  return f;
}

inline Text shape(const Text &in) {
  Text o;
  bool joins = false;                              // the letter before reaches out to this one
  for (size_t i = 0; i < in.size(); i++) {
    uint16_t c = in[i], n = i + 1 < in.size() ? in[i + 1] : 0;
    bool dual, nd;
    uint16_t f = arForm(c, dual);
    if (c == 0x640) { o.push_back(c); joins = true; continue; }
    if (!f) { o.push_back(c); joins = false; continue; }
    uint16_t la = c != 0x644 ? 0 : n == 0x622 ? 0xFEF5 : n == 0x623 ? 0xFEF7 : n == 0x625 ? 0xFEF9 : n == 0x627 ? 0xFEFB : 0;
    if (la) { o.push_back(la + joins); joins = false; i++; continue; }
    bool before = joins && c != 0x621, after = dual && n != 0x621 && (n == 0x640 || arForm(n, nd));
    o.push_back(f + (before && after ? 3 : after ? 2 : before ? 1 : 0));
    joins = after;
  }
  return o;
}

inline bool isAr(uint16_t c) { return (c >= 0x600 && c < 0x700 && !(c >= 0x660 && c <= 0x669) && c != 0x60C && c != 0x66A && c != 0x66B && c != 0x66C) || c >= 0xFB50; }
inline bool isNum(uint16_t c) { return (c >= '0' && c <= '9') || (c >= 0x660 && c <= 0x669); }
inline bool isLat(uint16_t c) { return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= 0xC0 && c < 0x100 && c != 0xD7 && c != 0xF7); }
inline bool isRtl(const Text &t) { for (uint16_t c : t) { if (isAr(c)) return true; if (isLat(c)) return false; } return false; }

// Reading order -> left-to-right screen order (the parts of Unicode's rules that apply here).
inline Text visual(const Text &t, bool rtl) {
  size_t n = t.size();
  std::vector<char> k(n);                          // L, R, N(umber), or 0 = takes after its neighbours
  char strong = rtl ? 'R' : 'L';
  bool afterAr = false;
  std::vector<bool> ar(n);
  for (size_t i = 0; i < n; i++) {
    uint16_t c = t[i];
    if (isAr(c)) { k[i] = strong = 'R'; afterAr = true; }
    else if (isLat(c)) { k[i] = strong = 'L'; afterAr = false; }
    else if (isNum(c)) k[i] = strong == 'L' && c < 0x100 ? 'L' : 'N';
    else k[i] = 0;
    ar[i] = afterAr;
  }
  for (size_t i = 1; i + 1 < n; i++)               // 10:30, 1,500, 3.5, 26/12 stay together
    if (!k[i] && strchr(":,./", t[i] < 0x80 ? t[i] : 1) && isNum(t[i - 1]) && isNum(t[i + 1])) k[i] = k[i - 1];
  for (size_t i = 0; i < n; i++)                   // 50% and $20, but not after Arabic letters
    if (!k[i] && !ar[i] && (t[i] == '%' || t[i] == '$' || t[i] == 0x20AC || t[i] == 0xA3 || t[i] == 0x66A)) {
      if (i && isNum(t[i - 1])) k[i] = k[i - 1];
      else if (i + 1 < n && isNum(t[i + 1])) k[i] = k[i + 1];
    }
  std::vector<uint8_t> lv(n);
  const uint8_t base = rtl;
  for (size_t i = 0; i < n;) {
    if (k[i]) { lv[i] = k[i] == 'R' ? 1 : k[i] == 'N' ? 2 : rtl ? 2 : 0; i++; continue; }
    size_t j = i;
    while (j < n && !k[j]) j++;
    char a = i ? k[i - 1] : 0, b = j < n ? k[j] : 0;
    if (a == 'N') a = 'R';
    if (b == 'N') b = 'R';
    uint8_t v = a && a == b ? (a == 'R' ? 1 : rtl ? 2 : 0) : base;
    if (!i && b == (rtl ? 'R' : 'L')) v = base;
    while (i < j) lv[i++] = v;
  }
  Text o = t;
  static const char *P = "()[]<>{}";
  for (size_t i = 0; i < n; i++)
    if (lv[i] == 1 && o[i] < 0x80 && o[i]) if (const char *q = strchr(P, o[i])) o[i] = P[(q - P) ^ 1];
  for (uint8_t L = 2; L >= 1; L--)
    for (size_t i = 0; i < n; i++) {
      size_t j = i;
      while (j < n && lv[j] >= L) j++;
      if (j > i) { std::reverse(o.begin() + i, o.begin() + j); std::reverse(lv.begin() + i, lv.begin() + j); i = j; }
    }
  return o;
}

inline const Glyph *glyph(const Font &f, uint16_t c) {
  const Glyph *e = f.g + f.n, *g = std::lower_bound(f.g, e, c, [](const Glyph &a, uint16_t b) { return a.cp < b; });
  return g < e && g->cp == c ? g : c == '?' ? nullptr : glyph(f, '?');
}
inline int width(const Font &f, const Text &shaped) { int w = 0; for (uint16_t c : shaped) if (auto g = glyph(f, c)) w += g->adv; return w; }
inline int widthOf(const Font &f, const char *s) { return width(f, shape(utf8(s))); }

// Breaks into lines of at most w pixels; what doesn't fit in maxLines ends in "…".
inline std::vector<Text> wrap(const Font &f, const Text &t, int w, int maxLines) {
  std::vector<Text> out;
  size_t i = 0;
  while (i < t.size() && (int)out.size() < maxLines) {
    while (i < t.size() && t[i] == ' ') i++;
    size_t j = i, fit = i, word = i;
    bool last = (int)out.size() == maxLines - 1;
    for (; j < t.size(); j++) {
      if (width(f, shape(Text(t.begin() + i, t.begin() + j + 1))) > w && t[j] != ' ') break;
      fit = j + 1;
      if (t[j] == ' ') word = j;
    }
    if (i >= t.size()) break;
    if (j == t.size()) { out.push_back(Text(t.begin() + i, t.end())); return out; }
    if (last) {
      Text l(t.begin() + i, t.begin() + fit);
      auto cut = [&] { Text s = l; s.push_back(0x2026); return s; };
      while (!l.empty() && (l.back() == ' ' || width(f, shape(cut())) > w)) l.pop_back();
      out.push_back(cut());
      return out;
    }
    size_t end = word > i ? word : std::max(fit, i + 1);
    out.push_back(Text(t.begin() + i, t.begin() + end));
    i = end;
  }
  return out;
}

// Draws in the box starting at (x, y); Arabic text starts at its right edge. Returns the height used.
template <class D>
int drawText(D &d, const Font &f, int x, int y, int w, int maxLines, const Text &t, uint16_t ink, int rightAlign = 0) {
  bool rtl = isRtl(t);
  auto lines = wrap(f, t, w, maxLines);
  for (auto &l : lines) {
    while (!l.empty() && l.back() == ' ') l.pop_back();
    Text v = visual(shape(l), rtl);
    int px = rtl || rightAlign ? x + w - width(f, v) : x;
    for (uint16_t c : v) {
      const Glyph *g = glyph(f, c);
      if (!g) continue;
      const uint8_t *b = f.bits + g->at;
      int st = (g->w + 7) / 8;
      for (int r = 0; r < g->h; r++)
        for (int q = 0; q < g->w; q++)
          if (b[r * st + q / 8] & (0x80 >> (q & 7))) d.drawPixel(px + g->x + q, y + f.ascent + g->y + r, ink);
      px += g->adv;
    }
    y += f.line;
  }
  return lines.size() * f.line;
}
template <class D>
int drawText(D &d, const Font &f, int x, int y, int w, int maxLines, const char *s, uint16_t ink, int rightAlign = 0) {
  return drawText(d, f, x, y, w, maxLines, utf8(s), ink, rightAlign);
}
