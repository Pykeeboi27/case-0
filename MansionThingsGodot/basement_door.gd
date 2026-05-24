extends Node3D

@onready var objective_system = $"../../../CanvasLayer"
var objective_label: String
var show_objective = true
var is_open = false
var opened_once = false
var first_objective = true
var second_objective = true
@export var is_locked = true
@export var is_barricade = true
@export var lock_door_label: String = ""
@export var required_item: String
@export var target_door: String
@onready var animationplayer = $Door/AnimationPlayer
@onready var interact_door = $CanvasLayer/HBoxContainer/Label
	
func interact(player):
	
	if first_objective:
		interact_door.text = "Theres something blocking the door before I can open it"
		var t = get_tree().create_timer(2)
		await t.timeout
		interact_door.text = ""
		objective_label = "Objective: Find the crowbar"
		_objective(objective_label)
		first_objective = false
		return
	#the door will only get unlocked  once the padlock and barricade is removed
	if player.item_target_use == "barricade" and is_barricade:
		_remove_barricade(player)
		return
	elif player.item_target_use != "barricade" and is_barricade:
		interact_door.text = "Theres something blocking the door before I can open it"
		var t = get_tree().create_timer(2)
		await t.timeout
		interact_door.text = ""
		return
	
	if second_objective:
		interact_door.text = "The door is still lock, I might need a key to unlock it"
		var t = get_tree().create_timer(2)
		await t.timeout
		interact_door.text = ""
		objective_label = "Objective: Find the key"
		show_objective = true
		_objective(objective_label)
		second_objective = false
		return
	if player.item_target_use == target_door and is_locked:
		if animationplayer.has_animation("unlock"):
			animationplayer.play("unlock")
		is_locked = false
		return
	elif player.item_target_use != target_door and is_locked:
		interact_door.text = "The door is still lock, I might need a key to unlock it"
		var t = get_tree().create_timer(2)
		await t.timeout
		interact_door.text = ""
		return
		
	if !is_open and !is_locked:
		open_door()
	elif is_open and !is_locked:
		close_door()
		
func open_door():
	animationplayer.play("door_open")
	await animationplayer.animation_finished
	is_open = true

func close_door():
	animationplayer.play("door_close")
	await animationplayer.animation_finished
	is_open = false
	
func _remove_barricade(player):
	is_barricade = false
	player.animationplayer.play("reach_out")
	await player.animationplayer.animation_finished
	animationplayer.play("remove_barricade")
	await animationplayer.animation_finished
	$Shelf.queue_free()
	player.animationplayer.play("RESET")

func _objective(label):
	if show_objective:
		objective_system._show_objective(label)
		show_objective = false
		return
