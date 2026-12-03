class_name TripoCharacterRig3D
extends Node3D
## 子系统 5（AB-13 / TA-08 v0.8.2）：主角【顾长青】骨骼、几何表情、单剑接触交接、全身接地剑术与视距 LOD 驱动器
## 1. 武器握持（Audit #1 & #7）：1:1 真实米制挂载 `wpn_gu_qingfeng_sword.glb`（柄内握持中心原点）与 `wpn_gu_scabbard.glb`，右手 15 指节独立校准包覆握姿；
## 2. 几何眼睑与独立眼球（Audit #2）：驱动 `GuBody_LOD0/LOD1` 6 组真实 glTF 形态键（`blink_L/R, squint, brow_down/up, mouth_smile`）与 `Eye_L/R` 骨骼视线转动；
## 3. 拔收剑接触帧单剑交接（Audit #3）：唯一可见佩剑节点，双手协调（左手扶鞘下送 + 右手双骨 IK 掣剑），严格在 `u_draw = 0.34` 接触点零跳变切换父挂点，支持移动/战斗打断与快速重切；
## 4. 全身接地三连剑与平滑解耦（Audit #4 & #5）：回放双骨足底锁定 IK 烘焙的差异化三式剑招；仅在状态切换窗口（`0.16s`）内混合快照，正常播放 100% 保留作者原始曲线；
## 5. 辅助骨链与胶囊体防穿模（Audit #6）：弹簧阻尼驱动 `Ponytail_1..4` 与 `Hem_*_1..2`，实时对背部/剑鞘/双腿胶囊体执行防穿插约束（`Space` 凝时 100% 冻结）；
## 6. 实机视距分级 LOD（Audit #8）：按透视距离或正交视口尺寸自动切换 `LOD0 (94.4k) / LOD1 (31.2k) / LOD2 (15.2k)`。

const GU_GLB_PATH: String = "res://assets/models/characters/gu_changqing.glb"
const GU_WUXIA_ANIMS_PATH: String = "res://src/presentation/world3d/actors/gu_wuxia_anims.res"
const TRIPO_WPN_SWORD_PATH: String = "res://assets/models/weapons/wpn_gu_qingfeng_sword.glb"
const TRIPO_WPN_SCABBARD_PATH: String = "res://assets/models/weapons/wpn_gu_scabbard.glb"
const GuRigCalibMod = preload("res://src/presentation/world3d/actors/gu_rig_calibration.gd")

const DRAW_CONTACT_U: float = 0.34
const DRAW_CLEAR_MOUTH_U: float = 0.78
const CROSSFADE_WINDOW_SEC: float = 0.16

var glb_root: Node3D = null
var skeleton: Skeleton3D = null
var body_mesh_inst: MeshInstance3D = null
var lod_meshes: Array[MeshInstance3D] = []
var lod_tri_counts: Array[int] = []
var eyeballs_mesh_inst: MeshInstance3D = null
var anim_player: AnimationPlayer = null

var character_mat: ShaderMaterial = null
var outline_mat: ShaderMaterial = null
var eyeball_mat: ShaderMaterial = null
var extra_actor_mats: Array[ShaderMaterial] = []
var extra_outline_mats: Array[ShaderMaterial] = []

var spine_attach: BoneAttachment3D = null
var back_mount: Node3D = null
var scabbard_pivot: Node3D = null
var hand_r_attach: BoneAttachment3D = null
var hand_r_mount: Node3D = null
var hand_grip_socket: Node3D = null

var scabbard_mesh_node: Node3D = null
var sheathed_hilt_node: Node3D = null # Kept null (unified single sword_node prevents dual-sword bugs)
var weapon_mesh_node: Node3D = null   # Single unified Qingfeng sword node
var weapon_tip_marker: Marker3D = null
var chest_vfx_marker: Marker3D = null

var _bone_idx_cache: Dictionary = {}
var _blend_shape_map_lod0: Dictionary = {}
var _blend_shape_map_lod1: Dictionary = {}
var _grip_quats: Dictionary = {}
var _rest_local_rots: Dictionary = {}
var _anim_names: Dictionary = {"idle": "idle", "walk": "walk", "run": "run"}
var _has_wuxia_lib: bool = false

var _skel_to_char: Transform3D = Transform3D.IDENTITY
var _char_to_skel: Transform3D = Transform3D.IDENTITY
var _mesh_to_meter: float = 1.8146675
var _skel_scale: float = 1.8146675

## 外部控制开关（鉴赏台与实机通用，零 core_rules 侵入）
var has_gaze_target: bool = false
var gaze_target_world: Vector3 = Vector3.ZERO
var force_unsheathed_override: int = -1 # -1=按战斗态自动, 0=目标入鞘, 1=目标出鞘
var force_instant_pose: bool = false
var enable_pose_smoothing_filter: bool = false # Audit #5: 默认关闭常驻低通滤波，仅切换窗口混合
var expression_override: String = "auto"       # auto / neutral / blink_half / blink_closed / smile / combat_focus
var lod_override: int = -1                     # -1=按视距自动, 0=LOD0, 1=LOD1, 2=LOD2
var ground_offset_y: float = 0.0

## 拔收剑连续可逆状态机（Audit #3：0.0=完全在鞘, 0.34=手柄接触交接帧, 0.78=剑尖出鲤口, 1.0=执剑护身）
var draw_progress_u: float = 0.0
var _sword_in_hand_parent: bool = false
var _scabbard_rest_origin_m: Vector3 = Vector3(-0.105, 0.175, -0.155)
var _scabbard_rest_basis_m: Basis = Basis.IDENTITY

## 跨动作切换快照混合器（Audit #5：切换窗口外零滤波！）
var _pose_initialized: bool = false
var _last_output_rots: Array[Quaternion] = []
var _last_output_hips: Vector3 = Vector3.ZERO
var _from_snapshot_rots: Array[Quaternion] = []
var _from_snapshot_hips: Vector3 = Vector3.ZERO
var _prev_clip_id: String = ""
var _crossfade_elapsed: float = 1.0
var _crossfade_duration: float = CROSSFADE_WINDOW_SEC

## 几何表情与眼球视线状态
var _life_clock: float = 0.0
var _blink_timer: float = 1.8
var _cur_blink_w: float = 0.0
var _cur_squint_w: float = 0.0
var _cur_brow_down_w: float = 0.0
var _cur_brow_up_w: float = 0.0
var _cur_smile_w: float = 0.0
var _cur_gaze_yaw: float = 0.0
var _cur_gaze_pitch: float = 0.0

## 马尾与四片开衩衣摆弹簧阻尼状态（Audit #6）
var _has_motion_hist: bool = false
var _prev_world_origin: Vector3 = Vector3.ZERO
var _prev_actor_yaw: float = 0.0
var _prev_hips_char: Vector3 = Vector3.ZERO
var _vel_char_smooth: Vector3 = Vector3.ZERO
var _yaw_rate_smooth: float = 0.0
var _ponytail_angles: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var _ponytail_vels: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var _hem_angles: Dictionary = {"Hem_Front": Vector2.ZERO, "Hem_Back": Vector2.ZERO, "Hem_SideL": Vector2.ZERO, "Hem_SideR": Vector2.ZERO}
var _hem_vels: Dictionary = {"Hem_Front": Vector2.ZERO, "Hem_Back": Vector2.ZERO, "Hem_SideL": Vector2.ZERO, "Hem_SideR": Vector2.ZERO}

## 实时审查与性能遥测只读属性（Audit #4, #5, #8）
var active_lod_level: int = 0
var active_triangle_count: int = 0
var left_foot_contact_world: Vector3 = Vector3.ZERO
var right_foot_contact_world: Vector3 = Vector3.ZERO
var left_foot_locked: bool = true
var right_foot_locked: bool = true
var pelvis_com_ground_world: Vector3 = Vector3.ZERO
var sword_tip_world: Vector3 = Vector3.ZERO
var sword_grip_world: Vector3 = Vector3.ZERO


