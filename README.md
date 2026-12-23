# OpenRoad

A small original open-world crime game for macOS (Apple silicon), built with Godot 4.8.

**Current state:** milestone 1 (movement, camera, controller support) plus the city from milestone 3: about 1 km square, with 8 enterable places. No map, GPS, vehicles or people yet.

Pause > **Travel to…** jumps James to any of the 8 places.

## Build

```sh
brew install --cask godot blender
blender --online-mode --command extension sync
blender --online-mode --command extension install --enable blender_org.mpfb

python3 -I tools/fetch_assets.py            # download CC0 assets
blender -b --python tools/build_characters.py
godot --headless --import
```

Godot's macOS export template for 4.8 is also needed (Editor > Manage Export Templates).

```sh
godot --path .                                              # run
godot --headless --path . -s tests/run_tests.gd             # tests
mkdir -p build && godot --headless --path . --export-release macOS build/OpenRoad.app
build/OpenRoad.app/Contents/MacOS/OpenRoad -- --bench DIR   # benchmark into DIR
```

## Controls

| Action | Keyboard and mouse | DualSense |
|---|---|---|
| Move | W A S D | Left stick (tilt slightly to walk) |
| Look | Mouse | Right stick |
| Sprint | Shift | Cross (hold) |
| Walk slowly | Option (hold) | Slight stick tilt |
| Jump | Space | Square |
| Crouch | C | L3 |
| Centre camera | Middle click | R3 |
| Pause, settings, remapping | Esc | Options |
| Performance overlay | F3 | Create |

Remap any of these under Pause > Controls.

## Documents

- `docs/PLAN.md`: architecture, budget, milestones
- `docs/PLAYTEST.md`: what to check after each milestone
- `docs/DOWNLOADS.md`: optional models to download by hand
- `assets/LICENSES.md`: asset sources
