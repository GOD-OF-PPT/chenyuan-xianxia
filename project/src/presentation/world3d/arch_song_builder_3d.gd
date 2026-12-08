class_name SongArchBuilder3D
extends RefCounted
## Unit 3 (TA-04 / AB-09): 20 构件宋明江南古建精工生成单元
## 每一栋民居、正堂、牌楼、茶寮与院墙均按真实营造法式拆解为台基、踏道、柱础、立柱、额枋、雀替、
## 斑驳粉墙、山花木骨、格扇雕门（带门簪门槛铜铺首）、暖光支摘花窗（带披檐）、6 段反宇曲面黛瓦、
## 檐下排椽、筒瓦瓦当、正脊鸱吻、戗脊飞檐翘角、乌木金字匾额与八角宫灯。

const TAG_GLOW: float = 0.99
const TAG_ROOF_TILE: float = 0.85
const TAG_THATCH: float = 0.78
const TAG_PLASTER: float = 0.72
const TAG_TIMBER: float = 0.65
const TAG_WINDOW: float = 0.58
const TAG_DOOR: float = 0.52
const TAG_MASONRY: float = 0.45
const TAG_BRONZE: float = 0.35
const TAG_SCULPT: float = 0.25
const TAG_CONTACT_SKIRT: float = 0.05

const COL_PLASTER: Color = Color(1.00, 0.98, 0.94, TAG_PLASTER)
const COL_STONE: Color = Color(0.42, 0.45, 0.46, TAG_MASONRY)
const COL_STONE_DARK: Color = Color(0.29, 0.33, 0.34, TAG_MASONRY)
const COL_STONE_SCULPT: Color = Color(0.44, 0.48, 0.49, TAG_SCULPT)
const COL_TIMBER_DARK: Color = Color(0.28, 0.19, 0.13, TAG_TIMBER)
const COL_TIMBER_WARM: Color = Color(0.42, 0.29, 0.19, TAG_TIMBER)
const COL_TILE_DARK: Color = Color(0.22, 0.27, 0.31, TAG_ROOF_TILE)
const COL_RIDGE: Color = Color(0.30, 0.34, 0.37, TAG_SCULPT)
const COL_RIDGE_DARK: Color = Color(0.18, 0.22, 0.25, TAG_SCULPT)
const COL_THATCH: Color = Color(0.94, 0.90, 0.82, TAG_THATCH)
const COL_WINDOW: Color = Color(0.88, 0.74, 0.48, TAG_WINDOW)
const COL_DOOR: Color = Color(0.42, 0.28, 0.18, TAG_DOOR)
const COL_LANTERN_SILK: Color = Color(0.84, 0.34, 0.20, TAG_GLOW)
const COL_GOLD_TRIM: Color = Color(0.74, 0.60, 0.30, TAG_BRONZE)

static var _contact_mesh_cache: Dictionary = {}


## 发射带正立 UV 与构件级局部腔体/檐下/接地 AO（UV2.x）的有向四边面
static func add_upright_quad(
	st: SurfaceTool,
	tl: Vector3,
	tr_p: Vector3,
	br: Vector3,
	bl: Vector3,
	col: Color,
	uv_scale: Vector2 = Vector2.ONE,
	top_ao: float = 1.0,
	bot_ao: float = 1.0
) -> void:
	var n: Vector3 = (bl - tl).cross(tr_p - tl).normalized()
	if n.length_squared() < 0.0001:
		return
	var u0: Vector2 = Vector2(0.0, 0.0)
	var u1: Vector2 = Vector2(uv_scale.x, 0.0)
	var u2: Vector2 = Vector2(uv_scale.x, uv_scale.y)
	var u3: Vector2 = Vector2(0.0, uv_scale.y)
	ProceduralMeshLib3D.emit_oriented_tri(st, tl, tr_p, br, u0, u1, u2, n, n, n, col, col, col, Vector3(top_ao, top_ao, bot_ao))
	ProceduralMeshLib3D.emit_oriented_tri(st, tl, br, bl, u0, u2, u3, n, n, n, col, col, col, Vector3(top_ao, bot_ao, bot_ao))


## 发射带真实顶部微倒角（Chamfered Bevel 捕捉边缘高光）与局部接触 AO 的正立长方体
static func add_upright_box(
	st: SurfaceTool,
	center: Vector3,
	size: Vector3,
	col: Color,
	rot_y: float = 0.0,
	uv_scale: Vector2 = Vector2.ONE,
	top_ao: float = 1.0,
	bot_ao: float = 0.66
) -> void:
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	var b: Basis = Basis(Vector3.UP, rot_y)
	var bv: float = minf(0.026, minf(size.x, minf(size.y, size.z)) * 0.16)
	var has_bevel: bool = (bv >= 0.005 and col.a < 0.90)

	if not has_bevel:
		var t_nw0: Vector3 = center + b * Vector3(-hx, hy, -hz)
		var t_ne0: Vector3 = center + b * Vector3(hx, hy, -hz)
		var t_se0: Vector3 = center + b * Vector3(hx, hy, hz)
		var t_sw0: Vector3 = center + b * Vector3(-hx, hy, hz)
		var b_nw0: Vector3 = center + b * Vector3(-hx, -hy, -hz)
		var b_ne0: Vector3 = center + b * Vector3(hx, -hy, -hz)
		var b_se0: Vector3 = center + b * Vector3(hx, -hy, hz)
		var b_sw0: Vector3 = center + b * Vector3(-hx, -hy, hz)
		add_upright_quad(st, t_sw0, t_se0, b_se0, b_sw0, col, uv_scale, top_ao, bot_ao)
		add_upright_quad(st, t_ne0, t_nw0, b_nw0, b_ne0, col, uv_scale, top_ao, bot_ao)
		add_upright_quad(st, t_nw0, t_sw0, b_sw0, b_nw0, col, uv_scale, top_ao, bot_ao)
		add_upright_quad(st, t_se0, t_ne0, b_ne0, b_se0, col, uv_scale, top_ao, bot_ao)
		add_upright_quad(st, t_nw0, t_ne0, t_se0, t_sw0, col, uv_scale, top_ao, top_ao)
		add_upright_quad(st, b_sw0, b_se0, b_ne0, b_nw0, col, uv_scale, bot_ao, bot_ao)
		return

	var s_nw: Vector3 = center + b * Vector3(-hx, hy - bv, -hz)
	var s_ne: Vector3 = center + b * Vector3(hx, hy - bv, -hz)
	var s_se: Vector3 = center + b * Vector3(hx, hy - bv, hz)
	var s_sw: Vector3 = center + b * Vector3(-hx, hy - bv, hz)

	var c_nw: Vector3 = center + b * Vector3(-hx + bv, hy, -hz + bv)
	var c_ne: Vector3 = center + b * Vector3(hx - bv, hy, -hz + bv)
	var c_se: Vector3 = center + b * Vector3(hx - bv, hy, hz - bv)
	var c_sw: Vector3 = center + b * Vector3(-hx + bv, hy, hz - bv)

	var b_nw: Vector3 = center + b * Vector3(-hx, -hy, -hz)
	var b_ne: Vector3 = center + b * Vector3(hx, -hy, -hz)
	var b_se: Vector3 = center + b * Vector3(hx, -hy, hz)
	var b_sw: Vector3 = center + b * Vector3(-hx, -hy, hz)

	add_upright_quad(st, s_sw, s_se, b_se, b_sw, col, uv_scale, top_ao, bot_ao)
	add_upright_quad(st, s_ne, s_nw, b_nw, b_ne, col, uv_scale, top_ao, bot_ao)
	add_upright_quad(st, s_nw, s_sw, b_sw, b_nw, col, uv_scale, top_ao, bot_ao)
	add_upright_quad(st, s_se, s_ne, b_ne, b_se, col, uv_scale, top_ao, bot_ao)

	var bev_col: Color = Color(minf(0.96, col.r * 1.07), minf(0.96, col.g * 1.07), minf(0.96, col.b * 1.06), col.a)
	var bev_uv: Vector2 = Vector2(uv_scale.x, 0.08)
	add_upright_quad(st, c_sw, c_se, s_se, s_sw, bev_col, bev_uv, minf(1.0, top_ao * 1.05), top_ao)
	add_upright_quad(st, c_ne, c_nw, s_nw, s_ne, bev_col, bev_uv, minf(1.0, top_ao * 1.05), top_ao)
	add_upright_quad(st, c_nw, c_sw, s_sw, s_nw, bev_col, bev_uv, minf(1.0, top_ao * 1.05), top_ao)
	add_upright_quad(st, c_se, c_ne, s_ne, s_se, bev_col, bev_uv, minf(1.0, top_ao * 1.05), top_ao)

	add_upright_quad(st, c_nw, c_ne, c_se, c_sw, col, uv_scale, top_ao, top_ao)
	add_upright_quad(st, b_sw, b_se, b_ne, b_nw, col, uv_scale, bot_ao, bot_ao)


## 兼容占位（不再往不透明 SurfaceTool 内塞 Bayer 点阵）
static func add_ground_contact_skirt(
	_st: SurfaceTool,
	_center_pos: Vector3,
	_size_xz: Vector2,
	_skirt_w: float = 0.38,
	_rot_y: float = 0.0
) -> void:
	pass


## 挂载丝滑连续 Alpha 接地接触暗影裙边节点（零噪点软遮蔽！）
static func spawn_contact_shadow_skirt_node(
	parent: Node3D,
	size_xz: Vector2,
	skirt_w: float = 0.42,
	local_pos: Vector3 = Vector3.ZERO,
	strength: float = 1.0
) -> MeshInstance3D:
	if DisplayServer.get_name() == "headless":
		return null
	var skey: String = "skirt_%.2f_%.2f_%.2f_%.2f" % [size_xz.x, size_xz.y, skirt_w, strength]
	var smesh: ArrayMesh = null
	if _contact_mesh_cache.has(skey):
		smesh = _contact_mesh_cache[skey] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var hx: float = size_xz.x * 0.5
		var hz: float = size_xz.y * 0.5
		var c_in: Color = Color(1.0, 1.0, 1.0, strength)
		var c_out: Color = Color(1.0, 1.0, 1.0, 0.0)
		var in_pts: Array[Vector3] = [
			Vector3(-hx, 0.015, -hz),
			Vector3(hx, 0.015, -hz),
			Vector3(hx, 0.015, hz),
			Vector3(-hx, 0.015, hz),
		]
		var out_pts: Array[Vector3] = [
			Vector3(-hx - skirt_w, 0.012, -hz - skirt_w),
			Vector3(hx + skirt_w, 0.012, -hz - skirt_w),
			Vector3(hx + skirt_w, 0.012, hz + skirt_w),
			Vector3(-hx - skirt_w, 0.012, hz + skirt_w),
		]
		var up_n: Vector3 = Vector3.UP
		for i: int in range(4):
			var ni: int = (i + 1) % 4
			ProceduralMeshLib3D.emit_oriented_tri(st, in_pts[i], in_pts[ni], out_pts[ni], Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), up_n, up_n, up_n, c_in, c_in, c_out)
			ProceduralMeshLib3D.emit_oriented_tri(st, in_pts[i], out_pts[ni], out_pts[i], Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0), up_n, up_n, up_n, c_in, c_out, c_out)
		smesh = st.commit()
		_contact_mesh_cache[skey] = smesh
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "ContactShadowSkirt"
	mi.position = local_pos
	mi.mesh = smesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = ProceduralMeshLib3D.get_shared_contact_skirt_material()
	parent.add_child(mi)
	return mi


