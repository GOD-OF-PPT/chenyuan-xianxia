class_name NarrativeStage
extends Control
## 第三层叙事演出舞台（涵盖 Tier 2 宋明工笔半身立绘演剧台 + 雕花乌木手卷 + Tier 3 全屏 4 层视差动态绘卷 CG）
## 严格对齐 docs/design/14-narrative-design.md、21-ui-ux-spec.md 与闸门 3 样片 master_c_temple_stage.png：
## - 开启瞬间隐藏同级 CombatHud，调用 NotifyHub.set_narrative_exclusive(true) 清空残字、挂起 P3 轻签
## - 开启、CG 切换与道心抉择展开瞬间触发 InputRouter 400ms 防连点锁；Space 键与战斗快捷键 100% 物理屏蔽！
## - 仅限 Enter 键或鼠标左键点击对话手卷推进；已读文本支持长按 Ctrl 快进；重打 Boss 自动跳过已读战前对白。

signal dialogue_action_triggered(action: Dictionary)
signal dialogue_finished(dialogue_id: String)
signal open_settings_requested()

var audio_director: AudioDirector = null

## Tier 3 动态 CG 视差层
var _cg_root: Control
var _cg_layers: Array[TextureRect] = []
var _cg_caption_box: PanelContainer
var _cg_title_lbl: Label
var _cg_caption_lbl: Label
var _cg_active: bool = false
var _cg_standalone_only: bool = false
var _cg_anim_time: float = 0.0

## Tier 2 半身立绘演剧层与雕花乌木手卷层
var _stage_dimmer: ColorRect
var _stage_backdrop: TextureRect
var _stage_rain_canvas: Control
var _left_portrait: TextureRect
var _right_portrait: TextureRect
var _scroll_panel: PanelContainer
var _roller_left: PanelContainer
var _roller_right: PanelContainer
var _speaker_plaque: PanelContainer
var _speaker_lbl: Label
var _body_lbl: Label
var _hint_lbl: Label
var _choices_box: VBoxContainer

## 顶部实用轻签条（回看记录 / 自动播放 / 设置）与回看抽屉
var _util_bar: HBoxContainer = null
var _auto_play_btn: Button = null
var _backlog_panel: PanelContainer = null
var _backlog_vbox: VBoxContainer = null
var _backlog_entries: Array[Dictionary] = []
var _auto_play_enabled: bool = false
var _auto_play_timer: float = 0.0

## 平滑两段式打字机显字（仅在真实逐帧步进 >20ms 后启用，绝不破坏无帧单键自动化断言！）
var _type_active: bool = false
var _type_elapsed: float = 0.0
var _type_total: float = 0.0
var _type_full_chars: int = 0
var _active_choice_buttons: Array[Button] = []

var _active_dialogue_id: String = ""
var _active_dialogue: Dictionary = {}
var _line_index: int = 0
var _is_already_read: bool = false
var _is_replay_dialogue: bool = false
var _ctrl_ff_accum: float = 0.0
var _stage_fx_clock: float = 0.0
var _rain_seeds: Array[Vector3] = []
var _active_backdrop_kind: String = ""
var _active_cue_kind: String = ""
var _cue_timer: float = 0.0
var _cue_duration: float = 0.45

var _portrait_cache: Dictionary = {}
var _ui_tex_cache: Dictionary = {}
var _suppressed_hud: Control = null


func _ready() -> void:
	UIThemeBuilder.bind_full_rect(self)
	visible = false
	theme = UIThemeBuilder.get_global_theme()

	for i: int in range(64):
		var sx: float = fmod(float(i) * 137.5 + 41.0, 1920.0)
		var sy: float = fmod(float(i) * 89.3 + 17.0, 1080.0)
		var slen: float = 34.0 + float(i % 5) * 9.0
		_rain_seeds.append(Vector3(sx, sy, slen))

	_build_stage_dimmer_and_portraits()
	_build_bottom_scroll()
	_build_utility_bar_and_backlog()
	_build_cg_overlay()

	InputRouter.dialogue_advance_requested.connect(_on_advance_input)


func _exit_tree() -> void:
	_set_sibling_hud_suppressed(false)
	_portrait_cache.clear()
	_ui_tex_cache.clear()
	_cg_layers.clear()


func _load_ui_tex(path: String) -> Texture2D:
	if _ui_tex_cache.has(path):
		return _ui_tex_cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var tex: Texture2D = load(path) as Texture2D
		if tex != null:
			_ui_tex_cache[path] = tex
		return tex
	return null


func _set_sibling_hud_suppressed(suppressed: bool) -> void:
	if suppressed:
		if _suppressed_hud == null or not is_instance_valid(_suppressed_hud):
			var p: Node = get_parent()
			if p != null:
				for ch: Node in p.get_children():
					if ch is CombatHud:
						_suppressed_hud = ch as Control
						break
		if _suppressed_hud != null and is_instance_valid(_suppressed_hud):
			_suppressed_hud.call("set_interact_prompt", "")
			_suppressed_hud.visible = false
	else:
		if _suppressed_hud != null and is_instance_valid(_suppressed_hud):
			_suppressed_hud.visible = true
		_suppressed_hud = null


func _resolve_stage_backdrop_kind(dlg_id: String) -> String:
	if dlg_id == "dlg_ch01_temple_clash" or dlg_id == "dlg_ch01_temple_aftermath":
		return "temple"
	if dlg_id == "dlg_night_talk_1" and CampaignState.current_zone_id == "qinglan_pass":
		return "temple"
	if dlg_id in [
		"dlg_ch01_opening_rain",
		"dlg_ch01_tea_gossip",
		"dlg_ch01_meet_shen",
		"dlg_ch01_peddler_resonance",
		"dlg_ch01_alley_culprit",
		"dlg_ch01_confront_zhou",
	]:
		return "tingyu_rain"
	if dlg_id in ["dlg_ch01_rogue_ambush", "dlg_ch01_rescue_beast", "dlg_night_talk_2"]:
		return "bamboo_ambush"
	if CampaignState.current_zone_id == "tingyu_town":
		return "tingyu_rain"
	if CampaignState.current_zone_id == "qinglan_pass":
		return "bamboo_ambush"
	return ""


