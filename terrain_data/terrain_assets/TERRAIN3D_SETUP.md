# Terrain3D Setup — heightmap + textures

Files in this folder, and exactly what to do with them in Godot.
Targeting Terrain3D **v1.x** (latest stable). The terrain *data* lives in a
Data Directory that Terrain3D's C++ plugin writes — it can't be handed to
you as a `.tscn`, so the workflow is: import this heightmap, then assign
these textures. 15 minutes, mostly clicking.

## Files

- `heightmap_1024.exr` — 1024×1024, 32-bit float. **Use this one to import.**
- `heightmap_1024.r16` — same data as raw 16-bit (little-endian). Backup if
  the EXR path gives you trouble; on import you must type width/height = 1024.
- `heightmap_preview.png` — just to look at. **Do NOT import this** (8-bit
  PNG terraces badly — Terrain3D will warn you).
- `grass_alb_ht.png`  + `grass_nrm_rgh.png`  — texture set, id 0 (flat/base)
- `rock_alb_ht.png`   + `rock_nrm_rgh.png`   — texture set, id 1
- `cliff_alb_ht.png`  + `cliff_nrm_rgh.png`  — texture set, id 2 (slopes)
- `dirt_alb_ht.png`   + `dirt_nrm_rgh.png`   — texture set, id 3 (paths)

The `_alb_ht` files pack **albedo in RGB, height in alpha**. The `_nrm_rgh`
files pack **normal in RGB, roughness in alpha** — Terrain3D's exact format,
so you can skip the Pack Textures step and import them directly.

## 1. Install Terrain3D (if you haven't)

AssetLib → search "Terrain3D" → install → enable in Project Settings ▸
Plugins. (It's a GDExtension, so restart Godot after enabling.)

## 2. Make the terrain node

1. New 3D scene, add a **Terrain3D** node.
2. In the inspector, next to **Data Directory**, click and create a new
   folder, e.g. `res://terrain_data/`. This is where regions get written.
3. Copy this whole `terrain_assets` folder into your project (e.g.
   `res://terrain_assets/`) so Godot imports the images.

## 3. Import the heightmap

1. Select the Terrain3D node. In the scene tree below it, click the
   **Importer** (Terrain3DImporter) — or open the **Terrain3D ▸ Import** tab
   at the top of the viewport.
2. Set **Height File Name** to `res://terrain_assets/heightmap_1024.exr`.
3. **Height Offset** = 0. **Height Scale** controls how tall the mountains
   are — start around **150** (metres). Raise for dramatic peaks, lower for
   gentle hills.
4. Position = (0,0,0). Click **Run Import**. Watch the console; takes
   ~10–30s. You should see the terrain appear.

> If you use the `.r16` instead: same steps, but you must set the import
> width/height to **1024 × 1024** since raw files don't store dimensions.

## 4. Assign the textures

1. Select the Terrain3D node → **Assets** (Terrain3DAssets) in the inspector.
2. Expand **Texture List**. Add 4 entries (the + button).
3. For each entry, set:
   - id 0 → Albedo Texture = `grass_alb_ht.png`, Normal = `grass_nrm_rgh.png`
   - id 1 → `rock_alb_ht.png`  / `rock_nrm_rgh.png`
   - id 2 → `cliff_alb_ht.png` / `cliff_nrm_rgh.png`
   - id 3 → `dirt_alb_ht.png`  / `dirt_nrm_rgh.png`
4. Give each a Name so they're easy to find when painting.

If Godot complains about the image format on import, double-click each PNG in
the FileSystem, set **Mode = VRAM Compressed** (or High Quality / BPTC), and
**Reimport**. All four albedo files are the same size, as Terrain3D requires.

## 5. Auto-texture by slope (grass on flats, cliff on steep)

This is the bit that makes it look right without hand-painting everything:

1. Select Terrain3D → **Material** → enable **Auto Shader**.
2. Set **Auto Base Texture** = 0 (grass) and **Auto Overlap Texture** = 2
   (cliff). Now flat areas get grass, steep faces get cliff, automatically,
   following the slope of the heightmap you imported.
3. Tune **Auto Slope** (how steep before it switches) and **Auto Height
   Reduction** to taste.

Then hand-paint the exceptions: use the **Paint** tool to brush **rock**
(id 1) onto mountain shoulders and **dirt** (id 3) for trails through the
grassland and along the riverbed that runs through the map.

## 6. Forested areas

Terrain3D has a built-in **Instancer** for foliage (trees, grass, rocks) with
LODs — that's how you do forests, not by placing thousands of nodes.

1. Select Terrain3D → top viewport menu **Terrain3D ▸ (Instancer/Assets)** →
   in **Assets**, expand **Mesh List** and add a Mesh Asset.
2. Assign a tree model (a simple `.glb` — or even a Godot box/cylinder mesh
   to start). Set its LODs / scale / random rotation range.
3. Switch the tool mode to **Instancer / Foliage paint**, pick your tree mesh,
   and paint the forested zones. The map has natural basins (south-west
   grassland and the river valley) that read well as forest.
4. Density, scale jitter, and slope limits are on the instancer settings —
   keep density modest near cliffs so trees don't grow out of rock faces.

For a quick first forest: one tree mesh, paint two or three clusters in the
low grassland, and let the auto-shader handle the ground under them.

## Notes on the heightmap design

It's built so the auto-shader has something to work with:
- **South-west** is low, flat grassland (walkable plains).
- **North-east** rises into ridged mountains with steep cliff faces.
- A **meandering valley/riverbed** cuts through — a natural flat corridor for
  a path or a forest.
- Height range is normalised 0–1, so your **Height Scale** on import is what
  sets the real-world metres. 150 is a good start.

## Swapping in real textures later

These are simple procedural placeholders — fine under lighting and distance,
but not photoreal. When you want better ground, grab CC0 PBR sets from
ambientCG / Poly Haven (albedo, normal, roughness, height as separate files),
then use Terrain3D's **Terrain3D ▸ Pack Textures** tool to channel-pack them
into the same two-file layout, and replace the entries in the Texture List.
