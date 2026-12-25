extends Node
## Wheels, slab joints, knocks, Rook's count and one chord. All of it is made here; there are no recordings
## and no music. It follows the game's own Sounds setting.
const RATE := 16000
const CHORD := [87.31, 130.81, 220.0, 329.63, 392.0]
const CHORD_S := 3.8
const PARTIALS := 4
var game: Node
var roll: AudioStreamPlayer
var knock: AudioStreamPlayer
var voice: AudioStreamPlayer
var strings: AudioStreamPlayer
var clips: Dictionary = {}
var mix := PackedFloat32Array()
var part := -1
var detune := 0.0
var played: Array[String] = [] # What was asked for, for tests and for a silent device.

func setup(owner_game: Node) -> void:
	game = owner_game
	roll = player()
	knock = player()
	voice = player()
	strings = player()

func player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	add_child(p)
	return p

func can_play() -> bool:
	return game.reward_sounds_enabled and game.reward_audio_unlocked and AudioServer.get_driver_name() != "Dummy"

func clip(samples: PackedFloat32Array, looped := false) -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(samples.size() * 2)
	for i in range(samples.size()): pcm.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = pcm
	if looped:
		out.loop_mode = AudioStreamWAV.LOOP_FORWARD
		out.loop_end = samples.size()
	return out

## Struck tones over a puff of noise: [frequency, loudness, seconds to fade].
func struck(seconds: float, tones: Array, noise: float, noise_s: float) -> AudioStreamWAV:
	var out := PackedFloat32Array()
	out.resize(int(seconds * RATE))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var low := 0.0
	for i in range(out.size()):
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.22
		out[i] = low * noise * exp(-float(i) / RATE / noise_s)
	for tone in tones: ring(out, 0, tone[0], tone[1], tone[2])
	return clip(out)

## A fading sine by recurrence: two multiplications a sample.
func ring(out: PackedFloat32Array, start: int, freq: float, loud: float, fade_s: float) -> void:
	var w := TAU * freq / RATE
	var r := exp(-1.0 / (fade_s * RATE))
	var a := 2.0 * r * cos(w)
	var b := r * r
	var y2 := 0.0
	var y1 := sin(w) * loud
	for i in range(start, out.size()):
		out[i] += y1
		var y := a * y1 - b * y2
		y2 = y1
		y1 = y

func prepare() -> void:
	if not clips.is_empty(): return
	clips.slab = struck(0.09, [[118.0, 0.5, 0.02], [236.0, 0.16, 0.012]], 0.5, 0.008)
	# A knock sets the strings going, softly and wrongly.
	clips.bump = struck(0.9, [[74.0, 0.55, 0.05], [98.4, 0.10, 0.35], [155.1, 0.08, 0.30], [233.8, 0.07, 0.28], [369.2, 0.05, 0.22], [523.9, 0.03, 0.18]], 0.6, 0.02)
	clips.beat = struck(0.12, [[392.0, 0.28, 0.018], [811.0, 0.08, 0.010]], 0.10, 0.004)
	clips.now = struck(0.2, [[523.3, 0.42, 0.035], [1046.0, 0.12, 0.016]], 0.12, 0.004)
	var noise := PackedFloat32Array()
	var length := int(0.9 * RATE)
	var blend := int(0.15 * RATE)
	noise.resize(length + blend)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var y := 0.0
	var deep := 0.0
	for i in range(noise.size()):
		y += (rng.randf_range(-1.0, 1.0) - y) * 0.16
		deep += (y - deep) * 0.10
		noise[i] = y * 0.35 + deep * 1.1
	for i in range(blend): noise[i] = lerpf(noise[length + i], noise[i], float(i) / blend)
	noise.resize(length)
	clips.roll = clip(noise, true)
	roll.stream = clips.roll

func say(p: AudioStreamPlayer, id: String, db: float, pitch := 1.0) -> void:
	played.append(id)
	if played.size() > 40: played.pop_front()
	if not can_play() or not clips.has(id): return
	p.stream = clips[id]
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()

func roll_at(speed: float) -> void:
	var v := absf(speed)
	if v < 0.03 or not can_play():
		if roll.playing: roll.stop()
		return
	if roll.stream == null: return
	roll.volume_db = linear_to_db(clampf(0.10 + v * 0.22, 0.0, 0.75))
	roll.pitch_scale = clampf(0.62 + v * 0.30, 0.6, 1.7)
	if not roll.playing: roll.play()

func slab(speed: float) -> void:
	say(knock, "slab", linear_to_db(clampf(0.16 + absf(speed) * 0.25, 0.0, 0.8)), 0.92 + 0.16 * randf())

func bump(hard: bool) -> void:
	say(strings, "bump", -3.0 if hard else -13.0, 1.0 if hard else 1.15)

func beat(now: bool) -> void:
	say(voice, "now" if now else "beat", -7.0 if now else -12.0)

## The chord is mixed one partial a frame while the piano goes in at the door, so nothing stutters.
func write_chord(knocks: int) -> void:
	detune = minf(float(knocks) * 4.0, 34.0)
	mix = PackedFloat32Array()
	mix.resize(int(CHORD_S * RATE))
	part = 0

func chord_ready() -> bool:
	return clips.has("chord")

func _process(_delta: float) -> void:
	if part < 0: return
	if part >= CHORD.size() * PARTIALS:
		part = -1
		for i in range(int(0.3 * RATE)): mix[mix.size() - 1 - i] *= float(i) / (0.3 * RATE)
		clips.chord = clip(mix)
		mix = PackedFloat32Array()
		return
	var note := part / PARTIALS
	var k := part % PARTIALS + 1
	var cents: float = detune * [0.3, -0.8, 1.0, -1.0, 0.7][note]
	var freq: float = CHORD[note] * pow(2.0, cents / 1200.0) * float(k) * sqrt(1.0 + 0.0005 * float(k * k))
	ring(mix, int(float(note) * 0.028 * RATE), freq, 0.17 / pow(float(k), 1.35), 1.5 / (0.7 + 0.45 * float(k)))
	part += 1

func chord() -> void:
	say(strings, "chord", -4.0)

func hush() -> void:
	for p in [roll, knock, voice, strings]: p.stop()
