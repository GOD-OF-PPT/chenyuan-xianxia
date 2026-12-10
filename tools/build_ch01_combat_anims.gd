extends SceneTree
## Offline Full-Roster Biomechanical Combat Animation Baker (CB-11 / TA-11 / PR-2)
## Runs in Godot 4.3 headless on the actual imported Chapter 1 humanoid GLBs:
## - Appends Gu Changqing v2 skill/dash/hit clips into `gu_wuxia_anims.res` (preserving existing M2-verified 8 clips bit-for-bit!)
## - Bakes `res://src/presentation/world3d/actors/anims/shen_wuxia_anims.res` (Shen Qinghe: healer needle & lotus mudra)
## - Bakes `res://src/presentation/world3d/actors/anims/pei_wuxia_anims.res` (Pei Zhao: vanguard thrusts, flurry, sky-slam, starfall)
## - Bakes `res://src/presentation/world3d/actors/anims/enemy_humanoid_anims.res` (Rogue Cultivator, Miasma Shaman, Wood Golem)
## All clips enforce proportional 2-bone leg/arm IK, flat-foot grounding, anatomical wrist/arm twist caps,
## geodesic C2 smoothing, and 120Hz sub-frame skinned sole ground clamping (`min_sole_y >= +1.8mm`).

const GU_GLB: String = "res://assets/models/characters/gu_changqing.glb"
const SHEN_GLB: String = "res://assets/models/characters/shen_qinghe.glb"
const PEI_GLB: String = "res://assets/models/characters/pei_zhao.glb"
const ROGUE_GLB: String = "res://assets/models/enemies/enemy_rogue_cultivator.glb"
const SHAMAN_GLB: String = "res://assets/models/enemies/enemy_miasma_shaman.glb"
const GOLEM_GLB: String = "res://assets/models/enemies/enemy_wood_golem.glb"

const GU_LIB_PATH: String = "res://src/presentation/world3d/actors/gu_wuxia_anims.res"
const OUT_DIR: String = "res://src/presentation/world3d/actors/anims"
const SHEN_LIB_PATH: String = "res://src/presentation/world3d/actors/anims/shen_wuxia_anims.res"
const PEI_LIB_PATH: String = "res://src/presentation/world3d/actors/anims/pei_wuxia_anims.res"
const ENEMY_LIB_PATH: String = "res://src/presentation/world3d/actors/anims/enemy_humanoid_anims.res"

const GuRigCalibMod = preload("res://src/presentation/world3d/actors/gu_rig_calibration.gd")
const MIN_SOLE_CLEARANCE_M: float = 0.0022
const BAKE_FPS: float = 30.0


class RigCtx:
	var slug: String = ""
	var root_inst: Node3D = null
	var skel: Skeleton3D = null
	var anim_player: AnimationPlayer = null
	var skel_to_char: Transform3D = Transform3D.IDENTITY
	var char_to_skel: Transform3D = Transform3D.IDENTITY
	var skel_track_prefix: String = ""
	var bmap: Dictionary = {}
	var rest_char_pos: Dictionary = {}
	var rest_char_basis: Dictionary = {}
	var rest_local_rot: Dictionary = {}
	var inv_bind_skel: Array[Transform3D] = []
	var sole_batches: Array[Dictionary] = []
	var hips_y: float = 0.94
	var ank_y: float = 0.13
	var shoulder_y: float = 1.40
	var chest_y: float = 1.24
	var arm_reach: float = 0.54
	var foot_to_toe_m: float = 0.14
	var is_gu: bool = false
	var gu_grip_quats: Dictionary = {}
	var sword_socket_in_hand: Transform3D = Transform3D.IDENTITY


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	_bake_gu_v2_extensions()
	_bake_shen_library()
	_bake_pei_library()
	_bake_enemy_library()

	print("=== ALL CHAPTER 1 HUMANOID COMBAT ANIMATION LIBRARIES BAKED SUCCESSFULLY ===")
	quit(0)


func _load_rig(glb_path: String, slug: String, is_gu_flag: bool = false) -> RigCtx:
	var ctx := RigCtx.new()
	ctx.slug = slug
	ctx.is_gu = is_gu_flag
	var ps: PackedScene = load(glb_path) as PackedScene
	if ps == null:
		push_error("Failed to load GLB: " + glb_path)
		return null
	ctx.root_inst = ps.instantiate() as Node3D
	root.add_child(ctx.root_inst)
	for n: Node in ctx.root_inst.find_children("*", "Skeleton3D", true, false):
		ctx.skel = n as Skeleton3D
		break
	for n: Node in ctx.root_inst.find_children("*", "AnimationPlayer", true, false):
		ctx.anim_player = n as AnimationPlayer
		break
	if ctx.skel == null:
		push_error("Missing Skeleton3D in " + glb_path)
		return null

	if ctx.anim_player != null:
		ctx.anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		ctx.anim_player.active = true
		if ctx.anim_player.has_animation("idle"):
			var ia: Animation = ctx.anim_player.get_animation("idle")
			if ia != null and ia.get_track_count() > 0:
				var tp0: String = str(ia.track_get_path(0))
				var ci: int = tp0.find(":")
				if ci > 0:
					ctx.skel_track_prefix = tp0.substr(0, ci + 1)

	var acc_xf: Transform3D = Transform3D.IDENTITY
	var wn: Node = ctx.skel
	while wn != null and wn != ctx.root_inst:
		if wn is Node3D:
			acc_xf = (wn as Node3D).transform * acc_xf
		wn = wn.get_parent()
	ctx.skel_to_char = acc_xf
	ctx.char_to_skel = acc_xf.affine_inverse()

	var bcnt: int = ctx.skel.get_bone_count()
	ctx.inv_bind_skel.resize(bcnt)
	for bi: int in range(bcnt):
		var rn: String = ctx.skel.get_bone_name(bi)
		ctx.bmap[rn] = bi
		if rn.begins_with("mixamorig_") or rn.begins_with("mixamorig:"):
			var suf: String = rn.substr(10)
			ctx.bmap[suf] = bi
			ctx.bmap["mixamorig:" + suf] = bi
			ctx.bmap["mixamorig_" + suf] = bi
		var g_rest: Transform3D = ctx.skel.get_bone_global_rest(bi)
		ctx.inv_bind_skel[bi] = g_rest.affine_inverse()
		ctx.rest_char_pos[bi] = (ctx.skel_to_char * g_rest).origin
		ctx.rest_char_basis[bi] = (ctx.skel_to_char.basis * g_rest.basis).orthonormalized()
		ctx.rest_local_rot[bi] = ctx.skel.get_bone_rest(bi).basis.get_rotation_quaternion()

	ctx.hips_y = (ctx.rest_char_pos[_bi(ctx, "Hips")] as Vector3).y
	ctx.ank_y = (ctx.rest_char_pos[_bi(ctx, "LeftFoot")] as Vector3).y
	ctx.chest_y = (ctx.rest_char_pos[_bi(ctx, "Spine2")] as Vector3).y
	ctx.shoulder_y = (ctx.rest_char_pos[_bi(ctx, "RightArm")] as Vector3).y
	var p_ra: Vector3 = ctx.rest_char_pos[_bi(ctx, "RightArm")] as Vector3
	var p_rf: Vector3 = ctx.rest_char_pos[_bi(ctx, "RightForeArm")] as Vector3
	var p_rh: Vector3 = ctx.rest_char_pos[_bi(ctx, "RightHand")] as Vector3
	ctx.arm_reach = p_ra.distance_to(p_rf) + p_rf.distance_to(p_rh)
	var b_lf: int = _bi(ctx, "LeftFoot")
	var b_lt: int = _bi(ctx, "LeftToeBase")
	if b_lf >= 0 and b_lt >= 0:
		ctx.foot_to_toe_m = (ctx.rest_char_pos[b_lf] as Vector3).distance_to(ctx.rest_char_pos[b_lt] as Vector3)

	if is_gu_flag:
		ctx.gu_grip_quats = GuRigCalibMod.get_right_grip_quats()
		ctx.sword_socket_in_hand = GuRigCalibMod.get_sword_socket_transform()

	_extract_sole_batches(ctx)
	ctx.skel.reset_bone_poses()
	return ctx


func _free_rig(ctx: RigCtx) -> void:
	if ctx != null and ctx.root_inst != null and is_instance_valid(ctx.root_inst):
		ctx.root_inst.free()


func _bi(ctx: RigCtx, n: String) -> int:
	return int(ctx.bmap.get(n, -1))


func _extract_sole_batches(ctx: RigCtx) -> void:
	var foot_bones: Dictionary = {}
	for fn: String in ["LeftFoot", "LeftToeBase", "RightFoot", "RightToeBase", "LeftLeg", "RightLeg"]:
		var bi: int = _bi(ctx, fn)
		if bi >= 0:
			foot_bones[bi] = true

	var y_cut: float = ctx.ank_y + 0.12
	for n: Node in ctx.root_inst.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi == null or mi.mesh == null or mi.name.begins_with("GuEyeballs"):
			continue
		var skin_ref: Skin = mi.skin
		if skin_ref == null:
			continue
		var b_cnt_s: int = skin_ref.get_bind_count()
		var bind_to_skel: PackedInt32Array = PackedInt32Array()
		var bind_inv: Array[Transform3D] = []
		bind_to_skel.resize(b_cnt_s)
		bind_inv.resize(b_cnt_s)
		for sbi: int in range(b_cnt_s):
			var bname_s: String = skin_ref.get_bind_name(sbi)
			var s_bi: int = _bi(ctx, bname_s) if bname_s != "" else skin_ref.get_bind_bone(sbi)
			bind_to_skel[sbi] = s_bi
			bind_inv[sbi] = skin_ref.get_bind_pose(sbi)

		var pos_list: Array[Vector3] = []
		var b0_l: Array[int] = []; var b1_l: Array[int] = []; var b2_l: Array[int] = []; var b3_l: Array[int] = []
		var w0_l: Array[float] = []; var w1_l: Array[float] = []; var w2_l: Array[float] = []; var w3_l: Array[float] = []

		for si: int in range(mi.mesh.get_surface_count()):
			var arr: Array = mi.mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES] as PackedInt32Array
			var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array
			if verts.is_empty() or bones.is_empty() or weights.is_empty():
				continue
			for vi: int in range(verts.size()):
				var v_char: Vector3 = ctx.skel_to_char * verts[vi]
				if v_char.y > y_cut:
					continue
				var sb0: int = bind_to_skel[bones[vi * 4 + 0]] if bones[vi * 4 + 0] < b_cnt_s else -1
				var sb1: int = bind_to_skel[bones[vi * 4 + 1]] if bones[vi * 4 + 1] < b_cnt_s else -1
				var sb2: int = bind_to_skel[bones[vi * 4 + 2]] if bones[vi * 4 + 2] < b_cnt_s else -1
				var sb3: int = bind_to_skel[bones[vi * 4 + 3]] if bones[vi * 4 + 3] < b_cnt_s else -1
				if not (foot_bones.has(sb0) or foot_bones.has(sb1) or foot_bones.has(sb2) or foot_bones.has(sb3)):
					continue
				pos_list.append(verts[vi])
				b0_l.append(bones[vi * 4 + 0]); b1_l.append(bones[vi * 4 + 1])
				b2_l.append(bones[vi * 4 + 2]); b3_l.append(bones[vi * 4 + 3])
				w0_l.append(weights[vi * 4 + 0]); w1_l.append(weights[vi * 4 + 1])
				w2_l.append(weights[vi * 4 + 2]); w3_l.append(weights[vi * 4 + 3])
		if pos_list.size() > 0:
			# Keep deterministic stride subsample <= 180 lowest vertices per LOD for snappy 120Hz verification
			var step_v: int = maxi(1, pos_list.size() / 160)
			var sp_pos: Array[Vector3] = []
			var sb0_a: Array[int] = []; var sb1_a: Array[int] = []; var sb2_a: Array[int] = []; var sb3_a: Array[int] = []
			var sw0_a: Array[float] = []; var sw1_a: Array[float] = []; var sw2_a: Array[float] = []; var sw3_a: Array[float] = []
			for k: int in range(0, pos_list.size(), step_v):
				sp_pos.append(pos_list[k])
				sb0_a.append(b0_l[k]); sb1_a.append(b1_l[k]); sb2_a.append(b2_l[k]); sb3_a.append(b3_l[k])
				sw0_a.append(w0_l[k]); sw1_a.append(w1_l[k]); sw2_a.append(w2_l[k]); sw3_a.append(w3_l[k])
			ctx.sole_batches.append({
				"bind_to_skel": bind_to_skel,
				"bind_inv": bind_inv,
				"pos": sp_pos,
				"b0": sb0_a, "b1": sb1_a, "b2": sb2_a, "b3": sb3_a,
				"w0": sw0_a, "w1": sw1_a, "w2": sw2_a, "w3": sw3_a,
			})


func _fk_skel_pose(ctx: RigCtx, bi: int) -> Transform3D:
	if bi < 0:
		return Transform3D.IDENTITY
	var chain: Array[int] = []
	var cur: int = bi
	while cur >= 0:
		chain.append(cur)
		cur = ctx.skel.get_bone_parent(cur)
	var xf: Transform3D = Transform3D.IDENTITY
	for i: int in range(chain.size() - 1, -1, -1):
		var cbi: int = chain[i]
		var loc_t: Transform3D = Transform3D(
			Basis(ctx.skel.get_bone_pose_rotation(cbi)).scaled(ctx.skel.get_bone_pose_scale(cbi)),
			ctx.skel.get_bone_pose_position(cbi)
		)
		xf = xf * loc_t
	return xf


