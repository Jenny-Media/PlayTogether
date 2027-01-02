# Vision Pro cases and game boards

Home uses six hinged cases. RealityKit applies the localized title and lighting, then animates the hinge independently for each window. Go uses GoTable.usdz. The other five games use BoardAtelier.usdz. Only the BoardGamesVision target bundles the USDZ models.

| Game | Home asset | Contents |
| --- | --- | --- |
| 五子棋 | MapleFive | Divided case with five slate stones on a maple rail |
| 围棋 | JuniperGo | Two walnut bowls |
| 跳棋 | AgateStars | Six wells, each with ten marbles |
| 中国象棋 | Vermilion | Two racks of sixteen inscribed pearwood pieces |
| 国际象棋 | RegentChess | Two fitted trays of carved figures |
| 军棋 | FieldBox | Red and blue display trays. Hidden pieces in play share a neutral back. |

## Rebuild

Use Python 3.13 with Blender’s bpy 5.3.1. Run these commands from the repository root. Use an empty scratch directory for output.

```sh
source_dir="$PWD/Apps/BoardGames/Artwork/Casework"
scratch=$(mktemp -d)
cd "$scratch"
python3.13 -m venv .venv
.venv/bin/python -m pip install bpy==5.3.1
.venv/bin/python "$source_dir/casework.py" go
.venv/bin/python "$source_dir/casework.py" chess
for title in gomoku star xiangqi junqi; do
    .venv/bin/python "$source_dir/casework.py" "$title" --threads 5 --samples 10
done
.venv/bin/python "$source_dir/casework.py" pieces --threads 8 --samples 8
for model in Art/*.usdz; do usdchecker "$model"; done
```

The preview renderer also uses Songti and two optional background plates. Run a single case with `--render both --art /path/to/plates --save` to render against loft.png and lake.png and save its Blender scene. Neither plate ships with the app.

The generator bakes diffuse illumination and color with the lid open, downsamples from 4096 to 2048 pixels square, then checks the embedded texture against the bake. Only copy verified USDZ files to Apps/BoardGames/Vision. Keep the mesh names and axes intact.

* The Z-up case is one unit wide. Case and Set share the base origin. Lid and the chess-only Upper are local to the rear hinge at (0, 0.295, 0.164). The lid opens to −1.78 radians.
* In Go, Set includes both walnut bowls and all 181 black and 180 white stones. The generator uses the approved positions and rotations from pour-716.json. It reduces tessellation below the surface, then joins the geometry. The device does no rigid-body simulation.
* In chess, Set includes the 16 light pieces in the base. Upper includes the 16 dark pieces in the lid. The localized name appears on the front rail.

BoardAtelier uses three extruded profiles and 29 reusable, grid-relative models. It shares the case sculpting and finishing functions. The exported pieces contain no position or hidden rank. SwiftUI supplies the markings and interaction targets using each viewer’s existing projection. RealityKit batches dense stone positions by color. Use the board and piece tests to verify the contact plane, texture bindings, instancing and hidden information.

To experiment with a different pour, run `.venv/bin/python "$source_dir/settle.py" 716` from the scratch directory. It records frame 120 of Blender’s rigid-body simulation to pour-716.json there. The export reads the file next to casework.py. Keep the approved pose until a new one has been visually reviewed.

Run YashiTests and YashiFlowTests after replacing the assets. Inspect all six cases and boards in passthrough and an Apple environment, including the closed pose, game changes, localized titles, and reflections on dark pieces. Use a physical headset to judge stereo depth and comfort.


## Go tabletop

Use the same scratch directory and environment as above. The first command creates
the native models. The second makes transparent overhead images for the shared Go
view. The last command only produces review renders with the 13×13 simulator position.

```sh
.venv/bin/python "$source_dir/casework.py" go-table --size 2048 --samples 9
usdchecker Art/GoTable.usdz
.venv/bin/python "$source_dir/casework.py" go-table --mobile --width 1536 --samples 20
.venv/bin/python "$source_dir/casework.py" go-table --render both --art /path/to/plates --width 2112 --samples 24 --save
```

Copy GoTable.usdz into Vision and the three GoKaya, GoSlate and GoShell PNGs into
their matching image sets under Resources/Assets.xcassets. The board is one unit
wide, with the playing surface at Z = 0 and four feet at Z = −0.096. Each bowl is
one unit wide with its foot at the origin. GoSlate and GoShell span 0.93 of one
intersection spacing. Never bake a grid, marks or a position into these resources.
The simulator, mobile UI test and preview share a 30-move position. Changes to that
fixture should update YashiCapture.swift, GoFlowTests.swift and go_table.py together.

## Shared playing pieces