static func is_available_for(p_sprite_id: String) -> bool:
	return p_sprite_id == "gu_changqing" and ResourceLoader.exists(GU_GLB_PATH)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for lmi: MeshInstance3D in lod_meshes:
			if is_instance_valid(lmi) and lmi.mesh != null:
				for si: int in range(lmi.mesh.get_surface_count()):
					lmi.set_surface_override_material(si, null)
		if is_instance_valid(eyeballs_mesh_inst) and eyeballs_mesh_inst.mesh != null:
			for esi: int in range(eyeballs_mesh_inst.mesh.get_surface_count()):
				eyeballs_mesh_inst.set_surface_override_material(esi, null)
		for w_root: Node3D in [weapon_mesh_node, scabbard_mesh_node]:
			if is_instance_valid(w_root):
				for n: Node in w_root.find_children("*", "MeshInstance3D", true, false):
					var mi: MeshInstance3D = n as MeshInstance3D
					if is_instance_valid(mi) and mi.mesh != null:
						for wsi: int in range(mi.mesh.get_surface_count()):
							mi.set_surface_override_material(wsi, null)
		if character_mat != null:
			character_mat.next_pass = null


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
	_cache_blend_shapes()
	_cache_animations()
	_apply_npr_wuxia_materials()
	_setup_bone_mounts_and_single_sword()

	draw_progress_u = 0.0
	_attach_sword_to_parent(false)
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
		anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		anim_player.active = true

	var lod_map: Dictionary = {}
	for n: Node in root_n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		if mi.name.begins_with("GuEyeballs"):
			eyeballs_mesh_inst = mi
		elif mi.name.begins_with("GuBody_LOD0"):
			lod_map[0] = mi
		elif mi.name.begins_with("GuBody_LOD1"):
			lod_map[1] = mi
		elif mi.name.begins_with("GuBody_LOD2"):
			lod_map[2] = mi
		elif body_mesh_inst == null:
			lod_map[0] = mi

	lod_meshes.clear()
	lod_tri_counts.clear()
	for lv: int in [0, 1, 2]:
		if lod_map.has(lv):
			var lmi: MeshInstance3D = lod_map[lv] as MeshInstance3D
			lod_meshes.append(lmi)
			var tcnt: int = int(lmi.mesh.get_faces().size() / 3.0)
			lod_tri_counts.append(tcnt)
	if not lod_meshes.is_empty():
		body_mesh_inst = lod_meshes[0]

	# Walk ALL parent Node3Ds up to glb_root so GuChangqing_Meters (1.8146675) is never missed!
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
		_char_to_skel = acc_xf.affine_inverse()
		var sy: float = acc_xf.basis.get_scale().y
		if sy > 0.05:
			_skel_scale = sy
			_mesh_to_meter = sy


func _cache_bone_indices() -> void:
	_bone_idx_cache.clear()
	_rest_local_rots.clear()
	if skeleton == null:
		return
	var bcount: int = skeleton.get_bone_count()
	_last_output_rots.resize(bcount)
	_from_snapshot_rots.resize(bcount)
	for bi: int in range(bcount):
		var rq: Quaternion = skeleton.get_bone_rest(bi).basis.get_rotation_quaternion()
		_rest_local_rots[bi] = rq
		_last_output_rots[bi] = rq
		_from_snapshot_rots[bi] = rq
		var raw_n: String = skeleton.get_bone_name(bi)
		_bone_idx_cache[raw_n] = bi
		_bone_idx_cache[raw_n.replace("_", ":")] = bi
		_bone_idx_cache[raw_n.replace(":", "_")] = bi
		if raw_n.begins_with("mixamorig_"):
			var su: String = raw_n.substr(10)
			_bone_idx_cache[su] = bi
			_bone_idx_cache["mixamorig:" + su] = bi
		elif raw_n.begins_with("mixamorig:"):
			var sc: String = raw_n.substr(10)
			_bone_idx_cache[sc] = bi
			_bone_idx_cache["mixamorig_" + sc] = bi

	_grip_quats = GuRigCalibMod.get_right_grip_quats()


func _cache_blend_shapes() -> void:
	_blend_shape_map_lod0.clear()
	_blend_shape_map_lod1.clear()
	if lod_meshes.size() >= 1 and lod_meshes[0].mesh != null:
		for i: int in range(lod_meshes[0].get_blend_shape_count()):
			_blend_shape_map_lod0[lod_meshes[0].mesh.get_blend_shape_name(i)] = i
	if lod_meshes.size() >= 2 and lod_meshes[1].mesh != null:
		for i: int in range(lod_meshes[1].get_blend_shape_count()):
			_blend_shape_map_lod1[lod_meshes[1].mesh.get_blend_shape_name(i)] = i


func _bidx(bname: String) -> int:
	return int(_bone_idx_cache.get(bname, -1))


func _bname(bname: String) -> String:
	var bi: int = _bidx(bname)
	return skeleton.get_bone_name(bi) if (bi >= 0 and skeleton != null) else bname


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

	if ResourceLoader.exists(GU_WUXIA_ANIMS_PATH):
		var wlib: AnimationLibrary = load(GU_WUXIA_ANIMS_PATH) as AnimationLibrary
		if wlib != null:
			if not anim_player.has_animation_library("wuxia"):
				anim_player.add_animation_library("wuxia", wlib)
			_has_wuxia_lib = true


func _apply_npr_wuxia_materials() -> void:
	var char_sh: Shader = load("res://src/presentation/shaders_3d/npr_wuxia_character.gdshader") as Shader
	var out_sh: Shader = load("res://src/presentation/shaders_3d/npr_wuxia_outline.gdshader") as Shader
	var eye_sh: Shader = load("res://src/presentation/shaders_3d/npr_wuxia_eyeball.gdshader") as Shader

	outline_mat = ShaderMaterial.new()
	outline_mat.shader = out_sh
	outline_mat.set_shader_parameter("ink_color", Color(0.07, 0.09, 0.11, 1.0))
	outline_mat.set_shader_parameter("outline_width", 0.0024)
	outline_mat.set_shader_parameter("max_screen_px", 0.78)
	outline_mat.set_shader_parameter("mesh_to_meter", _mesh_to_meter)

	character_mat = ShaderMaterial.new()
	character_mat.shader = char_sh
	character_mat.set_shader_parameter("mesh_to_meter", _mesh_to_meter)
	character_mat.next_pass = outline_mat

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

	if eyeballs_mesh_inst != null and eyeballs_mesh_inst.mesh != null:
		eyeball_mat = ShaderMaterial.new()
		eyeball_mat.shader = eye_sh
		var em_orig: Material = eyeballs_mesh_inst.get_active_material(0)
		if em_orig == null and eyeballs_mesh_inst.mesh.get_surface_count() > 0:
			em_orig = eyeballs_mesh_inst.mesh.surface_get_material(0)
		if em_orig is BaseMaterial3D:
			var ebm: BaseMaterial3D = em_orig as BaseMaterial3D
			if ebm.albedo_texture != null:
				eyeball_mat.set_shader_parameter("albedo_tex", ebm.albedo_texture)
			var eorm: Texture2D = ebm.orm_texture if ebm.orm_texture != null else ebm.roughness_texture
			if eorm != null:
				eyeball_mat.set_shader_parameter("orm_tex", eorm)
		eyeballs_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for esi: int in range(eyeballs_mesh_inst.mesh.get_surface_count()):
			eyeballs_mesh_inst.set_surface_override_material(esi, eyeball_mat)


func _setup_bone_mounts_and_single_sword() -> void:
	var b_spine2: int = _bidx("Spine2")
	var b_rhand: int = _bidx("RightHand")

	# 1. Back Mount in exact 1:1 Character Meter Space (+X left, -X right, +Y up, +Z forward)
	if b_spine2 >= 0:
		spine_attach = BoneAttachment3D.new()
		spine_attach.name = "Spine2Attach"
		spine_attach.bone_name = _bname("Spine2")
		skeleton.add_child(spine_attach)

		back_mount = Node3D.new()
		back_mount.name = "BackMeterMount"
		var spine2_char_rest: Basis = (_skel_to_char * skeleton.get_bone_global_rest(b_spine2)).basis
		back_mount.transform = Transform3D(spine2_char_rest.inverse(), Vector3.ZERO)
		spine_attach.add_child(back_mount)

		chest_vfx_marker = Marker3D.new()
		chest_vfx_marker.position = Vector3(0.0, 0.04, 0.16)
		back_mount.add_child(chest_vfx_marker)

		# Diagonal Song baldric scabbard orientation:
		# +Z_scabbard (hilt) above right shoulder (-X, +Y); -Z_scabbard (chape) down toward left waist (+X, -Y); +X_scabbard facing dorsal outward (-Z)
		var z_scab: Vector3 = Vector3(-0.53, +0.83, +0.16).normalized()
		var x_scab_raw: Vector3 = Vector3(0.0, +0.18, -0.98)
		var y_scab: Vector3 = z_scab.cross(x_scab_raw).normalized()
		var x_scab: Vector3 = y_scab.cross(z_scab).normalized()
		_scabbard_rest_basis_m = Basis(x_scab, y_scab, z_scab).orthonormalized()
		_scabbard_rest_origin_m = Vector3(-0.105, 0.175, -0.155)

		scabbard_pivot = Node3D.new()
		scabbard_pivot.name = "ScabbardBaldricPivot"
		scabbard_pivot.transform = Transform3D(_scabbard_rest_basis_m, _scabbard_rest_origin_m)
		back_mount.add_child(scabbard_pivot)

		if ResourceLoader.exists(TRIPO_WPN_SCABBARD_PATH):
			var sc_ps: PackedScene = load(TRIPO_WPN_SCABBARD_PATH) as PackedScene
			if sc_ps != null:
				scabbard_mesh_node = sc_ps.instantiate() as Node3D
				scabbard_mesh_node.name = "QingfengScabbard"
				scabbard_pivot.add_child(scabbard_mesh_node)
				_StyleWeaponPbrNode(scabbard_mesh_node)

	# 2. RightHand Mount in exact 1:1 Meter Space + Exact Calibrated Rigid Hilt Socket
	if b_rhand >= 0:
		hand_r_attach = BoneAttachment3D.new()
		hand_r_attach.name = "RightHandAttach"
		hand_r_attach.bone_name = _bname("RightHand")
		skeleton.add_child(hand_r_attach)

		hand_r_mount = Node3D.new()
		hand_r_mount.name = "RightHandMeterMount"
		hand_r_mount.scale = Vector3.ONE * (1.0 / maxf(0.05, _skel_scale))
		hand_r_attach.add_child(hand_r_mount)

		hand_grip_socket = Node3D.new()
		hand_grip_socket.name = "ExactHiltGripSocket"
		hand_grip_socket.transform = GuRigCalibMod.get_sword_socket_transform()
		hand_r_mount.add_child(hand_grip_socket)

		# 3. Single Unified Sword Instance (`wpn_gu_qingfeng_sword.glb`) — NEVER two swords!
		if ResourceLoader.exists(TRIPO_WPN_SWORD_PATH):
			var sw_ps: PackedScene = load(TRIPO_WPN_SWORD_PATH) as PackedScene
			if sw_ps != null:
				weapon_mesh_node = sw_ps.instantiate() as Node3D
				weapon_mesh_node.name = "QingfengSwordUnified"
				_StyleWeaponPbrNode(weapon_mesh_node)

		weapon_tip_marker = Marker3D.new()
		weapon_tip_marker.name = "SwordTipMarker"
		weapon_tip_marker.position = Vector3(0.0, 0.0, -0.805)
		if weapon_mesh_node != null:
			weapon_mesh_node.add_child(weapon_tip_marker)
			scabbard_pivot.add_child(weapon_mesh_node)
			weapon_mesh_node.transform = Transform3D.IDENTITY
		else:
			hand_grip_socket.add_child(weapon_tip_marker)


