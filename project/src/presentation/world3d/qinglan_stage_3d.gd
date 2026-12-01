class_name QinglanStage3D
extends Node2D
## 100% 原生 Godot 4.3 3D API 全屏三渲二仙侠世界舞台（SubViewport + Camera3D + Node3D）
## 严格对齐 docs/design/20-art-bible.md AB-08、12-exploration-and-levels.md EL-07 与 30-tech-architecture-godot.md TA-03：
## - 以 35° 正交 Camera3D 建立逻辑世界 Rect2(0, 0, 2400, 1400) 与三维空间 (X, Y_up, Z) 的像素级精确双射
## - 人物屏幕站立高度 ~90px（1.78m），建筑屋脊高度 250~330px（4.5~5.6m，真实 2.8x~3.4x 比例）
## - 完整驱动三张立体箱庭（听雨镇、青岚山道、苍木古窟）、全 3D 骨骼角色/巨兽、3D 弧形刀光、残影瞬身与 Q/E 同伴天降协战

const METERS_PER_PX: float = 1.0 / 62.0
const PITCH_DEG: float = 35.0
const SIN_PITCH: float = 0.573576436
const COS_PITCH: float = 0.819152044
const CAM_DIST_M: float = 32.0

var sub_vp: SubViewport = null
var display_sprite: Sprite2D = null
var world_root_3d: Node3D = null
var world_env_node: WorldEnvironment = null
var sun_light_3d: DirectionalLight3D = null
var camera_3d: Camera3D = null

var zone_env_root: Node3D = null
var actors_root_3d: Node3D = null
var vfx_root_3d: Node3D = null
var weather_particles_3d: CPUParticles3D = null
var leaf_particles_3d: CPUParticles3D = null

var terrain_mat: ShaderMaterial = null
var water_mat: ShaderMaterial = null

## 实体与建筑屋檐遮挡同步表
var actor_3d_map: Dictionary = {} # instance_id (int) -> ProceduralActor3D
var roof_occluders: Array[Dictionary] = [] # [{rect_2d: Rect2, mat: ShaderMaterial, cur_alpha: float}]
var synced_omni_lights: Array[Dictionary] = [] # [{pl2d: PointLight2D, omni: OmniLight3D, base_energy: float}]

## 瞬态 3D 战斗特效池（刀光弧带 / 飞剑 / 瞬身残影 / Q,E 同伴天降协战 / 地面朱砂阵环）
var active_slashes: Array[Dictionary] = []
var active_projectiles: Array[Dictionary] = []
var active_afterimages: Array[Dictionary] = []
var active_assists: Array[Dictionary] = []
var active_rings: Array[Dictionary] = []

var _anim_clock: float = 0.0
var _cur_zone_id: String = ""
var _headless_mode: bool = false
var total_slashes_spawned: int = 0
var total_assists_spawned: int = 0
var total_afterimages_spawned: int = 0


func _ready() -> void:
	_headless_mode = (DisplayServer.get_name() == "headless")
	_init_3d_viewport()


func _process(_delta: float) -> void:
	_sync_omni_lights_from_2d()
	for iid_v: Variant in actor_3d_map.keys():
		var obj: Object = instance_from_id(int(iid_v))
		var a3: ProceduralActor3D = actor_3d_map[iid_v] as ProceduralActor3D
		if is_instance_valid(obj) and obj is Node2D and is_instance_valid(a3):
			var n2d: Node2D = obj as Node2D
			var standby: bool = bool(n2d.get("is_assist_standby"))
			var alive_ok: bool = true if n2d.get("alive") == null else bool(n2d.get("alive"))
			a3.visible = n2d.visible and (not standby) and alive_ok and n2d.modulate.a > 0.02
			if a3.visible:
				a3.position = pos_2d_to_3d(n2d.position, 0.0)
	var p_node: Node = get_parent()
	if p_node != null:
		var cam_v: Variant = p_node.get("_camera")
		if cam_v is Camera2D:
			var c2d: Camera2D = cam_v as Camera2D
			sync_camera_2d(c2d.get_screen_center_position(), c2d.zoom)


func _sync_omni_lights_from_2d() -> void:
	for ld: Dictionary in synced_omni_lights:
		var pl2d: PointLight2D = ld.get("pl2d", null) as PointLight2D
		var omni: OmniLight3D = ld.get("omni", null) as OmniLight3D
		if is_instance_valid(pl2d) and is_instance_valid(omni):
			omni.visible = pl2d.enabled and pl2d.visible
			var orig_e: float = maxf(0.1, float(ld.get("orig_pl_energy", 1.0)))
			omni.light_energy = float(ld.get("base_energy", 2.0)) * (pl2d.energy / orig_e)


func _init_3d_viewport() -> void:
	if sub_vp != null:
		return
	_headless_mode = (DisplayServer.get_name() == "headless")
	sub_vp = SubViewport.new()
	sub_vp.name = "QinglanSubViewport3D"
	sub_vp.size = Vector2i(1920, 1080)
	sub_vp.own_world_3d = true
	sub_vp.transparent_bg = false
	sub_vp.msaa_3d = Viewport.MSAA_4X
	sub_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED if _headless_mode else SubViewport.UPDATE_ALWAYS
	add_child(sub_vp)

	world_root_3d = Node3D.new()
	world_root_3d.name = "WorldRoot3D"
	sub_vp.add_child(world_root_3d)

	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.15, 0.21, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.60, 0.68, 0.70)
	env.ambient_light_energy = 0.86
	env.fog_enabled = true
	env.fog_light_color = Color(0.28, 0.38, 0.40)
	env.fog_density = 0.0065
	world_env_node = WorldEnvironment.new()
	world_env_node.environment = env
	world_root_3d.add_child(world_env_node)

	# 左上 45° 唯一主天光（从西北上方照向东南下方，投射真实右下软阴影，严格契合 20-art-bible.md）
	sun_light_3d = DirectionalLight3D.new()
	sun_light_3d.name = "DirectionalSun3D"
	world_root_3d.add_child(sun_light_3d)
	sun_light_3d.position = Vector3(-20.0, 28.0, -18.0)
	sun_light_3d.rotation_degrees = Vector3(-52.0, -138.0, 0.0)
	sun_light_3d.light_color = Color(0.94, 0.95, 0.95)
	sun_light_3d.light_energy = 1.22
	sun_light_3d.shadow_enabled = true
	sun_light_3d.directional_shadow_max_distance = 65.0

	camera_3d = Camera3D.new()
	camera_3d.name = "IsometricCamera3D"
	camera_3d.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera_3d.keep_aspect = Camera3D.KEEP_HEIGHT
	camera_3d.size = 1080.0 * METERS_PER_PX
	camera_3d.near = 0.5
	camera_3d.far = 140.0
	camera_3d.current = true
	world_root_3d.add_child(camera_3d)
	sync_camera_2d(Vector2(960.0, 540.0), Vector2.ONE)

	zone_env_root = Node3D.new()
	zone_env_root.name = "ZoneEnvironment3D"
	world_root_3d.add_child(zone_env_root)

	actors_root_3d = Node3D.new()
	actors_root_3d.name = "ActorsRoot3D"
	world_root_3d.add_child(actors_root_3d)

	vfx_root_3d = Node3D.new()
	vfx_root_3d.name = "CombatVfxRoot3D"
	world_root_3d.add_child(vfx_root_3d)

	_init_weather_particles()

	# Display Sprite2D anchored in world space following camera center
	display_sprite = Sprite2D.new()
	display_sprite.name = "Stage3DDisplaySprite"
	display_sprite.centered = true
	if not _headless_mode:
		display_sprite.texture = sub_vp.get_texture()
	var unshaded_mat: CanvasItemMaterial = CanvasItemMaterial.new()
	unshaded_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	display_sprite.material = unshaded_mat
	add_child(display_sprite)


