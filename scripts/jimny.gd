class_name Jimny extends RigidBody3D
## Maruti Suzuki Jimny 5-door: K15B 1.5 petrol, 5-speed, part-time 4x4 with low range, live axles on coils.
## Forward is -Z. Each wheel is a fan of rays, a spring and a tyre whose spin is solved implicitly.

const R := 0.346
const HALF_BASE := 1.295
const TRACK := 0.70
const GEARS := [-5.151, 0.0, 4.425, 2.304, 1.674, 1.190, 1.000]      # R N 1 2 3 4 5
const FINAL := 4.090
const LOW := 2.002
const TORQUE := [[700, 70.0], [1500, 108.0], [2500, 124.0], [4000, 134.2], [5000, 130.0], [6000, 122.7], [6600, 95.0]]
const IDLE := 800.0
const REDLINE := 6200.0
const DROOP := 0.13
const BUMP := 0.13

class Wheel:
	var pos: Vector3                 # hub at rest, car space
	var front: bool
	var spin := 0.0
	var angle := 0.0
	var squash := 0.0                # suspension compression from full droop
	var load_n := 0.0
	var slip := 0.0
	var grounded := false
	var surface := 0.0               # 1 = dirt road
	var contact := Vector3.ZERO
	var anchor := Vector2.ZERO       # rubber stretch that holds the car still
	var node: Node3D
	var roll: Node3D

var world: World
var wheels: Array[Wheel] = []
var gear := 2
var rpm := IDLE
var low_range := false
var four_wd := true
var throttle := 0.0
var brake := 0.0
var steer := 0.0
var handbrake := false
var shift_wait := 0.0
var shift_cut := 0.0
var _ray := PhysicsRayQueryParameters3D.new()
var speed := 0.0                     # forward, m/s
var lights := false
var dust_material: StandardMaterial3D
var wading := 0.0                    # metres of water over the tyre contact
var ai := false                      # pedals and wheel are worked by a Driver or a test
var hold := false                    # kept still on the start line
var rival := false                   # an opponent: cheaper to simulate and draw
var paint := Color(0, 0, 0, 0)       # repaint colour, or none for the original yellow
var _feel: Array[float] = [-0.25, -0.13, 0.0, 0.13, 0.25]      # feelers along each tyre
var _axles: Array[Node3D] = []
var _wheel_visual: Node3D
var _red: StandardMaterial3D
var _head: StandardMaterial3D
var _lamps: Array[SpotLight3D] = []
var _dust: Array[GPUParticles3D] = []

func _ready() -> void:
	mass = 1210.0; center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM; center_of_mass = Vector3(0, 0.60, -0.05); inertia = Vector3(1950, 2150, 620)
	can_sleep = false; continuous_cd = true; linear_damp_mode = DAMP_MODE_REPLACE; angular_damp_mode = DAMP_MODE_REPLACE; angular_damp = 0.12; linear_damp = 0.0      # my own drag below, not the engine default
	collision_layer = 2; collision_mask = 3; _ray.collision_mask = 1                                  # cars bump into each other, tyres only feel the ground
	if rival: _feel = [0.0]
	var pm := PhysicsMaterial.new(); pm.friction = 0.35; pm.bounce = 0.05; physics_material_override = pm
	var hull := func(pts: Array) -> void:
		var c := ConvexPolygonShape3D.new(); var v := PackedVector3Array()
		for p in pts: v.append(p); v.append(Vector3(-p.x, p.y, p.z))
		c.points = v; var s := CollisionShape3D.new(); s.shape = c; add_child(s)
	hull.call([Vector3(.45, .37, -1.0), Vector3(.45, .37, 1.0), Vector3(.70, .46, -.75), Vector3(.70, .46, .75), Vector3(.72, .56, -1.92), Vector3(.72, .56, 1.90), Vector3(.76, 1.05, -1.75), Vector3(.76, 1.05, 1.85), Vector3(.70, .78, -1.94), Vector3(.70, .78, 1.92)])
	hull.call([Vector3(.76, 1.0, -.70), Vector3(.76, 1.0, 1.82), Vector3(.64, 1.70, -.15), Vector3(.64, 1.70, 1.72)])
	_visuals()
	for f in [true, false]:
		for s in [-1, 1]:
			var w := Wheel.new(); w.front = f; w.pos = Vector3(s * TRACK, R, -HALF_BASE if f else HALF_BASE); w.squash = DROOP
			w.node = Node3D.new(); w.roll = Node3D.new(); w.node.add_child(w.roll); add_child(w.node); w.node.position = w.pos
			for n in ["Wheel", "Caliper"]:
				var m := (_wheel_visual.get_node(n) as MeshInstance3D).duplicate() as MeshInstance3D; m.transform = Transform3D(Basis(Vector3.UP, 0.0 if s < 0 else PI), Vector3.ZERO)
				(w.roll if n == "Wheel" else w.node).add_child(m)
			wheels.append(w)
	_wheel_visual.free()

