class_name Explore extends Node3D
## Places to find, what has been seen so far, and the map that fills in as you drive.

signal found(place: Dictionary)
const BASE_ALT := 3200                                   # metres above sea level at height 0
const REACH := 17.0
var save_path := "user://progress.json"
var world: World
var car: Jimny
var saving := true
var quiet := false                                       # during a race: the map still fills in, but places wait
var places: Array[Dictionary] = [
	{"name": "Cairn Top", "kind": "cairn", "x": 365.0, "z": -431.0, "view": true, "note": "The highest ground you can drive to."},
	{"name": "Raven Crag", "kind": "bench", "x": -249.0, "z": -431.0, "view": true, "note": "A seat at the edge, facing the valley."},
	{"name": "Prayer Flag Ridge", "kind": "flags", "x": -83.0, "z": -291.0, "view": true, "note": "Flags strung where the wind never stops."},
	{"name": "Windy Knoll", "kind": "bench", "x": 113.0, "z": 329.0, "view": true, "note": "A lookout just above the trail."},
	{"name": "Old Chorten", "kind": "chorten", "x": 57.0, "z": -83.0, "view": false, "note": "A whitewashed shrine in a quiet clearing."},
	{"name": "Broken Watchtower", "kind": "ruin", "x": 229.0, "z": -337.0, "view": true, "note": "Someone once guarded this pass."},
	{"name": "Shepherd's Hut", "kind": "hut", "x": -207.0, "z": 247.0, "view": false, "note": "Stone walls, a slate roof and a cold hearth."},
	{"name": "Grandfather Deodar", "kind": "deodar", "x": -177.0, "z": 419.0, "view": false, "note": "The oldest tree on the mountain."},
	{"name": "Boulder Garden", "kind": "stones", "x": 189.0, "z": 153.0, "view": false, "note": "A ring of giants left by the ice."},
	{"name": "Hidden Hollow", "kind": "camp", "x": 155.0, "z": 77.0, "view": false, "note": "A sheltered camp. The fire is still warm."},
	{"name": "West Lookout", "kind": "flags", "x": -373.0, "z": 299.0, "view": true, "note": "The whole snowy range, end to end."},
	{"name": "Lakeshore", "kind": "jetty", "x": -150.0, "z": -30.0, "view": false, "note": "Clear, deep and very cold."}]
const N := 128
var fog := PackedByteArray()
var fog_img: Image
var fog_tex: ImageTexture
var relief_tex: ImageTexture
var driven := 0.0
var _last := Vector3.ZERO
var _t := 0.0
var _save_t := 0.0
var _lib: Node
var _rock: ShaderMaterial
var _solid: StaticBody3D

func setup() -> void:
	fog.resize(N * N); _lib = (load("res://assets/world/nature.glb") as PackedScene).instantiate(); _rock = ShaderMaterial.new(); _rock.shader = load("res://shaders/rock.gdshader"); _rock.set_shader_parameter("detail", world.detail)
	_solid = StaticBody3D.new(); _solid.add_to_group("solid"); add_child(_solid)
	for p in places:
		p["done"] = false; p["hint"] = false
		if p.kind == "jetty": _shore(p)
		p["pos"] = Vector3(p.x, world.height(p.x, p.z), p.z); var n := Node3D.new(); n.name = p.name.validate_node_name(); add_child(n); n.position = p.pos; _build(p.kind, n)
	_lib.free(); _load(); _relief(); fog_img = Image.create_from_data(N, N, false, Image.FORMAT_L8, fog); fog_tex = ImageTexture.create_from_image(fog_img); _last = car.global_position; _reveal(_last, 75.0); _seen = seen()

func _shore(p: Dictionary) -> void:                      # walk from dry land to the water's edge
	var d := Vector2(-216 - p.x, -32 - p.z).normalized()
	for i in range(-60, 90): if world.height(p.x + d.x * i, p.z + d.y * i) < World.LAKES[1] + 1.2: p.x += d.x * (i - 3); p.z += d.y * (i - 3); return

func count() -> int: return places.reduce(func(a: int, p: Dictionary) -> int: return a + int(p.done), 0)
func seen() -> float:
	var s := 0
	for b in fog: s += int(b > 110)
	return float(s) / fog.size()
