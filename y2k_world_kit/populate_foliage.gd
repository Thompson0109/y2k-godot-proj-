@tool
extends EditorScript
##  Y2K FOLIAGE POPULATOR  ---------------------------------------------------
##  Densely scatters your registered tree + grass mesh assets across EVERY area
##  outside the city and suburb, using the Terrain3D instancer API. Slope-aware,
##  skips water, and stays clear of the road corridors so the tool-drawn roads
##  have open ground.
##
##  PREREQ: run terrain_import.gd FIRST (the terrain must be sculpted, because
##  this samples ground height). Mesh assets must be registered in the Asset
##  Dock with the IDs below (they already are in your main.tscn).
##
##  RUN: open main.tscn, open this file, File ▸ Run. Then save the scene —
##  the instances are stored in your Terrain3D region files.
##  Re-running ADDS more; to clear first, in the Asset Dock select a mesh and
##  Ctrl+Shift+LMB on the terrain, or use instancer.clear_by_mesh(id).
## ---------------------------------------------------------------------------

const LAYOUT_PATH := "res://y2k_world_kit/world_layout.json"
const PATHS_PATH := "res://y2k_world_kit/paths.json"

# mesh asset IDs as registered in main.tscn
const TREE_IDS := [8, 9, 10, 11, 12, 13, 14, 15]   # tree01..tree08
const GRASS_IDS := [1, 2, 3, 4, 5, 6, 7]           # grass01..grass07

# tuning
const TREE_STEP := 7.0         # grid spacing for tree candidates (m)
const TREE_CHANCE := 0.85
const GRASS_STEP := 4.0
const GRASS_CHANCE := 0.6
const TREE_MAX_SLOPE_DEG := 42.0
const GRASS_MAX_SLOPE_DEG := 55.0
const WATER_Y := 0.6           # don't plant at/below this height (beach+sea)
const ROAD_CLEAR := 7.0        # keep this far from road centrelines (m)

func _run() -> void:
	var root := get_scene()
	if root == null:
		push_error("[Foliage] Open main.tscn first."); return
	var terrain := _find_terrain(root)
	if terrain == null:
		push_error("[Foliage] No Terrain3D node found."); return
	var data = terrain.get("data")
	if data == null and terrain.has_method("get_data"): data = terrain.get_data()
	var inst = terrain.get("instancer")
	if inst == null and terrain.has_method("get_instancer"): inst = terrain.get_instancer()
	if data == null or inst == null:
		push_error("[Foliage] Terrain3D has no data/instancer yet — run terrain_import.gd and save first.")
		return

	var meta := _read_json(LAYOUT_PATH)
	var N: int = int(meta.get("meta", {}).get("world_size", 1024))
	var zones: Dictionary = meta.get("zones", {})
	var exclude := [zones.get("urban", {}), zones.get("suburb", {})]
	var road_pts := _gather_road_points()

	var rng := RandomNumberGenerator.new(); rng.seed = 1337

	# accumulate transforms per mesh id
	var tree_x := {}; for id in TREE_IDS: tree_x[id] = []
	var grass_x := {}; for id in GRASS_IDS: grass_x[id] = []

	# ---- trees -------------------------------------------------------------
	var ti := 0
	var x := 0.0
	while x < N:
		var z := 0.0
		while z < N:
			var px := x + rng.randf_range(-TREE_STEP * 0.4, TREE_STEP * 0.4)
			var pz := z + rng.randf_range(-TREE_STEP * 0.4, TREE_STEP * 0.4)
			z += TREE_STEP
			if rng.randf() > TREE_CHANCE: continue
			if _in_any(px, pz, exclude): continue
			if _near_road(px, pz, road_pts, ROAD_CLEAR): continue
			var h: float = data.get_height(Vector3(px, 0, pz))
			if is_nan(h) or h < WATER_Y: continue
			if _slope_deg(data, px, pz) > TREE_MAX_SLOPE_DEG: continue
			var s := rng.randf_range(0.8, 1.2)
			var b := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3(s, s, s))
			var id = TREE_IDS[ti % TREE_IDS.size()]; ti += 1
			tree_x[id].append(Transform3D(b, Vector3(px, h, pz)))
		x += TREE_STEP

	# ---- grass -------------------------------------------------------------
	var gi := 0
	x = 0.0
	while x < N:
		var z := 0.0
		while z < N:
			var px := x + rng.randf_range(-GRASS_STEP * 0.4, GRASS_STEP * 0.4)
			var pz := z + rng.randf_range(-GRASS_STEP * 0.4, GRASS_STEP * 0.4)
			z += GRASS_STEP
			if rng.randf() > GRASS_CHANCE: continue
			if _in_any(px, pz, exclude): continue
			if _near_road(px, pz, road_pts, ROAD_CLEAR - 2.0): continue
			var h: float = data.get_height(Vector3(px, 0, pz))
			if is_nan(h) or h < WATER_Y: continue
			if _slope_deg(data, px, pz) > GRASS_MAX_SLOPE_DEG: continue
			var s := rng.randf_range(0.8, 1.2)
			var b := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3(s, s, s))
			var id = GRASS_IDS[gi % GRASS_IDS.size()]; gi += 1
			grass_x[id].append(Transform3D(b, Vector3(px, h, pz)))
		x += GRASS_STEP

	# ---- push to instancer via MultiMesh -----------------------------------
	var total := 0
	for id in TREE_IDS:
		total += _add(inst, id, tree_x[id])
	for id in GRASS_IDS:
		total += _add(inst, id, grass_x[id])

	# rebuild MultiMeshInstance3Ds
	for m in ["update_mmis", "force_update_mmis"]:
		if inst.has_method(m):
			inst.call(m); break

	print("[Foliage] Placed ", ti, " trees + ", gi, " grass = ", total,
		" instances. Save the scene to keep them.")

