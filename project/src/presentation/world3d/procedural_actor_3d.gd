class_name ProceduralActor3D
extends Node3D
## 100% 原生 Godot 4.3 3D API（Skeleton3D + Skin + SurfaceTool + BoneAttachment3D）三渲二角色、灵宠与巨兽首领
## 严格对齐 docs/design/20-art-bible.md AB-08 与 10-combat-system.md CB-08：
## - 零贴图拆件、零外部模型文件；真实三维交领广袖、百褶袍摆、束发道冠、断玉剑匣、三尺青锋与巨型双阶段雾隐狼王
## - 支持 360° 偏航旋转、LMB 三段流云拧腰连斩、Shift 御风残影瞬身、Q/E 协战天降演出，且在 Space 战术凝时下 100% 定格

const HeroGuChangqingMod = preload("res://src/presentation/world3d/actors/hero_gu_changqing_3d.gd")
const TripoCharacterRigMod = preload("res://src/presentation/world3d/actors/tripo_character_rig_3d.gd")
const TripoQuadrupedRigMod = preload("res://src/presentation/world3d/actors/tripo_quadruped_rig_3d.gd")

const HUMAN_PROFILES: Dictionary = {
	"gu_changqing": {
		"robe": Color(0.15, 0.25, 0.29, 0.82),
		"skirt": Color(0.12, 0.20, 0.24, 0.85),
		"trim": Color(0.68, 0.74, 0.73, 0.75),
		"belt": Color(0.24, 0.17, 0.12, 0.80),
		"hair": Color(0.09, 0.10, 0.12, 0.88),
		"crown": Color(0.38, 0.66, 0.62, 0.85),
		"wide_sleeve": true,
		"sword_style": "qingfeng",
		"back_prop": "sword_box",
		"hat": "none",
	},
	"pei_zhao": {
		"robe": Color(0.76, 0.72, 0.63, 0.78),
		"skirt": Color(0.70, 0.66, 0.57, 0.82),
		"trim": Color(0.68, 0.52, 0.26, 0.82),
		"belt": Color(0.46, 0.32, 0.16, 0.85),
		"hair": Color(0.10, 0.09, 0.09, 0.88),
		"crown": Color(0.74, 0.58, 0.28, 0.88),
		"wide_sleeve": false,
		"sword_style": "broadsword",
		"back_prop": "cape",
		"hat": "none",
	},
	"shen_qinghe": {
		"robe": Color(0.78, 0.79, 0.74, 0.74),
		"skirt": Color(0.24, 0.45, 0.37, 0.82),
		"trim": Color(0.34, 0.58, 0.48, 0.78),
		"belt": Color(0.30, 0.52, 0.43, 0.80),
		"hair": Color(0.11, 0.11, 0.13, 0.86),
		"crown": Color(0.44, 0.72, 0.60, 0.85),
		"wide_sleeve": true,
		"sword_style": "herb_vial",
		"back_prop": "herb_basket",
		"hat": "chignon",
	},
	"bamboo_rogue": {
		"robe": Color(0.16, 0.18, 0.20, 0.88),
		"skirt": Color(0.13, 0.15, 0.17, 0.90),
		"trim": Color(0.36, 0.31, 0.22, 0.82),
		"belt": Color(0.32, 0.22, 0.15, 0.85),
		"hair": Color(0.08, 0.08, 0.09, 0.88),
		"crown": Color(0.35, 0.30, 0.20, 0.85),
		"wide_sleeve": false,
		"sword_style": "twin_blades",
		"back_prop": "straw_cape",
		"hat": "bamboo_hat",
	},
	"miasma_shaman": {
		"robe": Color(0.28, 0.18, 0.27, 0.88),
		"skirt": Color(0.20, 0.14, 0.21, 0.90),
		"trim": Color(0.46, 0.28, 0.42, 0.84),
		"belt": Color(0.34, 0.26, 0.18, 0.85),
		"hair": Color(0.22, 0.20, 0.22, 0.88),
		"crown": Color(0.52, 0.36, 0.54, 0.98),
		"wide_sleeve": true,
		"sword_style": "shaman_staff",
		"back_prop": "none",
		"hat": "shaman_mask",
	},
	"npc_elder": {
		"robe": Color(0.48, 0.37, 0.24, 0.82),
		"skirt": Color(0.38, 0.30, 0.20, 0.84),
		"trim": Color(0.58, 0.49, 0.35, 0.78),
		"belt": Color(0.28, 0.21, 0.15, 0.82),
		"hair": Color(0.62, 0.62, 0.60, 0.82),
		"crown": Color(0.42, 0.35, 0.26, 0.80),
		"wide_sleeve": true,
		"sword_style": "wood_cane",
		"back_prop": "none",
		"hat": "none",
	},
	"npc_peddler": {
		"robe": Color(0.30, 0.34, 0.33, 0.82),
		"skirt": Color(0.25, 0.28, 0.28, 0.85),
		"trim": Color(0.52, 0.48, 0.38, 0.78),
		"belt": Color(0.35, 0.26, 0.17, 0.82),
		"hair": Color(0.14, 0.13, 0.12, 0.85),
		"crown": Color(0.48, 0.40, 0.26, 0.82),
		"wide_sleeve": false,
		"sword_style": "none",
		"back_prop": "herb_basket",
		"hat": "bamboo_hat",
	},
	"npc_apothecary": {
		"robe": Color(0.24, 0.36, 0.34, 0.82),
		"skirt": Color(0.20, 0.29, 0.28, 0.85),
		"trim": Color(0.64, 0.62, 0.52, 0.78),
		"belt": Color(0.30, 0.24, 0.16, 0.82),
		"hair": Color(0.24, 0.24, 0.25, 0.85),
		"crown": Color(0.30, 0.42, 0.38, 0.84),
		"wide_sleeve": true,
		"sword_style": "herb_vial",
		"back_prop": "none",
		"hat": "scholar_cap",
	},
	"npc_steward_zhou": {
		"robe": Color(0.24, 0.36, 0.34, 0.82),
		"skirt": Color(0.20, 0.29, 0.28, 0.85),
		"trim": Color(0.64, 0.62, 0.52, 0.78),
		"belt": Color(0.30, 0.24, 0.16, 0.82),
		"hair": Color(0.24, 0.24, 0.25, 0.85),
		"crown": Color(0.30, 0.42, 0.38, 0.84),
		"wide_sleeve": true,
		"sword_style": "herb_vial",
		"back_prop": "none",
		"hat": "scholar_cap",
	},
	"enemy_rogue_cultivator": {
		"robe": Color(0.16, 0.18, 0.20, 0.88),
		"skirt": Color(0.13, 0.15, 0.17, 0.90),
		"trim": Color(0.36, 0.31, 0.22, 0.82),
		"belt": Color(0.32, 0.22, 0.15, 0.85),
		"hair": Color(0.08, 0.08, 0.09, 0.88),
		"crown": Color(0.35, 0.30, 0.20, 0.85),
		"wide_sleeve": false,
		"sword_style": "twin_blades",
		"back_prop": "straw_cape",
		"hat": "bamboo_hat",
	},
	"enemy_miasma_shaman": {
		"robe": Color(0.28, 0.18, 0.27, 0.88),
		"skirt": Color(0.20, 0.14, 0.21, 0.90),
		"trim": Color(0.46, 0.28, 0.42, 0.84),
		"belt": Color(0.34, 0.26, 0.18, 0.85),
		"hair": Color(0.22, 0.20, 0.22, 0.88),
		"crown": Color(0.52, 0.36, 0.54, 0.98),
		"wide_sleeve": true,
		"sword_style": "shaman_staff",
		"back_prop": "none",
		"hat": "shaman_mask",
	},
}

const COL_SKIN: Color = Color(0.82, 0.71, 0.62, 0.42)
const COL_INNER_COLLAR: Color = Color(0.80, 0.79, 0.75, 0.60)
const COL_BOOTS: Color = Color(0.11, 0.12, 0.14, 0.88)
const COL_BLADE_STEEL: Color = Color(0.72, 0.78, 0.80, 0.80)
const COL_BLADE_JADE: Color = Color(0.46, 0.74, 0.71, 0.98)

static var _human_mesh_cache: Dictionary = {}
static var _beast_mesh_cache: Dictionary = {}
static var _sun_shadow_shader: Shader = null

var sprite_id: String = "gu_changqing"
var is_humanoid: bool = true
var is_boss_unit: bool = false
var is_golem_unit: bool = false

var skeleton: Skeleton3D = null
var skin_res: Skin = null
var body_mesh_inst: MeshInstance3D = null
var actor_mat: ShaderMaterial = null
var outline_mat: ShaderMaterial = null
var actor_surface_mats: Array[ShaderMaterial] = []
var outline_surface_mats: Array[ShaderMaterial] = []

var hand_r_attach: BoneAttachment3D = null
var forearm_l_attach: BoneAttachment3D = null
var chest_attach: BoneAttachment3D = null
var head_attach: BoneAttachment3D = null
var weapon_tip_marker: Marker3D = null
var chest_vfx_marker: Marker3D = null
var weapon_mesh_node: Node3D = null
var peaceful_hand_r_node: MeshInstance3D = null
var sheathed_hilt_node: Node3D = null
var tripo_rig: TripoCharacterRig3D = null
var quad_rig: TripoQuadrupedRig3D = null

var _orbit_swords_root: Node3D = null
var _orbit_sword_nodes: Array[Node3D] = []
var _orbit_count: int = 0
var _contact_shadow_discs: Array[MeshInstance3D] = []
var _contact_shadow_mat: ShaderMaterial = null
var _sun_shadow_decal_root: Node3D = null
var _sun_shadow_decal_mesh: MeshInstance3D = null
var _sun_shadow_decal_mat: ShaderMaterial = null
var _painted_light_active: bool = false
var _painted_sun_yaw: float = 0.7679

var _cur_yaw: float = 0.0
var _target_yaw: float = 0.0
var _yaw_initialized: bool = false
var _anim_state: String = "idle"
var _anim_clock: float = 0.0
var _combo_stage: int = 1
var _assist_leap_y: float = 0.0
var _standing_height_m: float = 1.76
var is_training_dummy: bool = false
var _dummy_base_mesh: MeshInstance3D = null
var _dummy_pivot: Node3D = null
var _dummy_tilt_vec: Vector2 = Vector2.ZERO
var _dummy_tilt_vel: Vector2 = Vector2.ZERO


func trigger_dummy_hit_impulse(hit_dir_2d: Vector2, strength: float = 1.0) -> void:
	if not is_training_dummy:
		return
	var d3 := Vector2(hit_dir_2d.x, hit_dir_2d.y / 0.573576436)
	if d3.length_squared() < 0.0001:
		d3 = Vector2(0.0, -1.0)
	else:
		d3 = d3.normalized()
	_dummy_tilt_vel += d3 * (6.8 * clampf(strength, 0.55, 1.90))


func get_dummy_tilt_deg() -> float:
	return rad_to_deg(_dummy_tilt_vec.length())


func _hit_dir_2d_to_local_3d(hit_dir_2d: Vector2) -> Vector3:
	var w3 := Vector3(hit_dir_2d.x, 0.0, hit_dir_2d.y / 0.573576436)
	if w3.length_squared() < 0.0001:
		return Vector3(0.0, 0.0, -1.0)
	w3 = w3.normalized()
	return (Basis(Vector3.UP, -_cur_yaw) * w3).normalized()


func set_hit_feedback_context(hit_tint: Color, hit_dir_2d: Vector2) -> void:
	var tint_v := Vector3(hit_tint.r, hit_tint.g, hit_tint.b)
	var loc_dir: Vector3 = _hit_dir_2d_to_local_3d(hit_dir_2d)
	if tripo_rig != null and is_instance_valid(tripo_rig):
		tripo_rig.hit_flash_tint = tint_v
		tripo_rig.hit_dir_local = loc_dir
	elif quad_rig != null and is_instance_valid(quad_rig):
		quad_rig.hit_flash_tint = tint_v
		quad_rig.hit_dir_local = loc_dir


func trigger_upper_body_shudder_2d(hit_dir_2d: Vector2, dur_sec: float = 0.18) -> void:
	var loc_dir: Vector3 = _hit_dir_2d_to_local_3d(hit_dir_2d)
	if tripo_rig != null and is_instance_valid(tripo_rig):
		tripo_rig.trigger_upper_body_shudder(loc_dir, dur_sec)
	elif quad_rig != null and is_instance_valid(quad_rig):
		quad_rig.trigger_upper_body_shudder(loc_dir, dur_sec)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _sun_shadow_decal_mesh != null and is_instance_valid(_sun_shadow_decal_mesh):
			_sun_shadow_decal_mesh.material_override = null
		for cmi: MeshInstance3D in _contact_shadow_discs:
			if is_instance_valid(cmi):
				cmi.material_override = null
		for sn: Node3D in _orbit_sword_nodes:
			if sn is MeshInstance3D and is_instance_valid(sn):
				(sn as MeshInstance3D).material_override = null
		if body_mesh_inst != null and is_instance_valid(body_mesh_inst):
			body_mesh_inst.material_override = null
		if actor_mat != null:
			actor_mat.next_pass = null


