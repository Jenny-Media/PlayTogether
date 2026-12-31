// Serve website/ locally as described in site.test.cjs.
const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { chromium } = require('playwright');

const baseURL = 'http://127.0.0.1:' + (process.env.SITE_PORT || 8000);
let browser;
before(async () => { browser = await chromium.launch(); });
after(async () => { await browser?.close(); });

async function assertLabelsFit(section, context) {
  const lines = await section.locator('label').evaluateAll(labels => labels.map(label => {
    const range = document.createRange();
    range.selectNodeContents(label.lastChild);
    return range.getClientRects().length;
  }));
  assert.deepEqual(lines, [1, 1, 1, 1], context);
}

test('forced minimum font size keeps both Chinese choices readable', async t => {
  const engine = await chromium.launch({args: ['--blink-settings=minimumFontSize=32']});
  t.after(() => engine.close());
  const page = await engine.newPage({baseURL, viewport:{width:320, height:844}});
  for (const locale of ['', 'zh-hant/']) {
    await page.goto('/rules/fuzhou/' + locale);
    await assertLabelsFit(page.locator('#qiang-jin'), locale || 'zh-Hans');
  }
});

// Four sets, a pair of 8 dots and a 3–4 wait. Checked with FuzhouMatch
// under both built-in presets. No gold acts as a wildcard during this claim.
test('the illustrated rack contains exactly the 16 tiles in the opening example', () => {
  const svg = fs.readFileSync(path.join(__dirname, '../assets/fuzhou-tiles.svg'), 'utf8');
  const rows = [...svg.matchAll(/<symbol id="(bamboo|characters)"[^>]*>([\s\S]*?)<\/symbol>/g)];
  const rack = rows.flatMap(row => [...row[2].matchAll(/<use href="#(\w+)"/g)].map(tile => tile[1]));
  assert.deepEqual(rack, 'b2 b3 b4 b6 b7 b8 d8 d8 m1 m1 m1 m9 m9 m9 d3 d4'.split(' '));
  for (const [, id] of svg.matchAll(/href="#(\w+)"/g)) assert.ok(svg.includes('id="' + id + '"'), id);
});

for (const [prefix, title, two, eight, yes, no, correct, can, cannot] of [
  ['en/', /rob the gold/i, '2 dots revealed', '8 dots revealed', 'Yes', 'No', 'Correct.', 'You can claim it.', 'You can’t claim it.'],
  ['', /能抢金吗/, '翻出二筒', '翻出八筒', '能抢金', '不能抢金', '答对了！', '这手能抢金。', '这手不能抢金。'],
  ['zh-hant/', /能搶金嗎/, '翻出二筒', '翻出八筒', '能搶金', '不能搶金', '答對了！', '這手能搶金。', '這手不能搶金。']
]) {
  const url = '/rules/fuzhou/' + prefix;
  test('failed exercise CSS leaves a readable answer key on ' + url, async t => {
    const page = await browser.newPage({baseURL, javaScriptEnabled:false});
    t.after(() => page.close());
    await page.route('**/fuzhou.css', route => route.abort());
    await page.goto(url);
    const section = page.locator('#qiang-jin');
    assert.deepEqual(await section.locator('[role=status] strong:visible').allInnerTexts(), [can, cannot]);
    assert.equal(await section.locator('input:visible').count(), 0);
  });

  test('independent gold claims work by keyboard without scripts on ' + url, async t => {
    const page = await browser.newPage({baseURL, javaScriptEnabled: false, viewport:{width:390, height:844}});
    t.after(() => page.close());
    page.setDefaultTimeout(4000);
    await page.goto(url);
    await page.locator('.rules-outline a[href="#qiang-jin"]').click();
    const section = page.locator('#qiang-jin:target');
    assert.match(await section.locator('.gold-table h3').innerText(), title);
    assert.ok(await section.getByRole('img').getAttribute('aria-label'));
    assert.deepEqual(await section.locator('svg use').evaluateAll(uses =>
      uses.map(el => el.getAttribute('href').split('#')[1])), ['bamboo','characters','d2','d8','b9','d2']);
    await page.waitForFunction(() => [...document.querySelectorAll('#qiang-jin svg use')].every(el => el.getBBox().width > 0));
    assert.match(await section.locator(':scope > p').last().innerText(), /10.*30.*40.*120/);

    const claim = section.getByRole('group', {name:two});
    const miss = section.getByRole('group', {name:eight});
    const radio = (group, name) => group.getByRole('radio', {name, exact:true});
    const reply = group => group.getByRole('status').locator('strong').innerText();
    assert.equal(await section.locator('input:checked, [role=status] p:visible').count(), 0);
    await page.emulateMedia({media:'print'});
    assert.equal(await reply(claim), can);
    assert.equal(await reply(miss), cannot);
    await page.emulateMedia({media:'screen'});
    await radio(claim, no).check();
    assert.equal(await reply(claim), can);
    assert.ok(await miss.getByRole('status').locator('p').isHidden());
    await radio(claim, no).press('ArrowLeft');
    assert.ok(await radio(claim, yes).isChecked());
    assert.equal(await reply(claim), correct);
    await radio(miss, yes).check();
    assert.equal(await reply(miss), cannot);
    assert.match(await miss.getByRole('status').innerText(), /Three Golds|三金倒/);
    await radio(miss, no).check();
    assert.equal(await reply(miss), correct);
    assert.equal(await reply(claim), correct);

    await page.emulateMedia({forcedColors:'active'});
    // Check intermediate sizes as well as the largest text setting.
    for (const [width, size] of [[320, '115%'], [390, '140%'], [320, '200%']]) {
      await page.setViewportSize({width, height:844});
      await page.evaluate(value => { document.documentElement.style.fontSize = value; }, size);
      await assertLabelsFit(section, width + 'px with ' + size + ' text');
    }
    assert.ok(await page.locator('#rob-the-gold').evaluate(el => el.scrollWidth <= el.clientWidth + 1));
    assert.ok(await section.evaluate(root => {
      const items = [root,...root.querySelectorAll('fieldset, legend, label, p, svg, h3')];
      return items.every(node => {
        const rect = node.getBoundingClientRect();
        return rect.width > 0 && rect.left >= 0 && rect.right <= innerWidth + 1;
      });
    }));
    assert.equal(await section.getByRole('radio', {checked:true}).count(), 2);

    // A printout is an answer key, independent of the on-screen selections.
    await page.emulateMedia({media:'print',forcedColors:'none'});
    assert.equal(await section.locator('input:visible').count(), 0);
    assert.equal(await reply(claim), can);
    assert.equal(await reply(miss), cannot);
    await page.emulateMedia({media:'screen'});
    assert.equal(await reply(miss), correct);
  });
}

test('switching languages keeps the Fuzhou opening exercise in view', async t => {
  const page = await browser.newPage({baseURL});
  t.after(() => page.close());
  page.setDefaultTimeout(4000);
  await page.goto('/rules/fuzhou/en/#qiang-jin');
  for (const locale of ['', 'zh-hant/', 'es/', 'en/']) {
    const dest = '/rules/fuzhou/' + locale;
    await page.locator('.language-select:visible').selectOption(dest);
    await page.waitForURL(baseURL + dest + '#qiang-jin');
    if (locale === 'es/') {
      assert.equal(await page.locator('#rob-the-gold h2#qiang-jin:target').count(), 1);
    }
    assert.ok(await page.locator('#qiang-jin:target').evaluate(el =>
      Math.abs(el.getBoundingClientRect().top) < 50));
  }
});
