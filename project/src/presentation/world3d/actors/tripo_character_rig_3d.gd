class_name TripoCharacterRig3D
extends Node3D
## 子系统 5（AB-13 / TA-08）：Tripo Studio H3.5 65 骨标准人形装配、姿态交叉淡入淡出、动力链剑招与灵动神态交互器
## 专职驱动已签收的 `res://assets/models/characters/gu_changqing.glb`（94,416 面 · Mixamo 65 骨 · 4 段动作）：
## 1. 绑定 `npr_wuxia_character.gdshader` 单通道立体骨相与微表情着色器，同步头部坐标、三维微表情与双眸虹膜 UV 视线；
## 2. 通过 `BoneAttachment3D` 在 `mixamorig:Spine2` 挂载背负乌木错铜剑鞘与在鞘剑柄，在 `mixamorig:RightHand` 挂载青锋古剑并驱动五指握剑；
## 3. 内置 65 骨四元数指数 `slerp` 姿态缓冲消除切招/拔收剑单帧硬跳，叠加待机呼吸/十指微舒张、行进随步摆剑、腰胯-胸肩-肘腕三段武侠连斩动力链与二阶弹簧阻尼跟随（`Space` 凝时 100% 定格）。

const GU_GLB_PATH: String = "res://assets/models/characters/gu_changqing.glb"
const TRIPO_WPN_SWORD_PATH: String = "res://assets/models/weapons/wpn_gu_qingfeng_sword.glb"
const TRIPO_WPN_SCABBARD_PATH: String = "res://assets/models/weapons/wpn_gu_scabbard.glb"

static var _centered_sword_cache: Dictionary = {}

var glb_root: Node3D = null
var skeleton: Skeleton3D = null
var body_mesh_inst: MeshInstance3D = null
var anim_player: AnimationPlayer = null

var character_mat: ShaderMaterial = null
var outline_mat: ShaderMaterial = null
var extra_actor_mats: Array[ShaderMaterial] = []
var extra_outline_mats: Array[ShaderMaterial] = []

var spine_attach: BoneAttachment3D = null
var back_mount: Node3D = null
var hand_r_attach: BoneAttachment3D = null
var hand_r_mount: Node3D = null

var scabbard_mesh_node: Node3D = null
var sheathed_hilt_node: Node3D = null
var weapon_mesh_node: Node3D = null
var weapon_tip_marker: Marker3D = null
var chest_vfx_marker: Marker3D = null

var _bone_idx_cache: Dictionary = {}
var _anim_names: Dictionary = {"idle": "", "walk": "", "run": "", "slash": ""}
var _mesh_to_meter: float = 1.8147
var _skel_scale: float = 1.8147

## 第三层动态交互与神态控制（全部仅随 combat_delta 更新，零 core_rules 侵入）
var has_gaze_target: bool = false
var gaze_target_world: Vector3 = Vector3.ZERO
var force_unsheathed_override: int = -1 # -1=自动按战斗态, 0=强制入鞘, 1=强制出鞘
var expression_preset: String = "auto"  # "auto" | "calm" | "focus" | "fierce" | "smile"
var force_instant_pose: bool = false    # 供离线静态多机位抓帧或凝时预览瞬切使用
var ground_offset_y: float = 0.0

## 65 骨姿态平滑过渡缓冲与二阶弹簧阻尼状态
var _pose_initialized: bool = false
var _smoothed_rots: Array[Quaternion] = []
var _smoothed_hips_pos: Vector3 = Vector3.ZERO
var _prev_anim_state: String = ""
var _prev_sheathed: bool = true
var _crossfade_timer: float = 0.0

var _life_clock: float = 0.0
var _cur_gaze_yaw: float = 0.0
var _cur_gaze_pitch: float = 0.0
var _cur_eye_gaze_xy: Vector2 = Vector2.ZERO

var _cur_expr_brow: float = 0.0
var _cur_expr_focus: float = 0.0
var _cur_expr_smile: float = 0.0
var _cur_jaw_open: float = 0.0

var _prev_actor_yaw: float = 0.0
var _has_prev_yaw: bool = false
var _turn_lag: float = 0.0
var _turn_lag_vel: float = 0.0
var _sword_spring_offset: Vector3 = Vector3.ZERO
var _sword_spring_vel: Vector3 = Vector3.ZERO
var _prev_hand_target_dir: Vector3 = Vector3(0.24, -0.20, 0.95)


static func is_available_for(p_sprite_id: String) -> bool:
	return p_sprite_id == "gu_changqing" and ResourceLoader.exists(GU_GLB_PATH)


func setup_gu_changqing() -> bool:
	if not ResourceLoader.exists(GU_GLB_PATH):
		return false
	var packed: PackedScene = load(GU_GLB_PATH) as PackedScene
	if packed == null:
		return false
	glb_root = packed.instantiate() as Node3D
	if glb_root == null:
		return false
	glb_root.name = "GuChangqingTripoRoot"
	add_child(glb_root)

	_locate_rig_nodes(glb_root)
	if skeleton == null or body_mesh_inst == null:
		return false

	_cache_bone_indices()
	_cache_animations()
	_apply_npr_wuxia_materials()
	_setup_bone_mounts_and_weapons()

	# Prime initial calm idle frame so rest/A-pose is never flashed on frame 1
	force_instant_pose = true
	step_rig("idle", 0.0, 0.0, 1, 0.0, 1.0, 0.0, 0.0)
	force_instant_pose = false
	return true


func _locate_rig_nodes(root_n: Node) -> void:
	for n: Node in root_n.find_children("*", "Skeleton3D", true, false):
		skeleton = n as Skeleton3D
		break
	for n: Node in root_n.find_children("*", "AnimationPlayer", true, false):
		anim_player = n as AnimationPlayer
		break
	if anim_player != null:
		anim_player.active = false
		anim_player.playback_process_mode = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

	for n: Node in root_n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			body_mesh_inst = mi
			break

	if body_mesh_inst != null:
		var accum_s: float = 1.0
		var walk_n: Node = body_mesh_inst
		while walk_n != null and walk_n != self:
			if walk_n is Node3D:
				accum_s *= (walk_n as Node3D).transform.basis.get_scale().y
			if walk_n == glb_root:
				break
			walk_n = walk_n.get_parent()
		if accum_s > 0.05:
			_mesh_to_meter = accum_s
		elif body_mesh_inst.mesh != null:
			var mh: float = body_mesh_inst.mesh.get_aabb().size.y
			if mh > 0.1:
				_mesh_to_meter = 1.78 / mh
	if skeleton != null:
		var sx: float = skeleton.transform.basis.get_scale().y
		var rx: float = glb_root.transform.basis.get_scale().y
		if sx * rx > 0.05:
			_skel_scale = sx * rx


func _cache_bone_indices() -> void:
	_bone_idx_cache.clear()
	if skeleton == null:
		return
	var bcount: int = skeleton.get_bone_count()
	_smoothed_rots.resize(bcount)
	for bi: int in range(bcount):
		_smoothed_rots[bi] = skeleton.get_bone_pose_rotation(bi)
		var raw_n: String = skeleton.get_bone_name(bi)
		_bone_idx_cache[raw_n] = bi
		_bone_idx_cache[raw_n.replace("_", ":")] = bi
		_bone_idx_cache[raw_n.replace(":", "_")] = bi
		if raw_n.begins_with("mixamorig_"):
			var short_u: String = raw_n.substr(10)
			_bone_idx_cache[short_u] = bi
			_bone_idx_cache["mixamorig:" + short_u] = bi
		elif raw_n.begins_with("mixamorig:"):
			var short_c: String = raw_n.substr(10)
			_bone_idx_cache[short_c] = bi
			_bone_idx_cache["mixamorig_" + short_c] = bi


func _bidx(bname: String) -> int:
	if _bone_idx_cache.has(bname):
		return int(_bone_idx_cache[bname])
	return -1


func _bname(bname: String) -> String:
	var bi: int = _bidx(bname)
	if bi >= 0 and skeleton != null:
		return skeleton.get_bone_name(bi)
	return bname


func _cache_animations() -> void:
	if anim_player == null:
		return
	for an: String in anim_player.get_animation_list():
		var low: String = an.to_lower()
		if low.begins_with("idle"):
			_anim_names["idle"] = an
		elif low.begins_with("walk"):
			_anim_names["walk"] = an
		elif low.begins_with("run"):
			_anim_names["run"] = an
		elif low.begins_with("slash"):
			_anim_names["slash"] = an


