extends SceneTree
## Turns each multi-piece town model into one mesh with painted vertices and distance versions.
## Run after changing models:  godot --headless --path android-game -s res://tools/bake.gd
func _init() -> void:
	var mat := StandardMaterial3D.new(); mat.vertex_color_use_as_albedo = true; mat.vertex_color_is_srgb = true; mat.roughness = 0.85
	ResourceSaver.save(mat, "res://assets/baked/paint.res"); mat = load("res://assets/baked/paint.res")
	for f in DirAccess.get_files_at("res://assets/models/town"):
		if not f.ends_with(".glb"): continue
		var scene: Node3D = load("res://assets/models/town/" + f).instantiate(); var v := PackedVector3Array(); var n := PackedVector3Array(); var c := PackedColorArray(); var ix := PackedInt32Array()
		_gather(scene, Transform3D.IDENTITY, v, n, c, ix)
		var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_COLOR] = c; a[Mesh.ARRAY_INDEX] = ix
		var im := ImporterMesh.new(); im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, mat); im.generate_lods(60, 60, [])
		# Some originals hold more detail than a phone can show, so start from a lighter version.
		var start := ix
		if ix.size() / 3 > MOST:
			for k in im.get_surface_lod_count(0): if im.get_surface_lod_indices(0, k).size() / 3 <= MOST: start = im.get_surface_lod_indices(0, k); break
		if start != ix:
			a[Mesh.ARRAY_INDEX] = start; im = ImporterMesh.new(); im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, mat); im.generate_lods(60, 60, [])
		var m := im.get_mesh(); m.surface_set_material(0, mat); ResourceSaver.save(m, "res://assets/baked/%s.res" % f.get_basename(), ResourceSaver.FLAG_COMPRESS)
		var last := start.size() / 3; if im.get_surface_lod_count(0) > 0: last = im.get_surface_lod_indices(0, im.get_surface_lod_count(0) - 1).size() / 3
		print("%-20s %6d triangles, %d distance versions, down to %d" % [f.get_basename(), start.size() / 3, im.get_surface_lod_count(0), last]); scene.free()
	quit()
const MOST := 7000
func _gather(node: Node, at: Transform3D, v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, ix: PackedInt32Array) -> void:
	if node is Node3D: at = at * node.transform
	if node is MeshInstance3D:
		var turn := at.basis.inverse().transposed()
		for s in node.mesh.get_surface_count():
			var a: Array = node.mesh.surface_get_arrays(s); var m = node.get_active_material(s); var tint: Color = m.albedo_color if m is BaseMaterial3D else Color.WHITE; var base := v.size()
			var paint = a[Mesh.ARRAY_COLOR]
			for i in a[Mesh.ARRAY_VERTEX].size(): v.append(at * a[Mesh.ARRAY_VERTEX][i]); n.append((turn * a[Mesh.ARRAY_NORMAL][i]).normalized()); c.append(tint * paint[i] if paint and m is BaseMaterial3D and m.vertex_color_use_as_albedo else tint)
			for i in a[Mesh.ARRAY_INDEX]: ix.append(base + i)
	for k in node.get_children(): _gather(k, at, v, n, c, ix)
