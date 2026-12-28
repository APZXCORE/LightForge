class_name Hud
extends Control
## Touch controls, readouts and damage indicators, drawn in one pass to stay cheap on phones.
signal leave_pressed
signal picked_one(size: float)
## id: [bit, radius]
const BTN := {"fire": [1, 62.0], "fire_left": [1, 50.0], "fire2": [2, 42.0], "dash": [4, 42.0], "shield": [8, 42.0], "ability": [16, 46.0], "reload": [32, 34.0], "take": [64, 42.0]}
## Positions as shares of the screen, then scale. Zero scale hides a control.
const PRESETS := {
	2: {"move": [0.13, 0.74, 1.0], "aim": [0.87, 0.74, 1.0], "fire": [0.855, 0.72, 1.0], "fire_left": [0.07, 0.4, 0.0], "fire2": [0.755, 0.85, 1.0], "dash": [0.945, 0.51, 1.0], "shield": [0.865, 0.47, 1.0], "ability": [0.765, 0.63, 1.0], "reload": [0.945, 0.89, 1.0], "take": [0.67, 0.74, 1.0]},
	3: {"move": [0.13, 0.76, 1.0], "aim": [0.87, 0.74, 1.0], "fire": [0.87, 0.74, 0.95], "fire_left": [0.075, 0.39, 1.0], "fire2": [0.775, 0.87, 1.0], "dash": [0.95, 0.52, 1.0], "shield": [0.875, 0.48, 1.0], "ability": [0.78, 0.65, 1.0], "reload": [0.955, 0.9, 1.0], "take": [0.68, 0.76, 1.0]},
	4: {"move": [0.14, 0.77, 1.0], "aim": [0.87, 0.74, 1.0], "fire": [0.885, 0.78, 0.85], "fire_left": [0.075, 0.39, 1.1], "fire2": [0.79, 0.9, 0.95], "dash": [0.86, 0.27, 1.05], "shield": [0.95, 0.27, 1.05], "ability": [0.95, 0.46, 1.0], "reload": [0.79, 0.7, 1.0], "take": [0.69, 0.8, 1.0]}}
var editing := false
var layout := {}
var held_id := ""
var chosen := "fire"
var banner := {}
var streak := 0
var streak_left := 0.0
var arena: Arena
## Maps a screen direction to an arena direction, following whichever camera is active.
var to_arena: Callable
var blocked := ""
var move := Vector2.ZERO
var aim := Vector2.ZERO
var aim_angle := 0.0
var touches := {}
var tick := 0.0
var marks: Array[Dictionary] = []
var numbers: Array[Dictionary] = []
var kills: Array[Dictionary] = []
var hit_flash := 0.0
var hurt_flash := 0.0
var hurt_colour := Look.HEALTH
var clock := 0.0
var font: Font
var bold: Font
var show_map := true
var nearby := ""
## "stick" aims with a second stick; "look" aims where the camera points.
var style := "stick"
var yaw := 0.0
var pitch := -0.2
var ahead: Callable

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE
	font = load("res://assets/fonts/body.woff2"); bold = load("res://assets/fonts/heavy.woff2")
	layout = PRESETS[2].duplicate(true)
	for id in Prefs.data.layout: if layout.has(id) and Prefs.data.layout[id] is Array and Prefs.data.layout[id].size() == 3: layout[id] = Prefs.data.layout[id].duplicate()
	if editing: mouse_filter = MOUSE_FILTER_STOP; return
	arena.hurt.connect(_hurt); arena.dealt.connect(_dealt); arena.feed.connect(func(t, m): kills.push_front({"text": t, "mine": m, "left": 4.5}); kills.resize(mini(kills.size(), 5)))
func _hurt(e: Dictionary, angle: float) -> void:
	hurt_colour = Arena.kind_colour(e); hurt_flash = minf(1.0, hurt_flash + 0.25 + (e.amount + e.absorbed) / 45.0)
	if e.burn: return
	# Repeated hits from one direction strengthen a single marker instead of stacking.
	for m in marks: if absf(angle_difference(m.angle, angle)) < 0.3: m.angle = angle; m.left = 1.3; m.power = minf(1.0, m.power + 0.2); m.colour = hurt_colour; return
	marks.append({"angle": angle, "left": 1.3, "power": clampf((e.amount + e.absorbed) / 35.0, 0.35, 1.0), "colour": hurt_colour})