func _spawn_actor_contact_disc(radius: float, strength: float, local_pos: Vector3) -> void:
	var cmi: MeshInstance3D = SongArchBuilder3D.spawn_contact_shadow_disc_node(self, radius, strength, local_pos)
	if cmi == null:
		return
	if _contact_shadow_mat == null and cmi.material_override is ShaderMaterial:
		_contact_shadow_mat = (cmi.material_override as ShaderMaterial).duplicate() as ShaderMaterial
	if _contact_shadow_mat != null:
		cmi.material_override = _contact_shadow_mat
	_contact_shadow_discs.append(cmi)


func _spawn_actor_sun_shadow_decal(half_w: float, z_back: float, z_fwd: float) -> void:
	if _sun_shadow_shader == null:
		_sun_shadow_shader = load("res://src/presentation/shaders_3d/actor_directional_shadow_mul.gdshader") as Shader
	if _sun_shadow_shader == null:
		return
	_sun_shadow_decal_root = Node3D.new()
	_sun_shadow_decal_root.name = "ActorSunShadowDecalRoot3D"
	_sun_shadow_decal_root.visible = _painted_light_active
	add_child(_sun_shadow_decal_root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y_h: float = 0.012
	var p0 := Vector3(-half_w, y_h, z_back)
	var p1 := Vector3(half_w, y_h, z_back)
	var p2 := Vector3(half_w, y_h, z_fwd)
	var p3 := Vector3(-half_w, y_h, z_fwd)
	st.set_normal(Vector3.UP)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p0)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(p1)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(p2)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p0)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(p2)
	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(p3)

	_sun_shadow_decal_mat = ShaderMaterial.new()
	_sun_shadow_decal_mat.shader = _sun_shadow_shader
	_sun_shadow_decal_mat.set_shader_parameter("shadow_opacity", 0.44)

	_sun_shadow_decal_mesh = MeshInstance3D.new()
	_sun_shadow_decal_mesh.name = "ActorSunShadowDecal3D"
	_sun_shadow_decal_mesh.mesh = st.commit()
	_sun_shadow_decal_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sun_shadow_decal_mesh.layers = 1
	_sun_shadow_decal_mesh.material_override = _sun_shadow_decal_mat
	_sun_shadow_decal_root.add_child(_sun_shadow_decal_mesh)


func set_gaze_target_world(world_pos: Vector3, enabled: bool = true) -> void:
	if tripo_rig != null and is_instance_valid(tripo_rig):
		tripo_rig.has_gaze_target = enabled
		tripo_rig.gaze_target_world = world_pos


func set_npc_talking(talking: bool) -> void:
	if tripo_rig != null and is_instance_valid(tripo_rig):
		tripo_rig.is_talking_npc = talking


func set_painted_local_light(mult: Vector3) -> void:
	if tripo_rig != null and is_instance_valid(tripo_rig):
		if tripo_rig.character_mat != null:
			tripo_rig.character_mat.set_shader_parameter("painted_local_light", mult)
		if tripo_rig.eyeball_mat != null:
			tripo_rig.eyeball_mat.set_shader_parameter("painted_local_light", mult)
		for prop_n: Node3D in [tripo_rig.weapon_mesh_node, tripo_rig.scabbard_mesh_node, tripo_rig.dorsal_prop_node]:
			if prop_n is TripoWorldAssetLoader3D and is_instance_valid(prop_n):
				(prop_n as TripoWorldAssetLoader3D).set_painted_local_light(mult)
	elif quad_rig != null and is_instance_valid(quad_rig) and quad_rig.character_mat != null:
		quad_rig.character_mat.set_shader_parameter("painted_local_light", mult)
	elif is_training_dummy and actor_mat != null:
		actor_mat.set_shader_parameter("painted_local_light", mult)


func set_painted_skill_light(rgb: Vector3) -> void:
	var clamped := Vector3(clampf(rgb.x, -0.18, 0.18), clampf(rgb.y, -0.18, 0.18), clampf(rgb.z, -0.18, 0.18))
	if tripo_rig != null and is_instance_valid(tripo_rig) and tripo_rig.character_mat != null:
		tripo_rig.character_mat.set_shader_parameter("painted_skill_light", clamped)
	elif quad_rig != null and is_instance_valid(quad_rig) and quad_rig.character_mat != null:
		quad_rig.character_mat.set_shader_parameter("painted_skill_light", clamped)


func set_status_aura(tint: Color, weight: float) -> void:
	var w: float = clampf(weight, 0.0, 1.0)
	var tv := Vector3(tint.r, tint.g, tint.b)
	if tripo_rig != null and is_instance_valid(tripo_rig) and tripo_rig.character_mat != null:
		tripo_rig.character_mat.set_shader_parameter("status_aura_tint", tv)
		tripo_rig.character_mat.set_shader_parameter("status_aura_w", w)
	elif quad_rig != null and is_instance_valid(quad_rig) and quad_rig.character_mat != null:
		quad_rig.character_mat.set_shader_parameter("status_aura_tint", tv)
		quad_rig.character_mat.set_shader_parameter("status_aura_w", w)


func get_weapon_ribbon_points_3d() -> Dictionary:
	if (not is_humanoid) or is_training_dummy:
		return {"valid": false}
	if tripo_rig != null and is_instance_valid(tripo_rig):
		if tripo_rig.weapon_mesh_node != null and is_instance_valid(tripo_rig.weapon_mesh_node) and tripo_rig.weapon_tip_marker != null and is_instance_valid(tripo_rig.weapon_tip_marker):
			var g_p: Vector3 = tripo_rig.sword_grip_world
			var t_p: Vector3 = tripo_rig.sword_tip_world
			if g_p.distance_squared_to(t_p) > 0.02:
				return {"valid": true, "grip": g_p, "tip": t_p}
			if tripo_rig.weapon_mesh_node.is_inside_tree() and tripo_rig.weapon_tip_marker.is_inside_tree():
				var g2: Vector3 = tripo_rig.weapon_mesh_node.global_position
				var t2: Vector3 = tripo_rig.weapon_tip_marker.global_position
				if g2.distance_squared_to(t2) > 0.02:
					return {"valid": true, "grip": g2, "tip": t2}
	if hand_r_attach != null and is_instance_valid(hand_r_attach) and weapon_tip_marker != null and is_instance_valid(weapon_tip_marker):
		if hand_r_attach.is_inside_tree() and weapon_tip_marker.is_inside_tree():
			var gh: Vector3 = hand_r_attach.global_position
			var th: Vector3 = weapon_tip_marker.global_position
			if gh.distance_squared_to(th) > 0.02:
				return {"valid": true, "grip": gh, "tip": th}
	return {"valid": false}


func set_painted_zone_lighting(
	active: bool,
	amb_col: Color,
	shd_tint: Color,
	sun_dir: Vector3 = Vector3(0.4557, -0.7547, 0.4719),
	ref_sat: float = 0.24
) -> void:
	_painted_light_active = active
	if absf(sun_dir.x) > 0.001 or absf(sun_dir.z) > 0.001:
		_painted_sun_yaw = atan2(sun_dir.x, sun_dir.z)

	var cmat: ShaderMaterial = null
	var omat: ShaderMaterial = null
	if tripo_rig != null and is_instance_valid(tripo_rig):
		cmat = tripo_rig.character_mat
		omat = tripo_rig.outline_mat
	elif quad_rig != null and is_instance_valid(quad_rig):
		cmat = quad_rig.character_mat
		omat = quad_rig.outline_mat
	var emat: ShaderMaterial = null
	if tripo_rig != null and is_instance_valid(tripo_rig):
		emat = tripo_rig.eyeball_mat
	if cmat != null:
		cmat.set_shader_parameter("painted_light_active", active)
		cmat.set_shader_parameter("painted_ambient_color", Vector3(amb_col.r, amb_col.g, amb_col.b))
		cmat.set_shader_parameter("painted_shadow_tint", Vector3(shd_tint.r, shd_tint.g, shd_tint.b))
		cmat.set_shader_parameter("painted_target_sat", clampf(ref_sat, 0.14, 0.42))
		var exp_gain: float = 1.04
		var exp_shoulder: float = 0.85
		match sprite_id:
			"gu_changqing":
				# E2: Converge street primary robe ratio to ~0.71-0.73 calm deep cyan (深青色) matching companions
				exp_gain = 2.26
				exp_shoulder = 0.88
			"shen_qinghe":
				exp_gain = 0.92
				exp_shoulder = 0.86
			"pei_zhao":
				exp_gain = 0.60
				exp_shoulder = 0.82
			"npc_elder":
				exp_gain = 1.04
				exp_shoulder = 0.82
			"npc_peddler":
				exp_gain = 1.04
				exp_shoulder = 0.84
			"npc_steward_zhou", "npc_apothecary":
				exp_gain = 1.95
				exp_shoulder = 0.86
			"enemy_rogue_cultivator", "bamboo_rogue":
				exp_gain = 1.75
				exp_shoulder = 0.86
			"enemy_miasma_shaman", "miasma_shaman":
				exp_gain = 1.48
				exp_shoulder = 0.86
			"enemy_wood_golem", "wood_golem":
				exp_gain = 1.32
				exp_shoulder = 0.86
			"boss_mist_wolf_king":
				exp_gain = 1.24
				exp_shoulder = 0.86
			"enemy_rot_wolf", "wolf_pup":
				exp_gain = 1.22
				exp_shoulder = 0.85
			"pet_fire_fox":
				exp_gain = 0.94
				exp_shoulder = 0.84
			"pet_spirit_turtle":
				exp_gain = 1.16
				exp_shoulder = 0.85
		cmat.set_shader_parameter("painted_exposure_gain", exp_gain if active else 1.0)
		cmat.set_shader_parameter("painted_exposure_shoulder", exp_shoulder)
	if omat != null:
		omat.set_shader_parameter("painted_light_active", active)
	if emat != null:
		emat.set_shader_parameter("painted_light_active", active)
	if tripo_rig != null and is_instance_valid(tripo_rig):
		var prop_exp: float = 1.08 if sprite_id == "gu_changqing" else (0.94 if sprite_id == "pei_zhao" else 1.02)
		for prop_n: Node3D in [tripo_rig.weapon_mesh_node, tripo_rig.scabbard_mesh_node, tripo_rig.dorsal_prop_node]:
			if prop_n is TripoWorldAssetLoader3D and is_instance_valid(prop_n):
				(prop_n as TripoWorldAssetLoader3D).set_painted_lighting(active, shd_tint, prop_exp)
	if is_training_dummy and actor_mat != null:
		actor_mat.set_shader_parameter("painted_light_active", active)
		actor_mat.set_shader_parameter("painted_shadow_tint", Vector3(shd_tint.r, shd_tint.g, shd_tint.b))

	if _contact_shadow_mat != null:
		if active:
			_contact_shadow_mat.set_shader_parameter("shadow_color", Color(shd_tint.r * 0.18, shd_tint.g * 0.20, shd_tint.b * 0.23, 0.50))
		else:
			_contact_shadow_mat.set_shader_parameter("shadow_color", Color(0.05, 0.08, 0.10, 0.46))

	if _sun_shadow_decal_mat != null:
		_sun_shadow_decal_mat.set_shader_parameter("shadow_tint", Vector3(shd_tint.r, shd_tint.g, shd_tint.b))
		_sun_shadow_decal_mat.set_shader_parameter("shadow_opacity", 0.44)
	if _sun_shadow_decal_root != null and is_instance_valid(_sun_shadow_decal_root):
		_sun_shadow_decal_root.visible = active
		_sun_shadow_decal_root.rotation.y = _painted_sun_yaw - rotation.y


func set_debug_raw_albedo_unshaded(enabled: bool) -> void:
	var cmat: ShaderMaterial = null
	var omat: ShaderMaterial = null
	if tripo_rig != null and is_instance_valid(tripo_rig):
		cmat = tripo_rig.character_mat
		omat = tripo_rig.outline_mat
		for prop_n: Node3D in [tripo_rig.weapon_mesh_node, tripo_rig.scabbard_mesh_node, tripo_rig.dorsal_prop_node]:
			if prop_n is TripoWorldAssetLoader3D and is_instance_valid(prop_n):
				(prop_n as TripoWorldAssetLoader3D).set_debug_raw_albedo_unshaded(enabled, _painted_light_active)
	elif quad_rig != null and is_instance_valid(quad_rig):
		cmat = quad_rig.character_mat
		omat = quad_rig.outline_mat
	if cmat != null:
		cmat.set_shader_parameter("debug_raw_albedo_unshaded", enabled)
	if omat != null:
		omat.set_shader_parameter("painted_light_active", _painted_light_active and not enabled)
	if _sun_shadow_decal_root != null and is_instance_valid(_sun_shadow_decal_root):
		_sun_shadow_decal_root.visible = _painted_light_active and not enabled


