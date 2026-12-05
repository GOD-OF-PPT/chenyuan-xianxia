extends RefCounted
## Stage 1 QA-only Side-by-Side Comparison Worker (not shipped game code).
## Renders existing v0.7.3 Gu Changqing (`chr_gu_changqing.glb`) vs MPFB2 Lean Young Swordsman Base Mesh
## under 100% identical lighting, environment, shader pipeline, and camera transforms across:
##   1) In-game Master A angle (35 deg ortho, character ~250 px tall at 1:1 1080p pixel density)
##   2) In-game Master B angle (35 deg ortho, sword-drawn combat lunge)
##   3) Half-body view (20 deg yaw, head-to-hand torso/shoulder/hand comparison)
##   4) Face front (6 deg yaw) & Face 3/4 profile (48 deg yaw)

var _mpfb_eye_tex: ImageTexture = null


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
	for i: int in range(5):
		pulse_dot.color.a = 0.008 if (i % 2 == 0) else 0.014
		await tree.process_frame
	await RenderingServer.frame_post_draw
	var img: Image = svp.get_texture().get_image()
	pulse_layer.queue_free()
	return img


func _get_mpfb_eye_tex() -> ImageTexture:
	if _mpfb_eye_tex != null:
		return _mpfb_eye_tex
	var sz: int = 256
	var img: Image = Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	for y: int in range(sz):
		var vf: float = (float(y) + 0.5) / float(sz)
		for x: int in range(sz):
			var uf: float = (float(x) + 0.5) / float(sz)
			var dx: float = uf - 0.5
			var dy: float = vf - 0.5
			var r: float = sqrt(dx * dx + dy * dy)
			var sclera: Color = Color(0.86, 0.84, 0.80, 1.0)
			# Subtle upper eyelid shadow across top of cornea/sclera
			var lid_shd: float = clampf(1.0 - smoothstep(0.46, 0.68, vf) * 0.28, 0.72, 1.0)
			var col: Color = sclera * lid_shd
			col.a = 1.0
			if r < 0.235:
				var iris_t: float = clampf(r / 0.235, 0.0, 1.0)
				var iris_in: Color = Color(0.24, 0.19, 0.16, 1.0)
				var iris_limbus: Color = Color(0.10, 0.09, 0.09, 1.0)
				var iris_c: Color = iris_in.lerp(iris_limbus, smoothstep(0.68, 1.0, iris_t))
				# Lower crescent catch-bounce inside iris
				var lower_glow: float = maxf(0.0, -dy / 0.235) * (1.0 - smoothstep(0.75, 1.0, iris_t))
				iris_c = iris_c.lerp(Color(0.36, 0.29, 0.24, 1.0), lower_glow * 0.45)
				var edge_aa: float = 1.0 - smoothstep(0.218, 0.235, r)
				col = col.lerp(iris_c * lid_shd, edge_aa)
				col.a = 1.0
			if r < 0.105:
				var pup_aa: float = 1.0 - smoothstep(0.090, 0.105, r)
				col = col.lerp(Color(0.04, 0.04, 0.05, 1.0), pup_aa)
			# Crisp gongbi catchlight dot (upper-left sun direction)
			var hl_d: float = Vector2(dx + 0.065, dy - 0.068).length()
			if hl_d < 0.032:
				var hl_aa: float = 1.0 - smoothstep(0.018, 0.032, hl_d)
				col = col.lerp(Color(0.96, 0.95, 0.92, 1.0), hl_aa * 0.92)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	_mpfb_eye_tex = ImageTexture.create_from_image(img)
	return _mpfb_eye_tex


func _make_studio_env(bg_col: Color) -> Environment:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = bg_col
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.04
	env.tonemap_white = 4.2
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.56, 0.68, 1.0)
	env.ambient_light_energy = 0.22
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
	sun.shadow_blur = 1.1
	sun.shadow_opacity = 0.86
	sun.shadow_bias = 0.008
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


func _spawn_v073_gu(parent: Node3D, yaw_deg: float, mode: String) -> ProceduralActor3D:
	var gu: ProceduralActor3D = ProceduralActor3D.new()
	parent.add_child(gu)
	gu.setup_character_3d("gu_changqing", 1.0 / 1.22)
	var yaw_r: float = deg_to_rad(yaw_deg)
	var facing: Vector2 = Vector2(sin(yaw_r), cos(yaw_r))
	if mode == "combat_lunge":
		NotifyHub.combat_active = true
		gu.step_pose_3d(facing, "attack_1", 0.14, 1.0, 1)
		if gu.weapon_mesh_node != null:
			gu.weapon_mesh_node.visible = true
		if gu.peaceful_hand_r_node != null:
			gu.peaceful_hand_r_node.visible = false
		if gu.sheathed_hilt_node != null:
			gu.sheathed_hilt_node.visible = false
		NotifyHub.combat_active = false
	else:
		NotifyHub.combat_active = false
		gu.step_pose_3d(facing, "idle", 0.0, 1.0)
	gu.rotation.y = yaw_r
	return gu


