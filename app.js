import { U, Clips, Sender, wav, screenText, latestNotes, twoLines, screenChunks, sortTasks, sha256, saysCode, packPic, dayISO, minuteISO } from './core.js';
import { preview, lockPreview } from './preview.js';

const $ = id => document.getElementById(id);
// Everything typed, spoken or fetched goes in as text, never as markup.
const el = (tag, props = {}, ...kids) => { const e = Object.assign(document.createElement(tag), props); e.append(...kids.filter(k => k != null)); return e; };
const uid = () => 'l' + Date.now().toString(36) + Math.random().toString(36).slice(2, 7);
const sleep = ms => new Promise(r => setTimeout(r, ms));

// ---------- data on this phone ----------
const load = (k, d) => { try { return JSON.parse(localStorage.getItem('ha.' + k)) ?? d; } catch { return d; } };
const save = (k, v) => { try { localStorage.setItem('ha.' + k, JSON.stringify(v)); } catch (e) { log('Could not save: ' + e.message); } };
let local = { tasks: [], events: [], notes: [], pin: '', ...load('local') };
let hub = load('hub', { url: '', token: '' });
const none = () => ({ rev: 0, at: 0, tasks: [], events: [], meetings: [], notes: [], notesOk: false, codesOk: false, screen: null });      // notesOk: this hub can store notes
// With a hub, the phone keeps a copy of its lists and a queue of changes it hasn't been told about yet.
let remoteData = { ...none(), ...load('copy') }, queue = load('queue', []), hubState = '', hubOk = false;
const hubOn = () => !!(hub.url && hub.token);
const data = () => hubOn() ? remoteData : local;
const lines = [];
function log(s) { lines.unshift(new Date().toLocaleTimeString() + '  ' + s); lines.length = Math.min(lines.length, 200); $('log').textContent = lines.join('\n'); }

// ---------- recordings, in IndexedDB ----------
const dbp = new Promise((ok, no) => {
  const r = indexedDB.open('ha', 1);
  r.onupgradeneeded = () => { r.result.createObjectStore('clips', { keyPath: 'id' }); r.result.createObjectStore('chunks', { keyPath: ['id', 'n'] }); };
  r.onsuccess = () => ok(r.result); r.onerror = () => no(r.error);
});
async function db(store, mode, f) {
  const d = await dbp;
  return new Promise((ok, no) => { const t = d.transaction(store, mode), r = f(t.objectStore(store)); t.oncomplete = () => ok(r?.result); t.onerror = t.onabort = () => no(t.error); });
}
const range = id => IDBKeyRange.bound([id, 0], [id, 1e9]);
let clips = [], open = null;

// Audio is written every 5 s while recording, so closing the page loses little.
let pending = [], chunkN = 0, writing = Promise.resolve();
function flush(c) {
  if (!pending.length) return;
  const b = new Uint8Array(pending.length * 166), n = chunkN++;
  pending.forEach((p, i) => b.set(p, i * 166)); pending = [];
  const row = { ...c };
  writing = writing.then(() => db('chunks', 'readwrite', s => s.put({ id: c.id, n, b }))).then(() => db('clips', 'readwrite', s => s.put(row)))
    .catch(e => { log('Could not save audio: ' + e); toast('The phone could not save the recording. Is storage full?'); });
}
// The display's lock. The code and the picture stay on this phone; the display only hears "open".
let lock = { on: false, set: false, pic: false, known: false }, lockCode = load('code', ''), lockPic = load('lockpic', '');
let noteUntil = 0;                       // the Notes page's button was tapped: the recording that starts now is a note
const rec = new Clips({
  open(c) { if (c.kind === 'meeting' && Date.now() < noteUntil) c.kind = 'note'; noteUntil = 0; if (c.kind === 'ptt' && lock.on) c.kind = 'code'; c.unsure = !lock.known; c.hid = uid(); c.auto = hubOn(); pending = []; chunkN = 0; render(); },
  packet(c, b) { pending.push(b); if (pending.length >= 250) flush(c); },
  async close(c) {
    flush(c); render();
    if (!c.packets) return;
    await writing;
    if (c.unsure && c.kind === 'ptt' && lock.on) { c.kind = 'code'; await db('clips', 'readwrite', s => s.put(c)); }      // it came before the display said it is locked
    log(`${c.kind}: ${(c.packets * 0.02).toFixed(1)} s saved`);
    clips = await db('clips', 'readonly', s => s.getAll());
    render(); renderClips();
    await sending; sendClips();
  }
});
const clipWav = async id => wav((await db('chunks', 'readonly', s => s.getAll(range(id)))).map(r => r.b));

