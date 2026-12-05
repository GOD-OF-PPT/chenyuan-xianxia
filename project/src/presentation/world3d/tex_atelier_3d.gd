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


## ==================== 保覆盖率 Alpha Mipmap 加载器（AB-12 / TA-07） ====================
## 读取离线 EDT 颜色外扩（RGB Color-Dilated）的 512×512 植物透贴，逐级重缩放 Mipmap Alpha 通道，
## 确保镜头拉远或缩小时树叶、竹叶、柳丝覆盖率恒定，绝不断线、变稀或泛黑/白毛边！

static func _load_coverage_preserving_foliage_tex(cache_key: String, res_path: String, alpha_ref: float = 0.38) -> Texture2D:
	if is_headless():
		return null
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key] as Texture2D
	if not ResourceLoader.exists(res_path):
		return null
	var src_tex: Texture2D = load(res_path) as Texture2D
	if src_tex == null:
		return null
	var img: Image = src_tex.get_image()
	if img == null:
		return null
	if img.is_compressed():
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()

	var w0: int = img.get_width()
	var h0: int = img.get_height()
	var mip_cnt: int = img.get_mipmap_count()
	var data: PackedByteArray = img.get_data()
	var thresh_u8: int = int(round(alpha_ref * 255.0))

	# 计算 Mip 0 基准覆盖率（采样步长 2 极速统计）
	var m0_end: int = img.get_mipmap_offset(1) if mip_cnt >= 1 else data.size()
	var pass0: int = 0
	var tot0: int = 0
	var idx0: int = 3
	while idx0 < m0_end:
		tot0 += 1
		if data[idx0] >= thresh_u8:
			pass0 += 1
		idx0 += 8
	var target_cov: float = float(pass0) / float(maxi(1, tot0))

	# 逐级二分求解 Alpha 增益 k，使各级 Mipmap 在剪裁阈值处的叶片覆盖率与 Mip 0 一致
	for m: int in range(1, mip_cnt + 1):
		var off_s: int = img.get_mipmap_offset(m)
		var off_e: int = img.get_mipmap_offset(m + 1) if m < mip_cnt else data.size()
		var n_px: int = (off_e - off_s) >> 2
		if n_px <= 0:
			continue
		var lo_k: float = 1.0
		var hi_k: float = 2.65
		for _it: int in range(7):
			var mid_k: float = (lo_k + hi_k) * 0.5
			var req_a: int = int(ceil(float(thresh_u8) / mid_k))
			var hit: int = 0
			var p_i: int = off_s + 3
			while p_i < off_e:
				if data[p_i] >= req_a:
					hit += 1
				p_i += 4
			var cov_m: float = float(hit) / float(n_px)
			if cov_m < target_cov:
				lo_k = mid_k
			else:
				hi_k = mid_k
		var best_k: float = (lo_k + hi_k) * 0.5
		var w_i: int = off_s + 3
		while w_i < off_e:
			data[w_i] = mini(255, int(round(float(data[w_i]) * best_k)))
			w_i += 4

	var out_img: Image = Image.create_from_data(w0, h0, true, Image.FORMAT_RGBA8, data)
	var out_tex: ImageTexture = ImageTexture.create_from_image(out_img)
	_tex_cache[cache_key] = out_tex
	return out_tex


## ==================== 1. 古樟团簇枝叶透贴图 (512x512 保覆盖率 Mipmap) ====================

static func get_camphor_foliage_tex() -> Texture2D:
	return _load_coverage_preserving_foliage_tex("camphor_foliage_512", "res://assets/world_3d/tex_foliage_camphor_512.png", 0.38)


## ==================== 2. 江南烟雨垂柳丝绦透贴图 (512x512 保覆盖率 Mipmap) ====================

static func get_willow_frond_tex() -> Texture2D:
	return _load_coverage_preserving_foliage_tex("willow_frond_512", "res://assets/world_3d/tex_foliage_willow_512.png", 0.36)


## ==================== 3. 潇湘修竹个字叶簇透贴图 (512x512 保覆盖率 Mipmap) ====================

static func get_bamboo_sprig_tex() -> Texture2D:
	return _load_coverage_preserving_foliage_tex("bamboo_sprig_512", "res://assets/world_3d/tex_foliage_bamboo_512.png", 0.38)


