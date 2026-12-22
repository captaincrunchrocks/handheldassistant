const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const scenes = process.argv.slice(2);
  for (const s of scenes) {
    const p = await b.newPage({ viewport: { width: 1400, height: 960 }, deviceScaleFactor: 2 });
    p.on('console', m => { if (m.type() === 'error') console.log(s, m.text()); });
    p.on('pageerror', e => console.log(s, 'ERR', e.message));
    await p.goto(`http://127.0.0.1:8765/index.html#${s}`);
    await p.waitForFunction(() => document.title === 'ready', null, { timeout: 240000 });
    await p.screenshot({ path: `out_${s}.png` });
    console.log('ok', s);
    await p.close();
  }
  await b.close();
})();
