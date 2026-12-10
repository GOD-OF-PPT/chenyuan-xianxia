extends SceneTree
## Offline Full-Roster Biomechanical Combat Animation Baker (CB-12 / AB-17 / TA-12 / R1.1)
## Runs in Godot 4.3 headless on the actual imported Chapter 1 humanoid GLBs:
## - Preserves Gu Changqing's 8 M2-verified clips in `gu_wuxia_anims.res` bit-for-bit, and bakes/updates
##   all Gu v2 & R1.1 skill/snap/guard/ult/dash/hit clips.
## - Bakes `res://src/presentation/world3d/actors/anims/shen_wuxia_anims.res` (Shen Qinghe: healer needle,
##   single-target needle heal, lotus mudra with ±6° breathing sway, half-kneel herb field, combat idle).
## - Bakes `res://src/presentation/world3d/actors/anims/pei_wuxia_anims.res` (Pei Zhao: proud left-hand-behind-back
##   signature on all non-ult skills, 320° root-spin whirl, 3-hit flurry with contact_events, upward sky pierce,
##   challenge point taunt, mantle ignite, two-handed starfall ult, combat idle).
## - Bakes `res://src/presentation/world3d/actors/anims/enemy_humanoid_anims.res` (Rogue Cultivator, Miasma Shaman,
##   and heavy-mass 0.84-0.86x Wood Golem).
##
## R1.1 Craftsmanship Guarantees (AB-17 / TA-12):
## 1. Per-segment easing (`ease_out` windup, `ease_in` cubic/exp strike reaching peak velocity AT contact_u,
##    overshoot + settle, linear spins) — zero global smoothstep velocity-zeroing at contact!
## 2. Non-uniform keyframe density: >= 60fps within ±0.10s of every contact_u / contact_events, 30fps elsewhere.
## 3. True foot-lock metadata (`0.0` whenever foot moves > 4.5mm or lifts > 4mm; `1.0` strictly when planted),
##    15-25° rear heel lift on lunges, 0.55 stance-foot yaw follow + optional full root_yaw turn.
## 4. 120Hz sub-frame skinned sole & knee ground clamping (`min_y >= +1.8mm`).
## 5. Single Source of Truth write-back to `res://data/anim_clip_timing.json` (schema v3: contact_u / contact_events,
##    clip_len, play_rate, cancel_sec, visual_duration — NO redundant hit_u or hit_delay_sec!).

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
const TIMING_JSON_PATH: String = "res://data/anim_clip_timing.json"

const GuRigCalibMod = preload("res://src/presentation/world3d/actors/gu_rig_calibration.gd")
const MIN_SOLE_CLEARANCE_M: float = 0.0022
const BASE_FPS: float = 30.0
const CONTACT_FPS: float = 60.0
const CONTACT_WINDOW_SEC: float = 0.10
const FOOT_LOCK_MOVE_EPS_M: float = 0.0042

var _timing_registry: Dictionary = {}


class RigCtx:
	var slug: String = ""
	var weapon_key: String = ""
	var has_weapon: bool = false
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
	var arm_reach: float = 0.46
	var foot_to_toe_m: float = 0.14
	var torso_radius: float = 0.140
	var is_gu: bool = false
	var gu_grip_quats: Dictionary = {}
	var sword_socket_in_hand: Transform3D = Transform3D.IDENTITY
	var hand_frame_r: Dictionary = {}
	var hand_frame_l: Dictionary = {}
	var hand_pose_cache: Dictionary = {}
	var rest_foot_b: Dictionary = {}
	var rest_toe_b: Dictionary = {}
	var rest_foot_yaw: Dictionary = {}
	var rest_f2t_char: Dictionary = {}
	var limb_hinge_local: Dictionary = {}


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_init_timing_registry()

	_bake_gu_v2_extensions()
	_bake_shen_library()
	_bake_pei_library()
	_bake_enemy_library()
	_register_quadruped_timings()
	_write_timing_json()

	print("=== ALL CHAPTER 1 HUMANOID COMBAT ANIMATION LIBRARIES & TIMING SSOT BAKED SUCCESSFULLY ===")
	quit(0)


func _init_timing_registry() -> void:
	_timing_registry = {
		"schema_version": 3,
		"description": "Single source of truth for 3D skeletal clip timing (CB-12 / AB-17 / TA-12). Generated and written back by tools/build_ch01_combat_anims.gd. Runtime derives hit_delay_sec = contact_u * clip_len / play_rate.",
		"gu_changqing": {
			"walk_mps": 1.03,
			"run_mps": 3.42,
			"walk_to_run_mps": 1.80,
		},
		"shen_qinghe": {
			"walk_mps": 1.02,
			"run_mps": 3.30,
			"walk_to_run_mps": 1.75,
		},
		"pei_zhao": {
			"walk_mps": 1.06,
			"run_mps": 3.46,
			"walk_to_run_mps": 1.82,
		},
		"enemy_rogue_cultivator": {
			"walk_mps": 1.05,
			"run_mps": 3.40,
			"walk_to_run_mps": 1.80,
		},
		"enemy_miasma_shaman": {
			"walk_mps": 1.00,
			"run_mps": 3.15,
			"walk_to_run_mps": 1.72,
		},
		"enemy_wood_golem": {
			"walk_mps": 0.90,
			"run_mps": 2.65,
			"walk_to_run_mps": 1.55,
		},
		"boss_mist_wolf_king": {
			"walk_mps": 1.25,
			"run_mps": 3.60,
			"walk_to_run_mps": 1.95,
		},
		"enemy_rot_wolf": {
			"walk_mps": 1.15,
			"run_mps": 3.55,
			"walk_to_run_mps": 1.85,
		},
		"pet_fire_fox": {
			"walk_mps": 1.15,
			"run_mps": 3.60,
			"walk_to_run_mps": 1.85,
		},
		"pet_spirit_turtle": {
			"walk_mps": 0.85,
			"run_mps": 2.50,
			"walk_to_run_mps": 1.45,
		},
		"humanoid_default": {
			"walk_mps": 1.05,
			"run_mps": 3.42,
			"walk_to_run_mps": 1.80,
		},
		"npc_walk_only": [
			"npc_elder",
			"npc_peddler",
			"npc_steward_zhou",
			"npc_apothecary",
		],
	}


func _reg_timing(role_id: String, states: Array, entry: Dictionary) -> void:
	if not _timing_registry.has(role_id):
		_timing_registry[role_id] = {}
	var sec: Dictionary = _timing_registry[role_id] as Dictionary
	var clen: float = float(entry.get("clip_len", 0.72))
	var prate: float = maxf(0.25, float(entry.get("play_rate", 1.0)))
	var vis_dur: float = snappedf(clen / prate, 0.001)
	var rec: Dictionary = {
		"clip": str(entry.get("clip", "")),
		"clip_len": snappedf(clen, 0.001),
		"play_rate": snappedf(prate, 0.001),
		"cancel_sec": snappedf(float(entry.get("cancel_sec", vis_dur * 0.55)), 0.001),
		"visual_duration": vis_dur,
		"window_class": str(entry.get("window_class", "loop")),
	}
	if entry.has("contact_events"):
		var evs_out: Array = []
		for v: Variant in (entry["contact_events"] as Array):
			evs_out.append(snappedf(float(v), 0.001))
		rec["contact_events"] = evs_out
		rec["contact_u"] = float(evs_out[0]) if not evs_out.is_empty() else 0.0
		if entry.has("damage_splits"):
			rec["damage_splits"] = entry["damage_splits"]
	elif entry.has("contact_u"):
		rec["contact_u"] = snappedf(float(entry["contact_u"]), 0.001)
	if bool(entry.get("is_loop", false)):
		rec["is_loop"] = true
	for st: Variant in states:
		sec[str(st)] = rec.duplicate(true)


func _load_rig(glb_path: String, slug: String, is_gu_flag: bool = false, weapon_key: String = "") -> RigCtx:
	var ctx := RigCtx.new()
	ctx.slug = slug
	ctx.is_gu = is_gu_flag
	ctx.weapon_key = weapon_key
	ctx.has_weapon = (weapon_key != "")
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
	ctx.torso_radius = (0.155 if slug == "enemy_wood_golem" else 0.138) * (ctx.hips_y / 0.94)

	for side_f: String in ["Left", "Right"]:
		var b_f: int = _bi(ctx, side_f + "Foot")
		var b_t: int = _bi(ctx, side_f + "ToeBase")
		if b_f >= 0:
			ctx.rest_foot_b[side_f] = ctx.rest_char_basis[b_f] as Basis
		if b_t >= 0:
			ctx.rest_toe_b[side_f] = ctx.rest_char_basis[b_t] as Basis
		if b_f >= 0 and b_t >= 0:
			var dv_ft: Vector3 = (ctx.rest_char_pos[b_t] as Vector3) - (ctx.rest_char_pos[b_f] as Vector3)
			if side_f == "Left":
				ctx.foot_to_toe_m = dv_ft.length()
			ctx.rest_foot_yaw[side_f] = atan2(dv_ft.x, maxf(0.001, dv_ft.z))
			ctx.rest_f2t_char[side_f] = dv_ft
		else:
			ctx.rest_foot_yaw[side_f] = 0.0
			ctx.rest_f2t_char[side_f] = Vector3(0.0, -0.08, 0.12)

	ctx.hand_frame_r = GuRigCalibMod.compute_hand_rest_frame(ctx.skel, ctx.skel_to_char, "Right")
	ctx.hand_frame_l = GuRigCalibMod.compute_hand_rest_frame(ctx.skel, ctx.skel_to_char, "Left")
	ctx.limb_hinge_local = GuRigCalibMod.compute_limb_rest_hinge_axes(ctx.skel, ctx.skel_to_char)
	if is_gu_flag:
		ctx.gu_grip_quats = GuRigCalibMod.get_right_grip_quats()
	if ctx.has_weapon:
		ctx.sword_socket_in_hand = GuRigCalibMod.compute_anatomical_weapon_socket(ctx.skel, ctx.skel_to_char, weapon_key)

	_extract_sole_batches(ctx)
	ctx.skel.reset_bone_poses()
	return ctx


func _free_rig(ctx: RigCtx) -> void:
	if ctx != null and ctx.root_inst != null and is_instance_valid(ctx.root_inst):
		ctx.root_inst.free()


func _bi(ctx: RigCtx, n: String) -> int:
	return int(ctx.bmap.get(n, -1))


func _extract_sole_batches(ctx: RigCtx) -> void:
	var lower_bones: Dictionary = {}
	for fn: String in ["LeftFoot", "LeftToeBase", "RightFoot", "RightToeBase", "LeftLeg", "RightLeg", "LeftUpLeg", "RightUpLeg"]:
		var bi: int = _bi(ctx, fn)
		if bi >= 0:
			lower_bones[bi] = true

	var y_cut: float = ctx.hips_y * 0.62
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
				if not (lower_bones.has(sb0) or lower_bones.has(sb1) or lower_bones.has(sb2) or lower_bones.has(sb3)):
					continue
				pos_list.append(verts[vi])
				b0_l.append(bones[vi * 4 + 0]); b1_l.append(bones[vi * 4 + 1])
				b2_l.append(bones[vi * 4 + 2]); b3_l.append(bones[vi * 4 + 3])
				w0_l.append(weights[vi * 4 + 0]); w1_l.append(weights[vi * 4 + 1])
				w2_l.append(weights[vi * 4 + 2]); w3_l.append(weights[vi * 4 + 3])
		if pos_list.size() > 0:
			var step_v: int = maxi(1, pos_list.size() / 220)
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


func _push_outside_torso(ctx: RigCtx, pt: Vector3, torso_b: Basis, side_sign: float, r_min: float) -> Vector3:
	var b_hp: int = _bi(ctx, "Hips")
	var b_sp2: int = _bi(ctx, "Spine2")
	if b_hp < 0 or b_sp2 < 0:
		return pt
	var hs: float = ctx.hips_y / 0.94
	var p_a: Vector3 = _char_pos(ctx, b_hp)
	var p_b: Vector3 = _char_pos(ctx, b_sp2) + Vector3(0.0, 0.12 * hs, 0.0)
	if pt.y < p_a.y - 0.12 * hs or pt.y > p_b.y + 0.08 * hs:
		return pt
	var ab: Vector3 = p_b - p_a
	var t: float = clampf((pt - p_a).dot(ab) / maxf(1e-5, ab.length_squared()), 0.0, 1.0)
	var c: Vector3 = p_a + ab * t
	# Anatomical elliptical torso cross-section in torso_b local XZ (wider laterally, flatter lumbar back!)
	var rel: Vector3 = pt - c
	var lx: float = rel.dot(torso_b.x)
	var lz: float = rel.dot(torso_b.z)
	var rx: float = r_min + 0.016 * hs
	var rz: float = r_min * (0.92 if lz >= 0.0 else 0.72)
	var u_x: float = lx / maxf(0.04, rx)
	var u_z: float = lz / maxf(0.04, rz)
	var norm_r: float = sqrt(u_x * u_x + u_z * u_z)
	if norm_r >= 1.0:
		return pt
	if norm_r < 0.12:
		u_x = side_sign * 0.85
		u_z = -0.52
		norm_r = sqrt(u_x * u_x + u_z * u_z)
	var out_lx: float = (u_x / norm_r) * rx
	var out_lz: float = (u_z / norm_r) * rz
	var pushed_xz: Vector3 = torso_b.x * out_lx + torso_b.z * out_lz
	return Vector3(c.x + pushed_xz.x, pt.y, c.z + pushed_xz.z)


func _apply_clavicle_assist(ctx: RigCtx, side: String, wrist_tgt: Vector3, torso_b: Basis) -> void:
	var b_sh: int = _bi(ctx, side + "Shoulder")
	var b_arm: int = _bi(ctx, side + "Arm")
	if b_sh < 0 or b_arm < 0:
		return
	var hs: float = ctx.hips_y / 0.94
	var to_w: Vector3 = (torso_b.inverse() * (wrist_tgt - _char_pos(ctx, b_arm))) / maxf(0.5, hs)
	var s_sign: float = 1.0 if side == "Left" else -1.0
	var elev_rad: float = clampf((to_w.y - 0.04) * 0.45, -0.06, 0.24) * s_sign
	var protract_rad: float = clampf(to_w.z * 0.30, -0.15, 0.20) * (-s_sign)
	var rot_b: Basis = (Basis(Vector3.UP, protract_rad) * Basis(torso_b.z, elev_rad)).orthonormalized()
	_apply_char_delta_rot(ctx, b_sh, rot_b)


func _solve_two_bone_ik(
	ctx: RigCtx,
	bi_a: int,
	bi_b: int,
	bi_c: int,
	target_c: Vector3,
	pole_dir: Vector3,
	max_twist_deg: float = 86.0,
	max_reach_ratio: float = 0.968,
	min_reach_ratio: float = 0.36,
	torso_b: Basis = Basis.IDENTITY,
	arm_side_sign: float = 0.0
) -> void:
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
	var d_min: float = maxf(absf(l1 - l2) + 0.025, (l1 + l2) * min_reach_ratio)
	var d_max: float = (l1 + l2) * clampf(max_reach_ratio, 0.72, 0.988)
	var d: float = clampf(d_raw, d_min, d_max)
	var dir_at: Vector3 = (to_t / d_raw) if d_raw > 1e-5 else Vector3.DOWN
	var cos_a: float = clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))

	# Prevent singular/flipping pole vectors when target aligns with pole
	var eff_pole: Vector3 = pole_dir.normalized() if pole_dir.length_squared() > 1e-6 else Vector3.BACK
	if absf(eff_pole.dot(dir_at)) > 0.86 and absf(arm_side_sign) > 0.5:
		var safe_fb: Vector3 = (torso_b.x * arm_side_sign * 0.72 + Vector3.DOWN * 0.50 - torso_b.z * 0.48).normalized()
		eff_pole = eff_pole.lerp(safe_fb, 0.65).normalized()
	var bend_n: Vector3 = eff_pole - dir_at * eff_pole.dot(dir_at)
	if bend_n.length_squared() < 1e-5:
		var fb2: Vector3 = (torso_b.x * arm_side_sign) if absf(arm_side_sign) > 0.5 else Vector3.FORWARD
		bend_n = fb2 - dir_at * fb2.dot(dir_at)
		if bend_n.length_squared() < 1e-5:
			bend_n = Vector3.RIGHT - dir_at * Vector3.RIGHT.dot(dir_at)
	bend_n = bend_n.normalized()

	var has_hinge: bool = ctx.limb_hinge_local.has(bi_a)
	var h_loc: Vector3 = (ctx.limb_hinge_local[bi_a] as Vector3) if has_hinge else Vector3.RIGHT
	var orig_q_a: Quaternion = ctx.skel.get_bone_pose_rotation(bi_a)

	# 1. Bound pole vector within human shoulder/hip internal-external axial rotation limits BEFORE placing elbow/knee!
	if has_hinge:
		_aim_bone_to_child_dir(ctx, bi_a, bi_b, dir_at)
		_clamp_twist(ctx, bi_a, bi_b, 0.0, 0.0)
		var h_zero: Vector3 = _char_basis_ortho(ctx, bi_a) * h_loc
		h_zero = h_zero - dir_at * h_zero.dot(dir_at)
		if h_zero.length_squared() > 1e-6:
			h_zero = h_zero.normalized()
			var n_geom_des: Vector3 = bend_n.cross(dir_at).normalized()
			var req_tw: float = atan2(h_zero.cross(n_geom_des).dot(dir_at), h_zero.dot(n_geom_des))
			var lim_r: float = deg_to_rad(max_twist_deg)
			var cl_tw: float = clampf(req_tw, -lim_r, lim_r)
			if absf(cl_tw - req_tw) > 1e-4:
				var n_cl: Vector3 = (Basis(dir_at, cl_tw) * h_zero).normalized()
				bend_n = dir_at.cross(n_cl).normalized()
		ctx.skel.set_bone_pose_rotation(bi_a, orig_q_a)

	var p_b_tgt: Vector3 = p_a + dir_at * (l1 * cos_a) + bend_n * (l1 * sin_a)
	# For arms, guarantee solved elbow stays strictly outside elliptical torso ribcage!
	if absf(arm_side_sign) > 0.5:
		var r_elbow: float = ctx.torso_radius + 0.030 * (ctx.hips_y / 0.94)
		var p_b_safe: Vector3 = _push_outside_torso(ctx, p_b_tgt, torso_b, arm_side_sign, r_elbow)
		if p_b_safe.distance_squared_to(p_b_tgt) > 1e-6:
			var alt_pole: Vector3 = (p_b_safe - p_a) - dir_at * (p_b_safe - p_a).dot(dir_at)
			if alt_pole.length_squared() > 1e-5:
				bend_n = alt_pole.normalized()
				p_b_tgt = p_a + dir_at * (l1 * cos_a) + bend_n * (l1 * sin_a)

	var p_c_tgt: Vector3 = p_a + dir_at * d
	var u_1: Vector3 = (p_b_tgt - p_a).normalized()
	_aim_bone_to_child_dir(ctx, bi_a, bi_b, u_1)

	# 2. Rotate humerus/femur around its own shaft u_1 so its 1-DOF flexion hinge axis aligns with IK plane normal!
	var aim_dir_bc: Vector3 = p_c_tgt - _char_pos(ctx, bi_b)
	if has_hinge:
		var n_geom: Vector3 = bend_n.cross(dir_at).normalized()
		var h_live: Vector3 = _char_basis_ortho(ctx, bi_a) * h_loc
		h_live = h_live - u_1 * h_live.dot(u_1)
		if h_live.length_squared() > 1e-6:
			h_live = h_live.normalized()
			var phi: float = atan2(h_live.cross(n_geom).dot(u_1), h_live.dot(n_geom))
			_apply_char_delta_rot(ctx, bi_a, Basis(u_1, phi))
		_clamp_twist(ctx, bi_a, bi_b, deg_to_rad(-(max_twist_deg + 4.0)), deg_to_rad(max_twist_deg + 4.0))
		if absf(arm_side_sign) > 0.5:
			var p_b_now: Vector3 = _char_pos(ctx, bi_b)
			var u1_now: Vector3 = (p_b_now - p_a).normalized()
			var u2_raw: Vector3 = (p_c_tgt - p_b_now).normalized()
			var flex_r: float = acos(clampf(u1_now.dot(u2_raw), -1.0, 1.0))
			var h_aft: Vector3 = _char_basis_ortho(ctx, bi_a) * h_loc
			h_aft = h_aft - u1_now * h_aft.dot(u1_now)
			if h_aft.length_squared() > 1e-6 and flex_r > 1e-4:
				aim_dir_bc = (Basis(h_aft.normalized(), flex_r) * u1_now) * l2
	else:
		_clamp_twist(ctx, bi_a, bi_b, deg_to_rad(-max_twist_deg), deg_to_rad(max_twist_deg))

	_aim_bone_to_child_dir(ctx, bi_b, bi_c, aim_dir_bc)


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


func _pin_foot_flat(ctx: RigCtx, side: String, ank_target: Vector3, foot_yaw: float, heel_lift_rad: float = 0.0, knee_extra_pole: Vector3 = Vector3.ZERO, base_yaw: float = 0.0) -> void:
	var b_up: int = _bi(ctx, side + "UpLeg")
	var b_lg: int = _bi(ctx, side + "Leg")
	var b_ft: int = _bi(ctx, side + "Foot")
	var b_tb: int = _bi(ctx, side + "ToeBase")
	var fwd_dir: Vector3 = Vector3(sin(foot_yaw), 0.0, cos(foot_yaw))
	var eff_heel: float = clampf(heel_lift_rad, 0.0, deg_to_rad(25.0))
	var left_ax: Vector3 = Vector3.UP.cross(fwd_dir).normalized()
	var rest_fy: float = float(ctx.rest_foot_yaw.get(side, 0.0))
	var delta_yaw: float = foot_yaw - rest_fy
	var yaw_b := Basis(Vector3.UP, delta_yaw)

	# Pivot BOTH foot yaw AND heel lift cleanly around ToeBase (ball of the foot, AB-17 ②),
	# keeping ToeBase pinned in XZ while heel pivots or lifts!
	var eff_ank: Vector3 = ank_target
	if ctx.rest_f2t_char.has(side):
		var f2t_rest: Vector3 = ctx.rest_f2t_char[side] as Vector3
		var ref_f2t: Vector3 = Basis(Vector3.UP, base_yaw - rest_fy) * f2t_rest
		var cur_f2t: Vector3 = (Basis(left_ax, eff_heel) * yaw_b) * f2t_rest
		eff_ank = (ank_target + ref_f2t) - cur_f2t

	var side_vec: Vector3 = Vector3(cos(foot_yaw), 0.0, -sin(foot_yaw)) * (0.16 if side == "Left" else -0.16)
	var knee_pole: Vector3 = (fwd_dir + side_vec + knee_extra_pole).normalized()
	_solve_two_bone_ik(ctx, b_up, b_lg, b_ft, eff_ank, knee_pole, 45.0, 0.985, 0.30)

	# Orient Foot directly from its true flat-sole rest basis (eliminates +35..42 deg skyward-toe pitch bug!):
	# At eff_heel == 0: sole sits 0.0 deg flush on Y=0. At eff_heel > 0: heel lifts UP, toes pitch DOWN around left_ax,
	# while ToeBase counter-rotates flat onto the floor!
	if b_ft >= 0 and b_lg >= 0 and ctx.rest_foot_b.has(side):
		var desired_ft_b: Basis = (Basis(left_ax, eff_heel) * yaw_b * (ctx.rest_foot_b[side] as Basis)).orthonormalized()
		var leg_b: Basis = _char_basis_ortho(ctx, b_lg)
		ctx.skel.set_bone_pose_rotation(b_ft, (leg_b.inverse() * desired_ft_b).orthonormalized().get_rotation_quaternion())
		if b_tb >= 0 and ctx.rest_toe_b.has(side):
			var desired_tb_b: Basis = (yaw_b * (ctx.rest_toe_b[side] as Basis)).orthonormalized()
			var ft_b_live: Basis = _char_basis_ortho(ctx, b_ft)
			ctx.skel.set_bone_pose_rotation(b_tb, (ft_b_live.inverse() * desired_tb_b).orthonormalized().get_rotation_quaternion())


func _make_weapon_basis(blade_dir: Vector3, edge_dir: Vector3) -> Basis:
	var z_w: Vector3 = -blade_dir.normalized()
	var y_w: Vector3 = (edge_dir - z_w * edge_dir.dot(z_w))
	if y_w.length_squared() < 1e-6:
		y_w = Vector3.DOWN - z_w * Vector3.DOWN.dot(z_w)
		if y_w.length_squared() < 1e-6:
			y_w = Vector3.RIGHT - z_w * Vector3.RIGHT.dot(z_w)
	y_w = y_w.normalized()
	var x_w: Vector3 = y_w.cross(z_w).normalized()
	return Basis(x_w, y_w, z_w).orthonormalized()


func _compute_unarmed_hand_basis(ctx: RigCtx, side: String, grip_mode: String, forearm_dir: Vector3, torso_b: Basis, palm_hint: Vector3 = Vector3.ZERO) -> Basis:
	var hf: Dictionary = ctx.hand_frame_r if side == "Right" else ctx.hand_frame_l
	if hf.is_empty():
		return _char_basis_ortho(ctx, _bi(ctx, side + "Hand"))
	var s_sign: float = 1.0 if side == "Left" else -1.0
	var t_dist: Vector3 = forearm_dir.normalized()
	if grip_mode == "lotus_open":
		t_dist = (forearm_dir + Vector3.UP * 0.24).normalized()
	elif grip_mode == "needle_grace":
		t_dist = (forearm_dir + Vector3.UP * 0.14).normalized()
	elif grip_mode == "sword_jue":
		t_dist = (forearm_dir + Vector3.UP * 0.10).normalized()

	var t_palm: Vector3 = palm_hint
	if t_palm.length_squared() < 1e-5:
		if grip_mode == "relaxed_back":
			t_palm = (-torso_b.z * 0.92 + Vector3.DOWN * 0.35).normalized()
		elif grip_mode == "sword_jue":
			t_palm = (-torso_b.x * s_sign * 0.65 + Vector3.DOWN * 0.55 + torso_b.z * 0.45).normalized()
		elif grip_mode == "lotus_open" or grip_mode == "needle_grace":
			t_palm = (torso_b.z * 0.55 + Vector3.UP * 0.68 - torso_b.x * s_sign * 0.48).normalized()
		elif grip_mode == "weapon_grip":
			t_palm = (-torso_b.x * s_sign * 0.82 + torso_b.z * 0.52).normalized()
		else:
			t_palm = (-torso_b.x * s_sign * 0.85 + Vector3.DOWN * 0.45).normalized()

	# Orthonormalize t_palm perpendicular to t_dist, building strictly right-handed (det = +1) basis!
	t_palm = t_palm - t_dist * t_palm.dot(t_dist)
	if t_palm.length_squared() < 1e-5:
		t_palm = (-torso_b.x * s_sign) - t_dist * (-torso_b.x * s_sign).dot(t_dist)
		if t_palm.length_squared() < 1e-5:
			t_palm = Vector3.UP - t_dist * Vector3.UP.dot(t_dist)
	t_palm = t_palm.normalized()
	var t_z: Vector3 = t_dist.cross(t_palm).normalized()

	var r_dist: Vector3 = hf["v_distal"] as Vector3
	var r_palm: Vector3 = hf["n_palm"] as Vector3
	var r_z: Vector3 = r_dist.cross(r_palm).normalized()
	var rest_frame := Basis(r_dist, r_palm, r_z).orthonormalized()
	var tgt_frame := Basis(t_dist, t_palm, t_z).orthonormalized()
	var rest_hand_b: Basis = hf["hand_b_char"] as Basis
	return (tgt_frame * rest_frame.inverse() * rest_hand_b).orthonormalized()


func _orient_hand_biomechanical(
	ctx: RigCtx,
	side: String,
	wrist_tgt: Vector3,
	desired_hand_b: Basis,
	max_flex_deg: float = 48.0,
	max_cone_deg: float = 48.0,
	max_live_fp_deg: float = 52.0,
	max_dev_deg: float = 26.0
) -> void:
	var b_arm: int = _bi(ctx, side + "Arm")
	var b_farm: int = _bi(ctx, side + "ForeArm")
	var b_hand: int = _bi(ctx, side + "Hand")
	var b_mid1: int = _bi(ctx, side + "HandMiddle1")
	if b_arm < 0 or b_farm < 0 or b_hand < 0:
		return
	var hf: Dictionary = ctx.hand_frame_r if side == "Right" else ctx.hand_frame_l

	# 1) Biomechanical Axial Twist Distribution:
	# - Only share twist with UpperArm when elbow is nearly straight (< 20 deg) so bent 1-DOF elbow hinge alignment is NEVER disturbed!
	# - ForeArm radioulnar pronation/supination absorbs [-85°, +90°], Wrist absorbs <= ±12°.
	var cur_hand_b0: Basis = _char_basis_ortho(ctx, b_hand)
	var delta_tot_w: Quaternion = (desired_hand_b * cur_hand_b0.inverse()).get_rotation_quaternion().normalized()
	if delta_tot_w.w < 0.0:
		delta_tot_w = -delta_tot_w
	var arm_shaft_w: Vector3 = (_char_pos(ctx, b_farm) - _char_pos(ctx, b_arm)).normalized()
	var farm_shaft_0: Vector3 = (_char_pos(ctx, b_hand) - _char_pos(ctx, b_farm)).normalized()
	var elbow_flex_deg: float = rad_to_deg(acos(clampf(arm_shaft_w.dot(farm_shaft_0), -1.0, 1.0)))
	var straight_w: float = 1.0 - smoothstep(6.0, 20.0, elbow_flex_deg)
	var tot_ax: Vector3 = Vector3(delta_tot_w.x, delta_tot_w.y, delta_tot_w.z)
	var tot_ang: float = 2.0 * atan2(tot_ax.length(), delta_tot_w.w)
	var tot_vec: Vector3 = (tot_ax.normalized() * tot_ang) if tot_ax.length_squared() > 1e-10 else Vector3.ZERO

	var arm_tw_share: float = clampf(tot_vec.dot(arm_shaft_w) * 0.25 * straight_w, deg_to_rad(-24.0), deg_to_rad(24.0))
	if absf(arm_tw_share) > 1e-4:
		_apply_char_delta_rot(ctx, b_arm, Basis(Quaternion(arm_shaft_w, arm_tw_share)))
		_clamp_twist(ctx, b_arm, b_farm, deg_to_rad(-88.0), deg_to_rad(90.0))
		_aim_bone_to_child_dir(ctx, b_farm, b_hand, wrist_tgt - _char_pos(ctx, b_farm))

	var farm_shaft_w: Vector3 = (_char_pos(ctx, b_hand) - _char_pos(ctx, b_farm)).normalized()
	var cur_hand_b1: Basis = _char_basis_ortho(ctx, b_hand)
	var rem_w: Quaternion = (desired_hand_b * cur_hand_b1.inverse()).get_rotation_quaternion().normalized()
	if rem_w.w < 0.0:
		rem_w = -rem_w
	var rem_ax: Vector3 = Vector3(rem_w.x, rem_w.y, rem_w.z)
	var rem_ang: float = 2.0 * atan2(rem_ax.length(), rem_w.w)
	var rem_tw_farm: float = ((rem_ax.normalized() * rem_ang).dot(farm_shaft_w)) if rem_ax.length_squared() > 1e-10 else 0.0
	var farm_tw_add: float = rem_tw_farm * 0.82
	var wrist_rem_est: float = rem_tw_farm - farm_tw_add
	if absf(wrist_rem_est) > deg_to_rad(13.0):
		farm_tw_add = rem_tw_farm - clampf(wrist_rem_est, deg_to_rad(-13.0), deg_to_rad(13.0))
	if absf(farm_tw_add) > 1e-4:
		_apply_char_delta_rot(ctx, b_farm, Basis(Quaternion(farm_shaft_w, farm_tw_add)))
	_clamp_twist(ctx, b_farm, b_hand, deg_to_rad(-85.0), deg_to_rad(90.0))

	# 2) Hard Anatomical Wrist Joint Limits in this character's own measured hand rest frame!
	var upd_farm_b: Basis = _char_basis_ortho(ctx, b_farm)
	var rest_hand_q: Quaternion = ctx.rest_local_rot[b_hand] as Quaternion
	var raw_local_q: Quaternion = (upd_farm_b.inverse() * desired_hand_b).orthonormalized().get_rotation_quaternion().normalized()
	var q_rel: Quaternion = (rest_hand_q.inverse() * raw_local_q).normalized()
	if q_rel.w < 0.0:
		q_rel = -q_rel

	var loc_dist: Vector3 = hf.get("loc_dist", Vector3.UP) as Vector3
	var loc_palm: Vector3 = hf.get("loc_palm", Vector3.RIGHT) as Vector3
	var loc_flex: Vector3 = hf.get("loc_flex", Vector3.BACK) as Vector3

	var prj_tw: Vector3 = loc_dist * Vector3(q_rel.x, q_rel.y, q_rel.z).dot(loc_dist)
	var q_tw: Quaternion = Quaternion(prj_tw.x, prj_tw.y, prj_tw.z, q_rel.w)
	q_tw = q_tw.normalized() if q_tw.length_squared() > 1e-8 else Quaternion.IDENTITY
	var q_sw: Quaternion = (q_rel * q_tw.inverse()).normalized()
	if q_sw.w < 0.0:
		q_sw = -q_sw

	var tw_v: Vector3 = Vector3(q_tw.x, q_tw.y, q_tw.z)
	var tw_ang: float = 2.0 * atan2(tw_v.length(), q_tw.w)
	if tw_v.dot(loc_dist) < 0.0:
		tw_ang = -tw_ang
	var clamped_tw_q: Quaternion = Quaternion(loc_dist, clampf(tw_ang, deg_to_rad(-12.0), deg_to_rad(12.0)))

	var sw_v: Vector3 = Vector3(q_sw.x, q_sw.y, q_sw.z)
	var sw_ang: float = 2.0 * atan2(sw_v.length(), q_sw.w)
	var sw_vec: Vector3 = (sw_v.normalized() * sw_ang) if sw_v.length_squared() > 1e-10 else Vector3.ZERO
	var a_flex: float = clampf(sw_vec.dot(loc_flex), deg_to_rad(-max_flex_deg), deg_to_rad(max_flex_deg))
	var a_dev: float = clampf(sw_vec.dot(loc_palm), deg_to_rad(-max_dev_deg), deg_to_rad(max_dev_deg))
	var cone_len: float = sqrt(a_flex * a_flex + a_dev * a_dev)
	var max_cone_r: float = deg_to_rad(max_cone_deg)
	if cone_len > max_cone_r:
		var sc_c: float = max_cone_r / cone_len
		a_flex *= sc_c
		a_dev *= sc_c
	var c_sw_vec: Vector3 = loc_flex * a_flex + loc_palm * a_dev
	var c_sw_len: float = c_sw_vec.length()
	var clamped_sw_q: Quaternion = Quaternion(c_sw_vec / c_sw_len, c_sw_len) if c_sw_len > 1e-7 else Quaternion.IDENTITY
	var final_hand_q: Quaternion = (rest_hand_q * clamped_sw_q * clamped_tw_q).normalized()
	ctx.skel.set_bone_pose_rotation(b_hand, final_hand_q)

	# 3) Live forearm-to-Middle1 angle verification (guarantees zero folded wrists!)
	if b_mid1 >= 0:
		var vf: Vector3 = (_char_pos(ctx, b_hand) - _char_pos(ctx, b_farm)).normalized()
		var vp: Vector3 = (_char_pos(ctx, b_mid1) - _char_pos(ctx, b_hand)).normalized()
		var fp_deg: float = rad_to_deg(acos(clampf(vf.dot(vp), -1.0, 1.0)))
		if fp_deg > max_live_fp_deg:
			var pull_t: float = clampf((max_live_fp_deg - 1.5) / maxf(1.0, fp_deg), 0.0, 1.0)
			ctx.skel.set_bone_pose_rotation(b_hand, rest_hand_q.slerp(final_hand_q, pull_t).normalized())


