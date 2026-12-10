class_name TripoQuadrupedRig3D
extends Node3D
## TA-08 / AB-13 v0.9.0：第一章四足异兽与灵宠自适应骨骼驱动器（狼王 41 骨 / 腐狼 43 骨 / 火狐 39 骨 / 玄甲龟 33 骨）
## - 静态缓存 PackedScene，回放母盘接地 `idle / walk / run` 循环动画，仅在 0.14s 状态切换窗口内做快照混合；
## - 为 `attack_1 / attack_2 / slash / cast_loop / cast_release / hit / down` 叠加脊柱蓄势扑击、利爪挥拍与首领平视咆哮骨骼层；
## - 100% 遵循 `combat_delta` 逻辑时钟（Space 战术凝时下全部骨骼姿态完全定格），并在 NOTIFICATION_PREDELETE 中安全解绑材质。

const QUAD_PROFILES: Dictionary = {
	"boss_mist_wolf_king": {
		"path": "res://assets/models/enemies/boss_mist_wolf_king.glb",
		"outline_w": 0.0052,
		"celadon_grade": 0.16,
		"is_turtle": false,
		"is_boss": true,
		"standing_h": 2.60,
	},
	"enemy_rot_wolf": {
		"path": "res://assets/models/enemies/enemy_rot_wolf.glb",
		"outline_w": 0.0034,
		"celadon_grade": 0.20,
		"is_turtle": false,
		"is_boss": false,
		"standing_h": 1.10,
	},
	"rot_wolf": {
		"path": "res://assets/models/enemies/enemy_rot_wolf.glb",
		"outline_w": 0.0034,
		"celadon_grade": 0.20,
		"is_turtle": false,
		"is_boss": false,
		"standing_h": 1.10,
	},
	"wolf_pup": {
		"path": "res://assets/models/enemies/enemy_rot_wolf.glb",
		"outline_w": 0.0030,
		"celadon_grade": 0.20,
		"is_turtle": false,
		"is_boss": false,
		"standing_h": 0.84,
	},
	"pet_fire_fox": {
		"path": "res://assets/models/pets/pet_fire_fox.glb",
		"outline_w": 0.0028,
		"celadon_grade": 0.08,
		"is_turtle": false,
		"is_boss": false,
		"standing_h": 1.02,
	},
	"fire_fox": {
		"path": "res://assets/models/pets/pet_fire_fox.glb",
		"outline_w": 0.0028,
		"celadon_grade": 0.08,
		"is_turtle": false,
		"is_boss": false,
		"standing_h": 1.02,
	},
	"pet_spirit_turtle": {
		"path": "res://assets/models/pets/pet_spirit_turtle.glb",
		"outline_w": 0.0030,
		"celadon_grade": 0.22,
		"is_turtle": true,
		"is_boss": false,
		"standing_h": 0.68,
	},
	"spirit_turtle": {
		"path": "res://assets/models/pets/pet_spirit_turtle.glb",
		"outline_w": 0.0030,
		"celadon_grade": 0.22,
		"is_turtle": true,
		"is_boss": false,
		"standing_h": 0.68,
	},
}

const CROSSFADE_SEC: float = 0.14

static var _packed_cache: Dictionary = {}
static var _char_shader: Shader = null
static var _outline_shader: Shader = null

var actor_key: String = ""
var glb_root: Node3D = null
var skeleton: Skeleton3D = null
var anim_player: AnimationPlayer = null
var body_mesh_inst: MeshInstance3D = null
var lod_meshes: Array[MeshInstance3D] = []
var lod_tri_counts: Array[int] = []

var character_mat: ShaderMaterial = null
var outline_mat: ShaderMaterial = null
var chest_attach: BoneAttachment3D = null
var head_attach: BoneAttachment3D = null
var chest_vfx_marker: Marker3D = null
var weapon_tip_marker: Marker3D = null

var lod_override: int = -1
var active_lod_level: int = 0
var active_triangle_count: int = 0
var standing_height_m: float = 1.10

