extends SceneTree
## Makes the game's sounds and music (res://audio/) from scratch: every
## effect and both music tracks are synthesised here, so there are no
## outside recordings. Run it again after changing a sound:
##
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tools/make_sounds.gd
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . --import
##
## (Pass `sfx` or `music` after `--` to make only one kind; the music takes a
## minute or two.) Any of the files can also be swapped for a real recording
## with the same name - see Sound for what plays when.

const SFX_RATE := 44100
const MUSIC_RATE := 22050
const SFX_DIR := "res://audio/sfx/"
const MUSIC_DIR := "res://audio/music/"

var _rng := RandomNumberGenerator.new()


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SFX_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MUSIC_DIR))
	if args.is_empty() or "sfx" in args:
		_make_sfx()
	if args.is_empty() or "music" in args:
		_make_music()
	quit()


# --- Effects ---------------------------------------------------------------

func _make_sfx() -> void:
	_rng.seed = 1977
	_save_mono("click", _click(), 0.35)
	_save_mono("tip", _tip(), 0.5)
	_save_mono("notice_good", _notice_good(), 0.6)
	_save_mono("alert", _alert(), 0.5)
	_save_mono("warning", _warning(), 0.6)
	_save_mono("starvation", _starvation(), 0.6)
	_save_mono("victory", _victory(), 0.7)
	_save_mono("defeat", _defeat(), 0.65)
	_save_mono("order", _order(), 0.45)
	_save_mono("battle_start", _battle_start(), 0.75)
	_save_mono("shot_rifle", _shot_rifle(), 0.55)
	_save_mono("shot_cannon", _shot_cannon(), 0.75)
	_save_mono("shot_air", _shot_air(), 0.55)
	_save_mono("hit", _hit(), 0.6)
	_save_mono("ricochet", _ricochet(), 0.4)
	_save_mono("explosion", _explosion(), 0.8)
	_save_mono("plane_fall", _plane_fall(), 0.85)
	_save_mono("flee", _flee(), 0.4)
	# Structure replays (StrikeView, and assaults in BattleView). Made after
	# the rest, so adding them didn't change the dice for the sounds above.
	_save_mono("plant", _plant(), 0.45)
	_save_mono("fuse", _fuse(), 0.4)
	_save_mono("big_blast", _big_blast(), 0.9)
	_save_mono("bomber_drone", _bomber_drone(), 0.5)
	_save_mono("bomb_whistle", _bomb_whistle(), 0.4)
	_save_mono("breach", _breach(), 0.8)
	_save_mono("captured", _captured(), 0.65)
	_save_mono("held", _held(), 0.6)
	_save_mono("death", _death(), 0.6)
	_save_mono("shot_spray", _shot_spray(), 0.6)
	_save_mono("shot_missile", _shot_missile(), 0.6)
	_save_mono("plane_crash", _plane_crash(), 0.95)
	print("Sound effects written to ", SFX_DIR)


## A soft tick for buttons.
func _click() -> PackedFloat32Array:
	var out := _buffer(0.05)
	for i in out.size():
		var t := float(i) / SFX_RATE
		out[i] = sin(TAU * 1400.0 * t) * exp(-t * 140.0) + _rng.randf_range(-1, 1) * exp(-t * 900.0) * 0.3
	return out


## Two bell notes going up: a tutorial tip.
func _tip() -> PackedFloat32Array:
	var out := _buffer(1.0)
	_bell(out, 0.0, 880.0, 0.7, 1.0)
	_bell(out, 0.12, 1318.5, 0.8, 0.9)
	return out


## A bright rising arpeggio: good news.
func _notice_good() -> PackedFloat32Array:
	var out := _buffer(1.3)
	var notes := [523.25, 659.25, 783.99, 1046.5]
	for n in notes.size():
		_brass(out, n * 0.08, notes[n], 0.9 - n * 0.12 if n < 3 else 0.9, 0.7)
	return out


## A sonar ping with an echo: a heads-up.
func _alert() -> PackedFloat32Array:
	var out := _buffer(1.4)
	for echo in 3:
		var start := echo * 0.32
		var level := pow(0.4, echo)
		for i in out.size():
			var t := float(i) / SFX_RATE - start
			if t < 0.0:
				continue
			var env := minf(t * 300.0, 1.0) * exp(-t * 5.0)
			out[i] += (sin(TAU * 1050.0 * t) + 0.3 * sin(TAU * 2100.0 * t)) * env * level
	return out


## A two-tone klaxon, three times: something bad has happened.
func _warning() -> PackedFloat32Array:
	var out := _buffer(1.5)
	var phase := 0.0
	for i in out.size():
		var t := float(i) / SFX_RATE
		var step := int(t / 0.22)
		var freq := 466.0 if step % 2 == 0 else 349.0
		phase += freq / SFX_RATE
		var saw := 2.0 * fmod(phase, 1.0) - 1.0
		var square := 1.0 if fmod(phase, 1.0) < 0.5 else -1.0
		var env := minf(t * 60.0, 1.0) * clampf((1.32 - t) * 8.0, 0.0, 1.0)
		out[i] = (saw * 0.6 + square * 0.4) * env
	return _lowpass(out, 2400.0)


