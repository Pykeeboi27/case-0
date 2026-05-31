extends CharacterBody3D

var item_target_use = "none"
var interact = false

# ── Exports ──────────────────────────────────────────────────────────────────
@export var move_speed    : float = 3.5
@export var chase_speed   : float = 5.5
@export var roam_radius   : float = 10.0
@export var detect_radius : float = 12.0
@export var attack_range  : float = 1.8
@export var attack_damage : float = 20.0
@export var attack_windup : float = 0.45
@export var stun_duration : float = 3.0
@export var gravity       : float = 20.0
@export var turn_speed    : float = 8.0   # how fast vii rotates toward movement dir

@onready var nav_agent   : NavigationAgent3D = $NavigationAgent3D
@onready var anim_player : AnimationPlayer   = $AnimationPlayer

enum State { ROAMING, CHASING, STUNNED, ATTACKING, DEAD }

var state       : State = State.ROAMING
var roam_origin : Vector3
var player      : Node3D
var stun_timer  : float = 0.0
var frozen      : bool  = false

var _meshes        : Array[Node] = []
var _freeze_mat    : StandardMaterial3D
var _attack_timer  : float = 0.0
var _attack_landed : bool  = false

var _path_timer      : float = 0.0
const _PATH_INTERVAL : float = 0.25

@export var step_height : float = 0.55
var _step_col    : KinematicCollision3D = KinematicCollision3D.new()
var _last_h_dir  : Vector3 = Vector3.ZERO   # stall-recovery: last non-zero horizontal dir

var _roam_idle_timer : float = 0.0
const _ROAM_IDLE_MAX : float = 1.5

# ════════════════════════════════════════════════════════════════════════════
# Lifecycle
# ════════════════════════════════════════════════════════════════════════════

func _ready() -> void:
	roam_origin = global_position
	player      = get_tree().get_first_node_in_group("player")

	# Register in the "enemy" group so the wand's freeze spell can find us
	# (Wand.gd casts via get_nodes_in_group("enemy") -> enemy.freeze()).
	add_to_group("enemy")

	$AnimationTree.active = false
	anim_player.animation_finished.connect(_on_animation_finished)
	_play("Idle")

	_build_freeze_material()
	_meshes = find_children("*", "MeshInstance3D", true, false)

	# Stair settings — larger snap length helps vii stay grounded while descending
	floor_snap_length = 1.5
	floor_max_angle   = deg_to_rad(50.0)

	# Nav agent tuning — more forgiving waypoint arrival radii reduce over-correction
	nav_agent.path_desired_distance   = 0.5
	nav_agent.target_desired_distance = 1.1
	nav_agent.path_max_distance       = 5
	

	while NavigationServer3D.map_get_iteration_id(nav_agent.get_navigation_map()) == 0:
		await get_tree().physics_frame
	_pick_roam_target()


func _physics_process(delta: float) -> void:
	match state:
		State.ROAMING:   _roam(delta)
		State.CHASING:   _chase(delta)
		State.STUNNED:   _stunned(delta)
		State.ATTACKING: _attacking(delta)
		State.DEAD:      pass
	
	var interaction = $Head/RayCast3D
	if interaction.is_colliding():
		var object = interaction.get_collider()
		if !interact:
			if object.is_in_group("door"):
				object.interact(self)
				interact = true
				var t = get_tree().create_timer(2)
				await t.timeout
				interact = false
			
		

# ════════════════════════════════════════════════════════════════════════════
# Animation
# ════════════════════════════════════════════════════════════════════════════

func _play(anim_name: StringName) -> void:
	if anim_player.current_animation != anim_name:
		anim_player.play(anim_name, 0.2)


func _on_animation_finished(anim_name: StringName) -> void:
	if anim_name == "Stab" and state == State.ATTACKING:
		state = State.CHASING if player else State.ROAMING

# ════════════════════════════════════════════════════════════════════════════
# Roaming
# ════════════════════════════════════════════════════════════════════════════

