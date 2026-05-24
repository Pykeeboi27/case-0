extends Node

# ════════════════════════════════════════════════════════════════════════════
# NormalEndingScene.gd — Post-game narrative cutscene for Case No. 0
# Plays after the player seals the portal and encounters vii.
# ════════════════════════════════════════════════════════════════════════════

# ─── Dialogue settings ───────────────────────────────────────────────────────
## Characters revealed per second during the typewriter effect
@export var chars_per_second: float = 40.0
## Duration (seconds) of each fade-in / fade-out transition
@export var fade_duration: float = 1.2

# ─── End-screen settings (new) ───────────────────────────────────────────────
## How long the intro music takes to fade in from silence
@export var music_fade_duration: float = 2.0
## Seconds to wait after the title card appears before the buttons fade in
@export var button_fade_delay: float = 1.0
## How long the buttons take to fade from invisible to fully visible
@export var button_fade_duration: float = 1.0
## Path to the intro music file — change in Inspector if it moves
@export var intro_music_path: String = "res://Audio/Music/Pikmin 2 OST - Submerged Castle [Complete].mp3"

# ─── Narration audio streams ─────────────────────────────────────────────────
@export var audio_narration: AudioStream
@export var audio_adrian:    AudioStream
@export var audio_sergeant:  AudioStream

# ─── Node references (matched to NormalEndingScene.tscn) ─────────────────────
@onready var audio_player    : AudioStreamPlayer = $AudioPlayer
@onready var music_player    : AudioStreamPlayer = $MusicPlayer
@onready var dialogue_text   : RichTextLabel     = $CanvasLayer/DialogueText
@onready var skip_hint       : Label             = $CanvasLayer/SkipHint
@onready var title_card      : Label             = $CanvasLayer/TitleCard
@onready var fade_overlay    : ColorRect         = $CanvasLayer/FadeOverlay
@onready var subtitle_card   : Label             = $CanvasLayer/SubtitleCard
@onready var button_container: VBoxContainer     = $CanvasLayer/ButtonContainer
@onready var main_menu_btn   : Button            = $CanvasLayer/ButtonContainer/MainMenuButton
@onready var quit_btn        : Button            = $CanvasLayer/ButtonContainer/QuitButton

# ─── Speaker BBCode colors ───────────────────────────────────────────────────
const SPEAKER_COLOR := {
	"NARRATION": "#909090",
	"ADRIAN":    "#87CEEB",
	"SERGEANT":  "#FFA500",
}

# ─── All 15 ending dialogue lines ────────────────────────────────────────────
const DIALOGUE := [
	{ "speaker": "NARRATION", "text": "The portal collapses. The demon vii is dragged into darkness. Silence fills the mansion." },
	{ "speaker": "ADRIAN",    "text": "It's over." },
	{ "speaker": "NARRATION", "text": "Adrian exits the mansion and returns to HQ." },
	{ "speaker": "SERGEANT",  "text": "Holt." },
	{ "speaker": "ADRIAN",    "text": "I have terrible news, Sarge." },
	{ "speaker": "SERGEANT",  "text": "What is it?" },
	{ "speaker": "NARRATION", "text": "Adrian pauses. He thinks of Victor — the demon, the manipulator, the thing that wore a human face for a year." },
	{ "speaker": "NARRATION", "text": "No one would believe him. A demon posing as a rookie cop? Responsible for twelve murders?" },
	{ "speaker": "ADRIAN",    "text": "Victor… went AWOL, sir." },
	{ "speaker": "SERGEANT",  "text": "I knew that rookie was up to something! For an entire year he did nothing significant and now he LEFT?! Drop him from the rolls. NOW!" },
	{ "speaker": "NARRATION", "text": "The sergeant's voice fades into the background as Adrian stares at the floor." },
	{ "speaker": "NARRATION", "text": "Twelve children. One demon. One case that would never be fully told." },
	{ "speaker": "ADRIAN",    "text": "…Yeah. AWOL." },
	{ "speaker": "NARRATION", "text": "Some truths are too heavy for the world to carry." },
	{ "speaker": "NARRATION", "text": "But they should never be forgotten." },
]

# ─── State machine ───────────────────────────────────────────────────────────
enum State { FADING_IN, TYPING, WAITING, TITLE_CARD, DONE }
var _state           : State = State.FADING_IN
var _line_index      : int   = 0
var _skip_held       : float = 0.0
var _title_flickering: bool  = false

var _typewriter_timer: Timer

