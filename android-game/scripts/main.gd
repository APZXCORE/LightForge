extends Node
## Screens and flow: connect, lobby, match, results.
var ui: CanvasLayer
var screen: Control
var theme := Theme.new()
var font: Font
var stage: Node3D
var cam: Camera3D
var arena: Arena
var hud: Hud
var ar: ArStage
var lobby := {}
var practice
var use_ar := false
var in_match := false
var toast: Label
var list: VBoxContainer
var state_text: Label
var players_box: VBoxContainer
var auto := {}

func _ready() -> void:
	get_tree().auto_accept_quit = false
	_theme()
	stage = Node3D.new(); add_child(stage)
	_world()
	ui = CanvasLayer.new(); add_child(ui)
	Net.message.connect(_message); Net.status.connect(_say); Net.found.connect(_servers)
	_quality(); arena.killed.connect(func(n): if hud: hud.celebrate(n))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--auto=") and OS.is_debug_build(): auto = {"to": a.trim_prefix("--auto="), "t": 0.0, "shots": 0, "hits": 0, "hurt": 0}
	home()
	if "--screens" in OS.get_cmdline_user_args() and OS.is_debug_build(): _screens(); return
	if "--tour" in OS.get_cmdline_user_args() and OS.is_debug_build(): _tour(); return
	if not auto.is_empty(): Net.join(auto.to.get_slice(":", 0), int(auto.to.get_slice(":", 1)))
	_deep_link()
func _notification(w: int) -> void:
	if w == NOTIFICATION_WM_CLOSE_REQUEST or w == NOTIFICATION_WM_GO_BACK_REQUEST:
		if Net.online: _exit_match()
		else: _stop_practice(); get_tree().quit()
	elif w == NOTIFICATION_APPLICATION_RESUMED: _deep_link()
var _last_link := ""
func _deep_link() -> void:
	if not Engine.has_singleton("AndroidRuntime"): return
	var act = Engine.get_singleton("AndroidRuntime").getActivity()
	var link = act.getIntent().getDataString() if act else null
	if link is String and link != _last_link and link.begins_with("lightforge://"): _last_link = link; Net.join_link(link)

# ---- Look ----
const FLAME := Color("ff8a1f")
const GOLD := Color("ffc53a")
const COAL := Color(0.055, 0.045, 0.045, 0.88)
var heavy: Font
var room3d: Showroom
func _slab(bg: Color, lean := 0.0, pad := 12, edge := Color(0, 0, 0, 0), left := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new(); s.bg_color = bg; s.skew = Vector2(lean, 0); s.set_content_margin_all(pad); s.border_color = edge; s.border_width_left = left; s.anti_aliasing = true
	return s
func _theme() -> void:
	font = load("res://assets/fonts/body.woff2"); heavy = load("res://assets/fonts/heavy.woff2")
	theme.default_font = font; theme.default_font_size = 22
	theme.set_color("font_color", "Label", Color("f6efe6"))
	for st in [["normal", COAL], ["hover", Color(0.16, 0.11, 0.09, 0.94)], ["pressed", FLAME], ["hover_pressed", FLAME], ["disabled", Color(0.06, 0.05, 0.05, 0.55)], ["focus", Color(0, 0, 0, 0)]]: theme.set_stylebox(st[0], "Button", _slab(st[1], 0.14, 12, Color(FLAME, 0.7), 0 if st[0] in ["focus", "disabled"] else 3))
	for st in ["font_pressed_color", "font_hover_pressed_color"]: theme.set_color(st, "Button", Color("1c0d02"))
	for st in ["normal", "focus"]: theme.set_stylebox(st, "LineEdit", _slab(Color(0, 0, 0, 0.7), 0, 12, FLAME if st == "focus" else Color(1, 1, 1, 0.25), 3))
	theme.set_stylebox("panel", "PanelContainer", _slab(COAL, 0, 18))
func label(t: String, sz := 22, c := Color("f6efe6"), bold := false) -> Label:
	var l := Label.new(); l.text = t; l.add_theme_font_size_override("font_size", sz); l.add_theme_color_override("font_color", c); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if not bold else TextServer.AUTOWRAP_OFF
	if bold: l.add_theme_font_override("font", heavy); l.add_theme_constant_override("outline_size", 6); l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	return l
func button(t: String, go: Callable, main := false) -> Button:
	var b := Button.new(); b.text = t; b.custom_minimum_size.y = 54; b.pressed.connect(func(): Sfx.play("tap"); go.call()); b.add_theme_font_override("font", heavy); b.add_theme_font_size_override("font_size", 24)
	if main:
		for st in ["normal", "hover", "pressed", "hover_pressed"]: b.add_theme_stylebox_override(st, _slab(Color(0, 0, 0, 0), 0.14, 14))
		for st in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]: b.add_theme_color_override(st, Color("fff6e0"))
		b.add_theme_constant_override("outline_size", 8); b.add_theme_color_override("font_outline_color", Color("5a1600")); b.add_theme_font_size_override("font_size", 30); b.add_child(_burning())
	return b
## Animated fire behind the main action, leaning like the rest of the interface.
func _burning() -> ColorRect:
	var r := ColorRect.new(); r.show_behind_parent = true; r.mouse_filter = Control.MOUSE_FILTER_IGNORE; r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); r.offset_top = -16
	var s := Shader.new(); s.code = """shader_type canvas_item;
float h(vec2 p){ return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float n(vec2 p){ vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment(){
	vec2 u = UV; float lean = (1.0 - u.y) * 0.05; float x = u.x - lean + 0.02; float inside = smoothstep(0.0, 0.012, x) * smoothstep(0.0, 0.012, 0.97 - x);
	float f = n(vec2(u.x * 9.0, u.y * 2.6 + TIME * 2.3)) * 0.6 + n(vec2(u.x * 21.0, u.y * 5.0 + TIME * 3.8)) * 0.4;
	float body = step(0.24, u.y); float tongue = smoothstep(0.24 - f * 0.34, 0.26, u.y);
	vec3 c = mix(vec3(0.86, 0.16, 0.02), vec3(1.0, 0.72, 0.16), clamp(f * 1.15 + (u.y - 0.45) * 0.35, 0.0, 1.0));
	COLOR = vec4(c, max(body, tongue * 0.9) * inside);
}"""
	r.material = ShaderMaterial.new(); r.material.shader = s
	return r
