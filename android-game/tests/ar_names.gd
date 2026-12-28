extends SceneTree
## Every PocketAR name used by scripts/ar.gd must exist in the installed library.
func _init() -> void:
	var bad := 0; var src := FileAccess.get_file_as_string("res://scripts/ar.gd"); var seen := {}
	if not ClassDB.class_exists("PocketAR"): print("BAD PocketAR class missing"); quit(1); return
	var all := ClassDB.class_get_integer_constant_list("PocketAR")
	for m in RegEx.create_from_string("pk\\(\"([A-Z_]+)\"\\)").search_all(src): seen[m.get_string(1)] = 1
	for n in seen: if n not in all: bad += 1; print("BAD constant ", n)
	var v: Control = load("res://addons/pocketar/ar_view.tscn").instantiate(); var k: Dictionary = v.get_script().get_script_constant_map()
	if not k.has("Backend") or not k.Backend.has("ARCORE"): bad += 1; print("BAD Backend.ARCORE")
	for n in ["screen_pressed", "session_state_changed", "tracking_reason_changed", "session_generation_changed"]: if not v.has_signal(n): bad += 1; print("BAD signal ", n)
	for n in ["raycast", "create_anchor", "create_anchor_from_hit", "remove_anchor", "add_anchor_node", "world_to_screen"]: if not v.has_method(n): bad += 1; print("BAD method ", n)
	for n in ["plane_finding_mode", "handle_presses", "backend", "composition", "camera", "scene_root", "session_state", "tracking_reason"]: if not n in v: bad += 1; print("BAD property ", n)
	print("AR names checked: %d constants, %d problems" % [seen.size(), bad]); if bad: print(all)
	v.free(); quit(bad)
