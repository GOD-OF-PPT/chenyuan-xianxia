class_name BeastSculptor3D
extends RefCounted
## Unit 8 (TA-04 / AB-09): 第一章异兽灵宠、古木机关傀儡与首领【雾隐狼王】细粒度解剖精模单元
## 彻底淘汰圆柱香肠管拼凑：
## 1) 雾隐狼王（3.6m 妖尊）：上下颚张口獠牙狼首 + 发光青苍灵瞳 + 盘枝苍木鹿角妖冠 + 三叠苍银披肩狼鬃 + 盘根木罡肩甲 + 发光青木灵脉 + 曲趾铁爪 + 双股流云巨尾
## 2) 腐木妖狼 / 幼狼：曲趾狼足 + 瘦削深胸腰腹 + 逆生颈鬃 + 上下颚白森獠牙 + 紫晶瘴刺脊背
## 3) 赤焰三尾灵狐：雪白胸绒与白袜灵爪 + 尖吻黑鼻狐首 + 大绒耳 + 额间朱砂火印 + 错金铃铛项圈 + 三条饱满流火翘尾
## 4) 玄水八卦灵龟：穹顶六棱八卦青玉背甲 + 错金甲缘 + 玄金腹甲 + 龙首灵龟头尾四足
## 5) 古窟青木机关傀儡：镂空胸膛悬浮青玉灵核 + 层叠古木苔藓肩甲 + 树根护臂重拳 + 三目鹿角木雕神首
## 严守同一连续网格表面内 COLOR.a (v_tag) 100% 恒定，杜绝材质通道串色！

const TAG_MATTE: float = 0.30
const TAG_SILK: float = 0.75
const TAG_METAL: float = 0.86
const TAG_GLOW: float = 0.99

static var _sculpt_cache: Dictionary = {}


static func _emit_skinned_tri(st: SurfaceTool, v0: Dictionary, v1: Dictionary, v2: Dictionary) -> void:
	var p0: Vector3 = v0["p"] as Vector3
	var p1: Vector3 = v1["p"] as Vector3
	var p2: Vector3 = v2["p"] as Vector3
	var n_sum: Vector3 = (v0["n"] as Vector3) + (v1["n"] as Vector3) + (v2["n"] as Vector3)
	var order: Array = [v0, v1, v2] if ((p2 - p0).cross(p1 - p0)).dot(n_sum) >= 0.0 else [v0, v2, v1]
	for vd_v: Variant in order:
		var vd: Dictionary = vd_v as Dictionary
		st.set_color(vd["c"] as Color)
		st.set_normal(vd["n"] as Vector3)
		st.set_uv(vd["uv"] as Vector2)
		st.set_bones(vd["b"] as PackedInt32Array)
		st.set_weights(vd["w"] as PackedFloat32Array)
		st.add_vertex(vd["p"] as Vector3)


static func _add_skinned_tube(
	st: SurfaceTool,
	centers: Array[Vector3],
	radii_xz: Array[Vector2],
	segs: int,
	ring_cols: Array[Color],
	ring_bones: Array[PackedInt32Array],
	ring_weights: Array[PackedFloat32Array]
) -> void:
	var rings: int = centers.size() - 1
	if rings < 1:
		return
	var verts: Array[Dictionary] = []
	var prev_right: Vector3 = Vector3.RIGHT
	for r: int in range(rings + 1):
		var c: Vector3 = centers[r]
		var rxz: Vector2 = radii_xz[r]
		var col: Color = ring_cols[r]
		var b_arr: PackedInt32Array = ring_bones[r]
		var w_arr: PackedFloat32Array = ring_weights[r]
		var v_coord: float = float(r) / float(rings)

		var tang: Vector3 = Vector3.UP
		if r < rings:
			tang = (centers[r + 1] - c).normalized()
		elif r > 0:
			tang = (c - centers[r - 1]).normalized()
		if tang.length_squared() < 0.001:
			tang = Vector3.UP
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
		var fwd_v: Vector3 = right_v.cross(tang).normalized()

		for s: int in range(segs + 1):
			var u: float = float(s) / float(segs)
			var ang: float = u * TAU
			var dir: Vector3 = (right_v * (cos(ang) * rxz.x) + fwd_v * (sin(ang) * rxz.y))
			var nrm: Vector3 = (right_v * cos(ang) + fwd_v * sin(ang)).normalized()
			verts.append({
				"p": c + dir,
				"n": nrm,
				"uv": Vector2(u, v_coord),
				"c": col,
				"b": b_arr,
				"w": w_arr,
			})

	for r: int in range(rings):
		for s: int in range(segs):
			var i0: int = r * (segs + 1) + s
			var i1: int = i0 + 1
			var i2: int = i0 + (segs + 1)
			var i3: int = i2 + 1
			_emit_skinned_tri(st, verts[i0], verts[i1], verts[i2])
			_emit_skinned_tri(st, verts[i1], verts[i3], verts[i2])


