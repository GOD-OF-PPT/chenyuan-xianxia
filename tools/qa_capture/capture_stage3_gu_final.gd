extends SceneTree
## Stage 3 QA Visual Capture for Protagonist Gu Changqing (`gu_changqing.glb` + `npr_wuxia_character.gdshader` + `BoneAttachment3D` mounts)
## Captures 7 studio verification views (matching Stage 1 cameras 1:1 + back scabbard + right-hand 5-finger sword grip)
## and Showcase UI screenshot in real Godot 4.3-stable (`gl_compatibility` / `opengl3`).


func _init() -> void:
	call_deferred("_run")


func _grab_vp_image(svp: SubViewport) -> Image:
	RenderingServer.render_loop_enabled = true
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var pulse_layer: CanvasLayer = CanvasLayer.new()
	pulse_layer.layer = 120
	var pulse_dot: ColorRect = ColorRect.new()
	pulse_dot.size = Vector2(1.0, 1.0)
	pulse_dot.color = Color(0.0, 0.0, 0.0, 0.01)
	pulse_layer.add_child(pulse_dot)
	root.add_child(pulse_layer)
	for i: int in range(8):
		pulse_dot.color.a = 0.008 if (i % 2 == 0) else 0.014
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = svp.get_texture().get_image()
	pulse_layer.queue_free()
	return img


func _setup_shared_lighting(world_root: Node3D, bg_col: Color, show_ground: bool) -> void:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = bg_col
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.04
	env.tonemap_white = 4.2
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.56, 0.68, 1.0)
	env.ambient_light_energy = 0.24
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	world_root.add_child(we)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, -38.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.36
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 6.0
	sun.shadow_blur = 1.1
	sun.shadow_opacity = 0.86
	sun.shadow_bias = 0.012
	sun.shadow_normal_bias = 1.4
	world_root.add_child(sun)

	var bounce: DirectionalLight3D = DirectionalLight3D.new()
	bounce.rotation_degrees = Vector3(50.0, 142.0, 0.0)
	bounce.light_color = Color(0.78, 0.66, 0.50)
	bounce.light_energy = 0.24
	bounce.shadow_enabled = false
	world_root.add_child(bounce)

	if show_ground:
		var ped_mat: StandardMaterial3D = StandardMaterial3D.new()
		ped_mat.albedo_color = Color(0.56, 0.58, 0.56)
		ped_mat.roughness = 0.88
		var cyl: CylinderMesh = CylinderMesh.new()
		cyl.top_radius = 0.58
		cyl.bottom_radius = 0.60
		cyl.height = 0.030
		cyl.radial_segments = 48
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = cyl
		mi.material_override = ped_mat
		mi.position = Vector3(0.0, -0.015, 0.0)
		world_root.add_child(mi)
		SongArchBuilder3D.spawn_contact_shadow_disc_node(world_root, 0.48, 0.82, Vector3.ZERO)


func _render_actor_shot(
	out_png: String,
	vp_size: Vector2i,
	yaw_deg: float,
	anim_state: String,
	anim_t: float,
	combo_idx: int,
	unsheathed: bool,
	is_ortho: bool,
	fov_or_size: float,
	cam_pos: Vector3,
	cam_target: Vector3,
	bg_col: Color,
	show_ground: bool,
	gaze_cam: bool = false
) -> void:
	var svc: SubViewportContainer = SubViewportContainer.new()
	svc.size = Vector2(vp_size.x, vp_size.y)
	svc.stretch = true
	root.add_child(svc)

	var svp: SubViewport = SubViewport.new()
	svp.size = vp_size
	svp.msaa_3d = Viewport.MSAA_4X
	svp.own_world_3d = true
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svc.add_child(svp)

	var w3d: Node3D = Node3D.new()
	svp.add_child(w3d)
	_setup_shared_lighting(w3d, bg_col, show_ground)

	var cam: Camera3D = Camera3D.new()
	cam.current = true
	w3d.add_child(cam)
	if is_ortho:
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = fov_or_size
	else:
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.fov = fov_or_size
	cam.look_at_from_position(cam_pos, cam_target, Vector3.UP)

	var rig: TripoCharacterRig3D = TripoCharacterRig3D.new()
	w3d.add_child(rig)
	var ok: bool = rig.setup_gu_changqing()
	if not ok:
		push_error("Failed to setup TripoCharacterRig3D!")
	rig.rotation.y = deg_to_rad(yaw_deg)
	rig.force_unsheathed_override = 1 if unsheathed else 0
	rig.has_gaze_target = gaze_cam
	rig.gaze_target_world = cam_pos
	await process_frame
	rig.step_rig(anim_state, anim_t, 0.016, combo_idx, 0.0, 1.0, 0.0, rig.rotation.y)
	await process_frame
	rig.step_rig(anim_state, anim_t, 0.0, combo_idx, 0.0, 1.0, 0.0, rig.rotation.y)

	var img: Image = await _grab_vp_image(svp)
	img.save_png(out_png)
	svc.queue_free()
	await process_frame