## Low notes sinking in a minor key: a unit has starved.
func _starvation() -> PackedFloat32Array:
	var out := _buffer(2.2)
	var notes := [293.66, 277.18, 233.08]
	for n in notes.size():
		_pad_note(out, n * 0.45, notes[n], 1.2, 0.8)
		_pad_note(out, n * 0.45, notes[n] / 2.0, 1.2, 0.5)
	return _lowpass(out, 1500.0)


## A fanfare ending on a big major chord: a rival colony destroyed, or the
## game won.
func _victory() -> PackedFloat32Array:
	var out := _buffer(2.8)
	_brass(out, 0.0, 392.0, 0.14, 0.7)
	_brass(out, 0.16, 392.0, 0.14, 0.7)
	_brass(out, 0.32, 523.25, 0.5, 0.8)
	for f in [261.63, 329.63, 392.0, 523.25, 659.25]:
		_brass(out, 0.85, f, 1.6, 0.45)
	_drum(out, 0.85, 70.0, 0.9)
	return out


## A slow fall to a low minor chord: the game is lost.
func _defeat() -> PackedFloat32Array:
	var out := _buffer(3.4)
	var notes := [392.0, 311.13, 261.63]
	for n in notes.size():
		_brass(out, n * 0.5, notes[n], 0.55, 0.55)
	for f in [130.81, 155.56, 196.0]:
		_pad_note(out, 1.5, f, 1.8, 0.6)
	_drum(out, 1.5, 55.0, 0.8)
	return _lowpass(out, 2000.0)


## A radio squelch and two quick beeps: a unit acknowledging its orders.
func _order() -> PackedFloat32Array:
	var out := _buffer(0.42)
	for i in out.size():
		var t := float(i) / SFX_RATE
		var squelch := _rng.randf_range(-1, 1) * (exp(-t * 60.0) * 0.5 if t < 0.06 else 0.0)
		var beep := 0.0
		if t > 0.06 and t < 0.15:
			beep = sin(TAU * 1250.0 * t)
		elif t > 0.19 and t < 0.3:
			beep = sin(TAU * 1650.0 * t)
		out[i] = squelch + beep * 0.6
	out = _bandpass(out, 500.0, 3500.0)
	return _smooth_edges(out, 0.004)


## Three war-drum hits: a battle starts.
func _battle_start() -> PackedFloat32Array:
	var out := _buffer(1.6)
	_drum(out, 0.0, 75.0, 0.8)
	_drum(out, 0.22, 75.0, 0.7)
	_drum(out, 0.5, 58.0, 1.0)
	_brass(out, 0.5, 146.83, 0.9, 0.4)
	_brass(out, 0.5, 220.0, 0.9, 0.3)
	return out


## A rifle shot: a sharp supersonic crack, the muzzle blast's thump and its
## echo off the rocks. Noise only (no tones), driven hard for grit.
func _shot_rifle() -> PackedFloat32Array:
	var out := _buffer(0.6)
	_gunshot(out, 0.0, 1.0, 1.0)
	return _outdoors(out, 0.6)


## A machine-gun burst (Assault Infantry, Anti-Aircraft Guns, Fighters): a
## string of quick, slightly uneven rounds and their echo.
func _shot_spray() -> PackedFloat32Array:
	var out := _buffer(0.95)
	var at := 0.0
	for k in 7:
		_gunshot(out, at, _rng.randf_range(0.75, 1.0), _rng.randf_range(0.85, 1.15))
		at += _rng.randf_range(0.058, 0.072)
	return _outdoors(out, 0.5)


## A tank gun: a huge blast with a deep body, the shock rattling, then a
## long rumble rolling off across the ground.
func _shot_cannon() -> PackedFloat32Array:
	var out := _buffer(1.6)
	var boom := _buffer(1.6)
	_each_sample(boom, 0.0, 1.6, func(i: int, t: float) -> void:
		boom[i] = _rng.randf_range(-1, 1) * (exp(-t * 7.0) + 0.25 * exp(-t * 1.8)))
	boom = _lowpass(_lowpass(boom, 220.0), 300.0)
	var blast := _buffer(1.6)
	_each_sample(blast, 0.0, 0.4, func(i: int, t: float) -> void:
		blast[i] = _rng.randf_range(-1, 1) * exp(-t * 22.0))
	blast = _lowpass(blast, 2500.0)
	_each_sample(out, 0.0, 0.006, func(i: int, t: float) -> void:
		out[i] += _rng.randf_range(-1, 1) * 1.4)  # The crack of the charge.
	for i in out.size():
		out[i] += boom[i] * 9.0 + blast[i] * 1.6
	_saturate(out, 2.5)
	return _outdoors(out, 0.45)


