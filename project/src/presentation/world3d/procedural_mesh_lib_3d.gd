class_name ProceduralMeshLib3D
extends RefCounted
## 100% 原生 Godot 4.3 3D API（SurfaceTool / ArrayMesh / MultiMeshInstance3D）程序化古建、山石林木与刀光几何库
## 严格对齐 docs/design/20-art-bible.md AB-08：
## - 宋明粉墙黛瓦、反宇飞檐翘角、石拱桥、乌篷船、蟠龙丹鼎、木栈桥、分节翠竹、斧劈皴山岩、盘根巨木与引灵石碑
## - 全部采用显式强类型 GDScript 与顶点色矿物色板（零贴图膨胀、零荧光像素）

const COL_WHITE_WALL: Color = Color(0.76, 0.74, 0.69, 0.55)
const COL_STONE_BASE: Color = Color(0.32, 0.36, 0.37, 0.80)
const COL_DARK_TILE: Color = Color(0.16, 0.20, 0.24, 0.85)
const COL_RIDGE_TILE: Color = Color(0.24, 0.28, 0.32, 0.90)
const COL_TIMBER_DARK: Color = Color(0.23, 0.16, 0.12, 0.78)
const COL_TIMBER_WARM: Color = Color(0.38, 0.25, 0.17, 0.72)
const COL_THATCH_ROOF: Color = Color(0.54, 0.46, 0.31, 0.76)
const COL_WARM_WINDOW: Color = Color(0.82, 0.64, 0.36, 0.99)
const COL_LANTERN_RED: Color = Color(0.76, 0.30, 0.22, 0.99)
const COL_BRONZE_DARK: Color = Color(0.36, 0.29, 0.19, 0.85)
const COL_BRONZE_GOLD: Color = Color(0.66, 0.52, 0.28, 0.88)
const COL_FIRE_EMBER: Color = Color(0.84, 0.45, 0.20, 0.99)
const COL_BAMBOO_CULM: Color = Color(0.26, 0.44, 0.33, 0.70)
const COL_BAMBOO_LEAF: Color = Color(0.21, 0.38, 0.29, 0.65)
const COL_PINE_NEEDLE: Color = Color(0.17, 0.32, 0.26, 0.72)
const COL_CLIFF_SLATE: Color = Color(0.26, 0.31, 0.32, 0.86)
const COL_CAVE_ROOT: Color = Color(0.28, 0.21, 0.16, 0.85)
const COL_JADE_STELE: Color = Color(0.36, 0.68, 0.64, 0.99)

static var _arch_mat: ShaderMaterial = null
static var _contact_skirt_mat: ShaderMaterial = null
static var _contact_disc_mat: ShaderMaterial = null
static var _arch_materials: Array[ShaderMaterial] = []
static var _arch_painted_light_active: bool = false
static var _slash_shader: Shader = null
static var _mesh_cache: Dictionary = {}


static func get_shared_contact_skirt_material() -> ShaderMaterial:
	if _contact_skirt_mat != null:
		return _contact_skirt_mat
	var sh: Shader = load("res://src/presentation/shaders_3d/contact_shadow_3d.gdshader") as Shader
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = sh
	mat.render_priority = -4
	mat.set_shader_parameter("shape_mode", 0)
	mat.set_shader_parameter("shadow_color", Color(0.05, 0.08, 0.10, 0.44))
	_contact_skirt_mat = mat
	return _contact_skirt_mat


static func get_shared_contact_disc_material() -> ShaderMaterial:
	if _contact_disc_mat != null:
		return _contact_disc_mat
	var sh: Shader = load("res://src/presentation/shaders_3d/contact_shadow_3d.gdshader") as Shader
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = sh
	mat.render_priority = -3
	mat.set_shader_parameter("shape_mode", 1)
	mat.set_shader_parameter("shadow_color", Color(0.04, 0.07, 0.09, 0.50))
	_contact_disc_mat = mat
	return _contact_disc_mat


static func _configure_arch_mat(mat: ShaderMaterial) -> void:
	if DisplayServer.get_name() != "headless":
		var tex_bindings: Dictionary = {
			"gobo_tex": "res://assets/world_3d/tex_cloud_bamboo_gobo.png",
			"roof_tile_alb_ao": "res://assets/world_3d/tex_roof_tile_albedo_ao.png",
			"roof_tile_nrm_mk": "res://assets/world_3d/tex_roof_tile_norm_mask.png",
			"plaster_alb_ao": "res://assets/world_3d/tex_plaster_wall_albedo_ao.png",
			"plaster_nrm_mk": "res://assets/world_3d/tex_plaster_wall_norm_mask.png",
			"timber_alb_h": "res://assets/world_3d/tex_cedar_timber_albedo_norm.png",
			"thatch_alb_h": "res://assets/world_3d/tex_thatch_albedo_norm.png",
			"window_alb_emit": "res://assets/world_3d/tex_lattice_window_albedo_emit.png",
			"door_alb_rel": "res://assets/world_3d/tex_geshan_door_albedo_norm.png",
			"bronze_alb_rel": "res://assets/world_3d/tex_bronze_motif_albedo_norm.png",
		}
		for param_k: String in tex_bindings.keys():
			var rpath: String = str(tex_bindings[param_k])
			if ResourceLoader.exists(rpath):
				mat.set_shader_parameter(param_k, load(rpath) as Texture2D)
		mat.set_shader_parameter("use_gobo", true)
		mat.set_shader_parameter("use_baked_atlas", true)
	mat.set_shader_parameter("painted_light_active", _arch_painted_light_active)
	_arch_materials.append(mat)


static func set_arch_painted_lighting(active: bool) -> void:
	_arch_painted_light_active = active
	for i: int in range(_arch_materials.size() - 1, -1, -1):
		var m: ShaderMaterial = _arch_materials[i]
		if m == null or not is_instance_valid(m):
			_arch_materials.remove_at(i)
		else:
			m.set_shader_parameter("painted_light_active", active)


static func step_arch_time(anim_clock: float) -> void:
	for i: int in range(_arch_materials.size() - 1, -1, -1):
		var m: ShaderMaterial = _arch_materials[i]
		if m == null or not is_instance_valid(m):
			_arch_materials.remove_at(i)
		else:
			m.set_shader_parameter("anim_time", anim_clock)


static func get_shared_arch_material() -> ShaderMaterial:
	if _arch_mat != null:
		return _arch_mat
	var arch_sh: Shader = load("res://src/presentation/shaders_3d/cel_ink_arch.gdshader") as Shader
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = arch_sh
	_configure_arch_mat(mat)
	_arch_mat = mat
	return _arch_mat