From the scratch directory above, run the following command.

~~~sh
.venv/bin/python "$source_dir/casework.py" pieces --mobile --threads 5 --samples 28
~~~

The pass produces 26 transparent PNGs using the same profiles, lighting and
materials as BoardAtelier. Keep the filenames in the matching Atelier image
sets in Resources/Assets.xcassets. Chess uses a low orthographic camera so
the carvings remain distinct at phone size. Increased contrast retains the
outlined silhouettes. The other pieces use overhead cameras. Ranks, text,
camp symbols, legal moves and scoring remain live, including during replay.

Both targets use the original Kaya and Walnut textures from Vision. The
free board seats the playable surface inside a rectangular walnut frame
with four dedicated edge grips. Check the six native captures after a
material change. Confirm that both Go stone colors and the black chess
pieces remain distinct, and that concealed Army tiles have identical backs.


## Changing a playing set

Use `playing_sets.py` for seat colors, tray order and profiles. The case and
playing disks share a turned pearwood profile. The case stops at the lip to
make room for a separate planar face. Overhead chess has its own boxwood
medallion. Keep team identity separate from the marble palette and only
apply a team's enamel if the viewer is allowed to know the owner.

Rebuild the affected case, the playing library and its mobile pass together
using the commands above. Go has its own library. Keep the box-only and
mobile-only cameras separate. A change to either shader or geometry needs
a native comparison, including the fallback for a missing library.

### Xiangqi calligraphy

The live pieces, replay, confirmation previews, and the Vision Pro case use
the same `XiangqiInk` alpha sheet. Its 4 × 4 cells hold seven red stamps,
seven black stamps, then 楚河 and 漢界. SwiftUI tints the artwork and keeps
the original accessible names. Blender reads the same alpha in each of the
32 tray slots. The printed artwork is independent of the device fonts.

To rebuild the sheet on macOS, run the following commands in the scratch
directory with `source_dir` set as above. Supply the Kaiti collection that
contains STKaitiTC-Bold if the font is unavailable by name.

```sh
swift "$source_dir/xiangqi_ink.swift" /path/to/Kaiti.ttc
cp XiangqiInk.png "$source_dir/../../Resources/Assets.xcassets/XiangqiInk.imageset/"
.venv/bin/python "$source_dir/casework.py" xiangqi --threads 6 --samples 10
usdchecker Art/Vermilion.usdz
```

Check the tray order and lettering before copying the new Vermilion.usdz.
The shared Home and game selector emblem `XiangqiPair` is a separate
transparent Blender render of 帥 and 將. Review it whenever the lettering
changes. Lettering alone leaves the blank playing meshes unchanged.

### Automated checks

From this directory, use Python 3.13 in a separate environment from Blender
and install `python -m pip install -r requirements.txt`. Then run

```sh
python -m unittest -v test_artwork
python verify.py
python gallery.py --output /tmp/board-gallery
```

The pull request artwork workflow runs these checks without Apple signing
credentials. Its downloadable HTML contains the recorded simulator views
and the current mobile image strip. The job verifies the asset bindings,
mesh sizes, fallback palette, visible silhouettes, distinct tiles and
colors, and compares the source and asset digests against `approved.json`.
For Xiangqi, the verifier samples each case face through its exported UVs,
checks the ink color and requires over 80% overlap with the matching stamp
using intersection over union. The project targets for median contrast over the middle half of each axis
are 4.5 for ranks and red lettering, and 3.0 for seat symbols. Spot checks
on a headset are still needed for reflected light, depth and gaze.

### Native visual regression

Use the project's isolated QA app, device locks and sequential launcher.
For the portrait QA 18 Pro and 13-inch iPad run the following tests, then
export each result with `xcrun xcresulttool export attachments` into separate
directories. Use a single run of each test per directory.

* BoardRoundTests/testFourSeatArtworkWithVisibleAndHiddenRanks
* GomokuFlowTests/testPlayingSetArtworkAndBoardTargets
* GoFlowTests/testThirteenLineTabletopPosition

Use the QA Vision Pro simulator with the standard centered viewpoint and
Simplified Chinese. Keep the isolated host fixture and a fresh test UUID.
Save the six `YASHI_SCENE=home` views using `YASHI_CASE` set to each lower-case
game key, as `home-<key>.png`. Capture `YASHI_SCENE=<key>Tilt` as
`vision-<key>.png`, plus `junqiTeamsTilt` as `vision-junqiTeams.png`.
Capture each unmodified game key in window mode as `window-<key>.png`.
Use the same start position, language and orientation in both modes.
Capture `goScoringTilt` in both modes as `window-goScoring.png` and
`vision-goScoring.png`. The check inspects the light cross and red fill
on the marked black stone at the original resolution.
Keep the original 3840 × 2160 images. The native Xiangqi check samples
the red general’s ink ring before scaling, including the two arcs at risk
of occlusion in spatial mode. Check framing first if this fails.
For each tilt capture, pass `-board.display.test.<UUID> free` as launch
arguments using the same UUID as `BOARD_HOST_TEST`. With no saved choice
the app opens in Window Board, which does not apply the spatial tilt.
Wait for all models and the case hinge to settle. Use synthetic positions
only. Do not include real passthrough imagery or personal data.

