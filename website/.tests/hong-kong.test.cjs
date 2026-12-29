// Serve website/ locally as described in site.test.cjs.
const {test, before, after} = require('node:test');
const assert = require('node:assert/strict');
const {chromium} = require('playwright');
const fs = require('node:fs');
const path = require('node:path');

const baseURL = 'http://127.0.0.1:' + (process.env.SITE_PORT || 8000);
const rules = path.join(__dirname, '../rules');
const locales = [
  ['en/', 'en', 'en', /No one pays/, /Only North pays/],
  ['', 'zh', 'zh-CN', /没人需要付分/, /只有点炮的北家付分/],
  ['zh-hant/', 'tw', 'zh-TW', /唔使畀分/, /淨係出銃嘅北家要畀分/],
  ['es/', 'en', 'en', /Nadie paga/, /Solo paga Norte/]
];
let browser;
before(async () => { browser = await chromium.launch(); });
after(async () => { await browser?.close(); });

async function open(t, prefix, options = {}) {
  const page = await browser.newPage({baseURL, viewport:{width:390, height:844}, hasTouch:true, ...options});
  t.after(() => page.close());
  page.setDefaultTimeout(5000);
  await page.goto('/rules/hong-kong/' + prefix + '#examples');
  return page;
}

async function fits(page) {
  assert.deepEqual(await page.locator('#examples, .hk-hand, .hk-rack, .hk-controls, #payments, th, td')
    .evaluateAll(nodes => nodes.filter(n => n.scrollWidth > n.clientWidth + 1).map(n => n.tagName + '.' + n.className)), []);
}

