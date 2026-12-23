# OpenRoad: build plan

Status: **approved**; milestone 1 built. At your request the city (milestone 3) was brought forward; map, waypoints, A* and minimap from that milestone are still to do, as is day/night.

After the sharpness and realism pass (on battery, 5.1 M triangles): about 43 FPS, 1% low 37 with "Sharper picture" on (2304 wide, the default); 54 FPS, 1% low 48 with it off. Below the 60 target when on.

Before that pass (empty of people and cars): about 61 FPS, 1% low 46 to 51, peak memory 2.8 GB, 4.3 M triangles per frame on average. **Triangles are over the 2.0 M budget** and need work before traffic and pedestrians arrive.

Decisions from your review:
- Any downloadable models may be used, favouring detail, as long as the licence allows it.
- Dialogue gets **voices** as well as subtitles. Plan: generate the lines offline with a permissively licensed neural text-to-speech model (candidate: Kokoro, Apache 2.0) and ship the audio files. To be proven in milestone 4. There is still no lip sync.
- You review visuals after each milestone and tell me what to improve.

## 1. Your machine

| Item | Value |
|---|---|
| Model | MacBook Pro (Mac14,10, 16"), has fans |
| Chip | Apple M2 Pro, 12 CPU cores (8 performance, 4 efficiency) |
| GPU | 19 cores, Metal 4 |
| RAM | 16 GB unified (shared by CPU and GPU) |
| Display | 3456 x 2234 Liquid Retina XDR |
| macOS | 27.0.1 (26A434) |
| Free disk | 127 GB |
| Tools present | Xcode 27.2, Homebrew, Python 3, ffmpeg |
| Tools missing | Godot, Blender, git-lfs |

This is not a fanless Air, so sustained thermal throttling is a minor risk. Battery and Low Power Mode will still cut performance, so targets apply **on mains power**.

## 2. Engine and language

**Godot 4.8 (standard build), Forward+ on Metal, GDScript.**

- Scenes, scripts and resources are text files I can edit and you can diff.
- Small install, no account, MIT licence, clean `.app` export.
- The hardware does not justify anything heavier. Unreal would look better out of the box, but its binary assets and editor-driven workflow would make me much less effective, and 16 GB is tight for it.
- C++ (GDExtension) only where a profiler shows GDScript is the bottleneck, or for a macOS feature Godot lacks. No C#, so no .NET install.
- Jolt for physics. Vehicles use my own raycast-wheel model, not `VehicleBody3D`, which is too limited for distinct handling.

Setup in milestone 1: `brew install --cask godot blender`, `brew install git-lfs`, and the Godot macOS export templates.

## 3. Performance budget

Frame budget at 60 FPS is 16.6 ms. These are starting limits, checked against real measurements from milestone 1 on.

| Metric | Target / limit |
|---|---|
| Frame rate | 60 FPS target. Never below 30 (1% low) |
| 3D render resolution | 1728 x 1117, upscaled with MetalFX to 3456 x 2234. UI at native |
| Draw calls per frame | ≤ 2,500 including shadow passes |
| Triangles per frame | ≤ 2.0 million including shadow passes |
| Texture size | 2K maximum, 1K typical, 4K only for tiling atlases if justified |
| Texture memory | ≤ 2.0 GB |
| Total process memory | ≤ 5 GB |
| Active pedestrians and NPCs | 40, of which 15 at full animation and AI rate |
| Active vehicles | 25, of which 8 with full physics. Distant traffic follows lanes kinematically |
| Police at maximum wanted level | 6 cars, 12 officers (counted inside the limits above) |
| Simultaneous ragdolls | 6 |
| Real-time lights with shadows | Sun plus 4 |
| `.app` size | ≤ 3 GB |

Presets: **Low** (lower render scale, short shadows, fewer NPCs), **High** (default, table above), **Ultra** (higher render scale, 30 or 60 FPS).

## 4. Architecture

```
project.godot
src/
  core/      game state, events, input router, settings, save
  player/    James: movement state machine, camera, cover, interaction
  vehicles/  wheel/tyre model, damage, fuel, theft
  ai/        pedestrians, traffic, staff, police, perception
  combat/    weapons, health, armour, ragdolls
  world/     city builder, road graph, chunk streaming, day/night, interiors
  nav/       bidirectional A*, route following
  economy/   cash, inventory, shops, robberies, minigames
  mission/   mission state, checkpoints, dialogue runner, cinematics
  ui/        HUD, map, minimap, menus, weapon wheel, prompts
data/        city layout, weapons, vehicles, items, dialogue (JSON)
assets/      incoming/ (your raw files), processed/, LICENSES.md
tests/       headless unit tests and benchmark scenes
tools/       Blender and Python asset-processing scripts
```

**One source of truth for the city.** A road layout data file generates the road meshes, traffic lanes, traffic lights, road graph, minimap and full map. They cannot drift apart.

**Streaming.** The city is split into 125 m chunks loaded around the player. Buildings use automatic mesh LOD, visibility ranges, MultiMesh instancing for repeated props and occlusion culling. Interiors load as you approach, with no loading screen.

**Simulation LOD (the "simulation bubble").** What you see and what is simulated are handled separately, by distance from James:

| Ring | Distance | Visuals | NPCs, traffic and systems |
|---|---|---|---|
| Near | 0 to 100 m | Full detail, collisions, interiors | Full AI, animation and physics |
| Middle | 100 to 250 m | Reduced mesh detail | Few agents, updated slowly; traffic follows lanes without physics |
| Far | beyond 250 m | Merged low-detail buildings (HLOD) | None |

- Distances are starting values, tuned by measurement.
- NPCs and cars appear and disappear out of your view, so they do not pop into existence in front of you.
- Police chasing you and mission characters are never simply deleted. Far away they are kept as a small record (position and state) and restored when you get close.

**Lighting.** Physical sky and moving sun for day/night, screen-space ambient occlusion outdoors, baked light for interiors. Full dynamic global illumination is off by default because of its cost.

**AI.** State machines (idle, routine, alert, flee, fight, search, arrest), navigation meshes on foot, lane graph for traffic. Distant agents update less often.

**Routing.** My own bidirectional A* on a directed road graph.
- Heuristic: straight-line distance (admissible and consistent).
- Balanced potentials for the two searches: `p_f(v) = (h_to_target(v) − h_from_source(v)) / 2` and `p_r = −p_f`.
- Stop when `top_key_forward + top_key_reverse ≥ best_path_length`.
- The reverse search walks incoming edges, so one-way streets are respected.
- Tests compare cost and path validity with Dijkstra on 10,000+ random pairs, including unreachable pairs and both ends on the same street.

**Saving.** Versioned JSON in Godot's local user folder, with checkpoints and manual slots. No database, accounts or keys.

## 5. Milestones

Each ends playable, tested, measured against section 3 and committed to git (remote: `github.com/Alioskillers/OpenRoad`, currently **public**). I then give you test steps and wait.

Because the repository is public, third-party files whose licence forbids redistributing them raw (Mixamo, possibly your city models) stay out of git, listed in `.gitignore`.

| # | Contents | You can check |
|---|---|---|
| 1 | Tool setup, git, movement, camera, DualSense and keyboard/mouse, remapping base, **Bluetooth rumble test**, `.app` export smoke test | Move around a test yard on USB and Bluetooth |
| 2 | Vehicle physics, 3+ handling classes, damage, fire, breakdown, fuel | Drive, crash and run dry on a test track |
| 3 | City, day/night, streaming, full map, waypoints, bidirectional A*, minimap | Set a waypoint and follow the route |
| 4 | Pedestrians, traffic, traffic lights, all 8 interiors with front and back doors, dialogue | Walk a populated city and enter buildings |
| 5 | Weapons, health, armour, ragdolls, wanted levels, police | Fight, get chased, escape, die or be arrested |
| 6 | Theft minigames, shops, cash, inventory, repair, refuel, robberies | Steal a car, shop, rob the bank |
| 7 | `docs/STORY.md` **for your approval first**, then the heist, cutscenes, checkpoints, 3+ endings | Play the mission from the phone call to the aftermath |
| 8 | Polish, optimisation, settings, final export, README, playtest checklist | Double-click `OpenRoad.app` |

I will draft the story after milestone 3, once the city and models exist, so you can review it while milestones 4 to 6 are built.

## 6. Assets

`assets/incoming/` is created and currently **empty**. I will inspect whatever you add for format, scale, polygon count, textures, rig and collisions.

| Need | Planned source | Licence |
|---|---|---|
| Road, wall, floor materials; skies | ambientCG, Poly Haven | CC0 |
| Street furniture, interior props | Poly Haven, Kenney, Quaternius | CC0 |
| City buildings | Your models; otherwise modular buildings generated by my Blender scripts | Yours / own work |
| James, NPCs, police | MakeHuman (MPFB add-on for Blender) | CC0 output |
| Animations | Quaternius animation library; gaps (cover, car entry, aiming) from Mixamo or hand-made | CC0 / Mixamo terms |
| Cars (original designs, no real brands) | Your models; otherwise Blender scripts | Yours / own work |
| Weapons | CC0 packs, else my own models | CC0 / own work |
| Sound effects | Kenney, CC0 sounds from Freesound, synthesis | CC0 |
| Music | CC0 tracks | CC0 |
| Fonts | Open-licence fonts | OFL |

Every file gets a source and licence entry in `assets/LICENSES.md`. If I need Mixamo or Sketchfab files, I will give you an exact download list. Placeholders are used until real assets arrive.

## 7. What will fall short, and the alternative

| You might expect | What you will get on this scope |
|---|---|
| GTA V visuals | A clean, consistent, realistic-leaning indie look. Lighting and materials will be the strongest part, faces and characters the weakest |
| Voice acting and lip sync | Synthetic voices with subtitles. No lip sync |
| Soft-body car damage | Localised mesh dents, detachable or swapped parts, smoke and fire |
| Large crowds and dense traffic | The limits in section 3, concentrated around you |
| Detailed interiors everywhere | The 8 listed interiors. Other buildings are closed |
| DualSense adaptive triggers | Analog triggers and rumble. Adaptive triggers are not built into Godot and are not in scope |

## 8. Risks

| Risk | Response |
|---|---|
| Realistic CC0 cars and characters are scarce, so styles may clash | Pick one art direction early; your models matter most here |
| DualSense rumble over Bluetooth may not work through Godot | Test in milestone 1. Fallback: small native extension using Apple's GameController framework |
| A city delivered as one large mesh has no road data | I trace the road layout by hand over it, or use it as scenery around my own roads |
| GDScript too slow for traffic and AI | Profile each milestone; lower update rates first, then move hot code to C++ |
| MetalFX or other new 4.8 features misbehave on macOS 27 | Fall back to FSR or plain scaling |
| MPFB may lag behind the newest Blender | Use an older Blender version for character export |
| Heist runs shorter than 30 minutes | Time each section in playtests; add playable variety (not longer travel) |
| I cannot feel the controller or judge "fun" | Automated tests and screenshots on my side; you test feel after each milestone |
