class_name TripoWorldAssetLoader3D
extends Node3D
## TA-08 / AB-13 v0.9.0：第一章静态世界重器、宋明地标古建与兵刃背饰统一加载与视距 LOD 包装器
## - 静态缓存 PackedScene 与 Shader，保障三区无缝过图耗时远低于 1.5s 门禁（T4-W4-01）；
## - 严格分离 LOD0 / LOD1 显隐（杜绝双层网格叠压闪烁），接入 `npr_tripo_world_prop.gdshader` 矿物色阶与屋檐 55% 半透遮挡；
## - 在 NOTIFICATION_PREDELETE 中主动清空 surface_override_material，根除同步 Node.free() 时的 GLES3 材质析构报错。

const WORLD_PROP_SHADER_PATH: String = "res://src/presentation/shaders_3d/npr_tripo_world_prop.gdshader"
const PROP_OUTLINE_SHADER_PATH: String = "res://src/presentation/shaders_3d/npr_wuxia_outline.gdshader"

const ASSET_PATHS: Dictionary = {
	"wpn_gu_qingfeng_sword": "res://assets/models/weapons/wpn_gu_qingfeng_sword.glb",
	"wpn_gu_scabbard": "res://assets/models/weapons/wpn_gu_scabbard.glb",
	"prop_gu_broken_jade_box": "res://assets/models/props/prop_gu_broken_jade_box.glb",
	"prop_shen_herb_basket": "res://assets/models/props/prop_shen_herb_basket.glb",
	"wpn_pei_frost_blade": "res://assets/models/weapons/wpn_pei_frost_blade.glb",
	"wpn_rogue_saber": "res://assets/models/weapons/wpn_rogue_saber.glb",
	"wpn_shaman_staff": "res://assets/models/weapons/wpn_shaman_staff.glb",
	"prop_spirit_stele": "res://assets/models/world/prop_spirit_stele.glb",
	"prop_alchemy_cauldron": "res://assets/models/world/prop_alchemy_cauldron.glb",
	"arch_yaolu_main_hall": "res://assets/models/world/arch_yaolu_main_hall.glb",
	"arch_stone_arch_bridge": "res://assets/models/world/arch_stone_arch_bridge.glb",
	"arch_qinglan_ruined_temple": "res://assets/models/world/arch_qinglan_ruined_temple.glb",
	"prop_peddler_stall": "res://assets/models/world/prop_peddler_stall.glb",
	"prop_yaolu_counter": "res://assets/models/world/prop_yaolu_counter.glb",
	"prop_discarded_pill_basket": "res://assets/models/world/prop_discarded_pill_basket.glb",
	"prop_spirit_herb_node": "res://assets/models/world/prop_spirit_herb_node.glb",
	"prop_corrupt_sludge_barrel": "res://assets/models/world/prop_corrupt_sludge_barrel.glb",
}

static var _packed_cache: Dictionary = {}
static var _prop_shader: Shader = null
static var _prop_outline_shader: Shader = null

var asset_key: String = ""
var lod_meshes: Array[MeshInstance3D] = []
var lod_tri_counts: Array[int] = []
var primary_mat: ShaderMaterial = null
var outline_mat: ShaderMaterial = null
var active_lod_level: int = 0
var _base_cast_shadow: bool = true


static func get_packed_scene(key_or_path: String) -> PackedScene:
	var res_path: String = str(ASSET_PATHS.get(key_or_path, key_or_path))
	if _packed_cache.has(res_path):
		return _packed_cache[res_path] as PackedScene
	if not ResourceLoader.exists(res_path):
		return null
	var ps: PackedScene = load(res_path) as PackedScene
	if ps != null:
		_packed_cache[res_path] = ps
	return ps


static func _get_world_prop_shader() -> Shader:
	if _prop_shader == null and ResourceLoader.exists(WORLD_PROP_SHADER_PATH):
		_prop_shader = load(WORLD_PROP_SHADER_PATH) as Shader
	return _prop_shader


static func _get_prop_outline_shader() -> Shader:
	if _prop_outline_shader == null and ResourceLoader.exists(PROP_OUTLINE_SHADER_PATH):
		_prop_outline_shader = load(PROP_OUTLINE_SHADER_PATH) as Shader
	return _prop_outline_shader