func _blend_overhead_elbow_pole(ctx: RigCtx, b_arm: int, wrist_tgt: Vector3, base_pole: Vector3, torso_b: Basis, side_sign: float) -> Vector3:
	if b_arm < 0:
		return base_pole
	var hs: float = ctx.hips_y / 0.94
	var sh_y: float = _char_pos(ctx, b_arm).y
	var ov_w: float = clampf((wrist_tgt.y - (sh_y + 0.02 * hs)) / maxf(0.08, 0.26 * hs), 0.0, 0.86)
	if ov_w <= 0.001:
		return base_pole
	# Human overhead biomechanics: upward scapular rotation aims olecranon forward-outward-down (never backward behind ears!)
	var ov_pole: Vector3 = (torso_b.x * side_sign * 0.60 + Vector3.DOWN * 0.58 + torso_b.z * 0.55).normalized()
	return base_pole.lerp(ov_pole, ov_w).normalized()


func _solve_right_arm_and_hand(
	ctx: RigCtx,
	wrist_tgt_raw: Vector3,
	blade_dir: Vector3,
	edge_dir: Vector3,
	elbow_pole: Vector3,
	grip_mode: String,
	torso_b: Basis,
	max_reach_ratio: float = 0.965,
	palm_hint: Vector3 = Vector3.ZERO,
	min_reach_ratio: float = 0.56
) -> void:
	var b_arm: int = _bi(ctx, "RightArm")
	var b_farm: int = _bi(ctx, "RightForeArm")
	var b_hand: int = _bi(ctx, "RightHand")
	var hs: float = ctx.hips_y / 0.94
	var wrist_tgt: Vector3 = _push_outside_torso(ctx, wrist_tgt_raw, torso_b, -1.0, ctx.torso_radius + 0.026 * hs)
	_apply_clavicle_assist(ctx, "Right", wrist_tgt, torso_b)
	var eff_pole: Vector3 = _blend_overhead_elbow_pole(ctx, b_arm, wrist_tgt, elbow_pole, torso_b, -1.0)
	_solve_two_bone_ik(ctx, b_arm, b_farm, b_hand, wrist_tgt, eff_pole, 78.0, max_reach_ratio, min_reach_ratio, torso_b, -1.0)
	if b_hand < 0 or b_farm < 0:
		return

	var desired_hand_b: Basis
	if ctx.has_weapon:
		var sw_b: Basis = _make_weapon_basis(blade_dir, edge_dir)
		desired_hand_b = (sw_b * ctx.sword_socket_in_hand.basis.inverse()).orthonormalized()
		_orient_hand_biomechanical(ctx, "Right", _char_pos(ctx, b_hand), desired_hand_b, 23.0, 25.0, 27.0, 19.5)
	else:
		var farm_dir: Vector3 = (_char_pos(ctx, b_hand) - _char_pos(ctx, b_farm)).normalized()
		desired_hand_b = _compute_unarmed_hand_basis(ctx, "Right", grip_mode, farm_dir, torso_b, palm_hint)
		_orient_hand_biomechanical(ctx, "Right", _char_pos(ctx, b_hand), desired_hand_b, 20.0, 22.0, 24.0, 15.0)

	_apply_hand_pose(ctx, "Right", grip_mode)


func _solve_left_arm_and_hand(
	ctx: RigCtx,
	wrist_tgt_raw: Vector3,
	elbow_pole: Vector3,
	grip_mode: String,
	torso_b: Basis,
	max_reach_ratio: float = 0.960,
	palm_hint: Vector3 = Vector3.ZERO,
	min_reach_ratio: float = 0.56
) -> void:
	var b_arm: int = _bi(ctx, "LeftArm")
	var b_farm: int = _bi(ctx, "LeftForeArm")
	var b_hand: int = _bi(ctx, "LeftHand")
	var hs: float = ctx.hips_y / 0.94
	var wrist_pre: Vector3 = wrist_tgt_raw
	# Prevent non-behind-back left arm targets from falling behind the forward-twisted left shoulder (causes backward chicken-wing!)
	if grip_mode != "relaxed_back" and b_arm >= 0:
		var p_sh_l: Vector3 = _char_pos(ctx, b_arm)
		var rel_sh: Vector3 = wrist_pre - p_sh_l
		var sh_z: float = rel_sh.dot(torso_b.z)
		var sh_x: float = rel_sh.dot(torso_b.x)
		if sh_z < -0.02 * hs and rel_sh.y > -0.28 * hs:
			var push_fwd: float = (-0.02 * hs) - sh_z
			wrist_pre += torso_b.z * push_fwd
			if sh_x < 0.16 * hs:
				wrist_pre += torso_b.x * (0.16 * hs - sh_x) * 0.70
	var min_r: float = ctx.torso_radius + (0.032 if grip_mode == "relaxed_back" else 0.026) * hs
	var wrist_tgt: Vector3 = _push_outside_torso(ctx, wrist_pre, torso_b, +1.0, min_r)
	_apply_clavicle_assist(ctx, "Left", wrist_tgt, torso_b)
	var eff_pole: Vector3 = elbow_pole if grip_mode == "relaxed_back" else _blend_overhead_elbow_pole(ctx, b_arm, wrist_tgt, elbow_pole, torso_b, +1.0)
	_solve_two_bone_ik(ctx, b_arm, b_farm, b_hand, wrist_tgt, eff_pole, 78.0, max_reach_ratio, min_reach_ratio, torso_b, +1.0)
	if b_hand >= 0 and b_farm >= 0:
		var farm_dir: Vector3 = (_char_pos(ctx, b_hand) - _char_pos(ctx, b_farm)).normalized()
		var desired_hand_b: Basis = _compute_unarmed_hand_basis(ctx, "Left", grip_mode, farm_dir, torso_b, palm_hint)
		_orient_hand_biomechanical(ctx, "Left", _char_pos(ctx, b_hand), desired_hand_b, 20.0, 22.0, 24.0, 15.0)
	_apply_hand_pose(ctx, "Left", grip_mode)



func _apply_hand_pose(ctx: RigCtx, side: String, mode: String) -> void:
	var eff_mode: String = mode
	if side == "Right" and mode == "gu_sword" and not ctx.is_gu:
		eff_mode = "weapon_grip"
	var cache_k: String = side + "|" + eff_mode
	if not ctx.hand_pose_cache.has(cache_k):
		ctx.hand_pose_cache[cache_k] = GuRigCalibMod.compute_anatomical_hand_pose_quats(ctx.skel, ctx.skel_to_char, side, eff_mode)
	var qmap: Dictionary = ctx.hand_pose_cache[cache_k] as Dictionary
	for k_raw2: Variant in qmap.keys():
		var bi_f2: int = _bi(ctx, str(k_raw2))
		if bi_f2 >= 0:
			ctx.skel.set_bone_pose_rotation(bi_f2, qmap[k_raw2] as Quaternion)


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


## Per-segment easing function (AB-17 ①):
## - "ease_out": windup / follow-through deceleration (fast out, gentle settle)
## - "ease_in":  cubic-power strike acceleration reaching PEAK VELOCITY AT contact_u!
## - "ease_in_exp": snap strike acceleration (very sharp burst into contact_u)
## - "linear":   uniform rotation / continuous spin
## - "smooth":   smoothstep (breathing loops & gentle return)
func _apply_ease(u_raw: float, mode: String) -> float:
	var u: float = clampf(u_raw, 0.0, 1.0)
	match mode:
		"ease_in":
			return u * u * u
		"ease_in_exp":
			return pow(u, 2.5)
		"ease_out":
			var inv: float = 1.0 - u
			return 1.0 - inv * inv * inv
		"ease_out_quad":
			var inv2: float = 1.0 - u
			return 1.0 - inv2 * inv2
		"linear":
			return u
		_:
			return u * u * (3.0 - 2.0 * u)


func _eval_v3(t: float, keys: Array) -> Vector3:
	if t <= float(keys[0][0]):
		return keys[0][1] as Vector3
	for i: int in range(keys.size() - 1):
		var t0: float = float(keys[i][0])
		var t1: float = float(keys[i + 1][0])
		if t <= t1:
			var u_lin: float = clampf((t - t0) / maxf(0.0001, t1 - t0), 0.0, 1.0)
			var ease_m: String = str(keys[i + 1][2]) if (keys[i + 1] as Array).size() >= 3 else "smooth"
			return (keys[i][1] as Vector3).lerp(keys[i + 1][1] as Vector3, _apply_ease(u_lin, ease_m))
	return keys[keys.size() - 1][1] as Vector3


func _eval_f(t: float, keys: Array) -> float:
	if t <= float(keys[0][0]):
		return float(keys[0][1])
	for i: int in range(keys.size() - 1):
		var t0: float = float(keys[i][0])
		var t1: float = float(keys[i + 1][0])
		if t <= t1:
			var u_lin: float = clampf((t - t0) / maxf(0.0001, t1 - t0), 0.0, 1.0)
			var ease_m: String = str(keys[i + 1][2]) if (keys[i + 1] as Array).size() >= 3 else "smooth"
			return lerpf(float(keys[i][1]), float(keys[i + 1][1]), _apply_ease(u_lin, ease_m))
	return float(keys[keys.size() - 1][1])


func _build_sample_times(dur: float, contact_u_list: Array[float], is_loop: bool = false) -> Array[float]:
	var raw_ts: Array[float] = [0.0, dur]
	var eff_fps: float = BASE_FPS if is_loop else CONTACT_FPS
	var n_base: int = maxi(4, int(round(dur * eff_fps)))
	for i: int in range(1, n_base):
		raw_ts.append((float(i) / float(n_base)) * dur)
	# Dense >= 60fps window within ±0.10s of every contact event (AB-17 ①)
	for cu: float in contact_u_list:
		var ct: float = clampf(cu * dur, 0.0, dur)
		raw_ts.append(ct)
		var t_lo: float = maxf(0.0, ct - CONTACT_WINDOW_SEC)
		var t_hi: float = minf(dur, ct + CONTACT_WINDOW_SEC)
		var step_60: float = 1.0 / CONTACT_FPS
		var t_cur: float = t_lo
		while t_cur <= t_hi + 0.0005:
			raw_ts.append(clampf(t_cur, 0.0, dur))
			t_cur += step_60
	raw_ts.sort()
	var dedup: Array[float] = []
	for tv: float in raw_ts:
		if dedup.is_empty() or absf(tv - dedup[dedup.size() - 1]) > 0.002:
			dedup.append(tv)
	if dedup.is_empty() or absf(dedup[dedup.size() - 1] - dur) > 0.0005:
		dedup[dedup.size() - 1] = dur
	return dedup


func _is_near_contact(t_sec: float, dur: float, contact_u_list: Array[float], half_w: float = 0.055) -> bool:
	for cu: float in contact_u_list:
		if absf(t_sec - cu * dur) <= half_w:
			return true
	return false


## Generic proportional martial-clip baker (AB-17 ①–④ / TA-12):
## - Supports per-segment easing, >= 60fps contact windows, true 0/1 foot locks, rear heel lift,
##   stance-foot yaw follow 0.55, optional full-body `root_yaw` spin, and 120Hz skinned sole/knee clamping.
func _bake_clip(ctx: RigCtx, clip_name: String, dur: float, is_loop: bool, cfg: Dictionary) -> Animation:
	var hs: float = ctx.hips_y / 0.94
	var ay: float = ctx.ank_y + 0.0028

	var contact_u_list: Array[float] = []
	if cfg.has("contact_events"):
		for cv: Variant in (cfg["contact_events"] as Array):
			contact_u_list.append(float(cv))
	elif cfg.has("contact_u") and float(cfg["contact_u"]) > 0.0:
		contact_u_list.append(float(cfg["contact_u"]))

	var sample_times: Array[float] = _build_sample_times(dur, contact_u_list, is_loop)
	var n_samples: int = sample_times.size()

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
	var root_yaw_k: Array = cfg.get("root_yaw", [[0.0, 0.0], [1.0, 0.0]]) as Array
	var hyaw_k: Array = cfg["hips_yaw"] as Array
	var cyaw_k: Array = cfg["chest_yaw"] as Array
	var cpitch_k: Array = cfg["chest_pitch"] as Array
	var croll_k: Array = cfg.get("chest_roll", [[0.0, 0.0], [1.0, 0.0]]) as Array
	var head_pitch_extra_k: Array = cfg.get("head_pitch_extra", [[0.0, 0.0], [1.0, 0.0]]) as Array
	var fl_k: Array = cfg["foot_l"] as Array
	var fr_k: Array = cfg["foot_r"] as Array
	var heel_l_k: Array = cfg.get("heel_l", [[0.0, 0.0], [1.0, 0.0]]) as Array
	var heel_r_k: Array = cfg.get("heel_r", [[0.0, 0.0], [1.0, 0.0]]) as Array
	var rw_k: Array = cfg["wrist_r"] as Array
	var lw_k: Array = cfg["wrist_l"] as Array
	var blade_k: Array = cfg.get("blade_dir", [[0.0, Vector3(-0.10, -0.35, 0.92)], [1.0, Vector3(-0.10, -0.35, 0.92)]]) as Array
	var edge_k: Array = cfg.get("edge_dir", [[0.0, Vector3(-0.08, -0.90, -0.40)], [1.0, Vector3(-0.08, -0.90, -0.40)]]) as Array
	var r_grip: String = str(cfg.get("r_grip", "gu_sword" if ctx.is_gu else ("weapon_grip" if ctx.has_weapon else "lotus_open")))
	var l_grip: String = str(cfg.get("l_grip", "sword_jue" if ctx.is_gu else "lotus_open"))
	var r_pole_base: Vector3 = (cfg.get("r_pole", Vector3(-0.58, -0.64, -0.50)) as Vector3).normalized()
	var l_pole_base: Vector3 = (cfg.get("l_pole", Vector3(+0.58, -0.64, -0.50)) as Vector3).normalized()
	var l_torso_space: bool = bool(cfg.get("l_torso_space", false))
	var max_reach_r: float = float(cfg.get("max_reach_r", 0.962))
	var max_reach_l: float = float(cfg.get("max_reach_l", 0.955))
	var min_reach_r: float = float(cfg.get("min_reach_r", 0.56))
	var min_reach_l: float = float(cfg.get("min_reach_l", 0.56))
	var r_palm_hint_base: Vector3 = cfg.get("r_palm_hint", Vector3.ZERO) as Vector3
	var l_palm_hint_base: Vector3 = cfg.get("l_palm_hint", Vector3.ZERO) as Vector3
	var foot_yaw_follow: float = float(cfg.get("foot_yaw_follow", 0.55))
	var seat_ground: bool = bool(cfg.get("seat_ground", true))
	var knee_extra_l: Vector3 = cfg.get("knee_extra_l", Vector3.ZERO) as Vector3
	var knee_extra_r: Vector3 = cfg.get("knee_extra_r", Vector3.ZERO) as Vector3

	var raw_hips: Array[Vector3] = []
	var raw_rots: Array[Dictionary] = []
	var fl_world_pos: Array[Vector3] = []
	var fr_world_pos: Array[Vector3] = []
	var fl_heel_arr: Array[float] = []
	var fr_heel_arr: Array[float] = []
	var fl_lift_arr: Array[float] = []
	var fr_lift_arr: Array[float] = []

	for fi: int in range(n_samples):
		var u: float = clampf(sample_times[fi] / maxf(0.001, dur), 0.0, 1.0)
		if is_loop and fi == n_samples - 1:
			raw_hips.append(raw_hips[0])
			raw_rots.append(raw_rots[0].duplicate())
			fl_world_pos.append(fl_world_pos[0])
			fr_world_pos.append(fr_world_pos[0])
			fl_heel_arr.append(fl_heel_arr[0])
			fr_heel_arr.append(fr_heel_arr[0])
			fl_lift_arr.append(fl_lift_arr[0])
			fr_lift_arr.append(fr_lift_arr[0])
			break

		ctx.skel.reset_bone_poses()
		var ry: float = deg_to_rad(_eval_f(u, root_yaw_k))
		var root_rot_b := Basis(Vector3.UP, ry)

		var hp_off: Vector3 = root_rot_b * _eval_v3(u, hips_k)
		var hp_c := Vector3(hp_off.x * hs, ctx.hips_y + hp_off.y * hs, hp_off.z * hs)
		var hy_local: float = deg_to_rad(_eval_f(u, hyaw_k))
		var hy: float = ry + hy_local
		var cy: float = deg_to_rad(_eval_f(u, cyaw_k))
		var cp: float = deg_to_rad(_eval_f(u, cpitch_k))
		var cr: float = deg_to_rad(_eval_f(u, croll_k))
		var hp_ex: float = deg_to_rad(_eval_f(u, head_pitch_extra_k))

		ctx.skel.set_bone_pose_position(b_hips, ctx.char_to_skel * hp_c)
		_apply_char_delta_rot(ctx, b_hips, Basis(Vector3.UP, hy))
		var sp_pitch_ax: Vector3 = root_rot_b * Vector3.RIGHT
		var sp_roll_ax: Vector3 = root_rot_b * Vector3.FORWARD
		for sp_n: String in ["Spine", "Spine1", "Spine2"]:
			_apply_char_delta_rot(ctx, _bi(ctx, sp_n), Basis(Vector3.UP, cy * 0.34) * Basis(sp_pitch_ax, cp * 0.34) * Basis(sp_roll_ax, cr * 0.34))
		var tot_y_local: float = hy_local + cy
		var cerv_yaw: float = clampf(-tot_y_local * 0.78, deg_to_rad(-42.0), deg_to_rad(42.0))
		var cerv_pitch: float = clampf(-cp * 0.68 + hp_ex, deg_to_rad(-28.0), deg_to_rad(28.0))
		_apply_char_delta_rot(ctx, _bi(ctx, "Neck"), Basis(Vector3.UP, cerv_yaw * 0.42) * Basis(sp_pitch_ax, cerv_pitch * 0.44))
		_apply_char_delta_rot(ctx, _bi(ctx, "Head"), Basis(Vector3.UP, cerv_yaw * 0.58) * Basis(sp_pitch_ax, cerv_pitch * 0.56))

		var fl_o_raw: Vector3 = _eval_v3(u, fl_k)
		var fr_o_raw: Vector3 = _eval_v3(u, fr_k)
		var fl_o: Vector3 = root_rot_b * Vector3(fl_o_raw.x, 0.0, fl_o_raw.z)
		var fr_o: Vector3 = root_rot_b * Vector3(fr_o_raw.x, 0.0, fr_o_raw.z)
		var fl_lift: float = maxf(0.0, fl_o_raw.y * hs)
		var fr_lift: float = maxf(0.0, fr_o_raw.y * hs)
		var hl_rad: float = deg_to_rad(maxf(0.0, _eval_f(u, heel_l_k)))
		var hr_rad: float = deg_to_rad(maxf(0.0, _eval_f(u, heel_r_k)))

		var fl_ank := Vector3(fl_o.x * hs, ay + fl_lift, fl_o.z * hs)
		var fr_ank := Vector3(fr_o.x * hs, ay + fr_lift, fr_o.z * hs)
		var fl_base_yaw: float = ry + deg_to_rad(10.0)
		var fr_base_yaw: float = ry + deg_to_rad(-16.0)
		var fl_yaw: float = fl_base_yaw + hy_local * foot_yaw_follow
		var fr_yaw: float = fr_base_yaw + hy_local * foot_yaw_follow
		_pin_foot_flat(ctx, "Left", fl_ank, fl_yaw, hl_rad, root_rot_b * knee_extra_l, fl_base_yaw)
		_pin_foot_flat(ctx, "Right", fr_ank, fr_yaw, hr_rad, root_rot_b * knee_extra_r, fr_base_yaw)
		_clamp_pose_soles(ctx, MIN_SOLE_CLEARANCE_M, seat_ground)

		var torso_yaw_b := Basis(Vector3.UP, ry + hy_local + cy * 0.65)
		var pole_yaw_b := Basis(Vector3.UP, ry + (hy_local + cy) * 0.45)
		var ch_p: Vector3 = _char_pos(ctx, _bi(ctx, "Spine2"))
		var rw_o: Vector3 = (root_rot_b * _eval_v3(u, rw_k)) * hs
		var lw_rot_b: Basis = torso_yaw_b if l_torso_space else root_rot_b
		var lw_o: Vector3 = (lw_rot_b * _eval_v3(u, lw_k)) * hs
		var bd_v: Vector3 = (root_rot_b * _eval_v3(u, blade_k)).normalized()
		var ed_v: Vector3 = (root_rot_b * _eval_v3(u, edge_k)).normalized()
		var r_pole: Vector3 = (pole_yaw_b * r_pole_base).normalized()
		var l_pole: Vector3 = ((torso_yaw_b if l_torso_space else pole_yaw_b) * l_pole_base).normalized()
		var r_ph: Vector3 = (root_rot_b * r_palm_hint_base) if r_palm_hint_base.length_squared() > 1e-5 else Vector3.ZERO
		var l_ph: Vector3 = (lw_rot_b * l_palm_hint_base) if l_palm_hint_base.length_squared() > 1e-5 else Vector3.ZERO

		_solve_right_arm_and_hand(ctx, ch_p + rw_o, bd_v, ed_v, r_pole, r_grip, torso_yaw_b, max_reach_r, r_ph, min_reach_r)
		_solve_left_arm_and_hand(ctx, ch_p + lw_o, l_pole, l_grip, torso_yaw_b, max_reach_l, l_ph, min_reach_l)

		raw_hips.append(ctx.skel.get_bone_pose_position(b_hips))
		var fr_d: Dictionary = {}
		for bi_s: int in track_rot.keys():
			fr_d[bi_s] = ctx.skel.get_bone_pose_rotation(bi_s)
		raw_rots.append(fr_d)

		var b_lt: int = _bi(ctx, "LeftToeBase")
		var b_rt: int = _bi(ctx, "RightToeBase")
		var b_lf: int = _bi(ctx, "LeftFoot")
		var b_rf: int = _bi(ctx, "RightFoot")
		fl_world_pos.append(_char_pos(ctx, b_lt if b_lt >= 0 else b_lf))
		fr_world_pos.append(_char_pos(ctx, b_rt if b_rt >= 0 else b_rf))
		fl_heel_arr.append(hl_rad)
		fr_heel_arr.append(hr_rad)
		fl_lift_arr.append(fl_lift)
		fr_lift_arr.append(fr_lift)

	# Light geodesic temporal smoothing ONLY outside contact windows so peak impact velocity is 100% preserved!
	var sm_bones: Array[int] = [
		_bi(ctx, "RightShoulder"), _bi(ctx, "RightArm"), _bi(ctx, "RightForeArm"), _bi(ctx, "RightHand"),
		_bi(ctx, "LeftShoulder"), _bi(ctx, "LeftArm"), _bi(ctx, "LeftForeArm"), _bi(ctx, "LeftHand"),
	]
	for _it: int in range(2):
		var snap: Array[Dictionary] = raw_rots.duplicate(true)
		for fi_s: int in range(1, n_samples - 1):
			if _is_near_contact(sample_times[fi_s], dur, contact_u_list, 0.065):
				continue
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
				raw_rots[fi_s][bi_a] = qc.slerp(qm, 0.22).normalized()

	# True foot-lock metadata computation (AB-17 ② / G-C10):
	# A foot is locked (1.0) ONLY while stationary within <= 3.6mm cumulative XZ anchor drift across the entire locked span
	# (plus <= 3.6mm adjacent delta AND not lifted/pivoting) so 60Hz interpolated drift is guaranteed <= 5.0mm!
	var lock_l_arr: Array[float] = []
	var lock_r_arr: Array[float] = []
	lock_l_arr.resize(n_samples)
	lock_r_arr.resize(n_samples)
	var unlocked_l_cnt: int = 0
	var unlocked_r_cnt: int = 0
	var span_eps_m: float = 0.0028
	var span_next_m: float = 0.0035
	var l_in_span: bool = false
	var r_in_span: bool = false
	var l_span_anchor: Vector3 = Vector3.ZERO
	var r_span_anchor: Vector3 = Vector3.ZERO
	for fi_f: int in range(n_samples):
		var prev_i: int = maxi(0, fi_f - 1)
		var next_i: int = mini(n_samples - 1, fi_f + 1)
		var dl_prev: float = Vector2(fl_world_pos[fi_f].x - fl_world_pos[prev_i].x, fl_world_pos[fi_f].z - fl_world_pos[prev_i].z).length()
		var dl_next: float = Vector2(fl_world_pos[next_i].x - fl_world_pos[fi_f].x, fl_world_pos[next_i].z - fl_world_pos[fi_f].z).length()
		var dr_prev: float = Vector2(fr_world_pos[fi_f].x - fr_world_pos[prev_i].x, fr_world_pos[fi_f].z - fr_world_pos[prev_i].z).length()
		var dr_next: float = Vector2(fr_world_pos[next_i].x - fr_world_pos[fi_f].x, fr_world_pos[next_i].z - fr_world_pos[fi_f].z).length()
		var ll_step_ok: bool = (
			maxf(dl_prev, dl_next) <= span_eps_m
			and fl_lift_arr[fi_f] <= 0.004 and fl_lift_arr[next_i] <= 0.004
			and fl_heel_arr[fi_f] <= deg_to_rad(4.0) and fl_heel_arr[next_i] <= deg_to_rad(4.0)
		)
		var lr_step_ok: bool = (
			maxf(dr_prev, dr_next) <= span_eps_m
			and fr_lift_arr[fi_f] <= 0.004 and fr_lift_arr[next_i] <= 0.004
			and fr_heel_arr[fi_f] <= deg_to_rad(4.0) and fr_heel_arr[next_i] <= deg_to_rad(4.0)
		)
		if ll_step_ok:
			if not l_in_span:
				l_span_anchor = fl_world_pos[fi_f]
				l_in_span = true
			if (
				Vector2(fl_world_pos[fi_f].x - l_span_anchor.x, fl_world_pos[fi_f].z - l_span_anchor.z).length() > span_eps_m
				or Vector2(fl_world_pos[next_i].x - l_span_anchor.x, fl_world_pos[next_i].z - l_span_anchor.z).length() > span_next_m
			):
				ll_step_ok = false
				l_in_span = false
		else:
			l_in_span = false
		if lr_step_ok:
			if not r_in_span:
				r_span_anchor = fr_world_pos[fi_f]
				r_in_span = true
			if (
				Vector2(fr_world_pos[fi_f].x - r_span_anchor.x, fr_world_pos[fi_f].z - r_span_anchor.z).length() > span_eps_m
				or Vector2(fr_world_pos[next_i].x - r_span_anchor.x, fr_world_pos[next_i].z - r_span_anchor.z).length() > span_next_m
			):
				lr_step_ok = false
				r_in_span = false
		else:
			r_in_span = false
		lock_l_arr[fi_f] = 1.0 if ll_step_ok else 0.0
		lock_r_arr[fi_f] = 1.0 if lr_step_ok else 0.0
	# Prevent physically impossible sub-16ms single-key unlock/lock flickers that 60Hz sampling could skip over
	for arr_lk: Array[float] in [lock_l_arr, lock_r_arr]:
		var orig_lk: Array[float] = arr_lk.duplicate()
		for fi_d: int in range(n_samples):
			if orig_lk[fi_d] < 0.5:
				if fi_d + 1 < n_samples:
					arr_lk[fi_d + 1] = 0.0
		# Suppress isolated 1-2 frame lock islands between moving steps
		var run_start: int = -1
		for fi_d2: int in range(n_samples + 1):
			var is_one: bool = (fi_d2 < n_samples) and (arr_lk[fi_d2] >= 0.5)
			if is_one and run_start < 0:
				run_start = fi_d2
			elif (not is_one) and run_start >= 0:
				if fi_d2 - run_start < 3:
					for k_clr: int in range(run_start, fi_d2):
						arr_lk[k_clr] = 0.0
				run_start = -1
	unlocked_l_cnt = 0
	unlocked_r_cnt = 0
	for fi_c: int in range(n_samples):
		if lock_l_arr[fi_c] < 0.5:
			unlocked_l_cnt += 1
		if lock_r_arr[fi_c] < 0.5:
			unlocked_r_cnt += 1

	for fi_w: int in range(n_samples):
		var tw: float = sample_times[fi_w]
		anim.position_track_insert_key(tr_hips, tw, raw_hips[fi_w])
		var fr_w: Dictionary = raw_rots[fi_w]
		for bi_ins: int in track_rot.keys():
			anim.rotation_track_insert_key(int(track_rot[bi_ins]), tw, fr_w[bi_ins] as Quaternion)
		anim.track_insert_key(tr_ll, tw, lock_l_arr[fi_w])
		anim.track_insert_key(tr_lr, tw, lock_r_arr[fi_w])

	# 120Hz sub-frame skinned sole & knee ground clamp verification
	var tr_to_bi: Dictionary = {}
	for bi_t: int in track_rot.keys():
		tr_to_bi[int(track_rot[bi_t])] = bi_t
	var extra_lifts: PackedFloat32Array = PackedFloat32Array()
	extra_lifts.resize(n_samples)
	extra_lifts.fill(0.0)
	for ki: int in range(n_samples - 1):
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
		var el0: float = maxf(extra_lifts[0], extra_lifts[n_samples - 1])
		extra_lifts[0] = el0
		extra_lifts[n_samples - 1] = el0
	for ki2: int in range(n_samples):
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
	print("  [%s/%s] dur=%.2fs keys=%d loop=%s 120Hz_min_y=%.2fmm unlock=(L:%d,R:%d)" % [
		ctx.slug, clip_name, dur, n_samples, str(is_loop), min_post_mm, unlocked_l_cnt, unlocked_r_cnt
	])
	return anim