func _apply_npr_wuxia_materials() -> void:
	var char_sh: Shader = load("res://src/presentation/shaders_3d/npr_wuxia_character.gdshader") as Shader
	var out_sh: Shader = load("res://src/presentation/shaders_3d/npr_wuxia_outline.gdshader") as Shader

	outline_mat = ShaderMaterial.new()
	outline_mat.shader = out_sh
	outline_mat.set_shader_parameter("ink_color", Color(0.07, 0.09, 0.11, 1.0))
	outline_mat.set_shader_parameter("outline_width", 0.0026)
	outline_mat.set_shader_parameter("max_screen_px", 0.80)
	outline_mat.set_shader_parameter("mesh_to_meter", _mesh_to_meter)

	character_mat = ShaderMaterial.new()
	character_mat.shader = char_sh
	character_mat.set_shader_parameter("mesh_to_meter", _mesh_to_meter)
	character_mat.next_pass = null

	var orig_mat: Material = body_mesh_inst.get_active_material(0)
	if orig_mat == null and body_mesh_inst.mesh != null and body_mesh_inst.mesh.get_surface_count() > 0:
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
		var orm_t: Texture2D = bm.orm_texture
		if orm_t == null:
			orm_t = bm.roughness_texture
		if orm_t != null:
			character_mat.set_shader_parameter("has_orm_tex", true)
			character_mat.set_shader_parameter("orm_tex", orm_t)
		else:
			character_mat.set_shader_parameter("has_orm_tex", false)

	body_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for si: int in range(body_mesh_inst.mesh.get_surface_count()):
		body_mesh_inst.set_surface_override_material(si, character_mat)


func _setup_bone_mounts_and_weapons() -> void:
	var b_spine2: int = _bidx("mixamorig:Spine2")
	var b_rhand: int = _bidx("mixamorig:RightHand")

	if b_spine2 >= 0:
		spine_attach = BoneAttachment3D.new()
		spine_attach.name = "Spine2Attach"
		spine_attach.bone_name = _bname("mixamorig:Spine2")
		skeleton.add_child(spine_attach)

		# Cancel Skeleton3D scale & Mixamo 90° bone roll so back_mount is 1:1 meters (+X left, +Y up, +Z forward)
		back_mount = Node3D.new()
		back_mount.name = "BackCharacterSpaceMount"
		var spine_char_basis: Basis = (skeleton.transform * skeleton.get_bone_global_rest(b_spine2)).basis.inverse()
		back_mount.transform = Transform3D(spine_char_basis, Vector3.ZERO)
		spine_attach.add_child(back_mount)

		chest_vfx_marker = Marker3D.new()
		chest_vfx_marker.position = Vector3(0.0, 0.04, 0.16)
		back_mount.add_child(chest_vfx_marker)

		_attach_back_scabbard()

	if b_rhand >= 0:
		hand_r_attach = BoneAttachment3D.new()
		hand_r_attach.name = "RightHandAttach"
		hand_r_attach.bone_name = _bname("mixamorig:RightHand")
		skeleton.add_child(hand_r_attach)

		# Meter-normalized mount in RightHand bone space (+X out of palm, +Y toward knuckles, -Z thumb-ward blade!)
		hand_r_mount = Node3D.new()
		hand_r_mount.name = "RightHandMeterMount"
		hand_r_mount.scale = Vector3.ONE * (1.0 / maxf(0.05, _skel_scale))
		hand_r_attach.add_child(hand_r_mount)

		weapon_tip_marker = Marker3D.new()
		weapon_tip_marker.position = Vector3(0.026, 0.055, -0.84)
		hand_r_mount.add_child(weapon_tip_marker)

		_attach_right_hand_sword()


func _attach_back_scabbard() -> void:
	if back_mount == null:
		return
	if ResourceLoader.exists(TRIPO_WPN_SCABBARD_PATH):
		var sc_ps: PackedScene = load(TRIPO_WPN_SCABBARD_PATH) as PackedScene
		if sc_ps != null:
			var sc_inst: Node3D = sc_ps.instantiate() as Node3D
			if sc_inst != null:
				sc_inst.position = Vector3(-0.02, -0.04, -0.138)
				sc_inst.rotation_degrees = Vector3(0.0, 0.0, -30.0)
				back_mount.add_child(sc_inst)
				scabbard_mesh_node = sc_inst
				return

	var sc_pkg: Dictionary = BlenderActorLoader3D.get_static_prop_mesh_and_mats("prop_gu_back_scabbard")
	if sc_pkg.is_empty():
		return
	var sc_mi: MeshInstance3D = MeshInstance3D.new()
	sc_mi.name = "BackScabbardMesh"
	var sc_mesh: ArrayMesh = sc_pkg["mesh"] as ArrayMesh
	sc_mi.mesh = sc_mesh
	sc_mi.scale = Vector3.ONE * 0.78
	sc_mi.position = Vector3(-0.028, 0.052, -0.022)
	var sc_amats: Array = sc_pkg["actor_mats"] as Array
	var sc_omats: Array = sc_pkg["outline_mats"] as Array
	for ssi: int in range(mini(sc_mesh.get_surface_count(), sc_amats.size())):
		var ssm: ShaderMaterial = sc_amats[ssi] as ShaderMaterial
		sc_mi.set_surface_override_material(ssi, ssm)
		extra_actor_mats.append(ssm)
	for som_v: Variant in sc_omats:
		extra_outline_mats.append(som_v as ShaderMaterial)
	back_mount.add_child(sc_mi)
	scabbard_mesh_node = sc_mi

	var sh_pkg: Dictionary = BlenderActorLoader3D.get_static_prop_mesh_and_mats("prop_gu_sword_hilt_sheathed")
	if not sh_pkg.is_empty():
		var sh_mi: MeshInstance3D = MeshInstance3D.new()
		sh_mi.name = "SheathedHiltMesh"
		var sh_mesh: ArrayMesh = sh_pkg["mesh"] as ArrayMesh
		sh_mi.mesh = sh_mesh
		var sh_amats: Array = sh_pkg["actor_mats"] as Array
		var sh_omats: Array = sh_pkg["outline_mats"] as Array
		for hsi: int in range(mini(sh_mesh.get_surface_count(), sh_amats.size())):
			var hsm: ShaderMaterial = sh_amats[hsi] as ShaderMaterial
			sh_mi.set_surface_override_material(hsi, hsm)
			extra_actor_mats.append(hsm)
		for hom_v: Variant in sh_omats:
			extra_outline_mats.append(hom_v as ShaderMaterial)
		sc_mi.add_child(sh_mi)
		sheathed_hilt_node = sh_mi


static func _get_or_build_centered_qingfeng_pkg() -> Dictionary:
	if _centered_sword_cache.has("mesh"):
		var c_mesh: ArrayMesh = _centered_sword_cache["mesh"] as ArrayMesh
		var c_mnames: Array = _centered_sword_cache["mat_names"] as Array
		var mp: Dictionary = BlenderActorLoader3D.build_surface_materials("prop_gu_qingfeng_unsheathed", c_mnames, {})
		return {"mesh": c_mesh, "actor_mats": mp["actor_mats"], "outline_mats": mp["outline_mats"]}

	var res_p: String = "res://assets/models_3d/prop_gu_qingfeng_unsheathed.glb"
	if not ResourceLoader.exists(res_p):
		return {}
	var packed: PackedScene = load(res_p) as PackedScene
	if packed == null:
		return {}
	var root_n: Node = packed.instantiate()
	if root_n == null:
		return {}

	var src_mi: MeshInstance3D = null
	for ch: Node in root_n.find_children("*", "MeshInstance3D", true, false):
		var cmi: MeshInstance3D = ch as MeshInstance3D
		if cmi.mesh is ArrayMesh and cmi.mesh.get_surface_count() > 0:
			src_mi = cmi
			break
	if src_mi == null and root_n is MeshInstance3D:
		src_mi = root_n as MeshInstance3D

	var out_mesh: ArrayMesh = ArrayMesh.new()
	var kept_mats: Array[String] = []
	var grip_c: Vector3 = Vector3(-0.0107, -0.0623, 0.0197)
	var e_z: Vector3 = Vector3(-0.1789, 0.6820, 0.7092).normalized()
	var e_x: Vector3 = Vector3.UP.cross(e_z).normalized()
	var e_y: Vector3 = e_z.cross(e_x).normalized()
	var sw_scale: float = 0.86

	if src_mi != null and src_mi.mesh is ArrayMesh:
		var am: ArrayMesh = src_mi.mesh as ArrayMesh
		for si: int in range(am.get_surface_count()):
			var m_name: String = am.surface_get_name(si)
			var smat: Material = am.surface_get_material(si)
			if smat != null and not smat.resource_name.is_empty():
				m_name = smat.resource_name
			if m_name == "mat_skin_body" or m_name == "mat_cloth_trim":
				continue
			var arr: Array = am.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] as PackedVector3Array
			var new_v: PackedVector3Array = PackedVector3Array()
			new_v.resize(verts.size())
			var new_n: PackedVector3Array = PackedVector3Array()
			new_n.resize(norms.size())
			for vi: int in range(verts.size()):
				var d: Vector3 = (verts[vi] - grip_c) * sw_scale
				new_v[vi] = Vector3(d.dot(e_y), d.dot(e_x), -d.dot(e_z))
				if vi < norms.size():
					var nv: Vector3 = norms[vi]
					new_n[vi] = Vector3(nv.dot(e_y), nv.dot(e_x), -nv.dot(e_z)).normalized()
			var out_arr: Array = []
			out_arr.resize(Mesh.ARRAY_MAX)
			out_arr[Mesh.ARRAY_VERTEX] = new_v
			out_arr[Mesh.ARRAY_NORMAL] = new_n
			out_arr[Mesh.ARRAY_TEX_UV] = arr[Mesh.ARRAY_TEX_UV]
			out_arr[Mesh.ARRAY_COLOR] = arr[Mesh.ARRAY_COLOR]
			out_arr[Mesh.ARRAY_INDEX] = arr[Mesh.ARRAY_INDEX]
			var dst_idx: int = out_mesh.get_surface_count()
			out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_arr)
			out_mesh.surface_set_name(dst_idx, m_name)
			kept_mats.append(m_name)
	root_n.free()

	if out_mesh.get_surface_count() == 0:
		return {}
	_centered_sword_cache["mesh"] = out_mesh
	_centered_sword_cache["mat_names"] = kept_mats
	var mp2: Dictionary = BlenderActorLoader3D.build_surface_materials("prop_gu_qingfeng_unsheathed", kept_mats, {})
	return {"mesh": out_mesh, "actor_mats": mp2["actor_mats"], "outline_mats": mp2["outline_mats"]}