static func _b1(bone_idx: int) -> PackedInt32Array:
	return PackedInt32Array([bone_idx, 0, 0, 0])


static func _b2(b_a: int, b_b: int) -> PackedInt32Array:
	return PackedInt32Array([b_a, b_b, 0, 0])


static func _w1() -> PackedFloat32Array:
	return PackedFloat32Array([1.0, 0.0, 0.0, 0.0])


static func _w2(w_a: float, w_b: float) -> PackedFloat32Array:
	return PackedFloat32Array([w_a, w_b, 0.0, 0.0])


## ==================== 1. 古窟青木机关傀儡 (14 骨人形重装护法) ====================

static func build_wood_golem_mesh() -> ArrayMesh:
	if _sculpt_cache.has("wood_golem"):
		return _sculpt_cache["wood_golem"] as ArrayMesh

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 严格锁定通道：树皮/青苔统一 TAG_MATTE (0.30)，符文灵核统一 TAG_GLOW (0.99)，青铜箍统一 TAG_METAL (0.86)
	var bark_dark: Color = Color(0.20, 0.15, 0.11, TAG_MATTE)
	var bark_mid: Color = Color(0.30, 0.23, 0.16, TAG_MATTE)
	var moss_cap: Color = Color(0.22, 0.42, 0.29, TAG_MATTE)
	var rune_core: Color = Color(0.34, 0.80, 0.62, TAG_GLOW)
	var bronze_band: Color = Color(0.58, 0.46, 0.24, TAG_METAL)

	# 1) 盘根抓地双腿柱 + 膝部青苔石护甲
	for leg_i: int in range(2):
		var lx: float = -0.20 if leg_i == 0 else 0.20
		var bt: int = 10 if leg_i == 0 else 12
		var bs: int = 11 if leg_i == 0 else 13
		_add_skinned_tube(
			st,
			[Vector3(lx, 0.0, 0.03), Vector3(lx, 0.24, 0.01), Vector3(lx, 0.48, 0.02), Vector3(lx, 0.86, 0.0)],
			[Vector2(0.145, 0.165), Vector2(0.105, 0.115), Vector2(0.135, 0.145), Vector2(0.145, 0.145)],
			8,
			[bark_dark, bark_mid, moss_cap, bark_mid],
			[_b1(bs), _b1(bs), _b2(bs, bt), _b2(bt, 1)],
			[_w1(), _w1(), _w2(0.6, 0.4), _w2(0.8, 0.2)]
		)
		# 脚前双树根抓爪
		for cx_s: float in [-0.055, 0.055]:
			_add_skinned_tube(
				st,
				[Vector3(lx + cx_s, 0.05, 0.12), Vector3(lx + cx_s * 1.3, 0.01, 0.24)],
				[Vector2(0.042, 0.042), Vector2(0.012, 0.012)],
				5,
				[bark_dark, bark_dark],
				[_b1(bs), _b1(bs)],
				[_w1(), _w1()]
			)

	# 2) 腰盘古木底座 + 左右镂空肋木护笼 + 胸腔中央独立悬浮八面体青玉灵核！
	_add_skinned_tube(
		st,
		[Vector3(0.0, 0.80, 0.0), Vector3(0.0, 1.02, 0.0)],
		[Vector2(0.24, 0.19), Vector2(0.20, 0.16)],
		8,
		[bark_dark, bark_mid],
		[_b1(1), _b2(1, 2)],
		[_w1(), _w2(0.5, 0.5)]
	)
	# 中央发光青木灵核（100% 纯 TAG_GLOW 子网格！）
	_add_skinned_tube(
		st,
		[Vector3(0.0, 1.08, 0.02), Vector3(0.0, 1.24, 0.03), Vector3(0.0, 1.40, 0.02)],
		[Vector2(0.02, 0.02), Vector2(0.13, 0.12), Vector2(0.02, 0.02)],
		6,
		[rune_core.darkened(0.15), rune_core, rune_core.lightened(0.10)],
		[_b1(2), _b2(2, 3), _b1(3)],
		[_w1(), _w2(0.5, 0.5), _w1()]
	)
	# 环抱灵核的四根盘曲古藤胸肋 + 厚重青苔胸甲横梁
	for rib_s: float in [-1.0, 1.0]:
		for rz_s: float in [-1.0, 1.0]:
			_add_skinned_tube(
				st,
				[
					Vector3(rib_s * 0.14, 0.98, rz_s * 0.10),
					Vector3(rib_s * 0.26, 1.24, rz_s * 0.16),
					Vector3(rib_s * 0.22, 1.48, rz_s * 0.11),
				],
				[Vector2(0.055, 0.055), Vector2(0.062, 0.062), Vector2(0.070, 0.070)],
				6,
				[bark_dark, bark_mid, moss_cap],
				[_b1(2), _b2(2, 3), _b1(3)],
				[_w1(), _w2(0.4, 0.6), _w1()]
			)
	_add_skinned_tube(
		st,
		[Vector3(0.0, 1.42, 0.0), Vector3(0.0, 1.58, 0.02)],
		[Vector2(0.34, 0.23), Vector2(0.26, 0.19)],
		8,
		[bark_mid, moss_cap],
		[_b1(3), _b1(3)],
		[_w1(), _w1()]
	)

	# 3) 双侧层叠树皮巨肩甲（生发嫩绿新枝）+ 青铜箍重木巨拳
	for side_i: int in range(2):
		var sgn: float = -1.0 if side_i == 0 else 1.0
		var bu: int = 5 if side_i == 0 else 7
		var bf: int = 6 if side_i == 0 else 8
		# 肩甲与嫩枝
		_add_skinned_tube(
			st,
			[Vector3(sgn * 0.26, 1.56, 0.0), Vector3(sgn * 0.44, 1.44, 0.02), Vector3(sgn * 0.48, 1.32, 0.03)],
			[Vector2(0.14, 0.16), Vector2(0.19, 0.20), Vector2(0.14, 0.15)],
			7,
			[moss_cap, moss_cap, bark_dark],
			[_b2(3, bu), _b1(bu), _b1(bu)],
			[_w2(0.4, 0.6), _w1(), _w1()]
		)
		_add_skinned_tube(
			st,
			[Vector3(sgn * 0.36, 1.56, 0.0), Vector3(sgn * 0.48, 1.82, -0.04)],
			[Vector2(0.035, 0.035), Vector2(0.010, 0.010)],
			5,
			[bark_mid, moss_cap.lightened(0.12)],
			[_b1(bu), _b1(bu)],
			[_w1(), _w1()]
		)
		# 上臂 + 巨型树瘤重锤前臂 + 青铜束腕箍
		_add_skinned_tube(
			st,
			[Vector3(sgn * 0.36, 1.38, 0.02), Vector3(sgn * 0.46, 1.06, 0.06), Vector3(sgn * 0.50, 0.68, 0.12)],
			[Vector2(0.10, 0.10), Vector2(0.13, 0.14), Vector2(0.18, 0.19)],
			8,
			[bark_dark, bark_mid, bark_dark],
			[_b1(bu), _b2(bu, bf), _b1(bf)],
			[_w1(), _w2(0.35, 0.65), _w1()]
		)
		_add_skinned_tube(
			st,
			[Vector3(sgn * 0.48, 0.88, 0.09), Vector3(sgn * 0.49, 0.83, 0.10)],
			[Vector2(0.155, 0.165), Vector2(0.158, 0.168)],
			8,
			[bronze_band, bronze_band],
			[_b1(bf), _b1(bf)],
			[_w1(), _w1()]
		)

	# 4) 木雕傩神首（折棱面罩 + 苔藓怒眉檐 + 木髯护颌）+ 三枚发光青玉灵目 + 盘曲木角冠
	_add_skinned_tube(
		st,
		[Vector3(0.0, 1.52, 0.04), Vector3(0.0, 1.62, 0.07), Vector3(0.0, 1.76, 0.06), Vector3(0.0, 1.90, 0.04)],
		[Vector2(0.11, 0.11), Vector2(0.165, 0.155), Vector2(0.158, 0.150), Vector2(0.115, 0.115)],
		6,
		[bark_dark, bark_dark, bark_mid, moss_cap],
		[_b1(4), _b1(4), _b1(4), _b1(4)],
		[_w1(), _w1(), _w1(), _w1()]
	)
	# 傩面青苔横眉檐与青铜额箍
	_add_skinned_tube(
		st,
		[Vector3(-0.14, 1.80, 0.15), Vector3(0.14, 1.80, 0.15)],
		[Vector2(0.036, 0.048), Vector2(0.036, 0.048)],
		6,
		[moss_cap, moss_cap],
		[_b1(4), _b1(4)],
		[_w1(), _w1()]
	)
	for ex: float in [-0.062, 0.0, 0.062]:
		var ey: float = 1.76 if absf(ex) < 0.01 else 1.70
		_add_skinned_tube(
			st,
			[Vector3(ex, ey, 0.185), Vector3(ex, ey, 0.222)],
			[Vector2(0.024, 0.018), Vector2(0.015, 0.011)],
			6,
			[rune_core, rune_core],
			[_b1(4), _b1(4)],
			[_w1(), _w1()]
		)
	for hx_s: float in [-1.0, 1.0]:
		_add_skinned_tube(
			st,
			[Vector3(hx_s * 0.09, 1.84, 0.02), Vector3(hx_s * 0.24, 2.02, -0.02), Vector3(hx_s * 0.20, 2.18, -0.06)],
			[Vector2(0.038, 0.038), Vector2(0.026, 0.026), Vector2(0.008, 0.008)],
			6,
			[bark_mid, bark_dark, moss_cap],
			[_b1(4), _b1(4), _b1(4)],
			[_w1(), _w1(), _w1()]
		)

	var mesh: ArrayMesh = st.commit()
	_sculpt_cache["wood_golem"] = mesh
	return mesh