func _dealt(e: Dictionary, at: Vector3) -> void:
	hit_flash = 1.0
	var total: float = e.amount + e.absorbed
	for n in numbers: if n.id == int(e.victim) and n.left > 0.75: n.value += total; n.left = 1.0; n.at = at; n.colour = Arena.kind_colour(e); return
	numbers.append({"id": int(e.victim), "value": total, "left": 1.0, "at": at, "colour": Arena.kind_colour(e), "drift": randf_range(-18, 18)})

func spot(id: String) -> Vector2: var l: Array = layout[id]; return Vector2((1.0 - l[0] if Prefs.data.left_handed else l[0]) * size.x, l[1] * size.y)
func reach(id: String) -> float: return (BTN[id][1] if BTN.has(id) else 70.0) * layout[id][2]
func usable(id: String) -> bool: return layout[id][2] > 0.01 and not (id in ["fire", "fire_left"] and style == "stick") and not (id == "take" and nearby == "")
func stick_home(which: String) -> Vector2: return spot(which)
func preset(n: int) -> void: layout = PRESETS[n].duplicate(true); queue_redraw()
func keep() -> void: Prefs.put("layout", layout)
func resize_picked(k: float) -> void: layout[chosen][2] = k; queue_redraw()
func _gui_input(e: InputEvent) -> void:
	if not editing: return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		held_id = ""
		if e.pressed:
			var best := 1.0
			for id in layout: var d: float = e.position.distance_to(spot(id)) / maxf(reach(id), 30.0); if id != "aim" and d < best: best = d; held_id = id
			if held_id != "":
				chosen = held_id
				if layout[chosen][2] < 0.01: layout[chosen][2] = 1.0
				picked_one.emit(layout[chosen][2])
	elif e is InputEventMouseMotion and held_id != "":
		var x := clampf(e.position.x / size.x, 0.04, 0.96); layout[held_id][0] = 1.0 - x if Prefs.data.left_handed else x; layout[held_id][1] = clampf(e.position.y / size.y, 0.07, 0.94)
	queue_redraw()
func celebrate(who: String) -> void:
	streak = streak + 1 if streak_left > 0 else 1; streak_left = 8.0
	banner = {"top": ["ELIMINATED", "DOUBLE KILL", "TRIPLE KILL", "UNSTOPPABLE"][mini(streak, 4) - 1], "who": who, "left": 2.2}
func _input(e: InputEvent) -> void:
	if editing or not is_visible_in_tree() or blocked != "": return
	if e is InputEventScreenTouch:
		if not e.pressed: touches.erase(e.index); _sticks(); return
		if Rect2(size.x - 72, 12, 60, 60).has_point(e.position): leave_pressed.emit(); return
		if Rect2(12, 12, 190, 190).has_point(e.position): show_map = not show_map; return
		for id in BTN: if usable(id) and e.position.distance_to(spot(id)) < reach(id) + 10: touches[e.index] = {"button": id}; return
		var which := "move" if (e.position.x < size.x / 2) != Prefs.data.left_handed else "aim"
		touches[e.index] = {"look": true} if which == "aim" and style != "stick" else {"stick": which, "from": e.position, "at": e.position}
	elif e is InputEventScreenDrag and touches.has(e.index):
		if touches[e.index].has("stick"): touches[e.index].at = e.position
		# Dragging on the fire button also turns, so you can track a target while shooting.
		elif style == "look" and (touches[e.index].has("look") or touches[e.index].get("button") == "fire"): turn(e.relative * 0.0052)
	elif e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: turn(e.relative * 0.0026)
	elif e is InputEventMouseButton and e.pressed and style == "look" and not OS.has_feature("mobile") and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e.is_action_pressed("ui_cancel"): Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_sticks()
