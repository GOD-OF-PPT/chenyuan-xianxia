class_name SongCavernBuilder3D
extends RefCounted
## Unit 10A (TA-04 / AB-09): 【苍木古窟】千年盘根灵脉巨木、六棱灵晶石笋簇、云纹青石阶、兽首青铜火盆、
## 紫黑瘴棘毒藤障、盘龙断龙机关石门、坐化剑修遗冢、三色仙草精模与【雾隐狼王·八角须弥镇妖古祭坛】单元

const TAG_GLOW: float = 0.99
const TAG_THATCH: float = 0.78
const TAG_TIMBER: float = 0.65
const TAG_MASONRY: float = 0.45
const TAG_BRONZE: float = 0.35
const TAG_SCULPT: float = 0.25
const TAG_FUPI_CLIFF: float = 0.15

const COL_ROOT_DARK: Color = Color(0.28, 0.22, 0.16, TAG_TIMBER)
const COL_ROOT_MID: Color = Color(0.40, 0.31, 0.22, TAG_TIMBER)
const COL_CAVE_SLATE: Color = Color(0.22, 0.28, 0.31, TAG_FUPI_CLIFF)
const COL_CAVE_SLATE_LIT: Color = Color(0.31, 0.38, 0.41, TAG_FUPI_CLIFF)
const COL_STONE_SCULPT: Color = Color(0.33, 0.39, 0.42, TAG_SCULPT)
const COL_STONE_SCULPT_DARK: Color = Color(0.21, 0.26, 0.29, TAG_SCULPT)
const COL_BRONZE_DARK: Color = Color(0.32, 0.24, 0.15, TAG_BRONZE)
const COL_BRONZE_GILT: Color = Color(0.68, 0.54, 0.26, TAG_BRONZE)
const COL_CYAN_GLOW: Color = Color(0.34, 0.78, 0.68, TAG_GLOW)
const COL_VIOLET_GLOW: Color = Color(0.62, 0.36, 0.74, TAG_GLOW)
const COL_EMBER_GLOW: Color = Color(0.88, 0.48, 0.20, TAG_GLOW)

static var _cave_mesh_cache: Dictionary = {}


## ==================== 1. 千年盘根灵脉巨木柱（5 股绞合曲根 + 发光青木灵脉 + 树舌灵芝 + 幽光垂藤） ====================