## ==================== 2. 四足灵宠、腐木妖狼与终章首领【雾隐狼王】解剖精模 ====================

static func build_beast_mesh(p_id: String, h_body: float, len_body: float) -> ArrayMesh:
	var ckey: String = "%s_%.2f_%.2f" % [p_id, h_body, len_body]
	if _sculpt_cache.has(ckey):
		return _sculpt_cache[ckey] as ArrayMesh

	if p_id == "pet_spirit_turtle":
		var t_mesh: ArrayMesh = _build_spirit_turtle_mesh(h_body, len_body)
		_sculpt_cache[ckey] = t_mesh
		return t_mesh

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var is_fox: bool = (p_id == "pet_fire_fox")
	var is_boss: bool = (p_id == "boss_mist_wolf_king")

	# 主皮毛全部统一 TAG_MATTE (0.30)，发光灵瞳/妖脉统一 TAG_GLOW (0.99)，金铃/玉饰统一 TAG_METAL (0.86)
	var col_coat: Color = Color(0.76, 0.34, 0.19, TAG_MATTE)
	var col_under: Color = Color(0.88, 0.84, 0.76, TAG_MATTE)
	var col_paws: Color = Color(0.88, 0.85, 0.80, TAG_MATTE) if is_fox else Color(0.13, 0.15, 0.17, TAG_MATTE)
	var col_mane: Color = Color(0.84, 0.50, 0.24, TAG_MATTE)
	var col_glow: Color = Color(0.90, 0.56, 0.22, TAG_GLOW)
	var col_ivory: Color = Color(0.88, 0.86, 0.80, TAG_MATTE)

	if is_boss:
		col_coat = Color(0.18, 0.24, 0.27, TAG_MATTE)
		col_under = Color(0.32, 0.40, 0.42, TAG_MATTE)
		col_paws = Color(0.11, 0.14, 0.16, TAG_MATTE)
		col_mane = Color(0.46, 0.56, 0.58, TAG_MATTE)
		col_glow = Color(0.36, 0.82, 0.68, TAG_GLOW)
	elif not is_fox:
		col_coat = Color(0.23, 0.22, 0.27, TAG_MATTE)
		col_under = Color(0.35, 0.33, 0.38, TAG_MATTE)
		col_mane = Color(0.34, 0.28, 0.38, TAG_MATTE)
		col_glow = Color(0.66, 0.38, 0.74, TAG_GLOW)

	# 1) 真实犬科/狐科曲趾解剖四肢（肉垫狼爪 -> 前倾跗骨 -> 后折飞节 -> 饱满股肌，Y=0.0 严格接地！）
	var lx: float = len_body * 0.23
	var lz_f: float = len_body * 0.32
	var lz_b: float = -len_body * 0.33
	var leg_defs: Array[Array] = [
		[5, Vector3(-lx, 0.0, lz_f), true],
		[6, Vector3(lx, 0.0, lz_f), true],
		[7, Vector3(-lx * 1.05, 0.0, lz_b), false],
		[8, Vector3(lx * 1.05, 0.0, lz_b), false],
	]
	for ld: Array in leg_defs:
		var bi: int = int(ld[0])
		var fp: Vector3 = ld[1] as Vector3
		var is_front: bool = bool(ld[2])
		var rp: float = h_body * (0.115 if is_fox else 0.135)
		var hock_z: float = -h_body * 0.05 if is_front else -h_body * 0.13
		_add_skinned_tube(
			st,
			[
				fp + Vector3(0.0, 0.0, rp * 0.32),
				fp + Vector3(0.0, h_body * 0.15, rp * 0.14),
				fp + Vector3(0.0, h_body * 0.46, hock_z),
				fp + Vector3(0.0, h_body * 0.98, -hock_z * 0.25),
			],
			[
				Vector2(rp * 1.08, rp * 1.28),
				Vector2(rp * 0.86, rp * 0.94),
				Vector2(rp * 0.88, rp * 0.98),
				Vector2(rp * 1.35, rp * 1.50),
			],
			8,
			[col_paws, col_paws, col_coat, col_coat],
			[_b1(bi), _b1(bi), _b1(bi), _b2(bi, 1)],
			[_w1(), _w1(), _w1(), _w2(0.65, 0.35)]
		)
		if is_boss:
			# 狼王前爪铁木利爪尖
			for cl_x: float in [-rp * 0.55, 0.0, rp * 0.55]:
				_add_skinned_tube(
					st,
					[fp + Vector3(cl_x, 0.04, rp * 1.25), fp + Vector3(cl_x, 0.01, rp * 2.15)],
					[Vector2(0.032, 0.032), Vector2(0.006, 0.006)],
					5,
					[col_ivory, col_paws],
					[_b1(bi), _b1(bi)],
					[_w1(), _w1()]
				)

	# 2) 收腰深胸流线躯干（细劲犬腰 -> 雄浑前胸 -> 昂扬颈项直连颅底，彻底消除颈部黑环缝隙！）
	var bw: float = len_body * (0.22 if is_fox else 0.26)
	var bh: float = h_body * (0.34 if is_fox else 0.39)
	_add_skinned_tube(
		st,
		[
			Vector3(0.0, h_body * 0.98, -len_body * 0.48),
			Vector3(0.0, h_body * 1.02, -len_body * 0.20),
			Vector3(0.0, h_body * 1.08, len_body * 0.08),
			Vector3(0.0, h_body * 1.18, len_body * 0.36),
			Vector3(0.0, h_body * 1.42, len_body * 0.56),
		],
		[
			Vector2(bw * 0.62, bh * 0.62),
			Vector2(bw * 0.82, bh * 0.78),
			Vector2(bw * 1.06, bh * 1.05),
			Vector2(bw * 1.22, bh * 1.18),
			Vector2(bw * 0.84, bh * 0.82),
		],
		12,
		[col_coat.darkened(0.10), col_coat, col_coat, col_mane if is_boss else col_coat.lightened(0.05), col_coat if is_fox else col_mane],
		[_b1(1), _b1(1), _b2(1, 2), _b1(2), _b2(2, 3)],
		[_w1(), _w1(), _w2(0.5, 0.5), _w1(), _w2(0.35, 0.65)]
	)

	# 胸前蓬松雪白胸绒（灵狐）/ 苍银护胸长鬃（狼王与妖狼）
	_add_skinned_tube(
		st,
		[
			Vector3(0.0, h_body * 1.30, len_body * 0.50),
			Vector3(0.0, h_body * 1.05, len_body * 0.51),
			Vector3(0.0, h_body * 0.82, len_body * 0.40),
		],
		[Vector2(bw * 0.68, bh * 0.46), Vector2(bw * 0.82, bh * 0.55), Vector2(bw * 0.25, bh * 0.20)],
		8,
		[col_under, col_under, col_under.darkened(0.08)],
		[_b2(3, 2), _b1(2), _b1(2)],
		[_w2(0.5, 0.5), _w1(), _w1()]
	)

	# 3) 精雕狼首/狐首（后枕深入颈鬃无缝衔接 + 独立修长上吻鼻梁 + 微张下颌 + 獠牙 + 发光双瞳 + 尖耸双耳）
	var head_y: float = h_body * 1.44
	var head_z: float = len_body * 0.56
	# 颅骨与上吻鼻梁
	_add_skinned_tube(
		st,
		[
			Vector3(0.0, head_y - h_body * 0.04, head_z - len_body * 0.10),
			Vector3(0.0, head_y + h_body * 0.04, head_z + len_body * 0.08),
			Vector3(0.0, head_y - h_body * 0.03, head_z + len_body * 0.23),
			Vector3(0.0, head_y - h_body * 0.05, head_z + len_body * 0.34),
		],
		[
			Vector2(bw * 0.80, bh * 0.76),
			Vector2(bw * 0.68, bh * 0.62),
			Vector2(bw * (0.30 if is_fox else 0.40), bh * 0.34),
			Vector2(bw * 0.14, bh * 0.15),
		],
		10,
		[col_coat, col_coat.lightened(0.05), col_under if is_fox else col_coat, Color(0.12, 0.13, 0.15, TAG_MATTE)],
		[_b2(3, 2), _b1(3), _b1(3), _b1(3)],
		[_w2(0.75, 0.25), _w1(), _w1(), _w1()]
	)
	# 独立下颌（狼类微张威慑咆哮露出利齿，灵狐秀巧闭合）
	var jaw_drop: float = -h_body * (0.04 if is_fox else 0.13)
	_add_skinned_tube(
		st,
		[
			Vector3(0.0, head_y - h_body * 0.10, head_z + len_body * 0.04),
			Vector3(0.0, head_y - h_body * 0.08 + jaw_drop, head_z + len_body * 0.27),
		],
		[Vector2(bw * 0.44, bh * 0.24), Vector2(bw * 0.18, bh * 0.12)],
		8,
		[col_under, col_under.darkened(0.15)],
		[_b1(3), _b1(3)],
		[_w1(), _w1()]
	)
	# 发光妖瞳/琥珀狐眸 + 狼类上下四枚森白獠牙
	for sx_e: float in [-1.0, 1.0]:
		_add_skinned_tube(
			st,
			[
				Vector3(sx_e * bw * 0.48, head_y + h_body * 0.06, head_z + len_body * 0.10),
				Vector3(sx_e * bw * 0.58, head_y + h_body * 0.07, head_z + len_body * 0.15),
			],
			[Vector2(bw * 0.15, bh * 0.11), Vector2(bw * 0.09, bh * 0.07)],
			6,
			[col_glow, col_glow],
			[_b1(3), _b1(3)],
			[_w1(), _w1()]
		)
		if not is_fox:
			_add_skinned_tube(
				st,
				[
					Vector3(sx_e * bw * 0.22, head_y - h_body * 0.06, head_z + len_body * 0.25),
					Vector3(sx_e * bw * 0.20, head_y - h_body * 0.15, head_z + len_body * 0.26),
				],
				[Vector2(bw * 0.06, bw * 0.06), Vector2(0.004, 0.004)],
				5,
				[col_ivory, col_ivory],
				[_b1(3), _b1(3)],
				[_w1(), _w1()]
			)
		# 双耳（灵狐修长雪绒大耳，妖狼后掠尖耳）
		var ear_h: float = h_body * (0.56 if is_fox else 0.42)
		_add_skinned_tube(
			st,
			[
				Vector3(sx_e * bw * 0.44, head_y + h_body * 0.15, head_z + len_body * 0.01),
				Vector3(sx_e * bw * 0.66, head_y + ear_h * 0.62, head_z - len_body * 0.03),
				Vector3(sx_e * bw * 0.74, head_y + ear_h, head_z - len_body * 0.06),
			],
			[Vector2(bw * 0.24, bw * 0.18), Vector2(bw * 0.16, bw * 0.12), Vector2(0.010, 0.010)],
			6,
			[col_coat, col_under if is_fox else col_mane, col_under if is_fox else col_paws],
			[_b1(3), _b1(3), _b1(3)],
			[_w1(), _w1(), _w1()]
		)

	# 4) 灵狐专属：额间朱砂火莲印 + 颔下错金铜铃（完全外露于雪白胸绒正前，不穿模！）
	if is_fox:
		_add_skinned_tube(
			st,
			[Vector3(0.0, head_y + h_body * 0.13, head_z + len_body * 0.10), Vector3(0.0, head_y + h_body * 0.21, head_z + len_body * 0.12)],
			[Vector2(0.016, 0.012), Vector2(0.006, 0.006)],
			6,
			[col_glow, col_glow],
			[_b1(3), _b1(3)],
			[_w1(), _w1()]
		)
		var gold_bell: Color = Color(0.80, 0.64, 0.28, TAG_METAL)
		_add_skinned_tube(
			st,
			[Vector3(0.0, h_body * 1.18, len_body * 0.58), Vector3(0.0, h_body * 1.28, len_body * 0.58)],
			[Vector2(0.038, 0.038), Vector2(0.032, 0.032)],
			8,
			[gold_bell.darkened(0.12), gold_bell],
			[_b2(2, 3), _b2(2, 3)],
			[_w2(0.5, 0.5), _w2(0.5, 0.5)]
		)

	# 5) 饱满多节弧形兽尾（赤焰灵狐三尾雪尖流火 / 雾隐狼王双股苍云巨尾 / 妖狼狂野狼尾）
	var tail_cnt: int = 3 if is_fox else (2 if is_boss else 1)
	for ti: int in range(tail_cnt):
		var tx_f: float = float(ti - (tail_cnt - 1) * 0.5)
		var sx_t: float = tx_f * bw * 0.95
		_add_skinned_tube(
			st,
			[
				Vector3(sx_t * 0.20, h_body * 1.04, -len_body * 0.45),
				Vector3(sx_t * 0.65, h_body * 1.26, -len_body * 0.72),
				Vector3(sx_t * 1.05, h_body * 1.58, -len_body * 0.98),
				Vector3(sx_t * 1.18, h_body * 1.82, -len_body * 1.14),
			],
			[
				Vector2(bw * 0.32, bw * 0.32),
				Vector2(bw * (0.62 if is_fox else 0.52), bw * (0.62 if is_fox else 0.52)),
				Vector2(bw * (0.48 if is_fox else 0.36), bw * (0.48 if is_fox else 0.36)),
				Vector2(0.015, 0.015),
			],
			8,
			[col_coat, col_coat.lightened(0.08), col_under if is_fox else col_mane, col_under],
			[_b2(4, 1), _b1(4), _b1(4), _b1(4)],
			[_w2(0.7, 0.3), _w1(), _w1(), _w1()]
		)

	# 6) 腐木妖狼专属：脊背突刺紫晶瘴棘
	if not is_fox and not is_boss:
		for spi: int in range(3):
			var sp_z: float = lerpf(len_body * 0.32, -len_body * 0.16, float(spi) / 2.0)
			var sp_b: int = 2 if spi == 0 else 1
			_add_skinned_tube(
				st,
				[Vector3(0.0, h_body * 1.32, sp_z), Vector3(0.0, h_body * 1.66 - float(spi) * 0.05, sp_z - 0.08)],
				[Vector2(bw * 0.18, bw * 0.22), Vector2(0.008, 0.008)],
				5,
				[col_glow.darkened(0.20), col_glow],
				[_b1(sp_b), _b1(sp_b)],
				[_w1(), _w1()]
			)

	# 7) 终章首领【雾隐狼王】专属霸气部件：
	#    (a) 盘枝苍木鹿角妖冠 + 额心青玉妖丹
	#    (b) 左右各三束飞扬苍银披肩剑鬃
	#    (c) 双肩盘根古木罡气护甲 + 背脊三道发光青木灵脉晶簇！
	if is_boss:
		var wood_armor: Color = Color(0.24, 0.18, 0.13, TAG_MATTE)
		# 额心发光青玉妖丹
		_add_skinned_tube(
			st,
			[Vector3(0.0, head_y + h_body * 0.16, head_z + len_body * 0.08), Vector3(0.0, head_y + h_body * 0.32, head_z + len_body * 0.14)],
			[Vector2(0.09, 0.10), Vector2(0.015, 0.015)],
			6,
			[col_glow, col_glow.lightened(0.12)],
			[_b1(3), _b1(3)],
			[_w1(), _w1()]
		)
		# 左右盘枝苍木妖角（主干 + 分叉枝角）
		for sx_a: float in [-1.0, 1.0]:
			_add_skinned_tube(
				st,
				[
					Vector3(sx_a * 0.16, head_y + h_body * 0.20, head_z + 0.02),
					Vector3(sx_a * 0.42, head_y + h_body * 0.54, head_z - 0.14),
					Vector3(sx_a * 0.58, head_y + h_body * 0.88, head_z - 0.34),
				],
				[Vector2(0.075, 0.075), Vector2(0.052, 0.052), Vector2(0.014, 0.014)],
				7,
				[wood_armor, wood_armor.lightened(0.12), col_mane],
				[_b1(3), _b1(3), _b1(3)],
				[_w1(), _w1(), _w1()]
			)
			_add_skinned_tube(
				st,
				[
					Vector3(sx_a * 0.36, head_y + h_body * 0.46, head_z - 0.10),
					Vector3(sx_a * 0.28, head_y + h_body * 0.78, head_z + 0.08),
				],
				[Vector2(0.040, 0.040), Vector2(0.010, 0.010)],
				6,
				[wood_armor.lightened(0.10), col_mane],
				[_b1(3), _b1(3)],
				[_w1(), _w1()]
			)
		# 三叠苍银飞扬披肩狼鬃 + 盘根木罡肩甲
		for sx_m: float in [-1.0, 1.0]:
			for mi: int in range(3):
				var my_off: float = float(mi) * 0.16
				var mz_off: float = float(mi) * 0.22
				_add_skinned_tube(
					st,
					[
						Vector3(sx_m * bw * 0.85, h_body * 1.42 - my_off, len_body * 0.42 - mz_off),
						Vector3(sx_m * bw * 1.52, h_body * 1.48 - my_off * 0.8, len_body * 0.16 - mz_off),
						Vector3(sx_m * bw * 1.72, h_body * 1.56 - my_off * 0.6, -len_body * 0.08 - mz_off),
					],
					[Vector2(0.14, 0.11), Vector2(0.11, 0.08), Vector2(0.015, 0.015)],
					6,
					[col_mane, col_mane.lightened(0.12), col_under],
					[_b1(2), _b2(2, 1), _b1(1)],
					[_w1(), _w2(0.6, 0.4), _w1()]
				)
			# 双肩古木罡甲
			_add_skinned_tube(
				st,
				[
					Vector3(sx_m * bw * 0.95, h_body * 1.05, len_body * 0.36),
					Vector3(sx_m * bw * 1.32, h_body * 1.24, len_body * 0.30),
					Vector3(sx_m * bw * 1.15, h_body * 1.38, len_body * 0.18),
				],
				[Vector2(0.12, 0.18), Vector2(0.14, 0.22), Vector2(0.06, 0.10)],
				6,
				[wood_armor.darkened(0.12), wood_armor, wood_armor.lightened(0.10)],
				[_b1(2), _b1(2), _b1(2)],
				[_w1(), _w1(), _w1()]
			)
		# 背脊四簇发光青木灵晶棘（呼应首领【木罡护体】机制！）
		for ci: int in range(4):
			var cz_p: float = lerpf(len_body * 0.34, -len_body * 0.26, float(ci) / 3.0)
			var cb: int = 2 if ci <= 1 else 1
			_add_skinned_tube(
				st,
				[
					Vector3(0.0, h_body * 1.44 - float(ci) * 0.04, cz_p),
					Vector3(0.0, h_body * 1.88 - float(ci) * 0.08, cz_p - 0.14),
				],
				[Vector2(0.11, 0.14), Vector2(0.012, 0.012)],
				6,
				[col_glow.darkened(0.18), col_glow],
				[_b1(cb), _b1(cb)],
				[_w1(), _w1()]
			)

	var mesh: ArrayMesh = st.commit()
	_sculpt_cache[ckey] = mesh
	return mesh


