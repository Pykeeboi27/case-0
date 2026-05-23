extends CharacterBody3D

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

# ── Stuck detection ───────────────────────────────────────────────────────────
# Every _STUCK_INTERVAL seconds, check if vii moved less than _STUCK_MIN_MOVE.
# If so, nudge it and pick a new target to break out of corners.
var _stuck_timer    : float   = 0.0
var _last_pos_check : Vector3 = Vector3.ZERO
const _STUCK_INTERVAL : float = 2.0
const _STUCK_MIN_MOVE : float = 0.4

# ── Chase path throttle ───────────────────────────────────────────────────────
# Only push a new target position to the nav agent every _PATH_INTERVAL seconds.
# Updating every frame causes constant path recalculation and micro-jitter.
var _path_timer : float = 0.0
const _PATH_INTERVAL : float = 0.25

# ── Roam idle ─────────────────────────────────────────────────────────────────
# Brief pause at each roam waypoint before picking the next one.
var _roam_idle_timer : float = 0.0
const _ROAM_IDLE_MAX : float = 1.5

# ════════════════════════════════════════════════════════════════════════════
# Lifecycle
# ════════════════════════════════════════════════════════════════════════════

func _ready() -> void:
	roam_origin     = global_position
	_last_pos_check = global_position
	player = get_tree().get_first_node_in_group("player")

	$AnimationTree.active = false
	anim_player.animation_finished.connect(_on_animation_finished)
	_play("Idle")

	_build_freeze_material()
	_meshes = find_children("*", "MeshInstance3D", true, false)

	# Stair settings — larger snap length helps vii stay grounded while descending
	floor_snap_length = 1.0
	floor_max_angle   = deg_to_rad(50.0)

	# Nav agent tuning — more forgiving waypoint arrival radii reduce over-correction
	nav_agent.path_desired_distance   = 0.8
	nav_agent.target_desired_distance = 1.2
	nav_agent.path_max_distance       = 5.0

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

	_check_stuck(delta)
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
	if global_position.distance_to(player.global_position) <= detect_radius:
		state = State.CHASING

# ════════════════════════════════════════════════════════════════════════════
# Chasing
# ════════════════════════════════════════════════════════════════════════════

func _chase(delta: float) -> void:
	if player == null:
		state = State.ROAMING
		return

	var dist := global_position.distance_to(player.global_position)

	if dist <= attack_range:
		_start_attack()
		return

	if dist > detect_radius * 1.3:
		state = State.ROAMING
		_pick_roam_target()
		return

	# Throttle nav target updates — recalculating every frame thrashes the path
	_path_timer += delta
	if _path_timer >= _PATH_INTERVAL:
		_path_timer = 0.0
		nav_agent.target_position = player.global_position

	_check_stuck(delta)
	_move_toward_target(chase_speed, delta)

# ════════════════════════════════════════════════════════════════════════════
# Stuck detection
# ════════════════════════════════════════════════════════════════════════════

func _check_stuck(delta: float) -> void:
	_stuck_timer += delta
	if _stuck_timer < _STUCK_INTERVAL:
		return
	_stuck_timer = 0.0

	var moved := global_position.distance_to(_last_pos_check)
	_last_pos_check = global_position

	if moved < _STUCK_MIN_MOVE:
		_get_unstuck()


func _get_unstuck() -> void:
	# Random sideways nudge breaks vii free from corner collisions
	var nudge := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
	velocity  += nudge * chase_speed
	# Force a new navigation path so vii doesn't walk straight back into the same corner
	_pick_roam_target()
	if state == State.CHASING and player:
		nav_agent.target_position = player.global_position

# ════════════════════════════════════════════════════════════════════════════
# Shared movement
# ════════════════════════════════════════════════════════════════════════════

func _move_toward_target(speed: float, delta: float) -> void:
	if nav_agent.is_navigation_finished():
		_play("Idle")
		_apply_gravity(delta)
		move_and_slide()
		return

	var next_pos := nav_agent.get_next_path_position()
	var h_dir    := Vector3(next_pos.x - global_position.x, 0.0,
	                        next_pos.z - global_position.z)

	# When the waypoint is almost directly below (vii is standing at the top of
	# a descending stair), h_dir collapses to near-zero and vii freezes.
	# Widen the threshold and use the current facing direction to keep moving.
	if h_dir.length() < 0.6 and next_pos.y < global_position.y - 0.2:
		var forward := -global_transform.basis.z
		h_dir = Vector3(forward.x, 0.0, forward.z)

	h_dir = h_dir.normalized()
	if h_dir.length() < 0.01:
		_play("Idle")
		_apply_gravity(delta)
		move_and_slide()
		return

	velocity.x = h_dir.x * speed
	velocity.z = h_dir.z * speed
	_apply_gravity(delta)
	move_and_slide()

	# Post-slide: if the path leads downward and a near-vertical surface was hit
	# (the step riser is blocking vii's capsule), push velocity.y down hard so
	# the floor_snap can grab the lower step on the next frame.
	if next_pos.y < global_position.y - 0.15:
		for i in get_slide_collision_count():
			if abs(get_slide_collision(i).get_normal().y) < 0.35:
				velocity.y = minf(velocity.y, -gravity * 0.4)
				break

	# Smooth Y-axis rotation — avoids instant snap and jitter against walls
	var target_y := atan2(-h_dir.x, -h_dir.z)
	rotation.y   = lerp_angle(rotation.y, target_y, delta * turn_speed)
	_play("Walk")


func _apply_gravity(delta: float) -> void:
	if is_on_floor():
		# Keep a small downward value so floor_snap_length stays active.
		# velocity.y = 0 would disengage snapping and cause vii to float off stair edges.
		velocity.y = -3.0
	else:
		velocity.y -= gravity * delta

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
	if global_position.distance_to(player.global_position) <= attack_range:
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
