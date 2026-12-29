extends SceneTree
## Checks which settings real phones would get.   godot --headless --path android-game -s res://tests/phones.gd
func _init() -> void:
	var P = load("res://scripts/prefs.gd"); var bad := 0
	for x in [["Redmi 9A", 1.8, 8, "PowerVR Rogue GE8320", 0], ["Galaxy A12", 3.7, 8, "PowerVR Rogue GE8320", 0], ["Redmi Note 8", 3.6, 8, "Adreno (TM) 610", 0], ["Galaxy A14 5G", 3.6, 8, "Mali-G57", 0], ["Redmi Note 10 Pro", 5.6, 8, "Adreno (TM) 618", 1], ["Pixel 6a", 5.5, 8, "Mali-G78", 1], ["Poco F3", 7.4, 8, "Adreno (TM) 650", 1], ["Galaxy S21", 7.3, 8, "Mali-G78", 2], ["OnePlus 9", 7.4, 8, "Adreno (TM) 660", 2], ["Galaxy S24", 7.5, 8, "Adreno (TM) 750", 2], ["Pixel 8", 7.6, 9, "Mali-G715", 2], ["Unknown", 5.0, 8, "", 1]]:
		var got: int = P.phone_class(x[1], x[2], x[3]); if got != x[4]: bad += 1
		print("%s %-18s class %d" % ["ok  " if got == x[4] else "BAD ", x[0], got])
	quit(bad)