func _attach_right_hand_sword() -> void:
	if hand_r_mount == null:
		return
	if ResourceLoader.exists(TRIPO_WPN_SWORD_PATH):
		var w_ps: PackedScene = load(TRIPO_WPN_SWORD_PATH) as PackedScene
		if w_ps != null:
			var w_inst: Node3D = w_ps.instantiate() as Node3D
			if w_inst != null:
				w_inst.position = Vector3(0.026, 0.054, 0.0)
				w_inst.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
				hand_r_mount.add_child(w_inst)
				weapon_mesh_node = w_inst
				return

	var w_pkg: Dictionary = _get_or_build_centered_qingfeng_pkg()
	if w_pkg.is_empty():
		return
	var w_mi: MeshInstance3D = MeshInstance3D.new()
	w_mi.name = "QingfengSwordMesh"
	var w_mesh: ArrayMesh = w_pkg["mesh"] as ArrayMesh
	w_mi.mesh = w_mesh
	w_mi.position = Vector3(0.017, 0.045, 0.046)
	var w_amats: Array = w_pkg["actor_mats"] as Array
	var w_omats: Array = w_pkg["outline_mats"] as Array
	for wsi: int in range(mini(w_mesh.get_surface_count(), w_amats.size())):
		var wsm: ShaderMaterial = w_amats[wsi] as ShaderMaterial
		w_mi.set_surface_override_material(wsi, wsm)
		extra_actor_mats.append(wsm)
	for wom_v: Variant in w_omats:
		extra_outline_mats.append(wom_v as ShaderMaterial)
	hand_r_mount.add_child(w_mi)
	weapon_mesh_node = w_mi


func step_rig(
	anim_state: String,
	anim_clock: float,
	combat_delta: float,
	combo_idx: int,
	hit_flash_val: float,
	alpha_val: float,
	occluded_val: float,
	actor_yaw: float
) -> void:
	if skeleton == null:
		return

	if combat_delta > 0.0:
		_life_clock += combat_delta
	elif force_instant_pose:
		_life_clock = anim_clock

	# 1. Determine peaceful sheathed vs combat unsheathed state
	var combat_on: bool = false
	if is_inside_tree() and get_tree() != null and get_tree().root != null:
		var nh: Node = get_tree().root.get_node_or_null("NotifyHub")
		if nh != null:
			combat_on = bool(nh.get("combat_active"))
	var peaceful_sheathed: bool = (not combat_on) and (anim_state == "idle" or anim_state == "walk" or anim_state == "run")
	if force_unsheathed_override == 0:
		peaceful_sheathed = true
	elif force_unsheathed_override == 1:
		peaceful_sheathed = false

	if weapon_mesh_node != null:
		weapon_mesh_node.visible = not peaceful_sheathed
	if sheathed_hilt_node != null:
		sheathed_hilt_node.visible = peaceful_sheathed

	# Trigger smooth pose crossfade window whenever state or weapon sheathe state changes
	if _pose_initialized and (anim_state != _prev_anim_state or peaceful_sheathed != _prev_sheathed):
		_crossfade_timer = 0.24
	_prev_anim_state = anim_state
	_prev_sheathed = peaceful_sheathed
	if combat_delta > 0.0 and _crossfade_timer > 0.0:
		_crossfade_timer = maxf(0.0, _crossfade_timer - combat_delta)

	# 2. Sample embedded Mixamo clip strictly at anim_clock (100% frozen when combat_delta == 0.0!)
	skeleton.reset_bone_poses()
	_sample_base_animation(anim_state, anim_clock)

	# 3. Layer organic breathing, contrapposto micro-posture & phased finger relaxation so idle/locomotion never freeze
	var organic_t: float = anim_clock if force_instant_pose else _life_clock
	_apply_organic_body_breathing_and_fingers(anim_state, organic_t, peaceful_sheathed)

	# 4. Layer fluid Wuxia kinetic-chain swordsmanship & 2nd-order wrist spring when unsheathed or in combat states
	if not peaceful_sheathed:
		_apply_wuxia_combat_upper_body(anim_state, anim_clock, organic_t, combat_delta, combo_idx)
		_apply_right_hand_sword_grip()
	elif anim_state == "hit" or anim_state == "down":
		_apply_wuxia_combat_upper_body(anim_state, anim_clock, organic_t, combat_delta, combo_idx)

	# 5. Layer head/neck gaze tracking
	_apply_head_neck_gaze(anim_state, organic_t, combat_delta)

	# 6. Apply 65-bone exponential slerp crossfade buffer (eliminates 1-frame snaps on transitions!)
	_blend_skeleton_pose(combat_delta)

	if absf(ground_offset_y) > 0.0005 and glb_root != null:
		glb_root.position.y = ground_offset_y

	# 7. Update 2nd-order turn-rate inertia spring, facial micro-expressions, iris micro-saccades, and asymmetric natural blink
	if not _has_prev_yaw:
		_prev_actor_yaw = actor_yaw
		_has_prev_yaw = true
	if combat_delta > 0.00001:
		var dt_s: float = minf(combat_delta, 0.05)
		var dyaw: float = wrapf(actor_yaw - _prev_actor_yaw, -PI, PI)
		var target_lag: float = clampf(-dyaw / maxf(0.008, dt_s) * 0.16, -1.0, 1.0)
		var spring_acc: float = (target_lag - _turn_lag) * 68.0 - _turn_lag_vel * 11.5
		_turn_lag_vel += spring_acc * dt_s
		_turn_lag = clampf(_turn_lag + _turn_lag_vel * dt_s, -1.0, 1.0)
		_prev_actor_yaw = actor_yaw

	var sway_amp: float = 1.05
	if anim_state == "run" or anim_state == "dash" or anim_state == "slash" or anim_state.begins_with("attack"):
		sway_amp = 1.75
	elif anim_state == "walk":
		sway_amp = 1.32

	var blink_val: float = _compute_natural_blink(anim_state, anim_clock, organic_t)
	_update_facial_expressions_and_eyes(anim_state, anim_clock, organic_t, combat_delta, peaceful_sheathed)
	_sync_shader_uniforms(organic_t, sway_amp, blink_val, hit_flash_val, alpha_val, occluded_val)


func _sample_base_animation(state: String, t: float) -> void:
	if anim_player == null:
		return
	var clip_key: String = "idle"
	if state == "walk":
		clip_key = "walk"
	elif state == "run" or state == "dash":
		clip_key = "run"
	elif state == "slash" or state == "attack_1" or state == "attack_2":
		clip_key = "slash"

	var aname: String = str(_anim_names.get(clip_key, ""))
	if aname.is_empty():
		return
	var anim: Animation = anim_player.get_animation(aname)
	if anim == null or anim.length <= 0.001:
		return

	var sample_t: float = 0.0
	if clip_key == "slash":
		# Loop-seamless upright martial footwork window [1.04s .. 1.62s]:
		# For continuous showcase slash, smooth cosine ping-pong guarantees start/end foot & pelvis poses match 100%!
		if state == "slash":
			var cyc_foot: float = fposmod(t, 2.10) / 2.10
			var smooth_back_forth: float = 0.5 - 0.5 * cos(cyc_foot * TAU * 3.0)
			sample_t = lerpf(1.06, 1.58, smooth_back_forth)
		else:
			var p_atk: float = clampf(t / 0.38, 0.0, 1.0)
			var step_curve: float = sin(p_atk * PI * 0.82)
			sample_t = lerpf(1.05, 1.62, step_curve)
	elif state == "dash":
		sample_t = 0.28
	elif clip_key == "idle":
		# Offset past the static 0.0..3.4s lead-in of the raw 15.33s Mixamo idle clip so Gu Changqing is alive from t=0.0!
		sample_t = fposmod(maxf(0.0, t) + 3.85, anim.length)
	else:
		sample_t = fposmod(maxf(0.0, t), anim.length)

	if anim_player.current_animation != aname:
		anim_player.play(aname)
	anim_player.seek(sample_t, true)
	anim_player.advance(0.0)
	anim_player.active = false


