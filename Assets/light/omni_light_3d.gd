@tool

extends Light3D

enum FlickerType { BULB, FIRE, PULSE }

@export var flicker_type: FlickerType = FlickerType.BULB
@export var base_energy: float = 1.0
@export_range(0.1, 5.0, 0.1, "suffix:x") var flicker_speed: float = 1.0

@export_group("Bulb Setting")
@export_range(0.0, 1.0) var bulb_intensity_range: float = 0.3
@export_range(0.0, 1.0) var bulb_flicker_chance: float = 0.15
@export_range(0.01, 1.0, 0.01, "suffix:s") var bulb_check_interval: float = 0.1
@export_range(1.0, 20.0) var bulb_smooth_speed: float = 10.0
@export var bulb_snap: bool = true

var time_accumulator: float = 0.0
var target_energy: float = 1.0
var current_energy: float = 1.0

func _ready():
	current_energy = base_energy
	target_energy = base_energy
	light_energy = base_energy

func _process(delta):
	if Engine.is_editor_hint():
		return
	match flicker_type:
		FlickerType.BULB:
			_process_bulb_flicker(delta)
		FlickerType.FIRE:
			pass
		FlickerType.PULSE:
			pass

func _process_bulb_flicker(delta):
	time_accumulator += delta * flicker_speed

	if time_accumulator >= bulb_check_interval:
		time_accumulator = 0.0
		if randf() < bulb_flicker_chance:
			var flicker_amount := randf_range(0.0, bulb_intensity_range)
			target_energy = base_energy - (base_energy * flicker_amount)
		else:
			target_energy = base_energy

	var new_energy : float = target_energy if bulb_snap \
		else lerpf(current_energy, target_energy, delta * bulb_smooth_speed)

	# Only write to the render property when the value actually changed —
	# light_energy is an expensive setter that dirties the render pipeline.
	if absf(new_energy - current_energy) > 0.001:
		current_energy = new_energy
		light_energy   = current_energy
		
