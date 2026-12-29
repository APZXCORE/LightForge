class_name Build
extends RefCounted
## Builds the town from real photographs on plain shapes: each wall sits exactly where the server stops shots,
## and a whole building costs fewer triangles than one of the old models did.
const PIC := "res://assets/models/build/%s_%s.jpg"
static var mats := {}
static func pic(id: String, part: String) -> Texture2D: var p := PIC % [id, part]; return load(p) if ResourceLoader.exists(p) else null
## One material per photograph. Colours live in the corners of the mesh, so differently painted walls still draw together.
static func mat(id: String, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	if mats.has(id): return mats[id]
	var m := StandardMaterial3D.new(); m.albedo_texture = pic(id, "color"); m.roughness = rough; m.metallic = metal; m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true
	var bump := PIC % [id.left(9) if id.begins_with("facade") else id, "normal"]
	if ResourceLoader.exists(bump): m.set_meta("bump", bump); m.normal_scale = 0.8
	var lit := pic(id, "glow")
	if lit: m.emission_enabled = true; m.emission_texture = lit; m.emission_energy_multiplier = 1.5
	if id.begins_with("facade"): m.roughness = 0.45
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mats[id] = m; adopt(m); return m
## A material and the colour to paint it.
static func ink(id: String, tint := Color.WHITE, rough := 0.85, metal := 0.0) -> Array: return [mat(id, rough, metal), tint]

# ---- Quality: the same materials drop their costly parts on light phones, and get them back when asked ----
static var known := {}
static func level() -> int: return 0 if Health.lite() else clampi(int(Prefs.data.quality), 0, 3)
## Phones drawing with OpenGL. "--as-phone" pretends to be one, for tests on a computer.
static func phone_gl() -> bool: return RenderingServer.get_current_rendering_method() == "gl_compatibility" and (OS.has_feature("mobile") or OS.is_debug_build() and "--as-phone" in OS.get_cmdline_user_args())
## Glow and colour grading. Phones go without: they cost a second full-screen pass and leak memory there.
static func extras() -> bool: return level() >= 1 and not phone_gl()
static func adopt(m: Material) -> void:
	if m is StandardMaterial3D and not known.has(m): known[m] = [m.normal_enabled or m.has_meta("bump"), m.metallic, m.shading_mode, m.texture_filter]; _style(m, level())
static func restyle() -> void: var q := level(); for m in known: _style(m, q)
static func _style(m: StandardMaterial3D, q: int) -> void:
	var was: Array = known[m]; var low := q == 0
	if was[0] and not low and m.has_meta("bump") and m.normal_texture == null: m.normal_texture = load(m.get_meta("bump"))
	m.normal_enabled = was[0] and not low; m.metallic = 0.0 if low else was[1]
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED if low else BaseMaterial3D.SPECULAR_SCHLICK_GGX
	if was[2] == BaseMaterial3D.SHADING_MODE_PER_PIXEL: m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX if low else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if low else was[3]

## The corners of every panel that shares a material.
class Bag:
	var v := PackedVector3Array(); var n := PackedVector3Array(); var t := PackedFloat32Array(); var u := PackedVector2Array(); var c := PackedColorArray(); var x := PackedInt32Array()
	func quad(tint: Color, at: Vector3, r: Vector3, up: Vector3, out: Vector3, side: Vector3, a: Vector2, b: Vector2) -> void:
		var i := v.size(); var q := at + up
		v.append(at); v.append(q); v.append(q + r); v.append(at + r)
		n.append(out); n.append(out); n.append(out); n.append(out)
		u.append(Vector2(a.x, b.y)); u.append(a); u.append(Vector2(b.x, a.y)); u.append(b)
		c.append(tint); c.append(tint); c.append(tint); c.append(tint)
		for k in 4: t.append(side.x); t.append(side.y); t.append(side.z); t.append(1.0)
		x.append(i); x.append(i + 2); x.append(i + 3); x.append(i); x.append(i + 1); x.append(i + 2)
## Collects flat panels per material, then makes one mesh from them.
class Kit:
	const OUT := [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT]
	const SIDE := [Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT, Vector3.BACK]
	var bags := {}
	var at := Vector3.ZERO
	func bag(m: Material) -> Bag:
		if not bags.has(m): bags[m] = Bag.new()
		return bags[m]
	## Four walls of a box. `tile` is how many metres one picture covers.
	func walls(m: Array, c: Vector3, s: Vector3, tile: Vector2, off := Vector2.ZERO) -> void:
		var b := bag(m[0]); var up := Vector3(0, s.y, 0); c += at
		for i in 4:
			var out: Vector3 = OUT[i]; var r: Vector3 = SIDE[i]; var w := s.x if i % 2 == 0 else s.z; var d := s.z if i % 2 == 0 else s.x
			b.quad(m[1], c + out * d / 2 - r * w / 2, r * w, up, out, r, off, off + Vector2(w / tile.x, s.y / tile.y))
	func top(m: Array, c: Vector3, s: Vector3, tile: float) -> void: bag(m[0]).quad(m[1], at + c + Vector3(-s.x / 2, s.y, s.z / 2), Vector3(s.x, 0, 0), Vector3(0, 0, -s.z), Vector3.UP, Vector3.RIGHT, Vector2.ZERO, Vector2(s.x, s.z) / tile)
	func solid(m: Array, c: Vector3, s: Vector3, tile: float) -> void: walls(m, c, s, Vector2(tile, tile)); top(m, c, s, tile)
	func done(parent: Node3D) -> MeshInstance3D:
		var mesh := ArrayMesh.new()
		for m in bags:
			var b: Bag = bags[m]; var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = b.v; a[Mesh.ARRAY_NORMAL] = b.n; a[Mesh.ARRAY_TANGENT] = b.t; a[Mesh.ARRAY_TEX_UV] = b.u; a[Mesh.ARRAY_COLOR] = b.c; a[Mesh.ARRAY_INDEX] = b.x
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); mesh.surface_set_material(mesh.get_surface_count() - 1, m)
		var n := MeshInstance3D.new(); n.mesh = mesh; parent.add_child(n); return n

