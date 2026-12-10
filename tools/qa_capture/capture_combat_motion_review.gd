extends SceneTree
## R1.1 / R2 / R3 Combat Character, Action & 3D Ink VFX Visual Review Capturer (CB-12 / AB-17 / TA-12 ⑤)
## Runs at 1920x1080 under Xvfb OpenGL3 with isolated XDG_* directories.
## Produces:
##   Studio 1080p 0.25x Slow-Motion Per-Clip Showcase Frames (with contact_u & foot-lock timeline bar):
##     - <OUT_DIR>/frames_showcase_gu/f_0000.jpg ..
##     - <OUT_DIR>/frames_showcase_shen/f_0000.jpg ..
##     - <OUT_DIR>/frames_showcase_pei/f_0000.jpg ..
##     - <OUT_DIR>/frames_showcase_boss_enemies/f_0000.jpg ..
##   Gameplay 1080p Combat Frames (for 1x & 0.5x MP4 via ffmpeg):
##     - <OUT_DIR>/frames_dummy/f_0000.jpg ..
##     - <OUT_DIR>/frames_boss/f_0000.jpg ..
##   1080p Keyframe Stills (PNG):
##     - kf_s1_pei_thrust_profile.png, kf_s2_shen_kneel_profile.png
##     - kf_s3_wolf_pounce_apex.png, kf_s4_wolf_windup_roar.png
##     - kf_01_dummy_lmb_hit.png, kf_02_dummy_gu_skills.png
##     - kf_03_boss_hit_recoil.png, kf_04_shen_lotus_healer.png
##     - kf_05_pei_flurry_and_q.png, kf_06_boss_pounce_leap.png
##     - capture_manifest.json

const VIEW_SZ := Vector2i(1920, 1080)
const DT_SIM: float = 1.0 / 60.0
const SIM_STEPS_PER_GAMEPLAY_FRAME: int = 4 # 15fps gameplay capture (exact 1x @ 15fps and 0.5x @ 7.5fps)


func _init() -> void:
	call_deferred("_run")


func _capture_studio_reel(
	showcase: Node,
	frames_dir: String,
	clips: Array,
	keyframe_map: Dictionary,
	out_dir: String
) -> int:
	DirAccess.make_dir_recursive_absolute(frames_dir)
	var fidx: int = 0
	for item_v: Variant in clips:
		var item: Dictionary = item_v as Dictionary
		var asset_k: String = str(item["asset"])
		var anim_s: String = str(item["anim"])
		var cam_p: String = str(item.get("cam", "studio_35"))
		var unsheath: bool = bool(item.get("unsheathed", true))
		var combo_i: int = int(item.get("combo", 1))
		var steps: int = int(item.get("steps", 36))
		var kf_u: float = float(item.get("kf_u", -1.0))
		var kf_name: String = str(item.get("kf_name", ""))
		var spec: Dictionary = showcase.call("select_role_and_clip", asset_k, anim_s, 0.25, unsheath, combo_i) as Dictionary
		var vdur: float = maxf(0.28, float(spec.get("visual_duration", 0.80)))
		showcase.call("set_review_capture_mode", true, true, cam_p, not asset_k.begins_with("boss_") and not asset_k.begins_with("enemy_rot"))
		var saved_kf: bool = false
		# Step at 1/60s increments (or evenly sampled if clip is long) so 15fps playback = 0.25x slow-motion!
		var dt_step: float = vdur / float(maxi(1, steps - 1))
		for s_i: int in range(steps):
			var t_s: float = minf(vdur, float(s_i) * dt_step)
			showcase.call("step_capture_frame", t_s, maxf(DT_SIM, dt_step), combo_i)
			await process_frame
			var img: Image = root.get_texture().get_image()
			if img != null:
				img.save_jpg(frames_dir.path_join("f_%04d.jpg" % fidx), 0.90)
				var u_now: float = t_s / maxf(0.01, vdur)
				if not saved_kf and kf_name != "" and kf_u >= 0.0 and u_now >= kf_u:
					img.save_png(out_dir.path_join(kf_name))
					keyframe_map[kf_name] = {"asset": asset_k, "anim": anim_s, "u": snappedf(u_now, 0.01), "cam": cam_p}
					saved_kf = true
			fidx += 1
	return fidx


