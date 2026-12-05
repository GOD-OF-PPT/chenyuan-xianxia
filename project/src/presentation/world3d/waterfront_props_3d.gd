class_name SongPropsBuilder3D
extends RefCounted
## Unit 5 (TA-04 / AB-09): 江南水巷驳岸、单孔石拱桥、乌篷船、三足紫铜丹炉、古篆引灵石碑与市井烟火器物单元
## 每一件器物均采用精细多部件车削（Lathe）/曲拱与正立 UV 材质组装，彻底根除圆柱方块拼凑感。

const TAG_GLOW: float = 0.99
const TAG_THATCH: float = 0.78
const TAG_TIMBER: float = 0.65
const TAG_MASONRY: float = 0.45
const TAG_BRONZE: float = 0.35
const TAG_SCULPT: float = 0.25

const COL_STONE: Color = Color(0.35, 0.41, 0.43, TAG_MASONRY)
const COL_STONE_DARK: Color = Color(0.22, 0.27, 0.29, TAG_MASONRY)
const COL_STONE_SCULPT: Color = Color(0.37, 0.43, 0.45, TAG_SCULPT)
const COL_STONE_SCULPT_DARK: Color = Color(0.24, 0.29, 0.31, TAG_SCULPT)
const COL_TIMBER_DARK: Color = Color(0.22, 0.15, 0.10, TAG_TIMBER)
const COL_TIMBER_WARM: Color = Color(0.37, 0.25, 0.16, TAG_TIMBER)
const COL_BAMBOO_MAT: Color = Color(0.50, 0.43, 0.29, TAG_THATCH)
const COL_BRONZE_BODY: Color = Color(0.38, 0.27, 0.16, TAG_BRONZE)
const COL_BRONZE_PATINA: Color = Color(0.25, 0.38, 0.32, TAG_BRONZE)
const COL_BRONZE_GILT: Color = Color(0.72, 0.56, 0.26, TAG_BRONZE)
const COL_EMBER_GLOW: Color = Color(0.86, 0.42, 0.16, TAG_GLOW)
const COL_JADE_GLOW: Color = Color(0.36, 0.74, 0.68, TAG_GLOW)
const COL_CELADON: Color = Color(0.42, 0.58, 0.54, TAG_SCULPT)
const COL_RED_CLOTH: Color = Color(0.66, 0.21, 0.17, 0.72)


## 车削平滑回转体（Lathe Profile：用于丹炉鼓腹、酒坛、茶壶、伞面）
static func add_lathe_profile_to_st(
	st: SurfaceTool,
	origin: Vector3,
	profile_ry: Array[Vector2], # Vector2(radius, height_y)
	segs: int,
	cols: Array[Color]
) -> void:
	if profile_ry.size() < 2:
		return
	for i: int in range(profile_ry.size() - 1):
		var r0: float = profile_ry[i].x
		var y0: float = profile_ry[i].y
		var r1: float = profile_ry[i + 1].x
		var y1: float = profile_ry[i + 1].y
		var c0: Color = cols[mini(i, cols.size() - 1)]
		var c1: Color = cols[mini(i + 1, cols.size() - 1)]
		var dy: float = y1 - y0
		var dr: float = r0 - r1
		var inv_l: float = 1.0 / maxf(0.001, sqrt(dy * dy + dr * dr))
		var ny: float = dr * inv_l
		var nr: float = dy * inv_l
		if nr < 0.0:
			nr = -nr
			ny = -ny
		var v0: float = float(i) / float(profile_ry.size() - 1)
		var v1: float = float(i + 1) / float(profile_ry.size() - 1)
		for s: int in range(segs):
			var a0: float = float(s) / float(segs) * TAU
			var a1: float = float(s + 1) / float(segs) * TAU
			var u0: float = float(s) / float(segs)
			var u1: float = float(s + 1) / float(segs)
			var d0: Vector3 = Vector3(cos(a0), 0.0, sin(a0))
			var d1: Vector3 = Vector3(cos(a1), 0.0, sin(a1))
			var p00: Vector3 = origin + d0 * r0 + Vector3(0.0, y0, 0.0)
			var p10: Vector3 = origin + d1 * r0 + Vector3(0.0, y0, 0.0)
			var p01: Vector3 = origin + d0 * r1 + Vector3(0.0, y1, 0.0)
			var p11: Vector3 = origin + d1 * r1 + Vector3(0.0, y1, 0.0)
			var n0: Vector3 = (d0 * nr + Vector3(0.0, ny, 0.0)).normalized()
			var n1: Vector3 = (d1 * nr + Vector3(0.0, ny, 0.0)).normalized()
			ProceduralMeshLib3D.emit_oriented_tri(st, p00, p01, p11, Vector2(u0, v0), Vector2(u0, v1), Vector2(u1, v1), n0, n0, n1, c0, c1, c1)
			ProceduralMeshLib3D.emit_oriented_tri(st, p00, p11, p10, Vector2(u0, v0), Vector2(u1, v1), Vector2(u1, v0), n0, n1, n1, c0, c1, c0)