// Recordings go to the hub by themselves, oldest first, in parts of about a minute. After a lost
// signal only the missing parts are sent. The hub then works on its own; we ask how far it is.
let sending = null, askT = 0, asks = 0;
const sendClips = () => sending ||= doSendClips().catch(e => log('Recordings: ' + why(e))).finally(() => sending = null);
const PART = 12;                                                         // stored pieces per part, 5 s each
async function doSendClips() {
  if (!hubOn()) return;
  let waiting = false, done = false;
  // An older hub would turn a note into tasks, so it waits for the hub's update.
  for (const c of clips.filter(c => c.auto && c.hub !== 'done' && (c.kind !== 'note' || remoteData.notesOk) && (c.kind !== 'code' || remoteData.codesOk)).sort((a, b) => (b.kind === 'code') - (a.kind === 'code') || a.start - b.start)) {
    const was = JSON.stringify([c.hub, c.text, c.reply, c.error]), keep = async o => { Object.assign(c, o); if (clips.includes(c)) await db('clips', 'readwrite', s => s.put({ ...c, prog: undefined })); };
    try {
      let s = await api('api/clips/' + c.hid);
      if (s.state === 'new' || c.again) {
        if (s.state === 'new') {
          const rows = await db('chunks', 'readonly', s => s.getAll(range(c.id))), n = Math.ceil(rows.length / PART), have = new Set(s.parts);
          for (let i = 0; i < n; i++) if (!have.has(i)) {
            c.prog = `Sending ${Math.round(i / n * 100)}%`; renderClips();
            await api(`api/clips/${c.hid}/${i}`, { method: 'PUT', body: new Blob(rows.slice(i * PART, i * PART + PART).map(r => r.b)), ms: 90000 });
          }
          c.parts = n;
        }
        s = await send('api/clips/' + c.hid, 'POST', { parts: c.parts, kind: c.kind, started_at: new Date(c.start).toISOString(), ended_at: new Date(c.end || c.start + c.packets * 20).toISOString() });
        delete c.again;
      }
      c.prog = '';
      if (s.state === 'done') done = true; else waiting = true;
      Object.assign(c, { kind: s.kind === 'note' ? 'note' : c.kind, hub: s.state, text: s.transcript || '', reply: s.reply || '', to: s.to, error: s.error || '', retry: s.retry });
      if (c.kind === 'code' && s.state === 'done') { await tryCode(c); continue; }
      if (was !== JSON.stringify([c.hub, c.text, c.reply, c.error])) await keep({});
    } catch (e) {
      c.prog = ''; log('Recording: ' + e.message);
      if (e.status >= 400 && e.status < 500 && e.status !== 401) { await keep({ auto: false, error: 'Not sent: ' + ([404, 405].includes(e.status) ? 'the hub needs its update' : e.message) }); continue; }
      if (c.kind === 'code' && lock.on && !c.told) { c.told = true; command('lock net'); }
      renderClips(); break;                                              // no signal: the next refresh tries again
    }
  }
  renderClips();
  if (done) refresh();
  clearTimeout(askT);
  asks = waiting ? asks + 1 : 0;
  if (waiting && !document.hidden) askT = setTimeout(sendClips, clips.some(c => c.kind === 'code' && c.auto) ? 1000 : asks < 20 ? 3000 : 15000);
}
// What was said to the locked display. The right code opens it and leaves no trace. Anything else is
// kept, but not used as a command, because someone else may have said it.
async function tryCode(c) {
  enqueue('clips', c.hid, 'DELETE');
  const right = lockCode && saysCode(c.text, lockCode), late = Date.now() - (c.end || c.start) > 120000;
  if (right) { await eraseClip(c); if (lock.on && !late) command('lock open'); }
  else {
    Object.assign(c, { kind: 'ptt', auto: false, hub: '', hid: uid(), reply: 'Said while the display was locked, so it was not used.' });
    await db('clips', 'readwrite', s => s.put({ ...c, prog: undefined }));
    if (lock.on) command('lock no');
  }
  refresh();
}
// Puts a recording in the tasks, the calendar or the notes instead. The hub does it, so it needs a signal.
const PLACES = { tasks: 'Tasks', events: 'Calendar', notes: 'Notes' };
async function moveClip(c, to) {
  if (moving) return;
  moving = c.id; movingTo = to; renderClips();
  try {
    await refresh();                                                     // an edited note goes first
    const s = await api(`api/clips/${c.hid}/to`, { method: 'POST', body: JSON.stringify({ to }), headers: { 'Content-Type': 'application/json' }, ms: 90000 });
    Object.assign(c, { kind: s.kind, reply: s.reply, to: s.to });
    if (clips.includes(c)) await db('clips', 'readwrite', st => st.put({ ...c, prog: undefined }));
    toast(s.reply); await refresh();
  } catch (e) { toast('Not moved: ' + (e.status === 404 ? 'the hub no longer has its text' : e.status === 503 ? 'Claude could not be used. Try again later' : e.message)); }
  moving = null; renderClips();
}
const places = c => hubOn() && remoteData.movesOk && c.hub === 'done' && c.text && c.kind !== 'code' ? el('div', { className: 'places', role: 'group', ariaLabel: 'Put this in' },
  ...Object.entries(PLACES).map(([k, t]) => el('button', { textContent: moving === c.id && movingTo === k ? 'Moving' : t, className: (c.to || []).includes(k) ? 'main' : '', ariaPressed: String((c.to || []).includes(k)), disabled: !!moving, onclick: () => moveClip(c, k) }))) : null;
let moving = null, movingTo = '';
async function resend(c) {
  Object.assign(c, { hid: c.hid || uid(), auto: true, again: true, error: '' }); asks = 0;
  await db('clips', 'readwrite', s => s.put(c));
  await sending; sendClips(); renderClips();
}

