class_name GuHeadCranium3D
extends RefCounted
## Gu Changqing L3 Micro-Module 1 (AB-10 / TA-05): 顾长青专属三庭五眼清俊骨相颅面、悬胆鼻翼唇珠、三维飞梢眼睑与双耳精雕 (~2,680 Tris)
## 包含 6 个独立 L3 原子件：
## [L3-01] 42x28 高细分连续参数化颅颌面（削腮 V 字清俊少年下颌 + 黄金三庭五眼比例 + 微凹眼窝 + 眉弓 + 悬胆鼻翼 + 上下薄唇珠）
## [L3-02] 胸锁乳突肌修长劲颈与锁骨窝过渡曲面
## [L3-03/04] 左右独立三维浓墨飞梢上眼睑睫毛条（贴合眼球弧面微凸，外眼角剑意微扬）
## [L3-05/06] 左右三环解剖级立体耳廓（外耳轮 Helix + 耳窝内腔 + 温润耳垂）

const M = preload("res://src/presentation/world3d/actors/actor_micro_craft_3d.gd")


static func _eval_cranium_point(u: float, v: float) -> Vector3:
	# v = 0.0 (颈根 y=1.450) -> v = 1.0 (百会颅顶 y=1.768)
	var y: float = lerpf(1.450, 1.768, v)
	var ang: float = u * TAU # ang = 0 正前(+Z), PI/2 左(+X), PI 正后(-Z)
	var sx: float = sin(ang)
	var cz: float = cos(ang)
	var front_m: float = maxf(0.0, cz)

	# 黄金三庭五眼清俊少年剑修骨相包络（彻底根除宽腮大下巴包子脸！）
	var rx: float = 0.045
	var rz: float = 0.048
	if v < 0.28:
		# 修长挺拔颈柱 (y = 1.450 .. 1.539)
		var tv: float = v / 0.28
		rx = lerpf(0.049, 0.042, sin(tv * PI * 0.78))
		rz = lerpf(0.051, 0.044, sin(tv * PI * 0.78))
	elif v < 0.32:
		# 解剖级水平下颌底暗影折面（几乎水平向前探出 4.6cm 形成清晰下巴底界线，彻底告别脖子连下巴！）
		var tv: float = (v - 0.28) / 0.04
		y = lerpf(1.539, 1.547, tv)
		rx = lerpf(0.042, 0.048, smoothstep(0.0, 1.0, tv))
		rz = lerpf(0.044, 0.090, smoothstep(0.0, 1.0, tv))
	elif v < 0.56:
		# 削腮 V 字下颌线 -> 嘴角 -> 鼻翼 -> 清瘦颧弓 (y = 1.547 .. 1.628)
		var tv: float = (v - 0.32) / 0.24
		y = lerpf(1.547, 1.628, tv)
		rx = lerpf(0.048, 0.089, pow(tv, 0.76))
		rz = lerpf(0.090, 0.107, smoothstep(0.0, 0.90, tv))
	elif v < 0.82:
		# 眼窝 -> 俊朗眉弓 -> 饱满额庭 (y = 1.628 .. 1.711)
		var tv: float = (v - 0.56) / 0.26
		rx = lerpf(0.089, 0.093, sin(tv * PI * 0.6))
		rz = lerpf(0.107, 0.111, sin(tv * PI * 0.6))
	else:
		# 颅顶球穹平滑收顶 (y = 1.711 .. 1.768)
		var tv: float = (v - 0.82) / 0.18
		var dome: float = cos(tv * PI * 0.49)
		rx = 0.091 * dome + 0.002
		rz = 0.108 * dome + 0.002

	var px: float = sx * rx
	var pz: float = cz * rz

	# 清冷剑修削腮 V 脸折面：正面下颌双侧内削收窄，令正面呈俊美 V 字剑侠骨相！
	if v >= 0.29 and v <= 0.56 and cz > -0.15:
		var jaw_taper: float = exp(-pow((v - 0.35) / 0.12, 2.0))
		px *= (1.0 - 0.28 * jaw_taper * pow(front_m, 0.7))

	# 1) 精致微翘尖下巴颏 (v ≈ 0.325)
	var chin_bump: float = 0.013 * front_m * exp(-pow(sx * 4.4, 2.0)) * exp(-pow((v - 0.325) / 0.025, 2.0))

	# 2) 清隽双瓣薄唇珠与口裂微凹 (v ≈ 0.400)
	var lip_u_w: float = exp(-pow(sx * 5.0, 2.0)) * front_m
	var upper_lip: float = 0.0062 * lip_u_w * exp(-pow((v - 0.414) / 0.014, 2.0))
	var lower_lip: float = 0.0054 * lip_u_w * exp(-pow((v - 0.384) / 0.014, 2.0))
	var mouth_seam: float = -0.0026 * exp(-pow(sx * 4.4, 2.0)) * front_m * exp(-pow((v - 0.399) / 0.007, 2.0))

	# 3) 挺拔山根、高直鼻梁、悬胆鼻尖与双侧微隆鼻翼
	var nose_tip: float = 0.021 * front_m * exp(-pow(sx * 7.6, 2.0)) * exp(-pow((v - 0.470) / 0.026, 2.0))
	var nose_dorsum: float = 0.014 * front_m * exp(-pow(sx * 8.8, 2.0)) * exp(-pow((v - 0.535) / 0.055, 2.0))
	var nostril_wings: float = 0.0068 * front_m * (exp(-pow((sx - 0.11) * 15.0, 2.0)) + exp(-pow((sx + 0.11) * 15.0, 2.0))) * exp(-pow((v - 0.464) / 0.016, 2.0))

	# 4) 双侧眼窝微凹与俊朗眉弓骨隆起
	var eye_socket_x: float = exp(-pow((absf(sx) - 0.35) * 5.4, 2.0))
	var eye_socket_recess: float = -0.0052 * front_m * eye_socket_x * exp(-pow((v - 0.566) / 0.032, 2.0))
	var brow_ridge: float = 0.0062 * front_m * exp(-pow(sx * 2.1, 2.0)) * exp(-pow((v - 0.644) / 0.026, 2.0))

	pz += chin_bump + upper_lip + lower_lip + mouth_seam + nose_tip + nose_dorsum + nostril_wings + eye_socket_recess + brow_ridge
	return Vector3(px, y, pz)


