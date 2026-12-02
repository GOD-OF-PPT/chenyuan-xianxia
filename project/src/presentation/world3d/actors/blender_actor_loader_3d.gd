class_name BlenderActorLoader3D
extends RefCounted
## 子系统 5（AB-12 / TA-07）：Blender 4.0 离线精雕与 40-Ray BVH 接触 AO `.glb` 角色装配器
## - 加载经 Subsurf + Solidify + Bevel + BVH 射线遮蔽烘焙的多材质 `.glb` 资产；
## - 完整保留 Blender 烘焙的 `COLOR_0 = (BVH_AO, Curvature_Wear, Rain_Damp, 1.0)` 顶点属性与平滑切线法线；
## - 在加载期完成与 `ProceduralActor3D` 14 骨骼人形骨架 / 9 骨骼巨兽骨架的解析式四骨骼平滑蒙皮绑定；
## - 为每个材质槽位独立配置 `pbr_song_actor.gdshader` + 克制曲率收敛 `pbr_ink_outline.gdshader`（`<= 1.15px`）。

static var _raw_glb_surfaces_cache: Dictionary = {}
static var _skinned_mesh_cache: Dictionary = {}
static var _static_prop_cache: Dictionary = {}
static var _gu_tex_cache: Dictionary = {}

const GLB_PATHS: Dictionary = {
	"gu_changqing": "res://assets/models_3d/chr_gu_changqing.glb",
	"shen_qinghe": "res://assets/models_3d/chr_shen_qinghe.glb",
	"pei_zhao": "res://assets/models_3d/chr_pei_zhao.glb",
	"wuxia_villager": "res://assets/models_3d/chr_wuxia_villager.glb",
	"boss_mist_wolf_king": "res://assets/models_3d/chr_boss_mist_wolf_king.glb",
	"prop_herb_basket": "res://assets/models_3d/prop_herb_basket.glb",
	"prop_gu_hand_r_peaceful": "res://assets/models_3d/prop_gu_hand_r_peaceful.glb",
	"prop_gu_back_scabbard": "res://assets/models_3d/prop_gu_back_scabbard.glb",
	"prop_gu_sword_hilt_sheathed": "res://assets/models_3d/prop_gu_sword_hilt_sheathed.glb",
	"prop_gu_qingfeng_unsheathed": "res://assets/models_3d/prop_gu_qingfeng_unsheathed.glb",
}



static func supports_actor(p_sprite_id: String, is_humanoid: bool, is_golem: bool) -> bool:
	if is_golem:
		return false
	if p_sprite_id == "boss_mist_wolf_king":
		return ResourceLoader.exists(GLB_PATHS["boss_mist_wolf_king"])
	if is_humanoid:
		var glb_key: String = _resolve_human_glb_key(p_sprite_id)
		return ResourceLoader.exists(GLB_PATHS[glb_key])
	return false


static func _resolve_human_glb_key(p_sprite_id: String) -> String:
	if p_sprite_id == "gu_changqing" or p_sprite_id == "shen_qinghe" or p_sprite_id == "pei_zhao":
		return p_sprite_id
	return "wuxia_villager"