func _roam(delta: float) -> void:
	_check_player_distance()

	# Wait at the destination for a moment before picking the next target
	if _roam_idle_timer > 0.0:
		_roam_idle_timer -= delta
		_play("Idle")
		_apply_gravity(delta)
		move_and_slide()
		return

	if nav_agent.is_navigation_finished():
		_roam_idle_timer = randf_range(0.4, _ROAM_IDLE_MAX)
		_pick_roam_target()
		return

	_move_toward_target(move_speed, delta)


func _pick_roam_target() -> void:
	var map  := nav_agent.get_navigation_map()
	var best := roam_origin

	for _i in 20:
		var offset    := Vector3(randf_range(-roam_radius, roam_radius), 0.0,
								 randf_range(-roam_radius, roam_radius))
		var candidate := roam_origin + offset
		# map_get_closest_point always returns a reachable nav-mesh point,
		# so we use the snapped position directly as the target
		var snapped := NavigationServer3D.map_get_closest_point(map, candidate)
		if snapped.distance_to(candidate) < 3.0:
			best = snapped
			break

	nav_agent.target_position = best

# ════════════════════════════════════════════════════════════════════════════
# Detection
# ════════════════════════════════════════════════════════════════════════════

func _check_player_distance() -> void:
	if player == null:
		return
	if global_position.distance_squared_to(player.global_position) <= detect_radius * detect_radius:
		state = State.CHASING

# ════════════════════════════════════════════════════════════════════════════
# Chasing
# ════════════════════════════════════════════════════════════════════════════

func _chase(delta: float) -> void:
	if player == null:
		state = State.ROAMING
		return

	var dist_sq := global_position.distance_squared_to(player.global_position)

	if dist_sq <= attack_range * attack_range:
		_start_attack()
		return

	if dist_sq > detect_radius * 1.3 * (detect_radius * 1.3):
		state = State.ROAMING
		_pick_roam_target()
		return

	# Throttle nav target updates — recalculating every frame thrashes the path
	_path_timer += delta
	if _path_timer >= _PATH_INTERVAL:
		_path_timer = 0.0
		nav_agent.target_position = player.global_position

	_move_toward_target(chase_speed, delta)

# ════════════════════════════════════════════════════════════════════════════
# Shared movement
# ════════════════════════════════════════════════════════════════════════════

func _move_toward_target(speed: float, delta: float) -> void:
	if nav_agent.is_navigation_finished():
		_play("Idle")
		_apply_gravity(delta)
		move_and_slide()
		_last_h_dir = Vector3.ZERO
		return

	var next_pos    := nav_agent.get_next_path_position()
	# True when the next waypoint is below us — we're on a descending path.
	var descending  := next_pos.y < global_position.y - 0.05
	var was_on_floor := is_on_floor()

	var h_dir := Vector3(next_pos.x - global_position.x, 0.0,
						 next_pos.z - global_position.z).normalized()

	if h_dir.length_squared() < 0.01:
		# Waypoint is nearly directly above/below (common at stair lips where the
		# nav path drops vertically). Reuse the last valid direction to keep
		# momentum through the step instead of stalling with zero velocity.
		if _last_h_dir.length_squared() > 0.01:
			h_dir = _last_h_dir
		else:
			_apply_gravity(delta)
			move_and_slide()
			return

	_last_h_dir = h_dir

	velocity.x = h_dir.x * speed
	velocity.z = h_dir.z * speed
	_apply_gravity(delta)
	move_and_slide()

	# Only climb step-ups when actually ascending. On descent the step-up
	# function would shove Vii upward at every riser face, creating the
	# jitter/catch that prevents him from going downstairs.
	if descending:
		_handle_step_down(h_dir, was_on_floor)
	else:
		_handle_step_up(h_dir)

	var target_y := atan2(-h_dir.x, -h_dir.z)
	rotation.y   = lerp_angle(rotation.y, target_y, delta * turn_speed)
	_play("Walk")


