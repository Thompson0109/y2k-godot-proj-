# Y2K WORLD — Revision (fixing the issues you flagged)

Four problems, four fixes. Read this; it supersedes the road/foliage parts of the
earlier docs.

## 1. Roads no longer use the asset folder — tool-drawn only
`world_builder.gd` no longer places any Kenney road tiles (it skips every `road`
object). **All** roads are now drawn with **Godot Road Generator**, snapping to the
guides in `road_paths.tscn`, which now contains the *entire* network as `Path3D`
curves: city avenues + streets, suburb collector/stubs/cul-de-sac loops, the forest
pass, the mountain switchback, and the two connectors (27 guides total).

Workflow: open `road_paths.tscn`, copy the `RoadPaths` node into `main.tscn` as a
visible reference, add a RoadManager + RoadContainer, and lay RoadPoints on top of
each curve. Delete the reference node when done.

## 2. Roads don't cut into the mountain
The heightmap no longer carves flat corridors — the mountain is a clean natural form
again. Because of that, when you build the mountain road:
- On the mountain RoadPoints, set **Flatten Geo = OFF** (or margin 0) so the Road
  Generator's Terrain3D connector doesn't gouge the slope; let the road **drape** the
  surface instead.
- Re-import the terrain (`terrain_import.gd`) to get the uncut heightmap.
- If a draped switchback undulates too much for your taste, hand-smooth *only* the
  exact ribbon later with the Terrain3D Smooth brush (size 12, strength 0.2) — local,
  not a trench.

## 3. Auto-shader painting the wrong textures
Most likely your regions are in **manual** shading mode (they predate the autoshader),
so it ignores the autoshader and your old paint shows through.

Reliable fix (deterministic — recommended):
1. Terrain3D material → **disable Auto Shader**.
2. **Paint slot 0 (grass) over the whole map** — base layer.
3. Select the **Paint tool**, pick **slot 1 (rock)**, turn ON the **Slope Filter** and
   set it to roughly **25–90°**. Hold LMB and paint the mountain — rock lands only on
   the steep faces; benches stay grass. (Ctrl+LMB removes within the slope range.)
4. Beach: slot 3 (sand) on the waterfront, slot 2 (asphalt) under road footprints.

If you'd rather keep the autoshader, run `fix_autoshader.gd` (sets base=0 grass,
overlay=1 rock, slope=8), THEN select the **Autoshader tool** and paint the whole map
once to convert the manual-mode regions. The autoshader only works in regions you've
painted with that tool.

## 4. Everything outside the city/suburb is now densely planted
New `populate_foliage.gd` scatters your registered tree (IDs 8–15) and grass (IDs 1–7)
mesh assets across the **whole map except the urban and suburban rectangles**, via the
Terrain3D instancer API. It is slope-aware (trees ≤34°, grass ≤40°), skips water/beach
(below 0.6 m), randomises scale 0.8–1.2 and yaw, and stays ≥7 m clear of the road
centrelines so the tool-roads have open ground. Expect a few thousand trees + ~15–20k
grass, stored in your region files.

## RUN ORDER (do this in sequence)
1. Drop the updated `y2k_world_kit/` into `res://` (overwrite).
2. Open `main.tscn` → run **`terrain_import.gd`** (uncut terrain). Save.
3. Run **`world_builder.gd`** (buildings + props + zone tints — no roads). Save.
4. Run **`populate_foliage.gd`** (dense trees + grass everywhere outside the city). Save.
5. Texture pass: paint grass base, then slot 1 rock with the **slope filter** (fix #3).
6. Roads: lay Road Generator RoadPoints on the `road_paths.tscn` guides; mountain
   RoadPoints with Flatten Geo OFF.

## Honest notes
- The instancer/material API method names (`add_multimesh`, `update_mmis`,
  `set_auto_shader`) are taken from the Terrain3D docs and are version-sensitive. If
  `populate_foliage.gd` reports a missing method, tell me your Terrain3D version
  (Project → addons/terrain_3d) and I'll match the exact call.
- Foliage counts/densities are starting values — raise `TREE_CHANCE`/lower `TREE_STEP`
  at the top of the script for thicker forest, then re-run (clear first with
  `instancer.clear_by_mesh(id)` or Ctrl+Shift+LMB).
- I can't run Godot here, so these are logic-verified, not engine-tested.
