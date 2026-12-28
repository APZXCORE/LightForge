class_name Showroom
extends Node3D
## The lobby stage: your fighter on a burning platform. Drag to spin. Also photographs each gun for the weapon cards.
signal icons_ready
static var icons := {}
var holder: Node3D
var spin := 0.0
func _ready() -> void:
	position = Vector3(0, 300, 0)
	var dark := Look.metal(Color("24201f"), 0.4)
	Look.part(self, Look.tube(1.9, 2.15, 0.34, 48), dark, Vector3(0, -0.17, 0)); Look.part(self, Look.ring(1.95, 0.05), Look.glow(Color("ff7a1f"), 2.6), Vector3(0, 0.01, 0)); Look.part(self, Look.ring(1.35, 0.025), Look.glow(Color("ffb13d"), 1.6), Vector3(0, 0.01, 0))
	var floor_mat := Look.metal(Color("1a1514"), 0.32); var pl := PlaneMesh.new(); pl.size = Vector2(60, 60); Look.part(self, pl, floor_mat, Vector3(0, -0.34, 0))
	for x in [[Vector3(2.6, 3.4, 4.4), Color("fff1de"), 7.5], [Vector3(-3.0, 2.2, 4.0), Color("ffd2a6"), 3.2], [Vector3(-3.6, 3.0, -2.6), Color("ff8a4a"), 5.0], [Vector3(3.6, 3.0, -2.8), Color("8cc4ff"), 5.0]]:
		var o := OmniLight3D.new(); o.position = x[0]; o.light_color = x[1]; o.light_energy = x[2]; o.omni_range = 11; add_child(o)
	for i in 5:
		var h := 1.0 + absf(i - 2) * 0.35; var a := (i - 2) * 0.42; var b := Props.even(self, Props.TOWN % Props.BLOCKS[i], Vector3(sin(a) * 12.5, -0.34, -cos(a) * 12.5), 6.5 * h, -a); Props.cheap(b)
	add_child(_embers(70, Vector3(4.5, 0.1, 2.5), 0.035)); 
	for i in 10:
		var a := i * TAU / 10; var f := _flame(); f.position = Vector3(cos(a) * 2.02, -0.1, sin(a) * 2.02); add_child(f)
	holder = Node3D.new(); add_child(holder)
func _embers(n: int, area: Vector3, sz: float) -> CPUParticles3D:
	var p := CPUParticles3D.new(); p.amount = n; p.lifetime = 4.0; p.preprocess = 4.0; p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; p.emission_box_extents = area; p.direction = Vector3(0.25, 1, 0); p.spread = 25; p.gravity = Vector3(0, 0.25, 0); p.initial_velocity_min = 0.5; p.initial_velocity_max = 1.5
	var g := Gradient.new(); g.set_color(0, Color("ffd257")); g.set_color(1, Color(1, 0.2, 0, 0)); p.color_ramp = g; p.mesh = Look.puff(sz * 2.4)
	return p
func _flame() -> CPUParticles3D:
	var p := _embers(20, Vector3(0.26, 0, 0.1), 0.15); p.lifetime = 0.65; p.preprocess = 1.0; p.initial_velocity_min = 0.5; p.initial_velocity_max = 1.1
	var c := Curve.new(); c.add_point(Vector2(0, 1)); c.add_point(Vector2(1, 0.1)); p.scale_amount_curve = c; var g := Gradient.new(); g.set_color(0, Color(1, 0.6, 0.18, 0.5)); g.set_color(1, Color(0.9, 0.12, 0.02, 0)); p.color_ramp = g
	return p
var shown := {}
func show_fighter(avatar: int, weapon: String) -> void:
	for c in holder.get_children(): c.queue_free()
	var f := Look.fighter(Color("ff8a2a"), weapon, avatar); shown = f; f.root.position.y = 1.1; holder.add_child(f.root)
func _process(dt: float) -> void:
	if not shown.is_empty() and is_instance_valid(shown.root): Look.grip(shown)
	spin = lerpf(spin, 0.0, dt * 0.4); holder.rotation.y = -PI / 2 + 0.55 + spin
func take_photos() -> void:
	if not icons.is_empty() or DisplayServer.get_name() == "headless": return
	var v := SubViewport.new(); v.size = Vector2i(300, 170); v.transparent_bg = true; v.own_world_3d = true; v.msaa_3d = Viewport.MSAA_4X; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS; add_child(v)
	var c := Camera3D.new(); c.projection = Camera3D.PROJECTION_ORTHOGONAL; v.add_child(c); c.position = Vector3(0.15, 0.55, 2.0); c.look_at_from_position(c.position, Vector3(0.12, 0, 0))
	var e := WorldEnvironment.new(); e.environment = Environment.new(); e.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.environment.ambient_light_color = Color("ffe9d0"); e.environment.ambient_light_energy = 1.1; v.add_child(e)
	var l := DirectionalLight3D.new(); l.rotation = Vector3(-0.9, 0.6, 0); l.light_energy = 2.2; v.add_child(l)
	for id in Look.WEAPONS:
		var g := Look.gun(id); v.add_child(g); var b := Props.bounds(g); g.position = -b.get_center() + Vector3(0.12, 0, 0); c.size = maxf(b.size.y, b.size.x * 0.57) * 1.25
		for k in 2: await RenderingServer.frame_post_draw
		icons[id] = ImageTexture.create_from_image(v.get_texture().get_image()); g.queue_free(); await get_tree().process_frame
	v.queue_free(); icons_ready.emit()