// ---------- hub ----------
async function api(path, o = {}) {
  let r;
  try { r = await fetch(hub.url.replace(/\/*$/, '/') + path, { ...o, signal: AbortSignal.timeout?.(o.ms || 20000), headers: { Authorization: 'Bearer ' + hub.token, ...o.headers } }); }
  catch { throw Error('no answer. Check the signal'); }
  if (!r.ok) throw Object.assign(Error(r.status === 401 ? 'the token is wrong' : 'the hub answered ' + r.status), { status: r.status, said: r.status === 502 && (await r.json().catch(() => null))?.error });
  return r.json();
}
const send = (path, method, body) => api(path, { method, body: JSON.stringify(body), headers: { 'Content-Type': 'application/json' } });
let refreshing = null;
// A change made while a refresh was running goes out right after it.
const refresh = () => refreshing ||= doRefresh().finally(() => { refreshing = null; if (hubOk && next() >= 0) refresh(); });
// Notes wait on the phone while the hub is from before it could store them.
const next = () => queue.findIndex(q => q.k !== 'notes' || remoteData.notesOk);
const saveHub = () => { save('copy', remoteData); save('queue', queue); };
// What a queued change does to this phone's copy.
function apply({ k, id, method, body }) {
  if (k === 'clips') return;
  if (k === 'pins') { remoteData.screen = { ...remoteData.screen, pin: method === 'POST' ? { id, text: body.text } : null }; return; }
  const l = remoteData[k], i = l.findIndex(x => x.id === id);
  if (method === 'DELETE') { if (i >= 0) l.splice(i, 1); }
  else if (i >= 0) l[i] = { ...l[i], ...body };
  else if (method === 'POST') l.push({ done: false, priority: 1, ...body, id });
}
function enqueue(k, id, method, body) { const op = { k, id, method, body }; queue.push(op); apply(op); saveHub(); }
// In order, each until the hub has answered. Repeating one is harmless: new items carry their own id.
async function sendQueue() {
  for (let i; (i = next()) >= 0;) {
    const op = queue[i], { k, id, method, body } = op;
    try { await send(`api/${k}${method === 'POST' ? '' : '/' + id}`, method, method === 'POST' ? { ...body, id } : body); }
    catch (e) {
      if (k === 'notes' && method === 'POST' && e.status === 404) { remoteData.notesOk = false; continue; }
      if (!(e.status >= 400 && e.status < 500) || [401, 403, 408, 429].includes(e.status)) throw e;
      if (method !== 'DELETE') { log(`Not accepted by the hub (${e.status}): ${method} ${k}`); toast('One change was refused: the item may be gone'); }
      remoteData.rev = 0;                                               // fetch everything again
    }
    queue.splice(queue.indexOf(op), 1); saveHub();
  }
}
async function doRefresh() {
  if (hubOn()) try {
    for (const k of ['tasks', 'events', 'notes']) while (local[k].length) {      // made before the hub was set up
      const { id, done, ...row } = local[k].shift();
      if (!done) enqueue(k, id, 'POST', row);
      save('local', local);
    }
    await sendQueue();
    const url = hub.url;
    let s = await api('api/sync?since=' + remoteData.rev);
    if (s.rev < remoteData.rev || s.notes && !remoteData.notesOk && remoteData.rev) { remoteData.rev = 0; s = await api('api/sync?since=0'); }      // another or restored database
    if (!remoteData.rev) remoteData = { ...none(), screen: remoteData.screen };
    remoteData.notesOk = !!s.notes; remoteData.codesOk = !!s.codes; remoteData.movesOk = !!s.moves; remoteData.hidesOk = !!s.hides; remoteData.csync = s.claude_sync || null;
    for (const n of s.notes || []) if (n.deleted) {                      // deleted on the Manage page: its audio is still here
      const c = (await clipsRead, clips).find(c => c.hid === n.id && c.kind === 'note' && !c.gone);
      if (c) { Object.assign(c, { gone: true, reply: 'This note was deleted. Its recording is still on this phone.' }); await db('clips', 'readwrite', st => st.put({ ...c, prog: undefined })); }
    }
    for (const k of ['tasks', 'events', 'meetings', 'notes']) {
      const m = new Map(remoteData[k].map(x => [x.id, x]));
      for (const x of s[k] || []) x.deleted ? m.delete(x.id) : m.set(x.id, x);
      remoteData[k] = [...m.values()];
    }
    remoteData.rev = s.rev;
    const screen = await api('api/screen');
    if (hub.url !== url) return;                                         // the hub was changed meanwhile
    remoteData.screen = screen; remoteData.at = Date.now();
    queue.forEach(apply); saveHub();                                     // changes made during this refresh
    hubState = 'Connected'; hubOk = true;
    sendClips();
  } catch (e) { hubState = 'Not reached: ' + e.message; hubOk = false; log('Hub: ' + e.message); }
  render(); push();
}
async function change(k, id, method, body) {           // task / event edits, here or on the hub
  if (hubOn()) {
    enqueue(k, id || uid(), method, body); render(); push(); refresh();
    return true;
  }
  const i = local[k].findIndex(x => x.id === id);
  if (method === 'POST') local[k].push({ id: uid(), done: false, priority: 1, ...body });
  else if (i >= 0) method === 'DELETE' ? local[k].splice(i, 1) : Object.assign(local[k][i], body);
  save('local', local); render(); push();
  return true;
}
const pinText = () => hubOn() ? remoteData.screen?.pin?.text || '' : local.pin;
const doc = () => screenText(data().tasks, data().events, pinText(), undefined, latestNotes(data().notes));

// ---------- Bluetooth ----------
let device = null, ch = {}, state = 'off', wanted = false, fw = {}, remoteSeen = 0, page = 0, shown = null, sender = null;
let chain = Promise.resolve();
// One write at a time: browsers refuse overlapping ones.
const write = (c, b) => { const p = chain.then(() => (c.writeValueWithResponse || c.writeValue).call(c, b)); chain = p.catch(() => {}); return p; };
const enc = s => new TextEncoder().encode(s);
const bytes = v => new Uint8Array(v.buffer.slice(v.byteOffset, v.byteOffset + v.byteLength));
const text = v => new TextDecoder().decode(v);
const why = e => e?.message || (typeof e === 'object' ? e?.name : 'Bluetooth error ' + e) || 'unknown error';

async function connect() {
  if (!navigator.bluetooth) { $('nobt').hidden = false; return; }
  try {
    device = await navigator.bluetooth.requestDevice({ filters: [{ services: [U.svc] }], optionalServices: [U.svc, U.ota] });
  } catch (e) {
    log('Picker: ' + why(e));
    if (e?.name !== 'NotFoundError') toast('No display chosen: ' + why(e));
    return;
  }
  device.addEventListener('gattserverdisconnected', gone);
  wanted = true;
  link();
}
let linking = false;
async function link() {
  if (linking || !device || !wanted || document.hidden) return;
  linking = true;
  let delay = 1000;
  while (wanted && !document.hidden && state !== 'on') {
    state = 'busy'; render();
    try {
      const g = await device.gatt.connect(), s = await g.getPrimaryService(U.svc), c = {};
      for (const k of ['audio', 'status', 'ctrl', 'screen']) c[k] = await s.getCharacteristic(U[k]).catch(() => null);
      if (!c.audio || !c.status) throw Error('this is not the assistant display');
      try {
        const o = await g.getPrimaryService(U.ota);
        for (const k of ['otaCtrl', 'otaData', 'otaInfo']) c[k] = await o.getCharacteristic(U[k]);
        await listen(c.otaCtrl, v => sender?.reply(text(v)));
      } catch { c.otaCtrl = null; }                    // firmware from before 0.4
      ch = c;
      await listen(c.status, v => status(text(v)));
      await listen(c.audio, v => rec.packet(bytes(v)));
      state = 'on'; shown = null;
      log('Connected');
      await readFw(); awake(); push();
      if (paged()) write(ch.ctrl, enc('page')).catch(() => {});
    } catch (e) {
      log('Connect: ' + why(e)); state = 'off';
      try { device.gatt.disconnect(); } catch {}
      render();
      await sleep(delay); delay = Math.min(delay * 2, 15000);
    }
  }
  linking = false; render();
}
// A browser may hand out the same object after a reconnect: then the old listener must go, or everything counts twice.
const heardBy = new WeakMap();
async function listen(c, f) { const h = e => f(e.target.value); c.removeEventListener('characteristicvaluechanged', heardBy.get(c)); heardBy.set(c, h); c.addEventListener('characteristicvaluechanged', h); await c.startNotifications(); }
function gone() {
  if (state !== 'on') return;
  state = 'off'; ch = {}; fw = {}; remoteSeen = 0; lock.known = false;
  log('Disconnected'); rec.finish(); render();
  if (wanted) setTimeout(link, 500);
}
function drop() {
  try { device?.gatt.disconnect(); } catch {}
  gone();
}
function status(t) {
  if (t.startsWith('page ')) { page = +t.slice(5); return render(); }
  if (t.startsWith('lock ')) { const [on, set, pic] = t.slice(5).split(' ').map(x => x === '1'); lock = { on, set, pic, known: true }; return render(); }
  if (t.startsWith('lockpic')) { lock.pic ||= t === 'lockpic ok'; toast(t === 'lockpic ok' ? 'The display has the picture' : 'The display could not keep the picture'); return render(); }
  remoteSeen = Date.now();
  if (!/^(idle|rec|ptt) /.test(t)) log(t);
  rec.status(t); render();
}
async function readFw() {
  fw = {};
  if (!ch.otaInfo) return;
  try { for (const p of text(await ch.otaInfo.readValue()).split(';')) { const [n, v] = p.split(' '); if (v) fw[n] = v; } } catch (e) { log('Version: ' + why(e)); }
}
const paged = () => state === 'on' && !!ch.ctrl && Object.entries(fw).some(([n, v]) => n !== 'remote' && !/^0\.[0-4]\.|^0\.5\.0$/.test(v));
const noted = () => paged() && !Object.entries(fw).some(([n, v]) => n !== 'remote' && /^0\.5\./.test(v));      // has the notes page
async function command(s) {
  if (state !== 'on' || !ch.ctrl) return toast('Connect the display first');
  try { await write(ch.ctrl, enc(s)); } catch (e) { toast('The display did not answer: ' + why(e)); }
}
// The e-ink flashes on every redraw, so send only what changed, once things settle.
let pushT = 0;
function push() {
  clearTimeout(pushT);
  pushT = setTimeout(async () => {
    const all = doc(), t = all.slice(all.indexOf('\n'));            // the clock alone is no reason to redraw
    if (state !== 'on' || !ch.screen || t === shown || sender || picBusy) return;
    try { for (const c of screenChunks(all)) await write(ch.screen, c); shown = t; } catch (e) { log('Screen: ' + why(e)); }
    render();
  }, 800);
}

// Leaving the page: hang up, so the display keeps the audio instead of sending it to a sleeping page.
document.addEventListener('visibilitychange', () => {
  if (document.hidden) { if (state === 'on' && !sender) drop(); }
  else { link(); awake(); refresh(); }
});
async function awake() {
  try { navigator.bluetooth?.setScreenDimEnabled?.(false); } catch {}      // Bluefy's own way
  try { await navigator.wakeLock?.request('screen'); } catch {}
}

// ---------- updates ----------
let manifest = null, fwMsg = '', fwPart = null, fwBad = false;
async function check() {
  try {
    const r = await fetch('fw/manifest.json', { cache: 'no-store' });
    if (!r.ok) throw Error('no release here yet');
    manifest = await r.json();
  } catch (e) { fwMsg = 'Could not check: ' + e.message; }
  renderFw();
}
const PHASE = { send: 'Sending to the display', relay: 'The display is sending it to the remote', 'press-remote': "Press the remote's button once to install. Its light blinks blue. You have 2 minutes.",
  'press-display': 'Press KEY1 on the display to install', flash: 'Installing. Keep it powered.' };
async function install(name) {
  if (sender || rec.recording) return;
  const it = manifest.firmware[name], io = {
    connected: () => state === 'on', command: s => write(ch.otaCtrl, enc(s)), data: b => write(ch.otaData, b) };
  fwBad = false;
  sender = new Sender(io, (p, f) => { fwMsg = PHASE[p]; fwPart = f ?? null; renderFw(); });
  fwMsg = 'Downloading'; fwPart = null; renderFw(); $('fw').previousElementSibling.scrollIntoView({ block: 'start' });
  try {
    const r = await fetch('fw/' + it.file, { cache: 'no-store' });
    if (!r.ok) throw Error('the download failed');
    const img = new Uint8Array(await r.arrayBuffer());
    if (await sha256(img) !== it.sha256) throw Error('the download is damaged');
    await sender.run(name, manifest.version, img, it.sha256);
    fwMsg = 'Installed. It is restarting. Keep this page open.';
  } catch (e) { fwBad = true; fwMsg = `Not updated: ${why(e)}. The old software is still there.`; log(fwMsg); }
  sender = null; fwPart = null; renderFw();
  if (!fwBad) confirmFw(name);
}

// New software only stays if its Bluetooth link comes back, so wait here until it has.
async function confirmFw(name) {
  const key = name === 'remote' ? 'remote' : name, t0 = Date.now(); let good = 0;
  await sleep(4000);
  while (Date.now() - t0 < 180000 && good < 6) {
    if (state === 'on') await readFw();
    good = state === 'on' && fw[key] === manifest.version ? good + 1 : 0;
    if (sender) return;
    if (good) fwMsg = 'Running ' + manifest.version + '. Checking that it stays up…';
    renderFw(); await sleep(5000);
  }
  fwBad = good < 6;
  fwMsg = fwBad ? 'The new version did not come back in 3 minutes. Keep the page open: after 10 minutes the device returns to its old software by itself.' : `Update finished. ${manifest.version} is running.`;
  log(fwMsg); renderFw();
}

// ---------- screen ----------
let view = 'today', editing = null;
const day = s => { const d = s.slice(0, 10), t = new Date(); if (d === dayISO(t)) return 'Today'; t.setDate(t.getDate() + 1); if (d === dayISO(t)) return 'Tomorrow';
  return new Date(d + 'T12:00').toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short' }); };
const when = s => s ? day(s) + (s.length > 10 ? ' ' + s.slice(11, 16) : '') : '';
const mmss = s => `${String(Math.floor(s / 60)).padStart(2, '0')}:${String(Math.floor(s % 60)).padStart(2, '0')}`;
const empty = t => el('li', {}, el('span', { className: 'dim', textContent: t }));

function render() {
  for (const v of ['today', 'notes', 'recordings', 'device']) $(v).hidden = v !== view;
  renderSync();
  document.querySelectorAll('nav button').forEach(b => b.dataset.v === view ? b.setAttribute('aria-current', 'page') : b.removeAttribute('aria-current'));
  $('date').textContent = new Date().toLocaleDateString('en-GB', { weekday: 'long', day: 'numeric', month: 'long' });
  const on = state === 'on', label = on ? (shown !== null ? 'Display synced' : 'Connected') : state === 'busy' ? 'Connecting…' : 'Connect display';
  document.querySelectorAll('.link').forEach(b => { b.className = 'pill link' + (on ? ' on' : ''); b.replaceChildren(el('i', { className: 'dot' }), label); });
  $('connect').textContent = on ? 'Disconnect' : state === 'busy' ? 'Connecting…' : 'Connect display';
  $('connect').disabled = !!sender;
  $('s-display').textContent = on ? 'Connected' : 'Not connected'; $('s-display').className = on ? 'good' : '';
  const heard = on && Date.now() - remoteSeen < 6000;
  $('s-remote').textContent = heard ? 'Linked' : on ? 'Not heard from' : '–'; $('s-remote').className = heard ? 'good' : '';
  const r = rec.recording;
  $('rec').hidden = !r;
  if (r) { $('reckind').textContent = { ptt: 'Listening', code: 'Listening for the code', note: 'Recording a note' }[r.kind] || 'Recording a meeting'; $('recstop').hidden = /ptt|code/.test(r.kind); $('rectime').textContent = mmss((Date.now() - r.start) / 1000); }
  $('meet').textContent = r?.kind === 'meeting' ? 'Stop meeting' : 'Start meeting'; $('meet').className = 'wide ' + (r?.kind === 'meeting' ? 'stop' : 'main'); $('meet').disabled = !on || r?.kind === 'note';
  $('recnote').textContent = r?.kind === 'note' ? 'Stop and save' : 'Record note'; $('recnote').className = r?.kind === 'note' ? 'stop' : ''; $('recnote').disabled = !!r && r.kind !== 'note';
  renderLists(); renderNotes(); renderEink(); renderLock(); renderFw();
  $('hubstate').textContent = hubOn() ? hubState || 'Connecting…' : 'Off';
  const n = queue.length, off = hubOn() && !hubOk && hubState;
  $('offline').hidden = !off;
  if (off) $('offline').textContent = `The hub can't be reached. ${n ? `${n} change${n > 1 ? 's are' : ' is'} saved on this phone and will be sent. ` : ''}${remoteData.at ? 'Lists as of ' + when(minuteISO(new Date(remoteData.at))) + '.' : ''}`;
}
function renderLists() {
  const d = data(), today = dayISO(), pinNow = pinText();
  const key = JSON.stringify([d.tasks, d.events, today, pinNow, editing]);
  if (renderLists.key === key) return;                 // status lines come every 2 s: leave the page alone
  renderLists.key = key;
  const ev = d.events.filter(e => e.start.slice(0, 10) >= today).sort((a, b) => a.start.localeCompare(b.start));
  const row = (k, x, lead, sub) => el('li', {}, lead, el('button', { className: 'plain t', style: 'justify-content:start;font-weight:400;color:inherit;padding:4px 0;display:block', onclick: () => edit(k, x), title: 'Edit' },
    x.title, sub ? el('small', { textContent: sub }) : null), el('button', { className: 'plain', textContent: 'Delete', ariaLabel: 'Delete ' + x.title, onclick: () => remove(k, x) }));
  $('events').replaceChildren(...ev.length ? ev.map(e => row('events', e, el('span', { className: 'time', textContent: e.start.length > 10 ? e.start.slice(11, 16) : 'All day' }), day(e.start) + (e.end?.length > 10 ? ' until ' + e.end.slice(11, 16) : '') + (e.location ? ' · ' + e.location : ''))) : [empty('Nothing coming up')]);
  const ts = sortTasks(d.tasks);
  $('tasks').replaceChildren(...ts.length ? ts.map(t => row('tasks', t, el('button', { className: 'plain', ariaLabel: 'Mark done: ' + t.title, onclick: async () => {
    if (await change('tasks', t.id, 'PATCH', { done: true })) toast('Done: ' + t.title, 'Undo', () => change('tasks', t.id, 'PATCH', { done: false })); } }, el('span', { className: 'box' })),
    [when(t.due), { claude: 'from Claude', meeting: 'from a meeting', voice: 'by voice' }[t.source], t.hidden && 'not on the display'].filter(Boolean).join(' · '))) : [empty('No open tasks')]);
  if (document.activeElement !== $('pin')) $('pin').value = pinNow;
  $('tonote').hidden = editing?.k !== 'tasks'; hideButton($('hidetask'), editing?.k === 'tasks' && d.tasks.find(t => t.id === editing.id));
  $('addtask').textContent = editing?.k === 'tasks' ? 'Save task' : 'Add task'; $('addevent').textContent = editing?.k === 'events' ? 'Save event' : 'Add event';
}
// Notes have their own page: written down as they are, no Claude. A spoken one shares its id with its recording.
const clipOf = n => clips.find(c => c.hid === n.id);
let noteEdit = null;
const full = new Set();                                                   // notes shown whole
function renderNotes() {
  const l = [...data().notes].sort((a, b) => new Date(b.at) - new Date(a.at)), old = hubOn() && hubOk && !remoteData.notesOk;
  $('noteold').hidden = !old;
  const wait = clips.filter(c => c.kind === 'note' && !l.some(n => n.id === c.hid)).sort((a, b) => b.start - a.start);
  const state = c => c.prog || c.error || (!hubOn() ? 'Kept as audio. It becomes text once the hub is set up.' : old ? "Waiting for the hub's update" : c.hub === 'done' ? c.reply : c.hub === 'waiting' ? 'Being turned into text' : hubOk ? 'Waiting to be sent' : 'Waiting for a signal');
  const key = JSON.stringify([l, playing, clips.map(c => [c.hid, c.to]), moving, remoteData.movesOk, [...full], open, wait.map(c => [c.id, state(c)]), noteEdit]);
  if (key === renderNotes.key) return;
  renderNotes.key = key;
  $('savenote').textContent = noteEdit ? 'Save changes' : 'Save note'; $('cancelnote').hidden = !noteEdit; hideButton($('hidenote'), l.find(n => n.id === noteEdit));
  const waiting = wait.map(c => el('li', { style: 'flex-wrap:wrap;padding-block:10px;gap:2px 6px' },
    el('small', { style: 'flex:1', textContent: `${when(minuteISO(new Date(c.start)))} · ${mmss(c.packets * 0.02)}` }),
    el('button', { className: 'plain', textContent: playing === c.id ? 'Close' : 'Play', onclick: () => play(c) }),
    c.error && hubOn() ? el('button', { className: 'plain', textContent: 'Try again', onclick: () => resend(c) }) : null,
    el('button', { className: 'plain', textContent: open === c.id ? 'Really delete?' : 'Delete', onclick: () => delClip(c) }),
    el('p', { className: 'dim', style: 'flex-basis:100%', textContent: state(c) }),
    playing === c.id ? el('audio', { controls: true, src: playURL, autoplay: true }) : null));
  $('notelist').replaceChildren(...waiting, ...l.length ? l.map(n => { const c = clipOf(n); return el('li', { style: 'flex-wrap:wrap;padding-block:10px;gap:2px 6px' },
    el('small', { style: 'flex:1', textContent: when(minuteISO(new Date(n.at))) + (n.hidden ? ' · not on the display' : '') }),
    c ? el('button', { className: 'plain', textContent: playing === c.id ? 'Close' : 'Play', onclick: () => play(c) }) : null,
    el('button', { className: 'plain', textContent: 'Edit', onclick: () => { noteEdit = n.id; $('note').value = n.text; $('note').focus(); render(); } }),
    el('button', { className: 'plain', textContent: 'Delete', onclick: () => removeNote(n) }),
    el('p', { dir: 'auto', style: 'flex-basis:100%;white-space:pre-wrap;overflow-wrap:anywhere', textContent: full.has(n.id) ? n.text : n.short || twoLines(n.text) }),
    n.text.trim() !== (n.short || twoLines(n.text)) ? el('button', { className: 'plain', textContent: full.has(n.id) ? 'Show less' : 'Show all', onclick: () => { full.delete(n.id) || full.add(n.id); render(); } }) : null,
    c ? places(c) : null,
    c && playing === c.id ? el('audio', { controls: true, src: playURL, autoplay: true }) : null); }) : waiting.length ? [] : [empty('No notes yet')]);
}
async function removeNote(n) {                         // with its recording; Undo brings back the text
  const c = clipOf(n);
  if (noteEdit === n.id) { noteEdit = null; $('note').value = ''; }
  await change('notes', n.id, 'DELETE');
  if (c && playing === c.id) playing = null;
  if (c) await eraseClip(c);
  toast('Note deleted', 'Undo', () => change('notes', null, 'POST', { text: n.text, short: n.short, at: n.at, source: n.source }));
}
async function saveNote() {
  const text = $('note').value.trim();
  if (!text) return $('note').focus();
  if (noteEdit) await change('notes', noteEdit, 'PATCH', { text, short: '' }); else await change('notes', null, 'POST', { text, at: new Date().toISOString(), source: 'app' });
  noteEdit = null; $('note').value = ''; render();
}
function edit(k, x) {
  const s = (k === 'tasks' ? x.due : x.start) || '';
  editing = { k, id: x.id }; $('title').value = x.title; $('day').value = s.slice(0, 10); $('clock').value = s.slice(11, 16); $('until').value = (x.end || '').slice(11, 16);
  $('title').focus(); render();
}
async function remove(k, x) {
  const { id, rev, deleted, ...body } = x;
  if (await change(k, x.id, 'DELETE')) toast('Deleted: ' + x.title, 'Undo', () => change(k, null, 'POST', body));
}
async function submit(k) {
  const title = $('title').value.trim(); let d = $('day').value; const t = $('clock').value;
  if (!title) return $('title').focus();
  if (t && !d) d = dayISO();
  if (k === 'events' && !d) { toast('Choose a date for the event'); return $('day').focus(); }
  const at = d ? d + (t ? 'T' + t : '') : '', u = $('until').value;
  if (k === 'events' && t && u && u <= t) { toast('The end must be after the start'); return $('until').focus(); }
  const body = k === 'tasks' ? { title, due: at } : { title, start: at, end: t && u ? d + 'T' + u : '' };
  const e = editing?.k === k ? editing.id : null;
  if (await change(k, e, e ? 'PATCH' : 'POST', body)) {
    if (editing && !e) await change(editing.k, editing.id, 'DELETE');      // turned a task into an event, or back
    editing = null; for (const i of ['title', 'day', 'clock', 'until']) $(i).value = ''; render();
  }
}
// Starts the user's scheduled task at Claude, which copies its tasks to the hub. They arrive with a later refresh.
let asking = false, csyncSaid = '';
async function claudeSync() {
  if (asking) return;
  asking = true; csyncSaid = ''; renderSync();
  try { const r = await send('api/claude/sync', 'POST', {}); remoteData.csync = { on: true, at: r.at }; }
  catch (e) { csyncSaid = 'Not started: ' + (e.status === 502 && e.said || e.message); }
  asking = false; renderSync();
}
function renderSync() {
  const c = remoteData.csync, at = c?.at * 1000, recent = at && Date.now() - at < 36e5, hm = recent && minuteISO(new Date(at)).slice(11);
  $('csync').hidden = !hubOn(); $('csync').disabled = asking || !c?.on || Date.now() - at < 12e4;
  $('csync').textContent = asking ? 'Asking Claude' : 'Sync with Claude';
  const t = csyncSaid || (!hubOk ? '' : !c ? "The hub on the Pi needs its update for this button." : !c.on ? 'Not set up yet. On the Pi, run: bash ~/handheldassistant/hub/keys.sh sync'
    : recent ? `Claude was asked at ${hm}. Changes show here a few minutes later.` : '');
  $('csyncnote').hidden = !hubOn() || !t; $('csyncnote').textContent = t;
}
// Kept, but not sent to the display. The Manage page does this for many at once.
function hideButton(b, x) { b.hidden = !x || hubOn() && !remoteData.hidesOk; b.textContent = x?.hidden ? 'Put on the display' : 'Take off the display'; }
async function hide(k, id) {
  const x = data()[k].find(x => x.id === id);
  if (!x) return;
  const was = x.hidden;
  await change(k, id, 'PATCH', { hidden: !was }); toast(was ? 'Back on the display' : 'Off the display. It is still in your list');
  if (k === 'tasks') { editing = null; for (const i of ['title', 'day', 'clock', 'until']) $(i).value = ''; } else { noteEdit = null; $('note').value = ''; }
  render();
}
// For something said that became a task but was meant as a note. The note is made before the task goes.
async function toNote() {
  const x = editing?.k === 'tasks' && data().tasks.find(t => t.id === editing.id), title = $('title').value.trim();
  if (!x || !title) return;
  const id = x.id;
  await change('notes', null, 'POST', { text: [title, x.notes].filter(Boolean).join('\n'), at: x.created_at || new Date().toISOString(), source: x.source || 'app' });
  await change('tasks', id, 'DELETE');
  editing = null; for (const i of ['title', 'day', 'clock', 'until']) $(i).value = ''; render();
  toast('Moved to notes');
}
function renderEink() {
  for (const b of $('pages').children) { b.className = +b.dataset.p === page ? 'main' : ''; b.setAttribute('aria-pressed', +b.dataset.p === page); }
  if (view !== 'device') return;
  const r = rec.recording, strip = { text: r ? /ptt|code/.test(r.kind) ? 'Listening...' : 'REC  ' + mmss((Date.now() - r.start) / 1000) : 'Hold the remote button to talk', rec: !!r, remote: Date.now() - remoteSeen < 6000, phone: state === 'on' };
  if (lock.on && !r) Object.assign(strip, { text: 'Hold the remote, say your code', locked: true });
  const t = doc(), key = t + JSON.stringify(strip) + page + lock.on + lockPic.length;
  if (key !== renderEink.key) { renderEink.key = key; preview($('eink'), t, strip, page); if (lock.on) lockPreview($('eink'), unb64(lockPic)); }
}
const b64 = b => { let s = ''; for (const x of b) s += String.fromCharCode(x); return btoa(s); }, unb64 = s => Uint8Array.from(atob(s), c => c.charCodeAt(0));
function renderLock() {
  const on = state === 'on' && lock.known;
  $('lockstate').textContent = !on ? state === 'on' ? 'Update the display first, further down this page.' : 'Connect the display first.'
    : !hubOn() || !remoteData.codesOk ? 'The hub on the Pi needs its update before it can hear a code.'
    : lock.on ? 'Locked now' : lock.set ? 'On. It locks after 5 minutes without use, or with KEY3.' : 'Off';
  $('locknow').hidden = !on || !lock.set; $('locknow').textContent = lock.on ? 'Unlock' : 'Lock now';
  $('lockoff').hidden = !on || !lock.set; $('lockset').textContent = lock.set ? 'New code' : 'Turn on';
  $('lockset').disabled = !on || !hubOn() || !remoteData.codesOk;
  $('picsend').disabled = !on || !grey || picBusy;
  $('picbox').hidden = !grey;
}
// The chosen picture, made grey and cut to its edges. Only black or white can be shown, so a slider sets what becomes black.
let grey = null, picBusy = false;
async function choosePic(file) {
  try {
    const u = URL.createObjectURL(file), im = await new Promise((ok, no) => { const i = new Image(); i.onload = () => ok(i); i.onerror = no; i.src = u; });
    const draw = (sx, sy, sw, sh, w, h) => { const c = el('canvas', { width: w, height: h }), g = c.getContext('2d'); g.fillStyle = '#fff'; g.fillRect(0, 0, w, h); g.imageSmoothingQuality = 'high'; g.drawImage(im, sx, sy, sw, sh, 0, 0, w, h);
      const d = g.getImageData(0, 0, w, h).data, o = new Uint8Array(w * h); for (let i = 0; i < o.length; i++) o[i] = d[i * 4] * .3 + d[i * 4 + 1] * .59 + d[i * 4 + 2] * .11; return o; };
    const W = im.naturalWidth, H = im.naturalHeight, k = Math.min(1, 800 / Math.max(W, H)), w = Math.max(1, Math.round(W * k)), h = Math.max(1, Math.round(H * k)), a = draw(0, 0, W, H, w, h);
    const back = a[0]; let x0 = w, x1 = -1, y0 = h, y1 = -1;
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) if (Math.abs(a[y * w + x] - back) > 24) { x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y); }
    if (x1 < 0) throw Error('it is all one colour');
    const cw = x1 - x0 + 1, chh = y1 - y0 + 1, z = Math.min(560 / cw, 380 / chh), pw = Math.max(1, Math.round(cw * z)), ph = Math.max(1, Math.round(chh * z));
    const px = draw(x0 / k, y0 / k, cw / k, chh / k, pw, ph);
    if (back < 100) for (let i = 0; i < px.length; i++) px[i] = 255 - px[i];       // light on dark: turn it round, the screen is white
    const hist = new Array(256).fill(0); for (const v of px) hist[v]++;             // the level that best splits dark from light (Otsu)
    let sum = 0, sb = 0, nb = 0, best = 0, cut = 128; hist.forEach((c, i) => sum += c * i);
    hist.forEach((c, i) => { nb += c; sb += c * i; const nf = px.length - nb; if (nb && nf) { const d = sb / nb - (sum - sb) / nf, v = nb * nf * d * d; if (v > best) { best = v; cut = i + 1; } } });
    grey = { px, w: pw, h: ph }; $('piccut').value = cut; URL.revokeObjectURL(u); showPic();
  } catch (e) { toast('That picture could not be used: ' + (e.message || 'unknown format')); }
}
const packed = () => packPic(grey.px, grey.w, grey.h, +$('piccut').value);
function showPic() { renderLock(); const c = $('picshow').getContext('2d'); c.fillStyle = '#e6e5dd'; c.fillRect(0, 0, 648, 438); lockPreview($('picshow'), packed()); }
async function sendPic() {
  const p = packed(); picBusy = true; clearTimeout(pushT); renderLock();
  try { const l = screenChunks(p); for (let i = 0; i < l.length; i++) { await write(ch.screen, l[i]); if (i % 10 === 0) $('picsend').textContent = `Sending ${Math.round(i / l.length * 100)}%`; }
    lockPic = b64(p); save('lockpic', lockPic); } catch (e) { toast('Not sent: ' + why(e)); }
  picBusy = false; $('picsend').textContent = 'Send to the display'; render(); push();
}
function renderFw() {
  const k = Object.keys(fw), out = [];
  if (fwMsg) out.push(el('p', { textContent: fwMsg, className: fwBad ? 'warn' : '', style: 'margin-bottom:8px;font-weight:600' }));
  if (fwPart != null) out.push(el('progress', { value: fwPart, max: 1 }));
  if (state !== 'on') out.push(el('p', { className: 'dim', textContent: 'Connect the display to see its version.' }));
  else if (!k.length) out.push(el('p', { className: 'dim', textContent: 'This display needs one install over USB before it can update from here.' }));
  else for (const n of k.sort()) {
    const nv = manifest?.firmware[n] && manifest.version, b = el('div', { className: 'kv', style: 'align-items:center' }, el('span', { textContent: `${n === 'remote' ? 'Remote' : 'Display'} ${fw[n]}` }));
    b.append(nv && nv !== fw[n] ? el('button', { textContent: 'Update to ' + nv, disabled: !!sender || !!rec.recording, onclick: () => install(n) }) : el('span', {}, nv ? 'Up to date ' : '', nv ? el('button', { textContent: 'Reinstall', disabled: !!sender || !!rec.recording, onclick: () => install(n) }) : ''));
    out.push(b);
  }
  if (k.length && !fw.remote) out.push(el('p', { className: 'dim', textContent: 'Remote: not linked, or needs its first install over USB.' }));
  out.push(el('div', { className: 'row' }, sender ? el('button', { textContent: 'Cancel update', onclick: () => ch.otaCtrl && write(ch.otaCtrl, enc('abort')).catch(() => {}) })
    : el('button', { textContent: 'Check for updates', onclick: async () => { fwMsg = ''; fwBad = false; await readFw(); check(); } })));
  $('fw').replaceChildren(...out);
}
let playing = null, playURL = '';
function renderClips() {
  renderNotes();
  $('moveold').hidden = !(hubOn() && hubOk && !remoteData.movesOk);
  const own = new Set(data().notes.map(n => n.id)), l = clips.filter(c => c.kind !== 'note' && !own.has(c.hid)).sort((a, b) => b.start - a.start);
  $('clips').replaceChildren(...l.length ? l.map(c => el('li', { style: 'flex-wrap:wrap;padding-block:10px' },
    el('span', { className: 't' }, { ptt: 'Voice command', code: 'Lock code' }[c.kind] || 'Meeting', el('small', { textContent: `${when(minuteISO(new Date(c.start)))} · ${mmss(c.packets * 0.02)}` })),
    el('button', { textContent: playing === c.id ? 'Close' : 'Play', onclick: () => play(c) }), el('button', { textContent: 'Share', onclick: () => share(c) }),
    el('button', { className: 'plain', textContent: open === c.id ? 'Really delete?' : 'Delete', onclick: () => delClip(c) }),
    playing === c.id ? el('audio', { controls: true, src: playURL, autoplay: true }) : null,
    c.text ? el('p', { dir: 'auto', style: 'flex-basis:100%;margin:6px 0 0', textContent: c.text }) : null,
    c.reply ? el('p', { dir: 'auto', style: 'flex-basis:100%;margin:4px 0 0;font-weight:600', textContent: c.reply }) : null,
    places(c),
    !hubOn() || c.hub === 'done' ? null : el('span', { style: 'flex-basis:100%;display:flex;align-items:center;justify-content:space-between;gap:10px' },
      el('small', { className: 'dim', textContent: c.prog || (c.error ? c.error + (c.auto && c.retry ? '. The hub tries again by itself.' : '') : !c.auto ? '' : c.hub === 'waiting' ? 'On the hub, being turned into text' : hubOk ? 'Waiting to be sent' : 'Waiting for a signal') }),
      !c.auto || c.error ? el('button', { textContent: c.error ? 'Try again' : 'Send to hub', onclick: () => resend(c) }) : null)))
    : [empty('None yet')]);
  $('meetings').replaceChildren(...(hubOn() ? [...remoteData.meetings].sort((a, b) => (b.started_at || '').localeCompare(a.started_at || '')) : []).flatMap((m, i) => [i ? null : el('h2', { textContent: 'Meeting notes' }),
    el('div', { className: 'card' }, el('b', { textContent: m.title || 'Meeting' }), el('p', { textContent: m.summary || '' }), ...(m.decisions || []).map(d => el('p', { className: 'dim', textContent: 'Decided: ' + d })),
      ...(m.action_items || []).map((a, n) => el('div', { className: 'kv', style: 'align-items:center' }, el('span', { textContent: a.title }), el('button', { textContent: a.task_id ? 'Added' : 'Add task', onclick: async () => {
        try { await send(`api/meetings/${m.id}/items/${n}`, 'POST', { accept: !a.task_id }); await refresh(); renderClips(); } catch (e) { toast('Not saved: ' + e.message); } } }))))]).filter(Boolean));
}
async function play(c) {
  URL.revokeObjectURL(playURL); playURL = '';
  if (playing === c.id) playing = null;
  else { const w = await clipWav(c.id); playURL = URL.createObjectURL(w.blob); playing = c.id; if (w.lost) log(`${w.lost} packets missing, filled with silence`); }
  renderClips();
}
// iOS shares only straight from a tap, so the file is made first and offered again if that took too long.
async function share(c) {
  const name = `${{ ptt: 'voice', code: 'code', note: 'note' }[c.kind] || 'meeting'}_${minuteISO(new Date(c.start)).replace(/[-:]/g, '').replace('T', '_')}.wav`;
  const f = new File([(await clipWav(c.id)).blob], name, { type: 'audio/wav' });
  const go = async () => { try { await navigator.share({ files: [f] }); return true; } catch (e) { return e.name === 'AbortError'; } };
  if (navigator.canShare?.({ files: [f] })) { if (!await go()) toast('Ready to share', 'Share', go); return; }
  const a = el('a', { href: URL.createObjectURL(f), download: name }); a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 60000);
}
async function delClip(c) {
  if (open !== c.id) { open = c.id; renderClips(); setTimeout(() => { if (open === c.id) { open = null; renderClips(); } }, 4000); return; }
  open = null; if (playing === c.id) playing = null;
  if (hubOn() && c.auto && c.hub !== 'done') { enqueue('clips', c.hid, 'DELETE'); refresh(); }
  await eraseClip(c);
}
async function eraseClip(c) {
  await db('chunks', 'readwrite', s => s.delete(range(c.id))); await db('clips', 'readwrite', s => s.delete(c.id));
  clips = clips.filter(x => x.id !== c.id); renderClips();
}
let toastT = 0;
function toast(s, act, f) {
  const [t, b] = $('toast').children;
  t.textContent = s; b.textContent = act || 'OK'; b.onclick = () => { $('toast').hidden = true; f?.(); };
  $('toast').hidden = false; clearTimeout(toastT); toastT = setTimeout(() => $('toast').hidden = true, 7000);
}

// ---------- start ----------
document.querySelectorAll('nav button').forEach(b => b.onclick = () => { view = b.dataset.v; render(); renderClips(); document.querySelector('main').scrollTop = 0; });
document.querySelectorAll('.link').forEach(b => b.onclick = () => { if (state === 'off') connect(); else { view = 'device'; render(); } });
$('connect').onclick = () => { if (state === 'off') connect(); else { wanted = false; drop(); state = 'off'; render(); } };
for (const b of $('pages').children) b.onclick = () => { const p = +b.dataset.p; if (p === 2 && paged() && !noted()) return toast('Update the display first, further down this page'); page = p; render(); if (paged()) command('page ' + page); };
$('lockform').onsubmit = async e => {
  e.preventDefault(); const c = $('code').value.trim();
  if (!/^\d{4,8}$/.test(c)) { toast('The code is 4 to 8 digits'); return $('code').focus(); }
  lockCode = c; save('code', c); $('code').value = ''; $('code').blur();
  await command('lock set'); toast('The code is set. Say it digit by digit, or as a number.');
};
$('locknow').onclick = () => { if (!lock.on && !lockCode) return toast('Set the code on this phone first'); command(lock.on ? 'lock open' : 'lock now'); };
$('lockoff').onclick = () => { lockCode = ''; save('code', ''); command('lock off'); };
$('pic').onchange = () => { const f = $('pic').files[0]; if (f) choosePic(f); $('pic').value = ''; };
$('piccut').oninput = showPic; $('picsend').onclick = sendPic;
$('recstop').onclick = () => command('stop');
$('meet').onclick = () => command(rec.recording?.kind === 'meeting' ? 'stop' : 'start');
$('add').onsubmit = e => { e.preventDefault(); submit(editing?.k || 'tasks'); };
$('noteform').onsubmit = e => { e.preventDefault(); saveNote(); };
$('recnote').onclick = () => {
  if (rec.recording?.kind === 'note') return command('stop');
  if (state !== 'on') return toast('Connect the display first');
  if (Date.now() - remoteSeen >= 6000) return toast('Switch the remote on first. It is the microphone.');
  noteUntil = Date.now() + 5000; command('start');
};
$('cancelnote').onclick = () => { noteEdit = null; $('note').value = ''; render(); };
$('addtask').onclick = e => { e.preventDefault(); submit('tasks'); };
$('csync').onclick = claudeSync;
$('tonote').onclick = toNote; $('hidetask').onclick = () => hide('tasks', editing?.id); $('hidenote').onclick = () => hide('notes', noteEdit);
$('copymanage').onclick = () => copy(new URL('manage.html', location.href).href);
$('addevent').onclick = () => submit('events');
function setPin(t) {
  if (hubOn()) {
    const old = remoteData.screen?.pin?.id;
    if (old) enqueue('pins', old, 'DELETE');
    if (t) enqueue('pins', uid(), 'POST', { text: t });
    render(); push(); refresh();
  } else { local.pin = t; save('local', local); render(); push(); }
}
$('pinform').onsubmit = e => { e.preventDefault(); $('pin').blur(); setPin($('pin').value.trim()); };
$('unpin').onclick = () => { $('pin').value = ''; setPin(''); };
$('huburl').value = hub.url; $('hubtoken').value = hub.token;
$('hubform').onsubmit = e => {
  e.preventDefault();
  const url = $('huburl').value.trim(), token = $('hubtoken').value.trim();
  if (!/^https:\/\//.test(url) && !/^http:\/\/localhost/.test(url)) return toast('The address must start with https://');
  if (!token) return toast('Enter the token');
  hub = { url, token }; save('hub', hub); hubState = ''; hubOk = false; remoteData = none(); queue.forEach(apply); saveHub(); render(); refresh();
};
$('huboff').onclick = () => { hub = { url: '', token: '' }; save('hub', hub); $('huburl').value = $('hubtoken').value = ''; render(); renderClips(); push(); };
const copy = async t => { try { await navigator.clipboard.writeText(t); toast('Copied'); } catch { toast('Could not copy'); } };
$('copy').onclick = () => copy(location.href);
$('copylog').onclick = () => copy(lines.join('\n'));
$('nobt').hidden = !!navigator.bluetooth;
navigator.storage?.persist?.().catch(() => {});
render(); check();
const clipsRead = dbp.then(() => db('clips', 'readonly', s => s.getAll())).then(c => { clips = c; renderClips(); sendClips(); }).catch(e => { log('Recordings: ' + e); toast('This browser cannot store recordings'); });
refresh();
setInterval(() => { if (rec.recording || state === 'on') render(); }, 1000);
setInterval(() => { if (!document.hidden) refresh(); }, 30000);
addEventListener('online', () => refresh());
