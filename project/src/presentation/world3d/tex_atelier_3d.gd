class_name ProceduralTexAtelier3D
extends RefCounted
## Unit 1 (TA-04 / AB-09): 程序化高清材质与工笔叶片/五官图集工坊
## 100% 纯代码（Image + 亚像素有向距离场笔触）生成并全局缓存：
## 1. 古樟团簇枝叶透贴图 (192x192 RGBA) — 配合球面法线传递呈现蓬松碎叶剪影与宋明青绿体积光影
## 2. 江南垂柳丝绦透贴图 (192x224 RGBA) — 柔顺悬垂柳丝与细叶
## 3. 潇湘修竹个字叶簇透贴图 (192x192 RGBA) — 劲挺剑形竹叶簇
## 4. 武侠角色五官神态 UV 贴图 (256x256 RGBA) — 剑眉/远山眉、杏眼黑瞳双高光、鼻影唇线
## 5. 乌木泥金古建牌匾贴图 (256x80 RGBA) — 边框包角、金漆匾文与朱砂闲章

static var _tex_cache: Dictionary = {}


static func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


static func clear_cache() -> void:
	_tex_cache.clear()


## ==================== 亚像素几何笔触内核 ====================

static func _blend_px(img: Image, x: int, y: int, col: Color) -> void:
	if col.a <= 0.004:
		return
	var dst: Color = img.get_pixel(x, y)
	var out_a: float = col.a + dst.a * (1.0 - col.a)
	if out_a <= 0.0001:
		return
	var out_r: float = (col.r * col.a + dst.r * dst.a * (1.0 - col.a)) / out_a
	var out_g: float = (col.g * col.a + dst.g * dst.a * (1.0 - col.a)) / out_a
	var out_b: float = (col.b * col.a + dst.b * dst.a * (1.0 - col.a)) / out_a
	img.set_pixel(x, y, Color(out_r, out_g, out_b, out_a))


## 绘制单片两头尖的工笔树叶/竹叶（带深墨细边与中脉明暗分面）
static func _draw_lance_leaf(
	img: Image,
	base_pt: Vector2,
	dir: Vector2,
	length_px: float,
	half_w_px: float,
	col_lit: Color,
	col_shade: Color,
	outline_col: Color,
	bend: float = 0.0
) -> void:
	var w_img: int = img.get_width()
	var h_img: int = img.get_height()
	var d_n: Vector2 = dir.normalized()
	var perp: Vector2 = Vector2(-d_n.y, d_n.x)
	var tip_pt: Vector2 = base_pt + d_n * length_px + perp * (bend * length_px * 0.25)
	var mid_pt: Vector2 = (base_pt + tip_pt) * 0.5 + perp * (bend * length_px * 0.14)
	var pad: float = half_w_px + absf(bend) * length_px * 0.35 + 2.5
	var min_x: int = maxi(0, int(floor(minf(base_pt.x, minf(tip_pt.x, mid_pt.x)) - pad)))
	var max_x: int = mini(w_img - 1, int(ceil(maxf(base_pt.x, maxf(tip_pt.x, mid_pt.x)) + pad)))
	var min_y: int = maxi(0, int(floor(minf(base_pt.y, minf(tip_pt.y, mid_pt.y)) - pad)))
	var max_y: int = mini(h_img - 1, int(ceil(maxf(base_pt.y, maxf(tip_pt.y, mid_pt.y)) + pad)))

	var inv_len: float = 1.0 / maxf(1.0, length_px)
	for py: int in range(min_y, max_y + 1):
		for px: int in range(min_x, max_x + 1):
			var p: Vector2 = Vector2(float(px) + 0.5, float(py) + 0.5) - base_pt
			var t: float = p.dot(d_n) * inv_len
			if t < -0.03 or t > 1.04:
				continue
			var tc: float = clampf(t, 0.0, 1.0)
			var curve_off: float = bend * length_px * (tc * (1.0 - tc) * 0.9 + tc * tc * 0.25)
			var lat: float = p.dot(perp) - curve_off
			# 饱满樟叶/修长竹叶轮廓包络：sin(pi * t^0.82)
			var prof: float = sin(pow(tc, 0.80) * PI)
			var hw: float = half_w_px * prof
			var dist: float = absf(lat) - hw
			if dist > 1.15:
				continue
			var cov: float = clampf(1.0 - (dist + 0.35) / 1.25, 0.0, 1.0)
			var side_col_base: Color = col_lit if lat >= 0.0 else col_shade
			var tip_grad: Color = side_col_base.lerp(col_lit.lightened(0.10), tc * 0.45)
			# 叶脉与工笔墨边
			var vein_f: float = exp(-absf(lat) * 2.2) * (1.0 - tc * 0.65)
			var edge_f: float = smoothstep(hw - 1.15, hw + 0.15, absf(lat))
			var final_rgb: Color = tip_grad.lerp(col_lit.lightened(0.16), vein_f * 0.38)
			final_rgb = final_rgb.lerp(outline_col, edge_f * 0.72)
			_blend_px(img, px, py, Color(final_rgb.r, final_rgb.g, final_rgb.b, cov))