func setup_character_3d(p_sprite_id: String, p_scale_mult: float = 1.0) -> void:
	sprite_id = p_sprite_id
	if _sun_shadow_decal_mesh != null and is_instance_valid(_sun_shadow_decal_mesh):
		_sun_shadow_decal_mesh.material_override = null
	_sun_shadow_decal_root = null
	_sun_shadow_decal_mesh = null
	_sun_shadow_decal_mat = null
	for cmi_old: MeshInstance3D in _contact_shadow_discs:
		if is_instance_valid(cmi_old):
			cmi_old.material_override = null
	_contact_shadow_discs.clear()
	_contact_shadow_mat = null
	for ch: Node in get_children():
		ch.queue_free()

	_orbit_sword_nodes.clear()
	_orbit_swords_root = null
	weapon_mesh_node = null
	sheathed_hilt_node = null
	tripo_rig = null
	quad_rig = null
	_dummy_base_mesh = null
	_dummy_pivot = null
	_dummy_tilt_vec = Vector2.ZERO
	_dummy_tilt_vel = Vector2.ZERO
	actor_surface_mats.clear()
	outline_surface_mats.clear()

	var actor_sh: Shader = load("res://src/presentation/shaders_3d/cel_ink_actor.gdshader") as Shader
	var out_sh: Shader = load("res://src/presentation/shaders_3d/ink_outline_hull.gdshader") as Shader
	outline_mat = ShaderMaterial.new()
	outline_mat.shader = out_sh
	outline_mat.set_shader_parameter("ink_color", Color(0.06, 0.07, 0.09, 1.0))
	var out_w: float = 0.0068
	if p_sprite_id == "boss_mist_wolf_king":
		out_w = 0.020
	elif p_sprite_id == "gu_changqing":
		out_w = 0.0028
	elif p_sprite_id == "training_wooden_dummy":
		out_w = 0.0036
	outline_mat.set_shader_parameter("outline_width", out_w)

	actor_mat = ShaderMaterial.new()
	actor_mat.shader = actor_sh
	actor_mat.next_pass = outline_mat

	is_training_dummy = (p_sprite_id == "training_wooden_dummy")
	is_boss_unit = (p_sprite_id == "boss_mist_wolf_king")
	is_golem_unit = (p_sprite_id == "wood_golem" or p_sprite_id == "enemy_wood_golem")
	var is_quad_beast: bool = is_boss_unit or p_sprite_id.contains("wolf") or p_sprite_id.contains("fox") or p_sprite_id.contains("turtle")
	is_humanoid = (not is_training_dummy) and (HUMAN_PROFILES.has(p_sprite_id) or is_golem_unit or not is_quad_beast)
	if is_training_dummy:
		_build_training_dummy_rig(p_scale_mult)
		return
	if DisplayServer.get_name() == "headless":
		return

	if TripoCharacterRigMod.is_available_for(p_sprite_id):
		var trig: TripoCharacterRig3D = TripoCharacterRigMod.new()
		trig.name = "TripoCharacterRig3D"
		add_child(trig)
		if trig.setup_humanoid(p_sprite_id):
			tripo_rig = trig
			skeleton = trig.skeleton
			body_mesh_inst = trig.body_mesh_inst
			weapon_tip_marker = trig.weapon_tip_marker
			chest_vfx_marker = trig.chest_vfx_marker
			weapon_mesh_node = trig.weapon_mesh_node
			sheathed_hilt_node = trig.sheathed_hilt_node
			var disc_r: float = 0.58 if is_golem_unit else 0.50
			_spawn_actor_contact_disc(disc_r, 0.88, Vector3.ZERO)
			_spawn_actor_sun_shadow_decal(0.42 if is_golem_unit else 0.34, -0.10, 1.18)
			var hum_scale: float = p_scale_mult * (1.22 if p_sprite_id == "gu_changqing" else 1.20)
			scale = Vector3.ONE * hum_scale
			_standing_height_m = trig.standing_height_m * hum_scale
			return
		push_warning("ProceduralActor3D: TripoCharacterRig3D setup_humanoid('%s') failed; falling back to procedural rig." % p_sprite_id)
		trig.free()

	if TripoQuadrupedRigMod.is_available_for(p_sprite_id):
		var qrig: TripoQuadrupedRig3D = TripoQuadrupedRigMod.new()
		qrig.name = "TripoQuadrupedRig3D"
		add_child(qrig)
		if qrig.setup_quadruped(p_sprite_id):
			quad_rig = qrig
			skeleton = qrig.skeleton
			body_mesh_inst = qrig.body_mesh_inst
			weapon_tip_marker = qrig.weapon_tip_marker
			chest_vfx_marker = qrig.chest_vfx_marker
			var q_disc_r: float = 1.42 if is_boss_unit else 0.54
			_spawn_actor_contact_disc(q_disc_r, 0.88 if is_boss_unit else 0.84, Vector3.ZERO)
			_spawn_actor_sun_shadow_decal(0.85 if is_boss_unit else 0.42, -0.18, 1.14)
			var q_scale: float = p_scale_mult * (1.06 if is_boss_unit else 1.12)
			scale = Vector3.ONE * q_scale
			_standing_height_m = qrig.standing_height_m * q_scale
			return
		push_warning("ProceduralActor3D: TripoQuadrupedRig3D setup_quadruped('%s') failed; falling back to procedural rig." % p_sprite_id)
		qrig.free()

	var btex: Texture2D = ProceduralTexAtelier3D.get_silk_brocade_tex()
	if btex != null:
		actor_mat.set_shader_parameter("use_brocade_tex", true)
		actor_mat.set_shader_parameter("brocade_tex", btex)

	if is_humanoid and not is_golem_unit:
		var brow_st: String = "sword"
		if p_sprite_id == "shen_qinghe":
			brow_st = "willow"
		elif p_sprite_id == "npc_elder":
			brow_st = "elder"
		var ftex: Texture2D = ProceduralTexAtelier3D.get_wuxia_face_tex(p_sprite_id, Color(0.86, 0.75, 0.66), brow_st)
		if ftex != null:
			actor_mat.set_shader_parameter("use_face_tex", true)
			actor_mat.set_shader_parameter("face_tex", ftex)

	if is_humanoid:
		_build_humanoid_rig(p_sprite_id, p_scale_mult)
		_spawn_actor_sun_shadow_decal(0.34, -0.10, 1.18)
	else:
		_build_beast_rig(p_sprite_id, p_scale_mult)
		_spawn_actor_sun_shadow_decal(0.42, -0.18, 1.14)


func _build_humanoid_rig(p_id: String, p_scale_mult: float) -> void:
	skeleton = Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	add_child(skeleton)

	# 14-bone anatomical wuxia rig (strictly FeetOrigin Y = 0.0)
	var b_root: int = skeleton.add_bone("root")
	skeleton.set_bone_rest(b_root, Transform3D.IDENTITY)
	var b_pelvis: int = skeleton.add_bone("pelvis")
	skeleton.set_bone_parent(b_pelvis, b_root)
	skeleton.set_bone_rest(b_pelvis, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.90, 0.0)))

	var b_spine: int = skeleton.add_bone("spine")
	skeleton.set_bone_parent(b_spine, b_pelvis)
	skeleton.set_bone_rest(b_spine, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.22, 0.0)))

	var b_chest: int = skeleton.add_bone("chest")
	skeleton.set_bone_parent(b_chest, b_spine)
	skeleton.set_bone_rest(b_chest, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.22, 0.0)))

	var b_head: int = skeleton.add_bone("head")
	skeleton.set_bone_parent(b_head, b_chest)
	skeleton.set_bone_rest(b_head, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.20, 0.0)))

	var b_arm_l: int = skeleton.add_bone("arm_l")
	skeleton.set_bone_parent(b_arm_l, b_chest)
	skeleton.set_bone_rest(b_arm_l, Transform3D(Basis.IDENTITY, Vector3(-0.20, 0.10, 0.0)))

	var b_fore_l: int = skeleton.add_bone("forearm_l")
	skeleton.set_bone_parent(b_fore_l, b_arm_l)
	skeleton.set_bone_rest(b_fore_l, Transform3D(Basis.IDENTITY, Vector3(-0.10, -0.25, 0.02)))

	var b_arm_r: int = skeleton.add_bone("arm_r")
	skeleton.set_bone_parent(b_arm_r, b_chest)
	skeleton.set_bone_rest(b_arm_r, Transform3D(Basis.IDENTITY, Vector3(0.20, 0.10, 0.0)))

	var b_fore_r: int = skeleton.add_bone("forearm_r")
	skeleton.set_bone_parent(b_fore_r, b_arm_r)
	skeleton.set_bone_rest(b_fore_r, Transform3D(Basis.IDENTITY, Vector3(0.10, -0.25, 0.04)))

	var b_hand_r: int = skeleton.add_bone("hand_r")
	skeleton.set_bone_parent(b_hand_r, b_fore_r)
	skeleton.set_bone_rest(b_hand_r, Transform3D(Basis.IDENTITY, Vector3(0.05, -0.20, 0.05)))

	var b_thigh_l: int = skeleton.add_bone("thigh_l")
	skeleton.set_bone_parent(b_thigh_l, b_pelvis)
	skeleton.set_bone_rest(b_thigh_l, Transform3D(Basis.IDENTITY, Vector3(-0.10, -0.04, 0.0)))

	var b_shin_l: int = skeleton.add_bone("shin_l")
	skeleton.set_bone_parent(b_shin_l, b_thigh_l)
	skeleton.set_bone_rest(b_shin_l, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.42, 0.0)))

	var b_thigh_r: int = skeleton.add_bone("thigh_r")
	skeleton.set_bone_parent(b_thigh_r, b_pelvis)
	skeleton.set_bone_rest(b_thigh_r, Transform3D(Basis.IDENTITY, Vector3(0.10, -0.04, 0.0)))

	var b_shin_r: int = skeleton.add_bone("shin_r")
	skeleton.set_bone_parent(b_shin_r, b_thigh_r)
	skeleton.set_bone_rest(b_shin_r, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.42, 0.0)))

	skin_res = Skin.new()
	for bi: int in range(skeleton.get_bone_count()):
		skin_res.add_bind(bi, skeleton.get_bone_global_rest(bi).affine_inverse())

	body_mesh_inst = MeshInstance3D.new()
	body_mesh_inst.name = "SkinnedBodyMesh"
	body_mesh_inst.skin = skin_res
	body_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	body_mesh_inst.mesh = _get_or_build_human_mesh(p_id)
	body_mesh_inst.material_override = actor_mat
	skeleton.add_child(body_mesh_inst)
	body_mesh_inst.skeleton = NodePath("..")

	# Grounded Foot Contact Shadow Disc (local cavity/contact AO regardless of world_y!)
	_spawn_actor_contact_disc(0.48, 0.82, Vector3.ZERO)

	# Attachments: Right-hand weapon, Left-forearm offhand weapon, Chest back-gear, Head hats/masks
	hand_r_attach = BoneAttachment3D.new()
	hand_r_attach.bone_name = "hand_r"
	skeleton.add_child(hand_r_attach)

	forearm_l_attach = BoneAttachment3D.new()
	forearm_l_attach.bone_name = "forearm_l"
	skeleton.add_child(forearm_l_attach)

	chest_attach = BoneAttachment3D.new()
	chest_attach.bone_name = "chest"
	skeleton.add_child(chest_attach)

	head_attach = BoneAttachment3D.new()
	head_attach.bone_name = "head"
	skeleton.add_child(head_attach)

	chest_vfx_marker = Marker3D.new()
	chest_vfx_marker.position = Vector3(0.0, 0.05, 0.16)
	chest_attach.add_child(chest_vfx_marker)

	weapon_tip_marker = Marker3D.new()
	weapon_tip_marker.position = Vector3(0.0, 0.0, 0.85)
	hand_r_attach.add_child(weapon_tip_marker)

	_attach_human_props(p_id)

	var stature_mult: float = 1.15
	if is_golem_unit:
		stature_mult = 1.38
	elif p_id == "gu_changqing":
		stature_mult = 1.22
	elif p_id == "pei_zhao":
		stature_mult = 1.24
	elif p_id == "shen_qinghe":
		stature_mult = 1.07
	var eff_scale: float = p_scale_mult * stature_mult
	scale = Vector3.ONE * eff_scale
	_standing_height_m = 1.78 * eff_scale


