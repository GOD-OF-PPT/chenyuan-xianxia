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
const TripoWorldLoaderMod = preload("res://src/presentation/world3d/actors/tripo_world_asset_loader_3d.gd")
const PaintedBackdropMod = preload("res://src/presentation/world3d/painted/painted_backdrop_3d.gd")
const WeaponTrailMod = preload("res://src/presentation/world3d/weapon_trail_ribbon_3d.gd")
const INTERACTABLE_TRIPO_SLUGS: Dictionary = {
	"stall": "prop_peddler_stall",
	"shop": "prop_yaolu_counter",
	"burnt_pill_pickup": "prop_discarded_pill_basket",
	"herb": "prop_spirit_herb_node",
	"alley_culprit": "prop_corrupt_sludge_barrel",
}

var sub_vp: SubViewport = null
var display_sprite: Sprite2D = null
var world_root_3d: Node3D = null
var world_env_node: WorldEnvironment = null
var sun_light_3d: DirectionalLight3D = null
var bounce_light_3d: DirectionalLight3D = null
var gobo_tex_shared: Texture2D = null
var camera_3d: Camera3D = null

var zone_env_root: Node3D = null
var ground_decals_root_3d: Node3D = null
var actors_root_3d: Node3D = null
var vfx_root_3d: Node3D = null
var weather_particles_3d: CPUParticles3D = null
var leaf_particles_3d: CPUParticles3D = null
var painted_backdrop: PaintedBackdrop3D = null

var terrain_mat: ShaderMaterial = null
var water_mat: ShaderMaterial = null

## 实体与建筑屋檐遮挡同步表
var actor_3d_map: Dictionary = {} # instance_id (int) -> ProceduralActor3D
var world_landmarks: Array[TripoWorldAssetLoader3D] = [] # Dynamically switched LOD0/LOD1 static Tripo landmarks
var roof_occluders: Array[Dictionary] = [] # [{rect_2d: Rect2, mat: ShaderMaterial, cur_alpha: float}]
var synced_omni_lights: Array[Dictionary] = [] # [{pl2d: PointLight2D, omni: OmniLight3D, base_energy: float}]

## 瞬态 3D 战斗特效池（刀光弧带 / 飞剑 / 预分配对象池残影 / Q,E 同伴天降协战 / 五行 3D 法术 / 宋明手绘 3D 卡 / 3D 护盾穹顶 / 池化 3D 战斗粒子 / 武器实采样拖尾 / 地面贴花池）
const GROUND_DECAL_POOL_SIZE: int = 52
const AFTERIMAGE_POOL_SIZE: int = 12
const COMBAT_PARTICLE_POOL_SIZE: int = 14
var _bound_ground_vfx: Node = null
var _ground_decal_pool: Array[Dictionary] = []
var _afterimage_pool: Array[Dictionary] = []
var _combat_particle_pool: Array[Dictionary] = []
var _assist_actor_pool: Dictionary = {} # companion_id (String) -> {node: ProceduralActor3D, trail: WeaponTrailMod}
var _weapon_trails: Dictionary = {} # actor_iid (int) -> WeaponTrailRibbon3D
var _actor_shield_domes: Dictionary = {} # actor_iid (int) -> {node: MeshInstance3D, mat: ShaderMaterial, elem: String}
var _skill_light_pulses: Array[Dictionary] = [] # [{pos_3d: Vector3, rgb: Vector3, radius_m: float, age: float, dur: float}]
var _pending_projectiles_3d: Array[Dictionary] = []
var active_slashes: Array[Dictionary] = []
var active_projectiles: Array[Dictionary] = []
var active_afterimages: Array[Dictionary] = []
var active_assists: Array[Dictionary] = []
var active_rings: Array[Dictionary] = []
var active_spells_3d: Array[Dictionary] = []
var active_painted_cards_3d: Array[Dictionary] = []
var active_dummy_chips: Array[Dictionary] = []

var _anim_clock: float = 0.0
var _cur_zone_id: String = ""
var _headless_mode: bool = false
var _camera_shaking_active: bool = false
var total_slashes_spawned: int = 0
var total_assists_spawned: int = 0
var total_afterimages_spawned: int = 0
var total_dummy_vfx_spawned: int = 0
var total_spells_3d_spawned: int = 0

## 地形起伏与可走桥面/石阶三维高度图（TA-09 / C7）
var _terrain_roads: Array[Array] = []
var _terrain_water_cut_y_min: float = 1550.0
var _terrain_chasm_rect_2d: Rect2 = Rect2()
var _terrain_is_town: bool = false
var _walkable_surfaces: Array[Dictionary] = []
var _vp_resize_connected: bool = false
var _debug_painted_connected: bool = false


func _ready() -> void:
	_headless_mode = (DisplayServer.get_name() == "headless")
	_init_3d_viewport()
	if not _debug_painted_connected and InputRouter != null:
		InputRouter.debug_painted_backdrop_toggled.connect(_on_debug_painted_backdrop_toggled)
		_debug_painted_connected = true


func is_painted_backdrop_active() -> bool:
	return painted_backdrop != null and is_instance_valid(painted_backdrop) and painted_backdrop.is_loaded and painted_backdrop.is_active


func _sync_web_telemetry_render_mode() -> void:
	if OS.has_feature("web"):
		var m_str: String = "painted_backdrop" if is_painted_backdrop_active() else "legacy_3d"
		JavaScriptBridge.eval(
			"if(window.__CHENYUAN_SET_RENDER_MODE__)window.__CHENYUAN_SET_RENDER_MODE__('%s','%s');" % [m_str, _cur_zone_id],
			true
		)


func _on_debug_painted_backdrop_toggled() -> void:
	toggle_painted_backdrop_debug()


func toggle_painted_backdrop_debug() -> bool:
	if painted_backdrop != null and is_instance_valid(painted_backdrop) and painted_backdrop.is_loaded:
		painted_backdrop.set_active_mode(not painted_backdrop.is_active)
		_refresh_all_actors_painted_lighting()
		_sync_web_telemetry_render_mode()
		NotifyHub.push_explore_slip(
			tr("UI_DEBUG_PAINTED_BG_ON" if painted_backdrop.is_active else "UI_DEBUG_PAINTED_BG_OFF"),
			"",
			"system"
		)
		return painted_backdrop.is_active
	if _cur_zone_id != "" and try_load_zone_painted_backdrop(_cur_zone_id):
		_sync_web_telemetry_render_mode()
		NotifyHub.push_explore_slip(tr("UI_DEBUG_PAINTED_BG_ON"), "", "system")
		return true
	_sync_web_telemetry_render_mode()
	NotifyHub.push_explore_slip(tr("UI_DEBUG_PAINTED_BG_NONE"), "", "system")
	return false


func _refresh_all_actors_painted_lighting() -> void:
	var pb_on: bool = is_painted_backdrop_active()
	var amb_c: Color = painted_backdrop.get_zone_ambient_color() if pb_on else Color(0.38, 0.54, 0.68)
	var shd_t: Color = painted_backdrop.get_zone_shadow_tint() if pb_on else Color(0.42, 0.47, 0.52)
	var s_dir: Vector3 = painted_backdrop.get_zone_sun_dir() if pb_on else Vector3(0.4557, -0.7547, 0.4719)
	var r_sat: float = painted_backdrop.get_ref_chromatic_sat() if pb_on else 0.24
	for iid_v: Variant in actor_3d_map.keys():
		var a3: ProceduralActor3D = actor_3d_map[iid_v] as ProceduralActor3D
		if is_instance_valid(a3):
			a3.set_painted_zone_lighting(pb_on, amb_c, shd_t, s_dir, r_sat)
			if not pb_on:
				a3.set_painted_local_light(Vector3.ONE)
	for root_v: Variant in interactable_3d_map.values():
		if is_instance_valid(root_v) and root_v is Node3D:
			_apply_painted_lighting_to_interactable_root(root_v as Node3D, pb_on, amb_c, shd_t, s_dir, r_sat)


func _apply_painted_lighting_to_interactable_root(
	root_n: Node3D,
	pb_on: bool,
	amb_c: Color,
	shd_t: Color,
	s_dir: Vector3,
	r_sat: float
) -> void:
	var p2_est: Vector2 = Vector2(
		root_n.position.x / METERS_PER_PX,
		(root_n.position.z * SIN_PITCH) / METERS_PER_PX
	)
	var local_l: Vector3 = painted_backdrop.sample_local_light_mult(p2_est) if (pb_on and painted_backdrop != null and is_instance_valid(painted_backdrop)) else Vector3.ONE
	var local_sat: float = painted_backdrop.sample_local_chromatic_sat(p2_est) if (pb_on and painted_backdrop != null and is_instance_valid(painted_backdrop)) else r_sat
	for ch: Node in root_n.get_children():
		if ch is ProceduralActor3D and is_instance_valid(ch):
			var pa: ProceduralActor3D = ch as ProceduralActor3D
			pa.set_painted_zone_lighting(pb_on, amb_c, shd_t, s_dir, local_sat)
			pa.set_painted_local_light(local_l)
		elif ch is TripoWorldAssetLoader3D and is_instance_valid(ch):
			var tw: TripoWorldAssetLoader3D = ch as TripoWorldAssetLoader3D
			tw.set_painted_lighting(pb_on, shd_t, 1.08 if pb_on else 1.0)
			tw.set_painted_local_light(local_l)


func bind_ground_vfx_overlay(gvfx: Node) -> void:
	_bound_ground_vfx = gvfx


func _process(_delta: float) -> void:
	_sync_omni_lights_from_2d()
	_sync_ground_decals_3d()
	var pb_loaded: bool = (painted_backdrop != null and is_instance_valid(painted_backdrop) and painted_backdrop.is_loaded)
	var pb_active: bool = (pb_loaded and painted_backdrop.is_active)
	if pb_active:
		painted_backdrop.sync_dynamic_lights(synced_omni_lights)
	for iid_v: Variant in actor_3d_map.keys():
		var obj: Object = instance_from_id(int(iid_v))
		var a3: ProceduralActor3D = actor_3d_map[iid_v] as ProceduralActor3D
		if is_instance_valid(obj) and obj is Node2D and is_instance_valid(a3):
			var n2d: Node2D = obj as Node2D
			var standby: bool = bool(n2d.get("is_assist_standby"))
			var is_party: bool = (str(n2d.get("faction")) == "party")
			var dissolve_v: Variant = n2d.get("_death_dissolve")
			var dissolving: bool = (dissolve_v != null and float(dissolve_v) < 1.15)
			var alive_ok: bool = true if n2d.get("alive") == null else (bool(n2d.get("alive")) or is_party or dissolving)
			a3.visible = n2d.visible and (not standby) and alive_ok and n2d.modulate.a > 0.001
			if a3.visible:
				var vis_off: Vector2 = n2d.call("get_visual_root_offset_2d") as Vector2 if n2d.has_method("get_visual_root_offset_2d") else Vector2.ZERO
				var eff_p2: Vector2 = n2d.position + vis_off
				a3.position = pos_2d_to_3d(eff_p2, sample_ground_height(eff_p2))
				if pb_loaded:
					a3.set_painted_zone_lighting(
						pb_active,
						painted_backdrop.get_zone_ambient_color(),
						painted_backdrop.get_zone_shadow_tint(),
						painted_backdrop.get_zone_sun_dir(),
						painted_backdrop.sample_local_chromatic_sat(eff_p2)
					)
					a3.set_painted_local_light(painted_backdrop.sample_local_light_mult(eff_p2) if pb_active else Vector3.ONE)
			if pb_loaded:
				painted_backdrop.sync_party_actor_silhouette(a3, is_party, a3.visible)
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

	if not _headless_mode and ResourceLoader.exists("res://assets/world_3d/tex_cloud_bamboo_gobo.png"):
		gobo_tex_shared = load("res://assets/world_3d/tex_cloud_bamboo_gobo.png") as Texture2D

	world_root_3d = Node3D.new()
	world_root_3d.name = "WorldRoot3D"
	sub_vp.add_child(world_root_3d)

	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.75, 0.77, 0.71)
	# 1) Filmic 色调映射与高阈值 (>1.0) 线性 HDR 微光（仅真实灯笼、丹炉火、灵碑与剑意触发，白墙绝不泛光糊死）
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.04
	env.tonemap_white = 4.2
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.16
	env.glow_hdr_scale = 1.5
	env.glow_intensity = 0.34
	env.glow_bloom = 0.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	# 2) 严禁高环境光冲淡体积：压低冷青蓝天空半球补光，由主方向光主导全场明暗反差
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.58, 0.68)
	env.ambient_light_energy = 0.24
	# 3) 同源空气透视：正交镜头距角色中心 32m，故 0~35.5m 前中景保持 100% 锐利零雾，仅远景与深谷叠入青岚积雾
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 35.5
	env.fog_depth_end = 74.0
	env.fog_light_color = Color(0.74, 0.77, 0.71)
	env.fog_density = 0.52
	world_env_node = WorldEnvironment.new()
	world_env_node.environment = env
	world_root_3d.add_child(world_env_node)

	# 左上 45° 暖色主天光（采用正交阴影集中 38m 视口全部分辨率，消除草地树影锯齿）
	sun_light_3d = DirectionalLight3D.new()
	sun_light_3d.name = "DirectionalSun3D"
	world_root_3d.add_child(sun_light_3d)
	sun_light_3d.position = Vector3(-20.0, 28.0, -18.0)
	sun_light_3d.rotation_degrees = Vector3(-49.0, -136.0, 0.0)
	sun_light_3d.light_color = Color(1.0, 0.94, 0.83)
	sun_light_3d.light_energy = 1.38
	sun_light_3d.shadow_enabled = true
	sun_light_3d.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun_light_3d.directional_shadow_max_distance = 38.0
	sun_light_3d.shadow_blur = 1.45
	sun_light_3d.shadow_opacity = 0.86
	sun_light_3d.shadow_bias = 0.035
	sun_light_3d.shadow_normal_bias = 1.15

	# 自东南地面向檐下与暗面反弹的暖色二次漫反射辅光（Ground Bounce，建立冷天光 + 暖地光阴影色温层次）
	bounce_light_3d = DirectionalLight3D.new()
	bounce_light_3d.name = "GroundBounceLight3D"
	world_root_3d.add_child(bounce_light_3d)
	bounce_light_3d.rotation_degrees = Vector3(52.0, 44.0, 0.0)
	bounce_light_3d.light_color = Color(0.80, 0.68, 0.52)
	bounce_light_3d.light_energy = 0.25
	bounce_light_3d.shadow_enabled = false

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

	ground_decals_root_3d = Node3D.new()
	ground_decals_root_3d.name = "GroundDecalRoot3D"
	world_root_3d.add_child(ground_decals_root_3d)

	actors_root_3d = Node3D.new()
	actors_root_3d.name = "ActorsRoot3D"
	world_root_3d.add_child(actors_root_3d)

	vfx_root_3d = Node3D.new()
	vfx_root_3d.name = "CombatVfxRoot3D"
	world_root_3d.add_child(vfx_root_3d)

	_init_ground_decal_pool()
	_init_afterimage_pool()
	_init_combat_particle_pool()
	_init_assist_actor_pool()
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

	if not _headless_mode and not _vp_resize_connected and get_viewport() != null:
		get_viewport().size_changed.connect(_sync_subviewport_size)
		_vp_resize_connected = true
		_sync_subviewport_size()


func _init_ground_decal_pool() -> void:
	if not _ground_decal_pool.is_empty() or ground_decals_root_3d == null:
		return
	var qmesh: ArrayMesh = CombatVfxBuilder3D.get_ground_decal_quad_mesh()
	for idx: int in range(GROUND_DECAL_POOL_SIZE):
		var mi := MeshInstance3D.new()
		mi.name = "GroundDecal_%d" % idx
		mi.mesh = qmesh
		mi.layers = 1
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var dmat: ShaderMaterial = CombatVfxBuilder3D.make_ground_decal_material()
		mi.material_override = dmat
		mi.visible = false
		ground_decals_root_3d.add_child(mi)
		_ground_decal_pool.append({
			"node": mi,
			"mat": dmat,
		})


func _init_afterimage_pool() -> void:
	if not _afterimage_pool.is_empty() or vfx_root_3d == null:
		return
	var default_mesh: ArrayMesh = CombatVfxBuilder3D.get_ink_afterimage_silhouette_mesh("gu_changqing")
	# 预热常用角色剪影网格，杜绝瞬身首帧构模抖动
	CombatVfxBuilder3D.get_ink_afterimage_silhouette_mesh("pei_zhao")
	CombatVfxBuilder3D.get_ink_afterimage_silhouette_mesh("shen_qinghe")
	for idx: int in range(AFTERIMAGE_POOL_SIZE):
		var mi := MeshInstance3D.new()
		mi.name = "InkAfterimage_%d" % idx
		mi.mesh = default_mesh
		mi.layers = 1
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var amat: ShaderMaterial = CombatVfxBuilder3D.make_ink_afterimage_material()
		mi.material_override = amat
		mi.visible = false
		vfx_root_3d.add_child(mi)
		_afterimage_pool.append({
			"node": mi,
			"mat": amat,
			"active": false,
			"age": 0.0,
			"dur": 0.32,
		})


func _init_combat_particle_pool() -> void:
	if _headless_mode or not _combat_particle_pool.is_empty() or vfx_root_3d == null:
		return
	for idx: int in range(COMBAT_PARTICLE_POOL_SIZE):
		var cp := CPUParticles3D.new()
		cp.name = "CombatParticles3D_%d" % idx
		cp.layers = 1
		cp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cp.emitting = false
		cp.one_shot = true
		cp.explosiveness = 0.88
		cp.amount = 18
		cp.lifetime = 0.45
		cp.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		cp.emission_sphere_radius = 0.42
		cp.direction = Vector3(0.0, 1.0, 0.0)
		cp.spread = 78.0
		cp.gravity = Vector3(0.0, -5.8, 0.0)
		cp.initial_velocity_min = 2.4
		cp.initial_velocity_max = 5.4
		cp.scale_amount_min = 0.65
		cp.scale_amount_max = 1.25
		var pmat := StandardMaterial3D.new()
		pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		pmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		pmat.no_depth_test = false
		pmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		pmat.albedo_texture = CombatVfxBuilder3D.get_vfx_texture("vfx_particle_spark.png")
		pmat.albedo_color = Color(0.88, 0.78, 0.56, 0.92)
		var qm := QuadMesh.new()
		qm.size = Vector2(0.32, 0.32)
		qm.material = pmat
		cp.mesh = qm
		cp.visible = false
		vfx_root_3d.add_child(cp)
		_combat_particle_pool.append({
			"node": cp,
			"mat": pmat,
			"mesh": qm,
			"active": false,
			"age": 0.0,
			"dur": 0.50,
		})


func _init_assist_actor_pool() -> void:
	if _headless_mode or vfx_root_3d == null or not _assist_actor_pool.is_empty():
		return
	for cid: String in ["pei_zhao", "shen_qinghe"]:
		_acquire_assist_slot(cid)


func _acquire_assist_slot(companion_id: String) -> Dictionary:
	if _assist_actor_pool.has(companion_id):
		var existing: Dictionary = _assist_actor_pool[companion_id] as Dictionary
		if is_instance_valid(existing.get("node", null)):
			return existing
	var comp := ProceduralActor3D.new()
	comp.name = "AssistPool_" + companion_id
	vfx_root_3d.add_child(comp)
	comp.setup_character_3d(companion_id, 1.04)
	comp.visible = false
	var trail_n: WeaponTrailMod = null
	if companion_id == "pei_zhao":
		trail_n = WeaponTrailMod.new()
		trail_n.name = "WeaponTrail_AssistPool_" + companion_id
		vfx_root_3d.add_child(trail_n)
	var slot := {
		"node": comp,
		"trail": trail_n,
	}
	_assist_actor_pool[companion_id] = slot
	return slot


func _sync_subviewport_size() -> void:
	if _headless_mode or sub_vp == null or get_viewport() == null:
		return
	var vp_sz: Vector2i = Vector2i(get_viewport().get_visible_rect().size)
	if vp_sz.x < 320 or vp_sz.y < 180:
		return
	var target_sz: Vector2i = Vector2i(clampi(vp_sz.x, 960, 2560), clampi(vp_sz.y, 540, 1440))
	if sub_vp.size != target_sz:
		sub_vp.size = target_sz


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


