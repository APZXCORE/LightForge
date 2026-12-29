class_name Props
## Loads the CC0 models and fits them to the server's cover, so what you see is exactly what stops a shot.
const TOWN := "res://assets/models/town/%s.glb"
const TREES := ["CommonTree_1", "CommonTree_2", "CommonTree_3", "CommonTree_5", "BirchTree_1", "BirchTree_2", "PineTree_1", "PineTree_2"]
## Real daylight, tuned per map: sky top, horizon, sun colour, sun strength, bounce light, ground.
const THEMES := {
	"neon_city": {"ground": "road", "sky": [Color("2b4778"), Color("f0a878")], "sun": Color("ffc08a"), "power": 1.35, "fill": Color("8fa3d6"), "dirt": Color("8a8c90")},
	"cyber_underground": {"ground": "road", "sky": [Color("4a5f9c"), Color("f0b07c")], "sun": Color("ffc48a"), "power": 1.55, "fill": Color("8d9ad0"), "dirt": Color("8c8a8c")},
	"quantum_reactor": {"ground": "deck", "sky": [Color("4c86b8"), Color("d3e2e6")], "sun": Color("fff6e4"), "power": 1.4, "fill": Color("9ec4d8"), "dirt": Color("a3a8ac")},
	"void_station": {"ground": "deck", "sky": [Color("5f7f9c"), Color("dbe3e8")], "sun": Color("ffffff"), "power": 1.25, "fill": Color("a8bccb"), "dirt": Color("aeb2b8")},
	"alien_frontier": {"ground": "soil", "sky": [Color("3f86c9"), Color("f1d9b4")], "sun": Color("ffe7bd"), "power": 1.65, "fill": Color("b8bfa8"), "dirt": Color("d0b48c")},
	"energy_laboratory": {"ground": "deck", "sky": [Color("3b78bd"), Color("cfe3ec")], "sun": Color("fff3dc"), "power": 1.45, "fill": Color("a6c8e0"), "dirt": Color("b6bac0")}}
static var cache := {}

static func load_model(path: String) -> Node3D:
	if path.begins_with("res://assets/models/town/"):
		# Baked copies draw in one piece and simplify with distance. See tools/bake.gd.
		if not cache.has(path): cache[path] = load("res://assets/baked/%s.res" % path.get_file().get_basename())
		var one := MeshInstance3D.new(); one.mesh = cache[path]; if path.contains("/Rock_"): one.material_override = Build.stone()
		var whole := Node3D.new(); whole.add_child(one); return whole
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
static func path(id: String) -> String: return "res://assets/baked/%s.res" % id
static func box(id: String) -> AABB:
	if not cache.has("box " + id): cache["box " + id] = load(path(id)).get_aabb()
	return cache["box " + id]
## Most triangles a prop starts from, per quality. Distance then takes it further down.
const MOST := {"rollershutter_door": [100, 260, 600, 600], "": [800, 1600, 9999, 9999]}
static func mesh(id: String) -> Mesh:
	var q := Build.level(); var most: int = MOST.get(id, MOST[""])[q]; var key := "%s %d" % [id, most]
	if not cache.has(key): cache[key] = _slim(load(path(id)), most); Build.adopt(cache[key].surface_get_material(0))
	return cache[key]