static func spawn_world_landmark(
	parent: Node3D,
	node_name: String,
	p_asset_key: String,
	pos_3d: Vector3,
	yaw_deg: float = 0.0,
	scale_vec: Vector3 = Vector3.ONE,
	opts: Dictionary = {}
) -> Dictionary:
	var inst: TripoWorldAssetLoader3D = TripoWorldAssetLoader3D.new()
	inst.name = node_name
	inst.position = pos_3d
	inst.rotation_degrees.y = yaw_deg
	inst.scale = scale_vec
	parent.add_child(inst)
	var ok: bool = inst.setup_static_asset(p_asset_key, opts)
	return {
		"ok": ok,
		"root": inst,
		"roof_mat": inst.primary_mat,
	}


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if primary_mat != null:
			primary_mat.next_pass = null
		for lmi: MeshInstance3D in lod_meshes:
			if is_instance_valid(lmi) and lmi.mesh != null:
				for si: int in range(lmi.mesh.get_surface_count()):
					lmi.set_surface_override_material(si, null)


static func _count_mesh_tris(m: Mesh) -> int:
	if m == null:
		return 0
	if m is ArrayMesh:
		var am: ArrayMesh = m as ArrayMesh
		var total: int = 0
		for si: int in range(am.get_surface_count()):
			var ilen: int = am.surface_get_array_index_len(si)
			total += (ilen / 3) if ilen > 0 else (am.surface_get_array_len(si) / 3)
		return total
	return int(m.get_faces().size() / 3.0)


func setup_static_asset(p_key_or_path: String, opts: Dictionary = {}) -> bool:
	asset_key = p_key_or_path
	var ps: PackedScene = get_packed_scene(p_key_or_path)
	if ps == null:
		return false
	var root_n: Node3D = ps.instantiate() as Node3D
	if root_n == null:
		return false
	root_n.name = "GlbStaticRoot"
	add_child(root_n)

	var lod_map: Dictionary = {}
	for n: Node in root_n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		if mi.name.contains("_LOD0"):
			lod_map[0] = mi
		elif mi.name.contains("_LOD1"):
			lod_map[1] = mi
		elif mi.name.contains("_LOD2"):
			lod_map[2] = mi
		elif not lod_map.has(0):
			lod_map[0] = mi

	lod_meshes.clear()
	lod_tri_counts.clear()
	for lv: int in [0, 1, 2]:
		if lod_map.has(lv):
			var lmi: MeshInstance3D = lod_map[lv] as MeshInstance3D
			lod_meshes.append(lmi)
			lod_tri_counts.append(_count_mesh_tris(lmi.mesh))

	if lod_meshes.is_empty():
		return false

	var sh: Shader = _get_world_prop_shader()
	var src_mi: MeshInstance3D = lod_meshes[0]
	var orig_mat: Material = src_mi.get_active_material(0)
	if orig_mat == null and src_mi.mesh.get_surface_count() > 0:
		orig_mat = src_mi.mesh.surface_get_material(0)

	if sh != null:
		primary_mat = ShaderMaterial.new()
		primary_mat.shader = sh
		primary_mat.set_shader_parameter("roof_alpha", 1.0)
		primary_mat.set_shader_parameter("roof_cutaway_min_y", float(opts.get("roof_cutaway_min_y", 2.15)))
		primary_mat.set_shader_parameter("ground_ao_height", float(opts.get("ground_ao_height", 0.45)))
		primary_mat.set_shader_parameter("ground_ao_strength", float(opts.get("ground_ao_strength", 0.22)))
		if opts.has("emissive_tint"):
			var et: Color = opts["emissive_tint"] as Color
			primary_mat.set_shader_parameter("emissive_tint", Vector3(et.r, et.g, et.b))
		primary_mat.set_shader_parameter("emissive_strength", float(opts.get("emissive_strength", 0.0)))

		if bool(opts.get("is_actor_attachment", false)):
			var osh: Shader = _get_prop_outline_shader()
			if osh != null:
				outline_mat = ShaderMaterial.new()
				outline_mat.shader = osh
				outline_mat.set_shader_parameter("is_humanoid_face_mask", false)
				outline_mat.set_shader_parameter("ink_color", Color(0.07, 0.09, 0.11, 1.0))
				outline_mat.set_shader_parameter("outline_width", 0.0018)
				outline_mat.set_shader_parameter("max_screen_px", 0.60)
				outline_mat.set_shader_parameter("painted_screen_px", 1.06)
				outline_mat.set_shader_parameter("mesh_to_meter", 1.0)
				primary_mat.next_pass = outline_mat

		if orig_mat is BaseMaterial3D:
			var bm: BaseMaterial3D = orig_mat as BaseMaterial3D
			if bm.albedo_texture != null:
				primary_mat.set_shader_parameter("albedo_tex", bm.albedo_texture)
			if bm.normal_texture != null:
				primary_mat.set_shader_parameter("has_normal_tex", true)
				primary_mat.set_shader_parameter("normal_tex", bm.normal_texture)
			else:
				primary_mat.set_shader_parameter("has_normal_tex", false)
			var orm_t: Texture2D = bm.orm_texture if bm.orm_texture != null else bm.roughness_texture
			if orm_t != null:
				primary_mat.set_shader_parameter("has_orm_tex", true)
				primary_mat.set_shader_parameter("orm_tex", orm_t)
			else:
				primary_mat.set_shader_parameter("has_orm_tex", false)

	_base_cast_shadow = bool(opts.get("cast_shadow", true))
	for i: int in range(lod_meshes.size()):
		var lmi2: MeshInstance3D = lod_meshes[i]
		lmi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _base_cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if primary_mat != null:
			for si: int in range(lmi2.mesh.get_surface_count()):
				lmi2.set_surface_override_material(si, primary_mat)
		lmi2.visible = (i == 0)
	active_lod_level = 0
	return true