## Aircraft guns (Choppers, Bombers): a fast, heavier rattle of cannon fire.
func _shot_air() -> PackedFloat32Array:
	var out := _buffer(0.8)
	for k in 5:
		_gunshot(out, k * 0.05 + _rng.randf_range(0.0, 0.006), _rng.randf_range(0.8, 1.0), 0.7)
	return _outdoors(out, 0.35)


## A missile launch (Fighter Bombers, Stinger Infantry): the pop of the
## ejection charge, then the motor's ragged roar tearing away.
func _shot_missile() -> PackedFloat32Array:
	var out := _buffer(1.1)
	_gunshot(out, 0.0, 0.6, 0.8)
	var roar := _buffer(1.1)
	_each_sample(roar, 0.07, 1.0, func(i: int, t: float) -> void:
		var env := minf(t * 30.0, 1.0) * exp(-t * 3.2)
		var sputter := 0.6 + 0.4 * _rng.randf()  # The motor's rough burn.
		roar[i] = _rng.randf_range(-1, 1) * env * sputter)
	roar = _bandpass(roar, 400.0, 3500.0)
	var rumble := _buffer(1.1)
	_each_sample(rumble, 0.07, 1.0, func(i: int, t: float) -> void:
		rumble[i] = _rng.randf_range(-1, 1) * minf(t * 20.0, 1.0) * exp(-t * 4.0))
	rumble = _lowpass(rumble, 250.0)
	for i in out.size():
		out[i] += roar[i] * 1.6 + rumble[i] * 3.0
	_saturate(out, 1.8)
	return _outdoors(out, 0.3)


## A round striking home: a dull thud with a short metallic bite (no
## ringing tone).
func _hit() -> PackedFloat32Array:
	var out := _buffer(0.4)
	var thud := _buffer(0.4)
	_each_sample(thud, 0.0, 0.4, func(i: int, t: float) -> void:
		thud[i] = _rng.randf_range(-1, 1) * exp(-t * 22.0))
	thud = _lowpass(_lowpass(thud, 400.0), 500.0)
	var bite := _buffer(0.4)
	_each_sample(bite, 0.0, 0.1, func(i: int, t: float) -> void:
		bite[i] = _rng.randf_range(-1, 1) * exp(-t * 70.0))
	bite = _bandpass(bite, 1800.0, 4500.0)
	for i in out.size():
		out[i] = thud[i] * 6.0 + bite[i] * 1.5
	_saturate(out, 2.0)
	return _smooth_edges(out, 0.003)


## A round glancing off: a sharp tick and a short, rough whizz away.
func _ricochet() -> PackedFloat32Array:
	var out := _buffer(0.4)
	_each_sample(out, 0.0, 0.01, func(i: int, t: float) -> void:
		out[i] += _rng.randf_range(-1, 1) * exp(-t * 400.0))
	var whizz := _buffer(0.4)
	var phase := [0.0]
	_each_sample(whizz, 0.01, 0.35, func(i: int, t: float) -> void:
		phase[0] += (2200.0 - 2400.0 * t + 300.0 * _rng.randf_range(-1, 1)) / SFX_RATE
		var env := minf(t * 150.0, 1.0) * exp(-t * 11.0)
		whizz[i] = (sin(TAU * phase[0]) * 0.35 + _rng.randf_range(-1, 1)) * env)
	whizz = _bandpass(whizz, 900.0, 5000.0)
	for i in out.size():
		out[i] += whizz[i] * 0.8
	return _smooth_edges(out, 0.003)


## A long rumbling blast: a unit destroyed.
func _explosion() -> PackedFloat32Array:
	var out := _buffer(1.8)
	var phase := 0.0
	for i in out.size():
		var t := float(i) / SFX_RATE
		phase += (35.0 + 60.0 * exp(-t * 6.0)) / SFX_RATE
		var crackle := _rng.randf_range(-1, 1) if _rng.randf() < 0.02 * exp(-t * 2.0) else 0.0
		out[i] = _rng.randf_range(-1, 1) * exp(-t * 3.2) + sin(TAU * phase) * exp(-t * 3.0) * 0.9 + crackle * 0.6
	return _outdoors(_lowpass(out, 900.0), 0.3)