## 挂载丝滑连续圆盘接触暗影节点（用于牌坊柱础、古树盘根、竹林根丛与角色双足接地！）
static func spawn_contact_shadow_disc_node(
	parent: Node3D,
	radius: float = 0.55,
	strength: float = 0.85,
	local_pos: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	if DisplayServer.get_name() == "headless":
		return null
	var dkey: String = "disc_%.2f_%.2f" % [radius, strength]
	var dmesh: ArrayMesh = null
	if _contact_mesh_cache.has(dkey):
		dmesh = _contact_mesh_cache[dkey] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c: Color = Color(1.0, 1.0, 1.0, strength)
		var up_n: Vector3 = Vector3.UP
		var p0: Vector3 = Vector3(-radius, 0.014, -radius)
		var p1: Vector3 = Vector3(radius, 0.014, -radius)
		var p2: Vector3 = Vector3(radius, 0.014, radius)
		var p3: Vector3 = Vector3(-radius, 0.014, radius)
		ProceduralMeshLib3D.emit_oriented_tri(st, p0, p1, p2, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), up_n, up_n, up_n, c, c, c)
		ProceduralMeshLib3D.emit_oriented_tri(st, p0, p2, p3, Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0), up_n, up_n, up_n, c, c, c)
		dmesh = st.commit()
		_contact_mesh_cache[dkey] = dmesh
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "ContactShadowDisc"
	mi.position = local_pos
	mi.mesh = dmesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = ProceduralMeshLib3D.get_shared_contact_disc_material()
	parent.add_child(mi)
	return mi


## 绘制八角红绸宫灯（黑漆木骨 + 透光红绸灯芯 + 金穗）
static func add_palace_lantern(st: SurfaceTool, hang_top: Vector3, scale_s: float = 1.0) -> void:
	var cord_bot: Vector3 = hang_top - Vector3(0.0, 0.22 * scale_s, 0.0)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, cord_bot, hang_top, 0.018 * scale_s, 0.018 * scale_s, 6, COL_TIMBER_DARK, COL_TIMBER_DARK, false)
	var cap_top: Vector3 = cord_bot
	var cap_bot: Vector3 = cap_top - Vector3(0.0, 0.08 * scale_s, 0.0)
	var body_bot: Vector3 = cap_bot - Vector3(0.0, 0.34 * scale_s, 0.0)
	var base_bot: Vector3 = body_bot - Vector3(0.0, 0.07 * scale_s, 0.0)
	var tassel_bot: Vector3 = base_bot - Vector3(0.0, 0.22 * scale_s, 0.0)

	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, cap_bot, cap_top, 0.19 * scale_s, 0.07 * scale_s, 8, COL_TIMBER_DARK, COL_TIMBER_DARK)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, body_bot, cap_bot, 0.16 * scale_s, 0.18 * scale_s, 8, COL_LANTERN_SILK, COL_LANTERN_SILK)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, base_bot, body_bot, 0.08 * scale_s, 0.15 * scale_s, 8, COL_TIMBER_DARK, COL_TIMBER_DARK)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, tassel_bot, base_bot, 0.012 * scale_s, 0.032 * scale_s, 6, COL_GOLD_TRIM, COL_GOLD_TRIM, false)


## 绘制宋明 6 段反宇悬链曲面双坡黛瓦屋顶（含檐下排椽、筒瓦肋、檐口瓦当、正脊、鸱吻与四隅飞檐翘角！）
static func build_swept_tiled_roof_st(
	st: SurfaceTool,
	span_x: float,
	span_z: float,
	eave_y: float,
	ridge_h: float,
	upturn: float = 0.32
) -> void:
	var hx: float = span_x * 0.5
	var hz: float = span_z * 0.5
	var segs_u: int = 8
	var segs_v: int = 6

	# 1. 檐下木檩与整齐藏于瓦檐下方的杉木椽头 + 檐口圆形青黛瓦当（绝不向上穿透瓦面！）
	add_upright_box(st, Vector3(0.0, eave_y + ridge_h - 0.10, 0.0), Vector3(span_x - 0.24, 0.14, 0.16), COL_TIMBER_DARK)
	var rafter_cnt: int = maxi(9, int(round(span_x * 2.2)))
	for ri: int in range(rafter_cnt):
		var rx: float = lerpf(-hx + 0.28, hx - 0.28, float(ri) / float(rafter_cnt - 1))
		var c_lift: float = pow(absf(rx) / maxf(0.5, hx), 2.5) * upturn
		for sgn_z: float in [-1.0, 1.0]:
			var r_in: Vector3 = Vector3(rx, eave_y + 0.06 + c_lift * 0.55, sgn_z * (hz * 0.72))
			var r_out: Vector3 = Vector3(rx, eave_y - 0.065 + c_lift, sgn_z * (hz + 0.02))
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, r_in, r_out, 0.036, 0.030, 6, COL_TIMBER_DARK, COL_TIMBER_WARM)
			# 檐口圆形青黛瓦当（紧贴瓦口上沿，采用统一 TAG_SCULPT 杜绝材质串号！）
			var wadang_p: Vector3 = Vector3(rx, eave_y + 0.015 + c_lift, sgn_z * (hz + 0.035))
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, wadang_p - Vector3(0.0, 0.0, sgn_z * 0.05), wadang_p, 0.044, 0.044, 8, COL_RIDGE_DARK, COL_RIDGE)

	# 2. 前后两坡 6 段悬链反宇曲面瓦顶（UV 精确映射 22 列筒瓦与 13 层叠瓦）
	for side_s: float in [-1.0, 1.0]:
		for iu: int in range(segs_u):
			var u0: float = float(iu) / float(segs_u)
			var u1: float = float(iu + 1) / float(segs_u)
			var x0: float = lerpf(-hx, hx, u0)
			var x1: float = lerpf(-hx, hx, u1)
			var lift_u0: float = pow(absf(u0 - 0.5) * 2.0, 2.5) * upturn
			var lift_u1: float = pow(absf(u1 - 0.5) * 2.0, 2.5) * upturn

			for iv: int in range(segs_v):
				var v0: float = float(iv) / float(segs_v) # 0 = 正脊, 1 = 檐口
				var v1: float = float(iv + 1) / float(segs_v)
				# 宋式“举折”反宇下凹曲线：(1 - v)^1.42
				var h00: float = eave_y + pow(1.0 - v0, 1.42) * ridge_h + lift_u0 * pow(v0, 1.5)
				var h10: float = eave_y + pow(1.0 - v0, 1.42) * ridge_h + lift_u1 * pow(v0, 1.5)
				var h01: float = eave_y + pow(1.0 - v1, 1.42) * ridge_h + lift_u0 * pow(v1, 1.5)
				var h11: float = eave_y + pow(1.0 - v1, 1.42) * ridge_h + lift_u1 * pow(v1, 1.5)

				var flare0: float = 1.0 + 0.04 * pow(absf(u0 - 0.5) * 2.0, 2.0) * v0
				var flare1: float = 1.0 + 0.04 * pow(absf(u1 - 0.5) * 2.0, 2.0) * v1
				var z00: float = side_s * v0 * hz * flare0
				var z10: float = side_s * v0 * hz * (1.0 + 0.04 * pow(absf(u1 - 0.5) * 2.0, 2.0) * v0)
				var z01: float = side_s * v1 * hz * (1.0 + 0.04 * pow(absf(u0 - 0.5) * 2.0, 2.0) * v1)
				var z11: float = side_s * v1 * hz * flare1

				var p00: Vector3 = Vector3(x0, h00, z00)
				var p10: Vector3 = Vector3(x1, h10, z10)
				var p11: Vector3 = Vector3(x1, h11, z11)
				var p01: Vector3 = Vector3(x0, h01, z01)

				var n_quad: Vector3 = Vector3(0.0, 0.88, side_s * 0.48).normalized()
				if side_s > 0.0:
					ProceduralMeshLib3D.emit_oriented_tri(st, p00, p10, p11, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), n_quad, n_quad, n_quad, COL_TILE_DARK, COL_TILE_DARK, COL_TILE_DARK)
					ProceduralMeshLib3D.emit_oriented_tri(st, p00, p11, p01, Vector2(u0, v0), Vector2(u1, v1), Vector2(u0, v1), n_quad, n_quad, n_quad, COL_TILE_DARK, COL_TILE_DARK, COL_TILE_DARK)
				else:
					ProceduralMeshLib3D.emit_oriented_tri(st, p10, p00, p01, Vector2(1.0 - u1, v0), Vector2(1.0 - u0, v0), Vector2(1.0 - u0, v1), n_quad, n_quad, n_quad, COL_TILE_DARK, COL_TILE_DARK, COL_TILE_DARK)
					ProceduralMeshLib3D.emit_oriented_tri(st, p10, p01, p11, Vector2(1.0 - u1, v0), Vector2(1.0 - u0, v1), Vector2(1.0 - u1, v1), n_quad, n_quad, n_quad, COL_TILE_DARK, COL_TILE_DARK, COL_TILE_DARK)

	# 3. 镂空叠砖正脊（Main Ridge）+ 两端上翘鸱吻（统一 TAG_SCULPT 纯净青灰石脊！）
	var ridge_top_y: float = eave_y + ridge_h
	add_upright_box(st, Vector3(0.0, ridge_top_y + 0.09, 0.0), Vector3(span_x + 0.10, 0.18, 0.22), COL_RIDGE)
	add_upright_box(st, Vector3(0.0, ridge_top_y + 0.21, 0.0), Vector3(span_x + 0.22, 0.08, 0.26), COL_RIDGE_DARK)
	for sgn_x: float in [-1.0, 1.0]:
		var cw_base: Vector3 = Vector3(sgn_x * (hx + 0.02), ridge_top_y + 0.16, 0.0)
		var cw_tip: Vector3 = Vector3(sgn_x * (hx + 0.26), ridge_top_y + 0.54, 0.0)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, cw_base, cw_tip, 0.13, 0.04, 7, COL_RIDGE, COL_RIDGE_DARK)

	# 4. 四隅垂脊与飞檐翘角戗脊（Swept Upturned Corner Ridges）
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var r_start: Vector3 = Vector3(sx * (hx - 0.08), ridge_top_y + 0.08, 0.0)
			var r_mid: Vector3 = Vector3(sx * hx, eave_y + ridge_h * 0.36 + upturn * 0.25, sz * hz * 0.56)
			var r_end: Vector3 = Vector3(sx * (hx + 0.16), eave_y + upturn + 0.16, sz * (hz + 0.14))
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, r_start, r_mid, 0.09, 0.08, 6, COL_RIDGE, COL_RIDGE)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, r_mid, r_end, 0.08, 0.035, 6, COL_RIDGE, COL_RIDGE_DARK)


