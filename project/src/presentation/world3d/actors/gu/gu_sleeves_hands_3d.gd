class_name GuSleevesHands3D
extends RefCounted
## Gu Changqing L3 Micro-Module 3 (AB-10 / TA-05): 顾长青专属【文武鸳鸯袖】、八瓣镶玉护臂与 14 节真五指手 (~2,800 Tris)
## 包含 6 个独立 L3 原子件：
## [L3-15] 左手潇湘流云五褶广袖（28x14 双三次垂坠布料曲面 + 织锦滚边袖缘 + 袖腔内衬）
## [L3-16] 左腕雪白百褶中衣内袖口
## [L3-17] 左手 14 指节独立真五指【捏剑诀手势】（食指中指并拢微伸、无名指小指自然内扣、拇指扣按无名指节！）
## [L3-18] 右手青云束袖 + 八瓣乌革错金嵌玉剑修护臂（配立体交叉青绫绑袖丝绦）
## [L3-19] 右手 14 指节独立真五指【执剑握柄手】（精准环抱 hand_r 局部原点 (0.35, 0.99, 0.09) 剑柄！）

const M = preload("res://src/presentation/world3d/actors/actor_micro_craft_3d.gd")


## 构造单根 3 指节（近节 -> 中节 -> 远节指肚）独立手指，指根无缝嵌入掌骨！
static func _add_three_joint_finger(
	st: SurfaceTool,
	knuckle_base: Vector3,
	p_mid1: Vector3,
	p_mid2: Vector3,
	p_tip: Vector3,
	r_base: float,
	col_skin: Color,
	bone_id: int
) -> void:
	var bf: PackedInt32Array = M.b1(bone_id)
	var wu: PackedFloat32Array = M.w1()
	M.add_closed_loft(
		st,
		[knuckle_base, p_mid1, p_mid2, p_tip],
		[
			Vector2(r_base, r_base * 1.06),
			Vector2(r_base * 0.88, r_base * 0.92),
			Vector2(r_base * 0.78, r_base * 0.82),
			Vector2(r_base * 0.62, r_base * 0.65),
		],
		8,
		[col_skin, col_skin.lightened(0.02), col_skin.darkened(0.02), col_skin.darkened(0.05)],
		[bf, bf, bf, bf],
		[wu, wu, wu, wu],
		true,
		true
	)