func column(gap := 12) -> VBoxContainer: var v := VBoxContainer.new(); v.add_theme_constant_override("separation", gap); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; return v
func row(gap := 12) -> HBoxContainer: var h := HBoxContainer.new(); h.add_theme_constant_override("separation", gap); return h
func grow(c: Control, much := 1.0) -> Control: c.size_flags_horizontal = Control.SIZE_EXPAND_FILL; c.size_flags_stretch_ratio = much; return c
func space() -> Control: var c := Control.new(); c.size_flags_vertical = Control.SIZE_EXPAND_FILL; c.size_flags_horizontal = Control.SIZE_EXPAND_FILL; c.mouse_filter = Control.MOUSE_FILTER_IGNORE; return c
func panel(inside: Control, stretch := 1.0) -> PanelContainer:
	var p := PanelContainer.new(); grow(p, stretch); p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var s := ScrollContainer.new(); s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; p.add_child(s); s.add_child(inside); grow(inside)
	return p
func fresh() -> MarginContainer:
	if screen: screen.queue_free()
	list = null; state_text = null; players_box = null; weapons_box = null
	var m := MarginContainer.new(); m.theme = theme; m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var safe := DisplayServer.get_display_safe_area(); var win := DisplayServer.window_get_size(); var k := 1280.0 / maxf(1, win.x)
	for s in [["margin_left", maxf(26, safe.position.x * k)], ["margin_right", maxf(26, (win.x - safe.end.x) * k if OS.has_feature("mobile") else 0.0)], ["margin_top", 18], ["margin_bottom", 18]]: m.add_theme_constant_override(s[0], int(s[1]))
	ui.add_child(m); screen = m
	return m
func _stage_on(on: bool) -> void:
	if on and room3d == null: room3d = Showroom.new(); stage.add_child(room3d); room3d.icons_ready.connect(_weapons); room3d.take_photos()
	if room3d: room3d.visible = on; room3d.set_process(on)
	arena.visible = not on; stage.get_node("Sun").visible = not on
	var env: Environment = stage.get_node("Env").environment
	if on: env.background_mode = Environment.BG_COLOR; env.background_color = Color("120b0a"); env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color("8a6a5c"); env.ambient_light_energy = 0.55; env.fog_enabled = false; env.tonemap_exposure = 1.0; _dress()
func _dress() -> void: if room3d: room3d.show_fighter(Look.PEOPLE[Prefs.data.avatar % 4], Prefs.data.secondary if tab == "secondary" else Prefs.data.primary)
func _say(t: String, bad: bool) -> void:
	if state_text: state_text.text = t; state_text.add_theme_color_override("font_color", Color("ff9b86") if bad else GOLD)
	elif t != "" and hud: hud.blocked = t if bad and Net.session != "" else ""
func _unhandled_input(e: InputEvent) -> void:
	if room3d and room3d.visible and (e is InputEventScreenDrag or e is InputEventMouseMotion and e.button_mask & 1): room3d.spin += e.relative.x * 0.009

# ---- Connect ----
func home() -> void:
	in_match = false; use_ar = ArStage.available() and Prefs.data.play == "ar"; tab = "primary"
	var m := fresh(); _stage_on(true); Net.search(true)
	var h := row(20); m.add_child(h)
	var left := column(10); h.add_child(left); left.size_flags_stretch_ratio = 1.15
	var title := label("LIGHTFORGE", 82, GOLD, true); left.add_child(title)
	left.add_child(label("LV %d     %d wins     %d eliminations" % [Prefs.level(), Prefs.data.wins, Prefs.data.kills], 22))
	left.add_child(space()); left.add_child(_modes())
	var r := row(10); left.add_child(r)
	if ClassDB.class_exists("PracticeServer"): r.add_child(grow(button("SOLO VS BOTS", _practice)))
	r.add_child(grow(button("SETTINGS", settings)))
	h.add_child(grow(space(), 0.75))
	var right := column(10); var p := panel(right, 1.35); h.add_child(p)
	right.add_child(label("JOIN A GAME", 36, GOLD, true))
	var name_edit := _edit(Prefs.data.name, "Your name", 16); name_edit.text_changed.connect(func(t): Prefs.put("name", t)); right.add_child(name_edit)
	list = column(8); right.add_child(list); _servers(Net.servers.values())
	right.add_child(label("Or type the address shown on the laptop", 20, Look.MIST))
	var line := row(8); right.add_child(line)
	var ip := _edit(Prefs.data.host, "192.168.1.20"); grow(ip, 2.0); ip.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
	var port := _edit(str(Prefs.data.port), "Port", 5); port.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER; port.custom_minimum_size.x = 92
	var code := _edit("", "Code, if asked", 6); code.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER; code.custom_minimum_size.x = 140
	for x in [ip, port, code]: line.add_child(x)
	var gap := Control.new(); gap.custom_minimum_size.y = 10; right.add_child(gap)
	var go := button("CONNECT", func():
		if ip.text.begins_with("lightforge://"): Net.join_link(ip.text); return
		Prefs.put("host", ip.text.strip_edges()); Prefs.put("port", int(port.text)); Net.join(ip.text, int(port.text), code.text), true); go.custom_minimum_size.y = 64; right.add_child(go)
	state_text = label("", 20, GOLD); right.add_child(state_text)
