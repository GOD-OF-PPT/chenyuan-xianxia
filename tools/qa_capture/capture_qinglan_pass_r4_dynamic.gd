extends SceneTree
## Captures a continuous 1080p R4 dynamic walkthrough of Zone 2 (`qinglan_pass`):
##   West Trail -> NW Camphor & Injured Beast -> Behind Camphor H1 ->
##   West Timber Plank Bridge -> East Timber Plank Bridge & Waterfall Vista ->
##   Ruined Mountain Temple Courtyard & Lotus Stele -> Temple Front Steps (G2) -> F9 Toggle
##
## Outputs:
##   - /tmp/qp_r4_frames/frame_0000.jpg .. frame_0149.jpg (for 15fps 10s MP4 via ffmpeg)
##   - assets_src/painted_bg/qinglan_pass/qa/r4_keyframes/r4_kf_01..06_*.png

const VIEW_SZ := Vector2i(1920, 1080)
const DT_SIM: float = 1.0 / 60.0
const DT_R4: float = 1.0 / 15.0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var xdg_data: String = OS.get_environment("XDG_DATA_HOME").strip_edges()
	var home_dir: String = OS.get_environment("HOME").strip_edges()
	if xdg_data == "" or (home_dir != "" and xdg_data == home_dir + "/.local/share"):
		printerr("[capture_qinglan_pass_r4] ERROR: Must run with isolated XDG_* directories.")
		quit(2)
		return

	var repo_root: String = ProjectSettings.globalize_path("res://..").simplify_path()
	var frames_dir: String = "/tmp/qp_r4_frames"
	var kf_dir: String = repo_root + "/assets_src/painted_bg/qinglan_pass/qa/r4_keyframes"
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
	# Clear patrol packs for uninterrupted scenic walkthrough while keeping live injured_beast & herb_pass_1
	(cs_n.get("cleared_encounters") as Dictionary)["enc_pass_pack_1"] = true
	(cs_n.get("cleared_encounters") as Dictionary)["enc_pass_pack_2"] = true

	var w_packed: PackedScene = load("res://src/presentation/world/qinglan_world.tscn") as PackedScene
	var world: Node = w_packed.instantiate()
	root.add_child(world)
	world.call("load_zone", "qinglan_pass", "from_town", false)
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
		printerr("[capture_qinglan_pass_r4] PaintedBackdrop3D inactive!")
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
	if cam2d != null:
		cam2d.position_smoothing_enabled = false
		cam2d.zoom = Vector2.ONE

	# Start on West Mountain Trail heading into NW Camphor -> West Bridge -> East Bridge -> Temple Steps
	gu.position = Vector2(360.0, 945.0)
	if shen != null:
		shen.position = Vector2(310.0, 965.0)
	if pei != null:
		pei.position = Vector2(275.0, 935.0)

	var route: Array[Vector2] = [
		Vector2(540.0, 880.0),   # 0: West bluestone trail
		Vector2(575.0, 540.0),   # 1: NW Camphor clearing beside injured_beast
		Vector2(615.0, 435.0),   # 2: Pass east of camphor trunk collider (520,430 r=58)
		Vector2(525.0, 348.0),   # 3: Behind NW Camphor canopy (H1 silhouette)
		Vector2(630.0, 535.0),   # 4: Return toward mountain road
		Vector2(825.0, 835.0),   # 5: Approach West Plank Bridge
		Vector2(960.0, 800.0),   # 6: Cross West Timber Plank Bridge
		Vector2(1185.0, 720.0),  # 7: Middle terrace between twin bridges
		Vector2(1402.0, 652.0),  # 8: Cross East Timber Plank Bridge overlooking waterfall
		Vector2(1690.0, 628.0),  # 9: Front of Ruined Temple Lotus Stele
		Vector2(1890.0, 582.0),  # 10: Walk onto Ruined Mountain Temple front stone steps (G2)
	]
	var wp_idx: int = 0
	var z_bounds := Rect2(0.0, 0.0, 2400.0, 1400.0)
	var smooth_cam := Vector2(960.0, 800.0)
	var valid_hl: Dictionary = {"stele_temple_courtyard": true}
	var saved_kf: Dictionary = {}
	var total_frames: int = 165

	for fi: int in range(total_frames):
		if wp_idx < route.size():
			gu.set("has_move_waypoint", true)
			gu.set("move_waypoint", route[wp_idx])
			if gu.position.distance_to(route[wp_idx]) <= 42.0:
				wp_idx += 1
		else:
			gu.set("has_move_waypoint", false)

		# Highlight lotus stele as party enters courtyard
		var near_stele: bool = gu.position.distance_to(Vector2(1695.0, 610.0)) < 300.0
		pb.set_interactable_highlights(
			"stele_temple_courtyard" if near_stele else "",
			"stele_temple_courtyard" if near_stele else "",
			near_stele,
			valid_hl
		)

		# Live F9 toggle demo during final 18 frames (frames 147..156 legacy 3D, 157..164 back to painted)
		if fi == 147:
			pb.set_active_mode(false)
			stage.call("_refresh_all_actors_painted_lighting")
		elif fi == 157:
			pb.set_active_mode(true)
			stage.call("_refresh_all_actors_painted_lighting")

		for _sub: int in range(7):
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
		stage.call("_process", DT_R4)
		stage.call("step_stage_3d", DT_R4, DT_R4, gu.position, true, false)

		await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		img.save_jpg("%s/frame_%04d.jpg" % [frames_dir, fi], 0.94)

		# Save 6 milestone keyframes automatically at exact route landmarks
		if fi == 6 and not saved_kf.has("kf01"):
			img.save_png(kf_dir + "/r4_kf_01_west_trail_start.png")
			saved_kf["kf01"] = true
		elif wp_idx >= 3 and not saved_kf.has("kf02") and gu.position.distance_to(Vector2(525.0, 348.0)) < 68.0:
			img.save_png(kf_dir + "/r4_kf_02_behind_camphor_h1.png")
			saved_kf["kf02"] = true
		elif wp_idx >= 6 and not saved_kf.has("kf03") and gu.position.distance_to(Vector2(960.0, 800.0)) < 75.0:
			img.save_png(kf_dir + "/r4_kf_03_west_plank_bridge.png")
			saved_kf["kf03"] = true
		elif wp_idx >= 8 and not saved_kf.has("kf04") and gu.position.distance_to(Vector2(1402.0, 652.0)) < 75.0:
			img.save_png(kf_dir + "/r4_kf_04_east_bridge_waterfall.png")
			saved_kf["kf04"] = true
		elif fi == 144 and not saved_kf.has("kf05"):
			img.save_png(kf_dir + "/r4_kf_05_temple_steps_painted.png")
			saved_kf["kf05"] = true
		elif fi == 152 and not saved_kf.has("kf06"):
			img.save_png(kf_dir + "/r4_kf_06_temple_steps_f9_legacy.png")
			saved_kf["kf06"] = true

		if fi % 25 == 0:
			print("[capture_qinglan_pass_r4] frame=%d/%d wp=%d pos=(%.0f,%.0f)" % [fi, total_frames, wp_idx, gu.position.x, gu.position.y])

	print("[capture_qinglan_pass_r4] DONE %d frames, keyframes=%s" % [total_frames, str(saved_kf.keys())])
	quit(0)
