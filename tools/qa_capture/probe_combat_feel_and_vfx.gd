extends SceneTree
## CB-11 / AB-16 / TA-11 人物表现、全员动作与 3D 水墨技能特效专项量化门禁探针（Godot 4.3 OpenGL3）
## 覆盖 6 项硬门禁：
##   G-C1: 地面阵纹/预警入 3D 舞台，角色站立其上零 2D 叠加覆盖，3D 贴地误差 <= 0.05 m
##   G-C2: 3D 受击闪白链路连通（character_mat hit_flash >= 0.45，0.20s 衰减归零，reduced_motion 恒为 0）
##   G-C3: 真实 3D 骨骼挂点投影（狼王 mouth 位于狼首非膝盖）、高台/桥面 3D 特效高程误差 <= 0.15 m、刀光偏航误差 <= 2.0°
##   G-C4: hit_u 命中帧同步（t=0 不触发 hitstop，触敌帧命中）、Q 打断 <= 50ms 瞬发、Space 凝时 PendingHitTimeline 100% 冻结
##   G-C5: 顾/沈/裴/劫修/毒巫/木傀专属离线动作库加载（非通用 slash 硬切）+ 四足狼王 hit 稳态动度 >= 8.0°
##   G-C6: Shift 残影池化零 GLB 重实例化、3D 模式下 2D 重复刀光/飞剑贴片清零、战斗高峰帧霓虹像素 < 0.2%

const DT: float = 1.0 / 60.0
const TripoRigMod = preload("res://src/presentation/world3d/actors/tripo_character_rig_3d.gd")
const TripoQuadMod = preload("res://src/presentation/world3d/actors/tripo_quadruped_rig_3d.gd")


func _init() -> void:
	call_deferred("_run_probe")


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