for (const [prefix, directory, tag, noPay, north] of locales) {
  const lang = prefix || 'zh-Hans';
  test('HKMA two waits, two sources and the full payment table in ' + lang, async t => {
    const page = await open(t, prefix);
    const result = page.getByRole('status').locator('.hk-case:visible');
    const rack = page.locator('.hk-rack');
    async function check(outcome, numbers, note) {
      assert.equal(await result.count(), 1);
      assert.equal(await result.getAttribute('data-case'), outcome);
      assert.deepEqual((await result.locator('strong').innerText()).match(/\d+/g).map(Number), numbers);
      assert.match(await result.locator('p').innerText(), note);
      assert.equal(await rack.locator('.hk-tile:visible').count(), 14);
      assert.equal(await rack.locator('.hk-final:visible').getAttribute('data-face'), outcome.split('-')[0]);
      assert.deepEqual(await rack.locator('.hk-set').evaluateAll(sets =>
        sets.map(set => set.querySelectorAll('.hk-tile').length - (set.querySelector('.hk-final:not(.hk-picked)') ? 1 : 0))),
        outcome.startsWith('dots') ? [3,3,3,3,2] : [3,3,3,2,3]);
      await fits(page);
    }
    assert.equal(await page.getByRole('group').filter({has: page.getByRole('radio')}).count(), 2);
    await check('dots-discard', [2], noPay);
    await page.locator('input[value=draw]').tap();
    await check('dots-draw', [3,48], /16/);
    await page.locator('input[value=red]').tap();
    await check('red-draw', [4,96], /32/);
    await page.locator('input[value=draw]').press('ArrowLeft');
    await check('red-discard', [3,32], north);
    await page.locator('input[value=red]').press('ArrowLeft');
    await check('dots-discard', [2], noPay);
    assert.deepEqual(await page.locator('#payments tbody tr').evaluateAll(rows =>
      rows.map(r => [...r.cells].map(td => Number(td.textContent)))),
      [[3,32,16,48], [4,64,32,96], [5,96,48,144], [6,128,64,192],
       [7,192,96,288], [8,256,128,384], [9,384,192,576], [10,512,256,768]]);
    await page.setViewportSize({width:320, height:730});
    await fits(page);
    await page.setViewportSize({width:1280, height:850});
    await fits(page);
  });

  test('Reference sheet, full article print and no-script fallback in ' + lang, async t => {
    const plain = await open(t, prefix, {javaScriptEnabled:false});
    assert.equal(await plain.locator('.hk-case:visible').count(), 4);
    assert.equal(await plain.locator('.hk-tile:visible').count(), 13);
    assert.equal(await plain.locator('.hk-controls:visible, .hk-print:visible').count(), 0);
    const page = await open(t, prefix);
    await page.locator('input[value=red]').check();
    await page.evaluate(() => { window.print = () => { window.askedToPrint = true; }; });
    await page.locator('.hk-print').click();
    assert.ok(await page.evaluate(() => window.askedToPrint));
    await page.emulateMedia({media:'print'});
    assert.equal(await page.locator('.article section:visible').count(), 1);
    assert.equal(await page.locator('.hk-controls:visible, .hk-print:visible').count(), 0);
    assert.equal(await page.locator('.hk-case:visible').count(), 4);
    assert.equal(await page.locator('.hk-tile:visible').count(), 13);
    assert.equal(await page.locator('#payments tbody tr:visible').count(), 8);
    const pdf = await page.pdf({format:'Letter', margin:{top:'.4in',bottom:'.4in',left:'.45in',right:'.45in'}});
    assert.equal(pdf.toString('latin1').match(/\/Type\s*\/Page\b/g)?.length, 1);
    await page.evaluate(() => window.dispatchEvent(new Event('afterprint')));
    assert.ok(await page.locator('#walkthrough').isVisible());
    assert.equal(await page.locator('.hk-case:visible').count(), 4);
    await page.emulateMedia({media:'screen'});
    assert.equal(await page.locator('.hk-case:visible').getAttribute('data-case'), 'red-discard');
  });

  test('Contextual links and language fallbacks for the complete rules library in ' + lang, () => {
    const destinations = {
      'guides/mahjong-tiles/#dictionary': 'sichuan-blood-battle sichuan-blood-flow changsha singapore xiamen hong-kong-16 filipino-manila shanghai-knocking hangzhou wuhan nanchang vietnamese-classical fuzhou',
      'guides/mahjong-tiles/#practice': 'tianjin harbin british-classical dutch-nts mcr zung-jung',
      'guides/how-to-play-mahjong-with-three-players/#choose': 'sanma riichi',
      'guides/play-mahjong-nearby-without-internet/#separate-devices': 'australian-western ningbo guangdong-push-down',
      'tools/mahjong-game-night-planner/#hong-kong-three': 'hong-kong'
    };
    const expected = {
      american: [], 'wright-patterson': [],
      taiwanese: ['guides/taiwanese-mahjong-scoring/#calculator', 'guides/mahjong-tiles/'],
      'malaysian-three-player': ['guides/how-to-play-mahjong-with-three-players/',
        'tools/mahjong-game-night-planner/#three-players', 'guides/play-mahjong-nearby-without-internet/']
    };
    for (const [dest, slugs] of Object.entries(destinations)) {
      for (const slug of slugs.split(' ')) expected[slug] = [dest];
    }
    const variants = fs.readdirSync(rules).filter(s => fs.existsSync(path.join(rules, s, 'en/index.html')));
    assert.deepEqual(variants.sort(), Object.keys(expected).sort());
    for (const [slug, dests] of Object.entries(expected)) {
      const html = fs.readFileSync(path.join(rules, slug, prefix, 'index.html'), 'utf8');
      const links = [...html.matchAll(/<a [^>]*href="(https:\/\/jenny\.media\/[^"]+)"[^>]*>(.*?)<\/a>/g)];
      assert.deepEqual(links.map(m => m[1]), dests.map(d => 'https://jenny.media/' + directory + '/apps/' + d), slug);
      for (const [anchor,,label] of links) {
        assert.ok(anchor.includes('hreflang="' + tag + '"'), slug);
        assert.equal(label.includes('en inglés'), prefix === 'es/', slug);
      }
      assert.equal(html.includes('id="three-faan"'), slug === 'hong-kong', slug);
    }
  });
}

test('The selected choices stay visible at high contrast and large type', async t => {
  const page = await open(t, 'en/', {forcedColors:'active'});
  await page.addStyleTag({content:'html {font-size: 200%}'});
  await page.locator('[value="red"]').check();
  assert.deepEqual(await page.locator('.hk-controls input:checked + span').evaluateAll(els =>
    els.map(el => getComputedStyle(el).textDecorationLine)), ['underline','underline']);
  await fits(page);
});