func _get_or_build_human_mesh(p_id: String) -> ArrayMesh:
	if _human_mesh_cache.has(p_id):
		return _human_mesh_cache[p_id] as ArrayMesh

	if p_id == "gu_changqing":
		var gu_mesh: ArrayMesh = HeroGuChangqingMod.build_skinned_body_mesh()
		_human_mesh_cache[p_id] = gu_mesh
		return gu_mesh

	if p_id == "wood_golem" or p_id == "enemy_wood_golem":
		var g_mesh: ArrayMesh = _build_wood_golem_mesh()
		_human_mesh_cache[p_id] = g_mesh
		return g_mesh

	var prof: Dictionary = HUMAN_PROFILES.get(p_id, HUMAN_PROFILES["gu_changqing"]) as Dictionary
	var raw_robe: Color = prof["robe"] as Color
	var raw_skirt: Color = prof["skirt"] as Color
	var raw_trim: Color = prof["trim"] as Color
	var raw_belt: Color = prof["belt"] as Color
	var raw_hair: Color = prof["hair"] as Color
	var raw_crown: Color = prof["crown"] as Color

	var col_robe: Color = Color(raw_robe.r, raw_robe.g, raw_robe.b, 0.75)
	var col_skirt: Color = Color(raw_skirt.r, raw_skirt.g, raw_skirt.b, 0.75)
	var col_trim: Color = Color(raw_trim.r, raw_trim.g, raw_trim.b, 0.75)
	var col_belt: Color = Color(raw_belt.r, raw_belt.g, raw_belt.b, 0.75)
	var col_hair: Color = Color(raw_hair.r, raw_hair.g, raw_hair.b, 0.62)
	var col_crown: Color = Color(raw_crown.r, raw_crown.g, raw_crown.b, 0.86)
	var col_skin_hand: Color = Color(0.88, 0.78, 0.70, 0.40)
	var col_skin_face: Color = Color(0.88, 0.78, 0.70, 0.50)
	var wide_sleeve: bool = bool(prof["wide_sleeve"])

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1. Grounded Martial Boots ONLY (Y = 0.000 .. 0.220m, weighted 100% to b_shin — ZERO upper-leg tube to ever clip through the robe skirt!)
	for leg_i: int in range(2):
		var lx: float = -0.095 if leg_i == 0 else 0.095
		var b_shin: int = 11 if leg_i == 0 else 13
		_add_skinned_loft_limb(
			st,
			[
				Vector3(lx, 0.0, 0.045),
				Vector3(lx, 0.055, 0.032),
				Vector3(lx, 0.14, 0.008),
				Vector3(lx, 0.23, 0.0),
			],
			[
				Vector2(0.064, 0.118),
				Vector2(0.060, 0.095),
				Vector2(0.056, 0.066),
				Vector2(0.048, 0.052),
			],
			10,
			[COL_BOOTS, COL_BOOTS, COL_BOOTS.lightened(0.05), COL_BOOTS],
			[
				PackedInt32Array([b_shin, 0, 0, 0]),
				PackedInt32Array([b_shin, 0, 0, 0]),
				PackedInt32Array([b_shin, 0, 0, 0]),
				PackedInt32Array([b_shin, 0, 0, 0]),
			],
			[
				PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
				PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
				PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
				PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
			]
		)

	# 2. Continuous 12-Pleat Flowing Hanfu Skirt with Hard-Edge Duplicated Hem Trim Ring (零锯齿襕衫底边！)
	var sk_ys: Array[float] = [0.13, 0.19, 0.1905, 0.34, 0.50, 0.66, 0.81, 0.93]
	var sk_cols: Array[Color] = [
		col_trim,
		col_trim,
		col_skirt,
		col_skirt,
		col_skirt.lightened(0.02),
		col_skirt.lightened(0.03),
		col_skirt.lightened(0.04),
		col_skirt.lightened(0.04),
	]
	var sk_rings: int = sk_ys.size() - 1
	var sk_segs: int = 28
	var sk_verts: Array[Dictionary] = []
	for r: int in range(sk_rings + 1):
		var y: float = sk_ys[r]
		var v: float = clampf((y - 0.13) / (0.93 - 0.13), 0.0, 1.0)
		var rx_base: float = lerpf(0.275, 0.146, pow(v, 0.82))
		var rz_base: float = lerpf(0.235, 0.124, pow(v, 0.82))
		var pleat_amp: float = 0.016 * (1.0 - v)
		var r_col: Color = sk_cols[r]
		for s: int in range(sk_segs + 1):
			var u: float = float(s) / float(sk_segs)
			var ang: float = u * TAU
			var pleat: float = cos(ang * 12.0) * pleat_amp
			var px: float = sin(ang) * (rx_base + pleat)
			var pz: float = cos(ang) * (rz_base + pleat)
			var n: Vector3 = Vector3(sin(ang) * 1.1, 0.20, cos(ang) * 1.1).normalized()
			var leg_blend: float = (1.0 - v) * 0.58
			var left_bias: float = clampf(0.5 - sin(ang) * 0.65, 0.0, 1.0)
			var w_pelvis: float = 1.0 - leg_blend
			var w_tl: float = leg_blend * left_bias
			var w_tr: float = leg_blend * (1.0 - left_bias)
			sk_verts.append({
				"p": Vector3(px, y, pz),
				"n": n,
				"uv": Vector2(u, v),
				"c": r_col,
				"b": PackedInt32Array([1, 10, 12, 0]),
				"w": PackedFloat32Array([w_pelvis, w_tl, w_tr, 0.0]),
			})
	for r: int in range(sk_rings):
		if r == 1:
			continue # Skip zero-height seam between hard trim ring and skirt body
		for s: int in range(sk_segs):
			var i0: int = r * (sk_segs + 1) + s
			var i1: int = i0 + 1
			var i2: int = i0 + (sk_segs + 1)
			var i3: int = i2 + 1
			_emit_skinned_tri(st, sk_verts[i0], sk_verts[i1], sk_verts[i2])
			_emit_skinned_tri(st, sk_verts[i1], sk_verts[i3], sk_verts[i2])

	# 3. Pure Silk Brocade Torso (100% uniform col_robe — tapered smoothly to neck base!)
	var tr_rings: int = 9
	var tr_segs: int = 24
	var tr_verts: Array[Dictionary] = []
	for r: int in range(tr_rings + 1):
		var v: float = float(r) / float(tr_rings)
		var y: float = lerpf(0.90, 1.50, v)
		var profile_w: float = 0.146 + 0.056 * sin(v * PI * 0.80) - 0.045 * pow(v, 2.8)
		var profile_d: float = 0.116 + 0.028 * sin(v * PI * 0.76) - 0.026 * pow(v, 2.8)
		if r == tr_rings:
			profile_w = 0.062
			profile_d = 0.062
		var w_chest: float = smoothstep(0.35, 0.85, v)
		var w_spine: float = (1.0 - w_chest) * smoothstep(0.05, 0.45, v)
		var w_pel: float = maxf(0.0, 1.0 - w_chest - w_spine)

		for s: int in range(tr_segs + 1):
			var u: float = float(s) / float(tr_segs)
			var ang: float = u * TAU
			var sx: float = sin(ang)
			var cz: float = cos(ang)
			tr_verts.append({
				"p": Vector3(sx * profile_w, y, cz * profile_d),
				"n": Vector3(sx, 0.25 if r == tr_rings else 0.12, cz).normalized(),
				"uv": Vector2(u, v),
				"c": col_robe,
				"b": PackedInt32Array([1, 2, 3, 0]),
				"w": PackedFloat32Array([w_pel, w_spine, w_chest, 0.0]),
			})
	for r: int in range(tr_rings):
		for s: int in range(tr_segs):
			var i0: int = r * (tr_segs + 1) + s
			var i1: int = i0 + 1
			var i2: int = i0 + (tr_segs + 1)
			var i3: int = i2 + 1
			_emit_skinned_tri(st, tr_verts[i0], tr_verts[i1], tr_verts[i2])
			_emit_skinned_tri(st, tr_verts[i1], tr_verts[i3], tr_verts[i2])

	# 3B. Real 3D Sculpted Waist Sash Belt (束腰玉带) + Front Jade Belt Clasp + Neck-Wrapped Crossed Collar Lapels (贴颈立体交领右衽)
	_add_skinned_loft_limb(
		st,
		[Vector3(0.0, 0.90, 0.0), Vector3(0.0, 0.95, 0.0), Vector3(0.0, 1.00, 0.0)],
		[Vector2(0.158, 0.130), Vector2(0.162, 0.134), Vector2(0.158, 0.130)],
		20,
		[col_belt.darkened(0.10), col_belt, col_belt.lightened(0.08)],
		[PackedInt32Array([1, 2, 0, 0]), PackedInt32Array([1, 2, 0, 0]), PackedInt32Array([2, 1, 0, 0])],
		[PackedFloat32Array([0.8, 0.2, 0.0, 0.0]), PackedFloat32Array([0.6, 0.4, 0.0, 0.0]), PackedFloat32Array([0.6, 0.4, 0.0, 0.0])]
	)
	_add_skinned_loft_limb(
		st,
		[Vector3(0.0, 0.915, 0.130), Vector3(0.0, 0.985, 0.132)],
		[Vector2(0.036, 0.014), Vector2(0.036, 0.014)],
		6,
		[col_crown, col_crown],
		[PackedInt32Array([1, 2, 0, 0]), PackedInt32Array([2, 1, 0, 0])],
		[PackedFloat32Array([0.7, 0.3, 0.0, 0.0]), PackedFloat32Array([0.6, 0.4, 0.0, 0.0])]
	)
	# 内衬雪白中衣护领（自后颈两侧贴合包裹至前胸 V 字口）
	var inner_collar_col: Color = Color(0.86, 0.85, 0.82, 0.75)
	for side_lap: float in [-1.0, 1.0]:
		_add_skinned_loft_limb(
			st,
			[
				Vector3(side_lap * 0.048, 1.515, -0.025),
				Vector3(side_lap * 0.062, 1.485, 0.048),
				Vector3(side_lap * 0.038, 1.385, 0.118),
				Vector3(0.0, 1.29, 0.140),
			],
			[Vector2(0.014, 0.010), Vector2(0.016, 0.010), Vector2(0.018, 0.010), Vector2(0.014, 0.008)],
			6,
			[inner_collar_col, inner_collar_col, inner_collar_col, inner_collar_col],
			[PackedInt32Array([3, 0, 0, 0]), PackedInt32Array([3, 0, 0, 0]), PackedInt32Array([3, 0, 0, 0]), PackedInt32Array([3, 2, 0, 0])],
			[PackedFloat32Array([1.0, 0.0, 0.0, 0.0]), PackedFloat32Array([1.0, 0.0, 0.0, 0.0]), PackedFloat32Array([1.0, 0.0, 0.0, 0.0]), PackedFloat32Array([0.85, 0.15, 0.0, 0.0])]
		)
	# 右襟底领（自右颈侧顺势下折）
	_add_skinned_loft_limb(
		st,
		[
			Vector3(0.056, 1.51, -0.020),
			Vector3(0.072, 1.475, 0.058),
			Vector3(0.042, 1.355, 0.132),
			Vector3(-0.012, 1.23, 0.145),
		],
		[Vector2(0.018, 0.010), Vector2(0.022, 0.011), Vector2(0.024, 0.011), Vector2(0.018, 0.009)],
		6,
		[col_trim, col_trim, col_trim, col_trim],
		[PackedInt32Array([3, 0, 0, 0]), PackedInt32Array([3, 0, 0, 0]), PackedInt32Array([3, 0, 0, 0]), PackedInt32Array([3, 2, 0, 0])],
		[PackedFloat32Array([1.0, 0.0, 0.0, 0.0]), PackedFloat32Array([1.0, 0.0, 0.0, 0.0]), PackedFloat32Array([1.0, 0.0, 0.0, 0.0]), PackedFloat32Array([0.8, 0.2, 0.0, 0.0])]
	)
	# 左襟压右襟（自左后颈环抱前胸斜贯右腰束带！）
	_add_skinned_loft_limb(
		st,
		[
			Vector3(-0.056, 1.51, -0.020),
			Vector3(-0.072, 1.475, 0.058),
			Vector3(-0.032, 1.355, 0.136),
			Vector3(0.022, 1.215, 0.148),
			Vector3(0.076, 1.085, 0.140),
			Vector3(0.102, 0.99, 0.128),
		],
		[
			Vector2(0.018, 0.010),
			Vector2(0.022, 0.011),
			Vector2(0.025, 0.012),
			Vector2(0.025, 0.012),
			Vector2(0.023, 0.011),
			Vector2(0.018, 0.010),
		],
		6,
		[col_trim, col_trim, col_trim, col_trim, col_trim, col_trim],
		[
			PackedInt32Array([3, 0, 0, 0]),
			PackedInt32Array([3, 0, 0, 0]),
			PackedInt32Array([3, 0, 0, 0]),
			PackedInt32Array([3, 2, 0, 0]),
			PackedInt32Array([2, 3, 0, 0]),
			PackedInt32Array([2, 1, 0, 0]),
		],
		[
			PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
			PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
			PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
			PackedFloat32Array([0.85, 0.15, 0.0, 0.0]),
			PackedFloat32Array([0.65, 0.35, 0.0, 0.0]),
			PackedFloat32Array([0.60, 0.40, 0.0, 0.0]),
		]
	)

	# 4. Left & Right Draped Hanfu Wide Sleeves (100% Cloth Cuff) + Separate Sculpted 3D Hands (零尖锥鬼手！)
	for side_i: int in range(2):
		var sgn: float = -1.0 if side_i == 0 else 1.0
		var b_upper: int = 5 if side_i == 0 else 7
		var b_fore: int = 6 if side_i == 0 else 8
		var sleeve_drop: float = 0.165 if wide_sleeve else 0.068
		var cuff_col: Color = col_trim if wide_sleeve else col_belt
		_add_skinned_sleeve_limb(
			st,
			[
				Vector3(sgn * 0.145, 1.44, 0.0),
				Vector3(sgn * 0.245, 1.29, 0.01),
				Vector3(sgn * 0.335, 1.13, 0.04),
				Vector3(sgn * 0.388, 0.99, 0.075),
				Vector3(sgn * 0.382, 0.99, 0.072),
			],
			[
				Vector2(0.076, 0.078),
				Vector2(0.078, 0.108 if wide_sleeve else 0.072),
				Vector2(0.082 if wide_sleeve else 0.058, sleeve_drop),
				Vector2(0.072 if wide_sleeve else 0.048, sleeve_drop * 0.90),
				Vector2(0.028, 0.032),
			],
			[col_robe, col_robe, col_robe.lightened(0.03), cuff_col, col_robe.darkened(0.45)],
			[
				PackedInt32Array([3, b_upper, 0, 0]),
				PackedInt32Array([b_upper, b_fore, 0, 0]),
				PackedInt32Array([b_upper, b_fore, 0, 0]),
				PackedInt32Array([b_fore, 0, 0, 0]),
				PackedInt32Array([b_fore, 0, 0, 0]),
			],
			[
				PackedFloat32Array([0.45, 0.55, 0.0, 0.0]),
				PackedFloat32Array([0.75, 0.25, 0.0, 0.0]),
				PackedFloat32Array([0.25, 0.75, 0.0, 0.0]),
				PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
				PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
			]
		)
		# 独立圆润腕掌建模（自广袖口自然探出）
		_add_skinned_loft_limb(
			st,
			[
				Vector3(sgn * 0.382, 1.00, 0.072),
				Vector3(sgn * 0.405, 0.945, 0.095),
				Vector3(sgn * 0.415, 0.905, 0.112),
			],
			[
				Vector2(0.028, 0.028),
				Vector2(0.034, 0.026),
				Vector2(0.018, 0.016),
			],
			8,
			[col_skin_hand, col_skin_hand, col_skin_hand.darkened(0.06)],
			[
				PackedInt32Array([b_fore, 0, 0, 0]),
				PackedInt32Array([b_fore, 0, 0, 0]),
				PackedInt32Array([b_fore, 0, 0, 0]),
			],
			[
				PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
				PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
				PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
			]
		)

	# 5A. Seamless Porcelain Face & Neck Mesh (100% pure v_tag = 0.50 across ALL vertices — ZERO black forehead bleed!)
	var hd_ys: Array[float] = [1.46, 1.52, 1.55, 1.605, 1.655, 1.705, 1.745, 1.765]
	var hd_rads: Array[Vector2] = [
		Vector2(0.054, 0.054),
		Vector2(0.056, 0.058),
		Vector2(0.076, 0.088),
		Vector2(0.098, 0.110),
		Vector2(0.104, 0.116),
		Vector2(0.104, 0.115),
		Vector2(0.084, 0.094),
		Vector2(0.020, 0.022),
	]
	var hd_rings: int = hd_ys.size() - 1
	var hd_segs: int = 24
	var hd_verts: Array[Dictionary] = []
	for r: int in range(hd_rings + 1):
		var y: float = hd_ys[r]
		var rad2: Vector2 = hd_rads[r]
		var w_hd: float = 0.0 if r == 0 else (0.55 if r == 1 else 1.0)
		var w_ch: float = 1.0 - w_hd
		for s: int in range(hd_segs + 1):
			var u: float = float(s) / float(hd_segs)
			var ang: float = u * TAU
			var sx: float = sin(ang)
			var cz: float = cos(ang)
			var nose_bump: float = 0.015 * maxf(0.0, 1.0 - absf(sx) * 5.2) * maxf(0.0, cz) if (r == 3 or r == 4) else 0.0
			var px: float = sx * rad2.x
			var pz: float = cz * rad2.y + nose_bump
			# 无接缝正面五官映射；侧面与颈部映射到瓷肌边缘（u=0.04/0.96），全程保持 v_tag = 0.50！
			var fu: float = 0.04 if sx < 0.0 else 0.96
			var fv: float = clampf(inverse_lerp(1.735, 1.535, y), 0.04, 0.96)
			if cz > 0.05:
				fu = clampf(0.5 + atan2(sx, cz) / (PI * 0.58) * 0.5, 0.04, 0.96)
			hd_verts.append({
				"p": Vector3(px, y, pz),
				"n": Vector3(sx, 0.22 if r >= 5 else 0.06, cz).normalized(),
				"uv": Vector2(fu, fv),
				"c": col_skin_face,
				"b": PackedInt32Array([4, 3, 0, 0]),
				"w": PackedFloat32Array([w_hd, w_ch, 0.0, 0.0]),
			})
	for r: int in range(hd_rings):
		for s: int in range(hd_segs):
			var i0: int = r * (hd_segs + 1) + s
			var i1: int = i0 + 1
			var i2: int = i0 + (hd_segs + 1)
			var i3: int = i2 + 1
			_emit_skinned_tri(st, hd_verts[i0], hd_verts[i1], hd_verts[i2])
			_emit_skinned_tri(st, hd_verts[i1], hd_verts[i3], hd_verts[i2])

	# 5B. Separate 3D Sculpted Wuxia Hair Cap, Topknot Crown, Forehead Parted Fringe, Temple Side-Bangs & Back Hair (100% pure v_tag = 0.62!)
	# (a) 后脑与颅顶饱满发壳（包裹后颅与头顶，绝不污染前额肤色！）
	var cap_ys: Array[float] = [1.53, 1.61, 1.69, 1.735, 1.775, 1.795]
	var cap_rads: Array[Vector2] = [
		Vector2(0.088, 0.096),
		Vector2(0.110, 0.120),
		Vector2(0.114, 0.124),
		Vector2(0.110, 0.120),
		Vector2(0.072, 0.078),
		Vector2(0.015, 0.015),
	]
	var cap_segs: int = 20
	var cap_verts: Array[Dictionary] = []
	for r: int in range(cap_ys.size()):
		var cy_h: float = cap_ys[r]
		var crad: Vector2 = cap_rads[r]
		var v_cap: float = float(r) / float(cap_ys.size() - 1)
		var arc_half: float = PI if r >= 3 else (PI * 0.78 if r == 2 else PI * 0.66)
		for s: int in range(cap_segs + 1):
			var u_c: float = float(s) / float(cap_segs)
			var ang_back: float = PI + lerpf(-arc_half, arc_half, u_c)
			var sx_c: float = sin(ang_back)
			var cz_c: float = cos(ang_back)
			# Subtle widow's peak dip at front center on ring 3
			var peak_dip: float = -0.018 * exp(-pow(sx_c * 3.6, 2.0)) * maxf(0.0, cz_c) if r == 3 else 0.0
			cap_verts.append({
				"p": Vector3(sx_c * crad.x, cy_h + peak_dip, cz_c * crad.y),
				"n": Vector3(sx_c, 0.28 + v_cap * 0.4, cz_c).normalized(),
				"uv": Vector2(u_c, v_cap),
				"c": col_hair,
				"b": PackedInt32Array([4, 0, 0, 0]),
				"w": PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
			})
	for r: int in range(cap_ys.size() - 1):
		for s: int in range(cap_segs):
			var i0: int = r * (cap_segs + 1) + s
			var i1: int = i0 + 1
			var i2: int = i0 + (cap_segs + 1)
			var i3: int = i2 + 1
			_emit_skinned_tri(st, cap_verts[i0], cap_verts[i1], cap_verts[i2])
			_emit_skinned_tri(st, cap_verts[i1], cap_verts[i3], cap_verts[i2])

	# (b) 头顶束发高髻与玉冠座
	_add_skinned_loft_limb(
		st,
		[Vector3(0.0, 1.77, -0.015), Vector3(0.0, 1.815, -0.018), Vector3(0.0, 1.865, -0.020), Vector3(0.0, 1.885, -0.020)],
		[Vector2(0.050, 0.054), Vector2(0.052, 0.056), Vector2(0.044, 0.048), Vector2(0.012, 0.012)],
		12,
		[col_crown, col_hair, col_hair, col_hair],
		[PackedInt32Array([4, 0, 0, 0]), PackedInt32Array([4, 0, 0, 0]), PackedInt32Array([4, 0, 0, 0]), PackedInt32Array([4, 0, 0, 0])],
		[PackedFloat32Array([1.0, 0.0, 0.0, 0.0]), PackedFloat32Array([1.0, 0.0, 0.0, 0.0]), PackedFloat32Array([1.0, 0.0, 0.0, 0.0]), PackedFloat32Array([1.0, 0.0, 0.0, 0.0])]
	)

	# (c) 前额八字剑侠刘海 + 垂落胸前的修长双鬓发束（无缝衔接鬓角发壳！）
	for sb_s: float in [-1.0, 1.0]:
		_add_skinned_loft_limb(
			st,
			[
				Vector3(sb_s * 0.014, 1.736, 0.120),
				Vector3(sb_s * 0.070, 1.708, 0.102),
				Vector3(sb_s * 0.104, 1.628, 0.068),
				Vector3(sb_s * 0.098, 1.515, 0.068),
				Vector3(sb_s * 0.084, 1.405, 0.078),
			],
			[
				Vector2(0.026, 0.016),
				Vector2(0.036, 0.022),
				Vector2(0.026, 0.022),
				Vector2(0.017, 0.015),
				Vector2(0.005, 0.005),
			],
			7,
			[col_hair, col_hair, col_hair, col_hair, col_hair],
			[
				PackedInt32Array([4, 0, 0, 0]),
				PackedInt32Array([4, 0, 0, 0]),
				PackedInt32Array([4, 0, 0, 0]),
				PackedInt32Array([4, 3, 0, 0]),
				PackedInt32Array([3, 4, 0, 0]),
			],
			[
				PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
				PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
				PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
				PackedFloat32Array([0.75, 0.25, 0.0, 0.0]),
				PackedFloat32Array([0.65, 0.35, 0.0, 0.0]),
			]
		)

	# (d) 披肩墨发与双束发丝绦飘带
	_add_skinned_loft_limb(
		st,
		[
			Vector3(0.0, 1.68, -0.105),
			Vector3(0.0, 1.44, -0.138),
			Vector3(0.0, 1.18, -0.155),
			Vector3(0.0, 0.98, -0.168),
		],
		[
			Vector2(0.092, 0.024),
			Vector2(0.114, 0.020),
			Vector2(0.096, 0.016),
			Vector2(0.048, 0.010),
		],
		8,
		[col_hair, col_hair, col_hair, col_hair],
		[
			PackedInt32Array([4, 0, 0, 0]),
			PackedInt32Array([3, 4, 0, 0]),
			PackedInt32Array([3, 2, 0, 0]),
			PackedInt32Array([2, 1, 0, 0]),
		],
		[
			PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
			PackedFloat32Array([0.7, 0.3, 0.0, 0.0]),
			PackedFloat32Array([0.5, 0.5, 0.0, 0.0]),
			PackedFloat32Array([0.6, 0.4, 0.0, 0.0]),
		]
	)
	for rb_s: float in [-1.0, 1.0]:
		_add_skinned_loft_limb(
			st,
			[
				Vector3(rb_s * 0.032, 1.78, -0.05),
				Vector3(rb_s * 0.075, 1.56, -0.13),
				Vector3(rb_s * 0.115, 1.32, -0.175),
				Vector3(rb_s * 0.140, 1.10, -0.195),
			],
			[
				Vector2(0.018, 0.007),
				Vector2(0.022, 0.006),
				Vector2(0.018, 0.005),
				Vector2(0.007, 0.004),
			],
			6,
			[col_crown, col_trim, col_trim, col_crown],
			[
				PackedInt32Array([4, 0, 0, 0]),
				PackedInt32Array([4, 3, 0, 0]),
				PackedInt32Array([3, 2, 0, 0]),
				PackedInt32Array([2, 1, 0, 0]),
			],
			[
				PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
				PackedFloat32Array([0.6, 0.4, 0.0, 0.0]),
				PackedFloat32Array([0.6, 0.4, 0.0, 0.0]),
				PackedFloat32Array([0.5, 0.5, 0.0, 0.0]),
			]
		)

	var mesh: ArrayMesh = st.commit()
	_human_mesh_cache[p_id] = mesh
	return mesh


