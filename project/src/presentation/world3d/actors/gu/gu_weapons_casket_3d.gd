class_name GuWeaponsCasket3D
extends RefCounted
## Gu Changqing L3 Micro-Module 5 (AB-10 / TA-05): 顾长青专属八面汉剑【三尺青锋】、玉璏八棱剑鞘与北斗七星【断玉剑匣】 (~2,200 Tris)
## 包含 4 个独立 L3 原子件（全静态刚体 ArrayMesh 缓存，零蒙皮开销）：
## [L3-29] 八面汉剑【三尺青锋】（八棱莲台剑首 + 剑首圆环 + 6缕分丝朱红剑穗 + 10匝立体斜交菱格缠缑剑柄 + 镂空双翼如意云头剑格 + 错金莲瓣吞口 + 八面寒铁剑身 + 凹槽发光七星青玉剑脉）
## [L3-30] 玉璏悬带【八棱乌木嵌玉剑鞘】（八棱乌木鞘身 + 错金鞘口鲤箍 + 雕花玉璏挂剑双环 + 如意镖尾）
## [L3-31] 机关古宝【断玉七星剑匣】主体（八棱倒角乌木玄铜匣体 + 上下卷云包角 + 三道璇玑机关锁箍 + 真实北斗七星折线金脉与 7 颗切面发光灵星石）
## [L3-32] 匣顶探出【子母双古剑】（高低错落缠绳双剑柄 + 云纹剑格 + 垂坠双剑穗）

const TAG_MATTE: float = 0.30
const TAG_SILK: float = 0.75
const TAG_METAL: float = 0.86
const TAG_GLOW: float = 0.99

const COL_EBONY: Color = Color(0.10, 0.13, 0.15, TAG_MATTE)
const COL_BRONZE_DARK: Color = Color(0.18, 0.16, 0.14, TAG_MATTE)
const COL_LEATHER: Color = Color(0.30, 0.19, 0.13, TAG_MATTE)
const COL_CORD_CYAN: Color = Color(0.16, 0.28, 0.31, TAG_SILK)
const COL_GILT: Color = Color(0.77, 0.62, 0.30, TAG_METAL)
const COL_GILT_DARK: Color = Color(0.52, 0.40, 0.19, TAG_METAL)
const COL_STEEL_EDGE: Color = Color(0.82, 0.86, 0.88, TAG_METAL)
const COL_STEEL_BEVEL: Color = Color(0.58, 0.66, 0.71, TAG_METAL)
const COL_JADE: Color = Color(0.38, 0.70, 0.66, TAG_METAL)
const COL_JADE_GLOW: Color = Color(0.42, 0.86, 0.79, TAG_GLOW)
const COL_TASSEL: Color = Color(0.74, 0.20, 0.18, TAG_SILK)

static var _cache: Dictionary = {}


static func _emit_tri(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, nrm: Vector3, uv0: Vector2, uv1: Vector2, uv2: Vector2, col: Color) -> void:
	var order: Array = [[p0, uv0], [p1, uv1], [p2, uv2]]
	if ((p2 - p0).cross(p1 - p0)).dot(nrm) < 0.0:
		order = [[p0, uv0], [p2, uv2], [p1, uv1]]
	for it_v: Variant in order:
		var it: Array = it_v as Array
		st.set_uv2(Vector2.ONE)
		st.set_color(col)
		st.set_normal(nrm)
		st.set_uv(it[1] as Vector2)
		st.add_vertex(it[0] as Vector3)


