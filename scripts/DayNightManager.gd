extends Node
class_name DayNightManager
## ─────────────────────────────────────────────────────────────────────────
## DayNightManager  —  the single source of truth for time-of-day.
##
## This node owns the 24-hour clock and nothing else. It does NOT touch the
## sky, lights, or environment directly; instead it emits a normalised time
## value that the other three controllers subscribe to. That decoupling is
## deliberate: you can drive the whole world from this one signal, swap any
## controller out, or scrub time from a debug slider without the systems
## knowing about each other.
##
## Add this as an autoload (Project ▸ Autoload, name "DayNight") OR drop it
## into a scene as a plain node. Both work; autoload makes time global.
##
## Signals:
##   time_changed(hours: float, normalized: float)
##       fired every frame the clock advances. `hours` is 0..24,
##       `normalized` is 0..1 (0 = midnight, 0.5 = noon).
##   phase_changed(phase: Phase)
##       fired when we cross into DAWN / DAY / DUSK / NIGHT.
## ─────────────────────────────────────────────────────────────────────────

signal time_changed(hours: float, normalized: float)
signal phase_changed(phase: int)

enum Phase { DAWN, DAY, DUSK, NIGHT }

@export_group("Clock")
## Starting time in 24-hour float form (e.g. 6.5 = 06:30). HUMID_DUSK-friendly
## default of 17.5 so the scene opens on that golden-hour look.
@export_range(0.0, 24.0, 0.01) var start_hour: float = 17.5
## Run the clock automatically. Turn off to freeze time and scrub manually.
@export var running: bool = true
## How many in-game minutes pass per real second.
## 1.0 → a full day takes 24 real minutes. 60.0 → a day per 24 real seconds.
@export_range(0.0, 240.0, 0.5) var minutes_per_second: float = 12.0

@export_group("Phase Boundaries (hours)")
## When dawn begins / day begins / dusk begins / night begins. Tunable so you
## can stretch the "magic hours" that read best in this aesthetic.
@export var dawn_start: float = 5.0
@export var day_start: float = 7.5
@export var dusk_start: float = 18.0
@export var night_start: float = 20.5

var current_hour: float = 0.0
var _phase: int = Phase.DAY


func _ready() -> void:
	current_hour = start_hour
	_phase = _phase_for_hour(current_hour)
	# Emit once so subscribers initialise to the correct look on the first frame.
	_emit_now()
	phase_changed.emit(_phase)


func _process(delta: float) -> void:
	if not running:
		return
	# 60 in-game minutes = 1 hour, so hours advance at minutes_per_second/60.
	current_hour += (minutes_per_second / 60.0) * delta
	while current_hour >= 24.0:
		current_hour -= 24.0
	_emit_now()
	var p := _phase_for_hour(current_hour)
	if p != _phase:
		_phase = p
		phase_changed.emit(_phase)


## 0..1 where 0 = midnight, 0.5 = noon. Most shaders/curves want this form.
func get_normalized() -> float:
	return current_hour / 24.0


## Set the time directly (0..24). Useful for debug sliders or scripted events.
func set_hour(h: float) -> void:
	current_hour = fposmod(h, 24.0)
	_emit_now()
	var p := _phase_for_hour(current_hour)
	if p != _phase:
		_phase = p
		phase_changed.emit(_phase)


func get_phase() -> int:
	return _phase


## True between night_start and dawn_start (handles the midnight wrap).
func is_night() -> bool:
	return current_hour >= night_start or current_hour < dawn_start


func _emit_now() -> void:
	time_changed.emit(current_hour, get_normalized())


func _phase_for_hour(h: float) -> int:
	if h >= dawn_start and h < day_start:
		return Phase.DAWN
	elif h >= day_start and h < dusk_start:
		return Phase.DAY
	elif h >= dusk_start and h < night_start:
		return Phase.DUSK
	else:
		return Phase.NIGHT
