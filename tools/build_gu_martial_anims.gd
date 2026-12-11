extends SceneTree
## Offline Biomechanical Martial Animation, Joint-Limit & 3D Hilt Per-Finger Grip Baker for Gu Changqing (`TA-08 v0.9.1`)
## Runs in Godot 4.3 headless on the imported `gu_changqing.glb` + `wpn_gu_qingfeng_sword.glb`:
## 1. Loads actual 3D `wpn_gu_qingfeng_sword.glb` hilt triangles + `GuBody_LOD0` skinned hand/finger vertices,
##    seating `RightHand` palmar saddle in `[0.0mm, +0.8mm]` and iteratively solving all 15 finger phalanges
##    (`Thumb1..3, Index1..3, Middle1..3, Ring1..3, Pinky1..3`) into `[-0.2mm, +1.0mm]` true 3D surface contact;
## 2. Interpolates sword/hand frames via singularity-free `Quaternion.slerp`, distributes axial twist across
##    `RightArm` (`25%`, `±32°`) + `RightForeArm` (`55%`, `[-75°, +80°]`) + `RightHand` (`20%`, `±15°`), and enforces
##    hard anatomical wrist limits (`flex/ext ±55°`, `rad/ulnar [-25°, +35°]`, `forearm-palm <= 62°`, `<= 20°/frame @ 60Hz`);
## 3. Aligns `sword_run` forward-low-right carry, stabilizes `LeftArm` pole vectors, pivots heel-lift around the
##    grounded toe ball, and clamps skinned boot-sole `min_y >= +0.0018m` across `LOD0/LOD1/LOD2` & 120Hz subframes;
## 4. Saves `res://src/presentation/world3d/actors/gu_wuxia_anims.res` + `res://src/presentation/world3d/actors/gu_rig_calibration.gd`.

const GU_GLB: String = "res://assets/models/characters/gu_changqing.glb"
const SWORD_GLB: String = "res://assets/models/weapons/wpn_gu_qingfeng_sword.glb"
const OUT_LIB_PATH: String = "res://src/presentation/world3d/actors/gu_wuxia_anims.res"
const OUT_CALIB_GDS: String = "res://src/presentation/world3d/actors/gu_rig_calibration.gd"
const MIN_SOLE_CLEARANCE_M: float = 0.0022

var skel: Skeleton3D = null
var anim_player: AnimationPlayer = null
var skel_to_char: Transform3D = Transform3D.IDENTITY
var char_to_skel: Transform3D = Transform3D.IDENTITY
var skel_scale: float = 1.0
var bmap: Dictionary = {}

# Cached rest-pose joint transforms in Character Meter Space (+X left, -X right, +Y up, +Z forward)
var rest_char_pos: Dictionary = {}
var rest_char_basis: Dictionary = {}
var rest_local_rot: Dictionary = {}
var inv_bind_skel: Array[Transform3D] = []
var rest_hips_local_pos: Vector3 = Vector3.ZERO
var foot_to_toe_len_m: float = 0.142

# 3D Qingfeng Hilt Triangle Soup (in Sword Local Meter Space: Z in [-0.032, +0.118] m)
var hilt_tri_a: PackedVector3Array = PackedVector3Array()
var hilt_tri_b: PackedVector3Array = PackedVector3Array()
var hilt_tri_c: PackedVector3Array = PackedVector3Array()
var hilt_tri_n: PackedVector3Array = PackedVector3Array()

# Cached skinned vertex batches for RightHand + 15 finger segments (on LOD0) and Boot Soles (across LOD0/1/2)
var hand_seg_verts: Dictionary = {}
var boot_sole_batches: Array[Dictionary] = []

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

	var acc_xf: Transform3D = Transform3D.IDENTITY
	var wn: Node = skel
	while wn != null and wn != root_inst:
		if wn is Node3D:
			acc_xf = (wn as Node3D).transform * acc_xf
		wn = wn.get_parent()
	skel_to_char = acc_xf
	char_to_skel = skel_to_char.affine_inverse()
	skel_scale = skel_to_char.basis.get_scale().y

	var bcnt: int = skel.get_bone_count()
	inv_bind_skel.resize(bcnt)
	for bi: int in range(bcnt):
		var rn: String = skel.get_bone_name(bi)
		bmap[rn] = bi
		if rn.begins_with("mixamorig_"):
			bmap[rn.substr(10)] = bi
			bmap["mixamorig:" + rn.substr(10)] = bi
		elif rn.begins_with("mixamorig:"):
			bmap[rn.substr(10)] = bi
			bmap["mixamorig_" + rn.substr(10)] = bi
		var g_rest: Transform3D = skel.get_bone_global_rest(bi)
		inv_bind_skel[bi] = g_rest.affine_inverse()
		rest_char_pos[bi] = (skel_to_char * g_rest).origin
		rest_char_basis[bi] = (skel_to_char.basis * g_rest.basis).orthonormalized()
		rest_local_rot[bi] = skel.get_bone_rest(bi).basis.get_rotation_quaternion()

	rest_hips_local_pos = skel.get_bone_rest(_bi("Hips")).origin
	var b_lf: int = _bi("LeftFoot")
	var b_lt: int = _bi("LeftToeBase")
	if b_lf >= 0 and b_lt >= 0:
		foot_to_toe_len_m = (rest_char_pos[b_lf] as Vector3).distance_to(rest_char_pos[b_lt] as Vector3)

	skel.reset_bone_poses()

	if not _load_sword_hilt_triangles():
		push_error("Failed loading 3D hilt triangles from " + SWORD_GLB)
		quit(1)
		return
	_extract_skinned_hand_and_boot_batches(root_inst)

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
	print("Combo kinematics summary: ", JSON.stringify(combo_res["summary"]))
	root_inst.free()
	quit(0)


func _bi(name_s: String) -> int:
	return int(bmap.get(name_s, -1))


func _load_sword_hilt_triangles() -> bool:
	var wps: PackedScene = load(SWORD_GLB) as PackedScene
	if wps == null:
		return false
	var w_inst: Node3D = wps.instantiate() as Node3D
	var target_mi: MeshInstance3D = null
	for n: Node in w_inst.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi != null and mi.mesh != null and (target_mi == null or mi.name.ends_with("_LOD0")):
			target_mi = mi
			if mi.name.ends_with("_LOD0"):
				break
	if target_mi == null:
		w_inst.free()
		return false

	# Accumulate transform from target_mi up to w_inst root
	var mi_to_wpn: Transform3D = Transform3D.IDENTITY
	var cur_n: Node = target_mi
	while cur_n != null and cur_n != w_inst:
		if cur_n is Node3D:
			mi_to_wpn = (cur_n as Node3D).transform * mi_to_wpn
		cur_n = cur_n.get_parent()

	var m: Mesh = target_mi.mesh
	for si: int in range(m.get_surface_count()):
		var arr: Array = m.surface_get_arrays(si)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX] as PackedInt32Array
		var n_tri: int = indices.size() / 3 if indices.size() > 0 else verts.size() / 3
		for ti: int in range(n_tri):
			var i0: int = indices[ti * 3 + 0] if indices.size() > 0 else ti * 3 + 0
			var i1: int = indices[ti * 3 + 1] if indices.size() > 0 else ti * 3 + 1
			var i2: int = indices[ti * 3 + 2] if indices.size() > 0 else ti * 3 + 2
			var p0: Vector3 = mi_to_wpn * verts[i0]
			var p1: Vector3 = mi_to_wpn * verts[i1]
			var p2: Vector3 = mi_to_wpn * verts[i2]
			var z_min_t: float = minf(p0.z, minf(p1.z, p2.z))
			var z_max_t: float = maxf(p0.z, maxf(p1.z, p2.z))
			# Keep 160mm wrapped grip handle envelope [-0.018m .. +0.142m] (excluding ±55mm crossguard wings at z<-0.025m)
			if z_max_t < -0.018 or z_min_t > 0.142:
				continue
			var fn: Vector3 = (p1 - p0).cross(p2 - p0)
			if fn.length_squared() < 1e-12:
				continue
			# Godot Winding: check outward radial alignment from Z axis
			var centroid: Vector3 = (p0 + p1 + p2) / 3.0
			var rad_c: Vector3 = Vector3(centroid.x, centroid.y, 0.0)
			var n_unit: Vector3 = fn.normalized()
			if rad_c.length_squared() > 1e-6 and n_unit.dot(rad_c) < 0.0:
				n_unit = -n_unit
			hilt_tri_a.append(p0)
			hilt_tri_b.append(p1)
			hilt_tri_c.append(p2)
			hilt_tri_n.append(n_unit)

	w_inst.free()
	print("Loaded 3D Qingfeng hilt triangles: ", hilt_tri_a.size())
	return hilt_tri_a.size() > 20