func _modes() -> Control:
	var r := row(12); var g := ButtonGroup.new(); var ok := ArStage.available()
	for x in [["3d", "3D GAME", "Third-person shooter"], ["ar", "AR GAME", "Fight in your own room" if ok else "Needs an ARCore phone"]]:
		var b := button("%s\n%s" % [x[1], x[2]], func(): Prefs.put("play", x[0]); use_ar = ok and x[0] == "ar"); b.toggle_mode = true; b.button_group = g; b.custom_minimum_size.y = 84; grow(b)
		b.disabled = x[0] == "ar" and not ok; b.button_pressed = (x[0] == "ar") == use_ar; r.add_child(b)
	return r
func _edit(t: String, hint: String, most := 0) -> LineEdit:
	var e := LineEdit.new(); e.text = t; e.placeholder_text = hint; e.max_length = most; e.custom_minimum_size.y = 50; return e
func _servers(found: Array) -> void:
	if list == null: return
	for c in list.get_children(): c.queue_free()
	if found.is_empty(): list.add_child(label("Looking for games on this Wi-Fi. Start the server on the laptop and it shows up here.", 20, Look.MIST))
	for s in found:
		list.add_child(button("%s     %d playing" % [s.name, s.players], func():
			if s.code: Prefs.put("host", s.host); Prefs.put("port", s.port); home(); _say("%s needs its code. Enter it and press Connect." % s.name, false)
			else: Net.join(s.host, s.port)))
func _practice() -> void:
	_stop_practice()
	practice = ClassDB.instantiate("PracticeServer")
	var err: String = practice.start(JSON.stringify({"name": "Practice", "room": {"mode": "battle_royale", "map": "neon_city", "bots": 11, "difficulty": "normal", "max_players": 1, "time_limit": 240, "score_limit": 15}}), "")
	if err != "": _say(err, true)
	else: Net.join("127.0.0.1", practice.port())
func _stop_practice() -> void:
	if practice: practice.stop()
	practice = null
func settings() -> void:
	var m := fresh(); var v := column(10); m.add_child(panel(v))
	var top := row(); v.add_child(top); var t := label("SETTINGS", 40, GOLD, true); top.add_child(grow(t)); var done := button("DONE", home, true); done.custom_minimum_size.x = 180; top.add_child(done)
	v.add_child(button("EDIT CONTROLS: MOVE, RESIZE, FINGER LAYOUTS", edit_controls))
	for s in [["sound", "Sound", 0.0, 1.0], ["music", "Music", 0.0, 1.0], ["look_speed", "Look speed", 0.3, 2.5]]:
		var r := row(); v.add_child(r); var l := label(s[1]); l.custom_minimum_size.x = 220; r.add_child(l); r.add_child(_slider(s[0], s[2], s[3], Sfx.apply))
	for s in [["left_handed", "Left-handed"], ["aim_assist", "Aim assist"], ["vibrate", "Vibration"]]: v.add_child(_choice(s[1], ["Off", "On"], s[0], func(): pass))
	v.add_child(_choice("3D camera", ["Third person", "Top down"], "view3d", func(): pass)); v.add_child(_choice("AR style", ["Around you", "On a table"], "ar_style", func(): pass))
	v.add_child(_choice("Graphics", ["Low", "Medium", "High", "Ultra"], "quality", _quality)); v.add_child(_choice("AR table size", ["Tabletop", "Floor", "Room (experimental)"], "arena", func(): pass))
func _slider(key: String, lo: float, hi: float, then: Callable) -> HSlider:
	var h := HSlider.new(); h.min_value = lo; h.max_value = hi; h.step = 0.05; h.value = Prefs.data[key]; grow(h); h.custom_minimum_size.y = 40; h.value_changed.connect(func(x): Prefs.put(key, x); then.call()); return h
func _choice(t: String, names: Array, key: String, then: Callable) -> Control:
	var r := row(8); var l := label(t); l.custom_minimum_size.x = 220; r.add_child(l); var g := ButtonGroup.new(); var flag: bool = Prefs.data[key] is bool
	for i in names.size():
		var b := button(names[i], func(): Prefs.put(key, i == 1 if flag else i); then.call()); b.toggle_mode = true; b.button_group = g; b.button_pressed = (int(Prefs.data[key]) == i); grow(b); r.add_child(b)
	return r
## Drag any control where your fingers want it.
func edit_controls() -> void:
	var m := fresh(); m.mouse_filter = Control.MOUSE_FILTER_IGNORE; if room3d: room3d.visible = false
	var e := Hud.new(); e.theme = theme; e.editing = true; e.arena = arena; m.add_child(e)
	var bar := row(8); bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER; bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var v := column(8); v.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; v.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; v.custom_minimum_size.x = 560; m.add_child(v)
	v.add_child(bar)
	for n in [2, 3, 4]: bar.add_child(button("%d FINGER" % n, func(): e.preset(n)))
	bar.add_child(button("SAVE", func(): e.keep(); if room3d: room3d.visible = true; settings(), true))
	var r := row(); v.add_child(r); var l := label("Size"); l.custom_minimum_size.x = 100; r.add_child(l); var s := HSlider.new(); s.min_value = 0.5; s.max_value = 1.8; s.step = 0.05; s.value = 1; grow(s); s.custom_minimum_size.y = 40; r.add_child(s); s.value_changed.connect(func(x): e.resize_picked(x)); e.picked_one.connect(func(k): s.set_value_no_signal(k))
	var o := row(); v.add_child(o); var ol := label("Visibility"); ol.custom_minimum_size.x = 100; o.add_child(ol); o.add_child(_slider("hud_alpha", 0.2, 1.0, func(): pass))
	var tip := label("Drag a button to move it. Tap one, then use the slider to resize it.", 20, Look.MIST); v.add_child(tip)

