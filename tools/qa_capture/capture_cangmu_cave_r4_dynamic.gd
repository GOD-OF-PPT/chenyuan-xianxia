extends SceneTree
## Captures a continuous 1080p R4 dynamic walkthrough of Zone 3 (`cangmu_cave`):
##   West Entry & Dual Bronze Braziers -> Opened Shortcut Gate & North Stealth Chamber (Wood Golem + Live 3D Pickups) ->
##   Mid Stone Stairs & Mid Lotus Stele Highlight (with South Mineral Spring Pool & Ancient Remains) ->
##   Altar Stone Stairs & Wolf Altar Lotus Stele Highlight ->
##   Wolf King Octagonal Bagua Boss Altar (G2 0px false silhouette + Boss LOD0) -> Live F9 Toggle
##
## Outputs:
##   - /tmp/cc_r4_frames/frame_0000.jpg .. frame_0164.jpg (for 15fps 11s MP4 via ffmpeg)
##   - assets_src/painted_bg/cangmu_cave/qa/r4_keyframes/r4_kf_01..06_*.png

const VIEW_SZ := Vector2i(1920, 1080)
const DT_SIM: float = 1.0 / 60.0
const DT_R4: float = 1.0 / 15.0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var xdg_data: String = OS.get_environment("XDG_DATA_HOME").strip_edges()
	var home_dir: String = OS.get_environment("HOME").strip_edges()
	if xdg_data == "" or (home_dir != "" and xdg_data == home_dir + "/.local/share"):
		printerr("[capture_cangmu_cave_r4] ERROR: Must run with isolated XDG_* directories.")
		quit(2)
		return

	var repo_root: String = ProjectSettings.globalize_path("res://..").simplify_path()
	var frames_dir: String = "/tmp/cc_r4_frames"
	var kf_dir: String = repo_root + "/assets_src/painted_bg/cangmu_cave/qa/r4_keyframes"
	DirAccess.make_dir_recursive_absolute(frames_dir)
	DirAccess.make_dir_recursive_absolute(kf_dir)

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
	cs_n.call("start_new_campaign", "cultivation")
	cs_n.call("recruit_companion", "shen_qinghe", 2)
	cs_n.call("recruit_companion", "pei_zhao", 2)
	cs_n.set("sandbox_mode", true)
	sm_n.set("reduced_motion", false)
	(cs_n.get("read_dialogues") as Dictionary)["dlg_ch01_opening_rain"] = true
	(cs_n.get("world_flags") as Dictionary)["met_shen_qinghe"] = true
	(cs_n.get("world_flags") as Dictionary)["met_pei_zhao"] = true
	# Open loop shortcut gate so party walks smoothly from west entry -> north stealth chamber -> mid stairs -> Bagua altar
	# Keep live 3D barrier_vine, herb_cave_stealth, chest_poxue_pendant, ancient_remains & Wolf King Boss active!
	(cs_n.get("world_flags") as Dictionary)["shortcut_gate_opened"] = true
	(cs_n.get("cleared_encounters") as Dictionary)["enc_cave_pack_1"] = true
	(cs_n.get("cleared_encounters") as Dictionary)["enc_cave_golem"] = true

	var w_packed: PackedScene = load("res://src/presentation/world/qinglan_world.tscn") as PackedScene
	var world: Node = w_packed.instantiate()
	root.add_child(world)
	world.call("load_zone", "cangmu_cave", "from_pass", false)
	for _i: int in range(3):
		await process_frame
	world.set_physics_process(false)
	for hide_prop: String in ["_narrative", "_hud", "_env_ground_fx_overlay"]:
		var ci: CanvasItem = world.get(hide_prop) as CanvasItem
		if ci != null:
			ci.visible = false
	var p_markers_v: Variant = world.get("_portal_markers")
	if p_markers_v is Array:
		for pm_v: Variant in (p_markers_v as Array):
			if pm_v is CanvasItem:
				(pm_v as CanvasItem).visible = false
	ir_n.call("set_mode", 0)

	var ctrl: Node = world.get("_combat_ctrl") as Node
	var stage: Node = world.get("_stage_3d") as Node
	var cam2d: Camera2D = world.get("_camera") as Camera2D
	var sub_vp: SubViewport = stage.get("sub_vp") as SubViewport
	sub_vp.size = VIEW_SZ
	sub_vp.msaa_3d = Viewport.MSAA_DISABLED
	var pb: PaintedBackdrop3D = stage.get("painted_backdrop") as PaintedBackdrop3D
	if pb == null or not pb.is_loaded or not pb.is_active:
		printerr("[capture_cangmu_cave_r4] PaintedBackdrop3D inactive!")
		quit(1)
		return

	var p_dict: Dictionary = ctrl.get("party_actors") as Dictionary
	var gu: Node2D = p_dict.get("gu_changqing") as Node2D
	var shen: Node2D = p_dict.get("shen_qinghe") as Node2D
	var pei: Node2D = p_dict.get("pei_zhao") as Node2D
	for ac: Node2D in [gu, shen, pei]:
		if ac != null:
			ac.visible = true
			ac.set("is_assist_standby", false)
			stage.call("ensure_actor_3d", ac, 1.0)
	var enemy_list: Array[Node2D] = []
	var e_arr_v: Variant = ctrl.get("enemy_actors")
	if e_arr_v is Array:
		for e_v: Variant in (e_arr_v as Array):
			if e_v is Node2D:
				var en: Node2D = e_v as Node2D
				enemy_list.append(en)
				stage.call("ensure_actor_3d", en, 1.0)
				# Prevent boss aggro interrupting the scenic walkthrough on the altar edge
				var umap: Dictionary = ctrl.get("unit_states") as Dictionary
				if umap.has(en.get("actor_id")):
					(umap[en.get("actor_id")] as Dictionary)["aggro_radius_px"] = 1.0
	if cam2d != null:
		cam2d.position_smoothing_enabled = false
		cam2d.zoom = Vector2.ONE

	# Start in west entry corridor beside gnarled root 0 & dual bronze braziers
	gu.position = Vector2(315.0, 1085.0)
	if shen != null:
		shen.position = Vector2(265.0, 1100.0)
	if pei != null:
		pei.position = Vector2(225.0, 1075.0)

	var route: Array[Vector2] = [
		Vector2(490.0, 1065.0),  # 0: Dual bronze braziers & live 3D barrier_vine view
		Vector2(490.0, 860.0),   # 1: Pass through opened shortcut_gate corridor
		Vector2(525.0, 725.0),   # 2: Inner north-west bend
		Vector2(880.0, 720.0),   # 3: Junction toward north stealth chamber
		Vector2(965.0, 415.0),   # 4: North stealth chamber (live 3D herb & chest visible)
		Vector2(990.0, 735.0),   # 5: Return to central hall
		Vector2(1078.0, 912.0),  # 6: Ascend Mid Stone Stairs (elevated walkable ground proxy)
		Vector2(1240.0, 785.0),  # 7: Approach Mid Lotus Stele (warm-gold highlight) & South Pool view
		Vector2(1485.0, 612.0),  # 8: Ascend Altar Stone Stairs
		Vector2(1690.0, 540.0),  # 9: Pass Wolf Altar Lotus Stele (warm-gold highlight)
		Vector2(1855.0, 560.0),  # 10: Stand on Wolf King Bagua Boss Altar (G2 0px false silhouette)
	]
	var wp_idx: int = 0
	var z_bounds := Rect2(0.0, 0.0, 2400.0, 1400.0)
	var smooth_cam := Vector2(960.0, 860.0)
	var valid_hl: Dictionary = {"stele_cave_mid": true, "stele_wolf_altar": true}
	var saved_kf: Dictionary = {}
	var total_frames: int = 165

	for fi: int in range(total_frames):
		if wp_idx < route.size():
			gu.set("has_move_waypoint", true)
			gu.set("move_waypoint", route[wp_idx])
			if gu.position.distance_to(route[wp_idx]) <= 46.0:
				wp_idx += 1
		else:
			gu.set("has_move_waypoint", false)

		# Dynamic proximity highlight for both painted lotus steles
		var d_mid: float = gu.position.distance_to(Vector2(1290.0, 725.0))
		var d_altar: float = gu.position.distance_to(Vector2(1650.0, 505.0))
		var hl_id: String = ""
		if d_altar < 300.0 and d_altar <= d_mid:
			hl_id = "stele_wolf_altar"
		elif d_mid < 260.0:
			hl_id = "stele_cave_mid"
		pb.set_interactable_highlights(hl_id, hl_id, hl_id != "", valid_hl)

		# Live F9 toggle demo during final 18 frames (147..156 legacy 3D, 157..164 back to painted)
		if fi == 147:
			pb.set_active_mode(false)
			stage.call("_refresh_all_actors_painted_lighting")
		elif fi == 157:
			pb.set_active_mode(true)
			stage.call("_refresh_all_actors_painted_lighting")

		for _sub: int in range(9):
			ctrl.call("step_world_and_combat", DT_SIM, z_bounds)

		var tgt_cam := Vector2(
			clampf(gu.position.x, 960.0, 1440.0),
			clampf(gu.position.y, 540.0, 860.0)
		)
		smooth_cam = smooth_cam.lerp(tgt_cam, 0.24)
		if cam2d != null:
			cam2d.position = smooth_cam
			cam2d.reset_smoothing()
		stage.call("sync_camera_2d", smooth_cam, Vector2.ONE)
		for ac4: Node2D in [gu, shen, pei]:
			if ac4 != null and ac4.visible:
				stage.call("sync_actor_state_3d", ac4, DT_R4, 1, 0.0, 1.0, 0)
		for en2: Node2D in enemy_list:
			if en2 != null and en2.visible:
				en2.set("facing_dir", Vector2(-0.92, 0.15))
				stage.call("sync_actor_state_3d", en2, DT_R4, 1, 0.0, 1.0, 0)
		stage.call("_process", DT_R4)
		stage.call("step_stage_3d", DT_R4, DT_R4, gu.position, true, false)

		await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		img.save_jpg("%s/frame_%04d.jpg" % [frames_dir, fi], 0.94)

		# Save 6 milestone keyframes automatically at exact route landmarks
		if fi == 6 and not saved_kf.has("kf01"):
			img.save_png(kf_dir + "/r4_kf_01_west_entry_braziers.png")
			saved_kf["kf01"] = true
		elif wp_idx >= 4 and not saved_kf.has("kf02") and gu.position.distance_to(Vector2(965.0, 415.0)) < 110.0:
			img.save_png(kf_dir + "/r4_kf_02_north_stealth_chamber.png")
			saved_kf["kf02"] = true
		elif wp_idx >= 7 and not saved_kf.has("kf03") and gu.position.distance_to(Vector2(1240.0, 785.0)) < 110.0:
			img.save_png(kf_dir + "/r4_kf_03_mid_stairs_stele_pool.png")
			saved_kf["kf03"] = true
		elif wp_idx >= 9 and not saved_kf.has("kf04") and gu.position.distance_to(Vector2(1690.0, 540.0)) < 110.0:
			img.save_png(kf_dir + "/r4_kf_04_altar_stairs_stele.png")
			saved_kf["kf04"] = true
		elif fi == 144 and not saved_kf.has("kf05"):
			img.save_png(kf_dir + "/r4_kf_05_wolf_king_bagua_painted.png")
			saved_kf["kf05"] = true
		elif fi == 152 and not saved_kf.has("kf06"):
			img.save_png(kf_dir + "/r4_kf_06_wolf_king_bagua_f9_legacy.png")
			saved_kf["kf06"] = true

		if fi % 25 == 0:
			print("[capture_cangmu_cave_r4] frame=%d/%d wp=%d pos=(%.0f,%.0f)" % [fi, total_frames, wp_idx, gu.position.x, gu.position.y])

	print("[capture_cangmu_cave_r4] DONE %d frames, keyframes=%s" % [total_frames, str(saved_kf.keys())])
	quit(0)
