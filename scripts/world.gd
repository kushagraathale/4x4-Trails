class_name World extends Node3D
## Terrain, horizon, plants and rocks. Heights live on a half-metre grid shared by the renderer and physics.

const G := 2049
const LAKES := [0.0, -14.7, -11.9]          # water level of each lake
const CHUNK := 64.0
var heights: PackedFloat32Array
var mask: PackedByteArray
var road: PackedFloat32Array            # x, y, z, distance per point, 2 m apart
var road_n: int
var lakes: PackedByteArray
var clear_spots: Array[Vector3] = []     # x, z, radius kept free of trees and boulders
var height_tex: ImageTexture
var mask_tex: ImageTexture
var detail: Texture2D
var _chunks: Array[MeshInstance3D] = []
var _lods: Array[ArrayMesh] = []
var _grass: Array[MultiMeshInstance3D] = []
var _grass_mat: ShaderMaterial
var _sets: Array[ScatterSet] = []
var _timer := 0.0
const TILE := 11.0
const TILES := 9

static var lite := RenderingServer.get_current_rendering_method() == "gl_compatibility"      # the browser version: simpler graphics and the light files in assets/web
const SKY_RANGE := 2.0
const SIZES := {"height": 16793604, "lakes": 1050625, "outer": 264196, "road": 22112, "far_h": 308000, "trees": 62400, "boulders": 36000, "stones": 664440}

static func _bytes(p: String) -> PackedByteArray:
	var n := p.get_basename(); var b := FileAccess.get_file_as_bytes("res://assets/web/%s.dat" % n if lite else "res://assets/world/" + p)
	if b.is_empty(): push_error("missing " + p)
	if not lite: return b
	if n == "mask": var i := Image.new(); i.load_webp_from_buffer(b); i.convert(Image.FORMAT_RGBA8); return i.get_data()
	return b.decompress(SIZES[n], FileAccess.COMPRESSION_ZSTD)

static var _made := {}
static func tex(p: String) -> Texture2D:
	if not lite: return load("res://assets/" + p)
	if not _made.has(p): var i := Image.new(); i.load_webp_from_buffer(FileAccess.get_file_as_bytes("res://assets/web/%s.dat" % p.get_file().get_basename())); i.generate_mipmaps(); _made[p] = ImageTexture.create_from_image(i)
	return _made[p]

func build() -> void:
	heights = _bytes("height.bin").to_float32_array(); mask = _bytes("mask.bin")
	road = _bytes("road.bin").to_float32_array(); road_n = road.size() / 4
	lakes = _bytes("lakes.bin")
	height_tex = ImageTexture.create_from_image(Image.create_from_data(G, G, false, Image.FORMAT_RF, heights.to_byte_array()))
	var mi := Image.create_from_data(G, G, false, Image.FORMAT_RGBA8, mask); mi.generate_mipmaps(); mask_tex = ImageTexture.create_from_image(mi)
	var ni: Image
	if lite: ni = Image.create_from_data(G, G, false, Image.FORMAT_RF, heights.to_byte_array()); ni.bump_map_to_normal_map(2.0)      # work the slopes out here instead of downloading them
	else: ni = Image.create_from_data(G, G, false, Image.FORMAT_RG8, _bytes("normal.bin"))
	ni.generate_mipmaps()
	detail = tex("world/detail.png")
	var mat := ShaderMaterial.new(); mat.shader = load("res://shaders/terrain.gdshader")
	mat.set_shader_parameter("turned", lite); mat.set_shader_parameter("height_tex", height_tex); mat.set_shader_parameter("mask_tex", mask_tex); mat.set_shader_parameter("normal_tex", ImageTexture.create_from_image(ni))
	mat.set_shader_parameter("detail", detail); mat.set_shader_parameter("detail_n", tex("world/detail_n.png"))
	var t := Time.get_ticks_msec()
	for step in [_terrain.bind(mat), _outer.bind(mat), _collision, _far, _water, _nature, _build_grass]:
		step.call(); var n := Time.get_ticks_msec()
		if OS.get_cmdline_user_args().size() > 0: print("  load ", (step as Callable).get_method(), " ", n - t, " ms")
		t = n

