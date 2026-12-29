class_name Hud
extends Control
## Touch controls, readouts and damage indicators, drawn in one pass to stay cheap on phones.
signal leave_pressed
signal picked_one(size: float)
## id: [bit, radius]
const BTN := {"fire": [1, 62.0], "fire_left": [1, 50.0], "fire2": [2, 42.0], "dash": [4, 42.0], "shield": [8, 42.0], "ability": [16, 46.0], "reload": [32, 34.0], "take": [64, 42.0], "jump": [128, 42.0], "crouch": [512, 40.0], "wall": [256, 42.0], "scope": [0, 44.0], "view": [0, 32.0]}
## Positions as shares of the screen, then scale. Zero scale hides a control.
const PRESETS := {
	2: {"move": [0.13, 0.74, 1.0], "aim": [0.87, 0.74, 1.0], "fire": [0.855, 0.72, 1.0], "fire_left": [0.07, 0.4, 0.0], "fire2": [0.755, 0.85, 1.0], "dash": [0.945, 0.51, 1.0], "shield": [0.865, 0.47, 1.0], "ability": [0.765, 0.63, 1.0], "reload": [0.955, 0.89, 1.0], "take": [0.63, 0.72, 1.0], "jump": [0.95, 0.7, 1.0], "crouch": [0.87, 0.92, 1.0], "wall": [0.67, 0.89, 1.0], "scope": [0.78, 0.42, 1.0], "view": [0.7, 0.13, 1.0]},
	3: {"move": [0.13, 0.76, 1.0], "aim": [0.87, 0.74, 1.0], "fire": [0.87, 0.74, 0.95], "fire_left": [0.075, 0.39, 1.0], "fire2": [0.775, 0.87, 1.0], "dash": [0.95, 0.52, 1.0], "shield": [0.875, 0.48, 1.0], "ability": [0.78, 0.65, 1.0], "reload": [0.955, 0.9, 1.0], "take": [0.64, 0.74, 1.0], "jump": [0.955, 0.71, 1.0], "crouch": [0.875, 0.93, 1.0], "wall": [0.68, 0.9, 1.0], "scope": [0.79, 0.44, 1.0], "view": [0.7, 0.13, 1.0]},
	4: {"move": [0.14, 0.77, 1.0], "aim": [0.87, 0.74, 1.0], "fire": [0.885, 0.78, 0.85], "fire_left": [0.075, 0.39, 1.1], "fire2": [0.79, 0.9, 0.95], "dash": [0.86, 0.27, 1.05], "shield": [0.95, 0.27, 1.05], "ability": [0.95, 0.46, 1.0], "reload": [0.79, 0.7, 1.0], "take": [0.66, 0.76, 1.0], "jump": [0.96, 0.64, 1.05], "crouch": [0.89, 0.95, 0.95], "wall": [0.18, 0.3, 1.05], "scope": [0.79, 0.5, 1.05], "view": [0.7, 0.13, 1.0]}}
var editing := false
var layout := {}
var held_id := ""
var chosen := "fire"
var banner := {}
var streak := 0
var streak_left := 0.0
var scoped := false
var ducked := false
var shake := 0.0
var climb := 0.0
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
	arena.kick.connect(_recoil); arena.hurt.connect(_hurt); arena.dealt.connect(_dealt); arena.feed.connect(func(t, m): kills.push_front({"text": t, "mine": m, "left": 4.5}); kills.resize(mini(kills.size(), 5)))
