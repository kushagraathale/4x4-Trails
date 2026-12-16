class_name RaceMenu extends CanvasLayer
## The race menu, the pause menu during a race, and the results.

var race: Race
var _shade: ColorRect
var _panel: PanelContainer
var _box: VBoxContainer
var _open: Button
var _rows: Array[Label] = []
var _kind := ""                                          # "", pick, pause or done
var _age := 0.0
const GOLD := Color(0.98, 0.80, 0.10)
const DIM := Color(1, 1, 1, 0.66)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS; layer = 5
	for k in [[&"ui_up", KEY_W], [&"ui_down", KEY_S]]: var e := InputEventKey.new(); e.physical_keycode = k[1]; InputMap.action_add_event(k[0], e)
	_open = Button.new(); _open.text = "Race  (G)"; _open.focus_mode = Control.FOCUS_NONE; _open.add_theme_font_size_override("font_size", 17); _open.add_theme_color_override("font_hover_color", GOLD); _open.add_theme_color_override("font_pressed_color", GOLD)
	for k in ["normal", "hover", "pressed"]: _open.add_theme_stylebox_override(k, StyleBoxEmpty.new())                    # the display draws the box behind it
	_open.pressed.connect(toggle); add_child(_open); _open.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT); _open.offset_left = -138; _open.offset_right = -30; _open.offset_top = 82; _open.offset_bottom = 118
	_shade = ColorRect.new(); _shade.color = Color(0, 0, 0, 0.35); _shade.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(_shade)
	var mid := CenterContainer.new(); mid.set_anchors_preset(Control.PRESET_FULL_RECT); _shade.add_child(mid); _panel = PanelContainer.new(); _panel.add_theme_stylebox_override("panel", _look(Color(0.055, 0.047, 0.035, 0.90), 12, 30)); mid.add_child(_panel)
	_box = VBoxContainer.new(); _box.custom_minimum_size = Vector2(470, 0); _box.add_theme_constant_override("separation", 10); _panel.add_child(_box); _shade.visible = false
	race.finished.connect(func() -> void: _show("done"))

func _look(c: Color, r: int, pad: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new(); s.bg_color = c; s.set_corner_radius_all(r); s.set_content_margin_all(pad)
	if pad < 20: s.content_margin_top = 8; s.content_margin_bottom = 8
	return s

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("race") or (_kind != "" and e.is_action_pressed("ui_cancel")): toggle(); get_viewport().set_input_as_handled()

func toggle() -> void:
	if _kind == "done": _act("leave")
	elif _kind != "": _act("close")
	else: _show("pause" if race.on() else "pick")

func _act(what: String) -> void:
	_shade.visible = false; _kind = ""; get_tree().paused = false
	match what:
		"clock": race.start(false)
		"versus": race.start(true)
		"again": race.start(race.versus)
		"leave": race.leave()

func _process(dt: float) -> void:
	_open.visible = not race.on() and _kind == ""; _age += dt
	if _kind == "done":
		_fill()
		if _age > 1.1 and _age - dt <= 1.1:                   # a moment's pause, so a key you are still holding does not skip the result
			for b in _box.find_children("*", "Button", true, false): b.disabled = false
			_first()

func _first() -> void: var b := _box.find_children("*", "Button", true, false); if b.size() > 0: (b[0] as Button).grab_focus()
func _label(t: String, sz: int, c := Color.WHITE) -> Label: var l := Label.new(); l.text = t; l.add_theme_font_size_override("font_size", sz); l.add_theme_color_override("font_color", c); return l
func _gap(h: int) -> void: var c := Control.new(); c.custom_minimum_size.y = h; _box.add_child(c)

func _button(title: String, note: String, what: String) -> void:
	var b := Button.new(); b.custom_minimum_size = Vector2(0, 74 if note != "" else 50); b.disabled = _kind == "done"; b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var v := VBoxContainer.new(); v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); v.offset_left = 20; v.offset_right = -20; v.alignment = BoxContainer.ALIGNMENT_CENTER; v.mouse_filter = Control.MOUSE_FILTER_IGNORE; v.add_theme_constant_override("separation", 1); var t := _label(title, 22); v.add_child(t); var s := _label(note, 16, DIM)
	if note != "": v.add_child(s)
	b.add_child(v); var lit := func(on: bool) -> void:
		for k in ["normal", "hover", "pressed", "disabled"]: b.add_theme_stylebox_override(k, _look(GOLD if on else Color(1, 1, 1, 0.09), 8, 14))
		t.add_theme_color_override("font_color", Color(.09, .07, .02) if on else Color.WHITE); s.add_theme_color_override("font_color", Color(.09, .07, .02, .85) if on else DIM)
	# the mouse takes the highlight only when it really moves
	lit.call(false); b.focus_entered.connect(lit.bind(true)); b.focus_exited.connect(lit.bind(false)); b.gui_input.connect(func(e: InputEvent) -> void: if e is InputEventMouseMotion and e.relative.length() > 0.5 and not b.disabled and not b.has_focus(): b.grab_focus()); b.pressed.connect(_act.bind(what)); _box.add_child(b)