var _skel_to_char: Transform3D = Transform3D.IDENTITY
var _mesh_to_meter: float = 1.0
var _bone_map: Dictionary = {}
var _anim_names: Dictionary = {"idle": "idle", "walk": "walk", "run": "run"}
var _is_turtle: bool = false
var _is_boss: bool = false

var _pose_init: bool = false
var _last_rots: Array[Quaternion] = []
var _snap_rots: Array[Quaternion] = []
var _last_root_pos: Vector3 = Vector3.ZERO
var _snap_root_pos: Vector3 = Vector3.ZERO
var _prev_clip_key: String = ""
var _xfade_t: float = 1.0
var _root_bone_idx: int = -1


static func is_available_for(p_sprite_id: String) -> bool:
	if not QUAD_PROFILES.has(p_sprite_id):
		return false
	var p: String = str((QUAD_PROFILES[p_sprite_id] as Dictionary)["path"])
	return ResourceLoader.exists(p)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for lmi: MeshInstance3D in lod_meshes:
			if is_instance_valid(lmi) and lmi.mesh != null:
				for si: int in range(lmi.mesh.get_surface_count()):
					lmi.set_surface_override_material(si, null)
		if character_mat != null:
			character_mat.next_pass = null


func setup_quadruped(p_sprite_id: String) -> bool:
	if not QUAD_PROFILES.has(p_sprite_id):
		return false
	actor_key = p_sprite_id
	var prof: Dictionary = QUAD_PROFILES[p_sprite_id] as Dictionary
	var res_path: String = str(prof["path"])
	_is_turtle = bool(prof["is_turtle"])
	_is_boss = bool(prof["is_boss"])
	standing_height_m = float(prof["standing_h"])

	var ps: PackedScene = null
	if _packed_cache.has(res_path):
		ps = _packed_cache[res_path] as PackedScene
	elif ResourceLoader.exists(res_path):
		ps = load(res_path) as PackedScene
		if ps != null:
			_packed_cache[res_path] = ps
	if ps == null:
		return false

	glb_root = ps.instantiate() as Node3D
	if glb_root == null:
		return false
	glb_root.name = "QuadrupedTripoRoot"
	add_child(glb_root)

	_locate_nodes(glb_root)
	if skeleton == null or body_mesh_inst == null:
		return false

	_cache_bones_and_anims()
	_apply_materials(prof)
	_setup_vfx_attachments()

	step_rig("idle", 0.0, 0.0, 1, 0.0, 1.0, 0.0)
	return true


func _locate_nodes(root_n: Node) -> void:
	for n: Node in root_n.find_children("*", "Skeleton3D", true, false):
		skeleton = n as Skeleton3D
		break
	for n: Node in root_n.find_children("*", "AnimationPlayer", true, false):
		anim_player = n as AnimationPlayer
		break
	if anim_player != null:
		anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		anim_player.active = true

	var lod_map: Dictionary = {}
	for n: Node in root_n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		if mi.name.contains("_LOD0"):
			lod_map[0] = mi
		elif mi.name.contains("_LOD1"):
			lod_map[1] = mi
		elif not lod_map.has(0):
			lod_map[0] = mi

	lod_meshes.clear()
	lod_tri_counts.clear()
	for lv: int in [0, 1]:
		if lod_map.has(lv):
			var lmi: MeshInstance3D = lod_map[lv] as MeshInstance3D
			lod_meshes.append(lmi)
			lod_tri_counts.append(TripoWorldAssetLoader3D._count_mesh_tris(lmi.mesh))
	if not lod_meshes.is_empty():
		body_mesh_inst = lod_meshes[0]

	if skeleton != null:
		var acc_xf: Transform3D = Transform3D.IDENTITY
		var wn: Node = skeleton
		while wn != null and wn != self:
			if wn is Node3D:
				acc_xf = (wn as Node3D).transform * acc_xf
			if wn == glb_root:
				break
			wn = wn.get_parent()
		_skel_to_char = acc_xf
		var sy: float = acc_xf.basis.get_scale().y
		if sy > 0.05:
			_mesh_to_meter = sy