func _build_stage_dimmer_and_portraits() -> void:
	_stage_dimmer = ColorRect.new()
	_stage_dimmer.color = Color(0.05, 0.06, 0.07, 0.64)
	_stage_dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	_stage_dimmer.gui_input.connect(_on_scroll_gui_input)
	add_child(_stage_dimmer)
	UIThemeBuilder.bind_full_rect(_stage_dimmer)

	_stage_backdrop = TextureRect.new()
	_stage_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_stage_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_stage_backdrop.texture = _load_ui_tex("res://assets/ui/frames/narrative_roller_temple_backdrop.png")
	_stage_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_backdrop.visible = false
	add_child(_stage_backdrop)

	_stage_rain_canvas = Control.new()
	_stage_rain_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage_rain_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_rain_canvas.visible = false
	_stage_rain_canvas.draw.connect(_draw_stage_rain_and_lantern_glow)
	add_child(_stage_rain_canvas)

	# 左右 1024x1280 宋明工笔半身立绘位（严格 4:5 等比，下摆自然露出乌木手卷底轴之下）
	_left_portrait = TextureRect.new()
	_left_portrait.anchor_left = 0.0
	_left_portrait.anchor_right = 0.0
	_left_portrait.anchor_top = 1.0
	_left_portrait.anchor_bottom = 1.0
	_left_portrait.offset_left = 20.0
	_left_portrait.offset_right = 788.0
	_left_portrait.offset_top = -960.0
	_left_portrait.offset_bottom = 0.0
	_left_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_left_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_left_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_left_portrait)

	_right_portrait = TextureRect.new()
	_right_portrait.anchor_left = 1.0
	_right_portrait.anchor_right = 1.0
	_right_portrait.anchor_top = 1.0
	_right_portrait.anchor_bottom = 1.0
	_right_portrait.offset_left = -788.0
	_right_portrait.offset_right = -20.0
	_right_portrait.offset_top = -960.0
	_right_portrait.offset_bottom = 0.0
	_right_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_right_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_right_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_right_portrait)


func _draw_stage_rain_and_lantern_glow() -> void:
	if _stage_rain_canvas == null or not _stage_rain_canvas.visible:
		return
	var flicker: float = 0.86 + 0.14 * sin(_stage_fx_clock * 3.1)
	var stage_w: float = maxf(1920.0, _stage_rain_canvas.size.x)
	var stage_h: float = maxf(1080.0, _stage_rain_canvas.size.y)
	if _active_backdrop_kind == "temple":
		_stage_rain_canvas.draw_circle(Vector2(1096.0, 326.0), 68.0, Color(0.95, 0.68, 0.30, 0.08 * flicker))
		_stage_rain_canvas.draw_circle(Vector2(1410.0, 326.0), 68.0, Color(0.95, 0.68, 0.30, 0.08 * flicker))
	elif _active_backdrop_kind == "tingyu_rain":
		_stage_rain_canvas.draw_circle(Vector2(168.0, 395.0), 92.0, Color(0.92, 0.64, 0.28, 0.09 * flicker))
		_stage_rain_canvas.draw_circle(Vector2(1538.0, 488.0), 86.0, Color(0.92, 0.64, 0.28, 0.09 * flicker))
		_stage_rain_canvas.draw_circle(Vector2(960.0, 250.0), 220.0, Color(0.42, 0.26, 0.44, 0.07 * flicker))
	elif _active_backdrop_kind == "bamboo_ambush":
		var mist_shift: float = 0.0 if SaveManager.reduced_motion else sin(_stage_fx_clock * 0.9) * 38.0
		_stage_rain_canvas.draw_circle(Vector2(760.0 + mist_shift, 520.0), 240.0, Color(0.74, 0.80, 0.80, 0.07))
		_stage_rain_canvas.draw_circle(Vector2(1180.0 - mist_shift, 440.0), 210.0, Color(0.68, 0.76, 0.76, 0.06))

	var shift: float = 0.0 if SaveManager.reduced_motion else (_stage_fx_clock * 460.0)
	var r_col: Color = Color(0.76, 0.84, 0.88, 0.16)
	var wind_slant: float = 0.32 if _active_backdrop_kind == "bamboo_ambush" else 0.20
	for seed_v: Vector3 in _rain_seeds:
		var rx: float = fposmod(seed_v.x * (stage_w / 1920.0) - shift * wind_slant, stage_w)
		var ry: float = fposmod(seed_v.y + shift, stage_h)
		_stage_rain_canvas.draw_line(Vector2(rx, ry), Vector2(rx - seed_v.z * wind_slant, ry + seed_v.z), r_col, 1.15)

	# 分镜特写氛围脉冲（严守宋明矿物色板，绝不产生荧光像素，且兼容 reduced_motion）
	if _cue_timer > 0.0 and not SaveManager.reduced_motion:
		var ct: float = clampf(_cue_timer / maxf(0.05, _cue_duration), 0.0, 1.0)
		match _active_cue_kind:
			"thunder_flash":
				var flash_a: float = pow(ct, 1.8) * 0.22
				_stage_rain_canvas.draw_rect(Rect2(0.0, 0.0, stage_w, stage_h), Color(0.76, 0.82, 0.88, flash_a), true)
			"sword_box_hum":
				var hum_r: float = lerpf(420.0, 120.0, ct)
				_stage_rain_canvas.draw_arc(Vector2(410.0, 560.0), hum_r, 0.0, TAU, 48, Color(0.46, 0.78, 0.66, ct * 0.28), 3.0)
				_stage_rain_canvas.draw_arc(Vector2(410.0, 560.0), hum_r * 0.72, 0.0, TAU, 48, Color(0.84, 0.68, 0.36, ct * 0.24), 2.0)
			"kill_intent":
				_stage_rain_canvas.draw_rect(Rect2(0.0, 0.0, stage_w, 96.0), Color(0.42, 0.12, 0.10, ct * 0.28), true)
			"crimson_cough":
				_stage_rain_canvas.draw_rect(Rect2(0.0, 0.0, stage_w, stage_h), Color(0.48, 0.14, 0.14, ct * 0.16), true)
			"sword_clash":
				var p0: Vector2 = Vector2(stage_w * 0.26, stage_h * 0.62)
				var p1: Vector2 = Vector2(stage_w * 0.74, stage_h * 0.24)
				_stage_rain_canvas.draw_line(p0, p1, Color(0.88, 0.76, 0.48, ct * 0.42), 3.6)


