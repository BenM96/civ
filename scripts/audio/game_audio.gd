class_name GameAudio
extends Node
## The game's sound: background music and sound effects. Runs all the time
## as the autoload "Sound" (project settings), so the music carries on from
## the menu into the game.
##
## Effects are played by name - GameAudio.play("warning") plays
## res://audio/sfx/warning.wav. The static functions pass on to the running
## autoload, and do nothing without one (e.g. a test script run with -s,
## which is compiled before autoloads exist - so call these, not "Sound."). Every button clicks by itself (see
## _on_node_added()). The music plays the tracks in MUSIC one after another,
## for ever, and goes quieter while a battle replays (duck()).
##
## The sounds are made by tools/make_sounds.gd; any of them can be swapped for
## a real recording by saving it over the file with the same name.
##
## Only for the player's ears: nothing here touches the game, so it's the
## same on every computer of a network game.

const SFX_DIR := "res://audio/sfx/"
const MUSIC := ["res://audio/music/red_dust.wav", "res://audio/music/long_night.wav"]
const SETTINGS_FILE := "user://settings.cfg"
## How many effects can play at once (a battle fires quickly).
const VOICES := 8
## How much quieter the music goes under a battle, in dB.
const DUCK_DB := -9.0
const MUSIC_FADE_IN := 4.0

## The autoload, once it's running.
static var _instance: GameAudio = null

## 0..1, saved between games (see set_music_volume(), set_sfx_volume()).
var music_volume := 0.6
var sfx_volume := 0.8

var _sounds := {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _music: AudioStreamPlayer
var _track := 0
var _duck_tween: Tween
## Its own dice, so sounds never touch the global ones (a network game seeds
## those to build the same world everywhere).
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_instance = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	_add_bus("Music")
	_add_bus("SFX")
	_load_settings()
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		voice.bus = "SFX"
		add_child(voice)
		_voices.append(voice)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	_music.finished.connect(_next_track)
	add_child(_music)
	get_tree().node_added.connect(_on_node_added)
	_start_track(_rng.randi() % MUSIC.size())
	_music.volume_db = -40.0
	_duck_tween = create_tween()  # duck() takes over from the fade-in.
	_duck_tween.tween_property(_music, "volume_db", 0.0, MUSIC_FADE_IN)


## Quitting: stop and let go of every sound, or they're still in use at exit.
func _exit_tree() -> void:
	_instance = null
	_music.stop()
	_music.stream = null
	for voice in _voices:
		voice.stop()
		voice.stream = null
	_sounds.clear()


## Plays the effect `sound_name` (a file in SFX_DIR). `volume_db` and `pitch`
## change it a little - e.g. so the same gunshot over and over doesn't
## sound mechanical.
static func play(sound_name: String, volume_db := 0.0, pitch := 1.0) -> void:
	if _instance:
		_instance._play(sound_name, volume_db, pitch)


func _play(sound_name: String, volume_db: float, pitch: float) -> void:
	var stream := _get_sound(sound_name)
	if stream == null:
		return
	# The voice that started longest ago, if none is free.
	var voice := _voices[_next_voice]
	for v in _voices:
		if not v.playing:
			voice = v
			break
	_next_voice = (_voices.find(voice) + 1) % _voices.size()
	voice.stream = stream
	voice.volume_db = volume_db
	voice.pitch_scale = pitch
	voice.play()


## Like play(), slightly off in pitch and loudness each time.
static func play_varied(sound_name: String, volume_db := 0.0) -> void:
	if _instance:
		var rng := _instance._rng
		play(sound_name, volume_db + rng.randf_range(-1.5, 1.0), rng.randf_range(0.92, 1.08))


## Turns the music down (e.g. under a battle) or back up.
static func duck(on: bool) -> void:
	if _instance:
		_instance._duck(on)


func _duck(on: bool) -> void:
	if _duck_tween:
		_duck_tween.kill()
	_duck_tween = create_tween()
	_duck_tween.tween_property(_music, "volume_db", DUCK_DB if on else 0.0, 0.6)


static func get_music_volume() -> float:
	return _instance.music_volume if _instance else 0.0


static func get_sfx_volume() -> float:
	return _instance.sfx_volume if _instance else 0.0


static func set_music_volume(value: float) -> void:
	if _instance:
		_instance.music_volume = clampf(value, 0.0, 1.0)
		_instance._apply_volume("Music", _instance.music_volume)
		_instance._save_settings()


static func set_sfx_volume(value: float) -> void:
	if _instance:
		_instance.sfx_volume = clampf(value, 0.0, 1.0)
		_instance._apply_volume("SFX", _instance.sfx_volume)
		_instance._save_settings()


## A slider (0..1) for a volume, for the menus: `setter` is set_music_volume
## or set_sfx_volume. Plays a click as it's let go, to hear the new level.
static func make_slider(value: float, setter: Callable) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = value
	slider.focus_mode = Control.FOCUS_NONE
	slider.custom_minimum_size.x = 160
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(setter)
	slider.drag_ended.connect(func(_changed: bool) -> void: play("click"))
	return slider


# --- Inner workings --------------------------------------------------------

func _get_sound(sound_name: String) -> AudioStream:
	if not _sounds.has(sound_name):
		var path := SFX_DIR + sound_name + ".wav"
		_sounds[sound_name] = load(path) if ResourceLoader.exists(path) else null
		if _sounds[sound_name] == null:
			push_warning("No sound %s" % path)
	return _sounds[sound_name]


func _start_track(index: int) -> void:
	_track = index
	var stream: AudioStream = load(MUSIC[index]) if ResourceLoader.exists(MUSIC[index]) else null
	if stream == null:
		return
	_music.stream = stream
	_music.play()


func _next_track() -> void:
	_start_track((_track + 1) % MUSIC.size())


## Every button in the game clicks when pressed.
func _on_node_added(node: Node) -> void:
	var button := node as BaseButton
	if button and not button.pressed.is_connected(_on_button_pressed):
		button.pressed.connect(_on_button_pressed)


func _on_button_pressed() -> void:
	play("click")


func _add_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) != -1:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, "Master")


func _apply_volume(bus_name: String, value: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	AudioServer.set_bus_mute(index, value <= 0.0)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(value, 0.0001)))


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_FILE) == OK:
		music_volume = clampf(float(config.get_value("audio", "music", music_volume)), 0.0, 1.0)
		sfx_volume = clampf(float(config.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
	_apply_volume("Music", music_volume)
	_apply_volume("SFX", sfx_volume)


func _save_settings() -> void:
	var config := ConfigFile.new()
	config.load(SETTINGS_FILE)  # Keep anything else in there.
	config.set_value("audio", "music", music_volume)
	config.set_value("audio", "sfx", sfx_volume)
	config.save(SETTINGS_FILE)
