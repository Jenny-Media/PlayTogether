// Run with the website server and Playwright described in site.test.cjs.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { chromium } = require('playwright');
const { existsSync, statSync } = require('node:fs');
const path = require('node:path');

const baseURL = 'http://127.0.0.1:' + (process.env.SITE_PORT || 8000);
const root = '/press/lunar-new-year-2027/';
const storeURL = 'https://apps.apple.com/app/id6836200456';

test('the three Lunar New Year pages expose their own originals without JavaScript', async t => {
  const browser = await chromium.launch();
  t.after(() => browser.close());
  const page = await browser.newPage({ baseURL, javaScriptEnabled: false });
  await page.goto(root);
  for (const lang of ['en-US', 'zh-Hans', 'zh-Hant']) {
    await page.locator('nav a[lang="' + lang + '"]').click();
    assert.equal(await page.locator('html').getAttribute('lang'), lang);
    const folder = root + 'media/' + lang.toLowerCase() + '/';
    const movie = folder + 'Mahjong-' + lang + '.mp4';
    const inline = folder + 'watch.mp4';
    const downloads = await page.locator('a[download]').evaluateAll(links => links.map(a => a.pathname));
    const shots = await page.locator('figure > a').evaluateAll(links => links.map(a => a.pathname));
    const ids = ['01', '02', '03', '03a', '03b', '03c', '04', '05', '06', '07', '08', '09', '10'];
    assert.equal(new Set(shots).size, ids.length);
    assert.deepEqual(shots.map(src => path.basename(src).split('-')[0]), ids);
    assert.deepEqual(downloads, [movie, ...shots]);
    assert.equal(await page.locator('video[controls]').getAttribute('src'), inline);
    assert.equal(await page.locator('video a').getAttribute('href'), movie);
    assert.equal(await page.locator('.actions a.store').getAttribute('href'), storeURL);
    const original = page.locator('.film a[download]');
    assert.equal(await original.getAttribute('href'), movie);
    const originalSize = statSync(path.join(__dirname, '..', movie)).size;
    assert.ok((await original.textContent()).includes('1080p · ' + (originalSize / 1e6).toFixed(1) + ' MB'));
    assert.ok(statSync(path.join(__dirname, '..', inline)).size < originalSize);
    await page.locator('a.watch').click();
    assert.equal(await page.locator('video[controls]:target').count(), 1);
    const [capture, promo, slogan] = {
      'en-US': ['Simulator capture', 'Promotional image', 'Play together offline.'],
      'zh-Hans': ['模拟器截图', '宣传图', '不用联网，也能同桌。'],
      'zh-Hant': ['模擬器截圖', '宣傳圖', '不用上網，也能同桌。'],
    }[lang];
    const sources = await page.locator('figcaption small').allTextContents();
    assert.deepEqual(sources, ids.map(id => id + ' · ' + (id < '08' ? capture : promo)));
    const guide = { 'en-US': 'en/', 'zh-Hans': '', 'zh-Hant': 'zh-hant/' }[lang];
    assert.equal(await page.locator('#rob-the-gold .story a').getAttribute('href'),
      '/rules/fuzhou/' + guide + '#rob-the-gold');
    const transcript = page.locator('details li');
    assert.deepEqual(await transcript.locator('span').allTextContents(),
      ['0:00.0', '0:03.8', '0:06.8', '0:09.8', '0:13.8', '0:19.2', '0:23.6']);
    assert.ok((await transcript.nth(1).textContent()).includes(slogan));
    assert.match(await transcript.nth(1).textContent(), /Nearby game replay|附近对局回放|附近對局重播/);
    if (lang === 'en-US') {
      assert.match(await transcript.nth(2).textContent(), /I teach Grandma Taiwanese 16-tile\.  Choose from 27 rulesets\./);
      assert.match(await transcript.nth(3).textContent(), /The 2 stays a 2\. It completes 2–3–4\./);
    } else {
      assert.match(await transcript.nth(3).textContent(), /抢金|搶金/);
    }
    assert.match(await transcript.nth(4).textContent(), /1–2–3|一二三万|一二三萬/);
    const previews = await page.locator('figure img[alt]').evaluateAll(images => images.map(i => i.getAttribute('src')));
    assert.equal(previews.length, ids.length);
    for (const file of [...downloads, ...previews, await page.locator('video').getAttribute('poster')]) {
      assert.ok(file.startsWith(folder), file);
      assert.ok(existsSync(path.join(__dirname, '..', file)), file);
    }
  }
});

test('Watch starts the inline film from the first phone screen in all three languages', async t => {
  const browser = await chromium.launch();
  t.after(() => browser.close());
  const page = await browser.newPage({ baseURL, viewport: { width: 375, height: 667 } });
  page.setDefaultTimeout(6000);
  for (const locale of ['', 'zh-hans/', 'zh-hant/']) {
    await page.goto(root + locale);
    const watch = page.locator('.watch');
    assert.ok(await watch.evaluate(a => a.getBoundingClientRect().bottom <= innerHeight));
    assert.equal(await page.locator('a.store').evaluate(a => a.offsetTop), await watch.evaluate(a => a.offsetTop));
    assert.ok(await page.locator('video').evaluate(v => v.paused));
    await watch.click();
    await page.waitForFunction(() => document.querySelector('video:target')?.currentTime > 0);
    assert.ok(await page.locator('video').evaluate(v =>
      v.playsInline && !v.paused && v.videoWidth === 720 && v.videoHeight === 1280 &&
      v.duration === 30 && Math.abs(v.getBoundingClientRect().top) < 24));
    assert.ok(await page.locator('.player button').isHidden());
    await page.locator('.loading').waitFor({ state: 'hidden' });
  }
});