func _show(kind: String) -> void:
	_kind = kind; _age = 0.0; _rows.clear()
	for c in _box.get_children(): _box.remove_child(c); c.queue_free()
	var best := "Your best is %s." % Race.text(race.best) if race.best > 0.0 else "Gold is %s or faster." % Race.text(Race.MEDALS[0][1])
	var names := "%s, %s and %s" % Race.RIVALS.map(func(r: Dictionary) -> String: return r.name)
	if kind == "pick":
		_box.add_child(_label("Race", 40)); _box.add_child(_label("One lap of the trail, %.1f km." % (race.n * 2 / 1000.0), 17, DIM)); _gap(6)
		_button("Race the clock", best, "clock"); _button("Race 3 drivers", "Against %s.%s" % [names, " Your best is %s." % Race.ordinal(race.best_place) if race.best_place > 0 else ""], "versus"); _button("Keep exploring", "", "close")
	elif kind == "pause":
		_box.add_child(_label("Paused", 40)); _gap(6); _button("Carry on", "", "close"); _button("Start again", "", "again"); _button("Leave the race", "Back to where you were exploring.", "leave")
	else: _results(best)
	_shade.color.a = 0.35 if kind != "done" else 0.0; _shade.visible = true
	if kind != "done": get_tree().paused = true; _first()

func _results(_best: String) -> void:
	var t := race.you.time; var m := race.medal(t)
	if race.versus:
		var p := race.place(); _box.add_child(_label("You won" if p == 1 else "You finished " + Race.ordinal(p), 40, GOLD if p == 1 else Color.WHITE)); _gap(2)
		for k in 4:
			var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 14)
			for w in [34, 250, 120]: var l := _label("", 20); l.custom_minimum_size.x = w; h.add_child(l); _rows.append(l)
			_rows[-1].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; _rows[-1].size_flags_horizontal = Control.SIZE_EXPAND_FILL; _box.add_child(h)
		_fill()
	else:
		_box.add_child(_label(Race.text(t), 52, GOLD if m == "Gold" else Color.WHITE)); _box.add_child(_label("%s%s" % [m + " medal" if m != "" else "No medal this time", ", and a new best lap" if race.new_best else ".  Your best is %s" % Race.text(race.best)], 20)); _gap(2)
		for q in Race.MEDALS:
			var h := HBoxContainer.new(); var got: bool = t <= q[1]; var a := _label(q[0], 20, GOLD if got else DIM); a.custom_minimum_size.x = 150; h.add_child(a); h.add_child(_label("%s or faster" % Race.text(q[1]), 20, Color.WHITE if got else DIM)); _box.add_child(h)
	_gap(8); _button("Race again" if race.versus else "Try again", "", "again"); _button("Race the clock" if race.versus else "Race 3 drivers", "", "clock" if race.versus else "versus"); _button("Keep exploring", "", "leave")

func _fill() -> void:                                      # the table fills in as the others cross the line
	if _rows.is_empty(): return
	var s := race.standings()
	for k in mini(4, s.size()):
		var r := s[k]; var c := GOLD if r == race.you else Color.WHITE; _rows[k * 3].text = str(k + 1); _rows[k * 3 + 1].text = r.name; _rows[k * 3 + 2].text = Race.text(r.time) if r.time >= 0.0 else "still driving"
		for j in 3: _rows[k * 3 + j].add_theme_color_override("font_color", c if r.time >= 0.0 else Color(c, 0.6))
