extends Node
## Automated checks. godot --path . -- <out_dir> shots | drive [seconds] | park
var main: Node
var args: PackedStringArray
var car: Jimny
var world: World
var t := 0.0
var mode := ""
var stats := {"max_kmh": 0.0, "max_tilt": 0.0, "off": 0, "n": 0, "resets": 0, "air": 0, "dist": 0.0}
var last := Vector3.ZERO
var stuck := 0.0
var frames: Array[float] = []
var limit := 60.0
var idx := 0
var log_t := 0.0

func _ready() -> void:
	car = main.car; world = main.world; mode = args[1]; car.ai = true; last = car.global_position
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if args.size() > 2: limit = float(args[2])
	if "full" in args: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	if mode == "shots": _shots()
	elif mode == "park": _park()
	elif mode == "perf": _perf()
	elif mode == "strip": _strip()
	elif mode == "places": _places()
	elif mode == "reach": _reach()
	elif mode == "keys": _keys()
	elif mode == "hatch": _hatch()
	elif mode == "looks": _looks()
	elif mode == "hide": _hide()
	elif mode == "gltune": _gltune()
	elif mode == "laps": _laps()
	elif mode == "race": _race()
	elif mode == "rfps": _rfps()
	elif mode == "rkeys": _rkeys()
	elif mode == "rlooks": _rlooks()

func _shot(n: String) -> void:
	for i in 12: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args[0] + "/g_%s.png" % n); print("SHOT ", n)

func _place(i: int) -> void: car.reset_to(world.road_point(i), world.road_point(i + 4))

func _shots() -> void:
	main.hud.show_help = 0.0; main.hud.visible = false; main._fixed = true; car.brake = 1.0
	for s in [["front", 20, Vector3(-3.4, 1.5, -4.4), Vector3(0, .8, -.2)], ["side", 330, Vector3(-5.6, 1.3, .4), Vector3(0, .85, 0)], ["rear", 620, Vector3(3.0, 1.7, 5.2), Vector3(0, .9, 0)], ["vista", 60, Vector3(5.0, 3.2, 9.5), Vector3(-3.0, 1.0, -4.0)]]:
		_place(s[1])
		for i in 180: await get_tree().physics_frame
		var x: Transform3D = car.global_transform; var p: Vector3 = x * s[2]; p.y = maxf(p.y, world.height(p.x, p.z) + .6); main.cam.fov = 45.0; main.cam.look_at_from_position(p, x * s[3]); world.follow(p, x.origin, 1.0, true); await _shot(s[0])
	main._fixed = false; main.hud.visible = true; main.view = 0
	for v in 4: main.view = v; await _shot("cam%d" % v)
	get_tree().quit()

func _park() -> void:                                                  # does it sit still on the steepest bit of road?
	var best := 0; var bg := 0.0
	for i in world.road_n: var g := absf(world.road_point(i + 2).y - world.road_point(i - 2).y) / 8.0; if g > bg: bg = g; best = i
	_place(best); car.brake = 1.0
	for i in 360: await get_tree().physics_frame
	var p := car.global_position
	for i in 1200: await get_tree().physics_frame
	print("PARK slope %.0f%%, moved %.3f m in 10 s, squash " % [bg * 100, p.distance_to(car.global_position)], car.wheels.map(func(w: Jimny.Wheel) -> float: return snappedf(w.squash, .001)), " load ", car.wheels.map(func(w: Jimny.Wheel) -> int: return int(w.load_n)))
	get_tree().quit()

func _physics_process(dt: float) -> void:
	if mode != "drive": return
	t += dt; log_t += dt; var p := car.global_position; var sp := car.speed; idx = world.nearest_road(p) if idx == 0 or Engine.get_physics_frames() % 20 == 0 else idx
	var look := int(clampf(3.0 + absf(sp) * 0.35, 3.0, 10.0)); var l := car.to_local(world.road_point(idx + look)); car.steer = clampf(atan2(-l.x, -l.z) * 2.2, -1, 1)
	var bend := 0.0
	for k in range(2, 18, 3): var a := world.road_point(idx + k) - world.road_point(idx + k - 2); var b := world.road_point(idx + k + 2) - world.road_point(idx + k); bend = maxf(bend, Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)) if Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)) > 0 else -Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)))
	var want := clampf(sqrt(4.2 / maxf(bend / 4.0, 0.004)), 5.0, 22.0); car.throttle = clampf((want - sp) * 0.5, 0, 1); car.brake = clampf((sp - want - 1.0) * 0.25, 0, 0.8)
	var q := world.road_point(idx); stats.n += 1; stats.dist += p.distance_to(last); last = p; stats.max_kmh = maxf(stats.max_kmh, sp * 3.6); stats.max_tilt = maxf(stats.max_tilt, rad_to_deg(car.global_transform.basis.y.angle_to(Vector3.UP)))
	if Vector2(p.x - q.x, p.z - q.z).length() > 4.0: stats.off += 1
	if car.wheels.all(func(w: Jimny.Wheel) -> bool: return not w.grounded): stats.air += 1
	stuck = stuck + dt if absf(sp) < 0.5 and t > 3.0 else 0.0
	if stuck > 3.0 or car.global_transform.basis.y.y < 0.2: stats.resets += 1; stuck = 0.0; print("RESET at road ", idx, " tilt ", stats.max_tilt); main.to_trail()
	if log_t > 5.0: log_t = 0.0; print("t %3.0f road %4d/%d  %3.0f km/h gear %d rpm %4.0f steer %.2f thr %.2f slip %.2f" % [t, idx, world.road_n, sp * 3.6, car.gear - 1, car.rpm, car.steer, car.throttle, car.wheels[2].slip])
	if t > limit:
		frames.sort(); var n := frames.size(); print("DRIVE ", stats, "  off-road %.1f%%" % (100.0 * stats.off / stats.n)); print("resolution level at the end ", main._level); print("FPS median %.0f, slowest 1%% %.0f, frames %d, window %s" % [1.0 / frames[n / 2], 1.0 / frames[int(n * .99)], n, get_window().size], "  physics %.2f ms, scripts %.2f ms per frame" % [Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000, Performance.get_monitor(Performance.TIME_PROCESS) * 1000]); get_tree().quit()