# ---- Lobby ----
var tab := "primary"
var weapons_box: VBoxContainer
var weapon_info := {}
func leading() -> bool: return lobby.get("leader") != null and int(lobby.leader) == Net.me
func room() -> void:
	Net.search(false)
	var royale: bool = lobby.get("mode") == "battle_royale"
	if royale and tab in ["primary", "secondary"]: tab = "ability"
	elif not royale and tab == "ability": tab = "primary"
	var m := fresh(); _stage_on(true)
	var h := row(16); m.add_child(h)
	var left := column(8); left.custom_minimum_size.x = 452; left.size_flags_horizontal = Control.SIZE_FILL; h.add_child(left)
	var plate := PanelContainer.new(); plate.add_theme_stylebox_override("panel", _slab(COAL, 0.14, 10, FLAME, 6)); left.add_child(plate); var pr := row(14); plate.add_child(pr); pr.add_child(label("LV %d" % Prefs.level(), 28, GOLD, true)); pr.add_child(grow(label(Prefs.data.name, 28, Color.WHITE, true)))
	var tabs := row(6); left.add_child(tabs); var g := ButtonGroup.new()
	for t in [["primary", "MAIN"], ["secondary", "ALT"], ["ability", "POWER"], ["avatar", "FIGHTER"]]:
		if royale and t[0] in ["primary", "secondary"]: continue
		var b := button(t[1], func(): tab = t[0]; _weapons(); _dress()); b.toggle_mode = true; b.button_group = g; b.button_pressed = tab == t[0]; grow(b); b.custom_minimum_size.y = 46; tabs.add_child(b)
	weapons_box = column(8); weapons_box.size_flags_vertical = Control.SIZE_EXPAND_FILL; left.add_child(weapons_box); _weapons()
	h.add_child(space())
	var right := column(8); right.custom_minimum_size.x = 372; right.size_flags_horizontal = Control.SIZE_FILL; h.add_child(right)
	var top := row(8); right.add_child(top); top.add_child(space()); top.add_child(button("LEAVE", _exit_match))
	right.add_child(_match_card())
	players_box = column(5); var sc := ScrollContainer.new(); sc.size_flags_vertical = Control.SIZE_EXPAND_FILL; sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; sc.add_child(players_box); right.add_child(sc)
	var modes := _modes(); right.add_child(modes); for b in modes.get_children(): b.custom_minimum_size.y = 62; b.add_theme_font_size_override("font_size", 18)
	state_text = label("", 20, GOLD); right.add_child(state_text)
	var gap := Control.new(); gap.custom_minimum_size.y = 6; right.add_child(gap)
	var ready := button("START", func(): pass, true); ready.custom_minimum_size.y = 84; ready.add_theme_font_size_override("font_size", 50); ready.toggle_mode = true
	ready.toggled.connect(func(x): Net.send({"t": "ready", "ready": x}); ready.text = "READY" if x else "START"); right.add_child(ready); _players()
## Mode and map, with a picture drawn from the real layout. The leader taps to change them.
func _match_card() -> Control:
	var b := button("", _pick_match); b.custom_minimum_size.y = 122; b.disabled = not leading()
	var r := row(12); r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12); r.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(r)
	var pic := _map_picture(lobby.get("map", "neon_city")); pic.custom_minimum_size = Vector2(98, 98); r.add_child(pic)
	var v := column(0); v.mouse_filter = Control.MOUSE_FILTER_IGNORE; r.add_child(v)
	v.add_child(label("4V4 TEAMS" if lobby.get("mode") == "team_deathmatch" else Look.title(lobby.get("mode", "")).to_upper(), 32, GOLD, true)); v.add_child(label(Look.title(lobby.get("map", "")), 24)); v.add_child(label("Tap to change" if leading() else "The leader picks", 19, Look.MIST))
	return b
func _map_picture(id: String) -> Control:
	var c := Control.new(); c.mouse_filter = Control.MOUSE_FILTER_IGNORE; var walls: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/maps.json")).get(id, []); var t: Dictionary = Props.THEMES.get(id, Props.THEMES.neon_city)
	c.draw.connect(func():
		var s := minf(c.size.x, c.size.y); var k := s / 40.0; var o := c.size / 2
		c.draw_rect(Rect2(o - Vector2(s, s) / 2, Vector2(s, s)), t.dirt.lightened(0.12)); c.draw_circle(o, 3.5 * k, Color(FLAME, 0.7))
		for w in walls: var q := Rect2(o + Vector2(w.x - w.hx, w.y - w.hy) * k, Vector2(w.hx, w.hy) * 2 * k); c.draw_rect(Rect2(q.position + Vector2(2, 2), q.size), Color(0, 0, 0, 0.5)); c.draw_rect(q, Look.MAPS[id][0].lightened(0.15)))
	return c