func height(x: float, z: float) -> float:
	var u := clampf((x + 512.0) * 2.0, 0.0, 2047.0); var v := clampf((z + 512.0) * 2.0, 0.0, 2047.0)
	var i := int(u); var j := int(v); u -= i; v -= j; var k := j * G + i
	return lerpf(lerpf(heights[k], heights[k + 1], u), lerpf(heights[k + G], heights[k + G + 1], u), v)

func lake_at(x: float, z: float) -> int:
	return lakes[clampi(int(z + 512.5), 0, 1024) * 1025 + clampi(int(x + 512.5), 0, 1024)]

## how deep the water is above the ground here, 0 on dry land
func water_depth(p: Vector3) -> float:
	var l := lake_at(p.x, p.z)
	return maxf(0.0, LAKES[l] - p.y) if l > 0 else 0.0

func _keep(d: PackedFloat32Array) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	for i in d.size() / 6:
		var k := i * 6; var ok := true; var l := lake_at(d[k], d[k + 2])
		if l > 0 and height(d[k], d[k + 2]) < LAKES[l] + 0.35: continue
		for c in clear_spots:
			if Vector2(d[k] - c.x, d[k + 2] - c.y).length_squared() < c.z * c.z: ok = false; break
		if ok: o.append_array(d.slice(k, k + 6))
	return o

func _water() -> void:
	var mt := ShaderMaterial.new(); mt.shader = load("res://shaders/water.gdshader"); mt.set_shader_parameter("detail_n", tex("world/detail_n.png"))
	for l in [1, 2]:
		var v := PackedVector3Array()
		for j in 1024:
			var i := 0
			while i < 1024:
				if lakes[j * 1025 + i] != l: i += 1; continue
				var a := i
				while i < 1024 and lakes[j * 1025 + i] == l: i += 1
				var x0 := a - 512.5; var x1 := i - 512.5; var z0 := j - 512.5; var z1 := j - 511.5
				for p in [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)]: v.append(p)
		var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = v; var nn := PackedVector3Array(); nn.resize(v.size()); nn.fill(Vector3.UP); arr[Mesh.ARRAY_NORMAL] = nn
		var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); var o := MeshInstance3D.new(); o.mesh = m; o.material_override = mt; o.position.y = LAKES[l]; o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(o)

## 1 on the dirt road, 0 off it
func road_amount(x: float, z: float) -> float:
	var i := clampi(int((x + 512.0) * 2.0), 0, G - 1); var j := clampi(int((z + 512.0) * 2.0), 0, G - 1)
	return mask[(j * G + i) * 4] / 255.0

func road_point(i: int) -> Vector3:
	i = posmod(i, road_n) * 4
	return Vector3(road[i], road[i + 1], road[i + 2])

func nearest_road(p: Vector3) -> int:
	var best := 0; var bd := INF
	for i in road_n:
		var d := Vector2(road[i * 4] - p.x, road[i * 4 + 2] - p.z).length_squared()
		if d < bd: bd = d; best = i
	return best

func _grid(cells: int) -> ArrayMesh:              # square patch with a skirt that hides cracks between detail levels
	var v := PackedVector3Array(); var ix := PackedInt32Array(); var w := cells + 3; var s := CHUNK / cells
	for j in w:
		for i in w:
			var a := clampi(i - 1, 0, cells); var b := clampi(j - 1, 0, cells)
			var edge := i == 0 or j == 0 or i == w - 1 or j == w - 1
			v.append(Vector3(a * s, -2.5 if edge else 0.0, b * s))
	for j in w - 1:
		for i in w - 1:
			var k := j * w + i; ix.append_array([k, k + 1, k + w + 1, k, k + w + 1, k + w])
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_INDEX] = ix
	var nn := PackedVector3Array(); nn.resize(v.size()); nn.fill(Vector3.UP); arr[Mesh.ARRAY_NORMAL] = nn
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); return m

func _terrain(mat: Material) -> void:
	for c in [128, 64, 32, 16]: _lods.append(_grid(c))
	for j in 16:
		for i in 16:
			var lo := INF; var hi := -INF
			for b in range(0, 129, 8):
				for a in range(0, 129, 8):
					var h := heights[(j * 128 + b) * G + i * 128 + a]; lo = minf(lo, h); hi = maxf(hi, h)
			var m := MeshInstance3D.new(); m.mesh = _lods[3]; m.material_override = mat; m.position = Vector3(i * CHUNK - 512.0, 0, j * CHUNK - 512.0)
			m.custom_aabb = AABB(Vector3(0, lo - 4.0, 0), Vector3(CHUNK, hi - lo + 8.0, CHUNK)); m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			add_child(m); _chunks.append(m)

