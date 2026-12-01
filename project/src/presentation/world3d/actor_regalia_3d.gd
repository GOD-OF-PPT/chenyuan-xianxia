class_name ActorRegaliaBuilder3D
extends RefCounted
## Unit 7 (TA-04 / AB-09): 角色冠冕、发型步摇、银髯傩面、断玉剑匣、采药背篓、垂褶披风蓑衣与菱形双刃神兵精工单元
## 严格保证每个独立几何面片内部 COLOR.a (v_tag) 100% 恒定：
## - 0.30 (TAG_MATTE): 乌木、竹篾、皮革、老藤、棕叶
## - 0.62 (TAG_HAIR): 乌发云鬟、耆老银髯
## - 0.75 (TAG_SILK): 绫罗披风、朱红剑穗、束发飘带
## - 0.86 (TAG_METAL): 寒铁菱刃、错金兽吞、青玉冠簪、温润药葫
## - 0.99 (TAG_GLOW): 七星剑脉、紫晶法杖核、傩面灵瞳

const TAG_MATTE: float = 0.30
const TAG_HAIR: float = 0.62
const TAG_SILK: float = 0.75
const TAG_METAL: float = 0.86
const TAG_GLOW: float = 0.99

const COL_EBONY: Color = Color(0.11, 0.14, 0.16, TAG_MATTE)
const COL_EBONY_WARM: Color = Color(0.22, 0.15, 0.11, TAG_MATTE)
const COL_LEATHER: Color = Color(0.32, 0.21, 0.14, TAG_MATTE)
const COL_BAMBOO_WEAVE: Color = Color(0.54, 0.46, 0.31, TAG_MATTE)
const COL_BAMBOO_HOOP: Color = Color(0.30, 0.23, 0.15, TAG_MATTE)
const COL_GILT: Color = Color(0.76, 0.60, 0.28, TAG_METAL)
const COL_GILT_DARK: Color = Color(0.52, 0.40, 0.18, TAG_METAL)
const COL_STEEL_BRIGHT: Color = Color(0.80, 0.85, 0.87, TAG_METAL)
const COL_STEEL_MID: Color = Color(0.58, 0.65, 0.69, TAG_METAL)
const COL_JADE_METAL: Color = Color(0.42, 0.70, 0.66, TAG_METAL)
const COL_JADE_GLOW: Color = Color(0.40, 0.78, 0.72, TAG_GLOW)
const COL_AMETHYST_GLOW: Color = Color(0.66, 0.40, 0.76, TAG_GLOW)
const COL_TASSEL_RED: Color = Color(0.72, 0.21, 0.18, TAG_SILK)

static var _regalia_mesh_cache: Dictionary = {}


## 发射真正菱形四斜面双刃剑身（6 点横截面 + 锋利收尖，彻底告别扁长方体木条剑！）
static func _add_diamond_blade_to_st(
	st: SurfaceTool,
	z_start: float,
	z_tip: float,
	half_w: float,
	half_thick: float,
	col_edge: Color,
	col_spine: Color,
	curve_up: float = 0.0
) -> void:
	var segs: int = 5
	for i: int in range(segs):
		var t0: float = float(i) / float(segs)
		var t1: float = float(i + 1) / float(segs)
		var z0: float = lerpf(z_start, z_tip, t0)
		var z1: float = lerpf(z_start, z_tip, t1)
		var taper0: float = 1.0 - pow(maxf(0.0, (t0 - 0.65) / 0.35), 1.45)
		var taper1: float = 1.0 - pow(maxf(0.0, (t1 - 0.65) / 0.35), 1.45)
		taper1 = maxf(0.02, taper1)
		var y0: float = curve_up * t0 * t0
		var y1: float = curve_up * t1 * t1

		var l0: Vector3 = Vector3(-half_w * taper0, y0, z0)
		var r0: Vector3 = Vector3(half_w * taper0, y0, z0)
		var u0: Vector3 = Vector3(0.0, y0 + half_thick * taper0, z0)
		var d0: Vector3 = Vector3(0.0, y0 - half_thick * taper0, z0)

		var l1: Vector3 = Vector3(-half_w * taper1, y1, z1)
		var r1: Vector3 = Vector3(half_w * taper1, y1, z1)
		var u1: Vector3 = Vector3(0.0, y1 + half_thick * taper1, z1)
		var d1: Vector3 = Vector3(0.0, y1 - half_thick * taper1, z1)

		var nu_l: Vector3 = Vector3(-0.35, 0.93, 0.0).normalized()
		var nu_r: Vector3 = Vector3(0.35, 0.93, 0.0).normalized()
		var nd_l: Vector3 = Vector3(-0.35, -0.93, 0.0).normalized()
		var nd_r: Vector3 = Vector3(0.35, -0.93, 0.0).normalized()

		# 上左斜面、上右斜面、下左斜面、下右斜面（UV.x=0.5 精确对齐剑脊血槽亮线！）
		ProceduralMeshLib3D.emit_oriented_tri(st, l0, u0, u1, Vector2(0.0, t0), Vector2(0.5, t0), Vector2(0.5, t1), nu_l, nu_l, nu_l, col_edge, col_spine, col_spine)
		ProceduralMeshLib3D.emit_oriented_tri(st, l0, u1, l1, Vector2(0.0, t0), Vector2(0.5, t1), Vector2(0.0, t1), nu_l, nu_l, nu_l, col_edge, col_spine, col_edge)
		ProceduralMeshLib3D.emit_oriented_tri(st, u0, r0, r1, Vector2(0.5, t0), Vector2(1.0, t0), Vector2(1.0, t1), nu_r, nu_r, nu_r, col_spine, col_edge, col_edge)
		ProceduralMeshLib3D.emit_oriented_tri(st, u0, r1, u1, Vector2(0.5, t0), Vector2(1.0, t1), Vector2(0.5, t1), nu_r, nu_r, nu_r, col_spine, col_edge, col_spine)

		ProceduralMeshLib3D.emit_oriented_tri(st, u0 * 0.0 + d0, l0, l1, Vector2(0.5, t0), Vector2(0.0, t0), Vector2(0.0, t1), nd_l, nd_l, nd_l, col_spine, col_edge, col_edge)
		ProceduralMeshLib3D.emit_oriented_tri(st, d0, l1, d1, Vector2(0.5, t0), Vector2(0.0, t1), Vector2(0.5, t1), nd_l, nd_l, nd_l, col_spine, col_edge, col_spine)
		ProceduralMeshLib3D.emit_oriented_tri(st, r0, d0, d1, Vector2(1.0, t0), Vector2(0.5, t0), Vector2(0.5, t1), nd_r, nd_r, nd_r, col_edge, col_spine, col_spine)
		ProceduralMeshLib3D.emit_oriented_tri(st, r0, d1, r1, Vector2(1.0, t0), Vector2(0.5, t1), Vector2(1.0, t1), nd_r, nd_r, nd_r, col_edge, col_spine, col_edge)