static func make_fading_roof_material() -> ShaderMaterial:
	var arch_sh: Shader = load("res://src/presentation/shaders_3d/cel_ink_arch.gdshader") as Shader
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = arch_sh
	_configure_arch_mat(mat)
	return mat


static func emit_oriented_tri(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	n0: Vector3,
	n1: Vector3,
	n2: Vector3,
	c0: Color,
	c1: Color,
	c2: Color,
	ao012: Vector3 = Vector3.ONE
) -> void:
	var n_sum: Vector3 = n0 + n1 + n2
	if ((p2 - p0).cross(p1 - p0)).dot(n_sum) >= 0.0:
		st.set_uv2(Vector2(ao012.x, 1.0)); st.set_color(c0); st.set_normal(n0); st.set_uv(uv0); st.add_vertex(p0)
		st.set_uv2(Vector2(ao012.y, 1.0)); st.set_color(c1); st.set_normal(n1); st.set_uv(uv1); st.add_vertex(p1)
		st.set_uv2(Vector2(ao012.z, 1.0)); st.set_color(c2); st.set_normal(n2); st.set_uv(uv2); st.add_vertex(p2)
	else:
		st.set_uv2(Vector2(ao012.x, 1.0)); st.set_color(c0); st.set_normal(n0); st.set_uv(uv0); st.add_vertex(p0)
		st.set_uv2(Vector2(ao012.z, 1.0)); st.set_color(c2); st.set_normal(n2); st.set_uv(uv2); st.add_vertex(p2)
		st.set_uv2(Vector2(ao012.y, 1.0)); st.set_color(c1); st.set_normal(n1); st.set_uv(uv1); st.add_vertex(p1)


static func add_box_to_st(
	st: SurfaceTool,
	center: Vector3,
	size: Vector3,
	col: Color,
	rot_y: float = 0.0
) -> void:
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	var basis_rot: Basis = Basis(Vector3.UP, rot_y)
	var corners: Array[Vector3] = [
		Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz),
		Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz),
	]
	for i: int in range(8):
		corners[i] = center + basis_rot * corners[i]
	var faces: Array[Array] = [
		[0, 3, 2, 1, Vector3(0.0, 0.0, -1.0)],
		[4, 5, 6, 7, Vector3(0.0, 0.0, 1.0)],
		[0, 4, 7, 3, Vector3(-1.0, 0.0, 0.0)],
		[1, 2, 6, 5, Vector3(1.0, 0.0, 0.0)],
		[3, 7, 6, 2, Vector3(0.0, 1.0, 0.0)],
		[0, 1, 5, 4, Vector3(0.0, -1.0, 0.0)],
	]
	for f: Array in faces:
		var n: Vector3 = (basis_rot * (f[4] as Vector3)).normalized()
		var p0: Vector3 = corners[int(f[0])]
		var p1: Vector3 = corners[int(f[1])]
		var p2: Vector3 = corners[int(f[2])]
		var p3: Vector3 = corners[int(f[3])]
		emit_oriented_tri(st, p0, p1, p2, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), n, n, n, col, col, col)
		emit_oriented_tri(st, p0, p2, p3, Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0), n, n, n, col, col, col)


static func add_tapered_cylinder_to_st(
	st: SurfaceTool,
	base_pos: Vector3,
	top_pos: Vector3,
	r_bottom: float,
	r_top: float,
	segs: int,
	col_bottom: Color,
	col_top: Color,
	cap_ends: bool = true
) -> void:
	var axis: Vector3 = top_pos - base_pos
	var len: float = axis.length()
	if len <= 0.0001:
		return
	var up_dir: Vector3 = axis / len
	var ref: Vector3 = Vector3.FORWARD if absf(up_dir.dot(Vector3.UP)) > 0.92 else Vector3.UP
	var right_dir: Vector3 = up_dir.cross(ref).normalized()
	var fwd_dir: Vector3 = right_dir.cross(up_dir).normalized()

	for s: int in range(segs):
		var a0: float = float(s) / float(segs) * TAU
		var a1: float = float(s + 1) / float(segs) * TAU
		var d0: Vector3 = right_dir * cos(a0) + fwd_dir * sin(a0)
		var d1: Vector3 = right_dir * cos(a1) + fwd_dir * sin(a1)
		var b0: Vector3 = base_pos + d0 * r_bottom
		var b1: Vector3 = base_pos + d1 * r_bottom
		var t0: Vector3 = top_pos + d0 * r_top
		var t1: Vector3 = top_pos + d1 * r_top
		var slope: float = (r_bottom - r_top) / len
		var n0: Vector3 = (d0 + up_dir * slope).normalized()
		var n1: Vector3 = (d1 + up_dir * slope).normalized()
		var u0: float = float(s) / float(segs)
		var u1: float = float(s + 1) / float(segs)

		emit_oriented_tri(st, b0, t0, t1, Vector2(u0, 0.0), Vector2(u0, 1.0), Vector2(u1, 1.0), n0, n0, n1, col_bottom, col_top, col_top)
		emit_oriented_tri(st, b0, t1, b1, Vector2(u0, 0.0), Vector2(u1, 1.0), Vector2(u1, 0.0), n0, n1, n1, col_bottom, col_top, col_bottom)

		if cap_ends and r_top > 0.002:
			emit_oriented_tri(st, top_pos, t0, t1, Vector2(0.5, 0.5), Vector2(0.5, 1.0), Vector2(1.0, 0.5), up_dir, up_dir, up_dir, col_top, col_top, col_top)