test('a slow start shows feedback until the film advances', async t => {
  const browser = await chromium.launch();
  t.after(() => browser.close());
  const page = await browser.newPage({ baseURL });
  page.setDefaultTimeout(6000);
  let release;
  const blocked = new Promise(resolve => { release = resolve; });
  await page.route('**/watch.mp4', async route => {
    await blocked;
    await route.continue();
  });
  await page.goto(root);
  const status = page.locator('.loading[role=status]');
  assert.ok(await status.isHidden());
  await page.locator('.watch').click();
  await status.waitFor({ state: 'visible' });
  release();
  await page.waitForFunction(() => document.querySelector('video').currentTime > 0.1);
  await status.waitFor({ state: 'hidden' });
});

test('upcoming lessons compare authentic, localized game states even without scripts', async t => {
  const browser = await chromium.launch();
  t.after(() => browser.close());
  const page = await browser.newPage({ baseURL, javaScriptEnabled: false });
  page.setDefaultTimeout(5000);
  for (const [locale, lang, menu, title] of [
    ['', 'en-us', 'More', 'How does your family play?'],
    ['zh-hans/', 'zh-hans', '更多', '你家麻将怎么打？'],
    ['zh-hant/', 'zh-hant', '更多選項', '你們家麻將怎麼打？'],
  ]) {
    await page.goto(root + locale);
    await page.locator('a[href="#lessons"]').click();
    assert.equal(await page.locator('#lessons:target').count(), 1);
    assert.equal(await page.locator('.film-label').innerText(), {
      'en-us': 'Released gameplay',
      'zh-hans': '已上线版本的玩法演示',
      'zh-hant': '已上架版本的玩法示範',
    }[lang]);
    const entry = await page.locator('#lessons .invitation').innerText();
    assert.ok(entry.includes(menu) && entry.includes(title));
    for (const [name, choices] of [
      ['gold', ['win', 'gap']], ['deal', ['taiwan', 'hong-kong']], ['chow', ['sichuan', 'chow']],
    ]) {
      const group = page.locator('fieldset').filter({ has: page.locator('input[name="' + name + '"]') });
      assert.equal(await group.locator('legend').count(), 1);
      const selected = group.locator('input:checked');
      for (const choice of [...choices, choices[0]]) {
        await group.locator('label[for="pick-' + choice + '"]').click();
        assert.equal(await selected.getAttribute('id'), 'pick-' + choice);
        const outcome = group.locator('.outcome:visible');
        const file = root + 'media/' + lang + '/preview/' + choice + '.webp';
        assert.equal(await outcome.locator('a').getAttribute('href'), file);
        assert.equal(await outcome.locator('img').getAttribute('src'), file);
        assert.ok(await outcome.locator('img').getAttribute('alt'));
        assert.ok(await outcome.locator('p').textContent());
        assert.ok(existsSync(path.join(__dirname, '..', file)));
      }
    }
  }
});

test('alternate screenshots load near their lesson and explain slow or unavailable images', async t => {
  const browser = await chromium.launch();
  t.after(() => browser.close());
  for (const locale of ['', 'zh-hans/', 'zh-hant/']) {
    const page = await browser.newPage({ baseURL, viewport: { width: 390, height: 844 } });
    page.setDefaultTimeout(6000);
    let release;
    const held = new Promise(resolve => { release = resolve; });
    const alternate = '**/preview/hong-kong.webp';
    await page.route(alternate, async route => {
      await held;
      await route.continue();
    });
    await page.route('**/preview/chow.webp', route => route.abort());
    await page.goto(root + locale);
    const section = page.locator('#lessons');
    try {
      const requested = page.waitForRequest(alternate);
      await page.locator('#pick-taiwan + label').scrollIntoViewIfNeeded();
      await requested;
      assert.ok(await page.locator('#pick-taiwan').isChecked());
      await page.locator('#pick-hong-kong + label').click();
      const pending = section.locator('.outcome:visible .preview-status').filter({
        hasText: await section.getAttribute('data-loading'),
      });
      await page.locator('.comparison').nth(1).locator('.preview-status:visible').waitFor();
      assert.ok(await pending.count());
    } finally {
      release();
    }
    const shot = section.locator('a[href$="/preview/hong-kong.webp"]');
    await shot.locator('.preview-status').waitFor({ state: 'detached' });
    assert.ok(await shot.locator('img').evaluate(img => img.naturalWidth > 0));
    await page.locator('#pick-chow + label').click();
    const error = section.locator('a[href$="/preview/chow.webp"] .preview-status');
    await error.filter({ hasText: await section.getAttribute('data-unavailable') }).waitFor();
    await page.locator('#pick-sichuan + label').click();
    assert.ok(await error.isHidden());
    await page.close();
  }
});

test('keyboard focus remains distinct from the selected lesson in forced colors', async t => {
  const browser = await chromium.launch();
  t.after(() => browser.close());
  const page = await browser.newPage({ baseURL, forcedColors: 'active' });
  for (const locale of ['', 'zh-hans/', 'zh-hant/']) {
    await page.goto(root + locale);
    await page.locator('a[href="#lessons"]').press('Enter');
    await page.keyboard.press('Tab');
    const label = page.locator('#pick-win:focus-visible + label');
    assert.ok(await label.isVisible());
    assert.ok(await label.evaluate(el => {
      const inner = getComputedStyle(el);
      const outer = getComputedStyle(el, '::after');
      return parseFloat(inner.outlineOffset) < 0 && parseFloat(outer.top) < 0 &&
        parseFloat(outer.borderTopWidth) > 0 && outer.content !== 'none';
    }));
  }
});
