class_name GuCharacterShowcase
extends Control
## TA-08 ④ 独立非正式展示模式：主角【顾长青】Tripo H3.5 交互鉴赏台（Web / 桌面通用，与正式存档 100% 物理隔离）
## 支持：左键拖拽 360° 环绕旋转、滚轮无级缩放、三档标准验收机位平滑切换、动作无缝交叉过渡（idle/walk/run/slash/凝时定格）、
## 五档武侠神态微表情切换（随动/清朗/凝神/凛剑/浅笑）、入鞘/拔剑切换、主方向光 0°–360° 旋转及头颈+双眸联动注视开关。

const TripoCharacterRigMod = preload("res://src/presentation/world3d/actors/tripo_character_rig_3d.gd")

var _svp: SubViewport = null
var _world_3d: Node3D = null
var _sun_light: DirectionalLight3D = null
var _bounce_light: DirectionalLight3D = null
var _cam: Camera3D = null
var _rig: TripoCharacterRig3D = null

var _cam_orbit_yaw_deg: float = 18.0
var _cam_orbit_pitch_deg: float = 10.0
var _cam_dist: float = 2.35
var _cam_target_y: float = 1.22

var _cur_cam_yaw_deg: float = 18.0
var _cur_cam_pitch_deg: float = 10.0
var _cur_cam_dist: float = 2.35
var _cur_cam_target_y: float = 1.22
var _dragging: bool = false

var _anim_mode: String = "idle"
var _expr_mode: String = "auto"
var _anim_clock: float = 0.0
var _paused: bool = false
var _unsheathed: bool = false
var _gaze_cam: bool = true
var _sun_yaw_deg: float = -38.0
var _force_refresh_while_paused: bool = false

var _status_lbl: Label = null
var _anim_btns: Dictionary = {}
var _expr_btns: Dictionary = {}
var _sword_btn: Button = null
var _pause_btn: Button = null
var _gaze_btn: Button = null


func _ready() -> void:
	theme = UIThemeBuilder.get_global_theme()
	_build_3d_stage()
	_build_overlay_controls()
	_apply_camera_transform()
	_apply_sun_direction()


func _build_3d_stage() -> void:
	var svc: SubViewportContainer = SubViewportContainer.new()
	svc.set_anchors_preset(Control.PRESET_FULL_RECT)
	svc.stretch = true
	svc.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(svc)

	_svp = SubViewport.new()
	_svp.size = Vector2i(1920, 1080)
	_svp.own_world_3d = true
	_svp.msaa_3d = Viewport.MSAA_4X
	_svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svc.add_child(_svp)

	_world_3d = Node3D.new()
	_svp.add_child(_world_3d)

	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.69, 0.72, 0.69, 1.0)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.04
	env.tonemap_white = 4.2
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.44, 0.57, 0.68, 1.0)
	env.ambient_light_energy = 0.24
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	_world_3d.add_child(we)

	_sun_light = DirectionalLight3D.new()
	_sun_light.light_color = Color(1.0, 0.94, 0.84)
	_sun_light.light_energy = 1.36
	_sun_light.shadow_enabled = true
	_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun_light.directional_shadow_max_distance = 6.5
	_sun_light.shadow_blur = 1.25
	_sun_light.shadow_opacity = 0.86
	_sun_light.shadow_bias = 0.015
	_sun_light.shadow_normal_bias = 1.25
	_world_3d.add_child(_sun_light)

	_bounce_light = DirectionalLight3D.new()
	_bounce_light.light_color = Color(0.78, 0.66, 0.50)
	_bounce_light.light_energy = 0.24
	_bounce_light.shadow_enabled = false
	_world_3d.add_child(_bounce_light)

	var ped_mat: StandardMaterial3D = StandardMaterial3D.new()
	ped_mat.albedo_color = Color(0.46, 0.49, 0.48)
	ped_mat.roughness = 0.86
	var ped_cyl: CylinderMesh = CylinderMesh.new()
	ped_cyl.top_radius = 0.68
	ped_cyl.bottom_radius = 0.72
	ped_cyl.height = 0.04
	ped_cyl.radial_segments = 64
	var ped_mi: MeshInstance3D = MeshInstance3D.new()
	ped_mi.mesh = ped_cyl
	ped_mi.material_override = ped_mat
	ped_mi.position = Vector3(0.0, -0.02, 0.0)
	_world_3d.add_child(ped_mi)

	SongArchBuilder3D.spawn_contact_shadow_disc_node(_world_3d, 0.48, 0.82, Vector3.ZERO)

	_rig = TripoCharacterRigMod.new()
	_world_3d.add_child(_rig)
	_rig.setup_gu_changqing()
	_rig.force_unsheathed_override = 0
	_rig.expression_preset = "auto"

	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.fov = 28.0
	_cam.near = 0.08
	_cam.far = 40.0
	_cam.current = true
	_world_3d.add_child(_cam)