static func build_swept_gable_roof_mesh(
	width: float,
	depth: float,
	ridge_h: float,
	corner_lift: float,
	tile_col: Color = COL_DARK_TILE,
	is_thatch: bool = false
) -> ArrayMesh:
	var cache_key: String = "roof_%.2f_%.2f_%.2f_%.2f_%s" % [width, depth, ridge_h, corner_lift, str(is_thatch)]
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as ArrayMesh

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var nx: int = 18
	var nz: int = 12
	var hw: float = width * 0.5
	var hd: float = depth * 0.5
	var thickness: float = 0.14 if not is_thatch else 0.22

	for side: int in [-1, 1]:
		var fside: float = float(side)
		var grid: Array[PackedVector3Array] = []
		for iz: int in range(nz + 1):
			var row_pts: PackedVector3Array = PackedVector3Array()
			var tz: float = float(iz) / float(nz)
			var base_y: float = ridge_h * pow(1.0 - tz, 1.38)
			for ix: int in range(nx + 1):
				var tx: float = (float(ix) / float(nx)) * 2.0 - 1.0
				var x: float = tx * hw * (1.0 + 0.06 * pow(tz, 2.0))
				var z: float = fside * tz * hd * (1.0 + 0.05 * pow(absf(tx), 2.2))
				var lift: float = corner_lift * pow(absf(tx), 2.4) * pow(tz, 1.7)
				var flute: float = 0.028 * cos(tx * width * 9.5) * (0.3 + 0.7 * tz) if not is_thatch else 0.015 * sin(tx * 22.0)
				row_pts.append(Vector3(x, base_y + lift + flute, z))
			grid.append(row_pts)

		for iz: int in range(nz):
			for ix: int in range(nx):
				var p00: Vector3 = grid[iz][ix]
				var p10: Vector3 = grid[iz][ix + 1]
				var p01: Vector3 = grid[iz + 1][ix]
				var p11: Vector3 = grid[iz + 1][ix + 1]
				var n: Vector3 = (p10 - p00).cross(p01 - p00).normalized()
				if n.y < 0.0:
					n = -n
				var c_top: Color = tile_col.lightened(0.05 * (1.0 - float(iz) / float(nz)))
				emit_oriented_tri(st, p00, p10, p11, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), n, n, n, c_top, c_top, c_top)
				emit_oriented_tri(st, p00, p11, p01, Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0), n, n, n, c_top, c_top, c_top)

		var eave_row: PackedVector3Array = grid[nz]
		var fn_z: Vector3 = Vector3(0.0, -0.15, fside).normalized()
		for ix: int in range(nx):
			var e0: Vector3 = eave_row[ix]
			var e1: Vector3 = eave_row[ix + 1]
			var b0: Vector3 = e0 - Vector3(0.0, thickness, 0.0)
			var b1: Vector3 = e1 - Vector3(0.0, thickness, 0.0)
			emit_oriented_tri(st, e0, e1, b1, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), fn_z, fn_z, fn_z, COL_TIMBER_DARK, COL_TIMBER_DARK, COL_TIMBER_DARK)
			emit_oriented_tri(st, e0, b1, b0, Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0), fn_z, fn_z, fn_z, COL_TIMBER_DARK, COL_TIMBER_DARK, COL_TIMBER_DARK)

	# Main top ridge beam (正脊) + upturned dragon-tail finials (鸱吻)
	if not is_thatch:
		add_box_to_st(st, Vector3(0.0, ridge_h + 0.08, 0.0), Vector3(width * 0.96, 0.18, 0.20), COL_RIDGE_TILE)
		for sx: float in [-1.0, 1.0]:
			add_tapered_cylinder_to_st(
				st,
				Vector3(sx * hw * 0.94, ridge_h + 0.06, 0.0),
				Vector3(sx * (hw * 1.02), ridge_h + 0.36, 0.0),
				0.12,
				0.05,
				6,
				COL_RIDGE_TILE,
				COL_RIDGE_TILE.lightened(0.08)
			)
	else:
		add_box_to_st(st, Vector3(0.0, ridge_h + 0.06, 0.0), Vector3(width * 0.94, 0.16, 0.28), COL_TIMBER_WARM)

	var mesh: ArrayMesh = st.commit()
	_mesh_cache[cache_key] = mesh
	return mesh


static func spawn_jiangnan_house(
	parent: Node3D,
	node_name: String,
	pos_3d: Vector3,
	width: float,
	depth: float,
	wall_h: float,
	rot_y: float = 0.0,
	fading_roof: bool = false
) -> Dictionary:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	root.rotation.y = rot_y
	parent.add_child(root)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1. Chamfered stone plinth foundation (青石台基)
	var plinth_h: float = 0.36
	add_box_to_st(st, Vector3(0.0, plinth_h * 0.5, 0.0), Vector3(width + 0.32, plinth_h, depth + 0.32), COL_STONE_BASE)
	# Front stone doorstep
	add_box_to_st(st, Vector3(0.0, plinth_h * 0.32, depth * 0.5 + 0.28), Vector3(width * 0.36, plinth_h * 0.64, 0.38), COL_STONE_BASE.lightened(0.08))

	# 2. Whitewashed plaster walls (粉墙 — recessed strictly below roof slope so zero gable pokes through!)
	add_box_to_st(st, Vector3(0.0, plinth_h + wall_h * 0.5, 0.0), Vector3(width, wall_h, depth), COL_WHITE_WALL)
	for sx: float in [-1.0, 1.0]:
		var gx: float = sx * (width * 0.48)
		add_box_to_st(st, Vector3(gx, plinth_h + wall_h + 0.28, 0.0), Vector3(0.14, 0.56, depth * 0.42), COL_WHITE_WALL)

	# 3. Corner timber columns & eave tie-beams (朱檀立柱与额枋)
	var col_r: float = 0.11
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var cpos: Vector3 = Vector3(sx * (width * 0.5 + 0.02), plinth_h, sz * (depth * 0.5 + 0.02))
			add_tapered_cylinder_to_st(st, cpos, cpos + Vector3(0.0, wall_h, 0.0), col_r, col_r * 0.92, 8, COL_TIMBER_DARK, COL_TIMBER_DARK)
	add_box_to_st(st, Vector3(0.0, plinth_h + wall_h - 0.12, depth * 0.5 + 0.03), Vector3(width + 0.12, 0.18, 0.10), COL_TIMBER_DARK)
	add_box_to_st(st, Vector3(0.0, plinth_h + 0.16, depth * 0.5 + 0.02), Vector3(width + 0.08, 0.32, 0.08), COL_STONE_BASE.darkened(0.12))

	# 4. Double-leaf timber doorway with lintel & carved 井字槅扇 lattice windows!
	var door_h: float = minf(wall_h * 0.78, 2.32)
	var door_w: float = minf(width * 0.28, 1.32)
	var dz: float = depth * 0.5
	add_box_to_st(st, Vector3(0.0, plinth_h + door_h * 0.5, dz + 0.025), Vector3(door_w, door_h, 0.07), COL_TIMBER_WARM)
	add_box_to_st(st, Vector3(0.0, plinth_h + door_h * 0.5, dz + 0.065), Vector3(0.05, door_h, 0.03), COL_TIMBER_DARK)
	add_box_to_st(st, Vector3(0.0, plinth_h + door_h + 0.06, dz + 0.06), Vector3(door_w + 0.22, 0.10, 0.14), COL_TIMBER_DARK)

	var warm_paper: Color = Color(0.72, 0.56, 0.36, 0.99)
	for sx: float in [-1.0, 1.0]:
		var wx: float = sx * width * 0.30
		var wy: float = plinth_h + wall_h * 0.55
		var ww: float = width * 0.18
		var wh: float = 0.86
		# Outer frame + sill + warm Xuan paper + 2x2 lattice muntin bars (窗棂)
		add_box_to_st(st, Vector3(wx, wy, dz + 0.025), Vector3(ww + 0.10, wh + 0.10, 0.07), COL_TIMBER_DARK)
		add_box_to_st(st, Vector3(wx, wy - wh * 0.5 - 0.05, dz + 0.06), Vector3(ww + 0.18, 0.07, 0.14), COL_TIMBER_WARM)
		add_box_to_st(st, Vector3(wx, wy, dz + 0.052), Vector3(ww, wh, 0.03), warm_paper)
		for mx: float in [-0.18, 0.18]:
			add_box_to_st(st, Vector3(wx + mx * ww, wy, dz + 0.072), Vector3(0.032, wh, 0.025), COL_TIMBER_DARK)
		for my: float in [-0.18, 0.18]:
			add_box_to_st(st, Vector3(wx, wy + my * wh, dz + 0.072), Vector3(ww, 0.032, 0.025), COL_TIMBER_DARK)

	var body_mi: MeshInstance3D = MeshInstance3D.new()
	body_mi.name = "BodyMesh"
	body_mi.mesh = st.commit()
	body_mi.material_override = get_shared_arch_material()
	body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(body_mi)

	# 5. Swept curved dark-tile roof (反宇飞檐黛瓦顶)
	var roof_mi: MeshInstance3D = MeshInstance3D.new()
	roof_mi.name = "RoofMesh"
	roof_mi.mesh = build_swept_gable_roof_mesh(width + 1.12, depth + 1.12, 1.42, 0.36, COL_DARK_TILE, false)
	roof_mi.position = Vector3(0.0, plinth_h + wall_h - 0.04, 0.0)
	var rmat: ShaderMaterial = make_fading_roof_material() if fading_roof else get_shared_arch_material()
	roof_mi.material_override = rmat
	roof_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(roof_mi)

	return {
		"node": root,
		"roof_mesh": roof_mi,
		"roof_mat": rmat,
		"total_height": plinth_h + wall_h + 1.56,
	}


