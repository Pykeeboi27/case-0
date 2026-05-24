extends CanvasLayer

@onready var restart_button : Button = $Center/VBox/RestartButton

func _ready() -> void:
	restart_button.pressed.connect(_on_restart_pressed)

func _on_restart_pressed() -> void:
	Inventory._inventory_restart()
	get_tree().reload_current_scene()
	Inventory.current_battery = Inventory.max_battery
