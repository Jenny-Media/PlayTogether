// Keep native playback available without JavaScript and after the first play.
const player = document.querySelector('.player');
const video = player.querySelector('video');
const play = player.querySelector('button');

play.hidden = false;
function useControls() {
  play.hidden = true;
  if (document.activeElement === play) video.focus();
}
video.addEventListener('play', useControls);
function startPlayback() {
  video.play().catch(useControls);
}
play.addEventListener('click', startPlayback);
document.querySelector('.watch').addEventListener('click', event => {
  if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
  startPlayback();
});

// WebKit can report playing before video time advances on a slow connection.
const loading = document.querySelector('.loading');
let loadingTimer;
function hideLoading() {
  clearTimeout(loadingTimer);
  loading.hidden = true;
}
function waitForFrame() {
  hideLoading();
  loadingTimer = setTimeout(() => {
    if (!video.paused && !video.error) loading.hidden = false;
  }, 400);
}
for (const event of ['play', 'waiting']) video.addEventListener(event, waitForFrame);
for (const event of ['timeupdate', 'error', 'ended', 'pause', 'abort', 'emptied']) video.addEventListener(event, hideLoading);

// Warm just the two choices of a lesson as it approaches the viewport.
// The radios, captions and full-size links still work without scripts.
const lessons = document.querySelector('#lessons');
if (lessons) {
  const near = 'IntersectionObserver' in window ? new IntersectionObserver(entries => {
    for (const { target, isIntersecting } of entries) {
      if (!isIntersecting) continue;
      near.unobserve(target);
      for (const img of target.querySelectorAll('img')) img.loading = 'eager';
    }
  }, { rootMargin: '300px 0px' }) : null;

  for (const group of lessons.querySelectorAll('.comparison')) {
    for (const img of group.querySelectorAll('.shot img')) {
      const status = document.createElement('span');
      status.className = 'preview-status';
      status.textContent = lessons.dataset.loading;
      img.after(status);
      function updateStatus() {
        if (!img.complete) return;
        if (img.naturalWidth) status.remove();
        else status.textContent = lessons.dataset.unavailable;
      }
      img.addEventListener('load', updateStatus);
      img.addEventListener('error', updateStatus);
      updateStatus();
    }
    near?.observe(group);
  }
}