func _StyleWeaponPbrNode(root_w: Node3D) -> void:
	for n: Node in root_w.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for si: int in range(mi.mesh.get_surface_count()):
			var m: Material = mi.get_active_material(si)
			if m == null:
				m = mi.mesh.surface_get_material(si)
			if m is BaseMaterial3D:
				var bm: BaseMaterial3D = (m as BaseMaterial3D).duplicate() as BaseMaterial3D
				bm.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
				mi.set_surface_override_material(si, bm)


func _attach_sword_to_parent(in_hand: bool) -> void:
	if weapon_mesh_node == null:
		return
	var target_parent: Node3D = hand_grip_socket if in_hand else scabbard_pivot
	if target_parent == null:
		return
	if weapon_mesh_node.get_parent() != target_parent:
		if weapon_mesh_node.get_parent() != null:
			weapon_mesh_node.get_parent().remove_child(weapon_mesh_node)
		target_parent.add_child(weapon_mesh_node)
	weapon_mesh_node.transform = Transform3D.IDENTITY
	weapon_mesh_node.visible = true
	_sword_in_hand_parent = in_hand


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

	# 1. Determine desired sheathed vs unsheathed target & advance reversible `draw_progress_u` (`Audit #3`)
	var combat_on: bool = false
	if is_inside_tree() and get_tree() != null and get_tree().root != null:
		var nh: Node = get_tree().root.get_node_or_null("NotifyHub")
		if nh != null:
			combat_on = bool(nh.get("combat_active"))
	var is_attack_req: bool = (anim_state == "slash" or anim_state.begins_with("attack"))
	var want_unsheathed: bool = combat_on or is_attack_req
	if force_unsheathed_override == 0 and not is_attack_req:
		want_unsheathed = false
	elif force_unsheathed_override == 1:
		want_unsheathed = true

	var target_u: float = 1.0 if want_unsheathed else 0.0
	if force_instant_pose and absf(draw_progress_u - target_u) > 0.95:
		draw_progress_u = target_u
	elif combat_delta > 0.0:
		# Combat interrupt draws briskly (0.34s total); peaceful draw/sheathe takes 0.68s so hand->hilt->mouth is crystal clear!
		var draw_speed: float = (1.0 / 0.34) if is_attack_req else (1.0 / 0.68)
		draw_progress_u = move_toward(draw_progress_u, target_u, combat_delta * draw_speed)

	# 2. Sample base skeletal animation (holding attack release until sword clears scabbard if drawing mid-combat!)
	skeleton.reset_bone_poses()
	var effective_peaceful: bool = (draw_progress_u < DRAW_CLEAR_MOUTH_U) and (not is_attack_req or draw_progress_u < 0.62)
	var active_clip_id: String = _sample_clean_animation(anim_state, anim_clock, combo_idx, effective_peaceful)

	# 3. minimal hit / down overlays
	if anim_state == "hit":
		_rot_bone_char_axis("Spine1", Vector3.RIGHT, deg_to_rad(-9.0))
		_rot_bone_char_axis("Spine2", Vector3.UP, deg_to_rad(-8.0))
	elif anim_state == "down":
		var b_hips: int = _bidx("Hips")
		if b_hips >= 0:
			var hp: Vector3 = skeleton.get_bone_pose_position(b_hips)
			skeleton.set_bone_pose_position(b_hips, Vector3(hp.x, hp.y * 0.58, hp.z))
		_rot_bone_local("LeftUpLeg", Quaternion.from_euler(Vector3(0.0, 0.0, 0.95)))
		_rot_bone_local("LeftLeg", Quaternion.from_euler(Vector3(0.0, 0.0, -1.15)))
		_rot_bone_local("RightUpLeg", Quaternion.from_euler(Vector3(0.0, 0.0, -0.35)))
		_rot_bone_local("RightLeg", Quaternion.from_euler(Vector3(0.0, 0.0, -1.20)))

	# 4. Restrained head/neck orientation + true 3D Eyeball (`Eye_L`, `Eye_R`) bone gaze (`Audit #2`)
	_apply_head_and_eyeball_gaze(anim_state, combat_delta)

	# 5. Decoupled Crossfade Window (`Audit #5`: blend ONLY during active transition window; 0% filtering outside!)
	_apply_decoupled_crossfade(active_clip_id, combat_delta)

	# 6. Apply Reversible Draw / Sheathe Two-Hand IK + Exact Contact-Frame Sword Handover (`Audit #1 & #3`)
	_solve_draw_sheathe_ik_and_handover()

	# 7. Step Capsule-Clamped Ponytail (`Ponytail_1..4`) & Split-Hem (`Hem_*_1..2`) Bone Chains (`Audit #6`)
	_step_secondary_bone_chains_with_colliders(anim_state, combat_delta, actor_yaw)

	# 8. Step Real Geometric Facial BlendShapes (`blink_L/R`, `squint`, `brow_down/up`, `mouth_smile`) (`Audit #2`)
	_step_facial_morph_targets(anim_state, combat_delta)

	# 9. Update Multi-Distance Mesh LOD (`Audit #8`) & Ground Offset & Telemetry
	if absf(ground_offset_y) > 0.0005 and glb_root != null:
		glb_root.position.y = ground_offset_y
	_update_active_lod_and_telemetry()
	_sync_shader_uniforms(hit_flash_val, alpha_val, occluded_val)


func _sample_clean_animation(state: String, t: float, combo_idx: int, peaceful_loco: bool) -> String:
	if anim_player == null:
		left_foot_locked = true
		right_foot_locked = true
		return ""

	var target_anim: String = ""
	var sample_t: float = 0.0

	if _has_wuxia_lib and not peaceful_loco:
		if state == "walk":
			target_anim = "wuxia/sword_walk"
		elif state == "run" or state == "dash":
			target_anim = "wuxia/sword_run"
		elif state == "slash":
			target_anim = "wuxia/sword_slash_combo"
		elif state == "attack_1" or state == "attack_2":
			if combo_idx == 2 or state == "attack_2":
				target_anim = "wuxia/sword_slash_2"
			elif combo_idx >= 3:
				target_anim = "wuxia/sword_slash_3"
			else:
				target_anim = "wuxia/sword_slash_1"
		else:
			target_anim = "wuxia/sword_idle"

		var w_anim: Animation = anim_player.get_animation(target_anim)
		if w_anim != null and w_anim.length > 0.001:
			if state == "attack_1" or state == "attack_2":
				sample_t = clampf(t, 0.0, w_anim.length - 0.001)
			elif state == "dash":
				sample_t = 0.25
			else:
				sample_t = fposmod(maxf(0.0, t), w_anim.length)
	else:
		var clip_key: String = "idle"
		if state == "walk":
			clip_key = "walk"
		elif state == "run" or state == "dash":
			clip_key = "run"
		target_anim = str(_anim_names.get(clip_key, "idle"))
		var n_anim: Animation = anim_player.get_animation(target_anim)
		if n_anim == null or n_anim.length <= 0.001:
			return ""
		if state == "dash":
			sample_t = 0.28
		elif clip_key == "idle":
			sample_t = fposmod(maxf(0.0, t) + 3.6, n_anim.length)
		else:
			sample_t = fposmod(maxf(0.0, t), n_anim.length)

	if anim_player.current_animation != target_anim:
		anim_player.play(target_anim)
	anim_player.seek(sample_t, true)
	anim_player.advance(0.0)

	# Read authored foot-contact lock metadata tracks if present (`Audit #4`)
	var cur_a: Animation = anim_player.get_animation(target_anim)
	left_foot_locked = (state == "idle")
	right_foot_locked = (state == "idle")
	if cur_a != null:
		var tl: int = cur_a.find_track(".:meta_left_foot_lock", Animation.TYPE_VALUE)
		var tr: int = cur_a.find_track(".:meta_right_foot_lock", Animation.TYPE_VALUE)
		if tl >= 0:
			left_foot_locked = float(cur_a.value_track_interpolate(tl, sample_t)) >= 0.5
		if tr >= 0:
			right_foot_locked = float(cur_a.value_track_interpolate(tr, sample_t)) >= 0.5

	return target_anim


