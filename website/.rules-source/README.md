# Mahjong Rules library

Each non-Fuzhou profile names one rule edition. Use the rule maker, tournament organizer, or game operator as the source when it publishes the rules. Label community summaries and publisher pages that point to a separately sold rulebook or card. Write the explanations and examples in our own words.

Add a profile to the appropriate file under `profiles/` with a stable slug and all four locales. Keep the same rule decision and example facts in each translation. The `table` text explains the choice players may need to confirm at their own table. Only the Fuzhou guide describes the app's current rules.

A profile can include a `[slug.walkthrough]` table with a list of `{ title, text }` steps for each locale. Keep the steps in the same order and use the named edition’s scoring table for both discard and self-draw.

Run `python3 website/.rules-source/build.py` from the repository root to generate the guides, localized directory cards, and sitemap entries. Run the same command with `--check` to detect stale output. Python 3.11 or later is required for authoring. The site still serves static HTML. Keep locale directory names and the Fuzhou slug reserved. If you retire or rename a slug, remove its generated pages after choosing how to handle existing links. Both generation and check mode report retired pages left under `website/rules/`.

### Malaysian three-player exercise

The Kuala Lumpur profile in `profiles/world.toml` includes the tile key,
the question, the two Fei choices and their outcomes for all four locales.
Keep the existing `#examples` anchor. The two outcomes are present in HTML
so the exercise works without JavaScript and both explanations print.
Spanish labels identify English links until Jenny Media has Spanish guides.
The planner opens with Malaysian rules for three players by default.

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
