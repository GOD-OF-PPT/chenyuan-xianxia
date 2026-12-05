class_name GuGarmentBoots3D
extends RefCounted
## Gu Changqing L3 Micro-Module 4 (AB-10 / TA-05): 顾长青专属【交领右衽滚边剑袍、八卦护心镜、七銙玉带、镂空双鱼佩、四片高开衩剑裳、行滕绑腿与千层底云头剑靴】 (~3,900 Tris)
## 包含 9 个独立 L3 原子件：
## [L3-20] 30x13 束腰修身青云上衣曲面（含胸大肌微棱、背阔肌与腰封上方自然垂坠束褶）
## [L3-21] 三叠平裁贴胸【交领右衽 (y字领)】（素白中衣护领 + 右底襟 + 左主压襟）+ 3mm 立体圆管丝绸滚边嵌线
## [L3-22] 斜跨负剑牛皮绶带 + 八棱错金青铜【八卦护心镜】（镶发光青玉阵眼）
## [L3-23] 多层【七銙青玉革带】（织锦束腰抱肚 + 乌革主带 + 上下错金嵌线 + 7 枚独立倒角青玉带銙 + 正中双螭咬合玉带扣）
## [L3-24] 右胯【镂空双鱼青玉佩】（盘长结系绳 + 错金云头坠架 + 阴阳双鱼环抱玉璧 + 中悬灵珠 + 7 缕独立分丝朱红流苏穗）
## [L3-25] 四片双面【高开衩百褶流云剑裳】（五褶马面正裙门 + 双开燕尾后剑裳 + 左右护胯侧云摆，含深靛内衬与青白织锦襕边）
## [L3-26] 内层修身【玄青束口武裤】（含大腿与膝窝布料自然横褶）
## [L3-27] 双小腿【螺旋十字交叠行滕绑腿】（每侧 6 道立体斜交凸起绑带）
## [L3-28] 宋明【千层白底如意云头剑靴】（微翘舟形千层白毡底 + 沿条压边 + 玄缎靴筒 + 靴梁中脊线 + 三卷立体如意云头靴尖 + 踝扣）

const M = preload("res://src/presentation/world3d/actors/actor_micro_craft_3d.gd")


## 计算顾长青修长剑修上身躯干曲面点与外法线（v = 0.0 腰胯 y=0.91 -> v = 1.0 颈根 y=1.472）
static func _eval_torso(u: float, v: float) -> Dictionary:
	var y: float = lerpf(0.910, 1.472, v)
	var ang: float = u * TAU # ang = 0 正前(+Z), PI/2 左(+X), PI 正后(-Z), 3PI/2 右(-X)
	var sx: float = sin(ang)
	var cz: float = cos(ang)
	var front_m: float = maxf(0.0, cz)
	var back_m: float = maxf(0.0, -cz)

	# 青年剑修倒三角劲腰胸肩包络：髋部微收 -> 革带束腰极窄 -> 束腰上方丝绸微鼓 -> 饱满胸肩 -> 贴合颈根
	var rx: float = 0.134
	var rz: float = 0.102
	if v < 0.18:
		# 腰带下缘至束腰最窄处 (y = 0.910 .. 1.011)
		var t: float = v / 0.18
		rx = lerpf(0.136, 0.118, smoothstep(0.0, 1.0, t))
		rz = lerpf(0.104, 0.092, smoothstep(0.0, 1.0, t))
	elif v < 0.74:
		# 束腰 -> 胸膛背阔肌最宽处 (y = 1.011 .. 1.326)
		var t: float = (v - 0.18) / 0.56
		rx = lerpf(0.118, 0.160, smoothstep(0.0, 0.92, t))
		rz = lerpf(0.092, 0.116, smoothstep(0.0, 0.88, t))
	elif v < 0.91:
		# 胸肩 -> 斜方肌肩颈过渡 (y = 1.326 .. 1.421)
		var t: float = (v - 0.74) / 0.17
		rx = lerpf(0.160, 0.126, smoothstep(0.0, 1.0, t))
		rz = lerpf(0.116, 0.092, smoothstep(0.0, 1.0, t))
	else:
		# 领口严密收拢贴合颈根 (y = 1.421 .. 1.472)
		var t: float = (v - 0.91) / 0.09
		rx = lerpf(0.126, 0.053, smoothstep(0.0, 1.0, t))
		rz = lerpf(0.092, 0.055, smoothstep(0.0, 1.0, t))

	# 腰封正上方 (v ≈ 0.27, y ≈ 1.062) 丝绸束腰自然蓬起与 8 道微竖褶！
	var blouse_env: float = exp(-pow((v - 0.265) / 0.065, 2.0))
	var blouse_r: float = blouse_env * (0.0065 + 0.0028 * cos(ang * 8.0))

	# 胸大肌双侧微隆与胸骨中沟、背部肩胛微隆
	var pec_env: float = exp(-pow((v - 0.68) / 0.14, 2.0)) * front_m
	var pec_bump: float = 0.0075 * pec_env * (1.0 - 0.55 * exp(-pow(sx * 5.5, 2.0)))
	var scap_bump: float = 0.0060 * exp(-pow((v - 0.68) / 0.15, 2.0)) * back_m * (1.0 - 0.65 * exp(-pow(sx * 5.0, 2.0)))

	var px: float = sx * (rx + blouse_r)
	var pz: float = cz * (rz + blouse_r) + pec_bump - scap_bump
	var nrm: Vector3 = Vector3(sx * 1.05, 0.32 if v > 0.86 else (-0.12 * (v - 0.265) * 8.0 * blouse_env), cz * 1.15).normalized()
	return {"p": Vector3(px, y, pz), "n": nrm}