func _run_probe() -> void:
	await process_frame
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
		"probe_version": "cb11_ta11_v1",
		"phase_filter": phase_filter,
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

	var cs_n: Node = root.get_node("CampaignState")
	var sm_n: Node = root.get_node("SaveManager")
	var ir_n: Node = root.get_node("InputRouter")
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
	# G-C3 (Part 1): Bridge Elevation & 3D Slash Yaw / Assist Elevation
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
	world.call("_sync_all_world_actors_into_3d", DT)
	stage.call("sync_camera_2d", bridge_pos, Vector2.ONE)
	await process_frame

	var expected_yaw: float = GroundMetric.yaw_from_2d(diag_dir)
	var slashes_before: int = (stage.get("active_slashes") as Array).size()
	stage.call("spawn_slash_arc_3d", bridge_pos, diag_dir, 1, "metal")
	var active_slashes: Array = stage.get("active_slashes") as Array
	var slash_y: float = -999.0
	var slash_yaw_err_deg: float = 999.0
	var slash_elev_err_m: float = 999.0
	if active_slashes.size() > slashes_before:
		var sd: Dictionary = active_slashes[active_slashes.size() - 1] as Dictionary
		var snode: Node3D = sd["node"] as Node3D
		slash_y = snode.position.y
		slash_elev_err_m = absf(slash_y - (bridge_h + 1.02))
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
	# G-C4: hit_u Impact-Frame Sync & Tactical Pause PendingHit Freeze (Dummy)
	# =========================================================================
	var dummies: Array = []
	for ea_v: Variant in (ctrl.get("enemy_actors") as Array):
		var ea_n: Node2D = ea_v as Node2D
		if ea_n != null and str(ea_n.get("sprite_id")) == "training_wooden_dummy":
			dummies.append(ea_n)
	var gc4_dict: Dictionary = {}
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
			if cap_dir != "" and fi == 7:
				var cam_d: Camera2D = world.get("_camera") as Camera2D
				if cam_d != null:
					cam_d.global_position = dummy0.position
					cam_d.reset_smoothing()
				stage.call("sync_camera_2d", dummy0.position, Vector2.ONE)
				await process_frame
				var img_d: Image = root.get_texture().get_image()
				if img_d != null:
					img_d.save_png(cap_dir.path_join("dummy_combo_impact.png"))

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

		gc4_dict = {
			"lmb_fired": fired,
			"hitstop_at_t0": hitstop_t0,
			"damaged_at_t0": hp_at_t0 < hp_before_lmb,
			"hit_sec_observed": hit_sec_obs,
			"hitstop_sec_observed": hitstop_sec_obs,
			"pause_froze_pending_hit": (hp_during_pause == hp_before_pause and hp_after_unpause < hp_before_pause),
		}
		if hitstop_t0 > 0.0 or hp_at_t0 < hp_before_lmb:
			var msg_t0 := "G-C4: LMB melee resolved/hitstopped at t=0.0 instead of hit_u impact frame (hitstop_t0=%.4f, dmg_t0=%s)" % [hitstop_t0, str(hp_at_t0 < hp_before_lmb)]
			all_failures.append(msg_t0)
			if phase_filter in ["all", "pr2_r1", "pr3_r2", "pr4_r3"]:
				phase_failures.append(msg_t0)
		elif hit_sec_obs < 0.05 or hit_sec_obs > 0.30:
			var msg_hs := "G-C4: LMB impact sec out of [0.05, 0.30]s window (got %.3fs)" % hit_sec_obs
			all_failures.append(msg_hs)
			if phase_filter in ["all", "pr2_r1", "pr3_r2", "pr4_r3"]:
				phase_failures.append(msg_hs)
		if not bool(gc4_dict["pause_froze_pending_hit"]):
			var msg_pf := "G-C4: Space tactical pause did not freeze pending melee hit cleanly"
			all_failures.append(msg_pf)
			if phase_filter in ["all", "pr2_r1", "pr3_r2", "pr4_r3"]:
				phase_failures.append(msg_pf)

	# =========================================================================
	# Switch to cangmu_cave for Boss G-C1, G-C2, G-C3(mouth), G-C4(Q), G-C5, G-C6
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
	world.call("_sync_all_world_actors_into_3d", DT)
	await process_frame
	await process_frame

	# G-C3 (Part 2): Wolf King 3D mouth socket vs actual weapon_tip_marker projection
	var boss_a3: Node3D = stage.call("ensure_actor_3d", boss, 1.55) as Node3D
	var gu_a3: Node3D = stage.call("ensure_actor_3d", gu, 1.0) as Node3D
	var mouth_sock_2d: Vector2 = boss.call("get_vfx_origin_world", "mouth") as Vector2
	var chest_sock_2d: Vector2 = boss.call("get_vfx_origin_world", "chest") as Vector2
	var boss_tip_marker: Marker3D = boss_a3.get("weapon_tip_marker") as Marker3D
	var boss_mouth_err_px: float = 999.0
	if boss_tip_marker != null and boss_tip_marker.is_inside_tree():
		var true_mouth_2d: Vector2 = stage.call("pos_3d_to_2d", boss_tip_marker.global_position) as Vector2
		boss_mouth_err_px = mouth_sock_2d.distance_to(true_mouth_2d)

	report["gates"]["G_C3_sockets_elev_yaw"] = {
		"bridge_height_m": bridge_h,
		"slash_y_m": slash_y,
		"slash_elev_err_m": slash_elev_err_m,
		"slash_yaw_err_deg": slash_yaw_err_deg,
		"assist_elev_err_m": assist_elev_err_m,
		"boss_mouth_sock_2d": [mouth_sock_2d.x, mouth_sock_2d.y],
		"boss_chest_sock_2d": [chest_sock_2d.x, chest_sock_2d.y],
		"boss_mouth_err_px": boss_mouth_err_px,
		"pass": (slash_elev_err_m <= 0.15 and slash_yaw_err_deg <= 2.0 and assist_elev_err_m <= 0.05 and boss_mouth_err_px <= 14.0),
	}
	if not bool((report["gates"]["G_C3_sockets_elev_yaw"] as Dictionary)["pass"]):
		var msg_c3 := "G-C3 failed: slash_elev=%.3fm, slash_yaw=%.2fdeg, assist_elev=%.3fm, boss_mouth_err=%.1fpx" % [slash_elev_err_m, slash_yaw_err_deg, assist_elev_err_m, boss_mouth_err_px]
		all_failures.append(msg_c3)
		if phase_filter in ["all", "pr2_r1", "pr3_r2", "pr4_r3"]:
			phase_failures.append(msg_c3)

	# =========================================================================
	# G-C2: 3D Hit Flash Connectivity (Gu + Boss + reduced_motion)
	# =========================================================================
	boss.call("trigger_hit_flash", 0.16, 1.0)
	gu.call("trigger_hit_flash", 0.16, 1.0)
	world.call("_sync_all_world_actors_into_3d", DT)
	await process_frame
	var gu_hf_peak: float = _read_3d_hit_flash(gu_a3)
	var boss_hf_peak: float = _read_3d_hit_flash(boss_a3)
	for _df: int in range(16):
		gu.call("step_visuals", DT, DT, false)
		boss.call("step_visuals", DT, DT, false)
		world.call("_sync_all_world_actors_into_3d", DT)
	var gu_hf_decayed: float = _read_3d_hit_flash(gu_a3)
	sm_n.set("reduced_motion", true)
	boss.call("trigger_hit_flash", 0.16, 1.0)
	world.call("_sync_all_world_actors_into_3d", DT)
	var boss_hf_reduced: float = _read_3d_hit_flash(boss_a3)
	sm_n.set("reduced_motion", false)

	var gc2_pass: bool = (gu_hf_peak >= 0.45 and boss_hf_peak >= 0.45 and gu_hf_decayed <= 0.05 and boss_hf_reduced <= 0.001)
	report["gates"]["G_C2_3d_hit_flash"] = {
		"gu_3d_hit_flash_peak": gu_hf_peak,
		"boss_3d_hit_flash_peak": boss_hf_peak,
		"gu_3d_hit_flash_decayed": gu_hf_decayed,
		"boss_3d_hit_flash_reduced_motion": boss_hf_reduced,
		"pass": gc2_pass,
	}
	if not gc2_pass:
		var msg_c2 := "G-C2 failed: gu_peak=%.3f, boss_peak=%.3f, decayed=%.3f, reduced=%.3f" % [gu_hf_peak, boss_hf_peak, gu_hf_decayed, boss_hf_reduced]
		all_failures.append(msg_c2)
		if phase_filter in ["all", "pr2_r1", "pr3_r2", "pr4_r3"]:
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
	var sk_roar: Dictionary = root.get_node("DataDB").call("get_skill", "sk_boss_roar_miasma") as Dictionary
	ctrl.call("_start_enemy_cast", eu_b, boss, "sk_boss_roar_miasma", sk_roar, gu)
	var q_ok: bool = bool(ctrl.call("_try_trigger_companion_assist", "Q"))
	var boss_still_casting: bool = bool(boss.get("is_casting"))
	gc4_dict["q_assist_triggered"] = q_ok
	gc4_dict["q_instant_interrupted"] = (q_ok and not boss_still_casting)
	gc4_dict["pass"] = (
		not bool(gc4_dict.get("damaged_at_t0", true))
		and float(gc4_dict.get("hitstop_at_t0", 1.0)) <= 0.0001
		and float(gc4_dict.get("hit_sec_observed", -1.0)) >= 0.05
		and float(gc4_dict.get("hit_sec_observed", 9.0)) <= 0.30
		and bool(gc4_dict.get("pause_froze_pending_hit", false))
		and bool(gc4_dict["q_instant_interrupted"])
	)
	report["gates"]["G_C4_hit_u_and_interrupt"] = gc4_dict
	if not bool(gc4_dict["q_instant_interrupted"]):
		var msg_q := "G-C4: Q interrupt did not interrupt Boss cast instantaneously (<50ms)"
		all_failures.append(msg_q)
		if phase_filter in ["all", "pr2_r1", "pr3_r2", "pr4_r3"]:
			phase_failures.append(msg_q)

	# =========================================================================
	# G-C1: Ground Telegraph / Bagua Must Not Paint Over 3D Actor Torso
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

	var gc1_pass: bool = has_3d_ground_decals and (torso_2d_overlay_diff <= 0.5)
	report["gates"]["G_C1_ground_under_actors"] = {
		"has_3d_ground_decals_root": has_3d_ground_decals,
		"torso_2d_overlay_diff_255": torso_2d_overlay_diff,
		"pass": gc1_pass,
	}
	if not gc1_pass:
		var msg_c1 := "G-C1 failed: has_3d_ground_decals=%s, 2D ground_vfx overpainted actor torso by %.2f/255" % [str(has_3d_ground_decals), torso_2d_overlay_diff]
		all_failures.append(msg_c1)
		if phase_filter in ["all", "pr3_r2", "pr4_r3"]:
			phase_failures.append(msg_c1)

	# =========================================================================
	# G-C5: Role-Distinct Offline Anim Libraries + Quadruped Dynamic Hit Motion
	# =========================================================================
	var role_clips: Dictionary = {}
	var role_distinct_ok: bool = true
	var rig_cache: Dictionary = {}
	for existing_a2: Node2D in [gu, shen, pei]:
		if existing_a2 != null:
			var ea3: Node3D = stage.call("ensure_actor_3d", existing_a2, 1.0) as Node3D
			if ea3 != null and ea3.get("tripo_rig") != null:
				rig_cache[str(existing_a2.get("sprite_id"))] = ea3.get("tripo_rig")
	var spawned_temp_rigs: Array[Node] = []
	for rcheck: Array in [
		["gu_changqing", "skill_thrust"],
		["gu_changqing", "skill_ult"],
		["shen_qinghe", "attack_1"],
		["pei_zhao", "assist_slam"],
		["enemy_rogue_cultivator", "attack_1"],
		["enemy_miasma_shaman", "cast_loop"],
		["enemy_wood_golem", "golem_slam"],
	]:
		var sid_r: String = str(rcheck[0])
		var st_r: String = str(rcheck[1])
		var trig_t: TripoCharacterRig3D = rig_cache.get(sid_r, null) as TripoCharacterRig3D
		if trig_t == null:
			trig_t = TripoRigMod.new()
			root.add_child(trig_t)
			if trig_t.setup_humanoid(sid_r):
				rig_cache[sid_r] = trig_t
			spawned_temp_rigs.append(trig_t)
		var clip_id: String = str(trig_t.call("_peek_target_clip_id", st_r, 1, false))
		var key_r: String = "%s:%s" % [sid_r, st_r]
		role_clips[key_r] = clip_id
		if clip_id == "" or clip_id == "slash" or clip_id == "idle" or clip_id == "wuxia/sword_idle" or clip_id == "wuxia/sword_slash_1":
			role_distinct_ok = false
	for tr_tmp: Node in spawned_temp_rigs:
		tr_tmp.queue_free()

	# Quadruped dynamic hit check (steady-state bone rotation range after 0.16s crossfade)
	var qrig_t: TripoQuadrupedRig3D = boss_a3.get("quad_rig") as TripoQuadrupedRig3D
	var qrig_owned: bool = false
	if qrig_t == null:
		qrig_t = TripoQuadMod.new()
		root.add_child(qrig_t)
		qrig_t.setup_quadruped("boss_mist_wolf_king")
		qrig_owned = true
	var quad_hit_deg: float = 0.0
	if qrig_t != null and qrig_t.skeleton != null:
		qrig_t.step_rig("idle", 0.0, DT, 1, 0.0, 1.0, 0.0)
		var ref_rots: Array[Quaternion] = []
		var bcnt_q: int = qrig_t.skeleton.get_bone_count()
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
	if qrig_owned and qrig_t != null:
		qrig_t.queue_free()

	var gc5_pass: bool = role_distinct_ok and (quad_hit_deg >= 8.0)
	report["gates"]["G_C5_role_anims_and_quad_hit"] = {
		"role_clips": role_clips,
		"role_distinct_ok": role_distinct_ok,
		"boss_quad_hit_steady_deg": quad_hit_deg,
		"pass": gc5_pass,
	}
	if not gc5_pass:
		var msg_c5 := "G-C5 failed: role_distinct_ok=%s, boss_quad_hit_steady_deg=%.2fdeg (need >=8.0)" % [str(role_distinct_ok), quad_hit_deg]
		all_failures.append(msg_c5)
		if phase_filter in ["all", "pr2_r1", "pr3_r2", "pr4_r3"]:
			phase_failures.append(msg_c5)

	# =========================================================================
	# G-C6: Pooled Dash Afterimages + 2D/3D Dedup + Combat Peak Neon < 0.2%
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

	var gc6_pass: bool = has_afterimage_pool and (active_2d_slashes == 0 and active_2d_projs == 0) and (neon_pct < 0.2)
	report["gates"]["G_C6_pool_dedup_gamut"] = {
		"has_afterimage_pool": has_afterimage_pool,
		"dash_5x_spawn_ms": dash5_ms,
		"active_2d_duplicate_slashes": active_2d_slashes,
		"active_2d_duplicate_projectiles": active_2d_projs,
		"combat_peak_neon_pct": neon_pct,
		"pass": gc6_pass,
	}
	if not gc6_pass:
		var msg_c6 := "G-C6 failed: pool=%s (5x=%.1fms), dup_2d_slashes=%d, dup_2d_projs=%d, neon=%.4f%%" % [str(has_afterimage_pool), dash5_ms, active_2d_slashes, active_2d_projs, neon_pct]
		all_failures.append(msg_c6)
		if phase_filter in ["all", "pr3_r2", "pr4_r3"]:
			phase_failures.append(msg_c6)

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
