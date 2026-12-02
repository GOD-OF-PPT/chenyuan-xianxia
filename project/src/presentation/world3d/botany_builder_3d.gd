class_name SongBotanyBuilder3D
extends RefCounted
## 子系统 4（AB-12 / TA-07）：去塑料化宋明园林古樟、烟雨垂柳、潇湘修竹与叠石花草精工单元
## 1. 采样 512×512 RGB 外扩 + 保覆盖率 Mipmap 植物透贴（拉远绝不变稀、不断线、无黑/白毛边）；
## 2. 全植被（古樟团冠、垂柳丝绦、修竹个字叶簇）统一采用朝树冠球心外侧发散的球面法线（Crown Normal）；
## 3. 根暗尖亮 AO 渐变 + 株间三层宋画矿物绿微差（苍翠、嫩竹、老叶）+ 迎光透射 + 树根/竹丛丝滑接触暗影垫。

const COL_BARK_DARK: Color = Color(0.19, 0.14, 0.11, 0.65)
const COL_BARK_LIGHT: Color = Color(0.32, 0.24, 0.18, 0.65)
const COL_CULM_DEEP: Color = Color(0.20, 0.30, 0.21, 0.65)
const COL_CULM_LIGHT: Color = Color(0.35, 0.44, 0.29, 0.65)
const COL_CULM_AGED: Color = Color(0.42, 0.42, 0.26, 0.65)
const COL_NODE_RING: Color = Color(0.46, 0.50, 0.35, 0.65)
const COL_ROCK_SLATE: Color = Color(0.28, 0.34, 0.36, 0.25)

# 宋画矿物绿三层株间/簇间色相微差：苍翠（深松青碧）、嫩竹（暖汁橄榄）、老叶（秋赭苍艾）
const HUE_CANGCUI: Color = Color(0.76, 0.90, 0.80, 1.0)
const HUE_NENZHU: Color = Color(0.92, 0.96, 0.74, 1.0)
const HUE_LAOYE: Color = Color(0.86, 0.84, 0.66, 1.0)

static var _camphor_mat_shared: ShaderMaterial = null
static var _bamboo_mat_shared: ShaderMaterial = null
static var _foliage_materials: Array[ShaderMaterial] = []


static func _pick_mineral_hue(idx: int) -> Color:
	var m: int = posmod(idx, 3)
	if m == 0:
		return HUE_CANGCUI
	elif m == 1:
		return HUE_NENZHU
	return HUE_LAOYE


static func _make_foliage_mat(tex: Texture2D, sway: float = 0.050, alpha_ref: float = 0.38) -> ShaderMaterial:
	var sh: Shader = load("res://src/presentation/shaders_3d/foliage_ink_card.gdshader") as Shader
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = sh
	if tex != null:
		m.set_shader_parameter("foliage_tex", tex)
	m.set_shader_parameter("sway_strength", sway)
	m.set_shader_parameter("alpha_ref", alpha_ref)
	if DisplayServer.get_name() != "headless" and ResourceLoader.exists("res://assets/world_3d/tex_cloud_bamboo_gobo.png"):
		m.set_shader_parameter("gobo_tex", load("res://assets/world_3d/tex_cloud_bamboo_gobo.png") as Texture2D)
		m.set_shader_parameter("use_gobo", true)
	_foliage_materials.append(m)
	return m


static func get_camphor_shared_mat() -> ShaderMaterial:
	if _camphor_mat_shared != null:
		return _camphor_mat_shared
	_camphor_mat_shared = _make_foliage_mat(ProceduralTexAtelier3D.get_camphor_foliage_tex(), 0.045, 0.38)
	return _camphor_mat_shared


static func get_bamboo_shared_mat() -> ShaderMaterial:
	if _bamboo_mat_shared != null:
		return _bamboo_mat_shared
	_bamboo_mat_shared = _make_foliage_mat(ProceduralTexAtelier3D.get_bamboo_sprig_tex(), 0.058, 0.38)
	return _bamboo_mat_shared


static func make_fading_canopy_mat(is_willow: bool = false) -> ShaderMaterial:
	var tex: Texture2D = ProceduralTexAtelier3D.get_willow_frond_tex() if is_willow else ProceduralTexAtelier3D.get_camphor_foliage_tex()
	return _make_foliage_mat(tex, 0.072 if is_willow else 0.045, 0.36 if is_willow else 0.38)


static func step_wind_time(anim_clock: float) -> void:
	for i: int in range(_foliage_materials.size() - 1, -1, -1):
		var m: ShaderMaterial = _foliage_materials[i]
		if m == null or not is_instance_valid(m):
			_foliage_materials.remove_at(i)
		else:
			m.set_shader_parameter("anim_time", anim_clock)