func _build_bottom_scroll() -> void:
	_scroll_panel = PanelContainer.new()
	_scroll_panel.anchor_left = 0.5
	_scroll_panel.anchor_right = 0.5
	_scroll_panel.anchor_top = 1.0
	_scroll_panel.anchor_bottom = 1.0
	_scroll_panel.offset_left = -866.0
	_scroll_panel.offset_right = 866.0
	_scroll_panel.offset_top = -328.0
	_scroll_panel.offset_bottom = -54.0
	_scroll_panel.focus_mode = Control.FOCUS_NONE

	var scroll_tex: Texture2D = _load_ui_tex("res://assets/ui/frames/narrative_roller_scroll_bg.png")
	if scroll_tex != null:
		var sb_scroll: StyleBoxTexture = StyleBoxTexture.new()
		sb_scroll.texture = scroll_tex
		sb_scroll.texture_margin_left = 48.0
		sb_scroll.texture_margin_right = 48.0
		sb_scroll.texture_margin_top = 44.0
		sb_scroll.texture_margin_bottom = 44.0
		sb_scroll.content_margin_left = 86.0
		sb_scroll.content_margin_right = 86.0
		sb_scroll.content_margin_top = 50.0
		sb_scroll.content_margin_bottom = 32.0
		_scroll_panel.add_theme_stylebox_override("panel", sb_scroll)
	else:
		var xuan_sb: StyleBoxFlat = UIThemeBuilder.make_xuan_paper_box(Color("#5C462C"), 4)
		xuan_sb.content_margin_left = 64.0
		xuan_sb.content_margin_right = 64.0
		xuan_sb.content_margin_top = 42.0
		xuan_sb.content_margin_bottom = 28.0
		_scroll_panel.add_theme_stylebox_override("panel", xuan_sb)
	add_child(_scroll_panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_scroll_panel.add_child(vb)

	_body_lbl = Label.new()
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_lbl.custom_minimum_size = Vector2(1540.0, 96.0)
	_body_lbl.add_theme_font_override("font", UIThemeBuilder.get_regular_font())
	_body_lbl.add_theme_font_size_override("font_size", 24)
	_body_lbl.add_theme_color_override("font_color", Color("#0C0907"))
	_body_lbl.add_theme_constant_override("line_spacing", 8)
	vb.add_child(_body_lbl)

	_choices_box = VBoxContainer.new()
	_choices_box.add_theme_constant_override("separation", 8)
	_choices_box.visible = false
	vb.add_child(_choices_box)

	_hint_lbl = Label.new()
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint_lbl.add_theme_font_override("font", UIThemeBuilder.get_regular_font())
	_hint_lbl.add_theme_font_size_override("font_size", 17)
	_hint_lbl.add_theme_color_override("font_color", Color("#5B452B"))
	vb.add_child(_hint_lbl)

	# 左右两侧竖向雕花乌木卷轴端头（x: 34..1886，完全落在 20..1900 安全区内！）
	_roller_left = _create_roller_cap_panel("res://assets/ui/frames/narrative_roller_cap_l.png", -926.0, -846.0)
	add_child(_roller_left)
	_roller_right = _create_roller_cap_panel("res://assets/ui/frames/narrative_roller_cap_r.png", 846.0, 926.0)
	add_child(_roller_right)

	# 顶部海棠耳错金乌木说话人铭牌（随左右说话方动态停靠！）
	_speaker_plaque = PanelContainer.new()
	_speaker_plaque.anchor_left = 0.5
	_speaker_plaque.anchor_right = 0.5
	_speaker_plaque.anchor_top = 1.0
	_speaker_plaque.anchor_bottom = 1.0
	_speaker_plaque.offset_left = -798.0
	_speaker_plaque.offset_right = -418.0
	_speaker_plaque.offset_top = -358.0
	_speaker_plaque.offset_bottom = -296.0
	_speaker_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speaker_plaque.focus_mode = Control.FOCUS_NONE

	var plaque_tex: Texture2D = _load_ui_tex("res://assets/ui/frames/narrative_roller_plaque_bg.png")
	if plaque_tex != null:
		var sb_plq: StyleBoxTexture = StyleBoxTexture.new()
		sb_plq.texture = plaque_tex
		sb_plq.texture_margin_left = 44.0
		sb_plq.texture_margin_right = 44.0
		sb_plq.texture_margin_top = 14.0
		sb_plq.texture_margin_bottom = 16.0
		sb_plq.content_margin_left = 28.0
		sb_plq.content_margin_right = 28.0
		sb_plq.content_margin_top = 8.0
		sb_plq.content_margin_bottom = 10.0
		_speaker_plaque.add_theme_stylebox_override("panel", sb_plq)
	else:
		_speaker_plaque.add_theme_stylebox_override("panel", UIThemeBuilder.make_ebony_box(Color(0.14, 0.12, 0.10, 0.98), UIThemeBuilder.COL_BRONZE_GOLD, 2, 5))
	add_child(_speaker_plaque)

	_speaker_lbl = Label.new()
	_speaker_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speaker_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_speaker_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	_speaker_lbl.add_theme_font_size_override("font_size", 22)
	_speaker_lbl.add_theme_color_override("font_color", UIThemeBuilder.COL_BRONZE_GOLD)
	_speaker_plaque.add_child(_speaker_lbl)

	# 仅允许鼠标左键点击手卷推进（防呆：400ms 保护锁生效，Space 100% 屏蔽）
	_scroll_panel.gui_input.connect(_on_scroll_gui_input)
	_roller_left.gui_input.connect(_on_scroll_gui_input)
	_roller_right.gui_input.connect(_on_scroll_gui_input)


func _create_roller_cap_panel(tex_path: String, off_l: float, off_r: float) -> PanelContainer:
	var pc: PanelContainer = PanelContainer.new()
	pc.anchor_left = 0.5
	pc.anchor_right = 0.5
	pc.anchor_top = 1.0
	pc.anchor_bottom = 1.0
	pc.offset_left = off_l
	pc.offset_right = off_r
	pc.offset_top = -384.0
	pc.offset_bottom = -12.0
	pc.focus_mode = Control.FOCUS_NONE
	pc.mouse_filter = Control.MOUSE_FILTER_PASS
	var tex: Texture2D = _load_ui_tex(tex_path)
	if tex != null:
		var sb: StyleBoxTexture = StyleBoxTexture.new()
		sb.texture = tex
		sb.texture_margin_top = 64.0
		sb.texture_margin_bottom = 52.0
		pc.add_theme_stylebox_override("panel", sb)
	else:
		pc.add_theme_stylebox_override("panel", UIThemeBuilder.make_ebony_box(Color("#1C1815"), UIThemeBuilder.COL_BRONZE_DIM, 2, 6))
	return pc


func _make_util_btn(lbl_txt: String) -> Button:
	var b: Button = Button.new()
	b.text = lbl_txt
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(96.0, 34.0)
	b.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	b.add_theme_font_size_override("font_size", UIThemeBuilder.FS_MIN)
	var sb_n: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.11, 0.10, 0.09, 0.86), UIThemeBuilder.COL_BRONZE_DIM, 1, 4)
	sb_n.content_margin_left = 10.0
	sb_n.content_margin_right = 10.0
	sb_n.content_margin_top = 4.0
	sb_n.content_margin_bottom = 4.0
	var sb_h: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.20, 0.17, 0.13, 0.94), UIThemeBuilder.COL_BRONZE_GOLD, 1, 4)
	sb_h.content_margin_left = 10.0
	sb_h.content_margin_right = 10.0
	sb_h.content_margin_top = 4.0
	sb_h.content_margin_bottom = 4.0
	b.add_theme_stylebox_override("normal", sb_n)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_stylebox_override("pressed", sb_h)
	b.add_theme_stylebox_override("focus", sb_n)
	b.add_theme_color_override("font_color", UIThemeBuilder.COL_XUAN_WARM)
	b.add_theme_color_override("font_hover_color", UIThemeBuilder.COL_GILT_BRIGHT)
	return b


