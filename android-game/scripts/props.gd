class_name Props
## Loads the CC0 models and fits them to the server's cover, so what you see is exactly what stops a shot.
const CITY := "res://assets/models/city/%s.gltf"
const SPACE := "res://assets/models/space/%s.gltf"
const TOWERS := ["building_A_withoutBase", "building_B_withoutBase", "building_C_withoutBase", "building_D_withoutBase", "building_E_withoutBase", "building_F_withoutBase", "building_G_withoutBase", "building_H_withoutBase"]
const TOWN := "res://assets/models/town/%s.glb"
const BLOCKS := ["Building1_Small", "Building2_Small", "Building3_Small", "Building4", "House1", "House2", "Building2_Large", "Building1_Large"]
const TREES := ["CommonTree_1", "CommonTree_2", "CommonTree_3", "CommonTree_5", "BirchTree_1", "BirchTree_2", "PineTree_1", "PineTree_2"]
## Real daylight, tuned per map: sky top, horizon, sun colour, sun strength, bounce light, ground.
const THEMES := {
	"neon_city": {"ground": "road", "sky": [Color("3a7bc8"), Color("c4dcea")], "sun": Color("fff0d6"), "power": 1.5, "fill": Color("9fc3e8"), "dirt": Color("4a4c50")},
	"cyber_underground": {"ground": "road", "sky": [Color("4a5f9c"), Color("f0b07c")], "sun": Color("ffc48a"), "power": 1.55, "fill": Color("8d9ad0"), "dirt": Color("4c4a4c")},
	"quantum_reactor": {"ground": "deck", "sky": [Color("4c86b8"), Color("d3e2e6")], "sun": Color("fff6e4"), "power": 1.4, "fill": Color("9ec4d8"), "dirt": Color("6b7074")},
	"void_station": {"ground": "deck", "sky": [Color("5f7f9c"), Color("dbe3e8")], "sun": Color("ffffff"), "power": 1.25, "fill": Color("a8bccb"), "dirt": Color("7a7f86")},
	"alien_frontier": {"ground": "soil", "sky": [Color("3f86c9"), Color("f1d9b4")], "sun": Color("ffe7bd"), "power": 1.65, "fill": Color("b8bfa8"), "dirt": Color("a98357")},
	"energy_laboratory": {"ground": "deck", "sky": [Color("3b78bd"), Color("cfe3ec")], "sun": Color("fff3dc"), "power": 1.45, "fill": Color("a6c8e0"), "dirt": Color("858a90")}}
static var cache := {}

static func load_model(path: String) -> Node3D:
	if path.begins_with("res://assets/models/town/"):
		# Baked copies draw in one piece and simplify with distance. See tools/bake.gd.
		if not cache.has(path): cache[path] = load("res://assets/baked/%s.res" % path.get_file().get_basename())
		var one := MeshInstance3D.new(); one.mesh = cache[path]; var whole := Node3D.new(); whole.add_child(one); return whole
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
## Picks the model whose shape suits a footprint, so nothing looks stretched.
static func suited(names: Array, x: float, z: float, rng: RandomNumberGenerator) -> Array:
	var best := []
	for n in names:
		var key: String = "size:" + n
		if not cache.has(key): var m := load_model(TOWN % n); cache[key] = bounds(m).size; m.free()
		var b: Vector3 = cache[key]
		for turn in 2: var w := b.z if turn else b.x; var d := b.x if turn else b.z; best.append([absf(log((w / d) / (x / z))) + rng.randf() * 0.35, n, turn, b.y / sqrt(w * d)])
	best.sort_custom(func(a, b): return a[0] < b[0])
	return best[0]
static func block(parent: Node3D, at: Vector3, x: float, z: float, rng: RandomNumberGenerator, names := BLOCKS, tall := 0.0) -> Node3D:
	var s := suited(names, x, z, rng); return fit(parent, TOWN % s[1], at, Vector3(x, tall if tall > 0 else clampf(s[3] * sqrt(x * z), 5.5, 17.0), z), s[2] + (2 if rng.randf() < 0.5 else 0))