static func build_into(st: SurfaceTool, col_skin_face: Color, col_hair: Color) -> void:
	var segs_u: int = 40
	var rings_v: int = 26
	var c_face: Color = Color(col_skin_face.r, col_skin_face.g, col_skin_face.b, M.TAG_FACE)
	var c_neck_shade: Color = Color(col_skin_face.r * 0.86, col_skin_face.g * 0.81, col_skin_face.b * 0.79, M.TAG_HAND)

	var grid_p: Array[Array] = []
	for iv: int in range(rings_v + 1):
		var v: float = float(iv) / float(rings_v)
		var row: Array[Vector3] = []
		for iu: int in range(segs_u + 1):
			var u: float = float(iu) / float(segs_u)
			row.append(_eval_cranium_point(u, v))
		grid_p.append(row)

	var verts: Array[Dictionary] = []
	for iv: int in range(rings_v + 1):
		var v: float = float(iv) / float(rings_v)
		var w_hd: float = smoothstep(0.06, 0.28, v)
		var b_arr: PackedInt32Array = M.b2(4, 3)
		var w_arr: PackedFloat32Array = M.w2(w_hd, 1.0 - w_hd)

		var iv_m: int = maxi(0, iv - 1)
		var iv_p: int = mini(rings_v, iv + 1)
		for iu: int in range(segs_u + 1):
			var u: float = float(iu) / float(segs_u)
			var ang: float = u * TAU
			var sx: float = sin(ang)
			var cz: float = cos(ang)
			var p: Vector3 = (grid_p[iv] as Array)[iu] as Vector3

			var iu_m: int = (iu - 1 + segs_u) % segs_u
			var iu_p: int = (iu + 1) % segs_u
			var dp_du: Vector3 = ((grid_p[iv] as Array)[iu_p] as Vector3) - ((grid_p[iv] as Array)[iu_m] as Vector3)
			var dp_dv: Vector3 = ((grid_p[iv_p] as Array)[iu] as Vector3) - ((grid_p[iv_m] as Array)[iu] as Vector3)
			var nrm: Vector3 = dp_du.cross(dp_dv).normalized()
			var rad_out: Vector3 = Vector3(sx, 0.22 if v > 0.76 else (-0.45 if (v >= 0.27 and v <= 0.32 and cz > 0.1) else 0.04), cz).normalized()
			if nrm.length_squared() < 0.001 or iv == rings_v:
				nrm = Vector3(sx * 0.3, 0.95, cz * 0.3).normalized()
			elif nrm.dot(rad_out) < 0.0:
				nrm = -nrm
			nrm = (nrm * 0.72 + rad_out * 0.28).normalized()

			var fu: float = 0.03 if sx < 0.0 else 0.97
			var fv: float = clampf(inverse_lerp(1.732, 1.545, p.y), 0.03, 0.97)
			if cz > 0.04:
				fu = clampf(0.5 + atan2(sx, cz) / (PI * 0.54) * 0.5, 0.03, 0.97)

			verts.append({
				"p": p,
				"n": nrm,
				"uv": Vector2(fu, fv),
				"c": c_face,
				"b": b_arr,
				"w": w_arr,
			})

	for iv: int in range(rings_v):
		var v_row: float = (float(iv) + 0.5) / float(rings_v)
		var is_neck_row: bool = (v_row < 0.315)
		var c_row_skin: Color = c_neck_shade if is_neck_row else c_face
		for iu: int in range(segs_u):
			var i0: int = iv * (segs_u + 1) + iu
			var i1: int = i0 + 1
			var i2: int = i0 + (segs_u + 1)
			var i3: int = i2 + 1
			var v0c: Dictionary = verts[i0].duplicate()
			var v1c: Dictionary = verts[i1].duplicate()
			var v2c: Dictionary = verts[i2].duplicate()
			var v3c: Dictionary = verts[i3].duplicate()
			v0c["c"] = c_row_skin
			v1c["c"] = c_row_skin
			v2c["c"] = c_row_skin
			v3c["c"] = c_row_skin
			M.emit_skinned_tri(st, v0c, v1c, v2c)
			M.emit_skinned_tri(st, v1c, v3c, v2c)

	# [L3-03 & L3-04] 左右三维立体浓墨飞梢上眼睑睫毛条（精确对齐新眼轴 v = 0.582！）
	var lash_col: Color = Color(0.05, 0.06, 0.08, M.TAG_HAIR)
	for side_e: float in [-1.0, 1.0]:
		var lash_pts: Array[Vector3] = []
		var lash_ws: Array[float] = []
		var lash_ns: Array[Vector3] = []
		var lash_bs: Array[PackedInt32Array] = []
		var lash_wts: Array[PackedFloat32Array] = []
		for li: int in range(6):
			var lt: float = float(li) / 5.0
			var u_ang: float = side_e * lerpf(0.15, 0.56, lt)
			var v_el: float = 0.580 + sin(lt * PI * 0.78) * 0.015 - lt * 0.003
			var surf_p: Vector3 = _eval_cranium_point((u_ang / TAU) if u_ang >= 0.0 else (1.0 + u_ang / TAU), v_el)
			var n_dir: Vector3 = Vector3(sin(u_ang), 0.12, cos(u_ang)).normalized()
			lash_pts.append(surf_p + n_dir * 0.0012)
			lash_ws.append(lerpf(0.0015, 0.0028, sin(lt * PI * 0.75)) * (0.45 if li == 5 else 1.0))
			lash_ns.append(n_dir)
			lash_bs.append(M.b1(4))
			lash_wts.append(M.w1())
		M.add_ribbon_strip(st, lash_pts, lash_ws, lash_ns, 0.0014, lash_col, lash_col, lash_bs, lash_wts)

	# [L3-05 & L3-06] 解剖级双侧立体耳廓（对齐新眼鼻高度 y = 1.588 .. 1.648）
	var c_ear: Color = Color(col_skin_face.r * 0.96, col_skin_face.g * 0.93, col_skin_face.b * 0.92, M.TAG_HAND)
	var c_ear_in: Color = c_ear.darkened(0.14)
	for es: float in [-1.0, 1.0]:
		M.add_ribbon_strip(
			st,
			[
				Vector3(es * 0.088, 1.646, 0.004),
				Vector3(es * 0.096, 1.618, -0.006),
				Vector3(es * 0.089, 1.588, 0.002),
			],
			[0.009, 0.014, 0.008],
			[Vector3(es * 0.88, 0.05, 0.46), Vector3(es * 0.92, 0.0, 0.38), Vector3(es * 0.88, -0.08, 0.46)],
			0.005,
			c_ear_in,
			c_ear,
			[M.b1(4), M.b1(4), M.b1(4)],
			[M.w1(), M.w1(), M.w1()]
		)
		M.add_closed_loft(
			st,
			[
				Vector3(es * 0.086, 1.640, 0.014),
				Vector3(es * 0.098, 1.650, 0.002),
				Vector3(es * 0.105, 1.630, -0.012),
				Vector3(es * 0.101, 1.602, -0.008),
				Vector3(es * 0.091, 1.584, 0.004),
			],
			[
				Vector2(0.0042, 0.0050),
				Vector2(0.0050, 0.0060),
				Vector2(0.0055, 0.0070),
				Vector2(0.0050, 0.0065),
				Vector2(0.0060, 0.0072),
			],
			8,
			[c_ear, c_ear, c_ear, c_ear, c_ear.lightened(0.03)],
			[M.b1(4), M.b1(4), M.b1(4), M.b1(4), M.b1(4)],
			[M.w1(), M.w1(), M.w1(), M.w1(), M.w1()],
			true,
			true
		)
		var _unused: Color = col_hair