static func _find_first_mesh_instance(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			return mi
	for ch: Node in n.get_children():
		var found: MeshInstance3D = _find_first_mesh_instance(ch)
		if found != null:
			return found
	return null


static func _extract_raw_surfaces(res_path: String) -> Array[Dictionary]:
	if _raw_glb_surfaces_cache.has(res_path):
		return _raw_glb_surfaces_cache[res_path] as Array[Dictionary]

	var out: Array[Dictionary] = []
	if not ResourceLoader.exists(res_path):
		return out
	var packed: PackedScene = load(res_path) as PackedScene
	if packed == null:
		return out
	var root: Node = packed.instantiate()
	if root == null:
		return out
	var mi: MeshInstance3D = _find_first_mesh_instance(root)
	if mi != null and mi.mesh is ArrayMesh:
		var am: ArrayMesh = mi.mesh as ArrayMesh
		var xform: Transform3D = Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != root:
			if cur is Node3D:
				xform = (cur as Node3D).transform * xform
			cur = cur.get_parent()
		if root is Node3D:
			xform = (root as Node3D).transform * xform
		var nrm_basis: Basis = xform.basis.orthonormalized()

		for si: int in range(am.get_surface_count()):
			var arr: Array = am.surface_get_arrays(si)
			var m_name: String = am.surface_get_name(si)
			var surf_mat: Material = am.surface_get_material(si)
			if surf_mat != null and not surf_mat.resource_name.is_empty():
				m_name = surf_mat.resource_name
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] as PackedVector3Array
			var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array if arr[Mesh.ARRAY_TEX_UV] is PackedVector2Array else PackedVector2Array()
			var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR] as PackedColorArray if arr[Mesh.ARRAY_COLOR] is PackedColorArray else PackedColorArray()
			var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX] as PackedInt32Array if arr[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()

			var xf_verts: PackedVector3Array = PackedVector3Array()
			xf_verts.resize(verts.size())
			var xf_norms: PackedVector3Array = PackedVector3Array()
			xf_norms.resize(verts.size())
			for vi: int in range(verts.size()):
				xf_verts[vi] = xform * verts[vi]
				xf_norms[vi] = (nrm_basis * norms[vi]).normalized() if vi < norms.size() else Vector3.UP

			if uvs.size() != verts.size():
				uvs.resize(verts.size())
			if cols.size() != verts.size():
				cols = PackedColorArray()
				cols.resize(verts.size())
				cols.fill(Color(0.85, 0.15, 0.0, 1.0))

			out.append({
				"mat_name": m_name,
				"verts": xf_verts,
				"norms": xf_norms,
				"uvs": uvs,
				"cols": cols,
				"indices": indices,
			})
	root.free()
	_raw_glb_surfaces_cache[res_path] = out
	return out


static func _pack_top4_weights(pairs: Array) -> Dictionary:
	# pairs: Array of [bone_idx: int, weight: float]
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) > float(b[1]))
	var b_arr: PackedInt32Array = PackedInt32Array([0, 0, 0, 0])
	var w_arr: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	var w_sum: float = 0.0
	var limit: int = mini(4, pairs.size())
	for i: int in range(limit):
		var w: float = maxf(0.0, float(pairs[i][1]))
		if w > 0.0001:
			b_arr[i] = int(pairs[i][0])
			w_arr[i] = w
			w_sum += w
	if w_sum <= 0.0001:
		b_arr[0] = 1
		w_arr[0] = 1.0
	else:
		for i: int in range(4):
			w_arr[i] /= w_sum
	return {"b": b_arr, "w": w_arr}


