extends Node3D

var is_open = false
var opened_once = false
var opened_right = false
var opened_left = false
var in_cd = false
@export var is_locked = false
@export var lock_door_label: String = ""
@export var required_item: String
@export var target_door: String
@onready var animationplayer = $Door/AnimationPlayer
@onready var interact_door = $CanvasLayer/HBoxContainer/Label
@onready var timer = $Timer
	
func interact(player):
	
	if in_cd:
		return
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
		open_door(player)
	elif is_open and !is_locked:
		close_door(player)
	
func open_door(body: Node3D):
	var to_body = body.global_position - global_position
	var door_right = global_transform.basis.z
	var side = door_right.dot(to_body)
	if side < 0:
		animationplayer.play("door_open")
		await animationplayer.animation_finished
		opened_right = true
		is_open = true
	else:
		animationplayer.play("door_open_opposite")
		await animationplayer.animation_finished
		is_open = true
		opened_left = true

func close_door(body: Node3D):
	if opened_right:
		animationplayer.play("door_close")
		await animationplayer.animation_finished
		is_open = false
		opened_right = false
	if opened_left:
		animationplayer.play("door_close_opposite")
		await animationplayer.animation_finished
		is_open = false
		opened_left = false
	
func _on_timer_timeout() -> void:
	interact_door.text = ""
