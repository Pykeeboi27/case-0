extends Node3D

# ── Adjustable in the Inspector ──────────────────────────────────────────────
@export var fade_duration: float = 1.0         # seconds to fade to black
@export var delay_before_fade: float = 1.5      # seconds the glow plays before fade
@export var glow_intensity: float = 8.0         # OmniLight3D energy when active
@export var interaction_radius: float = 4.0     # Area3D sphere radius

# ── Node references ───────────────────────────────────────────────────────────
@onready var glow_light   : OmniLight3D = $GlowLight
@onready var prompt_label : Label       = $PortalCanvas/PromptLabel
@onready var fade_rect    : ColorRect   = $PortalCanvas/FadeRect

# ── State ─────────────────────────────────────────────────────────────────────
var _player_in_range : bool = false
var _interacted      : bool = false

func _ready() -> void:
	glow_light.light_energy = 0.0
	prompt_label.visible    = false
	fade_rect.color         = Color(0.0, 0.0, 0.0, 0.0)

	$InteractionArea.body_entered.connect(_on_body_entered)
	$InteractionArea.body_exited.connect(_on_body_exited)


func _process(_delta: float) -> void:
	if _player_in_range and not _interacted:
		if Input.is_action_just_pressed("interact"):
			_begin_sequence()


# ── Area3D callbacks ──────────────────────────────────────────────────────────

func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		_player_in_range = true
		prompt_label.visible = true


func _on_body_exited(body: Node3D) -> void:
	if body.is_in_group("player"):
		_player_in_range = false
		if not _interacted:
			prompt_label.visible = false


# ── Interaction sequence ──────────────────────────────────────────────────────

func _begin_sequence() -> void:
	_interacted = true
	prompt_label.visible = false

	# Step 1 — Glow up
	var glow_tween := create_tween()
	glow_tween.tween_property(glow_light, "light_energy", glow_intensity, 0.3)

	# Step 2 — Hold before fade
	await get_tree().create_timer(delay_before_fade).timeout

	# Step 3 — Fade screen to black
	var fade_tween := create_tween()
	fade_tween.tween_property(fade_rect, "color", Color(0.0, 0.0, 0.0, 1.0), fade_duration)
	await fade_tween.finished

	# Step 4 — Switch to ending scene
	get_tree().change_scene_to_file("res://Scenes/NormalEndingScene.tscn")