## 平行输运无扭结静态放样管（支持椭圆/八棱截面与首尾自动半球封口）
static func _add_static_loft(
	st: SurfaceTool,
	in_centers: Array[Vector3],
	in_radii: Array[Vector2],
	segs: int,
	in_cols: Array[Color],
	cap_start: bool = true,
	cap_end: bool = true
) -> void:
	if in_centers.size() < 2:
		return
	var centers: Array[Vector3] = []
	var radii: Array[Vector2] = []
	var cols: Array[Color] = []

	if cap_start and (in_radii[0].x > 0.003 or in_radii[0].y > 0.003):
		var d0: Vector3 = (in_centers[1] - in_centers[0]).normalized()
		var cl0: float = minf(0.018, (in_radii[0].x + in_radii[0].y) * 0.26)
		centers.append(in_centers[0] - d0 * cl0)
		radii.append(Vector2(0.001, 0.001))
		cols.append(in_cols[0].darkened(0.08))

	for i: int in range(in_centers.size()):
		centers.append(in_centers[i])
		radii.append(in_radii[i])
		cols.append(in_cols[i])

	var last_i: int = in_centers.size() - 1
	if cap_end and (in_radii[last_i].x > 0.003 or in_radii[last_i].y > 0.003):
		var d1: Vector3 = (in_centers[last_i] - in_centers[last_i - 1]).normalized()
		var cl1: float = minf(0.018, (in_radii[last_i].x + in_radii[last_i].y) * 0.26)
		centers.append(in_centers[last_i] + d1 * cl1)
		radii.append(Vector2(0.001, 0.001))
		cols.append(in_cols[last_i].darkened(0.08))

	var rings: int = centers.size() - 1
	var grid_p: Array[Array] = []
	var grid_n: Array[Array] = []
	var prev_right: Vector3 = Vector3.RIGHT

	for r: int in range(rings + 1):
		var c: Vector3 = centers[r]
		var rxz: Vector2 = radii[r]
		var tang: Vector3 = Vector3.FORWARD
		if r < rings and (centers[r + 1] - c).length_squared() > 0.000001:
			tang = (centers[r + 1] - c).normalized()
		elif r > 0 and (c - centers[r - 1]).length_squared() > 0.000001:
			tang = (c - centers[r - 1]).normalized()

		var right_v: Vector3
		if r == 0:
			var ref0: Vector3 = Vector3.BACK if absf(tang.dot(Vector3.UP)) > 0.90 else Vector3.UP
			right_v = tang.cross(ref0).normalized()
		else:
			right_v = prev_right - tang * prev_right.dot(tang)
			if right_v.length_squared() < 0.0001:
				var ref_fb: Vector3 = Vector3.BACK if absf(tang.dot(Vector3.UP)) > 0.90 else Vector3.UP
				right_v = tang.cross(ref_fb)
			right_v = right_v.normalized()
		prev_right = right_v
		var up_v: Vector3 = right_v.cross(tang).normalized()

		var row_p: Array[Vector3] = []
		var row_n: Array[Vector3] = []
		for s: int in range(segs + 1):
			var ang: float = float(s) / float(segs) * TAU
			var ca: float = cos(ang)
			var sa: float = sin(ang)
			row_p.append(c + right_v * (ca * rxz.x) + up_v * (sa * rxz.y))
			row_n.append((right_v * ca + up_v * sa).normalized())
		grid_p.append(row_p)
		grid_n.append(row_n)

	for r: int in range(rings):
		var col_r: Color = cols[r]
		var v0: float = float(r) / float(rings)
		var v1: float = float(r + 1) / float(rings)
		for s: int in range(segs):
			var u0: float = float(s) / float(segs)
			var u1: float = float(s + 1) / float(segs)
			var p00: Vector3 = (grid_p[r] as Array)[s] as Vector3
			var p10: Vector3 = (grid_p[r] as Array)[s + 1] as Vector3
			var p01: Vector3 = (grid_p[r + 1] as Array)[s] as Vector3
			var p11: Vector3 = (grid_p[r + 1] as Array)[s + 1] as Vector3
			var n_avg: Vector3 = (((grid_n[r] as Array)[s] as Vector3) + ((grid_n[r + 1] as Array)[s + 1] as Vector3)).normalized()
			_emit_tri(st, p00, p10, p11, n_avg, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), col_r)
			_emit_tri(st, p00, p11, p01, n_avg, Vector2(u0, v0), Vector2(u1, v1), Vector2(u0, v1), col_r)


