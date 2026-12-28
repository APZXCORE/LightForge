class_name Props
## Loads the CC0 models and fits them to the server's cover, so what you see is exactly what stops a shot.
const CITY := "res://assets/models/city/%s.gltf"
const SPACE := "res://assets/models/space/%s.gltf"
const TOWERS := ["building_A_withoutBase", "building_B_withoutBase", "building_C_withoutBase", "building_D_withoutBase", "building_E_withoutBase", "building_F_withoutBase", "building_G_withoutBase", "building_H_withoutBase"]
const THEMES := {
	"neon_city": {"kit": CITY, "tall": TOWERS, "long": TOWERS, "ground": "road", "sky": [Color("1a1c3f"), Color("a8607c")], "sun": Color("ffd0a8"), "power": 1.15, "fill": Color("7a86ff"), "dirt": Color("31343f")},
	"cyber_underground": {"kit": CITY, "tall": TOWERS, "long": TOWERS, "ground": "road", "sky": [Color("0b0a16"), Color("4a2348")], "sun": Color("8fa4ff"), "power": 0.75, "fill": Color("ff5fa8"), "dirt": Color("23232e")},
	"quantum_reactor": {"kit": SPACE, "tall": ["cargodepot_A", "cargodepot_B"], "long": ["cargo_A_stacked", "basemodule_A", "basemodule_C"], "ground": "deck", "sky": [Color("0d1b3d"), Color("3f9fb0")], "sun": Color("d9f6ff"), "power": 1.05, "fill": Color("5b7cff"), "dirt": Color("36424f")},
	"void_station": {"kit": SPACE, "tall": ["basemodule_A", "basemodule_C", "basemodule_E"], "long": ["basemodule_A", "basemodule_B", "basemodule_D"], "ground": "deck", "sky": [Color("06070f"), Color("34305f")], "sun": Color("ffffff"), "power": 1.15, "fill": Color("8f86ff"), "dirt": Color("3a3d4a")},
	"alien_frontier": {"kit": SPACE, "tall": ["rock_A", "rock_B", "rocks_A", "rocks_B"], "long": ["rocks_A", "rocks_B"], "ground": "soil", "sky": [Color("2a2150"), Color("b9796a")], "sun": Color("ffe0b0"), "power": 1.15, "fill": Color("8d6cff"), "dirt": Color("6a4b48")},
	"energy_laboratory": {"kit": SPACE, "tall": ["basemodule_B", "basemodule_D"], "long": ["basemodule_C", "basemodule_A", "cargo_B_stacked"], "ground": "deck", "sky": [Color("23456b"), Color("8fb4c6")], "sun": Color("fff3d6"), "power": 1.0, "fill": Color("6bd3ff"), "dirt": Color("6d7a86")}}
static var cache := {}

static func load_model(path: String) -> Node3D:
	if not cache.has(path): cache[path] = load(path)
	return cache[path].instantiate()
static func bounds(n: Node, at := Transform3D.IDENTITY) -> AABB:
	var out := AABB(); var first := true
	if n is Node3D: at = at * n.transform
	if n is MeshInstance3D and n.mesh: out = at * n.mesh.get_aabb(); first = false
	for c in n.get_children():
		var b := bounds(c, at)
		if b.size != Vector3.ZERO: out = b if first else out.merge(b); first = false
	return out
## Places a model with its base on the ground, stretched to fill exactly size.x by size.z.
static func fit(parent: Node3D, path: String, at: Vector3, size: Vector3, turn := 0) -> Node3D:
	var m := load_model(path); var holder := Node3D.new(); parent.add_child(holder)
	m.rotation.y = turn * PI / 2; holder.add_child(m)
	var b := bounds(m); var k := size / b.size.max(Vector3.ONE * 0.01)
	holder.scale = k; holder.position = at - Vector3(b.get_center().x * k.x, b.position.y * k.y, b.get_center().z * k.z)
	return holder
static func even(parent: Node3D, path: String, at: Vector3, height: float, yaw := 0.0) -> Node3D:
	var m := load_model(path); var b := bounds(m); var k := height / maxf(b.size.y, 0.01)
	m.scale *= k; m.rotation.y = yaw; m.position = at - Vector3(0, b.position.y * k, 0); parent.add_child(m)
	return m
static func cover(parent: Node3D, w: Dictionary, theme_id: String, rng: RandomNumberGenerator) -> Array:
	var made := []
	var t: Dictionary = THEMES[theme_id]; var along_x: bool = w.hx >= w.hy
	var long: float = maxf(w.hx, w.hy) * 2; var short: float = minf(w.hx, w.hy) * 2
	# Long walls become a row of separate buildings instead of one stretched one.
	var n := clampi(roundi(long / maxf(short, 1.5)), 1, 6); var each := long / n; var names: Array = t.tall if n == 1 else t.long
	var h: float = w.h * (1.15 if THEMES[theme_id].kit == CITY else 1.0)
	for i in n:
		var off := -long / 2 + each * (i + 0.5)
		var at := Vector3(w.x + (off if along_x else 0.0), 0, w.y + (0.0 if along_x else off))
		made.append(fit(parent, t.kit % names[rng.randi() % names.size()], at, Vector3(each * 0.98 if along_x else short, h * rng.randf_range(0.88, 1.18), short if along_x else each * 0.98), rng.randi() % 4 if absf(each - short) < 0.6 else (0 if along_x else 1)))
	return made
