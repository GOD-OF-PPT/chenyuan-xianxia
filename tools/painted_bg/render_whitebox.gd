extends SceneTree
## CP-03 / Painted Backdrop Spike: Deterministic 2400x1400 Whitebox 5-Image Renderer
## Usage (MUST run with isolated XDG_* directories under xvfb-run + opengl3):
##   XDG_DATA_HOME=... XDG_CONFIG_HOME=... XDG_CACHE_HOME=... \
##   xvfb-run -a -s "-screen 0 2400x1400x24" godot --path project \
##     --display-driver x11 --rendering-driver opengl3 --audio-driver Dummy \
##     --script res://../tools/painted_bg/render_whitebox.gd -- --zone=tingyu_town
##
## Outputs in assets_src/painted_bg/<zone_id>/whitebox/:
##   1. color.png      (2400x1400 flat material-category whitebox + simple upper-left sun light)
##   2. id.png         (2400x1400 exact per-object RGB ID map, MSAA_DISABLED) + id_legend.json
##   3. depth16.png    (2400x1400 16-bit grayscale linear orthographic camera depth PNG)
##   4. edges.png      (2400x1400 ID + world-normal + depth discontinuity edge map)
##   5. legacy.png     (2400x1400 current v0.9.2 3D environment render for A/B comparison)
## Actors, NPCs, pets, and interactables (cauldron, stele, chests, etc.) are hidden, exposing clean ground.

const ZONE_SIZE_PX := Vector2i(2400, 1400)
const ZONE_CENTER_2D := Vector2(1200.0, 700.0)
const DEPTH_NEAR_M := 10.0
const DEPTH_FAR_M := 60.0


func _init() -> void:
	call_deferred("_run")


func _wait_draw(frames: int = 6) -> void:
	RenderingServer.render_loop_enabled = true
	for _i: int in range(frames):
		await process_frame
	await RenderingServer.frame_post_draw


func _parse_args() -> Dictionary:
	var zone_id: String = OS.get_environment("PAINTED_BG_ZONE").strip_edges()
	if zone_id == "":
		zone_id = "tingyu_town"
	var out_dir: String = OS.get_environment("PAINTED_BG_OUT_DIR").strip_edges()
	var all_args: PackedStringArray = OS.get_cmdline_args()
	all_args.append_array(OS.get_cmdline_user_args())
	for a: String in all_args:
		if a.begins_with("--zone="):
			zone_id = a.substr("--zone=".length()).strip_edges()
		elif a.begins_with("--out-dir="):
			out_dir = a.substr("--out-dir=".length()).strip_edges()
	var repo_root: String = ProjectSettings.globalize_path("res://..").simplify_path()
	if out_dir == "":
		out_dir = repo_root + "/assets_src/painted_bg/" + zone_id + "/whitebox"
	return {"zone_id": zone_id, "out_dir": out_dir, "repo_root": repo_root}


func _check_isolated_xdg() -> bool:
	var xdg_data: String = OS.get_environment("XDG_DATA_HOME").strip_edges()
	var home_dir: String = OS.get_environment("HOME").strip_edges()
	if xdg_data == "" or (home_dir != "" and xdg_data == home_dir + "/.local/share"):
		printerr("[render_whitebox] ERROR: Must run with isolated XDG_DATA_HOME / XDG_CONFIG_HOME / XDG_CACHE_HOME.")
		return false
	return true


