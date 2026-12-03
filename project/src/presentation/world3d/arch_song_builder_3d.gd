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

const COL_PLASTER: Color = Color(0.76, 0.74, 0.69, TAG_PLASTER)
const COL_STONE: Color = Color(0.35, 0.40, 0.42, TAG_MASONRY)
const COL_STONE_DARK: Color = Color(0.24, 0.28, 0.30, TAG_MASONRY)
const COL_STONE_SCULPT: Color = Color(0.36, 0.41, 0.43, TAG_SCULPT)
const COL_TIMBER_DARK: Color = Color(0.24, 0.16, 0.11, TAG_TIMBER)
const COL_TIMBER_WARM: Color = Color(0.36, 0.24, 0.16, TAG_TIMBER)
const COL_TILE_DARK: Color = Color(0.17, 0.22, 0.26, TAG_ROOF_TILE)
const COL_RIDGE: Color = Color(0.25, 0.30, 0.34, TAG_SCULPT)
const COL_RIDGE_DARK: Color = Color(0.15, 0.19, 0.23, TAG_SCULPT)
const COL_THATCH: Color = Color(0.54, 0.46, 0.31, TAG_THATCH)
const COL_WINDOW: Color = Color(0.82, 0.68, 0.44, TAG_WINDOW)
const COL_DOOR: Color = Color(0.32, 0.21, 0.14, TAG_DOOR)
const COL_LANTERN_SILK: Color = Color(0.84, 0.32, 0.20, TAG_GLOW)
const COL_GOLD_TRIM: Color = Color(0.74, 0.60, 0.30, TAG_BRONZE)


## 发射带正立 UV（左上 0,0 -> 右下 1,1）的有向四边面
static func add_upright_quad(
	st: SurfaceTool,
	tl: Vector3,
	tr_p: Vector3,
	br: Vector3,
	bl: Vector3,
	col: Color,
	uv_scale: Vector2 = Vector2.ONE
) -> void:
	var n: Vector3 = (bl - tl).cross(tr_p - tl).normalized()
	if n.length_squared() < 0.0001:
		return
	var u0: Vector2 = Vector2(0.0, 0.0)
	var u1: Vector2 = Vector2(uv_scale.x, 0.0)
	var u2: Vector2 = Vector2(uv_scale.x, uv_scale.y)
	var u3: Vector2 = Vector2(0.0, uv_scale.y)
	ProceduralMeshLib3D.emit_oriented_tri(st, tl, tr_p, br, u0, u1, u2, n, n, n, col, col, col)
	ProceduralMeshLib3D.emit_oriented_tri(st, tl, br, bl, u0, u2, u3, n, n, n, col, col, col)