## 绘制宋明真单脊歇山顶（上层双坡收短正脊+两侧山花墙+四向连贯披水裙坡与四隅飞檐翘角，零叠屋重脊）
static func build_xie_shan_tiled_roof_st(
	st: SurfaceTool,
	span_x: float,
	span_z: float,
	eave_y: float,
	ridge_h: float,
	upturn: float = 0.28
) -> void:
	var hx: float = span_x * 0.5
	var hz: float = span_z * 0.5
	var v_g: float = 0.44
	var hx_top: float = hx * 0.50
	var hz_mid: float = hz * v_g
	var ridge_top_y: float = eave_y + ridge_h
	var mid_y: float = eave_y + pow(1.0 - v_g, 1.42) * ridge_h

	# 1. 上半部矩形双坡瓦顶（X in [-hx_top, +hx_top]）
	var segs_top_u: int = 5
	var segs_top_v: int = 3
	for side_s: float in [-1.0, 1.0]:
		for iu: int in range(segs_top_u):
			var u0: float = float(iu) / float(segs_top_u)
			var u1: float = float(iu + 1) / float(segs_top_u)
			var x0: float = lerpf(-hx_top, hx_top, u0)
			var x1: float = lerpf(-hx_top, hx_top, u1)
			for iv: int in range(segs_top_v):
				var t0: float = float(iv) / float(segs_top_v)
				var t1: float = float(iv + 1) / float(segs_top_v)
				var v0: float = t0 * v_g
				var v1: float = t1 * v_g
				var h0: float = eave_y + pow(1.0 - v0, 1.42) * ridge_h
				var h1: float = eave_y + pow(1.0 - v1, 1.42) * ridge_h
				var z0: float = side_s * v0 * hz
				var z1: float = side_s * v1 * hz
				var p00 := Vector3(x0, h0, z0)
				var p10 := Vector3(x1, h0, z0)
				var p11 := Vector3(x1, h1, z1)
				var p01 := Vector3(x0, h1, z1)
				var nq := Vector3(0.0, 0.88, side_s * 0.48).normalized()
				var uv_u0: float = 0.25 + u0 * 0.50
				var uv_u1: float = 0.25 + u1 * 0.50
				if side_s > 0.0:
					ProceduralMeshLib3D.emit_oriented_tri(st, p00, p10, p11, Vector2(uv_u0, v0), Vector2(uv_u1, v0), Vector2(uv_u1, v1), nq, nq, nq, COL_TILE_DARK, COL_TILE_DARK, COL_TILE_DARK)
					ProceduralMeshLib3D.emit_oriented_tri(st, p00, p11, p01, Vector2(uv_u0, v0), Vector2(uv_u1, v1), Vector2(uv_u0, v1), nq, nq, nq, COL_TILE_DARK, COL_TILE_DARK, COL_TILE_DARK)
				else:
					ProceduralMeshLib3D.emit_oriented_tri(st, p10, p00, p01, Vector2(1.0 - uv_u1, v0), Vector2(1.0 - uv_u0, v0), Vector2(1.0 - uv_u0, v1), nq, nq, nq, COL_TILE_DARK, COL_TILE_DARK, COL_TILE_DARK)
					ProceduralMeshLib3D.emit_oriented_tri(st, p10, p01, p11, Vector2(1.0 - uv_u1, v0), Vector2(1.0 - uv_u0, v1), Vector2(1.0 - uv_u1, v1), nq, nq, nq, COL_TILE_DARK, COL_TILE_DARK, COL_TILE_DARK)

	# 2. 左右三角形山花粉墙与悬鱼博风木骨
	for sx_g: float in [-1.0, 1.0]:
		var gx: float = sx_g * hx_top
		var gt := Vector3(gx, ridge_top_y, 0.0)
		var g_f := Vector3(gx, mid_y - 0.04, hz_mid)
		var g_b := Vector3(gx, mid_y - 0.04, -hz_mid)
		var gn := Vector3(sx_g, 0.0, 0.0)
		if sx_g > 0.0:
			ProceduralMeshLib3D.emit_oriented_tri(st, gt, g_b, g_f, Vector2(0.5, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0), gn, gn, gn, COL_PLASTER, COL_PLASTER, COL_PLASTER)
		else:
			ProceduralMeshLib3D.emit_oriented_tri(st, gt, g_f, g_b, Vector2(0.5, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0), gn, gn, gn, COL_PLASTER, COL_PLASTER, COL_PLASTER)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, gt + Vector3(0.0, 0.04, 0.0), g_f + Vector3(0.0, 0.04, 0.04), 0.065, 0.055, 6, COL_RIDGE, COL_RIDGE)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, gt + Vector3(0.0, 0.04, 0.0), g_b - Vector3(0.0, -0.04, 0.04), 0.065, 0.055, 6, COL_RIDGE, COL_RIDGE)

	# 3. 四向连贯披水裙坡（前后坡 + 左右坡，v in [v_g, 1.0]，零叠瓦折痕）
	var segs_s_u: int = 8
	var segs_s_v: int = 4
	for face_idx: int in range(4):
		var is_fb: bool = (face_idx < 2)
		var sgn_f: float = 1.0 if (face_idx == 0 or face_idx == 2) else -1.0
		for iu: int in range(segs_s_u):
			var u0: float = float(iu) / float(segs_s_u)
			var u1: float = float(iu + 1) / float(segs_s_u)
			var edge_w0: float = pow(absf(u0 - 0.5) * 2.0, 2.5) * upturn
			var edge_w1: float = pow(absf(u1 - 0.5) * 2.0, 2.5) * upturn
			for iv: int in range(segs_s_v):
				var t0: float = float(iv) / float(segs_s_v)
				var t1: float = float(iv + 1) / float(segs_s_v)
				var v0: float = lerpf(v_g, 1.0, t0)
				var v1: float = lerpf(v_g, 1.0, t1)
				var hx0: float = lerpf(hx_top, hx, t0)
				var hx1: float = lerpf(hx_top, hx, t1)
				var hz0: float = lerpf(hz_mid, hz, t0)
				var hz1: float = lerpf(hz_mid, hz, t1)
				var h00: float = eave_y + pow(1.0 - v0, 1.42) * ridge_h + edge_w0 * pow(t0, 1.5)
				var h10: float = eave_y + pow(1.0 - v0, 1.42) * ridge_h + edge_w1 * pow(t0, 1.5)
				var h01: float = eave_y + pow(1.0 - v1, 1.42) * ridge_h + edge_w0 * pow(t1, 1.5)
				var h11: float = eave_y + pow(1.0 - v1, 1.42) * ridge_h + edge_w1 * pow(t1, 1.5)
				var p00: Vector3
				var p10: Vector3
				var p11: Vector3
				var p01: Vector3
				var nq: Vector3
				if is_fb:
					p00 = Vector3(lerpf(-hx0, hx0, u0), h00, sgn_f * hz0)
					p10 = Vector3(lerpf(-hx0, hx0, u1), h10, sgn_f * hz0)
					p11 = Vector3(lerpf(-hx1, hx1, u1), h11, sgn_f * hz1)
					p01 = Vector3(lerpf(-hx1, hx1, u0), h01, sgn_f * hz1)
					nq = Vector3(0.0, 0.86, sgn_f * 0.51).normalized()
				else:
					p00 = Vector3(sgn_f * hx0, h00, lerpf(hz0, -hz0, u0))
					p10 = Vector3(sgn_f * hx0, h10, lerpf(hz0, -hz0, u1))
					p11 = Vector3(sgn_f * hx1, h11, lerpf(hz1, -hz1, u1))
					p01 = Vector3(sgn_f * hx1, h01, lerpf(hz1, -hz1, u0))
					nq = Vector3(sgn_f * 0.51, 0.86, 0.0).normalized()
				if sgn_f > 0.0:
					ProceduralMeshLib3D.emit_oriented_tri(st, p00, p10, p11, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), nq, nq, nq, COL_TILE_DARK, COL_TILE_DARK, COL_TILE_DARK)
					ProceduralMeshLib3D.emit_oriented_tri(st, p00, p11, p01, Vector2(u0, v0), Vector2(u1, v1), Vector2(u0, v1), nq, nq, nq, COL_TILE_DARK, COL_TILE_DARK, COL_TILE_DARK)
				else:
					ProceduralMeshLib3D.emit_oriented_tri(st, p10, p00, p01, Vector2(1.0 - u1, v0), Vector2(1.0 - u0, v0), Vector2(1.0 - u0, v1), nq, nq, nq, COL_TILE_DARK, COL_TILE_DARK, COL_TILE_DARK)
					ProceduralMeshLib3D.emit_oriented_tri(st, p10, p01, p11, Vector2(1.0 - u1, v0), Vector2(1.0 - u0, v1), Vector2(1.0 - u1, v1), nq, nq, nq, COL_TILE_DARK, COL_TILE_DARK, COL_TILE_DARK)

	# 4. 前后檐口杉木椽头 + 青黛瓦当 + 单正脊鸱吻 + 四隅戗脊翘角
	var rafter_cnt: int = maxi(8, int(round(span_x * 2.0)))
	for ri: int in range(rafter_cnt):
		var rx: float = lerpf(-hx + 0.28, hx - 0.28, float(ri) / float(rafter_cnt - 1))
		var c_lift: float = pow(absf(rx) / maxf(0.5, hx), 2.5) * upturn
		for sgn_z: float in [-1.0, 1.0]:
			var r_in := Vector3(rx, eave_y + 0.05 + c_lift * 0.55, sgn_z * (hz * 0.76))
			var r_out := Vector3(rx, eave_y - 0.06 + c_lift, sgn_z * (hz + 0.02))
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, r_in, r_out, 0.032, 0.028, 6, COL_TIMBER_DARK, COL_TIMBER_WARM)
			var wadang_p := Vector3(rx, eave_y + 0.015 + c_lift, sgn_z * (hz + 0.03))
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, wadang_p - Vector3(0.0, 0.0, sgn_z * 0.04), wadang_p, 0.040, 0.040, 8, COL_RIDGE_DARK, COL_RIDGE)

	add_upright_box(st, Vector3(0.0, ridge_top_y + 0.08, 0.0), Vector3(hx_top * 2.0 + 0.08, 0.16, 0.20), COL_RIDGE)
	add_upright_box(st, Vector3(0.0, ridge_top_y + 0.18, 0.0), Vector3(hx_top * 2.0 + 0.18, 0.07, 0.24), COL_RIDGE_DARK)
	for sgn_x: float in [-1.0, 1.0]:
		var cw_base := Vector3(sgn_x * (hx_top + 0.02), ridge_top_y + 0.14, 0.0)
		var cw_tip := Vector3(sgn_x * (hx_top + 0.20), ridge_top_y + 0.44, 0.0)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, cw_base, cw_tip, 0.11, 0.035, 7, COL_RIDGE, COL_RIDGE_DARK)
		for sgn_z2: float in [-1.0, 1.0]:
			var hip_s := Vector3(sgn_x * hx_top, mid_y + 0.04, sgn_z2 * hz_mid)
			var hip_m := Vector3(sgn_x * lerpf(hx_top, hx, 0.62), lerpf(mid_y, eave_y + upturn * 0.35, 0.60), sgn_z2 * lerpf(hz_mid, hz, 0.62))
			var hip_e := Vector3(sgn_x * (hx + 0.14), eave_y + upturn + 0.14, sgn_z2 * (hz + 0.12))
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, hip_s, hip_m, 0.075, 0.068, 6, COL_RIDGE, COL_RIDGE)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, hip_m, hip_e, 0.068, 0.032, 6, COL_RIDGE, COL_RIDGE_DARK)