func _pick_match() -> void:
	var m := fresh(); var v := column(10); m.add_child(panel(v)); var pick := {"mode": lobby.mode, "map": lobby.map, "bots": int(lobby.bots), "difficulty": lobby.difficulty}
	var top := row(); v.add_child(top); top.add_child(grow(label("CHOOSE YOUR MATCH", 40, GOLD, true))); var ok := button("PLAY THIS", func(): Net.send({"t": "setup", "mode": pick.mode, "map": pick.map, "bots": pick.bots, "difficulty": pick.difficulty}); room(), true); ok.custom_minimum_size.x = 240; top.add_child(ok)
	var g := GridContainer.new(); g.columns = 4; v.add_child(g); var bg := ButtonGroup.new()
	for id in ["battle_royale", "team_deathmatch", "free_for_all", "survival", "king_of_the_arena", "core_rush", "infection", "reactor_defense"]:
		var b := button("4V4 TEAMS" if id == "team_deathmatch" else Look.title(id).to_upper(), func(): pick.mode = id; if id == "battle_royale" and pick.bots < 8: pick.bots = 11); b.toggle_mode = true; b.button_group = bg; b.button_pressed = pick.mode == id; grow(b); b.custom_minimum_size.y = 64; g.add_child(b)
	v.add_child(label("MAP", 28, GOLD, true)); var mg := row(8); v.add_child(mg); var mb := ButtonGroup.new()
	for id in Look.MAPS:
		var b := button("", func(): pick.map = id); b.toggle_mode = true; b.button_group = mb; b.button_pressed = pick.map == id; grow(b); b.custom_minimum_size.y = 172; var c := column(4); c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12); c.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(c); var p := _map_picture(id); p.size_flags_vertical = Control.SIZE_EXPAND_FILL; c.add_child(p); var l := label(Look.title(id), 19); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; c.add_child(l); mg.add_child(b)
	for q in [["Bots", ["None", "3", "7", "11"], [0, 3, 7, 11], "bots"], ["Bot skill", ["Easy", "Normal", "Hard", "Extreme"], ["easy", "normal", "hard", "extreme"], "difficulty"]]:
		var r := row(8); v.add_child(r); var l := label(q[0]); l.custom_minimum_size.x = 130; r.add_child(l); var qg := ButtonGroup.new()
		for i in 4: var b := button(q[1][i], func(): pick[q[3]] = q[2][i]); b.toggle_mode = true; b.button_group = qg; b.button_pressed = pick[q[3]] == q[2][i]; grow(b); r.add_child(b)
func _weapons() -> void:
	if weapons_box == null: return
	for c in weapons_box.get_children(): c.queue_free()
	var g := GridContainer.new(); g.columns = 3 if tab in ["primary", "secondary"] else 1; g.add_theme_constant_override("h_separation", 6); g.add_theme_constant_override("v_separation", 6); weapons_box.add_child(g); var group := ButtonGroup.new()
	var add := func(id, title: String, icon: Texture2D, tint: Color, on: bool, tall: int, go: Callable):
		var b := button("", go); b.toggle_mode = true; b.button_group = group; b.button_pressed = on; b.custom_minimum_size.y = tall; grow(b)
		for st in ["pressed", "hover_pressed"]: b.add_theme_stylebox_override(st, _slab(Color(0.36, 0.16, 0.03, 0.95), 0.0, 8, GOLD, 6))
		for st in ["normal", "hover"]: b.add_theme_stylebox_override(st, _slab(Color(tint.darkened(0.8), 0.9), 0.0, 8, Color(tint, 0.8), 3))
		if icon: var t := TextureRect.new(); t.texture = icon; t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); t.offset_bottom = -20; t.offset_top = 2; t.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(t)
		var l := label(title, 19 if icon or g.columns == 3 else 24); l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE if g.columns == 3 else Control.PRESET_FULL_RECT); l.offset_left = 10; l.offset_right = -6
		if g.columns == 3: l.offset_top = -27
		else: l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(l); g.add_child(b)
	match tab:
		"primary", "secondary":
			for id in Look.WEAPONS: add.call(id, Look.WEAPONS[id][0], Showroom.icons.get(id), Look.WEAPONS[id][1], Prefs.data[tab] == id, 92, func(): Prefs.put(tab, id); _loadout(); _dress(); _weapons.call_deferred())
			var id: String = Prefs.data[tab]; var w: Dictionary = weapon_info.get(id, {}); weapons_box.add_child(label(Look.WEAPONS[id][2], 20))
			if not w.is_empty():
				var burst := float({"prism_scatter": 8, "seeker_swarm": 2}.get(id, 1))
				for s in [["Damage", w.damage * burst / 65.0], ["Fire rate", 0.09 / w.interval], ["Range", w.range / 45.0], ["Beats armour", w.pierce]]:
					var r := row(10); weapons_box.add_child(r); var l := label(s[0], 19, Look.MIST); l.custom_minimum_size.x = 112; r.add_child(l); var p := ProgressBar.new(); p.max_value = 1; p.value = clampf(sqrt(s[1]), 0.04, 1); p.show_percentage = false; grow(p); p.custom_minimum_size.y = 9; p.size_flags_vertical = Control.SIZE_SHRINK_CENTER; p.add_theme_stylebox_override("background", _slab(Color(1, 1, 1, 0.12), 0, 0)); p.add_theme_stylebox_override("fill", _slab(FLAME, 0, 0)); r.add_child(p)
		"ability":
			for id in Look.ABILITIES: add.call(id, "%s\n%s" % [Look.ABILITIES[id][0].to_upper(), Look.ABILITIES[id][1]], null, Color("a98cff"), Prefs.data.ability == id, 74, func(): Prefs.put("ability", id); _loadout())
			if lobby.get("mode") == "battle_royale": weapons_box.add_child(label("Everyone drops in with a Photon Blaster. Better guns are on the ground, so go and find one.", 20, GOLD))
		"avatar":
			for i in 4: add.call(i, ["SHADOW", "VANGUARD", "BRAWLER", "ARCANIST"][i], null, FLAME, Prefs.data.avatar == i, 74, func(): Prefs.put("avatar", i); Net.send({"t": "avatar", "avatar": i}); _dress())