static var _prop_mesh_cache: Dictionary = {}


## ==================== 1. 江南水巷条石驳岸护墙 + 水埠头石阶 + 望柱石栏 ====================

static func spawn_canal_embankment(
	parent: Node3D,
	x_min: float,
	x_max: float,
	bank_z: float,
	bridge_gap_x: Vector2 # Vector2(gap_min_x, gap_max_x) 留出石拱桥桥洞
) -> MeshInstance3D:
	if DisplayServer.get_name() == "headless":
		return null
	var ekey: String = "emb_%.2f_%.2f_%.2f_%.2f_%.2f" % [x_min, x_max, bank_z, bridge_gap_x.x, bridge_gap_x.y]
	var mesh_e: ArrayMesh = null
	if _prop_mesh_cache.has(ekey):
		mesh_e = _prop_mesh_cache[ekey] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		var spans: Array[Vector2] = [
			Vector2(x_min, bridge_gap_x.x),
			Vector2(bridge_gap_x.y, x_max),
		]
		for sp: Vector2 in spans:
			var len_x: float = sp.y - sp.x
			if len_x <= 0.5:
				continue
			var mid_x: float = (sp.x + sp.y) * 0.5
			SongArchBuilder3D.add_upright_box(st, Vector3(mid_x, -0.18, bank_z), Vector3(len_x, 0.52, 0.44), COL_STONE_DARK)
			SongArchBuilder3D.add_upright_box(st, Vector3(mid_x, 0.11, bank_z + 0.02), Vector3(len_x + 0.08, 0.10, 0.52), COL_STONE_SCULPT)

			var post_cnt: int = maxi(2, int(floor(len_x / 2.2)))
			for pi: int in range(post_cnt + 1):
				var px: float = lerpf(sp.x + 0.35, sp.y - 0.35, float(pi) / float(post_cnt))
				SongArchBuilder3D.add_upright_box(st, Vector3(px, 0.42, bank_z + 0.04), Vector3(0.15, 0.54, 0.15), COL_STONE_SCULPT)
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(px, 0.69, bank_z + 0.04), Vector3(px, 0.80, bank_z + 0.04), 0.10, 0.04, 8, COL_STONE_SCULPT, COL_STONE_SCULPT.lightened(0.10))
				if pi < post_cnt:
					var nx: float = lerpf(sp.x + 0.35, sp.y - 0.35, float(pi + 1) / float(post_cnt))
					var seg_w: float = (nx - px) - 0.12
					var seg_cx: float = (px + nx) * 0.5
					SongArchBuilder3D.add_upright_box(st, Vector3(seg_cx, 0.58, bank_z + 0.04), Vector3(seg_w, 0.08, 0.09), COL_STONE_SCULPT)
					SongArchBuilder3D.add_upright_box(st, Vector3(seg_cx, 0.32, bank_z + 0.04), Vector3(seg_w, 0.22, 0.06), COL_STONE_SCULPT_DARK)

		for dock_x: float in [bridge_gap_x.x - 2.6, bridge_gap_x.y + 3.2]:
			for step_i: int in range(4):
				var sy: float = 0.06 - float(step_i) * 0.11
				var sz: float = bank_z + 0.32 + float(step_i) * 0.24
				SongArchBuilder3D.add_upright_box(st, Vector3(dock_x, sy, sz), Vector3(1.55, 0.14, 0.28), COL_STONE_SCULPT)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(dock_x + 0.95, 0.14, bank_z + 0.18), Vector3(dock_x + 0.95, 0.56, bank_z + 0.18), 0.09, 0.11, 8, COL_STONE_SCULPT_DARK, COL_STONE_SCULPT)
		mesh_e = st.commit()
		_prop_mesh_cache[ekey] = mesh_e

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "CanalStoneEmbankment"
	mi.mesh = mesh_e
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	parent.add_child(mi)
	return mi


