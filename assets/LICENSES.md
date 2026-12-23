# Third-party assets

Downloaded by `tools/fetch_assets.py`. None are stored in git.

| Asset | Used for | Source | Licence |
|---|---|---|---|
| Asphalt026C, PavingStones128, Concrete034, Bricks090, PaintedPlaster017 | Surfaces | https://ambientcg.com | CC0 1.0 |
| 94 scanned models (names below) | Furniture, shop goods, tools and street objects | https://polyhaven.com | CC0 1.0 |
| Wood049, Metal032, Fabric030 | Panelling and furniture built in Blender | https://ambientcg.com | CC0 1.0 |
| PavingStones136, Concrete042A, Bricks097, Grass004, Bark012, LeafSet024 | Pavements, walls, lawns, trees | https://ambientcg.com | CC0 1.0 |
| Downtown City MegaKit (Standard), by Quaternius | City buildings and doors | https://quaternius.itch.io/downtown-city-megakit | CC0 1.0 |
| qwantani_afternoon_puresky | Sky | https://polyhaven.com | CC0 1.0 |
| MakeHuman system assets (skin, hair, eyes, clothes) | Characters | https://static.makehumancommunity.org/assets/assetpacks.html | CC0 1.0 |
| MakeHuman clothing packs shirts01, pants01, suits01, shoes01 (James wears a polo shirt and cargo trousers from these) | Character outfits | https://static.makehumancommunity.org/assets/assetpacks.html | CC0 1.0 |
| Universal Animation Library (Standard), by Quaternius | Character animations | https://opengameart.org/content/universal-animation-library | CC0 1.0 |

Poly Haven models: all_purpose_cleaner, ammo_box, bar_chair_round_01, Barrel_01, baseball_bat, bench_vice_01, binoculars, bleach_bottle, bolt_action_rifle_7_62, boombox, can_rusted, cardboard_box_01, CashRegister_01, ceiling_fan, ceramic_vase_01, Chandelier_01, cigarette_pack, classic_laptop, ClassicConsole_01, cleaner_tin_01, CoffeeTable_01, concrete_road_barrier, croissant, crowbar_01, desk_lamp_arm_01, dining_chair_02, dining_table, drill_press_01, electric_stove, exterior_aircon_unit, fancy_picture_frame_01, fire_hydrant, food_apple_01, GothicBed_01, GothicCabinet_01, hand_truck, hanging_industrial_lamp, hatchet, jug_01, korean_fire_extinguisher_01, korean_public_payphone_01, lemon, long_life_food, lubricant_spray, machete, marble_bust_01, medical_box, metal_jerrycan, metal_office_desk, metal_tool_chest, metal_toolbox, metal_trash_can, mid_century_lounge_chair, modern_arm_chair_01, modern_ceiling_lamp_01, mounted_fluorescent_lights, multi_cleaner_bottle, oil_tin, old_military_compressor, old_tyre, outdoor_table_chair_set_01, painted_wooden_bench, painted_wooden_cabinet, painted_wooden_nightstand, planter_box_01, planter_box_02, plastic_bottle_gallon, portable_generator, potted_plant_01, potted_plant_02, potted_plant_04, russian_food_cans_01, rusted_wheel_rim_01, security_camera_01, service_pistol, Sofa_01, sofa_03, spray_paint_bottles, standing_chalkboard_01, Television_01, throw_pillows_01, tire_pump, tool_cart, trashbag, utility_box_01, utility_box_02, vintage_electric_kettle, vintage_microwave, wall_clock, water_manhole_cover, WetFloorSign_01, wine_bottles_01, wooden_crate_01, wooden_military_crate.

## Made for this project

The vehicles and these objects are original models built by scripts in `tools/`: fuel pumps, canopy and price sign, shop shelving, fridges, vending and cash machines, counters, vault door, lift doors, gun rack, kitchen unit, car lift, street lamps, traffic lights, bus shelter, mailbox, parking meter, bicycle rack, rope barrier and awnings.

## Supplied by the player (never stored in git)

| Files | Used for | Notes |
|---|---|---|
| `assets/incoming/mason/`: textures taken from `mason.mhpkg` (an Epic MetaHuman) and a reference render `reference.png` | James's face, beard and hair colour | MetaHuman content is under Epic's licence, not CC0. Check its current terms before giving the app to anyone else. The built app contains textures made from these files. |

Without these files, `tools/build_characters.py` still builds James, with the stock MakeHuman face.

## Tools used to build assets

MPFB (MakeHuman for Blender) generates the body mesh and rig. It is a build tool; its code is not shipped in the game.
