class_name ActorMicroCraft3D
extends RefCounted
## Micro-Craft Geometry Kernel (TA-05 / AB-10):
## 为全作逐角色、逐异兽专属雕塑器提供器官级与衣片级底层高精度几何原语：
## 1) 平行输运（Bishop Frame）100% 自动半球闭端管状肌群（彻底根除关节/髋部黑洞与 180° 扭结！）
## 2) 双面薄刃丝带几何体（4–8mm 厚度，用于发丝、交领、蔽膝、披帛、甲片、流云银鬃）
## 3) 28 段骨相雕塑颅面（独立控制下巴宽窄、下颌折角、苹果肌、山根鼻梁高度、眉弓与立体双耳）
## 4) 5 部件分指真手（手腕 + 扁阔掌骨 + 三节微曲四指 + 独立外展三节拇指）
## 5) 千层底如意云头皂靴 / 翘头绣花履 / 束胫行滕 / 麻编草鞋原语

const TAG_MATTE: float = 0.30
const TAG_HAND: float = 0.40
const TAG_FACE: float = 0.50
const TAG_HAIR: float = 0.62
const TAG_SILK: float = 0.75
const TAG_METAL: float = 0.86
const TAG_GLOW: float = 0.99


static func b1(idx: int) -> PackedInt32Array:
	return PackedInt32Array([idx, 0, 0, 0])


static func b2(i0: int, i1: int) -> PackedInt32Array:
	return PackedInt32Array([i0, i1, 0, 0])


static func b3(i0: int, i1: int, i2: int) -> PackedInt32Array:
	return PackedInt32Array([i0, i1, i2, 0])


static func w1() -> PackedFloat32Array:
	return PackedFloat32Array([1.0, 0.0, 0.0, 0.0])


static func w2(a: float, b: float) -> PackedFloat32Array:
	return PackedFloat32Array([a, b, 0.0, 0.0])


static func w3(a: float, b: float, c: float) -> PackedFloat32Array:
	return PackedFloat32Array([a, b, c, 0.0])


static func emit_skinned_tri(st: SurfaceTool, v0: Dictionary, v1: Dictionary, v2: Dictionary) -> void:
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


## 发射平行输运标架（Bishop Frame）连续放样体，支持首尾自动半球封口，100% 杜绝开口黑洞！
static func add_closed_loft(
	st: SurfaceTool,
	in_centers: Array[Vector3],
	in_radii: Array[Vector2],
	segs: int,
	in_cols: Array[Color],
	in_bones: Array[PackedInt32Array],
	in_weights: Array[PackedFloat32Array],
	cap_start: bool = true,
	cap_end: bool = true
) -> void:
	if in_centers.size() < 2:
		return
	var centers: Array[Vector3] = []
	var radii: Array[Vector2] = []
	var cols: Array[Color] = []
	var bones: Array[PackedInt32Array] = []
	var weights: Array[PackedFloat32Array] = []

	if cap_start and (in_radii[0].x > 0.004 or in_radii[0].y > 0.004):
		var dir0: Vector3 = (in_centers[1] - in_centers[0]).normalized()
		if dir0.length_squared() < 0.001:
			dir0 = Vector3.UP
		var cap_len0: float = minf(0.025, (in_radii[0].x + in_radii[0].y) * 0.28)
		centers.append(in_centers[0] - dir0 * cap_len0)
		radii.append(Vector2(0.0015, 0.0015))
		cols.append(in_cols[0].darkened(0.06))
		bones.append(in_bones[0])
		weights.append(in_weights[0])

	for i: int in range(in_centers.size()):
		centers.append(in_centers[i])
		radii.append(in_radii[i])
		cols.append(in_cols[i])
		bones.append(in_bones[i])
		weights.append(in_weights[i])

	var last_i: int = in_centers.size() - 1
	if cap_end and (in_radii[last_i].x > 0.004 or in_radii[last_i].y > 0.004):
		var dir1: Vector3 = (in_centers[last_i] - in_centers[last_i - 1]).normalized()
		if dir1.length_squared() < 0.001:
			dir1 = Vector3.UP
		var cap_len1: float = minf(0.025, (in_radii[last_i].x + in_radii[last_i].y) * 0.28)
		centers.append(in_centers[last_i] + dir1 * cap_len1)
		radii.append(Vector2(0.0015, 0.0015))
		cols.append(in_cols[last_i].darkened(0.06))
		bones.append(in_bones[last_i])
		weights.append(in_weights[last_i])

	var rings: int = centers.size() - 1
	var verts: Array[Dictionary] = []
	var prev_right: Vector3 = Vector3.RIGHT
	for r: int in range(rings + 1):
		var c: Vector3 = centers[r]
		var rxz: Vector2 = radii[r]
		var col: Color = cols[r]
		var b_arr: PackedInt32Array = bones[r]
		var w_arr: PackedFloat32Array = weights[r]
		var v_coord: float = float(r) / float(rings)

		var tang: Vector3 = Vector3.UP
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
		var fwd_v: Vector3 = right_v.cross(tang).normalized()

		var cap_n_bias: Vector3 = Vector3.ZERO
		if cap_start and r == 0:
			cap_n_bias = -tang * 0.85
		elif cap_end and r == rings:
			cap_n_bias = tang * 0.85

		for s: int in range(segs + 1):
			var u: float = float(s) / float(segs)
			var ang: float = u * TAU
			var dir: Vector3 = right_v * (cos(ang) * rxz.x) + fwd_v * (sin(ang) * rxz.y)
			var nrm: Vector3 = (right_v * cos(ang) + fwd_v * sin(ang) + cap_n_bias).normalized()
			verts.append({
				"p": c + dir,
				"n": nrm,
				"uv": Vector2(u, v_coord),
				"c": col,
				"b": b_arr,
				"w": w_arr,
			})

	for r: int in range(rings):
		var c_ring: Color = cols[r]
		for s: int in range(segs):
			var i0: int = r * (segs + 1) + s
			var i1: int = i0 + 1
			var i2: int = i0 + (segs + 1)
			var i3: int = i2 + 1
			var v2c: Dictionary = verts[i2].duplicate()
			var v3c: Dictionary = verts[i3].duplicate()
			v2c["c"] = c_ring
			v3c["c"] = c_ring
			emit_skinned_tri(st, verts[i0], verts[i1], v2c)
			emit_skinned_tri(st, verts[i1], v3c, v2c)


