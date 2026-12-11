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
static var _quad_hull_cache: Dictionary = {}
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
var _limb_chains: Dictionary = {}
var _anim_names: Dictionary = {"idle": "idle", "walk": "walk", "run": "run"}
var _is_turtle: bool = false
var _is_boss: bool = false

var _qhull_b0: PackedInt32Array = PackedInt32Array()
var _qhull_b1: PackedInt32Array = PackedInt32Array()
var _qhull_b2: PackedInt32Array = PackedInt32Array()
var _qhull_b3: PackedInt32Array = PackedInt32Array()
var _qhull_w0: PackedFloat32Array = PackedFloat32Array()
var _qhull_w1: PackedFloat32Array = PackedFloat32Array()
var _qhull_w2: PackedFloat32Array = PackedFloat32Array()
var _qhull_w3: PackedFloat32Array = PackedFloat32Array()
var _qhull_p0: PackedVector3Array = PackedVector3Array()
var _qhull_p1: PackedVector3Array = PackedVector3Array()
var _qhull_p2: PackedVector3Array = PackedVector3Array()
var _qhull_p3: PackedVector3Array = PackedVector3Array()
var _qhull_unique_bones: PackedInt32Array = PackedInt32Array()

var _pose_init: bool = false
var _last_rots: Array[Quaternion] = []
var _snap_rots: Array[Quaternion] = []
var _last_root_pos: Vector3 = Vector3.ZERO
var _snap_root_pos: Vector3 = Vector3.ZERO
var _last_spine0_pos: Vector3 = Vector3.ZERO
var _snap_spine0_pos: Vector3 = Vector3.ZERO
var _prev_clip_key: String = ""
var _xfade_t: float = 1.0
var _root_bone_idx: int = -1
var _spine0_bone_idx: int = -1
var _chest_bone_idx: int = -1
var _head_bone_idx: int = -1
var _hip_height_m: float = 1.15
var _last_root_lift_ratio: float = 0.0
var _last_base_clip_key: String = "idle"
var _last_min_y_m: float = 0.006

var hit_dir_local: Vector3 = Vector3(0.0, 0.0, -1.0)
var hit_flash_tint: Vector3 = Vector3(0.42, 0.68, 0.70)
var _shudder_t: float = -1.0
var _shudder_dur: float = 0.18
var _shudder_dir: Vector3 = Vector3(0.0, 0.0, -1.0)


func trigger_upper_body_shudder(local_dir: Vector3 = Vector3(0.0, 0.0, -1.0), dur_sec: float = 0.18) -> void:
	_shudder_t = 0.0
	_shudder_dur = clampf(dur_sec, 0.10, 0.20)
	_shudder_dir = local_dir.normalized() if local_dir.length_squared() > 0.001 else Vector3(0.0, 0.0, -1.0)


func get_current_root_lift_ratio() -> float:
	return _last_root_lift_ratio


func is_using_run_loop_base() -> bool:
	return _last_base_clip_key == "run"


func get_independent_mouth_world() -> Vector3:
	if skeleton == null or not is_inside_tree():
		return global_position + Vector3(0.0, standing_height_m * 0.65, 0.0)
	var b_hd: int = _head_bone_idx if _head_bone_idx >= 0 else _bidx("Head_2")
	if b_hd < 0:
		b_hd = _bidx("Head_1")
	if b_hd < 0:
		b_hd = _bidx("Head_0")
	if b_hd < 0:
		return global_position + Vector3(0.0, standing_height_m * 0.65, 0.0)
	var p_char: Vector3 = (_skel_to_char * _fk_skel_pose(b_hd)).origin
	return to_global(p_char)


func get_independent_chest_world() -> Vector3:
	if skeleton == null or not is_inside_tree():
		return global_position + Vector3(0.0, standing_height_m * 0.48, 0.0)
	var b_sp: int = _chest_bone_idx if _chest_bone_idx >= 0 else _bidx("Spine_1")
	if b_sp < 0:
		b_sp = _bidx("Spine_0")
	if b_sp < 0:
		return global_position + Vector3(0.0, standing_height_m * 0.48, 0.0)
	var p_char: Vector3 = (_skel_to_char * _fk_skel_pose(b_sp)).origin
	return to_global(p_char)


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
	_cache_quad_ground_hull(res_path)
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
	_limb_chains.clear()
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
	_spine0_bone_idx = int(_bone_map.get("Spine_0", -1))

	skeleton.reset_bone_poses()
	if _spine0_bone_idx >= 0:
		var sp_char_y: float = (_skel_to_char * _fk_skel_pose(_spine0_bone_idx)).origin.y
		_hip_height_m = maxf(0.28, sp_char_y)
	else:
		_hip_height_m = maxf(0.28, standing_height_m * 0.45)

	# Resolve anatomical 2-bone IK chains (upper -> mid -> paw) for all 4 quadruped limbs,
	# skipping horizontal scapula segments when Limb_0 -> Limb_1 is nearly horizontal (e.g. Wolf King & Fox forelegs).
	for pref: String in ["0_Left", "0_Right", "1_Left", "1_Right"]:
		var chain: Array[int] = []
		for k: int in range(5):
			var lbi: int = _bidx("%s_Limb_%d" % [pref, k])
			if lbi >= 0:
				chain.append(lbi)
		if chain.size() >= 3:
			var y0: float = (_skel_to_char * _fk_skel_pose(chain[0])).origin.y
			var y1: float = (_skel_to_char * _fk_skel_pose(chain[1])).origin.y
			var skip_scapula: bool = (chain.size() >= 4) and ((y0 - y1) < 0.14 * _hip_height_m)
			var b_up: int = chain[1] if skip_scapula else chain[0]
			var b_mid: int = chain[2] if skip_scapula else chain[1]
			var b_paw: int = chain[chain.size() - 1]
			_limb_chains[pref] = {
				"root": chain[0],
				"upper": b_up,
				"mid": b_mid,
				"paw": b_paw,
				"is_front": pref.begins_with("0_"),
				"side_s": 1.0 if pref.ends_with("Left") else -1.0,
			}

	if anim_player != null:
		for an: String in anim_player.get_animation_list():
			var low: String = an.to_lower()
			if low.begins_with("idle"):
				_anim_names["idle"] = an
			elif low.begins_with("walk"):
				_anim_names["walk"] = an
			elif low.begins_with("run"):
				_anim_names["run"] = an