func _process(dt: float) -> void:
	if mode == "drive" and t > 2.0: frames.append(dt)

func _cost(n: String) -> void:
	for i in 20: await get_tree().process_frame
	var a := Time.get_ticks_usec()
	for i in 90: await get_tree().process_frame
	var r := RenderingServer; print("PERF %-18s %.1f ms   draws %d  tris %dk" % [n, (Time.get_ticks_usec() - a) / 90000.0, r.get_rendering_info(r.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), r.get_rendering_info(r.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])

func _perf() -> void:
	car.brake = 1.0; _place(60); var e: Environment = main.find_children("*", "WorldEnvironment", true, false)[0].environment; var sun: DirectionalLight3D = main.find_children("*", "DirectionalLight3D", true, false)[0]; var v := get_viewport()
	for i in 200: await get_tree().process_frame
	await _cost("everything"); e.ssao_enabled = false; await _cost("no ssao"); e.ssao_enabled = true; e.glow_enabled = false; await _cost("no glow"); e.glow_enabled = true; sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS; await _cost("2 shadow splits"); sun.shadow_enabled = false; await _cost("no shadows"); sun.shadow_enabled = true; sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	v.msaa_3d = Viewport.MSAA_DISABLED; await _cost("no msaa"); v.msaa_3d = Viewport.MSAA_2X
	for g in world._grass: g.visible = false
	await _cost("no grass")
	for g in world._grass: g.visible = true
	for c in world._chunks: c.visible = false
	await _cost("no terrain")
	for c in world._chunks: c.visible = true
	for c in world.get_children(): if c is MultiMeshInstance3D and not c in world._grass: c.visible = false
	await _cost("no trees/rocks")
	for c in world.get_children(): if c is MultiMeshInstance3D: c.visible = true
	car.visible = false; await _cost("no car"); car.visible = true; v.scaling_3d_scale = 0.77; await _cost("77% resolution"); v.scaling_3d_scale = 1.0; world.process_mode = Node.PROCESS_MODE_DISABLED; get_tree().paused = false; await _cost("again"); get_tree().quit()

func _strip() -> void:                                                 # flat dirt, then ramps, far above the map
	var b := StaticBody3D.new(); var s := CollisionShape3D.new(); s.shape = WorldBoundaryShape3D.new(); b.add_child(s); b.position = Vector3(-60, 400, 0); add_child(b); main.set_process(false); var flat_ := func() -> void: car.reset_to(Vector3(-60, 400, 940), Vector3(-60, 400, 900))
	flat_.call(); car.throttle = 0
	for i in 240: await get_tree().physics_frame
	print("STRIP rest height ", snappedf(car.global_position.y - 400, .001)); car.throttle = 1.0; var t0 := 0.0; var marks := [20, 40, 60, 80, 100, 120]
	while t0 < 36.0:
		await get_tree().physics_frame; t0 += 1.0 / 120; if marks.size() > 0 and car.speed * 3.6 > marks[0]: print("STRIP 0-%d km/h %.1f s gear %d" % [marks.pop_front(), t0, car.gear - 1])
	print("STRIP speed after 36 s %.0f km/h gear %d rpm %.0f" % [car.speed * 3.6, car.gear - 1, car.rpm]); car.throttle = 0
	while car.speed * 3.6 > 80: car.brake = 0.5; await get_tree().physics_frame
	var p := car.global_position; car.brake = 1.0
	while car.speed > 0.1: await get_tree().physics_frame
	print("STRIP 80-0 km/h in %.0f m" % p.distance_to(car.global_position)); car.brake = 0.0
	for low in [false, true]:
		for deg in [20, 25, 30, 35, 40]:
			b.rotation = Vector3(deg_to_rad(deg), 0, 0); b.position = Vector3(-60, 400, 360); var up := Vector3(0, sin(deg_to_rad(deg)), -cos(deg_to_rad(deg))); car.low_range = low; car.reset_to(b.position, b.position + up); car.global_transform.basis = Basis.looking_at(up, Vector3(0, cos(deg_to_rad(deg)), sin(deg_to_rad(deg)))); car.throttle = 1.0; car.brake = 0
			for i in 600: await get_tree().physics_frame
			var d := (car.global_position - b.position).dot(up); print("STRIP ramp %d deg %s: %s (%.1f m in 5 s)" % [deg, "4L" if low else "4H", "climbs" if d > 3.0 else "fails", d])
			if d < 3.0: break
	b.rotation = Vector3.ZERO; car.low_range = false; flat_.call(); car.throttle = 1.0
	for i in 900: await get_tree().physics_frame
	print("STRIP swerve entry %.0f km/h" % (car.speed * 3.6)); car.throttle = 0.25; car.steer = 1.0; var mt := 0.0; var lo := INF; var hi := -INF
	for i in 960: await get_tree().physics_frame; mt = maxf(mt, rad_to_deg(car.global_transform.basis.y.angle_to(Vector3.UP)))
	print("STRIP full lock swerve: speed %.0f km/h, max lean %.1f deg, upright %s" % [car.speed * 3.6, mt, car.global_transform.basis.y.y > .9]); get_tree().quit()

func _places() -> void:                                                # a picture of each place with the car parked beside it
	main.hud.visible = false; main._fixed = true; car.brake = 1.0; var only := args[2].split(",") if args.size() > 2 else PackedStringArray()
	for q in main.explore.places:
		if only.size() > 0 and not q.kind in only: continue
		var best := Vector3.ZERO; var bs := INF                          # flattest parking spot 7-9 m away, then look from the sunny side
		for k in 24:
			var a := k * TAU / 24; var r := 8.5 if q.kind != "stones" else 3.0; var c := Vector3(q.x + cos(a) * r, 0, q.z + sin(a) * r); var e := absf(world.height(c.x + 1.5, c.z) - world.height(c.x - 1.5, c.z)) + absf(world.height(c.x, c.z + 1.5) - world.height(c.x, c.z - 1.5)) - 0.35 * cos(a - 0.6)
			if world.lake_at(c.x, c.z) > 0 and world.height(c.x, c.z) < World.LAKES[world.lake_at(c.x, c.z)] + .4: e += 9.0
			if e < bs: bs = e; best = c
		best.y = world.height(best.x, best.z); var side: Vector3 = (best - q.pos).cross(Vector3.UP).normalized(); car.reset_to(best, best + side)
		for i in 260: await get_tree().physics_frame
		var mid: Vector3 = (q.pos + car.global_position) * 0.5; var d := Vector3(0.70, 0, -0.1).normalized(); var eye := Vector3.ZERO; var es := -INF
		for k in 24: var a := k * TAU / 24; var c := mid + Vector3(cos(a), 0, sin(a)) * 15.0; c.y = maxf(world.height(c.x, c.z) + 1.7, mid.y + 1.6); var sc := d.dot(Vector3(cos(a), 0, sin(a))) - maxf(0.0, c.y - mid.y - 5.0) * .3 + 0.9 * absf(side.dot(Vector3(cos(a), 0, sin(a)))); if sc > es: es = sc; eye = c
		main.cam.fov = 48.0; main.cam.look_at_from_position(eye, mid + Vector3.UP * 1.5); world.follow(eye, car.global_position, 1.0, true); await _shot("place_" + q.kind + ("" if not q.name.begins_with("W") else "_w"))
	get_tree().quit()

func _reach() -> void:                                                 # plan a cross-country route to every place and drive it
	var g := AStarGrid2D.new(); g.region = Rect2i(0, 0, 256, 256); g.cell_size = Vector2(4, 4); g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES; g.update(); var at := func(i: int, j: int) -> Vector2: return Vector2(i * 4 - 510, j * 4 - 510)
	for j in 256:
		for i in 256:
			var c: Vector2 = at.call(i, j); var sl := 0.0
			for o in [Vector2(2, 0), Vector2(0, 2), Vector2(2, 2), Vector2(2, -2)]: sl = maxf(sl, absf(world.height(c.x + o.x, c.y + o.y) - world.height(c.x - o.x, c.y - o.y)) / (o.length() * 2.0))
			var wet: bool = world.lake_at(c.x, c.y) > 0 and world.height(c.x, c.y) < World.LAKES[world.lake_at(c.x, c.y)] + 0.5
			g.set_point_solid(Vector2i(i, j), sl > 0.50 or wet or i < 4 or j < 4 or i > 251 or j > 251); g.set_point_weight_scale(Vector2i(i, j), 1.0 + pow(sl / 0.22, 2.0))
	for f in [["trees", 2.0, 0.0], ["boulders", 2.6, 0.35]]:
		var d := world._keep(World._bytes(f[0] + ".bin").to_float32_array())
		for k in d.size() / 6:
			if d[k * 6 + 4] < f[2]: continue
			var rr: float = f[1] + (d[k * 6 + 4] * 0.5 if f[0] == "boulders" else 0.0)
			for j in range(floori((d[k * 6 + 2] + 510 - rr) / 4), ceili((d[k * 6 + 2] + 510 + rr) / 4) + 1): for i in range(floori((d[k * 6] + 510 - rr) / 4), ceili((d[k * 6] + 510 + rr) / 4) + 1): if i >= 0 and j >= 0 and i < 256 and j < 256 and (at.call(i, j) as Vector2).distance_to(Vector2(d[k * 6], d[k * 6 + 2])) < rr: g.set_point_solid(Vector2i(i, j), true)
	var ok := 0; var ex: Explore = main.explore
	for q in ex.places:
		if args.size() > 2 and not q.name.begins_with(args[2]): continue
		var i0 := world.nearest_road(q.pos); var best := PackedVector2Array(); var bl := INF; var goal := Vector2i(-1, -1); var gd := INF
		for j in range(-4, 5): for i in range(-4, 5): var c := Vector2i(roundi((q.x + 510) / 4) + i, roundi((q.z + 510) / 4) + j); var e := (at.call(c.x, c.y) as Vector2).distance_to(Vector2(q.x, q.z)); if e < 14.0 and e > 5.0 and g.is_in_boundsv(c) and not g.is_point_solid(c) and e < gd: gd = e; goal = c
		if goal.x < 0: print("REACH ", q.name, ": NO FREE SPOT"); continue
		var start := -1
		for k in range(-120, 121, 15):
			var r := world.road_point(i0 + k); var s := Vector2i(roundi((r.x + 510) / 4), roundi((r.z + 510) / 4))
			if g.is_point_solid(s): continue
			var pth := g.get_id_path(s, goal)
			if pth.size() == 0: continue
			var l := 0.0
			for c in pth: l += g.get_point_weight_scale(c)
			if l < bl: bl = l; start = i0 + k; best = PackedVector2Array(); for c in pth: best.append(at.call(c.x, c.y))
		if best.size() < 2: print("REACH ", q.name, ": NO ROUTE"); continue
		var rp := world.road_point(start); var b1 := best[mini(2, best.size() - 1)]; car.low_range = true; car.brake = 0; car.reset_to(rp, Vector3(b1.x, rp.y, b1.y)); ex.forget(); var tt := 0.0; var k := 0; var tilt := 0.0; var back := 0.0; var still := 0.0; var tries := 0
		while tt < 240.0 and not q.done:
			await get_tree().physics_frame; tt += 1.0 / 120; var p := Vector2(car.global_position.x, car.global_position.z)
			while k < best.size() - 1 and p.distance_to(best[k]) < 7.0: k += 1
			var l := car.to_local(Vector3(best[k].x, car.global_position.y, best[k].y)); tilt = maxf(tilt, rad_to_deg(car.global_transform.basis.y.angle_to(Vector3.UP))); var ang := atan2(-l.x, -l.z)
			if args.size() > 2 and Engine.get_physics_frames() % 120 == 0 and tt < 45.0: print("  %4.1f s  pt %d/%d %.0f m ang %.2f  v %.2f gear %d rpm %.0f thr %.2f brk %.2f steer %.2f lean %.0f  ground %s slip %s" % [tt, k, best.size(), p.distance_to(best[k]), ang, car.speed, car.gear - 1, car.rpm, car.throttle, car.brake, car.steer, rad_to_deg(car.global_transform.basis.y.angle_to(Vector3.UP)), car.wheels.map(func(w: Jimny.Wheel) -> int: return int(w.grounded)), car.wheels.map(func(w: Jimny.Wheel) -> float: return snappedf(w.slip, .1))])
			if back > 0.0:
				back -= 1.0 / 120; car.gear = 0; car.throttle = 0.7; car.steer = -clampf(ang * 2, -1, 1)
				if back <= 0.0: car.gear = 2; car.throttle = 0.0
			else:
				car.steer = clampf(ang * 2.0, -1, 1); var want := 5.0 if absf(ang) < 0.5 else 2.5; car.throttle = clampf((want - car.speed) * 0.8, 0, 1); car.brake = clampf((car.speed - want - 0.5) * 0.4, 0, 1); still = still + 1.0 / 120 if absf(car.speed) < 0.25 else 0.0
				if still > 2.0: still = 0.0; back = 1.8; tries += 1
		ok += int(q.done); print("REACH %-20s %s  %3.0f s, route %3d m, max lean %2.0f deg, stuck %d times%s" % [q.name, "reached" if q.done else "FAILED ", tt, best.size() * 4, tilt, tries, "" if q.done else ", stopped %.0f m away" % Vector2(car.global_position.x - q.x, car.global_position.z - q.z).length()])
	print("REACH total %d of %d" % [ok, ex.places.size()]); get_tree().quit()

func _key(k: Key, down: bool) -> void: var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = down; Input.parse_input_event(e)
func _tap(k: Key) -> void: _key(k, true); await _wait(0.06); _key(k, false); await _wait(0.06)
func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _check(n: String, ok: bool, info := "") -> void: print("KEYS %s  %s  %s" % ["pass" if ok else "FAIL", n, info])

func _keys() -> void:                                                  # plays with real key events, exactly as a person would
	car.ai = false; var ex: Explore = main.explore; var hud: Hud = main.hud; var rec := AudioEffectRecord.new(); AudioServer.add_bus_effect(0, rec); rec.set_recording_active(true)
	_place(main.START); await _wait(1.5); var p0 := car.global_position; await _wait(1.0); _check("stands still", p0.distance_to(car.global_position) < 0.02); _place(8); await _wait(1.5); p0 = car.global_position; await _wait(2.0); _check("holds on a 20% hill", p0.distance_to(car.global_position) < 0.05, "%.3f m" % p0.distance_to(car.global_position)); _place(main.START); await _wait(.5)
	_key(KEY_W, true); await _wait(3.0); _key(KEY_W, false); _check("W drives forward", car.speed > 5.0, "%.0f km/h" % (car.speed * 3.6))
	_key(KEY_S, true); await _wait(2.0); var v := car.speed; await _wait(1.8); _check("S brakes, then reverses", v < 1.0 and car.speed < -0.8, "%.1f then %.1f m/s" % [v, car.speed]); _key(KEY_S, false)
	for d in [[KEY_A, "A steers left", 1.0], [KEY_RIGHT, "right arrow steers right", -1.0]]:
		_place(700); await _wait(0.6); _key(KEY_UP, true); await _wait(1.2); var h := car.global_rotation.y; _key(d[0], true); await _wait(0.9); var dy := wrapf(car.global_rotation.y - h, -PI, PI); _key(d[0], false); _key(KEY_UP, false); _check(d[1], dy * d[2] > 0.08, "%.0f deg" % rad_to_deg(dy))
	_place(30); await _wait(.5); _key(KEY_W, true); await _wait(2.5); _key(KEY_W, false); _key(KEY_SPACE, true); await _wait(3.0); _key(KEY_SPACE, false); _check("Space handbrake stops it", absf(car.speed) < 0.3, "%.2f m/s" % car.speed)
	var m0 := [car.four_wd, car.low_range]; await _tap(KEY_T); var m1 := [car.four_wd, car.low_range]; await _tap(KEY_T); var m2 := [car.four_wd, car.low_range]; await _tap(KEY_T); _check("T cycles 4H, 4L, 2H", m1 != m0 and m2 != m1 and [car.four_wd, car.low_range] == m0, str([m0, m1, m2]))
	await _tap(KEY_C); _check("C changes camera", main.view == 1); await _tap(KEY_C); await _tap(KEY_C); await _wait(.3); await _shot("driver"); await _tap(KEY_C); _check("C comes back round", main.view == 0)
	_place(400); await _wait(1.0); await _tap(KEY_L); _check("L headlights", car.lights); await _wait(.5); await _shot("lights"); await _tap(KEY_L)
	var c := _place_named(ex, "Old Chorten"); var q := Vector3(c.x + 9.0, 0, c.z + 3.0); q.y = world.height(q.x, q.z); car.reset_to(q, Vector3(c.x, q.y, c.z)); await _wait(1.6); _check("arriving finds a place", c.done and ex.count() >= 1, "%d found, message '%s'" % [ex.count(), hud._title]); await _shot("found")
	await _tap(KEY_M); _check("M opens the map", hud.big_map); await _wait(.4); await _shot("map"); await _tap(KEY_TAB); _check("Tab closes it", not hud.big_map)
	await _tap(KEY_H); _check("H shows help", hud.show_help > 5.0); await _wait(.4); await _shot("help"); hud.show_help = 0.0
	ex.saving = true; ex.driven = 1234.0; ex._store(); var n := ex.count(); var s0 := ex.seen(); ex.saving = false; ex.forget(); ex.saving = true; var gone := ex.count() == 0; ex._load(); _check("progress saves and loads", gone and ex.count() == n and absf(ex.seen() - s0) < .001 and absf(ex.driven - 1234.0) < 1.0, "%d places, %.1f%% seen" % [ex.count(), ex.seen() * 100]); ex.saving = false; DirAccess.remove_absolute(ProjectSettings.globalize_path(ex.save_path))
	var w := Vector3(-215, 0, 0); var dirn := Vector3.RIGHT                 # drive off the shore into the big lake
	for i in 200:
		var t2 := w + Vector3(i, 0, 0)
		if world.lake_at(t2.x, t2.z) == 0 or world.height(t2.x, t2.z) > World.LAKES[1] + 0.1: w = t2 + Vector3(7, 0, 0); dirn = Vector3.LEFT; break
	w.y = world.height(w.x, w.z); car.reset_to(w, w + dirn); car.low_range = true; await _wait(.8); _key(KEY_W, true); var deep := 0.0; var told := false
	for i in 220:
		await _wait(0.05); deep = maxf(deep, car.wading)
		if hud._title == "Too deep": told = true; break
	_key(KEY_W, false); await _wait(.5); _check("deep water sends you back", told and world.water_depth(car.global_position) <= 0.0, "deepest %.2f m" % deep)
	car.low_range = false; var up := car.global_transform; up.basis = up.basis.rotated(up.basis.z.normalized(), PI * .95); up.origin.y += 1.8; car.global_transform = up; car.reset_physics_interpolation(); car.linear_velocity = Vector3.ZERO; await _wait(6.0); _check("rolls back onto its wheels", car.global_transform.basis.y.y > .7, "up %.2f" % car.global_transform.basis.y.y)
	car.global_position += Vector3(0, .5, 60); await _wait(1.0); await _tap(KEY_R); await _wait(.3); _check("R returns to the trail", world.road_point(world.nearest_road(car.global_position)).distance_to(car.global_position) < 2.5)
	rec.set_recording_active(false); rec.get_recording().save_to_wav(args[0] + "/sound.wav"); get_tree().quit()

func _place_named(ex: Explore, n: String) -> Dictionary: return ex.places.filter(func(p: Dictionary) -> bool: return p.name == n)[0]

func _hatch() -> void:
	main.hud.visible = false; main._fixed = true; car.brake = 1.0; _place(20)
	for i in 180: await get_tree().physics_frame
	var x: Transform3D = car.global_transform; main.cam.fov = 20.0; main.cam.look_at_from_position(x * Vector3(-3.4, 1.5, -4.4), x * Vector3(0, .8, -1.0)); world.follow(main.cam.global_position, x.origin, 1.0, true); var v := get_viewport(); var e: Environment = (main.find_children("*", "WorldEnvironment", true, false)[0] as WorldEnvironment).environment; var sun: DirectionalLight3D = main.find_children("*", "DirectionalLight3D", true, false)[0]
	await _shot("h_all"); e.ssao_enabled = false; await _shot("h_nossao"); e.ssao_enabled = true; sun.light_angular_distance = 0.0; await _shot("h_hardsun"); sun.shadow_enabled = false; await _shot("h_noshadow"); sun.shadow_enabled = true; sun.light_angular_distance = 0.5; v.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR; await _shot("h_bilinear"); v.scaling_3d_scale = 1.0; await _shot("h_full"); get_tree().quit()

func _looks() -> void:                                                 # things that need a human-style look: start views, a tree close up, wading
	car.brake = 1.0; main.hud.show_help = 0.0
	for i in [[580, 4, "start_a"], [595, -4, "start_b"], [1276, 4, "start_c"], [1276, -4, "start_d"]]: car.reset_to(world.road_point(i[0]), world.road_point(i[0] + i[1])); main._dir = -car.global_transform.basis.z; await _wait(1.5); await _shot(i[2])
	for n in ["Grandfather Deodar", "Cairn Top"]:
		var c := _place_named(main.explore, n); var q := Vector3(c.x + 13.0, 0, c.z + 6.0); q.y = world.height(q.x, q.z); car.reset_to(q, Vector3(c.x, q.y, c.z)); main._dir = -car.global_transform.basis.z; await _wait(1.5); await _shot("arrive_" + n.left(5))
	main.hud.visible = false; main._fixed = true; var d := world._keep(World._bytes("trees.bin").to_float32_array()); var b := 0; var bd := INF; var r := world.road_point(700)
	for k in d.size() / 6: var e := Vector2(d[k * 6] - r.x, d[k * 6 + 2] - r.z).length(); if e < bd: bd = e; b = k
	var t2 := Vector3(d[b * 6], 0, d[b * 6 + 2]); t2.y = world.height(t2.x, t2.z); var eye := t2 + (r - t2).normalized() * 9.0; eye.y = world.height(eye.x, eye.z) + 1.7; main.cam.fov = 50; main.cam.look_at_from_position(eye, t2 + Vector3.UP * 2.5); world.follow(eye, car.global_position, 1.0, true); await _shot("tree")
	var w := Vector3(-215, 0, 0)                                          # nose of the car in 40 cm of water
	while world.water_depth(Vector3(w.x, World.LAKES[1] - 5.0, w.z)) > 0.0 and world.height(w.x, w.z) < World.LAKES[1] - 0.25 and w.x < -100: w.x += 0.25
	w.y = world.height(w.x, w.z); car.reset_to(w, w + Vector3.LEFT); await _wait(1.5); eye = w + Vector3(3.5, 0, 7.5); eye.y = maxf(world.height(eye.x, eye.z), World.LAKES[1]) + 1.5; main.cam.look_at_from_position(eye, w + Vector3(-1, .7, 0)); world.follow(eye, w, 1.0, true); await _shot("wade"); print("wading %.2f m" % car.wading); get_tree().quit()

func _hide() -> void:                                                  # minimise, come back, and switch full screen on and off with the key
	car.ai = false; await _wait(1.0); var n := [0]; RenderingServer.frame_post_draw.connect(func() -> void: n[0] += 1)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED); await _wait(2.5); var a: int = n[0]; await _wait(2.0); var hidden: int = n[0] - a
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED); await _wait(2.5); a = n[0]; await _wait(2.0); _check("draws again after being hidden", n[0] - a > 60, "%d frames hidden, %d after" % [hidden, n[0] - a])
	await _tap(KEY_F); await _wait(3.0); var w := get_window(); _check("F goes full screen", DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN, "window %s, picture %s, 3D %.2f" % [w.size, w.get_visible_rect().size, w.scaling_3d_scale]); await _shot("full"); await _tap(KEY_M); await _wait(.3); await _shot("fullmap"); await _tap(KEY_M)
	await _tap(KEY_F); await _wait(3.0); _check("F goes back to a window", DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED, "window %s, picture %s, 3D %.2f" % [w.size, w.get_visible_rect().size, w.scaling_3d_scale]); get_tree().quit()