static func _torso_bone_weights(y: float) -> Array:
	if y < 1.02:
		var t0: float = clampf((y - 0.91) / 0.11, 0.0, 1.0)
		return [M.b2(1, 2), M.w2(1.0 - t0 * 0.75, t0 * 0.75)]
	elif y < 1.24:
		var t1: float = clampf((y - 1.02) / 0.22, 0.0, 1.0)
		return [M.b2(2, 3), M.w2(1.0 - t1 * 0.70, t1 * 0.70)]
	else:
		var t2: float = clampf((y - 1.24) / 0.22, 0.0, 1.0)
		return [M.b2(3, 2), M.w2(0.70 + t2 * 0.30, 0.30 - t2 * 0.30)]


## 发射双面有厚度的垂坠剑裳布片（正面主丝绸 + 襕边 + 背面深色内衬 + 左右侧边封口，100% 消除纸片感！）
static func _add_draped_cloth_panel(
	st: SurfaceTool,
	grid_pts: Array[Array],
	grid_nrms: Array[Array],
	grid_bones: Array[Array],
	grid_weights: Array[Array],
	thickness: float,
	col_main: Color,
	col_hem_trim: Color,
	col_lining: Color,
	trim_v_start: float = 0.84
) -> void:
	var rows_v: int = grid_pts.size() - 1
	if rows_v < 1:
		return
	var cols_u: int = (grid_pts[0] as Array).size() - 1
	var front_v: Array[Array] = []
	var back_v: Array[Array] = []

	for iv: int in range(rows_v + 1):
		var v: float = float(iv) / float(rows_v)
		var c_f: Color = col_hem_trim if v >= trim_v_start else col_main
		var row_f: Array[Dictionary] = []
		var row_b: Array[Dictionary] = []
		for iu: int in range(cols_u + 1):
			var u: float = float(iu) / float(cols_u)
			var p: Vector3 = (grid_pts[iv] as Array)[iu] as Vector3
			var n: Vector3 = ((grid_nrms[iv] as Array)[iu] as Vector3).normalized()
			var b: PackedInt32Array = (grid_bones[iv] as Array)[iu] as PackedInt32Array
			var w: PackedFloat32Array = (grid_weights[iv] as Array)[iu] as PackedFloat32Array
			row_f.append({"p": p + n * (thickness * 0.5), "n": n, "uv": Vector2(u * 1.4, v * 1.6), "c": c_f, "b": b, "w": w})
			row_b.append({"p": p - n * (thickness * 0.5), "n": -n, "uv": Vector2(u * 1.4, v * 1.6), "c": col_lining, "b": b, "w": w})
		front_v.append(row_f)
		back_v.append(row_b)

	for iv: int in range(rows_v):
		var v_mid: float = (float(iv) + 0.5) / float(rows_v)
		var c_row_f: Color = col_hem_trim if v_mid >= trim_v_start else col_main
		for iu: int in range(cols_u):
			var f00: Dictionary = ((front_v[iv] as Array)[iu] as Dictionary).duplicate()
			var f10: Dictionary = ((front_v[iv] as Array)[iu + 1] as Dictionary).duplicate()
			var f01: Dictionary = ((front_v[iv + 1] as Array)[iu] as Dictionary).duplicate()
			var f11: Dictionary = ((front_v[iv + 1] as Array)[iu + 1] as Dictionary).duplicate()
			f00["c"] = c_row_f
			f10["c"] = c_row_f
			f01["c"] = c_row_f
			f11["c"] = c_row_f
			M.emit_skinned_tri(st, f00, f10, f11)
			M.emit_skinned_tri(st, f00, f11, f01)

			var b00: Dictionary = (back_v[iv] as Array)[iu] as Dictionary
			var b10: Dictionary = (back_v[iv] as Array)[iu + 1] as Dictionary
			var b01: Dictionary = (back_v[iv + 1] as Array)[iu] as Dictionary
			var b11: Dictionary = (back_v[iv + 1] as Array)[iu + 1] as Dictionary
			M.emit_skinned_tri(st, b10, b00, b01)
			M.emit_skinned_tri(st, b10, b01, b11)

	# 左右开衩侧锋立体滚边封口
	for iv: int in range(rows_v):
		var fl0: Dictionary = (front_v[iv] as Array)[0] as Dictionary
		var fl1: Dictionary = (front_v[iv + 1] as Array)[0] as Dictionary
		var bl0: Dictionary = (back_v[iv] as Array)[0] as Dictionary
		var bl1: Dictionary = (back_v[iv + 1] as Array)[0] as Dictionary
		M.emit_skinned_tri(st, bl0, fl0, fl1)
		M.emit_skinned_tri(st, bl0, fl1, bl1)

		var fr0: Dictionary = (front_v[iv] as Array)[cols_u] as Dictionary
		var fr1: Dictionary = (front_v[iv + 1] as Array)[cols_u] as Dictionary
		var br0: Dictionary = (back_v[iv] as Array)[cols_u] as Dictionary
		var br1: Dictionary = (back_v[iv + 1] as Array)[cols_u] as Dictionary
		M.emit_skinned_tri(st, fr0, br0, br1)
		M.emit_skinned_tri(st, fr0, br1, fr1)

	# 底摆封口
	for iu: int in range(cols_u):
		var fb0: Dictionary = (front_v[rows_v] as Array)[iu] as Dictionary
		var fb1: Dictionary = (front_v[rows_v] as Array)[iu + 1] as Dictionary
		var bb0: Dictionary = (back_v[rows_v] as Array)[iu] as Dictionary
		var bb1: Dictionary = (back_v[rows_v] as Array)[iu + 1] as Dictionary
		M.emit_skinned_tri(st, fb0, fb1, bb1)
		M.emit_skinned_tri(st, fb0, bb1, bb0)