## ==================== 2. 江南单孔圆弧石拱桥（券脸拱石 + 细錾条石踏步桥面 + 雕花望柱石栏） ====================

static func spawn_stone_arch_bridge(parent: Node3D, node_name: String, pos_3d: Vector3) -> MeshInstance3D:
	if DisplayServer.get_name() == "headless":
		return null
	var mesh_b: ArrayMesh = null
	if _prop_mesh_cache.has("arch_bridge"):
		mesh_b = _prop_mesh_cache["arch_bridge"] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		var span_z: float = 4.6
		var width_x: float = 3.1
		var arch_h: float = 1.18
		var segs: int = 10
		var deck_top: Color = Color(0.41, 0.47, 0.49, TAG_SCULPT)

		for i: int in range(segs):
			var t0: float = float(i) / float(segs)
			var t1: float = float(i + 1) / float(segs)
			var z0: float = lerpf(-span_z * 0.5, span_z * 0.5, t0)
			var z1: float = lerpf(-span_z * 0.5, span_z * 0.5, t1)
			var y_deck0: float = sin(t0 * PI) * arch_h + 0.12
			var y_deck1: float = sin(t1 * PI) * arch_h + 0.12
			var y_arch0: float = sin(t0 * PI) * (arch_h - 0.14) - 0.18
			var y_arch1: float = sin(t1 * PI) * (arch_h - 0.14) - 0.18

			var zm: float = (z0 + z1) * 0.5
			var ym_deck: float = (y_deck0 + y_deck1) * 0.5
			var thick: float = maxf(0.24, ym_deck - (y_arch0 + y_arch1) * 0.5)
			SongArchBuilder3D.add_upright_box(st, Vector3(0.0, ym_deck - thick * 0.5, zm), Vector3(width_x, thick, (span_z / float(segs)) + 0.04), COL_STONE_SCULPT_DARK)
			SongArchBuilder3D.add_upright_box(st, Vector3(0.0, ym_deck + 0.04, zm), Vector3(width_x - 0.26, 0.09, (span_z / float(segs)) * 0.88), deck_top)

			for sx: float in [-1.0, 1.0]:
				var rx: float = sx * (width_x * 0.46)
				SongArchBuilder3D.add_upright_box(st, Vector3(rx, ym_deck + 0.48, zm), Vector3(0.11, 0.09, (span_z / float(segs)) + 0.04), deck_top)
				SongArchBuilder3D.add_upright_box(st, Vector3(rx, ym_deck + 0.24, zm), Vector3(0.07, 0.30, (span_z / float(segs)) * 0.86), COL_STONE_SCULPT_DARK)
				if i % 2 == 0:
					SongArchBuilder3D.add_upright_box(st, Vector3(rx, ym_deck + 0.36, z0), Vector3(0.16, 0.68, 0.16), COL_STONE_SCULPT)
					ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(rx, ym_deck + 0.70, z0), Vector3(rx, ym_deck + 0.82, z0), 0.10, 0.04, 8, COL_STONE_SCULPT, deck_top)
		mesh_b = st.commit()
		_prop_mesh_cache["arch_bridge"] = mesh_b

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos_3d
	mi.mesh = mesh_b
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	parent.add_child(mi)
	return mi


## ==================== 3. 江南烟雨乌篷船（翘首木船 + 竹编弧形乌篷 + 摇橹酒坛 + 船头风灯） ====================