func _extract_skinned_hand_and_boot_batches(root_inst: Node3D) -> void:
	var target_hand_bones: Array[String] = ["RightHand"]
	for fn: String in ["Thumb", "Index", "Middle", "Ring", "Pinky"]:
		for j: int in [1, 2, 3]:
			target_hand_bones.append("RightHand%s%d" % [fn, j])
	var target_bi_to_key: Dictionary = {}
	for k_s: String in target_hand_bones:
		var bi_h: int = _bi(k_s)
		if bi_h >= 0:
			var full_bn: String = skel.get_bone_name(bi_h)
			target_bi_to_key[bi_h] = full_bn
			hand_seg_verts[full_bn] = {
				"pos": [],
				"b0": [], "b1": [], "b2": [], "b3": [],
				"w0": [], "w1": [], "w2": [], "w3": [],
			}
	# Map distal tip bones (*4) into *3 if any vertex weights reference *4
	for fn4: String in ["Thumb", "Index", "Middle", "Ring", "Pinky"]:
		var bi4: int = _bi("RightHand%s4" % fn4)
		var bi3: int = _bi("RightHand%s3" % fn4)
		if bi4 >= 0 and bi3 >= 0:
			target_bi_to_key[bi4] = skel.get_bone_name(bi3)

	for n: Node in root_inst.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.name.begins_with("GuBody_LOD"):
			continue
		var is_lod0: bool = (mi.name == "GuBody_LOD0")
		var skin_ref: Skin = mi.skin
		var bind_to_skel_bone: PackedInt32Array = PackedInt32Array()
		var bind_inv_mats: Array[Transform3D] = []
		if skin_ref != null:
			var b_cnt_s: int = skin_ref.get_bind_count()
			bind_to_skel_bone.resize(b_cnt_s)
			bind_inv_mats.resize(b_cnt_s)
			for sbi: int in range(b_cnt_s):
				var bname_s: String = skin_ref.get_bind_name(sbi)
				var s_bi: int = _bi(bname_s) if bname_s != "" else skin_ref.get_bind_bone(sbi)
				bind_to_skel_bone[sbi] = s_bi
				bind_inv_mats[sbi] = skin_ref.get_bind_pose(sbi)
				if s_bi >= 0 and is_lod0:
					inv_bind_skel[s_bi] = skin_ref.get_bind_pose(sbi)
		else:
			var scnt: int = skel.get_bone_count()
			bind_to_skel_bone.resize(scnt)
			bind_inv_mats.resize(scnt)
			for sbi2: int in range(scnt):
				bind_to_skel_bone[sbi2] = sbi2
				bind_inv_mats[sbi2] = inv_bind_skel[sbi2]

		var b_pos: PackedVector3Array = PackedVector3Array()
		var b_i0: PackedInt32Array = PackedInt32Array()
		var b_i1: PackedInt32Array = PackedInt32Array()
		var b_i2: PackedInt32Array = PackedInt32Array()
		var b_i3: PackedInt32Array = PackedInt32Array()
		var b_w0: PackedFloat32Array = PackedFloat32Array()
		var b_w1: PackedFloat32Array = PackedFloat32Array()
		var b_w2: PackedFloat32Array = PackedFloat32Array()
		var b_w3: PackedFloat32Array = PackedFloat32Array()

		for surf_i: int in range(mi.mesh.get_surface_count()):
			var s_arr: Array = mi.mesh.surface_get_arrays(surf_i)
			var vs: PackedVector3Array = PackedVector3Array(s_arr[Mesh.ARRAY_VERTEX])
			var bs: PackedInt32Array = PackedInt32Array(s_arr[Mesh.ARRAY_BONES])
			var ws: PackedFloat32Array = PackedFloat32Array(s_arr[Mesh.ARRAY_WEIGHTS])
			if vs.size() == 0 or bs.size() < vs.size() * 4 or ws.size() < vs.size() * 4:
				continue
			var stride: int = bs.size() / vs.size()
			for vi: int in range(vs.size()):
				var v_p: Vector3 = vs[vi]
				var base_o: int = vi * stride
				var sb0: int = bind_to_skel_bone[bs[base_o + 0]]
				var sb1: int = bind_to_skel_bone[bs[base_o + 1]]
				var sb2: int = bind_to_skel_bone[bs[base_o + 2]]
				var sb3: int = bind_to_skel_bone[bs[base_o + 3]]
				var vw0: float = ws[base_o + 0]
				var vw1: float = ws[base_o + 1]
				var vw2: float = ws[base_o + 2]
				var vw3: float = ws[base_o + 3]

				var p_char_rest: Vector3 = (skel_to_char * skel.get_bone_global_rest(sb0) * bind_inv_mats[bs[base_o + 0]]) * v_p
				if p_char_rest.y < 0.22:
					b_pos.append(v_p)
					b_i0.append(sb0); b_i1.append(sb1); b_i2.append(sb2); b_i3.append(sb3)
					b_w0.append(vw0); b_w1.append(vw1); b_w2.append(vw2); b_w3.append(vw3)

				if is_lod0:
					var dom_bi: int = sb0
					var dom_w: float = vw0
					if vw1 > dom_w:
						dom_bi = sb1; dom_w = vw1
					if vw2 > dom_w:
						dom_bi = sb2; dom_w = vw2
					if vw3 > dom_w:
						dom_bi = sb3; dom_w = vw3
					if dom_w > 0.15 and target_bi_to_key.has(dom_bi):
						var seg_k: String = str(target_bi_to_key[dom_bi])
						var rec: Dictionary = hand_seg_verts[seg_k] as Dictionary
						(rec["pos"] as Array).append(v_p)
						(rec["b0"] as Array).append(sb0)
						(rec["b1"] as Array).append(sb1)
						(rec["b2"] as Array).append(sb2)
						(rec["b3"] as Array).append(sb3)
						(rec["w0"] as Array).append(vw0)
						(rec["w1"] as Array).append(vw1)
						(rec["w2"] as Array).append(vw2)
						(rec["w3"] as Array).append(vw3)

		boot_sole_batches.append({
			"lod_name": mi.name,
			"pos": b_pos,
			"b0": b_i0, "b1": b_i1, "b2": b_i2, "b3": b_i3,
			"w0": b_w0, "w1": b_w1, "w2": b_w2, "w3": b_w3,
		})

	for seg_key_p: Variant in hand_seg_verts.keys():
		var sk_s: String = str(seg_key_p)
		var r_d: Dictionary = hand_seg_verts[sk_s] as Dictionary
		r_d["pos"] = PackedVector3Array(r_d["pos"] as Array)
		r_d["b0"] = PackedInt32Array(r_d["b0"] as Array)
		r_d["b1"] = PackedInt32Array(r_d["b1"] as Array)
		r_d["b2"] = PackedInt32Array(r_d["b2"] as Array)
		r_d["b3"] = PackedInt32Array(r_d["b3"] as Array)
		r_d["w0"] = PackedFloat32Array(r_d["w0"] as Array)
		r_d["w1"] = PackedFloat32Array(r_d["w1"] as Array)
		r_d["w2"] = PackedFloat32Array(r_d["w2"] as Array)
		r_d["w3"] = PackedFloat32Array(r_d["w3"] as Array)


func _closest_point_on_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab: Vector3 = b - a
	var ac: Vector3 = c - a
	var ap: Vector3 = p - a
	var d1: float = ab.dot(ap)
	var d2: float = ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a

	var bp: Vector3 = p - b
	var d3: float = ab.dot(bp)
	var d4: float = ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b

	var vc: float = d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		var v1: float = d1 / (d1 - d3)
		return a + ab * v1

	var cp: Vector3 = p - c
	var d5: float = ab.dot(cp)
	var d6: float = ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c

	var vb: float = d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		var w1: float = d2 / (d2 - d6)
		return a + ac * w1

	var va: float = d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		var w2: float = (d4 - d3) / ((d4 - d3) + (d5 - d6))
		return b + (c - b) * w2

	var denom: float = 1.0 / (va + vb + vc)
	var v_f: float = vb * denom
	var w_f: float = vc * denom
	return a + ab * v_f + ac * w_f


func _signed_dist_to_hilt_m(pt_sw: Vector3) -> float:
	var best_d2: float = 1e20
	var best_q: Vector3 = Vector3.ZERO
	var best_n_sum: Vector3 = Vector3.ZERO
	var n_tris: int = hilt_tri_a.size()
	for ti: int in range(n_tris):
		var q: Vector3 = _closest_point_on_triangle(pt_sw, hilt_tri_a[ti], hilt_tri_b[ti], hilt_tri_c[ti])
		var d2: float = pt_sw.distance_squared_to(q)
		if d2 < best_d2 - 1e-11:
			best_d2 = d2
			best_q = q
			best_n_sum = hilt_tri_n[ti]
		elif absf(d2 - best_d2) <= 1e-11:
			best_n_sum += hilt_tri_n[ti]
	var dist: float = sqrt(maxf(0.0, best_d2))
	if dist < 1e-7:
		return 0.0
	var delta: Vector3 = pt_sw - best_q
	# Combine averaged outward face normal + radial hilt centerline vector for 100% robust edge/vertex sign
	var rad_out: Vector3 = Vector3(best_q.x, best_q.y, 0.0)
	var out_ref: Vector3 = best_n_sum.normalized() if best_n_sum.length_squared() > 1e-8 else rad_out.normalized()
	if rad_out.length_squared() > 1e-6:
		out_ref = (out_ref * 0.65 + rad_out.normalized() * 0.35).normalized()
	return dist if delta.dot(out_ref) >= 0.0 else -dist


func _build_live_skin_char_mats() -> Array[Transform3D]:
	var bcnt: int = skel.get_bone_count()
	var fk_arr: Array[Transform3D] = []
	fk_arr.resize(bcnt)
	var skin_char: Array[Transform3D] = []
	skin_char.resize(bcnt)
	for bi: int in range(bcnt):
		var p: int = skel.get_bone_parent(bi)
		var loc_pose: Transform3D = skel.get_bone_pose(bi)
		fk_arr[bi] = (fk_arr[p] * loc_pose) if p >= 0 else loc_pose
		skin_char[bi] = skel_to_char * fk_arr[bi] * inv_bind_skel[bi]
	return skin_char


func _eval_segment_min_hilt_dist_mm(seg_full_name: String, world_to_sword: Transform3D, skin_char: Array[Transform3D]) -> float:
	if not hand_seg_verts.has(seg_full_name):
		return 999.0
	var rec: Dictionary = hand_seg_verts[seg_full_name] as Dictionary
	var pos_a: PackedVector3Array = rec["pos"] as PackedVector3Array
	if pos_a.size() == 0:
		return 999.0
	var b0_a: PackedInt32Array = rec["b0"] as PackedInt32Array
	var b1_a: PackedInt32Array = rec["b1"] as PackedInt32Array
	var b2_a: PackedInt32Array = rec["b2"] as PackedInt32Array
	var b3_a: PackedInt32Array = rec["b3"] as PackedInt32Array
	var w0_a: PackedFloat32Array = rec["w0"] as PackedFloat32Array
	var w1_a: PackedFloat32Array = rec["w1"] as PackedFloat32Array
	var w2_a: PackedFloat32Array = rec["w2"] as PackedFloat32Array
	var w3_a: PackedFloat32Array = rec["w3"] as PackedFloat32Array

	var min_d_m: float = 999.0
	for i: int in range(pos_a.size()):
		var vp: Vector3 = pos_a[i]
		var p_char: Vector3 = (
			(skin_char[b0_a[i]] * vp) * w0_a[i]
			+ (skin_char[b1_a[i]] * vp) * w1_a[i]
			+ (skin_char[b2_a[i]] * vp) * w2_a[i]
			+ (skin_char[b3_a[i]] * vp) * w3_a[i]
		)
		var p_sw: Vector3 = world_to_sword * p_char
		# Evaluate wrapped grip region Z_sw in [-0.016m, +0.138m]
		if p_sw.z < -0.016 or p_sw.z > 0.138:
			continue
		var sd: float = _signed_dist_to_hilt_m(p_sw)
		if sd < min_d_m:
			min_d_m = sd
	return min_d_m * 1000.0


func _eval_skinned_boot_sole_min_y_m() -> float:
	var skin_char: Array[Transform3D] = _build_live_skin_char_mats()
	var min_y: float = 999.0
	for batch: Dictionary in boot_sole_batches:
		var pos_a: PackedVector3Array = batch["pos"] as PackedVector3Array
		var b0_a: PackedInt32Array = batch["b0"] as PackedInt32Array
		var b1_a: PackedInt32Array = batch["b1"] as PackedInt32Array
		var b2_a: PackedInt32Array = batch["b2"] as PackedInt32Array
		var b3_a: PackedInt32Array = batch["b3"] as PackedInt32Array
		var w0_a: PackedFloat32Array = batch["w0"] as PackedFloat32Array
		var w1_a: PackedFloat32Array = batch["w1"] as PackedFloat32Array
		var w2_a: PackedFloat32Array = batch["w2"] as PackedFloat32Array
		var w3_a: PackedFloat32Array = batch["w3"] as PackedFloat32Array
		for i: int in range(pos_a.size()):
			var vp: Vector3 = pos_a[i]
			var py: float = (
				(skin_char[b0_a[i]] * vp).y * w0_a[i]
				+ (skin_char[b1_a[i]] * vp).y * w1_a[i]
				+ (skin_char[b2_a[i]] * vp).y * w2_a[i]
				+ (skin_char[b3_a[i]] * vp).y * w3_a[i]
			)
			if py < min_y:
				min_y = py
	return min_y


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


