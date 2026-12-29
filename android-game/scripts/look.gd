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
	"m1911": ["M1911", Color("cfd6e2"), "Reliable sidearm. Quick to reload."], "m416": ["M416", Color("7fb8ff"), "Steady all-round rifle."], "akm": ["AKM", Color("ff9b5c"), "Hits hard, kicks hard."], "ump45": ["UMP45", Color("9be07a"), "Easy to control up close."],
	"mp5": ["MP5", Color("ffe27a"), "Very fast. Weak against armour."], "aug": ["AUG", Color("6ce0d0"), "Accurate at long range."], "kar98k": ["Kar98k", Color("d8a36a"), "Bolt-action with a 4x scope."], "awm": ["AWM", Color("7dff9a"), "One shot, any armour. 8x scope."],
	"m1014": ["M1014", Color("ff7f7f"), "Eight pellets. Deadly in alleys."], "rpg7": ["RPG-7", Color("ffb13d"), "One rocket at a time. Big blast."], "flamethrower": ["Flamethrower", Color("ff6a2a"), "Sets people alight. Dash puts it out."], "claymore": ["Claymore", Color("c7d86a"), "Drop it and wait. EMP clears it."]}
## Length in metres, then where the hands go as shares of the model: trigger grip x,y and fore-end x,y from the back and bottom.
const GUNS := {"m1911": [0.27, 0.2, 0.42, 0.24, 0.3], "m416": [0.88, 0.3, 0.42, 0.64, 0.66], "akm": [0.88, 0.29, 0.46, 0.65, 0.68], "ump45": [0.66, 0.43, 0.42, 0.8, 0.62], "mp5": [0.68, 0.45, 0.42, 0.76, 0.58], "aug": [0.78, 0.46, 0.32, 0.87, 0.48],
	"kar98k": [1.08, 0.24, 0.42, 0.53, 0.5], "awm": [1.14, 0.27, 0.32, 0.52, 0.36], "m1014": [0.95, 0.27, 0.42, 0.68, 0.46], "rpg7": [1.05, 0.42, 0.3, 0.55, 0.32]}
const SCOPES := {"awm": 11.0, "kar98k": 19.0}
const PERKS := {"sprinter": ["Sprinter", "Run 7% faster."], "quick_hands": ["Quick Hands", "Reload 35% faster."], "medic": ["Medic", "Heal slowly when out of trouble."], "bulwark": ["Bulwark", "Armour soaks up more."], "acrobat": ["Acrobat", "Longer dashes, more often."], "bloodlust": ["Bloodlust", "Each elimination heals 25."]}
const ABILITIES := {"emp_blast": ["EMP Blast", "Stuns nearby drones. A raised shield blocks it."], "time_distortion": ["Time Distortion", "Slows enemies and their shots."], "gravity_field": ["Gravity Field", "Drags enemies in. Dash to break free."],
	"overcharge": ["Overcharge", "Harder, faster shots for five seconds."], "healing_beat": ["Healing Field", "Heals you and your team while you stay close."], "holographic_decoy": ["Holographic Decoy", "Sends out a copy that draws fire."]}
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

## Real gun models facing +X.
static func gun(id: String) -> Node3D:
	var n := Node3D.new()
	if GUNS.has(id):
		var m := MeshInstance3D.new(); m.mesh = load("res://assets/models/guns/%s.obj" % id); n.add_child(m)
		if id == "rpg7": m.rotation.y = -PI / 2; m.material_override = metal(Color("5a6142"), 0.6)
		else:
			# The originals are near black; lift them so shape and parts read.
			for i in m.mesh.get_surface_count():
				var was = m.mesh.surface_get_material(i)
				if was is StandardMaterial3D: var now: StandardMaterial3D = was.duplicate(); now.albedo_color = was.albedo_color.lightened(0.13); now.metallic = 0.35; now.roughness = 0.42; m.set_surface_override_material(i, now)
		var b := Props.bounds(m); var k: float = GUNS[id][0] / maxf(b.size.x, 0.01); n.set_meta("tall", b.size.y * k); m.scale = Vector3.ONE * k; m.position = Vector3(0.1, 0, 0) - (b.get_center() - Vector3(0, b.size.y * 0.12, 0)) * k
	elif id == "flamethrower":
		var dark := metal(Color("3b3f45"), 0.5); var side := Vector3(0, 0, -PI / 2)
		part(n, tube(0.045, 0.045, 0.9), dark, Vector3(0.25, 0, 0), side); part(n, tube(0.08, 0.05, 0.16), metal(Color("20222a")), Vector3(0.72, 0, 0), side); part(n, box(0.3, 0.12, 0.08), dark, Vector3(-0.1, -0.03, 0)); part(n, box(0.07, 0.2, 0.06), dark, Vector3(-0.08, -0.15, 0))
		for z in [-0.07, 0.07]: part(n, tube(0.075, 0.075, 0.42), metal(Color("b8451f"), 0.45), Vector3(-0.05, 0.12, z), side)
		part(n, ball(0.03), glow(FIRE, 3.0), Vector3(0.8, 0.05, 0))
	else:
		part(n, box(0.12, 0.26, 0.42), metal(Color("5b6340"), 0.7)); part(n, box(0.02, 0.2, 0.36), metal(Color("727c50"), 0.7), Vector3(0.06, 0, 0)); part(n, ball(0.025), glow(HEALTH, 3.0), Vector3(0.02, 0.15, 0))
		for z in [-0.14, 0.14]: part(n, box(0.03, 0.16, 0.03), metal(Color("2b2d24")), Vector3(0, -0.18, z))
	return n

