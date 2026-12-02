extends RefCounted
## Scratch v4 look-dev capture worker: renders Open-Source Realistic Wuxia Gu Changqing
## under the exact same Stage 1 Godot 4.3 gl_compatibility lighting & 5 cameras as v0.7.3.


func _grab_vp_image(tree: SceneTree, svp: SubViewport) -> Image:
	RenderingServer.render_loop_enabled = true
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var pulse_layer: CanvasLayer = CanvasLayer.new()
	pulse_layer.layer = 120
	var pulse_dot: ColorRect = ColorRect.new()
	pulse_dot.size = Vector2(1.0, 1.0)
	pulse_dot.color = Color(0.0, 0.0, 0.0, 0.01)
	pulse_layer.add_child(pulse_dot)
	tree.root.add_child(pulse_layer)
	for i: int in range(6):
		pulse_dot.color.a = 0.008 if (i % 2 == 0) else 0.014
		await tree.process_frame
	await RenderingServer.frame_post_draw
	var img: Image = svp.get_texture().get_image()
	pulse_layer.queue_free()
	return img


func _make_studio_env(bg_col: Color) -> Environment:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = bg_col
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.04
	env.tonemap_white = 4.2
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.56, 0.68, 1.0)
	env.ambient_light_energy = 0.24
	return env


func _setup_shared_lighting(world_root: Node3D, bg_col: Color = Color(0.73, 0.73, 0.68, 1.0), show_ground: bool = true) -> void:
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = _make_studio_env(bg_col)
	world_root.add_child(we)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, -38.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.36
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 6.0
	sun.shadow_blur = 1.2
	sun.shadow_opacity = 0.86
	sun.shadow_bias = 0.016
	sun.shadow_normal_bias = 1.6
	world_root.add_child(sun)

	var bounce: DirectionalLight3D = DirectionalLight3D.new()
	bounce.rotation_degrees = Vector3(50.0, 142.0, 0.0)
	bounce.light_color = Color(0.78, 0.66, 0.50)
	bounce.light_energy = 0.26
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


func _tune_imported_pbr_mat(orig_mat: Material, mesh_name: String) -> Material:
	if orig_mat == null or not (orig_mat is BaseMaterial3D):
		return orig_mat
	var bm: BaseMaterial3D = (orig_mat as BaseMaterial3D).duplicate() as BaseMaterial3D
	var lname: String = (mesh_name + " " + bm.resource_name).to_lower()
	if lname.contains("eye") or lname.contains("iris"):
		bm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		bm.cull_mode = BaseMaterial3D.CULL_BACK
		bm.metallic = 0.0
		bm.roughness = 0.04
		bm.metallic_specular = 0.92
		bm.emission_enabled = true
		bm.emission_texture = bm.albedo_texture
		bm.emission = Color(1.0, 0.96, 0.92, 1.0)
		bm.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		bm.emission_energy_multiplier = 0.28
	elif lname.contains("haircards") or lname.contains("ponytail") or lname.contains("hairfix"):
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		bm.alpha_scissor_threshold = 0.28
		bm.cull_mode = BaseMaterial3D.CULL_DISABLED
		bm.metallic = 0.0
		bm.roughness = 0.42
	elif lname.contains("robe") or lname.contains("sash") or lname.contains("object_5") or lname.contains("object_8"):
		bm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		bm.cull_mode = BaseMaterial3D.CULL_DISABLED
		bm.metallic = 0.0
		bm.vertex_color_use_as_albedo = true
		bm.vertex_color_is_srgb = true
	elif lname.contains("collar"):
		bm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		bm.cull_mode = BaseMaterial3D.CULL_DISABLED
		bm.metallic = 0.0
	elif lname.contains("headandhands") or lname.contains("man") or lname.contains("material_5"):
		bm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		bm.cull_mode = BaseMaterial3D.CULL_BACK
		bm.metallic = 0.0
		bm.roughness = 0.54
	else:
		bm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		bm.cull_mode = BaseMaterial3D.CULL_BACK
	return bm


