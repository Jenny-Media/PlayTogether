// Use the same local website server as site.test.cjs.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { chromium } = require('playwright');

const baseURL = 'http://127.0.0.1:' + (process.env.SITE_PORT || 8000);
const root = '/rules/fuzhou/';
const cases = [
  ['', '抢金', '能抢金。', '不能抢金。', '四组牌和一对将牌都不拆'],
  ['zh-hant/', '搶金', '能搶金。', '不能搶金。', '四組牌和一對將牌都不拆'],
  ['en/', 'Rob the Gold', 'Yes.', 'No.', 'keep your four sets and pair intact'],
  ['es/', 'ficha de oro', 'Sí.', 'No.', 'mantén intactos los cuatro grupos y la pareja'],
];

test('the Fuzhou gold lesson works with no JavaScript in each language', async t => {
  const browser = await chromium.launch();
  t.after(() => browser.close());
  const page = await browser.newPage({ baseURL, javaScriptEnabled: false });
  for (const [locale, term, yes, no, constraint] of cases) {
    await page.goto(root + locale);
    assert.ok((await page.title()).includes(term));
    assert.equal(await page.locator('link[rel="canonical"]').getAttribute('href'),
      'https://mj.jenny.media' + root + locale);
    await page.locator('.rules-outline a[href="#rob-the-gold"]').click();
    const lesson = page.locator('#rob-the-gold');
    assert.ok((await lesson.locator('h2').textContent()).includes(term));
    assert.ok((await lesson.locator('.gold-question p').textContent()).includes(constraint));
    const tiles = lesson.locator('img');
    await tiles.evaluateAll(images => Promise.all(images.map(i => i.decode())));
    assert.deepEqual(await tiles.evaluateAll(images => images.map(i => i.src.split('/').pop())),
      ['circles-2.png', 'circles-3.png', 'circles-4.png', 'characters-6.png', 'characters-8.png']);
    const choices = lesson.locator('details');
    assert.equal(await choices.count(), 2);
    for (const [i, answer] of [yes, no].entries()) {
      const choice = choices.nth(i);
      await choice.locator('summary').press('Enter');
      assert.ok(await choice.locator('p').isVisible());
      assert.ok((await choice.locator('p').textContent()).startsWith(answer));
    }
    for (const width of [320, 390, 768, 1100]) {
      await page.setViewportSize({ width, height: 850 });
      assert.ok(await lesson.evaluate(node => node.scrollWidth <= node.clientWidth + 1));
    }
    await lesson.locator('a[href="#scoring"]').click();
    assert.equal(new URL(page.url()).hash, '#scoring');
  }
});