func _rot_bone_local(bname: String, add_quat: Quaternion) -> void:
	var bi: int = _bidx(bname)
	if bi < 0:
		return
	var cur_q: Quaternion = skeleton.get_bone_pose_rotation(bi)
	skeleton.set_bone_pose_rotation(bi, (cur_q * add_quat).normalized())


## Rotates a bone around a character-space axis (+X left, +Y up, +Z forward) regardless of Mixamo 90° bone roll
func _rot_bone_char_axis(bname: String, char_axis: Vector3, angle_rad: float) -> void:
	if absf(angle_rad) < 0.0001:
		return
	var bi: int = _bidx(bname)
	if bi < 0:
		return
	var bone_char_basis: Basis = (skeleton.transform.basis * skeleton.get_bone_global_pose(bi).basis).orthonormalized()
	var local_axis: Vector3 = (bone_char_basis.inverse() * char_axis).normalized()
	if local_axis.length_squared() < 0.01:
		return
	var cur_q: Quaternion = skeleton.get_bone_pose_rotation(bi)
	skeleton.set_bone_pose_rotation(bi, (cur_q * Quaternion(local_axis, angle_rad)).normalized())


func _blend_bone_pose_rot(bname: String, target_quat: Quaternion, weight: float) -> void:
	var bi: int = _bidx(bname)
	if bi < 0:
		return
	var cur_q: Quaternion = skeleton.get_bone_pose_rotation(bi)
	skeleton.set_bone_pose_rotation(bi, cur_q.slerp(target_quat.normalized(), clampf(weight, 0.0, 1.0)))


func _apply_organic_body_breathing_and_fingers(state: String, t: float, peaceful_sheathed: bool) -> void:
	# Multi-harmonic thoracic breathing & subtle contrapposto weight balance
	var breath: float = sin(t * 1.72)
	var breath_lag: float = sin(t * 1.72 - 0.55)
	var poise_sway: float = sin(t * 0.82) * 0.65 + sin(t * 1.37 + 0.9) * 0.35

	if state == "idle":
		# Subtle pelvis lateral weight shift & spine S-curve breathing (keeps head stabilized and posture noble)
		var b_hips: int = _bidx("mixamorig:Hips")
		if b_hips >= 0:
			var hp: Vector3 = skeleton.get_bone_pose_position(b_hips)
			hp.x += poise_sway * (0.0075 / maxf(0.05, _skel_scale))
			hp.y += breath * (0.0032 / maxf(0.05, _skel_scale))
			skeleton.set_bone_pose_position(b_hips, hp)

		_rot_bone_char_axis("mixamorig:Hips", Vector3.BACK, poise_sway * deg_to_rad(1.4))
		_rot_bone_char_axis("mixamorig:Hips", Vector3.UP, sin(t * 0.64) * deg_to_rad(2.2))
		_rot_bone_char_axis("mixamorig:Spine", Vector3.RIGHT, -breath * deg_to_rad(1.1))
		_rot_bone_char_axis("mixamorig:Spine1", Vector3.RIGHT, -breath_lag * deg_to_rad(1.5))
		_rot_bone_char_axis("mixamorig:Spine1", Vector3.BACK, -poise_sway * deg_to_rad(1.0))
		_rot_bone_char_axis("mixamorig:Spine2", Vector3.RIGHT, -breath_lag * deg_to_rad(1.8))
		_rot_bone_char_axis("mixamorig:Spine2", Vector3.UP, cos(t * 0.78) * deg_to_rad(1.8))

		# Clavicle & arm gentle breathing rise/fall
		_rot_bone_char_axis("mixamorig:LeftShoulder", Vector3.BACK, -breath_lag * deg_to_rad(1.6))
		_rot_bone_char_axis("mixamorig:RightShoulder", Vector3.BACK, breath_lag * deg_to_rad(1.6))
		if peaceful_sheathed:
			_rot_bone_char_axis("mixamorig:LeftArm", Vector3.RIGHT, sin(t * 1.25 + 0.4) * deg_to_rad(2.2))
			_rot_bone_char_axis("mixamorig:RightArm", Vector3.RIGHT, sin(t * 1.25 + 1.9) * deg_to_rad(2.2))
			_rot_bone_char_axis("mixamorig:LeftForeArm", Vector3.RIGHT, - (0.5 + 0.5 * breath_lag) * deg_to_rad(3.2))
			_rot_bone_char_axis("mixamorig:RightForeArm", Vector3.RIGHT, - (0.5 + 0.5 * sin(t * 1.72 - 0.9)) * deg_to_rad(3.2))

	# Phased 5-finger organic relaxation wave (eliminates rigid mannequin fingers!)
	var fingers: Array[String] = ["Index", "Middle", "Ring", "Pinky"]
	if state == "idle" or state == "walk" or state == "run":
		for fi: int in range(fingers.size()):
			var fn: String = fingers[fi]
			var f_wave_l: float = 0.09 + 0.08 * sin(t * 1.95 - float(fi) * 0.48)
			# Mixamo LeftHand finger curl around +Z_bone curls inward
			_rot_bone_local("mixamorig:LeftHand" + fn + "1", Quaternion(Vector3.BACK, f_wave_l))
			_rot_bone_local("mixamorig:LeftHand" + fn + "2", Quaternion(Vector3.BACK, f_wave_l * 1.15))
			if peaceful_sheathed:
				var f_wave_r: float = - (0.09 + 0.08 * sin(t * 1.95 - float(fi) * 0.48 + 1.1))
				_rot_bone_local("mixamorig:RightHand" + fn + "1", Quaternion(Vector3.BACK, f_wave_r))
				_rot_bone_local("mixamorig:RightHand" + fn + "2", Quaternion(Vector3.BACK, f_wave_r * 1.15))


## Aims a Mixamo limb bone (+Y_bone = limb axis, +X_bone = palm normal, -Z_bone = sword blade!) directly in character space (+X left, +Y up, +Z forward)
func _aim_limb_char(bname: String, y_limb_dir: Vector3, palm_normal_hint: Vector3, weight: float) -> void:
	var bi: int = _bidx(bname)
	if bi < 0:
		return
	var p_bi: int = skeleton.get_bone_parent(bi)
	if p_bi < 0:
		return
	var y_ax: Vector3 = y_limb_dir.normalized()
	var z_ax: Vector3 = palm_normal_hint.normalized().cross(y_ax).normalized()
	if z_ax.length_squared() < 0.01:
		z_ax = Vector3.UP.cross(y_ax).normalized()
	var x_ax: Vector3 = y_ax.cross(z_ax).normalized()
	var target_char_basis: Basis = Basis(x_ax, y_ax, z_ax)
	var parent_char_basis: Basis = (skeleton.transform.basis * skeleton.get_bone_global_pose(p_bi).basis).orthonormalized()
	var local_q: Quaternion = (parent_char_basis.inverse() * target_char_basis).get_rotation_quaternion()
	_blend_bone_pose_rot(bname, local_q, weight)


func _aim_sword_hand_char(blade_dir_char: Vector3, palm_normal_char: Vector3, weight: float) -> void:
	var z_ax: Vector3 = (-blade_dir_char).normalized()
	var y_ax: Vector3 = z_ax.cross(palm_normal_char.normalized()).normalized()
	if y_ax.length_squared() < 0.01:
		y_ax = z_ax.cross(Vector3.LEFT).normalized()
	var x_ax: Vector3 = y_ax.cross(z_ax).normalized()
	var bi: int = _bidx("mixamorig:RightHand")
	if bi < 0:
		return
	var p_bi: int = skeleton.get_bone_parent(bi)
	if p_bi < 0:
		return
	var parent_char_basis: Basis = (skeleton.transform.basis * skeleton.get_bone_global_pose(p_bi).basis).orthonormalized()
	var local_q: Quaternion = (parent_char_basis.inverse() * Basis(x_ax, y_ax, z_ax)).get_rotation_quaternion()
	_blend_bone_pose_rot("mixamorig:RightHand", local_q, weight)


func _step_sword_spring(target_blade_dir: Vector3, combat_delta: float) -> Vector3:
	var norm_tgt: Vector3 = target_blade_dir.normalized()
	if force_instant_pose:
		_prev_hand_target_dir = norm_tgt
		_sword_spring_offset = Vector3.ZERO
		_sword_spring_vel = Vector3.ZERO
		return norm_tgt
	if combat_delta > 0.00001:
		var dt_s: float = minf(combat_delta, 0.05)
		var impulse: Vector3 = (norm_tgt - _prev_hand_target_dir) / maxf(0.008, dt_s)
		_prev_hand_target_dir = norm_tgt
		# 2nd-order underdamped wrist/blade follow-through spring (authentic 3-foot Jian inertia!)
		var target_lag_vec: Vector3 = (-impulse * 0.022 + Vector3(_turn_lag * 0.10, 0.0, 0.0)).limit_length(0.22)
		var acc: Vector3 = (target_lag_vec - _sword_spring_offset) * 95.0 - _sword_spring_vel * 14.0
		_sword_spring_vel += acc * dt_s
		_sword_spring_offset = (_sword_spring_offset + _sword_spring_vel * dt_s).limit_length(0.24)
	return (norm_tgt + _sword_spring_offset).normalized()


