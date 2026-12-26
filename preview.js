// Draws what the display shows, with the same measurements as firmware/display/calendar.h.
// The phone's own fonts are used, so line breaks can differ a little from the real screen.
const W = 648, H = 480, SY = 438, D0 = 540, D1 = 1260, GUT = 42, COL = 202, CW = GUT + 3 * COL;
const mins = s => Date.UTC(+s.slice(0, 4), s.slice(5, 7) - 1, +s.slice(8, 10), +s.slice(11, 13) || 0, +s.slice(14, 16) || 0) / 60000;
const h12 = (m, x) => { m %= 1440; const h = Math.floor(m / 60) % 12 || 12; return h + (m % 60 ? ':' + String(m % 60).padStart(2, '0') : '') + (x ? m < 720 ? 'am' : 'pm' : ''); };
const F = { s: '12px Arial,sans-serif', b: 'bold 14px Arial,sans-serif', t: 'bold 11px Arial,sans-serif', l: 'bold 21px Arial,sans-serif' };

export function lockPreview(cv, pic) {
  const g = cv.getContext('2d'), k = cv.width / W, w = pic[2] | pic[3] << 8, h = pic[4] | pic[5] << 8, row = (w + 7) >> 3;
  g.setTransform(k, 0, 0, k, 0, 0); g.fillStyle = '#e6e5dd'; g.fillRect(0, 0, W, SY); g.fillStyle = '#17181a';
  if (pic.length > 6) { const x0 = (W - w) >> 1, y0 = (SY - h) >> 1; for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) if (pic[6 + y * row + (x >> 3)] & 128 >> (x & 7)) g.fillRect(x0 + x, y0 + y, 1.02, 1.02); return; }
  g.fillRect(284, 120, 80, 70); g.fillRect(264, 190, 120, 90); g.fillStyle = '#e6e5dd'; g.fillRect(298, 134, 52, 56); g.fillRect(318, 218, 12, 34);
  g.fillStyle = '#17181a'; g.font = F.l; g.textAlign = 'center'; g.textBaseline = 'middle'; g.direction = 'ltr'; g.fillText('Locked', W / 2, 311);
}
export function preview(cv, text, strip, page = 0) {
  const g = cv.getContext('2d'), k = cv.width / W, BK = '#17181a', WH = '#e6e5dd';
  g.setTransform(k, 0, 0, k, 0, 0); g.textBaseline = 'middle';
  const box = (x, y, w, h, c) => { g.fillStyle = c; g.fillRect(x, y, w, h); };
  const rtlOf = s => /^[^A-Za-z\u00C0-\u00FF\u0600-\u06FF]*[\u0600-\u06FF]/.test(s);
  const lines = (f, s, w, n) => {
    g.font = F[f]; const out = []; let l = '';
    for (const word of s.split(' ')) { const t = l ? l + ' ' + word : word; if (l && g.measureText(t).width > w) { out.push(l); l = word; } else l = t; }
    out.push(l);
    if (out.length > n) { out.length = n; out[n - 1] += '…'; }
    return out.map(x => { if (g.measureText(x).width <= w) return x; while (x && g.measureText(x + '…').width > w) x = x.slice(0, -1); return x + '…'; });
  };
  const put = (f, x, y, w, n, s, c = BK, right) => {
    const r = rtlOf(s), ls = lines(f, s, w, n), L = { s: 16, b: 18, t: 13, l: 25 }[f];
    g.fillStyle = c; g.direction = r ? 'rtl' : 'ltr'; g.textAlign = r || right ? 'right' : 'left';
    ls.forEach((t, i) => g.fillText(t, r || right ? x + w : x, y + L * (i + .5))); return ls.length * L;
  };
  box(0, 0, W, H, WH);
  const d = { ev: [], tasks: [], notes: [], pin: '', open: 0, now: 0 };
  for (const l of text.split('\n')) { const v = l.slice(2);
    if (l[0] === 'N') d.now = mins(v); else if (l[0] === 'P') d.pin = v; else if (l[0] === 'M') d.open = +v; else if (l[0] === 'T') d.tasks.push(v.split('\t')); else if (l[0] === 'S') d.notes.push(v.split('\t'));
    else if (l[0] === 'V') { const [a, b] = v.split(' '), all = a.length < 11, s = mins(a); d.ev.push({ s, all, e: b === '-' ? s + (all ? 1440 : 60) : mins(b) + (all ? 1440 : 0), t: v.slice(a.length + b.length + 2) }); } }
  let y0 = 0;
  if (d.pin) { box(0, 0, W, 28, BK); put('l', 10, 1, W - 20, 1, d.pin, WH); y0 = 30; }
  // The preview shows the first page; the label says how many there are, as on the display.
  const label = (title, y, hs, gap, all, one) => {
    let n = hs.length ? 1 : 0, p = y + 37, top = 0;
    hs.forEach((h, i) => { if ((i > top || !one) && p + h > SY - (i + 1 < all ? 19 : 2)) { n++; top = i; p = y + 37; } p += h + gap; });
    g.font = F.l; const x = 12 + g.measureText(title).width + 16; if (n) put('b', x, y + 5, 200, 1, `page 1 / ${n}`);
  };
  const taskH = (t, due) => { g.font = F.b; const dw = due ? g.measureText(due).width + 14 : 0, w = W - 52 - dw; return [dw, w, lines('l', t, w, 2).length * 25]; };
  const noteH = t => 19 + lines('l', t, W - 24, 11).length * 25;
  function tasks() {
    let y = y0 + 5, i = 0;
    put('l', 12, y, 300, 1, 'Tasks  ' + d.open); put('b', 330, y + 5, W - 342, 1, nameOf(0), BK, 1); box(12, y + 28, W - 24, 2, BK); y += 37;
    label('Tasks  ' + d.open, y0 + 5, d.tasks.map(([t, due]) => taskH(t.replace(/^! /, ''), due)[2]), 7, d.open);
    for (let [t, due] of d.tasks) {
      const hi = t.startsWith('! '); if (hi) t = t.slice(2);
      const [dw, w, h] = taskH(t, due);
      if (y + h > SY - (i + 1 < d.open ? 19 : 2)) break;
      const r = rtlOf(t), bx = r ? W - 29 : 12; g.strokeStyle = BK; g.lineWidth = 2; g.strokeRect(bx + 1, y + 5, 15, 15); if (hi) box(bx + 4, y + 8, 9, 9, BK);
      put('l', r ? 12 + dw : 40, y, w, 2, t); if (due) put('b', r ? 12 : W - 12 - dw, y + 4, dw, 1, due, BK, !r); y += h + 7; i++;
    }
    if (!d.open) put('l', 12, y, W - 24, 1, 'Nothing to do');
    if (i < d.open) put('s', 12, SY - 18, W - 24, 1, `+ ${d.open - i} more: press KEY1`);
    more = i < d.tasks.length;
  }
  function notes() {
    let y = y0 + 5, i = 0; const n = d.notes.length;
    put('l', 12, y, 300, 1, 'Latest notes  ' + n); put('b', 330, y + 5, W - 342, 1, nameOf(0), BK, 1); box(12, y + 28, W - 24, 2, BK); y += 37;
    label('Latest notes  ' + n, y0 + 5, d.notes.map(([, t]) => noteH(t)), 12, n, true);
    for (const [when, t] of d.notes) {
      const h = noteH(t);
      if (i && y + h > SY - (i + 1 < n ? 19 : 2)) break;
      if (i) for (let x = 12; x < W - 12; x += 4) box(x, y - 6, 1, 1, BK);
      put('b', 12, y, W - 24, 1, when, BK, rtlOf(t)); put('l', 12, y + 19, W - 24, 11, t); y += h + 12; i++;
    }
    if (!n) put('l', 12, y, W - 24, 1, 'No notes yet');
    if (i < n) put('s', 12, SY - 18, W - 24, 1, `+ ${n - i} more: press KEY1`);
    more = i < n;
  }
  let more = false;
  const day = Math.floor(d.now / 1440), nameOf = i => new Date((day + i) * 864e5).toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short', timeZone: 'UTC' }).replace(',', '');
  if (page === 2) notes(); else if (page) tasks(); else calendar();
  function calendar() {
  const up = [[], [], []], low = [[], [], []], on = [[], [], []];
  d.ev.sort((a, b) => a.s - b.s);
  for (let i = 0; i < 3; i++) { const z = (day + i) * 1440;
    for (const e of d.ev) { if (e.s >= z + 1440 || Math.max(e.e, e.s + 1) <= z) continue; let s = e.s - z, t = e.e - z;
      if (e.all || t <= D0 && s < D0) up[i].push(e); else if (s >= D1) low[i].push(e);
      else { s = Math.min(Math.max(s, D0), D1 - 30); on[i].push({ s, e: Math.max(Math.min(t, D1), s + 30), ev: e }); } }
    for (let a = 0; a < on[i].length;) { let b = a, end = 0, busy = [0, 0, 0, 0], used = 1;
      for (; b < on[i].length && (b === a || on[i][b].s < end); b++) { const q = on[i][b]; let l = 0; while (l < 3 && busy[l] > q.s) l++; busy[l] = q.e; q.l = l; used = Math.max(used, l + 1); end = Math.max(end, q.e); }
      for (; a < b; a++) on[i][a].n = used; } }
  const nA = Math.min(2, Math.max(...up.map(x => x.length))), nB = Math.min(1, Math.max(...low.map(x => x.length)));
  const gy = y0 + 25 + nA * 18 + (nA ? 2 : 0), gb = SY - 4 - nB * 18, Y = m => gy + Math.floor((m - D0) * (gb - gy) / (D1 - D0));
  for (let m = D0; m <= D1; m += 60) { if (m < D1) put('s', 0, Y(m) - (m === D0 ? 1 : 7), GUT - 4, 1, h12(m, 1), BK, 1);
    if (m === D0 || m === D1) box(GUT, Y(m), CW - GUT, 1, BK); else for (let x = GUT; x < CW; x += 4) box(x, Y(m), 1, 1, BK); }
  for (let i = 0; i < 3; i++) { const x = GUT + i * COL, name = nameOf(i);
    if (!i) box(x, y0, COL, 24, BK); else box(x, y0, 1, SY - 4 - y0, BK);
    g.font = F.b; put('b', x + (COL - g.measureText(name).width) / 2, y0 + 3, COL, 1, name, i ? BK : WH);
    const rows = (v, y, n) => v.slice(0, n).forEach((e, j) => { let w = COL - 8, o = 0; if (j + 1 === n && v.length > n) { put('s', x + 4, y + j * 18 + 1, w, 1, '+' + (v.length - n), BK, 1); w -= 22; }
      if (!e.all) { const t = h12(e.s, 1); put('s', x + 4, y + j * 18 + 1, w, 1, t); o = g.measureText(t).width + 5; } put('b', x + 4 + o, y + j * 18, w - o, 1, e.t); });
    rows(up[i], y0 + 26, nA); rows(low[i], gb + 2, nB);
    for (const q of on[i]) { const lw = Math.floor((COL - 3) / q.n), ex = x + 2 + q.l * lw, ey = Y(q.s) + 1, eh = Y(q.e) - ey, ew = lw - 1, ix = ex + 7, iw = ew - 10;
      box(ex, ey, ew, eh, BK); box(ex + 4, ey + 1, ew - 5, eh - 2, WH); g.font = F.s;
      let t = h12(q.ev.s) + '–' + h12(q.ev.e); if (g.measureText(t).width > iw) t = h12(q.ev.s);
      const n = Math.max(1, Math.floor((eh - 1) / 18));
      if (n > 1 && g.measureText(t).width <= iw) { put('s', ix, ey + 1, iw, 1, t); put('b', ix, ey + 16, iw, n - 1, q.ev.t); }
      else { const f = eh < 18 ? 't' : 'b', o = (eh - (eh < 18 ? 13 : 18)) / 2; t = h12(q.ev.s); g.font = F[eh < 18 ? 't' : 's']; let sw = g.measureText(t).width + 5; if (iw - sw < 40) sw = 0; else put(eh < 18 ? 't' : 's', ix, ey + o, sw, 1, t); put(f, ix + sw, ey + o, iw - sw, 1, q.ev.t); } } }
  }
  const bg = strip.rec ? BK : WH, ink = strip.rec ? WH : BK;
  box(0, SY, W, H - SY, bg); box(0, SY, W, 2, BK); put('l', 12, SY + 9, 440, 1, strip.text, ink);
  if (!strip.rec && !strip.locked) { if (!page || more) put('s', 384, SY + 6, 150, 1, 'KEY1: ' + ['next 3 days', 'more tasks', 'more notes'][page]);
    put('s', 384, SY + 22, 150, 1, 'KEY2: ' + [`tasks (${d.open})`, 'notes', 'calendar'][page]); }
  put('s', 530, SY + 6, W - 542, 1, strip.remote ? 'Remote linked' : 'Remote not found', ink, 1); put('s', 530, SY + 22, W - 542, 1, strip.phone ? 'Phone linked' : 'Phone not linked', ink, 1);
}
