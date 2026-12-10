extends SceneTree
## Headless inspector for TA-12 ② CI Data Lint (`tools/lint_combat_anims.py`).
## Loads all 4 baked combat AnimationLibrary `.res` files and their Tripo GLB rigs,
## reports clip inventory, clip durations, 60Hz foot-lock consistency (`G-C10`),
## and 60Hz biomechanical / anatomical sanity metrics (`anatomy_limits`).

const GuRigCalibMod = preload("res://src/presentation/world3d/actors/gu_rig_calibration.gd")

const LIB_SPECS: Array[Dictionary] = [
	{
		"prefix": "wuxia",
		"role": "gu_changqing",
		"res_path": "res://src/presentation/world3d/actors/gu_wuxia_anims.res",
		"glb_path": "res://assets/models/characters/gu_changqing.glb",
	},
	{
		"prefix": "shen",
		"role": "shen_qinghe",
		"res_path": "res://src/presentation/world3d/actors/anims/shen_wuxia_anims.res",
		"glb_path": "res://assets/models/characters/shen_qinghe.glb",
	},
	{
		"prefix": "pei",
		"role": "pei_zhao",
		"res_path": "res://src/presentation/world3d/actors/anims/pei_wuxia_anims.res",
		"glb_path": "res://assets/models/characters/pei_zhao.glb",
	},
	{
		"prefix": "enemy",
		"role": "enemy_rogue_cultivator",
		"res_path": "res://src/presentation/world3d/actors/anims/enemy_humanoid_anims.res",
		"glb_path": "res://assets/models/enemies/enemy_rogue_cultivator.glb",
	},
]

const ROLE_GLB_BY_CLIP_PREFIX: Dictionary = {
	"enemy/rogue_": "res://assets/models/enemies/enemy_rogue_cultivator.glb",
	"enemy/shaman_": "res://assets/models/enemies/enemy_miasma_shaman.glb",
	"enemy/golem_": "res://assets/models/enemies/enemy_wood_golem.glb",
}

const M2_PRESERVED_CLIPS: Array[String] = [
	"wuxia/sword_idle", "wuxia/sword_walk", "wuxia/sword_run",
	"wuxia/sword_slash_1", "wuxia/sword_slash_2", "wuxia/sword_slash_3",
	"wuxia/sword_slash", "wuxia/sword_slash_combo", "wuxia/sword_cast_loop", "wuxia/sword_cast_release",
	"wuxia/sword_hit_recoil", "wuxia/sword_down",
]


func _initialize() -> void:
	var report: Dictionary = {
		"libraries": {},
		"foot_lock_checks": [],
		"anatomy_checks": [],
		"errors": [],
	}
	var glb_cache: Dictionary = {}

	for spec: Dictionary in LIB_SPECS:
		var prefix: String = str(spec["prefix"])
		var res_path: String = str(spec["res_path"])
		if not ResourceLoader.exists(res_path):
			(report["errors"] as Array).append("Missing AnimationLibrary: " + res_path)
			continue
		var lib: AnimationLibrary = load(res_path) as AnimationLibrary
		if lib == null:
			(report["errors"] as Array).append("Failed to load AnimationLibrary: " + res_path)
			continue

		var lib_clips: Dictionary = {}
		var names: Array[StringName] = lib.get_animation_list()
		names.sort()
		for an_sn: StringName in names:
			var an: String = str(an_sn)
			var anim: Animation = lib.get_animation(an_sn)
			if anim == null:
				continue
			var full_name: String = prefix + "/" + an
			var tl: int = anim.find_track(".:meta_left_foot_lock", Animation.TYPE_VALUE)
			var tr: int = anim.find_track(".:meta_right_foot_lock", Animation.TYPE_VALUE)
			lib_clips[full_name] = {
				"length": snappedf(anim.length, 0.0001),
				"loop_mode": anim.loop_mode,
				"has_left_lock_track": tl >= 0,
				"has_right_lock_track": tr >= 0,
				"track_count": anim.get_track_count(),
			}

			var glb_p: String = str(spec["glb_path"])
			for k_pref: String in ROLE_GLB_BY_CLIP_PREFIX.keys():
				if full_name.begins_with(k_pref):
					glb_p = str(ROLE_GLB_BY_CLIP_PREFIX[k_pref])
					break
			var rig_d: Dictionary = _get_or_load_rig(glb_cache, glb_p)
			if not rig_d.is_empty():
				var res: Dictionary = _inspect_clip_60hz(full_name, anim, tl, tr, rig_d)
				if tl >= 0 and tr >= 0:
					(report["foot_lock_checks"] as Array).append(res["foot_lock"])
				(report["anatomy_checks"] as Array).append(res["anatomy"])

		(report["libraries"] as Dictionary)[prefix] = lib_clips

	for rd: Dictionary in glb_cache.values():
		var inst: Node = rd.get("inst", null) as Node
		if inst != null and is_instance_valid(inst):
			inst.free()

	print("INSPECT_JSON_START")
	print(JSON.stringify(report))
	print("INSPECT_JSON_END")
	quit(0)