static func spawn_paifang_archway(parent: Node3D, node_name: String, pos_3d: Vector3, rot_y: float = 0.0) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	root.rotation.y = rot_y
	parent.add_child(root)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var xs: Array[float] = [-2.55, -1.15, 1.15, 2.55]
	var hs: Array[float] = [3.45, 4.35, 4.35, 3.45]
	for i: int in range(4):
		var px: float = xs[i]
		add_box_to_st(st, Vector3(px, 0.24, 0.0), Vector3(0.46, 0.48, 0.62), COL_STONE_BASE)
		add_tapered_cylinder_to_st(st, Vector3(px, 0.45, 0.0), Vector3(px, hs[i], 0.0), 0.14, 0.12, 10, COL_TIMBER_DARK, COL_TIMBER_WARM)

	add_box_to_st(st, Vector3(0.0, 3.35, 0.0), Vector3(5.35, 0.24, 0.24), COL_TIMBER_DARK)
	add_box_to_st(st, Vector3(0.0, 4.05, 0.0), Vector3(2.55, 0.28, 0.24), COL_TIMBER_WARM)
	add_box_to_st(st, Vector3(0.0, 3.70, 0.0), Vector3(1.45, 0.46, 0.16), COL_BRONZE_DARK)

	for sx: float in [-1.0, 1.0]:
		var lx: float = sx * 1.85
		add_tapered_cylinder_to_st(st, Vector3(lx, 2.62, 0.12), Vector3(lx, 3.02, 0.12), 0.17, 0.17, 8, COL_LANTERN_RED, COL_LANTERN_RED)
		add_box_to_st(st, Vector3(lx, 3.05, 0.12), Vector3(0.24, 0.06, 0.24), COL_TIMBER_DARK)
		add_box_to_st(st, Vector3(lx, 2.58, 0.12), Vector3(0.22, 0.06, 0.22), COL_BRONZE_GOLD)

	var body_mi: MeshInstance3D = MeshInstance3D.new()
	body_mi.mesh = st.commit()
	body_mi.material_override = get_shared_arch_material()
	root.add_child(body_mi)

	var top_roof: MeshInstance3D = MeshInstance3D.new()
	top_roof.mesh = build_swept_gable_roof_mesh(3.30, 1.55, 0.82, 0.28)
	top_roof.position = Vector3(0.0, 4.25, 0.0)
	top_roof.material_override = get_shared_arch_material()
	root.add_child(top_roof)

	for sx: float in [-1.0, 1.0]:
		var side_roof: MeshInstance3D = MeshInstance3D.new()
		side_roof.mesh = build_swept_gable_roof_mesh(1.85, 1.35, 0.62, 0.22)
		side_roof.position = Vector3(sx * 1.92, 3.38, 0.0)
		side_roof.material_override = get_shared_arch_material()
		root.add_child(side_roof)

	return root


static func spawn_thatched_pavilion(
	parent: Node3D,
	node_name: String,
	pos_3d: Vector3,
	width: float,
	depth: float,
	pillar_h: float,
	rot_y: float = 0.0,
	fading_roof: bool = false
) -> Dictionary:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	root.rotation.y = rot_y
	parent.add_child(root)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	add_box_to_st(st, Vector3(0.0, 0.15, 0.0), Vector3(width + 0.35, 0.30, depth + 0.35), COL_STONE_BASE)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var p: Vector3 = Vector3(sx * width * 0.46, 0.28, sz * depth * 0.46)
			add_tapered_cylinder_to_st(st, p, p + Vector3(0.0, pillar_h, 0.0), 0.10, 0.09, 8, COL_TIMBER_WARM, COL_TIMBER_WARM)
		add_box_to_st(st, Vector3(sx * width * 0.46, 0.62, 0.0), Vector3(0.08, 0.45, depth * 0.88), COL_TIMBER_WARM)

	var body_mi: MeshInstance3D = MeshInstance3D.new()
	body_mi.mesh = st.commit()
	body_mi.material_override = get_shared_arch_material()
	root.add_child(body_mi)

	var roof_mi: MeshInstance3D = MeshInstance3D.new()
	roof_mi.name = "RoofMesh"
	roof_mi.mesh = build_swept_gable_roof_mesh(width + 1.1, depth + 1.1, 1.25, 0.18, COL_THATCH_ROOF.darkened(0.12), true)
	roof_mi.position = Vector3(0.0, 0.26 + pillar_h, 0.0)
	var rmat: ShaderMaterial = make_fading_roof_material() if fading_roof else get_shared_arch_material()
	roof_mi.material_override = rmat
	root.add_child(roof_mi)

	return {"node": root, "roof_mesh": roof_mi, "roof_mat": rmat}


