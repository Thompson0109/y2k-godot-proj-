# Y2K WORLD — Production Pass (grey-box → final aesthetic)

Direct specs. Coordinates are world metres on the 1024² grid. Texture slots use the
Terrain3D Asset Dock IDs. You already have slot 0 `Grass` (Ground037) and slot 1 `main`
(Rock023) registered.

---

## 1. ROAD NETWORK OVERHAUL

### Addon
**Godot Road Generator** (TheDuckCow / Moo-Ack!, MIT, supports Godot 4.3–4.6) — Asset
Library asset `3379`, or clone `github.com/TheDuckCow/godot-road-generator`. It has a
**native Terrain3D connector** that flattens the terrain to the road with margin + falloff,
so it fixes connectivity *and* the steep-slope problem in one tool.

### Gaps in the current network
The grey-box used straight Kenney tiles only — fine for the flat **city grid** (keep those),
but the **forest S-curve, the mountain switchback, and the two inter-zone connectors** are
stepped tiles that don't tilt to follow grade. Replace those three with Road Generator splines.

### Link-up procedure
1. Enable the plugin, add a **RoadManager** to `main.tscn`, then a **RoadContainer** under it.
2. Open `y2k_world_kit/road_paths.tscn` — it contains four `Path3D` guides (`Forest_Path`,
   `Mountain_Switchback`, `Connector_ForestMtn`, `Connector_MtnWater`) whose `Curve3D`
   points are the exact centrelines. Copy a Path3D into your scene as a placement reference,
   then drop **RoadPoints** on top of its points.
3. **RoadPoint coordinates** (from `paths.json`) — place a RoadPoint at each:

   **Mountain switchback** (climbs 6→96 m; each row is one hairpin):
   ```
   (600, 6,  880) → (657, 21, 470) → (713, 36, 880) → (770, 51, 470)
   → (827, 66, 880) → (883, 81, 470) → (940, 96, 880)
   ```
   **Forest pass:** 9 control points along `Forest_Path` (z 360→770, x sweeps ±120).
   **Connectors:** `Connector_ForestMtn` 3 pts, `Connector_MtnWater` 3 pts — these weld
   Forest→Mountain and Mountain→Waterfront into the city loop.

4. **Width / cross-section** per RoadContainer (Style Guide = narrower than modern):
   | Road        | Lanes      | Lane width | Total carriageway |
   |-------------|-----------|-----------|-------------------|
   | City grid   | 2 (1 each way) | 3.0 m | ~6 m (keep tiles) |
   | Forest pass | 2          | 3.0 m     | ~6 m              |
   | Mountain    | 2 narrow   | 2.75 m    | ~5.5 m (cramped)  |
   | Connectors  | 2          | 3.0 m     | ~6 m              |

5. **Terrain3D connector** (the flatten step): add the connector node, assign your Terrain3D,
   enable **Flatten Geo** on the RoadPoints, set **margin ≈ 2 m**, **falloff ≈ 6 m**. Hit
   **Roads ▸ Refresh Roads**. Where a hairpin still floats, enable **Raytracing mode = Both**
   in the connector settings, then run the **Terrain3D Smooth brush** (size 30, strength 0.3)
   over the seam.

### Manual flatten fallback (if you skip the connector on any segment)
Terrain3D ▸ Sculpt ▸ **Flatten** op: brush **size 14**, **strength 0.5**, set the flatten
**height** to the RoadPoint's Y, drag along the centreline. Follow with **Smooth** (size 20,
strength 0.25) on the shoulders. The heightmap already pre-cut a ~10–11 m corridor along
these paths, so this is cleanup, not bulk carving.

---

## 2. MATERIAL MAP (Terrain3D texture layers)

Register these in the Asset Dock (Textures tab). Keep albedo at **256–512 px + nearest
filter** for the PS2 crunch (set Terrain3D material **Texture Filtering = Nearest** or
Nearest+Mipmap). All sources are **CC0 from ambientCG** (same library as your Rock023 /
Ground037).

| Slot | Asset (ambientCG) | Layer role     | UV scale | Roughness | Zones |
|------|-------------------|----------------|----------|-----------|-------|
| 0    | Ground037 *(have)* | Grass / forest floor base | 0.10 | 0.90 | Suburb, Forest |
| 1    | Rock023 *(have)*   | Mountain rock / cliff     | 0.08 | 0.95 | Mountain (overlay) |
| 2    | **Asphalt** (Asphalt category, e.g. Asphalt006/012) | City road + curb | 0.12 | 0.80 | Urban, Waterfront |
| 3    | **Ground027 / Sand** | Beach / waterfront | 0.10 | 0.85 | Waterfront |
| 4    | **Grass004**       | Lush forest detail blend  | 0.14 | 0.88 | Forest |
| 5    | **Cliff** (Rock/Cliff category) | Steep faces | 0.06 | 0.95 | Mountain (steep overlay) |

> Low-poly alt source if you want flatter/era-correct surfaces: **Kenney "Prototype/Brick/
> Roads" texture packs** (CC0) or **sharetextures.com**. Down-rez everything to 256–512.