func _apply_world_bone_rot(skel: Skeleton3D, bone_name: String, world_rot: Basis) -> void:
	var bi: int = skel.find_bone(bone_name)
	if bi < 0:
		return
	var rest_local: Basis = skel.get_bone_rest(bi).basis
	var b_global: Basis = skel.get_bone_global_rest(bi).basis.orthonormalized()
	var pose_basis: Basis = (rest_local * b_global.inverse() * world_rot * b_global).orthonormalized()
	skel.set_bone_pose_rotation(bi, pose_basis.get_rotation_quaternion())


func _add_world_bone_delta(skel: Skeleton3D, bone_name: String, world_delta: Basis) -> void:
	var bi: int = skel.find_bone(bone_name)
	if bi < 0:
		return
	var cur_pose: Basis = Basis(skel.get_bone_pose_rotation(bi))
	var b_global: Basis = skel.get_bone_global_pose(bi).basis.orthonormalized()
	var next_pose: Basis = (cur_pose * b_global.inverse() * world_delta * b_global).orthonormalized()
	skel.set_bone_pose_rotation(bi, next_pose.get_rotation_quaternion())


func _spawn_opensource_gu(parent: Node3D, glb_path: String, yaw_deg: float, mode: String) -> Node3D:
	var doc: GLTFDocument = GLTFDocument.new()
	var state: GLTFState = GLTFState.new()
	var err: int = doc.append_from_file(glb_path, state)
	if err != OK:
		push_error("Failed to load GLB: " + glb_path)
		return Node3D.new()
	var scene_root: Node3D = doc.generate_scene(state) as Node3D
	parent.add_child(scene_root)

	var skel: Skeleton3D = null
	for n: Node in scene_root.find_children("*", "Skeleton3D", true, false):
		skel = n as Skeleton3D

	for n: Node in scene_root.find_children("*", "*", true, false):
		if n is ImporterMeshInstance3D:
			var imi: ImporterMeshInstance3D = n as ImporterMeshInstance3D
			var imp_mesh: ImporterMesh = imi.mesh
			if imp_mesh == null:
				continue
			var arr_mesh: ArrayMesh = imp_mesh.get_mesh()
			var mi: MeshInstance3D = MeshInstance3D.new()
			mi.name = imi.name + "_Runtime"
			mi.transform = imi.transform
			mi.mesh = arr_mesh
			mi.skin = imi.skin
			var is_eye: bool = imi.name.to_lower().contains("eye") or imi.name.to_lower().contains("iris")
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if is_eye else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			imi.get_parent().add_child(mi)
			if skel != null:
				mi.skeleton = mi.get_path_to(skel)
			for si: int in range(arr_mesh.get_surface_count()):
				var orig_mat: Material = imp_mesh.get_surface_material(si)
				mi.set_surface_override_material(si, _tune_imported_pbr_mat(orig_mat, imi.name))
			imi.queue_free()
		elif n is MeshInstance3D and not n.name.ends_with("_Runtime"):
			var mi2: MeshInstance3D = n as MeshInstance3D
			if mi2.mesh != null:
				for si: int in range(mi2.mesh.get_surface_count()):
					var smat: Material = mi2.mesh.surface_get_material(si)
					mi2.set_surface_override_material(si, _tune_imported_pbr_mat(smat, mi2.name))

	var ap: AnimationPlayer = null
	for n: Node in scene_root.find_children("*", "AnimationPlayer", true, false):
		ap = n as AnimationPlayer

	var ax_x: Vector3 = Vector3(1.0, 0.0, 0.0)
	var ax_y: Vector3 = Vector3(0.0, 1.0, 0.0)
	var ax_z: Vector3 = Vector3(0.0, 0.0, 1.0)

	if mode == "peaceful":
		if ap != null and ap.has_animation("idle_loop"):
			ap.play("idle_loop")
			ap.seek(0.15, true)
			ap.advance(0.0)
			ap.active = false
		if skel != null:
			# Relaxed Wuxia standing sleeves: both 5-finger hands sit cleanly outside the skirt folds!
			_add_world_bone_delta(skel, "LeftArm", Basis(ax_z, deg_to_rad(-20.0)) * Basis(ax_x, deg_to_rad(-5.0)))
			_add_world_bone_delta(skel, "RightArm", Basis(ax_z, deg_to_rad(20.0)) * Basis(ax_x, deg_to_rad(-5.0)))
			_add_world_bone_delta(skel, "LeftForeArm", Basis(ax_z, deg_to_rad(4.0)) * Basis(ax_x, deg_to_rad(-14.0)))
			_add_world_bone_delta(skel, "RightForeArm", Basis(ax_z, deg_to_rad(-4.0)) * Basis(ax_x, deg_to_rad(-14.0)))
	elif mode == "combat_lunge":
		if ap != null:
			ap.active = false
		if skel != null:
			skel.reset_bone_poses()
			scene_root.position.y = -0.04
			_apply_world_bone_rot(skel, "Hips", Basis(ax_y, deg_to_rad(-16.0)) * Basis(ax_x, deg_to_rad(7.0)))
			_apply_world_bone_rot(skel, "Spine1", Basis(ax_y, deg_to_rad(9.0)) * Basis(ax_x, deg_to_rad(4.0)))
			_apply_world_bone_rot(skel, "Spine3", Basis(ax_y, deg_to_rad(13.0)))
			_apply_world_bone_rot(skel, "Head", Basis(ax_y, deg_to_rad(12.0)) * Basis(ax_x, deg_to_rad(-5.0)))
			_apply_world_bone_rot(skel, "Ponytail1", Basis(ax_x, deg_to_rad(22.0)) * Basis(ax_z, deg_to_rad(14.0)))
			_apply_world_bone_rot(skel, "Ponytail2", Basis(ax_x, deg_to_rad(18.0)) * Basis(ax_z, deg_to_rad(10.0)))
			_apply_world_bone_rot(skel, "LeftArm", Basis(ax_z, deg_to_rad(-10.0)) * Basis(ax_x, deg_to_rad(-26.0)))
			_apply_world_bone_rot(skel, "LeftForeArm", Basis(ax_x, deg_to_rad(-38.0)) * Basis(ax_y, deg_to_rad(-14.0)))
			# Thrust/sweep Jian diagonally forward so full blade from hilt to tip fits cleanly inside 400x400 frame!
			_apply_world_bone_rot(skel, "RightArm", Basis(ax_z, deg_to_rad(14.0)) * Basis(ax_x, deg_to_rad(-24.0)) * Basis(ax_y, deg_to_rad(6.0)))
			_apply_world_bone_rot(skel, "RightForeArm", Basis(ax_x, deg_to_rad(-20.0)) * Basis(ax_y, deg_to_rad(12.0)))
			_apply_world_bone_rot(skel, "LeftUpLeg", Basis(ax_x, deg_to_rad(-26.0)) * Basis(ax_z, deg_to_rad(5.0)))
			_apply_world_bone_rot(skel, "LeftLeg", Basis(ax_x, deg_to_rad(26.0)))
			_apply_world_bone_rot(skel, "LeftFoot", Basis(ax_x, deg_to_rad(-4.0)))
			_apply_world_bone_rot(skel, "RightUpLeg", Basis(ax_x, deg_to_rad(18.0)) * Basis(ax_z, deg_to_rad(-5.0)))
			_apply_world_bone_rot(skel, "RightLeg", Basis(ax_x, deg_to_rad(6.0)))
			_apply_world_bone_rot(skel, "RightFoot", Basis(ax_x, deg_to_rad(-16.0)))

	scene_root.rotation.y = deg_to_rad(yaw_deg)
	return scene_root


