extends StaticBody3D

@onready var objective_system = $"../../../CanvasLayer"
@export var objective_label: String
var show_objective = true
@export var interaction_label: String
@export var required_item: String
@onready var interact_wall = $CanvasLayer/HBoxContainer/Label
@onready var animationplayer = $Sketchfab_Scene/AnimationPlayer
var is_blocked = true

func interact(player):
	if show_objective:
		interact_wall.text = "This wall seems suspicious, there might be something to remove this"
		var t = get_tree().create_timer(2)
		await t.timeout
		interact_wall.text = ""
		objective_system._show_objective(objective_label)
		show_objective = false
		return
	
	if player.item_target_use == "wall" and is_blocked:
		is_blocked = false
		player.animationplayer.play("reach_out")
		animationplayer.play("HIT")
		await animationplayer.animation_finished
		player.animationplayer.play("RESET")
		queue_free()
		return
	elif player.item_target_use != "wall" and is_blocked:
		interact_wall.text = "This wall seems suspicious, there might be something to remove this"
		var t = get_tree().create_timer(2)
		await t.timeout
		interact_wall.text = ""
		return
