extends Node3D
## Subtle neon flicker for a sign + its light. Mostly steady with the
## occasional dropout / buzz, like a tired tube. Attached procedurally
## by the alley builder to a few signs.

@export var mesh: MeshInstance3D
@export var light: Light3D
@export var base_energy: float = 3.0
@export var base_emission: float = 4.0
@export var flicker_chance: float = 0.04   # per-frame chance of a dropout
@export var dim_amount: float = 0.55

var _noise: FastNoiseLite
var _t: float
var _dropout: float = 0.0


func _ready() -> void:
	_init_noise()


func _init_noise() -> void:
	_noise = FastNoiseLite.new()
	_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	_noise.frequency = 0.8
	_t = randf() * 100.0


func _process(delta: float) -> void:
	if _noise == null:
		_init_noise()
	_t += delta
	# Gentle continuous shimmer
	var shimmer: float = 0.9 + 0.1 * _noise.get_noise_1d(_t * 4.0)

	# Occasional brief dropout
	if _dropout > 0.0:
		_dropout -= delta
	elif randf() < flicker_chance:
		_dropout = randf_range(0.04, 0.16)

	var mult: float = shimmer
	if _dropout > 0.0:
		mult *= dim_amount

	if light != null:
		light.light_energy = base_energy * mult
	if mesh != null and mesh.material_override is StandardMaterial3D:
		var m := mesh.material_override as StandardMaterial3D
		m.emission_energy_multiplier = base_emission * mult