func _loadout() -> void: Net.send({"t": "loadout", "primary": Prefs.data.primary, "secondary": Prefs.data.secondary, "ability": Prefs.data.ability})
func _players() -> void:
	if players_box == null: return
	for c in players_box.get_children(): c.queue_free()
	var people: Array = lobby.get("players", []); var teams: bool = lobby.get("mode") == "team_deathmatch"
	var line := func(p: Dictionary, tint: Color, into: Container):
		var s := PanelContainer.new(); s.add_theme_stylebox_override("panel", _slab(COAL, 0.0, 7, tint, 5)); var r := row(6); s.add_child(r); var n := label(p.name, 22, GOLD if int(p.id) == Net.me else Color.WHITE); n.autowrap_mode = TextServer.AUTOWRAP_OFF; n.clip_text = true; r.add_child(grow(n))
		var st := label("LEADER" if lobby.get("leader") != null and int(lobby.leader) == int(p.id) and not p.ready else ("AWAY" if not p.connected else ("READY" if p.ready else "")), 19, Color("8fe6b4") if p.ready else GOLD); st.autowrap_mode = TextServer.AUTOWRAP_OFF; r.add_child(st); into.add_child(s)
	if not teams:
		for p in people: line.call(p, FLAME, players_box)
	else:
		var r := row(8); players_box.add_child(r)
		for t in [1, 2]:
			var tint := Color("4fa8ff") if t == 1 else Color("ff5a3c"); var c := column(5); r.add_child(c); var join := button(["", "AZURE", "EMBER"][t], func(): Net.send({"t": "team", "team": t})); join.custom_minimum_size.y = 42; c.add_child(join); var on := 0
			for p in people: if int(p.team) == t: line.call(p, tint, c); on += 1
			for i in 4 - on: var e := PanelContainer.new(); e.add_theme_stylebox_override("panel", _slab(Color(0, 0, 0, 0.45), 0.0, 7, Color(tint, 0.35), 5)); e.add_child(label("Bot" if int(lobby.get("bots", 0)) > 0 else "Open", 20, Color(1, 1, 1, 0.4))); c.add_child(e)
		for p in people: if int(p.team) == 0: line.call(p, FLAME, players_box)
	if state_text: state_text.text = "Tap a team to join it. Starts when everyone is ready." if teams else "Starts when everyone is ready."

# ---- Match ----
func _world() -> void:
	cam = Camera3D.new(); cam.fov = 52; cam.far = 160; stage.add_child(cam)
	var e := WorldEnvironment.new(); var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color("070914"); env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color("7d8cc4"); env.ambient_light_energy = 0.7
	env.glow_enabled = true; env.glow_intensity = 0.7; env.glow_bloom = 0.08; env.glow_hdr_threshold = 0.95; env.tonemap_mode = Environment.TONE_MAPPER_FILMIC; e.environment = env; e.name = "Env"; stage.add_child(e)
	var sun := DirectionalLight3D.new(); sun.name = "Sun"; sun.rotation = Vector3(-0.95, 0.6, 0); sun.light_color = Color("cfdcff"); sun.light_energy = 1.3; stage.add_child(sun)
	arena = Arena.new(); stage.add_child(arena)
	arena.build({"id": "neon_city", "half": 20.0, "walls": [{"x": -10, "y": -10, "hx": 2.5, "hy": 2.5, "h": 4}, {"x": 10, "y": 10, "hx": 2.5, "hy": 2.5, "h": 4}, {"x": -10, "y": 3, "hx": 2, "hy": 3, "h": 3}, {"x": 10, "y": -3, "hx": 2, "hy": 3, "h": 3}], "zone_radius": 3.5}, ""); Props.light(stage, "neon_city")
func _quality() -> void:
	var q: int = Prefs.data.quality; get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_4X][q]; get_viewport().scaling_3d_scale = [0.65, 0.85, 1.0, 1.0][q]
	stage.get_node("Sun").shadow_enabled = q >= 1; stage.get_node("Env").environment.glow_enabled = q >= 1; Engine.max_fps = 60
func _start(m: Dictionary) -> void:
	in_match = true
	_end_ar(); _stage_on(false)
	if arena.get_parent() == null: stage.add_child(arena)
	arena.transform = Transform3D.IDENTITY; arena.build(m.map, m.mode); arena.around.visible = not use_ar; Props.light(stage, m.map.id); arena.weapon_info = weapon_info
	if hud: hud.queue_free()
	fresh(); hud = Hud.new(); hud.arena = arena; hud.theme = theme; hud.set_meta("mode", m.mode); hud.set_meta("walls", m.map.walls); hud.to_arena = _to_arena; hud.project = _project; hud.ahead = _ahead; hud.style = ("around" if Prefs.data.ar_style == 0 else "stick") if use_ar else ("look" if Prefs.data.view3d == 0 else "stick"); hud.leave_pressed.connect(_ask_leave)
	ui.add_child(hud)
	screen.queue_free(); screen = null
	if use_ar: _begin_ar()
func _to_arena(v: Vector2) -> Vector2:
	var c := ar.camera() if ar else cam; var f := -c.global_basis.z; f.y = 0
	if f.length() < 0.05: f = c.global_basis.y; f.y = 0
	var r := c.global_basis.x; r.y = 0
	var w := arena.global_basis.orthonormalized().inverse() * (r.normalized() * v.x - f.normalized() * v.y)
	return Vector2(w.x, w.z).normalized() * minf(1, v.length())
func _project(p: Vector3) -> Vector2:
	if ar: return ar.project(p)
	return cam.unproject_position(p) if not cam.is_position_behind(p) else Vector2.INF