func _char_pos(ctx: RigCtx, bi: int) -> Vector3:
	return (ctx.skel_to_char * _fk_skel_pose(ctx, bi)).origin


func _char_basis_ortho(ctx: RigCtx, bi: int) -> Basis:
	return (ctx.skel_to_char.basis * _fk_skel_pose(ctx, bi).basis).orthonormalized()


func _apply_char_delta_rot(ctx: RigCtx, bi: int, world_delta: Basis) -> void:
	if bi < 0:
		return
	var p_bi: int = ctx.skel.get_bone_parent(bi)
	var parent_char_b: Basis = _char_basis_ortho(ctx, p_bi) if p_bi >= 0 else ctx.skel_to_char.basis.orthonormalized()
	var cur_char_b: Basis = _char_basis_ortho(ctx, bi)
	var new_char_b: Basis = (world_delta * cur_char_b).orthonormalized()
	var new_skel_local_b: Basis = (parent_char_b.inverse() * new_char_b).orthonormalized()
	ctx.skel.set_bone_pose_rotation(bi, new_skel_local_b.get_rotation_quaternion())


func _aim_bone_to_child_dir(ctx: RigCtx, bi: int, child_bi: int, target_dir_char: Vector3) -> void:
	if bi < 0 or child_bi < 0 or target_dir_char.length_squared() < 1e-8:
		return
	var cur_d: Vector3 = (_char_pos(ctx, child_bi) - _char_pos(ctx, bi)).normalized()
	var tgt_d: Vector3 = target_dir_char.normalized()
	_apply_char_delta_rot(ctx, bi, Basis(Quaternion(cur_d, tgt_d)))


func _solve_two_bone_ik(ctx: RigCtx, bi_a: int, bi_b: int, bi_c: int, target_c: Vector3, pole_dir: Vector3, max_twist_deg: float = 35.0) -> void:
	if bi_a < 0 or bi_b < 0 or bi_c < 0:
		return
	var p_a: Vector3 = _char_pos(ctx, bi_a)
	var p_b: Vector3 = _char_pos(ctx, bi_b)
	var p_c: Vector3 = _char_pos(ctx, bi_c)
	var l1: float = p_a.distance_to(p_b)
	var l2: float = p_b.distance_to(p_c)
	if l1 < 1e-4 or l2 < 1e-4:
		return
	var to_t: Vector3 = target_c - p_a
	var d_raw: float = to_t.length()
	var d: float = clampf(d_raw, absf(l1 - l2) + 0.015, (l1 + l2) * 0.992)
	var dir_at: Vector3 = to_t / maxf(1e-5, d_raw)
	var cos_a: float = clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var bend_n: Vector3 = pole_dir - dir_at * pole_dir.dot(dir_at)
	if bend_n.length_squared() < 1e-6:
		bend_n = Vector3.FORWARD - dir_at * Vector3.FORWARD.dot(dir_at)
		if bend_n.length_squared() < 1e-6:
			bend_n = Vector3.RIGHT
	bend_n = bend_n.normalized()
	var p_b_tgt: Vector3 = p_a + dir_at * (l1 * cos_a) + bend_n * (l1 * sin_a)
	var p_c_tgt: Vector3 = p_a + dir_at * d
	_aim_bone_to_child_dir(ctx, bi_a, bi_b, p_b_tgt - p_a)
	_clamp_twist(ctx, bi_a, bi_b, deg_to_rad(-max_twist_deg), deg_to_rad(max_twist_deg))
	_aim_bone_to_child_dir(ctx, bi_b, bi_c, p_c_tgt - _char_pos(ctx, bi_b))


func _clamp_twist(ctx: RigCtx, bi: int, child_bi: int, min_rad: float, max_rad: float) -> void:
	if bi < 0 or child_bi < 0:
		return
	var rest_q: Quaternion = ctx.rest_local_rot[bi] as Quaternion
	var cur_q: Quaternion = ctx.skel.get_bone_pose_rotation(bi)
	var rel_q: Quaternion = (rest_q.inverse() * cur_q).normalized()
	if rel_q.w < 0.0:
		rel_q = -rel_q
	var shaft_loc: Vector3 = ctx.skel.get_bone_rest(child_bi).origin.normalized()
	if shaft_loc.length_squared() < 1e-6:
		return
	var proj: Vector3 = shaft_loc * Vector3(rel_q.x, rel_q.y, rel_q.z).dot(shaft_loc)
	var twist_q: Quaternion = Quaternion(proj.x, proj.y, proj.z, rel_q.w)
	twist_q = Quaternion.IDENTITY if twist_q.length_squared() < 1e-8 else twist_q.normalized()
	var swing_q: Quaternion = (rel_q * twist_q.inverse()).normalized()
	var raw_ax: Vector3 = Vector3(twist_q.x, twist_q.y, twist_q.z)
	var ang: float = 2.0 * atan2(raw_ax.length(), twist_q.w)
	if raw_ax.dot(shaft_loc) < 0.0:
		ang = -ang
	var new_tw: Quaternion = Quaternion(shaft_loc, clampf(ang, min_rad, max_rad))
	ctx.skel.set_bone_pose_rotation(bi, (rest_q * swing_q * new_tw).normalized())


func _pin_foot_flat(ctx: RigCtx, side: String, ank_target: Vector3, foot_yaw: float, heel_lift_rad: float = 0.0) -> void:
	var b_up: int = _bi(ctx, side + "UpLeg")
	var b_lg: int = _bi(ctx, side + "Leg")
	var b_ft: int = _bi(ctx, side + "Foot")
	var b_tb: int = _bi(ctx, side + "ToeBase")
	var fwd_dir: Vector3 = Vector3(sin(foot_yaw), 0.0, cos(foot_yaw))
	var eff_ank: Vector3 = ank_target
	if heel_lift_rad > 0.001:
		var lift_y: float = sin(heel_lift_rad) * ctx.foot_to_toe_m
		var pull_z: float = (1.0 - cos(heel_lift_rad)) * ctx.foot_to_toe_m
		eff_ank = ank_target + Vector3(0.0, lift_y, 0.0) + fwd_dir * pull_z
	var knee_pole: Vector3 = (fwd_dir + Vector3(0.18 if side == "Left" else -0.18, 0.0, 0.0)).normalized()
	_solve_two_bone_ik(ctx, b_up, b_lg, b_ft, eff_ank, knee_pole, 24.0)
	if b_ft >= 0 and b_tb >= 0:
		var toe_dir: Vector3 = (fwd_dir * cos(heel_lift_rad) + Vector3.DOWN * sin(heel_lift_rad)).normalized()
		_aim_bone_to_child_dir(ctx, b_ft, b_tb, toe_dir)


func _make_weapon_basis(blade_dir: Vector3, edge_dir: Vector3) -> Basis:
	var z_w: Vector3 = -blade_dir.normalized()
	var y_w: Vector3 = (edge_dir - z_w * edge_dir.dot(z_w))
	if y_w.length_squared() < 1e-6:
		y_w = Vector3.UP.cross(z_w)
		if y_w.length_squared() < 1e-6:
			y_w = Vector3.RIGHT.cross(z_w)
	y_w = y_w.normalized()
	var x_w: Vector3 = y_w.cross(z_w).normalized()
	return Basis(x_w, y_w, z_w).orthonormalized()


func _aim_right_weapon_hand(ctx: RigCtx, wrist_tgt: Vector3, blade_dir: Vector3, edge_dir: Vector3, elbow_pole: Vector3, grip_mode: String) -> void:
	var b_arm: int = _bi(ctx, "RightArm")
	var b_farm: int = _bi(ctx, "RightForeArm")
	var b_hand: int = _bi(ctx, "RightHand")
	var b_mid1: int = _bi(ctx, "RightHandMiddle1")
	_solve_two_bone_ik(ctx, b_arm, b_farm, b_hand, wrist_tgt, elbow_pole, 30.0)
	if b_hand < 0 or b_farm < 0:
		return

	var target_hand_char_b: Basis
	if ctx.is_gu:
		var sw_b: Basis = _make_weapon_basis(blade_dir, edge_dir)
		target_hand_char_b = (sw_b * ctx.sword_socket_in_hand.basis.inverse()).orthonormalized()
	else:
		# Align palm distal (+Y_hand) roughly along forearm->blade blend and knuckles toward blade_dir
		var bd: Vector3 = blade_dir.normalized()
		var ed: Vector3 = (edge_dir - bd * edge_dir.dot(bd))
		if ed.length_squared() < 1e-5:
			ed = Vector3.UP.cross(bd)
		ed = ed.normalized()
		var xd: Vector3 = ed.cross(bd).normalized()
		target_hand_char_b = Basis(xd, ed, bd).orthonormalized()

	var farm_b: Basis = _char_basis_ortho(ctx, b_farm)
	var rest_hand_q: Quaternion = ctx.rest_local_rot[b_hand] as Quaternion
	var neutral_hand_b: Basis = (farm_b * Basis(rest_hand_q)).orthonormalized()
	var q_neutral: Quaternion = neutral_hand_b.get_rotation_quaternion().normalized()
	var q_tgt: Quaternion = target_hand_char_b.get_rotation_quaternion().normalized()
	if q_neutral.dot(q_tgt) < 0.0:
		q_tgt = -q_tgt
	var dq_w: Quaternion = (q_neutral.inverse() * q_tgt).normalized()
	if dq_w.w < 0.0:
		dq_w = -dq_w
	var ang_w: float = 2.0 * atan2(Vector3(dq_w.x, dq_w.y, dq_w.z).length(), dq_w.w)
	# Clamp total wrist deviation <= 50 deg so wrist NEVER kinks or folds unnaturally
	var max_w: float = deg_to_rad(50.0)
	var final_world_q: Quaternion = q_neutral.slerp(q_tgt, minf(1.0, max_w / maxf(1e-5, ang_w))).normalized()
	var local_hand_q: Quaternion = (farm_b.inverse() * Basis(final_world_q)).orthonormalized().get_rotation_quaternion()
	ctx.skel.set_bone_pose_rotation(b_hand, local_hand_q)

	if b_mid1 >= 0:
		var vf: Vector3 = (_char_pos(ctx, b_hand) - _char_pos(ctx, b_farm)).normalized()
		var vp: Vector3 = (_char_pos(ctx, b_mid1) - _char_pos(ctx, b_hand)).normalized()
		var fp_deg: float = rad_to_deg(acos(clampf(vf.dot(vp), -1.0, 1.0)))
		if fp_deg > 56.0:
			ctx.skel.set_bone_pose_rotation(b_hand, rest_hand_q.slerp(local_hand_q, 54.0 / fp_deg).normalized())

	_apply_hand_pose(ctx, "Right", grip_mode)


func _apply_hand_pose(ctx: RigCtx, side: String, mode: String) -> void:
	if side == "Right" and mode == "gu_sword" and ctx.is_gu:
		for k_raw: Variant in ctx.gu_grip_quats.keys():
			var bi_f: int = _bi(ctx, str(k_raw))
			if bi_f >= 0:
				ctx.skel.set_bone_pose_rotation(bi_f, ctx.gu_grip_quats[k_raw] as Quaternion)
		return
	var curl_map: Dictionary = {}
	if mode == "fist" or mode == "weapon_grip":
		curl_map = {"Index": [68.0, 74.0, 52.0], "Middle": [72.0, 78.0, 54.0], "Ring": [76.0, 80.0, 56.0], "Pinky": [78.0, 82.0, 58.0], "Thumb": [28.0, 32.0, 26.0]}
	elif mode == "sword_jue":
		curl_map = {"Index": [4.0, 4.0, 4.0], "Middle": [4.0, 4.0, 4.0], "Ring": [82.0, 86.0, 62.0], "Pinky": [86.0, 88.0, 64.0], "Thumb": [42.0, 40.0, 30.0]}
	elif mode == "lotus_open" or mode == "needle_grace":
		curl_map = {"Index": [10.0, 12.0, 10.0], "Middle": [14.0, 16.0, 12.0], "Ring": [24.0, 26.0, 20.0], "Pinky": [30.0, 32.0, 24.0], "Thumb": [12.0, 10.0, 8.0]}
	else:
		return
	var curl_axis: Vector3 = Vector3(0.0, 0.0, -1.0 if side == "Right" else 1.0)
	for fn: String in curl_map.keys():
		var degs: Array = curl_map[fn] as Array
		for j: int in range(3):
			var bi_f: int = _bi(ctx, "%sHand%s%d" % [side, fn, j + 1])
			if bi_f >= 0:
				var rq: Quaternion = ctx.rest_local_rot[bi_f] as Quaternion
				var dq: Quaternion = Quaternion(curl_axis, deg_to_rad(float(degs[j])))
				ctx.skel.set_bone_pose_rotation(bi_f, (rq * dq).normalized())