func _apply_world_bone_rot(skel: Skeleton3D, bone_name: String, world_rot: Basis) -> void:
	var bi: int = skel.find_bone(bone_name)
	if bi < 0:
		return
	var rest_local: Basis = skel.get_bone_rest(bi).basis
	var b_global: Basis = skel.get_bone_global_rest(bi).basis.orthonormalized()
	var pose_basis: Basis = (rest_local * b_global.inverse() * world_rot * b_global).orthonormalized()
	skel.set_bone_pose_rotation(bi, pose_basis.get_rotation_quaternion())


var _mpfb_skin_sh: Shader = null


var _mpfb_eye_sh: Shader = null


func _get_mpfb_skin_shader() -> Shader:
	if _mpfb_skin_sh != null:
		return _mpfb_skin_sh
	_mpfb_skin_sh = Shader.new()
	_mpfb_skin_sh.code = """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
uniform vec4 skin_base : source_color = vec4(0.68, 0.49, 0.38, 1.0);
uniform vec4 skin_crevice : source_color = vec4(0.40, 0.26, 0.19, 1.0);
uniform vec4 trunks_base : source_color = vec4(0.16, 0.21, 0.23, 1.0);
uniform float sss_strength = 0.20;
varying float v_ao;
varying float v_trunks;
void vertex() {
	v_ao = clamp(COLOR.r, 0.0, 1.0);
	float top_edge = 1.0 - smoothstep(0.950, 0.968, VERTEX.y);
	float bot_edge = smoothstep(0.785, 0.805, VERTEX.y);
	float x_mask = 1.0 - smoothstep(0.185, 0.215, abs(VERTEX.x));
	v_trunks = top_edge * bot_edge * x_mask;
}
void fragment() {
	float crev = 1.0 - smoothstep(0.18, 0.88, v_ao);
	vec3 s_col = mix(skin_base.rgb, skin_crevice.rgb, crev * 0.58);
	vec3 t_col = mix(trunks_base.rgb, trunks_base.rgb * 0.55, crev * 0.65);
	float t_mask = smoothstep(0.20, 0.80, v_trunks);
	ALBEDO = mix(s_col, t_col, t_mask);
	ROUGHNESS = mix(0.66, 0.84, t_mask);
	SPECULAR = 0.18;
}
void light() {
	vec3 world_l = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
	vec3 N = normalize(NORMAL);
	vec3 L = normalize(LIGHT);
	vec3 V = normalize(VIEW);
	vec3 H = normalize(L + V);
	float ndotl = dot(N, L);
	float ndoth = max(dot(N, H), 0.0);
	float shadow_ao = mix(0.32, 1.0, smoothstep(0.12, 0.86, v_ao));
	float wrap = 0.16 + sss_strength * (1.0 - v_trunks) * 0.28;
	float diff_w = clamp((ndotl + wrap) / (1.0 + wrap), 0.0, 1.0);
	vec3 sss_band = vec3(0.84, 0.48, 0.38) * sss_strength * (1.0 - v_trunks) * exp(-pow((ndotl + 0.05) * 3.0, 2.0)) * 0.28;
	float spec = pow(ndoth, 22.0) * 0.05 * step(0.0, ndotl) * shadow_ao;
	if (LIGHT_IS_DIRECTIONAL) {
		if (world_l.y > 0.0) {
			float shd_att = mix(0.38, 1.0, ATTENUATION);
			float sun_vis = diff_w * shd_att * shadow_ao;
			vec3 cool_sky = vec3(0.05, 0.10, 0.14) * (1.0 - sun_vis) * shadow_ao;
			DIFFUSE_LIGHT += LIGHT_COLOR * (0.64 * sun_vis + sss_band * shd_att) + cool_sky;
			SPECULAR_LIGHT += LIGHT_COLOR * spec * shd_att;
		} else {
			float bw = 0.38 + 0.62 * clamp(ndotl * 0.5 + 0.5, 0.0, 1.0);
			DIFFUSE_LIGHT += LIGHT_COLOR * 0.42 * bw * mix(0.55, 1.0, v_ao);
		}
	}
}
"""
	return _mpfb_skin_sh