## ==================== 4. 武侠人物五官神态 UV 贴图 (512x512 超精工笔版) ====================
## 头部骨相曲面 UV 约定：UV.x = 0.5 为正面鼻梁中轴，UV.y = 0.0 头顶，UV.y = 0.48 眼轴，UV.y = 1.0 下颌底

static func get_wuxia_face_tex(profile_key: String, skin_base: Color, brow_style: String = "sword") -> Texture2D:
	if is_headless():
		return null
	var ckey: String = "face_v070_512_" + profile_key
	if _tex_cache.has(ckey):
		return _tex_cache[ckey] as Texture2D

	var sz: int = 512
	var img: Image = Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	var warm_cheek: Color = skin_base.lerp(Color(0.88, 0.52, 0.46), 0.22)
	var jaw_shade: Color = skin_base.darkened(0.10)
	var s: float = float(sz) / 256.0

	# 温润羊脂白玉瓷肌底色 + 颧颊绯晕 + 眼窝与下颌柔影
	for y: int in range(sz):
		var v: float = float(y) / float(sz - 1)
		for x: int in range(sz):
			var u: float = float(x) / float(sz - 1)
			var side_d: float = absf(u - 0.5) * 2.0
			var c: Color = skin_base.lerp(jaw_shade, clampf(pow(side_d, 1.48) * 0.48 + maxf(0.0, v - 0.75) * 1.02, 0.0, 0.68))
			var d_l_cheek: float = Vector2((u - 0.35) * 1.25, v - 0.58).length()
			var d_r_cheek: float = Vector2((u - 0.65) * 1.25, v - 0.58).length()
			var blush: float = clampf(1.0 - minf(d_l_cheek, d_r_cheek) / 0.14, 0.0, 1.0)
			c = c.lerp(warm_cheek, blush * (0.54 if brow_style == "willow" else 0.20))
			img.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0))

	var brow_col: Color = Color(0.08, 0.09, 0.11, 0.99)
	if brow_style == "elder":
		brow_col = Color(0.82, 0.81, 0.78, 0.99)

	# 1) 宋画工笔分丝折锋剑眉（主墨骨 + 眉头 5 根斜立细毫 + 眉梢入鬓飞白锋尖，黄金上庭 y ≈ 110）
	var brow_tilt: float = -12.5 if brow_style == "sword" else (-3.2 if brow_style == "willow" else 3.0)
	var b_thick: float = (2.8 if brow_style != "willow" else 1.9) * s
	for side_b: int in [-1, 1]:
		var sb: float = float(side_b)
		var bx0: float = (128.0 + sb * 13.5) * s
		var bx1: float = (128.0 + sb * 35.5) * s
		var bx2: float = (128.0 + sb * 56.5) * s
		var by0: float = 112.5 * s
		var by1: float = (108.5 + brow_tilt * 0.55) * s
		var by2: float = (111.5 + brow_tilt) * s
		_draw_capsule_seg(img, Vector2(bx0, by0), Vector2(bx1, by1), b_thick * 0.86, b_thick, brow_col)
		_draw_capsule_seg(img, Vector2(bx1, by1), Vector2(bx2, by2), b_thick * 0.92, 0.55 * s, brow_col)
		for hi: int in range(5):
			var ht: float = float(hi) / 4.0
			var hx: float = lerpf(bx0 - sb * 1.2 * s, bx0 + sb * 7.8 * s, ht)
			var hy: float = lerpf(by0 + 1.6 * s, by0 + 0.3 * s, ht)
			_draw_capsule_seg(img, Vector2(hx, hy), Vector2(hx + sb * 3.0 * s, hy - 3.8 * s), 0.55 * s, 0.22 * s, Color(brow_col.r, brow_col.g, brow_col.b, 0.82))

	# 2) 512px 宝玉级放射虹膜修长瑞凤双眸（眼轴黄金中位 cy = 138.5 * s，开阔有神！）
	var iris_top: Color = Color(0.08, 0.15, 0.21, 1.0)
	var iris_bot: Color = Color(0.38, 0.69, 0.67, 0.99)
	if profile_key == "shen_qinghe":
		iris_top = Color(0.11, 0.20, 0.17, 1.0)
		iris_bot = Color(0.38, 0.68, 0.54, 0.98)
	elif profile_key == "pei_zhao":
		iris_top = Color(0.24, 0.16, 0.09, 1.0)
		iris_bot = Color(0.76, 0.56, 0.24, 0.98)
	elif brow_style == "elder":
		iris_top = Color(0.18, 0.17, 0.16, 1.0)
		iris_bot = Color(0.44, 0.42, 0.38, 0.96)

	for side: int in [-1, 1]:
		var sd: float = float(side)
		var cx: float = (128.0 + sd * 27.5) * s
		var cy: float = 138.5 * s
		# 双眼皮清秀深褶线
		_draw_capsule_seg(img, Vector2(cx - sd * 11.2 * s, cy - 10.2 * s), Vector2(cx + sd * 13.8 * s, cy - 8.8 * s), 0.72 * s, 0.52 * s, jaw_shade.darkened(0.30))
		# 澄澈修长眼白
		_draw_capsule_seg(img, Vector2(cx - 13.0 * s, cy + 0.8 * s), Vector2(cx + 13.0 * s, cy - 0.8 * s), 8.8 * s, 8.2 * s, Color(0.96, 0.96, 0.95, 0.99))
		_draw_capsule_seg(img, Vector2(cx - 11.5 * s, cy - 4.6 * s), Vector2(cx + 11.5 * s, cy - 5.0 * s), 3.2 * s, 3.0 * s, Color(0.83, 0.86, 0.89, 0.55))
		# 虹膜角膜缘 + 主体 + 宝石月牙 + 14道放射虹膜晶丝
		_draw_capsule_seg(img, Vector2(cx, cy - 0.6 * s), Vector2(cx, cy + 1.2 * s), 8.4 * s, 8.4 * s, iris_top.darkened(0.26))
		_draw_capsule_seg(img, Vector2(cx, cy - 0.5 * s), Vector2(cx, cy + 1.2 * s), 7.5 * s, 7.5 * s, iris_top)
		_draw_capsule_seg(img, Vector2(cx - 2.4 * s, cy + 3.1 * s), Vector2(cx + 2.4 * s, cy + 3.1 * s), 4.5 * s, 4.5 * s, iris_bot)
		for ri: int in range(14):
			var ra: float = float(ri) / 14.0 * TAU
			var r_dir: Vector2 = Vector2(cos(ra), sin(ra))
			var spk_c: Color = iris_bot.lightened(0.15) if sin(ra) > 0.0 else iris_top.lightened(0.18)
			_draw_capsule_seg(img, Vector2(cx, cy + 0.3 * s) + r_dir * (3.6 * s), Vector2(cx, cy + 0.3 * s) + r_dir * (7.1 * s), 0.45 * s, 0.25 * s, Color(spk_c.r, spk_c.g, spk_c.b, 0.68))
		# 深邃瞳仁 + 左上清亮主星光 + 右下反光点
		_draw_capsule_seg(img, Vector2(cx, cy - 0.2 * s), Vector2(cx, cy + 0.4 * s), 3.7 * s, 3.7 * s, Color(0.03, 0.04, 0.06, 1.0))
		_draw_capsule_seg(img, Vector2(cx - 3.1 * s, cy - 3.3 * s), Vector2(cx - 2.5 * s, cy - 2.7 * s), 2.5 * s, 2.2 * s, Color(1.0, 1.0, 1.0, 1.0))
		_draw_capsule_seg(img, Vector2(cx + 3.2 * s, cy + 3.3 * s), Vector2(cx + 3.2 * s, cy + 3.3 * s), 1.35 * s, 1.35 * s, Color(0.92, 0.98, 1.0, 0.95))
		# 泪阜点 + 浓墨飞梢上眼线 + 外眼角细睫 + 下睑卧蚕柔线
		var inner_x: float = cx - sd * 14.6 * s
		var outer_x: float = cx + sd * 18.2 * s
		_draw_capsule_seg(img, Vector2(inner_x + sd * 1.5 * s, cy + 2.0 * s), Vector2(inner_x + sd * 2.4 * s, cy + 1.6 * s), 1.2 * s, 1.0 * s, Color(0.76, 0.44, 0.42, 0.78))
		_draw_capsule_seg(img, Vector2(inner_x, cy + 2.4 * s), Vector2(cx, cy - 8.1 * s), 1.2 * s, 2.4 * s, Color(0.04, 0.05, 0.07, 1.0))
		_draw_capsule_seg(img, Vector2(cx, cy - 8.1 * s), Vector2(outer_x, cy - 5.2 * s), 2.4 * s, 0.82 * s, Color(0.04, 0.05, 0.07, 1.0))
		for li: int in range(3):
			var lx0: float = cx + sd * (9.5 + float(li) * 2.9) * s
			var ly0: float = cy - (6.4 - float(li) * 0.9) * s
			_draw_capsule_seg(img, Vector2(lx0, ly0), Vector2(lx0 + sd * 3.6 * s, ly0 - 2.5 * s), 0.55 * s, 0.22 * s, Color(0.05, 0.05, 0.07, 0.92))
		_draw_capsule_seg(img, Vector2(cx - 7.5 * s, cy + 8.9 * s), Vector2(cx + 8.0 * s, cy + 8.1 * s), 0.72 * s, 0.62 * s, jaw_shade.darkened(0.22))

	# 3) 挺拔山根侧影、高直鼻梁亮泽、悬胆鼻珠底影与双侧鼻翼沟 (y = 135 .. 182 * s)
	_draw_capsule_seg(img, Vector2(124.8 * s, 134.0 * s), Vector2(123.8 * s, 177.0 * s), 0.95 * s, 1.20 * s, jaw_shade.darkened(0.14))
	_draw_capsule_seg(img, Vector2(128.0 * s, 136.5 * s), Vector2(128.0 * s, 178.5 * s), 1.50 * s, 2.05 * s, skin_base.lightened(0.13))
	_draw_capsule_seg(img, Vector2(124.6 * s, 181.5 * s), Vector2(131.4 * s, 181.5 * s), 1.40 * s, 1.40 * s, jaw_shade.darkened(0.26))
	_draw_capsule_seg(img, Vector2(121.2 * s, 179.0 * s), Vector2(123.0 * s, 181.5 * s), 0.75 * s, 0.85 * s, jaw_shade.darkened(0.22))
	_draw_capsule_seg(img, Vector2(134.8 * s, 179.0 * s), Vector2(133.0 * s, 181.5 * s), 0.75 * s, 0.85 * s, jaw_shade.darkened(0.22))
	_draw_capsule_seg(img, Vector2(128.0 * s, 185.0 * s), Vector2(128.0 * s, 198.5 * s), 0.95 * s, 1.15 * s, jaw_shade.darkened(0.09))

	# 4) 角色专属气韵印记
	if profile_key == "shen_qinghe":
		var hd_c: Color = Color(0.78, 0.20, 0.18, 0.96)
		_draw_capsule_seg(img, Vector2(128.0 * s, 98.5 * s), Vector2(128.0 * s, 106.0 * s), 2.3 * s, 1.5 * s, hd_c)
		_draw_capsule_seg(img, Vector2(123.6 * s, 102.5 * s), Vector2(125.4 * s, 103.8 * s), 1.6 * s, 1.2 * s, hd_c)
		_draw_capsule_seg(img, Vector2(132.4 * s, 102.5 * s), Vector2(130.6 * s, 103.8 * s), 1.6 * s, 1.2 * s, hd_c)
	elif brow_style == "elder":
		var wr_c: Color = jaw_shade.darkened(0.16)
		_draw_capsule_seg(img, Vector2(108.0 * s, 178.0 * s), Vector2(102.0 * s, 204.0 * s), 1.0 * s, 0.7 * s, wr_c)
		_draw_capsule_seg(img, Vector2(148.0 * s, 178.0 * s), Vector2(154.0 * s, 204.0 * s), 1.0 * s, 0.7 * s, wr_c)
	elif profile_key == "bamboo_rogue" or profile_key == "enemy_rogue_cultivator":
		_draw_capsule_seg(img, Vector2(147.0 * s, 152.0 * s), Vector2(167.0 * s, 176.0 * s), 1.3 * s, 0.9 * s, Color(0.60, 0.28, 0.26, 0.85))

	# 5) 清隽少年薄双唇（黄金下庭 y = 207 .. 213 * s，距下巴尖恰留一指精致颏窝！）
	var lip_col: Color = Color(0.78, 0.34, 0.33, 0.95) if brow_style == "willow" else Color(0.65, 0.43, 0.40, 0.88)
	var seam_col: Color = lip_col.darkened(0.35)
	_draw_capsule_seg(img, Vector2(115.0 * s, 209.5 * s), Vector2(124.8 * s, 206.8 * s), 1.0 * s, 1.75 * s, lip_col)
	_draw_capsule_seg(img, Vector2(124.8 * s, 206.8 * s), Vector2(128.0 * s, 207.8 * s), 1.75 * s, 1.55 * s, lip_col)
	_draw_capsule_seg(img, Vector2(128.0 * s, 207.8 * s), Vector2(131.2 * s, 206.8 * s), 1.55 * s, 1.75 * s, lip_col)
	_draw_capsule_seg(img, Vector2(131.2 * s, 206.8 * s), Vector2(141.0 * s, 209.5 * s), 1.75 * s, 1.0 * s, lip_col)
	_draw_capsule_seg(img, Vector2(114.6 * s, 210.0 * s), Vector2(128.0 * s, 210.4 * s), 0.55 * s, 0.75 * s, seam_col)
	_draw_capsule_seg(img, Vector2(128.0 * s, 210.4 * s), Vector2(141.4 * s, 210.0 * s), 0.75 * s, 0.55 * s, seam_col)
	_draw_capsule_seg(img, Vector2(119.5 * s, 212.5 * s), Vector2(136.5 * s, 212.5 * s), 1.75 * s, 1.75 * s, lip_col.lightened(0.08))
	_draw_capsule_seg(img, Vector2(125.5 * s, 212.2 * s), Vector2(130.5 * s, 212.2 * s), 0.90 * s, 0.90 * s, Color(0.96, 0.86, 0.84, 0.55))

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