static func spawn_ancient_banyan_cave_root(parent: Node3D, node_name: String, pos_3d: Vector3, seed_val: int) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	parent.add_child(root)
	if DisplayServer.get_name() == "headless":
		return root

	var rkey: String = "banyan_root_%d" % (seed_val % 5)
	var rmesh: ArrayMesh = null
	if _cave_mesh_cache.has(rkey):
		rmesh = _cave_mesh_cache[rkey] as ArrayMesh
	else:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = seed_val
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		# 5 股绞合张扬上升的千年古榕盘根（宽展抓地根爪 + 拧麻花细腰 + 穹顶自然收尖分叉枝拱）
		for si: int in range(5):
			var a0: float = float(si) / 5.0 * TAU + rng.randf_range(-0.14, 0.14)
			var a_mid: float = a0 + 0.68
			var a_top: float = a0 + 1.32
			var p_floor: Vector3 = Vector3(cos(a0) * 1.72, -0.05, sin(a0) * 1.54)
			var p_waist: Vector3 = Vector3(cos(a_mid) * 0.56, 1.92, sin(a_mid) * 0.56)
			var p_ceil: Vector3 = Vector3(cos(a_top) * 1.56, 4.45, sin(a_top) * 1.42)
			SongBotanyBuilder3D.add_bezier_branch_to_st(st, p_floor, p_waist, p_ceil, 0.36, 0.055, 8, 9, COL_ROOT_DARK, COL_ROOT_MID)

			# 外延抓地盘爪副根
			var claw_out: Vector3 = Vector3(cos(a0 + 0.25) * 2.35, -0.04, sin(a0 + 0.25) * 2.10)
			var claw_mid: Vector3 = p_floor.lerp(claw_out, 0.5) + Vector3(0.0, 0.26, 0.0)
			SongBotanyBuilder3D.add_bezier_branch_to_st(st, p_floor + Vector3(0.0, 0.30, 0.0), claw_mid, claw_out, 0.17, 0.030, 6, 4, COL_ROOT_MID, COL_ROOT_DARK)

			# 沿主根外侧盘绕的深褐苍苔副藤（取代刺眼荧光条，对齐 Master B 沧桑盘根质感！）
			var out_f: Vector3 = Vector3(cos(a0), 0.0, sin(a0))
			var out_m: Vector3 = Vector3(cos(a_mid), 0.0, sin(a_mid))
			var out_t: Vector3 = Vector3(cos(a_top), 0.0, sin(a_top))
			if si % 2 == 0 or si == 1:
				var v_p0: Vector3 = p_floor + out_f * 0.24 + Vector3(0.0, 0.22, 0.0)
				var v_p1: Vector3 = p_waist + out_m * 0.28
				var v_p2: Vector3 = p_ceil * 0.82 + out_t * 0.14 - Vector3(0.0, 0.48, 0.0)
				SongBotanyBuilder3D.add_bezier_branch_to_st(st, v_p0, v_p1, v_p2, 0.068, 0.024, 6, 7, COL_ROOT_DARK, Color(0.24, 0.34, 0.25, TAG_TIMBER))

		# 树干外侧附生温润苍苔树舌灵芝
		for fi: int in range(4):
			var fa: float = float(fi) * 1.55 + 0.4
			var fy: float = 0.85 + float(fi) * 0.62
			var fp: Vector3 = Vector3(cos(fa) * 0.68, fy, sin(fa) * 0.68)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, fp, fp + Vector3(0.0, 0.075, 0.0), 0.24, 0.08, 9, COL_ROOT_DARK, Color(0.32, 0.44, 0.34, TAG_SCULPT))

		rmesh = st.commit()
		_cave_mesh_cache[rkey] = rmesh

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = rmesh
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	root.add_child(mi)
	SongArchBuilder3D.spawn_contact_shadow_disc_node(root, 2.35, 0.88, Vector3.ZERO)
	return root


## ==================== 2. 幽窟苍苔断崖怪石与盘根古木石笋（淘汰廉价粉紫霓虹尖刺，100% 对齐 Master B！） ====================

