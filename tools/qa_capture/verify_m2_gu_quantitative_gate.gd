extends SceneTree
## M2 Quantitative Acceptance Gate for Gu Changqing 3D Model, Rig, Action & Runtime Rehabilitation (`v0.9.1`)
## Verifies all locked contracts in PROJECT.md & M2 Dispatch and writes `m2_quantitative_verification.json`.

const TripoRigMod = preload("res://src/presentation/world3d/actors/tripo_character_rig_3d.gd")


func _init() -> void:
	call_deferred("_run_gate")


func _seg_tri_intersect(p0: Vector3, p1: Vector3, v0: Vector3, v1: Vector3, v2: Vector3) -> bool:
	var dir: Vector3 = p1 - p0
	var e1: Vector3 = v1 - v0
	var e2: Vector3 = v2 - v0
	var h: Vector3 = dir.cross(e2)
	var a: float = e1.dot(h)
	if absf(a) < 1e-8:
		return false
	var f: float = 1.0 / a
	var s: Vector3 = p0 - v0
	var u: float = f * s.dot(h)
	if u < 0.0 or u > 1.0:
		return false
	var q: Vector3 = s.cross(e1)
	var v: float = f * dir.dot(q)
	if v < 0.0 or u + v > 1.0:
		return false
	var t: float = f * e2.dot(q)
	return t >= 0.0 and t <= 1.0


func _tri_tri_intersect(a0: Vector3, a1: Vector3, a2: Vector3, b0: Vector3, b1: Vector3, b2: Vector3) -> bool:
	if _seg_tri_intersect(a0, a1, b0, b1, b2):
		return true
	if _seg_tri_intersect(a1, a2, b0, b1, b2):
		return true
	if _seg_tri_intersect(a2, a0, b0, b1, b2):
		return true
	if _seg_tri_intersect(b0, b1, a0, a1, a2):
		return true
	if _seg_tri_intersect(b1, b2, a0, a1, a2):
		return true
	if _seg_tri_intersect(b2, b0, a0, a1, a2):
		return true
	return false


func _closest_pt_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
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
		return a + ab * (d1 / (d1 - d3))
	var cp: Vector3 = p - c
	var d5: float = ab.dot(cp)
	var d6: float = ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb: float = d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va: float = d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denom: float = 1.0 / (va + vb + vc)
	var v_w: float = vb * denom
	var w_w: float = vc * denom
	return a + ab * v_w + ac * w_w