func _sticks() -> void:
	move = Vector2.ZERO; aim = Vector2.ZERO
	for t in touches.values():
		if not t.has("stick"): continue
		var v: Vector2 = (t.at - t.from) / (70.0 * Prefs.data.stick_size)
		if v.length() > 1.4: t.from = t.at - v.normalized() * 1.4 * 70.0 * Prefs.data.stick_size
		v = v.limit_length(1.0)
		if t.stick == "move": move = v if v.length() > 0.12 else Vector2.ZERO
		else: aim = v
func turn(by: Vector2) -> void: yaw -= by.x * Prefs.data.look_speed; pitch = clampf(pitch - by.y * Prefs.data.look_speed * 0.7, -0.75, 0.3)
func _exit_tree() -> void: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
func _process(dt: float) -> void:
	clock += dt; streak_left -= dt
	if editing: queue_redraw(); return
	if not banner.is_empty(): banner.left -= dt; if banner.left <= 0: banner = {}
	hit_flash = maxf(0, hit_flash - dt * 5); hurt_flash = maxf(0, hurt_flash - dt * 1.8)
	for a in [marks, numbers, kills]:
		for x in a: x.left -= dt
	marks = marks.filter(func(x): return x.left > 0); numbers = numbers.filter(func(x): return x.left > 0); kills = kills.filter(func(x): return x.left > 0)
	queue_redraw(); nearby = ""
	if not arena.mine.is_empty() and arena.mine.alive: for p in arena.snap.pickups: if p.weapon != null and Vector2(p.x - arena.mine.x, p.y - arena.mine.y).length() < 1.8: nearby = p.weapon
	tick -= dt
	if tick > 0: return
	tick = 1.0 / 30.0
	if arena.mine.is_empty(): return
	if blocked != "": touches.clear(); _sticks(); Net.input(Vector2.ZERO, aim_angle, 0); return
	var m := move; var bits := 0; var a := aim
	if not OS.has_feature("mobile"):
		var keys := Vector2(int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)), int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W)))
		if keys != Vector2.ZERO: m = keys.normalized()
		for k in {KEY_SHIFT: 4, KEY_Q: 8, KEY_E: 16, KEY_R: 32, KEY_F: 2, KEY_G: 64}: if Input.is_physical_key_pressed(k): bits |= {KEY_SHIFT: 4, KEY_Q: 8, KEY_E: 16, KEY_R: 32, KEY_F: 2, KEY_G: 64}[k]
	for t in touches.values(): if t.has("button"): bits |= BTN[t.button][0]
	if style != "stick":
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): bits |= 1
			if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT): bits |= 2
		if a.length() > 0.45: bits |= 1
		aim_angle = ahead.call()
		if bits & 3: aim_angle = _assist(aim_angle)
		a = Vector2.ZERO
	elif a.length() > 0.2: aim_angle = _assist(to_arena.call(a).angle())
	elif m.length() > 0.2 and bits & 18 == 0: aim_angle = to_arena.call(m).angle()
	elif bits & 18: aim_angle = _assist(aim_angle)
	if a.length() > 0.45: bits |= 1
	Net.input(to_arena.call(m) if m != Vector2.ZERO else m, aim_angle, bits)
## Nudges aim onto an enemy that is already nearly lined up. It only changes what this player asks for.
func _assist(a: float) -> float:
	if not Prefs.data.aim_assist: return a
	var me := arena.mine; var best := 0.2; var out := a
	for d in arena.snap.drones:
		if not d.alive or int(d.id) == Net.me or (int(d.team) != 0 and d.team == me.team): continue
		var to := Vector2(d.x + d.vx * 0.12 - me.x, d.y + d.vy * 0.12 - me.y); var off := absf(angle_difference(a, to.angle()))
		if off < best and to.length() < 22: best = off; out = to.angle()
	return out
## Arena direction to a direction on screen, for hit markers.
func on_screen(angle: float) -> Vector2:
	var cam := get_viewport().get_camera_3d() if arena.get_viewport() == get_viewport() else arena.get_viewport().get_camera_3d()
	if cam == null: return Vector2.from_angle(angle)
	var w := (arena.global_basis * Vector3(cos(angle), 0, sin(angle))).normalized(); var f := -cam.global_basis.z; f.y = 0
	if f.length() < 0.05: f = cam.global_basis.y; f.y = 0
	return Vector2(w.dot(cam.global_basis.x), -w.dot(f.normalized())).normalized()