## ==================== 7. 宋明云鹤菱格提花织锦与微凹凸丝纹贴图 (256x256 无缝平铺) ====================
## R = 祥云回纹提花亮丝权重, G = 斜纹丝绸经纬线, B/A = 切线空间微法线偏导 (dx, dy)

static func get_silk_brocade_tex() -> Texture2D:
	if is_headless():
		return null
	if _tex_cache.has("silk_brocade_v070"):
		return _tex_cache["silk_brocade_v070"] as Texture2D

	var sz: int = 256
	var img: Image = Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	var h_map: PackedFloat32Array = PackedFloat32Array()
	h_map.resize(sz * sz)

	for y: int in range(sz):
		var v: float = float(y) / float(sz)
		for x: int in range(sz):
			var u: float = float(x) / float(sz)
			# 1) 宋锦锁子纹（八达晕斜菱格底纹）
			var d1: float = absf(sin((u + v) * PI * 6.0))
			var d2: float = absf(sin((u - v) * PI * 6.0))
			var lattice: float = smoothstep(0.91, 0.99, d1) + smoothstep(0.91, 0.99, d2)
			# 2) 菱格中心如意祥云涡卷团花
			var cu: float = fposmod(u * 3.0 + (0.5 if int(floor(v * 3.0)) % 2 == 1 else 0.0), 1.0) - 0.5
			var cv: float = fposmod(v * 3.0, 1.0) - 0.5
			var r_c: float = sqrt(cu * cu + cv * cv)
			var ang_c: float = atan2(cv, cu)
			var cloud_ring: float = exp(-pow((r_c - 0.22 - 0.05 * cos(ang_c * 4.0)) * 22.0, 2.0))
			var cloud_core: float = exp(-pow(r_c * 16.0, 2.0))
			var motif: float = clampf(lattice * 0.42 + cloud_ring * 0.85 + cloud_core * 0.65, 0.0, 1.0)
			# 3) 细密桑蚕丝斜纹经纬
			var twill: float = 0.5 + 0.5 * sin((u * 96.0 + v * 48.0) * TAU)
			h_map[y * sz + x] = motif * 0.75 + twill * 0.25
			img.set_pixel(x, y, Color(motif, twill, 0.5, 0.5))

	for y: int in range(sz):
		var ym: int = (y - 1 + sz) % sz
		var yp: int = (y + 1) % sz
		for x: int in range(sz):
			var xm: int = (x - 1 + sz) % sz
			var xp: int = (x + 1) % sz
			var dx: float = (h_map[y * sz + xp] - h_map[y * sz + xm]) * 0.5
			var dy: float = (h_map[yp * sz + x] - h_map[ym * sz + x]) * 0.5
			var c_prev: Color = img.get_pixel(x, y)
			img.set_pixel(x, y, Color(c_prev.r, c_prev.g, clampf(0.5 + dx * 0.85, 0.0, 1.0), clampf(0.5 + dy * 0.85, 0.0, 1.0)))

	img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_tex_cache["silk_brocade_v070"] = tex
	return tex


