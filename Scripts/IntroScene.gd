extends Node

# ════════════════════════════════════════════════════════════════════════════
# IntroScene.gd — Pre-game narrative cutscene for Case No. 0
# Plays before the player enters the mansion.
# ════════════════════════════════════════════════════════════════════════════

# ─── Adjustable settings ────────────────────────────────────────────────────
## Characters revealed per second during the typewriter effect
@export var chars_per_second: float = 40.0
## Duration (seconds) of each fade-in / fade-out transition
@export var fade_duration: float = 1.2

## Audio streams — override these in the Inspector if file paths change
@export var audio_narration: AudioStream
@export var audio_adrian:    AudioStream
@export var audio_victor:    AudioStream

# ─── Node references (matched to IntroScene.tscn tree) ──────────────────────
@onready var audio_player:  AudioStreamPlayer = $AudioPlayer
@onready var dialogue_text: RichTextLabel     = $CanvasLayer/DialogueText
@onready var skip_hint:     Label             = $CanvasLayer/SkipHint
@onready var fade_overlay:  ColorRect         = $CanvasLayer/FadeOverlay

# ─── Speaker BBCode colors ───────────────────────────────────────────────────
const SPEAKER_COLOR := {
	"NARRATION": "#909090",
	"ADRIAN":    "#87CEEB",
	"VICTOR":    "#FFFF88",
}

# ─── All 23 intro dialogue lines ─────────────────────────────────────────────
const DIALOGUE := [
	{ "speaker": "NARRATION", "text": "The police station is quiet. Rain taps softly against the windows. 11:47 PM." },
	{ "speaker": "NARRATION", "text": "Detective Adrian Holt stares at a thick folder labeled: CASE NO. 0 — The Case of 12 Missing Children." },
	{ "speaker": "ADRIAN",    "text": "Twelve children… gone without a trace." },
	{ "speaker": "NARRATION", "text": "Each disappearance happened near a traveling carnival. One child per month. For twelve months." },
	{ "speaker": "VICTOR",    "text": "Still chasing kids, detective?" },
	{ "speaker": "VICTOR",    "text": "You've been working on this case for what… a year now?" },
	{ "speaker": "ADRIAN",    "text": "Someone has to." },
	{ "speaker": "VICTOR",    "text": "Maybe it's time to let it go." },
	{ "speaker": "ADRIAN",    "text": "Kids don't just vanish. Something is definitely off here." },
	{ "speaker": "VICTOR",    "text": "You're obsessed with this case, Adrian." },
	{ "speaker": "ADRIAN",    "text": "Every case points to the same pattern." },
	{ "speaker": "VICTOR",    "text": "You're chasing coincidences." },
	{ "speaker": "ADRIAN",    "text": "Then explain this." },
	{ "speaker": "NARRATION", "text": "He pins a new photo on the board. An abandoned car. Deep in the forest." },
	{ "speaker": "VICTOR",    "text": "That place huh… Heard it's been abandoned for a couple of years now." },
	{ "speaker": "ADRIAN",    "text": "If someone were hiding kidnapped kids… that would be the perfect place." },
	{ "speaker": "VICTOR",    "text": "Should I come with you?" },
	{ "speaker": "ADRIAN",    "text": "No. This is my case. I can handle it." },
	{ "speaker": "VICTOR",    "text": "Suit yourself. Good luck man. Beers on me tomorrow." },
	{ "speaker": "NARRATION", "text": "Adrian grabs his coat and walks out into the rain." },
	{ "speaker": "NARRATION", "text": "He drives along a lonely road deep in the forest. The old mansion stands silently. Windows dark and broken." },
	{ "speaker": "ADRIAN",    "text": "If the kids are here… I'm getting them out." },
	{ "speaker": "NARRATION", "text": "He pushes open the creaking front door and steps inside." },
]

# ─── State machine ───────────────────────────────────────────────────────────
enum State { FADING_IN, TYPING, WAITING, DONE }
var _state:      State = State.FADING_IN
var _line_index: int   = 0
var _skip_held:  float = 0.0

var _typewriter_timer: Timer  # created in _ready to avoid a scene node dependency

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
	if not audio_victor:
		audio_victor = load("res://Audio/Narration/Victor.mp3")

	# Start fully black; no text yet
	fade_overlay.color = Color(0, 0, 0, 1)
	dialogue_text.text = ""

	# Build the typewriter timer at runtime
	_typewriter_timer = Timer.new()
	_typewriter_timer.one_shot = false
	_typewriter_timer.timeout.connect(_on_typewriter_tick)
	add_child(_typewriter_timer)

	# Wire the audio-loop handler
	audio_player.finished.connect(_on_audio_finished)

	_fade_in()


func _process(delta: float) -> void:
	if _state == State.DONE:
		return
	# Track how long ESC has been held — 1 second triggers a full skip
	if Input.is_action_pressed("ui_cancel"):
		_skip_held += delta
		if _skip_held >= 1.0:
			_skip_all()
	else:
		_skip_held = 0.0


func _input(event: InputEvent) -> void:
	if _state == State.DONE:
		return
	# SPACE / ENTER: complete the current line or advance to the next one
	if event.is_action_pressed("ui_accept"):
		match _state:
			State.TYPING:
				# Instantly reveal the rest of the line
				_typewriter_timer.stop()
				dialogue_text.visible_characters = -1  # -1 = show everything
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


func _fade_out_and_exit() -> void:
	_state = State.DONE
	_typewriter_timer.stop()
	audio_player.stop()
	var tween := create_tween()
	tween.tween_property(fade_overlay, "color:a", 1.0, fade_duration)
	await tween.finished
	# ← Change this path if the main game scene moves
	get_tree().change_scene_to_file("res://Scenes/Test Platform.tscn")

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
		_fade_out_and_exit()
	else:
		_show_line(_line_index)


func _skip_all() -> void:
	_fade_out_and_exit()

# ════════════════════════════════════════════════════════════════════════════
# Typewriter
# ════════════════════════════════════════════════════════════════════════════

func _on_typewriter_tick() -> void:
	dialogue_text.visible_characters += 1
	# visible_characters only counts printable chars, so BBCode tags don't add extra ticks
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
		"VICTOR":    stream = audio_victor
	if stream:
		audio_player.stream = stream
		audio_player.play()


func _on_audio_finished() -> void:
	# Loop the clip while the typewriter is still running; stop naturally otherwise
	if _state == State.TYPING:
		audio_player.play()

# ════════════════════════════════════════════════════════════════════════════
# BBCode builder
# ════════════════════════════════════════════════════════════════════════════

func _build_bbcode(entry: Dictionary) -> String:
	if entry["speaker"] == "NARRATION":
		# Narration: italic, dim gray, no speaker label
		return "[i][color=%s]%s[/color][/i]" % [SPEAKER_COLOR["NARRATION"], entry["text"]]
	# Named speaker: colored bold label + white dialogue text
	return "[color=%s][b]%s:[/b][/color]  [color=white]%s[/color]" \
		% [SPEAKER_COLOR[entry["speaker"]], entry["speaker"], entry["text"]]
