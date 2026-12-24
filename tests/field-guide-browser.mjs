import assert from 'node:assert/strict';
import { createHash, randomUUID } from 'node:crypto';
import { spawn } from 'node:child_process';
import { createServer } from 'node:net';
import { mkdir, readFile, unlink, writeFile } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';
import { loadFieldGuideData } from '../scripts/field-guide-data.mjs';
import { deriveOverrides } from '../scripts/apply-field-survey.mjs';

// Fresh contexts contain synthetic field records only. This test owns its server.
const playwright = process.env.PLAYWRIGHT_MODULE;
const { chromium, devices } = await import(playwright ? pathToFileURL(playwright).href : 'playwright');
const out = process.env.FIELD_GUIDE_EVIDENCE || 'artifacts/field-guide-browser';
await mkdir(out, { recursive: true });
const sourcePaths = [
  'scripts/serve-godot.mjs', 'scripts/field-guide-data.mjs', 'scripts/apply-field-survey.mjs', 'scripts/build-lidar-2023.mjs', 'scripts/build-godot-data.mjs',
  'tools/field-guide/index.html', 'godot/data/buildings.json', 'godot/data/lidar_2023.json', 'tests/field-guide-browser.mjs',
];
const digest = b => createHash('sha256').update(b).digest('hex');
const sourceHashes = async () => Object.fromEntries(await Promise.all(sourcePaths.map(async p => [p, digest(await readFile(p))])));
const sourceBefore = await sourceHashes();
const html = await readFile('tools/field-guide/index.html');
const city = JSON.parse(await readFile('godot/data/buildings.json'));
const lidar = JSON.parse(await readFile('godot/data/lidar_2023.json'));
const retired = new Set(lidar.superseded.map(b => b.id));
const currentIds = [...city.buildings, ...city.wider_buildings].map(b => b.id)
  .filter(id => !retired.has(id)).concat(lidar.additions.map(b => b.id)).sort();
