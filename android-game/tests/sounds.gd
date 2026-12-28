extends SceneTree
## Checks every generated sound: audible, unclipped, click-free, and tonal rather than breathy noise.
func _init() -> void:
	var bad := 0
	var began := Time.get_ticks_msec()
	var bank: Dictionary = SoundBank.make()
	print("made in %d ms" % (Time.get_ticks_msec() - began))
	for id in bank:
		var d: PackedByteArray = bank[id].data; var n := d.size() / 2; var peak := 0; var cross := 0; var last := 0; var jump := 0
		for i in n:
			var v := d.decode_s16(i * 2); peak = maxi(peak, absi(v)); if (v < 0) != (last < 0): cross += 1
			if i == 0 or i == n - 1: jump = maxi(jump, absi(v))
			last = v
		# White noise crosses zero about half the time; these should not come close.
		var rough := float(cross) / n
		var ok := peak > 6000 and peak < 32700 and jump < 1500 and rough < 0.36
		if not ok: bad += 1
		print("%s %-8s %.2fs peak %.2f roughness %.2f" % ["ok  " if ok else "BAD ", id, float(n) / SoundBank.RATE, peak / 32767.0, rough])
	quit(bad)