func _cache_quad_ground_hull(cache_key: String) -> void:
	_qhull_b0.clear(); _qhull_b1.clear(); _qhull_b2.clear(); _qhull_b3.clear()
	_qhull_w0.clear(); _qhull_w1.clear(); _qhull_w2.clear(); _qhull_w3.clear()
	_qhull_p0.clear(); _qhull_p1.clear(); _qhull_p2.clear(); _qhull_p3.clear()
	_qhull_unique_bones.clear()
	if skeleton == null or lod_meshes.is_empty():
		return

	if _quad_hull_cache.has(cache_key):
		var c: Dictionary = _quad_hull_cache[cache_key] as Dictionary
		_qhull_b0 = (c["b0"] as PackedInt32Array).duplicate()
		_qhull_b1 = (c["b1"] as PackedInt32Array).duplicate()
		_qhull_b2 = (c["b2"] as PackedInt32Array).duplicate()
		_qhull_b3 = (c["b3"] as PackedInt32Array).duplicate()
		_qhull_w0 = (c["w0"] as PackedFloat32Array).duplicate()
		_qhull_w1 = (c["w1"] as PackedFloat32Array).duplicate()
		_qhull_w2 = (c["w2"] as PackedFloat32Array).duplicate()
		_qhull_w3 = (c["w3"] as PackedFloat32Array).duplicate()
		_qhull_p0 = (c["p0"] as PackedVector3Array).duplicate()
		_qhull_p1 = (c["p1"] as PackedVector3Array).duplicate()
		_qhull_p2 = (c["p2"] as PackedVector3Array).duplicate()
		_qhull_p3 = (c["p3"] as PackedVector3Array).duplicate()
		_qhull_unique_bones = (c["ub"] as PackedInt32Array).duplicate()
		return

	skeleton.reset_bone_poses()
	var bcount: int = skeleton.get_bone_count()
	var rest_fk: Array[Transform3D] = []
	rest_fk.resize(bcount)
	for bi: int in range(bcount):
		rest_fk[bi] = _skel_to_char * _fk_skel_pose(bi)

	# Also sample side-rolled `down` pose so flank/ribcage/shoulder vertices are included in ground clamp!
	if not _is_turtle and _root_bone_idx >= 0:
		_rot_bone_by_idx_char_axis(_root_bone_idx, Vector3.FORWARD, 1.18)
	var down_fk: Array[Transform3D] = []
	down_fk.resize(bcount)
	for bi_d: int in range(bcount):
		down_fk[bi_d] = _skel_to_char * _fk_skel_pose(bi_d)
	skeleton.reset_bone_poses()

	var used_bones: Dictionary = {}
	for lmi: MeshInstance3D in lod_meshes:
		if lmi == null or lmi.mesh == null or lmi.skin == null or lmi.mesh.get_surface_count() == 0:
			continue
		var sk: Skin = lmi.skin
		var bind_cnt: int = sk.get_bind_count()
		if bind_cnt <= 0:
			continue
		var bind_to_skel: PackedInt32Array = PackedInt32Array()
		bind_to_skel.resize(bind_cnt)
		var bind_poses: Array[Transform3D] = []
		bind_poses.resize(bind_cnt)
		for b_i: int in range(bind_cnt):
			var sb: int = sk.get_bind_bone(b_i)
			if sb < 0:
				sb = _bidx(sk.get_bind_name(b_i))
			bind_to_skel[b_i] = sb
			bind_poses[b_i] = sk.get_bind_pose(b_i)

		var arrs: Array = lmi.mesh.surface_get_arrays(0)
		if arrs.size() <= Mesh.ARRAY_WEIGHTS:
			continue
		var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrs[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrs[Mesh.ARRAY_WEIGHTS]
		var vcnt: int = verts.size()
		if vcnt == 0 or bones.size() < vcnt * 4 or weights.size() < vcnt * 4:
			continue

		var sector_min_y: Dictionary = {}
		var sector_min_idx: Dictionary = {}
		var down_min_y: Dictionary = {}
		var down_min_idx: Dictionary = {}

		for vi: int in range(vcnt):
			var rv: Vector3 = verts[vi]
			var cpos: Vector3 = Vector3.ZERO
			var dpos: Vector3 = Vector3.ZERO
			var ws: float = 0.0
			for k: int in range(4):
				var wk: float = weights[vi * 4 + k]
				if wk > 0.0001:
					var bk: int = bones[vi * 4 + k]
					if bk >= 0 and bk < bind_cnt:
						var sb_k: int = bind_to_skel[bk]
						if sb_k >= 0 and sb_k < bcount:
							var bp_v: Vector3 = bind_poses[bk] * rv
							cpos += (rest_fk[sb_k] * bp_v) * wk
							dpos += (down_fk[sb_k] * bp_v) * wk
							ws += wk
			if ws <= 0.001:
				continue
			cpos /= ws
			dpos /= ws

			var gx: int = clampi(int(floor((cpos.x / maxf(0.25, _hip_height_m) + 1.5) * 3.0)), 0, 8)
			var gz: int = clampi(int(floor((cpos.z / maxf(0.25, _hip_height_m) + 1.5) * 4.0)), 0, 11)
			var skey: int = gx * 16 + gz
			if not sector_min_y.has(skey) or cpos.y < float(sector_min_y[skey]):
				sector_min_y[skey] = cpos.y
				sector_min_idx[skey] = vi

			var dkey: int = clampi(int(floor((dpos.z / maxf(0.25, _hip_height_m) + 1.5) * 5.0)), 0, 14)
			if not down_min_y.has(dkey) or dpos.y < float(down_min_y[dkey]):
				down_min_y[dkey] = dpos.y
				down_min_idx[dkey] = vi

		var chosen: Dictionary = {}
		for vi_s: Variant in sector_min_idx.values():
			chosen[int(vi_s)] = true
		for vi_d: Variant in down_min_idx.values():
			chosen[int(vi_d)] = true

		for sel_v: Variant in chosen.keys():
			var svi: int = int(sel_v)
			var rv2: Vector3 = verts[svi]
			var sb_a: Array[int] = [0, 0, 0, 0]
			var w_a: Array[float] = [0.0, 0.0, 0.0, 0.0]
			var p_a: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
			var ws2: float = 0.0
			for k2: int in range(4):
				var wk2: float = weights[svi * 4 + k2]
				var bk2: int = bones[svi * 4 + k2]
				if wk2 > 0.0001 and bk2 >= 0 and bk2 < bind_cnt:
					var sb2: int = bind_to_skel[bk2]
					if sb2 >= 0 and sb2 < bcount:
						sb_a[k2] = sb2
						w_a[k2] = wk2
						p_a[k2] = bind_poses[bk2] * rv2
						used_bones[sb2] = true
						ws2 += wk2
			if ws2 > 0.01:
				var inv_w: float = 1.0 / ws2
				_qhull_b0.append(sb_a[0]); _qhull_b1.append(sb_a[1]); _qhull_b2.append(sb_a[2]); _qhull_b3.append(sb_a[3])
				_qhull_w0.append(w_a[0] * inv_w); _qhull_w1.append(w_a[1] * inv_w); _qhull_w2.append(w_a[2] * inv_w); _qhull_w3.append(w_a[3] * inv_w)
				_qhull_p0.append(p_a[0]); _qhull_p1.append(p_a[1]); _qhull_p2.append(p_a[2]); _qhull_p3.append(p_a[3])

	for ub_v: Variant in used_bones.keys():
		_qhull_unique_bones.append(int(ub_v))

	_quad_hull_cache[cache_key] = {
		"b0": _qhull_b0.duplicate(), "b1": _qhull_b1.duplicate(), "b2": _qhull_b2.duplicate(), "b3": _qhull_b3.duplicate(),
		"w0": _qhull_w0.duplicate(), "w1": _qhull_w1.duplicate(), "w2": _qhull_w2.duplicate(), "w3": _qhull_w3.duplicate(),
		"p0": _qhull_p0.duplicate(), "p1": _qhull_p1.duplicate(), "p2": _qhull_p2.duplicate(), "p3": _qhull_p3.duplicate(),
		"ub": _qhull_unique_bones.duplicate(),
	}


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
	outline_mat.set_shader_parameter("painted_screen_px", 1.42 if _is_boss else 1.28)
	outline_mat.set_shader_parameter("mesh_to_meter", _mesh_to_meter)
	outline_mat.set_shader_parameter("is_humanoid_face_mask", false)

	character_mat = ShaderMaterial.new()
	character_mat.shader = _char_shader
	character_mat.set_shader_parameter("mesh_to_meter", _mesh_to_meter)
	character_mat.set_shader_parameter("has_open_eyesocket", false)
	character_mat.set_shader_parameter("is_humanoid_mask", false)
	character_mat.set_shader_parameter("ink_celadon_grade", float(prof["celadon_grade"]))
	character_mat.set_shader_parameter("hair_sheen_strength", 0.12)
	character_mat.set_shader_parameter("hit_flash_tint", hit_flash_tint)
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
	_chest_bone_idx = b_sp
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
	_head_bone_idx = b_hd
	if b_hd >= 0:
		head_attach = BoneAttachment3D.new()
		head_attach.bone_name = skeleton.get_bone_name(b_hd)
		skeleton.add_child(head_attach)
		weapon_tip_marker = Marker3D.new()
		head_attach.add_child(weapon_tip_marker)


func _sync_bone_attachments_immediate() -> void:
	if skeleton == null:
		return
	if chest_attach != null and is_instance_valid(chest_attach) and _chest_bone_idx >= 0:
		chest_attach.transform = _fk_skel_pose(_chest_bone_idx)
	if head_attach != null and is_instance_valid(head_attach) and _head_bone_idx >= 0:
		head_attach.transform = _fk_skel_pose(_head_bone_idx)


func _fk_skel_pose(bi: int) -> Transform3D:
	if bi < 0 or skeleton == null:
		return Transform3D.IDENTITY
	var xf: Transform3D = skeleton.get_bone_pose(bi)
	var p: int = skeleton.get_bone_parent(bi)
	while p >= 0:
		xf = skeleton.get_bone_pose(p) * xf
		p = skeleton.get_bone_parent(p)
	return xf


func _offset_bone_char_m(bi: int, delta_char_m: Vector3) -> void:
	if bi < 0 or skeleton == null or delta_char_m.length_squared() < 0.0000001:
		return
	var p_bi: int = skeleton.get_bone_parent(bi)
	var parent_to_char: Transform3D = (_skel_to_char * _fk_skel_pose(p_bi)) if p_bi >= 0 else _skel_to_char
	var delta_local: Vector3 = parent_to_char.basis.inverse() * delta_char_m
	skeleton.set_bone_pose_position(bi, skeleton.get_bone_pose_position(bi) + delta_local)


func _is_bone_descendant_of(child_bi: int, ancestor_bi: int) -> bool:
	if child_bi < 0 or ancestor_bi < 0 or child_bi == ancestor_bi:
		return false
	var cur: int = skeleton.get_bone_parent(child_bi)
	while cur >= 0:
		if cur == ancestor_bi:
			return true
		cur = skeleton.get_bone_parent(cur)
	return false


func _char_pos(bi: int) -> Vector3:
	return (_skel_to_char * _fk_skel_pose(bi)).origin


func _char_basis_ortho(bi: int) -> Basis:
	return (_skel_to_char.basis * _fk_skel_pose(bi).basis).orthonormalized()


func _rot_bone_by_idx_char_axis(bi: int, axis_char: Vector3, angle_rad: float) -> void:
	if bi < 0 or absf(angle_rad) < 0.0001:
		return
	var cur_char_b: Basis = _char_basis_ortho(bi)
	var new_char_b: Basis = (Basis(axis_char.normalized(), angle_rad) * cur_char_b).orthonormalized()
	var p_bi: int = skeleton.get_bone_parent(bi)
	var parent_char_b: Basis = _char_basis_ortho(p_bi) if p_bi >= 0 else _skel_to_char.basis.orthonormalized()
	skeleton.set_bone_pose_rotation(bi, (parent_char_b.inverse() * new_char_b).get_rotation_quaternion())


func _rot_bone_char_axis(short_name: String, axis_char: Vector3, angle_rad: float) -> void:
	_rot_bone_by_idx_char_axis(_bidx(short_name), axis_char, angle_rad)


func _aim_bone_to_child_char(bi: int, child_bi: int, tgt_dir_char: Vector3) -> void:
	if bi < 0 or child_bi < 0 or tgt_dir_char.length_squared() < 1e-8:
		return
	var cur_d: Vector3 = (_char_pos(child_bi) - _char_pos(bi)).normalized()
	if cur_d.length_squared() < 0.25:
		return
	var q_d: Quaternion = Quaternion(cur_d, tgt_dir_char.normalized())
	var p_bi: int = skeleton.get_bone_parent(bi)
	var parent_b: Basis = _char_basis_ortho(p_bi) if p_bi >= 0 else _skel_to_char.basis.orthonormalized()
	var new_b: Basis = (Basis(q_d) * _char_basis_ortho(bi)).orthonormalized()
	skeleton.set_bone_pose_rotation(bi, (parent_b.inverse() * new_b).get_rotation_quaternion())


func _capture_idle_paw_anchors() -> Dictionary:
	var out: Dictionary = {}
	for pref: String in _limb_chains.keys():
		var cd: Dictionary = _limb_chains[pref] as Dictionary
		var b_up: int = int(cd["upper"])
		var b_mid: int = int(cd["mid"])
		var b_paw: int = int(cd["paw"])
		var p_u: Vector3 = _char_pos(b_up)
		var p_m: Vector3 = _char_pos(b_mid)
		var p_p: Vector3 = _char_pos(b_paw)
		var bend_v: Vector3 = p_m - (p_u + p_p) * 0.5
		var is_front: bool = bool(cd["is_front"])
		var side_s: float = float(cd["side_s"])
		var pole_c: Vector3 = bend_v.normalized() if bend_v.length() > 0.015 * _hip_height_m else Vector3(side_s * 0.15, 0.0, -0.85 if is_front else 0.85).normalized()
		out[pref] = {
			"pos": p_p,
			"paw_b": _char_basis_ortho(b_paw),
			"pole": pole_c,
		}
	return out


func _solve_quad_limb_ik(pref: String, target_paw: Vector3, pole_dir: Vector3, paw_b: Basis, has_paw_b: bool, weight: float = 1.0) -> void:
	if weight <= 0.001 or not _limb_chains.has(pref):
		return
	var cd: Dictionary = _limb_chains[pref] as Dictionary
	var b_up: int = int(cd["upper"])
	var b_mid: int = int(cd["mid"])
	var b_paw: int = int(cd["paw"])
	var q_up0: Quaternion = skeleton.get_bone_pose_rotation(b_up)
	var q_mid0: Quaternion = skeleton.get_bone_pose_rotation(b_mid)
	var q_paw0: Quaternion = skeleton.get_bone_pose_rotation(b_paw)

	var p0: Vector3 = _char_pos(b_up)
	var p1: Vector3 = _char_pos(b_mid)
	var p2: Vector3 = _char_pos(b_paw)
	var l1: float = p0.distance_to(p1)
	var l2: float = p1.distance_to(p2)
	if l1 < 1e-4 or l2 < 1e-4:
		return
	var to_t: Vector3 = target_paw - p0
	var dist: float = clampf(to_t.length(), absf(l1 - l2) + 0.008, (l1 + l2) - 0.004)
	var dn: Vector3 = to_t.normalized() if to_t.length_squared() > 1e-8 else Vector3.DOWN
	var cos_a: float = clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var po: Vector3 = pole_dir - dn * pole_dir.dot(dn)
	if po.length_squared() < 1e-6:
		po = Vector3.BACK - dn * Vector3.BACK.dot(dn)
		if po.length_squared() < 1e-6:
			po = Vector3.RIGHT - dn * Vector3.RIGHT.dot(dn)
	po = po.normalized()

	var mid_tgt: Vector3 = p0 + dn * (l1 * cos_a) + po * (l1 * sin_a)
	_aim_bone_to_child_char(b_up, b_mid, mid_tgt - p0)
	_aim_bone_to_child_char(b_mid, b_paw, (p0 + dn * dist) - _char_pos(b_mid))
	if has_paw_b:
		var p_paw_par: int = skeleton.get_bone_parent(b_paw)
		var par_b: Basis = _char_basis_ortho(p_paw_par) if p_paw_par >= 0 else _skel_to_char.basis.orthonormalized()
		skeleton.set_bone_pose_rotation(b_paw, (par_b.inverse() * paw_b).orthonormalized().get_rotation_quaternion())

	if weight < 0.999:
		skeleton.set_bone_pose_rotation(b_up, q_up0.slerp(skeleton.get_bone_pose_rotation(b_up), weight).normalized())
		skeleton.set_bone_pose_rotation(b_mid, q_mid0.slerp(skeleton.get_bone_pose_rotation(b_mid), weight).normalized())
		skeleton.set_bone_pose_rotation(b_paw, q_paw0.slerp(skeleton.get_bone_pose_rotation(b_paw), weight).normalized())


func _pin_grounded_paws(idle_paws: Dictionary, skip_pref: String = "", weight: float = 1.0, paw_offset_char: Vector3 = Vector3.ZERO) -> void:
	if weight <= 0.001:
		return
	for pref: String in _limb_chains.keys():
		if pref == skip_pref or not idle_paws.has(pref):
			continue
		var anc: Dictionary = idle_paws[pref] as Dictionary
		_solve_quad_limb_ik(
			pref,
			(anc["pos"] as Vector3) + paw_offset_char,
			anc["pole"] as Vector3,
			anc["paw_b"] as Basis,
			true,
			weight
		)


func _rot_bone_preserving_limbs(short_name: String, axis_char: Vector3, angle_rad: float, free_limb: String = "") -> void:
	var bi: int = _bidx(short_name)
	if bi < 0 or absf(angle_rad) < 0.0001:
		return
	var saved_limbs: Array[Dictionary] = []
	for lm_name: String in ["0_Left_Limb_0", "0_Right_Limb_0", "1_Left_Limb_0", "1_Right_Limb_0"]:
		if lm_name == free_limb:
			continue
		var lbi: int = _bidx(lm_name)
		if lbi >= 0 and _is_bone_descendant_of(lbi, bi):
			var lb_char: Basis = _char_basis_ortho(lbi)
			saved_limbs.append({"bi": lbi, "char_b": lb_char})

	_rot_bone_by_idx_char_axis(bi, axis_char, angle_rad)

	for entry: Dictionary in saved_limbs:
		var lbi2: int = int(entry["bi"])
		var target_char_b: Basis = entry["char_b"] as Basis
		var lp_bi: int = skeleton.get_bone_parent(lbi2)
		var lp_char_b: Basis = _char_basis_ortho(lp_bi) if lp_bi >= 0 else _skel_to_char.basis.orthonormalized()
		skeleton.set_bone_pose_rotation(lbi2, (lp_char_b.inverse() * target_char_b).get_rotation_quaternion())


func _front_limbs_under_head0() -> bool:
	var b_h0: int = _bidx("Head_0")
	if b_h0 < 0:
		return false
	return _is_bone_descendant_of(_bidx("0_Left_Limb_0"), b_h0) or _is_bone_descendant_of(_bidx("0_Right_Limb_0"), b_h0)


static func _ease_in_cubic(x: float) -> float:
	var c: float = clampf(x, 0.0, 1.0)
	return c * c * c


static func _ease_out_cubic(x: float) -> float:
	var c: float = 1.0 - clampf(x, 0.0, 1.0)
	return 1.0 - c * c * c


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
		_sync_bone_attachments_immediate()
		_sync_uniforms_and_lod(hit_flash_val, alpha_val, occluded_val)
		return

	if combat_delta > 0.0 and _shudder_t >= 0.0:
		_shudder_t += combat_delta
		if _shudder_t >= _shudder_dur:
			_shudder_t = -1.0

	skeleton.reset_bone_poses()
	_last_root_lift_ratio = 0.0

	# AB-17 / R1.1: wolf_pounce & windups NEVER run a run-loop under crouch/leap!
	var base_clip_key: String = "idle"
	var speed_mult: float = 1.0
	if anim_state == "walk":
		base_clip_key = "walk"
	elif anim_state == "run" or anim_state == "dash":
		base_clip_key = "run"
		if anim_state == "dash":
			speed_mult = 1.45
	_last_base_clip_key = base_clip_key

	var clip_name: String = str(_anim_names.get(base_clip_key, "idle"))
	if anim_player != null and anim_player.has_animation(clip_name):
		var anim: Animation = anim_player.get_animation(clip_name)
		if anim != null and anim.length > 0.001:
			var st: float = fposmod(maxf(0.0, anim_clock * speed_mult), anim.length)
			if anim_player.current_animation != clip_name:
				anim_player.play(clip_name)
			anim_player.seek(st, true)
			anim_player.advance(0.0)

	var quad_combat_on: bool = false
	if is_inside_tree() and get_tree() != null and get_tree().root != null:
		var q_nh: Node = get_tree().root.get_node_or_null("NotifyHub")
		if q_nh != null:
			quad_combat_on = bool(q_nh.get("combat_active"))
	var idle_paws: Dictionary = {}
	if base_clip_key == "idle" and (anim_state != "idle" or (quad_combat_on and not _is_turtle)):
		idle_paws = _capture_idle_paw_anchors()

	# Determine true neck/skull bone so rotating head NEVER swings front legs when front limbs are children of Head_0!
	var head_free_bone: String = "Head_1" if (_front_limbs_under_head0() and _bidx("Head_1") >= 0) else "Head_0"
	var head_tip_bone: String = "Head_2" if (head_free_bone == "Head_1" and _bidx("Head_2") >= 0) else "Head_1"
	var airborne_w: float = 0.0

	# Layer SSOT-timed Wuxia beast combat kinematics in Character Space (+Z forward, +Y up, +X left)
	if anim_state == "attack_1" or anim_state == "attack_2" or anim_state == "slash":
		var timing_st: String = "attack_2" if anim_state == "attack_2" else "attack_1"
		var dur: float = maxf(0.20, AnimClipTiming.get_visual_duration(actor_key, timing_st, combo_idx))
		var cu: float = clampf(AnimClipTiming.get_contact_u(actor_key, timing_st, combo_idx), 0.15, 0.72)
		var u: float = clampf(maxf(0.0, anim_clock) / dur, 0.0, 1.0)
		var wind_end: float = cu * 0.56
		var coil: float = 0.0
		var strike: float = 0.0
		if u < wind_end:
			coil = _ease_out_cubic(u / maxf(0.05, wind_end))
		elif u < cu:
			var su: float = (u - wind_end) / maxf(0.05, cu - wind_end)
			coil = 1.0 - su
			strike = _ease_in_cubic(su)
		elif u < cu + 0.14:
			var ou: float = (u - cu) / 0.14
			strike = 1.0 + 0.12 * sin(ou * PI)
		else:
			var ru: float = clampf((u - (cu + 0.14)) / maxf(0.08, 1.0 - (cu + 0.14)), 0.0, 1.0)
			strike = 1.0 - _ease_out_cubic(ru)

		var swipe_pref: String = "0_Right" if (combo_idx % 2 == 1 and anim_state != "attack_2") else "0_Left"
		var swipe_bone: String = swipe_pref + "_Limb_0"
		if _is_turtle:
			# Purposeful shell-hunker + forward plastron ram surge for Spirit Turtle
			_offset_bone_char_m(_root_bone_idx, Vector3(0.0, (-0.11 * coil + 0.04 * strike) * _hip_height_m, (strike * 0.24 - coil * 0.10) * _hip_height_m))
			_rot_bone_preserving_limbs("Spine_0", Vector3.RIGHT, 0.16 * strike - 0.10 * coil)
			_rot_bone_preserving_limbs("Spine_1", Vector3.RIGHT, 0.14 * strike - 0.08 * coil)
			_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, 0.28 * coil - 0.24 * strike)
			_rot_bone_char_axis(head_tip_bone, Vector3.RIGHT, 0.22 * strike)
			_rot_bone_char_axis("Tail_0", Vector3.UP, (strike - coil) * 0.28)
			_pin_grounded_paws(idle_paws, "", 0.85, Vector3(0.0, 0.0, strike * 0.10 * _hip_height_m))
		else:
			_offset_bone_char_m(_root_bone_idx, Vector3(0.0, -0.04 * strike * _hip_height_m, (strike * 0.12 - coil * 0.06) * _hip_height_m))
			_rot_bone_preserving_limbs("Spine_0", Vector3.RIGHT, strike * 0.10 - coil * 0.08, swipe_bone)
			_rot_bone_preserving_limbs("Spine_1", Vector3.RIGHT, strike * 0.10 - coil * 0.07, swipe_bone)
			_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, -strike * 0.16 + coil * 0.12, swipe_bone)
			_rot_bone_char_axis(head_tip_bone, Vector3.RIGHT, strike * 0.28)
			_rot_bone_char_axis("Tail_0", Vector3.UP, (strike - coil) * 0.36)
			# Keep 3 stance paws firmly planted on Y=0 while active foreleg raises & slashes forward!
			_pin_grounded_paws(idle_paws, swipe_pref)
			if idle_paws.has(swipe_pref) and _limb_chains.has(swipe_pref):
				var sw_anc: Dictionary = idle_paws[swipe_pref] as Dictionary
				var sw_cd: Dictionary = _limb_chains[swipe_pref] as Dictionary
				var sw_side: float = float(sw_cd["side_s"])
				var sw_base: Vector3 = sw_anc["pos"] as Vector3
				var lift_y: float = (0.28 * coil + 0.18 * strike) * _hip_height_m
				var reach_z: float = (0.08 * coil + 0.34 * strike) * _hip_height_m
				var sweep_x: float = (0.07 * coil - 0.14 * strike) * sw_side * _hip_height_m
				var sw_tgt: Vector3 = sw_base + Vector3(sweep_x, maxf(0.02, lift_y), reach_z)
				_solve_quad_limb_ik(swipe_pref, sw_tgt, sw_anc["pole"] as Vector3, Basis.IDENTITY, false, clampf(coil + strike, 0.0, 1.0))
	elif anim_state == "idle_combat" or (anim_state == "idle" and quad_combat_on and not _is_turtle):
		var breath_c: float = sin(anim_clock * 3.4)
		_offset_bone_char_m(_root_bone_idx, Vector3(0.0, (-0.065 + 0.014 * breath_c) * _hip_height_m, 0.02 * _hip_height_m))
		_rot_bone_preserving_limbs("Spine_0", Vector3.RIGHT, 0.05 + 0.02 * breath_c)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, 0.10 - 0.03 * breath_c)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.UP, sin(anim_clock * 1.9) * 0.06)
		_rot_bone_char_axis("Tail_0", Vector3.UP, sin(anim_clock * 3.8) * 0.18)
		if not idle_paws.is_empty():
			_pin_grounded_paws(idle_paws)
	elif anim_state == "wolf_pounce_windup":
		# NEW #11 (AB-17 ③ / G-C11): Deep 4-paw planted predatory crouch, head lowered aimed forward at prey, tail stretched taut
		var tense: float = sin(anim_clock * 6.5) * 0.020
		_offset_bone_char_m(_root_bone_idx, Vector3(0.0, (-0.14 + tense * 0.35) * _hip_height_m, -0.08 * _hip_height_m))
		_last_root_lift_ratio = -0.14 + tense * 0.35
		_rot_bone_preserving_limbs("Spine_0", Vector3.RIGHT, 0.10 + tense * 0.5)
		_rot_bone_preserving_limbs("Spine_1", Vector3.RIGHT, 0.08 - tense * 0.3)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, 0.22)
		_rot_bone_char_axis(head_tip_bone, Vector3.RIGHT, -0.10)
		_rot_bone_char_axis("Tail_0", Vector3.RIGHT, 0.26)
		_rot_bone_char_axis("Tail_0", Vector3.UP, sin(anim_clock * 14.0) * 0.04)
		_pin_grounded_paws(idle_paws)
	elif anim_state == "wolf_roar_windup" or anim_state == "cast_loop":
		# NEW #12 (AB-17 ③ / G-C11): Proud 4-paw planted stance, chest arched, head lifted roaring skyward, tail wide sweeping
		var heave: float = sin(anim_clock * 5.2) * 0.05
		_offset_bone_char_m(_root_bone_idx, Vector3(0.0, (0.04 + heave * 0.25) * _hip_height_m, 0.0))
		_last_root_lift_ratio = 0.04 + heave * 0.25
		_rot_bone_preserving_limbs("Spine_0", Vector3.RIGHT, -0.11 + heave * 0.3)
		_rot_bone_preserving_limbs("Spine_1", Vector3.RIGHT, -0.09 + heave * 0.4)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, -0.62 - heave * 0.35)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.UP, sin(anim_clock * 4.4) * 0.18)
		_rot_bone_char_axis(head_tip_bone, Vector3.RIGHT, -0.32)
		_rot_bone_char_axis("Tail_0", Vector3.RIGHT, -0.44)
		_rot_bone_char_axis("Tail_0", Vector3.UP, sin(anim_clock * 5.6) * 0.46)
		_pin_grounded_paws(idle_paws)
	elif anim_state == "wolf_pounce":
		# REWORK #4 (AB-17 ③ / G-C11): Zero run-loop! Planted spring coil -> airborne leap >= 0.42 * hip_h peaking at contact_u=0.36 -> hindleg kick -> planted landing absorb
		var dur_p: float = maxf(0.30, AnimClipTiming.get_visual_duration(actor_key, "wolf_pounce"))
		var cu_p: float = clampf(AnimClipTiming.get_contact_u(actor_key, "wolf_pounce"), 0.24, 0.52)
		var up: float = clampf(maxf(0.0, anim_clock) / dur_p, 0.0, 1.0)
		var coil_end: float = cu_p * 0.36
		var peak_u: float = cu_p * 0.88
		var land_u: float = minf(0.76, cu_p + 0.22)

		var crouch_w: float = 0.0
		var leap_w: float = 0.0
		var strike_w: float = 0.0
		var land_dip: float = 0.0
		if up < coil_end:
			crouch_w = _ease_out_cubic(up / maxf(0.04, coil_end))
		elif up < peak_u:
			var lu: float = (up - coil_end) / maxf(0.04, peak_u - coil_end)
			crouch_w = maxf(0.0, 1.0 - lu * 2.2)
			leap_w = _ease_out_cubic(lu)
			strike_w = _ease_in_cubic(lu)
		elif up < land_u:
			var du: float = (up - peak_u) / maxf(0.04, land_u - peak_u)
			leap_w = 1.0 - _ease_in_cubic(du)
			strike_w = 1.0 - du * 0.35
		else:
			var ru: float = (up - land_u) / maxf(0.06, 1.0 - land_u)
			land_dip = sin(clampf(ru / 0.45, 0.0, 1.0) * PI)
			strike_w = 0.65 * (1.0 - _ease_out_cubic(ru))

		airborne_w = leap_w
		var lift_ratio: float = -0.14 * crouch_w + 0.44 * leap_w - 0.10 * land_dip
		var fwd_ratio: float = -0.07 * crouch_w + 0.26 * leap_w + 0.10 * strike_w * (1.0 - leap_w)
		_last_root_lift_ratio = lift_ratio
		_offset_bone_char_m(_root_bone_idx, Vector3(0.0, lift_ratio * _hip_height_m, fwd_ratio * _hip_height_m))

		_rot_bone_preserving_limbs("Spine_0", Vector3.RIGHT, 0.10 * crouch_w - 0.18 * leap_w + 0.12 * strike_w + 0.08 * land_dip)
		_rot_bone_preserving_limbs("Spine_1", Vector3.RIGHT, 0.08 * crouch_w - 0.14 * leap_w + 0.12 * strike_w)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, 0.18 * crouch_w - 0.20 * leap_w + 0.22 * strike_w)
		_rot_bone_char_axis(head_tip_bone, Vector3.RIGHT, 0.24 * strike_w)
		_rot_bone_char_axis("Tail_0", Vector3.RIGHT, 0.22 * crouch_w - 0.44 * leap_w)

		# Airborne foreleg reach & hindleg kick on resolved upper/mid bones (works cleanly even with horizontal scapulae!)
		for pref_p: String in ["0_Left", "0_Right"]:
			if _limb_chains.has(pref_p):
				var fcd: Dictionary = _limb_chains[pref_p] as Dictionary
				_rot_bone_by_idx_char_axis(int(fcd["upper"]), Vector3.RIGHT, -0.88 * leap_w - 0.18 * strike_w)
				_rot_bone_by_idx_char_axis(int(fcd["mid"]), Vector3.RIGHT, 0.42 * leap_w + 0.34 * strike_w)
		for pref_h: String in ["1_Left", "1_Right"]:
			if _limb_chains.has(pref_h):
				var hcd: Dictionary = _limb_chains[pref_h] as Dictionary
				_rot_bone_by_idx_char_axis(int(hcd["upper"]), Vector3.RIGHT, 0.64 * leap_w)
				_rot_bone_by_idx_char_axis(int(hcd["mid"]), Vector3.RIGHT, -0.38 * leap_w)

		var pin_w: float = clampf(1.0 - leap_w * 2.2, 0.0, 1.0)
		if pin_w > 0.001:
			var land_fwd: Vector3 = Vector3(0.0, 0.0, fwd_ratio * 0.55 * _hip_height_m) if up >= peak_u else Vector3.ZERO
			_pin_grounded_paws(idle_paws, "", pin_w, land_fwd)
	elif anim_state == "wolf_roar" or anim_state == "cast_release":
		var dur_r: float = maxf(0.30, AnimClipTiming.get_visual_duration(actor_key, "wolf_roar"))
		var cu_r: float = clampf(AnimClipTiming.get_contact_u(actor_key, "wolf_roar"), 0.18, 0.52)
		var ur: float = clampf(maxf(0.0, anim_clock) / dur_r, 0.0, 1.0)
		var inhale_end: float = cu_r * 0.58
		var inhale_w: float = 0.0
		var blast_w: float = 0.0
		if ur < inhale_end:
			inhale_w = _ease_out_cubic(ur / maxf(0.04, inhale_end))
		elif ur < cu_r:
			var bu: float = (ur - inhale_end) / maxf(0.04, cu_r - inhale_end)
			inhale_w = 1.0 - bu
			blast_w = _ease_in_cubic(bu)
		elif ur < cu_r + 0.26:
			blast_w = 1.0 + 0.10 * sin(((ur - cu_r) / 0.26) * PI)
		else:
			blast_w = 1.0 - _ease_out_cubic((ur - (cu_r + 0.26)) / maxf(0.08, 1.0 - (cu_r + 0.26)))

		var tremor: float = sin(anim_clock * 24.0) * 0.16 * clampf(blast_w, 0.0, 1.0)
		_offset_bone_char_m(_root_bone_idx, Vector3(0.0, (0.04 * inhale_w - 0.04 * blast_w) * _hip_height_m, 0.07 * blast_w * _hip_height_m))
		_rot_bone_preserving_limbs("Spine_0", Vector3.RIGHT, -0.12 * inhale_w + 0.09 * blast_w)
		_rot_bone_preserving_limbs("Spine_1", Vector3.RIGHT, -0.10 * inhale_w + 0.10 * blast_w)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, -0.58 * inhale_w - 0.14 * blast_w)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.UP, tremor)
		_rot_bone_char_axis(head_tip_bone, Vector3.RIGHT, -0.32 * inhale_w + 0.18 * blast_w)
		_rot_bone_char_axis("Tail_0", Vector3.RIGHT, -0.44 * inhale_w + 0.14 * blast_w)
		_rot_bone_char_axis("Tail_0", Vector3.UP, sin(anim_clock * 9.5) * 0.42 * maxf(inhale_w, blast_w))
		_pin_grounded_paws(idle_paws)
	elif anim_state == "fox_flare":
		var dur_f: float = maxf(0.25, AnimClipTiming.get_visual_duration(actor_key, "fox_flare"))
		var cu_f: float = clampf(AnimClipTiming.get_contact_u(actor_key, "fox_flare"), 0.18, 0.50)
		var uf: float = clampf(maxf(0.0, anim_clock) / dur_f, 0.0, 1.0)
		var flare: float = _ease_in_cubic(uf / cu_f) if uf < cu_f else (1.0 - _ease_out_cubic((uf - cu_f) / maxf(0.1, 1.0 - cu_f)))
		_rot_bone_preserving_limbs("Spine_0", Vector3.RIGHT, -0.10 * flare)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, -0.34 * flare)
		_rot_bone_char_axis("Tail_0", Vector3.RIGHT, -0.74 * flare)
		_rot_bone_char_axis("Tail_0", Vector3.UP, sin(anim_clock * 16.0) * 0.40)
		_pin_grounded_paws(idle_paws)
	elif anim_state == "turtle_guard":
		var dur_tg: float = maxf(0.32, AnimClipTiming.get_visual_duration(actor_key, "turtle_guard"))
		var cu_tg: float = clampf(AnimClipTiming.get_contact_u(actor_key, "turtle_guard"), 0.18, 0.45)
		var utg: float = clampf(maxf(0.0, anim_clock) / dur_tg, 0.0, 1.0)
		var hunker: float = _ease_out_cubic(utg / cu_tg) if utg < cu_tg else (1.0 if utg < cu_tg + 0.34 else (1.0 - _ease_out_cubic((utg - (cu_tg + 0.34)) / maxf(0.08, 1.0 - (cu_tg + 0.34)))))
		var pulse_t: float = sin(anim_clock * 10.0) * hunker
		_offset_bone_char_m(_root_bone_idx, Vector3(0.0, (-0.16 * hunker + 0.02 * pulse_t) * _hip_height_m, -0.04 * hunker * _hip_height_m))
		_rot_bone_preserving_limbs("Spine_0", Vector3.RIGHT, 0.12 * hunker + 0.03 * pulse_t)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, 0.36 * hunker + 0.05 * pulse_t)
		_rot_bone_char_axis(head_tip_bone, Vector3.RIGHT, 0.22 * hunker)
		_pin_grounded_paws(idle_paws)
	elif anim_state == "stagger":
		var sw: float = sin(anim_clock * 3.8)
		var pant: float = sin(anim_clock * 7.6)
		_offset_bone_char_m(_root_bone_idx, Vector3(0.0, -0.12 * _hip_height_m, 0.0))
		_rot_bone_preserving_limbs("Spine_0", Vector3.FORWARD, 0.10 * sw)
		_rot_bone_preserving_limbs("Spine_1", Vector3.RIGHT, 0.08 + 0.04 * pant)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, 0.28 + 0.08 * pant)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.UP, 0.22 * sw)
		_pin_grounded_paws(idle_paws)
	elif anim_state == "hit" or anim_state == "hit_heavy":
		# Dynamic directional damped recoil + rebound head/spine/tail shudder (G-C5 >= 8 deg) with 4 paws planted!
		var ht: float = maxf(0.0, anim_clock)
		var heavy_m: float = 1.25 if anim_state == "hit_heavy" else 1.0
		var prim: float = sin(clampf(ht / 0.22, 0.0, 1.0) * PI)
		var osc: float = sin(ht * 16.0) * exp(-ht * 2.1)
		var tail_w: float = sin(ht * 13.5 + 0.6) * exp(-ht * 1.6)
		var flinch: float = (0.55 * prim + 0.45 * osc) * heavy_m
		var lat_s: float = clampf(hit_dir_local.x, -1.0, 1.0)
		var fwd_s: float = clampf(-hit_dir_local.z, -1.0, 1.0)
		var pitch_sign: float = -1.0 if fwd_s >= -0.20 else 1.0
		var z_push_sign: float = -1.0 if fwd_s >= -0.20 else 1.0
		_offset_bone_char_m(_root_bone_idx, Vector3(0.0, -0.04 * prim * _hip_height_m, z_push_sign * 0.06 * prim * _hip_height_m))
		_rot_bone_preserving_limbs("Spine_0", Vector3.RIGHT, pitch_sign * (0.11 * flinch + 0.05 * exp(-ht * 2.2)) * maxf(0.50, absf(fwd_s)))
		_rot_bone_preserving_limbs("Spine_1", Vector3.UP, 0.22 * osc + lat_s * 0.20 * prim)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, pitch_sign * 0.34 * flinch)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.UP, 0.32 * osc + lat_s * 0.24 * prim + 0.12 * cos(ht * 11.0) * exp(-ht * 1.8))
		_rot_bone_char_axis(head_tip_bone, Vector3.UP, -0.26 * osc)
		_rot_bone_char_axis("Tail_0", Vector3.UP, 0.42 * tail_w)
		_pin_grounded_paws(idle_paws)
	elif anim_state == "death":
		# Dynamic quadruped defeat flank-collapse over 0.55s (distinct from wounded resting crouch!)
		var du_q: float = clampf(maxf(0.0, anim_clock) / 0.55, 0.0, 1.0)
		var fall_w: float = du_q * du_q * (3.0 - 2.0 * du_q)
		var drop_y: float = (-0.52 * fall_w if not _is_turtle else -0.26 * fall_w) * _hip_height_m
		_offset_bone_char_m(_root_bone_idx, Vector3(0.0, drop_y, -0.10 * fall_w * _hip_height_m))
		if not _is_turtle:
			_rot_bone_by_idx_char_axis(_root_bone_idx, Vector3.FORWARD, -1.32 * fall_w)
			_rot_bone_by_idx_char_axis(_root_bone_idx, Vector3.RIGHT, 0.14 * fall_w)
			_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, 0.44 * fall_w)
			_rot_bone_char_axis(head_tip_bone, Vector3.RIGHT, 0.22 * fall_w)
			_rot_bone_char_axis("Tail_0", Vector3.RIGHT, 0.58 * fall_w)
			for pref_q: String in _limb_chains.keys():
				var qcd: Dictionary = _limb_chains[pref_q] as Dictionary
				_rot_bone_by_idx_char_axis(int(qcd["upper"]), Vector3.RIGHT, (-0.36 if pref_q.begins_with("0_") else 0.34) * fall_w)
				_rot_bone_by_idx_char_axis(int(qcd["mid"]), Vector3.RIGHT, 0.24 * fall_w)
		else:
			_rot_bone_char_axis(head_free_bone, Vector3.RIGHT, 0.32 * fall_w)
	elif anim_state == "down":
		if _is_turtle:
			_offset_bone_char_m(_root_bone_idx, Vector3(0.0, -0.22 * _hip_height_m, 0.0))
			_rot_bone_char_axis(head_free_bone, Vector3.RIGHT, 0.24)
			for pref_t: String in _limb_chains.keys():
				var tcd: Dictionary = _limb_chains[pref_t] as Dictionary
				_rot_bone_by_idx_char_axis(int(tcd["upper"]), Vector3.FORWARD, float(tcd["side_s"]) * 0.42)
		else:
			# Anatomical prone wounded crouch (趴伏重伤蜷卧): lower belly/sternum onto ground, gentle flank lean, 4 paws tucked on ground via 2-bone IK!
			_offset_bone_char_m(_root_bone_idx, Vector3(0.0, -0.44 * _hip_height_m, 0.0))
			_rot_bone_by_idx_char_axis(_root_bone_idx, Vector3.FORWARD, -0.18)
			_rot_bone_preserving_limbs("Spine_0", Vector3.RIGHT, 0.08)
			_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, 0.34)
			_rot_bone_preserving_limbs(head_free_bone, Vector3.UP, 0.22)
			_rot_bone_char_axis(head_tip_bone, Vector3.RIGHT, 0.14)
			_rot_bone_char_axis("Tail_0", Vector3.RIGHT, 0.52 if actor_key.contains("fox") else 0.24)
			var down_paws: Dictionary = {}
			for pref_d: String in idle_paws.keys():
				var anc_d: Dictionary = (idle_paws[pref_d] as Dictionary).duplicate()
				var ip: Vector3 = anc_d["pos"] as Vector3
				var is_f: bool = pref_d.begins_with("0_")
				anc_d["pos"] = Vector3(ip.x * 1.12, ip.y, ip.z + (0.12 if is_f else -0.06) * _hip_height_m)
				down_paws[pref_d] = anc_d
			_pin_grounded_paws(down_paws)

	var is_non_loop_q: bool = not (anim_state == "idle" or anim_state == "idle_combat" or anim_state == "walk" or anim_state == "run" or anim_state == "dash" or anim_state == "cast_loop" or anim_state == "wolf_pounce_windup" or anim_state == "wolf_roar_windup" or anim_state == "stagger" or anim_state == "down" or anim_state == "death")
	var just_snapped: bool = _apply_crossfade(anim_state, combat_delta, anim_clock, is_non_loop_q)

	# Re-pin planted paws AFTER crossfade on grounded stationary/combat states so crossfades never detach paws off the floor!
	if (
		not _is_turtle
		and airborne_w <= 0.05
		and not idle_paws.is_empty()
		and anim_state != "walk"
		and anim_state != "run"
		and anim_state != "dash"
		and anim_state != "down"
		and anim_state != "death"
		and anim_state != "attack_1"
		and anim_state != "attack_2"
		and anim_state != "slash"
		and anim_state != "wolf_pounce"
	):
		_pin_grounded_paws(idle_paws)

	# CB-12 ⑦ / AB-17 ④: Apply Boss/Elite Super-Armor Additive Upper-Body Shudder AFTER crossfade so state switches never erase it!
	if _shudder_t >= 0.0 and _shudder_t < _shudder_dur and anim_state != "down" and anim_state != "death":
		var sh_u: float = clampf(_shudder_t / maxf(0.05, _shudder_dur), 0.0, 1.0)
		var sh_env: float = sin(sh_u * PI) * exp(-sh_u * 1.4)
		var sh_vib: float = sin(sh_u * TAU * 2.2) * (1.0 - sh_u)
		var yaw_s: float = clampf(_shudder_dir.x, -1.0, 1.0) * 0.14 * sh_env + 0.08 * sh_vib
		var pitch_s: float = (0.08 if _shudder_dir.z > 0.20 else -0.08) * sh_env
		_rot_bone_preserving_limbs("Spine_1", Vector3.RIGHT, pitch_s * 0.6)
		_rot_bone_preserving_limbs("Spine_1", Vector3.UP, yaw_s * 0.6)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.RIGHT, pitch_s)
		_rot_bone_preserving_limbs(head_free_bone, Vector3.UP, yaw_s)
		_rot_bone_char_axis(head_tip_bone, Vector3.UP, -yaw_s * 0.5)
		_rot_bone_char_axis("Tail_0", Vector3.UP, 0.16 * sh_vib)

	_apply_quad_ground_hull_clamp(anim_state, airborne_w)
	if just_snapped or combat_delta > 0.000001:
		_record_quad_final_pose(just_snapped)
	_sync_bone_attachments_immediate()
	_sync_uniforms_and_lod(hit_flash_val, alpha_val, occluded_val)