## Copies a mesh starting at one of its own lighter versions, leaving out corners it no longer uses.
static func _slim(m: Mesh, most: int) -> Mesh:
	if m.get_surface_count() != 1 or m.surface_get_array_index_len(0) / 3 <= most: return m
	var d := RenderingServer.mesh_get_surface(m.get_rid(), 0); var wide: bool = d.vertex_count > 65536; var lists := []
	for l in d.get("lods", []): 
		var ix := PackedInt32Array(); var raw: PackedByteArray = l.index_data
		if wide: ix = raw.to_int32_array()
		else: ix.resize(raw.size() / 2); for i in ix.size(): ix[i] = raw.decode_u16(i * 2)
		if ix.size() / 3 <= most and ix.size() > 0: lists.append([l.edge_length, ix])
	if lists.is_empty(): return m
	var a := m.surface_get_arrays(0); var turn := PackedInt32Array(); turn.resize(d.vertex_count); turn.fill(-1); var used := PackedInt32Array()
	for i in lists[0][1]: if turn[i] < 0: turn[i] = used.size(); used.append(i)
	for l in lists: for i in l[1].size(): l[1][i] = maxi(0, turn[l[1][i]])
	var out := []; out.resize(Mesh.ARRAY_MAX); out[Mesh.ARRAY_INDEX] = lists[0][1]
	for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR]:
		if a[k] == null: continue
		var to = a[k].duplicate(); to.resize(used.size()); for i in used.size(): to[i] = a[k][used[i]]
		out[k] = to
	if a[Mesh.ARRAY_TANGENT]: var to := PackedFloat32Array(); for i in used: to.append_array(a[Mesh.ARRAY_TANGENT].slice(i * 4, i * 4 + 4)); out[Mesh.ARRAY_TANGENT] = to
	var steps := {}; for i in range(1, lists.size()): steps[lists[i][0]] = lists[i][1]
	var n := ArrayMesh.new(); n.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], steps); n.surface_set_material(0, m.surface_get_material(0)); return n
## Stretches a rock to fill exactly `size`.
static func rock(lot: Build.Lot, rng: RandomNumberGenerator, at: Vector3, size: Vector3) -> void: Build.prop(lot, ["Rock_1", "Rock_2", "Rock_3"][rng.randi() % 3], at, size)
## Stands a model on the ground at a given height, keeping its shape.
static func stand(lot: Build.Lot, id: String, at: Vector3, height: float, yaw := 0.0) -> void:
	var b := box(id); var k := height / maxf(b.size.y, 0.01); lot.put(id, at, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * k), at - Vector3(0, b.position.y * k, 0)))
## Each plot grows two kinds of tree, so a whole plot of them draws in two goes.
static func _tree(lot: Build.Lot, at: Vector3, pick: int) -> String: var s: int = lot.spot(at).seed; return TREES[(s + (pick % 2) * (3 + s / 8 % 3)) % TREES.size()]
static func cover(lot: Build.Lot, w: Dictionary, theme_id: String, rng: RandomNumberGenerator) -> void:
	var at := Vector3(w.x, 0, w.y); var x: float = w.hx * 2; var z: float = w.hy * 2; var h: float = w.h; var wild := theme_id == "alien_frontier"
	match w.kind:
		"tree": stand(lot, "Rock_1" if wild and rng.randf() < 0.4 else _tree(lot, at, rng.randi()), at, h, rng.randf() * TAU); return
		"car": Build.prop(lot, "covered_car", at, Vector3(x, h, z), 0.0 if (z > x) == _longways("covered_car") else PI / 2); return
		"crate":
			if wild: rock(lot, rng, at, Vector3(x, h, z))
			elif h > 1.9: Build.container(lot, at, Vector3(x, h, z), rng)
			else: Build.prop(lot, "wooden_crate_02", at, Vector3(x, h, z), rng.randi() % 4 * PI / 2)
			return
		"building": if h >= 5.4: Build.house(lot, at, x, z, h, rng, theme_id in ["neon_city", "cyber_underground"]); return
	if wild: rock(lot, rng, at, Vector3(x, h, z)); return
	var along: bool = x >= z; var long := maxf(x, z); var short := minf(x, z)
	if short < 1.5: Build.low_wall(lot, at, Vector3(x, h, z), theme_id); return
	# Everything else is freight: containers laid end to end, stacked if tall.
	var n := maxi(1, roundi(long / maxf(short * 2.2, 2.4))); var layers := maxi(1, roundi(h / maxf(1.7, short * 0.8))); var each := long / n
	for l in layers:
		for i in n: var off := -long / 2 + each * (i + 0.5); Build.container(lot, at + Vector3(off if along else 0.0, h / layers * l, 0.0 if along else off), Vector3(each * 0.985 if along else short, h / layers * 0.99, short if along else each * 0.985), rng)
