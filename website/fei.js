// Checklist progress is local to this page, including restored form state.
(() => {
  const kit = document.querySelector('.kl-kit');
  const status = kit.querySelector('output');
  function countTiles() {
    const count = Array.from(kit.querySelectorAll('input:checked'))
      .reduce((sum, box) => sum + Number(box.value), 0);
    status.querySelector('b').textContent = count + ' / 84';
    status.querySelector('span').textContent = count === 84 ? status.dataset.ready : '';
    status.hidden = false;
  }
  kit.addEventListener('change', countTiles);
  window.addEventListener('pageshow', countTiles);
  countTiles();
})();