static func _compute_humanoid_skin_weights(p: Vector3, mat_name: String, skin_tag: float = 1.0) -> Dictionary:
	# Exact 14-bone rest layout:
	# 0:root(0,0,0), 1:pelvis(0,0.90,0), 2:spine(0,1.12,0), 3:chest(0,1.34,0), 4:head(0,1.54,0)
	# 5:arm_l(-0.20,1.44,0), 6:forearm_l(-0.30,1.19,0.02), 7:arm_r(0.20,1.44,0), 8:forearm_r(0.30,1.19,0.04), 9:hand_r(0.35,0.99,0.09)
	# 10:thigh_l(-0.10,0.86,0), 11:shin_l(-0.10,0.44,0), 12:thigh_r(0.10,0.86,0), 13:shin_r(0.10,0.44,0)
	var ax: float = absf(p.x)
	var r_xz: float = sqrt(p.x * p.x + p.z * p.z)

	# 0. Explicit Multi-Panel Garment & Leg Partitions (Gu Changqing Master Rig)
	if skin_tag >= 0.72 and skin_tag <= 0.88:
		# Pure inner martial trousers & boots: 100% isolated left vs right leg (zero cross-leg stretch!)
		var shin_p: int = 11 if p.x < 0.0 else 13
		var thigh_p: int = 10 if p.x < 0.0 else 12
		var knee_w: float = smoothstep(0.36, 0.52, p.y)
		var hip_w: float = smoothstep(0.84, 0.94, p.y)
		return _pack_top4_weights([[1, hip_w * 0.45], [thigh_p, knee_w * (1.0 - hip_w * 0.45)], [shin_p, (1.0 - knee_w) * (1.0 - hip_w * 0.45)]])

	if skin_tag >= 0.12 and skin_tag <= 0.28:
		# Central FrontApron / BackApron: left/right halves kick cleanly with lead/trail leg so knees never poke through!
		var v_ap: float = clampf((p.y - 0.24) / 0.74, 0.0, 1.0)
		var leg_swing: float = pow(1.0 - v_ap, 0.82) * (0.92 if p.z >= 0.0 else 0.78)
		var side_bias: float = smoothstep(0.058, -0.058, p.x)
		var sh_ap: float = smoothstep(0.46, 0.25, p.y) * 0.24
		var w_pel: float = 1.0 - leg_swing
		var w_l: float = leg_swing * side_bias
		var w_r: float = leg_swing * (1.0 - side_bias)
		return _pack_top4_weights([[1, w_pel], [10, w_l * (1.0 - sh_ap)], [11, w_l * sh_ap], [12, w_r * (1.0 - sh_ap)], [13, w_r * sh_ap]])

	if skin_tag >= 0.32 and skin_tag <= 0.48:
		# Left Hip Split Flap & Slit Lining: sweeps cleanly with left thigh!
		var v_fl: float = clampf((p.y - 0.26) / 0.72, 0.0, 1.0)
		var th_f: float = pow(1.0 - v_fl, 0.82) * 0.90
		var sh_f: float = smoothstep(0.48, 0.26, p.y) * 0.26
		return _pack_top4_weights([[1, 1.0 - th_f], [10, th_f * (1.0 - sh_f)], [11, th_f * sh_f]])

	if skin_tag >= 0.52 and skin_tag <= 0.68:
		# Right Hip Split Flap & Slit Lining: sweeps cleanly with right thigh!
		var v_fr: float = clampf((p.y - 0.26) / 0.72, 0.0, 1.0)
		var th_r: float = pow(1.0 - v_fr, 0.82) * 0.90
		var sh_r: float = smoothstep(0.48, 0.26, p.y) * 0.26
		return _pack_top4_weights([[1, 1.0 - th_r], [12, th_r * (1.0 - sh_r)], [13, th_r * sh_r]])

	# 1. Head, Face, Eyes & Crown
	if mat_name.begins_with("mat_eye_") or mat_name == "mat_skin_face" or mat_name == "mat_skin_lip":
		var neck_t: float = smoothstep(1.46, 1.54, p.y)
		return _pack_top4_weights([[4, neck_t], [3, 1.0 - neck_t]])

	if p.y >= 1.51 and ax < 0.19:
		return _pack_top4_weights([[4, 1.0]])

	# Cascading long back hair / ribbons (mat_hair or hair ribbons)
	if mat_name == "mat_hair" or (mat_name == "mat_cloth_trim" and p.y >= 1.32 and p.z < -0.04):
		if p.y >= 1.50:
			return _pack_top4_weights([[4, 1.0]])
		var ht: float = clampf((p.y - 1.15) / 0.35, 0.0, 1.0)
		return _pack_top4_weights([[4, ht * 0.78], [3, (1.0 - ht * 0.55) * 0.72], [2, maxf(0.0, 1.25 - p.y) * 0.55]])

	# 2. Sculpted Hands & Sleeves
	if mat_name == "mat_skin_body":
		if p.x < 0.0:
			return _pack_top4_weights([[6, 0.90], [5, 0.10]])
		return _pack_top4_weights([[9, 0.84], [8, 0.16]])

	if p.y >= 0.78 and p.y <= 1.50 and ax > 0.148:
		var sh_blend: float = smoothstep(0.148, 0.222, ax)
		var fore_blend: float = smoothstep(0.245, 0.315, ax)
		if p.x < 0.0:
			var w_ch: float = 1.0 - sh_blend
			var w_al: float = sh_blend * (1.0 - fore_blend * 0.85)
			var w_fl: float = sh_blend * fore_blend * 0.85
			return _pack_top4_weights([[3, w_ch], [5, w_al], [6, w_fl]])
		else:
			var hand_blend: float = smoothstep(0.33, 0.36, ax) * smoothstep(1.04, 0.95, p.y)
			var w_ch_r: float = 1.0 - sh_blend
			var w_ar: float = sh_blend * (1.0 - fore_blend * 0.88)
			var w_fr: float = sh_blend * fore_blend * 0.88 * (1.0 - hand_blend * 0.65)
			var w_hr: float = sh_blend * fore_blend * hand_blend * 0.65
			return _pack_top4_weights([[3, w_ch_r], [7, w_ar], [8, w_fr], [9, w_hr]])

	# 3. Boots, Soles & Inner Trousers vs Flowing Hanfu Skirt (fallback for non-tagged models)
	var is_boot_part: bool = (
		mat_name == "mat_sole_felt"
		or mat_name == "mat_sole_ash"
		or (mat_name == "mat_leather_dark" and p.y < 0.45)
		or (p.y < 0.34 and r_xz < 0.158 and absf(ax - 0.098) < 0.068)
	)
	if is_boot_part:
		var shin_id: int = 11 if p.x < 0.0 else 13
		var thigh_id: int = 10 if p.x < 0.0 else 12
		var knee_t: float = smoothstep(0.38, 0.50, p.y)
		return _pack_top4_weights([[shin_id, 1.0 - knee_t], [thigh_id, knee_t]])

	if p.y < 0.91:
		var v_sk: float = clampf((p.y - 0.10) / 0.81, 0.0, 1.0)
		var leg_follow: float = (1.0 - v_sk) * (0.82 if r_xz < 0.165 else 0.58)
		var left_bias: float = clampf(0.5 - p.x * 3.4, 0.0, 1.0)
		var lower_shin: float = smoothstep(0.46, 0.14, p.y) * 0.42
		var w_pelvis: float = 1.0 - leg_follow
		var w_tl: float = leg_follow * left_bias * (1.0 - lower_shin)
		var w_sl: float = leg_follow * left_bias * lower_shin
		var w_tr: float = leg_follow * (1.0 - left_bias) * (1.0 - lower_shin)
		var w_sr: float = leg_follow * (1.0 - left_bias) * lower_shin
		return _pack_top4_weights([[1, w_pelvis], [10, w_tl], [11, w_sl], [12, w_tr], [13, w_sr]])

	# 4. Torso, Crossed Lapels, Bijia Vest & Waist Sash (Y = 0.91 .. 1.51)
	if p.y < 1.12:
		var t12: float = clampf((p.y - 0.90) / 0.22, 0.0, 1.0)
		return _pack_top4_weights([[1, 1.0 - t12], [2, t12]])
	elif p.y < 1.38:
		var t23: float = clampf((p.y - 1.12) / 0.24, 0.0, 1.0)
		return _pack_top4_weights([[2, 1.0 - t23], [3, t23]])
	else:
		var t34: float = smoothstep(1.45, 1.53, p.y)
		return _pack_top4_weights([[3, 1.0 - t34], [4, t34]])



