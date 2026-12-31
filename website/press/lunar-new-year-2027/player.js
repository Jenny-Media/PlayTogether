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
play.addEventListener('click', () => {
  video.play().catch(useControls);
});
