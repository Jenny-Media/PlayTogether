# 同桌纸牌 · Card Games

[Cards](https://cards.jenny.media/) is a standalone site in Vercel project
`jenny-card-games`. The first deployment was manual. A push to the
PlayTogether repository does not update this site.

## Build and check

Run these commands from `Sites/CardGames` with Node 22 or later.

```sh
node sync-rules.mjs --check
node build.mjs
python3 -m http.server 8764 --bind 127.0.0.1 --directory public
```

The static build has no dependencies or secrets. Only `public/` is served.
The repository check also compares the restore and price retry instructions
with the localized app labels. Restore is in Settings for all players.
The builder checks the language routes, fragments, local assets, contact
links, game order, rule paragraph counts and custom rule switches for each language.
It writes the sitemap and crawler instructions alongside the pages.

| Language | Home | Rules | Support | Privacy |
| --- | --- | --- | --- | --- |
| 简体中文 | `/` | `/rules/` | `/support/` | `/privacy/` |
| 繁體中文 | `/zh-hant/` | `/rules/zh-hant/` | `/support/zh-hant/` | `/privacy/zh-hant/` |
| English | `/en/` | `/rules/en/` | `/support/en/` | `/privacy/en/` |
| Español | `/es/` | `/rules/es/` | `/support/es/` | `/privacy/es/` |

## Updating content

- Edit `copy/<locale>.json`. The two Spanish storefronts share one site.
  Keep app navigation labels and URLs consistent with `CardHome.swift`.
  The public feedback address is `cardgame@jenny.media`.
- When game rules change, run `node sync-rules.mjs` in the repository,
  inspect the resulting `copy/*-rules.json` changes and check seat counts
  against the game models. The exporter reads the Swift catalog, variants,
  the additional instructions in CardHome.swift (CardRules) and translations.
  It checks that each extra paragraph has a unique match. When changing
  these sections, review the mappings in sync-rules.mjs and the expected
  paragraph counts in build.mjs. Generated snapshots let Vercel build from
  this folder alone. The seat ranges and illustrative hands are maintained manually.
- The icon comes from Card Games' app icon. The four WebP home images are
  full-resolution encodings of the iPhone 17e simulator captures from
  `CardFlowTests/testRulesAndFreeJoining` and `testLocalizedHome` on
  December 28, 2026. Use fictional data and check for private information.
  The decorative playing cards in `illustration.mjs` are separate artwork.
- Keep the upcoming release text until the App Store listing is available.
  Recheck the privacy text when networking, storage, analytics or hosting
  changes. Review all pages, language switching and responsive layout.
- For a site release, use the Vercel project above and `vercel.json` in
  this directory. Verify the generated HTML, CSS, images and sitemap over
  HTTPS on the custom domain. The app ships through a separate workflow.