func _cache_bones_and_anims() -> void:
	_bone_map.clear()
	var bcnt: int = skeleton.get_bone_count()
	_last_rots.resize(bcnt)
	_snap_rots.resize(bcnt)
	for bi: int in range(bcnt):
		var rq: Quaternion = skeleton.get_bone_rest(bi).basis.get_rotation_quaternion()
		_last_rots[bi] = rq
		_snap_rots[bi] = rq
		var nm: String = skeleton.get_bone_name(bi)
		_bone_map[nm] = bi
		if nm.begins_with("tripo::") or nm.begins_with("tripo__"):
			_bone_map[nm.substr(7)] = bi
		elif nm.begins_with("tripo_"):
			_bone_map[nm.substr(6)] = bi
	_root_bone_idx = int(_bone_map.get("Root", _bone_map.get("Spine_0", 0)))

	if anim_player != null:
		for an: String in anim_player.get_animation_list():
			var low: String = an.to_lower()
			if low.begins_with("idle"):
				_anim_names["idle"] = an
			elif low.begins_with("walk"):
				_anim_names["walk"] = an
			elif low.begins_with("run"):
				_anim_names["run"] = an


func _bidx(short_name: String) -> int:
	return int(_bone_map.get(short_name, -1))


func _apply_materials(prof: Dictionary) -> void:
	if _char_shader == null:
		_char_shader = load("res://src/presentation/shaders_3d/npr_wuxia_character.gdshader") as Shader
	if _outline_shader == null:
		_outline_shader = load("res://src/presentation/shaders_3d/npr_wuxia_outline.gdshader") as Shader

	outline_mat = ShaderMaterial.new()
	outline_mat.shader = _outline_shader
	outline_mat.set_shader_parameter("ink_color", Color(0.06, 0.08, 0.10, 1.0))
	outline_mat.set_shader_parameter("outline_width", float(prof["outline_w"]))
	outline_mat.set_shader_parameter("max_screen_px", 0.95 if _is_boss else 0.78)
	outline_mat.set_shader_parameter("mesh_to_meter", _mesh_to_meter)

	character_mat = ShaderMaterial.new()
	character_mat.shader = _char_shader
	character_mat.set_shader_parameter("mesh_to_meter", _mesh_to_meter)
	character_mat.set_shader_parameter("has_open_eyesocket", false)
	character_mat.set_shader_parameter("ink_celadon_grade", float(prof["celadon_grade"]))
	character_mat.set_shader_parameter("hair_sheen_strength", 0.12)
	character_mat.next_pass = outline_mat

	var orig_mat: Material = body_mesh_inst.get_active_material(0)
	if orig_mat == null and body_mesh_inst.mesh.get_surface_count() > 0:
		orig_mat = body_mesh_inst.mesh.surface_get_material(0)
	if orig_mat is BaseMaterial3D:
		var bm: BaseMaterial3D = orig_mat as BaseMaterial3D
		if bm.albedo_texture != null:
			character_mat.set_shader_parameter("albedo_tex", bm.albedo_texture)
		if bm.normal_texture != null:
			character_mat.set_shader_parameter("has_normal_tex", true)
			character_mat.set_shader_parameter("normal_tex", bm.normal_texture)
		else:
			character_mat.set_shader_parameter("has_normal_tex", false)
		var orm_t: Texture2D = bm.orm_texture if bm.orm_texture != null else bm.roughness_texture
		if orm_t != null:
			character_mat.set_shader_parameter("has_orm_tex", true)
			character_mat.set_shader_parameter("orm_tex", orm_t)
		else:
			character_mat.set_shader_parameter("has_orm_tex", false)

	for i: int in range(lod_meshes.size()):
		var lmi: MeshInstance3D = lod_meshes[i]
		lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for si: int in range(lmi.mesh.get_surface_count()):
			lmi.set_surface_override_material(si, character_mat)
		lmi.visible = (i == 0)
	active_lod_level = 0
	active_triangle_count = lod_tri_counts[0] if not lod_tri_counts.is_empty() else 0


