class_name Intro
extends CanvasLayer
## Opening: the APZX CORE mark, then the LIGHTFORGE logo over a bar that tracks real loading.
var box := Control.new()
var mark := TextureRect.new()
var by := Label.new()
var logo := TextureRect.new()
var bar := Control.new()
var say := Label.new()
var flash := ColorRect.new()
var got := 0.0
var shown := 0.0
var hurry := false
var tune: AudioStreamPlayer
signal over

func _ready() -> void:
	layer = 50; add_child(box); box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.gui_input.connect(func(e): if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed: hurry = true)
	var bg := ColorRect.new(); bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; box.add_child(bg)
	var s := Shader.new(); s.code = """shader_type canvas_item;
float h(vec2 p){ return fract(sin(dot(p, vec2(41.3, 89.1))) * 4375.5); }
float n(vec2 p){ vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment(){
	vec2 p = vec2(UV.x * 5.0, UV.y * 3.0 + TIME * 0.22); float smoke = n(p + n(p * 1.7 - TIME * 0.12)) * 0.65 + n(p * 2.6) * 0.35;
	float low = smoothstep(0.35, 1.05, UV.y); COLOR = vec4(mix(vec3(0.018, 0.008, 0.010), vec3(0.42, 0.02, 0.04), low * smoke), 1.0);
}"""
	bg.material = ShaderMaterial.new(); bg.material.shader = s
	var sparks := CPUParticles2D.new(); sparks.amount = 36; sparks.lifetime = 5.0; sparks.preprocess = 5.0; sparks.position = Vector2(640, 760); sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE; sparks.emission_rect_extents = Vector2(760, 10); sparks.direction = Vector2(0.2, -1); sparks.spread = 18; sparks.gravity = Vector2(0, -14); sparks.initial_velocity_min = 50; sparks.initial_velocity_max = 150; sparks.scale_amount_min = 1.5; sparks.scale_amount_max = 3.5
	var g := Gradient.new(); g.set_color(0, Color("ff5a4a")); g.set_color(1, Color(0.7, 0.02, 0.05, 0)); sparks.color_ramp = g; box.add_child(sparks)
	_place(mark, "res://assets/brand/apzx.png", Vector2(690, 460), -34); _place(logo, "res://assets/brand/lightforge.png", Vector2(1000, 432), -46)
	by.text = "P R E S E N T S"; by.add_theme_font_override("font", load("res://assets/fonts/title.ttf")); by.add_theme_font_size_override("font_size", 30); by.add_theme_color_override("font_color", Color("d6cfcd")); by.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; by.set_anchors_and_offsets_preset(Control.PRESET_CENTER); by.offset_left = -400; by.offset_right = 400; by.offset_top = 196; by.offset_bottom = 240; by.modulate.a = 0; box.add_child(by)
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM); bar.offset_left = -330; bar.offset_right = 330; bar.offset_top = -92; bar.offset_bottom = -74; bar.modulate.a = 0; bar.draw.connect(_blade); box.add_child(bar)
	say.add_theme_font_override("font", load("res://assets/fonts/heavy.woff2")); say.add_theme_font_size_override("font_size", 24); say.add_theme_color_override("font_color", Color("b9adab")); say.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; say.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM); say.offset_left = -400; say.offset_right = 400; say.offset_top = -64; say.offset_bottom = -30; say.modulate.a = 0; box.add_child(say)
	flash.color = Color(0.75, 0.03, 0.06, 0); flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); flash.mouse_filter = Control.MOUSE_FILTER_IGNORE; box.add_child(flash)
func _place(t: TextureRect, path: String, sz: Vector2, up: float) -> void:
	t.texture = load(path); t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; t.mouse_filter = Control.MOUSE_FILTER_IGNORE; t.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	t.offset_left = -sz.x / 2; t.offset_right = sz.x / 2; t.offset_top = up - sz.y / 2; t.offset_bottom = up + sz.y / 2; t.pivot_offset = sz / 2; t.modulate.a = 0; box.add_child(t)
## A sword that heats up from the hilt as things load.
func _blade() -> void:
	var w := bar.size.x; var m := bar.size.y / 2; var x := w * shown
	var edge := func(at: float) -> float: return m * clampf((w - at) / 46.0, 0.0, 1.0) * 0.62
	bar.draw_colored_polygon(PackedVector2Array([Vector2(0, m * 0.38), Vector2(w - 46, m * 0.38), Vector2(w, m), Vector2(w - 46, m * 1.62), Vector2(0, m * 1.62)]), Color("2b1e1f"))
	if x > 2.0: var e: float = edge.call(x); var k := minf(x, w - 46); bar.draw_colored_polygon(PackedVector2Array([Vector2(0, m * 0.38), Vector2(k, m * 0.38), Vector2(x + 0.01, m - e), Vector2(x + 0.02, m + e + 0.01), Vector2(k, m * 1.62), Vector2(0, m * 1.62)]), Color("d3202c"))
	bar.draw_line(Vector2(0, m), Vector2(maxf(x - 6, 0), m), Color("ff9d92"), 1.5); bar.draw_rect(Rect2(-8, -5, 8, m * 2 + 10), Color("b8b3b2")); bar.draw_rect(Rect2(-44, m - 4, 36, 8), Color("5b4a49"))
func _process(dt: float) -> void: shown = move_toward(shown, got, dt * (3.0 if hurry else 0.9)); bar.queue_redraw()
func step(name: String, part: float) -> void: say.text = name; got = part
func _wait(sec: float) -> void:
	var left := sec
	while left > 0.0: left -= get_process_delta_time() * (5.0 if hurry else 1.0); await get_tree().process_frame
func play() -> void:
	tune = AudioStreamPlayer.new(); tune.stream = Sfx.opening; add_child(tune); tune.volume_db = linear_to_db(maxf(Prefs.data.music * 0.7, 0.0001)); if Prefs.data.music > 0.0: tune.play()
	mark.scale = Vector2.ONE * 1.07; var a := create_tween().set_parallel(); a.tween_property(mark, "modulate:a", 1.0, 0.7); a.tween_property(mark, "scale", Vector2.ONE, 2.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC); a.tween_property(by, "modulate:a", 1.0, 0.7).set_delay(0.7)
	await _wait(2.3); a.kill()
	var b := create_tween().set_parallel(); b.tween_property(mark, "modulate:a", 0.0, 0.35); b.tween_property(by, "modulate:a", 0.0, 0.35)
	await _wait(0.4); logo.scale = Vector2.ONE * 1.5
	var c := create_tween().set_parallel(); c.tween_property(logo, "modulate:a", 1.0, 0.16); c.tween_property(logo, "scale", Vector2.ONE, 0.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC); c.tween_property(flash, "color:a", 0.55, 0.05).set_delay(0.28); c.chain().tween_property(flash, "color:a", 0.0, 0.7)
	for x in [bar, say]: c.tween_property(x, "modulate:a", 1.0, 0.4)
	await _wait(1.6); over.emit(); over_done = true
var over_done := false
func finish() -> void:
	if not over_done: await over
	while shown < 0.995: await get_tree().process_frame
	await _wait(0.25); var t := create_tween().set_parallel(); box.mouse_filter = Control.MOUSE_FILTER_IGNORE; t.tween_property(box, "modulate:a", 0.0, 0.45); t.tween_property(tune, "volume_db", -60.0, 1.6)
	t.chain().tween_callback(queue_free)