func _init_weather_particles() -> void:
	if _headless_mode:
		return
	# 3D 斜风雨丝（CPUParticles3D 100% 兼容 WebGL2 / gl_compatibility）
	weather_particles_3d = CPUParticles3D.new()
	weather_particles_3d.name = "RainParticles3D"
	weather_particles_3d.amount = 140
	weather_particles_3d.lifetime = 0.95
	weather_particles_3d.preprocess = 0.8
	weather_particles_3d.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	weather_particles_3d.emission_box_extents = Vector3(18.0, 0.5, 14.0)
	weather_particles_3d.direction = Vector3(-0.22, -1.0, 0.15).normalized()
	weather_particles_3d.spread = 2.5
	weather_particles_3d.gravity = Vector3.ZERO
	weather_particles_3d.initial_velocity_min = 18.0
	weather_particles_3d.initial_velocity_max = 22.0

	var rmat: StandardMaterial3D = StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	rmat.albedo_color = Color(0.72, 0.82, 0.84, 0.28)
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(0.018, 0.68, 0.018)
	bm.material = rmat
	weather_particles_3d.mesh = bm
	world_root_3d.add_child(weather_particles_3d)

	# 3D 随风飘落竹叶
	leaf_particles_3d = CPUParticles3D.new()
	leaf_particles_3d.name = "BambooLeafParticles3D"
	leaf_particles_3d.amount = 28
	leaf_particles_3d.lifetime = 3.8
	leaf_particles_3d.preprocess = 1.5
	leaf_particles_3d.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	leaf_particles_3d.emission_box_extents = Vector3(16.0, 1.0, 12.0)
	leaf_particles_3d.direction = Vector3(-0.7, -0.45, 0.35).normalized()
	leaf_particles_3d.spread = 18.0
	leaf_particles_3d.gravity = Vector3(-0.6, -0.8, 0.2)
	leaf_particles_3d.initial_velocity_min = 2.2
	leaf_particles_3d.initial_velocity_max = 3.8
	var lmat: StandardMaterial3D = StandardMaterial3D.new()
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	lmat.albedo_color = Color(0.26, 0.46, 0.36, 0.85)
	var lm: PrismMesh = PrismMesh.new()
	lm.size = Vector3(0.18, 0.06, 0.03)
	lm.material = lmat
	leaf_particles_3d.mesh = lm
	world_root_3d.add_child(leaf_particles_3d)


static func pos_2d_to_3d(p2: Vector2, height_m: float = 0.0) -> Vector3:
	return Vector3(p2.x * METERS_PER_PX, height_m, (p2.y * METERS_PER_PX) / SIN_PITCH)


static func pos_3d_to_2d(p3: Vector3) -> Vector2:
	# Accounts for isometric 35° vertical elevation shift: screen_dy = Z*sin(35°) - Y*cos(35°)
	var px: float = p3.x / METERS_PER_PX
	var py: float = (p3.z * SIN_PITCH - p3.y * COS_PITCH) / METERS_PER_PX
	return Vector2(px, py)


func sync_camera_2d(cam_center_2d: Vector2, cam_zoom: Vector2) -> void:
	if camera_3d == null:
		return
	var z_val: float = maxf(0.25, cam_zoom.y)
	camera_3d.size = (1080.0 * METERS_PER_PX) / z_val
	var target_3d: Vector3 = pos_2d_to_3d(cam_center_2d, 0.0)
	var cam_pos: Vector3 = target_3d + Vector3(0.0, CAM_DIST_M * SIN_PITCH, CAM_DIST_M * COS_PITCH)
	if camera_3d.is_inside_tree():
		camera_3d.look_at_from_position(cam_pos, target_3d, Vector3.UP)
	else:
		camera_3d.position = cam_pos
		camera_3d.rotation_degrees = Vector3(-PITCH_DEG, 0.0, 0.0)

	if display_sprite != null:
		display_sprite.position = cam_center_2d
		display_sprite.scale = Vector2(1.0 / maxf(0.25, cam_zoom.x), 1.0 / z_val)

	if weather_particles_3d != null:
		weather_particles_3d.position = target_3d + Vector3(2.0, 9.5, -2.0)
	if leaf_particles_3d != null:
		leaf_particles_3d.position = target_3d + Vector3(4.0, 7.5, -1.5)


func clear_all_3d_zone_content() -> void:
	roof_occluders.clear()
	synced_omni_lights.clear()
	for d: Dictionary in active_slashes:
		if is_instance_valid(d.get("node", null)):
			(d["node"] as Node).queue_free()
	active_slashes.clear()
	for d: Dictionary in active_projectiles:
		if is_instance_valid(d.get("node", null)):
			(d["node"] as Node).queue_free()
	active_projectiles.clear()
	for d: Dictionary in active_afterimages:
		if is_instance_valid(d.get("node", null)):
			(d["node"] as Node).queue_free()
	active_afterimages.clear()
	for d: Dictionary in active_assists:
		if is_instance_valid(d.get("node", null)):
			(d["node"] as Node).queue_free()
	active_assists.clear()
	for d: Dictionary in active_rings:
		if is_instance_valid(d.get("node", null)):
			(d["node"] as Node).queue_free()
	active_rings.clear()

	for k_v: Variant in actor_3d_map.keys():
		var n3: ProceduralActor3D = actor_3d_map[k_v] as ProceduralActor3D
		if is_instance_valid(n3):
			n3.queue_free()
	actor_3d_map.clear()
	interactable_3d_map.clear()

	if zone_env_root != null:
		for ch: Node in zone_env_root.get_children():
			ch.queue_free()


var interactable_3d_map: Dictionary = {} # id_str -> Node3D


func build_zone_3d(zone_id: String, zone_point_lights_2d: Array[Dictionary]) -> void:
	_init_3d_viewport()
	clear_all_3d_zone_content()
	_cur_zone_id = zone_id

	var env: Environment = world_env_node.environment
	if zone_id == "tingyu_town":
		env.background_color = Color(0.16, 0.23, 0.24)
		env.ambient_light_color = Color(0.62, 0.70, 0.72)
		env.ambient_light_energy = 0.88
		env.fog_light_color = Color(0.30, 0.40, 0.42)
		env.fog_density = 0.0052
		sun_light_3d.light_color = Color(0.90, 0.94, 0.96)
		sun_light_3d.light_energy = 1.20
		if weather_particles_3d != null:
			weather_particles_3d.emitting = true
		if leaf_particles_3d != null:
			leaf_particles_3d.emitting = true
		if not _headless_mode:
			_build_tingyu_town_3d()
	elif zone_id == "qinglan_pass":
		env.background_color = Color(0.12, 0.19, 0.21)
		env.ambient_light_color = Color(0.56, 0.66, 0.68)
		env.ambient_light_energy = 0.84
		env.fog_light_color = Color(0.25, 0.37, 0.39)
		env.fog_density = 0.0075
		sun_light_3d.light_color = Color(0.88, 0.93, 0.94)
		sun_light_3d.light_energy = 1.16
		if weather_particles_3d != null:
			weather_particles_3d.emitting = true
		if leaf_particles_3d != null:
			leaf_particles_3d.emitting = true
		if not _headless_mode:
			_build_qinglan_pass_3d()
	else:
		# cangmu_cave: subterranean cool jade/slate cavern, zero outdoor rain or bamboo leaves!
		env.background_color = Color(0.06, 0.09, 0.11)
		env.ambient_light_color = Color(0.40, 0.49, 0.52)
		env.ambient_light_energy = 0.74
		env.fog_light_color = Color(0.13, 0.21, 0.24)
		env.fog_density = 0.0088
		sun_light_3d.light_color = Color(0.66, 0.78, 0.82)
		sun_light_3d.light_energy = 0.86
		if weather_particles_3d != null:
			weather_particles_3d.emitting = false
		if leaf_particles_3d != null:
			leaf_particles_3d.emitting = false
		if not _headless_mode:
			_build_cangmu_cave_3d()

	# Mount physical OmniLight3D nodes synced 1:1 with Zone PointLight2D nodes!
	for ld: Dictionary in zone_point_lights_2d:
		var pl2d: PointLight2D = ld.get("light", ld.get("node", null)) as PointLight2D
		if pl2d == null or not is_instance_valid(pl2d):
			continue
		var omni: OmniLight3D = OmniLight3D.new()
		omni.name = "Omni3D_" + str(pl2d.name)
		var p3: Vector3 = pos_2d_to_3d(pl2d.position, 1.05)
		omni.position = p3
		omni.light_color = pl2d.color
		var orig_e: float = maxf(0.1, float(ld.get("base_energy", pl2d.energy)))
		var base_e: float = orig_e * 3.10
		omni.light_energy = base_e
		omni.omni_range = maxf(8.4, float(pl2d.texture_scale) * 3.8)
		omni.omni_attenuation = 0.82
		zone_env_root.add_child(omni)
		synced_omni_lights.append({
			"pl2d": pl2d,
			"omni": omni,
			"base_energy": base_e,
			"orig_pl_energy": orig_e,
		})