static func shot(id: String) -> Node3D:
	var n := Node3D.new(); var side := Vector3(0, 0, -PI / 2)
	match id:
		"rpg7": part(n, tube(0.0, 0.1, 0.3, 8), metal(Color("5a6142")), Vector3(0.2, 0, 0), side); part(n, tube(0.05, 0.05, 0.5, 8), metal(Color("3b3f30")), Vector3(-0.15, 0, 0), side); part(n, tube(0.02, 0.16, 0.9, 8), beam(FIRE, 0.7), Vector3(-0.8, 0, 0), Vector3(0, 0, -PI / 2))
		"flamethrower": part(n, ball(0.34, 8), beam(FIRE, 0.35)); part(n, ball(0.2, 8), beam(Color("ffb347"), 0.5)); part(n, ball(0.1, 8), beam(Color("fff0b0"), 0.8))
		"claymore": n.add_child(gun(id))
		_: part(n, tube(0.018, 0.018, 1.5, 5), beam(Color("fff0b0")), Vector3(-0.6, 0, 0), side); part(n, tube(0.05, 0.01, 1.9, 5), beam(Color("ffb347"), 0.4), Vector3(-0.7, 0, 0), side)
	return n

const PEOPLE := [["Military_Female_01", "NOVA", "Field soldier"], ["Military_Male_03", "BRIGGS", "Assault team"], ["Police_Female_01", "RIOT", "Tactical police"], ["Male_Adult_05", "ACE", "Off duty"], ["Female_Adult_01", "MIKA", "Off duty"], ["Security_Male_01", "SPIKE", "Security"],
	["Pilot_Female_01", "ORBIT", "Pilot"], ["Pilot_Male_01", "COMET", "Pilot"], ["Security_Female_01", "SAGE", "Night guard"], ["Military_Male_06", "RANGER", "Scout"], ["Fire_Female_01", "VALE", "Fire crew"], ["Police_Male_03", "KNOX", "Officer"]]
## Outfit colours: name, tint, how strongly it takes over.
const OUTFITS := [["Original", Color.WHITE, 0.0], ["Midnight", Color("1b2340"), 0.75], ["Crimson", Color("b3202a"), 0.65], ["Arctic", Color("e6eef7"), 0.7], ["Golden", Color("e0a526"), 0.7], ["Jungle", Color("3f6b35"), 0.65], ["Violet", Color("7a3cc8"), 0.65], ["Blackout", Color("121214"), 0.85]]
const CARRIED := ["knife", "crossbow", "sword", "shield", "axe", "mug", "staff", "wand", "spellbook", "throwable", "blade", "arrow", "pistol"]
const UPPER := ["abdomen", "torso", "chest", "spine", "neck", "shoulder", "upperarm", "lowerarm", "wrist", "hand", "head", "elbow", "index", "middle", "ring", "pinky", "little", "thumb"]
static func each(n: Node, go: Callable) -> void:
	go.call(n)
	for c in n.get_children(): each(c, go)
