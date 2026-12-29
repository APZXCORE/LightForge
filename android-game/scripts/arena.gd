class_name Arena
extends Node3D
## Draws the server's match state. Arena x,y maps to local x,z, one unit per metre before the AR scale is applied.
signal hurt(hit: Dictionary, angle: float)
signal dealt(hit: Dictionary, at: Vector3)
signal kick(weapon: String)
signal killed(who: String)
signal feed(text: String, mine: bool)
const FLY := 1.1
var half := 20.0
var drones := {}
var shots := {}
var fields: Array[Node3D] = []
var decoys: Array[Node3D] = []
var pickups: Array[Node3D] = []
var fx: Node3D
var core: Node3D
var zone: MeshInstance3D
var reactor: Node3D
var snap := {}
var age := 0.0
var weapon_info := {}
var mine := {}
var names := {}
var accent := Look.ION
var around: Node3D
var ground: Array = []
var walls: Array = []
var fixed: Array = []
var ice := {}
var kicks := {}
var hide_me := false
var air: Node3D
## Which joined corners and props belong to each cover, and how far each one is lowered right now.
var covers := {}
var heights := {}
var town: Node3D
var theme_now := ""

func build(m: Dictionary, mode: String) -> void:
	for c in get_children(): c.queue_free()
	drones.clear(); shots.clear(); fields.clear(); decoys.clear(); pickups.clear(); snap = {}; mine = {}; mode_now = mode; safe_wall = null; watching = -1
	fx = Node3D.new(); add_child(fx)
	half = m.half
	var look: Array = Look.MAPS[m.id]
	accent = look[1]
	var here: String = m.id
	walls = m.walls; fixed = m.walls; ice.clear(); kicks.clear(); theme_now = here
	ground = [Look.part(self, _plane(half * 2), Props.ground(here, half, accent, false)), Look.part(self, Look.box(half * 2 + 0.3, 0.5, half * 2 + 0.3), Look.metal(Color("4a5066")), Vector3(0, -0.27, 0))]
	var rng := RandomNumberGenerator.new(); rng.seed = hash(here); var big := half > 60
	town = Node3D.new(); add_child(town); var lot := Build.Lot.new(town, 50.0 if big else 100.0, true)
	for i in m.walls.size(): lot.cover = i; Props.cover(lot, m.walls[i], here, rng)
	lot.finish(); covers = lot.pieces; heights.clear()
	around = Node3D.new(); add_child(around); lot = Build.Lot.new(around, 60.0, false); Props.surroundings(lot, here, half); lot.finish()
	ground.append(Look.part(around, _plane(900 if big else 260), Props.ground(here, half, accent, true), Vector3(0, -0.06, 0))); ground[2].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; retune()
	air = null
	zone = Look.part(self, Look.ring(m.zone_radius, 0.12), Look.beam(accent, 0.8), Vector3(0, 0.05, 0)); zone.visible = mode == "king_of_the_arena"
	core = Node3D.new(); add_child(core); core.visible = false
	Look.part(core, Look.ball(0.4), Look.glow(Color("fff1a8"), 3.0)); Look.part(core, Look.ring(0.7, 0.05), Look.glow(accent, 2.0), Vector3.ZERO, Vector3(0.6, 0, 0))
	reactor = Node3D.new(); add_child(reactor); reactor.visible = mode == "reactor_defense"
	Look.part(reactor, Look.tube(1.1, 1.7, 0.6, 8), Look.metal(Color("3c4460")), Vector3(0, 0.3, 0)); Look.part(reactor, Look.tube(0.55, 0.55, 2.6), Look.beam(accent, 0.7), Vector3(0, 1.6, 0)); Look.part(reactor, Look.ring(1.2, 0.1), Look.glow(accent, 2.0), Vector3(0, 1.5, 0))

## Fits the finished map to the graphics setting, without building it again.
func retune() -> void:
	if town == null or theme_now == "": return
	Build.restyle(); Props.trim(town, half > 60); Props.trim(around, half > 60)
	ground[0].material_override = Props.ground(theme_now, half, accent, false); ground[2].material_override = Props.ground(theme_now, half, accent, true)

