@tool
extends Node3D
## Procedural dense neon alleyway generator.
##
## Builds two facing rows of stacked East-Asian-style towers separated by
## a narrow path: window grids, ground-floor shutters, fire escapes,
## catenary cables overhead, protruding neon signage, rooftop clutter,
## and faint neon "puddle" glows on the wet ground.
##
## Toggle "Generate" in the inspector to rebuild, or change the Seed.
## Everything is built from primitives + emissive materials, so it pairs
## with the graphic-novel outline shader for the final look.
##
## Tuned for loneliness and stillness — there are no people, just the
## hum of a city that forgot this corner.

@export var generate: bool = false:
	set(v):
		generate = false
		if is_inside_tree():
			_build()

@export var rng_seed: int = 7

@export_group("Alley")
@export var length: float = 72.0
@export var width: float = 5.0
@export var segment_length: float = 8.0

@export_group("Buildings")
@export var min_floors: int = 3
@export var max_floors: int = 8
@export var floor_height: float = 3.0
@export var building_depth: float = 8.0

@export_group("Detail")
@export var cable_count: int = 16
@export_range(0.0, 1.0) var sign_chance: float = 0.55
@export_range(0.0, 1.0) var fire_escape_chance: float = 0.45
@export_range(0.0, 1.0) var flicker_chance: float = 0.35

# ── palette ──────────────────────────────────────────────────────────────────
const C_WALL_A := Color(0.10, 0.15, 0.17)
const C_WALL_B := Color(0.13, 0.16, 0.20)
const C_WALL_C := Color(0.08, 0.13, 0.15)
const C_TRIM   := Color(0.16, 0.22, 0.26)
const C_GROUND := Color(0.05, 0.07, 0.09)
const C_METAL  := Color(0.09, 0.10, 0.12)
const C_SHUTTER := Color(0.07, 0.09, 0.11)
const C_WINDOW_DARK := Color(0.04, 0.06, 0.08)

const NEON_AMBER := Color(1.0, 0.55, 0.12)
const NEON_CYAN  := Color(0.15, 0.85, 0.95)
const NEON_MAGENTA := Color(0.95, 0.25, 0.6)
const NEON_RED := Color(1.0, 0.2, 0.18)
const WIN_CYAN := Color(0.2, 0.65, 0.8)
const WIN_AMBER := Color(0.95, 0.6, 0.3)

var _rng := RandomNumberGenerator.new()
var _root: Node3D
var _flicker_script: GDScript


func _ready() -> void:
	_flicker_script = load("res://scripts/neon_flicker.gd")
	_build()


func _build() -> void:
	# Wipe any previous generation
	if _root != null and is_instance_valid(_root):
		_root.free()
	_root = Node3D.new()
	_root.name = "Generated"
	add_child(_root)

	_rng.seed = rng_seed

	_build_ground()
	var seg_count := int(length / segment_length)
	for s in range(seg_count):
		var z := s * segment_length + segment_length * 0.5
		_build_tower(-1, z)   # left side
		_build_tower(1, z)    # right side
	_build_end_wall()
	_build_cables()


# ── ground ────────────────────────────────────────────────────────────────────
func _build_ground() -> void:
	var mat := _surf(C_GROUND, 0.35, 0.1)   # slightly wet/reflective
	_box(_root, Vector3(0, -0.05, length * 0.5), Vector3(width, 0.1, length), mat)

	# Raised curbs along each side
	var curb := _surf(C_TRIM, 0.8)
	_box(_root, Vector3(-width * 0.5 + 0.15, 0.08, length * 0.5),
		Vector3(0.3, 0.16, length), curb)
	_box(_root, Vector3(width * 0.5 - 0.15, 0.08, length * 0.5),
		Vector3(0.3, 0.16, length), curb)

	# Occasional manhole / drain detail
	for i in range(int(length / 12.0)):
		var z := _rng.randf_range(4, length - 4)
		var x := _rng.randf_range(-1, 1)
		_box(_root, Vector3(x, 0.005, z), Vector3(0.7, 0.02, 0.7),
			_surf(Color(0.04, 0.05, 0.06), 0.6, 0.2))