func _build_organic_terrain_mesh(
	road_segments: Array[Array],
	water_cut_y_min: float,
	chasm_rect_2d: Rect2,
	stone_light: Color,
	stone_dark: Color,
	moss_col: Color,
	wetness: float
) -> MeshInstance3D:
	var sh: Shader = load("res://src/presentation/shaders_3d/wet_bluestone_3d.gdshader") as Shader
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = sh
	terrain_mat.set_shader_parameter("stone_light", stone_light)
	terrain_mat.set_shader_parameter("stone_dark", stone_dark)
	terrain_mat.set_shader_parameter("moss_col", moss_col)
	terrain_mat.set_shader_parameter("wetness", wetness)

	var nx: int = 64
	var nz: int = 44
	var grid_p: Array[PackedVector3Array] = []
	var grid_c: Array[PackedColorArray] = []

	for iz: int in range(nz + 1):
		var row_p: PackedVector3Array = PackedVector3Array()
		var row_c: PackedColorArray = PackedColorArray()
		var py: float = -120.0 + float(iz) / float(nz) * 1640.0
		for ix: int in range(nx + 1):
			var px: float = -120.0 + float(ix) / float(nx) * 2640.0
			var pt2: Vector2 = Vector2(px, py)

			var min_road_d: float = 9999.0
			var road_half_w: float = 95.0
			for seg: Array in road_segments:
				var a: Vector2 = seg[0] as Vector2
				var b: Vector2 = seg[1] as Vector2
				var hw: float = float(seg[2])
				var ab: Vector2 = b - a
				var t_proj: float = clampf((pt2 - a).dot(ab) / maxf(1.0, ab.length_squared()), 0.0, 1.0)
				var d: float = pt2.distance_to(a + ab * t_proj)
				if d - hw < min_road_d - road_half_w:
					min_road_d = d
					road_half_w = hw

			var road_weight: float = 1.0 - smoothstep(road_half_w * 0.68, road_half_w * 1.18, min_road_d)
			var h_m: float = (1.0 - road_weight) * 0.06 * sin(px * 0.015) * cos(py * 0.018)

			# Canal / chasm depression
			if py > water_cut_y_min:
				var depth_t: float = smoothstep(water_cut_y_min, water_cut_y_min + 55.0, py)
				h_m -= depth_t * 1.35
				road_weight *= (1.0 - depth_t)
			if chasm_rect_2d.size.x > 1.0 and chasm_rect_2d.grow(40.0).has_point(pt2):
				var dx_c: float = minf(pt2.x - chasm_rect_2d.position.x, chasm_rect_2d.end.x - pt2.x)
				var dy_c: float = minf(pt2.y - chasm_rect_2d.position.y, chasm_rect_2d.end.y - pt2.y)
				var edge_d: float = minf(dx_c, dy_c)
				if edge_d > -20.0:
					h_m -= smoothstep(-20.0, 65.0, edge_d) * 5.8
					road_weight = 0.0

			row_p.append(pos_2d_to_3d(pt2, h_m))
			row_c.append(Color(road_weight, 0.35 * (1.0 - road_weight), 0.0, 1.0))
		grid_p.append(row_p)
		grid_c.append(row_c)

	var chunks_x: int = 4
	var chunks_z: int = 2
	var step_x: int = nx / chunks_x
	var step_z: int = nz / chunks_z
	var first_mi: MeshInstance3D = null

	for cz: int in range(chunks_z):
		for cx: int in range(chunks_x):
			var st_c: SurfaceTool = SurfaceTool.new()
			st_c.begin(Mesh.PRIMITIVE_TRIANGLES)
			var z0: int = cz * step_z
			var z1: int = nz if cz == chunks_z - 1 else (cz + 1) * step_z
			var x0: int = cx * step_x
			var x1: int = nx if cx == chunks_x - 1 else (cx + 1) * step_x
			for iz: int in range(z0, z1):
				for ix: int in range(x0, x1):
					var p00: Vector3 = grid_p[iz][ix]
					var p10: Vector3 = grid_p[iz][ix + 1]
					var p01: Vector3 = grid_p[iz + 1][ix]
					var p11: Vector3 = grid_p[iz + 1][ix + 1]
					var c00: Color = grid_c[iz][ix]
					var c10: Color = grid_c[iz][ix + 1]
					var c01: Color = grid_c[iz + 1][ix]
					var c11: Color = grid_c[iz + 1][ix + 1]
					var n: Vector3 = (p01 - p00).cross(p10 - p00).normalized()
					if n.y < 0.0:
						n = -n
					ProceduralMeshLib3D.emit_oriented_tri(st_c, p00, p10, p11, Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, n, n, n, c00, c10, c11)
					ProceduralMeshLib3D.emit_oriented_tri(st_c, p00, p11, p01, Vector2.ZERO, Vector2.ONE, Vector2.DOWN, n, n, n, c00, c11, c01)
			var mi_c: MeshInstance3D = MeshInstance3D.new()
			mi_c.name = "TerrainBluestoneChunk_%d_%d" % [cx, cz]
			mi_c.mesh = st_c.commit()
			mi_c.material_override = terrain_mat
			zone_env_root.add_child(mi_c)
			if first_mi == null:
				first_mi = mi_c
	return first_mi


func _spawn_water_plane_3d(node_name: String, rect_2d: Rect2, water_y: float, deep_col: Color, shallow_col: Color) -> MeshInstance3D:
	var sh: Shader = load("res://src/presentation/shaders_3d/ink_water_3d.gdshader") as Shader
	var wmat: ShaderMaterial = ShaderMaterial.new()
	wmat.shader = sh
	wmat.set_shader_parameter("deep_col", deep_col)
	wmat.set_shader_parameter("shallow_col", shallow_col)
	water_mat = wmat

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx: int = 28
	var nz: int = 12
	for iz: int in range(nz):
		var tz0: float = float(iz) / float(nz)
		var tz1: float = float(iz + 1) / float(nz)
		var py0: float = rect_2d.position.y + tz0 * rect_2d.size.y
		var py1: float = rect_2d.position.y + tz1 * rect_2d.size.y
		var foam0: float = 1.0 - smoothstep(0.0, 0.22, minf(tz0, 1.0 - tz0))
		var foam1: float = 1.0 - smoothstep(0.0, 0.22, minf(tz1, 1.0 - tz1))
		for ix: int in range(nx):
			var tx0: float = float(ix) / float(nx)
			var tx1: float = float(ix + 1) / float(nx)
			var px0: float = rect_2d.position.x + tx0 * rect_2d.size.x
			var px1: float = rect_2d.position.x + tx1 * rect_2d.size.x
			var p00: Vector3 = pos_2d_to_3d(Vector2(px0, py0), water_y)
			var p10: Vector3 = pos_2d_to_3d(Vector2(px1, py0), water_y)
			var p01: Vector3 = pos_2d_to_3d(Vector2(px0, py1), water_y)
			var p11: Vector3 = pos_2d_to_3d(Vector2(px1, py1), water_y)
			var c0: Color = Color(foam0, 0.0, 0.0, 1.0)
			var c1: Color = Color(foam1, 0.0, 0.0, 1.0)
			ProceduralMeshLib3D.emit_oriented_tri(st, p00, p10, p11, Vector2(tx0, tz0), Vector2(tx1, tz0), Vector2(tx1, tz1), Vector3.UP, Vector3.UP, Vector3.UP, c0, c0, c1)
			ProceduralMeshLib3D.emit_oriented_tri(st, p00, p11, p01, Vector2(tx0, tz0), Vector2(tx1, tz1), Vector2(tx0, tz1), Vector3.UP, Vector3.UP, Vector3.UP, c0, c1, c1)

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = wmat
	zone_env_root.add_child(mi)
	return mi