var _seen := 0.0
func seen_cached() -> float: return _seen
func altitude(y: float) -> int: return BASE_ALT + int(y)

func _reveal(p: Vector3, r: float) -> void:
	var c := Vector2(p.x + 512.0, p.z + 512.0) / 1024.0 * N - Vector2(0.5, 0.5); var rr := r / 1024.0 * N; var changed := false
	for j in range(maxi(0, floori(c.y - rr)), mini(N, ceili(c.y + rr) + 1)):
		for i in range(maxi(0, floori(c.x - rr)), mini(N, ceili(c.x + rr) + 1)):
			var v := int(255.0 * clampf((rr - Vector2(i, j).distance_to(c)) / (rr * 0.35), 0, 1))
			if v > fog[j * N + i]: fog[j * N + i] = v; changed = true
	if changed and fog_tex: _seen = seen()
	if changed: fog_img.set_data(N, N, false, Image.FORMAT_L8, fog); fog_tex.update(fog_img)

func _physics_process(dt: float) -> void:
	if car == null or fog_tex == null: return
	_t -= dt; _save_t += dt
	if _t > 0.0: return
	_t = 0.2; var p := car.global_position; var d := p.distance_to(_last); driven += d if d < 15.0 else 0.0; _last = p; _reveal(p, 75.0)
	for q in places if not quiet else ([] as Array[Dictionary]):
		var e := Vector2(q.x - p.x, q.z - p.z).length()
		if not q.hint and e < 150.0: q.hint = true
		if not q.done and e < REACH:
			q.done = true; q.hint = true; _reveal(p, 210.0 if q.view else 110.0)
			if q.view:                                           # a high place shows you where else to go
				for o in places: if Vector2(o.x - q.x, o.z - q.z).length() < 420.0: o.hint = true
			found.emit(q); _store()
	if _save_t > 20.0: _save_t = 0.0; _store()

func _store() -> void:
	if not saving: return
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({"done": places.filter(func(p: Dictionary) -> bool: return p.done).map(func(p: Dictionary) -> String: return p.name), "hint": places.filter(func(p: Dictionary) -> bool: return p.hint).map(func(p: Dictionary) -> String: return p.name), "driven": driven, "fog": Marshalls.raw_to_base64(fog.compress(FileAccess.COMPRESSION_ZSTD))}))

func _load() -> void:
	if not saving or not FileAccess.file_exists(save_path): return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not d is Dictionary: return
	for p in places: p.done = p.name in d.get("done", []); p.hint = p.name in d.get("hint", [])
	driven = d.get("driven", 0.0); var b := Marshalls.base64_to_raw(d.get("fog", "")).decompress(N * N, FileAccess.COMPRESSION_ZSTD)
	if b.size() == N * N: fog = b

func forget() -> void:
	fog.fill(0); driven = 0.0
	for p in places: p.done = false; p.hint = false
	_reveal(car.global_position, 75.0); fog_img.set_data(N, N, false, Image.FORMAT_L8, fog); fog_tex.update(fog_img); _store()

func _relief() -> void:                                  # hand-tinted relief map from the real heights
	var s := 512; var d := PackedByteArray(); d.resize(s * s * 3); var h := world.heights; var g := World.G
	for j in s:
		for i in s:
			var k := (j * 4 + 2) * g + i * 4 + 2; var z := h[k]; var sh := clampf(0.80 + (h[k - 2] - h[k + 2] + h[k - 2 * g] - h[k + 2 * g]) * 0.16, 0.35, 1.25); var t := clampf((z + 45.0) / 110.0, 0, 1)
			var c := Color(0.36, 0.42, 0.25).lerp(Color(0.80, 0.72, 0.55), t) * sh; var b := h[k] - floorf(h[k] / 10.0) * 10.0
			if b < 0.45: c = c * 0.82
			if world.lake_at(i * 2.0 - 511.0, j * 2.0 - 511.0) > 0 and z < World.LAKES[world.lake_at(i * 2.0 - 511.0, j * 2.0 - 511.0)]: c = Color(0.20, 0.38, 0.46)
			if world.mask[k * 4] > 110: c = Color(0.93, 0.84, 0.62)
			var o := (j * s + i) * 3; d[o] = int(clampf(c.r, 0, 1) * 255); d[o + 1] = int(clampf(c.g, 0, 1) * 255); d[o + 2] = int(clampf(c.b, 0, 1) * 255)
	relief_tex = ImageTexture.create_from_image(Image.create_from_data(s, s, false, Image.FORMAT_RGB8, d))

