// The phone page with a real hub, on and off the network: HUB_PYTHON=/path/to/python node tests/web/test_hub.cjs [shots-dir]
// HUB_PYTHON needs hub/requirements.txt. Speech-to-text and Claude are stand-ins; nothing is paid for.
const { chromium } = require('playwright'), http = require('http'), fs = require('fs'), path = require('path'), os = require('os');
const { spawn } = require('child_process');
const root = path.join(__dirname, '../..'), shots = process.argv[2], tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'hub'));
const type = { '.html': 'text/html', '.js': 'text/javascript' }, TOKEN = 'test-token';
let heard = 0, said = 'فكرني أكلم Karim بكرة';
const srv = http.createServer((q, r) => {
  if (q.url.startsWith('/v1/')) { heard++; q.resume(); return q.on('end', () => r.end(JSON.stringify({ text: said }))); }
  const p = q.url.split('?')[0], f = path.join(root, 'web', p === '/' ? 'index.html' : path.basename(p));
  if (!fs.existsSync(f)) { r.statusCode = 404; return r.end(); }
  r.setHeader('content-type', type[path.extname(f)] || 'text/plain'); r.end(fs.readFileSync(f));
});
const ok = (c, w) => { console.log((c ? 'ok   ' : 'FAIL ') + w); if (!c) process.exitCode = 1; };
const wait = async (f, w) => { for (let i = 0; i < 150; i++) { if (await f()) return ok(true, w); await new Promise(r => setTimeout(r, 100)); } ok(false, w); };

