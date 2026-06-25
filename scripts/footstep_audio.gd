extends Node
class_name FootstepAudio
## Surface-aware footsteps.  (Phase-3 upgraded build)
##
## Two ways to fire a step, in priority order:
##   1. ANIMATION-SYNCED — connect the controller's `footstep` signal (the
##      fixed third_person_controller emits one at each stride point). This is
##      the accurate path: steps land with the walk/jog cycle.
##   2. DISTANCE FALLBACK — if no signal is wired, we still accumulate travel
##      distance here and trigger by stride length, so the system degrades
##      gracefully.
##
## Each step: raycast down, read the ground material's resource_name, pick a
## random clip from that surface's pool, and play it with pitch/volume jitter
## so the loop never sounds robotic. Routed through the "Footsteps" bus.
##
## SETUP:
##   1. Child of the player (CharacterBody3D).
##   2. Sibling AudioStreamPlayer3D dragged into Audio Player.
##   3. Fill the per-surface clip arrays. Name your ground materials
##      "concrete"/"grass"/"dirt"/"wood"/"metal" (StandardMaterial3D ▸
##      Resource Name) to switch pools automatically.

@export var audio_player: AudioStreamPlayer3D
## Drag the player here, or leave empty to auto-use the parent.
@export var controller_path: NodePath

@export_group("Surfaces")
@export var concrete_clips: Array[AudioStream] = []
@export var grass_clips: Array[AudioStream] = []
@export var dirt_clips: Array[AudioStream] = []
@export var wood_clips: Array[AudioStream] = []
@export var metal_clips: Array[AudioStream] = []
@export var sand_clips: Array[AudioStream] = []
@export var default_surface: String = "concrete"

@export_group("Detection")
@export var ray_length: float = 1.5
@export var ray_origin_offset: Vector3 = Vector3(0, 0.6, 0)

@export_group("Distance Fallback")
## Used only when no `footstep` signal is connected.
@export var walk_stride: float = 1.6
@export var run_stride: float = 2.1
@export var run_speed_threshold: float = 4.0

@export_group("Variation")
@export_range(0.0, 0.3) var pitch_jitter: float = 0.08
@export_range(0.0, 0.3) var volume_jitter: float = 0.1
@export_range(-30.0, 6.0) var base_volume_db: float = -3.0
@export var bus_name: String = "Footsteps"

var _controller: Node
var _last_position: Vector3
var _distance_accum: float = 0.0
var _space_state: PhysicsDirectSpaceState3D
var _use_signal: bool = false


func _ready() -> void:
	_ensure_bus()
	_controller = get_node_or_null(controller_path)
	if _controller == null:
		_controller = get_parent()

	if audio_player != null:
		audio_player.bus = bus_name

	if _controller is Node3D:
		_last_position = (_controller as Node3D).global_position
		_space_state = (_controller as Node3D).get_world_3d().direct_space_state

	# Prefer the animation-synced path if the controller offers the signal.
	if _controller != null and _controller.has_signal("footstep"):
		_controller.footstep.connect(play_footstep)
		_use_signal = true


func _physics_process(_delta: float) -> void:
	if _use_signal:
		return  # animation-synced; nothing to do here
	if _controller == null or not (_controller is Node3D):
		return
	if _space_state == null:
		_space_state = (_controller as Node3D).get_world_3d().direct_space_state

	var body: Node3D = _controller as Node3D
	var delta_pos: Vector3 = body.global_position - _last_position
	delta_pos.y = 0.0
	_distance_accum += delta_pos.length()
	_last_position = body.global_position

	var speed: float = 0.0
	if _controller.has_method("get_horizontal_speed"):
		speed = _controller.get_horizontal_speed()
	if speed < 0.2:
		_distance_accum = 0.0
		return

	var stride: float = run_stride if speed > run_speed_threshold else walk_stride
	if _distance_accum >= stride:
		_distance_accum = 0.0
		play_footstep()


## Plays one footstep based on the current surface beneath the player.
func play_footstep() -> void:
	if audio_player == null:
		return
	var surface_name := _detect_surface()
	var clips := _clips_for(surface_name)
	if clips.is_empty():
		clips = _clips_for(default_surface)
	if clips.is_empty():
		return

	var clip: AudioStream = clips[randi() % clips.size()]
	if clip == null:
		return

	audio_player.stream = clip
	audio_player.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	audio_player.volume_db = base_volume_db + randf_range(-volume_jitter * 6.0, volume_jitter * 6.0)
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

	var collider: Object = result.collider
	if collider is StaticBody3D:
		var parent := (collider as StaticBody3D).get_parent()
		if parent is MeshInstance3D:
			var mat: Material = (parent as MeshInstance3D).get_active_material(0)
			if mat != null and mat.resource_name != "":
				return mat.resource_name.to_lower()
		for child in (collider as Node).get_parent().get_children():
			if child is MeshInstance3D:
				var m: Material = (child as MeshInstance3D).get_active_material(0)
				if m != null and m.resource_name != "":
					return m.resource_name.to_lower()
	return default_surface


func _clips_for(surface: String) -> Array[AudioStream]:
	match surface:
		"concrete", "pavement": return concrete_clips
		"grass":                return grass_clips
		"dirt", "gravel":       return dirt_clips
		"wood":                 return wood_clips
		"metal":                return metal_clips
		"sand":                 return sand_clips
		_:                      return []


func _ensure_bus() -> void:
	if AudioServer.get_bus_index(bus_name) == -1:
		var idx := AudioServer.get_bus_count()
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, "Master")