func _outer(mat: ShaderMaterial) -> void:         # coarse hills from the playable edge out to 2.5 km
	var o := _bytes("outer.bin").to_float32_array(); var n := 257; var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in n:
		for i in n:
			var x := (i - 128) * 20.0; var z := (j - 128) * 20.0; var inside := absf(x) < 505.0 and absf(z) < 505.0
			st.add_vertex(Vector3(x, o[j * n + i] - (9.0 if inside else 0.6 if absf(x) < 545.0 and absf(z) < 545.0 else 0.0), z))
	for j in n - 1:
		for i in n - 1:
			if absi(i * 2 - 255) < 48 and absi(j * 2 - 255) < 48: continue
			var k := j * n + i
			for q in [k, k + 1, k + n + 1, k, k + n + 1, k + n]: st.add_index(q)
	st.generate_normals(); var m := MeshInstance3D.new(); m.mesh = st.commit()
	var mt: ShaderMaterial = mat.duplicate(); mt.set_shader_parameter("outer", true); m.material_override = mt; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(m)

func _collision() -> void:
	var b := StaticBody3D.new(); b.name = "Ground"; var s := CollisionShape3D.new(); var h := HeightMapShape3D.new()
	var d := PackedFloat32Array(); d.resize(heights.size())
	for i in d.size(): d[i] = heights[i] * 2.0    # the half-metre grid is a uniform 0.5 scale
	h.map_width = G; h.map_depth = G; h.map_data = d; s.shape = h; s.scale = Vector3(0.5, 0.5, 0.5); b.add_child(s); add_child(b)

func _far() -> void:
	var nx := 350; var ny := 220; var h := _bytes("far_h.bin").to_float32_array(); var v := PackedVector3Array(); var uv := PackedVector2Array(); var ix := PackedInt32Array()
	for j in ny:
		for i in nx: v.append(Vector3(-10000.0 + i * 57.6, h[j * nx + i], 13000.0 - j * 57.6)); uv.append(Vector2((i * 4 + 0.5) / 1400.0, 1.0 - (j * 4 + 0.5) / 880.0))
	for j in ny - 1:
		for i in nx - 1: var k := j * nx + i; ix.append_array([k, k + nx, k + nx + 1, k, k + nx + 1, k + 1])
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_INDEX] = ix
	var nn := PackedVector3Array(); nn.resize(v.size()); nn.fill(Vector3.UP); a[Mesh.ARRAY_NORMAL] = nn
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mt := ShaderMaterial.new(); mt.shader = load("res://shaders/far.gdshader"); mt.set_shader_parameter("color_tex", tex("world/far_color.png")); mt.set_shader_parameter("normal_tex", tex("world/far_normal.png"))
	for k in 3:
		var o := MeshInstance3D.new(); o.mesh = m; o.material_override = mt; o.rotation.y = k * TAU / 3.0; o.position.y = -8.0 * k; o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(o)

