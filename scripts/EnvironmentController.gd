extends WorldEnvironment
class_name EnvironmentController
## ─────────────────────────────────────────────────────────────────────────
## EnvironmentController  —  time-driven Environment resource.
##
## This is the day/night successor to y2k_atmosphere.gd. Where that script
## picked ONE static mood preset, this one keeps the same era-correct knobs
## (fog, ambient, tonemap, glow, colour-grade) but interpolates them between
## a DAY profile and a NIGHT profile as the clock turns, blending through the
## warm dawn/dusk window in between.
##
## It still works standalone: if there's no DayNightManager in the tree it
## just applies the DAY profile once and stops, so nothing breaks.
##
## Profiles are plain inspector values grouped Day_* / Night_* / Dusk_* so a
## designer can dial the whole cycle without code.
## ─────────────────────────────────────────────────────────────────────────

@export_group("Wiring")
@export var day_night: NodePath
## Optional LightingController to pull an ambient tint from (keeps ambient
## fill matched to the dominant light). Safe to leave empty.
@export var lighting: NodePath

@export_group("Fog")
@export var fog_enabled: bool = true
@export var day_fog_color: Color = Color(0.80, 0.82, 0.86)
@export var dusk_fog_color: Color = Color(0.88, 0.55, 0.45)
@export var night_fog_color: Color = Color(0.07, 0.09, 0.16)
@export_range(0.0, 0.2, 0.001) var day_fog_density: float = 0.025
@export_range(0.0, 0.2, 0.001) var night_fog_density: float = 0.055
@export_range(0.0, 1.0) var fog_sun_scatter: float = 0.2
@export_range(0.0, 1.0) var fog_aerial_perspective: float = 0.4

@export_group("Ambient")
@export var day_ambient_color: Color = Color(0.62, 0.62, 0.66)
@export var night_ambient_color: Color = Color(0.10, 0.12, 0.20)
@export_range(0.0, 4.0) var day_ambient_energy: float = 0.7
@export_range(0.0, 4.0) var night_ambient_energy: float = 0.28
## If a LightingController is wired, multiply ambient colour by its tint.
@export var tint_ambient_from_lighting: bool = true

@export_group("Background")
@export var day_bg_color: Color = Color(0.56, 0.62, 0.72)
@export var dusk_bg_color: Color = Color(0.55, 0.32, 0.40)
@export var night_bg_color: Color = Color(0.03, 0.04, 0.09)

@export_group("Tonemap & Glow")
@export var tonemap_mode: Environment.ToneMapper = Environment.TONE_MAPPER_FILMIC
@export_range(0.0, 4.0) var exposure: float = 1.0
@export var glow_enabled: bool = true
## Glow is allowed to grow at night so sodium lamps bloom (period-correct).
@export_range(0.0, 2.0) var day_glow_intensity: float = 0.35
@export_range(0.0, 2.0) var night_glow_intensity: float = 0.85
@export_range(0.0, 2.0) var glow_bloom: float = 0.25
@export_range(0.0, 2.0) var day_glow_threshold: float = 0.95
@export_range(0.0, 2.0) var night_glow_threshold: float = 0.70

@export_group("Colour Grade")
@export var adjustments_enabled: bool = true
@export_range(0.0, 2.0) var brightness: float = 1.0
@export_range(0.0, 2.0) var day_contrast: float = 1.10
@export_range(0.0, 2.0) var night_contrast: float = 1.20
@export_range(0.0, 2.0) var day_saturation: float = 1.18
@export_range(0.0, 2.0) var night_saturation: float = 1.02

@export_group("Render Scale (era authenticity)")
## Internal resolution scale. 0.6–0.75 gives the soft, slightly-fuzzy edge.
@export_range(0.4, 1.0, 0.05) var render_scale: float = 0.7
@export var apply_render_scale_on_start: bool = true

var _dn: DayNightManager
var _light: LightingController


func _ready() -> void:
	_dn = _resolve_node(day_night) as DayNightManager
	_light = _resolve_node(lighting) as LightingController
	if environment == null:
		environment = Environment.new()
	_init_static_env()
	if apply_render_scale_on_start:
		_apply_render_scale()
	if _dn != null:
		_dn.time_changed.connect(_on_time_changed)
		_on_time_changed(_dn.current_hour, _dn.get_normalized())
	else:
		# No clock — apply the day look once.
		_apply_blend(0.0, 0.0)


func _init_static_env() -> void:
	var env: Environment = environment
	env.background_mode = Environment.BG_SKY if env.sky != null else Environment.BG_COLOR
	env.fog_enabled = fog_enabled
	env.fog_sun_scatter = fog_sun_scatter
	env.fog_aerial_perspective = fog_aerial_perspective
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = tonemap_mode
	env.tonemap_exposure = exposure
	env.glow_enabled = glow_enabled
	env.glow_bloom = glow_bloom
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.adjustment_enabled = adjustments_enabled
	env.adjustment_brightness = brightness


func _on_time_changed(_hours: float, t: float) -> void:
	# Build two weights:
	#   day_w   — 1 at noon, 0 at deep night
	#   dusk_w  — peaks in the dawn/dusk transition windows
	# A sine on (t-0.25)*TAU gives sun elevation; we reuse it for day weight.
	var sun_elev := sin((t - 0.25) * TAU)              # -1..1
	var day_w := smoothstep(-0.15, 0.15, sun_elev)     # 0 night .. 1 day
	# Dusk/dawn band = where day_w is mid-transition.
	var dusk_w := 1.0 - absf(day_w * 2.0 - 1.0)        # 0 at extremes, 1 mid
	_apply_blend(day_w, dusk_w)


func _apply_blend(day_w: float, dusk_w: float) -> void:
	var env: Environment = environment

	# Fog: lerp colour day↔night, then tint toward dusk colour in the band.
	var fog_c := night_fog_color.lerp(day_fog_color, day_w)
	fog_c = fog_c.lerp(dusk_fog_color, dusk_w * 0.6)
	env.fog_light_color = fog_c
	env.fog_density = lerp(night_fog_density, day_fog_density, day_w)

	# Ambient.
	var amb := night_ambient_color.lerp(day_ambient_color, day_w)
	if tint_ambient_from_lighting and _light != null:
		amb = amb.lerp(amb * _light.get_ambient_tint(), 0.5)
	env.ambient_light_color = amb
	env.ambient_light_energy = lerp(night_ambient_energy, day_ambient_energy, day_w)

	# Background (only used if not drawing a sky).
	var bg := night_bg_color.lerp(day_bg_color, day_w)
	bg = bg.lerp(dusk_bg_color, dusk_w * 0.6)
	env.background_color = bg

	# Glow grows at night.
	env.glow_intensity = lerp(night_glow_intensity, day_glow_intensity, day_w)
	env.glow_hdr_threshold = lerp(night_glow_threshold, day_glow_threshold, day_w)

	# Colour grade.
	env.adjustment_contrast = lerp(night_contrast, day_contrast, day_w)
	env.adjustment_saturation = lerp(night_saturation, day_saturation, day_w)


func _apply_render_scale() -> void:
	var vp := get_viewport()
	if vp != null:
		vp.scaling_3d_scale = render_scale
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR


func _resolve_node(path: NodePath) -> Node:
	if path != NodePath(""):
		return get_node_or_null(path)
	return null
