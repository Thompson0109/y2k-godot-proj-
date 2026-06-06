extends Area3D
## Trigger-based ambient audio zone. Cross-fades looping ambient beds
## as the player walks between areas. Make a few overlapping zones for
## different moods — they all blend independently.
##
## SETUP:
##   1. Add an Area3D node, give it a CollisionShape3D (e.g. BoxShape3D
##      covering the area you want this ambient bed to play in).
##   2. Attach this script.
##   3. Drag a looping audio file (ogg/wav) into the Clip field.
##   4. Make sure your player is in the "player" group, OR the Area3D's
##      Collision Layers / Masks include the player's layer.

@export var clip: AudioStream
@export_range(0.0, 1.0) var target_volume: float = 0.6
@export var fade_in_seconds: float = 1.5
@export var fade_out_seconds: float = 2.5
## If true, audio plays in 3D from this position. False = flat 2D bed.
@export var spatial: bool = false
@export var player_group: String = "player"

var _audio_player: AudioStreamPlayer3D
var _audio_player_2d: AudioStreamPlayer
var _player_inside: bool = false
var _current_vol: float = 0.0


func _ready() -> void:
	if spatial:
		_audio_player = AudioStreamPlayer3D.new()
		_audio_player.stream = clip
		_audio_player.unit_size = 10.0
		_audio_player.max_distance = 25.0
		_audio_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		_audio_player.autoplay = false
		add_child(_audio_player)
	else:
		_audio_player_2d = AudioStreamPlayer.new()
		_audio_player_2d.stream = clip
		_audio_player_2d.autoplay = false
		add_child(_audio_player_2d)

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_set_volume(0.0)


func _on_body_entered(body: Node3D) -> void:
	if not _is_player(body):
		return
	_player_inside = true
	if clip != null:
		if spatial:
			if _audio_player != null and not _audio_player.playing:
				_audio_player.play()
		else:
			if _audio_player_2d != null and not _audio_player_2d.playing:
				_audio_player_2d.play()


func _on_body_exited(body: Node3D) -> void:
	if not _is_player(body):
		return
	_player_inside = false


func _is_player(body: Node3D) -> bool:
	return body.is_in_group(player_group)


func _process(delta: float) -> void:
	var target: float = target_volume if _player_inside else 0.0
	var rate: float = (
		1.0 / max(0.01, fade_in_seconds)
		if _player_inside
		else 1.0 / max(0.01, fade_out_seconds)
	)
	_current_vol = move_toward(_current_vol, target, rate * delta)
	_set_volume(_current_vol)

	if _current_vol <= 0.0001 and not _player_inside:
		if spatial and _audio_player != null and _audio_player.playing:
			_audio_player.stop()
		elif not spatial and _audio_player_2d != null and _audio_player_2d.playing:
			_audio_player_2d.stop()


func _set_volume(linear: float) -> void:
	# Convert linear 0..1 to dB (Godot's volume units)
	var db: float = linear_to_db(max(0.0001, linear))
	if spatial and _audio_player != null:
		_audio_player.volume_db = db
	elif _audio_player_2d != null:
		_audio_player_2d.volume_db = db