## 绘制二次贝塞尔弯曲平滑圆管（用于盘根、古木主干、分岔枝干与弯曲竹竿）
static func add_bezier_branch_to_st(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	r0: float,
	r2: float,
	radial_segs: int,
	len_rings: int,
	col0: Color,
	col2: Color
) -> void:
	var prev_center: Vector3 = p0
	var prev_right: Vector3 = Vector3.RIGHT
	var prev_fwd: Vector3 = Vector3.BACK
	var prev_r: float = r0

	for ri: int in range(len_rings + 1):
		var t: float = float(ri) / float(len_rings)
		var omt: float = 1.0 - t
		var cur_c: Vector3 = omt * omt * p0 + 2.0 * omt * t * p1 + t * t * p2
		var tang: Vector3 = (2.0 * omt * (p1 - p0) + 2.0 * t * (p2 - p1)).normalized()
		if tang.length_squared() < 0.001:
			tang = Vector3.UP
		var cur_right: Vector3
		if ri == 0:
			var ref0: Vector3 = Vector3.BACK if absf(tang.dot(Vector3.UP)) > 0.90 else Vector3.UP
			cur_right = tang.cross(ref0).normalized()
		else:
			cur_right = prev_right - tang * prev_right.dot(tang)
			if cur_right.length_squared() < 0.0001:
				var ref_fb: Vector3 = Vector3.BACK if absf(tang.dot(Vector3.UP)) > 0.90 else Vector3.UP
				cur_right = tang.cross(ref_fb)
			cur_right = cur_right.normalized()
		var cur_fwd: Vector3 = cur_right.cross(tang).normalized()
		var cur_r: float = lerpf(r0, r2, pow(t, 0.85))

		if ri > 0:
			var t_prev: float = float(ri - 1) / float(len_rings)
			var c_a: Color = col0.lerp(col2, t_prev)
			var c_b: Color = col0.lerp(col2, t)
			var ao_a: float = lerpf(0.62, 0.94, t_prev)
			var ao_b: float = lerpf(0.62, 0.94, t)
			for s: int in range(radial_segs):
				var a0: float = float(s) / float(radial_segs) * TAU
				var a1: float = float(s + 1) / float(radial_segs) * TAU
				var d0_p: Vector3 = (prev_right * cos(a0) + prev_fwd * sin(a0)).normalized()
				var d1_p: Vector3 = (prev_right * cos(a1) + prev_fwd * sin(a1)).normalized()
				var d0_c: Vector3 = (cur_right * cos(a0) + cur_fwd * sin(a0)).normalized()
				var d1_c: Vector3 = (cur_right * cos(a1) + cur_fwd * sin(a1)).normalized()

				var b0: Vector3 = prev_center + d0_p * prev_r
				var b1: Vector3 = prev_center + d1_p * prev_r
				var u0_v: Vector3 = cur_c + d0_c * cur_r
				var u1_v: Vector3 = cur_c + d1_c * cur_r
				var uv_u0: float = float(s) / float(radial_segs)
				var uv_u1: float = float(s + 1) / float(radial_segs)
				ProceduralMeshLib3D.emit_oriented_tri(st, b0, u0_v, u1_v, Vector2(uv_u0, t_prev), Vector2(uv_u0, t), Vector2(uv_u1, t), d0_p, d0_c, d1_c, c_a, c_b, c_b, Vector3(ao_a, ao_b, ao_b))
				ProceduralMeshLib3D.emit_oriented_tri(st, b0, u1_v, b1, Vector2(uv_u0, t_prev), Vector2(uv_u1, t), Vector2(uv_u1, t_prev), d0_p, d1_c, d1_p, c_a, c_b, c_a, Vector3(ao_a, ao_b, ao_a))

		prev_center = cur_c
		prev_right = cur_right
		prev_fwd = cur_fwd
		prev_r = cur_r


