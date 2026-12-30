"""Mutation tests for failures a successful Blender export cannot catch."""
from pathlib import Path
from unittest import TestCase
from unittest.mock import patch

from PIL import Image

import playing_sets as sets
import verify


class ArtworkTests(TestCase):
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

    def test_native_image_drift(self):
        import gallery
        image = verify.image
        self.assertEqual(gallery.change_fraction(image("AtelierBlock0"), image("AtelierBlock0")), 0)
        self.assertGreater(gallery.change_fraction(image("AtelierBlock0"), image("AtelierBlock1")), 0.5)