## 发射真正【八面汉剑寒铁刃 + 中央凹陷青玉血槽剑脉】
static func _add_octa_bevel_blade(
	st: SurfaceTool,
	z_start: float,
	z_tip: float,
	half_w: float,
	half_t: float
) -> void:
	var segs: int = 10
	for i: int in range(segs):
		var t0: float = float(i) / float(segs)
		var t1: float = float(i + 1) / float(segs)
		var z0: float = lerpf(z_start, z_tip, t0)
		var z1: float = lerpf(z_start, z_tip, t1)
		var tp0: float = 1.0 - pow(maxf(0.0, (t0 - 0.68) / 0.32), 1.42)
		var tp1: float = maxf(0.015, 1.0 - pow(maxf(0.0, (t1 - 0.68) / 0.32), 1.42))

		# 上下半剑身对称构造：外锋刃(±hw, 0) -> 八面折棱脊(±0.34*hw, ±ht) -> 凹陷青玉血槽底(0, ±0.66*ht)
		for sy: float in [-1.0, 1.0]:
			var l_edge0: Vector3 = Vector3(-half_w * tp0, 0.0, z0)
			var l_edge1: Vector3 = Vector3(-half_w * tp1, 0.0, z1)
			var r_edge0: Vector3 = Vector3(half_w * tp0, 0.0, z0)
			var r_edge1: Vector3 = Vector3(half_w * tp1, 0.0, z1)

			var l_rdg0: Vector3 = Vector3(-half_w * 0.34 * tp0, sy * half_t * tp0, z0)
			var l_rdg1: Vector3 = Vector3(-half_w * 0.34 * tp1, sy * half_t * tp1, z1)
			var r_rdg0: Vector3 = Vector3(half_w * 0.34 * tp0, sy * half_t * tp0, z0)
			var r_rdg1: Vector3 = Vector3(half_w * 0.34 * tp1, sy * half_t * tp1, z1)

			var ful0: Vector3 = Vector3(0.0, sy * half_t * 0.64 * tp0, z0)
			var ful1: Vector3 = Vector3(0.0, sy * half_t * 0.64 * tp1, z1)

			var n_bevel_l: Vector3 = Vector3(-0.38, sy * 0.92, 0.0).normalized()
			var n_bevel_r: Vector3 = Vector3(0.38, sy * 0.92, 0.0).normalized()
			var n_fuller_l: Vector3 = Vector3(0.28, sy * 0.96, 0.0).normalized()
			var n_fuller_r: Vector3 = Vector3(-0.28, sy * 0.96, 0.0).normalized()

			# 左右雪亮寒铁外刃斜面
			_emit_tri(st, l_edge0, l_rdg0, l_rdg1, n_bevel_l, Vector2(0.0, t0), Vector2(0.45, t0), Vector2(0.45, t1), COL_STEEL_EDGE)
			_emit_tri(st, l_edge0, l_rdg1, l_edge1, n_bevel_l, Vector2(0.0, t0), Vector2(0.45, t1), Vector2(0.0, t1), COL_STEEL_EDGE)
			_emit_tri(st, r_rdg0, r_edge0, r_edge1, n_bevel_r, Vector2(0.55, t0), Vector2(1.0, t0), Vector2(1.0, t1), COL_STEEL_BEVEL)
			_emit_tri(st, r_rdg0, r_edge1, r_rdg1, n_bevel_r, Vector2(0.55, t0), Vector2(1.0, t1), Vector2(0.55, t1), COL_STEEL_BEVEL)

			# 中央凹槽青玉剑脉（t < 0.78 段镶嵌温润发光灵玉脉，前段汇入寒铁锋尖！）
			var c_ful: Color = COL_JADE_GLOW if i < 7 else COL_STEEL_EDGE
			_emit_tri(st, l_rdg0, ful0, ful1, n_fuller_l, Vector2(0.4, t0), Vector2(0.5, t0), Vector2(0.5, t1), c_ful)
			_emit_tri(st, l_rdg0, ful1, l_rdg1, n_fuller_l, Vector2(0.4, t0), Vector2(0.5, t1), Vector2(0.4, t1), c_ful)
			_emit_tri(st, ful0, r_rdg0, r_rdg1, n_fuller_r, Vector2(0.5, t0), Vector2(0.6, t0), Vector2(0.6, t1), c_ful)
			_emit_tri(st, ful0, r_rdg1, ful1, n_fuller_r, Vector2(0.5, t0), Vector2(0.6, t1), Vector2(0.5, t1), c_ful)