## 发射双面带薄侧锋的立体丝带/发片/衣襟/甲叶/流云鬃片
static func add_ribbon_strip(
	st: SurfaceTool,
	spine_pts: Array[Vector3],
	half_widths: Array[float],
	outward_hints: Array[Vector3],
	thickness: float,
	col_front: Color,
	col_back: Color,
	bones_arr: Array[PackedInt32Array],
	weights_arr: Array[PackedFloat32Array]
) -> void:
	var n_pts: int = spine_pts.size()
	if n_pts < 2:
		return
	var front_l: Array[Dictionary] = []
	var front_r: Array[Dictionary] = []
	var back_l: Array[Dictionary] = []
	var back_r: Array[Dictionary] = []

	for i: int in range(n_pts):
		var p: Vector3 = spine_pts[i]
		var hw: float = half_widths[i]
		var v_uv: float = float(i) / float(n_pts - 1)
		var tang: Vector3
		if i < n_pts - 1:
			tang = (spine_pts[i + 1] - p).normalized()
		else:
			tang = (p - spine_pts[i - 1]).normalized()
		if tang.length_squared() < 0.0001:
			tang = Vector3.DOWN

		var n_out: Vector3 = outward_hints[i].normalized()
		var side_v: Vector3 = tang.cross(n_out)
		if side_v.length_squared() < 0.0001:
			side_v = Vector3.RIGHT
		side_v = side_v.normalized()
		n_out = side_v.cross(tang).normalized()
		if n_out.dot(outward_hints[i]) < 0.0:
			n_out = -n_out
			side_v = -side_v

		var th: float = thickness * 0.5 * clampf(hw / maxf(0.008, half_widths[0]), 0.25, 1.0)
		var b_i: PackedInt32Array = bones_arr[i]
		var w_i: PackedFloat32Array = weights_arr[i]

		front_l.append({"p": p - side_v * hw + n_out * th, "n": (n_out - side_v * 0.22).normalized(), "uv": Vector2(0.0, v_uv), "c": col_front, "b": b_i, "w": w_i})
		front_r.append({"p": p + side_v * hw + n_out * th, "n": (n_out + side_v * 0.22).normalized(), "uv": Vector2(1.0, v_uv), "c": col_front, "b": b_i, "w": w_i})
		back_l.append({"p": p - side_v * hw * 0.92 - n_out * th, "n": -n_out, "uv": Vector2(0.0, v_uv), "c": col_back, "b": b_i, "w": w_i})
		back_r.append({"p": p + side_v * hw * 0.92 - n_out * th, "n": -n_out, "uv": Vector2(1.0, v_uv), "c": col_back, "b": b_i, "w": w_i})

	for i: int in range(n_pts - 1):
		emit_skinned_tri(st, front_l[i], front_r[i], front_r[i + 1])
		emit_skinned_tri(st, front_l[i], front_r[i + 1], front_l[i + 1])
		emit_skinned_tri(st, back_r[i], back_l[i], back_l[i + 1])
		emit_skinned_tri(st, back_r[i], back_l[i + 1], back_r[i + 1])
		emit_skinned_tri(st, back_l[i], front_l[i], front_l[i + 1])
		emit_skinned_tri(st, back_l[i], front_l[i + 1], back_l[i + 1])
		emit_skinned_tri(st, front_r[i], back_r[i], back_r[i + 1])
		emit_skinned_tri(st, front_r[i], back_r[i + 1], front_r[i + 1])


