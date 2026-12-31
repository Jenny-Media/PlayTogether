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
const ruleChecks = {
  'en/': {
    doubleWind: /seat and round winds match.*2 faan/i,
    honors: /exception.*tile guide.*three different winds.*each dragon/i
  },
  '': {
    doubleWind: /门风和圈风相同.*两番/,
    honors: /图鉴.*例外.*三张不同的风牌.*中、发、白/
  },
  'zh-hant/': {
    doubleWind: /門風同圈風一樣.*兩番/,
    honors: /圖鑑.*例外.*三張不同的風牌.*中、發、白/
  },
  'es/': {
    doubleWind: /coinciden.*2 faan/i,
    honors: /excepción.*guía.*tres vientos distintos.*tres dragones/i
  }
};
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
  assert.deepEqual(await page.locator('#examples, .hk-hand, .hk-rack, .hk-controls, .hk-controls span, #payments, th, td')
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
      rows.map(r => [...r.cells].map(td => Number(td.querySelector('.hk-amount').textContent)))),
      [[3,32,16,48], [4,64,32,96], [5,96,48,144], [6,128,64,192],
       [7,192,96,288], [8,256,128,384], [9,384,192,576], [10,512,256,768]]);
    await page.setViewportSize({width:320, height:730});
    await fits(page);
    await page.setViewportSize({width:1280, height:850});
    await fits(page);
  });

  test('The double-wind bonus is explicit in ' + lang, async t => {
    const page = await open(t, prefix);
    assert.match(await page.locator('#payments p').first().innerText(), ruleChecks[prefix].doubleWind);
  });

  test('Nanchang explains its exception before the general tile guide in ' + lang, async t => {
    const page = await browser.newPage({baseURL});
    t.after(() => page.close());
    await page.goto('/rules/nanchang/' + prefix);
    const link = page.locator('#basics a[href$="/mahjong-tiles/#dictionary"]');
    assert.equal(await link.count(), 1);
    assert.match(await link.evaluate(a => a.parentElement.previousElementSibling.textContent), ruleChecks[prefix].honors);
  });

  test('Enlarged payment amounts stay on one line in ' + lang, async t => {
    const page = await open(t, prefix);
    await page.addStyleTag({content:'html {font-size: 200%}'});
    for (const width of [320, 390]) {
      await page.setViewportSize({width, height:844});
      const amounts = page.locator('#payments .hk-amount:visible');
      assert.equal(await amounts.count(), 32);
      const table = page.getByRole('table');
      const headings = await table.getByRole('columnheader').allTextContents();
      assert.equal(headings.length, 4);
      assert.equal(await table.getByRole('cell', {name:'128', exact:true}).count(), 2);
      assert.deepEqual(await page.locator('#payments tbody tr:first-child .hk-cell-label:visible').allTextContents(), headings);
      const wrapped = await amounts.evaluateAll(cells =>
        cells.filter(cell => {
          const range = document.createRange();
          range.selectNodeContents(cell);
          return range.getClientRects().length !== 1;
        }).map(cell => cell.textContent));
      assert.deepEqual(wrapped, [], 'Split numbers at ' + width + 'px');
      await fits(page);
    }
  });

  test('Reference sheet, full article print and no-script fallback in ' + lang, async t => {
    const plain = await open(t, prefix, {javaScriptEnabled:false});
    assert.equal(await plain.locator('.hk-case:visible').count(), 4);
    assert.equal(await plain.locator('.hk-tile:visible').count(), 13);
    assert.equal(await plain.locator('.hk-controls:visible, .hk-print:visible').count(), 0);
    const page = await open(t, prefix);
    await page.locator('input[value=red]').check();
    await page.evaluate(() => { window.print = () => { window.askedToPrint = true; }; });
    for (const [format, edge] of [['Letter', '.4in'], ['Letter', '1in'], ['A4', '1in']]) {
      await page.locator('.hk-print').click();
      assert.ok(await page.evaluate(() => window.askedToPrint));
      await page.emulateMedia({media:'print'});
      assert.equal(await page.locator('.article section:visible').count(), 1);
      assert.equal(await page.locator('.hk-controls:visible, .hk-print:visible, .hk-cell-label:visible').count(), 0);
      assert.equal(await page.locator('.hk-case:visible').count(), 4);
      assert.equal(await page.locator('.hk-tile:visible').count(), 13);
      assert.equal(await page.locator('#payments tbody tr:visible').count(), 8);
      assert.match(await page.locator('#payments p').first().innerText(), ruleChecks[prefix].doubleWind);
      const margin = {top:edge, bottom:edge, left:edge, right:edge};
      const pdf = await page.pdf({format, margin});
      assert.equal(pdf.toString('latin1').match(/\/Type\s*\/Page\b/g)?.length, 1, format + ' ' + edge);
      // PDF generation fires afterprint, restoring full-article printing.
      assert.ok(await page.locator('#walkthrough').isVisible());
      assert.equal(await page.locator('.hk-case:visible').count(), 4);
      await page.emulateMedia({media:'screen'});
    }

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
    if (prefix !== 'es/') {
      expected.taiwanese.unshift('tools/mahjong-game-night-planner/#taiwanese-three');
      expected['malaysian-three-player'].unshift('tools/mahjong-game-night-planner/#two-players');
    }
    for (const [dest, slugs] of Object.entries(destinations)) {
      for (const slug of slugs.split(' ')) expected[slug] = [dest];
    }
    if (prefix !== 'es/') expected.singapore.push('guides/play-mahjong-nearby-without-internet/#separate-devices');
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
      assert.equal(html.includes('id="nearby"'), prefix !== 'es/' &&
        ['taiwanese', 'hong-kong', 'malaysian-three-player', 'singapore'].includes(slug), slug);
    }
  });
}