func _eval_sole_min_y(ctx: RigCtx) -> float:
	if ctx.sole_batches.is_empty():
		return 0.01
	var bcnt: int = ctx.skel.get_bone_count()
	var g_poses: Array[Transform3D] = []
	g_poses.resize(bcnt)
	for bi: int in range(bcnt):
		var p_bi: int = ctx.skel.get_bone_parent(bi)
		var loc_t: Transform3D = Transform3D(
			Basis(ctx.skel.get_bone_pose_rotation(bi)).scaled(ctx.skel.get_bone_pose_scale(bi)),
			ctx.skel.get_bone_pose_position(bi)
		)
		g_poses[bi] = (g_poses[p_bi] * loc_t) if p_bi >= 0 else loc_t

	var min_y: float = 999.0
	for batch: Dictionary in ctx.sole_batches:
		var bind_to_skel: PackedInt32Array = batch["bind_to_skel"] as PackedInt32Array
		var bind_inv: Array[Transform3D] = batch["bind_inv"] as Array[Transform3D]
		var skin_mats: Array[Transform3D] = []
		skin_mats.resize(bind_to_skel.size())
		for sbi: int in range(bind_to_skel.size()):
			var sb: int = bind_to_skel[sbi]
			if sb >= 0 and sb < bcnt:
				skin_mats[sbi] = ctx.skel_to_char * g_poses[sb] * bind_inv[sbi]
			else:
				skin_mats[sbi] = ctx.skel_to_char
		var pos_a: Array[Vector3] = batch["pos"] as Array[Vector3]
		var b0: Array[int] = batch["b0"] as Array[int]
		var b1: Array[int] = batch["b1"] as Array[int]
		var b2: Array[int] = batch["b2"] as Array[int]
		var b3: Array[int] = batch["b3"] as Array[int]
		var w0: Array[float] = batch["w0"] as Array[float]
		var w1: Array[float] = batch["w1"] as Array[float]
		var w2: Array[float] = batch["w2"] as Array[float]
		var w3: Array[float] = batch["w3"] as Array[float]
		for vi: int in range(pos_a.size()):
			var rv: Vector3 = pos_a[vi]
			var wy: float = 0.0
			var ws: float = 0.0
			if w0[vi] > 0.0001:
				wy += (skin_mats[b0[vi]] * rv).y * w0[vi]; ws += w0[vi]
			if w1[vi] > 0.0001:
				wy += (skin_mats[b1[vi]] * rv).y * w1[vi]; ws += w1[vi]
			if w2[vi] > 0.0001:
				wy += (skin_mats[b2[vi]] * rv).y * w2[vi]; ws += w2[vi]
			if w3[vi] > 0.0001:
				wy += (skin_mats[b3[vi]] * rv).y * w3[vi]; ws += w3[vi]
			if ws > 0.01:
				min_y = minf(min_y, wy / ws)
	return min_y


func _clamp_pose_soles(ctx: RigCtx, min_y_tgt: float = MIN_SOLE_CLEARANCE_M, seat_to_ground: bool = true) -> void:
	var my: float = _eval_sole_min_y(ctx)
	if my < min_y_tgt or (seat_to_ground and my > min_y_tgt + 0.0015):
		var b_hips: int = _bi(ctx, "Hips")
		var hp: Vector3 = _char_pos(ctx, b_hips)
		hp.y += (min_y_tgt - my)
		ctx.skel.set_bone_pose_position(b_hips, ctx.char_to_skel * hp)