func _build_tingyu_town_3d() -> void:
	# 1. Organic wet bluestone roads + Yaolu diamond plaza + SE alley + south canal depression (aligned 1:1 with QinglanWorld!)
	var roads: Array[Array] = [
		[Vector2(-80.0, 825.0), Vector2(960.0, 815.0), 112.0],
		[Vector2(960.0, 815.0), Vector2(1336.0, 915.0), 96.0],
		[Vector2(1336.0, 915.0), Vector2(2040.0, 665.0), 112.0],
		[Vector2(2040.0, 665.0), Vector2(2460.0, 595.0), 115.0],
		[Vector2(520.0, 680.0), Vector2(920.0, 800.0), 125.0],
		[Vector2(1050.0, 610.0), Vector2(1620.0, 610.0), 165.0],
		[Vector2(1145.0, 708.0), Vector2(1590.0, 622.0), 192.0],
		[Vector2(220.0, 1020.0), Vector2(980.0, 1085.0), 105.0],
		[Vector2(1340.0, 955.0), Vector2(1890.0, 1110.0), 86.0],
	]
	_build_organic_terrain_mesh(
		roads,
		1208.0,
		Rect2(),
		Color(0.38, 0.41, 0.40, 1.0),
		Color(0.24, 0.27, 0.28, 1.0),
		Color(0.20, 0.31, 0.25, 1.0),
		0.78
	)

	# 2. South Jiangnan Canal Water (y >= 1208) + Carved Stone Embankment + Arch Bridge + Wupeng Boats!
	_spawn_water_plane_3d("TingyuCanalWater3D", Rect2(-120.0, 1205.0, 2640.0, 320.0), -0.42, Color(0.09, 0.20, 0.24), Color(0.18, 0.35, 0.37))
	ProceduralMeshLib3D.spawn_courtyard_wall(zone_env_root, "CanalEmbankmentWest", pos_2d_to_3d(Vector2(-80.0, 1205.0), -0.45), pos_2d_to_3d(Vector2(980.0, 1265.0), -0.45), 0.65)
	ProceduralMeshLib3D.spawn_courtyard_wall(zone_env_root, "CanalEmbankmentEast", pos_2d_to_3d(Vector2(1340.0, 1225.0), -0.45), pos_2d_to_3d(Vector2(2460.0, 1265.0), -0.45), 0.65)
	ProceduralMeshLib3D.spawn_stone_arch_bridge(zone_env_root, "TingyuStoneArchBridge", pos_2d_to_3d(Vector2(1165.0, 1265.0), -0.35), 5.6, 2.8, 0.08)
	ProceduralMeshLib3D.spawn_wupeng_boat(zone_env_root, "WupengBoatWest", pos_2d_to_3d(Vector2(436.0, 1335.0), -0.42), 0.14)
	ProceduralMeshLib3D.spawn_wupeng_boat(zone_env_root, "WupengBoatEast", pos_2d_to_3d(Vector2(1618.0, 1335.0), -0.42), -0.14)

	# 3. North & South 粉墙黛瓦 Jiangnan Folk Residences (2.8x~3.4x Character Height, exact collision positions!)
	ProceduralMeshLib3D.spawn_jiangnan_house(zone_env_root, "FolkHouse_NW1", pos_2d_to_3d(Vector2(204.0, 505.0)), 4.6, 3.4, 2.95, 0.18)
	ProceduralMeshLib3D.spawn_jiangnan_house(zone_env_root, "FolkHouse_NW2", pos_2d_to_3d(Vector2(436.0, 485.0)), 4.9, 3.5, 3.05, 0.14)
	ProceduralMeshLib3D.spawn_jiangnan_house(zone_env_root, "FolkHouse_WestMid", pos_2d_to_3d(Vector2(226.0, 678.0)), 4.4, 3.2, 2.85, 0.08)

	var sw_h1: Dictionary = ProceduralMeshLib3D.spawn_jiangnan_house(zone_env_root, "FolkHouse_SW1", pos_2d_to_3d(Vector2(258.0, 1138.0)), 4.6, 3.3, 2.85, -0.08, true)
	roof_occluders.append({"rect_2d": Rect2(110.0, 945.0, 300.0, 185.0), "mat": sw_h1["roof_mat"], "cur_alpha": 1.0})
	var sw_h2: Dictionary = ProceduralMeshLib3D.spawn_jiangnan_house(zone_env_root, "FolkHouse_SW2", pos_2d_to_3d(Vector2(616.0, 1182.0)), 4.8, 3.4, 2.90, -0.10, true)
	roof_occluders.append({"rect_2d": Rect2(465.0, 990.0, 305.0, 185.0), "mat": sw_h2["roof_mat"], "cur_alpha": 1.0})
	var sw_h3: Dictionary = ProceduralMeshLib3D.spawn_jiangnan_house(zone_env_root, "FolkHouse_SW3", pos_2d_to_3d(Vector2(958.0, 1228.0)), 4.6, 3.3, 2.85, -0.12, true)
	roof_occluders.append({"rect_2d": Rect2(810.0, 1035.0, 295.0, 185.0), "mat": sw_h3["roof_mat"], "cur_alpha": 1.0})
	var se_h: Dictionary = ProceduralMeshLib3D.spawn_jiangnan_house(zone_env_root, "FolkHouse_SE", pos_2d_to_3d(Vector2(1892.0, 1165.0)), 4.8, 3.4, 2.90, -0.22, true)
	roof_occluders.append({"rect_2d": Rect2(1740.0, 975.0, 305.0, 185.0), "mat": se_h["roof_mat"], "cur_alpha": 1.0})

	# 4. Town Entry Paifang Archway & Thatched Tea Pavilion
	ProceduralMeshLib3D.spawn_paifang_archway(zone_env_root, "TingyuEntryPaifang", pos_2d_to_3d(Vector2(218.0, 865.0)), 1.52)
	ProceduralMeshLib3D.spawn_thatched_pavilion(zone_env_root, "TeaPavilion3D", pos_2d_to_3d(Vector2(576.0, 622.0)), 3.7, 3.1, 2.35, 0.16)

	# 5. Ancient Camphor Occluder Tree at (835, 595) + East Camphor Tree at (1818, 560)
	var camphor_d: Dictionary = ProceduralMeshLib3D.spawn_ancient_camphor_tree(zone_env_root, "AncientCamphorTree3D", pos_2d_to_3d(Vector2(835.0, 595.0)), true)
	roof_occluders.append({"rect_2d": Rect2(745.0, 475.0, 185.0, 118.0), "mat": camphor_d["roof_mat"], "cur_alpha": 1.0})
	ProceduralMeshLib3D.spawn_ancient_camphor_tree(zone_env_root, "EastCamphorTree3D", pos_2d_to_3d(Vector2(1818.0, 548.0)), false)

	# 6. Enclosed 济世药庐 Courtyard Compound (1:1 aligned with wall obstacle segments & gatehouse opening!)
	ProceduralMeshLib3D.spawn_jiangnan_house(zone_env_root, "YaoluMainHall3D", pos_2d_to_3d(Vector2(1245.0, 485.0)), 6.2, 4.0, 3.35, 0.42)
	ProceduralMeshLib3D.spawn_courtyard_wall(zone_env_root, "YaoluWallNW", pos_2d_to_3d(Vector2(916.0, 620.0)), pos_2d_to_3d(Vector2(1118.0, 518.0)), 2.02)
	ProceduralMeshLib3D.spawn_courtyard_wall(zone_env_root, "YaoluWallSW1", pos_2d_to_3d(Vector2(916.0, 620.0)), pos_2d_to_3d(Vector2(1078.0, 701.0)), 2.02)
	var gate_n: Node3D = ProceduralMeshLib3D.spawn_paifang_archway(zone_env_root, "YaoluTimberGatehouse", pos_2d_to_3d(Vector2(1136.0, 730.0)), -0.46)
	gate_n.scale = Vector3(0.56, 0.82, 0.75)
	ProceduralMeshLib3D.spawn_courtyard_wall(zone_env_root, "YaoluWallSW2", pos_2d_to_3d(Vector2(1194.0, 759.0)), pos_2d_to_3d(Vector2(1336.0, 822.0)), 2.02)
	ProceduralMeshLib3D.spawn_courtyard_wall(zone_env_root, "YaoluWallSE", pos_2d_to_3d(Vector2(1336.0, 822.0)), pos_2d_to_3d(Vector2(1742.0, 607.0)), 2.02)
	ProceduralMeshLib3D.spawn_courtyard_wall(zone_env_root, "YaoluWallNE", pos_2d_to_3d(Vector2(1742.0, 607.0)), pos_2d_to_3d(Vector2(1532.0, 500.0)), 2.02)
	ProceduralMeshLib3D.spawn_thatched_pavilion(zone_env_root, "YaoluAlchemyPavilion", pos_2d_to_3d(Vector2(1508.0, 560.0)), 3.4, 2.8, 2.40, 0.42)
	ProceduralMeshLib3D.spawn_bronze_cauldron(zone_env_root, "YaoluBronzeCauldron3D", pos_2d_to_3d(Vector2(1405.0, 618.0)))

	# 7. Town Spirit Stele (1896, 756) + Lush Bamboo Groves & Rocks
	ProceduralMeshLib3D.spawn_spirit_stele(zone_env_root, "SteleTingyuGate3D", pos_2d_to_3d(Vector2(1896.0, 756.0)))
	var bpts: Array[Vector2] = [
		Vector2(128.0, 545.0), Vector2(88.0, 1165.0), Vector2(935.0, 365.0), Vector2(1695.0, 420.0),
		Vector2(2152.0, 865.0), Vector2(2148.0, 1165.0), Vector2(1465.0, 1085.0), Vector2(765.0, 520.0),
	]
	for b_idx: int in range(bpts.size()):
		ProceduralMeshLib3D.spawn_bamboo_cluster(zone_env_root, "TownBamboo_%d" % b_idx, pos_2d_to_3d(bpts[b_idx]), 100 + b_idx, 6)
	ProceduralMeshLib3D.spawn_cliff_rock_cluster(zone_env_root, "TownGardenRock1", pos_2d_to_3d(Vector2(1212.0, 1185.0)), Vector3(1.1, 0.9, 1.0), 401)
	ProceduralMeshLib3D.spawn_cliff_rock_cluster(zone_env_root, "TownGardenRock2", pos_2d_to_3d(Vector2(1768.0, 626.0)), Vector3(1.1, 1.0, 0.9), 402)