func _build_utility_bar_and_backlog() -> void:
	_util_bar = HBoxContainer.new()
	_util_bar.anchor_left = 1.0
	_util_bar.anchor_right = 1.0
	_util_bar.offset_left = -396.0
	_util_bar.offset_right = -24.0
	_util_bar.offset_top = 18.0
	_util_bar.offset_bottom = 58.0
	_util_bar.alignment = BoxContainer.ALIGNMENT_END
	_util_bar.add_theme_constant_override("separation", 8)
	_util_bar.z_index = 4
	add_child(_util_bar)

	var log_btn: Button = _make_util_btn("回看记录")
	log_btn.pressed.connect(_toggle_backlog_drawer)
	_util_bar.add_child(log_btn)

	_auto_play_btn = _make_util_btn("自动播放")
	_auto_play_btn.pressed.connect(_toggle_auto_play)
	_util_bar.add_child(_auto_play_btn)

	var cfg_btn: Button = _make_util_btn("设置")
	cfg_btn.pressed.connect(func() -> void:
		if _backlog_panel != null:
			_backlog_panel.visible = false
		open_settings_requested.emit()
	)
	_util_bar.add_child(cfg_btn)

	_backlog_panel = PanelContainer.new()
	_backlog_panel.anchor_left = 0.5
	_backlog_panel.anchor_right = 0.5
	_backlog_panel.anchor_top = 0.5
	_backlog_panel.anchor_bottom = 0.5
	_backlog_panel.offset_left = -450.0
	_backlog_panel.offset_right = 450.0
	_backlog_panel.offset_top = -310.0
	_backlog_panel.offset_bottom = 290.0
	_backlog_panel.z_index = 8
	_backlog_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_backlog_panel.visible = false
	_backlog_panel.add_theme_stylebox_override("panel", UIThemeBuilder.make_modal_scroll_box(28.0, 20.0, 28.0, 20.0))
	add_child(_backlog_panel)

	var bvb: VBoxContainer = VBoxContainer.new()
	bvb.add_theme_constant_override("separation", 10)
	_backlog_panel.add_child(bvb)

	var bhb: HBoxContainer = HBoxContainer.new()
	bvb.add_child(bhb)

	var btitle: Label = Label.new()
	btitle.text = "【演剧对话回看录】"
	btitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btitle.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	btitle.add_theme_font_size_override("font_size", 21)
	btitle.add_theme_color_override("font_color", Color("#4A2818"))
	bhb.add_child(btitle)

	var bclose: Button = _make_util_btn("合卷关闭")
	bclose.pressed.connect(func() -> void: _backlog_panel.visible = false)
	bhb.add_child(bclose)

	var bscroll: ScrollContainer = ScrollContainer.new()
	bscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bvb.add_child(bscroll)

	_backlog_vbox = VBoxContainer.new()
	_backlog_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_backlog_vbox.add_theme_constant_override("separation", 10)
	bscroll.add_child(_backlog_vbox)


func _toggle_backlog_drawer() -> void:
	if _backlog_panel == null or _cg_active:
		return
	_backlog_panel.visible = not _backlog_panel.visible
	if _backlog_panel.visible:
		_refresh_backlog_view()


func _refresh_backlog_view() -> void:
	if _backlog_vbox == null:
		return
	for ch: Node in _backlog_vbox.get_children():
		ch.queue_free()
	if _backlog_entries.is_empty():
		var empty_l: Label = Label.new()
		empty_l.text = "（尚无对话记录）"
		empty_l.add_theme_font_size_override("font_size", 18)
		empty_l.add_theme_color_override("font_color", Color("#5B4C3E"))
		_backlog_vbox.add_child(empty_l)
		return
	for ent: Dictionary in _backlog_entries:
		var row_vb: VBoxContainer = VBoxContainer.new()
		row_vb.add_theme_constant_override("separation", 2)
		var sp_l: Label = Label.new()
		sp_l.text = "◆ " + str(ent.get("speaker", ""))
		sp_l.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
		sp_l.add_theme_font_size_override("font_size", 17)
		sp_l.add_theme_color_override("font_color", Color("#5A3320"))
		row_vb.add_child(sp_l)

		var tx_l: Label = Label.new()
		tx_l.text = str(ent.get("text", "")).replace("\n", "")
		tx_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tx_l.add_theme_font_size_override("font_size", 18)
		tx_l.add_theme_color_override("font_color", Color("#1C1612"))
		row_vb.add_child(tx_l)
		_backlog_vbox.add_child(row_vb)


func _toggle_auto_play() -> void:
	_auto_play_enabled = not _auto_play_enabled
	_auto_play_timer = 0.0
	if _auto_play_btn != null:
		_auto_play_btn.text = "自动中 · 开" if _auto_play_enabled else "自动播放"
		_auto_play_btn.add_theme_color_override("font_color", Color("#8CE0C4") if _auto_play_enabled else UIThemeBuilder.COL_XUAN_WARM)


func _finish_typewriter() -> void:
	_type_active = false
	_type_elapsed = _type_total
	if _body_lbl != null:
		_body_lbl.visible_characters = -1


