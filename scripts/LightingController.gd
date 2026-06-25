extends Node
class_name LightingController

## ─────────────────────────────────────────────────────────────────────────
## LightingController  —  drives the directional sun + moon from the clock.
##
## Subscribes to a DayNightManager and animates two DirectionalLight3D nodes:
##   • Sun  — arcs across the sky, warm at the horizons, white at noon.
##   • Moon — opposite arc, faint cool fill, only "on" at night.
##
## Only one directional light is meaningfully lit at a time (PS2-era hardware
## rarely ran two), so we cross-fade their energy: as the sun drops below the
## horizon the moon fades up, and vice-versa.
##
## Gradients are authored in the inspector as Gradient resources so you can
## repaint the entire day's colour story without touching code.
## ─────────────────────────────────────────────────────────────────────────

@export_group("Wiring")
## The clock. If left empty we search the tree for a DayNightManager.
@export var day_night: NodePath
@export var sun: DirectionalLight3D
@export var moon: DirectionalLight3D

@export_group("Sun")
## Sun colour across the full day (sampled at normalized time 0..1).
@export var sun_color_gradient: Gradient
@export var sun_max_energy: float = 1.15
## Compass direction (Y rotation, degrees) the sun travels along.
@export var sun_azimuth_degrees: float = 35.0

@export_group("Moon")
@export var moon_color: Color = Color(0.55, 0.62, 0.95)
@export var moon_max_energy: float = 0.22
@export var moon_azimuth_degrees: float = 200.0

@export_group("Ambient hand-off")
## Optional: also report a sky-tint colour so EnvironmentController can match
## ambient fill to the dominant light. Pure convenience.
@export var report_ambient: bool = true

var _dn: DayNightManager
var _ambient_tint: Color = Color(0.5, 0.5, 0.55)


func _ready() -> void:
	_dn = _resolve_day_night()

	if sun_color_gradient == null:
		sun_color_gradient = _default_sun_gradient()

	if _dn != null:
		_dn.time_changed.connect(_on_time_changed)
		# Initialise immediately.
		_on_time_changed(_dn.current_hour, _dn.get_normalized())
	else:
		push_warning(
			"LightingController: no DayNightManager found; lights are static."
		)


func _on_time_changed(_hours: float, t: float) -> void:
	# Sun elevation: a sine that peaks at noon (t = 0.5) and is below the
	# horizon at night.
	var sun_angle: float = (t - 0.25) * TAU
	var sun_elev: float = sin(sun_angle)

	if sun != null:
		# Pitch: -90° points straight down (high noon), 0° at the horizon.
		var pitch: float = lerp(
			0.0,
			-90.0,
			clampf(sun_elev, 0.0, 1.0)
		)

		# When the sun is below the horizon, park it slightly underneath.
		if sun_elev < 0.0:
			pitch = lerp(0.0, 8.0, -sun_elev)

		sun.rotation_degrees = Vector3(
			pitch,
			sun_azimuth_degrees,
			0.0
		)

		sun.light_color = sun_color_gradient.sample(t)

		var sun_up: float = _smooth_step(
			-0.10,
			0.12,
			sun_elev
		)

		sun.light_energy = sun_max_energy * sun_up
		sun.visible = sun.light_energy > 0.001

	# Moon: opposite phase.
	var moon_elev: float = -sin(sun_angle)

	if moon != null:
		var mpitch: float = lerp(
			0.0,
			-90.0,
			clampf(moon_elev, 0.0, 1.0)
		)

		moon.rotation_degrees = Vector3(
			mpitch,
			moon_azimuth_degrees,
			0.0
		)

		moon.light_color = moon_color

		var moon_up: float = _smooth_step(
			-0.05,
			0.20,
			moon_elev
		)

		moon.light_energy = moon_max_energy * moon_up
		moon.visible = moon.light_energy > 0.001

	if report_ambient:
		# Blend dominant light colour toward a neutral so ambient never goes
		# fully saturated.
		var day_w: float = _smooth_step(
			-0.10,
			0.12,
			sun_elev
		)

		var lit: Color = (
			sun.light_color
			if sun != null
			else Color.WHITE
		)

		_ambient_tint = lit.lerp(
			moon_color,
			1.0 - day_w
		)


func get_ambient_tint() -> Color:
	return _ambient_tint


func _resolve_day_night() -> DayNightManager:
	if day_night != NodePath(""):
		var n: Node = get_node_or_null(day_night)

		if n is DayNightManager:
			return n as DayNightManager

	# Fall back to a tree search.
	for node: Node in get_tree().get_nodes_in_group("day_night"):
		if node is DayNightManager:
			return node as DayNightManager

	return _find_in_tree(get_tree().root)


func _find_in_tree(root: Node) -> DayNightManager:
	if root is DayNightManager:
		return root as DayNightManager

	for c: Node in root.get_children():
		var f: DayNightManager = _find_in_tree(c)

		if f != null:
			return f

	return null


func _smooth_step(
	edge0: float,
	edge1: float,
	x: float
) -> float:
	var t: float = clampf(
		(x - edge0) / (edge1 - edge0),
		0.0,
		1.0
	)

	return t * t * (3.0 - 2.0 * t)


func _default_sun_gradient() -> Gradient:
	# Midnight → dawn → noon → dusk → midnight.
	var g: Gradient = Gradient.new()

	g.offsets = PackedFloat32Array([
		0.0,
		0.22,
		0.5,
		0.78,
		1.0
	])

	g.colors = PackedColorArray([
		Color(0.20, 0.24, 0.40), # Midnight deep blue
		Color(1.00, 0.64, 0.42), # Sunrise orange
		Color(1.00, 0.96, 0.88), # Midday near-white
		Color(1.00, 0.58, 0.40), # Sunset orange
		Color(0.20, 0.24, 0.40)  # Midnight deep blue
	])

	return g