assert.equal(new Set(currentIds).size, 191);
const geometry = Buffer.from(JSON.stringify(await loadFieldGuideData()));
const malformed = JSON.parse(geometry);
const footprintCount = currentIds.length;
assert.deepEqual(malformed.origin, { lat: 37.7832203, lon: -122.410784 }, 'Field Guide fallback origin matches this dataset');
malformed.buildings[0].height_m = null;
const freePort = await new Promise((resolve, reject) => {
  const socket = createServer();
  socket.once('error', reject);
  socket.listen(0, '127.0.0.1', () => {
    const port = socket.address().port;
    socket.close(() => resolve(port));
  });
});
const base = `http://127.0.0.1:${freePort}`;
const server = spawn(process.execPath, ['scripts/serve-godot.mjs'], {
  env: { ...process.env, GODOT_PORT: String(freePort) }, stdio: ['ignore', 'pipe', 'pipe'],
  windowsHide: true,
});
let serverLog = '';
server.stdout.on('data', x => { serverLog += x; });
server.stderr.on('data', x => { serverLog += x; });
const evidence = { cases: [], errors: [], external: [], sourceBefore };
function observe(page, pageErrors, requests = []) {
  page.on('request', request => {
    requests.push(request.url());
    if (!request.url().startsWith(base + '/') && !request.url().startsWith('data:') && !request.url().startsWith('blob:')) evidence.external.push(request.url());
  });
  page.on('pageerror', error => pageErrors.push(error.message));
}
const synthetic = JSON.stringify({
  activeStopIdx: 0,
  stops: { 'stop-01-comptons': {
    shots: {}, tags: ['Red Brick'], notes: 'Synthetic note retained',
    photos: [{ filename: 'synthetic.png', dataUrl: 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=' }],
  } },
  buildings: { 'synthetic-building': { tags: ['Cream Stucco'], facade: '#112233', trim: '#445566', photos: [] } },
  selectedBuildingId: null,
});
const key = 'tenderloin-redux.field-guide.v1';
let browser;
let baselineExport;
async function exportPack(page) {
  const [download] = await Promise.all([page.waitForEvent('download'), page.locator('#exportJsonBtn').click()]);
  const chunks = [];
  for await (const chunk of await download.createReadStream()) chunks.push(chunk);
  return JSON.parse(Buffer.concat(chunks).toString('utf8'));
}
try {
  for (let i = 0; i < 100 && !serverLog.includes('Godot study:'); i++) {
    if (server.exitCode !== null) throw new Error(`Owned preview exited: ${serverLog}`);
    await new Promise(resolve => setTimeout(resolve, 100));
  }
  assert.match(serverLog, /Godot study:/, 'owned preview started');
  for (const path of ['/field-guide', '/browser']) {
    for (const method of ['GET', 'HEAD']) {
      const response = await fetch(base + path + '?probe=1', { method, redirect: 'manual' });
      assert.equal(response.status, 302);
      assert.equal(response.headers.get('location'), path + '/?probe=1');
      assert.equal(response.headers.get('cache-control'), 'no-store');
    }
  }
  const servedHtml = Buffer.from(await (await fetch(base + '/field-guide/')).arrayBuffer());
  const probe = `/field-guide/preview-probe-${randomUUID()}.json`;
  await writeFile('tools' + probe, '{}', { flag: 'wx' });
  try {
    assert.equal((await fetch(base + probe)).status, 404, 'the preview must not serve local survey files');
  } finally {
    await unlink('tools' + probe);
  }
  const geoResponse = await fetch(base + '/field-guide/buildings.json');
  assert.equal(geoResponse.headers.get('cache-control'), 'no-store');
  const servedGeometry = Buffer.from(await geoResponse.arrayBuffer());
  assert.equal(digest(servedHtml), digest(html));
  assert.equal(digest(servedGeometry), digest(geometry));
  const served = JSON.parse(servedGeometry);
  assert.deepEqual([...served.buildings, ...served.wider_buildings].map(b => b.id).sort(), currentIds);
  browser = await chromium.launch({ channel: 'chrome', headless: true });
  for (const [width, height, touch] of [[1100, 760, false], [390, 667, true], [320, 667, true]]) {
    const variants = ['normal', 'not-found', 'bad-json', 'empty', 'abort', 'mixed-invalid'];
    for (const variant of variants) {
      const context = await browser.newContext({
        ...(touch ? devices['Pixel 7'] : {}), viewport: { width, height }, hasTouch: touch,
        storageState: { cookies: [], origins: [{ origin: base, localStorage: [{ name: key, value: synthetic }] }] },
      });
      const page = await context.newPage();
      const requests = [], pageErrors = [];
      observe(page, pageErrors, requests);
      await context.tracing.start({ screenshots: false, snapshots: true });
      const tag = `${width}-${variant}`;
      try {
        if (variant !== 'normal') {
          await page.route('**/field-guide/buildings.json', async route => {
            if (variant === 'abort') return route.abort('failed');
            if (variant === 'not-found') return route.fulfill({ status: 404, body: 'not found' });
            if (variant === 'bad-json') return route.fulfill({ status: 200, body: '{invalid' });
            if (variant === 'empty') return route.fulfill({ status: 200, contentType: 'application/json', body: JSON.stringify({ origin: { lat: 37.7832203, lon: -122.410784 }, buildings: [], wider_buildings: [] }) });
            return route.fulfill({ status: 200, contentType: 'application/json', body: JSON.stringify(malformed) });
          });
        }
        await page.goto(base + '/field-guide?probe=1#kept', { waitUntil: 'networkidle' });
        assert.equal(page.url(), base + '/field-guide/?probe=1#kept');
        assert.equal(await page.evaluate(k => localStorage.getItem(k), key), synthetic);
        const summary = await page.locator('#progressSummary').innerText();
        const pill = await page.locator('#mapStatusPill').innerText();
        assert.equal(await page.locator('a').first().getAttribute('href'), '../');
        const unchangedExport = await exportPack(page);
        delete unchangedExport.exportedAt;
        if (!baselineExport) baselineExport = unchangedExport;
        else assert.deepEqual(unchangedExport, baselineExport, 'loading or failure preserves the complete synthetic export');
        assert.deepEqual(unchangedExport.stops.slice(8, 10).map(s => [s.x, s.z]), [[-284.5, 95.8], [-376.2, 62.4]]);
        if (variant === 'normal') {
          assert.ok(summary.includes(`${footprintCount} footprints loaded`));
          assert.match(summary, /1 photo attached · 1 building tagged/);
          assert.ok(pill.includes(`${footprintCount} buildings`));
          const canvas = page.locator('#mapCanvas');
          await canvas.scrollIntoViewIfNeeded();
          // This interior pixel and ID are bound to the current measured dataset.
          const color = await canvas.evaluate(el => [...el.getContext('2d').getImageData(494, 306, 1, 1).data]);
          assert.deepEqual(color.slice(0, 3), [200, 125, 85], 'actual interior measured footprint pixel');
          const rect = await canvas.boundingBox();
          assert.ok(Math.abs(rect.width * 460 / 720 - rect.height) < 1, 'map metres have the same scale on both axes');
          assert.ok(rect.width <= width, 'the map fits the viewport');
          const x = rect.x + 493.883 * rect.width / 720;
          const y = rect.y + 305.913 * rect.height / 460;
          const card = page.locator('#bldgCard');
          // A cancelled press and an unrelated pointer release cannot select a building.
          await canvas.evaluate(el => el.addEventListener('pointerdown', e => {
            const at = { clientX: e.clientX, clientY: e.clientY };
            el.dispatchEvent(new PointerEvent('pointerup', { ...at, pointerId: e.pointerId + 1 }));
            el.dispatchEvent(new PointerEvent('pointercancel', { ...at, pointerId: e.pointerId }));
          }, { once: true }));
          await page.mouse.click(x, y);
          assert.equal(await card.isVisible(), false, 'cancelled gesture ends without a tap');
          // Each move is under the tap threshold. The total pan is in CSS pixels on every canvas size.
          const dx = 36, dy = 18;
          await page.mouse.move(x, y);
          await page.mouse.down();
          await page.mouse.move(x + dx, y + dy, { steps: 18 });
          await page.mouse.up();
          assert.equal(await card.isVisible(), false, 'slow drag does not select a building');
          const moved = await canvas.evaluate((el, { dx, dy }) => {
            const rect = el.getBoundingClientRect();
            return [...el.getContext('2d').getImageData(494 + dx * el.width / rect.width, 306 + dy * el.height / rect.height, 1, 1).data];
          }, { dx, dy });
          assert.deepEqual(moved.slice(0, 3), color.slice(0, 3), 'the footprint follows the pointer');
          if (touch) await page.touchscreen.tap(x + dx, y + dy); else await page.mouse.click(x + dx, y + dy);
          assert.match(await page.locator('#bldgTitle').innerText(), /201006\.0000957/);
          assert.equal(await page.locator('#bldgCard').isVisible(), true);
        } else {
          assert.match(summary, /map footprints unavailable/);
          assert.match(pill, /footprints unavailable/i);
          assert.ok(!summary.includes(`${footprintCount} footprints loaded`));
          const before = JSON.parse(await page.evaluate(k => localStorage.getItem(k), key));
          await page.locator('#shotsList input').first().check();
          const after = JSON.parse(await page.evaluate(k => localStorage.getItem(k), key));
          assert.equal(after.stops['stop-01-comptons'].shots[0], true);
          assert.equal(after.stops['stop-01-comptons'].notes, before.stops['stop-01-comptons'].notes);
          assert.deepEqual(after.stops['stop-01-comptons'].photos, before.stops['stop-01-comptons'].photos);
          assert.deepEqual(after.buildings, before.buildings);
          assert.match(await page.locator('#progressSummary').innerText(), /map footprints unavailable/);
          assert.match(await page.locator('#mapStatusPill').innerText(), /footprints unavailable/i);
        }
        const exported = await exportPack(page);
        assert.equal(exported.schema, 'tenderloin-redux.field-survey.v1');
        assert.equal(exported.stops[0].survey.notes, 'Synthetic note retained');
        assert.equal(exported.stops[0].survey.photos.length, 1);
        assert.equal(exported.buildings['synthetic-building'].facade, '#112233');
        assert.deepEqual(pageErrors, []);
        await page.screenshot({ path: `${out}/${tag}.png` });
        evidence.cases.push({ width, height, touch, variant, summary, pill, requests, pageErrors, exported: true });
      } catch (error) {
        evidence.errors.push({ tag, message: error.stack });
        await page.screenshot({ path: `${out}/${tag}-failure.png` }).catch(() => {});
        throw error;
      } finally {
        await context.tracing.stop({ path: `${out}/${tag}-trace.zip` });
        await context.close();
      }
    }
  }
  // Exercise real outlines and old observations together, including a save and reload.
  {
    const oldNine = { shots: {}, tags: ['Red Brick'], notes: 'Original pin', photos: [] };
    const oldBuildings = {
      '201006.0004056': { tags: ['Red Brick'], photos: [] },
      '201006.0005472': { tags: ['Cream Stucco'], photos: [] },
      '201006.0010048': { facade: '#123456', photos: [] },
    };
    const prior = JSON.stringify({
      stops: { 'stop-09-145-leavenworth': oldNine, 'stop-10-361-turk': { shots: {}, tags: [], notes: '', photos: [] } },
      buildings: oldBuildings,
    });
    const context = await browser.newContext({
      viewport: { width: 1100, height: 760 },
      storageState: { cookies: [], origins: [{ origin: base, localStorage: [{ name: key, value: prior }] }] },
    });
    const page = await context.newPage();
    const pageErrors = [];
    observe(page, pageErrors);
    await page.goto(base + '/field-guide/', { waitUntil: 'networkidle' });
    const canvas = page.locator('#mapCanvas');
    const rect = await canvas.boundingBox();
    const tap = (x, y) => page.mouse.click(rect.x + x * rect.width / 720, rect.y + y * rect.height / 460);
    // At the initial zoom (663,332) is inside the courtyard of 201006.0004499.
    const courtyard = await canvas.evaluate(el => [...el.getContext('2d').getImageData(663, 332, 1, 1).data]);
    assert.deepEqual(courtyard.slice(0, 3), [19, 34, 38], 'the courtyard is unfilled');
    await tap(663, 332);
    assert.equal(await page.locator('#bldgCard').isVisible(), false, 'the courtyard cannot select the surrounding building');
    await tap(654, 319);
    assert.match(await page.locator('#bldgTitle').innerText(), /201006\.0004499/);
    await tap(160, 339);
    const id = 'osm:way/1258857968';
    assert.equal(await page.locator('#bldgTitle').innerText(), 'Building ID: ' + id);
    await page.locator('#bldgTagGrid button').first().click();
    const png = await page.evaluate(() => document.createElement('canvas').toDataURL().split(',')[1]);
    await page.locator('#bldgPhotoInput').setInputFiles({ name: 'sample.png', mimeType: 'image/png', buffer: Buffer.from(png, 'base64') });
    await page.waitForFunction(() => document.querySelector('#bldgDetails').textContent.includes('1 photo'));
    await page.locator('#stopChips button').nth(9).click();
    await page.locator('#tagGrid button').first().click();
    await page.reload({ waitUntil: 'networkidle' });
    const pack = await exportPack(page);
    assert.deepEqual(pack.stops[8].survey, oldNine);
    assert.deepEqual(pack.stops.slice(8, 10).map(s => [s.x, s.z]), [[-298, 5], [-376.2, 62.4]], 'only existing observations keep the old pin');
    assert.deepEqual(pack.stops[9].survey.tags, ['Red Brick']);
    assert.deepEqual(pack.buildings[id].tags, ['Red Brick']);
    assert.equal(pack.buildings[id].photos[0].buildingId, id);
    assert.equal(pack.buildings[id].photos[0].filename, 'TL-bldg-osm_way_1258857968-1.jpg');
    const { overrides, report } = deriveOverrides(pack, JSON.parse(geometry));
    assert.deepEqual(Object.keys(overrides).sort(), ['osm:way/1059931715', id]);
    assert.deepEqual(report.stopMatches['stop-09-145-leavenworth'], []);
    assert.deepEqual(report.stopMatches['stop-10-361-turk'], ['osm:way/1059931715']);
    assert.deepEqual(report.retiredIds.sort(), Object.keys(oldBuildings).sort());
    assert.equal(report.photosIgnored, 1);
    assert.equal(report.notesIgnored, 1);
    delete pack.buildings[id];
    assert.deepEqual(pack.buildings, oldBuildings, 'retired building records remain distinct');
    assert.deepEqual(pageErrors, []);
    await context.close();
    evidence.currentFootprintsVerified = true;
  }
  // A delayed response exposes the real loading state before geometry arrives.
  {
    const context = await browser.newContext();
    const page = await context.newPage();
    const pageErrors = [];
    observe(page, pageErrors);
    let release;
    const gate = new Promise(resolve => { release = resolve; });
    await page.route('**/field-guide/buildings.json', async route => {
      await gate;
      await route.fulfill({ status: 200, contentType: 'application/json', body: geometry });
    });
    await page.goto(base + '/field-guide/', { waitUntil: 'domcontentloaded' });
    assert.match(await page.locator('#mapStatusPill').innerText(), /loading/i);
    assert.ok(!(await page.locator('#progressSummary').innerText()).includes(`${footprintCount} footprints loaded`));
    assert.equal(await page.locator('#stopChips button').count(), 14);
    assert.ok(await page.locator('#shotsList input').count() > 0);
    await page.locator('#shotsList input').first().check();
    await page.locator('#notesInput').fill('Synthetic pending note');
    await page.locator('#notesInput').evaluate(el => { el.focus(); el.setSelectionRange(3, 3); window.__fieldPendingCheckbox = document.querySelector('#shotsList input'); });
    assert.match(await page.locator('#progressSummary').innerText(), /loading footprints/);
    release();
    await page.waitForFunction(count => document.querySelector('#progressSummary').textContent.includes(`${count} footprints loaded`), footprintCount);
    assert.equal(await page.locator('#shotsList input').first().isChecked(), true);
    assert.equal(JSON.parse(await page.evaluate(k => localStorage.getItem(k), key)).stops['stop-01-comptons'].shots[0], true);
    assert.deepEqual(await page.locator('#notesInput').evaluate(el => ({ focused: document.activeElement === el, start: el.selectionStart, end: el.selectionEnd, value: el.value, sameCheckbox: window.__fieldPendingCheckbox === document.querySelector('#shotsList input') })), { focused: true, start: 3, end: 3, value: 'Synthetic pending note', sameCheckbox: true });
    assert.deepEqual(pageErrors, []);
    await context.close();
    evidence.loadingStateVerified = true;
  }
  // Storage fills up: notes and the photos that fit are kept, the page says what is not stored, and freeing room stores the rest.
  {
    const context = await browser.newContext({ viewport: { width: 390, height: 667 } });
    const page = await context.newPage();
    const pageErrors = [];
    observe(page, pageErrors);
    await page.goto(base + '/field-guide/', { waitUntil: 'networkidle' });
    const stored = () => page.evaluate(k => { const rec = JSON.parse(localStorage.getItem(k) || '{}').stops?.['stop-01-comptons']; return { photos: rec?.photos.length ?? 0, notes: rec?.notes ?? '' }; }, key);
    const warning = page.locator('#saveWarning');
    assert.equal(await warning.isVisible(), false);
    // Noise does not compress, so a few photos fill the storage.
    const noise = await page.evaluate(async () => {
      const c = document.createElement('canvas'); c.width = 1280; c.height = 960;
      const g = c.getContext('2d'), d = g.createImageData(c.width, c.height);
      for (let i = 0; i < d.data.length; i += 65536) crypto.getRandomValues(new Uint8Array(d.data.buffer, i, Math.min(65536, d.data.length - i)));
      g.putImageData(d, 0, 0);
      return c.toDataURL('image/jpeg', 0.9).split(',')[1];
    });
    const file = { name: 'noise.jpg', mimeType: 'image/jpeg', buffer: Buffer.from(noise, 'base64') };
    let attached = 0;
    while (attached < 60 && !(await warning.isVisible())) {
      await page.locator('#photoInput').setInputFiles([file]);
      attached += 1;
      await page.waitForFunction(n => document.querySelectorAll('#photoStrip .photo-thumb').length === n, attached);
    }
    assert.equal((await stored()).photos, attached - 1, 'every photo but the last is stored');
    assert.match(await warning.innerText(), /1 photo is only on this screen.*Export Field Pack/);
    await page.locator('#photoInput').setInputFiles([file]);
    await page.waitForFunction(() => /2 photos are/.test(document.querySelector('#saveWarning').textContent));
    await page.locator('#notesInput').fill('Synthetic note written after the storage filled');
    assert.deepEqual(await stored(), { photos: attached - 1, notes: 'Synthetic note written after the storage filled' }, 'a later note is stored');
    assert.equal((await exportPack(page)).stops[0].survey.photos.length, attached + 1, 'the export holds every photo');
    await page.screenshot({ path: `${out}/390-storage-full.png` });
    for (const left of [attached, attached - 1]) {
      await page.locator('#photoStrip .photo-thumb button').first().click();
      await page.waitForFunction(n => document.querySelectorAll('#photoStrip .photo-thumb').length === n, left);
    }
    assert.equal(await warning.isVisible(), false, 'with room again, everything is stored');
    assert.equal((await stored()).photos, attached - 1);
    await page.reload({ waitUntil: 'networkidle' });
    assert.equal(await page.locator('#photoStrip .photo-thumb').count(), attached - 1);
    assert.equal(await page.locator('#notesInput').inputValue(), 'Synthetic note written after the storage filled');
    assert.deepEqual(pageErrors, []);
    await context.close();
    evidence.storageFull = { attached, stored: attached - 1 };
  }
  // The games save in the same storage: photos and then notes fill the guide's share, and a full game save and its copy still fit.
  {
    const context = await browser.newContext({ viewport: { width: 390, height: 667 } });
    const page = await context.newPage();
    const pageErrors = [];
    observe(page, pageErrors);
    await page.goto(base + '/field-guide/', { waitUntil: 'networkidle' });
    const filled = await page.evaluate(k => {
      const box = document.querySelector('#notesInput'), full = () => /latest changes are/.test(document.querySelector('#saveWarning').textContent);
      const type = text => { box.value = text; box.dispatchEvent(new Event('input', { bubbles: true })); };
      let text = '', step = 1 << 20;
      while (step >= 64) { type(text + 'n'.repeat(step)); if (full()) step /= 2; else text += 'n'.repeat(step); }
      const kept = JSON.parse(localStorage.getItem(k)).stops['stop-01-comptons'].notes.length, save = 'tenderloin-redux.godot.save.v1';
      let games = true;
      try { for (const name of [save, save + '.unread']) localStorage.setItem(name, 's'.repeat(65536)); } catch { games = false; }
      const names = Object.keys(localStorage).sort();
      type(text.slice(0, -2000));
      return { typed: text.length, kept, games, names, shorter: JSON.parse(localStorage.getItem(k)).stops['stop-01-comptons'].notes.length, warned: full() };
    }, key);
    assert.ok(filled.typed > 1 << 21, 'notes may still use most of the storage');
    assert.equal(filled.kept, filled.typed, 'every change that fits is stored');
    assert.equal(filled.games, true, 'a full game save and its copy still fit');
    assert.deepEqual(filled.names, [key, 'tenderloin-redux.godot.save.v1', 'tenderloin-redux.godot.save.v1.unread'], 'nothing else is left in the storage');
    assert.deepEqual([filled.shorter, filled.warned], [filled.typed - 2000, false], 'a shorter guide is stored even when the games have used their room');
    assert.deepEqual(pageErrors, []);
    await context.close();
    evidence.roomForGames = filled.typed;
  }
  // Model a static project-base directory using the exact current HTML and data.
  {
    const context = await browser.newContext();
    const page = await context.newPage();
    const pageErrors = [];
    observe(page, pageErrors);
    await page.route('**/project/field-guide/', route => route.fulfill({ status: 200, contentType: 'text/html', body: html }));
    await page.route('**/project/field-guide/buildings.json', route => route.fulfill({ status: 200, contentType: 'application/json', body: geometry }));
    await page.goto(base + '/project/field-guide/', { waitUntil: 'networkidle' });
    assert.ok((await page.locator('#progressSummary').innerText()).includes(`${footprintCount} footprints loaded`));
    assert.equal(await page.locator('a').first().evaluate(a => a.href), base + '/project/');
    assert.deepEqual(pageErrors, []);
    await context.close();
    evidence.projectBaseSlashVerified = true;
  }
  // The original browser app must load its original relative assets after canonicalization.
  const context = await browser.newContext();
  const page = await context.newPage();
  const browserErrors = [];
  observe(page, browserErrors);
  const bad = [];
  page.on('response', response => { if (response.status() >= 400 && /\/(style\.css|game\.js|icon\.svg)$/.test(response.url())) bad.push(response.url()); });
  await page.goto(base + '/browser?probe=2#kept', { waitUntil: 'networkidle' });
  assert.equal(page.url(), base + '/browser/?probe=2#kept');
  assert.deepEqual(bad, []);
  assert.deepEqual(browserErrors, []);
  await context.close();
  assert.deepEqual(evidence.external, []);
  evidence.sourceAfter = await sourceHashes();
  assert.deepEqual(evidence.sourceAfter, sourceBefore);
  evidence.ok = true;
} catch (error) {
  evidence.ok = false;
  evidence.fatal = error.stack;
  process.exitCode = 1;
} finally {
  if (browser) await browser.close();
  server.kill();
  evidence.serverLog = serverLog;
  await writeFile(`${out}/result.json`, JSON.stringify(evidence, null, 2));
}
console.log(JSON.stringify({ ok: evidence.ok, cases: evidence.cases.length, errors: evidence.errors, external: evidence.external }));
