class_name CarSound extends Node3D
## Two engine loops cross-faded and pitched by rpm, plus tyres on gravel and wind.
var car: Jimny
var p := {}
var _load := 0.0

func _ready() -> void:
	for n in ["engine_low", "engine_high", "gravel", "wind"]:
		var a := AudioStreamPlayer.new(); a.stream = loop(n); a.volume_db = -60; add_child(a); a.play(); p[n] = a

static var _loops := {}
static func loop(n: String) -> AudioStreamWAV:
	if not _loops.has(n): var s := AudioStreamWAV.new(); s.format = AudioStreamWAV.FORMAT_16_BITS; s.mix_rate = 22050; s.data = FileAccess.get_file_as_bytes("res://assets/audio/%s.pcm" % n); s.loop_mode = AudioStreamWAV.LOOP_FORWARD; s.loop_end = s.data.size() / 2; _loops[n] = s
	return _loops[n]

func beep(f: float, long: float) -> void:                  # the start signal
	var sr := 22050; var d := PackedByteArray(); var m := int(sr * (long + 0.08)); d.resize(m * 2)
	for i in m: var t := float(i) / sr; d.encode_s16(i * 2, int(0.20 * (sin(TAU * f * t) + 0.25 * sin(TAU * f * 2.0 * t)) * minf(1.0, t * 200.0) * clampf((long + 0.08 - t) / 0.08, 0.0, 1.0) * 25000))
	_once(d, sr)

func _once(d: PackedByteArray, sr: int) -> void: var s := AudioStreamWAV.new(); s.format = AudioStreamWAV.FORMAT_16_BITS; s.mix_rate = sr; s.data = d; var a := AudioStreamPlayer.new(); a.stream = s; add_child(a); a.play(); a.finished.connect(a.queue_free)

func chime() -> void:                                      # three soft bell notes for a discovery
	var sr := 22050; var d := PackedByteArray(); d.resize(sr * 2 * 2)
	for i in sr * 2:
		var t := float(i) / sr; var v := 0.0
		for k in 3:
			var u := t - k * 0.16
			if u > 0.0: var f: float = [523.25, 659.26, 987.77][k]; v += exp(-u * 3.2) * (sin(TAU * f * u) + 0.35 * exp(-u * 5.0) * sin(TAU * f * 2.76 * u)) * minf(1.0, u * 300.0)
		d.encode_s16(i * 2, int(clampf(v * 0.16, -1, 1) * 32000))
	_once(d, sr)

func _process(dt: float) -> void:
	if car == null: return
	_load = lerpf(_load, car.throttle, 1.0 - exp(-dt * 9.0)); var hi := smoothstep(1900.0, 3900.0, car.rpm); var v := 0.16 + 0.30 * _load; var slip := 0.0; var down := 0.0
	for w in car.wheels: slip = maxf(slip, w.slip); down += 0.25 if w.grounded else 0.0
	_mix("engine_low", v * (1.0 - hi), car.rpm / 1500.0); _mix("engine_high", v * hi * 0.9, car.rpm / 4200.0); var sp := absf(car.speed)
	_mix("gravel", (clampf(sp / 22.0, 0, 1) * 0.30 + clampf(slip / 8.0, 0, 1) * 0.28) * down, 0.75 + sp / 60.0); _mix("wind", clampf(sp / 36.0, 0, 1) ** 2 * 0.35, 0.9 + sp / 90.0)

func _mix(n: String, vol: float, pitch: float) -> void: p[n].volume_db = linear_to_db(maxf(vol, 0.0005)); p[n].pitch_scale = clampf(pitch, 0.3, 3.0)