func _plane(w: float) -> PlaneMesh: var q := PlaneMesh.new(); q.size = Vector2(w, w); return q

func apply(s: Dictionary) -> void:
	snap = s; age = 0.0
	var my_team := 0
	for d in s.drones: if int(d.id) == Net.me: mine = d; my_team = int(d.team)
	royale = s.objective.safe != null; my_team_now = my_team
	var seen := {}
	for d in s.drones:
		var id := int(d.id); seen[id] = 1; names[id] = d.name
		var c := Look.side(int(d.team), id, Net.me, my_team)
		if not drones.has(id) or drones[id].weapon != d.primary or drones[id].who != _who(d):
			var old: Vector3 = drones[id].root.position if drones.has(id) else Vector3(d.x, FLY, d.y)
			if drones.has(id): drones[id].root.queue_free()
			drones[id] = _drone(d, c, old)
		var v: Dictionary = drones[id]
		v.data = d
		if v.colour != c: var fresh := Look.team_glow(c); v.colour = c; v.trim.albedo_color = fresh.albedo_color; v.trim.emission = fresh.emission
		if d.alive and (v.dead or not v.root.visible): v.root.position = Vector3(d.x, FLY, d.y); v.dead = false; v.root.visible = true; v.gun.visible = true; if v.has("tree"): v.tree.active = true
		if not d.alive and not v.dead:
			v.dead = true
			if v.has("tree"): v.tree.active = false; v.player.play(v.death); v.gone = 2.6
			else: v.root.visible = false
		v.bar.visible = d.alive and id != Net.me
		if v.has("chute") and (d.drop != "parachute" or not d.alive): v.chute.queue_free(); v.erase("chute")
		v.shield.visible = d.shield or d.protected
		v.fire.emitting = d.burning and d.alive
		v.stun.visible = d.stunned
		v.hp.scale.x = maxf(d.hp / 100.0, 0.001); v.hp.position.x = (d.hp / 100.0 - 1.0) * 0.6
		v.ar.scale.x = maxf(d.armor / 50.0, 0.001); v.ar.position.x = (d.armor / 50.0 - 1.0) * 0.6
	for id in drones.keys(): if not seen.has(id): drones[id].root.queue_free(); drones.erase(id)
	seen = {}
	for p in s.shots:
		var id := int(p.id); seen[id] = 1
		if not shots.has(id):
			var n := Look.shot(p.weapon); add_child(n); n.position = Vector3(p.x, 0.22 if p.weapon == "claymore" else FLY + 0.2, p.y)
			shots[id] = {"root": n}
		shots[id].data = p
	for id in shots.keys(): if not seen.has(id): shots[id].root.queue_free(); shots.erase(id)
	_list(fields, s.fields, func(f): return _field(f.kind), func(n, f): n.position = Vector3(f.x, 0.1, f.y); n.scale = Vector3(f.r, f.r, f.r))
	_list(decoys, s.decoys, func(d): var r: Node3D = Look.fighter(Look.side(int(d.team), int(d.owner), Net.me, my_team), "m416", int(drones[int(d.owner)].data.avatar) if drones.has(int(d.owner)) else 0).root; return r, func(n, d): n.position = Vector3(d.x, FLY, d.y); n.rotation.y = -d.aim)
	_list(pickups, s.pickups, func(p): return _pickup(p), func(n, p): n.position = Vector3(p.x, 0.7, p.y); n.visible = p.ready)
	var o: Dictionary = s.objective
	if o.safe != null:
		if safe_wall == null: safe_wall = _barrier(); add_child(safe_wall)
		safe_wall.visible = o.safe[2] < half * 1.45; var z := maxf(o.safe[2], 0.05); safe_wall.scale = Vector3(z, 1, z)
	seen = {}; walls = fixed.duplicate()
	for w in s.ice:
		var id := int(w.id); seen[id] = 1; walls.append(w)
		if not ice.has(id): ice[id] = _ice_wall(w); add_child(ice[id])
		ice[id].get_child(0).material_override.set_shader_parameter("hp", w.hp)
	for id in ice.keys(): if not seen.has(id): ice[id].queue_free(); ice.erase(id)
	core.visible = o.core != null
	if o.core != null: core.position = Vector3(o.core[0], 2.2 if o.core_holder != null else 0.9, o.core[1])
	if zone.visible: zone.material_override.albedo_color = Color("ffffff") if o.contested else (Look.side(0, int(o.zone_holder), Net.me, 0) if o.zone_holder != null else accent)
	for e in s.events: _event(e)