static func spawn_spirit_crystal_stalagmite(
	parent: Node3D,
	node_name: String,
	pos_3d: Vector3,
	scale_v: Vector3,
	seed_val: int
) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	parent.add_child(root)
	if DisplayServer.get_name() == "headless":
		return root

	var ckey: String = "stalag_%d_%.2f" % [seed_val % 6, scale_v.y]
	var smesh: ArrayMesh = null
	if _cave_mesh_cache.has(ckey):
		smesh = _cave_mesh_cache[ckey] as ArrayMesh
	else:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = seed_val
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		# 1) 四座高低错落的大斧劈皴苍苔洞窟怪石断岩
		SongMountainBuilder3D.add_fupi_rock_pillar_to_st(st, Vector3(0.0, -0.14, 0.0), 0.72 * scale_v.x, 0.64 * scale_v.z, 1.58 * scale_v.y, Vector2(0.08, -0.06), seed_val, true)
		SongMountainBuilder3D.add_fupi_rock_pillar_to_st(st, Vector3(-0.56 * scale_v.x, -0.14, 0.24), 0.48 * scale_v.x, 0.44 * scale_v.z, 1.06 * scale_v.y, Vector2(-0.12, 0.05), seed_val + 3, true)
		SongMountainBuilder3D.add_fupi_rock_pillar_to_st(st, Vector3(0.50 * scale_v.x, -0.14, 0.20), 0.44 * scale_v.x, 0.40 * scale_v.z, 0.84 * scale_v.y, Vector2(0.14, 0.04), seed_val + 7, true)

		# 2) 缠绕岩柱攀爬的苍劲古木根爪 + 岩隙偶露的温润微粒青玉矿苗（克制点缀，绝不刺眼！）
		for ri: int in range(3):
			var ra: float = float(ri) * TAU / 3.0 + rng.randf_range(-0.2, 0.2)
			var r_floor: Vector3 = Vector3(cos(ra) * 1.05 * scale_v.x, -0.04, sin(ra) * 0.96 * scale_v.z)
			var r_mid: Vector3 = Vector3(cos(ra + 0.45) * 0.54 * scale_v.x, 0.56 * scale_v.y, sin(ra + 0.45) * 0.50 * scale_v.z)
			var r_top: Vector3 = Vector3(cos(ra + 0.85) * 0.26 * scale_v.x, 1.24 * scale_v.y, sin(ra + 0.85) * 0.26 * scale_v.z)
			SongBotanyBuilder3D.add_bezier_branch_to_st(st, r_floor, r_mid, r_top, 0.14, 0.036, 6, 5, COL_ROOT_DARK, COL_ROOT_MID)

		if (seed_val % 2) == 0:
			var jade_c: Color = Color(0.32, 0.58, 0.48, TAG_GLOW)
			var jb: Vector3 = Vector3(0.18 * scale_v.x, 0.44 * scale_v.y, 0.28 * scale_v.z)
			var jt: Vector3 = jb + Vector3(0.10, 0.36 * scale_v.y, 0.08)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, jb, jt, 0.055, 0.008, 6, jade_c.darkened(0.28), jade_c, false)

		smesh = st.commit()
		_cave_mesh_cache[ckey] = smesh

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = smesh
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	root.add_child(mi)
	SongArchBuilder3D.spawn_contact_shadow_disc_node(root, 1.25 * maxf(scale_v.x, scale_v.z), 0.82, Vector3.ZERO)
	return root


## ==================== 3. 古窟云纹细錾青石阶与三足兽首青铜篝火盆 ====================

static func spawn_carved_cavern_staircase(
	parent: Node3D,
	node_name: String,
	pos_3d: Vector3,
	width: float,
	length: float,
	rise: float,
	rot_y: float = 0.0
) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	root.rotation.y = rot_y
	parent.add_child(root)
	if DisplayServer.get_name() == "headless":
		return root

	var skey: String = "cave_stairs_%.2f_%.2f_%.2f" % [width, length, rise]
	var smesh: ArrayMesh = null
	if _cave_mesh_cache.has(skey):
		smesh = _cave_mesh_cache[skey] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var steps: int = 8
		var hw: float = width * 0.5
		for i: int in range(steps):
			var t: float = float(i) / float(steps - 1)
			var zc: float = lerpf(-length * 0.5, length * 0.5, t)
			var yc: float = lerpf(rise, 0.04, t)
			var tread_d: float = (length / float(steps)) + 0.06
			SongArchBuilder3D.add_upright_box(st, Vector3(0.0, yc * 0.5, zc), Vector3(width - 0.24, yc, tread_d), COL_STONE_SCULPT if (i % 2 == 0) else COL_STONE_SCULPT.lightened(0.06), 0.0, Vector2.ONE, 0.90, 0.48)

		for sx: float in [-1.0, 1.0]:
			var rx: float = sx * (hw - 0.06)
			for i2: int in range(steps):
				var t2: float = float(i2) / float(steps - 1)
				var z2: float = lerpf(-length * 0.5, length * 0.5, t2)
				var y2: float = lerpf(rise, 0.04, t2) + 0.22
				SongArchBuilder3D.add_upright_box(st, Vector3(rx, y2 * 0.5, z2), Vector3(0.18, y2, (length / float(steps)) + 0.04), COL_STONE_SCULPT_DARK)
			for ep: Array in [[-length * 0.5, rise], [length * 0.5, 0.06]]:
				var ez: float = float(ep[0])
				var ey: float = float(ep[1])
				SongArchBuilder3D.add_upright_box(st, Vector3(rx, ey + 0.34, ez), Vector3(0.22, 0.68, 0.22), COL_STONE_SCULPT)
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(rx, ey + 0.68, ez), Vector3(rx, ey + 0.82, ez), 0.12, 0.04, 8, COL_STONE_SCULPT, Color(0.34, 0.56, 0.48, TAG_SCULPT))
		smesh = st.commit()
		_cave_mesh_cache[skey] = smesh

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = smesh
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	root.add_child(mi)
	SongArchBuilder3D.spawn_contact_shadow_skirt_node(root, Vector2(width + 0.16, length + 0.16), 0.42, Vector3.ZERO, 0.85)
	return root