static func dress(m: MeshInstance3D, outfit: int) -> void:
	if outfit <= 0 or outfit >= OUTFITS.size(): return
	for i in m.mesh.get_surface_count():
		var was = m.mesh.surface_get_material(i)
		if not was is StandardMaterial3D or ["skin", "hair", "head", "opacity", "eye", "face", "teeth", "eyebrow", "lips"].any(func(w): return was.resource_name.to_lower().contains(w)): continue
		var now: StandardMaterial3D = was.duplicate(); var o: Array = OUTFITS[outfit]; var c: Color = was.albedo_color; now.albedo_color = c.lerp(Color(o[1].r, o[1].g, o[1].b).lightened(c.get_luminance() * 0.35), o[2]); if outfit == 4: now.metallic = 0.6; now.roughness = 0.35
		m.set_surface_override_material(i, now)
## A person facing +X. Legs follow movement while the upper body keeps aiming.
static func fighter(c: Color, weapon: String, avatar: int, skeleton := false) -> Dictionary:
	var root := Node3D.new(); var trim := team_glow(c); var body := Props.load_model("res://assets/models/people/Skeleton_Minion.glb" if skeleton else "res://assets/models/fighters/%s.scn" % PEOPLE[(avatar & 15) % PEOPLE.size()][0])
	var turn := Node3D.new(); turn.rotation.y = PI / 2; turn.position.y = -1.1; root.add_child(turn); turn.add_child(body)
	var found := {}
	each(body, func(n):
		if n is AnimationPlayer: found.player = n
		elif n is Skeleton3D: found.bones = n
		if n is MeshInstance3D:
			if CARRIED.any(func(w): return n.name.to_lower().contains(w)): n.visible = false
			else: dress(n, avatar >> 4))
	var tall := Props.bounds(body).size.y; var human: int = found.bones.find_bone("Head")
	# A skinned mesh reports the size of its flat pattern, so measure these by their bones.
	if human >= 0 and not skeleton: tall = found.bones.get_bone_global_rest(human).origin.y * 1.12
	turn.scale = Vector3.ONE * (1.9 / clampf(tall, 0.5, 6.0))
	part(root, ring(0.62, 0.07), trim, Vector3(0, -1.04, 0), Vector3.ZERO, Vector3(1, 0.4, 1))
	var hold := BoneAttachment3D.new(); var bones: Skeleton3D = found.bones
	for i in bones.get_bone_count():
		var b := bones.get_bone_name(i).to_lower()
		if b == "righthand" or (b.begins_with("wrist") or b.begins_with("handslot")) and b.ends_with("r"): hold.bone_name = bones.get_bone_name(i)
	bones.add_child(hold); var g := gun(weapon); root.add_child(g)
	var arms := Arms.new(); var small: bool = weapon in ["m1911", "claymore"]; var held := arms.set_up(bones)
	if held:
		arms.gun = g; arms.grips = [Vector3(-0.08, -0.13, 0), Vector3(0.3, -0.04, 0)]
		if GUNS.has(weapon): var q: Array = GUNS[weapon]; var deep: float = g.get_meta("tall"); arms.grips = [Vector3(0.1 + (q[1] - 0.5) * q[0], (q[2] - 0.38) * deep, 0), Vector3(0.1 + (q[3] - 0.5) * q[0], (q[4] - 0.38) * deep, 0)]
		if weapon == "claymore": arms.grips = [Vector3(-0.02, -0.05, 0.12), Vector3(0.02, -0.12, -0.05)]
		bones.add_child(arms)
	var player: AnimationPlayer = found.player
	var pick := func(names: Array) -> String:
		for a in player.get_animation_list(): for w in names: if String(a).get_slice("|", String(a).get_slice_count("|") - 1) == w: return a
		return player.get_animation_list()[0]
	var clips := {"idle": pick.call(["idle", "Idle"]), "run": pick.call(["run", "Running_A"]), "back": pick.call(["back", "Walking_Backwards"]), "left": pick.call(["left", "Running_Strafe_Left"]), "right": pick.call(["right", "Running_Strafe_Right"]), "aim": pick.call(["aim", "2H_Ranged_Aiming"]), "death": pick.call(["death", "Death_A"])}
	for a in ["idle", "run", "back", "left", "right", "aim"]: player.get_animation(clips[a]).loop_mode = Animation.LOOP_LINEAR
	var legs := AnimationNodeBlendSpace2D.new(); legs.min_space = Vector2(-1, -1); legs.max_space = Vector2(1, 1)
	for p in [["idle", Vector2.ZERO], ["run", Vector2(0, 1)], ["back", Vector2(0, -1)], ["left", Vector2(-1, 0)], ["right", Vector2(1, 0)]]:
		var n := AnimationNodeAnimation.new(); n.animation = clips[p[0]]; legs.add_blend_point(n, p[1], -1, p[0])
	var aim := AnimationNodeAnimation.new(); aim.animation = clips.aim
	var mix := AnimationNodeBlend2.new(); mix.filter_enabled = true; var clip := player.get_animation(clips.aim)
	for i in clip.get_track_count(): if UPPER.any(func(u): return String(clip.track_get_path(i)).get_slice(":", 1).to_lower().contains(u)): mix.set_filter_path(clip.track_get_path(i), true)
	var graph := AnimationNodeBlendTree.new(); graph.add_node("legs", legs); graph.add_node("aim", aim); graph.add_node("mix", mix)
	graph.connect_node("mix", 0, "legs"); graph.connect_node("mix", 1, "aim"); graph.connect_node("output", 0, "mix")
	var tree := AnimationTree.new(); tree.tree_root = graph; body.add_child(tree); tree.anim_player = NodePath("../" + String(body.get_path_to(player)))
	tree.set("parameters/mix/blend_amount", 0.0 if held else 1.0); tree.active = true
	return {"root": root, "rotors": [], "gun": g, "trim": trim, "tree": tree, "player": player, "death": clips.death, "hand": hold, "held": held, "small": small, "reach": 0.46 if small else GUNS.get(weapon, [0.8])[0] * 0.5 - 0.02, "turn": turn, "size": turn.scale.x}
