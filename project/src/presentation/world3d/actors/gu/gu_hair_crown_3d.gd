class_name GuHairCrown3D
extends RefCounted
## Gu Changqing L3 Micro-Module 2 (AB-10 / TA-05): 顾长青专属月牙棱面分束青丝与十二瓣镂空青玉莲冠 (~3,400 Tris)
## 包含 8 个独立 L3 原子件：
## [L3-07] 放射发丝浮雕棱线后颅发壳（带发旋立体发流沟壑）
## [L3-08] 7 缕月牙拱弧截面（Crescent-Blade）潇湘右偏斜分碎发刘海（主副层次交错，尖端收锋如剑）
## [L3-09] 左右各 2 缕双层修颜龙须长鬓缕（S形贴颊垂落锁骨）
## [L3-10] 饱满盘束发髻（Topknot）
## [L3-11] 9 股分层凌风高束剑修长马尾（自冠后错金束环冲起，分三层长短参差垂落背心）
## [L3-12] 十二瓣立体仰莲青玉道冠（错金底座 + 12 枚独立雕琢外翻莲瓣 + 冠心发光青玉胆）
## [L3-13] 如意云头碧玉横簪（簪杆 + 盘云雕花簪首 + 簪尖）
## [L3-14] 双飘流云青白束冠丝绦（S形随风微扬飘带）

const M = preload("res://src/presentation/world3d/actors/actor_micro_craft_3d.gd")


## 发射真实手办级【月牙拱弧截面（Crescent Lenticular Section）】立体发束（外弧饱满起脊、内弧贴头、双侧锋利收边、发梢尖锐如毫！）
static func add_crescent_hair_strand(
	st: SurfaceTool,
	ctrl_pts: Array[Vector3],
	outward_dirs: Array[Vector3],
	max_half_w: float,
	arch_depth: float,
	subdiv_steps: int,
	col_outer: Color,
	col_inner: Color,
	bones_ctrl: Array[PackedInt32Array],
	weights_ctrl: Array[PackedFloat32Array]
) -> void:
	var n_ctrl: int = ctrl_pts.size()
	if n_ctrl < 2:
		return
	var prof_segs: int = 8 # 环绕月牙截面 8 段：4 段饱满外拱脊 + 4 段微凹内贴弧
	var rings: Array[Array] = []

	for step_i: int in range(subdiv_steps + 1):
		var t: float = float(step_i) / float(subdiv_steps)
		# Catmull-Rom 平滑样条插值，令发束呈丝滑 S 形自然垂坠，绝无折线感！
		var f_idx: float = t * float(n_ctrl - 1)
		var idx0: int = clampi(int(floor(f_idx)), 0, n_ctrl - 2)
		var lt: float = f_idx - float(idx0)
		var p_m1: Vector3 = ctrl_pts[maxi(0, idx0 - 1)]
		var p_0: Vector3 = ctrl_pts[idx0]
		var p_1: Vector3 = ctrl_pts[idx0 + 1]
		var p_2: Vector3 = ctrl_pts[mini(n_ctrl - 1, idx0 + 2)]
		var lt2: float = lt * lt
		var lt3: float = lt2 * lt
		var center: Vector3 = 0.5 * (
			(2.0 * p_0) +
			(-p_m1 + p_1) * lt +
			(2.0 * p_m1 - 5.0 * p_0 + 4.0 * p_1 - p_2) * lt2 +
			(-p_m1 + 3.0 * p_0 - 3.0 * p_1 + p_2) * lt3
		)
		var tang: Vector3 = (p_1 - p_0).normalized()
		if step_i > 0 and step_i < subdiv_steps:
			tang = (p_2 - p_m1).normalized()
		if tang.length_squared() < 0.0001:
			tang = Vector3.DOWN

		var out_hint: Vector3 = outward_dirs[idx0].lerp(outward_dirs[idx0 + 1], lt).normalized()
		var side_v: Vector3 = tang.cross(out_hint)
		if side_v.length_squared() < 0.0001:
			side_v = Vector3.RIGHT
		side_v = side_v.normalized()
		var out_v: Vector3 = side_v.cross(tang).normalized()
		if out_v.dot(out_hint) < 0.0:
			out_v = -out_v
			side_v = -side_v

		# 发根微收 -> 中段饱满 -> 发梢锐利收锋
		var width_env: float = sin(pow(t, 0.65) * PI) * (1.0 - 0.15 * t)
		if t < 0.12:
			width_env = lerpf(0.55, width_env, t / 0.12)
		if step_i == subdiv_steps:
			width_env = 0.015
		var hw: float = max_half_w * maxf(0.015, width_env)
		var hd: float = arch_depth * maxf(0.02, width_env)

		var b_cur: PackedInt32Array = bones_ctrl[idx0] if lt < 0.5 else bones_ctrl[idx0 + 1]
		var w_cur: PackedFloat32Array = weights_ctrl[idx0] if lt < 0.5 else weights_ctrl[idx0 + 1]

		var ring_v: Array[Dictionary] = []
		for ps: int in range(prof_segs + 1):
			var u_p: float = float(ps) / float(prof_segs)
			var ang: float = u_p * TAU
			var sx_l: float = cos(ang) # -1 .. +1 左右刀锋
			var sy_l: float = sin(ang) # >0 外拱脊, <0 内凹面
			var local_y: float = (sy_l * hd) if sy_l >= 0.0 else (sy_l * hd * 0.28)
			# 中央发脊微棱凸起
			if sy_l > 0.0:
				local_y += hd * 0.28 * pow(sy_l, 3.0)
			var pos_v: Vector3 = center + side_v * (sx_l * hw) + out_v * local_y
			var nrm_v: Vector3 = (side_v * (sx_l * 0.55) + out_v * (1.0 if sy_l >= 0.0 else -0.85)).normalized()
			ring_v.append({
				"p": pos_v,
				"n": nrm_v,
				"uv": Vector2(u_p, t),
				"c": col_outer if sy_l >= -0.05 else col_inner,
				"b": b_cur,
				"w": w_cur,
			})
		rings.append(ring_v)

	for r: int in range(subdiv_steps):
		var r0: Array = rings[r]
		var r1: Array = rings[r + 1]
		for ps: int in range(prof_segs):
			M.emit_skinned_tri(st, r0[ps] as Dictionary, r0[ps + 1] as Dictionary, r1[ps + 1] as Dictionary)
			M.emit_skinned_tri(st, r0[ps] as Dictionary, r1[ps + 1] as Dictionary, r1[ps] as Dictionary)