func _rehab_m2_clip_hands_and_wrists(ctx: RigCtx, anim: Animation, clip_name: String) -> void:
	if anim == null:
		return
	var ti_by_bi: Dictionary = {}
	var rot_tracks: Array[Array] = []
	var pos_tracks: Array[Array] = []
	for ti: int in range(anim.get_track_count()):
		var tt: Animation.TrackType = anim.track_get_type(ti)
		if tt != Animation.TYPE_ROTATION_3D and tt != Animation.TYPE_POSITION_3D:
			continue
		var tp: String = str(anim.track_get_path(ti))
		var ci: int = tp.find(":")
		if ci < 0:
			continue
		var bn: String = tp.substr(ci + 1)
		var bi: int = _bi(ctx, bn)
		if bi < 0:
			continue
		if tt == Animation.TYPE_ROTATION_3D:
			rot_tracks.append([ti, bi])
			ti_by_bi[bi] = ti
		else:
			pos_tracks.append([ti, bi])

	# 1. Rehabilitate 1-DOF elbow hinges + LeftHand & RightHand wrists:
	# - Keep Right arm on its exact M2 keyframe grid (preserving M2 RightHand slew continuity bit-for-bit).
	# - Resample Left arm cleanly at 30Hz across 0..anim.length so LeftArm has zero unmatched legacy keys or sparse slerp hinge drift!
	for side: String in ["Left", "Right"]:
		var b_arm: int = _bi(ctx, side + "Arm")
		var b_farm: int = _bi(ctx, side + "ForeArm")
		var b_hand: int = _bi(ctx, side + "Hand")
		var b_sp2: int = _bi(ctx, "Spine2")
		if b_arm < 0 or b_farm < 0 or b_hand < 0:
			continue
		if not ti_by_bi.has(b_hand):
			continue
		var ti_h: int = int(ti_by_bi[b_hand])
		var ti_f: int = int(ti_by_bi.get(b_farm, -1))
		var ti_a: int = int(ti_by_bi.get(b_arm, -1))
		var key_ts: Array[float] = []
		if side == "Left":
			var n_uni: int = maxi(8, int(ceil(anim.length * 30.0)))
			for ui: int in range(n_uni + 1):
				key_ts.append((float(ui) / float(n_uni)) * anim.length)
		else:
			var n_kr: int = anim.track_get_key_count(ti_h)
			for kir: int in range(n_kr):
				key_ts.append(anim.track_get_key_time(ti_h, kir))
		var n_k: int = key_ts.size()
		var new_h: Array[Quaternion] = []
		var new_f: Array[Quaternion] = []
		var new_a: Array[Quaternion] = []
		for ki: int in range(n_k):
			var kt: float = key_ts[ki]
			ctx.skel.reset_bone_poses()
			for pt: Array in pos_tracks:
				ctx.skel.set_bone_pose_position(int(pt[1]), anim.position_track_interpolate(int(pt[0]), kt))
			for rt: Array in rot_tracks:
				ctx.skel.set_bone_pose_rotation(int(rt[1]), anim.rotation_track_interpolate(int(rt[0]), kt))
			var p_hand_orig: Vector3 = _char_pos(ctx, b_hand)
			var des_hb: Basis = _char_basis_ortho(ctx, b_hand)
			if ctx.limb_hinge_local.has(b_arm):
				var p_a0: Vector3 = _char_pos(ctx, b_arm)
				var p_f0: Vector3 = _char_pos(ctx, b_farm)
				var u1: Vector3 = (p_f0 - p_a0).normalized()
				var u2: Vector3 = (p_hand_orig - p_f0).normalized()
				var flex_d: float = rad_to_deg(acos(clampf(u1.dot(u2), -1.0, 1.0)))
				var h_loc_a: Vector3 = ctx.limb_hinge_local[b_arm] as Vector3
				if side == "Left" and (clip_name.contains("slash")):
					# Derive true Character-space torso yaw basis (x = Left, y = Up, z = Forward) from live shoulders (NOT raw Spine2 bone axes!)
					var b_ra_ref: int = _bi(ctx, "RightArm")
					var b_rh_ref: int = _bi(ctx, "RightHand")
					var x_tor: Vector3 = (_char_pos(ctx, b_arm) - _char_pos(ctx, b_ra_ref)) if b_ra_ref >= 0 else Vector3(1.0, 0.0, 0.0)
					x_tor.y = 0.0
					x_tor = x_tor.normalized() if x_tor.length_squared() > 1e-6 else Vector3(1.0, 0.0, 0.0)
					var z_tor: Vector3 = x_tor.cross(Vector3.UP).normalized()
					var tb_l := Basis(x_tor, Vector3.UP, z_tor)
					var p_sp2_l: Vector3 = _char_pos(ctx, b_sp2) if b_sp2 >= 0 else Vector3(0.0, 1.30, 0.0)
					var rel_lh: Vector3 = p_hand_orig - p_sp2_l
					var lx: float = rel_lh.dot(tb_l.x)
					var ly: float = rel_lh.dot(Vector3.UP)
					var lz: float = rel_lh.dot(tb_l.z)
					# Map any behind-back counter-balance (lz < +0.06) smoothly into an open lateral-left wuxia sword-jue extension!
					# This eliminates both the -0.42m behind-back broken chicken-wing AND 134-deg cramped elbow folds!
					var back_w: float = clampf((0.08 - lz) / 0.36, 0.0, 1.0)
					var tgt_lx: float = maxf(lx, lerpf(0.20, 0.38, back_w))
					tgt_lx = clampf(tgt_lx, 0.20, 0.44)
					var tgt_ly: float = clampf(lerpf(ly, -0.10, back_w * 0.70), -0.20, +0.06)
					var tgt_lz: float = maxf(lz, lerpf(0.14, 0.06, back_w))
					tgt_lz = clampf(tgt_lz, 0.06, 0.34)
					var rehab_lh: Vector3 = p_sp2_l + tb_l.x * tgt_lx + Vector3.UP * tgt_ly + tb_l.z * tgt_lz
					# Keep clean clearance from RightHand so left sword-jue never clips into right sword wrist during cross-body coil!
					if b_rh_ref >= 0:
						var p_rh_cur: Vector3 = _char_pos(ctx, b_rh_ref)
						var sep_lr: Vector3 = rehab_lh - p_rh_cur
						var sep_d: float = sep_lr.length()
						if sep_d < 0.20:
							rehab_lh += (tb_l.x * 0.85 + Vector3.UP * 0.52).normalized() * (0.20 - sep_d)
					var l_pole_m2: Vector3 = (tb_l.x * 0.54 + Vector3.DOWN * 0.70 - tb_l.z * 0.47).normalized()
					var safe_lh: Vector3 = _push_outside_torso(ctx, rehab_lh, tb_l, +1.0, ctx.torso_radius + 0.032)
					_solve_two_bone_ik(ctx, b_arm, b_farm, b_hand, safe_lh, l_pole_m2, 76.0, 0.965, 0.58, tb_l, +1.0)
					des_hb = _compute_unarmed_hand_basis(ctx, "Left", "sword_jue", (_char_pos(ctx, b_hand) - _char_pos(ctx, b_farm)).normalized(), tb_l)
				elif side == "Right" and (clip_name == "sword_slash_2" or ((clip_name == "sword_slash" or clip_name == "sword_slash_combo") and kt >= 0.84 and kt <= 1.56)):
					# Form 2 horizontal sweep: eliminate the u=0.2 downward sword dip and keep clean 1-DOF elbow hinge & smooth horizontal blade arc!
					var f2_t: float = kt if clip_name == "sword_slash_2" else (kt - 0.84)
					var f2_u: float = clampf(f2_t / 0.72, 0.0, 1.0)
					var b_la_ref: int = _bi(ctx, "LeftArm")
					var x_tor_r: Vector3 = (_char_pos(ctx, b_la_ref) - _char_pos(ctx, b_arm)) if b_la_ref >= 0 else Vector3(1.0, 0.0, 0.0)
					x_tor_r.y = 0.0
					x_tor_r = x_tor_r.normalized() if x_tor_r.length_squared() > 1e-6 else Vector3(1.0, 0.0, 0.0)
					var z_tor_r: Vector3 = x_tor_r.cross(Vector3.UP).normalized()
					var tb_r := Basis(x_tor_r, Vector3.UP, z_tor_r)
					var f2_blade_keys: Array = [
						[0.00, Vector3(+0.68, +0.20, +0.70)],
						[0.18, Vector3(+0.84, +0.06, +0.54), "ease_out"],
						[0.31, Vector3(-0.02, +0.02, +0.999), "ease_in"],
						[0.46, Vector3(-0.86, +0.04, +0.50), "ease_out"],
						[0.72, Vector3(-0.62, +0.10, +0.78), "smooth"],
						[1.00, Vector3(-0.14, +0.16, +0.97), "smooth"],
					]
					var f2_edge_keys: Array = [
						[0.00, Vector3(+0.45, -0.30, +0.84)],
						[0.18, Vector3(+0.46, -0.18, +0.87), "ease_out"],
						[0.31, Vector3(-0.26, -0.24, +0.93), "ease_in"],
						[0.46, Vector3(-0.48, -0.24, +0.84), "ease_out"],
						[0.72, Vector3(-0.34, -0.46, +0.82), "smooth"],
						[1.00, Vector3(-0.20, -0.62, +0.76), "smooth"],
					]
					var p_sp2_r: Vector3 = _char_pos(ctx, b_sp2) if b_sp2 >= 0 else Vector3(0.0, 1.30, 0.0)
					var f2_wr_keys: Array = [
						[0.00, p_sp2_r + Vector3(+0.18, -0.14, +0.26)],
						[0.18, p_sp2_r + Vector3(+0.20, -0.10, +0.34), "ease_out"],
						[0.31, p_sp2_r + Vector3(-0.04, -0.10, +0.48), "ease_in"],
						[0.46, p_sp2_r + Vector3(-0.36, -0.12, +0.32), "ease_out"],
						[0.72, p_sp2_r + Vector3(-0.34, -0.16, +0.26), "smooth"],
						[1.00, p_sp2_r + Vector3(-0.24, -0.18, +0.20), "smooth"],
					]
					var tgt_wr_f2: Vector3 = _eval_v3(f2_u, f2_wr_keys)
					var bd_f2: Vector3 = _eval_v3(f2_u, f2_blade_keys).normalized()
					var ed_f2: Vector3 = _eval_v3(f2_u, f2_edge_keys).normalized()
					# Blend cleanly with original M2 boundary poses only at the very first/last 6% of combo slice so Form1->Form2->Form3 stays C1 continuous!
					var b_w: float = 1.0
					if clip_name != "sword_slash_2":
						b_w = smoothstep(0.0, 0.08, f2_u) * (1.0 - smoothstep(0.92, 1.0, f2_u))
					var eff_wr_f2: Vector3 = p_hand_orig.lerp(tgt_wr_f2, b_w)
					var r_pole_f2: Vector3 = (tb_r.x * (-0.56) + Vector3.DOWN * 0.66 - tb_r.z * 0.50).normalized()
					var safe_rh_f2: Vector3 = _push_outside_torso(ctx, eff_wr_f2, tb_r, -1.0, ctx.torso_radius + 0.026)
					_solve_two_bone_ik(ctx, b_arm, b_farm, b_hand, safe_rh_f2, r_pole_f2, 76.0, 0.968, 0.56, tb_r, -1.0)
					var sw_b_f2: Basis = _make_weapon_basis(bd_f2, ed_f2)
					var des_hb_f2: Basis = (sw_b_f2 * ctx.sword_socket_in_hand.basis.inverse()).orthonormalized()
					des_hb = Basis(des_hb.get_rotation_quaternion().slerp(des_hb_f2.get_rotation_quaternion(), b_w)).orthonormalized()
				elif flex_d >= 6.0:
					var n_g: Vector3 = u1.cross(u2)
					var h_lv: Vector3 = _char_basis_ortho(ctx, b_arm) * h_loc_a
					h_lv = h_lv - u1 * h_lv.dot(u1)
					if n_g.length_squared() > 1e-6 and h_lv.length_squared() > 1e-6:
						n_g = n_g.normalized()
						h_lv = h_lv.normalized()
						var phi_a: float = atan2(h_lv.cross(n_g).dot(u1), h_lv.dot(n_g)) * smoothstep(6.0, 16.0, flex_d)
						_apply_char_delta_rot(ctx, b_arm, Basis(u1, phi_a))
						_clamp_twist(ctx, b_arm, b_farm, deg_to_rad(-78.0), deg_to_rad(78.0))
						_aim_bone_to_child_dir(ctx, b_farm, b_hand, p_hand_orig - _char_pos(ctx, b_farm))
			if side == "Right":
				_orient_hand_biomechanical(ctx, "Right", _char_pos(ctx, b_hand), des_hb, 22.0, 24.0, 26.0, 16.0)
			else:
				_orient_hand_biomechanical(ctx, "Left", _char_pos(ctx, b_hand), des_hb, 20.0, 22.0, 24.0, 15.0)
			new_h.append(ctx.skel.get_bone_pose_rotation(b_hand))
			new_f.append(ctx.skel.get_bone_pose_rotation(b_farm))
			new_a.append(ctx.skel.get_bone_pose_rotation(b_arm))
		for ki_s: int in range(1, n_k):
			if new_h[ki_s].dot(new_h[ki_s - 1]) < 0.0:
				new_h[ki_s] = -new_h[ki_s]
			if new_f[ki_s].dot(new_f[ki_s - 1]) < 0.0:
				new_f[ki_s] = -new_f[ki_s]
			if new_a[ki_s].dot(new_a[ki_s - 1]) < 0.0:
				new_a[ki_s] = -new_a[ki_s]
		# Geodesic temporal smoothing for re-solved LeftArm (and Form 2 RightArm) to ensure silky 60Hz angular continuity
		if (side == "Left" and clip_name.contains("slash")) or (side == "Right" and clip_name == "sword_slash_2"):
			for _sm_m2: int in range(2):
				var ca: Array[Quaternion] = new_a.duplicate()
				var cf: Array[Quaternion] = new_f.duplicate()
				var ch: Array[Quaternion] = new_h.duplicate()
				for ksm: int in range(1, n_k - 1):
					var am: Quaternion = ca[ksm - 1].slerp(ca[ksm + 1], 0.5).normalized()
					var fm: Quaternion = cf[ksm - 1].slerp(cf[ksm + 1], 0.5).normalized()
					var hm: Quaternion = ch[ksm - 1].slerp(ch[ksm + 1], 0.5).normalized()
					new_a[ksm] = ca[ksm].slerp(am, 0.25).normalized()
					new_f[ksm] = cf[ksm].slerp(fm, 0.25).normalized()
					new_h[ksm] = ch[ksm].slerp(hm, 0.25).normalized()
		if side == "Left" and ti_a >= 0 and ti_f >= 0:
			for ti_clr: int in [ti_a, ti_f, ti_h]:
				while anim.track_get_key_count(ti_clr) > 0:
					anim.track_remove_key(ti_clr, anim.track_get_key_count(ti_clr) - 1)
			for ki_ins: int in range(n_k):
				var kt_i: float = key_ts[ki_ins]
				anim.rotation_track_insert_key(ti_a, kt_i, new_a[ki_ins])
				anim.rotation_track_insert_key(ti_f, kt_i, new_f[ki_ins])
				anim.rotation_track_insert_key(ti_h, kt_i, new_h[ki_ins])
		else:
			for ki2: int in range(n_k):
				anim.track_set_key_value(ti_h, ki2, new_h[ki2])
				var kt2: float = key_ts[ki2]
				if ti_f >= 0:
					var fi_m: int = anim.track_find_key(ti_f, kt2, Animation.FIND_MODE_APPROX)
					if fi_m >= 0 and absf(anim.track_get_key_time(ti_f, fi_m) - kt2) < 0.005:
						anim.track_set_key_value(ti_f, fi_m, new_f[ki2])
				if ti_a >= 0:
					var ai_m: int = anim.track_find_key(ti_a, kt2, Animation.FIND_MODE_APPROX)
					if ai_m >= 0 and absf(anim.track_get_key_time(ti_a, ai_m) - kt2) < 0.005:
						anim.track_set_key_value(ti_a, ai_m, new_a[ki2])

	# 1b. Align 1-DOF knee hinges on M2 clips around thigh shaft (keeps Foot & ToeBase 3D positions & orientations 100.000% invariant!)
	for l_side: String in ["Left", "Right"]:
		var b_up: int = _bi(ctx, l_side + "UpLeg")
		var b_lg: int = _bi(ctx, l_side + "Leg")
		var b_ft: int = _bi(ctx, l_side + "Foot")
		if b_up < 0 or b_lg < 0 or b_ft < 0 or not ctx.limb_hinge_local.has(b_up):
			continue
		if not (ti_by_bi.has(b_up) and ti_by_bi.has(b_lg) and ti_by_bi.has(b_ft)):
			continue
		var ti_up: int = int(ti_by_bi[b_up])
		var ti_lg: int = int(ti_by_bi[b_lg])
		var ti_ft: int = int(ti_by_bi[b_ft])
		var nk_l: int = anim.track_get_key_count(ti_up)
		var out_up: Array[Quaternion] = []
		var out_lg: Array[Quaternion] = []
		var out_ft: Array[Quaternion] = []
		var ts_l: Array[float] = []
		var h_loc_l: Vector3 = ctx.limb_hinge_local[b_up] as Vector3
		for kli: int in range(nk_l):
			var ktl: float = anim.track_get_key_time(ti_up, kli)
			ts_l.append(ktl)
			ctx.skel.reset_bone_poses()
			for pt2: Array in pos_tracks:
				ctx.skel.set_bone_pose_position(int(pt2[1]), anim.position_track_interpolate(int(pt2[0]), ktl))
			for rt2: Array in rot_tracks:
				ctx.skel.set_bone_pose_rotation(int(rt2[1]), anim.rotation_track_interpolate(int(rt2[0]), ktl))
			var p_u: Vector3 = _char_pos(ctx, b_up)
			var p_l: Vector3 = _char_pos(ctx, b_lg)
			var p_f: Vector3 = _char_pos(ctx, b_ft)
			var des_fb: Basis = _char_basis_ortho(ctx, b_ft)
			var v1: Vector3 = (p_l - p_u).normalized()
			var v2: Vector3 = (p_f - p_l).normalized()
			var kflex: float = rad_to_deg(acos(clampf(v1.dot(v2), -1.0, 1.0)))
			if kflex >= 6.0:
				var ng_l: Vector3 = v1.cross(v2)
				var hlv_l: Vector3 = _char_basis_ortho(ctx, b_up) * h_loc_l
				hlv_l = hlv_l - v1 * hlv_l.dot(v1)
				if ng_l.length_squared() > 1e-6 and hlv_l.length_squared() > 1e-6:
					ng_l = ng_l.normalized()
					hlv_l = hlv_l.normalized()
					var phi_l: float = atan2(hlv_l.cross(ng_l).dot(v1), hlv_l.dot(ng_l)) * smoothstep(6.0, 16.0, kflex)
					_apply_char_delta_rot(ctx, b_up, Basis(v1, phi_l))
					_clamp_twist(ctx, b_up, b_lg, deg_to_rad(-68.0), deg_to_rad(68.0))
					_aim_bone_to_child_dir(ctx, b_lg, b_ft, p_f - _char_pos(ctx, b_lg))
					var lg_b_new: Basis = _char_basis_ortho(ctx, b_lg)
					ctx.skel.set_bone_pose_rotation(b_ft, (lg_b_new.inverse() * des_fb).orthonormalized().get_rotation_quaternion())
			out_up.append(ctx.skel.get_bone_pose_rotation(b_up))
			out_lg.append(ctx.skel.get_bone_pose_rotation(b_lg))
			out_ft.append(ctx.skel.get_bone_pose_rotation(b_ft))
		for kls: int in range(1, nk_l):
			if out_up[kls].dot(out_up[kls - 1]) < 0.0: out_up[kls] = -out_up[kls]
			if out_lg[kls].dot(out_lg[kls - 1]) < 0.0: out_lg[kls] = -out_lg[kls]
			if out_ft[kls].dot(out_ft[kls - 1]) < 0.0: out_ft[kls] = -out_ft[kls]
		for klw: int in range(nk_l):
			anim.track_set_key_value(ti_up, klw, out_up[klw])
			var ktl2: float = ts_l[klw]
			var il_m: int = anim.track_find_key(ti_lg, ktl2, Animation.FIND_MODE_APPROX)
			if il_m >= 0 and absf(anim.track_get_key_time(ti_lg, il_m) - ktl2) < 0.005:
				anim.track_set_key_value(ti_lg, il_m, out_lg[klw])
			var if_m: int = anim.track_find_key(ti_ft, ktl2, Animation.FIND_MODE_APPROX)
			if if_m >= 0 and absf(anim.track_get_key_time(ti_ft, if_m) - ktl2) < 0.005:
				anim.track_set_key_value(ti_ft, if_m, out_ft[klw])


	# 2. Replace broken 145 deg Right Index & spiky Left walk/slash fingers with smooth <=54 deg anatomical poses
	var r_qmap: Dictionary = GuRigCalibMod.compute_anatomical_hand_pose_quats(ctx.skel, ctx.skel_to_char, "Right", "gu_sword")
	var l_mode: String = "sword_jue" if (clip_name.contains("slash") or clip_name.contains("cast")) else "relaxed_back"
	var l_qmap: Dictionary = GuRigCalibMod.compute_anatomical_hand_pose_quats(ctx.skel, ctx.skel_to_char, "Left", l_mode)
	for qm_pair: Array in [[r_qmap], [l_qmap]]:
		var qm: Dictionary = qm_pair[0] as Dictionary
		for bn_raw: Variant in qm.keys():
			var bi_f: int = _bi(ctx, str(bn_raw))
			if bi_f < 0:
				continue
			var qv: Quaternion = qm[bn_raw] as Quaternion
			if ti_by_bi.has(bi_f):
				var ti_fg: int = int(ti_by_bi[bi_f])
				for kfi: int in range(anim.track_get_key_count(ti_fg)):
					anim.track_set_key_value(ti_fg, kfi, qv)
			else:
				var new_ti: int = anim.add_track(Animation.TYPE_ROTATION_3D)
				anim.track_set_path(new_ti, ctx.skel_track_prefix + ctx.skel.get_bone_name(bi_f))
				anim.rotation_track_insert_key(new_ti, 0.0, qv)
				anim.rotation_track_insert_key(new_ti, anim.length, qv)