static func spawn_wupeng_boat(parent: Node3D, node_name: String, pos_3d: Vector3, yaw_deg: float) -> MeshInstance3D:
	if DisplayServer.get_name() == "headless":
		return null
	var mesh_wb: ArrayMesh = null
	if _prop_mesh_cache.has("wupeng_boat"):
		mesh_wb = _prop_mesh_cache["wupeng_boat"] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		var hull_segs: int = 8
		var boat_len: float = 4.5
		for i: int in range(hull_segs):
			var t0: float = float(i) / float(hull_segs)
			var t1: float = float(i + 1) / float(hull_segs)
			var x0: float = lerpf(-boat_len * 0.5, boat_len * 0.5, t0)
			var x1: float = lerpf(-boat_len * 0.5, boat_len * 0.5, t1)
			var w0: float = sin(pow(t0, 0.85) * PI) * 1.18 + 0.16
			var w1: float = sin(pow(t1, 0.85) * PI) * 1.18 + 0.16
			var lift0: float = pow(absf(t0 - 0.5) * 2.0, 2.2) * 0.36
			var lift1: float = pow(absf(t1 - 0.5) * 2.0, 2.2) * 0.36
			var xm: float = (x0 + x1) * 0.5
			var wm: float = (w0 + w1) * 0.5
			var ym: float = (lift0 + lift1) * 0.5
			var slen: float = (boat_len / float(hull_segs)) + 0.03

			SongArchBuilder3D.add_upright_box(st, Vector3(xm, ym + 0.08, 0.0), Vector3(slen, 0.12, wm * 0.86), COL_TIMBER_DARK)
			for sz_s: float in [-1.0, 1.0]:
				SongArchBuilder3D.add_upright_box(st, Vector3(xm, ym + 0.24, sz_s * wm * 0.44), Vector3(slen, 0.26, 0.08), COL_TIMBER_WARM)

		var canopy_len: float = 1.95
		var arch_n: int = 8
		for ai: int in range(arch_n):
			var a0: float = PI * float(ai) / float(arch_n)
			var a1: float = PI * float(ai + 1) / float(arch_n)
			var p_tl: Vector3 = Vector3(-canopy_len * 0.5, 0.34 + sin(a0) * 0.72, cos(a0) * 0.56)
			var p_tr: Vector3 = Vector3(canopy_len * 0.5, 0.34 + sin(a0) * 0.72, cos(a0) * 0.56)
			var p_br: Vector3 = Vector3(canopy_len * 0.5, 0.34 + sin(a1) * 0.72, cos(a1) * 0.56)
			var p_bl: Vector3 = Vector3(-canopy_len * 0.5, 0.34 + sin(a1) * 0.72, cos(a1) * 0.56)
			SongArchBuilder3D.add_upright_quad(st, p_tl, p_tr, p_br, p_bl, COL_BAMBOO_MAT, Vector2(1.0, 0.25))
			SongArchBuilder3D.add_upright_quad(st, p_tr, p_tl, p_bl, p_br, COL_TIMBER_DARK, Vector2(1.0, 0.25))

		for rib_x: float in [-canopy_len * 0.48, 0.0, canopy_len * 0.48]:
			for ai2: int in range(arch_n):
				var ar0: float = PI * float(ai2) / float(arch_n)
				var ar1: float = PI * float(ai2 + 1) / float(arch_n)
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(
					st,
					Vector3(rib_x, 0.35 + sin(ar0) * 0.74, cos(ar0) * 0.58),
					Vector3(rib_x, 0.35 + sin(ar1) * 0.74, cos(ar1) * 0.58),
					0.025, 0.025, 5, COL_TIMBER_DARK, COL_TIMBER_DARK, false
				)

		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(-1.35, 0.44, 0.28), Vector3(-2.75, 0.14, 0.72), 0.035, 0.065, 6, COL_TIMBER_WARM, COL_TIMBER_DARK)
		add_wine_jar_to_st(st, Vector3(0.95, 0.18, -0.18), 0.78)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(1.85, 0.45, 0.0), Vector3(2.22, 1.12, 0.0), 0.032, 0.024, 6, COL_TIMBER_DARK, COL_TIMBER_WARM)
		SongArchBuilder3D.add_palace_lantern(st, Vector3(2.22, 1.12, 0.0), 0.65)
		mesh_wb = st.commit()
		_prop_mesh_cache["wupeng_boat"] = mesh_wb

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos_3d
	mi.rotation_degrees.y = yaw_deg
	mi.mesh = mesh_wb
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	parent.add_child(mi)
	return mi


## ==================== 4. 三足双耳博山紫铜丹鼎（车削圆润鼓腹 + 三兽足 + 立耳 + 炭火炉台） ====================

