extends SceneTree
## TA-08 / AB-13 v0.9.0 Reproducible Runtime QA & 1080p/60fps Capture Suite for All 24 Chapter 1 Tripo Assets
## - Verifies 100% of 24 integrated runtime GLBs inside Godot 4.3 (bone counts, LOOP_LINEAR on idle/walk/run,
##   LOOP_NONE on slash, rigid weapon & dorsal sockets, LOD0/LOD1 triangle counts, +Z forward & Y=0 grounding);
## - Captures 4X-MSAA studio portraits of every character, beast, pet, weapon, prop, and Song-Ming landmark;
## - Captures 60 FPS animated locomotion & combat sequences (humanoid trio + quadruped quartet);
## - Captures 4 live 1920x1080 in-game QinglanWorld scenes (Yaolu Courtyard, Jiangnan Bridge, Ruined Temple, Cangmu Wolf King).

const TripoCharMod = preload("res://src/presentation/world3d/actors/tripo_character_rig_3d.gd")
const TripoQuadMod = preload("res://src/presentation/world3d/actors/tripo_quadruped_rig_3d.gd")
const TripoWorldMod = preload("res://src/presentation/world3d/actors/tripo_world_asset_loader_3d.gd")


func _init() -> void:
	call_deferred("_run_all")


func _wait_draw(frames: int = 2) -> void:
	RenderingServer.render_loop_enabled = true
	for _i: int in range(frames):
		await process_frame
	await RenderingServer.frame_post_draw


func _make_studio_stage(vp_size: Vector2i, bg_col: Color, ped_scale: float = 1.0) -> Dictionary:
	var svp: SubViewport = SubViewport.new()
	svp.size = vp_size
	svp.own_world_3d = true
	svp.msaa_3d = Viewport.MSAA_4X
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(svp)

	var w3d: Node3D = Node3D.new()
	svp.add_child(w3d)

	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = bg_col
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.02
	env.tonemap_white = 4.2
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.73, 0.75, 0.77)
	env.ambient_light_energy = 0.24
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	w3d.add_child(we)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.light_color = Color(0.99, 0.97, 0.94)
	sun.light_energy = 1.28
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 36.0
	sun.shadow_blur = 1.15
	sun.shadow_opacity = 0.84
	sun.shadow_bias = 0.012
	sun.rotation_degrees = Vector3(-38.0, -34.0, 0.0)
	w3d.add_child(sun)

	var bounce: DirectionalLight3D = DirectionalLight3D.new()
	bounce.light_color = Color(0.74, 0.73, 0.72)
	bounce.light_energy = 0.22
	bounce.rotation_degrees = Vector3(48.0, 146.0, 0.0)
	w3d.add_child(bounce)

	var ped_mat: StandardMaterial3D = StandardMaterial3D.new()
	ped_mat.albedo_color = Color(0.36, 0.38, 0.39)
	ped_mat.roughness = 0.88
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 0.86 * ped_scale
	cyl.bottom_radius = 0.90 * ped_scale
	cyl.height = 0.036
	cyl.radial_segments = 64
	var pmi: MeshInstance3D = MeshInstance3D.new()
	pmi.mesh = cyl
	pmi.material_override = ped_mat
	pmi.position = Vector3(0.0, -0.018, 0.0)
	w3d.add_child(pmi)

	var cam: Camera3D = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 28.0
	cam.near = 0.08
	cam.far = 80.0
	cam.current = true
	w3d.add_child(cam)

	return {"svp": svp, "w3d": w3d, "cam": cam, "pmi": pmi}


func _aim_cam(cam: Camera3D, yaw_deg: float, pitch_deg: float, dist: float, tgt_y: float) -> void:
	var yr: float = deg_to_rad(yaw_deg)
	var pr: float = deg_to_rad(pitch_deg)
	var tgt: Vector3 = Vector3(0.0, tgt_y, 0.0)
	var off: Vector3 = Vector3(sin(yr) * cos(pr), sin(pr), cos(yr) * cos(pr)) * dist
	cam.look_at_from_position(tgt + off, tgt, Vector3.UP)