## The view climbs with every shot and settles again, so long bursts need controlling.
func _recoil(id: String) -> void:
	var k: float = {"awm": 0.075, "kar98k": 0.055, "m1014": 0.05, "akm": 0.0125, "m416": 0.0085, "aug": 0.008, "ump45": 0.0075, "mp5": 0.0055, "m1911": 0.018, "rpg7": 0.06}.get(id, 0.002)
	if ducked: k *= 0.65
	pitch = minf(pitch + k, 0.35); climb += k * 0.75; yaw += randf_range(-k, k) * 0.35; shake = minf(1.0, shake + k * 9.0)
	if id in Look.SCOPES and id == "awm": scoped = false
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
func usable(id: String) -> bool: return not (id in ["scope", "view"] and style != "look") and not (dropping() and id not in ["jump", "view"]) and layout[id][2] > 0.01 and not (id in ["fire", "fire_left"] and style == "stick") and not (id == "take" and nearby == "")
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
		for id in BTN: if usable(id) and e.position.distance_to(spot(id)) < reach(id) + 10: touches[e.index] = {"button": id}; _tap(id); return
		var which := "move" if (e.position.x < size.x / 2) != Prefs.data.left_handed else "aim"
		touches[e.index] = {"look": true} if which == "aim" and style != "stick" else {"stick": which, "from": e.position, "at": e.position}
	elif e is InputEventScreenDrag and touches.has(e.index):
		if touches[e.index].has("stick"): touches[e.index].at = e.position
		# Dragging on the fire button also turns, so you can track a target while shooting.
		elif style == "look" and (touches[e.index].has("look") or touches[e.index].get("button") == "fire"): turn(e.relative * 0.0052)
	elif e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: turn(e.relative * 0.0026)
	elif e is InputEventMouseButton and e.pressed and style == "look" and not OS.has_feature("mobile") and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_V: _tap("view")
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
func _tap(id: String) -> void:
	if id == "scope" and style != "stick": scoped = not scoped; Sfx.play("tap")
	elif id == "view": Prefs.put("view3d", 1 - Prefs.data.view3d); Sfx.play("tap")
	elif id == "crouch": ducked = not ducked
	elif id in ["jump", "dash"]: ducked = false
func dropping() -> bool: return not editing and not arena.mine.is_empty() and arena.mine.alive and arena.mine.drop != "landed"
func gun_held() -> String: return "" if arena.mine.is_empty() else arena.mine.primary
func sight() -> float: return Look.SCOPES.get(gun_held(), 44.0)
func turn(by: Vector2) -> void: var fine := sight() / 66.0 if scoped else 1.0; yaw -= by.x * Prefs.data.look_speed * fine; pitch = clampf(pitch - by.y * Prefs.data.look_speed * 0.7 * fine, -0.75, 0.35)
func _exit_tree() -> void: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
func _process(dt: float) -> void:
	clock += dt; streak_left -= dt
	if editing: queue_redraw(); return
	var ease_down := minf(climb, climb * 5.0 * dt); climb -= ease_down; pitch -= ease_down; shake = maxf(0.0, shake - dt * 5.0)
	if not arena.mine.is_empty() and not arena.mine.alive: scoped = false; ducked = false
	if not banner.is_empty(): banner.left -= dt; if banner.left <= 0: banner = {}
	hit_flash = maxf(0, hit_flash - dt * 5); hurt_flash = maxf(0, hurt_flash - dt * 1.8)
	for a in [marks, numbers, kills]:
		for x in a: x.left -= dt
	marks = marks.filter(func(x): return x.left > 0); numbers = numbers.filter(func(x): return x.left > 0); kills = kills.filter(func(x): return x.left > 0)
	nearby = ""
	if not arena.mine.is_empty() and arena.mine.alive: for p in arena.snap.pickups: if p.weapon != null and Vector2(p.x - arena.mine.x, p.y - arena.mine.y).length() < 1.8: nearby = p.weapon
	queue_redraw(); _layers(); tick -= dt
	if tick > 0: return
	tick = 1.0 / 30.0
	if arena.mine.is_empty(): return
	if blocked != "": touches.clear(); _sticks(); Net.input(Vector2.ZERO, aim_angle, 0); return
	var m := move; var bits := 0; var a := aim
	if not OS.has_feature("mobile"):
		var keys := Vector2(int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)), int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W)))
		if keys != Vector2.ZERO: m = keys.normalized()
		for k in {KEY_SHIFT: 4, KEY_Q: 8, KEY_E: 16, KEY_R: 32, KEY_F: 2, KEY_G: 64, KEY_SPACE: 128, KEY_X: 256, KEY_CTRL: 512}: if Input.is_physical_key_pressed(k): bits |= {KEY_SHIFT: 4, KEY_Q: 8, KEY_E: 16, KEY_R: 32, KEY_F: 2, KEY_G: 64, KEY_SPACE: 128, KEY_X: 256, KEY_CTRL: 512}[k]
	for t in touches.values(): if t.has("button") and t.button != "crouch": bits |= BTN[t.button][0]
	if style != "stick":
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): bits |= 1
			scoped = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		if a.length() > 0.45: bits |= 1
		aim_angle = ahead.call()
		if bits & 3: aim_angle = _assist(aim_angle)
		a = Vector2.ZERO
	elif a.length() > 0.2: aim_angle = _assist(to_arena.call(a).angle())
	elif m.length() > 0.2 and bits & 18 == 0: aim_angle = to_arena.call(m).angle()
	elif bits & 18: aim_angle = _assist(aim_angle)
	if a.length() > 0.45: bits |= 1
	if ducked: bits |= 512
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
	pen.draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 6, Color(0, 0, 0, 0.55 * c.a)); pen.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, c)
