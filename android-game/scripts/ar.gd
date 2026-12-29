class_name ArStage
extends Node
## All AR lives here, so another tracking library can replace PocketAR without touching the game.
signal placed(at: Transform3D, scale: float)
signal note(text: String)
signal tracking(ok: bool)
signal corners(points: Array)
const VIEW := "res://addons/pocketar/ar_view.tscn"
const WIDTH := [0.8, 1.8, 3.6]
var view: Control
var arena: Node3D
var holder: Node3D
var anchor
var step := "scan"
var marks: Array = []
var ghost: Node3D
var generation := -1
var ok := false
var shared := Transform3D.IDENTITY
## Inside: the arena surrounds the player and slides under them as they steer, like a VR game.
var inside := false
const INSIDE_SCALE := 0.62
const EYE := 1.45
var floor_y := 0.0

## On a computer, "-- --fake-ar" runs the same flow with a simulated camera.
static func pretend() -> bool: return OS.is_debug_build() and "--fake-ar" in OS.get_cmdline_user_args()
static func available() -> bool: return (OS.get_name() == "Android" or pretend()) and ResourceLoader.exists(VIEW) and ClassDB.class_exists("PocketAR")
## Vulkan is only on after the player picks AR, because the camera picture needs it.
static func ready() -> bool: return available() and (pretend() or Health.vulkan())
static func pk(name: String) -> int: return ClassDB.class_get_integer_constant("PocketAR", name)
func start(a: Node3D) -> void:
	arena = a
	view = load(VIEW).instantiate()
	var k: Dictionary = view.get_script().get_script_constant_map()
	view.backend = k.Backend.SYNTHETIC if pretend() else k.Backend.ARCORE
	view.set("plane_finding_mode", pk("PLANE_FINDING_HORIZONTAL"))
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.handle_presses = true
	# Soft even light, close to an ordinary room; PocketAR cannot measure the real one.
	var air := Environment.new(); air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; air.ambient_light_color = Color("dfe6f0"); air.ambient_light_energy = 0.75; view.environment = air
	add_child(view)
	view.screen_pressed.connect(_press); view.session_state_changed.connect(_state); view.tracking_reason_changed.connect(func(_r): _hint())
	view.session_generation_changed.connect(func(_g): if step == "play": step = "scan"; _drop(); note.emit("Tracking restarted. Place the arena again."))
	view.camera.near = 0.02; view.camera.far = 60.0
	holder = Node3D.new(); view.scene_root.add_child(holder)
	var sun := DirectionalLight3D.new(); sun.rotation = Vector3(-1.1, 0.5, 0); sun.light_energy = 1.1; view.scene_root.add_child(sun)
	ghost = Node3D.new(); view.scene_root.add_child(ghost); ghost.visible = false
	Look.part(ghost, Look.box(1, 0.004, 1), Look.beam(Look.ION, 0.25)); Look.part(ghost, Look.ring(0.5, 0.01), Look.beam(Look.ION))
	_hint()
func stop() -> void:
	if arena and arena.get_parent(): arena.get_parent().remove_child(arena)
	if anchor: view.remove_anchor(anchor)
	anchor = null
	if view: view.queue_free()
	view = null
func _hint() -> void:
	if view == null or step == "play": return
	if inside: note.emit("Point the phone around the room so it can find its place."); return
	if step == "corners": note.emit("Tap corner %d of the printed board" % (marks.size() + 1)); return
	note.emit({pk("INSUFFICIENT_LIGHT"): "It is too dark to track. Turn on a light.", pk("EXCESSIVE_MOTION"): "Move the phone more slowly.", pk("INSUFFICIENT_FEATURES"): "Aim at a surface with some texture."}.get(int(view.tracking_reason), "Move the phone slowly over a table or the floor, then tap to place the arena.") if ok else "Move the phone slowly over a table or the floor.")
