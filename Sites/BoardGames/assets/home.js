// Keep real links for browsers without scripting or modal dialogs.
const choices = document.querySelector('.choices')
const games = [...choices.querySelectorAll('[data-game]')].map(link => {
  const button = document.createElement('button')
  button.type = 'button'
  button.textContent = link.textContent
  const panel = document.getElementById('set-' + link.dataset.game)
  button.setAttribute('aria-controls', panel.id)
  button.setAttribute('aria-pressed', String(!panel.hidden))
  link.replaceWith(button)
  return { button, panel }
})
for (const game of games) {
  game.button.addEventListener('click', () => {
    for (const { button, panel } of games) {
      button.setAttribute('aria-pressed', String(game.button === button))
      panel.hidden = game.panel !== panel
      if (panel.hidden) panel.querySelector('details').open = false
    }
  })
}

function prepareFilm(dialog) {
  const video = dialog.querySelector('video')
  const buttons = [...dialog.querySelectorAll('[data-start]')]
  const descriptions = dialog.querySelectorAll('li .description')
  const active = dialog.querySelector('[role=status]')
  let last
  function sync() {
    const chapter = buttons.filter(button => Number(button.dataset.start) <= video.currentTime).pop()
    if (!chapter || last === chapter) return
    last?.removeAttribute('aria-current')
    chapter.setAttribute('aria-current', 'true')
    active.textContent = descriptions[buttons.indexOf(chapter)].textContent
    last = chapter
  }
  for (const event of ['seeking', 'seeked', 'loadedmetadata', 'timeupdate']) {
    video.addEventListener(event, sync)
  }
  for (const button of buttons) {
    button.addEventListener('click', () => {
      // When paused, show the completed move rather than its opening frame.
      dialog.scrollTop = 0
      video.currentTime = Number(video.paused ? button.dataset.still : button.dataset.start)
      sync()
    })
  }
  return () => {
    if (!video.hasAttribute('src') || video.error) {
      video.poster = video.dataset.poster
      video.src = video.dataset.url
    }
    video.currentTime = 0
    sync()
    // Native controls remain available if playback requires a second gesture.
    video.play().catch(() => {})
  }
}

if (typeof HTMLDialogElement !== 'undefined' && HTMLDialogElement.prototype.showModal) {
  document.documentElement.classList.add('has-dialogs')
  for (const dialog of document.querySelectorAll('dialog')) {
    const video = dialog.querySelector('video')
    const start = video && prepareFilm(dialog)
    const triggers = document.querySelectorAll('[data-panel="' + dialog.id + '"]')
    let origin
    for (const link of triggers) {
      link.setAttribute('aria-haspopup', 'dialog')
      link.addEventListener('click', event => {
        if (event.metaKey || event.altKey || event.shiftKey || event.ctrlKey) return
        event.preventDefault()
        origin = { link, y: window.scrollY }
        dialog.showModal()
        dialog.scrollTop = 0
        start?.()
      })
    }
    dialog.querySelector('[data-close]').addEventListener('click', () => dialog.close())
    dialog.addEventListener('click', event => {
      if (event.target !== dialog) return
      const box = dialog.getBoundingClientRect()
      if (event.clientX < box.left || event.clientX > box.right ||
          event.clientY < box.top || event.clientY > box.bottom) dialog.close()
    })
    dialog.addEventListener('close', () => {
      video?.pause()
      for (const details of dialog.querySelectorAll('details')) details.open = false
      origin.link.focus({ preventScroll: true })
      window.scrollTo(0, origin.y)
    })
  }
}