func _apply_right_hand_sword_grip() -> void:
	for fname: String in ["Index", "Middle", "Ring", "Pinky"]:
		_rot_bone_local("mixamorig:RightHand" + fname + "1", Quaternion(Vector3.BACK, -1.42))
		_rot_bone_local("mixamorig:RightHand" + fname + "2", Quaternion(Vector3.BACK, -1.48))
		_rot_bone_local("mixamorig:RightHand" + fname + "3", Quaternion(Vector3.BACK, -1.05))
	_rot_bone_local("mixamorig:RightHandThumb1", Quaternion.from_euler(Vector3(0.35, 0.30, -0.58)))
	_rot_bone_local("mixamorig:RightHandThumb2", Quaternion.from_euler(Vector3(0.18, 0.0, -0.68)))
	_rot_bone_local("mixamorig:RightHandThumb3", Quaternion.from_euler(Vector3(0.0, 0.0, -0.45)))


func _apply_left_hand_sword_finger_mudra(strength: float) -> void:
	# Classic Wuxia left-hand Jianzhi (剑指): Index & Middle poised straight, Ring & Pinky tucked in
	_rot_bone_local("mixamorig:LeftHandRing1", Quaternion(Vector3.BACK, 1.25 * strength))
	_rot_bone_local("mixamorig:LeftHandRing2", Quaternion(Vector3.BACK, 1.35 * strength))
	_rot_bone_local("mixamorig:LeftHandPinky1", Quaternion(Vector3.BACK, 1.32 * strength))
	_rot_bone_local("mixamorig:LeftHandPinky2", Quaternion(Vector3.BACK, 1.40 * strength))
	_rot_bone_local("mixamorig:LeftHandThumb1", Quaternion.from_euler(Vector3(-0.25 * strength, -0.22 * strength, 0.48 * strength)))


func _slerp_dir3(a: Vector3, b: Vector3, u: float) -> Vector3:
	var na: Vector3 = a.normalized()
	var nb: Vector3 = b.normalized()
	var q_a: Basis = Basis.looking_at(na, Vector3.UP)
	var q_b: Basis = Basis.looking_at(nb, Vector3.UP)
	var q_mix: Quaternion = q_a.get_rotation_quaternion().slerp(q_b.get_rotation_quaternion(), clampf(u, 0.0, 1.0))
	return (-Basis(q_mix).z).normalized()