static func _compute_wolf_boss_skin_weights(p: Vector3, mat_name: String) -> Dictionary:
	# 9-bone quadruped rig for boss_mist_wolf_king (h_body=1.28, len_body=1.98):
	# 0:root, 1:body(0,1.28,0), 2:chest(0,1.46,0.75), 3:head(0,1.82,1.31), 4:tail(0,1.43,-0.87)
	# 5:leg_fl, 6:leg_fr, 7:leg_bl, 8:leg_br
	if mat_name == "mat_jade_glow" or mat_name == "mat_cloth_white" or mat_name == "mat_skin_lip":
		return _pack_top4_weights([[3, 1.0]])

	if p.z > 1.16 and p.y > 0.98:
		var hd_t: float = smoothstep(1.16, 1.38, p.z)
		return _pack_top4_weights([[3, hd_t], [2, 1.0 - hd_t]])

	if p.z < -0.94 and p.y > 1.06:
		var tl_t: float = smoothstep(-0.94, -1.18, p.z)
		return _pack_top4_weights([[4, tl_t], [1, 1.0 - tl_t]])

	if p.y < 1.14 and absf(p.x) > 0.22 and p.z < 1.32:
		var leg_id: int = 5
		if p.z >= 0.0:
			leg_id = 5 if p.x < 0.0 else 6
		else:
			leg_id = 7 if p.x < 0.0 else 8
		var torso_id: int = 2 if p.z >= 0.15 else 1
		var lg_t: float = smoothstep(1.14, 0.88, p.y)
		return _pack_top4_weights([[leg_id, lg_t], [torso_id, 1.0 - lg_t]])

	var ch_t: float = smoothstep(-0.12, 0.65, p.z)
	return _pack_top4_weights([[1, 1.0 - ch_t], [2, ch_t]])


static func get_or_build_skinned_glb_mesh(p_sprite_id: String, is_boss: bool) -> Dictionary:
	var glb_key: String = "boss_mist_wolf_king" if is_boss else _resolve_human_glb_key(p_sprite_id)
	if _skinned_mesh_cache.has(glb_key):
		return _skinned_mesh_cache[glb_key] as Dictionary

	var res_path: String = str(GLB_PATHS[glb_key])
	var raw_surfs: Array[Dictionary] = _extract_raw_surfaces(res_path)
	var skinned_mesh: ArrayMesh = ArrayMesh.new()
	var mat_names: Array[String] = []

	for sd: Dictionary in raw_surfs:
		var m_name: String = str(sd["mat_name"])
		var verts: PackedVector3Array = sd["verts"] as PackedVector3Array
		var norms: PackedVector3Array = sd["norms"] as PackedVector3Array
		var uvs: PackedVector2Array = sd["uvs"] as PackedVector2Array
		var cols: PackedColorArray = sd["cols"] as PackedColorArray
		var indices: PackedInt32Array = sd["indices"] as PackedInt32Array
		var v_cnt: int = verts.size()
		if v_cnt == 0:
			continue

		var bones_flat: PackedInt32Array = PackedInt32Array()
		bones_flat.resize(v_cnt * 4)
		var weights_flat: PackedFloat32Array = PackedFloat32Array()
		weights_flat.resize(v_cnt * 4)

		for vi: int in range(v_cnt):
			var stag: float = cols[vi].a if vi < cols.size() else 1.0
			var bw: Dictionary = (
				_compute_wolf_boss_skin_weights(verts[vi], m_name)
				if is_boss
				else _compute_humanoid_skin_weights(verts[vi], m_name, stag)
			)
			var b4: PackedInt32Array = bw["b"] as PackedInt32Array
			var w4: PackedFloat32Array = bw["w"] as PackedFloat32Array
			var base_i: int = vi * 4
			bones_flat[base_i + 0] = b4[0]
			bones_flat[base_i + 1] = b4[1]
			bones_flat[base_i + 2] = b4[2]
			bones_flat[base_i + 3] = b4[3]
			weights_flat[base_i + 0] = w4[0]
			weights_flat[base_i + 1] = w4[1]
			weights_flat[base_i + 2] = w4[2]
			weights_flat[base_i + 3] = w4[3]

		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = cols
		arrays[Mesh.ARRAY_BONES] = bones_flat
		arrays[Mesh.ARRAY_WEIGHTS] = weights_flat
		if not indices.is_empty():
			arrays[Mesh.ARRAY_INDEX] = indices

		var s_idx: int = skinned_mesh.get_surface_count()
		skinned_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		skinned_mesh.surface_set_name(s_idx, m_name)
		mat_names.append(m_name)

	var entry: Dictionary = {
		"mesh": skinned_mesh,
		"mat_names": mat_names,
	}
	_skinned_mesh_cache[glb_key] = entry
	return entry