static func spawn_archaic_cauldron(parent: Node3D, node_name: String, pos_3d: Vector3) -> MeshInstance3D:
	if DisplayServer.get_name() == "headless":
		return null
	var mesh_c: ArrayMesh = null
	if _prop_mesh_cache.has("archaic_cauldron"):
		mesh_c = _prop_mesh_cache["archaic_cauldron"] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		# 1) 双层倒角青石方炉台（严格对齐 Master A 炼丹茅棚下方形青石台与柴火炉膛！）
		SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 0.13, 0.0), Vector3(1.88, 0.26, 1.88), COL_STONE_SCULPT, 0.0, Vector2.ONE, 0.94, 0.56)
		SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 0.34, 0.0), Vector3(1.24, 0.20, 1.24), COL_STONE_SCULPT_DARK, 0.0, Vector2.ONE, 0.72, 0.60)
		# 方形炉膛暗槽内壁
		SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 0.35, 0.48), Vector3(0.56, 0.16, 0.34), Color(0.10, 0.08, 0.07, TAG_SCULPT), 0.0, Vector2.ONE, 0.50, 0.45)

		# 炉膛口交叉干柴 + 克制温润的暖橙炭火芯（绝不过曝成大白团）
		for s_fire: Vector3 in [Vector3(0.18, 0.31, 0.56), Vector3(-0.16, 0.30, 0.54)]:
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, s_fire - Vector3(0.16, 0.03, 0.12), s_fire + Vector3(0.16, 0.04, 0.14), 0.038, 0.032, 6, COL_TIMBER_DARK, COL_TIMBER_WARM)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.33, 0.34), Vector3(0.0, 0.50, 0.38), 0.26, 0.14, 9, Color(0.82, 0.34, 0.12, TAG_GLOW), Color(0.94, 0.54, 0.20, TAG_GLOW))

		# 2) 三兽足稳立于方形青石炉台之上（温润赤褐紫铜/古陶包浆）
		var copper_dark: Color = Color(0.36, 0.20, 0.13, TAG_BRONZE)
		var copper_warm: Color = Color(0.54, 0.31, 0.19, TAG_BRONZE)
		var copper_rim: Color = Color(0.64, 0.39, 0.24, TAG_BRONZE)
		for li: int in range(3):
			var la: float = float(li) * TAU / 3.0 + 0.52
			var foot_p: Vector3 = Vector3(cos(la) * 0.46, 0.42, sin(la) * 0.46)
			var knee_p: Vector3 = Vector3(cos(la) * 0.54, 0.66, sin(la) * 0.54)
			var hip_p: Vector3 = Vector3(cos(la) * 0.42, 0.90, sin(la) * 0.42)
			SongBotanyBuilder3D.add_bezier_branch_to_st(st, foot_p, knee_p, hip_p, 0.075, 0.13, 8, 4, copper_dark, copper_warm)

		# 3) 古朴厚重梨形赤铜丹炉（对齐 Master A 暖赤铜陶包浆！）
		var prof: Array[Vector2] = [
			Vector2(0.06, 0.72),
			Vector2(0.44, 0.80),
			Vector2(0.62, 1.02),
			Vector2(0.64, 1.24),
			Vector2(0.56, 1.46),
			Vector2(0.44, 1.66),
			Vector2(0.48, 1.74),
			Vector2(0.42, 1.82),
			Vector2(0.36, 1.98),
			Vector2(0.18, 2.10),
			Vector2(0.08, 2.18),
		]
		var pcols: Array[Color] = [
			copper_dark.darkened(0.15),
			Color(0.62, 0.34, 0.18, TAG_BRONZE),
			copper_warm,
			copper_warm,
			copper_dark,
			copper_dark,
			copper_rim,
			copper_dark,
			copper_warm,
			copper_rim,
			copper_dark,
		]
		add_lathe_profile_to_st(st, Vector3.ZERO, prof, 20, pcols)

		for sgn_e: float in [-1.0, 1.0]:
			var e_b0: Vector3 = Vector3(sgn_e * 0.52, 1.38, -0.09)
			var e_top: Vector3 = Vector3(sgn_e * 0.68, 1.74, 0.0)
			var e_b1: Vector3 = Vector3(sgn_e * 0.52, 1.38, 0.09)
			SongBotanyBuilder3D.add_bezier_branch_to_st(st, e_b0, e_top, e_b1, 0.048, 0.048, 7, 5, copper_warm, copper_rim)
		mesh_c = st.commit()
		_prop_mesh_cache["archaic_cauldron"] = mesh_c

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos_3d
	mi.mesh = mesh_c
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	parent.add_child(mi)
	SongArchBuilder3D.spawn_contact_shadow_skirt_node(mi, Vector2(1.90, 1.90), 0.46, Vector3.ZERO, 0.88)
	return mi