static func _draw_capsule_seg(
	img: Image,
	a: Vector2,
	b: Vector2,
	r_a: float,
	r_b: float,
	col: Color
) -> void:
	var w_img: int = img.get_width()
	var h_img: int = img.get_height()
	var pad: float = maxf(r_a, r_b) + 2.0
	var min_x: int = maxi(0, int(floor(minf(a.x, b.x) - pad)))
	var max_x: int = mini(w_img - 1, int(ceil(maxf(a.x, b.x) + pad)))
	var min_y: int = maxi(0, int(floor(minf(a.y, b.y) - pad)))
	var max_y: int = mini(h_img - 1, int(ceil(maxf(a.y, b.y) + pad)))
	var ab: Vector2 = b - a
	var ab_len2: float = maxf(0.0001, ab.length_squared())
	for py: int in range(min_y, max_y + 1):
		for px: int in range(min_x, max_x + 1):
			var p: Vector2 = Vector2(float(px) + 0.5, float(py) + 0.5)
			var t: float = clampf((p - a).dot(ab) / ab_len2, 0.0, 1.0)
			var r: float = lerpf(r_a, r_b, t)
			var d: float = p.distance_to(a + ab * t) - r
			if d < 0.85:
				var cov: float = clampf(0.85 - d, 0.0, 1.0)
				_blend_px(img, px, py, Color(col.r, col.g, col.b, col.a * cov))


## ==================== 1. 古樟团簇枝叶透贴图 (192x192) ====================

static func get_camphor_foliage_tex() -> Texture2D:
	if is_headless():
		return null
	if _tex_cache.has("camphor_foliage"):
		return _tex_cache["camphor_foliage"] as Texture2D

	var sz: int = 192
	var img: Image = Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	# 1) 先铺设三团不对称青绿水墨内景底色柔云（彻底消除单张树叶黑框拼贴感，令相邻叶团浑然一体！）
	var lobes: Array[Vector3] = [
		Vector3(68.0, 108.0, 44.0),
		Vector3(124.0, 104.0, 42.0),
		Vector3(95.0, 74.0, 46.0),
	]
	for py: int in range(16, sz - 12):
		for px: int in range(12, sz - 12):
			var p: Vector2 = Vector2(float(px) + 0.5, float(py) + 0.5)
			var d_min: float = 999.0
			for lb: Vector3 in lobes:
				var d_l: float = (p - Vector2(lb.x, lb.y)).length() / lb.z
				d_min = minf(d_min, d_l)
			if d_min < 0.96:
				var cov: float = pow(clampf(1.0 - d_min, 0.0, 1.0), 0.72) * 0.92
				var y_t: float = clampf(1.0 - float(py - 28) / 128.0, 0.0, 1.0)
				var base_c: Color = Color(0.12, 0.23, 0.20).lerp(Color(0.22, 0.39, 0.32), y_t)
				img.set_pixel(px, py, Color(base_c.r, base_c.g, base_c.b, cov))

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 60109

	# 2) 三簇不对称斜出宋画樟树枝叶（破除菊花放射对称感！内层柔和无硬黑框，仅外缘保留清雅水墨叶尖）
	for lobe_i: int in range(lobes.size()):
		var lb_c: Vector2 = Vector2(lobes[lobe_i].x, lobes[lobe_i].y)
		var main_ang: float = -2.35 if lobe_i == 0 else (-0.78 if lobe_i == 1 else -1.57)
		for layer_i: int in range(2):
			var cnt: int = 12 if layer_i == 0 else 10
			var lit_c: Color = Color(0.19, 0.35, 0.29) if layer_i == 0 else Color(0.29, 0.49, 0.39)
			var shd_c: Color = lit_c.darkened(0.20)
			var soft_edge: Color = lit_c.darkened(0.36)
			for li: int in range(cnt):
				var spread: float = (float(li) / float(cnt - 1) - 0.5) * 2.55 + rng.randf_range(-0.22, 0.22)
				var ang: float = main_ang + spread
				var out_dir: Vector2 = Vector2(cos(ang), sin(ang))
				var r_off: float = rng.randf_range(10.0, 28.0) - float(layer_i) * 4.0
				var l_base: Vector2 = lb_c + out_dir * r_off + Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-5.0, 5.0))
				var llen: float = rng.randf_range(26.0, 38.0) - float(layer_i) * 3.0
				var lhw: float = rng.randf_range(8.2, 11.4)
				_draw_lance_leaf(img, l_base, out_dir, llen, lhw, lit_c, shd_c, soft_edge, rng.randf_range(-0.28, 0.28))

	img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_tex_cache["camphor_foliage"] = tex
	return tex


