class_name CombatVfxBuilder3D
extends RefCounted
## Unit 10B (TA-04 / TA-11 / AB-16): 宋明水墨矿物三维战斗特效、地面贴花与对象池残影精工工厂
## 1) 双曲率新月弧面水墨飞白剑气（配合 sword_slash_3d.gdshader）
## 2) 宋明矿物着色器（vfx_mineral_3d.gdshader）与地面贴花（vfx_ground_decal_3d.gdshader）材质工厂
## 3) 五行立体法术网格：火莲浪涌、水龙怒涛、金系五剑扇阵、土系裂岩柱群、木系青囊莲绽、水墨受击爆裂、银针与瘴球
## 4) 预构轻量化水墨瞬身剪影网格（支持 0 实例化的对象池残影，5x 生成 < 1ms）

static var _vfx_mesh_cache: Dictionary = {}
static var _slash_shader_ref: Shader = null
static var _ground_decal_shader_ref: Shader = null
static var _mineral_shader_ref: Shader = null
static var _afterimage_shader_ref: Shader = null
static var _vfx_tex_cache: Dictionary = {}


static func get_vfx_texture(rel_path: String) -> Texture2D:
	if _vfx_tex_cache.has(rel_path):
		return _vfx_tex_cache[rel_path] as Texture2D
	var full_p: String = rel_path if rel_path.begins_with("res://") else ("res://assets/vfx/" + rel_path)
	if ResourceLoader.exists(full_p):
		var t: Texture2D = load(full_p) as Texture2D
		if t != null:
			_vfx_tex_cache[rel_path] = t
			return t
	return null


## 宋明矿物颜料五行调色板（饱和度严格 <= 0.68，杜绝霓虹荧光与纯白过曝）
static func get_element_mineral_palette(elem: String) -> Dictionary:
	match elem:
		"fire", "fire_blade":
			return {
				"core": Color(0.90, 0.80, 0.58, 1.0),
				"edge": Color(0.78, 0.42, 0.28, 1.0),
				"ink": Color(0.20, 0.09, 0.07, 1.0),
				"light_rgb": Vector3(0.16, 0.09, 0.05),
			}
		"wood", "wood_gale":
			return {
				"core": Color(0.78, 0.88, 0.78, 1.0),
				"edge": Color(0.28, 0.60, 0.44, 1.0),
				"ink": Color(0.08, 0.18, 0.14, 1.0),
				"light_rgb": Vector3(0.07, 0.15, 0.10),
			}
		"water", "water_frost":
			return {
				"core": Color(0.78, 0.86, 0.90, 1.0),
				"edge": Color(0.28, 0.54, 0.72, 1.0),
				"ink": Color(0.08, 0.14, 0.21, 1.0),
				"light_rgb": Vector3(0.07, 0.12, 0.17),
			}
		"earth", "earth_heavy":
			return {
				"core": Color(0.86, 0.79, 0.62, 1.0),
				"edge": Color(0.68, 0.52, 0.30, 1.0),
				"ink": Color(0.18, 0.14, 0.09, 1.0),
				"light_rgb": Vector3(0.14, 0.11, 0.06),
			}
		"gold_assist", "metal_gold":
			return {
				"core": Color(0.88, 0.82, 0.62, 1.0),
				"edge": Color(0.74, 0.56, 0.28, 1.0),
				"ink": Color(0.18, 0.13, 0.08, 1.0),
				"light_rgb": Vector3(0.16, 0.13, 0.07),
			}
		"miasma", "feral_claw":
			return {
				"core": Color(0.74, 0.58, 0.76, 1.0),
				"edge": Color(0.48, 0.30, 0.54, 1.0),
				"ink": Color(0.14, 0.09, 0.18, 1.0),
				"light_rgb": Vector3(0.11, 0.06, 0.14),
			}
		_:
			return {
				"core": Color(0.84, 0.88, 0.86, 1.0),
				"edge": Color(0.32, 0.62, 0.60, 1.0),
				"ink": Color(0.08, 0.14, 0.17, 1.0),
				"light_rgb": Vector3(0.10, 0.15, 0.15),
			}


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


static func make_ground_decal_material() -> ShaderMaterial:
	if _ground_decal_shader_ref == null:
		_ground_decal_shader_ref = load("res://src/presentation/shaders_3d/vfx_ground_decal_3d.gdshader") as Shader
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _ground_decal_shader_ref
	mat.render_priority = -2
	return mat


static func make_mineral_vfx_material(
	elem: String = "metal",
	tex: Texture2D = null,
	feibai: float = 0.54,
	ink_rim: float = 0.52,
	is_ribbon: bool = false
) -> ShaderMaterial:
	if _mineral_shader_ref == null:
		_mineral_shader_ref = load("res://src/presentation/shaders_3d/vfx_mineral_3d.gdshader") as Shader
	var pal: Dictionary = get_element_mineral_palette(elem)
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _mineral_shader_ref
	mat.set_shader_parameter("core_col", pal["core"] as Color)
	mat.set_shader_parameter("mineral_col", pal["edge"] as Color)
	mat.set_shader_parameter("ink_col", pal["ink"] as Color)
	mat.set_shader_parameter("feibai_strength", feibai)
	mat.set_shader_parameter("ink_rim_strength", ink_rim)
	mat.set_shader_parameter("is_ribbon", is_ribbon)
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("opacity", 0.92)
	mat.set_shader_parameter("hdr_cap", 1.10)
	if tex != null:
		mat.set_shader_parameter("use_tex", true)
		mat.set_shader_parameter("fx_tex", tex)
	else:
		mat.set_shader_parameter("use_tex", false)
	return mat


