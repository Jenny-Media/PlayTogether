# Mahjong Rules library

Each non-Fuzhou profile names one rule edition. Use the rule maker, tournament organizer, or game operator as the source when it publishes the rules. Label community summaries and publisher pages that point to a separately sold rulebook or card. Write the explanations and examples in our own words.

Add a profile to the appropriate file under `profiles/` with a stable slug and all four locales. Keep the same rule decision and example facts in each translation. The `table` text explains the choice players may need to confirm at their own table. Only the Fuzhou guide describes the app's current rules.

A profile can include a `[slug.walkthrough]` table with a list of `{ title, text }` steps for each locale. Keep the steps in the same order and use the named edition’s scoring table for both discard and self-draw.

Run `python3 website/.rules-source/build.py` from the repository root to generate the guides, localized directory cards, and sitemap entries. Run the same command with `--check` to detect stale output. Python 3.11 or later is required for authoring. The site still serves static HTML. Keep locale directory names and the Fuzhou slug reserved. If you retire or rename a slug, remove its generated pages after choosing how to handle existing links. Both generation and check mode report retired pages left under `website/rules/`.

### Fuzhou opening exercise

Keep the four-language `#rob-the-gold` lesson linked from the press kit.
The hand-authored `#qiang-jin` exercise follows it in English and both
Chinese editions of `rules/fuzhou/`.
Keep the rack in `assets/fuzhou-tiles.svg` and its translated descriptions
in sync. South waits on 2 or 5 dots. Revealing 8 dots cannot complete the
hand. East can swap a spare 9 bamboo for 2 dots. Both built-in FuzhouMatch
presets award 40 per opponent for this example with no other bonuses.
Keep both explanations available in print and without JavaScript.

### Singapore animal pairs

The three localized lessons in `profiles/world.toml` use `singapore.py` and
`singapore.svg` for the rack and controls. Any two of the four animal checkboxes
should produce a score for either timing choice. Other selection counts
show a prompt instead of a score. The defaults in the cited
edition pay 4 points per opponent for a pair in the first 13 tiles or 2
for a later pair. Keep this payment separate from the winner’s tai.
All three outcomes must remain readable in print and without CSS.
The nearby example links to the offline guide because the planner has
no Singapore preset.

### Malaysian three-player exercise

The Kuala Lumpur profile in `profiles/world.toml` includes the tile key,
the question, the two Fei choices and their outcomes for all four locales.
Keep the existing `#examples` anchor. The two outcomes are present in HTML
so the exercise works without JavaScript and both explanations print.
Spanish labels identify English links until Jenny Media has Spanish guides.
The planner opens with Malaysian rules for three players by default.
The two-person example in How to play links to the same rules with one AI.
The full three-person setup remains available after the Fei exercise.

Set an edition's optional `modified` field to a TOML calendar date when its
main content changes. Only recorded dates appear in the generated sitemap.
Do not refresh dates on rebuilds or routine copy reviews.

The KL set checklist uses ordinary checkboxes. Only the running total needs
`fei.js`. The fan table uses a one-point stake and the West/Red exercise
assumes South in an East round with one exposed pung and only flower #1
exposed on a previous turn. It scores zero for South while preventing a
10-fan No Flower Win. Use an ordinary draw or discard for both hands.
The Taiwanese profile links to Jenny TV's scoring calculator and tile guide.
Keep the three translated routes and label the English fallback in Spanish.

### Hong Kong three-faan exercise

The 136-tile HKMA classical example in `profiles/main.toml` uses an open
2–3–4 bamboo chow, East and South pungs, and pairs of 5 dots and red dragons.
South is playing in the East round. The two suits prevent a half flush.
The open chow rules out concealed and all-pungs bonuses. Check the regular
base-100 payments against the Chinese HKMA edition and HongKongScoring.swift.
A discarded 5 cannot win. Drawing it earns 48. Completing the dragon pung
earns 32 on a discard or 96 by self-draw. When the seat and round winds
match, a matching pung or kong earns both wind bonuses (HKMA §1.7).

`hong_kong.py` generates all four cases and the payment table. JavaScript
selects a case and enables printing the reference sheet. Normal browser
printing retains the whole article. Preserve the 13 starting tiles and all
four explanations in print and with JavaScript disabled.

### Rules library link audit

`links.toml` assigns one task after the basic rules. Choose a specific
destination by what the reader is learning. The dictionary illustrates
standard tiles only. The practice examples teach sets and pairs without
deciding whether a hand can win under another edition. Use English, mainland
Chinese and Traditional Chinese URLs. Mark English destinations in Spanish.

| Rulesets | Reader task |
| --- | --- |
| Sichuan Blood Battle, Sichuan Blood Flow, Changsha | Distinguish the three suits |
| Singapore, Xiamen, Hong Kong 16, Manila | Identify the four flowers and seasons |
| Shanghai, Hangzhou, Wuhan | Identify dragons |
| Nanchang | Identify suits and honors, with the local exception for honor sequences before the link |
| Vietnamese Classical | Check standard suits and honors |
| Tianjin, Harbin | Practice a middle wait |
| British Classical, Dutch NTS, MCR, Zung Jung | Complete a group or pair |
| Riichi, Sanma | Compare the tile sets for three players |
| Hong Kong Classical | Set up three people plus one computer player |
| Australian Western, Ningbo, Guangdong Push Down | Join a nearby game on separate devices |
| Fuzhou | Identify bonus tiles in the four hand-written pages |
| Malaysian three-player | Set up two people plus one computer player, then check the 84 tiles |
| Taiwanese | Set up three people plus one computer player, then explore scoring and tiles |
| American, Wright-Patterson | Keep these reference-only pages free of app setup prompts |

In English, Simplified Chinese and Traditional Chinese, the three tables
supported by the planner have a nearby play example in `#basics`. Keep
`seating_title` and `seating_example` in the profile, the matching preset
and link label in `links.toml`, and the shared Wi-Fi explanation in `COPY`.
Count the host in `NEARBY_PEOPLE`. Spanish keeps its existing links.

Run the website tests after adding a profile. The inventory in
`.tests/hong-kong.test.cjs` checks the chosen destination or deliberate
omission for each edition. Check live destination anchors separately when
changing links across sites.