func _setup_vfx_attachments() -> void:
	var b_sp: int = _bidx("Spine_1")
	if b_sp < 0:
		b_sp = _bidx("Spine_0")
	if b_sp >= 0:
		chest_attach = BoneAttachment3D.new()
		chest_attach.bone_name = skeleton.get_bone_name(b_sp)
		skeleton.add_child(chest_attach)
		chest_vfx_marker = Marker3D.new()
		chest_attach.add_child(chest_vfx_marker)

	var b_hd: int = _bidx("Head_2")
	if b_hd < 0:
		b_hd = _bidx("Head_1")
	if b_hd < 0:
		b_hd = _bidx("Head_0")
	if b_hd >= 0:
		head_attach = BoneAttachment3D.new()
		head_attach.bone_name = skeleton.get_bone_name(b_hd)
		skeleton.add_child(head_attach)
		weapon_tip_marker = Marker3D.new()
		head_attach.add_child(weapon_tip_marker)


func _fk_skel_pose(bi: int) -> Transform3D:
	if bi < 0 or skeleton == null:
		return Transform3D.IDENTITY
	var xf: Transform3D = skeleton.get_bone_pose(bi)
	var p: int = skeleton.get_bone_parent(bi)
	while p >= 0:
		xf = skeleton.get_bone_pose(p) * xf
		p = skeleton.get_bone_parent(p)
	return xf


func _is_bone_descendant_of(child_bi: int, ancestor_bi: int) -> bool:
	if child_bi < 0 or ancestor_bi < 0 or child_bi == ancestor_bi:
		return false
	var cur: int = skeleton.get_bone_parent(child_bi)
	while cur >= 0:
		if cur == ancestor_bi:
			return true
		cur = skeleton.get_bone_parent(cur)
	return false


func _rot_bone_char_axis(short_name: String, axis_char: Vector3, angle_rad: float) -> void:
	var bi: int = _bidx(short_name)
	if bi < 0 or absf(angle_rad) < 0.0001:
		return
	var cur_char_b: Basis = (_skel_to_char.basis * _fk_skel_pose(bi).basis).orthonormalized()
	var new_char_b: Basis = (Basis(axis_char.normalized(), angle_rad) * cur_char_b).orthonormalized()
	var p_bi: int = skeleton.get_bone_parent(bi)
	var parent_char_b: Basis = (_skel_to_char.basis * _fk_skel_pose(p_bi).basis).orthonormalized() if p_bi >= 0 else _skel_to_char.basis.orthonormalized()
	skeleton.set_bone_pose_rotation(bi, (parent_char_b.inverse() * new_char_b).get_rotation_quaternion())


func _rot_bone_preserving_limbs(short_name: String, axis_char: Vector3, angle_rad: float, free_limb: String = "") -> void:
	var bi: int = _bidx(short_name)
	if bi < 0 or absf(angle_rad) < 0.0001:
		return
	# Snapshot character-space orientation of any limb roots that are descendants of `bi` (e.g. wolf front limbs under Head_0 or hind limbs under Spine_0)
	var saved_limbs: Array[Dictionary] = []
	for lm_name: String in ["0_Left_Limb_0", "0_Right_Limb_0", "1_Left_Limb_0", "1_Right_Limb_0"]:
		if lm_name == free_limb:
			continue
		var lbi: int = _bidx(lm_name)
		if lbi >= 0 and _is_bone_descendant_of(lbi, bi):
			var lb_char: Basis = (_skel_to_char.basis * _fk_skel_pose(lbi).basis).orthonormalized()
			saved_limbs.append({"bi": lbi, "char_b": lb_char})

	_rot_bone_char_axis(short_name, axis_char, angle_rad)

	# Counter-rotate descendant limb roots so head/spine overlays never swing planted legs!
	for entry: Dictionary in saved_limbs:
		var lbi2: int = int(entry["bi"])
		var target_char_b: Basis = entry["char_b"] as Basis
		var lp_bi: int = skeleton.get_bone_parent(lbi2)
		var lp_char_b: Basis = (_skel_to_char.basis * _fk_skel_pose(lp_bi).basis).orthonormalized() if lp_bi >= 0 else _skel_to_char.basis.orthonormalized()
		skeleton.set_bone_pose_rotation(lbi2, (lp_char_b.inverse() * target_char_b).get_rotation_quaternion())