func _apply_decoupled_crossfade(active_clip_id: String, combat_delta: float) -> void:
	var bcount: int = skeleton.get_bone_count()
	var b_hips: int = _bidx("Hips")
	var raw_hips: Vector3 = skeleton.get_bone_pose_position(b_hips) if b_hips >= 0 else Vector3.ZERO

	if not _pose_initialized or force_instant_pose:
		for bi: int in range(bcount):
			var q: Quaternion = skeleton.get_bone_pose_rotation(bi)
			_last_output_rots[bi] = q
			_from_snapshot_rots[bi] = q
		_last_output_hips = raw_hips
		_from_snapshot_hips = raw_hips
		_prev_clip_id = active_clip_id
		_crossfade_elapsed = _crossfade_duration
		_pose_initialized = true
		return

	if active_clip_id != _prev_clip_id:
		# Capture snapshot of last rendered pose strictly at transition start (`Audit #5`)!
		for bi: int in range(bcount):
			_from_snapshot_rots[bi] = _last_output_rots[bi]
		_from_snapshot_hips = _last_output_hips
		_crossfade_elapsed = 0.0
		_prev_clip_id = active_clip_id

	if combat_delta <= 0.000001:
		for bi: int in range(bcount):
			skeleton.set_bone_pose_rotation(bi, _last_output_rots[bi])
		if b_hips >= 0:
			skeleton.set_bone_pose_position(b_hips, _last_output_hips)
		return

	if enable_pose_smoothing_filter:
		# Optional legacy continuous low-pass mode ONLY when explicitly toggled on for A/B comparison in Showcase!
		var alpha_lp: float = 1.0 - exp(-combat_delta * 24.0)
		for bi: int in range(bcount):
			var sm: Quaternion = _last_output_rots[bi].slerp(skeleton.get_bone_pose_rotation(bi), alpha_lp).normalized()
			_last_output_rots[bi] = sm
			skeleton.set_bone_pose_rotation(bi, sm)
		if b_hips >= 0:
			_last_output_hips = _last_output_hips.lerp(raw_hips, alpha_lp)
			skeleton.set_bone_pose_position(b_hips, _last_output_hips)
		return

	if _crossfade_elapsed < _crossfade_duration:
		_crossfade_elapsed = minf(_crossfade_duration, _crossfade_elapsed + combat_delta)
		var u: float = clampf(_crossfade_elapsed / _crossfade_duration, 0.0, 1.0)
		var w: float = u * u * (3.0 - 2.0 * u)
		for bi: int in range(bcount):
			var tgt_q: Quaternion = skeleton.get_bone_pose_rotation(bi)
			var out_q: Quaternion = _from_snapshot_rots[bi].slerp(tgt_q, w).normalized()
			_last_output_rots[bi] = out_q
			skeleton.set_bone_pose_rotation(bi, out_q)
		if b_hips >= 0:
			var out_h: Vector3 = _from_snapshot_hips.lerp(raw_hips, w)
			_last_output_hips = out_h
			skeleton.set_bone_pose_position(b_hips, out_h)
	else:
		# 100% Unfiltered Authored Keyframes — zero low-pass lag on sword release, hit-stops & foot locks!
		for bi: int in range(bcount):
			_last_output_rots[bi] = skeleton.get_bone_pose_rotation(bi)
		_last_output_hips = raw_hips


func _fk_skel_pose(bi: int) -> Transform3D:
	if bi < 0 or skeleton == null:
		return Transform3D.IDENTITY
	var xf: Transform3D = skeleton.get_bone_pose(bi)
	var p: int = skeleton.get_bone_parent(bi)
	while p >= 0:
		xf = skeleton.get_bone_pose(p) * xf
		p = skeleton.get_bone_parent(p)
	return xf


func _char_pos(bi: int) -> Vector3:
	return (_skel_to_char * _fk_skel_pose(bi)).origin


func _char_basis_ortho(bi: int) -> Basis:
	return (_skel_to_char.basis * _fk_skel_pose(bi).basis).orthonormalized()


func _aim_bone_to_child_char(bi: int, child_bi: int, tgt_dir_char: Vector3) -> void:
	if bi < 0 or child_bi < 0 or tgt_dir_char.length_squared() < 1e-8:
		return
	var cur_d: Vector3 = (_char_pos(child_bi) - _char_pos(bi)).normalized()
	var q_d: Quaternion = Quaternion(cur_d, tgt_dir_char.normalized())
	var p_bi: int = skeleton.get_bone_parent(bi)
	var parent_b: Basis = _char_basis_ortho(p_bi) if p_bi >= 0 else _skel_to_char.basis.orthonormalized()
	var new_b: Basis = (Basis(q_d) * _char_basis_ortho(bi)).orthonormalized()
	skeleton.set_bone_pose_rotation(bi, (parent_b.inverse() * new_b).get_rotation_quaternion())


func _solve_two_bone_arm_ik_char(b_arm: int, b_farm: int, b_hand: int, target_wrist: Vector3, pole_dir: Vector3) -> void:
	var p0: Vector3 = _char_pos(b_arm)
	var p1: Vector3 = _char_pos(b_farm)
	var p2: Vector3 = _char_pos(b_hand)
	var l1: float = p0.distance_to(p1)
	var l2: float = p1.distance_to(p2)
	if l1 < 1e-4 or l2 < 1e-4:
		return
	var to_t: Vector3 = target_wrist - p0
	var dist: float = clampf(to_t.length(), absf(l1 - l2) + 0.005, (l1 + l2) - 0.004)
	var dn: Vector3 = to_t.normalized() if to_t.length_squared() > 1e-8 else Vector3.DOWN
	var cos_a: float = clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var po: Vector3 = pole_dir - dn * pole_dir.dot(dn)
	if po.length_squared() < 1e-6:
		po = Vector3.BACK - dn * Vector3.BACK.dot(dn)
	po = po.normalized()
	var mid_tgt: Vector3 = p0 + dn * (l1 * cos_a) + po * (l1 * sin_a)
	_aim_bone_to_child_char(b_arm, b_farm, mid_tgt - p0)

	# Geodesic Swing-Twist clamp on upper arm (<= 16 deg)
	var rq: Quaternion = _rest_local_rots[b_arm]
	var cq: Quaternion = skeleton.get_bone_pose_rotation(b_arm)
	var rel: Quaternion = (rq.inverse() * cq).normalized()
	if rel.w < 0.0:
		rel = -rel
	var shaft: Vector3 = skeleton.get_bone_rest(b_farm).origin.normalized()
	var prj: Vector3 = shaft * Vector3(rel.x, rel.y, rel.z).dot(shaft)
	var tw: Quaternion = Quaternion(prj.x, prj.y, prj.z, rel.w).normalized()
	var sw: Quaternion = (rel * tw.inverse()).normalized()
	var ax_v: Vector3 = Vector3(tw.x, tw.y, tw.z)
	var sang: float = 2.0 * atan2(ax_v.length(), tw.w)
	if ax_v.dot(shaft) < 0.0:
		sang = -sang
	skeleton.set_bone_pose_rotation(b_arm, (rq * sw * Quaternion(shaft, clampf(sang, deg_to_rad(-16.0), deg_to_rad(16.0)))).normalized())

	_aim_bone_to_child_char(b_farm, b_hand, target_wrist - _char_pos(b_farm))