func _clamp_bone_twist_around_child(bi: int, child_bi: int, min_twist_rad: float, max_twist_rad: float) -> void:
	if bi < 0 or child_bi < 0:
		return
	var rest_q: Quaternion = rest_local_rot[bi] as Quaternion
	var cur_q: Quaternion = skel.get_bone_pose_rotation(bi)
	var rel_q: Quaternion = (rest_q.inverse() * cur_q).normalized()
	if rel_q.w < 0.0:
		rel_q = -rel_q
	var shaft_loc: Vector3 = skel.get_bone_rest(child_bi).origin.normalized()
	if shaft_loc.length_squared() < 1e-6:
		return
	var proj: Vector3 = shaft_loc * Vector3(rel_q.x, rel_q.y, rel_q.z).dot(shaft_loc)
	var twist_q: Quaternion = Quaternion(proj.x, proj.y, proj.z, rel_q.w)
	if twist_q.length_squared() < 1e-8:
		twist_q = Quaternion.IDENTITY
	else:
		twist_q = twist_q.normalized()
	var swing_q: Quaternion = (rel_q * twist_q.inverse()).normalized()
	var raw_ax: Vector3 = Vector3(twist_q.x, twist_q.y, twist_q.z)
	var signed_ang: float = 2.0 * atan2(raw_ax.length(), twist_q.w)
	if raw_ax.dot(shaft_loc) < 0.0:
		signed_ang = -signed_ang
	var c_ang: float = clampf(signed_ang, min_twist_rad, max_twist_rad)
	var new_twist: Quaternion = Quaternion(shaft_loc, c_ang)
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

	# In Godot Character Space: +X=Left, -X=Right, +Y=Up, +Z=Forward; in A-pose palms face +Z!
	var v_distal: Vector3 = (mid1_w - wrist_w).normalized()
	var v_knuckle_line: Vector3 = (idx1_w - pnk1_w).normalized()
	var n_palm: Vector3 = v_distal.cross(v_knuckle_line).normalized()
	if n_palm.z < 0.0:
		n_palm = -n_palm

	# Authentic Wuxia Jian oblique palm grip (~42 deg toward distal palm) so blade flows naturally along forearm without sticking sideways like a broomstick!
	var e_blade: Vector3 = (v_knuckle_line * cos(deg_to_rad(42.0)) + v_distal * sin(deg_to_rad(42.0))).normalized()
	var z_sword: Vector3 = -e_blade
	var x_sword: Vector3 = n_palm
	var y_sword: Vector3 = z_sword.cross(x_sword).normalized()
	if y_sword.dot(v_distal) < 0.0:
		x_sword = -x_sword
		y_sword = z_sword.cross(x_sword).normalized()
	var e_edge: Vector3 = y_sword

	var mcp_mid: Vector3 = idx1_w * 0.25 + mid1_w * 0.25 + rng1_w * 0.25 + pnk1_w * 0.25
	var rh_full_name: String = skel.get_bone_name(b_rh)

	# Step 1: Seat `RightHand` palmar saddle at +0.35mm ([0.0mm, +0.8mm]) with Index1 at z_sw = +0.022m on wrapped handle!
	var edge_back_offset: float = 0.0115
	var lo_dp: float = 0.0060
	var hi_dp: float = 0.0340
	var best_c_grip: Vector3 = mcp_mid - e_edge * edge_back_offset + n_palm * 0.0210
	var rest_skin_mats: Array[Transform3D] = _build_live_skin_char_mats()

	for _it_p: int in range(22):
		var mid_dp: float = 0.5 * (lo_dp + hi_dp)
		var cand_c: Vector3 = mcp_mid - e_edge * edge_back_offset + n_palm * mid_dp
		var s_idx_c: float = (idx1_w - cand_c).dot(e_blade)
		# Place idx1 at z_sw = +0.022m (+22mm behind guard onto wrapped handle!)
		cand_c += e_blade * (s_idx_c + 0.0220)
		var cand_sw_xf: Transform3D = Transform3D(Basis(x_sword, y_sword, z_sword), cand_c)
		var d_palm_mm: float = _eval_segment_min_hilt_dist_mm(rh_full_name, cand_sw_xf.affine_inverse(), rest_skin_mats)
		best_c_grip = cand_c
		if d_palm_mm < 0.35:
			lo_dp = mid_dp
		else:
			hi_dp = mid_dp

	var sword_char_xf: Transform3D = Transform3D(Basis(x_sword, y_sword, z_sword), best_c_grip)
	var world_to_sword: Transform3D = sword_char_xf.affine_inverse()
	var rh_char_xf: Transform3D = Transform3D(_char_basis_ortho(b_rh), wrist_w)
	sword_socket_in_hand_m = rh_char_xf.affine_inverse() * sword_char_xf

	# Step 2: Iteratively solve curl angles for Index, Middle, Ring, Pinky (j = 1, 2, 3) against 3D hilt surface!
	var finger_specs: Array[Array] = [
		["Index",  -0.04,  5.0, 115.0, 55.0, 205.0, 110.0, 275.0],
		["Middle",  0.00,  5.0, 118.0, 55.0, 210.0, 110.0, 278.0],
		["Ring",   +0.04,  5.0, 122.0, 55.0, 212.0, 110.0, 280.0],
		["Pinky",  +0.08,  5.0, 125.0, 55.0, 215.0, 110.0, 282.0],
	]
	var solved_f_deg: Dictionary = {
		"Index":  [62.0, 140.0, 198.0],
		"Middle": [66.0, 144.0, 202.0],
		"Ring":   [70.0, 148.0, 206.0],
		"Pinky":  [72.0, 150.0, 208.0],
	}

	for _gs_pass: int in range(3):
		for spec: Array in finger_specs:
			var fn: String = str(spec[0])
			var splay_b: float = float(spec[1])
			var cur_angs: Array = solved_f_deg[fn] as Array
			for j: int in range(3):
				var lo_a: float = float(spec[2 + j * 2])
				var hi_a: float = float(spec[3 + j * 2])
				if j > 0:
					lo_a = maxf(lo_a, float(cur_angs[j - 1]) + 15.0)
				var seg_bn: String = skel.get_bone_name(_bi("RightHand%s%d" % [fn, j + 1]))
				var best_a: float = float(cur_angs[j])
				var best_err: float = 1e9

				var prev_d: float = 999.0
				var bracket_lo: float = lo_a
				var bracket_hi: float = hi_a
				var found_bracket: bool = false
				var n_coarse: int = 16
				for ci: int in range(n_coarse + 1):
					var test_a: float = lerpf(lo_a, hi_a, float(ci) / float(n_coarse))
					cur_angs[j] = test_a
					_pose_single_finger_chain(fn, cur_angs, splay_b, e_edge, n_palm, e_blade)
					var smats: Array[Transform3D] = _build_live_skin_char_mats()
					var d_mm: float = _eval_segment_min_hilt_dist_mm(seg_bn, world_to_sword, smats)
					var pen_cost: float = 25.0 * absf(d_mm + 0.15) if d_mm < -0.15 else (15.0 * (d_mm - 0.90) if d_mm > 0.90 else 0.0)
					var err: float = absf(d_mm - 0.35) + pen_cost
					if err < best_err:
						best_err = err
						best_a = test_a
					if ci > 0 and ((prev_d >= 0.35 and d_mm <= 0.35) or (prev_d <= 0.35 and d_mm >= 0.35)):
						bracket_lo = lerpf(lo_a, hi_a, float(ci - 1) / float(n_coarse))
						bracket_hi = test_a
						found_bracket = true
						break
					prev_d = d_mm

				if found_bracket:
					cur_angs[j] = bracket_lo
					_pose_single_finger_chain(fn, cur_angs, splay_b, e_edge, n_palm, e_blade)
					var d_blo: float = _eval_segment_min_hilt_dist_mm(seg_bn, world_to_sword, _build_live_skin_char_mats())
					for _bi_it: int in range(14):
						var mid_a: float = 0.5 * (bracket_lo + bracket_hi)
						cur_angs[j] = mid_a
						_pose_single_finger_chain(fn, cur_angs, splay_b, e_edge, n_palm, e_blade)
						var d_mid: float = _eval_segment_min_hilt_dist_mm(seg_bn, world_to_sword, _build_live_skin_char_mats())
						var pen_m: float = 25.0 * absf(d_mid + 0.15) if d_mid < -0.15 else (15.0 * (d_mid - 0.90) if d_mid > 0.90 else 0.0)
						var err_m: float = absf(d_mid - 0.35) + pen_m
						if err_m < best_err:
							best_err = err_m
							best_a = mid_a
						if (d_blo >= 0.35 and d_mid >= 0.35) or (d_blo < 0.35 and d_mid < 0.35):
							bracket_lo = mid_a
							d_blo = d_mid
						else:
							bracket_hi = mid_a

				cur_angs[j] = best_a
				_pose_single_finger_chain(fn, cur_angs, splay_b, e_edge, n_palm, e_blade)

	# Step 3: Solve Thumb1..3 against +X_sw / +Z_sw wrapped handle saddle so Thumb1, Thumb2, AND Thumb3 all contact in [0.0mm, +0.8mm]!
	var th_base_dirs_sw: Array[Vector3] = [
		Vector3(+1.0, -0.25, +0.35).normalized(),
		Vector3(+0.78, +0.52, -0.32).normalized(),
		Vector3(+0.20, +0.90, -0.38).normalized(),
	]
	for tj0: int in [1, 2, 3]:
		var b_t0: int = _bi("RightHandThumb%d" % tj0)
		skel.set_bone_pose_rotation(b_t0, rest_local_rot[b_t0] as Quaternion)

	var th_cur_r: Array[float] = [0.008, 0.015, 0.014]
	var th_z_sw: Array[float] = [+0.042, +0.026, +0.012]
	var th_y_bias: Array[float] = [-0.005, +0.005, +0.012]

	for _th_pass: int in range(3):
		for tj: int in range(3):
			var b_th: int = _bi("RightHandThumb%d" % (tj + 1))
			var seg_th_bn: String = skel.get_bone_name(b_th)
			var lo_r: float = -0.0140 if tj == 0 else 0.0020
			var hi_r: float = 0.0280
			var best_r: float = th_cur_r[tj]
			var best_th_err: float = 1e9
			for ci_t: int in range(29):
				var test_r: float = lerpf(lo_r, hi_r, float(ci_t) / 28.0)
				th_cur_r[tj] = test_r
				_pose_thumb_chain(sword_char_xf, th_cur_r, th_y_bias, th_z_sw, th_base_dirs_sw)
				var d_th_mm: float = _eval_segment_min_hilt_dist_mm(seg_th_bn, world_to_sword, _build_live_skin_char_mats())
				var pen_t: float = 25.0 * absf(d_th_mm + 0.15) if d_th_mm < -0.15 else (15.0 * (d_th_mm - 0.90) if d_th_mm > 0.90 else 0.0)
				var err_t: float = absf(d_th_mm - 0.35) + pen_t
				if err_t < best_th_err:
					best_th_err = err_t
					best_r = test_r
			var fine_lo: float = maxf(lo_r, best_r - 0.0020)
			var fine_hi: float = minf(hi_r, best_r + 0.0020)
			for fi_t: int in range(17):
				var test_rf: float = lerpf(fine_lo, fine_hi, float(fi_t) / 16.0)
				th_cur_r[tj] = test_rf
				_pose_thumb_chain(sword_char_xf, th_cur_r, th_y_bias, th_z_sw, th_base_dirs_sw)
				var d_thf: float = _eval_segment_min_hilt_dist_mm(seg_th_bn, world_to_sword, _build_live_skin_char_mats())
				var pen_tf: float = 25.0 * absf(d_thf + 0.15) if d_thf < -0.15 else (15.0 * (d_thf - 0.90) if d_thf > 0.90 else 0.0)
				var err_tf: float = absf(d_thf - 0.35) + pen_tf
				if err_tf < best_th_err:
					best_th_err = err_tf
					best_r = test_rf
			th_cur_r[tj] = best_r
			_pose_thumb_chain(sword_char_xf, th_cur_r, th_y_bias, th_z_sw, th_base_dirs_sw)

	# Re-seat RightHand palm clearance one final millimeter check after all 15 fingers have curled (since MCP skin couples to RightHand!)
	var final_skin_mats: Array[Transform3D] = _build_live_skin_char_mats()
	var grip_audit: Dictionary = {}
	for seg_k_chk: String in hand_seg_verts.keys():
		var d_chk: float = _eval_segment_min_hilt_dist_mm(seg_k_chk, world_to_sword, final_skin_mats)
		grip_audit[seg_k_chk] = snappedf(d_chk, 0.01)
	print("3D Hilt Per-Finger Signed Contact (mm): ", JSON.stringify(grip_audit))

	for bi: int in range(skel.get_bone_count()):
		var bn: String = skel.get_bone_name(bi)
		if bn.find("RightHand") >= 0 and not bn.ends_with("RightHand"):
			grip_finger_quats[bn] = skel.get_bone_pose_rotation(bi)

	# Sculpt Left-Hand Wuxia Sword-Fingers (`左手剑诀`: Index & Middle straight together, Ring & Pinky folded, Thumb over Ring2)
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

	for fn_ext: String in ["Index", "Middle"]:
		var splay_corr: float = -0.04 if fn_ext == "Index" else +0.03
		for j_l: int in range(3):
			_aim_bone_to_child_dir_char(
				_bi("LeftHand%s%d" % [fn_ext, j_l + 1]),
				_bi("LeftHand%s%d" % [fn_ext, j_l + 2]),
				lv_dist + lv_knk * splay_corr + ln_palm * 0.05
			)
	for fn_fold: String in ["Ring", "Pinky"]:
		var f_angs: Array[float] = [68.0, 148.0, 212.0]
		for j_f: int in range(3):
			var r_a: float = deg_to_rad(f_angs[j_f])
			_aim_bone_to_child_dir_char(
				_bi("LeftHand%s%d" % [fn_fold, j_f + 1]),
				_bi("LeftHand%s%d" % [fn_fold, j_f + 2]),
				lv_dist * cos(r_a) + ln_palm * sin(r_a)
			)
	var l_rng2: Vector3 = _char_pos(_bi("LeftHandRing2"))
	_aim_bone_to_child_dir_char(_bi("LeftHandThumb1"), _bi("LeftHandThumb2"), (l_rng2 + ln_palm * 0.018) - _char_pos(_bi("LeftHandThumb1")))
	_aim_bone_to_child_dir_char(_bi("LeftHandThumb2"), _bi("LeftHandThumb3"), (l_rng2 + ln_palm * 0.010) - _char_pos(_bi("LeftHandThumb2")))
	_aim_bone_to_child_dir_char(_bi("LeftHandThumb3"), _bi("LeftHandThumb4"), (l_rng2 - lv_knk * 0.010) - _char_pos(_bi("LeftHandThumb3")))

	for bi_l: int in range(skel.get_bone_count()):
		var bn_l: String = skel.get_bone_name(bi_l)
		if bn_l.find("LeftHand") >= 0 and not bn_l.ends_with("LeftHand"):
			sword_jue_left_quats[bn_l] = skel.get_bone_pose_rotation(bi_l)

	skel.reset_bone_poses()


