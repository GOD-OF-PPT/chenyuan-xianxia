extends SceneTree
## R1 / R2 / R3 Combat Character, Action & 3D Ink VFX Visual Review Capturer (CB-11 / AB-16 / TA-11)
## Runs under Xvfb OpenGL3 with isolated XDG_* directories.
## Produces:
##   - <OUT_DIR>/frames_dummy/f_0000.jpg .. (for 1x & 0.5x slow-mo MP4 via ffmpeg)
##   - <OUT_DIR>/frames_boss/f_0000.jpg .. (for 1x & 0.5x slow-mo MP4 via ffmpeg)
##   - <OUT_DIR>/kf_01_dummy_lmb_hit.png
##   - <OUT_DIR>/kf_02_dummy_gu_skills.png
##   - <OUT_DIR>/kf_03_boss_hit_recoil.png
##   - <OUT_DIR>/kf_04_shen_lotus_healer.png
##   - <OUT_DIR>/kf_05_pei_q_assist_slam.png
##   - <OUT_DIR>/kf_06_boss_roar_and_stagger.png
##   - <OUT_DIR>/capture_manifest.json

const VIEW_SZ := Vector2i(1280, 720)
const DT_SIM: float = 1.0 / 60.0
const SIM_STEPS_PER_FRAME: int = 4 # 15fps capture (crisp 1x & 0.5x slow-mo playback, fast llvmpipe render)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var out_dir: String = OS.get_environment("REVIEW_OUT_DIR").strip_edges()
	if out_dir == "":
		out_dir = OS.get_cache_dir().path_join("chenyuan_qa/combat_motion_review")
	var stage_tag: String = OS.get_environment("REVIEW_STAGE").strip_edges()
	if stage_tag == "":
		stage_tag = "r1"
	var f_dummy_dir: String = out_dir.path_join("frames_dummy")
	var f_boss_dir: String = out_dir.path_join("frames_boss")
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
	(cs_n.get("read_dialogues") as Dictionary)["dlg_ch01_opening_rain"] = true
	(cs_n.get("world_flags") as Dictionary)["met_shen_qinghe"] = true
	(cs_n.get("world_flags") as Dictionary)["met_pei_zhao"] = true
	cs_n.call("recruit_companion", "shen_qinghe", 2)
	cs_n.call("recruit_companion", "pei_zhao", 2)
	cs_n.call("contract_spirit_pet", "pet_fire_fox")

	var w_packed: PackedScene = load("res://src/presentation/world/qinglan_world.tscn") as PackedScene
	var world: Node = w_packed.instantiate()
	root.add_child(world)

	# =========================================================================
	# SCENE 1: Tingyu Town Training Ground — Gu LMB 3-Hit Combo + Skills + Dash
	# =========================================================================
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
	if gu != null and dummy0 != null:
		var focus_d: Vector2 = dummy0.position + Vector2(0.0, 32.0)
		gu.position = dummy0.position + Vector2(-42.0, 56.0)
		gu.call("set_facing", (dummy0.position - gu.position).normalized())
		nh_n.set("combat_active", true)
		var gu_a3: Node3D = stage.call("ensure_actor_3d", gu, 1.0) as Node3D
		if gu_a3 != null and gu_a3.get("tripo_rig") != null:
			(gu_a3.get("tripo_rig") as Node).set("draw_progress_u", 1.0)
		if cam != null:
			cam.zoom = Vector2(1.0, 1.0)
			cam.global_position = focus_d
			cam.reset_smoothing()
			cam.force_update_scroll()
		var cam_c1: Vector2 = cam.get_screen_center_position() if cam != null else focus_d
		stage.call("sync_camera_2d", cam_c1, Vector2(1.0, 1.0))
		world.call("_sync_all_world_actors_into_3d", DT_SIM)
		await process_frame

		var total_d_frames: int = 60 # 4.0s @ 15fps
		for dfi: int in range(total_d_frames):
			var u_gu: Dictionary = (ctrl.get("unit_states") as Dictionary).get("gu_changqing", {}) as Dictionary
			gu.set("mp", int(gu.get("max_mp")))
			if dfi == 3:
				ctrl.set("combo_step", 0)
				ctrl.set("combo_swing_cd", 0.0)
				ctrl.call("trigger_lmb_sword_combo", dummy0.position, z_bounds)
			elif dfi == 12:
				ctrl.set("combo_swing_cd", 0.0)
				ctrl.call("trigger_lmb_sword_combo", dummy0.position, z_bounds)
			elif dfi == 21:
				ctrl.set("combo_swing_cd", 0.0)
				ctrl.call("trigger_lmb_sword_combo", dummy0.position, z_bounds)
			elif dfi == 32:
				u_gu["gcd_timer"] = 0.0
				(u_gu.get("cooldowns", {}) as Dictionary).clear()
				ctrl.call("_try_execute_party_skill", "gu_changqing", "sk_gu_flame_sword", dummy0.get("actor_id"), true)
			elif dfi == 46:
				u_gu["gcd_timer"] = 0.0
				(u_gu.get("cooldowns", {}) as Dictionary).clear()
				ctrl.call("_try_execute_party_skill", "gu_changqing", "sk_gu_sword_box_burst", dummy0.get("actor_id"), true)

			for _s: int in range(SIM_STEPS_PER_FRAME):
				ctrl.call("step_world_and_combat", DT_SIM, z_bounds)
				world.call("_sync_all_world_actors_into_3d", DT_SIM)
			if cam != null:
				cam.global_position = focus_d
				cam.force_update_scroll()
			stage.call("sync_camera_2d", cam.get_screen_center_position() if cam != null else focus_d, Vector2(1.0, 1.0))
			await process_frame
			var img_d: Image = root.get_texture().get_image()
			if img_d != null:
				img_d.save_jpg(f_dummy_dir.path_join("f_%04d.jpg" % dfi), 0.90)
				if dfi == 6:
					img_d.save_png(out_dir.path_join("kf_01_dummy_lmb_hit.png"))
				elif dfi == 35:
					img_d.save_png(out_dir.path_join("kf_02_dummy_gu_skills.png"))
			dummy_frame_count += 1

	# =========================================================================
	# SCENE 2: Cangmu Cave Bagua Boss Altar — Full Party + Pet + Wolf King
	# =========================================================================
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

	var altar_c := Vector2(1795.0, 680.0)
	gu.position = altar_c + Vector2(-78.0, 14.0)
	gu.call("set_facing", Vector2(1.0, 0.0))
	if shen != null:
		shen.set("is_assist_standby", false)
		shen.visible = true
		shen.position = altar_c + Vector2(-168.0, 38.0)
		shen.call("set_facing", Vector2(1.0, -0.15).normalized())
	if pei != null:
		pei.set("is_assist_standby", false)
		pei.visible = true
		pei.position = altar_c + Vector2(-118.0, -56.0)
		pei.call("set_facing", Vector2(1.0, 0.25).normalized())
	if pet != null:
		pet.visible = true
		pet.position = altar_c + Vector2(-95.0, 68.0)
		pet.call("set_facing", Vector2(1.0, -0.25).normalized())
	boss.position = altar_c + Vector2(92.0, 4.0)
	boss.call("set_facing", Vector2(-1.0, 0.0))
	boss.set("hp", int(boss.get("max_hp")))
	nh_n.set("combat_active", true)

	for ac3: Node2D in [gu, shen, pei]:
		if ac3 != null:
			var a3_n: Node3D = stage.call("ensure_actor_3d", ac3, 1.0) as Node3D
			if a3_n != null and a3_n.get("tripo_rig") != null:
				(a3_n.get("tripo_rig") as Node).set("draw_progress_u", 1.0)
	stage.call("ensure_actor_3d", boss, 1.55)
	if cam != null:
		cam.zoom = Vector2(1.0, 1.0)
		cam.global_position = altar_c
		cam.reset_smoothing()
		cam.force_update_scroll()
	stage.call("sync_camera_2d", cam.get_screen_center_position() if cam != null else altar_c, Vector2(1.0, 1.0))
	world.call("_sync_all_world_actors_into_3d", DT_SIM)
	await process_frame

	var boss_frame_count: int = 0
	var total_b_frames: int = 76 # 5.06s @ 15fps
	for bfi: int in range(total_b_frames):
		var umap: Dictionary = ctrl.get("unit_states") as Dictionary
		var u_gu: Dictionary = umap.get("gu_changqing", {}) as Dictionary
		var u_shen: Dictionary = umap.get("shen_qinghe", {}) as Dictionary
		var u_boss: Dictionary = umap.get(boss.get("actor_id"), {}) as Dictionary
		gu.set("mp", int(gu.get("max_mp")))
		if shen != null:
			shen.set("mp", int(shen.get("max_mp")))
			shen.set("is_assist_standby", false)
		if pei != null:
			pei.set("is_assist_standby", false)

		if bfi == 4:
			# Gu heavy cleave -> Boss 3D hit flash + dynamic quadruped recoil!
			u_gu["gcd_timer"] = 0.0
			(u_gu.get("cooldowns", {}) as Dictionary).clear()
			ctrl.call("_try_execute_party_skill", "gu_changqing", "sk_gu_earth_cleave", boss.get("actor_id"), true)
		elif bfi == 18:
			# Shen Qinghe healer lotus mudra cast & needle flick (ZERO sword slash!)
			if shen != null:
				u_shen["gcd_timer"] = 0.0
				(u_shen.get("cooldowns", {}) as Dictionary).clear()
				ctrl.call("_try_execute_party_skill", "shen_qinghe", "sk_shen_rejuvenate", "gu_changqing", false)
		elif bfi == 30:
			# Boss Mist Wolf King starts amber roar cast
			var sk_roar: Dictionary = root.get_node("DataDB").call("get_skill", "sk_boss_roar_miasma") as Dictionary
			ctrl.call("_start_enemy_cast", u_boss, boss, "sk_boss_roar_miasma", sk_roar, gu)
		elif bfi == 40:
			# Pei Zhao Q sky-drop assist slam instant interrupt!
			u_gu["gcd_timer"] = 0.0
			(u_gu.get("cooldowns", {}) as Dictionary).clear()
			ctrl.call("_try_trigger_companion_assist", "Q")
		elif bfi == 54:
			# Boss enters stagger window + Fire Fox flare + Gu flame sword
			boss.set("stagger_timer", 4.0)
			u_boss["stagger_timer"] = 4.0
			ctrl.call("trigger_pet_manual_skill", 1)
			u_gu["gcd_timer"] = 0.0
			(u_gu.get("cooldowns", {}) as Dictionary).clear()
			ctrl.call("_try_execute_party_skill", "gu_changqing", "sk_gu_flame_sword", boss.get("actor_id"), true)
		elif bfi == 64:
			# Boss recovers and launches wolf_pounce claw lunge!
			boss.set("stagger_timer", 0.0)
			u_boss["stagger_timer"] = 0.0
			boss.call("play_action_anim", "wolf_pounce", 0.72)

		for _sb: int in range(SIM_STEPS_PER_FRAME):
			ctrl.call("step_world_and_combat", DT_SIM, z_bounds)
			world.call("_sync_all_world_actors_into_3d", DT_SIM)
		if cam != null:
			cam.global_position = altar_c
			cam.force_update_scroll()
		stage.call("sync_camera_2d", cam.get_screen_center_position() if cam != null else altar_c, Vector2(1.0, 1.0))
		await process_frame
		var img_b: Image = root.get_texture().get_image()
		if img_b != null:
			img_b.save_jpg(f_boss_dir.path_join("f_%04d.jpg" % bfi), 0.90)
			if bfi == 7:
				img_b.save_png(out_dir.path_join("kf_03_boss_hit_recoil.png"))
			elif bfi == 20:
				img_b.save_png(out_dir.path_join("kf_04_shen_lotus_healer.png"))
			elif bfi == 42:
				img_b.save_png(out_dir.path_join("kf_05_pei_q_assist_slam.png"))
			elif bfi == 57:
				img_b.save_png(out_dir.path_join("kf_06_boss_roar_and_stagger.png"))
		boss_frame_count += 1

	var mf := {
		"stage": stage_tag,
		"dummy_frames": dummy_frame_count,
		"boss_frames": boss_frame_count,
		"fps_capture": 15,
		"resolution": [VIEW_SZ.x, VIEW_SZ.y],
	}
	var f_m: FileAccess = FileAccess.open(out_dir.path_join("capture_manifest.json"), FileAccess.WRITE)
	if f_m != null:
		f_m.store_string(JSON.stringify(mf, "  ") + "\n")
		f_m.close()

	print("CAPTURE_COMBAT_MOTION_REVIEW_DONE stage=%s dummy=%d boss=%d" % [stage_tag, dummy_frame_count, boss_frame_count])
	world.queue_free()
	await process_frame
	quit(0)