static func _longways(id: String) -> bool: var b := box(id).size; return b.z > b.x
## Scenery is out of reach, so it skips shadows and stops drawing far away.
static func cheap(n: Node) -> void:
	if n is GeometryInstance3D: n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children(): cheap(c)
## Everything outside the arena. Skipped in AR, where the real room is the surroundings.
static func surroundings(lot: Build.Lot, theme_id: String, half: float) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = hash(theme_id); var wild := theme_id == "alien_frontier"
	for side in 4:
		var n := int(half * 2 / 15.0) + 1
		if not wild: for i in n: var p := Vector2((i - (n - 1) / 2.0) * 15.5, half + 11.0).rotated(side * PI / 2); Build.house(lot, Vector3(p.x, 0, p.y), rng.randf_range(10, 13), rng.randf_range(9, 11), rng.randf_range(10, 24), rng, theme_id in ["neon_city", "cyber_underground"])
		for i in int(half / 4.0):
			var p := Vector2(rng.randf_range(-half - 8, half + 8), half + rng.randf_range(2.5, 4.5) + (rng.randf() * 26 if wild else 0.0)).rotated(side * PI / 2); var at := Vector3(p.x, 0, p.y); stand(lot, _tree(lot, at, rng.randi()), at, rng.randf_range(4.5, 8), rng.randf() * TAU)
	if wild: for i in 26: var a := i * TAU / 26; var r := half * 1.5 + rng.randf() * 18; stand(lot, ["Rock_1", "Rock_2", "Rock_3"][i % 3], Vector3(cos(a) * r, -0.4, sin(a) * r), rng.randf_range(3, 11), rng.randf() * TAU)
	# Lamps, bushes and grass inside the fence. They never block shots, so they stay small or at kerbs.
	if theme_id != "alien_frontier" and half > 30:
		for gx in range(int(-half) + 10, int(half), 20): for gy in range(int(-half) + 20, int(half), 40 if half > 60 else 20): stand(lot, "Streetlight_Single", Vector3(gx + 4.1, 0, gy + 5), 5.2, 0.0)
	for i in int(half * 1.6): stand(lot, ["Grass", "Grass_2", "Bush_1", "Bush_2"][i % 4], Vector3(rng.randf_range(-half, half), 0, rng.randf_range(-half, half)), rng.randf_range(0.25, 0.55), rng.randf() * TAU)
## Fits the joined scenery to the quality: lighter props, less grass, and shorter sight on light phones. Safe to call at any time.
static func trim(root: Node3D, big: bool) -> void:
	var q := Build.level()
	for n in root.get_children():
		if not n is GeometryInstance3D or not n.has_meta("far"): continue
		if n is MultiMeshInstance3D:
			var id: String = n.get_meta("id"); n.multimesh.mesh = mesh(id)
			if id.begins_with("Grass") or id.begins_with("Bush"): n.multimesh.visible_instance_count = -1 if q > 0 else ceili(n.multimesh.instance_count * 0.4)
		if big: n.visibility_range_end = n.get_meta("far") * [0.8, 1.0, 1.4, 2.0][q] + 35.0; n.visibility_range_end_margin = 6