func sync_camera_2d(cam_center_2d: Vector2, cam_zoom: Vector2, shaking_now: bool = false) -> void:
	if camera_3d == null:
		return
	var z_val: float = maxf(0.25, cam_zoom.y)
	camera_3d.size = (1080.0 * METERS_PER_PX) / z_val
	var do_snap: bool = (not shaking_now) and (not _camera_shaking_active) and absf(cam_zoom.x - 1.0) < 0.001 and absf(cam_zoom.y - 1.0) < 0.001
	var eff_cam_2d: Vector2 = cam_center_2d.round() if do_snap else cam_center_2d
	var target_3d: Vector3 = pos_2d_to_3d(eff_cam_2d, 0.0)
	var cam_pos: Vector3 = target_3d + Vector3(0.0, CAM_DIST_M * SIN_PITCH, CAM_DIST_M * COS_PITCH)
	if camera_3d.is_inside_tree():
		camera_3d.look_at_from_position(cam_pos, target_3d, Vector3.UP)
	else:
		camera_3d.position = cam_pos
		camera_3d.rotation_degrees = Vector3(-PITCH_DEG, 0.0, 0.0)

	if display_sprite != null:
		display_sprite.position = eff_cam_2d
		var vp_w: float = float(sub_vp.size.x) if (sub_vp != null and sub_vp.size.x > 0) else 1920.0
		var vp_h: float = float(sub_vp.size.y) if (sub_vp != null and sub_vp.size.y > 0) else 1080.0
		display_sprite.scale = Vector2((1920.0 / vp_w) / maxf(0.25, cam_zoom.x), (1080.0 / vp_h) / z_val)

	if weather_particles_3d != null:
		weather_particles_3d.position = target_3d + Vector3(2.0, 9.5, -2.0)
	if leaf_particles_3d != null:
		leaf_particles_3d.position = target_3d + Vector3(4.0, 7.5, -1.5)

	# Dynamically switch static Tripo landmark LOD0 (focal viewport < 14.0m) vs LOD1 (peripheral >= 14.0m or zoomed out) when in legacy 3D mode
	if not is_painted_backdrop_active():
		for lm: TripoWorldAssetLoader3D in world_landmarks:
			if is_instance_valid(lm):
				var dist_xz: float = Vector2(lm.position.x - target_3d.x, lm.position.z - target_3d.z).length()
				var want_lod: int = 1 if (camera_3d.size >= 20.0 or dist_xz >= 14.0) else 0
				lm.set_lod_level(want_lod)

	if painted_backdrop != null and is_instance_valid(painted_backdrop) and painted_backdrop.is_loaded and sub_vp != null:
		painted_backdrop.sync_camera_with_main(camera_3d, sub_vp.size)


func set_camera_shaking(active: bool) -> void:
	_camera_shaking_active = active


func clear_all_3d_zone_content() -> void:
	if painted_backdrop != null and is_instance_valid(painted_backdrop):
		painted_backdrop.cleanup_painted_backdrop()
		painted_backdrop.queue_free()
	painted_backdrop = null
	world_landmarks.clear()
	roof_occluders.clear()
	synced_omni_lights.clear()
	_walkable_surfaces.clear()
	_terrain_roads.clear()
	_terrain_water_cut_y_min = 1550.0
	_terrain_chasm_rect_2d = Rect2()
	_terrain_is_town = false
	for d: Dictionary in active_slashes:
		if is_instance_valid(d.get("node", null)):
			(d["node"] as Node).queue_free()
	active_slashes.clear()
	for d: Dictionary in active_projectiles:
		if is_instance_valid(d.get("node", null)):
			(d["node"] as Node).queue_free()
	active_projectiles.clear()
	_pending_projectiles_3d.clear()
	for d: Dictionary in active_afterimages:
		if is_instance_valid(d.get("node", null)):
			(d["node"] as Node).queue_free()
	active_afterimages.clear()
	for slot_a: Dictionary in _afterimage_pool:
		slot_a["active"] = false
		slot_a["age"] = 0.0
		var an: MeshInstance3D = slot_a.get("node", null) as MeshInstance3D
		if is_instance_valid(an):
			an.visible = false
	for slot_cp: Dictionary in _combat_particle_pool:
		slot_cp["active"] = false
		slot_cp["age"] = 0.0
		var cpn: CPUParticles3D = slot_cp.get("node", null) as CPUParticles3D
		if is_instance_valid(cpn):
			cpn.emitting = false
			cpn.visible = false
	for slot_g: Dictionary in _ground_decal_pool:
		var gn: MeshInstance3D = slot_g.get("node", null) as MeshInstance3D
		if is_instance_valid(gn):
			gn.visible = false
	for d: Dictionary in active_assists:
		var an_c: Node = d.get("node", null) as Node
		var at_c: WeaponTrailMod = d.get("trail", null) as WeaponTrailMod
		if bool(d.get("pooled", false)):
			if is_instance_valid(an_c) and an_c is Node3D:
				(an_c as Node3D).visible = false
			if at_c != null and is_instance_valid(at_c):
				at_c.clear_trail()
		else:
			if is_instance_valid(an_c):
				an_c.queue_free()
			if at_c != null and is_instance_valid(at_c):
				at_c.queue_free()
	active_assists.clear()
	for slot_k: Variant in _assist_actor_pool.keys():
		var slot_d: Dictionary = _assist_actor_pool[slot_k] as Dictionary
		var snode: Node3D = slot_d.get("node", null) as Node3D
		var strail: WeaponTrailMod = slot_d.get("trail", null) as WeaponTrailMod
		if is_instance_valid(snode):
			snode.visible = false
		if strail != null and is_instance_valid(strail):
			strail.clear_trail()
	for d: Dictionary in active_rings:
		if is_instance_valid(d.get("node", null)):
			(d["node"] as Node).queue_free()
	active_rings.clear()
	for d: Dictionary in active_spells_3d:
		if is_instance_valid(d.get("node", null)):
			(d["node"] as Node).queue_free()
	active_spells_3d.clear()
	for d: Dictionary in active_painted_cards_3d:
		if is_instance_valid(d.get("node", null)):
			(d["node"] as Node).queue_free()
	active_painted_cards_3d.clear()
	for d: Dictionary in active_dummy_chips:
		if is_instance_valid(d.get("node", null)):
			(d["node"] as Node).queue_free()
	active_dummy_chips.clear()
	for tr_v: Variant in _weapon_trails.values():
		var tr_n: WeaponTrailMod = tr_v as WeaponTrailMod
		if is_instance_valid(tr_n):
			tr_n.queue_free()
	_weapon_trails.clear()
	for sh_v: Variant in _actor_shield_domes.values():
		if sh_v is Dictionary:
			var sh_n: Node = (sh_v as Dictionary).get("node", null) as Node
			if is_instance_valid(sh_n):
				sh_n.queue_free()
	_actor_shield_domes.clear()
	_skill_light_pulses.clear()

	for k_v: Variant in actor_3d_map.keys():
		var n3: ProceduralActor3D = actor_3d_map[k_v] as ProceduralActor3D
		if is_instance_valid(n3):
			n3.queue_free()
	actor_3d_map.clear()
	interactable_3d_map.clear()

	if zone_env_root != null:
		for ch: Node in zone_env_root.get_children():
			zone_env_root.remove_child(ch)
			ch.queue_free()


var interactable_3d_map: Dictionary = {} # id_str -> Node3D


func try_load_zone_painted_backdrop(zone_id_arg: String) -> bool:
	return setup_painted_backdrop_override({}, {}, zone_id_arg)


func setup_painted_backdrop_override(
	override_cfg: Dictionary,
	override_textures: Dictionary = {},
	zone_id_arg: String = ""
) -> bool:
	if _headless_mode or zone_env_root == null:
		return false
	var eff_zone: String = zone_id_arg if zone_id_arg != "" else _cur_zone_id
	if painted_backdrop != null and is_instance_valid(painted_backdrop):
		painted_backdrop.cleanup_painted_backdrop()
		if painted_backdrop.get_parent() != null:
			painted_backdrop.get_parent().remove_child(painted_backdrop)
		painted_backdrop.queue_free()
		painted_backdrop = null
	var pb: PaintedBackdrop3D = PaintedBackdropMod.new()
	pb.name = "PaintedBackdrop3D"
	zone_env_root.add_child(pb)
	if not pb.setup_for_stage(self, eff_zone, override_cfg, override_textures):
		zone_env_root.remove_child(pb)
		pb.queue_free()
		return false
	painted_backdrop = pb
	if camera_3d != null and sub_vp != null:
		painted_backdrop.sync_camera_with_main(camera_3d, sub_vp.size)
	_refresh_all_actors_painted_lighting()
	_sync_web_telemetry_render_mode()
	return true


func build_zone_3d(zone_id: String, zone_point_lights_2d: Array[Dictionary]) -> void:
	_init_3d_viewport()
	clear_all_3d_zone_content()
	_cur_zone_id = zone_id

	var env: Environment = world_env_node.environment
	if zone_id == "tingyu_town":
		env.background_color = Color(0.75, 0.77, 0.71)
		env.ambient_light_color = Color(0.38, 0.54, 0.68)
		env.ambient_light_energy = 0.22
		env.fog_depth_begin = 35.0
		env.fog_depth_end = 68.0
		env.fog_light_color = Color(0.74, 0.77, 0.71)
		env.fog_density = 0.56
		sun_light_3d.light_color = Color(1.0, 0.93, 0.80)
		sun_light_3d.light_energy = 1.32
		bounce_light_3d.light_color = Color(0.80, 0.67, 0.50)
		bounce_light_3d.light_energy = 0.22
		if weather_particles_3d != null:
			weather_particles_3d.emitting = true
		if leaf_particles_3d != null:
			leaf_particles_3d.emitting = true
		if not _headless_mode:
			_build_tingyu_town_3d()
	elif zone_id == "qinglan_pass":
		env.background_color = Color(0.62, 0.70, 0.67)
		env.ambient_light_color = Color(0.38, 0.53, 0.67)
		env.ambient_light_energy = 0.21
		env.fog_depth_begin = 34.0
		env.fog_depth_end = 65.0
		env.fog_light_color = Color(0.64, 0.72, 0.69)
		env.fog_density = 0.66
		sun_light_3d.light_color = Color(0.99, 0.92, 0.81)
		sun_light_3d.light_energy = 1.28
		bounce_light_3d.light_color = Color(0.72, 0.64, 0.50)
		bounce_light_3d.light_energy = 0.20
		if weather_particles_3d != null:
			weather_particles_3d.emitting = true
		if leaf_particles_3d != null:
			leaf_particles_3d.emitting = true
		if not _headless_mode:
			_build_qinglan_pass_3d()
	else:
		# cangmu_cave: moody subterranean cavern matching Master B (Luma P50 ~ 0.27, zero noon overexposure!)
		env.background_color = Color(0.08, 0.10, 0.09)
		env.ambient_light_color = Color(0.32, 0.44, 0.48)
		env.ambient_light_energy = 0.17
		env.fog_depth_begin = 35.0
		env.fog_depth_end = 68.0
		env.fog_light_color = Color(0.15, 0.19, 0.17)
		env.fog_density = 0.62
		sun_light_3d.light_color = Color(0.92, 0.86, 0.74)
		sun_light_3d.light_energy = 0.68
		bounce_light_3d.light_color = Color(0.62, 0.52, 0.39)
		bounce_light_3d.light_energy = 0.16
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
		var is_cauldron_fire: bool = (_cur_zone_id == "tingyu_town" and pl2d.position.distance_to(Vector2(1405.0, 618.0)) < 145.0)
		var is_cool_stele: bool = (pl2d.color.b > pl2d.color.r)
		var base_e: float = orig_e * (2.35 if is_cauldron_fire else (1.45 if is_cool_stele else 0.78))
		omni.light_energy = base_e
		omni.omni_range = 7.2 if is_cauldron_fire else (4.8 if is_cool_stele else 3.1)
		omni.omni_attenuation = 0.96 if is_cauldron_fire else 1.38
		zone_env_root.add_child(omni)
		synced_omni_lights.append({
			"pl2d": pl2d,
			"omni": omni,
			"base_energy": base_e,
			"orig_pl_energy": orig_e,
		})

	# Auto-activate painted backdrop when zone data JSON exists; otherwise log dev fallback to stderr (Spec 2.3)
	if not _headless_mode:
		if not try_load_zone_painted_backdrop(zone_id):
			_sync_web_telemetry_render_mode()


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
	terrain_mat.set_shader_parameter("gobo_strength", 0.22 if _cur_zone_id == "cangmu_cave" else 1.0)
	if gobo_tex_shared != null:
		terrain_mat.set_shader_parameter("gobo_tex", gobo_tex_shared)

	if not _headless_mode:
		if ResourceLoader.exists("res://assets/world_3d/tex_bluestone_albedo_ao.png"):
			terrain_mat.set_shader_parameter("slab_albedo_ao_tex", load("res://assets/world_3d/tex_bluestone_albedo_ao.png") as Texture2D)
		if ResourceLoader.exists("res://assets/world_3d/tex_bluestone_norm_mask.png"):
			terrain_mat.set_shader_parameter("slab_norm_mask_tex", load("res://assets/world_3d/tex_bluestone_norm_mask.png") as Texture2D)
		if ResourceLoader.exists("res://assets/world_3d/tex_macro_weather_moss.png"):
			terrain_mat.set_shader_parameter("macro_weather_tex", load("res://assets/world_3d/tex_macro_weather_moss.png") as Texture2D)

	var yaolu_poly: PackedVector2Array = PackedVector2Array([
		Vector2(922.0, 620.0),
		Vector2(1245.0, 462.0),
		Vector2(1736.0, 607.0),
		Vector2(1336.0, 818.0),
	])
	var is_town: bool = (_cur_zone_id == "tingyu_town")
	_terrain_roads = road_segments.duplicate(true)
	_terrain_water_cut_y_min = water_cut_y_min
	_terrain_chasm_rect_2d = chasm_rect_2d
	_terrain_is_town = is_town

	var nx: int = 96
	var nz: int = 64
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

			var road_weight: float = 1.0 - smoothstep(road_half_w * 0.72, road_half_w * 1.16, min_road_d)
			var loam_weight: float = 0.0
			if is_town and Geometry2D.is_point_in_polygon(pt2, yaolu_poly):
				loam_weight = 1.0

			var h_m: float = (1.0 - maxf(road_weight, loam_weight)) * 0.055 * sin(px * 0.013) * cos(py * 0.016)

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
			row_c.append(Color(road_weight, 0.35 * (1.0 - road_weight), loam_weight, 1.0))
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


func sample_terrain_height(pt2: Vector2) -> float:
	if _terrain_roads.is_empty():
		return 0.0
	var min_road_d: float = 9999.0
	var road_half_w: float = 95.0
	for seg: Array in _terrain_roads:
		var a: Vector2 = seg[0] as Vector2
		var b: Vector2 = seg[1] as Vector2
		var hw: float = float(seg[2])
		var ab: Vector2 = b - a
		var t_proj: float = clampf((pt2 - a).dot(ab) / maxf(1.0, ab.length_squared()), 0.0, 1.0)
		var d: float = pt2.distance_to(a + ab * t_proj)
		if d - hw < min_road_d - road_half_w:
			min_road_d = d
			road_half_w = hw

	var road_weight: float = 1.0 - smoothstep(road_half_w * 0.72, road_half_w * 1.16, min_road_d)
	var loam_weight: float = 0.0
	if _terrain_is_town:
		var yaolu_poly: PackedVector2Array = PackedVector2Array([
			Vector2(922.0, 620.0),
			Vector2(1245.0, 462.0),
			Vector2(1736.0, 607.0),
			Vector2(1336.0, 818.0),
		])
		if Geometry2D.is_point_in_polygon(pt2, yaolu_poly):
			loam_weight = 1.0

	var h_m: float = (1.0 - maxf(road_weight, loam_weight)) * 0.055 * sin(pt2.x * 0.013) * cos(pt2.y * 0.016)
	if pt2.y > _terrain_water_cut_y_min:
		var depth_t: float = smoothstep(_terrain_water_cut_y_min, _terrain_water_cut_y_min + 55.0, pt2.y)
		h_m -= depth_t * 1.35
	if _terrain_chasm_rect_2d.size.x > 1.0 and _terrain_chasm_rect_2d.grow(40.0).has_point(pt2):
		var dx_c: float = minf(pt2.x - _terrain_chasm_rect_2d.position.x, _terrain_chasm_rect_2d.end.x - pt2.x)
		var dy_c: float = minf(pt2.y - _terrain_chasm_rect_2d.position.y, _terrain_chasm_rect_2d.end.y - pt2.y)
		var edge_d: float = minf(dx_c, dy_c)
		if edge_d > -20.0:
			h_m -= smoothstep(-20.0, 65.0, edge_d) * 5.8
	return h_m


func _transform_relative_to_env(node: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != zone_env_root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func _register_walkable_surface(node3d: Node3D, cell_m: float = 0.08, corridor_center_x_m: float = 0.0, corridor_half_x_m: float = 0.0) -> void:
	if node3d == null or not is_instance_valid(node3d):
		return
	var tris: Array[Vector3] = []
	var min_x: float = 1e9
	var max_x: float = -1e9
	var min_z: float = 1e9
	var max_z: float = -1e9
	var stack: Array[Node] = [node3d]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			# Skip LOD1 duplicates when LOD0 is present (bake highest-resolution walkable surface)
			if mi.mesh != null and not mi.name.contains("_LOD1") and not mi.name.contains("_LOD2"):
				var xf: Transform3D = _transform_relative_to_env(mi)
				for si: int in range(mi.mesh.get_surface_count()):
					var arr: Array = mi.mesh.surface_get_arrays(si)
					if arr.size() <= Mesh.ARRAY_VERTEX or arr[Mesh.ARRAY_VERTEX] == null:
						continue
					var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
					var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] as PackedVector3Array if (arr.size() > Mesh.ARRAY_NORMAL and arr[Mesh.ARRAY_NORMAL] != null) else PackedVector3Array()
					var has_n: bool = (norms.size() == verts.size())
					var n_basis: Basis = xf.basis.orthonormalized()
					var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX] as PackedInt32Array if (arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] != null) else PackedInt32Array()
					var tri_cnt: int = (indices.size() / 3) if indices.size() > 0 else (verts.size() / 3)
					for ti: int in range(tri_cnt):
						var i0: int = indices[ti * 3] if indices.size() > 0 else ti * 3
						var i1: int = indices[ti * 3 + 1] if indices.size() > 0 else ti * 3 + 1
						var i2: int = indices[ti * 3 + 2] if indices.size() > 0 else ti * 3 + 2
						var a: Vector3 = xf * verts[i0]
						var b: Vector3 = xf * verts[i1]
						var c: Vector3 = xf * verts[i2]
						var up_y: float = (n_basis * ((norms[i0] + norms[i1] + norms[i2]) / 3.0)).normalized().y if has_n else (c - a).cross(b - a).normalized().y
						if up_y < 0.35:
							continue
						if corridor_half_x_m > 0.01:
							var cx_tri: float = (a.x + b.x + c.x) / 3.0
							if absf(cx_tri - corridor_center_x_m) > corridor_half_x_m:
								continue
						tris.append(a)
						tris.append(b)
						tris.append(c)
						min_x = minf(min_x, minf(a.x, minf(b.x, c.x)))
						max_x = maxf(max_x, maxf(a.x, maxf(b.x, c.x)))
						min_z = minf(min_z, minf(a.z, minf(b.z, c.z)))
						max_z = maxf(max_z, maxf(a.z, maxf(b.z, c.z)))
		for ch: Node in cur.get_children():
			stack.append(ch)

	if tris.is_empty() or max_x <= min_x or max_z <= min_z:
		return
	var nx: int = clampi(int(ceil((max_x - min_x) / cell_m)) + 1, 2, 240)
	var nz: int = clampi(int(ceil((max_z - min_z) / cell_m)) + 1, 2, 240)
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(nx * nz)
	heights.fill(-1e6)

	for ti: int in range(0, tris.size(), 3):
		var a: Vector3 = tris[ti]
		var b: Vector3 = tris[ti + 1]
		var c: Vector3 = tris[ti + 2]
		var t_min_x: float = minf(a.x, minf(b.x, c.x))
		var t_max_x: float = maxf(a.x, maxf(b.x, c.x))
		var t_min_z: float = minf(a.z, minf(b.z, c.z))
		var t_max_z: float = maxf(a.z, maxf(b.z, c.z))
		var ix0: int = clampi(int(floor((t_min_x - min_x) / cell_m)), 0, nx - 1)
		var ix1: int = clampi(int(ceil((t_max_x - min_x) / cell_m)), 0, nx - 1)
		var iz0: int = clampi(int(floor((t_min_z - min_z) / cell_m)), 0, nz - 1)
		var iz1: int = clampi(int(ceil((t_max_z - min_z) / cell_m)), 0, nz - 1)
		var v0x: float = c.x - a.x
		var v0z: float = c.z - a.z
		var v1x: float = b.x - a.x
		var v1z: float = b.z - a.z
		var d00: float = v0x * v0x + v0z * v0z
		var d01: float = v0x * v1x + v0z * v1z
		var d11: float = v1x * v1x + v1z * v1z
		var denom: float = d00 * d11 - d01 * d01
		if absf(denom) < 1e-9:
			continue
		for iz: int in range(iz0, iz1 + 1):
			var wz: float = min_z + float(iz) * cell_m
			var v2z: float = wz - a.z
			for ix: int in range(ix0, ix1 + 1):
				var wx: float = min_x + float(ix) * cell_m
				var v2x: float = wx - a.x
				var d20: float = v2x * v0x + v2z * v0z
				var d21: float = v2x * v1x + v2z * v1z
				var u: float = (d11 * d20 - d01 * d21) / denom
				var v_b: float = (d00 * d21 - d01 * d20) / denom
				if u >= -0.02 and v_b >= -0.02 and (u + v_b) <= 1.02:
					var yh: float = a.y + u * (c.y - a.y) + v_b * (b.y - a.y)
					var gi: int = iz * nx + ix
					if yh > heights[gi]:
						heights[gi] = yh

	_walkable_surfaces.append({
		"min_x": min_x,
		"max_x": max_x,
		"min_z": min_z,
		"max_z": max_z,
		"cell": cell_m,
		"nx": nx,
		"nz": nz,
		"heights": heights,
	})


