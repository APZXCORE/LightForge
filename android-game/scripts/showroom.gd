class_name Showroom
extends Node3D
## The lobby stage: your fighter on a burning platform. Drag to spin.
static var icons := {}
var holder: Node3D
var spin := 0.0
func _ready() -> void:
	position = Vector3(0, 300, 0)
	# The hangar is a photograph (Poly Haven, CC0), so it stays sharp and costs a phone almost nothing.
	var photo := StandardMaterial3D.new(); photo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; photo.disable_fog = true; photo.disable_receive_shadows = true; photo.albedo_texture = load("res://assets/brand/hangar.jpg"); photo.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	wall = QuadMesh.new(); Look.part(self, wall, photo, Vector3(0, 1.45, -14)); _fit(); get_viewport().size_changed.connect(_fit)
	var iron := Look.metal(Color("161314"), 0.38)
	Look.part(self, Look.tube(1.25, 1.42, 0.16, 48), iron, Vector3(0, -0.08, 0)); Look.part(self, Look.ring(1.27, 0.018), Look.glow(Color("d3202c"), 2.4), Vector3(0, 0.0, 0)); Look.part(self, Look.ring(0.9, 0.006), Look.glow(Color("a8141f"), 1.3), Vector3(0, 0.004, 0))
	for x in [[Vector3(2.2, 2.9, 3.6), Color("fff0e6"), 5.0, 8.0], [Vector3(-2.6, 2.4, -1.8), Color("ff2f3a"), 7.0, 6.0], [Vector3(2.6, 2.6, -1.8), Color("ffd9c8"), 5.0, 6.0]]:
		var o := OmniLight3D.new(); o.position = x[0]; o.light_color = x[1]; o.light_energy = x[2]; o.omni_range = x[3]; add_child(o)
	add_child(_embers(16 if Health.lite() else 40, Vector3(4.5, 0.1, 2.5), 0.02)); 
	holder = Node3D.new(); add_child(holder)
var wall: QuadMesh
## Fills the screen behind the fighter on any phone shape. The camera sits 6.6 m in front of the stage at 38 degrees.
func _fit() -> void:
	var v := get_viewport().get_visible_rect().size; var tall := 2.0 * (14.0 + 6.6) * tan(deg_to_rad(19.0)) * 1.12; wall.size = Vector2(16, 9) / 9.0 * tall * maxf(1.0, v.x / maxf(v.y, 1.0) / (16.0 / 9.0))
## One mesh per size; the emitters used to carry a copy each.
var puffs := {}
func _soft(size: float) -> QuadMesh:
	if not puffs.has(size): puffs[size] = Look.puff(size)
	return puffs[size]
func _embers(n: int, area: Vector3, sz: float) -> CPUParticles3D:
	var p := CPUParticles3D.new(); p.amount = n; p.lifetime = 4.0; p.preprocess = 4.0; p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; p.emission_box_extents = area; p.direction = Vector3(0.25, 1, 0); p.spread = 25; p.gravity = Vector3(0, 0.25, 0); p.initial_velocity_min = 0.5; p.initial_velocity_max = 1.5
	var g := Gradient.new(); g.set_color(0, Color("ff6a5c")); g.set_color(1, Color(1, 0.2, 0, 0)); p.color_ramp = g; p.mesh = _soft(sz * 2.4)
	return p
var shown := {}
func show_fighter(avatar: int, weapon: String) -> void:
	for c in holder.get_children(): c.queue_free()
	var f := Look.fighter(Color("d3202c"), weapon, avatar); shown = f; f.root.position.y = 1.1; holder.add_child(f.root)
func _process(dt: float) -> void:
	if not shown.is_empty() and is_instance_valid(shown.root): Look.grip(shown)
	spin = lerpf(spin, 0.0, dt * 0.4); holder.rotation.y = -PI / 2 + 0.55 + spin
static func icon(id: String) -> Texture2D:
	var path := "res://assets/icons/%s.png" % id
	if not icons.has(id) and ResourceLoader.exists(path): icons[id] = load(path)
	return icons.get(id)