static func cover(parent: Node3D, w: Dictionary, theme_id: String, rng: RandomNumberGenerator) -> Array:
	var at := Vector3(w.x, 0, w.y); var x: float = w.hx * 2; var z: float = w.hy * 2; var h: float = w.h
	match w.kind:
		"tree":
			var t := even(parent, TOWN % ("Rock_1" if theme_id == "alien_frontier" and rng.randf() < 0.4 else TREES[rng.randi() % TREES.size()]), at, h, rng.randf() * TAU); return [t]
		"car": return [fit(parent, CITY % ["car_sedan", "car_taxi", "car_police", "car_hatchback"][rng.randi() % 4], at, Vector3(x, h, z), 0 if z > x else 1)]
		"crate":
			if theme_id == "alien_frontier": return [fit(parent, TOWN % ["Rock_1", "Rock_2", "Rock_3"][rng.randi() % 3], at, Vector3(x, h, z))]
			return [fit(parent, TOWN % "Props_Crate", at, Vector3(x, h, z), rng.randi() % 4)]
		"building": if h >= 5.4: return [block(parent, at, x, z, rng, BLOCKS if h > 9.6 else ["House1", "House2", "Building2_Small", "Building3_Small"], h)]
	# Everything else is freight: containers and long crates laid end to end, stacked if tall.
	if theme_id == "alien_frontier": return [fit(parent, TOWN % ["Rock_1", "Rock_2", "Rock_3"][rng.randi() % 3], at, Vector3(x, h, z))]
	var along: bool = x >= z; var long := maxf(x, z); var short := minf(x, z); var n := maxi(1, roundi(long / maxf(short * 2.2, 2.4))); var layers := maxi(1, roundi(h / maxf(1.7, short * 0.8))); var out := []
	for l in layers:
		for i in n:
			var off := -long / 2 + long / n * (i + 0.5); var each := long / n * 0.985
			out.append(fit(parent, TOWN % ("Props_ContainerFull" if short > 1.5 else "Props_CrateLong"), at + Vector3(off if along else 0.0, h / layers * l, 0.0 if along else off), Vector3(each if along else short, h / layers * 0.99, short if along else each), 0 if along else 1))
	return out
## Scenery is out of reach, so it skips shadows and stops drawing far away.
static func cheap(n: Node) -> void:
	if n is GeometryInstance3D: n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children(): cheap(c)
## Everything outside the arena. Skipped in AR, where the real room is the surroundings.
static func surroundings(parent: Node3D, theme_id: String, half: float) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = hash(theme_id); var q: int = Prefs.data.quality; var wild := theme_id == "alien_frontier"
	for side in 4:
		var n := int(half * 2 / 15.0) + 1
		if not wild: for i in n: var p := Vector2((i - (n - 1) / 2.0) * 15.5, half + 11.0).rotated(side * PI / 2); block(parent, Vector3(p.x, 0, p.y), rng.randf_range(9, 12), rng.randf_range(9, 11), rng)
		for i in int(half / (4.0 if q > 0 else 8.0)):
			var p := Vector2(rng.randf_range(-half - 8, half + 8), half + rng.randf_range(2.5, 4.5) + (rng.randf() * 26 if wild else 0.0)).rotated(side * PI / 2); even(parent, TOWN % TREES[rng.randi() % TREES.size()], Vector3(p.x, 0, p.y), rng.randf_range(4.5, 8), rng.randf() * TAU)
	if wild: for i in 26: var a := i * TAU / 26; var r := half * 1.5 + rng.randf() * 18; even(parent, TOWN % ["Rock_1", "Rock_2", "Rock_3"][i % 3], Vector3(cos(a) * r, -0.4, sin(a) * r), rng.randf_range(3, 11), rng.randf() * TAU)
	# Lamps, bushes and grass inside the fence. They never block shots, so they stay small or at kerbs.
	if theme_id != "alien_frontier" and half > 30:
		for gx in range(int(-half) + 10, int(half), 20): for gy in range(int(-half) + 20, int(half), 40 if half > 60 else 20): even(parent, TOWN % "Streetlight_Single", Vector3(gx + 4.1, 0, gy + 5), 5.2, 0.0)
	for i in int(half * (1.6 if q > 0 else 0.6)): even(parent, TOWN % ["Grass", "Grass_2", "Bush_1", "Bush_2"][i % 4], Vector3(rng.randf_range(-half, half), 0, rng.randf_range(-half, half)), rng.randf_range(0.25, 0.55), rng.randf() * TAU)