func sample_ground_height(p2: Vector2) -> float:
	var h_base: float = sample_terrain_height(p2)
	if _walkable_surfaces.is_empty():
		return h_base
	var p3_xz: Vector3 = pos_2d_to_3d(p2, 0.0)
	var wx: float = p3_xz.x
	var wz: float = p3_xz.z
	var best_y: float = h_base
	for surf: Dictionary in _walkable_surfaces:
		var min_x: float = float(surf["min_x"])
		var max_x: float = float(surf["max_x"])
		var min_z: float = float(surf["min_z"])
		var max_z: float = float(surf["max_z"])
		if wx < min_x or wx > max_x or wz < min_z or wz > max_z:
			continue
		var cell: float = float(surf["cell"])
		var nx: int = int(surf["nx"])
		var nz: int = int(surf["nz"])
		var heights: PackedFloat32Array = surf["heights"] as PackedFloat32Array
		var fx: float = (wx - min_x) / cell
		var fz: float = (wz - min_z) / cell
		var ix0: int = clampi(int(floor(fx)), 0, nx - 1)
		var iz0: int = clampi(int(floor(fz)), 0, nz - 1)
		var ix1: int = mini(ix0 + 1, nx - 1)
		var iz1: int = mini(iz0 + 1, nz - 1)
		var tx: float = clampf(fx - float(ix0), 0.0, 1.0)
		var tz: float = clampf(fz - float(iz0), 0.0, 1.0)
		var h00: float = heights[iz0 * nx + ix0]
		var h10: float = heights[iz0 * nx + ix1]
		var h01: float = heights[iz1 * nx + ix0]
		var h11: float = heights[iz1 * nx + ix1]
		var wsum: float = 0.0
		var ysum: float = 0.0
		var ws: Array[float] = [(1.0 - tx) * (1.0 - tz), tx * (1.0 - tz), (1.0 - tx) * tz, tx * tz]
		var hs: Array[float] = [h00, h10, h01, h11]
		for k: int in range(4):
			if hs[k] > -1e5:
				ysum += hs[k] * ws[k]
				wsum += ws[k]
		if wsum > 0.05:
			var y_surf: float = ysum / wsum
			if y_surf > best_y:
				best_y = y_surf
	return best_y


func _spawn_water_plane_3d(node_name: String, rect_2d: Rect2, water_y: float, deep_col: Color, shallow_col: Color) -> MeshInstance3D:
	var sh: Shader = load("res://src/presentation/shaders_3d/ink_water_3d.gdshader") as Shader
	var wmat: ShaderMaterial = ShaderMaterial.new()
	wmat.shader = sh
	wmat.set_shader_parameter("deep_col", deep_col)
	wmat.set_shader_parameter("shallow_col", shallow_col)
	if not _headless_mode:
		if ResourceLoader.exists("res://assets/world_3d/tex_macro_weather_moss.png"):
			wmat.set_shader_parameter("bottom_tex", load("res://assets/world_3d/tex_macro_weather_moss.png") as Texture2D)
		if gobo_tex_shared != null:
			wmat.set_shader_parameter("gobo_tex", gobo_tex_shared)
	water_mat = wmat

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx: int = 36
	var nz: int = 16
	for iz: int in range(nz):
		var tz0: float = float(iz) / float(nz)
		var tz1: float = float(iz + 1) / float(nz)
		var py0: float = rect_2d.position.y + tz0 * rect_2d.size.y
		var py1: float = rect_2d.position.y + tz1 * rect_2d.size.y
		var shore0: float = 1.0 - smoothstep(0.0, 0.34, minf(tz0, 1.0 - tz0))
		var shore1: float = 1.0 - smoothstep(0.0, 0.34, minf(tz1, 1.0 - tz1))
		for ix: int in range(nx):
			var tx0: float = float(ix) / float(nx)
			var tx1: float = float(ix + 1) / float(nx)
			var px0: float = rect_2d.position.x + tx0 * rect_2d.size.x
			var px1: float = rect_2d.position.x + tx1 * rect_2d.size.x
			var p00: Vector3 = pos_2d_to_3d(Vector2(px0, py0), water_y)
			var p10: Vector3 = pos_2d_to_3d(Vector2(px1, py0), water_y)
			var p01: Vector3 = pos_2d_to_3d(Vector2(px0, py1), water_y)
			var p11: Vector3 = pos_2d_to_3d(Vector2(px1, py1), water_y)
			var c0: Color = Color(shore0, tz0, 0.0, 1.0)
			var c1: Color = Color(shore1, tz1, 0.0, 1.0)
			ProceduralMeshLib3D.emit_oriented_tri(st, p00, p10, p11, Vector2(tx0, tz0), Vector2(tx1, tz0), Vector2(tx1, tz1), Vector3.UP, Vector3.UP, Vector3.UP, c0, c0, c1)
			ProceduralMeshLib3D.emit_oriented_tri(st, p00, p11, p01, Vector2(tx0, tz0), Vector2(tx1, tz1), Vector2(tx0, tz1), Vector3.UP, Vector3.UP, Vector3.UP, c0, c1, c1)

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = wmat
	zone_env_root.add_child(mi)
	return mi


func _build_tingyu_town_3d() -> void:
	# 1. Cut bluestone slab streets + Yaolu stone entry path & warm sandy-loam courtyard + south canal depression
	var roads: Array[Array] = [
		[Vector2(-80.0, 825.0), Vector2(960.0, 815.0), 114.0],
		[Vector2(960.0, 815.0), Vector2(1336.0, 915.0), 98.0],
		[Vector2(1336.0, 915.0), Vector2(2040.0, 665.0), 114.0],
		[Vector2(2040.0, 665.0), Vector2(2460.0, 595.0), 116.0],
		[Vector2(520.0, 680.0), Vector2(920.0, 800.0), 126.0],
		[Vector2(220.0, 1020.0), Vector2(980.0, 1085.0), 106.0],
		[Vector2(1340.0, 955.0), Vector2(1890.0, 1110.0), 88.0],
	]
	_build_organic_terrain_mesh(
		roads,
		1208.0,
		Rect2(),
		Color(0.50, 0.52, 0.50, 1.0),
		Color(0.31, 0.34, 0.35, 1.0),
		Color(0.30, 0.38, 0.26, 1.0),
		0.72
	)

	# 2. South Jiangnan Canal Water + Ashlar Embankment & Docks + Stone Arch Bridge + Moored Wupeng Boats!
	_spawn_water_plane_3d("TingyuCanalWater3D", Rect2(-120.0, 1205.0, 2640.0, 320.0), -0.42, Color(0.08, 0.19, 0.23), Color(0.22, 0.36, 0.34))
	var emb_x_min: float = pos_2d_to_3d(Vector2(-80.0, 1228.0)).x
	var emb_x_max: float = pos_2d_to_3d(Vector2(2460.0, 1228.0)).x
	var emb_z: float = pos_2d_to_3d(Vector2(0.0, 1228.0)).z
	var gap_l: float = pos_2d_to_3d(Vector2(1055.0, 1228.0)).x
	var gap_r: float = pos_2d_to_3d(Vector2(1275.0, 1228.0)).x
	SongPropsBuilder3D.spawn_canal_embankment(zone_env_root, emb_x_min, emb_x_max, emb_z, Vector2(gap_l, gap_r))
	var br_d: Dictionary = TripoWorldLoaderMod.spawn_world_landmark(
		zone_env_root,
		"TingyuStoneArchBridge",
		"arch_stone_arch_bridge",
		pos_2d_to_3d(Vector2(1165.0, 1265.0), -0.36),
		90.0,
		Vector3.ONE,
		{"roof_cutaway_min_y": 99.0, "ground_ao_height": 0.35, "ground_ao_strength": 0.18}
	)
	if bool(br_d.get("ok", false)) and br_d.get("root") is TripoWorldAssetLoader3D:
		var br_node: TripoWorldAssetLoader3D = br_d["root"] as TripoWorldAssetLoader3D
		world_landmarks.append(br_node)
		_register_walkable_surface(br_node, 0.04, pos_2d_to_3d(Vector2(1165.0, 1265.0)).x, 1.15)
	else:
		SongPropsBuilder3D.spawn_stone_arch_bridge(zone_env_root, "TingyuStoneArchBridgeFallback", pos_2d_to_3d(Vector2(1165.0, 1265.0), -0.35))
		var fb_br: Node3D = zone_env_root.get_node_or_null("TingyuStoneArchBridgeFallback") as Node3D
		if fb_br != null:
			_register_walkable_surface(fb_br, 0.04, pos_2d_to_3d(Vector2(1165.0, 1265.0)).x, 1.15)
	SongPropsBuilder3D.spawn_wupeng_boat(zone_env_root, "WupengBoatWest", pos_2d_to_3d(Vector2(436.0, 1335.0), -0.42), rad_to_deg(0.14))
	SongPropsBuilder3D.spawn_wupeng_boat(zone_env_root, "WupengBoatEast", pos_2d_to_3d(Vector2(1618.0, 1335.0), -0.42), rad_to_deg(-0.14))

	# 3. North & South Varied Song-Ming Folk Residences (P1-1 & P2: distinct roof/story/shed/door per house, street-group aligned, daytime unlit)
	SongArchBuilder3D.spawn_song_hall(
		zone_env_root, "FolkHouse_NW1", pos_2d_to_3d(Vector2(438.0, 388.0)),
		Vector3(3.95, 3.32, 2.90), 3.0, 1.30, false, "",
		{"roof_style": "xie_shan", "stories": 2, "addon": "none", "door_offset_x": 0.0}
	)
	SongArchBuilder3D.spawn_song_hall(
		zone_env_root, "FolkHouse_WestMid", pos_2d_to_3d(Vector2(262.0, 692.0)),
		Vector3(3.16, 2.42, 2.72), 3.0, 1.22, false, "",
		{"roof_style": "ying_shan_matou", "stories": 1, "addon": "left_shed", "door_offset_x": 0.22}
	)
	SongArchBuilder3D.spawn_training_ground_pad_3d(zone_env_root, self)
	SongArchBuilder3D.spawn_training_ground_fence_3d(zone_env_root, self)

	var sw_h1: Dictionary = SongArchBuilder3D.spawn_song_hall(
		zone_env_root, "FolkHouse_SW1", pos_2d_to_3d(Vector2(236.0, 1142.0)),
		Vector3(3.15, 2.36, 2.75), -4.5, 1.18, false, "",
		{"roof_style": "xuan_shan", "stories": 1, "addon": "front_awning", "door_offset_x": 0.40}
	)
	roof_occluders.append({"rect_2d": Rect2(108.0, 955.0, 256.0, 180.0), "mat": sw_h1["roof_mat"], "cur_alpha": 1.0})
	var sw_h2: Dictionary = SongArchBuilder3D.spawn_song_hall(
		zone_env_root, "FolkHouse_SW2", pos_2d_to_3d(Vector2(588.0, 1184.0)),
		Vector3(3.60, 3.26, 2.90), -4.5, 1.26, false, "",
		{"roof_style": "ying_shan_matou", "stories": 2, "addon": "none", "door_offset_x": 0.0}
	)
	roof_occluders.append({"rect_2d": Rect2(456.0, 995.0, 264.0, 180.0), "mat": sw_h2["roof_mat"], "cur_alpha": 1.0})
	var sw_h3: Dictionary = SongArchBuilder3D.spawn_song_hall(
		zone_env_root, "FolkHouse_SW3", pos_2d_to_3d(Vector2(936.0, 1226.0)),
		Vector3(3.80, 2.32, 2.78), -4.5, 1.20, false, "",
		{"roof_style": "xuan_shan", "stories": 1, "addon": "left_shed", "door_offset_x": -0.46}
	)
	roof_occluders.append({"rect_2d": Rect2(808.0, 1038.0, 256.0, 180.0), "mat": sw_h3["roof_mat"], "cur_alpha": 1.0})
	var se_h: Dictionary = SongArchBuilder3D.spawn_song_hall(
		zone_env_root, "FolkHouse_SE", pos_2d_to_3d(Vector2(1892.0, 1165.0)),
		Vector3(4.30, 2.62, 3.20), -8.5, 1.34, false, "",
		{"roof_style": "xie_shan", "stories": 1, "addon": "right_shed", "door_offset_x": 0.44}
	)
	roof_occluders.append({"rect_2d": Rect2(1745.0, 978.0, 295.0, 182.0), "mat": se_h["roof_mat"], "cur_alpha": 1.0})

	# 4. Lived-In Thatched Tea Pavilion (lit lantern retained; unreadable edge-on left paifang removed per P2)
	var tea_pav: Dictionary = SongArchBuilder3D.spawn_thatch_pavilion(zone_env_root, "TeaPavilion3D", pos_2d_to_3d(Vector2(576.0, 622.0)), Vector3(3.7, 2.30, 3.1), rad_to_deg(0.16), true, "teahouse")
	var tea_props: MeshInstance3D = SongPropsBuilder3D.spawn_teahouse_interior_props(tea_pav["root"] as Node3D, Vector3.ZERO)
	tea_props.position = Vector3.ZERO

	# 4.5 Wayside Earth Shrine & North Exit Signpost in NE outer zone (P1-2)
	SongArchBuilder3D.spawn_wayside_earth_shrine(zone_env_root, "WaysideEarthShrine3D", pos_2d_to_3d(Vector2(1980.0, 315.0)), 8.0)
	SongArchBuilder3D.spawn_road_signpost(zone_env_root, "NorthExitSignpost3D", pos_2d_to_3d(Vector2(2165.0, 475.0)), -18.0)

	# 5. Gnarled Multi-Branch Ancient Camphor Occluder Tree at (835, 595) + East Weeping Willow + Canal Willow!
	var camphor_d: Dictionary = SongBotanyBuilder3D.spawn_camphor_or_willow_tree(zone_env_root, "AncientCamphorTree3D", pos_2d_to_3d(Vector2(835.0, 595.0)), 1.04, 101, false)
	roof_occluders.append({"rect_2d": Rect2(745.0, 475.0, 185.0, 118.0), "mat": camphor_d["roof_mat"], "cur_alpha": 1.0})
	SongBotanyBuilder3D.spawn_camphor_or_willow_tree(zone_env_root, "EastWillowTree3D", pos_2d_to_3d(Vector2(1818.0, 548.0)), 1.02, 102, true)
	SongBotanyBuilder3D.spawn_camphor_or_willow_tree(zone_env_root, "CanalWillowTree3D", pos_2d_to_3d(Vector2(1388.0, 1168.0)), 0.90, 103, true)

	# 6. Enclosed 济世药庐 Courtyard Compound (Tripo #22 Main Hall + Tiled Walls + Gatehouse + Alchemy Shed + Tripo #21 Tripod Cauldron + Herb Racks!)
	var yh_d: Dictionary = TripoWorldLoaderMod.spawn_world_landmark(
		zone_env_root,
		"YaoluMainHall3D",
		"arch_yaolu_main_hall",
		pos_2d_to_3d(Vector2(1245.0, 485.0)),
		rad_to_deg(0.42),
		Vector3.ONE,
		{"roof_cutaway_min_y": 2.35, "ground_ao_height": 0.48, "ground_ao_strength": 0.24}
	)
	if bool(yh_d.get("ok", false)):
		if yh_d.get("root") is TripoWorldAssetLoader3D:
			world_landmarks.append(yh_d["root"] as TripoWorldAssetLoader3D)
		if yh_d.get("roof_mat") != null:
			roof_occluders.append({"rect_2d": Rect2(1065.0, 320.0, 360.0, 175.0), "mat": yh_d["roof_mat"], "cur_alpha": 1.0})
		SongArchBuilder3D.spawn_contact_shadow_disc_node(zone_env_root, 4.4, 0.72, pos_2d_to_3d(Vector2(1245.0, 485.0)))
	else:
		SongArchBuilder3D.spawn_song_hall(zone_env_root, "YaoluMainHall3D", pos_2d_to_3d(Vector2(1245.0, 485.0)), Vector3(6.2, 3.15, 4.0), rad_to_deg(0.42), 1.68, true, "yaolu")
	var yw0: MeshInstance3D = SongArchBuilder3D.spawn_courtyard_wall(zone_env_root, pos_2d_to_3d(Vector2(916.0, 620.0)), pos_2d_to_3d(Vector2(1118.0, 518.0)), 2.04, false)
	if yw0 != null:
		yw0.name = "YaoluWall_0"
	var yw1: MeshInstance3D = SongArchBuilder3D.spawn_courtyard_wall(zone_env_root, pos_2d_to_3d(Vector2(916.0, 620.0)), pos_2d_to_3d(Vector2(1078.0, 701.0)), 2.04, false)
	if yw1 != null:
		yw1.name = "YaoluWall_1"
	var gate_d: Dictionary = SongArchBuilder3D.spawn_gatehouse_paifang(zone_env_root, "YaoluTimberGatehouse", pos_2d_to_3d(Vector2(1136.0, 730.0)), 4.2, rad_to_deg(-0.46), "yaolu")
	(gate_d["root"] as Node3D).scale = Vector3(0.58, 0.84, 0.78)
	var yw2: MeshInstance3D = SongArchBuilder3D.spawn_courtyard_wall(zone_env_root, pos_2d_to_3d(Vector2(1194.0, 759.0)), pos_2d_to_3d(Vector2(1336.0, 822.0)), 2.04, false)
	if yw2 != null:
		yw2.name = "YaoluWall_2"
	var yw3: MeshInstance3D = SongArchBuilder3D.spawn_courtyard_wall(zone_env_root, pos_2d_to_3d(Vector2(1336.0, 822.0)), pos_2d_to_3d(Vector2(1742.0, 607.0)), 2.04, true)
	if yw3 != null:
		yw3.name = "YaoluWall_3"
	var yw4: MeshInstance3D = SongArchBuilder3D.spawn_courtyard_wall(zone_env_root, pos_2d_to_3d(Vector2(1742.0, 607.0)), pos_2d_to_3d(Vector2(1532.0, 500.0)), 2.04, false)
	if yw4 != null:
		yw4.name = "YaoluWall_4"
	SongArchBuilder3D.spawn_thatch_pavilion(zone_env_root, "YaoluAlchemyPavilion", pos_2d_to_3d(Vector2(1508.0, 560.0)), Vector3(3.4, 2.35, 2.8), rad_to_deg(0.42), false, "")
	var caul_d: Dictionary = TripoWorldLoaderMod.spawn_world_landmark(
		zone_env_root,
		"YaoluBronzeCauldron3D",
		"prop_alchemy_cauldron",
		pos_2d_to_3d(Vector2(1405.0, 636.0)),
		-22.0,
		Vector3(0.72, 0.68, 0.72),
		{"roof_cutaway_min_y": 99.0, "emissive_tint": Color(0.84, 0.42, 0.14), "emissive_strength": 0.40}
	)
	SongArchBuilder3D.spawn_contact_shadow_disc_node(zone_env_root, 0.92, 0.80, pos_2d_to_3d(Vector2(1405.0, 636.0)))
	if bool(caul_d.get("ok", false)) and caul_d.get("root") is TripoWorldAssetLoader3D:
		world_landmarks.append(caul_d["root"] as TripoWorldAssetLoader3D)
	else:
		SongPropsBuilder3D.spawn_archaic_cauldron(zone_env_root, "YaoluBronzeCauldronFallback", pos_2d_to_3d(Vector2(1405.0, 636.0)))
	SongPropsBuilder3D.spawn_herb_drying_rack(zone_env_root, "YaoluHerbDryingRack3D", pos_2d_to_3d(Vector2(1062.0, 616.0)), 24.0)

	# 7. Tripo #20 Carved Seal-Script Spirit Stele (1900, 764) + Lush Multi-Node Bamboo Groves & Garden Rockeries
	var st_town: Dictionary = TripoWorldLoaderMod.spawn_world_landmark(
		zone_env_root,
		"SteleTingyuGate3D",
		"prop_spirit_stele",
		pos_2d_to_3d(Vector2(1900.0, 764.0)),
		-14.0,
		Vector3(0.56, 0.48, 0.56),
		{"roof_cutaway_min_y": 99.0, "emissive_tint": Color(0.24, 0.68, 0.58), "emissive_strength": 0.34}
	)
	SongArchBuilder3D.spawn_contact_shadow_disc_node(zone_env_root, 0.78, 0.78, pos_2d_to_3d(Vector2(1900.0, 764.0)))
	if bool(st_town.get("ok", false)) and st_town.get("root") is TripoWorldAssetLoader3D:
		world_landmarks.append(st_town["root"] as TripoWorldAssetLoader3D)
	else:
		SongPropsBuilder3D.spawn_spirit_stele(zone_env_root, "SteleTingyuGateFallback", pos_2d_to_3d(Vector2(1900.0, 764.0)), true)
	var bpts: Array[Vector2] = [
		Vector2(148.0, 435.0), Vector2(48.0, 1132.0), Vector2(935.0, 365.0), Vector2(1695.0, 420.0),
		Vector2(2152.0, 865.0), Vector2(2148.0, 1165.0), Vector2(1465.0, 1085.0), Vector2(765.0, 520.0),
	]
	for b_idx: int in range(bpts.size()):
		var stem_cnt: int = 5 if b_idx <= 1 else 7
		SongBotanyBuilder3D.spawn_bamboo_grove(zone_env_root, "TownBamboo_%d" % b_idx, pos_2d_to_3d(bpts[b_idx]), stem_cnt, 100 + b_idx)
	SongBotanyBuilder3D.spawn_garden_rockery(zone_env_root, "TownGardenRock1", pos_2d_to_3d(Vector2(1212.0, 1185.0)), 1.05, 401)
	SongBotanyBuilder3D.spawn_garden_rockery(zone_env_root, "TownGardenRock2", pos_2d_to_3d(Vector2(1768.0, 626.0)), 1.0, 402)
	SongBotanyBuilder3D.spawn_garden_rockery(zone_env_root, "TownGardenRock3", pos_2d_to_3d(Vector2(1612.0, 995.0)), 0.95, 403)