func _gltune() -> void:                                                # find browser light settings that look like the desktop picture
	main.hud.visible = false; main._fixed = true; car.brake = 1.0; var e: Environment = (main.find_children("*", "WorldEnvironment", true, false)[0] as WorldEnvironment).environment; var sun: DirectionalLight3D = main.find_children("*", "DirectionalLight3D", true, false)[0]
	var tot := {}; var views := [[620, Vector3(3.0, 1.7, 5.2)], [580, Vector3(-2.5, 2.2, 6.0)], [60, Vector3(5.0, 3.2, 9.5)]]
	for vi in views.size():
		_place(views[vi][0]); for i in 180: await get_tree().physics_frame
		var x: Transform3D = car.global_transform; main.cam.fov = 45.0; main.cam.look_at_from_position(x * views[vi][1], x * Vector3(0, .9, 0)); world.follow(main.cam.global_position, x.origin, 1.0, true)
		if not World.lite: await _shot("ref%d" % vi); continue
		var ref := Image.load_from_file(args[2] + "/g_ref%d.png" % vi); ref.resize(64, 36, Image.INTERPOLATE_TRILINEAR); ref.convert(Image.FORMAT_RGB8); var rd := ref.get_data(); e.adjustment_enabled = false; e.glow_enabled = false
		var skym: ShaderMaterial = e.sky.sky_material; var cols := [Color(1, .77, .52), Color(1, .68, .38), Color(1, .58, .28)]; e.tonemap_mode = Environment.TONE_MAPPER_AGX
		for sn in [1.2, 1.7, 2.4]:
			for am in [0.5, 1.0, 1.8]:
				for ex in [0.8, 1.0]:
					for ci in 3:
						for st in [1.2, 2.0]:
							sun.light_energy = sn; e.ambient_light_energy = am; e.tonemap_exposure = ex; sun.light_color = cols[ci]; skym.set_shader_parameter("strength", st)
							for k in 3: await get_tree().process_frame
							await RenderingServer.frame_post_draw; var g := get_viewport().get_texture().get_image(); g.resize(64, 36, Image.INTERPOLATE_TRILINEAR); g.convert(Image.FORMAT_RGB8); var d := g.get_data(); var err := 0.0
							for k in d.size(): err += absf(d[k] - rd[k])
							var key := [st, sn, am, ex, ci]; tot[key] = tot.get(key, 0.0) + err / d.size() / views.size()
	var ks := tot.keys(); ks.sort_custom(func(a: Array, b: Array) -> bool: return tot[a] < tot[b])
	for k in ks.slice(0, 8): print("TUNE sky %.1f sun %.2f ambient %.2f exposure %.2f colour %d  error %.1f" % [k[0], k[1], k[2], k[3], k[4], tot[k]])
	if ks.size() > 0:
		(e.sky.sky_material as ShaderMaterial).set_shader_parameter("strength", ks[0][0]); sun.light_energy = ks[0][1]; e.ambient_light_energy = ks[0][2]; e.tonemap_exposure = ks[0][3]; sun.light_color = [Color(1, .77, .52), Color(1, .68, .38), Color(1, .58, .28)][ks[0][4]]
		for vi in views.size():
			_place(views[vi][0]); for i in 120: await get_tree().physics_frame
			var x: Transform3D = car.global_transform; main.cam.look_at_from_position(x * views[vi][1], x * Vector3(0, .9, 0)); world.follow(main.cam.global_position, x.origin, 1.0, true); await _shot("best%d" % vi)
	get_tree().quit()