## ==================== 5. 古篆符文引灵石碑（仰覆莲座 + 宽扁沧桑石碑 + 碑首螭顶 + 温润青玉嵌刻符文） ====================

static func spawn_spirit_stele(parent: Node3D, node_name: String, pos_3d: Vector3, lit: bool = true) -> MeshInstance3D:
	if DisplayServer.get_name() == "headless":
		return null
	var skey: String = "stele_%d" % (1 if lit else 0)
	var mesh_s: ArrayMesh = null
	if _prop_mesh_cache.has(skey):
		mesh_s = _prop_mesh_cache[skey] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3.ZERO, Vector3(0.0, 0.24, 0.0), 0.88, 0.76, 8, COL_STONE_SCULPT_DARK, COL_STONE_SCULPT)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.24, 0.0), Vector3(0.0, 0.46, 0.0), 0.62, 0.54, 8, COL_STONE_SCULPT, COL_STONE_SCULPT_DARK)
		SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 0.54, 0.0), Vector3(0.92, 0.18, 0.44), COL_STONE_SCULPT)

		SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 1.48, 0.0), Vector3(0.76, 1.72, 0.24), COL_STONE_SCULPT_DARK)
		SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 1.48, 0.0), Vector3(0.58, 1.46, 0.27), COL_STONE_SCULPT)

		ProceduralMeshLib3D.add_tapered_cylinder_to_st(
			st,
			Vector3(0.0, 2.34, -0.15),
			Vector3(0.0, 2.34, 0.15),
			0.44, 0.44, 10, COL_STONE_SCULPT, COL_STONE_SCULPT_DARK
		)

		var rune_c: Color = Color(0.42, 0.68, 0.58, TAG_GLOW) if lit else Color(0.24, 0.36, 0.36, TAG_SCULPT)
		for sz_r: float in [-0.142, 0.142]:
			SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 1.52, sz_r), Vector3(0.042, 1.12, 0.02), rune_c)
			for ri: int in range(4):
				var ry: float = 1.06 + float(ri) * 0.28
				var rw: float = 0.26 if (ri % 2 == 0) else 0.18
				SongArchBuilder3D.add_upright_box(st, Vector3(0.0, ry, sz_r), Vector3(rw, 0.038, 0.02), rune_c)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 1.98, sz_r - 0.01), Vector3(0.0, 1.98, sz_r + 0.01), 0.095, 0.095, 8, rune_c, rune_c)
		mesh_s = st.commit()
		_prop_mesh_cache[skey] = mesh_s

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos_3d
	mi.mesh = mesh_s
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	parent.add_child(mi)
	SongArchBuilder3D.spawn_contact_shadow_disc_node(mi, 1.18, 0.85, Vector3.ZERO)
	return mi


## ==================== 6. 市井烟火微景观（酒坛、油纸伞、茶桌茶具、古玩地摊、药庐晒药竹架） ====================

static func add_wine_jar_to_st(st: SurfaceTool, pos: Vector3, scale_s: float = 1.0) -> void:
	var prof: Array[Vector2] = [
		Vector2(0.14 * scale_s, 0.0),
		Vector2(0.25 * scale_s, 0.22 * scale_s),
		Vector2(0.24 * scale_s, 0.42 * scale_s),
		Vector2(0.13 * scale_s, 0.54 * scale_s),
		Vector2(0.16 * scale_s, 0.60 * scale_s),
		Vector2(0.02 * scale_s, 0.63 * scale_s),
	]
	var c_clay: Color = Color(0.32, 0.21, 0.15, TAG_SCULPT)
	var c_cloth: Color = Color(0.66, 0.21, 0.17, TAG_SCULPT)
	var cols: Array[Color] = [Color(0.22, 0.15, 0.11, TAG_SCULPT), c_clay, Color(0.37, 0.25, 0.18, TAG_SCULPT), c_cloth, c_cloth, c_cloth]
	add_lathe_profile_to_st(st, pos, prof, 12, cols)