func _run() -> void:
	if not _check_isolated_xdg():
		quit(2)
		return

	var cfg: Dictionary = _parse_args()
	var zone_id: String = str(cfg["zone_id"])
	var out_dir: String = str(cfg["out_dir"])
	var repo_root: String = str(cfg["repo_root"])
	DirAccess.make_dir_recursive_absolute(out_dir)

	root.size = ZONE_SIZE_PX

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
	cs_n.set("sandbox_mode", true)

	var stage_script: GDScript = load("res://src/presentation/world3d/qinglan_stage_3d.gd") as GDScript
	var stage: Node = stage_script.new() as Node
	root.add_child(stage)
	await process_frame
	await process_frame

	if DisplayServer.get_name() == "headless":
		printerr("[render_whitebox] ERROR: Cannot render whitebox in headless display driver; use xvfb-run + --rendering-driver opengl3.")
		quit(2)
		return

	var empty_lights: Array[Dictionary] = []
	stage.call("build_zone_3d", zone_id, empty_lights)

	# Whitebox & legacy passes must inspect pure 3D geometry (never an active PaintedBackdrop3D)
	var pb_existing: Variant = stage.get("painted_backdrop")
	if is_instance_valid(pb_existing):
		var pb_node: Node = pb_existing as Node
		if pb_node.has_method("cleanup_painted_backdrop"):
			pb_node.call("cleanup_painted_backdrop")
		if pb_node.get_parent() != null:
			pb_node.get_parent().remove_child(pb_node)
		pb_node.free()
		stage.set("painted_backdrop", null)

	var sub_vp: SubViewport = stage.get("sub_vp") as SubViewport
	var cam_3d: Camera3D = stage.get("camera_3d") as Camera3D
	var sun_l: DirectionalLight3D = stage.get("sun_light_3d") as DirectionalLight3D
	var bounce_l: DirectionalLight3D = stage.get("bounce_light_3d") as DirectionalLight3D
	var wenv: WorldEnvironment = stage.get("world_env_node") as WorldEnvironment
	var zone_env_root: Node3D = stage.get("zone_env_root") as Node3D

	# Configure full-zone 2400x1400 1:1 orthographic projection
	var m_per_px: float = float(stage.get("METERS_PER_PX"))
	sub_vp.size = ZONE_SIZE_PX
	sub_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	stage.call("sync_camera_2d", ZONE_CENTER_2D, Vector2.ONE)
	cam_3d.keep_aspect = Camera3D.KEEP_HEIGHT
	cam_3d.size = float(ZONE_SIZE_PX.y) * m_per_px
	sun_l.directional_shadow_max_distance = 62.0

	# Force all static Tripo landmarks to LOD0 for crisp reference silhouettes
	var landmarks: Array = stage.get("world_landmarks") as Array
	for lm_v: Variant in landmarks:
		if is_instance_valid(lm_v) and (lm_v as Object).has_method("set_lod_level"):
			(lm_v as Object).call("set_lod_level", 0)

	# Hide all interactables + their contact shadow discs so clean ground is exposed
	_hide_interactables_and_actors(stage, zone_env_root)

	# -------------------------------------------------------------------------
	# PASS 1: legacy.png (2400x1400 current v0.9.2 3D environment)
	# -------------------------------------------------------------------------
	await _wait_draw(8)
	var legacy_img: Image = sub_vp.get_texture().get_image()
	var legacy_path: String = out_dir + "/legacy.png"
	legacy_img.save_png(legacy_path)
	print("[render_whitebox] 1/5 Saved legacy.png: ", legacy_img.get_size())

	# Disable weather & leaf particles for all structural passes
	var wp: CPUParticles3D = stage.get("weather_particles_3d") as CPUParticles3D
	if wp != null:
		wp.emitting = false
		wp.visible = false
	var lp: CPUParticles3D = stage.get("leaf_particles_3d") as CPUParticles3D
	if lp != null:
		lp.emitting = false
		lp.visible = false

	# Record sun direction (vector from light toward scene, and surface-to-sun vector)
	var sun_forward: Vector3 = (-sun_l.global_transform.basis.z).normalized()

	# -------------------------------------------------------------------------
	# PASS 2: color.png (2400x1400 flat material-category whitebox + upper-left sun)
	# -------------------------------------------------------------------------
	var env: Environment = wenv.environment
	env.glow_enabled = false
	env.fog_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.background_color = Color(0.76, 0.79, 0.75)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.68, 0.72, 0.74)
	env.ambient_light_energy = 0.55

	sun_l.light_color = Color(1.0, 0.96, 0.88)
	sun_l.light_energy = 0.82
	sun_l.shadow_enabled = true
	sun_l.shadow_opacity = 0.58
	if bounce_l != null:
		bounce_l.light_energy = 0.12

	var foliage_params_cache: Dictionary = _collect_foliage_params(zone_env_root)
	_apply_color_whitebox_materials(zone_env_root, foliage_params_cache, zone_id)

	await _wait_draw(8)
	var color_img: Image = sub_vp.get_texture().get_image()
	var color_path: String = out_dir + "/color.png"
	color_img.save_png(color_path)
	print("[render_whitebox] 2/5 Saved color.png: ", color_img.get_size())

	# -------------------------------------------------------------------------
	# PASS 3: id.png + id_legend.json (MSAA_DISABLED, exact RGB IDs)
	# -------------------------------------------------------------------------
	sub_vp.msaa_3d = Viewport.MSAA_DISABLED
	sun_l.visible = false
	if bounce_l != null:
		bounce_l.visible = false
	env.ambient_light_energy = 0.0
	env.background_color = Color(0.0, 0.0, 0.0, 1.0)

	var legend_objects: Array[Dictionary] = _assign_and_apply_id_materials(stage, zone_env_root, foliage_params_cache, zone_id)
	await _wait_draw(6)
	var id_img: Image = sub_vp.get_texture().get_image()
	var id_path: String = out_dir + "/id.png"
	id_img.save_png(id_path)
	print("[render_whitebox] 3/5 Saved id.png: ", id_img.get_size(), " objects=", legend_objects.size())

	# -------------------------------------------------------------------------
	# PASS 4A & 4B: _depth_rg.png & _normals.png -> Python builds depth16.png & edges.png
	# -------------------------------------------------------------------------
	_apply_depth_or_normal_pass(zone_env_root, foliage_params_cache, cam_3d.global_position, (-cam_3d.global_transform.basis.z).normalized(), true)
	await _wait_draw(6)
	var depth_rg_path: String = out_dir + "/_tmp_depth_rg.png"
	sub_vp.get_texture().get_image().save_png(depth_rg_path)

	_apply_depth_or_normal_pass(zone_env_root, foliage_params_cache, cam_3d.global_position, (-cam_3d.global_transform.basis.z).normalized(), false)
	await _wait_draw(6)
	var norm_path: String = out_dir + "/_tmp_normals.png"
	sub_vp.get_texture().get_image().save_png(norm_path)

	# Enrich id_legend.json with exact 2D pixel bounding boxes from id.png and postprocess depth16.png + edges.png
	var legend_doc: Dictionary = {
		"zone_id": zone_id,
		"size_px": [ZONE_SIZE_PX.x, ZONE_SIZE_PX.y],
		"origin_px": [0, 0],
		"meters_per_px": m_per_px,
		"pitch_deg": 35.0,
		"sun_dir_light_to_scene": [snappedf(sun_forward.x, 0.0001), snappedf(sun_forward.y, 0.0001), snappedf(sun_forward.z, 0.0001)],
		"sun_rotation_deg": [snappedf(sun_l.rotation_degrees.x, 0.01), snappedf(sun_l.rotation_degrees.y, 0.01), snappedf(sun_l.rotation_degrees.z, 0.01)],
		"depth16_range_m": [DEPTH_NEAR_M, DEPTH_FAR_M],
		"objects": legend_objects,
	}
	var legend_path: String = out_dir + "/id_legend.json"
	var lf: FileAccess = FileAccess.open(legend_path, FileAccess.WRITE)
	lf.store_string(JSON.stringify(legend_doc, "  ") + "\n")
	lf.close()

	var helper_py: String = repo_root + "/tools/painted_bg/postprocess_whitebox.py"
	var py_out: Array = []
	var py_rc: int = OS.execute("python3", PackedStringArray([helper_py, out_dir]), py_out, true)
	if py_rc != 0:
		printerr("[render_whitebox] ERROR: Python postprocess failed rc=", py_rc, " out=", py_out)
		quit(1)
		return

	print("[render_whitebox] 4/5 & 5/5 Saved depth16.png, edges.png, and id_legend.json in: ", out_dir)
	quit(0)


