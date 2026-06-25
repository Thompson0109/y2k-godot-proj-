extends WorldEnvironment
## Y2K atmosphere setup — one script, one node.
##
## Attach this to a WorldEnvironment node (or use the provided main.tscn).
## It builds the Environment resource at runtime with era-correct fog,
## ambient, tonemapping, glow, and color adjustments based on a preset.
##
## All five presets are tuned together — pick one in the inspector and
## the whole look snaps into place. Use Custom to disable the preset
## and tweak values yourself in the inspector.

enum MoodPreset {
	WARM_AFTERNOON,
	SMOGGY_NOON,
	HUMID_DUSK,
	NIGHT_SODIUM,
	OVERCAST_GREEN,
	NEON_ALLEY
}

@export var preset: MoodPreset = MoodPreset.HUMID_DUSK
@export var use_custom_values: bool = false

@export_group("Fog")
@export var fog_enabled: bool = true
## Lower = lighter haze. 0.02–0.08 is the sweet spot for this look.
@export_range(0.0, 0.2, 0.001) var fog_density: float = 0.04
@export var fog_color: Color = Color(0.78, 0.74, 0.62)
## How much the sun "scatters" through the fog. Higher = more glowing horizon.
@export_range(0.0, 1.0) var fog_sun_scatter: float = 0.2
## Aerial perspective fades distant objects to fog colour. 0.3–0.6 reads well.
@export_range(0.0, 1.0) var fog_aerial_perspective: float = 0.4

@export_group("Ambient")
@export var ambient_color: Color = Color(0.55, 0.55, 0.62)
@export_range(0.0, 4.0) var ambient_energy: float = 0.6
## How much the sky contributes vs the flat ambient_color. 0 = flat, 1 = full sky.
@export_range(0.0, 1.0) var sky_contribution: float = 0.3

@export_group("Background")
@export var background_color: Color = Color(0.52, 0.58, 0.68)
@export_range(0.0, 4.0) var background_energy: float = 1.0

@export_group("Tonemap & Glow")
@export var tonemap_mode: Environment.ToneMapper = Environment.TONE_MAPPER_FILMIC
@export_range(0.0, 4.0) var exposure: float = 1.0
@export var glow_enabled: bool = true
## Era note: bloom existed but was crude. Keep it subtle — under 0.5.
@export_range(0.0, 2.0) var glow_intensity: float = 0.4
@export_range(0.0, 2.0) var glow_bloom: float = 0.25
## Pixels brighter than this bloom. Lower = neon glows more readily.
@export_range(0.0, 2.0) var glow_hdr_threshold: float = 0.9

@export_group("Color Adjustments")
@export var adjustments_enabled: bool = true
@export_range(0.0, 2.0) var brightness: float = 1.0
@export_range(0.0, 2.0) var contrast: float = 1.1
@export_range(0.0, 2.0) var saturation: float = 1.15

@export_group("Sun")
## Drag your DirectionalLight3D here. Optional — script works without it.
@export var sun: DirectionalLight3D
@export var sun_color: Color = Color(1.0, 0.92, 0.78)
@export_range(0.0, 4.0) var sun_energy: float = 1.0
@export var sun_rotation_degrees: Vector3 = Vector3(-38, 35, 0)

@export_group("Render Scale (era authenticity)")
## Renders at lower internal resolution then upscales. 0.6–0.75 gives a
## soft, slightly-fuzzy edge that reads as "that era". 1.0 disables.
@export_range(0.4, 1.0, 0.05) var render_scale: float = 0.7
@export var apply_render_scale_on_start: bool = true


func _ready() -> void:
	apply_atmosphere()
	if apply_render_scale_on_start:
		_apply_render_scale()


## Re-apply the look at runtime (e.g. when changing presets from another script).
func apply_atmosphere() -> void:
	if not use_custom_values:
		_apply_preset(preset)

	if environment == null:
		environment = Environment.new()
	var env: Environment = environment

	# Background
	env.background_mode = Environment.BG_COLOR
	env.background_color = background_color
	env.background_energy_multiplier = background_energy

	# Fog (Godot 4 has rich fog controls — we use them all)
	env.fog_enabled = fog_enabled
	env.fog_density = fog_density
	env.fog_light_color = fog_color
	env.fog_sun_scatter = fog_sun_scatter
	env.fog_aerial_perspective = fog_aerial_perspective

	# Ambient
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = ambient_color
	env.ambient_light_energy = ambient_energy
	env.ambient_light_sky_contribution = sky_contribution

	# Tonemap
	env.tonemap_mode = tonemap_mode
	env.tonemap_exposure = exposure

	# Glow (Godot's term for bloom)
	env.glow_enabled = glow_enabled
	env.glow_intensity = glow_intensity
	env.glow_bloom = glow_bloom
	env.glow_hdr_threshold = glow_hdr_threshold
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE

	# Color adjustments
	env.adjustment_enabled = adjustments_enabled
	env.adjustment_brightness = brightness
	env.adjustment_contrast = contrast
	env.adjustment_saturation = saturation

	# Sun
	if sun != null:
		sun.light_color = sun_color
		sun.light_energy = sun_energy
		sun.rotation_degrees = sun_rotation_degrees