## An aircraft shot down (Sound plays the explosion when it hits the
## ground): a dull bang as it's hit, then its engine swooping past and away
## like a plane diving by - "neeeeowww": the note slides down (Doppler) as
## it swells and fades, with a soft rush of air. Kept low and smooth.
func _plane_fall() -> PackedFloat32Array:
	var length := 0.9
	var out := _buffer(length)
	var bang := _buffer(length)
	_gunshot(bang, 0.0, 1.0, 1.6)  # The hit that brings it down.
	bang = _lowpass(bang, 1500.0)
	# The engine: a warm, buzzy drone whose pitch drops as it passes.
	var engine := _buffer(length)
	var phase := [0.0]
	var phase2 := [0.0]
	_each_sample(engine, 0.03, length - 0.03, func(i: int, t: float) -> void:
		var x := t / (length - 0.03)
		var passing := 1.0 / (1.0 + exp(-(x - 0.45) * 9.0))  # 0 coming, 1 gone.
		var freq := 210.0 - 120.0 * passing
		phase[0] += freq / SFX_RATE
		phase2[0] += freq * 0.5 * 1.003 / SFX_RATE  # A low under-note.
		var saw := 2.0 * fposmod(phase[0], 1.0) - 1.0
		var low := sin(TAU * phase2[0])
		var swell := minf(t * 10.0, 1.0) * (0.5 + 0.5 * sin(PI * minf(x * 1.1, 1.0)))
		engine[i] = (saw * 0.6 + low * 0.8 + _rng.randf_range(-1, 1) * 0.15) * swell)
	engine = _lowpass(_lowpass(engine, 900.0), 1100.0)
	# The rush of air, soft and low, peaking as it goes by.
	var rush := _buffer(length)
	_each_sample(rush, 0.03, length - 0.03, func(i: int, t: float) -> void:
		var x := t / (length - 0.03)
		rush[i] = _rng.randf_range(-1, 1) * sin(PI * x))
	rush = _bandpass(rush, 150.0, 1200.0)
	for i in out.size():
		out[i] = bang[i] * 0.8 + engine[i] * 1.2 + rush[i] * 0.8
	_saturate(out, 1.2)
	return _smooth_edges(out, 0.01)


## A shot-down aircraft hitting the ground: a hard crunch of metal, a big
## blast with a deep thump, debris clattering down and a rolling echo.
## Driven hard, so it's loud.
func _plane_crash() -> PackedFloat32Array:
	var length := 2.0
	var out := _buffer(length)
	var thump := _buffer(length)
	_each_sample(thump, 0.0, length, func(i: int, t: float) -> void:
		thump[i] = _rng.randf_range(-1, 1) * (exp(-t * 6.0) + 0.3 * exp(-t * 1.5)))
	thump = _lowpass(_lowpass(thump, 160.0), 220.0)
	var blast := _buffer(length)
	_each_sample(blast, 0.0, length, func(i: int, t: float) -> void:
		blast[i] = _rng.randf_range(-1, 1) * (exp(-t * 9.0) + 0.2 * exp(-t * 2.0)))
	blast = _lowpass(blast, 1800.0)
	var crunch := _buffer(length)
	_each_sample(crunch, 0.0, 0.25, func(i: int, t: float) -> void:
		crunch[i] = _rng.randf_range(-1, 1) * exp(-t * 25.0))
	crunch = _bandpass(crunch, 600.0, 3000.0)
	_gunshot(out, 0.0, 1.5, 2.0)  # The initial crack.
	for i in out.size():
		var t := float(i) / SFX_RATE
		if t > 0.15 and _rng.randf() < 0.004 * exp(-(t - 0.15) * 2.5):
			out[i] += _rng.randf_range(-0.8, 0.8)  # Debris.
		out[i] += thump[i] * 12.0 + blast[i] * 2.2 + crunch[i] * 1.5
	_saturate(out, 3.0)
	return _outdoors(out, 0.4)


## A quick whoosh: a unit breaks and runs.
func _flee() -> PackedFloat32Array:
	var out := _buffer(0.6)
	var low := 0.0
	for i in out.size():
		var t := float(i) / SFX_RATE
		var cutoff := 300.0 + 2500.0 * sin(PI * t / 0.6)
		var a := 1.0 - exp(-TAU * cutoff / SFX_RATE)
		low += a * (_rng.randf_range(-1, 1) - low)
		out[i] = low * sin(PI * t / 0.6)
	return out


## Two dull knocks: a charge being set against a wall.
func _plant() -> PackedFloat32Array:
	var out := _buffer(0.45)
	for knock: float in [0.0, 0.18]:
		var phase := [0.0]
		_each_sample(out, knock, 0.2, func(i: int, t: float) -> void:
			phase[0] += (180.0 + 120.0 * exp(-t * 40.0)) / SFX_RATE
			out[i] += sin(TAU * phase[0]) * exp(-t * 30.0) + _rng.randf_range(-1, 1) * exp(-t * 80.0) * 0.5)
	return _lowpass(out, 2500.0)


## A lit fuse fizzing and spitting.
func _fuse() -> PackedFloat32Array:
	var out := _buffer(1.6)
	for i in out.size():
		var t := float(i) / SFX_RATE
		var crackle := _rng.randf_range(-1, 1) if _rng.randf() < 0.004 else 0.0
		var env := minf(t * 20.0, 1.0) * clampf((1.6 - t) * 4.0, 0.0, 1.0)
		out[i] = (_rng.randf_range(-1, 1) * (0.35 + 0.15 * sin(TAU * 7.0 * t)) + crackle * 2.0) * env
	return _bandpass(out, 2500.0, 9000.0)