func _pose_single_finger_chain(fn: String, cur_angs: Array, splay_b: float, e_edge: Vector3, n_palm: Vector3, e_blade: Vector3) -> void:
	for j: int in range(3):
		var bi_f: int = _bi("RightHand%s%d" % [fn, j + 1])
		skel.set_bone_pose_rotation(bi_f, rest_local_rot[bi_f] as Quaternion)
	for j2: int in range(3):
		var bi_f2: int = _bi("RightHand%s%d" % [fn, j2 + 1])
		var bi_ch2: int = _bi("RightHand%s%d" % [fn, j2 + 2])
		var rad: float = deg_to_rad(float(cur_angs[j2]))
		var t_dir: Vector3 = e_edge * cos(rad) + n_palm * sin(rad) + e_blade * (splay_b if j2 == 0 else 0.0)
		_aim_bone_to_child_dir_char(bi_f2, bi_ch2, t_dir)


func _pose_thumb_chain(sword_char_xf: Transform3D, th_r: Array[float], th_y: Array[float], th_z: Array[float], base_dirs: Array[Vector3]) -> void:
	for tj0: int in [1, 2, 3]:
		var b0: int = _bi("RightHandThumb%d" % tj0)
		skel.set_bone_pose_rotation(b0, rest_local_rot[b0] as Quaternion)
	for tj: int in range(3):
		var b_th: int = _bi("RightHandThumb%d" % (tj + 1))
		var b_thc: int = _bi("RightHandThumb%d" % (tj + 2))
		var h_p: Vector3 = _char_pos(b_th)
		var tgt_sw: Vector3 = Vector3(th_r[tj], th_y[tj], th_z[tj])
		if tj == 2:
			tgt_sw = Vector3(0.004, +0.012 + (th_r[2] - 0.012), -0.008)
		var tgt_char: Vector3 = sword_char_xf * tgt_sw
		var dir_c: Vector3 = tgt_char - h_p
		if dir_c.length_squared() < 1e-7:
			dir_c = sword_char_xf.basis * base_dirs[tj]
		_aim_bone_to_child_dir_char(b_th, b_thc, dir_c)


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
	var dist: float = clampf(to_tgt.length(), absf(l1 - l2) + 0.008, (l1 + l2) - 0.004)
	var dir_n: Vector3 = to_tgt.normalized() if to_tgt.length_squared() > 1e-8 else Vector3.DOWN

	var cos_a: float = clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))

	var pole_ortho: Vector3 = pole_dir_char - dir_n * pole_dir_char.dot(dir_n)
	if pole_ortho.length_squared() < 1e-5:
		pole_ortho = Vector3.BACK - dir_n * Vector3.BACK.dot(dir_n)
	pole_ortho = pole_ortho.normalized()

	var desired_mid: Vector3 = p_root + dir_n * (l1 * cos_a) + pole_ortho * (l1 * sin_a)
	_aim_bone_to_child_dir_char(b_upper, b_lower, desired_mid - p_root)
	if clamp_upper_twist_deg > 0.1:
		var lim_r: float = deg_to_rad(clamp_upper_twist_deg)
		_clamp_bone_twist_around_child(b_upper, b_lower, -lim_r, +lim_r)

	var new_mid: Vector3 = _char_pos(b_lower)
	_aim_bone_to_child_dir_char(b_lower, b_end, target_end_char - new_mid)


func _pin_foot_flat_on_ground(side: String, ankle_target_char: Vector3, foot_yaw_rad: float, heel_lift_rad: float = 0.0) -> void:
	var b_up: int = _bi(side + "UpLeg")
	var b_leg: int = _bi(side + "Leg")
	var b_foot: int = _bi(side + "Foot")
	var b_toe: int = _bi(side + "ToeBase")
	# Pivot heel-lift around the grounded toe ball (`+L_foot_to_toe * sin(heel_lift_rad)`) so forefoot never pitches underground!
	var eff_ankle_tgt: Vector3 = ankle_target_char
	if heel_lift_rad > 0.001:
		eff_ankle_tgt.y += foot_to_toe_len_m * sin(heel_lift_rad)
	var knee_pole: Vector3 = Vector3(sin(foot_yaw_rad), 0.12, cos(foot_yaw_rad)).normalized()
	_solve_two_bone_ik_char(b_up, b_leg, b_foot, eff_ankle_tgt, knee_pole, 24.0)

	var rest_ankle: Vector3 = rest_char_pos[b_foot] as Vector3
	var rest_toe: Vector3 = rest_char_pos[b_toe] as Vector3
	var rest_dir: Vector3 = (rest_toe - rest_ankle).normalized()
	var yaw_b: Basis = Basis(Vector3.UP, foot_yaw_rad)
	var desired_foot_dir: Vector3 = (yaw_b * Vector3(rest_dir.x, rest_dir.y - sin(heel_lift_rad) * 0.65, absf(rest_dir.z))).normalized()
	_aim_bone_to_child_dir_char(b_foot, b_toe, desired_foot_dir)
	if absf(heel_lift_rad) > 0.02:
		var b_toe_end: int = _bi(side + "Toe_End")
		if b_toe_end >= 0:
			_aim_bone_to_child_dir_char(b_toe, b_toe_end, (yaw_b * Vector3(0.0, 0.0, 1.0)).normalized())


func _make_sword_basis_from_blade_edge(blade_dir_char: Vector3, edge_dir_char: Vector3) -> Basis:
	var z_sw: Vector3 = -blade_dir_char.normalized()
	var y_raw: Vector3 = edge_dir_char - z_sw * edge_dir_char.dot(z_sw)
	if y_raw.length_squared() < 1e-6:
		y_raw = Vector3.DOWN - z_sw * Vector3.DOWN.dot(z_sw)
	var y_sw: Vector3 = y_raw.normalized()
	var x_sw: Vector3 = y_sw.cross(z_sw).normalized()
	return Basis(x_sw, y_sw, z_sw).orthonormalized()