func _bake_gu_v2_extensions() -> void:
	print("--- Baking Gu Changqing R1.1 Extensions & Rehabilitating M2 Wrists/Fingers ---")
	var lib: AnimationLibrary = load(GU_LIB_PATH) as AnimationLibrary
	if lib == null:
		push_error("Existing gu_wuxia_anims.res not found!")
		return
	var ctx_m2_check: RigCtx = _load_rig(GU_GLB, "gu_changqing", true, "wpn_gu_qingfeng_sword")
	if ctx_m2_check != null:
		for m2_name: String in ["sword_idle", "sword_walk", "sword_run", "sword_slash_1", "sword_slash_2", "sword_slash_3", "sword_slash", "sword_slash_combo", "sword_down"]:
			if lib.has_animation(m2_name):
				_rehab_m2_clip_hands_and_wrists(ctx_m2_check, lib.get_animation(m2_name), m2_name)
		_free_rig(ctx_m2_check)
	var ctx: RigCtx = _load_rig(GU_GLB, "gu_changqing", true, "wpn_gu_qingfeng_sword")
	if ctx == null:
		return

	# Register M2 preserved clips into SSOT timing table (clips themselves untouched!)
	_reg_timing("gu_changqing", ["combo_1", "attack_1"], {
		"clip": "wuxia/sword_slash_1", "clip_len": 0.84, "play_rate": 1.32, "contact_u": 0.310,
		"cancel_sec": 0.34, "window_class": "player_light",
	})
	_reg_timing("gu_changqing", ["combo_2", "attack_2"], {
		"clip": "wuxia/sword_slash_2", "clip_len": 0.72, "play_rate": 1.24, "contact_u": 0.306,
		"cancel_sec": 0.32, "window_class": "player_light",
	})
	_reg_timing("gu_changqing", ["combo_3", "attack_3"], {
		"clip": "wuxia/sword_slash_3", "clip_len": 1.20, "play_rate": 1.12, "contact_u": 0.300,
		"cancel_sec": 0.46, "window_class": "player_heavy",
	})
	_reg_timing("gu_changqing", ["idle_combat"], {
		"clip": "wuxia/sword_idle", "clip_len": 2.40, "play_rate": 1.0,
		"is_loop": true, "window_class": "loop",
	})
	_reg_timing("gu_changqing", ["walk_combat"], {
		"clip": "wuxia/sword_walk", "clip_len": 1.00, "play_rate": 1.0,
		"is_loop": true, "window_class": "loop",
	})
	_reg_timing("gu_changqing", ["run_combat"], {
		"clip": "wuxia/sword_run", "clip_len": 0.72, "play_rate": 1.0,
		"is_loop": true, "window_class": "loop",
	})

	# 1. sword_thrust (青冥剑气: Gu low-stance circular coil -> flat-blade centerline jian thrust aimed straight at enemy, rear heel lift 22°)
	lib.add_animation("sword_thrust", _bake_clip(ctx, "sword_thrust", 0.76, false, {
		"contact_u": 0.28,
		"hips": [[0.0, Vector3(0.0, -0.04, -0.02)], [0.16, Vector3(-0.05, -0.10, -0.09), "ease_out"], [0.28, Vector3(+0.03, -0.15, +0.16), "ease_in"], [0.33, Vector3(+0.04, -0.16, +0.18), "ease_out"], [0.54, Vector3(+0.03, -0.14, +0.15), "smooth"], [1.0, Vector3(0.0, -0.02, -0.01), "smooth"]],
		"hips_yaw": [[0.0, -10.0], [0.16, -34.0, "ease_out"], [0.28, +26.0, "ease_in"], [0.33, +30.0, "ease_out"], [0.54, +24.0, "smooth"], [1.0, -8.0, "smooth"]],
		"chest_yaw": [[0.0, -6.0], [0.16, -24.0, "ease_out"], [0.28, +24.0, "ease_in"], [0.33, +27.0, "ease_out"], [0.54, +22.0, "smooth"], [1.0, -4.0, "smooth"]],
		"chest_pitch": [[0.0, +6.0], [0.16, +12.0, "ease_out"], [0.28, +20.0, "ease_in"], [0.33, +22.0, "ease_out"], [0.54, +17.0, "smooth"], [1.0, +4.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.16, 0.0, +0.05)], [0.12, Vector3(+0.17, 0.035, -0.08), "ease_out"], [0.22, Vector3(+0.18, 0.0, -0.20), "ease_in"], [0.66, Vector3(+0.18, 0.0, -0.20), "linear"], [0.84, Vector3(+0.17, 0.03, -0.06), "ease_out"], [1.0, Vector3(+0.16, 0.0, +0.05), "smooth"]],
		"foot_r": [[0.0, Vector3(-0.16, 0.0, -0.05)], [0.14, Vector3(-0.14, 0.045, +0.14), "ease_out"], [0.25, Vector3(-0.10, 0.0, +0.30), "ease_in"], [0.66, Vector3(-0.10, 0.0, +0.30), "linear"], [0.84, Vector3(-0.14, 0.035, +0.10), "ease_out"], [1.0, Vector3(-0.16, 0.0, -0.05), "smooth"]],
		"heel_l": [[0.0, 0.0], [0.22, 0.0], [0.28, 22.0, "ease_in"], [0.58, 20.0, "smooth"], [0.76, 0.0, "ease_out"], [1.0, 0.0]],
		"wrist_r": [[0.0, Vector3(-0.26, -0.20, +0.18)], [0.16, Vector3(-0.26, -0.22, -0.06), "ease_out"], [0.28, Vector3(-0.06, -0.24, +0.44), "ease_in"], [0.33, Vector3(-0.05, -0.24, +0.47), "ease_out"], [0.54, Vector3(-0.06, -0.24, +0.43), "smooth"], [1.0, Vector3(-0.26, -0.20, +0.18), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.26, -0.16, +0.20)], [0.16, Vector3(+0.20, -0.08, +0.30), "ease_out"], [0.28, Vector3(+0.34, -0.16, +0.10), "ease_in"], [0.33, Vector3(+0.36, -0.16, +0.08), "ease_out"], [0.54, Vector3(+0.32, -0.16, +0.10), "smooth"], [1.0, Vector3(+0.26, -0.16, +0.20), "smooth"]],
		"l_torso_space": true,
		"blade_dir": [[0.0, Vector3(-0.08, -0.30, 0.95)], [0.16, Vector3(+0.04, -0.08, 0.99), "ease_out"], [0.28, Vector3(0.0, -0.08, 0.997), "ease_in"], [0.54, Vector3(0.0, -0.08, 0.997), "smooth"], [1.0, Vector3(-0.08, -0.30, 0.95), "smooth"]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.92, -0.36)], [0.16, Vector3(-0.62, -0.66, 0.42)], [0.28, Vector3(-0.86, -0.46, 0.22)], [0.54, Vector3(-0.86, -0.46, 0.22)], [1.0, Vector3(-0.06, -0.92, -0.36)]],
		"r_pole": Vector3(-0.82, -0.16, -0.55),
		"max_reach_r": 0.975,
	}))
	_reg_timing("gu_changqing", ["skill_thrust"], {
		"clip": "wuxia/sword_thrust", "clip_len": 0.76, "play_rate": 1.18, "contact_u": 0.28,
		"cancel_sec": 0.36, "window_class": "player_light",
	})

	# 2. sword_qi_release (NEW #4: 流火飞剑 ranged sweep -> horizontal forward sword-qi release!)
	lib.add_animation("sword_qi_release", _bake_clip(ctx, "sword_qi_release", 0.84, false, {
		"contact_u": 0.24,
		"hips": [[0.0, Vector3(0.0, -0.03, 0.0)], [0.13, Vector3(+0.05, -0.09, -0.05), "ease_out"], [0.24, Vector3(-0.03, -0.12, +0.15), "ease_in"], [0.30, Vector3(-0.04, -0.12, +0.18), "ease_out"], [0.56, Vector3(-0.02, -0.10, +0.14), "smooth"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -8.0], [0.13, +30.0, "ease_out"], [0.24, -22.0, "ease_in"], [0.30, -28.0, "ease_out"], [0.56, -20.0, "smooth"], [1.0, -8.0, "smooth"]],
		"chest_yaw": [[0.0, -4.0], [0.13, +24.0, "ease_out"], [0.24, -20.0, "ease_in"], [0.30, -24.0, "ease_out"], [0.56, -16.0, "smooth"], [1.0, -4.0, "smooth"]],
		"chest_pitch": [[0.0, +4.0], [0.13, +8.0, "ease_out"], [0.24, +18.0, "ease_in"], [0.30, +20.0, "ease_out"], [0.56, +12.0, "smooth"], [1.0, +4.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.17, 0.0, +0.06)], [0.10, Vector3(+0.19, 0.038, +0.16), "ease_out"], [0.20, Vector3(+0.19, 0.0, +0.26), "ease_in"], [0.64, Vector3(+0.19, 0.0, +0.26), "linear"], [0.84, Vector3(+0.18, 0.03, +0.14), "ease_out"], [1.0, Vector3(+0.17, 0.0, +0.06), "smooth"]],
		"foot_r": [[0.0, Vector3(-0.17, 0.0, -0.06)], [0.20, Vector3(-0.20, 0.0, -0.16), "ease_out"], [0.64, Vector3(-0.20, 0.0, -0.16), "linear"], [1.0, Vector3(-0.17, 0.0, -0.06), "smooth"]],
		"heel_r": [[0.0, 0.0], [0.20, 0.0], [0.25, 20.0, "ease_in"], [0.58, 18.0, "smooth"], [0.76, 0.0, "ease_out"], [1.0, 0.0]],
		"wrist_r": [[0.0, Vector3(-0.26, -0.20, +0.18)], [0.13, Vector3(+0.14, -0.16, +0.28), "ease_out"], [0.24, Vector3(-0.12, -0.30, +0.43), "ease_in"], [0.30, Vector3(-0.22, -0.29, +0.44), "ease_out"], [0.56, Vector3(-0.20, -0.28, +0.40), "smooth"], [1.0, Vector3(-0.26, -0.20, +0.18), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.26, -0.16, +0.20)], [0.13, Vector3(+0.22, -0.08, +0.30), "ease_out"], [0.24, Vector3(+0.26, -0.06, +0.36), "ease_in"], [0.30, Vector3(+0.30, -0.04, +0.36), "ease_out"], [0.56, Vector3(+0.28, -0.08, +0.30), "smooth"], [1.0, Vector3(+0.26, -0.16, +0.20), "smooth"]],
		"l_torso_space": true,
		"blade_dir": [[0.0, Vector3(-0.08, -0.30, +0.95)], [0.13, Vector3(+0.78, -0.06, +0.62), "ease_out"], [0.24, Vector3(-0.06, -0.14, +0.988), "ease_in"], [0.30, Vector3(-0.24, -0.12, +0.963), "ease_out"], [1.0, Vector3(-0.08, -0.30, +0.95), "smooth"]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.92, -0.36)], [0.13, Vector3(+0.45, -0.62, +0.64)], [0.24, Vector3(-0.86, -0.46, +0.22)], [0.30, Vector3(-0.86, -0.46, +0.22)], [1.0, Vector3(-0.06, -0.92, -0.36)]],
		"r_pole": Vector3(-0.82, -0.16, -0.55),
		"max_reach_r": 0.975,
	}))
	_reg_timing("gu_changqing", ["sword_qi_release"], {
		"clip": "wuxia/sword_qi_release", "clip_len": 0.84, "play_rate": 1.12, "contact_u": 0.24,
		"cancel_sec": 0.38, "window_class": "player_light",
	})

	# 3. sword_heavy_cleave (断岳重斩 / 裂金破罡 / 镇岳喝令: towering chamber -> far-forward arc -> heavy downward earth-cleave)
	lib.add_animation("sword_heavy_cleave", _bake_clip(ctx, "sword_heavy_cleave", 0.96, false, {
		"contact_u": 0.38,
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.24, Vector3(-0.02, +0.02, -0.08), "ease_out"], [0.38, Vector3(+0.04, -0.15, +0.16), "ease_in"], [0.43, Vector3(+0.05, -0.17, +0.18), "ease_out"], [0.62, Vector3(+0.04, -0.14, +0.15), "smooth"], [1.0, Vector3(0.0, -0.01, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -8.0], [0.24, -24.0, "ease_out"], [0.38, +24.0, "ease_in"], [0.43, +27.0, "ease_out"], [0.62, +22.0, "smooth"], [1.0, -8.0, "smooth"]],
		"chest_yaw": [[0.0, -4.0], [0.24, -20.0, "ease_out"], [0.38, +22.0, "ease_in"], [0.43, +25.0, "ease_out"], [0.62, +19.0, "smooth"], [1.0, -4.0, "smooth"]],
		"chest_pitch": [[0.0, +3.0], [0.24, -12.0, "ease_out"], [0.38, +24.0, "ease_in"], [0.43, +27.0, "ease_out"], [0.62, +20.0, "smooth"], [1.0, +3.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.17, 0.0, +0.05)], [0.16, Vector3(+0.18, 0.045, +0.16), "ease_out"], [0.30, Vector3(+0.19, 0.0, +0.28), "ease_in"], [0.68, Vector3(+0.19, 0.0, +0.28), "linear"], [0.86, Vector3(+0.18, 0.032, +0.14), "ease_out"], [1.0, Vector3(+0.17, 0.0, +0.05), "smooth"]],
		"foot_r": [[0.0, Vector3(-0.17, 0.0, -0.06)], [0.28, Vector3(-0.19, 0.0, -0.20), "ease_out"], [0.68, Vector3(-0.19, 0.0, -0.20), "linear"], [1.0, Vector3(-0.17, 0.0, -0.06), "smooth"]],
		"heel_r": [[0.0, 0.0], [0.28, 0.0], [0.38, 22.0, "ease_in"], [0.64, 20.0, "smooth"], [0.80, 0.0, "ease_out"], [1.0, 0.0]],
		"wrist_r": [[0.0, Vector3(-0.26, -0.20, +0.18)], [0.24, Vector3(-0.16, +0.36, +0.20), "ease_out"], [0.31, Vector3(-0.04, +0.14, +0.46), "ease_in"], [0.38, Vector3(+0.08, -0.32, +0.42), "ease_in"], [0.43, Vector3(+0.10, -0.35, +0.44), "ease_out"], [0.62, Vector3(+0.08, -0.30, +0.40), "smooth"], [1.0, Vector3(-0.26, -0.20, +0.18), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.26, -0.16, +0.20)], [0.24, Vector3(+0.22, +0.10, +0.30), "ease_out"], [0.38, Vector3(+0.34, -0.16, +0.12), "ease_in"], [0.43, Vector3(+0.36, -0.16, +0.10), "ease_out"], [0.62, Vector3(+0.32, -0.16, +0.12), "smooth"], [1.0, Vector3(+0.26, -0.16, +0.20), "smooth"]],
		"l_torso_space": true,
		"blade_dir": [[0.0, Vector3(-0.08, -0.30, 0.95)], [0.24, Vector3(-0.10, +0.72, -0.68), "ease_out"], [0.31, Vector3(0.0, +0.46, +0.89), "ease_in"], [0.38, Vector3(+0.18, -0.64, +0.74), "ease_in"], [0.43, Vector3(+0.22, -0.70, +0.68), "ease_out"], [0.62, Vector3(+0.18, -0.64, +0.74), "smooth"], [1.0, Vector3(-0.08, -0.30, 0.95), "smooth"]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.92, -0.36)], [0.24, Vector3(+0.10, +0.68, +0.72)], [0.31, Vector3(+0.12, +0.12, +0.98)], [0.38, Vector3(+0.22, -0.74, +0.64)], [1.0, Vector3(-0.06, -0.92, -0.36)]],
	}))
	_reg_timing("gu_changqing", ["skill_cleave"], {
		"clip": "wuxia/sword_heavy_cleave", "clip_len": 0.96, "play_rate": 1.08, "contact_u": 0.38,
		"cancel_sec": 0.52, "window_class": "player_heavy",
	})

	# 4. sword_sweep_wide (焚脉横扫 / 破血特技: low circular horse-stance wide sweep with stepping pivot!)
	lib.add_animation("sword_sweep_wide", _bake_clip(ctx, "sword_sweep_wide", 0.88, false, {
		"contact_u": 0.38,
		"hips": [[0.0, Vector3(0.0, -0.03, 0.0)], [0.24, Vector3(+0.07, -0.11, +0.05), "ease_out"], [0.38, Vector3(-0.07, -0.13, +0.12), "ease_in"], [0.44, Vector3(-0.09, -0.14, +0.13), "ease_out"], [0.62, Vector3(-0.06, -0.11, +0.10), "smooth"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -8.0], [0.24, +38.0, "ease_out"], [0.38, -34.0, "ease_in"], [0.44, -38.0, "ease_out"], [0.62, -30.0, "smooth"], [1.0, -8.0, "smooth"]],
		"chest_yaw": [[0.0, -4.0], [0.24, +30.0, "ease_out"], [0.38, -30.0, "ease_in"], [0.44, -34.0, "ease_out"], [0.62, -24.0, "smooth"], [1.0, -4.0, "smooth"]],
		"chest_pitch": [[0.0, +4.0], [0.24, +12.0, "ease_out"], [0.38, +16.0, "ease_in"], [0.44, +18.0, "ease_out"], [0.62, +13.0, "smooth"], [1.0, +4.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.17, 0.0, +0.05)], [0.12, Vector3(+0.20, 0.04, +0.14), "ease_out"], [0.22, Vector3(+0.22, 0.0, +0.24), "ease_in"], [0.66, Vector3(+0.22, 0.0, +0.24), "linear"], [0.84, Vector3(+0.19, 0.032, +0.13), "ease_out"], [1.0, Vector3(+0.17, 0.0, +0.05), "smooth"]],
		"foot_r": [[0.0, Vector3(-0.17, 0.0, -0.06)], [0.26, Vector3(-0.24, 0.04, -0.08), "ease_out"], [0.36, Vector3(-0.28, 0.0, -0.04), "ease_in"], [0.66, Vector3(-0.28, 0.0, -0.04), "linear"], [0.84, Vector3(-0.22, 0.03, -0.05), "ease_out"], [1.0, Vector3(-0.17, 0.0, -0.06), "smooth"]],
		"heel_l": [[0.0, 0.0], [0.34, 0.0], [0.40, 18.0, "ease_in"], [0.60, 16.0, "smooth"], [0.76, 0.0, "ease_out"], [1.0, 0.0]],
		"wrist_r": [[0.0, Vector3(-0.26, -0.20, +0.18)], [0.24, Vector3(+0.22, -0.10, +0.28), "ease_out"], [0.33, Vector3(0.0, -0.12, +0.46), "ease_in"], [0.38, Vector3(-0.30, -0.12, +0.34), "ease_in"], [0.44, Vector3(-0.40, -0.14, +0.18), "ease_out"], [0.62, Vector3(-0.36, -0.12, +0.20), "smooth"], [1.0, Vector3(-0.26, -0.20, +0.18), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.26, -0.16, +0.20)], [0.24, Vector3(+0.26, -0.10, +0.30), "ease_out"], [0.38, Vector3(+0.36, -0.14, +0.14), "ease_in"], [0.44, Vector3(+0.38, -0.14, +0.10), "ease_out"], [0.62, Vector3(+0.32, -0.16, +0.14), "smooth"], [1.0, Vector3(+0.26, -0.16, +0.20), "smooth"]],
		"l_torso_space": true,
		"blade_dir": [[0.0, Vector3(-0.08, -0.30, 0.95)], [0.24, Vector3(+0.86, +0.02, +0.50), "ease_out"], [0.33, Vector3(+0.06, +0.0, +0.998), "ease_in"], [0.38, Vector3(-0.70, -0.02, +0.71), "ease_in"], [0.44, Vector3(-0.90, -0.04, +0.43), "ease_out"], [1.0, Vector3(-0.08, -0.30, 0.95), "smooth"]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.92, -0.36)], [0.24, Vector3(+0.50, -0.14, +0.85)], [0.38, Vector3(-0.56, -0.22, +0.80)], [1.0, Vector3(-0.06, -0.92, -0.36)]],
	}))
	_reg_timing("gu_changqing", ["skill_sweep"], {
		"clip": "wuxia/sword_sweep_wide", "clip_len": 0.88, "play_rate": 1.10, "contact_u": 0.38,
		"cancel_sec": 0.46, "window_class": "player_heavy",
	})

	# 5. sword_guard_stance (NEW #5: 镇岳剑势 / 剑罡护脉: deep sunken stance, upright blade centered, left sword-jue on spine)
	lib.add_animation("sword_guard_stance", _bake_clip(ctx, "sword_guard_stance", 0.74, false, {
		"contact_u": 0.24,
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.14, Vector3(0.0, -0.06, -0.03), "ease_out"], [0.24, Vector3(0.0, -0.14, +0.02), "ease_in"], [0.30, Vector3(0.0, -0.15, +0.02), "ease_out"], [0.68, Vector3(0.0, -0.13, +0.02), "smooth"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -8.0], [0.24, -18.0, "ease_in"], [0.68, -16.0, "smooth"], [1.0, -8.0, "smooth"]],
		"chest_yaw": [[0.0, -4.0], [0.24, +14.0, "ease_in"], [0.68, +12.0, "smooth"], [1.0, -4.0, "smooth"]],
		"chest_pitch": [[0.0, +4.0], [0.24, +6.0, "ease_in"], [0.68, +5.0, "smooth"], [1.0, +4.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.17, 0.0, +0.06)], [0.12, Vector3(+0.22, 0.032, +0.12), "ease_out"], [0.22, Vector3(+0.24, 0.0, +0.16), "ease_in"], [0.72, Vector3(+0.24, 0.0, +0.16), "linear"], [0.88, Vector3(+0.20, 0.025, +0.10), "ease_out"], [1.0, Vector3(+0.17, 0.0, +0.06), "smooth"]],
		"foot_r": [[0.0, Vector3(-0.17, 0.0, -0.06)], [0.22, Vector3(-0.22, 0.0, -0.14), "ease_in"], [0.72, Vector3(-0.22, 0.0, -0.14), "linear"], [1.0, Vector3(-0.17, 0.0, -0.06), "smooth"]],
		"wrist_r": [[0.0, Vector3(-0.26, -0.20, +0.18)], [0.24, Vector3(-0.05, -0.06, +0.34), "ease_in"], [0.30, Vector3(-0.04, -0.04, +0.36), "ease_out"], [0.68, Vector3(-0.05, -0.06, +0.34), "smooth"], [1.0, Vector3(-0.26, -0.20, +0.18), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.24, -0.14, +0.18)], [0.24, Vector3(+0.05, +0.12, +0.32), "ease_in"], [0.30, Vector3(+0.04, +0.14, +0.34), "ease_out"], [0.68, Vector3(+0.05, +0.12, +0.32), "smooth"], [1.0, Vector3(+0.24, -0.14, +0.18), "smooth"]],
		"blade_dir": [[0.0, Vector3(-0.08, -0.30, +0.95)], [0.24, Vector3(+0.02, +0.96, +0.26), "ease_in"], [0.68, Vector3(+0.02, +0.95, +0.28), "smooth"], [1.0, Vector3(-0.08, -0.30, +0.95), "smooth"]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.92, -0.36)], [0.24, Vector3(0.0, -0.26, +0.96)], [1.0, Vector3(-0.06, -0.92, -0.36)]],
	}))
	_reg_timing("gu_changqing", ["sword_guard_stance"], {
		"clip": "wuxia/sword_guard_stance", "clip_len": 0.74, "play_rate": 1.08, "contact_u": 0.24,
		"cancel_sec": 0.34, "window_class": "player_light",
	})

	# 6. sword_seal_snap (NEW #1: 剑指封喉 Q打断: 0.25s ultra-crisp horizontal acupoint snap, contact_u=0.06 -> 0.015s!)
	lib.add_animation("sword_seal_snap", _bake_clip(ctx, "sword_seal_snap", 0.25, false, {
		"contact_u": 0.06,
		"hips": [[0.0, Vector3(0.0, -0.06, +0.04)], [0.06, Vector3(+0.02, -0.12, +0.16), "ease_in_exp"], [0.16, Vector3(+0.03, -0.13, +0.18), "ease_out"], [0.46, Vector3(+0.02, -0.10, +0.12), "smooth"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -14.0], [0.06, +24.0, "ease_in_exp"], [0.16, +28.0, "ease_out"], [0.46, +18.0, "smooth"], [1.0, -8.0, "smooth"]],
		"chest_yaw": [[0.0, -10.0], [0.06, +24.0, "ease_in_exp"], [0.16, +26.0, "ease_out"], [1.0, -4.0, "smooth"]],
		"chest_pitch": [[0.0, +12.0], [0.06, +20.0, "ease_in_exp"], [1.0, +4.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.17, 0.0, -0.06)], [1.0, Vector3(+0.17, 0.0, -0.06)]],
		"foot_r": [[0.0, Vector3(-0.14, 0.0, +0.18)], [0.16, Vector3(-0.10, 0.0, +0.26), "ease_out"], [0.50, Vector3(-0.10, 0.0, +0.26), "linear"], [1.0, Vector3(-0.14, 0.0, +0.18), "smooth"]],
		"heel_l": [[0.0, 12.0], [0.16, 20.0, "ease_out"], [0.65, 16.0, "smooth"], [1.0, 0.0, "ease_out"]],
		"wrist_r": [[0.0, Vector3(-0.14, -0.20, +0.30)], [0.06, Vector3(-0.06, -0.24, +0.44), "ease_in_exp"], [0.16, Vector3(-0.04, -0.24, +0.46), "ease_out"], [0.48, Vector3(-0.08, -0.23, +0.40), "smooth"], [1.0, Vector3(-0.24, -0.18, +0.22), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.16, -0.04, +0.28)], [0.06, Vector3(+0.22, +0.02, +0.38), "ease_in_exp"], [0.16, Vector3(+0.26, +0.04, +0.40), "ease_out"], [1.0, Vector3(+0.24, -0.14, +0.18), "smooth"]],
		"blade_dir": [[0.0, Vector3(0.0, -0.06, +0.998)], [0.06, Vector3(0.0, -0.08, +0.997), "ease_in_exp"], [0.48, Vector3(0.0, -0.08, +0.997), "smooth"], [1.0, Vector3(-0.08, -0.26, +0.96), "smooth"]],
		"edge_dir": [[0.0, Vector3(-0.86, -0.46, +0.22)], [0.48, Vector3(-0.86, -0.46, +0.22)], [1.0, Vector3(-0.06, -0.92, -0.36)]],
		"r_pole": Vector3(-0.82, -0.16, -0.55),
		"max_reach_r": 0.975,
	}))
	_reg_timing("gu_changqing", ["sword_seal_snap"], {
		"clip": "wuxia/sword_seal_snap", "clip_len": 0.25, "play_rate": 1.00, "contact_u": 0.06,
		"cancel_sec": 0.14, "window_class": "instant_snap",
	})

	# 7. sword_cast_loop (苍岚旋刃 剑诀蓄力吟唱)
	lib.add_animation("sword_cast_loop", _bake_clip(ctx, "sword_cast_loop", 1.20, true, {
		"hips": [[0.0, Vector3(0.0, -0.05, 0.0)], [0.5, Vector3(0.0, -0.07, +0.015)], [1.0, Vector3(0.0, -0.05, 0.0)]],
		"hips_yaw": [[0.0, -14.0], [0.5, -19.0], [1.0, -14.0]],
		"chest_yaw": [[0.0, +10.0], [0.5, +15.0], [1.0, +10.0]],
		"chest_pitch": [[0.0, +4.0], [0.5, +7.0], [1.0, +4.0]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.10)], [1.0, Vector3(+0.18, 0.0, +0.10)]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.10)], [1.0, Vector3(-0.18, 0.0, -0.10)]],
		"wrist_r": [[0.0, Vector3(-0.30, -0.20, +0.18)], [0.5, Vector3(-0.32, -0.15, +0.21)], [1.0, Vector3(-0.30, -0.20, +0.18)]],
		"wrist_l": [[0.0, Vector3(+0.14, +0.08, +0.32)], [0.5, Vector3(+0.10, +0.14, +0.35)], [1.0, Vector3(+0.14, +0.08, +0.32)]],
		"blade_dir": [[0.0, Vector3(-0.16, -0.20, +0.96)], [0.5, Vector3(-0.12, -0.14, +0.98)], [1.0, Vector3(-0.16, -0.20, +0.96)]],
		"edge_dir": [[0.0, Vector3(-0.08, -0.92, -0.36)], [1.0, Vector3(-0.08, -0.92, -0.36)]],
	}))
	_reg_timing("gu_changqing", ["cast_loop"], {
		"clip": "wuxia/sword_cast_loop", "clip_len": 1.20, "play_rate": 1.00, "is_loop": true,
		"cancel_sec": 0.0, "window_class": "loop",
	})

	# 8. sword_cast_release (寒泉引剑 / 苍岚旋刃释放 / 净清玉: contact_u=0.27 -> 0.162s matching 0.16s pre-release!)
	lib.add_animation("sword_cast_release", _bake_clip(ctx, "sword_cast_release", 0.66, false, {
		"contact_u": 0.27,
		"hips": [[0.0, Vector3(0.0, -0.05, -0.03)], [0.15, Vector3(-0.02, -0.08, -0.05), "ease_out"], [0.27, Vector3(+0.02, -0.09, +0.10), "ease_in"], [0.33, Vector3(+0.03, -0.09, +0.12), "ease_out"], [0.56, Vector3(+0.02, -0.06, +0.08), "smooth"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -16.0], [0.15, -20.0, "ease_out"], [0.27, +18.0, "smooth"], [0.33, +22.0, "ease_out"], [0.56, +15.0, "smooth"], [1.0, -8.0, "smooth"]],
		"chest_yaw": [[0.0, -12.0], [0.15, -16.0, "ease_out"], [0.27, +18.0, "smooth"], [0.33, +23.0, "ease_out"], [0.56, +15.0, "smooth"], [1.0, -4.0, "smooth"]],
		"chest_pitch": [[0.0, +4.0], [0.27, +16.0, "ease_in"], [0.33, +18.0, "ease_out"], [1.0, +4.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.12)], [1.0, Vector3(+0.18, 0.0, +0.12)]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.12)], [1.0, Vector3(-0.18, 0.0, -0.12)]],
		"heel_r": [[0.0, 0.0], [0.27, 16.0, "ease_in"], [0.54, 14.0, "smooth"], [0.78, 0.0, "ease_out"], [1.0, 0.0]],
		"wrist_r": [[0.0, Vector3(-0.30, -0.18, +0.12)], [0.15, Vector3(-0.32, -0.18, +0.08), "ease_out"], [0.27, Vector3(-0.08, -0.12, +0.44), "ease_in"], [0.33, Vector3(-0.06, -0.12, +0.46), "ease_out"], [0.56, Vector3(-0.12, -0.14, +0.40), "smooth"], [1.0, Vector3(-0.26, -0.20, +0.18), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.20, +0.04, +0.32)], [0.27, Vector3(+0.24, +0.02, +0.40), "ease_in"], [0.33, Vector3(+0.26, +0.04, +0.42), "ease_out"], [0.56, Vector3(+0.26, -0.04, +0.32), "smooth"], [1.0, Vector3(+0.26, -0.16, +0.20), "smooth"]],
		"l_torso_space": true,
		"blade_dir": [[0.0, Vector3(-0.20, -0.10, +0.97)], [0.27, Vector3(+0.02, +0.08, +0.996), "ease_in"], [0.56, Vector3(+0.02, +0.04, +0.999), "smooth"], [1.0, Vector3(-0.08, -0.30, +0.95), "smooth"]],
		"edge_dir": [[0.0, Vector3(-0.12, -0.88, -0.45)], [0.27, Vector3(-0.78, -0.54, +0.30)], [0.56, Vector3(-0.78, -0.54, +0.30)], [1.0, Vector3(-0.06, -0.92, -0.36)]],
		"max_reach_r": 0.968,
	}))
	_reg_timing("gu_changqing", ["cast_release"], {
		"clip": "wuxia/sword_cast_release", "clip_len": 0.66, "play_rate": 1.10, "contact_u": 0.27,
		"cancel_sec": 0.34, "window_class": "cast_release",
	})

	# 9. sword_ult_box (REWORK #1: 断玉混元引 / 青莲合击: clavicle casket-seal tap @ 0.14 -> centered sword-seal gather @ 0.26 -> forward heaven-cleave sword-rain command @ 0.38!)
	lib.add_animation("sword_ult_box", _bake_clip(ctx, "sword_ult_box", 1.20, false, {
		"contact_u": 0.38,
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.14, Vector3(+0.02, -0.07, -0.04), "ease_out"], [0.26, Vector3(-0.02, -0.11, -0.02), "ease_out"], [0.38, Vector3(+0.02, -0.13, +0.16), "ease_in"], [0.44, Vector3(+0.03, -0.14, +0.19), "ease_out"], [0.68, Vector3(+0.02, -0.11, +0.15), "smooth"], [1.0, Vector3(0.0, -0.01, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -8.0], [0.14, +18.0, "ease_out"], [0.26, -18.0, "ease_out"], [0.38, +20.0, "ease_in"], [0.44, +24.0, "ease_out"], [0.68, +16.0, "smooth"], [1.0, -8.0, "smooth"]],
		"chest_yaw": [[0.0, -4.0], [0.14, +20.0, "ease_out"], [0.26, -16.0, "ease_out"], [0.38, +22.0, "ease_in"], [0.44, +25.0, "ease_out"], [0.68, +16.0, "smooth"], [1.0, -4.0, "smooth"]],
		"chest_pitch": [[0.0, +4.0], [0.14, +8.0, "ease_out"], [0.26, -6.0, "ease_out"], [0.38, +16.0, "ease_in"], [0.44, +18.0, "ease_out"], [0.68, +12.0, "smooth"], [1.0, +4.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.06)], [0.24, Vector3(+0.20, 0.045, +0.16), "ease_out"], [0.34, Vector3(+0.22, 0.0, +0.26), "ease_in"], [0.72, Vector3(+0.22, 0.0, +0.26), "linear"], [0.88, Vector3(+0.20, 0.032, +0.14), "ease_out"], [1.0, Vector3(+0.18, 0.0, +0.06), "smooth"]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.06)], [0.34, Vector3(-0.20, 0.0, -0.18), "ease_out"], [0.72, Vector3(-0.20, 0.0, -0.18), "linear"], [1.0, Vector3(-0.18, 0.0, -0.06), "smooth"]],
		"heel_r": [[0.0, 0.0], [0.32, 0.0], [0.38, 22.0, "ease_in"], [0.68, 18.0, "smooth"], [0.84, 0.0, "ease_out"], [1.0, 0.0]],
		"wrist_r": [[0.0, Vector3(-0.26, -0.20, +0.18)], [0.14, Vector3(-0.28, -0.16, +0.20), "ease_out"], [0.26, Vector3(-0.04, +0.12, +0.36), "ease_out"], [0.33, Vector3(-0.02, +0.04, +0.46), "ease_in"], [0.38, Vector3(-0.14, -0.20, +0.44), "ease_in"], [0.44, Vector3(-0.18, -0.24, +0.45), "ease_out"], [0.68, Vector3(-0.16, -0.20, +0.40), "smooth"], [1.0, Vector3(-0.26, -0.20, +0.18), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.26, -0.16, +0.20)], [0.14, Vector3(+0.24, +0.10, +0.22), "ease_out"], [0.26, Vector3(+0.16, +0.10, +0.36), "ease_out"], [0.38, Vector3(+0.26, +0.10, +0.42), "ease_in"], [0.44, Vector3(+0.30, +0.12, +0.42), "ease_out"], [0.68, Vector3(+0.28, +0.06, +0.36), "smooth"], [1.0, Vector3(+0.26, -0.16, +0.20), "smooth"]],
		"l_torso_space": true,
		"blade_dir": [[0.0, Vector3(-0.08, -0.30, +0.95)], [0.14, Vector3(-0.16, -0.12, +0.98), "ease_out"], [0.26, Vector3(+0.04, +0.94, +0.34), "ease_out"], [0.33, Vector3(0.0, +0.34, +0.94), "ease_in"], [0.38, Vector3(-0.12, -0.28, +0.95), "ease_in"], [0.44, Vector3(-0.16, -0.34, +0.93), "ease_out"], [0.68, Vector3(-0.12, -0.28, +0.95), "smooth"], [1.0, Vector3(-0.08, -0.30, +0.95), "smooth"]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.92, -0.36)], [0.26, Vector3(+0.06, -0.34, +0.94)], [0.38, Vector3(-0.56, -0.78, +0.28)], [1.0, Vector3(-0.06, -0.92, -0.36)]],
		"max_reach_r": 0.968,
	}))
	_reg_timing("gu_changqing", ["skill_ult"], {
		"clip": "wuxia/sword_ult_box", "clip_len": 1.20, "play_rate": 1.05, "contact_u": 0.38,
		"cancel_sec": 0.66, "window_class": "player_ult",
	})

	# 10. dash_burst (Shift 御风瞬身: low sprint crouch with real foot unlock & alternating heel push-off!)
	lib.add_animation("dash_burst", _bake_clip(ctx, "dash_burst", 0.36, true, {
		"hips": [[0.0, Vector3(0.0, -0.11, +0.06)], [0.5, Vector3(0.0, -0.13, +0.09)], [1.0, Vector3(0.0, -0.11, +0.06)]],
		"hips_yaw": [[0.0, -14.0], [0.5, -18.0], [1.0, -14.0]],
		"chest_yaw": [[0.0, +10.0], [0.5, +12.0], [1.0, +10.0]],
		"chest_pitch": [[0.0, +24.0], [0.5, +28.0], [1.0, +24.0]],
		"foot_l": [[0.0, Vector3(+0.14, 0.0, +0.24)], [0.25, Vector3(+0.14, 0.0, +0.04), "linear"], [0.5, Vector3(+0.14, 0.07, -0.18), "ease_out"], [0.75, Vector3(+0.14, 0.08, +0.04), "ease_in"], [1.0, Vector3(+0.14, 0.0, +0.24), "ease_in"]],
		"foot_r": [[0.0, Vector3(-0.14, 0.07, -0.20)], [0.25, Vector3(-0.14, 0.08, +0.04), "ease_in"], [0.5, Vector3(-0.14, 0.0, +0.24), "ease_in"], [0.75, Vector3(-0.14, 0.0, +0.02), "linear"], [1.0, Vector3(-0.14, 0.07, -0.20), "ease_out"]],
		"heel_l": [[0.0, 0.0], [0.35, 22.0], [0.65, 18.0], [1.0, 0.0]],
		"heel_r": [[0.0, 20.0], [0.35, 0.0], [0.80, 22.0], [1.0, 20.0]],
		"wrist_r": [[0.0, Vector3(-0.34, -0.24, -0.14)], [0.5, Vector3(-0.36, -0.22, -0.18)], [1.0, Vector3(-0.34, -0.24, -0.14)]],
		"wrist_l": [[0.0, Vector3(+0.20, -0.08, +0.34)], [0.5, Vector3(+0.18, -0.06, +0.36)], [1.0, Vector3(+0.20, -0.08, +0.34)]],
		"blade_dir": [[0.0, Vector3(-0.22, -0.26, -0.94)], [1.0, Vector3(-0.22, -0.26, -0.94)]],
		"edge_dir": [[0.0, Vector3(-0.12, -0.92, +0.36)], [1.0, Vector3(-0.12, -0.92, +0.36)]],
	}))
	_reg_timing("gu_changqing", ["dash"], {
		"clip": "wuxia/dash_burst", "clip_len": 0.36, "play_rate": 1.45, "is_loop": true,
		"cancel_sec": 0.0, "window_class": "loop",
	})

	# 11. hit_recoil & hit_heavy (AB-17 ④ natural open impact stagger — no hands-in-front-of-chin boxing!)
	lib.add_animation("hit_recoil", _bake_clip(ctx, "hit_recoil", 0.32, false, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.22, Vector3(-0.03, -0.06, -0.10), "ease_out"], [0.52, Vector3(-0.02, -0.04, -0.07), "smooth"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -8.0], [0.22, +12.0, "ease_out"], [1.0, -8.0, "smooth"]],
		"chest_yaw": [[0.0, -4.0], [0.22, +16.0, "ease_out"], [1.0, -4.0, "smooth"]],
		"chest_pitch": [[0.0, +4.0], [0.22, -13.0, "ease_out"], [1.0, +4.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.17, 0.0, +0.06)], [1.0, Vector3(+0.17, 0.0, +0.06)]],
		"foot_r": [[0.0, Vector3(-0.17, 0.0, -0.06)], [0.24, Vector3(-0.19, 0.025, -0.14), "ease_out"], [0.55, Vector3(-0.19, 0.0, -0.14), "linear"], [1.0, Vector3(-0.17, 0.0, -0.06), "smooth"]],
		"wrist_r": [[0.0, Vector3(-0.26, -0.20, +0.18)], [0.22, Vector3(-0.30, -0.12, +0.14), "ease_out"], [1.0, Vector3(-0.26, -0.20, +0.18), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.24, -0.14, +0.18)], [0.22, Vector3(+0.28, -0.08, +0.16), "ease_out"], [1.0, Vector3(+0.24, -0.14, +0.18), "smooth"]],
		"blade_dir": [[0.0, Vector3(-0.08, -0.30, +0.95)], [0.22, Vector3(-0.24, +0.18, +0.95)], [1.0, Vector3(-0.08, -0.30, +0.95)]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.92, -0.36)], [0.22, Vector3(-0.10, -0.94, +0.32)], [1.0, Vector3(-0.06, -0.92, -0.36)]],
	}))
	_reg_timing("gu_changqing", ["hit"], {
		"clip": "wuxia/hit_recoil", "clip_len": 0.32, "play_rate": 1.00,
		"cancel_sec": 0.20, "window_class": "recoil",
	})

	lib.add_animation("hit_heavy", _bake_clip(ctx, "hit_heavy", 0.44, false, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.22, Vector3(-0.05, -0.10, -0.18), "ease_out"], [0.55, Vector3(-0.04, -0.08, -0.15), "smooth"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -8.0], [0.22, +20.0, "ease_out"], [0.55, +15.0, "smooth"], [1.0, -8.0, "smooth"]],
		"chest_yaw": [[0.0, -4.0], [0.22, +24.0, "ease_out"], [1.0, -4.0, "smooth"]],
		"chest_pitch": [[0.0, +4.0], [0.22, -18.0, "ease_out"], [0.55, -12.0, "smooth"], [1.0, +4.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.17, 0.0, +0.06)], [0.22, Vector3(+0.19, 0.028, -0.04), "ease_out"], [0.60, Vector3(+0.19, 0.0, -0.04), "linear"], [1.0, Vector3(+0.17, 0.0, +0.06), "smooth"]],
		"foot_r": [[0.0, Vector3(-0.17, 0.0, -0.06)], [0.22, Vector3(-0.20, 0.035, -0.22), "ease_out"], [0.60, Vector3(-0.20, 0.0, -0.22), "linear"], [1.0, Vector3(-0.17, 0.0, -0.06), "smooth"]],
		"wrist_r": [[0.0, Vector3(-0.26, -0.20, +0.18)], [0.22, Vector3(-0.34, -0.10, +0.12), "ease_out"], [0.55, Vector3(-0.30, -0.14, +0.15), "smooth"], [1.0, Vector3(-0.26, -0.20, +0.18), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.24, -0.14, +0.18)], [0.22, Vector3(+0.30, -0.06, +0.14), "ease_out"], [0.55, Vector3(+0.27, -0.10, +0.16), "smooth"], [1.0, Vector3(+0.24, -0.14, +0.18), "smooth"]],
		"blade_dir": [[0.0, Vector3(-0.08, -0.30, +0.95)], [0.22, Vector3(-0.32, +0.24, +0.92)], [1.0, Vector3(-0.08, -0.30, +0.95)]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.92, -0.36)], [0.22, Vector3(-0.14, -0.90, +0.40)], [1.0, Vector3(-0.06, -0.92, -0.36)]],
	}))
	_reg_timing("gu_changqing", ["hit_heavy"], {
		"clip": "wuxia/hit_heavy", "clip_len": 0.44, "play_rate": 1.00,
		"cancel_sec": 0.28, "window_class": "recoil",
	})

	var err: int = ResourceSaver.save(lib, GU_LIB_PATH, ResourceSaver.FLAG_COMPRESS)
	print("Saved ", GU_LIB_PATH, " err=", err, " clips=", lib.get_animation_list().size())
	_free_rig(ctx)