### Paint sequence (Terrain3D ▸ Paint)
1. **Base fill the whole map** with slot 0 (Grass), brush size 80, opacity 1.0.
2. **Mountain auto-shader** (do this instead of hand-painting the slopes): in the Terrain3D
   **material**, enable **Auto Shader**, set **base = slot 0 (grass)**, **overlay = slot 1
   (rock)**. Select the **Autoshader tool**, paint over the mountain rectangle
   (X 556–992, Z 392–932). Rock now applies to steep faces automatically; benches stay grassy.
   For the sharpest peaks add slot 5 (Cliff) with the **Paint tool + Slope Filter ≥ 35°**.
3. **City/Suburb** (X 120–648, Z 80–340): Paint slot 2 (Asphalt) under the road footprints,
   brush size 20. Use the **Spray tool** alternating asphalt↔grass at the kerb line for the
   "grit" edge. Keep opacity high and **Jitter low (≤0.1)** so edges stay hard/PS2, not soft.
4. **Waterfront** (Z 900–1024): slot 3 (Sand), brush size 60, fade opacity toward the shore;
   dab slot 2 on the promenade strip.
5. **Forest floor** (X 96–500, Z 372–772): Spray slot 4 (Grass004) over slot 0 for variation,
   then Spray slot 2 (Asphalt) thinly along the road cut.

---

## 3. SCATTER RULESET (Terrain3D Instancer)

Configure each mesh asset in the Asset Dock (RMB ▸ Edit), then paint with the Instancer tool
using the slope filter (hold to paint within the slope range). Values below are the inspector
fields on **Terrain3DMeshAsset** + the tool's slope filter.

| Zone     | Mesh assets (you have these registered) | Density | fixed_scale | random_scale | height_offset | Slope filter | Brush | Cast shadow |
|----------|------------------------------------------|---------|-------------|--------------|---------------|--------------|-------|-------------|
| **Forest — canopy** | tree03, tree05, tree06 (dense cluster) | high (small spacing) | 1.0 | **±0.20** (gives the 0.8–1.2 variance) | 0.0 | 0–28° | size 70, dense passes | On |
| **Forest — ground** | grass01–04 | very high | 1.0 | ±0.25 | 0.0 | 0–30° | size 90 | Off |
| **Suburb — ornamental** | tree01, tree04 + tree-shrub | **low / sparse** | 1.0 | ±0.10 (manicured, uniform) | 0.0 | 0–10° | size 30, single dabs near houses | On |
| **Mountain — pines** | tree02 pine, sparse | low | 0.9 | ±0.20 | 0.0 | 0–30° (Alt-invert off) | size 50, lower slopes only | On |
| **Mountain — rock clusters** | (add a rock GLB asset, or reuse cliff bits) | medium clumps | 1.0 | ±0.30 (irregular) | −0.2 (sink slightly) | 20–55° | size 40, scatter on faces | On |
| **Mountain — scrub grass** | grass05–07 | sparse | 0.8 | ±0.20 | 0.0 | 0–35° | size 60, thin | Off |

Rules:
- **Forest = dense, clustered**, scale 0.8–1.2 → set `random_scale` ±0.20 with `fixed_scale` 1.0.
- **Suburb = sparse + manicured** → tight `random_scale` (±0.10), single-dab brush, only flat
  ground (slope ≤10°), placed ringing the cul-de-sacs (X 400–648, Z 80–332).
- **Mountain = irregular** → wide `random_scale` (±0.30) on rocks, keep density low so peaks
  read as bare silhouette. Hold the Instancer **slope filter to 20–55°** so rocks land on faces.
- Keep Urban foliage-free except grass dabs in cul-de-sac centres.

Tip: parent your hand-placed building shells under a **Terrain3D "snap-to-terrain" node** so
they stay grounded if you re-sculpt.

---

## 4. PERFORMANCE vs IMMERSION (fog + visibility blockers)

`zone_tint.gd` now also drives **exponential fog density** per zone on entry (already wired by
the builder). Tuned so the fog wall sits just past the intended view, hiding the map edge and
low-poly LOD pop while keeping near density high:

| Zone       | fog_density | Effect                                            |
|------------|-------------|---------------------------------------------------|
| Urban      | 0.012       | ~90–120 m wall, cool slate — hides far blocks     |
| Suburb     | 0.008       | airy, warm                                        |
| Forest     | 0.020       | tight green wall; trees + fog double-block views  |
| Mountain   | 0.005       | light — lets you see the verticality; ridges fade |
| Waterfront | 0.007       | teal; blends sea into sky at the horizon line     |

Layer two **physical visibility blockers** on top of fog (Style Guide):
- **Forest:** plant a continuous tree line one cluster-deep along the zone's outer edges
  (the canopy ruleset above already biases dense fill toward edges).
- **Mountain:** keep a ridge between the player path and the map boundary; the switchback
  benches already sit below the peak line, so the peak hides the void beyond.

Also in the Terrain3D material, for perf: disable **Macro Variation** and **Distance Noise**
if frames dip; drop foliage **lod0_range** from 128 → 96 m (already 128 on your assets) since
the fog hides the cull boundary anyway.

---

## Files in this pass
- `road_paths.tscn` — 4 Path3D/Curve3D centreline guides for Road Generator.
- `paths.json` — RoadPoint coordinate tables.
- `zone_tint.gd` — updated: now tweens fog density + colour + saturation per zone.
- `world_builder.gd` — updated palette includes per-zone fog density.