static func ground(theme_id: String, half: float, trim: Color, far: bool) -> ShaderMaterial:
	var s := Shader.new()
	s.code = """shader_type spatial;
uniform vec3 base : source_color; uniform vec3 trim : source_color; uniform float half_size; uniform int kind; uniform bool outside;
varying vec2 p;
float h(vec2 v){ return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453); }
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
float n(vec2 v){ return texture(noise_map, v * 0.0157).r; }
float unused(vec2 v){ vec2 i = floor(v), f = fract(v); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
float box(float v, float c, float w){ float f = fwidth(v); return 1.0 - smoothstep(w, w + f * 1.5, abs(v - c)); }
void vertex(){ p = VERTEX.xz; }
void fragment(){
	float grain = n(p * 9.0) * 0.5 + n(p * 2.3) * 0.3 + n(p * 0.35) * 0.4;
	vec3 c = base * (0.62 + grain * 0.55); float rough = 0.82; float metal = 0.0; vec3 glow = vec3(0.0);
	float edge = max(abs(p.x), abs(p.y));
	if (kind == 0 && half_size > 30.0) {
		// Street grid: roads every 20 m between the blocks, kerbs, dashes, and grass beyond the fence.
		vec2 r = abs(mod(p, 20.0) - 10.0); float road = max(step(r.x, 3.4), step(r.y, 3.4)); vec2 slab = abs(fract(p) - 0.5);
		vec3 pave = vec3(0.50, 0.50, 0.49) * (0.75 + grain * 0.35) * (1.0 - smoothstep(0.47, 0.49, max(slab.x, slab.y)) * 0.25);
		vec3 lawn = mix(vec3(0.16, 0.30, 0.09), vec3(0.30, 0.42, 0.14), n(p * 1.7)) * (0.7 + grain * 0.5);
		vec2 cell = floor((p + 10.0) / 20.0); float green = step(length(max(abs(mod(p + 10.0, 20.0) - 10.0) - 5.4, 0.0)), 0.4);
		pave = mix(pave, lawn, green);
		float cross_ = step(r.x, 3.4) * step(r.y, 3.4);
		float dash = (box(r.x, 0.0, 0.07) * step(0.5, fract(p.y * 0.35)) + box(r.y, 0.0, 0.07) * step(0.5, fract(p.x * 0.35))) * (1.0 - cross_);
		float zebra = step(0.5, fract(p.x * 0.7)) * step(r.x, 3.1) * box(r.y, 4.5, 0.6) + step(0.5, fract(p.y * 0.7)) * step(r.y, 3.1) * box(r.x, 4.5, 0.6);
		float kerb = (box(r.x, 3.4, 0.1) * step(3.4, r.y) + box(r.y, 3.4, 0.1) * step(3.4, r.x));
		c = mix(pave, base * (0.75 + grain * 0.35), road); c = mix(c, vec3(0.88), clamp(dash + zebra, 0.0, 1.0) * 0.8); c = mix(c, vec3(0.68), clamp(kerb, 0.0, 1.0));
		if (outside) c = lawn;
		rough = mix(0.9, 0.7, road);
	} else if (kind == 0) {
		// Crossroads, lane dashes, zebra crossings and paving slabs.
		float rx = step(abs(p.x), 3.2), ry = step(abs(p.y), 3.2); float road = max(rx, ry); if (outside) road = 0.0;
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
	if (!outside) { float rim = smoothstep(half_size - 0.32, half_size - 0.24, edge) * (1.0 - smoothstep(half_size - 0.12, half_size - 0.06, edge)); glow = trim * rim * 0.5; }
	ALBEDO = c; ROUGHNESS = rough; METALLIC = metal; EMISSION = glow;
}"""
	var m := ShaderMaterial.new(); m.shader = s; m.set_shader_parameter("noise_map", _noise()); var t: Dictionary = THEMES[theme_id]
	m.set_shader_parameter("base", t.dirt); m.set_shader_parameter("trim", trim); m.set_shader_parameter("half_size", half); m.set_shader_parameter("kind", {"road": 0, "deck": 1, "soil": 2}[t.ground]); m.set_shader_parameter("outside", far)
	return m