static func spawn_courtyard_wall(
	parent: Node3D,
	node_name: String,
	p_start: Vector3,
	p_end: Vector3,
	wall_h: float = 2.15
) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	var mid: Vector3 = (p_start + p_end) * 0.5
	var diff: Vector3 = p_end - p_start
	var length: float = Vector2(diff.x, diff.z).length()
	var yaw: float = atan2(diff.x, diff.z) - PI * 0.5
	root.position = mid
	root.rotation.y = yaw
	parent.add_child(root)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	add_box_to_st(st, Vector3(0.0, 0.22, 0.0), Vector3(length, 0.44, 0.36), COL_STONE_BASE)
	add_box_to_st(st, Vector3(0.0, 0.44 + (wall_h - 0.44) * 0.5, 0.0), Vector3(length, wall_h - 0.44, 0.28), COL_WHITE_WALL)
	add_box_to_st(st, Vector3(0.0, wall_h + 0.08, 0.0), Vector3(length + 0.16, 0.18, 0.46), COL_DARK_TILE)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = get_shared_arch_material()
	root.add_child(mi)
	return root


static func spawn_bronze_cauldron(parent: Node3D, node_name: String, pos_3d: Vector3) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	parent.add_child(root)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var patina_dark: Color = Color(0.18, 0.24, 0.21, 0.88)
	var patina_mid: Color = Color(0.27, 0.32, 0.25, 0.88)
	var gilt_rim: Color = Color(0.52, 0.41, 0.22, 0.88)

	# Octagonal carved stone altar dais + glowing fire brazier underneath cauldron!
	add_tapered_cylinder_to_st(st, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.24, 0.0), 1.05, 0.92, 8, COL_STONE_BASE, COL_STONE_BASE.lightened(0.08))
	add_tapered_cylinder_to_st(st, Vector3(0.0, 0.24, 0.0), Vector3(0.0, 0.44, 0.0), 0.48, 0.36, 10, COL_FIRE_EMBER.darkened(0.25), COL_FIRE_EMBER)

	# 3 heavy antique bronze tripod legs
	for i: int in range(3):
		var ang: float = float(i) / 3.0 * TAU + 0.4
		var foot: Vector3 = Vector3(cos(ang) * 0.56, 0.22, sin(ang) * 0.56)
		var hip: Vector3 = Vector3(cos(ang) * 0.46, 0.78, sin(ang) * 0.46)
		add_tapered_cylinder_to_st(st, foot, hip, 0.10, 0.14, 8, patina_dark, gilt_rim)

	# Antique patinated bronze belly + gilded relief band + glowing fire seam + carved bronze dome lid & finial
	add_tapered_cylinder_to_st(st, Vector3(0.0, 0.62, 0.0), Vector3(0.0, 1.08, 0.0), 0.48, 0.66, 16, patina_dark, patina_mid, false)
	add_tapered_cylinder_to_st(st, Vector3(0.0, 1.08, 0.0), Vector3(0.0, 1.22, 0.0), 0.68, 0.68, 16, gilt_rim, gilt_rim, false)
	add_tapered_cylinder_to_st(st, Vector3(0.0, 1.22, 0.0), Vector3(0.0, 1.48, 0.0), 0.66, 0.56, 16, patina_mid, patina_dark, false)
	add_tapered_cylinder_to_st(st, Vector3(0.0, 1.48, 0.0), Vector3(0.0, 1.54, 0.0), 0.60, 0.58, 16, gilt_rim, COL_FIRE_EMBER, false)
	add_tapered_cylinder_to_st(st, Vector3(0.0, 1.54, 0.0), Vector3(0.0, 1.76, 0.0), 0.62, 0.24, 16, patina_dark, patina_mid, true)
	add_tapered_cylinder_to_st(st, Vector3(0.0, 1.76, 0.0), Vector3(0.0, 1.94, 0.0), 0.14, 0.05, 10, gilt_rim, COL_FIRE_EMBER, true)
	for sx: float in [-1.0, 1.0]:
		add_box_to_st(st, Vector3(sx * 0.64, 1.62, 0.0), Vector3(0.09, 0.26, 0.28), gilt_rim)

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = get_shared_arch_material()
	root.add_child(mi)
	return root


static func spawn_stone_arch_bridge(parent: Node3D, node_name: String, pos_3d: Vector3, span: float = 5.4, width: float = 2.8, rot_y: float = 0.0) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	root.rotation.y = rot_y
	parent.add_child(root)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 16
	var hw: float = width * 0.5
	var deck_col: Color = COL_STONE_BASE.lightened(0.10)
	var side_col: Color = COL_STONE_BASE.darkened(0.08)
	var rail_col: Color = COL_WHITE_WALL.darkened(0.14)

	# Continuous smooth lofted arch bridge deck & side spandrel walls (zero stair-step gaps!)
	for i: int in range(segs):
		var t0: float = (float(i) / float(segs)) * 2.0 - 1.0
		var t1: float = (float(i + 1) / float(segs)) * 2.0 - 1.0
		var x0: float = t0 * span * 0.5
		var x1: float = t1 * span * 0.5
		var top0: float = 1.08 * (1.0 - t0 * t0) + 0.16
		var top1: float = 1.08 * (1.0 - t1 * t1) + 0.16
		var bot0: float = 0.86 * maxf(0.0, 1.0 - t0 * t0 * 1.18) - 0.12
		var bot1: float = 0.86 * maxf(0.0, 1.0 - t1 * t1 * 1.18) - 0.12
		var n_top: Vector3 = Vector3(-(top1 - top0), x1 - x0, 0.0).normalized()

		# Smooth top road surface
		emit_oriented_tri(st, Vector3(x0, top0, -hw), Vector3(x1, top1, -hw), Vector3(x1, top1, hw), Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, n_top, n_top, n_top, deck_col, deck_col, deck_col)
		emit_oriented_tri(st, Vector3(x0, top0, -hw), Vector3(x1, top1, hw), Vector3(x0, top0, hw), Vector2.ZERO, Vector2.ONE, Vector2.DOWN, n_top, n_top, n_top, deck_col, deck_col, deck_col)

		# Continuous front & back stone arch spandrels + continuous curved parapet railings
		for sz: float in [-1.0, 1.0]:
			var z_wall: float = sz * hw
			var fn: Vector3 = Vector3(0.0, 0.0, sz)
			emit_oriented_tri(st, Vector3(x0, bot0, z_wall), Vector3(x1, bot1, z_wall), Vector3(x1, top1, z_wall), Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, fn, fn, fn, side_col, side_col, side_col)
			emit_oriented_tri(st, Vector3(x0, bot0, z_wall), Vector3(x1, top1, z_wall), Vector3(x0, top0, z_wall), Vector2.ZERO, Vector2.ONE, Vector2.DOWN, fn, fn, fn, side_col, side_col, side_col)
			# Parapet rail panel
			var r_h: float = 0.42
			var z_in: float = sz * (hw - 0.12)
			emit_oriented_tri(st, Vector3(x0, top0, z_wall), Vector3(x1, top1, z_wall), Vector3(x1, top1 + r_h, z_wall), Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, fn, fn, fn, rail_col, rail_col, rail_col)
			emit_oriented_tri(st, Vector3(x0, top0, z_wall), Vector3(x1, top1 + r_h, z_wall), Vector3(x0, top0 + r_h, z_wall), Vector2.ZERO, Vector2.ONE, Vector2.DOWN, fn, fn, fn, rail_col, rail_col, rail_col)
			emit_oriented_tri(st, Vector3(x0, top0 + r_h, z_in), Vector3(x1, top1 + r_h, z_in), Vector3(x1, top1 + r_h, z_wall), Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector3.UP, Vector3.UP, Vector3.UP, deck_col, deck_col, deck_col)
			emit_oriented_tri(st, Vector3(x0, top0 + r_h, z_in), Vector3(x1, top1 + r_h, z_wall), Vector3(x0, top0 + r_h, z_wall), Vector2.ZERO, Vector2.ONE, Vector2.DOWN, Vector3.UP, Vector3.UP, Vector3.UP, deck_col, deck_col, deck_col)
			if i % 4 == 0:
				add_box_to_st(st, Vector3(x0, top0 + 0.34, sz * (hw - 0.06)), Vector3(0.16, 0.68, 0.16), deck_col.lightened(0.08))

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = get_shared_arch_material()
	root.add_child(mi)
	return root