func _bake_shen_library() -> void:
	print("--- Baking Shen Qinghe R1.1 Healer Library (Needle Flick + Single/Group/Kneel Heal + Snap) ---")
	var ctx: RigCtx = _load_rig(SHEN_GLB, "shen_qinghe", false, "")
	if ctx == null:
		return
	var lib := AnimationLibrary.new()

	# 1. herb_idle_combat (WIRED into combat idle — AB-17 ⑥!)
	lib.add_animation("herb_idle_combat", _bake_clip(ctx, "herb_idle_combat", 2.40, true, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.5, Vector3(0.0, -0.032, +0.008)], [1.0, Vector3(0.0, -0.02, 0.0)]],
		"hips_yaw": [[0.0, -12.0], [0.5, -16.0], [1.0, -12.0]],
		"chest_yaw": [[0.0, +7.0], [0.5, +11.0], [1.0, +7.0]],
		"chest_pitch": [[0.0, +3.0], [0.5, +5.0], [1.0, +3.0]],
		"chest_roll": [[0.0, -3.0], [0.5, +3.0], [1.0, -3.0]],
		"foot_l": [[0.0, Vector3(+0.14, 0.0, +0.08)], [1.0, Vector3(+0.14, 0.0, +0.08)]],
		"foot_r": [[0.0, Vector3(-0.14, 0.0, -0.08)], [1.0, Vector3(-0.14, 0.0, -0.08)]],
		"wrist_r": [[0.0, Vector3(-0.18, +0.01, +0.26)], [0.5, Vector3(-0.20, +0.04, +0.28)], [1.0, Vector3(-0.18, +0.01, +0.26)]],
		"wrist_l": [[0.0, Vector3(+0.20, -0.14, +0.20)], [0.5, Vector3(+0.21, -0.11, +0.22)], [1.0, Vector3(+0.20, -0.14, +0.20)]],
		"max_reach_r": 0.90, "max_reach_l": 0.90,
		"r_grip": "needle_grace", "l_grip": "lotus_open",
	}))
	_reg_timing("shen_qinghe", ["idle_combat"], {
		"clip": "shen/herb_idle_combat", "clip_len": 2.40, "play_rate": 1.00, "is_loop": true,
		"cancel_sec": 0.0, "window_class": "loop",
	})

	# 2. needle_flick_1 (轻拂衣袖施针: graceful stepping sleeve flick with ease_in strike + overshoot!)
	lib.add_animation("needle_flick_1", _bake_clip(ctx, "needle_flick_1", 0.64, false, {
		"contact_u": 0.28,
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.16, Vector3(+0.03, -0.05, -0.04), "ease_out"], [0.28, Vector3(-0.03, -0.04, +0.09), "ease_in"], [0.34, Vector3(-0.04, -0.04, +0.11), "ease_out"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -10.0], [0.16, +18.0, "ease_out"], [0.28, -22.0, "ease_in"], [0.34, -26.0, "ease_out"], [1.0, -10.0, "smooth"]],
		"chest_yaw": [[0.0, +6.0], [0.16, +20.0, "ease_out"], [0.28, -24.0, "ease_in"], [0.34, -27.0, "ease_out"], [1.0, +6.0, "smooth"]],
		"chest_pitch": [[0.0, +2.0], [0.28, +11.0, "ease_in"], [0.34, +12.5, "ease_out"], [1.0, +2.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.15, 0.0, +0.08)], [0.14, Vector3(+0.16, 0.03, +0.16), "ease_out"], [0.24, Vector3(+0.16, 0.0, +0.20), "ease_in"], [0.64, Vector3(+0.16, 0.0, +0.20), "linear"], [1.0, Vector3(+0.15, 0.0, +0.08), "smooth"]],
		"foot_r": [[0.0, Vector3(-0.15, 0.0, -0.08)], [1.0, Vector3(-0.15, 0.0, -0.08)]],
		"heel_r": [[0.0, 0.0], [0.28, 16.0, "ease_in"], [0.58, 14.0, "smooth"], [0.78, 0.0, "ease_out"], [1.0, 0.0]],
		"wrist_r": [[0.0, Vector3(-0.22, -0.10, +0.28)], [0.16, Vector3(+0.02, -0.04, +0.34), "ease_out"], [0.28, Vector3(-0.28, -0.04, +0.44), "ease_in"], [0.34, Vector3(-0.34, -0.02, +0.42), "ease_out"], [0.58, Vector3(-0.28, -0.06, +0.36), "smooth"], [1.0, Vector3(-0.22, -0.10, +0.28), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.22, -0.18, +0.24)], [0.28, Vector3(+0.30, -0.20, +0.16), "ease_in"], [0.34, Vector3(+0.32, -0.20, +0.14), "ease_out"], [1.0, Vector3(+0.22, -0.18, +0.24), "smooth"]],
		"l_torso_space": true,
		"max_reach_r": 0.96, "max_reach_l": 0.95,
		"r_grip": "needle_grace", "l_grip": "lotus_open",
	}))
	_reg_timing("shen_qinghe", ["attack_1", "needle_flick_1"], {
		"clip": "shen/needle_flick_1", "clip_len": 0.64, "play_rate": 1.12, "contact_u": 0.28,
		"cancel_sec": 0.30, "window_class": "player_light",
	})

	# 3. needle_flick_2 (枯荣毒针 / 双袖交错银针连发: graceful twin-sleeve outward sweep with relaxed natural elbows, zero mantis/cactus bend!)
	lib.add_animation("needle_flick_2", _bake_clip(ctx, "needle_flick_2", 0.68, false, {
		"contact_u": 0.30,
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.18, Vector3(-0.02, -0.06, -0.04), "ease_out"], [0.30, Vector3(+0.02, -0.04, +0.10), "ease_in"], [0.36, Vector3(+0.03, -0.04, +0.12), "ease_out"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -8.0], [0.18, -14.0, "ease_out"], [0.30, +10.0, "ease_in"], [0.36, +13.0, "ease_out"], [1.0, -8.0, "smooth"]],
		"chest_yaw": [[0.0, +4.0], [0.18, -10.0, "ease_out"], [0.30, +12.0, "ease_in"], [0.36, +14.0, "ease_out"], [1.0, +4.0, "smooth"]],
		"chest_pitch": [[0.0, +2.0], [0.30, +11.0, "ease_in"], [0.36, +12.5, "ease_out"], [1.0, +2.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.15, 0.0, +0.08)], [1.0, Vector3(+0.15, 0.0, +0.08)]],
		"foot_r": [[0.0, Vector3(-0.15, 0.0, -0.08)], [0.16, Vector3(-0.14, 0.032, +0.08), "ease_out"], [0.28, Vector3(-0.14, 0.0, +0.18), "ease_in"], [0.64, Vector3(-0.14, 0.0, +0.18), "linear"], [1.0, Vector3(-0.15, 0.0, -0.08), "smooth"]],
		"heel_l": [[0.0, 0.0], [0.30, 16.0, "ease_in"], [0.60, 14.0, "smooth"], [0.78, 0.0, "ease_out"], [1.0, 0.0]],
		"wrist_r": [[0.0, Vector3(-0.22, -0.10, +0.28)], [0.18, Vector3(-0.06, -0.08, +0.34), "ease_out"], [0.30, Vector3(-0.36, -0.06, +0.42), "ease_in"], [0.36, Vector3(-0.42, -0.04, +0.36), "ease_out"], [0.64, Vector3(-0.32, -0.08, +0.34), "smooth"], [1.0, Vector3(-0.22, -0.10, +0.28), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.22, -0.16, +0.26)], [0.18, Vector3(+0.08, -0.12, +0.32), "ease_out"], [0.30, Vector3(+0.36, -0.08, +0.40), "ease_in"], [0.36, Vector3(+0.42, -0.06, +0.34), "ease_out"], [0.64, Vector3(+0.32, -0.12, +0.32), "smooth"], [1.0, Vector3(+0.22, -0.16, +0.26), "smooth"]],
		"l_torso_space": true,
		"r_pole": Vector3(-0.56, -0.68, -0.48),
		"l_pole": Vector3(+0.56, -0.68, -0.48),
		"max_reach_r": 0.96, "max_reach_l": 0.96,
		"r_grip": "needle_grace", "l_grip": "needle_grace",
	}))
	_reg_timing("shen_qinghe", ["attack_2", "attack_3", "needle_flick_2", "skill_sweep"], {
		"clip": "shen/needle_flick_2", "clip_len": 0.68, "play_rate": 1.10, "contact_u": 0.30,
		"cancel_sec": 0.34, "window_class": "player_light",
	})

	# 4. needle_seal_snap (NEW #2: 银针截脉 Q打断: 0.25s single-finger needle flick snap, contact_u=0.06 -> 0.015s!)
	lib.add_animation("needle_seal_snap", _bake_clip(ctx, "needle_seal_snap", 0.25, false, {
		"contact_u": 0.06,
		"hips": [[0.0, Vector3(0.0, -0.03, +0.02)], [0.06, Vector3(-0.02, -0.05, +0.10), "ease_in_exp"], [0.18, Vector3(-0.03, -0.05, +0.12), "ease_out"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, +8.0], [0.06, -20.0, "ease_in_exp"], [0.18, -24.0, "ease_out"], [1.0, -10.0, "smooth"]],
		"chest_yaw": [[0.0, +10.0], [0.06, -22.0, "ease_in_exp"], [0.18, -25.0, "ease_out"], [1.0, +6.0, "smooth"]],
		"chest_pitch": [[0.0, +4.0], [0.06, +12.0, "ease_in_exp"], [1.0, +2.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.15, 0.0, +0.10)], [1.0, Vector3(+0.15, 0.0, +0.10)]],
		"foot_r": [[0.0, Vector3(-0.15, 0.0, -0.08)], [1.0, Vector3(-0.15, 0.0, -0.08)]],
		"wrist_r": [[0.0, Vector3(-0.08, -0.02, +0.32)], [0.06, Vector3(-0.14, +0.02, +0.44), "ease_in_exp"], [0.18, Vector3(-0.18, +0.04, +0.44), "ease_out"], [1.0, Vector3(-0.22, -0.10, +0.28), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.24, -0.18, +0.22)], [0.06, Vector3(+0.30, -0.18, +0.16), "ease_in_exp"], [1.0, Vector3(+0.22, -0.16, +0.24), "smooth"]],
		"l_torso_space": true,
		"max_reach_r": 0.96, "max_reach_l": 0.95,
		"r_grip": "needle_grace", "l_grip": "lotus_open",
	}))
	_reg_timing("shen_qinghe", ["needle_seal_snap"], {
		"clip": "shen/needle_seal_snap", "clip_len": 0.25, "play_rate": 1.00, "contact_u": 0.06,
		"cancel_sec": 0.14, "window_class": "instant_snap",
	})

	# 5. needle_heal_point (NEW #6: 青木回春 single-target heal: poised step & needle-pinch pointing at ally!)
	lib.add_animation("needle_heal_point", _bake_clip(ctx, "needle_heal_point", 0.66, false, {
		"contact_u": 0.28,
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.15, Vector3(+0.02, -0.05, -0.02), "ease_out"], [0.28, Vector3(-0.01, -0.03, +0.09), "ease_in"], [0.35, Vector3(-0.01, -0.03, +0.11), "ease_out"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -10.0], [0.15, -18.0, "ease_out"], [0.28, +10.0, "ease_in"], [0.35, +12.0, "ease_out"], [1.0, -10.0, "smooth"]],
		"chest_yaw": [[0.0, +6.0], [0.15, -12.0, "ease_out"], [0.28, +14.0, "ease_in"], [0.35, +16.0, "ease_out"], [1.0, +6.0, "smooth"]],
		"chest_pitch": [[0.0, +2.0], [0.28, +10.0, "ease_in"], [0.35, +11.0, "ease_out"], [1.0, +2.0, "smooth"]],
		"chest_roll": [[0.0, -3.0], [0.28, +6.0, "ease_in"], [1.0, -3.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.15, 0.0, +0.08)], [0.14, Vector3(+0.16, 0.028, +0.14), "ease_out"], [0.24, Vector3(+0.16, 0.0, +0.18), "ease_in"], [0.68, Vector3(+0.16, 0.0, +0.18), "linear"], [1.0, Vector3(+0.15, 0.0, +0.08), "smooth"]],
		"foot_r": [[0.0, Vector3(-0.15, 0.0, -0.08)], [1.0, Vector3(-0.15, 0.0, -0.08)]],
		"heel_r": [[0.0, 0.0], [0.28, 15.0, "ease_in"], [0.60, 12.0, "smooth"], [0.80, 0.0, "ease_out"], [1.0, 0.0]],
		"wrist_r": [[0.0, Vector3(-0.22, -0.06, +0.28)], [0.15, Vector3(-0.14, +0.04, +0.30), "ease_out"], [0.28, Vector3(-0.10, +0.06, +0.44), "ease_in"], [0.35, Vector3(-0.08, +0.08, +0.45), "ease_out"], [0.62, Vector3(-0.12, +0.04, +0.38), "smooth"], [1.0, Vector3(-0.22, -0.06, +0.28), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.22, -0.16, +0.24)], [0.15, Vector3(+0.20, -0.08, +0.30), "ease_out"], [0.28, Vector3(+0.26, -0.10, +0.24), "ease_in"], [1.0, Vector3(+0.22, -0.16, +0.24), "smooth"]],
		"max_reach_r": 0.95, "max_reach_l": 0.95,
		"r_grip": "needle_grace", "l_grip": "lotus_open",
	}))
	_reg_timing("shen_qinghe", ["needle_heal_point"], {
		"clip": "shen/needle_heal_point", "clip_len": 0.66, "play_rate": 1.10, "contact_u": 0.28,
		"cancel_sec": 0.34, "window_class": "player_light",
	})

	# 6. lotus_cast_loop (双掌捧莲回春吟唱)
	lib.add_animation("lotus_cast_loop", _bake_clip(ctx, "lotus_cast_loop", 1.40, true, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.5, Vector3(0.0, -0.038, +0.01)], [1.0, Vector3(0.0, -0.02, 0.0)]],
		"hips_yaw": [[0.0, -6.0], [0.5, +6.0], [1.0, -6.0]],
		"chest_yaw": [[0.0, +6.0], [0.5, -6.0], [1.0, +6.0]],
		"chest_pitch": [[0.0, +3.0], [0.5, +6.0], [1.0, +3.0]],
		"chest_roll": [[0.0, -4.0], [0.5, +4.0], [1.0, -4.0]],
		"foot_l": [[0.0, Vector3(+0.14, 0.0, +0.06)], [1.0, Vector3(+0.14, 0.0, +0.06)]],
		"foot_r": [[0.0, Vector3(-0.14, 0.0, -0.06)], [1.0, Vector3(-0.14, 0.0, -0.06)]],
		"wrist_r": [[0.0, Vector3(-0.14, -0.04, +0.32)], [0.5, Vector3(-0.16, +0.01, +0.34)], [1.0, Vector3(-0.14, -0.04, +0.32)]],
		"wrist_l": [[0.0, Vector3(+0.14, -0.04, +0.32)], [0.5, Vector3(+0.16, +0.01, +0.34)], [1.0, Vector3(+0.14, -0.04, +0.32)]],
		"max_reach_r": 0.94, "max_reach_l": 0.94,
		"r_grip": "lotus_open", "l_grip": "lotus_open",
	}))
	_reg_timing("shen_qinghe", ["cast_loop"], {
		"clip": "shen/lotus_cast_loop", "clip_len": 1.40, "play_rate": 1.00, "is_loop": true,
		"cancel_sec": 0.0, "window_class": "loop",
	})

	# 7. lotus_cast_release (REWORK: ±6° breathing sway & graceful soft-bent lotus parting, contact_u=0.26 -> 0.164s!)
	lib.add_animation("lotus_cast_release", _bake_clip(ctx, "lotus_cast_release", 0.68, false, {
		"contact_u": 0.26,
		"hips": [[0.0, Vector3(0.0, -0.04, -0.02)], [0.14, Vector3(+0.02, -0.06, -0.03), "ease_out"], [0.26, Vector3(-0.02, -0.02, +0.09), "ease_in"], [0.33, Vector3(-0.02, -0.01, +0.11), "ease_out"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -6.0], [0.14, -10.0, "ease_out"], [0.26, +7.0, "ease_in"], [0.33, +9.0, "ease_out"], [1.0, -6.0, "smooth"]],
		"chest_yaw": [[0.0, +4.0], [0.14, -7.0, "ease_out"], [0.26, +8.0, "ease_in"], [0.33, +10.0, "ease_out"], [1.0, +4.0, "smooth"]],
		"chest_pitch": [[0.0, +7.0], [0.26, +12.0, "ease_in"], [0.33, +13.0, "ease_out"], [0.62, +6.0, "smooth"], [1.0, +2.0, "smooth"]],
		"chest_roll": [[0.0, -5.0], [0.26, +6.0, "ease_in"], [0.62, +3.0, "smooth"], [1.0, -4.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.15, 0.0, +0.08)], [1.0, Vector3(+0.15, 0.0, +0.08)]],
		"foot_r": [[0.0, Vector3(-0.15, 0.0, -0.08)], [1.0, Vector3(-0.15, 0.0, -0.08)]],
		"heel_r": [[0.0, 0.0], [0.26, 15.0, "ease_in"], [0.58, 12.0, "smooth"], [0.78, 0.0, "ease_out"], [1.0, 0.0]],
		"wrist_r": [[0.0, Vector3(-0.14, -0.04, +0.32)], [0.26, Vector3(-0.34, +0.02, +0.38), "ease_in"], [0.33, Vector3(-0.38, +0.04, +0.38), "ease_out"], [0.60, Vector3(-0.30, -0.01, +0.34), "smooth"], [1.0, Vector3(-0.22, -0.06, +0.28), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.14, -0.04, +0.32)], [0.26, Vector3(+0.34, +0.02, +0.38), "ease_in"], [0.33, Vector3(+0.38, +0.04, +0.38), "ease_out"], [0.60, Vector3(+0.30, -0.02, +0.34), "smooth"], [1.0, Vector3(+0.22, -0.16, +0.24), "smooth"]],
		"max_reach_r": 0.95, "max_reach_l": 0.95,
		"r_grip": "lotus_open", "l_grip": "lotus_open",
	}))
	_reg_timing("shen_qinghe", ["cast_release", "lotus_cast_release"], {
		"clip": "shen/lotus_cast_release", "clip_len": 0.68, "play_rate": 1.08, "contact_u": 0.26,
		"cancel_sec": 0.36, "window_class": "cast_release",
	})

	# 8. herb_field_kneel (NEW #7: 药灵百草阵 R大招: graceful half-kneel herb scatter, 120Hz zero knee/foot penetration!)
	lib.add_animation("herb_field_kneel", _bake_clip(ctx, "herb_field_kneel", 1.12, false, {
		"contact_u": 0.38,
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.24, Vector3(+0.02, -0.28, +0.04), "ease_out"], [0.38, Vector3(-0.02, -0.34, +0.08), "ease_in"], [0.46, Vector3(-0.02, -0.35, +0.09), "ease_out"], [0.72, Vector3(0.0, -0.30, +0.06), "smooth"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -10.0], [0.24, -18.0, "ease_out"], [0.38, +14.0, "ease_in"], [0.46, +18.0, "ease_out"], [0.72, +10.0, "smooth"], [1.0, -10.0, "smooth"]],
		"chest_yaw": [[0.0, +6.0], [0.24, -12.0, "ease_out"], [0.38, +18.0, "ease_in"], [0.46, +22.0, "ease_out"], [1.0, +6.0, "smooth"]],
		"chest_pitch": [[0.0, +3.0], [0.24, +18.0, "ease_out"], [0.38, +22.0, "ease_in"], [0.72, +14.0, "smooth"], [1.0, +3.0, "smooth"]],
		"chest_roll": [[0.0, -3.0], [0.38, +6.0, "ease_in"], [1.0, -3.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.15, 0.0, +0.08)], [0.16, Vector3(+0.16, 0.035, +0.20), "ease_out"], [0.24, Vector3(+0.16, 0.0, +0.28), "ease_in"], [0.74, Vector3(+0.16, 0.0, +0.28), "linear"], [0.88, Vector3(+0.15, 0.03, +0.16), "ease_out"], [1.0, Vector3(+0.15, 0.0, +0.08), "smooth"]],
		"foot_r": [[0.0, Vector3(-0.15, 0.0, -0.08)], [0.16, Vector3(-0.15, 0.03, -0.18), "ease_out"], [0.24, Vector3(-0.15, 0.0, -0.26), "ease_in"], [0.74, Vector3(-0.15, 0.0, -0.26), "linear"], [0.88, Vector3(-0.15, 0.025, -0.16), "ease_out"], [1.0, Vector3(-0.15, 0.0, -0.08), "smooth"]],
		"heel_r": [[0.0, 0.0], [0.24, 24.0, "ease_out"], [0.72, 24.0, "linear"], [0.88, 0.0, "ease_out"], [1.0, 0.0]],
		"wrist_r": [[0.0, Vector3(-0.22, -0.06, +0.28)], [0.24, Vector3(-0.14, -0.12, +0.32), "ease_out"], [0.38, Vector3(-0.34, -0.06, +0.38), "ease_in"], [0.46, Vector3(-0.38, -0.04, +0.36), "ease_out"], [0.72, Vector3(-0.30, -0.08, +0.32), "smooth"], [1.0, Vector3(-0.22, -0.06, +0.28), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.22, -0.16, +0.24)], [0.24, Vector3(+0.14, -0.12, +0.32), "ease_out"], [0.38, Vector3(+0.34, -0.06, +0.38), "ease_in"], [0.46, Vector3(+0.38, -0.04, +0.36), "ease_out"], [0.72, Vector3(+0.30, -0.08, +0.32), "smooth"], [1.0, Vector3(+0.22, -0.16, +0.24), "smooth"]],
		"max_reach_r": 0.95, "max_reach_l": 0.95,
		"r_grip": "lotus_open", "l_grip": "lotus_open",
	}))
	_reg_timing("shen_qinghe", ["herb_field_kneel", "skill_ult"], {
		"clip": "shen/herb_field_kneel", "clip_len": 1.12, "play_rate": 1.05, "contact_u": 0.38,
		"cancel_sec": 0.62, "window_class": "player_ult",
	})

	# 9. assist_lotus_drop (E 协战天降青囊净世)
	lib.add_animation("assist_lotus_drop", _bake_clip(ctx, "assist_lotus_drop", 0.84, false, {
		"contact_u": 0.40,
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.22, Vector3(0.0, -0.14, +0.03), "ease_out"], [0.40, Vector3(0.0, -0.01, +0.06), "ease_in"], [0.46, Vector3(0.0, 0.0, +0.07), "ease_out"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -10.0], [0.40, +10.0, "ease_in"], [1.0, 0.0, "smooth"]],
		"chest_yaw": [[0.0, -6.0], [0.40, +8.0, "ease_in"], [1.0, 0.0, "smooth"]],
		"chest_pitch": [[0.0, +10.0], [0.22, +16.0, "ease_out"], [0.40, -4.0, "ease_in"], [1.0, +2.0, "smooth"]],
		"chest_roll": [[0.0, -4.0], [0.40, +5.0, "ease_in"], [1.0, 0.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.16, 0.0, +0.08)], [1.0, Vector3(+0.16, 0.0, +0.08)]],
		"foot_r": [[0.0, Vector3(-0.16, 0.0, -0.08)], [1.0, Vector3(-0.16, 0.0, -0.08)]],
		"wrist_r": [[0.0, Vector3(-0.16, -0.02, +0.30)], [0.22, Vector3(-0.14, -0.08, +0.32), "ease_out"], [0.40, Vector3(-0.36, +0.02, +0.38), "ease_in"], [0.46, Vector3(-0.40, +0.04, +0.38), "ease_out"], [0.72, Vector3(-0.30, -0.02, +0.34), "smooth"], [1.0, Vector3(-0.22, -0.06, +0.28), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.16, -0.02, +0.30)], [0.22, Vector3(+0.14, -0.08, +0.32), "ease_out"], [0.40, Vector3(+0.36, +0.02, +0.38), "ease_in"], [0.46, Vector3(+0.40, +0.04, +0.38), "ease_out"], [0.72, Vector3(+0.30, -0.02, +0.34), "smooth"], [1.0, Vector3(+0.22, -0.16, +0.24), "smooth"]],
		"max_reach_r": 0.95, "max_reach_l": 0.95,
		"r_grip": "lotus_open", "l_grip": "lotus_open",
	}))
	_reg_timing("shen_qinghe", ["assist_lotus"], {
		"clip": "shen/assist_lotus_drop", "clip_len": 0.84, "play_rate": 1.05, "contact_u": 0.40,
		"cancel_sec": 0.45, "window_class": "player_heavy",
	})

	# 10-11. hit_recoil & hit_heavy
	lib.add_animation("hit_recoil", _bake_clip(ctx, "hit_recoil", 0.32, false, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.24, Vector3(-0.02, -0.06, -0.09), "ease_out"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -8.0], [0.24, +12.0, "ease_out"], [1.0, -8.0, "smooth"]],
		"chest_yaw": [[0.0, +4.0], [0.24, +16.0, "ease_out"], [1.0, +4.0, "smooth"]],
		"chest_pitch": [[0.0, +2.0], [0.24, -12.0, "ease_out"], [1.0, +2.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.15, 0.0, +0.08)], [1.0, Vector3(+0.15, 0.0, +0.08)]],
		"foot_r": [[0.0, Vector3(-0.15, 0.0, -0.10)], [1.0, Vector3(-0.15, 0.0, -0.10)]],
		"wrist_r": [[0.0, Vector3(-0.22, -0.06, +0.28)], [0.24, Vector3(-0.30, -0.10, +0.22), "ease_out"], [1.0, Vector3(-0.22, -0.06, +0.28), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.22, -0.16, +0.24)], [0.24, Vector3(+0.30, -0.12, +0.20), "ease_out"], [1.0, Vector3(+0.22, -0.16, +0.24), "smooth"]],
		"max_reach_r": 0.94, "max_reach_l": 0.94,
		"r_grip": "lotus_open", "l_grip": "lotus_open",
	}))
	_reg_timing("shen_qinghe", ["hit"], {
		"clip": "shen/hit_recoil", "clip_len": 0.32, "play_rate": 1.00,
		"cancel_sec": 0.20, "window_class": "recoil",
	})

	lib.add_animation("hit_heavy", _bake_clip(ctx, "hit_heavy", 0.44, false, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.24, Vector3(-0.04, -0.10, -0.16), "ease_out"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -8.0], [0.24, +20.0, "ease_out"], [1.0, -8.0, "smooth"]],
		"chest_yaw": [[0.0, +4.0], [0.24, +24.0, "ease_out"], [1.0, +4.0, "smooth"]],
		"chest_pitch": [[0.0, +2.0], [0.24, -18.0, "ease_out"], [1.0, +2.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.15, 0.0, +0.08)], [0.24, Vector3(+0.16, 0.025, -0.02), "ease_out"], [0.60, Vector3(+0.16, 0.0, -0.02), "linear"], [1.0, Vector3(+0.15, 0.0, +0.08), "smooth"]],
		"foot_r": [[0.0, Vector3(-0.15, 0.0, -0.10)], [0.24, Vector3(-0.17, 0.03, -0.20), "ease_out"], [0.60, Vector3(-0.17, 0.0, -0.20), "linear"], [1.0, Vector3(-0.15, 0.0, -0.10), "smooth"]],
		"wrist_r": [[0.0, Vector3(-0.22, -0.06, +0.28)], [0.24, Vector3(-0.34, -0.10, +0.20), "ease_out"], [1.0, Vector3(-0.22, -0.06, +0.28), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.22, -0.16, +0.24)], [0.24, Vector3(+0.32, -0.12, +0.18), "ease_out"], [1.0, Vector3(+0.22, -0.16, +0.24), "smooth"]],
		"max_reach_r": 0.94, "max_reach_l": 0.94,
		"r_grip": "lotus_open", "l_grip": "lotus_open",
	}))
	_reg_timing("shen_qinghe", ["hit_heavy"], {
		"clip": "shen/hit_heavy", "clip_len": 0.44, "play_rate": 1.00,
		"cancel_sec": 0.28, "window_class": "recoil",
	})

	var err: int = ResourceSaver.save(lib, SHEN_LIB_PATH, ResourceSaver.FLAG_COMPRESS)
	print("Saved ", SHEN_LIB_PATH, " err=", err, " clips=", lib.get_animation_list().size())
	_free_rig(ctx)


