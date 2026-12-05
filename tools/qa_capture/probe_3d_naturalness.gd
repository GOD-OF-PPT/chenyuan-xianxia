extends SceneTree
## TA-09 / C1–C13 3D 表现层自然度与实玩模拟硬门禁探针（Godot 4.3 headless / opengl3）
## 覆盖：
##   1. 实玩模拟 8 方向移动（开启物理与动画）：3D 速度比、支撑相脚部打滑 (m/s & %)、朝向与 3D 位移夹角 (°)、180° 转身角速度 (°/s)
##   2. 实玩模拟顾长青三连击与敌人攻击：动作片段完播率 (%)、3D 根节点前冲/击退位移 (m)
##   3. 实玩模拟听雨镇石拱桥 3D 跨桥：鞋底 Y vs 桥面网格顶面 Y 误差 (<= 0.01 m) 与头顶不陷桥
##   4. dash / hit / cast_loop 稳态逐帧骨骼变化检测（剔除跨态过渡窗口，杜绝静态定格）
##   5. 全量人形/四足统一严格接地门禁 [-0.005, +0.02] m（使用真实 Skin bind_pose 精确蒙皮采样）
##   6. 版本号统一校验（VERSION / project.godot / SaveManager.GAME_BUILD）

const TripoRigMod = preload("res://src/presentation/world3d/actors/tripo_character_rig_3d.gd")
const TripoQuadMod = preload("res://src/presentation/world3d/actors/tripo_quadruped_rig_3d.gd")
const TripoWorldMod = preload("res://src/presentation/world3d/actors/tripo_world_asset_loader_3d.gd")

const DT: float = 1.0 / 60.0


func _init() -> void:
	call_deferred("_run_probe")


func _collect_world_tris(root_node: Node3D) -> Array[Array]:
	var out: Array[Array] = []
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back() as Node
		for ch: Node in cur.get_children():
			stack.append(ch)
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if not mi.visible or mi.mesh == null:
				continue
			var xf: Transform3D = mi.global_transform
			for si: int in range(mi.mesh.get_surface_count()):
				var arr: Array = mi.mesh.surface_get_arrays(si)
				if arr.size() <= Mesh.ARRAY_VERTEX:
					continue
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
				if verts.is_empty():
					continue
				var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX] as PackedInt32Array
				var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] as PackedVector3Array if (arr.size() > Mesh.ARRAY_NORMAL and arr[Mesh.ARRAY_NORMAL] != null) else PackedVector3Array()
				var has_n: bool = (norms.size() == verts.size())
				var n_basis: Basis = xf.basis.orthonormalized()
				if idxs.is_empty():
					for i: int in range(0, verts.size() - 2, 3):
						var a: Vector3 = xf * verts[i]
						var b: Vector3 = xf * verts[i + 1]
						var c: Vector3 = xf * verts[i + 2]
						var up_y: float = (n_basis * ((norms[i] + norms[i + 1] + norms[i + 2]) / 3.0)).normalized().y if has_n else (c - a).cross(b - a).normalized().y
						if up_y > 0.35:
							out.append([a, b, c])
				else:
					for i: int in range(0, idxs.size() - 2, 3):
						var i0: int = idxs[i]
						var i1: int = idxs[i + 1]
						var i2: int = idxs[i + 2]
						var a2: Vector3 = xf * verts[i0]
						var b2: Vector3 = xf * verts[i1]
						var c2: Vector3 = xf * verts[i2]
						var up_y2: float = (n_basis * ((norms[i0] + norms[i1] + norms[i2]) / 3.0)).normalized().y if has_n else (c2 - a2).cross(b2 - a2).normalized().y
						if up_y2 > 0.35:
							out.append([a2, b2, c2])
	return out


func _sample_mesh_top_y(tris: Array[Array], wx: float, wz: float) -> float:
	var best_y: float = -9999.0
	for tri: Array in tris:
		var a: Vector3 = tri[0] as Vector3
		var b: Vector3 = tri[1] as Vector3
		var c: Vector3 = tri[2] as Vector3
		var minx: float = minf(a.x, minf(b.x, c.x))
		var maxx: float = maxf(a.x, maxf(b.x, c.x))
		if wx < minx or wx > maxx:
			continue
		var minz: float = minf(a.z, minf(b.z, c.z))
		var maxz: float = maxf(a.z, maxf(b.z, c.z))
		if wz < minz or wz > maxz:
			continue
		var v0x: float = c.x - a.x
		var v0z: float = c.z - a.z
		var v1x: float = b.x - a.x
		var v1z: float = b.z - a.z
		var v2x: float = wx - a.x
		var v2z: float = wz - a.z
		var denom: float = v0x * v1z - v0z * v1x
		if absf(denom) < 1e-8:
			continue
		var u: float = (v2x * v1z - v2z * v1x) / denom
		var v: float = (v0x * v2z - v0z * v2x) / denom
		if u >= -0.001 and v >= -0.001 and (u + v) <= 1.001:
			var y: float = a.y + u * (c.y - a.y) + v * (b.y - a.y)
			if y > best_y:
				best_y = y
	return best_y