var project: Callable

func words(p: Vector2, s: String, sz: int, c: Color, centre := false) -> void:
	if centre: p.x -= font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x / 2
	draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 6, Color(0, 0, 0, 0.55 * c.a)); draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, c)
func bar(r: Rect2, v: float, c: Color) -> void:
	draw_rect(r, Color(0, 0, 0, 0.5)); draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(v, 0, 1), r.size.y)), c)
func _draw() -> void:
	if editing: _draw_editor(); return
	if arena.mine.is_empty(): return
	var me := arena.mine; var c := size / 2
	_edges(me)
	for m in marks:
		var d := on_screen(m.angle); var a := d.angle(); var alpha: float = minf(1.0, m.left * 1.4); var r := minf(size.x, size.y) * 0.31; var w: float = 0.2 + m.power * 0.22
		for k in 3: draw_arc(c, r + k * 7, a - w * (1.0 - k * 0.25), a + w * (1.0 - k * 0.25), 20, Color(m.colour, alpha * (0.95 - k * 0.28)), 9.0 - k * 2, true)
		var tip := c + d * (r + 38); var s := d.orthogonal() * 13
		draw_colored_polygon(PackedVector2Array([tip, tip - d * 20 + s, tip - d * 20 - s]), Color(m.colour, alpha))
	for n in numbers:
		var p: Vector2 = project.call(arena.to_global(n.at)) if project.is_valid() else Vector2.INF
		if p.is_finite(): words(p + Vector2(n.drift * (1 - n.left), -46 * (1 - n.left)), str(int(ceil(n.value))), 25 + int(minf(n.value, 60) / 4), Color(n.colour, minf(1, n.left * 2)), true)
	if me.alive and style != "stick": _crosshair(c)
	elif me.alive:
		var at: Vector2 = project.call(arena.to_global(arena.my_position())) if project.is_valid() else Vector2.INF
		if at.is_finite():
			var d := on_screen(aim_angle)
			for k in 5: draw_circle(at + d * (62 + k * 17), 2.6, Color(1, 1, 1, 0.55 - k * 0.09))
			if hit_flash > 0: for q in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]: draw_line(at + d * 135 + q * 7, at + d * 135 + q * 16, Color(1, 1, 1, hit_flash), 3, true)
	_status(me); _top(me); _controls(me)
	if show_map: _map(me)
	for i in kills.size(): words(Vector2(size.x - 100 - font.get_string_size(kills[i].text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x, 34 + i * 26), kills[i].text, 18, Color(Look.ION if kills[i].mine else Color.WHITE, minf(1, kills[i].left)))
	if not banner.is_empty(): _banner(c)
	if not me.alive and arena.royale: words(Vector2(c.x, 130), "You placed %d. Watching the rest" % (arena.snap.drones.size() - int(me.score)), 26, Color.WHITE, true)
	elif not me.alive:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.02, 0.06, 0.45)); words(c - Vector2(0, 14), "Eliminated", 44, Look.HEALTH, true)
		words(c + Vector2(0, 30), "Back in %.1f" % me.respawn if me.respawn > 0 else "Waiting for the next wave", 22, Color.WHITE, true)
	elif me.stunned: words(c - Vector2(0, 90), "Stunned", 30, Color("fff1a8"), true)
	elif me.burning: words(c - Vector2(0, 90), "On fire! Dash to put it out", 26, Look.FIRE, true)
	if blocked != "": draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.07, 0.6)); words(c, blocked, 28, Color.WHITE, true)
