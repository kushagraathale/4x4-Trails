class_name Race extends Node3D
## One lap of the trail, against the clock or against three other drivers.
## Places along the trail are counted in road points, 2 m apart, starting from the start line.

signal placed                                            # the player was moved, so the camera should jump too
signal finished
enum {OFF, GRID, RUN, DONE}
const LINE := 1286                                       # the flattest straight on the trail
const EDGE := 2.8                                        # metres either side of the middle that a car may use
const STEP := 20                                         # a time is noted every 20 points for the live comparison
const GATE := 5.6                                        # half the width of the start gate: wide enough to slide through
const REACH := 14.0                                      # further from the trail than this does not count as driving it
const MEDALS := [["Gold", 150.0], ["Silver", 165.0], ["Bronze", 200.0]]
const RIVALS := [
	{"name": "Tara", "paint": Color(0.62, 0.03, 0.03), "pace": 0.91, "waits": 0.12},
	{"name": "Kabir", "paint": Color(0.05, 0.14, 0.46), "pace": 0.83, "waits": 0.17},
	{"name": "Meher", "paint": Color(0.80, 0.80, 0.77), "pace": 0.76, "waits": 0.25}]

class Racer:
	var name: String
	var car: Jimny
	var driver: Driver
	var p := 0.0                     # progress in road points past the start line
	var side := 0.0                  # metres right of the middle of the trail
	var off := false
	var time := -1.0                 # finishing time, or -1 while still driving
	var paint := Color(0.98, 0.80, 0.10)

var world: World
var car: Jimny
var explore: Explore
var sound: CarSound
var state := OFF
var versus := false                                      # true: three opponents, false: only the clock
var racers: Array[Racer] = []
var you: Racer
var clock := 0.0
var count := 0.0                                         # seconds until GO, then a little below 0 while GO shows
var warning := ""
var delta := INF                                         # seconds behind (+) or ahead (-) of your best lap
var new_best := false
var saving := true
var save_path := "user://records.json"
var best := -1.0
var best_place := 0
var n := 0
var _best_log: Array = []
var _log: Array = []
var _pt := PackedVector3Array()
var _right := PackedVector3Array()
var _line := PackedFloat32Array()                        # the racing line, metres right of the middle
var _limit := PackedFloat32Array()                       # fastest safe speed at each point
var _rivals: Array[Racer] = []
var _wrong := 0.0
var _home := Transform3D.IDENTITY                        # where the player was exploring before the race

func setup() -> void:
	n = world.road_n; you = Racer.new(); you.name = "You"; you.car = car; _gate()
	if saving and FileAccess.file_exists(save_path):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
		if d is Dictionary: best = d.get("best", -1.0); _best_log = d.get("log", []); best_place = int(d.get("place", 0))

func on() -> bool: return state != OFF
static func text(t: float) -> String: var d := int(t * 10.0); return "%d:%02d.%d" % [d / 600, d / 10 % 60, d % 10]
static func ordinal(i: int) -> String: return ["1st", "2nd", "3rd", "4th"][clampi(i - 1, 0, 3)]
func standings() -> Array[Racer]:
	var a := racers.duplicate(); a.sort_custom(func(x: Racer, y: Racer) -> bool: return x.time < y.time if x.time >= 0.0 and y.time >= 0.0 else x.time >= 0.0 if x.time >= 0.0 or y.time >= 0.0 else x.p > y.p); return a
func place() -> int: return standings().find(you) + 1
func to_go() -> float: return maxf(0.0, (n - you.p) * 2.0)
func medal(t: float) -> String:
	for m in MEDALS: if t >= 0.0 and t <= m[1]: return m[0]
	return ""