func _auto(pace: float) -> void: var r: Race = main.race; r.you.driver.pace = pace; car.ai = true; r.you.driver.active = true      # let a Driver play as you

func _laps() -> void:                                                  # time trials driven at several paces: laps <pace,pace,...>
	var r: Race = main.race; r.saving = false
	for f in args[2].split(","):
		r.start(false); _auto(float(f)); var tilt := 0.0; var away := 0.0; var air := 0; var top := 0.0; var t0 := r.you.driver.resets
		while r.state != Race.DONE and r.clock < 400.0:
			await get_tree().physics_frame; tilt = maxf(tilt, rad_to_deg(car.global_transform.basis.y.angle_to(Vector3.UP))); away = maxf(away, absf(r.you.side)); top = maxf(top, car.speed); air += int(car.wheels.all(func(w: Jimny.Wheel) -> bool: return not w.grounded))
		print("LAPS pace %s: %s  top %.0f km/h, furthest from the middle %.1f m, most lean %.0f deg, in the air %.1f s, resets %d, medal %s" % [f, Race.text(r.you.time), top * 3.6, away, tilt, air / 120.0, r.you.driver.resets - t0, r.medal(r.you.time)])
	r.leave(); get_tree().quit()

func _race() -> void:                                                  # full races with a Driver as you: race <pace,pace,...>
	var r: Race = main.race; r.saving = false
	for f in args[2].split(","):
		r.start(true); _auto(float(f)); var passes := 0; var last_place := 4; var hits := 0; var touching := false; var next := 0.0; var spread := ""; var marks := r.racers.map(func(x: Race.Racer) -> int: return x.driver.resets)
		while r.racers.any(func(x: Race.Racer) -> bool: return x.time < 0.0) and r.clock < 500.0:
			await get_tree().physics_frame; var pl := r.place(); if pl != last_place: passes += 1; last_place = pl
			var near := false
			for a in r.racers: for b in r.racers: if a != b and (b.car.global_position - a.car.global_position).length() < 1.75: near = true
			if near and not touching: hits += 1
			touching = near
			if r.clock > next: next += 30.0; spread += "  " + "/".join(r.racers.map(func(x: Race.Racer) -> String: return str(int((x.p - r.you.p) * 2))))
		print("RACE you at pace %s finish %d: %s   changes of your place %d, close contacts %d, resets %s" % [f, r.place(), ", ".join(r.standings().map(func(x: Race.Racer) -> String: return x.name + " " + Race.text(x.time))), passes, hits, str(range(4).map(func(k: int) -> int: return r.racers[k].driver.resets - marks[k]))]); print("   metres from you every 30 s:", spread)
		for k in 1800: await get_tree().physics_frame
		print("   parked: ", r.racers.map(func(x: Race.Racer) -> String: return "%s %d m past, %.1f m/s" % [x.name, (x.p - r.n) * 2, x.car.speed]))
	r.leave(); get_tree().quit()