static func get_static_prop_mesh_and_mats(prop_key: String) -> Dictionary:
	if not GLB_PATHS.has(prop_key):
		return {}
	var res_path: String = str(GLB_PATHS[prop_key])
	if not _static_prop_cache.has(prop_key):
		var raw_surfs: Array[Dictionary] = _extract_raw_surfaces(res_path)
		var am: ArrayMesh = ArrayMesh.new()
		var m_names: Array[String] = []
		for sd: Dictionary in raw_surfs:
			var arrays: Array = []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = sd["verts"]
			arrays[Mesh.ARRAY_NORMAL] = sd["norms"]
			arrays[Mesh.ARRAY_TEX_UV] = sd["uvs"]
			arrays[Mesh.ARRAY_COLOR] = sd["cols"]
			var idx: PackedInt32Array = sd["indices"] as PackedInt32Array
			if not idx.is_empty():
				arrays[Mesh.ARRAY_INDEX] = idx
			var si: int = am.get_surface_count()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			am.surface_set_name(si, str(sd["mat_name"]))
			m_names.append(str(sd["mat_name"]))
		_static_prop_cache[prop_key] = {"mesh": am, "mat_names": m_names}

	var cached: Dictionary = _static_prop_cache[prop_key] as Dictionary
	var mesh_res: ArrayMesh = cached["mesh"] as ArrayMesh
	var m_names_arr: Array = cached["mat_names"] as Array
	var mats_pair: Dictionary = build_surface_materials(prop_key, m_names_arr, {})
	return {
		"mesh": mesh_res,
		"actor_mats": mats_pair["actor_mats"],
		"outline_mats": mats_pair["outline_mats"],
	}


static func _get_gu_texture(key: String, path: String) -> Texture2D:
	if _gu_tex_cache.has(key):
		return _gu_tex_cache[key] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var t: Texture2D = load(path) as Texture2D
	if t != null:
		_gu_tex_cache[key] = t
	return t