## 绘制仅贴外墙四面的二层窄腰檐（环状外挑，绝不在屋内生出第二道正脊与鸱吻）
static func build_perimeter_waist_eave_st(
	st: SurfaceTool,
	inner_wx: float,
	inner_wz: float,
	eave_y: float,
	skirt_drop: float = 0.22,
	overhang: float = 0.38
) -> void:
	var hx_in: float = inner_wx * 0.5 - 0.02
	var hz_in: float = inner_wz * 0.5 - 0.02
	var hx_out: float = inner_wx * 0.5 + overhang
	var hz_out: float = inner_wz * 0.5 + overhang
	var y_in: float = eave_y + skirt_drop
	var segs: int = 6
	for face_i: int in range(4):
		var is_fb: bool = (face_i < 2)
		var sgn_f: float = 1.0 if (face_i == 0 or face_i == 2) else -1.0
		for iu: int in range(segs):
			var u0: float = float(iu) / float(segs)
			var u1: float = float(iu + 1) / float(segs)
			var c_l0: float = pow(absf(u0 - 0.5) * 2.0, 2.2) * 0.06
			var c_l1: float = pow(absf(u1 - 0.5) * 2.0, 2.2) * 0.06
			var p00: Vector3
			var p10: Vector3
			var p11: Vector3
			var p01: Vector3
			var nq: Vector3
			if is_fb:
				p00 = Vector3(lerpf(-hx_in, hx_in, u0), y_in, sgn_f * hz_in)
				p10 = Vector3(lerpf(-hx_in, hx_in, u1), y_in, sgn_f * hz_in)
				p11 = Vector3(lerpf(-hx_out, hx_out, u1), eave_y + c_l1, sgn_f * hz_out)
				p01 = Vector3(lerpf(-hx_out, hx_out, u0), eave_y + c_l0, sgn_f * hz_out)
				nq = Vector3(0.0, 0.85, sgn_f * 0.52).normalized()
			else:
				p00 = Vector3(sgn_f * hx_in, y_in, lerpf(hz_in, -hz_in, u0))
				p10 = Vector3(sgn_f * hx_in, y_in, lerpf(hz_in, -hz_in, u1))
				p11 = Vector3(sgn_f * hx_out, eave_y + c_l1, lerpf(hz_out, -hz_out, u1))
				p01 = Vector3(sgn_f * hx_out, eave_y + c_l0, lerpf(hz_out, -hz_out, u0))
				nq = Vector3(sgn_f * 0.52, 0.85, 0.0).normalized()
			if sgn_f > 0.0:
				ProceduralMeshLib3D.emit_oriented_tri(st, p00, p10, p11, Vector2(u0, 0.60), Vector2(u1, 0.60), Vector2(u1, 0.96), nq, nq, nq, COL_TILE_DARK, COL_TILE_DARK, COL_TILE_DARK)
				ProceduralMeshLib3D.emit_oriented_tri(st, p00, p11, p01, Vector2(u0, 0.60), Vector2(u1, 0.96), Vector2(u0, 0.96), nq, nq, nq, COL_TILE_DARK, COL_TILE_DARK, COL_TILE_DARK)
			else:
				ProceduralMeshLib3D.emit_oriented_tri(st, p10, p00, p01, Vector2(1.0 - u1, 0.60), Vector2(1.0 - u0, 0.60), Vector2(1.0 - u0, 0.96), nq, nq, nq, COL_TILE_DARK, COL_TILE_DARK, COL_TILE_DARK)
				ProceduralMeshLib3D.emit_oriented_tri(st, p10, p01, p11, Vector2(1.0 - u1, 0.60), Vector2(1.0 - u0, 0.96), Vector2(1.0 - u1, 0.96), nq, nq, nq, COL_TILE_DARK, COL_TILE_DARK, COL_TILE_DARK)
	for sx_e: float in [-1.0, 1.0]:
		for sz_e: float in [-1.0, 1.0]:
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(
				st,
				Vector3(sx_e * hx_in, y_in + 0.02, sz_e * hz_in),
				Vector3(sx_e * (hx_out + 0.05), eave_y + 0.08, sz_e * (hz_out + 0.05)),
				0.048,
				0.026,
				6,
				COL_RIDGE,
				COL_RIDGE_DARK
			)


static var _plaque_cache: Dictionary = {}


## 挂载带真实乌木金字贴图的独立牌匾节点
static func attach_calligraphy_plaque(
	parent: Node3D,
	local_pos: Vector3,
	size_xy: Vector2,
	rot_y: float,
	plaque_kind: String
) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tex: Texture2D = ProceduralTexAtelier3D.get_plaque_tex(plaque_kind)
	if tex == null:
		return
	var pkey: String = "%s_%.2f_%.2f" % [plaque_kind, size_xy.x, size_xy.y]
	var frame_mesh: ArrayMesh = null
	var face_mesh: ArrayMesh = null
	var mat_p: ShaderMaterial = null
	if _plaque_cache.has(pkey):
		var pd: Dictionary = _plaque_cache[pkey] as Dictionary
		frame_mesh = pd["frame"] as ArrayMesh
		face_mesh = pd["face"] as ArrayMesh
		mat_p = pd["mat"] as ShaderMaterial
	else:
		var fst: SurfaceTool = SurfaceTool.new()
		fst.begin(Mesh.PRIMITIVE_TRIANGLES)
		add_upright_box(fst, Vector3(0.0, 0.0, -0.04), Vector3(size_xy.x + 0.10, size_xy.y + 0.08, 0.07), COL_TIMBER_DARK)
		frame_mesh = fst.commit()

		var qst: SurfaceTool = SurfaceTool.new()
		qst.begin(Mesh.PRIMITIVE_TRIANGLES)
		var hw: float = size_xy.x * 0.5
		var hh: float = size_xy.y * 0.5
		add_upright_quad(
			qst,
			Vector3(-hw, hh, 0.008),
			Vector3(hw, hh, 0.008),
			Vector3(hw, -hh, 0.008),
			Vector3(-hw, -hh, 0.008),
			Color(1.0, 1.0, 1.0, 0.25)
		)
		face_mesh = qst.commit()

		mat_p = ShaderMaterial.new()
		mat_p.shader = load("res://src/presentation/shaders_3d/cel_ink_arch.gdshader") as Shader
		mat_p.set_shader_parameter("use_albedo_tex", true)
		mat_p.set_shader_parameter("albedo_tex", tex)
		_plaque_cache[pkey] = {"frame": frame_mesh, "face": face_mesh, "mat": mat_p}

	var holder: Node3D = Node3D.new()
	holder.name = "CalligraphyPlaque_" + plaque_kind
	holder.position = local_pos
	holder.rotation.y = rot_y
	parent.add_child(holder)

	var f_mi: MeshInstance3D = MeshInstance3D.new()
	f_mi.mesh = frame_mesh
	f_mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	holder.add_child(f_mi)

	var q_mi: MeshInstance3D = MeshInstance3D.new()
	q_mi.mesh = face_mesh
	q_mi.material_override = mat_p
	holder.add_child(q_mi)


## ==================== 1. 宋明江南粉墙黛瓦民居 / 正堂 (20 构件全装) ====================

static var _hall_mesh_cache: Dictionary = {}