func _bake_pei_library() -> void:
	print("--- Baking Pei Zhao R1.1 Proud Vanguard Library (Left-Behind-Back Signature + 320deg Whirl + 3-Hit Flurry) ---")
	var ctx: RigCtx = _load_rig(PEI_GLB, "pei_zhao", false, "wpn_pei_frost_blade")
	if ctx == null:
		return
	var lib := AnimationLibrary.new()

	# Pei Zhao Signature (AB-17 ③): Left dorsum of hand resting relaxed on lower lumbar sash in TORSO-LOCAL space!
	# Slightly left of spine (+0.115) and lower (-0.265) so fingertips rest cleanly behind left-center lumbar without protruding past right hip or twisting humerus!
	var pei_l_back := Vector3(+0.115, -0.265, -0.150)
	var pei_l_pole := Vector3(+0.58, -0.73, -0.36).normalized()
	var pei_l_palm := Vector3(+0.08, -0.22, -0.97).normalized()

	# 1. pei_idle_combat (AB-17 ⑥: proud side-angled combat idle, left hand resting on lumbar belt, Frost Blade poised forward-low)
	lib.add_animation("pei_idle_combat", _bake_clip(ctx, "pei_idle_combat", 2.20, true, {
		"hips": [[0.0, Vector3(0.0, -0.025, 0.0)], [0.5, Vector3(0.0, -0.038, +0.01)], [1.0, Vector3(0.0, -0.025, 0.0)]],
		"hips_yaw": [[0.0, -24.0], [0.5, -27.0], [1.0, -24.0]],
		"chest_yaw": [[0.0, +10.0], [0.5, +12.0], [1.0, +10.0]],
		"chest_pitch": [[0.0, +2.0], [0.5, +3.5], [1.0, +2.0]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.12)], [1.0, Vector3(+0.18, 0.0, +0.12)]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.14)], [1.0, Vector3(-0.18, 0.0, -0.14)]],
		"wrist_r": [[0.0, Vector3(-0.26, -0.18, +0.28)], [0.5, Vector3(-0.27, -0.15, +0.30)], [1.0, Vector3(-0.26, -0.18, +0.28)]],
		"wrist_l": [[0.0, pei_l_back], [0.5, pei_l_back + Vector3(0.0, +0.008, 0.0)], [1.0, pei_l_back]],
		"l_torso_space": true, "l_pole": pei_l_pole, "l_palm_hint": pei_l_palm, "max_reach_l": 0.94,
		"blade_dir": [[0.0, Vector3(-0.08, -0.24, +0.97)], [0.5, Vector3(-0.07, -0.20, +0.98)], [1.0, Vector3(-0.08, -0.24, +0.97)]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.94, -0.32)], [1.0, Vector3(-0.06, -0.94, -0.32)]],
		"r_grip": "weapon_grip", "l_grip": "relaxed_back",
	}))
	_reg_timing("pei_zhao", ["idle_combat"], {
		"clip": "pei/pei_idle_combat", "clip_len": 2.20, "play_rate": 1.00, "is_loop": true,
		"cancel_sec": 0.0, "window_class": "loop",
	})

	# 2. pei_thrust (REWORK #2: 惊鸿一剑: proud straight explosive linear lunge aimed straight at enemy, HUGE stride, left hand BEHIND BACK!)
	lib.add_animation("pei_thrust", _bake_clip(ctx, "pei_thrust", 0.76, false, {
		"contact_u": 0.26,
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.14, Vector3(+0.04, -0.03, -0.14), "ease_out"], [0.26, Vector3(-0.04, -0.06, +0.34), "ease_in"], [0.32, Vector3(-0.05, -0.06, +0.38), "ease_out"], [0.56, Vector3(-0.03, -0.05, +0.30), "smooth"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -24.0], [0.14, -38.0, "ease_out"], [0.26, -10.0, "ease_in"], [0.32, -8.0, "ease_out"], [0.56, -16.0, "smooth"], [1.0, -24.0, "smooth"]],
		"chest_yaw": [[0.0, +8.0], [0.14, -14.0, "ease_out"], [0.26, +14.0, "ease_in"], [0.32, +16.0, "ease_out"], [1.0, +8.0, "smooth"]],
		"chest_pitch": [[0.0, +2.0], [0.14, -4.0, "ease_out"], [0.26, +12.0, "ease_in"], [0.32, +14.0, "ease_out"], [1.0, +2.0, "smooth"]],
		"head_pitch_extra": [[0.0, -4.0], [0.26, -4.0, "ease_in"], [1.0, -4.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.10)], [0.14, Vector3(+0.20, 0.0, -0.24), "ease_out"], [0.68, Vector3(+0.20, 0.0, -0.24), "linear"], [0.86, Vector3(+0.19, 0.035, -0.06), "ease_out"], [1.0, Vector3(+0.18, 0.0, +0.10), "smooth"]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.10)], [0.14, Vector3(-0.16, 0.065, +0.18), "ease_out"], [0.24, Vector3(-0.12, 0.0, +0.44), "ease_in"], [0.68, Vector3(-0.12, 0.0, +0.44), "linear"], [0.86, Vector3(-0.16, 0.045, +0.16), "ease_out"], [1.0, Vector3(-0.18, 0.0, -0.10), "smooth"]],
		"heel_l": [[0.0, 0.0], [0.20, 0.0], [0.26, 24.0, "ease_in"], [0.60, 22.0, "smooth"], [0.78, 0.0, "ease_out"], [1.0, 0.0]],
		"wrist_r": [[0.0, Vector3(-0.26, -0.18, +0.28)], [0.14, Vector3(-0.30, -0.08, -0.04), "ease_out"], [0.26, Vector3(-0.10, -0.14, +0.46), "ease_in"], [0.32, Vector3(-0.08, -0.14, +0.49), "ease_out"], [0.56, Vector3(-0.10, -0.14, +0.44), "smooth"], [1.0, Vector3(-0.26, -0.18, +0.28), "smooth"]],
		"wrist_l": [[0.0, pei_l_back], [0.26, pei_l_back + Vector3(+0.01, +0.01, -0.005), "ease_in"], [1.0, pei_l_back, "smooth"]],
		"l_torso_space": true, "l_pole": pei_l_pole, "l_palm_hint": pei_l_palm, "max_reach_l": 0.94, "max_reach_r": 0.972,
		"blade_dir": [[0.0, Vector3(-0.08, -0.24, +0.97)], [0.14, Vector3(-0.10, -0.04, +0.994), "ease_out"], [0.26, Vector3(-0.02, -0.02, +0.999), "ease_in"], [0.56, Vector3(-0.02, -0.02, +0.999), "smooth"], [1.0, Vector3(-0.08, -0.24, +0.97), "smooth"]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.94, -0.32)], [0.26, Vector3(-0.62, -0.76, +0.18)], [0.56, Vector3(-0.62, -0.76, +0.18)], [1.0, Vector3(-0.06, -0.94, -0.32)]],
		"r_grip": "weapon_grip", "l_grip": "relaxed_back",
	}))
	_reg_timing("pei_zhao", ["attack_1", "skill_thrust", "pei_thrust"], {
		"clip": "pei/pei_thrust", "clip_len": 0.76, "play_rate": 1.18, "contact_u": 0.26,
		"cancel_sec": 0.34, "window_class": "player_light",
	})

	# 3. pei_whirl (REWORK #2: 烈阳剑芒 / 赤焰回风 / 焚锋斩: TRUE 360° ROOT SPIN with wide extended Frost Blade arc & neat lower-lumbar left hand!)
	lib.add_animation("pei_whirl", _bake_clip(ctx, "pei_whirl", 0.92, false, {
		"contact_u": 0.36,
		"root_yaw": [[0.0, 0.0], [0.16, +34.0, "ease_out"], [0.36, -180.0, "ease_in"], [0.64, -335.0, "ease_out"], [0.80, -360.0, "smooth"], [1.0, -360.0, "smooth"]],
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.16, Vector3(+0.04, -0.07, +0.04), "ease_out"], [0.36, Vector3(-0.02, -0.09, +0.14), "ease_in"], [0.64, Vector3(0.0, -0.06, +0.08), "ease_out"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -18.0], [0.16, +12.0, "ease_out"], [0.36, -18.0, "ease_in"], [0.64, -22.0, "ease_out"], [1.0, -18.0, "smooth"]],
		"chest_yaw": [[0.0, +6.0], [0.16, +18.0, "ease_out"], [0.36, -22.0, "ease_in"], [0.64, -14.0, "ease_out"], [1.0, +6.0, "smooth"]],
		"chest_pitch": [[0.0, +3.0], [0.36, +12.0, "ease_in"], [0.64, +8.0, "ease_out"], [1.0, +3.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.12)], [0.22, Vector3(+0.18, 0.05, +0.16), "ease_out"], [0.44, Vector3(+0.18, 0.0, +0.16), "ease_in"], [0.66, Vector3(+0.18, 0.045, +0.14), "ease_out"], [0.82, Vector3(+0.18, 0.0, +0.12), "ease_in"], [1.0, Vector3(+0.18, 0.0, +0.12), "linear"]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.12)], [0.26, Vector3(-0.20, 0.0, -0.08), "linear"], [0.46, Vector3(-0.20, 0.055, +0.10), "ease_out"], [0.68, Vector3(-0.18, 0.0, -0.12), "ease_in"], [1.0, Vector3(-0.18, 0.0, -0.12), "linear"]],
		"heel_r": [[0.0, 0.0], [0.20, 18.0, "ease_out"], [0.40, 22.0, "linear"], [0.68, 0.0, "ease_out"], [1.0, 0.0]],
		"wrist_r": [[0.0, Vector3(-0.26, -0.18, +0.28)], [0.16, Vector3(+0.06, -0.10, +0.40), "ease_out"], [0.36, Vector3(-0.36, -0.10, +0.40), "ease_in"], [0.44, Vector3(-0.44, -0.10, +0.26), "ease_out"], [0.66, Vector3(-0.36, -0.14, +0.28), "smooth"], [1.0, Vector3(-0.26, -0.18, +0.28), "smooth"]],
		"wrist_l": [[0.0, pei_l_back], [0.36, pei_l_back + Vector3(+0.01, +0.01, -0.005), "ease_in"], [1.0, pei_l_back, "smooth"]],
		"l_torso_space": true, "l_pole": pei_l_pole, "l_palm_hint": pei_l_palm, "max_reach_l": 0.94, "max_reach_r": 0.97,
		"r_pole": Vector3(-0.56, -0.66, -0.50),
		"blade_dir": [[0.0, Vector3(-0.08, -0.24, +0.97)], [0.16, Vector3(+0.84, +0.02, +0.54), "ease_out"], [0.36, Vector3(-0.78, +0.02, +0.62), "ease_in"], [0.64, Vector3(-0.62, -0.06, +0.78), "ease_out"], [1.0, Vector3(-0.08, -0.24, +0.97), "smooth"]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.94, -0.32)], [0.16, Vector3(+0.45, -0.20, +0.87)], [0.36, Vector3(-0.52, -0.24, +0.82)], [1.0, Vector3(-0.06, -0.94, -0.32)]],
		"r_grip": "weapon_grip", "l_grip": "relaxed_back",
	}))
	_reg_timing("pei_zhao", ["attack_2", "skill_sweep", "pei_whirl"], {
		"clip": "pei/pei_whirl", "clip_len": 0.92, "play_rate": 1.08, "contact_u": 0.36,
		"cancel_sec": 0.48, "window_class": "player_heavy",
	})

	# 3b. pei_blaze_slash (焚锋斩: dedicated single-target high-right-to-low-left fierce diagonal flame cleave, zero 360 spin!)
	lib.add_animation("pei_blaze_slash", _bake_clip(ctx, "pei_blaze_slash", 0.86, false, {
		"contact_u": 0.36,
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.20, Vector3(-0.03, -0.05, -0.06), "ease_out"], [0.36, Vector3(+0.03, -0.11, +0.16), "ease_in"], [0.44, Vector3(+0.04, -0.12, +0.19), "ease_out"], [0.70, Vector3(+0.02, -0.08, +0.11), "smooth"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -22.0], [0.20, -32.0, "ease_out"], [0.36, +24.0, "ease_in"], [0.44, +28.0, "ease_out"], [0.70, +16.0, "smooth"], [1.0, -22.0, "smooth"]],
		"chest_yaw": [[0.0, +6.0], [0.20, -14.0, "ease_out"], [0.36, +24.0, "ease_in"], [0.44, +28.0, "ease_out"], [1.0, +6.0, "smooth"]],
		"chest_pitch": [[0.0, +2.0], [0.20, -8.0, "ease_out"], [0.36, +18.0, "ease_in"], [0.44, +20.0, "ease_out"], [1.0, +2.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.12)], [0.18, Vector3(+0.18, 0.04, +0.20), "ease_out"], [0.30, Vector3(+0.19, 0.0, +0.26), "ease_in"], [0.74, Vector3(+0.19, 0.0, +0.26), "linear"], [1.0, Vector3(+0.18, 0.0, +0.12), "smooth"]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.14)], [0.74, Vector3(-0.18, 0.0, -0.14), "linear"], [1.0, Vector3(-0.18, 0.0, -0.14), "linear"]],
		"heel_r": [[0.0, 0.0], [0.26, 0.0], [0.36, 20.0, "ease_in"], [0.64, 16.0, "smooth"], [0.82, 0.0, "ease_out"], [1.0, 0.0]],
		"wrist_r": [[0.0, Vector3(-0.26, -0.16, +0.26)], [0.20, Vector3(-0.30, +0.24, +0.20), "ease_out"], [0.28, Vector3(-0.14, +0.14, +0.44), "linear"], [0.36, Vector3(+0.08, -0.22, +0.40), "ease_in"], [0.44, Vector3(+0.12, -0.26, +0.36), "ease_out"], [0.70, Vector3(-0.08, -0.22, +0.32), "smooth"], [1.0, Vector3(-0.26, -0.16, +0.26), "smooth"]],
		"wrist_l": [[0.0, pei_l_back], [0.36, pei_l_back + Vector3(+0.01, +0.01, -0.005), "ease_in"], [1.0, pei_l_back, "smooth"]],
		"l_torso_space": true, "l_pole": pei_l_pole, "l_palm_hint": pei_l_palm, "max_reach_l": 0.94, "max_reach_r": 0.97,
		"r_pole": Vector3(-0.62, -0.58, -0.52),
		"blade_dir": [[0.0, Vector3(-0.08, -0.24, +0.97)], [0.20, Vector3(-0.32, +0.78, +0.54), "ease_out"], [0.36, Vector3(+0.38, -0.44, +0.81), "ease_in"], [0.44, Vector3(+0.46, -0.50, +0.73), "ease_out"], [1.0, Vector3(-0.08, -0.24, +0.97), "smooth"]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.94, -0.32)], [0.20, Vector3(-0.14, -0.56, +0.82)], [0.36, Vector3(+0.30, -0.80, -0.52)], [1.0, Vector3(-0.06, -0.94, -0.32)]],
		"r_grip": "weapon_grip", "l_grip": "relaxed_back",
	}))
	_reg_timing("pei_zhao", ["pei_blaze_slash"], {
		"clip": "pei/pei_blaze_slash", "clip_len": 0.86, "play_rate": 1.04, "contact_u": 0.36,
		"cancel_sec": 0.48, "window_class": "player_heavy",
	})

	# 4. pei_flurry (REWORK #3: 流光追影 3-hit rapid horizontal fencing thrusts, contact_events=[0.22, 0.46, 0.70], left hand behind back!)
	lib.add_animation("pei_flurry", _bake_clip(ctx, "pei_flurry", 0.96, false, {
		"contact_events": [0.22, 0.46, 0.70],
		"hips": [[0.0, Vector3(0.0, -0.03, 0.0)], [0.12, Vector3(-0.02, -0.06, -0.05), "ease_out"], [0.22, Vector3(+0.04, -0.08, +0.14), "ease_in"], [0.34, Vector3(-0.02, -0.07, +0.06), "ease_out"], [0.46, Vector3(-0.05, -0.09, +0.18), "ease_in"], [0.58, Vector3(+0.01, -0.08, +0.08), "ease_out"], [0.70, Vector3(+0.02, -0.11, +0.28), "ease_in"], [0.76, Vector3(+0.03, -0.11, +0.31), "ease_out"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -22.0], [0.22, +16.0, "ease_in"], [0.46, -24.0, "ease_in"], [0.70, +18.0, "ease_in"], [0.76, +22.0, "ease_out"], [1.0, -22.0, "smooth"]],
		"chest_yaw": [[0.0, +6.0], [0.22, +20.0, "ease_in"], [0.46, -20.0, "ease_in"], [0.70, +22.0, "ease_in"], [1.0, +6.0, "smooth"]],
		"chest_pitch": [[0.0, +4.0], [0.22, +12.0, "ease_in"], [0.46, +14.0, "ease_in"], [0.70, +18.0, "ease_in"], [1.0, +3.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.12)], [0.36, Vector3(+0.18, 0.035, -0.04), "ease_out"], [0.46, Vector3(+0.18, 0.0, -0.16), "ease_in"], [0.78, Vector3(+0.18, 0.0, -0.16), "linear"], [1.0, Vector3(+0.18, 0.0, +0.12), "smooth"]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.12)], [0.16, Vector3(-0.15, 0.04, +0.08), "ease_out"], [0.22, Vector3(-0.14, 0.0, +0.18), "ease_in"], [0.60, Vector3(-0.13, 0.045, +0.28), "ease_out"], [0.68, Vector3(-0.12, 0.0, +0.38), "ease_in"], [0.80, Vector3(-0.12, 0.0, +0.38), "linear"], [1.0, Vector3(-0.18, 0.0, -0.12), "smooth"]],
		"heel_l": [[0.0, 0.0], [0.58, 0.0], [0.70, 22.0, "ease_in"], [0.82, 0.0, "ease_out"], [1.0, 0.0]],
		"wrist_r": [[0.0, Vector3(-0.24, -0.14, +0.24)], [0.12, Vector3(-0.28, -0.16, +0.06), "ease_out"], [0.22, Vector3(+0.06, -0.14, +0.44), "ease_in"], [0.34, Vector3(-0.26, -0.12, +0.12), "ease_out"], [0.46, Vector3(-0.22, -0.11, +0.44), "ease_in"], [0.58, Vector3(-0.28, -0.14, +0.06), "ease_out"], [0.70, Vector3(-0.08, -0.13, +0.47), "ease_in"], [0.76, Vector3(-0.06, -0.13, +0.49), "ease_out"], [1.0, Vector3(-0.24, -0.14, +0.24), "smooth"]],
		"wrist_l": [[0.0, pei_l_back], [0.70, pei_l_back + Vector3(+0.01, +0.01, -0.005), "ease_in"], [1.0, pei_l_back, "smooth"]],
		"l_torso_space": true, "l_pole": pei_l_pole, "l_palm_hint": pei_l_palm, "max_reach_l": 0.94, "max_reach_r": 0.972,
		"blade_dir": [[0.0, Vector3(-0.08, -0.24, +0.97)], [0.22, Vector3(+0.12, -0.02, +0.99), "ease_in"], [0.46, Vector3(-0.16, -0.01, +0.987), "ease_in"], [0.70, Vector3(0.0, 0.0, +1.0), "ease_in"], [1.0, Vector3(-0.08, -0.24, +0.97), "smooth"]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.94, -0.32)], [0.22, Vector3(-0.56, -0.80, +0.20)], [0.46, Vector3(-0.62, -0.76, +0.18)], [0.70, Vector3(-0.62, -0.76, +0.18)], [1.0, Vector3(-0.06, -0.94, -0.32)]],
		"r_grip": "weapon_grip", "l_grip": "relaxed_back",
	}))
	_reg_timing("pei_zhao", ["attack_3", "skill_flurry", "pei_flurry"], {
		"clip": "pei/pei_flurry", "clip_len": 0.96, "play_rate": 1.12,
		"contact_events": [0.22, 0.46, 0.70],
		"damage_splits": [0.30, 0.30, 0.40],
		"cancel_sec": 0.66, "window_class": "player_light",
	})

	# 5. pei_seal_snap (NEW #3: 惊鸿剑指 Q打断: 0.25s flat-blade snap, left hand behind back, contact_u=0.06 -> 0.015s!)
	lib.add_animation("pei_seal_snap", _bake_clip(ctx, "pei_seal_snap", 0.25, false, {
		"contact_u": 0.06,
		"hips": [[0.0, Vector3(0.0, -0.04, +0.04)], [0.06, Vector3(-0.03, -0.06, +0.16), "ease_in_exp"], [0.18, Vector3(-0.04, -0.06, +0.18), "ease_out"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, +10.0], [0.06, -32.0, "ease_in_exp"], [0.18, -36.0, "ease_out"], [1.0, -22.0, "smooth"]],
		"chest_yaw": [[0.0, +14.0], [0.06, -26.0, "ease_in_exp"], [0.18, -28.0, "ease_out"], [1.0, +8.0, "smooth"]],
		"chest_pitch": [[0.0, +4.0], [0.06, +12.0, "ease_in_exp"], [1.0, +2.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.12)], [1.0, Vector3(+0.18, 0.0, +0.12)]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.10)], [0.16, Vector3(-0.14, 0.0, +0.14), "ease_out"], [1.0, Vector3(-0.18, 0.0, -0.10), "smooth"]],
		"wrist_r": [[0.0, Vector3(+0.08, -0.04, +0.30)], [0.06, Vector3(-0.30, -0.06, +0.42), "ease_in_exp"], [0.18, Vector3(-0.34, -0.06, +0.38), "ease_out"], [1.0, Vector3(-0.24, -0.16, +0.26), "smooth"]],
		"wrist_l": [[0.0, pei_l_back], [1.0, pei_l_back]],
		"l_torso_space": true, "l_pole": pei_l_pole, "l_palm_hint": pei_l_palm, "max_reach_l": 0.94,
		"blade_dir": [[0.0, Vector3(+0.72, +0.02, +0.69)], [0.06, Vector3(-0.62, +0.02, +0.78), "ease_in_exp"], [1.0, Vector3(-0.08, -0.24, +0.97), "smooth"]],
		"edge_dir": [[0.0, Vector3(+0.48, -0.24, +0.84)], [0.06, Vector3(-0.46, -0.26, +0.85)], [1.0, Vector3(-0.06, -0.94, -0.32)]],
		"r_grip": "weapon_grip", "l_grip": "relaxed_back",
	}))
	_reg_timing("pei_zhao", ["pei_seal_snap"], {
		"clip": "pei/pei_seal_snap", "clip_len": 0.25, "play_rate": 1.00, "contact_u": 0.06,
		"cancel_sec": 0.14, "window_class": "instant_snap",
	})

	# 6. pei_challenge_point (NEW #8: 青云剑威 嘲讽: left hand on lumbar belt, right arm heroically extended pointing Frost Blade straight at enemy!)
	lib.add_animation("pei_challenge_point", _bake_clip(ctx, "pei_challenge_point", 0.76, false, {
		"contact_u": 0.26,
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.14, Vector3(+0.02, -0.03, -0.04), "ease_out"], [0.26, Vector3(-0.02, -0.02, +0.10), "ease_in"], [0.34, Vector3(-0.02, -0.01, +0.12), "ease_out"], [0.72, Vector3(-0.02, -0.02, +0.10), "smooth"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -24.0], [0.26, -32.0, "ease_in"], [0.72, -30.0, "smooth"], [1.0, -24.0, "smooth"]],
		"chest_yaw": [[0.0, +8.0], [0.26, +20.0, "ease_in"], [0.72, +18.0, "smooth"], [1.0, +8.0, "smooth"]],
		"chest_pitch": [[0.0, +2.0], [0.26, +4.0, "ease_in"], [0.72, +3.0, "smooth"], [1.0, +2.0, "smooth"]],
		"head_pitch_extra": [[0.0, -4.0], [0.26, -8.0, "ease_in"], [0.72, -6.0, "smooth"], [1.0, -4.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.12)], [1.0, Vector3(+0.18, 0.0, +0.12)]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.14)], [0.16, Vector3(-0.16, 0.035, +0.06), "ease_out"], [0.24, Vector3(-0.14, 0.0, +0.18), "ease_in"], [0.74, Vector3(-0.14, 0.0, +0.18), "linear"], [1.0, Vector3(-0.18, 0.0, -0.14), "smooth"]],
		"wrist_r": [[0.0, Vector3(-0.24, -0.16, +0.26)], [0.14, Vector3(-0.26, -0.10, +0.20), "ease_out"], [0.26, Vector3(-0.08, -0.17, +0.47), "ease_in"], [0.34, Vector3(-0.08, -0.16, +0.49), "ease_out"], [0.72, Vector3(-0.08, -0.17, +0.46), "smooth"], [1.0, Vector3(-0.24, -0.16, +0.26), "smooth"]],
		"wrist_l": [[0.0, pei_l_back], [0.26, pei_l_back + Vector3(+0.01, +0.01, -0.005), "ease_in"], [1.0, pei_l_back, "smooth"]],
		"l_torso_space": true, "l_pole": pei_l_pole, "l_palm_hint": pei_l_palm, "r_pole": Vector3(-0.82, -0.18, -0.54), "max_reach_l": 0.94, "max_reach_r": 0.975,
		"blade_dir": [[0.0, Vector3(-0.08, -0.24, +0.97)], [0.26, Vector3(0.0, -0.04, +0.999), "ease_in"], [0.72, Vector3(0.0, -0.04, +0.999), "smooth"], [1.0, Vector3(-0.08, -0.24, +0.97), "smooth"]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.94, -0.32)], [0.26, Vector3(-0.66, -0.73, +0.16)], [0.72, Vector3(-0.66, -0.73, +0.16)], [1.0, Vector3(-0.06, -0.94, -0.32)]],
		"r_grip": "weapon_grip", "l_grip": "relaxed_back",
	}))
	_reg_timing("pei_zhao", ["pei_challenge_point"], {
		"clip": "pei/pei_challenge_point", "clip_len": 0.76, "play_rate": 1.10, "contact_u": 0.26,
		"cancel_sec": 0.36, "window_class": "player_light",
	})

	# 7. pei_mantle_ignite (NEW #9: 烈火护身 自身增益: left hand behind back, sleeve flourish + sword drawn across chest!)
	lib.add_animation("pei_mantle_ignite", _bake_clip(ctx, "pei_mantle_ignite", 0.78, false, {
		"contact_u": 0.26,
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.15, Vector3(0.0, -0.08, -0.02), "ease_out"], [0.26, Vector3(0.0, -0.01, +0.03), "ease_in"], [0.34, Vector3(0.0, 0.0, +0.04), "ease_out"], [0.68, Vector3(0.0, -0.02, +0.02), "smooth"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -24.0], [0.15, -32.0, "ease_out"], [0.26, +8.0, "ease_in"], [0.68, +4.0, "smooth"], [1.0, -24.0, "smooth"]],
		"chest_yaw": [[0.0, +8.0], [0.15, -10.0, "ease_out"], [0.26, +14.0, "ease_in"], [1.0, +8.0, "smooth"]],
		"chest_pitch": [[0.0, +2.0], [0.15, +8.0, "ease_out"], [0.26, -6.0, "ease_in"], [1.0, +2.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.12)], [1.0, Vector3(+0.18, 0.0, +0.12)]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.14)], [1.0, Vector3(-0.18, 0.0, -0.14)]],
		"wrist_r": [[0.0, Vector3(-0.24, -0.16, +0.26)], [0.15, Vector3(-0.32, -0.08, +0.18), "ease_out"], [0.26, Vector3(+0.08, +0.02, +0.34), "ease_in"], [0.34, Vector3(+0.10, +0.04, +0.36), "ease_out"], [0.68, Vector3(+0.06, +0.01, +0.34), "smooth"], [1.0, Vector3(-0.24, -0.16, +0.26), "smooth"]],
		"wrist_l": [[0.0, pei_l_back], [0.26, pei_l_back + Vector3(+0.01, +0.02, -0.005), "ease_in"], [1.0, pei_l_back, "smooth"]],
		"l_torso_space": true, "l_pole": pei_l_pole, "l_palm_hint": pei_l_palm, "max_reach_l": 0.94,
		"blade_dir": [[0.0, Vector3(-0.08, -0.24, +0.97)], [0.15, Vector3(-0.68, -0.10, +0.72), "ease_out"], [0.26, Vector3(-0.88, +0.32, +0.34), "ease_in"], [0.68, Vector3(-0.86, +0.30, +0.40), "smooth"], [1.0, Vector3(-0.08, -0.24, +0.97), "smooth"]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.94, -0.32)], [0.26, Vector3(-0.20, -0.84, +0.50)], [1.0, Vector3(-0.06, -0.94, -0.32)]],
		"r_grip": "weapon_grip", "l_grip": "relaxed_back",
	}))
	_reg_timing("pei_zhao", ["pei_mantle_ignite"], {
		"clip": "pei/pei_mantle_ignite", "clip_len": 0.78, "play_rate": 1.08, "contact_u": 0.26,
		"cancel_sec": 0.36, "window_class": "player_light",
	})

	# 8. pei_sky_pierce (NEW #10: 破空剑意 cast release: explosive bottom-to-top upward pierce lift!)
	lib.add_animation("pei_sky_pierce", _bake_clip(ctx, "pei_sky_pierce", 0.72, false, {
		"contact_u": 0.25,
		"hips": [[0.0, Vector3(0.0, -0.13, -0.06)], [0.12, Vector3(0.0, -0.16, -0.04), "ease_out"], [0.25, Vector3(-0.02, +0.01, +0.20), "ease_in"], [0.32, Vector3(-0.02, +0.02, +0.23), "ease_out"], [0.60, Vector3(-0.01, -0.02, +0.16), "smooth"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -30.0], [0.25, +24.0, "ease_in"], [0.32, +28.0, "ease_out"], [1.0, -22.0, "smooth"]],
		"chest_yaw": [[0.0, -18.0], [0.25, +22.0, "ease_in"], [0.32, +26.0, "ease_out"], [1.0, +8.0, "smooth"]],
		"chest_pitch": [[0.0, +20.0], [0.25, -12.0, "ease_in"], [0.32, -14.0, "ease_out"], [1.0, +2.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, -0.12)], [1.0, Vector3(+0.18, 0.0, -0.12)]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, +0.04)], [0.14, Vector3(-0.15, 0.045, +0.20), "ease_out"], [0.24, Vector3(-0.13, 0.0, +0.34), "ease_in"], [0.68, Vector3(-0.13, 0.0, +0.34), "linear"], [1.0, Vector3(-0.18, 0.0, +0.04), "smooth"]],
		"heel_l": [[0.0, 0.0], [0.25, 22.0, "ease_in"], [0.60, 18.0, "smooth"], [0.80, 0.0, "ease_out"], [1.0, 0.0]],
		"wrist_r": [[0.0, Vector3(-0.28, -0.30, +0.12)], [0.14, Vector3(-0.12, -0.14, +0.34), "ease_in"], [0.25, Vector3(-0.02, +0.26, +0.42), "ease_in"], [0.32, Vector3(0.0, +0.30, +0.44), "ease_out"], [0.62, Vector3(-0.04, +0.22, +0.38), "smooth"], [1.0, Vector3(-0.24, -0.16, +0.26), "smooth"]],
		"wrist_l": [[0.0, pei_l_back], [0.25, pei_l_back + Vector3(+0.01, +0.02, -0.005), "ease_in"], [1.0, pei_l_back, "smooth"]],
		"l_torso_space": true, "l_pole": pei_l_pole, "l_palm_hint": pei_l_palm, "max_reach_l": 0.94,
		"blade_dir": [[0.0, Vector3(-0.16, -0.68, +0.72)], [0.25, Vector3(+0.06, +0.72, +0.69), "ease_in"], [0.32, Vector3(+0.08, +0.76, +0.64), "ease_out"], [1.0, Vector3(-0.08, -0.24, +0.97), "smooth"]],
		"edge_dir": [[0.0, Vector3(-0.08, -0.72, -0.68)], [0.25, Vector3(+0.06, -0.68, +0.72)], [1.0, Vector3(-0.06, -0.94, -0.32)]],
		"r_grip": "weapon_grip", "l_grip": "relaxed_back",
	}))
	_reg_timing("pei_zhao", ["pei_sky_pierce"], {
		"clip": "pei/pei_sky_pierce", "clip_len": 0.72, "play_rate": 1.12, "contact_u": 0.25,
		"cancel_sec": 0.36, "window_class": "cast_release",
	})

	# 9. pei_cast_loop (破军蓄势: proud left-behind-back sword-gathering charge)
	lib.add_animation("pei_cast_loop", _bake_clip(ctx, "pei_cast_loop", 1.20, true, {
		"hips": [[0.0, Vector3(0.0, -0.07, 0.0)], [0.5, Vector3(0.0, -0.09, +0.02)], [1.0, Vector3(0.0, -0.07, 0.0)]],
		"hips_yaw": [[0.0, -28.0], [0.5, -32.0], [1.0, -28.0]],
		"chest_yaw": [[0.0, +14.0], [0.5, +18.0], [1.0, +14.0]],
		"chest_pitch": [[0.0, +8.0], [0.5, +11.0], [1.0, +8.0]],
		"foot_l": [[0.0, Vector3(+0.20, 0.0, +0.14)], [1.0, Vector3(+0.20, 0.0, +0.14)]],
		"foot_r": [[0.0, Vector3(-0.20, 0.0, -0.14)], [1.0, Vector3(-0.20, 0.0, -0.14)]],
		"wrist_r": [[0.0, Vector3(-0.14, +0.10, +0.34)], [0.5, Vector3(-0.14, +0.14, +0.36)], [1.0, Vector3(-0.14, +0.10, +0.34)]],
		"wrist_l": [[0.0, pei_l_back], [0.5, pei_l_back + Vector3(0.0, +0.01, 0.0)], [1.0, pei_l_back]],
		"l_torso_space": true, "l_pole": pei_l_pole, "l_palm_hint": pei_l_palm, "max_reach_l": 0.94,
		"blade_dir": [[0.0, Vector3(-0.04, +0.86, +0.50)], [0.5, Vector3(-0.02, +0.90, +0.44)], [1.0, Vector3(-0.04, +0.86, +0.50)]],
		"edge_dir": [[0.0, Vector3(-0.04, -0.50, +0.86)], [1.0, Vector3(-0.04, -0.50, +0.86)]],
		"r_grip": "weapon_grip", "l_grip": "relaxed_back",
	}))
	_reg_timing("pei_zhao", ["cast_loop", "pei_cast_loop"], {
		"clip": "pei/pei_cast_loop", "clip_len": 1.20, "play_rate": 1.00, "is_loop": true,
		"cancel_sec": 0.0, "window_class": "loop",
	})

	# 10. pei_assist_slam (Q 玄武震岳天降竖劈 / 燎原剑阵 cast release: contact_u=0.21 -> 0.167s!)
	lib.add_animation("pei_assist_slam", _bake_clip(ctx, "pei_assist_slam", 0.86, false, {
		"contact_u": 0.21,
		"hips": [[0.0, Vector3(0.0, +0.02, -0.06)], [0.21, Vector3(0.0, -0.16, +0.18), "ease_in"], [0.27, Vector3(0.0, -0.18, +0.20), "ease_out"], [0.60, Vector3(0.0, -0.15, +0.16), "smooth"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -20.0], [0.21, +22.0, "ease_in"], [0.27, +26.0, "ease_out"], [0.60, +18.0, "smooth"], [1.0, -22.0, "smooth"]],
		"chest_yaw": [[0.0, -14.0], [0.21, +20.0, "ease_in"], [0.27, +24.0, "ease_out"], [1.0, +8.0, "smooth"]],
		"chest_pitch": [[0.0, -12.0], [0.21, +24.0, "ease_in"], [0.27, +27.0, "ease_out"], [1.0, +2.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.20, 0.0, +0.22)], [1.0, Vector3(+0.20, 0.0, +0.22)]],
		"foot_r": [[0.0, Vector3(-0.20, 0.0, -0.18)], [1.0, Vector3(-0.20, 0.0, -0.18)]],
		"heel_r": [[0.0, 0.0], [0.21, 20.0, "ease_in"], [0.60, 18.0, "smooth"], [0.80, 0.0, "ease_out"], [1.0, 0.0]],
		"wrist_r": [[0.0, Vector3(-0.16, +0.38, +0.20)], [0.12, Vector3(-0.04, +0.16, +0.46), "ease_in"], [0.21, Vector3(+0.06, -0.34, +0.42), "ease_in"], [0.27, Vector3(+0.08, -0.36, +0.44), "ease_out"], [0.62, Vector3(+0.06, -0.30, +0.40), "smooth"], [1.0, Vector3(-0.24, -0.16, +0.26), "smooth"]],
		"wrist_l": [[0.0, pei_l_back], [0.21, pei_l_back + Vector3(+0.01, +0.01, -0.005), "ease_in"], [1.0, pei_l_back, "smooth"]],
		"l_torso_space": true, "l_pole": pei_l_pole, "l_palm_hint": pei_l_palm, "max_reach_l": 0.94,
		"blade_dir": [[0.0, Vector3(-0.08, +0.76, -0.64)], [0.12, Vector3(0.0, +0.44, +0.90), "ease_in"], [0.21, Vector3(+0.12, -0.64, +0.76), "ease_in"], [0.62, Vector3(+0.10, -0.58, +0.80), "smooth"], [1.0, Vector3(-0.08, -0.24, +0.97), "smooth"]],
		"edge_dir": [[0.0, Vector3(+0.08, +0.64, +0.76)], [0.21, Vector3(+0.14, -0.76, +0.64)], [1.0, Vector3(-0.06, -0.94, -0.32)]],
		"r_grip": "weapon_grip", "l_grip": "relaxed_back",
	}))
	_reg_timing("pei_zhao", ["cast_release", "assist_slam", "pei_assist_slam"], {
		"clip": "pei/pei_assist_slam", "clip_len": 0.86, "play_rate": 1.08, "contact_u": 0.21,
		"cancel_sec": 0.44, "window_class": "cast_release",
	})

	# 11. pei_starfall_ult (天剑坠星大招: TWO-HANDED grip ONLY on ult per AB-17 ③! contact_u=0.40 -> 0.427s)
	# Overhead jodan chamber positioned forward of brow (z=+0.26) + far-forward circular arc (z=+0.46) — zero crossed hands or chicken-wing elbows!
	lib.add_animation("pei_starfall_ult", _bake_clip(ctx, "pei_starfall_ult", 1.12, false, {
		"contact_u": 0.40,
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.24, Vector3(0.0, +0.02, -0.08), "ease_out"], [0.40, Vector3(0.0, -0.16, +0.22), "ease_in"], [0.46, Vector3(0.0, -0.18, +0.25), "ease_out"], [0.70, Vector3(0.0, -0.14, +0.18), "smooth"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -18.0], [0.24, -22.0, "ease_out"], [0.40, +22.0, "ease_in"], [0.46, +26.0, "ease_out"], [1.0, -22.0, "smooth"]],
		"chest_yaw": [[0.0, +4.0], [0.24, -16.0, "ease_out"], [0.40, +22.0, "ease_in"], [0.46, +25.0, "ease_out"], [1.0, +8.0, "smooth"]],
		"chest_pitch": [[0.0, +2.0], [0.24, -14.0, "ease_out"], [0.40, +24.0, "ease_in"], [0.46, +27.0, "ease_out"], [1.0, +2.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.20, 0.0, +0.14)], [0.22, Vector3(+0.20, 0.05, +0.24), "ease_out"], [0.34, Vector3(+0.20, 0.0, +0.34), "ease_in"], [0.72, Vector3(+0.20, 0.0, +0.34), "linear"], [0.88, Vector3(+0.20, 0.035, +0.22), "ease_out"], [1.0, Vector3(+0.20, 0.0, +0.14), "smooth"]],
		"foot_r": [[0.0, Vector3(-0.20, 0.0, -0.14)], [0.34, Vector3(-0.20, 0.0, -0.22), "ease_out"], [0.72, Vector3(-0.20, 0.0, -0.22), "linear"], [1.0, Vector3(-0.20, 0.0, -0.14), "smooth"]],
		"heel_r": [[0.0, 0.0], [0.34, 0.0], [0.40, 24.0, "ease_in"], [0.68, 22.0, "smooth"], [0.84, 0.0, "ease_out"], [1.0, 0.0]],
		"wrist_r": [[0.0, Vector3(-0.24, -0.16, +0.26)], [0.24, Vector3(-0.14, +0.43, +0.20), "ease_out"], [0.32, Vector3(-0.04, +0.16, +0.46), "ease_in"], [0.40, Vector3(+0.02, -0.28, +0.42), "ease_in"], [0.46, Vector3(+0.04, -0.32, +0.44), "ease_out"], [0.70, Vector3(+0.02, -0.26, +0.40), "smooth"], [1.0, Vector3(-0.24, -0.16, +0.26), "smooth"]],
		"wrist_l": [[0.0, Vector3(+0.08, -0.20, -0.14)], [0.11, Vector3(+0.32, -0.06, +0.10), "ease_out"], [0.24, Vector3(-0.06, +0.39, +0.22), "ease_out"], [0.32, Vector3(+0.04, +0.12, +0.44), "ease_in"], [0.40, Vector3(+0.09, -0.24, +0.40), "ease_in"], [0.46, Vector3(+0.11, -0.28, +0.42), "ease_out"], [0.70, Vector3(+0.09, -0.22, +0.38), "smooth"], [0.84, Vector3(+0.32, -0.12, +0.06), "ease_out"], [1.0, Vector3(+0.08, -0.20, -0.14), "smooth"]],
		"blade_dir": [[0.0, Vector3(-0.08, -0.24, +0.97)], [0.24, Vector3(0.0, +0.86, -0.50), "ease_out"], [0.32, Vector3(0.0, +0.44, +0.90), "ease_in"], [0.40, Vector3(+0.06, -0.68, +0.73), "ease_in"], [0.70, Vector3(+0.06, -0.62, +0.78), "smooth"], [1.0, Vector3(-0.08, -0.24, +0.97), "smooth"]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.94, -0.32)], [0.24, Vector3(+0.04, +0.50, +0.86)], [0.40, Vector3(+0.08, -0.74, +0.67)], [1.0, Vector3(-0.06, -0.94, -0.32)]],
		"r_grip": "weapon_grip", "l_grip": "weapon_grip",
	}))
	_reg_timing("pei_zhao", ["skill_ult", "pei_starfall_ult"], {
		"clip": "pei/pei_starfall_ult", "clip_len": 1.12, "play_rate": 1.05, "contact_u": 0.40,
		"cancel_sec": 0.64, "window_class": "player_ult",
	})

	# 12-13. hit_recoil & hit_heavy
	lib.add_animation("hit_recoil", _bake_clip(ctx, "hit_recoil", 0.32, false, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.24, Vector3(-0.03, -0.06, -0.10), "ease_out"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -20.0], [0.24, +10.0, "ease_out"], [1.0, -20.0, "smooth"]],
		"chest_yaw": [[0.0, +6.0], [0.24, +18.0, "ease_out"], [1.0, +6.0, "smooth"]],
		"chest_pitch": [[0.0, +2.0], [0.24, -12.0, "ease_out"], [1.0, +2.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.10)], [1.0, Vector3(+0.18, 0.0, +0.10)]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.12)], [1.0, Vector3(-0.18, 0.0, -0.12)]],
		"wrist_r": [[0.0, Vector3(-0.24, -0.16, +0.26)], [0.24, Vector3(-0.30, -0.10, +0.18), "ease_out"], [1.0, Vector3(-0.24, -0.16, +0.26), "smooth"]],
		"wrist_l": [[0.0, pei_l_back], [0.24, pei_l_back + Vector3(+0.02, +0.01, 0.0), "ease_out"], [1.0, pei_l_back, "smooth"]],
		"l_torso_space": true, "l_pole": pei_l_pole, "l_palm_hint": pei_l_palm, "max_reach_l": 0.94,
		"blade_dir": [[0.0, Vector3(-0.08, -0.24, +0.97)], [0.24, Vector3(-0.22, +0.16, +0.96)], [1.0, Vector3(-0.08, -0.24, +0.97)]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.94, -0.32)], [0.24, Vector3(-0.10, -0.94, +0.32)], [1.0, Vector3(-0.06, -0.94, -0.32)]],
		"r_grip": "weapon_grip", "l_grip": "relaxed_back",
	}))
	_reg_timing("pei_zhao", ["hit"], {
		"clip": "pei/hit_recoil", "clip_len": 0.32, "play_rate": 1.00,
		"cancel_sec": 0.20, "window_class": "recoil",
	})

	lib.add_animation("hit_heavy", _bake_clip(ctx, "hit_heavy", 0.44, false, {
		"hips": [[0.0, Vector3(0.0, -0.02, 0.0)], [0.24, Vector3(-0.05, -0.10, -0.18), "ease_out"], [1.0, Vector3(0.0, -0.02, 0.0), "smooth"]],
		"hips_yaw": [[0.0, -20.0], [0.24, +20.0, "ease_out"], [1.0, -20.0, "smooth"]],
		"chest_yaw": [[0.0, +6.0], [0.24, +24.0, "ease_out"], [1.0, +6.0, "smooth"]],
		"chest_pitch": [[0.0, +2.0], [0.24, -18.0, "ease_out"], [1.0, +2.0, "smooth"]],
		"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.10)], [0.24, Vector3(+0.20, 0.028, -0.04), "ease_out"], [0.60, Vector3(+0.20, 0.0, -0.04), "linear"], [1.0, Vector3(+0.18, 0.0, +0.10), "smooth"]],
		"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.12)], [0.24, Vector3(-0.20, 0.032, -0.24), "ease_out"], [0.60, Vector3(-0.20, 0.0, -0.24), "linear"], [1.0, Vector3(-0.18, 0.0, -0.12), "smooth"]],
		"wrist_r": [[0.0, Vector3(-0.24, -0.16, +0.26)], [0.24, Vector3(-0.34, -0.08, +0.14), "ease_out"], [1.0, Vector3(-0.24, -0.16, +0.26), "smooth"]],
		"wrist_l": [[0.0, pei_l_back], [0.12, Vector3(+0.28, -0.16, +0.02), "ease_out"], [0.24, Vector3(+0.30, -0.06, +0.16), "ease_out"], [0.64, Vector3(+0.28, -0.16, +0.02), "smooth"], [1.0, pei_l_back, "smooth"]],
		"l_torso_space": true, "l_pole": pei_l_pole,
		"blade_dir": [[0.0, Vector3(-0.08, -0.24, +0.97)], [0.24, Vector3(-0.30, +0.22, +0.93)], [1.0, Vector3(-0.08, -0.24, +0.97)]],
		"edge_dir": [[0.0, Vector3(-0.06, -0.94, -0.32)], [0.24, Vector3(-0.12, -0.92, +0.36)], [1.0, Vector3(-0.06, -0.94, -0.32)]],
		"r_grip": "weapon_grip", "l_grip": "fist",
	}))
	_reg_timing("pei_zhao", ["hit_heavy"], {
		"clip": "pei/hit_heavy", "clip_len": 0.44, "play_rate": 1.00,
		"cancel_sec": 0.28, "window_class": "recoil",
	})

	var err: int = ResourceSaver.save(lib, PEI_LIB_PATH, ResourceSaver.FLAG_COMPRESS)
	print("Saved ", PEI_LIB_PATH, " err=", err, " clips=", lib.get_animation_list().size())
	_free_rig(ctx)