var waterfall_mat: ShaderMaterial = null


func _build_qinglan_pass_3d() -> void:
	waterfall_mat = null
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
		Color(0.32, 0.39, 0.40, 1.0),
		Color(0.19, 0.25, 0.27, 1.0),
		Color(0.17, 0.30, 0.24, 1.0),
		0.68
	)

	# 1. Deep misty mountain ravine water + 3-tier foaming cliff waterfall cascade!
	_spawn_water_plane_3d("PassRavineWater3D", Rect2(1280.0, 940.0, 1140.0, 480.0), -3.2, Color(0.08, 0.19, 0.23), Color(0.24, 0.46, 0.48))
	var wf_root: Node3D = SongMountainBuilder3D.spawn_ravine_waterfall(zone_env_root, pos_2d_to_3d(Vector2(1425.0, 962.0), -0.05), 3.25, 2.35)
	if wf_root != null and wf_root.get_child_count() >= 2:
		var wf_wmi: MeshInstance3D = wf_root.get_child(1) as MeshInstance3D
		if wf_wmi != null:
			waterfall_mat = wf_wmi.material_override as ShaderMaterial

	# 2. Cantilevered Mountain Timber Plank Bridges (青石桥台 + 挑梁托木 + 错色桥板 + 桥头风灯，1:1 aligned!)
	SongMountainBuilder3D.spawn_mountain_plank_bridge(zone_env_root, "PassPlankBridgeWest", pos_2d_to_3d(Vector2(992.0, 790.0), 0.02), 4.5, 2.35, -0.32)
	SongMountainBuilder3D.spawn_mountain_plank_bridge(zone_env_root, "PassPlankBridgeEast", pos_2d_to_3d(Vector2(1402.0, 652.0), 0.02), 4.3, 2.25, -0.30)
	_register_walkable_surface(zone_env_root.get_node_or_null("PassPlankBridgeWest") as Node3D, 0.10)
	_register_walkable_surface(zone_env_root.get_node_or_null("PassPlankBridgeEast") as Node3D, 0.10)

	# 3. Dense Mountain Bamboo Sea (>= 12 clusters) + Ancient Camphor Tree at (520, 430) + Mossy Stone Lanterns
	SongBotanyBuilder3D.spawn_camphor_or_willow_tree(zone_env_root, "PassBeastCamphorTree3D", pos_2d_to_3d(Vector2(520.0, 430.0)), 1.08, 250, false)
	var bam_pts: Array[Vector2] = [
		Vector2(205.0, 815.0), Vector2(415.0, 785.0), Vector2(620.0, 560.0), Vector2(885.0, 605.0),
		Vector2(1060.0, 880.0), Vector2(1215.0, 930.0), Vector2(1515.0, 495.0), Vector2(2115.0, 485.0),
		Vector2(340.0, 1120.0), Vector2(740.0, 1080.0), Vector2(1140.0, 520.0), Vector2(1685.0, 455.0),
	]
	for i: int in range(bam_pts.size()):
		SongBotanyBuilder3D.spawn_bamboo_grove(zone_env_root, "PassBambooSea_%d" % i, pos_2d_to_3d(bam_pts[i]), 8, 200 + i)
	SongMountainBuilder3D.spawn_stone_lantern(zone_env_root, "PassTrailLanternWest", pos_2d_to_3d(Vector2(842.0, 868.0)))
	SongMountainBuilder3D.spawn_stone_lantern(zone_env_root, "PassTrailLanternEast", pos_2d_to_3d(Vector2(1545.0, 695.0)))

	# 4. Song-Ming 斧劈皴 Layered Cliff Formations + Cliffside Crooked Pines + Distant Sword Peak & Ornate Chest!
	SongMountainBuilder3D.spawn_fupi_cliff_formation(zone_env_root, "PassLoSCliffRock1", pos_2d_to_3d(Vector2(690.0, 716.0)), Vector3(1.35, 1.85, 1.28), 501, true)
	SongMountainBuilder3D.spawn_fupi_cliff_formation(zone_env_root, "PassLoSCliffRock2", pos_2d_to_3d(Vector2(1220.0, 536.0)), Vector3(1.35, 1.78, 1.28), 502, true)
	SongMountainBuilder3D.spawn_fupi_cliff_formation(zone_env_root, "PassChasmCliff1", pos_2d_to_3d(Vector2(1255.0, 985.0)), Vector3(1.45, 1.55, 1.28), 503, false)
	SongMountainBuilder3D.spawn_fupi_cliff_formation(zone_env_root, "PassChasmCliff2", pos_2d_to_3d(Vector2(1568.0, 935.0)), Vector3(1.52, 1.68, 1.32), 504, true)
	SongMountainBuilder3D.spawn_fupi_cliff_formation(zone_env_root, "PassVistaSwordPeak", pos_2d_to_3d(Vector2(1785.0, 1145.0), -2.4), Vector3(2.35, 3.65, 1.95), 505, true)
	SongMountainBuilder3D.spawn_ornate_treasure_chest(zone_env_root, "PassDistantPeakChest3D", pos_2d_to_3d(Vector2(1776.0, 1088.0), 0.35))

	# 5. Tripo #24 Ruined Mountain Sword-Shrine Compound + Courtyard Wall + Sword Mound + Tripo #20 Spirit Stele
	var rt_d: Dictionary = TripoWorldLoaderMod.spawn_world_landmark(
		zone_env_root,
		"RuinedMountainTemple3D",
		"arch_qinglan_ruined_temple",
		pos_2d_to_3d(Vector2(1890.0, 475.0)),
		rad_to_deg(-0.06),
		Vector3.ONE,
		{"roof_cutaway_min_y": 2.40, "ground_ao_height": 0.52, "ground_ao_strength": 0.26}
	)
	if bool(rt_d.get("ok", false)):
		if rt_d.get("root") is TripoWorldAssetLoader3D:
			world_landmarks.append(rt_d["root"] as TripoWorldAssetLoader3D)
		if rt_d.get("roof_mat") != null:
			roof_occluders.append({"rect_2d": Rect2(1710.0, 310.0, 360.0, 165.0), "mat": rt_d["roof_mat"], "cur_alpha": 1.0})
		SongArchBuilder3D.spawn_contact_shadow_disc_node(zone_env_root, 4.6, 0.76, pos_2d_to_3d(Vector2(1890.0, 475.0)))
	else:
		var temple_d: Dictionary = SongArchBuilder3D.spawn_song_hall(zone_env_root, "RuinedMountainTemple3D", pos_2d_to_3d(Vector2(1890.0, 475.0)), Vector3(6.4, 3.25, 4.2), rad_to_deg(-0.06), 1.72, true, "shanmiao")
		roof_occluders.append({"rect_2d": Rect2(1710.0, 310.0, 360.0, 165.0), "mat": temple_d["roof_mat"], "cur_alpha": 1.0})
	SongArchBuilder3D.spawn_courtyard_wall(zone_env_root, pos_2d_to_3d(Vector2(1610.0, 485.0)), pos_2d_to_3d(Vector2(1695.0, 555.0)), 1.78, false)
	SongMountainBuilder3D.spawn_ancient_sword_mound(zone_env_root, "PassTempleSwordMound3D", pos_2d_to_3d(Vector2(2110.0, 565.0)))
	var st_pass: Dictionary = TripoWorldLoaderMod.spawn_world_landmark(
		zone_env_root,
		"SteleTempleCourtyard3D",
		"prop_spirit_stele",
		pos_2d_to_3d(Vector2(1655.0, 605.0)),
		12.0,
		Vector3.ONE,
		{"roof_cutaway_min_y": 99.0, "emissive_tint": Color(0.24, 0.68, 0.58), "emissive_strength": 0.34}
	)
	SongArchBuilder3D.spawn_contact_shadow_disc_node(zone_env_root, 0.78, 0.78, pos_2d_to_3d(Vector2(1655.0, 605.0)))
	if bool(st_pass.get("ok", false)) and st_pass.get("root") is TripoWorldAssetLoader3D:
		world_landmarks.append(st_pass["root"] as TripoWorldAssetLoader3D)
	else:
		SongPropsBuilder3D.spawn_spirit_stele(zone_env_root, "SteleTempleCourtyardFallback", pos_2d_to_3d(Vector2(1655.0, 605.0)), true)


func _build_cangmu_cave_3d() -> void:
	waterfall_mat = null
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
		Color(0.42, 0.43, 0.36, 1.0),
		Color(0.24, 0.26, 0.22, 1.0),
		Color(0.25, 0.34, 0.22, 1.0),
		0.42
	)

	# 1. Miasma / Spirit Pool in south cavern (1120, 1155)
	_spawn_water_plane_3d("CaveSpiritPool3D", Rect2(960.0, 1095.0, 320.0, 145.0), -0.08, Color(0.18, 0.16, 0.28), Color(0.26, 0.46, 0.44))

	# 2. Braided Glowing Spirit-Vein Banyan Roots (千年盘根灵脉巨木 >= 5) & Carved Cavern Staircases (云纹青石阶)
	var root_pts: Array[Vector2] = [
		Vector2(242.0, 955.0), Vector2(716.0, 382.0), Vector2(1435.0, 488.0), Vector2(1965.0, 356.0), Vector2(2215.0, 685.0),
	]
	for r_i: int in range(root_pts.size()):
		SongCavernBuilder3D.spawn_ancient_banyan_cave_root(zone_env_root, "CaveGnarledRoot_%d" % r_i, pos_2d_to_3d(root_pts[r_i]), 600 + r_i)

	SongCavernBuilder3D.spawn_carved_cavern_staircase(zone_env_root, "CaveMidStoneStairs", pos_2d_to_3d(Vector2(1078.0, 912.0)), 2.8, 3.2, 0.48, -0.62)
	SongCavernBuilder3D.spawn_carved_cavern_staircase(zone_env_root, "CaveAltarStoneStairs", pos_2d_to_3d(Vector2(1485.0, 612.0)), 3.1, 3.6, 0.56, -0.52)
	_register_walkable_surface(zone_env_root.get_node_or_null("CaveMidStoneStairs") as Node3D, 0.10)
	_register_walkable_surface(zone_env_root.get_node_or_null("CaveAltarStoneStairs") as Node3D, 0.10)

	# 3. Wolf King Octagonal Bagua & Broken-Pillar Sovereign Altar at (2025, 545) + Tripo #20 Spirit Steles + Bronze Beast Braziers + Crystal Stalagmites!
	SongCavernBuilder3D.spawn_wolf_sovereign_altar(zone_env_root, pos_2d_to_3d(Vector2(2025.0, 545.0)))
	var st_cm: Dictionary = TripoWorldLoaderMod.spawn_world_landmark(
		zone_env_root,
		"SteleCaveMid3D",
		"prop_spirit_stele",
		pos_2d_to_3d(Vector2(1290.0, 725.0)),
		16.0,
		Vector3.ONE,
		{"roof_cutaway_min_y": 99.0, "emissive_tint": Color(0.24, 0.68, 0.58), "emissive_strength": 0.36}
	)
	if bool(st_cm.get("ok", false)) and st_cm.get("root") is TripoWorldAssetLoader3D:
		world_landmarks.append(st_cm["root"] as TripoWorldAssetLoader3D)
	SongArchBuilder3D.spawn_contact_shadow_disc_node(zone_env_root, 0.78, 0.78, pos_2d_to_3d(Vector2(1290.0, 725.0)))
	var st_wa: Dictionary = TripoWorldLoaderMod.spawn_world_landmark(
		zone_env_root,
		"SteleWolfAltar3D",
		"prop_spirit_stele",
		pos_2d_to_3d(Vector2(1650.0, 505.0)),
		-18.0,
		Vector3.ONE,
		{"roof_cutaway_min_y": 99.0, "emissive_tint": Color(0.24, 0.68, 0.58), "emissive_strength": 0.40}
	)
	if bool(st_wa.get("ok", false)) and st_wa.get("root") is TripoWorldAssetLoader3D:
		world_landmarks.append(st_wa["root"] as TripoWorldAssetLoader3D)
	SongArchBuilder3D.spawn_contact_shadow_disc_node(zone_env_root, 0.78, 0.78, pos_2d_to_3d(Vector2(1650.0, 505.0)))

	var bz_pts: Array[Vector2] = [Vector2(384.0, 995.0), Vector2(598.0, 952.0), Vector2(1832.0, 382.0)]
	for bz_i: int in range(bz_pts.size()):
		SongCavernBuilder3D.spawn_bronze_beast_brazier(zone_env_root, pos_2d_to_3d(bz_pts[bz_i]), "CaveBronzeBrazier_%d" % bz_i)

	var rk_pts: Array[Vector2] = [
		Vector2(360.0, 860.0), Vector2(655.0, 895.0), Vector2(692.0, 616.0),
		Vector2(978.0, 155.0), Vector2(1322.0, 515.0), Vector2(1612.0, 336.0),
		Vector2(1562.0, 928.0), Vector2(2235.0, 355.0),
	]
	for rk_i: int in range(rk_pts.size()):
		SongCavernBuilder3D.spawn_spirit_crystal_stalagmite(zone_env_root, "CaveStalagmite_%d" % rk_i, pos_2d_to_3d(rk_pts[rk_i]), Vector3(1.25, 1.85, 1.25), 700 + rk_i)


func spawn_interactable_prop_3d(id_str: String, kind: String, pos_2d: Vector2) -> void:
	if zone_env_root == null or interactable_3d_map.has(id_str):
		return
	if kind == "stele" or kind == "alchemy" or kind == "water_barrier" or kind == "cliff_vista" or kind == "temple_clash" or kind == "boss_intro":
		return
	var p3: Vector3 = pos_2d_to_3d(pos_2d, 0.0)
	if id_str == "yaolu_shop" and _cur_zone_id == "tingyu_town":
		p3 = pos_2d_to_3d(Vector2(1232.0, 616.0), 0.0)
	var root_n: Node3D = Node3D.new()
	root_n.name = "InteractProp3D_" + id_str
	root_n.position = p3
	if id_str == "yaolu_shop" and _cur_zone_id == "tingyu_town":
		root_n.rotation_degrees.y = -36.0
		root_n.scale = Vector3(0.60, 0.57, 0.60)
	zone_env_root.add_child(root_n)
	interactable_3d_map[id_str] = root_n
	if _headless_mode:
		return

	if kind == "beast_rescue":
		var beast_a: ProceduralActor3D = ProceduralActor3D.new()
		root_n.add_child(beast_a)
		beast_a.setup_character_3d("pet_fire_fox", 0.96)
		beast_a.step_pose_3d(Vector2(0.8, 0.6), "down", 0.5, 0.0, 1, 0.0, 1.0, 0.0)
		if is_painted_backdrop_active():
			_apply_painted_lighting_to_interactable_root(
				root_n,
				true,
				painted_backdrop.get_zone_ambient_color(),
				painted_backdrop.get_zone_shadow_tint(),
				painted_backdrop.get_zone_sun_dir(),
				painted_backdrop.get_ref_chromatic_sat()
			)
		return

	if INTERACTABLE_TRIPO_SLUGS.has(kind):
		var tripo_slug: String = str(INTERACTABLE_TRIPO_SLUGS[kind])
		if TripoWorldLoaderMod.get_packed_scene(tripo_slug) != null:
			var tr_d: Dictionary = TripoWorldLoaderMod.spawn_world_landmark(
				root_n,
				"TripoInteract3D_" + id_str,
				tripo_slug,
				Vector3.ZERO,
				0.0,
				Vector3.ONE,
				{"roof_cutaway_min_y": 99.0}
			)
			if bool(tr_d.get("ok", false)) and tr_d.get("root") is TripoWorldAssetLoader3D:
				world_landmarks.append(tr_d["root"] as TripoWorldAssetLoader3D)
				if painted_backdrop != null and is_instance_valid(painted_backdrop):
					painted_backdrop.register_static_interactable_node(root_n)
					if painted_backdrop.is_active:
						_apply_painted_lighting_to_interactable_root(
							root_n,
							true,
							painted_backdrop.get_zone_ambient_color(),
							painted_backdrop.get_zone_shadow_tint(),
							painted_backdrop.get_zone_sun_dir(),
							painted_backdrop.get_ref_chromatic_sat()
						)
				return

	SongCavernBuilder3D.populate_interactable_prop_3d(root_n, kind)
	if painted_backdrop != null and is_instance_valid(painted_backdrop):
		painted_backdrop.register_static_interactable_node(root_n)


func sample_painted_interactable_id_at(world_pt: Vector2) -> String:
	if painted_backdrop != null and is_instance_valid(painted_backdrop) and painted_backdrop.is_loaded and painted_backdrop.is_active:
		return painted_backdrop.sample_painted_interactable_id_at(world_pt)
	return ""


func sync_painted_interactable_highlights(
	hovered_id: String,
	nearby_id: String,
	alt_active: bool,
	valid_ids: Dictionary
) -> void:
	if painted_backdrop != null and is_instance_valid(painted_backdrop) and painted_backdrop.is_loaded:
		painted_backdrop.set_interactable_highlights(hovered_id, nearby_id, alt_active, valid_ids)
	# Zones 2-3 实景 3D 可交互器物悬停/Alt 玉金边缘灵韵
	for iid_v: Variant in interactable_3d_map.keys():
		var iid: String = str(iid_v)
		var root_p: Node3D = interactable_3d_map[iid] as Node3D
		if root_p == null or not is_instance_valid(root_p):
			continue
		var w_p: float = 0.0
		if valid_ids.has(iid):
			if iid == hovered_id:
				w_p = 0.52
			elif iid == nearby_id:
				w_p = 0.24
			elif alt_active:
				w_p = 0.20
		var stack_p: Array[Node] = [root_p]
		while not stack_p.is_empty():
			var cur_p: Node = stack_p.pop_back() as Node
			for ch_p: Node in cur_p.get_children():
				stack_p.append(ch_p)
			if cur_p is MeshInstance3D:
				var mi_p: MeshInstance3D = cur_p as MeshInstance3D
				var sm_p: ShaderMaterial = mi_p.material_override as ShaderMaterial
				if sm_p == null and mi_p.mesh != null and mi_p.get_surface_override_material_count() > 0:
					sm_p = mi_p.get_surface_override_material(0) as ShaderMaterial
				if sm_p != null and sm_p.shader != null and sm_p.shader.resource_path.ends_with("npr_tripo_world_prop.gdshader"):
					sm_p.set_shader_parameter("spirit_tint", Vector3(0.74, 0.86, 0.62) if iid == hovered_id else Vector3(0.46, 0.78, 0.66))
					sm_p.set_shader_parameter("spirit_tint_w", w_p)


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
	if actor_2d.has_method("enable_3d_stage_mode"):
		actor_2d.call("enable_3d_stage_mode", self)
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