## AB-20 宋明工笔手绘 3D 特效卡材质（保留原画矿彩笔触 + 受控核心辉光 + 墨晕消散，0% 霓虹）
static func make_painted_card_material(
	elem: String,
	tex_rel_path: String,
	luminous_core: float = 0.24,
	opacity: float = 0.94
) -> ShaderMaterial:
	var tex: Texture2D = get_vfx_texture(tex_rel_path)
	var mat: ShaderMaterial = make_mineral_vfx_material(elem, tex, 0.35, 0.28, false)
	mat.set_shader_parameter("vfx_mode", 1 if tex != null else 0)
	mat.set_shader_parameter("luminous_core", luminous_core)
	mat.set_shader_parameter("opacity", opacity)
	mat.set_shader_parameter("hdr_cap", 1.14)
	mat.render_priority = 2
	return mat


## AB-20 三维菲涅尔护盾灵罩材质（中心清透不遮角色，轮廓亮矿彩流转）
static func make_shield_dome_material(
	elem: String = "wood",
	tex_rel_path: String = "vfx_lotus_aegis_dome.png",
	opacity: float = 0.82
) -> ShaderMaterial:
	var tex: Texture2D = get_vfx_texture(tex_rel_path) if tex_rel_path != "" else null
	var mat: ShaderMaterial = make_mineral_vfx_material(elem, tex, 0.22, 0.42, false)
	mat.set_shader_parameter("vfx_mode", 2)
	mat.set_shader_parameter("opacity", opacity)
	mat.set_shader_parameter("hdr_cap", 1.14)
	mat.render_priority = 2
	return mat


static func make_ink_afterimage_material(rim_c: Color = Color(0.40, 0.70, 0.66, 1.0), ink_c: Color = Color(0.08, 0.16, 0.19, 1.0)) -> ShaderMaterial:
	if _afterimage_shader_ref == null:
		_afterimage_shader_ref = load("res://src/presentation/shaders_3d/vfx_ink_afterimage_3d.gdshader") as Shader
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _afterimage_shader_ref
	mat.render_priority = 1
	mat.set_shader_parameter("rim_col", rim_c)
	mat.set_shader_parameter("ink_col", ink_c)
	mat.set_shader_parameter("fade_progress", 0.0)
	mat.set_shader_parameter("base_alpha", 0.78)
	return mat


## 单位 XZ 平面贴花网格（[-1, 1] x [-1, 1], y=0, UV [0,1]x[0,1]，+Z 对应 UV.y = 1）
static func get_ground_decal_quad_mesh() -> ArrayMesh:
	if _vfx_mesh_cache.has("ground_decal_quad"):
		return _vfx_mesh_cache["ground_decal_quad"] as ArrayMesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p0 := Vector3(-1.0, 0.0, -1.0)
	var p1 := Vector3(1.0, 0.0, -1.0)
	var p2 := Vector3(1.0, 0.0, 1.0)
	var p3 := Vector3(-1.0, 0.0, 1.0)
	ProceduralMeshLib3D.emit_oriented_tri(st, p0, p1, p2, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector3.UP, Vector3.UP, Vector3.UP, Color.WHITE, Color.WHITE, Color.WHITE)
	ProceduralMeshLib3D.emit_oriented_tri(st, p0, p2, p3, Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0), Vector3.UP, Vector3.UP, Vector3.UP, Color.WHITE, Color.WHITE, Color.WHITE)
	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache["ground_decal_quad"] = mesh
	return mesh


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
	var bst: SurfaceTool = SurfaceTool.new()
	bst.begin(Mesh.PRIMITIVE_TRIANGLES)
	ActorRegaliaBuilder3D._add_diamond_blade_to_st(bst, 0.02, 0.96, 0.052, 0.018, Color.WHITE, Color(0.86, 0.94, 0.92), 0.0)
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

	# 云头剑格与剑尾双股水墨长绫尾迹
	SongArchBuilder3D.add_upright_box(st, Vector3(0.0, 0.0, 0.0), Vector3(0.24, 0.036, 0.048), Color(0.92, 0.84, 0.62))
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.0, 0.02), Vector3(0.0, 0.0, 0.92), 0.036, 0.004, 6, Color.WHITE, Color(0.60, 0.78, 0.76), false)
	# 双侧破空水墨流光翼带
	for side_s: float in [-1.0, 1.0]:
		var b0 := Vector3(side_s * 0.04, 0.0, -0.45)
		var b1 := Vector3(side_s * 0.18, 0.02, 0.45)
		var b2 := Vector3(side_s * 0.02, 0.0, 0.88)
		ProceduralMeshLib3D.emit_oriented_tri(st, b0, b1, b2, Vector2(0.8, 0.9), Vector2(0.3, 0.5), Vector2(0.0, 0.1), Vector3.UP, Vector3.UP, Vector3.UP, Color.WHITE, Color(0.85, 0.92, 0.90), Color(0.45, 0.58, 0.60))

	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache["flying_sword_proj"] = mesh
	return mesh