# ---------------- building the places ----------------
func _mat(c: Color, r := 0.9) -> StandardMaterial3D: var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = r; return m
func _put(n: Node3D, mesh: Mesh, mat: Material, p: Vector3, rot := Vector3.ZERO, sc := Vector3.ONE) -> MeshInstance3D:
	var m := MeshInstance3D.new(); m.mesh = mesh; m.material_override = mat; m.position = p; m.rotation = rot; m.scale = sc; n.add_child(m); return m
func _box(n: Node3D, size: Vector3, mat: Material, p: Vector3, rot := Vector3.ZERO, hard := false) -> void:
	var b := BoxMesh.new(); b.size = size; _put(n, b, mat, p, rot)
	if hard: var s := CollisionShape3D.new(); var c := BoxShape3D.new(); c.size = size; s.shape = c; s.transform = n.transform * Transform3D(Basis.from_euler(rot), p); _solid.add_child(s)
func _cyl(n: Node3D, r0: float, r1: float, h: float, mat: Material, p: Vector3, rot := Vector3.ZERO, seg := 12, hard := false) -> void:
	var c := CylinderMesh.new(); c.bottom_radius = r0; c.top_radius = r1; c.height = h; c.radial_segments = seg; _put(n, c, mat, p, rot)
	if hard: var s := CollisionShape3D.new(); var k := CylinderShape3D.new(); k.radius = maxf(r0, r1); k.height = h; s.shape = k; s.transform = n.transform * Transform3D(Basis.from_euler(rot), p); _solid.add_child(s)
func _stone(n: Node3D, k: int, p: Vector3, s: float, hard := false) -> void:
	_put(n, World.find_mesh(_lib, "Boulder_%d" % (k % 7)), _rock, p, Vector3(k * 1.7, k * 2.3, k * 0.9), Vector3(s, s * 0.8, s))
	if hard: var c := CollisionShape3D.new(); var b := SphereShape3D.new(); b.radius = s * 0.52; c.shape = b; c.position = n.position + p; _solid.add_child(c)
func _ground(n: Node3D, x: float, z: float) -> float: return world.height(n.position.x + x, n.position.z + z) - n.position.y

func _wall(n: Node3D, a: Vector2, b: Vector2, h: float, seed_: int, ragged := 0.0) -> void:       # dry-stone wall laid course by course
	var r := RandomNumberGenerator.new(); r.seed = seed_; var len_ := a.distance_to(b); var y := -0.5; var mesh := World.find_mesh(_lib, "Stone_1"); var xs: Array[Transform3D] = []
	while y < h:
		var u := r.randf() * 0.3
		while u < len_:
			var w := r.randf_range(0.34, 0.62); var top := h * (1.0 - ragged * absf(sin(u * 1.1 + seed_)))
			if y < top: var q := a.lerp(b, minf(1.0, u / len_)); xs.append(Transform3D(Basis.from_euler(Vector3(r.randf() * 0.3, atan2(-(b - a).y, (b - a).x) + r.randf_range(-.12, .12), r.randf() * 0.3)).scaled(Vector3(1, 1, 1)) * Basis.from_scale(Vector3(w, 0.27, 0.46)), Vector3(q.x, y, q.y)))
			u += w * 0.78
		y += 0.21
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = mesh; mm.instance_count = xs.size()
	for i in xs.size(): mm.set_instance_transform(i, xs[i])
	var m := MultiMeshInstance3D.new(); m.multimesh = mm; m.material_override = _rock; n.add_child(m); var c := CollisionShape3D.new(); var s := BoxShape3D.new(); s.size = Vector3(len_, h + 0.5, 0.45); c.shape = s
	c.transform = n.transform * Transform3D(Basis(Vector3.UP, atan2(-(b - a).y, (b - a).x)), Vector3((a.x + b.x) / 2, h / 2 - 0.25, (a.y + b.y) / 2)); _solid.add_child(c)

