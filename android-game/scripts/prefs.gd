extends Node
## Player choices, kept on this phone only.
const PATH := "user://settings.json"
var data := {"name": "", "avatar": 0, "host": "", "port": 47800, "primary": "m416", "secondary": "m1911", "perk": "sprinter", "ability": "emp_blast",
	"left_handed": false, "aim_assist": true, "stick_size": 1.0, "sound": 0.8, "music": 0.5, "vibrate": true, "quality": 1, "arena": 0, "play": "3d", "view3d": 0, "ar_style": 0, "look_speed": 1.0, "layout": {}, "hud_alpha": 0.85, "ar_notice": false, "xp": 0, "matches": 0, "wins": 0, "kills": 0}

func _ready() -> void:
	if FileAccess.file_exists(PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if d is Dictionary:
			for k in data:
				if d.has(k) and (typeof(d[k]) == typeof(data[k]) or (d[k] is float and data[k] is int)):
					data[k] = int(d[k]) if data[k] is int else d[k]
	for k in ["primary", "secondary"]: if not Look.WEAPONS.has(data[k]): data[k] = "m416" if k == "primary" else "m1911"
	if data.name == "": data.name = "Pilot%d" % randi_range(100, 999)
func put(key: String, value) -> void:
	data[key] = value
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(data))
func level() -> int: return 1 + int(sqrt(data.xp / 100.0))