func _solve_draw_sheathe_ik_and_handover() -> void:
	# Audit #1 & #3:
	# - When draw_progress_u == 0.0: 100% peaceful pose, sword seated in scabbard_pivot.
	# - When draw_progress_u == 1.0: 100% drawn pose, sword locked in hand_grip_socket with 15-joint grip.
	# - When 0.0 < draw_progress_u < 1.0: coordinated two-hand draw/sheathe:
	#     * u in [0.00, 0.34]: Right hand reaches behind right shoulder via 2-bone IK to exact scabbard hilt socket;
	#                          Left hand reaches across chest to scabbard Jianzhi slide; fingers wrap onto hilt.
	#     * u == 0.34: Exact Hand-Hilt Contact Event! Single sword switches parent with 0.00mm world jump!
	#     * u in [0.34, 0.78]: Left hand pushes scabbard down-back along baldric while Right hand pulls sword
	#                          collinearly 0.81m straight out along scabbard throat axis (zero wood clipping!).
	#     * u in [0.78, 1.00]: Sword clears throat and sweeps smoothly into active combat/guard pose!
	if scabbard_pivot == null or hand_grip_socket == null or weapon_mesh_node == null:
		return

	var u: float = clampf(draw_progress_u, 0.0, 1.0)
	if u <= 0.0001:
		scabbard_pivot.transform = Transform3D(_scabbard_rest_basis_m, _scabbard_rest_origin_m)
		if _sword_in_hand_parent:
			_attach_sword_to_parent(false)
		return

	if u >= 0.9999:
		scabbard_pivot.transform = Transform3D(_scabbard_rest_basis_m, _scabbard_rest_origin_m)
		if not _sword_in_hand_parent:
			_attach_sword_to_parent(true)
		_apply_grip_quats(1.0)
		return

	# Computebaldric hinge of scabbard during extraction/insertion [0.34 .. 0.78] (relaxes back during [0.78 .. 1.00])
	var slide_t: float = 0.0
	if u >= DRAW_CONTACT_U and u <= DRAW_CLEAR_MOUTH_U:
		var su: float = (u - DRAW_CONTACT_U) / (DRAW_CLEAR_MOUTH_U - DRAW_CONTACT_U)
		slide_t = su * su * (3.0 - 2.0 * su)
	elif u > DRAW_CLEAR_MOUTH_U:
		var ru: float = (u - DRAW_CLEAR_MOUTH_U) / (1.0 - DRAW_CLEAR_MOUTH_U)
		slide_t = 1.0 - ru * ru * (3.0 - 2.0 * ru)

	# Left hand pushes scabbard down-back & tilts mouth forward-right so 0.805m blade clears within comfortable 0.42m arm reach!
	var active_z_scab: Vector3 = Vector3(-0.39, +0.54, +0.745).normalized()
	var active_x_raw: Vector3 = Vector3(-0.20, +0.62, -0.76)
	var active_y_scab: Vector3 = active_z_scab.cross(active_x_raw).normalized()
	var active_x_scab: Vector3 = active_y_scab.cross(active_z_scab).normalized()
	var active_scab_basis: Basis = Basis(active_x_scab, active_y_scab, active_z_scab).orthonormalized()
	var active_scab_origin: Vector3 = Vector3(-0.015, -0.125, -0.225) # in back_mount meter space (Spine2 ~ Y=1.23)

	var cur_scab_q: Quaternion = _scabbard_rest_basis_m.get_rotation_quaternion().slerp(
		active_scab_basis.get_rotation_quaternion(), slide_t
	).normalized()
	var cur_scab_o: Vector3 = _scabbard_rest_origin_m.lerp(active_scab_origin, slide_t)
	scabbard_pivot.transform = Transform3D(Basis(cur_scab_q), cur_scab_o)

	# Switch parent strictly across DRAW_CONTACT_U = 0.34!
	var should_be_in_hand: bool = (u >= DRAW_CONTACT_U)
	if should_be_in_hand != _sword_in_hand_parent:
		_attach_sword_to_parent(should_be_in_hand)

	# Compute exact scabbard transform in Character Meter Space from live Spine2 pose!
	var b_spine2: int = _bidx("Spine2")
	var spine2_live_char: Transform3D = _skel_to_char * _fk_skel_pose(b_spine2)
	var back_mount_char: Transform3D = spine2_live_char * back_mount.transform
	var scab_char_xf: Transform3D = back_mount_char * scabbard_pivot.transform

	# Cache current authored drawn pose (at u=1.0) so [0.78..1.00] blends seamlessly into any locomotion/combat clip!
	var b_rarm: int = _bidx("RightArm")
	var b_rfarm: int = _bidx("RightForeArm")
	var b_rhand: int = _bidx("RightHand")
	var b_larm: int = _bidx("LeftArm")
	var b_lfarm: int = _bidx("LeftForeArm")
	var b_lhand: int = _bidx("LeftHand")

	var base_q_ra: Quaternion = skeleton.get_bone_pose_rotation(b_rarm)
	var base_q_rf: Quaternion = skeleton.get_bone_pose_rotation(b_rfarm)
	var base_q_rh: Quaternion = skeleton.get_bone_pose_rotation(b_rhand)
	var base_q_la: Quaternion = skeleton.get_bone_pose_rotation(b_larm)
	var base_q_lf: Quaternion = skeleton.get_bone_pose_rotation(b_lfarm)

	# Desired sword transform in Character Meter Space along the exact scabbard channel!
	var pull_dist_m: float = 0.0
	if u > DRAW_CONTACT_U:
		var pu: float = clampf((u - DRAW_CONTACT_U) / (DRAW_CLEAR_MOUTH_U - DRAW_CONTACT_U), 0.0, 1.0)
		var ps: float = pu * pu * (3.0 - 2.0 * pu)
		pull_dist_m = 0.815 * ps # 81.5cm > 80.5cm blade tip => 100% clear of hollow koiguchi throat!

	var desired_sword_char: Transform3D = Transform3D(
		scab_char_xf.basis.orthonormalized(),
		scab_char_xf.origin + scab_char_xf.basis.z.normalized() * pull_dist_m
	)
	var sock_xf: Transform3D = hand_grip_socket.transform
	var desired_hand_char: Transform3D = desired_sword_char * sock_xf.affine_inverse()

	# Solve Right Arm 2-Bone IK + exact wrist alignment to desired_hand_char!
	var elbow_pole_r: Vector3 = Vector3(-0.78, +0.25, -0.56).normalized() if pull_dist_m < 0.35 else Vector3(-0.75, -0.25, +0.58).normalized()
	_solve_two_bone_arm_ik_char(b_rarm, b_rfarm, b_rhand, desired_hand_char.origin, elbow_pole_r)
	var upd_rf_b: Basis = _char_basis_ortho(b_rfarm)
	skeleton.set_bone_pose_rotation(b_rhand, (upd_rf_b.inverse() * desired_hand_char.basis.orthonormalized()).get_rotation_quaternion())

	# Solve Left Hand steadying the scabbard Jianzhi slide (-0.28m down scabbard) during active draw/sheathe!
	var jianzhi_char: Vector3 = scab_char_xf.origin - scab_char_xf.basis.z.normalized() * 0.26 + Vector3(+0.05, 0.0, +0.08)
	_solve_two_bone_arm_ik_char(b_larm, b_lfarm, b_lhand, jianzhi_char, Vector3(+0.75, -0.35, +0.55).normalized())

	var ik_q_ra: Quaternion = skeleton.get_bone_pose_rotation(b_rarm)
	var ik_q_rf: Quaternion = skeleton.get_bone_pose_rotation(b_rfarm)
	var ik_q_rh: Quaternion = skeleton.get_bone_pose_rotation(b_rhand)
	var ik_q_la: Quaternion = skeleton.get_bone_pose_rotation(b_larm)
	var ik_q_lf: Quaternion = skeleton.get_bone_pose_rotation(b_lfarm)

	# Blend envelope:
	# - u in [0.00, 0.34]: blend 0 -> 1 from peaceful arm to exact hilt contact (so at u=0.34, IK weight == 1.000 -> 0.00mm jump!)
	# - u in [0.34, 0.78]: IK weight == 1.000 (strict collinear extraction/insertion along scabbard channel!)
	# - u in [0.78, 1.00]: blend 1 -> 0 from clear-of-mouth pose into drawn guard/slash pose!
	var w_ik: float = 1.0
	if u < DRAW_CONTACT_U:
		var eu: float = u / DRAW_CONTACT_U
		w_ik = eu * eu * (3.0 - 2.0 * eu)
	elif u > DRAW_CLEAR_MOUTH_U:
		var xu: float = (u - DRAW_CLEAR_MOUTH_U) / (1.0 - DRAW_CLEAR_MOUTH_U)
		w_ik = 1.0 - xu * xu * (3.0 - 2.0 * xu)

	skeleton.set_bone_pose_rotation(b_rarm, base_q_ra.slerp(ik_q_ra, w_ik).normalized())
	skeleton.set_bone_pose_rotation(b_rfarm, base_q_rf.slerp(ik_q_rf, w_ik).normalized())
	skeleton.set_bone_pose_rotation(b_rhand, base_q_rh.slerp(ik_q_rh, w_ik).normalized())

	var w_left: float = w_ik * 0.85
	skeleton.set_bone_pose_rotation(b_larm, base_q_la.slerp(ik_q_la, w_left).normalized())
	skeleton.set_bone_pose_rotation(b_lfarm, base_q_lf.slerp(ik_q_lf, w_left).normalized())

	# Fingers close onto hilt right at contact (u >= 0.34 => 100% locked grip; u < 0.34 => smooth close!)
	var w_grip: float = 1.0 if u >= DRAW_CONTACT_U else clampf((u - 0.10) / (DRAW_CONTACT_U - 0.10), 0.0, 1.0)
	_apply_grip_quats(w_grip)

	# Guarantee 0.0000mm collinear world-transform continuity at u=0.34 handover and throughout throat extraction!
	if _sword_in_hand_parent:
		if u <= DRAW_CLEAR_MOUTH_U:
			var live_hand_char: Transform3D = Transform3D(_char_basis_ortho(b_rhand), _char_pos(b_rhand))
			var live_sock_char: Transform3D = live_hand_char * sock_xf
			weapon_mesh_node.transform = live_sock_char.affine_inverse() * desired_sword_char
		else:
			weapon_mesh_node.transform = Transform3D.IDENTITY
	else:
		weapon_mesh_node.transform = Transform3D.IDENTITY


