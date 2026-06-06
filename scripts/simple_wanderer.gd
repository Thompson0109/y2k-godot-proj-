extends CharacterBody3D
## Bare-bones pedestrian that walks between waypoints with idle pauses.
## Intentionally simple — no NavMesh — so you can scatter dozens of
## these without setup overhead. Swap to NavigationAgent3D later if
## you need obstacle avoidance.
##
## SETUP:
##   1. Add empty Node3D waypoints under a "WaypointGroup" parent.
##   2. Drag that parent into the Waypoint Group Node field, OR drop
##      individual transforms into the Waypoints array.
##   3. Add this script to a CharacterBody3D with a CollisionShape3D
##      and a visible mesh.

## If set, all direct children of this node are used as waypoints.
@export var waypoint_group_node: Node3D
@export var waypoints: Array[NodePath] = []
@export var random_order: bool = true

@export_group("Movement")
@export var walk_speed: float = 1.4
@export var rotation_speed: float = 6.0
@export var arrive_distance: float = 0.5
@export var gravity: float = 14.0

@export_group("Idle")
@export var idle_pause_min: float = 1.5
@export var idle_pause_max: float = 4.5
@export_range(0.0, 1.0) var pause_chance: float = 0.5

var _waypoint_nodes: Array[Node3D] = []
var _index: int = -1
var _target: Node3D
var _pause_timer: float = 0.0
var _is_paused: bool = false


func _ready() -> void:
	# Resolve waypoint references
	if waypoint_group_node != null:
		for child in waypoint_group_node.get_children():
			if child is Node3D:
				_waypoint_nodes.append(child as Node3D)
	for path in waypoints:
		var node := get_node_or_null(path)
		if node is Node3D:
			_waypoint_nodes.append(node as Node3D)
	_pick_next()


func _physics_process(delta: float) -> void:
	# Always apply gravity so the NPC settles on the floor
	var vy: float = velocity.y
	if not is_on_floor():
		vy -= gravity * delta
	else:
		if vy < 0.0:
			vy = -0.5

	if _is_paused:
		_pause_timer -= delta
		if _pause_timer <= 0.0:
			_is_paused = false
		velocity = Vector3(0.0, vy, 0.0)
		move_and_slide()
		return

	if _target == null:
		velocity = Vector3(0.0, vy, 0.0)
		move_and_slide()
		return

	var to: Vector3 = _target.global_position - global_position
	to.y = 0.0
	if to.length() <= arrive_distance:
		if randf() < pause_chance:
			_is_paused = true
			_pause_timer = randf_range(idle_pause_min, idle_pause_max)
		_pick_next()
		velocity = Vector3(0.0, vy, 0.0)
		move_and_slide()
		return

	# Face & walk
	var dir: Vector3 = to.normalized()
	var target_yaw: float = atan2(dir.x, dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-rotation_speed * delta))

	velocity = Vector3(dir.x * walk_speed, vy, dir.z * walk_speed)
	move_and_slide()


func _pick_next() -> void:
	if _waypoint_nodes.is_empty():
		_target = null
		return
	if random_order:
		var next: int = randi() % _waypoint_nodes.size()
		if next == _index and _waypoint_nodes.size() > 1:
			next = (next + 1) % _waypoint_nodes.size()
		_index = next
	else:
		_index = (_index + 1) % _waypoint_nodes.size()
	_target = _waypoint_nodes[_index]
