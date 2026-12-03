class_name TripoCharacterRig3D
extends Node3D
## 子系统 5（AB-13 / TA-08）：Tripo Studio H3.5 65 骨标准人形装配、独立刀剑挂点与三层表现交互器
## 专职驱动已签收的 `res://assets/models/characters/gu_changqing.glb`（94,416 面 · Mixamo 65 骨 · 4 段动作）：
## 1. 绑定 `npr_wuxia_character.gdshader` + `npr_wuxia_outline.gdshader`，每帧同步头部空间球面遮罩消除额发投脸黑斑；
## 2. 通过 `BoneAttachment3D` 在 `mixamorig:Spine2` 挂载背负乌木错铜剑鞘与在鞘剑柄，在 `mixamorig:RightHand` 挂载去手硬表面青锋古剑并驱动五指握剑弯曲；
## 3. 动作严格由 `combat_delta` 推进（`Space` 战术凝时 100% 定格），挥剑截取直立武侠连斩窗口并叠加三段单手剑势，杜绝空手弯腰看地；
## 4. 封装头颈注视跟随、自然眨眼、转向角速度弹簧阻尼风动与脚底贴地偏移。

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

## 第三层动态交互状态（全部仅随 combat_delta 更新，零 core_rules 侵入）
var has_gaze_target: bool = false
var gaze_target_world: Vector3 = Vector3.ZERO
var force_unsheathed_override: int = -1 # -1=自动按战斗态, 0=强制入鞘, 1=强制出鞘
var ground_offset_y: float = 0.0

var _cur_gaze_yaw: float = 0.0
var _cur_gaze_pitch: float = 0.0
var _prev_actor_yaw: float = 0.0
var _has_prev_yaw: bool = false
var _turn_lag: float = 0.0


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

	# Prime initial calm idle frame at t=0.0 so rest/A-pose is never flashed on frame 1
	step_rig("idle", 0.0, 0.0, 1, 0.0, 1.0, 0.0, 0.0)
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

	# Support both runtime MeshInstance3D and editor/raw ImporterMeshInstance3D
	for n: Node in root_n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			body_mesh_inst = mi
			break

	if skeleton != null:
		var sx: float = skeleton.transform.basis.get_scale().y
		var rx: float = glb_root.transform.basis.get_scale().y
		var combined_s: float = sx * rx
		if combined_s > 0.05:
			_skel_scale = combined_s
			_mesh_to_meter = combined_s


func _cache_bone_indices() -> void:
	_bone_idx_cache.clear()
	if skeleton == null:
		return
	for bi: int in range(skeleton.get_bone_count()):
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
	# Proportioned 0.78x Song-Ming Jian scabbard tucked cleanly against dorsal cloth behind shoulder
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
	# Exact measured grip center & blade axis of prop_gu_qingfeng_unsheathed.glb (aligned to -Z thumb-side forward grip, 0.86x three-foot Jian scale):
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
			# Strip old formula-sculpted hand & stiff curved tassel horn so pure straight Qingfeng Jian remains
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
				# Rotate 180° around Y so blade points along -Z_bone (Mixamo RightHand thumb side!) and flat aligns with palm (+X_bone)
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
	# Grip nestled snug inside curled right palm right behind crossguard (+X=0.017m, +Y=0.045m, +Z=0.046m)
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

	# 2. Sample embedded Mixamo clip strictly at anim_clock (100% frozen when combat_delta == 0.0!)
	skeleton.reset_bone_poses()
	_sample_base_animation(anim_state, anim_clock)

	# 3. Layer crisp Wuxia swordsmanship & right-hand 5-finger grip when unsheathed or in combat states
	if not peaceful_sheathed:
		_apply_wuxia_combat_upper_body(anim_state, anim_clock, combo_idx)
		_apply_right_hand_sword_grip()
	elif anim_state == "hit" or anim_state == "down":
		_apply_wuxia_combat_upper_body(anim_state, anim_clock, combo_idx)

	# 4. Layer head/neck gaze tracking & foot ground clamping (pure presentation modifiers)
	_apply_head_neck_gaze(anim_state, combat_delta)
	if absf(ground_offset_y) > 0.0005 and glb_root != null:
		glb_root.position.y = ground_offset_y

	# 5. Update turn-rate inertia lag, natural blink, and head world frame for npr_wuxia_character.gdshader
	if not _has_prev_yaw:
		_prev_actor_yaw = actor_yaw
		_has_prev_yaw = true
	if combat_delta > 0.00001:
		var dyaw: float = wrapf(actor_yaw - _prev_actor_yaw, -PI, PI)
		var target_lag: float = clampf(-dyaw / maxf(0.008, combat_delta) * 0.14, -1.0, 1.0)
		_turn_lag = lerpf(_turn_lag, target_lag, minf(1.0, combat_delta * 10.0))
		_prev_actor_yaw = actor_yaw

	var sway_amp: float = 1.0
	if anim_state == "run" or anim_state == "dash" or anim_state == "slash" or anim_state.begins_with("attack"):
		sway_amp = 1.72
	elif anim_state == "walk":
		sway_amp = 1.28

	# Natural calm eye blink (~0.13s blink every 4.35s on deterministic anim_clock)
	var blink_cyc: float = fposmod(anim_clock + 1.7, 4.35)
	var blink_val: float = 0.0
	if blink_cyc < 0.13:
		blink_val = sin((blink_cyc / 0.13) * PI)

	_sync_shader_uniforms(anim_clock, sway_amp, blink_val, hit_flash_val, alpha_val, occluded_val)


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
		# Strictly sample the upright martial step-in cleave window [1.02s .. 1.76s] (never the 2.4s floor-bend!)
		var p: float = 0.0
		if state == "slash":
			p = fposmod(t, 1.35) / 1.35
		else:
			p = clampf(t / 0.38, 0.0, 1.0)
		sample_t = lerpf(1.02, 1.74, p)
	elif state == "dash":
		sample_t = 0.28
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


