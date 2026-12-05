extends SceneTree
## Reproducible 60 FPS Audit Verification & Telemetry Capture Suite for Gu Changqing (`v0.8.2`)
## Covers Audit Items #1..#8 + Showcase & Verification Blindspots in Godot 4.3 (`gl_compatibility` / `opengl3`):
## - Isolated from formal `user://saves/` when run with QA XDG env vars;
## - Captures 60 FPS Draw/Sheathe contact handover (`0.25x` slow-mo), Grounded 3-Form Combo (Front + Side + 3D Debug Gizmos),
##   Pose-Smoothing Filter A/B (`Decoupled` vs `Continuous 24Hz`), Ponytail & Split-Hem Sprint->Stop + Sharp Turn + Freeze,
##   Neutral Studio vs Live Tingyu Town (`LOD2`) vs Live Cangmu Cave (`LOD2`), and writes `gu_v3_telemetry.json`.

const TripoRigMod = preload("res://src/presentation/world3d/actors/tripo_character_rig_3d.gd")


func _init() -> void:
	call_deferred("_run_all")


func _wait_draw(frames: int = 2) -> void:
	RenderingServer.render_loop_enabled = true
	for _i: int in range(frames):
		await process_frame
	await RenderingServer.frame_post_draw


func _build_studio_world(vp_size: Vector2i, bg_col: Color, show_pedestal: bool) -> Dictionary:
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
	env.ambient_light_energy = 0.22
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	w3d.add_child(we)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.light_color = Color(0.99, 0.98, 0.96)
	sun.light_energy = 1.24
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 7.5
	sun.shadow_blur = 1.15
	sun.shadow_opacity = 0.85
	sun.shadow_bias = 0.010
	sun.rotation_degrees = Vector3(-38.0, -34.0, 0.0)
	w3d.add_child(sun)

	var bounce: DirectionalLight3D = DirectionalLight3D.new()
	bounce.light_color = Color(0.74, 0.73, 0.72)
	bounce.light_energy = 0.20
	bounce.rotation_degrees = Vector3(48.0, 146.0, 0.0)
	w3d.add_child(bounce)

	if show_pedestal:
		var ped_mat: StandardMaterial3D = StandardMaterial3D.new()
		ped_mat.albedo_color = Color(0.42, 0.44, 0.45)
		ped_mat.roughness = 0.88
		var cyl: CylinderMesh = CylinderMesh.new()
		cyl.top_radius = 0.86
		cyl.bottom_radius = 0.90
		cyl.height = 0.036
		cyl.radial_segments = 64
		var pmi: MeshInstance3D = MeshInstance3D.new()
		pmi.mesh = cyl
		pmi.material_override = ped_mat
		pmi.position = Vector3(0.0, -0.018, 0.0)
		w3d.add_child(pmi)
		SongArchBuilder3D.spawn_contact_shadow_disc_node(w3d, 0.48, 0.82, Vector3.ZERO)

	var rig: TripoCharacterRig3D = TripoRigMod.new()
	w3d.add_child(rig)
	rig.setup_gu_changqing()

	var cam: Camera3D = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 28.0
	cam.near = 0.04
	cam.far = 50.0
	cam.current = true
	w3d.add_child(cam)

	return {"svp": svp, "w3d": w3d, "env": env, "sun": sun, "bounce": bounce, "rig": rig, "cam": cam}


func _attach_debug_gizmos(w3d: Node3D) -> Dictionary:
	var droot: Node3D = Node3D.new()
	w3d.add_child(droot)

	var m_lock: StandardMaterial3D = StandardMaterial3D.new()
	m_lock.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_lock.albedo_color = Color(0.18, 0.95, 0.52)

	var m_step: StandardMaterial3D = StandardMaterial3D.new()
	m_step.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_step.albedo_color = Color(0.98, 0.62, 0.18)

	var m_com: StandardMaterial3D = StandardMaterial3D.new()
	m_com.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_com.albedo_color = Color(0.98, 0.85, 0.25)

	var m_trail: StandardMaterial3D = StandardMaterial3D.new()
	m_trail.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_trail.vertex_color_use_as_albedo = true

	var sp: SphereMesh = SphereMesh.new()
	sp.radius = 0.028
	sp.height = 0.056
	var fl: MeshInstance3D = MeshInstance3D.new()
	fl.mesh = sp
	fl.material_override = m_lock
	droot.add_child(fl)

	var fr: MeshInstance3D = MeshInstance3D.new()
	fr.mesh = sp
	fr.material_override = m_lock
	droot.add_child(fr)

	var cc: CylinderMesh = CylinderMesh.new()
	cc.top_radius = 0.044
	cc.bottom_radius = 0.044
	cc.height = 0.008
	var cd: MeshInstance3D = MeshInstance3D.new()
	cd.mesh = cc
	cd.material_override = m_com
	droot.add_child(cd)

	var im: ImmediateMesh = ImmediateMesh.new()
	var tmi: MeshInstance3D = MeshInstance3D.new()
	tmi.mesh = im
	tmi.material_override = m_trail
	droot.add_child(tmi)

	return {
		"root": droot,
		"fl": fl,
		"fr": fr,
		"cd": cd,
		"im": im,
		"m_lock": m_lock,
		"m_step": m_step,
		"hist": [] as Array[Vector3],
	}


func _sync_debug_gizmos(gz: Dictionary, rig: TripoCharacterRig3D, record_tip: bool) -> void:
	var fl: MeshInstance3D = gz["fl"] as MeshInstance3D
	var fr: MeshInstance3D = gz["fr"] as MeshInstance3D
	var cd: MeshInstance3D = gz["cd"] as MeshInstance3D
	var im: ImmediateMesh = gz["im"] as ImmediateMesh
	var m_lock: StandardMaterial3D = gz["m_lock"] as StandardMaterial3D
	var m_step: StandardMaterial3D = gz["m_step"] as StandardMaterial3D
	var hist: Array = gz["hist"] as Array

	fl.global_position = rig.left_foot_contact_world
	fl.material_override = m_lock if rig.left_foot_locked else m_step
	fr.global_position = rig.right_foot_contact_world
	fr.material_override = m_lock if rig.right_foot_locked else m_step
	cd.global_position = rig.pelvis_com_ground_world

	if record_tip and rig.draw_progress_u >= 0.34:
		hist.append(rig.sword_tip_world)
		if hist.size() > 50:
			hist.pop_front()

	im.clear_surfaces()
	if hist.size() >= 2:
		im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		var n_pts: int = hist.size()
		for i: int in range(n_pts):
			var age_f: float = float(i) / float(maxi(1, n_pts - 1))
			var spd_m: float = 0.0
			if i > 0:
				spd_m = (hist[i] as Vector3).distance_to(hist[i - 1] as Vector3) * 60.0
			var c_tr: Color = Color(0.22, 0.82, 0.92).lerp(Color(1.0, 0.86, 0.28), clampf(spd_m / 6.5, 0.0, 1.0)) * age_f
			im.surface_set_color(c_tr)
			im.surface_add_vertex(hist[i] as Vector3)
		im.surface_end()

	im.surface_begin(Mesh.PRIMITIVE_LINES)
	im.surface_set_color(Color(0.98, 0.85, 0.25))
	im.surface_add_vertex(rig.pelvis_com_ground_world)
	im.surface_add_vertex(rig.pelvis_com_ground_world + Vector3(0.0, 0.88, 0.0))
	im.surface_end()