func _flagline(n: Node3D, a: Vector3, b: Vector3) -> void:
	var cols := [Color(.07, .16, .50), Color(.80, .80, .76), Color(.55, .03, .03), Color(.05, .30, .10), Color(.80, .56, .04)]; var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var k := int(a.distance_to(b) / 0.36); var at := func(t: float) -> Vector3: return a.lerp(b, t) - Vector3.UP * 4.0 * t * (1 - t) * a.distance_to(b) * 0.075
	for i in k:
		var p: Vector3 = at.call((i + 0.12) / k); var q: Vector3 = at.call((i + 0.88) / k); st.set_color(cols[i % 5]); st.set_normal((q - p).cross(Vector3.UP).normalized()); var dn := Vector3(sin(i * 1.3) * 0.08, -0.34, cos(i * 2.1) * 0.08)
		for v in [p, q, q + dn, p, q + dn, p + dn]: st.add_vertex(v)
		var p0: Vector3 = at.call(float(i) / k); var p1: Vector3 = at.call(float(i + 1) / k); st.set_color(Color(.1, .09, .08))
		for v in [p0, p1, p1 + Vector3(0, .012, 0), p0, p1 + Vector3(0, .012, 0), p0 + Vector3(0, .012, 0)]: st.add_vertex(v)
	var m := ShaderMaterial.new(); m.shader = load("res://shaders/plant.gdshader"); m.set_shader_parameter("sway", 0.22); m.set_shader_parameter("light_through", 0.8); _put(n, st.commit(), m, Vector3.ZERO)

