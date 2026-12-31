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
