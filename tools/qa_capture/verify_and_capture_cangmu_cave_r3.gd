extends SceneTree
## Painted Backdrop Zone 3 (`cangmu_cave`) R3 Runtime Gate Suite & 1080p A/B Capture.
## Must run with isolated XDG_DATA_HOME / XDG_CONFIG_HOME / XDG_CACHE_HOME under xvfb-run + opengl3.
##
## Outputs:
##   - assets_src/painted_bg/cangmu_cave/qa/r3_runtime_gates.json
##   - assets_src/painted_bg/cangmu_cave/qa/r3_stills/r3_01..05_{painted,legacy}.png
##   - assets_src/painted_bg/cangmu_cave/qa/r3_stills/r3_closeup_01..04_*.png

const DT: float = 1.0 / 60.0
const VIEW_SZ := Vector2i(1920, 1080)


func _init() -> void:
	call_deferred("_run")


func _wait_draw(frames: int = 2) -> void:
	RenderingServer.render_loop_enabled = true
	for _i: int in range(frames):
		await process_frame
	await RenderingServer.frame_post_draw


func _measure_projection_pair(proj_img: Image, ref_img: Image) -> Dictionary:
	var w: int = mini(proj_img.get_width(), ref_img.get_width())
	var h: int = mini(proj_img.get_height(), ref_img.get_height())
	var p_rgb8: Image = proj_img
	if p_rgb8.get_format() != Image.FORMAT_RGB8:
		p_rgb8 = proj_img.duplicate() as Image
		p_rgb8.convert(Image.FORMAT_RGB8)
	var r_rgb8: Image = ref_img
	if r_rgb8.get_format() != Image.FORMAT_RGB8:
		r_rgb8 = ref_img.duplicate() as Image
		r_rgb8.convert(Image.FORMAT_RGB8)
	var pb: PackedByteArray = p_rgb8.get_data()
	var rb: PackedByteArray = r_rgb8.get_data()

	var abs_sum: float = 0.0
	var max_err: int = 0
	var n_samp: int = 0
	var stride_b: int = w * 3
	for y_s: int in range(0, h, 2):
		var ro: int = y_s * stride_b
		for x_s: int in range(0, w, 2):
			var b: int = ro + x_s * 3
			var dr: int = absi(int(pb[b]) - int(rb[b]))
			var dg: int = absi(int(pb[b + 1]) - int(rb[b + 1]))
			var db: int = absi(int(pb[b + 2]) - int(rb[b + 2]))
			abs_sum += float(dr + dg + db)
			max_err = maxi(max_err, maxi(dr, maxi(dg, db)))
			n_samp += 1

	var ref_edges := PackedByteArray()
	ref_edges.resize(w * h)
	ref_edges.fill(0)
	for y: int in range(2, h - 2):
		var ri: int = y * stride_b
		var rn: int = (y + 1) * stride_b
		var gr: int = y * w
		for x: int in range(2, w - 2):
			var idx: int = ri + x * 3
			var gx: int = absi(int(rb[idx + 3]) - int(rb[idx])) + absi(int(rb[idx + 4]) - int(rb[idx + 1])) + absi(int(rb[idx + 5]) - int(rb[idx + 2]))
			var gy: int = absi(int(rb[rn + x * 3]) - int(rb[idx])) + absi(int(rb[rn + x * 3 + 1]) - int(rb[idx + 1])) + absi(int(rb[rn + x * 3 + 2]) - int(rb[idx + 2]))
			if gx + gy > 36:
				ref_edges[gr + x] = 1

	var ed_sum: float = 0.0
	var ed_cnt: int = 0
	for y2: int in range(8, h - 8, 4):
		var rp: int = y2 * stride_b
		var rpn: int = (y2 + 1) * stride_b
		for x2: int in range(8, w - 8, 4):
			var pidx: int = rp + x2 * 3
			var pgx: int = absi(int(pb[pidx + 3]) - int(pb[pidx])) + absi(int(pb[pidx + 4]) - int(pb[pidx + 1])) + absi(int(pb[pidx + 5]) - int(pb[pidx + 2]))
			var pgy: int = absi(int(pb[rpn + x2 * 3]) - int(pb[pidx])) + absi(int(pb[rpn + x2 * 3 + 1]) - int(pb[pidx + 1])) + absi(int(pb[rpn + x2 * 3 + 2]) - int(pb[pidx + 2]))
			if pgx + pgy <= 36:
				continue
			var best_d2: float = 25.0
			for dy: int in range(-4, 5):
				var roff: int = (y2 + dy) * w
				for dx: int in range(-4, 5):
					if ref_edges[roff + x2 + dx] == 1:
						var d2: float = float(dx * dx + dy * dy)
						if d2 < best_d2:
							best_d2 = d2
			ed_sum += sqrt(best_d2)
			ed_cnt += 1

	return {
		"mean_abs_err_255": snappedf(abs_sum / maxf(1.0, float(n_samp * 3)), 0.001),
		"max_abs_err_255": max_err,
		"mean_edge_shift_px": snappedf(ed_sum / maxf(1.0, float(ed_cnt)), 0.001),
		"edge_samples": ed_cnt,
	}