func _blend_bone_pose_rot(bname: String, target_quat: Quaternion, weight: float) -> void:
	var bi: int = _bidx(bname)
	if bi < 0:
		return
	var cur_q: Quaternion = skeleton.get_bone_pose_rotation(bi)
	skeleton.set_bone_pose_rotation(bi, cur_q.slerp(target_quat.normalized(), clampf(weight, 0.0, 1.0)))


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
	# Exact right-handed basis for Mixamo RightHand where -Z_bone is blade_dir_char and +X_bone is palm_normal_char:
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


func _apply_right_hand_sword_grip() -> void:
	# Curl all 4 fingers snugly around sword grip and wrap thumb across hilt
	for fname: String in ["Index", "Middle", "Ring", "Pinky"]:
		_rot_bone_local("mixamorig:RightHand" + fname + "1", Quaternion(Vector3.BACK, -1.42))
		_rot_bone_local("mixamorig:RightHand" + fname + "2", Quaternion(Vector3.BACK, -1.48))
		_rot_bone_local("mixamorig:RightHand" + fname + "3", Quaternion(Vector3.BACK, -1.05))
	_rot_bone_local("mixamorig:RightHandThumb1", Quaternion.from_euler(Vector3(0.35, 0.30, -0.58)))
	_rot_bone_local("mixamorig:RightHandThumb2", Quaternion.from_euler(Vector3(0.18, 0.0, -0.68)))
	_rot_bone_local("mixamorig:RightHandThumb3", Quaternion.from_euler(Vector3(0.0, 0.0, -0.45)))


