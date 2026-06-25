extends CharacterBody3D
## Player controller with an animation state machine.  (Phase-1 fixed build)
##
## Movement:
##   W / S   → walk forward / back (relative to facing)
##   A / D   → turn the character (camera follows the body)
##   Shift   → sprint
##   Space   → jump
##   T       → roundhouse kick (interruptible after a short commit window)
##
## States: IDLE / WALK / JOG / STRAFE_LEFT / STRAFE_RIGHT / KICK / TURN_180
##
## WHAT CHANGED vs the original:
##   • Emits `footstep` whenever the walk/jog cycle passes a stride point, so
##     FootstepAudio can sync to the animation instead of guessing from
##     distance. (Distance fallback still works if nothing connects.)
##   • `_play_state_animation()` no longer calls stop() on a missing "idle";
##     stopping wipes the pose to a T-pose. We now hold the last pose instead.
##   • Guards the camera_rig lookup so a missing rig can't spam errors.
##   • Exposes is_moving()/current_state for other systems (audio, etc.).

signal footstep                     ## fired at each stride point while grounded
signal state_changed(new_state: int)

enum State { IDLE, WALK, JOG, STRAFE_LEFT, STRAFE_RIGHT, KICK, TURN_180 }

@export_group("Movement")
@export var walk_speed: float = 2.6
@export var run_speed: float = 5.4
@export var acceleration: float = 14.0
@export var turn_speed_degrees: float = 130.0
@export var gravity: float = 18.0
@export var jump_velocity: float = 5.5

@export_group("Animation")
@export var animation_player: AnimationPlayer
@export var camera_rig: Node3D
@export var strafe_threshold_degrees: float = 50.0
## How long animations crossfade. PS2-era feel = short (~0.10–0.15).
@export var blend_time: float = 0.12
## Fraction of the kick that's uninterruptible after triggering.
@export_range(0.0, 1.0) var kick_commit_fraction: float = 0.25
## Flip if STRAFE_LEFT/RIGHT come out backwards.
@export var strafe_swap: bool = false

@export_group("Footstep Sync")
## Stride lengths (metres of travel) that trigger the `footstep` signal.
@export var walk_stride: float = 1.6
@export var run_stride: float = 2.1

const ANIM_NAMES := {
	State.IDLE: "idle",
	State.WALK: "walk",
	State.JOG: "jog",
	State.STRAFE_LEFT: "strafe_left",
	State.STRAFE_RIGHT: "strafe_right",
	State.KICK: "kick",
	State.TURN_180: "turn_180",
}

var current_state: State = State.IDLE
var _kick_end_time: float = 0.0
var _kick_commit_end: float = 0.0
var _stride_accum: float = 0.0
var _last_pos: Vector3


func _ready() -> void:
	add_to_group("player")
	if animation_player == null:
		animation_player = find_child("AnimationPlayer", true, false)
	if camera_rig == null:
		camera_rig = get_tree().get_first_node_in_group("camera_rig")
	_last_pos = global_position
	_play_state_animation()


func _physics_process(delta: float) -> void:
	var turn := Input.get_action_strength("move_left") - Input.get_action_strength("move_right")
	rotate_y(turn * deg_to_rad(turn_speed_degrees) * delta)

	var move := Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
	var sprinting := Input.is_action_pressed("sprint") and absf(move) > 0.01
	var speed: float = run_speed if sprinting else walk_speed

	var forward := -transform.basis.z
	var desired_horiz: Vector3 = forward * move * speed

	var t := 1.0 - exp(-acceleration * delta)
	var horiz: Vector3 = Vector3(velocity.x, 0.0, velocity.z).lerp(desired_horiz, t)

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

	_update_animation_state(move, sprinting, turn)
	_accumulate_footsteps()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode == KEY_T:
			_start_kick()


# ─── footstep stride accumulation ───────────────────────────────────────
func _accumulate_footsteps() -> void:
	var d := global_position - _last_pos
	d.y = 0.0
	_last_pos = global_position
	# Only step while grounded and actually translating.
	if not is_on_floor() or current_state in [State.IDLE, State.KICK]:
		_stride_accum = 0.0
		return
	_stride_accum += d.length()
	var stride: float = run_stride if current_state == State.JOG else walk_stride
	if _stride_accum >= stride:
		_stride_accum = 0.0
		footstep.emit()


# ─── kick action ────────────────────────────────────────────────────────
func _start_kick() -> void:
	if animation_player == null or not animation_player.has_animation("kick"):
		return
	var anim: Animation = animation_player.get_animation("kick")
	if anim == null:
		return
	_set_state(State.KICK)
	animation_player.play("kick", blend_time)
	animation_player.speed_scale = 1.0
	var now := _now()
	_kick_end_time = now + anim.length
	_kick_commit_end = now + anim.length * kick_commit_fraction


# ─── state machine ──────────────────────────────────────────────────────
func _update_animation_state(move: float, sprinting: bool, turn: float) -> void:
	var now := _now()

	if current_state == State.KICK:
		if now < _kick_commit_end:
			return
		var input_active: bool = absf(move) > 0.05 or absf(turn) > 0.05
		if not input_active and now < _kick_end_time:
			return
		_kick_end_time = 0.0
		_kick_commit_end = 0.0

	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	var new_state: State

	if horiz_speed < 0.15:
		new_state = State.IDLE
	else:
		var yaw_offset := _get_camera_yaw_offset_degrees()
		if yaw_offset >= strafe_threshold_degrees:
			new_state = State.STRAFE_LEFT if strafe_swap else State.STRAFE_RIGHT
		elif yaw_offset <= -strafe_threshold_degrees:
			new_state = State.STRAFE_RIGHT if strafe_swap else State.STRAFE_LEFT
		elif sprinting:
			new_state = State.JOG
		else:
			new_state = State.WALK

	if new_state != current_state:
		_set_state(new_state)
		_play_state_animation()
	else:
		_update_speed_scale()


func _set_state(s: State) -> void:
	current_state = s
	state_changed.emit(s)


func _play_state_animation() -> void:
	if animation_player == null:
		return
	var anim_name: String = ANIM_NAMES.get(current_state, "")
	if anim_name == "":
		return
	if animation_player.has_animation(anim_name):
		animation_player.play(anim_name, blend_time)
		_update_speed_scale()
	# If the clip is missing we deliberately do NOTHING — holding the last
	# pose looks far better than stop()'s instant T-pose snap.


func _update_speed_scale() -> void:
	if animation_player == null:
		return
	match current_state:
		State.WALK, State.STRAFE_LEFT, State.STRAFE_RIGHT:
			var spd := Vector2(velocity.x, velocity.z).length()
			animation_player.speed_scale = clampf(spd / walk_speed, 0.7, 1.6)
		State.JOG:
			var spd2 := Vector2(velocity.x, velocity.z).length()
			animation_player.speed_scale = clampf(spd2 / run_speed, 0.7, 1.6)
		_:
			animation_player.speed_scale = 1.0


# ─── camera bridge ──────────────────────────────────────────────────────
func _get_camera_yaw_offset_degrees() -> float:
	if camera_rig != null and is_instance_valid(camera_rig) \
			and camera_rig.has_method("get_yaw_offset_degrees"):
		return camera_rig.get_yaw_offset_degrees()
	return 0.0


# ─── public accessors ───────────────────────────────────────────────────
func get_horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()

func is_moving() -> bool:
	return get_horizontal_speed() > 0.15


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
