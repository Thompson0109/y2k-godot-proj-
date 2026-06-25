extends Node
class_name SkyController
## ─────────────────────────────────────────────────────────────────────────
## SkyController  —  binds the clock to the procedural sky shader.
##
## Creates (or reuses) a Sky + ShaderMaterial running y2k_sky.gdshader, hands
## it the sun/moon directions and a normalised time value, and assigns it to
## the WorldEnvironment so the gradient sky renders behind everything.
##
## All the actual look — banded gradients, fake scattering, dithered horizon,
## low-res clouds, stars — lives in the shader. This script is just the bridge
## that keeps the shader's uniforms in sync with the time-of-day and lights.
##
## Wiring (in the inspector):
##   environment_node → your WorldEnvironment (EnvironmentController is fine)
##   sun / moon       → the same DirectionalLight3D nodes LightingController uses
##   sky_shader       → res://shaders/y2k_sky.gdshader
## ─────────────────────────────────────────────────────────────────────────

@export_group("Wiring")
@export var day_night: NodePath
@export var environment_node: NodePath
@export var sun: DirectionalLight3D
@export var moon: DirectionalLight3D
## The procedural sky shader. If empty we try to load the default path.
@export var sky_shader: Shader

@export_group("Look")
## Master toggle for the drifting cloud layer.
@export var clouds_enabled: bool = true
@export_range(0.0, 1.0) var cloud_coverage: float = 0.45
@export_range(0.0, 0.05) var cloud_scroll_speed: float = 0.004
## Star brightness ceiling at full night (faded out during the day).
@export_range(0.0, 2.0) var star_intensity: float = 0.8
## Strength of the deliberate colour-banding / quantisation. 0 = smooth.
@export_range(0.0, 64.0) var quantize_steps: float = 24.0

const DEFAULT_SHADER_PATH := "res://shaders/y2k_sky.gdshader"

var _dn: DayNightManager
var _env_node: WorldEnvironment
var _sky_mat: ShaderMaterial
var _time_accum: float = 0.0


func _ready() -> void:
	_dn = _find_day_night()
	_env_node = get_node_or_null(environment_node) as WorldEnvironment
	if _env_node == null:
		push_warning("SkyController: no WorldEnvironment wired; sky not applied.")
		return

	if sky_shader == null and ResourceLoader.exists(DEFAULT_SHADER_PATH):
		sky_shader = load(DEFAULT_SHADER_PATH)
	if sky_shader == null:
		push_warning("SkyController: no sky shader; falling back to flat background.")
		return

	# Build the sky resource chain: ShaderMaterial → Sky → Environment.
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = sky_shader
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	# PROCESS_MODE_REALTIME keeps the drifting clouds animating; for a cheaper,
	# more PS2-static look set this to INCREMENTAL or HIGH_QUALITY in editor.
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	var env := _env_node.environment
	if env == null:
		env = Environment.new()
		_env_node.environment = env
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	# Let the sky contribute to ambient a little for that soft outdoor bounce.
	env.ambient_light_sky_contribution = 0.3

	_push_static_uniforms()

	if _dn != null:
		_dn.time_changed.connect(_on_time_changed)
		_on_time_changed(_dn.current_hour, _dn.get_normalized())


func _process(delta: float) -> void:
	if _sky_mat == null:
		return
	_time_accum += delta
	_sky_mat.set_shader_parameter("u_anim_time", _time_accum)
	# Push live light directions every frame so the sun disc / scatter track
	# the moving DirectionalLights without depending on signal timing.
	if sun != null:
		_sky_mat.set_shader_parameter("u_sun_dir", -sun.global_transform.basis.z)
	if moon != null:
		_sky_mat.set_shader_parameter("u_moon_dir", -moon.global_transform.basis.z)


func _on_time_changed(_hours: float, t: float) -> void:
	if _sky_mat == null:
		return
	_sky_mat.set_shader_parameter("u_time_of_day", t)
	if sun != null:
		_sky_mat.set_shader_parameter("u_sun_energy", sun.light_energy)
		_sky_mat.set_shader_parameter("u_sun_color", sun.light_color)
	if moon != null:
		_sky_mat.set_shader_parameter("u_moon_energy", moon.light_energy)


func _push_static_uniforms() -> void:
	_sky_mat.set_shader_parameter("u_clouds_enabled", clouds_enabled)
	_sky_mat.set_shader_parameter("u_cloud_coverage", cloud_coverage)
	_sky_mat.set_shader_parameter("u_cloud_scroll", cloud_scroll_speed)
	_sky_mat.set_shader_parameter("u_star_intensity", star_intensity)
	_sky_mat.set_shader_parameter("u_quantize_steps", quantize_steps)


func _find_day_night() -> DayNightManager:
	if day_night != NodePath(""):
		var n := get_node_or_null(day_night)
		if n is DayNightManager:
			return n
	return _search(get_tree().root)


func _search(root: Node) -> DayNightManager:
	if root is DayNightManager:
		return root
	for c in root.get_children():
		var f := _search(c)
		if f != null:
			return f
	return null