# ── a single tower on one side ─────────────────────────────────────────────────
func _build_tower(side: int, z: float) -> void:
	var floors := _rng.randi_range(min_floors, max_floors)
	var h := floors * floor_height
	var inner_x := side * (width * 0.5)              # facade plane (faces the alley)
	var center_x := side * (width * 0.5 + building_depth * 0.5)

	var wall_choices := [C_WALL_A, C_WALL_B, C_WALL_C]
	var wall_col: Color = wall_choices[_rng.randi() % wall_choices.size()]
	var wall_mat := _surf(wall_col, 0.92)

	# Main mass
	_box(_root, Vector3(center_x, h * 0.5, z),
		Vector3(building_depth, h, segment_length), wall_mat)

	# Stacked setback (upper block, recessed from the alley — the crowded look)
	if floors >= 5 and _rng.randf() < 0.7:
		var top_h := _rng.randf_range(floor_height, floor_height * 2.0)
		var inset := _rng.randf_range(0.6, 1.4)
		_box(_root, Vector3(center_x + side * 0.5, h + top_h * 0.5, z),
			Vector3(building_depth - 1.0, top_h, segment_length - inset * 2.0),
			_surf(wall_col.darkened(0.1), 0.92))

	# Facade detailing
	_window_grid(side, inner_x, z, floors)
	_ground_shutter(side, inner_x, z)
	_facade_trim(side, inner_x, z, floors)

	if _rng.randf() < fire_escape_chance:
		_fire_escape(side, inner_x, z, floors)

	if _rng.randf() < sign_chance:
		_neon_sign(side, inner_x, z, floors)

	_rooftop_clutter(center_x, h, z)


# ── window grid on the alley-facing wall ───────────────────────────────────────
func _window_grid(side: int, inner_x: float, z: float, floors: int) -> void:
	var cols := 3
	var col_spacing := segment_length / (cols + 1)
	var win_w := 0.85
	var win_h := 1.25
	var proud := side * 0.06   # push slightly out of the wall

	for f in range(floors):
		var y := f * floor_height + floor_height * 0.55
		for c in range(cols):
			var wz := z - segment_length * 0.5 + col_spacing * (c + 1)
			var roll := _rng.randf()
			var mat: StandardMaterial3D
			if roll < 0.7:
				mat = _surf(C_WINDOW_DARK, 0.4, 0.0)
			elif roll < 0.9:
				mat = _emis(WIN_CYAN, _rng.randf_range(0.6, 1.4))
				mat.albedo_color = WIN_CYAN.darkened(0.3)
			else:
				mat = _emis(WIN_AMBER, _rng.randf_range(0.8, 1.6))
				mat.albedo_color = WIN_AMBER.darkened(0.3)
			_box(_root, Vector3(inner_x + proud, y, wz),
				Vector3(0.12, win_h, win_w), mat)
			# Window frame
			_box(_root, Vector3(inner_x + proud * 0.5, y, wz),
				Vector3(0.06, win_h + 0.18, win_w + 0.18),
				_surf(C_METAL, 0.7))


# ── ground-floor shutter ───────────────────────────────────────────────────────
func _ground_shutter(side: int, inner_x: float, z: float) -> void:
	var proud := side * 0.08
	# corrugated look faked with stacked thin slats
	var slats := 7
	for i in range(slats):
		var y := 0.35 + i * 0.28
		_box(_root, Vector3(inner_x + proud, y, z),
			Vector3(0.1, 0.22, segment_length - 1.2),
			_surf(C_SHUTTER.lightened(0.02 * (i % 2)), 0.8, 0.15))
	# Shutter housing
	_box(_root, Vector3(inner_x + proud, 2.3, z),
		Vector3(0.16, 0.4, segment_length - 0.9), _surf(C_METAL, 0.7))


# ── vertical trim strips + thin cyan edge light ────────────────────────────────
func _facade_trim(side: int, inner_x: float, z: float, floors: int) -> void:
	var h := floors * floor_height
	var proud := side * 0.1
	# Two vertical trims at the segment edges
	for edge in [-1, 1]:
		var tz: float = z + edge * (segment_length * 0.5 - 0.2)
		_box(_root, Vector3(inner_x + proud, h * 0.5, tz),
			Vector3(0.2, h, 0.25), _surf(C_TRIM, 0.85))

	# Occasional faint cyan architectural edge strip (the "cool architecture")
	if _rng.randf() < 0.5:
		var strip := _emis(NEON_CYAN, _rng.randf_range(0.6, 1.1))
		var sy := _rng.randf_range(floor_height, h - floor_height)
		_box(_root, Vector3(inner_x + proud * 1.2, sy, z),
			Vector3(0.08, 0.12, segment_length - 1.6), strip)