## Keeps the gun in the right hand and pointing where the body faces, whatever the animation does.
static func grip(v: Dictionary, back := 0.0) -> void:
	if v.get("held", false):
		# Shoulder height, lowered with the body when crouching.
		v.gun.position = Vector3(v.reach - back, (1.4 if v.small else 1.345) * v.turn.scale.y / v.size - 1.1, 0.06 if v.small else 0.12)
	elif v.has("hand") and v.hand.is_inside_tree(): v.gun.position = v.gun.get_parent().global_transform.affine_inverse() * v.hand.global_position + Vector3(0.16 - back, 0.04, 0.03)

static func parachute(c: Color) -> Node3D:
	var n := Node3D.new(); var cloth := StandardMaterial3D.new(); cloth.cull_mode = BaseMaterial3D.CULL_DISABLED; cloth.roughness = 0.9
	for k in 7:
		var a := (k - 3) * 0.33; var m := cloth.duplicate(); m.albedo_color = c if k % 2 == 0 else Color("f3f1ea")
		part(n, box(1.9, 0.07, 0.95), m, Vector3(0, 4.6 + cos(a) * 1.5 - 1.5, sin(a) * 2.75), Vector3(a, 0, 0))
		for x in [-0.8, 0.8]: var from := Vector3(x, 4.6 + cos(a) * 1.5 - 1.5, sin(a) * 2.75); var to := Vector3(0, 0.45, signf(a) * 0.2); var line := part(n, box(0.015, from.distance_to(to), 0.015), metal(Color("d8d8d8"), 0.9), (from + to) / 2); line.quaternion = Quaternion(Vector3.UP, (from - to).normalized())
	return n
static func plane() -> Node3D:
	var n := Node3D.new(); var skin := metal(Color("8d968c"), 0.6); skin.metallic = 0.2; var dark := metal(Color("3b4147"), 0.5); var side := Vector3(0, 0, -PI / 2)
	part(n, tube(1.5, 1.5, 13, 20), skin, Vector3.ZERO, side); part(n, ball(1.5, 20), skin, Vector3(6.5, 0, 0), Vector3.ZERO, Vector3(1.5, 1, 1)); part(n, tube(1.5, 0.45, 5, 20), skin, Vector3(-9, 0.5, 0), Vector3(0, 0, -PI / 2 - 0.12)); part(n, box(1.3, 0.5, 1.7), dark, Vector3(7.6, 0.75, 0))
	part(n, box(3.2, 0.3, 24), skin, Vector3(0.8, 1.5, 0)); part(n, box(2, 0.2, 8.5), skin, Vector3(-10.4, 1.2, 0)); part(n, box(2.4, 3.6, 0.25), skin, Vector3(-10.4, 2.9, 0))
	for z in [-8.0, -4.4, 4.4, 8.0]: part(n, tube(0.42, 0.42, 2.8, 12), dark, Vector3(2, 1.1, z), side); var p := part(n, box(0.06, 3.2, 0.22), dark, Vector3(3.6, 1.1, z)); p.name = "Prop"; part(n, tube(1.6, 1.6, 0.02, 20), beam(Color(1, 1, 1), 0.08), Vector3(3.65, 1.1, z), side)
	return n