func get_actor_standing_height_px_3d(actor_2d: Node2D) -> float:
	if actor_2d == null or not is_instance_valid(actor_2d):
		return 0.0
	var iid: int = actor_2d.get_instance_id()
	if not actor_3d_map.has(iid):
		return 0.0
	var a3: ProceduralActor3D = actor_3d_map[iid] as ProceduralActor3D
	if a3 == null or not is_instance_valid(a3):
		return 0.0
	var h_m: float = maxf(0.65, a3._standing_height_m)
	return (h_m * COS_PITCH) / METERS_PER_PX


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
		var sm_v: Variant = actor_2d.get("base_scale_mult")
		var eff_sm: float = float(sm_v) if ((sm_v is float or sm_v is int) and float(sm_v) > 0.05) else (1.55 if bool(actor_2d.get("is_boss")) else 1.0)
		ensure_actor_3d(actor_2d, eff_sm)
	var a3: ProceduralActor3D = actor_3d_map[iid] as ProceduralActor3D
	if not is_instance_valid(a3):
		return
	a3.visible = actor_2d.visible and alpha_val > 0.001
	if not a3.visible:
		return
	var vis_off: Vector2 = actor_2d.call("get_visual_root_offset_2d") as Vector2 if actor_2d.has_method("get_visual_root_offset_2d") else Vector2.ZERO
	var eff_p2: Vector2 = actor_2d.position + vis_off
	a3.position = pos_2d_to_3d(eff_p2, sample_ground_height(eff_p2))
	a3.set_orbit_sword_count(orbit_swords)
	if CampaignState != null and CampaignState.party_members.has(a3.sprite_id):
		var pm_eq_d: Dictionary = CampaignState.party_members[a3.sprite_id] as Dictionary
		var eq_m: Variant = pm_eq_d.get("equipped", null)
		if eq_m is Dictionary:
			a3.apply_equipment_visuals(eq_m as Dictionary)
	var fdir_v: Variant = actor_2d.get("facing_dir")
	var fdir: Vector2 = (fdir_v as Vector2) if (fdir_v is Vector2) else Vector2(1.0, 0.5)
	var astate: String = str(actor_2d.get("_anim_state"))
	var eff_alpha_3d: float = alpha_val
	if astate == "down" and str(actor_2d.get("faction")) == "enemy" and actor_2d.get("alive") != null and not bool(actor_2d.get("alive")):
		astate = "death"
		var dd_3d: float = float(actor_2d.get("_death_dissolve"))
		eff_alpha_3d = 1.0 if dd_3d < 0.50 else clampf(1.0 - ((dd_3d - 0.50) / 0.65), 0.0, 1.0)
	var atimer: float = float(actor_2d.get("_anim_timer"))
	var occ_a: float = float(actor_2d.get("occlusion_silhouette_alpha"))
	if a3.sprite_id == "gu_changqing":
		var has_gaze: bool = false
		var best_d2: float = 18.0
		var best_pos3: Vector3 = Vector3.ZERO
		for other_k: Variant in actor_3d_map.keys():
			var other_id: int = int(other_k)
			if other_id == iid:
				continue
			var other_obj: Object = instance_from_id(other_id)
			var other_a3: ProceduralActor3D = actor_3d_map[other_k] as ProceduralActor3D
			if not (is_instance_valid(other_obj) and other_obj is Node2D and is_instance_valid(other_a3) and other_a3.visible):
				continue
			var on2d: Node2D = other_obj as Node2D
			var is_tgt: bool = bool(on2d.get("is_targeted"))
			var d2: float = a3.position.distance_squared_to(other_a3.position)
			if is_tgt:
				best_pos3 = other_a3.position + Vector3(0.0, 1.38, 0.0)
				has_gaze = true
				break
			elif (not NotifyHub.combat_active) and d2 < best_d2 and d2 > 0.25:
				best_d2 = d2
				best_pos3 = other_a3.position + Vector3(0.0, 1.48, 0.0)
				has_gaze = true
		a3.set_gaze_target_world(best_pos3, has_gaze)
	elif str(actor_2d.get("faction")) == "npc" or a3.sprite_id.begins_with("npc_"):
		var npc_gaze: bool = false
		var npc_gaze_p3: Vector3 = Vector3.ZERO
		var near_gu_talk: bool = false
		for other_k2: Variant in actor_3d_map.keys():
			var other_a3_n: ProceduralActor3D = actor_3d_map[other_k2] as ProceduralActor3D
			if not (is_instance_valid(other_a3_n) and other_a3_n.visible):
				continue
			if other_a3_n.sprite_id == "gu_changqing":
				var d2_n: float = a3.position.distance_squared_to(other_a3_n.position)
				if d2_n <= 30.25 and d2_n > 0.16:
					npc_gaze = true
					npc_gaze_p3 = other_a3_n.position + Vector3(0.0, 1.54, 0.0)
					near_gu_talk = (d2_n <= 18.0)
				break
		a3.set_gaze_target_world(npc_gaze_p3, npc_gaze)
		var bark_on: bool = actor_2d.has_method("has_active_bark") and bool(actor_2d.call("has_active_bark"))
		var dlg_on: bool = (InputRouter != null and InputRouter.current_mode == InputRouter.MODE_DIALOGUE and near_gu_talk)
		a3.set_npc_talking(bark_on or dlg_on)

	var hit_tint_v: Variant = actor_2d.get("hit_flash_tint_color")
	var hit_dir_v: Variant = actor_2d.get("last_hit_dir_2d")
	var hit_tint: Color = (hit_tint_v as Color) if (hit_tint_v is Color) else Color(0.42, 0.68, 0.70, 1.0)
	var hit_dir2: Vector2 = (hit_dir_v as Vector2) if (hit_dir_v is Vector2) else Vector2(0.0, 1.0)
	a3.set_hit_feedback_context(hit_tint, hit_dir2)

	# TA-11 ③: 同步角色护盾/五行母印/破绽微弱状态灵韵（克制边缘光，零霓虹）
	var stag_t: float = float(actor_2d.get("stagger_timer")) if actor_2d.get("stagger_timer") != null else 0.0
	var seal_elem: String = str(actor_2d.get("mother_seal_element")) if actor_2d.get("mother_seal_element") != null else ""
	var seal_t: float = float(actor_2d.get("mother_seal_timer")) if actor_2d.get("mother_seal_timer") != null else 0.0
	var sh_v: float = float(actor_2d.get("shield")) if actor_2d.get("shield") != null else 0.0
	var is_hov_3d: bool = bool(actor_2d.get("is_hovered")) if actor_2d.get("is_hovered") != null else false
	var fac_3d: String = str(actor_2d.get("faction")) if actor_2d.get("faction") != null else ""
	if stag_t > 0.01:
		a3.set_status_aura(Color(0.84, 0.62, 0.34, 1.0), 0.34)
	elif seal_elem != "" and seal_t > 0.01:
		var spal: Dictionary = CombatVfxBuilder3D.get_element_mineral_palette(seal_elem)
		a3.set_status_aura(spal["edge"] as Color, 0.28)
	elif sh_v > 0.5:
		a3.set_status_aura(Color(0.36, 0.68, 0.58, 1.0), 0.24)
	elif is_hov_3d:
		if fac_3d == "enemy":
			a3.set_status_aura(Color(0.86, 0.38, 0.28, 1.0), 0.32)
		else:
			a3.set_status_aura(Color(0.88, 0.78, 0.48, 1.0), 0.38)
	else:
		a3.set_status_aura(Color(0.35, 0.65, 0.58, 1.0), 0.0)

	a3.step_pose_3d(
		fdir,
		astate,
		atimer,
		combat_delta,
		combo_stage,
		hit_flash_ratio,
		eff_alpha_3d,
		occ_a
	)

	# AB-20: 实体护盾三维菲涅尔灵罩（凡 shield > 0.5 自动包覆半透明玉金/矿彩半球罩，破盾或脱盾立即隐去）
	if not _headless_mode and vfx_root_3d != null:
		var is_alive_sh: bool = true if actor_2d.get("alive") == null else bool(actor_2d.get("alive"))
		var sh_elem: String = str(actor_2d.get("shield_element")) if actor_2d.get("shield_element") != null else "wood"
		if sh_elem == "" or sh_elem == "none":
			sh_elem = "wood"
		if sh_v > 0.5 and a3.visible and is_alive_sh:
			var sd_rec: Dictionary = _actor_shield_domes.get(iid, {}) as Dictionary
			var sd_node: MeshInstance3D = sd_rec.get("node", null) as MeshInstance3D
			var sd_mat: ShaderMaterial = sd_rec.get("mat", null) as ShaderMaterial
			if sd_node == null or not is_instance_valid(sd_node):
				sd_node = MeshInstance3D.new()
				sd_node.name = "ActiveShieldDome_" + str(iid)
				sd_node.layers = 1
				sd_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				sd_node.mesh = CombatVfxBuilder3D.get_shield_dome_mesh()
				sd_mat = CombatVfxBuilder3D.make_shield_dome_material(sh_elem, "vfx_cast_bagua_jade.png", 0.62)
				sd_node.material_override = sd_mat
				vfx_root_3d.add_child(sd_node)
				sd_rec = {"node": sd_node, "mat": sd_mat, "elem": sh_elem}
				_actor_shield_domes[iid] = sd_rec
			elif str(sd_rec.get("elem", "")) != sh_elem and sd_mat != null:
				var spal_sh: Dictionary = CombatVfxBuilder3D.get_element_mineral_palette(sh_elem)
				sd_mat.set_shader_parameter("core_col", spal_sh["core"] as Color)
				sd_mat.set_shader_parameter("mineral_col", spal_sh["edge"] as Color)
				sd_mat.set_shader_parameter("ink_col", spal_sh["ink"] as Color)
				sd_rec["elem"] = sh_elem
			var dome_r: float = clampf(a3._standing_height_m * 0.64, 0.92, 1.85)
			var dome_h: float = clampf(a3._standing_height_m * 1.12, 1.45, 2.65)
			sd_node.position = a3.position + Vector3(0.0, 0.04, 0.0)
			sd_node.scale = Vector3(dome_r, dome_h, dome_r)
			sd_node.rotation.y = _anim_clock * 0.55
			if sd_mat != null:
				sd_mat.set_shader_parameter("progress", 0.25)
				sd_mat.set_shader_parameter("time_sec", _anim_clock)
			sd_node.visible = true
		elif _actor_shield_domes.has(iid):
			var sd_hide: MeshInstance3D = (_actor_shield_domes[iid] as Dictionary).get("node", null) as MeshInstance3D
			if is_instance_valid(sd_hide):
				sd_hide.visible = false

	# TA-11 ②: 实采样 3D 武器剑尖-剑柄拖尾丝带（受 combat_delta 驱动，Space 战术凝时与 Hitstop 100% 定格，支持五行技能动态变色）
	if not _headless_mode and vfx_root_3d != null and (a3.sprite_id == "gu_changqing" or a3.sprite_id == "pei_zhao" or a3.sprite_id == "enemy_rogue_cultivator"):
		var trail: WeaponTrailMod = _weapon_trails.get(iid, null) as WeaponTrailMod
		if trail == null or not is_instance_valid(trail):
			trail = WeaponTrailMod.new()
			trail.name = "WeaponTrail_" + a3.sprite_id + "_" + str(iid)
			vfx_root_3d.add_child(trail)
			_weapon_trails[iid] = trail
		var is_swing: bool = (
			astate == "attack_1"
			or astate == "attack_2"
			or astate == "attack_3"
			or astate == "slash"
			or astate == "skill_slash"
			or astate == "skill_thrust"
			or astate == "sword_qi_release"
			or astate == "skill_cleave"
			or astate == "skill_sweep"
			or astate == "sword_seal_snap"
			or astate == "skill_ult"
			or astate == "pei_slash"
			or astate == "pei_heavy"
			or astate == "pei_thrust"
			or astate == "pei_flurry"
			or astate == "pei_whirl"
			or astate == "pei_blaze_slash"
			or astate == "pei_sky_pierce"
			or astate == "pei_assist_slam"
			or astate == "pei_seal_snap"
			or astate == "pei_starfall_ult"
			or astate == "rogue_ambush_strike"
			or astate == "assist_slam"
			or astate == "heavy_cleave"
		)
		var in_strike_arc: bool = false
		if is_swing:
			var t_info: Dictionary = AnimClipTiming.get_role_action_timing(a3.sprite_id, astate, combo_stage)
			var vis_d_t: float = maxf(0.18, float(t_info.get("visual_duration", 0.60)))
			var cu_t: float = clampf(float(t_info.get("contact_u", 0.32)), 0.10, 0.85)
			var norm_t: float = clampf(atimer / vis_d_t, 0.0, 1.0)
			if astate == "pei_flurry" or astate == "pei_whirl" or astate == "skill_ult" or astate == "pei_starfall_ult":
				in_strike_arc = (norm_t >= maxf(0.06, cu_t - 0.14) and norm_t <= minf(0.84, cu_t + 0.42))
			else:
				in_strike_arc = (norm_t >= maxf(0.04, cu_t - 0.14) and norm_t <= minf(0.86, cu_t + 0.15))
		var wpts: Dictionary = a3.get_weapon_ribbon_points_3d()
		var dyn_elem: String = str(actor_2d.get("active_trail_element")) if actor_2d.get("active_trail_element") != null else ""
		var t_elem: String = dyn_elem if (dyn_elem != "" and dyn_elem != "none") else ("gold_assist" if a3.sprite_id == "pei_zhao" else ("miasma" if a3.sprite_id == "enemy_rogue_cultivator" else "metal"))
		trail.step_trail(
			combat_delta,
			in_strike_arc and bool(wpts.get("valid", false)),
			wpts.get("grip", Vector3.ZERO) as Vector3,
			wpts.get("tip", Vector3.ZERO) as Vector3,
			t_elem
		)


func trigger_actor_shudder_3d(actor_2d: Node2D, hit_dir_2d: Vector2, dur_sec: float = 0.18) -> void:
	if actor_2d == null:
		return
	var a3: ProceduralActor3D = actor_3d_map.get(actor_2d.get_instance_id(), null) as ProceduralActor3D
	if a3 != null and is_instance_valid(a3):
		a3.trigger_upper_body_shudder_2d(hit_dir_2d, dur_sec)


func get_actor_socket_2d(actor_2d: Node2D, slot: String) -> Vector2:
	if actor_2d != null:
		var a3: ProceduralActor3D = actor_3d_map.get(actor_2d.get_instance_id(), null) as ProceduralActor3D
		if a3 != null and is_instance_valid(a3) and a3.is_inside_tree():
			if slot == "weapon" or slot == "mouth":
				if a3.weapon_tip_marker != null and is_instance_valid(a3.weapon_tip_marker) and a3.weapon_tip_marker.is_inside_tree():
					var p_tip: Vector3 = a3.weapon_tip_marker.global_position
					if slot == "weapon":
						var fd_v: Variant = actor_2d.get("facing_dir")
						var fd2: Vector2 = (fd_v as Vector2) if (fd_v is Vector2 and (fd_v as Vector2).length_squared() > 0.001) else Vector2(1.0, 0.35)
						var tgt_yaw: float = GroundMetric.yaw_from_2d(fd2)
						var local_off: Vector3 = a3.global_transform.affine_inverse() * p_tip
						var yaw_err: float = absf(wrapf(tgt_yaw - a3.rotation.y, -PI, PI))
						if local_off.z < 0.08 or yaw_err > 0.25:
							var fwd_local := Vector3(clampf(local_off.x, -0.35, 0.35), maxf(1.05, local_off.y), maxf(0.68, absf(local_off.z)))
							p_tip = a3.global_position + Basis(Vector3.UP, tgt_yaw) * fwd_local
					return pos_3d_to_2d(p_tip)
			elif slot == "chest" or slot == "cast":
				if a3.chest_vfx_marker != null and is_instance_valid(a3.chest_vfx_marker) and a3.chest_vfx_marker.is_inside_tree():
					var p_ch: Vector3 = a3.chest_vfx_marker.global_position
					if slot == "cast":
						p_ch += a3.global_transform.basis.z * 0.22 + Vector3(0.0, 0.08, 0.0)
					return pos_3d_to_2d(p_ch)
			elif slot == "overhead":
				var top_h: float = maxf(0.9, a3._standing_height_m) + 0.18
				return pos_3d_to_2d(a3.global_position + Vector3(0.0, top_h, 0.0))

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


func trigger_skill_light_pulse(pos_2d: Vector2, element: String = "metal", intensity: float = 1.0, radius_m: float = 4.8, duration: float = 0.38) -> void:
	var pal: Dictionary = CombatVfxBuilder3D.get_element_mineral_palette(element)
	var rgb: Vector3 = (pal["light_rgb"] as Vector3) * clampf(intensity, 0.25, 1.25)
	rgb = Vector3(clampf(rgb.x, -0.18, 0.18), clampf(rgb.y, -0.18, 0.18), clampf(rgb.z, -0.18, 0.18))
	if _skill_light_pulses.size() >= 10:
		_skill_light_pulses.pop_front()
	_skill_light_pulses.append({
		"pos_3d": pos_2d_to_3d(pos_2d, sample_ground_height(pos_2d) + 0.85),
		"rgb": rgb,
		"radius_m": maxf(1.5, radius_m),
		"age": 0.0,
		"dur": maxf(0.12, duration),
	})


