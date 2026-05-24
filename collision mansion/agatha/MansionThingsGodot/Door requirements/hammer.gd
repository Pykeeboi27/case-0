extends MeshInstance3D

var is_equipped = false

func _ready() -> void:
	if is_equipped:
		rotation.x = 45
		rotation.y = -45
	
