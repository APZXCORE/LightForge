class_name Look
## Colours, names and original models built from code, so there are no asset files to license.
const INK := Color("0a0c16")
const MIST := Color("aab2cf")
const ION := Color("7fd6ff")
const HEALTH := Color("ff5d6c")
const ARMOUR := Color("ffc45e")
const SHIELD := Color("6cc8ff")
const FIRE := Color("ff7a2f")
const WEAPONS := {
	"photon_blaster": ["Photon Blaster", Color("7fe3ff"), "Quick, accurate bolts."], "plasma_rifle": ["Plasma Rifle", Color("7dffb0"), "Bursts on impact."],
	"quantum_cannon": ["Quantum Cannon", Color("b79bff"), "Passes through every drone in line."], "void_launcher": ["Void Launcher", Color("8a5cff"), "Slow orb that ignores walls."],
	"arc_lightning": ["Arc Lightning", Color("9fc4ff"), "Short range, jumps between targets."], "energy_sniper": ["Energy Sniper", Color("ff7ad1"), "Instant, long range, beats armour."],
	"gravity_bomb": ["Gravity Bomb", Color("5f7cff"), "Pulls drones in, then detonates."], "pulse_repeater": ["Pulse Repeater", Color("ffe27a"), "Very fast, weak against armour."],
	"prism_scatter": ["Prism Scatter", Color("ff9de1"), "Eight shards at close range."], "solar_flare": ["Solar Flare", Color("ff8a3c"), "Sets drones alight. Dash to put it out."],
	"seeker_swarm": ["Seeker Swarm", Color("d8ff7a"), "Twin missiles that turn to follow."], "nova_mine": ["Nova Mine", Color("ff5d6c"), "Drop and wait. EMP clears it."]}
const ABILITIES := {"emp_blast": ["EMP Blast", "Stuns nearby drones. A raised shield blocks it."], "time_distortion": ["Time Distortion", "Slows enemies and their shots."], "gravity_field": ["Gravity Field", "Drags enemies in. Dash to break free."],
	"overcharge": ["Overcharge", "Harder, faster shots for five seconds."], "holographic_decoy": ["Holographic Decoy", "Sends out a copy that draws fire."]}
const MAPS := {"neon_city": [Color("e069b8"), Color("4fb6ff"), "tower"], "quantum_reactor": [Color("5b7cff"), Color("69e0d2"), "barrier"], "void_station": [Color("8f86ff"), Color("c9d2ff"), "panel"],
	"cyber_underground": [Color("ffb45e"), Color("e0598b"), "barrier"], "alien_frontier": [Color("93dd6c"), Color("b06cff"), "crystal"], "energy_laboratory": [Color("ffe07a"), Color("6bd3ff"), "panel"]}
const MODES := {"free_for_all": "Free for All", "team_deathmatch": "Team Deathmatch", "core_rush": "Core Rush", "king_of_the_arena": "King of the Arena", "survival": "Survival", "infection": "Infection", "reactor_defense": "Reactor Defense", "battle_royale": "Battle Royale"}

static func title(id: String) -> String: return MODES.get(id, id.capitalize())
static func side(team: int, id: int, mine: int, my_team: int) -> Color:
	if id == mine: return ION
	if team == 0: return HEALTH
	return Color("8fe6b4") if team == my_team else HEALTH