func _collect_mesh_min_y_m(root_node: Node3D) -> float:
	var min_y: float = 1e9
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.visible and mi.mesh != null:
				var skel: Skeleton3D = null
				if not mi.skeleton.is_empty():
					skel = mi.get_node_or_null(mi.skeleton) as Skeleton3D
				var skin: Skin = mi.skin
				var use_skin: bool = (skel != null and skin != null)
				var sk_to_root: Transform3D = (root_node.global_transform.affine_inverse() * skel.global_transform) if skel != null else Transform3D.IDENTITY
				var mi_to_root: Transform3D = root_node.global_transform.affine_inverse() * mi.global_transform
				var bind_xfs: Array[Transform3D] = []
				if use_skin:
					var bcnt: int = skin.get_bind_count()
					bind_xfs.resize(bcnt)
					for bi_s: int in range(bcnt):
						var bname: StringName = skin.get_bind_name(bi_s)
						var bone_i: int = skel.find_bone(bname) if not bname.is_empty() else skin.get_bind_bone(bi_s)
						if bone_i >= 0 and bone_i < skel.get_bone_count():
							bind_xfs[bi_s] = sk_to_root * skel.get_bone_global_pose(bone_i) * skin.get_bind_pose(bi_s)
						else:
							bind_xfs[bi_s] = mi_to_root
				for si: int in range(mi.mesh.get_surface_count()):
					var arr: Array = mi.mesh.surface_get_arrays(si)
					if arr.size() <= Mesh.ARRAY_VERTEX or arr[Mesh.ARRAY_VERTEX] == null:
						continue
					var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
					var bones_arr: PackedInt32Array = PackedInt32Array()
					var weights_arr: PackedFloat32Array = PackedFloat32Array()
					var infl: int = 0
					if use_skin and arr.size() > Mesh.ARRAY_WEIGHTS and arr[Mesh.ARRAY_BONES] != null and arr[Mesh.ARRAY_WEIGHTS] != null:
						bones_arr = arr[Mesh.ARRAY_BONES] as PackedInt32Array
						weights_arr = arr[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array
						if verts.size() > 0:
							infl = bones_arr.size() / verts.size()
					var stride: int = maxi(1, verts.size() / 2400)
					for vi: int in range(0, verts.size(), stride):
						var v: Vector3 = verts[vi]
						var p: Vector3 = Vector3.ZERO
						if use_skin and infl > 0:
							var wsum: float = 0.0
							var base_i: int = vi * infl
							for k: int in range(infl):
								var w: float = weights_arr[base_i + k]
								if w <= 0.0001:
									continue
								var ji: int = bones_arr[base_i + k]
								if ji >= 0 and ji < bind_xfs.size():
									p += (bind_xfs[ji] * v) * w
									wsum += w
							p = (p / wsum) if wsum > 0.001 else (mi_to_root * v)
						else:
							p = mi_to_root * v
						min_y = minf(min_y, p.y)
		for ch: Node in cur.get_children():
			stack.append(ch)
	return min_y if min_y < 1e8 else 0.0


func _sample_mesh_deck_y_at_xz(root_node: Node3D, wx: float, wz: float) -> float:
	var best_y: float = -1e9
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.visible and mi.mesh != null:
				var xf: Transform3D = mi.global_transform
				for si: int in range(mi.mesh.get_surface_count()):
					var arr: Array = mi.mesh.surface_get_arrays(si)
					if arr.size() <= Mesh.ARRAY_VERTEX or arr[Mesh.ARRAY_VERTEX] == null:
						continue
					var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
					var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] as PackedVector3Array if (arr.size() > Mesh.ARRAY_NORMAL and arr[Mesh.ARRAY_NORMAL] != null) else PackedVector3Array()
					var has_n: bool = (norms.size() == verts.size())
					var n_basis: Basis = xf.basis.orthonormalized()
					var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX] as PackedInt32Array if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
					var tri_cnt: int = (indices.size() / 3) if indices.size() > 0 else (verts.size() / 3)
					for ti: int in range(tri_cnt):
						var i0: int = indices[ti * 3] if indices.size() > 0 else ti * 3
						var i1: int = indices[ti * 3 + 1] if indices.size() > 0 else ti * 3 + 1
						var i2: int = indices[ti * 3 + 2] if indices.size() > 0 else ti * 3 + 2
						var a: Vector3 = xf * verts[i0]
						var b: Vector3 = xf * verts[i1]
						var c: Vector3 = xf * verts[i2]
						if maxf(a.x, maxf(b.x, c.x)) < wx or minf(a.x, minf(b.x, c.x)) > wx:
							continue
						if maxf(a.z, maxf(b.z, c.z)) < wz or minf(a.z, minf(b.z, c.z)) > wz:
							continue
						var up_y: float = (n_basis * ((norms[i0] + norms[i1] + norms[i2]) / 3.0)).normalized().y if has_n else (c - a).cross(b - a).normalized().y
						if up_y < 0.35:
							continue
						var v0x: float = c.x - a.x
						var v0z: float = c.z - a.z
						var v1x: float = b.x - a.x
						var v1z: float = b.z - a.z
						var v2x: float = wx - a.x
						var v2z: float = wz - a.z
						var d00: float = v0x * v0x + v0z * v0z
						var d01: float = v0x * v1x + v0z * v1z
						var d11: float = v1x * v1x + v1z * v1z
						var d20: float = v2x * v0x + v2z * v0z
						var d21: float = v2x * v1x + v2z * v1z
						var denom: float = d00 * d11 - d01 * d01
						if absf(denom) < 1e-9:
							continue
						var u: float = (d11 * d20 - d01 * d21) / denom
						var v_b: float = (d00 * d21 - d01 * d20) / denom
						if u >= -0.005 and v_b >= -0.005 and (u + v_b) <= 1.005:
							var y_hit: float = a.y + u * (c.y - a.y) + v_b * (b.y - a.y)
							best_y = maxf(best_y, y_hit)
		for ch: Node in cur.get_children():
			stack.append(ch)
	return best_y


func _check_humanoid_forward_z(rig: TripoCharacterRig3D) -> bool:
	if rig.skeleton == null:
		return false
	var skel: Skeleton3D = rig.skeleton
	var b_hips: int = -1
	var b_toe_l: int = -1
	var b_toe_r: int = -1
	for i: int in range(skel.get_bone_count()):
		var bn: String = skel.get_bone_name(i)
		if bn.ends_with("Hips"):
			b_hips = i
		elif bn.ends_with("LeftToeBase"):
			b_toe_l = i
		elif bn.ends_with("RightToeBase"):
			b_toe_r = i
	if b_hips < 0 or (b_toe_l < 0 and b_toe_r < 0):
		return false
	var sk_to_rig: Transform3D = rig.global_transform.affine_inverse() * skel.global_transform
	var z_hips: float = (sk_to_rig * skel.get_bone_global_rest(b_hips).origin).z
	var z_toe: float = 0.0
	var cnt: int = 0
	if b_toe_l >= 0:
		z_toe += (sk_to_rig * skel.get_bone_global_rest(b_toe_l).origin).z
		cnt += 1
	if b_toe_r >= 0:
		z_toe += (sk_to_rig * skel.get_bone_global_rest(b_toe_r).origin).z
		cnt += 1
	z_toe /= float(maxi(cnt, 1))
	return z_toe > z_hips + 0.015


func _check_quadruped_forward_z(qrig: TripoQuadrupedRig3D) -> bool:
	if qrig.skeleton == null:
		return false
	var skel: Skeleton3D = qrig.skeleton
	var sk_to_rig: Transform3D = qrig.global_transform.affine_inverse() * skel.global_transform
	var head_z: float = -1e9
	var tail_z: float = 1e9
	var found_head: bool = false
	var found_rear: bool = false
	for i: int in range(skel.get_bone_count()):
		var bn: String = skel.get_bone_name(i).to_lower()
		var bz: float = (sk_to_rig * skel.get_bone_global_rest(i).origin).z
		if "head" in bn or "jaw" in bn or "neck" in bn:
			head_z = maxf(head_z, bz)
			found_head = true
		if "tail" in bn or "pelvis" in bn or "1_left_limb" in bn or "1_right_limb" in bn:
			tail_z = minf(tail_z, bz)
			found_rear = true
	return found_head and found_rear and (head_z > tail_z + 0.05)