## 沈清禾银针灵脉飞行体（纤细针锋 + 青玉长绫，朝向 -Z）
static func get_silver_needle_mesh() -> ArrayMesh:
	if _vfx_mesh_cache.has("silver_needle_proj"):
		return _vfx_mesh_cache["silver_needle_proj"] as ArrayMesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.0, -0.62), Vector3(0.0, 0.0, 0.58), 0.004, 0.022, 6, Color.WHITE, Color(0.72, 0.90, 0.82), false)
	for side_s: float in [-1.0, 1.0]:
		var p0 := Vector3(0.0, 0.0, -0.42)
		var p1 := Vector3(side_s * 0.12, 0.015, 0.35)
		var p2 := Vector3(0.0, 0.0, 0.78)
		ProceduralMeshLib3D.emit_oriented_tri(st, p0, p1, p2, Vector2(0.9, 0.9), Vector2(0.4, 0.6), Vector2(0.0, 0.1), Vector3.UP, Vector3.UP, Vector3.UP, Color.WHITE, Color(0.78, 0.92, 0.84), Color(0.35, 0.55, 0.48))
	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache["silver_needle_proj"] = mesh
	return mesh


## 妖瘴墨球弹体（多面体墨核 + 螺旋瘴气尾羽，朝向 -Z）
static func get_miasma_bolt_mesh() -> ArrayMesh:
	if _vfx_mesh_cache.has("miasma_bolt_proj"):
		return _vfx_mesh_cache["miasma_bolt_proj"] as ArrayMesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.0, -0.28), Vector3(0.0, 0.0, 0.14), 0.05, 0.17, 7, Color(0.92, 0.82, 0.96), Color(0.55, 0.38, 0.62), true)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.0, 0.10), Vector3(0.0, 0.0, 0.86), 0.15, 0.015, 7, Color(0.62, 0.44, 0.68), Color(0.24, 0.16, 0.30), false)
	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache["miasma_bolt_proj"] = mesh
	return mesh


## 轻量化宋明武侠水墨瞬身残影剪影网格（~160 三角形，零运行时 GLB 实例化，供 _afterimage_pool 复用）
static func get_ink_afterimage_silhouette_mesh(sprite_id: String = "gu_changqing") -> ArrayMesh:
	var variant_key: String = "pei" if sprite_id == "pei_zhao" else ("shen" if sprite_id == "shen_qinghe" else "gu")
	var ckey: String = "ink_afterimage_" + variant_key
	if _vfx_mesh_cache.has(ckey):
		return _vfx_mesh_cache[ckey] as ArrayMesh

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shoulder_w: float = 0.28 if variant_key == "pei" else (0.21 if variant_key == "shen" else 0.24)
	var skirt_r: float = 0.34 if variant_key == "shen" else 0.30
	var lean_z: float = 0.24 # 向前突刺倾角

	# 1. 下摆飘逸深衣裙裾（倾斜微张锥体）
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(
		st,
		Vector3(0.0, 0.05, -0.18),
		Vector3(0.0, 0.88, lean_z * 0.45),
		skirt_r,
		0.15,
		10,
		Color(0.55, 0.68, 0.68),
		Color(0.88, 0.94, 0.94),
		false
	)
	# 2. 躯干上身前倾剪影
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(
		st,
		Vector3(0.0, 0.84, lean_z * 0.42),
		Vector3(0.0, 1.44, lean_z),
		0.15,
		shoulder_w * 0.78,
		10,
		Color(0.82, 0.92, 0.92),
		Color.WHITE,
		true
	)
	# 3. 头部与发髻剪影
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(
		st,
		Vector3(0.0, 1.45, lean_z + 0.02),
		Vector3(0.0, 1.72, lean_z + 0.04),
		0.095,
		0.085,
		8,
		Color.WHITE,
		Color.WHITE,
		true
	)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(
		st,
		Vector3(0.0, 1.66, lean_z - 0.06),
		Vector3(0.0, 1.54, lean_z - 0.36),
		0.052,
		0.012,
		6,
		Color(0.85, 0.94, 0.94),
		Color(0.45, 0.64, 0.64),
		false
	)
	# 4. 广袖/披风后拖风势翼片（左右各一片流墨残影带）
	for sx: float in [-1.0, 1.0]:
		var sh := Vector3(sx * shoulder_w, 1.36, lean_z * 0.85)
		var elbow := Vector3(sx * (shoulder_w + 0.22), 1.08, lean_z * 0.15 - 0.25)
		var tail_top := Vector3(sx * (shoulder_w + 0.10), 1.18, -0.78)
		var tail_bot := Vector3(sx * (shoulder_w + 0.28), 0.56, -0.68)
		var n_out := Vector3(sx * 0.85, 0.35, 0.25).normalized()
		ProceduralMeshLib3D.emit_oriented_tri(st, sh, elbow, tail_top, Vector2(0.9, 0.9), Vector2(0.5, 0.6), Vector2(0.0, 0.8), n_out, n_out, n_out, Color.WHITE, Color(0.85, 0.92, 0.92), Color(0.45, 0.60, 0.62))
		ProceduralMeshLib3D.emit_oriented_tri(st, elbow, tail_bot, tail_top, Vector2(0.5, 0.6), Vector2(0.0, 0.2), Vector2(0.0, 0.8), n_out, n_out, n_out, Color(0.85, 0.92, 0.92), Color(0.40, 0.54, 0.56), Color(0.45, 0.60, 0.62))
	# 5. 右手执剑/巨剑拖尾残影线（沈清禾改用双飘带）
	if variant_key != "shen":
		var b_w: float = 0.075 if variant_key == "pei" else 0.042
		var b_len: float = 1.25 if variant_key == "pei" else 1.02
		var h0 := Vector3(shoulder_w + 0.16, 1.06, lean_z + 0.12)
		var tip := h0 + Vector3(0.18, 0.14, -b_len)
		var side := Vector3(0.0, b_w, 0.0)
		ProceduralMeshLib3D.emit_oriented_tri(st, h0 - side, h0 + side, tip, Vector2(0.9, 0.2), Vector2(0.9, 0.9), Vector2(0.0, 1.0), Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, Color.WHITE, Color.WHITE, Color(0.65, 0.82, 0.82))

	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache[ckey] = mesh
	return mesh