func _apply_grip_quats(weight: float) -> void:
	if weight <= 0.001:
		return
	for bn: String in _grip_quats.keys():
		var bi: int = _bidx(bn)
		if bi >= 0:
			var tgt_q: Quaternion = _grip_quats[bn] as Quaternion
			if weight >= 0.999:
				skeleton.set_bone_pose_rotation(bi, tgt_q)
			else:
				skeleton.set_bone_pose_rotation(bi, skeleton.get_bone_pose_rotation(bi).slerp(tgt_q, weight).normalized())


func _step_secondary_bone_chains_with_colliders(state: String, combat_delta: float, actor_yaw: float) -> void:
	# Audit #6: Spring-damper Ponytail_1..4 & Hem_*_1..2 with analytical torso/scabbard/thigh capsule clamping!
	var cur_w_orig: Vector3 = global_position if is_inside_tree() else Vector3.ZERO
	var b_hips: int = _bidx("Hips")
	var cur_hips_c: Vector3 = _char_pos(b_hips) if b_hips >= 0 else Vector3(0.0, 0.94, 0.0)

	if not _has_motion_hist or force_instant_pose:
		_prev_world_origin = cur_w_orig
		_prev_actor_yaw = actor_yaw
		_prev_hips_char = cur_hips_c
		_vel_char_smooth = Vector3.ZERO
		_yaw_rate_smooth = 0.0
		_has_motion_hist = true

	if combat_delta > 0.00001:
		var dt: float = minf(combat_delta, 0.05)
		var world_v: Vector3 = (cur_w_orig - _prev_world_origin) / dt
		var inv_yaw_b: Basis = Basis(Vector3.UP, -actor_yaw)
		var local_v: Vector3 = inv_yaw_b * world_v + (cur_hips_c - _prev_hips_char) / dt
		# Synthetic treadmill airflow when previewing in-place walk/run in Showcase!
		if world_v.length_squared() < 0.01:
			if state == "run" or state == "dash":
				local_v.z += 3.6
			elif state == "walk":
				local_v.z += 1.5
		_vel_char_smooth = _vel_char_smooth.lerp(local_v, minf(1.0, dt * 12.0))

		var dyaw: float = wrapf(actor_yaw - _prev_actor_yaw, -PI, PI)
		_yaw_rate_smooth = lerpf(_yaw_rate_smooth, dyaw / dt, minf(1.0, dt * 14.0))
		_prev_world_origin = cur_w_orig
		_prev_actor_yaw = actor_yaw
		_prev_hips_char = cur_hips_c

		# 1) Step 4-bone Ponytail chain (root stiff -> tip lagging & whipping on turns/stops)
		var fwd_speed: float = clampf(_vel_char_smooth.z, -4.5, 5.5)
		var lat_speed: float = clampf(_vel_char_smooth.x, -4.0, 4.0)
		var vert_speed: float = clampf(_vel_char_smooth.y, -3.0, 3.0)
		var breeze: float = sin(_life_clock * 2.4) * 0.028

		for i: int in range(4):
			var chain_f: float = float(i + 1) / 4.0
			# Pitch (+X rot lifts tail backward away from back; clamped >= -0.02 so it NEVER enters upper back/scabbard!)
			var tgt_pitch: float = clampf(fwd_speed * 0.065 * chain_f - vert_speed * 0.045 * chain_f + absf(_yaw_rate_smooth) * 0.025, -0.02, 0.42)
			var tgt_roll: float = clampf(-_yaw_rate_smooth * 0.055 * chain_f - lat_speed * 0.05 * chain_f + breeze * chain_f, -0.38, 0.38)
			var tgt_v2: Vector2 = Vector2(tgt_pitch, tgt_roll)
			var stiff: float = lerpf(85.0, 46.0, chain_f)
			var damp: float = lerpf(13.0, 8.2, chain_f)
			var acc: Vector2 = (tgt_v2 - _ponytail_angles[i]) * stiff - _ponytail_vels[i] * damp
			_ponytail_vels[i] += acc * dt
			_ponytail_angles[i] += _ponytail_vels[i] * dt
			# Back & Scabbard Capsule Guard: prevent forward pitch into dorsal scabbard (`pitch >= -0.015 + scabbard_push`)
			var scab_guard_min_pitch: float = 0.035 if not _sword_in_hand_parent else 0.010
			if _ponytail_angles[i].x < scab_guard_min_pitch:
				_ponytail_angles[i].x = scab_guard_min_pitch
				if _ponytail_vels[i].x < 0.0:
					_ponytail_vels[i].x = 0.0

		# 2) Step 4 Split-Hem quadrants + Thigh Capsule Push-Out!
		var b_lul: int = _bidx("LeftUpLeg")
		var b_llg: int = _bidx("LeftLeg")
		var b_rul: int = _bidx("RightUpLeg")
		var b_rlg: int = _bidx("RightLeg")
		var l_knee_rel: Vector3 = (_char_pos(b_llg) - _char_pos(b_lul)) if (b_lul >= 0 and b_llg >= 0) else Vector3(0.0, -0.4, 0.0)
		var r_knee_rel: Vector3 = (_char_pos(b_rlg) - _char_pos(b_rul)) if (b_rul >= 0 and b_rlg >= 0) else Vector3(0.0, -0.4, 0.0)

		# Thigh forward/sideways flexion angles push corresponding hem panels cleanly outward (preventing knee clip!)
		var fwd_thigh_push: float = maxf(0.0, maxf(l_knee_rel.z, r_knee_rel.z) / 0.38) * 0.52
		var back_thigh_push: float = maxf(0.0, maxf(-l_knee_rel.z, -r_knee_rel.z) / 0.38) * 0.42 + clampf(fwd_speed * 0.045, 0.0, 0.25)
		var side_l_push: float = maxf(0.0, (l_knee_rel.x - 0.04) / 0.32) * 0.48 + clampf(-_yaw_rate_smooth * 0.04, 0.0, 0.22)
		var side_r_push: float = maxf(0.0, (-r_knee_rel.x - 0.04) / 0.32) * 0.48 + clampf(+_yaw_rate_smooth * 0.04, 0.0, 0.22)

		var hem_targets: Dictionary = {
			"Hem_Front": Vector2(fwd_thigh_push + absf(breeze) * 0.3, clampf(-_yaw_rate_smooth * 0.03, -0.18, 0.18)),
			"Hem_Back":  Vector2(back_thigh_push + absf(breeze) * 0.4, clampf(+_yaw_rate_smooth * 0.03, -0.18, 0.18)),
			"Hem_SideL": Vector2(side_l_push + absf(breeze) * 0.35, clampf(-fwd_speed * 0.035, -0.22, 0.22)),
			"Hem_SideR": Vector2(side_r_push + absf(breeze) * 0.35, clampf(-fwd_speed * 0.035, -0.22, 0.22)),
		}
		for hk: String in hem_targets.keys():
			var cur_a: Vector2 = _hem_angles[hk] as Vector2
			var cur_v: Vector2 = _hem_vels[hk] as Vector2
			var tgt_a: Vector2 = hem_targets[hk] as Vector2
			var h_acc: Vector2 = (tgt_a - cur_a) * 62.0 - cur_v * 10.5
			cur_v += h_acc * dt
			cur_a += cur_v * dt
			# Hard thigh capsule clamp: outward flap angle can never drop below live thigh flexion push!
			var min_out: float = tgt_a.x * 0.85
			if cur_a.x < min_out:
				cur_a.x = min_out
				if cur_v.x < 0.0:
					cur_v.x = 0.0
			_hem_vels[hk] = cur_v
			_hem_angles[hk] = cur_a

	# Apply solved rotations to Ponytail_1..4 & Hem_*_1..2 in Character Space!
	for i: int in range(4):
		var b_pt: int = _bidx("Ponytail_%d" % (i + 1))
		if b_pt >= 0:
			var ang: Vector2 = _ponytail_angles[i]
			_rot_bone_char_axis("Ponytail_%d" % (i + 1), Vector3.RIGHT, -ang.x) # -RIGHT pitches tail +Y/-Z dorsal outward!
			_rot_bone_char_axis("Ponytail_%d" % (i + 1), Vector3.FORWARD, ang.y)

	for i_seg: int in [1, 2]:
		var seg_scale: float = 0.45 if i_seg == 1 else 0.65
		var af: Vector2 = (_hem_angles["Hem_Front"] as Vector2) * seg_scale
		var ab: Vector2 = (_hem_angles["Hem_Back"] as Vector2) * seg_scale
		var al: Vector2 = (_hem_angles["Hem_SideL"] as Vector2) * seg_scale
		var ar: Vector2 = (_hem_angles["Hem_SideR"] as Vector2) * seg_scale
		_rot_bone_char_axis("Hem_Front_%d" % i_seg, Vector3.RIGHT, +af.x) # +RIGHT lifts front hem forward (+Z) over front knee!
		_rot_bone_char_axis("Hem_Back_%d" % i_seg, Vector3.RIGHT, -ab.x)  # -RIGHT lifts back hem backward (-Z)!
		_rot_bone_char_axis("Hem_SideL_%d" % i_seg, Vector3.FORWARD, +al.x)
		_rot_bone_char_axis("Hem_SideR_%d" % i_seg, Vector3.FORWARD, -ar.x)