func _build_wood_golem_mesh() -> ArrayMesh:
	return BeastSculptor3D.build_wood_golem_mesh()


func _attach_human_props(p_id: String) -> void:
	if is_golem_unit:
		return
	if p_id == "gu_changqing":
		var gu_wd: Dictionary = HeroGuChangqingMod.get_weapon_mesh_and_tip()
		var gu_w_fb: MeshInstance3D = MeshInstance3D.new()
		gu_w_fb.name = "WeaponMesh"
		gu_w_fb.mesh = gu_wd["mesh"] as ArrayMesh
		gu_w_fb.material_override = actor_mat
		hand_r_attach.add_child(gu_w_fb)
		weapon_mesh_node = gu_w_fb
		weapon_tip_marker.position = gu_wd["tip"] as Vector3
		return


	var prof: Dictionary = HUMAN_PROFILES.get(p_id, HUMAN_PROFILES["gu_changqing"]) as Dictionary
	var sw_style: String = str(prof["sword_style"])
	var back_prop: String = str(prof["back_prop"])
	var hat_kind: String = str(prof["hat"])

	# 1. Right-hand (and dual-wield left-hand) forged wuxia weapons
	if sw_style != "none":
		var wd: Dictionary = ActorRegaliaBuilder3D.get_weapon_mesh_and_tip(sw_style, false)
		var w_mi: MeshInstance3D = MeshInstance3D.new()
		w_mi.name = "WeaponMesh"
		w_mi.mesh = wd["mesh"] as ArrayMesh
		w_mi.material_override = actor_mat
		hand_r_attach.add_child(w_mi)
		weapon_mesh_node = w_mi
		weapon_tip_marker.position = wd["tip"] as Vector3

		if sw_style == "twin_blades" and forearm_l_attach != null:
			var lwd: Dictionary = ActorRegaliaBuilder3D.get_weapon_mesh_and_tip("twin_blades", true)
			var lw_mi: MeshInstance3D = MeshInstance3D.new()
			lw_mi.name = "OffhandWeaponMesh"
			lw_mi.position = Vector3(-0.05, -0.20, 0.05)
			lw_mi.rotation_degrees = Vector3(42.0, 8.0, 0.0)
			lw_mi.mesh = lwd["mesh"] as ArrayMesh
			lw_mi.material_override = actor_mat
			forearm_l_attach.add_child(lw_mi)

	# 2. Waist double-fish jade pendant & silk tassel
	var gear_st: SurfaceTool = SurfaceTool.new()
	gear_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(gear_st, Vector3(0.145, -0.44, 0.08), Vector3(0.145, -0.34, 0.09), 0.036, 0.036, 10, ActorRegaliaBuilder3D.COL_JADE_METAL, ActorRegaliaBuilder3D.COL_JADE_METAL)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(gear_st, Vector3(0.145, -0.58, 0.08), Vector3(0.145, -0.44, 0.08), 0.008, 0.018, 6, ActorRegaliaBuilder3D.COL_TASSEL_RED, ActorRegaliaBuilder3D.COL_TASSEL_RED)
	var g_mi: MeshInstance3D = MeshInstance3D.new()
	g_mi.name = "WaistJadeMesh"
	g_mi.mesh = gear_st.commit()
	g_mi.material_override = actor_mat
	chest_attach.add_child(g_mi)

	# 3. Back regalia fallback
	if back_prop != "none":
		var b_mi: MeshInstance3D = MeshInstance3D.new()
		b_mi.name = "BackPropMesh"
		if back_prop == "sword_box":
			b_mi.rotation.z = -0.30
		b_mi.mesh = ActorRegaliaBuilder3D.get_back_regalia_mesh(back_prop)
		b_mi.material_override = actor_mat
		chest_attach.add_child(b_mi)

	# 4. Ornate waist scabbard for sword wielders
	if sw_style == "qingfeng" or sw_style == "broadsword":
		var sc_mi: MeshInstance3D = MeshInstance3D.new()
		sc_mi.name = "ScabbardMesh"
		sc_mi.rotation = Vector3(0.42, -0.18 if sw_style == "broadsword" else -0.06, -0.10 if sw_style == "broadsword" else -0.04)
		sc_mi.mesh = ActorRegaliaBuilder3D.get_waist_scabbard_mesh(sw_style)
		sc_mi.material_override = actor_mat
		chest_attach.add_child(sc_mi)

	# 5. Head ornaments for villager-based NPCs/enemies (Shen Qinghe & Pei Zhao already have sculpted hair/crowns in their dedicated GLB!)
	if p_id != "shen_qinghe" and p_id != "pei_zhao":
		var h_mi: MeshInstance3D = MeshInstance3D.new()
		h_mi.name = "HeadOrnamentMesh"
		h_mi.mesh = ActorRegaliaBuilder3D.get_head_ornament_mesh(p_id, hat_kind, prof["crown"] as Color, prof["hair"] as Color)
		h_mi.material_override = actor_mat
		head_attach.add_child(h_mi)