## 火系法术立体波峰：【火莲浪涌】（双层十二瓣烈焰莲冠 + 前推朱砂焰弧，朝向 +Z，高度与幅宽足以包绕首领巨兽）
static func get_fire_lotus_wave_mesh() -> ArrayMesh:
	if _vfx_mesh_cache.has("fire_lotus_wave_3d"):
		return _vfx_mesh_cache["fire_lotus_wave_3d"] as ArrayMesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tier_i: int in range(2):
		var petals: int = 7 if tier_i == 0 else 5
		var r_mul: float = 1.0 if tier_i == 0 else 0.72
		var h_mul: float = 1.0 if tier_i == 0 else 1.28
		var y_base: float = 0.08 if tier_i == 0 else 0.34
		for pi: int in range(petals):
			var u_f: float = (float(pi) / float(petals - 1)) - 0.5
			var ang: float = u_f * (2.25 if tier_i == 0 else 1.65)
			var reach: float = (2.15 - absf(u_f) * 0.55) * r_mul
			var h_peak: float = (1.58 - absf(u_f) * 0.45) * h_mul
			var dir_v := Vector3(sin(ang), 0.0, cos(ang))
			var side_v := Vector3(cos(ang), 0.0, -sin(ang)) * (0.42 if tier_i == 0 else 0.34)
			var p_base_l := dir_v * 0.32 - side_v + Vector3(0.0, y_base, 0.0)
			var p_base_r := dir_v * 0.32 + side_v + Vector3(0.0, y_base, 0.0)
			var p_mid_l := dir_v * (reach * 0.62) - side_v * 1.22 + Vector3(0.0, y_base + h_peak * 0.62, 0.0)
			var p_mid_r := dir_v * (reach * 0.62) + side_v * 1.22 + Vector3(0.0, y_base + h_peak * 0.62, 0.0)
			var p_tip := dir_v * reach + Vector3(0.0, y_base + h_peak, 0.0)
			var n_up := Vector3(dir_v.x * 0.25, 0.92, dir_v.z * 0.25).normalized()
			ProceduralMeshLib3D.emit_oriented_tri(st, p_base_l, p_mid_l, p_mid_r, Vector2(0.2, 0.15), Vector2(0.6, 0.65), Vector2(0.6, 0.65), n_up, n_up, n_up, Color(0.68, 0.42, 0.34), Color(0.96, 0.80, 0.60), Color(0.96, 0.80, 0.60))
			ProceduralMeshLib3D.emit_oriented_tri(st, p_base_l, p_mid_r, p_base_r, Vector2(0.2, 0.15), Vector2(0.6, 0.65), Vector2(0.2, 0.15), n_up, n_up, n_up, Color(0.68, 0.42, 0.34), Color(0.96, 0.80, 0.60), Color(0.68, 0.42, 0.34))
			ProceduralMeshLib3D.emit_oriented_tri(st, p_mid_l, p_tip, p_mid_r, Vector2(0.6, 0.65), Vector2(1.0, 0.98), Vector2(0.6, 0.65), n_up, n_up, n_up, Color(0.96, 0.80, 0.60), Color.WHITE, Color(0.96, 0.80, 0.60))
	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache["fire_lotus_wave_3d"] = mesh
	return mesh