## Scenery is out of reach, so it skips shadows and stops drawing far away.
static func cheap(n: Node) -> void:
	if n is GeometryInstance3D: n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children(): cheap(c)
## Everything outside the arena. Skipped in AR, where the real room is the surroundings.
static func surroundings(parent: Node3D, theme_id: String, half: float) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = hash(theme_id); var low: bool = Prefs.data.quality == 0; var t_city: bool = THEMES[theme_id].kit == CITY
	if t_city:
		for ring in clampi(Prefs.data.quality, 1, 3):
			var d := half + 8.0 + ring * 11.0; var count := int((7 + ring * 2) * half / 20.0)
			for side in 4:
				for i in count:
					var x := (i - (count - 1) / 2.0) * 8.4; var p := Vector2(x, d).rotated(side * PI / 2); var h := rng.randf_range(6, 11) * (1.0 + ring * 0.45)
					fit(parent, CITY % TOWERS[rng.randi() % 8], Vector3(p.x, 0, p.y), Vector3(6.6, h, 6.6), side + 2)
		for side in 4:
			var lamps := int(7 * half / 20.0)
			for i in lamps:
				var p := Vector2((i - (lamps - 1) / 2.0) * 6.2, half + 1.3).rotated(side * PI / 2); even(parent, CITY % "streetlight", Vector3(p.x, 0, p.y), 3.4, -side * PI / 2)
				if i == 1 or i == lamps - 2:
					var o := OmniLight3D.new(); o.position = Vector3(p.x, 3.4, p.y) * Vector3(0.93, 1, 0.93); o.omni_range = 13; o.light_energy = 2.6 if theme_id == "cyber_underground" else 1.0; o.light_color = [Color("ffb469"), Color("ff5fa8"), Color("5fc8ff"), Color("ffb469")][side]; parent.add_child(o)
				if i % 2 == 0: var q := Vector2((i - (lamps - 1) / 2.0) * 6.0 + 2, half + 3.0).rotated(side * PI / 2); even(parent, CITY % ["car_sedan", "car_taxi", "car_police", "car_hatchback"][rng.randi() % 4], Vector3(q.x, 0, q.y), 1.25, -side * PI / 2 + PI / 2)
		return
	var far: Array = ["terrain_tall", "rocks_A", "rocks_B"] if theme_id == "alien_frontier" else ["structure_tall", "basemodule_A", "cargodepot_C", "lander_A", "drill_structure", "windturbine_tall", "basemodule_E"]
	for i in 14 if low else 34:
		var a := i * TAU / (14 if low else 34) + rng.randf() * 0.1; var r := half * 1.45 + 5 + rng.randf() * 20
		even(parent, SPACE % far[rng.randi() % far.size()], Vector3(cos(a) * r, 0, sin(a) * r), rng.randf_range(4, 10), rng.randf() * TAU)
	for side in 4:
		for i in 5: var p := Vector2((i - 2) * 8.5, half + 1.4).rotated(side * PI / 2); even(parent, SPACE % "lights", Vector3(p.x, 0, p.y), 2.8, -side * PI / 2)
