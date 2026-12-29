extends Node
## Renders the gun pictures and generates every sound ahead of time, so a phone only has to load them.
## Needs a screen:  godot --path android-game --rendering-method gl_compatibility res://tools/bake_media.tscn
func _ready() -> void:
	var bank := Resource.new(); var all: Dictionary = SoundBank.make(); all["ambience"] = SoundBank.ambience(); all["opening"] = SoundBank.opening(); bank.set_meta("bank", all)
	DirAccess.make_dir_recursive_absolute("res://assets/sounds"); print("sounds: ", all.size(), " saved ", ResourceSaver.save(bank, "res://assets/sounds/bank.res", ResourceSaver.FLAG_COMPRESS))
	await get_tree().process_frame
	var v := SubViewport.new(); v.size = Vector2i(300, 170); v.transparent_bg = true; v.own_world_3d = true; v.msaa_3d = Viewport.MSAA_4X; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS; add_child(v)
	var c := Camera3D.new(); c.projection = Camera3D.PROJECTION_ORTHOGONAL; v.add_child(c); c.look_at_from_position(Vector3(0.15, 0.55, 2.0), Vector3(0.12, 0, 0))
	var e := WorldEnvironment.new(); e.environment = Environment.new(); e.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.environment.ambient_light_color = Color("ffe9d0"); e.environment.ambient_light_energy = 1.1; v.add_child(e)
	var l := DirectionalLight3D.new(); l.rotation = Vector3(-0.9, 0.6, 0); l.light_energy = 2.2; v.add_child(l); DirAccess.make_dir_recursive_absolute("res://assets/icons")
	for id in Look.WEAPONS:
		var g := Look.gun(id); v.add_child(g); var b := Props.bounds(g); g.position = -b.get_center() + Vector3(0.12, 0, 0); c.size = maxf(b.size.y, b.size.x * 0.57) * 1.25
		for k in 4: await RenderingServer.frame_post_draw
		v.get_texture().get_image().save_png("res://assets/icons/%s.png" % id); g.queue_free(); await get_tree().process_frame
	print("pictures: ", Look.WEAPONS.size()); get_tree().quit()
