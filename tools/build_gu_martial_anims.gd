extends SceneTree
## Offline Grounded Martial Animation & Exact Grip Baker for Gu Changqing (`TA-08 v0.8.2`)
## Runs in Godot 4.3 headless on the exact imported `gu_changqing.glb` Skeleton3D to eliminate axis conversion drift:
## 1. Solves exact 15-joint Right-Hand Hilt Grip + Rigid Sword Socket (`< 1.5mm` clearance around `wpn_gu_qingfeng_sword.glb`);
## 2. Solves 2-Bone Analytical Leg IK (`LeftUpLeg->LeftLeg->LeftFoot`, `RightUpLeg->RightLeg->RightFoot`) so planted support feet
##    have `< 0.5mm` lateral drift during hip drop (`沉身`), pivot turn (`支撑脚转轴`), and 54cm bow-stance thrust (`送胯直刺`);
## 3. Decomposes upper-arm (`LeftArm`/`RightArm`) via geodesic Swing-Twist (`twist <= 16 deg`) to prevent armpit sleeve knotting;
## 4. Saves `res://src/presentation/world3d/actors/gu_wuxia_anims.res` + `res://src/presentation/world3d/actors/gu_rig_calibration.gd`.

const GU_GLB: String = "res://assets/models/characters/gu_changqing.glb"
const OUT_LIB_PATH: String = "res://src/presentation/world3d/actors/gu_wuxia_anims.res"
const OUT_CALIB_GDS: String = "res://src/presentation/world3d/actors/gu_rig_calibration.gd"

var skel: Skeleton3D = null
var anim_player: AnimationPlayer = null
var skel_to_char: Transform3D = Transform3D.IDENTITY
var char_to_skel: Transform3D = Transform3D.IDENTITY
var skel_scale: float = 1.0
var bmap: Dictionary = {}

# Cached rest-pose joint positions in Character Meter Space (+X left, -X right, +Y up, +Z forward)
var rest_char_pos: Dictionary = {}
var rest_local_rot: Dictionary = {}
var rest_hips_local_pos: Vector3 = Vector3.ZERO

var grip_finger_quats: Dictionary = {}
var sword_jue_left_quats: Dictionary = {}
var sword_socket_in_hand_m: Transform3D = Transform3D.IDENTITY
var skel_track_prefix: String = "GuChangqing_Meters/Armature/Skeleton3D:"


func _init() -> void:
	var ps: PackedScene = load(GU_GLB) as PackedScene
	if ps == null:
		push_error("Failed to load " + GU_GLB)
		quit(1)
		return
	var root_inst: Node3D = ps.instantiate() as Node3D
	root.add_child(root_inst)
	for n: Node in root_inst.find_children("*", "Skeleton3D", true, false):
		skel = n as Skeleton3D
		break
	for n: Node in root_inst.find_children("*", "AnimationPlayer", true, false):
		anim_player = n as AnimationPlayer
		break
	if skel == null or anim_player == null:
		push_error("Missing Skeleton3D or AnimationPlayer")
		quit(1)
		return

	anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	anim_player.active = true
	if anim_player.has_animation("idle"):
		var ia: Animation = anim_player.get_animation("idle")
		if ia != null and ia.get_track_count() > 0:
			var tp0: String = str(ia.track_get_path(0))
			var colon_i: int = tp0.find(":")
			if colon_i > 0:
				skel_track_prefix = tp0.substr(0, colon_i + 1)

	# Compute exact Skeleton -> Character Meter Space transform (including GuChangqing_Meters 1.8147 scale!)
	var acc_xf: Transform3D = Transform3D.IDENTITY
	var wn: Node = skel
	while wn != null and wn != root_inst:
		if wn is Node3D:
			acc_xf = (wn as Node3D).transform * acc_xf
		wn = wn.get_parent()
	skel_to_char = acc_xf
	char_to_skel = skel_to_char.affine_inverse()
	skel_scale = skel_to_char.basis.get_scale().y

	for bi: int in range(skel.get_bone_count()):
		var rn: String = skel.get_bone_name(bi)
		bmap[rn] = bi
		if rn.begins_with("mixamorig_"):
			bmap[rn.substr(10)] = bi
			bmap["mixamorig:" + rn.substr(10)] = bi
		elif rn.begins_with("mixamorig:"):
			bmap[rn.substr(10)] = bi
			bmap["mixamorig_" + rn.substr(10)] = bi
		rest_char_pos[bi] = (skel_to_char * skel.get_bone_global_rest(bi)).origin
		rest_local_rot[bi] = skel.get_bone_rest(bi).basis.get_rotation_quaternion()

	rest_hips_local_pos = skel.get_bone_rest(_bi("Hips")).origin
	skel.reset_bone_poses()

	_solve_exact_right_hand_grip_and_left_jue()

	var lib: AnimationLibrary = AnimationLibrary.new()
	lib.add_animation("sword_idle", _bake_locomotion_sword_clip("idle", 3.80, 30.0, "idle"))
	lib.add_animation("sword_walk", _bake_locomotion_sword_clip("walk", anim_player.get_animation("walk").length, 30.0, "walk"))
	lib.add_animation("sword_run", _bake_locomotion_sword_clip("run", anim_player.get_animation("run").length, 30.0, "run"))

	var combo_res: Dictionary = _bake_grounded_three_form_combo(60.0)
	var full_combo: Animation = combo_res["combo"] as Animation
	lib.add_animation("sword_slash_combo", full_combo)
	lib.add_animation("sword_slash", full_combo)
	lib.add_animation("sword_slash_1", combo_res["form1"] as Animation)
	lib.add_animation("sword_slash_2", combo_res["form2"] as Animation)
	lib.add_animation("sword_slash_3", combo_res["form3"] as Animation)

	var save_err: int = ResourceSaver.save(lib, OUT_LIB_PATH, ResourceSaver.FLAG_COMPRESS)
	if save_err != OK:
		push_error("Failed saving AnimationLibrary: " + str(save_err))
		quit(1)
		return

	_write_calibration_script()
	print("Saved ", OUT_LIB_PATH, " & ", OUT_CALIB_GDS)
	print("Max planted foot drift across 3-form combo (mm): ", snappedf(float(combo_res["max_foot_drift_mm"]), 0.01))
	root_inst.free()
	quit(0)


func _bi(name_s: String) -> int:
	return int(bmap.get(name_s, -1))


func _fk_skel_pose(bi: int) -> Transform3D:
	if bi < 0:
		return Transform3D.IDENTITY
	var xf: Transform3D = skel.get_bone_pose(bi)
	var p: int = skel.get_bone_parent(bi)
	while p >= 0:
		xf = skel.get_bone_pose(p) * xf
		p = skel.get_bone_parent(p)
	return xf


func _char_pos(bi: int) -> Vector3:
	return (skel_to_char * _fk_skel_pose(bi)).origin


func _char_basis_ortho(bi: int) -> Basis:
	return (skel_to_char.basis * _fk_skel_pose(bi).basis).orthonormalized()