func _visuals() -> void:
	_wheel_visual = (load("res://assets/car/jimny.glb") as PackedScene).instantiate()
	var tex := func(n: String) -> Texture2D: return World.tex("car/%s.png" % n)
	var coat := ShaderMaterial.new(); coat.shader = load("res://shaders/paint.gdshader"); coat.set_shader_parameter("color_tex", tex.call("body_color")); coat.set_shader_parameter("orm_tex", tex.call("body_orm")); coat.set_shader_parameter("repaint", paint)
	var baked := func(n: String) -> StandardMaterial3D:
		var m := StandardMaterial3D.new(); m.albedo_texture = tex.call(n + "_color"); var o: Texture2D = tex.call(n + "_orm")
		m.ao_enabled = true; m.ao_texture = o; m.ao_light_affect = 0.25; m.roughness_texture = o; m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN; m.metallic = 1.0; m.metallic_texture = o; m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE; return m
	var flat_ := func(c: Color, r: float, glow := 0.0) -> StandardMaterial3D:
		var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = r
		if glow > 0.0: m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = glow
		return m
	var glass := func(c: Color) -> StandardMaterial3D: var m: StandardMaterial3D = flat_.call(c, 0.03); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.metallic_specular = 0.9; m.cull_mode = BaseMaterial3D.CULL_DISABLED; return m
	_red = flat_.call(Color(0.42, 0.008, 0.01), 0.1, 0.25); _head = flat_.call(Color(1, 0.9, 0.74), 0.2, 1.2)
	var mats := {"G_Paint": coat, "G_Trim": baked.call("body"), "G_Wheel": baked.call("wheel"), "G_Glass": glass.call(Color(0.05, 0.065, 0.06, 0.34)), "G_DarkGlass": glass.call(Color(0.02, 0.025, 0.025, 0.62)), "G_Lens": glass.call(Color(0.8, 0.85, 0.88, 0.12)),
		"G_Seal": flat_.call(Color(0.012, 0.012, 0.012), 0.6), "G_Cabin": flat_.call(Color(0.03, 0.03, 0.032), 0.7), "G_Amber": flat_.call(Color(0.86, 0.36, 0.01), 0.15, 0.12), "G_Red": _red, "G_Reverse": flat_.call(Color(0.6, 0.6, 0.58), 0.1), "G_Head": _head}
	for m: MeshInstance3D in _wheel_visual.find_children("*", "MeshInstance3D", true, false):
		for i in m.mesh.get_surface_count():
			var n := m.mesh.surface_get_material(i).resource_name
			if mats.has(n): m.set_surface_override_material(i, mats[n])
			else: push_error("no material for " + n)
	for n in ["Body", "Glass", "Lamps", "SteeringWheel", "AxleF", "AxleR"]:
		var m := _wheel_visual.get_node(n) as MeshInstance3D; _wheel_visual.remove_child(m); m.owner = null; add_child(m)
		if n.begins_with("Axle"): _axles.append(m)
		if n == "SteeringWheel": m.position = Vector3(0.36, 1.13, -0.20)      # right-hand drive
		if n == "Glass": m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var spare := (_wheel_visual.get_node("Wheel") as MeshInstance3D).duplicate() as MeshInstance3D; add_child(spare); spare.transform = Transform3D(Basis(Vector3.UP, PI / 2), Vector3(0, 0.955, 1.975))
	for s in [-1, 1]:
		var l := SpotLight3D.new(); l.position = Vector3(s * 0.48, 0.88, -1.95); l.rotation_degrees = Vector3(-5, s * -3, 0); l.spot_range = 60; l.spot_angle = 34; l.spot_angle_attenuation = 1.6; l.light_energy = 9.0; l.light_color = Color(1, 0.9, 0.74); l.visible = false; add_child(l); _lamps.append(l)
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64: var d := Vector2(x - 31.5, y - 31.5).length() / 31.5; img.set_pixel(x, y, Color(1, 1, 1, pow(clampf(1.0 - d, 0, 1), 1.6)))
	var dm := StandardMaterial3D.new(); dm.albedo_texture = ImageTexture.create_from_image(img); dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; dm.vertex_color_use_as_albedo = true; dm.roughness = 1.0; dm.proximity_fade_enabled = true; dm.proximity_fade_distance = 0.5; dust_material = dm
	for i in 4:
		var p := GPUParticles3D.new(); p.amount = 24 if rival else 70; p.lifetime = 2.2; p.local_coords = false; p.emitting = true; p.amount_ratio = 0.0; p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; p.visibility_aabb = AABB(Vector3(-20, -5, -20), Vector3(40, 15, 40))
		var q := QuadMesh.new(); q.size = Vector2(1, 1); q.material = dm; p.draw_pass_1 = q; var pr := ParticleProcessMaterial.new(); pr.direction = Vector3(0, 0.6, 1); pr.spread = 28; pr.initial_velocity_min = 0.6; pr.initial_velocity_max = 2.4; pr.gravity = Vector3(0.5, 0.12, 0); pr.damping_min = 0.8; pr.damping_max = 1.6; pr.scale_min = 0.5; pr.scale_max = 1.3
		var sc := CurveTexture.new(); var cv := Curve.new(); cv.max_value = 3.0; cv.add_point(Vector2(0, 0.35)); cv.add_point(Vector2(1, 3.0)); sc.curve = cv; pr.scale_curve = sc
		var gr := Gradient.new(); gr.offsets = [0.0, 0.12, 1.0]; gr.colors = [Color(.62, .49, .34, 0), Color(.62, .49, .34, .20), Color(.66, .54, .40, 0)]; var gt := GradientTexture1D.new(); gt.gradient = gr; pr.color_ramp = gt
		p.process_material = pr; add_child(p); _dust.append(p)

