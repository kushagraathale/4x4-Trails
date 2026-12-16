class_name Hud extends Control
## Speedometer, compass, small map, full map and discovery messages.
var car: Jimny
var explore: Explore
var show_help := 14.0
var big_map := false
var _mini: ColorRect
var _big: ColorRect
var _top: Control
var _title := ""
var _note := ""
var _msg := 0.0
const GOLD := Color(0.98, 0.80, 0.10)
const WHITE := Color(1, 1, 1, 0.92)
const DIM := Color(1, 1, 1, 0.58)

func _ready() -> void:
	_mini = _map(true); _big = _map(false); _top = Control.new(); _top.set_anchors_preset(PRESET_FULL_RECT); _top.mouse_filter = MOUSE_FILTER_IGNORE; add_child(_top); _top.draw.connect(_draw_top)

func _map(r: bool) -> ColorRect:
	var c := ColorRect.new(); c.mouse_filter = MOUSE_FILTER_IGNORE; var m := ShaderMaterial.new(); m.shader = load("res://shaders/map.gdshader"); m.set_shader_parameter("relief", explore.relief_tex); m.set_shader_parameter("fog", explore.fog_tex); m.set_shader_parameter("round_", r); m.set_shader_parameter("span", 0.26 if r else 1.0); c.material = m; add_child(c); return c

func announce(p: Dictionary) -> void:
	say(p.name, "%s   %s m" % [p.note, _thousands(explore.altitude(p.pos.y))])
	if explore.count() == explore.places.size(): say("Every place found", "You know this mountain now. %.1f km driven." % (explore.driven / 1000.0))
func say(a: String, b: String) -> void: _title = a; _note = b; _msg = 6.5
func _thousands(v: int) -> String: return "%d,%03d" % [v / 1000, v % 1000]

func _process(dt: float) -> void:
	show_help -= dt; _msg -= dt; var s := size; var p := car.global_position; _mini.size = Vector2(210, 210); _mini.position = Vector2(26, s.y - 236); (_mini.material as ShaderMaterial).set_shader_parameter("centre", Vector2(p.x + 512, p.z + 512) / 1024.0)
	var b := minf(s.x, s.y) * 0.86; _big.size = Vector2(b, b); _big.position = (s - _big.size) / 2; _big.visible = big_map; _mini.visible = not big_map; queue_redraw(); _top.queue_redraw()

func _draw() -> void: pass