## A plot of land. Everything standing on one square of it is joined into a few meshes, and repeated props are drawn in one go.
class Lot:
	var root: Node3D
	var step := 50.0
	var solid := true
	var cells := {}
	## Which cover is being built, and per cover the pieces it is made of, so one can be lowered on its own.
	var cover := -1
	var pieces := {}
	var nodes := {}
	func _init(parent: Node3D, size: float, blocks: bool) -> void: root = parent; step = size; solid = blocks
	func spot(p: Vector3) -> Dictionary:
		var k := Vector2i(floori(p.x / step), floori(p.z / step))
		if not cells.has(k): cells[k] = {"kit": Kit.new(), "dark": Kit.new(), "props": {}, "cuts": [], "seed": absi(hash(k))}
		return cells[k]
	## Runs `make` with a kit placed at `p`, and remembers which corners belong to the current cover.
	func raise(p: Vector3, make: Callable) -> void:
		var cell := spot(p); var was := []
		for k in [cell.kit, cell.dark]:
			var sizes := {}
			for m in k.bags: sizes[m] = k.bags[m].v.size()
			was.append(sizes)
		cell.kit.at = p; cell.dark.at = p; make.call(cell.kit, cell.dark)
		if cover < 0: return
		for j in 2:
			var k: Kit = [cell.kit, cell.dark][j]
			for m in k.bags: var from: int = was[j].get(m, 0); var to: int = k.bags[m].v.size(); if to > from: cell.cuts.append([cover, j, m, from, to])
	func put(id: String, p: Vector3, t: Transform3D) -> void:
		var props: Dictionary = spot(p).props
		if not props.has(id): props[id] = [[], []]
		props[id][0].append(t); props[id][1].append(cover)
	func finish() -> void:
		for k in cells:
			var cell: Dictionary = cells[k]; var made := [null, null]
			if not cell.kit.bags.is_empty(): made[0] = cell.kit.done(root); made[0].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; made[0].set_meta("far", 125.0)
			# Shadows come from plain boxes in one piece: the same outline for a fraction of the work.
			if solid and not cell.dark.bags.is_empty(): made[1] = cell.dark.done(root); made[1].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			for c in cell.cuts:
				var n: MeshInstance3D = made[c[1]]
				if n == null: continue
				var b: Bag = [cell.kit, cell.dark][c[1]].bags[c[2]]; _own(c[0], n, [n.mesh, [cell.kit, cell.dark][c[1]].bags.keys().find(c[2]), c[3], b.v.slice(c[3], c[4])])
			for id in cell.props:
				var list: Array = cell.props[id][0]; var who: Array = cell.props[id][1]; var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = Props.mesh(id); mm.instance_count = list.size(); var big := 0.0
				for i in list.size(): mm.set_instance_transform(i, list[i]); big = maxf(big, list[i].basis.get_scale()[list[i].basis.get_scale().max_axis_index()])
				var n := MultiMeshInstance3D.new(); n.multimesh = mm; n.set_meta("id", id); root.add_child(n)
				# The engine picks the detail from the mesh's own size, so tell it how much these are stretched.
				n.lod_bias = clampf(big, 0.01, 100.0)
				if id.begins_with("Rock_"): n.material_override = Build.stone()
				if not solid or id == "rollershutter_door": n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				n.set_meta("far", {"rollershutter_door": 45.0, "Grass": 45.0, "Grass_2": 45.0, "Bush_1": 45.0, "Bush_2": 45.0, "wooden_crate_02": 90.0, "covered_car": 90.0}.get(id, 85.0))
				for i in list.size(): if who[i] >= 0: _own(who[i], n, [mm, i, list[i]])
		cells.clear()
	func _own(i: int, n: Node3D, piece: Array) -> void:
		if not pieces.has(i): pieces[i] = []; nodes[i] = []
		pieces[i].append(piece); if not n in nodes[i]: nodes[i].append(n)