func _build_qinglan_pass_3d() -> void:
	var roads: Array[Array] = [
		[Vector2(40.0, 980.0), Vector2(905.0, 820.0), 108.0],
		[Vector2(1080.0, 760.0), Vector2(1315.0, 680.0), 96.0],
		[Vector2(1490.0, 624.0), Vector2(2220.0, 635.0), 112.0],
		[Vector2(1315.0, 740.0), Vector2(1385.0, 905.0), 78.0],
	]
	_build_organic_terrain_mesh(
		roads,
		1550.0,
		Rect2(1320.0, 965.0, 1080.0, 440.0),
		Color(0.32, 0.38, 0.39, 1.0),
		Color(0.19, 0.24, 0.26, 1.0),
		Color(0.17, 0.29, 0.23, 1.0),
		0.68
	)

	# Deep misty mountain ravine water
	_spawn_water_plane_3d("PassRavineWater3D", Rect2(1280.0, 940.0, 1140.0, 480.0), -3.2, Color(0.08, 0.18, 0.22), Color(0.24, 0.44, 0.46))

	# Mountain Timber Plank Bridges (1:1 aligned with QinglanWorld bridge crossings!)
	ProceduralMeshLib3D.spawn_plank_bridge(zone_env_root, "PassPlankBridgeWest", pos_2d_to_3d(Vector2(992.0, 790.0), 0.04), 4.4, 2.3, -0.32)
	ProceduralMeshLib3D.spawn_plank_bridge(zone_env_root, "PassPlankBridgeEast", pos_2d_to_3d(Vector2(1402.0, 652.0), 0.04), 4.2, 2.2, -0.30)

	# Dense Mountain Bamboo Sea (>= 12 clusters) + Ancient Camphor Tree at (520, 430)
	ProceduralMeshLib3D.spawn_ancient_camphor_tree(zone_env_root, "PassBeastCamphorTree3D", pos_2d_to_3d(Vector2(520.0, 430.0)), false)
	var bam_pts: Array[Vector2] = [
		Vector2(205.0, 815.0), Vector2(415.0, 785.0), Vector2(620.0, 560.0), Vector2(885.0, 605.0),
		Vector2(1060.0, 880.0), Vector2(1215.0, 930.0), Vector2(1515.0, 495.0), Vector2(2115.0, 485.0),
		Vector2(340.0, 1120.0), Vector2(740.0, 1080.0), Vector2(1140.0, 520.0), Vector2(1685.0, 455.0),
	]
	for i: int in range(bam_pts.size()):
		ProceduralMeshLib3D.spawn_bamboo_cluster(zone_env_root, "PassBambooSea_%d" % i, pos_2d_to_3d(bam_pts[i]), 200 + i, 8)

	# LoS Cliff Rock Blockers at exact obstacle positions (690, 716) & (1220, 536) + Distant Sword Peak & Vista Chest!
	ProceduralMeshLib3D.spawn_cliff_rock_cluster(zone_env_root, "PassLoSCliffRock1", pos_2d_to_3d(Vector2(690.0, 716.0)), Vector3(1.5, 2.2, 1.4), 501)
	ProceduralMeshLib3D.spawn_cliff_rock_cluster(zone_env_root, "PassLoSCliffRock2", pos_2d_to_3d(Vector2(1220.0, 536.0)), Vector3(1.5, 2.1, 1.4), 502)
	ProceduralMeshLib3D.spawn_cliff_rock_cluster(zone_env_root, "PassChasmCliff1", pos_2d_to_3d(Vector2(1255.0, 985.0)), Vector3(1.6, 1.8, 1.4), 503)
	ProceduralMeshLib3D.spawn_cliff_rock_cluster(zone_env_root, "PassChasmCliff2", pos_2d_to_3d(Vector2(1540.0, 925.0)), Vector3(1.7, 1.9, 1.4), 504)
	ProceduralMeshLib3D.spawn_cliff_rock_cluster(zone_env_root, "PassVistaSwordPeak", pos_2d_to_3d(Vector2(1785.0, 1145.0), -2.4), Vector3(2.8, 4.8, 2.2), 505)
	_spawn_treasure_chest_3d("PassDistantPeakChest3D", pos_2d_to_3d(Vector2(1776.0, 1088.0), 0.35))

	# Ruined Mountain Temple Compound & Temple Spirit Stele (1655, 605)
	var temple_d: Dictionary = ProceduralMeshLib3D.spawn_jiangnan_house(zone_env_root, "RuinedMountainTemple3D", pos_2d_to_3d(Vector2(1890.0, 475.0)), 6.4, 4.2, 3.45, -0.06, true)
	roof_occluders.append({"rect_2d": Rect2(1710.0, 310.0, 360.0, 165.0), "mat": temple_d["roof_mat"], "cur_alpha": 1.0})
	ProceduralMeshLib3D.spawn_courtyard_wall(zone_env_root, "TempleRuinedWall", pos_2d_to_3d(Vector2(1610.0, 485.0)), pos_2d_to_3d(Vector2(1695.0, 555.0)), 1.75)
	ProceduralMeshLib3D.spawn_spirit_stele(zone_env_root, "SteleTempleCourtyard3D", pos_2d_to_3d(Vector2(1655.0, 605.0)))


func _build_cangmu_cave_3d() -> void:
	var roads: Array[Array] = [
		[Vector2(80.0, 1085.0), Vector2(855.0, 1075.0), 115.0],
		[Vector2(855.0, 1075.0), Vector2(1285.0, 755.0), 118.0],
		[Vector2(1285.0, 755.0), Vector2(1720.0, 535.0), 125.0],
		[Vector2(1720.0, 535.0), Vector2(2240.0, 515.0), 175.0],
		[Vector2(490.0, 1075.0), Vector2(490.0, 725.0), 92.0],
		[Vector2(490.0, 725.0), Vector2(1275.0, 725.0), 95.0],
		[Vector2(985.0, 710.0), Vector2(985.0, 225.0), 215.0],
		[Vector2(860.0, 1135.0), Vector2(1380.0, 1165.0), 105.0],
	]
	_build_organic_terrain_mesh(
		roads,
		1550.0,
		Rect2(),
		Color(0.24, 0.29, 0.31, 1.0),
		Color(0.13, 0.17, 0.20, 1.0),
		Color(0.14, 0.24, 0.22, 1.0),
		0.48
	)

	# Miasma / Spirit Pool in south cavern (1120, 1155)
	_spawn_water_plane_3d("CaveSpiritPool3D", Rect2(960.0, 1095.0, 320.0, 145.0), -0.08, Color(0.18, 0.16, 0.28), Color(0.26, 0.46, 0.44))

	# Towering Gnarled Ancient Tree Roots (盘根古木 >= 4) & Carved Stone Staircases (古窟石阶)
	var root_pts: Array[Vector2] = [
		Vector2(242.0, 955.0), Vector2(716.0, 382.0), Vector2(1435.0, 488.0), Vector2(1965.0, 356.0), Vector2(2215.0, 685.0),
	]
	for r_i: int in range(root_pts.size()):
		ProceduralMeshLib3D.spawn_gnarled_cave_root(zone_env_root, "CaveGnarledRoot_%d" % r_i, pos_2d_to_3d(root_pts[r_i]), 600 + r_i)

	ProceduralMeshLib3D.spawn_stone_staircase(zone_env_root, "CaveMidStoneStairs", pos_2d_to_3d(Vector2(1078.0, 912.0)), 2.8, 3.2, 0.48, -0.62)
	ProceduralMeshLib3D.spawn_stone_staircase(zone_env_root, "CaveAltarStoneStairs", pos_2d_to_3d(Vector2(1485.0, 612.0)), 3.1, 3.6, 0.56, -0.52)

	# Wolf King Circular Stone Sovereign Altar at (2025, 545) + Spirit Steles + Stone Braziers + Stalagmites
	var st_altar: SurfaceTool = SurfaceTool.new()
	st_altar.begin(Mesh.PRIMITIVE_TRIANGLES)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(
		st_altar,
		Vector3(0.0, -0.1, 0.0),
		Vector3(0.0, 0.18, 0.0),
		5.2,
		4.85,
		24,
		ProceduralMeshLib3D.COL_CLIFF_SLATE.darkened(0.12),
		ProceduralMeshLib3D.COL_STONE_BASE.lightened(0.06)
	)
	var altar_mi: MeshInstance3D = MeshInstance3D.new()
	altar_mi.name = "WolfKingStoneAltar3D"
	altar_mi.position = pos_2d_to_3d(Vector2(2025.0, 545.0))
	altar_mi.mesh = st_altar.commit()
	altar_mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	zone_env_root.add_child(altar_mi)

	ProceduralMeshLib3D.spawn_spirit_stele(zone_env_root, "SteleCaveMid3D", pos_2d_to_3d(Vector2(1290.0, 725.0)))
	ProceduralMeshLib3D.spawn_spirit_stele(zone_env_root, "SteleWolfAltar3D", pos_2d_to_3d(Vector2(1650.0, 505.0)))

	for bz_pt: Vector2 in [Vector2(384.0, 995.0), Vector2(598.0, 952.0), Vector2(1832.0, 382.0)]:
		_spawn_stone_brazier_3d(pos_2d_to_3d(bz_pt))

	var rk_pts: Array[Vector2] = [
		Vector2(360.0, 860.0), Vector2(655.0, 895.0), Vector2(692.0, 616.0),
		Vector2(978.0, 155.0), Vector2(1322.0, 515.0), Vector2(1612.0, 336.0),
		Vector2(1562.0, 928.0), Vector2(2235.0, 355.0),
	]
	for rk_i: int in range(rk_pts.size()):
		ProceduralMeshLib3D.spawn_cliff_rock_cluster(zone_env_root, "CaveStalagmite_%d" % rk_i, pos_2d_to_3d(rk_pts[rk_i]), Vector3(1.35, 2.2, 1.35), 700 + rk_i)


