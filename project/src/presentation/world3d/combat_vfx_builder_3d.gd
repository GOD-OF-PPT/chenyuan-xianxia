class_name CombatVfxBuilder3D
extends RefCounted
## Unit 10B (TA-04 / AB-09): 宋明水墨飞白三维刀光剑弧、菱刃御剑流光与同伴协战莲华/金芒法阵精工单元
## 彻底替代单层生硬圆环与方块飞剑：
## 1) 双曲率新月弧面水墨飞白剑气（配合 tex_atelier_3d 水墨飞白笔触贴图）
## 2) 真正六面菱形锋刃三维御剑飞剑 + 剑格流苏尾迹
## 3) 沈清禾【青囊莲华八瓣法阵】与裴照【裂地重剑十二芒金环】立体冲击波

static var _vfx_mesh_cache: Dictionary = {}
static var _slash_shader_ref: Shader = null


static func make_calligraphic_slash_material(core_c: Color, edge_c: Color, ink_c: Color = Color(0.08, 0.14, 0.18, 1.0)) -> ShaderMaterial:
	if _slash_shader_ref == null:
		_slash_shader_ref = load("res://src/presentation/shaders_3d/sword_slash_3d.gdshader") as Shader
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _slash_shader_ref
	mat.set_shader_parameter("core_col", core_c)
	mat.set_shader_parameter("edge_col", edge_c)
	mat.set_shader_parameter("ink_tail_col", ink_c)
	var btex: Texture2D = ProceduralTexAtelier3D.get_ink_slash_tex()
	if btex != null:
		mat.set_shader_parameter("use_slash_tex", true)
		mat.set_shader_parameter("slash_tex", btex)
	return mat


## 构建新月收尖双层三维剑气弧带（头尾渐窄如真实新月剑芒，带立体微拱与副波纹）
static func get_crescent_slash_mesh(radius: float, base_width: float, sweep_rad: float, with_echo_wave: bool = false) -> ArrayMesh:
	var ckey: String = "slash_%.2f_%.2f_%.2f_%d" % [radius, base_width, sweep_rad, 1 if with_echo_wave else 0]
	if _vfx_mesh_cache.has(ckey):
		return _vfx_mesh_cache[ckey] as ArrayMesh

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 28
	var start_a: float = -sweep_rad * 0.5

	for layer_i: int in range(2 if with_echo_wave else 1):
		var r_mul: float = 1.0 if layer_i == 0 else 0.74
		var w_mul: float = 1.0 if layer_i == 0 else 0.55
		var y_off: float = 0.0 if layer_i == 0 else 0.08
		for i: int in range(segs):
			var u0: float = float(i) / float(segs)
			var u1: float = float(i + 1) / float(segs)
			var a0: float = start_a + u0 * sweep_rad
			var a1: float = start_a + u1 * sweep_rad
			# 新月形头尾自然收尖宽度曲线：sin(u * PI)^0.65
			var crescent0: float = pow(maxf(0.02, sin(u0 * PI)), 0.62) * base_width * w_mul
			var crescent1: float = pow(maxf(0.02, sin(u1 * PI)), 0.62) * base_width * w_mul
			var r_out0: float = radius * r_mul
			var r_in0: float = maxf(0.25, r_out0 - crescent0)
			var r_in1: float = maxf(0.25, r_out0 - crescent1)

			var p_in0: Vector3 = Vector3(sin(a0) * r_in0, y_off - crescent0 * 0.06, cos(a0) * r_in0)
			var p_out0: Vector3 = Vector3(sin(a0) * r_out0, y_off + crescent0 * 0.05, cos(a0) * r_out0)
			var p_in1: Vector3 = Vector3(sin(a1) * r_in1, y_off - crescent1 * 0.06, cos(a1) * r_in1)
			var p_out1: Vector3 = Vector3(sin(a1) * r_out0, y_off + crescent1 * 0.05, cos(a1) * r_out0)

			ProceduralMeshLib3D.emit_oriented_tri(st, p_in0, p_out0, p_out1, Vector2(u0, 0.0), Vector2(u0, 1.0), Vector2(u1, 1.0), Vector3.UP, Vector3.UP, Vector3.UP, Color.WHITE, Color.WHITE, Color.WHITE)
			ProceduralMeshLib3D.emit_oriented_tri(st, p_in0, p_out1, p_in1, Vector2(u0, 0.0), Vector2(u1, 1.0), Vector2(u1, 0.0), Vector3.UP, Vector3.UP, Vector3.UP, Color.WHITE, Color.WHITE, Color.WHITE)

	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache[ckey] = mesh
	return mesh