## Many objects drawn cheaply: everything in a light version, with the nearest few swapped to a detailed one.
class ScatterSet:
	var xf: Array[Transform3D] = []
	var cells := {}
	var near_mm: MultiMesh
	var far_mm: MultiMesh
	var reach: float
	var shown := PackedInt32Array()
	const C := 24.0
	func _init(n: Node3D, data: PackedFloat32Array, type: int, near: Mesh, near_mat: Material, far: Mesh, far_mat: Material, r: float, cap: int, squash := 1.0) -> void:
		reach = r
		for i in data.size() / 6:
			var k := i * 6
			if int(data[k + 5]) != type: continue
			var s := data[k + 4]; var b := Basis(Vector3.UP, data[k + 3]).scaled(Vector3(s, s * squash, s))
			var id := xf.size(); xf.append(Transform3D(b, Vector3(data[k], data[k + 1], data[k + 2])))
			var key := Vector2i(floori(data[k] / C), floori(data[k + 2] / C))
			if not cells.has(key): cells[key] = PackedInt32Array()
			cells[key].append(id)
		near_mm = _mm(n, near, near_mat, cap, far != null); near_mm.visible_instance_count = 0
		if far:
			far_mm = _mm(n, far, far_mat, xf.size())
			for i in xf.size(): far_mm.set_instance_transform(i, xf[i])
	func _mm(n: Node3D, m: Mesh, mat: Material, count: int, shadow := true) -> MultiMesh:
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = m; mm.instance_count = count
		var i := MultiMeshInstance3D.new(); i.multimesh = mm; i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; i.custom_aabb = AABB(Vector3(-600, -200, -600), Vector3(1200, 500, 1200)); i.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		if mat: i.material_override = mat
		n.add_child(i); return mm
	func update(p: Vector3) -> void:
		if far_mm:
			for id in shown: far_mm.set_instance_transform(id, xf[id])
		shown.clear(); var c := Vector2i(floori(p.x / C), floori(p.z / C)); var w := ceili(reach / C); var r2 := reach * reach
		for j in range(-w, w + 1):
			for i in range(-w, w + 1):
				for id in cells.get(c + Vector2i(i, j), PackedInt32Array()):
					if xf[id].origin.distance_squared_to(p) < r2 and shown.size() < near_mm.instance_count:
						near_mm.set_instance_transform(shown.size(), xf[id]); shown.append(id)
						if far_mm: far_mm.set_instance_transform(id, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), xf[id].origin))
		near_mm.visible_instance_count = shown.size()

static func find_mesh(root: Node, prefix: String) -> Mesh:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		if n.name.begins_with(prefix): return (n as MeshInstance3D).mesh
	push_error("mesh not found: " + prefix); return null

static func pine_mesh(lib: Node, k: int) -> Mesh:
	var m := find_mesh(lib, "PineNear_%d" % k); var b := ShaderMaterial.new(); b.shader = load("res://shaders/branch.gdshader"); b.set_shader_parameter("tex", tex("world/branch.png"))
	var t := StandardMaterial3D.new(); t.albedo_color = Color(0.115, 0.085, 0.062).linear_to_srgb(); t.roughness = 0.95; t.resource_name = "G_Bark"
	for i in m.get_surface_count(): m.surface_set_material(i, t if m.surface_get_material(i).resource_name == "G_Bark" else b)
	return m

func _card(k: int) -> ArrayMesh:                  # three crossed pictures of a tree
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var ht: float = [14.3, 11.3, 16.3][k]; var s := ht / 16.0; var hw := 4.0 * s
	for q in 3:
		var d := Vector3(cos(q * PI / 3), 0, sin(q * PI / 3)); var base := st.get_meta("n", 0) as int
		for c in [[-1, 0], [1, 0], [1, 1], [-1, 1]]:
			st.set_uv(Vector2((k + 0.5 + c[0] * 0.5) / 3.0, 1.0 - c[1])); st.set_normal((d * c[0] * 0.8 + Vector3(0, 0.45 + 0.4 * c[1], 0)).normalized()); st.add_vertex(d * c[0] * hw + Vector3(0, (-0.1 + 16.0 * c[1]) * s, 0))
		for i in [0, 1, 2, 0, 2, 3]: st.add_index(base + i)
		st.set_meta("n", base + 4)
	return st.commit()

func _nature() -> void:
	var lib: Node = (load("res://assets/world/nature.glb") as PackedScene).instantiate()
	var rock := ShaderMaterial.new(); rock.shader = load("res://shaders/rock.gdshader"); rock.set_shader_parameter("detail", detail)
	var card := StandardMaterial3D.new(); card.albedo_texture = tex("world/pine_cards.png"); card.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR; card.alpha_scissor_threshold = 0.42; card.cull_mode = BaseMaterial3D.CULL_DISABLED
	card.albedo_color = Color(0.92, 0.90, 0.80); card.roughness = 1.0; card.metallic_specular = 0.1; card.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP; card.backlight_enabled = true; card.backlight = Color(0.03, 0.04, 0.015)
	var trees := _keep(_bytes("trees.bin").to_float32_array()); var big := _keep(_bytes("boulders.bin").to_float32_array()); var small := _bytes("stones.bin").to_float32_array()
	for k in 3: _sets.append(ScatterSet.new(self, trees, k, pine_mesh(lib, k), null, _card(k), card, 62.0, 110))
	for k in 7:
		_sets.append(ScatterSet.new(self, big, k, find_mesh(lib, "Boulder_%d" % k), rock, find_mesh(lib, "Stone_%d" % k), rock, 55.0, 80))
		_sets.append(ScatterSet.new(self, small, k, find_mesh(lib, "Stone_%d" % k), rock, null, null, 42.0, 400))
	_solid(trees, big, lib)
	_grass_mat = ShaderMaterial.new(); _grass_mat.shader = load("res://shaders/grass.gdshader"); _grass_mat.set_shader_parameter("height_tex", height_tex); _grass_mat.set_shader_parameter("mask_tex", mask_tex)
	set_meta("tufts", [find_mesh(lib, "Tuft_0"), find_mesh(lib, "Tuft_1"), find_mesh(lib, "Tuft_2")]); lib.free()