static func spawn_wupeng_boat(parent: Node3D, node_name: String, pos_3d: Vector3, rot_y: float = 0.0) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	root.rotation.y = rot_y
	parent.add_child(root)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	add_box_to_st(st, Vector3(0.0, 0.16, 0.0), Vector3(2.8, 0.28, 1.02), COL_TIMBER_DARK)
	add_tapered_cylinder_to_st(st, Vector3(1.35, 0.20, 0.0), Vector3(2.05, 0.34, 0.0), 0.48, 0.12, 6, COL_TIMBER_DARK, COL_TIMBER_WARM)
	add_tapered_cylinder_to_st(st, Vector3(-1.35, 0.20, 0.0), Vector3(-2.02, 0.32, 0.0), 0.48, 0.14, 6, COL_TIMBER_DARK, COL_TIMBER_WARM)
	add_tapered_cylinder_to_st(st, Vector3(-0.85, 0.34, 0.0), Vector3(0.85, 0.34, 0.0), 0.52, 0.52, 10, COL_THATCH_ROOF.darkened(0.28), COL_THATCH_ROOF.darkened(0.20))
	add_tapered_cylinder_to_st(st, Vector3(1.65, 0.32, 0.0), Vector3(1.95, 1.22, 0.0), 0.04, 0.03, 6, COL_TIMBER_DARK, COL_TIMBER_DARK)
	add_tapered_cylinder_to_st(st, Vector3(1.95, 0.90, 0.0), Vector3(1.95, 1.15, 0.0), 0.12, 0.12, 8, COL_LANTERN_RED, COL_LANTERN_RED)

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = get_shared_arch_material()
	root.add_child(mi)
	return root


static func spawn_plank_bridge(parent: Node3D, node_name: String, pos_3d: Vector3, length: float, width: float, rot_y: float = 0.0) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	root.rotation.y = rot_y
	parent.add_child(root)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var planks: int = maxi(6, int(length / 0.42))
	for i: int in range(planks):
		var px: float = -length * 0.5 + (float(i) + 0.5) * (length / float(planks))
		add_box_to_st(st, Vector3(px, 0.08, 0.0), Vector3(0.34, 0.12, width), COL_TIMBER_WARM.darkened(0.06 * float(i % 2)))
	for sz: float in [-1.0, 1.0]:
		add_box_to_st(st, Vector3(0.0, 0.02, sz * width * 0.42), Vector3(length, 0.16, 0.16), COL_TIMBER_DARK)
		add_box_to_st(st, Vector3(0.0, 0.78, sz * width * 0.46), Vector3(length, 0.08, 0.08), COL_TIMBER_WARM)
		for p_i: int in range(5):
			var post_x: float = -length * 0.46 + float(p_i) * (length * 0.23)
			add_tapered_cylinder_to_st(st, Vector3(post_x, -1.6, sz * width * 0.46), Vector3(post_x, 0.88, sz * width * 0.46), 0.10, 0.08, 6, COL_TIMBER_DARK, COL_TIMBER_WARM)

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = get_shared_arch_material()
	root.add_child(mi)
	return root


static func _add_bamboo_leaf_blade(st: SurfaceTool, origin: Vector3, dir: Vector3, length: float, width: float, col: Color) -> void:
	var fwd: Vector3 = dir.normalized()
	var side: Vector3 = fwd.cross(Vector3.UP).normalized()
	if side.length_squared() < 0.01:
		side = Vector3.RIGHT
	var n_up: Vector3 = side.cross(fwd).normalized()
	if n_up.y < 0.0:
		n_up = -n_up
	var p_base: Vector3 = origin
	var p_mid_l: Vector3 = origin + fwd * (length * 0.38) + side * (width * 0.5) + Vector3(0.0, 0.02, 0.0)
	var p_mid_r: Vector3 = origin + fwd * (length * 0.38) - side * (width * 0.5) + Vector3(0.0, 0.02, 0.0)
	var p_tip: Vector3 = origin + fwd * length - Vector3(0.0, length * 0.18, 0.0)
	var tip_col: Color = col.lightened(0.08)
	# Double-sided slender pointed Chinese ink bamboo leaf (介字竹叶)
	emit_oriented_tri(st, p_base, p_mid_l, p_tip, Vector2.ZERO, Vector2(0.5, 0.5), Vector2.ONE, n_up, n_up, n_up, col, col, tip_col)
	emit_oriented_tri(st, p_base, p_tip, p_mid_r, Vector2.ZERO, Vector2.ONE, Vector2(0.5, 0.5), n_up, n_up, n_up, col, tip_col, col)
	emit_oriented_tri(st, p_base, p_tip, p_mid_l, Vector2.ZERO, Vector2.ONE, Vector2(0.5, 0.5), -n_up, -n_up, -n_up, col, tip_col, col)
	emit_oriented_tri(st, p_base, p_mid_r, p_tip, Vector2.ZERO, Vector2(0.5, 0.5), Vector2.ONE, -n_up, -n_up, -n_up, col, col, tip_col)