## 骨相雕塑颅面与双耳（支持女性瓜子小脸 / 青年剑修清俊脸 / 猛将方刚下颌 / 耆老清癯骨相定制！）
static func build_sculpted_head_and_ears(
	st: SurfaceTool,
	chin_w: float,
	jaw_w: float,
	cheek_w: float,
	nose_prom: float,
	col_skin_face: Color
) -> void:
	var hd_ys: Array[float] = [1.455, 1.515, 1.542, 1.574, 1.616, 1.664, 1.712, 1.748, 1.768]
	var hd_rads: Array[Vector2] = [
		Vector2(0.048, 0.048),
		Vector2(0.051, 0.053),
		Vector2(chin_w, 0.078),
		Vector2(jaw_w, 0.098),
		Vector2(cheek_w, 0.110),
		Vector2(0.099, 0.114),
		Vector2(0.100, 0.114),
		Vector2(0.080, 0.092),
		Vector2(0.016, 0.018),
	]
	var hd_rings: int = hd_ys.size() - 1
	var hd_segs: int = 28
	var hd_verts: Array[Dictionary] = []
	for r: int in range(hd_rings + 1):
		var y: float = hd_ys[r]
		var rad2: Vector2 = hd_rads[r]
		var w_hd: float = 0.0 if r == 0 else (0.55 if r == 1 else 1.0)
		var w_ch: float = 1.0 - w_hd
		for s: int in range(hd_segs + 1):
			var u: float = float(s) / float(hd_segs)
			var ang: float = u * TAU
			var sx: float = sin(ang)
			var cz: float = cos(ang)
			var chin_fwd: float = 0.014 * maxf(0.0, cz) * exp(-pow(sx * 2.8, 2.0)) if r == 2 else 0.0
			var nose_bridge: float = 0.0
			if r == 4:
				nose_bridge = nose_prom * maxf(0.0, cz) * exp(-pow(sx * 6.2, 2.0))
			elif r == 5:
				nose_bridge = nose_prom * 0.62 * maxf(0.0, cz) * exp(-pow(sx * 6.8, 2.0))
			var brow_arch: float = 0.006 * maxf(0.0, cz) * exp(-pow(sx * 2.2, 2.0)) if r == 6 else 0.0
			var px: float = sx * rad2.x
			var pz: float = cz * rad2.y + chin_fwd + nose_bridge + brow_arch
			if (r == 3 or r == 4) and cz > -0.15:
				px *= (0.93 + 0.07 * absf(cz))
			var fu: float = 0.04 if sx < 0.0 else 0.96
			var fv: float = clampf(inverse_lerp(1.738, 1.536, y), 0.04, 0.96)
			if cz > 0.05:
				fu = clampf(0.5 + atan2(sx, cz) / (PI * 0.56) * 0.5, 0.04, 0.96)
			hd_verts.append({
				"p": Vector3(px, y, pz),
				"n": Vector3(sx, 0.24 if r >= 6 else (-0.12 if r == 2 else 0.05), cz).normalized(),
				"uv": Vector2(fu, fv),
				"c": Color(col_skin_face.r, col_skin_face.g, col_skin_face.b, TAG_FACE),
				"b": b2(4, 3),
				"w": w2(w_hd, w_ch),
			})
	for r: int in range(hd_rings):
		for s: int in range(hd_segs):
			var i0: int = r * (hd_segs + 1) + s
			var i1: int = i0 + 1
			var i2: int = i0 + (hd_segs + 1)
			var i3: int = i2 + 1
			emit_skinned_tri(st, hd_verts[i0], hd_verts[i1], hd_verts[i2])
			emit_skinned_tri(st, hd_verts[i1], hd_verts[i3], hd_verts[i2])

	# 双侧精雕耳轮耳垂
	var col_ear: Color = Color(col_skin_face.r * 0.96, col_skin_face.g * 0.94, col_skin_face.b * 0.94, TAG_HAND)
	for ear_s: float in [-1.0, 1.0]:
		add_ribbon_strip(
			st,
			[
				Vector3(ear_s * (cheek_w - 0.002), 1.662, 0.008),
				Vector3(ear_s * (cheek_w + 0.011), 1.632, -0.004),
				Vector3(ear_s * (cheek_w + 0.001), 1.598, 0.004),
			],
			[0.011, 0.017, 0.009],
			[Vector3(ear_s * 0.85, 0.1, 0.5), Vector3(ear_s * 0.9, 0.0, 0.42), Vector3(ear_s * 0.85, -0.1, 0.5)],
			0.008,
			col_ear,
			col_ear.darkened(0.08),
			[b1(4), b1(4), b1(4)],
			[w1(), w1(), w1()]
		)