func _rlooks() -> void:                                                # pictures of the menu, the grid, the racing and the results
	var r: Race = main.race; r.saving = false; await _wait(1.0); main.hud.show_help = 0.0
	if "gate" in args:
		_place(Race.LINE - 9); car.brake = 1.0; await _wait(1.5)
	await _shot("r_start"); await _tap(KEY_G); await _wait(.4); await _shot("r_menu"); await _tap(KEY_DOWN); await _tap(KEY_ENTER); await _wait(1.6); await _shot("r_grid"); _auto(0.83)
	while r.clock < 3.0: await get_tree().physics_frame
	await _shot("r_go")
	while r.clock < 14.0: await get_tree().physics_frame
	await _shot("r_run"); main.view = 1
	while r.clock < 40.0: await get_tree().physics_frame
	await _shot("r_run2"); main.view = 0; main._fixed = true
	var lead: Jimny = r.standings()[1].car; main.cam.fov = 45.0; main.cam.look_at_from_position(lead.to_global(Vector3(-4.2, 1.6, -6.5)), lead.to_global(Vector3(0, .9, 1.5))); await get_tree().process_frame; main._fixed = false
	await _tap(KEY_G); await _wait(.3); await _shot("r_pause"); await _tap(KEY_G); Engine.time_scale = 3.0
	while r.state != Race.DONE and r.clock < 400.0: await get_tree().physics_frame
	Engine.time_scale = 1.0; await _wait(5.0); await _shot("r_done"); await _wait(12.0); await _shot("r_done2"); get_tree().quit()