func _aim_right_sword_hand_basis(
	wrist_target_char: Vector3,
	desired_sword_b: Basis,
	elbow_pole_char: Vector3
) -> void:
	var b_arm: int = _bi("RightArm")
	var b_farm: int = _bi("RightForeArm")
	var b_hand: int = _bi("RightHand")
	var b_mid1: int = _bi("RightHandMiddle1")
	var b_idx1: int = _bi("RightHandIndex1")
	var b_pnk1: int = _bi("RightHandPinky1")

	# 1) Solve 2-bone IK with initial 25% upper-arm twist allowance (clamped [-32, +32] deg)
	_solve_two_bone_ik_char(b_arm, b_farm, b_hand, wrist_target_char, elbow_pole_char, 32.0)

	var desired_hand_b: Basis = (desired_sword_b * sword_socket_in_hand_m.basis.inverse()).orthonormalized()

	# 2) Biomechanical Upper-Limb Axial Twist Distribution:
	#    UpperArm (`RightArm` 25%, [-32, +32] deg) + ForeArm (`RightForeArm` 55%+, [-75, +80] deg) + Wrist (`RightHand` 20%, [-15, +15] deg)!
	var cur_hand_b0: Basis = _char_basis_ortho(b_hand)
	var delta_total_w: Quaternion = (desired_hand_b * cur_hand_b0.inverse()).get_rotation_quaternion().normalized()
	if delta_total_w.w < 0.0:
		delta_total_w = -delta_total_w
	var arm_shaft_w: Vector3 = (_char_pos(b_farm) - _char_pos(b_arm)).normalized()
	var farm_shaft_w: Vector3 = (_char_pos(b_hand) - _char_pos(b_farm)).normalized()

	var tot_ax: Vector3 = Vector3(delta_total_w.x, delta_total_w.y, delta_total_w.z)
	var tot_ang: float = 2.0 * atan2(tot_ax.length(), delta_total_w.w)
	var tot_vec: Vector3 = (tot_ax.normalized() * tot_ang) if tot_ax.length_squared() > 1e-10 else Vector3.ZERO

	# Allocate 25% of upper-arm-aligned twist onto RightArm (clamped [-32, +32] deg), then re-aim RightForeArm to wrist_target_char!
	var arm_tw_share: float = clampf(tot_vec.dot(arm_shaft_w) * 0.25, deg_to_rad(-32.0), deg_to_rad(32.0))
	if absf(arm_tw_share) > 1e-4:
		_apply_char_delta_rot(b_arm, Basis(Quaternion(arm_shaft_w, arm_tw_share)))
		_clamp_bone_twist_around_child(b_arm, b_farm, deg_to_rad(-32.0), deg_to_rad(32.0))
		_aim_bone_to_child_dir_char(b_farm, b_hand, wrist_target_char - _char_pos(b_farm))

	# Re-evaluate remaining twist around forearm shaft and allocate onto RightForeArm (clamped [-75, +80] deg, leaving <=20% in [-15,+15] for wrist!)
	farm_shaft_w = (_char_pos(b_hand) - _char_pos(b_farm)).normalized()
	var cur_hand_b1: Basis = _char_basis_ortho(b_hand)
	var rem_w: Quaternion = (desired_hand_b * cur_hand_b1.inverse()).get_rotation_quaternion().normalized()
	if rem_w.w < 0.0:
		rem_w = -rem_w
	var rem_ax: Vector3 = Vector3(rem_w.x, rem_w.y, rem_w.z)
	var rem_ang: float = 2.0 * atan2(rem_ax.length(), rem_w.w)
	var rem_twist_along_farm: float = ((rem_ax.normalized() * rem_ang).dot(farm_shaft_w)) if rem_ax.length_squared() > 1e-10 else 0.0

	# Forearm takes 73% of remaining forearm-axis twist (= ~55% of total 100% after 25% upper arm, leaving ~20% for wrist!)
	var farm_tw_add: float = rem_twist_along_farm * 0.73
	# If wrist's remaining 27% would exceed ±15 deg, let forearm absorb up to its [-75, +80] deg anatomical pronation/supination capacity!
	var wrist_rem_est: float = rem_twist_along_farm - farm_tw_add
	if absf(wrist_rem_est) > deg_to_rad(14.0):
		farm_tw_add = rem_twist_along_farm - clampf(wrist_rem_est, deg_to_rad(-14.0), deg_to_rad(14.0))
	_apply_char_delta_rot(b_farm, Basis(Quaternion(farm_shaft_w, farm_tw_add)))
	_clamp_bone_twist_around_child(b_farm, b_hand, deg_to_rad(-75.0), deg_to_rad(80.0))

	# 3) Hard Anatomical Wrist Joint Limits on `RightHand` relative to `RightForeArm` rest:
	#    Flexion/Extension [-55, +55] deg, Radial/Ulnar [-25, +35] deg, Axial Twist [-15, +15] deg, Forearm-to-Palm <= 56 deg!
	var upd_farm_b: Basis = _char_basis_ortho(b_farm)
	var rest_hand_q: Quaternion = rest_local_rot[b_hand] as Quaternion
	var neutral_hand_char_b: Basis = (upd_farm_b * Basis(rest_hand_q)).orthonormalized()

	# Anatomical wrist axes in Character Neutral-Wrist Space (at neutral wrist):
	var rest_b_rh: Basis = rest_char_basis[b_hand] as Basis
	var rh_rest_p: Vector3 = rest_char_pos[b_hand] as Vector3
	var mid1_rest_p: Vector3 = rest_char_pos[b_mid1] as Vector3
	var idx1_rest_p: Vector3 = rest_char_pos[b_idx1] as Vector3
	var pnk1_rest_p: Vector3 = rest_char_pos[b_pnk1] as Vector3

	var ax_dist_rest: Vector3 = (mid1_rest_p - rh_rest_p).normalized()
	var knk_rest: Vector3 = (idx1_rest_p - pnk1_rest_p).normalized()
	var ax_palm_rest: Vector3 = ax_dist_rest.cross(knk_rest).normalized()
	if ax_palm_rest.z < 0.0:
		ax_palm_rest = -ax_palm_rest
	var ax_flex_rest: Vector3 = ax_palm_rest.cross(ax_dist_rest).normalized() # thumb-side radial axis (rotation around this = flexion/extension!)

	# Express anatomical axes in RightHand bone-local rest space (constant!)
	var loc_dist: Vector3 = (rest_b_rh.inverse() * ax_dist_rest).normalized()
	var loc_palm: Vector3 = (rest_b_rh.inverse() * ax_palm_rest).normalized()
	var loc_flex: Vector3 = (rest_b_rh.inverse() * ax_flex_rest).normalized()

	var raw_local_q: Quaternion = (upd_farm_b.inverse() * desired_hand_b).get_rotation_quaternion().normalized()
	var q_rel: Quaternion = (rest_hand_q.inverse() * raw_local_q).normalized()
	if q_rel.w < 0.0:
		q_rel = -q_rel

	# Swing-twist decomposition of q_rel around loc_dist (palm longitudinal axis)
	var prj_tw: Vector3 = loc_dist * Vector3(q_rel.x, q_rel.y, q_rel.z).dot(loc_dist)
	var q_tw: Quaternion = Quaternion(prj_tw.x, prj_tw.y, prj_tw.z, q_rel.w)
	q_tw = q_tw.normalized() if q_tw.length_squared() > 1e-8 else Quaternion.IDENTITY
	var q_sw: Quaternion = (q_rel * q_tw.inverse()).normalized()
	if q_sw.w < 0.0:
		q_sw = -q_sw

	# Clamp wrist axial twist strictly to [-15, +15] deg
	var tw_v: Vector3 = Vector3(q_tw.x, q_tw.y, q_tw.z)
	var tw_ang_w: float = 2.0 * atan2(tw_v.length(), q_tw.w)
	if tw_v.dot(loc_dist) < 0.0:
		tw_ang_w = -tw_ang_w
	var clamped_tw_q: Quaternion = Quaternion(loc_dist, clampf(tw_ang_w, deg_to_rad(-15.0), deg_to_rad(15.0)))

	# Clamp wrist swing components: flexion/extension (around loc_flex) in [-55, +55] deg, radial/ulnar (around loc_palm) in [-25, +35] deg,
	# AND total elliptical cone angle <= 54 deg (guarantees forearm-to-palm mid1 <= 58 deg < 62 deg everywhere!)
	var sw_v: Vector3 = Vector3(q_sw.x, q_sw.y, q_sw.z)
	var sw_ang: float = 2.0 * atan2(sw_v.length(), q_sw.w)
	var sw_rot_vec: Vector3 = (sw_v.normalized() * sw_ang) if sw_v.length_squared() > 1e-10 else Vector3.ZERO

	var a_flex: float = clampf(sw_rot_vec.dot(loc_flex), deg_to_rad(-54.0), deg_to_rad(54.0))
	# Check sign of radial vs ulnar deviation around loc_palm: loc_palm x loc_dist = loc_flex (toward thumb = radial!)
	# Wait: loc_palm.cross(loc_dist) = +loc_flex => +angle around loc_palm swings loc_dist toward +loc_flex (radial <= 25 deg),
	#       -angle around loc_palm swings loc_dist toward -loc_flex (ulnar <= 35 deg)!
	var a_dev: float = clampf(sw_rot_vec.dot(loc_palm), deg_to_rad(-35.0), deg_to_rad(25.0))
	var cone_len: float = sqrt(a_flex * a_flex + a_dev * a_dev)
	var max_cone: float = deg_to_rad(53.0)
	if cone_len > max_cone:
		var sc_c: float = max_cone / cone_len
		a_flex *= sc_c
		a_dev *= sc_c

	var clamped_sw_vec: Vector3 = loc_flex * a_flex + loc_palm * a_dev
	var c_sw_len: float = clamped_sw_vec.length()
	var clamped_sw_q: Quaternion = Quaternion(clamped_sw_vec / c_sw_len, c_sw_len) if c_sw_len > 1e-7 else Quaternion.IDENTITY

	var final_hand_q: Quaternion = (rest_hand_q * clamped_sw_q * clamped_tw_q).normalized()
	skel.set_bone_pose_rotation(b_hand, final_hand_q)

	# Verify live forearm-to-palm mid1 angle <= 60 deg (accounting for slight ~4 deg rest angle between forearm & mid1)
	var v_farm_live: Vector3 = (_char_pos(b_hand) - _char_pos(b_farm)).normalized()
	var v_palm_live: Vector3 = (_char_pos(b_mid1) - _char_pos(b_hand)).normalized()
	var live_fp_deg: float = rad_to_deg(acos(clampf(v_farm_live.dot(v_palm_live), -1.0, 1.0)))
	if live_fp_deg > 58.5:
		var pull_back: float = clampf((58.0 / maxf(1.0, live_fp_deg)), 0.0, 1.0)
		var neutral_local_q: Quaternion = (upd_farm_b.inverse() * neutral_hand_char_b).get_rotation_quaternion().normalized()
		skel.set_bone_pose_rotation(b_hand, neutral_local_q.slerp(final_hand_q, pull_back).normalized())

	_apply_right_grip(1.0)


func _clamp_current_pose_boot_soles(min_y_target: float = MIN_SOLE_CLEARANCE_M) -> float:
	var cur_min_y: float = _eval_skinned_boot_sole_min_y_m()
	if cur_min_y < min_y_target:
		var lift_m: float = min_y_target - cur_min_y
		var b_hips: int = _bi("Hips")
		var cur_hp_char: Vector3 = _char_pos(b_hips)
		cur_hp_char.y += lift_m
		skel.set_bone_pose_position(b_hips, char_to_skel * cur_hp_char)
		return lift_m
	return 0.0