func _text(p: Vector2, t: String, sz: int, c: Color, w := -1.0, al := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	_top.draw_string_outline(ThemeDB.fallback_font, p, t, al, w, sz, 5, Color(0, 0, 0, 0.45 * c.a)); _top.draw_string(ThemeDB.fallback_font, p, t, al, w, sz, c)

func _marker(at: Vector2, p: Dictionary, names: bool) -> void:
	if p.done: _top.draw_circle(at, 6.5, Color(0.1, 0.08, 0.05)); _top.draw_circle(at, 5, GOLD)
	else: _top.draw_circle(at, 9, Color(0.1, 0.08, 0.05, 0.85)); _text(at + Vector2(-10, 6), "?", 17, WHITE, 20, HORIZONTAL_ALIGNMENT_CENTER)
	if names and p.done: _text(at + Vector2(11, 5), p.name, 14, WHITE)

func _arrow(at: Vector2, a: float, r: float) -> void:
	var f := Vector2(sin(a), -cos(a)); var l := Vector2(-f.y, f.x); _top.draw_colored_polygon([at + f * r * 1.35, at - f * r * .8 + l * r * .85, at - f * r * .35, at - f * r * .8 - l * r * .85], Color(0.85, 0.12, 0.06))

func _draw_top() -> void:
	var t := _top; var s := size; var fw := -car.global_transform.basis.z; var head := atan2(fw.x, -fw.z); var pos := car.global_position
	# dial
	var c := Vector2(s.x - 130, s.y - 120); t.draw_circle(c, 92, Color(0, 0, 0, 0.35)); var a0 := deg_to_rad(140); var a1 := deg_to_rad(400); var k := clampf(car.rpm / 7000.0, 0, 1)
	t.draw_arc(c, 80, a0, a1, 64, Color(1, 1, 1, 0.18), 7, true); t.draw_arc(c, 80, lerpf(a0, a1, 6200.0 / 7000.0), a1, 12, Color(0.9, 0.2, 0.12, 0.8), 7, true); t.draw_arc(c, 80, a0, lerpf(a0, a1, maxf(k, 0.02)), 64, GOLD, 7, true)
	_text(c + Vector2(-60, 12), "%d" % roundi(absf(car.speed) * 3.6), 48, WHITE, 120, HORIZONTAL_ALIGNMENT_CENTER); _text(c + Vector2(-60, 34), "km/h", 14, DIM, 120, HORIZONTAL_ALIGNMENT_CENTER); _text(c + Vector2(-60, 72), ["R", "N", "1", "2", "3", "4", "5"][car.gear], 26, GOLD, 120, HORIZONTAL_ALIGNMENT_CENTER)
	_text(c + Vector2(-190, 72), "4L" if car.low_range else "4H" if car.four_wd else "2H", 24, WHITE, 80, HORIZONTAL_ALIGNMENT_RIGHT); _text(c + Vector2(-230, 40), "%s m" % _thousands(explore.altitude(pos.y)), 16, DIM, 120, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(Vector2(s.x - 330, 44), "%d of %d places found" % [explore.count(), explore.places.size()], 20, WHITE, 300, HORIZONTAL_ALIGNMENT_RIGHT); _text(Vector2(s.x - 330, 68), "%d%% of the map seen   %.1f km" % [int(explore.seen_cached() * 100), explore.driven / 1000.0], 15, DIM, 300, HORIZONTAL_ALIGNMENT_RIGHT)
	# compass
	if not big_map:
		var w := 460.0; var o := Vector2(s.x / 2, 34); var fov := PI * 0.9; t.draw_rect(Rect2(o.x - w / 2, 14, w, 30), Color(0, 0, 0, 0.30))
		for i in 24:
			var d := wrapf(i * TAU / 24 - head, -PI, PI); var x := o.x + d / fov * w
			if absf(d) >= fov / 2: continue
			if i % 3 == 0: _text(Vector2(x - 20, 36), ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][i / 3], 17 if i % 6 == 0 else 13, WHITE if i % 6 == 0 else DIM, 40, HORIZONTAL_ALIGNMENT_CENTER)
			else: t.draw_line(Vector2(x, 26), Vector2(x, 34), DIM, 1.5)
		for p in explore.places:
			if not p.hint or p.done: continue
			var v := Vector2(p.x - pos.x, p.z - pos.z); var d := wrapf(atan2(v.x, -v.y) - head, -PI, PI); var x := o.x + clampf(d / fov, -.5, .5) * w; _marker(Vector2(x, 54), p, false)
			if v.length() < 300.0 and absf(d) < fov / 2: _text(Vector2(x - 30, 80), "%d m" % int(v.length()), 13, DIM, 60, HORIZONTAL_ALIGNMENT_CENTER)
		var mc := _mini.position + _mini.size / 2
		for p in explore.places:
			if not p.hint: continue
			var q := Vector2(p.x - pos.x, p.z - pos.z) / 1024.0 / 0.26 * 210.0
			if q.length() < 96.0: _marker(mc + q, p, false)
		_arrow(mc, head, 9); _text(mc + Vector2(-10, -90), "N", 14, WHITE, 20, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		var m := func(x: float, z: float) -> Vector2: return _big.position + Vector2(x + 512, z + 512) / 1024.0 * _big.size
		for p in explore.places: if p.hint: _marker(m.call(p.x, p.z), p, true)
		_arrow(m.call(pos.x, pos.z), head, 11); _text(_big.position + Vector2(18, 34), "Lookouts and high ground reveal where other places are.", 16, WHITE)
	if _msg > 0.0 and not big_map:
		var al := minf(1.0, _msg) * minf(1.0, (6.5 - _msg) * 3.0); var k2 := Color(0, 0, 0, 0.42 * al); var k0 := Color(0, 0, 0, 0); var y0 := s.y * .27 - 52; var y1 := s.y * .27 + 54; var cx := s.x / 2
		for sx in [-1.0, 1.0]: t.draw_polygon([Vector2(cx, y0), Vector2(cx + sx * 420, y0), Vector2(cx + sx * 420, y1), Vector2(cx, y1)], [k2, k0, k0, k2])
		_text(Vector2(0, s.y * .27), _title, 46, Color(1, 1, 1, al), s.x, HORIZONTAL_ALIGNMENT_CENTER); _text(Vector2(0, s.y * .27 + 34), _note, 20, Color(GOLD, al), s.x, HORIZONTAL_ALIGNMENT_CENTER)
	if show_help > 0.0 and not big_map:
		var al := clampf(show_help, 0, 1); var lines := ["W S  or  up down     drive, brake, reverse", "A D  or  left right     steer", "Space     handbrake", "M     map", "C     change camera     (drag the mouse to look around)", "T     2H / 4H / 4L     use 4L for steep climbs", "L     headlights", "R     back to the trail", "F     full screen", "H     show this again"]
		t.draw_rect(Rect2(24, 24, 500, 26 * lines.size() + 22), Color(0, 0, 0, 0.45 * al))
		for i in lines.size(): _text(Vector2(42, 56 + 26 * i), lines[i], 17, Color(1, 1, 1, 0.92 * al))