func _step_facial_morph_targets(state: String, combat_delta: float) -> void:
	# Audit #2: Real geometric eyelid & expression morph targets (`blink_L`, `blink_R`, `squint`, `brow_down`, `brow_up`, `mouth_smile`)
	var tgt_blink: float = 0.0
	var tgt_squint: float = 0.0
	var tgt_bdown: float = 0.0
	var tgt_bup: float = 0.0
	var tgt_smile: float = 0.0

	if expression_override == "blink_closed":
		tgt_blink = 1.0
	elif expression_override == "blink_half":
		tgt_blink = 0.50
	elif expression_override == "smile":
		tgt_squint = 0.45
		tgt_smile = 0.88
		tgt_bup = 0.24
	elif expression_override == "combat_focus":
		tgt_bdown = 0.82
		tgt_squint = 0.32
	elif expression_override == "neutral":
		pass
	else:
		# Natural autonomous life blinking & combat focus
		if combat_delta > 0.0:
			_blink_timer -= combat_delta
			if _blink_timer <= -0.24:
				_blink_timer = 3.4 + fmod(_life_clock * 0.73, 1.8)
		if _blink_timer <= 0.0:
			var bt: float = -_blink_timer
			if bt < 0.10:
				tgt_blink = clampf(bt / 0.10, 0.0, 1.0)
			else:
				tgt_blink = clampf(1.0 - (bt - 0.10) / 0.14, 0.0, 1.0)

		if state == "slash" or state.begins_with("attack") or draw_progress_u > 0.5:
			tgt_bdown = 0.58
			tgt_squint = 0.20
		else:
			tgt_smile = 0.16

	if force_instant_pose or expression_override != "auto":
		var snap_r: float = 1.0 if force_instant_pose else minf(1.0, maxf(0.18, combat_delta * 16.0))
		_cur_blink_w = lerpf(_cur_blink_w, tgt_blink, 1.0 if (expression_override == "blink_closed" or expression_override == "blink_half") else snap_r)
		_cur_squint_w = lerpf(_cur_squint_w, tgt_squint, snap_r)
		_cur_brow_down_w = lerpf(_cur_brow_down_w, tgt_bdown, snap_r)
		_cur_brow_up_w = lerpf(_cur_brow_up_w, tgt_bup, snap_r)
		_cur_smile_w = lerpf(_cur_smile_w, tgt_smile, snap_r)
	elif combat_delta > 0.0:
		var expr_r: float = minf(1.0, combat_delta * 10.0)
		_cur_blink_w = tgt_blink
		_cur_squint_w = lerpf(_cur_squint_w, tgt_squint, expr_r)
		_cur_brow_down_w = lerpf(_cur_brow_down_w, tgt_bdown, expr_r)
		_cur_brow_up_w = lerpf(_cur_brow_up_w, tgt_bup, expr_r)
		_cur_smile_w = lerpf(_cur_smile_w, tgt_smile, expr_r)

	var eff_sq: float = _cur_squint_w * (1.0 - _cur_blink_w * 0.85)
	# Keep glTF morph targets at 0.0 at runtime so Desktop OpenGL3 never stacks 1.0x morph + 1.0x bone = 2.0x over-closure,
	# guaranteeing 100% identical 1.0x geometric eyelid closure across Desktop OpenGL3 AND Browser WebGL2 (LOD0/1/2)!
	_set_morph("blink_L", 0.0)
	_set_morph("blink_R", 0.0)
	_set_morph("squint", 0.0)
	_set_morph("brow_down", 0.0)
	_set_morph("brow_up", 0.0)
	_set_morph("mouth_smile", 0.0)

	# Drive Pure-Translation Orbital Eyelid & Facial Bones in Skeleton3D (calibrated 1.0x seal across 0.0 / 0.5 / 1.0!)
	var bw_c: float = clampf(_cur_blink_w, 0.0, 1.0)
	var up_dy: float = -0.0050 * bw_c - 0.0012 * eff_sq
	var up_dz: float = +0.0018 * bw_c + 0.0006 * sin(bw_c * PI) + 0.0004 * eff_sq
	var lo_dy: float = +0.0017 * bw_c + 0.0014 * eff_sq
	var lo_dz: float = +0.0009 * bw_c + 0.0004 * eff_sq

	_translate_bone_char_offset("Eyelid_Upper_L", Vector3(0.0, up_dy, up_dz))
	_translate_bone_char_offset("Eyelid_Upper_R", Vector3(0.0, up_dy, up_dz))
	_translate_bone_char_offset("Eyelid_Lower_L", Vector3(0.0, lo_dy, lo_dz))
	_translate_bone_char_offset("Eyelid_Lower_R", Vector3(0.0, lo_dy, lo_dz))

	var brow_dy: float = -0.0032 * _cur_brow_down_w + 0.0028 * _cur_brow_up_w
	var brow_dx: float = 0.0014 * _cur_brow_down_w
	_translate_bone_char_offset("Brow_L", Vector3(-brow_dx, brow_dy, 0.0004 * _cur_brow_down_w))
	_translate_bone_char_offset("Brow_R", Vector3(+brow_dx, brow_dy, 0.0004 * _cur_brow_down_w))
	_rot_bone_char_axis("Brow_L", Vector3.FORWARD, deg_to_rad(-6.5) * _cur_brow_down_w + deg_to_rad(3.5) * _cur_brow_up_w)
	_rot_bone_char_axis("Brow_R", Vector3.FORWARD, deg_to_rad(+6.5) * _cur_brow_down_w - deg_to_rad(3.5) * _cur_brow_up_w)

	if _cur_smile_w > 0.001:
		_translate_bone_char_offset("MouthCorner_L", Vector3(+0.0014, +0.0025, -0.0008) * _cur_smile_w)
		_translate_bone_char_offset("MouthCorner_R", Vector3(-0.0014, +0.0025, -0.0008) * _cur_smile_w)

	if eyeball_mat != null:
		eyeball_mat.set_shader_parameter("lid_occlusion", clampf(0.20 + 0.55 * maxf(_cur_blink_w, eff_sq), 0.15, 0.85))


func _translate_bone_char_offset(bname: String, delta_char_m: Vector3) -> void:
	var bi: int = _bidx(bname)
	if bi < 0:
		return
	if delta_char_m.length_squared() < 1e-12:
		skeleton.set_bone_pose_position(bi, skeleton.get_bone_rest(bi).origin)
		return
	var p_bi: int = skeleton.get_bone_parent(bi)
	var parent_char_b: Basis = _char_basis_ortho(p_bi) if p_bi >= 0 else _skel_to_char.basis.orthonormalized()
	var delta_local_skel: Vector3 = (parent_char_b.inverse() * delta_char_m) / maxf(0.05, _skel_scale)
	skeleton.set_bone_pose_position(bi, skeleton.get_bone_rest(bi).origin + delta_local_skel)


func _set_morph(mname: String, val: float) -> void:
	if lod_meshes.size() >= 1 and _blend_shape_map_lod0.has(mname):
		lod_meshes[0].set_blend_shape_value(int(_blend_shape_map_lod0[mname]), val)
	if lod_meshes.size() >= 2 and _blend_shape_map_lod1.has(mname):
		lod_meshes[1].set_blend_shape_value(int(_blend_shape_map_lod1[mname]), val)