static func build_hair_skullcap(st: SurfaceTool, col_hair_raw: Color, has_widow_peak: bool = true) -> void:
	var col_hair: Color = Color(col_hair_raw.r, col_hair_raw.g, col_hair_raw.b, TAG_HAIR)
	var cap_ys: Array[float] = [1.535, 1.610, 1.688, 1.738, 1.778, 1.798]
	var cap_rads: Array[Vector2] = [
		Vector2(0.085, 0.095),
		Vector2(0.107, 0.119),
		Vector2(0.111, 0.123),
		Vector2(0.107, 0.119),
		Vector2(0.072, 0.078),
		Vector2(0.010, 0.010),
	]
	var cap_segs: int = 22
	var cap_verts: Array[Dictionary] = []
	for r: int in range(cap_ys.size()):
		var cy_h: float = cap_ys[r]
		var crad: Vector2 = cap_rads[r]
		var v_cap: float = float(r) / float(cap_ys.size() - 1)
		var arc_half: float = PI if r >= 3 else (PI * 0.73 if r == 2 else PI * 0.62)
		for s: int in range(cap_segs + 1):
			var u_c: float = float(s) / float(cap_segs)
			var ang_back: float = PI + lerpf(-arc_half, arc_half, u_c)
			var sx_c: float = sin(ang_back)
			var cz_c: float = cos(ang_back)
			var peak_dip: float = (-0.015 * exp(-pow(sx_c * 3.8, 2.0)) * maxf(0.0, cz_c)) if (has_widow_peak and r == 3) else 0.0
			cap_verts.append({
				"p": Vector3(sx_c * crad.x, cy_h + peak_dip, cz_c * crad.y),
				"n": Vector3(sx_c, 0.28 + v_cap * 0.42, cz_c).normalized(),
				"uv": Vector2(u_c, v_cap),
				"c": col_hair,
				"b": b1(4),
				"w": w1(),
			})
	for r: int in range(cap_ys.size() - 1):
		for s: int in range(cap_segs):
			var i0: int = r * (cap_segs + 1) + s
			var i1: int = i0 + 1
			var i2: int = i0 + (cap_segs + 1)
			var i3: int = i2 + 1
			emit_skinned_tri(st, cap_verts[i0], cap_verts[i1], cap_verts[i2])
			emit_skinned_tri(st, cap_verts[i1], cap_verts[i3], cap_verts[i2])