func _build_overlay_controls() -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.offset_left = 28.0
	panel.offset_top = 24.0
	panel.offset_right = 492.0
	panel.offset_bottom = 602.0
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.11, 0.11, 0.90)
	sb.border_color = Color(0.68, 0.56, 0.34, 0.85)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(margin)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 9)
	margin.add_child(vb)

	var title_l: Label = Label.new()
	title_l.text = "【顾长青】阶段 3 角色鉴赏台（隔离预览）"
	title_l.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	title_l.add_theme_font_size_override("font_size", 20)
	title_l.add_theme_color_override("font_color", UIThemeBuilder.COL_BRONZE_GOLD)
	vb.add_child(title_l)

	var hint_l: Label = Label.new()
	hint_l.text = "左键拖拽：360°旋转 · 滚轮：无级缩放 · 正式存档零读写"
	hint_l.add_theme_font_size_override("font_size", 14)
	hint_l.add_theme_color_override("font_color", Color(0.76, 0.80, 0.78))
	vb.add_child(hint_l)

	# 1. Camera presets (strict Stage 3 verification order!)
	var cam_row: HBoxContainer = HBoxContainer.new()
	cam_row.add_theme_constant_override("separation", 6)
	vb.add_child(cam_row)
	for preset_def: Array in [
		["① 实机俯视", 26.0, 35.0, 6.2, 0.92],
		["② 半身 20°", 18.0, 8.0, 2.35, 1.22],
		["③ 面部特写", 6.0, 3.5, 0.88, 1.59],
	]:
		var cb: Button = Button.new()
		cb.text = str(preset_def[0])
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var py: float = float(preset_def[1])
		var pp: float = float(preset_def[2])
		var pd: float = float(preset_def[3])
		var pt: float = float(preset_def[4])
		cb.pressed.connect(func() -> void:
			_cam_orbit_yaw_deg = py
			_cam_orbit_pitch_deg = pp
			_cam_dist = pd
			_cam_target_y = pt
		)
		cam_row.add_child(cb)

	# 2. Animation selector (smooth crossfaded transitions!)
	var anim_row: GridContainer = GridContainer.new()
	anim_row.columns = 2
	anim_row.add_theme_constant_override("h_separation", 6)
	anim_row.add_theme_constant_override("v_separation", 6)
	vb.add_child(anim_row)
	for adef: Array in [
		["idle", "待机呼吸 (Idle)"],
		["walk", "青衫漫步 (Walk)"],
		["run", "疾行御风 (Run)"],
		["slash", "青锋三连 (Slash)"],
	]:
		var key_s: String = str(adef[0])
		var ab: Button = Button.new()
		ab.text = str(adef[1])
		ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ab.pressed.connect(func() -> void: _set_anim_mode(key_s))
		anim_row.add_child(ab)
		_anim_btns[key_s] = ab

	# 3. Facial Expression Preset selector
	var expr_lbl: Label = Label.new()
	expr_lbl.text = "面部微表情与双眸神态（3D 眼睑/剑眉/唇颌 + 虹膜视线）："
	expr_lbl.add_theme_font_size_override("font_size", 14)
	vb.add_child(expr_lbl)

	var expr_row: HBoxContainer = HBoxContainer.new()
	expr_row.add_theme_constant_override("separation", 5)
	vb.add_child(expr_row)
	for edef: Array in [
		["auto", "随动"],
		["calm", "清朗"],
		["focus", "凝神"],
		["fierce", "凛剑"],
		["smile", "浅笑"],
	]:
		var ek: String = str(edef[0])
		var eb: Button = Button.new()
		eb.text = str(edef[1])
		eb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eb.pressed.connect(func() -> void: _set_expr_mode(ek))
		expr_row.add_child(eb)
		_expr_btns[ek] = eb

	# 4. Sword state + Pause + Gaze toggles
	var tog_row: HBoxContainer = HBoxContainer.new()
	tog_row.add_theme_constant_override("separation", 6)
	vb.add_child(tog_row)

	_sword_btn = Button.new()
	_sword_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sword_btn.pressed.connect(_toggle_unsheathed)
	tog_row.add_child(_sword_btn)

	_pause_btn = Button.new()
	_pause_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_btn.pressed.connect(_toggle_pause)
	tog_row.add_child(_pause_btn)

	_gaze_btn = Button.new()
	_gaze_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gaze_btn.pressed.connect(_toggle_gaze)
	vb.add_child(_gaze_btn)

	# 5. Sun light azimuth slider
	var sun_lbl: Label = Label.new()
	sun_lbl.text = "主方向光水平角度（实时检验五官立体明暗与碎发无黑影）："
	sun_lbl.add_theme_font_size_override("font_size", 14)
	vb.add_child(sun_lbl)

	var sun_slider: HSlider = HSlider.new()
	sun_slider.min_value = -180.0
	sun_slider.max_value = 180.0
	sun_slider.step = 1.0
	sun_slider.value = _sun_yaw_deg
	sun_slider.value_changed.connect(func(v: float) -> void:
		_sun_yaw_deg = v
		_apply_sun_direction()
	)
	vb.add_child(sun_slider)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 14)
	_status_lbl.add_theme_color_override("font_color", Color(0.66, 0.86, 0.78))
	vb.add_child(_status_lbl)

	_refresh_toggle_labels()