## ==================== [L3-29] 右手名剑【三尺青锋】（精确对齐右手 14 节真五指握位 z = -0.02 .. +0.03！） ====================
static func get_qingfeng_sword_mesh_and_tip() -> Dictionary:
	if _cache.has("gu_qingfeng"):
		return _cache["gu_qingfeng"] as Dictionary

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1) 八棱莲台错金青玉剑首 (z = -0.158 .. -0.118) + 剑首镂空悬环 + 6 缕分丝朱红剑穗
	_add_static_loft(
		st,
		[Vector3(0.0, 0.0, -0.158), Vector3(0.0, 0.0, -0.138), Vector3(0.0, 0.0, -0.118)],
		[Vector2(0.022, 0.025), Vector2(0.025, 0.028), Vector2(0.015, 0.017)],
		8,
		[COL_JADE, COL_GILT, COL_GILT_DARK],
		true,
		true
	)
	for rs: float in [-1.0, 1.0]:
		_add_static_loft(
			st,
			[Vector3(0.0, 0.0, -0.160), Vector3(rs * 0.014, 0.0, -0.172), Vector3(0.0, 0.0, -0.184)],
			[Vector2(0.0035, 0.0035), Vector2(0.0035, 0.0035), Vector2(0.0035, 0.0035)],
			6,
			[COL_GILT, COL_GILT, COL_GILT],
			false,
			false
		)
	for ti: int in range(6):
		var ta: float = (float(ti) - 2.5) * 0.24
		_add_static_loft(
			st,
			[
				Vector3(0.0, -0.002, -0.184),
				Vector3(sin(ta) * 0.026, -0.082, -0.212 + cos(ta) * 0.008),
				Vector3(sin(ta) * 0.044, -0.175, -0.236 + cos(ta) * 0.012),
			],
			[Vector2(0.0042, 0.0042), Vector2(0.0035, 0.0035), Vector2(0.0020, 0.0020)],
			5,
			[COL_TASSEL, COL_TASSEL, COL_TASSEL.darkened(0.18)],
			true,
			true
		)

	# 2) 扁椭圆乌木柄芯 + 10 匝立体双股斜交【菱格缠缑柄绳】+ 柄中错金目钉箍 (z = -0.118 .. +0.046)
	_add_static_loft(
		st,
		[Vector3(0.0, 0.0, -0.118), Vector3(0.0, 0.0, -0.035), Vector3(0.0, 0.0, 0.046)],
		[Vector2(0.0125, 0.0155), Vector2(0.0135, 0.0168), Vector2(0.0145, 0.0180)],
		10,
		[COL_EBONY, COL_EBONY, COL_EBONY],
		false,
		false
	)
	_add_static_loft(
		st,
		[Vector3(0.0, 0.0, -0.044), Vector3(0.0, 0.0, -0.032)],
		[Vector2(0.016, 0.019), Vector2(0.016, 0.019)],
		8,
		[COL_GILT, COL_GILT],
		false,
		false
	)
	for dir_w: float in [-1.0, 1.0]:
		var cord_pts: Array[Vector3] = []
		var cord_rads: Array[Vector2] = []
		var cord_cols: Array[Color] = []
		for ci: int in range(15):
			var ct: float = float(ci) / 14.0
			var cz_p: float = lerpf(-0.112, 0.042, ct)
			var cang: float = ct * TAU * 4.0 * dir_w
			cord_pts.append(Vector3(cos(cang) * 0.0142, sin(cang) * 0.0175, cz_p))
			cord_rads.append(Vector2(0.0025, 0.0025))
			cord_cols.append(COL_CORD_CYAN if ci % 2 == 0 else COL_CORD_CYAN.lightened(0.08))
		_add_static_loft(st, cord_pts, cord_rads, 5, cord_cols, true, true)

	# 3) 镂空双翼【如意云头剑格】(z = +0.046 .. +0.082) + 错金莲瓣【剑吞口】(z = +0.080 .. +0.128)
	_add_static_loft(
		st,
		[Vector3(0.0, 0.0, 0.045), Vector3(0.0, 0.0, 0.072), Vector3(0.0, 0.0, 0.084)],
		[Vector2(0.022, 0.024), Vector2(0.028, 0.026), Vector2(0.020, 0.018)],
		8,
		[COL_GILT_DARK, COL_GILT, COL_JADE],
		true,
		true
	)
	for gs: float in [-1.0, 1.0]:
		# 外扬卷云双护翼
		_add_static_loft(
			st,
			[
				Vector3(gs * 0.016, 0.0, 0.056),
				Vector3(gs * 0.046, 0.004, 0.066),
				Vector3(gs * 0.072, 0.010, 0.086),
				Vector3(gs * 0.062, 0.014, 0.098),
			],
			[Vector2(0.014, 0.016), Vector2(0.012, 0.014), Vector2(0.008, 0.010), Vector2(0.005, 0.006)],
			6,
			[COL_GILT, COL_GILT, COL_JADE, COL_GILT],
			false,
			true
		)
	# 剑吞口夹刃金箍
	_add_static_loft(
		st,
		[Vector3(0.0, 0.0, 0.082), Vector3(0.0, 0.0, 0.118), Vector3(0.0, 0.0, 0.136)],
		[Vector2(0.024, 0.014), Vector2(0.021, 0.012), Vector2(0.014, 0.008)],
		6,
		[COL_GILT, COL_JADE, COL_GILT],
		false,
		true
	)

	# 4) 八面寒铁长剑剑身 + 凹槽发光七星青玉剑脉 (z = +0.090 .. +1.080)
	_add_octa_bevel_blade(st, 0.090, 1.085, 0.027, 0.0095)

	var out: Dictionary = {"mesh": st.commit(), "tip": Vector3(0.0, 0.0, 1.085)}
	_cache["gu_qingfeng"] = out
	return out