func _get_or_load_rig(cache: Dictionary, glb_path: String) -> Dictionary:
	if cache.has(glb_path):
		return cache[glb_path] as Dictionary
	if not ResourceLoader.exists(glb_path):
		return {}
	var ps: PackedScene = load(glb_path) as PackedScene
	if ps == null:
		return {}
	var inst: Node = ps.instantiate()
	var sk: Skeleton3D = null
	for n: Node in inst.find_children("*", "Skeleton3D", true, false):
		sk = n as Skeleton3D
		break
	if sk == null:
		inst.free()
		return {}

	var acc: Transform3D = Transform3D.IDENTITY
	var wn: Node = sk
	while wn != null and wn != inst:
		if wn is Node3D:
			acc = (wn as Node3D).transform * acc
		wn = wn.get_parent()
	if inst is Node3D:
		acc = (inst as Node3D).transform * acc

	var bmap: Dictionary = {}
	for bi: int in range(sk.get_bone_count()):
		var nm: String = sk.get_bone_name(bi)
		bmap[nm] = bi
		if nm.begins_with("mixamorig_"):
			var suf: String = nm.substr(10)
			bmap[suf] = bi
			bmap["mixamorig:" + suf] = bi
		elif nm.begins_with("mixamorig:"):
			var suf2: String = nm.substr(10)
			bmap[suf2] = bi
			bmap["mixamorig_" + suf2] = bi
		elif nm.contains(":"):
			bmap[nm.split(":")[-1]] = bi

	var hf_r: Dictionary = GuRigCalibMod.compute_hand_rest_frame(sk, acc, "Right")
	var hf_l: Dictionary = GuRigCalibMod.compute_hand_rest_frame(sk, acc, "Left")

	# Measure rest-pose foot pitches in character space (negative = ankle above toe ball)
	var rest_foot_pitch_deg: Dictionary = {"Left": -30.0, "Right": -30.0}
	var rest_toe_pitch_deg: Dictionary = {"Left": 0.0, "Right": 0.0}
	for side: String in ["Left", "Right"]:
		var b_f: int = int(bmap.get(side + "Foot", -1))
		var b_t: int = int(bmap.get(side + "ToeBase", -1))
		var b_te: int = int(bmap.get(side + "Toe_End", -1))
		if b_f >= 0 and b_t >= 0:
			var pf: Vector3 = (acc * sk.get_bone_global_rest(b_f)).origin
			var pt: Vector3 = (acc * sk.get_bone_global_rest(b_t)).origin
			var fv: Vector3 = (pt - pf).normalized()
			rest_foot_pitch_deg[side] = rad_to_deg(asin(clampf(fv.y, -1.0, 1.0)))
			if b_te >= 0:
				var pte: Vector3 = (acc * sk.get_bone_global_rest(b_te)).origin
				var tv: Vector3 = (pte - pt).normalized()
				rest_toe_pitch_deg[side] = rad_to_deg(asin(clampf(tv.y, -1.0, 1.0)))

	var out: Dictionary = {
		"inst": inst,
		"sk": sk,
		"skel_to_char": acc,
		"bmap": bmap,
		"hand_frame_r": hf_r,
		"hand_frame_l": hf_l,
		"rest_foot_pitch_deg": rest_foot_pitch_deg,
		"rest_toe_pitch_deg": rest_toe_pitch_deg,
	}
	cache[glb_path] = out
	return out


func _fk_char_xf(sk: Skeleton3D, s2c: Transform3D, bi: int, memo: Dictionary) -> Transform3D:
	if bi < 0:
		return Transform3D.IDENTITY
	if memo.has(bi):
		return memo[bi] as Transform3D
	var p: int = sk.get_bone_parent(bi)
	var xf: Transform3D = sk.get_bone_pose(bi)
	if p >= 0:
		xf = _fk_local_xf(sk, p, memo) * xf
	var out: Transform3D = s2c * xf
	memo[bi] = out
	return out