func _list(nodes: Array[Node3D], data: Array, make: Callable, set_up: Callable) -> void:
	while nodes.size() > data.size(): nodes.pop_back().queue_free()
	for i in data.size():
		var kind: String = str(data[i].get("kind", "")) + str(data[i].get("weapon", ""))
		if i >= nodes.size() or nodes[i].get_meta("kind") != kind:
			var n: Node3D = make.call(data[i]); n.set_meta("kind", kind); add_child(n)
			if i < nodes.size(): nodes[i].queue_free(); nodes[i] = n
			else: nodes.append(n)
		set_up.call(nodes[i], data[i])
func _drone(d: Dictionary, c: Color, at: Vector3) -> Dictionary:
	var who := _who(d); var v := Look.drone(c, d.primary) if who == "drone" else Look.fighter(c, d.primary, int(d.avatar), who == "skeleton")
	var root := Node3D.new(); root.position = at; add_child(root)
	v.body = v.root; root.add_child(v.body); v.root = root; v.weapon = d.primary; v.data = d; v.colour = c; v.who = who; v.dead = false; v.gone = 0.0
	v.shield = Look.part(root, Look.ball(1.3, 24), Look.beam(Look.SHIELD, 0.2)); v.stun = Look.part(root, Look.ring(0.8, 0.05), Look.beam(Color("fff1a8")), Vector3(0, 0.5, 0))
	var shade := Look.part(root, Look.tube(0.6, 0.6, 0.01, 20), _flat(Color(0, 0, 0, 0.45)), Vector3(0, 0.02 - FLY, 0)); shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; shade.visible = Prefs.data.quality == 0
	v.fire = _flames(); root.add_child(v.fire)
	var bar := Node3D.new(); bar.position.y = 1.15; root.add_child(bar); v.bar = bar
	Look.part(bar, Look.box(1.3, 0.2, 0.01), _flat(Color(0, 0, 0, 0.6)), Vector3(0, 0.03, -0.02))
	v.hp = Look.part(bar, Look.box(1.2, 0.08, 0.01), _flat(Look.HEALTH)); v.ar = Look.part(bar, Look.box(1.2, 0.05, 0.01), _flat(Look.ARMOUR), Vector3(0, 0.085, 0))
	var l := Label3D.new(); l.text = d.name; l.font_size = 44; l.pixel_size = 0.008; l.outline_size = 10; l.position.y = 0.36; bar.add_child(l)
	bar.visible = int(d.id) != Net.me
	return v
func _flat(c: Color) -> StandardMaterial3D: var m := StandardMaterial3D.new(); m.albedo_color = c; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; return m
func _flames() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 12 if Prefs.data.quality == 0 else 26; p.lifetime = 0.55; p.local_coords = true; p.emitting = false; p.mesh = Look.puff(0.75)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; p.emission_sphere_radius = 0.4; p.direction = Vector3.UP; p.spread = 18; p.initial_velocity_min = 1.4; p.initial_velocity_max = 2.8; p.gravity = Vector3(0, 2, 0)
	var g := Gradient.new(); g.set_color(0, Color(1.0, 0.86, 0.45, 0.9)); g.set_color(1, Color(0.9, 0.15, 0.05, 0.0)); g.add_point(0.4, Color(1.0, 0.42, 0.1, 0.7)); p.color_ramp = g
	var c := Curve.new(); c.add_point(Vector2(0, 0.7)); c.add_point(Vector2(0.3, 1)); c.add_point(Vector2(1, 0.1)); p.scale_amount_curve = c
	return p
func _field(kind: String) -> Node3D:
	var n := Node3D.new()
	var c: Color = {"heal": Color("7ce0b0"), "time": Color("9b8cff"), "gravity": Color("5f7cff"), "bomb": Color("ff7ad1")}[kind]
	Look.part(n, Look.ball(1.0, 24), Look.beam(c, 0.13)); Look.part(n, Look.ring(1.0, 0.02), Look.beam(c)); Look.part(n, Look.ring(0.6, 0.015), Look.beam(c, 0.6))
	return n