func _input(event: InputEvent) -> void:
	if not visible or _cg_active:
		return
	if InputRouter.current_mode == InputRouter.MODE_MODAL_MENU:
		return
	if event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		if not kev.pressed or kev.echo:
			return
		var kc: Key = kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode
		if _backlog_panel != null and _backlog_panel.visible and kc == KEY_ESCAPE:
			_backlog_panel.visible = false
			get_viewport().set_input_as_handled()
			return
		if _choices_box.visible and (_backlog_panel == null or not _backlog_panel.visible) and InputRouter.can_advance_dialogue():
			var c_idx: int = -1
			if kc == KEY_1 or kc == KEY_KP_1:
				c_idx = 0
			elif kc == KEY_2 or kc == KEY_KP_2:
				c_idx = 1
			elif kc == KEY_3 or kc == KEY_KP_3:
				c_idx = 2
			if c_idx >= 0 and c_idx < _active_choice_buttons.size():
				var cbtn: Button = _active_choice_buttons[c_idx]
				if is_instance_valid(cbtn) and not cbtn.disabled:
					cbtn.pressed.emit()
					get_viewport().set_input_as_handled()


func _on_scroll_gui_input(ev: InputEvent) -> void:
	if _backlog_panel != null and _backlog_panel.visible:
		return
	if InputRouter.current_mode == InputRouter.MODE_MODAL_MENU:
		return
	if ev is InputEventMouseButton:
		var mb: InputEventMouseButton = ev as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and InputRouter.can_advance_dialogue():
			_on_advance_input()


func _set_scroll_chrome_visible(vis: bool) -> void:
	_scroll_panel.visible = vis
	_roller_left.visible = vis
	_roller_right.visible = vis
	_speaker_plaque.visible = vis
	if _util_bar != null:
		_util_bar.visible = vis
	if not vis and _backlog_panel != null:
		_backlog_panel.visible = false


func _apply_scroll_geometry(choice_mode: bool, spk_dock_right: bool) -> void:
	if choice_mode:
		_scroll_panel.offset_top = -436.0
		_scroll_panel.offset_bottom = -46.0
		_roller_left.offset_top = -492.0
		_roller_left.offset_bottom = -6.0
		_roller_right.offset_top = -492.0
		_roller_right.offset_bottom = -6.0
		_speaker_plaque.offset_top = -466.0
		_speaker_plaque.offset_bottom = -404.0
	else:
		_scroll_panel.offset_top = -328.0
		_scroll_panel.offset_bottom = -54.0
		_roller_left.offset_top = -384.0
		_roller_left.offset_bottom = -12.0
		_roller_right.offset_top = -384.0
		_roller_right.offset_bottom = -12.0
		_speaker_plaque.offset_top = -358.0
		_speaker_plaque.offset_bottom = -296.0

	if spk_dock_right:
		_speaker_plaque.offset_left = 418.0
		_speaker_plaque.offset_right = 798.0
	else:
		_speaker_plaque.offset_left = -798.0
		_speaker_plaque.offset_right = -418.0


func _build_cg_overlay() -> void:
	_cg_root = Control.new()
	_cg_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cg_root.visible = false
	add_child(_cg_root)

	var layer_paths: Array[String] = [
		"res://assets/cg/cg_ch01_layer0_sky.png",
		"res://assets/cg/cg_ch01_layer1_temple.png",
		"res://assets/cg/cg_ch01_layer2_aura.png",
		"res://assets/cg/cg_ch01_layer3_rain_sword.png",
	]
	for p: String in layer_paths:
		var tr_node: TextureRect = TextureRect.new()
		tr_node.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr_node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr_node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr_node.texture = _load_ui_tex(p)
		tr_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cg_root.add_child(tr_node)
		_cg_layers.append(tr_node)

	_cg_caption_box = PanelContainer.new()
	_cg_caption_box.anchor_left = 0.5
	_cg_caption_box.anchor_right = 0.5
	_cg_caption_box.anchor_top = 1.0
	_cg_caption_box.anchor_bottom = 1.0
	_cg_caption_box.offset_left = -560.0
	_cg_caption_box.offset_right = 560.0
	_cg_caption_box.offset_top = -175.0
	_cg_caption_box.offset_bottom = -42.0
	_cg_caption_box.add_theme_stylebox_override("panel", UIThemeBuilder.make_ebony_box(Color(0.09, 0.08, 0.08, 0.88), UIThemeBuilder.COL_BRONZE_GOLD, 2, 6))
	_cg_root.add_child(_cg_caption_box)

	var cvb: VBoxContainer = VBoxContainer.new()
	cvb.alignment = BoxContainer.ALIGNMENT_CENTER
	cvb.add_theme_constant_override("separation", 8)
	_cg_caption_box.add_child(cvb)

	_cg_title_lbl = Label.new()
	_cg_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cg_title_lbl.add_theme_font_size_override("font_size", UIThemeBuilder.FS_HEADER)
	_cg_title_lbl.add_theme_color_override("font_color", UIThemeBuilder.COL_BRONZE_GOLD)
	cvb.add_child(_cg_title_lbl)

	_cg_caption_lbl = Label.new()
	_cg_caption_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cg_caption_lbl.add_theme_font_size_override("font_size", 20)
	cvb.add_child(_cg_caption_lbl)

	_cg_root.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton:
			var mb: InputEventMouseButton = ev as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and InputRouter.can_advance_dialogue():
				_dismiss_cg_step()
	)


func _process(delta: float) -> void:
	if not visible:
		return

	if _cue_timer > 0.0:
		_cue_timer = maxf(0.0, _cue_timer - delta)
		if _stage_rain_canvas != null and _stage_rain_canvas.visible:
			_stage_rain_canvas.queue_redraw()

	if _stage_rain_canvas != null and _stage_rain_canvas.visible and not SaveManager.reduced_motion:
		_stage_fx_clock += delta
		_stage_rain_canvas.queue_redraw()

	if _cg_active and not SaveManager.reduced_motion:
		_cg_anim_time += delta
		var wave: float = sin(_cg_anim_time * 1.4)
		if _cg_layers.size() >= 4:
			_cg_layers[1].scale = Vector2(1.02, 1.02)
			_cg_layers[1].position = Vector2(-12.0 + wave * 6.0, -8.0)
			_cg_layers[2].modulate.a = 0.65 + 0.35 * sin(_cg_anim_time * 2.6)
			_cg_layers[3].position = Vector2(wave * -10.0, 0.0)

	# 暂停演剧计时（回看记录展开或叠加打开设置弹窗时）
	var stage_paused: bool = (_backlog_panel != null and _backlog_panel.visible) or InputRouter.current_mode == InputRouter.MODE_MODAL_MENU
	if not stage_paused and not _cg_active and not _choices_box.visible:
		if _type_active:
			_type_elapsed += minf(delta, 0.06)
			if _type_elapsed >= _type_total:
				_finish_typewriter()
			else:
				_body_lbl.visible_characters = clampi(
					int(floor((_type_elapsed / maxf(0.01, _type_total)) * float(_type_full_chars))),
					1,
					_type_full_chars
				)
		elif _auto_play_enabled and InputRouter.can_advance_dialogue():
			_auto_play_timer += minf(delta, 0.06)
			if _auto_play_timer >= 1.65:
				_auto_play_timer = 0.0
				_advance_line()

	# 已读文本支持长按 Ctrl 快进（仍受防连点锁保护）
	if not stage_paused and not _cg_active and _is_already_read and not _choices_box.visible and Input.is_key_pressed(KEY_CTRL) and InputRouter.can_advance_dialogue():
		_ctrl_ff_accum += delta
		if _ctrl_ff_accum >= 0.14:
			_ctrl_ff_accum = 0.0
			_finish_typewriter()
			_advance_line()


