extends Node

# Retro 8-bit procedural SFX autoload for Ironclad Build 1.
# Synthesizes lightweight in-memory AudioStreamWAV samples at startup (zero external files).
# Note: intentionally omits class_name to avoid colliding with the autoload singleton name.

const sampleRate: int = 22050
const playerPoolSize: int = 6

var masterVolume: float = 0.8
var sfxStreams: Dictionary = {}
var playerPool: Array[AudioStreamPlayer] = []
var nextPlayerIdx: int = 0
var initialized: bool = false

# --- Lifecycle ---

func _ready() -> void:
	# Keep UI clicks and Victory/Defeat stings audible while SceneTree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	ensureInitialized()

func ensureInitialized() -> void:
	if initialized:
		return
	initialized = true

	var saveRef: Node = get_node_or_null("/root/saveManager")
	if saveRef != null and "masterVolume" in saveRef:
		masterVolume = clampf(float(saveRef.get("masterVolume")), 0.0, 1.0)

	buildPlayerPool()
	synthesizeAllStreams()
	applyVolumeToOutputs()

func buildPlayerPool() -> void:
	playerPool.clear()
	for i in range(playerPoolSize):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "sfxPlayer_%d" % i
		player.bus = "Master"
		player.volume_db = 0.0
		add_child(player)
		playerPool.append(player)

# --- 8-bit Waveform Synthesis ---

func synthesizeAllStreams() -> void:
	sfxStreams.clear()
	sfxStreams["click"] = buildToneSequence([
		{"freqStart": 660.0, "freqEnd": 880.0, "dur": 0.045, "wave": "square", "amp": 0.35}
	])
	sfxStreams["hit"] = buildToneSequence([
		{"freqStart": 210.0, "freqEnd": 72.0, "dur": 0.085, "wave": "noiseMix", "amp": 0.45}
	])
	sfxStreams["spell"] = buildToneSequence([
		{"freqStart": 360.0, "freqEnd": 640.0, "dur": 0.09, "wave": "triangle", "amp": 0.42},
		{"freqStart": 640.0, "freqEnd": 1020.0, "dur": 0.13, "wave": "square", "amp": 0.34}
	])
	sfxStreams["levelUp"] = buildToneSequence([
		{"freqStart": 523.25, "freqEnd": 523.25, "dur": 0.08, "wave": "square", "amp": 0.35},
		{"freqStart": 659.25, "freqEnd": 659.25, "dur": 0.08, "wave": "square", "amp": 0.35},
		{"freqStart": 783.99, "freqEnd": 783.99, "dur": 0.08, "wave": "square", "amp": 0.38},
		{"freqStart": 1046.5, "freqEnd": 1046.5, "dur": 0.14, "wave": "triangle", "amp": 0.42}
	])
	sfxStreams["victory"] = buildToneSequence([
		{"freqStart": 523.25, "freqEnd": 523.25, "dur": 0.11, "wave": "square", "amp": 0.36},
		{"freqStart": 659.25, "freqEnd": 659.25, "dur": 0.11, "wave": "square", "amp": 0.36},
		{"freqStart": 783.99, "freqEnd": 783.99, "dur": 0.12, "wave": "square", "amp": 0.40},
		{"freqStart": 1046.5, "freqEnd": 1046.5, "dur": 0.28, "wave": "triangle", "amp": 0.44}
	])
	sfxStreams["defeat"] = buildToneSequence([
		{"freqStart": 392.0, "freqEnd": 370.0, "dur": 0.13, "wave": "saw", "amp": 0.38},
		{"freqStart": 349.23, "freqEnd": 329.63, "dur": 0.13, "wave": "saw", "amp": 0.36},
		{"freqStart": 293.66, "freqEnd": 261.63, "dur": 0.14, "wave": "saw", "amp": 0.34},
		{"freqStart": 220.0, "freqEnd": 155.56, "dur": 0.24, "wave": "triangle", "amp": 0.36}
	])