static func spawn_bamboo_cluster(parent: Node3D, node_name: String, pos_3d: Vector3, seed_val: int, culm_count: int = 7) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	parent.add_child(root)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for c: int in range(culm_count):
		var ang: float = float(c) / float(culm_count) * TAU + rng.randf_range(-0.25, 0.25)
		var dist: float = rng.randf_range(0.14, 0.76) if c > 0 else 0.04
		var base: Vector3 = Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		var lean: Vector3 = Vector3(cos(ang) * 0.46, 0.0, sin(ang) * 0.38)
		var h_tot: float = rng.randf_range(4.4, 6.5)
		var segs: int = 6
		var prev_p: Vector3 = base
		for s: int in range(1, segs + 1):
			var t: float = float(s) / float(segs)
			var next_p: Vector3 = base + Vector3(lean.x * t * t, h_tot * t, lean.z * t * t)
			var r0: float = lerpf(0.072, 0.028, float(s - 1) / float(segs))
			var r1: float = lerpf(0.072, 0.026, t)
			add_tapered_cylinder_to_st(st, prev_p, next_p, r0, r1, 6, COL_BAMBOO_CULM.darkened(0.08), COL_BAMBOO_CULM.lightened(0.06), false)
			# Bamboo node ring (竹节)
			add_tapered_cylinder_to_st(st, next_p - Vector3(0.0, 0.02, 0.0), next_p + Vector3(0.0, 0.02, 0.0), r1 * 1.25, r1 * 1.15, 6, COL_BAMBOO_CULM.darkened(0.18), COL_BAMBOO_CULM, false)
			if s >= 3:
				for sprig: int in range(2):
					var sa: float = ang + float(sprig) * 2.2 + float(s) * 1.1
					var twig_end: Vector3 = next_p + Vector3(cos(sa) * 0.22, 0.10, sin(sa) * 0.22)
					for blade_i: int in range(3):
						var ba: float = sa + float(blade_i - 1) * 0.52
						var bdir: Vector3 = Vector3(cos(ba), -0.18 - 0.08 * float(blade_i % 2), sin(ba))
						_add_bamboo_leaf_blade(st, twig_end, bdir, 0.68, 0.16, COL_BAMBOO_LEAF.lightened(0.03 * float(blade_i)))
			prev_p = next_p

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = get_shared_arch_material()
	root.add_child(mi)
	return root


static func spawn_ancient_camphor_tree(parent: Node3D, node_name: String, pos_3d: Vector3, fading_canopy: bool = false) -> Dictionary:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	parent.add_child(root)

	var st_trunk: SurfaceTool = SurfaceTool.new()
	st_trunk.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Flared root buttresses + gnarled twisting trunk + spreading boughs
	for r_i: int in range(5):
		var ra: float = float(r_i) / 5.0 * TAU
		add_tapered_cylinder_to_st(st_trunk, Vector3(cos(ra) * 0.62, 0.0, sin(ra) * 0.58), Vector3(cos(ra) * 0.18, 0.85, sin(ra) * 0.18), 0.16, 0.12, 6, COL_CAVE_ROOT.darkened(0.15), COL_CAVE_ROOT)
	add_tapered_cylinder_to_st(st_trunk, Vector3(0.0, 0.0, 0.0), Vector3(0.08, 2.45, -0.05), 0.44, 0.28, 10, COL_CAVE_ROOT, COL_TIMBER_WARM)
	for b: int in range(5):
		var ba: float = float(b) / 5.0 * TAU + 0.35
		add_tapered_cylinder_to_st(
			st_trunk,
			Vector3(0.05, 2.05, 0.0),
			Vector3(cos(ba) * 1.55, 3.45 + 0.15 * float(b % 2), sin(ba) * 1.45),
			0.19,
			0.08,
			7,
			COL_TIMBER_WARM,
			COL_TIMBER_DARK
		)
	var trunk_mi: MeshInstance3D = MeshInstance3D.new()
	trunk_mi.mesh = st_trunk.commit()
	trunk_mi.material_override = get_shared_arch_material()
	root.add_child(trunk_mi)

	# Layered Song-painting cloud-pad foliage tiers (云片式苍翠树冠) instead of round balls!
	var st_canopy: SurfaceTool = SurfaceTool.new()
	st_canopy.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pads: Array[Vector4] = [
		Vector4(0.0, 4.35, 0.0, 1.65),
		Vector4(-1.35, 3.55, 0.45, 1.35),
		Vector4(1.40, 3.65, -0.35, 1.38),
		Vector4(0.35, 3.70, 1.25, 1.25),
		Vector4(-0.45, 3.80, -1.20, 1.28),
		Vector4(-0.85, 4.10, -0.45, 1.18),
		Vector4(0.90, 4.15, 0.55, 1.15),
	]
	for pi: int in range(pads.size()):
		var pf: Vector4 = pads[pi]
		var c: Vector3 = Vector3(pf.x, pf.y, pf.z)
		var rad: float = pf.w
		var segs: int = 10
		var bot_c: Color = COL_PINE_NEEDLE.darkened(0.14)
		var top_c: Color = COL_BAMBOO_LEAF.lightened(0.05 + 0.02 * float(pi % 3))
		for s: int in range(segs):
			var a0: float = float(s) / float(segs) * TAU
			var a1: float = float(s + 1) / float(segs) * TAU
			var r_scallop0: float = rad * (0.90 + 0.12 * sin(a0 * 3.0 + float(pi)))
			var r_scallop1: float = rad * (0.90 + 0.12 * sin(a1 * 3.0 + float(pi)))
			var m0: Vector3 = c + Vector3(cos(a0) * r_scallop0, 0.0, sin(a0) * r_scallop0 * 0.88)
			var m1: Vector3 = c + Vector3(cos(a1) * r_scallop1, 0.0, sin(a1) * r_scallop1 * 0.88)
			var peak: Vector3 = c + Vector3(0.0, rad * 0.34, 0.0)
			var base_p: Vector3 = c - Vector3(0.0, rad * 0.18, 0.0)
			var n_top: Vector3 = ((m0 - peak) + (m1 - peak) + Vector3(0.0, rad * 1.4, 0.0)).normalized()
			emit_oriented_tri(st_canopy, peak, m0, m1, Vector2(0.5, 0.5), Vector2.ZERO, Vector2.RIGHT, n_top, n_top, n_top, top_c, bot_c.lightened(0.08), bot_c.lightened(0.08))
			emit_oriented_tri(st_canopy, base_p, m1, m0, Vector2(0.5, 0.5), Vector2.RIGHT, Vector2.ZERO, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, bot_c, bot_c, bot_c)

	var canopy_mi: MeshInstance3D = MeshInstance3D.new()
	canopy_mi.name = "CanopyMesh"
	canopy_mi.mesh = st_canopy.commit()
	var cmat: ShaderMaterial = make_fading_roof_material() if fading_canopy else get_shared_arch_material()
	canopy_mi.material_override = cmat
	root.add_child(canopy_mi)
	return {"node": root, "roof_mesh": canopy_mi, "roof_mat": cmat}