func _pickup(p: Dictionary) -> Node3D:
	var n := Node3D.new(); var kind: String = p.kind
	if kind == "weapon":
		var tint: Color = Look.WEAPONS[p.weapon][1]; var g := Look.gun(p.weapon); g.scale = Vector3.ONE * 1.7; g.position.x = -0.3; n.add_child(g)
		Look.part(n, Look.ring(0.8, 0.05), Look.team_glow(tint), Vector3(0, -0.62, 0)); Look.part(n, Look.tube(0.25, 0.5, 3.2, 10), Look.beam(tint, 0.14), Vector3(0, 0.9, 0))
		return n
	var c: Color = {"health": Color("7ce0b0"), "armor": Look.ARMOUR, "energy": Look.SHIELD}[kind]
	match kind:
		"health": Look.part(n, Look.box(0.7, 0.22, 0.22), Look.glow(c)); Look.part(n, Look.box(0.22, 0.7, 0.22), Look.glow(c))
		"armor": Look.part(n, Look.tube(0.42, 0.12, 0.6, 6), Look.glow(c, 1.0))
		_: Look.part(n, Look.tube(0.0, 0.3, 0.45, 4), Look.glow(c), Vector3(0, 0.22, 0)); Look.part(n, Look.tube(0.3, 0.0, 0.45, 4), Look.glow(c), Vector3(0, -0.22, 0))
	return n

func _near(x: float, y: float) -> float: return 0.35 if mine.is_empty() else clampf(1.15 - Vector2(x - mine.x, y - mine.y).length() / 26.0, 0.0, 1.0)
func _event(e: Dictionary) -> void:
	match e.e:
		"fire":
			var a := Vector3(e.x, FLY + 0.25, e.y); var b := Vector3(e.tx, FLY + 0.25, e.ty); var c: Color = Look.WEAPONS[e.weapon][1]
			var who := int(e.id)
			if who == Net.me: kick.emit(e.weapon)
			if drones.has(who): a.y += drones[who].data.z; b.y += drones[who].data.z
			kicks[who] = 0.16
			if e.weapon in Look.SCOPES: _line(a, b, Color("ffe6b0"), false)
			if e.weapon != "claymore": _flash(a + (b - a).normalized() * 1.05)
			Sfx.play({"awm": "sniper", "kar98k": "sniper", "m1014": "shotgun", "rpg7": "launch", "claymore": "tap", "flamethrower": "flame", "m1911": "pistol", "mp5": "smg", "ump45": "smg"}.get(e.weapon, "rifle"), _near(e.x, e.y) * (0.8 if int(e.id) == Net.me else 0.45))
		"hit":
			var at := Vector3(e.x, FLY, e.y)
			var c := kind_colour(e)
			if not e.burn: _sparks(at, c)
			if int(e.victim) == Net.me:
				hurt.emit(e, atan2(e.fy - e.y, e.fx - e.x))
				Sfx.play("armour" if e.absorbed > e.amount else "hurt"); Sfx.buzz(25)
			elif int(e.attacker) == Net.me: dealt.emit(e, at + Vector3(0, 0.9, 0)); Sfx.play("hit", 0.7)
		"kill":
			for k in 5: _smoke(Vector3(e.x, 0.4 + k * 0.3, e.y), Color(0.9, 0.35, 0.2, 0.5), 0.9)
			var killer: String = names.get(int(e.killer), "The zone"); var how: String = Look.WEAPONS[e.weapon][0] if e.weapon != null else "its edge"
			var involved := Net.me in [int(e.killer), int(e.victim)]
			feed.emit("%s eliminated %s with %s" % ["You" if int(e.killer) == Net.me else killer, "you" if int(e.victim) == Net.me else names.get(int(e.victim), "a drone"), how], involved)
			if int(e.killer) == Net.me: Sfx.play("kill"); Sfx.buzz(60); killed.emit(names.get(int(e.victim), "A rival"))
			elif int(e.victim) == Net.me: Sfx.play("death"); Sfx.buzz(250)
			elif e.assist != null and int(e.assist) == Net.me: feed.emit("Assist", true)
		"explosion": _boom(Vector3(e.x, FLY - 0.2, e.y), Look.WEAPONS[e.weapon][1], e.r); Sfx.play("boom", _near(e.x, e.y) * 0.8)
		"ice_up": _wave(Vector3(e.x, 0.2, e.y), Color("9fdcff"), 2.4); Sfx.play("shield", _near(e.x, e.y))
		"ice_broken":
			for k in 9: var n := Look.part(fx, Look.box(0.35, 0.35, 0.12), Look.beam(Color("bfe9ff"), 0.8), Vector3(e.x, 1, e.y), Vector3(randf() * 3, randf() * 3, 0)); n.create_tween().tween_property(n, "position", Vector3(e.x + randf_range(-2, 2), 0.1, e.y + randf_range(-2, 2)), 0.6).set_ease(Tween.EASE_IN); _fade(n, 0.7)
			Sfx.play("armour", _near(e.x, e.y))
		"dash": _puff(Vector3(e.x, FLY, e.y), Look.ION, 1.4, 0.25); Sfx.play("dash", _near(e.x, e.y) * 0.6)
		"ability_used": _wave(Vector3(e.x, 0.3, e.y), Color("9b8cff"), 6.5); Sfx.play("ability", _near(e.x, e.y))
		"pickup": if int(e.id) == Net.me: Sfx.play("pickup")
		"spawn": _wave(Vector3(e.x, 0.2, e.y), Look.ION, 2.0)
		"infected": feed.emit("%s infected" % ("You are" if int(e.id) == Net.me else names.get(int(e.id), "A drone") + " is"), int(e.id) == Net.me); Sfx.play("wave")
		"wave": feed.emit("Wave %d" % int(e.number), true); Sfx.play("wave")
