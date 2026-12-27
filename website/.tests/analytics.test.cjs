const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const origin = 'https://mj.jenny.media';
const root = path.resolve(__dirname, '..');
const read = file => fs.readFileSync(path.join(root, file), 'utf8');
const loader = read('analytics.js');

function visit(url, canonical, referrer = '') {
  const scripts = [];
  const window = {
    addEventListener(type, fn, options) {
      assert.equal(type, 'load');
      assert.equal(options.once, true);
      fn();
    }
  };
  const document = {
    referrer,
    querySelector: selector => selector === 'link[rel="canonical"]' && canonical ? { href: canonical } : null,
    createElement: tag => ({ tag }),
    head: { appendChild: script => scripts.push(script) }
  };
  vm.runInNewContext(loader, { location: new URL(url), document, window });
  return { scripts, queue: window.vaq };
}

test('the production SDK counts only the canonical page, even with late loading and hash navigation', () => {
  const canonical = origin + '/rules/en/';
  const url = canonical + '?private=value#anchor';
  const { scripts, queue } = visit(url, canonical, 'https://jenny.media/');
  assert.deepEqual(scripts, [{ tag: 'script', src: '/_vercel/insights/script.js', async: true }]);
  assert.equal(queue.length, 1);
  const [command, filter] = queue[0];
  assert.equal(command, 'beforeSend');
  assert.equal(filter({ type: 'event', url }), null);
  assert.equal(filter({ type: 'pageview', url }).url, canonical);
  assert.equal(filter({ type: 'pageview', url: canonical + '#other' }), null);
});

test('skip previews, unknown routes and referring URLs with private parameters', () => {
  for (const args of [
    ['http://localhost:3000/', origin + '/'],
    ['https://preview.vercel.app/', 'https://preview.vercel.app/'],
    [origin + '/unknown/', origin + '/'],
    [origin + '/', null],
    [origin + '/', origin + '/', origin + '/?email=private'],
    [origin + '/', origin + '/', origin + '/#private'],
  ]) {
    assert.deepEqual(visit(...args).scripts, []);
  }
});

function checkPage(file, canonical) {
  const html = read(file);
  assert.equal((html.match(/<script[^>]+src="(?:\.\.\/|\/)?analytics\.js"/g) || []).length, 1, file);
  assert.ok(html.includes('name="referrer" content="strict-origin"'), file);
  assert.ok(html.includes('rel="canonical" href="' + canonical + '"'), file);
  assert.equal(visit(canonical, canonical).scripts.length, 1, file);
  return html;
}

test('all public pages include the loader, including the generated rule pages', () => {
  const urls = Array.from(read('sitemap.xml').matchAll(/<loc>([^<]+)<\/loc>/g), match => match[1]);
  assert.ok(urls.length >= 132);
  for (const url of urls) checkPage(new URL(url).pathname.slice(1) + 'index.html', url);
});

test('the host gets a planner and guests get offline setup in their language', () => {
  for (const [prefix, lang] of [['', 'zh'], ['en/', 'en'], ['zh-hant/', 'tw'], ['es/', 'en']]) {
    const home = read(prefix + 'index.html');
    const [host, guest] = home.split('class="mode-grid">')[1].split('</article>');
    const base = 'https://jenny.media/' + lang + '/apps/';
    assert.ok(host.includes(base + 'tools/mahjong-game-night-planner/'));
    assert.ok(guest.includes(base + 'guides/play-mahjong-nearby-without-internet/'));
    if (prefix === 'es/') assert.equal((home.match(/\(en inglés\)/g) || []).length, 2);
    assert.ok(read('privacy/' + prefix + 'index.html').includes('Vercel Web Analytics'));
  }
});