static func build_surface_materials(p_sprite_id: String, mat_names: Array, human_profile: Dictionary) -> Dictionary:
	var pbr_sh: Shader = load("res://src/presentation/shaders_3d/pbr_song_actor.gdshader") as Shader
	var out_sh: Shader = load("res://src/presentation/shaders_3d/pbr_ink_outline.gdshader") as Shader

	var actor_mats: Array[ShaderMaterial] = []
	var outline_mats: Array[ShaderMaterial] = []

	var is_wolf_boss: bool = (p_sprite_id == "boss_mist_wolf_king")
	var is_basket: bool = (p_sprite_id == "prop_herb_basket")
	var is_gu_unit: bool = (p_sprite_id == "gu_changqing" or p_sprite_id.begins_with("prop_gu_"))
	var base_out_w: float = 0.011 if is_wolf_boss else (0.0040 if is_gu_unit else 0.0046)

	var gu_g_alb: Texture2D = null
	var gu_g_nrm: Texture2D = null
	var gu_f_alb: Texture2D = null
	var gu_f_nrm: Texture2D = null
	if is_gu_unit:
		gu_g_alb = _get_gu_texture("garment_alb", "res://assets/models_3d/tex_gu_garment_albedo_ao.png")
		gu_g_nrm = _get_gu_texture("garment_nrm", "res://assets/models_3d/tex_gu_garment_norm_rough.png")
		gu_f_alb = _get_gu_texture("face_iris", "res://assets/models_3d/tex_gu_face_iris_albedo.png")
		gu_f_nrm = _get_gu_texture("face_nrm", "res://assets/models_3d/tex_gu_face_norm_rough.png")

	# Resolve character-specific mineral colors (strictly Song-Ming low-chroma mineral pigments!)
	var c_robe: Color = Color(0.31, 0.40, 0.39)   # Master A/B muted Song-Ming celadon-slate (#4f6663)
	var c_dark: Color = Color(0.19, 0.23, 0.24)   # Dark charcoal-slate martial trousers (#303b3d)
	var c_trim: Color = Color(0.21, 0.28, 0.28)   # Deep slate collar trim & hair band (#364747)
	var c_white: Color = Color(0.84, 0.81, 0.74)  # Warm parchment-ivory inner collar & slit lining
	var c_belt: Color = Color(0.15, 0.18, 0.19)   # Wrapped charcoal cloth waist sash & bracers
	var c_hair: Color = Color(0.09, 0.10, 0.12)
	var c_crown: Color = Color(0.28, 0.44, 0.41)  # Understated dark celadon nephrite clasp
	var c_iris: Color = Color(0.20, 0.42, 0.44)

	if p_sprite_id == "shen_qinghe":
		c_white = Color(0.75, 0.71, 0.61)
		c_robe = Color(0.32, 0.48, 0.39)
		c_dark = Color(0.24, 0.38, 0.31)
		c_trim = Color(0.23, 0.37, 0.29)
		c_belt = Color(0.25, 0.40, 0.32)
		c_crown = Color(0.40, 0.64, 0.52)
		c_iris = Color(0.22, 0.46, 0.37)
	elif p_sprite_id == "pei_zhao":
		c_robe = Color(0.76, 0.71, 0.60)
		c_dark = Color(0.19, 0.14, 0.11)
		c_trim = Color(0.62, 0.47, 0.22)
		c_belt = Color(0.25, 0.16, 0.10)
		c_crown = Color(0.68, 0.52, 0.24)
		c_iris = Color(0.56, 0.40, 0.18)
	elif is_wolf_boss:
		c_robe = Color(0.27, 0.21, 0.32)
		c_dark = Color(0.16, 0.13, 0.21)
		c_trim = Color(0.24, 0.39, 0.31)
	elif is_basket:
		c_belt = Color(0.54, 0.42, 0.25)
		c_trim = Color(0.29, 0.46, 0.32)
	elif not is_gu_unit and not human_profile.is_empty():
		var pr_robe: Color = human_profile.get("robe", c_robe) as Color
		var pr_skirt: Color = human_profile.get("skirt", c_dark) as Color
		var pr_trim: Color = human_profile.get("trim", c_trim) as Color
		var pr_belt: Color = human_profile.get("belt", c_belt) as Color
		var pr_hair: Color = human_profile.get("hair", c_hair) as Color
		var pr_crown: Color = human_profile.get("crown", c_crown) as Color
		c_robe = Color(pr_robe.r, pr_robe.g, pr_robe.b)
		c_dark = Color(pr_skirt.r, pr_skirt.g, pr_skirt.b)
		c_trim = Color(pr_trim.r, pr_trim.g, pr_trim.b)
		c_belt = Color(pr_belt.r, pr_belt.g, pr_belt.b)
		c_hair = Color(pr_hair.r, pr_hair.g, pr_hair.b)
		c_crown = Color(pr_crown.r, pr_crown.g, pr_crown.b)

	for raw_m: Variant in mat_names:
		var m_name: String = str(raw_m)
		var sm: ShaderMaterial = ShaderMaterial.new()
		sm.shader = pbr_sh

		var om: ShaderMaterial = ShaderMaterial.new()
		om.shader = out_sh
		om.set_shader_parameter("ink_color", Color(0.08, 0.10, 0.11, 1.0))
		om.set_shader_parameter("outline_width", base_out_w)

		var base_c: Color = c_robe
		var rough_b: float = 0.80
		var rough_w: float = 0.62
		var met_b: float = 0.0
		var spec_b: float = 0.22
		var sss_b: float = 0.0
		var sheen_b: float = 0.0
		var aniso_b: float = 0.0
		var grain_t: int = 0
		var em_b: float = 0.0
		var out_sc: float = 0.72
		var bind_garment_tex: bool = false
		var bind_face_tex: bool = false
		var bind_eye_surface: bool = false
		var nrm_str: float = 0.48

		match m_name:
			"mat_skin_face":
				base_c = Color(0.62, 0.50, 0.42) if is_gu_unit else Color(0.79, 0.67, 0.58)
				rough_b = 0.64 if is_gu_unit else 0.70
				rough_w = 0.52
				sss_b = 0.18 if is_gu_unit else 0.48
				out_sc = 0.28 if is_gu_unit else 0.36
				bind_face_tex = is_gu_unit
				nrm_str = 0.58
			"mat_skin_lip":
				base_c = Color(0.48, 0.19, 0.21) if is_wolf_boss else Color(0.64, 0.41, 0.38)
				rough_b = 0.44
				sss_b = 0.26
				out_sc = 0.0
			"mat_skin_body":
				base_c = Color(0.61, 0.49, 0.41) if is_gu_unit else Color(0.77, 0.65, 0.56)
				rough_b = 0.66
				sss_b = 0.18 if is_gu_unit else 0.42
				out_sc = 0.22 if is_gu_unit else 0.35

			"mat_eye_gongbi":
				base_c = Color(0.88, 0.89, 0.88)
				rough_b = 0.08
				spec_b = 0.52
				out_sc = 0.0
				bind_face_tex = is_gu_unit
				bind_eye_surface = true
			"mat_eye_sclera":
				base_c = Color(0.88, 0.89, 0.89)
				rough_b = 0.18
				spec_b = 0.42
				out_sc = 0.0
			"mat_eye_iris":
				base_c = c_iris
				rough_b = 0.14
				spec_b = 0.48
				em_b = 0.14
				out_sc = 0.0
			"mat_eye_pupil":
				base_c = Color(0.04, 0.05, 0.06)
				rough_b = 0.10
				out_sc = 0.0
			"mat_eye_spark":
				base_c = Color(0.88, 0.90, 0.90)
				rough_b = 0.08
				em_b = 0.42
				out_sc = 0.0
			"mat_hair":
				base_c = c_hair
				rough_b = 0.54 if is_gu_unit else 0.38
				rough_w = 0.40 if is_gu_unit else 0.26
				aniso_b = 0.52 if is_gu_unit else 0.72
				out_sc = 0.30 if is_gu_unit else 0.68
				bind_garment_tex = is_gu_unit
				nrm_str = 0.36
			"mat_cloth_robe":
				base_c = c_robe
				rough_b = 0.76 if is_wolf_boss else 0.82
				rough_w = 0.62
				sheen_b = 0.36
				aniso_b = 0.28 if is_wolf_boss else 0.0
				grain_t = 1
				out_sc = 0.68 if is_gu_unit else 0.96
				bind_garment_tex = is_gu_unit
				nrm_str = 0.18
			"mat_cloth_sash":
				base_c = c_belt
				rough_b = 0.74
				rough_w = 0.54
				sheen_b = 0.24
				grain_t = 1
				out_sc = 0.55 if is_gu_unit else 0.82
				bind_garment_tex = is_gu_unit
				nrm_str = 0.60
			"mat_cloth_dark":
				base_c = c_dark
				rough_b = 0.82
				rough_w = 0.62
				sheen_b = 0.26
				grain_t = 1
				out_sc = 0.60 if is_gu_unit else 0.88
				bind_garment_tex = is_gu_unit
				nrm_str = 0.46
			"mat_cloth_trim":
				base_c = c_trim
				rough_b = 0.74 if is_wolf_boss else 0.68
				rough_w = 0.56 if is_wolf_boss else 0.50
				sheen_b = 0.32 if is_wolf_boss else 0.42
				grain_t = 3 if is_basket else (1 if is_wolf_boss else 5)
				out_sc = 0.35 if is_gu_unit else 0.68
				bind_garment_tex = is_gu_unit
				nrm_str = 0.64
			"mat_cloth_white":
				base_c = Color(0.86, 0.84, 0.78) if is_wolf_boss else c_white
				rough_b = 0.36 if is_wolf_boss else 0.76
				rough_w = 0.60
				sheen_b = 0.30
				grain_t = 1
				out_sc = 0.28 if is_gu_unit else (0.45 if is_wolf_boss else 0.74)
				bind_garment_tex = is_gu_unit
				nrm_str = 0.36
			"mat_cloth_red":
				base_c = Color(0.66, 0.20, 0.17)
				rough_b = 0.72
				sheen_b = 0.42
				grain_t = 1
				out_sc = 0.68
			"mat_sole_felt":
				base_c = Color(0.79, 0.77, 0.71)
				rough_b = 0.90
				rough_w = 0.80
				out_sc = 0.60
			"mat_sole_ash":
				base_c = Color(0.24, 0.26, 0.26)
				rough_b = 0.88
				rough_w = 0.76
				out_sc = 0.62
				bind_garment_tex = is_gu_unit
				nrm_str = 0.35
			"mat_leather":
				base_c = c_belt
				rough_b = 0.52
				rough_w = 0.34
				spec_b = 0.32
				grain_t = 3 if is_basket else 2
				out_sc = 0.78
			"mat_leather_dark":
				base_c = Color(0.12, 0.14, 0.15) if is_gu_unit else Color(0.13, 0.12, 0.11)
				rough_b = 0.48
				rough_w = 0.34
				spec_b = 0.30
				grain_t = 2
				out_sc = 0.80
				bind_garment_tex = is_gu_unit
				nrm_str = 0.44
			"mat_bronze_dark":
				base_c = Color(0.35, 0.31, 0.25)
				met_b = 0.74
				rough_b = 0.36
				rough_w = 0.24
				spec_b = 0.50
				grain_t = 4
				out_sc = 0.52
			"mat_metal_gilt":
				base_c = Color(0.68, 0.53, 0.25)
				met_b = 0.80
				rough_b = 0.32
				rough_w = 0.22
				spec_b = 0.55
				grain_t = 4
				out_sc = 0.50
			"mat_metal_steel":
				base_c = Color(0.76, 0.81, 0.84)
				met_b = 0.88
				rough_b = 0.22
				rough_w = 0.16
				spec_b = 0.60
				grain_t = 4
				out_sc = 0.48
			"mat_blade_fuller":
				base_c = Color(0.18, 0.22, 0.24)
				met_b = 0.65
				rough_b = 0.40
				rough_w = 0.28
				spec_b = 0.42
				out_sc = 0.0
			"mat_jade":
				base_c = c_crown
				rough_b = 0.28
				rough_w = 0.18
				spec_b = 0.44
				sss_b = 0.36
				out_sc = 0.45
			"mat_jade_glow":
				base_c = Color(0.38, 0.80, 0.62)
				rough_b = 0.22
				spec_b = 0.50
				em_b = 0.92 if is_wolf_boss else 0.48
				out_sc = 0.0
			"mat_ebony_wood":
				base_c = Color(0.13, 0.14, 0.15) if is_gu_unit else Color(0.13, 0.10, 0.09)
				rough_b = 0.38
				rough_w = 0.26
				grain_t = 3
				out_sc = 0.58
				bind_garment_tex = is_gu_unit
				nrm_str = 0.36

		var crev_c: Color = base_c.darkened(0.46)
		var wear_c: Color = base_c.lightened(0.16)
		if m_name == "mat_skin_face" or m_name == "mat_skin_body":
			crev_c = Color(base_c.r * 0.72, base_c.g * 0.58, base_c.b * 0.54)
			wear_c = base_c.lightened(0.07)

		sm.set_shader_parameter("albedo_base", base_c)
		sm.set_shader_parameter("albedo_crevice", crev_c)
		sm.set_shader_parameter("albedo_wear", wear_c)
		sm.set_shader_parameter("roughness_base", rough_b)
		sm.set_shader_parameter("roughness_wear", rough_w)
		sm.set_shader_parameter("metallic_base", met_b)
		sm.set_shader_parameter("specular_base", spec_b)
		sm.set_shader_parameter("sss_strength", sss_b)
		sm.set_shader_parameter("cloth_sheen", sheen_b)
		sm.set_shader_parameter("aniso_hair", aniso_b)
		sm.set_shader_parameter("rain_damp_strength", 0.0 if (is_basket or p_sprite_id.begins_with("prop_gu_")) else 0.18)
		sm.set_shader_parameter("emissive_boost", em_b)
		sm.set_shader_parameter("micro_grain_type", grain_t)

		if bind_garment_tex and gu_g_alb != null and gu_g_nrm != null:
			sm.set_shader_parameter("use_garment_tex", true)
			sm.set_shader_parameter("garment_albedo_ao_tex", gu_g_alb)
			sm.set_shader_parameter("garment_norm_rough_tex", gu_g_nrm)
			sm.set_shader_parameter("tex_normal_strength", nrm_str)
		if bind_face_tex and gu_f_alb != null:
			sm.set_shader_parameter("use_face_iris_tex", true)
			sm.set_shader_parameter("is_eye_iris_surface", bind_eye_surface)
			sm.set_shader_parameter("face_iris_tex", gu_f_alb)
			if gu_f_nrm != null:
				sm.set_shader_parameter("face_norm_rough_tex", gu_f_nrm)
			sm.set_shader_parameter("tex_normal_strength", nrm_str)

		if out_sc > 0.02:
			om.set_shader_parameter("mat_outline_scale", out_sc)
			sm.next_pass = om
			outline_mats.append(om)
		actor_mats.append(sm)

	return {
		"actor_mats": actor_mats,
		"outline_mats": outline_mats,
	}