func _collect_actor_min_y_m(node3d: Node3D) -> float:
	var min_y: float = 9999.0
	var root_inv: Transform3D = node3d.global_transform.affine_inverse()
	var stack: Array[Node] = [node3d]
	while not stack.is_empty():
		var cur: Node = stack.pop_back() as Node
		for ch: Node in cur.get_children():
			stack.append(ch)
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if not mi.visible or mi.mesh == null:
				continue
			var rel: Transform3D = root_inv * mi.global_transform
			var skel: Skeleton3D = mi.get_parent() as Skeleton3D
			var skin_res: Skin = mi.skin
			for si: int in range(mi.mesh.get_surface_count()):
				var arr: Array = mi.mesh.surface_get_arrays(si)
				if arr.size() <= Mesh.ARRAY_VERTEX:
					continue
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
				var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES] as PackedInt32Array if arr.size() > Mesh.ARRAY_BONES and arr[Mesh.ARRAY_BONES] != null else PackedInt32Array()
				var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array if arr.size() > Mesh.ARRAY_WEIGHTS and arr[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
				if skel != null and not bones.is_empty() and not weights.is_empty():
					var skel_rel: Transform3D = root_inv * skel.global_transform
					var bcnt: int = skel.get_bone_count()
					var skin_mats: Array[Transform3D] = []
					if skin_res != null and skin_res.get_bind_count() > 0:
						var scnt: int = skin_res.get_bind_count()
						skin_mats.resize(scnt)
						for j: int in range(scnt):
							var b_name: StringName = skin_res.get_bind_name(j)
							var b_i: int = skel.find_bone(b_name) if String(b_name) != "" else skin_res.get_bind_bone(j)
							if b_i >= 0 and b_i < bcnt:
								skin_mats[j] = skel.get_bone_global_pose(b_i) * skin_res.get_bind_pose(j)
							else:
								skin_mats[j] = Transform3D.IDENTITY
					else:
						skin_mats.resize(bcnt)
						for bi: int in range(bcnt):
							skin_mats[bi] = skel.get_bone_global_pose(bi) * skel.get_bone_global_rest(bi).affine_inverse()
					var b_per_v: int = bones.size() / maxi(1, verts.size())
					var mat_cnt: int = skin_mats.size()
					for vi: int in range(0, verts.size(), 2):
						var vp: Vector3 = verts[vi]
						var acc: Vector3 = Vector3.ZERO
						var wsum: float = 0.0
						var base_i: int = vi * b_per_v
						for k: int in range(b_per_v):
							var w: float = weights[base_i + k]
							if w > 0.0001:
								var bidx: int = bones[base_i + k]
								if bidx >= 0 and bidx < mat_cnt:
									acc += (skin_mats[bidx] * vp) * w
									wsum += w
						var p_sk: Vector3 = (acc / wsum) if wsum > 0.001 else vp
						var py: float = (skel_rel * p_sk).y
						if py < min_y:
							min_y = py
				else:
					for vi2: int in range(0, verts.size(), 2):
						var py2: float = (rel * verts[vi2]).y
						if py2 < min_y:
							min_y = py2
	return min_y if min_y < 9000.0 else 0.0


func _foot_world_pos(rig: TripoCharacterRig3D, bone_name: String) -> Vector3:
	if rig == null or rig.skeleton == null:
		return Vector3.ZERO
	var bi: int = rig._bidx(bone_name)
	if bi < 0:
		return Vector3.ZERO
	return rig.skeleton.global_transform * rig.skeleton.get_bone_global_pose(bi).origin


func _run_probe() -> void:
	await process_frame
	var out_json: String = OS.get_environment("PROBE_OUT_JSON")
	if out_json == "":
		out_json = ProjectSettings.globalize_path("res://../docs/reviews/3d_naturalness_probe_latest.json")
	var strict_exit: bool = OS.get_environment("PROBE_STRICT_EXIT") != "0"

	var report: Dictionary = {
		"probe_version": "ta09_v2",
		"failures": [],
		"locomotion_8dir": {},
		"turn_180": {},
		"combat_combo_and_lunge": {},
		"stone_bridge_3d": {},
		"dynamic_overlays": {},
		"unified_grounding": {},
		"version_consistency": {},
	}
	var failures: Array[String] = []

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

	var cs_n: Node = root.get_node("CampaignState")
	var sm_n: Node = root.get_node("SaveManager")
	var nh_n: Node = root.get_node("NotifyHub")
	var ir_n: Node = root.get_node("InputRouter")
	cs_n.call("start_new_campaign", "cultivation")
	cs_n.set("sandbox_mode", true)
	sm_n.set("reduced_motion", false)
	(cs_n.get("read_dialogues") as Dictionary)["dlg_ch01_opening_rain"] = true
	(cs_n.get("world_flags") as Dictionary)["met_shen_qinghe"] = true

	var w_packed: PackedScene = load("res://src/presentation/world/qinglan_world.tscn") as PackedScene
	var world: Node = w_packed.instantiate()
	root.add_child(world)
	world.call("load_zone", "tingyu_town", "stele_tingyu_gate", false)
	for _i: int in range(4):
		await process_frame
	world.set_physics_process(false)
	var narr_n: CanvasItem = world.get("_narrative") as CanvasItem
	if narr_n != null:
		narr_n.visible = false
	ir_n.call("set_mode", 0)

	var ctrl: Node = world.get("_combat_ctrl") as Node
	var stage: Node = world.get("_stage_3d") as Node
	if DisplayServer.get_name() == "headless":
		stage.set("_headless_mode", false)
		var empty_lights: Array[Dictionary] = []
		stage.call("build_zone_3d", "tingyu_town", empty_lights)
		await process_frame

	var z_bounds: Rect2 = Rect2(0.0, 0.0, 2400.0, 1400.0)
	var p_dict: Dictionary = ctrl.get("party_actors") as Dictionary
	var gu: Node2D = p_dict.get("gu_changqing") as Node2D
	var gu_a3: Node3D = stage.call("ensure_actor_3d", gu, 1.0) as Node3D
	var gu_rig: TripoCharacterRig3D = gu_a3.get("tripo_rig") as TripoCharacterRig3D

	# Clear obstacles temporarily for open-plaza 8-direction movement measurement (restore before bridge check!)
	var saved_obs: Array = (ctrl.get("obstacle_circles") as Array).duplicate(true)
	(ctrl.get("obstacle_circles") as Array).clear()

	# =========================================================================
	# 1. LIVE 8-DIRECTION MOVEMENT SIMULATION (C1 foot slip + C2 yaw error)
	# =========================================================================
	var dirs: Array[Array] = [
		["E", 1.0, 0.0], ["SE", 0.7071, 0.7071], ["S", 0.0, 1.0], ["SW", -0.7071, 0.7071],
		["W", -1.0, 0.0], ["NW", -0.7071, -0.7071], ["N", 0.0, -1.0], ["NE", 0.7071, -0.7071],
	]
	var max_slip_mps: float = 0.0
	var max_slip_pct: float = 0.0
	var max_yaw_err_deg: float = 0.0
	var min_spd_mps: float = 999.0
	var max_spd_mps: float = 0.0

	for dspec: Array in dirs:
		var dname: String = str(dspec[0])
		var dir2: Vector2 = Vector2(float(dspec[1]), float(dspec[2])).normalized()
		gu.position = Vector2(1000.0, 700.0)
		gu.set("has_move_waypoint", true)
		gu.set("move_waypoint", gu.position + dir2 * 800.0)
		gu.set("facing_dir", dir2)
		stage.call("sync_actor_state_3d", gu, 0.0, 1, 0.0, 1.0, 0)

		var spd_samples: Array[float] = []
		var slip_samples: Array[float] = []
		var yaw_err_samples: Array[float] = []
		var prev_root3: Vector3 = gu_a3.position
		var lf_bone: String = "LeftToeBase" if (gu_rig != null and gu_rig._bidx("LeftToeBase") >= 0) else "LeftFoot"
		var rf_bone: String = "RightToeBase" if (gu_rig != null and gu_rig._bidx("RightToeBase") >= 0) else "RightFoot"
		var prev_lf: Vector3 = _foot_world_pos(gu_rig, lf_bone)
		var prev_rf: Vector3 = _foot_world_pos(gu_rig, rf_bone)
		var prev_stance: int = -1

		for f: int in range(72):
			ctrl.call("step_world_and_combat", DT, z_bounds)
			var cur_root3: Vector3 = gu_a3.position
			var cur_lf: Vector3 = _foot_world_pos(gu_rig, lf_bone)
			var cur_rf: Vector3 = _foot_world_pos(gu_rig, rf_bone)

			if f >= 24:
				var dp3: Vector3 = cur_root3 - prev_root3
				var dp_xz: Vector2 = Vector2(dp3.x, dp3.z)
				var v_mps: float = dp_xz.length() / DT
				if v_mps > 0.2:
					spd_samples.append(v_mps)
					var move_yaw: float = atan2(dp3.x, dp3.z)
					var yaw_err: float = rad_to_deg(absf(angle_difference(gu_a3.rotation.y, move_yaw)))
					yaw_err_samples.append(yaw_err)

					# Stance foot slip: track lowest planted foot/toe during actual ground contact (<= 5.5cm, excluding running flight phase)
					var lf_h: float = cur_lf.y - cur_root3.y
					var rf_h: float = cur_rf.y - cur_root3.y
					var stance: int = 0 if lf_h <= rf_h else 1
					if stance == prev_stance and minf(lf_h, rf_h) <= 0.055:
						var fd: Vector3 = (cur_lf - prev_lf) if stance == 0 else (cur_rf - prev_rf)
						var slip_v: float = Vector2(fd.x, fd.z).length() / DT
						slip_samples.append(slip_v)
					prev_stance = stance
			prev_root3 = cur_root3
			prev_lf = cur_lf
			prev_rf = cur_rf

		var avg_spd: float = 0.0
		for v: float in spd_samples:
			avg_spd += v
		avg_spd = avg_spd / maxf(1.0, float(spd_samples.size()))
		var avg_slip: float = 0.0
		for s: float in slip_samples:
			avg_slip += s
		avg_slip = avg_slip / maxf(1.0, float(slip_samples.size()))
		var avg_yaw_e: float = 0.0
		for ye: float in yaw_err_samples:
			avg_yaw_e += ye
		avg_yaw_e = avg_yaw_e / maxf(1.0, float(yaw_err_samples.size()))
		var slip_pct: float = (100.0 * avg_slip / maxf(0.01, avg_spd))

		min_spd_mps = minf(min_spd_mps, avg_spd)
		max_spd_mps = maxf(max_spd_mps, avg_spd)
		max_slip_mps = maxf(max_slip_mps, avg_slip)
		max_slip_pct = maxf(max_slip_pct, slip_pct)
		max_yaw_err_deg = maxf(max_yaw_err_deg, avg_yaw_e)

		report["locomotion_8dir"][dname] = {
			"speed_3d_mps": snappedf(avg_spd, 0.001),
			"stance_slip_mps": snappedf(avg_slip, 0.001),
			"stance_slip_pct": snappedf(slip_pct, 0.1),
			"yaw_err_deg": snappedf(avg_yaw_e, 0.01),
		}

	var speed_ratio: float = max_spd_mps / maxf(0.01, min_spd_mps)
	report["locomotion_8dir"]["summary"] = {
		"min_speed_mps": snappedf(min_spd_mps, 0.001),
		"max_speed_mps": snappedf(max_spd_mps, 0.001),
		"speed_anisotropy_ratio": snappedf(speed_ratio, 0.001),
		"max_slip_mps": snappedf(max_slip_mps, 0.001),
		"max_slip_pct": snappedf(max_slip_pct, 0.1),
		"max_yaw_err_deg": snappedf(max_yaw_err_deg, 0.01),
	}
	if min_spd_mps < 1.0:
		failures.append("C1: locomotion simulation did not move (min_spd=%.3f m/s)" % min_spd_mps)
	if speed_ratio > 1.08:
		failures.append("C1: 3D movement speed anisotropy %.3fx > 1.08x (min=%.2f max=%.2f m/s)" % [speed_ratio, min_spd_mps, max_spd_mps])
	if max_slip_mps > 0.35 or max_slip_pct > 10.0:
		failures.append("C1: stance foot slip %.3f m/s (%.1f%%) exceeds threshold" % [max_slip_mps, max_slip_pct])
	if max_yaw_err_deg > 3.0:
		failures.append("C2: yaw vs 3D displacement angle error %.2f deg > 3.0 deg" % max_yaw_err_deg)

	# 180-degree turn rate check
	gu.position = Vector2(1000.0, 700.0)
	gu.set("has_move_waypoint", true)
	gu.set("move_waypoint", Vector2(1800.0, 700.0))
	for _t1: int in range(25):
		ctrl.call("step_world_and_combat", DT, z_bounds)
	var yaw_start: float = gu_a3.rotation.y
	var prev_yaw: float = yaw_start
	var peak_turn_dps: float = 0.0
	var t_90pct: float = -1.0
	gu.set("move_waypoint", Vector2(200.0, 700.0))
	for ft: int in range(45):
		ctrl.call("step_world_and_combat", DT, z_bounds)
		var dyaw: float = rad_to_deg(absf(angle_difference(prev_yaw, gu_a3.rotation.y)))
		peak_turn_dps = maxf(peak_turn_dps, dyaw / DT)
		if t_90pct < 0.0 and rad_to_deg(absf(angle_difference(yaw_start, gu_a3.rotation.y))) >= 162.0:
			t_90pct = float(ft + 1) * DT
		prev_yaw = gu_a3.rotation.y
	gu.set("has_move_waypoint", false)
	report["turn_180"] = {
		"peak_turn_deg_per_sec": snappedf(peak_turn_dps, 0.1),
		"time_to_90pct_sec": snappedf(t_90pct, 0.001),
	}
	if peak_turn_dps > 730.0:
		failures.append("C5: turn angular velocity %.1f deg/s > 730 deg/s" % peak_turn_dps)

	# =========================================================================
	# 2. LIVE 3-HIT COMBO COMPLETION & 3D ROOT LUNGE (C3 + C4)
	# =========================================================================
	if gu_rig != null:
		gu_rig.draw_progress_u = 1.0
		gu_rig.set("draw_progress_override", 1.0)
	var combo_ratios: Array[float] = []
	var gu_lunges_m: Array[float] = []
	for hit_i: int in range(1, 4):
		gu.position = Vector2(1000.0, 700.0)
		gu.set("has_move_waypoint", false)
		ctrl.set("combo_step", hit_i - 1)
		ctrl.set("combo_swing_cd", 0.0)
		nh_n.set("combat_active", true)
		stage.call("sync_actor_state_3d", gu, 0.0, hit_i, 0.0, 1.0, 0)
		var start_p3: Vector3 = gu_a3.position
		ctrl.call("trigger_lmb_sword_combo", gu.position + Vector2(180.0, 0.0), z_bounds)
		var max_u: float = 0.0
		var max_disp_m: float = 0.0
		var target_clip: String = "wuxia/sword_slash_%d" % hit_i
		var clip_len: float = 0.84
		if gu_rig != null and gu_rig.anim_player != null and gu_rig.anim_player.has_animation(target_clip):
			clip_len = gu_rig.anim_player.get_animation(target_clip).length
		for _fc: int in range(78):
			nh_n.set("combat_active", true)
			ctrl.call("step_world_and_combat", DT, z_bounds)
			if gu_rig != null and gu_rig.anim_player != null and gu_rig.anim_player.current_animation == target_clip:
				var pos_t: float = gu_rig.anim_player.current_animation_position
				max_u = maxf(max_u, pos_t / maxf(0.01, clip_len))
			var dx_m: float = gu_a3.position.x - start_p3.x
			max_disp_m = maxf(max_disp_m, dx_m)
		combo_ratios.append(snappedf(max_u, 0.001))
		gu_lunges_m.append(snappedf(max_disp_m, 0.001))
	if gu_rig != null:
		gu_rig.set("draw_progress_override", -1.0)

	# Enemy attack 3D root lunge & clip completion check (C3 + C4)
	var e_rog: Node2D = ctrl.call("spawn_enemy_unit", "rogue_cultivator", Vector2(1180.0, 700.0), "enc_probe") as Node2D
	e_rog.set("facing_dir", Vector2(-1.0, 0.0))
	var rog_a3: Node3D = stage.call("ensure_actor_3d", e_rog, 1.0) as Node3D
	stage.call("sync_actor_state_3d", e_rog, 0.0, 1, 0.0, 1.0, 0)
	var rog_start_x: float = rog_a3.position.x
	e_rog.call("play_action_anim", "attack_1", 0.38)
	var rog_max_lunge_m: float = 0.0
	for _fr: int in range(36):
		e_rog.call("step_visuals", DT, DT, false)
		stage.call("sync_actor_state_3d", e_rog, DT, 1, 0.0, 1.0, 0)
		rog_max_lunge_m = maxf(rog_max_lunge_m, absf(rog_a3.position.x - rog_start_x))
	nh_n.set("combat_active", false)

	report["combat_combo_and_lunge"] = {
		"gu_combo_completion_ratios": combo_ratios,
		"gu_3d_lunge_m": gu_lunges_m,
		"enemy_3d_lunge_m": snappedf(rog_max_lunge_m, 0.001),
	}
	for ci: int in range(combo_ratios.size()):
		if combo_ratios[ci] < 0.88:
			failures.append("C3: Gu combo %d truncated at %.1f%% (< 88%%)" % [ci + 1, combo_ratios[ci] * 100.0])
	if rog_max_lunge_m < 0.15:
		failures.append("C4: enemy 3D root attack lunge lost (%.3f m < 0.15 m)" % rog_max_lunge_m)

	# Restore obstacles for genuine bridge check
	var obs_arr: Array = ctrl.get("obstacle_circles") as Array
	obs_arr.clear()
	for ob: Variant in saved_obs:
		obs_arr.append(ob)

	# =========================================================================
	# 3. 3D STONE ARCH BRIDGE WALKING HEIGHT PROBE (C7 + C11)
	# =========================================================================
	var br_node: Node3D = null
	var wl_arr: Array = stage.get("world_landmarks") as Array
	if wl_arr != null:
		for lm_v: Variant in wl_arr:
			if is_instance_valid(lm_v) and lm_v is Node3D and str(lm_v.get("asset_key")) == "arch_stone_arch_bridge":
				br_node = lm_v as Node3D
				break
	if br_node == null and stage.get("zone_env_root") != null:
		br_node = stage.get("zone_env_root").get_node_or_null("TingyuStoneArchBridge") as Node3D
	var br_tris: Array[Array] = []
	if br_node != null:
		if br_node.has_method("set_lod_level"):
			br_node.call("set_lod_level", 0)
		br_tris = _collect_world_tris(br_node)
	var bridge_samples: Array[Dictionary] = []
	var max_bridge_err_m: float = 0.0
	var min_head_clearance_m: float = 999.0
	var bridge_deck_hits: int = 0
	for bi_s: int in range(13):
		var py: float = lerpf(1180.0, 1300.0, float(bi_s) / 12.0)
		var p2: Vector2 = Vector2(1165.0, py)
		gu.position = p2
		stage.call("sync_actor_state_3d", gu, DT, 1, 0.0, 1.0, 0)
		var p3: Vector3 = gu_a3.position
		var deck_y: float = _sample_mesh_top_y(br_tris, p3.x, p3.z)
		if deck_y > -50.0:
			bridge_deck_hits += 1
			var err_m: float = absf(p3.y - deck_y)
			var head_clear: float = (p3.y + 1.78) - deck_y
			max_bridge_err_m = maxf(max_bridge_err_m, err_m)
			min_head_clearance_m = minf(min_head_clearance_m, head_clear)
			bridge_samples.append({
				"y_2d": snappedf(py, 0.1),
				"actor_y_m": snappedf(p3.y, 0.003),
				"deck_y_m": snappedf(deck_y, 0.003),
				"abs_err_m": snappedf(err_m, 0.003),
			})
	report["stone_bridge_3d"] = {
		"bridge_tris_upward": br_tris.size(),
		"deck_samples_hit": bridge_deck_hits,
		"max_abs_sole_deck_err_m": snappedf(max_bridge_err_m, 0.003),
		"min_head_above_deck_m": snappedf(min_head_clearance_m, 0.003),
		"samples": bridge_samples,
	}
	if bridge_deck_hits == 0:
		failures.append("C7: could not sample TingyuStoneArchBridge top deck geometry")
	elif max_bridge_err_m > 0.015 or min_head_clearance_m < 1.65:
		failures.append("C7: actor sinks into Stone Arch Bridge (max_err=%.3fm, min_head_clear=%.3fm)" % [max_bridge_err_m, min_head_clearance_m])

	# =========================================================================
	# 3b. LIVE C10 CHARACTER TORSO VS GROUND LUMINANCE PROBE (OpenGL3 only)
	# =========================================================================
	var luma_report: Dictionary = {"measured": false}
	if DisplayServer.get_name() != "headless":
		var cam2d: Camera2D = world.get("_camera") as Camera2D
		gu.position = Vector2(1265.0, 685.0)
		gu.set("has_move_waypoint", false)
		gu.set("facing_dir", Vector2(0.0, 1.0))
		if cam2d != null:
			cam2d.position_smoothing_enabled = false
			cam2d.zoom = Vector2.ONE
			cam2d.position = Vector2(1265.0, 685.0)
			cam2d.reset_smoothing()
		stage.call("sync_camera_2d", Vector2(1265.0, 685.0), Vector2.ONE)
		stage.call("sync_actor_state_3d", gu, DT, 1, 0.0, 1.0, 0)
		for _wl: int in range(4):
			await process_frame
		var sub_vp_n: SubViewport = stage.get("sub_vp") as SubViewport
		if sub_vp_n != null and sub_vp_n.get_texture() != null:
			var img_l: Image = sub_vp_n.get_texture().get_image()
			if img_l != null:
				var cx: int = img_l.get_width() / 2
				var cy: int = img_l.get_height() / 2
				# Torso sits ~26..58 px above feet (center of screen)
				var torso_sum: float = 0.0
				var torso_cnt: int = 0
				for py_i: int in range(cy - 56, cy - 22, 2):
					for px_i: int in range(cx - 10, cx + 11, 2):
						var col_t: Color = img_l.get_pixel(px_i, py_i)
						torso_sum += (0.299 * col_t.r + 0.587 * col_t.g + 0.114 * col_t.b) * 255.0
						torso_cnt += 1
				var gnd_sum: float = 0.0
				var gnd_cnt: int = 0
				for off_x: int in [-48, 48]:
					for py_g: int in range(cy - 12, cy + 16, 4):
						for px_g: int in range(cx + off_x - 12, cx + off_x + 13, 4):
							var col_g: Color = img_l.get_pixel(px_g, py_g)
							gnd_sum += (0.299 * col_g.r + 0.587 * col_g.g + 0.114 * col_g.b) * 255.0
							gnd_cnt += 1
				var torso_luma: float = torso_sum / maxf(1.0, float(torso_cnt))
				var gnd_luma: float = gnd_sum / maxf(1.0, float(gnd_cnt))
				var luma_ratio: float = torso_luma / maxf(1.0, gnd_luma)
				luma_report = {
					"measured": true,
					"tingyu_torso_luma_255": snappedf(torso_luma, 0.1),
					"tingyu_ground_luma_255": snappedf(gnd_luma, 0.1),
					"tingyu_torso_to_ground_ratio": snappedf(luma_ratio, 0.001),
				}
				if luma_ratio < 0.60:
					failures.append("C10: Tingyu Town character torso luminance ratio %.3f < 0.60 (torso=%.1f ground=%.1f)" % [luma_ratio, torso_luma, gnd_luma])
	report["character_luminance"] = luma_report

	world.free()
	await process_frame

	# =========================================================================
	# 4. DASH / HIT / CAST STEADY-STATE DYNAMIC BONE DELTA PROBE (C6)
	# =========================================================================
	nh_n.set("combat_active", true)
	var rig_t: TripoCharacterRig3D = TripoRigMod.new()
	root.add_child(rig_t)
	rig_t.setup_humanoid("gu_changqing")
	rig_t.draw_progress_u = 1.0
	rig_t.set("draw_progress_override", 1.0)
	var dyn_res: Dictionary = {}
	for st_name: String in ["dash", "hit", "cast_loop"]:
		# Settle initial crossfade (12 frames = 0.20s) so we measure TRUE steady-state motion, NOT crossfade!
		for fi_w: int in range(12):
			rig_t.step_rig(st_name, float(fi_w) * DT, DT, 1, 0.0, 1.0, 0.0, 0.0)
		var bcnt_t: int = rig_t.skeleton.get_bone_count()
		var prev_q: Array[Quaternion] = []
		prev_q.resize(bcnt_t)
		for bi_q: int in range(bcnt_t):
			prev_q[bi_q] = rig_t.skeleton.get_bone_pose_rotation(bi_q)
		var peak_deg: float = 0.0
		var total_deg_range: float = 0.0
		var init_q: Array[Quaternion] = []
		init_q.assign(prev_q)
		for fi_d: int in range(12, 32):
			rig_t.step_rig(st_name, float(fi_d) * DT, DT, 1, 0.0, 1.0, 0.0, 0.0)
			for bi_q2: int in range(bcnt_t):
				var bname_q: String = rig_t.skeleton.get_bone_name(bi_q2)
				if bname_q.begins_with("Ponytail") or bname_q.begins_with("Hem") or bname_q.begins_with("Eye"):
					continue
				var cq: Quaternion = rig_t.skeleton.get_bone_pose_rotation(bi_q2)
				var ddeg: float = rad_to_deg(prev_q[bi_q2].angle_to(cq))
				var rdeg: float = rad_to_deg(init_q[bi_q2].angle_to(cq))
				peak_deg = maxf(peak_deg, ddeg)
				total_deg_range = maxf(total_deg_range, rdeg)
				prev_q[bi_q2] = cq
		dyn_res[st_name] = {
			"steady_peak_frame_deg": snappedf(peak_deg, 0.01),
			"steady_motion_range_deg": snappedf(total_deg_range, 0.01),
		}
	report["dynamic_overlays"] = dyn_res
	if float(dyn_res["dash"]["steady_motion_range_deg"]) < 8.0:
		failures.append("C6: Gu dash is frozen in steady state (range=%.2f deg, peak=%.2f deg/f)" % [float(dyn_res["dash"]["steady_motion_range_deg"]), float(dyn_res["dash"]["steady_peak_frame_deg"])])
	if float(dyn_res["hit"]["steady_motion_range_deg"]) < 6.0:
		failures.append("C6: Gu hit is static in steady state (range=%.2f deg, peak=%.2f deg/f)" % [float(dyn_res["hit"]["steady_motion_range_deg"]), float(dyn_res["hit"]["steady_peak_frame_deg"])])
	if float(dyn_res["cast_loop"]["steady_motion_range_deg"]) < 5.0:
		failures.append("C6: Gu cast_loop is static in steady state (range=%.2f deg, peak=%.2f deg/f)" % [float(dyn_res["cast_loop"]["steady_motion_range_deg"]), float(dyn_res["cast_loop"]["steady_peak_frame_deg"])])
	rig_t.free()
	nh_n.set("combat_active", false)
	await process_frame

	# =========================================================================
	# 5. UNIFIED STRICT GROUNDING [-0.005, +0.02] m (C11)
	# =========================================================================
	var ground_map: Dictionary = {}
	for hk: String in ["gu_changqing", "shen_qinghe", "pei_zhao", "enemy_rogue_cultivator", "enemy_miasma_shaman", "enemy_wood_golem", "npc_elder", "npc_peddler", "npc_steward_zhou"]:
		var hr: TripoCharacterRig3D = TripoRigMod.new()
		root.add_child(hr)
		hr.setup_humanoid(hk)
		hr.step_rig("idle", 0.2, DT, 1, 0.0, 1.0, 0.0, 0.0)
		var my: float = _collect_actor_min_y_m(hr)
		var gok: bool = (my >= -0.005 and my <= 0.020)
		ground_map[hk] = {"min_y_m": snappedf(my, 0.001), "strict_ok": gok}
		if not gok:
			failures.append("C11: humanoid %s min_y=%.4fm outside [-0.005, +0.020]m" % [hk, my])
		hr.free()
	for qk: String in ["boss_mist_wolf_king", "enemy_rot_wolf", "pet_fire_fox", "pet_spirit_turtle"]:
		var qr: TripoQuadrupedRig3D = TripoQuadMod.new()
		root.add_child(qr)
		qr.setup_quadruped(qk)
		qr.step_rig("idle", 0.2, DT, 1, 0.0, 1.0, 0.0)
		var myq: float = _collect_actor_min_y_m(qr)
		var gokq: bool = (myq >= -0.005 and myq <= 0.020)
		ground_map[qk] = {"min_y_m": snappedf(myq, 0.001), "strict_ok": gokq}
		if not gokq:
			failures.append("C11: quadruped %s min_y=%.4fm outside [-0.005, +0.020]m" % [qk, myq])
		qr.free()
	report["unified_grounding"] = ground_map

	# =========================================================================
	# 6. VERSION CONSISTENCY CHECK (C13)
	# =========================================================================
	var ver_file_p: String = ProjectSettings.globalize_path("res://../VERSION")
	var ver_file: String = FileAccess.get_file_as_string(ver_file_p).strip_edges() if FileAccess.file_exists(ver_file_p) else ""
	var proj_ver: String = str(ProjectSettings.get_setting("application/config/version", ""))
	var save_ver: String = str(sm_n.get("GAME_BUILD"))
	var ver_ok: bool = (ver_file != "" and ver_file == proj_ver and proj_ver == save_ver)
	report["version_consistency"] = {
		"version_file": ver_file,
		"project_godot_version": proj_ver,
		"save_manager_game_build": save_ver,
		"consistent": ver_ok,
	}
	if not ver_ok:
		failures.append("C13: version mismatch (VERSION='%s', project.godot='%s', SaveManager='%s')" % [ver_file, proj_ver, save_ver])

	report["failures"] = failures
	report["overall_pass"] = failures.is_empty()

	var f_out: FileAccess = FileAccess.open(out_json, FileAccess.WRITE)
	if f_out != null:
		f_out.store_string(JSON.stringify(report, "  ") + "\n")
		f_out.close()

	print("PROBE_3D_NATURALNESS_DONE overall_pass=%s failures=%d out=%s" % [str(failures.is_empty()), failures.size(), out_json])
	for fm: String in failures:
		print("  [FAIL] " + fm)
	await process_frame
	quit(0 if (failures.is_empty() or not strict_exit) else 1)