func bar(r: Rect2, v: float, c: Color) -> void:
	pen.draw_rect(r, Color(0, 0, 0, 0.5)); pen.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(v, 0, 1), r.size.y)), c)
## Buttons, map and status sit on layers of their own and are drawn again only when they change. Building them
## afresh for every frame used to cost more than the whole 3D world.
var pen: CanvasItem = self
var layers := {}
func _layer(id: String, paint: Callable) -> void:
	var n := Control.new(); n.set_anchors_preset(Control.PRESET_FULL_RECT); n.mouse_filter = Control.MOUSE_FILTER_IGNORE; n.show_behind_parent = true; add_child(n)
	n.draw.connect(func(): if not editing and not arena.mine.is_empty(): pen = n; paint.call(); pen = self)
	layers[id] = {"node": n, "was": 0, "at": -1.0}
func _layers() -> void:
	if layers.is_empty():
		_layer("back", _back); _layer("map", func(): if show_map: _map(arena.mine)); _layer("info", func(): _status(arena.mine); _top(arena.mine); _feed()); _layer("pad", func(): _buttons(arena.mine)); _layer("stick", _thumbs)
	if arena.mine.is_empty(): return
	var me := arena.mine; var quick := func(v) -> int: return ceili(float(v) * 10)
	layers.back.node.queue_redraw()
	_fresh("map", [size, show_map, int(clock * 12)]); _fresh("info", [size, int(clock * 10)]); _fresh("stick", [size, move.snapped(Vector2(0.02, 0.02)), aim.snapped(Vector2(0.02, 0.02)), touches.values().map(func(t): return t.get("from")), style])
	_fresh("pad", [size, touches.values().map(func(t): return t.get("button", "")), scoped, ducked, nearby, quick.call(me.dash_cd), quick.call(me.ability_cd), quick.call(me.wall_cd), me.walls, Prefs.data.view3d, BTN.keys().filter(usable)])
func _fresh(id: String, now: Array) -> void:
	var h := now.hash(); if h != layers[id].was: layers[id].was = h; layers[id].node.queue_redraw()
func _back() -> void:
	if scoped and arena.mine.alive and gun_held() in Look.SCOPES: _scope()
	_edges(arena.mine)
func _feed() -> void:
	for i in kills.size(): words(Vector2(size.x - 100 - font.get_string_size(kills[i].text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x, 34 + i * 26), kills[i].text, 18, Color(Look.ION if kills[i].mine else Color.WHITE, minf(1, kills[i].left)))
func _draw() -> void:
	pen = self
	if editing: _draw_editor(); return
	if arena.mine.is_empty(): return
	var me := arena.mine; var c := size / 2
	for m in marks:
		var d := on_screen(m.angle); var a := d.angle(); var alpha: float = minf(1.0, m.left * 1.4); var r := minf(size.x, size.y) * 0.31; var w: float = 0.2 + m.power * 0.22
		for k in 3: pen.draw_arc(c, r + k * 7, a - w * (1.0 - k * 0.25), a + w * (1.0 - k * 0.25), 20, Color(m.colour, alpha * (0.95 - k * 0.28)), 9.0 - k * 2, true)
		var tip := c + d * (r + 38); var s := d.orthogonal() * 13
		pen.draw_colored_polygon(PackedVector2Array([tip, tip - d * 20 + s, tip - d * 20 - s]), Color(m.colour, alpha))
	for n in numbers:
		var p: Vector2 = project.call(arena.to_global(n.at)) if project.is_valid() else Vector2.INF
		if p.is_finite(): words(p + Vector2(n.drift * (1 - n.left), -46 * (1 - n.left)), str(int(ceil(n.value))), 25 + int(minf(n.value, 60) / 4), Color(n.colour, minf(1, n.left * 2)), true)
	if dropping(): _drop_view(c)
	elif me.alive and style != "stick": if not (scoped and gun_held() in Look.SCOPES): _crosshair(c)
	if me.alive and style == "stick":
		var at: Vector2 = project.call(arena.to_global(arena.my_position())) if project.is_valid() else Vector2.INF
		if at.is_finite():
			var d := on_screen(aim_angle)
			for k in 5: pen.draw_circle(at + d * (62 + k * 17), 2.6, Color(1, 1, 1, 0.55 - k * 0.09))
			if hit_flash > 0: for q in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]: pen.draw_line(at + d * 135 + q * 7, at + d * 135 + q * 16, Color(1, 1, 1, hit_flash), 3, true)
	if not banner.is_empty(): _banner(c)
	if not me.alive and arena.royale: words(Vector2(c.x, 130), "You placed %d. Watching the rest" % (arena.snap.drones.size() - int(me.score)), 26, Color.WHITE, true)
	elif not me.alive:
		pen.draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.02, 0.06, 0.45)); words(c - Vector2(0, 14), "Eliminated", 44, Look.HEALTH, true)
		words(c + Vector2(0, 30), "Back in %.1f" % me.respawn if me.respawn > 0 else "Waiting for the next wave", 22, Color.WHITE, true)
	elif me.stunned: words(c - Vector2(0, 90), "Stunned", 30, Color("fff1a8"), true)
	elif me.burning: words(c - Vector2(0, 90), "On fire! Dash to put it out", 26, Look.FIRE, true)
	if blocked != "": pen.draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.07, 0.6)); words(c, blocked, 28, Color.WHITE, true)
