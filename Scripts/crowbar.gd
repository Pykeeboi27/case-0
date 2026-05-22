extends StaticBody3D

var is_equipped = false
@onready var animationplayer = $AnimationPlayer

func _ready() -> void:
	if is_equipped:
		rotation.x = 180
		rotation.z = 230
	else:
		rotation.z = 180.0
		rotation.y = 0
		rotation.x = 0
