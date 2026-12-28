"""Regression tests for paired reporting. The Swift hosts check the actual rules."""
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
import tempfile
import unittest
from unittest.mock import Mock, patch
import os
import signal
import subprocess
import sys
import time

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
            "usedComparison": [True, False] if side == 0 else [True],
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

    def test_same_partial_work_can_select_a_leader_or_keep_a_defense(self):
        for variant, deals, work in [("teamOpen", 1, 164), ("teamHidden", 2, 376)]:
            with self.subTest(variant=variant):
                for game in self.records:
                    game["game"]["variant"] = variant
                for game, used in zip(self.records[1::2], (True, False)):
                    game["prototype"].update(completedDeals=[deals], transitions=[work],
                                             usedComparison=[used], fallbacks=int(not used))
                counts = compare.validate(iter(self.records), "ultimate", 1, 2, variant, True)[-1]
                self.assertEqual(dict(counts), dict(full=2, partial=1, flags=0, fallback=3,
                                                    transitions=200 + 2 * work))

    def test_rejects_missing_or_inconsistent_attribution(self):
        for bad in (None, [True], [1, False], [False, False], [True, True]):
            with self.subTest(bad=bad), patch.dict(self.records[0]["prototype"], {"usedComparison": bad}):
                with self.assertRaisesRegex(ValueError, "attribution"):
                    self.report()
        for bad in ({"usedComparison": [False]},
                    {"usedComparison": [False], "flagCaptures": 1}):
            with self.subTest(bad=bad), patch.dict(self.records[1]["prototype"], bad):
                with self.assertRaisesRegex(ValueError, "counts"):
                    self.report()

    def test_older_records_require_unambiguous_decisions(self):
        for game in self.records:
            del game["prototype"]["usedComparison"]
        with self.assertRaisesRegex(ValueError, "attribution"):
            self.report()
        for game in self.records[1::2]:
            game["prototype"]["completedDeals"] = [32]
        self.records[0]["prototype"].update(flagCaptures=1, fallbacks=0)
        text = self.report()
        for field, count in (("flags", 1), ("fallback", 1), ("full", 4), ("partial", 0)):
            self.assertIn(f"'{field}': {count}", text)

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

    def test_first_failure_does_not_launch_queued_pairs(self):
        for prototype in (False, True):
            tasks = [("ultimate", i, 1, None, "driver", "teamHidden", prototype) for i in range(8)]
            job = Mock(returncode=23)
            job.poll.return_value = 23
            with patch("compare.launch", return_value=job) as launch:
                with self.assertRaises(subprocess.CalledProcessError):
                    compare.run_matches(tasks, 1)
                self.assertEqual(launch.call_count, 1)

    def test_failure_on_second_worker_stops_first_one(self):
        first = Mock()
        first.poll.return_value = None
        failed = Mock(returncode=1)
        failed.poll.return_value = 1
        tasks = [(level, 1, 1, None, "binary", "teamHidden", True)
                 for level in ("ultimate", "expert", "ultimate")]
        with patch("compare.launch", side_effect=[first, failed]) as launch:
            with self.assertRaises(subprocess.CalledProcessError):
                compare.run_matches(tasks, 2)
            self.assertEqual(launch.call_count, 2)
        first.terminate.assert_called_once()
        first.wait.assert_called_once()

    def test_interruption_stops_only_running_matches(self):
        job = Mock()
        job.poll.return_value = None
        tasks = [("ultimate", i, 1, None, "binary", "teamHidden", True) for i in range(8)]
        with patch("compare.launch", return_value=job) as launch, \
                patch("compare.time.sleep", side_effect=KeyboardInterrupt):
            with self.assertRaises(KeyboardInterrupt):
                compare.run_matches(tasks, 1)
            self.assertEqual(launch.call_count, 1)
        job.terminate.assert_called_once()
        job.wait.assert_called_once()

    def test_failure_during_validation_prevents_the_next_launch(self):
        first, sibling = Mock(returncode=0), Mock(returncode=17)
        first.poll.side_effect = [None, 0]
        sibling.poll.return_value = None

        def finish_first(paths):
            yield from self.records[:2]
            sibling.poll.return_value = 17

        tasks = [("ultimate", i, 1, None, "driver", "teamHidden", True) for i in range(1, 4)]
        with patch("compare.launch", side_effect=[first, sibling]) as launch, \
                patch("compare.rows", side_effect=finish_first):
            with self.assertRaises(subprocess.CalledProcessError) as failure:
                compare.run_matches(tasks, 2)
        self.assertEqual(failure.exception.returncode, 17)
        self.assertEqual(launch.call_count, 2)

    def test_cli_restores_inherited_signal_handlers(self):
        prior = signal.signal(signal.SIGINT, signal.SIG_IGN)
        self.addCleanup(signal.signal, signal.SIGINT, prior)
        term = signal.getsignal(signal.SIGTERM)
        compare.run_matches([], 1, cli=True)
        self.assertIs(signal.getsignal(signal.SIGINT), signal.SIG_IGN)
        self.assertIs(signal.getsignal(signal.SIGTERM), term)

    def test_background_cli_reaps_running_jobs_on_parent_only_signals(self):
        # Model the ignored SIGINT inherited from a background shell.
        entry = ("import os,signal,sys; signal.signal(signal.SIGINT,signal.SIG_IGN); "
                 "os.execv(sys.executable, [sys.executable, '-B', *sys.argv[1:]])")
        script = Path(compare.__file__).resolve()
        for sig in (signal.SIGINT, signal.SIGTERM):
            with self.subTest(sig=sig), tempfile.TemporaryDirectory() as directory:
                root = Path(directory)
                worker = root / "player"
                worker.write_text("""#!/usr/bin/env python3
import os, signal, time
from pathlib import Path
def stop(sig, frame):
    Path(f'{os.getpid()}.stop').touch()
    raise SystemExit(3)
signal.signal(signal.SIGTERM, stop)
Path(f'{os.getpid()}.start').touch()
time.sleep(5)
""")
                worker.chmod(0o700)
                with subprocess.Popen([sys.executable, "-c", entry, script, worker, "1", "3", "out",
                                       "--jobs", "2"], cwd=root, start_new_session=True,
                                      stdout=subprocess.PIPE, stderr=subprocess.PIPE) as parent:
                    try:
                        end = time.monotonic() + 4
                        while len(list(root.glob("*.start"))) < 2 and time.monotonic() < end:
                            time.sleep(0.01)
                        self.assertEqual(len(list(root.glob("*.start"))), 2)
                        parent.send_signal(sig)
                        output, _ = parent.communicate(timeout=4)
                        self.assertNotEqual(parent.returncode, 0)
                        self.assertEqual(output, b"")
                        self.assertEqual(len(list((root / "out").glob("*.jsonl"))), 2)
                        self.assertEqual({p.stem for p in root.glob("*.stop")},
                                         {p.stem for p in root.glob("*.start")})
                    finally:
                        if parent.poll() is None:
                            parent.kill()

    def use_cli_interrupt_handler(self):
        # Background shells can ignore SIGINT. unittest -c also replaces
        # the handler. Exercise the foreground CLI contract in either case.
        previous = signal.signal(signal.SIGINT, signal.default_int_handler)
        self.addCleanup(signal.signal, signal.SIGINT, previous)

    def test_parent_interrupt_while_starting_a_worker_reaps_it_before_exit(self):
        self.use_cli_interrupt_handler()
        job = Mock()
        # Only the cleanup poll is expected. Never spin if a signal is lost.
        job.poll.side_effect = [None, AssertionError("Worker not reaped")]

        def start(task):
            # The child exists but has not been returned to the scheduler.
            signal.raise_signal(signal.SIGINT)
            return job

        with patch("compare.launch", side_effect=start) as launch:
            with self.assertRaises(KeyboardInterrupt):
                compare.run_matches([("expert",), ("ultimate",)], 2)
            launch.assert_called_once()
        self.assertIs(signal.getsignal(signal.SIGINT), signal.default_int_handler)
        job.terminate.assert_called_once()
        job.wait.assert_called_once()

    def test_parent_interrupt_while_validating_a_legacy_block_stops_at_that_record(self):
        self.use_cli_interrupt_handler()
        finished, sibling = Mock(returncode=0), Mock()
        finished.poll.side_effect = [None, 0]
        sibling.poll.side_effect = [None, None, AssertionError("Sibling not reaped")]
        tasks = [("ultimate", i, 2, None, "driver", "teamHidden", False) for i in (1, 3, 5)]

        def interrupted_block(paths):
            for i, game in enumerate(self.records):
                if i == 1:
                    signal.raise_signal(signal.SIGINT)
                if i > 1:
                    self.fail("Continued reading after interruption")
                del game["prototype"]
                yield game

        with patch("compare.launch", side_effect=[finished, sibling]) as launch, \
                patch("compare.rows", side_effect=interrupted_block):
            with self.assertRaises(KeyboardInterrupt):
                compare.run_matches(tasks, 2)
            self.assertEqual(launch.call_count, 2)
        self.assertIs(signal.getsignal(signal.SIGINT), signal.default_int_handler)
        finished.terminate.assert_not_called()
        sibling.terminate.assert_called_once()
        sibling.wait.assert_called_once()

    def test_empty_worker_output_halts_queue(self):
        job = Mock(returncode=0)
        job.poll.return_value = 0
        with tempfile.TemporaryDirectory() as tmp, patch("compare.launch", return_value=job) as launch:
            path = Path(tmp) / "empty"
            path.touch()
            task = ("expert", 5, 1, path, "binary", "teamHidden", True)
            with self.assertRaisesRegex(ValueError, "Missing game"):
                compare.run_matches([task, task], 1)
            self.assertEqual(launch.call_count, 1)

    @unittest.skipUnless(os.getenv("TEAM_MATCH_BINARY"), "requires the dedicated prototype build")
    def test_bad_arguments_show_the_dedicated_usage(self):
        binary = os.environ["TEAM_MATCH_BINARY"]
        for args in ([], ["invalid", "1", "1"], ["expert", "0", "1"], ["ultimate", "50000", "2"],
                     ["expert", "1", "1", "hidden"], ["expert", "1", "1", "flip"]):
            result = subprocess.run([binary, "--team-match", *args], capture_output=True, text=True)
            self.assertEqual(result.returncode, 1)
            self.assertEqual(result.stdout.strip(), "Usage: team-match --team-match expert|ultimate "
                             "firstSeed pairs [teamHidden|teamOpen]")

    def test_prototype_and_legacy_invocations_are_distinct(self):
        with tempfile.TemporaryDirectory() as directory, patch("compare.subprocess.Popen") as run:
            for prototype in (False, True):
                for variant in ("teamHidden", "teamOpen"):
                    dest = Path(directory) / f"{prototype}-{variant}"
                    compare.launch(("expert", 5, 1, dest, "binary", variant, prototype))
                    expected = (["--team-match", "expert", "5", "1"] if prototype
                                else ["expert", "5", "1", variant])
                    if prototype and variant == "teamOpen":
                        expected.append(variant)
                    self.assertEqual(run.call_args.args[0], ["binary", *expected])

    def test_team_open_rejects_a_hidden_replay(self):
        with self.assertRaisesRegex(ValueError, "Unexpected variant"):
            compare.validate(iter(self.records), "ultimate", 1, 2, "teamOpen", True)
        for game in self.records:
            game["game"]["variant"] = "teamOpen"
        compare.validate(iter(self.records), "ultimate", 1, 2, "teamOpen", True)
        with self.assertRaisesRegex(ValueError, "Unexpected variant"):
            self.report()

    def test_rejects_invalid_timing_or_typed_identifiers(self):
        for field, value in [("nanos", [10, 0]), ("points", True), ("seat", False), ("seed", 1.0)]:
            with self.subTest(field=field), patch.dict(self.records[0], {field: value}):
                with self.assertRaisesRegex(ValueError, "Invalid prototype metadata"):
                    self.report()

    def test_hidden_pairs_have_two_deployments_and_their_own_sample_limit(self):
        for game in self.records:
            game["game"]["variant"] = "hidden"
            del game["game"]["actions"][2:4]
            game["prototype"]["completedDeals"][0] = 24

        def report():
            return compare.validate(iter(self.records), "ultimate", 1, 2, "hidden", True)[-1]

        self.assertEqual(report()["full"], 4)
        self.assertEqual(report()["partial"], 0)
        for bad in (1, 16, 23, 25, 32, 2.5):
            with self.subTest(bad=bad), patch.dict(self.records[0]["prototype"], {"completedDeals": [bad, 0]}):
                with self.assertRaises(ValueError):
                    report()
        with tempfile.TemporaryDirectory() as directory, patch("compare.subprocess.Popen") as run:
            compare.launch(("ultimate", 5, 1, Path(directory) / "hidden", "binary", "hidden", True))
            self.assertEqual(run.call_args.args[0], ["binary", "--duel-match", "ultimate", "5", "1", "hidden"])

    def test_open_pair_work_and_dedicated_driver(self):
        for game in self.records:
            game["game"]["variant"] = "open"
            del game["game"]["actions"][2:4]
            prior = game.pop("prototype")
            game["openSearch"] = {
                "reference": prior["reference"], "completedDepth": [3, 0] if game["seat"] == 0 else [4],
                "transitions": [100, 1] if game["seat"] == 0 else [50],
                "checkedSafety": [True] * len(game["nanos"]),
            }
        def report():
            return compare.validate(iter(self.records), "ultimate", 1, 2, "open", True)[-1]

        self.assertEqual(report()["checked"], 6)
        self.assertEqual(report()["depth0"], 2)
        with self.assertRaisesRegex(ValueError, "Unexpected Open"):
            compare.validate(iter(self.records), "ultimate", 1, 2, "open", False)
        for key, bad in (("completedDepth", [8, 0]), ("checkedSafety", [False, True]),
                         ("reference", "8ff41cc"), ("transitions", [0, 0]), ("transitions", [100])):
            with self.subTest(key=key), patch.dict(self.records[0]["openSearch"], {key: bad}):
                with self.assertRaises(ValueError):
                    report()
        with tempfile.TemporaryDirectory() as directory, patch("compare.subprocess.Popen") as run:
            compare.launch(("ultimate", 5, 1, Path(directory) / "open", "binary", "open", True))
            self.assertEqual(run.call_args.args[0], ["binary", "--duel-match", "ultimate", "5", "1", "open"])

    def test_flip_pairs_start_with_a_deck_and_no_deployment_turns(self):
        army = ("flag mine mine mine bomb bomb engineer engineer engineer platoon platoon platoon "
                "company company company battalion battalion regiment regiment brigade brigade "
                "division division army commander").split()
        deck = [{"owner": s, "rank": rank} for s in range(2) for rank in army]
        actions = [{"flip": {"_0": p}} for p in (0, 5, 10)]
        for game in self.records:
            cards = deck if game["seed"] == 1 else deck[::-1]
            game["game"].update(variant="flip", deck=cards, actions=actions)
            prior = game.pop("prototype")
            game["flipSearch"] = {
                "reference": prior["reference"], "completedDepth": [6, 0] if game["seat"] == 0 else [2],
                "transitions": [1500] * len(game["nanos"]),
                "revealBranches": [1200, 1104] if game["seat"] == 0 else [1176],
            }

        def report():
            return compare.validate(iter(self.records), "ultimate", 1, 2, "flip", True)[-1]

        self.assertEqual(report()["transitions"], 9000)
        self.assertEqual(report()["revealBranches"], 6960)
        self.assertEqual(report()["depth6"], 2)
        for key, bad in (("completedDepth", [7, 0]), ("revealBranches", [-1, 1]),
                         ("revealBranches", [1201, 1]), ("reference", "8ff41cc"),
                         ("transitions", [899, 901]), ("transitions", [1])):
            with self.subTest(key=key), patch.dict(self.records[0]["flipSearch"], {key: bad}):
                with self.assertRaises(ValueError):
                    report()
        for key, bad in (("deck", deck[:25] * 2), ("actions", actions[:2] + actions[:1]),
                         ("actions", actions[:2] + [{"resign": {}}])):
            with self.subTest(key=key), patch.dict(self.records[0]["game"], {key: bad}):
                with self.assertRaises(ValueError):
                    report()
        with patch.dict(self.records[0]["game"], {"deck": deck[::-1]}):
            with self.assertRaisesRegex(ValueError, "Different deployments"):
                report()
        with self.assertRaisesRegex(ValueError, "Unexpected Flip"):
            compare.validate(iter(self.records), "ultimate", 1, 2, "flip", False)
        with tempfile.TemporaryDirectory() as directory, patch("compare.subprocess.Popen") as run:
            compare.launch(("ultimate", 5, 1, Path(directory) / "flip", "binary", "flip", True))
            self.assertEqual(run.call_args.args[0], ["binary", "--duel-match", "ultimate", "5", "1", "flip"])

    @unittest.skipUnless(os.getenv("DUEL_MATCH_BINARY"), "requires the dedicated duel build")
    def test_duel_arguments_cannot_select_legacy_or_team(self):
        binary = os.environ["DUEL_MATCH_BINARY"]
        for args in ([], ["ultimate", "1", "1", "open"], ["--team-match", "expert", "1", "1", "teamOpen"],
                     ["--duel-match", "expert", "1", "1"], ["--duel-match", "expert", "1", "1", "teamHidden"],
                     ["--duel-match", "hard", "1", "1", "open"], ["--duel-match", "ultimate", "0", "1", "open"]):
            result = subprocess.run([binary, *args], capture_output=True, text=True)
            self.assertEqual(result.returncode, 1)
            self.assertEqual(result.stdout.strip(), "Usage: duel-match --duel-match expert|ultimate "
                             "firstSeed pairs open|hidden|flip")


if __name__ == "__main__":
    unittest.main()