func _apply_wuxia_combat_upper_body(state: String, anim_t: float, life_t: float, combat_delta: float, combo_idx: int) -> void:
	if state == "idle":
		# 正手执剑待机·剑意流转：随呼吸起伏与微8字腕花轻游，左手半拢剑诀相呼应，彻底告别“铁臂端剑”
		var br: float = sin(life_t * 1.72 - 0.45)
		var fig8_x: float = sin(life_t * 1.15) * 0.055
		var fig8_y: float = sin(life_t * 2.30) * 0.038 + br * 0.032

		var arm_idle: Vector3 = Vector3(-0.32 + fig8_x * 0.35, -0.86 + br * 0.03, 0.20 + fig8_y * 0.3)
		var fore_idle: Vector3 = Vector3(-0.07 + fig8_x * 0.65, -0.43 + fig8_y * 0.85, 0.89)
		var blade_idle: Vector3 = _step_sword_spring(Vector3(0.24 + fig8_x * 1.15, -0.17 + fig8_y * 1.25, 0.95), combat_delta)

		_aim_limb_char("mixamorig:RightArm", arm_idle, Vector3(0.85, 0.16, 0.48), 0.86)
		_aim_limb_char("mixamorig:RightForeArm", fore_idle, Vector3(0.92, 0.22, 0.18), 0.88)
		_aim_sword_hand_char(blade_idle, Vector3(0.92, 0.26 + fig8_x * 0.4, -0.22), 0.92)

		# Poised left-hand Wuxia guard sway
		var l_arm_idle: Vector3 = Vector3(0.36 - fig8_x * 0.25, -0.82 - br * 0.025, 0.24)
		var l_fore_idle: Vector3 = Vector3(0.08, -0.32 + br * 0.04, 0.92)
		_aim_limb_char("mixamorig:LeftArm", l_arm_idle, Vector3(-0.85, 0.20, 0.45), 0.55)
		_aim_limb_char("mixamorig:LeftForeArm", l_fore_idle, Vector3(-0.88, 0.25, 0.22), 0.58)
		_apply_left_hand_sword_finger_mudra(0.65)

	elif state == "walk" or state == "run":
		# 执剑漫步 / 御风疾行：按实测步频（walk=1.1667s/步周期，run=0.625s/步周期）驱动右臂随步伐反向摆动与上下颠簸！
		var is_run: bool = (state == "run")
		var stride_period: float = 0.6250 if is_run else 1.1667
		var stride_ph: float = (anim_t / stride_period) * TAU
		var gait_swing: float = sin(stride_ph + 0.35) * (0.24 if is_run else 0.14)
		var gait_bob: float = cos(stride_ph * 2.0) * (0.085 if is_run else 0.042)

		if is_run:
			_rot_bone_char_axis("mixamorig:Spine1", Vector3.RIGHT, deg_to_rad(5.5))
			_rot_bone_char_axis("mixamorig:Spine2", Vector3.UP, sin(stride_ph) * deg_to_rad(5.0))

		var arm_loco: Vector3 = Vector3(-0.38, -0.80 + gait_bob * 0.5, -0.14 + gait_swing * 0.95)
		var fore_loco: Vector3 = Vector3(-0.20 + gait_swing * 0.25, -0.45 + gait_bob, 0.84 + gait_swing * 0.35)
		var blade_raw: Vector3 = Vector3(-0.24 + gait_swing * 0.32, -0.22 + gait_bob * 1.35, 0.94)
		var blade_loco: Vector3 = _step_sword_spring(blade_raw, combat_delta)

		_aim_limb_char("mixamorig:RightArm", arm_loco, Vector3(0.88, 0.15, 0.42), 0.80)
		_aim_limb_char("mixamorig:RightForeArm", fore_loco, Vector3(0.92, 0.18, 0.20), 0.84)
		_aim_sword_hand_char(blade_loco, Vector3(0.92, 0.20, 0.24), 0.88)

	elif state == "attack_1" or state == "attack_2" or state == "slash":
		var p: float = clampf(anim_t / 0.38, 0.0, 1.0)
		var eff_combo: int = combo_idx
		if state == "slash":
			# 2.10s 完整武侠三连剑式演武（每式 0.70s：蓄势 -> 挥斩 -> 透劲微顿 -> 云手收势无缝衔接下一式）
			var cyc: float = fposmod(anim_t, 2.10) / 2.10
			p = fposmod(cyc * 3.0, 1.0)
			eff_combo = int(floor(cyc * 3.0)) + 1

		# 4-phase martial timing curve: coil (0..0.18) -> whip strike (0.18..0.46) -> settle overshoot (0.46..0.70) -> circular flow (0.70..1.0)
		var coil: float = smoothstep(0.0, 0.18, p) * (1.0 - smoothstep(0.18, 0.36, p))
		var strike_u: float = smoothstep(0.14, 0.46, p)
		var settle_ring: float = exp(-maxf(0.0, p - 0.46) * 7.5) * sin(maxf(0.0, p - 0.46) * 26.0) * (1.0 if p >= 0.46 else 0.0)
		var recover_u: float = smoothstep(0.72, 1.0, p)

		if eff_combo == 1 and state != "attack_2":
			# 一式·惊鸿斜劈：腰胯先拧 -> 右肩提剑蓄势 -> 斜劈长虹贯左前 -> 左手展臂亮剑指平衡 -> 腕花回流衔接二式
			var torso_yaw: float = lerpf(-16.0, 22.0, strike_u) * (1.0 - recover_u * 0.35) - coil * 8.0
			var torso_lean: float = lerpf(-4.0, 9.5, strike_u) * (1.0 - recover_u * 0.5)
			_rot_bone_char_axis("mixamorig:Hips", Vector3.UP, deg_to_rad(torso_yaw * 0.38))
			_rot_bone_char_axis("mixamorig:Spine1", Vector3.UP, deg_to_rad(torso_yaw * 0.32))
			_rot_bone_char_axis("mixamorig:Spine2", Vector3.UP, deg_to_rad(torso_yaw * 0.45))
			_rot_bone_char_axis("mixamorig:Spine2", Vector3.RIGHT, deg_to_rad(torso_lean))
			_rot_bone_char_axis("mixamorig:RightShoulder", Vector3.UP, deg_to_rad(lerpf(-12.0, 14.0, strike_u)))

			var arm_start1: Vector3 = Vector3(-0.52, 0.34 + coil * 0.14, 0.52 - coil * 0.12)
			var arm_end1: Vector3 = Vector3(0.28, -0.24 - settle_ring * 0.05, 0.90)
			var fore_start1: Vector3 = Vector3(-0.24, 0.52 + coil * 0.16, 0.74)
			var fore_end1: Vector3 = Vector3(0.50, -0.26 - settle_ring * 0.06, 0.82)
			var blade_start1: Vector3 = Vector3(-0.22, 0.72 + coil * 0.15, 0.65)
			var blade_end1: Vector3 = Vector3(0.66, -0.30 - settle_ring * 0.08, 0.69)

			var arm_d1: Vector3 = _slerp_dir3(arm_start1, arm_end1, strike_u)
			var fore_d1: Vector3 = _slerp_dir3(fore_start1, fore_end1, strike_u)
			var blade_d1: Vector3 = _slerp_dir3(blade_start1, blade_end1, strike_u)
			if state == "slash" and recover_u > 0.001:
				arm_d1 = _slerp_dir3(arm_d1, Vector3(0.32, -0.14, 0.88), recover_u)
				fore_d1 = _slerp_dir3(fore_d1, Vector3(0.54, -0.06, 0.82), recover_u)
				blade_d1 = _slerp_dir3(blade_d1, Vector3(0.72, 0.08, 0.68), recover_u)

			blade_d1 = _step_sword_spring(blade_d1, combat_delta)
			_aim_limb_char("mixamorig:RightArm", arm_d1, Vector3(0.62, 0.68, -0.25), 0.93)
			_aim_limb_char("mixamorig:RightForeArm", fore_d1, Vector3(0.52, 0.78, -0.25), 0.94)
			_aim_sword_hand_char(blade_d1, Vector3(0.42, 0.84, -0.30).lerp(Vector3(0.10, -0.88, 0.30), recover_u), 0.96)

			var l_sweep1: Vector3 = _slerp_dir3(Vector3(0.38, -0.30, 0.65), Vector3(0.72, -0.28, -0.56), strike_u)
			_aim_limb_char("mixamorig:LeftArm", l_sweep1, Vector3(-0.5, 0.55, 0.55), 0.84)
			_aim_limb_char("mixamorig:LeftForeArm", _slerp_dir3(Vector3(0.20, 0.10, 0.88), Vector3(0.78, -0.12, -0.52), strike_u), Vector3(-0.5, 0.6, 0.5), 0.84)
			_apply_left_hand_sword_finger_mudra(0.95)

		elif eff_combo == 2 or state == "attack_2":
			# 二式·流云平扫：反腕横剑自左前宽幅旋斩至右外侧，胸腰舒展回旋，左手护胸前推剑诀
			var torso_yaw2: float = lerpf(20.0, -24.0, strike_u) * (1.0 - recover_u * 0.35) + coil * 7.0
			_rot_bone_char_axis("mixamorig:Hips", Vector3.UP, deg_to_rad(torso_yaw2 * 0.36))
			_rot_bone_char_axis("mixamorig:Spine1", Vector3.UP, deg_to_rad(torso_yaw2 * 0.32))
			_rot_bone_char_axis("mixamorig:Spine2", Vector3.UP, deg_to_rad(torso_yaw2 * 0.48))
			_rot_bone_char_axis("mixamorig:Spine2", Vector3.RIGHT, deg_to_rad(6.5 * sin(strike_u * PI)))
			_rot_bone_char_axis("mixamorig:RightShoulder", Vector3.UP, deg_to_rad(lerpf(12.0, -16.0, strike_u)))

			var arm_start2: Vector3 = Vector3(0.32 + coil * 0.10, -0.14, 0.88)
			var arm_end2: Vector3 = Vector3(-0.72 - settle_ring * 0.05, -0.08, 0.66)
			var fore_start2: Vector3 = Vector3(0.54 + coil * 0.12, -0.06, 0.82)
			var fore_end2: Vector3 = Vector3(-0.82 - settle_ring * 0.06, -0.04, 0.56)
			var blade_start2: Vector3 = Vector3(0.74, 0.06, 0.66)
			var blade_end2: Vector3 = Vector3(-0.84 - settle_ring * 0.08, 0.10, 0.53)

			var arm_d2: Vector3 = _slerp_dir3(arm_start2, arm_end2, strike_u)
			var fore_d2: Vector3 = _slerp_dir3(fore_start2, fore_end2, strike_u)
			var blade_d2: Vector3 = _slerp_dir3(blade_start2, blade_end2, strike_u)
			if state == "slash" and recover_u > 0.001:
				arm_d2 = _slerp_dir3(arm_d2, Vector3(-0.42, -0.26, 0.45), recover_u)
				fore_d2 = _slerp_dir3(fore_d2, Vector3(-0.18, -0.10, 0.94), recover_u)
				blade_d2 = _slerp_dir3(blade_d2, Vector3(-0.04, 0.02, 0.99), recover_u)

			blade_d2 = _step_sword_spring(blade_d2, combat_delta)
			_aim_limb_char("mixamorig:RightArm", arm_d2, Vector3(-0.22, -0.90, 0.25), 0.93)
			_aim_limb_char("mixamorig:RightForeArm", fore_d2, Vector3(-0.22, -0.92, 0.25), 0.94)
			_aim_sword_hand_char(blade_d2, Vector3(0.0, -0.94, 0.32).lerp(Vector3(0.90, 0.32, 0.10), recover_u), 0.96)

			var l_sweep2: Vector3 = _slerp_dir3(Vector3(0.65, -0.25, -0.45), Vector3(0.28, -0.10, 0.88), strike_u)
			_aim_limb_char("mixamorig:LeftArm", l_sweep2, Vector3(-0.80, 0.35, 0.35), 0.82)
			_aim_limb_char("mixamorig:LeftForeArm", _slerp_dir3(Vector3(0.55, -0.10, -0.35), Vector3(-0.12, 0.28, 0.90), strike_u), Vector3(-0.85, 0.30, 0.20), 0.82)
			_apply_left_hand_sword_finger_mudra(0.95)

		else:
			# 三式·青松贯日突刺：收剑抱腰蓄劲 -> 拧腰送肩笔直刺出三尺青锋 -> 左手后掠长虹剑指 -> 提腕回蓄第一式
			var torso_yaw3: float = lerpf(-22.0, -10.0, strike_u) * (1.0 - recover_u * 0.4)
			var torso_lean3: float = lerpf(-3.0, 12.0, strike_u) * (1.0 - recover_u * 0.65)
			_rot_bone_char_axis("mixamorig:Hips", Vector3.UP, deg_to_rad(torso_yaw3 * 0.35))
			_rot_bone_char_axis("mixamorig:Spine1", Vector3.UP, deg_to_rad(-torso_yaw3 * 0.25))
			_rot_bone_char_axis("mixamorig:Spine2", Vector3.UP, deg_to_rad(-torso_yaw3 * 0.65))
			_rot_bone_char_axis("mixamorig:Spine2", Vector3.RIGHT, deg_to_rad(torso_lean3))
			_rot_bone_char_axis("mixamorig:RightShoulder", Vector3.UP, deg_to_rad(lerpf(-14.0, 18.0, strike_u)))

			var arm_start3: Vector3 = Vector3(-0.44, -0.28, 0.42 - coil * 0.16)
			var arm_end3: Vector3 = Vector3(0.08, 0.04 + settle_ring * 0.03, 0.995)
			var fore_start3: Vector3 = Vector3(-0.18, -0.10, 0.94)
			var fore_end3: Vector3 = Vector3(0.12, 0.05 + settle_ring * 0.04, 0.991)
			var blade_start3: Vector3 = Vector3(-0.04, 0.02, 0.998)
			var blade_end3: Vector3 = Vector3(0.15, 0.06 + settle_ring * 0.05, 0.987)

			var arm_d3: Vector3 = _slerp_dir3(arm_start3, arm_end3, strike_u)
			var fore_d3: Vector3 = _slerp_dir3(fore_start3, fore_end3, strike_u)
			var blade_d3: Vector3 = _slerp_dir3(blade_start3, blade_end3, strike_u)
			if state == "slash" and recover_u > 0.001:
				arm_d3 = _slerp_dir3(arm_d3, Vector3(-0.52, 0.34, 0.52), recover_u)
				fore_d3 = _slerp_dir3(fore_d3, Vector3(-0.24, 0.52, 0.74), recover_u)
				blade_d3 = _slerp_dir3(blade_d3, Vector3(-0.22, 0.72, 0.65), recover_u)

			blade_d3 = _step_sword_spring(blade_d3, combat_delta)
			_aim_limb_char("mixamorig:RightArm", arm_d3, Vector3(0.88, 0.35, 0.12), 0.95)
			_aim_limb_char("mixamorig:RightForeArm", fore_d3, Vector3(0.90, 0.35, 0.10), 0.95)
			_aim_sword_hand_char(blade_d3, Vector3(0.92, 0.36, -0.05).lerp(Vector3(0.45, 0.82, -0.30), recover_u), 0.97)

			var l_sweep3: Vector3 = _slerp_dir3(Vector3(0.28, -0.10, 0.85), Vector3(0.68, -0.22, -0.68), strike_u)
			if state == "slash" and recover_u > 0.001:
				l_sweep3 = _slerp_dir3(l_sweep3, Vector3(0.38, -0.30, 0.65), recover_u)
			_aim_limb_char("mixamorig:LeftArm", l_sweep3, Vector3(-0.5, 0.55, 0.5), 0.88)
			_aim_limb_char("mixamorig:LeftForeArm", _slerp_dir3(Vector3(0.05, 0.22, 0.88), Vector3(0.74, -0.14, -0.65), strike_u * (1.0 - recover_u)), Vector3(-0.5, 0.55, 0.5), 0.86)
			_apply_left_hand_sword_finger_mudra(0.95)

		# Keep head stabilized toward forward target despite vigorous torso rotation!
		_rot_bone_char_axis("mixamorig:Neck", Vector3.UP, deg_to_rad(-4.0 * sin(strike_u * PI)))

	elif state == "cast_loop" or state == "cast_release":
		var lift: float = 1.0 if state == "cast_release" else (0.78 + 0.12 * sin(anim_t * 5.5))
		_aim_limb_char("mixamorig:LeftArm", Vector3(0.32, 0.15 * lift, 0.92), Vector3(-0.85, 0.35, 0.25), 0.88)
		_aim_limb_char("mixamorig:LeftForeArm", Vector3(-0.10, 0.55 * lift, 0.82), Vector3(-0.85, 0.25, -0.20), 0.88)
		_apply_left_hand_sword_finger_mudra(1.0)
	elif state == "hit":
		_rot_bone_char_axis("mixamorig:Spine1", Vector3.RIGHT, deg_to_rad(-11.0))
		_rot_bone_char_axis("mixamorig:Spine2", Vector3.UP, deg_to_rad(-10.0))
	elif state == "down":
		var b_hips: int = _bidx("mixamorig:Hips")
		if b_hips >= 0:
			var hp: Vector3 = skeleton.get_bone_pose_position(b_hips)
			skeleton.set_bone_pose_position(b_hips, Vector3(hp.x, hp.y * 0.58, hp.z))
		_rot_bone_local("mixamorig:LeftUpLeg", Quaternion.from_euler(Vector3(0.0, 0.0, 0.95)))
		_rot_bone_local("mixamorig:LeftLeg", Quaternion.from_euler(Vector3(0.0, 0.0, -1.15)))
		_rot_bone_local("mixamorig:RightUpLeg", Quaternion.from_euler(Vector3(0.0, 0.0, -0.35)))
		_rot_bone_local("mixamorig:RightLeg", Quaternion.from_euler(Vector3(0.0, 0.0, -1.20)))