static func ground(theme_id: String, half: float, trim: Color, far: bool) -> ShaderMaterial:
	var s := Shader.new()
	s.code = """shader_type spatial;
uniform vec3 base : source_color; uniform vec3 trim : source_color; uniform float half_size; uniform int kind; uniform bool outside;
varying vec2 p;
float h(vec2 v){ return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 v){ vec2 i = floor(v), f = fract(v); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
float box(float v, float c, float w){ float f = fwidth(v); return 1.0 - smoothstep(w, w + f * 1.5, abs(v - c)); }
void vertex(){ p = VERTEX.xz; }
void fragment(){
	float grain = n(p * 9.0) * 0.5 + n(p * 2.3) * 0.3 + n(p * 0.35) * 0.4;
	vec3 c = base * (0.62 + grain * 0.55); float rough = 0.82; float metal = 0.0; vec3 glow = vec3(0.0);
	float edge = max(abs(p.x), abs(p.y));
	if (kind == 0) {
		// Crossroads, lane dashes, zebra crossings and paving slabs.
		float rx = step(abs(p.x), 3.2), ry = step(abs(p.y), 3.2); float road = max(rx, ry); if (outside) road = 1.0;
		vec2 slab = abs(fract(p * 0.5) - 0.5); float gap = smoothstep(0.47, 0.49, max(slab.x, slab.y));
		vec3 pave = vec3(0.42, 0.42, 0.47) * (0.72 + grain * 0.4) * (1.0 - gap * 0.35);
		c = mix(pave, c, road);
		if (!outside) {
			float dash = step(0.5, fract(p.y * 0.4)) * box(p.x, 0.0, 0.08) * step(3.6, abs(p.y)) + step(0.5, fract(p.x * 0.4)) * box(p.y, 0.0, 0.08) * step(3.6, abs(p.x));
			float zebra = step(0.5, fract(p.x * 0.8)) * rx * box(abs(p.y), 4.4, 0.7) + step(0.5, fract(p.y * 0.8)) * ry * box(abs(p.x), 4.4, 0.7);
			c = mix(c, vec3(0.85), clamp(dash + zebra, 0.0, 1.0) * 0.75);
			float kerb = (box(abs(p.x), 3.2, 0.1) * step(3.2, abs(p.y)) + box(abs(p.y), 3.2, 0.1) * step(3.2, abs(p.x))); c = mix(c, vec3(0.6), clamp(kerb, 0.0, 1.0));
		}
		rough = mix(0.8, 0.28 + grain * 0.5, road);
	} else if (kind == 1) {
		vec2 t = abs(fract(p / 4.0) - 0.5); float seam = smoothstep(0.485, 0.495, max(t.x, t.y)); vec2 b = abs(fract(p / 4.0) - 0.5) - 0.44; float bolt = 1.0 - smoothstep(0.012, 0.02, length(b));
		float tone = h(floor(p / 4.0)); c = base * (0.8 + tone * 0.35 + grain * 0.2) * (1.0 - seam * 0.6) * (1.0 - bolt * 0.4); rough = 0.38 + grain * 0.3; metal = 0.45;
	} else { float peb = smoothstep(0.72, 0.8, n(p * 3.0)); c = mix(c, base * 1.35, peb * 0.5) * (0.85 + n(p * 0.8) * 0.3); rough = 0.95; }
	if (!outside) { float rim = smoothstep(half_size - 0.32, half_size - 0.24, edge) * (1.0 - smoothstep(half_size - 0.12, half_size - 0.06, edge)); glow = trim * rim * 1.8; }
	ALBEDO = c; ROUGHNESS = rough; METALLIC = metal; EMISSION = glow;
}"""
	var m := ShaderMaterial.new(); m.shader = s; var t: Dictionary = THEMES[theme_id]
	m.set_shader_parameter("base", t.dirt); m.set_shader_parameter("trim", trim); m.set_shader_parameter("half_size", half); m.set_shader_parameter("kind", {"road": 0, "deck": 1, "soil": 2}[t.ground]); m.set_shader_parameter("outside", far)
	return m
## Sky, sun, fill and rim light. The sky also lights and reflects in every surface.
static func light(stage: Node3D, theme_id: String) -> void:
	var t: Dictionary = THEMES[theme_id]; var env: Environment = stage.get_node("Env").environment; var q: int = Prefs.data.quality
	var sky := ProceduralSkyMaterial.new(); sky.sky_top_color = t.sky[0]; sky.sky_horizon_color = t.sky[1]; sky.ground_horizon_color = t.sky[1]; sky.ground_bottom_color = t.dirt.darkened(0.3); sky.sky_curve = 0.22; sky.sun_angle_max = 18
	env.sky = Sky.new(); env.sky.sky_material = sky; env.background_mode = Environment.BG_SKY; env.background_energy_multiplier = 1.0
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.ambient_light_sky_contribution = 0.75; env.ambient_light_color = t.fill; env.ambient_light_energy = 0.85; env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES; env.tonemap_exposure = 1.1; env.tonemap_white = 6.0; env.adjustment_enabled = true; env.adjustment_contrast = 1.06; env.adjustment_saturation = 1.04
	env.glow_enabled = q >= 1; env.glow_intensity = 0.55; env.glow_bloom = 0.04; env.glow_hdr_threshold = 1.15; env.fog_enabled = true; env.fog_light_color = t.sky[1]; env.fog_density = 0.003; env.fog_sky_affect = 0.0
	var sun: DirectionalLight3D = stage.get_node("Sun"); sun.rotation = Vector3(-0.78, 0.7, 0); sun.light_color = t.sun; sun.light_energy = t.power; sun.shadow_enabled = q >= 1; sun.directional_shadow_max_distance = 45; sun.shadow_blur = 1.4
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if q < 3 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	var rim: DirectionalLight3D = stage.get_node_or_null("Rim")
	if rim == null: rim = DirectionalLight3D.new(); rim.name = "Rim"; stage.add_child(rim)
	rim.rotation = Vector3(-0.45, 0.7 + PI, 0); rim.light_color = t.fill; rim.light_energy = 0.35