func _sync_ground_decals_3d() -> void:
	if ground_decals_root_3d == null or _ground_decal_pool.is_empty():
		return
	if _bound_ground_vfx == null or not is_instance_valid(_bound_ground_vfx):
		var p_node: Node = get_parent()
		if p_node != null:
			var gv: Variant = p_node.get("_ground_vfx")
			if gv is Node:
				_bound_ground_vfx = gv as Node
	if _bound_ground_vfx == null or not is_instance_valid(_bound_ground_vfx) or _headless_mode:
		for slot_h: Dictionary in _ground_decal_pool:
			var nh: MeshInstance3D = slot_h["node"] as MeshInstance3D
			if is_instance_valid(nh):
				nh.visible = false
		return

	var cursor: int = 0
	var max_slots: int = _ground_decal_pool.size()

	# 1) 同步施法八卦阵盘、青囊回春玉莲、五行残印与火莲焦坑（全部位于地面 y + 0.032~0.038m，角色脚下）
	var g_arrays_v: Variant = _bound_ground_vfx.get("_ground_arrays")
	if g_arrays_v is Array:
		var cast_bagua_tex: Texture2D = CombatVfxBuilder3D.get_vfx_texture("vfx_cast_bagua_jade.png")
		var heal_lotus_tex: Texture2D = CombatVfxBuilder3D.get_vfx_texture("vfx_wood_healing_lotus.png")
		var ring_ink_tex: Texture2D = CombatVfxBuilder3D.get_vfx_texture("vfx_shockwave_ink_ring.png")
		var fire_crater_tex: Texture2D = CombatVfxBuilder3D.get_vfx_texture("vfx_fire_lotus_crater.png")
		for ga_v: Variant in (g_arrays_v as Array):
			if cursor >= max_slots or not (ga_v is Dictionary):
				break
			var ga: Dictionary = ga_v as Dictionary
			var g_kind: String = str(ga.get("kind", "cast_bagua"))
			var g_pos: Vector2 = ga.get("pos", Vector2.ZERO) as Vector2
			var g_rad_px: float = float(ga.get("radius", 84.0))
			var g_el: float = float(ga.get("elapsed", 0.0))
			var g_dur: float = maxf(0.15, float(ga.get("duration", 0.72)))
			var gt: float = clampf(g_el / g_dur, 0.0, 1.0)
			var g_col: Color = ga.get("col", Color.WHITE) as Color
			var r_dir: float = float(ga.get("rot_dir", 1.0))
			var gy: float = sample_ground_height(g_pos)

			if g_kind == "cast_bagua":
				var bloom: float = clampf(gt / 0.22, 0.0, 1.0)
				var fade_g: float = pow(1.0 - gt, 0.72)
				var rad_m: float = maxf(0.35, g_rad_px * lerpf(0.58, 1.08, bloom) * METERS_PER_PX)
				_config_ground_decal_slot(cursor, 2, g_pos, gy + 0.032, rad_m, -g_el * 1.65 * r_dir, cast_bagua_tex, g_col, Color(0.84, 0.88, 0.80, 1.0), Color(0.10, 0.16, 0.16, 1.0), gt, 0.83, 0.0, clampf(fade_g * g_col.a, 0.0, 0.90))
				cursor += 1
			elif g_kind == "heal_lotus":
				var bloom_l: float = clampf(gt / 0.18, 0.0, 1.0)
				var fade_l: float = 1.0 if gt < 0.72 else clampf((1.0 - gt) / 0.28, 0.0, 1.0)
				var pulse_l: float = 0.96 + 0.05 * sin(g_el * 4.2)
				var outer_m: float = maxf(0.45, g_rad_px * 1.08 * bloom_l * METERS_PER_PX)
				_config_ground_decal_slot(cursor, 2, g_pos, gy + 0.031, outer_m, -g_el * 0.75, cast_bagua_tex, Color(0.72, 0.92, 0.80, 0.56), Color(0.84, 0.92, 0.86, 1.0), Color(0.08, 0.18, 0.14, 1.0), gt, 0.83, 0.0, clampf(0.56 * fade_l, 0.0, 0.88))
				cursor += 1
				if cursor < max_slots:
					var inner_m: float = maxf(0.40, g_rad_px * 0.94 * bloom_l * pulse_l * METERS_PER_PX)
					_config_ground_decal_slot(cursor, 2, g_pos, gy + 0.037, inner_m, g_el * 0.22, heal_lotus_tex, Color(0.86, 0.94, 0.88, 0.90), Color(0.86, 0.94, 0.88, 1.0), Color(0.08, 0.18, 0.14, 1.0), gt, 0.83, 0.0, clampf(0.88 * fade_l, 0.0, 0.90))
					cursor += 1
			elif g_kind == "imprint_seal":
				var fade_i: float = pow(1.0 - gt, 0.90)
				var rad_i: float = maxf(0.40, g_rad_px * METERS_PER_PX)
				_config_ground_decal_slot(cursor, 2, g_pos, gy + 0.031, rad_i, -g_el * 0.25 * r_dir, ring_ink_tex, g_col, g_col, Color(0.10, 0.12, 0.14, 1.0), gt, 0.83, 0.0, clampf(fade_i * g_col.a, 0.0, 0.85))
				cursor += 1
				if cursor < max_slots and cast_bagua_tex != null:
					_config_ground_decal_slot(cursor, 2, g_pos, gy + 0.034, rad_i * 0.74, g_el * 0.35, cast_bagua_tex, g_col, g_col, Color(0.10, 0.12, 0.14, 1.0), gt, 0.83, 0.0, clampf(fade_i * g_col.a * 0.56, 0.0, 0.80))
					cursor += 1
			elif g_kind == "fire_lotus_crater":
				var bloom_fc: float = clampf(gt / 0.14, 0.0, 1.0)
				var fade_fc: float = 1.0 if gt < 0.55 else pow(clampf((1.0 - gt) / 0.45, 0.0, 1.0), 0.85)
				var rad_fc: float = maxf(0.45, g_rad_px * 0.98 * lerpf(0.62, 1.04, bloom_fc) * METERS_PER_PX)
				_config_ground_decal_slot(cursor, 2, g_pos, gy + 0.036, rad_fc, 0.0, fire_crater_tex, Color(0.92, 0.84, 0.76, 0.92), Color(0.84, 0.54, 0.34, 1.0), Color(0.18, 0.08, 0.06, 1.0), gt, 0.83, 0.0, clampf(0.90 * fade_fc, 0.0, 0.92))
				cursor += 1

	# 2) 同步敌方地面危招八卦圆环与裂爪扇形预警（y + 0.035m，严格位于角色双脚之下、深度测试开启）
	var teles_v: Variant = _bound_ground_vfx.get("active_telegraphs")
	if teles_v is Array:
		var bagua_tele_tex: Texture2D = CombatVfxBuilder3D.get_vfx_texture("vfx_bagua_telegraph.png")
		var claw_cone_tex: Texture2D = CombatVfxBuilder3D.get_vfx_texture("vfx_claw_marks_cone.png")
		for tele_v: Variant in (teles_v as Array):
			if cursor >= max_slots or not (tele_v is Dictionary):
				break
			var tele: Dictionary = tele_v as Dictionary
			var kind: String = str(tele.get("type", "circle"))
			var orig: Vector2 = tele.get("origin", Vector2.ZERO) as Vector2
			var rad_px: float = float(tele.get("radius", 140.0))
			var rad_m: float = maxf(0.45, rad_px * METERS_PER_PX)
			var prog: float = clampf(float(tele.get("progress", 0.0)), 0.0, 1.0)
			var intr: float = 1.0 if bool(tele.get("interruptible", false)) else 0.0
			var ty: float = sample_ground_height(orig) + 0.035
			if kind == "cone":
				var cdir: Vector2 = (tele.get("dir", Vector2.RIGHT) as Vector2).normalized()
				var yaw_c: float = GroundMetric.yaw_from_2d(cdir)
				var half_rad: float = deg_to_rad(clampf(float(tele.get("angle_deg", 95.0)), 12.0, 320.0) * 0.5)
				_config_ground_decal_slot(cursor, 1, orig, ty, rad_m, yaw_c, claw_cone_tex, Color(0.76, 0.30, 0.23, 0.92), Color(0.88, 0.64, 0.38, 0.88), Color(0.14, 0.07, 0.06, 0.86), prog, half_rad, intr, 0.92)
			else:
				_config_ground_decal_slot(cursor, 0, orig, ty, rad_m, 0.0, bagua_tele_tex, Color(0.74, 0.29, 0.22, 0.90), Color(0.86, 0.68, 0.36, 0.88), Color(0.14, 0.08, 0.07, 0.84), prog, 0.83, intr, 0.90)
			cursor += 1

	# 3) 同步右键青玉灵泉水波（实时驱动，Space 战术凝时下亦在 3D 地面灵动绽放）
	var ripples_v: Variant = _bound_ground_vfx.get("_move_ripples")
	if ripples_v is Array:
		var jade_rip_tex: Texture2D = CombatVfxBuilder3D.get_vfx_texture("res://assets/ui/icons/casket_jade_ripple.png")
		for rp_v: Variant in (ripples_v as Array):
			if cursor >= max_slots or not (rp_v is Dictionary):
				break
			var rp: Dictionary = rp_v as Dictionary
			var r_pos: Vector2 = rp.get("pos", Vector2.ZERO) as Vector2
			var r_t: float = clampf(float(rp.get("elapsed", 0.0)) / maxf(0.05, float(rp.get("duration", 0.52))), 0.0, 1.0)
			var ry: float = sample_ground_height(r_pos) + 0.040
			_config_ground_decal_slot(cursor, 3, r_pos, ry, 44.0 * METERS_PER_PX, 0.0, jade_rip_tex, Color(0.42, 0.78, 0.68, 0.92), Color(0.88, 0.94, 0.90, 0.94), Color(0.08, 0.18, 0.16, 0.84), r_t, 0.83, 0.0, 0.92)
			cursor += 1

	# 4) AB-20: 同步敌方脚下实时旋转【五行母印】贴地八卦阵纹，一眼识别木生火/火生土/土生金/金生水/水生木引爆窗口
	var seal_bagua_tex: Texture2D = CombatVfxBuilder3D.get_vfx_texture("vfx_cast_bagua_jade.png")
	if seal_bagua_tex != null:
		for iid_ms: Variant in actor_3d_map.keys():
			if cursor >= max_slots:
				break
			var a3_ms: ProceduralActor3D = actor_3d_map[iid_ms] as ProceduralActor3D
			if not is_instance_valid(a3_ms) or not a3_ms.visible:
				continue
			var obj_ms: Object = instance_from_id(int(iid_ms))
			if not is_instance_valid(obj_ms) or not (obj_ms is Node2D):
				continue
			var n2_ms: Node2D = obj_ms as Node2D
			if str(n2_ms.get("faction")) != "enemy" or not bool(n2_ms.get("alive")):
				continue
			var ms_elem: String = str(n2_ms.get("mother_seal_element"))
			var ms_timer: float = float(n2_ms.get("mother_seal_timer"))
			if ms_elem == "" or ms_elem == "none" or ms_timer <= 0.02:
				continue
			var ms_pal: Dictionary = CombatVfxBuilder3D.get_element_mineral_palette(ms_elem)
			var ms_col: Color = (ms_pal["edge"] as Color).lerp(ms_pal["core"] as Color, 0.32)
			var ms_pulse: float = 0.78 + 0.16 * sin(_anim_clock * 5.2)
			var ms_fade: float = clampf(ms_timer / 1.2, 0.25, 1.0)
			var ms_rad_m: float = clampf(a3_ms._standing_height_m * 0.72, 0.95, 2.25)
			var ms_y: float = sample_ground_height(n2_ms.position) + 0.036
			_config_ground_decal_slot(cursor, 2, n2_ms.position, ms_y, ms_rad_m, _anim_clock * 1.15, seal_bagua_tex, Color(ms_col.r, ms_col.g, ms_col.b, 0.90), ms_pal["core"] as Color, ms_pal["ink"] as Color, 0.0, 0.83, 0.0, ms_pulse * ms_fade)
			cursor += 1

	# 5) UX-10 / TA-15: 角色 3D 脚底选定/框选/锁定/悬停阵环（严格贴地 y + 0.026m，位于靴底之下零压小腿！）
	var combat_live: bool = (NotifyHub != null and bool(NotifyHub.combat_active))
	for iid_r: Variant in actor_3d_map.keys():
		if cursor >= max_slots:
			break
		var a3_r: ProceduralActor3D = actor_3d_map[iid_r] as ProceduralActor3D
		if not is_instance_valid(a3_r) or not a3_r.visible:
			continue
		var obj_r: Object = instance_from_id(int(iid_r))
		if not is_instance_valid(obj_r) or not (obj_r is Node2D):
			continue
		var n2_r: Node2D = obj_r as Node2D
		if bool(n2_r.get("is_assist_standby")):
			continue
		var fac_r: String = str(n2_r.get("faction"))
		var alive_r: bool = true if n2_r.get("alive") == null else bool(n2_r.get("alive"))
		if not alive_r and fac_r == "enemy":
			continue
		var is_ctrl_r: bool = bool(n2_r.get("is_controlled"))
		var is_box_r: bool = bool(n2_r.get("is_box_selected"))
		var is_tgt_r: bool = bool(n2_r.get("is_targeted"))
		var is_hov_r: bool = bool(n2_r.get("is_hovered"))
		var has_wp_r: bool = bool(n2_r.get("has_move_waypoint"))
		var is_boss_r: bool = bool(n2_r.get("is_boss"))

		var show_ring: bool = false
		var r_pri: Color = Color(0.36, 0.78, 0.66, 0.90)
		var r_acc: Color = Color(0.84, 0.92, 0.86, 0.92)
		var r_ink: Color = Color(0.08, 0.14, 0.12, 0.85)
		var r_nibs: float = 0.0
		var r_op: float = 0.72
		var r_scale: float = 1.0

		if is_ctrl_r and (combat_live or has_wp_r):
			show_ring = true
			r_pri = Color(0.34, 0.76, 0.65, 0.92)
			r_acc = Color(0.86, 0.76, 0.44, 0.94)
			r_nibs = 1.0
			r_op = 0.74
		elif is_box_r:
			show_ring = true
			r_pri = Color(0.46, 0.84, 0.74, 0.92)
			r_acc = Color(0.88, 0.94, 0.90, 0.94)
			r_nibs = 1.0
			r_op = 0.78
		elif is_tgt_r and fac_r == "enemy":
			show_ring = true
			r_pri = Color(0.82, 0.28, 0.22, 0.94)
			r_acc = Color(0.92, 0.74, 0.40, 0.94)
			r_ink = Color(0.16, 0.06, 0.05, 0.88)
			r_nibs = 1.0
			r_op = 0.76 + 0.14 * sin(_anim_clock * 5.8)
			r_scale = 1.08
		elif is_hov_r:
			show_ring = true
			r_pri = Color(0.84, 0.72, 0.42, 0.90)
			r_acc = Color(0.94, 0.88, 0.70, 0.90)
			r_op = 0.64

		if show_ring:
			var rad_r_m: float = (1.92 if is_boss_r else clampf(a3_r._standing_height_m * 0.34, 0.50, 0.86)) * r_scale
			var gy_r: float = sample_ground_height(n2_r.position) + 0.026
			_config_ground_decal_slot(cursor, 4, n2_r.position, gy_r, rad_r_m, 0.0, null, r_pri, r_acc, r_ink, 0.0, 0.83, r_nibs, r_op)
			cursor += 1

	while cursor < max_slots:
		var rest_n: MeshInstance3D = _ground_decal_pool[cursor]["node"] as MeshInstance3D
		if is_instance_valid(rest_n):
			rest_n.visible = false
		cursor += 1


func _config_ground_decal_slot(
	idx: int,
	mode_id: int,
	pos_2d: Vector2,
	height_m: float,
	radius_m: float,
	yaw_rad: float,
	tex: Texture2D,
	p_col: Color,
	a_col: Color,
	i_col: Color,
	prog: float,
	cone_half: float,
	intr_f: float,
	opac: float
) -> void:
	var slot: Dictionary = _ground_decal_pool[idx]
	var mi: MeshInstance3D = slot["node"] as MeshInstance3D
	var dmat: ShaderMaterial = slot["mat"] as ShaderMaterial
	if not is_instance_valid(mi) or dmat == null:
		return
	mi.position = pos_2d_to_3d(pos_2d, height_m)
	mi.rotation = Vector3(0.0, yaw_rad, 0.0)
	mi.scale = Vector3(radius_m, 1.0, radius_m)
	dmat.set_shader_parameter("decal_mode", mode_id)
	dmat.set_shader_parameter("use_tex", tex != null)
	if tex != null:
		dmat.set_shader_parameter("decal_tex", tex)
	dmat.set_shader_parameter("primary_col", p_col)
	dmat.set_shader_parameter("accent_col", a_col)
	dmat.set_shader_parameter("ink_col", i_col)
	dmat.set_shader_parameter("progress", prog)
	dmat.set_shader_parameter("cone_half_rad", cone_half)
	dmat.set_shader_parameter("interruptible", intr_f)
	dmat.set_shader_parameter("opacity", opac)
	dmat.set_shader_parameter("time_sec", _anim_clock)
	mi.visible = true


func spawn_slash_arc_3d(origin_2d: Vector2, dir_2d: Vector2, stage_idx: int, element: String = "metal", caster_actor: Node2D = null) -> void:
	total_slashes_spawned += 1
	if vfx_root_3d == null or _headless_mode:
		return
	var pal: Dictionary = CombatVfxBuilder3D.get_element_mineral_palette(element)
	var core_c: Color = pal["core"] as Color
	var edge_c: Color = pal["edge"] as Color
	var ink_c: Color = pal["ink"] as Color

	var radius: float = 1.92 if stage_idx == 1 else (2.18 if stage_idx == 2 else 2.65)
	var sweep: float = 2.28 if stage_idx == 1 else (2.68 if stage_idx == 2 else 1.75)
	var roll_tilt: float = -0.38 if stage_idx == 1 else (0.32 if stage_idx == 2 else 0.0)
	var has_echo: bool = (stage_idx >= 2 or element == "gold_assist")

	var ground_y: float = sample_ground_height(origin_2d)
	var slash_y: float = ground_y + 1.02
	if caster_actor != null and is_instance_valid(caster_actor):
		var a3_c: ProceduralActor3D = actor_3d_map.get(caster_actor.get_instance_id(), null) as ProceduralActor3D
		if a3_c != null and is_instance_valid(a3_c) and a3_c.weapon_tip_marker != null and is_instance_valid(a3_c.weapon_tip_marker) and a3_c.weapon_tip_marker.is_inside_tree():
			slash_y = clampf(a3_c.weapon_tip_marker.global_position.y, ground_y + 0.16, ground_y + 1.85)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.layers = 1
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.mesh = CombatVfxBuilder3D.get_crescent_slash_mesh(radius, 0.96, sweep, has_echo)
	var smat: ShaderMaterial = CombatVfxBuilder3D.make_calligraphic_slash_material(core_c, edge_c, ink_c)
	mi.material_override = smat
	mi.position = pos_2d_to_3d(origin_2d, slash_y)
	var yaw: float = GroundMetric.yaw_from_2d(dir_2d)
	mi.rotation = Vector3(0.0, yaw, roll_tilt)
	if stage_idx == 2:
		mi.scale.x = -1.0
	vfx_root_3d.add_child(mi)
	var v3_dir: Vector3 = Vector3(sin(yaw), 0.0, cos(yaw))
	active_slashes.append({
		"node": mi,
		"mat": smat,
		"age": 0.0,
		"dur": 0.30 if stage_idx == 1 else 0.42,
		"vel_3d": v3_dir * (4.5 if stage_idx == 3 else 0.6),
	})
	trigger_skill_light_pulse(origin_2d, element, 0.65 if stage_idx == 1 else 0.92, 3.8, 0.28)


func spawn_dash_afterimage_3d(
	pos_2d: Vector2,
	facing_2d: Vector2,
	sprite_id: String = "gu_changqing",
	rim_override: Color = Color(0.40, 0.70, 0.66, 1.0)
) -> void:
	total_afterimages_spawned += 1
	if vfx_root_3d == null or _headless_mode:
		return
	if _afterimage_pool.is_empty():
		_init_afterimage_pool()
	if _afterimage_pool.is_empty():
		return

	# TA-11 ② / G-C6: O(1) 复用预分配对象池残影，严禁运行时实例化 GLB 角色（5x 生成 < 1ms）
	var chosen: Dictionary = _afterimage_pool[0]
	var oldest_age: float = -1.0
	for slot: Dictionary in _afterimage_pool:
		if not bool(slot.get("active", false)):
			chosen = slot
			break
		var sa: float = float(slot.get("age", 0.0))
		if sa > oldest_age:
			oldest_age = sa
			chosen = slot

	var mi: MeshInstance3D = chosen["node"] as MeshInstance3D
	var amat: ShaderMaterial = chosen["mat"] as ShaderMaterial
	if not is_instance_valid(mi) or amat == null:
		return
	mi.mesh = CombatVfxBuilder3D.get_ink_afterimage_silhouette_mesh(sprite_id)
	mi.position = pos_2d_to_3d(pos_2d, sample_ground_height(pos_2d))
	mi.rotation = Vector3(0.0, GroundMetric.yaw_from_2d(facing_2d), 0.0)
	mi.scale = Vector3.ONE
	var ink_c := Color(0.14, 0.11, 0.08, 1.0) if sprite_id == "pei_zhao" else Color(0.08, 0.16, 0.19, 1.0)
	var eff_rim: Color = Color(0.76, 0.62, 0.36, 1.0) if sprite_id == "pei_zhao" else rim_override
	amat.set_shader_parameter("ink_col", ink_c)
	amat.set_shader_parameter("rim_col", eff_rim)
	amat.set_shader_parameter("fade_progress", 0.0)
	amat.set_shader_parameter("base_alpha", 0.78)
	mi.visible = true
	chosen["active"] = true
	chosen["age"] = 0.0
	chosen["dur"] = 0.44


func spawn_companion_assist_3d(companion_id: String, start_2d: Vector2, impact_2d: Vector2) -> void:
	total_assists_spawned += 1
	if vfx_root_3d == null or _headless_mode:
		return
	var slot: Dictionary = _acquire_assist_slot(companion_id)
	var comp: ProceduralActor3D = slot["node"] as ProceduralActor3D
	var assist_trail: WeaponTrailMod = slot.get("trail", null) as WeaponTrailMod
	# Re-triggering the same companion assist cleanly replaces any prior active entry for that slot
	for ai_idx: int in range(active_assists.size() - 1, -1, -1):
		if str(active_assists[ai_idx].get("companion_id", "")) == companion_id:
			active_assists.remove_at(ai_idx)
	comp.visible = true
	if assist_trail != null and is_instance_valid(assist_trail):
		assist_trail.clear_trail()
	var dir: Vector2 = (impact_2d - start_2d).normalized()
	if dir.length_squared() < 0.01:
		dir = Vector2(1.0, 0.4).normalized()

	var is_pei: bool = (companion_id == "pei_zhao")
	var clip_st: String = "assist_slam" if is_pei else "assist_lotus"
	var clip_hit_d: float = AnimClipTiming.get_hit_delay_sec(companion_id, clip_st)
	var clip_offset: float = maxf(0.0, clip_hit_d - 0.16)
	var imp_h: float = sample_ground_height(impact_2d)
	var imp_3d: Vector3 = pos_2d_to_3d(impact_2d, imp_h)
	var entry_2d: Vector2 = impact_2d - dir * (135.0 if is_pei else 85.0)
	var start_h: float = 2.15 if is_pei else 0.75
	var start_3d: Vector3 = pos_2d_to_3d(entry_2d, imp_h + start_h)
	comp.position = start_3d
	if is_painted_backdrop_active():
		comp.set_painted_zone_lighting(
			true,
			painted_backdrop.get_zone_ambient_color(),
			painted_backdrop.get_zone_shadow_tint(),
			painted_backdrop.get_zone_sun_dir(),
			painted_backdrop.sample_local_chromatic_sat(impact_2d)
		)
		comp.set_painted_local_light(painted_backdrop.sample_local_light_mult(impact_2d))
	comp.step_pose_3d(dir, clip_st, clip_offset, 0.0, 2, 0.14, 0.96, 0.0)

	# 宋明矿物着色器立体协战法阵：裴照十二芒金轮 / 沈清禾八瓣青囊玉莲（绝不使用塑料纯色 StandardMaterial3D）
	var ring_mi: MeshInstance3D = MeshInstance3D.new()
	ring_mi.layers = 1
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_mi.mesh = CombatVfxBuilder3D.get_assist_burst_ring_mesh(is_pei)
	var rmat: ShaderMaterial = CombatVfxBuilder3D.make_mineral_vfx_material("gold_assist" if is_pei else "wood", null, 0.48, 0.58, false)
	ring_mi.material_override = rmat
	ring_mi.position = pos_2d_to_3d(impact_2d, imp_h + 0.06)
	vfx_root_3d.add_child(ring_mi)
	active_rings.append({"node": ring_mi, "mat": rmat, "age": 0.0, "dur": 0.64, "rot_speed": 1.35 if is_pei else -0.85})

	if is_pei:
		spawn_slash_arc_3d(impact_2d, dir, 2, "gold_assist")
		spawn_element_spell_3d("metal_sword_fan", start_2d, impact_2d, "gold_assist", 1.05, 0.40)
		trigger_skill_light_pulse(impact_2d, "gold_assist", 1.15, 5.2, 0.48)
	else:
		spawn_element_spell_3d("shockwave", impact_2d, impact_2d, "wood", 1.38, 0.56)
		spawn_element_spell_3d("wood_lotus", impact_2d, impact_2d, "wood", 1.18, 0.66)
		trigger_skill_light_pulse(impact_2d, "wood", 1.10, 5.4, 0.52)

	active_assists.append({
		"companion_id": companion_id,
		"pooled": true,
		"node": comp,
		"trail": assist_trail,
		"is_pei": is_pei,
		"clip_st": clip_st,
		"clip_offset": clip_offset,
		"start_3d": start_3d,
		"impact_3d": imp_3d,
		"facing": dir,
		"age": 0.0,
		"dur": maxf(0.82, AnimClipTiming.get_visual_duration(companion_id, clip_st) - clip_offset + 0.28),
	})


