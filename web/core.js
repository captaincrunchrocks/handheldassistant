// Logic without a screen: audio packets, clips, the e-ink text and the update sender.
// Used by app.js and by tests/web. Same behaviour as the Swift app and tools/*.py.
export const uuid = n => `7a1e0${n}-4d2b-4c1e-9b8a-6a5f00c0ffee`;
export const U = { svc: uuid('001'), audio: uuid('002'), status: uuid('003'), ctrl: uuid('004'), screen: uuid('005'),
  ota: uuid('201'), otaCtrl: uuid('202'), otaData: uuid('203'), otaInfo: uuid('204') };
// iPhones carry at most 182 bytes per write, so pieces are 176 bytes plus a header.
export const PKT = 166, SAMPLES = 320;

const STEP = [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97,
  107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963,
  1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484,
  7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767];
const IDX = [-1, -1, -1, -1, 2, 4, 6, 8];

// Decodes packets laid end to end. st carries the next sequence number between calls.
export function decode(raw, st) {
  const out = [];
  let len = 0;
  for (let o = 0; o + PKT <= raw.length; o += PKT) {
    const seq = raw[o] | raw[o + 1] << 8;
    if (st.next != null && seq !== st.next) {
      const gap = (seq - st.next) & 0xffff;
      if (gap < 3000) { out.push(new Int16Array(gap * SAMPLES)); len += gap * SAMPLES; st.lost = (st.lost || 0) + gap; }
    }
    st.next = (seq + 1) & 0xffff;
    let p = (raw[o + 2] | raw[o + 3] << 8) << 16 >> 16, i = Math.min(88, raw[o + 4]);
    const pcm = new Int16Array(SAMPLES);
    for (let k = 0; k < SAMPLES; k++) {
      const b = raw[o + 6 + (k >> 1)], c = k & 1 ? b >> 4 : b & 15, s = STEP[i];
      let d = s >> 3;
      if (c & 4) d += s;
      if (c & 2) d += s >> 1;
      if (c & 1) d += s >> 2;
      p = Math.max(-32768, Math.min(32767, c & 8 ? p - d : p + d));
      i = Math.max(0, Math.min(88, i + IDX[c & 7]));
      pcm[k] = p;
    }
    out.push(pcm); len += SAMPLES;
  }
  return { parts: out, len };
}

export function wav(chunks) {
  const st = {}, parts = [];
  let n = 0;
  for (const c of chunks) { const d = decode(c, st); parts.push(...d.parts); n += d.len; }
  const h = new DataView(new ArrayBuffer(44)), s = (o, t) => [...t].forEach((c, i) => h.setUint8(o + i, c.charCodeAt(0)));
  s(0, 'RIFF'); h.setUint32(4, 36 + n * 2, true); s(8, 'WAVEfmt '); h.setUint32(16, 16, true);
  h.setUint16(20, 1, true); h.setUint16(22, 1, true); h.setUint32(24, 16000, true); h.setUint32(28, 32000, true);
  h.setUint16(32, 2, true); h.setUint16(34, 16, true); s(36, 'data'); h.setUint32(40, n * 2, true);
  return { blob: new Blob([h, ...parts], { type: 'audio/wav' }), seconds: n / 16000, lost: st.lost || 0 };
}

// Turns status lines and packets into clips. sink: open(clip), packet(clip, bytes), close(clip).
export class Clips {
  constructor(sink, quietMs = 3000) { this.sink = sink; this.quiet = quietMs; this.clip = null; this.timer = 0; this.ended = false; }
  status(t) {
    if (t.startsWith('start')) { this.finish(); this.open(t.includes('mode=meeting') ? 'meeting' : 'ptt'); }
    // Status lines overtake queued audio, so wait until no packet has come for a while.
    // "idle" closes a clip whose "stop" was sent while we were away.
    else if (/^(stop|idle)/.test(t) && this.clip && !this.ended) { this.ended = true; this.clip.end = Date.now(); this.arm(); }
  }
  packet(b) {
    if (b.length !== PKT) return;
    const ptt = !!(b[5] & 2);
    if (!this.clip) this.open(ptt ? 'ptt' : 'meeting');     // connected after the recording began
    this.clip.packets++;
    this.sink.packet(this.clip, b);
    if (this.ended || (ptt && b[5] & 1)) this.arm();
  }
  get recording() { return this.clip && !this.ended ? this.clip : null; }
  open(kind) { const now = Date.now(); this.ended = false; this.clip = { id: now, kind, start: now, end: 0, packets: 0 }; this.sink.open(this.clip); }
  arm() { clearTimeout(this.timer); this.timer = setTimeout(() => this.finish(), this.quiet); }
  finish() {
    clearTimeout(this.timer);
    const c = this.clip;
    this.clip = null; this.ended = false;
    if (c) { c.end ||= Date.now(); this.sink.close(c); }
  }
}

