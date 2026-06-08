extends Node
## Surface-aware footsteps. Detects the ground material below the
## player via raycast and plays a random clip from the matching pool.
## Pitch and volume jitter slightly so the loop never sounds robotic.
##
## SETUP:
##   1. Make this a child of your player (CharacterBody3D).
##   2. Add an AudioStreamPlayer3D as a sibling and drag it into the
##      Audio Player field.
##   3. For each surface type:
##      - In your ground mesh, assign a StandardMaterial3D with its
##        Resource Name set to "concrete", "grass", "wood", etc.
##      - Add a corresponding Surface entry below with that name and
##        a list of audio clips.
##   4. Surfaces are matched by material name. If no match, the
##      default surface is used.

@export var audio_player: AudioStreamPlayer3D

@export_group("Surfaces")
## Each entry is name → clips. Names must match the Resource Name of
## the ground material the player is standing on.
@export var surface_names: PackedStringArray = ["concrete", "grass", "wood", "metal", "sand"]
@export var concrete_clips: Array[AudioStream] = []
@export var grass_clips: Array[AudioStream] = []
@export var wood_clips: Array[AudioStream] = []
@export var metal_clips: Array[AudioStream] = []
@export var sand_clips: Array[AudioStream] = []
@export var default_surface: String = "concrete"

@export_group("Detection")
@export var ray_length: float = 1.5
@export var ray_origin_offset: Vector3 = Vector3(0, 0.6, 0)

@export_group("Trigger")
## Triggers a step every N metres of horizontal movement. Walk and run
## use different stride lengths so the pacing feels right at each speed.
@export var walk_stride: float = 1.6
@export var run_stride: float = 2.1

@export_group("Variation")
@export_range(0.0, 0.3) var pitch_jitter: float = 0.08
@export_range(0.0, 0.3) var volume_jitter: float = 0.1

var _controller: Node  # ThirdPersonController (duck-typed)
var _last_position: Vector3
var _distance_accum: float = 0.0
var _space_state: PhysicsDirectSpaceState3D


func _ready() -> void:
	_controller = get_parent()
	if _controller is Node3D:
		_last_position = (_controller as Node3D).global_position
		# get_world_3d() lives on Node3D, so we call it on the parent
		# (this script extends plain Node, which doesn't have it)
		_space_state = (_controller as Node3D).get_world_3d().direct_space_state


func _physics_process(_delta: float) -> void:
	if _controller == null or not (_controller is Node3D):
		return
	# Refresh space state each frame — it can become stale after scene changes
	if _space_state == null:
		_space_state = (_controller as Node3D).get_world_3d().direct_space_state
	var body: Node3D = _controller as Node3D
	var delta_pos: Vector3 = body.global_position - _last_position
	delta_pos.y = 0.0
	_distance_accum += delta_pos.length()
	_last_position = body.global_position

	# Skip if not actually moving or not on ground
	var speed: float = 0.0
	if _controller.has_method("get_horizontal_speed"):
		speed = _controller.get_horizontal_speed()
	if speed < 0.2:
		_distance_accum = 0.0
		return

	var stride: float = run_stride if speed > 4.0 else walk_stride
	if _distance_accum >= stride:
		_distance_accum = 0.0
		play_footstep()


## Plays one footstep based on the current surface beneath the player.
func play_footstep() -> void:
	if audio_player == null:
		return
	var surface_name: String = _detect_surface()
	var clips: Array[AudioStream] = _clips_for(surface_name)
	if clips.is_empty():
		clips = _clips_for(default_surface)
	if clips.is_empty():
		return

	var clip: AudioStream = clips[randi() % clips.size()]
	if clip == null:
		return

	audio_player.stream = clip
	audio_player.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	audio_player.volume_db = randf_range(-volume_jitter * 6.0, volume_jitter * 6.0)
	audio_player.play()


func _detect_surface() -> String:
	if _space_state == null or not (_controller is Node3D):
		return default_surface
	var body: Node3D = _controller as Node3D
	var from: Vector3 = body.global_position + ray_origin_offset
	var to: Vector3 = from + Vector3.DOWN * ray_length

	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = false
	query.collide_with_bodies = true

	var result: Dictionary = _space_state.intersect_ray(query)
	if result.is_empty():
		return default_surface

	# Try to read a material name from the collider's MeshInstance3D
	var collider: Object = result.collider
	if collider is StaticBody3D:
		var parent := (collider as StaticBody3D).get_parent()
		if parent is MeshInstance3D:
			var mesh_inst: MeshInstance3D = parent
			var mat: Material = mesh_inst.get_active_material(0)
			if mat != null and mat.resource_name != "":
				return mat.resource_name.to_lower()
		# Walk up — some setups put the mesh as a sibling
		for child in (collider as Node).get_parent().get_children():
			if child is MeshInstance3D:
				var m: Material = (child as MeshInstance3D).get_active_material(0)
				if m != null and m.resource_name != "":
					return m.resource_name.to_lower()
	return default_surface


func _clips_for(name: String) -> Array[AudioStream]:
	match name:
		"concrete": return concrete_clips
		"grass":    return grass_clips
		"wood":     return wood_clips
		"metal":    return metal_clips
		"sand":     return sand_clips
		_:          return []