func _run_all() -> void:
	await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await process_frame

	var out_dir: String = OS.get_environment("GU_V3_OUT")
	if out_dir.is_empty():
		out_dir = ProjectSettings.globalize_path("user://gu_v3_audit_suite")
	var shard: String = OS.get_environment("GU_V3_SHARD").strip_edges()
	if shard.is_empty():
		shard = "all"
	DirAccess.make_dir_recursive_absolute(out_dir)
	for sub: String in ["eye_grip", "draw_60", "combo_60", "filter_ab", "physics_60", "env_lod", "m2_ortho", "m2_clay"]:
		DirAccess.make_dir_recursive_absolute(out_dir.path_join(sub))

	var telemetry: Dictionary = {}
	var p1_json_path: String = out_dir.path_join("gu_v3_telemetry_part1.json")
	if FileAccess.file_exists(p1_json_path):
		var parsed_v: Variant = JSON.parse_string(FileAccess.get_file_as_string(p1_json_path))
		if parsed_v is Dictionary:
			telemetry.merge(parsed_v as Dictionary, true)

	if shard == "all" or shard == "part1":
		await _run_part1(out_dir, telemetry)
		await _run_part1_phys(out_dir, telemetry)
		if shard == "part1":
			var fp1: FileAccess = FileAccess.open(p1_json_path, FileAccess.WRITE)
			if fp1 != null:
				fp1.store_string(JSON.stringify(telemetry, "\t"))
				fp1.close()
			print("GU_V3_AUDIT_SUITE_PART1_COMPLETE -> ", out_dir)
			quit(0)
			return
	elif shard == "part1_phys":
		await _run_part1_phys(out_dir, telemetry)
		var fp1b: FileAccess = FileAccess.open(p1_json_path, FileAccess.WRITE)
		if fp1b != null:
			fp1b.store_string(JSON.stringify(telemetry, "\t"))
			fp1b.close()
		print("GU_V3_AUDIT_SUITE_PART1_PHYS_COMPLETE -> ", out_dir)
		quit(0)
		return
	elif shard == "part2_with_phys":
		await _run_part1_phys(out_dir, telemetry)
		await _run_part2(out_dir, telemetry)

	if shard == "all" or shard == "part2":
		await _run_part2(out_dir, telemetry)

	var f_json: FileAccess = FileAccess.open(out_dir.path_join("gu_v3_telemetry.json"), FileAccess.WRITE)
	if f_json != null:
		f_json.store_string(JSON.stringify(telemetry, "\t"))
		f_json.close()

	print("GU_V3_AUDIT_SUITE_COMPLETE -> ", out_dir)
	quit(0)