# ---------------- the trail as a race track ----------------
func _survey() -> void:
	if _pt.size() > 0: return
	for i in n: _pt.append(world.road_point(LINE + i))
	for i in n: var t := _pt[(i + 1) % n] - _pt[i - 1]; _right.append(Vector3(-t.z, 0, t.x).normalized())
	# smoothest line inside the trail, worked out on every fourth point
	var m := n / 4; var o := PackedFloat32Array(); o.resize(m); var at := func(i: int) -> Vector3: var k := posmod(i, m); return _pt[k * 4] + _right[k * 4] * o[k]
	for turn in 160:
		for i in m:
			var want: Vector3 = ((at.call(i - 1) + at.call(i + 1)) * 4.0 - at.call(i - 2) - at.call(i + 2)) / 6.0
			o[i] = clampf(o[i] + (want - at.call(i)).dot(_right[i * 4]) * 0.9, -1.5, 1.5)
	for i in n: var k := mini(i / 4, m - 1); _line.append(lerpf(o[k], o[(k + 1) % m], (i - k * 4) / 4.0 if i < m * 4 else 0.0))
	var pos := func(i: int) -> Vector3: var k := posmod(i, n); return _pt[k] + _right[k] * _line[k]
	for i in n:
		var a: Vector3 = pos.call(i - 5); var b: Vector3 = pos.call(i); var c: Vector3 = pos.call(i + 5); var u := Vector2(b.x - a.x, b.z - a.z); var v := Vector2(c.x - b.x, c.z - b.z)
		var bend := absf(u.angle_to(v)) / (0.5 * (u.length() + v.length())); var crest := maxf(0.0, (b.y - a.y) / u.length() - (c.y - b.y) / v.length()) / (0.5 * (u.length() + v.length()))
		_limit.append(minf(minf(sqrt(4.7 / maxf(bend, 0.0005)), sqrt(4.5 / maxf(crest, 0.0005))), 29.0))
	for turn in 2:                                           # brake in time for what comes next
		for i in range(n - 1, -1, -1): var j := (i + 1) % n; var slope := (_pt[j].y - _pt[i].y) / 2.0; _limit[i] = minf(_limit[i], sqrt(_limit[j] ** 2 + 2.0 * 2.0 * maxf(1.2, 3.6 + 9.0 * slope)))

func limit(p: float) -> float: return _limit[posmod(floori(p), n)]
func line(p: float) -> float: var i := floori(p); return lerpf(_line[posmod(i, n)], _line[posmod(i + 1, n)], p - i)
func spot(p: float, side: float) -> Vector3:
	var i := floori(p); var a := posmod(i, n); var b := posmod(i + 1, n); return (_pt[a] + _right[a] * side).lerp(_pt[b] + _right[b] * side, p - i)

func _track(r: Racer) -> void:                           # follow each car along the trail; a short cut does not move you forward
	var q := r.car.global_position; var i0 := floori(r.p); var hit := false; var b := 0; var bd := REACH * REACH
	for k in range(-6, 31 if r == you else 10):
		var a := _pt[posmod(i0 + k, n)]; var d := Vector2(a.x - q.x, a.z - q.z).length_squared()
		if d < bd: bd = d; b = i0 + k; hit = true
	r.off = not hit
	if r.off: return
	var j := posmod(b, n); var e := q - _pt[j]; var right := _right[j]; r.p = b + e.dot(Vector3(right.z, 0, -right.x)) / 2.0; r.side = e.dot(right)

# ---------------- running a race ----------------
func start(with_rivals: bool) -> void:
	_survey()
	if state == OFF: _home = car.global_transform
	versus = with_rivals; racers.clear(); clock = 0.0; count = 3.7; delta = INF; warning = ""; new_best = false; _log = []; _wrong = 0.0
	if versus:
		if _rivals.is_empty(): _hire()
		racers.append_array(_rivals)
	for r in _rivals: _show(r.car, versus)
	racers.append(you)
	if you.driver == null: you.driver = _driver(you)
	for k in racers.size():
		var r := racers[k]; r.p = -(2.5 + k * 3.2); r.side = (-1.25 if k % 2 == 0 else 1.25) if versus else 0.0; r.time = -1.0; r.off = false; r.driver.restart(); _put(r); r.car.hold = true
	you.car.ai = false; you.driver.active = false; explore.quiet = true; state = GRID; placed.emit()

