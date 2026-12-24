import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = path => readFileSync(new URL(`../${path}`, import.meta.url), 'utf8');
const BOOT = read('browser-next/boot.js');

test('the page starts through boot.js, which imports nothing it would need to show an error', () => {
  const scripts = [...read('browser-next/index.html').matchAll(/<script\b[^>]*>/g)].map(m => m[0]);
  assert.deepEqual(scripts, ['<script type="module" src="./boot.js">']);
  assert.doesNotMatch(BOOT, /^\s*import\s*[\w{*'"]/m, 'no static import');
  assert.equal(BOOT.split("import('./game.js')").length - 1, 1);
});

// boot.js over a stand-in page, with game.js's import replaced by load.
function boot(load, { resources = [], fetches = async () => {} } = {}) {
  const calls = [], element = tag => ({ tag, children: [], attributes: {}, listeners: {}, setAttribute(k, v) { this.attributes[k] = v; }, append(...c) { this.children.push(...c); }, replaceChildren(...c) { this.children = c; }, addEventListener(t, f) { this.listeners[t] = f; } });
  const loading = element('div');
  const run = new Function('load', 'document', 'performance', 'location', 'fetch', 'console', `return ${BOOT.replace(/^(\/\/[^\n]*\n)+/, '').replace("import('./game.js')", 'load()')}`);
  const done = run(load, { getElementById: id => id === 'loading' ? loading : null, createElement: element }, { getEntriesByType: () => resources.map(name => ({ name })) },
    { origin: 'https://example.test', reload: () => calls.push('reload') }, (url, init) => { calls.push(`${init.cache} ${url}`); return fetches(url); }, { error: () => calls.push('logged') });
  return { done, loading, calls };
}
test('a module that cannot load replaces the loading line with an error and a retry', async () => {
  const h = boot(() => Promise.reject(new TypeError('Failed to fetch')));
  await h.done;
  const [box] = h.loading.children, [title, text, retry] = box.children;
  assert.equal(box.attributes.role, 'alert');
  assert.match(`${title.textContent} ${text.textContent}`, /could not load.*try again/i);
  assert.deepEqual([retry.tag, retry.type, retry.textContent, h.calls], ['button', 'button', 'Try again', ['logged']]);
});
test('Try again fetches the page\'s own scripts anew before it reloads, even when a fetch fails', async () => {
  const h = boot(() => Promise.reject(new Error('mismatch')), {
    resources: ['https://example.test/a.js', 'https://example.test/a.js', 'https://example.test/b.js?v=1', 'https://example.test/style.css', 'https://elsewhere.test/c.js'],
    fetches: url => url.includes('/b.js') ? Promise.reject(new Error('offline')) : Promise.resolve(),
  });
  await h.done;
  await h.loading.children[0].children[2].listeners.click();
  assert.deepEqual(h.calls, ['logged', 'reload https://example.test/a.js', 'reload https://example.test/b.js?v=1', 'reload']);
});
test('a game that loads leaves the loading line to game.js', async () => {
  const h = boot(() => Promise.resolve({}));
  await h.done;
  assert.deepEqual([h.loading.children, h.calls], [[], []]);
});