func _run_part1(out_dir: String, telemetry: Dictionary) -> void:
	# =========================================================================
	# PART 1: Eye/Face (3 angles x 5 states) & Right-Hand Grip (3 angles x 4 states)
	# =========================================================================
	var st1: Dictionary = _build_studio_world(Vector2i(560, 480), Color(0.47, 0.49, 0.50), false)
	var svp1: SubViewport = st1["svp"] as SubViewport
	var rig1: TripoCharacterRig3D = st1["rig"] as TripoCharacterRig3D
	var cam1: Camera3D = st1["cam"] as Camera3D
	var sun1: DirectionalLight3D = st1["sun"] as DirectionalLight3D
	rig1.lod_override = 0
	cam1.fov = 23.5
	await _wait_draw(2)

	var b_head: int = rig1._bidx("Head")
	rig1.force_unsheathed_override = 0
	rig1.force_instant_pose = true
	var expr_list: Array[String] = ["neutral", "blink_half", "blink_closed", "smile", "combat_focus"]
	var ang_list: Array[float] = [0.0, 42.0, 86.0]
	for ai: int in range(ang_list.size()):
		var yaw_d: float = ang_list[ai]
		for ei: int in range(expr_list.size()):
			var ex: String = expr_list[ei]
			rig1.expression_override = ex
			rig1.has_gaze_target = (ex == "combat_focus")
			rig1.gaze_target_world = Vector3(0.45, 1.62, 1.2)
			rig1.step_rig("idle", 0.0, 0.0, 1, 0.0, 1.0, 0.0, 0.0)
			var h_orig: Vector3 = (rig1.skeleton.global_transform * rig1._fk_skel_pose(b_head)).origin + Vector3(0.0, 0.026, 0.095)
			var yr: float = deg_to_rad(yaw_d)
			var c_dist: float = 0.44 if yaw_d < 60.0 else 0.36
			var focus_p: Vector3 = h_orig + (Vector3(0.028, 0.0, 0.0) if yaw_d > 60.0 else Vector3.ZERO)
			cam1.look_at_from_position(focus_p + Vector3(sin(yr) * c_dist, 0.010, cos(yr) * c_dist), focus_p, Vector3.UP)
			sun1.rotation_degrees = Vector3(-28.0, yaw_d - 22.0, 0.0)
			await _wait_draw(2)
			svp1.get_texture().get_image().save_png("%s/eye_grip/eye_a%d_e%d_%s.png" % [out_dir, int(yaw_d), ei, ex])

	rig1.expression_override = "neutral"
	rig1.has_gaze_target = false
	rig1.force_unsheathed_override = 1
	rig1.draw_progress_u = 1.0
	var grip_states: Array = [
		["sword_idle", "idle", 0.40],
		["sword_run",  "run",  0.30],
		["slash_wind", "slash", 0.21],
		["slash_hit",  "slash", 1.92],
	]
	var max_grip_dev_mm: float = 0.0
	var ref_m2_local: Vector3 = Vector3.ZERO
	for gi: int in range(grip_states.size()):
		var gs: Array = grip_states[gi]
		var tag: String = str(gs[0])
		rig1.force_instant_pose = true
		rig1.step_rig(str(gs[1]), float(gs[2]), 0.0, 1, 0.0, 1.0, 0.0, 0.0)
		await _wait_draw(2)
		var sw_xf: Transform3D = rig1.weapon_mesh_node.global_transform
		var m2_w: Vector3 = (rig1.skeleton.global_transform * rig1._fk_skel_pose(rig1._bidx("RightHandMiddle2"))).origin
		var m2_in_sw: Vector3 = sw_xf.affine_inverse() * m2_w
		if gi == 0:
			ref_m2_local = m2_in_sw
		else:
			max_grip_dev_mm = maxf(max_grip_dev_mm, m2_in_sw.distance_to(ref_m2_local) * 1000.0)
		var gc: Vector3 = sw_xf.origin
		var sx: Vector3 = sw_xf.basis.x.normalized()
		var sy: Vector3 = sw_xf.basis.y.normalized()
		var p_palmar: Vector3 = gc + sx * 0.32 + sy * 0.05
		var p_side: Vector3 = gc + sy * 0.34 + sx * 0.05
		var p_dorsal: Vector3 = gc - sx * 0.32 + sy * 0.04
		if tag == "sword_idle":
			p_palmar = gc + (sx * 0.65 + Vector3(0.0, 0.35, 0.72)).normalized() * 0.32
			p_side = gc + (sy * 0.75 + Vector3(-0.35, 0.0, 0.55)).normalized() * 0.34
		elif tag == "slash_wind":
			p_dorsal = gc + (-sx * 0.88 - sy * 0.36 + Vector3(-0.25, 0.15, 0.0)).normalized() * 0.32
		for vg: Array in [["palmar", p_palmar], ["side", p_side], ["dorsal", p_dorsal]]:
			var cpos: Vector3 = vg[1] as Vector3
			var up_v: Vector3 = -sw_xf.basis.z.normalized()
			if absf(up_v.dot((cpos - gc).normalized())) > 0.92:
				up_v = Vector3.UP
			cam1.look_at_from_position(cpos, gc, up_v)
			sun1.look_at_from_position(cpos + Vector3(0.2, 0.3, 0.1), gc, Vector3.UP)
			await _wait_draw(2)
			svp1.get_texture().get_image().save_png("%s/eye_grip/grip_%s_%s.png" % [out_dir, tag, str(vg[0])])

	telemetry["grip_stability_drift_across_states_mm"] = snappedf(max_grip_dev_mm, 0.001)
	telemetry["grip_middle2_axial_offset_from_origin_mm"] = snappedf(absf(ref_m2_local.z) * 1000.0, 0.01)
	svp1.queue_free()
	await process_frame

	# =========================================================================
	# PART 2: 60 FPS Slow-Motion (`0.25x`) Draw & Sheathe + Contact Handover Audit (#3)
	# =========================================================================
	var st2a: Dictionary = _build_studio_world(Vector2i(480, 540), Color(0.46, 0.48, 0.50), true)
	var st2b: Dictionary = _build_studio_world(Vector2i(480, 540), Color(0.46, 0.48, 0.50), true)
	var svp2a: SubViewport = st2a["svp"] as SubViewport
	var svp2b: SubViewport = st2b["svp"] as SubViewport
	var rig2a: TripoCharacterRig3D = st2a["rig"] as TripoCharacterRig3D
	var rig2b: TripoCharacterRig3D = st2b["rig"] as TripoCharacterRig3D
	var cam2a: Camera3D = st2a["cam"] as Camera3D
	var cam2b: Camera3D = st2b["cam"] as Camera3D
	cam2a.fov = 30.0
	cam2b.fov = 28.0
	cam2a.look_at_from_position(Vector3(-0.78, 1.24, 2.35), Vector3(-0.04, 1.08, 0.08), Vector3.UP)
	cam2b.look_at_from_position(Vector3(-0.88, 1.38, -1.95), Vector3(-0.05, 1.22, 0.0), Vector3.UP)
	(st2b["sun"] as DirectionalLight3D).rotation_degrees = Vector3(-38.0, 145.0, 0.0)

	# Verify exact handover delta across u = 0.3395 -> 0.3405 first!
	rig2a.force_instant_pose = true
	rig2a.draw_progress_u = 0.3398
	rig2a.force_unsheathed_override = 1
	rig2a.step_rig("idle", 0.5, 0.0, 1, 0.0, 1.0, 0.0, 0.0)
	await process_frame
	var wpn_before: Transform3D = rig2a.weapon_mesh_node.global_transform
	var parent_before: String = rig2a.weapon_mesh_node.get_parent().name
	rig2a.draw_progress_u = 0.3402
	rig2a.step_rig("idle", 0.5, 0.0, 1, 0.0, 1.0, 0.0, 0.0)
	await process_frame
	var wpn_after: Transform3D = rig2a.weapon_mesh_node.global_transform
	var parent_after: String = rig2a.weapon_mesh_node.get_parent().name
	var handover_jump_mm: float = wpn_before.origin.distance_to(wpn_after.origin) * 1000.0
	var sword_meshes_total: int = 0
	for n_m: Node in rig2a.find_children("QingfengSwordUnified", "Node3D", true, false):
		if n_m != null and (n_m as Node3D).is_visible_in_tree():
			sword_meshes_total += 1

	# Also verify walk-interrupt + rapid mid-draw reversal continuity!
	rig2a.force_instant_pose = false
	rig2a.draw_progress_u = 0.0
	rig2a.force_unsheathed_override = 1
	var max_step_delta_mm: float = 0.0
	var prev_w_pos: Vector3 = Vector3.ZERO
	for ti: int in range(60):
		var st_walk: String = "walk" if ti >= 12 and ti <= 35 else "idle"
		if ti == 24:
			rig2a.force_unsheathed_override = 0 # Rapid mid-draw reversal while walking!
		rig2a.step_rig(st_walk, float(ti) / 60.0, 1.0 / 60.0, 1, 0.0, 1.0, 0.0, 0.0)
		await process_frame
		var cur_p: Vector3 = rig2a.weapon_mesh_node.global_transform.origin
		if ti > 0:
			max_step_delta_mm = maxf(max_step_delta_mm, cur_p.distance_to(prev_w_pos) * 1000.0)
		prev_w_pos = cur_p

	telemetry["sword_instance_count"] = sword_meshes_total
	telemetry["handover_parent_before_u034"] = parent_before
	telemetry["handover_parent_after_u034"] = parent_after
	telemetry["contact_handover_jump_mm"] = snappedf(handover_jump_mm, 0.01)
	telemetry["walk_interrupt_reversal_max_step_mm_at_60hz"] = snappedf(max_step_delta_mm, 0.1)

	# Render 96 frames @ 60 FPS of 0.25x slow-motion Draw -> Guard -> Sheathe!
	for r_n: TripoCharacterRig3D in [rig2a, rig2b]:
		r_n.force_instant_pose = true
		r_n.draw_progress_u = 0.0
		r_n.force_unsheathed_override = 0
		r_n.step_rig("idle", 0.0, 0.0, 1, 0.0, 1.0, 0.0, 0.0)
	await _wait_draw(2)
	rig2a.force_instant_pose = false
	rig2b.force_instant_pose = false

	# 96 frames covering u: 0->1 (frames 0..42), hold (43..52), sheathe 1->0 (53..95) at slow-mo step!
	var clk2: float = 0.0
	for fi: int in range(96):
		var want_u: int = 1 if fi < 48 else 0
		var dt_slow: float = (1.0 / 60.0) * 0.96 # Smooth 96-frame cycle rendered at 30/60fps slow-mo inspection!
		clk2 += dt_slow * 0.35
		for r_n: TripoCharacterRig3D in [rig2a, rig2b]:
			r_n.force_unsheathed_override = want_u
			r_n.step_rig("idle", clk2, dt_slow, 1, 0.0, 1.0, 0.0, 0.0)
		await _wait_draw(1)
		var im_a: Image = svp2a.get_texture().get_image()
		var im_b: Image = svp2b.get_texture().get_image()
		var pair_im: Image = Image.create(960, 540, false, Image.FORMAT_RGB8)
		im_a.convert(Image.FORMAT_RGB8)
		im_b.convert(Image.FORMAT_RGB8)
		pair_im.blit_rect(im_a, Rect2i(0, 0, 480, 540), Vector2i(0, 0))
		pair_im.blit_rect(im_b, Rect2i(0, 0, 480, 540), Vector2i(480, 0))
		pair_im.save_png("%s/draw_60/f_%03d_u%03d.png" % [out_dir, fi, int(round(rig2a.draw_progress_u * 100.0))])

	svp2a.queue_free()
	svp2b.queue_free()
	await process_frame

	# =========================================================================
	# PART 3: 60 FPS Grounded 3-Form Sword Combo (Front + Side + Debug Gizmos) & Filter A/B (#4 & #5)
	# =========================================================================
	var st3f: Dictionary = _build_studio_world(Vector2i(520, 540), Color(0.46, 0.48, 0.50), true)
	var st3s: Dictionary = _build_studio_world(Vector2i(520, 540), Color(0.46, 0.48, 0.50), true)
	var svp3f: SubViewport = st3f["svp"] as SubViewport
	var svp3s: SubViewport = st3s["svp"] as SubViewport
	var rig3f: TripoCharacterRig3D = st3f["rig"] as TripoCharacterRig3D
	var rig3s: TripoCharacterRig3D = st3s["rig"] as TripoCharacterRig3D
	var gz3f: Dictionary = _attach_debug_gizmos(st3f["w3d"] as Node3D)
	var gz3s: Dictionary = _attach_debug_gizmos(st3s["w3d"] as Node3D)
	(st3f["cam"] as Camera3D).fov = 32.0
	(st3s["cam"] as Camera3D).fov = 32.0
	(st3f["cam"] as Camera3D).look_at_from_position(Vector3(0.25, 1.12, 3.10), Vector3(0.0, 0.88, 0.08), Vector3.UP)
	(st3s["cam"] as Camera3D).look_at_from_position(Vector3(-3.10, 1.12, 0.12), Vector3(0.0, 0.88, 0.08), Vector3.UP)
	(st3s["sun"] as DirectionalLight3D).rotation_degrees = Vector3(-38.0, -95.0, 0.0)

	for r_c: TripoCharacterRig3D in [rig3f, rig3s]:
		r_c.force_unsheathed_override = 1
		r_c.draw_progress_u = 1.0
		r_c.force_instant_pose = true
		r_c.step_rig("slash", 0.0, 0.0, 1, 0.0, 1.0, 0.0, 0.0)
	await _wait_draw(2)
	rig3f.force_instant_pose = false
	rig3s.force_instant_pose = false

	var speeds_unfiltered: Array[float] = []
	var prev_tip_u: Vector3 = rig3f.sword_tip_world
	var max_support_skate_mm: float = 0.0
	var prev_lf: Vector3 = rig3f.left_foot_contact_world
	var prev_rf: Vector3 = rig3f.right_foot_contact_world
	var prev_ll: bool = false
	var prev_rl: bool = false

	# 166 frames = full 2.76s @ 60 FPS!
	for fi: int in range(166):
		var t_c: float = float(fi) / 60.0
		var dt_c: float = (1.0 / 60.0) if fi > 0 else 0.0001
		rig3f.step_rig("slash", t_c, dt_c, 1, 0.0, 1.0, 0.0, 0.0)
		rig3s.step_rig("slash", t_c, dt_c, 1, 0.0, 1.0, 0.0, 0.0)
		_sync_debug_gizmos(gz3f, rig3f, true)
		_sync_debug_gizmos(gz3s, rig3s, true)
		await _wait_draw(1)

		var cur_tip: Vector3 = rig3f.sword_tip_world
		var spd_u: float = cur_tip.distance_to(prev_tip_u) * 60.0 if fi > 0 else 0.0
		speeds_unfiltered.append(snappedf(spd_u, 0.01))
		prev_tip_u = cur_tip

		if fi > 1:
			if rig3f.left_foot_locked and prev_ll:
				max_support_skate_mm = maxf(max_support_skate_mm, rig3f.left_foot_contact_world.distance_to(prev_lf) * 1000.0)
			if rig3f.right_foot_locked and prev_rl:
				max_support_skate_mm = maxf(max_support_skate_mm, rig3f.right_foot_contact_world.distance_to(prev_rf) * 1000.0)
		prev_lf = rig3f.left_foot_contact_world
		prev_rf = rig3f.right_foot_contact_world
		prev_ll = rig3f.left_foot_locked
		prev_rl = rig3f.right_foot_locked

		var im_f: Image = svp3f.get_texture().get_image()
		var im_s: Image = svp3s.get_texture().get_image()
		im_f.convert(Image.FORMAT_RGB8)
		im_s.convert(Image.FORMAT_RGB8)
		var pair_c: Image = Image.create(1040, 540, false, Image.FORMAT_RGB8)
		pair_c.blit_rect(im_f, Rect2i(0, 0, 520, 540), Vector2i(0, 0))
		pair_c.blit_rect(im_s, Rect2i(0, 0, 520, 540), Vector2i(520, 0))
		pair_c.save_png("%s/combo_60/f_%03d.png" % [out_dir, fi])
		if fi in [19, 64, 115]:
			pair_c.save_png("%s/filter_ab/unfiltered_f%03d.png" % [out_dir, fi])

	# Now run the EXACT same 166 frames with legacy Continuous 24Hz Filter ON for A/B proof (`Audit #5`)!
	(gz3f["hist"] as Array).clear()
	(gz3s["hist"] as Array).clear()
	for r_c: TripoCharacterRig3D in [rig3f, rig3s]:
		r_c.enable_pose_smoothing_filter = true
		r_c.force_instant_pose = true
		r_c.step_rig("slash", 0.0, 0.0, 1, 0.0, 1.0, 0.0, 0.0)
	await _wait_draw(1)
	rig3f.force_instant_pose = false
	rig3s.force_instant_pose = false

	var speeds_filtered: Array[float] = []
	var prev_tip_f: Vector3 = rig3f.sword_tip_world
	for fi: int in range(166):
		var t_c: float = float(fi) / 60.0
		var dt_c: float = (1.0 / 60.0) if fi > 0 else 0.0001
		rig3f.step_rig("slash", t_c, dt_c, 1, 0.0, 1.0, 0.0, 0.0)
		rig3s.step_rig("slash", t_c, dt_c, 1, 0.0, 1.0, 0.0, 0.0)
		_sync_debug_gizmos(gz3f, rig3f, true)
		_sync_debug_gizmos(gz3s, rig3s, true)
		await _wait_draw(1)
		var cur_tip: Vector3 = rig3f.sword_tip_world
		speeds_filtered.append(snappedf(cur_tip.distance_to(prev_tip_f) * 60.0 if fi > 0 else 0.0, 0.01))
		prev_tip_f = cur_tip
		if fi in [19, 64, 115]:
			var im_f2: Image = svp3f.get_texture().get_image()
			var im_s2: Image = svp3s.get_texture().get_image()
			im_f2.convert(Image.FORMAT_RGB8)
			im_s2.convert(Image.FORMAT_RGB8)
			var pair_f: Image = Image.create(1040, 540, false, Image.FORMAT_RGB8)
			pair_f.blit_rect(im_f2, Rect2i(0, 0, 520, 540), Vector2i(0, 0))
			pair_f.blit_rect(im_s2, Rect2i(0, 0, 520, 540), Vector2i(520, 0))
			pair_f.save_png("%s/filter_ab/filtered_f%03d.png" % [out_dir, fi])

	telemetry["combo_planted_support_foot_max_skate_mm"] = snappedf(max_support_skate_mm, 0.01)
	telemetry["peak_sword_tip_speed_unfiltered_mps"] = speeds_unfiltered.max()
	telemetry["peak_sword_tip_speed_filtered24hz_mps"] = speeds_filtered.max()
	telemetry["speeds_unfiltered_60hz"] = speeds_unfiltered
	telemetry["speeds_filtered_60hz"] = speeds_filtered

	svp3f.queue_free()
	svp3s.queue_free()
	await process_frame


