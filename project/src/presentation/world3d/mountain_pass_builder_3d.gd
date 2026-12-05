class_name SongMountainBuilder3D
extends RefCounted
## Unit 9 (TA-04 / AB-09): 【青岚山道】斧劈皴青绿断崖、探崖奇松、深涧飞瀑、挑梁木栈桥、青苔石灯笼与残剑古冢单元
## 彻底废除圆锥假山与木条桥：每一座山岩均采用多层折面斧劈皴岩柱 + 青苔平顶岩台 + 探崖松枝蕨草组合；
## 栈桥具备青石叠涩桥台、挑梁圆木、错色杉木桥板、寻杖木栏与桥头红绸风灯。

const TAG_GLOW: float = 0.99
const TAG_TIMBER: float = 0.65
const TAG_MASONRY: float = 0.45
const TAG_BRONZE: float = 0.35
const TAG_SCULPT: float = 0.25
const TAG_FUPI_CLIFF: float = 0.15

const COL_CLIFF_DARK: Color = Color(0.18, 0.24, 0.26, TAG_FUPI_CLIFF)
const COL_CLIFF_MID: Color = Color(0.27, 0.35, 0.37, TAG_FUPI_CLIFF)
const COL_CLIFF_LIT: Color = Color(0.34, 0.44, 0.44, TAG_FUPI_CLIFF)
const COL_MOSS_TOP: Color = Color(0.20, 0.37, 0.27, TAG_SCULPT)
const COL_STONE_PIER: Color = Color(0.32, 0.38, 0.40, TAG_MASONRY)
const COL_STONE_SCULPT: Color = Color(0.37, 0.43, 0.45, TAG_SCULPT)
const COL_TIMBER_DARK: Color = Color(0.22, 0.15, 0.10, TAG_TIMBER)
const COL_TIMBER_WARM: Color = Color(0.38, 0.26, 0.17, TAG_TIMBER)
const COL_BRONZE_BODY: Color = Color(0.38, 0.28, 0.16, TAG_BRONZE)
const COL_BRONZE_GILT: Color = Color(0.74, 0.58, 0.28, TAG_BRONZE)
const COL_JADE_GLOW: Color = Color(0.38, 0.76, 0.70, TAG_GLOW)
const COL_WARM_GLOW: Color = Color(0.86, 0.58, 0.28, TAG_GLOW)

static var _mtn_mesh_cache: Dictionary = {}


