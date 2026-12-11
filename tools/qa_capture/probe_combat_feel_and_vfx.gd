extends SceneTree
## CB-11 / CB-12 / AB-16 / AB-17 / TA-11 / TA-12 人物动作、打击帧 SSOT 与 3D 水墨特效量化门禁探针
## 全部红线阈值从 tools/qa_capture/combat_gate_thresholds.json 单源读取（TA-12 ③，零重复硬编码）。
## 覆盖门禁：
##   G-C1:  地面阵纹/预警入 3D 舞台，角色站立其上零 2D 叠加覆盖，3D 贴地误差 <= 0.05 m (PR-3)
##   G-C2:  3D 受击闪白链路连通（边光压顶 peak in [0.45, 0.60]，0.16s 衰减 <= 0.05，reduced_motion <= 0.001）
##   G-C3:  去循环校验！狼王独立骨骼 mouth 投影误差 <= 14px 且严格高于 chest，高台/桥面剑尖与助阵高程误差 <= 0.05m，偏航 <= 2.0°
##   G-C4:  hit_u/contact_u 命中帧同步（t=0 零扣血零顿帧）、Q 打断 <= 50ms 瞬发、Space 凝时 PendingHitTimeline 100% 冻结
##   G-C4+: 全量 skills.json 零 hit_delay_sec 残留 + CB-12 ② 时序窗校验 + 轻/重/终结/嘲讽/治疗/三连多段/首领读条后前摇实机同步误差
##   G-C5:  全角色专属离线动作库路由 + 四足狼王 hit 稳态动度 >= 8.0°
##   G-C5+: AnimClipTiming.fallback_count == 0 + 跨角色 3D 手腕/剑尖归一化轨迹差异 >= 0.12 m
##   G-C6:  Shift 残影池化零 GLB 重实例化、3D 模式下 2D 重复刀光/飞剑贴片清零、战斗高峰帧霓虹像素 < 0.2% (PR-3)
##   G-C10: 60Hz 实机足底锁定一致性（locked 期间世界 XZ 漂移 <= 5.0mm，迈步解锁触发）
##   G-C11: 狼王扑杀前摇 vs 嘶吼前摇稳态骨骼姿态角差 >= 18.0° + 扑杀腾空高度 >= 0.35 * hip_h 且禁用 run 循环

const DT: float = 1.0 / 60.0
const TripoRigMod = preload("res://src/presentation/world3d/actors/tripo_character_rig_3d.gd")
const TripoQuadMod = preload("res://src/presentation/world3d/actors/tripo_quadruped_rig_3d.gd")


func _init() -> void:
	call_deferred("_run_probe")


func _load_thresholds() -> Dictionary:
	var th_path: String = ProjectSettings.globalize_path("res://../tools/qa_capture/combat_gate_thresholds.json")
	var raw: String = FileAccess.get_file_as_string(th_path)
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		return parsed as Dictionary
	push_error("Failed to load combat_gate_thresholds.json from: %s" % th_path)
	return {}


func _is_neon_pixel(c: Color) -> bool:
	var cmax: float = maxf(c.r, maxf(c.g, c.b))
	var cmin: float = minf(c.r, minf(c.g, c.b))
	if cmax < 0.85:
		return false
	var sat: float = (cmax - cmin) / maxf(0.0001, cmax)
	return sat > 0.85


func _measure_roi_mean_diff(img_a: Image, img_b: Image, roi: Rect2i) -> float:
	if img_a == null or img_b == null:
		return 999.0
	var x0: int = clampi(roi.position.x, 0, img_a.get_width() - 1)
	var y0: int = clampi(roi.position.y, 0, img_a.get_height() - 1)
	var x1: int = clampi(roi.position.x + roi.size.x, x0 + 1, img_a.get_width())
	var y1: int = clampi(roi.position.y + roi.size.y, y0 + 1, img_a.get_height())
	var acc: float = 0.0
	var cnt: int = 0
	for py: int in range(y0, y1, 2):
		for px: int in range(x0, x1, 2):
			var ca: Color = img_a.get_pixel(px, py)
			var cb: Color = img_b.get_pixel(px, py)
			acc += (absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)) / 3.0
			cnt += 1
	return (acc / float(maxi(1, cnt))) * 255.0


func _measure_neon_pct(img: Image) -> float:
	if img == null:
		return 100.0
	var w: int = img.get_width()
	var h: int = img.get_height()
	var neon_cnt: int = 0
	var total: int = 0
	for py: int in range(0, h, 4):
		for px: int in range(0, w, 4):
			if _is_neon_pixel(img.get_pixel(px, py)):
				neon_cnt += 1
			total += 1
	return (float(neon_cnt) / float(maxi(1, total))) * 100.0


func _read_3d_hit_flash(a3: Node3D) -> float:
	if a3 == null:
		return -1.0
	var trig: Variant = a3.get("tripo_rig")
	if trig != null and is_instance_valid(trig):
		var cmat: ShaderMaterial = trig.get("character_mat") as ShaderMaterial
		if cmat != null:
			return float(cmat.get_shader_parameter("hit_flash"))
	var qrig: Variant = a3.get("quad_rig")
	if qrig != null and is_instance_valid(qrig):
		var qmat: ShaderMaterial = qrig.get("character_mat") as ShaderMaterial
		if qmat != null:
			return float(qmat.get_shader_parameter("hit_flash"))
	var amat: ShaderMaterial = a3.get("actor_mat") as ShaderMaterial
	if amat != null:
		return float(amat.get_shader_parameter("hit_flash"))
	return -1.0


func _world_to_screen_px(world: Node, world_pt: Vector2) -> Vector2i:
	var vp: Viewport = world.get_viewport()
	if vp != null:
		var xf: Transform2D = vp.get_final_transform() * vp.get_canvas_transform()
		var sp_v: Vector2 = xf * world_pt
		return Vector2i(int(round(sp_v.x)), int(round(sp_v.y)))
	return Vector2i(640, 360)


func _owner_for_skill_id(skill_id: String) -> String:
	var prefix_map: Array[Array] = [
		["sk_gu_", "gu_changqing"],
		["sk_shen_", "shen_qinghe"],
		["sk_pei_", "pei_zhao"],
		["sk_pet_fox_", "pet_fire_fox"],
		["sk_pet_turtle_", "pet_spirit_turtle"],
		["sk_enemy_rogue_", "enemy_rogue_cultivator"],
		["sk_enemy_miasma_", "enemy_miasma_shaman"],
		["sk_enemy_golem_", "enemy_wood_golem"],
		["sk_boss_", "boss_mist_wolf_king"],
		["ult_qinglian_", "gu_changqing"],
		["stunt_poxue_", "gu_changqing"],
		["stunt_jingqing_", "gu_changqing"],
	]
	for pair: Array in prefix_map:
		if skill_id.begins_with(str(pair[0])):
			return str(pair[1])
	return "gu_changqing"


func _sample_normalized_tip_and_hand_traj(rig: TripoCharacterRig3D, anim_state: String, samples: int = 24) -> Dictionary:
	var hand_pts: Array[Vector3] = []
	var tip_pts: Array[Vector3] = []
	if rig == null or rig.skeleton == null:
		return {"hand": hand_pts, "tip": tip_pts}
	var vdur: float = maxf(0.20, AnimClipTiming.get_visual_duration(rig.actor_id, anim_state, 1))
	var hs: float = maxf(0.5, rig.standing_height_m)
	var rh_idx: int = rig.skeleton.find_bone("RightHand")
	if rh_idx < 0:
		for bi: int in range(rig.skeleton.get_bone_count()):
			var bnm: String = rig.skeleton.get_bone_name(bi)
			if bnm.ends_with("RightHand") or bnm.ends_with("Hand_R"):
				rh_idx = bi
				break
	rig.force_unsheathed_override = 1
	rig.draw_progress_u = 1.0
	rig.position = Vector3.ZERO
	rig.rotation = Vector3.ZERO
	for i: int in range(samples):
		var u: float = float(i) / float(maxi(1, samples - 1))
		var t_s: float = u * vdur
		rig.force_instant_pose = (i == 0)
		rig.step_rig(anim_state, t_s, DT, 1, 0.0, 1.0, 0.0, 0.0)
		rig.force_instant_pose = false
		var h_local: Vector3 = Vector3.ZERO
		if rh_idx >= 0:
			var h_w: Vector3 = rig.skeleton.global_transform * rig.skeleton.get_bone_global_pose(rh_idx).origin
			h_local = (h_w - rig.global_position) / hs
		var t_local: Vector3 = (rig.sword_tip_world - rig.global_position) / hs
		hand_pts.append(h_local)
		tip_pts.append(t_local)
	return {"hand": hand_pts, "tip": tip_pts}


func _traj_mean_dist(a_pts: Array, b_pts: Array) -> float:
	var n: int = mini(a_pts.size(), b_pts.size())
	if n <= 0:
		return 0.0
	var acc: float = 0.0
	for i: int in range(n):
		acc += (a_pts[i] as Vector3).distance_to(b_pts[i] as Vector3)
	return acc / float(n)