func buildToneSequence(segments: Array) -> AudioStreamWAV:
	var pcmData: PackedByteArray = PackedByteArray()
	var phase: float = 0.0
	var noiseState: int = 2463534242

	for seg in segments:
		var freqStart: float = float(seg.get("freqStart", 440.0))
		var freqEnd: float = float(seg.get("freqEnd", freqStart))
		var duration: float = maxf(0.01, float(seg.get("dur", 0.05)))
		var waveKind: String = str(seg.get("wave", "square"))
		var amplitude: float = clampf(float(seg.get("amp", 0.35)), 0.0, 0.9)
		var sampleCount: int = maxi(1, int(round(duration * float(sampleRate))))

		for i in range(sampleCount):
			var progress: float = float(i) / float(sampleCount)
			var freq: float = lerpf(freqStart, freqEnd, progress)
			phase += (TAU * freq) / float(sampleRate)
			if phase > TAU:
				phase = fmod(phase, TAU)

			# Fast deterministic PRNG for retro hit noise without touching global RNG.
			noiseState = (noiseState * 1664525 + 1013904223) & 0x7fffffff
			var whiteNoise: float = (float(noiseState) / 1073741823.5) - 1.0

			var rawSample: float = 0.0
			match waveKind:
				"square":
					rawSample = 1.0 if phase < PI else -1.0
				"triangle":
					rawSample = (2.0 / PI) * asin(sin(phase))
				"saw":
					rawSample = (phase / PI) - 1.0
				"noiseMix":
					var tri: float = (2.0 / PI) * asin(sin(phase))
					rawSample = (tri * 0.55) + (whiteNoise * 0.45)
				_:
					rawSample = sin(phase)

			# Gentle decay envelope avoids harsh end-of-buffer clicks.
			var attackEnv: float = minf(1.0, float(i) / 48.0)
			var releaseEnv: float = clampf(1.0 - (progress * 0.85), 0.05, 1.0)
			var signedSample: int = clampi(int(round(rawSample * amplitude * attackEnv * releaseEnv * 127.0)), -127, 127)
			# Godot 4 FORMAT_8_BITS stores signed 8-bit PCM encoded as unsigned bytes (two's complement).
			pcmData.append((signedSample + 256) & 255)

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = sampleRate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = pcmData
	return wav

# --- Volume Control ---

func setMasterVolume(linear: float) -> void:
	ensureInitialized()
	masterVolume = clampf(linear, 0.0, 1.0)
	applyVolumeToOutputs()

func getMasterVolume() -> float:
	return masterVolume

func applyVolumeToOutputs() -> void:
	# Attenuate exclusively on Master bus 0 so pooled players at 0.0 dB never double-attenuate.
	var muted: bool = masterVolume <= 0.001
	var dbVal: float = -80.0 if muted else linear_to_db(masterVolume)
	for player in playerPool:
		if player != null and is_instance_valid(player):
			player.volume_db = 0.0
	if AudioServer.get_bus_count() > 0:
		AudioServer.set_bus_volume_db(0, dbVal)
		AudioServer.set_bus_mute(0, muted)

# --- Public SFX API ---

func playSfx(sfxKey: String) -> void:
	ensureInitialized()
	if masterVolume <= 0.001 or playerPool.is_empty():
		return
	var streamObj: Variant = sfxStreams.get(sfxKey, null)
	if not (streamObj is AudioStream):
		return
	var player: AudioStreamPlayer = playerPool[nextPlayerIdx]
	nextPlayerIdx = (nextPlayerIdx + 1) % playerPool.size()
	if player == null or not is_instance_valid(player):
		return
	player.stream = streamObj as AudioStream
	player.volume_db = 0.0
	player.play()

func playClick() -> void:
	playSfx("click")

func playHit() -> void:
	playSfx("hit")

func playSpell() -> void:
	playSfx("spell")

func playLevelUp() -> void:
	playSfx("levelUp")

func playVictory() -> void:
	playSfx("victory")

func playDefeat() -> void:
	playSfx("defeat")
