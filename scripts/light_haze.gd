extends Sprite3D
## Flickering billboard halo for streetlamps, signs, and headlights.
##
## Godot's Sprite3D already handles the billboarding (set Billboard =
## Enabled in the inspector). This script just adds flicker and
## viewing-angle scale on top of that.
##
## SETUP:
##   1. Make a Sprite3D as a child of your OmniLight3D / SpotLight3D.
##   2. Assign a soft circular gradient texture (white centre, alpha
##      fade to edges). PNG with alpha channel.
##   3. In the inspector:
##      - Billboard: Enabled
##      - Transparent: on
##      - Shaded: off (Unlit-style — looks era-correct)
##      - Render Priority: 1 (so it draws over geometry behind it)
##      - Modulate: match the light's colour
##   4. Attach this script.

@export var base_scale: float = 1.0

@export_group("Flicker")
@export var flicker: bool = false
@export_range(0.0, 1.0) var flicker_amount: float = 0.15
@export var flicker_speed: float = 6.0

@export_group("Viewing Angle")
## Shrinks the halo at glancing angles (mimics real lens glare behaviour).
## Set parent_for_facing to a node whose forward axis represents the light direction.
@export var scale_with_viewing_angle: bool = true
@export var parent_for_facing: Node3D
@export_range(0.0, 1.0) var min_scale_at_glancing: float = 0.35

var _seed: float
var _noise: FastNoiseLite


func _ready() -> void:
	_seed = randf() * 100.0
	_noise = FastNoiseLite.new()
	_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	_noise.frequency = 0.5
	# Default to parent if not assigned
	if parent_for_facing == null:
		parent_for_facing = get_parent() as Node3D


func _process(_delta: float) -> void:
	var s: float = base_scale

	if scale_with_viewing_angle and parent_for_facing != null:
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			var light_forward: Vector3 = -parent_for_facing.global_transform.basis.z
			var to_camera: Vector3 = (camera.global_position - global_position).normalized()
			var facing: float = abs(light_forward.dot(to_camera))
			s *= lerp(min_scale_at_glancing, 1.0, facing)

	if flicker:
		var n: float = _noise.get_noise_2d(_seed, Time.get_ticks_msec() * flicker_speed * 0.001)
		n = (n + 1.0) * 0.5  # remap -1..1 to 0..1
		s *= 1.0 - flicker_amount * (1.0 - n)

	scale = Vector3(s, s, s)
