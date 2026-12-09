extends SceneTree
## Headless inspector for TA-12 ② CI Data Lint (`tools/lint_combat_anims.py`).
## Loads all 4 baked combat AnimationLibrary `.res` files and their Tripo GLB rigs,
## reports clip inventory, clip durations, and per-clip 60Hz foot-lock consistency (`G-C10`).

const LIB_SPECS: Array[Dictionary] = [
	{
		"prefix": "wuxia",
		"role": "gu_changqing",
		"res_path": "res://src/presentation/world3d/actors/gu_wuxia_anims.res",
		"glb_path": "res://assets/models/characters/gu_changqing.glb",
	},
	{
		"prefix": "shen",
		"role": "shen_qinghe",
		"res_path": "res://src/presentation/world3d/actors/anims/shen_wuxia_anims.res",
		"glb_path": "res://assets/models/characters/shen_qinghe.glb",
	},
	{
		"prefix": "pei",
		"role": "pei_zhao",
		"res_path": "res://src/presentation/world3d/actors/anims/pei_wuxia_anims.res",
		"glb_path": "res://assets/models/characters/pei_zhao.glb",
	},
	{
		"prefix": "enemy",
		"role": "enemy_rogue_cultivator",
		"res_path": "res://src/presentation/world3d/actors/anims/enemy_humanoid_anims.res",
		"glb_path": "res://assets/models/enemies/enemy_rogue_cultivator.glb",
	},
]

const ROLE_GLB_BY_CLIP_PREFIX: Dictionary = {
	"enemy/rogue_": "res://assets/models/enemies/enemy_rogue_cultivator.glb",
	"enemy/shaman_": "res://assets/models/enemies/enemy_miasma_shaman.glb",
	"enemy/golem_": "res://assets/models/enemies/enemy_wood_golem.glb",
}


func _initialize() -> void:
	var report: Dictionary = {"libraries": {}, "foot_lock_checks": [], "errors": []}
	var glb_cache: Dictionary = {}

	for spec: Dictionary in LIB_SPECS:
		var prefix: String = str(spec["prefix"])
		var res_path: String = str(spec["res_path"])
		if not ResourceLoader.exists(res_path):
			(report["errors"] as Array).append("Missing AnimationLibrary: " + res_path)
			continue
		var lib: AnimationLibrary = load(res_path) as AnimationLibrary
		if lib == null:
			(report["errors"] as Array).append("Failed to load AnimationLibrary: " + res_path)
			continue

		var lib_clips: Dictionary = {}
		var names: Array[StringName] = lib.get_animation_list()
		names.sort()
		for an_sn: StringName in names:
			var an: String = str(an_sn)
			var anim: Animation = lib.get_animation(an_sn)
			if anim == null:
				continue
			var full_name: String = prefix + "/" + an
			var tl: int = anim.find_track(".:meta_left_foot_lock", Animation.TYPE_VALUE)
			var tr: int = anim.find_track(".:meta_right_foot_lock", Animation.TYPE_VALUE)
			lib_clips[full_name] = {
				"length": snappedf(anim.length, 0.0001),
				"loop_mode": anim.loop_mode,
				"has_left_lock_track": tl >= 0,
				"has_right_lock_track": tr >= 0,
				"track_count": anim.get_track_count(),
			}

			if tl >= 0 and tr >= 0:
				var glb_p: String = str(spec["glb_path"])
				for k_pref: String in ROLE_GLB_BY_CLIP_PREFIX.keys():
					if full_name.begins_with(k_pref):
						glb_p = str(ROLE_GLB_BY_CLIP_PREFIX[k_pref])
						break
				var rig_d: Dictionary = _get_or_load_rig(glb_cache, glb_p)
				if not rig_d.is_empty():
					var chk: Dictionary = _check_clip_foot_lock(full_name, anim, tl, tr, rig_d)
					(report["foot_lock_checks"] as Array).append(chk)

		(report["libraries"] as Dictionary)[prefix] = lib_clips

	for rd: Dictionary in glb_cache.values():
		var inst: Node = rd.get("inst", null) as Node
		if inst != null and is_instance_valid(inst):
			inst.free()

	print("INSPECT_JSON_START")
	print(JSON.stringify(report))
	print("INSPECT_JSON_END")
	quit(0)


func _get_or_load_rig(cache: Dictionary, glb_path: String) -> Dictionary:
	if cache.has(glb_path):
		return cache[glb_path] as Dictionary
	if not ResourceLoader.exists(glb_path):
		return {}
	var ps: PackedScene = load(glb_path) as PackedScene
	if ps == null:
		return {}
	var inst: Node = ps.instantiate()
	var sk: Skeleton3D = null
	for n: Node in inst.find_children("*", "Skeleton3D", true, false):
		sk = n as Skeleton3D
		break
	if sk == null:
		inst.free()
		return {}

	var acc: Transform3D = Transform3D.IDENTITY
	var wn: Node = sk
	while wn != null and wn != inst:
		if wn is Node3D:
			acc = (wn as Node3D).transform * acc
		wn = wn.get_parent()
	if inst is Node3D:
		acc = (inst as Node3D).transform * acc

	var bmap: Dictionary = {}
	for bi: int in range(sk.get_bone_count()):
		var nm: String = sk.get_bone_name(bi)
		bmap[nm] = bi
		if nm.contains(":"):
			bmap[nm.split(":")[-1]] = bi

	var out: Dictionary = {
		"inst": inst,
		"sk": sk,
		"skel_to_char": acc,
		"bmap": bmap,
	}
	cache[glb_path] = out
	return out


