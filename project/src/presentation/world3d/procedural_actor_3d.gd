class_name ProceduralActor3D
extends Node3D
## 100% 原生 Godot 4.3 3D API（Skeleton3D + Skin + SurfaceTool + BoneAttachment3D）三渲二角色、灵宠与巨兽首领
## 严格对齐 docs/design/20-art-bible.md AB-08 与 10-combat-system.md CB-08：
## - 零贴图拆件、零外部模型文件；真实三维交领广袖、百褶袍摆、束发道冠、断玉剑匣、三尺青锋与巨型双阶段雾隐狼王
## - 支持 360° 偏航旋转、LMB 三段流云拧腰连斩、Shift 御风残影瞬身、Q/E 协战天降演出，且在 Space 战术凝时下 100% 定格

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
}

const COL_SKIN: Color = Color(0.82, 0.71, 0.62, 0.42)
const COL_INNER_COLLAR: Color = Color(0.80, 0.79, 0.75, 0.60)
const COL_BOOTS: Color = Color(0.11, 0.12, 0.14, 0.88)
const COL_BLADE_STEEL: Color = Color(0.72, 0.78, 0.80, 0.80)
const COL_BLADE_JADE: Color = Color(0.46, 0.74, 0.71, 0.98)

static var _human_mesh_cache: Dictionary = {}
static var _beast_mesh_cache: Dictionary = {}

var sprite_id: String = "gu_changqing"
var is_humanoid: bool = true
var is_boss_unit: bool = false
var is_golem_unit: bool = false

var skeleton: Skeleton3D = null
var skin_res: Skin = null
var body_mesh_inst: MeshInstance3D = null
var actor_mat: ShaderMaterial = null
var outline_mat: ShaderMaterial = null

var hand_r_attach: BoneAttachment3D = null
var chest_attach: BoneAttachment3D = null
var head_attach: BoneAttachment3D = null
var weapon_tip_marker: Marker3D = null
var chest_vfx_marker: Marker3D = null

var _orbit_swords_root: Node3D = null
var _orbit_sword_nodes: Array[Node3D] = []
var _orbit_count: int = 0

var _cur_yaw: float = 0.0
var _target_yaw: float = 0.0
var _anim_state: String = "idle"
var _anim_clock: float = 0.0
var _combo_stage: int = 1
var _assist_leap_y: float = 0.0
var _standing_height_m: float = 1.76


func setup_character_3d(p_sprite_id: String, p_scale_mult: float = 1.0) -> void:
	sprite_id = p_sprite_id
	for ch: Node in get_children():
		ch.queue_free()

	_orbit_sword_nodes.clear()
	_orbit_swords_root = null

	var actor_sh: Shader = load("res://src/presentation/shaders_3d/cel_ink_actor.gdshader") as Shader
	var out_sh: Shader = load("res://src/presentation/shaders_3d/ink_outline_hull.gdshader") as Shader
	outline_mat = ShaderMaterial.new()
	outline_mat.shader = out_sh
	outline_mat.set_shader_parameter("ink_color", Color(0.06, 0.07, 0.09, 1.0))
	outline_mat.set_shader_parameter("outline_width", 0.010 if p_sprite_id != "boss_mist_wolf_king" else 0.022)

	actor_mat = ShaderMaterial.new()
	actor_mat.shader = actor_sh
	actor_mat.next_pass = outline_mat

	is_boss_unit = (p_sprite_id == "boss_mist_wolf_king")
	is_golem_unit = (p_sprite_id == "wood_golem")
	var is_quad_beast: bool = is_boss_unit or p_sprite_id.contains("wolf") or p_sprite_id.contains("fox") or p_sprite_id.contains("turtle")
	is_humanoid = HUMAN_PROFILES.has(p_sprite_id) or is_golem_unit or not is_quad_beast
	if DisplayServer.get_name() == "headless":
		return

	if is_humanoid:
		_build_humanoid_rig(p_sprite_id, p_scale_mult)
	else:
		_build_beast_rig(p_sprite_id, p_scale_mult)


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

	var mesh_data: ArrayMesh = _get_or_build_human_mesh(p_id)
	body_mesh_inst = MeshInstance3D.new()
	body_mesh_inst.name = "SkinnedBodyMesh"
	body_mesh_inst.mesh = mesh_data
	body_mesh_inst.skin = skin_res
	body_mesh_inst.material_override = actor_mat
	body_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	skeleton.add_child(body_mesh_inst)
	body_mesh_inst.skeleton = NodePath("..")

	# Attachments: Right-hand weapon, Chest back-gear, Head hats/masks
	hand_r_attach = BoneAttachment3D.new()
	hand_r_attach.bone_name = "hand_r"
	skeleton.add_child(hand_r_attach)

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

	var eff_scale: float = p_scale_mult * (1.36 if is_golem_unit else 1.0)
	scale = Vector3.ONE * eff_scale
	_standing_height_m = 1.78 * eff_scale