## 发射带真实折面硬边法线（Flat-Faceted Angular Chiseled Normals）的不规则多棱斧劈皴岩柱 + 青苔压顶面
static func add_fupi_rock_pillar_to_st(
	st: SurfaceTool,
	base_pos: Vector3,
	rx: float,
	rz: float,
	height: float,
	lean: Vector2,
	seed_i: int,
	with_moss_cap: bool = true
) -> void:
	var sides: int = 7
	var tiers: int = 3
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_i * 977 + 31

	var ring_pts: Array[Array] = []
	for ti: int in range(tiers + 1):
		var t: float = float(ti) / float(tiers)
		var y: float = base_pos.y + t * height
		# 阶梯折挫收分（宋画山石“石分三面”上窄下稳带局部外挑折角）
		var scale_r: float = lerpf(1.04, 0.58, pow(t, 0.88)) + (0.08 if ti == 2 else 0.0)
		var cx: float = base_pos.x + lean.x * t
		var cz: float = base_pos.z + lean.y * t
		var pts: Array[Vector3] = []
		for si: int in range(sides):
			var ang: float = float(si) / float(sides) * TAU + float(seed_i % 5) * 0.42 + t * 0.12
			var facet_j: float = 0.78 + 0.36 * absf(sin(float(si * 3 + seed_i) * 1.73))
			pts.append(Vector3(cx + cos(ang) * rx * scale_r * facet_j, y, cz + sin(ang) * rz * scale_r * facet_j))
		ring_pts.append(pts)

	# 逐面硬折角法线（石分三面立体斧劈感，绝非圆滑塑料柱！）
	for ti: int in range(tiers):
		var c_bot: Color = COL_CLIFF_DARK if ti == 0 else COL_CLIFF_MID
		var c_top: Color = COL_CLIFF_MID if ti == 0 else COL_CLIFF_LIT
		var row0: Array = ring_pts[ti] as Array
		var row1: Array = ring_pts[ti + 1] as Array
		for si: int in range(sides):
			var next_s: int = (si + 1) % sides
			var p00: Vector3 = row0[si] as Vector3
			var p10: Vector3 = row0[next_s] as Vector3
			var p01: Vector3 = row1[si] as Vector3
			var p11: Vector3 = row1[next_s] as Vector3
			var fn: Vector3 = (p10 - p00).cross(p01 - p00).normalized()
			var center_ref: Vector3 = base_pos + Vector3(lean.x * 0.5, height * 0.5, lean.y * 0.5)
			if fn.dot(p00 - center_ref) < 0.0:
				fn = -fn
			var v0: float = float(ti) / float(tiers)
			var v1: float = float(ti + 1) / float(tiers)
			ProceduralMeshLib3D.emit_oriented_tri(st, p00, p10, p11, Vector2(0.0, v0), Vector2(1.0, v0), Vector2(1.0, v1), fn, fn, fn, c_bot, c_bot, c_top)
			ProceduralMeshLib3D.emit_oriented_tri(st, p00, p11, p01, Vector2(0.0, v0), Vector2(1.0, v1), Vector2(0.0, v1), fn, fn, fn, c_bot, c_top, c_top)

	# 顶部石青苍苔平顶盖面
	var top_row: Array = ring_pts[tiers] as Array
	var top_c: Vector3 = base_pos + Vector3(lean.x, height + 0.08, lean.y)
	var cap_col: Color = COL_MOSS_TOP if with_moss_cap else COL_CLIFF_LIT
	for si: int in range(sides):
		var next_s: int = (si + 1) % sides
		var pt0: Vector3 = top_row[si] as Vector3
		var pt1: Vector3 = top_row[next_s] as Vector3
		var tn: Vector3 = Vector3(0.0, 1.0, 0.0)
		ProceduralMeshLib3D.emit_oriented_tri(st, top_c, pt0, pt1, Vector2(0.5, 0.5), Vector2(0.0, 1.0), Vector2(1.0, 1.0), tn, tn, tn, cap_col.lightened(0.08), cap_col, cap_col)


## ==================== 1. 宋明斧劈皴叠层山崖岩群（配探崖奇松与山涧剑蕨） ====================