static func glow(c: Color, power := 1.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c; m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = power
	return m
## Saturated and only gently lit, so team colours never wash out to white.
static func team_glow(c: Color) -> StandardMaterial3D:
	var deep := Color.from_hsv(c.h, minf(1.0, c.s * 1.5 + 0.12), c.v)
	var m := glow(deep, 0.55); m.albedo_color = deep.darkened(0.25); m.roughness = 0.5
	return m
## Soft round sprite for fire and embers. Chunky meshes read as blocks up close.
static func puff(size: float) -> QuadMesh:
	var g := Gradient.new(); g.set_color(0, Color.WHITE); g.set_color(1, Color(1, 1, 1, 0)); g.add_point(0.35, Color(1, 1, 1, 0.55))
	var t := GradientTexture2D.new(); t.gradient = g; t.fill = GradientTexture2D.FILL_RADIAL; t.fill_from = Vector2(0.5, 0.5); t.fill_to = Vector2(1.0, 0.5); t.width = 64; t.height = 64
	var m := beam(Color.WHITE); m.albedo_texture = t; m.vertex_color_use_as_albedo = true; m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var q := QuadMesh.new(); q.size = Vector2(size, size * 1.35); q.material = m
	return q
static func beam(c: Color, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c, alpha); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.no_depth_test = false
	return m
static func metal(c: Color, rough := 0.35) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c; m.metallic = 0.75; m.roughness = rough
	return m
static func part(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, size := Vector3.ONE) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh; n.material_override = mat; n.position = pos; n.rotation = rot; n.scale = size
	parent.add_child(n)
	return n
static func ball(r: float, seg := 16) -> SphereMesh: var m := SphereMesh.new(); m.radius = r; m.height = r * 2; m.radial_segments = seg; m.rings = seg / 2; return m
static func ring(r: float, w: float) -> TorusMesh: var m := TorusMesh.new(); m.inner_radius = r - w; m.outer_radius = r; m.rings = 28; m.ring_segments = 8; return m
static func tube(top: float, bottom: float, h: float, seg := 12) -> CylinderMesh: var m := CylinderMesh.new(); m.top_radius = top; m.bottom_radius = bottom; m.height = h; m.radial_segments = seg; m.rings = 1; return m
static func box(x: float, y: float, z: float) -> BoxMesh: var m := BoxMesh.new(); m.size = Vector3(x, y, z); return m

## Faces +X. Returns {root, rotors, gun, trim}. Body and blasters are Kenney's CC0 models; the lit parts are ours.
static func drone(c: Color, weapon: String) -> Dictionary:
	var root := Node3D.new(); var trim := team_glow(c); var rotors := []
	var body := Props.load_model("res://assets/models/kenney/enemy-flying.glb"); var b := Props.bounds(body); var k := 1.95 / maxf(b.size.x, b.size.z)
	var turn := Node3D.new(); turn.rotation.y = PI / 2; root.add_child(turn); body.scale *= k; body.position = -b.get_center() * k; turn.add_child(body)
	var hoop := part(root, ring(1.12, 0.13), trim, Vector3(0, -0.12, 0)); rotors.append(hoop)
	for a in 3: part(hoop, box(0.3, 0.16, 0.2), trim, Vector3(cos(a * TAU / 3), 0, sin(a * TAU / 3)) * 1.06, Vector3(0, -a * TAU / 3, 0))
	part(root, tube(0.2, 0.02, 0.35, 10), beam(c, 0.5), Vector3(0, -0.55, 0))
	var g := gun(weapon); g.position = Vector3(0.35, -0.32, 0.0); root.add_child(g)
	return {"root": root, "rotors": rotors, "gun": g, "trim": trim}

## Each weapon has its own silhouette, readable from above.
static func gun(id: String) -> Node3D:
	var n := Node3D.new()
	var c: Color = WEAPONS[id][1] if WEAPONS.has(id) else ION
	var body := metal(Color("3c4460")); var lit := glow(c, 2.4); var side := Vector3(0, 0, -PI / 2)
	var real := Props.load_model("res://assets/models/kenney/%s.glb" % ("blaster-repeater" if id in ["pulse_repeater", "plasma_rifle", "solar_flare", "seeker_swarm"] else "blaster"))
	var b := Props.bounds(real); var zoom := 0.75 / maxf(b.size.z, 0.01); var turn := Node3D.new(); turn.rotation.y = -PI / 2; n.add_child(turn); real.scale *= zoom; real.position = -b.get_center() * zoom; turn.add_child(real)
	match id:
		"photon_blaster": part(n, tube(0.035, 0.05, 0.4), body, Vector3(0.33, 0, 0), side); part(n, ball(0.05), lit, Vector3(0.54, 0, 0))
		"plasma_rifle": part(n, tube(0.06, 0.08, 0.42), body, Vector3(0.33, 0, 0), side); part(n, ball(0.1), lit, Vector3(0.05, 0.1, 0))
		"quantum_cannon":
			part(n, tube(0.1, 0.1, 0.5), body, Vector3(0.36, 0, 0), side)
			for k in 3: part(n, ring(0.15, 0.03), lit, Vector3(0.22 + k * 0.15, 0, 0), side)
		"void_launcher": part(n, tube(0.17, 0.09, 0.36), body, Vector3(0.3, 0, 0), side); part(n, ball(0.13), lit, Vector3(0.46, 0, 0))
		"arc_lightning":
			for s in [-1, 1]: part(n, tube(0.015, 0.04, 0.45), body, Vector3(0.34, 0, 0.08 * s), Vector3(0, 0.12 * s, -PI / 2))
			part(n, ball(0.07), lit, Vector3(0.52, 0, 0))
		"energy_sniper": part(n, tube(0.025, 0.04, 0.85), body, Vector3(0.55, 0, 0), side); part(n, box(0.22, 0.06, 0.05), lit, Vector3(0.05, 0.12, 0)); part(n, ring(0.06, 0.02), lit, Vector3(0.95, 0, 0), side)
		"gravity_bomb": part(n, tube(0.15, 0.15, 0.26), body, Vector3(0.2, 0, 0), side); part(n, ring(0.18, 0.04), lit, Vector3(0.33, 0, 0), side)
		"pulse_repeater":
			for k in 5: part(n, tube(0.022, 0.022, 0.46, 6), body, Vector3(0.34, cos(k * TAU / 5) * 0.06, sin(k * TAU / 5) * 0.06), side)
			part(n, ring(0.1, 0.03), lit, Vector3(0.22, 0, 0), side)
		"prism_scatter": part(n, box(0.3, 0.09, 0.26), body, Vector3(0.28, 0, 0)); part(n, box(0.03, 0.06, 0.24), lit, Vector3(0.44, 0, 0))
		"solar_flare": part(n, tube(0.11, 0.05, 0.3), body, Vector3(0.3, 0, 0), side); part(n, tube(0.08, 0.08, 0.3), lit, Vector3(-0.02, 0.1, 0), side)
		"seeker_swarm":
			for s in [-1, 1]: part(n, box(0.34, 0.14, 0.12), body, Vector3(0.12, 0.06, 0.16 * s)); part(n, ball(0.045), lit, Vector3(0.3, 0.06, 0.16 * s))
		"nova_mine": part(n, tube(0.16, 0.2, 0.1), body, Vector3(0.12, -0.08, 0)); part(n, ball(0.08), lit, Vector3(0.12, -0.13, 0))
	return n

static func shot(id: String) -> Node3D:
	var n := Node3D.new()
	var c: Color = WEAPONS[id][1]
	var core := beam(Color.WHITE.lerp(c, 0.4)); var halo := beam(c, 0.45); var side := Vector3(0, 0, -PI / 2)
	match id:
		"void_launcher": part(n, ball(0.38), halo); part(n, ball(0.2), core); part(n, ring(0.55, 0.05), beam(c, 0.8), Vector3.ZERO, Vector3(0.5, 0, 0.3))
		"quantum_cannon": part(n, tube(0.12, 0.02, 1.5, 8), core, Vector3(-0.5, 0, 0), side); part(n, tube(0.3, 0.04, 2.0, 8), halo, Vector3(-0.6, 0, 0), side)
		"gravity_bomb": part(n, ball(0.24), glow(c, 1.2)); part(n, ring(0.42, 0.05), halo)
		"solar_flare": part(n, ball(0.3, 8), beam(Look.FIRE, 0.5)); part(n, ball(0.16, 8), beam(Color("ffe08a"), 0.8))
		"seeker_swarm": part(n, tube(0.0, 0.1, 0.34, 6), metal(Color("cfd8ea")), Vector3.ZERO, side); part(n, tube(0.02, 0.09, 0.5, 6), halo, Vector3(-0.38, 0, 0), Vector3(0, 0, PI / 2))
		"nova_mine": part(n, tube(0.2, 0.3, 0.12), metal(Color("3c4460"))); part(n, ball(0.12), glow(c, 3.0), Vector3(0, 0.1, 0)); part(n, ring(1.7, 0.04), beam(c, 0.35))
		_: part(n, tube(0.05, 0.02, 0.9, 6), core, Vector3(-0.3, 0, 0), side); part(n, tube(0.13, 0.03, 1.2, 6), halo, Vector3(-0.35, 0, 0), side)
	return n

const PEOPLE := ["Rogue_Hooded", "Knight", "Barbarian", "Mage"]
const CARRIED := ["knife", "crossbow", "sword", "shield", "axe", "mug", "staff", "wand", "spellbook", "throwable", "blade", "arrow"]
const UPPER := ["chest", "upperarm", "lowerarm", "wrist", "hand", "head", "elbow"]
static func each(n: Node, go: Callable) -> void:
	go.call(n)
	for c in n.get_children(): each(c, go)
## A person facing +X with their blaster in hand. Legs follow movement while the upper body keeps aiming.
static func fighter(c: Color, weapon: String, who: String) -> Dictionary:
	var root := Node3D.new(); var trim := team_glow(c); var body := Props.load_model("res://assets/models/people/%s.glb" % who)
	var turn := Node3D.new(); turn.rotation.y = PI / 2; turn.position.y = -1.1; turn.scale = Vector3.ONE * 0.86; root.add_child(turn); turn.add_child(body)
	var found := {}
	each(body, func(n):
		if n is AnimationPlayer: found.player = n
		elif n is Skeleton3D: found.bones = n
		if n is MeshInstance3D and CARRIED.any(func(w): return n.name.to_lower().contains(w)): n.visible = false)
	part(root, ring(0.78, 0.09), trim, Vector3(0, -1.04, 0), Vector3.ZERO, Vector3(1, 0.4, 1))
	var g := gun(weapon); var hold := BoneAttachment3D.new(); var bones: Skeleton3D = found.bones
	for i in bones.get_bone_count(): if bones.get_bone_name(i).to_lower().begins_with("handslot") and bones.get_bone_name(i).to_lower().ends_with("r"): hold.bone_name = bones.get_bone_name(i)
	bones.add_child(hold); hold.add_child(g); g.scale = Vector3.ONE * 1.25; g.rotation = Vector3(0, -PI / 2, 0); g.position = Vector3(0, 0.06, 0.22)
	var player: AnimationPlayer = found.player
	for a in ["Idle", "Running_A", "Walking_Backwards", "Running_Strafe_Left", "Running_Strafe_Right", "2H_Ranged_Aiming"]: player.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	var legs := AnimationNodeBlendSpace2D.new(); legs.min_space = Vector2(-1, -1); legs.max_space = Vector2(1, 1)
	for p in [["Idle", Vector2.ZERO], ["Running_A", Vector2(0, 1)], ["Walking_Backwards", Vector2(0, -1)], ["Running_Strafe_Left", Vector2(-1, 0)], ["Running_Strafe_Right", Vector2(1, 0)]]:
		var n := AnimationNodeAnimation.new(); n.animation = p[0]; legs.add_blend_point(n, p[1])
	var aim := AnimationNodeAnimation.new(); aim.animation = "2H_Ranged_Aiming"
	var mix := AnimationNodeBlend2.new(); mix.filter_enabled = true; var clip := player.get_animation("2H_Ranged_Aiming")
	for i in clip.get_track_count(): if UPPER.any(func(u): return String(clip.track_get_path(i)).get_slice(":", 1).to_lower().contains(u)): mix.set_filter_path(clip.track_get_path(i), true)
	var graph := AnimationNodeBlendTree.new(); graph.add_node("legs", legs); graph.add_node("aim", aim); graph.add_node("mix", mix)
	graph.connect_node("mix", 0, "legs"); graph.connect_node("mix", 1, "aim"); graph.connect_node("output", 0, "mix")
	var tree := AnimationTree.new(); tree.tree_root = graph; body.add_child(tree); tree.anim_player = tree.get_path_to(player) if tree.is_inside_tree() else NodePath("../" + String(body.get_path_to(player)))
	tree.set("parameters/mix/blend_amount", 1.0); tree.active = true
	return {"root": root, "rotors": [], "gun": g, "trim": trim, "tree": tree, "player": player}