func _edges(me: Dictionary) -> void:
	var low: float = clampf(1.0 - me.hp / 35.0, 0, 1) * (0.45 + 0.25 * sin(clock * 6)) if me.alive else 0.0
	if hurt_flash > 0.01: _frame(hurt_colour, hurt_flash * 0.55, 110)
	if low > 0.01: _frame(Look.HEALTH, low * 0.6, 150)
	if me.burning and me.alive:
		_frame(Look.FIRE, 0.4, 90)
		# Licking flames along the bottom and sides.
		for i in 26:
			var x := size.x * i / 25.0; var h := 38 + 52 * absf(sin(clock * 5.0 + i * 1.7)) + 24 * sin(clock * 9.0 + i * 2.9); h *= 0.6 + absf(i / 25.0 - 0.5) * 1.6
			pen.draw_colored_polygon(PackedVector2Array([Vector2(x - 34, size.y), Vector2(x + sin(clock * 4 + i) * 10, size.y - h), Vector2(x + 34, size.y)]), Color(1.0, 0.36, 0.08, 0.34))
			pen.draw_colored_polygon(PackedVector2Array([Vector2(x - 17, size.y), Vector2(x + sin(clock * 5 + i) * 7, size.y - h * 0.55), Vector2(x + 17, size.y)]), Color(1.0, 0.82, 0.32, 0.4))
func _frame(c: Color, a: float, w: float) -> void:
	var on := Color(c, minf(a, 0.75)); var off := Color(c, 0); var s := size
	for q in [[Vector2.ZERO, Vector2(s.x, 0), Vector2(s.x, w), Vector2(0, w)], [Vector2(0, s.y), s, Vector2(s.x, s.y - w), Vector2(0, s.y - w)], [Vector2.ZERO, Vector2(0, s.y), Vector2(w, s.y), Vector2(w, 0)], [Vector2(s.x, 0), s, Vector2(s.x - w, s.y), Vector2(s.x - w, 0)]]:
		pen.draw_polygon(PackedVector2Array(q), PackedColorArray([on, on, off, off]))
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
	var q := Vector2(size.x - 42, 42); pen.draw_circle(q, 24, Color(0, 0, 0, 0.35)); for d in [Vector2(9, 9), Vector2(-9, 9)]: pen.draw_line(q - d, q + d, Color.WHITE, 3, true)
func _thumbs() -> void:
	for which in ["move", "aim"] if style == "stick" else ["move"]:
		var home := stick_home(which); var v := move if which == "move" else aim
		for t in touches.values(): if t.get("stick") == which: home = t.from
		var r: float = 70.0 * Prefs.data.stick_size; var c := Look.HEALTH if which == "aim" and v.length() > 0.45 else Color.WHITE
		pen.draw_circle(home, r, Color(0.05, 0.07, 0.14, 0.32)); pen.draw_arc(home, r, 0, TAU, 48, Color(c, 0.4), 2, true); pen.draw_circle(home + v * r, r * 0.42, Color(c, 0.34))