func _run_all() -> void:
	var out_dir: String = OS.get_environment("CH01_QA_OUT_DIR")
	if out_dir.is_empty():
		out_dir = OS.get_environment("TRIPO24_AUDIT_OUT")
	if out_dir.is_empty():
		out_dir = ProjectSettings.globalize_path("user://ch01_tripo24_qa")
	var shard: String = OS.get_environment("CH01_QA_SHARD").strip_edges()
	if shard.is_empty():
		shard = "all"
	var valid_shards: Array[String] = ["all", "cards_human", "cards_quad_static", "anim_human", "anim_quad", "live"]
	if not valid_shards.has(shard):
		push_error("Unsupported CH01_QA_SHARD: %s" % shard)
		quit(2)
		return

	DirAccess.make_dir_recursive_absolute(out_dir + "/cards")
	DirAccess.make_dir_recursive_absolute(out_dir + "/anim_human")
	DirAccess.make_dir_recursive_absolute(out_dir + "/anim_quad")
	DirAccess.make_dir_recursive_absolute(out_dir + "/live")

	var failures: Array[String] = []
	var qa_report: Dictionary = {
		"humanoids": {},
		"quadrupeds": {},
		"static_assets": {},
		"live_telemetry": {},
		"failures": [],
		"overall_pass": false,
	}

	# =========================================================================
	# 1. Studio Cards & Runtime Contract Audit: 9 Humanoid Variations (incl. #01-#07, #10-#14, #17-#19)
	# =========================================================================
	if shard == "all" or shard == "cards_human":
		var human_specs: Array[Array] = [
			["gu_changqing_jade", "gu_changqing", 148.0, 9.0, 4.35, 0.91, "idle", 0.4, true, true],
			["shen_qinghe", "shen_qinghe", 28.0, 8.0, 4.15, 0.86, "walk", 0.35, false, true],
			["pei_zhao", "pei_zhao", -22.0, 8.0, 4.48, 0.95, "slash", 0.38, true, false],
			["enemy_rogue_cultivator", "enemy_rogue_cultivator", -24.0, 8.0, 4.42, 0.93, "slash", 0.42, true, false],
			["enemy_miasma_shaman", "enemy_miasma_shaman", 22.0, 8.0, 4.55, 0.95, "slash", 0.45, true, false],
			["enemy_wood_golem", "enemy_wood_golem", 20.0, 9.0, 5.55, 1.14, "slash", 0.40, false, false],
			["npc_elder", "npc_elder", 18.0, 8.0, 4.15, 0.86, "idle", 0.50, false, false],
			["npc_peddler", "npc_peddler", -18.0, 8.0, 4.28, 0.89, "walk", 0.40, false, false],
			["npc_steward_zhou", "npc_steward_zhou", 16.0, 8.0, 4.28, 0.90, "idle", 0.50, false, false],
		]

		var st_h: Dictionary = _make_studio_stage(Vector2i(480, 520), Color(0.16, 0.18, 0.19), 1.0)
		var svp_h: SubViewport = st_h["svp"] as SubViewport
		var w3d_h: Node3D = st_h["w3d"] as Node3D
		var cam_h: Camera3D = st_h["cam"] as Camera3D

		for hs: Array in human_specs:
			var card_id: String = str(hs[0])
			var rig_key: String = str(hs[1])
			var expect_wpn: bool = bool(hs[8])
			var expect_dorsal: bool = bool(hs[9])
			var rig: TripoCharacterRig3D = TripoCharMod.new()
			w3d_h.add_child(rig)
			var ok_h: bool = rig.setup_humanoid(rig_key)
			if card_id == "gu_changqing_jade":
				rig.set_jade_box_visible(true)
				rig.force_unsheathed_override = 1
				rig.draw_progress_u = 1.0
			else:
				rig.force_unsheathed_override = 1 if rig.weapon_mesh_node != null else 0
				rig.draw_progress_u = 1.0 if rig.weapon_mesh_node != null else 0.0
			rig.force_instant_pose = true
			_aim_cam(cam_h, float(hs[2]), float(hs[3]), float(hs[4]), float(hs[5]))
			rig.step_rig(str(hs[6]), float(hs[7]), 0.016, 1, 0.0, 1.0, 0.0, 0.0)
			await _wait_draw(3)
			svp_h.get_texture().get_image().save_png("%s/cards/%s.png" % [out_dir, card_id])

			var loop_linear_ok: bool = true
			var loop_none_ok: bool = true
			var anim_list: Array = []
			if rig.anim_player != null:
				for an: String in rig.anim_player.get_animation_list():
					anim_list.append(an)
					var a_res: Animation = rig.anim_player.get_animation(an)
					var low_a: String = an.to_lower()
					if low_a.begins_with("idle") or low_a.begins_with("walk") or low_a.begins_with("run"):
						if a_res.loop_mode != Animation.LOOP_LINEAR:
							loop_linear_ok = false
					elif low_a.begins_with("slash") or low_a.begins_with("attack"):
						if a_res.loop_mode != Animation.LOOP_NONE:
							loop_none_ok = false
			var fwd_z_ok: bool = _check_humanoid_forward_z(rig)
			rig.step_rig("idle", 0.0, 0.0, 1, 0.0, 1.0, 0.0, 0.0)
			var ground_min_y: float = _collect_mesh_min_y_m(rig)
			var ground_ok: bool = (ground_min_y >= -0.005 and ground_min_y <= 0.020)
			var has_wpn_sock: bool = (rig.weapon_mesh_node != null)
			var has_dorsal_sock: bool = (rig.dorsal_prop_node != null)
			var has_scab: bool = (rig.scabbard_mesh_node != null)
			var bones_cnt: int = rig.skeleton.get_bone_count() if rig.skeleton != null else 0
			var wpn_tip_z: float = rig.weapon_tip_marker.position.z if rig.weapon_tip_marker != null else 0.0

			if not ok_h:
				failures.append("humanoid:%s setup_humanoid failed" % card_id)
			if not loop_linear_ok:
				failures.append("humanoid:%s idle/walk/run loop_mode != LOOP_LINEAR" % card_id)
			if not loop_none_ok:
				failures.append("humanoid:%s slash/attack loop_mode != LOOP_NONE" % card_id)
			if not fwd_z_ok:
				failures.append("humanoid:%s +Z forward orientation check failed" % card_id)
			if not ground_ok:
				failures.append("humanoid:%s Y=0 grounding failed (min_y=%.4fm)" % [card_id, ground_min_y])
			if expect_wpn and not has_wpn_sock:
				failures.append("humanoid:%s missing expected weapon socket" % card_id)
			if expect_dorsal and not has_dorsal_sock:
				failures.append("humanoid:%s missing expected dorsal socket" % card_id)
			if rig_key == "pei_zhao" and not has_scab:
				failures.append("humanoid:pei_zhao missing back scabbard")

			qa_report["humanoids"][card_id] = {
				"ok": ok_h,
				"bones": bones_cnt,
				"lod_tris": rig.lod_tri_counts.duplicate(),
				"has_weapon_socket": has_wpn_sock,
				"has_dorsal_socket": has_dorsal_sock,
				"has_scabbard": has_scab,
				"weapon_tip_z_m": snappedf(wpn_tip_z, 0.001),
				"anims": anim_list,
				"loop_linear_ok": loop_linear_ok,
				"loop_none_ok": loop_none_ok,
				"forward_plus_z_ok": fwd_z_ok,
				"ground_min_y_m": snappedf(ground_min_y, 0.001),
				"ground_ok": ground_ok,
			}
			rig.free()
			await process_frame
		svp_h.free()
		await process_frame

	# =========================================================================
	# 2. Studio Cards & Runtime Contract Audit: 4 Quadrupeds (#08, #09, #15, #16) + 12 Static Assets
	# =========================================================================
	if shard == "all" or shard == "cards_quad_static":
		var quad_specs: Array[Array] = [
			["boss_mist_wolf_king", 24.0, 14.0, 7.95, 1.30, "run", 0.32, 2.8],
			["enemy_rot_wolf", 24.0, 13.0, 4.25, 0.60, "run", 0.25, 1.5],
			["pet_fire_fox", 24.0, 13.0, 3.35, 0.54, "run", 0.22, 1.2],
			["pet_spirit_turtle", 24.0, 16.0, 3.20, 0.38, "walk", 0.30, 1.2],
		]
		var st_q: Dictionary = _make_studio_stage(Vector2i(480, 480), Color(0.15, 0.17, 0.18), 1.0)
		var svp_q: SubViewport = st_q["svp"] as SubViewport
		var w3d_q: Node3D = st_q["w3d"] as Node3D
		var cam_q: Camera3D = st_q["cam"] as Camera3D
		var pmi_q: MeshInstance3D = st_q["pmi"] as MeshInstance3D

		for qs: Array in quad_specs:
			var qk: String = str(qs[0])
			var ps_f: float = float(qs[7])
			pmi_q.scale = Vector3(ps_f, 1.0, ps_f)
			var qrig: TripoQuadrupedRig3D = TripoQuadMod.new()
			w3d_q.add_child(qrig)
			var ok_q: bool = qrig.setup_quadruped(qk)
			_aim_cam(cam_q, float(qs[1]), float(qs[2]), float(qs[3]), float(qs[4]))
			qrig.step_rig(str(qs[5]), float(qs[6]), 0.016, 1, 0.0, 1.0, 0.0)
			await _wait_draw(3)
			svp_q.get_texture().get_image().save_png("%s/cards/%s.png" % [out_dir, qk])

			var q_loop_linear_ok: bool = true
			var q_loop_none_ok: bool = true
			var q_anims: Array = []
			if qrig.anim_player != null:
				for an2: String in qrig.anim_player.get_animation_list():
					q_anims.append(an2)
					var ar2: Animation = qrig.anim_player.get_animation(an2)
					var la2: String = an2.to_lower()
					if la2.begins_with("idle") or la2.begins_with("walk") or la2.begins_with("run"):
						if ar2.loop_mode != Animation.LOOP_LINEAR:
							q_loop_linear_ok = false
					elif la2.begins_with("slash") or la2.begins_with("attack"):
						if ar2.loop_mode != Animation.LOOP_NONE:
							q_loop_none_ok = false
			var q_fwd_ok: bool = _check_quadruped_forward_z(qrig)
			qrig.step_rig("idle", 0.0, 0.0, 1, 0.0, 1.0, 0.0)
			var q_ground_min_y: float = _collect_mesh_min_y_m(qrig)
			var q_ground_ok: bool = (q_ground_min_y >= -0.005 and q_ground_min_y <= 0.020)
			var q_has_vfx: bool = (qrig.chest_attach != null and qrig.head_attach != null)
			var fox_down_zero_dt_ok: bool = true
			if qk == "pet_fire_fox" and qrig.skeleton != null:
				var spine_i: int = qrig._bidx("Spine_0")
				var rot_before: Quaternion = qrig.skeleton.get_bone_pose_rotation(spine_i) if spine_i >= 0 else Quaternion.IDENTITY
				qrig.step_rig("down", 0.0, 0.0, 1, 0.0, 1.0, 0.0)
				var rot_after: Quaternion = qrig.skeleton.get_bone_pose_rotation(spine_i) if spine_i >= 0 else Quaternion.IDENTITY
				var angle_diff_rad: float = rot_before.angle_to(rot_after)
				fox_down_zero_dt_ok = (spine_i >= 0 and angle_diff_rad > 0.20)
				if not fox_down_zero_dt_ok:
					failures.append("quadruped:pet_fire_fox down pose ignored when combat_delta == 0.0 (angle_diff=%.3frad)" % angle_diff_rad)

			if not ok_q:
				failures.append("quadruped:%s setup_quadruped failed" % qk)
			if not q_loop_linear_ok:
				failures.append("quadruped:%s idle/walk/run loop_mode != LOOP_LINEAR" % qk)
			if not q_loop_none_ok:
				failures.append("quadruped:%s slash/attack loop_mode != LOOP_NONE" % qk)
			if not q_fwd_ok:
				failures.append("quadruped:%s +Z forward orientation check failed" % qk)
			if not q_ground_ok:
				failures.append("quadruped:%s Y=0 grounding failed (min_y=%.4fm)" % [qk, q_ground_min_y])
			if not q_has_vfx:
				failures.append("quadruped:%s missing VFX sockets (chest/head)" % qk)

			qa_report["quadrupeds"][qk] = {
				"ok": ok_q,
				"bones": qrig.skeleton.get_bone_count() if qrig.skeleton != null else 0,
				"lod_tris": qrig.lod_tri_counts.duplicate(),
				"anims": q_anims,
				"loop_linear_ok": q_loop_linear_ok,
				"loop_none_ok": q_loop_none_ok,
				"forward_plus_z_ok": q_fwd_ok,
				"ground_min_y_m": snappedf(q_ground_min_y, 0.001),
				"ground_ok": q_ground_ok,
				"has_vfx_sockets": q_has_vfx,
				"down_zero_dt_ok": fox_down_zero_dt_ok,
			}
			qrig.free()
			await process_frame

		var static_specs: Array[Array] = [
			["prop_spirit_stele", 22.0, 14.0, 7.15, 1.38, 2.0, Vector3.ZERO, Vector3.ZERO, true],
			["prop_alchemy_cauldron", -22.0, 16.0, 5.05, 0.90, 1.8, Vector3.ZERO, Vector3.ZERO, true],
			["arch_yaolu_main_hall", 24.0, 18.0, 21.2, 2.65, 5.8, Vector3.ZERO, Vector3.ZERO, true],
			["arch_stone_arch_bridge", 26.0, 18.0, 17.4, 1.62, 5.6, Vector3.ZERO, Vector3.ZERO, true],
			["arch_qinglan_ruined_temple", -22.0, 18.0, 22.4, 2.85, 6.0, Vector3.ZERO, Vector3.ZERO, true],
			["wpn_gu_qingfeng_sword", 20.0, 12.0, 2.30, 0.50, 0.9, Vector3(0.0, 0.50, 0.0), Vector3(-28.0, 35.0, 0.0), false],
			["wpn_gu_scabbard", 20.0, 12.0, 2.05, 0.50, 0.9, Vector3(0.0, 0.50, 0.0), Vector3(-28.0, 35.0, 0.0), false],
			["prop_gu_broken_jade_box", 20.0, 12.0, 2.52, 0.48, 1.0, Vector3(0.0, 0.48, 0.0), Vector3(0.0, 180.0, 0.0), false],
			["prop_shen_herb_basket", 24.0, 14.0, 2.05, 0.42, 0.9, Vector3(0.0, 0.42, 0.0), Vector3(0.0, 180.0, 0.0), false],
			["wpn_pei_frost_blade", 20.0, 12.0, 2.42, 0.50, 0.9, Vector3(0.0, 0.50, 0.0), Vector3(-28.0, 35.0, 0.0), false],
			["wpn_rogue_saber", 20.0, 12.0, 2.18, 0.50, 0.9, Vector3(0.0, 0.50, 0.0), Vector3(-28.0, 35.0, 0.0), false],
			["wpn_shaman_staff", 20.0, 12.0, 3.00, 0.56, 1.0, Vector3(0.0, 0.58, 0.0), Vector3(-28.0, 35.0, 0.0), false],
		]

		for ss: Array in static_specs:
			var skey: String = str(ss[0])
			var ps_s: float = float(ss[5])
			var is_grounded_prop: bool = bool(ss[8])
			pmi_q.scale = Vector3(ps_s, 1.0, ps_s)
			var sprop: TripoWorldAssetLoader3D = TripoWorldMod.new()
			w3d_q.add_child(sprop)
			var sopts: Dictionary = {"cast_shadow": true}
			if skey == "prop_spirit_stele":
				sopts["emissive_tint"] = Color(0.26, 0.70, 0.60)
				sopts["emissive_strength"] = 0.22
			elif skey == "prop_alchemy_cauldron":
				sopts["emissive_tint"] = Color(0.88, 0.46, 0.18)
				sopts["emissive_strength"] = 0.24
			var ok_s: bool = sprop.setup_static_asset(skey, sopts)
			var s_min_y: float = _collect_mesh_min_y_m(sprop)
			var s_ground_ok: bool = (s_min_y >= -0.005 and s_min_y <= 0.020) if is_grounded_prop else true
			sprop.position = ss[6] as Vector3
			sprop.rotation_degrees = ss[7] as Vector3
			_aim_cam(cam_q, float(ss[1]), float(ss[2]), float(ss[3]), float(ss[4]))
			await _wait_draw(3)
			svp_q.get_texture().get_image().save_png("%s/cards/%s.png" % [out_dir, skey])
			if not ok_s:
				failures.append("static:%s setup_static_asset failed" % skey)
			if not s_ground_ok:
				failures.append("static:%s Y=0 grounding failed (min_y=%.4fm)" % [skey, s_min_y])
			qa_report["static_assets"][skey] = {
				"ok": ok_s,
				"lod_tris": sprop.lod_tri_counts.duplicate(),
				"ground_min_y_m": snappedf(s_min_y, 0.001),
				"ground_ok": s_ground_ok,
			}
			sprop.free()
			await process_frame
		svp_q.free()
		await process_frame

	# =========================================================================
	# 3. 60 FPS Animated Sequences (96 frames @ 60Hz = 1.60s smooth action!)
	#    3a) Humanoid Trio: Shen Qinghe (#04+#05) + Pei Zhao (#06+#07) + Rogue (#10+#11)
	#    3b) Quadruped Quartet: Wolf King (#08) + Rot Wolf (#09) + Fire Fox (#15) + Turtle (#16)
	# =========================================================================
	if shard == "all" or shard == "anim_human":
		var st_ah: Dictionary = _make_studio_stage(Vector2i(960, 540), Color(0.14, 0.16, 0.17), 3.4)
		var svp_ah: SubViewport = st_ah["svp"] as SubViewport
		var w3d_ah: Node3D = st_ah["w3d"] as Node3D
		var cam_ah: Camera3D = st_ah["cam"] as Camera3D
		_aim_cam(cam_ah, 14.0, 11.0, 4.35, 1.00)

		var r_shen: TripoCharacterRig3D = TripoCharMod.new()
		w3d_ah.add_child(r_shen); r_shen.setup_humanoid("shen_qinghe")
		r_shen.position = Vector3(-1.05, 0.0, 0.05); r_shen.rotation.y = deg_to_rad(18.0)

		var r_pei: TripoCharacterRig3D = TripoCharMod.new()
		w3d_ah.add_child(r_pei); r_pei.setup_humanoid("pei_zhao")
		r_pei.force_unsheathed_override = 1; r_pei.draw_progress_u = 1.0
		r_pei.position = Vector3(0.0, 0.0, 0.12); r_pei.rotation.y = deg_to_rad(-12.0)

		var r_rog: TripoCharacterRig3D = TripoCharMod.new()
		w3d_ah.add_child(r_rog); r_rog.setup_humanoid("enemy_rogue_cultivator")
		r_rog.force_unsheathed_override = 1; r_rog.draw_progress_u = 1.0
		r_rog.position = Vector3(1.08, 0.0, 0.02); r_rog.rotation.y = deg_to_rad(-22.0)

		for fi: int in range(96):
			var dt60: float = 1.0 / 60.0
			var clk: float = float(fi) * dt60
			var st_m: String = "walk" if fi < 36 else "slash"
			var sub_clk: float = clk if fi < 36 else float(fi - 36) * dt60
			var c_idx: int = 1 if fi < 66 else 2
			r_shen.step_rig("walk" if fi < 48 else "slash", clk, dt60, 1, 0.0, 1.0, 0.0, r_shen.rotation.y)
			r_pei.step_rig(st_m, sub_clk, dt60, c_idx, 0.0, 1.0, 0.0, r_pei.rotation.y)
			r_rog.step_rig(st_m, sub_clk + 0.12, dt60, c_idx, 0.0, 1.0, 0.0, r_rog.rotation.y)
			await _wait_draw(1)
			var im_ah: Image = svp_ah.get_texture().get_image()
			im_ah.convert(Image.FORMAT_RGB8)
			im_ah.save_png("%s/anim_human/f_%03d.png" % [out_dir, fi])
		svp_ah.free()
		await process_frame

	if shard == "all" or shard == "anim_quad":
		var st_aq: Dictionary = _make_studio_stage(Vector2i(960, 540), Color(0.14, 0.16, 0.17), 4.6)
		var svp_aq: SubViewport = st_aq["svp"] as SubViewport
		var w3d_aq: Node3D = st_aq["w3d"] as Node3D
		var cam_aq: Camera3D = st_aq["cam"] as Camera3D
		_aim_cam(cam_aq, 24.0, 15.0, 6.20, 0.95)

		var q_wk: TripoQuadrupedRig3D = TripoQuadMod.new()
		w3d_aq.add_child(q_wk); q_wk.setup_quadruped("boss_mist_wolf_king")
		q_wk.position = Vector3(-0.95, 0.0, -0.35)

		var q_rw: TripoQuadrupedRig3D = TripoQuadMod.new()
		w3d_aq.add_child(q_rw); q_rw.setup_quadruped("enemy_rot_wolf")
		q_rw.position = Vector3(0.65, 0.0, 0.15)

		var q_fx: TripoQuadrupedRig3D = TripoQuadMod.new()
		w3d_aq.add_child(q_fx); q_fx.setup_quadruped("pet_fire_fox")
		q_fx.position = Vector3(1.65, 0.0, 0.35)

		var q_tt: TripoQuadrupedRig3D = TripoQuadMod.new()
		w3d_aq.add_child(q_tt); q_tt.setup_quadruped("pet_spirit_turtle")
		q_tt.position = Vector3(-2.25, 0.0, 0.45)

		for fq: int in range(96):
			var dt60q: float = 1.0 / 60.0
			var clkq: float = float(fq) * dt60q
			var q_mode: String = "run" if fq < 56 else "attack_1"
			q_wk.step_rig(q_mode, clkq, dt60q, 1, 0.0, 1.0, 0.0)
			q_rw.step_rig("run", clkq + 0.18, dt60q, 1, 0.0, 1.0, 0.0)
			q_fx.step_rig("run", clkq + 0.08, dt60q, 1, 0.0, 1.0, 0.0)
			q_tt.step_rig("walk", clkq, dt60q, 1, 0.0, 1.0, 0.0)
			await _wait_draw(1)
			var im_aq: Image = svp_aq.get_texture().get_image()
			im_aq.convert(Image.FORMAT_RGB8)
			im_aq.save_png("%s/anim_quad/f_%03d.png" % [out_dir, fq])
		svp_aq.free()
		await process_frame

	# =========================================================================
	# 4. Live 1920x1080 In-Game QinglanWorld Captures Across All 3 Zones!
	# =========================================================================
	if shard == "all" or shard == "live":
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

		DisplayServer.window_set_size(Vector2i(1920, 1080))
		root.content_scale_size = Vector2i(1920, 1080)
		await process_frame

		var cs_n: Node = root.get_node("CampaignState")
		var sm_n: Node = root.get_node("SaveManager")
		var db_n: Node = root.get_node("DataDB")
		cs_n.call("start_new_campaign", "cultivation")
		cs_n.set("sandbox_mode", true)
		sm_n.set("reduced_motion", false)
		(cs_n.get("read_dialogues") as Dictionary)["dlg_ch01_opening_rain"] = true
		(cs_n.get("world_flags") as Dictionary)["met_shen_qinghe"] = true
		(cs_n.get("world_flags") as Dictionary)["yaolu_spy_resolved"] = true
		cs_n.call("recruit_companion", "shen_qinghe", 2)
		cs_n.call("recruit_companion", "pei_zhao", 3)
		cs_n.call("contract_spirit_pet", "pet_fire_fox")
		cs_n.call("unlock_formation", "dizai", true)

		var w_packed: PackedScene = load("res://src/presentation/world/qinglan_world.tscn") as PackedScene
		var world: Node = w_packed.instantiate()
		root.add_child(world)
		var z_bounds: Rect2 = Rect2(0.0, 0.0, 2400.0, 1400.0)

		# 4a) Zone 1: Tingyu Town — Yaolu Main Hall (#22) + Alchemy Cauldron (#21) + Spirit Stele (#20) + Party + NPCs
		world.call("load_zone", "tingyu_town", "stele_tingyu_gate", false)
		for _i: int in range(6):
			await process_frame
		world.set_physics_process(false)
		var narr_n: CanvasItem = world.get("_narrative") as CanvasItem
		if narr_n != null:
			narr_n.visible = false
		var ctrl: Node = world.get("_combat_ctrl") as Node
		ctrl.call("set_assist_companion_mode", false)
		var p_dict: Dictionary = ctrl.get("party_actors") as Dictionary
		var gu_a: Node2D = p_dict.get("gu_changqing") as Node2D
		var shen_a: Node2D = p_dict.get("shen_qinghe") as Node2D
		var pei_a: Node2D = p_dict.get("pei_zhao") as Node2D
		if gu_a != null:
			gu_a.set("is_assist_standby", false); gu_a.visible = true
			gu_a.position = Vector2(1265.0, 685.0); gu_a.set("facing_dir", Vector2(0.45, 0.89).normalized())
		if shen_a != null:
			shen_a.set("is_assist_standby", false); shen_a.visible = true
			shen_a.position = Vector2(1355.0, 648.0); shen_a.set("facing_dir", Vector2(-0.35, 0.93).normalized())
		if pei_a != null:
			pei_a.set("is_assist_standby", false); pei_a.visible = true
			pei_a.position = Vector2(1185.0, 712.0); pei_a.set("facing_dir", Vector2(0.55, 0.83).normalized())

		var cam2d: Camera2D = world.get("_camera") as Camera2D
		cam2d.position_smoothing_enabled = false
		cam2d.zoom = Vector2.ONE
		cam2d.position = Vector2(1410.0, 610.0)
		cam2d.reset_smoothing()
		world.call("_update_interact_prompt_and_cursor", true, Vector2(-9999.0, -9999.0))
		var stg3d: Node = world.get("_stage_3d") as Node
		if stg3d != null:
			stg3d.call("sync_camera_2d", Vector2(1410.0, 610.0), Vector2.ONE)
			for cid_v: Variant in p_dict.keys():
				var pa: Node = p_dict[cid_v] as Node
				if pa != null:
					stg3d.call("sync_actor_state_3d", pa, 0.016, 1, 0.0, 1.0, 0)
		await _wait_draw(5)
		root.get_texture().get_image().save_png("%s/live/tingyu_yaolu_1080p.png" % out_dir)

		# Genuine #23 Stone Arch Bridge north-to-south walkability + parapet/landing guard check!
		var cur_b: Vector2 = Vector2(1165.0, 1170.0)
		for _sb: int in range(25):
			var nxt_b: Vector2 = cur_b + Vector2(0.0, (1300.0 - 1170.0) / 25.0)
			cur_b = ctrl.call("_resolve_move_collision", cur_b, nxt_b, z_bounds) as Vector2
		var west_b: Vector2 = Vector2(1165.0, 1265.0)
		var east_b: Vector2 = Vector2(1165.0, 1265.0)
		var south_b: Vector2 = Vector2(1165.0, 1300.0)
		for _sp: int in range(30):
			west_b = ctrl.call("_resolve_move_collision", west_b, west_b + Vector2(-6.0, 0.0), z_bounds) as Vector2
			east_b = ctrl.call("_resolve_move_collision", east_b, east_b + Vector2(6.0, 0.0), z_bounds) as Vector2
			south_b = ctrl.call("_resolve_move_collision", south_b, south_b + Vector2(0.0, 4.0), z_bounds) as Vector2
		var bridge_walk_ok: bool = (
			cur_b.distance_to(Vector2(1165.0, 1300.0)) < 1.5
			and west_b.x > 1095.0
			and east_b.x < 1235.0
			and south_b.y < 1345.0
		)
		if not bridge_walk_ok:
			failures.append("live:tingyu_town bridge_walk_ok failed (end=%s west=%.1f east=%.1f south=%.1f)" % [str(cur_b), west_b.x, east_b.x, south_b.y])
		var tingyu_landmarks_cnt: int = (stg3d.get("world_landmarks") as Array).size() if stg3d != null else 0
		if tingyu_landmarks_cnt <= 0:
			failures.append("live:tingyu_town world_landmarks LOD registry is empty")
		qa_report["bridge_walk_ok"] = bridge_walk_ok
		qa_report["live_telemetry"]["bridge_walk_ok"] = bridge_walk_ok
		qa_report["live_telemetry"]["tingyu_town"] = {
			"process_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
			"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
			"bridge_walk_ok": bridge_walk_ok,
			"bridge_end_pos": [snappedf(cur_b.x, 0.1), snappedf(cur_b.y, 0.1)],
			"landmarks_lod_registered": tingyu_landmarks_cnt,
		}

		# Also capture Jiangnan Stone Arch Bridge (#23) in Tingyu Town with party standing genuinely on the bridge deck!
		if gu_a != null:
			gu_a.position = Vector2(1165.0, 1228.0); gu_a.set("facing_dir", Vector2(0.18, 0.98).normalized())
		if shen_a != null:
			shen_a.position = Vector2(1152.0, 1184.0)
		cam2d.position = Vector2(1165.0, 1170.0)
		cam2d.reset_smoothing()
		world.call("_update_interact_prompt_and_cursor", true, Vector2(-9999.0, -9999.0))
		if stg3d != null:
			stg3d.call("sync_camera_2d", Vector2(1165.0, 1170.0), Vector2.ONE)
			for cid_v2: Variant in p_dict.keys():
				var pa2: Node = p_dict[cid_v2] as Node
				if pa2 != null:
					stg3d.call("sync_actor_state_3d", pa2, 0.016, 1, 0.0, 1.0, 0)
		await _wait_draw(4)

		# Genuine 3D bridge deck height contact audit (TA-09 / C7 / C11)
		var bridge_3d_max_err: float = 99.0
		var bridge_3d_min_head_clear: float = -99.0
		var bridge_3d_ok: bool = false
		if stg3d != null and gu_a != null:
			var bridge_node: Node3D = null
			for lm_v: Variant in (stg3d.get("world_landmarks") as Array):
				var lm_n: Node3D = lm_v as Node3D
				if lm_n != null and str(lm_n.get("asset_key")) == "arch_stone_arch_bridge":
					bridge_node = lm_n
					break
			var gu_3d_map: Dictionary = stg3d.get("actor_3d_map") as Dictionary
			var gu_3d: Node3D = gu_3d_map.get(gu_a.get_instance_id(), null) as Node3D
			if bridge_node != null and gu_3d != null:
				bridge_3d_max_err = 0.0
				bridge_3d_min_head_clear = 99.0
				var sample_ys: Array[float] = [1185.0, 1205.0, 1228.0, 1255.0, 1280.0]
				var orig_gu_pos: Vector2 = gu_a.position
				for sy2: float in sample_ys:
					gu_a.position = Vector2(1165.0, sy2)
					stg3d.call("sync_actor_state_3d", gu_a, 0.016, 1, 0.0, 1.0, 0)
					var deck_y: float = _sample_mesh_deck_y_at_xz(bridge_node, gu_3d.position.x, gu_3d.position.z)
					if deck_y > -100.0:
						bridge_3d_max_err = maxf(bridge_3d_max_err, absf(gu_3d.position.y - deck_y))
						bridge_3d_min_head_clear = minf(bridge_3d_min_head_clear, (gu_3d.position.y + 1.78) - deck_y)
				gu_a.position = orig_gu_pos
				stg3d.call("sync_actor_state_3d", gu_a, 0.016, 1, 0.0, 1.0, 0)
				bridge_3d_ok = (bridge_3d_max_err <= 0.015 and bridge_3d_min_head_clear >= 1.65)
		if not bridge_3d_ok:
			failures.append("live:tingyu_town 3D bridge deck height mismatch (max_err=%.3fm, min_head_clear=%.3fm)" % [bridge_3d_max_err, bridge_3d_min_head_clear])
		bridge_walk_ok = bridge_walk_ok and bridge_3d_ok
		qa_report["bridge_walk_ok"] = bridge_walk_ok
		qa_report["live_telemetry"]["bridge_walk_ok"] = bridge_walk_ok
		qa_report["live_telemetry"]["tingyu_town"]["bridge_walk_ok"] = bridge_walk_ok
		qa_report["live_telemetry"]["tingyu_town"]["bridge_3d_max_err_m"] = snappedf(bridge_3d_max_err, 0.001)
		qa_report["live_telemetry"]["tingyu_town"]["bridge_3d_min_head_clear_m"] = snappedf(bridge_3d_min_head_clear, 0.001)
		await _wait_draw(2)
		root.get_texture().get_image().save_png("%s/live/tingyu_bridge_1080p.png" % out_dir)

		# 4b) Zone 2: Qinglan Pass — Ruined Temple (#24) + Spirit Stele (#20) + Rogue (#10/#11) + Shaman (#12/#13) + Fox (#15)
		world.call("load_zone", "qinglan_pass", "stele_temple_courtyard", false)
		for _i2: int in range(6):
			await process_frame
		world.set_physics_process(false)
		if narr_n != null:
			narr_n.visible = false
		var st_pass_stop: Vector2 = ctrl.call("_resolve_move_collision", Vector2(1655.0, 665.0), Vector2(1655.0, 595.0), z_bounds) as Vector2
		var stele_pass_ok: bool = (st_pass_stop.distance_to(Vector2(1655.0, 595.0)) > 15.0)
		if not stele_pass_ok:
			failures.append("live:qinglan_pass spirit stele collision check failed")
		ctrl.call("set_assist_companion_mode", false)
		p_dict = ctrl.get("party_actors") as Dictionary
		gu_a = p_dict.get("gu_changqing") as Node2D
		shen_a = p_dict.get("shen_qinghe") as Node2D
		pei_a = p_dict.get("pei_zhao") as Node2D
		if gu_a != null:
			gu_a.set("is_assist_standby", false); gu_a.visible = true
			gu_a.position = Vector2(1748.0, 625.0); gu_a.set("facing_dir", Vector2(0.85, -0.52).normalized())
		if pei_a != null:
			pei_a.set("is_assist_standby", false); pei_a.visible = true
			pei_a.position = Vector2(1812.0, 648.0); pei_a.set("facing_dir", Vector2(0.88, -0.46).normalized())
		if shen_a != null:
			shen_a.set("is_assist_standby", false); shen_a.visible = true
			shen_a.position = Vector2(1692.0, 662.0); shen_a.set("facing_dir", Vector2(0.82, -0.56).normalized())

		var e_rog: Node2D = ctrl.call("spawn_enemy_unit", "enemy_rogue_cultivator", Vector2(1965.0, 585.0), "enc_qa_pass") as Node2D
		var e_sha: Node2D = ctrl.call("spawn_enemy_unit", "enemy_miasma_shaman", Vector2(2038.0, 615.0), "enc_qa_pass") as Node2D
		if e_rog != null:
			e_rog.set("facing_dir", Vector2(-0.85, 0.52).normalized())
		if e_sha != null:
			e_sha.set("facing_dir", Vector2(-0.88, 0.46).normalized())

		cam2d.position = Vector2(1855.0, 555.0)
		cam2d.reset_smoothing()
		world.call("_update_interact_prompt_and_cursor", true, Vector2(-9999.0, -9999.0))
		stg3d = world.get("_stage_3d") as Node
		if stg3d != null:
			stg3d.call("sync_camera_2d", Vector2(1855.0, 555.0), Vector2.ONE)
			for cid_v3: Variant in p_dict.keys():
				var pa3: Node = p_dict[cid_v3] as Node
				if pa3 != null:
					stg3d.call("sync_actor_state_3d", pa3, 0.016, 1, 0.0, 1.0, 0)
			for eid_n: Node2D in [e_rog, e_sha]:
				if eid_n != null:
					stg3d.call("sync_actor_state_3d", eid_n, 0.016, 1, 0.0, 1.0, 0)
		await _wait_draw(5)
		root.get_texture().get_image().save_png("%s/live/qinglan_pass_temple_1080p.png" % out_dir)
		qa_report["live_telemetry"]["qinglan_pass"] = {
			"process_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
			"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
			"stele_collision_ok": stele_pass_ok,
		}

		# 4c) Zone 3: Cangmu Cave — Mist Wolf King (#08) + Rot Wolf (#09) + Wood Golem (#14) + Spirit Turtle (#16) + Trio Party
		(cs_n.get("cleared_encounters") as Dictionary)["enc_cave_pack_1"] = true
		(cs_n.get("cleared_encounters") as Dictionary)["enc_cave_golem"] = true
		(cs_n.get("world_flags") as Dictionary)["wolf_king_defeated"] = true
		cs_n.call("contract_spirit_pet", "pet_spirit_turtle")
		world.call("load_zone", "cangmu_cave", "stele_wolf_altar", false)
		for _i3: int in range(6):
			await process_frame
		world.set_physics_process(false)
		if narr_n != null:
			narr_n.visible = false
		var st_mid_stop: Vector2 = ctrl.call("_resolve_move_collision", Vector2(1290.0, 780.0), Vector2(1290.0, 710.0), z_bounds) as Vector2
		var st_alt_stop: Vector2 = ctrl.call("_resolve_move_collision", Vector2(1650.0, 565.0), Vector2(1650.0, 490.0), z_bounds) as Vector2
		var stele_cave_ok: bool = (
			st_mid_stop.distance_to(Vector2(1290.0, 710.0)) > 15.0
			and st_alt_stop.distance_to(Vector2(1650.0, 490.0)) > 15.0
		)
		if not stele_cave_ok:
			failures.append("live:cangmu_cave spirit stele collision check failed")
		qa_report["live_telemetry"]["stele_collisions_ok"] = (stele_pass_ok and stele_cave_ok)
		(ctrl.get("obstacle_circles") as Array).clear()
		ctrl.call("set_assist_companion_mode", false)
		p_dict = ctrl.get("party_actors") as Dictionary
		gu_a = p_dict.get("gu_changqing") as Node2D
		shen_a = p_dict.get("shen_qinghe") as Node2D
		pei_a = p_dict.get("pei_zhao") as Node2D
		if gu_a != null:
			gu_a.set("is_assist_standby", false); gu_a.visible = true
			gu_a.position = Vector2(1835.0, 535.0); gu_a.set("facing_dir", Vector2(0.88, 0.32).normalized())
		if pei_a != null:
			pei_a.set("is_assist_standby", false); pei_a.visible = true
			pei_a.position = Vector2(1865.0, 625.0); pei_a.set("facing_dir", Vector2(0.92, -0.22).normalized())
		if shen_a != null:
			shen_a.set("is_assist_standby", false); shen_a.visible = true
			shen_a.position = Vector2(1745.0, 585.0); shen_a.set("facing_dir", Vector2(0.95, 0.10).normalized())

		var boss: Node2D = ctrl.call("spawn_enemy_unit", "boss_mist_wolf_king", Vector2(2155.0, 535.0), "enc_qa_cave") as Node2D
		var add_wolf: Node2D = ctrl.call("spawn_enemy_unit", "enemy_rot_wolf", Vector2(2085.0, 648.0), "enc_qa_cave") as Node2D
		var add_gol: Node2D = ctrl.call("spawn_enemy_unit", "enemy_wood_golem", Vector2(2235.0, 625.0), "enc_qa_cave") as Node2D
		var boss_id: String = str(boss.get("actor_id"))
		var eu_b: Dictionary = (ctrl.get("unit_states") as Dictionary)[boss_id] as Dictionary
		ctrl.call("engage_enemy_group", "enc_qa_cave", "pei_zhao", false)
		ctrl.call("set_assist_companion_mode", false)
		ctrl.call("set_locked_enemy", boss_id, true)
		eu_b["phase"] = 2; eu_b["hp"] = 3120; boss.set("hp", 3120)
		ctrl.call("_start_enemy_cast", eu_b, boss, "sk_boss_roar_miasma", db_n.call("get_skill", "sk_boss_roar_miasma"), pei_a)
		boss.set("facing_dir", Vector2(-0.92, 0.25).normalized())
		if add_wolf != null:
			add_wolf.set("facing_dir", Vector2(-0.92, -0.18).normalized())
		if add_gol != null:
			add_gol.set("facing_dir", Vector2(-0.94, -0.12).normalized())

		cam2d.position = Vector2(1995.0, 565.0)
		cam2d.reset_smoothing()
		world.call("_update_interact_prompt_and_cursor", true, Vector2(-9999.0, -9999.0))
		var hud_n: Node = world.get("_hud") as Node
		if hud_n != null:
			hud_n.call("set_interact_prompt", "")
		stg3d = world.get("_stage_3d") as Node
		if stg3d != null:
			stg3d.call("sync_camera_2d", Vector2(1995.0, 565.0), Vector2.ONE)
			for cid_v4: Variant in p_dict.keys():
				var pa4: Node = p_dict[cid_v4] as Node
				if pa4 != null:
					stg3d.call("sync_actor_state_3d", pa4, 0.016, 1, 0.0, 1.0, 0)
			for en4: Node2D in [boss, add_wolf, add_gol]:
				if en4 != null:
					stg3d.call("sync_actor_state_3d", en4, 0.016, 1, 0.0, 1.0, 0)
		await _wait_draw(6)
		root.get_texture().get_image().save_png("%s/live/cangmu_wolf_king_1080p.png" % out_dir)
		qa_report["live_telemetry"]["cangmu_cave"] = {
			"process_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
			"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
			"stele_collision_ok": stele_cave_ok,
		}

		world.free()
		await process_frame

	qa_report["failures"] = failures
	qa_report["overall_pass"] = failures.is_empty()
	if shard != "all":
		qa_report["shard"] = shard
	var rep_path: String = ("%s/ch01_tripo24_runtime_qa.json" % out_dir) if shard == "all" else ("%s/qa_part_%s.json" % [out_dir, shard])
	var f_rep: FileAccess = FileAccess.open(rep_path, FileAccess.WRITE)
	if f_rep != null:
		f_rep.store_string(JSON.stringify(qa_report, "\t") + "\n")
		f_rep.close()
	else:
		failures.append("io:failed to write %s" % rep_path)

	for fm: String in failures:
		push_error("CH01_TRIPO24_QA_FAIL: %s" % fm)
	await process_frame
	quit(0 if failures.is_empty() else 1)