func start_dialogue(dialogue_id: String, force_replay: bool = false) -> void:
	var ddef: Dictionary = DataDB.get_dialogue(dialogue_id)
	if ddef.is_empty():
		return

	var already_read: bool = CampaignState.read_dialogues.has(dialogue_id)
	var can_skip_retry: bool = bool(ddef.get("skippable_on_retry", false)) or dialogue_id == "dlg_ch01_wolf_king_intro"
	# 首领战与标注可跳过重开对话自动跳过已读战前重复台词（14-narrative-design.md 第 6 节）
	if already_read and not force_replay and can_skip_retry:
		_run_action_list(ddef.get("on_finish_actions", []) as Array)
		dialogue_finished.emit(dialogue_id)
		return

	_active_dialogue_id = dialogue_id
	_active_dialogue = ddef
	_line_index = 0
	_is_already_read = already_read
	_is_replay_dialogue = force_replay and already_read
	_active_cue_kind = ""
	_cue_timer = 0.0

	_set_sibling_hud_suppressed(true)
	NotifyHub.set_narrative_exclusive(true)
	InputRouter.set_mode(InputRouter.MODE_DIALOGUE)
	visible = true

	_active_backdrop_kind = _resolve_stage_backdrop_kind(dialogue_id)
	var bg_tex_path: String = ""
	match _active_backdrop_kind:
		"temple":
			bg_tex_path = "res://assets/ui/frames/narrative_roller_temple_backdrop.png"
		"tingyu_rain":
			bg_tex_path = "res://assets/ui/frames/narrative_backdrop_tingyu_rain.png"
		"bamboo_ambush":
			bg_tex_path = "res://assets/ui/frames/narrative_backdrop_bamboo_ambush.png"
	var bg_tex: Texture2D = _load_ui_tex(bg_tex_path) if bg_tex_path != "" else null
	_stage_backdrop.texture = bg_tex
	var use_bg: bool = (bg_tex != null)
	_stage_backdrop.visible = use_bg
	_stage_rain_canvas.visible = use_bg
	if use_bg:
		_stage_rain_canvas.queue_redraw()

	var cg_id: String = str(ddef.get("trigger_cg_id", ""))
	if cg_id != "" and (force_replay or not CampaignState.unlocked_cgs.has(cg_id)):
		if not CampaignState.unlocked_cgs.has(cg_id):
			CampaignState.unlocked_cgs.append(cg_id)
		_show_cg_card(cg_id, false)
		return

	_cg_active = false
	_cg_root.visible = false
	_set_scroll_chrome_visible(true)
	_render_current_line()


func play_standalone_cg(cg_id: String) -> void:
	_set_sibling_hud_suppressed(true)
	NotifyHub.set_narrative_exclusive(true)
	InputRouter.set_mode(InputRouter.MODE_CUTSCENE_CG)
	visible = true
	_stage_backdrop.visible = false
	_stage_rain_canvas.visible = false
	_set_scroll_chrome_visible(false)
	_left_portrait.texture = null
	_right_portrait.texture = null
	_show_cg_card(cg_id, true)


func _show_cg_card(cg_id: String, standalone: bool) -> void:
	_cg_active = true
	_cg_standalone_only = standalone
	_cg_anim_time = 0.0
	var cg_def: Dictionary = DataDB.cg_gallery.get(cg_id, {}) as Dictionary
	_cg_title_lbl.text = DataDB.loc(str(cg_def.get("title_key", "CG_CH01_TEMPLE_TITLE")))
	_cg_caption_lbl.text = DataDB.loc(str(cg_def.get("caption_key", "CG_CH01_TEMPLE_CAPTION"))) + "\n\n【按 Enter 或左键点击继续】"
	_cg_root.visible = true
	_set_scroll_chrome_visible(false)
	InputRouter.trigger_dialogue_lock()


func _dismiss_cg_step() -> void:
	_cg_active = false
	_cg_root.visible = false
	if _cg_standalone_only:
		_close_stage()
		return
	InputRouter.set_mode(InputRouter.MODE_DIALOGUE)
	_set_scroll_chrome_visible(true)
	_render_current_line()


func _on_advance_input() -> void:
	if not visible or not InputRouter.can_advance_dialogue():
		return
	if InputRouter.current_mode == InputRouter.MODE_MODAL_MENU:
		return
	if _backlog_panel != null and _backlog_panel.visible:
		_backlog_panel.visible = false
		return
	if _cg_active:
		_dismiss_cg_step()
		return
	if _choices_box.visible:
		# 抉择分支阶段必须由玩家主动点选或按 1~3 择定道心选项，严禁盲按 Enter 误选！
		return
	_finish_typewriter()
	_auto_play_timer = 0.0
	_advance_line()


func _advance_line() -> void:
	var lines: Array = _active_dialogue.get("lines", []) as Array
	_line_index += 1
	if audio_director != null:
		audio_director.play_sfx("sfx_ui_page_turn", AudioDirector.TIER_B, true)
	if _line_index < lines.size():
		_render_current_line()
		return

	# 台词播完：检查是否有问道抉择项
	var choices: Array = _active_dialogue.get("choices", []) as Array
	if not choices.is_empty():
		_present_choices(choices)
		return

	_finish_current_dialogue()