func _measure_silhouette_mask(pb: PaintedBackdrop3D) -> Dictionary:
	var vp_f: SubViewport = pb.get("_vp_mask_full") as SubViewport
	var vp_v: SubViewport = pb.get("_vp_mask_vis") as SubViewport
	if vp_f == null or vp_v == null:
		return {"full_px": 0, "vis_px": 0, "occ_px": 0, "pinhole_px": 0}
	var im_f: Image = vp_f.get_texture().get_image()
	var im_v: Image = vp_v.get_texture().get_image()
	im_f.convert(Image.FORMAT_RGB8)
	im_v.convert(Image.FORMAT_RGB8)
	var w: int = im_f.get_width()
	var h: int = im_f.get_height()
	var df: PackedByteArray = im_f.get_data()
	var dv: PackedByteArray = im_v.get_data()

	var full_px: int = 0
	var vis_px: int = 0
	var occ_px: int = 0
	var occ_grid := PackedByteArray()
	occ_grid.resize(w * h)
	occ_grid.fill(0)
	var full_grid := PackedByteArray()
	full_grid.resize(w * h)
	full_grid.fill(0)

	for i: int in range(w * h):
		var f_on: bool = int(df[i * 3]) > 128
		if f_on:
			full_px += 1
			full_grid[i] = 1
			if int(dv[i * 3]) > 128:
				vis_px += 1
			else:
				occ_px += 1
				occ_grid[i] = 1

	var pinhole_px: int = 0
	if occ_px > 0:
		for y: int in range(2, h - 2):
			var r0: int = y * w
			for x: int in range(2, w - 2):
				var idx: int = r0 + x
				if full_grid[idx] == 1 and occ_grid[idx] == 0:
					var nb_occ: int = int(occ_grid[idx - 1]) + int(occ_grid[idx + 1]) + int(occ_grid[idx - w]) + int(occ_grid[idx + w])
					if nb_occ >= 3:
						pinhole_px += 1

	return {
		"full_px": full_px,
		"vis_px": vis_px,
		"occ_px": occ_px,
		"visible_ratio": snappedf(float(vis_px) / maxf(1.0, float(full_px)), 0.001),
		"pinhole_px": pinhole_px,
	}


func _save_2x_crop(src: Image, cx: int, cy: int, cw: int, ch: int, out_path: String) -> void:
	var x0: int = clampi(cx - cw / 2, 0, maxi(0, src.get_width() - cw))
	var y0: int = clampi(cy - ch / 2, 0, maxi(0, src.get_height() - ch))
	var sub: Image = src.get_region(Rect2i(x0, y0, cw, ch))
	sub.resize(cw * 2, ch * 2, Image.INTERPOLATE_NEAREST)
	sub.save_png(out_path)


func _world_to_screen(world_xy: Vector2, cam_xy: Vector2) -> Vector2i:
	return Vector2i(int(round(960.0 + (world_xy.x - cam_xy.x))), int(round(540.0 + (world_xy.y - cam_xy.y))))


func _measure_actor_contrast(img: Image, screen_pt: Vector2i) -> Dictionary:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var t_sum: float = 0.0
	var t_cnt: int = 0
	for y: int in range(maxi(0, screen_pt.y - 68), mini(h, screen_pt.y - 18)):
		for x: int in range(maxi(0, screen_pt.x - 16), mini(w, screen_pt.x + 16)):
			var c: Color = img.get_pixel(x, y)
			t_sum += (0.299 * c.r + 0.587 * c.g + 0.114 * c.b) * 255.0
			t_cnt += 1
	var g_sum: float = 0.0
	var g_cnt: int = 0
	for y2: int in range(maxi(0, screen_pt.y - 12), mini(h, screen_pt.y + 32), 2):
		for x2: int in range(maxi(0, screen_pt.x - 58), mini(w, screen_pt.x + 58), 2):
			if abs(x2 - screen_pt.x) < 26 and y2 < screen_pt.y + 8:
				continue
			var cg: Color = img.get_pixel(x2, y2)
			g_sum += (0.299 * cg.r + 0.587 * cg.g + 0.114 * cg.b) * 255.0
			g_cnt += 1
	var tl: float = t_sum / maxf(1.0, float(t_cnt))
	var gl: float = g_sum / maxf(1.0, float(g_cnt))
	return {
		"torso_luma_255": snappedf(tl, 0.1),
		"ground_luma_255": snappedf(gl, 0.1),
		"torso_to_ground_ratio": snappedf(tl / maxf(1.0, gl), 0.001),
	}


