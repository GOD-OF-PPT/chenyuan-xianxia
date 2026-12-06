extends SceneTree
## Painted Backdrop Spike (R3 Stills & R4 Dynamic Sequence Capture):
## Captures 1920x1080 in-game composite stills (Painted vs Legacy A/B at Yaolu Entrance,
## Yaolu Courtyard, Stone Arch Bridge, and Gatehouse Occluded Silhouette) and optional R4
## 1080p dynamic gameplay frame sequence (walking through archway, under eaves, around camphor,
## across bridge, water/lantern/canopy overlays, camera pan).

const DT: float = 1.0 / 30.0
const VIEW_SZ := Vector2i(1920, 1080)


func _init() -> void:
	call_deferred("_run")


func _wait_draw(frames: int = 6) -> void:
	RenderingServer.render_loop_enabled = true
	for _i: int in range(frames):
		await process_frame
	await RenderingServer.frame_post_draw


func _run() -> void:
	var xdg_data: String = OS.get_environment("XDG_DATA_HOME").strip_edges()
	var home_dir: String = OS.get_environment("HOME").strip_edges()
	if xdg_data == "" or (home_dir != "" and xdg_data == home_dir + "/.local/share"):
		printerr("[capture_painted_bg_r3_r4] ERROR: Requires isolated XDG_* directories.")
		quit(2)
		return

	var mode: String = "r3"
	for a: String in OS.get_cmdline_user_args():
		if a == "--mode=r4":
			mode = "r4"
		elif a == "--mode=both":
			mode = "both"

	var repo_root: String = ProjectSettings.globalize_path("res://..").simplify_path()
	var r3_dir: String = repo_root + "/assets_src/painted_bg/tingyu_town/qa/r3_stills"
	var r4_dir: String = OS.get_environment("R4_FRAMES_DIR").strip_edges()
	if r4_dir == "":
		r4_dir = "/tmp/r4_frames"
	DirAccess.make_dir_recursive_absolute(r3_dir)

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
	cs_n.set("sandbox_mode", true)
	sm_n.set("reduced_motion", false)
	(cs_n.get("read_dialogues") as Dictionary)["dlg_ch01_opening_rain"] = true

	var w_packed: PackedScene = load("res://src/presentation/world/qinglan_world.tscn") as PackedScene
	var world: Node = w_packed.instantiate()
	root.add_child(world)
	world.call("load_zone", "tingyu_town", "stele_tingyu_gate", false)
	for _w0: int in range(6):
		await process_frame
	world.set_physics_process(false)
	var narr_n: CanvasItem = world.get("_narrative") as CanvasItem
	if narr_n != null:
		narr_n.visible = false
	var hud_n: CanvasItem = world.get("_hud") as CanvasItem
	if hud_n != null:
		hud_n.visible = false
	ir_n.call("set_mode", 0)

	var ctrl: Node = world.get("_combat_ctrl") as Node
	var stage: Node = world.get("_stage_3d") as Node
	var cam2d: Camera2D = world.get("_camera") as Camera2D
	var sub_vp: SubViewport = stage.get("sub_vp") as SubViewport
	sub_vp.size = VIEW_SZ
	var pb: PaintedBackdrop3D = stage.get("painted_backdrop") as PaintedBackdrop3D
	if pb == null or not pb.is_loaded:
		printerr("[capture_painted_bg_r3_r4] ERROR: PaintedBackdrop3D failed to load tingyu_town.json.")
		quit(1)
		return

	var z_bounds := Rect2(0.0, 0.0, 2400.0, 1400.0)
	var p_dict: Dictionary = ctrl.get("party_actors") as Dictionary
	var gu: Node2D = p_dict.get("gu_changqing") as Node2D
	var shen: Node2D = p_dict.get("shen_qinghe") as Node2D
	var pei: Node2D = p_dict.get("pei_zhao") as Node2D
	for ac: Node2D in [gu, shen, pei]:
		if ac != null:
			ac.visible = true
			stage.call("ensure_actor_3d", ac, 1.0)

	if cam2d != null:
		cam2d.position_smoothing_enabled = false
		cam2d.zoom = Vector2.ONE

	if mode == "r3" or mode == "both":
		var scenes: Array[Dictionary] = [
			{
				"id": "r3_01_yaolu_entrance",
				"cam": Vector2(1180.0, 700.0),
				"gu": Vector2(1108.0, 790.0),
				"gu_dir": Vector2(0.65, -0.55),
				"shen": Vector2(1186.0, 804.0),
				"shen_dir": Vector2(-0.68, 0.52),
				"pei": Vector2(1038.0, 818.0),
				"pei_dir": Vector2(0.75, 0.45),
			},
			{
				"id": "r3_02_yaolu_courtyard",
				"cam": Vector2(1360.0, 600.0),
				"gu": Vector2(1318.0, 628.0),
				"gu_dir": Vector2(0.72, 0.48),
				"shen": Vector2(1456.0, 646.0),
				"shen_dir": Vector2(-0.70, 0.50),
				"pei": Vector2(1218.0, 652.0),
				"pei_dir": Vector2(0.68, -0.45),
			},
			{
				"id": "r3_03_canal_bridge",
				"cam": Vector2(1240.0, 860.0),
				"gu": Vector2(1165.0, 1218.0),
				"gu_dir": Vector2(0.25, 0.92),
				"shen": Vector2(1165.0, 1088.0),
				"shen_dir": Vector2(0.20, 0.95),
				"pei": Vector2(1462.0, 998.0),
				"pei_dir": Vector2(0.76, 0.42),
			},
		]

		for sc: Dictionary in scenes:
			var sid: String = str(sc["id"])
			var cpos: Vector2 = sc["cam"] as Vector2
			gu.position = sc["gu"] as Vector2
			gu.set("facing_dir", sc["gu_dir"] as Vector2)
			gu.set("_anim_state", "idle")
			if shen != null:
				shen.position = sc["shen"] as Vector2
				shen.set("facing_dir", sc["shen_dir"] as Vector2)
				shen.set("_anim_state", "idle")
			if pei != null:
				pei.position = sc["pei"] as Vector2
				pei.set("facing_dir", sc["pei_dir"] as Vector2)
				pei.set("_anim_state", "idle")
			if cam2d != null:
				cam2d.position = cpos
				cam2d.reset_smoothing()
			stage.call("sync_camera_2d", cpos, Vector2.ONE)

			# Settle actor poses & weather particles for 16 frames
			pb.set_active_mode(true)
			stage.call("_refresh_all_actors_painted_lighting")
			for _f: int in range(16):
				for ac2: Node2D in [gu, shen, pei]:
					if ac2 != null:
						stage.call("sync_actor_state_3d", ac2, DT, 1, 0.0, 1.0, 0)
				stage.call("_process", DT)
				stage.call("step_stage_3d", DT, DT, gu.position, true, false)
			await _wait_draw(6)
			root.get_texture().get_image().save_png(r3_dir + "/" + sid + "_painted.png")

			pb.set_active_mode(false)
			stage.call("_refresh_all_actors_painted_lighting")
			stage.call("_process", DT)
			await _wait_draw(6)
			root.get_texture().get_image().save_png(r3_dir + "/" + sid + "_legacy.png")

		# Scene 4: Gatehouse archway occluded silhouette closeup @ Yaolu Entrance
		pb.set_active_mode(true)
		stage.call("_refresh_all_actors_painted_lighting")
		gu.position = Vector2(1149.0, 664.0)
		gu.set("facing_dir", Vector2(0.45, -0.88))
		if shen != null:
			shen.position = Vector2(1108.0, 792.0)
			shen.set("facing_dir", Vector2(0.45, -0.88))
		if pei != null:
			pei.position = Vector2(1038.0, 818.0)
		if cam2d != null:
			cam2d.position = Vector2(1180.0, 700.0)
			cam2d.reset_smoothing()
		stage.call("sync_camera_2d", Vector2(1180.0, 700.0), Vector2.ONE)
		for _f4: int in range(10):
			for ac3: Node2D in [gu, shen, pei]:
				if ac3 != null:
					stage.call("sync_actor_state_3d", ac3, DT, 1, 0.0, 1.0, 0)
			stage.call("_process", DT)
			stage.call("step_stage_3d", DT, DT, gu.position, true, false)
		await _wait_draw(6)
		root.get_texture().get_image().save_png(r3_dir + "/r3_04_archway_silhouette_painted.png")
		print("[capture_painted_bg_r3_r4] Saved 7 R3 1080p stills in: ", r3_dir)

	if mode == "r4" or mode == "both":
		DirAccess.make_dir_recursive_absolute(r4_dir)
		sub_vp.msaa_3d = Viewport.MSAA_DISABLED
		pb.set_active_mode(true)
		stage.call("_refresh_all_actors_painted_lighting")
		gu.position = Vector2(1055.0, 825.0)
		if shen != null:
			shen.position = Vector2(1005.0, 845.0)
			shen.visible = true
		if pei != null:
			pei.position = Vector2(965.0, 835.0)
			pei.visible = true

		# Continuous real-gameplay waypoint route:
		# Street -> through Yaolu Gatehouse -> under Alchemy Eaves -> back out around Ancient Camphor -> onto Stone Arch Bridge
		var route: Array[Vector2] = [
			Vector2(1136.0, 730.0),
			Vector2(1240.0, 650.0),
			Vector2(1495.0, 562.0),
			Vector2(1240.0, 650.0),
			Vector2(1136.0, 730.0),
			Vector2(1065.0, 790.0),
			Vector2(905.0, 705.0),
			Vector2(745.0, 595.0),
			Vector2(825.0, 512.0),
			Vector2(745.0, 605.0),
			Vector2(1060.0, 835.0),
			Vector2(1165.0, 1020.0),
			Vector2(1165.0, 1265.0),
		]
		var wp_idx: int = 0
		var smooth_cam := Vector2(1180.0, 700.0)
		var r4_dt: float = 1.0 / 15.0
		var total_frames: int = 210 # 14.0 seconds @ 15 fps true 1.0x real-time gameplay speed
		for fi: int in range(total_frames):
			if wp_idx < route.size():
				gu.set("has_move_waypoint", true)
				gu.set("move_waypoint", route[wp_idx])
				if gu.position.distance_to(route[wp_idx]) <= 34.0:
					wp_idx += 1
			else:
				gu.set("has_move_waypoint", false)

			for _sub: int in range(4):
				ctrl.call("step_world_and_combat", 1.0 / 60.0, z_bounds)
			var tgt_cam := Vector2(
				clampf(gu.position.x, 960.0, 1440.0),
				clampf(gu.position.y, 540.0, 860.0)
			)
			smooth_cam = smooth_cam.lerp(tgt_cam, 0.22)
			if cam2d != null:
				cam2d.position = smooth_cam
				cam2d.reset_smoothing()
			stage.call("sync_camera_2d", smooth_cam, Vector2.ONE)
			for ac4: Node2D in [gu, shen, pei]:
				if ac4 != null and ac4.visible:
					stage.call("sync_actor_state_3d", ac4, r4_dt, 1, 0.0, 1.0, 0)
			stage.call("_process", r4_dt)
			stage.call("step_stage_3d", r4_dt, r4_dt, gu.position, true, false)
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/frame_%04d.jpg" % [r4_dir, fi], 0.96)
		print("[capture_painted_bg_r3_r4] Saved %d R4 1080p frames in: %s" % [total_frames, r4_dir])

	world.free()
	await process_frame
	quit(0)