## ==================== 1. 右手/左手精锻名剑、双刀、巫杖、老藤拐与青玉药葫 ====================

static func get_weapon_mesh_and_tip(sw_style: String, is_offhand: bool = false) -> Dictionary:
	var ckey: String = "wpn_%s_%d" % [sw_style, 1 if is_offhand else 0]
	if _regalia_mesh_cache.has(ckey):
		return _regalia_mesh_cache[ckey] as Dictionary

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip_pos: Vector3 = Vector3(0.0, 0.0, 0.85)

	if sw_style == "qingfeng" or sw_style == "broadsword":
		var is_broad: bool = (sw_style == "broadsword")
		var blade_len: float = 1.16 if is_broad else 1.08
		var hw: float = 0.046 if is_broad else 0.028
		var ht: float = 0.015 if is_broad else 0.010
		var spine_c: Color = COL_GILT if is_broad else COL_JADE_METAL
		var tassel_c: Color = Color(0.76, 0.56, 0.22, TAG_SILK) if is_broad else COL_TASSEL_RED

		# 1) 镂空玉环/八棱金锤剑首 + 双股流苏剑穗
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.0, -0.21), Vector3(0.0, 0.0, -0.175), 0.026, 0.018, 8, COL_GILT, spine_c)
		for ts: float in [-1.0, 1.0]:
			SongBotanyBuilder3D.add_bezier_branch_to_st(
				st,
				Vector3(0.0, 0.0, -0.21),
				Vector3(ts * 0.025, -0.08, -0.24),
				Vector3(ts * 0.038, -0.18, -0.26),
				0.009, 0.004, 6, 3, tassel_c, tassel_c.darkened(0.18)
			)
		# 2) 菱格缠缑乌木剑柄 + 中段束金环
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.0, -0.175), Vector3(0.0, 0.0, 0.01), 0.015, 0.018, 8, COL_EBONY, COL_LEATHER)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.0, -0.09), Vector3(0.0, 0.0, -0.07), 0.020, 0.020, 8, COL_GILT, COL_GILT, false)
		# 3) 如意云头/兽吞双翼护手剑格（上扬弧翼，绝非死板方块！）
		SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 0.0, 0.026), Vector3(hw * 2.4, 0.034, 0.036), COL_GILT)
		for gs: float in [-1.0, 1.0]:
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(
				st,
				Vector3(gs * hw * 0.9, 0.0, 0.024),
				Vector3(gs * hw * 2.35, 0.012, 0.052),
				0.018, 0.007, 6, COL_GILT, spine_c
			)
		SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 0.0, 0.056), Vector3(hw * 1.45, 0.024, 0.042), spine_c)
		# 4) 真正菱形双刃寒铁剑身 + 中脊翠玉/鎏金剑脉
		_add_diamond_blade_to_st(st, 0.05, blade_len, hw, ht, COL_STEEL_BRIGHT, spine_c, 0.0)
		tip_pos = Vector3(0.0, 0.0, blade_len)

	elif sw_style == "twin_blades":
		# 竹林散修柳叶弯刀（微弯弧刃 + 圆盘铜刀镡 + 刀首铁环红绸）
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.0, -0.15), Vector3(0.0, 0.0, 0.01), 0.015, 0.017, 8, COL_EBONY, COL_LEATHER)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.0, 0.01), Vector3(0.0, 0.0, 0.028), 0.052, 0.048, 10, COL_GILT_DARK, COL_GILT)
		_add_diamond_blade_to_st(st, 0.025, 0.78, 0.030, 0.009, COL_STEEL_BRIGHT, COL_STEEL_MID, 0.055)
		SongBotanyBuilder3D.add_bezier_branch_to_st(st, Vector3(0.0, 0.0, -0.15), Vector3(0.02, -0.07, -0.18), Vector3(0.03, -0.14, -0.20), 0.008, 0.004, 5, 3, COL_TASSEL_RED, COL_TASSEL_RED)
		tip_pos = Vector3(0.0, 0.05, 0.78)

	elif sw_style == "shaman_staff":
		# 百越瘴巫盘虺古藤杖 + 悬浮六棱紫晶瘴核 + 双铜铃
		SongBotanyBuilder3D.add_bezier_branch_to_st(st, Vector3(0.0, -0.62, -0.02), Vector3(0.02, 0.12, 0.02), Vector3(-0.02, 0.76, 0.05), 0.026, 0.034, 8, 5, COL_EBONY_WARM, COL_BAMBOO_HOOP)
		SongBotanyBuilder3D.add_bezier_branch_to_st(st, Vector3(-0.02, 0.76, 0.05), Vector3(-0.14, 0.94, 0.08), Vector3(0.02, 1.12, 0.07), 0.032, 0.012, 7, 5, COL_BAMBOO_HOOP, COL_EBONY_WARM)
		SongBotanyBuilder3D.add_bezier_branch_to_st(st, Vector3(-0.02, 0.76, 0.05), Vector3(0.12, 0.90, 0.04), Vector3(0.05, 1.04, 0.06), 0.024, 0.010, 7, 4, COL_BAMBOO_HOOP, COL_EBONY_WARM)
		# 悬浮六棱双锥紫晶核
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.84, 0.06), Vector3(0.0, 0.96, 0.06), 0.01, 0.056, 6, COL_AMETHYST_GLOW.darkened(0.2), COL_AMETHYST_GLOW, false)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.96, 0.06), Vector3(0.0, 1.08, 0.06), 0.056, 0.01, 6, COL_AMETHYST_GLOW, COL_AMETHYST_GLOW.lightened(0.1), false)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(-0.10, 0.82, 0.08), Vector3(-0.10, 0.87, 0.08), 0.022, 0.012, 8, COL_GILT, COL_GILT_DARK)
		tip_pos = Vector3(0.0, 0.98, 0.08)

	elif sw_style == "herb_vial":
		# 车削 14 段温润青玉双肚药葫芦 + 错金塞盖 + 朱红双穗
		var g_prof: Array[Vector2] = [
			Vector2(0.008, -0.215),
			Vector2(0.038, -0.185),
			Vector2(0.040, -0.145),
			Vector2(0.015, -0.108),
			Vector2(0.027, -0.075),
			Vector2(0.012, -0.042),
		]
		var j_dark: Color = COL_JADE_METAL.darkened(0.15)
		var j_lit: Color = COL_JADE_METAL.lightened(0.08)
		SongPropsBuilder3D.add_lathe_profile_to_st(st, Vector3(0.0, 0.0, 0.02), g_prof, 14, [j_dark, COL_JADE_METAL, j_lit, j_dark, j_lit, COL_JADE_METAL])
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, -0.042, 0.02), Vector3(0.0, -0.018, 0.02), 0.011, 0.008, 8, COL_GILT, COL_GILT)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, -0.112, 0.02), Vector3(0.0, -0.102, 0.02), 0.018, 0.018, 8, COL_TASSEL_RED, COL_TASSEL_RED, false)
		SongBotanyBuilder3D.add_bezier_branch_to_st(st, Vector3(0.015, -0.108, 0.02), Vector3(0.035, -0.15, 0.03), Vector3(0.042, -0.21, 0.03), 0.006, 0.003, 5, 3, COL_TASSEL_RED, COL_TASSEL_RED)
		tip_pos = Vector3(0.0, -0.12, 0.06)

	elif sw_style == "wood_cane":
		# 耆老蟠螭曲首老藤杖 + 悬杖小葫芦
		SongBotanyBuilder3D.add_bezier_branch_to_st(st, Vector3(0.0, -0.84, 0.03), Vector3(0.01, -0.30, 0.04), Vector3(0.0, 0.16, 0.04), 0.020, 0.030, 8, 5, COL_EBONY_WARM, COL_LEATHER)
		SongBotanyBuilder3D.add_bezier_branch_to_st(st, Vector3(0.0, 0.16, 0.04), Vector3(0.0, 0.30, 0.12), Vector3(0.0, 0.22, 0.19), 0.030, 0.018, 8, 4, COL_LEATHER, COL_BAMBOO_WEAVE)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.12, 0.14), Vector3(0.0, 0.19, 0.14), 0.022, 0.012, 8, COL_GILT, COL_GILT_DARK)
		tip_pos = Vector3(0.0, 0.20, 0.15)

	var res: Dictionary = {"mesh": st.commit(), "tip": tip_pos}
	_regalia_mesh_cache[ckey] = res
	return res