func _edges(me: Dictionary) -> void:
	var low: float = clampf(1.0 - me.hp / 35.0, 0, 1) * (0.45 + 0.25 * sin(clock * 6)) if me.alive else 0.0
	if hurt_flash > 0.01: _frame(hurt_colour, hurt_flash * 0.55, 110)
	if low > 0.01: _frame(Look.HEALTH, low * 0.6, 150)
	if me.burning and me.alive:
		_frame(Look.FIRE, 0.4, 90)
		# Licking flames along the bottom and sides.
		for i in 26:
			var x := size.x * i / 25.0; var h := 38 + 52 * absf(sin(clock * 5.0 + i * 1.7)) + 24 * sin(clock * 9.0 + i * 2.9); h *= 0.6 + absf(i / 25.0 - 0.5) * 1.6
			draw_colored_polygon(PackedVector2Array([Vector2(x - 34, size.y), Vector2(x + sin(clock * 4 + i) * 10, size.y - h), Vector2(x + 34, size.y)]), Color(1.0, 0.36, 0.08, 0.34))
			draw_colored_polygon(PackedVector2Array([Vector2(x - 17, size.y), Vector2(x + sin(clock * 5 + i) * 7, size.y - h * 0.55), Vector2(x + 17, size.y)]), Color(1.0, 0.82, 0.32, 0.4))
func _frame(c: Color, a: float, w: float) -> void:
	var on := Color(c, minf(a, 0.75)); var off := Color(c, 0); var s := size
	for q in [[Vector2.ZERO, Vector2(s.x, 0), Vector2(s.x, w), Vector2(0, w)], [Vector2(0, s.y), s, Vector2(s.x, s.y - w), Vector2(0, s.y - w)], [Vector2.ZERO, Vector2(0, s.y), Vector2(w, s.y), Vector2(w, 0)], [Vector2(s.x, 0), s, Vector2(s.x - w, s.y), Vector2(s.x - w, 0)]]:
		draw_polygon(PackedVector2Array(q), PackedColorArray([on, on, off, off]))
func _status(me: Dictionary) -> void:
	var x := size.x / 2 - 170; var y := size.y - 74
	words(Vector2(x, y - 8), str(int(ceil(me.hp))), 30, Color.WHITE)
	if me.armor > 0: words(Vector2(x + 72, y - 8), "+%d armour" % int(ceil(me.armor)), 18, Look.ARMOUR)
	bar(Rect2(x, y, 340, 13), me.hp / 100.0, Look.HEALTH if me.hp < 35 else Color("7ce0b0")); bar(Rect2(x, y + 16, 340, 7), me.armor / 50.0, Look.ARMOUR); bar(Rect2(x, y + 26, 340, 7), me.energy / 100.0, Look.SHIELD)
	for s in 2:
		var id: String = me.primary if s == 0 else me.secondary; var reloading: bool = me.reload[s] > 0
		var info: Dictionary = arena.weapon_info.get(id, {}); var px := x + s * 176
		words(Vector2(px, y + 54), "%s  %s" % [Look.WEAPONS[id][0], "reloading" if reloading else str(int(me.ammo[s]))], 15, Look.WEAPONS[id][1] if not reloading else Look.MIST)
		if reloading and info.has("reload"): bar(Rect2(px, y + 60, 150, 4), 1.0 - me.reload[s] / info.reload, Look.MIST)
