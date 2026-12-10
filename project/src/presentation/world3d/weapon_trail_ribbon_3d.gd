class_name WeaponTrailRibbon3D
extends MeshInstance3D
## TA-11 ②: 真实三维剑尖-剑柄采样拖尾丝带（受 combat_delta 驱动，Space 战术凝时与 Hitstop 100% 定格）
## 采样角色武器实时 sword_grip_world 与 sword_tip_world，使用 vfx_mineral_3d.gdshader 绘制宋明飞白水墨拖尾。

const MAX_SAMPLES: int = 18
const MIN_SAMPLE_DIST_M: float = 0.032

var max_lifetime_sec: float = 0.22
var _samples: Array[Dictionary] = [] # [{grip: Vector3, tip: Vector3, age: float}]
var _imm: ImmediateMesh = null
var _mat: ShaderMaterial = null
var _cur_elem: String = "metal"
var _clock: float = 0.0


func _init() -> void:
	name = "WeaponTrailRibbon3D"
	layers = 1
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_imm = ImmediateMesh.new()
	mesh = _imm
	visible = false


func configure_element(elem: String) -> void:
	if _mat == null or _cur_elem != elem:
		_cur_elem = elem
		_mat = CombatVfxBuilder3D.make_mineral_vfx_material(elem, null, 0.72, 0.45, true)
		_mat.set_shader_parameter("opacity", 0.84)
		_mat.set_shader_parameter("hdr_cap", 1.12)
		material_override = _mat


func clear_trail() -> void:
	_samples.clear()
	if _imm != null:
		_imm.clear_surfaces()
	visible = false


func step_trail(
	combat_delta: float,
	emitting: bool,
	grip_world: Vector3,
	tip_world: Vector3,
	elem: String = "metal"
) -> void:
	# Space 战术凝时与 Hitstop 期间 combat_delta <= 0，100% 冻结拖尾不漂移不消散！
	if combat_delta <= 0.0:
		return

	_clock += combat_delta
	if _mat == null or _cur_elem != elem:
		configure_element(elem)
	if _mat != null:
		_mat.set_shader_parameter("time_sec", _clock)

	var i: int = _samples.size() - 1
	while i >= 0:
		var s: Dictionary = _samples[i]
		var age_n: float = float(s["age"]) + combat_delta
		if age_n >= max_lifetime_sec:
			_samples.remove_at(i)
		else:
			s["age"] = age_n
		i -= 1

	var blade_len: float = grip_world.distance_to(tip_world)
	if emitting and blade_len >= 0.14 and blade_len <= 4.5:
		var should_push: bool = _samples.is_empty()
		if not should_push:
			var prev: Dictionary = _samples[_samples.size() - 1]
			var prev_tip: Vector3 = prev["tip"] as Vector3
			if prev_tip.distance_to(tip_world) >= MIN_SAMPLE_DIST_M or float(prev["age"]) >= 0.022:
				should_push = true
		if should_push:
			# 略微内缩握柄端（保留锋刃 78% 长度），避免近手腕端堆叠成团
			var inner_p: Vector3 = grip_world.lerp(tip_world, 0.22)
			_samples.append({
				"grip": inner_p,
				"tip": tip_world,
				"age": 0.0,
			})
			while _samples.size() > MAX_SAMPLES:
				_samples.pop_front()

	_rebuild_mesh()


func _rebuild_mesh() -> void:
	if _imm == null:
		return
	_imm.clear_surfaces()
	var n: int = _samples.size()
	if n < 2:
		visible = false
		return

	visible = true
	_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _mat)
	for idx: int in range(n):
		var s: Dictionary = _samples[idx]
		var g: Vector3 = s["grip"] as Vector3
		var t: Vector3 = s["tip"] as Vector3
		var age_ratio: float = clampf(float(s["age"]) / maxf(0.05, max_lifetime_sec), 0.0, 1.0)
		var u: float = float(idx) / float(n - 1)
		var life_alpha: float = (1.0 - age_ratio) * (0.25 + 0.75 * u)
		# 尾段随寿命自然收尖向剑尖方向靠拢，形成书法收笔感
		var g_tapered: Vector3 = g.lerp(t, age_ratio * 0.58)
		var c_in := Color(0.88, 0.90, 0.90, life_alpha * 0.75)
		var c_out := Color(1.0, 1.0, 1.0, life_alpha)

		_imm.surface_set_normal(Vector3.UP)
		_imm.surface_set_color(c_in)
		_imm.surface_set_uv(Vector2(u, 0.0))
		_imm.surface_add_vertex(g_tapered)

		_imm.surface_set_normal(Vector3.UP)
		_imm.surface_set_color(c_out)
		_imm.surface_set_uv(Vector2(u, 1.0))
		_imm.surface_add_vertex(t)
	_imm.surface_end()