## 发射球面树冠发散法线（Crown Normal）工笔树冠团簇片（内暗外亮体积层次，隐去平面插片棱线）
static func add_foliage_cloud_puff(
	st: SurfaceTool,
	puff_center: Vector3,
	puff_radius: float,
	card_count: int,
	card_size: float,
	rng: RandomNumberGenerator,
	tint: Color,
	tree_core: Vector3
) -> void:
	for ci: int in range(card_count):
		var y_norm: float = 1.0 - (float(ci) + 0.5) / float(card_count) * 1.56
		y_norm = clampf(y_norm, -0.44, 0.98)
		var r_lat: float = sqrt(maxf(0.02, 1.0 - y_norm * y_norm))
		var phi: float = float(ci) * 2.39996 + rng.randf_range(-0.32, 0.32)
		var dir: Vector3 = Vector3(cos(phi) * r_lat, y_norm, sin(phi) * r_lat).normalized()
		var radial_jit: float = rng.randf_range(0.74, 1.12)
		# 宋画“平远层云式”扁平枝叶团（垂直压扁为 0.44，让下层虬曲苍黑树枝自然透出留白！）
		var pos: Vector3 = puff_center + Vector3(dir.x * puff_radius * 1.06, dir.y * puff_radius * 0.44, dir.z * puff_radius * 1.06) * radial_jit

		var cam_look: Vector3 = Vector3(0.0, 0.58, 0.81).normalized()
		var face_n: Vector3 = (dir * 0.46 + cam_look * 0.54).normalized()
		var roll_a: float = rng.randf_range(-PI, PI)
		var up_ref: Vector3 = Vector3(sin(roll_a), cos(roll_a), 0.15 * sin(roll_a * 2.0)).normalized()
		var right_v: Vector3 = up_ref.cross(face_n).normalized()
		if right_v.length_squared() < 0.01:
			right_v = Vector3.RIGHT
		var up_v: Vector3 = face_n.cross(right_v).normalized()

		var hs: float = card_size * 0.5 * rng.randf_range(0.88, 1.18)
		var bow: Vector3 = face_n * (hs * 0.24)
		var tl: Vector3 = pos - right_v * hs + up_v * hs - bow
		var tr_p: Vector3 = pos + right_v * hs + up_v * hs - bow
		var br: Vector3 = pos + right_v * hs - up_v * hs - bow
		var bl: Vector3 = pos - right_v * hs - up_v * hs - bow
		var mid_p: Vector3 = pos + bow

		# 球面树冠发散法线（Crown Normal）：所有叶片顶点法线从整棵大树下腹球心向外辐射！
		var norm_origin: Vector3 = puff_center.lerp(tree_core, 0.58) - Vector3(0.0, puff_radius * 0.48, 0.0)
		var n_tl: Vector3 = (tl - norm_origin).normalized()
		var n_tr: Vector3 = (tr_p - norm_origin).normalized()
		var n_br: Vector3 = (br - norm_origin).normalized()
		var n_bl: Vector3 = (bl - norm_origin).normalized()
		var n_mid: Vector3 = (mid_p - norm_origin).normalized()

		# 根暗尖亮 AO（下腹与内膛深沉 0.18，树冠迎光顶梢通透 0.98）
		var crown_rel_y: float = clampf((pos.y - (tree_core.y - puff_radius * 0.85)) / maxf(0.8, puff_radius * 2.1), 0.0, 1.0)
		var ao_top: float = clampf(0.32 + crown_rel_y * 0.48 + maxf(0.0, dir.y) * 0.20, 0.20, 1.0)
		var ao_bot: float = clampf(ao_top - 0.26, 0.14, 0.90)
		var sub_hue: Color = tint.lerp(_pick_mineral_hue(ci), 0.28)
		var c_top: Color = Color(sub_hue.r, sub_hue.g, sub_hue.b, ao_top)
		var c_bot: Color = Color(sub_hue.r * 0.84, sub_hue.g * 0.88, sub_hue.b * 0.88, ao_bot)
		var c_mid: Color = Color(sub_hue.r, sub_hue.g, sub_hue.b, (ao_top + ao_bot) * 0.52)

		var u_l: float = 0.0 if (ci % 2 == 0) else 1.0
		var u_r: float = 1.0 - u_l
		ProceduralMeshLib3D.emit_oriented_tri(st, tl, tr_p, mid_p, Vector2(u_l, 0.0), Vector2(u_r, 0.0), Vector2(0.5, 0.5), n_tl, n_tr, n_mid, c_top, c_top, c_mid)
		ProceduralMeshLib3D.emit_oriented_tri(st, tr_p, br, mid_p, Vector2(u_r, 0.0), Vector2(u_r, 1.0), Vector2(0.5, 0.5), n_tr, n_br, n_mid, c_top, c_bot, c_mid)
		ProceduralMeshLib3D.emit_oriented_tri(st, br, bl, mid_p, Vector2(u_r, 1.0), Vector2(u_l, 1.0), Vector2(0.5, 0.5), n_br, n_bl, n_mid, c_bot, c_bot, c_mid)
		ProceduralMeshLib3D.emit_oriented_tri(st, bl, tl, mid_p, Vector2(u_l, 1.0), Vector2(u_l, 0.0), Vector2(0.5, 0.5), n_bl, n_tl, n_mid, c_bot, c_top, c_mid)


