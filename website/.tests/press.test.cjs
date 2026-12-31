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
    assert.equal(new Set(shots).size, 10);
    assert.deepEqual(downloads, [movie, ...shots]);
    assert.equal(await page.locator('video[controls]').getAttribute('src'), movie);
    const previews = await page.locator('figure img[alt]').evaluateAll(images => images.map(i => i.getAttribute('src')));
    assert.equal(previews.length, 10);
    for (const file of [...downloads, ...previews, await page.locator('video').getAttribute('poster')]) {
      assert.ok(file.startsWith(folder), file);
      assert.ok(existsSync(path.join(__dirname, '..', file)), file);
    }
  }
});
