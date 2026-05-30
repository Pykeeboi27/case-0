extends CharacterBody3D #physics
@export var moveSpeed: float = 10.0
@export var crouchSpeed: float = 5.0
@export var jumpForce: float = 10.0
@export var gravity: float = 30.0
@export var maxStepHeight: float = 0.55

var isCrouching: bool = false
var _standHeight: float
const _CROUCH_HEIGHT : float = 2
const _CROUCH_CAM_Y  : float = 1.8

# Cached references — avoids get_tree() searches every frame
var _cachedEnemy : Node3D = null
# Pre-allocated collision objects — avoids per-frame GC pressure in _handle_step_up
var _stepDownCol : KinematicCollision3D = KinematicCollision3D.new()

@onready var collisionShape : CollisionShape3D = $CollisionShape3D

#health
@export var max_health: float = 100.0
var current_health: float = 100.0
var dead: bool = false

#camera look
var minLookAngle: float = -90.0
var maxLookAngle: float = 90.0
var lookSensitivity: float = 0.2

#vectors
var mouseDelta: Vector2 = Vector2()

#Physics and Pick up Objects
var pickedObject
var objectPullPower: float = 4.0
var current_item = null
var item_target_use: String = "none"
var footstepTimer: float = 0.0
var footstepInterval: float = 0.25 
var heartbeatRadius : float = 7.5 # enemy radius
@export var ambience_sounds: Array[AudioStream] = []
var ambienceTimer: float = 0.0
var ambienceInterval: float = 0.0
var _pause_menu_scene = preload("res://Scenes/PauseMenu.tscn")
var _pause_menu: CanvasLayer

# --- HEAD BOB ---
@export var bobFrequency: float = 20.0
@export var bobAmplitudeY: float = 0.2   # up/down
@export var bobAmplitudeX: float = 0.15   # left/right

var bobTime: float = 0.0
var cameraDefaultPosition: Vector3
# ----------------

#player components
@onready var camera = get_node("Camera3D")
@onready var interaction = get_node("Camera3D/Interaction")
@onready var hand = get_node("Camera3D/Hand")
@onready var labeltext = $CanvasLayer/InteractContainer/InteractLabel
@onready var itemhand = get_node("Camera3D/Hands/ItemHand")
@onready var footstepPlayer = get_node("FootstepAudioPlayer") # footstep
@onready var heartbeatPlayer = $HeartbeatPlayer # near enemy
@onready var ambiencePlayer = $AmbiencePlayer # ambience
@onready var healthBar = $CanvasLayer/HealthBar
@onready var damageFlash = $CanvasLayer/DamageFlash
@onready var deathScreen = $DeathScreen
@onready var hitPlayer = $HitPlayer
@onready var deathSoundPlayer = $DeathSoundPlayer
@onready var animationplayer = $AnimationPlayer

func _ready():
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	
	# Set fullscreen (Godot 4 way)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	
	cameraDefaultPosition = camera.position
	_standHeight = collisionShape.shape.height
	Inventory.connect("slot_selected", Callable(self, "_on_slot_selected"))
	_randomize_ambience_timer()

	# Snap to the floor while descending stairs so the player doesn't briefly go airborne
	# between steps (which caused the "bouncing" when going down)
	floor_snap_length = 0.4
	# Don't let a wall touch register as floor — prevents spurious is_on_floor() on walls.
	floor_block_on_wall = true
	# Allow walking up steeper surfaces (matches Vii's setting)
	floor_max_angle = deg_to_rad(50.0)

	current_health = max_health
	healthBar.max_value = max_health
	healthBar.value = current_health
	deathScreen.visible = false

	_pause_menu = _pause_menu_scene.instantiate()
	add_child(_pause_menu)

func _input(event):
	if event is InputEventKey and event.is_action_pressed("ui_cancel") and not dead:
		_pause_menu.show_menu()
		return
	if dead:
		return
	#mouse movement
	if event is InputEventMouseMotion:
		mouseDelta = event.relative
	
	if event.is_action_pressed("slot_1"):
		Inventory.select_slot(0)
	elif event.is_action_pressed("slot_2"):
		Inventory.select_slot(1)
	elif event.is_action_pressed("slot_3"):
		Inventory.select_slot(2)
	elif event.is_action_pressed("slot_4"):
		Inventory.select_slot(3)
	elif event.is_action_pressed("slot_5"):
		Inventory.select_slot(4)
	