func _state(s: int) -> void:
	if s == pk("PERMISSION_DENIED"): note.emit("Camera access is off. Allow it in Android Settings, or play in 3D view.")
	elif s == pk("NEEDS_INSTALL"): note.emit("Google Play Services for AR is needed. Install it, or play in 3D view.")
	elif s == pk("UNSUPPORTED"): note.emit("This phone does not support AR. Use 3D view.")
	elif s == pk("FAILED"): note.emit("AR could not start. Use 3D view.")
	var now := s == pk("TRACKING")
	if now and inside and step != "play": _enter()
	if now != ok: ok = now; tracking.emit(ok); _hint()
func begin_corners() -> void: marks.clear(); step = "corners"; _hint()
func begin_place() -> void: step = "scan"; _hint()
func _enter() -> void:
	step = "play"; floor_y = view.camera.global_position.y - EYE
	if arena.get_parent(): arena.get_parent().remove_child(arena)
	holder.add_child(arena)
	for g in arena.ground: g.visible = false
	note.emit(""); placed.emit(Transform3D.IDENTITY, INSIDE_SCALE)
func _process(_dt: float) -> void:
	# The compatibility renderer sorts depth the other way, which puts the test picture in front of everything.
	if view and pretend() and RenderingServer.get_current_rendering_method() == "gl_compatibility" and view.camera_quad: view.camera_quad.visible = false
	if not inside or step != "play" or view == null: return
	var c: Vector3 = view.camera.global_position; var me: Vector3 = arena.my_position() * INSIDE_SCALE
	arena.transform = Transform3D(Basis.from_scale(Vector3.ONE * INSIDE_SCALE), Vector3(c.x - me.x, floor_y - (arena.my_position().y - 1.1) * INSIDE_SCALE, c.z - me.z))
	if arena.drones.has(Net.me): arena.drones[Net.me].root.visible = false
func _press(point: Vector2, _ray: Dictionary) -> void:
	if step == "play": return
	var hits: Array = view.raycast(point, pk("ALIGNMENT_MASK_HORIZONTAL_UPWARD"))
	if hits.is_empty(): note.emit("No surface there yet. Keep moving the phone slowly."); return
	Sfx.play("tap")
	if step == "corners":
		marks.append(hits[0].pose.origin)
		Look.part(view.scene_root, Look.ball(0.006), Look.beam(Look.ION), hits[0].pose.origin)
		if marks.size() == 4: step = "wait"; corners.emit(marks.map(func(p): return [p.x, p.y, p.z])); note.emit("Checking alignment")
		else: _hint()
		return
	var pose: Transform3D = hits[0].pose
	var away: Vector3 = pose.origin - view.camera.global_position; away.y = 0
	_put(Transform3D(Basis.looking_at(away.normalized() if away.length() > 0.01 else Vector3.FORWARD, Vector3.UP), pose.origin), view.create_anchor_from_hit(hits[0]))
## The server returns shared = rotate_y(yaw) * local + offset; the arena belongs at the inverse of that.
func align(yaw: float, offset: Array) -> void:
	shared = Transform3D(Basis(Vector3.UP, yaw), Vector3(offset[0], offset[1], offset[2])).affine_inverse()
	_put(shared, view.create_anchor(shared))
func _put(at: Transform3D, a) -> void:
	if a == null: note.emit("Tracking slipped. Tap again."); step = "scan"; return
	_drop()
	anchor = a
	var node: Node3D = view.add_anchor_node(a)
	var s: float = WIDTH[Prefs.data.arena] / 41.0
	if arena.get_parent(): arena.get_parent().remove_child(arena)
	node.add_child(arena)
	arena.transform = a.transform.affine_inverse() * at * Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3.ZERO)
	step = "play"
	note.emit("")
	placed.emit(at, s)
func _drop() -> void:
	if anchor:
		if arena.get_parent(): arena.get_parent().remove_child(arena)
		view.remove_anchor(anchor)
	anchor = null
func project(p: Vector3) -> Vector2: return view.world_to_screen(p) if view else Vector2.INF
func camera() -> Camera3D: return view.camera
