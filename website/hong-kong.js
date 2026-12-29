(() => {
  const lesson = document.getElementById('three-faan');
  const controls = lesson.querySelector('.hk-controls');
  const print = lesson.querySelector('.hk-print');

  function showHand() {
    const tile = controls.querySelector('[name=tile]:checked').value;
    const method = controls.querySelector('[name=method]:checked').value;
    for (const final of lesson.querySelectorAll('[data-face]')) {
      final.classList.toggle('hk-picked', final.dataset.face === tile);
    }
    for (const outcome of lesson.querySelectorAll('[data-case]')) {
      outcome.hidden = outcome.dataset.case !== tile + '-' + method;
    }
  }

  controls.addEventListener('change', showHand);
  window.addEventListener('pageshow', showHand);
  showHand();
  controls.hidden = false;

  // Keep the browser's normal Print command available for the full article.
  print.addEventListener('click', () => {
    document.body.classList.add('hk-sheet');
    window.print();
  });
  window.addEventListener('afterprint', () => document.body.classList.remove('hk-sheet'));
  print.hidden = false;
})();