static func spawn_bronze_beast_brazier(parent: Node3D, pos_3d: Vector3, node_name: String = "") -> MeshInstance3D:
	if DisplayServer.get_name() == "headless":
		return null
	var bmesh: ArrayMesh = null
	if _cave_mesh_cache.has("beast_brazier"):
		bmesh = _cave_mesh_cache["beast_brazier"] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3.ZERO, Vector3(0.0, 0.16, 0.0), 0.56, 0.48, 8, COL_STONE_SCULPT_DARK, COL_STONE_SCULPT)
		for li: int in range(3):
			var la: float = float(li) * TAU / 3.0 + 0.3
			SongBotanyBuilder3D.add_bezier_branch_to_st(
				st,
				Vector3(cos(la) * 0.36, 0.14, sin(la) * 0.36),
				Vector3(cos(la) * 0.42, 0.48, sin(la) * 0.42),
				Vector3(cos(la) * 0.26, 0.78, sin(la) * 0.26),
				0.06, 0.09, 7, 4, COL_BRONZE_GILT, COL_BRONZE_DARK
			)
		var b_prof: Array[Vector2] = [
			Vector2(0.12, 0.68),
			Vector2(0.42, 0.82),
			Vector2(0.54, 1.04),
			Vector2(0.58, 1.14),
			Vector2(0.48, 1.16),
		]
		SongPropsBuilder3D.add_lathe_profile_to_st(st, Vector3.ZERO, b_prof, 14, [COL_BRONZE_DARK, COL_BRONZE_DARK, COL_BRONZE_GILT, COL_BRONZE_GILT, COL_BRONZE_DARK])
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 1.06, 0.0), Vector3(0.0, 1.24, 0.0), 0.38, 0.22, 10, COL_EMBER_GLOW.darkened(0.18), COL_EMBER_GLOW)
		for fi: int in range(3):
			var fa: float = float(fi) * TAU / 3.0
			var fb: Vector3 = Vector3(cos(fa) * 0.10, 1.18, sin(fa) * 0.10)
			var ft: Vector3 = Vector3(cos(fa + 0.4) * 0.04, 1.48 - float(fi % 2) * 0.10, sin(fa + 0.4) * 0.04)
			SongBotanyBuilder3D.add_bezier_branch_to_st(st, fb, fb.lerp(ft, 0.5) + Vector3(0.04, 0.0, 0.0), ft, 0.11, 0.012, 7, 4, COL_EMBER_GLOW, Color(0.94, 0.72, 0.30, TAG_GLOW))
		bmesh = st.commit()
		_cave_mesh_cache["beast_brazier"] = bmesh

	var mi: MeshInstance3D = MeshInstance3D.new()
	if node_name != "":
		mi.name = node_name
	mi.position = pos_3d
	mi.mesh = bmesh
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	parent.add_child(mi)
	SongArchBuilder3D.spawn_contact_shadow_disc_node(mi, 0.85, 0.86, Vector3.ZERO)
	return mi


## ==================== 4. 首领战核心奇观：【雾隐狼王 · 八角须弥镇妖古祭坛】 ====================