# ── fire escape: stacked platforms, posts, diagonal stairs ─────────────────────
func _fire_escape(side: int, inner_x: float, z: float, floors: int) -> void:
	var metal := _surf(C_METAL, 0.55, 0.25)
	var out := side * 1.1                         # how far it sticks out
	var plat_x := inner_x + out
	var plat_len := segment_length * 0.55
	var top: int = min(floors, 6)

	var prev_z := z
	for f in range(1, top):
		var y := f * floor_height
		# platform
		_box(_root, Vector3(plat_x, y, z), Vector3(1.0, 0.08, plat_len), metal)
		# railing (front edge)
		_box(_root, Vector3(inner_x + side * 1.55, y + 0.5, z),
			Vector3(0.05, 1.0, plat_len), metal)
		# vertical posts
		for pz in [z - plat_len * 0.5, z + plat_len * 0.5]:
			_strut(Vector3(inner_x + side * 1.55, y, pz),
				Vector3(inner_x + side * 1.55, y + 1.0, pz), 0.04, metal)
		# diagonal stair down to previous level (offset along z)
		if f > 1:
			var a := Vector3(plat_x, y, z - plat_len * 0.5)
			var b := Vector3(plat_x, y - floor_height, prev_z + plat_len * 0.4)
			_strut(a, b, 0.07, metal)
		prev_z = z


# ── protruding neon sign + light ───────────────────────────────────────────────
func _neon_sign(side: int, inner_x: float, z: float, floors: int) -> void:
	var colors := [NEON_AMBER, NEON_AMBER, NEON_CYAN, NEON_MAGENTA, NEON_RED]
	var col: Color = colors[_rng.randi() % colors.size()]
	var y := _rng.randf_range(floor_height * 1.5, floors * floor_height - floor_height)
	var vertical := _rng.randf() < 0.5
	var out := side * _rng.randf_range(0.6, 1.2)

	var sign_mat := _emis(col, 4.0)
	sign_mat.albedo_color = col.darkened(0.2)

	var size: Vector3
	if vertical:
		size = Vector3(0.18, _rng.randf_range(1.8, 3.0), 0.9)
	else:
		size = Vector3(0.18, 0.9, _rng.randf_range(1.6, 2.6))

	# Mounting arm
	_strut(Vector3(inner_x, y, z), Vector3(inner_x + out, y, z), 0.05,
		_surf(C_METAL, 0.6))

	var sign_pos := Vector3(inner_x + out + side * 0.2, y, z)
	var sign_mesh := _box(_root, sign_pos, size, sign_mat)

	# Backing panel (dark, so the glow reads as a shaped sign)
	_box(_root, sign_pos + Vector3(side * 0.12, 0, 0),
		size * Vector3(0.5, 1.15, 1.15), _surf(Color(0.03, 0.04, 0.05), 0.8))

	# Light cast into the alley
	var lamp := OmniLight3D.new()
	lamp.light_color = col
	lamp.light_energy = 3.0
	lamp.omni_range = 7.5
	lamp.shadow_enabled = false
	lamp.position = sign_pos + Vector3(-side * 0.8, 0, 0)
	_root.add_child(lamp)

	# Faint matching glow puddle on the ground below
	var puddle := _emis(col, 0.5)
	puddle.albedo_color = C_GROUND
	_box(_root, Vector3(clampf(inner_x - side * 1.5, -width * 0.5, width * 0.5),
		0.02, z), Vector3(1.8, 0.02, 2.2), puddle)

	# Some signs flicker
	if _rng.randf() < flicker_chance and _flicker_script != null:
		sign_mesh.set_script(_flicker_script)
		sign_mesh.set("mesh", sign_mesh)
		sign_mesh.set("light", lamp)
		sign_mesh.set("base_energy", 3.0)
		sign_mesh.set("base_emission", 4.0)