func _front_limbs_under_head0() -> bool:
	var b_h0: int = _bidx("Head_0")
	if b_h0 < 0:
		return false
	return _is_bone_descendant_of(_bidx("0_Left_Limb_0"), b_h0) or _is_bone_descendant_of(_bidx("0_Right_Limb_0"), b_h0)


func step_rig(
	anim_state: String,
	anim_clock: float,
	combat_delta: float,
	combo_idx: int,
	hit_flash_val: float,
	alpha_val: float,
	occluded_val: float
) -> void:
	if skeleton == null:
		return

	# Tactical Pause Strict Freeze (combat_delta == 0.0 when staying in the SAME state)
	if _pose_init and combat_delta <= 0.000001 and anim_state == _prev_clip_key:
		_sync_uniforms_and_lod(hit_flash_val, alpha_val, occluded_val)
		return

	skeleton.reset_bone_poses()

	var base_clip_key: String = "idle"
	var speed_mult: float = 1.0
	if anim_state == "walk":
		base_clip_key = "walk"
	elif anim_state == "run" or anim_state == "dash":
		base_clip_key = "run"
		if anim_state == "dash":
			speed_mult = 1.45
	elif anim_state == "wolf_pounce":
		base_clip_key = "run" if not _is_turtle else "walk"
		speed_mult = 1.10

	var clip_name: String = str(_anim_names.get(base_clip_key, "idle"))
	if anim_player != null and anim_player.has_animation(clip_name):
		var anim: Animation = anim_player.get_animation(clip_name)
		if anim != null and anim.length > 0.001:
			var st: float = fposmod(maxf(0.0, anim_clock * speed_mult), anim.length)
			if anim_player.current_animation != clip_name:
				anim_player.play(clip_name)
			anim_player.seek(st, true)
			anim_player.advance(0.0)

	# Determine true neck/skull bone so rotating head NEVER swings front legs when front limbs are children of Head_0!
	var head_free_bone: String = "Head_1" if (_front_limbs_under_head0() and _bidx("Head_1") >= 0) else "Head_0"
	var head_tip_bone: String = "Head_2" if (head_free_bone == "Head_1" and _bidx("Head_2") >= 0) else "Head_1"

	# Layer procedural Wuxia beast combat kinematics in Character Space (+Z forward, +Y up, +X left)
	if anim_state == "attack_1" or anim_state == "attack_2" or anim_state == "slash":
		var dur: float = 0.56 if _is_boss else 0.44
		var u: float = clampf(maxf(0.0, anim_clock) / dur, 0.0, 1.0)
		var coil: float = sin(clampf(u / 0.28, 0.0, 1.0) * PI)
		var strike: float = smoothstep(0.20, 0.44, u) * (1.0 - smoothstep(0.58, 0.96, u))
		var swipe_bone: String = "0_Right_Limb_0" if (combo_idx % 2 == 1 and anim_state != "attack_2") else "0_Left_Limb_0"
		_rot_bone_preserving_limbs("Spine_0", Vector3.RIGHT, strike * 0.22 - coil * 0.14, swipe_bone)
		_rot_bone_preserving_limbs("Spine_1", Vector3.RIGHT, strike * 0.24 - coil * 0.10, swipe_bone)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, -strike * 0.28 + coil * 0.14, swipe_bone)
		_rot_bone_char_axis(head_tip_bone, Vector3.RIGHT, strike * 0.34)
		_rot_bone_char_axis("Tail_0", Vector3.UP, (strike - coil) * 0.38)
		if not _is_turtle:
			_rot_bone_char_axis(swipe_bone, Vector3.RIGHT, -strike * 0.82 + coil * 0.26)
			_rot_bone_char_axis(swipe_bone.replace("Limb_0", "Limb_1"), Vector3.RIGHT, strike * 0.48)
	elif anim_state == "wolf_pounce":
		var dur_p: float = 0.72
		var up: float = clampf(maxf(0.0, anim_clock) / dur_p, 0.0, 1.0)
		var crouch: float = smoothstep(0.0, 0.22, up) * (1.0 - smoothstep(0.24, 0.40, up))
		var leap: float = smoothstep(0.24, 0.48, up) * (1.0 - smoothstep(0.62, 0.96, up))
		if _root_bone_idx >= 0:
			var rp_p: Vector3 = skeleton.get_bone_pose_position(_root_bone_idx)
			skeleton.set_bone_pose_position(_root_bone_idx, Vector3(rp_p.x, rp_p.y * (1.0 - 0.14 * crouch + 0.16 * leap), rp_p.z))
		_rot_bone_preserving_limbs("Spine_0", Vector3.RIGHT, -0.24 * crouch + 0.28 * leap)
		_rot_bone_preserving_limbs("Spine_1", Vector3.RIGHT, -0.18 * crouch + 0.24 * leap)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, 0.18 * crouch - 0.32 * leap)
		_rot_bone_char_axis("0_Left_Limb_0", Vector3.RIGHT, -0.78 * leap)
		_rot_bone_char_axis("0_Right_Limb_0", Vector3.RIGHT, -0.78 * leap)
		_rot_bone_char_axis("Tail_0", Vector3.RIGHT, -0.34 * leap)
	elif anim_state == "wolf_roar" or anim_state == "cast_loop" or anim_state == "cast_release":
		var is_roar_rel: bool = (anim_state == "wolf_roar" or anim_state == "cast_release")
		var tremor: float = sin(anim_clock * 11.5) * (0.14 if is_roar_rel else 0.08)
		var heave: float = sin(anim_clock * 5.4) * 0.09
		var arch: float = -0.24 if is_roar_rel else 0.12
		_rot_bone_preserving_limbs("Spine_0", Vector3.RIGHT, arch + heave * 0.5)
		_rot_bone_preserving_limbs("Spine_1", Vector3.RIGHT, arch * 0.8 + heave)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, -0.36 if is_roar_rel else -0.20)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.UP, tremor)
		_rot_bone_char_axis(head_tip_bone, Vector3.RIGHT, -0.24 if is_roar_rel else 0.08)
		_rot_bone_char_axis("Tail_0", Vector3.UP, sin(anim_clock * 6.5) * 0.34)
	elif anim_state == "fox_flare":
		var uf: float = clampf(maxf(0.0, anim_clock) / 0.52, 0.0, 1.0)
		var flare: float = sin(uf * PI)
		_rot_bone_preserving_limbs("Spine_0", Vector3.RIGHT, -0.20 * flare)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, -0.26 * flare)
		_rot_bone_char_axis("Tail_0", Vector3.RIGHT, -0.68 * flare)
		_rot_bone_char_axis("Tail_0", Vector3.UP, sin(anim_clock * 16.0) * 0.36)
	elif anim_state == "turtle_guard":
		var pulse_t: float = sin(anim_clock * 6.0)
		if _root_bone_idx >= 0:
			var rp_t: Vector3 = skeleton.get_bone_pose_position(_root_bone_idx)
			skeleton.set_bone_pose_position(_root_bone_idx, Vector3(rp_t.x, rp_t.y * 0.86, rp_t.z))
		_rot_bone_preserving_limbs("Spine_0", Vector3.RIGHT, 0.08 + 0.05 * pulse_t)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, 0.24 + 0.06 * pulse_t)
	elif anim_state == "stagger":
		var sw: float = sin(anim_clock * 3.8)
		var pant: float = sin(anim_clock * 7.6)
		if _root_bone_idx >= 0:
			var rp_s: Vector3 = skeleton.get_bone_pose_position(_root_bone_idx)
			skeleton.set_bone_pose_position(_root_bone_idx, Vector3(rp_s.x, rp_s.y * 0.82, rp_s.z))
		_rot_bone_preserving_limbs("Spine_0", Vector3.FORWARD, 0.16 * sw)
		_rot_bone_preserving_limbs("Spine_1", Vector3.RIGHT, 0.18 + 0.08 * pant)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, 0.32 + 0.10 * pant)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.UP, 0.22 * sw)
	elif anim_state == "hit":
		# Dynamic damped recoil + rebound head/spine/tail shudder (eliminates static 0.9deg frozen hit bug!)
		var ht: float = maxf(0.0, anim_clock)
		var prim: float = sin(clampf(ht / 0.22, 0.0, 1.0) * PI)
		var osc: float = sin(ht * 16.0) * exp(-ht * 2.1)
		var tail_w: float = sin(ht * 13.5 + 0.6) * exp(-ht * 1.6)
		var flinch: float = 0.55 * prim + 0.45 * osc
		_rot_bone_preserving_limbs("Spine_0", Vector3.RIGHT, -0.26 * flinch - 0.12 * exp(-ht * 2.2))
		_rot_bone_preserving_limbs("Spine_1", Vector3.UP, 0.22 * osc)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, -0.32 * flinch)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.UP, 0.30 * osc + 0.12 * cos(ht * 11.0) * exp(-ht * 1.8))
		_rot_bone_char_axis(head_tip_bone, Vector3.UP, -0.26 * osc)
		_rot_bone_char_axis("Tail_0", Vector3.UP, 0.42 * tail_w)
	elif anim_state == "down":
		if _root_bone_idx >= 0:
			var rp: Vector3 = skeleton.get_bone_pose_position(_root_bone_idx)
			skeleton.set_bone_pose_position(_root_bone_idx, Vector3(rp.x, rp.y * 0.35, rp.z))
		_rot_bone_char_axis("Spine_0", Vector3.FORWARD, 0.58)
		_rot_bone_char_axis(head_free_bone, Vector3.RIGHT, 0.25)

	_apply_crossfade(anim_state, combat_delta)
	_sync_uniforms_and_lod(hit_flash_val, alpha_val, occluded_val)