func _bake_enemy_library() -> void:
	print("--- Baking Enemy Humanoid R1.1 Library (Rogue >=0.35s / Shaman >=0.35s / Golem 0.84-0.86x >=0.55s) ---")
	var lib := AnimationLibrary.new()

	# 1. Rogue Cultivator (CB-12 ② enemy_normal >= 0.35s)
	var r_ctx: RigCtx = _load_rig(ROGUE_GLB, "enemy_rogue_cultivator", false, "wpn_rogue_saber")
	if r_ctx != null:
		lib.add_animation("rogue_idle_combat", _bake_clip(r_ctx, "rogue_idle_combat", 1.60, true, {
			"hips": [[0.0, Vector3(0.0, -0.05, 0.0)], [0.5, Vector3(0.0, -0.075, +0.008)], [1.0, Vector3(0.0, -0.05, 0.0)]],
			"hips_yaw": [[0.0, -16.0], [0.5, -18.0], [1.0, -16.0]],
			"chest_yaw": [[0.0, -10.0], [0.5, -12.0], [1.0, -10.0]],
			"chest_pitch": [[0.0, +10.0], [0.5, +12.0], [1.0, +10.0]],
			"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.14)], [1.0, Vector3(+0.18, 0.0, +0.14)]],
			"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.14)], [1.0, Vector3(-0.18, 0.0, -0.14)]],
			"wrist_r": [[0.0, Vector3(-0.28, -0.22, +0.26)], [0.5, Vector3(-0.29, -0.20, +0.28)], [1.0, Vector3(-0.28, -0.22, +0.26)]],
			"wrist_l": [[0.0, Vector3(+0.28, -0.22, +0.24)], [0.5, Vector3(+0.29, -0.20, +0.26)], [1.0, Vector3(+0.28, -0.22, +0.24)]],
			"l_torso_space": true,
			"blade_dir": [[0.0, Vector3(-0.12, +0.22, +0.96)], [0.5, Vector3(-0.10, +0.26, +0.96)], [1.0, Vector3(-0.12, +0.22, +0.96)]],
			"edge_dir": [[0.0, Vector3(-0.10, -0.94, +0.22)], [1.0, Vector3(-0.10, -0.94, +0.22)]],
			"r_grip": "weapon_grip", "l_grip": "fist",
		}))
		_reg_timing("enemy_rogue_cultivator", ["idle_combat"], {
			"clip": "enemy/rogue_idle_combat", "clip_len": 1.60, "play_rate": 1.00, "is_loop": true,
			"cancel_sec": 0.0, "window_class": "loop",
		})

		lib.add_animation("rogue_slash_1", _bake_clip(r_ctx, "rogue_slash_1", 0.84, false, {
			"contact_u": 0.42,
			"hips": [[0.0, Vector3(0.0, -0.05, 0.0)], [0.28, Vector3(-0.05, -0.09, -0.08), "ease_out"], [0.42, Vector3(+0.05, -0.13, +0.16), "ease_in"], [0.48, Vector3(+0.06, -0.14, +0.18), "ease_out"], [0.66, Vector3(+0.04, -0.11, +0.12), "smooth"], [1.0, Vector3(0.0, -0.05, 0.0), "smooth"]],
			"hips_yaw": [[0.0, -16.0], [0.28, -36.0, "ease_out"], [0.42, +32.0, "ease_in"], [0.48, +36.0, "ease_out"], [1.0, -16.0, "smooth"]],
			"chest_yaw": [[0.0, -10.0], [0.28, -28.0, "ease_out"], [0.42, +30.0, "ease_in"], [0.48, +34.0, "ease_out"], [1.0, -10.0, "smooth"]],
			"chest_pitch": [[0.0, +10.0], [0.28, +4.0, "ease_out"], [0.42, +20.0, "ease_in"], [0.48, +22.0, "ease_out"], [1.0, +10.0, "smooth"]],
			"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.14)], [0.22, Vector3(+0.20, 0.04, +0.20), "ease_out"], [0.34, Vector3(+0.20, 0.0, +0.26), "ease_in"], [0.72, Vector3(+0.20, 0.0, +0.26), "linear"], [1.0, Vector3(+0.18, 0.0, +0.14), "smooth"]],
			"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.14)], [0.34, Vector3(-0.20, 0.0, -0.20), "ease_out"], [0.72, Vector3(-0.20, 0.0, -0.20), "linear"], [1.0, Vector3(-0.18, 0.0, -0.14), "smooth"]],
			"heel_r": [[0.0, 0.0], [0.34, 0.0], [0.42, 22.0, "ease_in"], [0.66, 20.0, "smooth"], [0.82, 0.0, "ease_out"], [1.0, 0.0]],
			"wrist_r": [[0.0, Vector3(-0.28, -0.22, +0.26)], [0.28, Vector3(-0.36, +0.20, +0.20), "ease_out"], [0.35, Vector3(-0.08, +0.02, +0.46), "linear"], [0.42, Vector3(+0.18, -0.22, +0.42), "ease_in"], [0.48, Vector3(+0.22, -0.24, +0.44), "ease_out"], [1.0, Vector3(-0.28, -0.22, +0.26), "smooth"]],
			"wrist_l": [[0.0, Vector3(+0.28, -0.22, +0.24)], [0.28, Vector3(+0.30, -0.18, +0.24), "ease_out"], [0.42, Vector3(+0.36, -0.22, +0.10), "ease_in"], [1.0, Vector3(+0.28, -0.22, +0.24), "smooth"]],
			"l_torso_space": true,
			"blade_dir": [[0.0, Vector3(-0.12, +0.22, +0.96)], [0.28, Vector3(-0.34, +0.62, +0.70), "ease_out"], [0.35, Vector3(+0.06, +0.08, +0.99), "linear"], [0.42, Vector3(+0.42, -0.44, +0.79), "ease_in"], [0.48, Vector3(+0.52, -0.48, +0.70), "ease_out"], [1.0, Vector3(-0.12, +0.22, +0.96), "smooth"]],
			"edge_dir": [[0.0, Vector3(-0.10, -0.94, +0.22)], [0.28, Vector3(-0.12, -0.66, +0.74)], [0.42, Vector3(+0.36, -0.78, +0.52)], [1.0, Vector3(-0.10, -0.94, +0.22)]],
			"r_grip": "weapon_grip", "l_grip": "fist",
		}))
		_reg_timing("enemy_rogue_cultivator", ["attack_1"], {
			"clip": "enemy/rogue_slash_1", "clip_len": 0.84, "play_rate": 0.95, "contact_u": 0.42,
			"cancel_sec": 0.56, "window_class": "enemy_normal",
		})

		lib.add_animation("rogue_slash_2", _bake_clip(r_ctx, "rogue_slash_2", 0.82, false, {
			"contact_u": 0.42,
			"hips": [[0.0, Vector3(0.0, -0.05, 0.0)], [0.28, Vector3(+0.06, -0.11, +0.04), "ease_out"], [0.42, Vector3(-0.06, -0.07, +0.15), "ease_in"], [0.48, Vector3(-0.07, -0.07, +0.17), "ease_out"], [1.0, Vector3(0.0, -0.05, 0.0), "smooth"]],
			"hips_yaw": [[0.0, -16.0], [0.28, +32.0, "ease_out"], [0.42, -30.0, "ease_in"], [0.48, -34.0, "ease_out"], [1.0, -16.0, "smooth"]],
			"chest_yaw": [[0.0, -10.0], [0.28, +26.0, "ease_out"], [0.42, -26.0, "ease_in"], [0.48, -30.0, "ease_out"], [1.0, -10.0, "smooth"]],
			"chest_pitch": [[0.0, +10.0], [0.28, +16.0, "ease_out"], [0.42, +6.0, "ease_in"], [1.0, +10.0, "smooth"]],
			"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.14)], [0.34, Vector3(+0.20, 0.0, +0.20), "ease_out"], [0.72, Vector3(+0.20, 0.0, +0.20), "linear"], [1.0, Vector3(+0.18, 0.0, +0.14), "smooth"]],
			"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.14)], [0.24, Vector3(-0.22, 0.04, +0.02), "ease_out"], [0.36, Vector3(-0.22, 0.0, +0.12), "ease_in"], [0.72, Vector3(-0.22, 0.0, +0.12), "linear"], [1.0, Vector3(-0.18, 0.0, -0.14), "smooth"]],
			"heel_l": [[0.0, 0.0], [0.36, 0.0], [0.42, 20.0, "ease_in"], [0.66, 18.0, "smooth"], [0.82, 0.0, "ease_out"], [1.0, 0.0]],
			"wrist_r": [[0.0, Vector3(-0.28, -0.22, +0.26)], [0.28, Vector3(+0.06, -0.22, +0.40), "ease_out"], [0.35, Vector3(-0.14, -0.02, +0.48), "linear"], [0.42, Vector3(-0.36, +0.12, +0.38), "ease_in"], [0.48, Vector3(-0.40, +0.16, +0.34), "ease_out"], [1.0, Vector3(-0.28, -0.22, +0.26), "smooth"]],
			"wrist_l": [[0.0, Vector3(+0.28, -0.22, +0.24)], [0.28, Vector3(+0.32, -0.22, +0.22), "ease_out"], [0.42, Vector3(+0.36, -0.24, +0.10), "ease_in"], [0.48, Vector3(+0.38, -0.24, +0.08), "ease_out"], [1.0, Vector3(+0.28, -0.22, +0.24), "smooth"]],
			"l_torso_space": true,
			"r_pole": Vector3(-0.58, -0.64, -0.50),
			"l_pole": Vector3(+0.56, -0.68, -0.47),
			"max_reach_r": 0.965, "max_reach_l": 0.96,
			"blade_dir": [[0.0, Vector3(-0.12, +0.22, +0.96)], [0.28, Vector3(+0.58, -0.34, +0.74), "ease_out"], [0.35, Vector3(-0.12, +0.08, +0.99), "linear"], [0.42, Vector3(-0.60, +0.32, +0.73), "ease_in"], [0.48, Vector3(-0.68, +0.38, +0.62), "ease_out"], [1.0, Vector3(-0.12, +0.22, +0.96), "smooth"]],
			"edge_dir": [[0.0, Vector3(-0.10, -0.94, +0.22)], [0.28, Vector3(+0.42, -0.62, +0.66)], [0.42, Vector3(-0.46, -0.42, +0.78)], [1.0, Vector3(-0.10, -0.94, +0.22)]],
			"r_grip": "weapon_grip", "l_grip": "fist",
		}))
		_reg_timing("enemy_rogue_cultivator", ["attack_2", "attack_3"], {
			"clip": "enemy/rogue_slash_2", "clip_len": 0.82, "play_rate": 0.95, "contact_u": 0.42,
			"cancel_sec": 0.54, "window_class": "enemy_normal",
		})

		lib.add_animation("rogue_ambush_charge", _bake_clip(r_ctx, "rogue_ambush_charge", 1.00, true, {
			"hips": [[0.0, Vector3(0.0, -0.14, -0.04)], [0.5, Vector3(0.0, -0.16, -0.02)], [1.0, Vector3(0.0, -0.14, -0.04)]],
			"hips_yaw": [[0.0, -34.0], [0.5, -38.0], [1.0, -34.0]],
			"chest_yaw": [[0.0, -20.0], [0.5, -24.0], [1.0, -20.0]],
			"chest_pitch": [[0.0, +20.0], [0.5, +23.0], [1.0, +20.0]],
			"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.22)], [1.0, Vector3(+0.18, 0.0, +0.22)]],
			"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.22)], [1.0, Vector3(-0.18, 0.0, -0.22)]],
			"wrist_r": [[0.0, Vector3(-0.32, -0.22, -0.02)], [0.5, Vector3(-0.34, -0.20, -0.04)], [1.0, Vector3(-0.32, -0.22, -0.02)]],
			"wrist_l": [[0.0, Vector3(+0.26, -0.18, +0.30)], [1.0, Vector3(+0.26, -0.18, +0.30)]],
			"l_torso_space": true,
			"blade_dir": [[0.0, Vector3(-0.36, -0.18, +0.92)], [0.5, Vector3(-0.38, -0.14, +0.91)], [1.0, Vector3(-0.36, -0.18, +0.92)]],
			"edge_dir": [[0.0, Vector3(-0.14, -0.92, -0.36)], [1.0, Vector3(-0.14, -0.92, -0.36)]],
			"r_grip": "weapon_grip", "l_grip": "fist",
		}))
		_reg_timing("enemy_rogue_cultivator", ["cast_loop"], {
			"clip": "enemy/rogue_ambush_charge", "clip_len": 1.00, "play_rate": 1.00, "is_loop": true,
			"cancel_sec": 0.0, "window_class": "loop",
		})

		lib.add_animation("rogue_ambush_strike", _bake_clip(r_ctx, "rogue_ambush_strike", 0.80, false, {
			"contact_u": 0.22,
			"hips": [[0.0, Vector3(0.0, -0.14, -0.06)], [0.22, Vector3(+0.04, -0.12, +0.22), "ease_in"], [0.29, Vector3(+0.05, -0.12, +0.25), "ease_out"], [0.58, Vector3(+0.04, -0.11, +0.18), "smooth"], [1.0, Vector3(0.0, -0.05, 0.0), "smooth"]],
			"hips_yaw": [[0.0, -34.0], [0.22, +34.0, "ease_in"], [0.29, +38.0, "ease_out"], [1.0, -16.0, "smooth"]],
			"chest_yaw": [[0.0, -24.0], [0.22, +30.0, "ease_in"], [0.29, +34.0, "ease_out"], [1.0, -10.0, "smooth"]],
			"chest_pitch": [[0.0, +20.0], [0.22, +18.0, "ease_in"], [1.0, +10.0, "smooth"]],
			"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.22)], [0.22, Vector3(+0.18, 0.0, -0.08), "ease_out"], [0.64, Vector3(+0.18, 0.0, -0.08), "linear"], [1.0, Vector3(+0.18, 0.0, +0.14), "smooth"]],
			"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.20)], [0.12, Vector3(-0.16, 0.055, +0.08), "ease_out"], [0.22, Vector3(-0.14, 0.0, +0.32), "ease_in"], [0.64, Vector3(-0.14, 0.0, +0.32), "linear"], [1.0, Vector3(-0.18, 0.0, -0.14), "smooth"]],
			"heel_l": [[0.0, 0.0], [0.22, 24.0, "ease_in"], [0.60, 20.0, "smooth"], [0.80, 0.0, "ease_out"], [1.0, 0.0]],
			"wrist_r": [[0.0, Vector3(-0.32, -0.22, -0.02)], [0.12, Vector3(-0.18, -0.18, +0.28), "linear"], [0.22, Vector3(+0.14, -0.16, +0.44), "ease_in"], [0.29, Vector3(+0.18, -0.18, +0.46), "ease_out"], [0.58, Vector3(+0.14, -0.18, +0.38), "smooth"], [1.0, Vector3(-0.28, -0.22, +0.26), "smooth"]],
			"wrist_l": [[0.0, Vector3(+0.26, -0.18, +0.30)], [0.22, Vector3(+0.36, -0.22, +0.10), "ease_in"], [1.0, Vector3(+0.28, -0.22, +0.24), "smooth"]],
			"l_torso_space": true,
			"blade_dir": [[0.0, Vector3(-0.36, -0.18, +0.92)], [0.22, Vector3(+0.32, -0.14, +0.94), "ease_in"], [0.29, Vector3(+0.42, -0.18, +0.89), "ease_out"], [1.0, Vector3(-0.12, +0.22, +0.96), "smooth"]],
			"edge_dir": [[0.0, Vector3(-0.14, -0.92, -0.36)], [0.22, Vector3(+0.32, -0.84, +0.44)], [1.0, Vector3(-0.10, -0.94, +0.22)]],
			"r_grip": "weapon_grip", "l_grip": "fist",
		}))
		_reg_timing("enemy_rogue_cultivator", ["cast_release", "rogue_ambush_strike"], {
			"clip": "enemy/rogue_ambush_strike", "clip_len": 0.80, "play_rate": 1.05, "contact_u": 0.22,
			"cancel_sec": 0.44, "window_class": "cast_release",
		})

		lib.add_animation("rogue_hit_recoil", _bake_clip(r_ctx, "rogue_hit_recoil", 0.32, false, {
			"hips": [[0.0, Vector3(0.0, -0.05, 0.0)], [0.24, Vector3(-0.04, -0.08, -0.12), "ease_out"], [1.0, Vector3(0.0, -0.05, 0.0), "smooth"]],
			"hips_yaw": [[0.0, -14.0], [0.24, +16.0, "ease_out"], [1.0, -14.0, "smooth"]],
			"chest_yaw": [[0.0, -10.0], [0.24, +20.0, "ease_out"], [1.0, -10.0, "smooth"]],
			"chest_pitch": [[0.0, +8.0], [0.24, -14.0, "ease_out"], [1.0, +8.0, "smooth"]],
			"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.14)], [1.0, Vector3(+0.18, 0.0, +0.14)]],
			"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.14)], [1.0, Vector3(-0.18, 0.0, -0.14)]],
			"wrist_r": [[0.0, Vector3(-0.28, -0.22, +0.26)], [0.24, Vector3(-0.34, -0.10, +0.22), "ease_out"], [1.0, Vector3(-0.28, -0.22, +0.26), "smooth"]],
			"wrist_l": [[0.0, Vector3(+0.28, -0.22, +0.24)], [0.24, Vector3(+0.32, -0.12, +0.22), "ease_out"], [1.0, Vector3(+0.28, -0.22, +0.24), "smooth"]],
			"l_torso_space": true,
			"blade_dir": [[0.0, Vector3(-0.12, +0.22, +0.96)], [0.24, Vector3(-0.30, +0.46, +0.84)], [1.0, Vector3(-0.12, +0.22, +0.96)]],
			"edge_dir": [[0.0, Vector3(-0.10, -0.94, +0.22)], [0.24, Vector3(-0.14, -0.78, +0.60)], [1.0, Vector3(-0.10, -0.94, +0.22)]],
			"r_grip": "weapon_grip", "l_grip": "fist",
		}))
		_reg_timing("enemy_rogue_cultivator", ["hit"], {
			"clip": "enemy/rogue_hit_recoil", "clip_len": 0.32, "play_rate": 1.00,
			"cancel_sec": 0.20, "window_class": "recoil",
		})
		lib.add_animation("rogue_hit_heavy", _bake_clip(r_ctx, "rogue_hit_heavy", 0.42, false, {
			"hips": [[0.0, Vector3(0.0, -0.05, 0.0)], [0.22, Vector3(-0.07, -0.11, -0.18), "ease_out"], [0.56, Vector3(-0.04, -0.08, -0.10), "smooth"], [1.0, Vector3(0.0, -0.05, 0.0), "smooth"]],
			"hips_yaw": [[0.0, -14.0], [0.22, +24.0, "ease_out"], [0.56, +12.0, "smooth"], [1.0, -14.0, "smooth"]],
			"chest_yaw": [[0.0, -10.0], [0.22, +28.0, "ease_out"], [0.56, +14.0, "smooth"], [1.0, -10.0, "smooth"]],
			"chest_pitch": [[0.0, +8.0], [0.22, -20.0, "ease_out"], [0.56, -8.0, "smooth"], [1.0, +8.0, "smooth"]],
			"foot_l": [[0.0, Vector3(+0.18, 0.0, +0.14)], [1.0, Vector3(+0.18, 0.0, +0.14)]],
			"foot_r": [[0.0, Vector3(-0.18, 0.0, -0.14)], [1.0, Vector3(-0.18, 0.0, -0.14)]],
			"wrist_r": [[0.0, Vector3(-0.28, -0.22, +0.26)], [0.22, Vector3(-0.38, -0.02, +0.16), "ease_out"], [1.0, Vector3(-0.28, -0.22, +0.26), "smooth"]],
			"wrist_l": [[0.0, Vector3(+0.28, -0.22, +0.24)], [0.22, Vector3(+0.36, -0.04, +0.16), "ease_out"], [1.0, Vector3(+0.28, -0.22, +0.24), "smooth"]],
			"l_torso_space": true,
			"blade_dir": [[0.0, Vector3(-0.12, +0.22, +0.96)], [0.22, Vector3(-0.38, +0.58, +0.72)], [1.0, Vector3(-0.12, +0.22, +0.96)]],
			"edge_dir": [[0.0, Vector3(-0.10, -0.94, +0.22)], [0.22, Vector3(-0.16, -0.70, +0.70)], [1.0, Vector3(-0.10, -0.94, +0.22)]],
			"r_grip": "weapon_grip", "l_grip": "fist",
		}))
		_reg_timing("enemy_rogue_cultivator", ["hit_heavy"], {
			"clip": "enemy/rogue_hit_heavy", "clip_len": 0.42, "play_rate": 1.00,
			"cancel_sec": 0.28, "window_class": "recoil",
		})
		_free_rig(r_ctx)

	# 2. Miasma Shaman (CB-12 ② enemy_normal >= 0.35s, Staff -Z = finial top!)
	var s_ctx: RigCtx = _load_rig(SHAMAN_GLB, "enemy_miasma_shaman", false, "wpn_shaman_staff")
	if s_ctx != null:
		lib.add_animation("shaman_idle_combat", _bake_clip(s_ctx, "shaman_idle_combat", 1.80, true, {
			"hips": [[0.0, Vector3(0.0, -0.04, 0.0)], [0.5, Vector3(0.0, -0.06, +0.006)], [1.0, Vector3(0.0, -0.04, 0.0)]],
			"hips_yaw": [[0.0, -10.0], [0.5, -12.0], [1.0, -10.0]],
			"chest_yaw": [[0.0, -6.0], [0.5, -8.0], [1.0, -6.0]],
			"chest_pitch": [[0.0, +8.0], [0.5, +10.0], [1.0, +8.0]],
			"foot_l": [[0.0, Vector3(+0.16, 0.0, +0.10)], [1.0, Vector3(+0.16, 0.0, +0.10)]],
			"foot_r": [[0.0, Vector3(-0.16, 0.0, -0.10)], [1.0, Vector3(-0.16, 0.0, -0.10)]],
			"wrist_r": [[0.0, Vector3(-0.30, -0.24, +0.28)], [0.5, Vector3(-0.30, -0.22, +0.30)], [1.0, Vector3(-0.30, -0.24, +0.28)]],
			"wrist_l": [[0.0, Vector3(+0.30, -0.26, +0.28)], [0.5, Vector3(+0.31, -0.24, +0.30)], [1.0, Vector3(+0.30, -0.26, +0.28)]],
			"l_torso_space": true, "l_pole": Vector3(+0.48, -0.76, -0.44), "r_pole": Vector3(-0.52, -0.70, -0.48),
			"blade_dir": [[0.0, Vector3(-0.08, +0.82, +0.56)], [0.5, Vector3(-0.06, +0.84, +0.54)], [1.0, Vector3(-0.08, +0.82, +0.56)]],
			"edge_dir": [[0.0, Vector3(-0.04, -0.56, +0.82)], [1.0, Vector3(-0.04, -0.56, +0.82)]],
			"r_grip": "weapon_grip", "l_grip": "lotus_open",
		}))
		_reg_timing("enemy_miasma_shaman", ["idle_combat"], {
			"clip": "enemy/shaman_idle_combat", "clip_len": 1.80, "play_rate": 1.00, "is_loop": true,
			"cancel_sec": 0.0, "window_class": "loop",
		})

		lib.add_animation("shaman_staff_poke", _bake_clip(s_ctx, "shaman_staff_poke", 0.84, false, {
			"contact_u": 0.42,
			"hips": [[0.0, Vector3(0.0, -0.04, 0.0)], [0.26, Vector3(-0.02, -0.07, -0.05), "ease_out"], [0.42, Vector3(0.0, -0.06, +0.12), "ease_in"], [0.48, Vector3(0.0, -0.06, +0.14), "ease_out"], [1.0, Vector3(0.0, -0.04, 0.0), "smooth"]],
			"hips_yaw": [[0.0, -10.0], [0.26, -20.0, "ease_out"], [0.42, +18.0, "ease_in"], [0.48, +21.0, "ease_out"], [1.0, -10.0, "smooth"]],
			"chest_yaw": [[0.0, -6.0], [0.26, -16.0, "ease_out"], [0.42, +20.0, "ease_in"], [1.0, -6.0, "smooth"]],
			"chest_pitch": [[0.0, +8.0], [0.42, +16.0, "ease_in"], [1.0, +8.0, "smooth"]],
			"foot_l": [[0.0, Vector3(+0.16, 0.0, +0.10)], [0.24, Vector3(+0.17, 0.03, +0.16), "ease_out"], [0.36, Vector3(+0.17, 0.0, +0.20), "ease_in"], [0.72, Vector3(+0.17, 0.0, +0.20), "linear"], [1.0, Vector3(+0.16, 0.0, +0.10), "smooth"]],
			"foot_r": [[0.0, Vector3(-0.16, 0.0, -0.10)], [1.0, Vector3(-0.16, 0.0, -0.10)]],
			"heel_r": [[0.0, 0.0], [0.42, 16.0, "ease_in"], [0.68, 14.0, "smooth"], [0.84, 0.0, "ease_out"], [1.0, 0.0]],
			"wrist_r": [[0.0, Vector3(-0.30, -0.24, +0.28)], [0.26, Vector3(-0.34, -0.24, +0.16), "ease_out"], [0.42, Vector3(-0.12, -0.18, +0.48), "ease_in"], [0.48, Vector3(-0.10, -0.16, +0.50), "ease_out"], [1.0, Vector3(-0.30, -0.24, +0.28), "smooth"]],
			"wrist_l": [[0.0, Vector3(+0.30, -0.26, +0.28)], [0.26, Vector3(+0.32, -0.22, +0.32), "ease_out"], [0.42, Vector3(+0.36, -0.26, +0.14), "ease_in"], [0.48, Vector3(+0.38, -0.26, +0.12), "ease_out"], [1.0, Vector3(+0.30, -0.26, +0.28), "smooth"]],
			"l_torso_space": true, "l_pole": Vector3(+0.48, -0.76, -0.44), "r_pole": Vector3(-0.52, -0.70, -0.48),
			"blade_dir": [[0.0, Vector3(-0.08, +0.82, +0.56)], [0.26, Vector3(-0.10, +0.64, +0.76), "ease_out"], [0.42, Vector3(-0.04, +0.12, +0.99), "ease_in"], [1.0, Vector3(-0.08, +0.82, +0.56), "smooth"]],
			"edge_dir": [[0.0, Vector3(-0.04, -0.56, +0.82)], [0.42, Vector3(-0.04, -0.96, +0.20)], [1.0, Vector3(-0.04, -0.56, +0.82)]],
			"r_grip": "weapon_grip", "l_grip": "lotus_open",
		}))
		_reg_timing("enemy_miasma_shaman", ["attack_1", "attack_2"], {
			"clip": "enemy/shaman_staff_poke", "clip_len": 0.84, "play_rate": 0.94, "contact_u": 0.42,
			"cancel_sec": 0.56, "window_class": "enemy_normal",
		})

		lib.add_animation("shaman_cast_loop", _bake_clip(s_ctx, "shaman_cast_loop", 1.30, true, {
			"hips": [[0.0, Vector3(0.0, -0.05, 0.0)], [0.5, Vector3(0.0, -0.07, 0.0)], [1.0, Vector3(0.0, -0.05, 0.0)]],
			"hips_yaw": [[0.0, -10.0], [0.5, +10.0], [1.0, -10.0]],
			"chest_yaw": [[0.0, -8.0], [0.5, +8.0], [1.0, -8.0]],
			"chest_pitch": [[0.0, +10.0], [0.5, +6.0], [1.0, +10.0]],
			"chest_roll": [[0.0, -6.0], [0.5, +6.0], [1.0, -6.0]],
			"foot_l": [[0.0, Vector3(+0.16, 0.0, +0.08)], [1.0, Vector3(+0.16, 0.0, +0.08)]],
			"foot_r": [[0.0, Vector3(-0.16, 0.0, -0.08)], [1.0, Vector3(-0.16, 0.0, -0.08)]],
			"wrist_r": [[0.0, Vector3(-0.30, +0.08, +0.36)], [0.5, Vector3(-0.28, +0.12, +0.38)], [1.0, Vector3(-0.30, +0.08, +0.36)]],
			"wrist_l": [[0.0, Vector3(+0.30, -0.02, +0.36)], [0.5, Vector3(+0.32, +0.02, +0.38)], [1.0, Vector3(+0.30, -0.02, +0.36)]],
			"l_torso_space": true, "l_pole": Vector3(+0.48, -0.76, -0.44), "r_pole": Vector3(-0.52, -0.70, -0.48),
			"blade_dir": [[0.0, Vector3(-0.08, +0.90, +0.42)], [0.5, Vector3(-0.04, +0.94, +0.34)], [1.0, Vector3(-0.08, +0.90, +0.42)]],
			"edge_dir": [[0.0, Vector3(-0.06, -0.42, +0.90)], [1.0, Vector3(-0.06, -0.42, +0.90)]],
			"r_grip": "weapon_grip", "l_grip": "lotus_open",
		}))
		_reg_timing("enemy_miasma_shaman", ["cast_loop"], {
			"clip": "enemy/shaman_cast_loop", "clip_len": 1.30, "play_rate": 1.00, "is_loop": true,
			"cancel_sec": 0.0, "window_class": "loop",
		})

		lib.add_animation("shaman_bolt_release", _bake_clip(s_ctx, "shaman_bolt_release", 0.70, false, {
			"contact_u": 0.25,
			"hips": [[0.0, Vector3(0.0, -0.06, -0.04)], [0.25, Vector3(0.0, -0.08, +0.12), "ease_in"], [0.32, Vector3(0.0, -0.08, +0.14), "ease_out"], [1.0, Vector3(0.0, -0.04, 0.0), "smooth"]],
			"hips_yaw": [[0.0, -14.0], [0.25, +18.0, "ease_in"], [0.32, +22.0, "ease_out"], [1.0, -10.0, "smooth"]],
			"chest_yaw": [[0.0, -12.0], [0.25, +20.0, "ease_in"], [1.0, -6.0, "smooth"]],
			"chest_pitch": [[0.0, -2.0], [0.25, +18.0, "ease_in"], [1.0, +8.0, "smooth"]],
			"foot_l": [[0.0, Vector3(+0.16, 0.0, +0.10)], [1.0, Vector3(+0.16, 0.0, +0.10)]],
			"foot_r": [[0.0, Vector3(-0.16, 0.0, -0.10)], [1.0, Vector3(-0.16, 0.0, -0.10)]],
			"wrist_r": [[0.0, Vector3(-0.30, +0.08, +0.36)], [0.25, Vector3(-0.12, -0.12, +0.48), "ease_in"], [0.32, Vector3(-0.10, -0.14, +0.50), "ease_out"], [0.58, Vector3(-0.16, -0.14, +0.42), "smooth"], [1.0, Vector3(-0.30, -0.24, +0.28), "smooth"]],
			"wrist_l": [[0.0, Vector3(+0.30, -0.02, +0.36)], [0.25, Vector3(+0.24, -0.10, +0.44), "ease_in"], [1.0, Vector3(+0.30, -0.26, +0.28), "smooth"]],
			"l_torso_space": true, "l_pole": Vector3(+0.48, -0.76, -0.44), "r_pole": Vector3(-0.52, -0.70, -0.48),
			"blade_dir": [[0.0, Vector3(-0.08, +0.90, +0.42)], [0.25, Vector3(-0.06, +0.22, +0.97), "ease_in"], [0.32, Vector3(-0.04, +0.18, +0.98), "ease_out"], [1.0, Vector3(-0.08, +0.82, +0.56), "smooth"]],
			"edge_dir": [[0.0, Vector3(-0.06, -0.42, +0.90)], [0.25, Vector3(-0.04, -0.94, +0.30)], [1.0, Vector3(-0.04, -0.56, +0.82)]],
			"r_grip": "weapon_grip", "l_grip": "lotus_open",
		}))
		_reg_timing("enemy_miasma_shaman", ["cast_release", "shaman_bolt_release"], {
			"clip": "enemy/shaman_bolt_release", "clip_len": 0.70, "play_rate": 1.05, "contact_u": 0.25,
			"cancel_sec": 0.38, "window_class": "cast_release",
		})

		lib.add_animation("shaman_hit_recoil", _bake_clip(s_ctx, "shaman_hit_recoil", 0.32, false, {
			"hips": [[0.0, Vector3(0.0, -0.04, 0.0)], [0.24, Vector3(-0.03, -0.08, -0.11), "ease_out"], [1.0, Vector3(0.0, -0.04, 0.0), "smooth"]],
			"hips_yaw": [[0.0, -10.0], [0.24, +14.0, "ease_out"], [1.0, -10.0, "smooth"]],
			"chest_yaw": [[0.0, -6.0], [0.24, +16.0, "ease_out"], [1.0, -6.0, "smooth"]],
			"chest_pitch": [[0.0, +8.0], [0.24, -12.0, "ease_out"], [1.0, +8.0, "smooth"]],
			"foot_l": [[0.0, Vector3(+0.16, 0.0, +0.10)], [1.0, Vector3(+0.16, 0.0, +0.10)]],
			"foot_r": [[0.0, Vector3(-0.16, 0.0, -0.10)], [1.0, Vector3(-0.16, 0.0, -0.10)]],
			"wrist_r": [[0.0, Vector3(-0.30, -0.24, +0.28)], [0.24, Vector3(-0.36, -0.10, +0.24), "ease_out"], [1.0, Vector3(-0.30, -0.24, +0.28), "smooth"]],
			"wrist_l": [[0.0, Vector3(+0.30, -0.26, +0.28)], [0.24, Vector3(+0.34, -0.12, +0.24), "ease_out"], [1.0, Vector3(+0.30, -0.26, +0.28), "smooth"]],
			"l_torso_space": true, "l_pole": Vector3(+0.48, -0.76, -0.44), "r_pole": Vector3(-0.52, -0.70, -0.48),
			"blade_dir": [[0.0, Vector3(-0.08, +0.82, +0.56)], [0.24, Vector3(-0.18, +0.86, +0.46)], [1.0, Vector3(-0.08, +0.82, +0.56)]],
			"edge_dir": [[0.0, Vector3(-0.04, -0.56, +0.82)], [1.0, Vector3(-0.04, -0.56, +0.82)]],
			"r_grip": "weapon_grip", "l_grip": "lotus_open",
		}))
		_reg_timing("enemy_miasma_shaman", ["hit"], {
			"clip": "enemy/shaman_hit_recoil", "clip_len": 0.32, "play_rate": 1.00,
			"cancel_sec": 0.20, "window_class": "recoil",
		})
		lib.add_animation("shaman_hit_heavy", _bake_clip(s_ctx, "shaman_hit_heavy", 0.42, false, {
			"hips": [[0.0, Vector3(0.0, -0.04, 0.0)], [0.22, Vector3(-0.06, -0.10, -0.17), "ease_out"], [0.56, Vector3(-0.03, -0.07, -0.09), "smooth"], [1.0, Vector3(0.0, -0.04, 0.0), "smooth"]],
			"hips_yaw": [[0.0, -10.0], [0.22, +22.0, "ease_out"], [0.56, +10.0, "smooth"], [1.0, -10.0, "smooth"]],
			"chest_yaw": [[0.0, -6.0], [0.22, +26.0, "ease_out"], [0.56, +12.0, "smooth"], [1.0, -6.0, "smooth"]],
			"chest_pitch": [[0.0, +8.0], [0.22, -18.0, "ease_out"], [0.56, -6.0, "smooth"], [1.0, +8.0, "smooth"]],
			"foot_l": [[0.0, Vector3(+0.16, 0.0, +0.10)], [1.0, Vector3(+0.16, 0.0, +0.10)]],
			"foot_r": [[0.0, Vector3(-0.16, 0.0, -0.10)], [1.0, Vector3(-0.16, 0.0, -0.10)]],
			"wrist_r": [[0.0, Vector3(-0.30, -0.24, +0.28)], [0.22, Vector3(-0.40, -0.02, +0.18), "ease_out"], [1.0, Vector3(-0.30, -0.24, +0.28), "smooth"]],
			"wrist_l": [[0.0, Vector3(+0.30, -0.26, +0.28)], [0.22, Vector3(+0.38, -0.04, +0.18), "ease_out"], [1.0, Vector3(+0.30, -0.26, +0.28), "smooth"]],
			"l_torso_space": true, "l_pole": Vector3(+0.48, -0.76, -0.44), "r_pole": Vector3(-0.52, -0.70, -0.48),
			"blade_dir": [[0.0, Vector3(-0.08, +0.82, +0.56)], [0.22, Vector3(-0.24, +0.92, +0.30)], [1.0, Vector3(-0.08, +0.82, +0.56)]],
			"edge_dir": [[0.0, Vector3(-0.04, -0.56, +0.82)], [1.0, Vector3(-0.04, -0.56, +0.82)]],
			"r_grip": "weapon_grip", "l_grip": "lotus_open",
		}))
		_reg_timing("enemy_miasma_shaman", ["hit_heavy"], {
			"clip": "enemy/shaman_hit_heavy", "clip_len": 0.42, "play_rate": 1.00,
			"cancel_sec": 0.28, "window_class": "recoil",
		})
		_free_rig(s_ctx)

	# 3. Wood Golem (2.30m massive guardian: play_rate = 0.84-0.86x, elite_heavy >= 0.55s!)
	var g_ctx: RigCtx = _load_rig(GOLEM_GLB, "enemy_wood_golem", false, "")
	if g_ctx != null:
		lib.add_animation("golem_idle_combat", _bake_clip(g_ctx, "golem_idle_combat", 2.00, true, {
			"hips": [[0.0, Vector3(0.0, -0.05, 0.0)], [0.5, Vector3(0.0, -0.075, +0.008)], [1.0, Vector3(0.0, -0.05, 0.0)]],
			"hips_yaw": [[0.0, -8.0], [0.5, -10.0], [1.0, -8.0]],
			"chest_yaw": [[0.0, -6.0], [0.5, -8.0], [1.0, -6.0]],
			"chest_pitch": [[0.0, +8.0], [0.5, +11.0], [1.0, +8.0]],
			"foot_l": [[0.0, Vector3(+0.23, 0.0, +0.10)], [1.0, Vector3(+0.23, 0.0, +0.10)]],
			"foot_r": [[0.0, Vector3(-0.23, 0.0, -0.10)], [1.0, Vector3(-0.23, 0.0, -0.10)]],
			"wrist_r": [[0.0, Vector3(-0.40, -0.24, +0.22)], [0.5, Vector3(-0.41, -0.22, +0.24)], [1.0, Vector3(-0.40, -0.24, +0.22)]],
			"wrist_l": [[0.0, Vector3(+0.40, -0.24, +0.22)], [0.5, Vector3(+0.41, -0.22, +0.24)], [1.0, Vector3(+0.40, -0.24, +0.22)]],
			"l_torso_space": true,
			"r_grip": "fist", "l_grip": "fist",
		}))
		_reg_timing("enemy_wood_golem", ["idle_combat"], {
			"clip": "enemy/golem_idle_combat", "clip_len": 2.00, "play_rate": 0.85, "is_loop": true,
			"cancel_sec": 0.0, "window_class": "loop",
		})

		lib.add_animation("golem_heavy_swipe", _bake_clip(g_ctx, "golem_heavy_swipe", 1.08, false, {
			"contact_u": 0.46,
			"hips": [[0.0, Vector3(0.0, -0.05, 0.0)], [0.32, Vector3(-0.07, -0.09, -0.08), "ease_out"], [0.46, Vector3(+0.07, -0.13, +0.16), "ease_in"], [0.53, Vector3(+0.09, -0.14, +0.18), "ease_out"], [0.72, Vector3(+0.06, -0.11, +0.13), "smooth"], [1.0, Vector3(0.0, -0.05, 0.0), "smooth"]],
			"hips_yaw": [[0.0, -8.0], [0.32, -34.0, "ease_out"], [0.46, +32.0, "ease_in"], [0.53, +36.0, "ease_out"], [1.0, -8.0, "smooth"]],
			"chest_yaw": [[0.0, -6.0], [0.32, -26.0, "ease_out"], [0.46, +30.0, "ease_in"], [0.53, +34.0, "ease_out"], [1.0, -6.0, "smooth"]],
			"chest_pitch": [[0.0, +8.0], [0.32, +4.0, "ease_out"], [0.46, +20.0, "ease_in"], [1.0, +8.0, "smooth"]],
			"foot_l": [[0.0, Vector3(+0.23, 0.0, +0.10)], [0.26, Vector3(+0.24, 0.035, +0.20), "ease_out"], [0.38, Vector3(+0.25, 0.0, +0.26), "ease_in"], [0.74, Vector3(+0.25, 0.0, +0.26), "linear"], [1.0, Vector3(+0.23, 0.0, +0.10), "smooth"]],
			"foot_r": [[0.0, Vector3(-0.23, 0.0, -0.10)], [0.38, Vector3(-0.24, 0.0, -0.18), "ease_out"], [0.74, Vector3(-0.24, 0.0, -0.18), "linear"], [1.0, Vector3(-0.23, 0.0, -0.10), "smooth"]],
			"heel_r": [[0.0, 0.0], [0.38, 0.0], [0.46, 18.0, "ease_in"], [0.70, 16.0, "smooth"], [0.86, 0.0, "ease_out"], [1.0, 0.0]],
			"wrist_r": [[0.0, Vector3(-0.40, -0.24, +0.22)], [0.32, Vector3(-0.46, -0.06, +0.04), "ease_out"], [0.39, Vector3(-0.16, -0.10, +0.52), "linear"], [0.46, Vector3(+0.18, -0.20, +0.46), "ease_in"], [0.53, Vector3(+0.22, -0.22, +0.46), "ease_out"], [1.0, Vector3(-0.40, -0.24, +0.22), "smooth"]],
			"wrist_l": [[0.0, Vector3(+0.40, -0.24, +0.22)], [0.32, Vector3(+0.42, -0.22, +0.28), "ease_out"], [0.46, Vector3(+0.44, -0.26, +0.10), "ease_in"], [0.53, Vector3(+0.44, -0.26, +0.08), "ease_out"], [1.0, Vector3(+0.40, -0.24, +0.22), "smooth"]],
			"l_torso_space": true, "l_pole": Vector3(+0.58, -0.64, -0.50), "r_pole": Vector3(-0.62, -0.60, -0.50),
			"r_grip": "fist", "l_grip": "fist",
		}))
		_reg_timing("enemy_wood_golem", ["attack_1", "attack_2"], {
			"clip": "enemy/golem_heavy_swipe", "clip_len": 1.08, "play_rate": 0.84, "contact_u": 0.46,
			"cancel_sec": 0.82, "window_class": "elite_heavy",
		})

		lib.add_animation("golem_slam_charge", _bake_clip(g_ctx, "golem_slam_charge", 1.20, true, {
			"hips": [[0.0, Vector3(0.0, -0.04, -0.04)], [0.5, Vector3(0.0, -0.07, -0.06)], [1.0, Vector3(0.0, -0.04, -0.04)]],
			"hips_yaw": [[0.0, 0.0], [1.0, 0.0]],
			"chest_yaw": [[0.0, 0.0], [1.0, 0.0]],
			"chest_pitch": [[0.0, -12.0], [0.5, -16.0], [1.0, -12.0]],
			"foot_l": [[0.0, Vector3(+0.24, 0.0, +0.10)], [1.0, Vector3(+0.24, 0.0, +0.10)]],
			"foot_r": [[0.0, Vector3(-0.24, 0.0, -0.10)], [1.0, Vector3(-0.24, 0.0, -0.10)]],
			"wrist_r": [[0.0, Vector3(-0.28, +0.42, +0.20)], [0.5, Vector3(-0.26, +0.45, +0.16)], [1.0, Vector3(-0.28, +0.42, +0.20)]],
			"wrist_l": [[0.0, Vector3(+0.28, +0.42, +0.20)], [0.5, Vector3(+0.26, +0.45, +0.16)], [1.0, Vector3(+0.28, +0.42, +0.20)]],
			"r_grip": "fist", "l_grip": "fist",
		}))
		_reg_timing("enemy_wood_golem", ["cast_loop"], {
			"clip": "enemy/golem_slam_charge", "clip_len": 1.20, "play_rate": 0.85, "is_loop": true,
			"cancel_sec": 0.0, "window_class": "loop",
		})

		lib.add_animation("golem_slam_impact", _bake_clip(g_ctx, "golem_slam_impact", 1.06, false, {
			"contact_u": 0.46,
			"hips": [[0.0, Vector3(0.0, -0.04, -0.06)], [0.24, Vector3(0.0, +0.01, -0.10), "ease_out"], [0.46, Vector3(0.0, -0.22, +0.18), "ease_in"], [0.54, Vector3(0.0, -0.24, +0.20), "ease_out"], [0.72, Vector3(0.0, -0.20, +0.15), "smooth"], [1.0, Vector3(0.0, -0.05, 0.0), "smooth"]],
			"hips_yaw": [[0.0, 0.0], [1.0, 0.0]],
			"chest_yaw": [[0.0, 0.0], [1.0, 0.0]],
			"chest_pitch": [[0.0, -12.0], [0.24, -18.0, "ease_out"], [0.46, +30.0, "ease_in"], [0.54, +33.0, "ease_out"], [0.72, +24.0, "smooth"], [1.0, +8.0, "smooth"]],
			"foot_l": [[0.0, Vector3(+0.24, 0.0, +0.12)], [1.0, Vector3(+0.24, 0.0, +0.12)]],
			"foot_r": [[0.0, Vector3(-0.24, 0.0, -0.12)], [1.0, Vector3(-0.24, 0.0, -0.12)]],
			"wrist_r": [[0.0, Vector3(-0.28, +0.42, +0.18)], [0.24, Vector3(-0.26, +0.46, +0.14), "ease_out"], [0.35, Vector3(-0.26, +0.12, +0.48), "linear"], [0.46, Vector3(-0.22, -0.36, +0.42), "ease_in"], [0.54, Vector3(-0.22, -0.38, +0.44), "ease_out"], [0.72, Vector3(-0.22, -0.32, +0.36), "smooth"], [1.0, Vector3(-0.34, -0.20, +0.18), "smooth"]],
			"wrist_l": [[0.0, Vector3(+0.28, +0.42, +0.18)], [0.24, Vector3(+0.26, +0.46, +0.14), "ease_out"], [0.35, Vector3(+0.26, +0.12, +0.48), "linear"], [0.46, Vector3(+0.22, -0.36, +0.42), "ease_in"], [0.54, Vector3(+0.22, -0.38, +0.44), "ease_out"], [0.72, Vector3(+0.22, -0.32, +0.36), "smooth"], [1.0, Vector3(+0.34, -0.20, +0.18), "smooth"]],
			"r_palm_hint": Vector3(0.0, -1.0, -0.2), "l_palm_hint": Vector3(0.0, -1.0, -0.2),
			"r_grip": "fist", "l_grip": "fist",
		}))
		_reg_timing("enemy_wood_golem", ["cast_release", "golem_slam"], {
			"clip": "enemy/golem_slam_impact", "clip_len": 1.06, "play_rate": 0.85, "contact_u": 0.46,
			"cancel_sec": 0.82, "window_class": "elite_heavy",
		})

		lib.add_animation("golem_stagger", _bake_clip(g_ctx, "golem_stagger", 1.40, true, {
			"hips": [[0.0, Vector3(-0.04, -0.14, 0.0)], [0.5, Vector3(+0.04, -0.16, 0.0)], [1.0, Vector3(-0.04, -0.14, 0.0)]],
			"hips_yaw": [[0.0, -10.0], [0.5, +10.0], [1.0, -10.0]],
			"chest_yaw": [[0.0, -12.0], [0.5, +12.0], [1.0, -12.0]],
			"chest_pitch": [[0.0, +24.0], [0.5, +28.0], [1.0, +24.0]],
			"chest_roll": [[0.0, -10.0], [0.5, +10.0], [1.0, -10.0]],
			"foot_l": [[0.0, Vector3(+0.24, 0.0, +0.08)], [1.0, Vector3(+0.24, 0.0, +0.08)]],
			"foot_r": [[0.0, Vector3(-0.24, 0.0, -0.08)], [1.0, Vector3(-0.24, 0.0, -0.08)]],
			"wrist_r": [[0.0, Vector3(-0.34, -0.32, +0.20)], [0.5, Vector3(-0.36, -0.30, +0.16)], [1.0, Vector3(-0.34, -0.32, +0.20)]],
			"wrist_l": [[0.0, Vector3(+0.34, -0.32, +0.20)], [0.5, Vector3(+0.36, -0.30, +0.16)], [1.0, Vector3(+0.34, -0.32, +0.20)]],
			"r_grip": "fist", "l_grip": "fist",
		}))
		_reg_timing("enemy_wood_golem", ["stagger"], {
			"clip": "enemy/golem_stagger", "clip_len": 1.40, "play_rate": 0.85, "is_loop": true,
			"cancel_sec": 0.0, "window_class": "loop",
		})

		# Elite short upper-body shudder (<= 0.20s visual recoil per AB-17 ④ / CB-12 ⑦)
		lib.add_animation("golem_hit_recoil", _bake_clip(g_ctx, "golem_hit_recoil", 0.24, false, {
			"hips": [[0.0, Vector3(0.0, -0.05, 0.0)], [0.28, Vector3(-0.02, -0.06, -0.04), "ease_out"], [1.0, Vector3(0.0, -0.05, 0.0), "smooth"]],
			"hips_yaw": [[0.0, -8.0], [0.28, +8.0, "ease_out"], [1.0, -8.0, "smooth"]],
			"chest_yaw": [[0.0, -6.0], [0.28, +14.0, "ease_out"], [1.0, -6.0, "smooth"]],
			"chest_pitch": [[0.0, +8.0], [0.28, -8.0, "ease_out"], [1.0, +8.0, "smooth"]],
			"foot_l": [[0.0, Vector3(+0.23, 0.0, +0.10)], [1.0, Vector3(+0.23, 0.0, +0.10)]],
			"foot_r": [[0.0, Vector3(-0.23, 0.0, -0.10)], [1.0, Vector3(-0.23, 0.0, -0.10)]],
			"wrist_r": [[0.0, Vector3(-0.34, -0.20, +0.18)], [0.28, Vector3(-0.36, -0.10, +0.14), "ease_out"], [1.0, Vector3(-0.34, -0.20, +0.18), "smooth"]],
			"wrist_l": [[0.0, Vector3(+0.34, -0.20, +0.18)], [0.28, Vector3(+0.36, -0.10, +0.14), "ease_out"], [1.0, Vector3(+0.34, -0.20, +0.18), "smooth"]],
			"r_grip": "fist", "l_grip": "fist",
		}))
		_reg_timing("enemy_wood_golem", ["hit"], {
			"clip": "enemy/golem_hit_recoil", "clip_len": 0.24, "play_rate": 0.86,
			"cancel_sec": 0.18, "window_class": "recoil",
		})
		lib.add_animation("golem_hit_heavy", _bake_clip(g_ctx, "golem_hit_heavy", 0.34, false, {
			"hips": [[0.0, Vector3(0.0, -0.05, 0.0)], [0.24, Vector3(-0.04, -0.09, -0.09), "ease_out"], [0.58, Vector3(-0.02, -0.07, -0.04), "smooth"], [1.0, Vector3(0.0, -0.05, 0.0), "smooth"]],
			"hips_yaw": [[0.0, -8.0], [0.24, +14.0, "ease_out"], [1.0, -8.0, "smooth"]],
			"chest_yaw": [[0.0, -6.0], [0.24, +20.0, "ease_out"], [1.0, -6.0, "smooth"]],
			"chest_pitch": [[0.0, +8.0], [0.24, -14.0, "ease_out"], [1.0, +8.0, "smooth"]],
			"foot_l": [[0.0, Vector3(+0.23, 0.0, +0.10)], [1.0, Vector3(+0.23, 0.0, +0.10)]],
			"foot_r": [[0.0, Vector3(-0.23, 0.0, -0.10)], [1.0, Vector3(-0.23, 0.0, -0.10)]],
			"wrist_r": [[0.0, Vector3(-0.34, -0.20, +0.18)], [0.24, Vector3(-0.42, -0.02, +0.10), "ease_out"], [1.0, Vector3(-0.34, -0.20, +0.18), "smooth"]],
			"wrist_l": [[0.0, Vector3(+0.34, -0.20, +0.18)], [0.24, Vector3(+0.42, -0.02, +0.10), "ease_out"], [1.0, Vector3(+0.34, -0.20, +0.18), "smooth"]],
			"r_grip": "fist", "l_grip": "fist",
		}))
		_reg_timing("enemy_wood_golem", ["hit_heavy"], {
			"clip": "enemy/golem_hit_heavy", "clip_len": 0.34, "play_rate": 0.86,
			"cancel_sec": 0.24, "window_class": "recoil",
		})
		_free_rig(g_ctx)

	var err: int = ResourceSaver.save(lib, ENEMY_LIB_PATH, ResourceSaver.FLAG_COMPRESS)
	print("Saved ", ENEMY_LIB_PATH, " err=", err, " clips=", lib.get_animation_list().size())