func _render_shot(
	tree: SceneTree,
	out_png: String,
	glb_path: String,
	vp_size: Vector2i,
	yaw_deg: float,
	mode: String,
	is_ortho: bool,
	fov_or_size: float,
	cam_pos: Vector3,
	cam_target: Vector3,
	bg_col: Color,
	show_ground: bool
) -> void:
	var svc: SubViewportContainer = SubViewportContainer.new()
	svc.size = Vector2(vp_size.x, vp_size.y)
	svc.stretch = true
	tree.root.add_child(svc)

	var svp: SubViewport = SubViewport.new()
	svp.size = vp_size
	svp.msaa_3d = Viewport.MSAA_4X
	svp.own_world_3d = true
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svc.add_child(svp)

	var w3d: Node3D = Node3D.new()
	svp.add_child(w3d)
	_setup_shared_lighting(w3d, bg_col, show_ground)
	_spawn_opensource_gu(w3d, glb_path, yaw_deg, mode)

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

	var img: Image = await _grab_vp_image(tree, svp)
	img.save_png(out_png)
	svc.queue_free()
	await tree.process_frame


func run_capture(tree: SceneTree) -> int:
	var out_dir: String = OS.get_environment("STAGE1_OS_OUT")
	var sheathed_glb: String = OS.get_environment("OS_SHEATHED_GLB")
	var drawn_glb: String = OS.get_environment("OS_DRAWN_GLB")
	if out_dir.is_empty() or sheathed_glb.is_empty() or drawn_glb.is_empty():
		push_error("STAGE1_OS_OUT, OS_SHEATHED_GLB, and OS_DRAWN_GLB environment variables are required")
		return 1

	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(1280, 900))
	await tree.process_frame

	var pitch_rad: float = deg_to_rad(35.0)
	var dist_m: float = 12.0
	var center_a: Vector3 = Vector3(0.0, 0.90, 0.0)
	var cam_pos_ortho: Vector3 = center_a + Vector3(0.0, sin(pitch_rad) * dist_m, cos(pitch_rad) * dist_m)

	await _render_shot(
		tree, out_dir.path_join("ingame_250px_peaceful_os.png"), sheathed_glb,
		Vector2i(400, 400), 26.0, "peaceful",
		true, 2.333, cam_pos_ortho, center_a, Color(0.66, 0.69, 0.66, 1.0), true
	)
	await _render_shot(
		tree, out_dir.path_join("ingame_250px_combat_os.png"), drawn_glb,
		Vector2i(400, 400), -34.0, "combat_lunge",
		true, 2.42, cam_pos_ortho, Vector3(0.0, 0.86, 0.0), Color(0.46, 0.49, 0.45, 1.0), true
	)
	await _render_shot(
		tree, out_dir.path_join("halfbody_20deg_os.png"), sheathed_glb,
		Vector2i(340, 760), 20.0, "peaceful",
		false, 28.5, Vector3(0.0, 1.25, 2.55), Vector3(0.0, 1.21, 0.0), Color(0.73, 0.73, 0.68, 1.0), false
	)
	await _render_shot(
		tree, out_dir.path_join("face_front_6deg_os.png"), sheathed_glb,
		Vector2i(480, 440), 6.0, "peaceful",
		false, 15.5, Vector3(0.0, 1.604, 1.04), Vector3(0.0, 1.594, 0.01), Color(0.73, 0.73, 0.68, 1.0), false
	)
	await _render_shot(
		tree, out_dir.path_join("face_side_48deg_os.png"), sheathed_glb,
		Vector2i(480, 440), 48.0, "peaceful",
		false, 16.0, Vector3(0.0, 1.608, 1.10), Vector3(0.0, 1.596, 0.0), Color(0.73, 0.73, 0.68, 1.0), false
	)
	print("OPENSOURCE_LOOKDEV_V4_DONE -> ", out_dir)
	return 0