## A huge blast with a long rumble and falling debris: a hub, FOB or depot
## hit.
func _big_blast() -> PackedFloat32Array:
	var out := _buffer(3.0)
	var phase := 0.0
	for i in out.size():
		var t := float(i) / SFX_RATE
		phase += (28.0 + 70.0 * exp(-t * 5.0)) / SFX_RATE
		var debris := _rng.randf_range(-1, 1) * 0.5 if _rng.randf() < 0.01 * exp(-(t - 0.6) * (t - 0.6) * 3.0) else 0.0
		out[i] = _rng.randf_range(-1, 1) * exp(-t * 1.8) + sin(TAU * phase) * exp(-t * 1.5) * 1.1 + debris
	return _lowpass(out, 1100.0)


## A heavy propeller drone passing over, loud in the middle.
func _bomber_drone() -> PackedFloat32Array:
	var length := 3.8
	var out := _buffer(length)
	var phase := 0.0
	for i in out.size():
		var t := float(i) / SFX_RATE
		var near := sin(PI * t / length)
		var doppler := 1.0 + 0.05 * cos(PI * t / length)
		phase += 55.0 * doppler / SFX_RATE
		var hum := sin(TAU * phase) + 0.6 * sin(TAU * phase * 2.0) + 0.3 * sin(TAU * phase * 3.0)
		var beat := 0.7 + 0.3 * sin(TAU * 11.0 * t)
		out[i] = (hum * beat + _rng.randf_range(-1, 1) * 0.3) * near * near
	return _lowpass(out, 900.0)


## A bomb dropping: the rough rush of air over its fins, sliding down in
## pitch and swelling as it falls. Filtered noise, no clean tone.
func _bomb_whistle() -> PackedFloat32Array:
	var length := 0.6
	var out := _buffer(length)
	# Noise through a resonant band-pass whose centre sweeps down (a state
	# variable filter, retuned every sample).
	var low := 0.0
	var band := 0.0
	for i in out.size():
		var t := float(i) / SFX_RATE
		var centre := 1900.0 - 1100.0 * t / length
		var f := 2.0 * sin(PI * centre / SFX_RATE)
		var high := _rng.randf_range(-1, 1) - low - 0.35 * band
		band += f * high
		low += f * band
		var swell := minf(t * 12.0, 1.0) * (0.35 + 0.65 * t / length) * clampf((length - t) * 40.0, 0.0, 1.0)
		out[i] = (band * 0.5 + _rng.randf_range(-1, 1) * 0.25) * swell
	out = _bandpass(out, 250.0, 5000.0)
	_saturate(out, 1.5)
	return _smooth_edges(out, 0.004)


## A door blown in: a sharp bang, then splintering.
func _breach() -> PackedFloat32Array:
	var out := _buffer(1.0)
	var phase := 0.0
	for i in out.size():
		var t := float(i) / SFX_RATE
		phase += (70.0 + 140.0 * exp(-t * 25.0)) / SFX_RATE
		var splinter := _rng.randf_range(-1, 1) * 0.6 if _rng.randf() < 0.05 * exp(-t * 5.0) else 0.0
		out[i] = sin(TAU * phase) * exp(-t * 9.0) + _rng.randf_range(-1, 1) * exp(-t * 14.0) * 0.9 + splinter
	return _lowpass(out, 4000.0)


## A short rising bugle call: a structure captured.
func _captured() -> PackedFloat32Array:
	var out := _buffer(1.5)
	_brass(out, 0.0, 261.63, 0.18, 0.5)
	_brass(out, 0.16, 329.63, 0.18, 0.5)
	_brass(out, 0.32, 392.0, 0.18, 0.55)
	_brass(out, 0.5, 523.25, 0.9, 0.6)
	_brass(out, 0.5, 392.0, 0.9, 0.35)
	return out


## Two low drum hits and a falling horn: an assault beaten off.
func _held() -> PackedFloat32Array:
	var out := _buffer(1.5)
	_drum(out, 0.0, 70.0, 0.8)
	_drum(out, 0.25, 60.0, 0.9)
	_brass(out, 0.3, 196.0, 0.5, 0.45)
	_brass(out, 0.75, 146.83, 0.7, 0.45)
	return out