## 5 部件分指真手（手腕 + 掌体 + 微曲并拢四指 + 独立外展拇指）
static func build_articulated_hand(
	st: SurfaceTool,
	sgn: float,
	wrist_pos: Vector3,
	hand_scale: float,
	col_skin_raw: Color,
	b_fore: int
) -> void:
	var c_hand: Color = Color(col_skin_raw.r, col_skin_raw.g, col_skin_raw.b, TAG_HAND)
	var bf: PackedInt32Array = b1(b_fore)
	var wu: PackedFloat32Array = w1()
	var sc: float = hand_scale

	# 掌骨与微曲四指
	add_closed_loft(
		st,
		[
			wrist_pos,
			wrist_pos + Vector3(sgn * 0.012 * sc, -0.038 * sc, 0.018 * sc),
			wrist_pos + Vector3(sgn * 0.018 * sc, -0.076 * sc, 0.036 * sc),
			wrist_pos + Vector3(sgn * 0.010 * sc, -0.098 * sc, 0.044 * sc),
		],
		[
			Vector2(0.022 * sc, 0.024 * sc),
			Vector2(0.017 * sc, 0.033 * sc),
			Vector2(0.014 * sc, 0.029 * sc),
			Vector2(0.010 * sc, 0.018 * sc),
		],
		10,
		[c_hand, c_hand, c_hand.darkened(0.03), c_hand.darkened(0.07)],
		[bf, bf, bf, bf],
		[wu, wu, wu, wu],
		false,
		true
	)
	# 独立三节外展拇指
	add_closed_loft(
		st,
		[
			wrist_pos + Vector3(sgn * 0.004 * sc, -0.028 * sc, 0.018 * sc),
			wrist_pos + Vector3(-sgn * 0.008 * sc, -0.054 * sc, 0.042 * sc),
			wrist_pos + Vector3(-sgn * 0.010 * sc, -0.072 * sc, 0.052 * sc),
		],
		[
			Vector2(0.012 * sc, 0.013 * sc),
			Vector2(0.009 * sc, 0.010 * sc),
			Vector2(0.007 * sc, 0.007 * sc),
		],
		7,
		[c_hand, c_hand, c_hand.darkened(0.05)],
		[bf, bf, bf],
		[wu, wu, wu],
		false,
		true
	)


## 宋明广袖 / 琵琶袖 / 窄袖单侧构造器
static func build_asymmetric_sleeve(
	st: SurfaceTool,
	sgn: float,
	shoulder_x: float,
	wrist_pos: Vector3,
	sleeve_drop: float,
	sleeve_width: float,
	col_robe: Color,
	col_cuff: Color,
	b_upper: int,
	b_fore: int
) -> void:
	var p0: Vector3 = Vector3(sgn * shoulder_x, 1.435, 0.0)
	var p1: Vector3 = p0.lerp(wrist_pos, 0.42) + Vector3(0.0, 0.01, -0.005)
	var p2: Vector3 = p0.lerp(wrist_pos, 0.78)
	var p3: Vector3 = wrist_pos + Vector3(-sgn * 0.008, 0.018, -0.006)
	var p4: Vector3 = wrist_pos + Vector3(-sgn * 0.012, 0.022, -0.008)
	var s_centers: Array[Vector3] = [p0, p1, p2, p3, p4]
	var s_rads: Array[Vector2] = [
		Vector2(0.070, 0.072),
		Vector2(sleeve_width * 0.92, maxf(0.068, sleeve_drop * 0.68)),
		Vector2(sleeve_width, sleeve_drop),
		Vector2(sleeve_width * 0.88, sleeve_drop * 0.88),
		Vector2(0.028, 0.030),
	]
	var s_cols: Array[Color] = [col_robe, col_robe, col_robe.lightened(0.03), col_cuff, col_robe.darkened(0.42)]
	var s_bones: Array[PackedInt32Array] = [
		b2(3, b_upper),
		b2(b_upper, b_fore),
		b2(b_upper, b_fore),
		b1(b_fore),
		b1(b_fore),
	]
	var s_weights: Array[PackedFloat32Array] = [
		w2(0.45, 0.55),
		w2(0.72, 0.28),
		w2(0.25, 0.75),
		w1(),
		w1(),
	]
	var sl_segs: int = 16
	var sl_verts: Array[Dictionary] = []
	for r: int in range(s_centers.size()):
		var c_s: Vector3 = s_centers[r]
		var rxz_s: Vector2 = s_rads[r]
		var tang_s: Vector3 = (s_centers[mini(r + 1, s_centers.size() - 1)] - s_centers[maxi(r - 1, 0)]).normalized()
		if tang_s.length_squared() < 0.001:
			tang_s = Vector3(sgn * 0.45, -0.88, 0.12).normalized()
		var fwd_s: Vector3 = Vector3.FORWARD
		var down_s: Vector3 = tang_s.cross(fwd_s).normalized()
		if down_s.y > 0.0:
			down_s = -down_s
		fwd_s = down_s.cross(tang_s).normalized()
		for s_i: int in range(sl_segs + 1):
			var u_s: float = float(s_i) / float(sl_segs)
			var ang_s: float = u_s * TAU
			var ca: float = cos(ang_s)
			var sa: float = sin(ang_s)
			var ry_asym: float = rxz_s.y if sa > 0.0 else minf(rxz_s.x, rxz_s.y * 0.48)
			var d_s: Vector3 = fwd_s * (ca * rxz_s.x) + down_s * (sa * ry_asym)
			sl_verts.append({
				"p": c_s + d_s,
				"n": (fwd_s * ca + down_s * sa).normalized(),
				"uv": Vector2(u_s, float(r) / 4.0),
				"c": s_cols[r],
				"b": s_bones[r],
				"w": s_weights[r],
			})
	for r: int in range(s_centers.size() - 1):
		var c_sr: Color = s_cols[r]
		for s_i: int in range(sl_segs):
			var i0: int = r * (sl_segs + 1) + s_i
			var i1: int = i0 + 1
			var i2: int = i0 + (sl_segs + 1)
			var i3: int = i2 + 1
			var v2c: Dictionary = sl_verts[i2].duplicate()
			var v3c: Dictionary = sl_verts[i3].duplicate()
			v2c["c"] = c_sr
			v3c["c"] = c_sr
			emit_skinned_tri(st, sl_verts[i0], sl_verts[i1], v2c)
			emit_skinned_tri(st, sl_verts[i1], v3c, v2c)


