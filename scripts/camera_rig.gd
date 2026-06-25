extends Node3D
## Welded chase camera with a wider free-look pivot so strafe states can
## hold when the camera is panned far off-centre.
##
## - Camera position is RIGID behind the player.
## - Mouse pivots the camera's AIM by clamped degrees (now ±70° yaw).
## - When the player is moving, the camera STAYS where the mouse put it
##   (so strafe animations persist). When idle, it gently drifts back.
## - Ctrl snaps to the front of the player.
## - Exposes get_yaw_offset_degrees() for the controller's strafe trigger.

@export var target: Node3D

@export_group("Placement (fixed)")
@export var offset_back: float = 3.8
@export var offset_height: float = 1.7
@export var look_height: float = 1.1

@export_group("Free-look (wider pivot)")
@export var look_sensitivity: float = 0.0028
## Max degrees the aim can pivot left/right from centre.
## Set above your strafe threshold so the player can reach it comfortably.
@export var max_yaw_degrees: float = 70.0
@export var max_pitch_degrees: float = 18.0
## When the player is moving, the camera stays at the last mouse-set angle.
## When idle, it drifts back to centre (set false to disable entirely).
@export var recenter_when_idle: bool = true
@export var recenter_speed: float = 3.0
@export var idle_speed_threshold: float = 0.5

@export_group("Look Behind (Ctrl)")
@export var peek_snap_speed: float = 22.0

# ── state ───────────────────────────────────────────────────────────────────
var _look_yaw: float = 0.0
var _look_pitch: float = 0.0
var _peek: float = 0.0

@onready var _camera: Camera3D = _find_camera()


func _ready() -> void:
	add_to_group("camera_rig")
	if target == null:
		var players := get_tree().get_nodes_in_group("player")
		if players.size() > 0:
			target = players[0] as Node3D
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if target != null:
		_update_camera()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		_look_yaw -= mm.relative.x * look_sensitivity
		_look_pitch -= mm.relative.y * look_sensitivity
		_look_yaw = clamp(_look_yaw,
			-deg_to_rad(max_yaw_degrees), deg_to_rad(max_yaw_degrees))
		_look_pitch = clamp(_look_pitch,
			-deg_to_rad(max_pitch_degrees), deg_to_rad(max_pitch_degrees))

	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = (
			Input.MOUSE_MODE_VISIBLE
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
			else Input.MOUSE_MODE_CAPTURED
		)


func _physics_process(delta: float) -> void:
	if target == null:
		return

	# Peek snap toward the front when Ctrl held, back when released
	var peek_goal: float = 1.0 if Input.is_key_pressed(KEY_CTRL) else 0.0
	_peek = move_toward(_peek, peek_goal, peek_snap_speed * delta)

	# Drift back to centre only when the player is idle and not peeking.
	# This keeps the camera angle "sticky" while you're walking, so the
	# strafe state holds for as long as the player keeps the mouse over.
	if recenter_when_idle and _peek < 0.1 and _is_target_idle():
		var r := 1.0 - exp(-recenter_speed * delta)
		_look_yaw = lerp(_look_yaw, 0.0, r)
		_look_pitch = lerp(_look_pitch, 0.0, r)

	_update_camera()


func _update_camera() -> void:
	# Position: rigid behind (or in front, when peeking) the player
	var base_yaw: float = target.rotation.y + _peek * PI
	var back_dir := Vector3(sin(base_yaw), 0.0, cos(base_yaw))
	global_position = (
		target.global_position
		+ back_dir * offset_back
		+ Vector3(0.0, offset_height, 0.0)
	)

	# Aim at the player, then apply the free-look pivot in place
	var look_target := target.global_position + Vector3(0.0, look_height, 0.0)
	look_at(look_target, Vector3.UP)
	rotate_object_local(Vector3.UP, _look_yaw)
	rotate_object_local(Vector3.RIGHT, _look_pitch)


func _is_target_idle() -> bool:
	if target is CharacterBody3D:
		var cb := target as CharacterBody3D
		return Vector2(cb.velocity.x, cb.velocity.z).length() < idle_speed_threshold
	return false


func _find_camera() -> Camera3D:
	for child in get_children():
		if child is Camera3D:
			return child as Camera3D
	return null


## Returns the current free-look yaw offset in degrees.
## Used by the player controller to decide between walk and strafe states.
func get_yaw_offset_degrees() -> float:
	return rad_to_deg(_look_yaw)