func _spawn_stone_brazier_3d(pos_3d: Vector3) -> MeshInstance3D:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3.ZERO, Vector3(0.0, 0.85, 0.0), 0.36, 0.28, 8, ProceduralMeshLib3D.COL_CLIFF_SLATE, ProceduralMeshLib3D.COL_STONE_BASE)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.85, 0.0), Vector3(0.0, 1.18, 0.0), 0.28, 0.52, 8, ProceduralMeshLib3D.COL_STONE_BASE, ProceduralMeshLib3D.COL_BRONZE_DARK)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 1.16, 0.0), Vector3(0.0, 1.48, 0.0), 0.36, 0.06, 7, ProceduralMeshLib3D.COL_FIRE_EMBER, Color(0.95, 0.72, 0.32, 0.99), true)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.position = pos_3d
	mi.mesh = st.commit()
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	zone_env_root.add_child(mi)
	return mi


func _spawn_treasure_chest_3d(node_name: String, pos_3d: Vector3) -> MeshInstance3D:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ProceduralMeshLib3D.add_box_to_st(st, Vector3(0.0, 0.32, 0.0), Vector3(1.05, 0.64, 0.72), ProceduralMeshLib3D.COL_TIMBER_DARK)
	ProceduralMeshLib3D.add_box_to_st(st, Vector3(0.0, 0.68, 0.0), Vector3(1.10, 0.22, 0.76), ProceduralMeshLib3D.COL_BRONZE_DARK)
	ProceduralMeshLib3D.add_box_to_st(st, Vector3(0.0, 0.48, 0.37), Vector3(0.20, 0.24, 0.08), ProceduralMeshLib3D.COL_BRONZE_GOLD)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos_3d
	mi.mesh = st.commit()
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	zone_env_root.add_child(mi)
	return mi


func spawn_interactable_prop_3d(id_str: String, kind: String, pos_2d: Vector2) -> void:
	if zone_env_root == null or interactable_3d_map.has(id_str):
		return
	if kind == "stele" or kind == "alchemy" or kind == "water_barrier" or kind == "cliff_vista" or kind == "temple_clash" or kind == "boss_intro":
		return
	var p3: Vector3 = pos_2d_to_3d(pos_2d, 0.0)
	var root_n: Node3D = Node3D.new()
	root_n.name = "InteractProp3D_" + id_str
	root_n.position = p3
	zone_env_root.add_child(root_n)
	if _headless_mode:
		interactable_3d_map[id_str] = root_n
		return

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_mesh: bool = true

	if kind == "stall":
		# Woven straw mat + antique bronze sword fragment + celadon jars
		ProceduralMeshLib3D.add_box_to_st(st, Vector3(0.0, 0.03, 0.0), Vector3(2.2, 0.05, 1.5), Color(0.62, 0.53, 0.36))
		ProceduralMeshLib3D.add_box_to_st(st, Vector3(-0.45, 0.10, 0.12), Vector3(0.65, 0.08, 0.16), ProceduralMeshLib3D.COL_JADE_STELE)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.45, 0.05, -0.20), Vector3(0.45, 0.42, -0.20), 0.18, 0.12, 8, Color(0.32, 0.48, 0.46), Color(0.45, 0.62, 0.58))
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.15, 0.05, 0.25), Vector3(0.15, 0.32, 0.25), 0.14, 0.16, 8, ProceduralMeshLib3D.COL_BRONZE_DARK, ProceduralMeshLib3D.COL_JADE_STELE)
	elif kind == "shop":
		# Rosewood pharmacy counter & medicine cabinet
		ProceduralMeshLib3D.add_box_to_st(st, Vector3(0.0, 0.52, 0.0), Vector3(2.1, 1.04, 0.78), ProceduralMeshLib3D.COL_TIMBER_DARK)
		ProceduralMeshLib3D.add_box_to_st(st, Vector3(0.0, 1.06, 0.0), Vector3(2.24, 0.08, 0.88), ProceduralMeshLib3D.COL_TIMBER_WARM)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(-0.55, 1.10, 0.0), Vector3(-0.55, 1.44, 0.0), 0.15, 0.11, 8, Color(0.74, 0.72, 0.66), Color(0.82, 0.80, 0.74))
	elif kind == "burnt_pill_pickup" or kind == "alley_culprit":
		# Woven herb/slag basket in muted Song-Ming dark timber
		var bcol: Color = Color(0.32, 0.27, 0.24) if kind == "alley_culprit" else Color(0.48, 0.39, 0.26)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3.ZERO, Vector3(0.0, 0.62, 0.0), 0.34, 0.42, 9, Color(0.36, 0.29, 0.20), bcol)
	elif kind.begins_with("herb"):
		var hcol: Color = Color(0.28, 0.68, 0.50, 0.99)
		if kind == "herb_fire":
			hcol = Color(0.82, 0.36, 0.22, 0.99)
		elif kind == "herb_corrupt":
			hcol = Color(0.58, 0.34, 0.72, 0.99)
		for hi: int in range(5):
			var ha: float = float(hi) * TAU / 5.0
			var tip: Vector3 = Vector3(cos(ha) * 0.42, 0.52 + float(hi % 2) * 0.14, sin(ha) * 0.42)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.02, 0.0), tip, 0.10, 0.02, 5, hcol.darkened(0.28), hcol, true)
	elif kind == "chest_poxue":
		has_mesh = false
		var ch_mi: MeshInstance3D = _spawn_treasure_chest_3d("ChestPoxueMesh", Vector3.ZERO)
		ch_mi.reparent(root_n, false)
	elif kind == "remains":
		# Meditating ancient stone tablet & weathered sword relic
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3.ZERO, Vector3(0.0, 0.85, -0.1), 0.46, 0.24, 7, ProceduralMeshLib3D.COL_CLIFF_SLATE, ProceduralMeshLib3D.COL_STONE_BASE)
		ProceduralMeshLib3D.add_box_to_st(st, Vector3(0.32, 0.48, 0.15), Vector3(0.08, 0.96, 0.04), ProceduralMeshLib3D.COL_JADE_STELE)
	elif kind == "fire_barrier":
		# Dense thorny miasma vine wall across corridor (640, 1085)
		for vi: int in range(7):
			var vx: float = -1.35 + float(vi) * 0.45
			var vz: float = sin(float(vi) * 1.7) * 0.35
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(vx, 0.0, vz), Vector3(vx * 0.82, 2.25, -vz), 0.22, 0.06, 6, Color(0.24, 0.14, 0.26), Color(0.38, 0.52, 0.28))
	elif kind == "shortcut_gate":
		# Ancient carved stone archway + central stone door slab
		ProceduralMeshLib3D.add_box_to_st(st, Vector3(-1.15, 1.35, 0.0), Vector3(0.55, 2.70, 0.65), ProceduralMeshLib3D.COL_CLIFF_SLATE)
		ProceduralMeshLib3D.add_box_to_st(st, Vector3(1.15, 1.35, 0.0), Vector3(0.55, 2.70, 0.65), ProceduralMeshLib3D.COL_CLIFF_SLATE)
		ProceduralMeshLib3D.add_box_to_st(st, Vector3(0.0, 2.55, 0.0), Vector3(2.95, 0.48, 0.72), ProceduralMeshLib3D.COL_STONE_BASE)
		var slab_st: SurfaceTool = SurfaceTool.new()
		slab_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		ProceduralMeshLib3D.add_box_to_st(slab_st, Vector3(0.0, 1.18, 0.0), Vector3(1.75, 2.36, 0.34), ProceduralMeshLib3D.COL_STONE_BASE.darkened(0.15))
		var slab_mi: MeshInstance3D = MeshInstance3D.new()
		slab_mi.name = "GateDoorSlab"
		slab_mi.mesh = slab_st.commit()
		slab_mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
		root_n.add_child(slab_mi)
	elif kind == "beast_rescue":
		has_mesh = false
		var beast_a: ProceduralActor3D = ProceduralActor3D.new()
		root_n.add_child(beast_a)
		beast_a.setup_character_3d("pet_fire_fox", 0.92)
		beast_a.step_pose_3d(Vector2(0.8, 0.6), "down", 0.5, 0.0, 1, 0.0, 1.0, 0.0)
	else:
		has_mesh = false

	if has_mesh and not _headless_mode:
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
		root_n.add_child(mi)

	interactable_3d_map[id_str] = root_n