func _apply_crossfade(state_id: String, combat_delta: float) -> void:
	var bcnt: int = skeleton.get_bone_count()
	var rpos: Vector3 = skeleton.get_bone_pose_position(_root_bone_idx) if _root_bone_idx >= 0 else Vector3.ZERO

	# Initialize pose OR apply static-prop state switch at combat_delta == 0 (e.g. injured fire fox `down` pose!)
	if not _pose_init or (combat_delta <= 0.000001 and state_id != _prev_clip_key):
		for bi: int in range(bcnt):
			var q: Quaternion = skeleton.get_bone_pose_rotation(bi)
			_last_rots[bi] = q
			_snap_rots[bi] = q
		_last_root_pos = rpos
		_snap_root_pos = rpos
		_prev_clip_key = state_id
		_xfade_t = CROSSFADE_SEC
		_pose_init = true
		return

	if state_id != _prev_clip_key:
		for bi: int in range(bcnt):
			_snap_rots[bi] = _last_rots[bi]
		_snap_root_pos = _last_root_pos
		_xfade_t = 0.0
		_prev_clip_key = state_id

	if combat_delta <= 0.000001:
		for bi: int in range(bcnt):
			skeleton.set_bone_pose_rotation(bi, _last_rots[bi])
		if _root_bone_idx >= 0:
			skeleton.set_bone_pose_position(_root_bone_idx, _last_root_pos)
		return

	if _xfade_t < CROSSFADE_SEC:
		_xfade_t = minf(CROSSFADE_SEC, _xfade_t + combat_delta)
		var u: float = clampf(_xfade_t / CROSSFADE_SEC, 0.0, 1.0)
		var w: float = u * u * (3.0 - 2.0 * u)
		for bi: int in range(bcnt):
			var out_q: Quaternion = _snap_rots[bi].slerp(skeleton.get_bone_pose_rotation(bi), w).normalized()
			_last_rots[bi] = out_q
			skeleton.set_bone_pose_rotation(bi, out_q)
		if _root_bone_idx >= 0:
			_last_root_pos = _snap_root_pos.lerp(rpos, w)
			skeleton.set_bone_pose_position(_root_bone_idx, _last_root_pos)
	else:
		for bi: int in range(bcnt):
			_last_rots[bi] = skeleton.get_bone_pose_rotation(bi)
		_last_root_pos = rpos