func leave() -> void:
	if state == OFF: return
	state = OFF; explore.quiet = false; car.hold = false; car.ai = false; car.brake = 0.0; you.driver.active = false; racers.clear(); warning = ""
	for r in _rivals: _show(r.car, false)
	car.reset_to(_home.origin - Vector3.UP * 0.2, _home.origin - _home.basis.z); placed.emit()

func _driver(r: Racer) -> Driver: var d := Driver.new(); d.race = self; d.me = r; d.car = r.car; add_child(d); return d
func _hire() -> void:
	for k in RIVALS.size():
		var r := Racer.new(); r.name = RIVALS[k].name; r.paint = RIVALS[k].paint; r.car = Jimny.new(); r.car.world = world; r.car.rival = true; r.car.paint = RIVALS[k].paint; add_child(r.car); r.car.ai = true
		r.driver = _driver(r); r.driver.pace = RIVALS[k].pace; r.driver.waits = RIVALS[k].waits; r.driver.active = true; _rivals.append(r)
		var l := Label3D.new(); l.text = r.name; l.font_size = 56; l.outline_size = 14; l.pixel_size = 0.0045; l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.position = Vector3(0, 2.1, 0); l.modulate = Color(1, 1, 1, 0.95); l.visibility_range_end = 70.0; r.car.add_child(l)
		var v := AudioStreamPlayer3D.new(); v.stream = CarSound.loop("engine_low"); v.unit_size = 5.0; v.max_distance = 90.0; v.volume_db = -8.0; r.car.add_child(v); v.play(); r.driver.voice = v

func _show(c: Jimny, yes: bool) -> void: c.visible = yes; c.process_mode = Node.PROCESS_MODE_INHERIT if yes else Node.PROCESS_MODE_DISABLED

func _put(r: Racer) -> void:                              # set a car down on the trail, facing the right way
	var a := spot(r.p, r.side); a.y = world.height(a.x, a.z) - 0.15; r.car.reset_to(a, spot(r.p + 2.0, r.side))

func put_back(r: Racer) -> void:                          # back on the trail where progress stopped, clear of the others
	r.side = clampf(r.side, -1.2, 1.2)
	for tries in 6:
		if racers.any(func(o: Racer) -> bool: return o != r and absf(o.p - r.p) < 3.0 and absf(o.side - r.side) < 2.2): r.p -= 3.5
	_put(r); r.off = false
	if r == you: placed.emit()

func _physics_process(dt: float) -> void:
	if state == OFF: return
	if count > -1.2:
		var was := ceili(count); count -= dt
		if state == GRID and ceili(count) != was and count < 3.0: sound.beep(440.0 if count > 0.0 else 880.0, 0.16 if count > 0.0 else 0.5)
		if state == GRID and count <= 0.0:
			state = RUN
			for r in racers: r.car.hold = false; r.car.brake = 0.0; r.car.handbrake = false
	if state == GRID: return
	clock += dt
	if Engine.get_physics_frames() % 3 != 0: return
	for r in racers:
		_track(r)
		if r.time < 0.0 and r.p >= n: r.time = maxf(0.0, clock - (r.p - n) * 2.0 / maxf(r.car.speed, 1.0))
	if state == RUN: _you(dt * 3.0)

func _you(dt: float) -> void:
	var i := floori(you.p / STEP)
	if i >= _log.size():
		while _log.size() <= i: _log.append(snappedf(clock, 0.01))
		delta = clock - _best_log[i] if i < _best_log.size() and i > 0 else delta
	var j := posmod(floori(you.p), n); var ahead := Vector3(_right[j].z, 0, -_right[j].x); _wrong = _wrong + dt if ahead.dot(-car.global_transform.basis.z) < -0.3 and car.speed > 1.5 else 0.0
	warning = "Off the trail. Press R to go back to it." if you.off else "Wrong way" if _wrong > 1.2 else ""
	if you.time < 0.0: return
	state = DONE; warning = ""; car.ai = true; you.driver.active = true; sound.chime()
	if versus: var p := place(); best_place = p if best_place == 0 else mini(best_place, p)
	if best < 0.0 or you.time < best: new_best = true; best = you.time; _best_log = _log.duplicate()
	_store(); finished.emit()