func _set_anim_mode(m: String) -> void:
	_anim_mode = m
	_anim_clock = 0.0
	if m == "slash" and not _unsheathed:
		_unsheathed = true
		if _rig != null:
			_rig.force_unsheathed_override = 1
	if _paused:
		_force_refresh_while_paused = true
	_refresh_toggle_labels()


func _set_expr_mode(ek: String) -> void:
	_expr_mode = ek
	if _rig != null:
		_rig.expression_preset = ek
	if _paused:
		_force_refresh_while_paused = true
	_refresh_toggle_labels()


func _toggle_unsheathed() -> void:
	_unsheathed = not _unsheathed
	if _rig != null:
		_rig.force_unsheathed_override = 1 if _unsheathed else 0
	if _paused:
		_force_refresh_while_paused = true
	_refresh_toggle_labels()


func _toggle_pause() -> void:
	_paused = not _paused
	_refresh_toggle_labels()


func _toggle_gaze() -> void:
	_gaze_cam = not _gaze_cam
	if _paused:
		_force_refresh_while_paused = true
	_refresh_toggle_labels()


func _refresh_toggle_labels() -> void:
	if _sword_btn != null:
		_sword_btn.text = "佩剑：拔剑执锋" if _unsheathed else "佩剑：入鞘负背"
	if _pause_btn != null:
		_pause_btn.text = "时钟：凝时定格" if _paused else "时钟：正常演算"
	if _gaze_btn != null:
		_gaze_btn.text = "头颈+双眸跟随镜头：开启" if _gaze_cam else "头颈+双眸跟随镜头：关闭"
	if _status_lbl != null:
		_status_lbl.text = "动作：%s | 神态：%s | 主光：%.0f° | 视距：%.2fm" % [_anim_mode, _expr_mode, _sun_yaw_deg, _cur_cam_dist]