static func spawn_song_hall(
	parent: Node3D,
	node_name: String,
	pos_3d: Vector3,
	footprint: Vector3, # (width_x, wall_height_y, depth_z)
	rot_y_deg: float,
	roof_ridge_h: float = 1.55,
	has_lanterns: bool = false,
	plaque_kind: String = "",
	variant: Dictionary = {}
) -> Dictionary:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var roof_mat: ShaderMaterial = ProceduralMeshLib3D.make_fading_roof_material()
	if DisplayServer.get_name() == "headless":
		return {"root": root, "roof_mat": roof_mat}

	var wx: float = footprint.x
	var wy: float = footprint.y
	var wz: float = footprint.z
	var roof_style: String = str(variant.get("roof_style", "xuan_shan"))
	var stories: int = clampi(int(variant.get("stories", 1)), 1, 2)
	var addon: String = str(variant.get("addon", "none"))
	var door_off_x: float = clampf(float(variant.get("door_offset_x", 0.0)), -wx * 0.24, wx * 0.24)
	var plinth_h: float = 0.44
	var door_h: float = minf((wy * 0.48) if stories == 2 else (wy * 0.68), 2.02)
	var step_w: float = minf(wx * 0.36, 1.95)
	var cache_key: String = "%.2f_%.2f_%.2f_%.2f_%d_%s_%d_%s_%.2f" % [
		wx, wy, wz, roof_ridge_h, 1 if has_lanterns else 0, roof_style, stories, addon, door_off_x
	]

	var body_mesh: ArrayMesh = null
	var roof_mesh: ArrayMesh = null
	if _hall_mesh_cache.has(cache_key):
		var cached_d: Dictionary = _hall_mesh_cache[cache_key] as Dictionary
		body_mesh = cached_d["body"] as ArrayMesh
		roof_mesh = cached_d["roof"] as ArrayMesh
	else:
		var body_st: SurfaceTool = SurfaceTool.new()
		body_st.begin(Mesh.PRIMITIVE_TRIANGLES)

		# 1) 须弥座双层倒角青石台基
		add_upright_box(body_st, Vector3(0.0, plinth_h * 0.42, 0.0), Vector3(wx + 0.36, plinth_h * 0.84, wz + 0.36), COL_STONE_DARK, 0.0, Vector2.ONE, 0.90, 0.52)
		add_upright_box(body_st, Vector3(0.0, plinth_h * 0.92, 0.0), Vector3(wx + 0.44, plinth_h * 0.18, wz + 0.44), COL_STONE, 0.0, Vector2.ONE, 0.96, 0.72)

		# 2) 正面三级倒角踏道石阶 + 两侧垂带石与抱鼓石（跟随门位偏移）
		for si: int in range(3):
			var sh: float = plinth_h * float(3 - si) / 3.0
			var sz_off: float = wz * 0.5 + 0.22 + float(si) * 0.24
			add_upright_box(body_st, Vector3(door_off_x, sh * 0.5, sz_off), Vector3(step_w, sh, 0.26), COL_STONE, 0.0, Vector2.ONE, 0.90, 0.50)
		for sgn_st: float in [-1.0, 1.0]:
			var sx_d: float = door_off_x + sgn_st * (step_w * 0.5 + 0.10)
			add_upright_box(body_st, Vector3(sx_d, plinth_h * 0.45, wz * 0.5 + 0.46), Vector3(0.16, plinth_h * 0.88, 0.76), COL_STONE_DARK, 0.0, Vector2.ONE, 0.94, 0.52)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(
				body_st,
				Vector3(sx_d - 0.07, plinth_h + 0.22, wz * 0.5 + 0.22),
				Vector3(sx_d + 0.07, plinth_h + 0.22, wz * 0.5 + 0.22),
				0.20, 0.20, 10, COL_STONE, COL_STONE
			)

		# 3) 内退斑驳粉墙主体
		var wall_w: float = wx - 0.26
		var wall_d: float = wz - 0.26
		var wall_h: float = wy - 0.06
		add_upright_box(body_st, Vector3(0.0, plinth_h + wall_h * 0.5, 0.0), Vector3(wall_w, wall_h, wall_d), COL_PLASTER, 0.0, Vector2.ONE, 0.56, 0.68)

		# 4) 山墙制式：硬山徽派三叠马头墙 vs 悬山/歇山山花三角墙
		var gable_top_y: float = plinth_h + wy + roof_ridge_h * 0.86
		var gable_eave_y: float = plinth_h + wall_h
		for sgn_gx: float in [-1.0, 1.0]:
			var gx: float = sgn_gx * (wall_w * 0.5 - 0.02)
			var n_g: Vector3 = Vector3(sgn_gx, 0.0, 0.0)
			var p_top: Vector3 = Vector3(gx, gable_top_y, 0.0)
			var p_l: Vector3 = Vector3(gx, gable_eave_y, -wall_d * 0.48)
			var p_r: Vector3 = Vector3(gx, gable_eave_y, wall_d * 0.48)
			ProceduralMeshLib3D.emit_oriented_tri(body_st, p_top, p_r, p_l, Vector2(0.5, 0.05), Vector2(1.0, 0.80), Vector2(0.0, 0.80), n_g, n_g, n_g, COL_PLASTER, COL_PLASTER, COL_PLASTER, Vector3(0.54, 0.64, 0.64))
			if roof_style == "ying_shan_matou":
				# 徽派三叠阶梯粉墙黛瓦马头墙（明显高于主脊端头，轮廓一眼区分！）
				var mt_x: float = sgn_gx * (wx * 0.5 + 0.06)
				for tier_i: int in range(3):
					var z_span: float = (wz + 0.24) * (1.0 - float(tier_i) * 0.28)
					var tier_top: float = gable_eave_y + 0.42 + float(tier_i) * 0.46
					var tier_h: float = tier_top - plinth_h
					add_upright_box(body_st, Vector3(mt_x, plinth_h + tier_h * 0.5, 0.0), Vector3(0.20, tier_h, z_span), COL_PLASTER, 0.0, Vector2.ONE, 0.88, 0.66)
					add_upright_box(body_st, Vector3(mt_x, tier_top + 0.06, 0.0), Vector3(0.28, 0.12, z_span + 0.16), COL_TILE_DARK, 0.0, Vector2.ONE, 0.95, 0.80)
			else:
				var gx_b: float = gx + sgn_gx * 0.05
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(body_st, Vector3(gx_b, gable_eave_y, 0.0), Vector3(gx_b, gable_top_y - 0.05, 0.0), 0.055, 0.05, 6, COL_TIMBER_DARK, COL_TIMBER_DARK)
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(body_st, Vector3(gx_b, gable_eave_y, -wall_d * 0.46), Vector3(gx_b, gable_top_y, 0.0), 0.055, 0.05, 6, COL_TIMBER_DARK, COL_TIMBER_DARK)
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(body_st, Vector3(gx_b, gable_eave_y, wall_d * 0.46), Vector3(gx_b, gable_top_y, 0.0), 0.055, 0.05, 6, COL_TIMBER_DARK, COL_TIMBER_DARK)

		# 5) 檐柱 + 二层阁楼美人靠栏杆（若 stories == 2）
		var col_xs: Array[float] = [-wx * 0.48, door_off_x - step_w * 0.52, door_off_x + step_w * 0.52, wx * 0.48]
		for cx: float in col_xs:
			for cz_s: float in [-1.0, 1.0]:
				if absf(cx) < wx * 0.40 and cz_s < 0.0:
					continue
				var cz: float = cz_s * wz * 0.48
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(body_st, Vector3(cx, plinth_h, cz), Vector3(cx, plinth_h + 0.15, cz), 0.15, 0.11, 10, COL_STONE_DARK, COL_STONE)
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(body_st, Vector3(cx, plinth_h + 0.14, cz), Vector3(cx, plinth_h + wy, cz), 0.095, 0.088, 10, COL_TIMBER_DARK, COL_TIMBER_WARM)

		add_upright_box(body_st, Vector3(0.0, plinth_h + wy - 0.10, wz * 0.48), Vector3(wx, 0.16, 0.14), COL_TIMBER_DARK)
		add_upright_box(body_st, Vector3(0.0, plinth_h + wy - 0.10, -wz * 0.48), Vector3(wx, 0.16, 0.14), COL_TIMBER_DARK)
		add_upright_box(body_st, Vector3(-wx * 0.48, plinth_h + wy - 0.10, 0.0), Vector3(0.14, 0.16, wz), COL_TIMBER_DARK)
		add_upright_box(body_st, Vector3(wx * 0.48, plinth_h + wy - 0.10, 0.0), Vector3(0.14, 0.16, wz), COL_TIMBER_DARK)

		if stories == 2:
			var waist_y: float = plinth_h + wy * 0.52
			var bal_z: float = wz * 0.5 + 0.34
			add_upright_box(body_st, Vector3(0.0, waist_y, wz * 0.5 + 0.18), Vector3(wx + 0.30, 0.14, 0.44), COL_TIMBER_DARK)
			add_upright_box(body_st, Vector3(0.0, waist_y + 0.48, bal_z), Vector3(wx + 0.16, 0.09, 0.09), COL_TIMBER_WARM)
			for bi_p: int in range(7):
				var bx_p: float = lerpf(-wx * 0.46, wx * 0.46, float(bi_p) / 6.0)
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(body_st, Vector3(bx_p, waist_y + 0.06, bal_z), Vector3(bx_p, waist_y + 0.48, bal_z), 0.04, 0.04, 6, COL_TIMBER_DARK, COL_TIMBER_WARM)
			for ux_s: float in [-0.30, 0.0, 0.30]:
				var uwx: float = ux_s * wx
				var uwy: float = plinth_h + wy * 0.76
				add_upright_box(body_st, Vector3(uwx, uwy, wall_d * 0.5 + 0.03), Vector3(0.76, 0.78, 0.08), COL_TIMBER_DARK)
				add_upright_quad(
					body_st,
					Vector3(uwx - 0.32, uwy + 0.34, wall_d * 0.5 + 0.052),
					Vector3(uwx + 0.32, uwy + 0.34, wall_d * 0.5 + 0.052),
					Vector3(uwx + 0.32, uwy - 0.34, wall_d * 0.5 + 0.052),
					Vector3(uwx - 0.32, uwy - 0.34, wall_d * 0.5 + 0.052),
					COL_WINDOW
				)

		# 6) 雕花格扇门（支持左/中/右偏移）+ 不对称花窗
		var door_w: float = minf(step_w * 0.84, 1.50)
		var door_z: float = wall_d * 0.5 + 0.025
		add_upright_box(body_st, Vector3(door_off_x, plinth_h + door_h * 0.5, door_z), Vector3(door_w + 0.18, door_h + 0.12, 0.09), COL_TIMBER_DARK)
		add_upright_box(body_st, Vector3(door_off_x, plinth_h + 0.10, door_z + 0.04), Vector3(door_w + 0.16, 0.18, 0.12), COL_TIMBER_WARM)
		add_upright_quad(
			body_st,
			Vector3(door_off_x - door_w * 0.5, plinth_h + door_h, door_z + 0.055),
			Vector3(door_off_x + door_w * 0.5, plinth_h + door_h, door_z + 0.055),
			Vector3(door_off_x + door_w * 0.5, plinth_h + 0.18, door_z + 0.055),
			Vector3(door_off_x - door_w * 0.5, plinth_h + 0.18, door_z + 0.055),
			COL_DOOR
		)
		if absf(door_off_x) > 0.18:
			var win_cx: float = -signf(door_off_x) * (wx * 0.24)
			var win_yc2: float = plinth_h + door_h * 0.58
			add_upright_box(body_st, Vector3(win_cx, win_yc2, door_z), Vector3(0.92, 0.88, 0.08), COL_TIMBER_DARK)
			add_upright_quad(
				body_st,
				Vector3(win_cx - 0.40, win_yc2 + 0.38, door_z + 0.048),
				Vector3(win_cx + 0.40, win_yc2 + 0.38, door_z + 0.048),
				Vector3(win_cx + 0.40, win_yc2 - 0.38, door_z + 0.048),
				Vector3(win_cx - 0.40, win_yc2 - 0.38, door_z + 0.048),
				COL_WINDOW
			)
		elif wx >= 4.2:
			var win_w: float = clampf((wx - step_w - 1.25) * 0.38, 0.78, 1.32)
			var win_h: float = minf(wy * 0.44, 1.24)
			var win_yc: float = plinth_h + wy * 0.52
			for wx_s: float in [-1.0, 1.0]:
				var wcx: float = wx_s * (step_w * 0.5 + (wx * 0.48 - step_w * 0.5) * 0.52)
				add_upright_box(body_st, Vector3(wcx, win_yc, door_z), Vector3(win_w + 0.12, win_h + 0.12, 0.08), COL_TIMBER_DARK)
				add_upright_quad(
					body_st,
					Vector3(wcx - win_w * 0.5, win_yc + win_h * 0.5, door_z + 0.048),
					Vector3(wcx + win_w * 0.5, win_yc + win_h * 0.5, door_z + 0.048),
					Vector3(wcx + win_w * 0.5, win_yc - win_h * 0.5, door_z + 0.048),
					Vector3(wcx - win_w * 0.5, win_yc - win_h * 0.5, door_z + 0.048),
					COL_WINDOW
				)

		# 7) 附加前廊竹棚或左右偏厦柴棚（addon）
		if addon == "front_awning":
			var aw_y0: float = plinth_h + door_h + 0.18
			var aw_y1: float = aw_y0 - 0.42
			var aw_z0: float = wz * 0.5 + 0.05
			var aw_z1: float = wz * 0.5 + 1.08
			var aw_hw: float = wx * 0.44
			add_upright_quad(
				body_st,
				Vector3(-aw_hw, aw_y0, aw_z0),
				Vector3(aw_hw, aw_y0, aw_z0),
				Vector3(aw_hw, aw_y1, aw_z1),
				Vector3(-aw_hw, aw_y1, aw_z1),
				COL_THATCH
			)
			for ap_s: float in [-1.0, 1.0]:
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(body_st, Vector3(ap_s * (aw_hw - 0.08), 0.0, aw_z1 - 0.06), Vector3(ap_s * (aw_hw - 0.08), aw_y1, aw_z1 - 0.06), 0.065, 0.058, 8, COL_TIMBER_DARK, COL_TIMBER_WARM)
		elif addon == "left_shed" or addon == "right_shed":
			var sh_s: float = -1.0 if addon == "left_shed" else 1.0
			var sh_w: float = 1.18
			var sh_cx: float = sh_s * (wx * 0.5 + sh_w * 0.48)
			var sh_d: float = wz * 0.76
			var sh_h: float = plinth_h + wy * 0.62
			add_upright_box(body_st, Vector3(sh_cx, sh_h * 0.45, 0.0), Vector3(sh_w, sh_h * 0.90, sh_d), COL_TIMBER_WARM, 0.0, Vector2.ONE, 0.72, 0.55)
			var r_in_x: float = sh_s * (wx * 0.48)
			var r_out_x: float = sh_s * (wx * 0.5 + sh_w + 0.16)
			var r_y_in: float = sh_h + 0.34
			var r_y_out: float = sh_h - 0.12
			if sh_s > 0.0:
				add_upright_quad(body_st, Vector3(r_in_x, r_y_in, sh_d * 0.56), Vector3(r_out_x, r_y_out, sh_d * 0.56), Vector3(r_out_x, r_y_out, -sh_d * 0.56), Vector3(r_in_x, r_y_in, -sh_d * 0.56), COL_TILE_DARK)
			else:
				add_upright_quad(body_st, Vector3(r_out_x, r_y_out, sh_d * 0.56), Vector3(r_in_x, r_y_in, sh_d * 0.56), Vector3(r_in_x, r_y_in, -sh_d * 0.56), Vector3(r_out_x, r_y_out, -sh_d * 0.56), COL_TILE_DARK)

		if has_lanterns:
			for lx_s: float in [-1.0, 1.0]:
				add_palace_lantern(body_st, Vector3(door_off_x + lx_s * (step_w * 0.58), plinth_h + wy - 0.08, wz * 0.5 + 0.34), 0.95)

		body_mesh = body_st.commit()

		var roof_st: SurfaceTool = SurfaceTool.new()
		roof_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		if roof_style == "ying_shan_matou":
			# 硬山屋面不悬挑出马头墙外侧
			build_swept_tiled_roof_st(roof_st, wx - 0.04, wz + 0.76, plinth_h + wy - 0.08, roof_ridge_h * 0.92, 0.14)
		elif roof_style == "xie_shan":
			# 真单脊歇山顶：收短正脊+山花墙+四向裙坡，彻底消除重脊/垂帘折角与双角翼
			build_xie_shan_tiled_roof_st(roof_st, wx + 0.96, wz + 0.98, plinth_h + wy - 0.08, roof_ridge_h * 0.96, 0.28)
		else:
			build_swept_tiled_roof_st(roof_st, wx + 0.92, wz + 0.96, plinth_h + wy - 0.08, roof_ridge_h, 0.34)
		if stories == 2:
			build_perimeter_waist_eave_st(roof_st, wx, wz, plinth_h + wy * 0.50, 0.22, 0.38)
		roof_mesh = roof_st.commit()
		_hall_mesh_cache[cache_key] = {"body": body_mesh, "roof": roof_mesh}

	spawn_contact_shadow_skirt_node(root, Vector2(wx + 0.42, wz + 0.42), 0.48)
	spawn_contact_shadow_skirt_node(root, Vector2(step_w + 0.32, 0.78), 0.30, Vector3(door_off_x, 0.0, wz * 0.5 + 0.48), 0.85)

	var body_mi: MeshInstance3D = MeshInstance3D.new()
	body_mi.name = "HallBodyMesh"
	body_mi.mesh = body_mesh
	body_mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	root.add_child(body_mi)

	var roof_mi: MeshInstance3D = MeshInstance3D.new()
	roof_mi.name = "HallRoofMesh"
	roof_mi.mesh = roof_mesh
	roof_mi.material_override = roof_mat
	root.add_child(roof_mi)

	if plaque_kind != "":
		attach_calligraphy_plaque(root, Vector3(door_off_x, plinth_h + door_h + 0.34, wz * 0.5 + 0.06), Vector2(1.48, 0.44), 0.0, plaque_kind)

	return {"root": root, "roof_mat": roof_mat}


