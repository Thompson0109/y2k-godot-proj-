extends CharacterBody3D
## Tank-style controller that pairs with the welded camera.
##
## W / S   → move forward / back (relative to facing)
## A / D   → TURN the character left / right (camera follows the body)
## Shift   → sprint
## Space   → jump
##
## The mouse does NOT rotate the character — turning is A/D only, so the
## welded camera never gets whipped around by mouse movement.

@export var walk_speed: float = 2.6
@export var run_speed: float = 5.4
@export var acceleration: float = 14.0
## Turn rate in degrees per second for A/D.
@export var turn_speed_degrees: float = 130.0
@export var gravity: float = 18.0
@export var jump_velocity: float = 5.5


func _ready() -> void:
	add_to_group("player")


func _physics_process(delta: float) -> void:
	# ── turn with A / D ──────────────────────────────────────────────────────
	var turn: float = Input.get_action_strength("move_left") - Input.get_action_strength("move_right")
	rotate_y(turn * deg_to_rad(turn_speed_degrees) * delta)

	# ── move forward / back with W / S ──────────────────────────────────────
	var move: float = Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
	var sprinting: bool = Input.is_action_pressed("sprint") and absf(move) > 0.01
	var speed: float = run_speed if sprinting else walk_speed

	var forward: Vector3 = -transform.basis.z
	var desired_horiz: Vector3 = forward * move * speed

	# Smooth acceleration
	var t: float = 1.0 - exp(-acceleration * delta)
	var horiz: Vector3 = Vector3(velocity.x, 0.0, velocity.z).lerp(desired_horiz, t)

	# ── gravity + jump ──────────────────────────────────────────────────────
	var vy: float = velocity.y
	if not is_on_floor():
		vy -= gravity * delta
	else:
		if vy < 0.0:
			vy = -0.5
		if Input.is_action_just_pressed("jump"):
			vy = jump_velocity

	velocity = Vector3(horiz.x, vy, horiz.z)
	move_and_slide()


func get_horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()