func _get_or_build_human_mesh(p_id: String) -> ArrayMesh:
	if _human_mesh_cache.has(p_id):
		return _human_mesh_cache[p_id] as ArrayMesh

	if p_id == "wood_golem":
		var g_mesh: ArrayMesh = _build_wood_golem_mesh()
		_human_mesh_cache[p_id] = g_mesh
		return g_mesh

	var prof: Dictionary = HUMAN_PROFILES.get(p_id, HUMAN_PROFILES["gu_changqing"]) as Dictionary
	var col_robe: Color = prof["robe"] as Color
	var col_skirt: Color = prof["skirt"] as Color
	var col_trim: Color = prof["trim"] as Color
	var col_belt: Color = prof["belt"] as Color
	var col_hair: Color = prof["hair"] as Color
	var col_crown: Color = prof["crown"] as Color
	var wide_sleeve: bool = bool(prof["wide_sleeve"])

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1. Left & Right Martial Boots (Y = 0.000 exactly grounded!)
	for leg_i: int in range(2):
		var lx: float = -0.105 if leg_i == 0 else 0.105
		var b_thigh: int = 10 if leg_i == 0 else 12
		var b_shin: int = 11 if leg_i == 0 else 13
		_add_skinned_loft_limb(
			st,
			[
				Vector3(lx, 0.0, 0.04),
				Vector3(lx, 0.08, 0.02),
				Vector3(lx, 0.44, 0.0),
				Vector3(lx, 0.86, 0.0),
			],
			[
				Vector2(0.068, 0.125),
				Vector2(0.062, 0.082),
				Vector2(0.068, 0.072),
				Vector2(0.082, 0.085),
			],
			10,
			[COL_BOOTS, COL_BOOTS, COL_BOOTS.lightened(0.06), col_skirt.darkened(0.15)],
			[
				PackedInt32Array([b_shin, 0, 0, 0]),
				PackedInt32Array([b_shin, 0, 0, 0]),
				PackedInt32Array([b_shin, b_thigh, 0, 0]),
				PackedInt32Array([b_thigh, 1, 0, 0]),
			],
			[
				PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
				PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
				PackedFloat32Array([0.65, 0.35, 0.0, 0.0]),
				PackedFloat32Array([0.80, 0.20, 0.0, 0.0]),
			]
		)

	# 2. Continuous 12-Pleat Flowing Hanfu Robe Skirt (马面裙/道袍下摆 Y = 0.13 .. 0.94)
	var sk_rings: int = 10
	var sk_segs: int = 28
	var base_idx: int = 0
	var sk_verts: Array[Dictionary] = []
	for r: int in range(sk_rings + 1):
		var v: float = float(r) / float(sk_rings) # 0 = ankle hem (0.13m), 1 = waist (0.94m)
		var y: float = lerpf(0.13, 0.94, v)
		var rx_base: float = lerpf(0.28, 0.145, pow(v, 0.82))
		var rz_base: float = lerpf(0.24, 0.125, pow(v, 0.82))
		var pleat_amp: float = 0.018 * (1.0 - v)
		var r_col: Color = col_trim if v < 0.09 else col_skirt.lightened(0.04 * v)
		for s: int in range(sk_segs + 1):
			var u: float = float(s) / float(sk_segs)
			var ang: float = u * TAU
			var pleat: float = cos(ang * 12.0) * pleat_amp
			var px: float = sin(ang) * (rx_base + pleat)
			var pz: float = cos(ang) * (rz_base + pleat)
			var n: Vector3 = Vector3(sin(ang) * 1.1, 0.22, cos(ang) * 1.1).normalized()
			# Smooth leg-follow weights so strides billow the skirt without stiff paper clipping!
			var leg_blend: float = (1.0 - v) * 0.68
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
		for s: int in range(sk_segs):
			var i0: int = base_idx + r * (sk_segs + 1) + s
			var i1: int = i0 + 1
			var i2: int = i0 + (sk_segs + 1)
			var i3: int = i2 + 1
			_emit_skinned_tri(st, sk_verts[i0], sk_verts[i1], sk_verts[i2])
			_emit_skinned_tri(st, sk_verts[i1], sk_verts[i3], sk_verts[i2])

	# 3. Sculpted Torso + Waist Belt + Crossed Lapel (交领右衽 Y = 0.90 .. 1.49)
	var tr_rings: int = 8
	var tr_segs: int = 24
	var tr_verts: Array[Dictionary] = []
	for r: int in range(tr_rings + 1):
		var v: float = float(r) / float(tr_rings)
		var y: float = lerpf(0.90, 1.49, v)
		# Tapered waist -> athletic chest -> sloped shoulders (削肩)
		var profile_w: float = 0.148 + 0.055 * sin(v * PI * 0.82) - 0.045 * pow(v, 3.0)
		var profile_d: float = 0.118 + 0.028 * sin(v * PI * 0.78) - 0.025 * pow(v, 3.0)
		var w_chest: float = smoothstep(0.35, 0.85, v)
		var w_spine: float = (1.0 - w_chest) * smoothstep(0.05, 0.45, v)
		var w_pel: float = maxf(0.0, 1.0 - w_chest - w_spine)

		for s: int in range(tr_segs + 1):
			var u: float = float(s) / float(tr_segs)
			var ang: float = u * TAU
			var sx: float = sin(ang)
			var cz: float = cos(ang)
			var px: float = sx * profile_w
			var pz: float = cz * profile_d
			var c_here: Color = col_robe
			if v < 0.16:
				c_here = col_belt if absf(sx) > 0.22 or cz < 0.0 else col_crown
			elif cz > 0.35 and v > 0.42:
				# Authentic crossed right-over-left lapel (交领右衽)
				var diag: float = sx + (v - 0.68) * 0.95
				if absf(diag) < 0.14:
					c_here = col_trim
				elif v > 0.74 and absf(sx) < 0.28:
					c_here = COL_INNER_COLLAR
			tr_verts.append({
				"p": Vector3(px, y, pz),
				"n": Vector3(sx, 0.12, cz).normalized(),
				"uv": Vector2(u, v),
				"c": c_here,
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

	# 4. Left & Right Draped Hanfu Sleeves + Hands (自然垂顺衣袖)
	for side_i: int in range(2):
		var sgn: float = -1.0 if side_i == 0 else 1.0
		var b_upper: int = 5 if side_i == 0 else 7
		var b_fore: int = 6 if side_i == 0 else 8
		var sleeve_drop: float = 0.165 if wide_sleeve else 0.068
		var cuff_col: Color = col_trim if wide_sleeve else col_belt
		_add_skinned_sleeve_limb(
			st,
			[
				Vector3(sgn * 0.17, 1.43, 0.0),
				Vector3(sgn * 0.26, 1.28, 0.01),
				Vector3(sgn * 0.34, 1.12, 0.04),
				Vector3(sgn * 0.39, 0.98, 0.08),
				Vector3(sgn * 0.41, 0.93, 0.10),
			],
			[
				Vector2(0.068, 0.072),
				Vector2(0.076, 0.105 if wide_sleeve else 0.072),
				Vector2(0.082 if wide_sleeve else 0.058, sleeve_drop),
				Vector2(0.074 if wide_sleeve else 0.050, sleeve_drop * 0.92),
				Vector2(0.036, 0.038),
			],
			[col_robe, col_robe, col_robe.lightened(0.03), cuff_col, COL_SKIN],
			[
				PackedInt32Array([3, b_upper, 0, 0]),
				PackedInt32Array([b_upper, b_fore, 0, 0]),
				PackedInt32Array([b_upper, b_fore, 0, 0]),
				PackedInt32Array([b_fore, 0, 0, 0]),
				PackedInt32Array([b_fore, 0, 0, 0]),
			],
			[
				PackedFloat32Array([0.35, 0.65, 0.0, 0.0]),
				PackedFloat32Array([0.75, 0.25, 0.0, 0.0]),
				PackedFloat32Array([0.25, 0.75, 0.0, 0.0]),
				PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
				PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
			]
		)

	# 5. Sculpted Neck, Jawline Cranium, Sword-Brows/Eyes & Layered Hair Crown (Y = 1.46 .. 1.84)
	var hd_rings: int = 9
	var hd_segs: int = 22
	var hd_verts: Array[Dictionary] = []
	var head_profiles: Array[Vector2] = [
		Vector2(0.055, 0.055), # 0: neck base 1.46
		Vector2(0.058, 0.060), # 1: neck top 1.52
		Vector2(0.076, 0.088), # 2: chin/jaw 1.55
		Vector2(0.102, 0.112), # 3: cheeks/nose 1.61
		Vector2(0.108, 0.118), # 4: eyes/brows 1.66
		Vector2(0.112, 0.122), # 5: forehead/hairline 1.71
		Vector2(0.102, 0.115), # 6: cranium upper 1.75
		Vector2(0.052, 0.058), # 7: topknot base 1.79
		Vector2(0.044, 0.048), # 8: topknot crown 1.84
		Vector2(0.008, 0.008), # 9: crown tip 1.86
	]
	var head_ys: Array[float] = [1.46, 1.52, 1.55, 1.61, 1.66, 1.71, 1.75, 1.79, 1.84, 1.86]
	for r: int in range(hd_rings + 1):
		var y: float = head_ys[r]
		var rad2: Vector2 = head_profiles[r]
		var w_hd: float = 0.0 if r == 0 else (0.55 if r == 1 else 1.0)
		var w_ch: float = 1.0 - w_hd
		for s: int in range(hd_segs + 1):
			var u: float = float(s) / float(hd_segs)
			var ang: float = u * TAU
			var sx: float = sin(ang)
			var cz: float = cos(ang)
			var nose_bump: float = 0.016 * maxf(0.0, 1.0 - absf(sx) * 5.0) * maxf(0.0, cz) if (r == 3 or r == 4) else 0.0
			var px: float = sx * rad2.x
			var pz: float = cz * rad2.y + nose_bump
			var c_h: Color = COL_SKIN
			if r >= 7:
				c_h = col_crown if r == 7 else col_hair
			elif r >= 5:
				c_h = col_hair if (cz < 0.45 or r == 6) else COL_SKIN
			elif r >= 2 and cz < 0.12:
				c_h = col_hair
			elif r == 4 and cz > 0.72 and absf(sx) > 0.22 and absf(sx) < 0.56:
				# Crisp dark eyes & brows!
				c_h = Color(0.07, 0.08, 0.10, 0.50)
			hd_verts.append({
				"p": Vector3(px, y, pz),
				"n": Vector3(sx, 0.22 if r >= 5 else 0.05, cz).normalized(),
				"uv": Vector2(u, float(r) / float(hd_rings)),
				"c": c_h,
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

	# Flowing long back hair drape (披肩长发与束发飘带)
	_add_skinned_loft_limb(
		st,
		[
			Vector3(0.0, 1.66, -0.10),
			Vector3(0.0, 1.44, -0.14),
			Vector3(0.0, 1.18, -0.16),
			Vector3(0.0, 0.98, -0.17),
		],
		[
			Vector2(0.085, 0.025),
			Vector2(0.105, 0.022),
			Vector2(0.090, 0.018),
			Vector2(0.045, 0.012),
		],
		8,
		[col_hair, col_hair, col_hair, col_crown],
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

	var mesh: ArrayMesh = st.commit()
	_human_mesh_cache[p_id] = mesh
	return mesh


func _build_wood_golem_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_bark: Color = Color(0.24, 0.19, 0.14, 0.88)
	var col_moss: Color = Color(0.20, 0.38, 0.27, 0.85)
	var col_rune: Color = Color(0.35, 0.72, 0.56, 0.99)

	for leg_i: int in range(2):
		var lx: float = -0.18 if leg_i == 0 else 0.18
		var bt: int = 10 if leg_i == 0 else 12
		var bs: int = 11 if leg_i == 0 else 13
		_add_skinned_loft_limb(
			st,
			[Vector3(lx, 0.0, 0.0), Vector3(lx, 0.45, 0.0), Vector3(lx, 0.88, 0.0)],
			[Vector2(0.13, 0.14), Vector2(0.11, 0.11), Vector2(0.14, 0.14)],
			7,
			[col_bark.darkened(0.15), col_bark, col_moss],
			[PackedInt32Array([bs, 0, 0, 0]), PackedInt32Array([bs, bt, 0, 0]), PackedInt32Array([bt, 1, 0, 0])],
			[PackedFloat32Array([1.0, 0.0, 0.0, 0.0]), PackedFloat32Array([0.6, 0.4, 0.0, 0.0]), PackedFloat32Array([0.8, 0.2, 0.0, 0.0])]
		)
	_add_skinned_loft_limb(
		st,
		[Vector3(0.0, 0.82, 0.0), Vector3(0.0, 1.18, 0.0), Vector3(0.0, 1.54, 0.0), Vector3(0.0, 1.82, 0.04)],
		[Vector2(0.24, 0.20), Vector2(0.34, 0.26), Vector2(0.38, 0.28), Vector2(0.18, 0.18)],
		8,
		[col_bark, col_rune, col_moss, col_bark.lightened(0.08)],
		[
			PackedInt32Array([1, 0, 0, 0]),
			PackedInt32Array([2, 3, 0, 0]),
			PackedInt32Array([3, 0, 0, 0]),
			PackedInt32Array([4, 0, 0, 0]),
		],
		[
			PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
			PackedFloat32Array([0.5, 0.5, 0.0, 0.0]),
			PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
			PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
		]
	)
	for side_i: int in range(2):
		var sgn: float = -1.0 if side_i == 0 else 1.0
		var bu: int = 5 if side_i == 0 else 7
		var bf: int = 6 if side_i == 0 else 8
		_add_skinned_loft_limb(
			st,
			[Vector3(sgn * 0.34, 1.46, 0.0), Vector3(sgn * 0.48, 1.12, 0.06), Vector3(sgn * 0.52, 0.72, 0.12)],
			[Vector2(0.14, 0.14), Vector2(0.12, 0.12), Vector2(0.16, 0.16)],
			7,
			[col_moss, col_bark, col_bark.darkened(0.10)],
			[PackedInt32Array([bu, 0, 0, 0]), PackedInt32Array([bu, bf, 0, 0]), PackedInt32Array([bf, 0, 0, 0])],
			[PackedFloat32Array([1.0, 0.0, 0.0, 0.0]), PackedFloat32Array([0.4, 0.6, 0.0, 0.0]), PackedFloat32Array([1.0, 0.0, 0.0, 0.0])]
		)
	return st.commit()


func _attach_human_props(p_id: String) -> void:
	if is_golem_unit:
		return
	var prof: Dictionary = HUMAN_PROFILES.get(p_id, HUMAN_PROFILES["gu_changqing"]) as Dictionary
	var sw_style: String = str(prof["sword_style"])
	var back_prop: String = str(prof["back_prop"])
	var hat_kind: String = str(prof["hat"])

	# Weapon in hand_r
	if sw_style != "none":
		var wst: SurfaceTool = SurfaceTool.new()
		wst.begin(Mesh.PRIMITIVE_TRIANGLES)
		if sw_style == "qingfeng" or sw_style == "broadsword":
			var blade_len: float = 1.06 if sw_style == "qingfeng" else 1.16
			var blade_w: float = 0.042 if sw_style == "qingfeng" else 0.078
			var guard_col: Color = ProceduralMeshLib3D.COL_BRONZE_GOLD
			ProceduralMeshLib3D.add_box_to_st(wst, Vector3(0.0, 0.0, -0.09), Vector3(0.032, 0.032, 0.18), ProceduralMeshLib3D.COL_TIMBER_DARK)
			ProceduralMeshLib3D.add_box_to_st(wst, Vector3(0.0, 0.0, 0.02), Vector3(blade_w * 2.8, 0.042, 0.036), guard_col)
			ProceduralMeshLib3D.add_box_to_st(wst, Vector3(0.0, 0.0, blade_len * 0.44), Vector3(blade_w, 0.016, blade_len * 0.84), COL_BLADE_STEEL)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(wst, Vector3(0.0, 0.0, blade_len * 0.86), Vector3(0.0, 0.0, blade_len + 0.06), blade_w * 0.52, 0.004, 4, COL_BLADE_STEEL, COL_BLADE_JADE)
			weapon_tip_marker.position = Vector3(0.0, 0.0, blade_len)
		elif sw_style == "twin_blades":
			ProceduralMeshLib3D.add_box_to_st(wst, Vector3(0.0, 0.0, 0.36), Vector3(0.048, 0.018, 0.78), COL_BLADE_STEEL.darkened(0.15))
			weapon_tip_marker.position = Vector3(0.0, 0.0, 0.76)
		elif sw_style == "shaman_staff":
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(wst, Vector3(0.0, -0.55, 0.0), Vector3(0.0, 0.85, 0.06), 0.032, 0.042, 6, ProceduralMeshLib3D.COL_CAVE_ROOT, ProceduralMeshLib3D.COL_TIMBER_WARM)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(wst, Vector3(0.0, 0.85, 0.06), Vector3(0.0, 1.08, 0.08), 0.10, 0.02, 6, Color(0.54, 0.30, 0.56, 0.99), Color(0.68, 0.42, 0.68, 0.99))
			weapon_tip_marker.position = Vector3(0.0, 1.0, 0.08)
		elif sw_style == "herb_vial":
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(wst, Vector3(0.0, 0.0, 0.04), Vector3(0.0, 0.16, 0.06), 0.052, 0.024, 8, COL_BLADE_JADE, COL_INNER_COLLAR)
			weapon_tip_marker.position = Vector3(0.0, 0.16, 0.08)
		elif sw_style == "wood_cane":
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(wst, Vector3(0.0, -0.82, 0.04), Vector3(0.0, 0.18, 0.04), 0.024, 0.032, 6, ProceduralMeshLib3D.COL_TIMBER_WARM, ProceduralMeshLib3D.COL_TIMBER_DARK)

		var w_mi: MeshInstance3D = MeshInstance3D.new()
		w_mi.name = "WeaponMesh"
		w_mi.mesh = wst.commit()
		w_mi.material_override = actor_mat
		hand_r_attach.add_child(w_mi)

	# Back gear on chest_attach
	if back_prop != "none":
		var bst: SurfaceTool = SurfaceTool.new()
		bst.begin(Mesh.PRIMITIVE_TRIANGLES)
		if back_prop == "sword_box":
			# Carved dark-jade 断玉剑匣 slung diagonally across back
			ProceduralMeshLib3D.add_box_to_st(bst, Vector3(-0.02, 0.02, -0.16), Vector3(0.19, 0.78, 0.10), Color(0.14, 0.22, 0.24, 0.88), 0.0)
			ProceduralMeshLib3D.add_box_to_st(bst, Vector3(-0.02, 0.02, -0.215), Vector3(0.07, 0.64, 0.02), COL_BLADE_JADE)
		elif back_prop == "herb_basket":
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(bst, Vector3(0.0, -0.22, -0.19), Vector3(0.0, 0.16, -0.21), 0.13, 0.16, 8, ProceduralMeshLib3D.COL_THATCH_ROOF.darkened(0.15), ProceduralMeshLib3D.COL_THATCH_ROOF)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(bst, Vector3(0.0, 0.14, -0.21), Vector3(0.0, 0.25, -0.21), 0.14, 0.06, 7, ProceduralMeshLib3D.COL_BAMBOO_LEAF, COL_BLADE_JADE)
		elif back_prop == "cape" or back_prop == "straw_cape":
			var c_col: Color = Color(0.72, 0.68, 0.58, 0.78) if back_prop == "cape" else ProceduralMeshLib3D.COL_THATCH_ROOF.darkened(0.24)
			var trim_c: Color = Color(0.68, 0.52, 0.26, 0.82) if back_prop == "cape" else c_col.darkened(0.15)
			# Gracefully draped multi-segment curved cloak hugging the back instead of a rigid board!
			for seg_i: int in range(4):
				var t0: float = float(seg_i) / 4.0
				var y_seg: float = 0.04 - t0 * 0.62
				var z_seg: float = -0.13 - t0 * t0 * 0.14
				var w_seg: float = lerpf(0.32, 0.46, t0)
				ProceduralMeshLib3D.add_box_to_st(bst, Vector3(0.0, y_seg, z_seg), Vector3(w_seg, 0.18, 0.025), trim_c if seg_i == 3 else c_col)
		var b_mi: MeshInstance3D = MeshInstance3D.new()
		b_mi.name = "BackPropMesh"
		if back_prop == "sword_box":
			b_mi.rotation.z = -0.34
		b_mi.mesh = bst.commit()
		b_mi.material_override = actor_mat
		chest_attach.add_child(b_mi)

	# Waist scabbard for sword wielders
	if sw_style == "qingfeng" or sw_style == "broadsword":
		var sc_st: SurfaceTool = SurfaceTool.new()
		sc_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		ProceduralMeshLib3D.add_box_to_st(sc_st, Vector3(-0.16, -0.36, -0.04), Vector3(0.032, 0.042, 0.84), Color(0.14, 0.18, 0.20, 0.85))
		var sc_mi: MeshInstance3D = MeshInstance3D.new()
		sc_mi.rotation.x = 0.42
		sc_mi.mesh = sc_st.commit()
		sc_mi.material_override = actor_mat
		chest_attach.add_child(sc_mi)

	# Head hats / masks on head_attach
	if hat_kind == "bamboo_hat":
		var hst: SurfaceTool = SurfaceTool.new()
		hst.begin(Mesh.PRIMITIVE_TRIANGLES)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(hst, Vector3(0.0, 0.16, 0.0), Vector3(0.0, 0.34, 0.0), 0.34, 0.03, 12, ProceduralMeshLib3D.COL_THATCH_ROOF.darkened(0.22), ProceduralMeshLib3D.COL_TIMBER_DARK)
		var h_mi: MeshInstance3D = MeshInstance3D.new()
		h_mi.mesh = hst.commit()
		h_mi.material_override = actor_mat
		head_attach.add_child(h_mi)
	elif hat_kind == "shaman_mask":
		var mst: SurfaceTool = SurfaceTool.new()
		mst.begin(Mesh.PRIMITIVE_TRIANGLES)
		ProceduralMeshLib3D.add_box_to_st(mst, Vector3(0.0, 0.12, 0.12), Vector3(0.18, 0.22, 0.04), ProceduralMeshLib3D.COL_TIMBER_WARM)
		for sx: float in [-1.0, 1.0]:
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(mst, Vector3(sx * 0.08, 0.22, 0.08), Vector3(sx * 0.22, 0.44, 0.04), 0.03, 0.01, 5, ProceduralMeshLib3D.COL_CAVE_ROOT, COL_INNER_COLLAR)
		var m_mi: MeshInstance3D = MeshInstance3D.new()
		m_mi.mesh = mst.commit()
		m_mi.material_override = actor_mat
		head_attach.add_child(m_mi)


func _build_beast_rig(p_id: String, p_scale_mult: float) -> void:
	skeleton = Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	add_child(skeleton)

	# 9-bone quadruped rig (root -> body -> chest -> head, tail, 4 legs)
	var h_body: float = 0.42
	var len_body: float = 0.62
	var beast_scale: float = p_scale_mult
	if p_id == "boss_mist_wolf_king":
		h_body = 1.28
		len_body = 1.95
		beast_scale = 1.18 * p_scale_mult
	elif p_id == "corrupt_wolf":
		h_body = 0.64
		len_body = 1.05
	elif p_id == "wolf_pup":
		h_body = 0.46
		len_body = 0.74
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

	var lx: float = len_body * 0.22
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

	var b_mesh: ArrayMesh = _get_or_build_beast_mesh(p_id, h_body, len_body)
	body_mesh_inst = MeshInstance3D.new()
	body_mesh_inst.name = "SkinnedBeastMesh"
	body_mesh_inst.mesh = b_mesh
	body_mesh_inst.skin = skin_res
	body_mesh_inst.material_override = actor_mat
	body_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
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
	_standing_height_m = (h_body * 1.95) * beast_scale


func _get_or_build_beast_mesh(p_id: String, h_body: float, len_body: float) -> ArrayMesh:
	if _beast_mesh_cache.has(p_id):
		return _beast_mesh_cache[p_id] as ArrayMesh

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var col_fur: Color = Color(0.72, 0.34, 0.20, 0.80)
	var col_belly: Color = Color(0.82, 0.77, 0.68, 0.72)
	var col_accent: Color = Color(0.84, 0.54, 0.26, 0.96)
	if p_id == "boss_mist_wolf_king":
		col_fur = Color(0.18, 0.22, 0.24, 0.88)
		col_belly = Color(0.24, 0.34, 0.28, 0.85)
		col_accent = Color(0.36, 0.74, 0.56, 0.99)
	elif p_id == "corrupt_wolf" or p_id == "wolf_pup":
		col_fur = Color(0.24, 0.23, 0.27, 0.86)
		col_belly = Color(0.36, 0.32, 0.38, 0.82)
		col_accent = Color(0.54, 0.32, 0.56, 0.98)
	elif p_id == "pet_spirit_turtle":
		col_fur = Color(0.20, 0.38, 0.36, 0.86)
		col_belly = Color(0.56, 0.50, 0.36, 0.82)
		col_accent = Color(0.42, 0.74, 0.72, 0.98)

	# 4 articulated legs grounded strictly at Y = 0.000
	var lx: float = len_body * 0.22
	var lz: float = len_body * 0.32
	var leg_coords: Array[Array] = [
		[5, Vector3(-lx, 0.0, lz)],
		[6, Vector3(lx, 0.0, lz)],
		[7, Vector3(-lx, 0.0, -lz)],
		[8, Vector3(lx, 0.0, -lz)],
	]
	for ld: Array in leg_coords:
		var bi: int = int(ld[0])
		var fp: Vector3 = ld[1] as Vector3
		var r_paw: float = h_body * 0.13
		_add_skinned_loft_limb(
			st,
			[fp, fp + Vector3(0.0, h_body * 0.48, 0.0), fp + Vector3(0.0, h_body * 0.95, 0.0)],
			[Vector2(r_paw, r_paw * 1.2), Vector2(r_paw * 0.88, r_paw * 0.95), Vector2(r_paw * 1.35, r_paw * 1.45)],
			8,
			[col_fur.darkened(0.22), col_fur, col_fur],
			[PackedInt32Array([bi, 0, 0, 0]), PackedInt32Array([bi, 0, 0, 0]), PackedInt32Array([bi, 1, 0, 0])],
			[PackedFloat32Array([1.0, 0.0, 0.0, 0.0]), PackedFloat32Array([1.0, 0.0, 0.0, 0.0]), PackedFloat32Array([0.7, 0.3, 0.0, 0.0])]
		)

	# Muscular torso -> deep chest -> lupine/vulpine snout head
	var body_w: float = len_body * (0.48 if p_id == "pet_spirit_turtle" else 0.26)
	var body_h: float = h_body * (0.52 if p_id == "pet_spirit_turtle" else 0.38)
	_add_skinned_loft_limb(
		st,
		[
			Vector3(0.0, h_body * 1.02, -len_body * 0.46),
			Vector3(0.0, h_body * 1.06, -len_body * 0.12),
			Vector3(0.0, h_body * 1.16, len_body * 0.32),
			Vector3(0.0, h_body * 1.40, len_body * 0.58),
			Vector3(0.0, h_body * 1.34, len_body * 0.84),
		],
		[
			Vector2(body_w * 0.68, body_h * 0.68),
			Vector2(body_w * 0.95, body_h * 0.92),
			Vector2(body_w * 1.18, body_h * 1.15),
			Vector2(body_w * 0.82, body_h * 0.85),
			Vector2(body_w * 0.36, body_h * 0.38),
		],
		12,
		[col_fur, col_fur, col_belly, col_fur.lightened(0.06), col_fur.darkened(0.15)],
		[
			PackedInt32Array([1, 0, 0, 0]),
			PackedInt32Array([1, 2, 0, 0]),
			PackedInt32Array([2, 0, 0, 0]),
			PackedInt32Array([3, 2, 0, 0]),
			PackedInt32Array([3, 0, 0, 0]),
		],
		[
			PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
			PackedFloat32Array([0.7, 0.3, 0.0, 0.0]),
			PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
			PackedFloat32Array([0.8, 0.2, 0.0, 0.0]),
			PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
		]
	)

	# Pointed ears + Boss dorsal armor horns / Fox 3 tails!
	if p_id != "pet_spirit_turtle":
		for sx: float in [-1.0, 1.0]:
			_add_skinned_loft_limb(
				st,
				[
					Vector3(sx * body_w * 0.52, h_body * 1.54, len_body * 0.54),
					Vector3(sx * body_w * 0.68, h_body * 1.92, len_body * 0.50),
				],
				[Vector2(body_w * 0.22, body_w * 0.18), Vector2(0.01, 0.01)],
				5,
				[col_fur, col_accent],
				[PackedInt32Array([3, 0, 0, 0]), PackedInt32Array([3, 0, 0, 0])],
				[PackedFloat32Array([1.0, 0.0, 0.0, 0.0]), PackedFloat32Array([1.0, 0.0, 0.0, 0.0])]
			)

	var tail_count: int = 3 if p_id == "pet_fire_fox" else (2 if p_id == "boss_mist_wolf_king" else 1)
	for ti: int in range(tail_count):
		var spread_x: float = float(ti - (tail_count - 1) * 0.5) * body_w * 0.85
		_add_skinned_loft_limb(
			st,
			[
				Vector3(spread_x * 0.25, h_body * 1.08, -len_body * 0.44),
				Vector3(spread_x * 0.75, h_body * 1.38, -len_body * 0.78),
				Vector3(spread_x * 1.05, h_body * 1.62, -len_body * 1.08),
			],
			[
				Vector2(body_w * 0.34, body_w * 0.34),
				Vector2(body_w * 0.52, body_w * 0.52),
				Vector2(0.02, 0.02),
			],
			8,
			[col_fur, col_accent, col_belly],
			[
				PackedInt32Array([4, 1, 0, 0]),
				PackedInt32Array([4, 0, 0, 0]),
				PackedInt32Array([4, 0, 0, 0]),
			],
			[
				PackedFloat32Array([0.7, 0.3, 0.0, 0.0]),
				PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
				PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
			]
		)

	if p_id == "boss_mist_wolf_king":
		# Crown emerald spirit horn + dorsal wooden armor spikes!
		_add_skinned_loft_limb(
			st,
			[Vector3(0.0, h_body * 1.62, len_body * 0.64), Vector3(0.0, h_body * 2.15, len_body * 0.78)],
			[Vector2(0.14, 0.16), Vector2(0.02, 0.02)],
			6,
			[col_belly, col_accent],
			[PackedInt32Array([3, 0, 0, 0]), PackedInt32Array([3, 0, 0, 0])],
			[PackedFloat32Array([1.0, 0.0, 0.0, 0.0]), PackedFloat32Array([1.0, 0.0, 0.0, 0.0])]
		)

	var mesh: ArrayMesh = st.commit()
	_beast_mesh_cache[p_id] = mesh
	return mesh


func set_orbit_sword_count(cnt: int) -> void:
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

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ProceduralMeshLib3D.add_box_to_st(st, Vector3(0.0, 0.42, 0.0), Vector3(0.036, 0.76, 0.014), COL_BLADE_JADE)
	ProceduralMeshLib3D.add_box_to_st(st, Vector3(0.0, 0.04, 0.0), Vector3(0.12, 0.03, 0.03), ProceduralMeshLib3D.COL_BRONZE_GOLD)
	var smesh: ArrayMesh = st.commit()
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
	# Convert 2D logical facing (x right, y down/+Z) -> 3D yaw around +Y (+Z is 0 rad, +X is +PI/2)
	if facing_2d.length_squared() > 0.0001:
		_target_yaw = atan2(facing_2d.x, facing_2d.y)
	if combat_delta > 0.0:
		_cur_yaw = lerp_angle(_cur_yaw, _target_yaw, minf(1.0, combat_delta * 18.0))
	else:
		_cur_yaw = _target_yaw
	rotation.y = _cur_yaw

	_anim_state = anim_state
	_anim_clock = anim_timer
	_combo_stage = combo_idx

	if actor_mat != null:
		actor_mat.set_shader_parameter("hit_flash", clampf(hit_flash_val, 0.0, 1.0))
		actor_mat.set_shader_parameter("alpha_mul", clampf(alpha_val, 0.0, 1.0))
		actor_mat.set_shader_parameter("occlusion_tint", clampf(occluded_val, 0.0, 1.0))
	if outline_mat != null:
		outline_mat.set_shader_parameter("alpha_mul", clampf(alpha_val, 0.0, 1.0))

	# Orbiting spirit swords behind Gu Changqing (strictly frozen when combat_delta == 0)
	if _orbit_swords_root != null and not _orbit_sword_nodes.is_empty():
		var cnt: int = _orbit_sword_nodes.size()
		for i: int in range(cnt):
			var sn: Node3D = _orbit_sword_nodes[i]
			var fan_t: float = (float(i) - float(cnt - 1) * 0.5)
			var bob: float = sin(_anim_clock * 3.2 + float(i) * 1.4) * 0.06
			sn.position = Vector3(fan_t * 0.28, 1.36 + bob, -0.34)
			sn.rotation = Vector3(0.18, 0.0, -fan_t * 0.32)

	if skeleton == null:
		return
	skeleton.reset_bone_poses()

	if is_humanoid:
		_pose_humanoid(anim_state, anim_timer, combo_idx)
	else:
		_pose_beast(anim_state, anim_timer)


func _pose_humanoid(state: String, t: float, combo_idx: int) -> void:
	# Rest pose: natural relaxed downward-hanging offhand & sword poised gracefully low-forward (~32° downward tilt!)
	skeleton.set_bone_pose_rotation(5, Quaternion.from_euler(Vector3(0.06, 0.0, 0.12)))
	skeleton.set_bone_pose_rotation(6, Quaternion.from_euler(Vector3(-0.14, 0.0, 0.04)))
	skeleton.set_bone_pose_rotation(7, Quaternion.from_euler(Vector3(-0.16, -0.18, -0.14)))
	skeleton.set_bone_pose_rotation(8, Quaternion.from_euler(Vector3(-0.28, 0.0, 0.0)))
	skeleton.set_bone_pose_rotation(9, Quaternion.from_euler(Vector3(0.76, -0.12, 0.0)))

	if state == "idle":
		var breath: float = sin(t * 2.4)
		skeleton.set_bone_pose_position(1, Vector3(0.0, 0.90 + breath * 0.012, 0.0))
		skeleton.set_bone_pose_rotation(2, Quaternion.from_euler(Vector3(breath * 0.025, -0.14, 0.0)))
		skeleton.set_bone_pose_rotation(3, Quaternion.from_euler(Vector3(0.0, -0.10, 0.0)))
		skeleton.set_bone_pose_rotation(4, Quaternion.from_euler(Vector3(0.0, 0.22, 0.0)))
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
		if state == "attack_1" and combo_idx == 1:
			# Stage 1: 惊鸿斜劈 (Right-to-Left diagonal 3D waist twist & cleave!)
			var yaw_twist: float = lerpf(-0.68, 0.85, snap)
			skeleton.set_bone_pose_position(1, Vector3(0.0, 0.84, snap * 0.18))
			skeleton.set_bone_pose_rotation(2, Quaternion.from_euler(Vector3(0.18, yaw_twist * 0.55, 0.0)))
			skeleton.set_bone_pose_rotation(3, Quaternion.from_euler(Vector3(0.12, yaw_twist * 0.65, -0.12)))
			skeleton.set_bone_pose_rotation(7, Quaternion.from_euler(Vector3(lerpf(-1.25, -0.25, snap), lerpf(-0.65, 0.95, snap), -0.45)))
			skeleton.set_bone_pose_rotation(8, Quaternion.from_euler(Vector3(-0.22, 0.0, 0.0)))
			skeleton.set_bone_pose_rotation(9, Quaternion.from_euler(Vector3(0.65, 0.0, -0.55)))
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
		skeleton.set_bone_pose_rotation(2, Quaternion.from_euler(Vector3(-0.28 * p, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(3, Quaternion.from_euler(Vector3(0.35 * p, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(5, Quaternion.from_euler(Vector3(-0.75 * p, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(6, Quaternion.from_euler(Vector3(-0.75 * p, 0.0, 0.0)))
	elif state == "cast_loop" or state == "cast_release":
		skeleton.set_bone_pose_rotation(2, Quaternion.from_euler(Vector3(-0.32, 0.0, 0.0)))
		skeleton.set_bone_pose_rotation(3, Quaternion.from_euler(Vector3(-0.48, sin(t * 8.0) * 0.12, 0.0)))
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