## ==================== [L3-30] 左腰玉璏悬带【八棱乌木嵌玉剑鞘】（局部原点严格置于玉璏挂带扣中心！） ====================
static func get_qingfeng_scabbard_mesh() -> ArrayMesh:
	if _cache.has("gu_scabbard"):
		return _cache["gu_scabbard"] as ArrayMesh

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 八棱乌木鞘身 (z = -0.58 鞘尾镖头 .. +0.22 鞘口吞箍，z = 0.0 为腰间玉璏重心！)
	_add_static_loft(
		st,
		[Vector3(0.0, 0.0, -0.58), Vector3(0.0, 0.0, -0.15), Vector3(0.0, 0.0, 0.22)],
		[Vector2(0.014, 0.023), Vector2(0.016, 0.026), Vector2(0.017, 0.028)],
		8,
		[COL_EBONY, COL_EBONY, COL_EBONY],
		true,
		true
	)
	for fit_spec: Array in [
		[0.16, 0.23, COL_GILT, COL_JADE, 1.18],
		[-0.04, 0.05, COL_JADE, COL_JADE, 1.25],
		[-0.22, -0.16, COL_GILT, COL_GILT_DARK, 1.16],
		[-0.61, -0.52, COL_JADE, COL_GILT, 1.20],
	]:
		var z0: float = float(fit_spec[0])
		var z1: float = float(fit_spec[1])
		var sc: float = float(fit_spec[4])
		_add_static_loft(
			st,
			[Vector3(0.0, 0.0, z0), Vector3(0.0, 0.0, z1)],
			[Vector2(0.016 * sc, 0.026 * sc), Vector2(0.016 * sc, 0.026 * sc)],
			8,
			[fit_spec[2] as Color, fit_spec[3] as Color],
			true,
			true
		)
	# 双道朱红挂剑丝绦连往腰带
	for tz: float in [0.02, -0.18]:
		_add_static_loft(
			st,
			[Vector3(0.0, 0.026, tz), Vector3(0.016, 0.058, tz * 0.85)],
			[Vector2(0.004, 0.004), Vector2(0.004, 0.004)],
			5,
			[COL_TASSEL, COL_GILT],
			true,
			true
		)

	var mesh: ArrayMesh = st.commit()
	_cache["gu_scabbard"] = mesh
	return mesh


