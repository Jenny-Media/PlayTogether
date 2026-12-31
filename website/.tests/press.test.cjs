// Run with the website server and Playwright described in site.test.cjs.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { chromium } = require('playwright');
const { existsSync } = require('node:fs');
const path = require('node:path');

const baseURL = 'http://127.0.0.1:' + (process.env.SITE_PORT || 8000);
const root = '/press/lunar-new-year-2027/';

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
    const downloads = await page.locator('a[download]').evaluateAll(links => links.map(a => a.pathname));
    const shots = await page.locator('figure > a').evaluateAll(links => links.map(a => a.pathname));
    const ids = ['01', '02', '03', '03a', '03b', '03c', '04', '05', '06', '07', '08', '09', '10'];
    assert.equal(new Set(shots).size, ids.length);
    assert.deepEqual(shots.map(src => path.basename(src).split('-')[0]), ids);
    assert.deepEqual(downloads, [movie, ...shots]);
    assert.equal(await page.locator('video[controls]').getAttribute('src'), movie);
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
    assert.ok(await page.locator('video').evaluate(v => v.paused));
    await watch.click();
    await page.waitForFunction(() => document.querySelector('video:target')?.currentTime > 0);
    assert.ok(await page.locator('video').evaluate(v =>
      v.playsInline && !v.paused && Math.abs(v.getBoundingClientRect().top) < 24));
    assert.ok(await page.locator('.player button').isHidden());
  }
});