static func build_into(st: SurfaceTool, col_hair_raw: Color, col_trim_raw: Color) -> void:
	var c_hair: Color = Color(col_hair_raw.r, col_hair_raw.g, col_hair_raw.b, M.TAG_HAIR)
	var c_hair_in: Color = c_hair.darkened(0.18)
	var c_hair_hi: Color = c_hair.lightened(0.05)
	var c_jade: Color = Color(0.38, 0.70, 0.65, M.TAG_METAL)
	var c_jade_glow: Color = Color(0.44, 0.86, 0.78, M.TAG_GLOW)
	var c_gilt: Color = Color(0.76, 0.61, 0.30, M.TAG_METAL)
	var c_ribbon: Color = Color(col_trim_raw.r, col_trim_raw.g, col_trim_raw.b, M.TAG_SILK)
	var b4: PackedInt32Array = M.b1(4)
	var wu: PackedFloat32Array = M.w1()

	# [L3-07] 带 18 道放射发流沟壑的饱满后颅发壳 (~680 Tris)
	var cap_ys: Array[float] = [1.532, 1.575, 1.625, 1.675, 1.720, 1.756, 1.784, 1.800]
	var cap_rads: Array[Vector2] = [
		Vector2(0.082, 0.092),
		Vector2(0.098, 0.110),
		Vector2(0.109, 0.121),
		Vector2(0.113, 0.125),
		Vector2(0.111, 0.123),
		Vector2(0.094, 0.104),
		Vector2(0.058, 0.064),
		Vector2(0.008, 0.008),
	]
	var cap_segs: int = 36
	var cap_verts: Array[Dictionary] = []
	for r: int in range(cap_ys.size()):
		var cy_h: float = cap_ys[r]
		var crad: Vector2 = cap_rads[r]
		var v_cap: float = float(r) / float(cap_ys.size() - 1)
		var arc_half: float = PI if r >= 5 else lerpf(PI * 0.58, PI * 0.76, float(r) / 4.0)
		for s: int in range(cap_segs + 1):
			var u_c: float = float(s) / float(cap_segs)
			var ang_b: float = PI + lerpf(-arc_half, arc_half, u_c)
			var sx_c: float = sin(ang_b)
			var cz_c: float = cos(ang_b)
			# 18 道发丝棱沟微起伏，令后脑黑发层次立体清晰！
			var groove: float = 0.0028 * cos(ang_b * 18.0) * sin(v_cap * PI)
			var peak_dip: float = -0.013 * exp(-pow(sx_c * 3.8, 2.0)) * maxf(0.0, cz_c) if r == 5 else 0.0
			cap_verts.append({
				"p": Vector3(sx_c * (crad.x + groove), cy_h + peak_dip, cz_c * (crad.y + groove)),
				"n": Vector3(sx_c + cos(ang_b) * sin(ang_b * 18.0) * 0.16, 0.26 + v_cap * 0.44, cz_c).normalized(),
				"uv": Vector2(u_c * 2.0, v_cap),
				"c": c_hair,
				"b": b4,
				"w": wu,
			})
	for r: int in range(cap_ys.size() - 1):
		for s: int in range(cap_segs):
			var i0: int = r * (cap_segs + 1) + s
			var i1: int = i0 + 1
			var i2: int = i0 + (cap_segs + 1)
			var i3: int = i2 + 1
			M.emit_skinned_tri(st, cap_verts[i0], cap_verts[i1], cap_verts[i2])
			M.emit_skinned_tri(st, cap_verts[i1], cap_verts[i3], cap_verts[i2])

	# [L3-08] 7 缕月牙拱弧截面【潇湘斜分碎发刘海】（贴合三庭五眼剑眉弧度，丝丝分明且绝不遮眼！）
	var bang_specs: Array[Dictionary] = [
		{"pts": [Vector3(-0.024, 1.752, 0.104), Vector3(0.010, 1.724, 0.118), Vector3(0.046, 1.690, 0.112), Vector3(0.074, 1.656, 0.094)], "w": 0.017, "d": 0.0052},
		{"pts": [Vector3(-0.016, 1.756, 0.102), Vector3(0.030, 1.732, 0.115), Vector3(0.068, 1.696, 0.102), Vector3(0.090, 1.662, 0.078)], "w": 0.013, "d": 0.0046},
		{"pts": [Vector3(-0.022, 1.750, 0.106), Vector3(-0.004, 1.716, 0.119), Vector3(0.014, 1.684, 0.115)], "w": 0.0085, "d": 0.0036},
		{"pts": [Vector3(0.042, 1.746, 0.096), Vector3(0.076, 1.710, 0.090), Vector3(0.094, 1.662, 0.068)], "w": 0.015, "d": 0.0045},
		{"pts": [Vector3(-0.028, 1.752, 0.104), Vector3(-0.056, 1.720, 0.110), Vector3(-0.082, 1.678, 0.090), Vector3(-0.094, 1.644, 0.066)], "w": 0.016, "d": 0.0050},
		{"pts": [Vector3(-0.036, 1.754, 0.098), Vector3(-0.070, 1.718, 0.096), Vector3(-0.094, 1.674, 0.072)], "w": 0.012, "d": 0.0042},
		{"pts": [Vector3(-0.026, 1.748, 0.106), Vector3(-0.042, 1.712, 0.113), Vector3(-0.052, 1.682, 0.108)], "w": 0.008, "d": 0.0034},
	]
	for bsp: Dictionary in bang_specs:
		var pts_raw: Array = bsp["pts"] as Array
		var pts_t: Array[Vector3] = []
		var outs_t: Array[Vector3] = []
		var bs_t: Array[PackedInt32Array] = []
		var ws_t: Array[PackedFloat32Array] = []
		for p_v: Variant in pts_raw:
			var pv: Vector3 = p_v as Vector3
			pts_t.append(pv)
			outs_t.append(Vector3(pv.x * 6.5, 0.18, maxf(0.35, pv.z * 8.0)).normalized())
			bs_t.append(b4)
			ws_t.append(wu)
		add_crescent_hair_strand(st, pts_t, outs_t, float(bsp["w"]), float(bsp["d"]), 7, c_hair_hi, c_hair_in, bs_t, ws_t)

	# [L3-09] 左右双层修颜【龙须长鬓缕】
	for side_l: float in [-1.0, 1.0]:
		add_crescent_hair_strand(
			st,
			[
				Vector3(side_l * 0.082, 1.696, 0.074),
				Vector3(side_l * 0.096, 1.622, 0.062),
				Vector3(side_l * 0.088, 1.535, 0.072),
				Vector3(side_l * 0.076, 1.448, 0.090),
				Vector3(side_l * 0.070, 1.372, 0.104),
			],
			[
				Vector3(side_l * 0.82, 0.05, 0.56),
				Vector3(side_l * 0.88, 0.0, 0.48),
				Vector3(side_l * 0.78, 0.0, 0.62),
				Vector3(side_l * 0.62, 0.06, 0.78),
				Vector3(side_l * 0.48, 0.10, 0.86),
			],
			0.015, 0.0048, 9, c_hair, c_hair_in,
			[b4, b4, M.b2(4, 3), M.b2(3, 4), M.b1(3)],
			[wu, wu, M.w2(0.75, 0.25), M.w2(0.7, 0.3), wu]
		)
		add_crescent_hair_strand(
			st,
			[
				Vector3(side_l * 0.088, 1.678, 0.050),
				Vector3(side_l * 0.098, 1.612, 0.040),
				Vector3(side_l * 0.090, 1.550, 0.050),
			],
			[Vector3(side_l * 0.9, 0.0, 0.4), Vector3(side_l * 0.92, 0.0, 0.35), Vector3(side_l * 0.88, 0.0, 0.45)],
			0.010, 0.0038, 6, c_hair_hi, c_hair_in,
			[b4, b4, M.b2(4, 3)],
			[wu, wu, M.w2(0.85, 0.15)]
		)

	# [L3-10] 头顶饱满盘束高髻
	M.add_closed_loft(
		st,
		[Vector3(0.0, 1.768, -0.018), Vector3(0.0, 1.822, -0.020), Vector3(0.0, 1.874, -0.022)],
		[Vector2(0.046, 0.050), Vector2(0.048, 0.052), Vector2(0.034, 0.036)],
		14,
		[c_hair, c_hair_hi, c_hair],
		[b4, b4, b4],
		[wu, wu, wu],
		false,
		true
	)

	# [L3-11] 9 股分层迎风侧扬高马尾（自错金束发扣高高拱起，向右侧肩后潇洒飞扬，与左斜断玉七星剑匣构成X形对景，100% 露出七星阵图！）
	M.add_closed_loft(
		st,
		[Vector3(0.0, 1.822, -0.052), Vector3(0.012, 1.832, -0.082)],
		[Vector2(0.030, 0.030), Vector2(0.026, 0.026)],
		10,
		[c_gilt.darkened(0.15), c_gilt],
		[b4, b4],
		[wu, wu],
		true,
		true
	)
	for layer_p: int in range(2):
		var count_l: int = 5 if layer_p == 0 else 4
		for pi: int in range(count_l):
			var spread: float = (float(pi) - float(count_l - 1) * 0.5) * (0.030 if layer_p == 0 else 0.036)
			var z_push: float = -0.014 * float(layer_p) - absf(spread) * 0.12
			var y_end: float = (1.16 if layer_p == 0 else 1.28) + spread * 0.5
			add_crescent_hair_strand(
				st,
				[
					Vector3(0.010 + spread * 0.20, 1.830, -0.075),
					Vector3(0.068 + spread * 0.55, 1.868 + float(layer_p) * 0.020, -0.145 + z_push),
					Vector3(0.142 + spread * 0.85, 1.665, -0.192 + z_push),
					Vector3(0.195 + spread * 1.05, 1.425, -0.205 + z_push),
					Vector3(0.228 + spread * 1.15, y_end, -0.195 + z_push),
				],
				[
					Vector3(0.3, 0.85, -0.5),
					Vector3(0.4, 0.45, -0.88),
					Vector3(0.45, 0.05, -0.90),
					Vector3(0.45, -0.05, -0.90),
					Vector3(0.45, -0.10, -0.90),
				],
				0.022 if layer_p == 0 else 0.018,
				0.0075,
				8,
				c_hair if layer_p == 0 else c_hair_hi,
				c_hair_in,
				[b4, b4, M.b2(4, 3), M.b2(3, 2), M.b2(2, 1)],
				[wu, wu, M.w2(0.70, 0.30), M.w2(0.65, 0.35), M.w2(0.60, 0.40)]
			)

	# [L3-12] 十二瓣立体仰莲青玉道冠（错金底座环 + 12 枚独立雕琢外翘青玉莲瓣 + 正前嵌发光灵玉胆！）
	var crown_c: Vector3 = Vector3(0.0, 1.768, -0.018)
	M.add_closed_loft(
		st,
		[crown_c, crown_c + Vector3(0.0, 0.024, 0.0)],
		[Vector2(0.058, 0.062), Vector2(0.056, 0.060)],
		16,
		[c_gilt.darkened(0.18), c_gilt],
		[b4, b4],
		[wu, wu],
		false,
		false
	)
	for pet_i: int in range(12):
		var pa: float = float(pet_i) / 12.0 * TAU
		var dir_r: Vector3 = Vector3(sin(pa), 0.0, cos(pa))
		M.add_ribbon_strip(
			st,
			[
				crown_c + Vector3(dir_r.x * 0.054, 0.020, dir_r.z * 0.058),
				crown_c + Vector3(dir_r.x * 0.060, 0.068, dir_r.z * 0.064),
				crown_c + Vector3(dir_r.x * 0.066, 0.106, dir_r.z * 0.070), # 莲瓣尖端清雅外翻！
			],
			[0.014, 0.017, 0.004],
			[dir_r, dir_r + Vector3(0.0, 0.15, 0.0), dir_r + Vector3(0.0, 0.35, 0.0)],
			0.005,
			c_jade,
			c_gilt,
			[b4, b4, b4],
			[wu, wu, wu]
		)
	# 道冠正前错金瑞兽座与发光青玉胆
	M.add_closed_loft(
		st,
		[crown_c + Vector3(0.0, 0.058, 0.062), crown_c + Vector3(0.0, 0.058, 0.076)],
		[Vector2(0.016, 0.024), Vector2(0.010, 0.016)],
		8,
		[c_gilt, c_jade_glow],
		[b4, b4],
		[wu, wu],
		false,
		true
	)

	# [L3-13] 如意云头碧玉横簪（横贯莲冠发髻，左端雕盘云玉首，右端收锋玉尖！）
	M.add_closed_loft(
		st,
		[
			crown_c + Vector3(-0.148, 0.055, 0.0),
			crown_c + Vector3(-0.115, 0.055, 0.0),
			crown_c + Vector3(0.115, 0.055, 0.0),
			crown_c + Vector3(0.155, 0.055, 0.0),
		],
		[Vector2(0.018, 0.012), Vector2(0.008, 0.008), Vector2(0.007, 0.007), Vector2(0.002, 0.002)],
		10,
		[c_jade_glow, c_gilt, c_jade, c_jade.lightened(0.15)],
		[b4, b4, b4, b4],
		[wu, wu, wu, wu],
		true,
		true
	)

	# [L3-14] 双飘流云青白束冠丝绦
	for rb_s: float in [-1.0, 1.0]:
		M.add_ribbon_strip(
			st,
			[
				crown_c + Vector3(rb_s * 0.036, 0.045, -0.045),
				Vector3(rb_s * 0.088, 1.62, -0.155),
				Vector3(rb_s * 0.138, 1.36, -0.205),
				Vector3(rb_s * 0.168, 1.12, -0.222),
			],
			[0.013, 0.018, 0.016, 0.004],
			[Vector3(rb_s * 0.4, 0.1, -1.0), Vector3(rb_s * 0.4, 0.0, -1.0), Vector3(rb_s * 0.4, 0.0, -1.0), Vector3(rb_s * 0.4, 0.0, -1.0)],
			0.004,
			c_ribbon,
			c_ribbon.darkened(0.12),
			[b4, M.b2(4, 3), M.b2(3, 2), M.b2(2, 1)],
			[wu, M.w2(0.65, 0.35), M.w2(0.6, 0.4), M.w2(0.55, 0.45)]
		)