func _hide_interactables_and_actors(stage: Node, zone_env_root: Node3D) -> void:
	var actors_root: Node3D = stage.get("actors_root_3d") as Node3D
	if actors_root != null:
		actors_root.visible = false
	var interact_positions: Array[Vector3] = []
	for ch: Node in zone_env_root.get_children():
		if ch is Node3D:
			var n3 := ch as Node3D
			var nm: String = n3.name
			if (
				nm.begins_with("YaoluBronzeCauldron")
				or nm.begins_with("Stele")
				or nm.begins_with("InteractProp3D_")
				or nm.begins_with("PassDistantPeakChest")
			):
				interact_positions.append(n3.position)
				n3.visible = false
	for ch2: Node in zone_env_root.get_children():
		if ch2 is MeshInstance3D:
			var mi := ch2 as MeshInstance3D
			var orig_m: Material = mi.material_override
			var is_disc: bool = mi.name.contains("ContactShadow")
			if orig_m is ShaderMaterial and (orig_m as ShaderMaterial).shader != null:
				if (orig_m as ShaderMaterial).shader.resource_path.ends_with("contact_shadow_3d.gdshader"):
					is_disc = true
			if is_disc:
				for ip: Vector3 in interact_positions:
					if mi.position.distance_to(ip) < 0.45:
						mi.visible = false