func _build(kind: String, n: Node3D) -> void:
	var wood := _mat(Color(.155, .105, .068)); var pale := _mat(Color(.30, .225, .155)); var white := _mat(Color(.66, .63, .57), 0.95); var slate := _mat(Color(.095, .10, .112), 0.7); var gold := _mat(Color(.62, .40, .08), 0.35); gold.metallic = 0.8
	match kind:
		"cairn":
			for i in 40: var lv := i / 10; var a := i * 2.4 + lv; var r := (0.95 - lv * 0.24) * (0.55 + 0.45 * fposmod(i * 0.618, 1.0)); _stone(n, i, Vector3(cos(a) * r, 0.12 + lv * 0.36, sin(a) * r), 0.56 - lv * 0.06)
			_stone(n, 3, Vector3(0, 1.62, 0), 0.5); _cyl(n, 0.9, 0.5, 1.6, _rock, Vector3(0, .6, 0), Vector3.ZERO, 9, true); _cyl(n, .03, .03, 3.2, wood, Vector3(0, 2.2, 0))
			for k in 3: var a := k * TAU / 3 + .4; var e := Vector3(cos(a) * 6, 0, sin(a) * 6); e.y = _ground(n, e.x, e.z) + .25; _flagline(n, Vector3(0, 3.7, 0), e)
		"flags":
			var pts: Array[Vector3] = []
			for k in 4: var x := -9.0 + k * 6.0; var z := sin(k * 1.9) * 2.2 - 3.0; var y := _ground(n, x, z); _cyl(n, .05, .035, 4.6, wood, Vector3(x, y + 2.0, z), Vector3(0, 0, .03 * (k - 1.5)), 8, true); pts.append(Vector3(x, y + 4.15, z)); _stone(n, k, Vector3(x + .2, y + .1, z), .55); _stone(n, k + 3, Vector3(x - .2, y + .1, z + .2), .5)
			for k in 3: _flagline(n, pts[k], pts[k + 1]); _flagline(n, pts[k] - Vector3(0, .9, 0), pts[k + 1] - Vector3(0, .7, 0))
		"chorten":
			var y := 0.0
			for s in [[4.6, .9], [3.9, .4], [3.3, .4], [2.7, .4]]: _box(n, Vector3(s[0], s[1] + (.8 if y == 0.0 else 0.0), s[0]), white, Vector3(0, y + s[1] / 2 - (.4 if y == 0.0 else 0.0), 0), Vector3.ZERO, true); y += s[1]
			var dome := SphereMesh.new(); dome.radius = 1.12; dome.height = 2.2; _put(n, dome, white, Vector3(0, y + .75, 0)); _box(n, Vector3(.85, .55, .85), white, Vector3(0, y + 2.0, 0)); _box(n, Vector3(.5, .6, .1), _mat(Color(.35, .05, .03)), Vector3(0, y + .75, 1.08))
			for k in 9: _cyl(n, .34 - k * .030, .31 - k * .030, .13, gold, Vector3(0, y + 2.36 + k * .15, 0), Vector3.ZERO, 16)
			var b := SphereMesh.new(); b.radius = .13; b.height = .26; _put(n, b, gold, Vector3(0, y + 3.82, 0))
			for k in 4: var a := k * PI / 2 + PI / 4; var e := Vector3(cos(a) * 8, 0, sin(a) * 8); e.y = _ground(n, e.x, e.z) + 1.4; _cyl(n, .04, .03, 2.6, wood, e - Vector3(0, 1.1, 0), Vector3.ZERO, 8, true); _flagline(n, Vector3(0, y + 3.5, 0), e)
		"hut":
			var w := 3.1; var d := 2.2; var lo := 0.0
			for c in [[-w, -d], [w, -d], [w, d], [-w, d]]: lo = minf(lo, _ground(n, c[0], c[1]))
			_wall(n, Vector2(-w, -d), Vector2(w, -d), 2.1, 1); _wall(n, Vector2(-w, d), Vector2(-.55, d), 2.1, 2); _wall(n, Vector2(.55, d), Vector2(w, d), 2.1, 3); _wall(n, Vector2(-w, -d), Vector2(-w, d), 2.1, 4); _wall(n, Vector2(w, -d), Vector2(w, d), 2.1, 5); _box(n, Vector3(w * 2, 1.4, d * 2), _rock, Vector3(0, lo * .5 - .55, 0))
			_box(n, Vector3(1.1, .16, .5), wood, Vector3(0, 2.02, d)); _box(n, Vector3(.95, 1.85, .07), wood, Vector3(-.15, .95, d - .12), Vector3(0, .35, 0)); _box(n, Vector3(w * 2 + .2, .18, .2), wood, Vector3(0, 3.28, 0))
			for s in [-1, 1]: _box(n, Vector3(w * 2 + .8, .09, 2.95), slate, Vector3(0, 2.72, s * 1.32), Vector3(s * .46, 0, 0), true)
			for s in [-1, 1]: var pr := PrismMesh.new(); pr.size = Vector3(d * 2, 1.2, .3); _put(n, pr, _rock, Vector3(s * w, 2.62, 0), Vector3(0, PI / 2, 0))
			_wall(n, Vector2(5.2, -5), Vector2(5.2, 4), .8, 8, .5); _wall(n, Vector2(5.2, -5), Vector2(-4, -5.6), .8, 9, .5)
		"ruin":
			_wall(n, Vector2(-3, -3), Vector2(3, -3), 4.4, 11, .45); _wall(n, Vector2(-3, -3), Vector2(-3, 3), 3.4, 12, .6); _wall(n, Vector2(3, -3), Vector2(3, 1), 2.2, 13, .7); _wall(n, Vector2(-3, 3), Vector2(-.5, 3), 1.2, 14, .6)
			for k in 12: var a := k * 2.4; var r := 4.2 + fposmod(k * 1.7, 3.0); var x := cos(a) * r; var z := sin(a) * r; _stone(n, k, Vector3(x, _ground(n, x, z) + .1, z), .45 + fposmod(k * .37, .4), true)
		"bench":
			var y := _ground(n, 0, -4.0); _box(n, Vector3(1.9, .08, .42), pale, Vector3(0, y + .46, -4.0), Vector3.ZERO, true); _box(n, Vector3(1.9, .30, .05), pale, Vector3(0, y + .80, -3.78), Vector3(.18, 0, 0))
			for s in [-1, 1]: _box(n, Vector3(.10, 1.1, .40), wood, Vector3(s * .75, y, -4.0))
			y = _ground(n, 2.4, -3.6); _cyl(n, .06, .05, 2.9, wood, Vector3(2.4, y + 1.1, -3.6), Vector3.ZERO, 8, true)
			for k in 3: _box(n, Vector3(1.0, .18, .04), pale, Vector3(2.4 + (.35 if k % 2 == 0 else -.35), y + 2.3 - k * .27, -3.6), Vector3(0, .35 * (k - 1), 0))
		"deodar": _put(n, World.pine_mesh(_lib, 2), null, Vector3(0, -.3, 0), Vector3.ZERO, Vector3(3.0, 2.25, 3.0)); _cyl(n, .80, .62, 6.0, wood, Vector3(0, 2.4, 0), Vector3.ZERO, 14, true)
		"stones":
			for k in 9: var a := k * TAU / 9 + .2; var r := 9.0 + sin(k * 2.1); var x := cos(a) * r; var z := sin(a) * r; if k != 4: _stone(n, k, Vector3(x, _ground(n, x, z) + .7, z), 2.3 + sin(k * 1.3) * .8, true)
		"camp":
			var tx := -3.2; var tz := -2.2; var y := _ground(n, tx, tz); var tent := PrismMesh.new(); tent.size = Vector3(2.3, 1.55, 3.0); _put(n, tent, _mat(Color(.62, .20, .03), .8), Vector3(tx, y + .72, tz), Vector3(0, .5, 0)); _box(n, Vector3(1.6, 1.0, 2.4), _mat(Color(.5, .17, .03)), Vector3(tx, y + .4, tz), Vector3(0, .5, 0), true)
			y = _ground(n, 1, -2.5)
			for k in 9: var a := k * TAU / 9; _stone(n, k, Vector3(1 + cos(a) * .55, y + .06, -2.5 + sin(a) * .55), .24)
			var ember := _mat(Color(1, .32, .05)); ember.emission_enabled = true; ember.emission = Color(1, .30, .04); ember.emission_energy_multiplier = 5.0
			for k in 4: _cyl(n, .05, .05, .8, wood, Vector3(1, y + .22, -2.5), Vector3(1.1, k * PI / 2 + .3, 0), 7)
			_cyl(n, .25, .08, .28, ember, Vector3(1, y + .14, -2.5)); var l := OmniLight3D.new(); l.position = Vector3(1, y + .7, -2.5); l.light_color = Color(1, .55, .2); l.light_energy = 3.0; l.omni_range = 9.0; n.add_child(l); _smoke(n, Vector3(1, y + .4, -2.5))
			for k in 2: _cyl(n, .2, .2, 1.3, pale, Vector3(2.6 - k * 3.0, _ground(n, 2.6 - k * 3.0, -2.2 + k * 1.6) + .18, -2.2 + k * 1.6), Vector3(PI / 2, .4 + k, 0), 10, true)
		"jetty":
			var d := Vector2(-216 - n.position.x, -32 - n.position.z).normalized(); n.rotation.y = atan2(-d.x, -d.y); var top: float = World.LAKES[1] + .45 - n.position.y
			for k in 26: _box(n, Vector3(1.5, .06, .27), pale, Vector3(sin(k * 7.0) * .03, top + sin(k * 3.0) * .012, -1.0 - k * .31), Vector3(0, sin(k * 5.0) * .03, 0))
			for k in 5: for s in [-1, 1]: _cyl(n, .07, .06, 3.2, wood, Vector3(s * .68, top - 1.15, -1.4 - k * 1.9), Vector3(0, 0, s * .03), 8, true)

func _smoke(n: Node3D, p: Vector3) -> void:
	var g := GPUParticles3D.new(); g.amount = 26; g.lifetime = 5.0; g.position = p; g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; var q := QuadMesh.new(); q.size = Vector2(.8, .8); q.material = car.dust_material; g.draw_pass_1 = q
	var m := ParticleProcessMaterial.new(); m.direction = Vector3.UP; m.spread = 8; m.initial_velocity_min = .5; m.initial_velocity_max = .9; m.gravity = Vector3(.12, .12, 0); m.scale_min = .6; m.scale_max = 1.5; var r := Gradient.new(); r.offsets = [0.0, .2, 1.0]; r.colors = [Color(.7, .7, .72, 0), Color(.7, .7, .72, .16), Color(.75, .75, .78, 0)]; var t := GradientTexture1D.new(); t.gradient = r; m.color_ramp = t; g.process_material = m; n.add_child(g)
