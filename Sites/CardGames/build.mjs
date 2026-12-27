import {strict as assert} from 'node:assert'
import {readFileSync,writeFileSync,mkdirSync,cpSync,existsSync} from 'node:fs'
import {fileURLToPath} from 'node:url'
process.chdir(fileURLToPath(new URL('.',import.meta.url)))
const domain='https://cards.jenny.media', email='cardgame@jenny.media'
const copy=name=>JSON.parse(readFileSync('copy/'+name+'.json'))
const locales=['zh-Hans','zh-Hant','en','es'].map(lang=>({...copy(lang),games:copy(lang+'-rules')}))
const pages=['','rules','support','privacy']
const route=(lang,page='')=>'/'+(page?page+'/':'')+(lang==='zh-Hans'?'':lang.toLowerCase()+'/')
const esc=s=>s.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;')
const signs=['♠','♥','♣','♦']
const arrow='<span aria-hidden="true">↗</span>'
const suit=i=>`<span class="suit s${i%4}" aria-hidden="true">${signs[i%4]}&#xfe0e;</span>`
const paragraphs=lines=>lines.map(v=>`<p>${esc(v)}</p>`).join('')
const mail=`<a class="mail" href="mailto:${email}">${email} ${arrow}</a>`
const sample=['3♦ 3♣ 3♥','J♣ J♥ J♠ J♦','3♠ 4♥ 5♦ 6♣ 7♥','2♥ 2♠','A♦ A♥ A♣','8♣ 8♣ 9♣ 9♣','K♠ K♦','5♦ 10♦ K♦','10♥ 10♦','Q♣ Q♠ Q♦']
function hand(i){
  return '<span aria-hidden="true" class="hand">'+sample[i].split(' ').map(v=>
    `<b class="${/♥|♦/.test(v)?'red':''}">${v.slice(0,-1)}<i>${v.slice(-1)}&#xfe0e;</i></b>`).join('')+'</span>'
}
function gameLinks(c,compact=false){
  return `<div class="games ${compact?'compact':''}">${c.games.map((g,i)=>
    `<a href="${route(c.lang,'rules')}#${g.id}">${compact?'':hand(i)}<strong>${esc(g.name)}</strong><small>${g.seats} ${c.players} ${arrow}</small></a>`).join('')}</div>`
}
function home(c){
  return `<section class="hero felt"><div class="wrap split">
  <div class="lead"><p class="eyebrow"><i></i> ${c.platform}</p>
  <h1>${c.title[0]}<br><em>${c.title[1]}</em></h1>
  <p>${c.intro}</p><div class="go"><a class="cta" href="#games">${c.featured} <span aria-hidden="true">↓</span></a>
  <a class="textLink" href="#play">${c.start}</a></div></div>
  <div class="art" aria-hidden="true"><img src="/assets/hand.svg" alt="" fetchpriority="high" width="720" height="600"></div>
  </div></section>
  <section id="games" class="wrap section"><div class="apart"><h2>${c.choose}</h2><a class="textLink" href="${route(c.lang,'rules')}">${c.all} ${arrow}</a></div>${gameLinks(c)}
  <p class="fine">${c.points}</p></section>
  <section id="play"><div class="wrap demo">
  <div class="shot"><img src="/assets/${c.lang}.webp" alt="${esc(c.screen)}" width="1170" height="2532" loading="lazy"></div>
  <div><h2>${c.play}</h2><ol>${c.steps.map(([title,body])=>`<li><h3>${title}</h3><p>${body}</p></li>`).join('')}</ol>
  <a class="textLink" href="${route(c.lang,'support')}">${c.support} ${arrow}</a></div></div></section>
  <section class="wrap section" id="pricing"><h2>${c.price}</h2><div class="plans">${[[c.free,c.limited],[c.paid,c.unlimited]].map(([h,p],i)=>`<div><h3>${suit(i)} ${h}</h3><p>${p}</p></div>`).join('')}</div><p class="fine">${c.online}</p></section>`
}
function guide(c){
  return `${gameLinks(c,true)}<p class="fine">${c.points}</p>
  ${c.games.map((g,i)=>`<article id="${g.id}"><div class="apart"><h2>${hand(i)} ${g.name}</h2><a href="#main" aria-label="${c.all}">↑</a></div>
  <b>${g.seats} ${c.players}</b>${paragraphs(g.play)}
  <div class="rules">${g.switches.map(([name,custom,standard])=>`<h3>${esc(name)}</h3>
  <p><b>${c.normal}</b> ${esc(standard)}</p><p><b>${c.variant}</b> ${esc(custom)}</p>`).join('')}</div></article>`).join('')}`
}
function wifiNote(c,formatted=false){
  const [keepOn,together]=c.wifi
  const gap=c.lang.startsWith('zh')?'':' '
  return formatted?esc(keepOn)+gap+'<strong>'+esc(together)+'</strong>':c.wifi.join(gap)
}
function inner(c,page,title,intro){
  let content=page==='rules'?guide(c):page==='support'?
    `${c.faq.map(([q,a])=>`<details class="question"><summary>${esc(q)}</summary><p>${esc(a)}</p></details>`).join('')}<h2>${c.contact}</h2><p>${c.emailHelp}</p>${mail}`:
    `<small>${c.date}</small>${c.privacy.map(([h,p])=>`<h2>${h}</h2><p>${esc(p)}</p>`).join('')}${mail}`
  return `<div class="felt pageTop"><div class="wrap"><p class="eyebrow">${suit(pages.indexOf(page))} ${c.name}</p>
    <h1>${title}</h1>
    ${page==='support'?'<p>'+wifiNote(c,true)+'</p><p>'+esc(c.online)+'</p>':'<p>'+intro+'</p>'}</div></div>
    <div class="wrap prose ${page}">${content}</div>`
}
function html(c,page){
  const title=['',c.rules,c.support,c.policy][pages.indexOf(page)]
  const intro=[c.intro,c.how,wifiNote(c),c.privacyIntro][pages.indexOf(page)]
  const docTitle=c.name+' · '+(title||c.title.join(' '))
  const path=p=>route(c.lang,p)
  const navlink=(p,label)=>`<a href="${path(p)}"${page===p?' aria-current="page"':''}>${label}</a>`
  return `<!doctype html>
<html lang="${c.lang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${esc(docTitle)}</title><meta name="description" content="${esc(intro)}"><meta name="theme-color" content="#073f36">
<link rel="canonical" href="${domain+path(page)}">
${locales.map(l=>`<link rel="alternate" hreflang="${l.lang}" href="${domain+route(l.lang,page)}">`).join('\n')}
<link rel="alternate" hreflang="x-default" href="${domain+route('zh-Hans',page)}">
<link rel="icon" href="/assets/icon.webp"><link rel="stylesheet" href="/assets/site.css"></head>
<body><a href="#main" class="skip">${c.skip}</a><header><div class="wrap">
<a class="brand" href="${path()}"><img src="/assets/icon.webp" width="42" height="42" alt="">${c.name}</a>
<nav>${navlink('rules',c.nav[1])}<a href="${path()}#pricing">${c.price}</a>${navlink('support',c.nav[2])}</nav>
<details class="language"><summary aria-label="${c.languageLabel} · ${c.language}"><svg aria-hidden="true" viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="1.6"><circle cx="12" cy="12" r="10"/><ellipse cx="12" cy="12" rx="4.5" ry="10"/><path d="M2 12h20"/></svg>${c.language}</summary>
<div>${locales.filter(l=>l.lang!==c.lang).map(l=>`<a lang="${l.lang}" hreflang="${l.lang}" href="${route(l.lang,page)}">${l.language}</a>`).join('')}</div></details>
</div></header>
<main id="main">${page?inner(c,page,title,intro):home(c)}</main>
<footer><div class="wrap"><strong>${suit(2)} ${c.name}</strong>
<nav>${pages.map((p,i)=>navlink(p,c.nav[i])).join('')}</nav>${mail}<small>© 2026 Jenny Media LLC</small></div></footer>
</body></html>`
}
mkdirSync('public',{recursive:true})
cpSync('assets','public/assets',{recursive:true})
writeFileSync("public/assets/hand.svg",(await import("./illustration.mjs")).default)
const files=new Map()
// A standalone deployment has only the snapshots, not the Swift sources.
// Reject truncated rules even if the games and their switches still exist.
const playCounts = {
  'big-two':6, landlord:4, runFast:5, guandan:6, thirteen:3,
  tractor:7, shangyou:4, fiftyK:5, redTen:4, goldenFlower:3
}
for(const c of locales){
  assert.deepEqual(c.games.map(g=>g.id),Object.keys(playCounts),c.lang+' game order')
  for(const game of c.games){
    const label=c.lang+' '+game.id+' rules'
    assert.equal(game.play.length,playCounts[game.id],label)
    assert(game.play.every(text=>text.trim()),label)
    assert.equal(new Set(game.play).size,game.play.length,label)
  }
  assert.equal(c.games.reduce((n,g)=>n+g.switches.length,0),11)
  for(const page of pages){
    const url=route(c.lang,page), text=html(c,page)
    assert(!files.has(url) && !text.includes('undefined') && text.includes('mailto:'+email))
    files.set(url,text)
    mkdirSync('public'+url,{recursive:true})
    writeFileSync('public'+url+'index.html',text)
  }
}
for(const [url,text] of files){
  for(const [,link] of text.matchAll(/(?:href|src)="([^"]+)"/g)){
    if(link==='mailto:'+email) continue
    const [p,hash]=link.replace(domain,'').split('#')
    if(p.startsWith('/assets/'))assert(existsSync('public'+p),p)
    else{
      assert(files.has(p||url),link)
      if(hash)assert(files.get(p||url).includes('id="'+hash+'"'),link)
    }
  }
}
writeFileSync('public/sitemap.xml','<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">'+[...files.keys()].map(p=>'<url><loc>'+domain+p+'</loc></url>').join('\n')+'</urlset>')
writeFileSync('public/robots.txt','User-agent: *\nAllow: /\nSitemap: '+domain+'/sitemap.xml\n')
console.log('Verified '+files.size+' pages, local assets, game rules, language links and contact links.')
