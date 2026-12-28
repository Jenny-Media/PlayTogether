# Vision Pro cases and game boards

Home uses six hinged cases. RealityKit applies the localized title and lighting, then animates the hinge independently for each window. Go uses GoTable.usdz. The other five games use BoardAtelier.usdz. Only the BoardGamesVision target bundles the USDZ models.

| Game | Home asset | Contents |
| --- | --- | --- |
| 五子棋 | MapleFive | Divided case with five slate stones on a maple rail |
| 围棋 | JuniperGo | Two walnut bowls |
| 跳棋 | AgateStars | Six wells, each with ten marbles |
| 中国象棋 | Vermilion | Two racks of sixteen inscribed pearwood pieces |
| 国际象棋 | RegentChess | Two fitted trays of carved figures |
| 军棋 | FieldBox | Two stacks of 25 concealed pieces with matching backs |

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

The Xiangqi outlines use STHeiti Medium on macOS. The preview renderer also uses Songti and two optional background plates. Run a single case with `--render both --art /path/to/plates --save` to render against loft.png and lake.png and save its Blender scene. Neither plate ships with the app.

The generator bakes diffuse illumination and color with the lid open, downsamples from 4096 to 2048 pixels square, then checks the embedded texture against the bake. Only copy verified USDZ files to Apps/BoardGames/Vision. Keep the mesh names and axes intact.

* The Z-up case is one unit wide. Case and Set share the base origin. Lid and the chess-only Upper are local to the rear hinge at (0, 0.295, 0.164). The lid opens to −1.78 radians.
* In Go, Set includes both walnut bowls and all 181 black and 180 white stones. The generator uses the approved positions and rotations from pour-716.json. It reduces tessellation below the surface, then joins the geometry. The device does no rigid-body simulation.
* In chess, Set includes the 16 light pieces in the base. Upper includes the 16 dark pieces in the lid. The localized name appears on the front rail.

BoardAtelier uses three extruded profiles and 28 reusable, grid-relative models. It shares the case sculpting and finishing functions. The exported pieces contain no position or hidden rank. SwiftUI supplies the markings and interaction targets using each viewer’s existing projection. RealityKit batches dense stone positions by color. Use the board and piece tests to verify the contact plane, texture bindings, instancing and hidden information.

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