func _run() -> void:
	var out_dir: String = OS.get_environment("REVIEW_OUT_DIR").strip_edges()
	if out_dir == "":
		out_dir = OS.get_cache_dir().path_join("chenyuan_qa/combat_motion_review_r1_1")
	var stage_tag: String = OS.get_environment("REVIEW_STAGE").strip_edges()
	if stage_tag == "":
		stage_tag = "r1_1"
	var skip_studio: bool = OS.get_environment("REVIEW_SKIP_STUDIO") == "1"

	var f_dummy_dir: String = out_dir.path_join("frames_dummy")
	var f_boss_dir: String = out_dir.path_join("frames_boss")
	DirAccess.make_dir_recursive_absolute(out_dir)
	DirAccess.make_dir_recursive_absolute(f_dummy_dir)
	DirAccess.make_dir_recursive_absolute(f_boss_dir)

	root.size = VIEW_SZ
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
	var nh_n: Node = root.get_node("NotifyHub")
	cs_n.call("start_new_campaign", "cultivation")
	cs_n.set("sandbox_mode", true)
	sm_n.set("reduced_motion", false)
	sm_n.set("screen_shake_pct", 0.40)

	var studio_counts: Dictionary = {}
	var keyframe_map: Dictionary = {}

	# =========================================================================
	# PART A: 1080p 0.25x Full-Roster Per-Clip Studio Showcase Reels (TA-12 ⑤)
	# =========================================================================
	if not skip_studio:
		var reel_filter_raw: String = OS.get_environment("REVIEW_STUDIO_REELS").strip_edges()
		var reel_filter: PackedStringArray = reel_filter_raw.split(",", false) if reel_filter_raw != "" else PackedStringArray()
		var sc_show: PackedScene = load("res://src/presentation/ui/gu_character_showcase.tscn") as PackedScene
		var showcase: Control = sc_show.instantiate() as Control
		root.add_child(showcase)
		for _sw: int in range(3):
			await process_frame

		if reel_filter.is_empty() or ("showcase_gu" in reel_filter):
			studio_counts["showcase_gu"] = await _capture_studio_reel(
				showcase,
				out_dir.path_join("frames_showcase_gu"),
				[
					{"asset": "gu_changqing", "anim": "sword_seal_snap", "cam": "studio_35", "steps": 18},
					{"asset": "gu_changqing", "anim": "sword_qi_release", "cam": "three_quarter", "steps": 24},
					{"asset": "gu_changqing", "anim": "sword_guard_stance", "cam": "side_90", "steps": 22},
					{"asset": "gu_changqing", "anim": "skill_thrust", "cam": "side_90", "steps": 26},
					{"asset": "gu_changqing_jade", "anim": "skill_ult", "cam": "three_quarter", "steps": 36},
				],
				keyframe_map,
				out_dir
			)

		if reel_filter.is_empty() or ("showcase_shen" in reel_filter):
			studio_counts["showcase_shen"] = await _capture_studio_reel(
				showcase,
				out_dir.path_join("frames_showcase_shen"),
				[
					{"asset": "shen_qinghe", "anim": "idle_combat", "cam": "three_quarter", "unsheathed": false, "steps": 16},
					{"asset": "shen_qinghe", "anim": "needle_seal_snap", "cam": "studio_35", "unsheathed": false, "steps": 18},
					{"asset": "shen_qinghe", "anim": "needle_heal_point", "cam": "three_quarter", "unsheathed": false, "steps": 24},
					{"asset": "shen_qinghe", "anim": "herb_field_kneel", "cam": "side_90", "unsheathed": false, "steps": 30, "kf_u": 0.44, "kf_name": "kf_s2_shen_kneel_profile.png"},
					{"asset": "shen_qinghe", "anim": "lotus_cast_release", "cam": "studio_35", "unsheathed": false, "steps": 26},
				],
				keyframe_map,
				out_dir
			)

		if reel_filter.is_empty() or ("showcase_pei" in reel_filter):
			studio_counts["showcase_pei"] = await _capture_studio_reel(
				showcase,
				out_dir.path_join("frames_showcase_pei"),
				[
					{"asset": "pei_zhao", "anim": "idle_combat", "cam": "three_quarter", "steps": 16},
					{"asset": "pei_zhao", "anim": "pei_thrust", "cam": "side_90", "steps": 26, "kf_u": 0.36, "kf_name": "kf_s1_pei_thrust_profile.png"},
					{"asset": "pei_zhao", "anim": "pei_whirl", "cam": "studio_35", "steps": 30},
					{"asset": "pei_zhao", "anim": "pei_flurry", "cam": "three_quarter", "steps": 34},
					{"asset": "pei_zhao", "anim": "pei_challenge_point", "cam": "three_quarter", "steps": 22},
					{"asset": "pei_zhao", "anim": "pei_starfall_ult", "cam": "studio_35", "steps": 34},
				],
				keyframe_map,
				out_dir
			)

		if reel_filter.is_empty() or ("showcase_boss_enemies" in reel_filter):
			studio_counts["showcase_boss_enemies"] = await _capture_studio_reel(
				showcase,
				out_dir.path_join("frames_showcase_boss_enemies"),
				[
					{"asset": "boss_mist_wolf_king", "anim": "wolf_pounce_windup", "cam": "side_90", "steps": 20},
					{"asset": "boss_mist_wolf_king", "anim": "wolf_pounce", "cam": "side_90", "steps": 32, "kf_u": 0.36, "kf_name": "kf_s3_wolf_pounce_apex.png"},
					{"asset": "boss_mist_wolf_king", "anim": "wolf_roar_windup", "cam": "side_90", "steps": 20, "kf_u": 0.55, "kf_name": "kf_s4_wolf_windup_roar.png"},
					{"asset": "enemy_wood_golem", "anim": "golem_slam", "cam": "three_quarter", "steps": 32},
					{"asset": "enemy_rogue_cultivator", "anim": "rogue_ambush_strike", "cam": "studio_35", "steps": 24},
					{"asset": "enemy_miasma_shaman", "anim": "shaman_bolt_release", "cam": "three_quarter", "steps": 24},
				],
				keyframe_map,
				out_dir
			)

		showcase.queue_free()
		for _cl: int in range(3):
			await process_frame
		if OS.get_environment("REVIEW_ONLY_STUDIO") == "1":
			print("CAPTURE_COMBAT_MOTION_REVIEW_DONE stage=%s only_studio=1 studio=%s" % [stage_tag, JSON.stringify(studio_counts)])
			quit(0)
			return

	# =========================================================================
	# PART B: Gameplay 1080p Capture (Tingyu Town Dummy + Cangmu Cave Boss)
	# =========================================================================
	(cs_n.get("read_dialogues") as Dictionary)["dlg_ch01_opening_rain"] = true
	(cs_n.get("world_flags") as Dictionary)["met_shen_qinghe"] = true
	(cs_n.get("world_flags") as Dictionary)["met_pei_zhao"] = true
	cs_n.call("recruit_companion", "shen_qinghe", 2)
	cs_n.call("recruit_companion", "pei_zhao", 2)
	cs_n.call("contract_spirit_pet", "pet_fire_fox")

	var w_packed: PackedScene = load("res://src/presentation/world/qinglan_world.tscn") as PackedScene
	var world: Node = w_packed.instantiate()
	root.add_child(world)

	# --- SCENE 1: Tingyu Town Training Ground (1080p, zoomed & cleanly framed dummy + Gu) ---
	world.call("load_zone", "tingyu_town", "stele_tingyu_gate", false)
	for _w1: int in range(3):
		await process_frame
	world.set_physics_process(false)
	var narr_n: CanvasItem = world.get("_narrative") as CanvasItem
	if narr_n != null:
		narr_n.visible = false
	ir_n.call("set_mode", 0)

	var ctrl: Node = world.get("_combat_ctrl") as Node
	var stage: Node = world.get("_stage_3d") as Node
	var cam: Camera2D = world.get("_camera") as Camera2D
	var z_bounds := Rect2(0.0, 0.0, 2400.0, 1400.0)
	if cam != null:
		cam.position_smoothing_enabled = false

	var p_dict: Dictionary = ctrl.get("party_actors") as Dictionary
	var gu: Node2D = p_dict.get("gu_changqing") as Node2D
	var dummies: Array[Node2D] = []
	for ea_v: Variant in (ctrl.get("enemy_actors") as Array):
		var ea_n: Node2D = ea_v as Node2D
		if ea_n != null and str(ea_n.get("sprite_id")) == "training_wooden_dummy":
			dummies.append(ea_n)
	var dummy0: Node2D = dummies[1] if dummies.size() >= 2 else (dummies[0] if not dummies.is_empty() else null)

	var dummy_frame_count: int = 0
	if gu != null and dummy0 != null and OS.get_environment("REVIEW_SKIP_DUMMY") != "1":
		# Zoom 1.42x so dummy at y=166 has clean headroom & large crisp 1080p silhouette without top void
		var dummy_zoom := Vector2(1.42, 1.42)
		var focus_d := Vector2(dummy0.position.x - 16.0, 384.0)
		gu.position = dummy0.position + Vector2(-62.0, 34.0)
		gu.call("set_facing", (dummy0.position - gu.position).normalized())
		ctrl.call("set_locked_enemy", str(dummy0.get("actor_id")), false)
		nh_n.set("combat_active", false)
		var gu_a3: Node3D = stage.call("ensure_actor_3d", gu, 1.0) as Node3D
		if gu_a3 != null and gu_a3.get("tripo_rig") != null:
			(gu_a3.get("tripo_rig") as Node).set("draw_progress_u", 1.0)
		if cam != null:
			cam.zoom = dummy_zoom
			cam.global_position = focus_d
			cam.reset_smoothing()
			cam.force_update_scroll()
		stage.call("sync_camera_2d", cam.get_screen_center_position() if cam != null else focus_d, dummy_zoom)
		world.call("_sync_all_world_actors_into_3d", DT_SIM)
		await process_frame

		var total_d_frames: int = 64 # 4.27s @ 15fps
		for dfi: int in range(total_d_frames):
			var u_gu: Dictionary = (ctrl.get("unit_states") as Dictionary).get("gu_changqing", {}) as Dictionary
			gu.set("mp", int(gu.get("max_mp")))
			if dfi == 3:
				ctrl.set("combo_step", 0)
				ctrl.set("combo_swing_cd", 0.0)
				ctrl.call("trigger_lmb_sword_combo", dummy0.position, z_bounds)
			elif dfi == 13:
				ctrl.set("combo_swing_cd", 0.0)
				ctrl.call("trigger_lmb_sword_combo", dummy0.position, z_bounds)
			elif dfi == 23:
				ctrl.set("combo_swing_cd", 0.0)
				ctrl.call("trigger_lmb_sword_combo", dummy0.position, z_bounds)
			elif dfi == 34:
				u_gu["gcd_timer"] = 0.0
				(u_gu.get("cooldowns", {}) as Dictionary).clear()
				ctrl.call("_try_execute_party_skill", "gu_changqing", "sk_gu_flame_sword", dummy0.get("actor_id"), true)
			elif dfi == 48:
				u_gu["gcd_timer"] = 0.0
				(u_gu.get("cooldowns", {}) as Dictionary).clear()
				ctrl.call("_try_execute_party_skill", "gu_changqing", "sk_gu_sword_box_burst", dummy0.get("actor_id"), true)

			for _s: int in range(SIM_STEPS_PER_GAMEPLAY_FRAME):
				ctrl.call("step_world_and_combat", DT_SIM, z_bounds)
				world.call("_sync_all_world_actors_into_3d", DT_SIM)
			if cam != null:
				cam.zoom = dummy_zoom
				cam.global_position = focus_d
				cam.force_update_scroll()
			stage.call("sync_camera_2d", cam.get_screen_center_position() if cam != null else focus_d, dummy_zoom)
			await process_frame
			var img_d: Image = root.get_texture().get_image()
			if img_d != null:
				img_d.save_jpg(f_dummy_dir.path_join("f_%04d.jpg" % dfi), 0.90)
				if dfi == 6:
					img_d.save_png(out_dir.path_join("kf_01_dummy_lmb_hit.png"))
				elif dfi == 54:
					img_d.save_png(out_dir.path_join("kf_02_dummy_gu_skills.png"))
			dummy_frame_count += 1

	# --- SCENE 2: Cangmu Cave Bagua Boss Altar (1080p, centered 1.18x zoom) ---
	var boss_frame_count: int = 0
	if OS.get_environment("REVIEW_ONLY_DUMMY") == "1":
		print("CAPTURE_COMBAT_MOTION_REVIEW_DONE stage=%s only_dummy=1 dummy=%d" % [stage_tag, dummy_frame_count])
		world.queue_free()
		await process_frame
		quit(0)
		return
	world.call("load_zone", "cangmu_cave", "cave_west_entry", false)
	for _w2: int in range(3):
		await process_frame
	world.set_physics_process(false)
	if narr_n != null:
		narr_n.visible = false
	ir_n.call("set_mode", 0)

	p_dict = ctrl.get("party_actors") as Dictionary
	gu = p_dict.get("gu_changqing") as Node2D
	var shen: Node2D = p_dict.get("shen_qinghe") as Node2D
	var pei: Node2D = p_dict.get("pei_zhao") as Node2D
	var pet: Node2D = ctrl.get("pet_actor") as Node2D
	var boss: Node2D = null
	for ea_v2: Variant in (ctrl.get("enemy_actors") as Array):
		var ea2: Node2D = ea_v2 as Node2D
		if ea2 != null and bool(ea2.get("is_boss")):
			boss = ea2
			break
	if boss == null:
		boss = ctrl.call("spawn_enemy_unit", "mist_wolf_king", Vector2(1860.0, 680.0), "boss_wolf_king") as Node2D

	var boss_zoom := Vector2(1.18, 1.18)
	var altar_c := Vector2(1795.0, 680.0)
	gu.position = altar_c + Vector2(-78.0, 14.0)
	gu.call("set_facing", Vector2(1.0, 0.0))
	if shen != null:
		shen.set("is_assist_standby", false)
		shen.visible = true
		shen.position = altar_c + Vector2(-174.0, 42.0)
		shen.call("set_facing", Vector2(1.0, -0.15).normalized())
	if pei != null:
		pei.set("is_assist_standby", false)
		pei.visible = true
		pei.position = altar_c + Vector2(-92.0, -56.0)
		pei.call("set_facing", Vector2(1.0, 0.25).normalized())
	if pet != null:
		pet.visible = true
		pet.position = altar_c + Vector2(-108.0, 74.0)
		pet.call("set_facing", Vector2(1.0, -0.25).normalized())
	boss.position = altar_c + Vector2(96.0, 4.0)
	boss.call("set_facing", Vector2(-1.0, 0.0))
	boss.set("hp", int(boss.get("max_hp")))
	ctrl.call("set_assist_companion_mode", false)
	ctrl.call("set_locked_enemy", str(boss.get("actor_id")), false)
	nh_n.set("combat_active", true)

	for ac3: Node2D in [gu, shen, pei]:
		if ac3 != null:
			var a3_n: Node3D = stage.call("ensure_actor_3d", ac3, 1.0) as Node3D
			if a3_n != null and a3_n.get("tripo_rig") != null:
				(a3_n.get("tripo_rig") as Node).set("draw_progress_u", 1.0)
	stage.call("ensure_actor_3d", boss, 1.55)
	if cam != null:
		cam.zoom = boss_zoom
		cam.global_position = altar_c
		cam.reset_smoothing()
		cam.force_update_scroll()
	stage.call("sync_camera_2d", cam.get_screen_center_position() if cam != null else altar_c, boss_zoom)
	for _cv2: int in range(18):
		world.call("_sync_all_world_actors_into_3d", DT_SIM)
	await process_frame

	boss_frame_count = 0
	var total_b_frames: int = 84 # 5.60s @ 15fps
	for bfi: int in range(total_b_frames):
		var umap: Dictionary = ctrl.get("unit_states") as Dictionary
		var u_gu: Dictionary = umap.get("gu_changqing", {}) as Dictionary
		var u_shen: Dictionary = umap.get("shen_qinghe", {}) as Dictionary
		var u_pei: Dictionary = umap.get("pei_zhao", {}) as Dictionary
		var u_boss: Dictionary = umap.get(boss.get("actor_id"), {}) as Dictionary
		gu.set("mp", int(gu.get("max_mp")))
		if shen != null:
			shen.set("mp", int(shen.get("max_mp")))
			shen.set("is_assist_standby", false)
		if pei != null:
			pei.set("mp", int(pei.get("max_mp")))
			pei.set("is_assist_standby", false)

		if bfi == 4:
			# Gu heavy cleave -> Boss rim-capped 3D hit flash + super-armor shudder & torso-offset dmg num!
			u_gu["gcd_timer"] = 0.0
			(u_gu.get("cooldowns", {}) as Dictionary).clear()
			ctrl.call("_try_execute_party_skill", "gu_changqing", "sk_gu_earth_cleave", boss.get("actor_id"), true)
		elif bfi == 16:
			# Shen Qinghe half-kneel herb field (herb_field_kneel)
			if shen != null:
				u_shen["gcd_timer"] = 0.0
				(u_shen.get("cooldowns", {}) as Dictionary).clear()
				ctrl.call("_try_execute_party_skill", "shen_qinghe", "sk_shen_herb_field", "gu_changqing", false)
		elif bfi == 28:
			# Pei Zhao 3-hit flurry (pei_flurry)
			if pei != null:
				u_pei["gcd_timer"] = 0.0
				(u_pei.get("cooldowns", {}) as Dictionary).clear()
				ctrl.call("_try_execute_party_skill", "pei_zhao", "sk_pei_flash_flurry", boss.get("actor_id"), false)
		elif bfi == 42:
			# Boss Mist Wolf King starts amber roar windup (wolf_roar_windup)
			var sk_roar: Dictionary = root.get_node("DataDB").call("get_skill", "sk_boss_roar_miasma") as Dictionary
			ctrl.call("_start_enemy_cast", u_boss, boss, "sk_boss_roar_miasma", sk_roar, gu)
		elif bfi == 50:
			# Gu instant Q throat-seal interrupt (<50ms, sword_seal_snap)
			u_gu["gcd_timer"] = 0.0
			(u_gu.get("cooldowns", {}) as Dictionary).clear()
			ctrl.call("_try_execute_party_skill", "gu_changqing", "sk_gu_throat_seal", boss.get("actor_id"), true)
		elif bfi == 60:
			# Boss crouches in dark-red pounce windup (wolf_pounce_windup) -> airborne wolf_pounce leap!
			boss.set("stagger_timer", 0.0)
			u_boss["stagger_timer"] = 0.0
			var sk_pounce: Dictionary = root.get_node("DataDB").call("get_skill", "sk_boss_fan_pounce") as Dictionary
			ctrl.call("_start_enemy_cast", u_boss, boss, "sk_boss_fan_pounce", sk_pounce, gu)
			u_boss["cast_progress"] = maxf(0.0, float(u_boss.get("cast_duration", 1.6)) - 0.45)

		for _sb: int in range(SIM_STEPS_PER_GAMEPLAY_FRAME):
			ctrl.call("step_world_and_combat", DT_SIM, z_bounds)
			world.call("_sync_all_world_actors_into_3d", DT_SIM)
		if cam != null:
			cam.zoom = boss_zoom
			cam.global_position = altar_c
			cam.force_update_scroll()
		stage.call("sync_camera_2d", cam.get_screen_center_position() if cam != null else altar_c, boss_zoom)
		await process_frame
		var img_b: Image = root.get_texture().get_image()
		if img_b != null:
			img_b.save_jpg(f_boss_dir.path_join("f_%04d.jpg" % bfi), 0.90)
			if bfi == 9:
				img_b.save_png(out_dir.path_join("kf_03_boss_hit_recoil.png"))
			elif bfi == 20:
				img_b.save_png(out_dir.path_join("kf_04_shen_lotus_healer.png"))
			elif bfi == 34:
				img_b.save_png(out_dir.path_join("kf_05_pei_flurry_and_q.png"))
			elif bfi == 71:
				img_b.save_png(out_dir.path_join("kf_06_boss_pounce_leap.png"))
		boss_frame_count += 1

	var mf := {
		"stage": stage_tag,
		"studio_reels": studio_counts,
		"dummy_frames": dummy_frame_count,
		"boss_frames": boss_frame_count,
		"keyframes": keyframe_map,
		"fps_capture": 15,
		"resolution": [VIEW_SZ.x, VIEW_SZ.y],
	}
	var f_m: FileAccess = FileAccess.open(out_dir.path_join("capture_manifest.json"), FileAccess.WRITE)
	if f_m != null:
		f_m.store_string(JSON.stringify(mf, "  ") + "\n")
		f_m.close()

	print("CAPTURE_COMBAT_MOTION_REVIEW_DONE stage=%s studio=%s dummy=%d boss=%d" % [
		stage_tag, JSON.stringify(studio_counts), dummy_frame_count, boss_frame_count
	])
	world.queue_free()
	await process_frame
	quit(0)