## ==================== 1. 宋画虬枝古樟树 / 江南烟雨垂柳 ====================

static var _tree_mesh_cache: Dictionary = {}
static var _bamboo_mesh_cache: Dictionary = {}


static func spawn_camphor_or_willow_tree(
	parent: Node3D,
	node_name: String,
	pos_3d: Vector3,
	scale_s: float = 1.0,
	seed_val: int = 101,
	is_willow: bool = false
) -> Dictionary:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	parent.add_child(root)

	var canopy_mat: ShaderMaterial = make_fading_canopy_mat(false)
	var tree_hue: Color = _pick_mineral_hue(seed_val)
	canopy_mat.set_shader_parameter("tint_color", tree_hue)
	if DisplayServer.get_name() == "headless":
		return {"root": root, "roof_mat": canopy_mat}

	var tkey: String = "%.2f_%d_%d" % [scale_s, seed_val, 1 if is_willow else 0]
	var trunk_mesh: ArrayMesh = null
	var canopy_mesh: ArrayMesh = null
	var willow_mesh: ArrayMesh = null

	if _tree_mesh_cache.has(tkey):
		var cd: Dictionary = _tree_mesh_cache[tkey] as Dictionary
		trunk_mesh = cd["trunk"] as ArrayMesh
		canopy_mesh = cd["canopy"] as ArrayMesh
		willow_mesh = cd.get("willow", null) as ArrayMesh
	else:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = seed_val

		var trunk_st: SurfaceTool = SurfaceTool.new()
		trunk_st.begin(Mesh.PRIMITIVE_TRIANGLES)

		var lean_x: float = rng.randf_range(-0.34, 0.42) * scale_s + (0.28 * scale_s if is_willow else 0.0)
		var lean_z: float = rng.randf_range(-0.18, 0.24) * scale_s
		var fork_p: Vector3 = Vector3(lean_x, 2.22 * scale_s, lean_z)

		# 5 道苍劲板根抓地
		for ri: int in range(5):
			var ra: float = float(ri) * TAU / 5.0 + rng.randf_range(-0.26, 0.26)
			var r_out: Vector3 = Vector3(cos(ra) * 0.88 * scale_s, -0.04, sin(ra) * 0.88 * scale_s)
			var r_mid: Vector3 = Vector3(cos(ra) * 0.38 * scale_s, 0.28 * scale_s, sin(ra) * 0.38 * scale_s)
			var r_top: Vector3 = Vector3(cos(ra) * 0.16 * scale_s, 0.76 * scale_s, sin(ra) * 0.16 * scale_s)
			add_bezier_branch_to_st(trunk_st, r_out, r_mid, r_top, 0.09 * scale_s, 0.19 * scale_s, 7, 4, COL_BARK_DARK, COL_BARK_LIGHT)

		add_bezier_branch_to_st(
			trunk_st,
			Vector3(0.0, -0.05, 0.0),
			Vector3(lean_x * 0.44, 1.12 * scale_s, lean_z * 0.44),
			fork_p,
			0.38 * scale_s,
			0.24 * scale_s,
			10,
			6,
			COL_BARK_DARK,
			COL_BARK_LIGHT
		)

		# 横斜伸展的宋画虬曲主枝与外探叉枝（疏林见骨：树冠扁平上浮于枝梢，清晰露出深褐苍劲枝干！）
		var branch_specs: Array[Vector3] = [
			Vector3(-1.82, 3.42, 0.46),
			Vector3(1.86, 3.54, 0.38),
			Vector3(-0.96, 4.18, -1.04),
			Vector3(1.04, 4.26, -0.92),
			Vector3(0.14, 4.68, 0.24),
		]
		var puff_centers: Array[Vector3] = []
		for bi: int in range(branch_specs.size()):
			var b_rel: Vector3 = branch_specs[bi] * scale_s
			var b_end: Vector3 = Vector3(
				b_rel.x + lean_x * 0.65 + rng.randf_range(-0.14, 0.14) * scale_s,
				b_rel.y + rng.randf_range(-0.12, 0.12) * scale_s,
				b_rel.z + lean_z * 0.65 + rng.randf_range(-0.14, 0.14) * scale_s
			)
			var b_ctrl: Vector3 = fork_p.lerp(b_end, 0.46) + Vector3(b_rel.x * 0.22, -0.08 * scale_s, 0.0)
			add_bezier_branch_to_st(trunk_st, fork_p, b_ctrl, b_end, 0.17 * scale_s, 0.052 * scale_s, 8, 6, COL_BARK_LIGHT, COL_BARK_DARK)
			var sub_dir: Vector3 = Vector3(b_rel.x, 0.36 * scale_s, b_rel.z).normalized()
			var sub_tip: Vector3 = b_ctrl.lerp(b_end, 0.56) + sub_dir * (0.64 * scale_s)
			add_bezier_branch_to_st(trunk_st, b_ctrl.lerp(b_end, 0.42), b_ctrl.lerp(sub_tip, 0.5), sub_tip, 0.085 * scale_s, 0.026 * scale_s, 6, 4, COL_BARK_DARK, COL_BARK_LIGHT)
			puff_centers.append(b_end + Vector3(0.0, 0.26 * scale_s, 0.0))
		trunk_mesh = trunk_st.commit()

		var canopy_st: SurfaceTool = SurfaceTool.new()
		canopy_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var tree_core: Vector3 = Vector3(lean_x, 3.82 * scale_s, lean_z)
		for pi: int in range(puff_centers.size()):
			var pc: Vector3 = puff_centers[pi]
			var pr: float = (1.06 if pi < 4 else 1.22) * scale_s
			if is_willow:
				pr *= 0.90
			var tint_p: Color = _pick_mineral_hue(seed_val + pi)
			add_foliage_cloud_puff(canopy_st, pc, pr, 6 if is_willow else 8, 1.32 * scale_s, rng, tint_p, tree_core)
		canopy_mesh = canopy_st.commit()

		if is_willow:
			var w_st: SurfaceTool = SurfaceTool.new()
			w_st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for wi: int in range(22):
				var wa: float = float(wi) / 22.0 * TAU + rng.randf_range(-0.08, 0.08)
				var is_upper: bool = (wi % 2 == 0)
				var wr: float = (rng.randf_range(0.95, 1.55) if is_upper else rng.randf_range(1.38, 2.08)) * scale_s
				var wy_off: float = (rng.randf_range(0.35, 0.78) if is_upper else rng.randf_range(-0.20, 0.25)) * scale_s
				var w_top: Vector3 = tree_core + Vector3(cos(wa) * wr, wy_off, sin(wa) * wr * 0.88)
				var w_h: float = rng.randf_range(1.75, 2.38) * scale_s
				var w_w: float = 1.12 * scale_s
				var out_rad: Vector3 = Vector3(cos(wa), 0.0, sin(wa))
				var right_w: Vector3 = Vector3(cos(wa + PI * 0.5), 0.0, sin(wa + PI * 0.5)) * (w_w * 0.5)
				# 拱曲垂柳丝绦（中段向外微拱 + 球面发散法线，杜绝直板挂面感！）
				var tl_w: Vector3 = w_top - right_w
				var tr_w: Vector3 = w_top + right_w
				var mid_l: Vector3 = tl_w - Vector3(0.0, w_h * 0.48, 0.0) + out_rad * (0.16 * scale_s)
				var mid_r: Vector3 = tr_w - Vector3(0.0, w_h * 0.48, 0.0) + out_rad * (0.16 * scale_s)
				var bl_w: Vector3 = tl_w - Vector3(0.0, w_h, 0.0) + out_rad * (0.08 * scale_s)
				var br_w: Vector3 = tr_w - Vector3(0.0, w_h, 0.0) + out_rad * (0.08 * scale_s)

				var norm_org: Vector3 = tree_core - Vector3(0.0, 0.85 * scale_s, 0.0)
				var n_tl: Vector3 = (tl_w - norm_org).normalized()
				var n_tr: Vector3 = (tr_w - norm_org).normalized()
				var n_ml: Vector3 = (mid_l - norm_org).normalized()
				var n_mr: Vector3 = (mid_r - norm_org).normalized()
				var n_bl: Vector3 = (bl_w - norm_org + Vector3(0.0, 0.35, 0.0)).normalized()
				var n_br: Vector3 = (br_w - norm_org + Vector3(0.0, 0.35, 0.0)).normalized()

				var w_hue: Color = _pick_mineral_hue(wi + 1)
				var c_wt: Color = Color(w_hue.r * 0.86, w_hue.g * 0.92, w_hue.b * 0.84, 0.58)
				var c_wm: Color = Color(w_hue.r * 0.94, w_hue.g * 0.98, w_hue.b * 0.88, 0.78)
				var c_wb: Color = Color(w_hue.r, w_hue.g * 1.02, w_hue.b * 0.90, 0.92)
				ProceduralMeshLib3D.emit_oriented_tri(w_st, tl_w, tr_w, mid_r, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 0.5), n_tl, n_tr, n_mr, c_wt, c_wt, c_wm)
				ProceduralMeshLib3D.emit_oriented_tri(w_st, tl_w, mid_r, mid_l, Vector2(0.0, 0.0), Vector2(1.0, 0.5), Vector2(0.0, 0.5), n_tl, n_mr, n_ml, c_wt, c_wm, c_wm)
				ProceduralMeshLib3D.emit_oriented_tri(w_st, mid_l, mid_r, br_w, Vector2(0.0, 0.5), Vector2(1.0, 0.5), Vector2(1.0, 1.0), n_ml, n_mr, n_br, c_wm, c_wm, c_wb)
				ProceduralMeshLib3D.emit_oriented_tri(w_st, mid_l, br_w, bl_w, Vector2(0.0, 0.5), Vector2(1.0, 1.0), Vector2(0.0, 1.0), n_ml, n_br, n_bl, c_wm, c_wb, c_wb)
			willow_mesh = w_st.commit()

		_tree_mesh_cache[tkey] = {"trunk": trunk_mesh, "canopy": canopy_mesh, "willow": willow_mesh}

	SongArchBuilder3D.spawn_contact_shadow_disc_node(root, 1.72 * scale_s, 0.88, Vector3.ZERO)

	var trunk_mi: MeshInstance3D = MeshInstance3D.new()
	trunk_mi.name = "TreeTrunkMesh"
	trunk_mi.mesh = trunk_mesh
	trunk_mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	root.add_child(trunk_mi)

	var canopy_mi: MeshInstance3D = MeshInstance3D.new()
	canopy_mi.name = "TreeCanopyMesh"
	canopy_mi.mesh = canopy_mesh
	canopy_mi.material_override = canopy_mat
	root.add_child(canopy_mi)

	if is_willow and willow_mesh != null:
		var w_mi: MeshInstance3D = MeshInstance3D.new()
		w_mi.name = "WillowFrondsMesh"
		w_mi.mesh = willow_mesh
		var w_mat: ShaderMaterial = make_fading_canopy_mat(true)
		w_mat.set_shader_parameter("tint_color", HUE_NENZHU)
		w_mi.material_override = w_mat
		root.add_child(w_mi)

	return {"root": root, "roof_mat": canopy_mat}