## 发射所有侧面均保证 UV.y 从上到下（0->1）的正立长方体
static func add_upright_box(
	st: SurfaceTool,
	center: Vector3,
	size: Vector3,
	col: Color,
	rot_y: float = 0.0,
	uv_scale: Vector2 = Vector2.ONE
) -> void:
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	var b: Basis = Basis(Vector3.UP, rot_y)
	# Top corners (y = +hy): nw(-x,-z), ne(+x,-z), se(+x,+z), sw(-x,+z)
	var t_nw: Vector3 = center + b * Vector3(-hx, hy, -hz)
	var t_ne: Vector3 = center + b * Vector3(hx, hy, -hz)
	var t_se: Vector3 = center + b * Vector3(hx, hy, hz)
	var t_sw: Vector3 = center + b * Vector3(-hx, hy, hz)
	var b_nw: Vector3 = center + b * Vector3(-hx, -hy, -hz)
	var b_ne: Vector3 = center + b * Vector3(hx, -hy, -hz)
	var b_se: Vector3 = center + b * Vector3(hx, -hy, hz)
	var b_sw: Vector3 = center + b * Vector3(-hx, -hy, hz)

	# Front (+Z), Back (-Z), Left (-X), Right (+X), Top (+Y), Bottom (-Y)
	add_upright_quad(st, t_sw, t_se, b_se, b_sw, col, uv_scale)
	add_upright_quad(st, t_ne, t_nw, b_nw, b_ne, col, uv_scale)
	add_upright_quad(st, t_nw, t_sw, b_sw, b_nw, col, uv_scale)
	add_upright_quad(st, t_se, t_ne, b_ne, b_se, col, uv_scale)
	add_upright_quad(st, t_nw, t_ne, t_se, t_sw, col, uv_scale)
	add_upright_quad(st, b_sw, b_se, b_ne, b_nw, col, uv_scale)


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
	var mesh_p: ArrayMesh = null
	var mat_p: ShaderMaterial = null
	if _plaque_cache.has(pkey):
		var pd: Dictionary = _plaque_cache[pkey] as Dictionary
		mesh_p = pd["mesh"] as ArrayMesh
		mat_p = pd["mat"] as ShaderMaterial
	else:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var hw: float = size_xy.x * 0.5
		var hh: float = size_xy.y * 0.5
		add_upright_box(st, Vector3(0.0, 0.0, -0.04), Vector3(size_xy.x + 0.10, size_xy.y + 0.08, 0.07), COL_TIMBER_DARK)
		add_upright_quad(
			st,
			Vector3(-hw, hh, 0.01),
			Vector3(hw, hh, 0.01),
			Vector3(hw, -hh, 0.01),
			Vector3(-hw, -hh, 0.01),
			Color(1.0, 1.0, 1.0, 1.0)
		)
		mesh_p = st.commit()
		mat_p = ShaderMaterial.new()
		mat_p.shader = load("res://src/presentation/shaders_3d/cel_ink_arch.gdshader") as Shader
		mat_p.set_shader_parameter("use_albedo_tex", true)
		mat_p.set_shader_parameter("albedo_tex", tex)
		_plaque_cache[pkey] = {"mesh": mesh_p, "mat": mat_p}

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "CalligraphyPlaque_" + plaque_kind
	mi.position = local_pos
	mi.rotation.y = rot_y
	mi.mesh = mesh_p
	mi.material_override = mat_p
	parent.add_child(mi)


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

	var wx: float = footprint.x
	var wy: float = footprint.y
	var wz: float = footprint.z
	var plinth_h: float = 0.44
	var door_h: float = minf(wy * 0.68, 2.02)
	var cache_key: String = "%.2f_%.2f_%.2f_%.2f_%d" % [wx, wy, wz, roof_ridge_h, 1 if has_lanterns else 0]

	var body_mesh: ArrayMesh = null
	var roof_mesh: ArrayMesh = null
	if _hall_mesh_cache.has(cache_key):
		var cached_d: Dictionary = _hall_mesh_cache[cache_key] as Dictionary
		body_mesh = cached_d["body"] as ArrayMesh
		roof_mesh = cached_d["roof"] as ArrayMesh
	else:
		# --- 墙体、台基、门窗与柱网网格 ---
		var body_st: SurfaceTool = SurfaceTool.new()
		body_st.begin(Mesh.PRIMITIVE_TRIANGLES)

		# 1) 须弥座双层青石台基 + 压面石线
		add_upright_box(body_st, Vector3(0.0, plinth_h * 0.42, 0.0), Vector3(wx + 0.36, plinth_h * 0.84, wz + 0.36), COL_STONE_DARK)
		add_upright_box(body_st, Vector3(0.0, plinth_h * 0.92, 0.0), Vector3(wx + 0.44, plinth_h * 0.18, wz + 0.44), COL_STONE)

		# 2) 正面三级踏道石阶 + 两侧垂带石与抱鼓石
		var step_w: float = minf(wx * 0.38, 2.05)
		for si: int in range(3):
			var sh: float = plinth_h * float(3 - si) / 3.0
			var sz_off: float = wz * 0.5 + 0.22 + float(si) * 0.24
			add_upright_box(body_st, Vector3(0.0, sh * 0.5, sz_off), Vector3(step_w, sh, 0.26), COL_STONE)
		for sgn_st: float in [-1.0, 1.0]:
			var sx_d: float = sgn_st * (step_w * 0.5 + 0.10)
			add_upright_box(body_st, Vector3(sx_d, plinth_h * 0.45, wz * 0.5 + 0.46), Vector3(0.16, plinth_h * 0.88, 0.76), COL_STONE_DARK)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(
				body_st,
				Vector3(sx_d - 0.07, plinth_h + 0.22, wz * 0.5 + 0.22),
				Vector3(sx_d + 0.07, plinth_h + 0.22, wz * 0.5 + 0.22),
				0.20, 0.20, 10, COL_STONE, COL_STONE
			)

		# 3) 内退斑驳粉墙主体（带青砖墙裙 UV）
		var wall_w: float = wx - 0.26
		var wall_d: float = wz - 0.26
		var wall_h: float = wy - 0.06
		add_upright_box(body_st, Vector3(0.0, plinth_h + wall_h * 0.5, 0.0), Vector3(wall_w, wall_h, wall_d), COL_PLASTER)

		# 4) 左右两侧硬山山花三角墙 + 人字梁与瓜柱木骨
		var gable_top_y: float = plinth_h + wy + roof_ridge_h * 0.86
		var gable_eave_y: float = plinth_h + wall_h
		for sgn_gx: float in [-1.0, 1.0]:
			var gx: float = sgn_gx * (wall_w * 0.5 - 0.02)
			var n_g: Vector3 = Vector3(sgn_gx, 0.0, 0.0)
			var p_top: Vector3 = Vector3(gx, gable_top_y, 0.0)
			var p_l: Vector3 = Vector3(gx, gable_eave_y, -wall_d * 0.48)
			var p_r: Vector3 = Vector3(gx, gable_eave_y, wall_d * 0.48)
			ProceduralMeshLib3D.emit_oriented_tri(body_st, p_top, p_r, p_l, Vector2(0.5, 0.05), Vector2(1.0, 0.80), Vector2(0.0, 0.80), n_g, n_g, n_g, COL_PLASTER, COL_PLASTER, COL_PLASTER)
			var gx_b: float = gx + sgn_gx * 0.05
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(body_st, Vector3(gx_b, gable_eave_y, 0.0), Vector3(gx_b, gable_top_y - 0.05, 0.0), 0.055, 0.05, 6, COL_TIMBER_DARK, COL_TIMBER_DARK)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(body_st, Vector3(gx_b, gable_eave_y, -wall_d * 0.46), Vector3(gx_b, gable_top_y, 0.0), 0.055, 0.05, 6, COL_TIMBER_DARK, COL_TIMBER_DARK)
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(body_st, Vector3(gx_b, gable_eave_y, wall_d * 0.46), Vector3(gx_b, gable_top_y, 0.0), 0.055, 0.05, 6, COL_TIMBER_DARK, COL_TIMBER_DARK)

		# 5) 四隅与明间圆润杉木檐柱 + 鼓镜柱础 + 阑额横梁 + 镂空雀替
		var col_xs: Array[float] = [-wx * 0.48, -step_w * 0.52, step_w * 0.52, wx * 0.48]
		for cx: float in col_xs:
			for cz_s: float in [-1.0, 1.0]:
				if absf(cx) < wx * 0.40 and cz_s < 0.0:
					continue
				var cz: float = cz_s * wz * 0.48
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(body_st, Vector3(cx, plinth_h, cz), Vector3(cx, plinth_h + 0.15, cz), 0.15, 0.11, 10, COL_STONE_DARK, COL_STONE)
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(body_st, Vector3(cx, plinth_h + 0.14, cz), Vector3(cx, plinth_h + wy, cz), 0.095, 0.088, 10, COL_TIMBER_DARK, COL_TIMBER_WARM)
				if cz_s > 0.0:
					var qt_dir: float = -1.0 if cx > 0.0 else 1.0
					add_upright_box(body_st, Vector3(cx + qt_dir * 0.18, plinth_h + wy - 0.22, cz), Vector3(0.28, 0.12, 0.09), COL_TIMBER_WARM)

		add_upright_box(body_st, Vector3(0.0, plinth_h + wy - 0.10, wz * 0.48), Vector3(wx, 0.16, 0.14), COL_TIMBER_DARK)
		add_upright_box(body_st, Vector3(0.0, plinth_h + wy - 0.10, -wz * 0.48), Vector3(wx, 0.16, 0.14), COL_TIMBER_DARK)
		add_upright_box(body_st, Vector3(-wx * 0.48, plinth_h + wy - 0.10, 0.0), Vector3(0.14, 0.16, wz), COL_TIMBER_DARK)
		add_upright_box(body_st, Vector3(wx * 0.48, plinth_h + wy - 0.10, 0.0), Vector3(0.14, 0.16, wz), COL_TIMBER_DARK)

		# 6) 明间双扇雕花格扇门
		var door_w: float = minf(step_w * 0.84, 1.56)
		var door_z: float = wall_d * 0.5 + 0.025
		add_upright_box(body_st, Vector3(0.0, plinth_h + door_h * 0.5, door_z), Vector3(door_w + 0.18, door_h + 0.12, 0.09), COL_TIMBER_DARK)
		add_upright_box(body_st, Vector3(0.0, plinth_h + 0.10, door_z + 0.04), Vector3(door_w + 0.16, 0.18, 0.12), COL_TIMBER_WARM)
		add_upright_quad(
			body_st,
			Vector3(-door_w * 0.5, plinth_h + door_h, door_z + 0.055),
			Vector3(door_w * 0.5, plinth_h + door_h, door_z + 0.055),
			Vector3(door_w * 0.5, plinth_h + 0.18, door_z + 0.055),
			Vector3(-door_w * 0.5, plinth_h + 0.18, door_z + 0.055),
			COL_DOOR
		)
		for mz_s: float in [-0.26, 0.26]:
			ProceduralMeshLib3D.add_tapered_cylinder_to_st(
				body_st,
				Vector3(mz_s * door_w, plinth_h + door_h + 0.04, door_z),
				Vector3(mz_s * door_w, plinth_h + door_h + 0.04, door_z + 0.14),
				0.052, 0.042, 6, COL_TIMBER_WARM, COL_TIMBER_DARK
			)

		# 7) 次间步步锦透光支摘花窗
		if wx >= 4.4:
			var win_w: float = clampf((wx - step_w - 1.25) * 0.38, 0.78, 1.32)
			var win_h: float = minf(wy * 0.44, 1.24)
			var win_yc: float = plinth_h + wy * 0.52
			for wx_s: float in [-1.0, 1.0]:
				var wcx: float = wx_s * (step_w * 0.5 + (wx * 0.48 - step_w * 0.5) * 0.52)
				add_upright_box(body_st, Vector3(wcx, win_yc, door_z), Vector3(win_w + 0.12, win_h + 0.12, 0.08), COL_TIMBER_DARK)
				add_upright_box(body_st, Vector3(wcx, win_yc - win_h * 0.5 - 0.06, door_z + 0.06), Vector3(win_w + 0.22, 0.09, 0.16), COL_STONE_SCULPT)
				add_upright_quad(
					body_st,
					Vector3(wcx - win_w * 0.5, win_yc + win_h * 0.5, door_z + 0.048),
					Vector3(wcx + win_w * 0.5, win_yc + win_h * 0.5, door_z + 0.048),
					Vector3(wcx + win_w * 0.5, win_yc - win_h * 0.5, door_z + 0.048),
					Vector3(wcx - win_w * 0.5, win_yc - win_h * 0.5, door_z + 0.048),
					COL_WINDOW
				)
				add_upright_box(body_st, Vector3(wcx, win_yc + win_h * 0.5 + 0.11, door_z + 0.12), Vector3(win_w + 0.28, 0.06, 0.26), COL_RIDGE_DARK)

		for side_sx: float in [-1.0, 1.0]:
			var sw_x: float = side_sx * (wall_w * 0.5 + 0.03)
			var sw_yc: float = plinth_h + wy * 0.54
			add_upright_box(body_st, Vector3(sw_x, sw_yc, 0.0), Vector3(0.08, 0.96, 0.96), COL_TIMBER_DARK)
			if side_sx > 0.0:
				add_upright_quad(body_st, Vector3(sw_x + 0.045, sw_yc + 0.42, 0.42), Vector3(sw_x + 0.045, sw_yc + 0.42, -0.42), Vector3(sw_x + 0.045, sw_yc - 0.42, -0.42), Vector3(sw_x + 0.045, sw_yc - 0.42, 0.42), COL_WINDOW)
			else:
				add_upright_quad(body_st, Vector3(sw_x - 0.045, sw_yc + 0.42, -0.42), Vector3(sw_x - 0.045, sw_yc + 0.42, 0.42), Vector3(sw_x - 0.045, sw_yc - 0.42, 0.42), Vector3(sw_x - 0.045, sw_yc - 0.42, -0.42), COL_WINDOW)

		if has_lanterns:
			for lx_s: float in [-1.0, 1.0]:
				add_palace_lantern(body_st, Vector3(lx_s * (step_w * 0.58), plinth_h + wy - 0.08, wz * 0.5 + 0.34), 0.95)

		body_mesh = body_st.commit()

		var roof_st: SurfaceTool = SurfaceTool.new()
		roof_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		build_swept_tiled_roof_st(roof_st, wx + 0.92, wz + 0.96, plinth_h + wy - 0.08, roof_ridge_h, 0.34)
		roof_mesh = roof_st.commit()
		_hall_mesh_cache[cache_key] = {"body": body_mesh, "roof": roof_mesh}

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
		attach_calligraphy_plaque(root, Vector3(0.0, plinth_h + door_h + 0.34, wz * 0.5 + 0.06), Vector2(1.48, 0.44), 0.0, plaque_kind)

	return {"root": root, "roof_mat": roof_mat}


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
			add_upright_box(st, Vector3(px, 0.24, 0.0), Vector3(0.38, 0.48, 0.72), COL_STONE_SCULPT)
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

		# 青石台基与正面小踏步
		add_upright_box(st, Vector3(0.0, plinth_h * 0.5, 0.0), Vector3(wx + 0.24, plinth_h, wz + 0.24), COL_STONE)
		add_upright_box(st, Vector3(0.0, plinth_h * 0.28, wz * 0.5 + 0.22), Vector3(wx * 0.40, plinth_h * 0.56, 0.28), COL_STONE_DARK)

		# 四角立柱 + 柱础 + 额枋竹梁
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var px: float = sx * (wx * 0.45)
				var pz: float = sz * (wz * 0.45)
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(px, plinth_h, pz), Vector3(px, plinth_h + 0.14, pz), 0.14, 0.10, 8, COL_STONE_DARK, COL_STONE)
				ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(px, plinth_h + 0.12, pz), Vector3(px, plinth_h + wy, pz), 0.09, 0.08, 10, COL_TIMBER_DARK, COL_TIMBER_WARM)

		add_upright_box(st, Vector3(0.0, plinth_h + wy - 0.08, wz * 0.45), Vector3(wx, 0.14, 0.12), COL_TIMBER_DARK)
		add_upright_box(st, Vector3(0.0, plinth_h + wy - 0.08, -wz * 0.45), Vector3(wx, 0.14, 0.12), COL_TIMBER_DARK)
		add_upright_box(st, Vector3(-wx * 0.45, plinth_h + wy - 0.08, 0.0), Vector3(0.12, 0.14, wz), COL_TIMBER_DARK)
		add_upright_box(st, Vector3(wx * 0.45, plinth_h + wy - 0.08, 0.0), Vector3(0.12, 0.14, wz), COL_TIMBER_DARK)

		# 三面木构坐槛美人靠矮栏（留正面敞口出入）
		if with_railings:
			add_upright_box(st, Vector3(0.0, plinth_h + 0.52, -wz * 0.45), Vector3(wx * 0.90, 0.08, 0.12), COL_TIMBER_WARM)
			add_upright_box(st, Vector3(0.0, plinth_h + 0.24, -wz * 0.45), Vector3(wx * 0.90, 0.18, 0.07), COL_TIMBER_DARK)
			for sx_r: float in [-1.0, 1.0]:
				add_upright_box(st, Vector3(sx_r * wx * 0.45, plinth_h + 0.52, 0.0), Vector3(0.12, 0.08, wz * 0.88), COL_TIMBER_WARM)
				add_upright_box(st, Vector3(sx_r * wx * 0.45, plinth_h + 0.24, 0.0), Vector3(0.07, 0.18, wz * 0.88), COL_TIMBER_DARK)

		add_palace_lantern(st, Vector3(wx * 0.36, plinth_h + wy - 0.10, wz * 0.46), 0.82)
		body_mesh = st.commit()

		# 层叠芦苇茅草坡顶（带竹椽与竹压脊）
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
				var y0: float = lerpf(r_top_y, ey, pow(v0, 0.92)) + 0.04
				var y1: float = lerpf(r_top_y, ey, pow(v1, 0.92))
				var z0: float = side_z * v0 * rhz
				var z1: float = side_z * v1 * (rhz + 0.04)
				if side_z > 0.0:
					add_upright_quad(rst, Vector3(-rhx, y0, z0), Vector3(rhx, y0, z0), Vector3(rhx, y1, z1), Vector3(-rhx, y1, z1), COL_THATCH, Vector2(1.0, 0.25))
				else:
					add_upright_quad(rst, Vector3(rhx, y0, z0), Vector3(-rhx, y0, z0), Vector3(-rhx, y1, z1), Vector3(rhx, y1, z1), COL_THATCH, Vector2(1.0, 0.25))
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(rst, Vector3(-rhx - 0.06, r_top_y + 0.07, 0.0), Vector3(rhx + 0.06, r_top_y + 0.07, 0.0), 0.11, 0.11, 8, COL_TIMBER_DARK, COL_TIMBER_WARM)
		roof_mesh = rst.commit()
		_hall_mesh_cache[pv_key] = {"body": body_mesh, "roof": roof_mesh}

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