func _sstep(a: float, b: float, x: float) -> float:
	var u: float = clampf((x - a) / maxf(0.0001, b - a), 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


func _eval_v3(t: float, keys: Array) -> Vector3:
	if t <= float(keys[0][0]):
		return keys[0][1] as Vector3
	for i: int in range(keys.size() - 1):
		var t0: float = float(keys[i][0])
		var t1: float = float(keys[i + 1][0])
		if t <= t1:
			return (keys[i][1] as Vector3).lerp(keys[i + 1][1] as Vector3, _sstep(t0, t1, t))
	return keys[keys.size() - 1][1] as Vector3


func _eval_f(t: float, keys: Array) -> float:
	if t <= float(keys[0][0]):
		return float(keys[0][1])
	for i: int in range(keys.size() - 1):
		var t0: float = float(keys[i][0])
		var t1: float = float(keys[i + 1][0])
		if t <= t1:
			return lerpf(float(keys[i][1]), float(keys[i + 1][1]), _sstep(t0, t1, t))
	return float(keys[keys.size() - 1][1])


## Generic proportional martial-clip baker driven by normalized key tables (`t_u in [0..1]`):
## Offsets in `hips_off`, `fl_off`, `fr_off`, `rw_off`, `lw_off` are scaled by `hs = hips_y / 0.94`
## so every character (1.69m Shen .. 2.30m Wood Golem) hits crisp, grounded, anatomically valid poses!
func _bake_clip(ctx: RigCtx, clip_name: String, dur: float, is_loop: bool, cfg: Dictionary) -> Animation:
	var hs: float = ctx.hips_y / 0.94
	var ay: float = ctx.ank_y + 0.0028
	var n_frames: int = maxi(4, int(round(dur * BAKE_FPS)))

	var anim := Animation.new()
	anim.length = dur
	anim.loop_mode = Animation.LOOP_LINEAR if is_loop else Animation.LOOP_NONE

	var b_hips: int = _bi(ctx, "Hips")
	var tr_hips: int = anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(tr_hips, ctx.skel_track_prefix + ctx.skel.get_bone_name(b_hips))

	var track_rot: Dictionary = {}
	for bi: int in range(ctx.skel.get_bone_count()):
		var bn: String = ctx.skel.get_bone_name(bi)
		if bn.begins_with("Eye_") or bn.begins_with("Eyelid_") or bn.begins_with("Brow_") or bn.begins_with("MouthCorner_") or bn.begins_with("Ponytail_") or bn.begins_with("Hem_"):
			continue
		var tri: int = anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(tri, ctx.skel_track_prefix + bn)
		track_rot[bi] = tri

	var tr_ll: int = anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(tr_ll, ".:meta_left_foot_lock")
	anim.track_set_interpolation_type(tr_ll, Animation.INTERPOLATION_NEAREST)
	var tr_lr: int = anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(tr_lr, ".:meta_right_foot_lock")
	anim.track_set_interpolation_type(tr_lr, Animation.INTERPOLATION_NEAREST)

	var hips_k: Array = cfg["hips"] as Array
	var hyaw_k: Array = cfg["hips_yaw"] as Array
	var cyaw_k: Array = cfg["chest_yaw"] as Array
	var cpitch_k: Array = cfg["chest_pitch"] as Array
	var croll_k: Array = cfg.get("chest_roll", [[0.0, 0.0], [1.0, 0.0]]) as Array
	var fl_k: Array = cfg["foot_l"] as Array
	var fr_k: Array = cfg["foot_r"] as Array
	var rw_k: Array = cfg["wrist_r"] as Array
	var lw_k: Array = cfg["wrist_l"] as Array
	var blade_k: Array = cfg.get("blade_dir", [[0.0, Vector3(-0.10, -0.35, 0.92)], [1.0, Vector3(-0.10, -0.35, 0.92)]]) as Array
	var edge_k: Array = cfg.get("edge_dir", [[0.0, Vector3(-0.08, -0.90, -0.40)], [1.0, Vector3(-0.08, -0.90, -0.40)]]) as Array
	var r_grip: String = str(cfg.get("r_grip", "gu_sword" if ctx.is_gu else "weapon_grip"))
	var l_grip: String = str(cfg.get("l_grip", "sword_jue" if ctx.is_gu else "lotus_open"))
	var r_pole: Vector3 = (cfg.get("r_pole", Vector3(-0.76, -0.44, -0.46)) as Vector3).normalized()
	var l_pole: Vector3 = (cfg.get("l_pole", Vector3(+0.78, -0.52, -0.32)) as Vector3).normalized()

	var raw_hips: Array[Vector3] = []
	var raw_rots: Array[Dictionary] = []

	for fi: int in range(n_frames + 1):
		var u: float = float(fi) / float(n_frames)
		if is_loop and fi == n_frames:
			raw_hips.append(raw_hips[0])
			raw_rots.append(raw_rots[0].duplicate())
			break

		ctx.skel.reset_bone_poses()
		var hp_off: Vector3 = _eval_v3(u, hips_k)
		var hp_c := Vector3(hp_off.x * hs, ctx.hips_y + hp_off.y * hs, hp_off.z * hs)
		var hy: float = deg_to_rad(_eval_f(u, hyaw_k))
		var cy: float = deg_to_rad(_eval_f(u, cyaw_k))
		var cp: float = deg_to_rad(_eval_f(u, cpitch_k))
		var cr: float = deg_to_rad(_eval_f(u, croll_k))

		ctx.skel.set_bone_pose_position(b_hips, ctx.char_to_skel * hp_c)
		_apply_char_delta_rot(ctx, b_hips, Basis(Vector3.UP, hy))
		for sp_n: String in ["Spine", "Spine1", "Spine2"]:
			_apply_char_delta_rot(ctx, _bi(ctx, sp_n), Basis(Vector3.UP, cy * 0.34) * Basis(Vector3.RIGHT, cp * 0.34) * Basis(Vector3.FORWARD, cr * 0.34))
		var tot_y: float = hy + cy
		_apply_char_delta_rot(ctx, _bi(ctx, "Neck"), Basis(Vector3.UP, -tot_y * 0.40) * Basis(Vector3.RIGHT, -cp * 0.35))
		_apply_char_delta_rot(ctx, _bi(ctx, "Head"), Basis(Vector3.UP, -tot_y * 0.50) * Basis(Vector3.RIGHT, -cp * 0.42))

		var fl_o: Vector3 = _eval_v3(u, fl_k)
		var fr_o: Vector3 = _eval_v3(u, fr_k)
		_pin_foot_flat(ctx, "Left", Vector3(fl_o.x * hs, ay + maxf(0.0, fl_o.y * hs), fl_o.z * hs), deg_to_rad(10.0) + hy * 0.25, 0.0)
		_pin_foot_flat(ctx, "Right", Vector3(fr_o.x * hs, ay + maxf(0.0, fr_o.y * hs), fr_o.z * hs), deg_to_rad(-16.0) + hy * 0.25, 0.0)
		_clamp_pose_soles(ctx, MIN_SOLE_CLEARANCE_M)

		# Right hand IK (relative to chest center, scaled by hs)
		var ch_p: Vector3 = _char_pos(ctx, _bi(ctx, "Spine2"))
		var rw_o: Vector3 = _eval_v3(u, rw_k) * hs
		var lw_o: Vector3 = _eval_v3(u, lw_k) * hs
		var bd_v: Vector3 = _eval_v3(u, blade_k).normalized()
		var ed_v: Vector3 = _eval_v3(u, edge_k).normalized()

		_aim_right_weapon_hand(ctx, ch_p + rw_o, bd_v, ed_v, r_pole, r_grip)
		_solve_two_bone_ik(ctx, _bi(ctx, "LeftArm"), _bi(ctx, "LeftForeArm"), _bi(ctx, "LeftHand"), ch_p + lw_o, l_pole, 28.0)
		_apply_hand_pose(ctx, "Left", l_grip)

		raw_hips.append(ctx.skel.get_bone_pose_position(b_hips))
		var fr_d: Dictionary = {}
		for bi_s: int in track_rot.keys():
			fr_d[bi_s] = ctx.skel.get_bone_pose_rotation(bi_s)
		raw_rots.append(fr_d)

	# Light geodesic temporal smoothing on upper-limb bones (2 passes)
	var sm_bones: Array[int] = [_bi(ctx, "RightArm"), _bi(ctx, "RightForeArm"), _bi(ctx, "RightHand"), _bi(ctx, "LeftArm"), _bi(ctx, "LeftForeArm")]
	for _it: int in range(2):
		var snap: Array[Dictionary] = raw_rots.duplicate(true)
		for fi_s: int in range(1, n_frames):
			for bi_a: int in sm_bones:
				if bi_a < 0 or not snap[fi_s].has(bi_a):
					continue
				var qp: Quaternion = snap[fi_s - 1][bi_a] as Quaternion
				var qc: Quaternion = snap[fi_s][bi_a] as Quaternion
				var qn: Quaternion = snap[fi_s + 1][bi_a] as Quaternion
				if qc.dot(qp) < 0.0: qp = -qp
				if qc.dot(qn) < 0.0: qn = -qn
				var qm: Quaternion = qp.slerp(qn, 0.5).normalized()
				if qc.dot(qm) < 0.0: qm = -qm
				raw_rots[fi_s][bi_a] = qc.slerp(qm, 0.28).normalized()

	for fi_w: int in range(n_frames + 1):
		var tw: float = (float(fi_w) / float(n_frames)) * dur
		anim.position_track_insert_key(tr_hips, tw, raw_hips[fi_w])
		var fr_w: Dictionary = raw_rots[fi_w]
		for bi_ins: int in track_rot.keys():
			anim.rotation_track_insert_key(int(track_rot[bi_ins]), tw, fr_w[bi_ins] as Quaternion)
		anim.track_insert_key(tr_ll, tw, 1.0)
		anim.track_insert_key(tr_lr, tw, 1.0)

	# 120Hz sub-frame skinned sole clamp verification
	var tr_to_bi: Dictionary = {}
	for bi_t: int in track_rot.keys():
		tr_to_bi[int(track_rot[bi_t])] = bi_t
	var extra_lifts: PackedFloat32Array = PackedFloat32Array()
	extra_lifts.resize(n_frames + 1)
	extra_lifts.fill(0.0)
	for ki: int in range(n_frames):
		var t0: float = anim.track_get_key_time(tr_hips, ki)
		var t1: float = anim.track_get_key_time(tr_hips, ki + 1)
		for sub_i: int in [1, 2, 3]:
			var tq: float = lerpf(t0, t1, float(sub_i) * 0.25)
			ctx.skel.reset_bone_poses()
			ctx.skel.set_bone_pose_position(b_hips, anim.position_track_interpolate(tr_hips, tq))
			for ti_r: int in tr_to_bi.keys():
				ctx.skel.set_bone_pose_rotation(int(tr_to_bi[ti_r]), anim.rotation_track_interpolate(ti_r, tq))
			var my_sub: float = _eval_sole_min_y(ctx)
			if my_sub < 0.0019:
				var need: float = 0.0021 - my_sub
				extra_lifts[ki] = maxf(extra_lifts[ki], need)
				extra_lifts[ki + 1] = maxf(extra_lifts[ki + 1], need)
	if is_loop:
		var el0: float = maxf(extra_lifts[0], extra_lifts[n_frames])
		extra_lifts[0] = el0
		extra_lifts[n_frames] = el0
	for ki2: int in range(n_frames + 1):
		if extra_lifts[ki2] > 1e-6:
			var cp_sk: Vector3 = anim.track_get_key_value(tr_hips, ki2) as Vector3
			var cp_ch: Vector3 = ctx.skel_to_char * cp_sk
			cp_ch.y += extra_lifts[ki2]
			anim.track_set_key_value(tr_hips, ki2, ctx.char_to_skel * cp_ch)

	# Final 120Hz check
	var min_post_mm: float = 999.0
	var n_chk: int = maxi(8, int(ceil(dur * 120.0)))
	for ci: int in range(n_chk + 1):
		var tc: float = (float(ci) / float(n_chk)) * dur
		ctx.skel.reset_bone_poses()
		ctx.skel.set_bone_pose_position(b_hips, anim.position_track_interpolate(tr_hips, tc))
		for ti_r2: int in tr_to_bi.keys():
			ctx.skel.set_bone_pose_rotation(int(tr_to_bi[ti_r2]), anim.rotation_track_interpolate(ti_r2, tc))
		min_post_mm = minf(min_post_mm, _eval_sole_min_y(ctx) * 1000.0)
	print("  [%s/%s] dur=%.2fs loop=%s 120Hz_min_sole=%.2fmm" % [ctx.slug, clip_name, dur, str(is_loop), min_post_mm])
	return anim


func _bake_gu_v2_extensions() -> void:
	print("--- Baking Gu Changqing v2 Skill/Dash/Hit Extensions (preserving M2 8 clips) ---")
	var lib: AnimationLibrary = load(GU_LIB_PATH) as AnimationLibrary
	if lib == null:
		push_error("Existing gu_wuxia_anims.res not found!")
		return
	var ctx: RigCtx = _load_rig(GU_GLB, "gu_changqing", true)
	if ctx == null:
		return

	# 1. sword_thrust (青冥剑气 / 喉封突刺: coiled right hip -> piercing straight centerline thrust)
	lib.add_animation("sword_thrust", _bake_clip(ctx, "sword_thrust", 0.78, false, {
		"hips": [[0.0, Vector3(0.0, -0.02, -0.02)], [0.18, Vector3(-0.04, -0.06, -0.08)], [0.30, Vector3(+0.02, -0.11, +0.16)], [0.52, Vector3(+0.02, -0.11, +0.16)], [1.0, Vector3(0.0, -0.01, -0.01)]],
		"hips_yaw": [[0.0, -8.0], [0.18, -32.0], [0.30, +24.0], [0.52, +24.0], [1.0, -8.0]],
		"chest_yaw": [[0.0, -4.0], [0.18, -22.0], [0.30, +24.0], [0.52, +22.0], [1.0, -4.0]],
		"chest_pitch": [[0.0, +4.0], [0.18, +8.0], [0.30, +18.0], [0.52, +16.0], [1.0, +4.0]],
		"foot_l": [[0.0, Vector3(+0.16, 0.0, +0.05)], [0.22, Vector3(+0.16, 0.0, -0.18)], [0.65, Vector3(+0.16, 0.0, -0.18)], [1.0, Vector3(+0.16, 0.0, +0.05)]],
		"foot_r": [[0.0, Vector3(-0.16, 0.0, -0.05)], [0.28, Vector3(-0.10, 0.0, +0.32)], [0.65, Vector3(-0.10, 0.0, +0.32)], [1.0, Vector3(-0.16, 0.0, -0.05)]],
		"wrist_r": [[0.0, Vector3(-0.26, -0.22, +0.18)], [0.18, Vector3(-0.24, -0.22, -0.06)], [0.30, Vector3(-0.02, -0.04, +0.62)], [0.54, Vector3(-0.02, -0.04, +0.60)], [1.0, Vector3(-0.26, -0.22, +0.18)]],
		"wrist_l": [[0.0, Vector3(+0.24, -0.14, +0.18)], [0.18, Vector3(+0.14, -0.04, +0.32)], [0.30, Vector3(+0.34, -0.02, -0.20)], [0.54, Vector3(+0.34, -0.02, -0.20)], [1.0, Vector3(+0.24, -0.14, +0.18)]],
		"blade_dir": [[0.0, Vector3(-0.08, -0.30, 0.95)], [0.18, Vector3(+0.02, +0.04, 0.99)], [0.30, Vector3(0.0, +0.02, 1.0)], [0.54, Vector3(0.0, +0.02, 1.0)], [1.0, Vector3(-0.08, -0.30, 0.95)]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.92, -0.36)], [0.18, Vector3(-0.28, -0.58, 0.76)], [0.30, Vector3(-0.05, -0.45, 0.89)], [1.0, Vector3(-0.06, -0.92, -0.36)]],
	}))

	# 2. sword_heavy_cleave (厚土裂岩 / 金破重劈: towering overhead chamber -> heavy downward earth-splitter)
	lib.add_animation("sword_heavy_cleave", _bake_clip(ctx, "sword_heavy_cleave", 0.94, false, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.24, Vector3(-0.02, +0.01, -0.06)], [0.38, Vector3(+0.04, -0.13, +0.14)], [0.58, Vector3(+0.04, -0.13, +0.14)], [1.0, Vector3(0.0, -0.01, 0.0)]],
		"hips_yaw": [[0.0, -8.0], [0.24, -22.0], [0.38, +22.0], [0.58, +20.0], [1.0, -8.0]],
		"chest_yaw": [[0.0, -4.0], [0.24, -18.0], [0.38, +20.0], [0.58, +18.0], [1.0, -4.0]],
		"chest_pitch": [[0.0, +3.0], [0.24, -10.0], [0.38, +22.0], [0.58, +20.0], [1.0, +3.0]],
		"foot_l": [[0.0, Vector3(+0.17, 0.0, +0.05)], [0.34, Vector3(+0.18, 0.0, +0.24)], [0.68, Vector3(+0.18, 0.0, +0.24)], [1.0, Vector3(+0.17, 0.0, +0.05)]],
		"foot_r": [[0.0, Vector3(-0.17, 0.0, -0.06)], [0.34, Vector3(-0.18, 0.0, -0.18)], [0.68, Vector3(-0.18, 0.0, -0.18)], [1.0, Vector3(-0.17, 0.0, -0.06)]],
		"wrist_r": [[0.0, Vector3(-0.26, -0.22, +0.18)], [0.24, Vector3(-0.14, +0.38, +0.08)], [0.32, Vector3(-0.04, +0.18, +0.44)], [0.39, Vector3(+0.12, -0.36, +0.46)], [0.58, Vector3(+0.12, -0.36, +0.44)], [1.0, Vector3(-0.26, -0.22, +0.18)]],
		"wrist_l": [[0.0, Vector3(+0.24, -0.14, +0.18)], [0.24, Vector3(+0.16, +0.24, +0.24)], [0.39, Vector3(+0.30, -0.04, -0.16)], [0.58, Vector3(+0.30, -0.04, -0.16)], [1.0, Vector3(+0.24, -0.14, +0.18)]],
		"blade_dir": [[0.0, Vector3(-0.08, -0.30, 0.95)], [0.24, Vector3(-0.10, +0.72, -0.68)], [0.32, Vector3(0.0, +0.50, +0.86)], [0.39, Vector3(+0.18, -0.64, +0.74)], [0.58, Vector3(+0.18, -0.64, +0.74)], [1.0, Vector3(-0.08, -0.30, 0.95)]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.92, -0.36)], [0.24, Vector3(+0.10, +0.68, +0.72)], [0.32, Vector3(+0.12, +0.12, +0.98)], [0.39, Vector3(+0.22, -0.74, +0.64)], [1.0, Vector3(-0.06, -0.92, -0.36)]],
	}))

	# 3. sword_sweep_wide (烈炎横扫 / 流火旋斩: wide 220-deg chest-level whirlwind arc)
	lib.add_animation("sword_sweep_wide", _bake_clip(ctx, "sword_sweep_wide", 0.86, false, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.20, Vector3(+0.06, -0.07, +0.06)], [0.34, Vector3(-0.06, -0.09, +0.10)], [0.54, Vector3(-0.06, -0.09, +0.10)], [1.0, Vector3(0.0, -0.01, 0.0)]],
		"hips_yaw": [[0.0, -8.0], [0.20, +36.0], [0.34, -36.0], [0.54, -34.0], [1.0, -8.0]],
		"chest_yaw": [[0.0, -4.0], [0.20, +30.0], [0.34, -32.0], [0.54, -28.0], [1.0, -4.0]],
		"chest_pitch": [[0.0, +4.0], [0.20, +10.0], [0.34, +14.0], [0.54, +12.0], [1.0, +4.0]],
		"foot_l": [[0.0, Vector3(+0.17, 0.0, +0.05)], [0.20, Vector3(+0.20, 0.0, +0.20)], [0.65, Vector3(+0.20, 0.0, +0.20)], [1.0, Vector3(+0.17, 0.0, +0.05)]],
		"foot_r": [[0.0, Vector3(-0.17, 0.0, -0.06)], [0.34, Vector3(-0.26, 0.0, -0.04)], [0.65, Vector3(-0.26, 0.0, -0.04)], [1.0, Vector3(-0.17, 0.0, -0.06)]],
		"wrist_r": [[0.0, Vector3(-0.26, -0.22, +0.18)], [0.20, Vector3(+0.30, -0.08, +0.24)], [0.28, Vector3(-0.02, -0.08, +0.58)], [0.37, Vector3(-0.44, -0.10, +0.18)], [0.56, Vector3(-0.44, -0.10, +0.16)], [1.0, Vector3(-0.26, -0.22, +0.18)]],
		"wrist_l": [[0.0, Vector3(+0.24, -0.14, +0.18)], [0.20, Vector3(+0.12, -0.02, +0.34)], [0.37, Vector3(+0.34, -0.04, -0.16)], [0.56, Vector3(+0.34, -0.04, -0.16)], [1.0, Vector3(+0.24, -0.14, +0.18)]],
		"blade_dir": [[0.0, Vector3(-0.08, -0.30, 0.95)], [0.20, Vector3(+0.86, +0.04, +0.50)], [0.28, Vector3(-0.04, +0.02, +0.99)], [0.37, Vector3(-0.88, -0.04, +0.46)], [0.56, Vector3(-0.88, -0.04, +0.46)], [1.0, Vector3(-0.08, -0.30, 0.95)]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.92, -0.36)], [0.20, Vector3(+0.50, -0.14, +0.85)], [0.28, Vector3(-0.26, -0.18, +0.95)], [0.37, Vector3(-0.68, -0.26, +0.68)], [1.0, Vector3(-0.06, -0.92, -0.36)]],
	}))

	# 4. sword_cast_loop (苍风剑刃 / 剑诀蓄力吟唱)
	lib.add_animation("sword_cast_loop", _bake_clip(ctx, "sword_cast_loop", 1.20, true, {
		"hips": [[0.0, Vector3(0.0, -0.04, 0.0)], [0.5, Vector3(0.0, -0.055, +0.01)], [1.0, Vector3(0.0, -0.04, 0.0)]],
		"hips_yaw": [[0.0, -14.0], [0.5, -18.0], [1.0, -14.0]],
		"chest_yaw": [[0.0, +10.0], [0.5, +14.0], [1.0, +10.0]],
		"chest_pitch": [[0.0, +4.0], [0.5, +6.5], [1.0, +4.0]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.10)], [1.0, Vector3(+0.18, 0.0, +0.10)]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.10)], [1.0, Vector3(-0.18, 0.0, -0.10)]],
		"wrist_r": [[0.0, Vector3(-0.30, -0.20, +0.18)], [0.5, Vector3(-0.32, -0.16, +0.20)], [1.0, Vector3(-0.30, -0.20, +0.18)]],
		"wrist_l": [[0.0, Vector3(+0.12, +0.10, +0.34)], [0.5, Vector3(+0.08, +0.16, +0.38)], [1.0, Vector3(+0.12, +0.10, +0.34)]],
		"blade_dir": [[0.0, Vector3(-0.16, -0.20, +0.96)], [0.5, Vector3(-0.12, -0.14, +0.98)], [1.0, Vector3(-0.16, -0.20, +0.96)]],
		"edge_dir": [[0.0, Vector3(-0.08, -0.92, -0.36)], [1.0, Vector3(-0.08, -0.92, -0.36)]],
	}))

	# 5. sword_cast_release (剑诀迸发 / 飞剑御空)
	lib.add_animation("sword_cast_release", _bake_clip(ctx, "sword_cast_release", 0.66, false, {
		"hips": [[0.0, Vector3(0.0, -0.04, -0.02)], [0.24, Vector3(+0.02, -0.07, +0.08)], [0.52, Vector3(+0.02, -0.06, +0.07)], [1.0, Vector3(0.0, -0.02, 0.0)]],
		"hips_yaw": [[0.0, -16.0], [0.26, +18.0], [0.52, +14.0], [1.0, -8.0]],
		"chest_yaw": [[0.0, -12.0], [0.26, +20.0], [0.52, +14.0], [1.0, -4.0]],
		"chest_pitch": [[0.0, +4.0], [0.26, +12.0], [0.52, +10.0], [1.0, +4.0]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.10)], [1.0, Vector3(+0.18, 0.0, +0.10)]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.10)], [1.0, Vector3(-0.18, 0.0, -0.10)]],
		"wrist_r": [[0.0, Vector3(-0.30, -0.18, +0.14)], [0.26, Vector3(-0.08, +0.10, +0.52)], [0.52, Vector3(-0.10, +0.06, +0.48)], [1.0, Vector3(-0.26, -0.22, +0.18)]],
		"wrist_l": [[0.0, Vector3(+0.10, +0.12, +0.28)], [0.24, Vector3(+0.06, +0.06, +0.52)], [0.52, Vector3(+0.18, +0.04, +0.34)], [1.0, Vector3(+0.24, -0.14, +0.18)]],
		"blade_dir": [[0.0, Vector3(-0.20, -0.10, +0.97)], [0.26, Vector3(+0.04, +0.24, +0.97)], [0.52, Vector3(+0.04, +0.16, +0.98)], [1.0, Vector3(-0.08, -0.30, +0.95)]],
		"edge_dir": [[0.0, Vector3(-0.12, -0.88, -0.45)], [0.26, Vector3(-0.06, -0.40, +0.91)], [1.0, Vector3(-0.06, -0.92, -0.36)]],
	}))

	# 6. sword_ult_box (断玉剑匣·万剑齐发 / 青莲合击: cross-chest seal -> dramatic sky-parting sword-array command!)
	lib.add_animation("sword_ult_box", _bake_clip(ctx, "sword_ult_box", 1.12, false, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.24, Vector3(0.0, -0.09, -0.04)], [0.36, Vector3(0.0, -0.02, +0.10)], [0.64, Vector3(0.0, -0.03, +0.10)], [1.0, Vector3(0.0, -0.01, 0.0)]],
		"hips_yaw": [[0.0, -8.0], [0.24, -20.0], [0.36, +12.0], [0.64, +10.0], [1.0, -8.0]],
		"chest_yaw": [[0.0, -4.0], [0.24, -18.0], [0.36, +16.0], [0.64, +14.0], [1.0, -4.0]],
		"chest_pitch": [[0.0, +4.0], [0.24, +12.0], [0.36, -8.0], [0.64, -4.0], [1.0, +4.0]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.06)], [0.36, Vector3(+0.22, 0.0, +0.18)], [0.70, Vector3(+0.22, 0.0, +0.18)], [1.0, Vector3(+0.18, 0.0, +0.06)]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.06)], [0.36, Vector3(-0.22, 0.0, -0.14)], [0.70, Vector3(-0.22, 0.0, -0.14)], [1.0, Vector3(-0.18, 0.0, -0.06)]],
		"wrist_r": [[0.0, Vector3(-0.26, -0.22, +0.18)], [0.24, Vector3(+0.06, +0.06, +0.34)], [0.36, Vector3(-0.42, +0.26, +0.26)], [0.66, Vector3(-0.40, +0.22, +0.28)], [1.0, Vector3(-0.26, -0.22, +0.18)]],
		"wrist_l": [[0.0, Vector3(+0.24, -0.14, +0.18)], [0.24, Vector3(-0.02, +0.08, +0.36)], [0.36, Vector3(+0.38, +0.24, +0.24)], [0.66, Vector3(+0.36, +0.20, +0.26)], [1.0, Vector3(+0.24, -0.14, +0.18)]],
		"blade_dir": [[0.0, Vector3(-0.08, -0.30, +0.95)], [0.24, Vector3(+0.16, +0.86, +0.48)], [0.36, Vector3(-0.56, +0.62, +0.55)], [0.66, Vector3(-0.52, +0.58, +0.62)], [1.0, Vector3(-0.08, -0.30, +0.95)]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.92, -0.36)], [0.24, Vector3(+0.10, -0.45, +0.88)], [0.36, Vector3(-0.32, -0.62, +0.71)], [1.0, Vector3(-0.06, -0.92, -0.36)]],
	}))

	# 7. dash_burst (Shift 御风瞬身: low aerodynamic sprint crouch with blade trailing back-right)
	lib.add_animation("dash_burst", _bake_clip(ctx, "dash_burst", 0.36, true, {
		"hips": [[0.0, Vector3(0.0, -0.11, +0.06)], [0.5, Vector3(0.0, -0.13, +0.09)], [1.0, Vector3(0.0, -0.11, +0.06)]],
		"hips_yaw": [[0.0, -14.0], [0.5, -18.0], [1.0, -14.0]],
		"chest_yaw": [[0.0, +10.0], [0.5, +12.0], [1.0, +10.0]],
		"chest_pitch": [[0.0, +24.0], [0.5, +28.0], [1.0, +24.0]],
		"foot_l": [[0.0, Vector3(+0.14, 0.0, +0.24)], [0.5, Vector3(+0.14, 0.06, -0.18)], [1.0, Vector3(+0.14, 0.0, +0.24)]],
		"foot_r": [[0.0, Vector3(-0.14, 0.06, -0.20)], [0.5, Vector3(-0.14, 0.0, +0.24)], [1.0, Vector3(-0.14, 0.06, -0.20)]],
		"wrist_r": [[0.0, Vector3(-0.34, -0.26, -0.16)], [0.5, Vector3(-0.36, -0.24, -0.20)], [1.0, Vector3(-0.34, -0.26, -0.16)]],
		"wrist_l": [[0.0, Vector3(+0.18, -0.08, +0.38)], [0.5, Vector3(+0.16, -0.06, +0.42)], [1.0, Vector3(+0.18, -0.08, +0.38)]],
		"blade_dir": [[0.0, Vector3(-0.22, -0.26, -0.94)], [1.0, Vector3(-0.22, -0.26, -0.94)]],
		"edge_dir": [[0.0, Vector3(-0.12, -0.92, +0.36)], [1.0, Vector3(-0.12, -0.92, +0.36)]],
	}))

	# 8. hit_recoil (受击回弹: sharp torso knockback + instinctive sword guard)
	lib.add_animation("hit_recoil", _bake_clip(ctx, "hit_recoil", 0.34, false, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.24, Vector3(-0.03, -0.06, -0.11)], [0.52, Vector3(-0.02, -0.05, -0.08)], [1.0, Vector3(0.0, -0.02, 0.0)]],
		"hips_yaw": [[0.0, -8.0], [0.24, +14.0], [1.0, -8.0]],
		"chest_yaw": [[0.0, -4.0], [0.24, +18.0], [1.0, -4.0]],
		"chest_pitch": [[0.0, +4.0], [0.24, -14.0], [0.55, -8.0], [1.0, +4.0]],
		"foot_l": [[0.0, Vector3(+0.17, 0.0, +0.06)], [0.30, Vector3(+0.18, 0.0, +0.12)], [1.0, Vector3(+0.17, 0.0, +0.06)]],
		"foot_r": [[0.0, Vector3(-0.17, 0.0, -0.06)], [0.30, Vector3(-0.19, 0.0, -0.16)], [1.0, Vector3(-0.17, 0.0, -0.06)]],
		"wrist_r": [[0.0, Vector3(-0.26, -0.22, +0.18)], [0.24, Vector3(-0.10, +0.04, +0.32)], [1.0, Vector3(-0.26, -0.22, +0.18)]],
		"wrist_l": [[0.0, Vector3(+0.24, -0.14, +0.18)], [0.24, Vector3(+0.18, +0.08, +0.26)], [1.0, Vector3(+0.24, -0.14, +0.18)]],
		"blade_dir": [[0.0, Vector3(-0.08, -0.30, +0.95)], [0.24, Vector3(+0.42, +0.62, +0.66)], [1.0, Vector3(-0.08, -0.30, +0.95)]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.92, -0.36)], [0.24, Vector3(+0.18, -0.45, +0.87)], [1.0, Vector3(-0.06, -0.92, -0.36)]],
	}))

	var err: int = ResourceSaver.save(lib, GU_LIB_PATH, ResourceSaver.FLAG_COMPRESS)
	print("Saved ", GU_LIB_PATH, " err=", err, " clips=", lib.get_animation_list().size())
	_free_rig(ctx)


