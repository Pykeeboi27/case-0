extends Node3D

var flashlight_on := false
var is_equipped = false
var target_use: String = "none"

var _lastBattery : float = -1.0

@onready var batteryicon : ProgressBar = $Battery
@onready var spotLight   : SpotLight3D = $SpotLight3D

func _ready():
	if not is_equipped:
		batteryicon.hide()

func _input(event: InputEvent) -> void:
	if Input.is_action_just_pressed("flashlight") and is_equipped:
		if batteryicon.value > 0 or flashlight_on:
			flashlight_on = !flashlight_on
			spotLight.light_energy = 16 if flashlight_on else 0

func _physics_process(delta: float) -> void:
	if flashlight_on and Inventory.current_battery > 0:
		Inventory.current_battery -= (Inventory.max_battery / 300.0) * delta
	else:
		if flashlight_on:
			flashlight_on = false
			spotLight.light_energy = 0

	# Only redraw the battery UI when the value meaningfully changes
	if absf(Inventory.current_battery - _lastBattery) > 0.05:
		batteryicon.value = Inventory.current_battery
		_lastBattery = Inventory.current_battery