func _rkeys() -> void:                                                 # the race modes, played with real key events
	car.ai = false; var r: Race = main.race; var hud: Hud = main.hud; var menu: RaceMenu = main.find_children("*", "RaceMenu", true, false)[0]; r.saving = true; r.save_path = "user://test_records.json"; r.best = -1.0; r._best_log = []; r.best_place = 0
	_place(main.START); await _wait(1.2); var home := car.global_position; var found: int = main.explore.count()
	await _tap(KEY_G); _check("G opens the race menu and pauses", menu._kind == "pick" and get_tree().paused); await _tap(KEY_ESCAPE); _check("Esc closes it", menu._kind == "" and not get_tree().paused and not r.on())
	await _tap(KEY_G); await _tap(KEY_S); await _tap(KEY_W); await _tap(KEY_ENTER); _check("Enter starts the clock race", r.state == Race.GRID and not r.versus and not get_tree().paused); var p0 := car.global_position; _check("moved to the start line", p0.distance_to(world.road_point(Race.LINE)) < 8.0, "%.1f m" % p0.distance_to(world.road_point(Race.LINE)))
	_key(KEY_W, true); await _wait(2.6); _check("held still before GO", car.global_position.distance_to(p0) < 0.6 and r.state == Race.GRID, "%.2f m" % car.global_position.distance_to(p0))
	await _wait(1.6)
	for i in 10: await _wait(.2); _key(KEY_W, true)
	_check("drives after GO, clock runs", r.state == Race.RUN and car.speed > 5.0 and r.clock > 1.5, "%.0f km/h, clock %s" % [car.speed * 3.6, Race.text(r.clock)]); _key(KEY_W, false); await _shot("r_clock")
	_auto(0.8); await _wait(8.0); car.ai = false; r.you.driver.active = false; var a := r.you.p                                # now cheat: jump 400 m ahead
	car.reset_to(r.spot(a + 200.0, 0.0), r.spot(a + 203.0, 0.0)); await _wait(.6); _check("a short cut does not count", r.you.p < a + 12.0 and r.warning != "", "%.0f to %.0f, '%s'" % [a, r.you.p, r.warning]); await _shot("r_off")
	await _tap(KEY_R); await _wait(.3); _check("R puts you back where you left", absf(r.you.p - a) < 12.0 and r.warning == "", "%.0f" % r.you.p)
	var b := r.you.p; car.reset_to(r.spot(b, 0.0), r.spot(b - 3.0, 0.0)); await _wait(.3); _key(KEY_W, true); await _wait(3.4); _check("wrong way is noticed", r.warning == "Wrong way", "'%s'" % r.warning); _key(KEY_W, false); await _tap(KEY_R)
	car.reset_to(r.spot(r.n - 20.0, 0.0), r.spot(r.n - 17.0, 0.0)); r.you.p = r.n - 20.0; _key(KEY_W, true); await _wait(0.1)      # the last 40 m
	for i in 200:
		if r.state != Race.DONE: await _wait(.05); _key(KEY_D, r.you.side < -1.2); _key(KEY_A, r.you.side > 1.2)
		if i % 10 == 0 and r.state != Race.DONE: _key(KEY_W, true)                     # in case the window lost the keyboard for a moment
	_key(KEY_A, false); _key(KEY_D, false)
	_check("crossing the line finishes", r.state == Race.DONE and r.you.time > 0.0 and menu._kind == "done", "%s, %s" % [Race.text(r.you.time), r.medal(r.you.time)]); _key(KEY_W, false); await _tap(KEY_ENTER); _check("a held key does not skip the result", r.state == Race.DONE)
	await _wait(1.6); await _shot("r_clockdone"); var t1 := r.best; r.best = -1.0; r._best_log = []; var f: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(r.save_path)); _check("best lap is saved", absf(f.best - t1) < .01 and r.new_best and f.log.size() > 3, str(snappedf(f.best, .01)))
	await _tap(KEY_DOWN); await _tap(KEY_ENTER); _check("straight on to 3 drivers", r.state == Race.GRID and r.versus and r.racers.size() == 4 and r._rivals.all(func(x: Race.Racer) -> bool: return x.car.visible)); await _wait(6.5); _check("the others set off", r._rivals.all(func(x: Race.Racer) -> bool: return x.car.speed > 4.0), str(r._rivals.map(func(x: Race.Racer) -> int: return int(x.car.speed * 3.6))) + " km/h, you are " + Race.ordinal(r.place()))
	await _tap(KEY_G); var held := r.clock; await _wait(1.0); _check("G pauses the race", get_tree().paused and r.clock == held); await _tap(KEY_DOWN); await _tap(KEY_DOWN); await _tap(KEY_ENTER); await _wait(1.0)
	_check("leaving goes back to exploring", not r.on() and car.global_position.distance_to(home) < 1.5 and r._rivals.all(func(x: Race.Racer) -> bool: return not x.car.visible) and not main.explore.quiet and not car.hold, "%.1f m from where you were" % car.global_position.distance_to(home))
	_key(KEY_W, true); await _wait(2.0); _check("and you can drive", car.speed > 4.0); _key(KEY_W, false); _check("races did not touch places found", main.explore.count() == found); await _tap(KEY_M); await _wait(.3); await _shot("r_map"); DirAccess.remove_absolute(ProjectSettings.globalize_path(r.save_path)); get_tree().quit()

func _rfps() -> void:                                                  # frame rate while racing: rfps <seconds> [solo]
	var r: Race = main.race; r.saving = false; await _wait(1.0); var t0 := Time.get_ticks_msec(); r.start(not "solo" in args); print("RFPS starting the race took %d ms" % (Time.get_ticks_msec() - t0)); _auto(0.83); var f: Array[float] = []; var ph := 0.0; var k := 0
	while r.clock < 2.0: await get_tree().process_frame
	while r.clock < limit: await get_tree().process_frame; f.append(get_process_delta_time()); ph += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0; k += 1
	f.sort(); print("RFPS %s median %.0f, slowest 1%% %.0f fps, physics %.2f ms, window %s, sharpness level %d" % ["solo" if "solo" in args else "4 cars", 1.0 / f[f.size() / 2], 1.0 / f[int(f.size() * .99)], ph / k, get_window().size, main._level]); get_tree().quit()