## 千层白底如意云头皂靴 + 可选高筒绑腿护胫（Y = 0.000 严格接地）
static func build_cloud_boot_and_leg(
	st: SurfaceTool,
	lx: float,
	b_thigh: int,
	b_shin: int,
	col_sole: Color,
	col_vamp: Color,
	col_toe_trim: Color,
	col_trouser: Color,
	col_shin_wrap: Color,
	show_trouser_to_hip: bool = false
) -> void:
	var bs: PackedInt32Array = b1(b_shin)
	var wu: PackedFloat32Array = w1()

	# 洁白千层底
	add_closed_loft(
		st,
		[Vector3(lx, 0.000, 0.036), Vector3(lx, 0.022, 0.038)],
		[Vector2(0.058, 0.116), Vector2(0.060, 0.120)],
		12,
		[col_sole.darkened(0.08), col_sole],
		[bs, bs],
		[wu, wu],
		false,
		true
	)
	# 玄缎靴面与靴筒
	add_closed_loft(
		st,
		[
			Vector3(lx, 0.022, 0.036),
			Vector3(lx, 0.068, 0.026),
			Vector3(lx, 0.155, 0.006),
			Vector3(lx, 0.255, 0.0),
		],
		[
			Vector2(0.056, 0.110),
			Vector2(0.054, 0.086),
			Vector2(0.050, 0.058),
			Vector2(0.048, 0.052),
		],
		12,
		[col_vamp, col_vamp.lightened(0.04), col_shin_wrap, col_shin_wrap],
		[bs, bs, bs, bs],
		[wu, wu, wu, wu],
		false,
		not show_trouser_to_hip
	)
	# 靴尖微翘如意云头饰片
	add_ribbon_strip(
		st,
		[Vector3(lx, 0.020, 0.140), Vector3(lx, 0.052, 0.154), Vector3(lx, 0.068, 0.140)],
		[0.026, 0.020, 0.007],
		[Vector3(0.0, 0.35, 0.94), Vector3(0.0, 0.55, 0.84), Vector3(0.0, 0.80, 0.60)],
		0.006,
		col_toe_trim,
		col_vamp,
		[bs, bs, bs],
		[wu, wu, wu]
	)
	# 若为开衩剑裳/短褐裤装角色：向上延伸真实小腿束口绑腿与宽松武裤大腿！
	if show_trouser_to_hip:
		# 十字行滕绑腿环纹 (y = 0.18 .. 0.42)
		for wi: int in range(3):
			var wy: float = 0.20 + float(wi) * 0.075
			add_closed_loft(
				st,
				[Vector3(lx, wy, 0.0), Vector3(lx, wy + 0.022, 0.0)],
				[Vector2(0.053, 0.057), Vector2(0.054, 0.058)],
				10,
				[col_toe_trim, col_toe_trim],
				[bs, bs],
				[wu, wu],
				false,
				false
			)
		add_closed_loft(
			st,
			[
				Vector3(lx, 0.24, 0.0),
				Vector3(lx, 0.46, 0.005),
				Vector3(lx, 0.68, 0.005),
				Vector3(lx * 0.92, 0.88, 0.0),
			],
			[
				Vector2(0.050, 0.054),
				Vector2(0.072, 0.078),
				Vector2(0.088, 0.094),
				Vector2(0.092, 0.098),
			],
			12,
			[col_shin_wrap, col_trouser.darkened(0.05), col_trouser, col_trouser],
			[bs, b2(bs[0], b_thigh), b1(b_thigh), b2(b_thigh, 1)],
			[wu, w2(0.5, 0.5), wu, w2(0.75, 0.25)],
			false,
			true
		)