## ==================== 2. 江南烟雨垂柳丝绦透贴图 (192x224) ====================

static func get_willow_frond_tex() -> Texture2D:
	if is_headless():
		return null
	if _tex_cache.has("willow_frond"):
		return _tex_cache["willow_frond"] as Texture2D

	var img: Image = Image.create(192, 224, true, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 60217
	var ink_edge: Color = Color(0.08, 0.15, 0.13, 1.0)

	for si: int in range(9):
		var sx0: float = 24.0 + float(si) * 18.0 + rng.randf_range(-4.0, 4.0)
		var sway: float = sin(float(si) * 0.8 + 0.4) * 16.0 + 8.0
		var strand_len: float = rng.randf_range(148.0, 198.0)
		var prev_p: Vector2 = Vector2(sx0, 8.0)
		for seg: int in range(1, 9):
			var tf: float = float(seg) / 8.0
			var cur_p: Vector2 = Vector2(sx0 + sway * tf * tf, 8.0 + strand_len * tf)
			_draw_capsule_seg(img, prev_p, cur_p, lerpf(1.2, 0.55, tf), lerpf(1.1, 0.45, tf), Color(0.22, 0.34, 0.24, 0.92))
			# 沿柳丝两侧对生细长柳叶
			var side_sign: float = 1.0 if (seg % 2 == 0) else -1.0
			var l_dir: Vector2 = Vector2(side_sign * 0.46 + 0.10, 0.88).normalized()
			var lit_w: Color = Color(0.28, 0.50, 0.39) if (si % 2 == 0) else Color(0.34, 0.56, 0.43)
			_draw_lance_leaf(img, prev_p, l_dir, rng.randf_range(19.0, 26.0), 3.4, lit_w, lit_w.darkened(0.22), ink_edge, side_sign * 0.22)
			if seg < 7:
				var l_dir2: Vector2 = Vector2(-side_sign * 0.40 + 0.08, 0.91).normalized()
				_draw_lance_leaf(img, prev_p.lerp(cur_p, 0.52), l_dir2, rng.randf_range(17.0, 24.0), 3.1, lit_w.darkened(0.08), lit_w.darkened(0.26), ink_edge, -side_sign * 0.18)
			prev_p = cur_p

	img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_tex_cache["willow_frond"] = tex
	return tex


## ==================== 3. 潇湘修竹个字叶簇透贴图 (192x192) ====================

static func get_bamboo_sprig_tex() -> Texture2D:
	if is_headless():
		return null
	if _tex_cache.has("bamboo_sprig"):
		return _tex_cache["bamboo_sprig"] as Texture2D

	var img: Image = Image.create(192, 192, true, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var root_p: Vector2 = Vector2(96.0, 24.0)
	var ink_edge: Color = Color(0.06, 0.13, 0.11, 1.0)

	# 细竹小枝
	_draw_capsule_seg(img, root_p, Vector2(92.0, 96.0), 1.6, 0.9, Color(0.20, 0.34, 0.26, 0.95))
	_draw_capsule_seg(img, Vector2(94.0, 56.0), Vector2(54.0, 98.0), 1.2, 0.7, Color(0.20, 0.34, 0.26, 0.95))
	_draw_capsule_seg(img, Vector2(93.0, 64.0), Vector2(138.0, 102.0), 1.2, 0.7, Color(0.20, 0.34, 0.26, 0.95))

	# 经典宋画“介字/个字”三组修竹剑叶，叶尖劲峭下垂
	var hubs: Array[Vector2] = [Vector2(56.0, 92.0), Vector2(136.0, 96.0), Vector2(92.0, 88.0)]
	var angles_list: Array[Array] = [
		[1.18, 1.56, 1.98, 2.34],
		[0.82, 1.22, 1.62, 1.96],
		[1.04, 1.38, 1.72, 2.08, 1.54],
	]
	for hi: int in range(hubs.size()):
		var hub: Vector2 = hubs[hi]
		var angs: Array = angles_list[hi]
		for ai: int in range(angs.size()):
			var a_rad: float = float(angs[ai])
			var d: Vector2 = Vector2(cos(a_rad), sin(a_rad))
			var lit_b: Color = Color(0.26, 0.48, 0.38) if (ai % 2 == 0) else Color(0.19, 0.38, 0.31)
			var llen: float = 68.0 if ai == 1 or ai == 2 else 54.0
			_draw_lance_leaf(img, hub, d, llen, 5.2, lit_b, lit_b.darkened(0.24), ink_edge, 0.16 if d.x >= 0.0 else -0.16)

	img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_tex_cache["bamboo_sprig"] = tex
	return tex


## ==================== 4. 武侠人物五官神态 UV 贴图 (256x256) ====================
## 头部椭球 UV 约定：UV.x = 0.5 为正面鼻梁中轴，UV.y = 0.0 头顶，UV.y = 0.50 眼轴，UV.y = 1.0 下颌底

static func get_wuxia_face_tex(profile_key: String, skin_base: Color, brow_style: String = "sword") -> Texture2D:
	if is_headless():
		return null
	var ckey: String = "face_" + profile_key
	if _tex_cache.has(ckey):
		return _tex_cache[ckey] as Texture2D

	var sz: int = 256
	var img: Image = Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	var warm_cheek: Color = skin_base.lerp(Color(0.86, 0.54, 0.48), 0.20)
	var jaw_shade: Color = skin_base.darkened(0.11)

	# 温润瓷肌底色（全图纯肤色无黑边，侧脸与下颌自然柔影，面颊微润气色）
	for y: int in range(sz):
		var v: float = float(y) / float(sz - 1)
		for x: int in range(sz):
			var u: float = float(x) / float(sz - 1)
			var side_d: float = absf(u - 0.5) * 2.0
			var c: Color = skin_base.lerp(jaw_shade, clampf(pow(side_d, 1.35) * 0.55 + maxf(0.0, v - 0.72) * 1.15, 0.0, 0.75))
			var d_l_cheek: float = Vector2((u - 0.37) * 1.35, v - 0.57).length()
			var d_r_cheek: float = Vector2((u - 0.63) * 1.35, v - 0.57).length()
			var blush: float = clampf(1.0 - minf(d_l_cheek, d_r_cheek) / 0.13, 0.0, 1.0)
			c = c.lerp(warm_cheek, blush * (0.52 if brow_style == "willow" else 0.22))
			img.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0))

	var brow_col: Color = Color(0.10, 0.11, 0.13, 0.98)
	if brow_style == "elder":
		brow_col = Color(0.78, 0.77, 0.74, 0.98)

	# 俊朗剑眉 / 婉约远山眉（比例舒展大气，远近视角皆神采奕奕）
	var brow_tilt: float = -10.5 if brow_style == "sword" else (-3.5 if brow_style == "willow" else 2.5)
	var brow_r_in: float = 3.5 if brow_style != "willow" else 2.2
	var brow_r_out: float = 1.5 if brow_style != "willow" else 1.1
	_draw_capsule_seg(img, Vector2(114.0, 99.0), Vector2(80.0, 99.0 + brow_tilt), brow_r_in, brow_r_out, brow_col)
	_draw_capsule_seg(img, Vector2(142.0, 99.0), Vector2(176.0, 99.0 + brow_tilt), brow_r_in, brow_r_out, brow_col)

	# 国风三渲二清隽双眸：饱满杏仁眼白 -> 琥珀青墨渐变虹膜 -> 深邃瞳仁 -> 星目双高光 -> 飞梢浓墨上眼线
	for side: int in [-1, 1]:
		var cx: float = 128.0 + float(side) * 26.0
		var cy: float = 122.0
		# 眼白底
		_draw_capsule_seg(img, Vector2(cx - 10.5, cy + 0.8), Vector2(cx + 10.5, cy - 0.8), 6.2, 5.8, Color(0.95, 0.95, 0.94, 0.98))
		# 虹膜外圈 + 下缘通透微光 + 纯黑瞳孔
		var iris_outer: Color = Color(0.16, 0.22, 0.24, 0.99) if brow_style != "willow" else Color(0.20, 0.17, 0.15, 0.99)
		var iris_glow: Color = Color(0.38, 0.56, 0.54, 0.95) if brow_style != "willow" else Color(0.46, 0.36, 0.28, 0.95)
		_draw_capsule_seg(img, Vector2(cx, cy - 0.6), Vector2(cx, cy + 1.0), 6.0, 6.0, iris_outer)
		_draw_capsule_seg(img, Vector2(cx - 1.5, cy + 2.4), Vector2(cx + 1.5, cy + 2.4), 2.8, 2.8, iris_glow)
		_draw_capsule_seg(img, Vector2(cx, cy - 0.2), Vector2(cx, cy + 0.3), 3.1, 3.1, Color(0.05, 0.05, 0.07, 1.0))
		# 左上主星光 + 右下副高光
		_draw_capsule_seg(img, Vector2(cx - 2.2, cy - 2.4), Vector2(cx - 2.0, cy - 2.2), 1.9, 1.9, Color(0.99, 0.99, 1.0, 1.0))
		_draw_capsule_seg(img, Vector2(cx + 2.2, cy + 2.0), Vector2(cx + 2.2, cy + 2.0), 1.0, 1.0, Color(0.94, 0.97, 0.98, 0.88))
		# 工笔飞梢上眼线
		var inner_x: float = cx - float(side) * 12.0
		var outer_x: float = cx + float(side) * 14.2
		_draw_capsule_seg(img, Vector2(inner_x, cy + 1.8), Vector2(cx, cy - 5.6), 1.6, 2.7, Color(0.06, 0.06, 0.08, 1.0))
		_draw_capsule_seg(img, Vector2(cx, cy - 5.6), Vector2(outer_x, cy - 3.0), 2.7, 1.2, Color(0.06, 0.06, 0.08, 1.0))
		# 下眼睑清淡卧蚕线
		_draw_capsule_seg(img, Vector2(cx - 5.0, cy + 6.6), Vector2(cx + 5.5, cy + 6.0), 0.9, 0.8, jaw_shade.darkened(0.16))

	# 秀挺鼻梁高光与微巧鼻尖影
	_draw_capsule_seg(img, Vector2(128.0, 122.0), Vector2(128.0, 149.0), 1.5, 2.0, skin_base.lightened(0.11))
	_draw_capsule_seg(img, Vector2(126.2, 152.5), Vector2(129.8, 152.5), 1.5, 1.5, jaw_shade.darkened(0.18))

	# 角色专属神态气韵点缀：沈清禾眉心朱砂梅花花钿、耆老慈祥法令纹、竹林匪修刀疤、裴照金眸剑眉
	if profile_key == "shen_qinghe":
		var hd_c: Color = Color(0.76, 0.22, 0.20, 0.94)
		_draw_capsule_seg(img, Vector2(128.0, 91.0), Vector2(128.0, 97.5), 2.1, 1.5, hd_c)
		_draw_capsule_seg(img, Vector2(124.2, 94.0), Vector2(125.6, 95.0), 1.4, 1.2, hd_c)
		_draw_capsule_seg(img, Vector2(131.8, 94.0), Vector2(130.4, 95.0), 1.4, 1.2, hd_c)
	elif brow_style == "elder":
		var wr_c: Color = jaw_shade.darkened(0.14)
		_draw_capsule_seg(img, Vector2(109.0, 152.0), Vector2(103.0, 171.0), 1.0, 0.7, wr_c)
		_draw_capsule_seg(img, Vector2(147.0, 152.0), Vector2(153.0, 171.0), 1.0, 0.7, wr_c)
		_draw_capsule_seg(img, Vector2(82.0, 122.0), Vector2(74.0, 126.0), 0.9, 0.6, wr_c)
		_draw_capsule_seg(img, Vector2(174.0, 122.0), Vector2(182.0, 126.0), 0.9, 0.6, wr_c)
	elif profile_key == "bamboo_rogue" or profile_key == "enemy_rogue_cultivator":
		_draw_capsule_seg(img, Vector2(148.0, 134.0), Vector2(166.0, 154.0), 1.2, 0.9, Color(0.58, 0.30, 0.28, 0.80))

	# 清雅唇线
	var lip_col: Color = Color(0.76, 0.35, 0.34, 0.94) if brow_style == "willow" else Color(0.64, 0.43, 0.40, 0.86)
	_draw_capsule_seg(img, Vector2(117.5, 170.0), Vector2(128.0, 168.8), 1.4, 2.1, lip_col)
	_draw_capsule_seg(img, Vector2(128.0, 168.8), Vector2(138.5, 170.0), 2.1, 1.4, lip_col)
	_draw_capsule_seg(img, Vector2(121.0, 172.2), Vector2(135.0, 172.2), 1.5, 1.5, lip_col.lightened(0.09))

	img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_tex_cache[ckey] = tex
	return tex