## An infantryman or civilian killed in battle: a blood splatter - a wet
## slap, then a burst of droplets spattering all around (thick at first,
## thinning out) over a short wet spray, and the body dropping. Gritty, no
## voice.
func _death() -> PackedFloat32Array:
	var length := 0.9
	var out := _buffer(length)
	# The slap that starts it: short and wet.
	var slap := _buffer(length)
	_each_sample(slap, 0.0, 0.12, func(i: int, t: float) -> void:
		slap[i] = _rng.randf_range(-1, 1) * minf(t * 2000.0, 1.0) * exp(-t * 50.0))
	var slap_bright := _bandpass(slap.duplicate(), 900.0, 5000.0)
	var slap_body := _lowpass(slap, 500.0)
	# The spray: a wet hiss fanning out.
	var spray := _buffer(length)
	_each_sample(spray, 0.01, 0.45, func(i: int, t: float) -> void:
		var lumpy := 0.6 + 0.4 * _rng.randf()
		spray[i] = _rng.randf_range(-1, 1) * minf(t * 80.0, 1.0) * exp(-t * 9.0) * lumpy)
	spray = _bandpass(spray, 1200.0, 6000.0)
	# The droplets: many little wet plips, each a tiny resonant blip at its
	# own pitch, crowded at first and thinning out.
	var drops := _buffer(length)
	for k in 40:
		var at := 0.01 + 0.5 * pow(_rng.randf(), 2.0)
		var level := _rng.randf_range(0.25, 0.8) * (1.0 - at)
		var centre := _rng.randf_range(900.0, 3800.0)
		var f := 2.0 * sin(PI * centre / SFX_RATE)
		var state := [0.0, 0.0]  # [low, band]
		_each_sample(drops, at, 0.03, func(i: int, t: float) -> void:
			var high: float = _rng.randf_range(-1, 1) * exp(-t * 300.0) - state[0] - 0.12 * state[1]
			state[1] += f * high
			state[0] += f * state[1]
			drops[i] += state[1] * level)
	# The body dropping: a soft, dull thump.
	var fall := _buffer(length)
	_each_sample(fall, 0.4, 0.4, func(i: int, t: float) -> void:
		fall[i] = _rng.randf_range(-1, 1) * exp(-t * 18.0))
	fall = _lowpass(_lowpass(fall, 220.0), 300.0)
	for i in out.size():
		out[i] = slap_bright[i] * 1.0 + slap_body[i] * 2.0 + spray[i] * 0.5 + drops[i] * 0.6 + fall[i] * 3.0
	_saturate(out, 2.0)
	return _smooth_edges(out, 0.003)


# --- Effect building blocks ------------------------------------------------

func _buffer(seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * SFX_RATE))
	return out


## A struck bell: a few inharmonic partials, each fading at its own rate.
func _bell(out: PackedFloat32Array, start: float, freq: float, length: float, level: float) -> void:
	var partials := [[1.0, 1.0, 4.0], [2.0, 0.5, 6.0], [2.76, 0.3, 9.0], [5.4, 0.12, 14.0]]
	_each_sample(out, start, length, func(i: int, t: float) -> void:
		var v := 0.0
		for p: Array in partials:
			v += sin(TAU * freq * p[0] * t) * p[1] * exp(-t * p[2] / length)
		out[i] += v * minf(t * 400.0, 1.0) * level)


## A brassy note: a bright sawtooth stack with a quick swell.
func _brass(out: PackedFloat32Array, start: float, freq: float, length: float, level: float) -> void:
	_each_sample(out, start, length + 0.25, func(i: int, t: float) -> void:
		var env := minf(t * 25.0, 1.0) * (1.0 if t < length else exp(-(t - length) * 14.0))
		var v := 0.0
		for h in range(1, 7):
			v += sin(TAU * freq * h * t * (1.0 + 0.002 * sin(TAU * 5.0 * t))) / h
		out[i] += v * env * level * 0.6)


## A soft pad note that swells and fades.
func _pad_note(out: PackedFloat32Array, start: float, freq: float, length: float, level: float) -> void:
	_each_sample(out, start, length, func(i: int, t: float) -> void:
		var env := sin(PI * t / length)
		var v := sin(TAU * freq * t) + 0.4 * sin(TAU * freq * 1.003 * 2.0 * t) + 0.2 * sin(TAU * freq * 3.0 * t)
		out[i] += v * env * level * 0.5)


## A deep drum hit.
func _drum(out: PackedFloat32Array, start: float, freq: float, level: float) -> void:
	var phase := [0.0]
	_each_sample(out, start, 0.7, func(i: int, t: float) -> void:
		phase[0] += (freq + freq * 1.5 * exp(-t * 30.0)) / SFX_RATE
		out[i] += (sin(TAU * phase[0]) * exp(-t * 6.0) + _rng.randf_range(-1, 1) * exp(-t * 60.0) * 0.4) * level)


## Calls `step(index, seconds since start)` for every sample from `start`
## for `length` seconds (or to the end of `out`).
func _each_sample(out: PackedFloat32Array, start: float, length: float, step: Callable) -> void:
	var first := int(start * SFX_RATE)
	var last := mini(out.size(), first + int(length * SFX_RATE))
	for i in range(first, last):
		step.call(i, float(i - first) / SFX_RATE)


# --- Filters ---------------------------------------------------------------

func _lowpass(data: PackedFloat32Array, cutoff: float, rate := SFX_RATE) -> PackedFloat32Array:
	var a := 1.0 - exp(-TAU * cutoff / rate)
	var y := 0.0
	for i in data.size():
		y += a * (data[i] - y)
		data[i] = y
	return data