## ==================== 2. 背负器物细工（断玉七星剑匣 / 江南五味药篓 / 垂褶云肩披风 / 三叠棕叶蓑衣） ====================

static func get_back_regalia_mesh(back_kind: String) -> ArrayMesh:
	var ckey: String = "back_" + back_kind
	if _regalia_mesh_cache.has(ckey):
		return _regalia_mesh_cache[ckey] as ArrayMesh

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	if back_kind == "sword_box":
		# 八棱错金乌木【断玉剑匣】：匣身 + 错金云雷上下包角 + 中束双铜箍 + 嵌青玉七星剑脉 + 匣顶探出双剑吞口剑柄与剑穗 + 斜挎胸前皮绶带！
		SongArchBuilder3D.add_upright_box(st, Vector3(-0.02, 0.02, -0.172), Vector3(0.185, 0.78, 0.088), COL_EBONY)
		SongArchBuilder3D.add_upright_box(st, Vector3(-0.02, 0.02, -0.172), Vector3(0.145, 0.81, 0.104), COL_EBONY_WARM)
		# 上下错金包角与两道束匣铜箍
		for by: float in [0.39, 0.16, -0.12, -0.35]:
			var bh: float = 0.055 if absf(by) > 0.30 else 0.028
			SongArchBuilder3D.add_upright_box(st, Vector3(-0.02, by, -0.172), Vector3(0.202, bh, 0.114), COL_GILT if absf(by) > 0.30 else COL_GILT_DARK)
		# 背面中央青玉七星剑槽与三颗发光星钉
		SongArchBuilder3D.add_upright_box(st, Vector3(-0.02, 0.02, -0.228), Vector3(0.042, 0.62, 0.016), COL_JADE_METAL)
		for sy: float in [-0.18, 0.02, 0.22]:
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(-0.02, sy, -0.232), Vector3(-0.02, sy, -0.244), 0.018, 0.012, 6, COL_JADE_GLOW, COL_JADE_GLOW)
		# 匣顶探出子母双剑剑柄与朱红剑穗
		for hx: float in [-0.055, 0.025]:
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(hx, 0.42, -0.172), Vector3(hx, 0.55, -0.172), 0.015, 0.014, 8, COL_LEATHER, COL_EBONY)
			SongArchBuilder3D.add_upright_box(st, Vector3(hx, 0.43, -0.172), Vector3(0.062, 0.022, 0.028), COL_GILT)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(hx, 0.55, -0.172), Vector3(hx, 0.575, -0.172), 0.020, 0.014, 8, COL_GILT, COL_JADE_METAL)
		SongBotanyBuilder3D.add_bezier_branch_to_st(st, Vector3(0.025, 0.57, -0.172), Vector3(0.07, 0.50, -0.21), Vector3(0.09, 0.38, -0.22), 0.008, 0.004, 5, 3, COL_TASSEL_RED, COL_TASSEL_RED)
		# 斜跨前胸皮质负剑绶带 + 胸前青铜圆护镜扣
		SongBotanyBuilder3D.add_bezier_branch_to_st(st, Vector3(-0.12, 0.22, -0.12), Vector3(-0.15, 0.14, 0.11), Vector3(0.12, -0.24, 0.12), 0.020, 0.020, 6, 4, COL_LEATHER, COL_LEATHER)
		SongBotanyBuilder3D.add_bezier_branch_to_st(st, Vector3(-0.12, 0.22, -0.12), Vector3(0.0, 0.0, -0.15), Vector3(0.12, -0.24, -0.11), 0.018, 0.018, 6, 3, COL_LEATHER, COL_LEATHER)

	elif back_kind == "herb_basket":
		# 江南竹编采药背篓：车削弧形竹篓 + 三道深色竹篾箍 + 双肩藤编背带 + 侧挂卷席 + 篓内五味仙草（赤芝/青木叶/白玉兰）！
		var b_prof: Array[Vector2] = [
			Vector2(0.095, -0.26),
			Vector2(0.132, -0.16),
			Vector2(0.145, -0.02),
			Vector2(0.158, 0.14),
			Vector2(0.168, 0.18),
		]
		var bw_dark: Color = COL_BAMBOO_WEAVE.darkened(0.16)
		SongPropsBuilder3D.add_lathe_profile_to_st(st, Vector3(0.0, 0.0, -0.205), b_prof, 14, [bw_dark, COL_BAMBOO_WEAVE, bw_dark.lightened(0.08), COL_BAMBOO_WEAVE, COL_BAMBOO_HOOP])
		for hy: float in [-0.16, 0.0, 0.17]:
			var hr: float = lerpf(0.136, 0.170, (hy + 0.16) / 0.33)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, hy - 0.014, -0.205), Vector3(0.0, hy + 0.014, -0.205), hr, hr, 14, COL_BAMBOO_HOOP, COL_BAMBOO_HOOP, false)
		# 双肩闭环藤编背篓带（贴合外肩绕腋下回扣竹篓，绝不穿出前胸衣襟）
		for sx: float in [-1.0, 1.0]:
			var s_top: Vector3 = Vector3(sx * 0.095, 0.15, -0.125)
			var s_shd: Vector3 = Vector3(sx * 0.162, 0.175, 0.015)
			var s_arm: Vector3 = Vector3(sx * 0.172, 0.015, 0.025)
			var s_bot: Vector3 = Vector3(sx * 0.125, -0.11, -0.130)
			SongBotanyBuilder3D.add_bezier_branch_to_st(st, s_top, Vector3(sx * 0.138, 0.205, -0.05), s_shd, 0.014, 0.013, 6, 4, COL_BAMBOO_HOOP, COL_LEATHER)
			SongBotanyBuilder3D.add_bezier_branch_to_st(st, s_shd, s_arm, s_bot, 0.013, 0.012, 6, 4, COL_LEATHER, COL_BAMBOO_HOOP)
		# 篓侧捆扎小竹筒卷轴
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.16, -0.14, -0.19), Vector3(0.17, 0.12, -0.19), 0.034, 0.034, 8, COL_BAMBOO_WEAVE, COL_BAMBOO_HOOP)
		# 篓口探出朱砂灵芝伞盖与翠绿药草嫩叶
		var herb_green: Color = Color(0.24, 0.50, 0.36, TAG_MATTE)
		var lingzhi_red: Color = Color(0.68, 0.24, 0.18, TAG_MATTE)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(-0.04, 0.15, -0.20), Vector3(-0.06, 0.25, -0.22), 0.016, 0.012, 6, COL_BAMBOO_WEAVE, COL_BAMBOO_WEAVE)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(-0.06, 0.24, -0.22), Vector3(-0.06, 0.275, -0.22), 0.068, 0.018, 10, lingzhi_red, Color(0.82, 0.64, 0.34, TAG_MATTE))
		for hi: int in range(5):
			var ha: float = float(hi) / 5.0 * TAU + 0.3
			var h_base: Vector3 = Vector3(0.03 + cos(ha) * 0.04, 0.15, -0.20 + sin(ha) * 0.04)
			var h_tip: Vector3 = h_base + Vector3(cos(ha) * 0.11, 0.16, sin(ha) * 0.09)
			SongBotanyBuilder3D.add_bezier_branch_to_st(st, h_base, h_base.lerp(h_tip, 0.5) + Vector3(0.0, 0.05, 0.0), h_tip, 0.022, 0.004, 5, 3, herb_green.darkened(0.18), herb_green.lightened(0.12))

	elif back_kind == "cape":
		# 裴照·如意云肩流金垂褶披风（连续 10x6 波浪丝绸曲面，绝无方块拼接台阶！）
		var cols_u: int = 10
		var rows_v: int = 6
		var silk_main: Color = Color(0.75, 0.71, 0.62, TAG_SILK)
		var silk_hem: Color = Color(0.70, 0.54, 0.26, TAG_SILK)
		# 双肩如意错金云肩披挂护扣
		for sx_c: float in [-1.0, 1.0]:
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(sx_c * 0.155, 0.09, -0.02), Vector3(sx_c * 0.165, 0.115, -0.02), 0.052, 0.036, 8, COL_GILT_DARK, COL_GILT)
		var grid_p: Array[Array] = []
		for iv: int in range(rows_v + 1):
			var v: float = float(iv) / float(rows_v)
			var row_pts: Array[Vector3] = []
			var half_w: float = lerpf(0.175, 0.31, pow(v, 0.85))
			var y_c: float = lerpf(0.09, -0.72, v)
			var z_base: float = -0.115 - 0.11 * pow(v, 1.35)
			for iu: int in range(cols_u + 1):
				var u: float = float(iu) / float(cols_u)
				var x_n: float = (u - 0.5) * 2.0
				var pleat: float = sin(x_n * PI * 3.0) * 0.018 * v
				var arch_z: float = -cos(x_n * PI * 0.5) * 0.032
				row_pts.append(Vector3(x_n * half_w, y_c, z_base + arch_z + pleat))
			grid_p.append(row_pts)
		for iv: int in range(rows_v):
			var c_row: Color = silk_hem if iv == rows_v - 1 else silk_main
			var v0: float = float(iv) / float(rows_v)
			var v1: float = float(iv + 1) / float(rows_v)
			for iu: int in range(cols_u):
				var u0: float = float(iu) / float(cols_u)
				var u1: float = float(iu + 1) / float(cols_u)
				var p00: Vector3 = (grid_p[iv] as Array)[iu] as Vector3
				var p10: Vector3 = (grid_p[iv] as Array)[iu + 1] as Vector3
				var p01: Vector3 = (grid_p[iv + 1] as Array)[iu] as Vector3
				var p11: Vector3 = (grid_p[iv + 1] as Array)[iu + 1] as Vector3
				var n_f: Vector3 = (p10 - p00).cross(p01 - p00).normalized()
				if n_f.z > 0.0:
					n_f = -n_f
				ProceduralMeshLib3D.emit_oriented_tri(st, p00, p10, p11, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), n_f, n_f, n_f, c_row, c_row, c_row)
				ProceduralMeshLib3D.emit_oriented_tri(st, p00, p11, p01, Vector2(u0, v0), Vector2(u1, v1), Vector2(u0, v1), n_f, n_f, n_f, c_row, c_row, c_row)
				ProceduralMeshLib3D.emit_oriented_tri(st, p10, p00, p01, Vector2(u1, v0), Vector2(u0, v0), Vector2(u0, v1), -n_f, -n_f, -n_f, c_row.darkened(0.12), c_row.darkened(0.12), c_row.darkened(0.12))
				ProceduralMeshLib3D.emit_oriented_tri(st, p10, p01, p11, Vector2(u1, v0), Vector2(u0, v1), Vector2(u1, v1), -n_f, -n_f, -n_f, c_row.darkened(0.12), c_row.darkened(0.12), c_row.darkened(0.12))

	elif back_kind == "straw_cape":
		# 竹林匪修·三叠棕榈烟雨蓑衣（披肩棕叶领 + 三层鱼鳞叠铺蓑草扇面）
		var palm_dark: Color = Color(0.32, 0.26, 0.17, TAG_MATTE)
		var palm_mid: Color = Color(0.42, 0.35, 0.23, TAG_MATTE)
		for tier_i: int in range(3):
			var y_top: float = 0.10 - float(tier_i) * 0.20
			var y_bot: float = y_top - 0.25
			var r_top: float = 0.16 + float(tier_i) * 0.03
			var r_bot: float = 0.25 + float(tier_i) * 0.04
			var c_t: Color = palm_dark if (tier_i % 2 == 0) else palm_mid
			for seg_s: int in range(10):
				var a0: float = PI * 0.62 + float(seg_s) / 10.0 * PI * 0.76
				var a1: float = PI * 0.62 + float(seg_s + 1) / 10.0 * PI * 0.76
				var p00: Vector3 = Vector3(sin(a0) * r_top, y_top, cos(a0) * r_top * 0.85 - 0.03)
				var p10: Vector3 = Vector3(sin(a1) * r_top, y_top, cos(a1) * r_top * 0.85 - 0.03)
				var p01: Vector3 = Vector3(sin(a0) * r_bot, y_bot, cos(a0) * r_bot * 0.90 - 0.05)
				var p11: Vector3 = Vector3(sin(a1) * r_bot, y_bot, cos(a1) * r_bot * 0.90 - 0.05)
				var n_s: Vector3 = Vector3(sin((a0 + a1) * 0.5), 0.25, cos((a0 + a1) * 0.5)).normalized()
				ProceduralMeshLib3D.emit_oriented_tri(st, p00, p10, p11, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), n_s, n_s, n_s, c_t, c_t, c_t.lightened(0.06))
				ProceduralMeshLib3D.emit_oriented_tri(st, p00, p11, p01, Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0), n_s, n_s, n_s, c_t, c_t.lightened(0.06), c_t.lightened(0.06))

	var mesh: ArrayMesh = st.commit()
	_regalia_mesh_cache[ckey] = mesh
	return mesh