static func _ground_code(kind: int, far: bool, low: bool) -> String:
	return "shader_type spatial;\n%s#define KIND %d\n%s%s" % ["render_mode specular_disabled;\n" if low else "", kind, "#define OUTSIDE\n" if far else "", "#define LOW\n" if low else ""] + """uniform vec3 base : source_color; uniform vec3 trim : source_color; uniform float half_size; 
const int kind = KIND;
#ifdef OUTSIDE
const bool outside = true;
#else
const bool outside = false;
#endif
varying vec2 p;
float h(vec2 v){ return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453); }
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
float n(vec2 v){ return texture(noise_map, v * 0.0157).r; }
uniform sampler2D hard : source_color, repeat_enable, filter_linear_mipmap_anisotropic; uniform sampler2D soft : source_color, repeat_enable, filter_linear_mipmap_anisotropic; uniform sampler2D green_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
#ifdef LOW
vec3 far_mix(sampler2D t, vec2 v){ return texture(t, v).rgb; }
#else
vec3 far_mix(sampler2D t, vec2 v){ return mix(texture(t, v).rgb, texture(t, v * 0.23 + 0.37).rgb, 0.4); }
#endif
float box(float v, float c, float w){ float f = fwidth(v); return 1.0 - smoothstep(w, w + f * 1.5, abs(v - c)); }
void vertex(){ p = VERTEX.xz; }
void fragment(){
#ifdef LOW
	float grain = n(p * 2.3) * 1.2;
#else
	float grain = n(p * 9.0) * 0.5 + n(p * 2.3) * 0.3 + n(p * 0.35) * 0.4;
#endif
	vec3 road_c = far_mix(hard, p * 0.22) * base * 1.35; vec3 pave_c = far_mix(soft, p * 0.4) * 0.95; vec3 lawn_c = far_mix(green_map, p * 0.16) * vec3(0.62, 0.82, 0.5);
	vec3 c = road_c * (0.8 + grain * 0.25); float rough = 0.82; float metal = 0.0; vec3 glow = vec3(0.0);
	float edge = max(abs(p.x), abs(p.y));
	if (kind == 0 && half_size > 30.0) {
		// Street grid: roads every 20 m between the blocks, kerbs, dashes, and grass beyond the fence.
		vec2 r = abs(mod(p, 20.0) - 10.0); float road = max(step(r.x, 3.4), step(r.y, 3.4)); vec2 slab = abs(fract(p) - 0.5);
		vec3 pave = pave_c * (0.85 + grain * 0.2);
		vec3 lawn = lawn_c * (0.8 + grain * 0.3);
		vec2 cell = floor((p + 10.0) / 20.0); float green = step(length(max(abs(mod(p + 10.0, 20.0) - 10.0) - 5.4, 0.0)), 0.4);
		pave = mix(pave, lawn, green);
		float cross_ = step(r.x, 3.4) * step(r.y, 3.4);
		float dash = (box(r.x, 0.0, 0.07) * step(0.5, fract(p.y * 0.35)) + box(r.y, 0.0, 0.07) * step(0.5, fract(p.x * 0.35))) * (1.0 - cross_);
		float zebra = step(0.5, fract(p.x * 0.7)) * step(r.x, 3.1) * box(r.y, 4.5, 0.6) + step(0.5, fract(p.y * 0.7)) * step(r.y, 3.1) * box(r.x, 4.5, 0.6);
		float kerb = (box(r.x, 3.4, 0.1) * step(3.4, r.y) + box(r.y, 3.4, 0.1) * step(3.4, r.x));
		c = mix(pave, c, road); c = mix(c, vec3(0.88), clamp(dash + zebra, 0.0, 1.0) * 0.8); c = mix(c, vec3(0.68), clamp(kerb, 0.0, 1.0));
		if (outside) c = lawn;
		rough = mix(0.9, 0.7, road);
	} else if (kind == 0) {
		// Crossroads, lane dashes, zebra crossings and paving slabs.
		float rx = step(abs(p.x), 3.2), ry = step(abs(p.y), 3.2); float road = max(rx, ry); if (outside) road = 0.0;
		vec2 slab = abs(fract(p * 0.5) - 0.5); float gap = smoothstep(0.47, 0.49, max(slab.x, slab.y));
		vec3 pave = pave_c * (0.85 + grain * 0.2);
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
		float tone = h(floor(p / 4.0)); c = road_c * (0.85 + tone * 0.2) * (1.0 - seam * 0.5); rough = 0.55 + grain * 0.3; metal = 0.0;
	} else { float peb = smoothstep(0.72, 0.8, n(p * 3.0)); c = far_mix(hard, p * 0.13) * base * 1.1 * (0.85 + n(p * 0.8) * 0.3); rough = 0.95; }
	if (!outside) { float rim = smoothstep(half_size - 0.32, half_size - 0.24, edge) * (1.0 - smoothstep(half_size - 0.12, half_size - 0.06, edge)); glow = trim * rim * 0.5; }
	ALBEDO = c; ROUGHNESS = rough; METALLIC = metal; EMISSION = glow;
}"""
## The floor. Each kind of ground gets its own small program, and light phones get a simpler one still.
static func ground(theme_id: String, half: float, trim: Color, far: bool) -> ShaderMaterial:
	var t: Dictionary = THEMES[theme_id]; var kind: int = {"road": 0, "deck": 1, "soil": 2}[t.ground]; var low := Build.level() == 0; var key := "ground %d %s %s" % [kind, far, low]
	if not cache.has(key): var s := Shader.new(); s.code = _ground_code(kind, far, low); cache[key] = s
	var m := ShaderMaterial.new(); m.shader = cache[key]; m.set_shader_parameter("noise_map", _noise())
	m.set_shader_parameter("base", t.dirt); m.set_shader_parameter("trim", trim); m.set_shader_parameter("half_size", half); m.set_shader_parameter("hard", Build.pic({"road": "asphalt", "deck": "floor", "soil": "soil"}[t.ground], "color")); m.set_shader_parameter("soft", Build.pic("pavement", "color")); m.set_shader_parameter("green_map", Build.pic("lawn", "color"))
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
	var t: Dictionary = THEMES[theme_id]; var env: Environment = stage.get_node("Env").environment; var q := Build.level()
	var sky := ProceduralSkyMaterial.new(); sky.sky_top_color = t.sky[0]; sky.sky_horizon_color = t.sky[1]; sky.ground_horizon_color = t.sky[1]; sky.ground_bottom_color = t.sky[1].lerp(Color("6f97b0"), 0.55); sky.ground_curve = 0.3; sky.sky_curve = 0.22; sky.sun_angle_max = 18
	env.sky = Sky.new(); env.sky.sky_material = sky; env.background_mode = Environment.BG_SKY; env.background_energy_multiplier = 1.0
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.ambient_light_sky_contribution = 0.75; env.ambient_light_color = t.fill; env.ambient_light_energy = 0.85; env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES; env.tonemap_exposure = 1.0; env.tonemap_white = 6.0; env.adjustment_enabled = Build.extras(); env.adjustment_contrast = 1.08; env.adjustment_saturation = 1.04
	env.glow_enabled = Build.extras(); env.glow_intensity = 0.35; env.glow_bloom = 0.04; env.glow_hdr_threshold = 1.15; env.fog_enabled = true; env.fog_light_color = t.sky[1]; env.fog_density = 0.0008; env.fog_sky_affect = 0.0
	var sun: DirectionalLight3D = stage.get_node("Sun"); sun.rotation = Vector3(-0.78, 0.7, 0); sun.light_color = t.sun; sun.light_energy = t.power; sun.shadow_enabled = q >= 1; sun.directional_shadow_max_distance = [18.0, 26.0, 40.0, 70.0][q]; sun.shadow_blur = 1.4; sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if q < 3 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	var rim: DirectionalLight3D = stage.get_node_or_null("Rim")
	if rim == null: rim = DirectionalLight3D.new(); rim.name = "Rim"; stage.add_child(rim)
	rim.rotation = Vector3(-0.45, 0.7 + PI, 0); rim.light_color = t.fill; rim.light_energy = 0.22; rim.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