```sh
python captures.py --phone "$PHONE" --ipad "$PAD" --vision "$VISION" --output "$CANDIDATE"
python gallery.py --captures "$CANDIDATE" --output "$GALLERY"
```

The comparison reports a framing mismatch or more than 1% changed pixels
at a tolerance of 32 per color channel. Review the actual board, markings,
selected moves and concealed positions, even when the check passes. If the
camera moved, recapture before comparing. Keep raw captures outside Git.
Before a new view has an approved reference, the gallery shows a pending
cell or labels the supplied first capture for review. A missing requested
capture still fails comparison after the gallery is written. The gallery
never records approvals. The separate verifier requires every reference
and an exact match to the reviewed fingerprints.

### Checking the mode switch

Record the six YashiFlowTests/testAttachedStrip… cases on the shared QA
Vision Pro simulator. Keep one continuous, centered landscape excerpt per
game from the upright window through the return to it. Exclude app launches
and exits. Retain the native cadence, including long frame intervals.

```sh
python transition_check.py /path/to/excerpts/*.mp4 \
  --chess-opening /path/to/excerpts/Trip-chess.mp4 \
  --star-opening /path/to/excerpts/Trip-star.mp4 \
  --junqi-opening /path/to/excerpts/Trip-junqi.mp4
```

Requires ffmpeg. Use the optional chess flag only for the centered 16:9
opening from testAttachedStripChess. It samples detail inside the occupied
ranks to catch frames that retain shadows while the pieces vanish. Use
the Star flag for the centered six-player testAttachedStripStar opening.
It measures white symbol coverage across the side camps, including runs
of consecutive frames in which only the colored marbles remain. It cannot
prove that each individual shape is correct. The Junqi flag checks the
second half of a centered testAttachedStripJunqi round trip for disappearing
gold stars on the green tile backs and the whole trip for loss of dark
tile bodies. Use the opening position without flips
and include the full return in the second half. Frame indices start at zero.
Other cameras, positions and crops need separate calibration. Check the
source timestamps too. A recording gap may hide a brief interruption.

For the stationary fallback, record the centered 16:9
`testBlockedXiangqiLiftPlacesOnePlayableBoard` fixture. Pass a separate
clip from one second before switching to three seconds after the tap as
`--stationary-xiangqi /path/to/Stationary.mp4`. The check measures the
wood visible in both poses to catch frames that show only floating labels.
It also locates the change of pose from the width of the light wood playing
surface and checks the front edge from the first detected tabletop frame.
Include both poses and end before returning to the window. An edge alert
can occur even when the printed grid and pieces stay visible. Inspect the
flagged frames and their timestamps to distinguish a late edge from a
later interruption.
Keep this clip outside the six regular round trips.

For any of the six games, use `python transition_check.py --stationary-entry /path/to/entry/*.mp4`
to check a rejected flight. Start with the window visible and end on the
settled tabletop before switching back. A return can animate even if the
outbound flight was unsafe, so check that motion separately.

For Reduce Motion, use `python transition_check.py --reduce-motion /path/to/reduced/*.mp4`.
Keep the camera centered at 16:9 and the position unchanged. Trim each
round trip so its first and last frames show the window, with the settled
tabletop at the midpoint. The check flags frames at least half the distance
between those two views from both of them. This catches sustained gaps,
including floating labels that retain some board color. It also checks
for a window flashing back during the tabletop interval and compares
the two ends of the front rail against the settled view. Inspect flagged
frames and check individual pieces separately. Never use this option
on animated flights, where intermediate frames are expected.

The check looks for a sudden change in the center of the
board that reverses on the next frame, such as the unprinted slab briefly
showing through. Inspect the reported frame and its two neighbours if a
clip fails. Also inspect both directions for alignment, transparency and
lost input. A slow fade or multiple bad frames can evade this check.

### Reviewing baselines

For an intentional change, replace only reviewed JPEGs in `References`,
run `python verify.py --record` and inspect the manifest diff with the assets.
The record command never runs in CI. It records the supplied files and
does not itself rerun Blender or a simulator.