# ── rooftop water tanks / AC units / pipes ─────────────────────────────────────
func _rooftop_clutter(center_x: float, h: float, z: float) -> void:
	var metal := _surf(C_METAL, 0.6, 0.2)
	# Water tank (cylinder)
	if _rng.randf() < 0.5:
		var tank := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.8
		cm.bottom_radius = 0.8
		cm.height = 1.6
		tank.mesh = cm
		tank.material_override = _surf(Color(0.12, 0.13, 0.14), 0.7)
		tank.position = Vector3(center_x + _rng.randf_range(-1.5, 1.5),
			h + 0.8, z + _rng.randf_range(-2, 2))
		_root.add_child(tank)
	# AC boxes
	for i in range(_rng.randi_range(1, 3)):
		_box(_root, Vector3(center_x + _rng.randf_range(-2, 2),
			h + 0.4, z + _rng.randf_range(-3, 3)),
			Vector3(0.9, 0.8, 0.9), metal)
	# A pipe along the roof edge
	var ex := center_x
	_strut(Vector3(ex, h + 0.2, z - segment_length * 0.5),
		Vector3(ex, h + 0.2, z + segment_length * 0.5), 0.08, metal)


# ── catenary cables strung across the alley ────────────────────────────────────
func _build_cables() -> void:
	var dark := _surf(Color(0.02, 0.03, 0.04), 0.9)
	for i in range(cable_count):
		var z := _rng.randf_range(4, length - 4)
		var ya := _rng.randf_range(6, 14)
		var yb := ya + _rng.randf_range(-2, 2)
		var a := Vector3(-width * 0.5 + 0.2, ya, z)
		var b := Vector3(width * 0.5 - 0.2, yb, z + _rng.randf_range(-1.5, 1.5))
		var sag := _rng.randf_range(1.2, 2.8)
		var segs := 10
		var prev := a
		for s in range(1, segs + 1):
			var t := float(s) / segs
			var p := a.lerp(b, t)
			p.y -= sag * 4.0 * t * (1.0 - t)     # parabolic sag
			_strut(prev, p, 0.025, dark)
			prev = p
		# Occasionally hang a small bulb from the lowest point
		if _rng.randf() < 0.35:
			var mid := a.lerp(b, 0.5)
			mid.y -= sag
			var bulb_col: Color = NEON_AMBER if _rng.randf() < 0.6 else NEON_CYAN
			var bulb := _emis(bulb_col, 3.0)
			_box(_root, mid + Vector3(0, -0.3, 0), Vector3(0.18, 0.18, 0.18), bulb)


# ── distant wall to close the alley (fades into fog) ───────────────────────────
func _build_end_wall() -> void:
	_box(_root, Vector3(0, 9, length + 1),
		Vector3(width + building_depth * 2, 18, 2),
		_surf(C_WALL_C.darkened(0.2), 0.95))
	# A single distant sign for a far focal glow
	var col := NEON_AMBER
	var sign_mat := _emis(col, 3.5)
	_box(_root, Vector3(0, 6, length - 0.2), Vector3(2.2, 0.7, 0.2), sign_mat)
	var lamp := OmniLight3D.new()
	lamp.light_color = col
	lamp.light_energy = 2.0
	lamp.omni_range = 8.0
	lamp.position = Vector3(0, 6, length - 1.0)
	_root.add_child(lamp)


# ── primitive helpers ──────────────────────────────────────────────────────────
func _box(parent: Node3D, center: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = center
	parent.add_child(mi)
	return mi


func _strut(from: Vector3, to: Vector3, radius: float, mat: Material) -> void:
	var dir := to - from
	var seg_len := dir.length()
	if seg_len < 0.0001:
		return
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 1.0
	cm.radial_segments = 6
	mi.mesh = cm
	mi.material_override = mat

	var y_axis := dir / seg_len
	var up := Vector3.RIGHT if absf(y_axis.dot(Vector3.UP)) > 0.99 else Vector3.UP
	var x_axis := up.cross(y_axis).normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	var b := Basis(x_axis, y_axis, z_axis)
	b = b.scaled(Vector3(1, seg_len, 1))
	mi.transform = Transform3D(b, (from + to) * 0.5)
	_root.add_child(mi)


func _surf(color: Color, rough: float = 0.9, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


func _emis(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m