const p2 = n => String(n).padStart(2, '0');
export const dayISO = (d = new Date()) => `${d.getFullYear()}-${p2(d.getMonth() + 1)}-${p2(d.getDate())}`;
export const minuteISO = (d = new Date()) => `${dayISO(d)}T${p2(d.getHours())}:${p2(d.getMinutes())}`;

export const MAX_TASKS = 36, MAX_NOTES = 12;                // what the display is sent; the rest waits its turn
export const sortTasks = l => l.filter(t => !t.done).sort((a, b) =>
  (b.priority === 2) - (a.priority === 2) || (a.due || '~').localeCompare(b.due || '~'));

export function dueLabel(s, now = new Date()) {
  const d = s.slice(0, 10), t = s.length > 10 ? ' ' + s.slice(11, 16) : '', day = dayISO(now);
  if (d < day) return 'Late';
  return (d === day ? 'Today' : new Date(d + 'T12:00').toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short' }).replace(',', '')) + t;
}
// What the display draws (firmware/display/calendar.h, parse()). A week of events, so it can
// go on by itself when the phone is away. The first line is the clock.
export function screenText(tasks, events, pin, now = new Date(), notes = []) {
  const one = (s, n = 90) => { const c = [...String(s).replace(/\s+/g, ' ').trim()]; return c.length > n && n > 90 ? c.slice(0, n).join('') + '…' : c.slice(0, n).join(''); }, to = new Date(now); to.setDate(to.getDate() + 6);
  const from = dayISO(now), end = dayISO(to), open = sortTasks(tasks).filter(t => !t.hidden), l = ['N ' + minuteISO(now)];
  if (pin) l.push('P ' + one(pin));
  for (const e of events.filter(e => e.start.slice(0, 10) <= end && (e.end || e.start).slice(0, 10) >= from).sort((a, b) => a.start.localeCompare(b.start)).slice(0, 60))
    l.push(`V ${e.start.slice(0, 16)} ${(e.end || '-').slice(0, 16)} ${one(e.title)}`);
  l.push('M ' + open.length);
  for (const t of open.slice(0, MAX_TASKS)) l.push(`T ${t.priority === 2 ? '! ' : ''}${one(t.title)}${t.due ? '\t' + dueLabel(t.due, now) : ''}`);
  for (const x of notes) l.push(`S ${one(x.when)}\t${one(x.text, 500)}`);
  return l.join('\n');
}
// Is this what was heard: the lock's code, and no other number? Speech-to-text may write it as digits,
// in groups, as words in English or Arabic, or in Arabic digits: "48 15", "forty eight fifteen", "٤٨١٥".
const NUM = {}, UNITS = ['zero oh o صفر زيرو', 'one واحد', 'two اتنين اثنين إتنين اثنان', 'three تلاتة ثلاثة تلاته ثلاثه', 'four أربعة اربعة اربعه أربعه', 'five خمسة خمسه', 'six ستة سته', 'seven سبعة سبعه', 'eight تمانية ثمانية تمانيه ثمانيه تمنية', 'nine تسعة تسعه',
  'ten عشرة عشره', 'eleven حداشر', 'twelve اتناشر إتناشر', 'thirteen تلتاشر تلاتاشر', 'fourteen أربعتاشر اربعتاشر', 'fifteen خمستاشر', 'sixteen ستاشر', 'seventeen سبعتاشر', 'eighteen تمنتاشر تمانتاشر', 'nineteen تسعتاشر'];
UNITS.forEach((l, i) => l.split(' ').forEach(w => NUM[w] = i));
['twenty عشرين', 'thirty تلاتين ثلاثين', 'forty أربعين اربعين', 'fifty خمسين', 'sixty ستين', 'seventy سبعين', 'eighty تمانين ثمانين', 'ninety تسعين'].forEach((l, i) => l.split(' ').forEach(w => NUM[w] = 20 + i * 10));
export function saysCode(heard, code) {
  const s = heard.toLowerCase().replace(/[٠-٩]/g, c => c.charCodeAt(0) - 0x660).replace(/[\u064b-\u0652]/g, ''), n = [];
  for (let w of s.match(/\d+|[\p{L}]+/gu) || []) {
    if (!/\d/.test(w) && !(w in NUM) && w[0] === 'و' && (w.slice(1) in NUM || /^(ألف|الف|مي)/.test(w.slice(1)))) w = w.slice(1);
    if (/\d/.test(w)) n.push({ d: w }); else if (w in NUM) n.push({ v: NUM[w] });
    else if (/^(thousand|ألف|الف|آلاف|الاف)$/.test(w)) n.push({ x: 1000 }); else if (/^(ألفين|الفين)$/.test(w)) n.push({ v: 2 }, { x: 1000 });
    else if (/^(hundred|مية|ميه|مئة)$/.test(w)) n.push({ x: 100 });
  }
  if (n.map(t => t.d ?? t.v ?? '').join('') === code && !n.some(t => t.x)) return true;      // digit by digit, or in pairs
  let out = '', i = 0;                                                                     // as one number, or two
  while (i < n.length) {
    if (n[i].d) { out += n[i++].d; continue; }
    let sum = 0, part = 0, last = null;
    for (; i < n.length && !n[i].d; i++) {
      const { v, x } = n[i];
      if (x) { part = (part || 1) * x; if (x === 1000) { sum += part; part = 0; } last = null; continue; }
      if (last !== null && !(last >= 20 && v > 0 && v < 10 || last > 0 && last < 10 && v >= 20)) break;
      part += v; last = v;
    }
    out += sum + part;
  }
  return out === code;
}
// A picture for the lock screen: "P1", width, height, then one bit per dot. See drawLock() in calendar.h.
// `grey` is one byte per dot; dots darker than `cut` become black.
export function packPic(grey, w, h, cut) {
  const row = (w + 7) >> 3, o = new Uint8Array(6 + row * h);
  o.set([80, 49, w & 255, w >> 8, h & 255, h >> 8]);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) if (grey[y * w + x] < cut) o[6 + y * row + (x >> 3)] |= 128 >> (x & 7);
  return o;
}
// The latest notes for the display, newest first.
// Two lines of the display. The hub's own short version is better; this is for until it is there.
export function twoLines(text, n = 75) {
  const t = String(text).replace(/\s+/g, ' ').trim();
  return t.length <= n ? t : t.slice(0, n - 1).replace(/\s+\S*$/, '').replace(/[\s.,;:،؛]+$/, '') + '…';
}
export const latestNotes = (notes, count = MAX_NOTES) => notes.filter(n => !n.hidden).sort((a, b) => new Date(b.at) - new Date(a.at)).slice(0, count).map(({ at, text, short }) => {
  const d = new Date(at);
  return { text: short || twoLines(text), when: d.toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short' }).replace(',', '') + ' ' + minuteISO(d).slice(11) };
});
export function screenChunks(text, size = 176) {              // text, or the bytes of a picture
  const pic = typeof text !== 'string', b = pic ? text : new TextEncoder().encode(text), out = [];
  for (let o = 0; o === 0 || o < b.length; o += size) {
    const part = b.subarray(o, o + size), c = new Uint8Array(part.length + 1);
    c[0] = (o === 0 ? 1 : 0) | (o + size >= b.length ? 2 : 0) | (pic ? 4 : 0);
    c.set(part, 1); out.push(c);
  }
  return out;
}

export async function sha256(buf) {
  return [...new Uint8Array(await crypto.subtle.digest('SHA-256', buf))].map(b => b.toString(16).padStart(2, '0')).join('');
}

// Sends one firmware image. io: command(text), data(bytes), connected(), and it calls
// this.reply(line) for every line the device sends. show(phase, fraction) reports progress.
export class Sender {
  constructor(io, show) { this.io = io; this.show = show; }
  reply(s) {
    this.heard = Date.now();
    const n = +s.split(' ')[1];
    if (s.startsWith('ack ')) { if (n > this.acked) { this.acked = n; this.moved = Date.now(); } if (!this.waiting) this.show('send', n / this.size); }
    else if (s.startsWith('sending ')) { this.waiting = true; this.show('relay', n / this.size); }
    else if (s.startsWith('press')) { this.waiting = true; this.show(s.includes('remote') ? 'press-remote' : 'press-display'); }
    else if (s === 'flashing') this.show('flash');
    else if (s === 'done') this.end = '';
    else if (s.startsWith('err ')) this.end = s.slice(4);
  }
  async run(name, version, img, sha) {
    Object.assign(this, { size: img.length, acked: -1, end: null, waiting: false, heard: Date.now(), moved: Date.now() });
    let sent = 0;
    await this.io.command(`begin name=${name} ver=${version} size=${img.length} sha256=${sha}`);
    while (this.end === null) {
      if (!this.io.connected()) throw Error('the display disconnected');
      if (Date.now() - this.heard > (this.waiting ? 160000 : 40000)) throw Error('the display stopped answering');
      const a = this.acked;
      if (a < 0 || sent >= img.length || sent - a >= 4096) {
        if (a >= 0 && sent > a && Date.now() - this.moved > 1000) { sent = a; this.moved = Date.now(); }   // lost: go back
        await new Promise(r => setTimeout(r, 5));
        continue;
      }
      const part = img.subarray(sent, sent + 176), b = new Uint8Array(part.length + 4);
      new DataView(b.buffer).setUint32(0, sent, true);
      b.set(part, 4);
      await this.io.data(b);
      sent += part.length;
    }
    if (this.end) throw Error(this.end);
  }
}
