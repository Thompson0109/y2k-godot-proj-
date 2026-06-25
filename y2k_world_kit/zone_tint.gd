@tool
extends Area3D
## ZoneTint — gives each zone a saturated colour identity (Style Guide §Lighting/Color).
## Attached automatically to one Area3D per zone by world_builder.gd.
## On player entry it lerps the active WorldEnvironment toward this zone's palette.
## It only touches fog colour + adjustment saturation, so it coexists with your
## DayNight/EnvironmentController (which drive sun/sky over the 24h cycle).

@export var fog_color: Color = Color(0.5, 0.5, 0.5)
@export var light_energy: float = 1.0        # reserved hook for tinting your Sun
@export var saturation: float = 1.0
@export var fog_density: float = 0.01         # visibility blocker: higher = closer wall
@export var blend_time: float = 2.5

var _env: Environment

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	monitoring = true
	body_entered.connect(_on_body_entered)
	var we := _find_world_env(get_tree().current_scene)
	if we:
		_env = we.environment

func _on_body_entered(body: Node) -> void:
	if _env == null:
		return
	if not (body.is_in_group("player") or body.name.begins_with("Player")):
		return
	_env.adjustment_enabled = true
	_env.fog_enabled = true
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_env, "fog_light_color", fog_color, blend_time)
	tw.tween_property(_env, "adjustment_saturation", saturation, blend_time)
	tw.tween_property(_env, "fog_density", fog_density, blend_time)

func _find_world_env(n: Node) -> WorldEnvironment:
	if n is WorldEnvironment:
		return n
	for c in n.get_children():
		var r := _find_world_env(c)
		if r: return r
	return null
