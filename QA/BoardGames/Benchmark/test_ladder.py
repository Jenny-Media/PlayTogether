import unittest

from ladder import LEVELS, PROFILES, plan, summarize, validate


class LadderTests(unittest.TestCase):
    def setUp(self):
        self.batches = list(plan(["chess", "go13"], pairs=3, skip=100, batch_pairs=2))
        self.binaries = {key: key + "-digest" for key in ("stockfish", "fairy", "katago", "GO_NET")}
        self.rows = []
        for game, profile, _, pairs, offset in self.batches:
            go = profile.engine == "katago"
            for level in LEVELS:
                self.rows.append(dict(
                    game=game, engine=profile.engine, level=level, binarySHA256=self.binaries[profile.engine],
                    nativeSHA256="runner", pairs=str(pairs), skip=str(offset),
                    nodes="" if go else str(profile.budget), visits=str(profile.budget) if go else "",
                    networkSHA256=self.binaries["GO_NET"] if go else "", nnRandomize="false" if go else "",
                    skill="" if go else str(profile.skill), wins=str(pairs * 2 if pairs == 2 else 0),
                    draws="0" if pairs == 2 else "1", losses="0" if pairs == 2 else "1",
                    firstPct="100" if pairs == 2 else "50", secondPct="100" if pairs == 2 else "0",
                    meanGoMargin=("12.5" if pairs == 2 else "-7") if go else ""
                ))

    def test_exact_coverage(self):
        batches = list(plan(PROFILES, 12, 500))
        self.assertEqual(sum(b.pairs for b in batches) * 2 * len(LEVELS), 2280)
        self.assertEqual(len(batches), len({b.label for b in batches}))
        for game, profiles in PROFILES.items():
            for profile in profiles:
                offsets = [i for b in batches if (game, profile) == (b.game, b.profile)
                           for i in range(b.skip, b.skip + b.pairs)]
                self.assertEqual(offsets, list(range(500, 512)))

    def test_short_batch_is_weighted_by_games(self):
        validate(self.rows, self.batches, "runner", self.binaries)
        totals = list(summarize(self.rows, self.batches))
        self.assertEqual(len(totals), 35)
        for row in totals:
            self.assertEqual((row["pairs"], row["batchPairs"]), (3, 2))
            self.assertEqual((row["wins"], row["draws"], row["losses"]), (4, 1, 1))
            self.assertEqual(row["scorePct"], "75.000")
            self.assertEqual(row["firstPct"], "83.333")
            self.assertEqual(row["secondPct"], "66.667")
            self.assertEqual(row["meanGoMargin"], "6.000" if row["game"] == "go13" else "")

    def test_reject_partial_or_mixed_runs(self):
        with self.assertRaises(ValueError):
            validate(self.rows[:-1], self.batches, "runner", self.binaries)
        for index, field, replacement in [
            (0, "level", "hard"), (0, "skill", "3"), (0, "engine", "fairy"), (0, "nodes", "500"),
            (0, "binarySHA256", "other"), (0, "networkSHA256", "unexpected"), (0, "nativeSHA256", "other"),
            (5, "skip", "100"), (5, "pairs", "2"), (-1, "visits", "2"), (-1, "networkSHA256", "other"),
            (-1, "nnRandomize", "true"), (-1, "game", "go9")
        ]:
            with self.subTest(field=field), self.assertRaises(ValueError):
                rows = self.rows.copy()
                rows[index] = dict(rows[index], **{field: replacement})
                validate(rows, self.batches, "runner", self.binaries)
