"""Regression tests for paired reporting. The Swift hosts check the actual rules."""
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import compare


def record(seed, side, points):
    # Only the metadata consumed by the report. Three plies from seat
    # zero give two decisions for the starting team and one for the other.
    return {
        "seed": seed, "seat": side, "opponent": "ultimate", "points": points,
        "game": {"variant": "teamHidden", "startingSeat": 0,
                 "actions": [seed, 2, 3, 4, 5, 6, 7]},
        "nanos": [1000000] * (2 - side),
        "prototype": {
            "reference": "229a151d79b3ec268d788bdfb314c7d77577d7bc",
            "completedDeals": [32, 0] if side == 0 else [16],
            "transitions": [100, 0] if side == 0 else [50],
            "flagCaptures": 0, "fallbacks": 1 - side,
        },
    }


class ComparisonTests(unittest.TestCase):
    def setUp(self):
        self.records = [record(1, 0, 1), record(1, 1, 0), record(2, 0, 0.5), record(2, 1, 0.5)]

    def report(self, prototype=True):
        with redirect_stdout(StringIO()) as output:
            compare.summary(iter(self.records), "ultimate", 1, 2, "teamHidden", prototype)
        return output.getvalue()

    def test_resamples_whole_pairs_and_accounts_for_every_decision(self):
        # Both pairs scored exactly half despite different individual results.
        text = self.report()
        self.assertIn("1/2/1 50.00% [50.00%, 50.00%] seats 75.00% 25.00%", text)
        self.assertIn("decisions 6", text)
        for field in ("full", "partial", "fallback"):
            self.assertIn(f"'{field}': 2", text)
        self.assertIn("'transitions': 300", text)

    def test_wrong_opponent_build_or_policy_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "Unexpected prototype"):
            self.report(prototype=False)
        self.records[-1]["prototype"]["reference"] = "8ff41cc"
        with self.assertRaisesRegex(ValueError, "reference"):
            self.report()

    def test_deployment_and_side_must_match(self):
        self.records[1]["seat"] = 0
        with self.assertRaisesRegex(ValueError, "seat"):
            self.report()
        self.records[1] = record(1, 1, 0)
        self.records[1]["game"]["actions"][0] = 9
        with self.assertRaisesRegex(ValueError, "deployments"):
            self.report()

    def test_incomplete_or_unaccounted_work_is_rejected(self):
        for key, value in [("completedDeals", [32]), ("transitions", [0, 0]), ("fallbacks", 0)]:
            with self.subTest(key=key):
                self.records[0] = record(1, 0, 1)
                self.records[0]["prototype"][key] = value
                with self.assertRaises(ValueError):
                    self.report()

    def test_prototype_and_legacy_invocations_are_distinct(self):
        with tempfile.TemporaryDirectory() as directory, patch("compare.subprocess.run") as run:
            for prototype in (False, True):
                dest = Path(directory) / str(prototype)
                compare.run(("expert", 5, 1, dest, "binary", "teamHidden", prototype))
                expected = (["--team-match", "expert", "5", "1"] if prototype
                            else ["expert", "5", "1", "teamHidden"])
                self.assertEqual(run.call_args.args[0], ["binary", *expected])


if __name__ == "__main__":
    unittest.main()