func _measure_frame_neon_and_luma(img: Image) -> Dictionary:
	var rgb8: Image = img
	if rgb8.get_format() != Image.FORMAT_RGB8:
		rgb8 = img.duplicate() as Image
		rgb8.convert(Image.FORMAT_RGB8)
	var data: PackedByteArray = rgb8.get_data()
	var w: int = rgb8.get_width()
	var h: int = rgb8.get_height()
	var stride: int = w * 3
	var luma_sum: float = 0.0
	var neon_cnt: int = 0
	var total: int = 0
	for y: int in range(0, h, 2):
		var ro: int = y * stride
		for x: int in range(0, w, 2):
			var b: int = ro + x * 3
			var r: float = float(data[b]) / 255.0
			var g: float = float(data[b + 1]) / 255.0
			var bl: float = float(data[b + 2]) / 255.0
			var cmax: float = maxf(r, maxf(g, bl))
			var cmin: float = minf(r, minf(g, bl))
			var sat: float = (cmax - cmin) / cmax if cmax > 0.001 else 0.0
			luma_sum += 0.299 * r + 0.587 * g + 0.114 * bl
			if sat > 0.72 and cmax > 0.55:
				neon_cnt += 1
			total += 1
	return {
		"mean_luma": snappedf(luma_sum / maxf(1.0, float(total)), 0.001),
		"neon_pct": snappedf(float(neon_cnt) * 100.0 / maxf(1.0, float(total)), 0.0001),
	}


func _sync_cam_and_actors(
	stage: Node,
	cam2d: Camera2D,
	cam_pos: Vector2,
	actors_pos: Array,
	_z_bounds: Rect2,
	steps: int = 12
) -> void:
	for item: Dictionary in actors_pos:
		var ac: Node2D = item["node"] as Node2D
		if ac == null:
			continue
		ac.position = item["pos"] as Vector2
		if item.has("dir"):
			ac.set("facing_dir", (item["dir"] as Vector2).normalized())
		ac.set("velocity", Vector2.ZERO)
		ac.set("_anim_state", "idle")
	if cam2d != null:
		cam2d.position = cam_pos
		cam2d.reset_smoothing()
	stage.call("sync_camera_2d", cam_pos, Vector2.ONE)
	stage.call("_refresh_all_actors_painted_lighting")
	var lead_pos: Vector2 = actors_pos[0]["pos"] as Vector2
	for _s: int in range(steps):
		for item2: Dictionary in actors_pos:
			var ac2: Node2D = item2["node"] as Node2D
			if ac2 != null:
				stage.call("sync_actor_state_3d", ac2, DT, 1, 0.0, 1.0, 0)
		stage.call("_process", DT)
		stage.call("step_stage_3d", DT, DT, lead_pos, true, false)