func remove_interactable_prop_3d(id_str: String) -> void:
	if interactable_3d_map.has(id_str):
		var n: Node3D = interactable_3d_map[id_str] as Node3D
		if is_instance_valid(n):
			n.queue_free()
		interactable_3d_map.erase(id_str)


func set_shortcut_gate_open_3d(opened: bool) -> void:
	if interactable_3d_map.has("shortcut_gate"):
		var n: Node3D = interactable_3d_map["shortcut_gate"] as Node3D
		if is_instance_valid(n):
			var slab: Node = n.get_node_or_null("GateDoorSlab")
			if slab is Node3D:
				(slab as Node3D).visible = not opened


func set_cave_pool_cleansed_3d(cleansed: bool) -> void:
	if water_mat != null and _cur_zone_id == "cangmu_cave":
		water_mat.set_shader_parameter("deep_col", Color(0.10, 0.26, 0.30) if cleansed else Color(0.18, 0.16, 0.28))
		water_mat.set_shader_parameter("shallow_col", Color(0.28, 0.58, 0.54) if cleansed else Color(0.26, 0.46, 0.44))



func ensure_actor_3d(actor_2d: Node2D, scale_mult: float = 1.0) -> ProceduralActor3D:
	_init_3d_viewport()
	var iid: int = actor_2d.get_instance_id()
	var sp_id: String = str(actor_2d.get("sprite_id"))
	var ac_id: String = str(actor_2d.get("actor_id"))
	if actor_3d_map.has(iid):
		var existing: ProceduralActor3D = actor_3d_map[iid] as ProceduralActor3D
		if is_instance_valid(existing) and existing.sprite_id == sp_id:
			return existing
		if is_instance_valid(existing):
			existing.queue_free()

	var node3d: ProceduralActor3D = ProceduralActor3D.new()
	node3d.name = "Actor3D_" + ac_id
	actors_root_3d.add_child(node3d)
	node3d.setup_character_3d(sp_id, scale_mult)
	actor_3d_map[iid] = node3d
	return node3d


func sync_actor_state_3d(
	actor_2d: Node2D,
	combat_delta: float,
	combo_stage: int,
	hit_flash_ratio: float,
	alpha_val: float,
	orbit_swords: int = 0
) -> void:
	var iid: int = actor_2d.get_instance_id()
	if not actor_3d_map.has(iid):
		if not actor_2d.visible:
			return
		ensure_actor_3d(actor_2d, 1.0)
	var a3: ProceduralActor3D = actor_3d_map[iid] as ProceduralActor3D
	if not is_instance_valid(a3):
		return
	a3.visible = actor_2d.visible and alpha_val > 0.02
	if not a3.visible:
		return
	a3.position = pos_2d_to_3d(actor_2d.position, 0.0)
	a3.set_orbit_sword_count(orbit_swords)
	var fdir_v: Variant = actor_2d.get("facing_dir")
	var fdir: Vector2 = (fdir_v as Vector2) if (fdir_v is Vector2) else Vector2(1.0, 0.5)
	var astate: String = str(actor_2d.get("_anim_state"))
	var atimer: float = float(actor_2d.get("_anim_timer"))
	var occ_a: float = float(actor_2d.get("occlusion_silhouette_alpha"))
	a3.step_pose_3d(
		fdir,
		astate,
		atimer,
		combat_delta,
		combo_stage,
		hit_flash_ratio,
		alpha_val,
		occ_a
	)


func get_actor_socket_2d(actor_2d: Node2D, slot: String) -> Vector2:
	var fdir_v: Variant = actor_2d.get("facing_dir")
	var fdir: Vector2 = (fdir_v as Vector2) if (fdir_v is Vector2) else Vector2(1.0, 0.35)
	var sign_x: float = 1.0 if fdir.x >= 0.0 else -1.0
	var sp_v: Variant = actor_2d.get("_sprite")
	if sp_v is Sprite2D:
		sign_x = -1.0 if (sp_v as Sprite2D).flip_h else 1.0
	if slot == "weapon":
		return actor_2d.position + Vector2(sign_x * 36.0, -46.0)
	if slot == "mouth":
		return actor_2d.position + Vector2(sign_x * 28.0, -52.0)
	return actor_2d.position + Vector2(0.0, -48.0)


func spawn_slash_arc_3d(origin_2d: Vector2, dir_2d: Vector2, stage_idx: int, element: String = "metal") -> void:
	total_slashes_spawned += 1
	if vfx_root_3d == null or _headless_mode:
		return
	var core_c: Color = Color(0.78, 0.84, 0.80, 1.0)
	var edge_c: Color = Color(0.28, 0.64, 0.62, 1.0)
	if element == "fire":
		core_c = Color(0.90, 0.78, 0.48, 1.0)
		edge_c = Color(0.84, 0.40, 0.24, 1.0)
	elif element == "wood":
		core_c = Color(0.68, 0.84, 0.68, 1.0)
		edge_c = Color(0.24, 0.58, 0.42, 1.0)
	elif element == "water":
		core_c = Color(0.68, 0.80, 0.85, 1.0)
		edge_c = Color(0.22, 0.48, 0.68, 1.0)
	elif element == "earth" or element == "gold_assist":
		core_c = Color(0.84, 0.76, 0.52, 1.0)
		edge_c = Color(0.68, 0.50, 0.24, 1.0)

	var radius: float = 2.35 if stage_idx == 1 else (2.75 if stage_idx == 2 else 3.25)
	var sweep: float = 2.45 if stage_idx == 1 else (2.95 if stage_idx == 2 else 1.65)
	var roll_tilt: float = -0.44 if stage_idx == 1 else (0.38 if stage_idx == 2 else 0.0)

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = ProceduralMeshLib3D.build_sword_slash_arc_mesh(radius, 1.12, sweep)
	var smat: ShaderMaterial = ProceduralMeshLib3D.make_slash_material(core_c, edge_c)
	mi.material_override = smat
	mi.position = pos_2d_to_3d(origin_2d, 1.05)
	var yaw: float = atan2(dir_2d.x, dir_2d.y)
	mi.rotation = Vector3(0.0, yaw, roll_tilt)
	if stage_idx == 2:
		mi.scale.x = -1.0
	vfx_root_3d.add_child(mi)
	active_slashes.append({
		"node": mi,
		"mat": smat,
		"age": 0.0,
		"dur": 0.30 if stage_idx == 1 else 0.42,
		"vel_3d": Vector3(dir_2d.x, 0.0, dir_2d.y / SIN_PITCH).normalized() * (4.5 if stage_idx == 3 else 0.6),
	})


func spawn_dash_afterimage_3d(pos_2d: Vector2, facing_2d: Vector2, sprite_id: String = "gu_changqing") -> void:
	total_afterimages_spawned += 1
	if vfx_root_3d == null or _headless_mode:
		return
	var ghost: ProceduralActor3D = ProceduralActor3D.new()
	vfx_root_3d.add_child(ghost)
	ghost.setup_character_3d(sprite_id, 1.0)
	ghost.position = pos_2d_to_3d(pos_2d, 0.0)
	ghost.step_pose_3d(facing_2d, "dash", 0.1, 0.0, 1, 0.0, 1.0, 0.0)

	var gmat: StandardMaterial3D = StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.albedo_color = Color(0.36, 0.72, 0.70, 0.42)
	if ghost.body_mesh_inst != null:
		ghost.body_mesh_inst.material_override = gmat
		ghost.body_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch_n: Node in ghost.find_children("*", "MeshInstance3D", true, false):
		var mi_c: MeshInstance3D = ch_n as MeshInstance3D
		mi_c.material_override = gmat
		mi_c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	active_afterimages.append({
		"node": ghost,
		"mat": gmat,
		"age": 0.0,
		"dur": 0.32,
	})