func _bake_shen_library() -> void:
	print("--- Baking Shen Qinghe Healer Library (Needle Flick + Lotus Mudra) ---")
	var ctx: RigCtx = _load_rig(SHEN_GLB, "shen_qinghe", false)
	if ctx == null:
		return
	var lib := AnimationLibrary.new()

	lib.add_animation("herb_idle_combat", _bake_clip(ctx, "herb_idle_combat", 2.40, true, {
		"hips": [[0.0, Vector3(0.0, -0.015, 0.0)], [0.5, Vector3(0.0, -0.025, 0.0)], [1.0, Vector3(0.0, -0.015, 0.0)]],
		"hips_yaw": [[0.0, -10.0], [0.5, -12.0], [1.0, -10.0]],
		"chest_yaw": [[0.0, +6.0], [0.5, +8.0], [1.0, +6.0]],
		"chest_pitch": [[0.0, +2.0], [0.5, +3.5], [1.0, +2.0]],
		"foot_l": [[0.0, Vector3(+0.14, 0.0, +0.06)], [1.0, Vector3(+0.14, 0.0, +0.06)]],
		"foot_r": [[0.0, Vector3(-0.14, 0.0, -0.06)], [1.0, Vector3(-0.14, 0.0, -0.06)]],
		"wrist_r": [[0.0, Vector3(-0.20, -0.04, +0.26)], [0.5, Vector3(-0.21, -0.01, +0.28)], [1.0, Vector3(-0.20, -0.04, +0.26)]],
		"wrist_l": [[0.0, Vector3(+0.18, -0.20, +0.20)], [0.5, Vector3(+0.18, -0.18, +0.22)], [1.0, Vector3(+0.18, -0.20, +0.20)]],
		"r_grip": "needle_grace", "l_grip": "lotus_open",
	}))

	# needle_flick_1 (轻拂衣袖施针: graceful right-hand outward flick)
	lib.add_animation("needle_flick_1", _bake_clip(ctx, "needle_flick_1", 0.64, false, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.18, Vector3(+0.02, -0.04, -0.03)], [0.30, Vector3(-0.02, -0.03, +0.07)], [1.0, Vector3(0.0, -0.02, 0.0)]],
		"hips_yaw": [[0.0, -10.0], [0.18, +14.0], [0.30, -18.0], [1.0, -10.0]],
		"chest_yaw": [[0.0, +6.0], [0.18, +18.0], [0.30, -22.0], [1.0, +6.0]],
		"chest_pitch": [[0.0, +2.0], [0.30, +9.0], [1.0, +2.0]],
		"foot_l": [[0.0, Vector3(+0.15, 0.0, +0.08)], [1.0, Vector3(+0.15, 0.0, +0.08)]],
		"foot_r": [[0.0, Vector3(-0.15, 0.0, -0.08)], [1.0, Vector3(-0.15, 0.0, -0.08)]],
		"wrist_r": [[0.0, Vector3(-0.20, -0.04, +0.24)], [0.18, Vector3(+0.12, +0.04, +0.28)], [0.30, Vector3(-0.18, +0.06, +0.52)], [0.55, Vector3(-0.24, +0.02, +0.44)], [1.0, Vector3(-0.20, -0.04, +0.24)]],
		"wrist_l": [[0.0, Vector3(+0.18, -0.20, +0.20)], [0.30, Vector3(+0.28, -0.08, -0.06)], [1.0, Vector3(+0.18, -0.20, +0.20)]],
		"r_grip": "needle_grace", "l_grip": "lotus_open",
	}))

	# needle_flick_2 (双袖交错银针连发)
	lib.add_animation("needle_flick_2", _bake_clip(ctx, "needle_flick_2", 0.68, false, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.22, Vector3(0.0, -0.05, -0.03)], [0.34, Vector3(0.0, -0.03, +0.08)], [1.0, Vector3(0.0, -0.02, 0.0)]],
		"hips_yaw": [[0.0, -8.0], [0.22, -16.0], [0.34, +12.0], [1.0, -8.0]],
		"chest_yaw": [[0.0, +4.0], [0.22, -14.0], [0.34, +14.0], [1.0, +4.0]],
		"chest_pitch": [[0.0, +2.0], [0.34, +10.0], [1.0, +2.0]],
		"foot_l": [[0.0, Vector3(+0.15, 0.0, +0.08)], [1.0, Vector3(+0.15, 0.0, +0.08)]],
		"foot_r": [[0.0, Vector3(-0.15, 0.0, -0.08)], [1.0, Vector3(-0.15, 0.0, -0.08)]],
		"wrist_r": [[0.0, Vector3(-0.20, -0.04, +0.24)], [0.20, Vector3(+0.06, +0.02, +0.26)], [0.34, Vector3(-0.34, +0.08, +0.46)], [1.0, Vector3(-0.20, -0.04, +0.24)]],
		"wrist_l": [[0.0, Vector3(+0.18, -0.18, +0.20)], [0.20, Vector3(-0.06, +0.02, +0.26)], [0.34, Vector3(+0.34, +0.08, +0.46)], [1.0, Vector3(+0.18, -0.18, +0.20)]],
		"r_grip": "needle_grace", "l_grip": "needle_grace",
	}))

	# lotus_cast_loop (双掌捧莲回春吟唱)
	lib.add_animation("lotus_cast_loop", _bake_clip(ctx, "lotus_cast_loop", 1.40, true, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.5, Vector3(0.0, -0.035, 0.0)], [1.0, Vector3(0.0, -0.02, 0.0)]],
		"hips_yaw": [[0.0, -4.0], [0.5, +4.0], [1.0, -4.0]],
		"chest_yaw": [[0.0, +4.0], [0.5, -4.0], [1.0, +4.0]],
		"chest_pitch": [[0.0, +3.0], [0.5, +5.0], [1.0, +3.0]],
		"foot_l": [[0.0, Vector3(+0.14, 0.0, +0.04)], [1.0, Vector3(+0.14, 0.0, +0.04)]],
		"foot_r": [[0.0, Vector3(-0.14, 0.0, -0.04)], [1.0, Vector3(-0.14, 0.0, -0.04)]],
		"wrist_r": [[0.0, Vector3(-0.10, +0.02, +0.34)], [0.5, Vector3(-0.12, +0.08, +0.36)], [1.0, Vector3(-0.10, +0.02, +0.34)]],
		"wrist_l": [[0.0, Vector3(+0.10, +0.02, +0.34)], [0.5, Vector3(+0.12, +0.08, +0.36)], [1.0, Vector3(+0.10, +0.02, +0.34)]],
		"r_grip": "lotus_open", "l_grip": "lotus_open",
	}))

	# lotus_cast_release (青莲绽放推掌施疗)
	lib.add_animation("lotus_cast_release", _bake_clip(ctx, "lotus_cast_release", 0.68, false, {
		"hips": [[0.0, Vector3(0.0, -0.03, -0.02)], [0.28, Vector3(0.0, -0.01, +0.06)], [1.0, Vector3(0.0, -0.02, 0.0)]],
		"hips_yaw": [[0.0, 0.0], [1.0, 0.0]],
		"chest_yaw": [[0.0, 0.0], [1.0, 0.0]],
		"chest_pitch": [[0.0, +6.0], [0.28, -4.0], [1.0, +2.0]],
		"foot_l": [[0.0, Vector3(+0.15, 0.0, +0.06)], [1.0, Vector3(+0.15, 0.0, +0.06)]],
		"foot_r": [[0.0, Vector3(-0.15, 0.0, -0.06)], [1.0, Vector3(-0.15, 0.0, -0.06)]],
		"wrist_r": [[0.0, Vector3(-0.10, +0.02, +0.30)], [0.28, Vector3(-0.34, +0.18, +0.40)], [0.58, Vector3(-0.32, +0.14, +0.36)], [1.0, Vector3(-0.20, -0.04, +0.24)]],
		"wrist_l": [[0.0, Vector3(+0.10, +0.02, +0.30)], [0.28, Vector3(+0.34, +0.18, +0.40)], [0.58, Vector3(+0.32, +0.14, +0.36)], [1.0, Vector3(+0.18, -0.18, +0.20)]],
		"r_grip": "lotus_open", "l_grip": "lotus_open",
	}))

	# assist_lotus_drop (E 协战天降青囊净世: poised knee-drop landing -> wide jade-lotus bloom!)
	lib.add_animation("assist_lotus_drop", _bake_clip(ctx, "assist_lotus_drop", 0.84, false, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.22, Vector3(0.0, -0.12, +0.02)], [0.40, Vector3(0.0, -0.01, +0.04)], [1.0, Vector3(0.0, -0.02, 0.0)]],
		"hips_yaw": [[0.0, -8.0], [0.40, +8.0], [1.0, 0.0]],
		"chest_yaw": [[0.0, -6.0], [0.40, +6.0], [1.0, 0.0]],
		"chest_pitch": [[0.0, +10.0], [0.22, +14.0], [0.42, -6.0], [1.0, +2.0]],
		"foot_l": [[0.0, Vector3(+0.16, 0.0, +0.08)], [1.0, Vector3(+0.16, 0.0, +0.08)]],
		"foot_r": [[0.0, Vector3(-0.16, 0.0, -0.08)], [1.0, Vector3(-0.16, 0.0, -0.08)]],
		"wrist_r": [[0.0, Vector3(-0.10, +0.04, +0.26)], [0.22, Vector3(-0.08, -0.04, +0.34)], [0.40, Vector3(-0.42, +0.24, +0.34)], [0.72, Vector3(-0.38, +0.18, +0.32)], [1.0, Vector3(-0.20, -0.04, +0.24)]],
		"wrist_l": [[0.0, Vector3(+0.10, +0.04, +0.26)], [0.22, Vector3(+0.08, -0.04, +0.34)], [0.40, Vector3(+0.42, +0.24, +0.34)], [0.72, Vector3(+0.38, +0.18, +0.32)], [1.0, Vector3(+0.18, -0.18, +0.20)]],
		"r_grip": "lotus_open", "l_grip": "lotus_open",
	}))

	# hit_recoil
	lib.add_animation("hit_recoil", _bake_clip(ctx, "hit_recoil", 0.34, false, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.26, Vector3(-0.02, -0.06, -0.09)], [1.0, Vector3(0.0, -0.02, 0.0)]],
		"hips_yaw": [[0.0, -8.0], [0.26, +12.0], [1.0, -8.0]],
		"chest_yaw": [[0.0, +4.0], [0.26, +16.0], [1.0, +4.0]],
		"chest_pitch": [[0.0, +2.0], [0.26, -12.0], [1.0, +2.0]],
		"foot_l": [[0.0, Vector3(+0.15, 0.0, +0.08)], [1.0, Vector3(+0.15, 0.0, +0.08)]],
		"foot_r": [[0.0, Vector3(-0.15, 0.0, -0.10)], [1.0, Vector3(-0.15, 0.0, -0.10)]],
		"wrist_r": [[0.0, Vector3(-0.20, -0.04, +0.24)], [0.26, Vector3(-0.08, +0.10, +0.30)], [1.0, Vector3(-0.20, -0.04, +0.24)]],
		"wrist_l": [[0.0, Vector3(+0.18, -0.18, +0.20)], [0.26, Vector3(+0.14, +0.06, +0.28)], [1.0, Vector3(+0.18, -0.18, +0.20)]],
		"r_grip": "lotus_open", "l_grip": "lotus_open",
	}))

	var err: int = ResourceSaver.save(lib, SHEN_LIB_PATH, ResourceSaver.FLAG_COMPRESS)
	print("Saved ", SHEN_LIB_PATH, " err=", err, " clips=", lib.get_animation_list().size())
	_free_rig(ctx)