## 构建破空御剑流光精模（菱形双刃剑锋 + 云翼剑格 + 剑尾流光长绫，朝向 -Z 以适配 look_at）
static func get_flying_sword_projectile_mesh() -> ArrayMesh:
	if _vfx_mesh_cache.has("flying_sword_proj"):
		return _vfx_mesh_cache["flying_sword_proj"] as ArrayMesh

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Godot look_at 默认使局部 -Z 指向目标，因此剑尖朝向 -Z (-0.82)，剑尾流光在 +Z (+0.65)
	var bst: SurfaceTool = SurfaceTool.new()
	bst.begin(Mesh.PRIMITIVE_TRIANGLES)
	ActorRegaliaBuilder3D._add_diamond_blade_to_st(bst, 0.02, 0.88, 0.042, 0.016, Color.WHITE, Color(0.85, 0.96, 0.95), 0.0)
	var arr: Array = bst.commit_to_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR] as PackedColorArray
	var flip_z: Basis = Basis(Vector3.UP, PI)
	for i: int in range(vs.size()):
		st.set_uv2(Vector2.ONE)
		st.set_color(cs[i])
		st.set_normal(flip_z * ns[i])
		st.set_uv(uvs[i])
		st.add_vertex(flip_z * vs[i])

	# 云头剑格与剑尾双股破空光带
	SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 0.0, 0.0), Vector3(0.20, 0.032, 0.042), Color(0.92, 0.82, 0.56))
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.0, 0.02), Vector3(0.0, 0.0, 0.68), 0.026, 0.003, 6, Color.WHITE, Color(0.65, 0.88, 0.86), false)

	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache["flying_sword_proj"] = mesh
	return mesh


## 构建同伴 Q/E 天降协战立体法阵网格（裴照：十二芒裂地剑气金轮 / 沈清禾：八瓣青囊回春玉莲）
static func get_assist_burst_ring_mesh(is_pei: bool) -> ArrayMesh:
	var ckey: String = "assist_ring_pei" if is_pei else "assist_ring_shen"
	if _vfx_mesh_cache.has(ckey):
		return _vfx_mesh_cache[ckey] as ArrayMesh

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var segs: int = 24
	for s: int in range(segs):
		var a0: float = float(s) / float(segs) * TAU
		var a1: float = float(s + 1) / float(segs) * TAU
		var p_in0: Vector3 = Vector3(cos(a0) * 1.28, 0.03, sin(a0) * 1.28)
		var p_in1: Vector3 = Vector3(cos(a1) * 1.28, 0.03, sin(a1) * 1.28)
		var p_out0: Vector3 = Vector3(cos(a0) * 1.62, 0.12, sin(a0) * 1.62)
		var p_out1: Vector3 = Vector3(cos(a1) * 1.62, 0.12, sin(a1) * 1.62)
		ProceduralMeshLib3D.emit_oriented_tri(st, p_in0, p_out0, p_out1, Vector2.ZERO, Vector2.UP, Vector2.ONE, Vector3.UP, Vector3.UP, Vector3.UP, Color.WHITE, Color.WHITE, Color.WHITE)
		ProceduralMeshLib3D.emit_oriented_tri(st, p_in0, p_out1, p_in1, Vector2.ZERO, Vector2.ONE, Vector2.RIGHT, Vector3.UP, Vector3.UP, Vector3.UP, Color.WHITE, Color.WHITE, Color.WHITE)

	var petal_cnt: int = 12 if is_pei else 8
	for pi: int in range(petal_cnt):
		var pa: float = float(pi) / float(petal_cnt) * TAU
		var dir_p: Vector3 = Vector3(cos(pa), 0.0, sin(pa))
		var side_p: Vector3 = Vector3(-sin(pa), 0.0, cos(pa)) * (0.16 if is_pei else 0.28)
		var base_l: Vector3 = dir_p * 1.48 - side_p + Vector3(0.0, 0.05, 0.0)
		var base_r: Vector3 = dir_p * 1.48 + side_p + Vector3(0.0, 0.05, 0.0)
		var tip_p: Vector3 = dir_p * (2.28 if is_pei else 2.05) + Vector3(0.0, 0.34 if is_pei else 0.26, 0.0)
		ProceduralMeshLib3D.emit_oriented_tri(st, base_l, tip_p, base_r, Vector2.ZERO, Vector2(0.5, 1.0), Vector2.RIGHT, Vector3.UP, Vector3.UP, Vector3.UP, Color.WHITE, Color.WHITE, Color.WHITE)

	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache[ckey] = mesh
	return mesh


