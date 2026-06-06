extends CharacterBody3D
## Camera-relative third-person controller for CharacterBody3D.
##
## Reads input via the InputMap actions (move_forward / move_back /
## move_left / move_right / sprint). Movement direction is relative to
## the camera's flattened forward — push "forward" and the character
## walks in whatever direction the camera is facing.
##
## Expects a CameraRig accessible via the @export below. Sets velocity
## and calls move_and_slide() each physics tick.

@export var walk_speed: float = 2.6
@export var run_speed: float = 5.4
@export var acceleration: float = 12.0
@export var rotation_speed: float = 12.0
@export var gravity: float = 18.0
@export var jump_velocity: float = 5.5

## Drag your CameraRig node here (or leave empty and we'll auto-find one).
@export var camera_rig: Node

## Optional mesh node to rotate to face movement direction. If empty,
## the whole CharacterBody3D rotates instead.
@export var mesh_root: Node3D

var _wants_sprint: bool = false
var _last_input_dir: Vector3 = Vector3.FORWARD


func _ready() -> void:
	if camera_rig == null:
		# Try a few likely spots
		camera_rig = get_node_or_null("../CameraRig")
		if camera_rig == null:
			camera_rig = get_tree().get_first_node_in_group("camera_rig")


func _physics_process(delta: float) -> void:
	# Input: x = right strength, y = forward strength
	var raw := Vector2.ZERO
	raw.x = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	raw.y = Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
	if raw.length() > 1.0:
		raw = raw.normalized()

	_wants_sprint = Input.is_action_pressed("sprint") and raw.length() > 0.01

	# Camera-relative direction on the XZ plane
	var planar := _get_planar_basis()
	var forward: Vector3 = -planar.z
	var right: Vector3 = planar.x
	var desired_dir: Vector3 = (forward * raw.y + right * raw.x)
	if desired_dir.length() > 1.0:
		desired_dir = desired_dir.normalized()

	# Target horizontal speed
	var target_speed: float = run_speed if _wants_sprint else walk_speed
	var target_horiz: Vector3 = desired_dir * target_speed

	# Smooth toward target (exponential smoothing — frame-rate independent)
	var t: float = 1.0 - exp(-acceleration * delta)
	var horiz: Vector3 = Vector3(velocity.x, 0.0, velocity.z).lerp(target_horiz, t)

	# Gravity
	var vy: float = velocity.y
	if not is_on_floor():
		vy -= gravity * delta
	else:
		# Snap to floor when standing still — avoids micro-bounces
		if vy < 0.0:
			vy = -0.5
		# Optional jump
		if Input.is_action_just_pressed("jump"):
			vy = jump_velocity

	velocity = Vector3(horiz.x, vy, horiz.z)
	move_and_slide()

	# Rotate the body to face movement direction
	if desired_dir.length() > 0.05:
		_last_input_dir = desired_dir
		var target_rot: float = atan2(desired_dir.x, desired_dir.z)
		var rot_node: Node3D = mesh_root if mesh_root != null else self
		var current: float = rot_node.rotation.y
		# Lerp angle taking the short way around
		rot_node.rotation.y = lerp_angle(current, target_rot, 1.0 - exp(-rotation_speed * delta))


func _get_planar_basis() -> Basis:
	# Prefer the camera rig's helper if it has one
	if camera_rig != null and camera_rig.has_method("get_planar_basis"):
		return camera_rig.get_planar_basis()
	# Fallback: read whatever camera is active
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return Basis.IDENTITY
	var f: Vector3 = -cam.global_transform.basis.z
	f.y = 0.0
	f = f.normalized()
	var r: Vector3 = cam.global_transform.basis.x
	r.y = 0.0
	r = r.normalized()
	return Basis(r, Vector3.UP, -f)


## Read by FootstepAudio to choose walk vs run stride.
func get_horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## Returns true if the player is on the ground.
func is_grounded() -> bool:
	return is_on_floor()