func set_lod_level(lv: int) -> void:
	if lod_meshes.is_empty():
		return
	var clamped: int = clampi(lv, 0, lod_meshes.size() - 1)
	if clamped == active_lod_level:
		return
	active_lod_level = clamped
	for i: int in range(lod_meshes.size()):
		lod_meshes[i].visible = (i == clamped)


func set_painted_lighting(active: bool, shd_tint: Color, exp_gain: float = 1.04) -> void:
	if primary_mat != null:
		primary_mat.set_shader_parameter("painted_light_active", active)
		primary_mat.set_shader_parameter("painted_shadow_tint", Vector3(shd_tint.r, shd_tint.g, shd_tint.b))
		primary_mat.set_shader_parameter("painted_exposure_gain", exp_gain if active else 1.0)
	if outline_mat != null:
		outline_mat.set_shader_parameter("painted_light_active", active)


func set_painted_local_light(mult: Vector3) -> void:
	if primary_mat != null:
		primary_mat.set_shader_parameter("painted_local_light", mult)


func set_debug_raw_albedo_unshaded(enabled: bool, painted_active: bool) -> void:
	if primary_mat != null:
		primary_mat.set_shader_parameter("debug_raw_albedo_unshaded", enabled)
	if outline_mat != null:
		outline_mat.set_shader_parameter("painted_light_active", painted_active and not enabled)


func set_spirit_tint(tint: Color, weight: float) -> void:
	if primary_mat != null:
		primary_mat.set_shader_parameter("spirit_tint", Vector3(tint.r, tint.g, tint.b))
		primary_mat.set_shader_parameter("spirit_tint_w", clampf(weight, 0.0, 0.85))


func set_actor_tint(hit_flash_val: float, alpha_val: float, hit_tint: Vector3 = Vector3(0.42, 0.68, 0.70)) -> void:
	var al_c: float = clampf(alpha_val, 0.0, 1.0)
	if primary_mat != null:
		primary_mat.set_shader_parameter("hit_flash", clampf(hit_flash_val, 0.0, 1.0))
		primary_mat.set_shader_parameter("hit_flash_tint", hit_tint)
		primary_mat.set_shader_parameter("alpha_mul", al_c)
	if outline_mat != null:
		outline_mat.set_shader_parameter("alpha_mul", al_c)
	var shd_mode: GeometryInstance3D.ShadowCastingSetting = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if (_base_cast_shadow and al_c > 0.001)
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	for lmi: MeshInstance3D in lod_meshes:
		if is_instance_valid(lmi):
			lmi.cast_shadow = shd_mode
