extends Node

# ════════════════════════════════════════════════════════════════════════════
# NormalEndingScene.gd — Post-game narrative cutscene for Case No. 0
# Plays after the player seals the portal and defeats vii.
# ════════════════════════════════════════════════════════════════════════════

# ─── Adjustable settings ────────────────────────────────────────────────────
## Characters revealed per second during the typewriter effect
@export var chars_per_second: float = 40.0
## Duration (seconds) of each fade-in / fade-out transition
@export var fade_duration: float = 1.2
## How long the "CASE NO. 0 — END" title card stays on screen
@export var title_display_duration: float = 3.0

## Audio streams — override these in the Inspector if file paths change
@export var audio_narration: AudioStream
@export var audio_adrian:    AudioStream
@export var audio_sergeant:  AudioStream

# ─── Node references (matched to NormalEndingScene.tscn tree) ───────────────
@onready var audio_player:  AudioStreamPlayer = $AudioPlayer
@onready var dialogue_text: RichTextLabel     = $CanvasLayer/DialogueText
@onready var skip_hint:     Label             = $CanvasLayer/SkipHint
@onready var title_card:    Label             = $CanvasLayer/TitleCard
@onready var fade_overlay:  ColorRect         = $CanvasLayer/FadeOverlay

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
var _state:      State = State.FADING_IN
var _line_index: int   = 0
var _skip_held:  float = 0.0

var _typewriter_timer: Timer

# ════════════════════════════════════════════════════════════════════════════
# Lifecycle
# ════════════════════════════════════════════════════════════════════════════

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)

	# Fall back to default paths if streams were not set in the Inspector
	if not audio_narration:
		audio_narration = load("res://Audio/Narration/Narration.mp3")
	if not audio_adrian:
		audio_adrian = load("res://Audio/Narration/Adrian.mp3")
	if not audio_sergeant:
		audio_sergeant = load("res://Audio/Narration/Sergeant.mp3")

	# Start fully black; no text or title card yet
	fade_overlay.color = Color(0, 0, 0, 1)
	dialogue_text.text = ""
	title_card.hide()

	_typewriter_timer = Timer.new()
	_typewriter_timer.one_shot = false
	_typewriter_timer.timeout.connect(_on_typewriter_tick)
	add_child(_typewriter_timer)

	audio_player.finished.connect(_on_audio_finished)

	_fade_in()


func _process(delta: float) -> void:
	# Disable ESC skip during the title card and after everything is done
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

	# Fade to black over the dialogue
	var tween := create_tween()
	tween.tween_property(fade_overlay, "color:a", 1.0, fade_duration)
	await tween.finished

	# Screen is now fully black — hide the overlay so the background shows through,
	# then reveal the title card on top of the plain black background
	dialogue_text.hide()
	skip_hint.hide()
	fade_overlay.hide()
	title_card.show()

	await get_tree().create_timer(title_display_duration).timeout

	# Done — transition straight to the main menu (screen is already black)
	_state = State.DONE
	# ← Change this path if the main menu scene moves
	get_tree().change_scene_to_file("res://Scenes/TitleScreen.tscn")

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
