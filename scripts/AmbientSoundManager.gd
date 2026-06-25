extends Node
class_name AmbientSoundManager
## ─────────────────────────────────────────────────────────────────────────
## AmbientSoundManager  —  the suburban soundscape brain.
##
## Sits in the scene and runs the whole non-footstep audio bed:
##   • two looping ambient beds (DAY + NIGHT) cross-faded by the clock
##   • a pool of random one-shot events (dog bark, distant car, plane, owl)
##     scheduled on loose timers, weighted by time of day
##   • everything routed through an "Ambient" bus so you can duck it under
##     dialogue/music later with one fader
##
## This is the global bed. For *positional* ambience tied to a place (a humming
## transformer, a TV through a window) keep using ambient_audio_zone.gd —
## the two layer happily.
##
## Wiring:
##   day_night    → your DayNightManager
##   day_bed      → res://audio/ambient/amb_day.ogg   (set loop in import!)
##   night_bed    → res://audio/ambient/amb_night.ogg (set loop in import!)
##   one_shots    → fill the OneShotEvent array in the inspector
## One-shot events are defined in OneShotEvent.gd (a standalone Resource).
## ─────────────────────────────────────────────────────────────────────────

@export_group("Wiring")
@export var day_night: NodePath
@export var bus_name: String = "Ambient"

@export_group("Looping Beds")
@export var day_bed: AudioStream
@export var night_bed: AudioStream
@export_range(-40.0, 6.0) var bed_volume_db: float = -10.0
@export var crossfade_seconds: float = 6.0

@export_group("Random One-Shots")
@export var one_shots: Array[OneShotEvent] = []
## Cap on simultaneous one-shot players (era-correct channel limit).
@export var max_oneshot_voices: int = 4

var _dn: DayNightManager
var _day_player: AudioStreamPlayer
var _night_player: AudioStreamPlayer
var _oneshot_pool: Array[AudioStreamPlayer] = []
var _event_timers: Array[float] = []
var _day_w: float = 1.0


func _ready() -> void:
	_ensure_bus()
	_dn = _find_day_night()

	_day_player = _make_bed(day_bed)
	_night_player = _make_bed(night_bed)

	for i in max_oneshot_voices:
		var p := AudioStreamPlayer.new()
		p.bus = bus_name
		add_child(p)
		_oneshot_pool.append(p)

	# Seed a randomised first-fire time for each event so they don't all
	# trigger together on the first second.
	for ev in one_shots:
		_event_timers.append(_roll_interval(ev as OneShotEvent))

	if _dn != null:
		_dn.time_changed.connect(func(_h, t): _day_w = _day_weight(t))
		_day_w = _day_weight(_dn.get_normalized())

	_apply_bed_volumes(true)


func _process(delta: float) -> void:
	_apply_bed_volumes(false, delta)
	_tick_one_shots(delta)


# ── looping beds ────────────────────────────────────────────────────────────
func _make_bed(stream: AudioStream) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus_name
	p.stream = stream
	p.volume_db = -80.0
	add_child(p)
	if stream != null:
		p.play()
	return p


func _apply_bed_volumes(immediate: bool, delta: float = 0.0) -> void:
	# Target linear gains from the day/night blend, then to dB.
	var bed_lin := db_to_linear(bed_volume_db)
	var day_target := bed_lin * _day_w
	var night_target := bed_lin * (1.0 - _day_w)
	if immediate:
		_set_player_linear(_day_player, day_target)
		_set_player_linear(_night_player, night_target)
		return
	var rate: float = 1.0 / maxf(0.05, crossfade_seconds)
	_lerp_player_linear(_day_player, day_target, rate * delta)
	_lerp_player_linear(_night_player, night_target, rate * delta)


func _set_player_linear(p: AudioStreamPlayer, lin: float) -> void:
	if p == null: return
	p.volume_db = linear_to_db(maxf(0.0001, lin))


func _lerp_player_linear(p: AudioStreamPlayer, target_lin: float, step: float) -> void:
	if p == null: return
	var cur := db_to_linear(p.volume_db)
	cur = move_toward(cur, target_lin, step)
	p.volume_db = linear_to_db(maxf(0.0001, cur))


# ── random one-shots ─────────────────────────────────────────────────────────
func _tick_one_shots(delta: float) -> void:
	for i in one_shots.size():
		var ev := one_shots[i] as OneShotEvent
		if ev == null or ev.clip == null:
			continue
		_event_timers[i] -= delta
		if _event_timers[i] <= 0.0:
			_event_timers[i] = _roll_interval(ev)
			# Probability gate weighted by time of day.
			var want_day := ev.day_bias
			var match_w := _day_w * want_day + (1.0 - _day_w) * (1.0 - want_day)
			if randf() <= match_w:
				_play_one_shot(ev)


func _play_one_shot(ev: OneShotEvent) -> void:
	var p := _free_voice()
	if p == null:
		return  # all voices busy — drop it (period-correct channel starvation)
	p.stream = ev.clip
	p.volume_db = ev.volume_db
	p.pitch_scale = 1.0 + randf_range(-ev.pitch_jitter, ev.pitch_jitter)
	p.play()


func _free_voice() -> AudioStreamPlayer:
	for p in _oneshot_pool:
		if not p.playing:
			return p
	return null


func _roll_interval(ev: OneShotEvent) -> float:
	if ev == null:
		return 9999.0
	return ev.mean_interval * randf_range(0.5, 1.5)


# ── helpers ──────────────────────────────────────────────────────────────────
func _day_weight(t: float) -> float:
	var sun_elev := sin((t - 0.25) * TAU)
	return smoothstep(-0.15, 0.20, sun_elev)


func _ensure_bus() -> void:
	if AudioServer.get_bus_index(bus_name) == -1:
		var idx := AudioServer.get_bus_count()
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, "Master")


func _find_day_night() -> DayNightManager:
	if day_night != NodePath(""):
		var n := get_node_or_null(day_night)
		if n is DayNightManager:
			return n
	return _search(get_tree().root)


func _search(root: Node) -> DayNightManager:
	if root is DayNightManager:
		return root
	for c in root.get_children():
		var f := _search(c)
		if f != null:
			return f
	return null