func engine_torque(r: float) -> float:
	if r > REDLINE: return 0.0
	for i in range(1, TORQUE.size()):
		if r < TORQUE[i][0]: return lerpf(TORQUE[i - 1][1], TORQUE[i][1], clampf((r - TORQUE[i - 1][0]) / (TORQUE[i][0] - TORQUE[i - 1][0]), 0, 1))
	return 95.0

func reset_to(p: Vector3, ahead: Vector3) -> void:
	var d := ahead - p; d.y = 0; global_transform = Transform3D(Basis.looking_at(d.normalized()), p + Vector3.UP * 0.35); linear_velocity = Vector3.ZERO; angular_velocity = Vector3.ZERO; gear = 2
	for w in wheels: w.spin = 0.0; w.anchor = Vector2.ZERO
	reset_physics_interpolation()

func set_lights(on: bool) -> void:
	lights = on; _head.emission_energy_multiplier = 9.0 if on else 1.2
	for l in _lamps: l.visible = on

func lock() -> float: return minf(deg_to_rad(32.0), atan(2.59 * 8.0 / maxf(speed * speed, 0.1)) + deg_to_rad(3.5))      # how far the front wheels turn at this speed

func _read_input(dt: float) -> void:
	var fwd := Input.get_action_strength("gas"); var back := Input.get_action_strength("brake"); var want := Input.get_axis("right", "left"); handbrake = Input.is_action_pressed("handbrake")
	if gear == 0:                                                     # in reverse the pedals swap
		throttle = move_toward(throttle, back, dt * 4.0); brake = move_toward(brake, fwd, dt * 5.0)
		if fwd > 0.1 and speed > -0.6: gear = 2
	else:
		throttle = move_toward(throttle, fwd, dt * 4.0); brake = move_toward(brake, back, dt * 5.0)
		if back > 0.1 and fwd < 0.1 and speed < 0.6: gear = 0
	if fwd < 0.05 and back < 0.05 and absf(speed) < 0.7: brake = move_toward(brake, 1.0, dt * 9.0)      # hill hold: stays put when you let go
	var rate := 2.2 if signf(want) == signf(steer) or is_zero_approx(steer) else 4.5
	steer = move_toward(steer, want, dt * (rate if absf(want) > 0.05 else 3.2))

func _auto_shift(dt: float) -> void:
	shift_wait -= dt; shift_cut -= dt
	if gear < 2 or shift_wait > 0.0: return
	var up := lerpf(2500.0, 5800.0, throttle); var down := lerpf(1250.0, 2700.0, throttle)
	if rpm > up and gear < 6 and throttle > 0.05 and absf(speed) > 2.0: gear += 1; shift_wait = 0.9; shift_cut = 0.22
	elif rpm < down and gear > 2: gear -= 1; shift_wait = 0.6; shift_cut = 0.15