## ==================== 3. 头部冠冕、云鬟步摇、竹骨斗笠、东坡方巾、耆老银髯与百越傩面 ====================

static func get_head_ornament_mesh(p_id: String, hat_kind: String, raw_crown: Color, raw_hair: Color) -> ArrayMesh:
	var ckey: String = "head_%s_%s" % [p_id, hat_kind]
	if _regalia_mesh_cache.has(ckey):
		return _regalia_mesh_cache[ckey] as ArrayMesh

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var crown_metal: Color = Color(raw_crown.r, raw_crown.g, raw_crown.b, TAG_METAL)
	var hair_silk: Color = Color(raw_hair.r, raw_hair.g, raw_hair.b, TAG_HAIR)

	if hat_kind == "bamboo_hat":
		# 江南弧顶竹篾斗笠：三阶抛物曲锥面 + 竹篾压边圈 + 8 根放射竹骨肋 + 颌下系绳
		var prof_h: Array[Vector2] = [
			Vector2(0.37, 0.13),
			Vector2(0.26, 0.21),
			Vector2(0.13, 0.29),
			Vector2(0.015, 0.35),
		]
		var c_hat_d: Color = COL_BAMBOO_WEAVE.darkened(0.18)
		var c_hat_l: Color = COL_BAMBOO_WEAVE
		SongPropsBuilder3D.add_lathe_profile_to_st(st, Vector3.ZERO, prof_h, 18, [COL_BAMBOO_HOOP, c_hat_l, c_hat_d, COL_BAMBOO_HOOP])
		# 笠沿加厚竹篾箍与 8 根放射竹筋
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.122, 0.0), Vector3(0.0, 0.138, 0.0), 0.375, 0.370, 18, COL_BAMBOO_HOOP, COL_BAMBOO_HOOP, false)
		for ri: int in range(8):
			var ra: float = float(ri) / 8.0 * TAU
			SongBotanyBuilder3D.add_bezier_branch_to_st(
				st,
				Vector3(0.0, 0.348, 0.0),
				Vector3(cos(ra) * 0.19, 0.255, sin(ra) * 0.19),
				Vector3(cos(ra) * 0.368, 0.132, sin(ra) * 0.368),
				0.008, 0.006, 5, 3, COL_BAMBOO_HOOP, COL_BAMBOO_HOOP
			)

	elif hat_kind == "scholar_cap":
		# 宋明儒雅八棱【东坡方巾】：完整包裹顶髻（local_y 0.155..0.362）+ 折角阶梯巾顶 + 额前青玉帽正 + 脑后双飘带
		var cap_col: Color = Color(0.15, 0.20, 0.22, TAG_SILK)
		var cap_trim: Color = Color(0.24, 0.31, 0.34, TAG_SILK)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.152, -0.006), Vector3(0.0, 0.238, -0.008), 0.118, 0.114, 8, cap_trim, cap_col)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.235, -0.012), Vector3(0.0, 0.352, -0.016), 0.104, 0.092, 8, cap_col, cap_col.lightened(0.08))
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.352, -0.016), Vector3(0.0, 0.368, -0.016), 0.090, 0.052, 8, cap_col.lightened(0.08), cap_trim)
		# 额前温润白玉帽正与金镶边
		SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 0.192, 0.112), Vector3(0.040, 0.040, 0.012), COL_GILT)
		SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 0.192, 0.116), Vector3(0.028, 0.028, 0.014), COL_JADE_METAL)
		for sx: float in [-1.0, 1.0]:
			SongBotanyBuilder3D.add_bezier_branch_to_st(st, Vector3(sx * 0.048, 0.16, -0.112), Vector3(sx * 0.068, 0.04, -0.142), Vector3(sx * 0.078, -0.10, -0.162), 0.016, 0.008, 5, 3, cap_col, cap_col)

	elif hat_kind == "shaman_mask":
		# 百越巫傩弧面木雕兽面具 + 发光紫晶双瞳 + 弯曲双骨角 + 三翎雉羽冠
		var wood_mask: Color = Color(0.34, 0.22, 0.15, TAG_MATTE)
		var cinnabar_paint: Color = Color(0.68, 0.22, 0.18, TAG_MATTE)
		for mi: int in range(4):
			var a0: float = lerpf(-0.62, 0.62, float(mi) / 4.0)
			var a1: float = lerpf(-0.62, 0.62, float(mi + 1) / 4.0)
			var p_tl: Vector3 = Vector3(sin(a0) * 0.115, 0.22, cos(a0) * 0.125 + 0.02)
			var p_tr: Vector3 = Vector3(sin(a1) * 0.115, 0.22, cos(a1) * 0.125 + 0.02)
			var p_br: Vector3 = Vector3(sin(a1) * 0.095, 0.01, cos(a1) * 0.115 + 0.02)
			var p_bl: Vector3 = Vector3(sin(a0) * 0.095, 0.01, cos(a0) * 0.115 + 0.02)
			SongArchBuilder3D.add_upright_quad(st, p_tl, p_tr, p_br, p_bl, wood_mask if (mi == 1 or mi == 2) else cinnabar_paint)
		# 发光巫瞳与獠牙、双弯角、三根长翎
		for sx_m: float in [-1.0, 1.0]:
			SongArchBuilder3D.add_upright_box(st, Vector3(sx_m * 0.042, 0.135, 0.142), Vector3(0.032, 0.016, 0.014), COL_AMETHYST_GLOW)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(sx_m * 0.045, 0.03, 0.125), Vector3(sx_m * 0.055, 0.075, 0.145), 0.012, 0.003, 5, Color(0.84, 0.80, 0.72, TAG_MATTE), Color(0.84, 0.80, 0.72, TAG_MATTE))
			SongBotanyBuilder3D.add_bezier_branch_to_st(
				st,
				Vector3(sx_m * 0.075, 0.21, 0.08),
				Vector3(sx_m * 0.18, 0.32, 0.05),
				Vector3(sx_m * 0.14, 0.46, -0.02),
				0.026, 0.006, 7, 4, COL_EBONY_WARM, Color(0.78, 0.74, 0.64, TAG_MATTE)
			)
		for fi: int in [-1, 0, 1]:
			var fx: float = float(fi) * 0.055
			SongBotanyBuilder3D.add_bezier_branch_to_st(st, Vector3(fx, 0.23, 0.04), Vector3(fx * 1.6, 0.42, -0.04), Vector3(fx * 2.1, 0.56, -0.16), 0.014, 0.003, 5, 4, cinnabar_paint, COL_AMETHYST_GLOW)

	elif hat_kind == "chignon":
		# 沈清禾·宋制双垂云鬟 + 碧玉莲花发冠 + 双侧翠玉珠花步摇（温婉医仙气质！）
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.225, -0.015), Vector3(0.0, 0.275, -0.015), 0.054, 0.046, 12, COL_JADE_METAL, COL_GILT)
		for sx_h: float in [-1.0, 1.0]:
			# 两侧弧形垂云发鬟环
			SongBotanyBuilder3D.add_bezier_branch_to_st(
				st,
				Vector3(sx_h * 0.065, 0.20, -0.02),
				Vector3(sx_h * 0.135, 0.15, -0.01),
				Vector3(sx_h * 0.095, 0.07, -0.03),
				0.026, 0.020, 8, 4, hair_silk, hair_silk
			)
			# 鬓边翠玉花簪与垂珠步摇
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(sx_h * 0.04, 0.245, -0.01), Vector3(sx_h * 0.145, 0.265, 0.02), 0.008, 0.004, 6, COL_GILT, COL_JADE_METAL)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(sx_h * 0.14, 0.18, 0.02), Vector3(sx_h * 0.14, 0.26, 0.02), 0.006, 0.010, 6, COL_JADE_GLOW, COL_GILT)

	elif p_id == "npc_elder":
		# 听雨镇耆老：褐色包髻幅巾（严密包裹顶髻 0.155..0.358）+ 颌下三缕飘逸银髯与唇上八字白须！
		var cloth_cap: Color = Color(0.42, 0.34, 0.24, TAG_SILK)
		var cloth_band: Color = Color(0.30, 0.24, 0.17, TAG_SILK)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.155, -0.008), Vector3(0.0, 0.255, -0.012), 0.116, 0.102, 12, cloth_band, cloth_cap)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.250, -0.016), Vector3(0.0, 0.358, -0.018), 0.082, 0.048, 10, cloth_cap, cloth_cap.darkened(0.10))
		var beard_c: Color = Color(0.82, 0.82, 0.80, TAG_HAIR)
		# 下颌尖（local_y = -0.008）垂下中央主银髯 + 左右两绺长须 + 唇上八字胡（local_y = 0.044，绝不遮嘴！）
		SongBotanyBuilder3D.add_bezier_branch_to_st(st, Vector3(0.0, -0.008, 0.094), Vector3(0.0, -0.12, 0.108), Vector3(0.0, -0.26, 0.095), 0.024, 0.005, 7, 4, beard_c, beard_c)
		for sx_b: float in [-1.0, 1.0]:
			SongBotanyBuilder3D.add_bezier_branch_to_st(st, Vector3(sx_b * 0.012, 0.044, 0.106), Vector3(sx_b * 0.046, 0.032, 0.100), Vector3(sx_b * 0.068, -0.008, 0.088), 0.009, 0.003, 5, 3, beard_c, beard_c)
			SongBotanyBuilder3D.add_bezier_branch_to_st(st, Vector3(sx_b * 0.028, -0.005, 0.090), Vector3(sx_b * 0.042, -0.10, 0.098), Vector3(sx_b * 0.035, -0.20, 0.090), 0.015, 0.004, 6, 3, beard_c, beard_c)

	else:
		# 顾长青（莲瓣青玉道冠 + 横贯碧玉簪）/ 裴照（错金双翼紫金武冠 + 金簪）
		var is_pei: bool = (p_id == "pei_zhao")
		var main_c: Color = COL_GILT if is_pei else COL_JADE_METAL
		var rim_c: Color = COL_GILT_DARK if is_pei else COL_GILT
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.22, -0.018), Vector3(0.0, 0.285, -0.018), 0.056, 0.048, 12, rim_c, main_c)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.285, -0.018), Vector3(0.0, 0.315, -0.018), 0.052, 0.032, 12, main_c, crown_metal)
		# 冠前嵌玉/金额饰 + 横贯长簪
		SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 0.255, 0.036), Vector3(0.028, 0.042, 0.016), COL_JADE_GLOW if not is_pei else COL_GILT)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(-0.14, 0.26, -0.018), Vector3(0.15, 0.26, -0.018), 0.011, 0.004, 8, main_c, rim_c)

	var mesh: ArrayMesh = st.commit()
	_regalia_mesh_cache[ckey] = mesh
	return mesh