func _fk_char_pos(sk: Skeleton3D, skel_to_char: Transform3D, bi: int) -> Vector3:
	if bi < 0:
		return Vector3.ZERO
	var xf: Transform3D = sk.get_bone_pose(bi)
	var p: int = sk.get_bone_parent(bi)
	while p >= 0:
		xf = sk.get_bone_pose(p) * xf
		p = sk.get_bone_parent(p)
	return (skel_to_char * xf).origin


func _check_clip_foot_lock(clip_name: String, anim: Animation, tl: int, tr: int, rig_d: Dictionary) -> Dictionary:
	var sk: Skeleton3D = rig_d["sk"] as Skeleton3D
	var s2c: Transform3D = rig_d["skel_to_char"] as Transform3D
	var bmap: Dictionary = rig_d["bmap"] as Dictionary
	var b_lf: int = int(bmap.get("LeftFoot", -1))
	var b_rf: int = int(bmap.get("RightFoot", -1))
	var b_lt: int = int(bmap.get("LeftToeBase", b_lf))
	var b_rt: int = int(bmap.get("RightToeBase", b_rf))

	# Pre-resolve bone track bindings directly against `sk`
	var rot_tracks: Array[Dictionary] = []
	var pos_tracks: Array[Dictionary] = []
	for ti: int in range(anim.get_track_count()):
		var tt: Animation.TrackType = anim.track_get_type(ti)
		if tt != Animation.TYPE_ROTATION_3D and tt != Animation.TYPE_POSITION_3D:
			continue
		var tp: String = str(anim.track_get_path(ti))
		var col_i: int = tp.find(":")
		if col_i < 0:
			continue
		var bname: String = tp.substr(col_i + 1)
		var bi: int = int(bmap.get(bname, -1))
		if bi < 0 and bname.contains(":"):
			bi = int(bmap.get(bname.split(":")[-1], -1))
		if bi < 0:
			continue
		if tt == Animation.TYPE_ROTATION_3D:
			rot_tracks.append({"ti": ti, "bi": bi})
		else:
			pos_tracks.append({"ti": ti, "bi": bi})

	var dt: float = 1.0 / 60.0
	var steps: int = maxi(2, int(ceil(anim.length / dt)))
	var max_locked_drift_mm: float = 0.0
	var locked_violations: int = 0
	var prev_l_locked: bool = false
	var prev_r_locked: bool = false
	var l_anchor: Vector3 = Vector3.ZERO
	var r_anchor: Vector3 = Vector3.ZERO

	var is_m2_preserved: bool = clip_name in [
		"wuxia/sword_idle", "wuxia/sword_slash_1", "wuxia/sword_slash_2", "wuxia/sword_slash_3",
		"wuxia/sword_slash", "wuxia/sword_cast_loop", "wuxia/sword_cast_release",
		"wuxia/sword_hit_recoil", "wuxia/sword_down",
	]

	for si: int in range(steps + 1):
		var t: float = minf(anim.length, float(si) * dt)
		sk.reset_bone_poses()
		for pt: Dictionary in pos_tracks:
			sk.set_bone_pose_position(int(pt["bi"]), anim.position_track_interpolate(int(pt["ti"]), t) * sk.motion_scale)
		for rt: Dictionary in rot_tracks:
			sk.set_bone_pose_rotation(int(rt["bi"]), anim.rotation_track_interpolate(int(rt["ti"]), t))

		var l_lock: bool = float(anim.value_track_interpolate(tl, t)) >= 0.5
		var r_lock: bool = float(anim.value_track_interpolate(tr, t)) >= 0.5
		var p_lt: Vector3 = _fk_char_pos(sk, s2c, b_lt)
		var p_rt: Vector3 = _fk_char_pos(sk, s2c, b_rt)

		if l_lock:
			if not prev_l_locked:
				l_anchor = p_lt
			else:
				var d_mm: float = Vector2(p_lt.x - l_anchor.x, p_lt.z - l_anchor.z).length() * 1000.0
				max_locked_drift_mm = maxf(max_locked_drift_mm, d_mm)
				if d_mm > 5.0 and not is_m2_preserved:
					locked_violations += 1
		if r_lock:
			if not prev_r_locked:
				r_anchor = p_rt
			else:
				var d_mm_r: float = Vector2(p_rt.x - r_anchor.x, p_rt.z - r_anchor.z).length() * 1000.0
				max_locked_drift_mm = maxf(max_locked_drift_mm, d_mm_r)
				if d_mm_r > 5.0 and not is_m2_preserved:
					locked_violations += 1
		prev_l_locked = l_lock
		prev_r_locked = r_lock

	return {
		"clip": clip_name,
		"is_m2_preserved": is_m2_preserved,
		"max_locked_drift_mm": snappedf(max_locked_drift_mm, 0.01),
		"locked_violations": locked_violations,
	}