func _format_speaker_title(spk_key: String) -> String:
	var base_name: String = DataDB.loc(spk_key)
	match spk_key:
		"CHAR_PEI_NAME":
			var p_title: String = DataDB.loc("CHAR_PEI_TITLE").split(" · ")[0].replace("宗", "")
			return "%s · %s" % [base_name, p_title]
		"CHAR_SHEN_NAME":
			var s_title: String = DataDB.loc("CHAR_SHEN_TITLE").split(" · ")[0]
			return "%s · %s" % [base_name, s_title]
		"CHAR_GU_NAME":
			var g_title: String = DataDB.loc("CHAR_GU_TITLE").split(" · ")[0]
			return "%s · %s" % [base_name, g_title]
		"BOSS_WOLF_KING_NAME":
			var b_title: String = DataDB.loc("BOSS_WOLF_KING_TITLE").split(" · ")[0]
			return "%s · %s" % [base_name, b_title]
	return base_name


func _wrap_scroll_lines(raw_text: String, max_chars: int = 34) -> String:
	var clean_t: String = raw_text.replace("\n", "")
	var total_len: int = clean_t.length()
	if total_len <= max_chars:
		return clean_t
	# 优先在靠近中段的中文标点处优雅断为两行（严格 <= 2 行且每行 <= max_chars）
	var puncts: String = "，。？！；：、"
	var best_idx: int = -1
	var target_mid: int = mini(max_chars, int(ceil(float(total_len) * 0.52)))
	var min_idx: int = maxi(8, target_mid - 12)
	if total_len <= max_chars * 2:
		min_idx = maxi(min_idx, total_len - max_chars)
	var max_search: int = mini(total_len - 4, max_chars)
	for i: int in range(maxi(0, min_idx - 1), max_search):
		var split_at: int = i + 1
		if split_at <= max_chars and (total_len > max_chars * 2 or (total_len - split_at) <= max_chars):
			if puncts.contains(clean_t.substr(i, 1)):
				best_idx = split_at
	if best_idx < 0:
		var mid_fb: int = int(ceil(float(total_len) * 0.5))
		if total_len <= max_chars * 2:
			best_idx = clampi(mid_fb, total_len - max_chars, max_chars)
		else:
			best_idx = mini(max_chars, mid_fb)
	return clean_t.substr(0, best_idx) + "\n" + clean_t.substr(best_idx)


func _trigger_stage_cue(cue_kind: String) -> void:
	_active_cue_kind = cue_kind
	if cue_kind == "":
		_cue_timer = 0.0
		return
	_cue_duration = 0.52 if cue_kind == "sword_box_hum" else 0.38
	_cue_timer = 0.0 if SaveManager.reduced_motion else _cue_duration
	if audio_director != null:
		match cue_kind:
			"thunder_flash":
				audio_director.play_sfx("sfx_ward_break_thunder", AudioDirector.TIER_B, true)
			"sword_box_hum":
				audio_director.play_sfx("sfx_stele_activate", AudioDirector.TIER_B, true)
			"sword_clash":
				audio_director.play_sfx("sfx_interrupt_shatter", AudioDirector.TIER_B, true)
			"kill_intent", "crimson_cough":
				audio_director.play_sfx("sfx_skill_cast_seal", AudioDirector.TIER_C, true)
	if _stage_rain_canvas != null and _stage_rain_canvas.visible:
		_stage_rain_canvas.queue_redraw()


func _render_current_line() -> void:
	var lines: Array = _active_dialogue.get("lines", []) as Array
	if _line_index < 0 or _line_index >= lines.size():
		return
	var ln: Dictionary = lines[_line_index] as Dictionary
	_choices_box.visible = false
	_body_lbl.visible = true

	var spk_key: String = str(ln.get("speaker_key", ""))
	var lp_id: String = str(ln.get("left_portrait", ""))
	var lp_ex: String = str(ln.get("left_expr", "calm"))
	var rp_id: String = str(ln.get("right_portrait", ""))
	var rp_ex: String = str(ln.get("right_expr", "calm"))
	var cue_s: String = str(ln.get("stage_cue", ""))

	_left_portrait.texture = _load_portrait(lp_id, lp_ex)
	_right_portrait.texture = _load_portrait(rp_id, rp_ex)

	var spk_is_left: bool = _matches_speaker(spk_key, lp_id)
	var spk_is_right: bool = _matches_speaker(spk_key, rp_id)
	if cue_s == "kill_intent" and rp_id == "rogue_assassin" and not spk_is_left:
		spk_is_right = true
	var dock_right: bool = spk_is_right and not spk_is_left

	_apply_scroll_geometry(false, dock_right)
	var formatted_spk: String = _format_speaker_title(spk_key)
	var wrapped_body: String = _wrap_scroll_lines(DataDB.loc(str(ln.get("text_key", ""))), 34)
	_speaker_lbl.text = formatted_spk
	_body_lbl.text = wrapped_body
	_body_lbl.visible_characters = -1
	_type_full_chars = wrapped_body.length()
	_type_elapsed = 0.0
	_auto_play_timer = 0.0
	if SaveManager.reduced_motion or _type_full_chars <= 2:
		_type_active = false
		_type_total = 0.0
	else:
		_type_active = true
		_type_total = clampf(float(_type_full_chars) / 72.0, 0.20, 0.55)

	_backlog_entries.append({"speaker": formatted_spk, "text": wrapped_body})
	if _backlog_entries.size() > 60:
		_backlog_entries.pop_front()

	_hint_lbl.text = tr("UI_BTN_ENTER_CONTINUE") + ("  |  按住 Ctrl 快进已读" if _is_already_read else "")

	# 当前说话方明亮微抬，聆听方温和保留工笔面部与衣纹层次（对齐 master_c_temple_stage.png）
	var lift_l: float = -8.0 if (spk_is_left and not SaveManager.reduced_motion) else 0.0
	var lift_r: float = -8.0 if (spk_is_right and not SaveManager.reduced_motion) else 0.0
	_left_portrait.offset_top = -960.0 + lift_l
	_left_portrait.offset_bottom = lift_l
	_right_portrait.offset_top = -960.0 + lift_r
	_right_portrait.offset_bottom = lift_r

	_left_portrait.modulate = Color.WHITE if (spk_is_left or rp_id == "") else Color(0.62, 0.62, 0.66, 0.96)
	_right_portrait.modulate = Color.WHITE if spk_is_right else Color(0.62, 0.62, 0.66, 0.96)
	_trigger_stage_cue(cue_s)