func _top(me: Dictionary) -> void:
	var o: Dictionary = arena.snap.objective; var mode: String = get_meta("mode", ""); var left := int(ceil(arena.snap.time_left)); var line := "%d:%02d" % [left / 60, left % 60]; var sub := "Score %d" % int(me.score)
	match mode:
		"battle_royale":
			line = "%d alive" % int(o.alive); sub = "Zone closing" if o.safe[2] > o.safe[3] + 0.1 else "Zone holding"
			if me.alive and Vector2(me.x, me.y).length() > o.safe[2]: words(Vector2(size.x / 2, 120), "Outside the safe zone. Get back in!", 26, Look.HEALTH, true)
		"team_deathmatch": line = "%d   %s   %d" % [int(o.team_score[0]), line, int(o.team_score[1])]; sub = "You are %s" % ("Azure" if int(me.team) == 1 else "Ember")
		"survival": line = "Wave %d" % int(o.wave); sub = "%d rogues left" % int(o.enemies_left)
		"reactor_defense":
			line = "Wave %d" % int(o.wave); sub = "%d rogues left" % int(o.enemies_left); bar(Rect2(size.x / 2 - 130, 78, 260, 9), o.reactor_hp / maxf(1, o.reactor_max), arena.accent)
		"core_rush": sub = "You have the core" if o.core_holder != null and int(o.core_holder) == Net.me else ("Core loose" if o.core_holder == null else "%s has the core" % arena.names.get(int(o.core_holder), "Someone"))
		"king_of_the_arena": sub = "Contested" if o.contested else ("You hold the centre" if o.zone_holder != null and int(o.zone_holder) == Net.me else "Take the centre")
		"infection": sub = "Infect the survivors" if int(me.team) == 2 else "Keep away from the infected"
	words(Vector2(size.x / 2, 44), line, 32, Color.WHITE, true); words(Vector2(size.x / 2, 68), sub, 17, Look.MIST, true)
	words(Vector2(size.x - 78, size.y - 12), "%d ms" % Net.ping_ms, 14, Look.HEALTH if Net.ping_ms > 120 else Look.MIST)
	var q := Vector2(size.x - 42, 42); draw_circle(q, 24, Color(0, 0, 0, 0.35)); for d in [Vector2(9, 9), Vector2(-9, 9)]: draw_line(q - d, q + d, Color.WHITE, 3, true)
func _controls(me: Dictionary) -> void:
	for which in ["move", "aim"] if style == "stick" else ["move"]:
		var home := stick_home(which); var v := move if which == "move" else aim
		for t in touches.values(): if t.get("stick") == which: home = t.from
		var r: float = 70.0 * Prefs.data.stick_size; var c := Look.HEALTH if which == "aim" and v.length() > 0.45 else Color.WHITE
		draw_circle(home, r, Color(0.05, 0.07, 0.14, 0.32)); draw_arc(home, r, 0, TAU, 48, Color(c, 0.4), 2, true); draw_circle(home + v * r, r * 0.42, Color(c, 0.34))
	for id in BTN:
		if not usable(id): continue
		if id == "take": words(spot(id) - Vector2(0, reach(id) + 10), Look.WEAPONS[nearby][0], 22, Look.WEAPONS[nearby][1], true)
		var cd: float = me.dash_cd if id == "dash" else (me.ability_cd if id == "ability" else 0.0)
		knob(id, touches.values().any(func(t): return t.get("button") == id), cd, 2.5 if id == "dash" else 20.0)
func knob(id: String, down: bool, cd := 0.0, most := 1.0) -> void:
	var p := spot(id); var r := reach(id) * (0.93 if down else 1.0); var a: float = Prefs.data.hud_alpha; var hot := id in ["fire", "fire_left"]; var c := Color("ffb02e") if hot else Color.WHITE
	draw_circle(p, r, Color(0.75, 0.25, 0.02, 0.55 * a) if hot else Color(0.04, 0.04, 0.05, 0.5 * a)); if down: draw_circle(p, r, Color(1, 0.6, 0.15, 0.5 * a))
	draw_arc(p, r, 0, TAU, 48, Color(c, (0.3 if cd > 0 else 0.9) * a), 3 if hot else 2, true); if hot: draw_arc(p, r * 0.86, clock * 1.2, clock * 1.2 + 4.2, 40, Color(c, 0.4 * a), 2, true)
	icon(id, p, r * 0.5, Color(c.lerp(Color.WHITE, 0.6), (0.35 if cd > 0 else 1.0) * a))
	if cd > 0: draw_arc(p, r - 4, -PI / 2, -PI / 2 + TAU * minf(1, cd / most), 40, Color(1, 0.7, 0.2, a), 5, true); draw_string_outline(bold, p + Vector2(-9 if cd < 9 else -15, 11), str(ceili(cd)), HORIZONTAL_ALIGNMENT_LEFT, -1, 32, 8, Color(0, 0, 0, 0.8)); draw_string(bold, p + Vector2(-9 if cd < 9 else -15, 11), str(ceili(cd)), HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color.WHITE)