static func spawn_fupi_cliff_formation(
	parent: Node3D,
	node_name: String,
	pos_3d: Vector3,
	scale_v: Vector3,
	seed_val: int,
	with_cliff_pine: bool = true
) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	parent.add_child(root)
	if DisplayServer.get_name() == "headless":
		return root

	var ckey: String = "cliff_%.2f_%.2f_%.2f_%d_%d" % [scale_v.x, scale_v.y, scale_v.z, seed_val % 8, 1 if with_cliff_pine else 0]
	var rock_mesh: ArrayMesh = null
	var pine_mesh: ArrayMesh = null
	if _mtn_mesh_cache.has(ckey):
		var cd: Dictionary = _mtn_mesh_cache[ckey] as Dictionary
		rock_mesh = cd["rock"] as ArrayMesh
		pine_mesh = cd.get("pine", null) as ArrayMesh
	else:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = seed_val
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		# 主峰岩屏 + 左右辅岩阶梯相依（主次分明，高矮参差）
		var sub_specs: Array[Array] = [
			[Vector3(0.0, -0.22, 0.0), 0.72, 0.64, 1.48, Vector2(0.14, -0.10)],
			[Vector3(-0.62, -0.22, 0.24), 0.56, 0.48, 0.98, Vector2(-0.16, 0.08)],
			[Vector3(0.64, -0.22, 0.18), 0.52, 0.46, 0.84, Vector2(0.18, 0.06)],
			[Vector3(0.12, -0.22, 0.54), 0.44, 0.38, 0.48, Vector2(0.04, 0.10)],
		]
		for i: int in range(sub_specs.size()):
			var sp: Array = sub_specs[i]
			var bp: Vector3 = Vector3((sp[0] as Vector3).x * scale_v.x, (sp[0] as Vector3).y, (sp[0] as Vector3).z * scale_v.z)
			add_fupi_rock_pillar_to_st(
				st,
				bp,
				float(sp[1]) * scale_v.x,
				float(sp[2]) * scale_v.z,
				float(sp[3]) * scale_v.y,
				(sp[4] as Vector2) * scale_v.x,
				seed_val * 13 + i,
				true
			)

		# 岩脚野生山蕨草簇
		for fi: int in range(7):
			var fa: float = float(fi) / 7.0 * TAU + 0.3
			var fb: Vector3 = Vector3(0.45 * scale_v.x, 0.02, 0.48 * scale_v.z)
			var ft: Vector3 = fb + Vector3(cos(fa) * 0.42, rng.randf_range(0.32, 0.58), sin(fa) * 0.42)
			SongBotanyBuilder3D.add_bezier_branch_to_st(st, fb, fb.lerp(ft, 0.5) + Vector3(0.0, 0.14, 0.0), ft, 0.036, 0.006, 5, 3, SongBotanyBuilder3D.COL_CULM_DEEP, SongBotanyBuilder3D.COL_CULM_LIGHT)

		# 悬崖半腰探出的曲干迎客松枝干
		if with_cliff_pine:
			var p_root: Vector3 = Vector3(0.24 * scale_v.x, 0.88 * scale_v.y, 0.22 * scale_v.z)
			var p_mid: Vector3 = p_root + Vector3(0.68 * scale_v.x, 0.36, 0.28)
			var p_tip: Vector3 = p_root + Vector3(1.32 * scale_v.x, 0.22, 0.48)
			SongBotanyBuilder3D.add_bezier_branch_to_st(st, p_root, p_mid, p_tip, 0.095, 0.028, 7, 5, COL_TIMBER_DARK, COL_TIMBER_WARM)

			var pst: SurfaceTool = SurfaceTool.new()
			pst.begin(Mesh.PRIMITIVE_TRIANGLES)
			SongBotanyBuilder3D.add_foliage_cloud_puff(pst, p_tip + Vector3(0.0, 0.12, 0.0), 0.56, 6, 1.18, rng, Color(0.86, 0.96, 0.90), p_mid)
			SongBotanyBuilder3D.add_foliage_cloud_puff(pst, p_mid + Vector3(-0.18, 0.24, 0.0), 0.44, 5, 0.98, rng, Color(0.92, 0.98, 0.92), p_root)
			pine_mesh = pst.commit()

		rock_mesh = st.commit()
		_mtn_mesh_cache[ckey] = {"rock": rock_mesh, "pine": pine_mesh}

	var r_mi: MeshInstance3D = MeshInstance3D.new()
	r_mi.mesh = rock_mesh
	r_mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	root.add_child(r_mi)

	if pine_mesh != null:
		var p_mi: MeshInstance3D = MeshInstance3D.new()
		p_mi.mesh = pine_mesh
		p_mi.material_override = SongBotanyBuilder3D.get_camphor_shared_mat()
		root.add_child(p_mi)

	return root


## ==================== 2. 深涧断崖白练飞瀑与水雾流泉 ====================

