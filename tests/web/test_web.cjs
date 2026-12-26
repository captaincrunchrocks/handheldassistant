// Drives the phone page in Chromium against a pretend display: node tests/web/test_web.cjs [shots-dir]
// Checks audio against tools/meeting_recv.py's decoder (app/Checks/make_packets.py).
const { chromium } = require('playwright'), http = require('http'), fs = require('fs'), path = require('path'), os = require('os');
const { execFileSync } = require('child_process'), crypto = require('crypto');
const root = path.join(__dirname, '../..'), shots = process.argv[2], tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'web'));
execFileSync('python3', ['-B', path.join(root, 'app/Checks/make_packets.py')], { cwd: tmp });
const packets = fs.readFileSync(tmp + '/packets.bin'), pcm = fs.readFileSync(tmp + '/pcm.bin'), img = crypto.randomBytes(60000);
const manifest = { version: '9.9.9', firmware: Object.fromEntries(['display-p5', 'remote'].map(n => [n, { file: n + '.bin', size: img.length, sha256: crypto.createHash('sha256').update(img).digest('hex') }])) };
const type = { '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json' };
const srv = http.createServer((q, r) => {
  const p = q.url.split('?')[0];
  if (p === '/fw/manifest.json') return r.end(JSON.stringify(manifest));
  if (/^\/fw\/.*bin$/.test(p)) return r.end(img);
  const f = path.join(root, 'web', p === '/' ? 'index.html' : path.basename(p));
  if (!fs.existsSync(f)) { r.statusCode = 404; return r.end(); }
  r.setHeader('content-type', type[path.extname(f)] || 'text/plain'); r.end(fs.readFileSync(f));
});
const ok = (c, w) => { console.log((c ? 'ok   ' : 'FAIL ') + w); if (!c) process.exitCode = 1; };

// Behaves like Bluefy: no writeValueWithResponse / WithoutResponse, and no overlapping writes.
function fake() {
  const id = n => `7a1e0${n}-4d2b-4c1e-9b8a-6a5f00c0ffee`, T = window.T = { screens: [], cmds: [], ota: null, overlap: false, drops: 0, lock: [0, 0, 0], pic: null, ver: '0.5.1' };
  let busy = false, on = false;
  const mk = (n, w) => { const c = new EventTarget(); c.notifying = false;
    c.startNotifications = async () => { c.notifying = true; };
    c.writeValue = async b => { if (busy) T.overlap = true; busy = true; await new Promise(r => setTimeout(r, 0)); busy = false; w?.(new Uint8Array(b)); };
    c.say = b => { if (!c.notifying || !on) return; c.value = new DataView(typeof b === 'string' ? new TextEncoder().encode(b).buffer : new Uint8Array(b).buffer); c.dispatchEvent(new Event('characteristicvaluechanged')); };
    c.readValue = async () => new DataView(new TextEncoder().encode('display-p5 ' + T.ver + ';remote 0.5.1').buffer);
    return c; };
  let buf = [];
  const C = { [id('002')]: mk(), [id('003')]: mk(), [id('004')]: mk('', b => { const s = new TextDecoder().decode(b); T.cmds.push(s); if (s.startsWith('page')) C[id('003')].say(s === 'page' ? 'page 1' : s); if (s.startsWith('lock ')) { const c = s.slice(5); if (c === 'set') T.lock[1] = 1; if (c === 'off') T.lock = [0, 0, 0]; if (c === 'now') T.lock[0] = 1; if (c === 'open') T.lock[0] = 0; } if (s.startsWith('lock ') || s === 'page') C[id('003')].say('lock ' + T.lock.join(' ')); }),
    [id('005')]: mk('', b => { if (b[0] & 1) buf = []; buf.push(...b.slice(1)); if (b[0] & 2 && b[0] & 4) { T.pic = buf; C[id('003')].say('lockpic ok'); } else if (b[0] & 2) T.screens.push(new TextDecoder().decode(new Uint8Array(buf))); }),
    [id('204')]: mk() };
  const oc = C[id('202')] = mk('', b => { const s = new TextDecoder().decode(b); if (s === 'abort') return oc.say('err cancelled');
    const m = s.match(/name=(\S+) ver=(\S+) size=(\d+) sha256=(\w+)/); T.ota = { name: m[1], size: +m[3], got: [], lost: 0 }; oc.say('ack 0'); });
  C[id('203')] = mk('', b => { const o = T.ota, off = new DataView(b.buffer).getUint32(0, true);
    if (o.lost < 2 && off > 9000 * (o.lost + 1)) { o.lost++; return; }          // lose two packets
    if (off !== o.got.length) return oc.say('ack ' + o.got.length);
    o.got.push(...b.slice(4));
    if (o.got.length % 1024 < 240 || o.got.length === o.size) oc.say('ack ' + o.got.length);
    if (o.got.length === o.size) { oc.say('press display'); setTimeout(() => { oc.say('flashing'); oc.say('done'); T.ver = '9.9.9'; gatt.disconnect(); }, 700); } });
  T.audio = C[id('002')]; T.status = C[id('003')];
  const dev = new EventTarget();
  const gatt = { connect: async () => { on = true; return gatt; }, disconnect() { if (!on) return; on = false; T.drops++; Object.values(C).forEach(c => c.notifying = false); dev.dispatchEvent(new Event('gattserverdisconnected')); },
    getPrimaryService: async () => ({ getCharacteristic: async u => { if (!C[u]) throw Error('none'); return C[u]; } }) };
  dev.gatt = gatt; T.dev = dev;
  Object.defineProperty(navigator, 'bluetooth', { configurable: true, value: { requestDevice: async () => dev, setScreenDimEnabled: v => T.dim = v } });
}