func _collect_foliage_params(root_n: Node) -> Dictionary:
	var out: Dictionary = {}
	var stack: Array[Node] = [root_n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back() as Node
		for ch: Node in cur.get_children():
			stack.append(ch)
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var mat: Material = _get_primary_material(mi)
			if mat is ShaderMaterial:
				var sm := mat as ShaderMaterial
				var sp: String = sm.shader.resource_path if sm.shader != null else ""
				if sp.ends_with("contact_shadow_3d.gdshader") or sp.ends_with("ink_outline_hull.gdshader"):
					out[mi.get_instance_id()] = {"skip": true}
				elif sp.ends_with("foliage_ink_card.gdshader"):
					out[mi.get_instance_id()] = {
						"foliage": true,
						"foliage_tex": sm.get_shader_parameter("foliage_tex"),
						"alpha_ref": float(sm.get_shader_parameter("alpha_ref")) if sm.get_shader_parameter("alpha_ref") != null else 0.38,
					}
	return out


func _get_primary_material(mi: MeshInstance3D) -> Material:
	if mi.material_override != null:
		return mi.material_override
	if mi.mesh != null and mi.mesh.get_surface_count() > 0:
		var m0: Material = mi.get_surface_override_material(0)
		if m0 != null:
			return m0
		return mi.mesh.surface_get_material(0)
	return null


func _apply_color_whitebox_materials(zone_env_root: Node3D, fcache: Dictionary, zone_id: String = "tingyu_town") -> void:
	var is_cave: bool = (zone_id == "cangmu_cave")
	var terrain_sh := Shader.new()
	if is_cave:
		terrain_sh.code = """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
void fragment() {
	float road_w = clamp(COLOR.r, 0.0, 1.0);
	vec3 wall_rock_col = vec3(0.24, 0.28, 0.27);
	vec3 cave_floor_col = vec3(0.55, 0.57, 0.50);
	vec3 c = mix(wall_rock_col, cave_floor_col, road_w);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}
"""
	else:
		terrain_sh.code = """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
void fragment() {
	float road_w = clamp(COLOR.r, 0.0, 1.0);
	float court_w = clamp(COLOR.b, 0.0, 1.0);
	vec3 earth_col = vec3(0.49, 0.56, 0.46);
	vec3 road_col = vec3(0.63, 0.66, 0.67);
	vec3 court_col = vec3(0.72, 0.69, 0.62);
	vec3 c = mix(earth_col, court_col, court_w);
	c = mix(c, road_col, road_w);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}
"""
	var terrain_mat := ShaderMaterial.new()
	terrain_mat.shader = terrain_sh

	var foliage_sh := Shader.new()
	foliage_sh.code = """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
uniform sampler2D foliage_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_ref = 0.38;
uniform vec3 flat_col = vec3(0.34, 0.46, 0.36);
void fragment() {
	vec4 tc = texture(foliage_tex, UV);
	ALPHA = tc.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_ref;
	ALBEDO = mix(flat_col * 0.82, flat_col * 1.08, clamp(COLOR.a, 0.0, 1.0));
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}
"""

	var hall_sh := Shader.new()
	hall_sh.code = """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
varying vec3 v_wpos;
void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 plinth_col = vec3(0.62, 0.63, 0.64);
	vec3 timber_wall_col = vec3(0.62, 0.49, 0.39);
	vec3 roof_tile_col = vec3(0.30, 0.34, 0.38);
	vec3 c = timber_wall_col;
	if (v_wpos.y < 0.52) {
		c = plinth_col;
	} else if (v_wpos.y > 2.05 || (v_wpos.y > 1.55 && wn.y > 0.38)) {
		c = roof_tile_col;
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}
"""
	var hall_mat := ShaderMaterial.new()
	hall_mat.shader = hall_sh

	var bridge_mat := StandardMaterial3D.new()
	bridge_mat.albedo_color = Color(0.60, 0.62, 0.63)
	bridge_mat.roughness = 1.0
	bridge_mat.metallic_specular = 0.0

	var timber_bridge_mat := StandardMaterial3D.new()
	timber_bridge_mat.albedo_color = Color(0.56, 0.42, 0.30)
	timber_bridge_mat.roughness = 1.0
	timber_bridge_mat.metallic_specular = 0.0

	var waterfall_mat_wb := StandardMaterial3D.new()
	waterfall_mat_wb.albedo_color = Color(0.76, 0.87, 0.88)
	waterfall_mat_wb.roughness = 0.9
	waterfall_mat_wb.metallic_specular = 0.0

	var water_mat := StandardMaterial3D.new()
	water_mat.albedo_color = Color(0.30, 0.44, 0.46)
	water_mat.roughness = 0.95
	water_mat.metallic_specular = 0.0

	var loam_mat := StandardMaterial3D.new()
	loam_mat.albedo_color = Color(0.56, 0.50, 0.42)
	loam_mat.roughness = 1.0
	loam_mat.metallic_specular = 0.0

	var vcol_mat := StandardMaterial3D.new()
	vcol_mat.vertex_color_use_as_albedo = true
	vcol_mat.albedo_color = Color.WHITE
	vcol_mat.roughness = 1.0
	vcol_mat.metallic_specular = 0.0

	for top_ch: Node in zone_env_root.get_children():
		if top_ch is Node3D and not (top_ch as Node3D).visible:
			continue
		var top_nm: String = top_ch.name
		var stack: Array[Node] = [top_ch]
		while not stack.is_empty():
			var cur: Node = stack.pop_back() as Node
			if cur is Node3D and not (cur as Node3D).visible:
				continue
			for sub: Node in cur.get_children():
				stack.append(sub)
			if cur is MeshInstance3D:
				var mi := cur as MeshInstance3D
				var info: Dictionary = fcache.get(mi.get_instance_id(), {}) as Dictionary
				if bool(info.get("skip", false)):
					mi.visible = false
					continue
				if bool(info.get("foliage", false)):
					var fmat := ShaderMaterial.new()
					fmat.shader = foliage_sh
					if info.get("foliage_tex") != null:
						fmat.set_shader_parameter("foliage_tex", info["foliage_tex"])
					fmat.set_shader_parameter("alpha_ref", float(info.get("alpha_ref", 0.38)))
					var is_bam: bool = top_nm.contains("Bamboo") or mi.name.contains("Bamboo")
					fmat.set_shader_parameter("flat_col", Vector3(0.38, 0.50, 0.36) if is_bam else Vector3(0.32, 0.44, 0.35))
					mi.material_override = fmat
				elif top_nm.begins_with("TerrainBluestoneChunk"):
					mi.material_override = terrain_mat
				elif top_nm.begins_with("TrainingGroundPad"):
					mi.material_override = loam_mat
				elif top_nm.contains("Waterfall"):
					var is_water_curtain: bool = (top_ch.get_child_count() >= 2 and mi == top_ch.get_child(1))
					mi.material_override = waterfall_mat_wb if is_water_curtain else vcol_mat
				elif top_nm.contains("Water") or top_nm.contains("Pool"):
					mi.material_override = water_mat
				elif top_nm.begins_with("YaoluMainHall") or top_nm.begins_with("RuinedMountainTemple"):
					mi.material_override = hall_mat
				elif top_nm.begins_with("TingyuStoneArchBridge"):
					mi.material_override = bridge_mat
				elif top_nm.begins_with("PassPlankBridge"):
					mi.material_override = timber_bridge_mat
				else:
					mi.material_override = vcol_mat


func _id_index_to_rgb(idx: int) -> Array[int]:
	# Deterministic well-separated RGB color per integer index >= 1
	var r: int = ((idx * 73) + 29) % 251 + 4
	var g: int = ((idx * 151) + 67) % 251 + 4
	var b: int = ((idx * 199) + 113) % 251 + 4
	return [r, g, b]


func _classify_top_node(top_nm: String, wall_counter: int, zone_id: String = "tingyu_town") -> Dictionary:
	var oid: String = top_nm.to_snake_case()
	var category: String = "prop"
	var proxy: String = "card"
	var is_occ: bool = true

	if top_nm.begins_with("TerrainBluestoneChunk"):
		return {"object_id": "terrain_ground", "category": "ground", "proxy": "ground", "is_occluder": false}
	elif top_nm.contains("Waterfall"):
		return {"object_id": "ravine_waterfall", "category": "waterfall", "proxy": "mesh", "is_occluder": false}
	elif top_nm.contains("Water") or top_nm.contains("Pool"):
		var water_oid: String = "canal_water" if zone_id == "tingyu_town" else oid.replace("_3d", "")
		return {"object_id": water_oid, "category": "water", "proxy": "ground", "is_occluder": false}
	elif top_nm.contains("Stairs"):
		return {"object_id": oid, "category": "stairs", "proxy": "ground", "is_occluder": false}
	elif top_nm.begins_with("WolfKingStoneAltar"):
		return {"object_id": "wolf_king_stone_altar", "category": "building", "proxy": "mesh", "is_occluder": true}
	elif top_nm.begins_with("CaveGnarledRoot"):
		return {"object_id": oid, "category": "tree", "proxy": "mesh", "is_occluder": true}
	elif top_nm.begins_with("CaveStalagmite"):
		return {"object_id": oid, "category": "rockery", "proxy": "mesh", "is_occluder": true}
	elif top_nm.begins_with("CaveBronzeBrazier"):
		return {"object_id": oid, "category": "prop", "proxy": "mesh", "is_occluder": true}
	elif top_nm.contains("Embankment") or top_nm.contains("Canal"):
		if top_nm.contains("Willow"):
			return {"object_id": "canal_willow_tree", "category": "tree", "proxy": "card", "is_occluder": true}
		return {"object_id": "canal_embankment", "category": "embankment", "proxy": "mesh", "is_occluder": false}
	elif top_nm.begins_with("TingyuStoneArchBridge"):
		return {"object_id": "stone_arch_bridge", "category": "bridge", "proxy": "mesh", "is_occluder": true}
	elif top_nm.begins_with("PassPlankBridge"):
		return {"object_id": oid, "category": "bridge", "proxy": "mesh", "is_occluder": true}
	elif top_nm.begins_with("WupengBoat"):
		return {"object_id": oid, "category": "boat", "proxy": "card", "is_occluder": false}
	elif top_nm.begins_with("YaoluTimberGatehouse"):
		return {"object_id": "yaolu_gatehouse", "category": "gatehouse", "proxy": "mesh", "is_occluder": true}
	elif top_nm.begins_with("TingyuEntryPaifang"):
		return {"object_id": "entry_paifang", "category": "gatehouse", "proxy": "mesh", "is_occluder": true}
	elif top_nm.begins_with("YaoluMainHall"):
		return {"object_id": "yaolu_main_hall", "category": "building", "proxy": "card", "is_occluder": true}
	elif top_nm.begins_with("RuinedMountainTemple"):
		return {"object_id": "ruined_mountain_temple", "category": "building", "proxy": "mesh", "is_occluder": true}
	elif top_nm.begins_with("FolkHouse_"):
		return {"object_id": oid, "category": "building", "proxy": "card", "is_occluder": true}
	elif top_nm.begins_with("WaysideEarthShrine"):
		return {"object_id": "wayside_earth_shrine", "category": "building", "proxy": "card", "is_occluder": true}
	elif top_nm.begins_with("NorthExitSignpost"):
		return {"object_id": "north_exit_signpost", "category": "prop", "proxy": "mesh", "is_occluder": true}
	elif top_nm.contains("Pavilion"):
		return {"object_id": oid, "category": "pavilion", "proxy": "mesh", "is_occluder": true}
	elif top_nm.contains("Tree"):
		return {"object_id": oid.replace("_3d", ""), "category": "tree", "proxy": "card", "is_occluder": true}
	elif top_nm.begins_with("TownBamboo_") or top_nm.contains("Bamboo"):
		return {"object_id": oid.replace("_3d", ""), "category": "bamboo", "proxy": "card", "is_occluder": true}
	elif top_nm.begins_with("TownGardenRock") or top_nm.contains("Cliff") or top_nm.contains("SwordPeak"):
		return {"object_id": oid.replace("_3d", ""), "category": "rockery", "proxy": "mesh", "is_occluder": true}
	elif top_nm.begins_with("YaoluHerbDryingRack"):
		return {"object_id": "yaolu_herb_rack", "category": "prop", "proxy": "mesh", "is_occluder": true}
	elif top_nm.contains("Lantern") or top_nm.contains("SwordMound"):
		return {"object_id": oid.replace("_3d", ""), "category": "prop", "proxy": "mesh", "is_occluder": true}
	elif top_nm.begins_with("TrainingGroundPad"):
		return {"object_id": "terrain_ground", "category": "ground", "proxy": "ground", "is_occluder": false}
	elif top_nm.begins_with("TrainingGroundFence"):
		return {"object_id": "training_ground_fence", "category": "wall", "proxy": "mesh", "is_occluder": true}
	elif top_nm.contains("Wall") or top_nm.begins_with("@MeshInstance3D") or top_nm.begins_with("MeshInstance3D"):
		var wall_prefix: String = "yaolu_wall_" if zone_id == "tingyu_town" else ("%s_wall_" % zone_id)
		return {"object_id": "%s%d" % [wall_prefix, wall_counter], "category": "wall", "proxy": "mesh", "is_occluder": true}
	return {"object_id": oid, "category": category, "proxy": proxy, "is_occluder": is_occ}


func _compute_node_world_aabb(root_n: Node3D, fcache: Dictionary) -> AABB:
	var has_any: bool = false
	var merged := AABB()
	var stack: Array[Node] = [root_n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back() as Node
		if cur is Node3D and not (cur as Node3D).visible:
			continue
		for sub: Node in cur.get_children():
			stack.append(sub)
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var info: Dictionary = fcache.get(mi.get_instance_id(), {}) as Dictionary
			if bool(info.get("skip", false)) or mi.mesh == null:
				continue
			var local_b: AABB = mi.mesh.get_aabb()
			var xf: Transform3D = mi.global_transform
			for cx: int in range(2):
				for cy: int in range(2):
					for cz: int in range(2):
						var corner := Vector3(
							local_b.position.x + float(cx) * local_b.size.x,
							local_b.position.y + float(cy) * local_b.size.y,
							local_b.position.z + float(cz) * local_b.size.z
						)
						var wp: Vector3 = xf * corner
						if not has_any:
							merged = AABB(wp, Vector3.ZERO)
							has_any = true
						else:
							merged = merged.expand(wp)
	return merged


func _assign_and_apply_id_materials(stage: Node, zone_env_root: Node3D, fcache: Dictionary, zone_id: String = "tingyu_town") -> Array[Dictionary]:
	var id_sh := Shader.new()
	id_sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
uniform vec3 id_srgb = vec3(1.0, 0.0, 0.0);
uniform bool use_alpha_scissor = false;
uniform sampler2D foliage_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_ref = 0.38;
void fragment() {
	if (use_alpha_scissor) {
		ALPHA = texture(foliage_tex, UV).a;
		ALPHA_SCISSOR_THRESHOLD = alpha_ref;
	}
	ALBEDO = id_srgb;
}
"""
	var grouped: Dictionary = {} # object_id -> Dictionary
	var order_ids: Array[String] = []
	var wall_idx: int = 0
	var next_id_num: int = 1

	for top_ch: Node in zone_env_root.get_children():
		if not (top_ch is Node3D):
			continue
		var top_n3 := top_ch as Node3D
		if not top_n3.visible:
			continue
		var cls: Dictionary = _classify_top_node(top_n3.name, wall_idx, zone_id)
		var wall_prefix_chk: String = "yaolu_wall_" if zone_id == "tingyu_town" else ("%s_wall_" % zone_id)
		if str(cls["object_id"]).begins_with(wall_prefix_chk):
			wall_idx += 1
		var oid: String = str(cls["object_id"])
		if not grouped.has(oid):
			var rgb_arr: Array[int] = _id_index_to_rgb(next_id_num)
			next_id_num += 1
			grouped[oid] = {
				"object_id": oid,
				"id_index": next_id_num - 1,
				"id_rgb": rgb_arr,
				"id_hex": "#%02x%02x%02x" % [rgb_arr[0], rgb_arr[1], rgb_arr[2]],
				"category": cls["category"],
				"default_proxy": cls["proxy"],
				"is_occluder": cls["is_occluder"],
				"nodes": [],
			}
			order_ids.append(oid)
		(grouped[oid]["nodes"] as Array).append(top_n3)

	var out_list: Array[Dictionary] = []
	for oid: String in order_ids:
		var entry: Dictionary = grouped[oid] as Dictionary
		var rgb: Array = entry["id_rgb"] as Array
		var srgb_vec := Vector3(float(rgb[0]) / 255.0, float(rgb[1]) / 255.0, float(rgb[2]) / 255.0)
		var base_id_mat := ShaderMaterial.new()
		base_id_mat.shader = id_sh
		base_id_mat.set_shader_parameter("id_srgb", srgb_vec)
		base_id_mat.set_shader_parameter("use_alpha_scissor", false)

		var has_aabb: bool = false
		var merged_aabb := AABB()
		var node_names: Array[String] = []
		for n3_v: Variant in (entry["nodes"] as Array):
			var n3 := n3_v as Node3D
			node_names.append(n3.name)
			var nb: AABB = _compute_node_world_aabb(n3, fcache)
			if nb.size.length() > 0.001:
				if not has_aabb:
					merged_aabb = nb
					has_aabb = true
				else:
					merged_aabb = merged_aabb.expand(nb.position).expand(nb.end)

			var stack: Array[Node] = [n3]
			while not stack.is_empty():
				var cur: Node = stack.pop_back() as Node
				if cur is Node3D and not (cur as Node3D).visible:
					continue
				for sub: Node in cur.get_children():
					stack.append(sub)
				if cur is MeshInstance3D:
					var mi := cur as MeshInstance3D
					var info: Dictionary = fcache.get(mi.get_instance_id(), {}) as Dictionary
					if bool(info.get("skip", false)):
						mi.visible = false
						continue
					if bool(info.get("foliage", false)):
						var f_id_mat := ShaderMaterial.new()
						f_id_mat.shader = id_sh
						f_id_mat.set_shader_parameter("id_srgb", srgb_vec)
						f_id_mat.set_shader_parameter("use_alpha_scissor", true)
						if info.get("foliage_tex") != null:
							f_id_mat.set_shader_parameter("foliage_tex", info["foliage_tex"])
						f_id_mat.set_shader_parameter("alpha_ref", float(info.get("alpha_ref", 0.38)))
						mi.material_override = f_id_mat
					else:
						mi.material_override = base_id_mat

		# Compute southernmost ground footprint baseline_px in 2D map pixels
		var p_sw: Vector2 = stage.call("pos_3d_to_2d", Vector3(merged_aabb.position.x, maxf(0.0, merged_aabb.position.y), merged_aabb.end.z)) as Vector2
		var p_se: Vector2 = stage.call("pos_3d_to_2d", Vector3(merged_aabb.end.x, maxf(0.0, merged_aabb.position.y), merged_aabb.end.z)) as Vector2
		if str(entry["category"]) == "tree" or str(entry["category"]) == "bamboo":
			# Trunk base sits near XZ center of canopy AABB rather than southern leaf fringe
			var cx: float = merged_aabb.position.x + merged_aabb.size.x * 0.5
			var cz: float = merged_aabb.position.z + merged_aabb.size.z * 0.54
			var half_w: float = minf(0.95, merged_aabb.size.x * 0.28)
			p_sw = stage.call("pos_3d_to_2d", Vector3(cx - half_w, 0.0, cz)) as Vector2
			p_se = stage.call("pos_3d_to_2d", Vector3(cx + half_w, 0.0, cz)) as Vector2

		out_list.append({
			"object_id": oid,
			"id_index": entry["id_index"],
			"id_rgb": entry["id_rgb"],
			"id_hex": entry["id_hex"],
			"category": entry["category"],
			"default_proxy": entry["default_proxy"],
			"is_occluder": entry["is_occluder"],
			"node_names": node_names,
			"world_aabb": {
				"min": [snappedf(merged_aabb.position.x, 0.001), snappedf(merged_aabb.position.y, 0.001), snappedf(merged_aabb.position.z, 0.001)],
				"max": [snappedf(merged_aabb.end.x, 0.001), snappedf(merged_aabb.end.y, 0.001), snappedf(merged_aabb.end.z, 0.001)],
			},
			"baseline_px": [
				[snappedf(p_sw.x, 0.5), snappedf(p_sw.y, 0.5)],
				[snappedf(p_se.x, 0.5), snappedf(p_se.y, 0.5)],
			],
		})
	return out_list


func _apply_depth_or_normal_pass(
	zone_env_root: Node3D,
	fcache: Dictionary,
	cam_origin: Vector3,
	cam_forward: Vector3,
	is_depth: bool
) -> void:
	var sh := Shader.new()
	if is_depth:
		sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
uniform vec3 cam_origin;
uniform vec3 cam_forward;
uniform float d_near = 10.0;
uniform float d_far = 60.0;
uniform bool use_alpha_scissor = false;
uniform sampler2D foliage_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_ref = 0.38;
varying vec3 v_wpos;
void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	if (use_alpha_scissor) {
		ALPHA = texture(foliage_tex, UV).a;
		ALPHA_SCISSOR_THRESHOLD = alpha_ref;
	}
	float dist_m = dot(v_wpos - cam_origin, cam_forward);
	float dn = clamp((dist_m - d_near) / max(0.001, d_far - d_near), 0.0, 1.0);
	float u16 = floor(dn * 65535.0 + 0.5);
	float hi = floor(u16 / 256.0) / 255.0;
	float lo = mod(u16, 256.0) / 255.0;
	ALBEDO = vec3(hi, lo, 0.0);
}
"""
	else:
		sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
uniform bool use_alpha_scissor = false;
uniform sampler2D foliage_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_ref = 0.38;
void fragment() {
	if (use_alpha_scissor) {
		ALPHA = texture(foliage_tex, UV).a;
		ALPHA_SCISSOR_THRESHOLD = alpha_ref;
	}
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	ALBEDO = clamp(wn * 0.5 + vec3(0.5), vec3(0.0), vec3(1.0));
}
"""

	var solid_mat := ShaderMaterial.new()
	solid_mat.shader = sh
	solid_mat.set_shader_parameter("use_alpha_scissor", false)
	if is_depth:
		solid_mat.set_shader_parameter("cam_origin", cam_origin)
		solid_mat.set_shader_parameter("cam_forward", cam_forward)
		solid_mat.set_shader_parameter("d_near", DEPTH_NEAR_M)
		solid_mat.set_shader_parameter("d_far", DEPTH_FAR_M)

	var stack: Array[Node] = [zone_env_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back() as Node
		if cur is Node3D and not (cur as Node3D).visible:
			continue
		for sub: Node in cur.get_children():
			stack.append(sub)
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var info: Dictionary = fcache.get(mi.get_instance_id(), {}) as Dictionary
			if bool(info.get("skip", false)):
				continue
			if bool(info.get("foliage", false)):
				var fmat := ShaderMaterial.new()
				fmat.shader = sh
				fmat.set_shader_parameter("use_alpha_scissor", true)
				if info.get("foliage_tex") != null:
					fmat.set_shader_parameter("foliage_tex", info["foliage_tex"])
				fmat.set_shader_parameter("alpha_ref", float(info.get("alpha_ref", 0.38)))
				if is_depth:
					fmat.set_shader_parameter("cam_origin", cam_origin)
					fmat.set_shader_parameter("cam_forward", cam_forward)
					fmat.set_shader_parameter("d_near", DEPTH_NEAR_M)
					fmat.set_shader_parameter("d_far", DEPTH_FAR_M)
				mi.material_override = fmat
			else:
				mi.material_override = solid_mat