## 乡野青石小土地庙与北出指路木牌（P1-2 外围边缘布景地标）
static func spawn_wayside_earth_shrine(parent: Node3D, node_name: String, pos_3d: Vector3, rot_y_deg: float = 8.0) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)
	if DisplayServer.get_name() == "headless":
		return root
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	add_upright_box(st, Vector3(0.0, 0.18, 0.0), Vector3(1.85, 0.36, 1.55), COL_STONE_DARK)
	add_upright_box(st, Vector3(0.0, 0.92, -0.08), Vector3(1.28, 1.16, 1.06), COL_STONE)
	add_upright_box(st, Vector3(0.0, 0.82, 0.46), Vector3(0.56, 0.76, 0.08), COL_TIMBER_DARK)
	add_upright_box(st, Vector3(0.0, 0.48, 0.64), Vector3(0.86, 0.24, 0.34), COL_STONE_SCULPT)
	build_swept_tiled_roof_st(st, 1.92, 1.62, 1.46, 0.68, 0.24)
	var mi := MeshInstance3D.new()
	mi.name = "EarthShrineMesh"
	mi.mesh = st.commit()
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	root.add_child(mi)
	spawn_contact_shadow_disc_node(root, 1.15, 0.72, Vector3.ZERO)
	return root


static func spawn_road_signpost(parent: Node3D, node_name: String, pos_3d: Vector3, rot_y_deg: float = -18.0) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)
	if DisplayServer.get_name() == "headless":
		return root
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	add_upright_box(st, Vector3(0.0, 0.16, 0.0), Vector3(0.62, 0.32, 0.56), COL_STONE_DARK)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.28, 0.0), Vector3(0.0, 2.08, 0.0), 0.085, 0.072, 8, COL_TIMBER_DARK, COL_TIMBER_WARM)
	add_upright_box(st, Vector3(0.36, 1.78, 0.0), Vector3(0.92, 0.28, 0.09), COL_TIMBER_WARM)
	add_upright_box(st, Vector3(0.0, 2.12, 0.0), Vector3(0.34, 0.10, 0.34), COL_TILE_DARK)
	var mi := MeshInstance3D.new()
	mi.name = "RoadSignpostMesh"
	mi.mesh = st.commit()
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	root.add_child(mi)
	spawn_contact_shadow_disc_node(root, 0.52, 0.68, Vector3.ZERO)
	return root


## ==================== 2. 一间三楼飞檐木构牌坊 / 药庐门楼 ====================