## ==================== 4. 江南粉墙黛瓦压顶院墙（含青石墙基与双坡瓦帽） ====================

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

		# 1) 青石条石墙基
		add_upright_box(st, Vector3(0.0, 0.19, 0.0), Vector3(length + 0.08, 0.38, 0.42), COL_STONE)
		# 2) 斑驳粉墙墙身
		add_upright_box(st, Vector3(0.0, 0.38 + (wall_h - 0.52) * 0.5, 0.0), Vector3(length, wall_h - 0.52, 0.32), COL_PLASTER)
		# 园林花格漏窗点缀
		if with_lattice_opening and length >= 3.2:
			var wy_c: float = 0.38 + (wall_h - 0.52) * 0.55
			add_upright_box(st, Vector3(0.0, wy_c, 0.0), Vector3(1.18, 0.78, 0.36), COL_TIMBER_DARK)
			add_upright_quad(st, Vector3(-0.52, wy_c + 0.32, 0.19), Vector3(0.52, wy_c + 0.32, 0.19), Vector3(0.52, wy_c - 0.32, 0.19), Vector3(-0.52, wy_c - 0.32, 0.19), COL_WINDOW)
			add_upright_quad(st, Vector3(0.52, wy_c + 0.32, -0.19), Vector3(-0.52, wy_c + 0.32, -0.19), Vector3(-0.52, wy_c - 0.32, -0.19), Vector3(0.52, wy_c - 0.32, -0.19), COL_WINDOW)

		# 3) 压墙木枋 + 双坡青黛小瓦帽 + 小瓦脊
		var cap_y: float = wall_h - 0.14
		add_upright_box(st, Vector3(0.0, cap_y, 0.0), Vector3(length + 0.12, 0.08, 0.44), COL_TIMBER_DARK)
		var half_l: float = length * 0.5 + 0.10
		add_upright_quad(st, Vector3(-half_l, cap_y + 0.22, 0.0), Vector3(half_l, cap_y + 0.22, 0.0), Vector3(half_l, cap_y + 0.02, 0.28), Vector3(-half_l, cap_y + 0.02, 0.28), COL_TILE_DARK, Vector2(length * 0.4, 0.22))
		add_upright_quad(st, Vector3(half_l, cap_y + 0.22, 0.0), Vector3(-half_l, cap_y + 0.22, 0.0), Vector3(-half_l, cap_y + 0.02, -0.28), Vector3(half_l, cap_y + 0.02, -0.28), COL_TILE_DARK, Vector2(length * 0.4, 0.22))
		add_upright_box(st, Vector3(0.0, cap_y + 0.24, 0.0), Vector3(length + 0.22, 0.07, 0.11), COL_RIDGE)
		wmesh = st.commit()
		_hall_mesh_cache[wkey] = wmesh

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.position = mid
	mi.rotation.y = yaw
	mi.mesh = wmesh
	mi.material_override = ProceduralMeshLib3D.get_shared_arch_material()
	parent.add_child(mi)
	return mi
