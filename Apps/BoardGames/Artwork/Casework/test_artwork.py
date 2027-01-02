"""Mutation tests for failures a successful Blender export cannot catch."""
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase
from unittest.mock import patch

from PIL import Image

import playing_sets as sets
import verify
import transition_check as motion


class ArtworkTests(TestCase):
    def test_reduced_motion_detects_two_frames_with_a_missing_front_edge(self):
        window, table = [bytes([v]) * motion.SAMPLES for v in (160, 46)]
        missing = bytearray(table)
        left = 54 * 64 + 2
        missing[left:left + 6] = bytes([162]) * 6
        # A highlight on one side is not a missing rail.
        self.assertFalse(motion.lost_front_edge(missing, table))
        right = 54 * 64 + 56
        missing[right:right + 6] = bytes([165]) * 6
        self.assertEqual(motion.inspect_stationary_switch(
            [window, table, missing, missing, table, table, table, table, window], round_trip=True), [2, 3])
        self.assertEqual(motion.inspect_stationary_switch(
            [window, window, window, missing, missing, table], round_trip=False), [3, 4])

    def test_stationary_fallback_can_start_after_the_midpoint(self):
        window, table = [bytes([v]) * motion.SAMPLES for v in (160, 46)]
        delayed = [window] * 8 + [table] * 3
        self.assertEqual(motion.inspect_stationary_switch(delayed, round_trip=False), [])
        self.assertEqual(motion.inspect_stationary_switch(delayed + [window, table], round_trip=False), [11])
        with self.assertRaises(ValueError):
            motion.inspect_stationary_switch(delayed, round_trip=True)

    def test_reduce_motion_checks_multiple_bad_frames_in_either_direction(self):
        window, table, gap = [bytes([v]) * motion.SAMPLES for v in (75, 180, 0)]
        labels = bytes([70, 190]) * (motion.SAMPLES // 2)
        self.assertEqual(motion.inspect_stationary_switch([window, table, window], round_trip=True), [])
        self.assertEqual(motion.inspect_stationary_switch(
            [window, labels, labels, table, table, table, gap, gap, window], round_trip=True), [1, 2, 6, 7])
        self.assertEqual(motion.inspect_stationary_switch(
            [window] * 2 + [table] * 4 + [window] * 2 + [table] * 2 + [window], round_trip=True), [6, 7])
        for invalid in ([], [window] * 3, [window, table, table], [window, table[:-1], window]):
            with self.assertRaises(ValueError):
                motion.inspect_stationary_switch(invalid, round_trip=True)

    def test_stationary_edge_includes_first_tabletop_frame_and_later_drops(self):
        window = bytes([176]) * (256 * 90 * 3)
        face = bytes([221, 167, 96]) * (256 * 25)
        solid = face + bytes([64]) * (len(window) - len(face))
        thin = face + window[len(face):]
        self.assertEqual(motion.inspect_stationary_edge([window, solid, solid]), (1, []))
        self.assertEqual(motion.inspect_stationary_edge([window, thin, solid]), (1, [1]))
        self.assertEqual(motion.inspect_stationary_edge([window, solid, thin, thin]), (1, [2, 3]))
        self.assertEqual(motion.inspect_stationary_edge([window, thin, thin]), (1, [1, 2]))
        # A later outage of the whole set must not restart pose detection.
        self.assertEqual(motion.inspect_stationary_edge([window, solid, window, solid]), (1, [2]))
        for short in ([], [window] * 3, [solid] * 3, [window, window, solid], [window, solid[:-1]]):
            with self.assertRaises(ValueError):
                motion.inspect_stationary_edge(short)

    def test_stationary_cut_catches_several_frames_without_the_board(self):
        face = bytes([221, 167, 96]) * motion.SAMPLES
        placed = bytes([155, 116, 69]) * motion.SAMPLES
        room = bytes([145, 141, 136]) * motion.SAMPLES
        self.assertEqual(motion.inspect_stationary([face, face, placed])[1], [])
        self.assertEqual(motion.inspect_stationary([face, room, room, room, placed])[1], [1, 2, 3])
        with self.assertRaises(ValueError):
            motion.inspect_stationary([face, room[:-1], placed])

    def test_detects_a_single_unprinted_frame_and_ignores_a_smooth_fade(self):
        grid = bytes([80, 200]) * (motion.SAMPLES // 2)
        bare = bytes([200]) * motion.SAMPLES
        count, peak, index = motion.inspect([grid, grid, bare, grid, grid])
        self.assertEqual((count, index), (5, 2))
        self.assertGreater(peak, motion.REVIEW)
        fade = [bytes([v, 200]) * (motion.SAMPLES // 2) for v in range(80, 201, 20)]
        self.assertEqual(motion.inspect(fade)[1], 0)

    def test_chess_grid_alone_does_not_pass_as_an_opening_lineup(self):
        board = bytearray(256 * 256)
        for y in range(256):
            for x in range(256):
                board[y * 256 + x] = 235 if (x // 32 + y // 32) % 2 else 130
        self.assertLess(motion.rank_detail(board), motion.OPENING_DETAIL)
        for row in (0, 32):
            for column in range(0, 256, 32):
                for y in range(row + 5, row + 27):
                    start = y * 256 + column + 10
                    board[start:start + 12] = bytes([25]) * 12
        self.assertGreater(motion.rank_detail(board), motion.OPENING_DETAIL)

    def test_symbol_loss_survives_two_missing_frames_and_a_dim_transition(self):
        size = 250 * 115
        wood = bytes((239, 192, 117))
        marble = bytes((48, 85, 211))
        field = wood * (size - 2400) + marble * 2400
        # The numbered camps remain bright when the separate symbol layer vanishes.
        camps = bytes((255, 255, 255)) * 178
        missing = camps + field[len(camps):]
        def marked(level):
            stamps = bytes((level, level, level)) * 650
            return camps + stamps + field[len(camps) + len(stamps):]

        opening, dim = marked(249), marked(185)
        self.assertEqual(motion.inspect_symbols([opening, dim, opening])[2], [])
        self.assertEqual(motion.inspect_symbols([opening, dim, missing, missing, opening]), (178, 2, [2, 3]))

    def test_junqi_return_checks_gold_stars_instead_of_bright_wood(self):
        bare = (bytes([50]) * 100 + bytes([205]) * 60) * 200
        marked = bytearray(bare)
        for row in range(200):
            marked[row * 160 + 30] = 210
        self.assertEqual(motion.inspect_backs([bare, marked, marked, bare, marked, marked]),
                         (0, 3, [3], []))
        faded = bytes([163]) * len(bare)
        self.assertEqual(motion.inspect_backs([faded, faded, marked, marked])[2:], ([], [0, 1]))

    def test_opening_checks_reject_missing_and_truncated_frames(self):
        for scanner in (motion.inspect_symbols, motion.inspect_ranks, motion.inspect_backs):
            with self.assertRaisesRegex(ValueError, "No frames"):
                scanner([])
            with self.assertRaisesRegex(ValueError, "Incomplete"):
                scanner([bytes(16)])

    def test_moving_tile_is_not_a_flash(self):
        # A bright tile travels from the first column to the third.
        self.assertEqual(motion.excursion(b"\xff\x00\x00", b"\x00\xff\x00", b"\x00\x00\xff"), 0)

    def test_rejects_incomplete_transition_input(self):
        with self.assertRaisesRegex(ValueError, "at least three"):
            motion.inspect([])
        with self.assertRaisesRegex(ValueError, "Incomplete"):
            motion.inspect([bytes(motion.SAMPLES - 1)])

    def test_rejects_faint_orange_rank_and_symbol(self):
        for name in ("AtelierBlock3", "AtelierMarble3"):
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, "contrast"):
                verify.check_face(name, Image.new("RGBA", (64, 64), "#f08112"))

    def test_detects_center_hole(self):
        face = Image.new("RGBA", (256, 256), "#191919")
        face.putpixel((128, 128), (29, 29, 29, 32))
        with self.assertRaisesRegex(ValueError, "transparent"):
            verify.check_face("AtelierSlate", face)

    def test_rejects_faint_cinnabar_over_pearwood(self):
        with Image.open(verify.image("AtelierPearDisk")) as disk:
            with patch.object(verify, "xiangqi_ink", return_value=(210, 96, 58)):
                with self.assertRaisesRegex(ValueError, "contrast"):
                    verify.check_face("AtelierPearDisk", disk.convert("RGBA"))

    def test_same_turnings_at_different_sizes(self):
        home = sets.stone_profile(55, resting=False)
        play = sets.stone_profile(30, resting=True)
        for (r, z), (rp, zp) in zip(home, play, strict=True):
            self.assertAlmostEqual(r/55, rp/30, delta=0.011)
            self.assertAlmostEqual((z - home[0][1])/55, zp/30)
        for (r, z), (rp, zp) in zip(sets.disk_profile(50, 62), sets.disk_profile(30, 14), strict=True):
            self.assertAlmostEqual(r/50, rp/30)
            self.assertAlmostEqual(z/62, zp/14)

    def test_checks_actual_case_lettering_against_playing_set(self):
        verify.check_xiangqi_case()
        black, red = sets.case_labels()
        with patch.object(sets, "case_labels", return_value=(black, red.replace("俥", "車"))):
            with self.assertRaisesRegex(ValueError, "Wrong Xiangqi stamp"):
                verify.check_xiangqi_case()

    def test_rejects_changed_cannon(self):
        black, red = sets.case_labels()
        with patch.object(sets, "case_labels", return_value=(black.replace("砲", "炮"), red)):
            with self.assertRaisesRegex(ValueError, "cannon"):
                verify.check_design()

    def test_rejects_borrowed_marble_material_and_team_back(self):
        models = {name: verify.inspect(name) for name in (*verify.CASES.values(), "BoardAtelier", "GoTable")}
        play = models["BoardAtelier"]
        for tile, wrong, message in [("Block3", "Marble3", "enamel"), ("Concealed", "Block2", "neutral")]:
            with self.subTest(tile=tile), patch.object(verify, "inspect", side_effect=models.__getitem__):
                with patch.dict(play, {tile: play[wrong]}), self.assertRaisesRegex(ValueError, message):
                    verify.check_models()

    def test_rejects_missing_board_or_bowl(self):
        models = {name: verify.inspect(name) for name in (*verify.CASES.values(), "BoardAtelier", "GoTable")}
        for model, part in [("BoardAtelier", "StarBoard"), ("GoTable", "GoSlateBowl")]:
            with self.subTest(part=part), patch.object(verify, "inspect", side_effect=models.__getitem__):
                with patch.dict(models[model]), self.assertRaisesRegex(ValueError, "Missing"):
                    del models[model][part]
                    verify.check_models()

    def test_rejects_empty_chess_and_wrong_team(self):
        with self.assertRaisesRegex(ValueError, "silhouette"):
            verify.check_rendition("chess", "AtelierDarkK", Image.new("RGBA", (256, 256)))
        with Image.open(verify.image("AtelierBlock1")) as blue:
            with self.assertRaisesRegex(ValueError, "wrong seat"):
                verify.check_rendition("junqi", "AtelierBlock3", blue.convert("RGBA"))

    def test_rejects_neutral_and_green_swap(self):
        original = verify.image
        swap = {"AtelierConcealed": "AtelierBlock2", "AtelierBlock2": "AtelierConcealed"}
        with patch.object(verify, "image", side_effect=lambda key: original(swap.get(key, key))):
            with self.assertRaisesRegex(ValueError, "darker than the green team"):
                verify.check_images()

    def test_renderer_changes_invalidate_the_gallery(self):
        original = Path.read_bytes
        before = verify.fingerprint()
        for source in ("App/JunqiSurface.swift", "Vision/FreeBoardScene.swift", "Vision/YashiCraft.swift",
                       "Vision/YashiStudio.swift", "Vision/YashiPrecision.swift", "Vision/YashiTable.swift",
                       "Vision/YashiJoinery.swift", "Vision/CaseIcons.png"):
            def changed(path):
                data = original(path)
                return data + b"// revised " if path == verify.BOARD / source else data
            with self.subTest(source=source), patch.object(Path, "read_bytes", changed):
                self.assertNotEqual(verify.fingerprint(), before)

    def test_rejects_partial_spatial_stamp_even_with_a_readable_glyph(self):
        from captures import check_general_ring
        ink, wood = (151, 38, 16), (245, 191, 124)
        check_general_ring(lambda point: ink)
        with self.assertRaisesRegex(ValueError, "ring visible"):
            check_general_ring(lambda p: wood if p[0] > 1960 and abs(p[1] - 1366) < 9 else ink)
        with self.assertRaisesRegex(ValueError, "ring visible"):
            check_general_ring(lambda p: (39, 35, 34))

    def test_dead_stone_needs_both_contrast_layers(self):
        from captures import check_dead_mark
        red, slate, white = (173, 31, 25), (51, 46, 41), (255, 255, 255)
        for mode, y in (("window", 1392), ("vision", 1104)):
            with self.subTest(mode=mode):
                check_dead_mark(lambda p: white if abs(abs(p[0]-1920) - abs(p[1]-y)) < 3 else red, mode)
                for color in (slate, red, white):
                    with self.assertRaisesRegex(ValueError, "missing scoring mark"):
                        check_dead_mark(lambda p: color, mode)

    def test_native_image_drift(self):
        import gallery
        image = verify.image
        self.assertEqual(gallery.change_fraction(image("AtelierBlock0"), image("AtelierBlock0")), 0)
        self.assertGreater(gallery.change_fraction(image("AtelierBlock0"), image("AtelierBlock1")), 0.5)

    def test_unapproved_window_is_reviewable_but_never_recorded(self):
        import gallery
        with TemporaryDirectory() as temp:
            root = Path(temp)
            refs, shots, out = root / "References", root / "fresh", root / "gallery"
            refs.mkdir()
            shots.mkdir()
            existing = gallery.REFERENCES / "phone-go.jpg"
            (refs / "phone-go.jpg").write_bytes(existing.read_bytes())
            (shots / "phone-go.jpg").write_bytes(existing.read_bytes())
            (shots / "window-go.jpg").write_bytes(existing.read_bytes())
            with (patch.object(gallery, "LOCK", root / "not-yet-recorded.json"),
                  patch.object(gallery, "REFERENCES", refs), patch.object(gallery, "CASES", ["go"]),
                  patch.object(gallery, "VIEWS", {"phone": "Phone", "window": "Window"})):
                gallery.build(out, None)
                self.assertIn("Reference pending", (out / "index.html").read_text())
                gallery.build(out, shots)
                page = (out / "index.html").read_text()
                self.assertIn("Window · First capture, awaiting approval", page)
                self.assertIn("Phone · 0.0% changed", page)
                self.assertEqual(page.count("data:image/jpeg;base64,"), 2)
                self.assertFalse((refs / "window-go.jpg").exists())
                with patch.object(verify, "ROOT", root), self.assertRaisesRegex(ValueError, "window-go.jpg"):
                    verify.check_references()

    def test_missing_approved_image_cannot_pass_as_a_first_capture(self):
        import gallery
        with TemporaryDirectory() as temp:
            root = Path(temp)
            refs, shots, out = root / "References", root / "fresh", root / "gallery"
            refs.mkdir()
            shots.mkdir()
            Image.new("RGB", (640, 640), "black").save(shots / "phone-go.jpg")
            with (patch.object(gallery, "REFERENCES", refs), patch.object(gallery, "CASES", ["go"]),
                  patch.object(gallery, "VIEWS", {"phone": "Phone"})):
                for source in (None, shots):
                    with self.subTest(source=source), self.assertRaisesRegex(ValueError, "Missing approved.*phone-go.jpg"):
                        gallery.build(out, source)
                    page = (out / "index.html").read_text()
                    self.assertIn("Approved reference missing", page)
                    self.assertNotIn("First capture", page)

    def test_gallery_reports_missing_capture_and_drift_after_writing_review(self):
        import gallery
        with TemporaryDirectory() as temp:
            root = Path(temp)
            shots, out = root / "fresh", root / "gallery"
            shots.mkdir()
            with (patch.object(gallery, "CASES", ["go"]),
                  patch.object(gallery, "VIEWS", {"phone": "Phone"})):
                with self.assertRaisesRegex(ValueError, "Missing native captures.*phone-go.jpg"):
                    gallery.build(out, shots)
                self.assertIn("Capture missing", (out / "index.html").read_text())
                with Image.open(gallery.REFERENCES / "phone-go.jpg") as original:
                    Image.new("RGB", original.size, "black").save(shots / "phone-go.jpg")
                with self.assertRaisesRegex(ValueError, "above 1%.*phone-go.jpg"):
                    gallery.build(out, shots)
                self.assertIn("% changed", (out / "index.html").read_text())