func _physics_process(dt: float) -> void:
	if world == null: return
	var b := global_transform.basis; var up := b.y; var fwd := -b.z; var space := get_world_3d().direct_space_state
	speed = linear_velocity.dot(fwd)
	if hold: throttle = 0.0; brake = 1.0; handbrake = true
	elif not ai: _read_input(dt)
	_auto_shift(dt)
	var com := to_global(center_of_mass)
	var st := steer * lock()
	# ---- engine and gearbox
	var ratio: float = GEARS[gear] * FINAL * (LOW if low_range else 1.0); var driven := 0.0
	for w in wheels: driven += w.spin * (0.25 if four_wd else (0.0 if w.front else 0.5))
	var locked := absf(driven * ratio) * 9.549; var launch := lerpf(IDLE, 2300.0, throttle); var slipping := locked < launch
	rpm = lerpf(rpm, clampf(maxf(locked, launch), IDLE, REDLINE + 150.0), 1.0 - exp(-dt * 14.0))
	var te := engine_torque(maxf(locked, launch)) * throttle
	if shift_cut > 0.0: te = 0.0
	if not slipping: te -= (1.0 - throttle) * (9.0 + 0.0052 * locked)
	elif throttle < 0.05 and brake < 0.1 and not handbrake: te += 16.0 * clampf(1.0 - locked / IDLE, 0, 1)       # idle creep
	var axle_t := te * ratio * 0.88; var n_driven := 4.0 if four_wd else 2.0; var flywheel := 0.0 if slipping else 0.11 * ratio * ratio / n_driven
	var mean := [0.5 * (wheels[0].spin + wheels[1].spin), 0.5 * (wheels[2].spin + wheels[3].spin)]
	# ---- wheels
	for i in 4:
		var w := wheels[i]; var sd := (b * Basis(Vector3.UP, st * (1.0 if (w.pos.x < 0) == (st > 0) else 0.92))) if w.front else b; var wf := -sd.z
		var top := to_global(Vector3(w.pos.x, R + BUMP, w.pos.z)); var best := -INF; var nrm := up; var solid := false
		for o in _feel:                                                  # feel for bumps along the tyre's footprint
			var a := top + wf * o + up * 0.25; _ray.from = a; _ray.to = a - up * (0.25 + BUMP + DROOP + R + 0.05); var hit := space.intersect_ray(_ray)
			if hit:
				var hub := 0.25 - a.distance_to(hit.position) + sqrt(R * R - o * o)        # hub height relative to full bump
				if hub > best: best = hub; nrm = hit.normal; solid = (hit.collider as Node).is_in_group("solid"); w.contact = hit.position
		var target := clampf(best + BUMP + DROOP, 0.0, BUMP + DROOP + 0.06); var rate := clampf((target - w.squash) / dt, -2.8, 3.2); w.squash += rate * dt; w.grounded = target > 0.0 and w.squash > 0.0
		var f := Vector3.ZERO; var drive := 0.0
		if four_wd: drive = axle_t * 0.25 - clampf((mean[0 if w.front else 1] - driven) * 60.0, -900, 900)          # centre locked front to rear
		elif not w.front: drive = axle_t * 0.5
		var other := wheels[i ^ 1]; drive -= clampf((w.spin - other.spin) * (14.0 if absf(speed) < 9.0 else 4.0), -650, 650)  # brake-based limited slip
		var tb := brake * (1500.0 if w.front else 800.0) + (2200.0 if handbrake and not w.front else 0.0) + 3.0
		var iw := 1.15 + (flywheel if four_wd or not w.front else 0.0); var slope := 0.0; var vl := 0.0
		if w.grounded:
			var k := 26000.0 if w.front else 24500.0; var c := 1750.0 if rate > 0 else 2500.0
			var roll := (w.squash - other.squash) * (5200.0 if w.front else 1500.0); var stop := maxf(0.0, w.squash - (DROOP + BUMP * 0.72))
			w.load_n = clampf(k * w.squash + c * rate + roll + stop * 160000.0, 0.0, 22000.0) * clampf(nrm.dot(up), 0.3, 1.0)
			var arm := w.contact - com; var v := linear_velocity + angular_velocity.cross(arm); var gf := (wf - nrm * wf.dot(nrm)).normalized(); var gs := gf.cross(nrm)
			vl = v.dot(gf); var vs := v.dot(gs); w.surface = world.road_amount(w.contact.x, w.contact.z) if not solid else 0.0
			var mu := 0.95 if solid else lerpf(0.70, 0.80, w.surface); var grip := mu * w.load_n * (1.0 - 0.05 * (w.load_n / 3000.0 - 1.0)); var ref := maxf(absf(vl), 1.6)
			# spin first, implicitly, so a light wheel on a stiff tyre stays stable
			var wv := w.spin * R - vl; var sx := wv / ref; var sy := -vs / ref; var s := maxf(Vector2(sx, sy * 0.9).length(), 1e-4); var mag := grip * _curve(s); slope = mag / (s * ref)
			w.spin = (w.spin + dt / iw * (drive + slope * R * vl)) / (1.0 + dt * slope * R * R / iw)
			var hold := dt * tb / (iw * (1.0 + dt * slope * R * R / iw)); var low := signf(vl) * absf(vl) * 0.85 / R; w.spin = move_toward(w.spin, 0.0, hold)
			if brake > 0.0 and absf(vl) > 2.5 and not (handbrake and not w.front) and absf(w.spin) < absf(low): w.spin = low      # anti-lock brakes: it still steers while braking hard
			wv = w.spin * R - vl; sx = wv / ref; s = maxf(Vector2(sx, sy * 0.9).length(), 1e-4); mag = grip * _curve(s); var fx := mag * sx / s; var fy := mag * sy / s
			if absf(vl) < 0.5 and absf(vs) < 0.5 and (tb > 100.0 or absf(drive) < 60.0):         # standing still: rubber holds, it does not creep
				w.anchor = (w.anchor + Vector2(w.spin * R - vl, -vs) * dt).limit_length(grip / 90000.0); fx += w.anchor.x * 90000.0; fy += w.anchor.y * 90000.0
			else: w.anchor *= exp(-dt * 12.0)
			var tot := Vector2(fx, fy).limit_length(grip); w.slip = Vector2(wv, vs).length()
			var rr := -signf(vl) * minf(absf(vl) * 4.0, 1.0) * w.load_n * lerpf(0.045, 0.022, w.surface)
			f = nrm * w.load_n + gf * (tot.x + rr) + gs * tot.y; apply_force(f, w.contact - global_position)
		else:
			w.load_n = 0.0; w.slip = 0.0; w.spin = move_toward(w.spin + drive * dt / iw, 0.0, tb * dt / iw)
		w.spin = clampf(w.spin, -190.0, 190.0); w.angle = fposmod(w.angle + w.spin * dt, TAU)
		w.node.position = Vector3(w.pos.x, R - DROOP + minf(w.squash, DROOP + BUMP), w.pos.z); w.node.rotation.y = st if w.front else 0.0; w.roll.rotation.x = -w.angle
	apply_central_force(-linear_velocity * linear_velocity.length() * 0.5 * 1.2 * 1.15)
	wading = world.water_depth(global_position)
	if wading > 0.05: var wd := clampf(wading, 0.0, 1.2); apply_central_force(-linear_velocity * (260.0 + 420.0 * linear_velocity.length()) * wd)
	for k in 2:                                                       # the beam axle follows its two wheels
		var l := wheels[k * 2]; var r := wheels[k * 2 + 1]; var ax := _axles[k]; ax.position = Vector3(0, 0.5 * (l.node.position.y + r.node.position.y), l.pos.z); ax.rotation.z = atan2(r.node.position.y - l.node.position.y, 2.0 * TRACK)
	(get_node("SteeringWheel") as Node3D).transform.basis = Basis(Vector3(0, -0.30, 0.95).normalized(), steer * 4.5)

static func _curve(s: float) -> float:                                # loose-surface tyre: gentle peak, little fall-off
	return (s / 0.13) * (1.5 - 0.5 * s / 0.13 * s / 0.13) if s < 0.13 else maxf(0.86, 1.0 - (s - 0.13) * 0.16)

func _process(_dt: float) -> void:
	_red.emission_energy_multiplier = 5.0 if brake > 0.05 and gear != 0 else (1.2 if lights else 0.15)
	for i in 4:
		var w := wheels[i]; var p := _dust[i]; p.position = w.node.position + Vector3(0, -R * 0.85, 0.2)
		p.amount_ratio = clampf((absf(speed) - 3.0) / 16.0 * 0.7 + w.slip * 0.10, 0.0, 1.0) * (0.35 + 0.65 * w.surface) if w.grounded else 0.0