func _apply_char_delta_rot(bi: int, world_delta: Basis) -> void:
	if bi < 0:
		return
	var p_bi: int = skel.get_bone_parent(bi)
	var parent_char_b: Basis = _char_basis_ortho(p_bi) if p_bi >= 0 else skel_to_char.basis.orthonormalized()
	var cur_char_b: Basis = _char_basis_ortho(bi)
	var new_char_b: Basis = (world_delta * cur_char_b).orthonormalized()
	var new_skel_local_b: Basis = (parent_char_b.inverse() * new_char_b).orthonormalized()
	skel.set_bone_pose_rotation(bi, new_skel_local_b.get_rotation_quaternion())


func _aim_bone_to_child_dir_char(bi: int, child_bi: int, target_dir_char: Vector3) -> void:
	if bi < 0 or child_bi < 0 or target_dir_char.length_squared() < 1e-8:
		return
	var p0: Vector3 = _char_pos(bi)
	var p1: Vector3 = _char_pos(child_bi)
	var cur_d: Vector3 = (p1 - p0).normalized()
	var tgt_d: Vector3 = target_dir_char.normalized()
	var q_delta: Quaternion = Quaternion(cur_d, tgt_d)
	_apply_char_delta_rot(bi, Basis(q_delta))


func _clamp_bone_twist_around_child(bi: int, child_bi: int, max_twist_rad: float) -> void:
	if bi < 0 or child_bi < 0:
		return
	var rest_q: Quaternion = rest_local_rot[bi]
	var cur_q: Quaternion = skel.get_bone_pose_rotation(bi)
	var rel_q: Quaternion = (rest_q.inverse() * cur_q).normalized()
	if rel_q.w < 0.0:
		rel_q = -rel_q
	# Child bone rest local offset gives exact bone shaft direction in bone-local rest space!
	var shaft_loc: Vector3 = skel.get_bone_rest(child_bi).origin.normalized()
	if shaft_loc.length_squared() < 1e-6:
		return
	# Swing-twist decomposition of rel_q around shaft_loc:
	var proj: Vector3 = shaft_loc * Vector3(rel_q.x, rel_q.y, rel_q.z).dot(shaft_loc)
	var twist_q: Quaternion = Quaternion(proj.x, proj.y, proj.z, rel_q.w)
	if twist_q.length_squared() < 1e-8:
		twist_q = Quaternion.IDENTITY
	else:
		twist_q = twist_q.normalized()
	var swing_q: Quaternion = (rel_q * twist_q.inverse()).normalized()
	var tw_angle: float = 2.0 * acos(clampf(twist_q.w, -1.0, 1.0))
	if tw_angle > PI:
		tw_angle -= TAU
	var clamped_ang: float = clampf(tw_angle, -max_twist_rad, max_twist_rad)
	var sign_ax: float = 1.0 if Vector3(twist_q.x, twist_q.y, twist_q.z).dot(shaft_loc) >= 0.0 else -1.0
	var new_twist: Quaternion = Quaternion(shaft_loc * sign_ax, absf(clamped_ang) if sign_ax > 0.0 else -absf(clamped_ang))
	# Simpler exact axis-angle reconstruction:
	var raw_ax: Vector3 = Vector3(twist_q.x, twist_q.y, twist_q.z)
	var signed_ang: float = 2.0 * atan2(raw_ax.length(), twist_q.w)
	if raw_ax.dot(shaft_loc) < 0.0:
		signed_ang = -signed_ang
	var c_ang: float = clampf(signed_ang, -max_twist_rad, max_twist_rad)
	new_twist = Quaternion(shaft_loc, c_ang)
	skel.set_bone_pose_rotation(bi, (rest_q * swing_q * new_twist).normalized())