func spawn_flying_sword_3d(
	from_2d: Vector2,
	to_2d: Vector2,
	element: String = "metal",
	duration: float = 0.22,
	delay_sec: float = 0.0,
	arc_height_m: float = 0.30,
	proj_kind: String = "sword"
) -> void:
	if vfx_root_3d == null or _headless_mode:
		return
	if delay_sec > 0.001:
		_pending_projectiles_3d.append({
			"delay": delay_sec,
			"from_2d": from_2d,
			"to_2d": to_2d,
			"element": element,
			"duration": duration,
			"arc_height_m": arc_height_m,
			"proj_kind": proj_kind,
		})
		return
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.layers = 1
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if proj_kind == "needle":
		mi.mesh = CombatVfxBuilder3D.get_silver_needle_mesh()
	elif proj_kind == "miasma":
		mi.mesh = CombatVfxBuilder3D.get_miasma_bolt_mesh()
	elif proj_kind == "fire_bolt":
		mi.mesh = CombatVfxBuilder3D.get_fire_bolt_mesh()
	else:
		mi.mesh = CombatVfxBuilder3D.get_flying_sword_projectile_mesh()
	var mat: ShaderMaterial = CombatVfxBuilder3D.make_mineral_vfx_material(element, null, 0.44, 0.52, false)
	mi.material_override = mat
	var p0: Vector3 = pos_2d_to_3d(from_2d, sample_ground_height(from_2d) + 1.15)
	var p1: Vector3 = pos_2d_to_3d(to_2d, sample_ground_height(to_2d) + 0.95)
	mi.position = p0
	vfx_root_3d.add_child(mi)
	if (p1 - p0).length_squared() > 0.001:
		mi.look_at_from_position(p0, p1, Vector3.UP)
	active_projectiles.append({
		"node": mi,
		"mat": mat,
		"p0": p0,
		"p1": p1,
		"arc_h": arc_height_m,
		"age": 0.0,
		"dur": maxf(0.10, duration),
	})
	trigger_skill_light_pulse(from_2d.lerp(to_2d, 0.5), element, 0.55, 3.6, 0.24)


## AB-20: 将宋明工笔手绘特效纹理（火莲浪/水龙涛/万剑阵/裂岩峰/断玉剑匣/墨爆/断法叉印）原生挂载至 35° 正交对齐 3D 卡面
func spawn_painted_card_3d(
	tex_rel_path: String,
	from_2d: Vector2,
	to_2d: Vector2,
	element: String = "fire",
	size_m: Vector2 = Vector2(3.4, 2.2),
	duration: float = 0.44,
	orient_to_dir: bool = false,
	height_offset_m: float = 1.10,
	cam_depth_bias_m: float = 0.28,
	scale_from: float = 0.68,
	scale_to: float = 1.24,
	spin_rad_sec: float = 0.0
) -> void:
	if vfx_root_3d == null or _headless_mode:
		return
	var tex: Texture2D = CombatVfxBuilder3D.get_vfx_texture(tex_rel_path)
	if tex == null:
		return
	var mi := MeshInstance3D.new()
	mi.layers = 1
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.mesh = CombatVfxBuilder3D.get_painted_card_mesh()
	var mat: ShaderMaterial = CombatVfxBuilder3D.make_painted_card_material(element, tex_rel_path, 0.24, 0.94)
	mi.material_override = mat

	# 正交相机视线单位向量（由地面指向相机）
	var to_cam_dir := Vector3(0.0, SIN_PITCH, COS_PITCH).normalized()
	var p0: Vector3 = pos_2d_to_3d(from_2d, sample_ground_height(from_2d) + height_offset_m) + to_cam_dir * cam_depth_bias_m
	var p1: Vector3 = pos_2d_to_3d(to_2d, sample_ground_height(to_2d) + height_offset_m) + to_cam_dir * cam_depth_bias_m

	var base_b: Basis = Basis(Vector3.RIGHT, -deg_to_rad(PITCH_DEG))
	var flip_y_s: float = 1.0
	if orient_to_dir:
		var d2: Vector2 = to_2d - from_2d
		if d2.length_squared() < 4.0:
			d2 = Vector2(1.0, 0.0)
		var roll_z: float = atan2(-d2.y, d2.x)
		base_b = base_b * Basis(Vector3.BACK, roll_z)
		if d2.x < 0.0:
			flip_y_s = -1.0

	var sc0 := Vector3(size_m.x * scale_from, size_m.y * scale_from * flip_y_s, 1.0)
	var sc1 := Vector3(size_m.x * scale_to, size_m.y * scale_to * flip_y_s, 1.0)
	mi.position = p0
	mi.basis = base_b
	mi.scale = sc0
	vfx_root_3d.add_child(mi)
	active_painted_cards_3d.append({
		"node": mi,
		"mat": mat,
		"base_b": base_b,
		"p0": p0,
		"p1": p1,
		"sc0": sc0,
		"sc1": sc1,
		"spin": spin_rad_sec,
		"age": 0.0,
		"dur": maxf(0.16, duration),
	})


## AB-20: 三维菲涅尔护盾开盾脉冲（半球罩 + 手绘玉莲护体卡 + 灵气微粒，绝不用进攻飞剑/火浪充数）
func spawn_shield_dome_3d(
	pos_2d: Vector2,
	element: String = "wood",
	radius_m: float = 1.38,
	duration: float = 0.68
) -> void:
	total_spells_3d_spawned += 1
	if vfx_root_3d == null or _headless_mode:
		return
	var eff_elem: String = "wood" if (element == "" or element == "none") else element
	var mi := MeshInstance3D.new()
	mi.layers = 1
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.mesh = CombatVfxBuilder3D.get_shield_dome_mesh()
	var mat: ShaderMaterial = CombatVfxBuilder3D.make_shield_dome_material(eff_elem, "vfx_lotus_aegis_dome.png", 0.86)
	mi.material_override = mat
	var p_base: Vector3 = pos_2d_to_3d(pos_2d, sample_ground_height(pos_2d) + 0.03)
	var sc0 := Vector3(radius_m * 0.45, radius_m * 0.60, radius_m * 0.45)
	var sc1 := Vector3(radius_m * 1.12, radius_m * 1.48, radius_m * 1.12)
	mi.position = p_base
	mi.scale = sc0
	vfx_root_3d.add_child(mi)
	active_spells_3d.append({
		"node": mi,
		"mat": mat,
		"mode": "shield_dome",
		"p0": p_base,
		"p1": p_base,
		"sc0": sc0,
		"sc1": sc1,
		"rot_speed": 1.15,
		"age": 0.0,
		"dur": maxf(0.28, duration),
	})
	spawn_painted_card_3d("vfx_lotus_aegis_dome.png", pos_2d, pos_2d, eff_elem, Vector2(2.6, 2.3), duration * 0.88, false, 1.18, 0.34, 0.56, 1.10, 0.0)
	spawn_combat_particles_3d(pos_2d, eff_elem, 16, 1.0, "heal" if eff_elem == "wood" or eff_elem == "water" else "spark")
	trigger_skill_light_pulse(pos_2d, eff_elem, 0.92, 4.6, minf(duration, 0.46))


## AB-20: 池化 3D 五行战斗粒子喷溅（火星/花瓣/碎石/玉露/墨滴，Space 战术凝时 100% 冻结，0% 霓虹）
func spawn_combat_particles_3d(
	pos_2d: Vector2,
	element: String = "fire",
	count: int = 16,
	scale_mult: float = 1.0,
	style: String = "spark"
) -> void:
	if vfx_root_3d == null or _headless_mode:
		return
	if _combat_particle_pool.is_empty():
		_init_combat_particle_pool()
	if _combat_particle_pool.is_empty():
		return

	var chosen: Dictionary = _combat_particle_pool[0]
	var oldest_age: float = -1.0
	for slot: Dictionary in _combat_particle_pool:
		if not bool(slot.get("active", false)):
			chosen = slot
			break
		var sa: float = float(slot.get("age", 0.0))
		if sa > oldest_age:
			oldest_age = sa
			chosen = slot

	var cp: CPUParticles3D = chosen["node"] as CPUParticles3D
	var pmat: StandardMaterial3D = chosen["mat"] as StandardMaterial3D
	var qm: QuadMesh = chosen["mesh"] as QuadMesh
	if not is_instance_valid(cp) or pmat == null or qm == null:
		return

	var tex_name: String = "vfx_particle_spark.png"
	if style == "petal" or element == "wood":
		tex_name = "vfx_particle_petal_leaf.png" if style != "heal" else "vfx_particle_jade_mote.png"
	elif style == "heal" or element == "water":
		tex_name = "vfx_particle_jade_mote.png"
	elif style == "rock" or element == "earth":
		tex_name = "vfx_particle_rock_shard.png"
	elif style == "ink" or element == "miasma":
		tex_name = "vfx_particle_ink_drop.png"

	var pal: Dictionary = CombatVfxBuilder3D.get_element_mineral_palette(element)
	var col_p: Color = (pal["edge"] as Color).lerp(pal["core"] as Color, 0.45)
	pmat.albedo_texture = CombatVfxBuilder3D.get_vfx_texture(tex_name)
	pmat.albedo_color = Color(col_p.r, col_p.g, col_p.b, 0.92)
	var ps: float = clampf(0.32 * scale_mult, 0.20, 0.56)
	qm.size = Vector2(ps, ps)

	cp.position = pos_2d_to_3d(pos_2d, sample_ground_height(pos_2d) + 0.95)
	cp.amount = clampi(count, 8, 28)
	cp.lifetime = 0.52 if (style == "heal" or style == "petal") else 0.40
	cp.gravity = Vector3(0.0, 1.4, 0.0) if style == "heal" else (Vector3(0.0, -2.2, 0.0) if style == "petal" else Vector3(0.0, -6.2, 0.0))
	cp.initial_velocity_min = 1.6 * scale_mult
	cp.initial_velocity_max = 4.6 * scale_mult
	cp.speed_scale = 1.0
	cp.visible = true
	cp.emitting = false
	cp.restart()
	cp.emitting = true
	chosen["active"] = true
	chosen["age"] = 0.0
	chosen["dur"] = cp.lifetime + 0.14


func spawn_element_spell_3d(
	kind: String,
	from_2d: Vector2,
	to_2d: Vector2,
	element: String = "fire",
	scale_mult: float = 1.0,
	duration: float = 0.44
) -> void:
	total_spells_3d_spawned += 1
	if vfx_root_3d == null or _headless_mode:
		return
	var mi := MeshInstance3D.new()
	mi.layers = 1
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var eff_elem: String = element
	var dir_2d: Vector2 = to_2d - from_2d
	if dir_2d.length_squared() < 1.0:
		dir_2d = Vector2(1.0, 0.25)
	var yaw: float = GroundMetric.yaw_from_2d(dir_2d)
	var p_from: Vector3 = pos_2d_to_3d(from_2d, sample_ground_height(from_2d) + 0.45)
	var p_to: Vector3 = pos_2d_to_3d(to_2d, sample_ground_height(to_2d) + 0.42)
	var mode_s: String = kind
	var sc0 := Vector3.ONE * scale_mult
	var sc1 := Vector3.ONE * scale_mult
	var rot_spd: float = 0.0
	var feibai: float = 0.52
	var ink_r: float = 0.56

	match kind:
		"fire_lotus":
			eff_elem = "fire" if element == "" else element
			mi.mesh = CombatVfxBuilder3D.get_element_ring_mesh()
			p_from = pos_2d_to_3d(to_2d, sample_ground_height(to_2d) + 0.06)
			p_to = p_from
			sc0 = Vector3(0.48, 0.36, 0.48) * scale_mult
			sc1 = Vector3(1.50, 0.14, 1.50) * scale_mult
			rot_spd = 0.85
			spawn_painted_card_3d("vfx_fire_lotus_wave.png", from_2d.lerp(to_2d, 0.24), to_2d, eff_elem, Vector2(4.7, 2.95) * scale_mult, duration * 1.15, true, 1.10, 0.42, 0.64, 1.24)
			spawn_combat_particles_3d(to_2d, "fire", 22, scale_mult, "spark")
		"water_dragon":
			eff_elem = "water" if element == "" else element
			mi.mesh = CombatVfxBuilder3D.get_element_ring_mesh()
			p_from = pos_2d_to_3d(to_2d, sample_ground_height(to_2d) + 0.06)
			p_to = p_from
			sc0 = Vector3(0.46, 0.34, 0.46) * scale_mult
			sc1 = Vector3(1.44, 0.14, 1.44) * scale_mult
			rot_spd = -0.75
			spawn_painted_card_3d("vfx_water_dragon_surge.png", from_2d.lerp(to_2d, 0.22), to_2d, eff_elem, Vector2(4.6, 2.85) * scale_mult, duration * 1.15, true, 1.06, 0.40, 0.66, 1.22)
			spawn_combat_particles_3d(to_2d, "water", 18, scale_mult, "heal")
		"metal_sword_fan":
			eff_elem = "metal" if element == "" else element
			mi.mesh = CombatVfxBuilder3D.get_element_ring_mesh()
			p_from = pos_2d_to_3d(from_2d.lerp(to_2d, 0.35), sample_ground_height(from_2d) + 0.06)
			p_to = pos_2d_to_3d(to_2d, sample_ground_height(to_2d) + 0.06)
			sc0 = Vector3(0.45, 0.32, 0.45) * scale_mult
			sc1 = Vector3(1.36, 0.12, 1.36) * scale_mult
			rot_spd = 1.10
			spawn_painted_card_3d("vfx_metal_sword_array.png", from_2d.lerp(to_2d, 0.18), from_2d.lerp(to_2d, 0.88), eff_elem, Vector2(4.3, 2.85) * scale_mult, duration * 1.10, true, 1.18, 0.38, 0.66, 1.20)
			spawn_combat_particles_3d(to_2d, eff_elem, 16, scale_mult, "spark")
		"earth_crag":
			eff_elem = "earth" if element == "" else element
			mi.mesh = CombatVfxBuilder3D.get_earth_crag_pillar_mesh()
			p_from = pos_2d_to_3d(to_2d, sample_ground_height(to_2d) + 0.02)
			p_to = p_from
			sc0 = Vector3(0.84, 0.10, 0.84) * scale_mult
			sc1 = Vector3(1.04, 1.06, 1.04) * scale_mult
			feibai = 0.24
			ink_r = 0.74
			spawn_painted_card_3d("vfx_earth_crag_burst.png", to_2d, to_2d, eff_elem, Vector2(3.7, 3.1) * scale_mult, duration * 1.08, false, 1.18, 0.38, 0.56, 1.16)
			spawn_combat_particles_3d(to_2d, "earth", 18, scale_mult, "rock")
		"wood_lotus":
			eff_elem = "wood" if element == "" else element
			mi.mesh = CombatVfxBuilder3D.get_element_ring_mesh()
			p_from = pos_2d_to_3d(to_2d, sample_ground_height(to_2d) + 0.06)
			p_to = p_from
			sc0 = Vector3(0.46, 0.30, 0.46) * scale_mult
			sc1 = Vector3(1.42, 0.14, 1.42) * scale_mult
			rot_spd = 0.95
			spawn_painted_card_3d("vfx_wood_healing_lotus.png", to_2d, to_2d, eff_elem, Vector2(3.3, 3.1) * scale_mult, duration * 1.06, false, 0.96, 0.32, 0.56, 1.14, 0.45)
			spawn_combat_particles_3d(to_2d, eff_elem, 16, scale_mult, "petal")
		"sword_box_phantom":
			eff_elem = "gold_assist" if element == "" else element
			mi.mesh = CombatVfxBuilder3D.get_element_ring_mesh()
			p_from = pos_2d_to_3d(from_2d, sample_ground_height(from_2d) + 0.08)
			p_to = p_from
			sc0 = Vector3(0.65, 0.9, 0.65) * scale_mult
			sc1 = Vector3(1.65, 0.22, 1.65) * scale_mult
			rot_spd = 1.2
			spawn_painted_card_3d("vfx_sword_box_phantom.png", from_2d, from_2d + Vector2(0.0, -24.0), eff_elem, Vector2(2.6, 3.5) * scale_mult, maxf(0.62, duration), false, 1.95, -0.22, 0.58, 1.16)
			spawn_combat_particles_3d(from_2d, "gold_assist", 20, scale_mult, "spark")
		"interrupt_seal":
			eff_elem = "gold_assist"
			mi.mesh = CombatVfxBuilder3D.get_element_ring_mesh()
			p_from = pos_2d_to_3d(to_2d, sample_ground_height(to_2d) + 0.10)
			p_to = p_from
			sc0 = Vector3(0.55, 0.85, 0.55) * scale_mult
			sc1 = Vector3(1.75, 0.20, 1.75) * scale_mult
			rot_spd = 1.8
			spawn_painted_card_3d("vfx_interrupt_cross_seal.png", to_2d, to_2d, "gold_assist", Vector2(3.0, 3.0) * scale_mult, maxf(0.38, duration), false, 1.25, 0.44, 0.52, 1.18, 0.25)
			spawn_combat_particles_3d(to_2d, "gold_assist", 24, scale_mult * 1.15, "spark")
		"shockwave":
			mi.mesh = CombatVfxBuilder3D.get_element_ring_mesh()
			p_from = pos_2d_to_3d(to_2d, sample_ground_height(to_2d) + 0.06)
			p_to = p_from
			sc0 = Vector3(0.50, 0.90, 0.50) * scale_mult
			sc1 = Vector3(1.72, 0.22, 1.72) * scale_mult
			rot_spd = 0.65
		_:
			mode_s = "ink_burst"
			mi.mesh = CombatVfxBuilder3D.get_element_ring_mesh()
			p_from = pos_2d_to_3d(to_2d, sample_ground_height(to_2d) + 0.06)
			p_to = p_from
			sc0 = Vector3(0.38, 0.26, 0.38) * scale_mult
			sc1 = Vector3(1.18, 0.10, 1.18) * scale_mult
			rot_spd = 1.45
			var burst_tex: String = "vfx_sword_clash_spark.png" if (eff_elem == "metal" or eff_elem == "gold_assist") else "vfx_ink_impact_burst.png"
			spawn_painted_card_3d(burst_tex, to_2d, to_2d, eff_elem, Vector2(2.7, 2.7) * scale_mult, duration * 1.08, false, 1.18, 0.40, 0.52, 1.22, 0.35)
			spawn_combat_particles_3d(to_2d, eff_elem, 14 if scale_mult < 1.0 else 20, scale_mult, "ink" if eff_elem == "miasma" else "spark")

	var mat: ShaderMaterial = CombatVfxBuilder3D.make_mineral_vfx_material(eff_elem, null, feibai, ink_r, false)
	mi.material_override = mat
	mi.position = p_from
	mi.rotation = Vector3(0.0, yaw, 0.0)
	mi.scale = sc0
	vfx_root_3d.add_child(mi)
	active_spells_3d.append({
		"node": mi,
		"mat": mat,
		"mode": mode_s,
		"p0": p_from,
		"p1": p_to,
		"sc0": sc0,
		"sc1": sc1,
		"rot_speed": rot_spd,
		"age": 0.0,
		"dur": maxf(0.16, duration),
	})
	trigger_skill_light_pulse(to_2d, eff_elem, 0.95, 4.8, minf(duration, 0.46))


func spawn_synergy_burst_3d(world_pos_2d: Vector2, syn_id: String) -> void:
	if vfx_root_3d == null or _headless_mode:
		return
	var dir_a := Vector2(1.0, 0.25).normalized()
	match syn_id:
		"wood_fire":
			# 【木生火·燎原】双侧炽焰莲浪 + 焦坑余烬 + 烈焰火花大爆发
			spawn_element_spell_3d("fire_lotus", world_pos_2d - dir_a * 95.0, world_pos_2d + dir_a * 45.0, "fire", 1.38, 0.58)
			spawn_painted_card_3d("vfx_fire_lotus_wave.png", world_pos_2d + dir_a * 75.0, world_pos_2d - dir_a * 40.0, "fire", Vector2(4.6, 2.9), 0.56, true, 1.22, 0.42, 0.62, 1.30)
			spawn_element_spell_3d("shockwave", world_pos_2d, world_pos_2d, "fire", 2.25, 0.56)
			spawn_element_spell_3d("ink_burst", world_pos_2d, world_pos_2d, "fire", 1.38, 0.42)
			spawn_combat_particles_3d(world_pos_2d, "fire", 26, 1.35, "spark")
			trigger_skill_light_pulse(world_pos_2d, "fire", 1.25, 6.0, 0.56)
		"fire_earth":
			spawn_element_spell_3d("earth_crag", world_pos_2d, world_pos_2d, "earth", 1.36, 0.64)
			spawn_element_spell_3d("shockwave", world_pos_2d, world_pos_2d, "earth", 2.10, 0.56)
			spawn_element_spell_3d("ink_burst", world_pos_2d, world_pos_2d, "earth", 1.26, 0.38)
			spawn_combat_particles_3d(world_pos_2d, "earth", 24, 1.28, "rock")
			trigger_skill_light_pulse(world_pos_2d, "earth", 1.20, 5.8, 0.54)
		"earth_metal":
			spawn_element_spell_3d("metal_sword_fan", world_pos_2d + Vector2(-130.0, -40.0), world_pos_2d, "gold_assist", 1.36, 0.46)
			spawn_element_spell_3d("shockwave", world_pos_2d, world_pos_2d, "gold_assist", 2.18, 0.54)
			spawn_element_spell_3d("ink_burst", world_pos_2d, world_pos_2d, "gold_assist", 1.34, 0.38)
			spawn_combat_particles_3d(world_pos_2d, "gold_assist", 24, 1.30, "spark")
			trigger_skill_light_pulse(world_pos_2d, "gold_assist", 1.22, 5.8, 0.52)
		"metal_water":
			spawn_element_spell_3d("water_dragon", world_pos_2d - dir_a * 95.0, world_pos_2d + dir_a * 35.0, "water", 1.32, 0.54)
			spawn_element_spell_3d("shockwave", world_pos_2d, world_pos_2d, "water", 2.08, 0.54)
			spawn_element_spell_3d("ink_burst", world_pos_2d, world_pos_2d, "water", 1.24, 0.38)
			spawn_combat_particles_3d(world_pos_2d, "water", 24, 1.25, "heal")
			trigger_skill_light_pulse(world_pos_2d, "water", 1.18, 5.6, 0.52)
		"water_wood":
			spawn_element_spell_3d("wood_lotus", world_pos_2d, world_pos_2d, "wood", 1.42, 0.66)
			spawn_element_spell_3d("shockwave", world_pos_2d, world_pos_2d, "wood", 2.15, 0.58)
			spawn_element_spell_3d("ink_burst", world_pos_2d, world_pos_2d, "wood", 1.22, 0.38)
			spawn_combat_particles_3d(world_pos_2d, "wood", 24, 1.25, "petal")
			trigger_skill_light_pulse(world_pos_2d, "wood", 1.18, 5.8, 0.56)
		_:
			spawn_element_spell_3d("shockwave", world_pos_2d, world_pos_2d, "metal", 1.92, 0.50)
			spawn_element_spell_3d("ink_burst", world_pos_2d, world_pos_2d, "metal", 1.22, 0.36)
			spawn_combat_particles_3d(world_pos_2d, "metal", 20, 1.15, "spark")
			trigger_skill_light_pulse(world_pos_2d, "metal", 1.10, 5.2, 0.46)