## ==================== [L3-31 & L3-32] 背负机关古宝【断玉七星剑匣 + 探出子母双古剑】 ====================
static func get_duanyu_sword_casket_mesh() -> ArrayMesh:
	if _cache.has("gu_casket"):
		return _cache["gu_casket"] as ArrayMesh

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cx: float = -0.028
	var cz: float = -0.148

	# 1) 八棱倒角乌木玄铜主匣体 (y = -0.38 .. +0.40) + 歇山莲座匣底与匣冠
	_add_static_loft(
		st,
		[
			Vector3(cx, -0.42, cz),
			Vector3(cx, -0.37, cz),
			Vector3(cx, 0.01, cz),
			Vector3(cx, 0.39, cz),
			Vector3(cx, 0.43, cz),
		],
		[
			Vector2(0.072, 0.038),
			Vector2(0.104, 0.054),
			Vector2(0.100, 0.052),
			Vector2(0.106, 0.055),
			Vector2(0.084, 0.044),
		],
		8,
		[COL_GILT, COL_EBONY, COL_BRONZE_DARK, COL_EBONY, COL_GILT],
		true,
		true
	)

	# 2) 上中下四道错金【璇玑机关锁匣箍】+ 左右两侧玄铜立柱护筋
	for by: float in [-0.35, -0.12, 0.14, 0.37]:
		var bh: float = 0.042 if absf(by) > 0.30 else 0.024
		_add_static_loft(
			st,
			[Vector3(cx, by - bh * 0.5, cz), Vector3(cx, by + bh * 0.5, cz)],
			[Vector2(0.112, 0.060), Vector2(0.112, 0.060)],
			8,
			[COL_GILT, COL_GILT_DARK],
			true,
			true
		)
	for side_r: float in [-1.0, 1.0]:
		_add_static_loft(
			st,
			[Vector3(cx + side_r * 0.096, -0.36, cz), Vector3(cx + side_r * 0.096, 0.38, cz)],
			[Vector2(0.010, 0.014), Vector2(0.010, 0.014)],
			6,
			[COL_GILT_DARK, COL_GILT],
			true,
			true
		)

	# 3) 匣背青玉星盘底槽 + 真实【北斗七星（天枢至摇光）】折线错金星轨与 7 颗切面发光灵玉星钉！
	_add_static_loft(
		st,
		[Vector3(cx, -0.29, cz - 0.050), Vector3(cx, 0.31, cz - 0.050)],
		[Vector2(0.044, 0.010), Vector2(0.044, 0.010)],
		8,
		[COL_JADE.darkened(0.22), COL_JADE.darkened(0.15)],
		true,
		true
	)
	var dipper_pts: Array[Vector3] = [
		Vector3(cx - 0.022, 0.26, cz - 0.058),  # 天枢
		Vector3(cx + 0.020, 0.21, cz - 0.058),  # 天璇
		Vector3(cx + 0.016, 0.12, cz - 0.058),  # 天玑
		Vector3(cx - 0.014, 0.05, cz - 0.058),  # 天权
		Vector3(cx - 0.004, -0.05, cz - 0.058), # 玉衡
		Vector3(cx + 0.018, -0.14, cz - 0.058), # 开阳
		Vector3(cx - 0.012, -0.24, cz - 0.058), # 摇光
	]
	for si: int in range(dipper_pts.size()):
		var sp: Vector3 = dipper_pts[si]
		# 6棱切面发光灵星石
		_add_static_loft(
			st,
			[sp + Vector3(0.0, 0.0, 0.004), sp - Vector3(0.0, 0.0, 0.009)],
			[Vector2(0.013, 0.013), Vector2(0.007, 0.007)],
			6,
			[COL_GILT, COL_JADE_GLOW],
			false,
			true
		)
		if si < dipper_pts.size() - 1:
			_add_static_loft(
				st,
				[sp, dipper_pts[si + 1]],
				[Vector2(0.0030, 0.0030), Vector2(0.0030, 0.0030)],
				5,
				[COL_GILT, COL_GILT],
				false,
				false
			)
	# 斗魁闭环连线（天权 -> 天枢）
	_add_static_loft(
		st,
		[dipper_pts[3], dipper_pts[0]],
		[Vector2(0.0025, 0.0025), Vector2(0.0025, 0.0025)],
		5,
		[COL_GILT_DARK, COL_GILT_DARK],
		false,
		false
	)

	# 4) [L3-32] 匣顶探出高低错落【子母双古剑剑柄 + 云头剑格 + 垂风双剑穗】
	for hi: int in range(2):
		var hx: float = cx + (-0.042 if hi == 0 else 0.038)
		var h_len: float = 0.175 if hi == 0 else 0.135
		# 云头护手剑格
		_add_static_loft(
			st,
			[Vector3(hx - 0.034, 0.435, cz), Vector3(hx + 0.034, 0.435, cz)],
			[Vector2(0.012, 0.016), Vector2(0.012, 0.016)],
			6,
			[COL_GILT, COL_JADE if hi == 0 else COL_GILT],
			true,
			true
		)
		# 缠缑古剑柄与青玉剑首
		_add_static_loft(
			st,
			[Vector3(hx, 0.435, cz), Vector3(hx, 0.435 + h_len, cz), Vector3(hx, 0.462 + h_len, cz)],
			[Vector2(0.014, 0.016), Vector2(0.012, 0.014), Vector2(0.020, 0.022)],
			8,
			[COL_LEATHER, COL_CORD_CYAN, COL_JADE_GLOW if hi == 0 else COL_GILT],
			false,
			true
		)
		# 剑首垂落朱红双股流苏
		var p_top: Vector3 = Vector3(hx, 0.462 + h_len, cz - 0.008)
		_add_static_loft(
			st,
			[p_top, p_top + Vector3(0.035 if hi == 1 else -0.028, -0.075, -0.032), p_top + Vector3(0.055 if hi == 1 else -0.042, -0.165, -0.045)],
			[Vector2(0.0055, 0.0055), Vector2(0.0042, 0.0042), Vector2(0.0022, 0.0022)],
			5,
			[COL_TASSEL, COL_TASSEL, COL_TASSEL.darkened(0.18)],
			true,
			true
		)

	var mesh: ArrayMesh = st.commit()
	_cache["gu_casket"] = mesh
	return mesh