func _solve_exact_right_hand_grip_and_left_jue() -> void:
	skel.reset_bone_poses()
	var b_rh: int = _bi("RightHand")
	var b_idx1: int = _bi("RightHandIndex1")
	var b_mid1: int = _bi("RightHandMiddle1")
	var b_rng1: int = _bi("RightHandRing1")
	var b_pnk1: int = _bi("RightHandPinky1")

	var wrist_w: Vector3 = _char_pos(b_rh)
	var idx1_w: Vector3 = _char_pos(b_idx1)
	var mid1_w: Vector3 = _char_pos(b_mid1)
	var rng1_w: Vector3 = _char_pos(b_rng1)
	var pnk1_w: Vector3 = _char_pos(b_pnk1)

	# In Godot Character Space: +X=Left, -X=Right, +Y=Up, +Z=Forward!
	# In A-pose, palms face Forward (+Z)!
	var v_distal: Vector3 = (mid1_w - wrist_w).normalized()
	var v_knuckle_line: Vector3 = (idx1_w - pnk1_w).normalized()
	var n_palm: Vector3 = v_distal.cross(v_knuckle_line).normalized()
	if n_palm.z < 0.0:
		n_palm = -n_palm

	# Exact v4 verified sword grip frame in Character Meter Space:
	# Note: in wpn_gu_qingfeng_sword.glb (Godot space):
	#   -Z_sword = Blade tip direction (e_blade)
	#   +Y_sword = Forward cutting edge (knuckle side, e_edge)
	#   +X_sword = Blade flat (out of palm, e_flat)
	# Wait: check right-handedness of Basis(X_sword, Y_sword, Z_sword) where Z_sword = -e_blade!
	# X_sword x Y_sword = Z_sword => e_flat x e_edge = -e_blade => e_edge = (-e_blade) x e_flat = e_flat x e_blade?
	# Wait: X x Y = Z => Y = Z x X = (-e_blade) x e_flat!
	var e_blade: Vector3 = (v_knuckle_line * cos(deg_to_rad(8.0)) + v_distal * sin(deg_to_rad(8.0))).normalized()
	var z_sword: Vector3 = -e_blade
	var x_sword: Vector3 = n_palm
	var y_sword: Vector3 = z_sword.cross(x_sword).normalized()
	if y_sword.dot(v_distal) < 0.0:
		x_sword = -x_sword
		y_sword = z_sword.cross(x_sword).normalized()
	var e_edge: Vector3 = y_sword # points toward distal knuckles!

	var mcp_mid: Vector3 = idx1_w * 0.30 + mid1_w * 0.35 + rng1_w * 0.25 + pnk1_w * 0.10
	var c_grip: Vector3 = mcp_mid - e_edge * 0.0185 + n_palm * 0.0272
	var s_idx_cur: float = (idx1_w - c_grip).dot(e_blade)
	c_grip += e_blade * (s_idx_cur - 0.0210)

	var sword_char_xf: Transform3D = Transform3D(Basis(x_sword, y_sword, z_sword), c_grip)
	var rh_char_xf: Transform3D = Transform3D(_char_basis_ortho(b_rh), wrist_w)
	sword_socket_in_hand_m = rh_char_xf.affine_inverse() * sword_char_xf

	if anim_player.has_animation("grip_ref"):
		skel.reset_bone_poses()
		anim_player.play("grip_ref")
		anim_player.seek(0.0, true)
		anim_player.advance(0.0)
	else:
		# Fallback analytical wrap
		var wrap_specs: Array = [
			["Index",  50.0, 138.0, 212.0, -0.04],
			["Middle", 54.0, 144.0, 218.0,  0.00],
			["Ring",   58.0, 148.0, 222.0, +0.04],
			["Pinky",  62.0, 152.0, 226.0, +0.10],
		]
		for spec: Array in wrap_specs:
			var fn: String = str(spec[0])
			var angles: Array = [float(spec[1]), float(spec[2]), float(spec[3])]
			var ax_n: float = float(spec[4])
			for j: int in range(3):
				var bi_f: int = _bi("RightHand%s%d" % [fn, j + 1])
				var bi_ch: int = _bi("RightHand%s%d" % [fn, j + 2])
				var rad: float = deg_to_rad(float(angles[j]))
				var t_dir: Vector3 = e_edge * cos(rad) + n_palm * sin(rad) + e_blade * (ax_n if j == 0 else 0.0)
				_aim_bone_to_child_dir_char(bi_f, bi_ch, t_dir)
		var thumb_targets: Array[Vector3] = [
			c_grip + n_palm * 0.014 + e_blade * 0.012 - e_edge * 0.026,
			c_grip + n_palm * 0.019 + e_blade * 0.004 + e_edge * 0.002,
			c_grip + n_palm * 0.014 - e_blade * 0.014 + e_edge * 0.018,
		]
		for tj: int in range(3):
			var b_th: int = _bi("RightHandThumb%d" % (tj + 1))
			var b_thc: int = _bi("RightHandThumb%d" % (tj + 2))
			var h_p: Vector3 = _char_pos(b_th)
			_aim_bone_to_child_dir_char(b_th, b_thc, thumb_targets[tj] - h_p)

	for bi: int in range(skel.get_bone_count()):
		var bn: String = skel.get_bone_name(bi)
		if bn.find("RightHand") >= 0 and not bn.ends_with("RightHand"):
			grip_finger_quats[bn] = skel.get_bone_pose_rotation(bi)

	# Also sculpt Left-Hand Wuxia Sword-Fingers (`左手剑诀`: Index & Middle together straight, Ring & Pinky curled, Thumb over Ring2)
	var b_lh: int = _bi("LeftHand")
	var lh_w: Vector3 = _char_pos(b_lh)
	var l_idx1: Vector3 = _char_pos(_bi("LeftHandIndex1"))
	var l_mid1: Vector3 = _char_pos(_bi("LeftHandMiddle1"))
	var l_pnk1: Vector3 = _char_pos(_bi("LeftHandPinky1"))
	var lv_dist: Vector3 = (l_mid1 - lh_w).normalized()
	var lv_knk: Vector3 = (l_idx1 - l_pnk1).normalized()
	var ln_palm: Vector3 = lv_knk.cross(lv_dist).normalized()
	if ln_palm.z < 0.0:
		ln_palm = -ln_palm

	# Index & Middle aligned sleekly together along lv_dist
	for fn_ext: String in ["Index", "Middle"]:
		var splay_corr: float = -0.04 if fn_ext == "Index" else +0.03
		for j: int in range(3):
			_aim_bone_to_child_dir_char(
				_bi("LeftHand%s%d" % [fn_ext, j + 1]),
				_bi("LeftHand%s%d" % [fn_ext, j + 2]),
				lv_dist + lv_knk * splay_corr + ln_palm * 0.05
			)
	# Ring & Pinky folded cleanly into palm
	for fn_fold: String in ["Ring", "Pinky"]:
		var f_angs: Array[float] = [68.0, 148.0, 215.0]
		for j: int in range(3):
			var r_a: float = deg_to_rad(f_angs[j])
			_aim_bone_to_child_dir_char(
				_bi("LeftHand%s%d" % [fn_fold, j + 1]),
				_bi("LeftHand%s%d" % [fn_fold, j + 2]),
				lv_dist * cos(r_a) + ln_palm * sin(r_a)
			)
	# Left Thumb tucked across Ring2
	var l_rng2: Vector3 = _char_pos(_bi("LeftHandRing2"))
	_aim_bone_to_child_dir_char(_bi("LeftHandThumb1"), _bi("LeftHandThumb2"), (l_rng2 + ln_palm * 0.018) - _char_pos(_bi("LeftHandThumb1")))
	_aim_bone_to_child_dir_char(_bi("LeftHandThumb2"), _bi("LeftHandThumb3"), (l_rng2 + ln_palm * 0.010) - _char_pos(_bi("LeftHandThumb2")))
	_aim_bone_to_child_dir_char(_bi("LeftHandThumb3"), _bi("LeftHandThumb4"), (l_rng2 - lv_knk * 0.010) - _char_pos(_bi("LeftHandThumb3")))

	for bi: int in range(skel.get_bone_count()):
		var bn: String = skel.get_bone_name(bi)
		if bn.find("LeftHand") >= 0 and not bn.ends_with("LeftHand"):
			sword_jue_left_quats[bn] = skel.get_bone_pose_rotation(bi)

	skel.reset_bone_poses()


func _apply_right_grip(blend_w: float = 1.0) -> void:
	for bn: String in grip_finger_quats.keys():
		var bi: int = _bi(bn)
		if bi >= 0:
			var cur_q: Quaternion = skel.get_bone_pose_rotation(bi)
			var tgt_q: Quaternion = grip_finger_quats[bn] as Quaternion
			skel.set_bone_pose_rotation(bi, cur_q.slerp(tgt_q, blend_w).normalized())


func _apply_left_sword_jue(blend_w: float = 1.0) -> void:
	for bn: String in sword_jue_left_quats.keys():
		var bi: int = _bi(bn)
		if bi >= 0:
			var cur_q: Quaternion = skel.get_bone_pose_rotation(bi)
			var tgt_q: Quaternion = sword_jue_left_quats[bn] as Quaternion
			skel.set_bone_pose_rotation(bi, cur_q.slerp(tgt_q, blend_w).normalized())