# ════════════════════════════════════════════════════════════════════════════
# Lifecycle
# ════════════════════════════════════════════════════════════════════════════

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)

	# Fall back to default paths if streams were not assigned in the Inspector
	if not audio_narration:
		audio_narration = load("res://Audio/Narration/Narration.mp3")
	if not audio_adrian:
		audio_adrian = load("res://Audio/Narration/Adrian.mp3")
	if not audio_sergeant:
		audio_sergeant = load("res://Audio/Narration/Sergeant.mp3")

	# Start fully black; no text, title, subtitle, or buttons visible yet
	fade_overlay.color        = Color(0, 0, 0, 1)
	dialogue_text.text        = ""
	title_card.hide()
	subtitle_card.modulate.a  = 0.0

	# Apply horror-style visuals to both buttons
	_style_button(main_menu_btn)
	_style_button(quit_btn)

	# Buttons start invisible — they'll fade in after the title card appears
	button_container.modulate = Color(1.0, 1.0, 1.0, 0.0)

	# Connect button presses
	main_menu_btn.pressed.connect(_on_main_menu_pressed)
	quit_btn.pressed.connect(_on_quit_pressed)

	_typewriter_timer = Timer.new()
	_typewriter_timer.one_shot = false
	_typewriter_timer.timeout.connect(_on_typewriter_tick)
	add_child(_typewriter_timer)

	audio_player.finished.connect(_on_audio_finished)

	_fade_in()


func _process(delta: float) -> void:
	# Disable ESC skipping once we're at the title card or later
	if _state == State.DONE or _state == State.TITLE_CARD:
		return
	if Input.is_action_pressed("ui_cancel"):
		_skip_held += delta
		if _skip_held >= 1.0:
			_skip_all()
	else:
		_skip_held = 0.0


func _input(event: InputEvent) -> void:
	if _state == State.DONE or _state == State.TITLE_CARD:
		return
	if event.is_action_pressed("ui_accept"):
		match _state:
			State.TYPING:
				_typewriter_timer.stop()
				dialogue_text.visible_characters = -1
				audio_player.stop()
				_state = State.WAITING
			State.WAITING:
				_advance()

# ════════════════════════════════════════════════════════════════════════════
# Fading
# ════════════════════════════════════════════════════════════════════════════

func _fade_in() -> void:
	var tween := create_tween()
	tween.tween_property(fade_overlay, "color:a", 0.0, fade_duration)
	await tween.finished
	_show_line(0)

# ════════════════════════════════════════════════════════════════════════════
# Dialogue flow
# ════════════════════════════════════════════════════════════════════════════

func _show_line(index: int) -> void:
	var entry: Dictionary = DIALOGUE[index]
	dialogue_text.text = _build_bbcode(entry)
	dialogue_text.visible_characters = 0
	_play_audio_for(entry["speaker"])
	_typewriter_timer.wait_time = 1.0 / chars_per_second
	_typewriter_timer.start()
	_state = State.TYPING


func _advance() -> void:
	_line_index += 1
	if _line_index >= DIALOGUE.size():
		_begin_end_sequence()
	else:
		_show_line(_line_index)


func _skip_all() -> void:
	_begin_end_sequence()


func _begin_end_sequence() -> void:
	_state = State.TITLE_CARD
	_typewriter_timer.stop()
	audio_player.stop()

	# Fade the dialogue area to black
	var tween := create_tween()
	tween.tween_property(fade_overlay, "color:a", 1.0, fade_duration)
	await tween.finished

	# Screen is fully black — swap dialogue for the title card on the plain background
	dialogue_text.hide()
	skip_hint.hide()
	fade_overlay.hide()
	title_card.show()

	# Show mouse so player can interact with the buttons
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	# Creepy title reveal — wait for it to finish before showing buttons
	await _reveal_title()

	# Music fade-in and button appearance
	_show_end_buttons()


# ─── Creepy title reveal ─────────────────────────────────────────────────────

func _reveal_title() -> void:
	# Begin with no characters visible so the typewriter can take over
	title_card.visible_characters = 0

	var total := title_card.get_total_character_count()

	# Reveal each character with irregular, unpredictable timing
	for i in total:
		await get_tree().create_timer(randf_range(0.04, 0.22)).timeout
		title_card.visible_characters = i + 1

		# Occasionally flicker as a new letter appears — like a broken signal
		if randf() < 0.28:
			title_card.modulate.a = randf_range(0.15, 0.6)
			await get_tree().create_timer(randf_range(0.03, 0.09)).timeout
			title_card.modulate.a = 1.0

	# Short pause after the full title settles
	await get_tree().create_timer(0.7).timeout

	# Subtitle fades in slowly beneath the title
	var sub_tween := create_tween()
	sub_tween.tween_property(subtitle_card, "modulate:a", 1.0, 2.2)
	await sub_tween.finished

	# Start the ambient flicker loop in the background (runs until buttons are clicked)
	_title_flickering = true
	_title_flicker_loop()


func _title_flicker_loop() -> void:
	# Randomly dims the title card to simulate a damaged, decaying signal
	while _title_flickering:
		# Long calm interval between flicker events
		await get_tree().create_timer(randf_range(2.5, 8.0)).timeout
		if not _title_flickering:
			break
		# Burst of 1–3 rapid dips
		for _i in randi_range(1, 3):
			title_card.modulate.a = randf_range(0.1, 0.5)
			await get_tree().create_timer(randf_range(0.03, 0.1)).timeout
			if not _title_flickering:
				title_card.modulate.a = 1.0
				return
			title_card.modulate.a = 1.0
			# Occasional double-flash gap between bursts
			if randi_range(0, 1) == 0:
				await get_tree().create_timer(randf_range(0.04, 0.12)).timeout