func _apply_wuxia_combat_upper_body(state: String, t: float, combo_idx: int) -> void:
	if state == "idle":
		# 正手执剑待机：右肘微屈于右腰前侧，三尺青锋斜指前下方（+Z 前方偏左），姿态沉稳飘逸
		_aim_limb_char("mixamorig:RightArm", Vector3(-0.32, -0.88, 0.18), Vector3(0.85, 0.15, 0.48), 0.85)
		_aim_limb_char("mixamorig:RightForeArm", Vector3(-0.08, -0.45, 0.88), Vector3(0.92, 0.22, 0.18), 0.88)
		_aim_sword_hand_char(Vector3(0.26, -0.18, 0.95), Vector3(0.92, 0.25, -0.22), 0.92)
	elif state == "walk" or state == "run":
		# 执剑疾行：右手稳持剑柄于右侧腰际，剑尖斜向前外侧，绝不扫腿或穿胸
		_aim_limb_char("mixamorig:RightArm", Vector3(-0.38, -0.82, -0.12), Vector3(0.88, 0.15, 0.42), 0.82)
		_aim_limb_char("mixamorig:RightForeArm", Vector3(-0.18, -0.48, 0.85), Vector3(0.92, 0.18, 0.20), 0.85)
		_aim_sword_hand_char(Vector3(-0.22, -0.24, 0.94), Vector3(0.92, 0.20, 0.24), 0.90)
	elif state == "attack_1" or state == "attack_2" or state == "slash":
		var p: float = clampf(t / 0.36, 0.0, 1.0)
		var eff_combo: int = combo_idx
		if state == "slash":
			var cyc: float = fposmod(t, 1.35) / 1.35
			p = fposmod(cyc * 3.0, 1.0)
			eff_combo = int(floor(cyc * 3.0)) + 1
		var snap: float = smoothstep(0.0, 0.42, p)

		if eff_combo == 1 and state != "attack_2":
			# 一式·惊鸿斜劈：自右上方斜斩向左前方（+Z 主前方），左手后展剑指平衡，头胸挺拔
			var arm_d1: Vector3 = Vector3(-0.48, 0.28, 0.65).lerp(Vector3(0.24, -0.22, 0.92), snap)
			var fore_d1: Vector3 = Vector3(-0.22, 0.42, 0.82).lerp(Vector3(0.46, -0.26, 0.85), snap)
			var blade_d1: Vector3 = Vector3(-0.15, 0.62, 0.77).lerp(Vector3(0.62, -0.28, 0.73), snap)
			_aim_limb_char("mixamorig:RightArm", arm_d1, Vector3(0.65, 0.65, -0.25), 0.92)
			_aim_limb_char("mixamorig:RightForeArm", fore_d1, Vector3(0.55, 0.75, -0.25), 0.92)
			_aim_sword_hand_char(blade_d1, Vector3(0.45, 0.82, -0.32), 0.95)
			_aim_limb_char("mixamorig:LeftArm", Vector3(0.68, -0.45, -0.48), Vector3(-0.5, 0.5, 0.6), 0.80)
		elif eff_combo == 2 or state == "attack_2":
			# 二式·流云旋斩：自左前方向右前方宽幅平扫青锋
			var arm_d2: Vector3 = Vector3(0.22, -0.15, 0.92).lerp(Vector3(-0.68, -0.12, 0.68), snap)
			var fore_d2: Vector3 = Vector3(0.48, -0.10, 0.86).lerp(Vector3(-0.78, -0.08, 0.62), snap)
			var blade_d2: Vector3 = Vector3(0.68, 0.05, 0.72).lerp(Vector3(-0.76, 0.08, 0.64), snap)
			_aim_limb_char("mixamorig:RightArm", arm_d2, Vector3(-0.25, -0.88, 0.25), 0.92)
			_aim_limb_char("mixamorig:RightForeArm", fore_d2, Vector3(-0.25, -0.90, 0.25), 0.92)
			_aim_sword_hand_char(blade_d2, Vector3(0.0, -0.94, 0.32), 0.95)
		else:
			# 三式·破竹突刺：右臂向前笔直刺出三尺青锋（+Z 正前方），左手后掠剑指
			var arm_d3: Vector3 = Vector3(-0.35, -0.25, 0.55).lerp(Vector3(-0.08, 0.02, 0.99), snap)
			var fore_d3: Vector3 = Vector3(-0.15, -0.12, 0.96).lerp(Vector3(-0.02, 0.04, 0.998), snap)
			_aim_limb_char("mixamorig:RightArm", arm_d3, Vector3(0.88, 0.35, 0.12), 0.94)
			_aim_limb_char("mixamorig:RightForeArm", fore_d3, Vector3(0.90, 0.35, 0.10), 0.95)
			_aim_sword_hand_char(Vector3(0.02, 0.06, 0.998), Vector3(0.92, 0.36, -0.05), 0.96)
			_aim_limb_char("mixamorig:LeftArm", Vector3(0.62, -0.35, -0.68), Vector3(-0.5, 0.5, 0.5), 0.85)
	elif state == "cast_loop" or state == "cast_release":
		var lift: float = 1.0 if state == "cast_release" else (0.78 + 0.12 * sin(t * 5.5))
		_aim_limb_char("mixamorig:LeftArm", Vector3(0.32, 0.15 * lift, 0.92), Vector3(-0.85, 0.35, 0.25), 0.88)
		_aim_limb_char("mixamorig:LeftForeArm", Vector3(-0.10, 0.55 * lift, 0.82), Vector3(-0.85, 0.25, -0.20), 0.88)
		for fn: String in ["Ring", "Pinky"]:
			_rot_bone_local("mixamorig:LeftHand" + fn + "1", Quaternion(Vector3.BACK, 1.10))
			_rot_bone_local("mixamorig:LeftHand" + fn + "2", Quaternion(Vector3.BACK, 1.20))
	elif state == "hit":
		_rot_bone_local("mixamorig:Spine1", Quaternion.from_euler(Vector3(0.12, 0.0, -0.18)))
		_rot_bone_local("mixamorig:Spine2", Quaternion.from_euler(Vector3(0.08, 0.0, -0.14)))
	elif state == "down":
		var b_hips: int = _bidx("mixamorig:Hips")
		if b_hips >= 0:
			var hp: Vector3 = skeleton.get_bone_pose_position(b_hips)
			skeleton.set_bone_pose_position(b_hips, Vector3(hp.x, hp.y * 0.58, hp.z))
		_rot_bone_local("mixamorig:LeftUpLeg", Quaternion.from_euler(Vector3(0.0, 0.0, 0.95)))
		_rot_bone_local("mixamorig:LeftLeg", Quaternion.from_euler(Vector3(0.0, 0.0, -1.15)))
		_rot_bone_local("mixamorig:RightUpLeg", Quaternion.from_euler(Vector3(0.0, 0.0, -0.35)))
		_rot_bone_local("mixamorig:RightLeg", Quaternion.from_euler(Vector3(0.0, 0.0, -1.20)))