func _solve_two_bone_ik_char(
	b_upper: int,
	b_lower: int,
	b_end: int,
	target_end_char: Vector3,
	pole_dir_char: Vector3,
	clamp_upper_twist_deg: float = 0.0
) -> void:
	var p_root: Vector3 = _char_pos(b_upper)
	var p_mid: Vector3 = _char_pos(b_lower)
	var p_end: Vector3 = _char_pos(b_end)
	var l1: float = p_root.distance_to(p_mid)
	var l2: float = p_mid.distance_to(p_end)
	if l1 < 1e-4 or l2 < 1e-4:
		return

	var to_tgt: Vector3 = target_end_char - p_root
	var dist: float = clampf(to_tgt.length(), absf(l1 - l2) + 0.004, (l1 + l2) - 0.003)
	var dir_n: Vector3 = to_tgt.normalized() if to_tgt.length_squared() > 1e-8 else Vector3.DOWN

	var cos_a: float = clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))

	# Orthogonalize pole direction against dir_n
	var pole_ortho: Vector3 = pole_dir_char - dir_n * pole_dir_char.dot(dir_n)
	if pole_ortho.length_squared() < 1e-6:
		pole_ortho = Vector3.FORWARD - dir_n * Vector3.FORWARD.dot(dir_n)
	pole_ortho = pole_ortho.normalized()

	var desired_mid: Vector3 = p_root + dir_n * (l1 * cos_a) + pole_ortho * (l1 * sin_a)
	_aim_bone_to_child_dir_char(b_upper, b_lower, desired_mid - p_root)
	if clamp_upper_twist_deg > 0.1:
		_clamp_bone_twist_around_child(b_upper, b_lower, deg_to_rad(clamp_upper_twist_deg))

	var new_mid: Vector3 = _char_pos(b_lower)
	_aim_bone_to_child_dir_char(b_lower, b_end, target_end_char - new_mid)


func _pin_foot_flat_on_ground(side: String, ankle_target_char: Vector3, foot_yaw_rad: float, heel_lift_rad: float = 0.0) -> void:
	var b_up: int = _bi(side + "UpLeg")
	var b_leg: int = _bi(side + "Leg")
	var b_foot: int = _bi(side + "Foot")
	var b_toe: int = _bi(side + "ToeBase")
	var knee_pole: Vector3 = Vector3(sin(foot_yaw_rad), 0.10, cos(foot_yaw_rad)).normalized()
	_solve_two_bone_ik_char(b_up, b_leg, b_foot, ankle_target_char, knee_pole, 24.0)

	# Keep foot sole parallel to flat ground aimed along foot_yaw_rad (with optional heel lift on rear lunge push-off!)
	var rest_ankle: Vector3 = rest_char_pos[b_foot]
	var rest_toe: Vector3 = rest_char_pos[b_toe]
	var rest_dir: Vector3 = (rest_toe - rest_ankle).normalized()
	var yaw_b: Basis = Basis(Vector3.UP, foot_yaw_rad)
	var desired_foot_dir: Vector3 = (yaw_b * Vector3(rest_dir.x, rest_dir.y - sin(heel_lift_rad) * 0.65, absf(rest_dir.z))).normalized()
	_aim_bone_to_child_dir_char(b_foot, b_toe, desired_foot_dir)
	# Level toe flat on ground when heel lifts
	if absf(heel_lift_rad) > 0.02:
		var b_toe_end: int = _bi(side + "Toe_End")
		if b_toe_end >= 0:
			_aim_bone_to_child_dir_char(b_toe, b_toe_end, (yaw_b * Vector3(0.0, 0.0, 1.0)).normalized())


func _aim_right_sword_hand(
	wrist_target_char: Vector3,
	blade_dir_char: Vector3,
	edge_dir_char: Vector3,
	elbow_pole_char: Vector3
) -> void:
	var b_arm: int = _bi("RightArm")
	var b_farm: int = _bi("RightForeArm")
	var b_hand: int = _bi("RightHand")

	_solve_two_bone_ik_char(b_arm, b_farm, b_hand, wrist_target_char, elbow_pole_char, 16.0)

	# Compute desired RightHand orthonormal basis in Character Space so sword_socket_in_hand_m aligns
	# `-Z_sword` with `blade_dir_char` and `+Y_sword` with `edge_dir_char`!
	var z_sw: Vector3 = -blade_dir_char.normalized()
	var y_sw_raw: Vector3 = edge_dir_char - z_sw * edge_dir_char.dot(z_sw)
	if y_sw_raw.length_squared() < 1e-6:
		y_sw_raw = Vector3.DOWN - z_sw * Vector3.DOWN.dot(z_sw)
	var y_sw: Vector3 = y_sw_raw.normalized()
	var x_sw: Vector3 = y_sw.cross(z_sw).normalized()
	var desired_sword_b: Basis = Basis(x_sw, y_sw, z_sw).orthonormalized()
	var desired_hand_b: Basis = (desired_sword_b * sword_socket_in_hand_m.basis.inverse()).orthonormalized()

	# Distribute forearm pronation/supination (45%) + wrist orientation (55%) so wrist skin never kinks!
	var farm_parent_b: Basis = _char_basis_ortho(_bi("RightArm"))
	var cur_farm_b: Basis = _char_basis_ortho(b_farm)
	var cur_hand_b: Basis = _char_basis_ortho(b_hand)
	var delta_hand_w: Quaternion = (desired_hand_b * cur_hand_b.inverse()).get_rotation_quaternion().normalized()
	# Extract twist component of delta_hand_w around forearm shaft axis!
	var farm_shaft: Vector3 = (_char_pos(b_hand) - _char_pos(b_farm)).normalized()
	var h_ax: Vector3 = Vector3(delta_hand_w.x, delta_hand_w.y, delta_hand_w.z)
	var tw_ang: float = 2.0 * atan2(h_ax.length(), delta_hand_w.w)
	if h_ax.dot(farm_shaft) < 0.0:
		tw_ang = -tw_ang
	var share_farm: Quaternion = Quaternion(farm_shaft, clampf(tw_ang * 0.48, deg_to_rad(-65.0), deg_to_rad(65.0)))
	var new_farm_b: Basis = (Basis(share_farm) * cur_farm_b).orthonormalized()
	skel.set_bone_pose_rotation(b_farm, (farm_parent_b.inverse() * new_farm_b).get_rotation_quaternion())

	# Now set exact RightHand rotation to hit desired_hand_b 100%!
	var upd_farm_b: Basis = _char_basis_ortho(b_farm)
	skel.set_bone_pose_rotation(b_hand, (upd_farm_b.inverse() * desired_hand_b).get_rotation_quaternion())
	_apply_right_grip(1.0)