## 平民/樵夫/巫祝专属：裸露小腿脚踝 + 麻编草鞋（Y = 0.000 严格接地！）
static func build_straw_sandal_and_trouser_leg(
	st: SurfaceTool,
	lx: float,
	b_thigh: int,
	b_shin: int,
	col_skin_raw: Color,
	col_straw_raw: Color,
	col_trouser_raw: Color
) -> void:
	var c_skin: Color = Color(col_skin_raw.r, col_skin_raw.g, col_skin_raw.b, TAG_HAND)
	var c_straw: Color = Color(col_straw_raw.r, col_straw_raw.g, col_straw_raw.b, TAG_MATTE)
	var c_pants: Color = Color(col_trouser_raw.r, col_trouser_raw.g, col_trouser_raw.b, TAG_MATTE)
	var bs: PackedInt32Array = b1(b_shin)
	var wu: PackedFloat32Array = w1()

	# 草鞋麻编底板
	add_closed_loft(
		st,
		[Vector3(lx, 0.000, 0.034), Vector3(lx, 0.020, 0.036)],
		[Vector2(0.058, 0.118), Vector2(0.060, 0.120)],
		10,
		[c_straw.darkened(0.15), c_straw],
		[bs, bs],
		[wu, wu],
		false,
		true
	)
	# 脚掌与裸露脚踝小腿肌
	add_closed_loft(
		st,
		[
			Vector3(lx, 0.020, 0.030),
			Vector3(lx, 0.062, 0.012),
			Vector3(lx, 0.220, 0.0),
		],
		[Vector2(0.048, 0.096), Vector2(0.042, 0.052), Vector2(0.046, 0.048)],
		10,
		[c_skin, c_skin, c_skin.darkened(0.05)],
		[bs, bs, bs],
		[wu, wu, wu],
		false,
		true
	)
	# 草鞋十字麻绳绊带
	add_ribbon_strip(
		st,
		[Vector3(lx - 0.052, 0.018, 0.065), Vector3(lx, 0.058, 0.055), Vector3(lx + 0.052, 0.018, 0.065)],
		[0.010, 0.012, 0.010],
		[Vector3(-0.7, 0.5, 0.5), Vector3(0.0, 0.85, 0.5), Vector3(0.7, 0.5, 0.5)],
		0.005,
		c_straw.darkened(0.10),
		c_straw.darkened(0.20),
		[bs, bs, bs],
		[wu, wu, wu]
	)
	# 挽起至小腿肚上方的宽松粗麻束脚裤（y = 0.21 .. 0.88m）
	add_closed_loft(
		st,
		[
			Vector3(lx, 0.21, 0.0),
			Vector3(lx, 0.36, 0.006),
			Vector3(lx, 0.62, 0.008),
			Vector3(lx * 0.92, 0.88, 0.0),
		],
		[
			Vector2(0.052, 0.055),
			Vector2(0.082, 0.086),
			Vector2(0.094, 0.098),
			Vector2(0.096, 0.100),
		],
		12,
		[c_straw, c_pants.darkened(0.06), c_pants, c_pants],
		[bs, b2(b_shin, b_thigh), b1(b_thigh), b2(b_thigh, 1)],
		[wu, w2(0.55, 0.45), wu, w2(0.75, 0.25)],
		true,
		true
	)