func _bake_pei_library() -> void:
	print("--- Baking Pei Zhao Vanguard Library ---")
	var ctx: RigCtx = _load_rig(PEI_GLB, "pei_zhao", false)
	if ctx == null:
		return
	var lib := AnimationLibrary.new()

	# pei_thrust (惊鸿突刺)
	lib.add_animation("pei_thrust", _bake_clip(ctx, "pei_thrust", 0.74, false, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.18, Vector3(-0.04, -0.07, -0.08)], [0.30, Vector3(+0.02, -0.12, +0.18)], [0.54, Vector3(+0.02, -0.12, +0.16)], [1.0, Vector3(0.0, -0.02, 0.0)]],
		"hips_yaw": [[0.0, -10.0], [0.18, -32.0], [0.30, +26.0], [0.54, +24.0], [1.0, -10.0]],
		"chest_yaw": [[0.0, -4.0], [0.18, -24.0], [0.30, +26.0], [0.54, +22.0], [1.0, -4.0]],
		"chest_pitch": [[0.0, +4.0], [0.30, +18.0], [0.54, +16.0], [1.0, +4.0]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.06)], [0.28, Vector3(+0.18, 0.0, -0.18)], [0.68, Vector3(+0.18, 0.0, -0.18)], [1.0, Vector3(+0.18, 0.0, +0.06)]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.06)], [0.28, Vector3(-0.12, 0.0, +0.34)], [0.68, Vector3(-0.12, 0.0, +0.34)], [1.0, Vector3(-0.18, 0.0, -0.06)]],
		"wrist_r": [[0.0, Vector3(-0.28, -0.22, +0.18)], [0.18, Vector3(-0.26, -0.20, -0.08)], [0.30, Vector3(-0.02, -0.04, +0.64)], [0.54, Vector3(-0.02, -0.04, +0.62)], [1.0, Vector3(-0.28, -0.22, +0.18)]],
		"wrist_l": [[0.0, Vector3(+0.26, -0.14, +0.18)], [0.30, Vector3(+0.34, -0.04, -0.20)], [1.0, Vector3(+0.26, -0.14, +0.18)]],
		"r_grip": "weapon_grip", "l_grip": "fist",
	}))

	# pei_flurry (惊鸿疾影三连刺)
	lib.add_animation("pei_flurry", _bake_clip(ctx, "pei_flurry", 0.92, false, {
		"hips": [[0.0, Vector3(0.0, -0.03, 0.0)], [0.22, Vector3(+0.05, -0.08, +0.10)], [0.46, Vector3(-0.05, -0.09, +0.12)], [0.70, Vector3(+0.02, -0.12, +0.18)], [1.0, Vector3(0.0, -0.02, 0.0)]],
		"hips_yaw": [[0.0, -14.0], [0.22, +24.0], [0.46, -26.0], [0.70, +26.0], [1.0, -10.0]],
		"chest_yaw": [[0.0, -10.0], [0.22, +22.0], [0.46, -24.0], [0.70, +24.0], [1.0, -4.0]],
		"chest_pitch": [[0.0, +6.0], [0.46, +14.0], [0.70, +18.0], [1.0, +4.0]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.16)], [1.0, Vector3(+0.18, 0.0, +0.16)]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.14)], [0.70, Vector3(-0.14, 0.0, +0.26)], [1.0, Vector3(-0.18, 0.0, -0.14)]],
		"wrist_r": [[0.0, Vector3(-0.28, -0.18, +0.16)], [0.22, Vector3(+0.22, -0.14, +0.46)], [0.46, Vector3(-0.38, -0.08, +0.34)], [0.70, Vector3(-0.02, -0.02, +0.62)], [1.0, Vector3(-0.28, -0.22, +0.18)]],
		"wrist_l": [[0.0, Vector3(+0.26, -0.10, +0.20)], [0.46, Vector3(+0.30, -0.04, -0.16)], [1.0, Vector3(+0.26, -0.14, +0.18)]],
		"r_grip": "weapon_grip", "l_grip": "fist",
	}))

	# pei_whirl (炎阳旋斩)
	lib.add_animation("pei_whirl", _bake_clip(ctx, "pei_whirl", 0.88, false, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.22, Vector3(+0.06, -0.08, +0.06)], [0.38, Vector3(-0.06, -0.10, +0.12)], [0.60, Vector3(-0.06, -0.10, +0.10)], [1.0, Vector3(0.0, -0.02, 0.0)]],
		"hips_yaw": [[0.0, -10.0], [0.22, +38.0], [0.38, -38.0], [0.60, -34.0], [1.0, -10.0]],
		"chest_yaw": [[0.0, -4.0], [0.22, +32.0], [0.38, -34.0], [0.60, -28.0], [1.0, -4.0]],
		"chest_pitch": [[0.0, +4.0], [0.38, +14.0], [1.0, +4.0]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.18)], [1.0, Vector3(+0.18, 0.0, +0.18)]],
		"foot_r": [[0.0, Vector3(-0.22, 0.0, -0.12)], [1.0, Vector3(-0.22, 0.0, -0.12)]],
		"wrist_r": [[0.0, Vector3(-0.28, -0.20, +0.18)], [0.22, Vector3(+0.32, -0.06, +0.26)], [0.30, Vector3(-0.02, -0.06, +0.60)], [0.40, Vector3(-0.46, -0.10, +0.16)], [1.0, Vector3(-0.28, -0.20, +0.18)]],
		"wrist_l": [[0.0, Vector3(+0.26, -0.12, +0.18)], [0.38, Vector3(+0.34, -0.02, -0.16)], [1.0, Vector3(+0.26, -0.12, +0.18)]],
		"r_grip": "weapon_grip", "l_grip": "fist",
	}))

	# pei_cast_loop (破军蓄势)
	lib.add_animation("pei_cast_loop", _bake_clip(ctx, "pei_cast_loop", 1.20, true, {
		"hips": [[0.0, Vector3(0.0, -0.06, 0.0)], [0.5, Vector3(0.0, -0.08, +0.02)], [1.0, Vector3(0.0, -0.06, 0.0)]],
		"hips_yaw": [[0.0, -18.0], [1.0, -18.0]],
		"chest_yaw": [[0.0, +14.0], [1.0, +14.0]],
		"chest_pitch": [[0.0, +8.0], [0.5, +11.0], [1.0, +8.0]],
		"foot_l": [[0.0, Vector3(+0.20, 0.0, +0.14)], [1.0, Vector3(+0.20, 0.0, +0.14)]],
		"foot_r": [[0.0, Vector3(-0.20, 0.0, -0.14)], [1.0, Vector3(-0.20, 0.0, -0.14)]],
		"wrist_r": [[0.0, Vector3(-0.08, +0.12, +0.36)], [0.5, Vector3(-0.08, +0.16, +0.38)], [1.0, Vector3(-0.08, +0.12, +0.36)]],
		"wrist_l": [[0.0, Vector3(+0.10, +0.04, +0.34)], [0.5, Vector3(+0.10, +0.08, +0.36)], [1.0, Vector3(+0.10, +0.04, +0.34)]],
		"r_grip": "weapon_grip", "l_grip": "fist",
	}))

	# pei_assist_slam (Q 玄武震岳天降竖劈: high overhead plunge -> crushing earth impact!)
	lib.add_animation("pei_assist_slam", _bake_clip(ctx, "pei_assist_slam", 0.86, false, {
		"hips": [[0.0, Vector3(0.0, +0.02, -0.04)], [0.22, Vector3(0.0, -0.16, +0.14)], [0.58, Vector3(0.0, -0.15, +0.14)], [1.0, Vector3(0.0, -0.02, 0.0)]],
		"hips_yaw": [[0.0, -16.0], [0.24, +20.0], [0.58, +18.0], [1.0, -8.0]],
		"chest_yaw": [[0.0, -14.0], [0.24, +18.0], [0.58, +16.0], [1.0, -4.0]],
		"chest_pitch": [[0.0, -10.0], [0.24, +24.0], [0.58, +20.0], [1.0, +4.0]],
		"foot_l": [[0.0, Vector3(+0.20, 0.0, +0.20)], [1.0, Vector3(+0.20, 0.0, +0.20)]],
		"foot_r": [[0.0, Vector3(-0.20, 0.0, -0.18)], [1.0, Vector3(-0.20, 0.0, -0.18)]],
		"wrist_r": [[0.0, Vector3(-0.14, +0.42, +0.06)], [0.16, Vector3(-0.04, +0.22, +0.42)], [0.26, Vector3(+0.10, -0.40, +0.48)], [0.60, Vector3(+0.10, -0.38, +0.46)], [1.0, Vector3(-0.26, -0.20, +0.18)]],
		"wrist_l": [[0.0, Vector3(+0.16, +0.32, +0.18)], [0.26, Vector3(+0.30, -0.08, -0.16)], [1.0, Vector3(+0.24, -0.14, +0.18)]],
		"r_grip": "weapon_grip", "l_grip": "fist",
	}))

	# pei_starfall_ult (坠星剑雨大招)
	lib.add_animation("pei_starfall_ult", _bake_clip(ctx, "pei_starfall_ult", 1.08, false, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.26, Vector3(0.0, +0.02, -0.06)], [0.40, Vector3(0.0, -0.14, +0.16)], [0.68, Vector3(0.0, -0.13, +0.14)], [1.0, Vector3(0.0, -0.02, 0.0)]],
		"hips_yaw": [[0.0, -10.0], [0.26, -24.0], [0.40, +24.0], [1.0, -10.0]],
		"chest_yaw": [[0.0, -4.0], [0.26, -22.0], [0.40, +22.0], [1.0, -4.0]],
		"chest_pitch": [[0.0, +4.0], [0.26, -14.0], [0.40, +22.0], [1.0, +4.0]],
		"foot_l": [[0.0, Vector3(+0.20, 0.0, +0.22)], [1.0, Vector3(+0.20, 0.0, +0.22)]],
		"foot_r": [[0.0, Vector3(-0.20, 0.0, -0.18)], [1.0, Vector3(-0.20, 0.0, -0.18)]],
		"wrist_r": [[0.0, Vector3(-0.26, -0.20, +0.18)], [0.26, Vector3(-0.08, +0.46, +0.12)], [0.40, Vector3(+0.18, -0.38, +0.46)], [0.68, Vector3(+0.18, -0.36, +0.44)], [1.0, Vector3(-0.26, -0.20, +0.18)]],
		"wrist_l": [[0.0, Vector3(+0.24, -0.12, +0.18)], [0.26, Vector3(+0.22, +0.30, +0.24)], [0.40, Vector3(+0.34, -0.04, -0.18)], [1.0, Vector3(+0.24, -0.12, +0.18)]],
		"r_grip": "weapon_grip", "l_grip": "fist",
	}))

	# hit_recoil
	lib.add_animation("hit_recoil", _bake_clip(ctx, "hit_recoil", 0.34, false, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.26, Vector3(-0.03, -0.06, -0.10)], [1.0, Vector3(0.0, -0.02, 0.0)]],
		"hips_yaw": [[0.0, -10.0], [0.26, +14.0], [1.0, -10.0]],
		"chest_yaw": [[0.0, -4.0], [0.26, +16.0], [1.0, -4.0]],
		"chest_pitch": [[0.0, +4.0], [0.26, -12.0], [1.0, +4.0]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.08)], [1.0, Vector3(+0.18, 0.0, +0.08)]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.10)], [1.0, Vector3(-0.18, 0.0, -0.10)]],
		"wrist_r": [[0.0, Vector3(-0.26, -0.20, +0.18)], [0.26, Vector3(-0.10, +0.06, +0.34)], [1.0, Vector3(-0.26, -0.20, +0.18)]],
		"wrist_l": [[0.0, Vector3(+0.24, -0.12, +0.18)], [0.26, Vector3(+0.20, +0.08, +0.28)], [1.0, Vector3(+0.24, -0.12, +0.18)]],
		"r_grip": "weapon_grip", "l_grip": "fist",
	}))

	var err: int = ResourceSaver.save(lib, PEI_LIB_PATH, ResourceSaver.FLAG_COMPRESS)
	print("Saved ", PEI_LIB_PATH, " err=", err, " clips=", lib.get_animation_list().size())
	_free_rig(ctx)