## 水系法术立体波涛：【水龙怒涛】（三道卷曲起伏石青水墨浪带 + 龙首浪冠，朝向 +Z）
static func get_water_dragon_wave_mesh() -> ArrayMesh:
	if _vfx_mesh_cache.has("water_dragon_wave_3d"):
		return _vfx_mesh_cache["water_dragon_wave_3d"] as ArrayMesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 18
	for layer_i: int in range(3):
		var lat_off: float = -0.62 if layer_i == 0 else (0.0 if layer_i == 1 else 0.62)
		var phase_off: float = float(layer_i) * 1.25
		var h_gain: float = 1.15 if layer_i == 1 else 0.88
		for i: int in range(segs):
			var u0: float = float(i) / float(segs)
			var u1: float = float(i + 1) / float(segs)
			var z0: float = lerpf(-0.95, 1.95, u0)
			var z1: float = lerpf(-0.95, 1.95, u1)
			var x0: float = lat_off * (1.0 - u0 * 0.35) + sin(u0 * TAU * 1.3 + phase_off) * 0.30
			var x1: float = lat_off * (1.0 - u1 * 0.35) + sin(u1 * TAU * 1.3 + phase_off) * 0.30
			var h0: float = (0.45 + 1.02 * sin(u0 * PI)) * (0.84 + 0.16 * sin(u0 * TAU * 2.0)) * h_gain
			var h1: float = (0.45 + 1.02 * sin(u1 * PI)) * (0.84 + 0.16 * sin(u1 * TAU * 2.0)) * h_gain
			var w0: float = 0.36 * sin(maxf(0.06, u0 * PI))
			var w1: float = 0.36 * sin(maxf(0.06, u1 * PI))
			var p_b0 := Vector3(x0 - w0, 0.08, z0)
			var p_t0 := Vector3(x0 + w0 * 0.45, 0.08 + h0, z0 + 0.14)
			var p_b1 := Vector3(x1 - w1, 0.08, z1)
			var p_t1 := Vector3(x1 + w1 * 0.45, 0.08 + h1, z1 + 0.14)
			var c_bot := Color(0.56, 0.72, 0.84)
			var c_top := Color(0.95, 0.98, 1.0)
			ProceduralMeshLib3D.emit_oriented_tri(st, p_b0, p_t0, p_t1, Vector2(u0, 0.0), Vector2(u0, 1.0), Vector2(u1, 1.0), Vector3.UP, Vector3.UP, Vector3.UP, c_bot, c_top, c_top)
			ProceduralMeshLib3D.emit_oriented_tri(st, p_b0, p_t1, p_b1, Vector2(u0, 0.0), Vector2(u1, 1.0), Vector2(u1, 0.0), Vector3.UP, Vector3.UP, Vector3.UP, c_bot, c_top, c_bot)
	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache["water_dragon_wave_3d"] = mesh
	return mesh


## 土系法术立体岩柱：【裂地岩峰】（6 根环绕目标破土而出的宋明斧劈皴石柱群，外扩半径避免埋入首领体内）
static func get_earth_crag_pillar_mesh() -> ArrayMesh:
	if _vfx_mesh_cache.has("earth_crag_pillars_3d"):
		return _vfx_mesh_cache["earth_crag_pillars_3d"] as ArrayMesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var specs: Array[Array] = [
		[Vector3(-0.78, 0.0, 0.56), Vector3(-1.26, 1.82, 0.94), 0.36, 0.04],
		[Vector3(0.82, 0.0, 0.52), Vector3(1.30, 1.88, 0.88), 0.36, 0.04],
		[Vector3(0.0, 0.0, 0.92), Vector3(0.06, 1.56, 1.44), 0.34, 0.04],
		[Vector3(-0.92, 0.0, -0.34), Vector3(-1.38, 1.62, -0.58), 0.32, 0.04],
		[Vector3(0.90, 0.0, -0.36), Vector3(1.36, 1.58, -0.60), 0.32, 0.04],
		[Vector3(0.0, 0.0, -0.84), Vector3(-0.08, 1.95, -1.24), 0.38, 0.05],
	]
	for sp: Array in specs:
		ProceduralMeshLib3D.add_tapered_cylinder_to_st(
			st,
			sp[0] as Vector3,
			sp[1] as Vector3,
			float(sp[2]),
			float(sp[3]),
			5,
			Color(0.56, 0.48, 0.38),
			Color(0.94, 0.88, 0.76),
			true
		)
	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache["earth_crag_pillars_3d"] = mesh
	return mesh


