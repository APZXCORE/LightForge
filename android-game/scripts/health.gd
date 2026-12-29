extends Node
## Notices when the last run ended by itself, turns the graphics down, and keeps what is needed to explain it.
## Nothing is sent anywhere: the player can read or copy the report.
const PATH := "user://health.json"
const RENDER := "user://renderer.cfg"
var data := {"running": false, "at": "", "falls": 0, "last": "", "version": "", "asking": false}
var fell := false

func _ready() -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
	if d is Dictionary: for k in data: if d.has(k): data[k] = int(d[k]) if k == "falls" else d[k]
	var version: String = ProjectSettings.get_setting("application/config/version")
	if data.version != version: data.version = version; data.falls = 0; data.asking = false
	elif data.running and OS.has_feature("mobile"):
		fell = true; data.falls += 1; data.last = data.at
		if vulkan(): use_vulkan(false)
	data.running = true; mark("starting")
func _save() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(data))
func mark(at: String) -> void: data.at = at; _save()
func bye() -> void: data.running = false; _save()
func forgive() -> void: data.falls = 0; fell = false; _save()
## One fall turns the effects down; a second also leaves the 3D fighter out of the menus.
func lite() -> bool: return data.falls > 0
func bare() -> bool: return data.falls > 1
func _notification(w: int) -> void:
	# Android may end a paused app whenever it likes, which is not a crash.
	if w == NOTIFICATION_APPLICATION_PAUSED or w == NOTIFICATION_EXIT_TREE: bye()
	elif w == NOTIFICATION_APPLICATION_RESUMED and data.at != "": data.running = true; _save()

# ---- Renderer: OpenGL for 3D, Vulkan only for AR, which needs it ----
func vulkan() -> bool: return RenderingServer.get_current_rendering_method() == "mobile"
func use_vulkan(on: bool) -> void:
	if not on: DirAccess.remove_absolute(RENDER); return
	var f := FileAccess.open(RENDER, FileAccess.WRITE)
	if f: f.store_string("[rendering]\nrenderer/rendering_method.mobile=\"mobile\"\n")
func restart() -> void:
	bye()
	if Engine.has_singleton("AndroidRuntime"):
		var act = Engine.get_singleton("AndroidRuntime").getActivity(); var phoenix = JavaClassWrapper.wrap("org.godotengine.godot.utils.ProcessPhoenix")
		if act and phoenix: phoenix.triggerRebirth(act); await get_tree().create_timer(1.5).timeout
	get_tree().quit()

## Shown by itself after a fall. If asking Android ever ends the game, the next start does not ask again.
func report() -> String:
	var v := RenderingServer.get_video_adapter_name()
	var out := "LIGHTFORGE %s\n%s, Android %s\nGraphics: %s, %s\nStopped while: %s\n" % [data.version, OS.get_model_name(), OS.get_version(), v, "Vulkan" if vulkan() else "OpenGL", data.last if data.last != "" else "it has not stopped by itself"]
	if fell and not data.asking: data.asking = true; _save(); out += reason() + "\n"; data.asking = false; _save()
	var logs := Array(DirAccess.get_files_at("user://logs")).filter(func(f): return f != "godot.log"); logs.sort()
	if fell and not logs.is_empty(): out += "\nLast messages:\n" + "\n".join(FileAccess.get_file_as_string("user://logs/" + logs[-1]).split("\n").slice(-14))
	return out
func reason() -> String:
	if not Engine.has_singleton("AndroidRuntime"): return ""
	var act = Engine.get_singleton("AndroidRuntime").getActivity()
	if act == null or int(OS.get_version().get_slice(".", 0)) < 11: return ""
	var boss = act.getSystemService("activity")
	if boss == null: return ""
	var past = boss.getHistoricalProcessExitReasons(act.getPackageName(), 0, 1)
	if past == null or past.size() == 0: return ""
	var e = past.get(0); var n := int(e.getReason()); var why = e.getDescription()
	return "Android says: %s%s" % [{1: "closed normally", 2: "ended by a signal", 3: "the phone ran out of memory", 4: "crash in app code", 5: "crash in native code", 6: "stopped responding", 10: "closed by the user", 13: "ended by the system"}.get(n, "reason %d" % n), " (%s)" % why if why is String and why != "" else ""] + "\nMemory: %d MB" % (int(e.getRss()) / 1024) + _trace(e)
## The readable words of the crash record Android keeps: the error, and which libraries were running.
func _trace(e) -> String:
	if int(OS.get_version().get_slice(".", 0)) < 13: return ""
	var from = e.getTraceInputStream()
	if from == null: return ""
	var raw = from.readAllBytes(); from.close()
	if not raw is PackedByteArray: return ""
	var words := []; var word := ""
	for b in raw.slice(0, 120000):
		if b >= 32 and b < 127: word += char(b)
		else:
			if word.length() > 7 and not word in words and ["bort", "rror", "SIG", ".so", "xception", "java", "godot"].any(func(k): return word.contains(k)): words.append(word.left(150))
			word = ""
	return "\nCrash record:\n" + "\n".join(words.slice(0, 16))
