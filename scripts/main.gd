extends Node3D
## Explore the mountains in a Jimny: drive anywhere, find every place, fill in the map.

const VIEWS := ["Chase", "Far chase", "Bonnet", "Driver"]
const START := 580                         # a level stretch of trail
var world: World
var car: Jimny
var cam: Camera3D
var hud: Hud
var explore: Explore
var race: Race
var view := 0
var _dir := Vector3.FORWARD
var _orbit := Vector2.ZERO
var _orbit_t := 0.0
var _rolled := 0.0
var _level := 0                           # 0 sharpest, 2 fastest
var _age := 0.0
var _slow := 0.0
var _fine := 0.0
var _retry := 30.0
var _fixed := false                       # test shots place the camera themselves

func _action(n: String, keys: Array, pad: Array = [], axis := -1, sgn := 1.0) -> void:
	InputMap.add_action(n, 0.15)
	for k in keys: var e := InputEventKey.new(); e.physical_keycode = k; InputMap.action_add_event(n, e)
	for b in pad: var e := InputEventJoypadButton.new(); e.button_index = b; InputMap.action_add_event(n, e)
	if axis >= 0: var e := InputEventJoypadMotion.new(); e.axis = axis; e.axis_value = sgn; InputMap.action_add_event(n, e)

func _ready() -> void:
	var t := Time.get_ticks_msec()
	_action("gas", [KEY_W, KEY_UP], [], JOY_AXIS_TRIGGER_RIGHT); _action("brake", [KEY_S, KEY_DOWN], [], JOY_AXIS_TRIGGER_LEFT); _action("left", [KEY_A, KEY_LEFT], [], JOY_AXIS_LEFT_X, -1.0); _action("right", [KEY_D, KEY_RIGHT], [], JOY_AXIS_LEFT_X, 1.0)
	_action("handbrake", [KEY_SPACE], [JOY_BUTTON_A]); _action("camera", [KEY_C], [JOY_BUTTON_Y]); _action("transfer", [KEY_T], [JOY_BUTTON_X]); _action("lights", [KEY_L], [JOY_BUTTON_DPAD_UP]); _action("reset", [KEY_R], [JOY_BUTTON_BACK]); _action("help", [KEY_H]); _action("fullscreen", [KEY_F, KEY_F11]); _action("map", [KEY_M, KEY_TAB], [JOY_BUTTON_START]); _action("race", [KEY_G], [JOY_BUTTON_B])
	get_viewport().size_changed.connect(_resolution); _resolution(); _sky()
	world = World.new(); world.name = "World"; add_child(world); explore = Explore.new(); explore.saving = OS.get_cmdline_user_args().is_empty()
	if not explore.saving: explore.save_path = "user://test_progress.json"
	for p in explore.places: world.clear_spots.append(Vector3(p.x, p.z, 13.0 if p.kind != "deodar" else 21.0))
	world.build()
	car = Jimny.new(); car.world = world; add_child(car); car.reset_to(world.road_point(START), world.road_point(START + 4))
	explore.world = world; explore.car = car; add_child(explore); explore.setup()
	var snd := CarSound.new(); snd.car = car; car.add_child(snd)
	race = Race.new(); race.world = world; race.car = car; race.explore = explore; race.sound = snd; race.saving = explore.saving; add_child(race); race.setup(); race.placed.connect(func() -> void: _dir = -car.global_transform.basis.z; _orbit = Vector2.ZERO; _camera(1.0))
	cam = Camera3D.new(); cam.fov = 62; cam.near = 0.08; cam.far = 24000; cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(cam); cam.make_current()
	var layer := CanvasLayer.new(); add_child(layer); hud = Hud.new(); hud.car = car; hud.explore = explore; explore.found.connect(hud.announce); explore.found.connect(func(_p: Dictionary) -> void: snd.chime()); hud.set_anchors_preset(Control.PRESET_FULL_RECT); hud.mouse_filter = Control.MOUSE_FILTER_IGNORE; layer.add_child(hud)
	hud.race = race; var menu := RaceMenu.new(); menu.race = race; add_child(menu); race.placed.connect(func() -> void: hud.show_help = 0.0; hud.big_map = false; hud._msg = 0.0)
	_dir = -car.global_transform.basis.z; _camera(1.0); world.follow(cam.global_position, car.global_position, 1.0, true)
	print("LOADED in %.1f s" % ((Time.get_ticks_msec() - t) / 1000.0))
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: var tester: Node = load("res://tests/tester.gd").new(); tester.set("main", self); tester.set("args", args); add_child(tester)