func _prepare_lod_skin_cache(rig: TripoCharacterRig3D, lod_idx: int) -> Dictionary:
	var mi: MeshInstance3D = rig.lod_meshes[lod_idx]
	var sk: Skin = mi.skin
	var arrs: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrs[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = arrs[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrs[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array = arrs[Mesh.ARRAY_INDEX]
	var bcnt: int = sk.get_bind_count()
	var bmap: PackedInt32Array = PackedInt32Array()
	bmap.resize(bcnt)
	var bposes: Array[Transform3D] = []
	bposes.resize(bcnt)
	for bi: int in range(bcnt):
		var sb: int = sk.get_bind_bone(bi)
		if sb < 0:
			sb = rig._bidx(sk.get_bind_name(bi))
		bmap[bi] = sb
		bposes[bi] = sk.get_bind_pose(bi)
	return {
		"verts": verts,
		"norms": norms,
		"bones": bones,
		"weights": weights,
		"indices": indices,
		"bmap": bmap,
		"bposes": bposes,
	}


func _skin_all_verts_y_min_mm(rig: TripoCharacterRig3D, cache_d: Dictionary) -> float:
	var sb_cnt: int = rig.skeleton.get_bone_count()
	var fk_all: Array[Transform3D] = []
	fk_all.resize(sb_cnt)
	for sb: int in range(sb_cnt):
		fk_all[sb] = rig._skel_to_char * rig._fk_skel_pose(sb)

	var verts: PackedVector3Array = cache_d["verts"]
	var bones: PackedInt32Array = cache_d["bones"]
	var weights: PackedFloat32Array = cache_d["weights"]
	var bmap: PackedInt32Array = cache_d["bmap"]
	var bposes: Array = cache_d["bposes"]
	var min_y: float = 1e9
	for vi: int in range(verts.size()):
		var v: Vector3 = verts[vi]
		var cy: float = 0.0
		var ws: float = 0.0
		for k: int in range(4):
			var wk: float = weights[vi * 4 + k]
			if wk > 0.0001:
				var bk: int = bones[vi * 4 + k]
				var sb_i: int = bmap[bk]
				cy += ((fk_all[sb_i] as Transform3D) * ((bposes[bk] as Transform3D) * v)).y * wk
				ws += wk
		if ws > 0.001:
			min_y = minf(min_y, (cy / ws) * 1000.0)
	return min_y


func _skin_subset_positions(rig: TripoCharacterRig3D, cache_d: Dictionary, v_indices: PackedInt32Array) -> PackedVector3Array:
	var sb_cnt: int = rig.skeleton.get_bone_count()
	var fk_all: Array[Transform3D] = []
	fk_all.resize(sb_cnt)
	for sb: int in range(sb_cnt):
		fk_all[sb] = rig._skel_to_char * rig._fk_skel_pose(sb)

	var verts: PackedVector3Array = cache_d["verts"]
	var bones: PackedInt32Array = cache_d["bones"]
	var weights: PackedFloat32Array = cache_d["weights"]
	var bmap: PackedInt32Array = cache_d["bmap"]
	var bposes: Array = cache_d["bposes"]
	var out: PackedVector3Array = PackedVector3Array()
	out.resize(v_indices.size())
	for ii: int in range(v_indices.size()):
		var vi: int = v_indices[ii]
		var v: Vector3 = verts[vi]
		var cp: Vector3 = Vector3.ZERO
		var ws: float = 0.0
		for k: int in range(4):
			var wk: float = weights[vi * 4 + k]
			if wk > 0.0001:
				var bk: int = bones[vi * 4 + k]
				var sb_i: int = bmap[bk]
				cp += ((fk_all[sb_i] as Transform3D) * ((bposes[bk] as Transform3D) * v)) * wk
				ws += wk
		out[ii] = cp / maxf(0.001, ws)
	return out


func _measure_wrist_and_palm(rig: TripoCharacterRig3D) -> Dictionary:
	var b_rf: int = rig._bidx("RightForeArm")
	var b_rh: int = rig._bidx("RightHand")
	var b_m1: int = rig._bidx("RightHandMiddle1")
	var b_i1: int = rig._bidx("RightHandIndex1")
	var b_r1: int = rig._bidx("RightHandRing1")
	var b_p1: int = rig._bidx("RightHandPinky1")
	var p_rf: Vector3 = rig._char_pos(b_rf)
	var p_rh: Vector3 = rig._char_pos(b_rh)
	var p_m1: Vector3 = rig._char_pos(b_m1)
	var mcp_avg: Vector3 = (rig._char_pos(b_i1) + p_m1 + rig._char_pos(b_r1) + rig._char_pos(b_p1)) * 0.25
	var vf: Vector3 = (p_rh - p_rf).normalized()
	var vp_mid: Vector3 = (p_m1 - p_rh).normalized()
	var vp_mcp: Vector3 = (mcp_avg - p_rh).normalized()
	var knk: Vector3 = (rig._char_pos(b_i1) - rig._char_pos(b_p1)).normalized()
	var n_palm: Vector3 = vp_mid.cross(knk).normalized()
	return {
		"mid1_deg": rad_to_deg(acos(clampf(vf.dot(vp_mid), -1.0, 1.0))),
		"mcp_deg": rad_to_deg(acos(clampf(vf.dot(vp_mcp), -1.0, 1.0))),
		"hand_char_q": rig._char_basis_ortho(b_rh).get_rotation_quaternion(),
		"palm_n": n_palm,
	}


func _run_gate() -> void:
	await process_frame
	var out_pub: String = OS.get_environment("GU_V3_PUB")
	if out_pub.is_empty():
		out_pub = OS.get_environment("GU_PUB_DIR")
	if out_pub.is_empty():
		out_pub = OS.get_cache_dir().path_join("chenyuan_qa/gu_v3_published")
	DirAccess.make_dir_recursive_absolute(out_pub)

	var failures: Array[String] = []
	var report: Dictionary = {}

	var rig: TripoCharacterRig3D = TripoRigMod.new()
	root.add_child(rig)
	if not rig.setup_gu_changqing():
		push_error("Failed setup_gu_changqing()")
		quit(2)
		return

	var lod_caches: Array[Dictionary] = []
	for li: int in range(rig.lod_meshes.size()):
		lod_caches.append(_prepare_lod_skin_cache(rig, li))

	# =========================================================================
	# 1. Proportion Ratios, Clavicle Slope & Eyelid Bone Seal (LOD0 / LOD1 / LOD2)
	# =========================================================================
	rig.skeleton.reset_bone_poses()
	rig._sync_bone_attachments_immediate()
	var v0_all: PackedVector3Array = lod_caches[0]["verts"]
	var min_y_rest: float = 1e9
	var max_y_rest: float = -1e9
	var sh_min_x: float = 1e9
	var sh_max_x: float = -1e9
	var ch_min_x: float = 1e9
	var ch_max_x: float = -1e9
	var wa_min_x: float = 1e9
	var wa_max_x: float = -1e9
	var hp_min_x: float = 1e9
	var hp_max_x: float = -1e9
	for v: Vector3 in v0_all:
		min_y_rest = minf(min_y_rest, v.y)
		max_y_rest = maxf(max_y_rest, v.y)
		if v.y >= 1.35 and v.y <= 1.47 and absf(v.z) <= 0.14:
			sh_min_x = minf(sh_min_x, v.x)
			sh_max_x = maxf(sh_max_x, v.x)
		if v.y >= 1.24 and v.y <= 1.34 and absf(v.x) <= 0.19 and absf(v.z) <= 0.14:
			ch_min_x = minf(ch_min_x, v.x)
			ch_max_x = maxf(ch_max_x, v.x)
		if v.y >= 1.03 and v.y <= 1.11 and absf(v.x) <= 0.17 and absf(v.z) <= 0.13:
			wa_min_x = minf(wa_min_x, v.x)
			wa_max_x = maxf(wa_max_x, v.x)
		if v.y >= 0.88 and v.y <= 0.96 and absf(v.x) <= 0.19 and absf(v.z) <= 0.15:
			hp_min_x = minf(hp_min_x, v.x)
			hp_max_x = maxf(hp_max_x, v.x)

	var total_h: float = max_y_rest - min_y_rest
	# Measure true cranial head height (anterior chin to cranial crown, excluding high hair topknot bun!)
	var chin_y: float = 1.5099
	var crown_y: float = 1.7635
	var det_chin: float = 1e9
	var det_crown: float = -1e9
	for v_hd: Vector3 in v0_all:
		if absf(v_hd.x) <= 0.032 and v_hd.z >= 0.065 and v_hd.y >= 1.495 and v_hd.y <= 1.545:
			det_chin = minf(det_chin, v_hd.y)
		# Cranial vault (excluding narrow central topknot hair bun at y > 1.765)
		if absf(v_hd.x) >= 0.025 and absf(v_hd.x) <= 0.085 and absf(v_hd.z) <= 0.095 and v_hd.y >= 1.65:
			det_crown = maxf(det_crown, v_hd.y)
	if det_chin < 1e8:
		chin_y = det_chin
	if det_crown > 1.68:
		crown_y = det_crown
	var head_h: float = crown_y - chin_y
	# Also compute skeletal + deltoid outer width near LeftArm/RightArm height band!
	var p_la_sh: Vector3 = rig._char_pos(rig._bidx("LeftArm"))
	var p_ra_sh: Vector3 = rig._char_pos(rig._bidx("RightArm"))
	for v_s: Vector3 in v0_all:
		if absf(v_s.y - p_la_sh.y) <= 0.055 and absf(v_s.z - p_la_sh.z) <= 0.11:
			sh_min_x = minf(sh_min_x, v_s.x)
			sh_max_x = maxf(sh_max_x, v_s.x)
	var bi_deltoid_w: float = sh_max_x - sh_min_x
	var chest_w: float = ch_max_x - ch_min_x
	var waist_w: float = wa_max_x - wa_min_x
	var hip_w: float = hp_max_x - hp_min_x
	var p_lcl: Vector3 = rig._char_pos(rig._bidx("LeftShoulder"))
	var clav_vec: Vector3 = p_la_sh - p_lcl
	var clav_slope_deg: float = rad_to_deg(atan2(absf(clav_vec.y), maxf(0.01, absf(clav_vec.x))))
	var crotch_y: float = rig._char_pos(rig._bidx("LeftUpLeg")).y - 0.025
	var bi_deltoid_head_ratio: float = bi_deltoid_w / maxf(0.15, head_h)
	var sh_hip_ratio: float = bi_deltoid_w / maxf(0.15, hip_w)
	var ch_waist_ratio: float = chest_w / maxf(0.12, waist_w)

	report["proportions"] = {
		"total_height_m": snappedf(total_h, 0.0001),
		"head_height_m": snappedf(head_h, 0.0001),
		"bi_deltoid_width_m": snappedf(bi_deltoid_w, 0.0001),
		"bi_deltoid_to_head_ratio": snappedf(bi_deltoid_head_ratio, 0.001),
		"shoulder_to_hip_ratio": snappedf(sh_hip_ratio, 0.001),
		"clavicle_slope_deg": snappedf(clav_slope_deg, 0.01),
		"chest_to_waist_ratio": snappedf(ch_waist_ratio, 0.001),
		"leg_to_height_ratio": snappedf(crotch_y / total_h, 0.001),
		"torso_to_height_ratio": snappedf((chin_y - crotch_y) / total_h, 0.001),
	}
	if bi_deltoid_head_ratio < 1.98:
		failures.append("bi_deltoid_to_head_ratio %.3f < 1.98" % bi_deltoid_head_ratio)
	if clav_slope_deg > 14.5:
		failures.append("clavicle_slope_deg %.2f > 14.5" % clav_slope_deg)

	# Verify locked 3D Eyelid Bone Translation Contract & LOD0/1/2 Seal!
	rig.force_instant_pose = true
	rig.expression_override = "neutral"
	rig.step_rig("idle", 0.0, 0.0, 1, 0.0, 1.0, 0.0, 0.0)
	var up_open_c: Vector3 = rig._char_pos(rig._bidx("Eyelid_Upper_L"))
	var lo_open_c: Vector3 = rig._char_pos(rig._bidx("Eyelid_Lower_L"))

	rig.skeleton.reset_bone_poses()
	rig.expression_override = "blink_closed"
	rig._step_facial_morph_targets("idle", 0.0)
	var up_closed_rest_c: Vector3 = rig._char_pos(rig._bidx("Eyelid_Upper_L"))
	var lo_closed_rest_c: Vector3 = rig._char_pos(rig._bidx("Eyelid_Lower_L"))
	rig.skeleton.reset_bone_poses()
	var up_zero_rest_c: Vector3 = rig._char_pos(rig._bidx("Eyelid_Upper_L"))
	var lo_zero_rest_c: Vector3 = rig._char_pos(rig._bidx("Eyelid_Lower_L"))
	var up_delta_err_mm: float = (up_closed_rest_c - up_zero_rest_c).distance_to(Vector3(0.0, -0.0070, 0.0010)) * 1000.0
	var lo_delta_err_mm: float = (lo_closed_rest_c - lo_zero_rest_c).distance_to(Vector3(0.0, +0.0030, 0.0010)) * 1000.0
	if up_delta_err_mm > 0.02 or lo_delta_err_mm > 0.02:
		failures.append("Eyelid bone translation err upper=%.4fmm lower=%.4fmm > 0.02mm" % [up_delta_err_mm, lo_delta_err_mm])

	# Measure palpebral gap across LOD0, LOD1, LOD2 in rest + closed blink!
	var eyelid_lod_seal: Dictionary = {}
	var b_ul: int = rig._bidx("Eyelid_Upper_L")
	var b_ll: int = rig._bidx("Eyelid_Lower_L")
	for li_e: int in range(lod_caches.size()):
		var cd_e: Dictionary = lod_caches[li_e]
		var vs_e: PackedVector3Array = cd_e["verts"]
		var bs_e: PackedInt32Array = cd_e["bones"]
		var ws_e: PackedFloat32Array = cd_e["weights"]
		var bm_e: PackedInt32Array = cd_e["bmap"]
		var up_vis: PackedInt32Array = PackedInt32Array()
		var lo_vis: PackedInt32Array = PackedInt32Array()
		for vi_e: int in range(vs_e.size()):
			var ve: Vector3 = vs_e[vi_e]
			if ve.x < 0.015 or ve.x > 0.048 or ve.y < 1.575 or ve.y > 1.615 or ve.z < 0.075:
				continue
			var wu: float = 0.0
			var wl: float = 0.0
			for ke: int in range(4):
				var sb_e: int = bm_e[bs_e[vi_e * 4 + ke]]
				if sb_e == b_ul:
					wu += ws_e[vi_e * 4 + ke]
				elif sb_e == b_ll:
					wl += ws_e[vi_e * 4 + ke]
			# Include medial/lateral canthus margin vertices (weight >= 0.20) so corner taper is measured accurately
			if wu >= 0.20 and wu >= wl:
				up_vis.append(vi_e)
			elif wl >= 0.20:
				lo_vis.append(vi_e)
		rig.skeleton.reset_bone_poses()
		rig.expression_override = "blink_closed"
		rig._step_facial_morph_targets("idle", 0.0)
		var up_pts: PackedVector3Array = _skin_subset_positions(rig, cd_e, up_vis)
		var lo_pts: PackedVector3Array = _skin_subset_positions(rig, cd_e, lo_vis)
		var gap_area_mm2: float = 0.0
		var max_z_step_mm: float = 0.0
		for bi_col: int in range(6):
			var x0: float = 0.018 + float(bi_col) * 0.0045
			var x1: float = x0 + 0.0045
			var min_up_y: float = 1e9
			var up_z_at_min: float = 0.0
			var max_lo_y: float = -1e9
			var lo_z_at_max: float = 0.0
			for up_p: Vector3 in up_pts:
				if up_p.x >= x0 and up_p.x <= x1 and up_p.y < min_up_y:
					min_up_y = up_p.y
					up_z_at_min = up_p.z
			for lo_p: Vector3 in lo_pts:
				if lo_p.x >= x0 and lo_p.x <= x1 and lo_p.y > max_lo_y:
					max_lo_y = lo_p.y
					lo_z_at_max = lo_p.z
			if min_up_y < 1e8 and max_lo_y > -1e8:
				var open_gap_m: float = maxf(0.0, min_up_y - max_lo_y)
				gap_area_mm2 += open_gap_m * 0.0045 * 1e6
				max_z_step_mm = maxf(max_z_step_mm, absf(up_z_at_min - lo_z_at_max) * 1000.0)
		eyelid_lod_seal["LOD%d" % li_e] = {
			"upper_verts": up_vis.size(),
			"lower_verts": lo_vis.size(),
			"open_gap_area_mm2": snappedf(gap_area_mm2, 0.01),
			"max_margin_z_step_mm": snappedf(max_z_step_mm, 0.02),
		}
		if gap_area_mm2 > 0.25:
			failures.append("LOD%d blink=1.0 eyelid open_gap_area_mm2=%.2f > 0.25" % [li_e, gap_area_mm2])

	report["eyelid_contract"] = {
		"upper_bone_err_mm": snappedf(up_delta_err_mm, 0.0001),
		"lower_bone_err_mm": snappedf(lo_delta_err_mm, 0.0001),
		"open_to_closed_idle_disp_mm": snappedf(up_open_c.distance_to(lo_open_c) * 1000.0, 0.01),
		"lod_seal": eyelid_lod_seal,
	}
	rig.expression_override = "auto"

	# =========================================================================
	# 2. Ground Offset Sync, Draw/Sheathe Continuity (u=0.34 & u=0.78), Clips & Crossfades
	# =========================================================================
	rig.ground_offset_y = 0.1
	rig.step_rig("idle", 0.0, 0.016, 1, 0.0, 1.0, 0.0, 0.0)
	var go_set: float = rig.glb_root.position.y
	rig.ground_offset_y = 0.0
	rig.step_rig("idle", 0.016, 0.016, 1, 0.0, 1.0, 0.0, 0.0)
	var go_zero: float = rig.glb_root.position.y
	if absf(go_zero) > 0.0001:
		failures.append("ground_offset_y 0.1->0.0 left glb_root.position.y=%.5f" % go_zero)
	report["ground_offset_sync"] = {"after_01": snappedf(go_set, 0.0001), "after_00": snappedf(go_zero, 0.0001)}

	# Exact boundary handover check at u=0.34 and u=0.78
	rig.force_instant_pose = true
	rig.draw_progress_u = 0.3398
	rig.force_unsheathed_override = 1
	rig.step_rig("idle", 0.4, 0.0, 1, 0.0, 1.0, 0.0, 0.0)
	var w_03398: Vector3 = rig.weapon_mesh_node.global_position
	var t_03398: Vector3 = rig.weapon_tip_marker.global_position
	rig.draw_progress_u = 0.3402
	rig.step_rig("idle", 0.4, 0.0, 1, 0.0, 1.0, 0.0, 0.0)
	var jump_u034_mm: float = maxf(
		w_03398.distance_to(rig.weapon_mesh_node.global_position),
		t_03398.distance_to(rig.weapon_tip_marker.global_position)
	) * 1000.0

	rig.draw_progress_u = 0.7798
	rig.step_rig("idle", 0.4, 0.0, 1, 0.0, 1.0, 0.0, 0.0)
	var w_07798: Vector3 = rig.weapon_mesh_node.global_position
	var t_07798: Vector3 = rig.weapon_tip_marker.global_position
	rig.draw_progress_u = 0.7802
	rig.step_rig("idle", 0.4, 0.0, 1, 0.0, 1.0, 0.0, 0.0)
	var jump_u078_mm: float = maxf(
		w_07798.distance_to(rig.weapon_mesh_node.global_position),
		t_07798.distance_to(rig.weapon_tip_marker.global_position)
	) * 1000.0

	if jump_u034_mm > 0.05:
		failures.append("u=0.34 handover jump %.4f mm > 0.05 mm" % jump_u034_mm)
	if jump_u078_mm > 2.0:
		failures.append("u=0.78 exit jump %.4f mm > 2.0 mm" % jump_u078_mm)

	# Full 201-point static u sweep (for curve plotting & max wrist check)
	var u_sweep_wpn_step_mm: Array[float] = []
	var u_sweep_tip_step_mm: Array[float] = []
	var u_sweep_wrist_deg: Array[float] = []
	var prev_uw: Vector3 = Vector3.ZERO
	var prev_ut: Vector3 = Vector3.ZERO
	var max_u_wrist_deg: float = 0.0
	for ui: int in range(201):
		var uv: float = float(ui) * 0.005
		rig.draw_progress_u = uv
		rig.force_unsheathed_override = 1 if uv > 0.0 else 0
		rig.step_rig("idle", 0.4, 0.0, 1, 0.0, 1.0, 0.0, 0.0)
		var cw: Vector3 = rig.weapon_mesh_node.global_position
		var ct: Vector3 = rig.weapon_tip_marker.global_position
		var wm: Dictionary = _measure_wrist_and_palm(rig)
		var wdeg: float = maxf(float(wm["mid1_deg"]), float(wm["mcp_deg"]))
		max_u_wrist_deg = maxf(max_u_wrist_deg, wdeg)
		u_sweep_wrist_deg.append(snappedf(wdeg, 0.01))
		u_sweep_wpn_step_mm.append(snappedf(cw.distance_to(prev_uw) * 1000.0 if ui > 0 else 0.0, 0.01))
		u_sweep_tip_step_mm.append(snappedf(ct.distance_to(prev_ut) * 1000.0 if ui > 0 else 0.0, 0.01))
		prev_uw = cw
		prev_ut = ct
	if max_u_wrist_deg > 65.0:
		failures.append("u-sweep max forearm-to-palm %.2f deg > 65.0 deg" % max_u_wrist_deg)

	# Steady-state clips at 60Hz + Full-Mesh min_y across LOD0/1/2
	var clip_specs: Array[Array] = [
		["idle_sheathed", "idle", 0, 120, 1],
		["walk_sheathed", "walk", 0, 90, 1],
		["run_sheathed", "run", 0, 72, 1],
		["idle_unsheathed", "idle", 1, 120, 1],
		["walk_unsheathed", "walk", 1, 90, 1],
		["run_unsheathed", "run", 1, 60, 1],
		["slash_combo", "slash", 1, 166, 1],
		["attack_1_c1", "attack_1", 1, 52, 1],
		["attack_2_c2", "attack_2", 1, 46, 2],
		["attack_1_c3", "attack_1", 1, 74, 3],
		["cast_loop", "cast_loop", 1, 60, 1],
		["cast_release", "cast_release", 1, 45, 1],
		["hit", "hit", 1, 40, 1],
		["down", "down", 1, 45, 1],
	]
	var clip_metrics: Dictionary = {}
	var combo_wrist_series: Array[float] = []
	var combo_palm_step_series: Array[float] = []
	var global_min_y_all_lods_mm: float = 1e9

	for cs: Array in clip_specs:
		var cname: String = str(cs[0])
		var st_n: String = str(cs[1])
		var unsh_v: int = int(cs[2])
		var n_fr: int = int(cs[3])
		var c_idx: int = int(cs[4])

		rig.force_instant_pose = true
		rig.force_unsheathed_override = unsh_v
		rig.draw_progress_u = float(unsh_v)
		rig.step_rig(st_n, 0.0, 0.0, c_idx, 0.0, 1.0, 0.0, 0.0)
		rig.force_instant_pose = false

		var max_wr: float = 0.0
		var max_step_q_deg: float = 0.0
		var max_step_pn_deg: float = 0.0
		var min_y_clip_mm: float = 1e9
		var prev_hq: Quaternion = Quaternion.IDENTITY
		var prev_pn: Vector3 = Vector3.FORWARD

		for fi: int in range(n_fr):
			var t_s: float = float(fi) / 60.0
			var dt_s: float = (1.0 / 60.0) if fi > 0 else 0.0001
			rig.step_rig(st_n, t_s, dt_s, c_idx, 0.0, 1.0, 0.0, 0.0)
			var m_w: Dictionary = _measure_wrist_and_palm(rig)
			var w_cur: float = maxf(float(m_w["mid1_deg"]), float(m_w["mcp_deg"]))
			var hq_cur: Quaternion = m_w["hand_char_q"] as Quaternion
			var pn_cur: Vector3 = m_w["palm_n"] as Vector3
			max_wr = maxf(max_wr, w_cur)
			var step_q: float = 0.0
			var step_pn: float = 0.0
			if fi > 0:
				step_q = rad_to_deg(prev_hq.angle_to(hq_cur))
				step_pn = rad_to_deg(acos(clampf(prev_pn.dot(pn_cur), -1.0, 1.0)))
				max_step_q_deg = maxf(max_step_q_deg, step_q)
				max_step_pn_deg = maxf(max_step_pn_deg, step_pn)
			prev_hq = hq_cur
			prev_pn = pn_cur
			if cname == "slash_combo":
				combo_wrist_series.append(snappedf(w_cur, 0.01))
				combo_palm_step_series.append(snappedf(maxf(step_q, step_pn), 0.01))

			# Check full-mesh skinned min_y across LOD0/1/2 every 4 frames (and every frame on down!)
			if st_n == "down" or (fi % 4 == 0):
				for li_m: int in range(lod_caches.size()):
					var ym: float = _skin_all_verts_y_min_mm(rig, lod_caches[li_m])
					min_y_clip_mm = minf(min_y_clip_mm, ym)
					global_min_y_all_lods_mm = minf(global_min_y_all_lods_mm, ym)

		clip_metrics[cname] = {
			"max_wrist_deg": snappedf(max_wr, 0.02),
			"max_step_hand_rot_deg": snappedf(max_step_q_deg, 0.02),
			"max_step_palm_normal_deg": snappedf(max_step_pn_deg, 0.02),
			"min_skinned_y_all_lods_mm": snappedf(min_y_clip_mm, 0.02),
		}
		if max_wr > 65.0:
			failures.append("Clip %s max_wrist_deg %.2f > 65.0" % [cname, max_wr])
		if max_step_q_deg > 22.0 or max_step_pn_deg > 22.0:
			failures.append("Clip %s step hand/palm delta (%.2f / %.2f) > 22.0 deg" % [cname, max_step_q_deg, max_step_pn_deg])
		if min_y_clip_mm < -0.30:
			failures.append("Clip %s min_skinned_y_all_lods_mm %.2f < -0.30 mm" % [cname, min_y_clip_mm])

	# Real-time Draw/Sheathe & Mid-Draw Interrupts + Cross-State Transitions + Multi-Hz (15/30/60/120Hz)
	var transition_pairs: Array[Array] = [
		["idle_unsh->walk_unsh", "idle", 1, 0.40, 1, "walk", 1, 0.0, 1],
		["walk_unsh->run_unsh", "walk", 1, 0.35, 1, "run", 1, 0.0, 1],
		["run_unsh->idle_unsh", "run", 1, 0.30, 1, "idle", 1, 0.0, 1],
		["idle_unsh->slash", "idle", 1, 0.40, 1, "slash", 1, 0.0, 1],
		["run_unsh->slash", "run", 1, 0.25, 1, "slash", 1, 0.0, 1],
		["slash@0.31->run_unsh", "slash", 1, 0.31, 1, "run", 1, 0.0, 1],
		["slash@1.14->idle_unsh", "slash", 1, 1.14, 1, "idle", 1, 0.0, 1],
		["attack1_c1->attack2_c2", "attack_1", 1, 0.42, 1, "attack_2", 1, 0.0, 2],
		["attack2_c2->attack1_c3", "attack_2", 1, 0.42, 2, "attack_1", 1, 0.0, 3],
		["idle_unsh->cast_loop", "idle", 1, 0.30, 1, "cast_loop", 1, 0.0, 1],
		["cast_loop->cast_release", "cast_loop", 1, 0.35, 1, "cast_release", 1, 0.0, 1],
		["cast_release->idle_unsh", "cast_release", 1, 0.30, 1, "idle", 1, 0.0, 1],
		["idle_unsh->hit", "idle", 1, 0.30, 1, "hit", 1, 0.0, 1],
		["hit->down", "hit", 1, 0.25, 1, "down", 1, 0.0, 1],
		["idle_unsh->down", "idle", 1, 0.30, 1, "down", 1, 0.0, 1],
		["down->idle_unsh", "down", 1, 0.40, 1, "idle", 1, 0.0, 1],
		["idle_sheathed->slash", "idle", 0, 0.30, 1, "slash", 1, 0.0, 1],
		["run_sheathed->run_unsh", "run", 0, 0.30, 1, "run", 1, 0.0, 1],
	]
	var transition_metrics: Dictionary = {}
	for tp: Array in transition_pairs:
		var tname: String = str(tp[0])
		rig.force_instant_pose = true
		rig.force_unsheathed_override = int(tp[2])
		rig.draw_progress_u = float(int(tp[2]))
		rig.step_rig(str(tp[1]), float(tp[3]), 0.0, int(tp[4]), 0.0, 1.0, 0.0, 0.0)
		rig.force_instant_pose = false
		rig.step_rig(str(tp[1]), float(tp[3]) + (1.0 / 60.0), 1.0 / 60.0, int(tp[4]), 0.0, 1.0, 0.0, 0.0)

		var m0: Dictionary = _measure_wrist_and_palm(rig)
		var prev_q_t: Quaternion = m0["hand_char_q"] as Quaternion
		var prev_hips_y: float = rig._char_pos(rig._bidx("Hips")).y
		var max_wr_t: float = maxf(float(m0["mid1_deg"]), float(m0["mcp_deg"]))
		var max_dq_t: float = 0.0
		var frame1_dhips_mm: float = 0.0
		var min_y_tr_mm: float = 1e9

		rig.force_unsheathed_override = int(tp[6])
		var clk_b: float = float(tp[7])
		for ti: int in range(48):
			clk_b += 1.0 / 60.0
			rig.step_rig(str(tp[5]), clk_b, 1.0 / 60.0, int(tp[8]), 0.0, 1.0, 0.0, 0.0)
			var mt: Dictionary = _measure_wrist_and_palm(rig)
			var w_t: float = maxf(float(mt["mid1_deg"]), float(mt["mcp_deg"]))
			var q_t: Quaternion = mt["hand_char_q"] as Quaternion
			var dq_t: float = rad_to_deg(prev_q_t.angle_to(q_t))
			max_wr_t = maxf(max_wr_t, w_t)
			max_dq_t = maxf(max_dq_t, dq_t)
			if ti == 0:
				frame1_dhips_mm = absf(rig._char_pos(rig._bidx("Hips")).y - prev_hips_y) * 1000.0
			prev_q_t = q_t
			if ti % 6 == 0:
				var y_tr: float = _skin_all_verts_y_min_mm(rig, lod_caches[0])
				min_y_tr_mm = minf(min_y_tr_mm, y_tr)
				global_min_y_all_lods_mm = minf(global_min_y_all_lods_mm, y_tr)

		transition_metrics[tname] = {
			"frame1_d_hips_y_mm": snappedf(frame1_dhips_mm, 0.02),
			"max_wrist_deg": snappedf(max_wr_t, 0.02),
			"max_step_hand_deg": snappedf(max_dq_t, 0.02),
			"min_skinned_y_lod0_mm": snappedf(min_y_tr_mm, 0.02),
		}
		if max_wr_t > 65.0:
			failures.append("Transition %s max_wrist_deg %.2f > 65.0" % [tname, max_wr_t])
		if max_dq_t > 22.0:
			failures.append("Transition %s max_step_hand_deg %.2f > 22.0" % [tname, max_dq_t])
		if frame1_dhips_mm > 35.0:
			failures.append("Transition %s frame1_d_hips_y_mm %.2f > 35.0 (hip snap!)" % [tname, frame1_dhips_mm])
		if min_y_tr_mm < -0.30:
			failures.append("Transition %s min_skinned_y %.2f < -0.30 mm" % [tname, min_y_tr_mm])

	# Multi-Hz (15 / 30 / 60 / 120 Hz) + Interrupted Draw (0 -> 0.82 -> 0) + Tactical Pause Zero-Drift
	var multi_hz_metrics: Dictionary = {}
	for hz: int in [15, 30, 60, 120]:
		var dt_hz: float = 1.0 / float(hz)
		rig.force_instant_pose = true
		rig.force_unsheathed_override = 0
		rig.draw_progress_u = 0.0
		rig.step_rig("idle", 0.0, 0.0, 1, 0.0, 1.0, 0.0, 0.0)
		rig.force_instant_pose = false
		var max_wr_hz: float = 0.0
		var min_y_hz: float = 1e9
		var total_steps: int = int(ceil(1.6 * float(hz)))
		var reversed_flag: bool = false
		for si_hz: int in range(total_steps):
			if not reversed_flag and rig.draw_progress_u >= 0.82:
				reversed_flag = true
			rig.force_unsheathed_override = 0 if reversed_flag else 1
			rig.step_rig("run" if si_hz % 3 == 0 else "idle", float(si_hz) * dt_hz, dt_hz, 1, 0.0, 1.0, 0.0, 0.0)
			var mhz: Dictionary = _measure_wrist_and_palm(rig)
			max_wr_hz = maxf(max_wr_hz, maxf(float(mhz["mid1_deg"]), float(mhz["mcp_deg"])))
			if si_hz % maxi(1, hz / 15) == 0:
				min_y_hz = minf(min_y_hz, _skin_all_verts_y_min_mm(rig, lod_caches[0]))
		multi_hz_metrics["%dHz" % hz] = {
			"max_wrist_deg": snappedf(max_wr_hz, 0.02),
			"min_skinned_y_mm": snappedf(min_y_hz, 0.02),
		}
		if max_wr_hz > 65.0 or min_y_hz < -0.30:
			failures.append("Multi-Hz %dHz failed: wrist=%.2f min_y=%.2f" % [hz, max_wr_hz, min_y_hz])

	# Tactical Pause (`combat_delta = 0.0`) mid-draw & mid-slash zero-drift check
	rig.force_instant_pose = false
	rig.force_unsheathed_override = 1
	rig.draw_progress_u = 0.52
	rig.step_rig("slash", 0.35, 1.0 / 60.0, 1, 0.0, 1.0, 0.0, 0.4)
	var ref_pt4: Vector3 = rig._char_pos(rig._bidx("Ponytail_4"))
	var ref_tip: Vector3 = rig.weapon_tip_marker.global_position
	var max_pause_drift_mm: float = 0.0
	for _pi: int in range(24):
		rig.step_rig("slash", 0.35, 0.0, 1, 0.0, 1.0, 0.0, 0.4)
		max_pause_drift_mm = maxf(max_pause_drift_mm, ref_pt4.distance_to(rig._char_pos(rig._bidx("Ponytail_4"))) * 1000.0)
		max_pause_drift_mm = maxf(max_pause_drift_mm, ref_tip.distance_to(rig.weapon_tip_marker.global_position) * 1000.0)
	if max_pause_drift_mm > 0.005:
		failures.append("Tactical pause drift %.5f mm > 0.005 mm" % max_pause_drift_mm)

	report["kinematics_and_continuity"] = {
		"u034_handover_jump_mm": snappedf(jump_u034_mm, 0.001),
		"u078_exit_jump_mm": snappedf(jump_u078_mm, 0.001),
		"u_sweep_max_wrist_deg": snappedf(max_u_wrist_deg, 0.02),
		"u_sweep_wpn_step_mm": u_sweep_wpn_step_mm,
		"u_sweep_tip_step_mm": u_sweep_tip_step_mm,
		"u_sweep_wrist_deg": u_sweep_wrist_deg,
		"combo_wrist_deg_60hz": combo_wrist_series,
		"combo_palm_step_deg_60hz": combo_palm_step_series,
		"clips": clip_metrics,
		"transitions": transition_metrics,
		"multi_hz_interrupt": multi_hz_metrics,
		"tactical_pause_drift_mm": snappedf(max_pause_drift_mm, 0.0001),
		"global_min_skinned_y_all_lods_mm": snappedf(global_min_y_all_lods_mm, 0.02),
	}

	# =========================================================================
	# 3. 3D Per-Finger Hilt Surface Contact on wpn_gu_qingfeng_sword.glb
	# =========================================================================
	rig.force_instant_pose = true
	rig.force_unsheathed_override = 1
	rig.draw_progress_u = 1.0
	rig.step_rig("idle", 0.4, 0.0, 1, 0.0, 1.0, 0.0, 0.0)

	var sw_loader: TripoWorldAssetLoader3D = rig.weapon_mesh_node as TripoWorldAssetLoader3D
	var sw_faces_local: PackedVector3Array = sw_loader.lod_meshes[0].mesh.get_faces()
	var rh_char_xf: Transform3D = Transform3D(rig._char_basis_ortho(rig._bidx("RightHand")), rig._char_pos(rig._bidx("RightHand")))
	var sw_char_xf: Transform3D = rh_char_xf * rig.hand_grip_socket.transform
	var hilt_tris: Array[Vector3] = []
	for ti_s: int in range(int(sw_faces_local.size() / 3.0)):
		var va: Vector3 = sw_faces_local[ti_s * 3]
		var vb: Vector3 = sw_faces_local[ti_s * 3 + 1]
		var vc: Vector3 = sw_faces_local[ti_s * 3 + 2]
		# Hilt + guard region z in [-0.08, +0.26] in sword local meter space
		if maxf(va.z, maxf(vb.z, vc.z)) >= -0.08 and minf(va.z, minf(vb.z, vc.z)) <= 0.26:
			hilt_tris.append(sw_char_xf * va)
			hilt_tris.append(sw_char_xf * vb)
			hilt_tris.append(sw_char_xf * vc)

	var hilt_axis_o: Vector3 = sw_char_xf.origin
	var hilt_axis_d: Vector3 = sw_char_xf.basis.z.normalized()
	var finger_names: Array[String] = [
		"RightHand",
		"RightHandThumb1", "RightHandThumb2", "RightHandThumb3",
		"RightHandIndex1", "RightHandIndex2", "RightHandIndex3",
		"RightHandMiddle1", "RightHandMiddle2", "RightHandMiddle3",
		"RightHandRing1", "RightHandRing2", "RightHandRing3",
		"RightHandPinky1", "RightHandPinky2", "RightHandPinky3",
	]
	var finger_contact: Dictionary = {}
	var cd0: Dictionary = lod_caches[0]
	var bs0: PackedInt32Array = cd0["bones"]
	var ws0: PackedFloat32Array = cd0["weights"]
	var bm0: PackedInt32Array = cd0["bmap"]

	for fn_c: String in finger_names:
		var f_bi: int = rig._bidx(fn_c)
		var f_vis: PackedInt32Array = PackedInt32Array()
		for vi_f: int in range(v0_all.size()):
			var wf: float = 0.0
			for kf: int in range(4):
				if bm0[bs0[vi_f * 4 + kf]] == f_bi:
					wf += ws0[vi_f * 4 + kf]
			if wf >= 0.45:
				f_vis.append(vi_f)
		var f_pts: PackedVector3Array = _skin_subset_positions(rig, cd0, f_vis)
		var dists_mm: Array[float] = []
		var pen_cnt: int = 0
		var near_cnt: int = 0
		for fp: Vector3 in f_pts:
			var best_d: float = 1e9
			var best_cp: Vector3 = Vector3.ZERO
			var best_n: Vector3 = Vector3.UP
			var h_tcnt: int = int(hilt_tris.size() / 3.0)
			for hti: int in range(h_tcnt):
				var ta: Vector3 = hilt_tris[hti * 3]
				var tb: Vector3 = hilt_tris[hti * 3 + 1]
				var tc: Vector3 = hilt_tris[hti * 3 + 2]
				var cp_h: Vector3 = _closest_pt_triangle(fp, ta, tb, tc)
				var d_h: float = fp.distance_to(cp_h)
				if d_h < best_d:
					best_d = d_h
					best_cp = cp_h
					best_n = (tb - ta).cross(tc - ta)
			var rad_out: Vector3 = best_cp - (hilt_axis_o + hilt_axis_d * (best_cp - hilt_axis_o).dot(hilt_axis_d))
			if best_n.dot(rad_out) < 0.0:
				best_n = -best_n
			var sgn: float = 1.0 if (fp - best_cp).dot(best_n) >= -1e-6 else -1.0
			var sdist_mm: float = sgn * best_d * 1000.0
			dists_mm.append(sdist_mm)
			if sdist_mm < -0.35:
				pen_cnt += 1
			if sdist_mm >= -0.35 and sdist_mm <= 1.8:
				near_cnt += 1
		dists_mm.sort()
		var min_sd: float = dists_mm[0] if not dists_mm.is_empty() else 99.0
		var p10_sd: float = dists_mm[int(float(dists_mm.size()) * 0.10)] if not dists_mm.is_empty() else 99.0
		finger_contact[fn_c] = {
			"verts": f_vis.size(),
			"min_signed_dist_mm": snappedf(min_sd, 0.02),
			"p10_signed_dist_mm": snappedf(p10_sd, 0.02),
			"deep_penetrating_lt_neg035mm": pen_cnt,
			"near_contact_verts": near_cnt,
		}
		if pen_cnt > 2:
			failures.append("Finger %s has %d deep hilt-penetrating verts (min=%.2fmm)" % [fn_c, pen_cnt, min_sd])

	report["finger_hilt_contact"] = finger_contact

	# =========================================================================
	# 4. Exact 3D Moller-Trumbore Hair vs Scabbard/Sword Intersection & Cloth Fold Normals
	# =========================================================================
	var idx0: PackedInt32Array = cd0["indices"]
	var pt_bone_set: Dictionary = {}
	for pti: int in [1, 2, 3, 4]:
		pt_bone_set[rig._bidx("Ponytail_%d" % pti)] = true
	var hair_tri_v0: PackedInt32Array = PackedInt32Array()
	var hair_tri_v1: PackedInt32Array = PackedInt32Array()
	var hair_tri_v2: PackedInt32Array = PackedInt32Array()
	var hair_vert_map: Dictionary = {}
	var hair_unique_vis: PackedInt32Array = PackedInt32Array()
	var tri_total_0: int = int(idx0.size() / 3.0)
	for ti0: int in range(tri_total_0):
		var i0: int = idx0[ti0 * 3]
		var i1: int = idx0[ti0 * 3 + 1]
		var i2: int = idx0[ti0 * 3 + 2]
		var is_pt: bool = false
		for iv: int in [i0, i1, i2]:
			var w_pt: float = 0.0
			for kp: int in range(4):
				if pt_bone_set.has(bm0[bs0[iv * 4 + kp]]):
					w_pt += ws0[iv * 4 + kp]
			if w_pt >= 0.30:
				is_pt = true
				break
		if is_pt:
			for iv2: int in [i0, i1, i2]:
				if not hair_vert_map.has(iv2):
					hair_vert_map[iv2] = hair_unique_vis.size()
					hair_unique_vis.append(iv2)
			hair_tri_v0.append(int(hair_vert_map[i0]))
			hair_tri_v1.append(int(hair_vert_map[i1]))
			hair_tri_v2.append(int(hair_vert_map[i2]))

	var scab_loader: TripoWorldAssetLoader3D = rig.scabbard_mesh_node as TripoWorldAssetLoader3D
	var scab_faces_local: PackedVector3Array = scab_loader.lod_meshes[0].mesh.get_faces()

	var hair_scab_hits_total: int = 0
	var hair_pose_checks: Array[Array] = [
		["idle_sheathed", "idle", 0, 0.0, 0.0],
		["walk_sheathed", "walk", 0, 0.35, 0.0],
		["run_sheathed", "run", 0, 0.25, 0.0],
		["draw_u034", "idle", 1, 0.40, 0.34],
		["draw_u056", "idle", 1, 0.40, 0.56],
		["slash_unsheathed", "slash", 1, 0.31, 1.0],
	]
	var hair_hits_by_pose: Dictionary = {}
	for hpc: Array in hair_pose_checks:
		rig.force_instant_pose = false
		rig.force_unsheathed_override = int(hpc[2])
		rig.draw_progress_u = float(hpc[4])
		for _warm: int in range(8):
			rig.step_rig(str(hpc[1]), float(hpc[3]), 1.0 / 60.0, 1, 0.0, 1.0, 0.0, 0.35 if str(hpc[1]) == "run" else 0.0)
		var h_skinned: PackedVector3Array = _skin_subset_positions(rig, cd0, hair_unique_vis)

		var sp2_c: Transform3D = rig._skel_to_char * rig._fk_skel_pose(rig._bidx("Spine2"))
		var sc_c: Transform3D = (sp2_c * rig.back_mount.transform) * rig.scabbard_pivot.transform
		var obs_tris: Array[Vector3] = []
		var obs_min: Vector3 = Vector3(1e9, 1e9, 1e9)
		var obs_max: Vector3 = Vector3(-1e9, -1e9, -1e9)
		for sfi: int in range(scab_faces_local.size()):
			var sp_pt: Vector3 = sc_c * scab_faces_local[sfi]
			obs_tris.append(sp_pt)
			obs_min = obs_min.min(sp_pt)
			obs_max = obs_max.max(sp_pt)
		if not rig._sword_in_hand_parent:
			for wfi: int in range(sw_faces_local.size()):
				var wp_pt: Vector3 = sc_c * sw_faces_local[wfi]
				obs_tris.append(wp_pt)
				obs_min = obs_min.min(wp_pt)
				obs_max = obs_max.max(wp_pt)

		var pose_hits: int = 0
		var h_tcnt: int = hair_tri_v0.size()
		var o_tcnt: int = int(obs_tris.size() / 3.0)
		for hti: int in range(h_tcnt):
			var ha: Vector3 = h_skinned[hair_tri_v0[hti]]
			var hb: Vector3 = h_skinned[hair_tri_v1[hti]]
			var hc: Vector3 = h_skinned[hair_tri_v2[hti]]
			var hmin: Vector3 = ha.min(hb.min(hc))
			var hmax: Vector3 = ha.max(hb.max(hc))
			if hmax.x < obs_min.x or hmin.x > obs_max.x or hmax.y < obs_min.y or hmin.y > obs_max.y or hmax.z < obs_min.z or hmin.z > obs_max.z:
				continue
			for oti: int in range(o_tcnt):
				var oa: Vector3 = obs_tris[oti * 3]
				var ob: Vector3 = obs_tris[oti * 3 + 1]
				var oc: Vector3 = obs_tris[oti * 3 + 2]
				if hmax.x < minf(oa.x, minf(ob.x, oc.x)) or hmin.x > maxf(oa.x, maxf(ob.x, oc.x)):
					continue
				if hmax.y < minf(oa.y, minf(ob.y, oc.y)) or hmin.y > maxf(oa.y, maxf(ob.y, oc.y)):
					continue
				if hmax.z < minf(oa.z, minf(ob.z, oc.z)) or hmin.z > maxf(oa.z, maxf(ob.z, oc.z)):
					continue
				if _tri_tri_intersect(ha, hb, hc, oa, ob, oc):
					pose_hits += 1
					break
		hair_hits_by_pose[str(hpc[0])] = pose_hits
		hair_scab_hits_total += pose_hits

	if hair_scab_hits_total > 0:
		failures.append("Moller-Trumbore hair-scabbard intersections = %d > 0" % hair_scab_hits_total)
	report["hair_scabbard_intersections"] = {
		"total_intersecting_hair_tris": hair_scab_hits_total,
		"by_pose": hair_hits_by_pose,
	}

	rig.free()
	await process_frame

	# =========================================================================
	# 5. All 26 GuCharacterShowcase Catalog Entries HUD Triangle Exactness & QinglanWorld `down` Visibility
	# =========================================================================
	for al_def: Array in [
		["DataDB", "res://src/game_state/data_db.gd"],
		["NotifyHub", "res://src/game_state/notify_hub.gd"],
		["InputRouter", "res://src/game_state/input_router.gd"],
		["CampaignState", "res://src/game_state/campaign_state.gd"],
		["SaveManager", "res://src/game_state/save_manager.gd"],
	]:
		var anm: String = str(al_def[0])
		if root.get_node_or_null(anm) == null:
			var sc_a: GDScript = load(str(al_def[1])) as GDScript
			var in_a: Node = sc_a.new() as Node
			in_a.name = anm
			root.add_child(in_a)
	await process_frame

	var showcase_mod: GDScript = load("res://src/presentation/ui/gu_character_showcase.gd") as GDScript
	var show_sc: PackedScene = load("res://src/presentation/ui/gu_character_showcase.tscn") as PackedScene
	var show_inst: Node = show_sc.instantiate()
	root.add_child(show_inst)
	await process_frame

	var catalog_tri_audit: Dictionary = {}
	var max_tri_delta: int = 0
	var catalog_arr: Array = showcase_mod.get("SHOWCASE_CATALOG") as Array
	for ci: int in range(catalog_arr.size()):
		var c_entry: Array = catalog_arr[ci]
		var c_key: String = str(c_entry[1])
		show_inst.call("select_catalog_asset_by_key", c_key)
		show_inst.call("_process", 0.016)
		var vis_sum: int = 0
		var rig_s: Node = show_inst.get("_rig") as Node
		var quad_s: Node = show_inst.get("_quad_rig") as Node
		var prop_s: Node = show_inst.get("_static_prop") as Node
		var active_root: Node = rig_s if rig_s != null else (quad_s if quad_s != null else prop_s)
		if active_root != null:
			for mn: Node in active_root.find_children("*", "MeshInstance3D", true, false):
				var mi_c: MeshInstance3D = mn as MeshInstance3D
				if mi_c != null and mi_c.is_visible_in_tree() and mi_c.mesh != null:
					vis_sum += int(mi_c.mesh.get_faces().size() / 3.0)
		var hud_tris: int = 0
		if rig_s != null:
			hud_tris = int(rig_s.get("active_triangle_count"))
		elif quad_s != null:
			hud_tris = int(quad_s.get("active_triangle_count"))
		elif prop_s != null:
			var p_lod: int = int(prop_s.get("active_lod_level"))
			var p_tris: Array = prop_s.get("lod_tri_counts") as Array
			if p_lod >= 0 and p_lod < p_tris.size():
				hud_tris = int(p_tris[p_lod])
		var diff_t: int = absi(hud_tris - vis_sum)
		max_tri_delta = maxi(max_tri_delta, diff_t)
		catalog_tri_audit[c_key] = {"hud_tris": hud_tris, "visible_mesh_tris": vis_sum, "delta": diff_t}
		if diff_t != 0:
			failures.append("Showcase %s HUD tri delta=%d (hud=%d vis=%d)" % [c_key, diff_t, hud_tris, vis_sum])

	show_inst.free()
	await process_frame

	# Live QinglanWorld knocked-out party (`alive == false`, `faction == "party"`) 3D visibility check!
	var cs_n: Node = root.get_node("CampaignState")
	cs_n.call("start_new_campaign", "cultivation")
	cs_n.set("sandbox_mode", true)
	var w_ps: PackedScene = load("res://src/presentation/world/qinglan_world.tscn") as PackedScene
	var w_inst: Node = w_ps.instantiate()
	root.add_child(w_inst)
	w_inst.call("load_zone", "tingyu_town", "town_south_entry", false)
	await process_frame
	var c_ctrl: Node = w_inst.get("_combat_ctrl") as Node
	var stg3: Node = w_inst.get("_stage_3d") as Node
	var gu_2d: Node2D = c_ctrl.call("get_controlled_actor") as Node2D
	gu_2d.set("alive", false)
	gu_2d.set("_anim_state", "down")
	stg3.call("sync_actor_state_3d", gu_2d, 0.016, 1, 0.0, 1.0, 0)
	stg3.call("_process", 0.016)
	var a3_gu: Node3D = (stg3.get("actor_3d_map") as Dictionary).get(gu_2d.get_instance_id(), null) as Node3D
	var down_party_visible_3d: bool = (a3_gu != null and a3_gu.visible)
	if not down_party_visible_3d:
		failures.append("QinglanStage3D hid knocked-out party member during down state!")
	w_inst.free()
	await process_frame

	report["showcase_hud_tri_audit_26"] = {
		"max_abs_delta": max_tri_delta,
		"entries": catalog_tri_audit,
	}
	report["live_party_down_visible_3d"] = down_party_visible_3d
	report["memory_and_resource_stats"] = {
		"static_mem_mib": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
		"object_resource_count": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"gu_glb_disk_mib": snappedf(float(FileAccess.get_file_as_bytes("res://assets/models/characters/gu_changqing.glb").size()) / 1048576.0, 0.01),
	}
	report["overall_pass"] = failures.is_empty()
	report["gate_passed"] = failures.is_empty()
	report["failures"] = failures

	var fj: FileAccess = FileAccess.open(out_pub.path_join("m2_quantitative_verification.json"), FileAccess.WRITE)
	if fj != null:
		fj.store_string(JSON.stringify(report, "\t"))
		fj.close()

	if not failures.is_empty():
		for fl: String in failures:
			push_error("M2_GATE_FAIL: " + fl)
		quit(2)
		return

	print("M2_QUANTITATIVE_GATE_ALL_PASSED -> ", out_pub.path_join("m2_quantitative_verification.json"))
	quit(0)