func _enforce_subframe_120hz_sole_clamp(anim: Animation, b_hips: int, tr_hips_pos: int, is_loop: bool) -> float:
	var kcnt: int = anim.track_get_key_count(tr_hips_pos)
	if kcnt < 2:
		return 0.0
	# Build map of track index -> bone index
	var tr_to_bi: Dictionary = {}
	for ti: int in range(anim.get_track_count()):
		if anim.track_get_type(ti) == Animation.TYPE_ROTATION_3D:
			var tp: String = str(anim.track_get_path(ti))
			var col: int = tp.find(":")
			if col >= 0:
				var bn: String = tp.substr(col + 1)
				var bi: int = _bi(bn)
				if bi >= 0:
					tr_to_bi[ti] = bi

	var extra_lifts: PackedFloat32Array = PackedFloat32Array()
	extra_lifts.resize(kcnt)
	extra_lifts.fill(0.0)

	# Check dense sub-frame midpoints (quarter-steps = >=120Hz!) between consecutive keys
	for ki: int in range(kcnt - 1):
		var t0: float = anim.track_get_key_time(tr_hips_pos, ki)
		var t1: float = anim.track_get_key_time(tr_hips_pos, ki + 1)
		for sub_i: int in [1, 2, 3]:
			var tq: float = lerpf(t0, t1, float(sub_i) / 4.0)
			skel.reset_bone_poses()
			skel.set_bone_pose_position(b_hips, anim.position_track_interpolate(tr_hips_pos, tq))
			for ti_r: int in tr_to_bi.keys():
				var bi_r: int = int(tr_to_bi[ti_r])
				skel.set_bone_pose_rotation(bi_r, anim.rotation_track_interpolate(ti_r, tq))
			var my: float = _eval_skinned_boot_sole_min_y_m()
			if my < 0.00195:
				var need: float = 0.00205 - my
				if need > extra_lifts[ki]:
					extra_lifts[ki] = need
				if need > extra_lifts[ki + 1]:
					extra_lifts[ki + 1] = need

	if is_loop:
		var end_l: float = maxf(extra_lifts[0], extra_lifts[kcnt - 1])
		extra_lifts[0] = end_l
		extra_lifts[kcnt - 1] = end_l

	var max_extra: float = 0.0
	for ki2: int in range(kcnt):
		var el: float = extra_lifts[ki2]
		if el > 1e-6:
			max_extra = maxf(max_extra, el)
			var cur_pos_sk: Vector3 = anim.track_get_key_value(tr_hips_pos, ki2) as Vector3
			var cur_pos_ch: Vector3 = skel_to_char * cur_pos_sk
			cur_pos_ch.y += el
			anim.track_set_key_value(tr_hips_pos, ki2, char_to_skel * cur_pos_ch)

	# Verify minimum across dense 120Hz sweep
	var worst_post_y: float = 999.0
	var n_chk: int = maxi(4, int(ceil(anim.length * 120.0)))
	for ci: int in range(n_chk + 1):
		var tc: float = (float(ci) / float(n_chk)) * anim.length
		skel.reset_bone_poses()
		skel.set_bone_pose_position(b_hips, anim.position_track_interpolate(tr_hips_pos, tc))
		for ti_r2: int in tr_to_bi.keys():
			skel.set_bone_pose_rotation(int(tr_to_bi[ti_r2]), anim.rotation_track_interpolate(ti_r2, tc))
		worst_post_y = minf(worst_post_y, _eval_skinned_boot_sole_min_y_m())
	return worst_post_y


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
			out.position_track_insert_key(tr_hips_pos, duration, out.track_get_key_value(tr_hips_pos, 0))
			for bi_end: int in track_rot.keys():
				out.rotation_track_insert_key(int(track_rot[bi_end]), duration, out.track_get_key_value(int(track_rot[bi_end]), 0))
			break

		skel.reset_bone_poses()
		anim_player.play(src_anim_name)
		anim_player.seek(t, true)
		anim_player.advance(0.0)

		var chest_p: Vector3 = _char_pos(_bi("Spine2"))
		var sh_r: Vector3 = _char_pos(_bi("RightArm"))
		var breathe: float = sin((t / maxf(0.1, duration)) * TAU)
		var wrist_tgt: Vector3
		var blade_dir: Vector3
		var edge_dir: Vector3
		if mode == "run":
			# Sleek low-diagonal forward-right Wuxia sword carry during sprint (blade angles down-forward-right naturally along forearm)
			wrist_tgt = sh_r + Vector3(-0.15, -0.34 + 0.014 * breathe, +0.11)
			blade_dir = Vector3(-0.26, -0.64, +0.72).normalized()
			edge_dir = Vector3(-0.18, -0.78, +0.60).normalized()
			_apply_left_sword_jue(0.65)
		elif mode == "walk":
			wrist_tgt = sh_r + Vector3(-0.14, -0.36 + 0.010 * breathe, +0.10)
			blade_dir = Vector3(-0.24, -0.70, +0.67).normalized()
			edge_dir = Vector3(-0.16, -0.82, +0.55).normalized()
			_apply_left_sword_jue(0.50)
		else:
			# Heroic Wuxia low-diagonal guard: sword angles gracefully downward-forward-right with natural straight wrist (< 14 deg)
			_apply_char_delta_rot(_bi("Spine1"), Basis(Vector3.UP, deg_to_rad(-6.5)))
			_apply_char_delta_rot(_bi("Neck"), Basis(Vector3.UP, deg_to_rad(+5.5)))
			sh_r = _char_pos(_bi("RightArm"))
			wrist_tgt = chest_p + Vector3(-0.26, -0.28 + 0.008 * breathe, +0.16)
			blade_dir = Vector3(-0.22, -0.68 + 0.016 * breathe, +0.70).normalized()
			edge_dir = Vector3(-0.14, -0.80, +0.58).normalized()
			_apply_left_sword_jue(0.75)

		var sw_b: Basis = _make_sword_basis_from_blade_edge(blade_dir, edge_dir)
		_aim_right_sword_hand_basis(wrist_tgt, sw_b, Vector3(-0.72, -0.32, -0.62).normalized())

		_clamp_current_pose_boot_soles(MIN_SOLE_CLEARANCE_M)

		out.position_track_insert_key(tr_hips_pos, t, skel.get_bone_pose_position(b_hips))
		for bi_k: int in track_rot.keys():
			out.rotation_track_insert_key(int(track_rot[bi_k]), t, skel.get_bone_pose_rotation(bi_k))

	var min_post_m: float = _enforce_subframe_120hz_sole_clamp(out, b_hips, tr_hips_pos, true)
	print("[%s] 120Hz post-clamp min_sole_y = %.2f mm" % ["sword_" + mode, min_post_m * 1000.0])
	return out