func _apply_preset(p: MoodPreset) -> void:
	match p:
		MoodPreset.WARM_AFTERNOON:
			fog_color = Color(0.82, 0.74, 0.58)
			fog_density = 0.025
			ambient_color = Color(0.62, 0.58, 0.50)
			ambient_energy = 0.7
			background_color = Color(0.62, 0.72, 0.82)
			sun_color = Color(1.00, 0.93, 0.78)
			sun_energy = 1.1
			sun_rotation_degrees = Vector3(-38, 35, 0)
			brightness = 1.0
			contrast = 1.10
			saturation = 1.20

		MoodPreset.SMOGGY_NOON:
			fog_color = Color(0.86, 0.84, 0.78)
			fog_density = 0.05
			ambient_color = Color(0.74, 0.72, 0.66)
			ambient_energy = 0.8
			background_color = Color(0.80, 0.80, 0.78)
			sun_color = Color(1.00, 0.97, 0.88)
			sun_energy = 1.3
			sun_rotation_degrees = Vector3(-62, 12, 0)
			brightness = 1.05
			contrast = 0.95
			saturation = 0.85

		MoodPreset.HUMID_DUSK:
			fog_color = Color(0.88, 0.55, 0.45)
			fog_density = 0.045
			ambient_color = Color(0.55, 0.42, 0.45)
			ambient_energy = 0.5
			background_color = Color(0.55, 0.32, 0.40)
			sun_color = Color(1.00, 0.62, 0.42)
			sun_energy = 0.85
			sun_rotation_degrees = Vector3(-8, 60, 0)
			brightness = 1.0
			contrast = 1.15
			saturation = 1.25

		MoodPreset.NIGHT_SODIUM:
			fog_color = Color(0.10, 0.12, 0.20)
			fog_density = 0.07
			ambient_color = Color(0.10, 0.12, 0.18)
			ambient_energy = 0.3
			background_color = Color(0.05, 0.06, 0.10)
			sun_color = Color(0.55, 0.62, 0.85) # moonlight
			sun_energy = 0.25
			sun_rotation_degrees = Vector3(40, 200, 0)
			brightness = 0.95
			contrast = 1.2
			saturation = 1.0

		MoodPreset.OVERCAST_GREEN:
			fog_color = Color(0.68, 0.72, 0.60)
			fog_density = 0.06
			ambient_color = Color(0.55, 0.58, 0.48)
			ambient_energy = 0.7
			background_color = Color(0.62, 0.68, 0.62)
			sun_color = Color(0.88, 0.92, 0.80)
			sun_energy = 0.55
			sun_rotation_degrees = Vector3(-48, 95, 0)
			brightness = 0.98
			contrast = 1.05
			saturation = 0.90

		MoodPreset.NEON_ALLEY:
			fog_color = Color(0.05, 0.09, 0.13)
			fog_density = 0.028
			fog_sun_scatter = 0.05
			fog_aerial_perspective = 0.5
			ambient_color = Color(0.07, 0.12, 0.16)
			ambient_energy = 0.5
			sky_contribution = 0.0
			background_color = Color(0.02, 0.04, 0.06)
			background_energy = 0.6
			sun_color = Color(0.55, 0.7, 0.95)   # faint cool moonlight
			sun_energy = 0.2
			sun_rotation_degrees = Vector3(-65, 25, 0)
			tonemap_mode = Environment.TONE_MAPPER_FILMIC
			glow_enabled = true
			glow_intensity = 0.9
			glow_bloom = 0.25
			glow_hdr_threshold = 0.7
			brightness = 1.0
			contrast = 1.18
			saturation = 1.2


func _apply_render_scale() -> void:
	var viewport := get_viewport()
	if viewport != null:
		viewport.scaling_3d_scale = render_scale
		# Bilinear is era-correct; FSR is too clean. Leave at default
		# unless you want the cleaner upscale.
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