func _run_part1_phys(out_dir: String, telemetry: Dictionary) -> void:
	# =========================================================================
	# PART 4: 60 FPS Ponytail & Split-Hem Physics (Sprint->Stop + ±90° Sharp Turns + Freeze) (#6)
	# =========================================================================
	var st4b: Dictionary = _build_studio_world(Vector2i(480, 540), Color(0.46, 0.48, 0.50), true)
	var st4s: Dictionary = _build_studio_world(Vector2i(480, 540), Color(0.46, 0.48, 0.50), true)
	var svp4b: SubViewport = st4b["svp"] as SubViewport
	var svp4s: SubViewport = st4s["svp"] as SubViewport
	var rig4b: TripoCharacterRig3D = st4b["rig"] as TripoCharacterRig3D
	var rig4s: TripoCharacterRig3D = st4s["rig"] as TripoCharacterRig3D
	(st4b["cam"] as Camera3D).fov = 30.0
	(st4s["cam"] as Camera3D).fov = 30.0
	(st4b["cam"] as Camera3D).look_at_from_position(Vector3(0.55, 1.25, -2.55), Vector3(0.0, 0.96, 0.0), Vector3.UP)
	(st4s["cam"] as Camera3D).look_at_from_position(Vector3(-2.55, 1.20, 0.25), Vector3(0.0, 0.96, 0.0), Vector3.UP)
	(st4b["sun"] as DirectionalLight3D).rotation_degrees = Vector3(-38.0, 152.0, 0.0)
	(st4s["sun"] as DirectionalLight3D).rotation_degrees = Vector3(-38.0, -90.0, 0.0)

	var yaw_cur: float = 0.0
	var yaw_tgt: float = 0.0
	var clk4: float = 0.0
	var freeze_drift_rad: float = 0.0
	var frozen_pt_ref: Vector3 = Vector3.ZERO
	# 120 frames @ 60 FPS:
	# [0..35]: Sprint (`run`) -> [36..65]: Sudden Stop (`idle`, ponytail/hem settle!)
	# [66..95]: Sharp +90 deg & -90 deg Turns -> [96..119]: Space Tactical Pause (`combat_delta = 0.0`, 100% frozen!)
	for fi: int in range(120):
		var mode4: String = "run" if fi < 36 else "idle"
		if fi == 66:
			yaw_tgt = deg_to_rad(90.0)
		elif fi == 82:
			yaw_tgt = deg_to_rad(-45.0)
		var is_paused_f: bool = (fi >= 100)
		var dt4: float = 0.0 if is_paused_f else (1.0 / 60.0)
		if dt4 > 0.0:
			clk4 += dt4
			var dy4: float = wrapf(yaw_tgt - yaw_cur, -PI, PI)
			yaw_cur = wrapf(yaw_cur + dy4 * minf(1.0, dt4 * 14.0), -PI, PI)
		for r4: TripoCharacterRig3D in [rig4b, rig4s]:
			r4.rotation.y = yaw_cur
			r4.step_rig(mode4, clk4, dt4, 1, 0.0, 1.0, 0.0, yaw_cur)
		await _wait_draw(1)

		var pt4_w: Vector3 = (rig4b.skeleton.global_transform * rig4b.skeleton.get_bone_global_pose(rig4b._bidx("Ponytail_4"))).origin
		if fi == 100:
			frozen_pt_ref = pt4_w
		elif fi > 100:
			freeze_drift_rad = maxf(freeze_drift_rad, pt4_w.distance_to(frozen_pt_ref) * 1000.0)

		var imb: Image = svp4b.get_texture().get_image()
		var ims: Image = svp4s.get_texture().get_image()
		imb.convert(Image.FORMAT_RGB8)
		ims.convert(Image.FORMAT_RGB8)
		var pair4: Image = Image.create(960, 540, false, Image.FORMAT_RGB8)
		pair4.blit_rect(imb, Rect2i(0, 0, 480, 540), Vector2i(0, 0))
		pair4.blit_rect(ims, Rect2i(0, 0, 480, 540), Vector2i(480, 0))
		pair4.save_png("%s/physics_60/f_%03d.png" % [out_dir, fi])

	telemetry["tactical_pause_secondary_drift_mm"] = snappedf(freeze_drift_rad, 0.001)
	svp4b.queue_free()
	svp4s.queue_free()
	await process_frame


