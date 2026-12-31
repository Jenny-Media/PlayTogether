// Serve website/ as in site.test.cjs. The exercise is native HTML and CSS.
const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { chromium } = require('playwright');
const baseURL = 'http://127.0.0.1:' + (process.env.SITE_PORT || 8000);
let browser;
before(async () => { browser = await chromium.launch(); });
after(async () => { await browser?.close(); });

for (const [prefix, picker, title, seat, offline] of [
  ['en/', 'Singapore Mahjong', /Animal Tiles.*Flowers.*Scoring/, /South.*#2.*#2.*2 tai.*#1/, /without internet.*whether or not/],
  ['', '新加坡麻将', /动物牌.*花牌.*台/, /南家.*2 号.*2 号.*2 台.*1 号/, /不用上网.*有没有连接/],
  ['zh-hant/', '新加坡麻將', /動物牌.*花牌.*台/, /南家.*2 號.*2 號.*2 台.*1 號/, /不用上網.*有沒有連上/]
]) {
  test('Singapore tiles, bonus payments and nearby seats without JS in ' + picker, async t => {
    const page = await browser.newPage({ baseURL, javaScriptEnabled: false, viewport: {width: 390, height: 844} });
    t.after(() => page.close());
    page.setDefaultTimeout(5000);
    await page.goto('/rules/singapore/' + prefix);
    assert.match(await page.title(), title);
    if (prefix !== 'en/') assert.match(await page.locator('.article-header').innerText(), /新加坡麻雀/);
    assert.deepEqual(await page.locator('.sg-rack dd').allTextContents(), ['× 108', '× 28', '× 8', '× 4']);
    assert.match(await page.locator('#scoring > p').innerText(), /1.*5.*1/);
    assert.match(await page.locator('.sg-flowers').innerText(), seat);
    const nearby = page.locator('#nearby');
    assert.equal(await nearby.locator('.nearby-person').count(), 3);
    assert.ok((await nearby.locator('p').first().innerText()).includes(picker));
    assert.match(await nearby.locator('p').first().innerText(), /AI/);
    assert.match(await nearby.innerText(), offline);
    await page.locator('.rules-outline a[href="#examples"]').click();
    const exercise = page.locator('#examples:target .sg-exercise');
    assert.equal(await exercise.getByRole('radio').count(), 6);
    assert.equal(await exercise.getByRole('group').count(), 3);
    const result = exercise.getByRole('status').locator('div:visible');
    assert.equal(await result.locator('b').innerText(), '12');
    await exercise.locator('[value="mouse"]').focus();
    await page.keyboard.press('ArrowRight');
    assert.equal(await result.locator('b').innerText(), '0');
    for (const first of ['cat', 'chicken']) {
      for (const second of ['mouse', 'centipede']) {
        for (const when of ['deal', 'later']) {
          for (const key of [first, second, when]) await exercise.locator('[value="' + key + '"]').check();
          const match = first === 'cat' ? second === 'mouse' : second === 'centipede';
          const perPlayer = match ? (when === 'deal' ? 4 : 2) : 0;
          assert.equal(await result.count(), 1);
          assert.equal(await result.locator('b').innerText(), String(3 * perPlayer));
          assert.match(await result.locator('p').innerText(), perPlayer ? new RegExp(perPlayer + '.*' + 3 * perPlayer) : /1 (tai|台)/);
        }
      }
    }
    await page.emulateMedia({forcedColors: 'active'});
    assert.equal(await exercise.getByRole('radio', {checked: true}).count(), 3);
    assert.equal(await result.locator('b').innerText(), '6');
    await page.emulateMedia({forcedColors: 'none'});
    for (const [width, size] of [[1280, '100%'], [570, '100%'], [390, '100%'], [320, '100%'], [320, '200%']]) {
      await page.setViewportSize({width, height: 844});
      await page.evaluate(s => { document.documentElement.style.fontSize = s; }, size);
      const overflow = await page.locator('.sg-exercise, .sg-rack, .sg-exercise fieldset, .sg-exercise label, .sg-exercise p, .sg-flowers, #nearby')
        .evaluateAll(els => els.filter(el => el.scrollWidth > el.clientWidth + 1 || el.getBoundingClientRect().right > innerWidth)
          .map(el => el.className || el.tagName));
      assert.deepEqual(overflow, [], width + ' at ' + size);
      const collisions = await exercise.locator('label').evaluateAll(labels => labels.filter(label => {
        const radio = label.querySelector('input').getBoundingClientRect();
        const range = document.createRange();
        range.selectNodeContents(label.querySelector('span'));
        return Array.from(range.getClientRects()).some(rect =>
          rect.right > radio.left && rect.left < radio.right && rect.top < radio.bottom && rect.bottom > radio.top);
      }).map(el => el.innerText));
      assert.deepEqual(collisions, [], 'radio overlap at ' + width + ' and ' + size);
    }
    await page.emulateMedia({media: 'print', forcedColors: 'none'});
    assert.ok(await exercise.locator('.sg-controls').isHidden());
    assert.deepEqual(await result.locator('b').allTextContents(), ['12', '6', '0']);
  });
}

test('Singapore retains the three explanations when styles are unavailable', async t => {
  const page = await browser.newPage({baseURL, javaScriptEnabled: false});
  t.after(() => page.close());
  await page.route('**/*.css', route => route.abort());
  await page.goto('/rules/singapore/en/');
  assert.equal(await page.getByRole('radio').count(), 0);
  assert.equal(await page.getByRole('status').locator('div:visible').count(), 3);
  await page.goto('/rules/singapore/es/');
  assert.equal(await page.locator('.sg-exercise, #nearby, link[href="/singapore.css"]').count(), 0);
});