static func build_into(
	st: SurfaceTool,
	col_robe: Color,
	col_robe_deep: Color,
	col_trim: Color,
	col_white: Color,
	col_leather: Color,
	col_jade: Color,
	col_gilt: Color,
	col_skin_raw: Color
) -> void:
	var c_hand: Color = Color(col_skin_raw.r, col_skin_raw.g, col_skin_raw.b, M.TAG_HAND)

	# ==================== 1. 左臂：【潇湘流云五褶广袖】+ 素白中衣内袖 + 剑诀真五指左手 ====================
	var wrist_l: Vector3 = Vector3(-0.376, 1.002, 0.068)
	var sl_u: int = 24
	var sl_v: int = 11
	var sl_centers: Array[Vector3] = [
		Vector3(-0.106, 1.412, -0.002),
		Vector3(-0.218, 1.318, 0.008),
		Vector3(-0.308, 1.168, 0.036),
		Vector3(-0.368, 1.028, 0.064),
		Vector3(-0.360, 1.034, 0.060),
	]
	var sl_verts: Array[Dictionary] = []
	var row_cols: Array[Color] = []
	for iv: int in range(sl_v + 1):
		var v: float = float(iv) / float(sl_v)
		var seg_f: float = (v / 0.90) * 3.0 if v <= 0.90 else (3.0 + (v - 0.90) / 0.10)
		var i_c: int = clampi(int(floor(seg_f)), 0, 3)
		var lt_c: float = seg_f - float(i_c)
		var c_pos: Vector3 = sl_centers[i_c].lerp(sl_centers[i_c + 1], lt_c)

		var tang_l: Vector3 = Vector3(-0.55, -0.82, 0.16).normalized()
		var fwd_l: Vector3 = Vector3.FORWARD
		var down_l: Vector3 = tang_l.cross(fwd_l).normalized()
		if down_l.y > 0.0:
			down_l = -down_l
		fwd_l = down_l.cross(tang_l).normalized()

		var w_rad: float = lerpf(0.080, 0.084, sin(minf(1.0, v / 0.90) * PI * 0.7))
		var drop_rad: float = lerpf(0.084, 0.190, pow(minf(1.0, v / 0.90), 0.82))
		if v > 0.91:
			var tin: float = (v - 0.91) / 0.09
			w_rad = lerpf(w_rad, 0.031, tin)
			drop_rad = lerpf(drop_rad, 0.033, tin)

		var r_col: Color = col_robe
		if iv == sl_v - 2:
			r_col = col_trim # 齐整青白织锦袖缘襕边，绝不线性晕色！
		elif iv >= sl_v - 1:
			r_col = col_robe_deep.darkened(0.35)
		row_cols.append(r_col)

		var b_sl: PackedInt32Array
		var w_sl: PackedFloat32Array
		if v < 0.28:
			var s_bl: float = v / 0.28
			b_sl = M.b2(3, 5)
			w_sl = M.w2(1.0 - s_bl * 0.70, s_bl * 0.70)
		elif v < 0.68:
			var bt_l: float = (v - 0.28) / 0.40
			b_sl = M.b2(5, 6)
			w_sl = M.w2(1.0 - bt_l * 0.85, bt_l * 0.85)
		else:
			b_sl = M.b1(6)
			w_sl = M.w1()

		for iu: int in range(sl_u + 1):
			var u: float = float(iu) / float(sl_u)
			var ang: float = u * TAU
			var ca: float = cos(ang)
			var sa: float = sin(ang)
			var drape_fold: float = (0.011 * cos(ang * 5.0) * sin(minf(1.0, v / 0.90) * PI)) if (sa > 0.0 and v < 0.91) else 0.0
			var ry_cur: float = (drop_rad + drape_fold) if sa > 0.0 else minf(w_rad, drop_rad * 0.52)
			var d_vec: Vector3 = fwd_l * (ca * (w_rad + drape_fold * 0.4)) + down_l * (sa * ry_cur)
			var n_vec: Vector3 = (fwd_l * (ca + sin(ang * 5.0) * 0.18) + down_l * sa).normalized()
			sl_verts.append({
				"p": c_pos + d_vec,
				"n": n_vec,
				"uv": Vector2(u * 1.5, v * 1.5),
				"c": r_col,
				"b": b_sl,
				"w": w_sl,
			})
	for iv: int in range(sl_v):
		var c_band: Color = row_cols[iv]
		for iu: int in range(sl_u):
			var i0: int = iv * (sl_u + 1) + iu
			var i1: int = i0 + 1
			var i2: int = i0 + (sl_u + 1)
			var i3: int = i2 + 1
			var v0c: Dictionary = sl_verts[i0].duplicate()
			var v1c: Dictionary = sl_verts[i1].duplicate()
			var v2c: Dictionary = sl_verts[i2].duplicate()
			var v3c: Dictionary = sl_verts[i3].duplicate()
			v0c["c"] = c_band
			v1c["c"] = c_band
			v2c["c"] = c_band
			v3c["c"] = c_band
			M.emit_skinned_tri(st, v0c, v1c, v2c)
			M.emit_skinned_tri(st, v1c, v3c, v2c)

	# [L3-16] 左腕雪白百褶中衣内袖口
	M.add_closed_loft(
		st,
		[Vector3(-0.354, 1.052, 0.055), wrist_l],
		[Vector2(0.031, 0.033), Vector2(0.025, 0.027)],
		12,
		[col_white.darkened(0.08), col_white],
		[M.b1(6), M.b1(6)],
		[M.w1(), M.w1()],
		true,
		false
	)

	# [L3-17] 左手 14 节真五指【捏剑诀仙姿手】（掌体 + 食中二指并立微伸 + 无名小指内敛微曲 + 拇指内扣！）
	M.add_closed_loft(
		st,
		[
			wrist_l,
			wrist_l + Vector3(-0.010, -0.028, 0.014),
			wrist_l + Vector3(-0.014, -0.056, 0.028),
		],
		[Vector2(0.021, 0.024), Vector2(0.015, 0.033), Vector2(0.013, 0.031)],
		12,
		[c_hand, c_hand, c_hand.darkened(0.02)],
		[M.b1(6), M.b1(6), M.b1(6)],
		[M.w1(), M.w1(), M.w1()],
		false,
		true
	)
	var palm_end_l: Vector3 = wrist_l + Vector3(-0.014, -0.054, 0.028)
	# 食指 & 中指（修长舒展，呈御剑剑诀姿！）
	_add_three_joint_finger(st, palm_end_l + Vector3(0.002, 0.004, 0.020), palm_end_l + Vector3(-0.002, -0.022, 0.034), palm_end_l + Vector3(-0.004, -0.044, 0.045), palm_end_l + Vector3(-0.005, -0.062, 0.054), 0.0068, c_hand, 6)
	_add_three_joint_finger(st, palm_end_l + Vector3(0.001, 0.002, 0.007), palm_end_l + Vector3(-0.003, -0.026, 0.020), palm_end_l + Vector3(-0.005, -0.050, 0.032), palm_end_l + Vector3(-0.006, -0.070, 0.041), 0.0070, c_hand, 6)
	# 无名指 & 小指（自然优雅内弯半握）
	_add_three_joint_finger(st, palm_end_l + Vector3(-0.001, 0.0, -0.006), palm_end_l + Vector3(0.004, -0.022, -0.002), palm_end_l + Vector3(0.014, -0.036, 0.008), palm_end_l + Vector3(0.022, -0.034, 0.018), 0.0065, c_hand, 6)
	_add_three_joint_finger(st, palm_end_l + Vector3(-0.002, -0.002, -0.018), palm_end_l + Vector3(0.004, -0.018, -0.014), palm_end_l + Vector3(0.013, -0.030, -0.005), palm_end_l + Vector3(0.020, -0.028, 0.004), 0.0056, c_hand, 6)
	# 左手三节拇指（扣向掌心剑诀位）
	_add_three_joint_finger(st, wrist_l + Vector3(-0.002, -0.022, 0.022), wrist_l + Vector3(0.008, -0.042, 0.038), wrist_l + Vector3(0.010, -0.058, 0.042), wrist_l + Vector3(0.008, -0.068, 0.036), 0.0082, c_hand, 6)

	# ==================== 2. 右臂：【束袖八瓣乌革镶青玉护臂】+ 14节五指紧握剑柄右手 ====================
	# 上臂连肩通袖利落收束剑袖 (arm_r -> forearm_r)
	M.build_asymmetric_sleeve(st, 1.0, 0.106, Vector3(0.305, 1.185, 0.040), 0.068, 0.062, col_robe, col_robe_deep, 7, 8)

	# [L3-18] 右前臂八瓣乌革剑修护臂（forearm_r (0.30, 1.19, 0.04) -> hand_r 腕根 (0.346, 1.018, 0.082)）
	var p_elb_r: Vector3 = Vector3(0.302, 1.185, 0.040)
	var p_wri_r: Vector3 = Vector3(0.346, 1.018, 0.082)
	M.add_closed_loft(
		st,
		[p_elb_r, p_elb_r.lerp(p_wri_r, 0.5), p_wri_r],
		[Vector2(0.045, 0.047), Vector2(0.038, 0.040), Vector2(0.029, 0.031)],
		12,
		[col_leather, col_leather.darkened(0.08), col_leather],
		[M.b1(8), M.b1(8), M.b2(8, 9)],
		[M.w1(), M.w1(), M.w2(0.6, 0.4)],
		true,
		true
	)
	# 护臂外侧镶嵌长条青玉护甲片 + 上下错金束环 + 十字绑袖丝绦
	M.add_ribbon_strip(
		st,
		[p_elb_r + Vector3(0.042, -0.015, 0.012), p_wri_r + Vector3(0.028, 0.018, 0.008)],
		[0.018, 0.014],
		[Vector3(0.92, 0.15, 0.35), Vector3(0.92, 0.15, 0.35)],
		0.007,
		col_jade,
		col_gilt,
		[M.b1(8), M.b1(8)],
		[M.w1(), M.w1()]
	)
	for gr_t: float in [0.08, 0.42, 0.74, 0.96]:
		var gp: Vector3 = p_elb_r.lerp(p_wri_r, gr_t)
		var gr: float = lerpf(0.047, 0.031, gr_t)
		var c_ring: Color = col_gilt if (gr_t < 0.2 or gr_t > 0.9) else col_trim
		M.add_closed_loft(
			st,
			[gp, gp + (p_wri_r - p_elb_r).normalized() * 0.016],
			[Vector2(gr, gr), Vector2(gr, gr)],
			12,
			[c_ring, c_ring],
			[M.b1(8), M.b1(8)],
			[M.w1(), M.w1()],
			false,
			false
		)

	# [L3-19] 右手 14 节真五指【执剑握柄手】（100% 绑定至骨骼 9 hand_r，掌心精准包覆剑柄轴心 (0.350, 0.990, 0.090)！）
	var grip_c: Vector3 = Vector3(0.350, 0.990, 0.090) # 骨骼 9 hand_r 的精确全局初始原点！
	# 右掌背（位于剑柄外右侧 x + 0.018，向下包裹）
	M.add_closed_loft(
		st,
		[
			p_wri_r,
			grip_c + Vector3(0.018, 0.010, -0.008),
			grip_c + Vector3(0.020, -0.016, 0.018),
		],
		[Vector2(0.022, 0.024), Vector2(0.015, 0.032), Vector2(0.014, 0.030)],
		12,
		[c_hand, c_hand, c_hand.darkened(0.03)],
		[M.b2(9, 8), M.b1(9), M.b1(9)],
		[M.w2(0.7, 0.3), M.w1(), M.w1()],
		true,
		true
	)
	# 食指、中指、无名指、小指四指沿剑柄轴（+Z 倾斜角）依次排列，外绕底侧回扣剑柄左侧！
	for fi: int in range(4):
		var f_z: float = 0.026 - float(fi) * 0.015
		var f_y: float = -0.006 - float(fi) * 0.004
		var f_r: float = 0.0068 - float(fi == 3) * 0.0010
		_add_three_joint_finger(
			st,
			grip_c + Vector3(0.020, f_y + 0.008, f_z),      # 掌指关节（剑柄右侧）
			grip_c + Vector3(0.014, f_y - 0.018, f_z + 0.004), # 近节指骨（绕剑柄下方）
			grip_c + Vector3(-0.012, f_y - 0.016, f_z + 0.004), # 中节指骨（扣上剑柄左侧）
			grip_c + Vector3(-0.018, f_y + 0.002, f_z + 0.002), # 远节指尖（紧贴柄绳！）
			f_r,
			c_hand,
			9
		)
	# 右手三节拇指（自上方内侧压扣食指与剑柄上方，形成真实武术活把剑握姿！）
	_add_three_joint_finger(
		st,
		grip_c + Vector3(0.006, 0.018, 0.004),
		grip_c + Vector3(-0.014, 0.014, 0.018),
		grip_c + Vector3(-0.018, 0.002, 0.030),
		grip_c + Vector3(-0.012, -0.006, 0.036),
		0.0082,
		c_hand,
		9
	)
