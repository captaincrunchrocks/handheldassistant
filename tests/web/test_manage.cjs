// The Manage page with a real hub: HUB_PYTHON=/path/to/python node tests/web/test_manage.cjs [shots-dir]
const { chromium } = require('playwright'), http = require('http'), fs = require('fs'), path = require('path'), os = require('os');
const { spawn } = require('child_process');
const root = path.join(__dirname, '../..'), shots = process.argv[2], tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'man')), TOKEN = 'test-token';
const srv = http.createServer((q, r) => {
  const p = q.url.split('?')[0], f = path.join(root, 'web', p === '/' ? 'index.html' : path.basename(p));
  if (!fs.existsSync(f)) { r.statusCode = 404; return r.end(); }
  r.setHeader('content-type', { '.html': 'text/html', '.js': 'text/javascript' }[path.extname(f)]); r.end(fs.readFileSync(f));
});
const ok = (c, w) => { console.log((c ? 'ok   ' : 'FAIL ') + w); if (!c) process.exitCode = 1; };
const wait = async (f, w) => { for (let i = 0; i < 60; i++) { if (await f()) return ok(true, w); await new Promise(r => setTimeout(r, 100)); } ok(false, w); };

(async () => {
  await new Promise(r => srv.listen(0, r));
  const me = `http://localhost:${srv.address().port}`, port = srv.address().port + 1, hub = `http://localhost:${port}`;
  const py = spawn(process.env.HUB_PYTHON || 'python3', ['-B', '-c', `import app, uvicorn
uvicorn.run(app.build_app(), host="127.0.0.1", port=${port}, log_level="warning")`],
    { cwd: path.join(root, 'hub'), stdio: 'inherit', env: { ...process.env, HUB_TOKEN: TOKEN, HUB_MCP_SECRET: 's'.repeat(30), HUB_DB: tmp + '/hub.db', HUB_WEB_ORIGIN: me } });
  const api = async (p, method, body) => (await fetch(hub + '/api/' + p, { method, headers: { authorization: 'Bearer ' + TOKEN, 'content-type': 'application/json' }, body: body && JSON.stringify(body) })).json();
  const live = async k => (await api('sync?since=0'))[k].filter(x => !x.deleted), one = async (k, t) => (await live(k)).find(x => (x.title || x.text) === t);
  const b = await chromium.launch();
  try {
    for (let i = 0; i < 100; i++) try { await fetch(hub + '/health'); break; } catch { await new Promise(r => setTimeout(r, 200)); }
    const mark = 'copy:abc123 due=2030-01-02';
    await api('tasks', 'POST', { title: 'Water the garden', due: '2030-01-02', priority: 2, notes: 'Next: back beds first\n' + mark, source: 'claude' });
    await api('tasks', 'POST', { title: 'Return the library books', due: '2020-01-05' });
    await api('tasks', 'POST', { title: 'اشتري لمبات للجنينة', source: 'voice' });
    await api('tasks', 'POST', { title: '<b>Fix</b> the gate' });
    for (let i = 0; i < 13; i++) await api('notes', 'POST', { text: 'Seed list ' + i, at: `2026-12-0${1 + i % 9}T1${i % 10}:00:00Z` });
    const ctx = await b.newContext({ viewport: { width: 1200, height: 900 }, deviceScaleFactor: 1 }), p = await ctx.newPage(), errs = [];
    p.on('pageerror', e => errs.push(String(e)));
    const shot = n => shots && p.screenshot({ path: `${shots}/${n}.png`, fullPage: true }), row = (l, t) => p.locator(`#${l} li`, { hasText: t }), eink = () => p.evaluate(() => document.getElementById('eink').toDataURL().length);
    await p.goto(me + '/manage.html');
    await p.fill('#url', hub); await p.fill('#token', 'wrong'); await p.click('#login .main');
    await wait(() => p.isVisible('#loginbad'), 'a wrong token is refused, and says so'); ok(await p.inputValue('#url') === hub, 'the address stays filled in');
    await p.fill('#token', TOKEN); await p.click('#login .main');
    await wait(async () => await p.locator('#on li').count() === 4 && /Tasks|On the display \(4\)/.test(await p.textContent('#h-on')), 'all tasks start on the display');
    ok(await row('on', '<b>Fix</b> the gate').count() === 1, 'text is never markup'); await shot('manage'); const e0 = await eink();

    await row('on', 'Return the library').locator('button:text("Take off")').click();
    await wait(async () => await row('off', 'Return the library').count() === 1 && (await one('tasks', 'Return the library books')).hidden === true, 'one task is taken off');
    ok(await eink() !== e0, 'the preview follows'); ok(!(await api('screen')).tasks.some(t => /library/.test(t.title)), 'and the hub leaves it out of the screen');
    await p.click('#toast button'); await wait(async () => await row('on', 'Return the library').count() === 1, 'Undo puts it back');

    await p.check('[data-all="0"]'); ok(/4 tasks selected/.test(await p.textContent('#count')), 'select all'); await p.click('[data-do=hide]');
    await wait(async () => await p.locator('#off li').count() === 4 && await p.isHidden('#picked'), 'four taken off at once');
    await row('off', 'Water').locator('input').check(); await row('off', 'الجنينة').or(row('off', 'للجنينة')).locator('input').check(); await shot('picked'); await p.click('[data-do=show]');
    await wait(async () => await p.locator('#on li').count() === 2 && await p.locator('#off li').count() === 2, 'two put back');

    await row('on', 'Water').locator('.t').click(); ok(await p.inputValue('#details') === 'Next: back beds first', 'the line Claude needs is not shown in the editor'); await shot('edit');
    await p.fill('#title', 'Water the back garden'); await p.fill('#details', 'Use the hose'); await p.click('#form .main');
    await wait(async () => (await one('tasks', 'Water the back garden'))?.notes === 'Use the hose\n' + mark, 'an edit is saved and keeps that line'); ok((await one('tasks', 'Water the back garden')).priority === 2, 'the rest is unchanged');

    await p.click('#new'); await p.fill('#title', 'Buy string'); await p.fill('#clock', '10:00'); await p.click('#form .main'); ok(await p.isVisible('#box') && await p.isVisible('#toast') && /Choose a date/.test(await p.textContent('#toast')), 'a time needs a date');
    await p.fill('#day', '2030-02-03'); await p.uncheck('#onscreen'); await p.click('#form .main');
    await wait(async () => await row('off', 'Buy string').count() === 1 && (await one('tasks', 'Buy string')).due === '2030-02-03T10:00', 'a new task can start off the display');
    await row('off', 'Buy string').locator('input').check(); await p.click('[data-do=done]'); await wait(async () => (await one('tasks', 'Buy string')).done && await p.locator('#donebox').isVisible(), 'marked done');
    await p.click('#h-done'); await p.click('#done button:text("Reopen")'); await wait(async () => await row('off', 'Buy string').count() === 1, 'and reopened');
    await row('on', 'Water').locator('input').check(); await p.click('[data-do=delete]'); await wait(async () => /Claude may add/.test(await p.textContent('#toast')) && !await one('tasks', 'Water the back garden'), 'deleting one of Claude\'s says it can come back');
    await p.click('#toast button'); await wait(async () => (await one('tasks', 'Water the back garden'))?.notes.endsWith(mark), 'Undo brings it back');
    await p.fill('#find', 'STRING'); ok(await p.locator('#on .empty').count() === 1 && await p.locator('#off li').count() === 1, 'search'); await p.fill('#find', '');

    await p.click('[data-k=notes]'); ok(/12 of 13/.test(await p.textContent('#h-on')) && await p.locator('#on li', { hasText: 'waits for space' }).count() === 1, 'the thirteenth note waits for space'); await shot('notes');
    const top = (await p.locator('#on li .t span').first().textContent());
    await p.locator('#on li').first().locator('button:text("Take off")').click(); await wait(async () => await row('off', top).count() === 1 && /\(12\)/.test(await p.textContent('#h-on')), 'a note taken off makes room');
    await p.click('#new'); await p.fill('#note', 'Shed key is under the pot\nSecond line'); await p.click('#form .main'); await wait(async () => !!await one('notes', 'Shed key is under the pot\nSecond line'), 'a note written from here is on the hub');
    await row('on', 'Shed key').locator('.t').click(); await p.fill('#note', 'Shed key moved'); await p.click('#form .main'); await wait(async () => !!await one('notes', 'Shed key moved'), 'edited');
    await row('on', 'Shed key').locator('.t').click(); await p.click('#del'); await wait(async () => !await one('notes', 'Shed key moved'), 'deleted');

    await p.fill('#find', ''); await p.click('#new'); await p.fill('#note', 'Typed with no hub'); await ctx.route(hub + '/**', r => r.abort()); await p.click('#form .main');
    await wait(async () => /Not saved/.test(await p.textContent('#toast')), 'without the hub it says so'); ok(await p.inputValue('#note') === 'Typed with no hub', 'and keeps the text'); await ctx.unroute(hub + '/**');
    await p.click('#form .main'); await wait(async () => (await live('notes')).filter(n => n.text === 'Typed with no hub').length === 1, 'saved on the second try, once');

    // the phone page in the same browser uses the same choice
    const ph = await ctx.newPage(); ph.on('pageerror', e => errs.push(String(e))); await ph.setViewportSize({ width: 390, height: 844 }); await ph.goto(me);
    await wait(async () => await ph.locator('#tasks li', { hasText: 'not on the display' }).count() === 3, 'the phone page marks what is off the display');
    await ph.click('#tasks button:has-text("Buy string")'); if (shots) await ph.screenshot({ path: shots + '/phone.png' }); ok(await ph.textContent('#hidetask') === 'Put on the display', 'and can put it back'); await ph.click('#hidetask');
    await wait(async () => (await one('tasks', 'Buy string')).hidden === false && /Back on/.test(await ph.textContent('#toast')), 'which reaches the hub');

    // a hub from before this
    await ctx.route(hub + '/api/sync**', async r => { const a = await r.fetch(), j = await a.json(); delete j.hides; r.fulfill({ response: a, json: j }); });
    await p.reload(); await wait(async () => /needs its update/.test(await p.textContent('#state')) && await p.locator('#on li button:text("Take off")').first().isDisabled(), 'an old hub: it says so and changes nothing'); await ctx.unroute(hub + '/api/sync**');
    await p.setViewportSize({ width: 390, height: 844 }); await p.reload(); await wait(async () => await p.locator('#on li').count() > 1, 'on a phone'); ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'nothing sticks out'); await row('on', 'Water').locator('input').check(); if (shots) await p.screenshot({ path: shots + '/small.png' });
    await p.click('#out'); ok(await p.isVisible('#login') && await p.evaluate(() => !localStorage.getItem('ha.hub')), 'signing out forgets the token');
    ok(!errs.length, 'no page errors ' + errs.join(' | '));
  } finally { await b.close(); srv.close(); py.kill(); }
})().catch(e => { console.error(e); process.exit(1); });
