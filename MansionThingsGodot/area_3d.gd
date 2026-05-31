extends Area3D

@onready var door = $"../.."

func _on_body_entered(body: CharacterBody3D) -> void:
	print(body)
	if body.is_in_group("enemy"):
		door.interact(body)