func _check_foot_lock_60hz(rig: TripoCharacterRig3D, anim_state: String, drift_limit_mm: float, move_thresh_mm: float) -> Dictionary:
	var vdur: float = maxf(0.20, AnimClipTiming.get_visual_duration(rig.actor_id, anim_state, 1))
	var n_frames: int = maxi(12, int(ceil(vdur / DT)))
	rig.force_unsheathed_override = 1
	rig.draw_progress_u = 1.0
	rig.position = Vector3.ZERO
	rig.rotation = Vector3.ZERO
	var max_locked_drift_mm: float = 0.0
	var unlock_count: int = 0
	var locked_frames: int = 0
	var prev_l_lock: bool = false
	var prev_r_lock: bool = false
	var anchor_l := Vector2.ZERO
	var anchor_r := Vector2.ZERO
	var prev_l_xz := Vector2.ZERO
	var prev_r_xz := Vector2.ZERO
	var max_step_while_unlocked_mm: float = 0.0

	for fi: int in range(n_frames):
		var t_s: float = minf(vdur, float(fi) * DT)
		rig.force_instant_pose = (fi == 0)
		rig.step_rig(anim_state, t_s, DT, 1, 0.0, 1.0, 0.0, 0.0)
		rig.force_instant_pose = false
		var cur_l := Vector2(rig.left_foot_contact_world.x, rig.left_foot_contact_world.z)
		var cur_r := Vector2(rig.right_foot_contact_world.x, rig.right_foot_contact_world.z)
		var l_lock: bool = rig.left_foot_locked
		var r_lock: bool = rig.right_foot_locked
		if fi == 0:
			anchor_l = cur_l
			anchor_r = cur_r
			prev_l_xz = cur_l
			prev_r_xz = cur_r
			prev_l_lock = l_lock
			prev_r_lock = r_lock
			continue
		if l_lock:
			locked_frames += 1
			if prev_l_lock:
				max_locked_drift_mm = maxf(max_locked_drift_mm, cur_l.distance_to(anchor_l) * 1000.0)
			else:
				anchor_l = cur_l
		else:
			unlock_count += 1
			max_step_while_unlocked_mm = maxf(max_step_while_unlocked_mm, cur_l.distance_to(prev_l_xz) * 1000.0)

		if r_lock:
			locked_frames += 1
			if prev_r_lock:
				max_locked_drift_mm = maxf(max_locked_drift_mm, cur_r.distance_to(anchor_r) * 1000.0)
			else:
				anchor_r = cur_r
		else:
			unlock_count += 1
			max_step_while_unlocked_mm = maxf(max_step_while_unlocked_mm, cur_r.distance_to(prev_r_xz) * 1000.0)

		prev_l_lock = l_lock
		prev_r_lock = r_lock
		prev_l_xz = cur_l
		prev_r_xz = cur_r

	return {
		"frames": n_frames,
		"locked_frames": locked_frames,
		"unlock_frames": unlock_count,
		"max_locked_drift_mm": snappedf(max_locked_drift_mm, 0.01),
		"max_unlocked_step_mm": snappedf(max_step_while_unlocked_mm, 0.01),
		"pass": (max_locked_drift_mm <= drift_limit_mm) and (locked_frames > 0) and (unlock_count > 0 or max_step_while_unlocked_mm <= move_thresh_mm),
	}