## One small tiling picture replaces per-pixel noise, which was most of the ground's cost.
static func _noise() -> Texture2D:
	if not cache.has("noise"): var f := FastNoiseLite.new(); f.noise_type = FastNoiseLite.TYPE_VALUE; f.frequency = 0.25; f.fractal_octaves = 2; var i := f.get_seamless_image(256, 256); i.convert(Image.FORMAT_L8); i.generate_mipmaps(); cache["noise"] = ImageTexture.create_from_image(i)
	return cache["noise"]
## Stops drawing things once they are too far to matter.
static func far(n: Node, limit: float) -> void:
	if n is GeometryInstance3D: n.visibility_range_end = limit; n.visibility_range_end_margin = 6
	for c in n.get_children(): far(c, limit)
## Sky, sun, fill and rim light. The sky also lights and reflects in every surface.
static func light(stage: Node3D, theme_id: String) -> void:
	var t: Dictionary = THEMES[theme_id]; var env: Environment = stage.get_node("Env").environment; var q: int = Prefs.data.quality
	var sky := ProceduralSkyMaterial.new(); sky.sky_top_color = t.sky[0]; sky.sky_horizon_color = t.sky[1]; sky.ground_horizon_color = t.sky[1]; sky.ground_bottom_color = t.sky[1].lerp(Color("6f97b0"), 0.55); sky.ground_curve = 0.3; sky.sky_curve = 0.22; sky.sun_angle_max = 18
	env.sky = Sky.new(); env.sky.sky_material = sky; env.background_mode = Environment.BG_SKY; env.background_energy_multiplier = 1.0
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.ambient_light_sky_contribution = 0.75; env.ambient_light_color = t.fill; env.ambient_light_energy = 0.85; env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES; env.tonemap_exposure = 1.0; env.tonemap_white = 6.0; env.adjustment_enabled = true; env.adjustment_contrast = 1.08; env.adjustment_saturation = 1.04
	env.glow_enabled = q >= 1; env.glow_intensity = 0.35; env.glow_bloom = 0.04; env.glow_hdr_threshold = 1.15; env.fog_enabled = true; env.fog_light_color = t.sky[1]; env.fog_density = 0.0008; env.fog_sky_affect = 0.0
	var sun: DirectionalLight3D = stage.get_node("Sun"); sun.rotation = Vector3(-0.78, 0.7, 0); sun.light_color = t.sun; sun.light_energy = t.power; sun.shadow_enabled = q >= 1; sun.directional_shadow_max_distance = [18.0, 26.0, 40.0, 70.0][q]; sun.shadow_blur = 1.4
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if q < 3 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	var rim: DirectionalLight3D = stage.get_node_or_null("Rim")
	if rim == null: rim = DirectionalLight3D.new(); rim.name = "Rim"; stage.add_child(rim)
	rim.rotation = Vector3(-0.45, 0.7 + PI, 0); rim.light_color = t.fill; rim.light_energy = 0.22