func _fk_local_xf(sk: Skeleton3D, bi: int, memo: Dictionary) -> Transform3D:
	var key: int = -(bi + 1000)
	if memo.has(key):
		return memo[key] as Transform3D
	var p: int = sk.get_bone_parent(bi)
	var xf: Transform3D = sk.get_bone_pose(bi)
	if p >= 0:
		xf = _fk_local_xf(sk, p, memo) * xf
	memo[key] = xf
	return xf


func _dist_point_to_seg(pt: Vector3, a: Vector3, b: Vector3) -> float:
	var ab: Vector3 = b - a
	var ab_len_sq: float = ab.length_squared()
	if ab_len_sq < 1e-8:
		return pt.distance_to(a)
	var u: float = clampf((pt - a).dot(ab) / ab_len_sq, 0.0, 1.0)
	return pt.distance_to(a + ab * u)


func _is_armed_right_clip(clip_name: String) -> bool:
	if clip_name.begins_with("shen/") or clip_name.begins_with("enemy/golem_"):
		return false
	return true


func _inspect_clip_60hz(clip_name: String, anim: Animation, tl: int, tr: int, rig_d: Dictionary) -> Dictionary:
	var sk: Skeleton3D = rig_d["sk"] as Skeleton3D
	var s2c: Transform3D = rig_d["skel_to_char"] as Transform3D
	var bmap: Dictionary = rig_d["bmap"] as Dictionary
	var hf_r: Dictionary = rig_d["hand_frame_r"] as Dictionary
	var hf_l: Dictionary = rig_d["hand_frame_l"] as Dictionary
	var rest_fp: Dictionary = rig_d["rest_foot_pitch_deg"] as Dictionary
	var rest_tp: Dictionary = rig_d["rest_toe_pitch_deg"] as Dictionary

	var b_lf: int = int(bmap.get("LeftFoot", -1))
	var b_rf: int = int(bmap.get("RightFoot", -1))
	var b_lt: int = int(bmap.get("LeftToeBase", b_lf))
	var b_rt: int = int(bmap.get("RightToeBase", b_rf))
	var b_lte: int = int(bmap.get("LeftToe_End", -1))
	var b_rte: int = int(bmap.get("RightToe_End", -1))

	var b_spine: int = int(bmap.get("Spine", int(bmap.get("Hips", -1))))
	var b_spine2: int = int(bmap.get("Spine2", int(bmap.get("Spine1", b_spine))))
	var b_neck: int = int(bmap.get("Neck", b_spine2))

	var arm_bones: Dictionary = {}
	for side: String in ["Left", "Right"]:
		var f_map: Dictionary = {}
		for fn: String in ["Thumb", "Index", "Middle", "Ring", "Pinky"]:
			f_map[fn] = [
				int(bmap.get(side + "Hand" + fn + "1", -1)),
				int(bmap.get(side + "Hand" + fn + "2", -1)),
				int(bmap.get(side + "Hand" + fn + "3", -1)),
				int(bmap.get(side + "Hand" + fn + "4", -1)),
			]
		var b_h: int = int(bmap.get(side + "Hand", -1))
		var q_h_rest: Quaternion = Quaternion.IDENTITY
		if b_h >= 0:
			q_h_rest = sk.get_bone_rest(b_h).basis.orthonormalized().get_rotation_quaternion()
		arm_bones[side] = {
			"arm": int(bmap.get(side + "Arm", -1)),
			"forearm": int(bmap.get(side + "ForeArm", -1)),
			"hand": b_h,
			"mid1": int(bmap.get(side + "HandMiddle1", -1)),
			"q_hand_rest": q_h_rest,
			"hf": hf_r if side == "Right" else hf_l,
			"fingers": f_map,
		}

	# Pre-resolve bone track bindings directly against `sk`
	var rot_tracks: Array[Dictionary] = []
	var pos_tracks: Array[Dictionary] = []
	for ti: int in range(anim.get_track_count()):
		var tt: Animation.TrackType = anim.track_get_type(ti)
		if tt != Animation.TYPE_ROTATION_3D and tt != Animation.TYPE_POSITION_3D:
			continue
		var tp: String = str(anim.track_get_path(ti))
		var col_i: int = tp.find(":")
		if col_i < 0:
			continue
		var bname: String = tp.substr(col_i + 1)
		var bi: int = int(bmap.get(bname, -1))
		if bi < 0 and bname.contains(":"):
			bi = int(bmap.get(bname.split(":")[-1], -1))
		if bi < 0 and bname.begins_with("mixamorig_"):
			bi = int(bmap.get(bname.substr(10), -1))
		if bi < 0:
			continue
		if tt == Animation.TYPE_ROTATION_3D:
			rot_tracks.append({"ti": ti, "bi": bi})
		else:
			pos_tracks.append({"ti": ti, "bi": bi})

	var dt: float = 1.0 / 60.0
	var steps: int = maxi(2, int(ceil(anim.length / dt)))
	var max_locked_drift_mm: float = 0.0
	var locked_violations: int = 0
	var prev_l_locked: bool = false
	var prev_r_locked: bool = false
	var l_anchor: Vector3 = Vector3.ZERO
	var r_anchor: Vector3 = Vector3.ZERO

	var is_m2_preserved: bool = clip_name in M2_PRESERVED_CLIPS
	var armed_r: bool = _is_armed_right_clip(clip_name)

	# Biomechanical / anatomical worst-case accumulators
	var max_wrist_bend_deg: float = 0.0
	var worst_wrist_bend_side: String = ""
	var max_wrist_flex_deg: float = 0.0
	var worst_wrist_flex_side: String = ""
	var max_wrist_dev_deg: float = 0.0
	var worst_wrist_dev_side: String = ""
	var max_wrist_twist_deg: float = 0.0
	var worst_wrist_twist_side: String = ""
	var min_elbow_flex_deg: float = 180.0
	var max_elbow_flex_deg: float = 0.0
	var min_elbow_torso_m: float = 9.0
	var min_wrist_torso_m: float = 9.0
	var max_locked_sole_skyward_deg: float = 0.0
	var max_locked_toe_pitch_deg: float = 0.0
	var max_finger_hyperext_deg: float = 0.0
	var worst_finger_hyperext: String = ""
	var max_finger_joint_bend_deg: float = 0.0
	var worst_finger_joint: String = ""
	var min_weapon_grip_inward_deg: float = 180.0

	for si: int in range(steps + 1):
		var t: float = minf(anim.length, float(si) * dt)
		sk.reset_bone_poses()
		for pt: Dictionary in pos_tracks:
			sk.set_bone_pose_position(int(pt["bi"]), anim.position_track_interpolate(int(pt["ti"]), t) * sk.motion_scale)
		for rt: Dictionary in rot_tracks:
			sk.set_bone_pose_rotation(int(rt["bi"]), anim.rotation_track_interpolate(int(rt["ti"]), t))

		var memo: Dictionary = {}
		var p_lf: Vector3 = _fk_char_xf(sk, s2c, b_lf, memo).origin
		var p_rf: Vector3 = _fk_char_xf(sk, s2c, b_rf, memo).origin
		var p_lt: Vector3 = _fk_char_xf(sk, s2c, b_lt, memo).origin
		var p_rt: Vector3 = _fk_char_xf(sk, s2c, b_rt, memo).origin

		var l_lock: bool = (tl >= 0) and (float(anim.value_track_interpolate(tl, t)) >= 0.5)
		var r_lock: bool = (tr >= 0) and (float(anim.value_track_interpolate(tr, t)) >= 0.5)

		if tl >= 0 and tr >= 0:
			if l_lock:
				if not prev_l_locked:
					l_anchor = p_lt
				else:
					var d_mm: float = Vector2(p_lt.x - l_anchor.x, p_lt.z - l_anchor.z).length() * 1000.0
					max_locked_drift_mm = maxf(max_locked_drift_mm, d_mm)
					if d_mm > 5.0 and not is_m2_preserved:
						locked_violations += 1
			if r_lock:
				if not prev_r_locked:
					r_anchor = p_rt
				else:
					var d_mm_r: float = Vector2(p_rt.x - r_anchor.x, p_rt.z - r_anchor.z).length() * 1000.0
					max_locked_drift_mm = maxf(max_locked_drift_mm, d_mm_r)
					if d_mm_r > 5.0 and not is_m2_preserved:
						locked_violations += 1
			prev_l_locked = l_lock
			prev_r_locked = r_lock

		# 1. Locked-foot sole pitch (skyward toes check) & ToeBase flatness
		for f_spec: Array in [
			["Left", l_lock, p_lf, p_lt, b_lte],
			["Right", r_lock, p_rf, p_rt, b_rte],
		]:
			var f_side: String = str(f_spec[0])
			var is_locked: bool = bool(f_spec[1])
			if not is_locked:
				continue
			var pf: Vector3 = f_spec[2] as Vector3
			var pt: Vector3 = f_spec[3] as Vector3
			var b_te: int = int(f_spec[4])
			var fv: Vector3 = (pt - pf).normalized()
			var cur_fp_deg: float = rad_to_deg(asin(clampf(fv.y, -1.0, 1.0)))
			var skyward_deg: float = cur_fp_deg - float(rest_fp[f_side])
			max_locked_sole_skyward_deg = maxf(max_locked_sole_skyward_deg, skyward_deg)
			if b_te >= 0:
				var pte: Vector3 = _fk_char_xf(sk, s2c, b_te, memo).origin
				var tv: Vector3 = (pte - pt).normalized()
				var toe_p_deg: float = absf(rad_to_deg(asin(clampf(tv.y, -1.0, 1.0))) - float(rest_tp[f_side]))
				max_locked_toe_pitch_deg = maxf(max_locked_toe_pitch_deg, toe_p_deg)

		# 2. Torso segment for elbow/wrist clearance
		var p_sp: Vector3 = _fk_char_xf(sk, s2c, b_spine, memo).origin
		var p_sp2: Vector3 = _fk_char_xf(sk, s2c, b_spine2, memo).origin
		var p_nk: Vector3 = _fk_char_xf(sk, s2c, b_neck, memo).origin
		var torso_y_lo: float = minf(p_sp.y, p_sp2.y) - 0.04
		var torso_y_hi: float = maxf(p_sp2.y, p_nk.y) + 0.02

		# 3. Upper-limb biomechanics: elbow flexion, torso clearance, wrist bend/flex/dev/twist, 5-digit finger bend & curl
		for side: String in ["Left", "Right"]:
			var ab: Dictionary = arm_bones[side] as Dictionary
			var b_a: int = int(ab["arm"])
			var b_fa: int = int(ab["forearm"])
			var b_h: int = int(ab["hand"])
			var b_m1: int = int(ab["mid1"])
			var hf: Dictionary = ab["hf"] as Dictionary
			if b_a < 0 or b_fa < 0 or b_h < 0 or b_m1 < 0 or hf.is_empty():
				continue

			var p_a: Vector3 = _fk_char_xf(sk, s2c, b_a, memo).origin
			var p_fa: Vector3 = _fk_char_xf(sk, s2c, b_fa, memo).origin
			var xf_h: Transform3D = _fk_char_xf(sk, s2c, b_h, memo)
			var p_h: Vector3 = xf_h.origin
			var p_m1: Vector3 = _fk_char_xf(sk, s2c, b_m1, memo).origin

			# Elbow flexion (0 = dead straight, 90 = right angle, 145 = tight fold)
			var u_ua: Vector3 = (p_fa - p_a).normalized()
			var u_fa: Vector3 = (p_h - p_fa).normalized()
			var elbow_deg: float = rad_to_deg(acos(clampf(u_ua.dot(u_fa), -1.0, 1.0)))
			min_elbow_flex_deg = minf(min_elbow_flex_deg, elbow_deg)
			max_elbow_flex_deg = maxf(max_elbow_flex_deg, elbow_deg)

			# Torso clearance when elbow/wrist is within ribcage vertical span
			if p_fa.y >= torso_y_lo and p_fa.y <= torso_y_hi:
				min_elbow_torso_m = minf(min_elbow_torso_m, _dist_point_to_seg(p_fa, p_sp, p_sp2))
			if p_h.y >= torso_y_lo and p_h.y <= torso_y_hi:
				min_wrist_torso_m = minf(min_wrist_torso_m, _dist_point_to_seg(p_h, p_sp, p_sp2))

			# Wrist total bend: angle between forearm shaft and hand shaft (Hand -> Middle1)
			var u_hand: Vector3 = (p_m1 - p_h).normalized()
			var wb_deg: float = rad_to_deg(acos(clampf(u_fa.dot(u_hand), -1.0, 1.0)))
			if wb_deg > max_wrist_bend_deg:
				max_wrist_bend_deg = wb_deg
				worst_wrist_bend_side = "%s@%.2fs" % [side, t]

			# Wrist swing-twist decomposition relative to rest pose: axial twist, flexion/extension, radial/ulnar deviation
			var q_h_rest: Quaternion = ab["q_hand_rest"] as Quaternion
			var q_h_pose: Quaternion = sk.get_bone_pose_rotation(b_h).normalized()
			var q_rel: Quaternion = (q_h_rest.inverse() * q_h_pose).normalized()
			if q_rel.w < 0.0:
				q_rel = -q_rel
			var loc_dist: Vector3 = hf["loc_dist"] as Vector3
			var loc_palm: Vector3 = hf["loc_palm"] as Vector3
			var loc_flex: Vector3 = hf["loc_flex"] as Vector3
			var qv: Vector3 = Vector3(q_rel.x, q_rel.y, q_rel.z)
			var proj: Vector3 = loc_dist * qv.dot(loc_dist)
			var q_tw: Quaternion = Quaternion(proj.x, proj.y, proj.z, q_rel.w).normalized()
			var q_sw: Quaternion = (q_rel * q_tw.inverse()).normalized()
			if q_sw.w < 0.0:
				q_sw = -q_sw
			var wt_deg: float = rad_to_deg(2.0 * acos(clampf(absf(q_tw.w), 0.0, 1.0)))
			if wt_deg > max_wrist_twist_deg:
				max_wrist_twist_deg = wt_deg
				worst_wrist_twist_side = "%s@%.2fs" % [side, t]
			var swv: Vector3 = Vector3(q_sw.x, q_sw.y, q_sw.z)
			var sw_ang: float = 2.0 * atan2(swv.length(), q_sw.w)
			var sw_vec: Vector3 = (swv.normalized() * sw_ang) if swv.length_squared() > 1e-10 else Vector3.ZERO
			var wfl_deg: float = absf(rad_to_deg(sw_vec.dot(loc_flex)))
			var wdv_deg: float = absf(rad_to_deg(sw_vec.dot(loc_palm)))
			if wfl_deg > max_wrist_flex_deg:
				max_wrist_flex_deg = wfl_deg
				worst_wrist_flex_side = "%s@%.2fs" % [side, t]
			if wdv_deg > max_wrist_dev_deg:
				max_wrist_dev_deg = wdv_deg
				worst_wrist_dev_side = "%s@%.2fs" % [side, t]

			# Finger anatomical flexion/hyperextension & all-5-digit single-joint bend check
			var hb_live: Basis = xf_h.basis.orthonormalized()
			var v_dist_l: Vector3 = (hb_live * loc_dist).normalized()
			var n_palm_l: Vector3 = (hb_live * loc_palm).normalized()
			var ax_w: Vector3 = v_dist_l.cross(n_palm_l).normalized()
			var f_map: Dictionary = ab["fingers"] as Dictionary
			var grip_sum_deg: float = 0.0
			var grip_cnt: int = 0
			for fn: String in ["Thumb", "Index", "Middle", "Ring", "Pinky"]:
				var fb: Array = f_map[fn] as Array
				var b1: int = int(fb[0])
				var b2: int = int(fb[1])
				var b3: int = int(fb[2])
				var b4: int = int(fb[3])
				if b1 < 0 or b2 < 0 or b3 < 0:
					continue
				var p1: Vector3 = _fk_char_xf(sk, s2c, b1, memo).origin
				var p2: Vector3 = _fk_char_xf(sk, s2c, b2, memo).origin
				var p3: Vector3 = _fk_char_xf(sk, s2c, b3, memo).origin
				var u0: Vector3 = (p1 - p_h).normalized()
				var u1: Vector3 = (p2 - p1).normalized()
				var u2: Vector3 = (p3 - p2).normalized()

				# Single-joint 3D bend angle across all 5 digits (catches 90° folded fingers & thumbs!)
				var jb1: float = rad_to_deg(acos(clampf(u0.dot(u1), -1.0, 1.0)))
				var jb2: float = rad_to_deg(acos(clampf(u1.dot(u2), -1.0, 1.0)))
				var jb3: float = 0.0
				var p4: Vector3 = Vector3.ZERO
				var u3: Vector3 = Vector3.ZERO
				if b4 >= 0:
					p4 = _fk_char_xf(sk, s2c, b4, memo).origin
					u3 = (p4 - p3).normalized()
					jb3 = rad_to_deg(acos(clampf(u2.dot(u3), -1.0, 1.0)))
				for jp: Array in [[1, jb1], [2, jb2], [3, jb3]]:
					var jv: float = float(jp[1])
					if jv > max_finger_joint_bend_deg:
						max_finger_joint_bend_deg = jv
						worst_finger_joint = "%s%s%d(%.1fdeg)@%.2fs" % [side, fn, int(jp[0]), jv, t]

				if fn == "Thumb":
					continue

				# MCP (proximal) signed inward angle
				var ang1: float = rad_to_deg(atan2(u1.dot(n_palm_l), u1.dot(v_dist_l)))
				if -ang1 > max_finger_hyperext_deg:
					max_finger_hyperext_deg = -ang1
					worst_finger_hyperext = "%s%s1(%.1fdeg)@%.2fs" % [side, fn, ang1, t]
				grip_sum_deg += ang1
				grip_cnt += 1

				# PIP (middle) incremental inward curl
				var u1_p: Vector3 = (u1 - ax_w * u1.dot(ax_w)).normalized()
				var inw1: Vector3 = ax_w.cross(u1_p).normalized()
				var ang2: float = rad_to_deg(atan2(u2.dot(inw1), u2.dot(u1_p)))
				if -ang2 > max_finger_hyperext_deg:
					max_finger_hyperext_deg = -ang2
					worst_finger_hyperext = "%s%s2(%.1fdeg)@%.2fs" % [side, fn, ang2, t]

				# DIP (distal) incremental inward curl
				if b4 >= 0:
					var u2_p: Vector3 = (u2 - ax_w * u2.dot(ax_w)).normalized()
					var inw2: Vector3 = ax_w.cross(u2_p).normalized()
					var ang3: float = rad_to_deg(atan2(u3.dot(inw2), u3.dot(u2_p)))
					if -ang3 > max_finger_hyperext_deg:
						max_finger_hyperext_deg = -ang3
						worst_finger_hyperext = "%s%s3(%.1fdeg)@%.2fs" % [side, fn, ang3, t]

			if armed_r and side == "Right" and grip_cnt > 0:
				min_weapon_grip_inward_deg = minf(min_weapon_grip_inward_deg, grip_sum_deg / float(grip_cnt))

	return {
		"foot_lock": {
			"clip": clip_name,
			"is_m2_preserved": is_m2_preserved,
			"max_locked_drift_mm": snappedf(max_locked_drift_mm, 0.01),
			"locked_violations": locked_violations,
		},
		"anatomy": {
			"clip": clip_name,
			"is_m2_preserved": is_m2_preserved,
			"armed_right": armed_r,
			"max_wrist_bend_deg": snappedf(max_wrist_bend_deg, 0.1),
			"worst_wrist_bend": worst_wrist_bend_side,
			"max_wrist_flex_deg": snappedf(max_wrist_flex_deg, 0.1),
			"worst_wrist_flex": worst_wrist_flex_side,
			"max_wrist_dev_deg": snappedf(max_wrist_dev_deg, 0.1),
			"worst_wrist_dev": worst_wrist_dev_side,
			"max_wrist_twist_deg": snappedf(max_wrist_twist_deg, 0.1),
			"worst_wrist_twist": worst_wrist_twist_side,
			"min_elbow_flex_deg": snappedf(min_elbow_flex_deg, 0.1),
			"max_elbow_flex_deg": snappedf(max_elbow_flex_deg, 0.1),
			"min_elbow_torso_m": snappedf(min_elbow_torso_m, 0.001),
			"min_wrist_torso_m": snappedf(min_wrist_torso_m, 0.001),
			"max_locked_sole_skyward_deg": snappedf(max_locked_sole_skyward_deg, 0.1),
			"max_locked_toe_pitch_deg": snappedf(max_locked_toe_pitch_deg, 0.1),
			"max_finger_hyperext_deg": snappedf(max_finger_hyperext_deg, 0.1),
			"worst_finger_hyperext": worst_finger_hyperext,
			"max_finger_joint_bend_deg": snappedf(max_finger_joint_bend_deg, 0.1),
			"worst_finger_joint": worst_finger_joint,
			"min_weapon_grip_inward_deg": snappedf(min_weapon_grip_inward_deg, 0.1) if armed_r else null,
		},
	}