func _buttons(me: Dictionary) -> void:
	for id in BTN:
		if not usable(id): continue
		if id == "take": words(spot(id) - Vector2(0, reach(id) + 10), Look.WEAPONS[nearby][0], 22, Look.WEAPONS[nearby][1], true)
		var cd: float = me.dash_cd if id == "dash" else (me.ability_cd if id == "ability" else (me.wall_cd if id == "wall" and me.walls == 0 else 0.0))
		knob(id, touches.values().any(func(t): return t.get("button") == id) or (id == "scope" and scoped) or (id == "crouch" and ducked), cd, 2.5 if id == "dash" else (11.0 if id == "wall" else 20.0))
		if id == "wall" and me.walls > 0: words(spot(id) + Vector2(reach(id) * 0.55, reach(id) * 0.95), str(int(me.walls)), 24, Color("bfe9ff"))
func knob(id: String, down: bool, cd := 0.0, most := 1.0) -> void:
	var p := spot(id); var r := reach(id) * (0.93 if down else 1.0); var a: float = Prefs.data.hud_alpha; var hot := id in ["fire", "fire_left"]; var c := Color("ffb02e") if hot else Color.WHITE
	pen.draw_circle(p, r, Color(0.75, 0.25, 0.02, 0.55 * a) if hot else Color(0.04, 0.04, 0.05, 0.5 * a)); if down: pen.draw_circle(p, r, Color(1, 0.6, 0.15, 0.5 * a))
	pen.draw_arc(p, r, 0, TAU, 48, Color(c, (0.3 if cd > 0 else 0.9) * a), 3 if hot else 2, true); if hot: pen.draw_arc(p, r * 0.86, -2.6, 1.6, 40, Color(c, 0.4 * a), 2, true)
	icon(id, p, r * 0.5, Color(c.lerp(Color.WHITE, 0.6), (0.35 if cd > 0 else 1.0) * a))
	if cd > 0: pen.draw_arc(p, r - 4, -PI / 2, -PI / 2 + TAU * minf(1, cd / most), 40, Color(1, 0.7, 0.2, a), 5, true); pen.draw_string_outline(bold, p + Vector2(-9 if cd < 9 else -15, 11), str(ceili(cd)), HORIZONTAL_ALIGNMENT_LEFT, -1, 32, 8, Color(0, 0, 0, 0.8)); pen.draw_string(bold, p + Vector2(-9 if cd < 9 else -15, 11), str(ceili(cd)), HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color.WHITE)