static func spawn_gatehouse_paifang(
	parent: Node3D,
	node_name: String,
	pos_3d: Vector3,
	span_w: float,
	rot_y_deg: float,
	plaque_kind: String = "yaolu"
) -> Dictionary:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var roof_mat: ShaderMaterial = ProceduralMeshLib3D.make_fading_roof_material()
	if DisplayServer.get_name() == "headless":
		return {"root": root, "roof_mat": roof_mat}

	var outer_x: float = span_w * 0.46
	var inner_x: float = span_w * 0.24
	var main_h: float = 3.65
	var wing_h: float = 2.75
	var pkey: String = "paifang_%.2f" % span_w

	var body_mesh: ArrayMesh = null
	var main_roof_mesh: ArrayMesh = null
	var wing_roof_mesh: ArrayMesh = null
	if _hall_mesh_cache.has(pkey):
		var cd: Dictionary = _hall_mesh_cache[pkey] as Dictionary
		body_mesh = cd["body"] as ArrayMesh
		main_roof_mesh = cd["main_roof"] as ArrayMesh
		wing_roof_mesh = cd["wing_roof"] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		# 四柱夹杆石（抱鼓石底座）+ 杉木冲天圆立柱 + 额枋花板 + 斗拱
		for px: float in [-outer_x, -inner_x, inner_x, outer_x]:
			var is_inner: bool = absf(px) < span_w * 0.35
			var ph: float = main_h if is_inner else wing_h
			add_upright_box(st, Vector3(px, 0.24, 0.0), Vector3(0.38, 0.48, 0.72), COL_STONE_SCULPT, 0.0, Vector2.ONE, 0.90, 0.52)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(px, 0.46, 0.0), Vector3(px, ph, 0.0), 0.12, 0.105, 10, COL_TIMBER_DARK, COL_TIMBER_WARM)
			for sz_g: float in [-0.30, 0.30]:
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(px - 0.06, 0.42, sz_g), Vector3(px + 0.06, 0.42, sz_g), 0.20, 0.20, 10, COL_STONE_SCULPT, COL_STONE_SCULPT)

		# 明间双层额枋与雕花字牌框
		add_upright_box(st, Vector3(0.0, main_h - 0.92, 0.0), Vector3(inner_x * 2.0 + 0.18, 0.16, 0.20), COL_TIMBER_DARK)
		add_upright_box(st, Vector3(0.0, main_h - 0.14, 0.0), Vector3(inner_x * 2.0 + 0.26, 0.18, 0.22), COL_TIMBER_WARM)
		# 次间额枋
		for side_s: float in [-1.0, 1.0]:
			var mid_wx: float = side_s * (inner_x + outer_x) * 0.5
			var w_span: float = outer_x - inner_x
			add_upright_box(st, Vector3(mid_wx, wing_h - 0.14, 0.0), Vector3(w_span + 0.16, 0.16, 0.18), COL_TIMBER_DARK)
			add_upright_box(st, Vector3(mid_wx, wing_h - 0.52, 0.0), Vector3(w_span + 0.12, 0.12, 0.14), COL_TIMBER_WARM)
			add_palace_lantern(st, Vector3(mid_wx, wing_h - 0.22, 0.28), 0.88)
		body_mesh = st.commit()

		var roof_st: SurfaceTool = SurfaceTool.new()
		roof_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		build_swept_tiled_roof_st(roof_st, inner_x * 2.0 + 1.15, 1.56, main_h - 0.04, 0.88, 0.28)
		main_roof_mesh = roof_st.commit()

		var sub_st: SurfaceTool = SurfaceTool.new()
		sub_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		build_swept_tiled_roof_st(sub_st, (outer_x - inner_x) + 0.86, 1.38, wing_h - 0.04, 0.68, 0.24)
		wing_roof_mesh = sub_st.commit()
		_hall_mesh_cache[pkey] = {"body": body_mesh, "main_roof": main_roof_mesh, "wing_roof": wing_roof_mesh}

	for px_c: float in [-outer_x, -inner_x, inner_x, outer_x]:
		spawn_contact_shadow_disc_node(root, 0.62, 0.90, Vector3(px_c, 0.0, 0.0))

	var body_mi: MeshInstance3D = MeshInstance3D.new()
	body_mi.mesh = body_mesh
	body_mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	root.add_child(body_mi)

	for side_s2: float in [-1.0, 1.0]:
		var sub_mi: MeshInstance3D = MeshInstance3D.new()
		sub_mi.position.x = side_s2 * (inner_x + outer_x) * 0.52
		sub_mi.mesh = wing_roof_mesh
		sub_mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
		root.add_child(sub_mi)

	var roof_mi: MeshInstance3D = MeshInstance3D.new()
	roof_mi.mesh = main_roof_mesh
	roof_mi.material_override = roof_mat
	root.add_child(roof_mi)

	if plaque_kind != "":
		attach_calligraphy_plaque(root, Vector3(0.0, main_h - 0.60, 0.14), Vector2(minf(inner_x * 1.65, 1.62), 0.46), 0.0, plaque_kind)

	return {"root": root, "roof_mat": roof_mat}


## ==================== 3. 烟雨茅草木构茶寮 / 炼丹敞轩 ====================

static func spawn_thatch_pavilion(
	parent: Node3D,
	node_name: String,
	pos_3d: Vector3,
	size_xyz: Vector3,
	rot_y_deg: float,
	with_railings: bool = true,
	plaque_kind: String = ""
) -> Dictionary:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var roof_mat: ShaderMaterial = ProceduralMeshLib3D.make_fading_roof_material()
	if DisplayServer.get_name() == "headless":
		return {"root": root, "roof_mat": roof_mat}

	var wx: float = size_xyz.x
	var wy: float = size_xyz.y
	var wz: float = size_xyz.z
	var plinth_h: float = 0.30
	var pv_key: String = "pav_%.2f_%.2f_%.2f_%d" % [wx, wy, wz, 1 if with_railings else 0]

	var body_mesh: ArrayMesh = null
	var roof_mesh: ArrayMesh = null
	if _hall_mesh_cache.has(pv_key):
		var cd: Dictionary = _hall_mesh_cache[pv_key] as Dictionary
		body_mesh = cd["body"] as ArrayMesh
		roof_mesh = cd["roof"] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		add_upright_box(st, Vector3(0.0, plinth_h * 0.5, 0.0), Vector3(wx + 0.24, plinth_h, wz + 0.24), COL_STONE, 0.0, Vector2.ONE, 0.92, 0.52)
		add_upright_box(st, Vector3(0.0, plinth_h * 0.28, wz * 0.5 + 0.22), Vector3(wx * 0.40, plinth_h * 0.56, 0.28), COL_STONE_DARK, 0.0, Vector2.ONE, 0.90, 0.50)

		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var px: float = sx * (wx * 0.45)
				var pz: float = sz * (wz * 0.45)
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(px, plinth_h, pz), Vector3(px, plinth_h + 0.14, pz), 0.14, 0.10, 8, COL_STONE_DARK, COL_STONE)
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(px, plinth_h + 0.12, pz), Vector3(px, plinth_h + wy, pz), 0.09, 0.08, 10, COL_TIMBER_DARK, COL_TIMBER_WARM)

		add_upright_box(st, Vector3(0.0, plinth_h + wy - 0.08, wz * 0.45), Vector3(wx, 0.14, 0.12), COL_TIMBER_DARK, 0.0, Vector2.ONE, 0.56, 0.80)
		add_upright_box(st, Vector3(0.0, plinth_h + wy - 0.08, -wz * 0.45), Vector3(wx, 0.14, 0.12), COL_TIMBER_DARK, 0.0, Vector2.ONE, 0.56, 0.80)
		add_upright_box(st, Vector3(-wx * 0.45, plinth_h + wy - 0.08, 0.0), Vector3(0.12, 0.14, wz), COL_TIMBER_DARK, 0.0, Vector2.ONE, 0.56, 0.80)
		add_upright_box(st, Vector3(wx * 0.45, plinth_h + wy - 0.08, 0.0), Vector3(0.12, 0.14, wz), COL_TIMBER_DARK, 0.0, Vector2.ONE, 0.56, 0.80)

		if with_railings:
			add_upright_box(st, Vector3(0.0, plinth_h + 0.52, -wz * 0.45), Vector3(wx * 0.90, 0.08, 0.12), COL_TIMBER_WARM)
			add_upright_box(st, Vector3(0.0, plinth_h + 0.24, -wz * 0.45), Vector3(wx * 0.90, 0.18, 0.07), COL_TIMBER_DARK)
			for sx_r: float in [-1.0, 1.0]:
				add_upright_box(st, Vector3(sx_r * wx * 0.45, plinth_h + 0.52, 0.0), Vector3(0.12, 0.08, wz * 0.88), COL_TIMBER_WARM)
				add_upright_box(st, Vector3(sx_r * wx * 0.45, plinth_h + 0.24, 0.0), Vector3(0.07, 0.18, wz * 0.88), COL_TIMBER_DARK)

		add_palace_lantern(st, Vector3(wx * 0.36, plinth_h + wy - 0.10, wz * 0.46), 0.82)
		body_mesh = st.commit()

		var rst: SurfaceTool = SurfaceTool.new()
		rst.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rhx: float = (wx + 0.85) * 0.5
		var rhz: float = (wz + 0.85) * 0.5
		var ey: float = plinth_h + wy - 0.04
		var r_top_y: float = ey + 1.18
		for side_z: float in [-1.0, 1.0]:
			for bi: int in range(9):
				var bx: float = lerpf(-rhx + 0.22, rhx - 0.22, float(bi) / 8.0)
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(rst, Vector3(bx, r_top_y - 0.08, 0.0), Vector3(bx, ey - 0.06, side_z * (rhz + 0.06)), 0.032, 0.026, 6, COL_TIMBER_WARM, COL_TIMBER_DARK)
			for tv: int in range(4):
				var v0: float = float(tv) / 4.0
				var v1: float = float(tv + 1) / 4.0
				var y0: float = lerpf(r_top_y, ey, pow(v0, 0.92)) + 0.045
				var y1: float = lerpf(r_top_y, ey, pow(v1, 0.92))
				var z0: float = side_z * v0 * rhz
				var z1: float = side_z * v1 * (rhz + 0.05)
				var n_th: Vector3 = Vector3(0.0, 0.86, side_z * 0.50).normalized()
				if side_z > 0.0:
					var tl: Vector3 = Vector3(-rhx, y0, z0)
					var tr_p: Vector3 = Vector3(rhx, y0, z0)
					var br: Vector3 = Vector3(rhx, y1, z1)
					var bl: Vector3 = Vector3(-rhx, y1, z1)
					ProceduralMeshLib3D.emit_oriented_tri(rst, tl, tr_p, br, Vector2(0.0, v0), Vector2(1.0, v0), Vector2(1.0, v1), n_th, n_th, n_th, COL_THATCH, COL_THATCH, COL_THATCH, Vector3(0.96, 0.96, 0.82))
					ProceduralMeshLib3D.emit_oriented_tri(rst, tl, br, bl, Vector2(0.0, v0), Vector2(1.0, v1), Vector2(0.0, v1), n_th, n_th, n_th, COL_THATCH, COL_THATCH, COL_THATCH, Vector3(0.96, 0.82, 0.82))
				else:
					var tl2: Vector3 = Vector3(rhx, y0, z0)
					var tr2: Vector3 = Vector3(-rhx, y0, z0)
					var br2: Vector3 = Vector3(-rhx, y1, z1)
					var bl2: Vector3 = Vector3(rhx, y1, z1)
					ProceduralMeshLib3D.emit_oriented_tri(rst, tl2, tr2, br2, Vector2(0.0, v0), Vector2(1.0, v0), Vector2(1.0, v1), n_th, n_th, n_th, COL_THATCH, COL_THATCH, COL_THATCH, Vector3(0.96, 0.96, 0.82))
					ProceduralMeshLib3D.emit_oriented_tri(rst, tl2, br2, bl2, Vector2(0.0, v0), Vector2(1.0, v1), Vector2(0.0, v1), n_th, n_th, n_th, COL_THATCH, COL_THATCH, COL_THATCH, Vector3(0.96, 0.82, 0.82))
			add_upright_box(rst, Vector3(0.0, ey - 0.03, side_z * (rhz + 0.02)), Vector3(rhx * 2.0, 0.09, 0.08), COL_THATCH.darkened(0.28), 0.0, Vector2.ONE, 0.72, 0.42)
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(rst, Vector3(-rhx - 0.06, r_top_y + 0.07, 0.0), Vector3(rhx + 0.06, r_top_y + 0.07, 0.0), 0.09, 0.09, 8, COL_TIMBER_DARK, COL_TIMBER_WARM)
		roof_mesh = rst.commit()
		_hall_mesh_cache[pv_key] = {"body": body_mesh, "roof": roof_mesh}

	spawn_contact_shadow_skirt_node(root, Vector2(wx + 0.24, wz + 0.24), 0.42)

	var body_mi: MeshInstance3D = MeshInstance3D.new()
	body_mi.mesh = body_mesh
	body_mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	root.add_child(body_mi)

	var roof_mi: MeshInstance3D = MeshInstance3D.new()
	roof_mi.mesh = roof_mesh
	roof_mi.material_override = roof_mat
	root.add_child(roof_mi)

	if plaque_kind != "":
		attach_calligraphy_plaque(root, Vector3(0.0, plinth_h + wy - 0.22, wz * 0.45 + 0.10), Vector2(1.36, 0.42), 0.0, plaque_kind)

	return {"root": root, "roof_mat": roof_mat}