func _apply_quad_ground_hull_clamp(anim_state: String, airborne_w: float) -> void:
	var scnt: int = _qhull_w0.size()
	if scnt == 0 or skeleton == null or _root_bone_idx < 0:
		return
	var fk_map: Dictionary = {}
	for ub: int in _qhull_unique_bones:
		fk_map[ub] = _skel_to_char * _fk_skel_pose(ub)

	var min_y: float = 1e9
	for i: int in range(scnt):
		var y_acc: float = 0.0
		var w0: float = _qhull_w0[i]
		if w0 > 0.0:
			y_acc += ((fk_map[_qhull_b0[i]] as Transform3D) * _qhull_p0[i]).y * w0
		var w1: float = _qhull_w1[i]
		if w1 > 0.0:
			y_acc += ((fk_map[_qhull_b1[i]] as Transform3D) * _qhull_p1[i]).y * w1
		var w2: float = _qhull_w2[i]
		if w2 > 0.0:
			y_acc += ((fk_map[_qhull_b2[i]] as Transform3D) * _qhull_p2[i]).y * w2
		var w3: float = _qhull_w3[i]
		if w3 > 0.0:
			y_acc += ((fk_map[_qhull_b3[i]] as Transform3D) * _qhull_p3[i]).y * w3
		if y_acc < min_y:
			min_y = y_acc

	const MIN_CLEAR_M: float = 0.0040
	const MAX_GROUNDED_Y_M: float = 0.0160
	var shift_y: float = 0.0
	if anim_state == "down" or anim_state == "death":
		shift_y = MIN_CLEAR_M - min_y
	elif min_y < MIN_CLEAR_M:
		shift_y = MIN_CLEAR_M - min_y
	elif airborne_w <= 0.05 and anim_state != "walk" and anim_state != "run" and anim_state != "dash" and min_y > MAX_GROUNDED_Y_M:
		shift_y = MAX_GROUNDED_Y_M - min_y

	if absf(shift_y) > 1e-6:
		_offset_bone_char_m(_root_bone_idx, Vector3(0.0, shift_y, 0.0))
		_last_min_y_m = min_y + shift_y
	else:
		_last_min_y_m = min_y