static func spawn_ravine_waterfall(parent: Node3D, top_pos_3d: Vector3, drop_h: float = 3.45, width_w: float = 2.4) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "QinglanRavineWaterfall3D"
	root.position = top_pos_3d
	parent.add_child(root)
	if DisplayServer.get_name() == "headless":
		return root

	# 1) 瀑布夹岸峭壁 + 瀑口分流奇石 + 半壁折叠跌水礁石 + 潭底乱石
	var rst: SurfaceTool = SurfaceTool.new()
	rst.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx: float in [-1.0, 1.0]:
		add_fupi_rock_pillar_to_st(rst, Vector3(sx * (width_w * 0.62), -drop_h - 0.2, -0.18), 0.92, 0.78, drop_h + 0.72, Vector2(-sx * 0.18, 0.12), int(sx + 20), true)
	# 瀑顶中央分水苔石与中段跌水折岩，打破平直几何切边！
	add_fupi_rock_pillar_to_st(rst, Vector3(0.10, -0.55, 0.06), 0.34, 0.32, 0.68, Vector2(-0.04, 0.05), 33, true)
	add_fupi_rock_pillar_to_st(rst, Vector3(-0.42, -drop_h * 0.58, 0.36), 0.38, 0.32, drop_h * 0.42, Vector2(0.06, 0.08), 37, false)
	add_fupi_rock_pillar_to_st(rst, Vector3(0.46, -drop_h * 0.72, 0.46), 0.35, 0.30, drop_h * 0.36, Vector2(-0.05, 0.06), 41, false)
	for bi: int in range(5):
		var bx: float = lerpf(-width_w * 0.58, width_w * 0.58, float(bi) / 4.0)
		add_fupi_rock_pillar_to_st(rst, Vector3(bx, -drop_h - 0.15, 0.85 + float(bi % 2) * 0.28), 0.40, 0.36, 0.56, Vector2.ZERO, 50 + bi, false)
	var r_mi: MeshInstance3D = MeshInstance3D.new()
	r_mi.mesh = rst.commit()
	r_mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	root.add_child(r_mi)

	# 2) 多股分流三叠飞泉水帘（6 列波浪曲面 + 深潭翠流与飞沫白练自然交替）
	var wst: SurfaceTool = SurfaceTool.new()
	wst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols_u: int = 6
	var segs_v: int = 9
	var hw: float = width_w * 0.48
	for iv: int in range(segs_v):
		var t0: float = float(iv) / float(segs_v)
		var t1: float = float(iv + 1) / float(segs_v)
		var y0: float = -pow(t0, 1.28) * drop_h
		var y1: float = -pow(t1, 1.28) * drop_h
		var step_b0: float = sin(t0 * PI * 2.5) * 0.09
		var step_b1: float = sin(t1 * PI * 2.5) * 0.09
		var z0: float = pow(t0, 0.78) * 0.92 + step_b0
		var z1: float = pow(t1, 0.78) * 0.92 + step_b1
		var w0: float = hw * (0.94 + 0.22 * t0)
		var w1: float = hw * (0.94 + 0.22 * t1)
		var n_w: Vector3 = Vector3(0.0, 0.42, 0.91).normalized()
		for iu: int in range(cols_u):
			var u0: float = float(iu) / float(cols_u)
			var u1: float = float(iu + 1) / float(cols_u)
			var x00: float = lerpf(-w0, w0, u0)
			var x10: float = lerpf(-w0, w0, u1)
			var x01: float = lerpf(-w1, w1, u0)
			var x11: float = lerpf(-w1, w1, u1)
			var arch00: float = sin(u0 * PI * 3.0) * 0.08
			var arch10: float = sin(u1 * PI * 3.0) * 0.08
			var ribbon_foam0: float = clampf(0.12 + 0.45 * absf(sin(u0 * PI * 3.0)) + smoothstep(0.72, 1.0, t0) * 0.52, 0.0, 0.95)
			var ribbon_foam1: float = clampf(0.12 + 0.45 * absf(sin(u1 * PI * 3.0)) + smoothstep(0.72, 1.0, t1) * 0.52, 0.0, 0.95)
			var c00: Color = Color(ribbon_foam0, 0.0, 0.0, 1.0)
			var c10: Color = Color(ribbon_foam1, 0.0, 0.0, 1.0)
			var c01: Color = Color(clampf(ribbon_foam0 + 0.12, 0.0, 0.98), 0.0, 0.0, 1.0)
			var c11: Color = Color(clampf(ribbon_foam1 + 0.12, 0.0, 0.98), 0.0, 0.0, 1.0)
			var p00: Vector3 = Vector3(x00, y0, z0 + arch00)
			var p10: Vector3 = Vector3(x10, y0, z0 + arch10)
			var p01: Vector3 = Vector3(x01, y1, z1 + arch00)
			var p11: Vector3 = Vector3(x11, y1, z1 + arch10)
			ProceduralMeshLib3D.emit_oriented_tri(wst, p00, p10, p11, Vector2(u0, t0 * 2.5), Vector2(u1, t0 * 2.5), Vector2(u1, t1 * 2.5), n_w, n_w, n_w, c00, c10, c11)
			ProceduralMeshLib3D.emit_oriented_tri(wst, p00, p11, p01, Vector2(u0, t0 * 2.5), Vector2(u1, t1 * 2.5), Vector2(u0, t1 * 2.5), n_w, n_w, n_w, c00, c11, c01)
	var w_mi: MeshInstance3D = MeshInstance3D.new()
	w_mi.mesh = wst.commit()
	var wmat: ShaderMaterial = ShaderMaterial.new()
	wmat.shader = load("res://src/presentation/shaders_3d/ink_water_3d.gdshader") as Shader
	wmat.set_shader_parameter("deep_col", Color(0.11, 0.28, 0.32, 1.0))
	wmat.set_shader_parameter("shallow_col", Color(0.32, 0.56, 0.58, 1.0))
	wmat.set_shader_parameter("foam_col", Color(0.76, 0.84, 0.82, 1.0))
	if ResourceLoader.exists("res://assets/world_3d/tex_macro_weather_moss.png"):
		wmat.set_shader_parameter("bottom_tex", load("res://assets/world_3d/tex_macro_weather_moss.png") as Texture2D)
	if ResourceLoader.exists("res://assets/world_3d/tex_cloud_bamboo_gobo.png"):
		wmat.set_shader_parameter("gobo_tex", load("res://assets/world_3d/tex_cloud_bamboo_gobo.png") as Texture2D)
	w_mi.material_override = wmat
	root.add_child(w_mi)
	return root