## ==================== 3. 玄水八卦灵龟精模 ====================

static func _build_spirit_turtle_mesh(h_body: float, len_body: float) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var shell_jade: Color = Color(0.20, 0.44, 0.42, TAG_METAL)
	var shell_rim: Color = Color(0.62, 0.50, 0.26, TAG_METAL)
	var skin_teal: Color = Color(0.24, 0.36, 0.36, TAG_MATTE)
	var rune_aqua: Color = Color(0.38, 0.78, 0.76, TAG_GLOW)

	var lx: float = len_body * 0.36
	var lz: float = len_body * 0.30
	for ld: Array in [[5, Vector3(-lx, 0.0, lz)], [6, Vector3(lx, 0.0, lz)], [7, Vector3(-lx, 0.0, -lz)], [8, Vector3(lx, 0.0, -lz)]]:
		var bi: int = int(ld[0])
		var fp: Vector3 = ld[1] as Vector3
		_add_skinned_tube(
			st,
			[fp, fp + Vector3(0.0, h_body * 0.65, 0.0)],
			[Vector2(0.075, 0.095), Vector2(0.065, 0.075)],
			7,
			[skin_teal.darkened(0.15), skin_teal],
			[_b1(bi), _b2(bi, 1)],
			[_w1(), _w2(0.7, 0.3)]
		)

	# 穹顶八棱八卦青玉龟甲 + 金边甲裙 + 背顶发光水纹阵芯
	_add_skinned_tube(
		st,
		[
			Vector3(0.0, h_body * 0.62, 0.0),
			Vector3(0.0, h_body * 0.76, 0.0),
			Vector3(0.0, h_body * 1.32, 0.0),
			Vector3(0.0, h_body * 1.56, 0.0),
		],
		[
			Vector2(len_body * 0.48, len_body * 0.56),
			Vector2(len_body * 0.54, len_body * 0.62),
			Vector2(len_body * 0.40, len_body * 0.46),
			Vector2(len_body * 0.08, len_body * 0.10),
		],
		8,
		[shell_rim, shell_jade, shell_jade.lightened(0.08), shell_rim],
		[_b1(1), _b1(1), _b1(1), _b1(1)],
		[_w1(), _w1(), _w1(), _w1()]
	)
	_add_skinned_tube(
		st,
		[Vector3(0.0, h_body * 1.55, 0.0), Vector3(0.0, h_body * 1.64, 0.0)],
		[Vector2(0.08, 0.08), Vector2(0.02, 0.02)],
		6,
		[rune_aqua, rune_aqua],
		[_b1(1), _b1(1)],
		[_w1(), _w1()]
	)
	# 龙龟首与灵尾
	_add_skinned_tube(
		st,
		[Vector3(0.0, h_body * 0.88, len_body * 0.48), Vector3(0.0, h_body * 1.12, len_body * 0.72), Vector3(0.0, h_body * 1.08, len_body * 0.88)],
		[Vector2(0.09, 0.09), Vector2(0.10, 0.10), Vector2(0.05, 0.05)],
		8,
		[skin_teal, skin_teal.lightened(0.08), skin_teal],
		[_b1(2), _b1(3), _b1(3)],
		[_w1(), _w1(), _w1()]
	)
	_add_skinned_tube(
		st,
		[Vector3(0.0, h_body * 0.80, -len_body * 0.52), Vector3(0.0, h_body * 0.96, -len_body * 0.82)],
		[Vector2(0.06, 0.06), Vector2(0.01, 0.01)],
		6,
		[skin_teal, rune_aqua],
		[_b1(4), _b1(4)],
		[_w1(), _w1()]
	)
	return st.commit()