## Over-the-shoulder camera that slides in when a wall is behind you.
func _chase(dt: float) -> void:
	var p := arena.watched(); var look := Basis(Vector3.UP, hud.yaw) * Basis(Vector3.RIGHT, hud.pitch)
	var back := look.z; var flat := Vector2(back.x, back.z); var want := 5.6
	var room := arena.clear_run(Vector2(p.x, p.z), flat.normalized(), want * flat.length(), 0.35) / maxf(flat.length(), 0.01)
	var side := look.x * minf(1.15, arena.clear_run(Vector2(p.x, p.z), Vector2(look.x.x, look.x.z).normalized(), 1.6, 0.35) * 0.7)
	var at := p + Vector3(0, 1.25, 0) + side + back * clampf(room, 1.2, want); at.y = maxf(at.y, 0.5)
	cam.position = at if cam.position.distance_to(at) > 9 else cam.position.lerp(at, 1 - exp(-22 * dt)); cam.basis = look; cam.fov = 66
## Angle from the player to whatever sits under the crosshair.
func _ahead() -> float:
	var c := ar.camera() if ar else cam; var inv := arena.global_transform.affine_inverse(); var p := arena.my_position()
	var from := inv * c.global_position; var d := (inv.basis * -c.global_basis.z); var f := Vector2(d.x, d.z)
	if f.length() < 0.001: return hud.aim_angle
	f = f.normalized(); if ar: return f.angle()
	var a := Vector2(from.x, from.z); var near := 18.0
	for e in arena.snap.drones:
		if e.alive and int(e.id) != Net.me: var to := Vector2(e.x, e.y) - a; var along := to.dot(f); if along > 3 and absf(to.cross(f)) < 1.2: near = minf(near, along)
	return (a + f * near - Vector2(p.x, p.z)).angle()
func _begin_ar() -> void:
	ar = ArStage.new(); add_child(ar); move_child(ar, 0)
	stage.remove_child(arena); stage.visible = false; hud.visible = false
	var m := fresh(); var v := column(); m.add_child(v); m.mouse_filter = Control.MOUSE_FILTER_IGNORE; v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tip := label("", 22); tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(tip)
	var s := Control.new(); s.size_flags_vertical = Control.SIZE_EXPAND_FILL; s.mouse_filter = Control.MOUSE_FILTER_IGNORE; v.add_child(s)
	v.add_child(label("AR is on. Look around you before you move, keep walkways clear and play standing in one place. The camera picture never leaves this phone.", 15, Look.MIST))
	var r := row(); v.add_child(r)
	ar.inside = Prefs.data.ar_style == 0
	if not ar.inside: r.add_child(button("Align with friends", func(): ar.begin_corners())); r.add_child(button("Place it myself", func(): ar.begin_place()))
	r.add_child(button("Use 3D view", _leave_ar))
	ar.note.connect(func(t): if is_instance_valid(tip): tip.text = t)
	ar.placed.connect(func(_t, _s): hud.visible = true; hud.blocked = ""; if screen: screen.visible = false)
	ar.tracking.connect(func(ok): hud.blocked = "" if ok else "Lost the room. Point the phone back at the arena.")
	ar.corners.connect(func(p): Net.send({"t": "calibration", "points": p}))
	ar.start(arena)
func _leave_ar() -> void:
	use_ar = false; Prefs.put("play", "3d")
	_end_ar()
	if arena.get_parent() == null: stage.add_child(arena)
	arena.transform = Transform3D.IDENTITY; arena.around.visible = true
	for g in arena.ground: g.visible = true
	hud.style = "look" if Prefs.data.view3d == 0 else "stick"; hud.visible = true; hud.blocked = ""
	if screen: screen.queue_free(); screen = null
func _end_ar() -> void:
	if ar: ar.stop(); ar.queue_free(); ar = null
	stage.visible = true
func _process(dt: float) -> void:
	if in_match: cam.h_offset = 0.0
	if ar == null:
		if in_match and hud and hud.style == "look" and arena.drones.has(Net.me): _chase(dt)
		elif in_match and arena.drones.has(Net.me): arena.reveal(cam.position, dt); var p := arena.watched(); cam.fov = 52; cam.position = cam.position.lerp(p + Vector3(0, 14.5, 11.5), 1 - exp(-6 * dt)); cam.rotation = Vector3(-0.88, 0, 0)
		elif room3d and room3d.visible: cam.fov = 38; cam.position = Vector3(0, 301.45, 6.6); cam.rotation = Vector3(-0.05, 0, 0); cam.h_offset = 0.42 if players_box == null else -0.1
		elif not in_match: var t := Time.get_ticks_msec() * 0.00008; cam.position = Vector3(sin(t) * 19, 9, cos(t) * 19); cam.look_at(Vector3(0, 1.5, 0))
	if not auto.is_empty(): _auto(dt)
func _message(m: Dictionary) -> void:
	match m.t:
		"welcome": for w in m.weapons: weapon_info[w.weapon] = w
		"lobby":
			var changed: bool = lobby.get("mode") != m.mode or lobby.get("map") != m.map or lobby.get("bots") != m.bots or lobby.get("leader") != m.leader
			lobby = m
			if m.in_match: pass
			elif in_match or players_box == null or changed: _back_to_room()
			else: _players()
			if practice and not m.in_match and not in_match: pass
		"match_start": _start(m)
		"snapshot": if in_match: arena.apply(m)
		"match_end": _results(m)
		"calibration_result":
			if ar and m.ok: ar.align(m.yaw, m.offset)
			elif ar: ar.begin_corners(); ar.note.emit(m.message)
		"closed": _close_match(); home(); _say(m.reason, true)
func _back_to_room() -> void: _close_match(); room(); _loadout()
func _close_match() -> void:
	in_match = false; _end_ar()
	if arena.get_parent() == null: stage.add_child(arena); arena.transform = Transform3D.IDENTITY
	if hud: hud.queue_free(); hud = null