func _build_beast_rig(p_id: String, p_scale_mult: float) -> void:
	skeleton = Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	add_child(skeleton)

	# 9-bone quadruped rig (root -> body -> chest -> head, tail, 4 legs)
	var h_body: float = 0.44
	var len_body: float = 0.66
	var beast_scale: float = p_scale_mult
	if p_id == "boss_mist_wolf_king":
		h_body = 1.28
		len_body = 1.98
		beast_scale = 2.28 * p_scale_mult
	elif p_id == "corrupt_wolf":
		h_body = 0.64
		len_body = 1.06
	elif p_id == "wolf_pup":
		h_body = 0.46
		len_body = 0.76
	elif p_id == "pet_spirit_turtle":
		h_body = 0.34
		len_body = 0.68

	var b_root: int = skeleton.add_bone("root")
	skeleton.set_bone_rest(b_root, Transform3D.IDENTITY)
	var b_body: int = skeleton.add_bone("body")
	skeleton.set_bone_parent(b_body, b_root)
	skeleton.set_bone_rest(b_body, Transform3D(Basis.IDENTITY, Vector3(0.0, h_body, 0.0)))

	var b_chest: int = skeleton.add_bone("chest")
	skeleton.set_bone_parent(b_chest, b_body)
	skeleton.set_bone_rest(b_chest, Transform3D(Basis.IDENTITY, Vector3(0.0, h_body * 0.14, len_body * 0.38)))

	var b_head: int = skeleton.add_bone("head")
	skeleton.set_bone_parent(b_head, b_chest)
	skeleton.set_bone_rest(b_head, Transform3D(Basis.IDENTITY, Vector3(0.0, h_body * 0.28, len_body * 0.28)))

	var b_tail: int = skeleton.add_bone("tail")
	skeleton.set_bone_parent(b_tail, b_body)
	skeleton.set_bone_rest(b_tail, Transform3D(Basis.IDENTITY, Vector3(0.0, h_body * 0.12, -len_body * 0.44)))

	var lx: float = len_body * 0.23
	var lz: float = len_body * 0.32
	for leg_def: Array in [
		["leg_fl", Vector3(-lx, -h_body * 0.08, lz)],
		["leg_fr", Vector3(lx, -h_body * 0.08, lz)],
		["leg_bl", Vector3(-lx, -h_body * 0.08, -lz)],
		["leg_br", Vector3(lx, -h_body * 0.08, -lz)],
	]:
		var bi: int = skeleton.add_bone(str(leg_def[0]))
		skeleton.set_bone_parent(bi, b_body)
		skeleton.set_bone_rest(bi, Transform3D(Basis.IDENTITY, leg_def[1] as Vector3))

	skin_res = Skin.new()
	for bi: int in range(skeleton.get_bone_count()):
		skin_res.add_bind(bi, skeleton.get_bone_global_rest(bi).affine_inverse())

	body_mesh_inst = MeshInstance3D.new()
	body_mesh_inst.name = "SkinnedBeastMesh"
	body_mesh_inst.skin = skin_res
	body_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	body_mesh_inst.mesh = _get_or_build_beast_mesh(p_id, h_body, len_body)
	body_mesh_inst.material_override = actor_mat
	_spawn_actor_contact_disc(maxf(0.42, len_body * 0.68), 0.80, Vector3.ZERO)
	skeleton.add_child(body_mesh_inst)
	body_mesh_inst.skeleton = NodePath("..")

	head_attach = BoneAttachment3D.new()
	head_attach.bone_name = "head"
	skeleton.add_child(head_attach)
	weapon_tip_marker = Marker3D.new()
	weapon_tip_marker.position = Vector3(0.0, 0.0, len_body * 0.25)
	head_attach.add_child(weapon_tip_marker)

	chest_attach = BoneAttachment3D.new()
	chest_attach.bone_name = "chest"
	skeleton.add_child(chest_attach)
	chest_vfx_marker = Marker3D.new()
	chest_attach.add_child(chest_vfx_marker)

	scale = Vector3.ONE * beast_scale
	_standing_height_m = (h_body * 1.98) * beast_scale


func _get_or_build_beast_mesh(p_id: String, h_body: float, len_body: float) -> ArrayMesh:
	var b_mesh: ArrayMesh = BeastSculptor3D.build_beast_mesh(p_id, h_body, len_body)
	_beast_mesh_cache[p_id] = b_mesh
	return b_mesh


func set_orbit_sword_count(cnt: int) -> void:
	if tripo_rig != null and is_instance_valid(tripo_rig):
		tripo_rig.set_jade_box_visible(cnt > 0)
	if _orbit_count == cnt:
		return
	_orbit_count = cnt
	if _orbit_swords_root != null:
		_orbit_swords_root.queue_free()
		_orbit_swords_root = null
	_orbit_sword_nodes.clear()
	if cnt <= 0 or DisplayServer.get_name() == "headless":
		return
	_orbit_swords_root = Node3D.new()
	_orbit_swords_root.name = "OrbitSpiritSwords3D"
	add_child(_orbit_swords_root)

	var smesh: ArrayMesh = null
	if _human_mesh_cache.has("__orbit_spirit_sword__"):
		smesh = _human_mesh_cache["__orbit_spirit_sword__"] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var gold_c: Color = ActorRegaliaBuilder3D.COL_GILT
		var hilt_c: Color = ActorRegaliaBuilder3D.COL_EBONY
		var jade_blade: Color = ActorRegaliaBuilder3D.COL_JADE_GLOW
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, -0.11, 0.0), Vector3(0.0, 0.01, 0.0), 0.011, 0.013, 6, hilt_c, hilt_c)
		SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 0.025, 0.0), Vector3(0.095, 0.020, 0.022), gold_c)
		# 竖立菱形双刃飞剑剑身（绕 X 轴旋转 -90° 对齐 +Y 剑尖）
		var bst: SurfaceTool = SurfaceTool.new()
		bst.begin(Mesh.PRIMITIVE_TRIANGLES)
		ActorRegaliaBuilder3D._add_diamond_blade_to_st(bst, 0.035, 0.56, 0.020, 0.008, ActorRegaliaBuilder3D.COL_JADE_METAL, jade_blade, 0.0)
		var b_arr: Array = bst.commit_to_arrays()
		var v_arr: PackedVector3Array = b_arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var n_arr: PackedVector3Array = b_arr[Mesh.ARRAY_NORMAL] as PackedVector3Array
		var u_arr: PackedVector2Array = b_arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array
		var c_arr: PackedColorArray = b_arr[Mesh.ARRAY_COLOR] as PackedColorArray
		var rot_x: Basis = Basis(Vector3.RIGHT, -PI * 0.5)
		for vi: int in range(v_arr.size()):
			st.set_uv2(Vector2.ONE)
			st.set_color(c_arr[vi])
			st.set_normal(rot_x * n_arr[vi])
			st.set_uv(u_arr[vi])
			st.add_vertex(rot_x * v_arr[vi])
		smesh = st.commit()
		_human_mesh_cache["__orbit_spirit_sword__"] = smesh

	for i: int in range(cnt):
		var snode: MeshInstance3D = MeshInstance3D.new()
		snode.mesh = smesh
		snode.material_override = actor_mat
		_orbit_swords_root.add_child(snode)
		_orbit_sword_nodes.append(snode)