func _store() -> void:
	if not saving: return
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({"best": best, "log": _best_log, "place": best_place}))

# ---------------- the start line ----------------
func _gate() -> void:
	var a := world.road_point(LINE); var d := world.road_point(LINE + 2) - world.road_point(LINE - 2); d.y = 0; var g := Node3D.new(); g.name = "StartLine"; add_child(g)
	g.transform = Transform3D(Basis.looking_at(d.normalized()), a); var wood := explore._mat(Color(.155, .105, .068)); var cloth := explore._mat(Color(0.70, 0.50, 0.04)); var tops: Array[Vector3] = []
	var img := Image.create(8, 2, false, Image.FORMAT_RGB8)
	for i in 16: img.set_pixel(i % 8, i / 8, Color(.85, .84, .80) if (i % 8 + i / 8) % 2 == 0 else Color(.03, .03, .03))
	var check := explore._mat(Color.WHITE); check.albedo_texture = ImageTexture.create_from_image(img); check.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	for s in [-1.0, 1.0]:
		var w: Vector3 = g.transform * Vector3(s * GATE, 0, 0); var y := world.height(w.x, w.z) - a.y; explore._cyl(g, .09, .07, 5.6, wood, Vector3(s * GATE, y + 2.3, 0), Vector3.ZERO, 10, true); tops.append(Vector3(s * GATE, y + 5.0, 0))
	var mid := (tops[0] + tops[1]) / 2.0; var tilt := atan2(tops[1].y - tops[0].y, GATE * 2.0); explore._box(g, Vector3(GATE * 2.0 - .2, .74, .04), cloth, mid - Vector3(0, .48, 0), Vector3(0, 0, tilt)); explore._box(g, Vector3(GATE * 2.0 + .2, .07, .07), wood, mid, Vector3(0, 0, tilt))
	for s in [-1.0, 1.0]:
		var strip := QuadMesh.new(); strip.size = Vector2(GATE * 2.0 - .2, .22); explore._put(g, strip, _tiled(check, Vector3(12, .5, 1)), mid + Vector3(0, -.96, s * .025), Vector3(0, 0 if s > 0 else PI, tilt * s))
		var l := Label3D.new(); l.text = "4x4 TRAILS"; l.font_size = 96; l.pixel_size = 0.0056; l.outline_size = 0; l.modulate = Color(.05, .04, .03); l.double_sided = false; l.position = mid + Vector3(0, -.48, s * .03); l.rotation = Vector3(0, 0 if s > 0 else PI, tilt * s); g.add_child(l)
		explore._flagline(g, tops[0 if s < 0 else 1], tops[0 if s < 0 else 1] + Vector3(s * 7.0, -4.4, 2.0))
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)                      # a checked line that follows the ground
	for i in 12:
		var v: Array[Vector3] = []
		for c in [[0, 0], [1, 0], [1, 1], [0, 1]]: var q: Vector3 = g.transform * Vector3(-3.0 + (i + c[0]) * .5, 0, .5 - c[1]); v.append(Vector3(-3.0 + (i + c[0]) * .5, world.height(q.x, q.z) - a.y + .035, .5 - c[1]))
		for c in [0, 3, 2, 0, 2, 1]: st.set_normal(Vector3.UP); st.set_uv(Vector2((i + (1 if c in [1, 2] else 0)) / 4.0 * .5, 1.0 if c > 1 else 0.0)); st.add_vertex(v[c])
	var m := explore._put(g, st.commit(), check, Vector3.ZERO); m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _tiled(m: StandardMaterial3D, s: Vector3) -> StandardMaterial3D: var o := m.duplicate() as StandardMaterial3D; o.uv1_scale = s; return o