## Hand-drawn symbols, so every control reads at a glance.
func icon(id: String, p: Vector2, s: float, c: Color) -> void:
	var poly := func(a: Array): pen.draw_colored_polygon(PackedVector2Array(a.map(func(q): return p + q * s)), c)
	match id:
		"fire", "fire_left":
			for k in [-1, 0, 1]: var o := Vector2(k * 0.52, 0.16 * absf(k)); poly.call([o + Vector2(-0.19, 0.7), o + Vector2(-0.19, -0.2), o + Vector2(-0.1, -0.52), o + Vector2(0, -0.72), o + Vector2(0.1, -0.52), o + Vector2(0.19, -0.2), o + Vector2(0.19, 0.7)])
		"fire2": pen.draw_circle(p + Vector2(0, 0.15) * s, s * 0.6, c); poly.call([Vector2(-0.2, -0.4), Vector2(-0.2, -0.85), Vector2(0.55, -0.85), Vector2(0.55, -0.62), Vector2(0.2, -0.62), Vector2(0.2, -0.4)])
		"dash": for k in 3: pen.draw_polyline(PackedVector2Array([p + Vector2(-0.8 + k * 0.5, -0.6) * s, p + Vector2(-0.3 + k * 0.5, 0) * s, p + Vector2(-0.8 + k * 0.5, 0.6) * s]), Color(c, c.a * (0.4 + k * 0.3)), s * 0.2, true)
		"shield": poly.call([Vector2(0, -0.9), Vector2(0.75, -0.6), Vector2(0.68, 0.2), Vector2(0, 0.95), Vector2(-0.68, 0.2), Vector2(-0.75, -0.6)])
		"ability": poly.call([Vector2(0.2, -0.95), Vector2(-0.6, 0.15), Vector2(-0.08, 0.15), Vector2(-0.22, 0.95), Vector2(0.6, -0.2), Vector2(0.06, -0.2)])
		"reload": pen.draw_arc(p, s * 0.7, 0.4, TAU - 0.5, 28, c, s * 0.24, true); poly.call([Vector2(0.95, -0.75), Vector2(0.95, 0.05), Vector2(0.25, -0.2)])
		"jump": poly.call([Vector2(0, -0.95), Vector2(0.65, -0.25), Vector2(0.28, -0.25), Vector2(0.28, 0.45), Vector2(-0.28, 0.45), Vector2(-0.28, -0.25), Vector2(-0.65, -0.25)]); pen.draw_line(p + Vector2(-0.6, 0.8) * s, p + Vector2(0.6, 0.8) * s, c, s * 0.18, true)
		"crouch": pen.draw_circle(p + Vector2(0.1, -0.62) * s, s * 0.24, c); pen.draw_polyline(PackedVector2Array([p + Vector2(0.05, -0.3) * s, p + Vector2(-0.3, 0.2) * s, p + Vector2(0.35, 0.25) * s, p + Vector2(0.2, 0.85) * s]), c, s * 0.24, true); pen.draw_line(p + Vector2(-0.6, 0.85) * s, p + Vector2(0.65, 0.85) * s, c, s * 0.14, true)
		"view": pen.draw_string(bold, p + Vector2(-s * 0.72, s * 0.42), "3RD" if Prefs.data.view3d == 0 else "1ST", HORIZONTAL_ALIGNMENT_LEFT, -1, int(s * 1.2), c)
		"wall": for q in [[-0.8, -0.75, 0.75], [0.05, -0.75, 0.75], [-0.8, -0.2, 0.35], [-0.35, -0.2, 0.75], [0.5, -0.2, 0.3], [-0.8, 0.35, 0.75], [0.05, 0.35, 0.75]]: pen.draw_rect(Rect2(p + Vector2(q[0], q[1]) * s, Vector2(q[2], 0.45) * s), Color("bfe9ff", c.a))
		"scope": pen.draw_arc(p, s * 0.72, 0, TAU, 40, c, s * 0.14, true); for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]: pen.draw_line(p + d * s * 0.3, p + d * s, c, s * 0.12, true)
		"take": poly.call([Vector2(-0.24, -0.9), Vector2(0.24, -0.9), Vector2(0.24, -0.1), Vector2(0.65, -0.1), Vector2(0, 0.6), Vector2(-0.65, -0.1), Vector2(-0.24, -0.1)]); pen.draw_line(p + Vector2(-0.75, 0.85) * s, p + Vector2(0.75, 0.85) * s, c, s * 0.2, true)
func _draw_editor() -> void:
	pen.draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.045, 0.05, 0.96))
	for x in 17: pen.draw_line(Vector2(size.x * x / 16, 0), Vector2(size.x * x / 16, size.y), Color(1, 1, 1, 0.045))
	for y in 10: pen.draw_line(Vector2(0, size.y * y / 9), Vector2(size.x, size.y * y / 9), Color(1, 1, 1, 0.045))
	for id in layout:
		if id == "aim": continue
		var off: bool = layout[id][2] < 0.01
		if off: layout[id][2] = 0.8
		if id == "move": var r := reach(id); pen.draw_circle(spot(id), r, Color(1, 1, 1, 0.12)); pen.draw_arc(spot(id), r, 0, TAU, 48, Color(1, 1, 1, 0.6), 2, true); pen.draw_circle(spot(id), r * 0.42, Color(1, 1, 1, 0.35))
		else: knob(id, false)
		words(spot(id) + Vector2(0, reach(id) + 24), {"move": "Move", "fire": "Fire", "fire_left": "Left fire", "fire2": "Alt weapon", "dash": "Dash", "shield": "Shield", "ability": "Power", "reload": "Reload", "take": "Pick up", "jump": "Jump", "crouch": "Crouch", "wall": "Ice wall", "scope": "Scope", "view": "1st / 3rd person"}[id] + (" (off, tap to add)" if off else ""), 20, Color("ffc53a") if id == chosen else Color(1, 1, 1, 0.75), true)
		if id == chosen: pen.draw_arc(spot(id), reach(id) + 7, 0, TAU, 48, Color("ffc53a"), 3, true)
		if off: layout[id][2] = 0.0
