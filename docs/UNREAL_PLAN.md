# OpenRoad on Unreal Engine: port plan

Status (2026-12-24): approved. Milestone 1 (walk test) is built in `~/Developer/OpenRoadUnreal`
and packaged as `Build/Mac/OpenRoad.app`. **Go: continuing the port**, with Lumen off by
default. Milestone 2 (driving) is in progress: one car drives, with fuel and crash damage.
Still to do: refuel and repair, the other home cars, James seated in the car, engine sound.

Packaged app at 1728×1117, Low Power Mode off, two runs each (average / 1% low FPS):
Lumen off 72 / 64; Lumen on 51 / 42.

## Checked on this Mac (M2 Pro, 16 GB)

| Check | Result |
|---|---|
| Unreal Engine | 5.9.0 installed (45 GB). The 5.4 folder holds no usable engine. |
| C++ build with Xcode 27.2 | A minimal project compiled. |
| Scripted import | One game car (`impala.glb`) imported with its textures. |
| Library assets on disk | None found. |
| Free disk | 88 GB |
| Not yet checked | Frame rate, and packaging a `.app`. |

## What carries over

| Carries over | Has to be rebuilt |
|---|---|
| Blender scripts and the models they make (cars, props, James) | All game code (about 4,000 lines of GDScript) |
| `data/*.json`, story and design docs | Tests, menus, HUD, input mapping |
| Downloaded textures and sounds | City assembly, materials, vehicle and character setup |

The Godot game stays in this repository, untouched and playable.

## Risks

- **Frame rate.** Unreal's renderer is heavier than what we run now (58 FPS average).
  16 GB is below what Epic recommends for development. Target: at least 30 FPS.
- **Disk.** 88 GB is enough for this project, not for very large packs such as City Sample.
- **Licences.** The GitHub repository is public. Fab assets must never be committed to it.
- **Editor work.** Game logic will be C++. Some animation and vehicle setup may need
  clicks in the editor, which I will list step by step.

## Milestones

1. **Walk test.** James, camera, DualSense and keyboard, one street block.
   Package the `.app` and measure frame rate. **Decide here whether to continue.**
2. Driving: rig the cars for Chaos Vehicles, damage, fuel, repair.
3. City, interiors, street objects, map and GPS (bidirectional A* with tests).
4. NPCs and traffic.
5. Weapons, health, police.
6. Theft, shops, robberies.
7. Heist.
8. Polish and final `OpenRoad.app`.

The new project goes in `~/Developer/OpenRoadUnreal`, with downloaded assets kept out of git.