func _record_quad_final_pose(update_snaps: bool = false) -> void:
	var bcnt: int = skeleton.get_bone_count()
	for bi: int in range(bcnt):
		var q: Quaternion = skeleton.get_bone_pose_rotation(bi)
		_last_rots[bi] = q
		if update_snaps:
			_snap_rots[bi] = q
	if _root_bone_idx >= 0:
		_last_root_pos = skeleton.get_bone_pose_position(_root_bone_idx)
		if update_snaps:
			_snap_root_pos = _last_root_pos
	if _spine0_bone_idx >= 0:
		_last_spine0_pos = skeleton.get_bone_pose_position(_spine0_bone_idx)
		if update_snaps:
			_snap_spine0_pos = _last_spine0_pos


var _prev_quad_anim_clock: float = -1.0


func _apply_crossfade(state_id: String, combat_delta: float, anim_clock_in: float = -1.0, is_non_loop: bool = false) -> bool:
	var bcnt: int = skeleton.get_bone_count()
	var rpos: Vector3 = skeleton.get_bone_pose_position(_root_bone_idx) if _root_bone_idx >= 0 else Vector3.ZERO
	var spos: Vector3 = skeleton.get_bone_pose_position(_spine0_bone_idx) if _spine0_bone_idx >= 0 else Vector3.ZERO

	# Initialize pose OR apply static-prop state switch at combat_delta == 0 (e.g. injured fire fox `down` pose!)
	if not _pose_init or (combat_delta <= 0.000001 and state_id != _prev_clip_key):
		_prev_clip_key = state_id
		_prev_quad_anim_clock = anim_clock_in
		_xfade_t = CROSSFADE_SEC
		_pose_init = true
		return true

	var retriggered_same_nonloop: bool = (
		state_id == _prev_clip_key
		and is_non_loop
		and anim_clock_in >= 0.0
		and _prev_quad_anim_clock >= 0.0
		and anim_clock_in < _prev_quad_anim_clock - 0.06
	)
	_prev_quad_anim_clock = anim_clock_in

	if state_id != _prev_clip_key or retriggered_same_nonloop:
		for bi: int in range(bcnt):
			_snap_rots[bi] = _last_rots[bi]
		_snap_root_pos = _last_root_pos
		_snap_spine0_pos = _last_spine0_pos
		_xfade_t = 0.0
		_prev_clip_key = state_id

	if combat_delta <= 0.000001:
		for bi: int in range(bcnt):
			skeleton.set_bone_pose_rotation(bi, _last_rots[bi])
		if _root_bone_idx >= 0:
			skeleton.set_bone_pose_position(_root_bone_idx, _last_root_pos)
		if _spine0_bone_idx >= 0 and _spine0_bone_idx != _root_bone_idx:
			skeleton.set_bone_pose_position(_spine0_bone_idx, _last_spine0_pos)
		return false

	if _xfade_t < CROSSFADE_SEC:
		_xfade_t = minf(CROSSFADE_SEC, _xfade_t + combat_delta)
		var u: float = clampf(_xfade_t / CROSSFADE_SEC, 0.0, 1.0)
		var w: float = u * u * (3.0 - 2.0 * u)
		for bi: int in range(bcnt):
			var out_q: Quaternion = _snap_rots[bi].slerp(skeleton.get_bone_pose_rotation(bi), w).normalized()
			skeleton.set_bone_pose_rotation(bi, out_q)
		if _root_bone_idx >= 0:
			skeleton.set_bone_pose_position(_root_bone_idx, _snap_root_pos.lerp(rpos, w))
		if _spine0_bone_idx >= 0 and _spine0_bone_idx != _root_bone_idx:
			skeleton.set_bone_pose_position(_spine0_bone_idx, _snap_spine0_pos.lerp(spos, w))
	return false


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
		character_mat.set_shader_parameter("hit_flash_tint", hit_flash_tint)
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
