# 同桌棋院 · Board Games site

This Vercel project serves [board.jenny.media](https://board.jenny.media/).
Use `Sites/BoardGames` as the project root, the Other framework preset and
the build settings in `vercel.json`. The site is self-contained, needs no
install or secrets and publishes only `public/`.

Run `node build.mjs` from this directory. Node builds and checks all
16 pages, local links, language alternates, targets, illustration references,
localized media, prices, contact links and sitemap entries. An error
stops the build. For a local preview, run
`python3 -m http.server 8000 --bind 127.0.0.1 --directory public`.
Change the source files and rebuild to update the generated pages.

| Language | Home | Rules | Help | Privacy |
| --- | --- | --- | --- | --- |
| 简体中文 | `/` | `/rules/` | `/support/` | `/privacy/` |
| 繁體中文 | `/zh-hant/` | `/rules/zh-hant/` | `/support/zh-hant/` | `/privacy/zh-hant/` |
| English | `/en/` | `/rules/en/` | `/support/en/` | `/privacy/en/` |
| Español | `/es/` | `/rules/es/` | `/support/es/` | `/privacy/es/` |

- Edit one file per language in `copy/`. Keep the support and privacy
  paths synchronized with the app’s `BoardWebsite` enum. The Spanish
  footer identifies the English Jenny Media catalog as its destination.
- The home page uses `home.mjs` with copy from each locale. Keep the
  availability dialog until the public App Store listing is accessible.
  Replace both Get the app links with the verified listing URL at launch.
- `assets/home.js` enhances direct rules and movie links with a picker and
  native dialogs. The CSP permits same-origin media and scripts. No remote
  player, tracking or inline handler is required. Test all six games, modal
  focus, scroll restoration and direct links with scripts disabled.
- Both demos use native simulator recordings from Board Games at
  `f0afa9b` with fictional players and test automation. Preserve the
  capture notes in each language. Titles, device frames and move sounds
  from the app are added in the edit. The hero stills are separate.
- Nearby uses an iPhone 18 Pro and iPad Pro 13-inch on iOS/iPadOS 27.3.
  Record each seat separately with the same sequence in an unadvertised
  local test room. Check that both clients receive each move and keep the
  same room ID when switching games. Align recordings on the four Xiangqi
  moves and two Chinese Checkers jumps. The pairing demonstrates the two
  perspectives and cannot be used to measure network latency.
- Spatial play uses one continuous visionOS 27.0 simulator take per language.
  Start Xiangqi practice in Window Board, enter Free Board, advance the
  center soldier, wait for the computer and return to the window. Both
  switches play at their original speed. Trim only idle time between actions.
- Serve only final web assets from `assets/home/`. Each language has two
  H.264/AAC MP4s (1600 × 900, 60 fps, fast start), WebP posters and a pair
  of device images. Publishing does not require a video encoder. To replace
  a film, update its MP4 and matching poster in all four locales, adjust
  chapter starts and paused frames in `home.mjs`, and review each locale’s
  five scene descriptions and caption cues. The build generates UTF-8
  WebVTT. Check both Vision Pro moves (about 6.7 and 7.7 seconds) and both
  transitions (2–4 and 9–11 seconds). Confirm no MP4 transfers before
  playback on a fresh visit.
- The six instructional SVG drawings are defined in `scenes.mjs` and
  described in localized captions. Check rules against `Games/Board` and
  pricing against the Board Games catalog whenever they change.
- Before publishing, check the contact address in `build.mjs`, review
  data practices against the release build and deployed services, and
  test language switching, FAQ expansion and links on a phone and tablet.