static func make_dark_lacquer_regalia_material() -> Dictionary:
	var pbr_sh: Shader = load("res://src/presentation/shaders_3d/pbr_song_actor.gdshader") as Shader
	var out_sh: Shader = load("res://src/presentation/shaders_3d/pbr_ink_outline.gdshader") as Shader
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = pbr_sh
	sm.set_shader_parameter("albedo_base", Color(0.14, 0.14, 0.15))
	sm.set_shader_parameter("albedo_crevice", Color(0.06, 0.06, 0.07))
	sm.set_shader_parameter("albedo_wear", Color(0.32, 0.28, 0.21))
	sm.set_shader_parameter("roughness_base", 0.42)
	sm.set_shader_parameter("roughness_wear", 0.28)
	sm.set_shader_parameter("metallic_base", 0.18)
	sm.set_shader_parameter("specular_base", 0.35)
	sm.set_shader_parameter("micro_grain_type", 3)
	sm.set_shader_parameter("rain_damp_strength", 0.08)

	var om: ShaderMaterial = ShaderMaterial.new()
	om.shader = out_sh
	om.set_shader_parameter("ink_color", Color(0.07, 0.08, 0.09, 1.0))
	om.set_shader_parameter("outline_width", 0.0040)
	om.set_shader_parameter("mat_outline_scale", 0.65)
	sm.next_pass = om
	return {"actor_mat": sm, "outline_mat": om}