func _handle_step_up(h_dir: Vector3) -> void:
	if not is_on_floor() or h_dir.length_squared() < 0.01:
		return

	var riser_hit := false
	for i in get_slide_collision_count():
		if absf(get_slide_collision(i).get_normal().y) < 0.7:
			riser_hit = true
			break
	if not riser_hit:
		return

	var motion := h_dir.normalized() * 0.25

	var up_xform := global_transform
	up_xform.origin += Vector3.UP * step_height
	if test_move(up_xform, motion):
		return

	var fwd_xform := up_xform
	fwd_xform.origin += motion
	if not test_move(fwd_xform, Vector3.DOWN * step_height, _step_col):
		return

	var rise := step_height - _step_col.get_travel().length()
	if rise > 0.001:
		global_position.y += rise


func _handle_step_down(h_dir: Vector3, was_on_floor: bool) -> void:
	# When descending, the capsule can briefly lose floor contact at the lip of a
	# step before floor_snap re-engages. Probe down and commit to the lower tread
	# so Vii doesn't teeter or get stuck at the edge.
	if not was_on_floor or h_dir.length_squared() < 0.01:
		return
	if is_on_floor():
		return  # floor_snap kept contact — nothing to do

	# Look for a surface within step_height below current position.
	if not test_move(global_transform, Vector3.DOWN * step_height, _step_col):
		return  # nothing in range — genuine ledge, let gravity take over

	var drop := _step_col.get_travel().length()
	if drop > 0.001:
		global_position.y -= drop


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		if velocity.y < 0:
			velocity.y = -2.0

# ════════════════════════════════════════════════════════════════════════════
# Attacking
# ════════════════════════════════════════════════════════════════════════════

func _start_attack() -> void:
	state          = State.ATTACKING
	velocity.x     = 0.0
	velocity.z     = 0.0
	_attack_timer  = attack_windup
	_attack_landed = false
	_play("Stab")


func _attacking(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_apply_gravity(delta)
	move_and_slide()

	if player:
		var to_player := player.global_position - global_position
		to_player.y   = 0.0
		if to_player.length() > 0.01:
			var target_y := atan2(-to_player.x, -to_player.z)
			rotation.y   = lerp_angle(rotation.y, target_y, delta * turn_speed)

	if not _attack_landed:
		_attack_timer -= delta
		if _attack_timer <= 0.0:
			_attack_landed = true
			_land_hit()


func _land_hit() -> void:
	if player == null or not player.has_method("take_damage"):
		return
	if global_position.distance_squared_to(player.global_position) <= attack_range * attack_range:
		player.take_damage(attack_damage)

# ════════════════════════════════════════════════════════════════════════════
# Stunned / Frozen
# ════════════════════════════════════════════════════════════════════════════

func stun() -> void:
	if state == State.DEAD:
		return
	state      = State.STUNNED
	stun_timer = stun_duration
	velocity.x = 0.0
	velocity.z = 0.0


func freeze(duration: float) -> void:
	if state == State.DEAD:
		return
	state      = State.STUNNED
	stun_timer = duration
	velocity.x = 0.0
	velocity.z = 0.0
	_set_frozen(true)


func _set_frozen(on: bool) -> void:
	frozen = on
	for mesh in _meshes:
		mesh.material_override = _freeze_mat if on else null


func _build_freeze_material() -> void:
	_freeze_mat                  = StandardMaterial3D.new()
	_freeze_mat.albedo_color     = Color(0.55, 0.8, 1.0, 0.7)
	_freeze_mat.transparency     = BaseMaterial3D.TRANSPARENCY_ALPHA
	_freeze_mat.emission_enabled = true
	_freeze_mat.emission         = Color(0.4, 0.7, 1.0)


func _stunned(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_apply_gravity(delta)
	move_and_slide()
	_play("Idle")
	stun_timer -= delta
	if stun_timer <= 0.0:
		if frozen:
			_set_frozen(false)
		state = State.ROAMING
		_pick_roam_target()

# ════════════════════════════════════════════════════════════════════════════
# Death
# ════════════════════════════════════════════════════════════════════════════

func die() -> void:
	if state == State.DEAD:
		return
	if frozen:
		_set_frozen(false)
	state    = State.DEAD
	velocity = Vector3.ZERO
	move_and_slide()
	_play("Death")
	