## 构建演武木人桩受击飞溅立体木屑棱片（冷杉木心浅赭色调）
static func get_wood_chip_mesh() -> ArrayMesh:
	if _vfx_mesh_cache.has("wood_chip_splinter"):
		return _vfx_mesh_cache["wood_chip_splinter"] as ArrayMesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_light := Color(0.84, 0.67, 0.44, 1.0)
	var col_dark := Color(0.58, 0.42, 0.24, 1.0)
	var tip := Vector3(0.0, 0.015, 0.085)
	var tail := Vector3(0.0, -0.008, -0.055)
	var r0 := Vector3(-0.024, 0.010, 0.0)
	var r1 := Vector3(0.024, 0.008, 0.012)
	var top := Vector3(0.0, 0.022, 0.010)
	ProceduralMeshLib3D.emit_oriented_tri(st, tip, r1, top, Vector2.ZERO, Vector2.RIGHT, Vector2.UP, Vector3(0.4, 0.8, 0.4).normalized(), Vector3(0.4, 0.8, 0.4).normalized(), Vector3(0.4, 0.8, 0.4).normalized(), col_light, col_light, col_light)
	ProceduralMeshLib3D.emit_oriented_tri(st, tip, top, r0, Vector2.ZERO, Vector2.UP, Vector2.RIGHT, Vector3(-0.4, 0.8, 0.4).normalized(), Vector3(-0.4, 0.8, 0.4).normalized(), Vector3(-0.4, 0.8, 0.4).normalized(), col_light, col_light, col_dark)
	ProceduralMeshLib3D.emit_oriented_tri(st, tail, top, r1, Vector2.ZERO, Vector2.UP, Vector2.RIGHT, Vector3(0.4, 0.7, -0.4).normalized(), Vector3(0.4, 0.7, -0.4).normalized(), Vector3(0.4, 0.7, -0.4).normalized(), col_dark, col_light, col_dark)
	ProceduralMeshLib3D.emit_oriented_tri(st, tail, r0, top, Vector2.ZERO, Vector2.RIGHT, Vector2.UP, Vector3(-0.4, 0.7, -0.4).normalized(), Vector3(-0.4, 0.7, -0.4).normalized(), Vector3(-0.4, 0.7, -0.4).normalized(), col_dark, col_dark, col_light)
	ProceduralMeshLib3D.emit_oriented_tri(st, tip, tail, r1, Vector2.ZERO, Vector2.UP, Vector2.RIGHT, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, col_dark, col_dark, col_dark)
	ProceduralMeshLib3D.emit_oriented_tri(st, tip, r0, tail, Vector2.ZERO, Vector2.RIGHT, Vector2.UP, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, col_dark, col_dark, col_dark)
	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache["wood_chip_splinter"] = mesh
	return mesh


## 构建干脆碰撞金橙火花菱刺网格
static func get_spark_streak_mesh() -> ArrayMesh:
	if _vfx_mesh_cache.has("wood_spark_streak"):
		return _vfx_mesh_cache["wood_spark_streak"] as ArrayMesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_core := Color(1.0, 0.96, 0.78, 1.0)
	var col_edge := Color(0.98, 0.62, 0.24, 1.0)
	var p_f := Vector3(0.0, 0.0, 0.14)
	var p_b := Vector3(0.0, 0.0, -0.06)
	var p_l := Vector3(-0.018, 0.0, 0.0)
	var p_r := Vector3(0.018, 0.0, 0.0)
	var p_u := Vector3(0.0, 0.018, 0.0)
	var p_d := Vector3(0.0, -0.018, 0.0)
	for tri_v: Array in [
		[p_f, p_r, p_u], [p_f, p_u, p_l], [p_f, p_l, p_d], [p_f, p_d, p_r],
		[p_b, p_u, p_r], [p_b, p_l, p_u], [p_b, p_d, p_l], [p_b, p_r, p_d],
	]:
		var a: Vector3 = tri_v[0] as Vector3
		var b: Vector3 = tri_v[1] as Vector3
		var c: Vector3 = tri_v[2] as Vector3
		var n: Vector3 = (b - a).cross(c - a).normalized()
		if n.length_squared() < 0.001:
			n = Vector3.UP
		ProceduralMeshLib3D.emit_oriented_tri(st, a, b, c, Vector2.ZERO, Vector2.UP, Vector2.ONE, n, n, n, col_edge, col_core, col_core)
	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache["wood_spark_streak"] = mesh
	return mesh