static func spawn_cliff_rock_cluster(parent: Node3D, node_name: String, pos_3d: Vector3, scale_v: Vector3, seed_val: int) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	parent.add_child(root)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(4):
		var ox: float = rng.randf_range(-0.45, 0.45) * scale_v.x
		var oz: float = rng.randf_range(-0.38, 0.38) * scale_v.z
		var h: float = rng.randf_range(0.65, 1.25) * scale_v.y
		var r0: float = rng.randf_range(0.55, 0.95) * maxf(scale_v.x, scale_v.z)
		add_tapered_cylinder_to_st(
			st,
			Vector3(ox, -0.25, oz),
			Vector3(ox + rng.randf_range(-0.2, 0.2), h, oz + rng.randf_range(-0.15, 0.15)),
			r0,
			r0 * 0.42,
			6,
			COL_CLIFF_SLATE.darkened(0.12),
			COL_CLIFF_SLATE.lightened(0.10)
		)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = get_shared_arch_material()
	root.add_child(mi)
	return root


static func spawn_gnarled_cave_root(parent: Node3D, node_name: String, pos_3d: Vector3, seed_val: int) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	parent.add_child(root)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for strand: int in range(4):
		var a: float = float(strand) * 1.57 + rng.randf_range(-0.3, 0.3)
		var p0: Vector3 = Vector3(cos(a) * 1.35, 0.0, sin(a) * 1.20)
		var p1: Vector3 = Vector3(cos(a + 0.4) * 0.65, 1.85, sin(a + 0.4) * 0.65)
		var p2: Vector3 = Vector3(cos(a + 0.8) * 0.45, 4.40, sin(a + 0.8) * 0.45)
		add_tapered_cylinder_to_st(st, p0, p1, 0.36, 0.24, 7, COL_CAVE_ROOT.darkened(0.12), COL_CAVE_ROOT)
		add_tapered_cylinder_to_st(st, p1, p2, 0.24, 0.32, 7, COL_CAVE_ROOT, COL_CAVE_ROOT.lightened(0.08))

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = get_shared_arch_material()
	root.add_child(mi)
	return root


static func spawn_stone_staircase(parent: Node3D, node_name: String, pos_3d: Vector3, width: float, length: float, rise: float, rot_y: float = 0.0) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	root.rotation.y = rot_y
	parent.add_child(root)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps: int = 7
	for i: int in range(steps):
		var t: float = float(i) / float(steps)
		var sx: float = -length * 0.5 + (float(i) + 0.5) * (length / float(steps))
		var sy: float = (t + 0.08) * rise
		add_box_to_st(st, Vector3(sx, sy * 0.5, 0.0), Vector3(length / float(steps) + 0.06, maxf(0.18, sy), width), COL_STONE_BASE.lightened(0.04 * float(i % 2)))
	for sz: float in [-1.0, 1.0]:
		add_box_to_st(st, Vector3(0.0, rise * 0.5 + 0.22, sz * width * 0.48), Vector3(length, rise + 0.44, 0.22), COL_CLIFF_SLATE)

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = get_shared_arch_material()
	root.add_child(mi)
	return root


static func spawn_spirit_stele(parent: Node3D, node_name: String, pos_3d: Vector3) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = pos_3d
	parent.add_child(root)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Octagonal lotus stone pedestal
	add_tapered_cylinder_to_st(st, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.34, 0.0), 0.92, 0.76, 8, COL_STONE_BASE, COL_STONE_BASE.lightened(0.10))
	# Carved ancient stone tablet + glowing cyan jade rune core
	add_box_to_st(st, Vector3(0.0, 1.38, 0.0), Vector3(0.78, 2.10, 0.26), COL_CLIFF_SLATE.lightened(0.08))
	add_tapered_cylinder_to_st(st, Vector3(0.0, 2.38, 0.0), Vector3(0.0, 2.75, 0.0), 0.46, 0.12, 6, COL_CLIFF_SLATE, COL_JADE_STELE)
	add_box_to_st(st, Vector3(0.0, 1.42, 0.14), Vector3(0.32, 1.42, 0.05), COL_JADE_STELE)
	add_box_to_st(st, Vector3(0.0, 1.42, -0.14), Vector3(0.32, 1.42, 0.05), COL_JADE_STELE)

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = get_shared_arch_material()
	root.add_child(mi)
	return root


static func build_sword_slash_arc_mesh(radius_outer: float = 2.35, width_radial: float = 1.05, sweep_rad: float = 2.65) -> ArrayMesh:
	var key: String = "slash_%.2f_%.2f_%.2f" % [radius_outer, width_radial, sweep_rad]
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 28
	var r_inner: float = maxf(0.25, radius_outer - width_radial)
	for i: int in range(segs):
		var u0: float = float(i) / float(segs)
		var u1: float = float(i + 1) / float(segs)
		var a0: float = -sweep_rad * 0.5 + u0 * sweep_rad
		var a1: float = -sweep_rad * 0.5 + u1 * sweep_rad
		# Taper inner radius toward tail and tip so crescent ends are razor-pointed!
		var taper0: float = sin(u0 * PI)
		var taper1: float = sin(u1 * PI)
		var ri0: float = lerpf(radius_outer * 0.94, r_inner, taper0)
		var ri1: float = lerpf(radius_outer * 0.94, r_inner, taper1)

		var p0_in: Vector3 = Vector3(sin(a0) * ri0, 0.0, cos(a0) * ri0)
		var p0_out: Vector3 = Vector3(sin(a0) * radius_outer, 0.0, cos(a0) * radius_outer)
		var p1_in: Vector3 = Vector3(sin(a1) * ri1, 0.0, cos(a1) * ri1)
		var p1_out: Vector3 = Vector3(sin(a1) * radius_outer, 0.0, cos(a1) * radius_outer)

		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0_in)
		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p0_out)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1_out)

		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0_in)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1_out)
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p1_in)

	var mesh: ArrayMesh = st.commit()
	_mesh_cache[key] = mesh
	return mesh


static func make_slash_material(core_col: Color, edge_col: Color) -> ShaderMaterial:
	if _slash_shader == null:
		_slash_shader = load("res://src/presentation/shaders_3d/sword_slash_3d.gdshader") as Shader
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _slash_shader
	mat.set_shader_parameter("core_col", core_col)
	mat.set_shader_parameter("edge_col", edge_col)
	return mat