func _apply_head_neck_gaze(state: String, life_t: float, combat_delta: float) -> void:
	var b_neck: int = _bidx("mixamorig:Neck")
	var b_head: int = _bidx("mixamorig:Head")
	if b_neck < 0 or b_head < 0:
		return

	var target_yaw_add: float = 0.0
	var target_pitch_add: float = 0.0
	var eye_lead_yaw: float = 0.0
	var eye_lead_pitch: float = 0.0

	if has_gaze_target and is_inside_tree() and state != "down" and state != "hit":
		var head_w: Transform3D = skeleton.global_transform * skeleton.get_bone_global_pose(b_head)
		var to_tgt_w: Vector3 = gaze_target_world - head_w.origin
		if to_tgt_w.length_squared() > 0.04:
			var local_dir: Vector3 = (global_transform.basis.orthonormalized().inverse() * to_tgt_w).normalized()
			var raw_yaw: float = atan2(local_dir.x, local_dir.z)
			var raw_pitch: float = asin(clampf(local_dir.y, -0.8, 0.8))
			if absf(raw_yaw) < deg_to_rad(110.0):
				var gaze_atten: float = 0.45 if (state == "slash" or state.begins_with("attack")) else 1.0
				target_yaw_add = clampf(raw_yaw, deg_to_rad(-36.0), deg_to_rad(36.0)) * gaze_atten
				target_pitch_add = clampf(raw_pitch, deg_to_rad(-16.0), deg_to_rad(18.0)) * gaze_atten
				eye_lead_yaw = clampf(raw_yaw - _cur_gaze_yaw * 0.72, deg_to_rad(-24.0), deg_to_rad(24.0))
				eye_lead_pitch = clampf(raw_pitch - _cur_gaze_pitch * 0.72, deg_to_rad(-14.0), deg_to_rad(14.0))

	if force_instant_pose:
		_cur_gaze_yaw = target_yaw_add
		_cur_gaze_pitch = target_pitch_add
	elif combat_delta > 0.00001:
		var head_rate: float = 1.0 - exp(-combat_delta * 7.5)
		_cur_gaze_yaw = lerpf(_cur_gaze_yaw, target_yaw_add, head_rate)
		_cur_gaze_pitch = lerpf(_cur_gaze_pitch, target_pitch_add, head_rate)
	elif not has_gaze_target:
		_cur_gaze_yaw = 0.0
		_cur_gaze_pitch = 0.0

	if absf(_cur_gaze_yaw) > 0.0008 or absf(_cur_gaze_pitch) > 0.0008:
		_rot_bone_char_axis("mixamorig:Neck", Vector3.UP, _cur_gaze_yaw * 0.35)
		_rot_bone_char_axis("mixamorig:Neck", Vector3.RIGHT, -_cur_gaze_pitch * 0.35)
		_rot_bone_char_axis("mixamorig:Head", Vector3.UP, _cur_gaze_yaw * 0.65)
		_rot_bone_char_axis("mixamorig:Head", Vector3.RIGHT, -_cur_gaze_pitch * 0.65)

	# Physiological ocular micro-saccades (subtle fixation shifts every ~2.2s so eyes feel genuinely alive!)
	var sac_slot: float = floor(life_t / 2.25)
	var sac_blend: float = smoothstep(0.0, 0.08, fposmod(life_t, 2.25))
	var sx_prev: float = sin(sac_slot * 12.9898) * 0.00048
	var sx_curr: float = sin((sac_slot + 1.0) * 12.9898) * 0.00048
	var sy_prev: float = cos(sac_slot * 78.233) * 0.00024
	var sy_curr: float = cos((sac_slot + 1.0) * 78.233) * 0.00024
	var saccade_xy: Vector2 = Vector2(lerpf(sx_prev, sx_curr, sac_blend), lerpf(sy_prev, sy_curr, sac_blend))

	var tgt_eye_xy: Vector2 = Vector2(
		clampf((eye_lead_yaw / deg_to_rad(24.0)) * 0.0020 + saccade_xy.x, -0.0023, 0.0023),
		clampf((eye_lead_pitch / deg_to_rad(14.0)) * 0.0010 + saccade_xy.y, -0.0011, 0.0011)
	)
	if force_instant_pose:
		_cur_eye_gaze_xy = tgt_eye_xy
	elif combat_delta > 0.00001:
		var eye_rate: float = 1.0 - exp(-combat_delta * 20.0)
		_cur_eye_gaze_xy = _cur_eye_gaze_xy.lerp(tgt_eye_xy, eye_rate)


func _blend_skeleton_pose(combat_delta: float) -> void:
	var bcount: int = skeleton.get_bone_count()
	if _smoothed_rots.size() != bcount:
		_smoothed_rots.resize(bcount)
		_pose_initialized = false

	var b_hips: int = _bidx("mixamorig:Hips")
	var tgt_hips_pos: Vector3 = skeleton.get_bone_pose_position(b_hips) if b_hips >= 0 else Vector3.ZERO

	if not _pose_initialized or force_instant_pose:
		for bi: int in range(bcount):
			_smoothed_rots[bi] = skeleton.get_bone_pose_rotation(bi)
		_smoothed_hips_pos = tgt_hips_pos
		_pose_initialized = true
		return

	if combat_delta <= 0.000001:
		for bi: int in range(bcount):
			skeleton.set_bone_pose_rotation(bi, _smoothed_rots[bi])
		if b_hips >= 0:
			skeleton.set_bone_pose_position(b_hips, _smoothed_hips_pos)
		return

	var blend_speed: float = 11.5 if _crossfade_timer > 0.0 else 24.0
	var alpha: float = 1.0 - exp(-combat_delta * blend_speed)
	for bi: int in range(bcount):
		var tgt_q: Quaternion = skeleton.get_bone_pose_rotation(bi)
		var sm_q: Quaternion = _smoothed_rots[bi].slerp(tgt_q, alpha).normalized()
		_smoothed_rots[bi] = sm_q
		skeleton.set_bone_pose_rotation(bi, sm_q)

	if b_hips >= 0:
		_smoothed_hips_pos = _smoothed_hips_pos.lerp(tgt_hips_pos, alpha)
		skeleton.set_bone_pose_position(b_hips, _smoothed_hips_pos)