## 金系法术立体剑扇阵：【万剑扇阵】（五柄凌空列阵菱刃灵剑扇形光环，朝向 +Z）
static func get_sword_fan_array_mesh() -> ArrayMesh:
	if _vfx_mesh_cache.has("sword_fan_array_3d"):
		return _vfx_mesh_cache["sword_fan_array_3d"] as ArrayMesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for si: int in range(5):
		var u_f: float = float(si) - 2.0 # -2..+2
		var ang: float = u_f * 0.26
		var off := Vector3(u_f * 0.56, 0.46 - absf(u_f) * 0.12, -absf(u_f) * 0.22)
		var dir_v := Vector3(sin(ang), 0.0, cos(ang))
		var side_v := Vector3(cos(ang), 0.0, -sin(ang)) * 0.088
		var hilt := off - dir_v * 0.52
		var mid := off + dir_v * 0.35
		var tip := off + dir_v * 1.58
		var ridge := Vector3(0.0, 0.06, 0.0)
		ProceduralMeshLib3D.emit_oriented_tri(st, hilt - side_v, mid + ridge, tip, Vector2(0.1, 0.2), Vector2(0.5, 0.85), Vector2(1.0, 1.0), Vector3.UP, Vector3.UP, Vector3.UP, Color(0.70, 0.80, 0.80), Color.WHITE, Color.WHITE)
		ProceduralMeshLib3D.emit_oriented_tri(st, hilt + side_v, tip, mid + ridge, Vector2(0.1, 0.2), Vector2(1.0, 1.0), Vector2(0.5, 0.85), Vector3.UP, Vector3.UP, Vector3.UP, Color(0.70, 0.80, 0.80), Color.WHITE, Color.WHITE)
		ProceduralMeshLib3D.emit_oriented_tri(st, hilt - side_v * 2.5, hilt + side_v * 2.5, mid, Vector2(0.0, 0.3), Vector2(0.0, 0.7), Vector2(0.45, 0.5), Vector3.UP, Vector3.UP, Vector3.UP, Color(0.88, 0.78, 0.56), Color(0.88, 0.78, 0.56), Color.WHITE)
	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache["sword_fan_array_3d"] = mesh
	return mesh


## 木系法术立体莲绽：【青囊莲华/风刃莲环】（八瓣外展上扬玉莲立体花冠 + 凌空青莲花瓣）
static func get_wood_lotus_bloom_mesh() -> ArrayMesh:
	if _vfx_mesh_cache.has("wood_lotus_bloom_3d"):
		return _vfx_mesh_cache["wood_lotus_bloom_3d"] as ArrayMesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var petals: int = 8
	for pi: int in range(petals):
		var pa: float = float(pi) / float(petals) * TAU
		var d_v := Vector3(cos(pa), 0.0, sin(pa))
		var s_v := Vector3(-sin(pa), 0.0, cos(pa)) * 0.44
		var p0 := d_v * 0.72 + Vector3(0.0, 0.06, 0.0)
		var p_l := d_v * 1.48 - s_v + Vector3(0.0, 0.58, 0.0)
		var p_r := d_v * 1.48 + s_v + Vector3(0.0, 0.58, 0.0)
		var p_tip := d_v * 1.98 + Vector3(0.0, 1.28, 0.0)
		var n_up := (Vector3.UP * 0.7 + d_v * 0.3).normalized()
		ProceduralMeshLib3D.emit_oriented_tri(st, p0, p_l, p_tip, Vector2(0.2, 0.1), Vector2(0.5, 0.6), Vector2(0.95, 1.0), n_up, n_up, n_up, Color(0.56, 0.76, 0.66), Color(0.86, 0.94, 0.88), Color.WHITE)
		ProceduralMeshLib3D.emit_oriented_tri(st, p0, p_tip, p_r, Vector2(0.2, 0.1), Vector2(0.95, 1.0), Vector2(0.5, 0.6), n_up, n_up, n_up, Color(0.56, 0.76, 0.66), Color.WHITE, Color(0.86, 0.94, 0.88))
	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache["wood_lotus_bloom_3d"] = mesh
	return mesh


## 三维水墨受击放射裂芒（替代 2D 平面受击爆裂）
static func get_ink_impact_burst_mesh() -> ArrayMesh:
	if _vfx_mesh_cache.has("ink_impact_burst_3d"):
		return _vfx_mesh_cache["ink_impact_burst_3d"] as ArrayMesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rays: int = 10
	for ri: int in range(rays):
		var a: float = float(ri) / float(rays) * TAU
		var elev: float = 0.28 * sin(float(ri) * 2.1)
		var dir_v := Vector3(cos(a), elev, sin(a)).normalized()
		var side_v := Vector3(-sin(a), 0.22, cos(a)).normalized() * 0.14
		var len_r: float = 1.22 if (ri % 2 == 0) else 0.84
		var p_c := Vector3.ZERO
		var p_l := dir_v * (len_r * 0.35) - side_v
		var p_r := dir_v * (len_r * 0.35) + side_v
		var p_t := dir_v * len_r
		ProceduralMeshLib3D.emit_oriented_tri(st, p_c, p_l, p_t, Vector2(0.0, 0.9), Vector2(0.4, 0.6), Vector2(1.0, 0.2), Vector3.UP, Vector3.UP, Vector3.UP, Color.WHITE, Color(0.88, 0.92, 0.90), Color(0.45, 0.52, 0.54))
		ProceduralMeshLib3D.emit_oriented_tri(st, p_c, p_t, p_r, Vector2(0.0, 0.9), Vector2(1.0, 0.2), Vector2(0.4, 0.6), Vector3.UP, Vector3.UP, Vector3.UP, Color.WHITE, Color(0.45, 0.52, 0.54), Color(0.88, 0.92, 0.90))
	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache["ink_impact_burst_3d"] = mesh
	return mesh