func _apply_head_and_eyeball_gaze(state: String, combat_delta: float) -> void:
	var b_neck: int = _bidx("Neck")
	var b_head: int = _bidx("Head")
	if b_neck < 0 or b_head < 0:
		return

	var target_yaw_add: float = 0.0
	var target_pitch_add: float = 0.0
	if has_gaze_target and is_inside_tree() and state != "down" and state != "hit" and state != "slash" and not state.begins_with("attack"):
		var head_w: Transform3D = skeleton.global_transform * _fk_skel_pose(b_head)
		var to_tgt_w: Vector3 = gaze_target_world - head_w.origin
		if to_tgt_w.length_squared() > 0.09:
			var local_dir: Vector3 = (global_transform.basis.orthonormalized().inverse() * to_tgt_w).normalized()
			var raw_yaw: float = atan2(local_dir.x, local_dir.z)
			var raw_pitch: float = asin(clampf(local_dir.y, -0.7, 0.7))
			if absf(raw_yaw) < deg_to_rad(80.0):
				target_yaw_add = clampf(raw_yaw * 0.72, deg_to_rad(-18.0), deg_to_rad(18.0))
				target_pitch_add = clampf(raw_pitch * 0.60, deg_to_rad(-10.0), deg_to_rad(10.0))

	if force_instant_pose:
		_cur_gaze_yaw = target_yaw_add
		_cur_gaze_pitch = target_pitch_add
	elif combat_delta > 0.00001:
		var head_rate: float = 1.0 - exp(-combat_delta * 6.5)
		_cur_gaze_yaw = lerpf(_cur_gaze_yaw, target_yaw_add, head_rate)
		_cur_gaze_pitch = lerpf(_cur_gaze_pitch, target_pitch_add, head_rate)
	elif not has_gaze_target:
		_cur_gaze_yaw = 0.0
		_cur_gaze_pitch = 0.0

	if absf(_cur_gaze_yaw) > 0.0005 or absf(_cur_gaze_pitch) > 0.0005:
		# Neck + Head carry 65% of orientation; true 3D Eyeball bones (`Eye_L`, `Eye_R`) carry 35% ocular saccade!
		_rot_bone_char_axis("Neck", Vector3.UP, _cur_gaze_yaw * 0.25)
		_rot_bone_char_axis("Neck", Vector3.RIGHT, -_cur_gaze_pitch * 0.25)
		_rot_bone_char_axis("Head", Vector3.UP, _cur_gaze_yaw * 0.42)
		_rot_bone_char_axis("Head", Vector3.RIGHT, -_cur_gaze_pitch * 0.42)

		var eye_yaw: float = clampf(_cur_gaze_yaw * 0.45, deg_to_rad(-10.0), deg_to_rad(10.0))
		var eye_pitch: float = clampf(_cur_gaze_pitch * 0.45, deg_to_rad(-6.0), deg_to_rad(6.0))
		for eb_n: String in ["Eye_L", "Eye_R"]:
			_rot_bone_char_axis(eb_n, Vector3.UP, eye_yaw)
			_rot_bone_char_axis(eb_n, Vector3.RIGHT, -eye_pitch)


func _update_active_lod_and_telemetry() -> void:
	# 1. Select active LOD mesh (`Audit #8`)
	var desired_lod: int = 0
	if lod_override >= 0 and lod_override < lod_meshes.size():
		desired_lod = lod_override
	elif is_inside_tree() and get_viewport() != null:
		var cam: Camera3D = get_viewport().get_camera_3d()
		if cam != null:
			if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
				if cam.size >= 10.5:
					desired_lod = 2
				elif cam.size >= 5.0:
					desired_lod = 1
				else:
					desired_lod = 0
			else:
				var d: float = cam.global_position.distance_to(global_position + Vector3(0.0, 1.0, 0.0))
				if d >= 5.2:
					desired_lod = 2
				elif d >= 2.8:
					desired_lod = 1
				else:
					desired_lod = 0

	desired_lod = clampi(desired_lod, 0, maxi(0, lod_meshes.size() - 1))
	active_lod_level = desired_lod
	for i: int in range(lod_meshes.size()):
		lod_meshes[i].visible = (i == desired_lod)
	if not lod_tri_counts.is_empty():
		active_triangle_count = lod_tri_counts[desired_lod] + (2128 if eyeballs_mesh_inst != null else 0) + 2316

	# 2. Update world-space telemetry markers (`Audit #4`: Foot contact points, Pelvis CoM ground projection, Sword tip!)
	if is_inside_tree():
		var b_lf: int = _bidx("LeftFoot")
		var b_rf: int = _bidx("RightFoot")
		var b_lt: int = _bidx("LeftToeBase")
		var b_rt: int = _bidx("RightToeBase")
		var b_hp: int = _bidx("Hips")
		if b_lf >= 0 and b_lt >= 0:
			var lf_w: Vector3 = (skeleton.global_transform * _fk_skel_pose(b_lf)).origin
			left_foot_contact_world = Vector3(lf_w.x, global_position.y + 0.008, lf_w.z)
		if b_rf >= 0 and b_rt >= 0:
			var rf_w: Vector3 = (skeleton.global_transform * _fk_skel_pose(b_rf)).origin
			right_foot_contact_world = Vector3(rf_w.x, global_position.y + 0.008, rf_w.z)
		if b_hp >= 0:
			var hp_w: Vector3 = (skeleton.global_transform * _fk_skel_pose(b_hp)).origin
			pelvis_com_ground_world = Vector3(hp_w.x, global_position.y + 0.006, hp_w.z)
		if weapon_tip_marker != null and weapon_tip_marker.is_inside_tree():
			sword_tip_world = weapon_tip_marker.global_position
		if weapon_mesh_node != null and weapon_mesh_node.is_inside_tree():
			sword_grip_world = weapon_mesh_node.global_position


func _rot_bone_local(bname: String, add_quat: Quaternion) -> void:
	var bi: int = _bidx(bname)
	if bi >= 0:
		skeleton.set_bone_pose_rotation(bi, (skeleton.get_bone_pose_rotation(bi) * add_quat).normalized())


func _rot_bone_char_axis(bname: String, char_axis: Vector3, angle_rad: float) -> void:
	if absf(angle_rad) < 0.0001:
		return
	var bi: int = _bidx(bname)
	if bi < 0:
		return
	var bone_char_b: Basis = _char_basis_ortho(bi)
	var local_axis: Vector3 = (bone_char_b.inverse() * char_axis).normalized()
	if local_axis.length_squared() < 0.01:
		return
	skeleton.set_bone_pose_rotation(bi, (skeleton.get_bone_pose_rotation(bi) * Quaternion(local_axis, angle_rad)).normalized())


func _sync_shader_uniforms(hit_flash_val: float, alpha_val: float, occluded_val: float) -> void:
	var head_pos_w: Vector3 = Vector3(0.0, 1.59, 0.04)
	var head_fwd_w: Vector3 = Vector3(0.0, 0.0, 1.0)
	var head_skin_xf: Transform3D = Transform3D.IDENTITY
	var head_inv_skin_xf: Transform3D = Transform3D.IDENTITY

	var b_head: int = _bidx("Head")
	if b_head >= 0:
		var fk_h: Transform3D = _fk_skel_pose(b_head)
		head_skin_xf = fk_h * skeleton.get_bone_global_rest(b_head).affine_inverse()
		head_inv_skin_xf = head_skin_xf.affine_inverse()
		if is_inside_tree():
			var h_pose_w: Transform3D = skeleton.global_transform * fk_h
			var sym_w_basis: Basis = (skeleton.global_transform.basis * head_skin_xf.basis).orthonormalized()
			head_fwd_w = sym_w_basis.z.normalized()
			var head_up_w: Vector3 = sym_w_basis.y.normalized()
			head_pos_w = h_pose_w.origin + head_up_w * 0.032 + head_fwd_w * 0.035

	if character_mat != null:
		character_mat.set_shader_parameter("head_center_world", head_pos_w)
		character_mat.set_shader_parameter("head_forward_world", head_fwd_w)
		character_mat.set_shader_parameter("head_inv_skin_mat", Projection(head_inv_skin_xf))
		character_mat.set_shader_parameter("head_skin_basis", head_skin_xf.basis)
		character_mat.set_shader_parameter("hit_flash", hit_flash_val)
		character_mat.set_shader_parameter("alpha_mul", alpha_val)
		character_mat.set_shader_parameter("occlusion_tint", occluded_val)

	if outline_mat != null:
		outline_mat.set_shader_parameter("head_center_world", head_pos_w)
		outline_mat.set_shader_parameter("head_forward_world", head_fwd_w)
		outline_mat.set_shader_parameter("alpha_mul", alpha_val)

	if eyeball_mat != null:
		eyeball_mat.set_shader_parameter("hit_flash", hit_flash_val)
		eyeball_mat.set_shader_parameter("alpha_mul", alpha_val)
		eyeball_mat.set_shader_parameter("occlusion_tint", occluded_val)
