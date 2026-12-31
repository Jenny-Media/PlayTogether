// Serve website/ as in site.test.cjs. The exercise is native HTML and CSS.
const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { chromium, webkit } = require('playwright');
const baseURL = 'http://127.0.0.1:' + (process.env.SITE_PORT || 8000);
let browser;
before(async () => { browser = await chromium.launch(); });
after(async () => { await browser?.close(); });

async function checkEnlargedBonus(page) {
  await page.evaluate(() => { document.documentElement.style.fontSize = '200%'; });
  const amount = page.locator('.sg-on-deal b:visible');
  assert.equal(await amount.innerText(), '12');
  for (const width of [390, 320]) {
    await page.setViewportSize({width, height: 844});
    assert.ok(await amount.evaluate(el => {
      const range = document.createRange();
      range.selectNodeContents(el);
      const lines = range.getClientRects();
      const row = el.closest('.sg-on-deal').getBoundingClientRect();
      return lines.length === 1 && lines[0].left >= row.left - 1 && lines[0].right <= row.right + 1;
    }), 'both digits fit on one line at ' + width + 'px with double text');
  }
}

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
    const animals = ['cat', 'mouse', 'chicken', 'centipede'];
    const choice = key => exercise.locator('[value="' + key + '"]');
    const selected = exercise.getByRole('checkbox', {checked: true});
    assert.equal(await exercise.getByRole('checkbox').count(), 4);
    assert.equal(await exercise.getByRole('radio').count(), 2);
    assert.equal(await exercise.getByRole('group').count(), 2);
    const result = exercise.getByRole('status').locator('div:visible');
    const prompt = exercise.getByRole('status').locator('.sg-prompt');
    assert.equal(await result.locator('b').innerText(), '12');
    await choice('deal').focus();
    await page.keyboard.press('ArrowRight');
    assert.equal(await result.locator('b').innerText(), '6');
    await choice('mouse').focus();
    await page.keyboard.press('Space');
    assert.ok(await prompt.isVisible());
    assert.equal(await result.count(), 0);
    await exercise.locator('label[for="pick-chicken"]').click();
    assert.equal(await result.locator('b').innerText(), '0');
    for (const [i, first] of animals.entries()) {
      for (const second of animals.slice(i + 1)) {
        for (const key of animals) await choice(key).setChecked(key === first || key === second);
        assert.equal(await selected.count(), 2);
        assert.ok(await prompt.isHidden());
        for (const when of ['deal', 'later']) {
          await choice(when).check();
          const match = (first === 'cat' && second === 'mouse') || (first === 'chicken' && second === 'centipede');
          const perPlayer = match ? (when === 'deal' ? 4 : 2) : 0;
          assert.equal(await result.count(), 1);
          assert.equal(await result.locator('b').innerText(), String(3 * perPlayer));
          assert.match(await result.locator('p').innerText(), perPlayer ? new RegExp(perPlayer + '.*' + 3 * perPlayer) : /1 (tai|台)/);
        }
      }
    }
    await page.emulateMedia({forcedColors: 'active'});
    assert.equal(await selected.count(), 2);
    assert.equal(await exercise.getByRole('radio', {checked: true}).count(), 1);
    assert.equal(await result.locator('b').innerText(), '6');
    await page.emulateMedia({forcedColors: 'none'});
    for (const count of [3, 4, 0, 1]) {
      for (const [index, key] of animals.entries()) await choice(key).setChecked(index < count);
      assert.ok(await prompt.isVisible());
      assert.equal(await result.count(), 0, 'no score with ' + count + ' animals');
    }
    await choice('mouse').check();
    assert.equal(await result.locator('b').innerText(), '6');
    for (const [width, size] of [[1280, '100%'], [570, '100%'], [390, '100%'], [320, '100%'], [320, '200%']]) {
      await page.setViewportSize({width, height: 844});
      await page.evaluate(s => { document.documentElement.style.fontSize = s; }, size);
      const overflow = await page.locator('.sg-exercise, .sg-rack, .sg-exercise fieldset, .sg-exercise label, .sg-exercise p, .sg-flowers, #nearby')
        .evaluateAll(els => els.filter(el => el.scrollWidth > el.clientWidth + 1 || el.getBoundingClientRect().right > innerWidth)
          .map(el => el.className || el.tagName));
      assert.deepEqual(overflow, [], width + ' at ' + size);
      const collisions = await exercise.locator('label').evaluateAll(labels => labels.filter(label => {
        const control = label.control.getBoundingClientRect();
        const range = document.createRange();
        range.selectNodeContents(label.querySelector('span'));
        return Array.from(range.getClientRects()).some(rect =>
          rect.right > control.left && rect.left < control.right && rect.top < control.bottom && rect.bottom > control.top);
      }).map(el => el.innerText));
      assert.deepEqual(collisions, [], 'control overlap at ' + width + ' and ' + size);
    }
    await page.setViewportSize({width: 816, height: 1056});
    await page.evaluate(() => document.documentElement.style.removeProperty('font-size'));
    await choice('cat').uncheck();
    assert.ok(await prompt.isVisible());
    await page.locator('.skip-link').focus();
    assert.ok(await page.locator('.skip-link').isVisible());
    await page.emulateMedia({media: 'print', forcedColors: 'none'});
    assert.ok(await page.locator('.skip-link').isHidden());
    assert.ok(await prompt.isHidden());
    assert.ok(await exercise.locator('.sg-controls').isHidden());
    assert.deepEqual(await result.locator('b').allTextContents(), ['12', '6', '0']);
    const ink = page.locator('.sg-rack dt > :last-child, .sg-rack dd, .sg-flowers strong, .sg-exercise b, .sg-exercise [role="status"] p');
    assert.deepEqual(await ink.evaluateAll(nodes => [...new Set(nodes.map(el => getComputedStyle(el).color))]),
      ['rgb(0, 0, 0)'], 'print tile labels, counts and scoring explanations in black');
    for (const panel of ['.sg-rack > div', '.sg-exercise']) {
      assert.equal(await page.locator(panel).first().evaluate(el => getComputedStyle(el).backgroundColor), 'rgb(255, 255, 255)');
    }
  });

  test('Singapore opening bonus stays together with enlarged text in ' + picker, async t => {
    const page = await browser.newPage({baseURL, javaScriptEnabled: false});
    t.after(() => page.close());
    await page.goto('/rules/singapore/' + prefix + '#examples');
    await checkEnlargedBonus(page);
  });

  test('Singapore timing labels and bonus reflow with larger text on mobile WebKit in ' + picker, async t => {
    const engine = await webkit.launch();
    t.after(() => engine.close());
    const page = await engine.newPage({baseURL, isMobile: true, hasTouch: true, viewport: {width: 460, height: 800}});
    await page.goto('/rules/singapore/' + prefix + '#examples');
    await page.evaluate(async () => {
      document.documentElement.style.fontSize = '125%';
      await document.fonts.ready;
    });
    const labels = page.locator('.sg-when label');
    assert.equal(await labels.count(), 2);
    for (const width of [460, 410, 390, 320, 460]) {
      await page.setViewportSize({width, height: 800});
      await page.evaluate(() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))));
      const clipped = await labels.evaluateAll(nodes => nodes.filter(el =>
        el.scrollHeight > el.clientHeight + 1 || el.scrollWidth > el.clientWidth + 1).map(el => el.innerText));
      assert.deepEqual(clipped, [], 'timing labels fit after resizing to ' + width);
    }
    await checkEnlargedBonus(page);
  });

  test('Singapore keeps compact tiles and all three explanations when styles fail in ' + picker, async t => {
    const page = await browser.newPage({baseURL, javaScriptEnabled: false, viewport: {width: 1280, height: 800}});
    t.after(() => page.close());
    for (const pattern of ['**/singapore.css', '**/*.css']) {
      await page.route(pattern, route => route.abort());
      await page.goto('/rules/singapore/' + prefix);
      const icons = page.locator('.sg-rack svg');
      assert.equal(await icons.count(), 4);
      assert.ok(await icons.evaluateAll(nodes => nodes.every(el => {
        const {width, height} = el.getBoundingClientRect();
        return width > 0 && width <= 48 && height > 0 && height <= 48;
      })), 'bounded fallback illustrations without ' + pattern);
      assert.equal(await page.getByRole('radio').count(), 0);
      assert.equal(await page.getByRole('checkbox').count(), 0);
      assert.ok(await page.locator('.sg-prompt').isHidden());
      assert.deepEqual(await page.getByRole('status').locator('b:visible').allTextContents(), ['12', '6', '0']);
      await page.unroute(pattern);
    }
  });
}

test('Spanish Singapore page retains its original static example', async t => {
  const page = await browser.newPage({baseURL, javaScriptEnabled: false});
  t.after(() => page.close());
  await page.goto('/rules/singapore/es/');
  assert.match(await page.locator('#examples').innerText(), /el gato y el ratón/);
  assert.equal(await page.locator('.sg-exercise, #nearby, link[href="/singapore.css"]').count(), 0);
});