static func kind_colour(e: Dictionary) -> Color:
	if e.burn: return Look.FIRE
	return Look.HEALTH if e.amount >= e.absorbed else (Look.ARMOUR if e.amount > 0.05 else Look.SHIELD)

func _fade(n: MeshInstance3D, sec: float, grow := Vector3.ZERO) -> void:
	var t := n.create_tween().set_parallel()
	t.tween_property(n.material_override, "albedo_color:a", 0.0, sec)
	if grow != Vector3.ZERO: t.tween_property(n, "scale", grow, sec).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	t.chain().tween_callback(n.queue_free)
func _flash(at: Vector3) -> void:
	_fade(Look.part(fx, Look.puff(randf_range(0.7, 1.0)), _flash_mat(), at), 0.07)
func _flash_mat() -> StandardMaterial3D: var m: StandardMaterial3D = Look.puff(1).material.duplicate(); m.albedo_color = Color(1, 0.8, 0.4); m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; m.vertex_color_use_as_albedo = false; return m
func _ice_wall(w: Dictionary) -> Node3D:
	var n := Node3D.new(); n.position = Vector3(w.x, 0, w.y); var s := Shader.new()
	s.code = """shader_type spatial; render_mode cull_back, specular_schlick_ggx; uniform float hp = 1.0; varying vec3 q;
float h(vec3 v){ return fract(sin(dot(v, vec3(12.9, 78.2, 37.7))) * 43758.5); }
void vertex(){ q = VERTEX; }
void fragment(){ vec2 u = vec2(q.x + q.z, q.y) * 1.6; vec2 g = floor(u), f = fract(u); float d = 9.0, d2 = 9.0; for (int y = -1; y < 2; y++) for (int x = -1; x < 2; x++) { vec2 o = vec2(float(x), float(y)); vec2 p = o + vec2(h(vec3(g + o, 1.0)), h(vec3(g + o, 2.0))) - f; float l = length(p); if (l < d) { d2 = d; d = l; } else if (l < d2) d2 = l; }
 float crack = 1.0 - smoothstep(0.0, 0.03 + (1.0 - hp) * 0.16, d2 - d); float rim = pow(1.0 - dot(NORMAL, VIEW), 2.0); ALBEDO = mix(vec3(0.45, 0.74, 0.92), vec3(0.93, 0.98, 1.0), clamp(crack + d * 0.35, 0.0, 1.0)); ROUGHNESS = 0.12; EMISSION = vec3(0.25, 0.5, 0.7) * (rim * 0.7 + 0.12); }"""
	var m := ShaderMaterial.new(); m.shader = s; Look.part(n, Look.box(w.hx * 2, w.h, w.hy * 2), m, Vector3(0, w.h / 2, 0))
	n.scale.y = 0.05; n.create_tween().tween_property(n, "scale:y", 1.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return n
func _puff(at: Vector3, c: Color, r: float, sec: float) -> void: _fade(Look.part(fx, Look.ball(r, 10), Look.beam(c, 0.8), at), sec)
func _wave(at: Vector3, c: Color, r: float) -> void: _fade(Look.part(fx, Look.ring(1.0, 0.05), Look.beam(c), at, Vector3.ZERO, Vector3.ONE * 0.2), 0.6, Vector3(r, 1.0, r))
func _smoke(at: Vector3, c: Color, r: float, sec := 0.5) -> void:
	var m: StandardMaterial3D = Look.puff(1).material.duplicate(); m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; m.billboard_keep_scale = true; m.vertex_color_use_as_albedo = false; m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX; m.albedo_color = c
	var n := Look.part(fx, Look.puff(1), m, at, Vector3.ZERO, Vector3.ONE * r * 0.5); n.create_tween().tween_property(n, "position", at + Vector3(randf_range(-0.4, 0.4), 0.7, randf_range(-0.4, 0.4)) * r, sec); _fade(n, sec, Vector3.ONE * r * 1.6)
## Fireball, smoke and debris built from soft sprites, so it never whites out the screen.
func _boom(at: Vector3, c: Color, r: float) -> void:
	for k in 4 if Prefs.data.quality == 0 else 9:
		var a := randf() * TAU; var out := Vector3(cos(a), randf_range(0.0, 0.8), sin(a)) * r * randf_range(0.1, 0.55)
		_smoke(at + out, Color(1.0, randf_range(0.4, 0.75), 0.15, 0.85), r * 0.5, 0.35); _smoke(at + out * 1.2 + Vector3(0, 0.5, 0), Color(0.16, 0.15, 0.15, 0.55), r * 0.7, 1.1)
		var n := Look.part(fx, Look.box(0.16, 0.1, 0.12), Look.metal(Color("4a443d"), 0.9), at, Vector3(a, a * 2, 0)); var t := n.create_tween(); t.tween_property(n, "position", at + out * 2.4 + Vector3(0, 0.8, 0), 0.25).set_ease(Tween.EASE_OUT); t.tween_property(n, "position", Vector3(at.x + out.x * 3.2, 0.05, at.z + out.z * 3.2), 0.35).set_ease(Tween.EASE_IN); t.tween_callback(n.queue_free)
	_wave(Vector3(at.x, 0.1, at.z), c, r)
func _sparks(at: Vector3, c: Color) -> void:
	for k in 2 if Prefs.data.quality == 0 else 4:
		var n := Look.part(fx, Look.box(0.22, 0.04, 0.04), Look.beam(c), at, Vector3(0, randf() * TAU, randf())); n.create_tween().tween_property(n, "position", at + Vector3(randf_range(-1, 1), randf_range(0, 1), randf_range(-1, 1)), 0.22); _fade(n, 0.22)
func _line(a: Vector3, b: Vector3, c: Color, jagged: bool) -> void:
	var pts := [a]
	var steps := 5 if jagged else 1
	for k in range(1, steps): pts.append(a.lerp(b, float(k) / steps) + Vector3(randf_range(-0.35, 0.35), randf_range(-0.25, 0.25), randf_range(-0.35, 0.35)))
	pts.append(b)
	for k in pts.size() - 1:
		var d: Vector3 = pts[k + 1] - pts[k]
		if d.length() < 0.01: continue
		for w in [[0.03, Color.WHITE], [0.1, c]]:
			var n := Look.part(fx, Look.box(d.length(), w[0], w[0]), Look.beam(w[1], 0.8), (pts[k] + pts[k + 1]) / 2)
			n.basis = Basis(d.normalized(), Vector3.UP, d.normalized().cross(Vector3.UP).normalized()) if absf(d.normalized().y) < 0.95 else Basis.IDENTITY
			_fade(n, 0.1 if jagged else 0.28)

func _process(dt: float) -> void:
	if snap.is_empty(): return
	age += dt
	var lead := minf(age, 0.12); var k := 1.0 - exp(-18.0 * dt)
	var cam := get_viewport().get_camera_3d()
	for id in drones:
		var v: Dictionary = drones[id]; var d: Dictionary = v.data
		if v.dead: v.gun.visible = false; v.gone -= dt; if v.gone <= 0: v.root.visible = false
		if not d.alive: continue
		var to := Vector3(d.x + d.vx * lead, FLY + float(d.z) + (0.0 if v.has("tree") else sin(Time.get_ticks_msec() * 0.003 + id) * 0.06), d.y + d.vy * lead)
		v.root.position = to if v.root.position.distance_to(to) > 6.0 else v.root.position.lerp(to, k)
		v.body.rotation.y = lerp_angle(v.body.rotation.y, -d.aim, k)
		var tilt := Vector2(d.vx, d.vy).rotated(-d.aim) * 0.028
		if v.has("tree"):
			v.body.visible = not (hide_me and id == Net.me)
			v.turn.scale.y = lerpf(v.turn.scale.y, v.size * (0.66 if d.crouched else 1.0), k); v.fall = lerpf(v.get("fall", 0.0), 1.0 if d.z > 0.1 and d.z < 1.4 else 0.0, k)
			var chute: bool = d.drop == "parachute"
			if chute and not v.has("chute"): v.chute = Look.parachute(v.colour); v.root.add_child(v.chute); v.chute.scale = Vector3.ONE * 0.1; v.chute.create_tween().tween_property(v.chute, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT); if id == Net.me: Sfx.play("dash")
			elif not chute and v.has("chute"): v.chute.queue_free(); v.erase("chute")
			if chute: v.chute.rotation.y = -d.aim
			v.body.rotation.z = lerpf(v.body.rotation.z, -1.25 if d.drop == "falling" else 0.0, k * 0.4); v.gun.visible = d.drop == "landed"
			if d.drop == "plane": v.body.visible = false
			var back: float = maxf(0.0, kicks.get(id, 0.0) - dt); kicks[id] = back; Look.grip(v, back * 0.6)
			var go := Vector2(d.vx, d.vy).rotated(-d.aim) / 7.5; v.walk = v.get("walk", Vector2.ZERO).lerp(Vector2(go.y, go.x).limit_length(1), k); v.tree.set("parameters/legs/blend_position", v.walk)
			if cam and v.bar.visible: v.bar.global_basis = cam.global_basis.orthonormalized() * Basis.from_scale(global_basis.get_scale())
			continue
		v.body.rotation.z = lerpf(v.body.rotation.z, -tilt.x, k); v.body.rotation.x = lerpf(v.body.rotation.x, tilt.y, k)
		for r in v.rotors: r.rotation.y += dt * 2.6
		v.stun.rotation.y += dt * 6.0
		if cam and v.bar.visible: v.bar.global_basis = cam.global_basis.orthonormalized() * Basis.from_scale(global_basis.get_scale())
	# Tags keep a readable size: never larger than they look at eight metres, and hidden right in your face.
	if cam: for id in drones: var v: Dictionary = drones[id]; if v.root.visible and v.bar.visible: var far := cam.global_position.distance_to(v.bar.global_position) / maxf(global_basis.get_scale().x, 0.001); v.bar.scale *= clampf(far / 8.0, 0.02 if far < 1.6 else 0.25, 1.0)
	for id in shots:
		var p: Dictionary = shots[id].data; var n: Node3D = shots[id].root
		n.position = n.position.lerp(Vector3(p.x + p.vx * lead, n.position.y, p.y + p.vy * lead), 1.0 - exp(-30.0 * dt))
		if p.vx or p.vy: n.rotation.y = -atan2(p.vy, p.vx)
	for n in fields: n.rotation.y += dt * 2.0
	for n in pickups: n.rotation.y += dt * 1.5
	var line = snap.objective.plane
	if line != null:
		if air == null: air = Look.plane(); add_child(air); air.position = Vector3(line[0], line[2] + 3, line[1])
		air.rotation.y = -line[3]; air.position = air.position.lerp(Vector3(line[0], line[2] + 3, line[1]) + Vector3(cos(line[3]), 0, sin(line[3])) * lead * 11.5, k)
	elif air: air.position += Vector3(cos(-air.rotation.y), 0.12, sin(-air.rotation.y)) * dt * 14; if air.position.length() > 260: air.queue_free(); air = null
	core.rotation.y += dt * 2.0; reactor.rotation.y += dt * 0.4
func my_position() -> Vector3: return drones[Net.me].root.position if drones.has(Net.me) else Vector3.ZERO
## Whoever the camera should follow: you, or a survivor once you are out of a battle royale.
func watched() -> Vector3:
	if royale and not mine.is_empty() and not mine.alive and drones.has(Net.me) and drones[Net.me].gone <= 0:
		if not (drones.has(watching) and drones[watching].data.alive): for id in drones: if drones[id].data.alive: watching = id
		if drones.has(watching): return drones[watching].root.position
	return my_position()
var royale := false
var watching := -1
var my_team_now := 0
var safe_wall: Node3D
func _who(d: Dictionary) -> String:
	if d.name == "Rogue" and d.bot and int(d.id) >= 10000: return "drone"
	if mode_now == "infection" and int(d.team) == 2: return "skeleton"
	return "person%d" % int(d.avatar)
var mode_now := ""
func _barrier() -> Node3D:
	var s := Shader.new(); s.code = """shader_type spatial; render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
varying float y; void vertex(){ y = UV.y; }
void fragment(){ float g = smoothstep(0.46, 0.5, abs(fract(UV.x * 120.0) - 0.5)) + smoothstep(0.47, 0.5, abs(fract(UV.y * 12.0 - TIME * 0.4) - 0.5)); ALBEDO = mix(vec3(0.25, 0.55, 1.0), vec3(0.75, 0.4, 1.0), y); ALPHA = clamp(0.10 + g * 0.35, 0.0, 0.7) * smoothstep(0.0, 0.35, y); }"""
	var m := ShaderMaterial.new(); m.shader = s; var t := Look.tube(1, 1, 16, 72); t.cap_top = false; t.cap_bottom = false
	var n := Node3D.new(); Look.part(n, t, m, Vector3(0, 8, 0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n
## How far a ray travels before cover stops it, in arena units.
func clear_run(from: Vector2, dir: Vector2, most: float, pad := 0.3) -> float:
	var best := most
	for w in walls:
		var lo := 0.0; var hi := best
		for ax in [[from.x, dir.x, w.x, w.hx + pad], [from.y, dir.y, w.y, w.hy + pad]]:
			if absf(ax[1]) < 0.00001:
				if absf(ax[0] - ax[2]) > ax[3]: hi = -1.0
			else:
				var a: float = (ax[2] - ax[3] - ax[0]) / ax[1]; var b: float = (ax[2] + ax[3] - ax[0]) / ax[1]
				lo = maxf(lo, minf(a, b)); hi = minf(hi, maxf(a, b))
		if lo <= hi: best = minf(best, lo)
	return best
## Lowers any building standing between a high camera and the player. Shots still use the full wall.
func reveal(from: Vector3, dt: float) -> void:
	var me := my_position(); var a := Vector2(me.x, me.z); var b := Vector2(from.x, from.z); var d := b - a
	for i in fixed.size():
		var w: Dictionary = fixed[i]; var hide := false
		for k in 7:
			var t := k / 6.0; var p := a + d * t; var high := lerpf(me.y, from.y, t)
			if absf(p.x - w.x) < w.hx + 0.9 and absf(p.y - w.y) < w.hy + 0.9 and high < w.h * 1.4: hide = true
		var was: float = heights.get(i, 1.0); var goal := 0.16 if hide else 1.0
		if was == goal or not covers.has(i): continue
		var now := lerpf(was, goal, 1.0 - exp(-10.0 * dt)); if absf(now - goal) < 0.01: now = goal
		heights[i] = now; Build.lower(covers[i], now)