## Squashes one cover toward the ground. 1 is full height.
static func lower(pieces: Array, high: float) -> void:
	for p in pieces:
		if p[0] is MultiMesh: p[0].set_instance_transform(p[1], Transform3D(Basis.from_scale(Vector3(1, high, 1)), Vector3.ZERO) * p[2])
		else:
			var v: PackedVector3Array = p[3].duplicate(); for i in v.size(): v[i].y *= high
			p[0].surface_update_vertex_region(p[1], p[2] * 12, v.to_byte_array())

## Rock shapes painted with a photograph from three sides, so no picture stretches.
static func stone() -> StandardMaterial3D:
	if not mats.has("stone"): var m := StandardMaterial3D.new(); m.albedo_texture = pic("soil", "color"); m.albedo_color = Color("c9a88a"); m.uv1_triplanar = true; m.uv1_world_triplanar = true; m.uv1_scale = Vector3.ONE * 0.35; m.roughness = 0.95; mats["stone"] = m; adopt(m)
	return mats["stone"]
static func shade() -> Array:
	if not mats.has("shade"): mats["shade"] = StandardMaterial3D.new()
	return [mats["shade"], Color.WHITE]
## Stretches a baked prop to fill exactly `size`, standing on `at`.
static func prop(lot: Lot, id: String, at: Vector3, size: Vector3, turn := 0.0) -> void:
	var b := Props.box(id); var s := size; if absf(sin(turn)) > 0.7: s = Vector3(size.z, size.y, size.x)
	var t := Basis(Vector3.UP, turn) * Basis.from_scale(s / b.size.max(Vector3.ONE * 0.01)); lot.put(id, at, Transform3D(t, at - t * Vector3(b.get_center().x, b.position.y, b.get_center().z)))