func _banner(c: Vector2) -> void:
	var t: float = 2.2 - banner.left; var pop := 1.0 + maxf(0.0, 0.18 - t) * 4.0; var a := minf(1.0, banner.left * 2.5); var y := size.y * 0.27; var w := 300.0 * minf(1.0, t * 7.0)
	# Flames licking off a torn orange strip.
	for i in 22:
		var x := c.x - w + w * 2 * i / 21.0; var hgt := 20 + 22 * absf(sin(clock * 9 + i * 1.9)) + 12 * sin(clock * 15 + i * 3.1)
		pen.draw_colored_polygon(PackedVector2Array([Vector2(x - 20, y - 20), Vector2(x + 14 + sin(clock * 8 + i) * 8, y - 24 - hgt), Vector2(x + 20, y - 20)]), Color(1.0, 0.45 + 0.3 * absf(sin(i * 2.3)), 0.08, 0.6 * a))
	pen.draw_colored_polygon(PackedVector2Array([Vector2(c.x - w + 18, y - 26), Vector2(c.x + w + 18, y - 26), Vector2(c.x + w - 18, y + 30), Vector2(c.x - w - 18, y + 30)]), Color(0.82, 0.24, 0.03, 0.92 * a))
	var sz := int(46 * pop); var tw := bold.get_string_size(banner.top, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	pen.draw_string_outline(bold, Vector2(c.x - tw / 2, y + 18), banner.top, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 12, Color(0.25, 0.05, 0, a)); pen.draw_string(bold, Vector2(c.x - tw / 2, y + 18), banner.top, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(1, 0.95, 0.8, a)); words(Vector2(c.x, y + 58), banner.who, 26, Color(1, 1, 1, a), true)
func _drop_view(c: Vector2) -> void:
	var me := arena.mine; var riding: bool = me.drop == "plane"; var line := "JUMP WHEN YOU SEE YOUR SPOT" if riding else ("STEER TO YOUR LANDING" if me.drop == "parachute" else "FREE FALL. PARACHUTE OPENS LOW")
	words(Vector2(c.x, size.y * 0.24), line, 32, Color("ffc53a"), true); words(Vector2(c.x, size.y * 0.24 + 34), "%d m up" % int(me.z), 24, Color.WHITE, true)
	if usable("jump"): pen.draw_arc(spot("jump"), reach("jump") + 9 + sin(clock * 6) * 4, 0, TAU, 40, Color("ffc53a"), 4, true)
	var x := size.x * 0.955; var t := size.y * 0.26; pen.draw_line(Vector2(x, t), Vector2(x, t + 150), Color(1, 1, 1, 0.5), 3); pen.draw_circle(Vector2(x, t + 150 * (1.0 - clampf(me.z / 75.0, 0, 1))), 7, Color("ffc53a"))
## The big island gets a map that follows you; small arenas show everything.
func _map(me: Dictionary) -> void:
	var wide := arena.half > 60; var near := 50.0 if not dropping() else arena.half; var o := Vector2(107, 107); var k := 88.0 / (near if wide else arena.half); var mid := Vector2(me.x, me.y) if wide and not dropping() else Vector2.ZERO; var shown := func(p: Vector2) -> bool: return absf(p.x) < 90 and absf(p.y) < 90
	pen.draw_rect(Rect2(14, 14, 186, 186), Color(0.03, 0.04, 0.09, 0.6)); pen.draw_rect(Rect2(14, 14, 186, 186), Color(1, 1, 1, 0.16), false, 1.5)
	for w in get_meta("walls", []):
		if w.kind in ["tree", "car", "crate"] and wide: continue
		var q := Rect2((Vector2(w.x - w.hx, w.y - w.hy) - mid) * k, Vector2(w.hx, w.hy) * 2 * k).intersection(Rect2(-91, -91, 182, 182)); if q.has_area(): pen.draw_rect(Rect2(q.position + o, q.size), Color(1, 1, 1, 0.3))
	if arena.snap.objective.safe != null:
		for pair in [[2, Look.ION, 2.0], [3, Color(1, 1, 1, 0.6), 1.0]]:
			var pts := PackedVector2Array(); var rad: float = arena.snap.objective.safe[pair[0]] * k
			for a in 73: var p := Vector2.from_angle(a * TAU / 72) * rad - mid * k; if shown.call(p): pts.append(p + o)
			for a in pts.size() - 1: if pts[a].distance_to(pts[a + 1]) < rad * 0.12 + 1: pen.draw_line(pts[a], pts[a + 1], pair[1], pair[2], true)
	for p in arena.snap.pickups:
		var at := (Vector2(p.x, p.y) - mid) * k
		if p.ready and shown.call(at) and not dropping(): pen.draw_circle(at + o, 2.6, {"health": Color("7ce0b0"), "armor": Look.ARMOUR, "energy": Look.SHIELD, "weapon": Color(1, 1, 1, 0.5)}[p.kind])
	if arena.snap.objective.plane != null: var l: Array = arena.snap.objective.plane; var way := Vector2.from_angle(l[3]); pen.draw_dashed_line(o - way * 81, o + way * 81, Color(1, 1, 1, 0.5), 2, 6); pen.draw_circle(o + Vector2(l[0], l[1]) * k, 5, Color("ffc53a"))
	for d in arena.snap.drones:
		# Rivals stay off the map in battle royale, like real scouting.
		if not d.alive or (arena.royale and int(d.id) != Net.me and (int(d.team) == 0 or d.team != me.team) and not d.exposed): continue
		var at := (Vector2(d.x, d.y) - mid) * k; if not shown.call(at): continue
		var f := Vector2.from_angle(d.aim); at += o
		pen.draw_colored_polygon(PackedVector2Array([at + f * 8, at - f * 5 + f.orthogonal() * 5, at - f * 5 - f.orthogonal() * 5]), Look.side(int(d.team), int(d.id), Net.me, int(me.team)))

func _scope() -> void:
	var c := size / 2 + Vector2(sin(clock * 1.1), cos(clock * 1.7)) * (2.0 if ducked else 5.0); var rad := size.y * 0.44; var ink := Color(0.01, 0.01, 0.012)
	pen.draw_arc(c, rad + size.x * 0.5, 0, TAU, 128, ink, size.x, false)
	for k in 7: pen.draw_arc(c, rad - k * 5, 0, TAU, 96, Color(0, 0, 0, 0.42 - k * 0.06), 6, true)
	pen.draw_arc(c, rad, 0, TAU, 128, Color(0.16, 0.17, 0.18), 5, true)
	for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN, Vector2.UP]:
		pen.draw_line(c + d * 9, c + d * rad, ink, 1.6, true); pen.draw_line(c + d * rad * 0.5, c + d * rad, ink, 6.0)
		for k in range(1, 6): var at: Vector2 = c + d * rad * 0.09 * k; var w := 9.0 if k % 2 == 0 else 5.0; pen.draw_line(at - d.orthogonal() * w, at + d.orthogonal() * w, ink, 1.6, true)
	pen.draw_circle(c, 2.4, Color(1, 0.12, 0.08)); var dist := arena.clear_run(Vector2(arena.mine.x, arena.mine.y), Vector2.from_angle(aim_angle), 99.0, 0.0)
	words(c + Vector2(rad * 0.52, rad * 0.3), "%d m" % int(dist), 24, Color(1, 0.35, 0.25)); words(c + Vector2(-rad * 0.68, rad * 0.3), "%dx" % (8 if gun_held() == "awm" else 4), 24, Color(1, 0.35, 0.25))
	if hit_flash > 0: for q in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]: pen.draw_line(c + q * 14, c + q * 26, Color(1, 0.2, 0.15, hit_flash), 4, true)
func _crosshair(c: Vector2) -> void:
	var hot := false; var me := arena.mine
	for d in arena.snap.drones:
		if d.alive and int(d.id) != Net.me and (int(d.team) == 0 or d.team != me.team):
			var to := Vector2(d.x - me.x, d.y - me.y); if absf(angle_difference(aim_angle, to.angle())) < 0.9 / maxf(to.length(), 1.0) and arena.clear_run(Vector2(me.x, me.y), to.normalized(), to.length(), 0.0) >= to.length() - 0.1: hot = true
	var col := Look.HEALTH if hot else Color.WHITE; var gap := (5.0 if scoped else 9.0) + shake * 16.0
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]: pen.draw_line(c + d * gap, c + d * (gap + 11), Color(0, 0, 0, 0.5), 5); pen.draw_line(c + d * gap, c + d * (gap + 11), col, 2.5, true)
	pen.draw_circle(c, 2.2, col)
	if hit_flash > 0: for q in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]: pen.draw_line(c + q * 13, c + q * 23, Color(1, 1, 1, hit_flash), 3.5, true)