(async () => {
  await new Promise(r => srv.listen(0, r));
  const url = `http://localhost:${srv.address().port}/`, b = await chromium.launch(), errs = [];
  const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const p = global.pg = await ctx.newPage(); global.errs = errs; p.on('pageerror', e => errs.push(String(e))); p.on('console', m => m.type() === 'error' && errs.push(m.text()));
  await p.addInitScript(fake); await p.goto(url);
  const shot = n => shots && p.screenshot({ path: `${shots}/${n}.png` });
  const add = async (t, d, c, ev) => { await p.fill('#title', t); await p.fill('#day', d || ''); await p.fill('#clock', c || ''); await p.fill('#until', ev ? '11:30' : ''); await p.click(ev ? '#addevent' : '#addtask'); };
  const now = new Date(), tm = new Date(+now + 864e5), iso = d => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  await add('Send the price list', iso(tm)); await add('اطبع خمسين كتالوج'); await add('<b>Call Karim</b>'); await add('Supplier call', iso(tm), '10:30', true);
  await p.click('#today .link'); await p.waitForFunction(() => T.screens.length);
  let s = await p.evaluate(() => T.screens.at(-1));
  ok(/^N \d{4}-\d\d-\d\dT\d\d:\d\d\n/.test(s) && s.includes(`V ${iso(tm)}T10:30 ${iso(tm)}T11:30 Supplier call`) && s.includes('M 3\n') && s.includes('T <b>Call Karim</b>'), 'screen text sent: ' + JSON.stringify(s));
  ok(await p.locator('#tasks b').count() === 0, 'typed text is never markup');
  await p.waitForTimeout(300); await shot('today');
  const n = await p.evaluate(() => T.screens.length);
  await p.click('[aria-label="Mark done: Send the price list"]'); await p.waitForFunction(n => T.screens.length > n, n);
  ok(!(await p.evaluate(() => T.screens.at(-1))).includes('price list'), 'finished task leaves the display');
  await p.click('#toast button'); await p.waitForFunction(() => T.screens.at(-1).includes('price list')); ok(true, 'undo brings it back');
  await p.reload(); ok(await p.locator('#tasks li').count() === 3, 'tasks survive a reload');

  await p.click('nav [data-v=recordings]'); await p.click('#recordings .link'); await p.waitForFunction(() => T.status.notifying && T.audio.notifying);
  await p.waitForTimeout(100);
  // stop overtakes the last packets, as on the real display
  await p.evaluate(async raw => { const P = i => raw.slice(i * 166, i * 166 + 166), n = raw.length / 166; T.status.say('start mode=meeting rate=16000');
    for (let i = 0; i < n - 20; i++) T.audio.say(P(i)); await new Promise(r => setTimeout(r, 200)); }, [...packets]);
  ok(await p.isVisible('#rec') && await p.textContent('#meet') === 'Stop meeting', 'recording banner shows'); await shot('recording');
  await p.click('#recstop'); await p.waitForTimeout(50); ok(await p.evaluate(() => T.cmds.at(-1) === 'stop'), 'stop is sent');
  await p.evaluate(async raw => { const P = i => raw.slice(i * 166, i * 166 + 166), n = raw.length / 166; T.status.say('stop mode=meeting');
    await new Promise(r => setTimeout(r, 1700)); for (let i = n - 20; i < n; i++) T.audio.say(P(i)); }, [...packets]);
  await p.waitForSelector('#clips button'); ok(await p.locator('#clips li').count() === 1, 'one recording, late packets included');
  await p.click('#clips button:text("Play")'); await p.waitForSelector('audio');
  const got = Buffer.from(await p.evaluate(async () => [...new Uint8Array(await (await fetch(document.querySelector('audio').src)).arrayBuffer())]));
  ok(got.subarray(44).equals(pcm), `WAV equals the Python decoder's output (${pcm.length / 2} samples)`);
  await p.evaluate(raw => { for (let i = 0; i < 30; i++) { const q = raw.slice(i * 166, i * 166 + 166); q[5] = 3; T.audio.say(q); } }, [...packets]);
  await p.waitForFunction(() => document.querySelectorAll('#clips li').length === 2, null, { timeout: 6000 }); ok(true, 'a backlog clip with no start is kept');
  await shot('recordings');

  const hide = h => p.evaluate(h => { Object.defineProperty(document, 'hidden', { configurable: true, value: h }); document.dispatchEvent(new Event('visibilitychange')); }, h);
  const d0 = await p.evaluate(() => T.drops); await hide(true); ok(await p.evaluate(() => T.drops) === d0 + 1, 'leaving the page hangs up');
  await hide(false); await p.waitForFunction(() => T.audio.notifying); ok(true, 'coming back reconnects by itself');
  ok(await p.evaluate(() => T.dim) === false, 'asks Bluefy to keep the screen on');

  await p.click('nav [data-v=notes]'); await p.evaluate(() => T.status.say('idle x'));
  await p.click('#recnote'); await p.waitForTimeout(50); ok(await p.evaluate(() => T.cmds.at(-1) === 'start'), 'Record note starts the remote');
  await p.evaluate(raw => { T.status.say('start mode=meeting rate=16000'); for (let i = 0; i < 100; i++) T.audio.say(raw.slice(i * 166, i * 166 + 166)); }, [...packets]);
  await p.waitForTimeout(100); ok(await p.textContent('#reckind') === 'Recording a note' && await p.textContent('#recnote') === 'Stop and save', 'it records as a note, not a meeting'); await shot('recnote');
  const nrec = await p.evaluate(() => document.querySelectorAll('#clips li').length);
  await p.click('#recnote'); await p.evaluate(() => T.status.say('stop mode=meeting')); await p.waitForSelector('#notelist li button:text("Play")'); ok(await p.evaluate(() => document.querySelectorAll('#clips li').length) === nrec, 'it stays on the Notes page');
  await p.click('#notelist button:text("Delete")'); await p.click('#notelist button:text("Really delete?")'); await p.waitForFunction(() => !document.querySelector('#notelist button'));
  await p.fill('#note', 'المفاتيح في الدرج\n<b>second line</b>'); await p.click('#savenote');
  await p.waitForFunction(() => /\nS .*\tالمفاتيح في الدرج <b>second line<\/b>/.test(T.screens.at(-1))); ok(await p.locator('#notelist b').count() === 0, 'a typed note reaches the display, never as markup');
  await p.click('#notelist button:text("Edit")'); await p.fill('#note', 'Spare keys'); await p.click('#savenote'); ok(await p.locator('#notelist li', { hasText: 'Spare keys' }).count() === 1 && await p.locator('#notelist li').count() === 1, 'a note can be changed');
  await p.click('#notelist button:text("Delete")'); ok(await p.locator('#notelist button').count() === 0, 'and deleted'); await p.click('#toast button'); await p.waitForSelector('#notelist >> text=Spare keys'); ok(true, 'and brought back'); await shot('notes');
  await p.click('nav [data-v=device]'); await p.waitForSelector('text=Update to 9.9.9'); await p.waitForTimeout(200);
  ok(await p.getAttribute('#pages [data-p="1"]', 'aria-pressed') === 'true', 'shows the page the display says it is on'); await shot('device-tasks');
  await p.click('#pages [data-p="0"]'); await p.waitForTimeout(100); ok(await p.evaluate(() => T.cmds.at(-1) === 'page 0'), 'phone changes the page'); await shot('device');
  await p.click('#pages [data-p="2"]'); await p.waitForTimeout(100); ok(await p.evaluate(() => T.cmds.at(-1) === 'page 0'), 'older display: asks for the update instead of a notes page');
  await p.click('#fw .kv:has-text("Display") button'); await p.waitForSelector('text=Press KEY1', { timeout: 30000 }); await shot('update');
  await p.waitForSelector('text=Update finished. 9.9.9', { timeout: 50000 }); ok(await p.isVisible('text=Reinstall'), 'reconnects after the update, checks the version, offers Reinstall'); await shot('updated');
  ok(Buffer.from(await p.evaluate(() => T.ota.got)).equals(img) && await p.evaluate(() => T.ota.lost) === 2, 'update image arrives whole after two lost packets');
  await p.click('#pages [data-p="2"]'); await p.waitForTimeout(100); ok(await p.evaluate(() => T.cmds.at(-1) === 'page 2'), 'the notes page opens once the display is updated');
  ok(!await p.evaluate(() => T.overlap), 'writes never overlap');

  // the lock, with a pretend hub
  let said = 'Call Karim', known = false, sent = [], down = false;
  await ctx.route('https://hub.test/**', r => { const q = r.request(), u = new URL(q.url()).pathname, m = q.method(), h = { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*', 'access-control-allow-methods': '*' };
    const j = o => r.fulfill({ status: 200, headers: h, contentType: 'application/json', body: JSON.stringify(o) });
    if (down) return r.abort();
    if (m === 'OPTIONS') return r.fulfill({ status: 204, headers: h });
    if (u === '/api/sync') return j({ rev: 1, tasks: [], events: [], meetings: [], notes: [], pins: [], ...known && { codes: true } });
    if (u.startsWith('/api/clips/') && m === 'POST') { sent.push(JSON.parse(q.postData()).kind); return j({ state: 'done', kind: sent.at(-1), transcript: said, reply: '' }); }
    if (u.startsWith('/api/clips/') && m === 'GET') return j({ state: 'new', parts: [] });
    return j({}); });
  await p.evaluate(() => { document.querySelector('#clips').dataset.x = 1; });
  ok(await p.isDisabled('#lockset'), 'no lock without a hub to hear the code');
  await p.fill('#huburl', 'https://hub.test'); await p.fill('#hubtoken', 't'); await p.click('#hubform .main');
  await p.waitForFunction(() => /needs its update/.test(document.querySelector('#lockstate').textContent)); ok(await p.isDisabled('#lockset'), 'nor with a hub from before the lock');
  known = true; await p.evaluate(() => dispatchEvent(new Event('online'))); await p.waitForFunction(() => !document.querySelector('#lockset').disabled);
  await p.fill('#code', '4815'); await p.click('#lockset'); await p.waitForFunction(() => /locks after 5/.test(document.querySelector('#lockstate').textContent));
  ok(await p.evaluate(() => T.cmds.includes('lock set') && !T.cmds.some(c => c.includes('4815'))), 'the lock is switched on, and the code stays on the phone');
  // a colour logo on a transparent background
  const png = await p.evaluate(() => { const c = document.createElement('canvas'); c.width = 500; c.height = 300; const g = c.getContext('2d'); g.fillStyle = '#c1121f'; g.beginPath(); g.arc(150, 150, 90, 0, 7); g.fill(); g.fillStyle = '#2d6a4f'; g.font = 'bold 70px Arial'; g.fillText('LOGO', 250, 175); return c.toDataURL().split(',')[1]; });
  await p.setInputFiles('#pic', { name: 'logo.png', mimeType: 'image/png', buffer: Buffer.from(png, 'base64') }); await p.waitForSelector('#picbox:not([hidden])'); await p.locator('#picbox').scrollIntoViewIfNeeded(); await shot('lockpic');
  await p.click('#picsend'); await p.waitForFunction(() => T.pic); const pic = await p.evaluate(() => T.pic), pw = pic[2] | pic[3] << 8, ph = pic[4] | pic[5] << 8;
  ok(pic[0] === 80 && pw <= 624 && ph <= 420 && pw > 500 && pic.length === 6 + ((pw + 7) >> 3) * ph, `the picture arrives whole (${pw} x ${ph})`); if (shots) fs.writeFileSync(shots + '/pic.bin', Buffer.from(pic));
  await p.click('#locknow'); await p.waitForFunction(() => document.querySelector('#lockstate').textContent === 'Locked now'); await p.evaluate(() => document.querySelector('main').scrollTop = 0); await p.waitForTimeout(100); await shot('locked');
  const speak = async w => { said = w; const k = sent.length; await p.evaluate(raw => { T.status.say('start mode=ptt rate=16000'); for (let i = 0; i < 40; i++) { const q = raw.slice(i * 166, i * 166 + 166); q[5] |= 2; T.audio.say(q); } T.status.say('stop mode=ptt'); }, [...packets]); for (let i = 0; i < 100 && sent.length === k; i++) await p.waitForTimeout(100); await p.waitForTimeout(400); };
  const cn = await p.evaluate(() => document.querySelectorAll('#clips li').length);
  await speak('Call Karim'); ok(sent.at(-1) === 'code' && await p.evaluate(() => T.cmds.includes('lock no') && T.lock[0] === 1), 'other words do not open it, and are not used as a command');
  ok(await p.evaluate(() => document.querySelectorAll('#clips li').length) === cn + 1 && /while the display was locked/.test(await p.textContent('#clips')), 'they are kept, with the reason');
  await speak('Forty-eight fifteen.'); ok(await p.evaluate(() => T.lock[0] === 0) && !/fifteen/.test(await p.textContent('#clips')), 'the code opens it and leaves no recording');
  await speak('Forty-eight fifteen.'); ok(sent.at(-1) === 'ptt', 'unlocked, speech is a command again');
  await p.click('#locknow'); await p.waitForTimeout(100); down = true; await speak.call(null, '4815').catch(() => {}); await p.waitForFunction(() => T.cmds.includes('lock net')); ok(await p.evaluate(() => T.lock[0] === 1), 'without a signal it stays locked and says so');
  await p.click('#locknow'); await p.waitForTimeout(100); ok(await p.evaluate(() => T.lock[0] === 0), 'the phone can always open it'); down = false;
  await p.click('#lockoff'); await p.waitForTimeout(100); ok(await p.evaluate(() => T.cmds.at(-1) === 'lock off') && await p.textContent('#lockstate') === 'Off', 'and turn it off');
  for (const w of [320, 390, 760]) { await p.setViewportSize({ width: w, height: 800 }); for (const v of ['today', 'notes', 'recordings', 'device']) { await p.click(`nav [data-v=${v}]`); if (await p.evaluate(() => document.querySelector('main').scrollWidth > document.querySelector('main').clientWidth)) ok(false, `sideways scroll in ${v} at ${w}`); } }

  const nt = await p.evaluate(async () => { const { latestNotes, screenText } = await import('./core.js'), at = new Date(2026, 11, 26, 9, 5);
    const n = [{ at: at.toISOString(), text: ' older\n note ' }, { at: new Date(+at + 36e5).toISOString(), text: 'خ'.repeat(600) }];
    const many = latestNotes(Array.from({ length: 40 }, (_, i) => ({ at: new Date(i).toISOString(), text: 'خ'.repeat(600) })));
    return [screenText([], [], '', at, latestNotes(n)).split('\n').filter(l => l[0] === 'S'), new TextEncoder().encode(screenText([], [], '', at, many)).length]; });
  ok(nt[0].length === 2 && nt[0][0] === 'S Sat 26 Dec 10:05\t' + 'خ'.repeat(74) + '…' && nt[0][1] === 'S Sat 26 Dec 09:05\tolder note', 'latest notes: newest first, long ones cut to two lines');
  ok(nt[1] < 13000, `notes leave room for the rest on the display (${nt[1]} bytes)`);
  const q = await ctx.newPage(); await q.goto(url); ok(await q.isVisible('#nobt'), 'without Bluetooth it points to Bluefy');
  const real = errs.filter(e => !/ERR_FAILED/.test(e)); ok(!real.length, 'no page errors ' + real.join(' | '));
  await b.close(); srv.close();
})().catch(async e => { console.error(await global.pg.textContent('#log'), global.errs); console.error(e); process.exit(1); });