func _highpass(data: PackedFloat32Array, cutoff: float, rate := SFX_RATE) -> PackedFloat32Array:
	var a := 1.0 - exp(-TAU * cutoff / rate)
	var low := 0.0
	for i in data.size():
		low += a * (data[i] - low)
		data[i] = data[i] - low
	return data


func _bandpass(data: PackedFloat32Array, low: float, high: float) -> PackedFloat32Array:
	return _lowpass(_highpass(data, low), high)


## Adds one gunshot at `start`: a sharp crack (the bullet), the muzzle
## blast's noisy body and a low thump. `size` scales how deep and long it
## is (1 = a rifle).
func _gunshot(out: PackedFloat32Array, start: float, level: float, size: float) -> void:
	var length := 0.25 * size
	var crack := _buffer(length + 0.01)
	var body := _buffer(length + 0.01)
	var thump := _buffer(length + 0.01)
	for i in crack.size():
		var t := float(i) / SFX_RATE
		crack[i] = _rng.randf_range(-1, 1) * exp(-t * 300.0 / size)
		body[i] = _rng.randf_range(-1, 1) * exp(-t * 32.0 / size)
		thump[i] = _rng.randf_range(-1, 1) * exp(-t * 45.0 / size)
	crack = _highpass(crack, 1500.0)
	body = _bandpass(body, 250.0, 4000.0)
	thump = _lowpass(_lowpass(thump, 180.0 / size), 250.0)
	var first := int(start * SFX_RATE)
	for i in crack.size():
		if first + i >= out.size():
			break
		out[first + i] += (crack[i] * 1.2 + body[i] * 0.9 + thump[i] * 5.0) * level


## Drives `data` into soft clipping (tanh): rougher, denser, less clean.
func _saturate(data: PackedFloat32Array, drive: float) -> void:
	var norm := tanh(drive)
	for i in data.size():
		data[i] = tanh(data[i] * drive) / norm


## Distorts a little and adds the echo of open ground: two dull slaps back
## off the rocks (`echo` = how loud), then smooths the ends.
func _outdoors(data: PackedFloat32Array, echo: float) -> PackedFloat32Array:
	_saturate(data, 1.6)
	var wet := _lowpass(data.duplicate(), 1200.0)
	var out := data.duplicate()
	for slap: Array in [[0.12, echo], [0.27, echo * 0.45]]:
		var delay := int(slap[0] * SFX_RATE)
		for i in range(delay, out.size()):
			out[i] += wet[i - delay] * slap[1]
	return _smooth_edges(out, 0.004)


## Fades the first and last `seconds`, so nothing clicks.
func _smooth_edges(data: PackedFloat32Array, seconds: float) -> PackedFloat32Array:
	var n := mini(int(seconds * SFX_RATE), data.size() / 2)
	for i in n:
		var g := float(i) / n
		data[i] *= g
		data[data.size() - 1 - i] *= g
	return data


# --- Music -----------------------------------------------------------------

func _make_music() -> void:
	# Red Dust: D minor, drifting - Dm(add9), Bbmaj7, Gm7, A7sus4.
	_rng.seed = 4242
	var red_dust := _track([
		[50, 57, 62, 64, 65], [46, 53, 57, 62, 65], [43, 50, 58, 62, 65], [45, 52, 57, 62, 67],
		[50, 57, 62, 64, 69], [46, 53, 58, 62, 69], [41, 48, 57, 60, 64], [45, 52, 57, 61, 64],
	], 8.0, [62, 64, 65, 69, 72, 74, 76, 77, 81])
	_save_stereo("red_dust", red_dust[0], red_dust[1])
	# Long Night: E minor, slower and lower - Em9, Cmaj7, Am9, Bsus4.
	_rng.seed = 8086
	var long_night := _track([
		[40, 47, 54, 55, 59], [36, 43, 52, 55, 59], [45, 52, 55, 59, 62], [47, 54, 59, 64, 66],
		[40, 47, 55, 59, 66], [43, 50, 55, 59, 62], [36, 48, 52, 55, 59], [47, 54, 59, 63, 66],
	], 9.0, [64, 66, 67, 71, 74, 76, 78, 79])
	_save_stereo("long_night", long_night[0], long_night[1])
	print("Music written to ", MUSIC_DIR)