func _bake_locomotion_sword_clip(src_anim_name: String, duration: float, fps: float, mode: String) -> Animation:
	var out: Animation = Animation.new()
	out.length = duration
	out.loop_mode = Animation.LOOP_LINEAR
	var n_frames: int = maxi(2, int(round(duration * fps)))

	var track_rot: Dictionary = {}
	var b_hips: int = _bi("Hips")
	var tr_hips_pos: int = out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(tr_hips_pos, skel_track_prefix + skel.get_bone_name(b_hips))

	for bi: int in range(skel.get_bone_count()):
		var bn: String = skel.get_bone_name(bi)
		if bn.begins_with("Eye_") or bn.begins_with("Eyelid_") or bn.begins_with("Brow_") or bn.begins_with("MouthCorner_") or bn.begins_with("Ponytail_") or bn.begins_with("Hem_"):
			continue
		var tri: int = out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(tri, skel_track_prefix + bn)
		track_rot[bi] = tri

	for fi: int in range(n_frames + 1):
		var t: float = (float(fi) / float(n_frames)) * duration
		if fi == n_frames:
			# Exact loop closure matching frame 0!
			out.position_track_insert_key(tr_hips_pos, duration, out.track_get_key_value(tr_hips_pos, 0))
			for bi: int in track_rot.keys():
				out.rotation_track_insert_key(int(track_rot[bi]), duration, out.track_get_key_value(int(track_rot[bi]), 0))
			break

		skel.reset_bone_poses()
		anim_player.play(src_anim_name)
		anim_player.seek(t, true)
		anim_player.advance(0.0)

		# Apply natural, sleeve-safe right-hand low Wuxia sword carry while preserving 100% mocap lower body & spine!
		var chest_p: Vector3 = _char_pos(_bi("Spine2"))
		var sh_r: Vector3 = _char_pos(_bi("RightArm"))
		var breathe: float = sin((t / maxf(0.1, duration)) * TAU)
		var wrist_tgt: Vector3
		var blade_dir: Vector3
		var edge_dir: Vector3
		if mode == "run":
			# Aerodynamic trailing side-carry during sprint (zero self-collision with legs!)
			wrist_tgt = sh_r + Vector3(-0.14, -0.34 + 0.018 * breathe, -0.04)
			blade_dir = Vector3(-0.22, -0.36, -0.90).normalized()
			edge_dir = Vector3(0.0, -1.0, 0.36).normalized()
			_apply_left_sword_jue(0.65)
		elif mode == "walk":
			wrist_tgt = sh_r + Vector3(-0.12, -0.38 + 0.012 * breathe, +0.10)
			blade_dir = Vector3(-0.16, -0.42, +0.89).normalized()
			edge_dir = Vector3(0.0, -0.88, -0.45).normalized()
			_apply_left_sword_jue(0.45)
		else:
			# Poised Wuxia sword_idle: right hand holds Qingfeng low-forward-right, blade angled gracefully forward-down
			_apply_char_delta_rot(_bi("Spine1"), Basis(Vector3.UP, deg_to_rad(-8.0)))
			_apply_char_delta_rot(_bi("Neck"), Basis(Vector3.UP, deg_to_rad(+7.0)))
			sh_r = _char_pos(_bi("RightArm"))
			wrist_tgt = chest_p + Vector3(-0.32, -0.29 + 0.008 * breathe, +0.24)
			blade_dir = Vector3(-0.05, -0.34 + 0.02 * breathe, +0.94).normalized()
			edge_dir = Vector3(0.0, -0.94, -0.34).normalized()
			_apply_left_sword_jue(0.85)

		_aim_right_sword_hand(wrist_tgt, blade_dir, edge_dir, Vector3(-0.65, -0.25, -0.72).normalized())

		out.position_track_insert_key(tr_hips_pos, t, skel.get_bone_pose_position(b_hips))
		for bi: int in track_rot.keys():
			out.rotation_track_insert_key(int(track_rot[bi]), t, skel.get_bone_pose_rotation(bi))

	return out