## Hand-drawn symbols, so every control reads at a glance.
func icon(id: String, p: Vector2, s: float, c: Color) -> void:
	var poly := func(a: Array): draw_colored_polygon(PackedVector2Array(a.map(func(q): return p + q * s)), c)
	match id:
		"fire", "fire_left":
			for k in [-1, 0, 1]: var o := Vector2(k * 0.52, 0.16 * absf(k)); poly.call([o + Vector2(-0.19, 0.7), o + Vector2(-0.19, -0.2), o + Vector2(-0.1, -0.52), o + Vector2(0, -0.72), o + Vector2(0.1, -0.52), o + Vector2(0.19, -0.2), o + Vector2(0.19, 0.7)])
		"fire2": draw_circle(p + Vector2(0, 0.15) * s, s * 0.6, c); poly.call([Vector2(-0.2, -0.4), Vector2(-0.2, -0.85), Vector2(0.55, -0.85), Vector2(0.55, -0.62), Vector2(0.2, -0.62), Vector2(0.2, -0.4)])
		"dash": for k in 3: draw_polyline(PackedVector2Array([p + Vector2(-0.8 + k * 0.5, -0.6) * s, p + Vector2(-0.3 + k * 0.5, 0) * s, p + Vector2(-0.8 + k * 0.5, 0.6) * s]), Color(c, c.a * (0.4 + k * 0.3)), s * 0.2, true)
		"shield": poly.call([Vector2(0, -0.9), Vector2(0.75, -0.6), Vector2(0.68, 0.2), Vector2(0, 0.95), Vector2(-0.68, 0.2), Vector2(-0.75, -0.6)])
		"ability": poly.call([Vector2(0.2, -0.95), Vector2(-0.6, 0.15), Vector2(-0.08, 0.15), Vector2(-0.22, 0.95), Vector2(0.6, -0.2), Vector2(0.06, -0.2)])
		"reload": draw_arc(p, s * 0.7, 0.4, TAU - 0.5, 28, c, s * 0.24, true); poly.call([Vector2(0.95, -0.75), Vector2(0.95, 0.05), Vector2(0.25, -0.2)])
		"take": poly.call([Vector2(-0.24, -0.9), Vector2(0.24, -0.9), Vector2(0.24, -0.1), Vector2(0.65, -0.1), Vector2(0, 0.6), Vector2(-0.65, -0.1), Vector2(-0.24, -0.1)]); draw_line(p + Vector2(-0.75, 0.85) * s, p + Vector2(0.75, 0.85) * s, c, s * 0.2, true)
func _draw_editor() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.045, 0.05, 0.96))
	for x in 17: draw_line(Vector2(size.x * x / 16, 0), Vector2(size.x * x / 16, size.y), Color(1, 1, 1, 0.045))
	for y in 10: draw_line(Vector2(0, size.y * y / 9), Vector2(size.x, size.y * y / 9), Color(1, 1, 1, 0.045))
	for id in layout:
		if id == "aim": continue
		var off: bool = layout[id][2] < 0.01
		if off: layout[id][2] = 0.8
		if id == "move": var r := reach(id); draw_circle(spot(id), r, Color(1, 1, 1, 0.12)); draw_arc(spot(id), r, 0, TAU, 48, Color(1, 1, 1, 0.6), 2, true); draw_circle(spot(id), r * 0.42, Color(1, 1, 1, 0.35))
		else: knob(id, false)
		words(spot(id) + Vector2(0, reach(id) + 24), {"move": "Move", "fire": "Fire", "fire_left": "Left fire", "fire2": "Alt weapon", "dash": "Dash", "shield": "Shield", "ability": "Power", "reload": "Reload", "take": "Pick up"}[id] + (" (off, tap to add)" if off else ""), 20, Color("ffc53a") if id == chosen else Color(1, 1, 1, 0.75), true)
		if id == chosen: draw_arc(spot(id), reach(id) + 7, 0, TAU, 48, Color("ffc53a"), 3, true)
		if off: layout[id][2] = 0.0