func _process(delta):
	# damage flash fades back out
	if damageFlash.color.a > 0.0:
		damageFlash.color.a = max(damageFlash.color.a - delta * 1.5, 0.0)

	if dead:
		return

	#rotate camera along x-axis
	camera.rotation_degrees -= Vector3(rad_to_deg(mouseDelta.y),0,0)*lookSensitivity*delta
	#clamp the vertical camera rotation
	camera.rotation_degrees.x = clamp(camera.rotation_degrees.x, minLookAngle, maxLookAngle)
	#rotate player along y-axis
	rotation_degrees -= Vector3(0, rad_to_deg(mouseDelta.x), 0)*lookSensitivity*delta
	#reset the mouse delta vector
	mouseDelta = Vector2()

func _physics_process(delta):
	if dead:
		return
	#reset the x and z velocity
	velocity.x = 0
	velocity.z = 0

	var input = Vector2()

	#movement inputs
	if Input.is_action_pressed("move_forward"):
		input.y -= 1
	if Input.is_action_pressed("move_backward"):
		input.y += 1
	if Input.is_action_pressed("move_left"):
		input.x -= 1
	if Input.is_action_pressed("move_right"):
		input.x += 1

	#normalize the input so no faster movement diagonally
	input = input.normalized()

	_handle_crouch()

	#get out forward and right directions
	var forward = global_transform.basis.z
	var right = global_transform.basis.x
	var currentSpeed := crouchSpeed if isCrouching else moveSpeed
	velocity.z = (forward*input.y + right*input.x).z * currentSpeed
	velocity.x = (forward*input.y + right*input.x).x * currentSpeed
	
	  # footsteps
	var isWalking = input.length() > 0 and is_on_floor()
	if isWalking:
		footstepTimer -= delta
		if footstepTimer <= 0.0:
			footstepPlayer.play()
			footstepTimer = footstepInterval
	else:
		footstepTimer = 0.0
	
	# when enemy is near
	_check_heartbeat()
	
	# ambience wind noise
	_check_ambience(delta)
	
	#apply gravity
	velocity.y -= gravity * delta

	# Capture intended direction BEFORE move_and_slide — the engine zeroes it out
	# when blocked by a riser, so we must save it here or _handle_step_up sees nothing.
	var h_before := Vector3(velocity.x, 0.0, velocity.z)

	#move the player
	move_and_slide()

	# After sliding, check if a climbable stair riser was hit and lift onto it
	_handle_step_up(delta, h_before)

	#jump
	if Input.is_action_just_pressed("jump") and is_on_floor() and not isCrouching:
		velocity.y = jumpForce

	# --- HEAD BOB ---
	var isMoving = input.length() > 0 and is_on_floor()
	var camBaseY := _CROUCH_CAM_Y if isCrouching else cameraDefaultPosition.y
	var camBase  := Vector3(cameraDefaultPosition.x, camBaseY, cameraDefaultPosition.z)

	if isMoving:
		bobTime += delta * bobFrequency
		var bobY = sin(bobTime) * bobAmplitudeY
		var bobX = cos(bobTime * 0.5) * bobAmplitudeX
		camera.position.x = camBase.x + bobX
		camera.position.y = lerp(camera.position.y, camBase.y + bobY, delta * 10.0)
	else:
		bobTime = 0.0
		camera.position = camera.position.lerp(camBase, delta * 8.0)
	# ----------------

	#picking up and dropping objects
	if Input.is_action_just_pressed('pick_up'):
		pickObjects()
	if Input.is_action_just_pressed('drop'):
		dropObjects()

	#picking up objects from rayCast to postion3D
	if pickedObject != null:
		var a = pickedObject.global_transform.origin
		var b = hand.global_transform.origin
		pickedObject.set_linear_velocity((b-a)*objectPullPower)
	
	labeltext.hide()
	
	if interaction.is_colliding():
		var target = interaction.get_collider()
		if target != null and target.has_method("interact"):
			labeltext.show()
				
			if Input.is_action_just_pressed("interact"):
				target.interact(self)
			