func _run() -> void:
	await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(1280, 900))
	await process_frame

	var out_dir: String = OS.get_environment("STAGE3_OUT")
	if out_dir.is_empty():
		out_dir = "/home/antigravity/.gemini/jetski/scratch/stage3_gu_renders"
	DirAccess.make_dir_recursive_absolute(out_dir)

	var pitch_rad: float = deg_to_rad(35.0)
	var dist_m: float = 12.0
	var center_a: Vector3 = Vector3(0.0, 0.90, 0.0)
	var cam_pos_ortho: Vector3 = center_a + Vector3(0.0, sin(pitch_rad) * dist_m, cos(pitch_rad) * dist_m)

	# 1. In-game 35° ortho ~250px peaceful (sheathed back scabbard + hilt)
	await _render_actor_shot(
		out_dir.path_join("s3_ingame_250px_peaceful.png"),
		Vector2i(400, 400), 26.0, "idle", 1.50, 1, false,
		true, 2.333, cam_pos_ortho, center_a, Color(0.66, 0.69, 0.66, 1.0), true, false
	)
	# 2. In-game 35° ortho ~250px combat (unsheathed Qingfeng sword in hand, upright forward cleave!)
	await _render_actor_shot(
		out_dir.path_join("s3_ingame_250px_combat.png"),
		Vector2i(400, 400), 22.0, "attack_1", 0.24, 1, true,
		true, 2.42, cam_pos_ortho, Vector3(0.0, 0.88, 0.0), Color(0.46, 0.49, 0.45, 1.0), true, false
	)
	# 3. Half-body 20° (peaceful sheathed, subtle gaze)
	await _render_actor_shot(
		out_dir.path_join("s3_halfbody_20deg.png"),
		Vector2i(340, 760), 20.0, "idle", 1.50, 1, false,
		false, 28.5, Vector3(0.0, 1.25, 2.55), Vector3(0.0, 1.21, 0.0), Color(0.73, 0.73, 0.68, 1.0), false, true
	)
	# 4. Face front 6° (comparing directly against raw PR #46 to verify cheek hair-shadow stripes are GONE!)
	await _render_actor_shot(
		out_dir.path_join("s3_face_front_6deg.png"),
		Vector2i(480, 440), 6.0, "idle", 1.50, 1, false,
		false, 15.5, Vector3(0.0, 1.628, 1.04), Vector3(0.0, 1.616, 0.01), Color(0.73, 0.73, 0.68, 1.0), false, false
	)
	# 5. Face side 48°
	await _render_actor_shot(
		out_dir.path_join("s3_face_side_48deg.png"),
		Vector2i(480, 440), 48.0, "idle", 1.50, 1, false,
		false, 16.0, Vector3(0.0, 1.632, 1.10), Vector3(0.0, 1.618, 0.0), Color(0.73, 0.73, 0.68, 1.0), false, false
	)
	# 6. Rear 3/4 back scabbard & ponytail verification
	await _render_actor_shot(
		out_dir.path_join("s3_back_scabbard.png"),
		Vector2i(440, 620), 156.0, "idle", 1.50, 1, false,
		false, 26.0, Vector3(0.0, 1.28, 2.35), Vector3(0.0, 1.18, 0.0), Color(0.70, 0.72, 0.68, 1.0), false, false
	)
	# 7. Right-hand 5-finger Qingfeng sword grip close-up (combat idle forward guard)
	await _render_actor_shot(
		out_dir.path_join("s3_hand_sword_grip.png"),
		Vector2i(480, 520), 28.0, "idle", 1.50, 1, true,
		false, 24.0, Vector3(-0.36, 1.02, 1.25), Vector3(-0.08, 0.94, 0.24), Color(0.68, 0.70, 0.67, 1.0), false, false
	)

	# Ensure autoload singletons exist when running via `-s SceneTree` so live world & showcase capture cleanly
	for al_def: Array in [
		["DataDB", "res://src/game_state/data_db.gd"],
		["NotifyHub", "res://src/game_state/notify_hub.gd"],
		["InputRouter", "res://src/game_state/input_router.gd"],
		["CampaignState", "res://src/game_state/campaign_state.gd"],
		["SaveManager", "res://src/game_state/save_manager.gd"],
	]:
		var aname: String = str(al_def[0])
		if root.get_node_or_null(aname) == null:
			var sc: Script = load(str(al_def[1])) as Script
			var inst: Node = sc.new() as Node
			inst.name = aname
			root.add_child(inst)
	await process_frame

	DisplayServer.window_set_size(Vector2i(1920, 1080))
	root.content_scale_size = Vector2i(1920, 1080)
	await process_frame

	# 8. Capture GuCharacterShowcase interactive viewer UI (1920x1080)
	var sc_showcase: PackedScene = load("res://src/presentation/ui/gu_character_showcase.tscn") as PackedScene
	if sc_showcase != null:
		var ui_inst: Control = sc_showcase.instantiate() as Control
		root.add_child(ui_inst)
		for _f: int in range(6):
			await process_frame
		await RenderingServer.frame_post_draw
		var ui_img: Image = root.get_texture().get_image()
		ui_img.save_png(out_dir.path_join("s3_showcase_viewer_1080p.png"))
		ui_inst.queue_free()
		await process_frame

	# 9. Capture live in-game Tingyu Town (Master A) & Cangmu Cave (Master B) 1080p via capture_gate3_worker.gd
	var base: String = ProjectSettings.globalize_path("res://").path_join("../tools/qa_capture").simplify_path()
	var gate3_w: RefCounted = load(base + "/capture_gate3_worker.gd").new()
	await gate3_w.run_capture(self, out_dir)

	print("STAGE3_RENDERS_OK -> ", out_dir)
	quit(0)
