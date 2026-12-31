// Serve website/ as described in site.test.cjs. No external requests are needed.
const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { chromium } = require('playwright');
const fs = require('node:fs');
const path = require('node:path');

const root = '/rules/malaysian-three-player/';
const baseURL = 'http://127.0.0.1:' + (process.env.SITE_PORT || 8000);
// South has a zero-fan flower from an earlier turn. With no flowers at all,
// both versions of the hand trigger No Flower Win and the example breaks.
const lesson = {
  'en/': [/flower #1, exposed on an earlier turn.*scores nothing for South.*No Flower Win/, /^Once you’ve checked/],
  '': [/之前只亮过 1 号花.*不加番.*不算无花胡/, /^确认这五组牌/],
  'zh-hant/': [/之前只亮過 1 號花.*不加番.*不能算無花胡/, /^確認這五組牌/],
  'es/': [/flor n.º 1, expuesta en un turno anterior.*No suma fan para Sur.*victoria sin flores/, /^Cuando hayas revisado/]
};
const dragonBonus = {
  'en/': [/dragon pung or kong.*each kind/i, /in addition to.*mixed/i],
  '': [/中、发、白.*刻子或杠.*每种/, /混一色.*叠加/],
  'zh-hant/': [/中、發、白.*刻子或槓.*每種/, /混一色.*合併計算/],
  'es/': [/trío o kong de dragones.*cada tipo/i, /se suma.*círculos con honores/i]
};
let browser;
before(async () => { browser = await chromium.launch(); });
after(async () => { await browser?.close(); });

// The native catalog searches the localized variants in Variants.xcstrings.
// The public Fei title is useful to readers but is not a picker option.
test('nearby setup names the searchable app rules while keeping the Fei article title', () => {
  for (const [locale, hk, tw, kl, title] of [
    ['en', 'Hong Kong Classical Mahjong', 'Taiwanese 16-tile Mahjong', 'Malaysian Three-Player Mahjong', 'Malaysian Three-Player Mahjong (Fei)'],
    ['', '香港清章麻将', '台湾十六张麻将', '马来西亚三人麻将（吉隆坡）', '马来西亚三人麻将（飞牌）'],
    ['zh-hant', '香港清章麻雀', '台灣十六張麻將', '馬來西亞三人麻將（吉隆坡）', '馬來西亞三人麻將（飛牌）']
  ]) {
    for (const [slug, pickerName] of [['hong-kong', hk], ['taiwanese', tw], ['malaysian-three-player', kl]]) {
      const html = fs.readFileSync(path.join(__dirname, '../rules', slug, locale, 'index.html'), 'utf8');
      const setup = html.match(/id="nearby">[\s\S]*?<p>([^<]+)<\/p>/)?.[1];
      assert.ok(setup?.includes(pickerName), pickerName);
      if (slug === 'malaysian-three-player') {
        assert.ok(html.includes('<h1>' + title + '</h1>'));
        assert.ok(!setup.includes(title));
      }
    }
  }
});

for (const [prefix, directory, lang] of [
  ['en/', 'en', 'en'], ['', 'zh', 'zh-CN'], ['zh-hant/', 'tw', 'zh-TW'], ['es/', 'en', 'en']
]) {
  test('KL inventory, exact count and Taiwan guide destinations for ' + directory + prefix, async t => {
    const page = await browser.newPage({ baseURL, viewport: {width: 390, height: 850} });
    t.after(() => page.close());
    await page.goto(root + prefix);
    if (prefix !== 'es/') {
      const [title, answer] = {
        en: [/Fei.*Five Fan/, /pair, chow or pung.*never a kong.*1 fan.*replacement/],
        zh: [/飞牌.*五番/, /对子、顺子或刻子.*不能用来杠.*1 番.*补一张/],
        tw: [/飛牌.*五番/, /對子、順子或刻子.*不能拿來槓.*1 番.*補一張/]
      }[directory];
      assert.match(await page.title(), title);
      const intro = await page.locator('.article-header p').first().innerText();
      assert.match(intro, answer);
      assert.equal(await page.locator('meta[name="description"]').getAttribute('content'), intro);
      const jump = page.locator('.rules-outline a[href="#five-fan"]');
      assert.equal(await jump.innerText(), await page.locator('#five-fan h3').innerText());
      await jump.click();
      assert.equal(await page.locator('#five-fan:target').count(), 1);
    }
    const kit = page.locator('#tile-check');
    const boxes = kit.locator('input');
    const progress = kit.locator('output b');
    assert.equal(await progress.textContent(), '0 / 84');
    for (const [i, count] of [36, 64, 72, 80, 84].entries()) {
      await boxes.nth(i).check();
      assert.equal(await progress.textContent(), count + ' / 84');
      assert.equal(Boolean(await kit.locator('output span').textContent()), count === 84);
    }
    await boxes.nth(3).uncheck();
    assert.equal(await progress.textContent(), '76 / 84');
    assert.equal(await kit.locator('output span').textContent(), '');
    const guides = 'https://jenny.media/' + directory + '/apps/guides/';
    assert.equal(await page.locator('#basics > a.text-link').getAttribute('href'), guides + 'how-to-play-mahjong-with-three-players/');
    await page.goto('/rules/taiwanese/' + prefix);
    assert.deepEqual(await page.locator('#examples a.text-link').evaluateAll(links => links.map(a => [a.href, a.hreflang])), [
      [guides + 'taiwanese-mahjong-scoring/#calculator', lang], [guides + 'mahjong-tiles/', lang]
    ]);
  });

  test('Fei choices, printed explanations and localized setup links for ' + (prefix || 'zh-Hans'), async t => {
    const page = await browser.newPage({ baseURL, javaScriptEnabled: false, viewport: {width: 320, height: 800} });
    t.after(() => page.close());
    page.setDefaultTimeout(4000);
    await page.route('**/*', route => route.request().url().startsWith(baseURL + '/') ? route.continue() : route.abort());
    await page.goto(root + prefix);
    const sample = page.locator('#examples');
    const kit = page.locator('#tile-check');
    assert.equal(await kit.locator('input:checked').count(), 0);
    assert.ok(await kit.locator('output').isHidden());
    assert.match(await kit.locator('noscript').innerText(), lesson[prefix][1]);
    assert.ok(!(await kit.innerText()).includes(await kit.locator('output').getAttribute('data-ready')));
    assert.match(await sample.locator('#five-fan > p').first().innerText(), lesson[prefix][0]);
    const keep = sample.locator('#keep-result');
    const offer = sample.locator('#offer-result');
    // A reference to a hidden result can expose its decorative tiles in Chromium.
    const session = await page.context().newCDPSession(page);
    const explanations = await Promise.all([keep, offer].map(async result =>
      (await result.locator('h3, p').allTextContents()).join(' ')));
    async function checkDescriptions() {
      const { nodes } = await session.send('Accessibility.getFullAXTree');
      const radios = nodes.filter(node => node.role.value === 'radio');
      assert.deepEqual(radios.map(node => node.description?.value), explanations);
    }
    assert.deepEqual(await page.locator('.tile-set dd').allTextContents(), ['× 36', '× 28', '× 16', '× 4']);
    const chart = page.locator('.kl-chart');
    const rows = chart.locator('dl div');
    assert.ok(await rows.first().isHidden());
    await page.emulateMedia({media: 'print'});
    assert.ok(await page.locator('.skip-link').isHidden(), 'the fixed skip link cannot cover printed text');
    assert.equal(await page.locator('html').evaluate(el => getComputedStyle(el).backgroundColor), 'rgb(255, 255, 255)');
    assert.equal(await chart.locator('dd').first().evaluate(el => getComputedStyle(el).color), 'rgb(0, 0, 0)');
    assert.equal(await chart.locator('dl div:visible').count(), 6);
    assert.equal(await chart.locator('tbody tr:visible').count(), 6);
    await page.emulateMedia({media: 'screen'});
    assert.ok(await rows.first().isHidden(), 'printing preserves the collapsed chart');
    await chart.locator('summary').click();
    assert.deepEqual(await chart.locator('dd').allTextContents(), ['1','1','2','3','4','5']);
    assert.match(await rows.nth(1).locator('dt').innerText(), dragonBonus[prefix][0]);
    assert.match(await chart.locator('p').innerText(), dragonBonus[prefix][1]);
    assert.deepEqual(await page.locator('.kl-payments tbody tr').evaluateAll(rows =>
      rows.map(row => Array.from(row.cells, cell => Number(cell.textContent)))),
      [[5,10], [6,12], [7,14], [8,16], [9,18], [10,20]]);
    assert.equal(await page.locator('a[href="#examples"]').innerText(), await sample.locator('h2').innerText());
    assert.equal(await keep.isVisible(), true);
    assert.equal(await offer.isVisible(), false);
    await checkDescriptions();
    await sample.locator('input[value=keep]').focus();
    await page.keyboard.press('ArrowRight');
    assert.equal(await sample.locator('input[value=offer]').isChecked(), true);
    assert.equal(await keep.isVisible(), false);
    assert.equal(await offer.isVisible(), true);
    await checkDescriptions();
    assert.ok(await offer.locator('.tile-back').isVisible());
    await page.emulateMedia({ forcedColors: 'active' });
    await sample.locator('label').first().click();
    assert.ok(await keep.isVisible());
    assert.ok(await keep.locator('.tile-dots').isVisible());
    assert.equal(await offer.isVisible(), false);
    const toggle = sample.locator('.kl-score input');
    assert.match(await sample.locator('.kl-before p').innerText(), /^4\s/);
    await toggle.check();
    assert.ok(await sample.locator('.kl-after').isVisible());
    assert.match(await sample.locator('.kl-after p').innerText(), /^5\s/);
    assert.match(await sample.locator('#five-fan > p').last().innerText(), /\b10\b.*\b10\b/);
    assert.ok(!await sample.locator('.kl-before').isVisible());
    await toggle.press('Space');
    assert.ok(await sample.locator('.kl-before').isVisible());
    assert.ok(!await sample.locator('.kl-after').isVisible());
    const links = sample.locator('.fei-setup a');
    const base = 'https://jenny.media/' + directory + '/apps/';
    assert.deepEqual(await links.evaluateAll(nodes => nodes.map(a => [a.href, a.hreflang])), [
      [base + 'tools/mahjong-game-night-planner/#three-players', lang],
      [base + 'guides/play-mahjong-nearby-without-internet/', lang],
    ]);
    if (prefix === 'es/') assert.ok((await links.allTextContents()).every(text => text.includes('(en inglés)')));
    for (const width of [320, 390, 1280]) {
      await page.setViewportSize({ width, height: 840 });
      assert.equal(await page.evaluate(() => document.documentElement.scrollWidth), width);
    }
    await page.setViewportSize({ width: 320, height: 800 });
    await page.evaluate(() => { document.documentElement.style.fontSize = '200%'; });
    const table = page.locator('.kl-payments');
    assert.ok(await table.locator('tbody th, tbody td').evaluateAll(cells =>
      cells.length === 12 && cells.every(cell => {
        const range = document.createRange();
        range.selectNodeContents(cell);
        return range.getClientRects().length === 1 && cell.scrollWidth <= cell.clientWidth + 1;
      })), 'fan and payment values must stay on one line at 200%');
    assert.ok(await table.evaluate(el => el.scrollWidth <= el.parentElement.clientWidth),
      'each fan and payment pair fits within the chart');
    assert.equal(await page.locator('.tile-set').evaluate(key => getComputedStyle(key).gridTemplateColumns.split(' ').length), 1);
    assert.ok(await page.locator('.tile-set dt').evaluateAll(terms => terms.every(t => t.scrollWidth <= t.clientWidth)));
    await sample.locator('label').last().click();
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth), 320);
    await page.emulateMedia({media: 'print', forcedColors: 'none'});
    assert.ok(await rows.first().isVisible(), 'an open chart also prints');
    assert.ok(await keep.isVisible() && await offer.isVisible());
    assert.ok(await sample.locator('.kl-before').isVisible() && await sample.locator('.kl-after').isVisible());
    assert.equal(await sample.locator('.fei-options').isVisible(), false);
    for (const selector of ['.tile-set .tile-dots', '#keep-result .tile-dots', '#offer-result .tile-back']) {
      const tile = page.locator(selector);
      assert.ok(await tile.isVisible());
      assert.ok(await tile.evaluate(el => {
        const style = getComputedStyle(el);
        return style.printColorAdjust === 'exact' && style.backgroundImage !== 'none';
      }), 'Print the markings even when background graphics are disabled on ' + selector);
    }
    await page.emulateMedia({media: 'screen'});
    assert.ok(await rows.first().isVisible(), 'printing preserves the expanded chart');
  });
}

test('the Malaysian pilot keeps canonical dates and excludes reference-only variants', () => {
  const read = p => fs.readFileSync(path.join(__dirname, '..', p), 'utf8');
  const sitemap = read('sitemap.xml');
  for (const suffix of ['', 'en/', 'es/', 'zh-hant/']) {
    const canonical = 'https://mj.jenny.media' + root + suffix;
    assert.ok(sitemap.includes('<loc>' + canonical + '</loc><lastmod>'));
    assert.ok(read(root + suffix + 'index.html').includes('rel="canonical" href="' + canonical + '"'));
    for (const variant of ['american', 'wright-patterson']) {
      assert.doesNotMatch(read('rules/' + variant + '/' + suffix + 'index.html'), /fei\.css|mahjong-game-night-planner/);
    }
  }
});