## ==================== 4. 江南粉墙黛瓦压顶院墙（含丝滑接地暗影裙边、倒角青石墙基、瓦帽檐下遮蔽） ====================

static func spawn_courtyard_wall(
	parent: Node3D,
	p_start: Vector3,
	p_end: Vector3,
	wall_h: float = 2.05,
	with_lattice_opening: bool = false
) -> MeshInstance3D:
	if DisplayServer.get_name() == "headless":
		return null
	var diff: Vector3 = p_end - p_start
	diff.y = 0.0
	var length: float = diff.length()
	if length <= 0.05:
		return null
	var mid: Vector3 = (p_start + p_end) * 0.5
	var yaw: float = atan2(diff.x, diff.z) - PI * 0.5
	var wkey: String = "wall_%.2f_%.2f_%d" % [length, wall_h, 1 if with_lattice_opening else 0]

	var wmesh: ArrayMesh = null
	if _hall_mesh_cache.has(wkey):
		wmesh = _hall_mesh_cache[wkey] as ArrayMesh
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		# 1) 倒角青石条石墙基
		add_upright_box(st, Vector3(0.0, 0.19, 0.0), Vector3(length + 0.08, 0.38, 0.42), COL_STONE, 0.0, Vector2.ONE, 0.90, 0.52)
		# 2) 宣纸暖白粉墙墙身（瓦帽下沿压入檐下暗影 top_ao=0.56，墙根接青石基 bot_ao=0.68）
		add_upright_box(st, Vector3(0.0, 0.38 + (wall_h - 0.52) * 0.5, 0.0), Vector3(length, wall_h - 0.52, 0.32), COL_PLASTER, 0.0, Vector2(maxf(1.0, length * 0.32), 0.80), 0.56, 0.68)
		if with_lattice_opening and length >= 3.2:
			var wy_c: float = 0.38 + (wall_h - 0.52) * 0.55
			add_upright_box(st, Vector3(0.0, wy_c, 0.0), Vector3(1.18, 0.78, 0.36), COL_TIMBER_DARK)
			add_upright_quad(st, Vector3(-0.52, wy_c + 0.32, 0.19), Vector3(0.52, wy_c + 0.32, 0.19), Vector3(0.52, wy_c - 0.32, 0.19), Vector3(-0.52, wy_c - 0.32, 0.19), COL_WINDOW)
			add_upright_quad(st, Vector3(0.52, wy_c + 0.32, -0.19), Vector3(-0.52, wy_c + 0.32, -0.19), Vector3(-0.52, wy_c - 0.32, -0.19), Vector3(0.52, wy_c - 0.32, -0.19), COL_WINDOW)

		# 3) 压墙木枋 + 双坡青黛小瓦帽 + 倒角小瓦脊
		var cap_y: float = wall_h - 0.14
		add_upright_box(st, Vector3(0.0, cap_y, 0.0), Vector3(length + 0.12, 0.08, 0.44), COL_TIMBER_DARK, 0.0, Vector2.ONE, 0.76, 0.46)
		var half_l: float = length * 0.5 + 0.10
		add_upright_quad(st, Vector3(-half_l, cap_y + 0.22, 0.0), Vector3(half_l, cap_y + 0.22, 0.0), Vector3(half_l, cap_y + 0.02, 0.28), Vector3(-half_l, cap_y + 0.02, 0.28), COL_TILE_DARK, Vector2(maxf(0.5, length * 0.22), 0.35), 0.96, 0.84)
		add_upright_quad(st, Vector3(half_l, cap_y + 0.22, 0.0), Vector3(-half_l, cap_y + 0.22, 0.0), Vector3(-half_l, cap_y + 0.02, -0.28), Vector3(half_l, cap_y + 0.02, -0.28), COL_TILE_DARK, Vector2(maxf(0.5, length * 0.22), 0.35), 0.96, 0.84)
		add_upright_box(st, Vector3(0.0, cap_y + 0.24, 0.0), Vector3(length + 0.22, 0.07, 0.11), COL_RIDGE)
		wmesh = st.commit()
		_hall_mesh_cache[wkey] = wmesh

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.position = mid
	mi.rotation.y = yaw
	mi.mesh = wmesh
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	parent.add_child(mi)
	spawn_contact_shadow_skirt_node(mi, Vector2(length + 0.10, 0.44), 0.36, Vector3.ZERO, 0.85)
	return mi


## ==================== 5. 听雨镇西北演武空地（夯土沙壤场坪 + 青石条沿 + 三面杉木低栏） ====================

static func spawn_training_ground_pad_3d(parent: Node3D, stage: Node) -> MeshInstance3D:
	if DisplayServer.get_name() == "headless":
		return null
	var x0: float = 622.0
	var x1: float = 818.0
	var y0: float = 106.0
	var y1: float = 226.0
	var center2d := Vector2(0.5 * (x0 + x1), 0.5 * (y0 + y1))
	var origin3d: Vector3 = stage.call("pos_2d_to_3d", center2d, 0.0) as Vector3
	var ground_y: float = float(stage.call("sample_ground_height", center2d))
	origin3d.y = ground_y

	var p_nw: Vector3 = (stage.call("pos_2d_to_3d", Vector2(x0, y0), 0.0) as Vector3) - origin3d
	var p_se: Vector3 = (stage.call("pos_2d_to_3d", Vector2(x1, y1), 0.0) as Vector3) - origin3d
	var span_x: float = maxf(0.5, absf(p_se.x - p_nw.x))
	var span_z: float = maxf(0.5, absf(p_se.z - p_nw.z))
	var hx: float = span_x * 0.5
	var hz: float = span_z * 0.5

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 1. 夯实沙壤土内坪（微抬 +0.028m 避免 Z-fighting，暖褐砂岩色）
	var col_loam := Color(0.58, 0.51, 0.43, TAG_PLASTER)
	var p_tl := Vector3(-hx, 0.028, -hz)
	var p_tr := Vector3(hx, 0.028, -hz)
	var p_br := Vector3(hx, 0.028, hz)
	var p_bl := Vector3(-hx, 0.028, hz)
	ProceduralMeshLib3D.emit_oriented_tri(st, p_tl, p_tr, p_br, Vector2(0.0, 0.0), Vector2(4.0, 0.0), Vector2(4.0, 3.0), Vector3.UP, Vector3.UP, Vector3.UP, col_loam, col_loam, col_loam)
	ProceduralMeshLib3D.emit_oriented_tri(st, p_tl, p_br, p_bl, Vector2(0.0, 0.0), Vector2(4.0, 3.0), Vector2(0.0, 3.0), Vector3.UP, Vector3.UP, Vector3.UP, col_loam, col_loam, col_loam)

	# 2. 青石条石场坪路沿（北/东/西全框 + 南侧东西短收头，正南/西南入口全敞平顺）
	add_upright_box(st, Vector3(0.0, 0.032, -hz), Vector3(span_x + 0.14, 0.064, 0.16), COL_STONE)
	add_upright_box(st, Vector3(-hx, 0.032, 0.0), Vector3(0.16, 0.064, span_z + 0.14), COL_STONE)
	add_upright_box(st, Vector3(hx, 0.032, 0.0), Vector3(0.16, 0.064, span_z + 0.14), COL_STONE)
	add_upright_box(st, Vector3(hx - 0.36, 0.032, hz), Vector3(0.72, 0.064, 0.16), COL_STONE)

	var mi := MeshInstance3D.new()
	mi.name = "TrainingGroundPad3D"
	mi.position = origin3d
	mi.mesh = st.commit()
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func spawn_training_ground_fence_3d(parent: Node3D, stage: Node) -> Node3D:
	if DisplayServer.get_name() == "headless":
		return null
	var root := Node3D.new()
	root.name = "TrainingGroundFence3D"
	var center2d := Vector2(720.0, 156.0)
	var origin3d: Vector3 = stage.call("pos_2d_to_3d", center2d, float(stage.call("sample_ground_height", center2d))) as Vector3
	root.position = origin3d
	parent.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments: Array = [
		[Vector2(624.0, 108.0), Vector2(816.0, 108.0)],
		[Vector2(816.0, 108.0), Vector2(816.0, 204.0)],
		[Vector2(624.0, 108.0), Vector2(624.0, 182.0)],
	]
	for seg_v: Variant in segments:
		var seg: Array = seg_v as Array
		var a2: Vector2 = seg[0] as Vector2
		var b2: Vector2 = seg[1] as Vector2
		var a3: Vector3 = (stage.call("pos_2d_to_3d", a2, float(stage.call("sample_ground_height", a2))) as Vector3) - origin3d
		var b3: Vector3 = (stage.call("pos_2d_to_3d", b2, float(stage.call("sample_ground_height", b2))) as Vector3) - origin3d
		var diff: Vector3 = b3 - a3
		var seg_len: float = Vector2(diff.x, diff.z).length()
		if seg_len < 0.15:
			continue
		var mid3: Vector3 = (a3 + b3) * 0.5
		var yaw: float = atan2(diff.x, diff.z) - PI * 0.5
		# 上下两道老杉木横栏
		add_upright_box(st, mid3 + Vector3(0.0, 0.72, 0.0), Vector3(seg_len, 0.085, 0.095), COL_TIMBER_WARM, yaw)
		add_upright_box(st, mid3 + Vector3(0.0, 0.38, 0.0), Vector3(seg_len, 0.070, 0.080), COL_TIMBER_DARK, yaw)
		var post_cnt: int = maxi(2, int(round(seg_len / 0.85)) + 1)
		for pi: int in range(post_cnt):
			var pt: float = float(pi) / float(post_cnt - 1)
			var p_pos: Vector3 = a3.lerp(b3, pt)
			add_upright_box(st, p_pos + Vector3(0.0, 0.07, 0.0), Vector3(0.18, 0.14, 0.18), COL_STONE, yaw)
			add_upright_box(st, p_pos + Vector3(0.0, 0.45, 0.0), Vector3(0.12, 0.86, 0.12), COL_TIMBER_DARK, yaw)
			add_upright_box(st, p_pos + Vector3(0.0, 0.90, 0.0), Vector3(0.15, 0.06, 0.15), COL_STONE_SCULPT, yaw)

	var fmi := MeshInstance3D.new()
	fmi.name = "TrainingGroundFenceMesh"
	fmi.mesh = st.commit()
	fmi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	root.add_child(fmi)
	return root
