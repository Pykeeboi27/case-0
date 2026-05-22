extends Node3D

var is_open = false
var opened_once = false
@export var is_locked = true
@export var is_barricade = true
@export var lock_door_label: String = ""
@export var required_item: String
@export var target_door: String
@onready var animationplayer = $Door/AnimationPlayer
@onready var interact_door = $CanvasLayer/HBoxContainer/Label
@onready var timer = $Timer
	
func interact(player):
	var interaction_point = $Marker3D
	#the door will only get unlocked  once the padlock and barricade is removed
	if player.item_target_use == "barricade" and is_barricade:
		is_barricade = false
		player.animationplayer.play("reach_out")
		await player.animationplayer.animation_finished
		animationplayer.play("remove_barricade")
		await animationplayer.animation_finished
		player.animationplayer.play("RESET")
		return
	elif player.item_target_use != "barricade" and is_barricade:
		interact_door.text = "Theres something blocking the door before I can open it"
		timer.start(1)
		return

	if player.item_target_use == target_door and is_locked:
		if animationplayer.has_animation("unlock"):
			animationplayer.play("unlock")
		is_locked = false
		return
	elif player.item_target_use != target_door and is_locked:
		interact_door.text = "The door is still lock, I might need a key to unlock it"
		timer.start(1)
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
	
func _on_timer_timeout() -> void:
	interact_door.text = ""