func _exit_match() -> void: Net.leave(); _close_match(); _stop_practice(); lobby = {}; home()
func _ask_leave() -> void:
	var m := fresh(); var v := column(); var p := panel(v); p.custom_minimum_size = Vector2(420, 210); p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; p.size_flags_vertical = Control.SIZE_SHRINK_CENTER; m.add_child(p)
	v.add_child(label("Leave this match?", 24)); v.add_child(button("Leave", _exit_match, true)); v.add_child(button("Keep playing", func(): screen.queue_free(); screen = null))
func _results(m: Dictionary) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var mine := {}
	for s in m.standings: if int(s.id) == Net.me: mine = s
	if not mine.is_empty():
		Prefs.put("matches", Prefs.data.matches + 1); Prefs.put("kills", Prefs.data.kills + int(mine.kills)); Prefs.put("xp", Prefs.data.xp + 40 + int(mine.kills) * 10 + (60 if mine.won else 0))
		if mine.won: Prefs.put("wins", Prefs.data.wins + 1); Sfx.play("win")
	if hud: hud.visible = false
	var b := fresh(); var v := column(8); b.add_child(panel(v))
	v.add_child(label("VICTORY" if mine.get("won", false) else ("Draw" if m.winner == "Draw" else "%s wins" % m.winner if not m.winner.begins_with("Match") else m.winner), 64, GOLD if mine.get("won", false) else Color.WHITE, true))
	for s in m.standings:
		var r := row(16); v.add_child(r); var n := label(s.name, 20, Look.ION if int(s.id) == Net.me else Color.WHITE); n.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r.add_child(n)
		for t in ["%d points" % int(s.score), "%d kills" % int(s.kills), "%d deaths" % int(s.deaths), "%d damage" % int(s.damage)]: var l := label(t, 17, Look.MIST); l.custom_minimum_size.x = 130; l.autowrap_mode = TextServer.AUTOWRAP_OFF; r.add_child(l)

# ---- Automated play for tests: a real client against a real server ----
func _auto(dt: float) -> void:
	auto.t += dt
	if auto.t > 45: print("AUTO timeout"); get_tree().quit(1)
	if players_box and not auto.has("seen"): auto.seen = auto.t
	if players_box and auto.t - auto.seen > 3.5 and not auto.has("pick"): auto.pick = 1; _snap("lobby")
	if players_box and auto.has("pick") and auto.t - auto.seen > 4 and not auto.has("ready"): auto.ready = auto.t; Net.send({"t": "ready", "ready": true})
	if hud == null or arena.mine.is_empty(): return
	if not auto.has("fight"):
		auto.fight = auto.t
		arena.dealt.connect(func(_e, _a): auto.hits += 1); arena.hurt.connect(func(_e, _a): auto.hurt += 1; if auto.hurt in [2, 9]: _snap.call_deferred("hurt%d" % auto.hurt))
	var me := arena.mine; var best := INF; var to := Vector2.ZERO
	for d in arena.snap.drones: if d.alive and int(d.id) != Net.me: var v := Vector2(d.x - me.x, d.y - me.y); if v.length() < best: best = v.length(); to = v
	var s := to.normalized(); var go := (s if best > 9 else s.orthogonal()) if fmod(auto.t, 5.0) < 3.6 else s.rotated(1.3)
	if hud.style == "look":
		hud.yaw = lerp_angle(hud.yaw, -s.angle() - PI / 2, 1 - exp(-9 * dt)); hud.move = go.rotated(hud.yaw); hud.aim = Vector2.ONE if best < 16 else Vector2.ZERO
	else: hud.move = go; hud.aim = s if best < 16 else Vector2.ZERO
	if me.burning and not auto.has("burn"): auto.burn = 1; _snap("burning")
	if auto.t - auto.fight > 6 and not auto.has("mid"): auto.mid = 1; _snap("fight")
	if auto.t - auto.fight > 22: print("AUTO done hits=%d hurt=%d kills=%d deaths=%d fps=%d" % [auto.hits, auto.hurt, me.kills, me.deaths, Engine.get_frames_per_second()]); get_tree().quit(0 if auto.hits > 0 and auto.hurt > 0 else 1)
func _screens() -> void:
	weapon_info = {}; Net.me = 1; lobby = {"mode": "team_deathmatch", "map": "neon_city", "bots": 3, "difficulty": "normal", "leader": 1, "players": [{"id": 1, "name": "You", "team": 1, "ready": false, "connected": true}, {"id": 2, "name": "Friend", "team": 2, "ready": true, "connected": true}]}
	for i in 90: await get_tree().process_frame
	await _snap("s1_home"); room(); for i in 20: await get_tree().process_frame
	await _snap("s2_teams"); _pick_match(); for i in 6: await get_tree().process_frame
	await _snap("s3_pick"); edit_controls(); for i in 6: await get_tree().process_frame
	await _snap("s4_controls"); settings(); for i in 6: await get_tree().process_frame
	await _snap("s5_settings"); get_tree().quit()
func _tour() -> void:
	screen.visible = false; set_process(false)
	for id in Look.MAPS:
		var walls: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/maps.json"))[id]
		arena.build({"id": id, "half": 20.0, "walls": walls, "zone_radius": 3.5}, ""); Props.light(stage, id)
		for k in 3: var d: Node3D = Look.drone([Look.ION, Look.HEALTH, Color("8fe6b4")][k], Look.WEAPONS.keys()[k * 3]).root; arena.add_child(d); d.position = Vector3(-3 + k * 3, 1.1, 2 - k); d.rotation.y = 0.6 * k
		cam.position = Vector3(4, 9.5, 14.5); cam.look_at(Vector3(0, 0.5, 0))
		for i in 12: await get_tree().process_frame
		await _snap("map_" + id)
	get_tree().quit()
func _snap(n: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://auto_%s.png" % n)