## A looping ambient track: a slow pad through `chords` (MIDI notes, the
## first one the bass), `seconds_per_chord` each, with a low drone, a little
## wind and bell notes picked from `bell_notes` now and then, all through a
## stereo echo. Returns [left, right]; the end runs on into the start, so it
## loops without a seam.
func _track(chords: Array, seconds_per_chord: float, bell_notes: Array) -> Array:
	var length := chords.size() * seconds_per_chord
	var tail := 6.0
	var frames := int((length + tail) * MUSIC_RATE)
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	left.resize(frames)
	right.resize(frames)

	# The pad: each chord swells in over the last and fades as the next comes.
	for c in chords.size():
		var notes: Array = chords[c]
		var start := c * seconds_per_chord
		var dur := seconds_per_chord + 3.0
		for n in notes.size():
			var freq := _midi(notes[n])
			var bass := n == 0
			var pan := 0.5 if bass else 0.2 + 0.6 * float(n) / notes.size()
			var level := 0.32 if bass else 0.14
			var detune := [0.997, 1.0, 1.0035]
			var first := int(start * MUSIC_RATE)
			var last := mini(frames, first + int(dur * MUSIC_RATE))
			for i in range(first, last):
				var t := float(i - first) / MUSIC_RATE
				var env := minf(t / 2.5, 1.0) * clampf((dur - t) / 3.0, 0.0, 1.0)
				var v := 0.0
				if bass:
					v = sin(TAU * freq * t) + 0.25 * sin(TAU * freq * 2.0 * t)
				else:
					for d: float in detune:
						v += sin(TAU * freq * d * t) + 0.18 * sin(TAU * freq * d * 2.0 * t)
					v /= 3.0
				var s := v * env * level * (0.85 + 0.15 * sin(TAU * 0.11 * t + n))
				left[i] += s * (1.0 - pan)
				right[i] += s * pan

	# Wind: slowly gusting filtered noise.
	var low := 0.0
	var low2 := 0.0
	for i in frames:
		var t := float(i) / MUSIC_RATE
		var gust := 0.5 + 0.5 * sin(TAU * t / 13.0) * sin(TAU * t / 7.3)
		low += 0.02 * (_rng.randf_range(-1, 1) - low)
		low2 += 0.01 * (low - low2)
		var w := low2 * gust * 0.9
		left[i] += w * (0.6 + 0.4 * sin(TAU * t / 9.0))
		right[i] += w * (0.6 - 0.4 * sin(TAU * t / 9.0))

	# Bells: a note now and then, more often in the middle of a chord.
	var t := 1.5
	while t < length:
		var freq := _midi(bell_notes[_rng.randi() % bell_notes.size()])
		var pan := _rng.randf_range(0.15, 0.85)
		var level := _rng.randf_range(0.05, 0.11)
		var first := int(t * MUSIC_RATE)
		var last := mini(frames, first + int(4.0 * MUSIC_RATE))
		for i in range(first, last):
			var bt := float(i - first) / MUSIC_RATE
			var v := (sin(TAU * freq * bt) * exp(-bt * 1.2) + 0.35 * sin(TAU * freq * 2.76 * bt) * exp(-bt * 3.0)
				+ 0.15 * sin(TAU * freq * 5.4 * bt) * exp(-bt * 6.0)) * minf(bt * 300.0, 1.0)
			left[i] += v * level * (1.0 - pan)
			right[i] += v * level * pan
		t += _rng.randf_range(1.2, 3.6) if _rng.randf() < 0.8 else _rng.randf_range(4.0, 7.0)

	# A ping-pong echo for space, then soften the top end.
	var delay := int(0.43 * MUSIC_RATE)
	for i in range(delay, frames):
		left[i] += right[i - delay] * 0.35
		right[i] += left[i - delay] * 0.35
	left = _lowpass(left, 4500.0, MUSIC_RATE)
	right = _lowpass(right, 4500.0, MUSIC_RATE)

	# Wrap the tail onto the start, so it loops seamlessly.
	var loop_frames := int(length * MUSIC_RATE)
	for i in range(loop_frames, frames):
		left[i - loop_frames] += left[i]
		right[i - loop_frames] += right[i]
	left.resize(loop_frames)
	right.resize(loop_frames)
	return [left, right]


func _midi(note: int) -> float:
	return 440.0 * pow(2.0, (note - 69) / 12.0)


# --- Writing ---------------------------------------------------------------

func _save_mono(file: String, data: PackedFloat32Array, peak: float) -> void:
	_normalize([data], peak)
	_write(SFX_DIR + file + ".wav", [data], SFX_RATE)


func _save_stereo(file: String, left: PackedFloat32Array, right: PackedFloat32Array) -> void:
	_normalize([left, right], 0.7)
	_write(MUSIC_DIR + file + ".wav", [left, right], MUSIC_RATE)


func _normalize(channels: Array, peak: float) -> void:
	var top := 0.0001
	for data: PackedFloat32Array in channels:
		for v in data:
			top = maxf(top, absf(v))
	var gain := peak / top
	for data: PackedFloat32Array in channels:
		for i in data.size():
			data[i] *= gain


## Writes 16-bit PCM: one channel, or two interleaved.
func _write(path: String, channels: Array, rate: int) -> void:
	var frames: int = channels[0].size()
	var count := channels.size()
	var bytes := PackedByteArray()
	bytes.resize(frames * count * 2)
	for i in frames:
		for c in count:
			var v: float = channels[c][i]
			bytes.encode_s16((i * count + c) * 2, clampi(roundi(v * 32767.0), -32768, 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = count == 2
	stream.data = bytes
	var err := stream.save_to_wav(path)
	if err != OK:
		push_error("Couldn't write %s: %s" % [path, error_string(err)])