## ==================== 3. 山道挑梁圆木栈道桥（青石桥台 + 挑梁托木 + 错缝桥板 + 寻杖木栏 + 桥头风灯） ====================

static func spawn_mountain_plank_bridge(
	parent: Node3D,
	node_name: String,
	pos_3d: Vector3,
	length: float,
	width: float,
	rot_y: float = 0.0
) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	root.rotation.y = rot_y
	parent.add_child(root)
	if DisplayServer.get_name() == "headless":
		return root

	var bkey: String = "mtn_bridge_%.2f_%.2f" % [length, width]
	var bmesh: ArrayMesh = null
	if _mtn_mesh_cache.has(bkey):
		bmesh = _mtn_mesh_cache[bkey] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var hl: float = length * 0.5
		var hw: float = width * 0.5

		# 1) 两端青石叠涩桥墩基台 + 悬挑圆木托梁
		for sx: float in [-1.0, 1.0]:
			SongArchBuilder3D.add_upright_box(st, Vector3(sx * (hl - 0.22), -0.32, 0.0), Vector3(0.72, 0.68, width + 0.36), COL_STONE_PIER)
			SongArchBuilder3D.add_upright_box(st, Vector3(sx * (hl - 0.22), 0.03, 0.0), Vector3(0.78, 0.08, width + 0.44), COL_STONE_SCULPT)
			for sz_c: float in [-hw * 0.68, hw * 0.68]:
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(
					st,
					Vector3(sx * hl, -0.18, sz_c),
					Vector3(sx * (hl * 0.38), 0.02, sz_c),
					0.10, 0.085, 8, COL_TIMBER_DARK, COL_TIMBER_WARM
				)

		# 2) 两根通长主杉木纵梁 + 深渊立柱桩脚
		for sz: float in [-1.0, 1.0]:
			var zl: float = sz * (hw - 0.14)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(-hl, 0.02, zl), Vector3(hl, 0.02, zl), 0.095, 0.095, 8, COL_TIMBER_DARK, COL_TIMBER_DARK)
			for px_s: float in [-hl * 0.45, hl * 0.45]:
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(px_s, -2.15, zl), Vector3(px_s, 0.02, zl), 0.11, 0.09, 8, COL_TIMBER_DARK, COL_TIMBER_WARM)

		# 3) 微拱错色老杉木横铺桥板（每块独立倒角与微妙深浅木色）
		var plank_cnt: int = maxi(10, int(round(length / 0.34)))
		for pi: int in range(plank_cnt):
			var u: float = (float(pi) + 0.5) / float(plank_cnt)
			var px: float = lerpf(-hl + 0.16, hl - 0.16, u)
			var cambered_y: float = 0.09 + sin(u * PI) * 0.11
			var pcol: Color = COL_TIMBER_WARM if (pi % 2 == 0) else COL_TIMBER_WARM.darkened(0.12)
			var pw_j: float = width + (0.06 if (pi % 3 == 0) else -0.02)
			SongArchBuilder3D.add_upright_box(st, Vector3(px, cambered_y, 0.0), Vector3((length / float(plank_cnt)) * 0.84, 0.075, pw_j), pcol)

		# 4) 两侧榫卯立柱木栏、上下寻杖横木与桥头垂挂红绸风灯
		var post_cnt: int = 5
		for sz_r: float in [-1.0, 1.0]:
			var zr: float = sz_r * (hw - 0.06)
			for ri: int in range(post_cnt):
				var rt: float = float(ri) / float(post_cnt - 1)
				var rpx: float = lerpf(-hl + 0.20, hl - 0.20, rt)
				var base_ry: float = 0.09 + sin(rt * PI) * 0.11
				SongArchBuilder3D.add_upright_box(st, Vector3(rpx, base_ry + 0.42, zr), Vector3(0.09, 0.84, 0.09), COL_TIMBER_DARK)
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(rpx, base_ry + 0.84, zr), Vector3(rpx, base_ry + 0.92, zr), 0.065, 0.025, 6, COL_TIMBER_WARM, COL_BRONZE_GILT)
				if ri < post_cnt - 1:
					var rt_n: float = float(ri + 1) / float(post_cnt - 1)
					var rpx_n: float = lerpf(-hl + 0.20, hl - 0.20, rt_n)
					var mid_ry: float = 0.09 + sin(((rt + rt_n) * 0.5) * PI) * 0.11
					var span_seg: float = rpx_n - rpx
					SongArchBuilder3D.add_upright_box(st, Vector3((rpx + rpx_n) * 0.5, mid_ry + 0.72, zr), Vector3(span_seg, 0.065, 0.065), COL_TIMBER_WARM)
					SongArchBuilder3D.add_upright_box(st, Vector3((rpx + rpx_n) * 0.5, mid_ry + 0.38, zr), Vector3(span_seg, 0.045, 0.045), COL_TIMBER_DARK)

		# 桥头挑杆宫灯
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(-hl + 0.22, 0.92, hw - 0.06), Vector3(-hl + 0.05, 1.56, hw + 0.12), 0.035, 0.024, 6, COL_TIMBER_DARK, COL_TIMBER_WARM)
		SongArchBuilder3D.add_palace_lantern(st, Vector3(-hl + 0.05, 1.56, hw + 0.12), 0.68)

		bmesh = st.commit()
		_mtn_mesh_cache[bkey] = bmesh

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = bmesh
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	root.add_child(mi)
	return root