func _present_choices(choices: Array) -> void:
	for ch: Node in _choices_box.get_children():
		ch.queue_free()
	_active_choice_buttons.clear()
	_finish_typewriter()
	_choices_box.visible = true
	var spk_right_now: bool = _speaker_plaque.offset_left > 0.0
	_apply_scroll_geometry(true, spk_right_now)
	_hint_lbl.text = "请审慎择定道心去向（鼠标左键或按 1~3 择定）"
	InputRouter.trigger_dialogue_lock()

	var choice_num: int = 0
	for raw_c: Variant in choices:
		if not (raw_c is Dictionary):
			continue
		choice_num += 1
		var cdict: Dictionary = raw_c as Dictionary
		var btn: Button = Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.button_mask = MOUSE_BUTTON_MASK_LEFT
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var title_s: String = DataDB.loc(str(cdict.get("label_key", "")))
		var desc_s: String = DataDB.loc(str(cdict.get("desc_key", "")))
		btn.text = "◆ [%d] %s\n   %s" % [choice_num, title_s, desc_s]
		btn.add_theme_font_size_override("font_size", 18)
		btn.add_theme_color_override("font_color", UIThemeBuilder.COL_XUAN_WARM)
		btn.add_theme_color_override("font_hover_color", UIThemeBuilder.COL_BRONZE_GOLD)
		var sb_norm: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color("#231E1A"), UIThemeBuilder.COL_BRONZE_DIM, 2, 4)
		sb_norm.content_margin_left = 18.0
		sb_norm.content_margin_right = 18.0
		sb_norm.content_margin_top = 8.0
		sb_norm.content_margin_bottom = 8.0
		var sb_hov: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color("#332B23"), UIThemeBuilder.COL_BRONZE_GOLD, 2, 4)
		sb_hov.content_margin_left = 18.0
		sb_hov.content_margin_right = 18.0
		sb_hov.content_margin_top = 8.0
		sb_hov.content_margin_bottom = 8.0
		btn.add_theme_stylebox_override("normal", sb_norm)
		btn.add_theme_stylebox_override("hover", sb_hov)
		btn.add_theme_stylebox_override("pressed", sb_hov)

		var acts: Array = cdict.get("actions", []) as Array
		btn.pressed.connect(func() -> void:
			if not InputRouter.can_advance_dialogue():
				return
			if audio_director != null:
				audio_director.play_sfx("sfx_ui_seal_stamp", AudioDirector.TIER_A, true)
			_finish_current_dialogue(acts)
		)
		_choices_box.add_child(btn)
		_active_choice_buttons.append(btn)


func _is_action_allowed_on_replay(act: Dictionary) -> bool:
	if not _is_replay_dialogue:
		return true
	var atype: String = str(act.get("type", ""))
	if atype in ["add_item", "add_bond", "add_stones", "add_rep", "stamp_seal", "advance_realm", "recruit"]:
		return false
	return true


func _finish_current_dialogue(choice_actions: Array = []) -> void:
	var finished_id: String = _active_dialogue_id
	CampaignState.read_dialogues[finished_id] = true
	var base_actions: Array = _active_dialogue.get("on_finish_actions", []) as Array
	var chained_dlg: String = ""
	var pending_actions: Array[Dictionary] = []

	for raw_a: Variant in base_actions:
		if raw_a is Dictionary:
			var a: Dictionary = raw_a as Dictionary
			if str(a.get("type", "")) == "play_dialogue":
				chained_dlg = str(a.get("id", ""))
			elif _is_action_allowed_on_replay(a):
				pending_actions.append(a)

	for raw_ca: Variant in choice_actions:
		if raw_ca is Dictionary:
			var ca: Dictionary = raw_ca as Dictionary
			if str(ca.get("type", "")) == "play_dialogue":
				chained_dlg = str(ca.get("id", ""))
			elif _is_action_allowed_on_replay(ca):
				pending_actions.append(ca)

	if chained_dlg != "":
		for act_c: Dictionary in pending_actions:
			dialogue_action_triggered.emit(act_c)
		dialogue_finished.emit(finished_id)
		start_dialogue(chained_dlg, false)
		return

	_close_stage()
	for act_f: Dictionary in pending_actions:
		dialogue_action_triggered.emit(act_f)
	dialogue_finished.emit(finished_id)


func _run_action_list(actions: Array) -> void:
	for raw_a: Variant in actions:
		if raw_a is Dictionary:
			dialogue_action_triggered.emit(raw_a as Dictionary)


func _close_stage() -> void:
	visible = false
	_cg_active = false
	_active_cue_kind = ""
	_cue_timer = 0.0
	_type_active = false
	_auto_play_timer = 0.0
	_active_choice_buttons.clear()
	if _backlog_panel != null:
		_backlog_panel.visible = false
	_cg_root.visible = false
	_stage_backdrop.visible = false
	_stage_rain_canvas.visible = false
	_choices_box.visible = false
	_set_sibling_hud_suppressed(false)
	NotifyHub.set_narrative_exclusive(false)
	InputRouter.set_mode(InputRouter.MODE_WORLD_COMBAT)


func _matches_speaker(speaker_key: String, portrait_id: String) -> bool:
	if portrait_id == "":
		return false
	if speaker_key == "CHAR_GU_NAME" and portrait_id == "gu_changqing":
		return true
	if speaker_key == "CHAR_SHEN_NAME" and portrait_id == "shen_qinghe":
		return true
	if speaker_key == "CHAR_PEI_NAME" and portrait_id == "pei_zhao":
		return true
	if speaker_key == "BOSS_WOLF_KING_NAME" and portrait_id == "mist_wolf_king":
		return true
	if speaker_key == "ENEMY_ROGUE_NAME" and (portrait_id == "rogue_assassin" or portrait_id == "npc_peddler"):
		return true
	if speaker_key == "NPC_ELDER_NAME" and portrait_id == "npc_elder":
		return true
	if speaker_key == "NPC_PEDDLER_NAME" and portrait_id == "npc_peddler":
		return true
	if speaker_key == "NPC_ZHOU_NAME" and portrait_id == "npc_steward_zhou":
		return true
	if speaker_key.begins_with("NPC_") and portrait_id.begins_with("npc_"):
		return true
	return false


func _load_portrait(pid: String, expr: String) -> Texture2D:
	if pid == "":
		return null
	var p1: String = "res://assets/portraits/%s_%s.png" % [pid, expr]
	var p2: String = "res://assets/portraits/%s_calm.png" % pid
	var target: String = p1 if ResourceLoader.exists(p1) else p2
	if _portrait_cache.has(target):
		return _portrait_cache[target] as Texture2D
	if ResourceLoader.exists(target):
		var tex: Texture2D = load(target) as Texture2D
		_portrait_cache[target] = tex
		return tex
	return null