# ─── End-screen: music + button fade-in ──────────────────────────────────────

func _show_end_buttons() -> void:
	# Load and begin playing the intro music, fading from silence
	var intro_stream := load(intro_music_path) as AudioStream
	if not intro_stream:
		push_warning("NormalEndingScene: intro music not found at '%s'" % intro_music_path)
	if intro_stream:
		music_player.stream    = intro_stream
		music_player.volume_db = -60.0
		music_player.play()
		var music_tween := create_tween()
		music_tween.tween_property(music_player, "volume_db", 0.0, music_fade_duration)

	# Wait a moment so the title card reads alone before buttons appear
	await get_tree().create_timer(button_fade_delay).timeout

	# Fade both buttons in together by tweening the container's alpha
	var btn_tween := create_tween()
	btn_tween.tween_property(button_container, "modulate:a", 1.0, button_fade_duration)

	_state = State.DONE

# ─── Button press handlers ────────────────────────────────────────────────────

func _on_main_menu_pressed() -> void:
	_fade_then(func(): get_tree().change_scene_to_file("res://Scenes/Main.tscn"))


func _on_quit_pressed() -> void:
	_fade_then(func(): get_tree().quit())


# Disables buttons, fades screen to black, then calls the given callback.
func _fade_then(callback: Callable) -> void:
	_title_flickering      = false   # stop the ambient flicker loop
	main_menu_btn.disabled = true
	quit_btn.disabled      = true

	# Bring the overlay back at full transparency, then tween it to black
	fade_overlay.color = Color(0.0, 0.0, 0.0, 0.0)
	fade_overlay.show()
	var tween := create_tween()
	tween.tween_property(fade_overlay, "color:a", 1.0, fade_duration)
	await tween.finished

	callback.call()

# ════════════════════════════════════════════════════════════════════════════
# Typewriter
# ════════════════════════════════════════════════════════════════════════════

func _on_typewriter_tick() -> void:
	dialogue_text.visible_characters += 1
	if dialogue_text.visible_characters >= dialogue_text.get_total_character_count():
		_typewriter_timer.stop()
		audio_player.stop()
		_state = State.WAITING

# ════════════════════════════════════════════════════════════════════════════
# Audio
# ════════════════════════════════════════════════════════════════════════════

func _play_audio_for(speaker: String) -> void:
	var stream: AudioStream
	match speaker:
		"NARRATION": stream = audio_narration
		"ADRIAN":    stream = audio_adrian
		"SERGEANT":  stream = audio_sergeant
	if stream:
		audio_player.stream = stream
		audio_player.play()


func _on_audio_finished() -> void:
	if _state == State.TYPING:
		audio_player.play()

# ════════════════════════════════════════════════════════════════════════════
# BBCode builder
# ════════════════════════════════════════════════════════════════════════════

func _build_bbcode(entry: Dictionary) -> String:
	if entry["speaker"] == "NARRATION":
		return "[i][color=%s]%s[/color][/i]" % [SPEAKER_COLOR["NARRATION"], entry["text"]]
	return "[color=%s][b]%s:[/b][/color]  [color=white]%s[/color]" \
		% [SPEAKER_COLOR[entry["speaker"]], entry["speaker"], entry["text"]]

# ════════════════════════════════════════════════════════════════════════════
# Button styling
# ════════════════════════════════════════════════════════════════════════════

func _style_button(btn: Button) -> void:
	# Normal state — very dark, minimal background
	var normal := StyleBoxFlat.new()
	normal.bg_color                  = Color(0.06, 0.06, 0.06)
	normal.corner_radius_top_left    = 3
	normal.corner_radius_top_right   = 3
	normal.corner_radius_bottom_left = 3
	normal.corner_radius_bottom_right = 3
	normal.content_margin_left  = 24.0
	normal.content_margin_right = 24.0
	normal.content_margin_top    = 10.0
	normal.content_margin_bottom = 10.0

	# Hover state — slightly lighter to show interactivity
	var hover := StyleBoxFlat.new()
	hover.bg_color                  = Color(0.16, 0.12, 0.12)
	hover.corner_radius_top_left    = 3
	hover.corner_radius_top_right   = 3
	hover.corner_radius_bottom_left = 3
	hover.corner_radius_bottom_right = 3
	hover.content_margin_left  = 24.0
	hover.content_margin_right = 24.0
	hover.content_margin_top    = 10.0
	hover.content_margin_bottom = 10.0

	btn.add_theme_stylebox_override("normal",  normal)
	btn.add_theme_stylebox_override("hover",   hover)
	btn.add_theme_stylebox_override("pressed", hover)
	# Remove the default focus outline so it doesn't break the visual style
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	btn.add_theme_color_override("font_color",       Color(0.75, 0.70, 0.70))
	btn.add_theme_color_override("font_hover_color", Color(0.95, 0.90, 0.90))
	btn.add_theme_font_size_override("font_size", 18)