## ==================== 2. 潇湘水墨修竹丛（苍翠/嫩竹/老竿分株微差 + 立体竹节环 + 球冠法线个字叶簇 + 接地软暗影） ====================

static func spawn_bamboo_grove(
	parent: Node3D,
	node_name: String,
	pos_3d: Vector3,
	culm_count: int = 8,
	seed_val: int = 202
) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	parent.add_child(root)
	if DisplayServer.get_name() == "headless":
		return root

	var bkey: String = "%d_%d" % [culm_count, seed_val % 5]
	var culm_mesh: ArrayMesh = null
	var leaf_mesh: ArrayMesh = null
	if _bamboo_mesh_cache.has(bkey):
		var bd: Dictionary = _bamboo_mesh_cache[bkey] as Dictionary
		culm_mesh = bd["culm"] as ArrayMesh
		leaf_mesh = bd["leaf"] as ArrayMesh
	else:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 200 + (seed_val % 5)

		var culm_st: SurfaceTool = SurfaceTool.new()
		culm_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var leaf_st: SurfaceTool = SurfaceTool.new()
		leaf_st.begin(Mesh.PRIMITIVE_TRIANGLES)

		# 整丛修竹的球面树冠受光中心（令每片竹叶簇顶点法线朝外发散，根除平面纸片感！）
		var grove_crown_core: Vector3 = Vector3(0.0, 2.75, 0.0)

		for ci: int in range(culm_count):
			var ang: float = float(ci) / float(maxi(1, culm_count)) * TAU + rng.randf_range(-0.25, 0.25)
			var rad: float = rng.randf_range(0.18, 0.92)
			var base_p: Vector3 = Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
			var h_tot: float = rng.randf_range(3.6, 5.2)
			var bend_dir: Vector2 = Vector2(cos(ang), sin(ang)) * rng.randf_range(0.42, 0.85)
			var mid_p: Vector3 = base_p + Vector3(bend_dir.x * 0.35, h_tot * 0.54, bend_dir.y * 0.35)
			var tip_p: Vector3 = base_p + Vector3(bend_dir.x, h_tot, bend_dir.y)

			var culm_top_c: Color = COL_CULM_AGED if (ci % 3 == 2) else COL_CULM_LIGHT
			add_bezier_branch_to_st(culm_st, base_p, mid_p, tip_p, 0.068, 0.025, 7, 6, COL_CULM_DEEP, culm_top_c)
			var culm_hue: Color = _pick_mineral_hue(ci + seed_val)

			var node_cnt: int = int(floor(h_tot / 0.65))
			for ni: int in range(1, node_cnt + 1):
				var nt: float = float(ni) / float(node_cnt + 1)
				var omt: float = 1.0 - nt
				var np: Vector3 = omt * omt * base_p + 2.0 * omt * nt * mid_p + nt * nt * tip_p
				var nr: float = lerpf(0.076, 0.033, nt)
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(culm_st, np - Vector3(0.0, 0.018, 0.0), np + Vector3(0.0, 0.018, 0.0), nr, nr, 7, COL_NODE_RING, COL_NODE_RING, false)

				if nt >= 0.44:
					for si: int in range(2):
						var la: float = ang + float(ni * 2 + si) * 2.18
						var l_center: Vector3 = np + Vector3(cos(la) * 0.44, 0.10, sin(la) * 0.44)
						var out_d: Vector3 = (l_center - grove_crown_core).normalized()
						var cam_f: Vector3 = (out_d * 0.48 + Vector3(0.0, 0.54, 0.76)).normalized()
						var right_l: Vector3 = Vector3.UP.cross(cam_f).normalized()
						if right_l.length_squared() < 0.01:
							right_l = Vector3.RIGHT
						var up_l: Vector3 = cam_f.cross(right_l).normalized()
						var hs_l: float = rng.randf_range(0.58, 0.78)
						var bow_b: Vector3 = cam_f * (hs_l * 0.22)

						var tl_b: Vector3 = l_center - right_l * hs_l + up_l * hs_l * 0.86 - bow_b
						var tr_b: Vector3 = l_center + right_l * hs_l + up_l * hs_l * 0.86 - bow_b
						var br_b: Vector3 = l_center + right_l * hs_l - up_l * hs_l * 1.04 - bow_b
						var bl_b: Vector3 = l_center - right_l * hs_l - up_l * hs_l * 1.04 - bow_b
						var mid_b: Vector3 = l_center + bow_b

						# 5 顶点拱形竹叶扇面 + 球面发散 Crown Normal（彻底消除平面法线竹叶卡片感！）
						var n_tl: Vector3 = (tl_b - grove_crown_core).normalized()
						var n_tr: Vector3 = (tr_b - grove_crown_core).normalized()
						var n_br: Vector3 = (br_b - grove_crown_core).normalized()
						var n_bl: Vector3 = (bl_b - grove_crown_core).normalized()
						var n_md: Vector3 = (mid_b - grove_crown_core).normalized()

						var ao_hi: float = clampf(0.34 + nt * 0.64, 0.30, 1.0)
						var ao_lo: float = clampf(ao_hi - 0.22, 0.20, 0.88)
						var c_hi: Color = Color(culm_hue.r, culm_hue.g, culm_hue.b, ao_hi)
						var c_lo: Color = Color(culm_hue.r * 0.86, culm_hue.g * 0.89, culm_hue.b * 0.88, ao_lo)
						var c_md: Color = Color(culm_hue.r, culm_hue.g, culm_hue.b, (ao_hi + ao_lo) * 0.52)
						var u_flip: float = 0.0 if ((ni + si) % 2 == 0) else 1.0
						var u_opp: float = 1.0 - u_flip

						ProceduralMeshLib3D.emit_oriented_tri(leaf_st, tl_b, tr_b, mid_b, Vector2(u_flip, 0.0), Vector2(u_opp, 0.0), Vector2(0.5, 0.5), n_tl, n_tr, n_md, c_hi, c_hi, c_md)
						ProceduralMeshLib3D.emit_oriented_tri(leaf_st, tr_b, br_b, mid_b, Vector2(u_opp, 0.0), Vector2(u_opp, 1.0), Vector2(0.5, 0.5), n_tr, n_br, n_md, c_hi, c_lo, c_md)
						ProceduralMeshLib3D.emit_oriented_tri(leaf_st, br_b, bl_b, mid_b, Vector2(u_opp, 1.0), Vector2(u_flip, 1.0), Vector2(0.5, 0.5), n_br, n_bl, n_md, c_lo, c_lo, c_md)
						ProceduralMeshLib3D.emit_oriented_tri(leaf_st, bl_b, tl_b, mid_b, Vector2(u_flip, 1.0), Vector2(u_flip, 0.0), Vector2(0.5, 0.5), n_bl, n_tl, n_md, c_lo, c_hi, c_md)

		for shi: int in range(2):
			var sp: Vector3 = Vector3(-0.35 + float(shi) * 0.72, 0.0, 0.28 - float(shi) * 0.42)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(culm_st, sp, sp + Vector3(0.04, 0.38, 0.02), 0.085, 0.012, 7, Color(0.34, 0.26, 0.16, 0.65), COL_CULM_AGED)

		culm_mesh = culm_st.commit()
		leaf_mesh = leaf_st.commit()
		_bamboo_mesh_cache[bkey] = {"culm": culm_mesh, "leaf": leaf_mesh}

	root.rotation_degrees.y = float((seed_val % 7) * 14 - 42)
	SongArchBuilder3D.spawn_contact_shadow_disc_node(root, 1.38, 0.82, Vector3.ZERO)

	var culm_mi: MeshInstance3D = MeshInstance3D.new()
	culm_mi.name = "BambooCulmsMesh"
	culm_mi.mesh = culm_mesh
	culm_mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	root.add_child(culm_mi)

	var leaf_mi: MeshInstance3D = MeshInstance3D.new()
	leaf_mi.name = "BambooLeavesMesh"
	leaf_mi.mesh = leaf_mesh
	leaf_mi.material_override = get_bamboo_shared_mat()
	root.add_child(leaf_mi)

	return root


