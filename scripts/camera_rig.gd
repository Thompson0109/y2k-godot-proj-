extends Node3D
## Welded chase camera. Bolted to a fixed point behind the player.
##
## - Position is RIGID: always exactly behind the player. Never lerps,
##   never orbits, never flies around.
## - The MOUSE does not move the camera. It only pivots the camera's
##   AIM by a few clamped degrees (a slight free-look). The camera body
##   stays put.
## - Ctrl snaps the camera to the FRONT of the player to reveal what is
##   behind them (and show the player model from the front).
##
## SETUP: drag the Player node into the Target slot. Camera3D must be a
## direct child of this node.

@export var target: Node3D

@export_group("Placement (fixed)")
## Distance behind the player.
@export var offset_back: float = 3.8
## Camera height above the player's feet.
@export var offset_height: float = 1.7
## The height on the player the camera aims at.
@export var look_height: float = 1.1

@export_group("Free-look (slight pivot only)")
@export var look_sensitivity: float = 0.0016
## Max degrees the aim can pivot left/right from centre.
@export var max_yaw_degrees: float = 12.0
## Max degrees the aim can pivot up/down from centre.
@export var max_pitch_degrees: float = 12.0
## If true, the aim drifts back to centre when the mouse is still.
@export var recenter: bool = true
@export var recenter_speed: float = 4.0

@export_group("Look Behind (Ctrl)")
## How fast the 180° snap happens. High = near-instant snap.
@export var peek_snap_speed: float = 22.0

# ── state ───────────────────────────────────────────────────────────────────
var _look_yaw: float = 0.0     # clamped free-look offset (radians)
var _look_pitch: float = 0.0
var _peek: float = 0.0          # 0 = behind, 1 = front

@onready var _camera: Camera3D = _find_camera()


func _ready() -> void:
	if target == null:
		var players := get_tree().get_nodes_in_group("player")
		if players.size() > 0:
			target = players[0] as Node3D
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if target != null:
		_update_camera()


func _unhandled_input(event: InputEvent) -> void:
	# Mouse only adjusts the small free-look aim — never the position
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		_look_yaw   -= mm.relative.x * look_sensitivity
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

	# Peek snaps toward the front when Ctrl is held, back when released
	var peek_goal: float = 1.0 if Input.is_key_pressed(KEY_CTRL) else 0.0
	_peek = move_toward(_peek, peek_goal, peek_snap_speed * delta)

	# Optional: drift the free-look aim back to centre when idle
	if recenter:
		var r: float = 1.0 - exp(-recenter_speed * delta)
		_look_yaw = lerp(_look_yaw, 0.0, r)
		_look_pitch = lerp(_look_pitch, 0.0, r)

	_update_camera()


func _update_camera() -> void:
	# Base direction comes ONLY from the player's facing. + PI flips to front.
	var base_yaw: float = target.rotation.y + _peek * PI

	# Rigid position directly behind (or in front, when peeking) the player
	var back_dir := Vector3(sin(base_yaw), 0.0, cos(base_yaw))
	global_position = (
		target.global_position
		+ back_dir * offset_back
		+ Vector3(0.0, offset_height, 0.0)
	)

	# Aim at the player, then apply the tiny free-look pivot in place
	var look_target := target.global_position + Vector3(0.0, look_height, 0.0)
	look_at(look_target, Vector3.UP)
	rotate_object_local(Vector3.UP, _look_yaw)
	rotate_object_local(Vector3.RIGHT, _look_pitch)


func _find_camera() -> Camera3D:
	for child in get_children():
		if child is Camera3D:
			return child as Camera3D
	return null
