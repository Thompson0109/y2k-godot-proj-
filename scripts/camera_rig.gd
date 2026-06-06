extends Node3D
## Third-person follow camera. The position lerps toward a target node,
## mouse controls yaw/pitch, and the Camera3D sits at the end of a
## SpringArm3D so it pulls in when there's a wall behind the player.
##
## EXPECTED CHILD STRUCTURE (already set up in camera_rig.tscn):
##   CameraRig (this script)
##     SpringArm3D
##       Camera3D
##
## The yaw rotation is applied to this node directly. Pitch is applied
## to the SpringArm3D so it tilts up/down naturally with the camera.

@export var target: Node3D
@export var target_offset: Vector3 = Vector3(0, 1.6, 0)

@export_group("Distance")
@export var distance: float = 4.2
@export var min_distance: float = 1.5
@export var max_distance: float = 7.0
@export var zoom_speed: float = 0.5

@export_group("Orbit")
@export var mouse_sensitivity: float = 0.0035
@export_range(-89.0, 0.0) var min_pitch_degrees: float = -25.0
@export_range(0.0, 89.0) var max_pitch_degrees: float = 60.0
@export var invert_y: bool = false

@export_group("Smoothing")
## Higher = camera catches up faster. 6–12 captures the era's slightly
## floaty feel without lagging into the geometry.
@export var position_smoothing: float = 8.0

@export_group("Capture Mouse")
@export var capture_mouse_on_ready: bool = true

@onready var spring_arm: SpringArm3D = $SpringArm3D

var _yaw: float = 0.0
var _pitch: float = 0.2  # radians, slight downward look
var _current_position: Vector3


func _ready() -> void:
	if target != null:
		_yaw = target.rotation.y
		_current_position = target.global_position + target_offset
		global_position = _current_position
	if capture_mouse_on_ready:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if spring_arm != null:
		spring_arm.spring_length = distance


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm: InputEventMouseMotion = event
		_yaw -= mm.relative.x * mouse_sensitivity
		var py: float = mm.relative.y * mouse_sensitivity
		if invert_y:
			py = -py
		_pitch -= py
		_pitch = clamp(_pitch, deg_to_rad(min_pitch_degrees), deg_to_rad(max_pitch_degrees))

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				distance = clamp(distance - zoom_speed, min_distance, max_distance)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				distance = clamp(distance + zoom_speed, min_distance, max_distance)
			if spring_arm != null:
				spring_arm.spring_length = distance

	# ESC to release mouse — handy during dev
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = (
			Input.MOUSE_MODE_VISIBLE
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
			else Input.MOUSE_MODE_CAPTURED
		)


func _physics_process(delta: float) -> void:
	if target == null:
		return

	# Apply rotations
	rotation.y = _yaw
	if spring_arm != null:
		spring_arm.rotation.x = _pitch

	# Smooth follow — exponential smoothing is frame-rate independent
	var desired: Vector3 = target.global_position + target_offset
	var t: float = 1.0 - exp(-position_smoothing * delta)
	_current_position = _current_position.lerp(desired, t)
	global_position = _current_position


## Returns the camera's flattened forward direction on the XZ plane.
## Used by the player script to figure out which way is "forward".
func get_planar_basis() -> Basis:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return Basis.IDENTITY
	var fwd: Vector3 = -camera.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right: Vector3 = camera.global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	var up: Vector3 = Vector3.UP
	# Basis columns: x = right, y = up, z = -forward
	return Basis(right, up, -fwd)