func _handle_step_up(delta: float, intended_h: Vector3) -> void:
	# Lift the player onto a stair step. Uses the intended (pre-slide) horizontal
	# direction so a riser-blocked move_and_slide doesn't zero out the probe vector.
	if not is_on_floor() or intended_h.length_squared() < 0.01:
		return

	# Use slide collision data (still valid after move_and_slide) to confirm we hit
	# a wall-like surface — i.e. a stair riser, not a slope.
	# Threshold 0.7 (~45°) catches corner contacts at the tread/riser junction where
	# the capsule reports normals partway between horizontal and vertical.
	var riser_hit := false
	for i in get_slide_collision_count():
		if absf(get_slide_collision(i).get_normal().y) < 0.7:
			riser_hit = true
			break
	if not riser_hit:
		return

	# Fixed probe distance so low-speed movement doesn't shrink the probe to nothing.
	var motion := intended_h.normalized() * 0.25

	# At maxStepHeight above, is the way forward clear? Still blocked = real wall.
	var up_xform := global_transform
	up_xform.origin += Vector3.UP * maxStepHeight
	if test_move(up_xform, motion):
		return

	# Forward is clear at step height. Probe down to land on the step surface.
	var fwd_xform := up_xform
	fwd_xform.origin += motion
	if not test_move(fwd_xform, Vector3.DOWN * maxStepHeight, _stepDownCol):
		return   # ledge — no step below

	var rise := maxStepHeight - _stepDownCol.get_travel().length()
	if rise > 0.001:
		global_position.y += rise


func window_activity():
	if Input.is_action_just_pressed("ui_cancel"):
		if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		else:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func pickObjects():
	var collider = interaction.get_collider()
	if collider != null and collider is RigidBody3D:
		print("Test if working")
		pickedObject = collider

func dropObjects():
	if pickedObject != null:
		print("Dropping?")
		pickedObject = null
		
func pickup_item(item):
	return Inventory.add_item(item)

func _on_slot_selected(index):
	var item = Inventory.hotbar[index]

	if current_item:
		current_item.queue_free()
		current_item = null

	if item and item.mesh_scene:
		current_item = item.mesh_scene.instantiate()
		item_target_use = item.target_use
		current_item.is_equipped = true
		itemhand.add_child(current_item)
	else:
		item_target_use = ""

func take_damage(amount: float) -> void:
	if dead:
		return
	current_health = max(current_health - amount, 0.0)
	healthBar.value = current_health
	damageFlash.color.a = 0.45
	hitPlayer.play()
	if current_health <= 0.0:
		die()

func die() -> void:
	dead = true
	deathSoundPlayer.play()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	deathScreen.visible = true


func _check_heartbeat() -> void:
	# Lazy-cache the enemy so we never do a tree search more than once.
	if _cachedEnemy == null or not is_instance_valid(_cachedEnemy):
		_cachedEnemy = get_tree().get_first_node_in_group("enemy")
	if _cachedEnemy == null:
		heartbeatPlayer.stop()
		return
	var dist = global_position.distance_to(_cachedEnemy.global_position)
	if dist <= heartbeatRadius:
		if not heartbeatPlayer.playing:
			heartbeatPlayer.play()
	else:
		heartbeatPlayer.stop()

func _check_ambience(delta: float) -> void:
	ambienceTimer -= delta
	if ambienceTimer <= 0.0:
		_play_random_ambience()
		_randomize_ambience_timer()

func _play_random_ambience() -> void:
	if ambience_sounds.size() == 0:
		return
	var random_sound = ambience_sounds[randi() % ambience_sounds.size()]
	ambiencePlayer.stream = random_sound
	ambiencePlayer.play()

func _randomize_ambience_timer() -> void:
	ambienceTimer = randf_range(5.0, 20.0)

func _handle_crouch() -> void:
	# is_key_pressed is more reliable than input actions for modifier keys like Ctrl.
	var want : bool = Input.is_key_pressed(KEY_CTRL)
	var cap  : CapsuleShape3D = collisionShape.shape as CapsuleShape3D
	if cap == null:
		return
	if want and not isCrouching:
		isCrouching = true
		cap.height = _CROUCH_HEIGHT
	elif not want and isCrouching:
		_try_stand(cap)

func _try_stand(cap : CapsuleShape3D) -> void:
	var up := global_transform
	up.origin += Vector3.UP * ((_standHeight - _CROUCH_HEIGHT) * 0.15)
	if test_move(up, Vector3.UP * 0.2):
		return
	isCrouching = false
	cap.height = _standHeight
