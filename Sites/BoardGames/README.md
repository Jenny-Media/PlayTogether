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
- The four `board-home-*` captures are source material for the Nearby
  films (room-first iPhone 17e, iOS 27.3, Dec 25, 2026). The hero and
  Nearby films pair localized iPhone and iPad Xiangqi fixtures from opposite
  seats. Names are fictional. The cases illustrate changing games. Spanish
  shares one site and uses the Spain screenshot set.
- The spatial film is a 3D illustration based on visionOS 80 simulator
  references. It uses one board throughout, the app’s Xiangqi ink, disk and
  wood artwork, a 50° free view, and the app’s own sound effects.
  It is not a live headset recording. Keep this clear in the player.
- Serve only final web assets from `assets/home/`. Each language has two
  H.264/AAC MP4s (1600 × 900, 60 fps, fast start), WebP posters and a pair
  of device images. Publishing does not require a video encoder. To replace
  a film, update its MP4 and matching poster in all four locales, adjust
  chapter starts and paused frames in `home.mjs`, and review each locale’s
  five scene descriptions and caption cues. The build generates UTF-8
  WebVTT. Check both moves (5.70 s and 7.45 s) and the return to window mode
  (9–11 s). Confirm no MP4 transfers before playback on a fresh visit.
- The six instructional SVG drawings are defined in `scenes.mjs` and
  described in localized captions. Check rules against `Games/Board` and
  pricing against the Board Games catalog whenever they change.
- Before publishing, check the contact address in `build.mjs`, review
  data practices against the release build and deployed services, and
  test language switching, FAQ expansion and links on a phone and tablet.