## ==================== 5. 乌木泥金古建匾额贴图 (256x80) ====================

static func get_plaque_tex(kind: String = "yaolu") -> Texture2D:
	if is_headless():
		return null
	var ckey: String = "plaque_" + kind
	if _tex_cache.has(ckey):
		return _tex_cache[ckey] as Texture2D

	var w: int = 256
	var h: int = 80
	var img: Image = Image.create(w, h, true, Image.FORMAT_RGBA8)
	# 乌木大漆底板
	for y: int in range(h):
		var grain: float = 0.92 + 0.08 * sin(float(y) * 0.85)
		for x: int in range(w):
			img.set_pixel(x, y, Color(0.11 * grain, 0.09 * grain, 0.08 * grain, 1.0))

	var gilt: Color = Color(0.80, 0.66, 0.36, 1.0)
	var gilt_dim: Color = Color(0.56, 0.45, 0.24, 1.0)
	# 双层错金边线与四角回纹包角
	img.fill_rect(Rect2i(3, 3, w - 6, 2), gilt)
	img.fill_rect(Rect2i(3, h - 5, w - 6, 2), gilt)
	img.fill_rect(Rect2i(3, 3, 2, h - 6), gilt)
	img.fill_rect(Rect2i(w - 5, 3, 2, h - 6), gilt)
	img.fill_rect(Rect2i(8, 8, w - 16, 1), gilt_dim)
	img.fill_rect(Rect2i(8, h - 9, w - 16, 1), gilt_dim)

	# 左侧朱砂印章
	img.fill_rect(Rect2i(18, 26, 14, 28), Color(0.68, 0.20, 0.16, 0.95))
	img.fill_rect(Rect2i(21, 30, 8, 2), Color(0.90, 0.84, 0.74, 0.88))
	img.fill_rect(Rect2i(21, 39, 8, 2), Color(0.90, 0.84, 0.74, 0.88))
	img.fill_rect(Rect2i(24, 30, 2, 18), Color(0.90, 0.84, 0.74, 0.88))

	# 四字端庄泥金楷隶书笔意骨架（济世药庐 / 听雨茶寮 / 青岚剑祠）
	var gx_list: Array[float] = [66.0, 114.0, 162.0, 210.0]
	for gi: int in range(4):
		var cx: float = gx_list[gi]
		var cy: float = 40.0
		if kind == "yaolu":
			if gi == 0: # 济
				_draw_capsule_seg(img, Vector2(cx - 14.0, cy - 12.0), Vector2(cx - 11.0, cy - 7.0), 1.8, 1.4, gilt)
				_draw_capsule_seg(img, Vector2(cx - 15.0, cy - 1.0), Vector2(cx - 11.0, cy + 4.0), 1.8, 1.4, gilt)
				_draw_capsule_seg(img, Vector2(cx - 14.0, cy + 15.0), Vector2(cx - 10.0, cy + 7.0), 1.9, 1.3, gilt)
				_draw_capsule_seg(img, Vector2(cx - 5.0, cy - 12.0), Vector2(cx + 14.0, cy - 12.0), 1.9, 2.0, gilt)
				_draw_capsule_seg(img, Vector2(cx + 4.0, cy - 16.0), Vector2(cx + 4.0, cy - 12.0), 2.0, 1.8, gilt)
				_draw_capsule_seg(img, Vector2(cx + 10.0, cy - 11.0), Vector2(cx - 6.0, cy + 3.0), 1.8, 1.3, gilt)
				_draw_capsule_seg(img, Vector2(cx - 3.0, cy - 9.0), Vector2(cx + 15.0, cy + 3.0), 1.6, 2.1, gilt)
				_draw_capsule_seg(img, Vector2(cx - 2.0, cy + 3.0), Vector2(cx - 4.0, cy + 16.0), 1.8, 1.4, gilt)
				_draw_capsule_seg(img, Vector2(cx + 9.0, cy + 2.0), Vector2(cx + 9.0, cy + 16.0), 1.9, 1.8, gilt)
			elif gi == 1: # 世
				_draw_capsule_seg(img, Vector2(cx - 16.0, cy - 3.0), Vector2(cx + 16.0, cy - 4.0), 2.0, 2.2, gilt)
				_draw_capsule_seg(img, Vector2(cx, cy - 15.0), Vector2(cx, cy + 7.0), 2.0, 1.8, gilt)
				_draw_capsule_seg(img, Vector2(cx + 10.0, cy - 14.0), Vector2(cx + 9.0, cy + 7.0), 2.0, 1.8, gilt)
				_draw_capsule_seg(img, Vector2(cx, cy + 7.0), Vector2(cx + 10.0, cy + 7.0), 1.7, 1.7, gilt)
				_draw_capsule_seg(img, Vector2(cx - 10.0, cy - 13.0), Vector2(cx - 10.0, cy + 14.0), 2.0, 1.9, gilt)
				_draw_capsule_seg(img, Vector2(cx - 10.0, cy + 14.0), Vector2(cx + 14.0, cy + 14.0), 2.9 * 0.65, 2.2, gilt)
			elif gi == 2: # 药
				_draw_capsule_seg(img, Vector2(cx - 14.0, cy - 13.0), Vector2(cx + 14.0, cy - 13.0), 1.9, 2.0, gilt)
				_draw_capsule_seg(img, Vector2(cx - 6.0, cy - 17.0), Vector2(cx - 6.0, cy - 9.0), 1.8, 1.6, gilt)
				_draw_capsule_seg(img, Vector2(cx + 6.0, cy - 17.0), Vector2(cx + 6.0, cy - 9.0), 1.8, 1.6, gilt)
				_draw_capsule_seg(img, Vector2(cx - 6.0, cy - 6.0), Vector2(cx - 13.0, cy + 3.0), 1.8, 1.5, gilt)
				_draw_capsule_seg(img, Vector2(cx - 13.0, cy + 3.0), Vector2(cx - 3.0, cy + 3.0), 1.6, 1.6, gilt)
				_draw_capsule_seg(img, Vector2(cx - 13.0, cy + 12.0), Vector2(cx - 2.0, cy + 10.0), 1.8, 1.5, gilt)
				_draw_capsule_seg(img, Vector2(cx + 4.0, cy - 6.0), Vector2(cx + 13.0, cy - 6.0), 1.8, 1.8, gilt)
				_draw_capsule_seg(img, Vector2(cx + 13.0, cy - 6.0), Vector2(cx + 11.0, cy + 15.0), 1.9, 1.7, gilt)
				_draw_capsule_seg(img, Vector2(cx + 3.0, cy + 4.0), Vector2(cx + 8.0, cy + 8.0), 1.7, 1.4, gilt)
			else: # 庐
				_draw_capsule_seg(img, Vector2(cx, cy - 17.0), Vector2(cx + 1.0, cy - 13.0), 2.1, 1.8, gilt)
				_draw_capsule_seg(img, Vector2(cx - 13.0, cy - 12.0), Vector2(cx + 15.0, cy - 12.0), 2.0, 2.1, gilt)
				_draw_capsule_seg(img, Vector2(cx - 12.0, cy - 12.0), Vector2(cx - 15.0, cy + 15.0), 2.0, 1.4, gilt)
				_draw_capsule_seg(img, Vector2(cx - 4.0, cy - 4.0), Vector2(cx + 12.0, cy - 4.0), 1.8, 1.8, gilt)
				_draw_capsule_seg(img, Vector2(cx + 12.0, cy - 4.0), Vector2(cx + 12.0, cy + 4.0), 1.8, 1.8, gilt)
				_draw_capsule_seg(img, Vector2(cx - 4.0, cy + 4.0), Vector2(cx + 12.0, cy + 4.0), 1.8, 1.8, gilt)
				_draw_capsule_seg(img, Vector2(cx - 4.0, cy - 4.0), Vector2(cx - 7.0, cy + 16.0), 1.9, 1.3, gilt)
		elif kind == "teahouse":
			if gi == 0: # 听
				_draw_capsule_seg(img, Vector2(cx - 14.0, cy - 9.0), Vector2(cx - 6.0, cy - 9.0), 1.8, 1.8, gilt)
				_draw_capsule_seg(img, Vector2(cx - 14.0, cy - 9.0), Vector2(cx - 14.0, cy + 6.0), 1.8, 1.8, gilt)
				_draw_capsule_seg(img, Vector2(cx - 6.0, cy - 9.0), Vector2(cx - 6.0, cy + 6.0), 1.8, 1.8, gilt)
				_draw_capsule_seg(img, Vector2(cx - 14.0, cy + 6.0), Vector2(cx - 6.0, cy + 6.0), 1.8, 1.8, gilt)
				_draw_capsule_seg(img, Vector2(cx + 11.0, cy - 15.0), Vector2(cx - 1.0, cy - 10.0), 1.9, 1.6, gilt)
				_draw_capsule_seg(img, Vector2(cx - 1.0, cy - 10.0), Vector2(cx - 3.0, cy + 14.0), 1.8, 1.3, gilt)
				_draw_capsule_seg(img, Vector2(cx - 1.0, cy - 2.0), Vector2(cx + 15.0, cy - 2.0), 1.8, 1.9, gilt)
				_draw_capsule_seg(img, Vector2(cx + 8.0, cy - 2.0), Vector2(cx + 8.0, cy + 16.0), 1.9, 1.8, gilt)
			elif gi == 1: # 雨
				_draw_capsule_seg(img, Vector2(cx - 13.0, cy - 14.0), Vector2(cx + 13.0, cy - 14.0), 2.0, 2.0, gilt)
				_draw_capsule_seg(img, Vector2(cx - 14.0, cy - 6.0), Vector2(cx + 14.0, cy - 6.0), 1.9, 1.9, gilt)
				_draw_capsule_seg(img, Vector2(cx - 14.0, cy - 6.0), Vector2(cx - 14.0, cy + 14.0), 1.9, 1.8, gilt)
				_draw_capsule_seg(img, Vector2(cx + 14.0, cy - 6.0), Vector2(cx + 14.0, cy + 14.0), 1.9, 1.8, gilt)
				_draw_capsule_seg(img, Vector2(cx, cy - 14.0), Vector2(cx, cy + 14.0), 1.9, 1.8, gilt)
				for dy_r: float in [0.0, 7.0]:
					_draw_capsule_seg(img, Vector2(cx - 8.0, cy + dy_r), Vector2(cx - 5.0, cy + dy_r + 3.0), 1.5, 1.3, gilt)
					_draw_capsule_seg(img, Vector2(cx + 5.0, cy + dy_r), Vector2(cx + 8.0, cy + dy_r + 3.0), 1.5, 1.3, gilt)
			elif gi == 2: # 茶
				_draw_capsule_seg(img, Vector2(cx - 14.0, cy - 13.0), Vector2(cx + 14.0, cy - 13.0), 1.9, 1.9, gilt)
				_draw_capsule_seg(img, Vector2(cx - 6.0, cy - 17.0), Vector2(cx - 6.0, cy - 9.0), 1.7, 1.6, gilt)
				_draw_capsule_seg(img, Vector2(cx + 6.0, cy - 17.0), Vector2(cx + 6.0, cy - 9.0), 1.7, 1.6, gilt)
				_draw_capsule_seg(img, Vector2(cx, cy - 8.0), Vector2(cx - 15.0, cy + 3.0), 1.9, 1.4, gilt)
				_draw_capsule_seg(img, Vector2(cx, cy - 8.0), Vector2(cx + 15.0, cy + 3.0), 1.8, 2.0, gilt)
				_draw_capsule_seg(img, Vector2(cx - 9.0, cy + 4.0), Vector2(cx + 9.0, cy + 4.0), 1.8, 1.8, gilt)
				_draw_capsule_seg(img, Vector2(cx, cy - 1.0), Vector2(cx, cy + 16.0), 1.9, 1.8, gilt)
			else: # 寮
				_draw_capsule_seg(img, Vector2(cx, cy - 17.0), Vector2(cx, cy - 13.0), 2.0, 1.8, gilt)
				_draw_capsule_seg(img, Vector2(cx - 14.0, cy - 12.0), Vector2(cx + 14.0, cy - 12.0), 1.9, 1.9, gilt)
				_draw_capsule_seg(img, Vector2(cx - 11.0, cy - 5.0), Vector2(cx + 11.0, cy - 5.0), 1.7, 1.7, gilt)
				_draw_capsule_seg(img, Vector2(cx, cy - 9.0), Vector2(cx - 14.0, cy + 4.0), 1.8, 1.3, gilt)
				_draw_capsule_seg(img, Vector2(cx, cy - 9.0), Vector2(cx + 14.0, cy + 4.0), 1.8, 1.9, gilt)
				_draw_capsule_seg(img, Vector2(cx - 6.0, cy + 2.0), Vector2(cx + 6.0, cy + 2.0), 1.7, 1.7, gilt)
				_draw_capsule_seg(img, Vector2(cx, cy + 2.0), Vector2(cx, cy + 16.0), 1.9, 1.7, gilt)
		else: # shanmiao: 青岚剑祠
			_draw_capsule_seg(img, Vector2(cx - 12.0, cy - 12.0), Vector2(cx + 12.0, cy - 12.0), 1.9, 2.0, gilt)
			_draw_capsule_seg(img, Vector2(cx, cy - 16.0), Vector2(cx, cy + 15.0), 1.9, 1.8, gilt)
			_draw_capsule_seg(img, Vector2(cx - 9.0, cy - 2.0), Vector2(cx + 9.0, cy - 2.0), 1.7, 1.8, gilt)
			_draw_capsule_seg(img, Vector2(cx - 13.0, cy + 9.0), Vector2(cx + 13.0, cy + 9.0), 1.9, 2.0, gilt)

	img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_tex_cache[ckey] = tex
	return tex


