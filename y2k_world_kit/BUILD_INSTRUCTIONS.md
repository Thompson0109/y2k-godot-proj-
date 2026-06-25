# Y2K WORLD KIT — Build Instructions

Master block-out for the 5-zone world. This is an execution plan, not a tutorial.
Everything heavy (heightfield, every tile/building/prop transform) is precomputed.
You run two scripts and paint two texture passes.

World grid: **1024 × 1024 m**, single Terrain3D region, `vertex_spacing 1.0`, road
module **2 m** (Kenney City Kit). City pad is flat at **y = 0** so the player spawn
and road grid line up; elevation lives in Forest / Mountain / Waterfront.

---

## 0. Install

1. Copy the entire `y2k_world_kit/` folder into your project root, so paths resolve as
   `res://y2k_world_kit/...`.
2. Confirm `3rdPartyAssets/GLB format/` (the Kenney kit) is present — the builder loads
   road/prop GLBs from there. It already is in your project.

## 1. Addons (what does the procedural work)

- **Terrain3D** (already installed) — does the sculpting (heightmap import), texture
  painting, and **foliage instancing**. Terrain3D's instancer *is* your scatterer for the
  dense forest/mountain tree fill; you already have `grass01–07` + `tree01–08` registered in
  its Asset Dock.
- **No road-generator addon is used, by design.** A spline road tool (e.g. "Road Generator")
  produces smooth high-poly ribbons that fight the PS2 look and the 2 m grid. The Kenney tile
  + `MultiMeshInstance3D` approach in `world_builder.gd` is lower-poly, snaps to the grid, and
  is cheaper. If you later want curved hero roads, add a spline tool only for the mountain.
- Optional alternative scatterer: **ProtonScatter**. Not required — `world_builder.gd` already
  places hero trees/props from the layout. Use ProtonScatter only if you want runtime-random fill.

## 2. Run order

**A. Sculpt the terrain** — open `main.tscn`, open `y2k_world_kit/terrain_import.gd`,
`File ▸ Run`. The Terrain3D node reshapes into the 5 zones. Save the scene.

**B. Build the world** — open `y2k_world_kit/world_builder.gd`, `File ▸ Run`. A `World` node
appears containing `Roads` (batched MultiMeshes), `Props`, building shells, and `ZoneTints`.
Save the scene. Re-running wipes and rebuilds `World`, so iterate freely.

> If `terrain_import.gd` errors on `import_images`, use the manual fallback in §4.

## 3. Texture paint passes (Terrain3D ▸ paint mode)

Paint by world coordinate; zone rectangles are in `world_layout.json ▸ zones`.

| Zone        | X range    | Z range    | Texture        | Brush                                  |
|-------------|-----------|-----------|----------------|----------------------------------------|
| Urban       | 120–360   | 80–340    | `main`/concrete | size 60, full opacity, flat fill        |
| Suburb      | 400–648   | 80–332    | `Grass` (id 0)  | size 50, 80% opacity                    |
| Forest      | 96–500    | 372–772   | `Grass` (id 0)  | size 80, then dab `main` on the road cut |
| Mountain    | 556–992   | 392–932   | `main`/rock (id 1) | size 70, **slope ≥ 25°** auto-mask       |
| Waterfront  | full / 900–1024 | —     | `Grass` blended to bare | size 60, fade toward the shore    |

Mountain: enable the slope filter so rock paints the faces and grass stays on the benches.

## 4. Foliage instancing (the dense fill — Terrain3D ▸ Instancer)

Hero trees are already placed as MultiMesh by the builder to break sightlines along roads.
For the dense canopy:

- **Forest** (X 96–500, Z 372–772): paint `tree03`/`tree05`/`tree06` at brush size 60–90,
  density ~per your registered values, **height/slope limit** so nothing spawns on the road cut
  or on water. Layer `grass01–04` underneath at high density.
- **Mountain** (lower slopes only): paint `tree01` pines, slope limit ≤ 30°, sparse density —
  keep peaks bare for the "dramatic verticality" silhouette.
- Keep Urban/Suburb foliage-free except small `grass` dabs in the cul-de-sac centres.

Sightline rule (Style Guide): forest/mountain foliage exists to **block long views** and hide
low-poly LOD pop. Paint denser on ridgelines between the player and the map edge.

## 5. Manual heightmap import (fallback only)

If you prefer the GUI: open `addons/terrain_3d/tools/importer.tscn`, load
`res://y2k_world_kit/y2k_world_1024.r16`, set **Dimensions 1024 × 1024**,
**Height Scale = 168**, **Height Offset = −8** (maps the 16-bit range to −8…160 m),
position `(0, 0, 0)`, Run Import.

## 6. Per-zone colour identity

`zone_tint.gd` (auto-attached to each `ZoneTints/Tint_*` Area3D) lerps the active
`WorldEnvironment` toward a palette when the player enters:

- Urban — cool slate fog, slightly desaturated (industrial)
- Suburb — warm amber fog, **over-saturated** (nostalgic)
- Forest — green-shifted fog
- Mountain — cold blue-grey fog
- Waterfront — teal fog

It only writes `fog_light_color` + `adjustment_saturation`, so it coexists with your
DayNight / EnvironmentController sun-cycle. If `EnvironmentController` rewrites fog colour every
frame, gate that write so ZoneTint wins inside a zone (or move the tint values into the
controller's per-zone table).

## 7. Re-tuning

`gen_world.py` is the single source of truth for the heightfield and every transform. Edit the
`ZONES` table, road/building functions, or `mtn_peak`, re-run it (`python3 gen_world.py`), copy
the new `world_layout.json` + `y2k_world_1024.r16` back into `res://y2k_world_kit/`, and re-run
both editor scripts.

## Zone summary (gameplay-first flow)

| Zone        | Road logic                                        | Feel                        |
|-------------|---------------------------------------------------|-----------------------------|
| Urban Core  | 40 m grid, long straight avenues — high-speed     | dense, cramped intersections|
| Suburb      | collector + 4 cul-de-sac loops, dirt              | low-density, peaceful        |
| Forest Pass | one winding S-road, hero trees hugging it         | enclosed, view-blocked       |
| Mountain    | 6-leg switchback carved into benches, climbs ~150 m | dramatic verticality       |
| Waterfront  | straight promenade on the horizon line            | open, strategic skyline      |

All five are joined into one drivable loop: City → Forest → Mountain → Waterfront → City.