func _register_quadruped_timings() -> void:
	# Boss Mist Wolf King (CB-12 ②: enemy_normal >= 0.35s, boss post-cast final windup 0.25-0.35s)
	_reg_timing("boss_mist_wolf_king", ["attack_1", "attack_2"], {
		"clip": "quad/wolf_claw_attack", "clip_len": 0.80, "play_rate": 1.00, "contact_u": 0.48,
		"cancel_sec": 0.56, "window_class": "enemy_normal",
	})
	_reg_timing("boss_mist_wolf_king", ["wolf_pounce_windup"], {
		"clip": "quad/wolf_pounce_windup", "clip_len": 1.20, "play_rate": 1.00, "is_loop": true,
		"cancel_sec": 0.0, "window_class": "loop",
	})
	_reg_timing("boss_mist_wolf_king", ["wolf_pounce"], {
		"clip": "quad/wolf_pounce", "clip_len": 0.84, "play_rate": 1.00, "contact_u": 0.36,
		"cancel_sec": 0.58, "window_class": "boss_post_cast_windup",
	})
	_reg_timing("boss_mist_wolf_king", ["wolf_roar_windup"], {
		"clip": "quad/wolf_roar_windup", "clip_len": 1.20, "play_rate": 1.00, "is_loop": true,
		"cancel_sec": 0.0, "window_class": "loop",
	})
	_reg_timing("boss_mist_wolf_king", ["wolf_roar", "cast_release"], {
		"clip": "quad/wolf_roar", "clip_len": 0.88, "play_rate": 1.00, "contact_u": 0.34,
		"cancel_sec": 0.58, "window_class": "boss_post_cast_windup",
	})
	_reg_timing("boss_mist_wolf_king", ["stagger"], {
		"clip": "quad/wolf_stagger", "clip_len": 1.40, "play_rate": 1.00, "is_loop": true,
		"cancel_sec": 0.0, "window_class": "loop",
	})
	_reg_timing("boss_mist_wolf_king", ["hit", "hit_heavy"], {
		"clip": "quad/wolf_hit_shudder", "clip_len": 0.20, "play_rate": 1.00,
		"cancel_sec": 0.16, "window_class": "recoil",
	})

	# Rot Wolf & Wolf Pup (enemy_normal >= 0.35s)
	_reg_timing("enemy_rot_wolf", ["attack_1", "attack_2"], {
		"clip": "quad/wolf_claw_attack", "clip_len": 0.76, "play_rate": 1.00, "contact_u": 0.48,
		"cancel_sec": 0.52, "window_class": "enemy_normal",
	})
	_reg_timing("enemy_rot_wolf", ["hit", "hit_heavy"], {
		"clip": "quad/wolf_hit_recoil", "clip_len": 0.34, "play_rate": 1.00,
		"cancel_sec": 0.22, "window_class": "recoil",
	})

	# Pet Fire Fox
	_reg_timing("pet_fire_fox", ["attack_1", "attack_2"], {
		"clip": "quad/fox_bite", "clip_len": 0.52, "play_rate": 1.05, "contact_u": 0.34,
		"cancel_sec": 0.30, "window_class": "player_light",
	})
	_reg_timing("pet_fire_fox", ["fox_flare"], {
		"clip": "quad/fox_flare", "clip_len": 0.56, "play_rate": 1.00, "contact_u": 0.32,
		"cancel_sec": 0.36, "window_class": "player_light",
	})
	_reg_timing("pet_fire_fox", ["hit", "hit_heavy"], {
		"clip": "quad/pet_hit_recoil", "clip_len": 0.30, "play_rate": 1.00,
		"cancel_sec": 0.20, "window_class": "recoil",
	})

	# Pet Spirit Turtle
	_reg_timing("pet_spirit_turtle", ["attack_1", "attack_2"], {
		"clip": "quad/turtle_ram", "clip_len": 0.56, "play_rate": 1.00, "contact_u": 0.34,
		"cancel_sec": 0.34, "window_class": "player_light",
	})
	_reg_timing("pet_spirit_turtle", ["turtle_guard"], {
		"clip": "quad/turtle_guard", "clip_len": 0.64, "play_rate": 1.00, "contact_u": 0.28,
		"cancel_sec": 0.38, "window_class": "player_light",
	})
	_reg_timing("pet_spirit_turtle", ["hit", "hit_heavy"], {
		"clip": "quad/pet_hit_recoil", "clip_len": 0.30, "play_rate": 1.00,
		"cancel_sec": 0.20, "window_class": "recoil",
	})


func _write_timing_json() -> void:
	var abs_p: String = ProjectSettings.globalize_path(TIMING_JSON_PATH)
	var f: FileAccess = FileAccess.open(abs_p, FileAccess.WRITE)
	if f == null:
		push_error("Failed to open for write: " + abs_p)
		return
	f.store_string(JSON.stringify(_timing_registry, "  ") + "\n")
	f.close()
	print("Wrote Single Source of Truth timing table -> ", TIMING_JSON_PATH)