## ==================== 6. 宋明水墨飞白剑气笔触贴图 (256x128) ====================
## R = 核心锋刃白光权重, G = 矿物剑芒中层权重, B = 水墨飞白干笔肌理, A = 总体不透明度

static func get_ink_slash_tex() -> Texture2D:
	if is_headless():
		return null
	if _tex_cache.has("ink_slash_brush"):
		return _tex_cache["ink_slash_brush"] as Texture2D

	var w: int = 256
	var h: int = 128
	var img: Image = Image.create(w, h, true, Image.FORMAT_RGBA8)
	for y: int in range(h):
		var v: float = float(y) / float(h - 1) # 0 = 内圈拖尾墨韵, 1 = 外弧锋刃极光
		for x: int in range(w):
			var u: float = float(x) / float(w - 1) # 0 = 剑尾飞白, 1 = 剑尖破风锋首
			var head_taper: float = smoothstep(0.0, 0.22, u) * smoothstep(1.0, 0.90, u)
			# 多重干笔飞白丝缕（模拟狼毫疾掠宣纸留白与剑气裂纹）
			var bristle1: float = 0.5 + 0.5 * sin(v * 58.0 + sin(u * 14.0) * 1.6)
			var bristle2: float = 0.5 + 0.5 * cos(v * 112.0 - u * 9.5)
			var dry_brush: float = clampf(bristle1 * 0.62 + bristle2 * 0.38, 0.0, 1.0)
			var feibai_mask: float = smoothstep(0.42 - u * 0.28, 0.85, dry_brush + v * 0.36)

			var razor_edge: float = smoothstep(0.76, 0.96, v) * smoothstep(1.0, 0.95, v) * smoothstep(0.18, 0.72, u)
			var mid_body: float = smoothstep(0.24, 0.82, v) * smoothstep(1.0, 0.92, v) * feibai_mask
			var ink_wake: float = smoothstep(0.06, 0.52, v) * (1.0 - smoothstep(0.62, 0.92, v)) * feibai_mask * (1.0 - u * 0.35)
			var alpha: float = clampf((razor_edge * 1.15 + mid_body * 0.85 + ink_wake * 0.68) * head_taper, 0.0, 1.0)
			img.set_pixel(x, y, Color(clampf(razor_edge, 0.0, 1.0), clampf(mid_body, 0.0, 1.0), clampf(ink_wake, 0.0, 1.0), alpha))

	img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_tex_cache["ink_slash_brush"] = tex
	return tex