func _compute_natural_blink(state: String, anim_t: float, life_t: float) -> float:
	# Suppress blink right during strike release so his martial glare stays razor-sharp
	if state == "attack_1" or state == "attack_2":
		return 0.0
	var cyc: float = fposmod(life_t + 1.85, 4.40)
	var blink_v: float = 0.0
	# Asymmetric human eyelid curve: fast 0.048s close, gentle 0.102s reopen
	if cyc < 0.048:
		blink_v = smoothstep(0.0, 0.048, cyc)
	elif cyc < 0.150:
		blink_v = 1.0 - smoothstep(0.048, 0.150, cyc)
	else:
		# Occasional natural double-blink every 3rd cycle (~13.2s)
		var slot3: int = int(floor((life_t + 1.85) / 4.40)) % 3
		if slot3 == 2 and cyc >= 0.24 and cyc < 0.38:
			if cyc < 0.285:
				blink_v = smoothstep(0.24, 0.285, cyc) * 0.92
			else:
				blink_v = (1.0 - smoothstep(0.285, 0.38, cyc)) * 0.92
	# Keep deterministic static QA frames at t=0.0 open-eyed unless anim_t explicitly lands on blink
	if force_instant_pose and absf(anim_t) < 0.001:
		return 0.0
	return blink_v


func _update_facial_expressions_and_eyes(
	state: String,
	anim_t: float,
	life_t: float,
	combat_delta: float,
	peaceful_sheathed: bool
) -> void:
	var breath_open: float = maxf(0.0, sin(life_t * 1.72)) * 0.08
	var tgt_brow: float = 0.0
	var tgt_focus: float = 0.0
	var tgt_smile: float = 0.0
	var tgt_jaw: float = breath_open

	if expression_preset == "calm":
		tgt_brow = -0.16 + 0.07 * sin(life_t * 0.85)
		tgt_focus = 0.04
		tgt_smile = 0.18 + 0.05 * sin(life_t * 0.65)
		tgt_jaw = breath_open
	elif expression_preset == "focus":
		tgt_brow = 0.42 + 0.06 * sin(life_t * 1.1)
		tgt_focus = 0.45
		tgt_smile = 0.0
		tgt_jaw = breath_open * 0.7
	elif expression_preset == "fierce":
		tgt_brow = 0.92
		tgt_focus = 0.68
		tgt_smile = 0.0
		tgt_jaw = 0.36 + 0.10 * sin(life_t * 2.8)
	elif expression_preset == "smile":
		tgt_brow = -0.24
		tgt_focus = 0.12
		tgt_smile = 0.82 + 0.06 * sin(life_t * 0.9)
		tgt_jaw = 0.10 + breath_open
	else:
		# "auto": organic state-reactive Wuxia demeanor
		if state == "slash" or state.begins_with("attack"):
			var p_s: float = fposmod(anim_t / 0.70, 1.0) if state == "slash" else clampf(anim_t / 0.38, 0.0, 1.0)
			var strike_peak: float = sin(clampf((p_s - 0.12) / 0.55, 0.0, 1.0) * PI)
			tgt_brow = 0.72 + 0.24 * strike_peak
			tgt_focus = 0.55 + 0.20 * strike_peak
			tgt_smile = 0.0
			tgt_jaw = 0.16 + 0.38 * strike_peak
		elif state == "hit" or state == "down":
			tgt_brow = 0.90
			tgt_focus = 0.75
			tgt_jaw = 0.38
		elif state == "run" or state == "dash":
			tgt_brow = 0.36 if not peaceful_sheathed else 0.18
			tgt_focus = 0.38 if not peaceful_sheathed else 0.20
			tgt_jaw = 0.16 + 0.08 * sin(life_t * 5.0)
		elif state == "walk":
			tgt_brow = 0.24 if not peaceful_sheathed else -0.05
			tgt_focus = 0.26 if not peaceful_sheathed else 0.06
			tgt_smile = 0.0 if not peaceful_sheathed else 0.14
			tgt_jaw = breath_open
		else:
			if peaceful_sheathed:
				tgt_brow = -0.10 + 0.08 * sin(life_t * 0.75)
				tgt_focus = 0.05
				tgt_smile = 0.20 + 0.06 * sin(life_t * 0.58)
				tgt_jaw = breath_open
			else:
				tgt_brow = 0.30 + 0.06 * sin(life_t * 0.95)
				tgt_focus = 0.34
				tgt_smile = 0.03
				tgt_jaw = breath_open * 0.8

	if force_instant_pose:
		_cur_expr_brow = tgt_brow
		_cur_expr_focus = tgt_focus
		_cur_expr_smile = tgt_smile
		_cur_jaw_open = tgt_jaw
	elif combat_delta > 0.00001:
		var erate: float = 1.0 - exp(-combat_delta * 8.5)
		_cur_expr_brow = lerpf(_cur_expr_brow, tgt_brow, erate)
		_cur_expr_focus = lerpf(_cur_expr_focus, tgt_focus, erate)
		_cur_expr_smile = lerpf(_cur_expr_smile, tgt_smile, erate)
		_cur_jaw_open = lerpf(_cur_jaw_open, tgt_jaw, erate)


func _sync_shader_uniforms(
	sway_phase: float,
	sway_amp: float,
	blink_val: float,
	hit_flash_val: float,
	alpha_val: float,
	occluded_val: float
) -> void:
	var head_pos_w: Vector3 = Vector3(0.0, 1.59, 0.04)
	var head_fwd_w: Vector3 = Vector3(0.0, 0.0, 1.0)
	var head_up_w: Vector3 = Vector3(0.0, 1.0, 0.0)
	var head_right_w: Vector3 = Vector3(-1.0, 0.0, 0.0)
	var head_skin_xf: Transform3D = Transform3D.IDENTITY
	var head_inv_skin_xf: Transform3D = Transform3D.IDENTITY

	var b_head: int = _bidx("mixamorig:Head")
	if b_head >= 0:
		head_skin_xf = skeleton.get_bone_global_pose(b_head) * skeleton.get_bone_global_rest(b_head).affine_inverse()
		head_inv_skin_xf = head_skin_xf.affine_inverse()
		if is_inside_tree():
			var h_pose_w: Transform3D = skeleton.global_transform * skeleton.get_bone_global_pose(b_head)
			# True symmetric character-aligned head world basis (cancels Mixamo 7.6° rest bone roll!)
			var sym_w_basis: Basis = (skeleton.global_transform.basis * head_skin_xf.basis).orthonormalized()
			head_fwd_w = sym_w_basis.z.normalized()
			head_up_w = sym_w_basis.y.normalized()
			head_right_w = (-sym_w_basis.x).normalized()
			head_pos_w = h_pose_w.origin + head_up_w * 0.032 + head_fwd_w * 0.035

	if character_mat != null:
		character_mat.set_shader_parameter("head_center_world", head_pos_w)
		character_mat.set_shader_parameter("head_forward_world", head_fwd_w)
		character_mat.set_shader_parameter("head_up_world", head_up_w)
		character_mat.set_shader_parameter("head_right_world", head_right_w)
		character_mat.set_shader_parameter("head_inv_skin_mat", Projection(head_inv_skin_xf))
		character_mat.set_shader_parameter("head_skin_basis", head_skin_xf.basis)
		character_mat.set_shader_parameter("sway_phase", sway_phase)
		character_mat.set_shader_parameter("sway_amp", sway_amp)
		character_mat.set_shader_parameter("sway_turn_lag", _turn_lag)
		character_mat.set_shader_parameter("blink_amount", blink_val)
		character_mat.set_shader_parameter("expr_brow", _cur_expr_brow)
		character_mat.set_shader_parameter("expr_focus", _cur_expr_focus)
		character_mat.set_shader_parameter("expr_smile", _cur_expr_smile)
		character_mat.set_shader_parameter("jaw_open", _cur_jaw_open)
		character_mat.set_shader_parameter("eye_gaze_xy", _cur_eye_gaze_xy)
		character_mat.set_shader_parameter("hit_flash", hit_flash_val)
		character_mat.set_shader_parameter("alpha_mul", alpha_val)
		character_mat.set_shader_parameter("occlusion_tint", occluded_val)

	if outline_mat != null:
		outline_mat.set_shader_parameter("head_center_world", head_pos_w)
		outline_mat.set_shader_parameter("head_forward_world", head_fwd_w)
		outline_mat.set_shader_parameter("sway_phase", sway_phase)
		outline_mat.set_shader_parameter("sway_amp", sway_amp)
		outline_mat.set_shader_parameter("sway_turn_lag", _turn_lag)
		outline_mat.set_shader_parameter("alpha_mul", alpha_val)

	for sm: ShaderMaterial in extra_actor_mats:
		if sm != null:
			sm.set_shader_parameter("hit_flash", hit_flash_val)
			sm.set_shader_parameter("alpha_mul", alpha_val)
			sm.set_shader_parameter("occlusion_tint", occluded_val)
	for om: ShaderMaterial in extra_outline_mats:
		if om != null:
			om.set_shader_parameter("alpha_mul", alpha_val)
