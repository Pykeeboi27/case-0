extends Node3D

var is_open = false
var opened_once = false
@export var is_locked = false
@export var lock_door_label: String = ""
@export var required_item: String
@export var target_door: String
@onready var animationplayer = $Door/AnimationPlayer
@onready var interact_door = $CanvasLayer/HBoxContainer/Label
@onready var timer = $Timer
	
func interact(player):
	
	#will only unlock the door the player equips the required item
	
	if player.item_target_use == target_door and is_locked:
		if animationplayer.has_animation("unlock"):
			animationplayer.play("unlock")
		is_locked = false
		return
	elif player.item_target_use != target_door and is_locked:
		interact_door.text = lock_door_label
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
