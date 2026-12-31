import assert from 'node:assert/strict'
import { readFileSync, existsSync } from 'node:fs'

// Fail the static build on any missing language, route, asset or in-page target.
export function verify(origin, paths, email) {
  const pages = new Map(paths.map(path => [path, readFileSync('public'+path+'index.html', 'utf8')]))
  const languages = new Map([['zh-Hans',''], ['zh-Hant','zh-hant/'], ['en','en/'], ['es','es/']])
  const roomLabels = {
    'zh-Hans': ['创建房间', '加入房间', '开始对弈', '选择棋手', '更换游戏', '结束原房间并新建', '恢复购买'],
    'zh-Hant': ['建立房間', '加入房間', '開始對弈', '選擇棋手', '更換遊戲', '結束原房間並新建', '回復購買項目'],
    en: ['Create Room', 'Join Room', 'Start Game', 'Choose Players', 'Change Game', 'End Room and Create New', 'Restore Purchases'],
    es: ['Crear sala', 'Unirse a una sala', 'Empezar partida', 'Elegir jugadores', 'Cambiar de juego', 'Cerrar sala y crear otra', 'Restaurar compras']
  }
  const dailyLimit = {
    'zh-Hans': '新开五局', 'zh-Hant': '新開五局', en: 'five free computer games', es: 'cinco partidas al día'
  }
  const practice = {
    'zh-Hans': ['五档难度', '专家', '终极'],
    'zh-Hant': ['五種難度', '專家', '終極'],
    en: ['five levels', 'Expert', 'Ultimate'],
    es: ['cinco niveles', 'Experto', 'Supremo']
  }
  const sitemap = readFileSync('public/sitemap.xml', 'utf8')
  assert.equal(pages.size, 16)
  let links = 0
  for (const name of ['site.css', 'home.css']) {
    const stylesheet = '/assets/' + name
    const css = readFileSync('public' + stylesheet, 'utf8')
    for (const [, ref] of css.matchAll(/url\(\s*["']?([^"')\s]+)["']?\s*\)/g)) {
      const url = new URL(ref, origin + stylesheet)
      assert.equal(url.origin, origin)
      assert(existsSync('public' + url.pathname), ref)
      links++
    }
  }
  for (const [lang, locale] of languages) {
    for (const section of ['', 'rules/', 'support/', 'privacy/']) {
      const path = '/' + section + locale
      const html = pages.get(path)
      assert(html?.includes('<html lang="'+lang+'">'), path)
      assert(html.includes('rel="canonical" href="'+origin+path+'"'), path)
      assert(sitemap.includes('<loc>'+origin+path+'</loc>'), path)
      assert.equal(html.match(/<h1>/g)?.length, 1)
      assert.doesNotMatch(html, /\b(undefined|null|TODO)\b|\son\w+=/)
      assert.deepEqual(html.match(/<script\b[^>]*>/g) ?? [], section ? [] : ['<script src="/assets/home.js" defer>'])
      for (const [l, suffix] of languages) {
        const target = '/' + section + suffix
        assert(html.includes('rel="alternate" hreflang="'+l+'" href="'+origin+target+'"'))
        assert(html.includes('lang="'+l+'" hreflang="'+l+'" href="'+target+'"'))
      }
      if (section==='rules/') {
        for (const game of ['gomoku','go','xiangqi','checkers','junqi','chess'])
          assert(html.includes('src="/assets/'+game+'.svg"'))
      }
      if (!section) {
        assert(html.includes(dailyLimit[lang]), path+' missing free practice allowance')
        assert(html.includes(practice[lang][0]), path+' missing practice level count')
        for (const game of ['gomoku','go','xiangqi','checkers','junqi','chess']) {
          assert(html.includes('src="/assets/home/'+game+'.webp"'))
          assert(html.includes('data-game="'+game+'"'))
          assert(html.includes('href="/rules/'+locale+'#'+game+'"'))
        }
        for (const device of ['ipad','iphone']) {
          assert(html.includes('src="/assets/home/'+lang+'-'+device+'.webp"'))
        }
        assert.equal(html.match(/<video playsinline controls preload="none"/g)?.length, 2)
        for (const film of ['nearby', 'vision']) {
          const base = '/assets/home/'+lang+'-'+film
          assert(html.includes('data-url="'+base+'.mp4"'))
          assert(html.includes('data-poster="'+base+'.webp"'))
          assert(html.includes('srclang="'+lang+'"'))
          assert(html.includes('src="'+base+'.vtt"'))
          const vtt = readFileSync('public'+base+'.vtt', 'utf8')
          assert(vtt.startsWith('WEBVTT\n\n'))
          assert.equal(vtt.match(/ --> /g)?.length, 5)
          assert(vtt.includes(' --> 00:00:'+(film==='nearby'?'18':'12')+'.000'))
          const video = readFileSync('public'+base+'.mp4')
          assert.equal(video.toString('ascii', 4, 8), 'ftyp')
          assert(video.indexOf('moov') > 0 && video.indexOf('moov') < video.indexOf('mdat'))
        }
        for (const [,id] of html.matchAll(/data-panel="([^"]+)"/g)) {
          assert(html.includes('<dialog id="'+id+'"'))
        }
      }
      if (section==='rules/') {
        assert.equal(html.match(/<figcaption>/g)?.length, 6)
        const intro = html.split('<main id="main"')[1].split('<div class="jump">')[0]
        const go = html.split('<section id="go"')[1].split('</section>')[0]
        for (const level of practice[lang].slice(1)) {
          assert(intro.includes(level), path+' missing '+level)
          assert(go.includes(level), path+' missing Go pass guidance for '+level)
        }
      }
      if (section==='support/') {
        assert.equal(html.match(/<details><summary>/g)?.length, 9)
        const nearby = html.split('id="nearby">')[1].split('</ol>')[0]
        assert.match(nearby, /Apple Vision Pro.*iPhone.*iPad/)
        assert.match(nearby.split('</li>')[1], /iPhone.*iPad.*(QR|扫码)/)
        for (const label of roomLabels[lang]) assert(html.includes(label), path+' missing '+label)
      }
      if (section==='privacy/') assert(html.includes(lang.startsWith('zh') ? '五子棋' : 'Gomoku'), path)
      if (!section || section==='support/') {
        assert.match(html, /4[.,]99/)
        assert.match(html, /\b14\b/)
        assert.doesNotMatch(html, /0[.,]99/)
      }
      if (section==='support/' || section==='privacy/')
        assert(html.includes('href="mailto:'+email+'?subject=Board%20Games'))
      const ids = [...html.matchAll(/\sid="([^"]+)"/g)].map(m => m[1])
      assert.equal(new Set(ids).size, ids.length)
      for (const [, href] of html.matchAll(/\s(?:href|src|data-poster|data-url)="([^"]+)"/g)) {
        links++
        const u = new URL(href, origin+path)
        if (u.protocol==='mailto:') {
          assert.equal(u.pathname, email)
        } else if (u.origin!==origin) {
          assert.match(href, /^https:\/\/jenny\.media\/(en|tw|zh)\/apps\/$/)
        } else if (u.pathname.startsWith('/assets/')) {
          assert(existsSync('public'+u.pathname), href)
        } else {
          assert(pages.has(u.pathname), href)
          if (u.hash) assert(pages.get(u.pathname).includes('id="'+u.hash.slice(1)+'"'), href)
        }
      }
    }
  }
  console.log('Verified', pages.size, 'pages in', languages.size, 'languages and', links, 'references.')
}
