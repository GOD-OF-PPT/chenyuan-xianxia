extends SceneTree
## Headless inspector for TA-12 ② CI Data Lint (`tools/lint_combat_anims.py`).
## Loads all 4 baked combat AnimationLibrary `.res` files and their Tripo GLB rigs,
## reports clip inventory, clip durations, 60Hz foot-lock consistency (`G-C10`),
## and 60Hz biomechanical / anatomical sanity metrics (`anatomy_limits`).

const GuRigCalibMod = preload("res://src/presentation/world3d/actors/gu_rig_calibration.gd")
const TripoRigMod = preload("res://src/presentation/world3d/actors/tripo_character_rig_3d.gd")
const AnimTimingMod = preload("res://src/core_rules/anim_clip_timing.gd")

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

const THRUST_CONTACT_U_BY_CLIP: Dictionary = {
	"wuxia/sword_thrust": 0.28,
	"wuxia/sword_qi_release": 0.24,
	"wuxia/sword_seal_snap": 0.06,
	"pei/pei_thrust": 0.26,
	"pei/pei_flurry": 0.70,
	"pei/pei_challenge_point": 0.26,
}


func _initialize() -> void:
	var report: Dictionary = {
		"libraries": {},
		"foot_lock_checks": [],
		"anatomy_checks": [],
		"runtime_checks": [],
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

	_run_runtime_60hz_checks(report)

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
	var rest_char_b: Dictionary = {}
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
		rest_char_b[bi] = (acc * sk.get_bone_global_rest(bi)).basis.orthonormalized()

	var hf_r: Dictionary = GuRigCalibMod.compute_hand_rest_frame(sk, acc, "Right")
	var hf_l: Dictionary = GuRigCalibMod.compute_hand_rest_frame(sk, acc, "Left")
	var limb_hinges: Dictionary = GuRigCalibMod.compute_limb_rest_hinge_axes(sk, acc)

	var wpn_key: String = ""
	if glb_path.contains("gu_changqing"):
		wpn_key = "wpn_gu_qingfeng_sword"
	elif glb_path.contains("pei_zhao"):
		wpn_key = "wpn_pei_frost_blade"
	elif glb_path.contains("rogue"):
		wpn_key = "wpn_rogue_saber"
	elif glb_path.contains("shaman"):
		wpn_key = "wpn_shaman_staff"
	var wpn_sock_b: Basis = Basis.IDENTITY
	if wpn_key != "":
		wpn_sock_b = GuRigCalibMod.compute_anatomical_weapon_socket(sk, acc, wpn_key).basis.orthonormalized()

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
		"rest_char_b": rest_char_b,
		"limb_hinges": limb_hinges,
		"wpn_sock_b": wpn_sock_b,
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


func _measure_axial_twist_deg(sk: Skeleton3D, bi: int, child_bi: int, q_rest: Quaternion) -> float:
	if bi < 0 or child_bi < 0:
		return 0.0
	var shaft_raw: Vector3 = sk.get_bone_rest(child_bi).origin
	if shaft_raw.length_squared() < 1e-8:
		return 0.0
	var shaft: Vector3 = shaft_raw.normalized()
	var q_pose: Quaternion = sk.get_bone_pose_rotation(bi).normalized()
	var q_rel: Quaternion = (q_rest.inverse() * q_pose).normalized()
	if q_rel.w < 0.0:
		q_rel = -q_rel
	var prj: Vector3 = shaft * Vector3(q_rel.x, q_rel.y, q_rel.z).dot(shaft)
	var q_tw: Quaternion = Quaternion(prj.x, prj.y, prj.z, q_rel.w)
	if q_tw.length_squared() < 1e-8:
		return 0.0
	q_tw = q_tw.normalized()
	return rad_to_deg(2.0 * acos(clampf(absf(q_tw.w), 0.0, 1.0)))


func _is_armed_right_clip(clip_name: String) -> bool:
	if clip_name.begins_with("shen/") or clip_name.begins_with("enemy/golem_"):
		return false
	return true


func _inspect_clip_60hz(clip_name: String, anim: Animation, tl: int, tr: int, rig_d: Dictionary) -> Dictionary:
	var sk: Skeleton3D = rig_d["sk"] as Skeleton3D
	var s2c: Transform3D = rig_d["skel_to_char"] as Transform3D
	var bmap: Dictionary = rig_d["bmap"] as Dictionary
	var rest_char_b: Dictionary = rig_d["rest_char_b"] as Dictionary
	var limb_hinges: Dictionary = rig_d["limb_hinges"] as Dictionary
	var wpn_sock_b: Basis = rig_d["wpn_sock_b"] as Basis
	var hf_r: Dictionary = rig_d["hand_frame_r"] as Dictionary
	var hf_l: Dictionary = rig_d["hand_frame_l"] as Dictionary
	var rest_fp: Dictionary = rig_d["rest_foot_pitch_deg"] as Dictionary
	var rest_tp: Dictionary = rig_d["rest_toe_pitch_deg"] as Dictionary

	var b_hips: int = int(bmap.get("Hips", -1))
	var b_lf: int = int(bmap.get("LeftFoot", -1))
	var b_rf: int = int(bmap.get("RightFoot", -1))
	var b_lt: int = int(bmap.get("LeftToeBase", b_lf))
	var b_rt: int = int(bmap.get("RightToeBase", b_rf))
	var b_lte: int = int(bmap.get("LeftToe_End", -1))
	var b_rte: int = int(bmap.get("RightToe_End", -1))

	var b_spine: int = int(bmap.get("Spine", b_hips))
	var b_spine2: int = int(bmap.get("Spine2", int(bmap.get("Spine1", b_spine))))
	var b_neck: int = int(bmap.get("Neck", b_spine2))
	var b_head: int = int(bmap.get("Head", b_neck))

	var leg_bones: Dictionary = {}
	for side_l: String in ["Left", "Right"]:
		var b_ul: int = int(bmap.get(side_l + "UpLeg", -1))
		var b_lg: int = int(bmap.get(side_l + "Leg", -1))
		var b_ft: int = int(bmap.get(side_l + "Foot", -1))
		leg_bones[side_l] = {
			"upleg": b_ul,
			"leg": b_lg,
			"foot": b_ft,
			"q_upleg_rest": sk.get_bone_rest(b_ul).basis.orthonormalized().get_rotation_quaternion() if b_ul >= 0 else Quaternion.IDENTITY,
		}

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
		var b_a_i: int = int(bmap.get(side + "Arm", -1))
		var b_h: int = int(bmap.get(side + "Hand", -1))
		var q_h_rest: Quaternion = Quaternion.IDENTITY
		if b_h >= 0:
			q_h_rest = sk.get_bone_rest(b_h).basis.orthonormalized().get_rotation_quaternion()
		arm_bones[side] = {
			"arm": b_a_i,
			"forearm": int(bmap.get(side + "ForeArm", -1)),
			"hand": b_h,
			"mid1": int(bmap.get(side + "HandMiddle1", -1)),
			"q_arm_rest": sk.get_bone_rest(b_a_i).basis.orthonormalized().get_rotation_quaternion() if b_a_i >= 0 else Quaternion.IDENTITY,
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
	var has_thrust_check: bool = THRUST_CONTACT_U_BY_CLIP.has(clip_name)
	var thrust_contact_t: float = float(THRUST_CONTACT_U_BY_CLIP.get(clip_name, -1.0)) * anim.length
	var best_thrust_dt: float = 999.0
	var contact_blade_elevation_deg: float = 0.0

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
	var max_elbow_hinge_err_deg: float = 0.0
	var worst_elbow_hinge: String = ""
	var max_knee_hinge_err_deg: float = 0.0
	var worst_knee_hinge: String = ""
	var max_knee_flex_deg: float = 0.0
	var max_upper_arm_twist_deg: float = 0.0
	var max_forearm_back_fold: float = 0.0
	var worst_forearm_back_fold: String = ""
	var max_thigh_twist_deg: float = 0.0
	var max_hip_foot_yaw_delta_deg: float = 0.0
	var max_neck_chest_yaw_deg: float = 0.0
	var max_neck_chest_pitch_deg: float = 0.0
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
		var xf_lf: Transform3D = _fk_char_xf(sk, s2c, b_lf, memo)
		var xf_rf: Transform3D = _fk_char_xf(sk, s2c, b_rf, memo)
		var p_lf: Vector3 = xf_lf.origin
		var p_rf: Vector3 = xf_rf.origin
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

		# 1. Locked-foot sole pitch, ToeBase flatness, and hip-vs-locked-foot yaw delta
		var hips_yaw_rad: float = 0.0
		if b_hips >= 0 and rest_char_b.has(b_hips):
			var d_hips: Basis = _fk_char_xf(sk, s2c, b_hips, memo).basis.orthonormalized() * (rest_char_b[b_hips] as Basis).inverse()
			var f_hips: Vector3 = d_hips * Vector3(0.0, 0.0, 1.0)
			hips_yaw_rad = atan2(f_hips.x, f_hips.z)

		for f_spec: Array in [
			["Left", l_lock, p_lf, p_lt, b_lte, b_lf, xf_lf],
			["Right", r_lock, p_rf, p_rt, b_rte, b_rf, xf_rf],
		]:
			var f_side: String = str(f_spec[0])
			var is_locked: bool = bool(f_spec[1])
			if not is_locked:
				continue
			var pf: Vector3 = f_spec[2] as Vector3
			var pt: Vector3 = f_spec[3] as Vector3
			var b_te: int = int(f_spec[4])
			var b_ft_i: int = int(f_spec[5])
			var xf_ft_i: Transform3D = f_spec[6] as Transform3D
			var fv: Vector3 = (pt - pf).normalized()
			var cur_fp_deg: float = rad_to_deg(asin(clampf(fv.y, -1.0, 1.0)))
			var skyward_deg: float = cur_fp_deg - float(rest_fp[f_side])
			max_locked_sole_skyward_deg = maxf(max_locked_sole_skyward_deg, skyward_deg)
			if b_te >= 0:
				var pte: Vector3 = _fk_char_xf(sk, s2c, b_te, memo).origin
				var tv: Vector3 = (pte - pt).normalized()
				var toe_p_deg: float = absf(rad_to_deg(asin(clampf(tv.y, -1.0, 1.0))) - float(rest_tp[f_side]))
				max_locked_toe_pitch_deg = maxf(max_locked_toe_pitch_deg, toe_p_deg)
			if b_hips >= 0 and b_ft_i >= 0 and rest_char_b.has(b_ft_i):
				var d_ft: Basis = xf_ft_i.basis.orthonormalized() * (rest_char_b[b_ft_i] as Basis).inverse()
				var f_ft: Vector3 = d_ft * Vector3(0.0, 0.0, 1.0)
				var ft_yaw_rad: float = atan2(f_ft.x, f_ft.z)
				var hf_yaw_deg: float = absf(rad_to_deg(wrapf(hips_yaw_rad - ft_yaw_rad, -PI, PI)))
				max_hip_foot_yaw_delta_deg = maxf(max_hip_foot_yaw_delta_deg, hf_yaw_deg)

		# 1b. Lower-limb 1-DOF knee hinge alignment, knee flexion, & femur axial twist
		for side_l2: String in ["Left", "Right"]:
			var lb: Dictionary = leg_bones[side_l2] as Dictionary
			var b_ul2: int = int(lb["upleg"])
			var b_lg2: int = int(lb["leg"])
			var b_ft2: int = int(lb["foot"])
			if b_ul2 < 0 or b_lg2 < 0 or b_ft2 < 0:
				continue
			var xf_ul: Transform3D = _fk_char_xf(sk, s2c, b_ul2, memo)
			var p_ul: Vector3 = xf_ul.origin
			var p_lg: Vector3 = _fk_char_xf(sk, s2c, b_lg2, memo).origin
			var p_ft2: Vector3 = _fk_char_xf(sk, s2c, b_ft2, memo).origin
			var v_ul: Vector3 = (p_lg - p_ul).normalized()
			var v_lg: Vector3 = (p_ft2 - p_lg).normalized()
			var knee_deg: float = rad_to_deg(acos(clampf(v_ul.dot(v_lg), -1.0, 1.0)))
			max_knee_flex_deg = maxf(max_knee_flex_deg, knee_deg)
			var th_tw: float = _measure_axial_twist_deg(sk, b_ul2, b_lg2, lb["q_upleg_rest"] as Quaternion)
			max_thigh_twist_deg = maxf(max_thigh_twist_deg, th_tw)
			if knee_deg >= 15.0 and limb_hinges.has(b_ul2):
				var kn_geom: Vector3 = v_ul.cross(v_lg)
				if kn_geom.length_squared() > 1e-6:
					kn_geom = kn_geom.normalized()
					var kn_h: Vector3 = (xf_ul.basis.orthonormalized() * (limb_hinges[b_ul2] as Vector3)).normalized()
					kn_h = (kn_h - v_ul * kn_h.dot(v_ul)).normalized()
					var kn_err: float = rad_to_deg(acos(clampf(kn_h.dot(kn_geom), -1.0, 1.0)))
					if kn_err > max_knee_hinge_err_deg:
						max_knee_hinge_err_deg = kn_err
						worst_knee_hinge = "%s(flex=%.0f,err=%.1f)@%.2fs" % [side_l2, knee_deg, kn_err, t]

		# 2. Torso segment for elbow/wrist clearance + cervical Head-vs-Spine2 yaw & pitch bounds
		var p_sp: Vector3 = _fk_char_xf(sk, s2c, b_spine, memo).origin
		var xf_sp2: Transform3D = _fk_char_xf(sk, s2c, b_spine2, memo)
		var p_sp2: Vector3 = xf_sp2.origin
		var p_nk: Vector3 = _fk_char_xf(sk, s2c, b_neck, memo).origin
		var torso_y_lo: float = minf(p_sp.y, p_sp2.y) - 0.04
		var torso_y_hi: float = maxf(p_sp2.y, p_nk.y) + 0.02
		if b_spine2 >= 0 and b_head >= 0 and rest_char_b.has(b_spine2) and rest_char_b.has(b_head):
			var d_sp2: Basis = xf_sp2.basis.orthonormalized() * (rest_char_b[b_spine2] as Basis).inverse()
			var d_hd: Basis = _fk_char_xf(sk, s2c, b_head, memo).basis.orthonormalized() * (rest_char_b[b_head] as Basis).inverse()
			var d_cerv: Basis = d_sp2.inverse() * d_hd
			var f_cerv: Vector3 = (d_cerv * Vector3(0.0, 0.0, 1.0)).normalized()
			max_neck_chest_yaw_deg = maxf(max_neck_chest_yaw_deg, absf(rad_to_deg(atan2(f_cerv.x, f_cerv.z))))
			max_neck_chest_pitch_deg = maxf(max_neck_chest_pitch_deg, absf(rad_to_deg(asin(clampf(-f_cerv.y, -1.0, 1.0)))))

		# 3. Upper-limb biomechanics: elbow flexion, 1-DOF elbow hinge alignment, humerus twist, back-fold, torso clearance, wrist & fingers
		var b_la_tor: int = int((arm_bones["Left"] as Dictionary)["arm"])
		var b_ra_tor: int = int((arm_bones["Right"] as Dictionary)["arm"])
		var x_tor: Vector3 = Vector3(1.0, 0.0, 0.0)
		if b_la_tor >= 0 and b_ra_tor >= 0:
			var xt_v: Vector3 = _fk_char_xf(sk, s2c, b_la_tor, memo).origin - _fk_char_xf(sk, s2c, b_ra_tor, memo).origin
			xt_v.y = 0.0
			if xt_v.length_squared() > 1e-6:
				x_tor = xt_v.normalized()
		var z_tor: Vector3 = x_tor.cross(Vector3.UP).normalized()

		for side: String in ["Left", "Right"]:
			var ab: Dictionary = arm_bones[side] as Dictionary
			var b_a: int = int(ab["arm"])
			var b_fa: int = int(ab["forearm"])
			var b_h: int = int(ab["hand"])
			var b_m1: int = int(ab["mid1"])
			var hf: Dictionary = ab["hf"] as Dictionary
			if b_a < 0 or b_fa < 0 or b_h < 0 or b_m1 < 0 or hf.is_empty():
				continue

			var xf_a: Transform3D = _fk_char_xf(sk, s2c, b_a, memo)
			var p_a: Vector3 = xf_a.origin
			var p_fa: Vector3 = _fk_char_xf(sk, s2c, b_fa, memo).origin
			var xf_h: Transform3D = _fk_char_xf(sk, s2c, b_h, memo)
			var p_h: Vector3 = xf_h.origin
			var p_m1: Vector3 = _fk_char_xf(sk, s2c, b_m1, memo).origin

			# Elbow flexion (0 = dead straight, 90 = right angle, 145 = tight fold) & 1-DOF elbow hinge alignment
			var u_ua: Vector3 = (p_fa - p_a).normalized()
			var u_fa: Vector3 = (p_h - p_fa).normalized()
			var elbow_deg: float = rad_to_deg(acos(clampf(u_ua.dot(u_fa), -1.0, 1.0)))
			min_elbow_flex_deg = minf(min_elbow_flex_deg, elbow_deg)
			max_elbow_flex_deg = maxf(max_elbow_flex_deg, elbow_deg)
			var ua_tw: float = _measure_axial_twist_deg(sk, b_a, b_fa, ab["q_arm_rest"] as Quaternion)
			max_upper_arm_twist_deg = maxf(max_upper_arm_twist_deg, ua_tw)
			if elbow_deg >= 35.0:
				var u_fa_z: float = u_fa.dot(z_tor)
				if u_fa_z < -0.25:
					var bf_v: float = -u_fa_z
					if bf_v > max_forearm_back_fold:
						max_forearm_back_fold = bf_v
						worst_forearm_back_fold = "%s(flex=%.0f,bk=%.2f)@%.2fs" % [side, elbow_deg, bf_v, t]
			if elbow_deg >= 15.0 and limb_hinges.has(b_a):
				var el_geom: Vector3 = u_ua.cross(u_fa)
				if el_geom.length_squared() > 1e-6:
					el_geom = el_geom.normalized()
					var el_h: Vector3 = (xf_a.basis.orthonormalized() * (limb_hinges[b_a] as Vector3)).normalized()
					el_h = (el_h - u_ua * el_h.dot(u_ua)).normalized()
					var el_err: float = rad_to_deg(acos(clampf(el_h.dot(el_geom), -1.0, 1.0)))
					if el_err > max_elbow_hinge_err_deg:
						max_elbow_hinge_err_deg = el_err
						worst_elbow_hinge = "%s(flex=%.0f,err=%.1f)@%.2fs" % [side, elbow_deg, el_err, t]

			if has_thrust_check and side == "Right":
				var dt_c: float = absf(t - thrust_contact_t)
				if dt_c < best_thrust_dt:
					best_thrust_dt = dt_c
					var blade_dir_c: Vector3 = (xf_h.basis.orthonormalized() * wpn_sock_b * Vector3(0.0, 0.0, -1.0)).normalized()
					contact_blade_elevation_deg = rad_to_deg(asin(clampf(blade_dir_c.y, -1.0, 1.0)))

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
			"max_elbow_hinge_err_deg": snappedf(max_elbow_hinge_err_deg, 0.1),
			"worst_elbow_hinge": worst_elbow_hinge,
			"max_knee_hinge_err_deg": snappedf(max_knee_hinge_err_deg, 0.1),
			"worst_knee_hinge": worst_knee_hinge,
			"max_knee_flex_deg": snappedf(max_knee_flex_deg, 0.1),
			"max_upper_arm_twist_deg": snappedf(max_upper_arm_twist_deg, 0.1),
			"max_forearm_back_fold": snappedf(max_forearm_back_fold, 0.001),
			"worst_forearm_back_fold": worst_forearm_back_fold,
			"max_thigh_twist_deg": snappedf(max_thigh_twist_deg, 0.1),
			"max_hip_foot_yaw_delta_deg": snappedf(max_hip_foot_yaw_delta_deg, 0.1),
			"max_neck_chest_yaw_deg": snappedf(max_neck_chest_yaw_deg, 0.1),
			"max_neck_chest_pitch_deg": snappedf(max_neck_chest_pitch_deg, 0.1),
			"contact_blade_elevation_deg": snappedf(contact_blade_elevation_deg, 0.1) if has_thrust_check else null,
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


func _sample_live_rig_arms(
	rig: TripoCharacterRig3D,
	q_arm_rest_map: Dictionary,
	limb_hinges: Dictionary,
	tag_t: float,
	acc: Dictionary
) -> void:
	var sk: Skeleton3D = rig.skeleton
	if sk == null:
		return
	var b_la: int = rig._bidx("LeftArm")
	var b_ra: int = rig._bidx("RightArm")
	var x_tor: Vector3 = Vector3(1.0, 0.0, 0.0)
	if b_la >= 0 and b_ra >= 0:
		var xt_v: Vector3 = rig._char_pos(b_la) - rig._char_pos(b_ra)
		xt_v.y = 0.0
		if xt_v.length_squared() > 1e-6:
			x_tor = xt_v.normalized()
	var z_tor: Vector3 = x_tor.cross(Vector3.UP).normalized()

	for side: String in ["Left", "Right"]:
		var b_a: int = rig._bidx(side + "Arm")
		var b_fa: int = rig._bidx(side + "ForeArm")
		var b_h: int = rig._bidx(side + "Hand")
		var b_m1: int = rig._bidx(side + "HandMiddle1")
		if b_a < 0 or b_fa < 0 or b_h < 0 or b_m1 < 0:
			continue
		var p_a: Vector3 = rig._char_pos(b_a)
		var p_fa: Vector3 = rig._char_pos(b_fa)
		var p_h: Vector3 = rig._char_pos(b_h)
		var p_m1: Vector3 = rig._char_pos(b_m1)
		var u_ua: Vector3 = (p_fa - p_a).normalized()
		var u_fa: Vector3 = (p_h - p_fa).normalized()
		var u_hand: Vector3 = (p_m1 - p_h).normalized()

		var elbow_deg: float = rad_to_deg(acos(clampf(u_ua.dot(u_fa), -1.0, 1.0)))
		if elbow_deg > float(acc["max_elbow_flex_deg"]):
			acc["max_elbow_flex_deg"] = elbow_deg

		var ua_tw: float = _measure_axial_twist_deg(sk, b_a, b_fa, q_arm_rest_map[b_a] as Quaternion)
		if ua_tw > float(acc["max_upper_arm_twist_deg"]):
			acc["max_upper_arm_twist_deg"] = ua_tw
			acc["worst_upper_arm_twist"] = "%s(tw=%.1f,fl=%.0f)@%.2fs" % [side, ua_tw, elbow_deg, tag_t]

		if elbow_deg >= 15.0 and limb_hinges.has(b_a):
			var el_geom: Vector3 = u_ua.cross(u_fa)
			if el_geom.length_squared() > 1e-6:
				el_geom = el_geom.normalized()
				var el_h: Vector3 = (rig._char_basis_ortho(b_a) * (limb_hinges[b_a] as Vector3)).normalized()
				el_h = (el_h - u_ua * el_h.dot(u_ua)).normalized()
				var el_err: float = rad_to_deg(acos(clampf(el_h.dot(el_geom), -1.0, 1.0)))
				if el_err > float(acc["max_elbow_hinge_err_deg"]):
					acc["max_elbow_hinge_err_deg"] = el_err
					acc["worst_elbow_hinge"] = "%s(flex=%.0f,err=%.1f)@%.2fs" % [side, elbow_deg, el_err, tag_t]

		if elbow_deg >= 35.0:
			var u_fa_z: float = u_fa.dot(z_tor)
			if u_fa_z < -0.25:
				var bf_v: float = -u_fa_z
				if bf_v > float(acc["max_forearm_back_fold"]):
					acc["max_forearm_back_fold"] = bf_v
					acc["worst_forearm_back_fold"] = "%s(flex=%.0f,bk=%.2f)@%.2fs" % [side, elbow_deg, bf_v, tag_t]

		var wb_deg: float = rad_to_deg(acos(clampf(u_fa.dot(u_hand), -1.0, 1.0)))
		if wb_deg > float(acc["max_wrist_bend_deg"]):
			acc["max_wrist_bend_deg"] = wb_deg


func _run_runtime_60hz_checks(report: Dictionary) -> void:
	var role_specs: Array[Dictionary] = [
		{
			"role": "gu_changqing",
			"states": [
				["attack_1", 1, 1],
				["attack_2", 2, 2],
				["attack_3", 3, 1],
				["slash", 1, 1],
				["skill_sweep", 1, 1],
				["cast_release", 1, 1],
				["hit_heavy", 1, 1],
			],
			"transitions": [["attack_1", 1, "attack_2", 2]],
		},
		{
			"role": "shen_qinghe",
			"states": [
				["attack_1", 1, 1],
				["attack_2", 2, 2],
				["cast_release", 1, 1],
				["assist_lotus", 1, 1],
				["hit_heavy", 1, 1],
			],
			"transitions": [["attack_1", 1, "attack_2", 2]],
		},
		{
			"role": "pei_zhao",
			"states": [
				["attack_1", 1, 1],
				["attack_2", 2, 2],
				["attack_3", 3, 1],
				["cast_release", 1, 1],
				["pei_sky_pierce", 1, 1],
				["hit_heavy", 1, 1],
			],
			"transitions": [["attack_1", 1, "attack_2", 2]],
		},
		{
			"role": "enemy_rogue_cultivator",
			"states": [
				["attack_1", 1, 1],
				["attack_2", 2, 2],
				["cast_release", 1, 1],
				["hit", 1, 1],
			],
			"transitions": [["attack_1", 1, "attack_2", 2]],
		},
		{
			"role": "enemy_miasma_shaman",
			"states": [
				["attack_1", 1, 1],
				["attack_2", 2, 2],
				["cast_release", 1, 1],
				["hit", 1, 1],
			],
			"transitions": [],
		},
		{
			"role": "enemy_wood_golem",
			"states": [
				["attack_1", 1, 1],
				["attack_2", 2, 2],
				["cast_release", 1, 1],
				["hit", 1, 1],
			],
			"transitions": [],
		},
	]

	var dt: float = 1.0 / 60.0
	var out_list: Array = report["runtime_checks"] as Array

	for rspec: Dictionary in role_specs:
		var role_id: String = str(rspec["role"])
		var rig: TripoCharacterRig3D = TripoRigMod.new() as TripoCharacterRig3D
		root.add_child(rig)
		var ok_setup: bool = rig.setup_gu_changqing() if role_id == "gu_changqing" else rig.setup_humanoid(role_id)
		if not ok_setup or rig.skeleton == null:
			(report["errors"] as Array).append("Failed runtime setup for role: " + role_id)
			root.remove_child(rig)
			rig.free()
			continue
		rig.force_unsheathed_override = 1
		rig.draw_progress_u = 1.0

		var q_arm_rest_map: Dictionary = {}
		for side_r: String in ["Left", "Right"]:
			var ba_r: int = rig._bidx(side_r + "Arm")
			if ba_r >= 0:
				q_arm_rest_map[ba_r] = rig.skeleton.get_bone_rest(ba_r).basis.orthonormalized().get_rotation_quaternion()
		var limb_hinges: Dictionary = GuRigCalibMod.compute_limb_rest_hinge_axes(rig.skeleton, rig._skel_to_char)

		for st_arr: Array in (rspec["states"] as Array):
			var st_name: String = str(st_arr[0])
			var combo_i: int = int(st_arr[1])
			var cycles: int = int(st_arr[2])
			var vdur: float = 1.65
			if st_name != "slash":
				vdur = maxf(0.24, AnimTimingMod.get_visual_duration(role_id, st_name, combo_i))
			elif rig.anim_player != null and rig.anim_player.has_animation("wuxia/sword_slash_combo"):
				vdur = rig.anim_player.get_animation("wuxia/sword_slash_combo").length
			var clip_id: String = rig._peek_target_clip_id(st_name, combo_i, false)
			var acc: Dictionary = {
				"max_upper_arm_twist_deg": 0.0,
				"worst_upper_arm_twist": "",
				"max_elbow_hinge_err_deg": 0.0,
				"worst_elbow_hinge": "",
				"max_elbow_flex_deg": 0.0,
				"max_forearm_back_fold": 0.0,
				"worst_forearm_back_fold": "",
				"max_wrist_bend_deg": 0.0,
			}
			rig.force_instant_pose = true
			rig.step_rig(st_name, 0.0, dt, combo_i, 0.0, 1.0, 0.0, 0.0)
			rig.force_instant_pose = false
			var n_frames: int = maxi(2, int(ceil(vdur / dt)))
			for cyc: int in range(cycles):
				for fi: int in range(n_frames + 1):
					var t_now: float = minf(vdur, float(fi) * dt)
					rig.step_rig(st_name, t_now, dt, combo_i, 0.0, 1.0, 0.0, 0.0)
					_sample_live_rig_arms(rig, q_arm_rest_map, limb_hinges, float(cyc) * vdur + t_now, acc)
			out_list.append({
				"role": role_id,
				"state": st_name,
				"clip": clip_id,
				"cycles": cycles,
				"max_upper_arm_twist_deg": snappedf(float(acc["max_upper_arm_twist_deg"]), 0.1),
				"worst_upper_arm_twist": str(acc["worst_upper_arm_twist"]),
				"max_elbow_hinge_err_deg": snappedf(float(acc["max_elbow_hinge_err_deg"]), 0.1),
				"worst_elbow_hinge": str(acc["worst_elbow_hinge"]),
				"max_elbow_flex_deg": snappedf(float(acc["max_elbow_flex_deg"]), 0.1),
				"max_forearm_back_fold": snappedf(float(acc["max_forearm_back_fold"]), 0.001),
				"worst_forearm_back_fold": str(acc["worst_forearm_back_fold"]),
				"max_wrist_bend_deg": snappedf(float(acc["max_wrist_bend_deg"]), 0.1),
			})

		for tr_arr: Array in (rspec["transitions"] as Array):
			var st_a: String = str(tr_arr[0])
			var c_a: int = int(tr_arr[1])
			var st_b: String = str(tr_arr[2])
			var c_b: int = int(tr_arr[3])
			var vdur_a: float = maxf(0.24, AnimTimingMod.get_visual_duration(role_id, st_a, c_a))
			var vdur_b: float = maxf(0.24, AnimTimingMod.get_visual_duration(role_id, st_b, c_b))
			var acc_t: Dictionary = {
				"max_upper_arm_twist_deg": 0.0,
				"worst_upper_arm_twist": "",
				"max_elbow_hinge_err_deg": 0.0,
				"worst_elbow_hinge": "",
				"max_elbow_flex_deg": 0.0,
				"max_forearm_back_fold": 0.0,
				"worst_forearm_back_fold": "",
				"max_wrist_bend_deg": 0.0,
			}
			rig.force_instant_pose = true
			rig.step_rig(st_a, 0.0, dt, c_a, 0.0, 1.0, 0.0, 0.0)
			rig.force_instant_pose = false
			var n_a: int = maxi(4, int(ceil((vdur_a * 0.55) / dt)))
			for fa: int in range(n_a):
				rig.step_rig(st_a, float(fa) * dt, dt, c_a, 0.0, 1.0, 0.0, 0.0)
			var n_b: int = maxi(4, int(ceil(vdur_b / dt)))
			for fb: int in range(n_b + 1):
				var tb: float = minf(vdur_b, float(fb) * dt)
				rig.step_rig(st_b, tb, dt, c_b, 0.0, 1.0, 0.0, 0.0)
				_sample_live_rig_arms(rig, q_arm_rest_map, limb_hinges, tb, acc_t)
			out_list.append({
				"role": role_id,
				"state": st_a + "->" + st_b,
				"clip": rig._peek_target_clip_id(st_b, c_b, false),
				"cycles": 1,
				"max_upper_arm_twist_deg": snappedf(float(acc_t["max_upper_arm_twist_deg"]), 0.1),
				"worst_upper_arm_twist": str(acc_t["worst_upper_arm_twist"]),
				"max_elbow_hinge_err_deg": snappedf(float(acc_t["max_elbow_hinge_err_deg"]), 0.1),
				"worst_elbow_hinge": str(acc_t["worst_elbow_hinge"]),
				"max_elbow_flex_deg": snappedf(float(acc_t["max_elbow_flex_deg"]), 0.1),
				"max_forearm_back_fold": snappedf(float(acc_t["max_forearm_back_fold"]), 0.001),
				"worst_forearm_back_fold": str(acc_t["worst_forearm_back_fold"]),
				"max_wrist_bend_deg": snappedf(float(acc_t["max_wrist_bend_deg"]), 0.1),
			})

		root.remove_child(rig)
		rig.free()
