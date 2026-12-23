# Third-party assets

Downloaded by `tools/fetch_assets.py`. None are stored in git.

| Asset | Used for | Source | Licence |
|---|---|---|---|
| Asphalt026C, PavingStones128, Concrete034, Bricks090, PaintedPlaster017 | Surfaces | https://ambientcg.com | CC0 1.0 |
| fire_hydrant, concrete_road_barrier, metal_trash_can, street_lamp_01, wooden_crate_01, Barrel_01, painted_wooden_bench, planter_box_01 | Props | https://polyhaven.com | CC0 1.0 |
| Sofa_01, GothicBed_01, Television_01, CoffeeTable_01, potted_plant_01, CashRegister_01, metal_office_desk, metal_tool_chest, old_tyre | Interiors | https://polyhaven.com | CC0 1.0 |
| PavingStones136, Concrete042A, Bricks097, Grass004, Bark012, LeafSet024 | Pavements, walls, lawns, trees | https://ambientcg.com | CC0 1.0 |
| Downtown City MegaKit (Standard), by Quaternius | City buildings and doors | https://quaternius.itch.io/downtown-city-megakit | CC0 1.0 |
| qwantani_afternoon_puresky | Sky | https://polyhaven.com | CC0 1.0 |
| MakeHuman system assets (skin, hair, eyes, clothes) | Characters | https://static.makehumancommunity.org/assets/assetpacks.html | CC0 1.0 |
| MakeHuman clothing packs shirts01, pants01, suits01, shoes01 (James wears a polo shirt and cargo trousers from these) | Character outfits | https://static.makehumancommunity.org/assets/assetpacks.html | CC0 1.0 |
| Universal Animation Library (Standard), by Quaternius | Character animations | https://opengameart.org/content/universal-animation-library | CC0 1.0 |

## Supplied by the player (never stored in git)

| Files | Used for | Notes |
|---|---|---|
| `assets/incoming/mason/`: textures taken from `mason.mhpkg` (an Epic MetaHuman) and a reference render `reference.png` | James's face, beard and hair colour | MetaHuman content is under Epic's licence, not CC0. Check its current terms before giving the app to anyone else. The built app contains textures made from these files. |

Without these files, `tools/build_characters.py` still builds James, with the stock MakeHuman face.

## Tools used to build assets

MPFB (MakeHuman for Blender) generates the body mesh and rig. It is a build tool; its code is not shipped in the game.
