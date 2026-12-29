extends Node
## Taps every button and text box on the front screens with touch events, as a phone does.
## Run: godot --path android-game res://tests/taps.tscn -- --as-phone
var main: Node
var bad := 0
func _ready() -> void:
	await get_tree().create_timer(0.5).timeout
	main = load("res://main.tscn").instantiate(); get_tree().root.add_child(main)
	if main.get_script() == null or not main.has_method("home"): print("TAPS: the game did not load"); get_tree().quit(1); return
	for i in 2000:
		await get_tree().process_frame
		if main.ready_to_go and main.get_children().all(func(c): return not c is Intro): break
	Prefs.data.fps = 0; var n := 0
	for page in ["home", "settings", "_report"]:
		for kind in ["LineEdit", "Button"]:
			await _open(page); var count: int = main.screen.find_children("*", kind, true, false).size()
			for i in count:
				await _open(page); var all: Array = main.screen.find_children("*", kind, true, false)
				if i >= all.size(): continue
				var c: Control = all[i]
				if not c.is_visible_in_tree() or c.get("text") == "CONNECT": continue
				await _tap(c); n += 1; _leak(page + " " + str(c.get("text") if is_instance_valid(c) else i))
	for q in 4:
		for res in 3: Prefs.data.quality = q; Prefs.data.res = res; main._quality(); await get_tree().process_frame; _leak("quality %d, resolution %d" % [q, res])
	print("TAPS %d done, %d problems" % [n, bad]); get_tree().quit(1 if bad else 0)
func _open(page: String) -> void: main.call(page); await get_tree().process_frame; await get_tree().process_frame
func _tap(c: Control) -> void:
	var p: Vector2 = c.get_viewport().get_final_transform() * c.get_global_rect().get_center()
	for down in [true, false]:
		var t := InputEventScreenTouch.new(); t.index = 0; t.position = p; t.pressed = down; Input.parse_input_event(t)
		await get_tree().process_frame; await get_tree().process_frame
## Phones must never mix smooth edges with a scaled picture or picture effects.
func _leak(where: String) -> void:
	var env: Environment = main.stage.get_node("Env").environment; var v := get_viewport()
	if v.msaa_3d != Viewport.MSAA_DISABLED and (v.scaling_3d_scale < 1.0 or env.adjustment_enabled or env.glow_enabled): bad += 1; print("LEAKS at ", where)