(async () => {
  await new Promise(r => srv.listen(0, r));
  const me = `http://localhost:${srv.address().port}`, port = srv.address().port + 1, hub = `http://localhost:${port}`;
  const py = spawn(process.env.HUB_PYTHON || 'python3', ['-B', '-c', `
import app, uvicorn
app.ex.ready = lambda: True
app.claude_ready = lambda: ready[0]
ready = [False]
def asked():
    app._asked['at'] = app.time.time()
    return {'at': app._asked['at'], 'already': False}, 200
answers = [lambda: ({'error': 'Claude did not answer'}, 502), asked]
app._ask_claude = lambda: answers.pop(0)()
import threading, os
def watch():
    while not os.path.exists(os.environ['HUB_DB'] + '.ready'): app.time.sleep(.1)
    ready[0] = True
threading.Thread(target=watch, daemon=True).start()
app.ex.shorten = lambda t: "Short: " + t[:20]
app.ex.extract = lambda text, *a, only="", **k: {"add_tasks": [{"title": "Call Karim", "due": ""}] if only != "events" else [], "complete_task_ids": [], "add_events": [{"title": "Visit Karim", "start": "2030-01-01T10:00"}] if only == "events" else [], "reply": "Added: Call Karim"}
app.clips.start(); uvicorn.run(app.build_app(), host="127.0.0.1", port=${port}, log_level="warning")`],
    { cwd: path.join(root, 'hub'), stdio: 'inherit', env: { ...process.env, HUB_TOKEN: TOKEN, HUB_MCP_SECRET: 's'.repeat(30), HUB_DB: tmp + '/hub.db', HUB_WEB_ORIGIN: me, STT_KEY: 'k', STT_URL: me + '/v1' } });
  const api = async (p, method, body) => (await fetch(hub + '/api/' + p, { method, headers: { authorization: 'Bearer ' + TOKEN, 'content-type': 'application/json' }, body: body && JSON.stringify(body) })).json();
  const open = async () => (await api('sync?since=0')).tasks.filter(t => !t.deleted && !t.done).map(t => t.title).sort().join();
  const b = await chromium.launch();
  try {
    for (let i = 0; i < 100; i++) try { await fetch(hub + '/health'); break; } catch { await new Promise(r => setTimeout(r, 200)); }
    const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2 }), p = await ctx.newPage(), errs = [];
    p.on('pageerror', e => errs.push(String(e)));
    await p.goto(me);
    const add = async t => { await p.fill('#title', t); await p.click('#addtask'); }, has = t => p.locator('#tasks', { hasText: t }).count();
    const shot = n => shots && p.screenshot({ path: `${shots}/${n}.png` });
    await add('Before the hub');
    await p.click('nav [data-v=device]'); await p.fill('#huburl', hub); await p.fill('#hubtoken', TOKEN); await p.click('#hubform .main');
    await p.click('nav [data-v=today]');
    await wait(async () => await open() === 'Before the hub', 'tasks made before the hub move to it');
    await api('tasks', 'POST', { title: 'From Claude' });

    // no signal
    await p.evaluate(() => dispatchEvent(new Event('online'))); await wait(() => has('From Claude'), 'a task added in Claude shows up');
    await ctx.setOffline(true);
    await add('On the train'); ok(await has('On the train') === 1, 'a task added without a signal shows at once');
    await p.click('[aria-label="Mark done: From Claude"]'); ok(await has('From Claude') === 0, 'marking done works without a signal');
    await p.fill('#pin', 'Gate 12'); await p.click('#pinform button');
    await wait(async () => /3 changes are saved/.test(await p.textContent('#offline')), 'the page says how many changes are waiting'); await shot('offline');
    ok(await open() === 'Before the hub,From Claude', 'the hub knows nothing yet');

    // closed and opened again: the page itself needs a signal, the hub still can't be reached
    await ctx.setOffline(false); await ctx.route(hub + '/**', r => r.abort());
    await p.reload(); ok(await has('On the train') === 1 && await has('Before the hub') === 1 && await p.inputValue('#pin') === 'Gate 12', 'lists and waiting changes survive closing the page');

    // a recording made without a signal; the second part fails once
    await p.evaluate(async () => {
      const m = await import('./core.js'), d = await new Promise(ok => { const r = indexedDB.open('ha', 1); r.onsuccess = () => ok(r.result); });
      const t = d.transaction(['clips', 'chunks'], 'readwrite'), now = Date.now();
      t.objectStore('clips').put({ id: now, hid: 'ltest1', auto: true, kind: 'ptt', start: now, end: now + 6e4, packets: 250 * 30 });
      t.objectStore('clips').put({ id: now - 1e6, kind: 'meeting', start: now - 1e6, end: now - 9e5, packets: 250 });
      for (let n = 0; n < 30; n++) { const b = new Uint8Array(250 * m.PKT); for (let i = 0; i < 250; i++) { const s = n * 250 + i; b[i * m.PKT] = s & 255; b[i * m.PKT + 1] = s >> 8; } t.objectStore('chunks').put({ id: now, n, b }); }
      t.objectStore('chunks').put({ id: now - 1e6, n: 0, b: new Uint8Array(250 * m.PKT) });
      await new Promise(ok => t.oncomplete = ok);
    });
    await p.reload(); await p.click('nav [data-v=recordings]');
    await wait(async () => /Waiting for a signal/.test(await p.textContent('#clips')), 'the recording waits for a signal'); await shot('waiting');
    await ctx.unroute(hub + '/**');
    let puts = [], failed = false;
    await ctx.route(hub + '/api/clips/**', r => { if (r.request().method() !== 'PUT') return r.continue(); const n = r.request().url().split('/').pop(); if (n === '1' && !failed) { failed = true; return r.abort(); } puts.push(n); r.continue(); });
    await p.evaluate(() => dispatchEvent(new Event('online')));
    await wait(() => failed, 'signal lost in the middle of the upload');
    await new Promise(r => setTimeout(r, 300)); await p.evaluate(() => dispatchEvent(new Event('online')));
    await wait(async () => /Added: Call Karim/.test(await p.textContent('#clips')), 'the recording becomes text and a task'); await shot('done');
    ok(puts.join() === '0,1,2', 'only the missing parts were sent again (' + puts + ')');
    ok(heard === 1, 'speech-to-text was used once; the older recording was left alone');
    await p.click('nav [data-v=today]');
    await wait(async () => await open() === 'Before the hub,Call Karim,On the train' && await has('Call Karim') === 1, 'everything arrived on the hub, once');
    ok((await api('screen')).pin?.text === 'Gate 12', 'the pinned note arrived');
    ok(await p.isHidden('#offline'), 'the notice is gone');

    // an item deleted elsewhere while the phone was away
    const gone = (await api('sync?since=0')).tasks.find(t => t.title === 'On the train').id;
    await ctx.setOffline(true); await p.click('[aria-label="Mark done: On the train"]'); await api('tasks/' + gone, 'DELETE'); await ctx.setOffline(false);
    await p.evaluate(() => dispatchEvent(new Event('online')));
    await wait(async () => await p.evaluate(() => localStorage.getItem('ha.queue')) === '[]' && await p.isHidden('#offline'), 'a change to a deleted task does not block the rest');
    ok(await open() === 'Before the hub,Call Karim', 'deleted stays deleted');
    // notes: typed without a signal, and spoken. Separate from the recordings and from Claude.
    await ctx.setOffline(true); await p.click('nav [data-v=notes]'); await p.fill('#note', 'Typed on the train'); await p.click('#savenote');
    ok(await p.locator('#notelist li').count() === 1, 'a note typed without a signal shows at once'); await ctx.setOffline(false);
    said = 'Note, spare keys in the blue box';
    await p.evaluate(async () => {
      const d = await new Promise(ok => { const r = indexedDB.open('ha', 1); r.onsuccess = () => ok(r.result); }), t = d.transaction(['clips', 'chunks'], 'readwrite'), now = Date.now();
      t.objectStore('clips').put({ id: now, hid: 'lnote1', auto: true, kind: 'ptt', start: now, end: now + 5e3, packets: 250 }); t.objectStore('chunks').put({ id: now, n: 0, b: new Uint8Array(250 * 166) });
      await new Promise(ok => t.oncomplete = ok); });
    const tasksBefore = await open();
    await p.reload(); await p.click('nav [data-v=notes]');
    await wait(async () => await p.locator('#notelist li', { hasText: 'spare keys in the blue box' }).count() === 1, 'a spoken note arrives on the Notes page'); await shot('notes');
    ok(await open() === tasksBefore, 'and makes no task');
    ok(await p.locator('#notelist li', { hasText: 'Typed on the train' }).count() === 1 && (await api('sync?since=0')).notes.length === 2, 'both notes are on the hub');
    await p.click('nav [data-v=recordings]'); ok(await p.locator('#clips li', { hasText: 'spare keys' }).count() === 0, 'it is not on the Recordings page');
    await p.click('nav [data-v=notes]'); await p.click('#notelist li:has-text("spare keys") button:text("Play")'); await p.waitForSelector('#notelist audio'); ok(true, 'its audio plays from there');
    await p.click('#notelist li:has-text("spare keys") button:text("Delete")'); await wait(async () => (await api('sync?since=0')).notes.filter(n => !n.deleted).length === 1, 'deleting it reaches the hub');
    await wait(() => p.evaluate(async () => { const d = await new Promise(ok => { const r = indexedDB.open('ha', 1); r.onsuccess = () => ok(r.result); }); return new Promise(ok => { const r = d.transaction('clips').objectStore('clips').getAll(); r.onsuccess = () => ok(!r.result.some(c => c.hid === 'lnote1')); }); }), 'with its recording');

    // a hub from before notes: they wait on the phone, everything else goes through, then the hub is updated
    let old = true;
    await ctx.route(hub + '/api/sync**', async r => { if (!old) return r.continue(); const a = await r.fetch(), j = await a.json(); delete j.notes; r.fulfill({ response: a, json: j }); });
    await ctx.route(hub + '/api/notes**', r => old ? r.fulfill({ status: 404, headers: { 'access-control-allow-origin': '*' }, json: {} }) : r.continue());
    await p.fill('#note', 'Early note'); await p.click('#savenote'); await p.waitForSelector('#noteold:not([hidden])'); ok(await p.locator('#notelist li', { hasText: 'Early note' }).count() === 1, 'an old hub: the note stays on the phone, with a notice');
    await p.click('nav [data-v=today]'); await add('After the note'); await wait(async () => /After the note/.test(await open()), 'a waiting note does not hold up a task');
    said = 'The gate code changed'; const h0 = heard;
    await p.evaluate(async () => {
      const d = await new Promise(ok => { const r = indexedDB.open('ha', 1); r.onsuccess = () => ok(r.result); }), t = d.transaction(['clips', 'chunks'], 'readwrite'), now = Date.now();
      t.objectStore('clips').put({ id: now, hid: 'lnote2', auto: true, kind: 'note', start: now, end: now + 5e3, packets: 250 }); t.objectStore('chunks').put({ id: now, n: 0, b: new Uint8Array(250 * 166) });
      await new Promise(ok => t.oncomplete = ok); });
    await p.reload(); await p.click('nav [data-v=notes]'); await wait(async () => /Waiting for the hub's update/.test(await p.textContent('#notelist')), 'a recorded note waits for the hub update'); ok(heard === h0, 'and is not made into a task');
    old = false; await p.evaluate(() => dispatchEvent(new Event('online')));
    await wait(async () => (await api('sync?since=0')).notes.some(n => n.text === 'Early note'), 'it goes to the hub once that is updated');
    await p.click('nav [data-v=notes]'); await wait(async () => await p.locator('#notelist li').count() === 3 && await p.locator('#notelist p', { hasText: 'The gate code changed' }).count() === 1 && await p.isHidden('#noteold'), 'all notes are there, once');
    await api('tasks', 'POST', { title: 'Meant as a note', notes: 'with a detail' }); await p.evaluate(() => dispatchEvent(new Event('online'))); await p.click('nav [data-v=today]'); await wait(() => has('Meant as a note'), 'a task to turn into a note');
    ok(await p.isHidden('#tonote'), 'no Move to notes before a task is chosen'); await p.click('#tasks button:has-text("Meant as a note")'); await shot('tonote'); await p.click('#tonote');
    await wait(async () => { const s = await api('sync?since=0'); return s.notes.some(n => !n.deleted && n.text === 'Meant as a note\nwith a detail') && !s.tasks.some(t => !t.deleted && t.title === 'Meant as a note'); }, 'it becomes a note and leaves the tasks');
    // Sync with Claude
    const again = () => p.evaluate(() => dispatchEvent(new Event('online')));
    await p.click('nav [data-v=today]'); ok(await p.isDisabled('#csync') && /keys.sh sync/.test(await p.textContent('#csyncnote')), 'Sync with Claude says how to set it up');
    fs.writeFileSync(tmp + '/hub.db.ready', ''); await wait(async () => { await again(); return p.isEnabled('#csync'); }, 'and works once that is done');
    await p.click('#csync'); await wait(async () => /Claude did not answer/.test(await p.textContent('#csyncnote')) && await p.isEnabled('#csync'), 'a failure is shown and can be tried again');
    await p.click('#csync'); await wait(async () => /Claude was asked at \d\d:\d\d/.test(await p.textContent('#csyncnote')) && await p.isDisabled('#csync'), 'the page says when Claude was asked'); await shot('csync');
    // a recording put somewhere else, there and back
    const live = async k => (await api('sync?since=0'))[k].filter(x => !x.deleted), rec = p.locator('#clips li', { hasText: 'Added: Call Karim' }).last();
    await p.click('nav [data-v=recordings]'); ok(await rec.locator('.places [aria-pressed=true]').textContent() === 'Tasks', 'a recording shows where it went'); await shot('places');
    await rec.locator('.places button:text("Calendar")').click();
    await wait(async () => (await live('events')).some(e => e.title === 'Visit Karim') && !(await live('tasks')).some(t => t.title === 'Call Karim'), 'moved from the tasks to the calendar');
    const rec2 = p.locator('#clips li', { hasText: 'Moved to the calendar' }); await wait(async () => await rec2.count() === 1 && await rec2.locator('.places button:text("Notes")').isEnabled(), 'the page says so');
    await rec2.locator('.places button:text("Notes")').click(); await wait(async () => await rec2.count() === 0 && !(await live('events')).some(e => e.title === 'Visit Karim'), 'and then to the notes');
    await p.click('nav [data-v=notes]'); const n0 = p.locator('#notelist li', { has: p.locator('.places') }).filter({ hasText: 'Karim' }); await wait(async () => await n0.count() === 1, 'the note can be moved on');
    await n0.locator('.places button:text("Tasks")').click(); await wait(async () => (await live('tasks')).some(t => t.title === 'Call Karim'), 'and back to the tasks');
    const story = 'The long story of the shed lights '.repeat(8).trim();
    await p.click('nav [data-v=notes]'); await p.fill('#note', story); await p.click('#savenote'); ok(/…$/.test(await p.locator('#notelist li', { hasText: 'long story' }).locator('p').textContent()), 'a long note is cut to two lines at once');
    await wait(async () => { await p.evaluate(() => dispatchEvent(new Event('online'))); return await p.locator('#notelist p', { hasText: 'Short: ' }).count() === 1; }, 'then gets its short version'); await shot('short');
    await p.click('#notelist button:text("Show all")'); ok(await p.locator('#notelist p', { hasText: story }).count() === 1, 'the full text is still there');
    ok(!errs.length, 'no page errors ' + errs.join(' | '));
  } finally { await b.close(); srv.close(); py.kill(); }
})().catch(e => { console.error(e); process.exit(1); });