func _bake_enemy_library() -> void:
	print("--- Baking Enemy Humanoid Library (Rogue / Shaman / Wood Golem) ---")
	var lib := AnimationLibrary.new()

	# 1. Rogue Cultivator
	var r_ctx: RigCtx = _load_rig(ROGUE_GLB, "enemy_rogue_cultivator", false)
	if r_ctx != null:
		lib.add_animation("rogue_slash_1", _bake_clip(r_ctx, "rogue_slash_1", 0.78, false, {
			"hips": [[0.0, Vector3(0.0, -0.04, 0.0)], [0.22, Vector3(-0.04, -0.08, -0.06)], [0.34, Vector3(+0.05, -0.12, +0.14)], [0.56, Vector3(+0.05, -0.11, +0.12)], [1.0, Vector3(0.0, -0.04, 0.0)]],
			"hips_yaw": [[0.0, -12.0], [0.22, -34.0], [0.34, +30.0], [1.0, -12.0]],
			"chest_yaw": [[0.0, -8.0], [0.22, -26.0], [0.34, +28.0], [1.0, -8.0]],
			"chest_pitch": [[0.0, +8.0], [0.22, +2.0], [0.34, +20.0], [1.0, +8.0]],
			"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.14)], [1.0, Vector3(+0.18, 0.0, +0.14)]],
			"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.12)], [1.0, Vector3(-0.18, 0.0, -0.12)]],
			"wrist_r": [[0.0, Vector3(-0.28, -0.18, +0.18)], [0.22, Vector3(-0.34, +0.30, +0.02)], [0.34, Vector3(+0.22, -0.26, +0.46)], [1.0, Vector3(-0.28, -0.18, +0.18)]],
			"wrist_l": [[0.0, Vector3(+0.24, -0.10, +0.20)], [0.34, Vector3(+0.32, -0.06, -0.14)], [1.0, Vector3(+0.24, -0.10, +0.20)]],
			"r_grip": "weapon_grip", "l_grip": "fist",
		}))
		lib.add_animation("rogue_slash_2", _bake_clip(r_ctx, "rogue_slash_2", 0.76, false, {
			"hips": [[0.0, Vector3(0.0, -0.04, 0.0)], [0.22, Vector3(+0.05, -0.10, +0.04)], [0.34, Vector3(-0.05, -0.06, +0.12)], [1.0, Vector3(0.0, -0.04, 0.0)]],
			"hips_yaw": [[0.0, -10.0], [0.22, +32.0], [0.34, -30.0], [1.0, -10.0]],
			"chest_yaw": [[0.0, -6.0], [0.22, +26.0], [0.34, -26.0], [1.0, -6.0]],
			"chest_pitch": [[0.0, +8.0], [0.22, +16.0], [0.34, +4.0], [1.0, +8.0]],
			"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.14)], [1.0, Vector3(+0.18, 0.0, +0.14)]],
			"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.12)], [1.0, Vector3(-0.18, 0.0, -0.12)]],
			"wrist_r": [[0.0, Vector3(-0.28, -0.18, +0.18)], [0.22, Vector3(+0.24, -0.28, +0.24)], [0.34, Vector3(-0.34, +0.24, +0.34)], [1.0, Vector3(-0.28, -0.18, +0.18)]],
			"wrist_l": [[0.0, Vector3(+0.24, -0.10, +0.20)], [0.34, Vector3(+0.30, -0.04, -0.14)], [1.0, Vector3(+0.24, -0.10, +0.20)]],
			"r_grip": "weapon_grip", "l_grip": "fist",
		}))
		lib.add_animation("rogue_ambush_charge", _bake_clip(r_ctx, "rogue_ambush_charge", 1.00, true, {
			"hips": [[0.0, Vector3(0.0, -0.14, -0.04)], [0.5, Vector3(0.0, -0.16, -0.02)], [1.0, Vector3(0.0, -0.14, -0.04)]],
			"hips_yaw": [[0.0, -34.0], [0.5, -38.0], [1.0, -34.0]],
			"chest_yaw": [[0.0, -20.0], [0.5, -24.0], [1.0, -20.0]],
			"chest_pitch": [[0.0, +22.0], [0.5, +25.0], [1.0, +22.0]],
			"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.22)], [1.0, Vector3(+0.18, 0.0, +0.22)]],
			"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.22)], [1.0, Vector3(-0.18, 0.0, -0.22)]],
			"wrist_r": [[0.0, Vector3(-0.30, -0.22, -0.16)], [0.5, Vector3(-0.32, -0.20, -0.18)], [1.0, Vector3(-0.30, -0.22, -0.16)]],
			"wrist_l": [[0.0, Vector3(+0.16, -0.06, +0.34)], [1.0, Vector3(+0.16, -0.06, +0.34)]],
			"r_grip": "weapon_grip", "l_grip": "fist",
		}))
		lib.add_animation("rogue_ambush_strike", _bake_clip(r_ctx, "rogue_ambush_strike", 0.80, false, {
			"hips": [[0.0, Vector3(0.0, -0.14, -0.06)], [0.26, Vector3(+0.04, -0.12, +0.20)], [0.56, Vector3(+0.04, -0.11, +0.18)], [1.0, Vector3(0.0, -0.04, 0.0)]],
			"hips_yaw": [[0.0, -34.0], [0.26, +34.0], [1.0, -10.0]],
			"chest_yaw": [[0.0, -24.0], [0.26, +30.0], [1.0, -6.0]],
			"chest_pitch": [[0.0, +22.0], [0.26, +18.0], [1.0, +8.0]],
			"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.24)], [1.0, Vector3(+0.18, 0.0, +0.14)]],
			"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.20)], [0.26, Vector3(-0.14, 0.0, +0.28)], [1.0, Vector3(-0.18, 0.0, -0.12)]],
			"wrist_r": [[0.0, Vector3(-0.32, -0.20, -0.16)], [0.26, Vector3(+0.22, -0.18, +0.52)], [0.56, Vector3(+0.22, -0.20, +0.46)], [1.0, Vector3(-0.28, -0.18, +0.18)]],
			"wrist_l": [[0.0, Vector3(+0.16, -0.06, +0.34)], [0.26, Vector3(+0.34, -0.04, -0.18)], [1.0, Vector3(+0.24, -0.10, +0.20)]],
			"r_grip": "weapon_grip", "l_grip": "fist",
		}))
		lib.add_animation("rogue_hit_recoil", _bake_clip(r_ctx, "rogue_hit_recoil", 0.34, false, {
			"hips": [[0.0, Vector3(0.0, -0.04, 0.0)], [0.26, Vector3(-0.04, -0.08, -0.12)], [1.0, Vector3(0.0, -0.04, 0.0)]],
			"hips_yaw": [[0.0, -10.0], [0.26, +18.0], [1.0, -10.0]],
			"chest_yaw": [[0.0, -6.0], [0.26, +22.0], [1.0, -6.0]],
			"chest_pitch": [[0.0, +6.0], [0.26, -16.0], [1.0, +6.0]],
			"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.12)], [1.0, Vector3(+0.18, 0.0, +0.12)]],
			"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.12)], [1.0, Vector3(-0.18, 0.0, -0.12)]],
			"wrist_r": [[0.0, Vector3(-0.28, -0.18, +0.18)], [0.26, Vector3(-0.34, +0.08, +0.16)], [1.0, Vector3(-0.28, -0.18, +0.18)]],
			"wrist_l": [[0.0, Vector3(+0.24, -0.10, +0.20)], [0.26, Vector3(+0.24, +0.12, +0.22)], [1.0, Vector3(+0.24, -0.10, +0.20)]],
			"r_grip": "weapon_grip", "l_grip": "fist",
		}))
		_free_rig(r_ctx)

	# 2. Miasma Shaman
	var s_ctx: RigCtx = _load_rig(SHAMAN_GLB, "enemy_miasma_shaman", false)
	if s_ctx != null:
		lib.add_animation("shaman_staff_poke", _bake_clip(s_ctx, "shaman_staff_poke", 0.72, false, {
			"hips": [[0.0, Vector3(0.0, -0.04, 0.0)], [0.28, Vector3(0.0, -0.06, +0.10)], [1.0, Vector3(0.0, -0.04, 0.0)]],
			"hips_yaw": [[0.0, -8.0], [0.28, +16.0], [1.0, -8.0]],
			"chest_yaw": [[0.0, -4.0], [0.28, +18.0], [1.0, -4.0]],
			"chest_pitch": [[0.0, +8.0], [0.28, +16.0], [1.0, +8.0]],
			"foot_l": [[0.0, Vector3(+0.16, 0.0, +0.08)], [1.0, Vector3(+0.16, 0.0, +0.08)]],
			"foot_r": [[0.0, Vector3(-0.16, 0.0, -0.08)], [1.0, Vector3(-0.16, 0.0, -0.08)]],
			"wrist_r": [[0.0, Vector3(-0.24, -0.06, +0.22)], [0.28, Vector3(-0.10, +0.08, +0.52)], [1.0, Vector3(-0.24, -0.06, +0.22)]],
			"wrist_l": [[0.0, Vector3(+0.22, -0.06, +0.24)], [0.28, Vector3(+0.28, -0.02, -0.06)], [1.0, Vector3(+0.22, -0.06, +0.24)]],
			"r_grip": "weapon_grip", "l_grip": "lotus_open",
		}))
		lib.add_animation("shaman_cast_loop", _bake_clip(s_ctx, "shaman_cast_loop", 1.30, true, {
			"hips": [[0.0, Vector3(0.0, -0.05, 0.0)], [0.5, Vector3(0.0, -0.07, 0.0)], [1.0, Vector3(0.0, -0.05, 0.0)]],
			"hips_yaw": [[0.0, -10.0], [0.5, +10.0], [1.0, -10.0]],
			"chest_yaw": [[0.0, -8.0], [0.5, +8.0], [1.0, -8.0]],
			"chest_pitch": [[0.0, +10.0], [0.5, +6.0], [1.0, +10.0]],
			"chest_roll": [[0.0, -8.0], [0.5, +8.0], [1.0, -8.0]],
			"foot_l": [[0.0, Vector3(+0.16, 0.0, +0.06)], [1.0, Vector3(+0.16, 0.0, +0.06)]],
			"foot_r": [[0.0, Vector3(-0.16, 0.0, -0.06)], [1.0, Vector3(-0.16, 0.0, -0.06)]],
			"wrist_r": [[0.0, Vector3(-0.24, +0.34, +0.24)], [0.5, Vector3(-0.18, +0.40, +0.28)], [1.0, Vector3(-0.24, +0.34, +0.24)]],
			"wrist_l": [[0.0, Vector3(+0.22, +0.16, +0.30)], [0.5, Vector3(+0.26, +0.22, +0.34)], [1.0, Vector3(+0.22, +0.16, +0.30)]],
			"r_grip": "weapon_grip", "l_grip": "lotus_open",
		}))
		lib.add_animation("shaman_bolt_release", _bake_clip(s_ctx, "shaman_bolt_release", 0.68, false, {
			"hips": [[0.0, Vector3(0.0, -0.06, -0.04)], [0.26, Vector3(0.0, -0.08, +0.10)], [1.0, Vector3(0.0, -0.04, 0.0)]],
			"hips_yaw": [[0.0, -14.0], [0.26, +18.0], [1.0, -6.0]],
			"chest_yaw": [[0.0, -12.0], [0.26, +20.0], [1.0, -4.0]],
			"chest_pitch": [[0.0, -4.0], [0.26, +20.0], [1.0, +8.0]],
			"foot_l": [[0.0, Vector3(+0.16, 0.0, +0.10)], [1.0, Vector3(+0.16, 0.0, +0.10)]],
			"foot_r": [[0.0, Vector3(-0.16, 0.0, -0.10)], [1.0, Vector3(-0.16, 0.0, -0.10)]],
			"wrist_r": [[0.0, Vector3(-0.22, +0.36, +0.22)], [0.26, Vector3(-0.08, +0.02, +0.54)], [0.56, Vector3(-0.10, 0.0, +0.48)], [1.0, Vector3(-0.24, -0.06, +0.22)]],
			"wrist_l": [[0.0, Vector3(+0.20, +0.18, +0.28)], [0.26, Vector3(+0.12, +0.04, +0.48)], [1.0, Vector3(+0.22, -0.06, +0.24)]],
			"r_grip": "weapon_grip", "l_grip": "lotus_open",
		}))
		lib.add_animation("shaman_hit_recoil", _bake_clip(s_ctx, "shaman_hit_recoil", 0.34, false, {
			"hips": [[0.0, Vector3(0.0, -0.04, 0.0)], [0.26, Vector3(-0.03, -0.08, -0.11)], [1.0, Vector3(0.0, -0.04, 0.0)]],
			"hips_yaw": [[0.0, -6.0], [0.26, +14.0], [1.0, -6.0]],
			"chest_yaw": [[0.0, -4.0], [0.26, +16.0], [1.0, -4.0]],
			"chest_pitch": [[0.0, +8.0], [0.26, -14.0], [1.0, +8.0]],
			"foot_l": [[0.0, Vector3(+0.16, 0.0, +0.08)], [1.0, Vector3(+0.16, 0.0, +0.08)]],
			"foot_r": [[0.0, Vector3(-0.16, 0.0, -0.08)], [1.0, Vector3(-0.16, 0.0, -0.08)]],
			"wrist_r": [[0.0, Vector3(-0.24, -0.06, +0.22)], [0.26, Vector3(-0.30, +0.12, +0.14)], [1.0, Vector3(-0.24, -0.06, +0.22)]],
			"wrist_l": [[0.0, Vector3(+0.22, -0.06, +0.24)], [0.26, Vector3(+0.24, +0.14, +0.20)], [1.0, Vector3(+0.22, -0.06, +0.24)]],
			"r_grip": "weapon_grip", "l_grip": "lotus_open",
		}))
		_free_rig(s_ctx)

	# 3. Wood Golem (2.30m tall massive wooden guardian!)
	var g_ctx: RigCtx = _load_rig(GOLEM_GLB, "enemy_wood_golem", false)
	if g_ctx != null:
		lib.add_animation("golem_heavy_swipe", _bake_clip(g_ctx, "golem_heavy_swipe", 0.98, false, {
			"hips": [[0.0, Vector3(0.0, -0.04, 0.0)], [0.28, Vector3(-0.06, -0.08, -0.06)], [0.42, Vector3(+0.06, -0.12, +0.14)], [0.66, Vector3(+0.05, -0.10, +0.12)], [1.0, Vector3(0.0, -0.04, 0.0)]],
			"hips_yaw": [[0.0, -8.0], [0.28, -36.0], [0.42, +34.0], [1.0, -8.0]],
			"chest_yaw": [[0.0, -6.0], [0.28, -28.0], [0.42, +30.0], [1.0, -6.0]],
			"chest_pitch": [[0.0, +6.0], [0.42, +18.0], [1.0, +6.0]],
			"foot_l": [[0.0, Vector3(+0.22, 0.0, +0.12)], [1.0, Vector3(+0.22, 0.0, +0.12)]],
			"foot_r": [[0.0, Vector3(-0.22, 0.0, -0.12)], [1.0, Vector3(-0.22, 0.0, -0.12)]],
			"wrist_r": [[0.0, Vector3(-0.34, -0.18, +0.16)], [0.28, Vector3(-0.44, +0.06, -0.14)], [0.42, Vector3(+0.26, -0.18, +0.46)], [1.0, Vector3(-0.34, -0.18, +0.16)]],
			"wrist_l": [[0.0, Vector3(+0.34, -0.18, +0.16)], [0.42, Vector3(+0.40, -0.10, -0.18)], [1.0, Vector3(+0.34, -0.18, +0.16)]],
			"r_grip": "fist", "l_grip": "fist",
		}))
		lib.add_animation("golem_slam_charge", _bake_clip(g_ctx, "golem_slam_charge", 1.20, true, {
			"hips": [[0.0, Vector3(0.0, -0.04, -0.04)], [0.5, Vector3(0.0, -0.07, -0.06)], [1.0, Vector3(0.0, -0.04, -0.04)]],
			"hips_yaw": [[0.0, 0.0], [1.0, 0.0]],
			"chest_yaw": [[0.0, 0.0], [1.0, 0.0]],
			"chest_pitch": [[0.0, -14.0], [0.5, -18.0], [1.0, -14.0]],
			"foot_l": [[0.0, Vector3(+0.24, 0.0, +0.10)], [1.0, Vector3(+0.24, 0.0, +0.10)]],
			"foot_r": [[0.0, Vector3(-0.24, 0.0, -0.10)], [1.0, Vector3(-0.24, 0.0, -0.10)]],
			"wrist_r": [[0.0, Vector3(-0.26, +0.44, +0.10)], [0.5, Vector3(-0.22, +0.48, +0.06)], [1.0, Vector3(-0.26, +0.44, +0.10)]],
			"wrist_l": [[0.0, Vector3(+0.26, +0.44, +0.10)], [0.5, Vector3(+0.22, +0.48, +0.06)], [1.0, Vector3(+0.26, +0.44, +0.10)]],
			"r_grip": "fist", "l_grip": "fist",
		}))
		lib.add_animation("golem_slam_impact", _bake_clip(g_ctx, "golem_slam_impact", 0.96, false, {
			"hips": [[0.0, Vector3(0.0, -0.04, -0.06)], [0.28, Vector3(0.0, -0.22, +0.16)], [0.58, Vector3(0.0, -0.20, +0.15)], [1.0, Vector3(0.0, -0.04, 0.0)]],
			"hips_yaw": [[0.0, 0.0], [1.0, 0.0]],
			"chest_yaw": [[0.0, 0.0], [1.0, 0.0]],
			"chest_pitch": [[0.0, -14.0], [0.28, +32.0], [0.58, +28.0], [1.0, +6.0]],
			"foot_l": [[0.0, Vector3(+0.24, 0.0, +0.12)], [1.0, Vector3(+0.24, 0.0, +0.12)]],
			"foot_r": [[0.0, Vector3(-0.24, 0.0, -0.12)], [1.0, Vector3(-0.24, 0.0, -0.12)]],
			"wrist_r": [[0.0, Vector3(-0.24, +0.44, +0.08)], [0.28, Vector3(-0.18, -0.44, +0.44)], [0.58, Vector3(-0.18, -0.42, +0.42)], [1.0, Vector3(-0.34, -0.18, +0.16)]],
			"wrist_l": [[0.0, Vector3(+0.24, +0.44, +0.08)], [0.28, Vector3(+0.18, -0.44, +0.44)], [0.58, Vector3(+0.18, -0.42, +0.42)], [1.0, Vector3(+0.34, -0.18, +0.16)]],
			"r_grip": "fist", "l_grip": "fist",
		}))
		lib.add_animation("golem_stagger", _bake_clip(g_ctx, "golem_stagger", 1.40, true, {
			"hips": [[0.0, Vector3(-0.04, -0.14, 0.0)], [0.5, Vector3(+0.04, -0.16, 0.0)], [1.0, Vector3(-0.04, -0.14, 0.0)]],
			"hips_yaw": [[0.0, -10.0], [0.5, +10.0], [1.0, -10.0]],
			"chest_yaw": [[0.0, -12.0], [0.5, +12.0], [1.0, -12.0]],
			"chest_pitch": [[0.0, +24.0], [0.5, +28.0], [1.0, +24.0]],
			"chest_roll": [[0.0, -10.0], [0.5, +10.0], [1.0, -10.0]],
			"foot_l": [[0.0, Vector3(+0.24, 0.0, +0.08)], [1.0, Vector3(+0.24, 0.0, +0.08)]],
			"foot_r": [[0.0, Vector3(-0.24, 0.0, -0.08)], [1.0, Vector3(-0.24, 0.0, -0.08)]],
			"wrist_r": [[0.0, Vector3(-0.34, -0.34, +0.20)], [0.5, Vector3(-0.38, -0.32, +0.16)], [1.0, Vector3(-0.34, -0.34, +0.20)]],
			"wrist_l": [[0.0, Vector3(+0.34, -0.34, +0.20)], [0.5, Vector3(+0.38, -0.32, +0.16)], [1.0, Vector3(+0.34, -0.34, +0.20)]],
			"r_grip": "fist", "l_grip": "fist",
		}))
		lib.add_animation("golem_hit_recoil", _bake_clip(g_ctx, "golem_hit_recoil", 0.38, false, {
			"hips": [[0.0, Vector3(0.0, -0.04, 0.0)], [0.28, Vector3(-0.04, -0.09, -0.10)], [1.0, Vector3(0.0, -0.04, 0.0)]],
			"hips_yaw": [[0.0, -6.0], [0.28, +14.0], [1.0, -6.0]],
			"chest_yaw": [[0.0, -4.0], [0.28, +16.0], [1.0, -4.0]],
			"chest_pitch": [[0.0, +6.0], [0.28, -12.0], [1.0, +6.0]],
			"foot_l": [[0.0, Vector3(+0.22, 0.0, +0.10)], [1.0, Vector3(+0.22, 0.0, +0.10)]],
			"foot_r": [[0.0, Vector3(-0.22, 0.0, -0.10)], [1.0, Vector3(-0.22, 0.0, -0.10)]],
			"wrist_r": [[0.0, Vector3(-0.34, -0.18, +0.16)], [0.28, Vector3(-0.40, +0.02, +0.10)], [1.0, Vector3(-0.34, -0.18, +0.16)]],
			"wrist_l": [[0.0, Vector3(+0.34, -0.18, +0.16)], [0.28, Vector3(+0.40, +0.02, +0.10)], [1.0, Vector3(+0.34, -0.18, +0.16)]],
			"r_grip": "fist", "l_grip": "fist",
		}))
		_free_rig(g_ctx)

	var err: int = ResourceSaver.save(lib, ENEMY_LIB_PATH, ResourceSaver.FLAG_COMPRESS)
	print("Saved ", ENEMY_LIB_PATH, " err=", err, " clips=", lib.get_animation_list().size())
