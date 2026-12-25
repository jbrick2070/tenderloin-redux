// The piano story in the real web build, played with real keys and a real touchscreen: npm run godot:serve, then
//   node tests/piano-browser.mjs            (PIANO_SIZES=1100x760,390x667 picks sizes; a full climb is about three minutes)
// It starts from a save made just after the party, finds the piano, takes it up the hill and checks nothing was saved.
import assert from 'node:assert/strict';
import { mkdir, writeFile } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';
const { chromium } = await import(process.env.PLAYWRIGHT_MODULE ? pathToFileURL(process.env.PLAYWRIGHT_MODULE).href : 'playwright');
const base = process.env.PIANO_BASE || 'http://127.0.0.1:' + (process.env.GODOT_PORT || 4174) + '/'; // PIANO_BASE plays a published copy.
const KEY = 'tenderloin-redux.godot.save.v1';
const PACKING = JSON.stringify({ schema: 'tenderloin-redux.godot.save', version: 1, save_seq: 4, active_motif: 'sun', blackhawk_discovered: false, block_opened: true, celeste_talk_count: 0,
  civic: { draft: { format: 'circle', notes: 'themes', topic: 'repairs' }, phase: 'idle', result: null }, discovered_surprises: [], district_boundary_visible: true,
  epilogue: { packing: true, photo: { layout: 'table', mural: { rise: { col: 4, row: 2 }, sun: { col: 0, row: 0 }, wave: { col: 2, row: 1 } }, palette: 'garden', participants: ['bea', 'celeste', 'dez', 'thanh'], status: 'taken' }, returned: [] },
  film: { captured: [], draft: { framing: 'close', order: ['seat', 'paint', 'welcome'], plan: 'quiet' }, phase: 'idle', result: null }, gathering_layout: 'table', history_read: false,
  hosting: { draft: { palette: 'warm', pattern: 85, quiet: 'arc', story: 'memory', tiles: [0, 1, 2, 2, 1, 0] }, order: [], results: [] }, mural_palette: 'garden',
  mural_placements: { rise: { col: 4, row: 2 }, sun: { col: 0, row: 0 }, wave: { col: 2, row: 1 } }, optional: {}, programme: { order: [], published: [] }, rook_soundcheck_done: true, visited_neighbors: ['bea', 'celeste', 'dez', 'rook', 'thanh'] });