func spawn_companion_assist_3d(companion_id: String, start_2d: Vector2, impact_2d: Vector2) -> void:
	total_assists_spawned += 1
	if vfx_root_3d == null or _headless_mode:
		return
	var comp: ProceduralActor3D = ProceduralActor3D.new()
	vfx_root_3d.add_child(comp)
	comp.setup_character_3d(companion_id, 1.04)
	var dir: Vector2 = (impact_2d - start_2d).normalized()
	if dir.length_squared() < 0.01:
		dir = Vector2(1.0, 0.4).normalized()

	var is_pei: bool = (companion_id == "pei_zhao")
	var start_h: float = 3.4 if is_pei else 0.6
	comp.position = pos_2d_to_3d(impact_2d if not is_pei else start_2d.lerp(impact_2d, 0.35), start_h)
	comp.step_pose_3d(dir, "attack_2" if is_pei else "cast_release", 0.12, 0.0, 2, 0.25, 0.95, 0.0)

	# Expanding 3D ground shockwave / lotus ring
	var ring_mi: MeshInstance3D = MeshInstance3D.new()
	var tm: TorusMesh = TorusMesh.new()
	tm.inner_radius = 1.45
	tm.outer_radius = 1.85
	ring_mi.mesh = tm
	var rmat: StandardMaterial3D = StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(0.76, 0.58, 0.26) if is_pei else Color(0.28, 0.68, 0.52)
	ring_mi.material_override = rmat
	ring_mi.position = pos_2d_to_3d(impact_2d, 0.06)
	vfx_root_3d.add_child(ring_mi)
	active_rings.append({"node": ring_mi, "age": 0.0, "dur": 0.62})

	if is_pei:
		spawn_slash_arc_3d(impact_2d, dir, 2, "gold_assist")
	else:
		spawn_slash_arc_3d(impact_2d, dir, 2, "wood")

	active_assists.append({
		"node": comp,
		"is_pei": is_pei,
		"impact_3d": pos_2d_to_3d(impact_2d, 0.0),
		"facing": dir,
		"age": 0.0,
		"dur": 0.92,
	})


func spawn_flying_sword_3d(from_2d: Vector2, to_2d: Vector2, element: String = "metal") -> void:
	if vfx_root_3d == null or _headless_mode:
		return
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col: Color = ProceduralActor3D.COL_BLADE_JADE
	if element == "fire":
		col = Color(0.80, 0.42, 0.24, 0.98)
	elif element == "wood":
		col = Color(0.32, 0.68, 0.48, 0.98)
	ProceduralMeshLib3D.add_box_to_st(st, Vector3(0.0, 0.0, 0.0), Vector3(0.055, 0.025, 1.05), col)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(col.r, col.g, col.b, 1.0)
	mi.material_override = mat
	var p0: Vector3 = pos_2d_to_3d(from_2d, 1.15)
	var p1: Vector3 = pos_2d_to_3d(to_2d, 0.95)
	mi.position = p0
	vfx_root_3d.add_child(mi)
	if (p1 - p0).length_squared() > 0.001:
		mi.look_at_from_position(p0, p1, Vector3.UP)
	active_projectiles.append({
		"node": mi,
		"p0": p0,
		"p1": p1,
		"age": 0.0,
		"dur": 0.22,
	})


func step_stage_3d(combat_delta: float, ui_delta: float, lead_pos_2d: Vector2, lead_alive: bool, tactical_paused: bool) -> void:
	if weather_particles_3d != null:
		weather_particles_3d.speed_scale = 0.0 if tactical_paused else 1.0
	if leaf_particles_3d != null:
		leaf_particles_3d.speed_scale = 0.0 if tactical_paused else 1.0

	if combat_delta > 0.0:
		_anim_clock += combat_delta
		if terrain_mat != null:
			terrain_mat.set_shader_parameter("anim_time", _anim_clock)
		if water_mat != null:
			water_mat.set_shader_parameter("anim_time", _anim_clock)

	# Sync OmniLight3D enabled/flicker with PointLight2D (ensures T4-W4-02 lit vs unlit ROI matches physically!)
	for ld: Dictionary in synced_omni_lights:
		var pl2d: PointLight2D = ld.get("pl2d", null) as PointLight2D
		var omni: OmniLight3D = ld.get("omni", null) as OmniLight3D
		if is_instance_valid(pl2d) and is_instance_valid(omni):
			omni.visible = pl2d.enabled and pl2d.visible
			var orig_e: float = maxf(0.1, float(ld.get("orig_pl_energy", 1.0)))
			omni.light_energy = float(ld.get("base_energy", 2.0)) * (pl2d.energy / orig_e)

	# Smooth 55% roof/canopy cutaway when alive lead actor steps behind southern building/tree footprint
	for occ: Dictionary in roof_occluders:
		var r2: Rect2 = occ["rect_2d"] as Rect2
		var target_a: float = 0.52 if (lead_alive and r2.has_point(lead_pos_2d)) else 1.0
		var cur_a: float = lerpf(float(occ["cur_alpha"]), target_a, minf(1.0, ui_delta * 10.0))
		occ["cur_alpha"] = cur_a
		var rmat: ShaderMaterial = occ["mat"] as ShaderMaterial
		if rmat != null:
			rmat.set_shader_parameter("roof_alpha", cur_a)

	if combat_delta <= 0.0:
		return

	# Step transient 3D slashes, projectiles, afterimages, and Q/E companion assists
	var i: int = active_slashes.size() - 1
	while i >= 0:
		var sd: Dictionary = active_slashes[i]
		var snode: MeshInstance3D = sd["node"] as MeshInstance3D
		var age: float = float(sd["age"]) + combat_delta
		var dur: float = float(sd["dur"])
		sd["age"] = age
		if not is_instance_valid(snode) or age >= dur:
			if is_instance_valid(snode):
				snode.queue_free()
			active_slashes.remove_at(i)
		else:
			var prog: float = age / dur
			snode.position += (sd["vel_3d"] as Vector3) * combat_delta
			var sm: ShaderMaterial = sd["mat"] as ShaderMaterial
			sm.set_shader_parameter("progress", prog)
		i -= 1

	i = active_projectiles.size() - 1
	while i >= 0:
		var pd: Dictionary = active_projectiles[i]
		var pnode: MeshInstance3D = pd["node"] as MeshInstance3D
		var age_p: float = float(pd["age"]) + combat_delta
		var dur_p: float = float(pd["dur"])
		pd["age"] = age_p
		if not is_instance_valid(pnode) or age_p >= dur_p:
			if is_instance_valid(pnode):
				pnode.queue_free()
			active_projectiles.remove_at(i)
		else:
			pnode.position = (pd["p0"] as Vector3).lerp(pd["p1"] as Vector3, clampf(age_p / dur_p, 0.0, 1.0))
		i -= 1

	i = active_afterimages.size() - 1
	while i >= 0:
		var ad: Dictionary = active_afterimages[i]
		var gnode: ProceduralActor3D = ad["node"] as ProceduralActor3D
		var age_a: float = float(ad["age"]) + combat_delta
		var dur_a: float = float(ad["dur"])
		ad["age"] = age_a
		if not is_instance_valid(gnode) or age_a >= dur_a:
			if is_instance_valid(gnode):
				gnode.queue_free()
			active_afterimages.remove_at(i)
		else:
			var fade: float = (1.0 - age_a / dur_a) * 0.42
			var gmat_u: StandardMaterial3D = ad.get("mat", null) as StandardMaterial3D
			if gmat_u != null:
				gmat_u.albedo_color.a = fade
		i -= 1

	i = active_assists.size() - 1
	while i >= 0:
		var cd: Dictionary = active_assists[i]
		var cnode: ProceduralActor3D = cd["node"] as ProceduralActor3D
		var age_c: float = float(cd["age"]) + combat_delta
		var dur_c: float = float(cd["dur"])
		cd["age"] = age_c
		if not is_instance_valid(cnode) or age_c >= dur_c:
			if is_instance_valid(cnode):
				cnode.queue_free()
			active_assists.remove_at(i)
		else:
			var t_norm: float = age_c / dur_c
			var imp: Vector3 = cd["impact_3d"] as Vector3
			if bool(cd["is_pei"]):
				var drop_t: float = clampf(age_c / 0.16, 0.0, 1.0)
				cnode.position = Vector3(imp.x, lerpf(3.2, 0.0, drop_t * drop_t), imp.z)
			else:
				cnode.position = Vector3(imp.x, lerpf(0.45, 0.0, clampf(age_c / 0.18, 0.0, 1.0)), imp.z)
			var alpha_c: float = 1.0 - smoothstep(0.68, 1.0, t_norm)
			cnode.step_pose_3d(cd["facing"] as Vector2, "attack_2" if bool(cd["is_pei"]) else "cast_release", age_c, combat_delta, 2, maxf(0.0, 0.35 - age_c), alpha_c, 0.0)
		i -= 1

	i = active_rings.size() - 1
	while i >= 0:
		var rd: Dictionary = active_rings[i]
		var rnode: MeshInstance3D = rd["node"] as MeshInstance3D
		var age_r: float = float(rd["age"]) + combat_delta
		var dur_r: float = float(rd["dur"])
		rd["age"] = age_r
		if not is_instance_valid(rnode) or age_r >= dur_r:
			if is_instance_valid(rnode):
				rnode.queue_free()
			active_rings.remove_at(i)
		else:
			var sc: float = lerpf(0.35, 1.45, age_r / dur_r)
			rnode.scale = Vector3(sc, 0.25 * (1.0 - age_r / dur_r), sc)
		i -= 1