func _apply_head_neck_gaze(state: String, combat_delta: float) -> void:
	var b_neck: int = _bidx("mixamorig:Neck")
	var b_head: int = _bidx("mixamorig:Head")
	if b_neck < 0 or b_head < 0:
		return

	var target_yaw_add: float = 0.0
	var target_pitch_add: float = 0.0
	if has_gaze_target and is_inside_tree() and state != "down" and state != "hit":
		var head_w: Transform3D = skeleton.global_transform * skeleton.get_bone_global_pose(b_head)
		var to_tgt_w: Vector3 = gaze_target_world - head_w.origin
		if to_tgt_w.length_squared() > 0.04:
			var local_dir: Vector3 = (global_transform.basis.orthonormalized().inverse() * to_tgt_w).normalized()
			# Actor faces +Z in local space
			var raw_yaw: float = atan2(local_dir.x, local_dir.z)
			var raw_pitch: float = asin(clampf(local_dir.y, -0.8, 0.8))
			if absf(raw_yaw) < deg_to_rad(105.0):
				target_yaw_add = clampf(raw_yaw, deg_to_rad(-40.0), deg_to_rad(40.0))
				target_pitch_add = clampf(raw_pitch, deg_to_rad(-18.0), deg_to_rad(20.0))

	if combat_delta > 0.00001:
		var rate: float = minf(1.0, combat_delta * 8.5)
		_cur_gaze_yaw = lerpf(_cur_gaze_yaw, target_yaw_add, rate)
		_cur_gaze_pitch = lerpf(_cur_gaze_pitch, target_pitch_add, rate)
	elif not has_gaze_target:
		_cur_gaze_yaw = 0.0
		_cur_gaze_pitch = 0.0

	if absf(_cur_gaze_yaw) > 0.001 or absf(_cur_gaze_pitch) > 0.001:
		# Mixamo Neck/Head local +Y is up; X/Z twisted ~90° so +Y rotates yaw cleanly!
		_rot_bone_local("mixamorig:Neck", Quaternion(Vector3.UP, _cur_gaze_yaw * 0.35) * Quaternion(Vector3.FORWARD, -_cur_gaze_pitch * 0.35))
		_rot_bone_local("mixamorig:Head", Quaternion(Vector3.UP, _cur_gaze_yaw * 0.65) * Quaternion(Vector3.FORWARD, -_cur_gaze_pitch * 0.65))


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

	var b_head: int = _bidx("mixamorig:Head")
	if b_head >= 0 and is_inside_tree():
		var h_xf: Transform3D = skeleton.global_transform * skeleton.get_bone_global_pose(b_head)
		var b_ortho: Basis = h_xf.basis.orthonormalized()
		# Measured on gu_changqing.glb Mixamo Head: bone +X is face forward, +Y is up, +Z is character-right
		head_fwd_w = b_ortho.x.normalized()
		head_up_w = b_ortho.y.normalized()
		head_right_w = b_ortho.z.normalized()
		head_pos_w = h_xf.origin + head_up_w * 0.032 + head_fwd_w * 0.035

	if character_mat != null:
		character_mat.set_shader_parameter("head_center_world", head_pos_w)
		character_mat.set_shader_parameter("head_forward_world", head_fwd_w)
		character_mat.set_shader_parameter("head_up_world", head_up_w)
		character_mat.set_shader_parameter("head_right_world", head_right_w)
		character_mat.set_shader_parameter("sway_phase", sway_phase)
		character_mat.set_shader_parameter("sway_amp", sway_amp)
		character_mat.set_shader_parameter("sway_turn_lag", _turn_lag)
		character_mat.set_shader_parameter("blink_amount", blink_val)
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
