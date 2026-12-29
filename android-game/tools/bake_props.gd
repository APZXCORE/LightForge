extends SceneTree
## Turns downloaded Poly Haven props into light single meshes with distance versions.
## godot --headless --path android-game -s res://tools/bake_props.gd -- <folder holding the downloaded props>
const MOST := 2600
func _init() -> void:
	var from: String = OS.get_cmdline_user_args()[0]
	for n in ["wooden_crate_02", "covered_car", "concrete_road_barrier", "rollershutter_door", "barrel_03"]:
		var d := GLTFDocument.new(); var s := GLTFState.new(); d.append_from_file("%s/%s/%s.gltf" % [from, n, n], s); var root := d.generate_scene(s)
		var parts := root.find_children("*", "MeshInstance3D", true, false)
		if n in ["rollershutter_door", "wooden_crate_02"]: parts = parts.slice(0, 1)
		var v := PackedVector3Array(); var nn := PackedVector3Array(); var uv := PackedVector2Array(); var ix := PackedInt32Array()
		for p in parts:
			var t: Transform3D = p.transform; var q: Node = p.get_parent()
			while q is Node3D: t = q.transform * t; q = q.get_parent()
			for k in p.mesh.get_surface_count():
				var a: Array = p.mesh.surface_get_arrays(k); var base := v.size()
				for i in a[Mesh.ARRAY_VERTEX].size(): v.append(t * a[Mesh.ARRAY_VERTEX][i]); nn.append((t.basis * a[Mesh.ARRAY_NORMAL][i]).normalized()); uv.append(a[Mesh.ARRAY_TEX_UV][i])
				for i in a[Mesh.ARRAY_INDEX]: ix.append(base + i)
		var im := _mesh(v, nn, uv, ix)
		if ix.size() / 3 > MOST:
			for k in im.get_surface_lod_count(0):
				if im.get_surface_lod_indices(0, k).size() / 3 > MOST: continue
				# Building the mesh renumbers its points, so read them back before using the shorter list.
				var made := im.get_surface_arrays(0); im = _mesh(made[Mesh.ARRAY_VERTEX], made[Mesh.ARRAY_NORMAL], made[Mesh.ARRAY_TEX_UV], im.get_surface_lod_indices(0, k)); break
		var m := im.get_mesh(); var mat := StandardMaterial3D.new(); mat.albedo_texture = load("res://assets/models/build/%s_color.jpg" % n); mat.normal_enabled = true; mat.normal_texture = load("res://assets/models/build/%s_normal.jpg" % n); mat.roughness = 0.85; m.surface_set_material(0, mat)
		print("%-24s %6d -> %5d triangles, %s, %d parts, saved %d" % [n, ix.size() / 3, m.surface_get_array_index_len(0) / 3, m.get_aabb().size, parts.size(), ResourceSaver.save(m, "res://assets/baked/%s.res" % n, ResourceSaver.FLAG_COMPRESS)]); root.free()
	quit()
func _mesh(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, ix: PackedInt32Array) -> ImporterMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in ix: st.set_normal(n[i]); st.set_uv(uv[i]); st.add_vertex(v[i])
	st.index(); st.generate_tangents(); var im := ImporterMesh.new(); im.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays()); im.generate_lods(60, 60, []); return im
