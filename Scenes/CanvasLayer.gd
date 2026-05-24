extends CanvasLayer
@onready var label = $Panel
@onready var label_text = $Panel/Label
func _ready():
	
	label.modulate.a = 0
	label.show()

	var t = get_tree().create_timer(0.2)
	await t.timeout

	label.modulate.a = 1

	await get_tree().create_timer(3.0).timeout

	label.modulate.a = 0
	label.hide()

func _show_objective(objective: String):
	label_text.text = objective
	
	label.modulate.a = 0
	label.show()

	var t = get_tree().create_timer(0.2)
	await t.timeout

	label.modulate.a = 1

	await get_tree().create_timer(3.0).timeout

	label.modulate.a = 0
	label.hide()