func _resolution() -> void:                              # draw the 3D at about 0.9 million pixels and let MetalFX sharpen it up
	var w := get_window(); var px := w.size; var n := float(px.x * px.y); var big := n > 2.4e6; var out := Vector2i(Vector2(px) * sqrt(2.0e6 / n)) if big else Vector2i.ZERO
	var mode := Window.CONTENT_SCALE_MODE_VIEWPORT if big else Window.CONTENT_SCALE_MODE_DISABLED      # Retina full screen: a 2 million pixel picture, with readable text
	if w.content_scale_size != out: w.content_scale_size = out
	if w.content_scale_mode != mode: w.content_scale_mode = mode
	w.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if World.lite else Viewport.SCALING_3D_MODE_METALFX_SPATIAL; w.scaling_3d_scale = clampf(sqrt(0.90e6 * [1.0, 0.80, 0.62][_level] / maxf(minf(n, 2.0e6) if big else n, 1.0)), 0.5, 1.0)

func _adapt(dt: float) -> void:                          # a Mac without a fan slows down as it warms up, so trade a little sharpness for smoothness
	var goal := DisplayServer.screen_get_refresh_rate(); goal = minf(60.0, goal if goal > 20.0 else 60.0) * 0.95; _age += dt
	if _age < 6.0 or not DisplayServer.window_can_draw(): return
	if Engine.get_frames_per_second() < goal: _slow += dt; _fine = 0.0
	else: _slow = 0.0; _fine += dt
	if _slow > 3.0 and _level < 2: _level += 1; _slow = 0.0; _retry = minf(_retry * 2.0, 600.0); _resolution()
	elif _fine > _retry and _level > 0: _level -= 1; _fine = 0.0; _resolution()

func _sky() -> void:
	var sun := DirectionalLight3D.new(); add_child(sun); sun.look_at_from_position(Vector3(0.8784, 0.2756, -0.3904) * 50.0, Vector3.ZERO)
	sun.light_color = Color(1, 0.77, 0.52); sun.light_energy = 3.3; sun.light_angular_distance = 0.0; sun.shadow_blur = 1.6; sun.shadow_enabled = true; sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS; sun.directional_shadow_max_distance = 130.0; sun.directional_shadow_split_1 = 0.06; sun.directional_shadow_split_2 = 0.18; sun.directional_shadow_split_3 = 0.45; sun.shadow_bias = 0.05; sun.shadow_normal_bias = 1.5; sun.directional_shadow_blend_splits = true
	var m := ShaderMaterial.new(); m.shader = load("res://shaders/sky.gdshader"); m.set_shader_parameter("pano", World.tex("world/sky.hdr")); m.set_shader_parameter("strength", World.SKY_RANGE if World.lite else 1.0)
	var sky := Sky.new(); sky.sky_material = m; sky.radiance_size = Sky.RADIANCE_SIZE_256; var e := Environment.new(); e.background_mode = Environment.BG_SKY; e.sky = sky; e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.tonemap_exposure = 0.98; e.ambient_light_sky_contribution = 1.0; e.ambient_light_energy = 0.72; e.ssao_enabled = true; e.ssao_radius = 0.7; e.ssao_intensity = 1.6
	e.fog_enabled = true; e.fog_light_color = Color(0.52, 0.62, 0.80); e.fog_light_energy = 0.75; e.fog_density = 0.00006; e.fog_aerial_perspective = 0.35; e.fog_sky_affect = 0.0; e.fog_sun_scatter = 0.15
	e.glow_enabled = true; e.glow_intensity = 0.22; e.glow_bloom = 0.0; e.glow_hdr_threshold = 1.6; e.adjustment_enabled = true; e.adjustment_contrast = 1.14; e.adjustment_saturation = 1.10
	if World.lite:                                        # browser: light settings matched by eye and by measurement to the desktop picture
		sun.light_color = Color(1, 0.67, 0.39); sun.light_energy = 1.7; e.ambient_light_energy = 1.6; e.tonemap_exposure = 1.0; e.ssao_enabled = false; e.glow_enabled = false; e.adjustment_enabled = false
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS; sun.directional_shadow_split_1 = 0.2; sun.directional_shadow_max_distance = 80.0; RenderingServer.directional_shadow_atlas_set_size(2048, true)
	var w := WorldEnvironment.new(); w.environment = e; add_child(w)

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("camera"): view = (view + 1) % VIEWS.size()
	elif e.is_action_pressed("lights"): car.set_lights(not car.lights)
	elif e.is_action_pressed("map"): hud.big_map = not hud.big_map
	elif e.is_action_pressed("help"): hud.show_help = 12.0
	elif e.is_action_pressed("transfer"):
		if not car.four_wd: car.four_wd = true
		elif not car.low_range: car.low_range = true
		else: car.low_range = false; car.four_wd = false
	elif e.is_action_pressed("reset"): to_trail()
	elif e.is_action_pressed("fullscreen"): DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT: _orbit += Vector2(-e.relative.x, e.relative.y) * 0.005; _orbit.y = clampf(_orbit.y, -0.3, 1.1); _orbit_t = 2.5