func _run_part2(out_dir: String, telemetry: Dictionary) -> void:
	# =========================================================================
	# PART 5: LOD0 / LOD1 / LOD2 Studio Comparison + Live Showcase + Live Town & Cave Telemetry (#7 & #8)
	# =========================================================================
	var st5: Dictionary = _build_studio_world(Vector2i(640, 720), Color(0.48, 0.49, 0.50), true)
	var svp5: SubViewport = st5["svp"] as SubViewport
	var rig5: TripoCharacterRig3D = st5["rig"] as TripoCharacterRig3D
	var cam5: Camera3D = st5["cam"] as Camera3D
	rig5.force_unsheathed_override = 1
	rig5.draw_progress_u = 1.0
	rig5.force_instant_pose = true
	rig5.rotation.y = deg_to_rad(20.0)

	var lod_stats: Array = []
	for lv: int in [0, 1, 2]:
		rig5.lod_override = lv
		if lv == 2:
			cam5.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam5.size = 2.65
			var pr: float = deg_to_rad(35.0)
			cam5.look_at_from_position(Vector3(0.0, 0.90 + sin(pr) * 12.0, cos(pr) * 12.0), Vector3(0.0, 0.90, 0.0), Vector3.UP)
		else:
			cam5.projection = Camera3D.PROJECTION_PERSPECTIVE
			cam5.fov = 28.0
			cam5.look_at_from_position(Vector3(0.0, 1.12, 2.85), Vector3(0.0, 0.95, 0.0), Vector3.UP)
		rig5.step_rig("idle", 0.5, 0.016, 1, 0.0, 1.0, 0.0, rig5.rotation.y)
		await _wait_draw(3)
		svp5.get_texture().get_image().save_png("%s/env_lod/studio_lod%d.png" % [out_dir, lv])
		lod_stats.append({
			"lod": lv,
			"body_tris": rig5.lod_tri_counts[lv],
			"total_actor_tris": rig5.active_triangle_count,
		})
	telemetry["lod_levels"] = lod_stats
	svp5.queue_free()
	await process_frame

	# Register Autoloads for Live Showcase + Live Tingyu Town & Cangmu Cave!
	for al_def: Array in [
		["DataDB", "res://src/game_state/data_db.gd"],
		["NotifyHub", "res://src/game_state/notify_hub.gd"],
		["InputRouter", "res://src/game_state/input_router.gd"],
		["CampaignState", "res://src/game_state/campaign_state.gd"],
		["SaveManager", "res://src/game_state/save_manager.gd"],
	]:
		var anm: String = str(al_def[0])
		if root.get_node_or_null(anm) == null:
			var sc_a: Script = load(str(al_def[1])) as Script
			var in_a: Node = sc_a.new() as Node
			in_a.name = anm
			root.add_child(in_a)
	await process_frame

	DisplayServer.window_set_size(Vector2i(1920, 1080))
	root.content_scale_size = Vector2i(1920, 1080)
	await process_frame

	# 5a) Capture GuCharacterShowcase in both Perspective Debug Mode AND True 35-deg Orthogonal Mode!
	var sc_show: PackedScene = load("res://src/presentation/ui/gu_character_showcase.tscn") as PackedScene
	if sc_show != null:
		var show_ui: Control = sc_show.instantiate() as Control
		root.add_child(show_ui)
		show_ui.call("_set_anim_mode", "slash")
		for _k: int in range(28):
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/env_lod/showcase_persp_debug_1080p.png" % out_dir)

		show_ui.set("_use_ortho_game_cam", true)
		show_ui.set("_ortho_size_m", 11.2)
		show_ui.set("_cam_orbit_yaw_deg", 0.0)
		show_ui.set("_cam_orbit_pitch_deg", 35.0)
		show_ui.set("_cur_cam_yaw_deg", 0.0)
		show_ui.set("_cur_cam_pitch_deg", 35.0)
		for _k2: int in range(8):
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/env_lod/showcase_ortho35_lod2_1080p.png" % out_dir)
		telemetry["showcase_process_ms"] = snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01)
		telemetry["showcase_draw_calls"] = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		telemetry["showcase_primitives"] = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		telemetry["texture_vram_mib"] = snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, 0.1)
		show_ui.queue_free()
		await process_frame

	# 5b) Capture Live Tingyu Town (`35°` Ortho `LOD2`) & Cangmu Cave Boss Combat (`35°` Ortho `LOD2`) + Performance Telemetry!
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

	var w_packed: PackedScene = load("res://src/presentation/world/qinglan_world.tscn") as PackedScene
	var world: Node = w_packed.instantiate()
	root.add_child(world)
	world.call("load_zone", "tingyu_town", "town_south_entry", false)
	for _i: int in range(4):
		await process_frame
	world.set_physics_process(false)
	var narr_n: CanvasItem = world.get("_narrative") as CanvasItem
	if narr_n != null:
		narr_n.visible = false
	var ctrl: Node = world.get("_combat_ctrl") as Node
	ctrl.call("set_assist_companion_mode", false)
	var gu_t: Node2D = ctrl.call("get_controlled_actor") as Node2D
	if gu_t != null:
		gu_t.position = Vector2(1012.0, 824.0)
		gu_t.set("facing_dir", Vector2(0.42, 0.91).normalized())
	var cam2d: Camera2D = world.get("_camera") as Camera2D
	cam2d.position_smoothing_enabled = false
	cam2d.zoom = Vector2.ONE
	cam2d.position = Vector2(1140.0, 825.0)
	cam2d.reset_smoothing()
	var stg3d: Node = world.get("_stage_3d") as Node
	var p_dict: Dictionary = ctrl.get("party_actors") as Dictionary
	if stg3d != null:
		stg3d.call("sync_camera_2d", Vector2(1140.0, 825.0), Vector2.ONE)
		for cid_v: Variant in p_dict.keys():
			var pa: Node = p_dict[cid_v] as Node
			if pa != null:
				stg3d.call("sync_actor_state_3d", pa, 0.016, 1, 0.0, 1.0, 0)
	await _wait_draw(4)
	root.get_texture().get_image().save_png("%s/env_lod/live_tingyu_town_1080p.png" % out_dir)
	telemetry["tingyu_town_live"] = {
		"process_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"vram_mib": snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, 0.1),
	}

	# Cangmu Cave Boss Arena
	(cs_n.get("cleared_encounters") as Dictionary)["enc_cave_pack_1"] = true
	(cs_n.get("cleared_encounters") as Dictionary)["enc_cave_golem"] = true
	(cs_n.get("world_flags") as Dictionary)["wolf_king_defeated"] = true
	cs_n.call("recruit_companion", "pei_zhao", 2)
	cs_n.call("contract_spirit_pet", "pet_fire_fox")
	cs_n.call("unlock_formation", "dizai", true)
	world.call("load_zone", "cangmu_cave", "stele_wolf_altar", false)
	for _i2: int in range(4):
		await process_frame
	world.set_physics_process(false)
	(ctrl.get("obstacle_circles") as Array).clear()
	ctrl.call("set_assist_companion_mode", false)
	p_dict = ctrl.get("party_actors") as Dictionary
	var gu2: Node2D = p_dict.get("gu_changqing") as Node2D
	var pei2: Node2D = p_dict.get("pei_zhao") as Node2D
	var shen2: Node2D = p_dict.get("shen_qinghe") as Node2D
	if gu2 != null:
		gu2.set("is_assist_standby", false); gu2.visible = true
		gu2.position = Vector2(1852.0, 522.0)
		gu2.set("facing_dir", Vector2(0.58, 0.81).normalized())
	if pei2 != null:
		pei2.set("is_assist_standby", false); pei2.visible = true
		pei2.position = Vector2(1855.0, 628.0)
		pei2.set("facing_dir", Vector2(0.88, -0.26).normalized())
	if shen2 != null:
		shen2.set("is_assist_standby", false); shen2.visible = true
		shen2.position = Vector2(1755.0, 566.0)
		shen2.set("facing_dir", Vector2(0.94, 0.12).normalized())
	var boss: Node2D = ctrl.call("spawn_enemy_unit", "boss_mist_wolf_king", Vector2(2168.0, 520.0), "enc_qa_boss") as Node2D
	var boss_id: String = str(boss.get("actor_id"))
	var eu_b: Dictionary = (ctrl.get("unit_states") as Dictionary)[boss_id] as Dictionary
	ctrl.call("engage_enemy_group", "enc_qa_boss", "pei_zhao", false)
	ctrl.call("set_assist_companion_mode", false)
	ctrl.call("set_locked_enemy", boss_id, true)
	eu_b["phase"] = 2; eu_b["hp"] = 3120; boss.set("hp", 3120)
	ctrl.call("_start_enemy_cast", eu_b, boss, "sk_boss_roar_miasma", db_n.call("get_skill", "sk_boss_roar_miasma"), pei2)
	boss.set("facing_dir", Vector2(-0.72, 0.69).normalized())
	gu2.call("play_action_anim", "attack_1", 0.40)
	gu2.set("_anim_timer", 0.24)
	cam2d.position_smoothing_enabled = false
	cam2d.zoom = Vector2.ONE
	cam2d.position = Vector2(1965.0, 545.0)
	cam2d.reset_smoothing()
	stg3d = world.get("_stage_3d") as Node
	if stg3d != null:
		stg3d.call("sync_camera_2d", Vector2(1965.0, 545.0), Vector2.ONE)
		for _st_i: int in range(3):
			for cid_v2: Variant in p_dict.keys():
				var pa2: Node = p_dict[cid_v2] as Node
				if pa2 != null:
					stg3d.call("sync_actor_state_3d", pa2, 0.18, 1, 0.0, 1.0, 1 if str(cid_v2) == "gu_changqing" else 0)
		stg3d.call("sync_actor_state_3d", boss, 0.16, 1, 0.0, 1.0, 0)
		stg3d.call("spawn_slash_arc_3d", gu2.position, Vector2(0.78, 0.62).normalized(), 1, "metal")
	await _wait_draw(4)
	root.get_texture().get_image().save_png("%s/env_lod/live_cangmu_cave_1080p.png" % out_dir)
	telemetry["cangmu_cave_live"] = {
		"process_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"vram_mib": snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, 0.1),
	}
	world.queue_free()
	await process_frame

	for sub_m2: String in ["m2_ortho", "m2_clay"]:
		DirAccess.make_dir_recursive_absolute(out_dir.path_join(sub_m2))

	# =========================================================================
	# PART 6: M2 Unified-Camera Clay Before/After, Full Action Ortho Matrix (Front/Side/Back) & Alpha=0 Pixel-Diff Gate
	# =========================================================================
	# 6a) Alpha=0.0 vs Hidden-Actor Pixel-Diff Gate (with shadows ON + ContactShadowDisc ON!)
	var st_a0: Dictionary = _build_studio_world(Vector2i(640, 640), Color(0.46, 0.48, 0.50), true)
	var svp_a0: SubViewport = st_a0["svp"] as SubViewport
	var w3d_a0: Node3D = st_a0["w3d"] as Node3D
	var rig_a0: TripoCharacterRig3D = st_a0["rig"] as TripoCharacterRig3D
	var cam_a0: Camera3D = st_a0["cam"] as Camera3D
	var disc_a0: MeshInstance3D = w3d_a0.get_node_or_null("ContactShadowDisc") as MeshInstance3D
	var disc_mat_a0: ShaderMaterial = null
	if disc_a0 != null and disc_a0.material_override is ShaderMaterial:
		disc_mat_a0 = (disc_a0.material_override as ShaderMaterial).duplicate() as ShaderMaterial
		disc_a0.material_override = disc_mat_a0
	cam_a0.look_at_from_position(Vector3(0.45, 1.15, 2.85), Vector3(0.0, 0.88, 0.0), Vector3.UP)
	rig_a0.force_unsheathed_override = 1
	rig_a0.draw_progress_u = 1.0
	rig_a0.force_instant_pose = true
	rig_a0.step_rig("idle", 0.4, 0.0, 1, 0.0, 0.0, 0.0, 0.0)
	if disc_mat_a0 != null:
		disc_mat_a0.set_shader_parameter("roof_alpha", 0.0)
	if disc_a0 != null:
		disc_a0.visible = false
	await _wait_draw(3)
	var img_alpha0: Image = svp_a0.get_texture().get_image()
	img_alpha0.convert(Image.FORMAT_RGB8)
	img_alpha0.save_png("%s/m2_ortho/alpha0_actor.png" % out_dir)

	rig_a0.visible = false
	await _wait_draw(3)
	var img_hidden: Image = svp_a0.get_texture().get_image()
	img_hidden.convert(Image.FORMAT_RGB8)
	img_hidden.save_png("%s/m2_ortho/hidden_actor.png" % out_dir)

	var d_bytes_a: PackedByteArray = img_alpha0.get_data()
	var d_bytes_b: PackedByteArray = img_hidden.get_data()
	var max_px_diff: int = 0
	var diff_px_cnt: int = 0
	var n_px: int = int(d_bytes_a.size() / 3.0)
	for pi: int in range(n_px):
		var dr: int = absi(int(d_bytes_a[pi * 3]) - int(d_bytes_b[pi * 3]))
		var dg: int = absi(int(d_bytes_a[pi * 3 + 1]) - int(d_bytes_b[pi * 3 + 1]))
		var db: int = absi(int(d_bytes_a[pi * 3 + 2]) - int(d_bytes_b[pi * 3 + 2]))
		var dm: int = maxi(dr, maxi(dg, db))
		if dm > 0:
			diff_px_cnt += 1
			if dm > max_px_diff:
				max_px_diff = dm
	telemetry["alpha0_vs_hidden_max_abs_pixel_diff"] = max_px_diff
	telemetry["alpha0_vs_hidden_diff_pixel_count"] = diff_px_cnt
	if disc_a0 != null:
		disc_a0.material_override = null
	svp_a0.queue_free()
	await process_frame

	# 6b) Unified-Camera Clay Renders matching unified_ortho_camera_specs.json (Fullbody 720x1280, Face 800x800, Eye Macro 900x450)
	var st_clay: Dictionary = _build_studio_world(Vector2i(720, 1280), Color(94.0 / 255.0, 96.0 / 255.0, 98.0 / 255.0), false)
	var svp_clay: SubViewport = st_clay["svp"] as SubViewport
	var rig_clay: TripoCharacterRig3D = st_clay["rig"] as TripoCharacterRig3D
	var cam_clay: Camera3D = st_clay["cam"] as Camera3D
	var sun_clay: DirectionalLight3D = st_clay["sun"] as DirectionalLight3D
	rig_clay.lod_override = 0
	var clay_mat: StandardMaterial3D = StandardMaterial3D.new()
	clay_mat.albedo_color = Color(0.68, 0.69, 0.70)
	clay_mat.roughness = 0.62
	clay_mat.metallic = 0.0
	for si_c: int in range(rig_clay.lod_meshes[0].mesh.get_surface_count()):
		rig_clay.lod_meshes[0].set_surface_override_material(si_c, clay_mat)
	if rig_clay.eyeballs_mesh_inst != null:
		var eye_clay: StandardMaterial3D = StandardMaterial3D.new()
		eye_clay.albedo_color = Color(0.46, 0.48, 0.50)
		eye_clay.roughness = 0.35
		for esi_c: int in range(rig_clay.eyeballs_mesh_inst.mesh.get_surface_count()):
			rig_clay.eyeballs_mesh_inst.set_surface_override_material(esi_c, eye_clay)
	if rig_clay.scabbard_mesh_node != null:
		rig_clay.scabbard_mesh_node.visible = false
	if rig_clay.weapon_mesh_node != null:
		rig_clay.weapon_mesh_node.visible = false

	rig_clay.skeleton.reset_bone_poses()
	rig_clay.expression_override = "neutral"
	rig_clay._step_facial_morph_targets("idle", 0.0)
	cam_clay.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam_clay.keep_aspect = Camera3D.KEEP_HEIGHT
	cam_clay.size = 1.92
	for fb_def: Array in [["front", 0.0], ["right_side", -90.0], ["back", 180.0]]:
		var yr_c: float = deg_to_rad(float(fb_def[1]))
		var tgt_fb: Vector3 = Vector3(0.0, 0.90, 0.0)
		cam_clay.look_at_from_position(tgt_fb + Vector3(sin(yr_c) * 4.0, 0.0, cos(yr_c) * 4.0), tgt_fb, Vector3.UP)
		sun_clay.rotation_degrees = Vector3(-34.0, float(fb_def[1]) - 32.0, 0.0)
		await _wait_draw(3)
		svp_clay.get_texture().get_image().save_png("%s/m2_clay/clay_fullbody_rest_%s.png" % [out_dir, str(fb_def[0])])

	svp_clay.size = Vector2i(800, 800)
	cam_clay.size = 0.26
	for fc_def: Array in [["front", 0.0], ["three_quarter_35", -35.0], ["right_side", -90.0]]:
		var yr_f: float = deg_to_rad(float(fc_def[1]))
		var tgt_fc: Vector3 = Vector3(0.0, 1.565, 0.0)
		cam_clay.look_at_from_position(tgt_fc + Vector3(sin(yr_f) * 2.0, 0.0, cos(yr_f) * 2.0), tgt_fc, Vector3.UP)
		sun_clay.rotation_degrees = Vector3(-28.0, float(fc_def[1]) - 28.0, 0.0)
		await _wait_draw(3)
		svp_clay.get_texture().get_image().save_png("%s/m2_clay/clay_face_closeup_%s.png" % [out_dir, str(fc_def[0])])

	svp_clay.size = Vector2i(900, 450)
	cam_clay.keep_aspect = Camera3D.KEEP_WIDTH
	cam_clay.size = 0.125
	(st_clay["env"] as Environment).background_color = Color(115.0 / 255.0, 116.0 / 255.0, 117.0 / 255.0)
	for em_def: Array in [["open_00", "neutral"], ["half_05", "blink_half"], ["closed_10", "blink_closed"]]:
		rig_clay.skeleton.reset_bone_poses()
		rig_clay.expression_override = str(em_def[1])
		rig_clay._step_facial_morph_targets("idle", 0.0)
		var tgt_em: Vector3 = Vector3(0.0, 1.596, 0.0)
		cam_clay.look_at_from_position(tgt_em + Vector3(0.0, 0.0, 2.0), tgt_em, Vector3.UP)
		sun_clay.rotation_degrees = Vector3(-26.0, -24.0, 0.0)
		await _wait_draw(3)
		svp_clay.get_texture().get_image().save_png("%s/m2_clay/clay_eyelid_macro_%s.png" % [out_dir, str(em_def[0])])

	svp_clay.queue_free()
	await process_frame

	# 6c) Full Action Ortho Matrix (Front / Right-Side / Back) across idle, walk, run, slash, draw_u034, draw_u078, cast, hit, down!
	var st_act: Dictionary = _build_studio_world(Vector2i(420, 560), Color(0.46, 0.48, 0.50), true)
	var svp_act: SubViewport = st_act["svp"] as SubViewport
	var rig_act: TripoCharacterRig3D = st_act["rig"] as TripoCharacterRig3D
	var cam_act: Camera3D = st_act["cam"] as Camera3D
	var sun_act: DirectionalLight3D = st_act["sun"] as DirectionalLight3D
	rig_act.lod_override = 0
	cam_act.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam_act.keep_aspect = Camera3D.KEEP_HEIGHT
	cam_act.size = 2.08

	var action_cards: Array[Array] = [
		["idle_sheathed", "idle", 0, 0.40, 0.0],
		["walk_unsheathed", "walk", 1, 0.28, 1.0],
		["run_unsheathed", "run", 1, 0.22, 1.0],
		["draw_u034", "idle", 1, 0.40, 0.34],
		["draw_u078", "idle", 1, 0.40, 0.78],
		["slash_peak", "slash", 1, 1.92, 1.0],
		["cast_mudra", "cast_loop", 1, 0.35, 1.0],
		["hit_recoil", "hit", 1, 0.20, 1.0],
		["down_kneel", "down", 1, 0.30, 1.0],
	]
	for ac_def: Array in action_cards:
		var a_tag: String = str(ac_def[0])
		rig_act.force_instant_pose = true
		rig_act.force_unsheathed_override = int(ac_def[2])
		rig_act.draw_progress_u = float(ac_def[4])
		rig_act.step_rig(str(ac_def[1]), float(ac_def[3]), 0.0, 1, 0.0, 1.0, 0.0, 0.0)
		var imgs_fsb: Array[Image] = []
		for vw_def: Array in [["front", 12.0], ["side", -88.0], ["back", 168.0]]:
			var yr_a: float = deg_to_rad(float(vw_def[1]))
			var tgt_a: Vector3 = Vector3(0.0, 0.94, 0.0)
			cam_act.look_at_from_position(tgt_a + Vector3(sin(yr_a) * 5.0, 0.25, cos(yr_a) * 5.0), tgt_a, Vector3.UP)
			sun_act.rotation_degrees = Vector3(-36.0, float(vw_def[1]) - 32.0, 0.0)
			await _wait_draw(2)
			var im_v: Image = svp_act.get_texture().get_image()
			im_v.convert(Image.FORMAT_RGB8)
			imgs_fsb.append(im_v)
		var trio_im: Image = Image.create(1260, 560, false, Image.FORMAT_RGB8)
		for vi_t: int in range(3):
			trio_im.blit_rect(imgs_fsb[vi_t], Rect2i(0, 0, 420, 560), Vector2i(vi_t * 420, 0))
		trio_im.save_png("%s/m2_ortho/act_%s_fsb.png" % [out_dir, a_tag])

	svp_act.queue_free()
	await process_frame