static func add_oiled_umbrella_to_st(st: SurfaceTool, base_pos: Vector3, tilt_vec: Vector3) -> void:
	var dir: Vector3 = tilt_vec.normalized()
	var top_p: Vector3 = base_pos + dir * 1.15
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, base_pos, top_p + dir * 0.10, 0.024, 0.018, 6, COL_TIMBER_WARM, COL_TIMBER_DARK)
	var umb_col: Color = Color(0.64, 0.56, 0.40, TAG_THATCH)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, top_p - dir * 0.22, top_p + dir * 0.04, 0.62, 0.04, 12, umb_col, COL_RED_CLOTH)


static func spawn_teahouse_interior_props(parent: Node3D, pav_pos: Vector3) -> MeshInstance3D:
	if DisplayServer.get_name() == "headless":
		return null
	var mesh_t: ArrayMesh = null
	if _prop_mesh_cache.has("teahouse_props"):
		mesh_t = _prop_mesh_cache["teahouse_props"] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		var t_pos: Vector3 = Vector3(-0.35, 0.30, 0.0)
		SongArchBuilder3D.add_upright_box(st, t_pos + Vector3(0.0, 0.68, 0.0), Vector3(1.12, 0.07, 0.92), COL_TIMBER_WARM)
		for lx: float in [-0.48, 0.48]:
			for lz: float in [-0.38, 0.38]:
				SongArchBuilder3D.add_upright_box(st, t_pos + Vector3(lx, 0.34, lz), Vector3(0.08, 0.68, 0.08), COL_TIMBER_DARK)
		for bz: float in [-0.66, 0.66]:
			SongArchBuilder3D.add_upright_box(st, t_pos + Vector3(0.0, 0.40, bz), Vector3(1.02, 0.06, 0.26), COL_TIMBER_WARM)
			SongArchBuilder3D.add_upright_box(st, t_pos + Vector3(-0.38, 0.20, bz), Vector3(0.06, 0.40, 0.22), COL_TIMBER_DARK)
			SongArchBuilder3D.add_upright_box(st, t_pos + Vector3(0.38, 0.20, bz), Vector3(0.06, 0.40, 0.22), COL_TIMBER_DARK)

		var pot_prof: Array[Vector2] = [Vector2(0.06, 0.72), Vector2(0.11, 0.80), Vector2(0.07, 0.90), Vector2(0.02, 0.94)]
		add_lathe_profile_to_st(st, t_pos + Vector3(-0.10, 0.0, -0.05), pot_prof, 9, [COL_CELADON, COL_CELADON, COL_CELADON, COL_BRONZE_GILT])
		for ci: int in range(3):
			var cup_p: Vector3 = t_pos + Vector3(0.18, 0.72, -0.18 + float(ci) * 0.18)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, cup_p, cup_p + Vector3(0.0, 0.08, 0.0), 0.032, 0.045, 8, COL_CELADON.darkened(0.15), COL_CELADON)

		add_oiled_umbrella_to_st(st, Vector3(-2.35, 0.0, 1.35), Vector3(0.28, 0.94, 0.15))
		add_wine_jar_to_st(st, Vector3(2.35, 0.0, -0.85), 1.0)
		add_wine_jar_to_st(st, Vector3(2.78, 0.0, -0.52), 0.88)
		add_wine_jar_to_st(st, Vector3(2.54, 0.56, -0.70), 0.76)
		mesh_t = st.commit()
		_prop_mesh_cache["teahouse_props"] = mesh_t

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "TeahousePropsMesh"
	mi.position = pav_pos
	mi.mesh = mesh_t
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	parent.add_child(mi)
	return mi


