extends CanvasLayer

@onready var start_button:  Button              = $ButtonCenter/ButtonBox/StartButton
@onready var quit_button:   Button              = $ButtonCenter/ButtonBox/QuitButton
@onready var title_label:   Label               = $TitleArea/Title
@onready var cycling_quote: Label               = $CyclingQuote
@onready var fade_overlay:  ColorRect           = $FadeOverlay
@onready var music_player:  AudioStreamPlayer   = $MusicPlayer

const MUSIC_PATH := "res://Audio/Music/Pikmin 2 OST - Submerged Castle [Complete].mp3"

# Creepy phrases that cycle on the mid-screen label
const QUOTES := [
	"Twelve children.  No suspects.",
	"Something followed him inside.",
	"He should have stayed in the car.",
	"It was never just a case.",
	"The carnival left town.  The demon didn't.",
	"What wears a human face and never smiles?",
	"Case No. 0.  Officially: unsolved.",
	"They were never missing.  They were taken.",
]

var _quote_index:   int   = 0
var _quote_timer:   float = 0.0
var _transitioning: bool  = false

const FADE_IN_DURATION  := 1.8
const FADE_OUT_DURATION := 0.9
const QUOTE_INTERVAL    := 5.5

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	start_button.pressed.connect(_on_start_pressed)
	quit_button.pressed.connect(_on_quit_pressed)

	# Load and loop the title music
	var stream := load(MUSIC_PATH) as AudioStreamMP3
	if stream:
		stream.loop = true
		music_player.stream = stream
		music_player.play()

	# Start with no quote visible; first one fades in after the scene fades in
	cycling_quote.modulate.a = 0.0

	# Fade the scene in from black
	var tween := create_tween()
	tween.tween_property(fade_overlay, "color:a", 0.0, FADE_IN_DURATION)
	tween.tween_callback(_show_next_quote)

	# Begin the irregular title flicker loop
	_schedule_flicker()


func _process(delta: float) -> void:
	if _transitioning:
		return
	_quote_timer += delta
	if _quote_timer >= QUOTE_INTERVAL:
		_quote_timer = 0.0
		_cycle_quote()

# ─── Title flicker ────────────────────────────────────────────────────────────

func _schedule_flicker() -> void:
	var wait := randf_range(3.5, 8.0)
	var tween := create_tween()
	tween.tween_interval(wait)
	tween.tween_callback(_do_flicker)


func _do_flicker() -> void:
	var tween := create_tween()
	tween.tween_property(title_label, "modulate:a", randf_range(0.2, 0.5), 0.04)
	tween.tween_property(title_label, "modulate:a", 1.0,                    0.07)
	if randf() > 0.4:
		tween.tween_property(title_label, "modulate:a", randf_range(0.3, 0.6), 0.03)
		tween.tween_property(title_label, "modulate:a", 1.0,                    0.09)
	tween.tween_callback(_schedule_flicker)

# ─── Cycling quotes ───────────────────────────────────────────────────────────

func _show_next_quote() -> void:
	cycling_quote.text = QUOTES[_quote_index]
	var tween := create_tween()
	tween.tween_property(cycling_quote, "modulate:a", 1.0, 1.0)


func _cycle_quote() -> void:
	_quote_index = (_quote_index + 1) % QUOTES.size()
	var tween := create_tween()
	tween.tween_property(cycling_quote, "modulate:a", 0.0, 0.7)
	tween.tween_callback(_show_next_quote)

# ─── Scene transitions ────────────────────────────────────────────────────────

func _on_start_pressed() -> void:
	if _transitioning:
		return
	_transitioning = true
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(fade_overlay,  "color:a",   1.0,  FADE_OUT_DURATION)
	tween.tween_property(music_player,  "volume_db", -80.0, FADE_OUT_DURATION)
	tween.set_parallel(false)
	tween.tween_callback(func(): get_tree().change_scene_to_file("res://Scenes/IntroScene.tscn"))


func _on_quit_pressed() -> void:
	if _transitioning:
		return
	_transitioning = true
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(fade_overlay, "color:a",   1.0,  FADE_OUT_DURATION)
	tween.tween_property(music_player, "volume_db", -80.0, FADE_OUT_DURATION)
	tween.set_parallel(false)
	tween.tween_callback(func(): get_tree().quit())