func step_pose_3d(
	facing_2d: Vector2,
	anim_state: String,
	anim_timer: float,
	combat_delta: float,
	combo_idx: int = 1,
	hit_flash_val: float = 0.0,
	alpha_val: float = 1.0,
	occluded_val: float = 0.0
) -> void:
	# Convert 2D logical facing -> exact 3D ground yaw (+Z is 0 rad, +X is +PI/2) matching 35° projection (TA-09 / C2)
	if facing_2d.length_squared() > 0.0001:
		_target_yaw = GroundMetric.yaw_from_2d(facing_2d)
	if not _yaw_initialized:
		_cur_yaw = _target_yaw
		_yaw_initialized = true
	elif combat_delta > 0.0:
		var yaw_diff: float = wrapf(_target_yaw - _cur_yaw, -PI, PI)
		var turn_alpha: float = 1.0 - exp(-15.0 * minf(combat_delta, 0.08))
		_cur_yaw = wrapf(_cur_yaw + yaw_diff * turn_alpha, -PI, PI)
	if is_training_dummy:
		_cur_yaw = 0.0
		_target_yaw = 0.0
	rotation.y = _cur_yaw

	_anim_state = anim_state
	_anim_clock = anim_timer
	_combo_stage = combo_idx

	var hf_c: float = clampf(hit_flash_val, 0.0, 1.0)
	var al_c: float = clampf(alpha_val, 0.0, 1.0)
	var oc_c: float = clampf(occluded_val, 0.0, 1.0)
	if _painted_light_active:
		if al_c > 0.85:
			al_c = 1.0
		oc_c = 0.0
	if actor_mat != null:
		actor_mat.set_shader_parameter("hit_flash", hf_c)
		actor_mat.set_shader_parameter("alpha_mul", al_c)
		actor_mat.set_shader_parameter("occlusion_tint", oc_c)
	if outline_mat != null:
		outline_mat.set_shader_parameter("alpha_mul", al_c)
	for sm: ShaderMaterial in actor_surface_mats:
		if sm != null:
			sm.set_shader_parameter("hit_flash", hf_c)
			sm.set_shader_parameter("alpha_mul", al_c)
			sm.set_shader_parameter("occlusion_tint", oc_c)
	for om: ShaderMaterial in outline_surface_mats:
		if om != null:
			om.set_shader_parameter("alpha_mul", al_c)

	if _contact_shadow_mat != null:
		_contact_shadow_mat.set_shader_parameter("roof_alpha", al_c)
	for cmi: MeshInstance3D in _contact_shadow_discs:
		if is_instance_valid(cmi):
			cmi.visible = (al_c > 0.001)
	if _sun_shadow_decal_mat != null:
		_sun_shadow_decal_mat.set_shader_parameter("alpha_mul", al_c)
	if _sun_shadow_decal_root != null and is_instance_valid(_sun_shadow_decal_root):
		_sun_shadow_decal_root.visible = _painted_light_active and (al_c > 0.001)
		_sun_shadow_decal_root.rotation.y = _painted_sun_yaw - rotation.y

	if is_training_dummy:
		if combat_delta > 0.0:
			var step_dt: float = minf(combat_delta, 0.05)
			var accel: Vector2 = -260.0 * _dummy_tilt_vec - 22.0 * _dummy_tilt_vel
			_dummy_tilt_vel += accel * step_dt
			_dummy_tilt_vec += _dummy_tilt_vel * step_dt
			var max_tilt: float = deg_to_rad(24.0)
			if _dummy_tilt_vec.length() > max_tilt:
				var clamp_n: Vector2 = _dummy_tilt_vec.normalized()
				_dummy_tilt_vec = clamp_n * max_tilt
				var out_v: float = _dummy_tilt_vel.dot(clamp_n)
				if out_v > 0.0:
					_dummy_tilt_vel -= clamp_n * (out_v * 1.25)
			if _dummy_tilt_vec.length() < 0.001 and _dummy_tilt_vel.length() < 0.004:
				_dummy_tilt_vec = Vector2.ZERO
				_dummy_tilt_vel = Vector2.ZERO
		if _dummy_pivot != null and is_instance_valid(_dummy_pivot):
			_dummy_pivot.rotation = Vector3(_dummy_tilt_vec.y, 0.0, -_dummy_tilt_vec.x)
		var cast_sh: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if al_c > 0.001 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if body_mesh_inst != null and is_instance_valid(body_mesh_inst):
			body_mesh_inst.cast_shadow = cast_sh
		if _dummy_base_mesh != null and is_instance_valid(_dummy_base_mesh):
			_dummy_base_mesh.cast_shadow = cast_sh
		return

	# Orbiting spirit swords behind Gu Changqing (strictly frozen when combat_delta == 0)
	if _orbit_swords_root != null and not _orbit_sword_nodes.is_empty():
		var cnt: int = _orbit_sword_nodes.size()
		for i: int in range(cnt):
			var sn: Node3D = _orbit_sword_nodes[i]
			sn.visible = (al_c > 0.001)
			if sn is MeshInstance3D:
				(sn as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if al_c > 0.001 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var fan_t: float = (float(i) - float(cnt - 1) * 0.5)
			var bob: float = sin(_anim_clock * 3.2 + float(i) * 1.4) * 0.045
			sn.position = Vector3(fan_t * 0.24, 1.24 + bob - absf(fan_t) * 0.06, -0.28)
			sn.rotation = Vector3(0.14, 0.0, -fan_t * 0.36)

	if tripo_rig != null and is_instance_valid(tripo_rig):
		tripo_rig.step_rig(anim_state, anim_timer, combat_delta, combo_idx, hf_c, al_c, oc_c, _cur_yaw)
		body_mesh_inst = tripo_rig.body_mesh_inst
		_update_dynamic_ground_shadows(al_c, maxf(0.0, tripo_rig.position.y))
		return
	if quad_rig != null and is_instance_valid(quad_rig):
		quad_rig.step_rig(anim_state, anim_timer, combat_delta, combo_idx, hf_c, al_c, oc_c)
		body_mesh_inst = quad_rig.body_mesh_inst
		_update_dynamic_ground_shadows(al_c, maxf(0.0, quad_rig.position.y))
		return

	if body_mesh_inst != null and is_instance_valid(body_mesh_inst):
		body_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if al_c > 0.001 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if skeleton == null:
		return
	skeleton.reset_bone_poses()

	if is_humanoid:
		_pose_humanoid(anim_state, anim_timer, combo_idx)
	else:
		_pose_beast(anim_state, anim_timer)


func _update_dynamic_ground_shadows(al_c: float, lift_m: float) -> void:
	var h_clamped: float = clampf(lift_m, 0.0, 2.5)
	var atten: float = exp(-h_clamped * 1.35)
	var disc_sc: float = clampf(1.0 - h_clamped * 0.24, 0.56, 1.0)
	if _contact_shadow_mat != null:
		_contact_shadow_mat.set_shader_parameter("roof_alpha", al_c * atten)
	for cmi: MeshInstance3D in _contact_shadow_discs:
		if is_instance_valid(cmi):
			cmi.scale = Vector3(disc_sc, 1.0, disc_sc)
	if _sun_shadow_decal_mat != null:
		_sun_shadow_decal_mat.set_shader_parameter("alpha_mul", al_c * clampf(atten * 1.08, 0.22, 1.0))
	if _sun_shadow_decal_root != null and is_instance_valid(_sun_shadow_decal_root):
		var spread: float = 1.0 + h_clamped * 0.16
		_sun_shadow_decal_root.scale = Vector3(spread, 1.0, spread)
		var sun_fwd_x: float = sin(_painted_sun_yaw - rotation.y)
		var sun_fwd_z: float = cos(_painted_sun_yaw - rotation.y)
		_sun_shadow_decal_root.position = Vector3(sun_fwd_x * h_clamped * 0.62, 0.0, sun_fwd_z * h_clamped * 0.62)


func apply_equipment_visuals(eq_map: Dictionary) -> void:
	if tripo_rig != null and is_instance_valid(tripo_rig) and tripo_rig.has_method("apply_equipment_visuals"):
		tripo_rig.apply_equipment_visuals(eq_map)


func _pose_humanoid(state: String, t: float, combo_idx: int) -> void:
	var is_party_hero: bool = (sprite_id == "gu_changqing" or sprite_id == "shen_qinghe" or sprite_id == "pei_zhao")
	var peaceful_sheathed: bool = is_party_hero and not NotifyHub.combat_active and (state == "idle" or state == "run")
	if weapon_mesh_node != null and is_instance_valid(weapon_mesh_node) and is_party_hero:
		weapon_mesh_node.visible = not peaceful_sheathed
	if peaceful_hand_r_node != null and is_instance_valid(peaceful_hand_r_node):
		peaceful_hand_r_node.visible = peaceful_sheathed
	if sheathed_hilt_node != null and is_instance_valid(sheathed_hilt_node):
		sheathed_hilt_node.visible = peaceful_sheathed

	var calm_adduct: float = 0.08 if (sprite_id == "gu_changqing" and peaceful_sheathed) else 0.12
	skeleton.set_bone_pose_rotation(5, Quaternion.from_euler(Vector3(0.04, 0.0, calm_adduct)))
	if sprite_id == "shen_qinghe":
		skeleton.set_bone_pose_rotation(6, Quaternion.from_euler(Vector3(-0.62, -0.20, 0.12)))
	else:
		skeleton.set_bone_pose_rotation(6, Quaternion.from_euler(Vector3(-0.10 if sprite_id == "gu_changqing" else -0.15, 0.0, 0.04)))

	if peaceful_sheathed:
		var r_adduct: float = -0.08 if sprite_id == "gu_changqing" else -0.11
		skeleton.set_bone_pose_rotation(7, Quaternion.from_euler(Vector3(0.04, 0.0, r_adduct)))
		skeleton.set_bone_pose_rotation(8, Quaternion.from_euler(Vector3(-0.10 if sprite_id == "gu_changqing" else -0.14, 0.0, -0.04)))
		skeleton.set_bone_pose_rotation(9, Quaternion.from_euler(Vector3(0.02, 0.0, 0.0)))
	else:
		skeleton.set_bone_pose_rotation(7, Quaternion.from_euler(Vector3(-0.16, -0.18, -0.14)))
		skeleton.set_bone_pose_rotation(8, Quaternion.from_euler(Vector3(-0.26, 0.0, 0.0)))
		var wrist_pitch: float = 0.10 if sprite_id == "gu_changqing" else 0.76
		skeleton.set_bone_pose_rotation(9, Quaternion.from_euler(Vector3(wrist_pitch, -0.08, 0.0)))


	if state == "idle":
		var breath: float = sin(t * 2.4)
		skeleton.set_bone_pose_position(1, Vector3(0.0, 0.90, 0.0))
		var torso_yaw: float = -0.05 if peaceful_sheathed else -0.14
		skeleton.set_bone_pose_rotation(2, Quaternion.from_euler(Vector3(breath * 0.025, torso_yaw, 0.0)))
		skeleton.set_bone_pose_rotation(3, Quaternion.from_euler(Vector3(0.0, torso_yaw * 0.7, 0.0)))
		skeleton.set_bone_pose_rotation(4, Quaternion.from_euler(Vector3(0.0, -torso_yaw * 1.4, 0.0)))
		# Subtle isometric 丁字步 stance
		skeleton.set_bone_pose_rotation(10, Quaternion.from_euler(Vector3(-0.08, 0.12, 0.0)))
		skeleton.set_bone_pose_rotation(12, Quaternion.from_euler(Vector3(0.10, -0.15, 0.0)))
	elif state == "run":
		var ph: float = t * 9.2
		var stride: float = sin(ph)
		var bounce: float = absf(cos(ph)) * 0.038
		skeleton.set_bone_pose_position(1, Vector3(0.0, 0.88 + bounce, 0.0))
		skeleton.set_bone_pose_rotation(2, Quaternion.from_euler(Vector3(0.14, -stride * 0.18, 0.0)))
		skeleton.set_bone_pose_rotation(3, Quaternion.from_euler(Vector3(0.08, -stride * 0.22, 0.0)))
		skeleton.set_bone_pose_rotation(4, Quaternion.from_euler(Vector3(-0.12, stride * 0.16, 0.0)))
		# True 3D alternating leg & opposite arm swing (zero raised mudra!)
		skeleton.set_bone_pose_rotation(10, Quaternion.from_euler(Vector3(-stride * 0.62, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(11, Quaternion.from_euler(Vector3(maxf(0.0, stride) * 0.68, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(12, Quaternion.from_euler(Vector3(stride * 0.62, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(13, Quaternion.from_euler(Vector3(maxf(0.0, -stride) * 0.68, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(5, Quaternion.from_euler(Vector3(stride * 0.48, 0.0, 0.16)))
		skeleton.set_bone_pose_rotation(7, Quaternion.from_euler(Vector3(-0.32 - stride * 0.36, -0.12, -0.18)))
	elif state == "attack_1" or state == "attack_2":
		var p: float = clampf(t / 0.36, 0.0, 1.0)
		var snap: float = smoothstep(0.0, 0.38, p)
		var w_p_atk: float = 0.14 if sprite_id == "gu_changqing" else 0.65
		if state == "attack_1" and combo_idx == 1:
			# Stage 1: 惊鸿斜劈 (Right-to-Left diagonal 3D waist twist & cleave!)
			var yaw_twist: float = lerpf(-0.68, 0.85, snap)
			skeleton.set_bone_pose_position(1, Vector3(0.0, 0.84, snap * 0.18))
			skeleton.set_bone_pose_rotation(2, Quaternion.from_euler(Vector3(0.18, yaw_twist * 0.55, 0.0)))
			skeleton.set_bone_pose_rotation(3, Quaternion.from_euler(Vector3(0.12, yaw_twist * 0.65, -0.12)))
			skeleton.set_bone_pose_rotation(7, Quaternion.from_euler(Vector3(lerpf(-1.25, -0.25, snap), lerpf(-0.65, 0.95, snap), -0.45)))
			skeleton.set_bone_pose_rotation(8, Quaternion.from_euler(Vector3(-0.22, 0.0, 0.0)))
			skeleton.set_bone_pose_rotation(9, Quaternion.from_euler(Vector3(w_p_atk, 0.0, -0.22)))
			skeleton.set_bone_pose_rotation(12, Quaternion.from_euler(Vector3(-0.48, 0.0, 0.0)))
			skeleton.set_bone_pose_rotation(13, Quaternion.from_euler(Vector3(0.45, 0.0, 0.0)))
		elif state == "attack_2" or combo_idx == 2:
			# Stage 2: 流云旋斩 (Reverse wide backhand horizontal sweep!)
			var rev_twist: float = lerpf(0.88, -0.92, snap)
			skeleton.set_bone_pose_position(1, Vector3(0.0, 0.83, snap * 0.16))
			skeleton.set_bone_pose_rotation(2, Quaternion.from_euler(Vector3(0.16, rev_twist * 0.55, 0.0)))
			skeleton.set_bone_pose_rotation(3, Quaternion.from_euler(Vector3(0.10, rev_twist * 0.68, 0.14)))
			skeleton.set_bone_pose_rotation(7, Quaternion.from_euler(Vector3(-0.55, lerpf(0.95, -0.95, snap), -0.55)))
			skeleton.set_bone_pose_rotation(9, Quaternion.from_euler(Vector3(0.75, 0.0, 0.65)))
			skeleton.set_bone_pose_rotation(10, Quaternion.from_euler(Vector3(-0.45, 0.0, 0.0)))
		else:
			# Stage 3: 破竹突刺 (Deep martial bow-stance forward piercing thrust!)
			skeleton.set_bone_pose_position(1, Vector3(0.0, 0.79, snap * 0.28))
			skeleton.set_bone_pose_rotation(2, Quaternion.from_euler(Vector3(0.28, -0.35 * snap, 0.0)))
			skeleton.set_bone_pose_rotation(3, Quaternion.from_euler(Vector3(0.20, -0.45 * snap, 0.0)))
			skeleton.set_bone_pose_rotation(7, Quaternion.from_euler(Vector3(-1.38 * snap, 0.35 * snap, 0.0)))
			skeleton.set_bone_pose_rotation(8, Quaternion.from_euler(Vector3(-0.08, 0.0, 0.0)))
			skeleton.set_bone_pose_rotation(9, Quaternion.from_euler(Vector3(1.15, 0.0, 0.0)))
			skeleton.set_bone_pose_rotation(12, Quaternion.from_euler(Vector3(-0.68, 0.0, 0.0)))
			skeleton.set_bone_pose_rotation(13, Quaternion.from_euler(Vector3(0.62, 0.0, 0.0)))
			skeleton.set_bone_pose_rotation(10, Quaternion.from_euler(Vector3(0.52, 0.0, 0.0)))
	elif state == "dash":
		# 御风瞬身: aerodynamic forward lean + trailing sleeves
		skeleton.set_bone_pose_position(1, Vector3(0.0, 0.80, 0.18))
		skeleton.set_bone_pose_rotation(2, Quaternion.from_euler(Vector3(0.45, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(3, Quaternion.from_euler(Vector3(0.28, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(4, Quaternion.from_euler(Vector3(-0.45, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(5, Quaternion.from_euler(Vector3(0.68, 0.0, 0.32)))
		skeleton.set_bone_pose_rotation(7, Quaternion.from_euler(Vector3(0.55, 0.0, -0.32)))
		skeleton.set_bone_pose_rotation(12, Quaternion.from_euler(Vector3(-0.55, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(10, Quaternion.from_euler(Vector3(0.62, 0.0, 0.0)))
	elif state == "cast_loop" or state == "cast_release":
		var lift: float = 1.0 if state == "cast_release" else (0.75 + 0.15 * sin(t * 6.0))
		skeleton.set_bone_pose_rotation(5, Quaternion.from_euler(Vector3(-0.95 * lift, 0.35, 0.18)))
		skeleton.set_bone_pose_rotation(6, Quaternion.from_euler(Vector3(-0.45, 0.25, 0.0)))
		skeleton.set_bone_pose_rotation(7, Quaternion.from_euler(Vector3(-0.85 * lift, -0.25, -0.22)))
	elif state == "hit":
		skeleton.set_bone_pose_position(1, Vector3(0.0, 0.86, -0.10))
		skeleton.set_bone_pose_rotation(2, Quaternion.from_euler(Vector3(-0.28, 0.15, 0.0)))
		skeleton.set_bone_pose_rotation(3, Quaternion.from_euler(Vector3(-0.22, 0.0, 0.0)))
	elif state == "down":
		# dignified one-knee wounded kneel
		skeleton.set_bone_pose_position(1, Vector3(0.0, 0.52, 0.0))
		skeleton.set_bone_pose_rotation(2, Quaternion.from_euler(Vector3(0.32, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(10, Quaternion.from_euler(Vector3(-1.15, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(11, Quaternion.from_euler(Vector3(1.25, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(12, Quaternion.from_euler(Vector3(0.25, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(13, Quaternion.from_euler(Vector3(1.35, 0.0, 0.0)))


func _pose_beast(state: String, t: float) -> void:
	var h_rest: float = skeleton.get_bone_rest(1).origin.y
	if state == "idle":
		var br: float = sin(t * 2.8)
		skeleton.set_bone_pose_position(1, Vector3(0.0, h_rest + br * 0.018, 0.0))
		skeleton.set_bone_pose_rotation(4, Quaternion.from_euler(Vector3(0.12, sin(t * 2.2) * 0.32, 0.0)))
	elif state == "run":
		var ph: float = t * 10.5
		var s: float = sin(ph)
		skeleton.set_bone_pose_position(1, Vector3(0.0, h_rest + absf(cos(ph)) * 0.045, 0.0))
		skeleton.set_bone_pose_rotation(5, Quaternion.from_euler(Vector3(-s * 0.55, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(6, Quaternion.from_euler(Vector3(s * 0.55, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(7, Quaternion.from_euler(Vector3(s * 0.55, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(8, Quaternion.from_euler(Vector3(-s * 0.55, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(4, Quaternion.from_euler(Vector3(-0.22, cos(ph) * 0.35, 0.0)))
	elif state == "attack_1" or state == "attack_2":
		var p: float = smoothstep(0.0, 0.45, clampf(t / 0.38, 0.0, 1.0))
		skeleton.set_bone_pose_position(1, Vector3(0.0, h_rest + 0.08 * p, 0.16 * p))
		skeleton.set_bone_pose_rotation(2, Quaternion.from_euler(Vector3(-0.18 * p, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(3, Quaternion.from_euler(Vector3(0.24 * p, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(5, Quaternion.from_euler(Vector3(-0.75 * p, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(6, Quaternion.from_euler(Vector3(-0.75 * p, 0.0, 0.0)))
	elif state == "cast_loop" or state == "cast_release":
		# 低伏巨肩、怒目平视前扑咆哮（绝不把狼头仰翻朝天遮住眉心妖瞳与獠牙！）
		skeleton.set_bone_pose_position(1, Vector3(0.0, h_rest * 0.94, 0.06))
		skeleton.set_bone_pose_rotation(2, Quaternion.from_euler(Vector3(0.10, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(3, Quaternion.from_euler(Vector3(0.12, sin(t * 6.0) * 0.08, 0.0)))
		skeleton.set_bone_pose_rotation(4, Quaternion.from_euler(Vector3(0.18, sin(t * 4.0) * 0.22, 0.0)))
	elif state == "down":
		skeleton.set_bone_pose_position(1, Vector3(0.0, h_rest * 0.38, 0.0))
		skeleton.set_bone_pose_rotation(1, Quaternion.from_euler(Vector3(0.0, 0.0, 0.45)))


static func _emit_skinned_tri(st: SurfaceTool, v0: Dictionary, v1: Dictionary, v2: Dictionary) -> void:
	var p0: Vector3 = v0["p"] as Vector3
	var p1: Vector3 = v1["p"] as Vector3
	var p2: Vector3 = v2["p"] as Vector3
	var n_avg: Vector3 = (v0["n"] as Vector3) + (v1["n"] as Vector3) + (v2["n"] as Vector3)
	var tri_list: Array[Dictionary] = [v0, v1, v2]
	if ((p2 - p0).cross(p1 - p0)).dot(n_avg) < 0.0:
		tri_list = [v0, v2, v1]
	for vd: Dictionary in tri_list:
		st.set_color(vd["c"] as Color)
		st.set_normal(vd["n"] as Vector3)
		st.set_uv(vd["uv"] as Vector2)
		st.set_bones(vd["b"] as PackedInt32Array)
		st.set_weights(vd["w"] as PackedFloat32Array)
		st.add_vertex(vd["p"] as Vector3)


static func _add_skinned_loft_limb(
	st: SurfaceTool,
	centers: Array[Vector3],
	radii: Array[Vector2],
	segs: int,
	cols: Array[Color],
	bones_arr: Array[PackedInt32Array],
	weights_arr: Array[PackedFloat32Array]
) -> void:
	var rings: int = centers.size()
	var verts: Array[Dictionary] = []
	for r: int in range(rings):
		var c: Vector3 = centers[r]
		var rad: Vector2 = radii[r]
		var col: Color = cols[mini(r, cols.size() - 1)]
		var b_ids: PackedInt32Array = bones_arr[mini(r, bones_arr.size() - 1)]
		var w_vals: PackedFloat32Array = weights_arr[mini(r, weights_arr.size() - 1)]
		var v_uv: float = float(r) / float(maxi(1, rings - 1))
		for s: int in range(segs + 1):
			var u: float = float(s) / float(segs)
			var ang: float = u * TAU
			var sx: float = sin(ang)
			var cz: float = cos(ang)
			verts.append({
				"p": c + Vector3(sx * rad.x, 0.0, cz * rad.y),
				"n": Vector3(sx, 0.08, cz).normalized(),
				"uv": Vector2(u, v_uv),
				"c": col,
				"b": b_ids,
				"w": w_vals,
			})
	for r: int in range(rings - 1):
		for s: int in range(segs):
			var i0: int = r * (segs + 1) + s
			var i1: int = i0 + 1
			var i2: int = i0 + (segs + 1)
			var i3: int = i2 + 1
			_emit_skinned_tri(st, verts[i0], verts[i1], verts[i2])
			_emit_skinned_tri(st, verts[i1], verts[i3], verts[i2])


static func _add_skinned_sleeve_limb(
	st: SurfaceTool,
	centers: Array[Vector3],
	radii: Array[Vector2],
	cols: Array[Color],
	bones_arr: Array[PackedInt32Array],
	weights_arr: Array[PackedFloat32Array]
) -> void:
	# Teardrop Hanfu wide sleeve: rounded top shoulder/forearm, graceful catenary hang underneath (-Y)!
	var rings: int = centers.size()
	var segs: int = 12
	var verts: Array[Dictionary] = []
	for r: int in range(rings):
		var c: Vector3 = centers[r]
		var rad: Vector2 = radii[r] # x = thickness, y = downward drape depth
		var col: Color = cols[mini(r, cols.size() - 1)]
		var b_ids: PackedInt32Array = bones_arr[mini(r, bones_arr.size() - 1)]
		var w_vals: PackedFloat32Array = weights_arr[mini(r, weights_arr.size() - 1)]
		for s: int in range(segs + 1):
			var u: float = float(s) / float(segs)
			var ang: float = u * TAU
			var cz: float = cos(ang)
			var sy: float = sin(ang)
			var y_off: float = sy * (rad.x * 0.72 if sy >= 0.0 else rad.y)
			verts.append({
				"p": c + Vector3(0.0, y_off, cz * rad.x),
				"n": Vector3(0.15, sy, cz).normalized(),
				"uv": Vector2(u, float(r) / float(maxi(1, rings - 1))),
				"c": col,
				"b": b_ids,
				"w": w_vals,
			})
	for r: int in range(rings - 1):
		for s: int in range(segs):
			var i0: int = r * (segs + 1) + s
			var i1: int = i0 + 1
			var i2: int = i0 + (segs + 1)
			var i3: int = i2 + 1
			_emit_skinned_tri(st, verts[i0], verts[i1], verts[i2])
			_emit_skinned_tri(st, verts[i1], verts[i3], verts[i2])


func _build_training_dummy_rig(p_scale_mult: float) -> void:
	_dummy_pivot = Node3D.new()
	_dummy_pivot.name = "DummyHingePivot"
	_dummy_pivot.position = Vector3(0.0, 0.22, 0.0)
	add_child(_dummy_pivot)

	chest_vfx_marker = Marker3D.new()
	chest_vfx_marker.position = Vector3(0.0, 0.72, 0.0)
	_dummy_pivot.add_child(chest_vfx_marker)

	weapon_tip_marker = Marker3D.new()
	weapon_tip_marker.position = Vector3(0.0, 1.05, 0.34)
	_dummy_pivot.add_child(weapon_tip_marker)

	scale = Vector3.ONE * p_scale_mult
	_standing_height_m = 1.62 * p_scale_mult
	if DisplayServer.get_name() == "headless":
		return

	# 1. Stationary octagonal bluestone base plinth & cast-iron collar socket
	var base_st := SurfaceTool.new()
	base_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_stone := Color(0.37, 0.40, 0.41, 0.85)
	var col_stone_dark := Color(0.25, 0.28, 0.30, 0.85)
	var col_iron := Color(0.18, 0.20, 0.22, 0.85)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(base_st, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.16, 0.0), 0.35, 0.31, 8, col_stone_dark, col_stone)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(base_st, Vector3(0.0, 0.16, 0.0), Vector3(0.0, 0.24, 0.0), 0.20, 0.17, 8, col_iron, col_iron)
	_dummy_base_mesh = MeshInstance3D.new()
	_dummy_base_mesh.name = "DummyStoneBase3D"
	_dummy_base_mesh.mesh = base_st.commit()
	_dummy_base_mesh.material_override = actor_mat
	_dummy_base_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_dummy_base_mesh)

	# 2. Hinged seasoned cedar post, braided hemp target wrap, 3 staggered cross-arms, and brass crown cap
	var post_st := SurfaceTool.new()
	post_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_cedar := Color(0.46, 0.30, 0.18, 0.85)
	var col_cedar_dark := Color(0.32, 0.20, 0.12, 0.85)
	var col_hemp := Color(0.66, 0.56, 0.37, 0.85)
	var col_hemp_rib := Color(0.54, 0.44, 0.28, 0.85)
	var col_brass := Color(0.68, 0.54, 0.26, 0.85)

	ProceduralMeshLib3D.add_tapered_cylinder_to_st(post_st, Vector3(0.0, -0.02, 0.0), Vector3(0.0, 1.38, 0.0), 0.132, 0.124, 10, col_cedar_dark, col_cedar)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(post_st, Vector3(0.0, 1.38, 0.0), Vector3(0.0, 1.44, 0.0), 0.142, 0.105, 10, col_cedar_dark, col_brass)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(post_st, Vector3(0.0, 1.44, 0.0), Vector3(0.0, 1.49, 0.0), 0.075, 0.028, 8, col_brass, col_brass)

	# Braided hemp target pad bands around chest height (y = 0.44..0.86)
	for ri: int in range(5):
		var y0: float = 0.44 + float(ri) * 0.084
		var y1: float = y0 + 0.078
		var rc: Color = col_hemp if (ri % 2 == 0) else col_hemp_rib
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(post_st, Vector3(0.0, y0, 0.0), Vector3(0.0, y1, 0.0), 0.148, 0.146, 10, rc, rc)

	# Three staggered Wing-Chun/Song cross-arms & lower sweeping leg bar pointing forward (+Z)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(post_st, Vector3(-0.07, 1.02, 0.04), Vector3(-0.22, 0.99, 0.44), 0.042, 0.028, 8, col_cedar_dark, col_cedar)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(post_st, Vector3(0.07, 0.92, 0.04), Vector3(0.22, 0.89, 0.44), 0.042, 0.028, 8, col_cedar_dark, col_cedar)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(post_st, Vector3(0.0, 0.68, 0.06), Vector3(0.0, 0.72, 0.42), 0.040, 0.028, 8, col_cedar_dark, col_cedar)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(post_st, Vector3(-0.02, 0.24, 0.05), Vector3(0.04, 0.06, 0.36), 0.046, 0.032, 8, col_cedar_dark, col_cedar)

	body_mesh_inst = MeshInstance3D.new()
	body_mesh_inst.name = "DummyPostBody3D"
	body_mesh_inst.mesh = post_st.commit()
	body_mesh_inst.material_override = actor_mat
	body_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_dummy_pivot.add_child(body_mesh_inst)

	_spawn_actor_contact_disc(0.46, 0.86, Vector3.ZERO)
	_spawn_actor_sun_shadow_decal(0.32, -0.08, 1.08)