const STYLES := [["facade018A", "facade018B", "brick", Color("c9a58f")], ["facade019A", "facade019A", "concrete", Color("8f8c86")], ["facade020A", "facade020B", "concrete", Color("7f7570")]]
const GLASS := Color(0.72, 0.72, 0.74)
## An office or shop block. The facade pictures hold five floors of five windows, so floors always line up.
static func house(lot: Lot, at: Vector3, x: float, z: float, h: float, rng: RandomNumberGenerator, night := false) -> void:
	var st: Array = STYLES[rng.randi() % STYLES.size()]; var plain := ink(st[2], st[3]); var trim := ink("concrete", Color("6f6b67")); var base := minf(3.1, h * 0.52); var lip := 0.55
	var up := maxf(h - base - lip, 1.0); var floors := maxi(1, roundi(up / 3.0)); var tall := up / floors; var glass := ink(st[1] if night and rng.randf() < 0.75 else st[0], GLASS); var slide := rng.randi() % 5 / 5.0
	var hut := Vector3(rng.randf_range(-x, x) * 0.2, h - lip * 0.5, rng.randf_range(-z, z) * 0.2) if x > 4 and z > 4 else Vector3.ZERO
	lot.raise(at, func(k: Kit, dark: Kit):
		k.walls(plain, Vector3.ZERO, Vector3(x, base, z), Vector2(3, 3)); k.solid(trim, Vector3(0, base - 0.18, 0), Vector3(x + 0.12, 0.18, z + 0.12), 3)
		k.walls(glass, Vector3(0, base, 0), Vector3(x, up, z), Vector2(tall * 5.0 * 1.05, tall * 5.0), Vector2(slide, 0.0))
		k.walls(trim, Vector3(0, h - lip, 0), Vector3(x, lip, z), Vector2(3, 3)); k.top(ink("floor", Color("77736f")), Vector3.ZERO, Vector3(x, h - lip * 0.5, z), 4)
		for q in [[x + 0.1, 0.16, 0.0, z / 2], [x + 0.1, 0.16, 0.0, -z / 2], [0.16, z + 0.1, x / 2, 0.0], [0.16, z + 0.1, -x / 2, 0.0]]: k.solid(trim, Vector3(q[2], h - 0.1, q[3]), Vector3(q[0], 0.14, q[1]), 3)
		if hut != Vector3.ZERO: k.solid(ink("iron", Color("8b8f92"), 0.55, 0.45), hut, Vector3(1.5, 1.0, 1.1), 1.2)
		if lot.solid: dark.solid(shade(), Vector3.ZERO, Vector3(x, h, z), 1); if hut != Vector3.ZERO: dark.solid(shade(), hut, Vector3(1.5, 1.0, 1.1), 1))
	# Shutters and doors sit 6 cm proud of the wall: enough to catch the light, too little to matter for cover.
	for i in 4:
		var w := x if i % 2 == 0 else z; var d := z if i % 2 == 0 else x; var many := int((w - 0.8) / 2.6)
		for j in many:
			if rng.randf() < 0.3: continue
			var a := i * PI / 2; prop(lot, "rollershutter_door", at + Vector3((j - (many - 1) / 2.0) * (w - 0.6) / many, 0, d / 2 + 0.05).rotated(Vector3.UP, a), Vector3(1.9, base * 0.82, 0.12) if i % 2 == 0 else Vector3(0.12, base * 0.82, 1.9), a)
const PAINT := ["8e1f22", "2f4a66", "5c6166", "8a5a22", "3f5a44"]
static func container(lot: Lot, at: Vector3, size: Vector3, rng: RandomNumberGenerator) -> void:
	var paint := ink("container", Color(PAINT[rng.randi() % PAINT.size()]).lightened(0.12), 0.6, 0.25); var edge := ink("iron", Color("3a3a3c"), 0.55, 0.45); var e := 0.07
	lot.raise(at, func(k: Kit, dark: Kit):
		k.walls(paint, Vector3(0, e, 0), Vector3(size.x - 0.05, size.y - e * 2, size.z - 0.05), Vector2(2.4, 2.4)); k.top(paint, Vector3.ZERO, Vector3(size.x - 0.05, size.y - 0.03, size.z - 0.05), 2.4)
		for y in [0.0, size.y - e]: for q in [Vector3(size.x, e, e * 1.4), Vector3(e * 1.4, e, size.z)]: for s in [-1, 1]: k.solid(edge, Vector3((size.x - q.x) / 2 * s, y, (size.z - q.z) / 2 * s), q, 1)
		for sx in [-1, 1]: for sz in [-1, 1]: k.walls(edge, Vector3((size.x - 0.09) / 2 * sx, 0, (size.z - 0.09) / 2 * sz), Vector3(0.09, size.y, 0.09), Vector2(1, 1))
		if lot.solid: dark.solid(shade(), Vector3.ZERO, size, 1))
static func low_wall(lot: Lot, at: Vector3, size: Vector3, theme_id: String) -> void:
	var brick := theme_id in ["neon_city", "energy_laboratory"]
	lot.raise(at, func(k: Kit, dark: Kit):
		k.walls(ink("brick" if brick else "concrete", Color.WHITE if brick else Color("b4b0a9")), Vector3.ZERO, size - Vector3(0, 0.12, 0), Vector2(2.2, 2.2)); k.solid(ink("concrete", Color("8a8680")), Vector3(0, size.y - 0.12, 0), Vector3(size.x + 0.08, 0.12, size.z + 0.08), 2)
		if lot.solid: dark.solid(shade(), Vector3.ZERO, size, 1))