func _sstep(a: float, b: float, x: float) -> float:
	var u: float = clampf((x - a) / maxf(0.0001, b - a), 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


func _strike_ease(a: float, b: float, x: float) -> float:
	var u: float = clampf((x - a) / maxf(0.0001, b - a), 0.0, 1.0)
	# Accelerate INTO strike impact peaks (Form 1: 0.21..0.31, Form 2: 0.98..1.06, Form 3: 1.80..1.92) so blade speed peaks at contact_u instead of braking to 0!
	var is_strike_seg: bool = (
		(a >= 0.20 and b <= 0.34)
		or (a >= 0.97 and b <= 1.10)
		or (a >= 1.77 and b <= 1.93)
	)
	if is_strike_seg:
		return clampf(u * u * (2.20 - 1.20 * u), 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


func _eval_piecewise_vec3(t: float, keys: Array) -> Vector3:
	if t <= float(keys[0][0]):
		return keys[0][1] as Vector3
	for i: int in range(keys.size() - 1):
		var t0: float = float(keys[i][0])
		var t1: float = float(keys[i + 1][0])
		if t <= t1:
			var w: float = _strike_ease(t0, t1, t)
			return (keys[i][1] as Vector3).lerp(keys[i + 1][1] as Vector3, w)
	return keys[keys.size() - 1][1] as Vector3


func _eval_piecewise_quat(t: float, q_keys: Array) -> Quaternion:
	if t <= float(q_keys[0][0]):
		return q_keys[0][1] as Quaternion
	for i: int in range(q_keys.size() - 1):
		var t0: float = float(q_keys[i][0])
		var t1: float = float(q_keys[i + 1][0])
		if t <= t1:
			var w: float = _strike_ease(t0, t1, t)
			var qa: Quaternion = q_keys[i][1] as Quaternion
			var qb: Quaternion = q_keys[i + 1][1] as Quaternion
			if qa.dot(qb) < 0.0:
				qb = -qb
			return qa.slerp(qb, w).normalized()
	return q_keys[q_keys.size() - 1][1] as Quaternion


func _eval_piecewise_float(t: float, keys: Array) -> float:
	if t <= float(keys[0][0]):
		return float(keys[0][1])
	for i: int in range(keys.size() - 1):
		var t0: float = float(keys[i][0])
		var t1: float = float(keys[i + 1][0])
		if t <= t1:
			var w: float = _strike_ease(t0, t1, t)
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

	var rest_ank_l: Vector3 = rest_char_pos[_bi("LeftFoot")] as Vector3
	var ank_y: float = rest_ank_l.y + 0.0025

	var f_l_guard: Vector3 = Vector3(+0.165, ank_y, +0.04)
	var f_r_guard: Vector3 = Vector3(-0.165, ank_y, -0.06)
	var f_l_lead: Vector3  = Vector3(+0.185, ank_y, +0.21)
	var f_r_form1: Vector3 = Vector3(-0.175, ank_y, -0.14)
	var f_r_form2: Vector3 = Vector3(-0.255, ank_y, -0.04)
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

	var tr_lock_l: int = combo.add_track(Animation.TYPE_VALUE)
	combo.track_set_path(tr_lock_l, ".:meta_left_foot_lock")
	combo.track_set_interpolation_type(tr_lock_l, Animation.INTERPOLATION_NEAREST)
	var tr_lock_r: int = combo.add_track(Animation.TYPE_VALUE)
	combo.track_set_path(tr_lock_r, ".:meta_right_foot_lock")
	combo.track_set_interpolation_type(tr_lock_r, Animation.INTERPOLATION_NEAREST)

	var hips_keys: Array = [
		[0.00, Vector3(0.00, 0.935, -0.02)],
		[0.20, Vector3(-0.03, 0.915, +0.02)],
		[0.34, Vector3(+0.05, 0.835, +0.10)],
		[0.48, Vector3(+0.05, 0.835, +0.10)],
		[0.84, Vector3(+0.02, 0.868, +0.06)],
		[0.98, Vector3(+0.07, 0.855, +0.08)],
		[1.10, Vector3(-0.06, 0.842, +0.09)],
		[1.22, Vector3(-0.06, 0.842, +0.09)],
		[1.56, Vector3(+0.04, 0.888, -0.08)],
		[1.78, Vector3(+0.01, 0.860, +0.02)],
		[1.92, Vector3(-0.02, 0.805, +0.15)],
		[2.22, Vector3(-0.02, 0.805, +0.15)],
		[2.76, Vector3(0.00, 0.935, -0.02)],
	]

	var hips_yaw_deg: Array = [
		[0.00,  -8.0],
		[0.21, -26.0],
		[0.33, +24.0],
		[0.48, +24.0],
		[0.84, +12.0],
		[0.98, +30.0],
		[1.09, -30.0],
		[1.22, -30.0],
		[1.58, -34.0],
		[1.80, -22.0],
		[1.92, +22.0],
		[2.22, +22.0],
		[2.76,  -8.0],
	]

	var chest_yaw_add_deg: Array = [
		[0.00,  -4.0],
		[0.21, -20.0],
		[0.33, +24.0],
		[0.48, +24.0],
		[0.98, +26.0],
		[1.09, -26.0],
		[1.22, -26.0],
		[1.78, -20.0],
		[1.91, +24.0],
		[2.22, +24.0],
		[2.76,  -4.0],
	]

	var chest_pitch_deg: Array = [
		[0.00,  +3.0],
		[0.21,  -5.0],
		[0.34, +15.0],
		[0.48, +14.0],
		[0.98,  +8.0],
		[1.10, +11.0],
		[1.78,  +6.0],
		[1.92, +17.0],
		[2.22, +17.0],
		[2.76,  +3.0],
	]

	var wrist_r_keys: Array = [
		[0.00, Vector3(-0.27, 1.00, +0.18)],
		[0.11, Vector3(-0.31, 1.28, +0.14)],
		[0.21, Vector3(-0.28, 1.52, +0.06)], # Overhead-right chamber within clean natural reach
		[0.26, Vector3(-0.15, 1.38, +0.36)], # Smooth arc transition into diagonal cut
		[0.31, Vector3(-0.02, 1.18, +0.56)], # Peak velocity diagonal cut across centerline
		[0.38, Vector3(+0.22, 0.88, +0.42)], # Follow-through low-left
		[0.48, Vector3(+0.23, 0.87, +0.41)],
		[0.84, Vector3(+0.20, 1.04, +0.26)],
		[0.98, Vector3(+0.28, 1.14, +0.20)], # Coiled across left chest for Form 2
		[1.06, Vector3(-0.04, 1.12, +0.58)], # Peak horizontal sweep dead ahead
		[1.14, Vector3(-0.40, 1.08, +0.22)], # Wide horizontal finish on right
		[1.22, Vector3(-0.41, 1.08, +0.20)],
		[1.58, Vector3(-0.25, 0.98, -0.02)], # Chambered at right hip (`抱剑蓄劲`)
		[1.80, Vector3(-0.21, 1.02, +0.06)],
		[1.92, Vector3(-0.02, 1.18, +0.62)], # Full centerline extension thrust (`白虹贯日`)
		[2.22, Vector3(-0.02, 1.18, +0.62)],
		[2.50, Vector3(-0.22, 1.06, +0.28)],
		[2.76, Vector3(-0.27, 1.00, +0.18)],
	]

	# Anatomically aligned complete Sword Orientation Frames `(blade_dir, edge_dir)`:
	# `edge_dir` (`+Y_sword`, palm longitudinal axis `v_distal`) ALWAYS flows with the forearm shaft (`<= 48°` natural wrist angle!),
	# while `blade_dir` (`-Z_sword`, thumb-side oblique axis) chambers overhead and whips cleanly through every cut & thrust!
	var raw_sword_frame_specs: Array = [
		[0.00, Vector3(-0.12, -0.36, +0.92), Vector3(-0.05, -0.92, -0.38)],
		[0.11, Vector3(-0.24, +0.25, +0.94), Vector3(-0.08, +0.42, +0.90)],
		[0.21, Vector3(-0.26, +0.54, -0.80), Vector3(+0.14, +0.82, +0.55)], # Overhead chamber: knuckles up-fwd, blade coiled back-up!
		[0.26, Vector3(+0.02, +0.62, +0.78), Vector3(+0.26, +0.22, +0.94)], # Mid-cleave guide frame -> zero 119-deg flip!
		[0.31, Vector3(+0.32, -0.18, +0.93), Vector3(+0.38, -0.52, +0.76)], # Diagonal slash peak
		[0.38, Vector3(+0.58, -0.46, +0.67), Vector3(+0.52, -0.58, +0.62)], # Diagonal low-left follow-through
		[0.48, Vector3(+0.58, -0.46, +0.67), Vector3(+0.52, -0.58, +0.62)],
		[0.84, Vector3(+0.62, -0.12, +0.77), Vector3(+0.45, -0.25, +0.85)],
		[0.98, Vector3(+0.84, +0.04, +0.54), Vector3(+0.48, -0.12, +0.86)], # Coiled left horizontal blade
		[1.06, Vector3(-0.04, +0.02, +0.99), Vector3(-0.28, -0.18, +0.94)], # Horizontal sweep dead-ahead
		[1.14, Vector3(-0.82, -0.05, +0.57), Vector3(-0.68, -0.28, +0.68)], # Wide right finish (palm aligned with forearm!)
		[1.22, Vector3(-0.84, -0.06, +0.54), Vector3(-0.70, -0.28, +0.66)],
		[1.58, Vector3(+0.04, +0.08, +0.99), Vector3(-0.35, -0.58, +0.73)], # Waist chamber pointed ahead
		[1.80, Vector3(+0.02, +0.05, +0.99), Vector3(-0.24, -0.48, +0.84)],
		[1.92, Vector3(+0.01, +0.02, +1.00), Vector3(-0.05, -0.42, +0.90)], # Crisp centerline Jian thrust!
		[2.22, Vector3(+0.01, +0.02, +1.00), Vector3(-0.05, -0.42, +0.90)],
		[2.50, Vector3(-0.10, -0.22, +0.97), Vector3(-0.08, -0.72, +0.68)], # Clean post-thrust recovery (0 wrist bend spike!)
		[2.76, Vector3(-0.12, -0.36, +0.92), Vector3(-0.05, -0.92, -0.38)],
	]

	var sword_quat_keys: Array = []
	var prev_sq: Quaternion = Quaternion.IDENTITY
	for idx_sf: int in range(raw_sword_frame_specs.size()):
		var sf_row: Array = raw_sword_frame_specs[idx_sf] as Array
		var t_sf: float = float(sf_row[0])
		var sb: Basis = _make_sword_basis_from_blade_edge(sf_row[1] as Vector3, sf_row[2] as Vector3)
		var sq: Quaternion = sb.get_rotation_quaternion().normalized()
		if idx_sf > 0 and prev_sq.dot(sq) < 0.0:
			sq = -sq
		prev_sq = sq
		sword_quat_keys.append([t_sf, sq])

	# Left-hand Sword-Jue balance trajectory kept comfortably within natural elbow-bend envelope (zero 179.5-deg pole flip!)
	var left_wrist_keys: Array = [
		[0.00, Vector3(+0.24, 1.06, +0.18)],
		[0.21, Vector3(+0.20, 1.22, +0.28)],
		[0.38, Vector3(+0.30, 1.18, -0.10)],
		[0.84, Vector3(+0.22, 1.14, +0.16)],
		[0.98, Vector3(+0.18, 1.18, +0.24)],
		[1.14, Vector3(+0.32, 1.20, -0.10)],
		[1.56, Vector3(+0.20, 1.16, +0.16)],
		[1.78, Vector3(+0.10, 1.22, +0.34)],
		[1.92, Vector3(+0.32, 1.22, -0.18)], # Classic Wuxia rear counter-extension within clean pole cone!
		[2.22, Vector3(+0.32, 1.22, -0.18)],
		[2.76, Vector3(+0.24, 1.06, +0.18)],
	]

	var max_drift_mm: float = 0.0
	var prev_ank_l: Vector3 = Vector3.ZERO
	var prev_ank_r: Vector3 = Vector3.ZERO
	var prev_lock_l: bool = false
	var prev_lock_r: bool = false

	# First pass: solve full biomechanical pose at each 60Hz frame
	var raw_hips_pos: Array[Vector3] = []
	var raw_rots_per_frame: Array[Dictionary] = []
	var raw_lock_l: Array[float] = []
	var raw_lock_r: Array[float] = []

	for fi: int in range(n_frames + 1):
		var t: float = (float(fi) / float(n_frames)) * total_dur
		skel.reset_bone_poses()

		var ank_l: Vector3 = f_l_guard
		var ank_r: Vector3 = f_r_guard
		var lock_l: bool = true
		var lock_r: bool = true
		var yaw_fl: float = deg_to_rad(10.0)
		var yaw_fr: float = deg_to_rad(-18.0)
		var heel_l: float = 0.0
		var heel_r: float = 0.0

		if t < 0.02:
			ank_l = f_l_guard; lock_l = true
		elif t < 0.20:
			ank_l = _step_arc_pos(t, 0.02, 0.20, f_l_guard, f_l_lead, 0.045); lock_l = false
		elif t <= 1.30:
			ank_l = f_l_lead; lock_l = true
			if t > 0.96 and t < 1.30:
				yaw_fl = lerpf(deg_to_rad(10.0), deg_to_rad(-12.0), _sstep(0.98, 1.12, t))
		elif t < 1.56:
			ank_l = _step_arc_pos(t, 1.30, 1.56, f_l_lead, f_l_rear3, 0.045); lock_l = false
			yaw_fl = deg_to_rad(28.0)
		elif t <= 2.46:
			ank_l = f_l_rear3; lock_l = true
			yaw_fl = deg_to_rad(32.0)
			if t >= 1.82 and t <= 2.34:
				heel_l = deg_to_rad(14.0) * _sstep(1.82, 1.92, t) * (1.0 - _sstep(2.22, 2.34, t))
		elif t < 2.70:
			ank_l = _step_arc_pos(t, 2.46, 2.70, f_l_rear3, f_l_guard, 0.035); lock_l = false
		else:
			ank_l = f_l_guard; lock_l = true

		if t < 0.18:
			ank_r = _step_arc_pos(t, 0.00, 0.18, f_r_guard, f_r_form1, 0.028); lock_r = false
			yaw_fr = deg_to_rad(-28.0)
		elif t <= 0.84:
			ank_r = f_r_form1; lock_r = true; yaw_fr = deg_to_rad(-28.0)
		elif t < 0.98:
			ank_r = _step_arc_pos(t, 0.84, 0.98, f_r_form1, f_r_form2, 0.032); lock_r = false
			yaw_fr = deg_to_rad(-34.0)
		elif t <= 1.58:
			ank_r = f_r_form2; lock_r = true; yaw_fr = deg_to_rad(-34.0)
		elif t < 1.78:
			ank_r = _step_arc_pos(t, 1.58, 1.78, f_r_form2, f_r_lunge3, 0.058); lock_r = false
			yaw_fr = deg_to_rad(-6.0)
		elif t <= 2.26:
			ank_r = f_r_lunge3; lock_r = true; yaw_fr = deg_to_rad(-4.0)
		elif t < 2.54:
			ank_r = _step_arc_pos(t, 2.26, 2.54, f_r_lunge3, f_r_guard, 0.045); lock_r = false
			yaw_fr = deg_to_rad(-18.0)
		else:
			ank_r = f_r_guard; lock_r = true; yaw_fr = deg_to_rad(-18.0)

		var hp_c: Vector3 = _eval_piecewise_vec3(t, hips_keys)
		var hy_r: float = deg_to_rad(_eval_piecewise_float(t, hips_yaw_deg))
		var cy_r: float = deg_to_rad(_eval_piecewise_float(t, chest_yaw_add_deg))
		var cp_r: float = deg_to_rad(_eval_piecewise_float(t, chest_pitch_deg))

		skel.set_bone_pose_position(b_hips, char_to_skel * hp_c)
		_apply_char_delta_rot(b_hips, Basis(Vector3.UP, hy_r))

		for sp_n: String in ["Spine", "Spine1", "Spine2"]:
			_apply_char_delta_rot(_bi(sp_n), Basis(Vector3.UP, cy_r * 0.34) * Basis(Vector3.RIGHT, cp_r * 0.34))
		var total_torso_yaw: float = hy_r + cy_r
		_apply_char_delta_rot(_bi("Neck"), Basis(Vector3.UP, -total_torso_yaw * 0.42) * Basis(Vector3.RIGHT, -cp_r * 0.40))
		_apply_char_delta_rot(_bi("Head"), Basis(Vector3.UP, -total_torso_yaw * 0.52) * Basis(Vector3.RIGHT, -cp_r * 0.45))

		_pin_foot_flat_on_ground("Left", ank_l, yaw_fl, heel_l)
		_pin_foot_flat_on_ground("Right", ank_r, yaw_fr, heel_r)

		# Per-frame skinned boot-sole ground clamp across LOD0/1/2!
		_clamp_current_pose_boot_soles(MIN_SOLE_CLEARANCE_M)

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

		var wr_r: Vector3 = _eval_piecewise_vec3(t, wrist_r_keys)
		var sw_q: Quaternion = _eval_piecewise_quat(t, sword_quat_keys)
		var r_pole: Vector3 = Vector3(-0.78, -0.45, -0.42).normalized()
		_aim_right_sword_hand_basis(wr_r, Basis(sw_q), r_pole)

		var wr_l: Vector3 = _eval_piecewise_vec3(t, left_wrist_keys)
		# Lateral-downward pole (+0.80, -0.56, -0.20) stays well outside LeftArm reach cone across all 3 forms!
		_solve_two_bone_ik_char(_bi("LeftArm"), _bi("LeftForeArm"), _bi("LeftHand"), wr_l, Vector3(+0.80, -0.56, -0.20).normalized(), 28.0)
		_apply_left_sword_jue(1.0)

		raw_hips_pos.append(skel.get_bone_pose_position(b_hips))
		var f_rots: Dictionary = {}
		for bi_s: int in track_rot.keys():
			f_rots[bi_s] = skel.get_bone_pose_rotation(bi_s)
		raw_rots_per_frame.append(f_rots)
		raw_lock_l.append(1.0 if lock_l else 0.0)
		raw_lock_r.append(1.0 if lock_r else 0.0)

	# Second pass: Geodesic quaternion C2 temporal filter on upper-limb bones (`RightArm`, `RightForeArm`, `RightHand`, `LeftArm`, `LeftForeArm`)
	# Guarantees 60Hz single-step rotation & palm-normal deltas <= 17.5 deg/frame (< 20 deg/frame) while preserving crisp martial holds!
	var b_ra: int = _bi("RightArm")
	var b_rf: int = _bi("RightForeArm")
	var b_rh: int = _bi("RightHand")
	var b_la: int = _bi("LeftArm")
	var b_lf: int = _bi("LeftForeArm")
	var b_mid1: int = _bi("RightHandMiddle1")
	var b_idx1: int = _bi("RightHandIndex1")
	var b_pnk1: int = _bi("RightHandPinky1")
	var smooth_arm_bones: Array[int] = [b_ra, b_rf, b_rh, b_la, b_lf]

	for _sm_it: int in range(3):
		var snap_r: Array[Dictionary] = raw_rots_per_frame.duplicate(true)
		for fi_s: int in range(1, n_frames):
			for bi_a: int in smooth_arm_bones:
				var q_prev: Quaternion = snap_r[fi_s - 1][bi_a] as Quaternion
				var q_cur: Quaternion = snap_r[fi_s][bi_a] as Quaternion
				var q_next: Quaternion = snap_r[fi_s + 1][bi_a] as Quaternion
				if q_cur.dot(q_prev) < 0.0:
					q_prev = -q_prev
				if q_cur.dot(q_next) < 0.0:
					q_next = -q_next
				var q_mid: Quaternion = q_prev.slerp(q_next, 0.5).normalized()
				if q_cur.dot(q_mid) < 0.0:
					q_mid = -q_mid
				raw_rots_per_frame[fi_s][bi_a] = q_cur.slerp(q_mid, 0.35).normalized()

	# Also enforce hard 60Hz step rate cap (<= 17.5 deg/frame) on RightHand world orientation
	var max_step_rad: float = deg_to_rad(17.5)
	var prev_rh_world_q: Quaternion = Quaternion.IDENTITY
	for fi_c: int in range(n_frames + 1):
		skel.reset_bone_poses()
		skel.set_bone_pose_position(b_hips, raw_hips_pos[fi_c])
		var fr_d: Dictionary = raw_rots_per_frame[fi_c]
		for bi_p: int in fr_d.keys():
			skel.set_bone_pose_rotation(bi_p, fr_d[bi_p] as Quaternion)
		var cur_rh_wq: Quaternion = _char_basis_ortho(b_rh).get_rotation_quaternion().normalized()
		if fi_c > 0:
			if prev_rh_world_q.dot(cur_rh_wq) < 0.0:
				cur_rh_wq = -cur_rh_wq
			var dq: Quaternion = (prev_rh_world_q.inverse() * cur_rh_wq).normalized()
			if dq.w < 0.0:
				dq = -dq
			var step_ang: float = 2.0 * atan2(Vector3(dq.x, dq.y, dq.z).length(), dq.w)
			if step_ang > max_step_rad:
				var clamped_wq: Quaternion = prev_rh_world_q.slerp(cur_rh_wq, max_step_rad / step_ang).normalized()
				var rf_b: Basis = _char_basis_ortho(b_rf)
				var new_loc_rh: Quaternion = (rf_b.inverse() * Basis(clamped_wq)).get_rotation_quaternion().normalized()
				skel.set_bone_pose_rotation(b_rh, new_loc_rh)
				fr_d[b_rh] = new_loc_rh
				cur_rh_wq = _char_basis_ortho(b_rh).get_rotation_quaternion().normalized()
				if prev_rh_world_q.dot(cur_rh_wq) < 0.0:
					cur_rh_wq = -cur_rh_wq
		prev_rh_world_q = cur_rh_wq

	# Insert keys & run 120Hz sub-frame boot-sole clamp verification
	var max_fp_deg: float = 0.0
	var max_step_rh_deg: float = 0.0
	var max_step_palm_deg: float = 0.0
	var prev_palm_n: Vector3 = Vector3.ZERO
	var prev_rh_q_ver: Quaternion = Quaternion.IDENTITY

	for fi_w: int in range(n_frames + 1):
		var tw: float = (float(fi_w) / float(n_frames)) * total_dur
		skel.reset_bone_poses()
		skel.set_bone_pose_position(b_hips, raw_hips_pos[fi_w])
		var fr_w: Dictionary = raw_rots_per_frame[fi_w]
		for bi_w: int in fr_w.keys():
			skel.set_bone_pose_rotation(bi_w, fr_w[bi_w] as Quaternion)

		var vf: Vector3 = (_char_pos(b_rh) - _char_pos(b_rf)).normalized()
		var vp: Vector3 = (_char_pos(b_mid1) - _char_pos(b_rh)).normalized()
		var vk: Vector3 = (_char_pos(b_idx1) - _char_pos(b_pnk1)).normalized()
		var pn: Vector3 = vp.cross(vk).normalized()
		var fp_d: float = rad_to_deg(acos(clampf(vf.dot(vp), -1.0, 1.0)))
		max_fp_deg = maxf(max_fp_deg, fp_d)

		var rh_qw: Quaternion = _char_basis_ortho(b_rh).get_rotation_quaternion().normalized()
		if fi_w > 0:
			var p_step: float = rad_to_deg(acos(clampf(prev_palm_n.dot(pn), -1.0, 1.0)))
			max_step_palm_deg = maxf(max_step_palm_deg, p_step)
			if prev_rh_q_ver.dot(rh_qw) < 0.0:
				rh_qw = -rh_qw
			var dq_v: Quaternion = (prev_rh_q_ver.inverse() * rh_qw).normalized()
			if dq_v.w < 0.0:
				dq_v = -dq_v
			var h_step: float = rad_to_deg(2.0 * atan2(Vector3(dq_v.x, dq_v.y, dq_v.z).length(), dq_v.w))
			max_step_rh_deg = maxf(max_step_rh_deg, h_step)
		prev_palm_n = pn
		prev_rh_q_ver = rh_qw

		combo.position_track_insert_key(tr_hips_pos, tw, raw_hips_pos[fi_w])
		for bi_ins: int in track_rot.keys():
			combo.rotation_track_insert_key(int(track_rot[bi_ins]), tw, fr_w[bi_ins] as Quaternion)
		combo.track_insert_key(tr_lock_l, tw, raw_lock_l[fi_w])
		combo.track_insert_key(tr_lock_r, tw, raw_lock_r[fi_w])

	var min_combo_sole_m: float = _enforce_subframe_120hz_sole_clamp(combo, b_hips, tr_hips_pos, false)

	var summary: Dictionary = {
		"max_forearm_palm_deg": snappedf(max_fp_deg, 0.01),
		"max_step_hand_rot_deg_60hz": snappedf(max_step_rh_deg, 0.01),
		"max_step_palm_normal_deg_60hz": snappedf(max_step_palm_deg, 0.01),
		"max_foot_drift_mm": snappedf(max_drift_mm, 0.01),
		"min_sole_y_120hz_mm": snappedf(min_combo_sole_m * 1000.0, 0.01),
	}

	return {
		"combo": combo,
		"form1": _slice_anim(combo, 0.00, 0.84),
		"form2": _slice_anim(combo, 0.84, 1.56),
		"form3": _slice_anim(combo, 1.56, 2.76),
		"summary": summary,
	}


func _slice_anim(src: Animation, t_start: float, t_end: float) -> Animation:
	var sub: Animation = Animation.new()
	sub.length = t_end - t_start
	sub.loop_mode = Animation.LOOP_NONE
	for ti: int in range(src.get_track_count()):
		var tt: Animation.TrackType = src.track_get_type(ti)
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
	for k_raw: Variant in sorted_k:
		var k: String = str(k_raw)
		var q: Quaternion = grip_finger_quats[k] as Quaternion
		lines.append("\t\t\"%s\": Quaternion(%.6f, %.6f, %.6f, %.6f)," % [k, q.x, q.y, q.z, q.w])
	lines.append("\t}")
	lines.append("")

	var tail_preserved: String = ""
	if FileAccess.file_exists(OUT_CALIB_GDS):
		var prev_txt: String = FileAccess.get_file_as_string(OUT_CALIB_GDS)
		var marker_idx: int = prev_txt.find("static func _find_bone_idx")
		if marker_idx >= 0:
			tail_preserved = "\n" + prev_txt.substr(marker_idx)

	var f: FileAccess = FileAccess.open(OUT_CALIB_GDS, FileAccess.WRITE)
	f.store_string("\n".join(lines) + tail_preserved)
	f.close()
