extends Resource
class_name OneShotEvent
## One scheduled random ambient event (e.g. a distant dog bark, a passing car).
## Create these as .tres resources or inline in AmbientSoundManager's
## `one_shots` array via the inspector's "+" button.

@export var clip: AudioStream
## Average seconds between plays. Actual interval is randomised ±50%.
@export var mean_interval: float = 30.0
## Time-of-day weighting: how likely this is to fire during day vs night.
## 1.0 = day only, 0.0 = night only, 0.5 = anytime.
@export_range(0.0, 1.0) var day_bias: float = 0.5
@export_range(-30.0, 6.0) var volume_db: float = -8.0
@export_range(0.0, 0.3) var pitch_jitter: float = 0.06