// A table can fit the viewport and still strand individual letters on a line.
async function checkLabels(page, context) {
  const split = await page.evaluate(() => {
    const labels = document.querySelector('.hk-cell-label').offsetWidth
      ? '#payments .hk-cell-label' : '#payments thead th';
    const words = [];
    for (const label of document.querySelectorAll(labels + ', .hk-controls span')) {
      for (const match of label.textContent.matchAll(/\p{Script=Latin}+/gu)) {
        const range = document.createRange();
        range.setStart(label.firstChild, match.index);
        range.setEnd(label.firstChild, match.index + match[0].length);
        if (range.getClientRects().length > 1) words.push(match[0]);
      }
    }
    return words;
  });
  assert.deepEqual(split, [], context);
  await fits(page);
}

test('Payment headings keep whole words on narrow phones and tablets with enlarged text', async t => {
  for (const prefix of ['es/', 'en/']) {
    const page = await open(t, prefix);
    for (const width of [375, 345, 390, 768]) {
      await page.setViewportSize({width, height:844});
      if (width === 768) await page.addStyleTag({content:'html {font-size: 200%}'});
      await checkLabels(page, prefix + ' at ' + width);
      if (width === 390) assert.equal(await page.locator('.hk-cell-label:visible').count(), 0);
    }
  }
});

for (const setting of ['minimumFontSize=32', 'defaultFontSize=32']) {
  test('Payment labels and radio choices stay readable with ' + setting, async t => {
    const large = await chromium.launch({args:['--blink-settings=' + setting]});
    t.after(() => large.close());
    const page = await large.newPage({baseURL});
    for (const [prefix] of locales) {
      await page.goto('/rules/hong-kong/' + prefix + '#examples');
      for (const width of [390, 360, 320]) {
        await page.setViewportSize({width, height:844});
        await checkLabels(page, prefix + ' at ' + width);
        assert.equal(await page.locator('.hk-cell-label:visible').count(), 32);
      }
      await page.locator('[value=red]').check();
      await page.locator('[value=draw]').check();
      assert.equal(await page.locator('.hk-case:visible').getAttribute('data-case'), 'red-draw');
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

test('Honor faces stay inside their tiles with a large minimum font', async t => {
  const large = await chromium.launch({args:['--blink-settings=minimumFontSize=32']});
  t.after(() => large.close());
  const page = await large.newPage({baseURL, viewport:{width:320, height:844}});
  for (const [prefix] of locales) {
    await page.goto('/rules/hong-kong/' + prefix + '#examples');
    await page.locator('[value=red]').check();
    const tiles = page.locator('.hk-tile:visible');
    assert.equal(await tiles.count(), 14);
    const crossings = await tiles.evaluateAll(nodes => nodes.flatMap((tile, i) => {
      const range = document.createRange();
      range.selectNodeContents(tile);
      const face = range.getBoundingClientRect();
      const box = tile.getBoundingClientRect();
      return face.width > 0 && face.left >= box.left - 1 && face.right <= box.right + 1 &&
        face.top >= box.top - 1 && face.bottom <= box.bottom + 1 ? [] : [i];
    }));
    assert.deepEqual(crossings, [], prefix);
  }
});