static func spawn_wolf_sovereign_altar(parent: Node3D, pos_3d: Vector3) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "WolfKingStoneAltar3D"
	root.position = pos_3d
	parent.add_child(root)
	if DisplayServer.get_name() == "headless":
		return root

	var amesh: ArrayMesh = null
	if _cave_mesh_cache.has("wolf_sovereign_altar"):
		amesh = _cave_mesh_cache["wolf_sovereign_altar"] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		var warm_altar_stone: Color = Color(0.42, 0.42, 0.35, TAG_SCULPT)
		var warm_altar_dark: Color = Color(0.27, 0.28, 0.23, TAG_SCULPT)
		var cinnabar_carve: Color = Color(0.58, 0.25, 0.17, TAG_SCULPT)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, -0.14, 0.0), Vector3(0.0, 0.06, 0.0), 5.65, 5.42, 16, warm_altar_dark, warm_altar_stone)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.06, 0.0), Vector3(0.0, 0.16, 0.0), 5.18, 5.02, 16, warm_altar_stone, warm_altar_stone.lightened(0.06))

		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.158, 0.0), Vector3(0.0, 0.167, 0.0), 1.48, 1.46, 24, cinnabar_carve.darkened(0.15), cinnabar_carve)
		var ring_segs: int = 32
		for rad_pair: Array in [[4.32, 4.46], [1.72, 1.84]]:
			var r_in: float = float(rad_pair[0])
			var r_out: float = float(rad_pair[1])
			for s: int in range(ring_segs):
				var a0: float = float(s) / float(ring_segs) * TAU
				var a1: float = float(s + 1) / float(ring_segs) * TAU
				var p00: Vector3 = Vector3(cos(a0) * r_in, 0.168, sin(a0) * r_in)
				var p10: Vector3 = Vector3(cos(a1) * r_in, 0.168, sin(a1) * r_in)
				var p01: Vector3 = Vector3(cos(a0) * r_out, 0.168, sin(a0) * r_out)
				var p11: Vector3 = Vector3(cos(a1) * r_out, 0.168, sin(a1) * r_out)
				ProceduralMeshLib3D.emit_oriented_tri(st, p00, p01, p11, Vector2.ZERO, Vector2.UP, Vector2.ONE, Vector3.UP, Vector3.UP, Vector3.UP, cinnabar_carve, cinnabar_carve, cinnabar_carve)
				ProceduralMeshLib3D.emit_oriented_tri(st, p00, p11, p10, Vector2.ZERO, Vector2.ONE, Vector2.RIGHT, Vector3.UP, Vector3.UP, Vector3.UP, cinnabar_carve, cinnabar_carve, cinnabar_carve)

		var bagua_bits: Array[int] = [7, 3, 5, 1, 6, 2, 4, 0]
		for bi: int in range(8):
			var ba: float = float(bi) / 8.0 * TAU
			var radial: Vector3 = Vector3(cos(ba), 0.0, sin(ba))
			var tang: Vector3 = Vector3(-sin(ba), 0.0, cos(ba))
			var bits: int = bagua_bits[bi]
			for yao_i: int in range(3):
				var r_yao: float = 2.28 + float(yao_i) * 0.68
				var bar_len: float = 1.18 + float(yao_i) * 0.24
				var is_yang: bool = (((bits >> yao_i) & 1) == 1)
				if is_yang:
					SongArchBuilder3D.add_upright_box(st, radial * r_yao + Vector3(0.0, 0.166, 0.0), Vector3(bar_len, 0.012, 0.22), cinnabar_carve, -ba + PI * 0.5, Vector2.ONE, 0.92, 0.85)
				else:
					for half_s: float in [-1.0, 1.0]:
						var sub_c: Vector3 = radial * r_yao + tang * (half_s * bar_len * 0.28) + Vector3(0.0, 0.166, 0.0)
						SongArchBuilder3D.add_upright_box(st, sub_c, Vector3(bar_len * 0.40, 0.012, 0.22), cinnabar_carve, -ba + PI * 0.5, Vector2.ONE, 0.92, 0.85)

		var pillar_angs: Array[float] = [-1.15, -0.45, 0.35, 1.12, 1.95]
		for pi: int in range(pillar_angs.size()):
			var pa: float = pillar_angs[pi]
			var pp: Vector3 = Vector3(cos(pa) * 5.22, 0.04, sin(pa) * 5.22)
			var ph: float = 1.65 + float(pi % 3) * 0.52
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, pp, pp + Vector3(0.0, 0.32, 0.0), 0.46, 0.38, 8, warm_altar_dark, warm_altar_stone)
			SongMountainBuilder3D.add_fupi_rock_pillar_to_st(st, pp + Vector3(0.0, 0.28, 0.0), 0.32, 0.32, ph, Vector2(cos(pa) * 0.12, sin(pa) * 0.12), 300 + pi, true)
			var inward: Vector3 = -Vector3(cos(pa), 0.0, sin(pa)) * 0.31
			SongArchBuilder3D.add_upright_box(st, pp + inward + Vector3(0.0, 0.45 + ph * 0.42, 0.0), Vector3(0.06, ph * 0.58, 0.06), cinnabar_carve)

		amesh = st.commit()
		_cave_mesh_cache["wolf_sovereign_altar"] = amesh

	SongArchBuilder3D.spawn_contact_shadow_disc_node(root, 6.45, 0.92, Vector3.ZERO)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = amesh
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	root.add_child(mi)
	return root