func _sync_uniforms_and_lod(hit_flash_val: float, alpha_val: float, occluded_val: float) -> void:
	var target_lod: int = 0
	if lod_override >= 0:
		target_lod = mini(lod_override, maxi(0, lod_meshes.size() - 1))
	elif lod_meshes.size() >= 2 and is_inside_tree():
		var vp: Viewport = get_viewport()
		var cam: Camera3D = vp.get_camera_3d() if vp != null else null
		if cam != null:
			if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
				var cam_fwd: Vector3 = -cam.global_transform.basis.z
				var to_actor: Vector3 = global_position - cam.global_position
				var lateral_dist: float = (to_actor - cam_fwd * to_actor.dot(cam_fwd)).length()
				var focal_r: float = 26.0 if _is_boss else 7.5
				if (not _is_boss and cam.size >= 21.0) or (cam.size >= 13.5 and lateral_dist >= focal_r):
					target_lod = 1
			else:
				if cam.global_position.distance_to(global_position) >= 9.5:
					target_lod = 1

	if target_lod != active_lod_level and target_lod < lod_meshes.size():
		active_lod_level = target_lod
		for i: int in range(lod_meshes.size()):
			lod_meshes[i].visible = (i == target_lod)
	if active_lod_level < lod_meshes.size():
		body_mesh_inst = lod_meshes[active_lod_level]
	if active_lod_level < lod_tri_counts.size():
		active_triangle_count = lod_tri_counts[active_lod_level]

	var al_c: float = clampf(alpha_val, 0.0, 1.0)
	var shd_mode: GeometryInstance3D.ShadowCastingSetting = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if al_c > 0.001
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	for lmi: MeshInstance3D in lod_meshes:
		if is_instance_valid(lmi):
			lmi.cast_shadow = shd_mode

	var root_z_q: float = global_position.z if is_inside_tree() else 0.0
	if character_mat != null:
		character_mat.set_shader_parameter("actor_root_z_m", root_z_q)
		character_mat.set_shader_parameter("hit_flash", clampf(hit_flash_val, 0.0, 1.0))
		character_mat.set_shader_parameter("alpha_mul", al_c)
		character_mat.set_shader_parameter("occlusion_tint", clampf(occluded_val, 0.0, 1.0))
		var b_hd: int = _bidx("Head_0")
		if b_hd >= 0 and is_inside_tree():
			var h_char: Vector3 = (_skel_to_char * _fk_skel_pose(b_hd)).origin
			character_mat.set_shader_parameter("head_center_world", to_global(h_char))
			character_mat.set_shader_parameter("head_forward_world", global_transform.basis.z.normalized())
	if outline_mat != null:
		outline_mat.set_shader_parameter("actor_root_z_m", root_z_q)
		outline_mat.set_shader_parameter("alpha_mul", al_c)