func _run_probe() -> void:
	await process_frame
	var thresholds: Dictionary = _load_thresholds()
	var th_c1: Dictionary = thresholds.get("G_C1", {}) as Dictionary
	var th_c2: Dictionary = thresholds.get("G_C2", {}) as Dictionary
	var th_c3: Dictionary = thresholds.get("G_C3", {}) as Dictionary
	var th_c4: Dictionary = thresholds.get("G_C4", {}) as Dictionary
	var th_c4p: Dictionary = thresholds.get("G_C4_plus", {}) as Dictionary
	var th_c5: Dictionary = thresholds.get("G_C5", {}) as Dictionary
	var th_c5p: Dictionary = thresholds.get("G_C5_plus", {}) as Dictionary
	var th_c6: Dictionary = thresholds.get("G_C6", {}) as Dictionary
	var th_c10: Dictionary = thresholds.get("G_C10", {}) as Dictionary
	var th_c11: Dictionary = thresholds.get("G_C11", {}) as Dictionary

	var out_json: String = OS.get_environment("PROBE_OUT_JSON")
	if out_json == "":
		out_json = ProjectSettings.globalize_path("res://../docs/reviews/combat_overhaul_probe_latest.json")
	var strict_exit: bool = OS.get_environment("PROBE_STRICT_EXIT") != "0"
	var phase_filter: String = OS.get_environment("PROBE_PHASE").strip_edges().to_lower()
	if phase_filter == "":
		phase_filter = "all"
	var cap_dir: String = OS.get_environment("PROBE_CAPTURE_DIR").strip_edges()
	if cap_dir != "":
		DirAccess.make_dir_recursive_absolute(cap_dir)

	var report: Dictionary = {
		"probe_version": "cb12_ta12_r1_1",
		"phase_filter": phase_filter,
		"thresholds_source": "tools/qa_capture/combat_gate_thresholds.json",
		"display_driver": DisplayServer.get_name(),
		"gates": {},
		"failures": [],
		"phase_failures": [],
	}
	var all_failures: Array[String] = []
	var phase_failures: Array[String] = []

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

	AnimClipTiming.reset_fallback_telemetry()

	var cs_n: Node = root.get_node("CampaignState")
	var sm_n: Node = root.get_node("SaveManager")
	var ir_n: Node = root.get_node("InputRouter")
	var ddb_n: Node = root.get_node("DataDB")
	cs_n.call("start_new_campaign", "cultivation")
	cs_n.set("sandbox_mode", true)
	sm_n.set("reduced_motion", false)
	sm_n.set("screen_shake_pct", 0.45)
	(cs_n.get("read_dialogues") as Dictionary)["dlg_ch01_opening_rain"] = true
	(cs_n.get("world_flags") as Dictionary)["met_shen_qinghe"] = true
	(cs_n.get("world_flags") as Dictionary)["met_pei_zhao"] = true
	cs_n.call("recruit_companion", "shen_qinghe")
	cs_n.call("recruit_companion", "pei_zhao")

	var w_packed: PackedScene = load("res://src/presentation/world/qinglan_world.tscn") as PackedScene
	var world: Node = w_packed.instantiate()
	root.add_child(world)
	world.call("load_zone", "tingyu_town", "stele_tingyu_gate", false)
	for _i: int in range(2):
		await process_frame
	world.set_physics_process(false)
	var narr_n: CanvasItem = world.get("_narrative") as CanvasItem
	if narr_n != null:
		narr_n.visible = false
	ir_n.call("set_mode", 0)

	var ctrl: Node = world.get("_combat_ctrl") as Node
	var stage: Node = world.get("_stage_3d") as Node
	var ground_vfx: Node2D = world.get("_ground_vfx") as Node2D
	var sky_vfx: Node2D = world.get("_sky_vfx") as Node2D
	var z_bounds: Rect2 = Rect2(0.0, 0.0, 2400.0, 1400.0)
	var is_headless: bool = (DisplayServer.get_name() == "headless")
	if is_headless:
		stage.set("_headless_mode", false)
		var empty_lights: Array[Dictionary] = []
		stage.call("build_zone_3d", "tingyu_town", empty_lights)
		await process_frame

	# =========================================================================
	# G-C3 (Part 1): Bridge Live Sword-Tip Elevation & 3D Slash Yaw / Assist Elevation
	# =========================================================================
	var p_dict: Dictionary = ctrl.get("party_actors") as Dictionary
	var gu: Node2D = p_dict.get("gu_changqing") as Node2D
	var bridge_pos := Vector2(1165.0, 1265.0)
	var bridge_h: float = float(stage.call("sample_ground_height", bridge_pos))
	for probe_y: float in [1205.0, 1235.0, 1265.0, 1295.0, 1320.0]:
		var cand := Vector2(1165.0, probe_y)
		var ch: float = float(stage.call("sample_ground_height", cand))
		if ch > bridge_h:
			bridge_h = ch
			bridge_pos = cand
	gu.position = bridge_pos
	var diag_dir := Vector2(1.0, 1.0).normalized()
	gu.call("set_facing", diag_dir)
	var gu_bridge_a3: Node3D = stage.call("ensure_actor_3d", gu, 1.0) as Node3D
	if gu_bridge_a3 != null and gu_bridge_a3.get("tripo_rig") != null:
		var gu_trig: Node = gu_bridge_a3.get("tripo_rig") as Node
		gu_trig.set("force_unsheathed_override", 1)
		gu_trig.set("draw_progress_u", 1.0)
	for _bs: int in range(18):
		world.call("_sync_all_world_actors_into_3d", DT)
	stage.call("sync_camera_2d", bridge_pos, Vector2.ONE)
	await process_frame

	var expected_yaw: float = GroundMetric.yaw_from_2d(diag_dir)
	var live_tip_y: float = bridge_h + 1.02
	if gu_bridge_a3 != null:
		var wtm: Marker3D = gu_bridge_a3.get("weapon_tip_marker") as Marker3D
		if wtm != null and wtm.is_inside_tree():
			live_tip_y = wtm.global_position.y
	var slashes_before: int = (stage.get("active_slashes") as Array).size()
	stage.call("spawn_slash_arc_3d", bridge_pos, diag_dir, 1, "metal", gu)
	var active_slashes: Array = stage.get("active_slashes") as Array
	var slash_y: float = -999.0
	var slash_yaw_err_deg: float = 999.0
	var slash_elev_err_m: float = 999.0
	if active_slashes.size() > slashes_before:
		var sd: Dictionary = active_slashes[active_slashes.size() - 1] as Dictionary
		var snode: Node3D = sd["node"] as Node3D
		slash_y = snode.position.y
		slash_elev_err_m = absf(slash_y - live_tip_y)
		slash_yaw_err_deg = rad_to_deg(absf(wrapf(snode.rotation.y - expected_yaw, -PI, PI)))

	var assists_before: int = (stage.get("active_assists") as Array).size()
	stage.call("spawn_companion_assist_3d", "pei_zhao", bridge_pos - Vector2(80.0, 0.0), bridge_pos)
	var active_assists: Array = stage.get("active_assists") as Array
	var assist_elev_err_m: float = 999.0
	if active_assists.size() > assists_before:
		var ad: Dictionary = active_assists[active_assists.size() - 1] as Dictionary
		var imp3: Vector3 = ad["impact_3d"] as Vector3
		assist_elev_err_m = absf(imp3.y - bridge_h)

	# =========================================================================
	# G-C4: contact_u Impact-Frame Sync & Tactical Pause PendingHit Freeze (Dummy)
	# =========================================================================
	var dummies: Array = []
	for ea_v: Variant in (ctrl.get("enemy_actors") as Array):
		var ea_n: Node2D = ea_v as Node2D
		if ea_n != null and str(ea_n.get("sprite_id")) == "training_wooden_dummy":
			dummies.append(ea_n)
	var gc4_dict: Dictionary = {}
	var lmb_expected_sec: float = AnimClipTiming.get_hit_delay_sec("gu_changqing", "attack_1", 1)
	var lmb_obs_sec: float = -1.0
	if not dummies.is_empty():
		var dummy0: Node2D = dummies[0] as Node2D
		gu.position = dummy0.position + Vector2(-78.0, 12.0)
		gu.call("set_facing", (dummy0.position - gu.position).normalized())
		ctrl.set("combo_step", 0)
		ctrl.set("combo_swing_cd", 0.0)
		ctrl.set("_hitstop_timer", 0.0)
		ctrl.set("_minor_hitstop_cd", 0.0)
		world.call("_sync_all_world_actors_into_3d", DT)
		await process_frame

		var hp_before_lmb: int = int(dummy0.get("hp"))
		var fired: bool = bool(ctrl.call("trigger_lmb_sword_combo", dummy0.position, z_bounds))
		var hitstop_t0: float = float(ctrl.get("_hitstop_timer"))
		var hp_at_t0: int = int(dummy0.get("hp"))
		var hit_sec_obs: float = -1.0
		var hitstop_sec_obs: float = -1.0
		if hp_at_t0 < hp_before_lmb:
			hit_sec_obs = 0.0
		if hitstop_t0 > 0.0:
			hitstop_sec_obs = 0.0
		for fi: int in range(1, 30):
			ctrl.call("step_world_and_combat", DT, z_bounds)
			world.call("_sync_all_world_actors_into_3d", DT)
			var cur_t: float = float(fi) * DT
			if hit_sec_obs < 0.0 and int(dummy0.get("hp")) < hp_before_lmb:
				hit_sec_obs = cur_t
			if hitstop_sec_obs < 0.0 and float(ctrl.get("_hitstop_timer")) > 0.0:
				hitstop_sec_obs = cur_t
			if cap_dir != "" and fi == 9:
				var cam_d: Camera2D = world.get("_camera") as Camera2D
				if cam_d != null:
					cam_d.global_position = dummy0.position
					cam_d.reset_smoothing()
				stage.call("sync_camera_2d", dummy0.position, Vector2.ONE)
				await process_frame
				var img_d: Image = root.get_texture().get_image()
				if img_d != null:
					img_d.save_png(cap_dir.path_join("dummy_combo_impact.png"))
		lmb_obs_sec = hit_sec_obs

		# Space pause freeze on pending hit timeline
		ctrl.set("combo_step", 0)
		ctrl.set("combo_swing_cd", 0.0)
		ctrl.set("_hitstop_timer", 0.0)
		ctrl.set("_minor_hitstop_cd", 0.0)
		for _w: int in range(6):
			ctrl.call("step_world_and_combat", DT, z_bounds)
		var hp_before_pause: int = int(dummy0.get("hp"))
		ctrl.call("trigger_lmb_sword_combo", dummy0.position, z_bounds)
		ctrl.set("tactical_paused", true)
		for _pf: int in range(25):
			ctrl.call("step_world_and_combat", DT, z_bounds)
		var hp_during_pause: int = int(dummy0.get("hp"))
		ctrl.set("tactical_paused", false)
		for _uf: int in range(20):
			ctrl.call("step_world_and_combat", DT, z_bounds)
		var hp_after_unpause: int = int(dummy0.get("hp"))

		var lmb_min_s: float = float(th_c4.get("lmb_hit_min_sec", 0.10))
		var lmb_max_s: float = float(th_c4.get("lmb_hit_max_sec", 0.24))
		gc4_dict = {
			"lmb_fired": fired,
			"hitstop_at_t0": hitstop_t0,
			"damaged_at_t0": hp_at_t0 < hp_before_lmb,
			"hit_sec_expected": snappedf(lmb_expected_sec, 0.001),
			"hit_sec_observed": snappedf(hit_sec_obs, 0.001),
			"hitstop_sec_observed": snappedf(hitstop_sec_obs, 0.001),
			"pause_froze_pending_hit": (hp_during_pause == hp_before_pause and hp_after_unpause < hp_before_pause),
		}
		if hitstop_t0 > 0.0 or hp_at_t0 < hp_before_lmb:
			var msg_t0 := "G-C4: LMB melee resolved/hitstopped at t=0.0 instead of contact_u impact frame (hitstop_t0=%.4f, dmg_t0=%s)" % [hitstop_t0, str(hp_at_t0 < hp_before_lmb)]
			all_failures.append(msg_t0)
			if phase_filter in ["all", "pr2_r1", "pr2_r1_1", "pr3_r2", "pr4_r3"]:
				phase_failures.append(msg_t0)
		elif hit_sec_obs < lmb_min_s or hit_sec_obs > lmb_max_s:
			var msg_hs := "G-C4: LMB impact sec out of [%.2f, %.2f]s window (got %.3fs)" % [lmb_min_s, lmb_max_s, hit_sec_obs]
			all_failures.append(msg_hs)
			if phase_filter in ["all", "pr2_r1", "pr2_r1_1", "pr3_r2", "pr4_r3"]:
				phase_failures.append(msg_hs)
		if not bool(gc4_dict["pause_froze_pending_hit"]):
			var msg_pf := "G-C4: Space tactical pause did not freeze pending melee hit cleanly"
			all_failures.append(msg_pf)
			if phase_filter in ["all", "pr2_r1", "pr2_r1_1", "pr3_r2", "pr4_r3"]:
				phase_failures.append(msg_pf)

	# =========================================================================
	# Switch to cangmu_cave for Boss G-C1, G-C2, G-C3(mouth), G-C4(Q), G-C4+, G-C5, G-C5+, G-C6, G-C10, G-C11
	# =========================================================================
	world.call("load_zone", "cangmu_cave", "cave_west_entry", false)
	for _i2: int in range(2):
		await process_frame
	world.set_physics_process(false)
	if is_headless:
		stage.set("_headless_mode", false)
		var empty_l2: Array[Dictionary] = []
		stage.call("build_zone_3d", "cangmu_cave", empty_l2)
		await process_frame

	p_dict = ctrl.get("party_actors") as Dictionary
	gu = p_dict.get("gu_changqing") as Node2D
	var shen: Node2D = p_dict.get("shen_qinghe") as Node2D
	var pei: Node2D = p_dict.get("pei_zhao") as Node2D
	var boss: Node2D = null
	for ea_v2: Variant in (ctrl.get("enemy_actors") as Array):
		var ea2: Node2D = ea_v2 as Node2D
		if ea2 != null and bool(ea2.get("is_boss")):
			boss = ea2
			break
	if boss == null:
		boss = ctrl.call("spawn_enemy_unit", "mist_wolf_king", Vector2(1820.0, 680.0), "boss_wolf_king") as Node2D

	var altar_pos := Vector2(1740.0, 680.0)
	gu.position = altar_pos
	gu.call("set_facing", Vector2(1.0, 0.0))
	if shen != null:
		shen.position = altar_pos + Vector2(-95.0, 28.0)
		shen.set("is_assist_standby", false)
	if pei != null:
		pei.position = altar_pos + Vector2(-45.0, -52.0)
		pei.set("is_assist_standby", false)
	boss.position = altar_pos + Vector2(165.0, 0.0)
	boss.call("set_facing", Vector2(-1.0, 0.0))
	var cam: Camera2D = world.get("_camera") as Camera2D
	if cam != null:
		cam.global_position = altar_pos + Vector2(60.0, 0.0)
		cam.reset_smoothing()
	stage.call("sync_camera_2d", altar_pos + Vector2(60.0, 0.0), Vector2.ONE)
	# Converge Boss 3D yaw cleanly before measuring de-circularized independent mouth socket (TA-12 ③)
	for _cv: int in range(42):
		world.call("_sync_all_world_actors_into_3d", DT)
	await process_frame
	await process_frame

	# G-C3 (Part 2): De-circularized Wolf King 3D mouth socket vs independent skeleton bone projection
	var boss_a3: Node3D = stage.call("ensure_actor_3d", boss, 1.55) as Node3D
	var gu_a3: Node3D = stage.call("ensure_actor_3d", gu, 1.0) as Node3D
	var mouth_sock_2d: Vector2 = boss.call("get_vfx_origin_world", "mouth") as Vector2
	var chest_sock_2d: Vector2 = boss.call("get_vfx_origin_world", "chest") as Vector2
	var boss_qrig: TripoQuadrupedRig3D = boss_a3.get("quad_rig") as TripoQuadrupedRig3D
	var boss_mouth_err_px: float = 999.0
	var mouth_above_chest_px: float = -999.0
	if boss_qrig != null:
		var indep_mouth_3d: Vector3 = boss_qrig.get_independent_mouth_world()
		var indep_mouth_2d: Vector2 = stage.call("pos_3d_to_2d", indep_mouth_3d) as Vector2
		boss_mouth_err_px = mouth_sock_2d.distance_to(indep_mouth_2d)
		mouth_above_chest_px = chest_sock_2d.y - mouth_sock_2d.y

	var c3_elev_max: float = float(th_c3.get("elev_err_max_m", 0.05))
	var c3_yaw_max: float = float(th_c3.get("yaw_err_max_deg", 2.0))
	var c3_mouth_max: float = float(th_c3.get("boss_mouth_err_max_px", 14.0))
	var c3_above_min: float = float(th_c3.get("boss_mouth_above_chest_min_px", 1.0))
	var gc3_pass: bool = (
		slash_elev_err_m <= c3_elev_max
		and slash_yaw_err_deg <= c3_yaw_max
		and assist_elev_err_m <= c3_elev_max
		and boss_mouth_err_px <= c3_mouth_max
		and mouth_above_chest_px >= c3_above_min
	)
	report["gates"]["G_C3_sockets_elev_yaw"] = {
		"bridge_height_m": snappedf(bridge_h, 0.001),
		"live_sword_tip_y_m": snappedf(live_tip_y, 0.001),
		"slash_y_m": snappedf(slash_y, 0.001),
		"slash_elev_err_m": snappedf(slash_elev_err_m, 0.0001),
		"slash_yaw_err_deg": snappedf(slash_yaw_err_deg, 0.001),
		"assist_elev_err_m": snappedf(assist_elev_err_m, 0.0001),
		"boss_mouth_sock_2d": [snappedf(mouth_sock_2d.x, 0.1), snappedf(mouth_sock_2d.y, 0.1)],
		"boss_chest_sock_2d": [snappedf(chest_sock_2d.x, 0.1), snappedf(chest_sock_2d.y, 0.1)],
		"boss_mouth_above_chest_px": snappedf(mouth_above_chest_px, 0.1),
		"boss_mouth_err_px": snappedf(boss_mouth_err_px, 0.1),
		"decircularized_independent_bone": true,
		"pass": gc3_pass,
	}
	if not gc3_pass:
		var msg_c3 := "G-C3 failed: slash_elev=%.4fm (<=%.2f), slash_yaw=%.2fdeg (<=%.1f), assist_elev=%.4fm, boss_mouth_err=%.1fpx (<=%.1f), mouth_above_chest=%.1fpx (>=%.1f)" % [
			slash_elev_err_m, c3_elev_max, slash_yaw_err_deg, c3_yaw_max, assist_elev_err_m, boss_mouth_err_px, c3_mouth_max, mouth_above_chest_px, c3_above_min
		]
		all_failures.append(msg_c3)
		if phase_filter in ["all", "pr2_r1", "pr2_r1_1", "pr3_r2", "pr4_r3"]:
			phase_failures.append(msg_c3)

	# =========================================================================
	# G-C2: 3D Rim Hit-Flash Connectivity & Anti-Whiteout Cap (AB-17 ④)
	# =========================================================================
	var c2_min: float = float(th_c2.get("hit_flash_peak_min", 0.45))
	var c2_max: float = float(th_c2.get("hit_flash_peak_max", 0.60))
	var c2_dec_max: float = float(th_c2.get("hit_flash_decayed_max", 0.05))
	var c2_dec_win: float = float(th_c2.get("hit_flash_decay_window_sec", 0.16))
	var c2_rm_max: float = float(th_c2.get("hit_flash_reduced_motion_max", 0.001))

	# Pass 1.0 strength explicitly to verify hard rim-cap clamp <= 0.60, plus default 0.08s duration!
	boss.call("trigger_hit_flash", 0.08, 1.0, "fire")
	gu.call("trigger_hit_flash", 0.08, 0.56, "metal")
	world.call("_sync_all_world_actors_into_3d", DT)
	await process_frame
	var gu_hf_peak: float = _read_3d_hit_flash(gu_a3)
	var boss_hf_peak: float = _read_3d_hit_flash(boss_a3)
	var decay_steps: int = maxi(1, int(ceil(c2_dec_win / DT)))
	for _df: int in range(decay_steps):
		gu.call("step_visuals", DT, DT, false)
		boss.call("step_visuals", DT, DT, false)
		world.call("_sync_all_world_actors_into_3d", DT)
	var gu_hf_decayed: float = _read_3d_hit_flash(gu_a3)
	var boss_hf_decayed: float = _read_3d_hit_flash(boss_a3)
	sm_n.set("reduced_motion", true)
	boss.call("trigger_hit_flash", 0.08, 0.56)
	world.call("_sync_all_world_actors_into_3d", DT)
	var boss_hf_reduced: float = _read_3d_hit_flash(boss_a3)
	sm_n.set("reduced_motion", false)

	var gc2_pass: bool = (
		gu_hf_peak >= c2_min and gu_hf_peak <= c2_max
		and boss_hf_peak >= c2_min and boss_hf_peak <= c2_max
		and gu_hf_decayed <= c2_dec_max
		and boss_hf_decayed <= c2_dec_max
		and boss_hf_reduced <= c2_rm_max
	)
	report["gates"]["G_C2_3d_hit_flash"] = {
		"gu_3d_hit_flash_peak": snappedf(gu_hf_peak, 0.001),
		"boss_3d_hit_flash_peak": snappedf(boss_hf_peak, 0.001),
		"gu_3d_hit_flash_decayed": snappedf(gu_hf_decayed, 0.001),
		"boss_3d_hit_flash_decayed": snappedf(boss_hf_decayed, 0.001),
		"boss_3d_hit_flash_reduced_motion": snappedf(boss_hf_reduced, 0.001),
		"pass": gc2_pass,
	}
	if not gc2_pass:
		var msg_c2 := "G-C2 failed: gu_peak=%.3f, boss_peak=%.3f (need [%.2f, %.2f]), decayed=(%.3f, %.3f), reduced=%.3f" % [
			gu_hf_peak, boss_hf_peak, c2_min, c2_max, gu_hf_decayed, boss_hf_decayed, boss_hf_reduced
		]
		all_failures.append(msg_c2)
		if phase_filter in ["all", "pr2_r1", "pr2_r1_1", "pr3_r2", "pr4_r3"]:
			phase_failures.append(msg_c2)

	# =========================================================================
	# G-C4 (Part 2): Instant Q Interrupt <= 50ms
	# =========================================================================
	var unit_states: Dictionary = ctrl.get("unit_states") as Dictionary
	var u_gu_q: Dictionary = unit_states.get("gu_changqing", {}) as Dictionary
	u_gu_q["cooldowns"] = {}
	u_gu_q["gcd_timer"] = 0.0
	gu.set("mp", int(gu.get("max_mp")))
	var eu_b: Dictionary = unit_states.get(boss.get("actor_id"), {}) as Dictionary
	var sk_roar: Dictionary = ddb_n.call("get_skill", "sk_boss_roar_miasma") as Dictionary
	ctrl.call("_start_enemy_cast", eu_b, boss, "sk_boss_roar_miasma", sk_roar, gu)
	var q_ok: bool = bool(ctrl.call("_try_trigger_companion_assist", "Q"))
	var boss_still_casting: bool = bool(boss.get("is_casting"))
	gc4_dict["q_assist_triggered"] = q_ok
	gc4_dict["q_instant_interrupted"] = (q_ok and not boss_still_casting)
	var lmb_min_s2: float = float(th_c4.get("lmb_hit_min_sec", 0.10))
	var lmb_max_s2: float = float(th_c4.get("lmb_hit_max_sec", 0.24))
	gc4_dict["pass"] = (
		not bool(gc4_dict.get("damaged_at_t0", true))
		and float(gc4_dict.get("hitstop_at_t0", 1.0)) <= 0.0001
		and float(gc4_dict.get("hit_sec_observed", -1.0)) >= lmb_min_s2
		and float(gc4_dict.get("hit_sec_observed", 9.0)) <= lmb_max_s2
		and bool(gc4_dict.get("pause_froze_pending_hit", false))
		and bool(gc4_dict["q_instant_interrupted"])
	)
	report["gates"]["G_C4_hit_u_and_interrupt"] = gc4_dict
	if not bool(gc4_dict["q_instant_interrupted"]):
		var msg_q := "G-C4: Q interrupt did not interrupt Boss cast instantaneously (<50ms)"
		all_failures.append(msg_q)
		if phase_filter in ["all", "pr2_r1", "pr2_r1_1", "pr3_r2", "pr4_r3"]:
			phase_failures.append(msg_q)

	# =========================================================================
	# G-C4+: Full SSOT Skill Audit + Live PendingHitTimeline Sync (CB-12 ②–⑤)
	# =========================================================================
	var c4p_light_ms: float = float(th_c4p.get("light_sync_err_max_ms", 17.0))
	var c4p_heavy_ms: float = float(th_c4p.get("heavy_ult_sync_err_max_ms", 33.0))
	var c4p_wins: Dictionary = th_c4p.get("windows_sec", {}) as Dictionary
	var skills_map: Dictionary = ddb_n.get("skills") as Dictionary
	var skill_ssot_violations: Array[String] = []
	var skills_audited: int = 0
	for sk_id_v: Variant in skills_map.keys():
		var sk_id: String = str(sk_id_v)
		var sdef: Dictionary = skills_map[sk_id] as Dictionary
		skills_audited += 1
		if sdef.has("hit_delay_sec"):
			skill_ssot_violations.append("%s still contains forbidden hit_delay_sec" % sk_id)
		var ast: String = str(sdef.get("anim_state", ""))
		if ast == "":
			skill_ssot_violations.append("%s missing anim_state" % sk_id)
			continue
		var owner_id: String = _owner_for_skill_id(sk_id)
		if not AnimClipTiming.has_role_action_timing(owner_id, ast, 1):
			skill_ssot_violations.append("%s (%s:%s) missing AnimClipTiming entry" % [sk_id, owner_id, ast])
			continue
		var tcfg: Dictionary = AnimClipTiming.get_role_action_timing(owner_id, ast, 1)
		var wcls: String = str(tcfg.get("window_class", ""))
		var d0: float = AnimClipTiming.get_hit_delay_sec(owner_id, ast, 1)
		if wcls == "player_light":
			var rng: Array = c4p_wins.get("player_light", [0.12, 0.20]) as Array
			if d0 < float(rng[0]) - 0.001 or d0 > float(rng[1]) + 0.001:
				skill_ssot_violations.append("%s (%s) delay=%.3fs outside player_light %s" % [sk_id, ast, d0, str(rng)])
		elif wcls == "player_heavy":
			var rng2: Array = c4p_wins.get("player_heavy", [0.28, 0.40]) as Array
			if d0 < float(rng2[0]) - 0.001 or d0 > float(rng2[1]) + 0.001:
				skill_ssot_violations.append("%s (%s) delay=%.3fs outside player_heavy %s" % [sk_id, ast, d0, str(rng2)])
		elif wcls == "player_ult":
			var rng3: Array = c4p_wins.get("player_ult", [0.35, 0.50]) as Array
			if d0 < float(rng3[0]) - 0.001 or d0 > float(rng3[1]) + 0.001:
				skill_ssot_violations.append("%s (%s) delay=%.3fs outside player_ult %s" % [sk_id, ast, d0, str(rng3)])
		elif wcls == "instant_snap":
			var imax: float = float(c4p_wins.get("instant_snap_max", 0.05))
			if d0 > imax + 0.001:
				skill_ssot_violations.append("%s (%s) delay=%.3fs exceeds instant_snap_max=%.3f" % [sk_id, ast, d0, imax])
		elif wcls == "boss_post_cast":
			var rng4: Array = c4p_wins.get("boss_post_cast_windup", [0.25, 0.35]) as Array
			if d0 < float(rng4[0]) - 0.001 or d0 > float(rng4[1]) + 0.001:
				skill_ssot_violations.append("%s (%s) delay=%.3fs outside boss_post_cast %s" % [sk_id, ast, d0, str(rng4)])

	# Live PendingHitTimeline sync measurements across representative archetypes:
	var live_sync_results: Dictionary = {}
	var live_sync_ok: bool = true

	# 1. Gu LMB light (already measured cleanly above)
	var lmb_err_ms: float = absf(lmb_obs_sec - lmb_expected_sec) * 1000.0
	live_sync_results["gu_lmb_light"] = {
		"expected_ms": snappedf(lmb_expected_sec * 1000.0, 0.1),
		"observed_ms": snappedf(lmb_obs_sec * 1000.0, 0.1),
		"err_ms": snappedf(lmb_err_ms, 0.1),
		"limit_ms": c4p_light_ms,
		"pass": lmb_err_ms <= c4p_light_ms,
	}
	if lmb_err_ms > c4p_light_ms:
		live_sync_ok = false

	# Helper closure-like setup: hold enemy/companion interference while stepping isolated skills on Boss
	ctrl.call("set_assist_companion_mode", false)
	boss.set("hp", int(boss.get("max_hp")))
	eu_b["engaged"] = true
	eu_b["casting"] = false
	eu_b["stagger_timer"] = 0.0
	eu_b["attack_timer"] = 10.0
	eu_b["cast_cd"] = 10.0
	boss.set("is_casting", false)
	boss.set("stagger_timer", 0.0)
	for pid_h: String in ["gu_changqing", "shen_qinghe", "pei_zhao"]:
		var pu_h: Dictionary = unit_states.get(pid_h, {}) as Dictionary
		pu_h["attack_timer"] = 10.0
		pu_h["gcd_timer"] = 10.0
		pu_h["cooldowns"] = {}
	(ctrl.get("_pending_hits") as Array).clear()

	# 2. Gu heavy skill (sk_gu_earth_cleave)
	var cleave_exp_s: float = AnimClipTiming.get_hit_delay_sec("gu_changqing", "skill_cleave", 1)
	(unit_states["gu_changqing"] as Dictionary)["gcd_timer"] = 0.0
	gu.set("mp", int(gu.get("max_mp")))
	gu.position = boss.position + Vector2(-95.0, 0.0)
	var bhp_before: int = int(boss.get("hp"))
	ctrl.set("_hitstop_timer", 0.0)
	ctrl.set("_minor_hitstop_cd", 0.0)
	ctrl.call("_try_execute_party_skill", "gu_changqing", "sk_gu_earth_cleave", boss.get("actor_id"), true)
	var cleave_obs_s: float = -1.0
	for fi_c: int in range(1, 50):
		ctrl.call("step_world_and_combat", DT, z_bounds)
		if cleave_obs_s < 0.0 and int(boss.get("hp")) < bhp_before:
			cleave_obs_s = float(fi_c) * DT
			break
	var cleave_err_ms: float = absf(cleave_obs_s - cleave_exp_s) * 1000.0
	live_sync_results["gu_heavy_cleave"] = {
		"expected_ms": snappedf(cleave_exp_s * 1000.0, 0.1),
		"observed_ms": snappedf(cleave_obs_s * 1000.0, 0.1),
		"err_ms": snappedf(cleave_err_ms, 0.1),
		"limit_ms": c4p_heavy_ms,
		"pass": cleave_obs_s > 0.0 and cleave_err_ms <= c4p_heavy_ms,
	}
	if not bool((live_sync_results["gu_heavy_cleave"] as Dictionary)["pass"]):
		live_sync_ok = false

	# 3. Pei multi-hit flurry (sk_pei_starfall_blade -> pei_flurry 3 hits!)
	(ctrl.get("_pending_hits") as Array).clear()
	ctrl.set("_hitstop_timer", 0.0)
	ctrl.set("_minor_hitstop_cd", 0.0)
	for pid_h2: String in ["gu_changqing", "shen_qinghe", "pei_zhao"]:
		var pu_h2: Dictionary = unit_states.get(pid_h2, {}) as Dictionary
		pu_h2["attack_timer"] = 10.0
		pu_h2["gcd_timer"] = 10.0
		pu_h2["cooldowns"] = {}
	eu_b["attack_timer"] = 10.0
	eu_b["cast_cd"] = 10.0
	eu_b["mother_seal_element"] = ""
	eu_b["mother_seal_timer"] = 0.0
	eu_b["ward_current"] = float(eu_b.get("ward_max", 450.0))
	boss.set("mother_seal_element", "")
	boss.set("mother_seal_timer", 0.0)
	boss.set("ward_current", float(eu_b.get("ward_max", 450.0)))
	boss.set("hp", int(boss.get("max_hp")))
	if pei != null:
		pei.position = boss.position + Vector2(-88.0, -10.0)
		pei.set("mp", int(pei.get("max_mp")))
		(unit_states["pei_zhao"] as Dictionary)["gcd_timer"] = 0.0
		var flurry_exp: Array[float] = AnimClipTiming.get_hit_delays_sec("pei_zhao", "pei_flurry", 1)
		var flurry_obs: Array[float] = []
		var prev_bhp: int = int(boss.get("hp"))
		ctrl.call("_try_execute_party_skill", "pei_zhao", "sk_pei_flash_flurry", boss.get("actor_id"), false)
		# CB-15 lowered BASE_GCD_SEC to 0.75s (< 1.15s capture loop); re-hold AI GCD so Pei does not auto-cast a 2nd skill mid-probe
		(unit_states["pei_zhao"] as Dictionary)["gcd_timer"] = 10.0
		for fi_f: int in range(1, 70):
			ctrl.call("step_world_and_combat", DT, z_bounds)
			var cur_bhp: int = int(boss.get("hp"))
			if cur_bhp < prev_bhp:
				flurry_obs.append(float(fi_f) * DT)
				prev_bhp = cur_bhp
		var flurry_max_err_ms: float = 999.0
		if flurry_obs.size() == flurry_exp.size() and flurry_exp.size() >= 3:
			flurry_max_err_ms = 0.0
			for hi: int in range(flurry_exp.size()):
				flurry_max_err_ms = maxf(flurry_max_err_ms, absf(flurry_obs[hi] - flurry_exp[hi]) * 1000.0)
		live_sync_results["pei_flurry_3hit"] = {
			"expected_hits_ms": flurry_exp.map(func(x: float) -> float: return snappedf(x * 1000.0, 0.1)),
			"observed_hits_ms": flurry_obs.map(func(x: float) -> float: return snappedf(x * 1000.0, 0.1)),
			"max_err_ms": snappedf(flurry_max_err_ms, 0.1),
			"limit_ms": c4p_heavy_ms,
			"pass": (flurry_obs.size() == flurry_exp.size() and flurry_max_err_ms <= c4p_heavy_ms),
		}
		if not bool((live_sync_results["pei_flurry_3hit"] as Dictionary)["pass"]):
			live_sync_ok = false

	# 4. Boss post-cast final windup (sk_boss_fan_pounce -> wolf_pounce contact_u + telegraph held)
	(ctrl.get("_pending_hits") as Array).clear()
	ctrl.set("_hitstop_timer", 0.0)
	ctrl.set("_minor_hitstop_cd", 0.0)
	for pid_h3: String in ["gu_changqing", "shen_qinghe", "pei_zhao"]:
		var pu_h3: Dictionary = unit_states.get(pid_h3, {}) as Dictionary
		pu_h3["attack_timer"] = 10.0
		pu_h3["gcd_timer"] = 10.0
		pu_h3["shield"] = 0.0
	eu_b["attack_timer"] = 10.0
	eu_b["cast_cd"] = 10.0
	gu.set("hp", int(gu.get("max_hp")))
	gu.set("shield", 0.0)
	gu.position = boss.position + Vector2(-115.0, 0.0)
	var sk_pounce: Dictionary = ddb_n.call("get_skill", "sk_boss_fan_pounce") as Dictionary
	var pounce_exp_s: float = AnimClipTiming.get_hit_delay_sec("boss_mist_wolf_king", "wolf_pounce", 1)
	ctrl.call("_start_enemy_cast", eu_b, boss, "sk_boss_fan_pounce", sk_pounce, gu)
	# Fast-forward cast_progress to 0.5 frames before cast_duration completion
	eu_b["cast_progress"] = maxf(0.0, float(eu_b.get("cast_duration", 1.6)) - DT * 0.5)
	var gu_hp0: int = int(gu.get("hp"))
	ctrl.call("step_world_and_combat", DT, z_bounds) # finishes cast -> schedules post-cast wolf_pounce PendingHit
	var post_cast_dmg_at_t0: bool = (int(gu.get("hp")) < gu_hp0)
	var post_cast_tele_kept: bool = bool(eu_b.get("post_cast_telegraph", false))
	var pounce_obs_s: float = -1.0
	for fi_p: int in range(1, 50):
		ctrl.call("step_world_and_combat", DT, z_bounds)
		if pounce_obs_s < 0.0 and int(gu.get("hp")) < gu_hp0:
			pounce_obs_s = float(fi_p) * DT
			break
	var pounce_err_ms: float = absf(pounce_obs_s - pounce_exp_s) * 1000.0
	live_sync_results["boss_pounce_post_cast"] = {
		"expected_ms": snappedf(pounce_exp_s * 1000.0, 0.1),
		"observed_ms": snappedf(pounce_obs_s * 1000.0, 0.1),
		"err_ms": snappedf(pounce_err_ms, 0.1),
		"dmg_at_cast_end_t0": post_cast_dmg_at_t0,
		"post_cast_telegraph_kept": post_cast_tele_kept,
		"limit_ms": c4p_heavy_ms,
		"pass": (not post_cast_dmg_at_t0 and post_cast_tele_kept and pounce_obs_s > 0.0 and pounce_err_ms <= c4p_heavy_ms),
	}
	if not bool((live_sync_results["boss_pounce_post_cast"] as Dictionary)["pass"]):
		live_sync_ok = false

	# Reset Gu/Boss positions & clean pending hits before G-C1 / G-C5 / G-C6
	(ctrl.get("_pending_hits") as Array).clear()
	gu.position = altar_pos
	gu.set("hp", int(gu.get("max_hp")))
	boss.position = altar_pos + Vector2(165.0, 0.0)
	boss.set("hp", int(boss.get("max_hp")))
	boss.call("set_facing", Vector2(-1.0, 0.0))
	world.call("_sync_all_world_actors_into_3d", DT)

	var gc4p_pass: bool = skill_ssot_violations.is_empty() and live_sync_ok
	report["gates"]["G_C4_plus_timing_ssot"] = {
		"skills_audited": skills_audited,
		"ssot_violations": skill_ssot_violations,
		"live_sync": live_sync_results,
		"pass": gc4p_pass,
	}
	if not gc4p_pass:
		var msg_c4p := "G-C4+ failed: ssot_violations=%d, live_sync_ok=%s" % [skill_ssot_violations.size(), str(live_sync_ok)]
		all_failures.append(msg_c4p)
		if phase_filter in ["all", "pr2_r1_1", "pr3_r2", "pr4_r3"]:
			phase_failures.append(msg_c4p)

	# =========================================================================
	# G-C1: Ground Telegraph / Bagua Must Not Paint Over 3D Actor Torso (PR-3)
	# =========================================================================
	ground_vfx.call("clear_all_fx")
	sky_vfx.call("clear_all_fx")
	var tele_list: Array = ground_vfx.get("active_telegraphs") as Array
	tele_list.append({
		"type": "circle",
		"origin": gu.position,
		"dir": Vector2.RIGHT,
		"radius": 150.0,
		"angle_deg": 360.0,
		"progress": 0.72,
		"interruptible": false,
	})
	ground_vfx.call("spawn_ground_healing_lotus", gu.position, 140.0, 2.0)
	ground_vfx.queue_redraw()
	stage.call("step_stage_3d", DT, DT, gu.position, true, false)
	for _rf: int in range(2):
		await process_frame

	var has_3d_ground_decals: bool = (stage.get("ground_decals_root_3d") != null)
	var torso_2d_overlay_diff: float = 0.0
	if not is_headless:
		var img_with_gvfx: Image = root.get_texture().get_image()
		if cap_dir != "" and img_with_gvfx != null:
			img_with_gvfx.save_png(cap_dir.path_join("ground_telegraph_on_hero.png"))
		ground_vfx.visible = false
		await process_frame
		var img_no_gvfx: Image = root.get_texture().get_image()
		ground_vfx.visible = true
		var scr_gu: Vector2i = _world_to_screen_px(world, gu.position)
		var sc_y: float = float(root.size.y) / 1080.0
		var torso_roi := Rect2i(
			scr_gu.x - int(round(18.0 * sc_y)),
			scr_gu.y - int(round(62.0 * sc_y)),
			maxi(8, int(round(36.0 * sc_y))),
			maxi(12, int(round(52.0 * sc_y)))
		)
		torso_2d_overlay_diff = _measure_roi_mean_diff(img_with_gvfx, img_no_gvfx, torso_roi)

	var c1_diff_max: float = float(th_c1.get("torso_2d_overlay_diff_max_255", 0.5))
	var gc1_pass: bool = has_3d_ground_decals and (torso_2d_overlay_diff <= c1_diff_max)
	report["gates"]["G_C1_ground_under_actors"] = {
		"has_3d_ground_decals_root": has_3d_ground_decals,
		"torso_2d_overlay_diff_255": snappedf(torso_2d_overlay_diff, 0.01),
		"pass": gc1_pass,
	}
	if not gc1_pass:
		var msg_c1 := "G-C1 failed: has_3d_ground_decals=%s, 2D ground_vfx overpainted actor torso by %.2f/255" % [str(has_3d_ground_decals), torso_2d_overlay_diff]
		all_failures.append(msg_c1)
		if phase_filter in ["all", "pr3_r2", "pr4_r3"]:
			phase_failures.append(msg_c1)

	# =========================================================================
	# G-C5 & G-C5+ & G-C10: Role-Distinct Clips, 0 Fallbacks, Cross-Role 3D Traj, 60Hz Foot-Lock
	# =========================================================================
	var role_clips: Dictionary = {}
	var role_distinct_ok: bool = true
	var rig_cache: Dictionary = {}
	var spawned_temp_rigs: Array[Node] = []
	for role_id_n: String in [
		"gu_changqing", "shen_qinghe", "pei_zhao",
		"enemy_rogue_cultivator", "enemy_miasma_shaman", "enemy_wood_golem",
	]:
		var trig_t: TripoCharacterRig3D = TripoRigMod.new()
		root.add_child(trig_t)
		if trig_t.setup_humanoid(role_id_n):
			rig_cache[role_id_n] = trig_t
		spawned_temp_rigs.append(trig_t)

	for rcheck: Array in [
		["gu_changqing", "skill_thrust"],
		["gu_changqing", "skill_ult"],
		["gu_changqing", "sword_seal_snap"],
		["gu_changqing", "sword_guard_stance"],
		["shen_qinghe", "herb_field_kneel"],
		["shen_qinghe", "needle_heal_point"],
		["shen_qinghe", "lotus_cast_release"],
		["pei_zhao", "pei_thrust"],
		["pei_zhao", "pei_whirl"],
		["pei_zhao", "pei_flurry"],
		["pei_zhao", "pei_starfall_ult"],
		["enemy_rogue_cultivator", "rogue_ambush_strike"],
		["enemy_miasma_shaman", "shaman_bolt_release"],
		["enemy_wood_golem", "golem_slam"],
	]:
		var sid_r: String = str(rcheck[0])
		var st_r: String = str(rcheck[1])
		var trig_r: TripoCharacterRig3D = rig_cache.get(sid_r, null) as TripoCharacterRig3D
		var clip_id: String = str(trig_r.call("_peek_target_clip_id", st_r, 1, false)) if trig_r != null else ""
		var key_r: String = "%s:%s" % [sid_r, st_r]
		role_clips[key_r] = clip_id
		if clip_id == "" or clip_id == "slash" or clip_id == "idle" or clip_id == "wuxia/sword_idle" or clip_id == "wuxia/sword_slash_1":
			role_distinct_ok = false

	# G-C5+: Cross-role normalized 3D trajectory differentiation (>= 0.12m)
	var gu_rig_clean: TripoCharacterRig3D = rig_cache.get("gu_changqing", null) as TripoCharacterRig3D
	var pei_rig_clean: TripoCharacterRig3D = rig_cache.get("pei_zhao", null) as TripoCharacterRig3D
	var shen_rig_clean: TripoCharacterRig3D = rig_cache.get("shen_qinghe", null) as TripoCharacterRig3D
	var golem_rig_clean: TripoCharacterRig3D = rig_cache.get("enemy_wood_golem", null) as TripoCharacterRig3D

	var traj_pairs: Dictionary = {}
	var c5p_traj_min: float = float(th_c5p.get("cross_role_traj_mean_diff_min_m", 0.12))
	var traj_all_ok: bool = true
	for tpair: Array in [
		["gu_thrust_vs_pei_thrust", gu_rig_clean, "skill_thrust", pei_rig_clean, "pei_thrust"],
		["gu_sweep_vs_pei_whirl", gu_rig_clean, "skill_sweep", pei_rig_clean, "pei_whirl"],
		["gu_ult_vs_pei_ult", gu_rig_clean, "skill_ult", pei_rig_clean, "pei_starfall_ult"],
	]:
		var pname: String = str(tpair[0])
		var tr_a: Dictionary = _sample_normalized_tip_and_hand_traj(tpair[1] as TripoCharacterRig3D, str(tpair[2]), 24)
		var tr_b: Dictionary = _sample_normalized_tip_and_hand_traj(tpair[3] as TripoCharacterRig3D, str(tpair[4]), 24)
		var h_diff: float = _traj_mean_dist(tr_a["hand"] as Array, tr_b["hand"] as Array)
		var t_diff: float = _traj_mean_dist(tr_a["tip"] as Array, tr_b["tip"] as Array)
		var eff_diff: float = maxf(h_diff, t_diff)
		var p_ok: bool = eff_diff >= c5p_traj_min
		if not p_ok:
			traj_all_ok = false
		traj_pairs[pname] = {
			"hand_mean_diff_m": snappedf(h_diff, 0.001),
			"tip_mean_diff_m": snappedf(t_diff, 0.001),
			"effective_diff_m": snappedf(eff_diff, 0.001),
			"pass": p_ok,
		}

	# G-C10: 60Hz Live Foot-Lock Consistency on Stepping Clips
	var c10_drift_max: float = float(th_c10.get("foot_lock_world_drift_max_mm", 5.0))
	var c10_move_th: float = float(th_c10.get("foot_unlock_key_move_threshold_mm", 5.0))
	var foot_lock_clips: Dictionary = {}
	var c10_max_drift_mm: float = 0.0
	var c10_all_ok: bool = true
	for fl_check: Array in [
		["gu_changqing:skill_thrust", gu_rig_clean, "skill_thrust"],
		["gu_changqing:skill_cleave", gu_rig_clean, "skill_cleave"],
		["pei_zhao:pei_thrust", pei_rig_clean, "pei_thrust"],
		["pei_zhao:pei_whirl", pei_rig_clean, "pei_whirl"],
		["shen_qinghe:herb_field_kneel", shen_rig_clean, "herb_field_kneel"],
		["enemy_wood_golem:golem_slam", golem_rig_clean, "golem_slam"],
	]:
		var fl_name: String = str(fl_check[0])
		var fl_res: Dictionary = _check_foot_lock_60hz(fl_check[1] as TripoCharacterRig3D, str(fl_check[2]), c10_drift_max, c10_move_th)
		foot_lock_clips[fl_name] = fl_res
		c10_max_drift_mm = maxf(c10_max_drift_mm, float(fl_res["max_locked_drift_mm"]))
		if not bool(fl_res["pass"]):
			c10_all_ok = false

	for tr_tmp: Node in spawned_temp_rigs:
		tr_tmp.queue_free()

	# Quadruped G-C5 (hit recoil >= 8.0°) & G-C11 (windup separation >= 18.0° + pounce lift >= 0.35 & no run base)
	var qrig_t: TripoQuadrupedRig3D = TripoQuadMod.new()
	root.add_child(qrig_t)
	qrig_t.setup_quadruped("boss_mist_wolf_king")
	var quad_hit_deg: float = 0.0
	var windup_pose_dist_deg: float = 0.0
	var pounce_max_lift_ratio: float = 0.0
	var pounce_used_run_base: bool = false

	if qrig_t.skeleton != null:
		var bcnt_q: int = qrig_t.skeleton.get_bone_count()
		# G-C5: hit recoil steady-state angle range
		qrig_t.step_rig("idle", 0.0, DT, 1, 0.0, 1.0, 0.0)
		var ref_rots: Array[Quaternion] = []
		for fi_q: int in range(45):
			var t_q: float = float(fi_q) * DT
			qrig_t.step_rig("hit", t_q, DT, 1, 0.0, 1.0, 0.0)
			if fi_q == 12:
				ref_rots.resize(bcnt_q)
				for bi: int in range(bcnt_q):
					ref_rots[bi] = qrig_t.skeleton.get_bone_pose_rotation(bi)
			elif fi_q > 12:
				for bi2: int in range(bcnt_q):
					var q_cur: Quaternion = qrig_t.skeleton.get_bone_pose_rotation(bi2)
					var d_deg: float = rad_to_deg(ref_rots[bi2].angle_to(q_cur))
					if d_deg > quad_hit_deg:
						quad_hit_deg = d_deg

		# G-C11 (Part 1): wolf_pounce_windup vs wolf_roar_windup steady-state bone rotation distance
		var pounce_wu_rots: Array[Quaternion] = []
		pounce_wu_rots.resize(bcnt_q)
		for fi_w1: int in range(30):
			qrig_t.step_rig("wolf_pounce_windup", float(fi_w1) * DT, DT, 1, 0.0, 1.0, 0.0)
		for bi_w1: int in range(bcnt_q):
			pounce_wu_rots[bi_w1] = qrig_t.skeleton.get_bone_pose_rotation(bi_w1)

		for fi_w2: int in range(30):
			qrig_t.step_rig("wolf_roar_windup", float(fi_w2) * DT, DT, 1, 0.0, 1.0, 0.0)
		for bi_w2: int in range(bcnt_q):
			var r_wu2: Quaternion = qrig_t.skeleton.get_bone_pose_rotation(bi_w2)
			var w_deg: float = rad_to_deg(pounce_wu_rots[bi_w2].angle_to(r_wu2))
			if w_deg > windup_pose_dist_deg:
				windup_pose_dist_deg = w_deg

		# G-C11 (Part 2): wolf_pounce airborne root lift >= 0.35 * hip_h & zero run-loop base
		var p_vdur: float = AnimClipTiming.get_visual_duration("boss_mist_wolf_king", "wolf_pounce", 1)
		var p_steps: int = maxi(24, int(ceil(p_vdur / DT)))
		for fi_jp: int in range(p_steps):
			qrig_t.step_rig("wolf_pounce", float(fi_jp) * DT, DT, 1, 0.0, 1.0, 0.0)
			pounce_max_lift_ratio = maxf(pounce_max_lift_ratio, qrig_t.get_current_root_lift_ratio())
			if qrig_t.is_using_run_loop_base():
				pounce_used_run_base = true

	qrig_t.queue_free()

	var c5_hit_min: float = float(th_c5.get("quad_hit_steady_min_deg", 8.0))
	var gc5_pass: bool = role_distinct_ok and (quad_hit_deg >= c5_hit_min)
	report["gates"]["G_C5_role_anims_and_quad_hit"] = {
		"role_clips": role_clips,
		"role_distinct_ok": role_distinct_ok,
		"boss_quad_hit_steady_deg": snappedf(quad_hit_deg, 0.01),
		"pass": gc5_pass,
	}
	if not gc5_pass:
		var msg_c5 := "G-C5 failed: role_distinct_ok=%s, boss_quad_hit_steady_deg=%.2fdeg (need >=%.1f)" % [str(role_distinct_ok), quad_hit_deg, c5_hit_min]
		all_failures.append(msg_c5)
		if phase_filter in ["all", "pr2_r1", "pr2_r1_1", "pr3_r2", "pr4_r3"]:
			phase_failures.append(msg_c5)

	var c10_pass: bool = c10_all_ok
	report["gates"]["G_C10_foot_lock_60hz"] = {
		"max_locked_drift_mm": snappedf(c10_max_drift_mm, 0.01),
		"limit_mm": c10_drift_max,
		"clips": foot_lock_clips,
		"pass": c10_pass,
	}
	if not c10_pass:
		var msg_c10 := "G-C10 failed: 60Hz foot-lock max_locked_drift_mm=%.2fmm (limit <=%.1fmm)" % [c10_max_drift_mm, c10_drift_max]
		all_failures.append(msg_c10)
		if phase_filter in ["all", "pr2_r1_1", "pr3_r2", "pr4_r3"]:
			phase_failures.append(msg_c10)

	var c11_wu_min: float = float(th_c11.get("boss_windup_pose_dist_min_deg", 18.0))
	var c11_lift_min: float = float(th_c11.get("boss_pounce_jump_min_hip_ratio", 0.35))
	var gc11_pass: bool = (windup_pose_dist_deg >= c11_wu_min) and (pounce_max_lift_ratio >= c11_lift_min) and (not pounce_used_run_base)
	report["gates"]["G_C11_boss_windup_and_pounce"] = {
		"windup_pose_dist_deg": snappedf(windup_pose_dist_deg, 0.01),
		"windup_min_deg": c11_wu_min,
		"pounce_max_lift_ratio": snappedf(pounce_max_lift_ratio, 0.001),
		"pounce_min_lift_ratio": c11_lift_min,
		"pounce_used_run_loop_base": pounce_used_run_base,
		"pass": gc11_pass,
	}
	if not gc11_pass:
		var msg_c11 := "G-C11 failed: windup_dist=%.2fdeg (>=%.1f), pounce_lift=%.3f (>=%.2f), used_run_base=%s" % [
			windup_pose_dist_deg, c11_wu_min, pounce_max_lift_ratio, c11_lift_min, str(pounce_used_run_base)
		]
		all_failures.append(msg_c11)
		if phase_filter in ["all", "pr2_r1_1", "pr3_r2", "pr4_r3"]:
			phase_failures.append(msg_c11)

	# =========================================================================
	# G-C6: Pooled Dash Afterimages + 2D/3D Dedup + Combat Peak Neon < 0.2% (PR-3)
	# =========================================================================
	var has_afterimage_pool: bool = (stage.get("_afterimage_pool") != null)
	var t_d0: int = Time.get_ticks_usec()
	for di: int in range(5):
		stage.call("spawn_dash_afterimage_3d", altar_pos + Vector2(float(di) * 18.0, 0.0), Vector2.RIGHT, "gu_changqing")
	var dash5_ms: float = float(Time.get_ticks_usec() - t_d0) / 1000.0

	sky_vfx.call("clear_all_fx")
	var u_gu: Dictionary = unit_states.get("gu_changqing", {}) as Dictionary
	u_gu["gcd_timer"] = 0.0
	gu.set("mp", int(gu.get("max_mp")))
	ctrl.call("_try_execute_party_skill", "gu_changqing", "sk_gu_flame_sword", boss.get("actor_id"), true)
	for _cf: int in range(14):
		ctrl.call("step_world_and_combat", DT, z_bounds)
		world.call("_sync_all_world_actors_into_3d", DT)
		stage.call("step_stage_3d", DT, DT, gu.position, true, false)
	await process_frame
	await process_frame

	var active_2d_slashes: int = 0
	for sl_v: Variant in (sky_vfx.get("_slash_pool") as Array):
		if bool((sl_v as Dictionary).get("active", false)):
			active_2d_slashes += 1
	var active_2d_projs: int = 0
	for pr_v: Variant in (sky_vfx.get("_projectile_pool") as Array):
		if bool((pr_v as Dictionary).get("active", false)):
			active_2d_projs += 1

	var neon_pct: float = 0.0
	if not is_headless:
		var img_peak: Image = root.get_texture().get_image()
		neon_pct = _measure_neon_pct(img_peak)
		if cap_dir != "" and img_peak != null:
			img_peak.save_png(cap_dir.path_join("cangmu_boss_combat_peak.png"))

	var c6_dash_max: float = float(th_c6.get("dash_5x_spawn_max_ms", 10.0))
	var c6_neon_max: float = float(th_c6.get("neon_max_pct", 0.20))
	var gc6_pass: bool = has_afterimage_pool and (dash5_ms <= c6_dash_max) and (active_2d_slashes == 0 and active_2d_projs == 0) and (neon_pct < c6_neon_max)
	report["gates"]["G_C6_pool_dedup_gamut"] = {
		"has_afterimage_pool": has_afterimage_pool,
		"dash_5x_spawn_ms": snappedf(dash5_ms, 0.01),
		"active_2d_duplicate_slashes": active_2d_slashes,
		"active_2d_duplicate_projectiles": active_2d_projs,
		"combat_peak_neon_pct": snappedf(neon_pct, 0.001),
		"pass": gc6_pass,
	}
	if not gc6_pass:
		var msg_c6 := "G-C6 failed: pool=%s (5x=%.1fms<=%.1fms), dup_2d_slashes=%d, dup_2d_projs=%d, neon=%.4f%%" % [str(has_afterimage_pool), dash5_ms, c6_dash_max, active_2d_slashes, active_2d_projs, neon_pct]
		all_failures.append(msg_c6)
		if phase_filter in ["all", "pr3_r2", "pr4_r3"]:
			phase_failures.append(msg_c6)

	# =========================================================================
	# G-C5+ Final Tally: 0 Fallbacks across the entire probe run + Trajectory Diff
	# =========================================================================
	var c5p_max_fb: int = int(th_c5p.get("max_fallbacks", 0))
	var fb_cnt: int = AnimClipTiming.fallback_count
	var gc5p_pass: bool = (fb_cnt <= c5p_max_fb) and traj_all_ok
	report["gates"]["G_C5_plus_fallbacks_and_traj"] = {
		"fallback_count": fb_cnt,
		"fallback_log": AnimClipTiming.fallback_log.duplicate(),
		"cross_role_trajectories": traj_pairs,
		"pass": gc5p_pass,
	}
	if not gc5p_pass:
		var msg_c5p := "G-C5+ failed: fallback_count=%d (max=%d, log=%s), traj_all_ok=%s" % [fb_cnt, c5p_max_fb, str(AnimClipTiming.fallback_log), str(traj_all_ok)]
		all_failures.append(msg_c5p)
		if phase_filter in ["all", "pr2_r1_1", "pr3_r2", "pr4_r3"]:
			phase_failures.append(msg_c5p)

	report["failures"] = all_failures
	report["phase_failures"] = phase_failures
	report["overall_pass"] = all_failures.is_empty()
	report["phase_pass"] = phase_failures.is_empty()

	var f_out: FileAccess = FileAccess.open(out_json, FileAccess.WRITE)
	if f_out != null:
		f_out.store_string(JSON.stringify(report, "  ") + "\n")
		f_out.close()

	print("=== COMBAT OVERHAUL PROBE SUMMARY (phase=%s) ===" % phase_filter)
	print(JSON.stringify(report, "  "))

	world.queue_free()
	await process_frame
	if strict_exit and not phase_failures.is_empty():
		quit(1)
	else:
		quit(0)