static func spawn_herb_drying_rack(parent: Node3D, node_name: String, pos_3d: Vector3, yaw_deg: float = 0.0) -> MeshInstance3D:
	if DisplayServer.get_name() == "headless":
		return null
	var mesh_h: ArrayMesh = null
	if _prop_mesh_cache.has("herb_rack"):
		mesh_h = _prop_mesh_cache["herb_rack"] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		for sx: float in [-0.85, 0.85]:
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(sx, 0.0, 0.45), Vector3(sx, 1.55, -0.35), 0.04, 0.035, 6, COL_TIMBER_WARM, COL_BAMBOO_MAT)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(sx, 0.0, -0.55), Vector3(sx, 1.55, -0.35), 0.04, 0.035, 6, COL_TIMBER_DARK, COL_TIMBER_WARM)

		var herb_cols: Array[Color] = [
			Color(0.68, 0.28, 0.20, 0.72),
			Color(0.26, 0.48, 0.34, 0.72),
			Color(0.66, 0.52, 0.24, 0.72),
		]
		for ti: int in range(3):
			var tx: float = -0.52 + float(ti) * 0.52
			var ty: float = 0.62 + float(ti % 2) * 0.42
			var tz: float = 0.12 - float(ti % 2) * 0.24
			var tray_c: Vector3 = Vector3(tx, ty, tz)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, tray_c, tray_c + Vector3(0.0, 0.06, 0.0), 0.42, 0.45, 12, COL_TIMBER_WARM, COL_BAMBOO_MAT)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, tray_c + Vector3(0.0, 0.05, 0.0), tray_c + Vector3(0.0, 0.16, 0.0), 0.34, 0.08, 10, herb_cols[ti], herb_cols[ti].lightened(0.12))
		mesh_h = st.commit()
		_prop_mesh_cache["herb_rack"] = mesh_h

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos_3d
	mi.rotation_degrees.y = yaw_deg
	mi.mesh = mesh_h
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	parent.add_child(mi)
	return mi


static func build_peddler_stall_st(st: SurfaceTool) -> void:
	# 细编芦席地摊垫 + 红绸锦袱 + 矮木几剑架 + 古青铜断剑 + 双联青玉璧 + 青瓷瓶 + 竹简书卷 + 铜风灯
	SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 0.02, 0.0), Vector3(2.35, 0.04, 1.62), COL_BAMBOO_MAT)
	SongArchBuilder3D.add_upright_box(st, Vector3(-0.42, 0.045, 0.10), Vector3(0.96, 0.02, 0.68), COL_RED_CLOTH)
	# 矮木剑架与古铜剑
	SongArchBuilder3D.add_upright_box(st, Vector3(-0.42, 0.14, -0.05), Vector3(0.76, 0.18, 0.24), COL_TIMBER_DARK)
	SongArchBuilder3D.add_upright_box(st, Vector3(-0.42, 0.26, -0.05), Vector3(0.98, 0.04, 0.10), COL_CELADON)
	SongArchBuilder3D.add_upright_box(st, Vector3(-0.72, 0.26, -0.05), Vector3(0.08, 0.07, 0.18), COL_BRONZE_GILT)
	# 锦袱上的青玉璧与竹简卷轴
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(-0.35, 0.055, 0.24), Vector3(-0.35, 0.085, 0.24), 0.16, 0.16, 12, COL_CELADON, COL_JADE_GLOW)
	for ri: int in range(3):
		var rz: float = -0.35 + float(ri) * 0.14
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.22, 0.08, rz), Vector3(0.68, 0.08, rz + 0.04), 0.045, 0.045, 8, COL_BAMBOO_MAT, COL_BRONZE_GILT)
	# 右侧青瓷梅瓶、三足小铜钟与黄铜油灯
	var vase_prof: Array[Vector2] = [Vector2(0.08, 0.04), Vector2(0.16, 0.26), Vector2(0.07, 0.44), Vector2(0.10, 0.50)]
	add_lathe_profile_to_st(st, Vector3(0.66, 0.0, 0.28), vase_prof, 10, [COL_CELADON.darkened(0.2), COL_CELADON, COL_CELADON.lightened(0.1), COL_CELADON])
	var bell_prof: Array[Vector2] = [Vector2(0.15, 0.05), Vector2(0.12, 0.24), Vector2(0.04, 0.34)]
	add_lathe_profile_to_st(st, Vector3(0.22, 0.0, 0.38), bell_prof, 10, [COL_BRONZE_GILT, COL_BRONZE_BODY, COL_BRONZE_GILT])
	SongArchBuilder3D.add_palace_lantern(st, Vector3(0.78, 0.68, -0.32), 0.58)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.78, 0.04, -0.32), Vector3(0.78, 0.72, -0.32), 0.03, 0.025, 6, COL_TIMBER_DARK, COL_TIMBER_WARM)