func _get_mpfb_eye_shader() -> Shader:
	if _mpfb_eye_sh != null:
		return _mpfb_eye_sh
	_mpfb_eye_sh = Shader.new()
	_mpfb_eye_sh.code = """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
varying vec2 v_cornea;
varying float v_front;
void vertex() {
	float cx = (VERTEX.x >= 0.0) ? 0.0310 : -0.0310;
	v_cornea = vec2((VERTEX.x - cx) / 0.0125, (VERTEX.y - 1.6591) / 0.0125);
	v_front = smoothstep(-0.1, 0.2, NORMAL.z);
}
void fragment() {
	float r = length(v_cornea);
	float lid_shd = clamp(1.0 - smoothstep(0.05, 0.52, v_cornea.y) * 0.34, 0.66, 1.0);
	vec3 col = vec3(0.84, 0.82, 0.78) * lid_shd;
	if (v_front > 0.1 && r < 0.52) {
		float it = clamp(r / 0.52, 0.0, 1.0);
		vec3 iris = mix(vec3(0.22, 0.17, 0.14), vec3(0.07, 0.07, 0.08), smoothstep(0.65, 1.0, it));
		float glow = max(0.0, -v_cornea.y / 0.52) * (1.0 - smoothstep(0.7, 1.0, it));
		iris = mix(iris, vec3(0.35, 0.28, 0.22), glow * 0.45);
		float e_aa = 1.0 - smoothstep(0.47, 0.52, r);
		col = mix(col, iris * lid_shd, e_aa);
		if (r < 0.23) {
			col = mix(col, vec3(0.03, 0.03, 0.04), 1.0 - smoothstep(0.19, 0.23, r));
		}
		float hl = length(v_cornea - vec2(-0.14, 0.15));
		if (hl < 0.085) {
			col = mix(col, vec3(0.95, 0.94, 0.90), (1.0 - smoothstep(0.045, 0.085, hl)) * 0.92);
		}
	}
	ALBEDO = col;
	ROUGHNESS = 0.10;
	SPECULAR = 0.45;
}
"""
	return _mpfb_eye_sh


func _make_mpfb_surface_mat(si: int, m_name: String, pbr_sh: Shader, out_sh: Shader) -> ShaderMaterial:
	var om: ShaderMaterial = ShaderMaterial.new()
	om.shader = out_sh
	om.set_shader_parameter("ink_color", Color(0.08, 0.10, 0.11, 1.0))
	om.set_shader_parameter("outline_width", 0.0040)

	if si == 1 or m_name.contains("eye"):
		var sm_e: ShaderMaterial = ShaderMaterial.new()
		sm_e.shader = _get_mpfb_eye_shader()
		return sm_e
	elif si == 2 or m_name.contains("lash"):
		var sm_l: ShaderMaterial = ShaderMaterial.new()
		sm_l.shader = pbr_sh
		sm_l.set_shader_parameter("albedo_base", Color(0.09, 0.09, 0.10))
		sm_l.set_shader_parameter("albedo_crevice", Color(0.05, 0.05, 0.06))
		sm_l.set_shader_parameter("roughness_base", 0.75)
		return sm_l

	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = _get_mpfb_skin_shader()
	om.set_shader_parameter("mat_outline_scale", 0.28)
	sm.next_pass = om
	return sm