func _banner(c: Vector2) -> void:
	var t: float = 2.2 - banner.left; var pop := 1.0 + maxf(0.0, 0.18 - t) * 4.0; var a := minf(1.0, banner.left * 2.5); var y := size.y * 0.27; var w := 300.0 * minf(1.0, t * 7.0)
	# Flames licking off a torn orange strip.
	for i in 22:
		var x := c.x - w + w * 2 * i / 21.0; var hgt := 20 + 22 * absf(sin(clock * 9 + i * 1.9)) + 12 * sin(clock * 15 + i * 3.1)
		draw_colored_polygon(PackedVector2Array([Vector2(x - 20, y - 20), Vector2(x + 14 + sin(clock * 8 + i) * 8, y - 24 - hgt), Vector2(x + 20, y - 20)]), Color(1.0, 0.45 + 0.3 * absf(sin(i * 2.3)), 0.08, 0.6 * a))
	draw_colored_polygon(PackedVector2Array([Vector2(c.x - w + 18, y - 26), Vector2(c.x + w + 18, y - 26), Vector2(c.x + w - 18, y + 30), Vector2(c.x - w - 18, y + 30)]), Color(0.82, 0.24, 0.03, 0.92 * a))
	var sz := int(46 * pop); var tw := bold.get_string_size(banner.top, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	draw_string_outline(bold, Vector2(c.x - tw / 2, y + 18), banner.top, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 12, Color(0.25, 0.05, 0, a)); draw_string(bold, Vector2(c.x - tw / 2, y + 18), banner.top, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(1, 0.95, 0.8, a)); words(Vector2(c.x, y + 58), banner.who, 26, Color(1, 1, 1, a), true)
func _map(me: Dictionary) -> void:
	var o := Vector2(107, 107); var k := 88.0 / arena.half
	draw_rect(Rect2(14, 14, 186, 186), Color(0.03, 0.04, 0.09, 0.6)); draw_rect(Rect2(14, 14, 186, 186), Color(1, 1, 1, 0.16), false, 1.5)
	for w in get_meta("walls", []): draw_rect(Rect2(o + Vector2(w.x - w.hx, w.y - w.hy) * k, Vector2(w.hx, w.hy) * 2 * k), Color(1, 1, 1, 0.24))
	if arena.snap.objective.safe != null: draw_arc(o, minf(arena.snap.objective.safe[2] * k, 92), 0, TAU, 48, Look.ION, 2, true); draw_arc(o, minf(arena.snap.objective.safe[3] * k, 92), 0, TAU, 48, Color(1, 1, 1, 0.5), 1, true)
	for p in arena.snap.pickups: if p.ready: draw_circle(o + Vector2(p.x, p.y) * k, 3, {"health": Color("7ce0b0"), "armor": Look.ARMOUR, "energy": Look.SHIELD, "weapon": Color(1, 1, 1, 0.45)}[p.kind])
	for d in arena.snap.drones:
		if not d.alive: continue
		var at := o + Vector2(d.x, d.y) * k; var f := Vector2.from_angle(d.aim)
		draw_colored_polygon(PackedVector2Array([at + f * 7, at - f * 4 + f.orthogonal() * 4.5, at - f * 4 - f.orthogonal() * 4.5]), Look.side(int(d.team), int(d.id), Net.me, int(me.team)))
func _crosshair(c: Vector2) -> void:
	var hot := false; var me := arena.mine
	for d in arena.snap.drones:
		if d.alive and int(d.id) != Net.me and (int(d.team) == 0 or d.team != me.team):
			var to := Vector2(d.x - me.x, d.y - me.y); if absf(angle_difference(aim_angle, to.angle())) < 0.9 / maxf(to.length(), 1.0) and arena.clear_run(Vector2(me.x, me.y), to.normalized(), to.length(), 0.0) >= to.length() - 0.1: hot = true
	var col := Look.HEALTH if hot else Color.WHITE; var gap := 9.0 + hit_flash * 7.0
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]: draw_line(c + d * gap, c + d * (gap + 11), Color(0, 0, 0, 0.5), 5); draw_line(c + d * gap, c + d * (gap + 11), col, 2.5, true)
	draw_circle(c, 2.2, col)
	if hit_flash > 0: for q in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]: draw_line(c + q * 13, c + q * 23, Color(1, 1, 1, hit_flash), 3.5, true)
