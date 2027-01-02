// Pages stay navigable without JS. Enhance links with local dialogs and a game picker.
const games = ['xiangqi', 'go', 'gomoku', 'checkers', 'chess', 'junqi']
const art = '/assets/home/'
const time = value => '0:' + String(Math.round(value)).padStart(2, '0')
const demos = {
  nearby: { duration: 18, starts: [0, 3.95, 7.96, 11.15, 15.1], stills: [3.25, 7.32, 10.59, 14.16, 16.85] },
  vision: { duration: 12, starts: [0, 1.89, 4.73, 6.49, 8.56], stills: [.7, 4.32, 5.94, 8.02, 11.46] }
}
const stamp = s => '00:00:' + s.toFixed(3).padStart(6, '0')

export function captions(t, film) {
  const { starts, duration } = demos[film]
  return 'WEBVTT\n\n' + t.home[film].shots.map(([, , text], i) =>
    `${stamp(starts[i])} --> ${stamp(starts[i+1] ?? duration)}\n${text}\n`
  ).join('\n')
}

function filmLink(t, film, text, poster = false) {
  const url = art + t.lang + '-' + film
  const marker = '<span class="play" aria-hidden="true">▶</span>'
  const label = `${text} <small>${time(demos[film].duration)}</small>`
  return `<a class="${poster ? 'poster' : 'watch'}" href="${url}.mp4" data-panel="${film}">
    ${poster ? `<img src="${url}.webp" width="1280" height="720" loading="lazy" alt="${text}">` : ''}
    ${marker}${poster ? '' : label}</a>`
}

function dialog(t, id, title, body, style = '') {
  return `<dialog id="${id}" class="${style}" aria-labelledby="${id}-title">
    <div class="dialog-bar"><h2 id="${id}-title">${title}</h2>
      <button type="button" autofocus data-close aria-label="${t.home.close}">×</button>
    </div>
    ${body}
  </dialog>`
}

function player(t, film) {
  const { starts, stills } = demos[film]
  const { title, shots, note } = t.home[film]
  const url = art + t.lang + '-' + film
  const chapters = shots.map(([name], i) => `<button type="button" data-start="${starts[i]}" data-still="${stills[i]}">
    <small>${time(starts[i])}</small>${name}</button>`).join('')
  const transcript = shots.map(([, action, words], i) => `<li><small>${time(starts[i])}</small>
    <span><span class="description">${action}</span> ${words}</span></li>`).join('')
  return dialog(t, film, title, `<video playsinline controls preload="none" aria-label="${title}"
      aria-describedby="${film}-description" data-url="${url}.mp4" data-poster="${url}.webp">
      <track kind="captions" srclang="${t.lang}" label="${t.language}" src="${url}.vtt">
    </video>
    <div class="chapters" role="group" aria-label="${t.home.chapters}">${chapters}</div>
    <p id="${film}-description" role="status" aria-atomic="true">${shots[0][1]}</p>
    <details><summary>${t.home.transcript}</summary><ol>${transcript}</ol></details>
    <p class="note">${note}</p>`, 'film')
}

export function home(t, route, boards) {
  const h = t.home
  const rules = route(t.lang, 'rules')
  const help = route(t.lang, 'support')
  const get = `<a class="get-app" href="#availability" data-panel="get">
    <svg width="20" height="20" viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2">
      <path d="M12 2v13m-6-6 6 6 6-6M3 15v6h18v-6"/></svg>${h.get}</a>`
  const choices = games.map(key => {
    const [name, goal] = t.boards[boards.indexOf(key)]
    const [short, headline, detail] = h.games[key]
    return { key, name, goal, short, headline, detail }
  })
  const tiles = choices.map(({key, name}) =>
    `<a href="${rules}#${key}"><img loading="lazy" src="${art + key}.webp" alt="" width="654" height="518">${name} →</a>`
  ).join('')
  return `<section class="hero">
    <div class="wrap">
      <div class="copy">
        <p class="eyebrow">${h.kicker}</p>
        <h1>${t.tagline.join(t.lang.startsWith('zh') ? '' : ' ')}</h1>
        <p>${h.lead.join('<br>')}</p>
        <div class="actions">${get}${filmLink(t, 'nearby', h.watch)}</div>
      </div>
      <figure class="devices">
        <div class="tablet"><img width="880" height="1173" src="${art + t.lang}-ipad.webp" fetchpriority="high" alt="${h.tablet}"></div>
        <div class="phone"><img width="640" height="1391" src="${art + t.lang}-iphone.webp" fetchpriority="high" alt="${h.phone}"></div>
        <figcaption>${h.sides}</figcaption>
      </figure>
    </div>
  </section>
  <section class="wrap steps" id="nearby-steps">
    <p class="eyebrow">${h.nearby.title}</p>
    <h2>${h.nearTitle}</h2>
    <ol>${h.steps.map(([step, text])=>`<li><h3>${step}</h3><p>${text}</p></li>`).join('')}</ol>
    <div class="step-links">${filmLink(t, 'nearby', h.nearby.watch)}<a href="${help}#nearby">${t.help} →</a></div>
  </section>
  <section class="collection" id="games">
    <div class="wrap">
      <p class="eyebrow">${h.choose}</p>
      <div class="choices" role="group" aria-label="${t.games}">
        ${choices.map(({key,short})=>`<a href="${rules}#${key}" data-game="${key}">${short}</a>`).join('')}
      </div>
      <div class="sets" aria-live="polite">
      ${choices.map(({key, name, goal, headline, detail},i)=>`<article id="set-${key}"${i?' hidden':''}>
        <figure><img src="${art + key}.webp" loading="lazy" width="654" height="518" alt="${name}"><figcaption>0${i+1} / 06</figcaption></figure>
        <div>
          <h2>${headline}</h2><p>${detail}</p>
          <details><summary>${h.how.replace('%',name)}</summary>
            <p>${goal}</p><a href="${rules}#${key}">${t.guide} →</a>
          </details>
        </div>
      </article>`).join('')}
      </div>
    </div>
  </section>
  <section class="spatial" id="spatial">
    <div class="wrap">
      ${filmLink(t, 'vision', h.vision.watch, true)}
      <div>
        <p class="eyebrow">Apple Vision Pro</p>
        <h2>${h.spaceTitle}</h2><p>${h.space}</p>
        ${filmLink(t, 'vision', h.vision.watch)}
      </div>
    </div>
  </section>
  <section class="practice"><div class="wrap">
    <div><p class="eyebrow">${h.practice}</p><h2>${h.solo}</h2></div>
    <p>${h.allowance}</p>
  </div></section>
  <section class="wrap pricing" id="availability">
    <h2 class="eyebrow">${h.start}</h2>
    <div><h3>${h.free}</h3><p>${h.join}</p></div>
    <div><h3>${h.price}</h3><p>${h.unlock}</p></div>
    <div class="actions">${get}<a href="${help}">${t.nav[2]} →</a></div>
    <p class="fallback">${h.available}</p>
  </section>
  ${dialog(t,'guide',t.games,`<div class="guide-grid">${tiles}</div><a href="${rules}">${t.guide} →</a>`)}
  ${dialog(t,'get',h.get,`<img width="80" height="80" src="/assets/icon.png" alt="">
    <h3>${t.name}</h3><p>iPhone · iPad · Apple Vision Pro</p><p>${h.available}</p><a href="${help}">${t.nav[2]} →</a>`)}
  ${player(t,'nearby')}
  ${player(t,'vision')}`
}