func _spawn_mpfb2_base(parent: Node3D, glb_abs_path: String, yaw_deg: float, mode: String) -> Node3D:
	var doc: GLTFDocument = GLTFDocument.new()
	var state: GLTFState = GLTFState.new()
	var err: int = doc.append_from_file(glb_abs_path, state)
	if err != OK:
		push_error("Failed to load MPFB2 GLB: " + glb_abs_path)
		return Node3D.new()
	var scene_root: Node3D = doc.generate_scene(state) as Node3D
	parent.add_child(scene_root)

	var pbr_sh: Shader = load("res://src/presentation/shaders_3d/pbr_song_actor.gdshader") as Shader
	var out_sh: Shader = load("res://src/presentation/shaders_3d/pbr_ink_outline.gdshader") as Shader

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
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			imi.get_parent().add_child(mi)
			if skel != null:
				mi.skeleton = mi.get_path_to(skel)
			for si: int in range(arr_mesh.get_surface_count()):
				var orig_mat: Material = imp_mesh.get_surface_material(si)
				var m_name: String = imp_mesh.get_surface_name(si)
				if orig_mat != null and not orig_mat.resource_name.is_empty():
					m_name = orig_mat.resource_name
				mi.set_surface_override_material(si, _make_mpfb_surface_mat(si, m_name, pbr_sh, out_sh))
			imi.queue_free()
		elif n is MeshInstance3D and not n.name.ends_with("_Runtime"):
			var mi2: MeshInstance3D = n as MeshInstance3D
			if mi2.mesh != null:
				for si: int in range(mi2.mesh.get_surface_count()):
					var smat: Material = mi2.mesh.surface_get_material(si)
					var m_name2: String = smat.resource_name if (smat != null and not smat.resource_name.is_empty()) else ""
					mi2.set_surface_override_material(si, _make_mpfb_surface_mat(si, m_name2, pbr_sh, out_sh))

	if skel != null:
		var ax_x: Vector3 = Vector3(1.0, 0.0, 0.0)
		var ax_y: Vector3 = Vector3(0.0, 1.0, 0.0)
		var ax_z: Vector3 = Vector3(0.0, 0.0, 1.0)
		if mode == "combat_lunge":
			scene_root.position.y = -0.05
			_apply_world_bone_rot(skel, "pelvis", Basis(ax_y, deg_to_rad(-16.0)) * Basis(ax_x, deg_to_rad(7.0)))
			_apply_world_bone_rot(skel, "spine_01", Basis(ax_y, deg_to_rad(10.0)) * Basis(ax_x, deg_to_rad(5.0)))
			_apply_world_bone_rot(skel, "spine_03", Basis(ax_y, deg_to_rad(14.0)))
			_apply_world_bone_rot(skel, "head", Basis(ax_y, deg_to_rad(10.0)) * Basis(ax_x, deg_to_rad(-5.0)))
			_apply_world_bone_rot(skel, "upperarm_l", Basis(ax_z, deg_to_rad(-16.0)) * Basis(ax_x, deg_to_rad(-28.0)))
			_apply_world_bone_rot(skel, "lowerarm_l", Basis(ax_x, deg_to_rad(-44.0)) * Basis(ax_y, deg_to_rad(-16.0)))
			_apply_world_bone_rot(skel, "upperarm_r", Basis(ax_z, deg_to_rad(12.0)) * Basis(ax_x, deg_to_rad(-24.0)) * Basis(ax_y, deg_to_rad(-16.0)))
			_apply_world_bone_rot(skel, "lowerarm_r", Basis(ax_x, deg_to_rad(-14.0)))
			_apply_world_bone_rot(skel, "thigh_l", Basis(ax_x, deg_to_rad(-28.0)) * Basis(ax_z, deg_to_rad(6.0)))
			_apply_world_bone_rot(skel, "calf_l", Basis(ax_x, deg_to_rad(28.0)))
			_apply_world_bone_rot(skel, "foot_l", Basis(ax_x, deg_to_rad(-4.0)))
			_apply_world_bone_rot(skel, "thigh_r", Basis(ax_x, deg_to_rad(20.0)) * Basis(ax_z, deg_to_rad(-6.0)))
			_apply_world_bone_rot(skel, "calf_r", Basis(ax_x, deg_to_rad(4.0)))
			_apply_world_bone_rot(skel, "foot_r", Basis(ax_x, deg_to_rad(-18.0)))
			var ba_r: BoneAttachment3D = BoneAttachment3D.new()
			ba_r.bone_name = "hand_r"
			skel.add_child(ba_r)
			var sw_pkg: Dictionary = BlenderActorLoader3D.get_static_prop_mesh_and_mats("prop_gu_qingfeng_unsheathed")
			if sw_pkg.has("mesh"):
				var sw_mi: MeshInstance3D = MeshInstance3D.new()
				sw_mi.mesh = sw_pkg["mesh"] as ArrayMesh
				var smats: Array = sw_pkg["actor_mats"] as Array
				for si: int in range(mini(sw_mi.mesh.get_surface_count(), smats.size())):
					sw_mi.set_surface_override_material(si, smats[si] as ShaderMaterial)
				sw_mi.rotation_degrees = Vector3(-15.0, -85.0, 25.0)
				sw_mi.position = Vector3(-0.02, -0.05, 0.04)
				ba_r.add_child(sw_mi)
		else:
			_apply_world_bone_rot(skel, "clavicle_l", Basis(ax_z, deg_to_rad(-3.0)))
			_apply_world_bone_rot(skel, "upperarm_l", Basis(ax_z, deg_to_rad(-32.0)) * Basis(ax_x, deg_to_rad(3.0)))
			_apply_world_bone_rot(skel, "lowerarm_l", Basis(ax_z, deg_to_rad(-5.0)) * Basis(ax_x, deg_to_rad(-9.0)))
			_apply_world_bone_rot(skel, "clavicle_r", Basis(ax_z, deg_to_rad(3.0)))
			_apply_world_bone_rot(skel, "upperarm_r", Basis(ax_z, deg_to_rad(32.0)) * Basis(ax_x, deg_to_rad(3.0)))
			_apply_world_bone_rot(skel, "lowerarm_r", Basis(ax_z, deg_to_rad(5.0)) * Basis(ax_x, deg_to_rad(-9.0)))
			_apply_world_bone_rot(skel, "thigh_l", Basis(ax_x, deg_to_rad(-2.0)))
			_apply_world_bone_rot(skel, "thigh_r", Basis(ax_x, deg_to_rad(2.0)))

	scene_root.rotation.y = deg_to_rad(yaw_deg)
	return scene_root


