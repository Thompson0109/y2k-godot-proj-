@tool
extends EditorScript
##  Y2K WORLD BUILDER  -------------------------------------------------------
##  HOW TO RUN:
##    1. Copy the whole `y2k_world_kit/` folder into your project root (res://).
##    2. Open main.tscn so it is the *currently edited scene*.
##    3. Open this file in the Script editor, then  File ▸ Run  (Ctrl+Shift+X).
##    4. A "World" node appears in main.tscn with every zone built. Save the scene.
##  Re-running deletes the old "World" node first, so it is safe to iterate.
##
##  Roads are batched into MultiMeshInstance3D (one per road type) so ~5k tiles
##  cost a handful of draw setups. Buildings are PS2 box shells with collision.
##  Props are instanced GLBs. Zone tint volumes drive per-zone colour identity.
## ---------------------------------------------------------------------------

const LAYOUT_PATH := "res://y2k_world_kit/world_layout.json"
const ZONE_TINT_SCRIPT := "res://y2k_world_kit/zone_tint.gd"

# zone albedo identities (PS2 = matte, saturated, baked-look)
const MATS := {
	"city_a":  Color(0.55, 0.48, 0.42),
	"city_b":  Color(0.42, 0.40, 0.45),
	"city_c":  Color(0.60, 0.52, 0.40),
	"suburb":  Color(0.74, 0.62, 0.45),
}

func _run() -> void:
	var root := get_scene()
	if root == null:
		push_error("[WorldBuilder] No scene open. Open main.tscn and run again.")
		return

	# wipe previous build
	var old := root.get_node_or_null("World")
	if old:
		old.free()

	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	world.owner = root

	var f := FileAccess.open(LAYOUT_PATH, FileAccess.READ)
	if f == null:
		push_error("[WorldBuilder] Cannot read " + LAYOUT_PATH + " — copy y2k_world_kit/ into res://")
		return
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	var objects: Array = data.get("objects", [])

	# ---- group props by glb -> one MultiMeshInstance3D each ----------------
	var prop_groups := {}        # glb_path -> Array[Transform3D]

	for o in objects:
		var pos: Array = o["pos"]
		var t := Transform3D(Basis(Vector3.UP, deg_to_rad(float(o["yaw"]))), Vector3(pos[0], pos[1], pos[2]))
		match o["type"]:
			"road":
				continue   # roads are drawn with the Road Generator tool, never tiled
			"prop":
				var s: Array = o["scale"]
				t.basis = t.basis.scaled(Vector3(s[0], s[1], s[2]))
				prop_groups.get_or_add(o["glb"], []).append(t)
			"building":
				_make_building(world, root, o)

	var props := Node3D.new(); props.name = "Props"; world.add_child(props); props.owner = root
	for glb in prop_groups:
		_make_multimesh(props, root, glb, prop_groups[glb], "prop_" + _stem(glb))

	# ---- zone tint volumes --------------------------------------------------
	_make_zone_tints(world, root, data.get("zones", {}))

	print("[WorldBuilder] Built buildings + ", prop_groups.size(),
		" prop batches + zone tints. Roads are tool-drawn (see road_paths.tscn). Save the scene.")

# ---------------------------------------------------------------------------
func _stem(path: String) -> String:
	return path.get_file().get_basename().replace("-", "_")

func _get_mesh_from_glb(glb_path: String) -> Mesh:
	var ps: PackedScene = load(glb_path)
	if ps == null:
		push_warning("[WorldBuilder] missing " + glb_path); return null
	var inst := ps.instantiate()
	var mesh := _find_mesh(inst)
	inst.free()
	return mesh

func _find_mesh(n: Node) -> Mesh:
	if n is MeshInstance3D and n.mesh != null:
		return n.mesh
	for c in n.get_children():
		var m := _find_mesh(c)
		if m: return m
	return null

func _make_multimesh(parent: Node, owner_root: Node, glb_path: String, xforms: Array, nm: String) -> void:
	var mesh := _get_mesh_from_glb(glb_path)
	if mesh == null: return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = nm
	mmi.multimesh = mm
	parent.add_child(mmi)
	mmi.owner = owner_root

func _make_building(world: Node, owner_root: Node, o: Dictionary) -> void:
	var pos: Array = o["pos"]; var s: Array = o["scale"]
	var w := float(s[0]); var h := float(s[1]); var d := float(s[2])
	var body := StaticBody3D.new()
	body.name = "Bld"
	body.transform.origin = Vector3(pos[0], pos[1], pos[2])
	world.add_child(body); body.owner = owner_root

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(w, h, d)
	mi.mesh = bm
	mi.position.y = h * 0.5
	var key := String(o.get("mat", "city_a"))
	mi.material_override = _zone_material(key)
	body.add_child(mi); mi.owner = owner_root

	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = Vector3(w, h, d)
	cs.shape = bs; cs.position.y = h * 0.5
	body.add_child(cs); cs.owner = owner_root

var _mat_cache := {}
func _zone_material(key: String) -> StandardMaterial3D:
	if _mat_cache.has(key): return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = MATS.get(key, Color(0.5, 0.5, 0.5))
	m.roughness = 0.95
	m.metallic = 0.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST  # PS2 crunch
	_mat_cache[key] = m
	return m

func _make_zone_tints(world: Node, owner_root: Node, zones: Dictionary) -> void:
	var tint_script: Script = load(ZONE_TINT_SCRIPT)
	# saturated identities: city cool/industrial, suburb warm, forest green, mtn cold, water teal
	var palette := {
		"urban":      {"fog": Color(0.46, 0.52, 0.58), "energy": 0.85, "sat": 1.05, "fd": 0.012},
		"suburb":     {"fog": Color(0.78, 0.64, 0.42), "energy": 1.10, "sat": 1.25, "fd": 0.008},
		"forest":     {"fog": Color(0.30, 0.42, 0.26), "energy": 0.80, "sat": 1.15, "fd": 0.020},
		"mountain":   {"fog": Color(0.58, 0.64, 0.74), "energy": 0.90, "sat": 1.00, "fd": 0.005},
		"waterfront": {"fog": Color(0.40, 0.62, 0.66), "energy": 1.05, "sat": 1.10, "fd": 0.007},
	}
	var holder := Node3D.new(); holder.name = "ZoneTints"
	world.add_child(holder); holder.owner = owner_root
	for zname in zones:
		var zb: Dictionary = zones[zname]
		var xr: Array = zb["x"]; var zr: Array = zb["z"]
		var area := Area3D.new()
		area.name = "Tint_" + String(zname)
		if tint_script: area.set_script(tint_script)
		var cx := (float(xr[0]) + float(xr[1])) * 0.5
		var cz := (float(zr[0]) + float(zr[1])) * 0.5
		area.transform.origin = Vector3(cx, 40.0, cz)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(float(xr[1]) - float(xr[0]), 200.0, float(zr[1]) - float(zr[0]))
		cs.shape = box
		area.add_child(cs)
		holder.add_child(area)
		area.owner = owner_root
		cs.owner = owner_root
		var p: Dictionary = palette.get(zname, {})
		if not p.is_empty() and tint_script:
			area.set("fog_color", p["fog"])
			area.set("light_energy", p["energy"])
			area.set("saturation", p["sat"])
			area.set("fog_density", p["fd"])