func _apply_camera_transform() -> void:
	if _cam == null:
		return
	var yaw_r: float = deg_to_rad(_cur_cam_yaw_deg)
	var pitch_r: float = deg_to_rad(_cur_cam_pitch_deg)
	var tgt: Vector3 = Vector3(0.0, _cur_cam_target_y, 0.0)
	var offset: Vector3 = Vector3(
		sin(yaw_r) * cos(pitch_r),
		sin(pitch_r),
		cos(yaw_r) * cos(pitch_r)
	) * _cur_cam_dist
	_cam.look_at_from_position(tgt + offset, tgt, Vector3.UP)
	_refresh_toggle_labels()


func _apply_sun_direction() -> void:
	if _sun_light != null:
		_sun_light.rotation_degrees = Vector3(-40.0, _sun_yaw_deg, 0.0)
	if _bounce_light != null:
		_bounce_light.rotation_degrees = Vector3(50.0, wrapf(_sun_yaw_deg + 180.0, -180.0, 180.0), 0.0)
	_refresh_toggle_labels()


func _unhandled_input(event: InputEvent) -> void:
	if InputMap.has_action("tactical_pause") and event.is_action_pressed("tactical_pause"):
		_toggle_pause()
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_cam_dist = clampf(_cam_dist * 0.90, 0.65, 8.5)
			_cam_target_y = lerpf(1.59, 0.95, clampf((_cam_dist - 0.85) / 4.5, 0.0, 1.0))
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_cam_dist = clampf(_cam_dist * 1.11, 0.65, 8.5)
			_cam_target_y = lerpf(1.59, 0.95, clampf((_cam_dist - 0.85) / 4.5, 0.0, 1.0))
	elif event is InputEventMouseMotion and _dragging:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_cam_orbit_yaw_deg = wrapf(_cam_orbit_yaw_deg - mm.relative.x * 0.35, -180.0, 180.0)
		_cam_orbit_pitch_deg = clampf(_cam_orbit_pitch_deg + mm.relative.y * 0.25, -8.0, 52.0)


func _process(delta: float) -> void:
	# Smoothly glide camera presets & zoom
	var cam_alpha: float = 1.0 - exp(-delta * 14.0)
	var dyaw_cam: float = wrapf(_cam_orbit_yaw_deg - _cur_cam_yaw_deg, -180.0, 180.0)
	_cur_cam_yaw_deg = wrapf(_cur_cam_yaw_deg + dyaw_cam * cam_alpha, -180.0, 180.0)
	_cur_cam_pitch_deg = lerpf(_cur_cam_pitch_deg, _cam_orbit_pitch_deg, cam_alpha)
	_cur_cam_dist = lerpf(_cur_cam_dist, _cam_dist, cam_alpha)
	_cur_cam_target_y = lerpf(_cur_cam_target_y, _cam_target_y, cam_alpha)
	_apply_camera_transform()

	if _rig == null:
		return
	var combat_dt: float = 0.0 if _paused else delta
	_anim_clock += combat_dt
	_rig.has_gaze_target = _gaze_cam and (_cam != null)
	if _cam != null:
		_rig.gaze_target_world = _cam.global_position
	if _force_refresh_while_paused:
		_rig.force_instant_pose = true
		_rig.step_rig(_anim_mode, _anim_clock, 0.0, 1, 0.0, 1.0, 0.0, 0.0)
		_rig.force_instant_pose = false
		_force_refresh_while_paused = false
	else:
		_rig.step_rig(_anim_mode, _anim_clock, combat_dt, 1, 0.0, 1.0, 0.0, 0.0)