# ---------------------------------------------------------------------------
func _add(inst, mesh_id: int, xforms: Array) -> int:
	if xforms.is_empty(): return 0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()           # dummy; instancer renders via the asset's own mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	inst.add_multimesh(mesh_id, mm, Transform3D(), false)
	return xforms.size()

func _slope_deg(data, x: float, z: float) -> float:
	var h := float(data.get_height(Vector3(x, 0, z)))
	var hx := float(data.get_height(Vector3(x + 2.0, 0, z)))
	var hz := float(data.get_height(Vector3(x, 0, z + 2.0)))
	if is_nan(hx) or is_nan(hz): return 90.0
	var grad := max(abs(hx - h), abs(hz - h)) / 2.0
	return rad_to_deg(atan(grad))

func _in_any(x: float, z: float, rects: Array) -> bool:
	for r in rects:
		if r.is_empty(): continue
		var xr: Array = r["x"]; var zr: Array = r["z"]
		if x >= float(xr[0]) - 6 and x <= float(xr[1]) + 6 and z >= float(zr[0]) - 6 and z <= float(zr[1]) + 6:
			return true
	return false

func _near_road(x: float, z: float, pts: Array, clear: float) -> bool:
	var c2 := clear * clear
	for p in pts:
		var dx: float = x - p.x; var dz: float = z - p.y
		if dx * dx + dz * dz < c2:
			return true
	return false

func _gather_road_points() -> Array:
	var out := []
	var d := _read_json(PATHS_PATH)
	for key in d.keys():
		for p in d[key]:
			out.append(Vector2(float(p[0]), float(p[2])))  # x, z
	return out

func _read_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return {}
	var d = JSON.parse_string(f.get_as_text())
	f.close()
	return d if d is Dictionary else {}

func _find_terrain(n: Node) -> Node:
	if n.get_class() == "Terrain3D":
		return n
	for c in n.get_children():
		var r := _find_terrain(c)
		if r: return r
	return null