const sizes = (process.env.PIANO_SIZES || '1100x760,390x667').split(',').map(s => s.split('x').map(Number));
await mkdir('artifacts', { recursive: true });
const browser = await chromium.launch({ channel: process.env.BROWSER_CHANNEL || 'chrome', headless: true, args: ['--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
const receipts = [];
try {
  for (const [width, height] of sizes) {
    const touch = width < 600, errors = [];
    const context = await browser.newContext({ viewport: { width, height }, hasTouch: touch, isMobile: touch });
    await context.addInitScript(([key, save]) => { if (!localStorage.getItem(key)) localStorage.setItem(key, save); window.__tenderloinPressSettleMs = 0; }, [KEY, PACKING]);
    const page = await context.newPage();
    page.on('pageerror', e => errors.push(String(e)));
    page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
    const snap = () => page.evaluate(() => window.__tenderloinGodotA11ySnapshot);
    const hill = async () => (await snap()).piano_hill;
    const until = (test, arg, timeout = 30000) => page.waitForFunction(test, arg, { timeout });
    const shot = name => page.screenshot({ path: `artifacts/piano-${width}-${name}.png` });
    const point = async b => { const s = await snap(), c = await page.locator('#canvas').boundingBox(); return { x: c.x + (b.x + b.width / 2) * c.width / s.viewport_width, y: c.y + (b.y + b.height / 2) * c.height / s.viewport_height }; };
    const press = async b => { const p = await point(b); if (touch) await page.touchscreen.tap(p.x, p.y); else await page.mouse.click(p.x, p.y); };
    await page.goto(base);
    await page.locator('#status').waitFor({ state: 'hidden', timeout: 90000 });
    await until(() => window.__tenderloinGodotA11ySnapshot?.startup_pending && !window.__tenderloinGodotA11ySnapshot.layout_refit_pending);
    if (touch) await press((await snap()).start_control); // A phone that sends a key counts as one with a keyboard.
    else await page.keyboard.press('Escape');
    await until(() => !window.__tenderloinGodotA11ySnapshot.startup_pending && window.__tenderloinGodotA11ySnapshot.piano_hill.available);
    await until(() => window.__tenderloinGodotA11ySnapshot.piano_hill.stands);
    await page.waitForTimeout(800);
    await shot('street');
    const saved = await page.evaluate(k => localStorage.getItem(k), KEY);
    let h = await hill();
    const by = h.entry.visible ? 'button' : 'menu';
    if (h.entry.visible) await press(h.entry);
    else {
      await press((await snap()).menu.button);
      await until(() => window.__tenderloinGodotA11ySnapshot.menu.open && window.__tenderloinGodotA11ySnapshot.piano_hill.row.visible);
      await page.waitForTimeout(300);
      await press((await hill()).row);
    }
    await until(() => window.__tenderloinGodotA11ySnapshot.piano_hill.visible && window.__tenderloinGodotA11ySnapshot.piano_hill.pads);
    h = await hill();
    assert.match(h.line, touch ? /Hold Push/ : /Hold W/, 'the first line fits the device');
    await page.waitForTimeout(600);
    await shot('start');
    // Hands: real keys, or real fingers through the devtools protocol, which can hold several at once.
    const down = new Set(), cdp = touch ? await context.newCDPSession(page) : null, spots = {};
    if (touch) for (const id of Object.keys(h.pads)) spots[id] = await point(h.pads[id]);
    const keys = { push: 'KeyW', hold: 'KeyS', left: 'KeyA', right: 'KeyD' }, ids = Object.keys(keys);
    const set = async want => {
      const changed = ids.filter(id => want.has(id) !== down.has(id));
      if (!changed.length) return;
      if (touch) {
        // A touchEnd names the fingers that lift; the others stay down.
        const list = held => held.map(id => ({ ...spots[id], id: ids.indexOf(id) })), lifted = [...down].filter(id => !want.has(id));
        if (lifted.length) await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: list(lifted) });
        if ([...want].some(id => !down.has(id))) await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: list([...want]) });
      } else for (const id of changed) await (want.has(id) ? page.keyboard.down(keys[id]) : page.keyboard.up(keys[id]));
      down.clear();
      for (const id of want) down.add(id);
    };
    await page.evaluate(() => { window.__frames = []; let last = performance.now(); const tick = now => { window.__frames.push(now - last); last = now; requestAnimationFrame(tick); }; requestAnimationFrame(tick); });
    const began = Date.now(), seen = new Set();
    let resting = false, lost = 0, best = 0;
    for (;;) {
      h = await hill();
      if (h.home || Date.now() - began > 420000) break;
      best = Math.max(best, h.at);
      if (h.line) seen.add(h.line);
      if (!h.hands_on) lost++;
      if (h.breath < 0.35) resting = true;
      if (h.breath > 0.9) resting = false;
      const left = h.at > 14 && h.at < 23.5 ? 0.4 : -1.65, right = h.at > 43.5 && h.at < 49.5 ? -0.35 : 1.65;
      const goal = h.at > 26 && h.at < 39 ? 1.05 : Math.min(Math.max(0, left + 0.2), right - 0.2);
      const turn = Math.max(-0.22, Math.min(0.22, (goal - h.across) * 0.5)) - h.turn;
      const want = new Set([resting ? 'hold' : 'push']);
      if (!resting && turn > 0.05) want.add('right');
      if (!resting && turn < -0.05) want.add('left');
      await set(want);
      await page.waitForTimeout(90);
      if (process.env.PIANO_TRACE) console.log(Math.round((Date.now() - began) / 100) / 10, h.at.toFixed(1), h.across.toFixed(2), h.breath.toFixed(2), 'want', [...want].sort().join('+'), 'game', [...new Set(h.doing)].sort().join('+'));
      for (const mark of [12, 20, 37, 52]) if (h.at >= mark && !seen.has(mark)) { seen.add(mark); await shot('at' + mark); }
    }
    await set(new Set());
    const seconds = (Date.now() - began) / 1000;
    assert.ok(h.home, `the piano gets home with real ${touch ? 'fingers' : 'keys'} (reached ${best.toFixed(1)} m in ${seconds.toFixed(0)} s)`);
    const frames = await page.evaluate(() => window.__frames.slice(5).sort((a, b) => a - b));
    await until(() => window.__tenderloinGodotA11ySnapshot.piano_hill.down?.visible, null, 60000);
    await page.waitForTimeout(400);
    await shot('home');
    await press((await hill()).down);
    await until(() => !window.__tenderloinGodotA11ySnapshot.piano_hill.visible);
    h = await hill();
    assert.ok(h.delivered && !h.stands && !h.available, 'the piano has left the party');
    await page.waitForTimeout(600);
    await shot('after');
    assert.equal(await page.evaluate(k => localStorage.getItem(k), KEY), saved, 'the whole story saves nothing');
    assert.deepEqual(errors, [], 'no page or console errors');
    receipts.push({ width, height, touch, by, seconds: Math.round(seconds), lost, frames: frames.length, median_ms: frames[frames.length >> 1], p95_ms: frames[Math.floor(frames.length * 0.95)], lines: [...seen].filter(x => typeof x === 'string') });
    console.log('PIANO_BROWSER', JSON.stringify(receipts.at(-1)));
    await context.close();
  }
} finally { await browser.close(); }
await writeFile('artifacts/piano-browser.json', JSON.stringify(receipts, null, 2));
console.log('PIANO_BROWSER_PASS');