## 三维斜坡墨环冲击波（低伏地面展开的立体墨晕冲击环，替代 2D _shockwave_pool）
static func get_element_ring_mesh() -> ArrayMesh:
	if _vfx_mesh_cache.has("element_shock_ring_3d"):
		return _vfx_mesh_cache["element_shock_ring_3d"] as ArrayMesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 28
	for s: int in range(segs):
		var u0: float = float(s) / float(segs)
		var u1: float = float(s + 1) / float(segs)
		var a0: float = u0 * TAU
		var a1: float = u1 * TAU
		var p_in0 := Vector3(cos(a0) * 0.68, 0.04, sin(a0) * 0.68)
		var p_in1 := Vector3(cos(a1) * 0.68, 0.04, sin(a1) * 0.68)
		var p_out0 := Vector3(cos(a0) * 1.0, 0.16, sin(a0) * 1.0)
		var p_out1 := Vector3(cos(a1) * 1.0, 0.16, sin(a1) * 1.0)
		ProceduralMeshLib3D.emit_oriented_tri(st, p_in0, p_out0, p_out1, Vector2(u0, 0.1), Vector2(u0, 0.95), Vector2(u1, 0.95), Vector3.UP, Vector3.UP, Vector3.UP, Color(0.65, 0.72, 0.72), Color.WHITE, Color.WHITE)
		ProceduralMeshLib3D.emit_oriented_tri(st, p_in0, p_out1, p_in1, Vector2(u0, 0.1), Vector2(u1, 0.95), Vector2(u1, 0.1), Vector3.UP, Vector3.UP, Vector3.UP, Color(0.65, 0.72, 0.72), Color.WHITE, Color(0.65, 0.72, 0.72))
	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache["element_shock_ring_3d"] = mesh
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
		var u0: float = float(s) / float(segs)
		var u1: float = float(s + 1) / float(segs)
		var a0: float = u0 * TAU
		var a1: float = u1 * TAU
		var p_in0: Vector3 = Vector3(cos(a0) * 1.24, 0.04, sin(a0) * 1.24)
		var p_in1: Vector3 = Vector3(cos(a1) * 1.24, 0.04, sin(a1) * 1.24)
		var p_out0: Vector3 = Vector3(cos(a0) * 1.62, 0.14, sin(a0) * 1.62)
		var p_out1: Vector3 = Vector3(cos(a1) * 1.62, 0.14, sin(a1) * 1.62)
		ProceduralMeshLib3D.emit_oriented_tri(st, p_in0, p_out0, p_out1, Vector2(u0, 0.1), Vector2(u0, 0.9), Vector2(u1, 0.9), Vector3.UP, Vector3.UP, Vector3.UP, Color(0.75, 0.78, 0.78), Color.WHITE, Color.WHITE)
		ProceduralMeshLib3D.emit_oriented_tri(st, p_in0, p_out1, p_in1, Vector2(u0, 0.1), Vector2(u1, 0.9), Vector2(u1, 0.1), Vector3.UP, Vector3.UP, Vector3.UP, Color(0.75, 0.78, 0.78), Color.WHITE, Color(0.75, 0.78, 0.78))

	var petal_cnt: int = 12 if is_pei else 8
	for pi: int in range(petal_cnt):
		var pa: float = float(pi) / float(petal_cnt) * TAU
		var dir_p: Vector3 = Vector3(cos(pa), 0.0, sin(pa))
		var side_p: Vector3 = Vector3(-sin(pa), 0.0, cos(pa)) * (0.16 if is_pei else 0.30)
		var base_l: Vector3 = dir_p * 1.46 - side_p + Vector3(0.0, 0.06, 0.0)
		var base_r: Vector3 = dir_p * 1.46 + side_p + Vector3(0.0, 0.06, 0.0)
		var tip_p: Vector3 = dir_p * (2.30 if is_pei else 2.08) + Vector3(0.0, 0.38 if is_pei else 0.32, 0.0)
		ProceduralMeshLib3D.emit_oriented_tri(st, base_l, tip_p, base_r, Vector2(0.0, 0.2), Vector2(0.5, 1.0), Vector2(1.0, 0.2), Vector3.UP, Vector3.UP, Vector3.UP, Color(0.80, 0.84, 0.82), Color.WHITE, Color(0.80, 0.84, 0.82))

	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache[ckey] = mesh
	return mesh


## 构建演武木人桩受击飞溅立体木屑棱片（冷杉木心浅赭色调）
static func get_wood_chip_mesh() -> ArrayMesh:
	if _vfx_mesh_cache.has("wood_chip_splinter"):
		return _vfx_mesh_cache["wood_chip_splinter"] as ArrayMesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_light := Color(0.82, 0.67, 0.46, 1.0)
	var col_dark := Color(0.56, 0.43, 0.28, 1.0)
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


## 构建干脆碰撞金橙火花菱刺网格（宋明矿色克制饱和度）
static func get_spark_streak_mesh() -> ArrayMesh:
	if _vfx_mesh_cache.has("wood_spark_streak"):
		return _vfx_mesh_cache["wood_spark_streak"] as ArrayMesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_core := Color(0.94, 0.90, 0.76, 1.0)
	var col_edge := Color(0.82, 0.58, 0.34, 1.0)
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