## ==================== 3. 宋明园林叠石花坛与菖蒲兰草簇 ====================

static func spawn_garden_rockery(
	parent: Node3D,
	node_name: String,
	pos_3d: Vector3,
	scale_s: float = 1.0,
	seed_val: int = 303
) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	parent.add_child(root)
	if DisplayServer.get_name() == "headless":
		return root

	var rkey: String = "rock_%.2f_%d" % [scale_s, seed_val % 4]
	var rock_mesh: ArrayMesh = null
	var shrub_mesh: ArrayMesh = null
	if _bamboo_mesh_cache.has(rkey):
		var rd_c: Dictionary = _bamboo_mesh_cache[rkey] as Dictionary
		rock_mesh = rd_c["rock"] as ArrayMesh
		shrub_mesh = rd_c["shrub"] as ArrayMesh
	else:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = seed_val

		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		var rock_defs: Array[Array] = [
			[Vector3(-0.32, 0.0, -0.18), 0.56, 1.25],
			[Vector3(0.38, 0.0, 0.16), 0.48, 0.85],
			[Vector3(-0.05, 0.0, 0.38), 0.38, 0.52],
		]
		for rd: Array in rock_defs:
			var rp: Vector3 = (rd[0] as Vector3) * scale_s
			var rr: float = float(rd[1]) * scale_s
			var rh: float = float(rd[2]) * scale_s
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, rp, rp + Vector3(0.0, rh * 0.55, 0.0), rr, rr * 0.86, 10, COL_ROCK_SLATE.darkened(0.18), COL_ROCK_SLATE)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, rp + Vector3(0.0, rh * 0.52, 0.0), rp + Vector3(0.05 * scale_s, rh, 0.0), rr * 0.86, rr * 0.32, 10, COL_ROCK_SLATE, COL_ROCK_SLATE.lightened(0.10))

		for fi: int in range(11):
			var fa: float = float(fi) / 11.0 * TAU
			var fbase: Vector3 = Vector3(0.42 * scale_s, 0.02, 0.32 * scale_s) + Vector3(cos(fa) * 0.14, 0.0, sin(fa) * 0.14) * scale_s
			var ftip: Vector3 = fbase + Vector3(cos(fa) * 0.44, rng.randf_range(0.45, 0.76), sin(fa) * 0.44) * scale_s
			add_bezier_branch_to_st(st, fbase, fbase.lerp(ftip, 0.5) + Vector3(0.0, 0.16 * scale_s, 0.0), ftip, 0.042 * scale_s, 0.008 * scale_s, 5, 3, COL_CULM_DEEP, COL_CULM_LIGHT)
		rock_mesh = st.commit()

		var shrub_st: SurfaceTool = SurfaceTool.new()
		shrub_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var spuff: Vector3 = Vector3(-0.52 * scale_s, 0.52 * scale_s, 0.22 * scale_s)
		add_foliage_cloud_puff(shrub_st, spuff, 0.38 * scale_s, 4, 0.95 * scale_s, rng, HUE_NENZHU, spuff)
		shrub_mesh = shrub_st.commit()
		_bamboo_mesh_cache[rkey] = {"rock": rock_mesh, "shrub": shrub_mesh}

	SongArchBuilder3D.spawn_contact_shadow_disc_node(root, 1.15 * scale_s, 0.84, Vector3.ZERO)

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = rock_mesh
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	root.add_child(mi)

	var shrub_mi: MeshInstance3D = MeshInstance3D.new()
	shrub_mi.mesh = shrub_mesh
	shrub_mi.material_override = get_bamboo_shared_mat()
	root.add_child(shrub_mi)

	return root