## ==================== 4. 剑修腰间精雕剑鞘与双鱼玉佩 ====================

static func get_waist_scabbard_mesh(sw_style: String) -> ArrayMesh:
	var ckey: String = "scabbard_" + sw_style
	if _regalia_mesh_cache.has(ckey):
		return _regalia_mesh_cache[ckey] as ArrayMesh

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var is_broad: bool = (sw_style == "broadsword")
	var body_c: Color = Color(0.24, 0.17, 0.12, TAG_MATTE) if is_broad else COL_EBONY
	var fit_c: Color = COL_GILT if is_broad else COL_JADE_METAL
	var sx_sc: float = -0.215 if is_broad else -0.168

	# 八棱乌木/檀木鞘身 + 鞘口吞口金箍 + 中段挂剑双铜环 + 鞘尾云纹镖头
	SongArchBuilder3D.add_upright_box(st, Vector3(sx_sc, -0.36, -0.02), Vector3(0.028, 0.044, 0.86), body_c)
	for fz: float in [0.39, 0.14, -0.08, -0.43]:
		var flen: float = 0.065 if absf(fz) > 0.30 else 0.032
		SongArchBuilder3D.add_upright_box(st, Vector3(sx_sc, -0.36, fz), Vector3(0.036, 0.052, flen), COL_GILT if absf(fz) < 0.30 else fit_c)

	var mesh: ArrayMesh = st.commit()
	_regalia_mesh_cache[ckey] = mesh
	return mesh