## ==================== 4. 山道青苔六角石灯笼、残剑古冢与弧顶错金乌木宝箱 ====================

static func spawn_stone_lantern(parent: Node3D, node_name: String, pos_3d: Vector3) -> MeshInstance3D:
	if DisplayServer.get_name() == "headless":
		return null
	var mesh_l: ArrayMesh = null
	if _mtn_mesh_cache.has("stone_lantern"):
		mesh_l = _mtn_mesh_cache["stone_lantern"] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3.ZERO, Vector3(0.0, 0.22, 0.0), 0.42, 0.34, 6, COL_STONE_PIER, COL_STONE_SCULPT)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.22, 0.0), Vector3(0.0, 1.05, 0.0), 0.14, 0.12, 6, COL_STONE_SCULPT, COL_STONE_SCULPT)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 1.05, 0.0), Vector3(0.0, 1.16, 0.0), 0.16, 0.32, 6, COL_STONE_PIER, COL_STONE_SCULPT)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 1.16, 0.0), Vector3(0.0, 1.48, 0.0), 0.22, 0.22, 6, COL_WARM_GLOW, COL_WARM_GLOW)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 1.48, 0.0), Vector3(0.0, 1.78, 0.0), 0.44, 0.08, 6, COL_MOSS_TOP, COL_STONE_SCULPT)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 1.78, 0.0), Vector3(0.0, 1.94, 0.0), 0.08, 0.02, 6, COL_STONE_SCULPT, COL_STONE_SCULPT)
		mesh_l = st.commit()
		_mtn_mesh_cache["stone_lantern"] = mesh_l

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos_3d
	mi.mesh = mesh_l
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	parent.add_child(mi)
	return mi


