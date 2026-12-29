extends Node
## Player choices, kept on this phone only.
const PATH := "user://settings.json"
var data := {"name": "", "avatar": 0, "host": "", "port": 47800, "primary": "m416", "secondary": "m1911", "perk": "sprinter", "ability": "emp_blast",
	"left_handed": false, "aim_assist": true, "stick_size": 1.0, "sound": 0.8, "music": 0.5, "vibrate": true, "quality": 1, "res": 1, "fps": 1, "auto_res": true, "show_fps": false, "tuned": false, "arena": 0, "play": "3d", "view3d": 0, "ar_style": 0, "look_speed": 1.0, "layout": {}, "hud_alpha": 0.85, "ar_notice": false, "xp": 0, "matches": 0, "wins": 0, "kills": 0}

func _ready() -> void:
	if FileAccess.file_exists(PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if d is Dictionary:
			for k in data:
				if d.has(k) and (typeof(d[k]) == typeof(data[k]) or (d[k] is float and data[k] is int)):
					data[k] = int(d[k]) if data[k] is int else d[k]
	for k in ["primary", "secondary"]: if not Look.WEAPONS.has(data[k]): data[k] = "m416" if k == "primary" else "m1911"
	if data.name == "": data.name = "Pilot%d" % randi_range(100, 999)
## 0 for a light phone, 1 for a normal one, 2 for a strong one, from its memory, processor and graphics chip.
static func phone_class(gb: float, cores: int, gpu: String) -> int:
	var g := gpu.to_lower(); var has := func(list: Array) -> bool: return list.any(func(w): return g.contains(w))
	if gb < 3.4 or cores < 6 or has.call(["mali-4", "mali-t", "mali-g31", "mali-g51", "mali-g52", "mali-g57", "powervr", "adreno (tm) 3", "adreno (tm) 4", "adreno (tm) 5", "adreno (tm) 610", "adreno (tm) 612"]): return 0
	if gb > 7.0 and has.call(["adreno (tm) 66", "adreno (tm) 68", "adreno (tm) 69", "adreno (tm) 7", "adreno (tm) 8", "mali-g77", "mali-g78", "mali-g710", "mali-g715", "mali-g720", "immortalis", "xclipse"]): return 2
	return 1
## Picks settings for this phone. Runs once, and again when the player asks for it.
func tune() -> void:
	var c := phone_class(OS.get_memory_info().get("physical", 4 << 30) / 1073741824.0, OS.get_processor_count(), RenderingServer.get_video_adapter_name())
	data.quality = c; data.res = [0, 1, 1][c]; data.fps = 1; data.auto_res = true; put("tuned", true)
func put(key: String, value) -> void:
	data[key] = value
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(data))
func level() -> int: return 1 + int(sqrt(data.xp / 100.0))