func to_trail() -> void:
	if race.state == Race.RUN: race.put_back(race.you)
	if race.on(): return
	var i := world.nearest_road(car.global_position); var d := world.road_point(i + 3) - world.road_point(i); var f := 1 if d.dot(-car.global_transform.basis.z) >= 0 else -1
	car.reset_to(world.road_point(i), world.road_point(i + 3 * f)); _dir = -car.global_transform.basis.z

func _camera(dt: float) -> void:
	var x := car.get_global_transform_interpolated() if car.is_inside_tree() else car.global_transform; var f := -x.basis.z; var sp := absf(car.speed)
	if view < 2:
		var flat_ := Vector3(f.x, 0, f.z).normalized(); var vel := Vector3(car.linear_velocity.x, 0, car.linear_velocity.z)
		if car.speed > 4.0: flat_ = (flat_ + vel.normalized() * 0.5).normalized()
		_dir = _dir.slerp(flat_, 1.0 - exp(-dt * 4.2)).normalized() if _dir.dot(flat_) > -0.99 else flat_
		_orbit_t -= dt
		if _orbit_t < 0.0: _orbit = _orbit.lerp(Vector2.ZERO, 1.0 - exp(-dt * 3.0))
		var dist := (5.6 if view == 0 else 9.5) + sp * 0.035; var pitch := (0.20 if view == 0 else 0.24) + _orbit.y; var d := _dir.rotated(Vector3.UP, _orbit.x)
		var look := x.origin + Vector3.UP * 1.15; var p := look - d * dist * cos(pitch) + Vector3.UP * dist * sin(pitch)
		for k in 6: var q := look.lerp(p, (k + 1) / 6.0); p.y = maxf(p.y, p.y + world.height(q.x, q.z) + 0.45 - q.y)          # stay above the hillside
		cam.look_at_from_position(p, look + d * 1.2); cam.fov = lerpf(cam.fov, 60.0 + sp * 0.35, 1.0 - exp(-dt * 3.0))
	else:
		var o := Vector3(0, 1.36, -0.55) if view == 2 else Vector3(0.36, 1.43, 0.13); cam.global_transform = Transform3D(x.basis, x * o).rotated_local(Vector3.RIGHT, -0.06); cam.fov = 68.0 if view == 2 else 74.0

func _process(dt: float) -> void:
	_adapt(dt)
	if not _fixed: _camera(dt)
	world.follow(cam.global_position, car.global_position, dt)
	var p := car.global_position
	_rolled = _rolled + dt if car.global_transform.basis.y.y < 0.35 and car.linear_velocity.length() < 1.5 else 0.0
	if _rolled > 2.0:                                     # back on its wheels, where it lies
		_rolled = 0.0; var f := -car.global_transform.basis.z; car.reset_to(Vector3(p.x, world.height(p.x, p.z) + 0.15, p.z), p + Vector3(f.x, 0, f.z) + Vector3(0.001, 0, 0)); hud.say("Back on four wheels", "Steep side slopes can roll it. Drive straight up or down.")
	if car.wading > 1.15: hud.say("Too deep", "Back to the trail."); to_trail()
	if absf(p.x) > 500 or absf(p.z) > 500 or p.y < world.height(p.x, p.z) - 4.0: to_trail()