func _solid(trees: PackedFloat32Array, big: PackedFloat32Array, lib: Node) -> void:    # trunks and boulders you can hit
	var trunk := {}; var hull := {}; var bodies := {}
	var body := func(x: float, z: float) -> StaticBody3D:
		var key := Vector2i(floori(x / 64.0), floori(z / 64.0))
		if not bodies.has(key): var b := StaticBody3D.new(); b.add_to_group("solid"); add_child(b); bodies[key] = b
		return bodies[key]
	for i in trees.size() / 6:
		var k := i * 6; var q := snappedf(trees[k + 4], 0.2)
		if not trunk.has(q): var c := CylinderShape3D.new(); c.radius = 0.2 * q; c.height = 5.0; trunk[q] = c
		var s := CollisionShape3D.new(); s.shape = trunk[q]; s.position = Vector3(trees[k], trees[k + 1] + 2.3, trees[k + 2]); body.call(trees[k], trees[k + 2]).add_child(s)
	for i in big.size() / 6:
		var k := i * 6; var q := maxf(snappedf(big[k + 4], 0.15), 0.15); var t := int(big[k + 5]); var key := Vector2(t, q)
		if not hull.has(key):
			var pts := PackedVector3Array()
			for p in find_mesh(lib, "Stone_%d" % t).get_faces(): pts.append(p * q)
			var c := ConvexPolygonShape3D.new(); c.points = pts; hull[key] = c
		var s := CollisionShape3D.new(); s.shape = hull[key]; s.transform = Transform3D(Basis(Vector3.UP, big[k + 3]), Vector3(big[k], big[k + 1], big[k + 2])); body.call(big[k], big[k + 2]).add_child(s)

func _build_grass() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 7; var pats: Array[MultiMesh] = []; var tufts: Array = get_meta("tufts")
	for p in 6:
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = tufts[p % 3]; mm.instance_count = 330
		for i in mm.instance_count: mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(rng.randf() * TILE, 0, rng.randf() * TILE)))
		pats.append(mm)
	for i in TILES * TILES:
		var g := MultiMeshInstance3D.new(); g.multimesh = pats[i % 6]; g.material_override = _grass_mat; g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; g.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(g); _grass.append(g)

func follow(cam: Vector3, car: Vector3, dt: float, force := false) -> void:
	_grass_mat.set_shader_parameter("car_pos", car)
	var c := Vector2i(floori(cam.x / TILE), floori(cam.z / TILE)); var h := TILES / 2
	for j in range(c.y - h, c.y + h + 1):
		for i in range(c.x - h, c.x + h + 1):
			var g := _grass[posmod(j, TILES) * TILES + posmod(i, TILES)]; var p := Vector3(i * TILE, 0, j * TILE)
			if g.position != p or force:
				var y := height(p.x + TILE * 0.5, p.z + TILE * 0.5); g.position = p; g.custom_aabb = AABB(Vector3(-0.5, y - 9.0, -0.5), Vector3(TILE + 1.0, 18.0, TILE + 1.0))
	_timer -= dt
	if _timer > 0.0 and not force: return
	_timer = 0.25
	for m in _chunks:
		var d := Vector2(clampf(cam.x, m.position.x, m.position.x + CHUNK) - cam.x, clampf(cam.z, m.position.z, m.position.z + CHUNK) - cam.z).length()
		var want := _lods[0 if d < 20.0 else 1 if d < 80.0 else 2 if d < 200.0 else 3]
		if m.mesh != want: m.mesh = want
	for s in _sets: s.update(cam)