static func spawn_ancient_sword_mound(parent: Node3D, node_name: String, pos_3d: Vector3) -> MeshInstance3D:
	if DisplayServer.get_name() == "headless":
		return null
	var mesh_m: ArrayMesh = null
	if _mtn_mesh_cache.has("sword_mound"):
		mesh_m = _mtn_mesh_cache["sword_mound"] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		add_fupi_rock_pillar_to_st(st, Vector3(0.0, -0.05, 0.0), 0.68, 0.56, 0.55, Vector2.ZERO, 91, true)
		var sword_tilts: Array[Vector3] = [
			Vector3(-0.22, 0.35, 0.08),
			Vector3(0.18, 0.42, -0.06),
			Vector3(0.02, 0.48, 0.14),
		]
		for si: int in range(sword_tilts.size()):
			var sp: Vector3 = sword_tilts[si]
			var tilt_dir: Vector3 = Vector3(float(si - 1) * 0.24, 1.0, -0.15).normalized()
			var hilt_top: Vector3 = sp + tilt_dir * 0.92
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, sp, sp + tilt_dir * 0.72, 0.036, 0.024, 4, COL_STONE_SCULPT, COL_JADE_GLOW if si == 2 else COL_BRONZE_BODY)
			SongArchBuilder3D.add_upright_box(st, sp + tilt_dir * 0.73, Vector3(0.18, 0.035, 0.045), COL_BRONZE_GILT)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, sp + tilt_dir * 0.74, hilt_top, 0.020, 0.018, 6, COL_TIMBER_DARK, COL_BRONZE_GILT)
		mesh_m = st.commit()
		_mtn_mesh_cache["sword_mound"] = mesh_m

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos_3d
	mi.mesh = mesh_m
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	parent.add_child(mi)
	return mi