## ==================== 5. 探索可交互精工微景观（瘴棘藤墙 / 断龙机关石门 / 坐化剑修遗骸 / 三色仙草 / 药铺柜台） ====================

static func populate_interactable_prop_3d(root_n: Node3D, kind: String) -> void:
	if kind == "chest_poxue":
		SongMountainBuilder3D.spawn_ornate_treasure_chest(root_n, "ChestPoxueMesh", Vector3.ZERO)
		return

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	if kind == "stall":
		SongPropsBuilder3D.build_peddler_stall_st(st)

	elif kind == "shop":
		# 济世药庐·百眼百草雕花乌木药柜 + 案台青瓷药罐 + 错金药秤与捣药铜臼
		SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 0.52, -0.05), Vector3(2.22, 1.04, 0.78), SongArchBuilder3D.COL_TIMBER_DARK)
		SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 1.07, -0.05), Vector3(2.36, 0.09, 0.90), SongArchBuilder3D.COL_TIMBER_WARM)
		SongPropsBuilder3D.add_wine_jar_to_st(st, Vector3(-0.72, 1.11, -0.06), 0.62)
		SongPropsBuilder3D.add_wine_jar_to_st(st, Vector3(-0.34, 1.11, -0.12), 0.48)
		# 黄铜捣药臼与药杵
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.48, 1.11, 0.02), Vector3(0.48, 1.28, 0.02), 0.09, 0.13, 10, COL_BRONZE_DARK, COL_BRONZE_GILT)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.48, 1.18, 0.02), Vector3(0.55, 1.40, 0.06), 0.022, 0.028, 6, COL_BRONZE_GILT, COL_BRONZE_GILT)

	elif kind == "burnt_pill_pickup" or kind == "alley_culprit":
		# 倾倒散落的竹编药篓与焦丹瓷瓶 / 巷尾暗藏黑布包裹与碎瓷
		var basket_c: Color = Color(0.48, 0.40, 0.26, TAG_THATCH) if kind != "alley_culprit" else Color(0.28, 0.24, 0.22, TAG_THATCH)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(-0.18, 0.16, 0.0), Vector3(0.24, 0.22, 0.08), 0.24, 0.28, 10, basket_c.darkened(0.18), basket_c)
		SongPropsBuilder3D.add_wine_jar_to_st(st, Vector3(0.32, 0.0, -0.18), 0.56)
		var pill_c: Color = Color(0.58, 0.36, 0.22, TAG_SCULPT) if kind != "alley_culprit" else Color(0.36, 0.26, 0.32, TAG_SCULPT)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.05, 0.04, 0.24), Vector3(0.05, 0.12, 0.24), 0.08, 0.04, 8, pill_c.darkened(0.20), pill_c)

	elif kind.begins_with("herb"):
		# 灵石苔藓底座 + 分瓣雕琢宋明矿物色仙草（青木七叶参 / 赤阳盛开火莲 / 沧桑赭紫古灵芝 — 严禁荧光紫刺！）
		SongMountainBuilder3D.add_fupi_rock_pillar_to_st(st, Vector3(0.0, -0.04, 0.0), 0.36, 0.32, 0.18, Vector2.ZERO, 77, true)
		var hcol: Color = Color(0.28, 0.48, 0.38, TAG_SCULPT)
		if kind == "herb_fire":
			hcol = Color(0.68, 0.38, 0.22, TAG_SCULPT)
		elif kind == "herb_corrupt":
			hcol = Color(0.42, 0.28, 0.32, TAG_SCULPT)
		var petal_n: int = 7 if kind == "herb_fire" else 5
		for hi: int in range(petal_n):
			var ha: float = float(hi) / float(petal_n) * TAU
			var p_mid: Vector3 = Vector3(cos(ha) * 0.22, 0.32, sin(ha) * 0.22)
			var p_tip: Vector3 = Vector3(cos(ha) * 0.38, 0.44 + float(hi % 2) * 0.08, sin(ha) * 0.38)
			SongBotanyBuilder3D.add_bezier_branch_to_st(st, Vector3(0.0, 0.12, 0.0), p_mid, p_tip, 0.060, 0.014, 6, 4, hcol.darkened(0.26), hcol)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.16, 0.0), Vector3(0.0, 0.38, 0.0), 0.07, 0.025, 8, hcol, hcol.lightened(0.10))

	elif kind == "remains":
		# 坐化散修剑冢：仰覆莲青石蒲团 + 沧桑竹篾斗笠遗冠 + 斜插断玉古剑 + 散落竹简道书
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3.ZERO, Vector3(0.0, 0.22, 0.0), 0.68, 0.58, 10, COL_STONE_SCULPT_DARK, COL_STONE_SCULPT)
		SongMountainBuilder3D.add_fupi_rock_pillar_to_st(st, Vector3(0.0, 0.18, -0.18), 0.38, 0.32, 0.78, Vector2(0.0, 0.08), 118, true)
		# 斜倚石上的竹斗笠
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(-0.04, 0.58, 0.06), Vector3(0.0, 0.78, -0.02), 0.34, 0.02, 14, Color(0.46, 0.38, 0.25, TAG_THATCH), COL_ROOT_DARK)
		# 旁侧斜插古青锋剑与竹简
		var jade_rust: Color = Color(0.32, 0.50, 0.46, TAG_SCULPT)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.42, 0.12, 0.14), Vector3(0.34, 0.96, 0.06), 0.028, 0.020, 4, jade_rust, COL_BRONZE_GILT)
		SongArchBuilder3D.add_upright_box(st, Vector3(0.35, 0.82, 0.07), Vector3(0.16, 0.03, 0.04), COL_BRONZE_GILT)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(-0.32, 0.23, 0.26), Vector3(-0.08, 0.23, 0.32), 0.045, 0.045, 8, COL_BRONZE_GILT, jade_rust)

	elif kind == "fire_barrier":
		# 交织苍褐枯棘毒藤墙
		var thorn_dark: Color = Color(0.28, 0.22, 0.19, TAG_TIMBER)
		var thorn_mid: Color = Color(0.44, 0.34, 0.27, TAG_TIMBER)
		var barb_col: Color = Color(0.58, 0.48, 0.38, TAG_TIMBER)
		var pod_col: Color = Color(0.56, 0.32, 0.28, TAG_SCULPT)
		for vi: int in range(7):
			var vx: float = -1.44 + float(vi) * 0.48
			var vz: float = sin(float(vi) * 1.9) * 0.28
			var p0: Vector3 = Vector3(vx, -0.04, vz)
			var p1: Vector3 = Vector3(vx + (0.34 if vi % 2 == 0 else -0.34), 1.16, -vz * 1.15)
			var p2: Vector3 = Vector3(vx * 0.78 + sin(float(vi)) * 0.22, 2.36, vz * 0.55)
			SongBotanyBuilder3D.add_bezier_branch_to_st(st, p0, p1, p2, 0.17, 0.038, 7, 6, thorn_dark, thorn_mid)
			for ti: int in range(3):
				var tb: Vector3 = p0.lerp(p2, 0.28 + float(ti) * 0.24)
				var td: Vector3 = Vector3(0.22 if (vi + ti) % 2 == 0 else -0.22, 0.18, 0.20)
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, tb, tb + td, 0.032, 0.004, 5, thorn_mid, barb_col)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, p1 + Vector3(0.0, 0.04, 0.10), p1 + Vector3(0.0, 0.20, 0.20), 0.095, 0.016, 6, pod_col.darkened(0.20), pod_col)
		# 全幅 X 形斜跨封路巨棘藤，彻底消除竖杆感
		for diag_pair: Array in [
			[Vector3(-1.52, 0.22, 0.18), Vector3(0.0, 1.05, 0.26), Vector3(1.52, 1.88, -0.14)],
			[Vector3(1.52, 0.26, -0.16), Vector3(0.0, 1.18, -0.22), Vector3(-1.52, 1.96, 0.16)],
			[Vector3(-1.42, 1.38, -0.12), Vector3(0.0, 0.68, 0.24), Vector3(1.42, 0.34, 0.12)],
		]:
			SongBotanyBuilder3D.add_bezier_branch_to_st(st, diag_pair[0] as Vector3, diag_pair[1] as Vector3, diag_pair[2] as Vector3, 0.11, 0.045, 6, 6, thorn_dark, thorn_mid)

	elif kind == "shortcut_gate":
		# 古窟盘龙机关石门框（双立柱须弥座 + 雕花过梁 + 飞檐石脊）+ 独立可升降【GateDoorSlab】浮雕断龙石！
		for sx_g: float in [-1.0, 1.0]:
			var gx: float = sx_g * 1.18
			SongArchBuilder3D.add_upright_box(st, Vector3(gx, 0.24, 0.0), Vector3(0.66, 0.48, 0.78), COL_STONE_SCULPT_DARK)
			SongArchBuilder3D.add_upright_box(st, Vector3(gx, 1.48, 0.0), Vector3(0.52, 2.48, 0.62), COL_STONE_SCULPT)
			SongArchBuilder3D.add_upright_box(st, Vector3(gx, 1.48, 0.32), Vector3(0.08, 1.68, 0.04), Color(0.32, 0.50, 0.46, TAG_SCULPT))
		SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 2.68, 0.0), Vector3(3.12, 0.44, 0.76), COL_STONE_SCULPT_DARK)
		SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 2.98, 0.0), Vector3(3.36, 0.18, 0.88), COL_STONE_SCULPT)

		var slab_st: SurfaceTool = SurfaceTool.new()
		slab_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		SongArchBuilder3D.add_upright_box(slab_st, Vector3(0.0, 1.24, 0.0), Vector3(1.82, 2.44, 0.32), COL_STONE_SCULPT_DARK)
		SongArchBuilder3D.add_upright_box(slab_st, Vector3(0.0, 1.24, 0.0), Vector3(1.42, 1.96, 0.36), COL_STONE_SCULPT)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(slab_st, Vector3(0.0, 1.28, -0.20), Vector3(0.0, 1.28, 0.20), 0.26, 0.26, 10, COL_BRONZE_GILT, COL_BRONZE_GILT)
		var slab_mi: MeshInstance3D = MeshInstance3D.new()
		slab_mi.name = "GateDoorSlab"
		slab_mi.mesh = slab_st.commit()
		slab_mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
		root_n.add_child(slab_mi)

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	root_n.add_child(mi)