## AB-20 三维正交对齐手绘特效卡（[-0.5, 0.5] x [-0.5, 0.5]，UV (0,0)=左上 -> (1,1)=右下，法线朝 +Z）
static func get_painted_card_mesh() -> ArrayMesh:
	if _vfx_mesh_cache.has("painted_vfx_card_3d"):
		return _vfx_mesh_cache["painted_vfx_card_3d"] as ArrayMesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p_tl := Vector3(-0.5, 0.5, 0.0)
	var p_tr := Vector3(0.5, 0.5, 0.0)
	var p_br := Vector3(0.5, -0.5, 0.0)
	var p_bl := Vector3(-0.5, -0.5, 0.0)
	var n_f := Vector3(0.0, 0.0, 1.0)
	ProceduralMeshLib3D.emit_oriented_tri(st, p_tl, p_tr, p_br, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), n_f, n_f, n_f, Color.WHITE, Color.WHITE, Color.WHITE)
	ProceduralMeshLib3D.emit_oriented_tri(st, p_tl, p_br, p_bl, Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0), n_f, n_f, n_f, Color.WHITE, Color.WHITE, Color.WHITE)
	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache["painted_vfx_card_3d"] = mesh
	return mesh


## AB-20 三维菲涅尔护盾穹顶网格（平滑 20x10 半球壳，底边 y=0.04m，顶高 y=1.0m，带平滑外法线）
static func get_shield_dome_mesh() -> ArrayMesh:
	if _vfx_mesh_cache.has("shield_dome_3d"):
		return _vfx_mesh_cache["shield_dome_3d"] as ArrayMesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lon_segs: int = 20
	var lat_segs: int = 9
	for la: int in range(lat_segs):
		var v0: float = float(la) / float(lat_segs)
		var v1: float = float(la + 1) / float(lat_segs)
		var phi0: float = lerpf(0.04, PI * 0.49, v0)
		var phi1: float = lerpf(0.04, PI * 0.49, v1)
		var r0: float = cos(phi0)
		var y0: float = sin(phi0)
		var r1: float = cos(phi1)
		var y1: float = sin(phi1)
		for lo: int in range(lon_segs):
			var u0: float = float(lo) / float(lon_segs)
			var u1: float = float(lo + 1) / float(lon_segs)
			var th0: float = u0 * TAU
			var th1: float = u1 * TAU
			var p00 := Vector3(cos(th0) * r0, y0, sin(th0) * r0)
			var p10 := Vector3(cos(th1) * r0, y0, sin(th1) * r0)
			var p11 := Vector3(cos(th1) * r1, y1, sin(th1) * r1)
			var p01 := Vector3(cos(th0) * r1, y1, sin(th0) * r1)
			ProceduralMeshLib3D.emit_oriented_tri(st, p00, p10, p11, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), p00.normalized(), p10.normalized(), p11.normalized(), Color.WHITE, Color.WHITE, Color.WHITE)
			ProceduralMeshLib3D.emit_oriented_tri(st, p00, p11, p01, Vector2(u0, v0), Vector2(u1, v1), Vector2(u0, v1), p00.normalized(), p11.normalized(), p01.normalized(), Color.WHITE, Color.WHITE, Color.WHITE)
	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache["shield_dome_3d"] = mesh
	return mesh


## AB-20 灵宠赤尾火狐专属赤焰火球飞弹网格（炽金焰核 + 双流火尾羽，朝向 -Z，彻底取代紫色瘴球）
static func get_fire_bolt_mesh() -> ArrayMesh:
	if _vfx_mesh_cache.has("fire_bolt_proj"):
		return _vfx_mesh_cache["fire_bolt_proj"] as ArrayMesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.0, -0.34), Vector3(0.0, 0.0, 0.14), 0.03, 0.16, 8, Color(1.0, 0.96, 0.80), Color(0.88, 0.44, 0.24), true)
	ProceduralMeshLib3D.add_tapered_cylinder_to_st(st, Vector3(0.0, 0.0, 0.10), Vector3(0.0, 0.0, 0.92), 0.14, 0.012, 8, Color(0.86, 0.42, 0.22), Color(0.32, 0.12, 0.08), false)
	for side_s: float in [-1.0, 1.0]:
		var f0 := Vector3(side_s * 0.05, 0.0, -0.22)
		var f1 := Vector3(side_s * 0.22, 0.04, 0.36)
		var f2 := Vector3(0.0, 0.02, 0.86)
		ProceduralMeshLib3D.emit_oriented_tri(st, f0, f1, f2, Vector2(0.85, 0.9), Vector2(0.4, 0.6), Vector2(0.0, 0.15), Vector3.UP, Vector3.UP, Vector3.UP, Color.WHITE, Color(0.95, 0.68, 0.38), Color(0.55, 0.22, 0.12))
	var mesh: ArrayMesh = st.commit()
	_vfx_mesh_cache["fire_bolt_proj"] = mesh
	return mesh

