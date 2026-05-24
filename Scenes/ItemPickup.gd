extends Area3D

@export var item_data: Resource

func interact(player):
	if player.pickup_item(item_data):
		queue_free()

func _ready():
	var item_spawners = get_tree().get_nodes_in_group("itemspawner")
	if item_data and item_data.mesh_scene:
		var mesh = item_data.mesh_scene.instantiate()
		var pick_location = item_spawners.pick_random()
		var item_location = pick_location.global_transform
		global_transform = item_location
		pick_location.remove_from_group("itemspawner")
		add_child(mesh)