func _run() -> void:
	var xdg_data: String = OS.get_environment("XDG_DATA_HOME").strip_edges()
	var home_dir: String = OS.get_environment("HOME").strip_edges()
	if xdg_data == "" or (home_dir != "" and xdg_data == home_dir + "/.local/share"):
		printerr("[verify_cangmu_cave_r3] ERROR: Must run with isolated XDG_* directories.")
		quit(2)
		return

	var repo_root: String = ProjectSettings.globalize_path("res://..").simplify_path()
	var qa_dir: String = repo_root + "/assets_src/painted_bg/cangmu_cave/qa"
	var stills_dir: String = qa_dir + "/r3_stills"
	DirAccess.make_dir_recursive_absolute(stills_dir)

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

	var report: Dictionary = {"zone_id": "cangmu_cave"}
	var failures: Array[String] = []
	var z_bounds := Rect2(0.0, 0.0, 2400.0, 1400.0)

	# =========================================================================
	# GATE 1: PROJECTION MATH GATE (3 CAMERAS @ 1920x1080 vs whitebox/color.png)
	# =========================================================================
	var wb_color_path: String = repo_root + "/assets_src/painted_bg/cangmu_cave/whitebox/color.png"
	var wb_img: Image = Image.load_from_file(wb_color_path)
	var wb_tex: ImageTexture = ImageTexture.create_from_image(wb_img)
	var stage_sc: GDScript = load("res://src/presentation/world3d/qinglan_stage_3d.gd") as GDScript
	var solo_stage: Node2D = stage_sc.new() as Node2D
	solo_stage.name = "SoloStageProjTest"
	root.add_child(solo_stage)
	var empty_lights: Array[Dictionary] = []
	solo_stage.call("build_zone_3d", "cangmu_cave", empty_lights)
	var solo_vp: SubViewport = solo_stage.get("sub_vp") as SubViewport
	solo_vp.size = VIEW_SZ
	var raw_cfg_txt: String = FileAccess.get_file_as_string("res://data/painted_bg/cangmu_cave.json")
	var cfg_dict: Dictionary = JSON.parse_string(raw_cfg_txt) as Dictionary
	var ok_ov: bool = bool(solo_stage.call("setup_painted_backdrop_override", cfg_dict, {
		"res://assets/painted_bg/cangmu_cave/backdrop.png": wb_tex
	}, "cangmu_cave"))
	var solo_pb: PaintedBackdrop3D = solo_stage.get("painted_backdrop") as PaintedBackdrop3D
	if solo_pb != null:
		solo_pb.set("overlays_enabled", false)
		for pm_v: Variant in (solo_pb.get("_all_proj_mats") as Array):
			if pm_v is ShaderMaterial:
				(pm_v as ShaderMaterial).set_shader_parameter("enable_overlays", false)
	var w_part: GPUParticles3D = solo_stage.get("weather_particles_3d") as GPUParticles3D
	if w_part != null:
		w_part.visible = false
	var l_part: GPUParticles3D = solo_stage.get("leaf_particles_3d") as GPUParticles3D
	if l_part != null:
		l_part.visible = false

	var proj_cams: Array[Dictionary] = [
		{"id": "cam1_west_entry", "pos": Vector2(960.0, 860.0)},
		{"id": "cam2_north_mid", "pos": Vector2(1180.0, 540.0)},
		{"id": "cam3_wolf_altar", "pos": Vector2(1440.0, 560.0)},
	]
	var proj_res: Array[Dictionary] = []
	var worst_err: float = 0.0
	var worst_edge: float = 0.0
	for pc: Dictionary in proj_cams:
		var cpos: Vector2 = pc["pos"] as Vector2
		var clamped_c := Vector2(clampf(cpos.x, 960.0, 2400.0 - 960.0), clampf(cpos.y, 540.0, 1400.0 - 540.0))
		solo_stage.call("sync_camera_2d", clamped_c, Vector2.ONE)
		await _wait_draw(2)
		var got_im: Image = solo_vp.get_texture().get_image()
		var rx0: int = int(round(clamped_c.x - 960.0))
		var ry0: int = int(round(clamped_c.y - 540.0))
		var ref_crop: Image = wb_img.get_region(Rect2i(rx0, ry0, 1920, 1080))
		var m_d: Dictionary = _measure_projection_pair(got_im, ref_crop)
		m_d["camera_id"] = pc["id"]
		m_d["cam_pos"] = [clamped_c.x, clamped_c.y]
		proj_res.append(m_d)
		worst_err = maxf(worst_err, float(m_d["mean_abs_err_255"]))
		worst_edge = maxf(worst_edge, float(m_d["mean_edge_shift_px"]))
	print("[PROGRESS] Gate1 done: err=%.3f edge=%.3f" % [worst_err, worst_edge])

	var g1_pass: bool = ok_ov and worst_err <= 2.5 and worst_edge <= 1.0
	if not g1_pass:
		failures.append("Gate1 Projection failed: ok=%s err=%.3f edge=%.3f" % [str(ok_ov), worst_err, worst_edge])
	report["projection_math_gate"] = {
		"pass": g1_pass,
		"worst_mean_err_255": snappedf(worst_err, 0.001),
		"worst_edge_shift_px": snappedf(worst_edge, 0.001),
		"cameras": proj_res,
	}
	solo_stage.free()
	await process_frame

	# =========================================================================
	# FULL QINGLAN_WORLD SIMULATION IN `cangmu_cave`
	# =========================================================================
	var w_packed: PackedScene = load("res://src/presentation/world/qinglan_world.tscn") as PackedScene
	var world: Node = w_packed.instantiate()
	root.add_child(world)
	world.call("load_zone", "cangmu_cave", "from_pass", false)
	for _w0: int in range(3):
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
	var pb: PaintedBackdrop3D = stage.get("painted_backdrop") as PaintedBackdrop3D
	if pb == null or not pb.is_loaded or not pb.is_active:
		printerr("[verify_cangmu_cave_r3] ERROR: PaintedBackdrop3D did not activate for cangmu_cave!")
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
	var enemy_list: Array = []
	var e_arr_v: Variant = ctrl.get("enemy_actors")
	if e_arr_v is Array:
		for e_v: Variant in (e_arr_v as Array):
			if e_v is Node2D:
				enemy_list.append(e_v as Node2D)
				stage.call("ensure_actor_3d", e_v as Node2D, 1.0)
	if cam2d != null:
		cam2d.position_smoothing_enabled = false
		cam2d.zoom = Vector2.ONE
	print("[PROGRESS] World loaded & actors ready (enemies=%d)." % enemy_list.size())

	# =========================================================================
	# GATE 5: 5 LIVE 3D INTERACTABLES + 2 STATIC STELES HIDDEN + F9 TOGGLE
	# =========================================================================
	var env_root: Node3D = stage.get("zone_env_root") as Node3D
	var live_names: Array[String] = [
		"InteractProp3D_barrier_vine",
		"InteractProp3D_shortcut_gate",
		"InteractProp3D_herb_cave_stealth",
		"InteractProp3D_chest_poxue_pendant",
		"InteractProp3D_ancient_remains",
	]
	var live_vis: Dictionary = {}
	var all_live_ok: bool = true
	for lnm: String in live_names:
		var ln: Node3D = env_root.get_node_or_null(lnm) as Node3D
		var lv: bool = (ln != null and _any_mesh_visible(ln))
		live_vis[lnm] = lv
		if not lv:
			all_live_ok = false

	var stele_mid_n: Node3D = env_root.get_node_or_null("SteleCaveMid3D") as Node3D
	var stele_altar_n: Node3D = env_root.get_node_or_null("SteleWolfAltar3D") as Node3D
	var stele_mid_hidden: bool = (stele_mid_n == null or not _any_mesh_visible(stele_mid_n))
	var stele_altar_hidden: bool = (stele_altar_n == null or not _any_mesh_visible(stele_altar_n))

	pb.set_active_mode(false)
	var f9_off_ok: bool = (not pb.is_active) and (stele_mid_n == null or _any_mesh_visible(stele_mid_n)) and (stele_altar_n == null or _any_mesh_visible(stele_altar_n))
	pb.set_active_mode(true)
	var f9_on_ok: bool = pb.is_active and (stele_mid_n == null or not _any_mesh_visible(stele_mid_n)) and (stele_altar_n == null or not _any_mesh_visible(stele_altar_n))
	var g5_pass: bool = all_live_ok and stele_mid_hidden and stele_altar_hidden and f9_off_ok and f9_on_ok
	if not g5_pass:
		failures.append("Gate5 Live3D/F9 failed: live=%s stele_mid_hid=%s stele_altar_hid=%s f9_off=%s f9_on=%s" % [
			str(live_vis), str(stele_mid_hidden), str(stele_altar_hidden), str(f9_off_ok), str(f9_on_ok)
		])
	report["live_interactables_and_f9_gate"] = {
		"pass": g5_pass,
		"live_3d_visible": live_vis,
		"stele_cave_mid_hidden_in_painted": stele_mid_hidden,
		"stele_wolf_altar_hidden_in_painted": stele_altar_hidden,
		"f9_toggle_symmetric": (f9_off_ok and f9_on_ok),
	}
	print("[PROGRESS] Gate5 done: pass=%s live=%s" % [str(g5_pass), str(live_vis)])

	# =========================================================================
	# GATE 2: 9 OCCLUSION / G2 BAGUA ALTAR & STAIRS / DUAL STELES / ROOT CHECKPOINTS
	# =========================================================================
	shen.position = Vector2(50.0, 50.0)
	pei.position = Vector2(90.0, 50.0)
	stage.call("sync_actor_state_3d", shen, DT, 1, 0.0, 1.0, 0)
	stage.call("sync_actor_state_3d", pei, DT, 1, 0.0, 1.0, 0)
	# Temporarily move enemies off-screen for clean single-actor silhouette measurement
	var saved_enemy_pos: Array[Vector2] = []
	for e_n: Node2D in enemy_list:
		saved_enemy_pos.append(e_n.position)
		e_n.position = Vector2(-500.0, -500.0)
		stage.call("sync_actor_state_3d", e_n, DT, 1, 0.0, 1.0, 0)

	var ckpts: Array[Dictionary] = [
		{"id": "01_west_entry_clear", "pos": Vector2(460.0, 1085.0), "cam": Vector2(960.0, 860.0), "expect_occ": false, "check_pinhole": false},
		{"id": "02_behind_gnarled_root_0", "pos": Vector2(242.0, 910.0), "cam": Vector2(960.0, 860.0), "expect_occ": true, "check_pinhole": true},
		{"id": "03_mid_stone_stairs_walkable", "pos": Vector2(1078.0, 912.0), "cam": Vector2(1100.0, 820.0), "expect_occ": false, "check_pinhole": false},
		{"id": "04_behind_stele_cave_mid", "pos": Vector2(1290.0, 745.0), "cam": Vector2(1220.0, 700.0), "expect_occ": true, "check_pinhole": false},
		{"id": "05_front_stele_cave_mid", "pos": Vector2(1290.0, 795.0), "cam": Vector2(1220.0, 700.0), "expect_occ": false, "check_pinhole": false},
		{"id": "06_altar_stone_stairs_walkable", "pos": Vector2(1485.0, 612.0), "cam": Vector2(1440.0, 600.0), "expect_occ": false, "check_pinhole": false},
		{"id": "07_bagua_altar_center_g2", "pos": Vector2(1980.0, 545.0), "cam": Vector2(1440.0, 560.0), "expect_occ": false, "check_pinhole": false},
		{"id": "08_behind_altar_broken_pillar", "pos": Vector2(1905.0, 668.0), "cam": Vector2(1440.0, 560.0), "expect_occ": true, "check_pinhole": true},
		{"id": "09_behind_stele_wolf_altar", "pos": Vector2(1654.0, 480.0), "cam": Vector2(1440.0, 560.0), "expect_occ": true, "check_pinhole": false},
	]
	var ckpt_results: Array[Dictionary] = []
	var g2_pass: bool = true
	for ck: Dictionary in ckpts:
		var c_pos: Vector2 = ck["pos"] as Vector2
		var c_cam: Vector2 = ck["cam"] as Vector2
		_sync_cam_and_actors(stage, cam2d, c_cam, [
			{"node": gu, "pos": c_pos, "dir": Vector2(0.0, 1.0)},
		], z_bounds, 4)
		await _wait_draw(2)
		var sm: Dictionary = _measure_silhouette_mask(pb)
		var occ_px: int = int(sm["occ_px"])
		var pin_px: int = int(sm["pinhole_px"])
		var exp_occ: bool = bool(ck["expect_occ"])
		var ok_c: bool = (occ_px >= 40) if exp_occ else (occ_px <= 2)
		if bool(ck["check_pinhole"]) and pin_px > 2:
			ok_c = false
		if not ok_c:
			g2_pass = false
			failures.append("Gate2 %s failed: occ=%d pin=%d exp_occ=%s" % [str(ck["id"]), occ_px, pin_px, str(exp_occ)])
		sm["id"] = ck["id"]
		sm["pos_px"] = [c_pos.x, c_pos.y]
		sm["expect_occ"] = exp_occ
		sm["pass"] = ok_c
		ckpt_results.append(sm)
	report["occlusion_h1_g2_gate"] = {
		"pass": g2_pass,
		"checkpoints": ckpt_results,
	}
	print("[PROGRESS] Gate2 done: pass=%s" % str(g2_pass))

	# Restore enemies for stills & remaining gates
	for ei: int in range(enemy_list.size()):
		var en_r: Node2D = enemy_list[ei] as Node2D
		en_r.position = saved_enemy_pos[ei]
		stage.call("sync_actor_state_3d", en_r, DT, 1, 0.0, 1.0, 0)

	# =========================================================================
	# GATE 4: GROUNDING (5 SPOTS INCL. STAIRS & ALTAR) + 240-FRAME IDLE FOOT-LOCK
	# =========================================================================
	var ground_samples: Array[Dictionary] = []
	var g4_pass: bool = true
	var actors_map: Dictionary = stage.get("actor_3d_map") as Dictionary
	var gu_a3d: Node3D = actors_map.get(gu.get_instance_id()) as Node3D
	for g_def: Array in [
		["west_entry_corridor", Vector2(360.0, 1085.0)],
		["north_stealth_chamber", Vector2(980.0, 320.0)],
		["mid_stone_stairs", Vector2(1078.0, 912.0)],
		["altar_stone_stairs", Vector2(1485.0, 612.0)],
		["bagua_wolf_altar", Vector2(1980.0, 545.0)],
	]:
		var gp: Vector2 = g_def[1] as Vector2
		_sync_cam_and_actors(stage, cam2d, Vector2(clampf(gp.x, 960.0, 1440.0), clampf(gp.y, 540.0, 860.0)), [
			{"node": gu, "pos": gp, "dir": Vector2(0.4, 0.9)},
		], z_bounds, 4)
		var g_h: float = float(stage.call("sample_ground_height", gp))
		var foot_err: float = (gu_a3d.position.y - g_h) if gu_a3d != null else 999.0
		var ok_g: bool = foot_err >= -0.008 and foot_err <= 0.025
		if not ok_g:
			g4_pass = false
			failures.append("Gate4 grounding %s err=%.4fm" % [str(g_def[0]), foot_err])
		ground_samples.append({
			"spot": g_def[0],
			"pos_px": [gp.x, gp.y],
			"ground_y_m": snappedf(g_h, 0.0001),
			"actor_y_m": snappedf(gu_a3d.position.y if gu_a3d != null else -99.0, 0.0001),
			"err_m": snappedf(foot_err, 0.0001),
			"pass": ok_g,
		})

	# 240-frame idle stability on Bagua Wolf King Altar (1980, 545)
	_sync_cam_and_actors(stage, cam2d, Vector2(1440.0, 560.0), [
		{"node": gu, "pos": Vector2(1980.0, 545.0), "dir": Vector2(0.0, 1.0)},
	], z_bounds, 6)
	var base_y: float = gu_a3d.position.y if gu_a3d != null else 0.0
	var max_drift_m: float = 0.0
	for _fi: int in range(240):
		stage.call("sync_actor_state_3d", gu, DT, 1, 0.0, 1.0, 0)
		stage.call("_process", DT)
		stage.call("step_stage_3d", DT, DT, Vector2(1980.0, 545.0), true, false)
		if gu_a3d != null:
			max_drift_m = maxf(max_drift_m, absf(gu_a3d.position.y - base_y))
	var drift_mm: float = max_drift_m * 1000.0
	var idle_ok: bool = drift_mm <= 2.0
	if not idle_ok:
		g4_pass = false
		failures.append("Gate4 240f idle drift=%.3fmm > 2.0mm" % drift_mm)
	report["grounding_and_idle_gate"] = {
		"pass": g4_pass,
		"samples": ground_samples,
		"idle_240f_max_drift_mm": snappedf(drift_mm, 0.001),
		"idle_240f_pass": idle_ok,
	}
	print("[PROGRESS] Gate4 done: drift=%.3fmm pass=%s" % [drift_mm, str(g4_pass)])

	# =========================================================================
	# 5 R3 1080p COMPOSITE A/B STILLS + 4 2x CLOSEUPS + GATE 3 AB-14 + T4-W1-01
	# =========================================================================
	var stills_spec: Array[Dictionary] = [
		{
			"id": "r3_01_west_entry_braziers_vine",
			"cam": Vector2(960.0, 860.0),
			"gu": Vector2(440.0, 1085.0), "gu_dir": Vector2(0.85, 0.25),
			"shen": Vector2(365.0, 1098.0), "shen_dir": Vector2(0.75, 0.35),
			"pei": Vector2(515.0, 1068.0), "pei_dir": Vector2(0.85, 0.20),
			"hl": "",
		},
		{
			"id": "r3_02_north_stealth_golem",
			"cam": Vector2(1040.0, 540.0),
			"gu": Vector2(885.0, 310.0), "gu_dir": Vector2(0.35, 0.90),
			"shen": Vector2(950.0, 295.0), "shen_dir": Vector2(0.15, 0.95),
			"pei": Vector2(1045.0, 305.0), "pei_dir": Vector2(-0.25, 0.92),
			"hl": "",
		},
		{
			"id": "r3_03_mid_stairs_stele_pool",
			"cam": Vector2(1220.0, 820.0),
			"gu": Vector2(1210.0, 795.0), "gu_dir": Vector2(0.65, -0.50),
			"shen": Vector2(1140.0, 845.0), "shen_dir": Vector2(0.55, -0.45),
			"pei": Vector2(1078.0, 912.0), "pei_dir": Vector2(0.55, -0.55),
			"hl": "stele_cave_mid",
		},
		{
			"id": "r3_04_wolf_king_bagua_altar",
			"cam": Vector2(1440.0, 560.0),
			"gu": Vector2(1855.0, 562.0), "gu_dir": Vector2(0.92, -0.15),
			"shen": Vector2(1815.0, 505.0), "shen_dir": Vector2(0.82, 0.55),
			"pei": Vector2(1820.0, 616.0), "pei_dir": Vector2(0.88, -0.35),
			"hl": "stele_wolf_altar",
		},
		{
			"id": "r3_05_root_pillar_occlusion",
			"cam": Vector2(1440.0, 560.0),
			"gu": Vector2(1905.0, 668.0), "gu_dir": Vector2(0.30, 0.90),
			"shen": Vector2(1654.0, 480.0), "shen_dir": Vector2(0.20, 0.95),
			"pei": Vector2(1435.0, 445.0), "pei_dir": Vector2(0.35, 0.85),
			"hl": "",
		},
	]

	var ab14_report: Dictionary = {}
	var t4_w1_report: Dictionary = {}
	var g3_pass: bool = true
	var valid_hl: Dictionary = {"stele_cave_mid": true, "stele_wolf_altar": true}

	for sc: Dictionary in stills_spec:
		var sid: String = str(sc["id"])
		var cpos: Vector2 = sc["cam"] as Vector2
		var hl_id: String = str(sc["hl"])
		pb.set_interactable_highlights(hl_id, hl_id, hl_id != "", valid_hl)

		pb.set_active_mode(true)
		var sync_arr: Array = [
			{"node": gu, "pos": sc["gu"], "dir": sc["gu_dir"]},
			{"node": shen, "pos": sc["shen"], "dir": sc["shen_dir"]},
			{"node": pei, "pos": sc["pei"], "dir": sc["pei_dir"]},
		]
		for e_s: Node2D in enemy_list:
			sync_arr.append({"node": e_s, "pos": e_s.position, "dir": Vector2(-0.85, 0.35)})
		_sync_cam_and_actors(stage, cam2d, cpos, sync_arr, z_bounds, 8)
		await _wait_draw(2)
		var img_p: Image = root.get_texture().get_image()
		img_p.save_png("%s/%s_painted.png" % [stills_dir, sid])

		if sid == "r3_04_wolf_king_bagua_altar":
			var sp_ba: Vector2i = _world_to_screen(Vector2(1920.0, 550.0), cpos)
			_save_2x_crop(img_p, sp_ba.x, sp_ba.y - 24, 480, 300, "%s/r3_closeup_01_wolf_king_bagua_2x.png" % stills_dir)
			for aname_def: Array in [["gu_changqing", sc["gu"]], ["shen_qinghe", sc["shen"]], ["pei_zhao", sc["pei"]]]:
				var anm2: String = str(aname_def[0])
				var apos2: Vector2 = aname_def[1] as Vector2
				var c_m: Dictionary = _measure_actor_contrast(img_p, _world_to_screen(apos2, cpos))
				var lm_v: Vector3 = pb.sample_local_light_mult(apos2)
				var lm_ok: bool = lm_v.x >= 0.70 and lm_v.x <= 1.30 and lm_v.y >= 0.70 and lm_v.y <= 1.30 and lm_v.z >= 0.70 and lm_v.z <= 1.30
				var ratio_ok: bool = float(c_m["torso_to_ground_ratio"]) >= 0.60
				c_m["local_light_mult"] = [snappedf(lm_v.x, 0.001), snappedf(lm_v.y, 0.001), snappedf(lm_v.z, 0.001)]
				c_m["pass"] = lm_ok and ratio_ok
				if not (lm_ok and ratio_ok):
					g3_pass = false
					failures.append("Gate3 AB-14 %s failed: ratio=%s mult=%s" % [anm2, str(c_m["torso_to_ground_ratio"]), str(c_m["local_light_mult"])])
				ab14_report[anm2] = c_m
			t4_w1_report = _measure_frame_neon_and_luma(img_p)
			var t4_ok: bool = float(t4_w1_report["neon_pct"]) < 0.2 and float(t4_w1_report["mean_luma"]) > 0.08
			t4_w1_report["pass"] = t4_ok
			if not t4_ok:
				g3_pass = false
				failures.append("Gate3 T4-W1-01 failed: %s" % str(t4_w1_report))
		elif sid == "r3_03_mid_stairs_stele_pool":
			var sp_st: Vector2i = _world_to_screen(Vector2(1210.0, 775.0), cpos)
			_save_2x_crop(img_p, sp_st.x, sp_st.y - 10, 440, 280, "%s/r3_closeup_02_steles_highlight_2x.png" % stills_dir)
		elif sid == "r3_01_west_entry_braziers_vine":
			var sp_bv: Vector2i = _world_to_screen(Vector2(505.0, 995.0), cpos)
			_save_2x_crop(img_p, sp_bv.x, sp_bv.y - 15, 460, 290, "%s/r3_closeup_03_braziers_vine_gate_2x.png" % stills_dir)
		elif sid == "r3_05_root_pillar_occlusion":
			var sp_oc: Vector2i = _world_to_screen(Vector2(1785.0, 575.0), cpos)
			_save_2x_crop(img_p, sp_oc.x, sp_oc.y - 10, 460, 290, "%s/r3_closeup_04_root_pillar_silhouette_2x.png" % stills_dir)

		pb.set_active_mode(false)
		stage.call("_refresh_all_actors_painted_lighting")
		await _wait_draw(2)
		var img_l: Image = root.get_texture().get_image()
		img_l.save_png("%s/%s_legacy.png" % [stills_dir, sid])
		print("[PROGRESS] Captured %s painted+legacy" % sid)

	report["ab14_readability_gate"] = {
		"pass": g3_pass,
		"actors": ab14_report,
		"t4_w1_01_cave_palette": t4_w1_report,
	}

	# =========================================================================
	# GATE 6: 1080p PERFORMANCE FRAME-TIME GATE (painted vs legacy <= +10%)
	# =========================================================================
	pb.set_active_mode(true)
	await _wait_draw(3)
	var t0_p: int = Time.get_ticks_usec()
	for _fp: int in range(12):
		await process_frame
	var painted_ms: float = float(Time.get_ticks_usec() - t0_p) / 12000.0

	pb.set_active_mode(false)
	await _wait_draw(3)
	var t0_l: int = Time.get_ticks_usec()
	for _fl: int in range(12):
		await process_frame
	var legacy_ms: float = float(Time.get_ticks_usec() - t0_l) / 12000.0
	var delta_pct: float = ((painted_ms - legacy_ms) / maxf(0.1, legacy_ms)) * 100.0
	var g6_pass: bool = delta_pct <= 10.0
	if not g6_pass:
		failures.append("Gate6 Perf delta=+%.2f%% > +10%% (painted=%.2fms legacy=%.2fms)" % [delta_pct, painted_ms, legacy_ms])
	report["performance_frame_time_gate"] = {
		"pass": g6_pass,
		"painted_ms": snappedf(painted_ms, 0.01),
		"legacy_ms": snappedf(legacy_ms, 0.01),
		"delta_pct": snappedf(delta_pct, 0.01),
		"renderer_note": "software_opengl3_llvmpipe_headless_only",
	}

	report["failures"] = failures
	report["all_gates_pass"] = failures.is_empty()

	var f_out: FileAccess = FileAccess.open(qa_dir + "/r3_runtime_gates.json", FileAccess.WRITE)
	f_out.store_string(JSON.stringify(report, "  ") + "\n")
	f_out.close()

	print("[verify_cangmu_cave_r3] all_gates_pass=%s failures=%s" % [str(failures.is_empty()), str(failures)])
	print("  Gate1 Proj: err=%.3f/255 edge=%.3fpx pass=%s" % [worst_err, worst_edge, str(g1_pass)])
	print("  Gate2 Occl/G2/Steles: pass=%s" % str(g2_pass))
	print("  Gate3 AB-14+T4W1: pass=%s" % str(g3_pass))
	print("  Gate4 Ground/240fIdle: drift=%.3fmm pass=%s" % [drift_mm, str(g4_pass)])
	print("  Gate5 Live3D/F9: pass=%s" % str(g5_pass))
	print("  Gate6 Perf: painted=%.2fms legacy=%.2fms delta=%.2f%% pass=%s" % [painted_ms, legacy_ms, delta_pct, str(g6_pass)])
	quit(0 if failures.is_empty() else 1)


func _any_mesh_visible(root_n: Node3D) -> bool:
	var st: Array[Node] = [root_n]
	while not st.is_empty():
		var c: Node = st.pop_back() as Node
		for ch: Node in c.get_children():
			st.append(ch)
		if c is MeshInstance3D and (c as MeshInstance3D).visible:
			return true
	return false