static func spawn_ornate_treasure_chest(parent: Node3D, node_name: String, pos_3d: Vector3) -> MeshInstance3D:
	if DisplayServer.get_name() == "headless":
		return null
	var mesh_ch: ArrayMesh = null
	if _mtn_mesh_cache.has("ornate_chest"):
		mesh_ch = _mtn_mesh_cache["ornate_chest"] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# 青石垫脚底座 + 乌木箱体 + 四角错金铜包条 + 拱形百宝圆盖 + 兽吞如意金锁牌
		SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 0.06, 0.0), Vector3(1.16, 0.12, 0.82), COL_STONE_SCULPT)
		SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 0.38, 0.0), Vector3(1.04, 0.52, 0.68), COL_TIMBER_DARK)
		for bx: float in [-0.46, 0.0, 0.46]:
			SongArchBuilder3D.add_upright_box(st, Vector3(bx, 0.39, 0.0), Vector3(0.07, 0.55, 0.72), COL_BRONZE_GILT if absf(bx) < 0.1 else COL_BRONZE_BODY)
		# 6 段圆拱百宝箱盖（显式向上向外法线 + 左右端面拱封板 + 错金拱箍带，杜绝黑盖！）
		for ai: int in range(6):
			var a0: float = PI * float(ai) / 6.0
			var a1: float = PI * float(ai + 1) / 6.0
			var n0: Vector3 = Vector3(0.0, sin(a0), cos(a0)).normalized()
			var n1: Vector3 = Vector3(0.0, sin(a1), cos(a1)).normalized()
			var p0_l: Vector3 = Vector3(-0.53, 0.64 + sin(a0) * 0.22, cos(a0) * 0.35)
			var p0_r: Vector3 = Vector3(0.53, 0.64 + sin(a0) * 0.22, cos(a0) * 0.35)
			var p1_r: Vector3 = Vector3(0.53, 0.64 + sin(a1) * 0.22, cos(a1) * 0.35)
			var p1_l: Vector3 = Vector3(-0.53, 0.64 + sin(a1) * 0.22, cos(a1) * 0.35)
			ProceduralMeshLib3D.emit_oriented_tri(st, p0_l, p0_r, p1_r, Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, n0, n0, n1, COL_TIMBER_WARM, COL_TIMBER_WARM, COL_TIMBER_WARM)
			ProceduralMeshLib3D.emit_oriented_tri(st, p0_l, p1_r, p1_l, Vector2.ZERO, Vector2.ONE, Vector2.UP, n0, n1, n1, COL_TIMBER_WARM, COL_TIMBER_WARM, COL_TIMBER_WARM)
			# 左右两侧扇形圆拱封板
			for sx_cap: float in [-1.0, 1.0]:
				var xc: float = sx_cap * 0.53
				var n_cap: Vector3 = Vector3(sx_cap, 0.0, 0.0)
				var pc: Vector3 = Vector3(xc, 0.64, 0.0)
				var pa0: Vector3 = Vector3(xc, 0.64 + sin(a0) * 0.22, cos(a0) * 0.35)
				var pa1: Vector3 = Vector3(xc, 0.64 + sin(a1) * 0.22, cos(a1) * 0.35)
				ProceduralMeshLib3D.emit_oriented_tri(st, pc, pa0, pa1, Vector2.ZERO, Vector2.RIGHT, Vector2.UP, n_cap, n_cap, n_cap, COL_TIMBER_DARK, COL_TIMBER_WARM, COL_TIMBER_WARM)
			# 拱盖三道错金包铜箍
			for bx_band: float in [-0.46, 0.0, 0.46]:
				var bc: Color = COL_BRONZE_GILT if absf(bx_band) < 0.1 else COL_BRONZE_BODY
				var b0_l: Vector3 = Vector3(bx_band - 0.036, 0.645 + sin(a0) * 0.232, cos(a0) * 0.365)
				var b0_r: Vector3 = Vector3(bx_band + 0.036, 0.645 + sin(a0) * 0.232, cos(a0) * 0.365)
				var b1_r: Vector3 = Vector3(bx_band + 0.036, 0.645 + sin(a1) * 0.232, cos(a1) * 0.365)
				var b1_l: Vector3 = Vector3(bx_band - 0.036, 0.645 + sin(a1) * 0.232, cos(a1) * 0.365)
				ProceduralMeshLib3D.emit_oriented_tri(st, b0_l, b0_r, b1_r, Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, n0, n0, n1, bc, bc, bc)
				ProceduralMeshLib3D.emit_oriented_tri(st, b0_l, b1_r, b1_l, Vector2.ZERO, Vector2.ONE, Vector2.UP, n0, n1, n1, bc, bc, bc)
		# 正面嵌青玉错金如意锁扣
		SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 0.58, 0.368), Vector3(0.22, 0.24, 0.04), COL_BRONZE_GILT)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.58, 0.375), Vector3(0.0, 0.58, 0.405), 0.06, 0.04, 8, COL_JADE_GLOW, COL_JADE_GLOW)
		mesh_ch = st.commit()
		_mtn_mesh_cache["ornate_chest"] = mesh_ch

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos_3d
	mi.mesh = mesh_ch
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	parent.add_child(mi)
	return mi