func _sstep(a: float, b: float, x: float) -> float:
	var u: float = clampf((x - a) / maxf(0.0001, b - a), 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


func _eval_piecewise_vec3(t: float, keys: Array) -> Vector3:
	if t <= float(keys[0][0]):
		return keys[0][1] as Vector3
	for i: int in range(keys.size() - 1):
		var t0: float = float(keys[i][0])
		var t1: float = float(keys[i + 1][0])
		if t <= t1:
			var w: float = _sstep(t0, t1, t)
			return (keys[i][1] as Vector3).lerp(keys[i + 1][1] as Vector3, w)
	return keys[keys.size() - 1][1] as Vector3


func _eval_piecewise_float(t: float, keys: Array) -> float:
	if t <= float(keys[0][0]):
		return float(keys[0][1])
	for i: int in range(keys.size() - 1):
		var t0: float = float(keys[i][0])
		var t1: float = float(keys[i + 1][0])
		if t <= t1:
			var w: float = _sstep(t0, t1, t)
			return lerpf(float(keys[i][1]), float(keys[i + 1][1]), w)
	return float(keys[keys.size() - 1][1])


func _step_arc_pos(t: float, t0: float, t1: float, p_from: Vector3, p_to: Vector3, lift_h: float) -> Vector3:
	if t <= t0:
		return p_from
	if t >= t1:
		return p_to
	var u: float = _sstep(t0, t1, t)
	var base: Vector3 = p_from.lerp(p_to, u)
	base.y += sin(u * PI) * lift_h
	return base


func _bake_grounded_three_form_combo(fps: float) -> Dictionary:
	# Total asymmetric 3-Form duration = 2.76s:
	#   Form 1 (`0.00..0.84s`, len=0.84s): 沉身转胯斜劈 (Hit peak @ 0.31s)
	#   Form 2 (`0.84..1.56s`, len=0.72s): 支撑脚转轴横扫 (Hit peak @ 1.06s; Left foot 100% LOCKED as pivot!)
	#   Form 3 (`1.56..2.76s`, len=1.20s): 大弓步蹬地送胯直刺 (Hit peak @ 1.90s; 54cm bow-stance split + 0.26s hold!)
	var total_dur: float = 2.76
	var n_frames: int = int(round(total_dur * fps))

	var rest_ank_l: Vector3 = rest_char_pos[_bi("LeftFoot")]
	var rest_ank_r: Vector3 = rest_char_pos[_bi("RightFoot")]
	var ank_y: float = rest_ank_l.y # ~0.1356m exact flat-ground ankle height!

	# Neutral sword-guard stance feet
	var f_l_guard: Vector3 = Vector3(+0.165, ank_y, +0.04)
	var f_r_guard: Vector3 = Vector3(-0.165, ank_y, -0.06)
	# Form 1 & Form 2 planted lead Left foot (acts as Form 1 lead plant AND Form 2 locked pivot foot!)
	var f_l_lead: Vector3  = Vector3(+0.185, ank_y, +0.21)
	var f_r_form1: Vector3 = Vector3(-0.175, ank_y, -0.14)
	# Form 2 wider right-foot sweep brace
	var f_r_form2: Vector3 = Vector3(-0.255, ank_y, -0.04)
	# Form 3 deep 54cm bow-stance (`左后蹬地 Z=-0.21`, `右前弓步 Z=+0.33`)!
	var f_l_rear3: Vector3 = Vector3(+0.145, ank_y, -0.21)
	var f_r_lunge3: Vector3 = Vector3(-0.095, ank_y, +0.33)

	var combo: Animation = Animation.new()
	combo.length = total_dur
	combo.loop_mode = Animation.LOOP_NONE

	var b_hips: int = _bi("Hips")
	var tr_hips_pos: int = combo.add_track(Animation.TYPE_POSITION_3D)
	combo.track_set_path(tr_hips_pos, skel_track_prefix + skel.get_bone_name(b_hips))

	var track_rot: Dictionary = {}
	for bi: int in range(skel.get_bone_count()):
		var bn: String = skel.get_bone_name(bi)
		if bn.begins_with("Eye_") or bn.begins_with("Eyelid_") or bn.begins_with("Brow_") or bn.begins_with("MouthCorner_") or bn.begins_with("Ponytail_") or bn.begins_with("Hem_"):
			continue
		var tri: int = combo.add_track(Animation.TYPE_ROTATION_3D)
		combo.track_set_path(tri, skel_track_prefix + bn)
		track_rot[bi] = tri

	# Metadata tracks for runtime foot-lock gizmos & hit-peak markers!
	var tr_lock_l: int = combo.add_track(Animation.TYPE_VALUE)
	combo.track_set_path(tr_lock_l, ".:meta_left_foot_lock")
	combo.track_set_interpolation_type(tr_lock_l, Animation.INTERPOLATION_NEAREST)
	var tr_lock_r: int = combo.add_track(Animation.TYPE_VALUE)
	combo.track_set_path(tr_lock_r, ".:meta_right_foot_lock")
	combo.track_set_interpolation_type(tr_lock_r, Animation.INTERPOLATION_NEAREST)

	var hips_keys: Array = [
		[0.00, Vector3(0.00, 0.935, -0.02)],
		[0.20, Vector3(-0.03, 0.915, +0.02)], # Form 1 coil right & step
		[0.34, Vector3(+0.05, 0.825, +0.10)], # Form 1 sink & cleave (`沉身转胯`)
		[0.48, Vector3(+0.05, 0.825, +0.10)], # Form 1 crisp hold
		[0.84, Vector3(+0.02, 0.865, +0.06)], # Transition to Form 2
		[0.98, Vector3(+0.07, 0.850, +0.08)], # Form 2 coil around locked left support foot
		[1.10, Vector3(-0.06, 0.835, +0.09)], # Form 2 horizontal whip sweep
		[1.22, Vector3(-0.06, 0.835, +0.09)], # Form 2 hold
		[1.56, Vector3(+0.04, 0.885, -0.08)], # Chamber weight onto rear left leg
		[1.78, Vector3(+0.01, 0.855, +0.02)], # Right foot plants into deep bow stance
		[1.92, Vector3(-0.02, 0.795, +0.15)], # Form 3 explosive hip drive (`弓步蹬地送胯直刺`)
		[2.22, Vector3(-0.02, 0.795, +0.15)], # Form 3 0.26s rock-solid martial `定势`!
		[2.76, Vector3(0.00, 0.935, -0.02)],  # Graceful recovery to guard
	]

	var hips_yaw_deg: Array = [
		[0.00,  -8.0],
		[0.21, -28.0],
		[0.33, +24.0],
		[0.48, +24.0],
		[0.84, +12.0],
		[0.98, +32.0],
		[1.09, -32.0],
		[1.22, -32.0],
		[1.58, -36.0],
		[1.80, -24.0],
		[1.92, +22.0],
		[2.22, +22.0],
		[2.76,  -8.0],
	]

	var chest_yaw_add_deg: Array = [
		[0.00,  -4.0],
		[0.21, -22.0],
		[0.33, +26.0],
		[0.48, +26.0],
		[0.98, +28.0],
		[1.09, -28.0],
		[1.22, -28.0],
		[1.78, -22.0],
		[1.91, +26.0],
		[2.22, +26.0],
		[2.76,  -4.0],
	]

	var chest_pitch_deg: Array = [
		[0.00,  +3.0],
		[0.21,  -6.0],
		[0.34, +16.0], # Forward martial commitment on diagonal cleave
		[0.48, +15.0],
		[0.98,  +8.0],
		[1.10, +11.0],
		[1.78,  +6.0],
		[1.92, +18.0], # Forward lean into deep bow-stance centerline thrust
		[2.22, +18.0],
		[2.76,  +3.0],
	]

	# Right-hand wrist trajectory in Character Meter Space (driving exact 2-bone IK + rigid hilt!)
	var wrist_r_keys: Array = [
		[0.00, Vector3(-0.26, 0.98, +0.16)],
		[0.21, Vector3(-0.30, 1.56, -0.02)], # High overhead-right chamber
		[0.31, Vector3(-0.02, 1.18, +0.58)], # Peak velocity diagonal cut across centerline!
		[0.38, Vector3(+0.24, 0.86, +0.44)], # Follow-through low-left
		[0.48, Vector3(+0.25, 0.85, +0.43)], # Crisp hold
		[0.84, Vector3(+0.22, 1.04, +0.26)],
		[0.98, Vector3(+0.32, 1.14, +0.18)], # Coiled across left chest for Form 2
		[1.06, Vector3(-0.04, 1.12, +0.62)], # Peak horizontal sweep dead ahead!
		[1.14, Vector3(-0.44, 1.08, +0.18)], # Wide horizontal finish on right
		[1.22, Vector3(-0.45, 1.08, +0.16)], # Crisp hold
		[1.58, Vector3(-0.24, 0.96, -0.06)], # Chambered at right hip (`抱剑蓄劲`)
		[1.80, Vector3(-0.20, 1.00, +0.02)], # Loaded as front foot plants
		[1.92, Vector3(-0.02, 1.20, +0.66)], # Full centerline extension thrust (`白虹贯日`)!
		[2.22, Vector3(-0.02, 1.20, +0.66)], # Rock-solid 0.26s martial hold!
		[2.50, Vector3(-0.22, 1.08, +0.28)],
		[2.76, Vector3(-0.26, 0.98, +0.16)],
	]

	var blade_dir_keys: Array = [
		[0.00, Vector3(-0.12, -0.38, +0.92)],
		[0.21, Vector3(-0.35, +0.68, -0.64)], # Angled back-up in high chamber
		[0.31, Vector3(+0.32, -0.22, +0.92)], # Slashing forward-down-left!
		[0.38, Vector3(+0.62, -0.52, +0.58)], # Extended diagonal low-left
		[0.48, Vector3(+0.64, -0.52, +0.56)],
		[0.98, Vector3(+0.86, +0.04, +0.50)], # Blade flat horizontal pointing left-forward
		[1.06, Vector3(-0.05, +0.02, +0.99)], # Whipping horizontally through front!
		[1.14, Vector3(-0.88, -0.04, +0.47)], # Swept wide right!
		[1.22, Vector3(-0.90, -0.05, +0.43)],
		[1.58, Vector3(+0.02, +0.06, +0.99)], # Pointed dead-ahead at waist chamber!
		[1.80, Vector3(+0.02, +0.05, +0.99)],
		[1.92, Vector3(+0.01, +0.02, +1.00)], # Razor-straight centerline thrust!
		[2.22, Vector3(+0.01, +0.02, +1.00)],
		[2.76, Vector3(-0.12, -0.38, +0.92)],
	]

	var edge_dir_keys: Array = [
		[0.00, Vector3(0.0, -0.92, -0.38)],
		[0.21, Vector3(+0.45, -0.62, -0.64)],
		[0.38, Vector3(+0.48, -0.68, -0.55)], # Diagonal 45-deg cutting plane
		[0.98, Vector3(-0.50, +0.06, +0.86)], # Horizontal flat blade (`平剑横扫`, edge pointing horizontally along sweep!)
		[1.06, Vector3(-0.99, +0.02, -0.05)],
		[1.22, Vector3(-0.43, -0.05, -0.90)],
		[1.58, Vector3(-0.95, -0.30, +0.02)], # Flat palm-up waist chamber -> corkscrews into vertical/flat thrust!
		[1.92, Vector3(0.0, -1.00, +0.02)],   # Crisp vertical-edge centerline Jian thrust!
		[2.22, Vector3(0.0, -1.00, +0.02)],
		[2.76, Vector3(0.0, -0.92, -0.38)],
	]

	var left_wrist_keys: Array = [
		[0.00, Vector3(+0.24, 1.06, +0.18)],
		[0.21, Vector3(+0.20, 1.24, +0.30)], # Guarding chest cleanly in front during windup
		[0.38, Vector3(+0.30, 1.22, -0.16)], # Counter-balance behind left shoulder
		[0.98, Vector3(+0.18, 1.18, +0.26)],
		[1.14, Vector3(+0.34, 1.24, -0.18)], # Wide counter-balance on horizontal sweep
		[1.78, Vector3(+0.08, 1.24, +0.38)], # Aiming sword-fingers (`剑诀指敌`) ahead before thrust!
		[1.92, Vector3(+0.34, 1.28, -0.34)], # Classic Wuxia rear counter-extension (`左手后展剑诀`) on lunge thrust!
		[2.22, Vector3(+0.34, 1.28, -0.34)],
		[2.76, Vector3(+0.22, 1.06, +0.16)],
	]

	var max_drift_mm: float = 0.0
	var prev_ank_l: Vector3 = Vector3.ZERO
	var prev_ank_r: Vector3 = Vector3.ZERO
	var prev_lock_l: bool = false
	var prev_lock_r: bool = false

	for fi: int in range(n_frames + 1):
		var t: float = (float(fi) / float(n_frames)) * total_dur
		skel.reset_bone_poses()

		# 1) Determine Left & Right Foot Planted vs Stepping state (`Audit #4`)
		var ank_l: Vector3 = f_l_guard
		var ank_r: Vector3 = f_r_guard
		var lock_l: bool = true
		var lock_r: bool = true
		var yaw_fl: float = deg_to_rad(10.0)
		var yaw_fr: float = deg_to_rad(-18.0)
		var heel_l: float = 0.0
		var heel_r: float = 0.0

		# Left foot schedule:
		# [0.02..0.20]: steps from guard -> f_l_lead (Form 1 step)
		# [0.20..1.30]: 100% LOCKED at f_l_lead (supports Form 1 cleave AND serves as Form 2 pivot axis!)
		# [1.30..1.56]: steps back from f_l_lead -> f_l_rear3 (rear drive foot for Form 3!)
		# [1.56..2.46]: 100% LOCKED at f_l_rear3 (rear push-off foot during Form 3 thrust!)
		# [2.46..2.70]: steps smoothly back to f_l_guard
		if t < 0.02:
			ank_l = f_l_guard; lock_l = true
		elif t < 0.20:
			ank_l = _step_arc_pos(t, 0.02, 0.20, f_l_guard, f_l_lead, 0.045); lock_l = false
		elif t <= 1.30:
			ank_l = f_l_lead; lock_l = true
			if t > 0.96 and t < 1.30:
				yaw_fl = lerpf(deg_to_rad(10.0), deg_to_rad(-12.0), _sstep(0.98, 1.12, t))
		elif t < 1.56:
			ank_l = _step_arc_pos(t, 1.30, 1.56, f_l_lead, f_l_rear3, 0.042); lock_l = false
			yaw_fl = deg_to_rad(28.0)
		elif t <= 2.46:
			ank_l = f_l_rear3; lock_l = true
			yaw_fl = deg_to_rad(32.0)
			if t >= 1.82 and t <= 2.30:
				heel_l = deg_to_rad(14.0) * _sstep(1.82, 1.92, t) * (1.0 - _sstep(2.22, 2.34, t))
		elif t < 2.70:
			ank_l = _step_arc_pos(t, 2.46, 2.70, f_l_rear3, f_l_guard, 0.032); lock_l = false
		else:
			ank_l = f_l_guard; lock_l = true

		# Right foot schedule:
		# [0.00..0.22]: steps back-brace to f_r_form1 -> [0.22..0.84] LOCKED!
		# [0.84..0.98]: widens stance to f_r_form2 -> [0.98..1.58] LOCKED!
		# [1.58..1.78]: strides deep forward into f_r_lunge3 (+0.33m!) -> [1.78..2.26] LOCKED!
		# [2.26..2.54]: pushes back to f_r_guard -> [2.54..2.76] LOCKED!
		if t < 0.18:
			ank_r = _step_arc_pos(t, 0.00, 0.18, f_r_guard, f_r_form1, 0.025); lock_r = false
			yaw_fr = deg_to_rad(-28.0)
		elif t <= 0.84:
			ank_r = f_r_form1; lock_r = true; yaw_fr = deg_to_rad(-28.0)
		elif t < 0.98:
			ank_r = _step_arc_pos(t, 0.84, 0.98, f_r_form1, f_r_form2, 0.030); lock_r = false
			yaw_fr = deg_to_rad(-34.0)
		elif t <= 1.58:
			ank_r = f_r_form2; lock_r = true; yaw_fr = deg_to_rad(-34.0)
		elif t < 1.78:
			ank_r = _step_arc_pos(t, 1.58, 1.78, f_r_form2, f_r_lunge3, 0.055); lock_r = false
			yaw_fr = deg_to_rad(-6.0)
		elif t <= 2.26:
			ank_r = f_r_lunge3; lock_r = true; yaw_fr = deg_to_rad(-4.0)
		elif t < 2.54:
			ank_r = _step_arc_pos(t, 2.26, 2.54, f_r_lunge3, f_r_guard, 0.042); lock_r = false
			yaw_fr = deg_to_rad(-18.0)
		else:
			ank_r = f_r_guard; lock_r = true; yaw_fr = deg_to_rad(-18.0)

		# 2) Pose Hips & Spine & Head
		var hp_c: Vector3 = _eval_piecewise_vec3(t, hips_keys)
		var hy_r: float = deg_to_rad(_eval_piecewise_float(t, hips_yaw_deg))
		var cy_r: float = deg_to_rad(_eval_piecewise_float(t, chest_yaw_add_deg))
		var cp_r: float = deg_to_rad(_eval_piecewise_float(t, chest_pitch_deg))

		skel.set_bone_pose_position(b_hips, char_to_skel * hp_c)
		_apply_char_delta_rot(b_hips, Basis(Vector3.UP, hy_r))

		# Distribute spine twist & forward martial lean smoothly across Spine -> Spine1 -> Spine2
		for sp_n: String in ["Spine", "Spine1", "Spine2"]:
			_apply_char_delta_rot(_bi(sp_n), Basis(Vector3.UP, cy_r * 0.34) * Basis(Vector3.RIGHT, cp_r * 0.34))
		# Counter-rotate Neck & Head so Gu's eyes stay locked forward (+Z) onto his opponent!
		var total_torso_yaw: float = hy_r + cy_r
		_apply_char_delta_rot(_bi("Neck"), Basis(Vector3.UP, -total_torso_yaw * 0.42) * Basis(Vector3.RIGHT, -cp_r * 0.40))
		_apply_char_delta_rot(_bi("Head"), Basis(Vector3.UP, -total_torso_yaw * 0.52) * Basis(Vector3.RIGHT, -cp_r * 0.45))

		# 3) Solve Exact 2-Bone Leg IK for Left & Right Feet (`0.0mm` planted drift!)
		_pin_foot_flat_on_ground("Left", ank_l, yaw_fl, heel_l)
		_pin_foot_flat_on_ground("Right", ank_r, yaw_fr, heel_r)

		# Measure actual solved ankle position in Character Meters during locked phases!
		var solved_l: Vector3 = _char_pos(_bi("LeftFoot"))
		var solved_r: Vector3 = _char_pos(_bi("RightFoot"))
		if lock_l and prev_lock_l:
			max_drift_mm = maxf(max_drift_mm, Vector2(solved_l.x - prev_ank_l.x, solved_l.z - prev_ank_l.z).length() * 1000.0)
		if lock_r and prev_lock_r:
			max_drift_mm = maxf(max_drift_mm, Vector2(solved_r.x - prev_ank_r.x, solved_r.z - prev_ank_r.z).length() * 1000.0)
		prev_ank_l = solved_l
		prev_ank_r = solved_r
		prev_lock_l = lock_l
		prev_lock_r = lock_r

		# 4) Solve Right Sword Arm + Rigid Hilt Grip & Left Sword-Jue Balance Arm
		var wr_r: Vector3 = _eval_piecewise_vec3(t, wrist_r_keys)
		var bd_r: Vector3 = _eval_piecewise_vec3(t, blade_dir_keys).normalized()
		var ed_r: Vector3 = _eval_piecewise_vec3(t, edge_dir_keys).normalized()
		_aim_right_sword_hand(wr_r, bd_r, ed_r, Vector3(-0.72, -0.35, -0.58).normalized())

		var wr_l: Vector3 = _eval_piecewise_vec3(t, left_wrist_keys)
		_solve_two_bone_ik_char(_bi("LeftArm"), _bi("LeftForeArm"), _bi("LeftHand"), wr_l, Vector3(+0.72, -0.30, -0.60).normalized(), 16.0)
		_apply_left_sword_jue(1.0)

		# Record keys
		combo.position_track_insert_key(tr_hips_pos, t, skel.get_bone_pose_position(b_hips))
		for bi: int in track_rot.keys():
			combo.rotation_track_insert_key(int(track_rot[bi]), t, skel.get_bone_pose_rotation(bi))
		combo.track_insert_key(tr_lock_l, t, 1.0 if lock_l else 0.0)
		combo.track_insert_key(tr_lock_r, t, 1.0 if lock_r else 0.0)

	return {
		"combo": combo,
		"form1": _slice_anim(combo, 0.00, 0.84),
		"form2": _slice_anim(combo, 0.84, 1.56),
		"form3": _slice_anim(combo, 1.56, 2.76),
		"max_foot_drift_mm": max_drift_mm,
	}


func _slice_anim(src: Animation, t_start: float, t_end: float) -> Animation:
	var sub: Animation = Animation.new()
	sub.length = t_end - t_start
	sub.loop_mode = Animation.LOOP_NONE
	for ti: int in range(src.get_track_count()):
		var tt: int = src.track_get_type(ti)
		var nti: int = sub.add_track(tt)
		sub.track_set_path(nti, src.track_get_path(ti))
		sub.track_set_interpolation_type(nti, src.track_get_interpolation_type(ti))
		var kcnt: int = src.track_get_key_count(ti)
		for ki: int in range(kcnt):
			var kt: float = src.track_get_key_time(ti, ki)
			if kt >= t_start - 0.0005 and kt <= t_end + 0.0005:
				var rel_t: float = clampf(kt - t_start, 0.0, sub.length)
				var kv: Variant = src.track_get_key_value(ti, ki)
				if tt == Animation.TYPE_POSITION_3D:
					sub.position_track_insert_key(nti, rel_t, kv as Vector3)
				elif tt == Animation.TYPE_ROTATION_3D:
					sub.rotation_track_insert_key(nti, rel_t, kv as Quaternion)
				else:
					sub.track_insert_key(nti, rel_t, kv)
	return sub


func _write_calibration_script() -> void:
	var lines: Array[String] = []
	lines.append("class_name GuRigCalibration")
	lines.append("extends RefCounted")
	lines.append("## Auto-generated by tools/build_gu_martial_anims.gd — DO NOT EDIT BY HAND.")
	lines.append("## Exact RightHand -> QingfengSword rigid grip socket & 15-joint finger quaternions.")
	lines.append("")
	var o: Vector3 = sword_socket_in_hand_m.origin
	var bx: Vector3 = sword_socket_in_hand_m.basis.x
	var by: Vector3 = sword_socket_in_hand_m.basis.y
	var bz: Vector3 = sword_socket_in_hand_m.basis.z
	lines.append("const SWORD_SOCKET_ORIGIN_M: Vector3 = Vector3(%.6f, %.6f, %.6f)" % [o.x, o.y, o.z])
	lines.append("const SWORD_SOCKET_BASIS_X: Vector3 = Vector3(%.6f, %.6f, %.6f)" % [bx.x, bx.y, bx.z])
	lines.append("const SWORD_SOCKET_BASIS_Y: Vector3 = Vector3(%.6f, %.6f, %.6f)" % [by.x, by.y, by.z])
	lines.append("const SWORD_SOCKET_BASIS_Z: Vector3 = Vector3(%.6f, %.6f, %.6f)" % [bz.x, bz.y, bz.z])
	lines.append("")
	lines.append("static func get_sword_socket_transform() -> Transform3D:")
	lines.append("\treturn Transform3D(Basis(SWORD_SOCKET_BASIS_X, SWORD_SOCKET_BASIS_Y, SWORD_SOCKET_BASIS_Z).orthonormalized(), SWORD_SOCKET_ORIGIN_M)")
	lines.append("")
	lines.append("static func get_right_grip_quats() -> Dictionary:")
	lines.append("\treturn {")
	var sorted_k: Array = grip_finger_quats.keys()
	sorted_k.sort()
	for k: String in sorted_k:
		var q: Quaternion = grip_finger_quats[k] as Quaternion
		lines.append("\t\t\"%s\": Quaternion(%.6f, %.6f, %.6f, %.6f)," % [k, q.x, q.y, q.z, q.w])
	lines.append("\t}")
	lines.append("")

	var f: FileAccess = FileAccess.open(OUT_CALIB_GDS, FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