func _render_pair_shot(
	tree: SceneTree,
	out_dir: String,
	mpfb_glb: String,
	shot_id: String,
	vp_size: Vector2i,
	yaw_deg: float,
	mode: String,
	is_ortho: bool,
	fov_or_size: float,
	cam_pos: Vector3,
	cam_target: Vector3,
	bg_col: Color = Color(0.73, 0.73, 0.68, 1.0),
	show_ground: bool = true
) -> void:
	for which: String in ["v073", "mpfb2"]:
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

		if which == "v073":
			_spawn_v073_gu(w3d, yaw_deg, mode)
		else:
			_spawn_mpfb2_base(w3d, mpfb_glb, yaw_deg, mode)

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
		img.save_png(out_dir.path_join("%s_%s.png" % [shot_id, which]))
		svc.queue_free()
		await tree.process_frame


func run_capture(tree: SceneTree) -> int:
	var out_dir: String = OS.get_environment("STAGE1_OUT")
	var mpfb_glb: String = OS.get_environment("MPFB2_GLB")
	if out_dir.is_empty() or mpfb_glb.is_empty():
		push_error("STAGE1_OUT and MPFB2_GLB environment variables are required")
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

	# 1. In-game Master A angle: 35 deg orthogonal pitch, character ~250 px tall inside 400x400 native frame
	await _render_pair_shot(
		tree, out_dir, mpfb_glb, "ingame_250px_peaceful",
		Vector2i(400, 400), 26.0, "peaceful",
		true, 2.333, cam_pos_ortho, center_a,
		Color(0.66, 0.69, 0.66, 1.0), true
	)

	# 2. In-game Master B angle: 35 deg orthogonal pitch, combat lunge ~245 px tall inside 400x400 native frame
	await _render_pair_shot(
		tree, out_dir, mpfb_glb, "ingame_250px_combat",
		Vector2i(400, 400), -34.0, "combat_lunge",
		true, 2.42, cam_pos_ortho, Vector3(0.0, 0.86, 0.0),
		Color(0.46, 0.49, 0.45, 1.0), true
	)

	# 3. Half-body studio comparison (340x760, identical FOV 28.5 deg, yaw 20 deg — includes both full 5-finger hands!)
	await _render_pair_shot(
		tree, out_dir, mpfb_glb, "halfbody_20deg",
		Vector2i(340, 760), 20.0, "peaceful",
		false, 28.5, Vector3(0.0, 1.25, 2.55), Vector3(0.0, 1.21, 0.0),
		Color(0.73, 0.73, 0.68, 1.0), false
	)

	# 4. Face front-3/4 comparison (480x440, identical FOV 15.5 deg, yaw 6 deg)
	await _render_pair_shot(
		tree, out_dir, mpfb_glb, "face_front_6deg",
		Vector2i(480, 440), 6.0, "peaceful",
		false, 15.5, Vector3(0.0, 1.648, 1.04), Vector3(0.0, 1.636, 0.01),
		Color(0.73, 0.73, 0.68, 1.0), false
	)

	# 5. Face side-3/4 profile comparison (480x440, identical FOV 16.0 deg, yaw 48 deg)
	await _render_pair_shot(
		tree, out_dir, mpfb_glb, "face_side_48deg",
		Vector2i(480, 440), 48.0, "peaceful",
		false, 16.0, Vector3(0.0, 1.654, 1.10), Vector3(0.0, 1.640, 0.0),
		Color(0.73, 0.73, 0.68, 1.0), false
	)

	print("STAGE1_RAW_RENDERS_DONE -> ", out_dir)
	return 0