static func build_into(
	st: SurfaceTool,
	col_robe: Color,
	col_robe_deep: Color,
	col_trim: Color,
	col_white: Color,
	col_leather: Color,
	col_jade: Color,
	col_gilt: Color
) -> void:
	var col_jade_glow: Color = Color(0.44, 0.86, 0.78, M.TAG_GLOW)
	var col_tassel: Color = Color(0.74, 0.21, 0.18, M.TAG_SILK)
	var col_trouser: Color = Color(0.10, 0.15, 0.19, M.TAG_SILK)
	var col_lining: Color = col_robe_deep.darkened(0.28)
	var col_boot_vamp: Color = Color(0.09, 0.12, 0.15, M.TAG_MATTE)
	var col_sole: Color = Color(0.86, 0.85, 0.81, M.TAG_MATTE)

	# ==================== [L3-20] 24x11 束腰修身青云上衣曲面 ====================
	var tr_u: int = 24
	var tr_v: int = 11
	var tr_verts: Array[Dictionary] = []
	for iv: int in range(tr_v + 1):
		var v: float = float(iv) / float(tr_v)
		var y_cur: float = lerpf(0.910, 1.472, v)
		var bw_pair: Array = _torso_bone_weights(y_cur)
		for iu: int in range(tr_u + 1):
			var u: float = float(iu) / float(tr_u)
			var td: Dictionary = _eval_torso(u, v)
			tr_verts.append({
				"p": td["p"] as Vector3,
				"n": td["n"] as Vector3,
				"uv": Vector2(u * 2.0, v * 1.4),
				"c": col_robe,
				"b": bw_pair[0] as PackedInt32Array,
				"w": bw_pair[1] as PackedFloat32Array,
			})
	for iv: int in range(tr_v):
		for iu: int in range(tr_u):
			var i0: int = iv * (tr_u + 1) + iu
			var i1: int = i0 + 1
			var i2: int = i0 + (tr_u + 1)
			var i3: int = i2 + 1
			M.emit_skinned_tri(st, tr_verts[i0], tr_verts[i1], tr_verts[i2])
			M.emit_skinned_tri(st, tr_verts[i1], tr_verts[i3], tr_verts[i2])

	# ==================== [L3-21] 三叠交领右衽 (y字领) + 立体圆管滚边嵌线 ====================
	# 1) 内层雪白中衣交领护领（环绕颈侧向下交叉于咽喉锁骨窝）
	for side_w: float in [-1.0, 1.0]:
		var w_pts: Array[Vector3] = []
		var w_hws: Array[float] = []
		var w_ns: Array[Vector3] = []
		var w_bs: Array[PackedInt32Array] = []
		var w_ws: Array[PackedFloat32Array] = []
		for si: int in range(6):
			var st_f: float = float(si) / 5.0
			var u_ang: float = lerpf(side_w * 0.72, -side_w * 0.08, st_f)
			var v_col: float = lerpf(0.97, 0.73, st_f)
			var td_w: Dictionary = _eval_torso((u_ang / TAU) if u_ang >= 0.0 else (1.0 + u_ang / TAU), v_col)
			var n_w: Vector3 = td_w["n"] as Vector3
			w_pts.append((td_w["p"] as Vector3) + n_w * (0.0032 + (0.0012 if side_w > 0.0 else 0.0)))
			w_hws.append(lerpf(0.013, 0.016, sin(st_f * PI * 0.8)))
			w_ns.append(n_w)
			w_bs.append(M.b1(3))
			w_ws.append(M.w1())
		M.add_ribbon_strip(st, w_pts, w_hws, w_ns, 0.003, col_white, col_white.darkened(0.10), w_bs, w_ws)

	# 2) 右底襟（自视图左肩 -X 斜下至胸中，被主压襟覆盖形成正宗 y 字领短笔）
	var r_lap_pts: Array[Vector3] = []
	var r_lap_hws: Array[float] = []
	var r_lap_ns: Array[Vector3] = []
	var r_lap_bs: Array[PackedInt32Array] = []
	var r_lap_ws: Array[PackedFloat32Array] = []
	for si: int in range(6):
		var st_f: float = float(si) / 5.0
		var u_ang: float = lerpf(-0.68, 0.05, st_f)
		var v_col: float = lerpf(0.95, 0.56, st_f)
		var td_r: Dictionary = _eval_torso((u_ang / TAU) if u_ang >= 0.0 else (1.0 + u_ang / TAU), v_col)
		var p_r: Vector3 = td_r["p"] as Vector3
		var n_r: Vector3 = td_r["n"] as Vector3
		var bw_r: Array = _torso_bone_weights(p_r.y)
		r_lap_pts.append(p_r + n_r * 0.0062)
		r_lap_hws.append(lerpf(0.019, 0.024, st_f))
		r_lap_ns.append(n_r)
		r_lap_bs.append(bw_r[0] as PackedInt32Array)
		r_lap_ws.append(bw_r[1] as PackedFloat32Array)
	M.add_ribbon_strip(st, r_lap_pts, r_lap_hws, r_lap_ns, 0.004, col_trim.darkened(0.05), col_robe_deep, r_lap_bs, r_lap_ws)

	# 3) 左主压襟（自视图右肩 +X 斜跨前胸直抵右胁腰带 -X，构成 y 字领修长主笔！）+ 3mm 立体青金滚边圆管！
	var l_lap_pts: Array[Vector3] = []
	var l_lap_hws: Array[float] = []
	var l_lap_ns: Array[Vector3] = []
	var l_lap_bs: Array[PackedInt32Array] = []
	var l_lap_ws: Array[PackedFloat32Array] = []
	var pipe_pts: Array[Vector3] = []
	var pipe_rads: Array[Vector2] = []
	var pipe_cols: Array[Color] = []
	for si: int in range(9):
		var st_f: float = float(si) / 8.0
		var u_ang: float = lerpf(0.68, -0.78, st_f)
		var v_col: float = lerpf(0.95, 0.22, st_f)
		var td_l: Dictionary = _eval_torso((u_ang / TAU) if u_ang >= 0.0 else (1.0 + u_ang / TAU), v_col)
		var p_l: Vector3 = td_l["p"] as Vector3
		var n_l: Vector3 = td_l["n"] as Vector3
		var bw_l: Array = _torso_bone_weights(p_l.y)
		var hw_l: float = lerpf(0.020, 0.028, sin(st_f * PI * 0.75))
		l_lap_pts.append(p_l + n_l * 0.0102)
		l_lap_hws.append(hw_l)
		l_lap_ns.append(n_l)
		l_lap_bs.append(bw_l[0] as PackedInt32Array)
		l_lap_ws.append(bw_l[1] as PackedFloat32Array)
		# 沿主襟内侧缘铺设 2.2mm 立体错金丝绸嵌线圆管
		var edge_shift: Vector3 = Vector3(-0.72, 0.58, 0.20).normalized() * (hw_l * 0.92)
		pipe_pts.append(p_l + n_l * 0.0124 + edge_shift)
		pipe_rads.append(Vector2(0.0022, 0.0022))
		pipe_cols.append(col_gilt)
	M.add_ribbon_strip(st, l_lap_pts, l_lap_hws, l_lap_ns, 0.0045, col_trim, col_robe_deep, l_lap_bs, l_lap_ws)
	M.add_closed_loft(st, pipe_pts, pipe_rads, 6, pipe_cols, l_lap_bs, l_lap_ws, true, true)

	# ==================== [L3-22] 斜跨负剑皮绶带 + 八棱错金青铜【八卦护心镜】 ====================
	# 贴合前胸与后背的闭环乌革剑匣背带（自左肩 -X 经胸前护心镜斜跨至右腰 +X，再绕后背回扣）
	var strap_front_pts: Array[Vector3] = []
	var strap_front_hws: Array[float] = []
	var strap_front_ns: Array[Vector3] = []
	var strap_front_bs: Array[PackedInt32Array] = []
	var strap_front_ws: Array[PackedFloat32Array] = []
	for si: int in range(8):
		var st_f: float = float(si) / 7.0
		var u_ang: float = lerpf(-1.05, 0.95, st_f)
		var v_st: float = lerpf(0.92, 0.24, st_f)
		var td_s: Dictionary = _eval_torso((u_ang / TAU) if u_ang >= 0.0 else (1.0 + u_ang / TAU), v_st)
		var p_s: Vector3 = td_s["p"] as Vector3
		var n_s: Vector3 = td_s["n"] as Vector3
		var bw_s: Array = _torso_bone_weights(p_s.y)
		strap_front_pts.append(p_s + n_s * 0.0155)
		strap_front_hws.append(0.016)
		strap_front_ns.append(n_s)
		strap_front_bs.append(bw_s[0] as PackedInt32Array)
		strap_front_ws.append(bw_s[1] as PackedFloat32Array)
	M.add_ribbon_strip(st, strap_front_pts, strap_front_hws, strap_front_ns, 0.0045, col_leather, col_leather.darkened(0.20), strap_front_bs, strap_front_ws)

	# 后背斜跨回扣皮带
	var strap_back_pts: Array[Vector3] = []
	var strap_back_hws: Array[float] = []
	var strap_back_ns: Array[Vector3] = []
	var strap_back_bs: Array[PackedInt32Array] = []
	var strap_back_ws: Array[PackedFloat32Array] = []
	for si: int in range(7):
		var st_f: float = float(si) / 6.0
		var u_ang: float = lerpf(PI + 1.05, PI - 0.95, st_f)
		var v_st: float = lerpf(0.92, 0.24, st_f)
		var td_sb: Dictionary = _eval_torso(fposmod(u_ang / TAU, 1.0), v_st)
		var p_sb: Vector3 = td_sb["p"] as Vector3
		var n_sb: Vector3 = td_sb["n"] as Vector3
		var bw_sb: Array = _torso_bone_weights(p_sb.y)
		strap_back_pts.append(p_sb + n_sb * 0.012)
		strap_back_hws.append(0.016)
		strap_back_ns.append(n_sb)
		strap_back_bs.append(bw_sb[0] as PackedInt32Array)
		strap_back_ws.append(bw_sb[1] as PackedFloat32Array)
	M.add_ribbon_strip(st, strap_back_pts, strap_back_hws, strap_back_ns, 0.0045, col_leather, col_leather.darkened(0.20), strap_back_bs, strap_back_ws)

	# 胸前偏左上方八棱错金【八卦护心镜】（乌革衬垫 + 八角倒角青铜外盘 + 青玉内盘 + 灵玉阵眼）
	var hm_td: Dictionary = _eval_torso(fposmod(-0.14 / TAU, 1.0), 0.65)
	var hm_c: Vector3 = (hm_td["p"] as Vector3) + (hm_td["n"] as Vector3) * 0.016
	var hm_n: Vector3 = (hm_td["n"] as Vector3).normalized()
	M.add_closed_loft(
		st,
		[hm_c - hm_n * 0.003, hm_c + hm_n * 0.004, hm_c + hm_n * 0.009, hm_c + hm_n * 0.014],
		[Vector2(0.044, 0.044), Vector2(0.041, 0.041), Vector2(0.029, 0.029), Vector2(0.013, 0.013)],
		8,
		[col_leather, col_gilt, col_jade, col_jade_glow],
		[M.b1(3), M.b1(3), M.b1(3), M.b1(3)],
		[M.w1(), M.w1(), M.w1(), M.w1()],
		false,
		true
	)

	# ==================== [L3-23] 多层【七銙青玉革带】（束腰抱肚 + 乌革主带 + 7枚青玉带銙 + 螭龙玉带扣） ====================
	# 1) 宽幅玄青织锦束腰抱肚底封 (y = 0.948 .. 1.056)
	var sash_pts: Array[Vector3] = [Vector3(0.0, 0.948, 0.0), Vector3(0.0, 1.002, 0.0), Vector3(0.0, 1.056, 0.0)]
	var sash_rads: Array[Vector2] = [Vector2(0.138, 0.106), Vector2(0.129, 0.099), Vector2(0.132, 0.101)]
	M.add_closed_loft(
		st,
		sash_pts,
		sash_rads,
		20,
		[col_trim, col_robe_deep, col_trim],
		[M.b2(1, 2), M.b2(1, 2), M.b2(2, 1)],
		[M.w2(0.7, 0.3), M.w2(0.45, 0.55), M.w2(0.75, 0.25)],
		false,
		false
	)
	# 2) 中央加厚乌革主腰带 + 上下错金金属滚边圈 (y = 0.982 .. 1.024)
	M.add_closed_loft(
		st,
		[Vector3(0.0, 0.980, 0.0), Vector3(0.0, 0.986, 0.0), Vector3(0.0, 1.018, 0.0), Vector3(0.0, 1.024, 0.0)],
		[Vector2(0.135, 0.104), Vector2(0.137, 0.106), Vector2(0.137, 0.106), Vector2(0.135, 0.104)],
		20,
		[col_gilt, col_leather, col_leather.lightened(0.05), col_gilt],
		[M.b2(1, 2), M.b2(1, 2), M.b2(2, 1), M.b2(2, 1)],
		[M.w2(0.55, 0.45), M.w2(0.5, 0.5), M.w2(0.55, 0.45), M.w2(0.6, 0.4)],
		false,
		false
	)
	# 3) 正中双螭咬合错金青玉主带扣 + 环腰 7 枚独立立体倒角青玉带銙（七銙玉板！）
	var belt_bw: PackedInt32Array = M.b2(1, 2)
	var belt_wt: PackedFloat32Array = M.w2(0.5, 0.5)
	M.add_closed_loft(
		st,
		[Vector3(0.0, 1.002, 0.103), Vector3(0.0, 1.002, 0.114), Vector3(0.0, 1.002, 0.120)],
		[Vector2(0.032, 0.024), Vector2(0.025, 0.019), Vector2(0.012, 0.010)],
		8,
		[col_gilt, col_jade, col_jade_glow],
		[belt_bw, belt_bw, belt_bw],
		[belt_wt, belt_wt, belt_wt],
		false,
		true
	)
	var kua_angles: Array[float] = [-0.48, 0.48, -1.08, 1.08, -2.05, 2.05, PI]
	for ka: float in kua_angles:
		var kn: Vector3 = Vector3(sin(ka), 0.0, cos(ka)).normalized()
		var kc: Vector3 = Vector3(sin(ka) * 0.136, 1.002, cos(ka) * 0.105)
		M.add_closed_loft(
			st,
			[kc - kn * 0.002, kc + kn * 0.005, kc + kn * 0.009],
			[Vector2(0.018, 0.018), Vector2(0.015, 0.015), Vector2(0.011, 0.011)],
			6,
			[col_gilt.darkened(0.12), col_jade, col_jade.lightened(0.10)],
			[belt_bw, belt_bw, belt_bw],
			[belt_wt, belt_wt, belt_wt],
			false,
			true
		)

	# ==================== [L3-24] 右胯【镂空双鱼同心结青玉佩 + 七缕分丝朱红流苏】 ====================
	var ped_anchor: Vector3 = Vector3(0.132, 0.980, 0.048)
	var ped_b: PackedInt32Array = M.b2(1, 12)
	var ped_w: PackedFloat32Array = M.w2(0.68, 0.32)
	# 1) 朱红盘长中国结系带 + 错金如意云头坠架
	M.add_closed_loft(
		st,
		[ped_anchor, ped_anchor + Vector3(0.006, -0.036, 0.004), ped_anchor + Vector3(0.008, -0.058, 0.006)],
		[Vector2(0.006, 0.006), Vector2(0.014, 0.008), Vector2(0.022, 0.007)],
		6,
		[col_tassel, col_tassel.lightened(0.06), col_gilt],
		[ped_b, ped_b, ped_b],
		[ped_w, ped_w, ped_w],
		true,
		true
	)
	# 2) 左右两尾弯弧镂空青玉双鱼（围合成中空玉璧，内悬发光翠玉珠！）
	var ring_c: Vector3 = ped_anchor + Vector3(0.010, -0.095, 0.008)
	for fish_s: float in [-1.0, 1.0]:
		var f_pts: Array[Vector3] = []
		var f_rads: Array[Vector2] = []
		var f_cols: Array[Color] = []
		var f_bs: Array[PackedInt32Array] = []
		var f_ws: Array[PackedFloat32Array] = []
		for fi: int in range(6):
			var ft: float = float(fi) / 5.0
			var fang: float = lerpf(0.22, PI - 0.22, ft)
			f_pts.append(ring_c + Vector3(0.004 * fish_s, cos(fang) * 0.030, sin(fang) * fish_s * 0.028))
			f_rads.append(Vector2(0.0055, lerpf(0.0095, 0.0045, ft)))
			f_cols.append(col_jade.lightened(0.08) if fi < 2 else col_jade)
			f_bs.append(ped_b)
			f_ws.append(ped_w)
		M.add_closed_loft(st, f_pts, f_rads, 6, f_cols, f_bs, f_ws, true, true)
	M.add_closed_loft(
		st,
		[ring_c + Vector3(0.0, -0.008, 0.0), ring_c + Vector3(0.0, 0.008, 0.0)],
		[Vector2(0.009, 0.009), Vector2(0.009, 0.009)],
		8,
		[col_jade_glow, col_jade_glow],
		[ped_b, ped_b],
		[ped_w, ped_w],
		true,
		true
	)
	# 3) 错金流苏束管 + 7 缕独立散垂朱红丝穗 (y ≈ 0.84 .. 0.67)
	var tas_top: Vector3 = ring_c + Vector3(0.002, -0.036, 0.0)
	M.add_closed_loft(
		st,
		[tas_top, tas_top + Vector3(0.0, -0.018, 0.0)],
		[Vector2(0.011, 0.011), Vector2(0.014, 0.014)],
		8,
		[col_gilt, col_gilt.darkened(0.12)],
		[ped_b, ped_b],
		[ped_w, ped_w],
		true,
		true
	)
	for ti: int in range(7):
		var ta: float = float(ti) / 7.0 * TAU
		var r_sp: float = 0.014 if ti < 6 else 0.0
		var dx_t: float = cos(ta) * r_sp
		var dz_t: float = sin(ta) * r_sp
		M.add_closed_loft(
			st,
			[
				tas_top + Vector3(dx_t * 0.4, -0.018, dz_t * 0.4),
				tas_top + Vector3(dx_t * 0.9 + 0.004, -0.095, dz_t * 0.9),
				tas_top + Vector3(dx_t * 1.25 + 0.008, -0.175, dz_t * 1.25),
			],
			[Vector2(0.0032, 0.0032), Vector2(0.0028, 0.0028), Vector2(0.0018, 0.0018)],
			5,
			[col_tassel, col_tassel, col_tassel.darkened(0.15)],
			[ped_b, M.b2(12, 1), M.b2(12, 1)],
			[ped_w, M.w2(0.65, 0.35), M.w2(0.75, 0.25)],
			false,
			true
		)

	# ==================== [L3-25] 四片双面【高开衩百褶流云剑裳】（内露武裤与行滕绑腿！） ====================
	# 1) 正前【五褶马面蔽膝正裙门】(12x9 双面厚布片，y = 0.96 -> 0.35m)
	var fp_pts: Array[Array] = []
	var fp_nrms: Array[Array] = []
	var fp_bs: Array[Array] = []
	var fp_ws: Array[Array] = []
	for iv: int in range(10):
		var v: float = float(iv) / 9.0
		var y_p: float = lerpf(0.965, 0.355, v)
		var hw_p: float = lerpf(0.092, 0.136, pow(v, 0.85))
		var z_base: float = lerpf(0.106, 0.156, pow(v, 0.92))
		var row_p: Array[Vector3] = []
		var row_n: Array[Vector3] = []
		var row_b: Array[PackedInt32Array] = []
		var row_w: Array[PackedFloat32Array] = []
		for iu: int in range(13):
			var u: float = float(iu) / 12.0
			var xn: float = (u - 0.5) * 2.0
			var box_pleat: float = 0.0085 * cos(xn * PI * 5.0) * sin(v * PI * 0.85)
			var arch_z: float = (1.0 - xn * xn * 0.35) * 0.012
			var px_f: float = xn * hw_p
			var pz_f: float = z_base + arch_z + box_pleat
			row_p.append(Vector3(px_f, y_p - (1.0 - xn * xn) * 0.014 * v, pz_f))
			row_n.append(Vector3(xn * 0.25 + sin(xn * PI * 5.0) * 0.22, 0.14, 1.0).normalized())
			var leg_w: float = v * 0.62
			var lb: float = clampf(0.5 - xn * 0.5, 0.0, 1.0)
			row_b.append(M.b3(1, 10, 12))
			row_w.append(M.w3(1.0 - leg_w, leg_w * lb, leg_w * (1.0 - lb)))
		fp_pts.append(row_p)
		fp_nrms.append(row_n)
		fp_bs.append(row_b)
		fp_ws.append(row_w)
	_add_draped_cloth_panel(st, fp_pts, fp_nrms, fp_bs, fp_ws, 0.005, col_robe_deep.lightened(0.04), col_trim, col_lining, 0.88)

	# 2) 后方【双开燕尾垂褶后剑裳】（左右分片中开高衩，每片 9x9 双面曲面，y = 0.96 -> 0.28m）
	for bk_s: float in [-1.0, 1.0]:
		var bp_pts: Array[Array] = []
		var bp_nrms: Array[Array] = []
		var bp_bs: Array[Array] = []
		var bp_ws: Array[Array] = []
		var leg_bone: int = 10 if bk_s < 0.0 else 12
		for iv: int in range(10):
			var v: float = float(iv) / 9.0
			var y_b: float = lerpf(0.965, 0.285, v)
			var slit_gap: float = lerpf(0.006, 0.028, pow(v, 1.2))
			var outer_x: float = lerpf(0.118, 0.225, pow(v, 0.88))
			var z_b_base: float = lerpf(-0.104, -0.178, pow(v, 0.90))
			var row_p: Array[Vector3] = []
			var row_n: Array[Vector3] = []
			var row_b: Array[PackedInt32Array] = []
			var row_w: Array[PackedFloat32Array] = []
			for iu: int in range(10):
				var u: float = float(iu) / 9.0
				var cur_u: float = u if bk_s > 0.0 else (1.0 - u)
				var x_abs: float = lerpf(slit_gap, outer_x, cur_u)
				var wave_fold: float = 0.013 * sin(cur_u * PI * 3.5) * pow(v, 0.75)
				var wrap_z: float = z_b_base + cur_u * cur_u * 0.075 - wave_fold
				row_p.append(Vector3(bk_s * x_abs, y_b - sin(cur_u * PI) * 0.018 * v, wrap_z))
				row_n.append(Vector3(bk_s * cur_u * 0.55, 0.16, -1.0).normalized())
				var lw_b: float = v * 0.58
				row_b.append(M.b2(1, leg_bone))
				row_w.append(M.w2(1.0 - lw_b, lw_b))
			bp_pts.append(row_p)
			bp_nrms.append(row_n)
			bp_bs.append(row_b)
			bp_ws.append(row_w)
		_add_draped_cloth_panel(st, bp_pts, bp_nrms, bp_bs, bp_ws, 0.005, col_robe_deep, col_trim, col_lining, 0.88)

	# 3) 左右腰胯【流云护胯侧摆】（覆盖髋侧过渡，留出高开衩展现修长武裤与行滕绑腿！）
	for hip_s: float in [-1.0, 1.0]:
		var hp_pts: Array[Array] = []
		var hp_nrms: Array[Array] = []
		var hp_bs: Array[Array] = []
		var hp_ws: Array[Array] = []
		var h_bone: int = 10 if hip_s < 0.0 else 12
		for iv: int in range(7):
			var v: float = float(iv) / 6.0
			var y_h: float = lerpf(0.962, 0.585, v)
			var rx_h: float = lerpf(0.138, 0.186, pow(v, 0.8))
			var hz_w: float = lerpf(0.088, 0.062, v * v)
			var row_p: Array[Vector3] = []
			var row_n: Array[Vector3] = []
			var row_b: Array[PackedInt32Array] = []
			var row_w: Array[PackedFloat32Array] = []
			for iu: int in range(7):
				var u: float = float(iu) / 6.0
				var zn: float = (u - 0.5) * 2.0
				if hip_s < 0.0:
					zn = -zn
				var arch_x: float = rx_h + (1.0 - zn * zn) * 0.012
				row_p.append(Vector3(hip_s * arch_x, y_h - (1.0 - zn * zn) * 0.022 * v, zn * hz_w))
				row_n.append(Vector3(hip_s, 0.18, zn * 0.35).normalized())
				row_b.append(M.b2(1, h_bone))
				row_w.append(M.w2(1.0 - v * 0.65, v * 0.65))
			hp_pts.append(row_p)
			hp_nrms.append(row_n)
			hp_bs.append(row_b)
			hp_ws.append(row_w)
		_add_draped_cloth_panel(st, hp_pts, hp_nrms, hp_bs, hp_ws, 0.0045, col_robe, col_trim, col_lining, 0.80)

	# ==================== [L3-26/27/28] 玄青束口武裤 + 螺旋十字行滕绑腿 + 千层白底如意云头剑靴 ====================
	for leg_i: int in range(2):
		var lsgn: float = -1.0 if leg_i == 0 else 1.0
		var lx: float = lsgn * 0.100
		var b_th: int = 10 if leg_i == 0 else 12
		var b_sh: int = 11 if leg_i == 0 else 13
		var bs_arr: PackedInt32Array = M.b1(b_sh)
		var wu_arr: PackedFloat32Array = M.w1()

		# [L3-26] 修身玄青束口武裤（y = 0.245 .. 0.900m，膝部 3 道自然束褶 + 大腿宽松武术裤管）
		M.add_closed_loft(
			st,
			[
				Vector3(lx, 0.245, 0.002),
				Vector3(lx, 0.385, 0.006),
				Vector3(lx, 0.445, 0.012),
				Vector3(lx, 0.505, 0.008),
				Vector3(lx, 0.680, 0.006),
				Vector3(lx * 0.92, 0.895, 0.0),
			],
			[
				Vector2(0.046, 0.050),
				Vector2(0.068, 0.072),
				Vector2(0.062, 0.068),
				Vector2(0.076, 0.082),
				Vector2(0.086, 0.092),
				Vector2(0.088, 0.094),
			],
			14,
			[
				col_trouser.darkened(0.12),
				col_trouser,
				col_trouser.darkened(0.08),
				col_trouser.lightened(0.03),
				col_trouser,
				col_trouser.darkened(0.06),
			],
			[
				bs_arr,
				M.b2(b_sh, b_th),
				M.b2(b_sh, b_th),
				M.b2(b_th, b_sh),
				M.b1(b_th),
				M.b2(b_th, 1),
			],
			[
				wu_arr,
				M.w2(0.75, 0.25),
				M.w2(0.50, 0.50),
				M.w2(0.70, 0.30),
				wu_arr,
				M.w2(0.75, 0.25),
			],
			false,
			true
		)

		# [L3-27] 小腿护胫底套 + 6 道立体螺旋十字交错【行滕绑腿带】(y = 0.165 .. 0.395m)
		M.add_closed_loft(
			st,
			[Vector3(lx, 0.155, 0.004), Vector3(lx, 0.280, 0.002), Vector3(lx, 0.398, 0.004)],
			[Vector2(0.047, 0.051), Vector2(0.051, 0.055), Vector2(0.050, 0.054)],
			14,
			[col_robe_deep.darkened(0.18), col_robe_deep.darkened(0.10), col_robe_deep.darkened(0.14)],
			[bs_arr, bs_arr, bs_arr],
			[wu_arr, wu_arr, wu_arr],
			false,
			false
		)
		for dir_h: float in [-1.0, 1.0]:
			for hi: int in range(3):
				var y_h0: float = 0.175 + float(hi) * 0.068
				var h_pts: Array[Vector3] = []
				var h_ws: Array[float] = []
				var h_ns: Array[Vector3] = []
				var h_bs: Array[PackedInt32Array] = []
				var h_wts: Array[PackedFloat32Array] = []
				for hs: int in range(7):
					var ht: float = float(hs) / 6.0
					var hang: float = ht * PI * 1.45 * dir_h + float(hi) * 1.05
					var hy: float = y_h0 + ht * 0.062
					var hr_x: float = 0.0525 + (0.0015 if dir_h > 0.0 else 0.0)
					var hr_z: float = 0.0565 + (0.0015 if dir_h > 0.0 else 0.0)
					var n_h: Vector3 = Vector3(sin(hang), 0.0, cos(hang)).normalized()
					h_pts.append(Vector3(lx + sin(hang) * hr_x, hy, 0.003 + cos(hang) * hr_z))
					h_ws.append(0.0085)
					h_ns.append(n_h)
					h_bs.append(bs_arr)
					h_wts.append(wu_arr)
				M.add_ribbon_strip(st, h_pts, h_ws, h_ns, 0.003, col_trim, col_robe_deep, h_bs, h_wts)

		# [L3-28] 宋明【千层白底如意云头剑靴】（Y = 0.000 严格接地！）
		# 1) 微翘舟形千层白毡鞋底 + 青白压边沿条 (y = 0.000 .. 0.026m)
		M.add_closed_loft(
			st,
			[
				Vector3(lx, 0.000, 0.032),
				Vector3(lx, 0.019, 0.035),
				Vector3(lx, 0.025, 0.036),
			],
			[
				Vector2(0.052, 0.114),
				Vector2(0.055, 0.118),
				Vector2(0.053, 0.115),
			],
			16,
			[col_sole.darkened(0.10), col_sole, col_trim],
			[bs_arr, bs_arr, bs_arr],
			[wu_arr, wu_arr, wu_arr],
			false,
			true
		)
		# 2) 解剖足弓玄缎靴面 + 脚踝束扣 + 如意曲口靴筒 (y = 0.024 .. 0.185m)
		M.add_closed_loft(
			st,
			[
				Vector3(lx, 0.024, 0.034),
				Vector3(lx, 0.058, 0.024),
				Vector3(lx, 0.105, 0.006),
				Vector3(lx, 0.172, 0.004),
			],
			[
				Vector2(0.051, 0.108),
				Vector2(0.048, 0.084),
				Vector2(0.046, 0.055),
				Vector2(0.049, 0.053),
			],
			16,
			[col_boot_vamp, col_boot_vamp.lightened(0.05), col_boot_vamp, col_trim],
			[bs_arr, bs_arr, bs_arr, bs_arr],
			[wu_arr, wu_arr, wu_arr, wu_arr],
			false,
			false
		)
		# 3) 靴背正中立体起脊嵌线（皂靴中梁线）+ 脚踝错金束环
		M.add_closed_loft(
			st,
			[
				Vector3(lx, 0.168, 0.056),
				Vector3(lx, 0.095, 0.062),
				Vector3(lx, 0.052, 0.112),
				Vector3(lx, 0.032, 0.146),
			],
			[Vector2(0.003, 0.003), Vector2(0.003, 0.003), Vector2(0.0035, 0.0035), Vector2(0.003, 0.003)],
			6,
			[col_trim, col_trim, col_trim, col_gilt],
			[bs_arr, bs_arr, bs_arr, bs_arr],
			[wu_arr, wu_arr, wu_arr, wu_arr],
			true,
			true
		)
		# 4) 靴尖三卷立体上翘【如意云头】雕花护尖！
		M.add_ribbon_strip(
			st,
			[
				Vector3(lx, 0.018, 0.144),
				Vector3(lx, 0.046, 0.158),
				Vector3(lx, 0.068, 0.146),
			],
			[0.026, 0.022, 0.008],
			[Vector3(0.0, 0.25, 0.96), Vector3(0.0, 0.55, 0.84), Vector3(0.0, 0.85, 0.52)],
			0.006,
			col_trim,
			col_gilt,
			[bs_arr, bs_arr, bs_arr],
			[wu_arr, wu_arr, wu_arr]
		)
		for curl_s: float in [-1.0, 1.0]:
			M.add_closed_loft(
				st,
				[
					Vector3(lx + curl_s * 0.016, 0.028, 0.146),
					Vector3(lx + curl_s * 0.026, 0.044, 0.140),
					Vector3(lx + curl_s * 0.020, 0.052, 0.132),
				],
				[Vector2(0.004, 0.004), Vector2(0.0045, 0.0045), Vector2(0.003, 0.003)],
				6,
				[col_gilt, col_jade, col_jade],
				[bs_arr, bs_arr, bs_arr],
				[wu_arr, wu_arr, wu_arr],
				true,
				true
			)
