class_name CinematicCutin3D
extends Control
## 3D 实时透视墨卷绝学 / 首领登场 / 破境特写切入层（AB-19 / CB-14 / TA-14）
## - 复用于 QinglanWorld UI 层，全程 MOUSE_FILTER_IGNORE 绝不阻断任何键鼠交互
## - 受 SaveManager.reduced_motion 尊重（减动效开启时静默跳过），受战术凝时（tactical_paused）同步冻结
## - 仅播放期开启内部 StudioCharacterStage3D 渲染，空闲期零 CPU/GPU 开销

const StudioStageMod = preload("res://src/presentation/world3d/studio_character_stage_3d.gd")

var _band: PanelContainer = null
var _studio: StudioCharacterStage3D = null
var _title_lbl: Label = null
var _sub_lbl: Label = null
var _accent_bar: ColorRect = null

var _timer: float = 0.0
var _duration: float = 0.92
var _active: bool = false
var _paused: bool = false
var _base_y: float = 104.0


func _ready() -> void:
	name = "CinematicCutin3D"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_ui()


func _build_ui() -> void:
	_band = PanelContainer.new()
	_band.name = "InkScrollCutinBand"
	_band.position = Vector2(560.0, _base_y)
	_band.size = Vector2(800.0, 232.0)
	_band.custom_minimum_size = Vector2(800.0, 232.0)
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.10, 0.09, 0.90)
	sb.border_color = UIThemeBuilder.COL_BRONZE_GOLD
	sb.border_width_top = 3
	sb.border_width_bottom = 3
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.set_corner_radius_all(4)
	sb.shadow_color = Color(0.02, 0.02, 0.02, 0.55)
	sb.shadow_size = 12
	_band.add_theme_stylebox_override("panel", sb)
	add_child(_band)

	var root_ctl: Control = Control.new()
	root_ctl.custom_minimum_size = Vector2(796.0, 226.0)
	root_ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctl.clip_contents = true
	_band.add_child(root_ctl)

	# 左侧 3D 实时透视角色近景特写（FOV=28° 电影级低仰角推镜）
	_studio = StudioStageMod.new()
	_studio.name = "CutinStudio3D"
	_studio.transparent_stage = true
	_studio.interactive_orbit = false
	_studio.show_pedestal = false
	_studio.viewport_resolution = Vector2i(360, 240)
	_studio.position = Vector2(8.0, 2.0)
	_studio.size = Vector2(340.0, 224.0)
	_studio.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctl.add_child(_studio)

	# 中部竖向朱砂/古金分割墨条
	_accent_bar = ColorRect.new()
	_accent_bar.position = Vector2(354.0, 24.0)
	_accent_bar.size = Vector2(4.0, 178.0)
	_accent_bar.color = UIThemeBuilder.COL_BRONZE_GOLD
	_accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctl.add_child(_accent_bar)

	# 右侧书法题字区（宣纸金字主标题 + 矿石色副题）
	var text_vb: VBoxContainer = VBoxContainer.new()
	text_vb.position = Vector2(378.0, 42.0)
	text_vb.size = Vector2(398.0, 146.0)
	text_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	text_vb.add_theme_constant_override("separation", 12)
	text_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctl.add_child(text_vb)

	_title_lbl = Label.new()
	_title_lbl.text = ""
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	_title_lbl.add_theme_font_size_override("font_size", 32)
	_title_lbl.add_theme_color_override("font_color", UIThemeBuilder.COL_GILT_BRIGHT)
	_title_lbl.add_theme_constant_override("outline_size", 3)
	_title_lbl.add_theme_color_override("font_outline_color", Color("#0C0907"))
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_vb.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.text = ""
	_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub_lbl.add_theme_font_size_override("font_size", 19)
	_sub_lbl.add_theme_color_override("font_color", UIThemeBuilder.COL_XUAN_WARM)
	_sub_lbl.add_theme_constant_override("outline_size", 2)
	_sub_lbl.add_theme_color_override("font_outline_color", Color("#0C0907"))
	_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_vb.add_child(_sub_lbl)


func play_cutin(
	actor_id: String,
	anim_state: String,
	title_text: String,
	subtitle_text: String,
	accent_hex: String = "#D6A85A",
	eq_map: Dictionary = {},
	duration_sec: float = 0.92
) -> void:
	if SaveManager.reduced_motion:
		return
	if _band == null or _studio == null:
		return
	_title_lbl.text = title_text
	_sub_lbl.text = subtitle_text
	_accent_bar.color = Color(accent_hex)
	_duration = clampf(duration_sec, 0.55, 1.40)
	_timer = _duration
	_active = true
	visible = true

	var is_boss: bool = (actor_id == "boss_mist_wolf_king")
	_studio.set_unsheathed_mode(1, true)
	_studio.set_actor(actor_id, eq_map)
	_studio.set_camera_framing("boss_cutin" if is_boss else "cutin", true)
	if anim_state != "":
		_studio.play_preview_action(anim_state, _duration + 0.15, 1, true)
	_apply_slide_visual(0.0)


func set_tactical_paused(is_paused: bool) -> void:
	_paused = is_paused
	if _studio != null and is_instance_valid(_studio):
		_studio.set_frozen(is_paused)


func dismiss_immediately() -> void:
	_active = false
	_timer = 0.0
	visible = false


func _process(delta: float) -> void:
	if not _active:
		return
	if _paused:
		return
	_timer = maxf(0.0, _timer - clampf(delta, 0.0, 0.05))
	var progress: float = 1.0 - (_timer / maxf(0.05, _duration))
	_apply_slide_visual(progress)
	if _timer <= 0.0:
		_active = false
		visible = false


func _apply_slide_visual(u: float) -> void:
	if _band == null:
		return
	var enter_t: float = clampf(u / 0.16, 0.0, 1.0)
	var exit_t: float = clampf((u - 0.80) / 0.20, 0.0, 1.0)
	var ease_in: float = 1.0 - pow(1.0 - enter_t, 3.0)
	var x_off: float = lerpf(-160.0, 0.0, ease_in) + lerpf(0.0, 120.0, exit_t * exit_t)
	var alpha: float = ease_in * (1.0 - exit_t)
	_band.position = Vector2(560.0 + x_off, _base_y)
	_band.modulate.a = clampf(alpha, 0.0, 1.0)