func get_actor_3d_by_id(actor_id_str: String) -> ProceduralActor3D:
	for iid_v: Variant in actor_3d_map.keys():
		var obj: Object = instance_from_id(int(iid_v))
		var a3: ProceduralActor3D = actor_3d_map[iid_v] as ProceduralActor3D
		if is_instance_valid(obj) and is_instance_valid(a3) and str(obj.get("actor_id")) == actor_id_str:
			return a3
	return null


func spawn_wood_dummy_hit_3d(pos_2d: Vector2, hit_dir_2d: Vector2, strength: float = 1.0, target_actor_id: String = "") -> void:
	total_dummy_vfx_spawned += 1
	var target_a3: ProceduralActor3D = get_actor_3d_by_id(target_actor_id) if target_actor_id != "" else null
	if target_a3 == null:
		var best_d: float = 48.0 * METERS_PER_PX
		var hit_w3: Vector3 = pos_2d_to_3d(pos_2d, 0.0)
		for a3_v: Variant in actor_3d_map.values():
			if a3_v is ProceduralActor3D and is_instance_valid(a3_v):
				var cand: ProceduralActor3D = a3_v as ProceduralActor3D
				if cand.is_training_dummy:
					var d_m: float = Vector2(cand.position.x - hit_w3.x, cand.position.z - hit_w3.z).length()
					if d_m < best_d:
						best_d = d_m
						target_a3 = cand
	if target_a3 != null:
		target_a3.trigger_dummy_hit_impulse(hit_dir_2d, strength)

	if vfx_root_3d == null or _headless_mode:
		return

	var base_3d: Vector3 = pos_2d_to_3d(pos_2d, sample_ground_height(pos_2d) + 0.92)
	var d_n: Vector2 = hit_dir_2d.normalized() if hit_dir_2d.length_squared() > 0.001 else Vector2(0.0, -1.0)
	var base_3d_dir := Vector3(d_n.x, 0.0, d_n.y / SIN_PITCH).normalized()

	var chip_mesh: ArrayMesh = CombatVfxBuilder3D.get_wood_chip_mesh()
	var spark_mesh: ArrayMesh = CombatVfxBuilder3D.get_spark_streak_mesh()
	for ci: int in range(8):
		var is_spark: bool = (ci >= 5)
		var mi := MeshInstance3D.new()
		mi.layers = 1
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.mesh = spark_mesh if is_spark else chip_mesh
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		mat.albedo_color = Color(0.92, 0.84, 0.64, 0.94) if is_spark else Color(0.90, 0.82, 0.68, 0.94)
		mi.material_override = mat
		var ang: float = (float(ci) - 3.5) * 0.48 + sin(float(total_dummy_vfx_spawned) * 1.7 + float(ci)) * 0.28
		var spray_xz := Vector3(
			base_3d_dir.x * cos(ang) - base_3d_dir.z * sin(ang),
			0.0,
			base_3d_dir.x * sin(ang) + base_3d_dir.z * cos(ang)
		).normalized()
		var speed_xz: float = (2.6 + fposmod(float(ci) * 0.63 + float(total_dummy_vfx_spawned) * 0.37, 1.8)) * clampf(strength, 0.75, 1.45)
		var vel_y: float = 2.1 + fposmod(float(ci) * 0.71, 1.9)
		mi.position = base_3d + Vector3(0.0, (float(ci % 3) - 1.0) * 0.14, 0.0)
		mi.scale = Vector3.ONE * (0.90 if is_spark else 1.15)
		mi.rotation = Vector3(float(ci) * 0.9, float(ci) * 1.3, 0.0)
		vfx_root_3d.add_child(mi)
		active_dummy_chips.append({
			"node": mi,
			"mat": mat,
			"vel": spray_xz * speed_xz + Vector3(0.0, vel_y, 0.0),
			"spin": Vector3(6.5 - float(ci % 4) * 3.1, 7.2, 5.4),
			"age": 0.0,
			"dur": 0.28 if is_spark else 0.38,
		})


func _step_skill_light_pulses(combat_delta: float) -> void:
	var pi: int = _skill_light_pulses.size() - 1
	while pi >= 0:
		var pd: Dictionary = _skill_light_pulses[pi]
		var age_l: float = float(pd["age"]) + combat_delta
		var dur_l: float = float(pd["dur"])
		pd["age"] = age_l
		if age_l >= dur_l:
			_skill_light_pulses.remove_at(pi)
		pi -= 1

	for a3_v: Variant in actor_3d_map.values():
		var a3: ProceduralActor3D = a3_v as ProceduralActor3D
		if not is_instance_valid(a3) or not a3.visible:
			continue
		if _skill_light_pulses.is_empty():
			a3.set_painted_skill_light(Vector3.ZERO)
			continue
		var sum_rgb := Vector3.ZERO
		var a_pos: Vector3 = a3.position + Vector3(0.0, 0.95, 0.0)
		for pd2: Dictionary in _skill_light_pulses:
			var p_pos: Vector3 = pd2["pos_3d"] as Vector3
			var rad: float = float(pd2["radius_m"])
			var dist: float = a_pos.distance_to(p_pos)
			if dist < rad:
				var falloff: float = pow(1.0 - dist / rad, 1.45)
				var life: float = 1.0 - clampf(float(pd2["age"]) / maxf(0.08, float(pd2["dur"])), 0.0, 1.0)
				sum_rgb += (pd2["rgb"] as Vector3) * (falloff * life)
		a3.set_painted_skill_light(sum_rgb)


func step_stage_3d(combat_delta: float, ui_delta: float, lead_pos_2d: Vector2, lead_alive: bool, tactical_paused: bool) -> void:
	if weather_particles_3d != null:
		weather_particles_3d.speed_scale = 0.0 if tactical_paused else 1.0
	if leaf_particles_3d != null:
		leaf_particles_3d.speed_scale = 0.0 if tactical_paused else 1.0
	var p_spd: float = 0.0 if (tactical_paused or combat_delta <= 0.0) else 1.0
	for slot_cp: Dictionary in _combat_particle_pool:
		if bool(slot_cp.get("active", false)):
			var cpn: CPUParticles3D = slot_cp.get("node", null) as CPUParticles3D
			if is_instance_valid(cpn):
				cpn.speed_scale = p_spd

	if combat_delta > 0.0:
		_anim_clock += combat_delta
		SongBotanyBuilder3D.step_wind_time(_anim_clock)
		ProceduralMeshLib3D.step_arch_time(_anim_clock)
		if terrain_mat != null:
			terrain_mat.set_shader_parameter("anim_time", _anim_clock)
		if water_mat != null:
			water_mat.set_shader_parameter("anim_time", _anim_clock)
		if waterfall_mat != null:
			waterfall_mat.set_shader_parameter("anim_time", _anim_clock * 2.4)

	# 无论是否暂停，实时同步 3D 地面贴花（含危招八卦、青囊莲阵与右键青玉水波）
	_sync_ground_decals_3d()

	# Sync OmniLight3D enabled/flicker with PointLight2D (ensures T4-W4-02 lit vs unlit ROI matches physically!)
	for ld: Dictionary in synced_omni_lights:
		var pl2d: PointLight2D = ld.get("pl2d", null) as PointLight2D
		var omni: OmniLight3D = ld.get("omni", null) as OmniLight3D
		if is_instance_valid(pl2d) and is_instance_valid(omni):
			omni.visible = pl2d.enabled and pl2d.visible
			var orig_e: float = maxf(0.1, float(ld.get("orig_pl_energy", 1.0)))
			omni.light_energy = float(ld.get("base_energy", 2.0)) * (pl2d.energy / orig_e)

	if is_painted_backdrop_active():
		var red_m: bool = bool(SaveManager.reduced_motion) if SaveManager != null else false
		painted_backdrop.step_overlays(0.0 if tactical_paused else combat_delta, red_m, synced_omni_lights)
	else:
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

	_step_skill_light_pulses(combat_delta)

	# Step delayed 3D sword/needle barrages
	var pdi: int = _pending_projectiles_3d.size() - 1
	while pdi >= 0:
		var pp: Dictionary = _pending_projectiles_3d[pdi]
		var rem_d: float = float(pp["delay"]) - combat_delta
		if rem_d <= 0.0:
			_pending_projectiles_3d.remove_at(pdi)
			spawn_flying_sword_3d(
				pp["from_2d"] as Vector2,
				pp["to_2d"] as Vector2,
				str(pp["element"]),
				float(pp["duration"]),
				0.0,
				float(pp["arc_height_m"]),
				str(pp["proj_kind"])
			)
		else:
			pp["delay"] = rem_d
		pdi -= 1

	# Step transient 3D slashes, projectiles, pooled ink afterimages, Q/E companion assists, and 5-element 3D spells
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
			var t_p: float = clampf(age_p / dur_p, 0.0, 1.0)
			var p0: Vector3 = pd["p0"] as Vector3
			var p1: Vector3 = pd["p1"] as Vector3
			var arc_h: float = float(pd.get("arc_h", 0.0))
			var cur_pos: Vector3 = p0.lerp(p1, t_p) + Vector3(0.0, sin(t_p * PI) * arc_h, 0.0)
			var next_t: float = minf(1.0, t_p + 0.05)
			var next_pos: Vector3 = p0.lerp(p1, next_t) + Vector3(0.0, sin(next_t * PI) * arc_h, 0.0)
			pnode.position = cur_pos
			if (next_pos - cur_pos).length_squared() > 0.0001:
				pnode.look_at_from_position(cur_pos, next_pos, Vector3.UP)
			var pmat: ShaderMaterial = pd.get("mat", null) as ShaderMaterial
			if pmat != null:
				pmat.set_shader_parameter("progress", t_p * 0.45)
				pmat.set_shader_parameter("time_sec", _anim_clock)
		i -= 1

	# Step pre-allocated pooled 3D ink afterimages
	for slot_a: Dictionary in _afterimage_pool:
		if not bool(slot_a.get("active", false)):
			continue
		var an: MeshInstance3D = slot_a["node"] as MeshInstance3D
		var amat: ShaderMaterial = slot_a["mat"] as ShaderMaterial
		var age_a: float = float(slot_a["age"]) + combat_delta
		var dur_a: float = float(slot_a["dur"])
		slot_a["age"] = age_a
		if not is_instance_valid(an) or age_a >= dur_a:
			slot_a["active"] = false
			if is_instance_valid(an):
				an.visible = false
		else:
			if amat != null:
				amat.set_shader_parameter("fade_progress", clampf(age_a / dur_a, 0.0, 1.0))

	i = active_afterimages.size() - 1
	while i >= 0:
		var ad: Dictionary = active_afterimages[i]
		var gnode: Node = ad.get("node", null) as Node
		var age_al: float = float(ad["age"]) + combat_delta
		var dur_al: float = float(ad["dur"])
		ad["age"] = age_al
		if not is_instance_valid(gnode) or age_al >= dur_al:
			if is_instance_valid(gnode):
				gnode.queue_free()
			active_afterimages.remove_at(i)
		i -= 1

	i = active_assists.size() - 1
	while i >= 0:
		var cd: Dictionary = active_assists[i]
		var cnode: ProceduralActor3D = cd["node"] as ProceduralActor3D
		var ctrail: WeaponTrailMod = cd.get("trail", null) as WeaponTrailMod
		var age_c: float = float(cd["age"]) + combat_delta
		var dur_c: float = float(cd["dur"])
		cd["age"] = age_c
		if not is_instance_valid(cnode) or age_c >= dur_c:
			if bool(cd.get("pooled", false)):
				if is_instance_valid(cnode):
					cnode.visible = false
				if ctrail != null and is_instance_valid(ctrail):
					ctrail.clear_trail()
			else:
				if is_instance_valid(cnode):
					cnode.queue_free()
				if ctrail != null and is_instance_valid(ctrail):
					ctrail.queue_free()
			active_assists.remove_at(i)
		else:
			var t_norm: float = age_c / dur_c
			var imp: Vector3 = cd["impact_3d"] as Vector3
			var st3: Vector3 = cd.get("start_3d", imp + Vector3(0.0, 2.0, 0.0)) as Vector3
			var clip_off: float = float(cd.get("clip_offset", 0.0))
			var clip_st_a: String = str(cd.get("clip_st", "assist_slam" if bool(cd["is_pei"]) else "assist_lotus"))
			var entry_dur: float = 0.20 if bool(cd["is_pei"]) else 0.18
			if age_c < entry_dur:
				var eu: float = clampf(age_c / entry_dur, 0.0, 1.0)
				var ease_in_drop: float = eu * eu * (3.0 - 2.0 * eu)
				cnode.position = st3.lerp(imp, ease_in_drop)
			elif t_norm > 0.74:
				var out_u: float = clampf((t_norm - 0.74) / 0.26, 0.0, 1.0)
				var back_dir3: Vector3 = (st3 - imp)
				back_dir3.y = 0.0
				if back_dir3.length_squared() > 0.01:
					back_dir3 = back_dir3.normalized() * 1.15
				cnode.position = imp + back_dir3 * (out_u * out_u) + Vector3(0.0, 0.22 * out_u, 0.0)
			else:
				cnode.position = imp
			var alpha_in: float = clampf(age_c / 0.09, 0.0, 1.0)
			var alpha_out: float = 1.0 - smoothstep(0.74, 1.0, t_norm)
			var alpha_c: float = alpha_in * alpha_out
			cnode.step_pose_3d(cd["facing"] as Vector2, clip_st_a, clip_off + age_c, combat_delta, 2, maxf(0.0, 0.24 - age_c), alpha_c, 0.0)
			if ctrail != null and is_instance_valid(ctrail):
				var awpts: Dictionary = cnode.get_weapon_ribbon_points_3d()
				ctrail.step_trail(
					combat_delta,
					age_c >= 0.08 and age_c < 0.42 and bool(awpts.get("valid", false)),
					awpts.get("grip", Vector3.ZERO) as Vector3,
					awpts.get("tip", Vector3.ZERO) as Vector3,
					"gold_assist"
				)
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
			var rt: float = clampf(age_r / dur_r, 0.0, 1.0)
			var sc: float = lerpf(0.38, 1.48, 1.0 - pow(1.0 - rt, 1.8))
			rnode.scale = Vector3(sc, lerpf(1.0, 0.22, rt), sc)
			rnode.rotation.y += float(rd.get("rot_speed", 0.8)) * combat_delta
			var rmat_s: ShaderMaterial = rd.get("mat", null) as ShaderMaterial
			if rmat_s != null:
				rmat_s.set_shader_parameter("progress", rt)
				rmat_s.set_shader_parameter("time_sec", _anim_clock)
		i -= 1

	i = active_spells_3d.size() - 1
	while i >= 0:
		var spd: Dictionary = active_spells_3d[i]
		var spn: MeshInstance3D = spd["node"] as MeshInstance3D
		var age_s: float = float(spd["age"]) + combat_delta
		var dur_s: float = float(spd["dur"])
		spd["age"] = age_s
		if not is_instance_valid(spn) or age_s >= dur_s:
			if is_instance_valid(spn):
				spn.queue_free()
			active_spells_3d.remove_at(i)
		else:
			var st_n: float = clampf(age_s / dur_s, 0.0, 1.0)
			var mode_s: String = str(spd["mode"])
			var sc0_v: Vector3 = spd["sc0"] as Vector3
			var sc1_v: Vector3 = spd["sc1"] as Vector3
			if mode_s == "earth_crag":
				var rise: float = clampf(st_n / 0.20, 0.0, 1.0)
				var settle: float = 1.0 if st_n < 0.72 else clampf((1.0 - st_n) / 0.28, 0.0, 1.0)
				var ease_y: float = (1.0 - pow(1.0 - rise, 2.5)) * settle
				spn.scale = Vector3(lerpf(sc0_v.x, sc1_v.x, rise), maxf(0.04, sc1_v.y * ease_y), lerpf(sc0_v.z, sc1_v.z, rise))
			else:
				var ease_s: float = 1.0 - pow(1.0 - st_n, 1.75)
				spn.position = (spd["p0"] as Vector3).lerp(spd["p1"] as Vector3, ease_s)
				spn.scale = sc0_v.lerp(sc1_v, ease_s)
			var r_spd: float = float(spd.get("rot_speed", 0.0))
			if absf(r_spd) > 0.001:
				spn.rotation.y += r_spd * combat_delta
			var spmat: ShaderMaterial = spd.get("mat", null) as ShaderMaterial
			if spmat != null:
				spmat.set_shader_parameter("progress", st_n)
				spmat.set_shader_parameter("time_sec", _anim_clock)
		i -= 1

	i = active_dummy_chips.size() - 1
	while i >= 0:
		var cd_chip: Dictionary = active_dummy_chips[i]
		var cnode_m: MeshInstance3D = cd_chip["node"] as MeshInstance3D
		var age_dc: float = float(cd_chip["age"]) + combat_delta
		var dur_dc: float = float(cd_chip["dur"])
		cd_chip["age"] = age_dc
		if not is_instance_valid(cnode_m) or age_dc >= dur_dc:
			if is_instance_valid(cnode_m):
				cnode_m.queue_free()
			active_dummy_chips.remove_at(i)
		else:
			var vel_dc: Vector3 = cd_chip["vel"] as Vector3
			vel_dc.y -= 8.2 * combat_delta
			cd_chip["vel"] = vel_dc
			cnode_m.position += vel_dc * combat_delta
			var sp_dc: Vector3 = cd_chip["spin"] as Vector3
			cnode_m.rotation += sp_dc * combat_delta
			var mat_dc: StandardMaterial3D = cd_chip.get("mat", null) as StandardMaterial3D
			if mat_dc != null:
				mat_dc.albedo_color.a = clampf(1.0 - (age_dc / dur_dc), 0.0, 1.0) * 0.94
		i -= 1

	i = active_painted_cards_3d.size() - 1
	while i >= 0:
		var pcd: Dictionary = active_painted_cards_3d[i]
		var pcn: MeshInstance3D = pcd["node"] as MeshInstance3D
		var age_pc: float = float(pcd["age"]) + combat_delta
		var dur_pc: float = float(pcd["dur"])
		pcd["age"] = age_pc
		if not is_instance_valid(pcn) or age_pc >= dur_pc:
			if is_instance_valid(pcn):
				pcn.queue_free()
			active_painted_cards_3d.remove_at(i)
		else:
			var t_pc: float = clampf(age_pc / dur_pc, 0.0, 1.0)
			var ease_pc: float = 1.0 - pow(1.0 - t_pc, 1.85)
			pcn.position = (pcd["p0"] as Vector3).lerp(pcd["p1"] as Vector3, ease_pc)
			var base_b: Basis = pcd["base_b"] as Basis
			var spin_v: float = float(pcd.get("spin", 0.0))
			if absf(spin_v) > 0.001:
				pcn.basis = base_b * Basis(Vector3.BACK, spin_v * age_pc)
			else:
				pcn.basis = base_b
			pcn.scale = (pcd["sc0"] as Vector3).lerp(pcd["sc1"] as Vector3, ease_pc)
			var pcmat: ShaderMaterial = pcd.get("mat", null) as ShaderMaterial
			if pcmat != null:
				pcmat.set_shader_parameter("progress", t_pc)
				pcmat.set_shader_parameter("time_sec", _anim_clock)
		i -= 1

	for slot_p: Dictionary in _combat_particle_pool:
		if not bool(slot_p.get("active", false)):
			continue
		var age_pp: float = float(slot_p["age"]) + combat_delta
		var dur_pp: float = float(slot_p["dur"])
		slot_p["age"] = age_pp
		var cpn2: CPUParticles3D = slot_p.get("node", null) as CPUParticles3D
		if not is_instance_valid(cpn2) or age_pp >= dur_pp:
			slot_p["active"] = false
			if is_instance_valid(cpn2):
				cpn2.emitting = false
				cpn2.visible = false

