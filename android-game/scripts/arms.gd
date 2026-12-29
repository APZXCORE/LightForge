class_name Arms
extends SkeletonModifier3D
## Puts both hands on the gun after the animation has posed the body.
var gun: Node3D
var grips := [Vector3.ZERO, Vector3.ZERO]
var ids := []
## Per hand: [index knuckle, little knuckle, middle knuckle, [finger joints, trigger finger first]].
var hands := []
## Gives both naming styles one short form: "Wrist.R" and "RightHand" both become "wristr".
static func short(bone: String) -> String:
	var n := bone.to_lower().replace("_", "").replace(".", "")
	for s in ["right", "left"]:
		if n.begins_with(s):
			n = n.trim_prefix(s).replace("little", "pinky").replace("proximal", "1").replace("intermediate", "2").replace("distal", "3")
			return ("wrist" if n == "hand" else n) + s[0]
	return n
func set_up(bones: Skeleton3D) -> bool:
	for side in ["r", "l"]:
		var found := [-1, -1, -1]
		for i in bones.get_bone_count():
			var n := short(bones.get_bone_name(i))
			for k in 3: if n == ["upperarm", "lowerarm", "wrist"][k] + side: found[k] = i
		if -1 in found: return false
		ids.append(found)
		var h := {}
		for i in bones.get_bone_count():
			var n := short(bones.get_bone_name(i))
			for f in ["index", "middle", "ring", "pinky"]: for k in range(1, 4): if n == "%s%d%s" % [f, k, side]: h[f + str(k)] = i
		hands.append(h if h.size() == 12 else {})
	return true
func _process_modification_with_delta(_dt: float) -> void:
	var bones := get_skeleton()
	if bones == null or gun == null or not gun.is_inside_tree() or ids.size() < 2: return
	var into := bones.global_transform.affine_inverse() * gun.global_transform
	for s in 2:
		var a: int = ids[s][0]; var b: int = ids[s][1]; var c: int = ids[s][2]
		var up := bones.get_bone_global_pose(a); var low := bones.get_bone_global_pose(b); var tip := bones.get_bone_global_pose(c)
		# Right hand: fingers forward, palm against the grip. Left hand: palm up under the fore-end.
		var fwd := (into.basis * ([Vector3(0.9, -0.42, 0), Vector3(0.62, 0.12, 0.78)][s] as Vector3)).normalized(); var palm := (into.basis * ([Vector3(0, 0, -1), Vector3(0, 1, 0)][s] as Vector3)).normalized(); palm = (palm - fwd * palm.dot(fwd)).normalized()
		var unit := into.basis.x.length(); var want: Vector3 = into * grips[s] - fwd * 0.075 * unit - palm * 0.03 * unit; var l1 := up.origin.distance_to(low.origin); var l2 := low.origin.distance_to(tip.origin); var to := want - up.origin; var d := clampf(to.length(), absf(l1 - l2) + 0.001, (l1 + l2) * 0.995); var dir := to.normalized()
		# Elbows hang down and slightly out.
		var pole := Vector3(-0.55 if s == 0 else 0.55, -1.0, -0.15); pole = (pole - dir * pole.dot(dir)).normalized()
		var along := (l1 * l1 + d * d - l2 * l2) / (2.0 * d); var elbow := up.origin + dir * along + pole * sqrt(maxf(0.0, l1 * l1 - along * along))
		_swing(bones, a, low.origin - up.origin, elbow - up.origin)
		low = bones.get_bone_global_pose(b); tip = bones.get_bone_global_pose(c); _swing(bones, b, tip.origin - low.origin, up.origin + dir * d - low.origin)
		if not hands[s].is_empty(): _grasp(bones, c, hands[s], fwd, palm, s == 0)
## Turns the wrist to face the gun, then bends each finger around it.
func _grasp(bones: Skeleton3D, wrist: int, h: Dictionary, fwd: Vector3, palm: Vector3, trigger: bool) -> void:
	var w := bones.get_bone_global_pose(wrist); var at := w.origin; var f0 := (bones.get_bone_global_pose(h.middle1).origin - at).normalized(); var across := (bones.get_bone_global_pose(h.index1).origin - bones.get_bone_global_pose(h.pinky1).origin)
	across -= f0 * across.dot(f0)
	if across.length() < 0.00001 or f0.length() < 0.5: return
	across = across.normalized(); var p0 := f0.cross(across) * (1.0 if trigger else -1.0); var side := palm.cross(fwd) * (1.0 if trigger else -1.0)
	var was := Basis(f0, across, p0 if trigger else p0).orthonormalized(); var now := Basis(fwd, side, palm).orthonormalized()
	if absf(was.determinant()) < 0.5 or absf(now.determinant()) < 0.5: return
	w.basis = now * was.inverse() * w.basis; bones.set_bone_global_pose(wrist, w)
	var hinge := fwd.cross(palm).normalized()
	for f in ["index", "middle", "ring", "pinky"]:
		for k in range(1, 4):
			var i: int = h[f + str(k)]; var p := bones.get_bone_global_pose(i); var bend := deg_to_rad((22.0 if k == 1 else 34.0) if trigger and f == "index" else [0.0, 62.0, 68.0, 48.0][k])
			p.basis = Basis(hinge, bend) * p.basis; bones.set_bone_global_pose(i, p)
func _swing(bones: Skeleton3D, i: int, from: Vector3, to: Vector3) -> void:
	if from.length() < 0.0001 or to.length() < 0.0001: return
	var p := bones.get_bone_global_pose(i); p.basis = Basis(Quaternion(from.normalized(), to.normalized())) * p.basis; bones.set_bone_global_pose(i, p)
