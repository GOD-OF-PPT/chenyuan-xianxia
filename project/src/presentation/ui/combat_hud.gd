class_name CombatHud
extends Control
## 第三层 1920×1080 魔兽现代团本人体工学 HUD × 宋明雕花乌木错金器物界面
## 严格对齐 docs/design/21-ui-ux-spec.md 第 3.1 节与闸门 3 靶心样片 master_b_cangmu_rtwp.png：
## - 底部居中雕花乌木错金快捷栏 + 左右祥云卷草侧翼 + 顶部奇门阵图匾额：[1~4] | [Q E R G] | [5 6] | [特技] | [Z]，金色扇形日晷 GCD/CD 转圈！
## - 左下小队框体（F1→F2→F3 无跳号）：左侧镶金方框工笔半身头像 + 阵位职责徽标 + 朱砂【气血】/青瓷蓝【真元】+ 最多3枚状态图标 + 原生 Mouseover 悬停施法！
## - 灵宠迷你控制条（严守至多 1 只出战灵宠）：[姿态] [Ctrl+1] [Ctrl+2] 实时冷却
## - 顶部居中首领乌木金边匾额（23px 标题 + 朱砂气血 + ❖木灵护罡 + 20px 高对比琥珀金/暗红危招读条）
## - 全组件锁死 >=16px 思源宋体字号下限与 FOCUS_NONE（杜绝 Space 误触任何按钮）。

signal open_casket_requested(tab_id: String)
signal open_map_requested()
signal open_save_modal_requested()
signal open_settings_requested()


class RadialCooldownOverlay extends Control:
	var ratio: float = 0.0
	var is_gcd_sweep: bool = false
	var ready_flash: float = 0.0

	func set_sweep(new_ratio: float, gcd_only: bool) -> void:
		if is_nan(new_ratio) or is_inf(new_ratio):
			new_ratio = 0.0
		var clamped: float = clampf(new_ratio, 0.0, 1.0)
		if absf(clamped - ratio) > 0.002 or is_gcd_sweep != gcd_only:
			var was_active: bool = ratio > 0.02
			ratio = clamped
			is_gcd_sweep = gcd_only
			if was_active and clamped <= 0.005:
				trigger_ready_gleam()
			queue_redraw()

	func trigger_ready_gleam() -> void:
		if SaveManager.reduced_motion:
			ready_flash = 0.0
			return
		ready_flash = 1.0
		queue_redraw()

	func step_gleam(dt: float) -> void:
		if ready_flash > 0.0:
			ready_flash = maxf(0.0, ready_flash - dt * 5.2)
			queue_redraw()

	func _ray_rect_point(center: Vector2, half: Vector2, angle: float) -> Vector2:
		var dir: Vector2 = Vector2(cos(angle), sin(angle))
		var tx: float = (half.x / absf(dir.x)) if absf(dir.x) > 0.0001 else 9999.0
		var ty: float = (half.y / absf(dir.y)) if absf(dir.y) > 0.0001 else 9999.0
		return center + dir * minf(tx, ty)

	func _draw() -> void:
		var sz: Vector2 = size
		if sz.x <= 2.0 or sz.y <= 2.0:
			return
		var center: Vector2 = sz * 0.5
		var half: Vector2 = sz * 0.5

		if ratio > 0.005:
			# 顺时针日晷扇形扫掠（自 12 点钟 -PI/2 起）
			var lead_ang: float = -PI * 0.5 + (1.0 - ratio) * TAU
			var end_ang: float = -PI * 0.5 + TAU
			var steps: int = maxi(6, int(ceil(ratio * 40.0)))

			var poly: PackedVector2Array = PackedVector2Array([center])
			var rim_pts: PackedVector2Array = PackedVector2Array()
			for i: int in range(steps + 1):
				var a: float = lerpf(lead_ang, end_ang, float(i) / float(steps))
				var pt: Vector2 = _ray_rect_point(center, half, a)
				poly.append(pt)
				rim_pts.append(pt)

			var shade_col: Color = Color(0.13, 0.09, 0.04, 0.56) if is_gcd_sweep else Color(0.07, 0.06, 0.05, 0.72)
			draw_colored_polygon(poly, shade_col)
			var gold_fan_col: Color = Color(0.90, 0.70, 0.28, 0.28 if is_gcd_sweep else 0.17)
			draw_colored_polygon(poly, gold_fan_col)

			if rim_pts.size() >= 2:
				draw_polyline(rim_pts, Color(0.92, 0.76, 0.42, 0.82), 1.8, true)

			var lead_pt: Vector2 = rim_pts[0]
			draw_line(center, lead_pt, Color(0.86, 0.66, 0.28, 0.52), 4.6, true)
			draw_line(center, lead_pt, UIThemeBuilder.COL_GILT_BRIGHT, 2.2, true)
			draw_circle(center, 2.6, UIThemeBuilder.COL_GILT_BRIGHT)

		if ready_flash > 0.01:
			draw_rect(Rect2(Vector2(1.0, 1.0), sz - Vector2(2.0, 2.0)), Color(0.99, 0.89, 0.56, ready_flash * 0.85), false, 2.4)


var combat_ctrl: RtwpCombatController = null

## 顶层首领框组件引用
var _boss_panel: PanelContainer
var _boss_title_lbl: Label
var _boss_hp_fill: ColorRect
var _boss_hp_lbl: Label
var _boss_ward_fill: ColorRect
var _boss_ward_lbl: Label
var _boss_status_row: HBoxContainer
var _boss_seal_badge: PanelContainer
var _boss_seal_sb: StyleBoxFlat
var _boss_seal_lbl: Label
var _boss_lockout_badge: PanelContainer
var _boss_lockout_lbl: Label
var _boss_debuff_badge: PanelContainer
var _boss_debuff_lbl: Label
var _boss_cast_box: PanelContainer
var _boss_cast_sb: StyleBoxFlat
var _boss_cast_fill: ColorRect
var _boss_cast_lbl: Label
var _tracked_boss: BattleActor = null

## 顶部居中普通锁定敌方精简目标框（非首领战且锁定活体敌人时显现）
var _target_panel: PanelContainer = null
var _target_title_lbl: Label = null
var _target_hp_fill: ColorRect = null
var _target_hp_lbl: Label = null
var _target_ward_wrap: PanelContainer = null
var _target_ward_fill: ColorRect = null
var _target_ward_lbl: Label = null
var _target_seal_lbl: Label = null
var _target_cast_box: PanelContainer = null
var _target_cast_fill: ColorRect = null
var _target_cast_lbl: Label = null

var _pause_banner: PanelContainer
var _status_buff_lbl: Label

var _party_box: VBoxContainer
var _party_cards: Array[Dictionary] = []

var _bottom_cluster: Control
var _formation_plaque: Button
var _dash_cd_pill: PanelContainer = null
var _dash_cd_lbl: Label = null
var _pet_bar: PanelContainer
var _pet_stance_btn: Button
var _pet_sk1_btn: Button
var _pet_sk2_btn: Button

var _quick_drawer: PanelContainer
var _drawer_vbox: VBoxContainer

var _slot_widgets: Dictionary = {}
var _attunement_wrap: PanelContainer
var _attunement_sb: StyleBoxFlat
var _attunement_fill: ColorRect
var _attunement_lbl: Label

var _player_cast_box: PanelContainer
var _player_cast_sb: StyleBoxFlat
var _player_cast_fill: ColorRect
var _player_cast_lbl: Label
var _player_cast_max_w: float = 364.0

var _top_right_zone_lbl: Label
var _stones_lbl: Label
var _top_right_hint_lbl: Label
var _top_right_menu_btns: Dictionary = {}
var _minimap_canvas: Control
var _mm_roads: Array[PackedVector2Array] = []
var _mm_buildings: Array[Rect2] = []
var _mm_steles: Array[Vector2] = []
var _mm_portals: Array[Vector2] = []
var _mm_npcs: Array[BattleActor] = []

var _interact_prompt_box: PanelContainer
var _interact_prompt_lbl: Label

var _skill_tooltip_panel: PanelContainer
var _skill_tooltip_title_lbl: Label
var _skill_tooltip_desc_lbl: Label
var _hovered_slot_code: String = ""
var _pending_tooltip_slot: String = ""
var _tooltip_delay_timer: float = 0.0
var _slot_press_timers: Dictionary = {}

var _box_select_rect: Rect2 = Rect2()
var _is_box_selecting: bool = false
var _hud_hovered: bool = false
var _fade_alpha: float = 1.0
var _ui_pulse_clock: float = 0.0

var _cutin_root: Control = null
var _cutin_tex: TextureRect = null
var _cutin_seal_box: PanelContainer = null
var _cutin_title_lbl: Label = null
var _cutin_sub_lbl: Label = null
var _cutin_timer: float = 0.0
var _cutin_duration: float = 0.95

var _tex_cache: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIThemeBuilder.bind_full_rect(self)
	theme = UIThemeBuilder.get_global_theme()

	_build_top_boss_bar()
	_build_top_target_frame()
	_build_top_right_cluster()
	_build_tactical_pause_watermark()
	_build_ultimate_cutin_banner()
	_build_party_frames()
	_build_bottom_action_bar()
	_build_interact_prompt()
	_build_skill_tooltip()

	CampaignState.party_updated.connect(refresh_static_bindings)
	CampaignState.inventory_updated.connect(refresh_static_bindings)
	CampaignState.spirit_stones_changed.connect(func(_v: int) -> void: refresh_static_bindings())
	CampaignState.formation_changed.connect(func(_f: String) -> void: refresh_static_bindings())
	InputRouter.quick_drawer_toggled.connect(toggle_quick_drawer)
	InputRouter.keybinds_updated.connect(refresh_static_bindings)


func _build_ultimate_cutin_banner() -> void:
	_cutin_root = Control.new()
	_cutin_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutin_root.anchor_left = 0.0
	_cutin_root.anchor_right = 0.0
	_cutin_root.offset_left = 20.0
	_cutin_root.offset_right = 584.0
	_cutin_root.offset_top = 52.0
	_cutin_root.offset_bottom = 178.0
	_cutin_root.z_index = 6
	_cutin_root.visible = false
	add_child(_cutin_root)

	var ink_bg: PanelContainer = PanelContainer.new()
	ink_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ink_bg.position = Vector2(0.0, 6.0)
	ink_bg.size = Vector2(560.0, 114.0)
	var bg_sb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.06, 0.07, 0.07, 0.90), Color("#C99E52"), 2, 5)
	ink_bg.add_theme_stylebox_override("panel", bg_sb)
	_cutin_root.add_child(ink_bg)

	_cutin_tex = TextureRect.new()
	_cutin_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cutin_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cutin_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_cutin_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutin_root.add_child(_cutin_tex)

	_cutin_seal_box = PanelContainer.new()
	_cutin_seal_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutin_seal_box.position = Vector2(12.0, 86.0)
	var sb_ci: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.08, 0.07, 0.06, 0.94), Color("#D6A85A"), 2, 4)
	sb_ci.content_margin_left = 12.0
	sb_ci.content_margin_right = 14.0
	sb_ci.content_margin_top = 3.0
	sb_ci.content_margin_bottom = 3.0
	_cutin_seal_box.add_theme_stylebox_override("panel", sb_ci)
	_cutin_root.add_child(_cutin_seal_box)

	var hb_ci: HBoxContainer = HBoxContainer.new()
	hb_ci.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb_ci.add_theme_constant_override("separation", 8)
	_cutin_seal_box.add_child(hb_ci)

	_cutin_title_lbl = Label.new()
	_cutin_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutin_title_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	_cutin_title_lbl.add_theme_font_size_override("font_size", 18)
	_cutin_title_lbl.add_theme_color_override("font_color", Color("#F5E2C4"))
	_cutin_title_lbl.add_theme_constant_override("outline_size", 3)
	_cutin_title_lbl.add_theme_color_override("font_outline_color", Color("#0B0908"))
	hb_ci.add_child(_cutin_title_lbl)

	_cutin_sub_lbl = Label.new()
	_cutin_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutin_sub_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cutin_sub_lbl.add_theme_font_override("font", UIThemeBuilder.get_regular_font())
	_cutin_sub_lbl.add_theme_font_size_override("font_size", 16)
	_cutin_sub_lbl.add_theme_color_override("font_color", Color("#94DFC6"))
	hb_ci.add_child(_cutin_sub_lbl)


func play_ultimate_cutin(banner_key: String, title_text: String, subtitle_text: String) -> void:
	if _cutin_root == null:
		return
	var tex_path: String = "res://assets/ui/frames/%s.png" % banner_key
	var tex: Texture2D = _load_tex(tex_path)
	if tex == null:
		return
	_cutin_tex.texture = tex
	_cutin_title_lbl.text = title_text
	_cutin_sub_lbl.text = subtitle_text
	_cutin_duration = 0.95 if SaveManager.reduced_motion else 1.45
	_cutin_timer = _cutin_duration
	_cutin_root.offset_left = 20.0
	_cutin_root.offset_right = 584.0
	_cutin_root.modulate.a = 1.0
	_cutin_root.visible = true


var _slot_reject_timers: Dictionary = {}


func _on_skill_slot_rejected(slot_code: String, _reason: String) -> void:
	if _slot_widgets.has(slot_code):
		_slot_reject_timers[slot_code] = 0.24


func bind_combat_controller(ctrl: RtwpCombatController) -> void:
	if combat_ctrl != ctrl:
		combat_ctrl = ctrl
		combat_ctrl.boss_combat_changed.connect(func(b: BattleActor) -> void:
			_tracked_boss = b
			_boss_panel.visible = (b != null and b.alive)
		)
		combat_ctrl.combat_hud_dirty.connect(refresh_static_bindings)
		if combat_ctrl.has_signal("ultimate_cutin_triggered"):
			combat_ctrl.connect("ultimate_cutin_triggered", play_ultimate_cutin)
		if combat_ctrl.has_signal("skill_slot_rejected"):
			combat_ctrl.connect("skill_slot_rejected", _on_skill_slot_rejected)
	refresh_static_bindings()


func set_minimap_zone_geometry(
	roads: Array[PackedVector2Array],
	buildings: Array[Rect2],
	steles: Array[Vector2],
	portals: Array[Vector2],
	npcs: Array[BattleActor]
) -> void:
	_mm_roads = roads
	_mm_buildings = buildings
	_mm_steles = steles
	_mm_portals = portals
	_mm_npcs = npcs
	if _minimap_canvas != null:
		_minimap_canvas.queue_redraw()


func set_box_selection_visual(active: bool, rect: Rect2) -> void:
	_is_box_selecting = active
	_box_select_rect = rect
	queue_redraw()


func set_interact_prompt(prompt_text: String, screen_anchor: Vector2 = Vector2(-1.0, -1.0), place_below: bool = false) -> void:
	if prompt_text == "":
		_interact_prompt_box.visible = false
		return
	_interact_prompt_lbl.text = "  " + prompt_text + "  "
	_interact_prompt_box.visible = true
	var vp_size: Vector2 = get_viewport_rect().size
	var box_w: float = maxf(230.0, _interact_prompt_box.get_combined_minimum_size().x)
	var box_h: float = 40.0
	if screen_anchor.x >= 0.0 and screen_anchor.y >= 0.0:
		var px: float = clampf(screen_anchor.x - box_w * 0.5, 24.0, maxf(24.0, vp_size.x - box_w - 24.0))
		var raw_py: float = (screen_anchor.y + 10.0) if place_below else (screen_anchor.y - box_h - 14.0)
		var py: float = clampf(raw_py, 28.0, maxf(28.0, vp_size.y - 210.0))
		_interact_prompt_box.anchor_left = 0.0
		_interact_prompt_box.anchor_right = 0.0
		_interact_prompt_box.offset_left = px
		_interact_prompt_box.offset_right = px + box_w
		_interact_prompt_box.offset_top = py
		_interact_prompt_box.offset_bottom = py + box_h
	else:
		_interact_prompt_box.anchor_left = 0.5
		_interact_prompt_box.anchor_right = 0.5
		_interact_prompt_box.offset_left = -box_w * 0.5
		_interact_prompt_box.offset_right = box_w * 0.5
		_interact_prompt_box.offset_top = 728.0
		_interact_prompt_box.offset_bottom = 768.0


func is_quick_drawer_open() -> bool:
	return _quick_drawer != null and _quick_drawer.visible


func toggle_quick_drawer() -> void:
	_quick_drawer.visible = not _quick_drawer.visible
	if _quick_drawer.visible:
		_rebuild_quick_drawer()


## ==================== 1. 顶部居中首领雕花乌木错金匾额 ====================
func _build_top_boss_bar() -> void:
	_boss_panel = PanelContainer.new()
	_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.anchor_left = 0.5
	_boss_panel.anchor_right = 0.5
	_boss_panel.offset_left = -326.0
	_boss_panel.offset_right = 326.0
	_boss_panel.offset_top = 12.0
	_boss_panel.offset_bottom = 188.0
	var boss_sb: StyleBox = UIThemeBuilder.make_texture_or_ebony_box(
		"res://assets/ui/frames/hud_boss_plaque_bg.png",
		48, 16, 48, 18,
		UIThemeBuilder.COL_BOSS_EBONY,
		Color("#D6A244"),
		2, 6
	)
	boss_sb.content_margin_left = 36.0
	boss_sb.content_margin_right = 36.0
	boss_sb.content_margin_top = 13.0
	boss_sb.content_margin_bottom = 15.0
	_boss_panel.add_theme_stylebox_override("panel", boss_sb)
	_boss_panel.visible = false
	add_child(_boss_panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 5)
	_boss_panel.add_child(vb)

	_boss_title_lbl = Label.new()
	_boss_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_title_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	_boss_title_lbl.add_theme_font_size_override("font_size", 22)
	_boss_title_lbl.add_theme_color_override("font_color", Color("#F2E8D5"))
	_boss_title_lbl.add_theme_constant_override("outline_size", 3)
	_boss_title_lbl.add_theme_color_override("font_outline_color", Color("#0D0B0A"))
	vb.add_child(_boss_title_lbl)

	# 朱砂气血条 (#B03A2E)
	var hp_info: Dictionary = _make_framed_bar_row(580.0, 26.0, Color("#24100E"), Color("#8A6842"), 1, 16, true)
	var hp_wrap: PanelContainer = hp_info["panel"] as PanelContainer
	_boss_hp_fill = hp_info["fill"] as ColorRect
	_boss_hp_fill.color = UIThemeBuilder.COL_HP_VERMILION
	_boss_hp_lbl = hp_info["label"] as Label
	vb.add_child(hp_wrap)

	# ❖木灵护体灵罡条 (#3E7B67)
	var ward_info: Dictionary = _make_framed_bar_row(580.0, 24.0, Color("#101E19"), Color("#5A7A6B"), 1, 16, true)
	var ward_wrap: PanelContainer = ward_info["panel"] as PanelContainer
	_boss_ward_fill = ward_info["fill"] as ColorRect
	_boss_ward_fill.color = UIThemeBuilder.COL_JADE_GREEN
	_boss_ward_lbl = ward_info["label"] as Label
	vb.add_child(ward_wrap)

	# 五行母印（含倒计时）+ 破功封脉 + 异常状态徽章行（零新增常驻入口，按需显现）
	_boss_status_row = HBoxContainer.new()
	_boss_status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_status_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_boss_status_row.add_theme_constant_override("separation", 10)
	_boss_status_row.visible = false
	vb.add_child(_boss_status_row)

	_boss_seal_badge = PanelContainer.new()
	_boss_seal_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_seal_sb = StyleBoxFlat.new()
	_boss_seal_sb.bg_color = Color(0.11, 0.09, 0.08, 0.92)
	_boss_seal_sb.border_color = UIThemeBuilder.COL_BRONZE_GOLD
	_boss_seal_sb.set_border_width_all(2)
	_boss_seal_sb.set_corner_radius_all(4)
	_boss_seal_sb.content_margin_left = 10.0
	_boss_seal_sb.content_margin_right = 10.0
	_boss_seal_sb.content_margin_top = 2.0
	_boss_seal_sb.content_margin_bottom = 2.0
	_boss_seal_badge.add_theme_stylebox_override("panel", _boss_seal_sb)
	_boss_seal_lbl = Label.new()
	_boss_seal_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_seal_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	_boss_seal_lbl.add_theme_font_size_override("font_size", 16)
	_boss_seal_lbl.add_theme_constant_override("outline_size", 3)
	_boss_seal_lbl.add_theme_color_override("font_outline_color", Color("#0E0B09"))
	_boss_seal_badge.add_child(_boss_seal_lbl)
	_boss_seal_badge.visible = false
	_boss_status_row.add_child(_boss_seal_badge)

	_boss_lockout_badge = PanelContainer.new()
	_boss_lockout_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lk_sb: StyleBoxFlat = StyleBoxFlat.new()
	lk_sb.bg_color = Color(0.16, 0.12, 0.06, 0.94)
	lk_sb.border_color = UIThemeBuilder.COL_BRONZE_GOLD
	lk_sb.set_border_width_all(2)
	lk_sb.set_corner_radius_all(4)
	lk_sb.content_margin_left = 10.0
	lk_sb.content_margin_right = 10.0
	lk_sb.content_margin_top = 2.0
	lk_sb.content_margin_bottom = 2.0
	_boss_lockout_badge.add_theme_stylebox_override("panel", lk_sb)
	_boss_lockout_lbl = Label.new()
	_boss_lockout_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_lockout_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	_boss_lockout_lbl.add_theme_font_size_override("font_size", 16)
	_boss_lockout_lbl.add_theme_color_override("font_color", UIThemeBuilder.COL_GILT_BRIGHT)
	_boss_lockout_lbl.add_theme_constant_override("outline_size", 3)
	_boss_lockout_lbl.add_theme_color_override("font_outline_color", Color("#0E0B09"))
	_boss_lockout_badge.add_child(_boss_lockout_lbl)
	_boss_lockout_badge.visible = false
	_boss_status_row.add_child(_boss_lockout_badge)

	_boss_debuff_badge = PanelContainer.new()
	_boss_debuff_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var db_sb: StyleBoxFlat = StyleBoxFlat.new()
	db_sb.bg_color = Color(0.14, 0.10, 0.14, 0.90)
	db_sb.border_color = Color("#B580D8")
	db_sb.set_border_width_all(1)
	db_sb.set_corner_radius_all(4)
	db_sb.content_margin_left = 9.0
	db_sb.content_margin_right = 9.0
	db_sb.content_margin_top = 2.0
	db_sb.content_margin_bottom = 2.0
	_boss_debuff_badge.add_theme_stylebox_override("panel", db_sb)
	_boss_debuff_lbl = Label.new()
	_boss_debuff_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_debuff_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	_boss_debuff_lbl.add_theme_font_size_override("font_size", 16)
	_boss_debuff_lbl.add_theme_color_override("font_color", Color("#F0D9B5"))
	_boss_debuff_lbl.add_theme_constant_override("outline_size", 2)
	_boss_debuff_lbl.add_theme_color_override("font_outline_color", Color("#0E0B09"))
	_boss_debuff_badge.add_child(_boss_debuff_lbl)
	_boss_debuff_badge.visible = false
	_boss_status_row.add_child(_boss_debuff_badge)

	# 琥珀金 (#D6A244) 可打断 vs 暗红 (#8E2822) 锁链危招 30px 大读条
	var cast_info: Dictionary = _make_framed_bar_row(580.0, 30.0, Color("#22190E"), Color("#F5D580"), 2, 18, true)
	_boss_cast_box = cast_info["panel"] as PanelContainer
	_boss_cast_sb = cast_info["stylebox"] as StyleBoxFlat
	_boss_cast_fill = cast_info["fill"] as ColorRect
	_boss_cast_lbl = cast_info["label"] as Label
	_boss_cast_lbl.add_theme_color_override("font_color", Color("#FFF8EA"))
	_boss_cast_lbl.add_theme_constant_override("outline_size", 3)
	_boss_cast_lbl.add_theme_color_override("font_outline_color", Color("#140E09"))
	_boss_cast_box.visible = false
	vb.add_child(_boss_cast_box)


func _make_framed_bar_row(
	w: float,
	h: float,
	trough_col: Color,
	border_col: Color,
	border_w: int,
	font_sz: int,
	use_bold: bool
) -> Dictionary:
	var pnl: PanelContainer = PanelContainer.new()
	pnl.custom_minimum_size = Vector2(w, h)
	pnl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = trough_col
	sb.border_color = border_col
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = float(border_w)
	sb.content_margin_right = float(border_w)
	sb.content_margin_top = float(border_w)
	sb.content_margin_bottom = float(border_w)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	sb.shadow_size = 2
	pnl.add_theme_stylebox_override("panel", sb)

	var inner_w: float = w - float(border_w * 2)
	var inner_h: float = h - float(border_w * 2)
	var inner: Control = Control.new()
	inner.custom_minimum_size = Vector2(inner_w, inner_h)
	inner.clip_contents = false
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pnl.add_child(inner)

	var fill: ColorRect = ColorRect.new()
	fill.position = Vector2.ZERO
	fill.size = Vector2(inner_w, inner_h)
	fill.clip_contents = true
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(fill)

	# 器物釉面高光倒角与底沿沉影（随 fill.size.x 自动裁切，赋予漆器玉槽质感）
	var sheen_top: ColorRect = ColorRect.new()
	sheen_top.anchor_left = 0.0
	sheen_top.anchor_right = 1.0
	sheen_top.offset_left = 0.0
	sheen_top.offset_right = 0.0
	sheen_top.offset_top = 0.0
	sheen_top.offset_bottom = maxf(3.0, roundf(inner_h * 0.36))
	sheen_top.color = Color(1.0, 0.96, 0.88, 0.19)
	sheen_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.add_child(sheen_top)

	var shade_bot: ColorRect = ColorRect.new()
	shade_bot.anchor_left = 0.0
	shade_bot.anchor_right = 1.0
	shade_bot.anchor_top = 1.0
	shade_bot.anchor_bottom = 1.0
	shade_bot.offset_left = 0.0
	shade_bot.offset_right = 0.0
	shade_bot.offset_top = -3.0
	shade_bot.offset_bottom = 0.0
	shade_bot.color = Color(0.0, 0.0, 0.0, 0.28)
	shade_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.add_child(shade_bot)

	var lbl: Label = Label.new()
	lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font() if use_bold else UIThemeBuilder.get_regular_font())
	lbl.add_theme_font_size_override("font_size", maxi(UIThemeBuilder.FS_MIN, font_sz))
	lbl.add_theme_color_override("font_color", Color("#FAF5EC"))
	lbl.add_theme_constant_override("outline_size", 3)
	lbl.add_theme_color_override("font_outline_color", Color("#090706"))
	inner.add_child(lbl)

	return {
		"panel": pnl,
		"stylebox": sb,
		"fill": fill,
		"label": lbl,
		"max_fill_w": inner_w,
	}


## ==================== 1.5 顶部居中普通锁定敌方精简目标框（非首领战显现） ====================
func _build_top_target_frame() -> void:
	_target_panel = PanelContainer.new()
	_target_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_target_panel.anchor_left = 0.5
	_target_panel.anchor_right = 0.5
	_target_panel.offset_left = -210.0
	_target_panel.offset_right = 210.0
	_target_panel.offset_top = 14.0
	_target_panel.offset_bottom = 114.0
	var tgt_sb: StyleBoxFlat = StyleBoxFlat.new()
	tgt_sb.bg_color = Color(0.08, 0.08, 0.08, 0.88)
	tgt_sb.border_color = Color("#B89250")
	tgt_sb.set_border_width_all(2)
	tgt_sb.set_corner_radius_all(5)
	tgt_sb.content_margin_left = 14.0
	tgt_sb.content_margin_right = 14.0
	tgt_sb.content_margin_top = 6.0
	tgt_sb.content_margin_bottom = 8.0
	_target_panel.add_theme_stylebox_override("panel", tgt_sb)
	_target_panel.visible = false
	add_child(_target_panel)

	var tvb: VBoxContainer = VBoxContainer.new()
	tvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tvb.add_theme_constant_override("separation", 4)
	_target_panel.add_child(tvb)

	var hdr_hb: HBoxContainer = HBoxContainer.new()
	hdr_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_hb.add_theme_constant_override("separation", 8)
	tvb.add_child(hdr_hb)

	_target_title_lbl = Label.new()
	_target_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_target_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_target_title_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	_target_title_lbl.add_theme_font_size_override("font_size", 18)
	_target_title_lbl.add_theme_color_override("font_color", Color("#F2E6D0"))
	_target_title_lbl.add_theme_constant_override("outline_size", 2)
	_target_title_lbl.add_theme_color_override("font_outline_color", Color("#0C0908"))
	hdr_hb.add_child(_target_title_lbl)

	_target_seal_lbl = Label.new()
	_target_seal_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_target_seal_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	_target_seal_lbl.add_theme_font_size_override("font_size", UIThemeBuilder.FS_MIN)
	_target_seal_lbl.add_theme_color_override("font_color", Color("#74E0B8"))
	_target_seal_lbl.add_theme_constant_override("outline_size", 2)
	_target_seal_lbl.add_theme_color_override("font_outline_color", Color("#0C0908"))
	_target_seal_lbl.visible = false
	hdr_hb.add_child(_target_seal_lbl)

	var thp: Dictionary = _make_framed_bar_row(388.0, 22.0, Color("#24100E"), Color("#8A6842"), 1, 16, true)
	_target_hp_fill = thp["fill"] as ColorRect
	_target_hp_fill.color = UIThemeBuilder.COL_HP_VERMILION
	_target_hp_lbl = thp["label"] as Label
	tvb.add_child(thp["panel"] as PanelContainer)

	var tward: Dictionary = _make_framed_bar_row(388.0, 19.0, Color("#101E19"), Color("#5A7A6B"), 1, 16, true)
	_target_ward_wrap = tward["panel"] as PanelContainer
	_target_ward_fill = tward["fill"] as ColorRect
	_target_ward_fill.color = UIThemeBuilder.COL_JADE_GREEN
	_target_ward_lbl = tward["label"] as Label
	_target_ward_wrap.visible = false
	tvb.add_child(_target_ward_wrap)

	var tcast: Dictionary = _make_framed_bar_row(388.0, 22.0, Color("#22190E"), Color("#F5D580"), 1, 16, true)
	_target_cast_box = tcast["panel"] as PanelContainer
	_target_cast_fill = tcast["fill"] as ColorRect
	_target_cast_fill.color = UIThemeBuilder.COL_CAST_AMBER
	_target_cast_lbl = tcast["label"] as Label
	_target_cast_box.visible = false
	tvb.add_child(_target_cast_box)


## ==================== 2. 右上极简宣纸水墨题名与可点击轻签菜单（UX-10：保留极简轻盈并100%支持鼠标点击！） ====================
func _make_ink_nav_btn(label_txt: String) -> Button:
	var b: Button = Button.new()
	b.text = label_txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UIThemeBuilder.get_regular_font())
	b.add_theme_font_size_override("font_size", UIThemeBuilder.FS_MIN)
	var sb_n: StyleBoxFlat = StyleBoxFlat.new()
	sb_n.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	sb_n.content_margin_left = 5.0
	sb_n.content_margin_right = 5.0
	sb_n.content_margin_top = 1.0
	sb_n.content_margin_bottom = 1.0
	var sb_h: StyleBoxFlat = StyleBoxFlat.new()
	sb_h.bg_color = Color(0.24, 0.20, 0.14, 0.82)
	sb_h.border_color = UIThemeBuilder.COL_BRONZE_GOLD
	sb_h.set_border_width_all(1)
	sb_h.set_corner_radius_all(3)
	sb_h.content_margin_left = 5.0
	sb_h.content_margin_right = 5.0
	sb_h.content_margin_top = 1.0
	sb_h.content_margin_bottom = 1.0
	b.add_theme_stylebox_override("normal", sb_n)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_stylebox_override("pressed", sb_h)
	b.add_theme_stylebox_override("focus", sb_n)
	b.add_theme_color_override("font_color", Color("#DCE8E5"))
	b.add_theme_color_override("font_hover_color", UIThemeBuilder.COL_GILT_BRIGHT)
	b.add_theme_color_override("font_pressed_color", UIThemeBuilder.COL_GILT_BRIGHT)
	b.add_theme_constant_override("outline_size", 3)
	b.add_theme_color_override("font_outline_color", Color("#06090A"))
	b.mouse_entered.connect(func() -> void: _hud_hovered = true)
	b.mouse_exited.connect(func() -> void: _hud_hovered = false)
	return b


func _build_top_right_cluster() -> void:
	_minimap_canvas = null
	var tr_vb: VBoxContainer = VBoxContainer.new()
	tr_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ink_wash_bg: Panel = Panel.new()
	ink_wash_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ink_wash_bg.anchor_left = 1.0
	ink_wash_bg.anchor_right = 1.0
	ink_wash_bg.offset_left = -466.0
	ink_wash_bg.offset_right = -14.0
	ink_wash_bg.offset_top = 10.0
	ink_wash_bg.offset_bottom = 112.0
	var tr_sb: StyleBoxFlat = StyleBoxFlat.new()
	tr_sb.bg_color = Color(0.04, 0.07, 0.08, 0.66)
	tr_sb.set_corner_radius_all(6)
	ink_wash_bg.add_theme_stylebox_override("panel", tr_sb)
	add_child(ink_wash_bg)

	tr_vb.anchor_left = 1.0
	tr_vb.anchor_right = 1.0
	tr_vb.offset_left = -462.0
	tr_vb.offset_right = -22.0
	tr_vb.offset_top = 14.0
	tr_vb.offset_bottom = 110.0
	tr_vb.add_theme_constant_override("separation", 3)
	add_child(tr_vb)

	_top_right_zone_lbl = Label.new()
	_top_right_zone_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_right_zone_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_top_right_zone_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	_top_right_zone_lbl.add_theme_font_size_override("font_size", 21)
	_top_right_zone_lbl.add_theme_color_override("font_color", Color("#F2DFBA"))
	_top_right_zone_lbl.add_theme_constant_override("outline_size", 3)
	_top_right_zone_lbl.add_theme_color_override("font_outline_color", Color("#080B0C"))
	tr_vb.add_child(_top_right_zone_lbl)

	var rule_hb: HBoxContainer = HBoxContainer.new()
	rule_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule_hb.alignment = BoxContainer.ALIGNMENT_END
	var ink_rule: ColorRect = ColorRect.new()
	ink_rule.custom_minimum_size = Vector2(264.0, 1.0)
	ink_rule.color = Color(0.84, 0.70, 0.44, 0.56)
	ink_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule_hb.add_child(ink_rule)
	tr_vb.add_child(rule_hb)

	_stones_lbl = Label.new()
	_stones_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stones_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stones_lbl.add_theme_font_override("font", UIThemeBuilder.get_regular_font())
	_stones_lbl.add_theme_font_size_override("font_size", UIThemeBuilder.FS_MIN)
	_stones_lbl.add_theme_color_override("font_color", Color("#EFE6D4"))
	_stones_lbl.add_theme_constant_override("outline_size", 3)
	_stones_lbl.add_theme_color_override("font_outline_color", Color("#080B0C"))
	tr_vb.add_child(_stones_lbl)

	var nav_hb: HBoxContainer = HBoxContainer.new()
	nav_hb.alignment = BoxContainer.ALIGNMENT_END
	nav_hb.add_theme_constant_override("separation", 3)
	tr_vb.add_child(nav_hb)

	_top_right_menu_btns.clear()
	var nav_defs: Array[Array] = [
		["cultivation", "C 修行"],
		["specialization", "N 道途"],
		["inventory", "B 剑匣"],
		["journal", "J 手札"],
		["map", "M 舆图"],
		["settings", "Esc 设置"],
	]
	for nd: Array in nav_defs:
		var nid: String = str(nd[0])
		var nb: Button = _make_ink_nav_btn(str(nd[1]))
		if nid == "map":
			nb.pressed.connect(func() -> void: open_map_requested.emit())
		elif nid == "settings":
			nb.pressed.connect(func() -> void: open_settings_requested.emit())
		else:
			nb.pressed.connect(func() -> void: open_casket_requested.emit(nid))
		nav_hb.add_child(nb)
		_top_right_menu_btns[nid] = nb
	_top_right_hint_lbl = null


func _make_compact_btn(label_txt: String) -> Button:
	var b: Button = Button.new()
	b.text = label_txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UIThemeBuilder.get_regular_font())
	b.add_theme_font_size_override("font_size", UIThemeBuilder.FS_MIN)
	var sb_n: StyleBox = UIThemeBuilder.make_ebony_button_style(false, 10.0, 3.0)
	var sb_h: StyleBox = UIThemeBuilder.make_ebony_button_style(true, 10.0, 3.0)
	b.add_theme_stylebox_override("normal", sb_n)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_stylebox_override("pressed", sb_h)
	b.add_theme_stylebox_override("focus", sb_n)
	b.add_theme_color_override("font_color", Color("#EAE1D0"))
	b.add_theme_color_override("font_hover_color", UIThemeBuilder.COL_GILT_BRIGHT)
	return b


func _build_tactical_pause_watermark() -> void:
	_pause_banner = PanelContainer.new()
	_pause_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_banner.anchor_left = 0.5
	_pause_banner.anchor_right = 0.5
	_pause_banner.offset_left = -364.0
	_pause_banner.offset_right = 364.0
	_pause_banner.offset_top = 640.0
	_pause_banner.offset_bottom = 686.0
	var pause_sb: StyleBox = UIThemeBuilder.make_texture_or_ebony_box(
		"res://assets/ui/frames/hud_subbar_plaque.png",
		26, 6, 26, 6,
		Color(0.08, 0.14, 0.16, 0.94),
		Color("#8CE0D4"),
		2, 6
	)
	_pause_banner.add_theme_stylebox_override("panel", pause_sb)
	_pause_banner.visible = false
	add_child(_pause_banner)

	var p_lbl: Label = Label.new()
	p_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p_lbl.text = tr("HUD_TACTICAL_PAUSE")
	p_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	p_lbl.add_theme_font_size_override("font_size", UIThemeBuilder.FS_BODY)
	p_lbl.add_theme_color_override("font_color", Color("#B9F2E6"))
	p_lbl.add_theme_constant_override("outline_size", 2)
	p_lbl.add_theme_color_override("font_outline_color", Color("#08100E"))
	_pause_banner.add_child(p_lbl)

	_status_buff_lbl = Label.new()
	_status_buff_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_buff_lbl.anchor_left = 0.5
	_status_buff_lbl.anchor_right = 0.5
	_status_buff_lbl.anchor_top = 1.0
	_status_buff_lbl.anchor_bottom = 1.0
	_status_buff_lbl.offset_left = 176.0
	_status_buff_lbl.offset_right = 486.0
	_status_buff_lbl.offset_top = -188.0
	_status_buff_lbl.offset_bottom = -160.0
	_status_buff_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_buff_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	_status_buff_lbl.add_theme_font_size_override("font_size", UIThemeBuilder.FS_MIN)
	_status_buff_lbl.add_theme_color_override("font_color", Color("#9CE6CA"))
	_status_buff_lbl.add_theme_constant_override("outline_size", 3)
	_status_buff_lbl.add_theme_color_override("font_outline_color", Color("#0C0B0A"))
	add_child(_status_buff_lbl)


## ==================== 3. 左下无框水墨剑主佩印与 Q/E 协战友方简条（UX-10：加高 22/19px 血蓝槽绝不切字！） ====================
func _build_party_frames() -> void:
	_party_box = VBoxContainer.new()
	_party_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_party_box.anchor_top = 1.0
	_party_box.anchor_bottom = 1.0
	_party_box.offset_left = 18.0
	_party_box.offset_right = 354.0
	_party_box.offset_top = -352.0
	_party_box.offset_bottom = -16.0
	_party_box.alignment = BoxContainer.ALIGNMENT_END
	_party_box.add_theme_constant_override("separation", 6)
	add_child(_party_box)

	var frame_tex: Texture2D = _load_tex("res://assets/ui/frames/hud_avatar_frame.png")

	for i: int in range(4):
		var slot_num: int = i + 1
		var card: PanelContainer = PanelContainer.new()
		card.custom_minimum_size = Vector2(334.0, 78.0)
		var card_sb: StyleBoxFlat = StyleBoxFlat.new()
		card_sb.bg_color = Color(0.05, 0.08, 0.09, 0.56 if i == 0 else 0.42)
		card_sb.border_color = Color("#C8A464") if i == 0 else Color("#4C726A")
		card_sb.border_width_left = 2
		card_sb.border_width_bottom = 1
		card_sb.set_corner_radius_all(3)
		card_sb.content_margin_left = 6.0
		card_sb.content_margin_right = 8.0
		card_sb.content_margin_top = 4.0
		card_sb.content_margin_bottom = 4.0
		card.add_theme_stylebox_override("panel", card_sb)
		_party_box.add_child(card)

		var row_hb: HBoxContainer = HBoxContainer.new()
		row_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_hb.add_theme_constant_override("separation", 8)
		card.add_child(row_hb)

		# 左侧 68x68 鎏金青玉头像佩（内窗 58x58 严格落于 54..98px 采样区间）
		var av_wrap: Control = Control.new()
		av_wrap.custom_minimum_size = Vector2(68.0, 68.0)
		av_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_hb.add_child(av_wrap)

		var av_bg: ColorRect = ColorRect.new()
		av_bg.position = Vector2(5.0, 5.0)
		av_bg.size = Vector2(58.0, 58.0)
		av_bg.color = Color("#161E1C")
		av_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		av_wrap.add_child(av_bg)

		var av_tex: TextureRect = TextureRect.new()
		av_tex.position = Vector2(5.0, 5.0)
		av_tex.size = Vector2(58.0, 58.0)
		av_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		av_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		av_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		av_wrap.add_child(av_tex)

		var av_frame: TextureRect = TextureRect.new()
		av_frame.position = Vector2.ZERO
		av_frame.size = Vector2(68.0, 68.0)
		av_frame.texture = frame_tex
		av_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		av_frame.stretch_mode = TextureRect.STRETCH_SCALE
		av_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		av_wrap.add_child(av_frame)

		# 右侧极简无框题名行 + 清晰 22px 朱砂气血 / 19px 天青真元细槽
		var rvb: VBoxContainer = VBoxContainer.new()
		rvb.custom_minimum_size = Vector2(244.0, 68.0)
		rvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rvb.alignment = BoxContainer.ALIGNMENT_CENTER
		rvb.add_theme_constant_override("separation", 3)
		row_hb.add_child(rvb)

		var banner_pnl: PanelContainer = PanelContainer.new()
		banner_pnl.custom_minimum_size = Vector2(244.0, 22.0)
		banner_pnl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var banner_sb: StyleBoxFlat = StyleBoxFlat.new()
		banner_sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		banner_sb.border_color = Color(0.78, 0.64, 0.38, 0.45)
		banner_sb.border_width_bottom = 1
		banner_sb.content_margin_left = 2.0
		banner_sb.content_margin_right = 2.0
		banner_sb.content_margin_top = 0.0
		banner_sb.content_margin_bottom = 1.0
		banner_pnl.add_theme_stylebox_override("panel", banner_sb)
		rvb.add_child(banner_pnl)

		var top_hb: HBoxContainer = HBoxContainer.new()
		top_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_hb.add_theme_constant_override("separation", 3)
		banner_pnl.add_child(top_hb)

		var name_l: Label = Label.new()
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.clip_text = true
		name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_l.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
		name_l.add_theme_font_size_override("font_size", UIThemeBuilder.FS_MIN)
		name_l.add_theme_color_override("font_color", UIThemeBuilder.COL_XUAN_WARM)
		name_l.add_theme_constant_override("outline_size", 2)
		name_l.add_theme_color_override("font_outline_color", Color("#0A0C0D"))
		top_hb.add_child(name_l)

		var buff_hb: HBoxContainer = HBoxContainer.new()
		buff_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		buff_hb.alignment = BoxContainer.ALIGNMENT_END
		buff_hb.add_theme_constant_override("separation", 2)
		top_hb.add_child(buff_hb)

		var buff_badges: Array[Dictionary] = []
		for _b_i: int in range(3):
			var bp: PanelContainer = PanelContainer.new()
			bp.custom_minimum_size = Vector2(18.0, 18.0)
			bp.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bp.visible = false
			var bsb: StyleBoxFlat = StyleBoxFlat.new()
			bsb.bg_color = Color(0.08, 0.11, 0.10, 0.92)
			bsb.border_color = UIThemeBuilder.COL_BRONZE_GOLD
			bsb.set_border_width_all(1)
			bsb.set_corner_radius_all(2)
			bsb.content_margin_left = 1.0
			bsb.content_margin_right = 1.0
			bsb.content_margin_top = 1.0
			bsb.content_margin_bottom = 1.0
			bp.add_theme_stylebox_override("panel", bsb)
			var b_ico: TextureRect = TextureRect.new()
			b_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			b_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			b_ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bp.add_child(b_ico)
			buff_hb.add_child(bp)
			buff_badges.append({"panel": bp, "sb": bsb, "icon": b_ico})

		var ai_btn: Button = _make_compact_btn("AI")
		ai_btn.visible = false
		top_hb.add_child(ai_btn)

		var hp_info_p: Dictionary = _make_framed_bar_row(244.0, 22.0, Color(0.14, 0.06, 0.06, 0.86), Color(0.52, 0.36, 0.24, 0.68), 1, 16, true)
		var hp_fill: ColorRect = hp_info_p["fill"] as ColorRect
		hp_fill.color = Color("#9F352A")
		var hp_l: Label = hp_info_p["label"] as Label
		rvb.add_child(hp_info_p["panel"] as PanelContainer)

		var mp_info_p: Dictionary = _make_framed_bar_row(244.0, 19.0, Color(0.06, 0.11, 0.15, 0.86), Color(0.28, 0.44, 0.52, 0.68), 1, 16, true)
		var mp_fill: ColorRect = mp_info_p["fill"] as ColorRect
		mp_fill.color = Color("#2E667E")
		var mp_l: Label = mp_info_p["label"] as Label
		rvb.add_child(mp_info_p["panel"] as PanelContainer)

		var card_info: Dictionary = {
			"slot_num": slot_num,
			"formation_slot": slot_num,
			"char_id": "",
			"card": card,
			"card_sb": card_sb,
			"avatar_tex": av_tex,
			"avatar_frame": av_frame,
			"banner_sb": banner_sb,
			"name_lbl": name_l,
			"buff_badges": buff_badges,
			"ai_btn": ai_btn,
			"hp_fill": hp_fill,
			"hp_max_w": float(hp_info_p["max_fill_w"]),
			"hp_lbl": hp_l,
			"mp_fill": mp_fill,
			"mp_max_w": float(mp_info_p["max_fill_w"]),
			"mp_lbl": mp_l,
		}
		_party_cards.append(card_info)

		var on_enter: Callable = func() -> void:
			_hud_hovered = true
			if combat_ctrl != null:
				combat_ctrl.hovered_ally_id = str(card_info.get("char_id", ""))
		var on_exit: Callable = func() -> void:
			if is_instance_valid(card) and card.visible and card.get_global_rect().has_point(card.get_global_mouse_position()):
				return
			_hud_hovered = false
			if combat_ctrl != null and combat_ctrl.hovered_ally_id == str(card_info.get("char_id", "")):
				combat_ctrl.hovered_ally_id = ""

		card.mouse_entered.connect(on_enter)
		card.mouse_exited.connect(on_exit)

		card.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton:
				var mb: InputEventMouseButton = ev as InputEventMouseButton
				if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and combat_ctrl != null:
					combat_ctrl.switch_controlled_party_slot(slot_num, false)
		)


## ==================== 4. 底部低矮青墨漆器符箓快捷栏 + 奇门匾额 + 交战态灵宠/同调副牌 ====================
func _build_bottom_action_bar() -> void:
	_bottom_cluster = Control.new()
	_bottom_cluster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_cluster.anchor_left = 0.5
	_bottom_cluster.anchor_right = 0.5
	_bottom_cluster.anchor_top = 1.0
	_bottom_cluster.anchor_bottom = 1.0
	_bottom_cluster.offset_left = -540.0
	_bottom_cluster.offset_right = 540.0
	_bottom_cluster.offset_top = -162.0
	_bottom_cluster.offset_bottom = 0.0
	add_child(_bottom_cluster)

	# 左肩紧凑灵宠控制条（仅在交战时浮现，平时逛镇 100% 隐藏零杂音！）
	_pet_bar = PanelContainer.new()
	_pet_bar.position = Vector2(28.0, -18.0)
	var pet_sb: StyleBoxFlat = StyleBoxFlat.new()
	pet_sb.bg_color = Color(0.06, 0.09, 0.10, 0.72)
	pet_sb.border_color = Color(0.72, 0.58, 0.34, 0.55)
	pet_sb.border_width_bottom = 1
	pet_sb.set_corner_radius_all(3)
	pet_sb.content_margin_left = 8.0
	pet_sb.content_margin_right = 8.0
	pet_sb.content_margin_top = 2.0
	pet_sb.content_margin_bottom = 2.0
	_pet_bar.add_theme_stylebox_override("panel", pet_sb)
	_pet_bar.visible = false
	_bottom_cluster.add_child(_pet_bar)

	var pet_hb: HBoxContainer = HBoxContainer.new()
	pet_hb.add_theme_constant_override("separation", 4)
	_pet_bar.add_child(pet_hb)

	_pet_stance_btn = _make_compact_btn("灵宠:协助")
	_pet_stance_btn.pressed.connect(func() -> void:
		var order: Array[String] = ["assist", "follow", "hold"]
		var cur_i: int = order.find(CampaignState.pet_stance)
		CampaignState.pet_stance = order[(cur_i + 1) % order.size()]
		refresh_static_bindings()
	)
	pet_hb.add_child(_pet_stance_btn)

	_pet_sk1_btn = _make_compact_btn("Ctrl+1")
	_pet_sk1_btn.pressed.connect(func() -> void:
		if combat_ctrl != null:
			combat_ctrl.trigger_pet_manual_skill(1)
	)
	pet_hb.add_child(_pet_sk1_btn)

	_pet_sk2_btn = _make_compact_btn("Ctrl+2")
	_pet_sk2_btn.pressed.connect(func() -> void:
		if combat_ctrl != null:
			combat_ctrl.trigger_pet_manual_skill(2)
	)
	pet_hb.add_child(_pet_sk2_btn)

	# 右肩青莲同调气机玉槽（仅交战或满气时浮现）
	var att_info: Dictionary = _make_framed_bar_row(304.0, 26.0, Color(0.06, 0.11, 0.10, 0.88), Color("#B89250"), 1, 16, true)
	_attunement_wrap = att_info["panel"] as PanelContainer
	_attunement_sb = att_info["stylebox"] as StyleBoxFlat
	_attunement_fill = att_info["fill"] as ColorRect
	_attunement_fill.color = UIThemeBuilder.COL_JADE_GREEN
	_attunement_lbl = att_info["label"] as Label
	_attunement_wrap.position = Vector2(716.0, 14.0)
	_attunement_wrap.visible = false
	_bottom_cluster.add_child(_attunement_wrap)

	# 低矮半透青墨漆器底座 + 轻盈云纹侧翼
	var bar_center: CenterContainer = CenterContainer.new()
	bar_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_center.position = Vector2(0.0, 46.0)
	bar_center.custom_minimum_size = Vector2(1080.0, 104.0)
	_bottom_cluster.add_child(bar_center)

	var pedestal_hb: HBoxContainer = HBoxContainer.new()
	pedestal_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pedestal_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	pedestal_hb.add_theme_constant_override("separation", 0)
	bar_center.add_child(pedestal_hb)

	var wing_l_wrap: Control = Control.new()
	wing_l_wrap.custom_minimum_size = Vector2(88.0, 96.0)
	wing_l_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wing_l_tex: TextureRect = TextureRect.new()
	wing_l_tex.position = Vector2(2.0, 28.0)
	wing_l_tex.size = Vector2(84.0, 56.0)
	wing_l_tex.texture = _load_tex("res://assets/ui/frames/hud_bar_wing_l.png")
	wing_l_tex.modulate = Color(1.0, 1.0, 1.0, 0.52)
	wing_l_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wing_l_tex.stretch_mode = TextureRect.STRETCH_SCALE
	wing_l_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wing_l_wrap.add_child(wing_l_tex)
	pedestal_hb.add_child(wing_l_wrap)

	var main_bar: PanelContainer = PanelContainer.new()
	main_bar.custom_minimum_size = Vector2(0.0, 96.0)
	var main_sb: StyleBoxFlat = StyleBoxFlat.new()
	main_sb.bg_color = Color(0.06, 0.08, 0.09, 0.72)
	main_sb.border_color = Color(0.76, 0.62, 0.36, 0.68)
	main_sb.border_width_top = 1
	main_sb.border_width_bottom = 2
	main_sb.border_width_left = 1
	main_sb.border_width_right = 1
	main_sb.set_corner_radius_all(5)
	main_sb.content_margin_left = 14.0
	main_sb.content_margin_right = 14.0
	main_sb.content_margin_top = 7.0
	main_sb.content_margin_bottom = 6.0
	main_bar.add_theme_stylebox_override("panel", main_sb)
	main_bar.mouse_entered.connect(func() -> void: _hud_hovered = true)
	main_bar.mouse_exited.connect(func() -> void: _hud_hovered = false)
	pedestal_hb.add_child(main_bar)

	var wing_r_wrap: Control = Control.new()
	wing_r_wrap.custom_minimum_size = Vector2(88.0, 96.0)
	wing_r_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wing_r_tex: TextureRect = TextureRect.new()
	wing_r_tex.position = Vector2(2.0, 28.0)
	wing_r_tex.size = Vector2(84.0, 56.0)
	wing_r_tex.texture = _load_tex("res://assets/ui/frames/hud_bar_wing_r.png")
	wing_r_tex.modulate = Color(1.0, 1.0, 1.0, 0.52)
	wing_r_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wing_r_tex.stretch_mode = TextureRect.STRETCH_SCALE
	wing_r_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wing_r_wrap.add_child(wing_r_tex)
	pedestal_hb.add_child(wing_r_wrap)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 3)
	main_bar.add_child(hb)

	var slot_order: Array[String] = ["1", "2", "3", "4", "Q", "E", "R", "G", "5", "6", "STUNT", "Z"]
	for code: String in slot_order:
		if code == "Q" or code == "5" or code == "STUNT":
			hb.add_child(_make_bar_group_divider())
		var tile: PanelContainer = _create_action_tile(code)
		hb.add_child(tile)

	# 顶部正中轻薄奇门阵图匾额
	_formation_plaque = Button.new()
	_formation_plaque.focus_mode = Control.FOCUS_NONE
	_formation_plaque.z_index = 2
	_formation_plaque.position = Vector2(390.0, 8.0)
	_formation_plaque.size = Vector2(300.0, 36.0)
	_formation_plaque.custom_minimum_size = Vector2(300.0, 36.0)
	_formation_plaque.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	_formation_plaque.add_theme_font_size_override("font_size", 16)
	_formation_plaque.add_theme_color_override("font_color", Color("#EFE5D2"))
	_formation_plaque.add_theme_color_override("font_hover_color", UIThemeBuilder.COL_GILT_BRIGHT)
	_formation_plaque.add_theme_constant_override("outline_size", 2)
	_formation_plaque.add_theme_color_override("font_outline_color", Color("#0E0B09"))
	var fp_sb: StyleBox = UIThemeBuilder.make_texture_or_ebony_box(
		"res://assets/ui/frames/hud_formation_plaque.png",
		28, 6, 28, 6,
		Color(0.10, 0.12, 0.12, 0.84),
		Color("#C8A055"),
		1, 4
	)
	_formation_plaque.add_theme_stylebox_override("normal", fp_sb)
	_formation_plaque.add_theme_stylebox_override("hover", fp_sb)
	_formation_plaque.add_theme_stylebox_override("pressed", fp_sb)
	_formation_plaque.add_theme_stylebox_override("focus", fp_sb)
	_formation_plaque.pressed.connect(toggle_quick_drawer)
	_bottom_cluster.add_child(_formation_plaque)

	# 左肩瞬身冷却微签（仅交战或冷却中浮现，对称映衬右肩同调气机槽）
	_dash_cd_pill = PanelContainer.new()
	_dash_cd_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dash_cd_pill.z_index = 2
	_dash_cd_pill.position = Vector2(200.0, 12.0)
	_dash_cd_pill.custom_minimum_size = Vector2(180.0, 28.0)
	var dp_sb: StyleBoxFlat = StyleBoxFlat.new()
	dp_sb.bg_color = Color(0.06, 0.10, 0.11, 0.86)
	dp_sb.border_color = Color("#74B89E")
	dp_sb.set_border_width_all(1)
	dp_sb.set_corner_radius_all(4)
	dp_sb.content_margin_left = 10.0
	dp_sb.content_margin_right = 10.0
	dp_sb.content_margin_top = 2.0
	dp_sb.content_margin_bottom = 2.0
	_dash_cd_pill.add_theme_stylebox_override("panel", dp_sb)
	_dash_cd_pill.visible = false
	_bottom_cluster.add_child(_dash_cd_pill)

	_dash_cd_lbl = Label.new()
	_dash_cd_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dash_cd_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dash_cd_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dash_cd_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	_dash_cd_lbl.add_theme_font_size_override("font_size", UIThemeBuilder.FS_MIN)
	_dash_cd_lbl.add_theme_color_override("font_color", Color("#9CE6CA"))
	_dash_cd_lbl.add_theme_constant_override("outline_size", 2)
	_dash_cd_lbl.add_theme_color_override("font_outline_color", Color("#0A0D0C"))
	_dash_cd_pill.add_child(_dash_cd_lbl)

	# 顶部正中玩家施法进度条（仅主控吟唱读条时浮现，乌木错金宣纸气韵，零常驻干扰）
	var pcast_info: Dictionary = _make_framed_bar_row(368.0, 26.0, Color(0.08, 0.10, 0.11, 0.92), Color("#C99E52"), 2, 16, true)
	_player_cast_box = pcast_info["panel"] as PanelContainer
	_player_cast_sb = pcast_info["stylebox"] as StyleBoxFlat
	_player_cast_fill = pcast_info["fill"] as ColorRect
	_player_cast_fill.color = Color("#489E8A")
	_player_cast_lbl = pcast_info["label"] as Label
	_player_cast_max_w = float(pcast_info["max_fill_w"])
	_player_cast_box.z_index = 3
	_player_cast_box.position = Vector2(356.0, -24.0)
	_player_cast_box.visible = false
	_bottom_cluster.add_child(_player_cast_box)

	# Z 键奇门变阵小抽屉
	_quick_drawer = PanelContainer.new()
	_quick_drawer.z_index = 4
	_quick_drawer.position = Vector2(496.0, -140.0)
	_quick_drawer.custom_minimum_size = Vector2(260.0, 142.0)
	var qd_sb: StyleBox = UIThemeBuilder.make_texture_or_ebony_box(
		"res://assets/ui/frames/hud_minimap_scroll_frame.png",
		20, 18, 20, 18,
		Color(0.10, 0.11, 0.11, 0.96),
		UIThemeBuilder.COL_BRONZE_GOLD,
		2, 6
	)
	qd_sb.content_margin_left = 12.0
	qd_sb.content_margin_right = 12.0
	qd_sb.content_margin_top = 10.0
	qd_sb.content_margin_bottom = 10.0
	_quick_drawer.add_theme_stylebox_override("panel", qd_sb)
	_quick_drawer.visible = false
	_bottom_cluster.add_child(_quick_drawer)

	_drawer_vbox = VBoxContainer.new()
	_drawer_vbox.add_theme_constant_override("separation", 6)
	_quick_drawer.add_child(_drawer_vbox)


func _make_bar_group_divider() -> Control:
	var wrap: Control = Control.new()
	wrap.custom_minimum_size = Vector2(8.0, 84.0)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line_r: ColorRect = ColorRect.new()
	line_r.position = Vector2(3.0, 8.0)
	line_r.size = Vector2(2.0, 68.0)
	line_r.color = Color(0.72, 0.57, 0.33, 0.80)
	line_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(line_r)
	var gem_top: ColorRect = ColorRect.new()
	gem_top.position = Vector2(2.0, 6.0)
	gem_top.size = Vector2(4.0, 4.0)
	gem_top.color = UIThemeBuilder.COL_BRONZE_GOLD
	gem_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(gem_top)
	var gem_bot: ColorRect = ColorRect.new()
	gem_bot.position = Vector2(2.0, 74.0)
	gem_bot.size = Vector2(4.0, 4.0)
	gem_bot.color = UIThemeBuilder.COL_BRONZE_GOLD
	gem_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(gem_bot)
	return wrap


func _create_action_tile(slot_code: String) -> PanelContainer:
	var tile: PanelContainer = PanelContainer.new()
	tile.custom_minimum_size = Vector2(56.0, 84.0)
	var sb: StyleBox = UIThemeBuilder.make_texture_or_ebony_box(
		"res://assets/ui/frames/hud_slot_frame.png",
		6, 6, 6, 28,
		Color(0.14, 0.12, 0.11, 0.96),
		UIThemeBuilder.COL_BRONZE_DIM,
		2, 5
	)
	sb.content_margin_left = 4.0
	sb.content_margin_right = 4.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	tile.add_theme_stylebox_override("panel", sb)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 4)
	tile.add_child(vb)

	var icon_wrap: Control = Control.new()
	icon_wrap.custom_minimum_size = Vector2(48.0, 48.0)
	icon_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(icon_wrap)

	var well_bg: ColorRect = ColorRect.new()
	well_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	well_bg.color = Color("#111715")
	well_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_child(well_bg)

	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_child(icon_rect)

	var cd_radial: RadialCooldownOverlay = RadialCooldownOverlay.new()
	cd_radial.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cd_radial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_child(cd_radial)

	var glow_rim: Panel = Panel.new()
	glow_rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rim_sb: StyleBoxFlat = StyleBoxFlat.new()
	rim_sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	rim_sb.border_color = UIThemeBuilder.COL_BRONZE_DIM
	rim_sb.set_border_width_all(1)
	rim_sb.set_corner_radius_all(3)
	glow_rim.add_theme_stylebox_override("panel", rim_sb)
	icon_wrap.add_child(glow_rim)

	var mp_lbl: Label = Label.new()
	mp_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mp_lbl.offset_top = -1.0
	mp_lbl.offset_right = -3.0
	mp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	mp_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	mp_lbl.add_theme_font_size_override("font_size", UIThemeBuilder.FS_MIN)
	mp_lbl.add_theme_color_override("font_color", Color("#9CE0F4"))
	mp_lbl.add_theme_constant_override("outline_size", 3)
	mp_lbl.add_theme_color_override("font_outline_color", Color("#090C0E"))
	mp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_child(mp_lbl)

	var cd_lbl: Label = Label.new()
	cd_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cd_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cd_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cd_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	cd_lbl.add_theme_font_size_override("font_size", UIThemeBuilder.FS_MIN)
	cd_lbl.add_theme_color_override("font_color", Color("#FCE49C"))
	cd_lbl.add_theme_constant_override("outline_size", 3)
	cd_lbl.add_theme_color_override("font_outline_color", Color("#120E0B"))
	cd_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_child(cd_lbl)

	var key_lbl: Label = Label.new()
	key_lbl.custom_minimum_size = Vector2(48.0, 22.0)
	key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	key_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	key_lbl.add_theme_font_size_override("font_size", UIThemeBuilder.FS_MIN)
	key_lbl.add_theme_color_override("font_color", Color("#EADBC2"))
	key_lbl.add_theme_constant_override("outline_size", 2)
	key_lbl.add_theme_color_override("font_outline_color", Color("#100D0A"))
	key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(key_lbl)

	tile.tooltip_text = ""
	tile.mouse_entered.connect(func() -> void:
		_hud_hovered = true
		if _slot_widgets.has(slot_code):
			(_slot_widgets[slot_code] as Dictionary)["hovered"] = true
		_pending_tooltip_slot = slot_code
		_tooltip_delay_timer = 0.18
	)
	tile.mouse_exited.connect(func() -> void:
		_hud_hovered = false
		if _slot_widgets.has(slot_code):
			(_slot_widgets[slot_code] as Dictionary)["hovered"] = false
		if _pending_tooltip_slot == slot_code:
			_pending_tooltip_slot = ""
			_tooltip_delay_timer = 0.0
		_hide_slot_tooltip(slot_code)
	)

	tile.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton:
			var mb: InputEventMouseButton = ev as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				_slot_press_timers[slot_code] = 0.14
				if slot_code == "Z":
					toggle_quick_drawer()
				elif combat_ctrl != null:
					combat_ctrl.trigger_hotkey_slot(slot_code)
	)

	_slot_widgets[slot_code] = {
		"tile": tile,
		"rim_sb": rim_sb,
		"icon": icon_rect,
		"cd_radial": cd_radial,
		"cd_lbl": cd_lbl,
		"mp_lbl": mp_lbl,
		"key_lbl": key_lbl,
		"hovered": false,
		"skill_id": "",
		"tip_title": "",
		"tip_body": "",
	}
	return tile


func _build_skill_tooltip() -> void:
	_skill_tooltip_panel = PanelContainer.new()
	_skill_tooltip_panel.name = "SkillTooltipPanel"
	_skill_tooltip_panel.z_index = 18
	_skill_tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_tooltip_panel.visible = false
	var tip_sb: StyleBox = UIThemeBuilder.make_texture_or_ebony_box(
		"res://assets/ui/frames/hud_minimap_scroll_frame.png",
		20, 18, 20, 18,
		Color(0.11, 0.10, 0.09, 0.97),
		UIThemeBuilder.COL_BRONZE_GOLD,
		2, 6
	)
	tip_sb.content_margin_left = 16.0
	tip_sb.content_margin_right = 16.0
	tip_sb.content_margin_top = 12.0
	tip_sb.content_margin_bottom = 12.0
	_skill_tooltip_panel.add_theme_stylebox_override("panel", tip_sb)
	add_child(_skill_tooltip_panel)

	var tvb: VBoxContainer = VBoxContainer.new()
	tvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tvb.add_theme_constant_override("separation", 5)
	_skill_tooltip_panel.add_child(tvb)

	_skill_tooltip_title_lbl = Label.new()
	_skill_tooltip_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_tooltip_title_lbl.custom_minimum_size = Vector2(332.0, 0.0)
	_skill_tooltip_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_skill_tooltip_title_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	_skill_tooltip_title_lbl.add_theme_font_size_override("font_size", 17)
	_skill_tooltip_title_lbl.add_theme_color_override("font_color", UIThemeBuilder.COL_GILT_BRIGHT)
	tvb.add_child(_skill_tooltip_title_lbl)

	_skill_tooltip_desc_lbl = Label.new()
	_skill_tooltip_desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_tooltip_desc_lbl.custom_minimum_size = Vector2(332.0, 0.0)
	_skill_tooltip_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_skill_tooltip_desc_lbl.add_theme_font_size_override("font_size", UIThemeBuilder.FS_MIN)
	_skill_tooltip_desc_lbl.add_theme_color_override("font_color", UIThemeBuilder.COL_XUAN_WARM)
	tvb.add_child(_skill_tooltip_desc_lbl)


func show_slot_tooltip_for_capture(slot_code: String) -> void:
	_show_slot_tooltip(slot_code)


func _show_slot_tooltip(slot_code: String) -> void:
	if _skill_tooltip_panel == null or not _slot_widgets.has(slot_code):
		return
	var w: Dictionary = _slot_widgets[slot_code] as Dictionary
	var tile: PanelContainer = w["tile"] as PanelContainer
	var t_title: String = str(w.get("tip_title", "")).strip_edges()
	var t_body: String = str(w.get("tip_body", "")).strip_edges()
	if not tile.visible or (t_title == "" and t_body == ""):
		_skill_tooltip_panel.visible = false
		return

	_hovered_slot_code = slot_code
	_skill_tooltip_title_lbl.text = t_title
	_skill_tooltip_desc_lbl.text = t_body
	_skill_tooltip_desc_lbl.visible = (t_body != "")
	_skill_tooltip_panel.reset_size()
	var p_sz: Vector2 = _skill_tooltip_panel.get_combined_minimum_size()
	p_sz.x = maxf(360.0, p_sz.x)
	p_sz.y = maxf(64.0, p_sz.y)
	_skill_tooltip_panel.size = p_sz

	var hud_sz: Vector2 = size if size.x >= 400.0 else Vector2(1920.0, 1080.0)
	var tile_rect: Rect2 = tile.get_global_rect()
	var cx: float = tile_rect.get_center().x
	# 严格锚定于奇门常驻阵图匾额、玩家读条与灵宠迷你条正上方，与底部快捷栏全部槽位保持 >=16px 净距零叠压！
	var safe_bottom_y: float = hud_sz.y - 174.0
	if _player_cast_box != null and _player_cast_box.visible:
		safe_bottom_y = minf(safe_bottom_y, hud_sz.y - 204.0)
	if _pet_bar != null and _pet_bar.visible:
		safe_bottom_y = minf(safe_bottom_y, hud_sz.y - 210.0)
	if _quick_drawer != null and _quick_drawer.visible:
		safe_bottom_y = minf(safe_bottom_y, hud_sz.y - 320.0)
	var px: float = clampf(cx - p_sz.x * 0.5, 438.0, maxf(438.0, hud_sz.x - p_sz.x - 36.0))
	var py: float = maxf(132.0, safe_bottom_y - p_sz.y)
	_skill_tooltip_panel.position = Vector2(px, py)
	_skill_tooltip_panel.visible = true


func _hide_slot_tooltip(slot_code: String) -> void:
	if _hovered_slot_code == slot_code:
		_hovered_slot_code = ""
		if _skill_tooltip_panel != null:
			_skill_tooltip_panel.visible = false


func _build_interact_prompt() -> void:
	_interact_prompt_box = PanelContainer.new()
	_interact_prompt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interact_prompt_box.anchor_left = 0.5
	_interact_prompt_box.anchor_right = 0.5
	_interact_prompt_box.offset_left = -240.0
	_interact_prompt_box.offset_right = 240.0
	_interact_prompt_box.offset_top = 728.0
	_interact_prompt_box.offset_bottom = 770.0
	var ip_sb: StyleBox = UIThemeBuilder.make_texture_or_ebony_box(
		"res://assets/ui/frames/hud_subbar_plaque.png",
		24, 6, 24, 6,
		Color(0.12, 0.11, 0.10, 0.94),
		UIThemeBuilder.COL_BRONZE_GOLD,
		2, 5
	)
	ip_sb.content_margin_left = 18.0
	ip_sb.content_margin_right = 18.0
	ip_sb.content_margin_top = 6.0
	ip_sb.content_margin_bottom = 6.0
	_interact_prompt_box.add_theme_stylebox_override("panel", ip_sb)
	_interact_prompt_box.visible = false
	add_child(_interact_prompt_box)

	_interact_prompt_lbl = Label.new()
	_interact_prompt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interact_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_interact_prompt_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_interact_prompt_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	_interact_prompt_lbl.add_theme_font_size_override("font_size", UIThemeBuilder.FS_BODY)
	_interact_prompt_lbl.add_theme_color_override("font_color", Color("#F0E6D2"))
	_interact_prompt_lbl.add_theme_constant_override("outline_size", 2)
	_interact_prompt_lbl.add_theme_color_override("font_outline_color", Color("#0D0B09"))
	_interact_prompt_box.add_child(_interact_prompt_lbl)


func _rebuild_quick_drawer() -> void:
	for ch: Node in _drawer_vbox.get_children():
		ch.queue_free()
	var title: Label = Label.new()
	title.text = "奇门常驻阵图（Z）"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", UIThemeBuilder.COL_BRONZE_GOLD)
	_drawer_vbox.add_child(title)

	for fid: String in CampaignState.unlocked_formations:
		var fdef: Dictionary = DataDB.get_formation(fid)
		var fname: String = DataDB.loc(str(fdef.get("name_key", fid)))
		var b: Button = _make_compact_btn(("★ " if fid == CampaignState.active_formation_id else "  ") + fname)
		b.pressed.connect(func() -> void:
			if combat_ctrl != null:
				combat_ctrl.try_switch_formation(fid)
			_quick_drawer.visible = false
			refresh_static_bindings()
		)
		_drawer_vbox.add_child(b)


func _get_formation_plaque_text(fid: String, fname: String) -> String:
	var motto: String = "随心流转"
	match fid:
		"dizai":
			motto = "调息流转"
		"tianfu":
			motto = "剑气凌霄"
		"fengyang":
			motto = "疾风掠影"
		"huyi":
			motto = "破罡裂阵"
		_:
			motto = "随心流转"
	if combat_ctrl != null and combat_ctrl.formation_switch_cd > 0.05:
		return "%s · %s (%.0fs)" % [fname, motto, combat_ctrl.formation_switch_cd]
	return "%s · %s" % [fname, motto]


func _slot_code_to_keybind_label(code: String) -> String:
	match code:
		"1": return InputRouter.get_key_label("skill_1")
		"2": return InputRouter.get_key_label("skill_2")
		"3": return InputRouter.get_key_label("skill_3")
		"4": return InputRouter.get_key_label("skill_4")
		"Q": return InputRouter.get_key_label("skill_q")
		"E": return InputRouter.get_key_label("skill_e")
		"R": return InputRouter.get_key_label("skill_r")
		"G": return InputRouter.get_key_label("skill_g")
		"5": return InputRouter.get_key_label("pill_5")
		"6": return InputRouter.get_key_label("pill_6")
		"Z": return InputRouter.get_key_label("drawer_z")
		_: return code


func _format_skill_stats_line(sdef: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var mp_c: int = int(sdef.get("mp_cost", 0))
	var att_c: float = float(sdef.get("attunement_cost", 0.0))
	if att_c > 0.0:
		parts.append("气机 %d" % int(round(att_c)))
	elif mp_c > 0:
		parts.append("真元 %d" % mp_c)
	else:
		parts.append("无耗")
	var cd_s: float = float(sdef.get("cooldown_sec", 0.0))
	if cd_s > 0.05:
		parts.append("调息 %.1fs" % cd_s)
	var cast_s: float = float(sdef.get("cast_time_sec", 0.0))
	parts.append(("吟唱 %.1fs" % cast_s) if cast_s > 0.05 else "瞬发")
	if not bool(sdef.get("uses_gcd", true)):
		parts.append("无共冷")
	var rng_px: float = float(sdef.get("range_px", 0.0))
	if rng_px > 1.0:
		parts.append("射程 %.0f" % rng_px)
	return " · ".join(parts)


func refresh_static_bindings() -> void:
	_top_right_zone_lbl.text = tr("ZONE_NAME_" + CampaignState.current_zone_id.to_upper())
	var fid: String = CampaignState.active_formation_id
	var fdef: Dictionary = DataDB.get_formation(fid)
	var fname: String = DataDB.loc(str(fdef.get("name_key", fid)))
	_stones_lbl.text = "◆ %s: %d  |  %s" % [tr("TERM_SPIRIT_STONE"), CampaignState.spirit_stones, fname]
	if not _top_right_menu_btns.is_empty():
		var nav_labels: Dictionary = {
			"cultivation": "%s 修行" % InputRouter.get_key_label("casket_cultivation"),
			"specialization": "%s 道途" % InputRouter.get_key_label("casket_specialization"),
			"inventory": "%s 剑匣" % InputRouter.get_key_label("casket_inventory"),
			"journal": "%s 手札" % InputRouter.get_key_label("casket_journal"),
			"map": "%s 舆图" % InputRouter.get_key_label("world_map"),
			"settings": "Esc 设置",
		}
		for nk: String in nav_labels.keys():
			if _top_right_menu_btns.has(nk):
				var nb_ref: Button = _top_right_menu_btns[nk] as Button
				if nb_ref != null and is_instance_valid(nb_ref):
					nb_ref.text = str(nav_labels[nk])
	if _top_right_hint_lbl != null:
		_top_right_hint_lbl.text = "%s 修行 · %s 道途 · %s 剑匣 · %s 手札 · %s 舆图 · Esc" % [
			InputRouter.get_key_label("casket_cultivation"),
			InputRouter.get_key_label("casket_specialization"),
			InputRouter.get_key_label("casket_inventory"),
			InputRouter.get_key_label("casket_journal"),
			InputRouter.get_key_label("world_map"),
		]
	if _formation_plaque != null:
		_formation_plaque.text = _get_formation_plaque_text(fid, fname)

	if combat_ctrl == null:
		return

	var key_q_lbl: String = _slot_code_to_keybind_label("Q")
	var key_e_lbl: String = _slot_code_to_keybind_label("E")
	var key_g_lbl: String = _slot_code_to_keybind_label("G")
	var key_z_lbl: String = _slot_code_to_keybind_label("Z")

	# 1. 更新左下 F1→F2→F3 无跳号连续小队框与工笔头像
	var occupied_slots: Array[int] = combat_ctrl.get_occupied_formation_slots()
	if not occupied_slots.is_empty() and not occupied_slots.has(CampaignState.controlled_slot):
		CampaignState.controlled_slot = occupied_slots[0]
	for card_idx: int in range(4):
		var cinfo: Dictionary = _party_cards[card_idx]
		var card: PanelContainer = cinfo["card"] as PanelContainer
		if card_idx >= occupied_slots.size():
			card.visible = false
			cinfo["char_id"] = ""
			continue

		var f_slot: int = occupied_slots[card_idx]
		var cid: String = CampaignState.formation_slots[f_slot - 1]
		if cid == "" or not combat_ctrl.party_actors.has(cid):
			card.visible = false
			cinfo["char_id"] = ""
			continue

		card.visible = true
		cinfo["char_id"] = cid
		cinfo["formation_slot"] = f_slot

		var cdef: Dictionary = DataDB.get_character(cid)
		var smod: Dictionary = FormationRules.get_slot_modifiers(fdef, f_slot)
		var cname: String = DataDB.loc(str(cdef.get("name_key", cid)))
		var is_ctrl: bool = (CampaignState.controlled_slot == f_slot)
		var display_f_num: int = card_idx + 1
		var role_str: String = str(smod.get("role_title", ""))
		var assist_tag: String = ""
		if combat_ctrl.assist_companion_mode and not is_ctrl:
			if cid == "pei_zhao":
				assist_tag = " [%s]" % key_q_lbl
			elif cid == "shen_qinghe":
				assist_tag = " [%s]" % key_e_lbl
		(cinfo["name_lbl"] as Label).text = "%sF%d %s · %s%s" % ["▶" if is_ctrl else "", display_f_num, cname, role_str, assist_tag]

		var portrait_id: String = str(cdef.get("portrait_id", cid))
		var av_path: String = "res://assets/ui/icons/avatar_%s.png" % portrait_id
		var av_tex_r: TextureRect = cinfo["avatar_tex"] as TextureRect
		av_tex_r.texture = _load_avatar_or_fallback(av_path, portrait_id)

	# 2. 更新灵宠迷你控制条（仅在交战时浮现，平时逛镇零干扰！）
	if CampaignState.active_pet_id != "":
		_pet_bar.visible = combat_ctrl.in_combat
		var pdef: Dictionary = DataDB.get_pet(CampaignState.active_pet_id)
		var stance_cn: String = "协助" if CampaignState.pet_stance == "assist" else ("跟随" if CampaignState.pet_stance == "follow" else "坚守")
		_pet_stance_btn.text = "%s:%s" % [DataDB.loc(str(pdef.get("name_key", ""))), stance_cn]
		_pet_sk1_btn.text = "Ctrl+1 " + DataDB.loc(str(DataDB.get_skill(str(pdef.get("skill_1", ""))).get("name_key", "")))
		_pet_sk2_btn.text = "Ctrl+2 " + DataDB.loc(str(DataDB.get_skill(str(pdef.get("skill_2", ""))).get("name_key", "")))
	else:
		_pet_bar.visible = false

	# 3. 更新主控角色快捷栏图标与 Q/E 协战破招绑定
	var ctrl_id: String = combat_ctrl.get_controlled_char_id()
	var bar: Dictionary = CampaignState.get_member_active_skills(ctrl_id)

	for code_var: Variant in _slot_widgets.keys():
		var code: String = str(code_var)
		var w: Dictionary = _slot_widgets[code] as Dictionary
		var tile: PanelContainer = w["tile"] as PanelContainer
		var icon_r: TextureRect = w["icon"] as TextureRect
		var key_l: Label = w["key_lbl"] as Label
		var disp_key: String = _slot_code_to_keybind_label(code)
		tile.tooltip_text = ""

		if code == "Z":
			w["skill_id"] = "Z"
			key_l.text = key_z_lbl
			icon_r.texture = _load_tex("res://assets/ui/icons/hud_formation_bagua.png")
			w["tip_title"] = "【奇门常驻阵图 · %s】" % key_z_lbl
			w["tip_body"] = "当前阵图：%s。点击或按 %s 展开奇门阵盘切换常驻战阵。" % [fname, key_z_lbl]
			continue
		elif code == "5" or code == "6":
			var pid: String = CampaignState.quick_pill_5_id if code == "5" else CampaignState.quick_pill_6_id
			var idef: Dictionary = DataDB.get_any_item_or_equip(pid)
			var cnt: int = CampaignState.get_item_count(pid)
			w["skill_id"] = pid
			key_l.text = "%s(%d)" % [disp_key, cnt]
			icon_r.texture = _load_tex(str(idef.get("icon", "res://assets/ui/icons/pill_huichun.png")))
			w["tip_title"] = "【%s】（余 %d）" % [DataDB.loc(str(idef.get("name_key", pid))), cnt]
			w["tip_body"] = DataDB.loc(str(idef.get("desc_key", "")))
			continue
		elif code == "G":
			var has_g: bool = CampaignState.unlocked_bond_ultimates.has("ult_qinglian_sword")
			tile.visible = has_g
			if has_g:
				var gsdef: Dictionary = DataDB.get_skill("ult_qinglian_sword")
				w["skill_id"] = "ult_qinglian_sword"
				key_l.text = key_g_lbl
				icon_r.texture = _load_tex(str(gsdef.get("icon", "")))
				w["tip_title"] = "【%s】（%s）" % [DataDB.loc(str(gsdef.get("name_key", ""))), key_g_lbl]
				w["tip_body"] = "%s\n%s" % [_format_skill_stats_line(gsdef), DataDB.loc(str(gsdef.get("desc_key", "")))]
			else:
				w["tip_title"] = ""
				w["tip_body"] = ""
			continue
		elif code == "STUNT":
			var stunt_info: Dictionary = combat_ctrl.get_active_blue_stunt_info()
			var stunt_id: String = str(stunt_info.get("skill_id", ""))
			tile.visible = (stunt_id != "")
			if stunt_id != "":
				var st_def: Dictionary = DataDB.get_skill(stunt_id)
				w["skill_id"] = stunt_id
				w["stunt_owner_id"] = str(stunt_info.get("owner_id", ""))
				key_l.text = "特技"
				icon_r.texture = _load_tex(str(st_def.get("icon", "")))
				w["tip_title"] = "【器物特技 · %s】" % DataDB.loc(str(st_def.get("name_key", "")))
				w["tip_body"] = "%s\n%s" % [_format_skill_stats_line(st_def), DataDB.loc(str(st_def.get("desc_key", "")))]
			else:
				w["skill_id"] = ""
				w["stunt_owner_id"] = ""
				w["tip_title"] = ""
				w["tip_body"] = ""
			continue
		elif code == "Q" and combat_ctrl.assist_companion_mode and ctrl_id == "gu_changqing" and combat_ctrl.party_actors.has("pei_zhao"):
			var q_sdef: Dictionary = DataDB.get_skill("sk_pei_sword_interrupt")
			var q_gu_id: String = str(bar.get("Q", "sk_gu_throat_seal"))
			var q_gu_def: Dictionary = DataDB.get_skill(q_gu_id)
			w["skill_id"] = q_gu_id
			key_l.text = key_q_lbl
			icon_r.texture = _load_tex(str(q_sdef.get("icon", "")))
			w["tip_title"] = "【裴照协战 · 断岳破招】（%s · 无共冷）" % key_q_lbl
			w["tip_body"] = "%s\n唤裴照天降玄铁重剑震击目标，瞬断琥珀金吟唱并重削护体灵罡。" % _format_skill_stats_line(q_gu_def)
			continue
		elif code == "E" and combat_ctrl.assist_companion_mode and ctrl_id == "gu_changqing" and combat_ctrl.party_actors.has("shen_qinghe"):
			var e_sdef: Dictionary = DataDB.get_skill("sk_shen_rejuvenate")
			var e_gu_id: String = str(bar.get("E", "sk_gu_ward_guard"))
			var e_gu_def: Dictionary = DataDB.get_skill(e_gu_id)
			w["skill_id"] = e_gu_id
			key_l.text = key_e_lbl
			icon_r.texture = _load_tex(str(e_sdef.get("icon", "")))
			w["tip_title"] = "【清禾协战 · 青莲净脉】（%s）" % key_e_lbl
			w["tip_body"] = "%s\n唤沈清禾凝结碧玉青莲涤净腐瘴、恢复主控气血，并向周围妖物挂上 6 秒❖木灵母印。" % _format_skill_stats_line(e_gu_def)
			continue

		var sk_id: String = str(bar.get(code, ""))
		w["skill_id"] = sk_id
		if sk_id == "":
			icon_r.texture = null
			key_l.text = disp_key
			w["tip_title"] = ""
			w["tip_body"] = ""
		else:
			var sdef: Dictionary = DataDB.get_skill(sk_id)
			icon_r.texture = _load_tex(str(sdef.get("icon", "")))
			key_l.text = disp_key
			w["tip_title"] = "【%s】(%s · %s)" % [
				DataDB.loc(str(sdef.get("name_key", sk_id))),
				UIThemeBuilder.get_element_dual_badge(str(sdef.get("element", "none"))),
				disp_key,
			]
			w["tip_body"] = "%s\n%s" % [_format_skill_stats_line(sdef), DataDB.loc(str(sdef.get("desc_key", "")))]

	if _hovered_slot_code != "" and _skill_tooltip_panel != null and _skill_tooltip_panel.visible:
		_show_slot_tooltip(_hovered_slot_code)


func _process(delta: float) -> void:
	if combat_ctrl == null:
		return

	var ui_dt: float = minf(delta, 0.05)
	if not SaveManager.reduced_motion:
		_ui_pulse_clock += ui_dt

	if _cutin_root != null and _cutin_root.visible:
		_cutin_timer = maxf(0.0, _cutin_timer - ui_dt)
		if _cutin_timer <= 0.0:
			_cutin_root.visible = false
		else:
			var prog_ci: float = 1.0 - (_cutin_timer / maxf(0.1, _cutin_duration))
			var slide_x: float = 0.0
			if not SaveManager.reduced_motion:
				if prog_ci < 0.14:
					slide_x = lerpf(-84.0, 0.0, prog_ci / 0.14)
				elif prog_ci > 0.80:
					slide_x = lerpf(0.0, 28.0, (prog_ci - 0.80) / 0.20)
			_cutin_root.offset_left = 20.0 + slide_x
			_cutin_root.offset_right = 584.0 + slide_x
			_cutin_root.modulate.a = 1.0 if prog_ci < 0.78 else clampf((1.0 - prog_ci) / 0.22, 0.0, 1.0)

	_pause_banner.visible = combat_ctrl.tactical_paused
	var status_parts: PackedStringArray = PackedStringArray()
	if combat_ctrl.stealth_timer > 0.0:
		status_parts.append("【敛息潜行 %.1fs】" % combat_ctrl.stealth_timer)
	if combat_ctrl.preemptive_buff_timer > 0.0:
		status_parts.append("【先机破袭 %.1fs】" % combat_ctrl.preemptive_buff_timer)
	if bool(CampaignState.world_flags.get("peddler_gem_bought", false)):
		if bool(CampaignState.world_flags.get("met_pei_zhao", false)):
			status_parts.append("【剑魄·分光归元】")
		else:
			status_parts.append("【剑魄·吞铁分光】")
	if not CampaignState.active_elixir.is_empty():
		var el_id: String = str(CampaignState.active_elixir.get("item_id", ""))
		var el_name: String = DataDB.loc(str(DataDB.get_any_item_or_equip(el_id).get("name_key", el_id)))
		status_parts.append("【%s %dm】" % [el_name, int(ceil(float(CampaignState.active_elixir.get("remaining_sec", 0.0)) / 60.0))])
	_status_buff_lbl.text = "   ".join(status_parts)

	var fid_cur: String = CampaignState.active_formation_id
	var fname_cur: String = DataDB.loc(str(DataDB.get_formation(fid_cur).get("name_key", fid_cur)))
	_formation_plaque.text = _get_formation_plaque_text(fid_cur, fname_cur)

	# 1. 实时刷新左下剑主佩印与 Q/E 协战简条气血/真元
	var all_healthy: bool = true
	for cinfo: Dictionary in _party_cards:
		var cid: String = str(cinfo.get("char_id", ""))
		if cid == "" or not combat_ctrl.party_actors.has(cid):
			continue
		var pa: BattleActor = combat_ctrl.party_actors[cid] as BattleActor
		var pu: Dictionary = combat_ctrl.unit_states.get(cid, {}) as Dictionary
		var pm: Dictionary = CampaignState.party_members.get(cid, {}) as Dictionary
		var hp_r: float = clampf(float(pa.hp) / float(maxi(1, pa.max_hp)), 0.0, 1.0)
		var mp_r: float = clampf(float(pa.mp) / float(maxi(1, pa.max_mp)), 0.0, 1.0)
		if hp_r < 0.90:
			all_healthy = false

		(cinfo["hp_fill"] as ColorRect).size.x = float(cinfo["hp_max_w"]) * hp_r
		(cinfo["hp_lbl"] as Label).text = "%s %d/%d%s" % [
			tr("TERM_HP"), pa.hp, pa.max_hp,
			(" (+%d盾)" % int(pa.shield)) if pa.shield >= 1.0 else ""
		]
		(cinfo["mp_fill"] as ColorRect).size.x = float(cinfo["mp_max_w"]) * mp_r
		(cinfo["mp_lbl"] as Label).text = "%s %d/%d%s" % [
			tr("TERM_MP"), pa.mp, pa.max_mp,
			(" [瘴×%d]" % pa.miasma_stacks) if pa.miasma_stacks > 0 else ""
		]

		var av_tex_r: TextureRect = cinfo["avatar_tex"] as TextureRect
		var av_frame_r: TextureRect = cinfo["avatar_frame"] as TextureRect
		var banner_sb: StyleBoxFlat = cinfo["banner_sb"] as StyleBoxFlat
		var card_sb_live: StyleBoxFlat = cinfo.get("card_sb", null) as StyleBoxFlat
		av_tex_r.modulate = Color.WHITE if pa.alive else Color(0.45, 0.42, 0.40, 0.90)
		var is_mo: bool = (combat_ctrl.hovered_ally_id == cid)
		var is_leader: bool = (int(cinfo.get("formation_slot", 0)) == CampaignState.controlled_slot)
		if is_mo:
			av_frame_r.modulate = Color("#74F0C2")
			banner_sb.border_color = Color("#74F0C2")
			if card_sb_live != null:
				card_sb_live.border_color = Color("#74F0C2")
		elif is_leader:
			av_frame_r.modulate = Color("#FCE6A4")
			banner_sb.border_color = Color(0.84, 0.68, 0.36, 0.65)
			if card_sb_live != null:
				card_sb_live.border_color = Color("#D6A85A")
		else:
			av_frame_r.modulate = Color.WHITE
			banner_sb.border_color = Color(0.45, 0.56, 0.54, 0.42)
			if card_sb_live != null:
				card_sb_live.border_color = Color("#4C726A")

		_refresh_party_buff_badges(cinfo["buff_badges"] as Array[Dictionary], pa, pu, pm)

	# 2. 灵宠 Ctrl+1 / Ctrl+2 实时冷却更新（仅在交战时展示）
	_pet_bar.visible = (CampaignState.active_pet_id != "" and combat_ctrl.in_combat)
	if _pet_bar.visible and combat_ctrl.pet_actor != null:
		var pdef_live: Dictionary = DataDB.get_pet(CampaignState.active_pet_id)
		var p_u: Dictionary = combat_ctrl.unit_states.get(combat_ctrl.pet_actor.actor_id, {}) as Dictionary
		var p_cds: Dictionary = p_u.get("cooldowns", {}) as Dictionary
		var sk1_id: String = str(pdef_live.get("skill_1", ""))
		var sk2_id: String = str(pdef_live.get("skill_2", ""))
		var sk1_nm: String = DataDB.loc(str(DataDB.get_skill(sk1_id).get("name_key", "")))
		var sk2_nm: String = DataDB.loc(str(DataDB.get_skill(sk2_id).get("name_key", "")))
		var rem1: float = float(p_cds.get(sk1_id, 0.0))
		var rem2: float = float(p_cds.get(sk2_id, 0.0))
		_pet_sk1_btn.text = ("Ctrl+1 %s(%.0fs)" % [sk1_nm, rem1]) if rem1 > 0.05 else ("Ctrl+1 " + sk1_nm)
		_pet_sk2_btn.text = ("Ctrl+2 %s(%.0fs)" % [sk2_nm, rem2]) if rem2 > 0.05 else ("Ctrl+2 " + sk2_nm)

	# 3. 脱战微隐呼吸（0.88~1.0）
	var target_alpha: float = 1.0
	if not combat_ctrl.in_combat and combat_ctrl.out_of_combat_sec >= 4.0 and all_healthy and not _hud_hovered and not _quick_drawer.visible:
		target_alpha = 0.88
	_fade_alpha = move_toward(_fade_alpha, target_alpha, delta * 2.2)
	_party_box.modulate.a = _fade_alpha
	_bottom_cluster.modulate.a = _fade_alpha

	# 4. 实时刷新主控角色施法条与快捷栏金色扇形 GCD/CD 转圈 + 资源置灰 + 五行相生金框
	var ctrl_id: String = combat_ctrl.get_controlled_char_id()
	var ctrl_pa: BattleActor = combat_ctrl.get_controlled_actor()
	if _player_cast_box != null:
		if ctrl_pa != null and ctrl_pa.alive and ctrl_pa.is_casting and ctrl_pa.cast_duration > 0.01:
			_player_cast_box.visible = true
			var pc_ratio: float = clampf(ctrl_pa.cast_progress / ctrl_pa.cast_duration, 0.0, 1.0)
			_player_cast_fill.size.x = _player_cast_max_w * pc_ratio
			var pc_rem: float = maxf(0.0, ctrl_pa.cast_duration - ctrl_pa.cast_progress)
			var c_sk_id: String = str((combat_ctrl.unit_states.get(ctrl_id, {}) as Dictionary).get("cast_skill_id", ""))
			var c_elem: String = str(DataDB.get_skill(c_sk_id).get("element", "wood"))
			_player_cast_fill.color = UIThemeBuilder.get_element_color(c_elem) if c_elem != "none" else Color("#489E8A")
			_player_cast_lbl.text = "吟唱 · %s  %.1fs" % [ctrl_pa.cast_skill_name, pc_rem]
		else:
			_player_cast_box.visible = false

	# 0.5 延迟 180ms 技能悬停提示与左肩瞬身冷却微签
	if _pending_tooltip_slot != "":
		_tooltip_delay_timer -= ui_dt
		if _tooltip_delay_timer <= 0.0:
			var show_code: String = _pending_tooltip_slot
			_pending_tooltip_slot = ""
			_tooltip_delay_timer = 0.0
			_show_slot_tooltip(show_code)

	if _dash_cd_pill != null and _dash_cd_lbl != null:
		var show_dash: bool = combat_ctrl.in_combat or combat_ctrl.dash_cd_timer > 0.05
		_dash_cd_pill.visible = show_dash
		if show_dash:
			var d_key: String = InputRouter.get_key_label("dash_evade")
			if combat_ctrl.dash_cd_timer > 0.05:
				_dash_cd_lbl.text = "%s 瞬身 · %.1fs" % [d_key, combat_ctrl.dash_cd_timer]
				_dash_cd_lbl.add_theme_color_override("font_color", Color("#E8C478"))
			else:
				_dash_cd_lbl.text = "%s 瞬身 · 就绪" % d_key
				_dash_cd_lbl.add_theme_color_override("font_color", Color("#9CE6CA"))

	var cu: Dictionary = combat_ctrl.unit_states.get(ctrl_id, {}) as Dictionary
	var gcd_rem: float = float(cu.get("gcd_timer", 0.0))
	var gcd_tot: float = maxf(0.001, float(cu.get("gcd_total", StatLedger.BASE_GCD_SEC)))
	var cds: Dictionary = cu.get("cooldowns", {}) as Dictionary
	var cd_tots: Dictionary = cu.get("cooldown_totals", {}) as Dictionary

	var locked_ea: BattleActor = null
	var any_interruptible_cast: bool = false
	for ea: BattleActor in combat_ctrl.enemy_actors:
		if ea.alive:
			if ea.actor_id == combat_ctrl.locked_enemy_id:
				locked_ea = ea
			if combat_ctrl.in_combat and ea.is_casting and ea.cast_interruptible:
				any_interruptible_cast = true
	var seal_elem: String = locked_ea.mother_seal_element if (locked_ea != null and locked_ea.mother_seal_timer > 0.0) else ""

	for code_var: Variant in _slot_widgets.keys():
		var code: String = str(code_var)
		var w: Dictionary = _slot_widgets[code] as Dictionary
		var sk_id: String = str(w.get("skill_id", ""))
		var cd_rad: RadialCooldownOverlay = w["cd_radial"] as RadialCooldownOverlay
		var cd_l: Label = w["cd_lbl"] as Label
		var mp_l: Label = w.get("mp_lbl", null) as Label
		var key_l: Label = w["key_lbl"] as Label
		var rim_sb: StyleBoxFlat = w["rim_sb"] as StyleBoxFlat
		var icon_r: TextureRect = w["icon"] as TextureRect
		var tile_n: PanelContainer = w["tile"] as PanelContainer
		var is_hovered_slot: bool = bool(w.get("hovered", false))
		var press_t: float = float(_slot_press_timers.get(code, 0.0))
		if press_t > 0.0:
			press_t = maxf(0.0, press_t - ui_dt)
			if press_t <= 0.0:
				_slot_press_timers.erase(code)
			else:
				_slot_press_timers[code] = press_t
		tile_n.modulate = Color(1.16, 1.12, 1.02, 1.0) if press_t > 0.0 else (Color(1.07, 1.05, 1.01, 1.0) if is_hovered_slot else Color.WHITE)
		cd_rad.step_gleam(delta)

		if code == "5" or code == "6":
			var p_idef: Dictionary = DataDB.get_any_item_or_equip(sk_id)
			var is_talisman: bool = (str(p_idef.get("category", "")) == "talisman")
			var p_rem: float = 0.0 if is_talisman else combat_ctrl.pill_cooldown_timer
			var p_tot: float = maxf(0.001, combat_ctrl.pill_cooldown_total)
			var p_cnt: int = CampaignState.get_item_count(sk_id)
			cd_rad.set_sweep((p_rem / p_tot) if p_rem > 0.05 else 0.0, false)
			cd_l.text = ("%.0fs" % p_rem) if p_rem > 0.05 else ""
			if mp_l != null:
				mp_l.text = ""
			key_l.add_theme_color_override("font_color", Color("#EADBC2"))
			icon_r.modulate = Color(0.45, 0.45, 0.45, 0.78) if p_cnt <= 0 else Color.WHITE
			rim_sb.border_color = Color("#74E0B8") if (is_talisman and combat_ctrl.stealth_timer > 0.0) else (UIThemeBuilder.COL_GILT_BRIGHT if is_hovered_slot else UIThemeBuilder.COL_BRONZE_DIM)
			rim_sb.set_border_width_all(2 if ((is_talisman and combat_ctrl.stealth_timer > 0.0) or is_hovered_slot) else 1)
			continue
		if sk_id == "" or code == "Z":
			cd_rad.set_sweep(0.0, false)
			cd_l.text = ""
			if mp_l != null:
				mp_l.text = ""
			key_l.add_theme_color_override("font_color", Color("#EADBC2"))
			icon_r.modulate = Color.WHITE
			rim_sb.border_color = UIThemeBuilder.COL_GILT_BRIGHT if is_hovered_slot else UIThemeBuilder.COL_BRONZE_DIM
			rim_sb.set_border_width_all(2 if is_hovered_slot else 1)
			continue

		var sdef: Dictionary = DataDB.get_skill(sk_id)
		var slot_u: Dictionary = cu
		var slot_pa: BattleActor = ctrl_pa
		var slot_cds: Dictionary = cds
		var slot_cd_tots: Dictionary = cd_tots
		var slot_gcd_rem: float = gcd_rem
		var slot_gcd_tot: float = gcd_tot
		if code == "STUNT":
			var live_st: Dictionary = combat_ctrl.get_active_blue_stunt_info()
			var st_owner: String = str(live_st.get("owner_id", str(w.get("stunt_owner_id", ctrl_id))))
			if st_owner != "" and combat_ctrl.unit_states.has(st_owner):
				slot_u = combat_ctrl.unit_states[st_owner] as Dictionary
				slot_pa = combat_ctrl.party_actors.get(st_owner, ctrl_pa) as BattleActor
				slot_cds = slot_u.get("cooldowns", {}) as Dictionary
				slot_cd_tots = slot_u.get("cooldown_totals", {}) as Dictionary
				slot_gcd_rem = float(slot_u.get("gcd_timer", 0.0))
				slot_gcd_tot = maxf(0.001, float(slot_u.get("gcd_total", StatLedger.BASE_GCD_SEC)))

		var sk_cd: float = float(slot_cds.get(sk_id, 0.0))
		var uses_gcd: bool = bool(sdef.get("uses_gcd", true))
		var gcd_part: float = slot_gcd_rem if uses_gcd else 0.0
		var eff_rem: float = maxf(sk_cd, gcd_part)

		var sk_tot: float = maxf(sk_cd, float(slot_cd_tots.get(sk_id, maxf(0.001, float(sdef.get("cooldown_sec", slot_gcd_tot))))))
		var sk_ratio: float = (sk_cd / maxf(0.001, sk_tot)) if sk_cd > 0.001 else 0.0
		var gcd_ratio: float = (gcd_part / maxf(0.001, slot_gcd_tot)) if gcd_part > 0.001 else 0.0
		var sweep_ratio: float = maxf(sk_ratio, gcd_ratio)

		if eff_rem > 0.05 and sweep_ratio > 0.005:
			var is_gcd_only: bool = (gcd_ratio >= sk_ratio and sk_cd <= gcd_part)
			cd_rad.set_sweep(sweep_ratio, is_gcd_only)
			cd_l.text = "%.1fs" % eff_rem
		else:
			cd_rad.set_sweep(0.0, false)
			cd_l.text = ""

		# 真元或同调气机不足时柔和置灰，并展示右上角 16px 真元消耗微标
		var mp_need: int = int(sdef.get("mp_cost", 0))
		var att_need: float = float(sdef.get("attunement_cost", 0.0))
		var affordable: bool = true
		if slot_pa != null and mp_need > 0 and slot_pa.mp < mp_need:
			affordable = false
		if att_need > 0.0 and combat_ctrl.team_attunement < att_need:
			affordable = false
		if mp_l != null:
			if mp_need > 0 and cd_l.text == "":
				mp_l.text = str(mp_need)
				mp_l.add_theme_color_override("font_color", Color("#9CE0F4") if affordable else Color("#F28878"))
			else:
				mp_l.text = ""
		icon_r.modulate = Color.WHITE if affordable else Color(0.46, 0.50, 0.56, 0.82)

		var tgt_type: String = str(sdef.get("target_type", "enemy"))
		var out_of_range: bool = false
		if tgt_type == "enemy" and locked_ea != null and locked_ea.alive and slot_pa != null and slot_pa.alive:
			var rng_px: float = float(sdef.get("range_px", 240.0))
			if rng_px > 1.0 and GroundMetric.ground_dist_px(slot_pa.position, locked_ea.position) > rng_px + 42.0:
				out_of_range = true
		key_l.add_theme_color_override("font_color", Color("#F08A78") if out_of_range else Color("#EADBC2"))

		var s_elem: String = str(sdef.get("element", "none"))
		var is_enemy_dmg_skill: bool = (tgt_type == "enemy" and float(sdef.get("power_coeff", 0.0)) > 0.0)
		var syn_ready: bool = false
		if is_enemy_dmg_skill and seal_elem != "" and RtwpSimStep.ELEMENT_SYNERGY_MAP.has(seal_elem):
			var child_e: String = str((RtwpSimStep.ELEMENT_SYNERGY_MAP[seal_elem] as Dictionary).get("child", ""))
			syn_ready = (child_e == s_elem)

		var rej_t: float = float(_slot_reject_timers.get(code, 0.0))
		if rej_t > 0.0:
			rej_t = maxf(0.0, rej_t - delta)
			if rej_t <= 0.0:
				_slot_reject_timers.erase(code)
				icon_r.position.x = 0.0
			else:
				_slot_reject_timers[code] = rej_t
				var shake_amp: float = 0.0 if SaveManager.reduced_motion else (3.5 * (rej_t / 0.24))
				icon_r.position.x = sin(rej_t * 58.0) * shake_amp
				icon_r.modulate = icon_r.modulate.lerp(Color(1.0, 0.42, 0.36, 1.0), 0.55)
		else:
			if absf(icon_r.position.x) > 0.01:
				icon_r.position.x = 0.0

		if rej_t > 0.0:
			rim_sb.border_color = Color("#E45646")
			rim_sb.set_border_width_all(3)
		elif press_t > 0.0:
			rim_sb.border_color = UIThemeBuilder.COL_GILT_BRIGHT
			rim_sb.set_border_width_all(3)
		elif code == "Q" and any_interruptible_cast and eff_rem <= 0.05 and affordable:
			rim_sb.border_color = Color("#E2A84B")
			rim_sb.set_border_width_all(3)
		elif code == "G" and combat_ctrl.team_attunement >= 100.0 and eff_rem <= 0.05:
			rim_sb.border_color = Color("#74F0C2")
			rim_sb.set_border_width_all(2)
		elif syn_ready and eff_rem <= 0.05 and affordable:
			rim_sb.border_color = UIThemeBuilder.COL_GILT_BRIGHT
			rim_sb.set_border_width_all(2)
		elif code == "STUNT":
			rim_sb.border_color = Color("#8FD4E8")
			rim_sb.set_border_width_all(2)
		elif is_hovered_slot:
			rim_sb.border_color = UIThemeBuilder.COL_BRONZE_GOLD
			rim_sb.set_border_width_all(2)
		else:
			rim_sb.border_color = UIThemeBuilder.COL_BRONZE_DIM
			rim_sb.set_border_width_all(1)

	# 5. 同调气机槽刷新
	_attunement_wrap.visible = combat_ctrl.in_combat or (combat_ctrl.out_of_combat_sec < 2.5 and combat_ctrl.team_attunement >= 0.5)
	if _attunement_wrap.visible:
		var att_r: float = clampf(combat_ctrl.team_attunement / RtwpSimStep.MAX_ATTUNEMENT, 0.0, 1.0)
		_attunement_fill.size.x = 300.0 * att_r
		var att_suffix: String = ""
		if combat_ctrl.team_attunement >= 100.0:
			_attunement_sb.border_color = Color("#74F0C2")
			if CampaignState.unlocked_bond_ultimates.has("ult_qinglian_sword"):
				att_suffix = " 【按 %s 合击】" % _slot_code_to_keybind_label("G")
			else:
				att_suffix = " （夜话领悟）"
		else:
			_attunement_sb.border_color = Color("#B89250")
		_attunement_lbl.text = "❖ %s: %d/100%s" % [
			tr("TERM_ATTUNEMENT"),
			int(floor(combat_ctrl.team_attunement)),
			att_suffix
		]

	# 6. 顶部首领大匾额实时刷新
	if _tracked_boss != null and is_instance_valid(_tracked_boss) and _tracked_boss.alive:
		_boss_panel.visible = true
		if _tracked_boss.actor_id.begins_with("boss_mist_wolf_king"):
			_boss_title_lbl.text = "【首领】%s · 道影侵蚀" % _tracked_boss.display_name
		else:
			_boss_title_lbl.text = "【首领】%s" % _tracked_boss.display_name

		var bhp_r: float = clampf(float(_tracked_boss.hp) / float(maxi(1, _tracked_boss.max_hp)), 0.0, 1.0)
		_boss_hp_fill.size.x = 578.0 * bhp_r
		_boss_hp_lbl.text = "%s  %d / %d" % [tr("TERM_HP"), _tracked_boss.hp, _tracked_boss.max_hp]

		if _tracked_boss.stagger_timer > 0.0:
			_boss_ward_fill.size.x = 578.0
			_boss_ward_fill.color = Color("#B5802C")
			_boss_ward_lbl.text = "【气机破绽 · 承伤剧增】剩余 %.1fs" % _tracked_boss.stagger_timer
		else:
			var bw_r: float = clampf(_tracked_boss.ward_current / maxf(1.0, _tracked_boss.ward_max), 0.0, 1.0)
			_boss_ward_fill.size.x = 578.0 * bw_r
			_boss_ward_fill.color = UIThemeBuilder.get_element_color(_tracked_boss.ward_element)
			_boss_ward_lbl.text = "%s %s  %d / %d" % [
				UIThemeBuilder.get_element_dual_badge(_tracked_boss.ward_element),
				tr("TERM_WARD"),
				int(round(_tracked_boss.ward_current)),
				int(round(_tracked_boss.ward_max))
			]

		var boss_u: Dictionary = combat_ctrl.unit_states.get(_tracked_boss.actor_id, {}) as Dictionary if combat_ctrl != null else {}
		var has_seal_b: bool = _tracked_boss.mother_seal_element != "" and _tracked_boss.mother_seal_timer > 0.0
		var has_lk_b: bool = _tracked_boss.lockout_timer > 0.0
		var debuff_tags: Array[String] = []
		if float(boss_u.get("slow_timer", 0.0)) > 0.0:
			debuff_tags.append("缓速 %.1fs" % float(boss_u.get("slow_timer", 0.0)))
		if float(boss_u.get("atk_slow_timer", 0.0)) > 0.0:
			debuff_tags.append("滞攻 %.1fs" % float(boss_u.get("atk_slow_timer", 0.0)))
		if float(boss_u.get("dot_timer", 0.0)) > 0.0:
			debuff_tags.append("持续伤 %.1fs" % float(boss_u.get("dot_timer", 0.0)))
		var has_db_b: bool = not debuff_tags.is_empty()
		if _boss_status_row != null:
			_boss_status_row.visible = has_seal_b or has_lk_b or has_db_b
			if has_seal_b:
				var seal_col: Color = UIThemeBuilder.get_element_color(_tracked_boss.mother_seal_element)
				_boss_seal_sb.border_color = seal_col
				_boss_seal_lbl.add_theme_color_override("font_color", seal_col)
				_boss_seal_lbl.text = "【母印 · %s %.1fs】" % [
					UIThemeBuilder.get_element_dual_badge(_tracked_boss.mother_seal_element),
					_tracked_boss.mother_seal_timer
				]
			_boss_seal_badge.visible = has_seal_b
			if has_lk_b:
				_boss_lockout_lbl.text = "【破功封脉 %.1fs】" % _tracked_boss.lockout_timer
			_boss_lockout_badge.visible = has_lk_b
			if has_db_b:
				_boss_debuff_lbl.text = " · ".join(debuff_tags)
			_boss_debuff_badge.visible = has_db_b

		if _tracked_boss.is_casting and _tracked_boss.cast_duration > 0.0:
			_boss_cast_box.visible = true
			var bc_r: float = clampf(_tracked_boss.cast_progress / _tracked_boss.cast_duration, 0.0, 1.0)
			_boss_cast_fill.size.x = 576.0 * bc_r
			var rem_cast: float = maxf(0.0, _tracked_boss.cast_duration - _tracked_boss.cast_progress)
			if _tracked_boss.cast_interruptible:
				_boss_cast_fill.color = UIThemeBuilder.COL_CAST_AMBER
				_boss_cast_sb.border_color = Color("#F5D580")
				_boss_cast_lbl.text = "吟唱: %s（按 %s 可打断！ %.1fs）" % [_tracked_boss.cast_skill_name, _slot_code_to_keybind_label("Q"), rem_cast]
			else:
				_boss_cast_fill.color = UIThemeBuilder.COL_CAST_LOCKED
				_boss_cast_sb.border_color = Color("#D45A52")
				if rem_cast <= 0.02:
					_boss_cast_lbl.text = "危招落下: %s（速躲圈！）" % _tracked_boss.cast_skill_name
				else:
					_boss_cast_lbl.text = "危招: %s（不可打断·速躲圈 %.1fs）" % [_tracked_boss.cast_skill_name, rem_cast]
		else:
			_boss_cast_box.visible = false
	else:
		_boss_panel.visible = false

	# 6.5 非首领战锁定普通敌方时，顶部居中精简目标框实时刷新
	if _target_panel != null:
		if not _boss_panel.visible and locked_ea != null and is_instance_valid(locked_ea) and locked_ea.alive:
			_target_panel.visible = true
			_target_title_lbl.text = locked_ea.display_name
			var thp_r: float = clampf(float(locked_ea.hp) / float(maxi(1, locked_ea.max_hp)), 0.0, 1.0)
			_target_hp_fill.size.x = 386.0 * thp_r
			_target_hp_lbl.text = "%s %d / %d" % [tr("TERM_HP"), locked_ea.hp, locked_ea.max_hp]

			var has_tseal: bool = locked_ea.mother_seal_element != "" and locked_ea.mother_seal_timer > 0.0
			_target_seal_lbl.visible = has_tseal
			if has_tseal:
				_target_seal_lbl.text = "【%s %.1fs】" % [UIThemeBuilder.get_element_dual_badge(locked_ea.mother_seal_element), locked_ea.mother_seal_timer]
				_target_seal_lbl.add_theme_color_override("font_color", UIThemeBuilder.get_element_color(locked_ea.mother_seal_element))

			var has_tward: bool = locked_ea.ward_max > 0.0
			_target_ward_wrap.visible = has_tward
			if has_tward:
				if locked_ea.stagger_timer > 0.0:
					_target_ward_fill.size.x = 386.0
					_target_ward_fill.color = Color("#B5802C")
					_target_ward_lbl.text = "气机破绽 %.1fs" % locked_ea.stagger_timer
				else:
					var tw_r: float = clampf(locked_ea.ward_current / maxf(1.0, locked_ea.ward_max), 0.0, 1.0)
					_target_ward_fill.size.x = 386.0 * tw_r
					_target_ward_fill.color = UIThemeBuilder.get_element_color(locked_ea.ward_element)
					_target_ward_lbl.text = "%s %d/%d" % [UIThemeBuilder.get_element_dual_badge(locked_ea.ward_element), int(round(locked_ea.ward_current)), int(round(locked_ea.ward_max))]

			var is_tcast: bool = locked_ea.is_casting and locked_ea.cast_duration > 0.0
			_target_cast_box.visible = is_tcast
			if is_tcast:
				var tc_r: float = clampf(locked_ea.cast_progress / locked_ea.cast_duration, 0.0, 1.0)
				_target_cast_fill.size.x = 386.0 * tc_r
				var tc_rem: float = maxf(0.0, locked_ea.cast_duration - locked_ea.cast_progress)
				_target_cast_fill.color = UIThemeBuilder.COL_CAST_AMBER if locked_ea.cast_interruptible else UIThemeBuilder.COL_CAST_LOCKED
				_target_cast_lbl.text = "%s（%s %.1fs）" % [locked_ea.cast_skill_name, ("按 %s 打断" % _slot_code_to_keybind_label("Q")) if locked_ea.cast_interruptible else "不可打断", tc_rem]
		else:
			_target_panel.visible = false

	if _minimap_canvas != null:
		_minimap_canvas.queue_redraw()


func _refresh_party_buff_badges(
	badges: Array[Dictionary],
	pa: BattleActor,
	pu: Dictionary,
	pm: Dictionary
) -> void:
	var active_entries: Array[Dictionary] = []
	if pa.miasma_stacks > 0:
		var pulse_a: float = 1.0 if SaveManager.reduced_motion else (0.72 + 0.28 * sin(_ui_pulse_clock * 7.5))
		active_entries.append({"icon": "res://assets/ui/icons/herb_corrupt.png", "col": Color(0.79, 0.47, 0.87, pulse_a)})
	if int(pm.get("meridian_bruise", 0)) > 0:
		active_entries.append({"icon": "res://assets/ui/icons/pill_burnt.png", "col": Color("#B84332")})
	if pa.shield >= 1.0:
		active_entries.append({"icon": "res://assets/ui/icons/sk_lotus_shield.png", "col": Color("#8CE0D4")})
	if float(pu.get("dr_buff_timer", 0.0)) > 0.0 and active_entries.size() < 3:
		active_entries.append({"icon": "res://assets/ui/icons/sk_taunt_bell.png", "col": Color("#D6A85A")})
	if float(pu.get("hot_timer", 0.0)) > 0.0 and active_entries.size() < 3:
		active_entries.append({"icon": "res://assets/ui/icons/sk_wood_heal.png", "col": Color("#58C496")})
	if float(pu.get("miasma_immune_timer", 0.0)) > 0.0 and active_entries.size() < 3:
		active_entries.append({"icon": "res://assets/ui/icons/pill_qingmu.png", "col": Color("#74E0B8")})

	for idx: int in range(badges.size()):
		var b_dict: Dictionary = badges[idx]
		var bp: PanelContainer = b_dict["panel"] as PanelContainer
		if idx < active_entries.size():
			var ent: Dictionary = active_entries[idx]
			bp.visible = true
			(b_dict["sb"] as StyleBoxFlat).border_color = ent["col"] as Color
			(b_dict["icon"] as TextureRect).texture = _load_tex(str(ent["icon"]))
		else:
			bp.visible = false


func _draw_minimap() -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, _minimap_canvas.size)
	var is_cave: bool = (CampaignState.current_zone_id == "cangmu_cave")
	# 绢本旧宣底色（古窟呈幽青石绿绢底，镇巷山道呈暖褐旧绢底，彻底淘汰灰黑调试网格！）
	var silk_bg: Color = Color("#25302D") if is_cave else Color("#BEB097")
	var silk_edge: Color = Color("#18201E") if is_cave else Color("#A5957A")
	_minimap_canvas.draw_rect(rect, silk_edge, true)
	_minimap_canvas.draw_rect(rect.grow(-4.0), silk_bg, true)

	# 淡青绿山水等高墨晕与右上角古罗盘暗纹
	var contour_col: Color = Color(0.38, 0.58, 0.50, 0.22) if is_cave else Color(0.27, 0.43, 0.37, 0.20)
	_minimap_canvas.draw_arc(Vector2(34.0, 22.0), 28.0, 0.15, 2.35, 16, contour_col, 2.0, true)
	_minimap_canvas.draw_arc(Vector2(rect.size.x - 46.0, rect.size.y - 18.0), 34.0, 3.35, 5.65, 16, contour_col, 2.0, true)
	var comp_c: Vector2 = Vector2(rect.size.x - 16.0, 15.0)
	var comp_ink: Color = Color(0.76, 0.66, 0.46, 0.45) if is_cave else Color(0.32, 0.25, 0.18, 0.42)
	_minimap_canvas.draw_arc(comp_c, 8.0, 0.0, TAU, 20, comp_ink, 1.1, true)
	_minimap_canvas.draw_line(comp_c + Vector2(-9.5, 0.0), comp_c + Vector2(9.5, 0.0), comp_ink, 1.0)
	_minimap_canvas.draw_line(comp_c + Vector2(0.0, -9.5), comp_c + Vector2(0.0, 9.5), comp_ink, 1.0)
	_minimap_canvas.draw_line(comp_c, comp_c + Vector2(0.0, -7.5), Color(0.72, 0.25, 0.19, 0.78), 1.8)

	if combat_ctrl == null:
		_minimap_canvas.draw_rect(rect, UIThemeBuilder.COL_BRONZE_DIM, false, 1.5)
		return

	var scale_x: float = rect.size.x / 2400.0
	var scale_y: float = rect.size.y / 1400.0

	var road_fill: Color = Color(0.34, 0.42, 0.39, 0.84) if is_cave else Color(0.84, 0.79, 0.69, 0.82)
	var road_ink: Color = Color(0.56, 0.68, 0.62, 0.48) if is_cave else Color(0.34, 0.28, 0.22, 0.56)
	for rpoly: PackedVector2Array in _mm_roads:
		if rpoly.size() >= 3:
			var scaled_pts: PackedVector2Array = PackedVector2Array()
			for pt: Vector2 in rpoly:
				scaled_pts.append(Vector2(clampf(pt.x * scale_x, 2.0, rect.size.x - 2.0), clampf(pt.y * scale_y, 2.0, rect.size.y - 2.0)))
			_minimap_canvas.draw_colored_polygon(scaled_pts, road_fill)
			var closed_pts: PackedVector2Array = scaled_pts.duplicate()
			closed_pts.append(scaled_pts[0])
			_minimap_canvas.draw_polyline(closed_pts, road_ink, 1.1, true)

	if CampaignState.current_zone_id == "tingyu_town":
		var yaolu_wall_pts: PackedVector2Array = PackedVector2Array([
			Vector2(916.0 * scale_x, 620.0 * scale_y),
			Vector2(1340.0 * scale_x, 416.0 * scale_y),
			Vector2(1742.0 * scale_x, 607.0 * scale_y),
			Vector2(1336.0 * scale_x, 822.0 * scale_y),
			Vector2(916.0 * scale_x, 620.0 * scale_y),
		])
		_minimap_canvas.draw_colored_polygon(
			PackedVector2Array([yaolu_wall_pts[0], yaolu_wall_pts[1], yaolu_wall_pts[2], yaolu_wall_pts[3]]),
			Color(0.76, 0.71, 0.60, 0.68)
		)
		_minimap_canvas.draw_polyline(yaolu_wall_pts, Color(0.28, 0.23, 0.18, 0.85), 1.4, true)

	# 宋明青瓦飞檐屋脊剪影（替代生硬灰方块）
	var roof_fill: Color = Color(0.24, 0.29, 0.31, 0.92)
	var roof_eave: Color = Color(0.13, 0.15, 0.16, 0.95)
	var roof_ridge: Color = Color(0.74, 0.66, 0.52, 0.82)
	for brect: Rect2 in _mm_buildings:
		var bx: float = clampf(brect.position.x * scale_x, 3.0, rect.size.x - 13.0)
		var by: float = clampf(brect.position.y * scale_y, 3.0, rect.size.y - 10.0)
		var bw: float = clampf(maxf(10.0, brect.size.x * scale_x), 10.0, rect.size.x - bx - 3.0)
		var bh: float = clampf(maxf(7.5, brect.size.y * scale_y), 7.5, rect.size.y - by - 3.0)
		var roof_pts: PackedVector2Array = PackedVector2Array([
			Vector2(bx + 1.8, by),
			Vector2(bx + bw - 1.8, by),
			Vector2(bx + bw + 1.2, by + bh * 0.55),
			Vector2(bx + bw - 0.6, by + bh),
			Vector2(bx + 0.6, by + bh),
			Vector2(bx - 1.2, by + bh * 0.55),
		])
		_minimap_canvas.draw_colored_polygon(roof_pts, roof_fill)
		var roof_closed: PackedVector2Array = roof_pts.duplicate()
		roof_closed.append(roof_pts[0])
		_minimap_canvas.draw_polyline(roof_closed, roof_eave, 1.1, true)
		_minimap_canvas.draw_line(
			Vector2(bx + 2.2, by + bh * 0.46),
			Vector2(bx + bw - 2.2, by + bh * 0.46),
			roof_ridge,
			1.1,
			true
		)

	for p_pt: Vector2 in _mm_portals:
		var mp: Vector2 = Vector2(clampf(p_pt.x * scale_x, 6.0, rect.size.x - 6.0), clampf(p_pt.y * scale_y, 6.0, rect.size.y - 6.0))
		_minimap_canvas.draw_rect(Rect2(mp - Vector2(4.5, 4.5), Vector2(9.0, 9.0)), Color(0.18, 0.14, 0.10, 0.92), true)
		_minimap_canvas.draw_rect(Rect2(mp - Vector2(3.5, 3.5), Vector2(7.0, 7.0)), UIThemeBuilder.COL_BRONZE_GOLD, true)

	for st_pt: Vector2 in _mm_steles:
		var sp: Vector2 = Vector2(st_pt.x * scale_x, st_pt.y * scale_y)
		var d_out: PackedVector2Array = PackedVector2Array([
			sp + Vector2(0.0, -6.0),
			sp + Vector2(6.0, 0.0),
			sp + Vector2(0.0, 6.0),
			sp + Vector2(-6.0, 0.0),
		])
		var d_in: PackedVector2Array = PackedVector2Array([
			sp + Vector2(0.0, -4.2),
			sp + Vector2(4.2, 0.0),
			sp + Vector2(0.0, 4.2),
			sp + Vector2(-4.2, 0.0),
		])
		_minimap_canvas.draw_colored_polygon(d_out, Color(0.10, 0.22, 0.19, 0.95))
		_minimap_canvas.draw_colored_polygon(d_in, Color("#4CC29E"))

	for npc: BattleActor in _mm_npcs:
		if is_instance_valid(npc):
			var np_pt: Vector2 = Vector2(npc.position.x * scale_x, npc.position.y * scale_y)
			_minimap_canvas.draw_circle(np_pt, 4.0, Color(0.18, 0.14, 0.10, 0.88))
			_minimap_canvas.draw_circle(np_pt, 2.8, Color("#DFB45E"))

	for ea: BattleActor in combat_ctrl.enemy_actors:
		if is_instance_valid(ea) and ea.alive:
			var ep: Vector2 = Vector2(clampf(ea.position.x * scale_x, 4.0, rect.size.x - 4.0), clampf(ea.position.y * scale_y, 4.0, rect.size.y - 4.0))
			var er: float = 5.0 if ea.is_boss else 3.4
			_minimap_canvas.draw_circle(ep, er + 1.1, Color(0.16, 0.08, 0.07, 0.90))
			_minimap_canvas.draw_circle(ep, er, UIThemeBuilder.COL_CINNABAR_RED)

	if combat_ctrl.world_camera != null:
		var cam_c: Vector2 = combat_ctrl.world_camera.get_screen_center_position()
		var live_vp: Vector2 = get_viewport_rect().size / combat_ctrl.world_camera.zoom
		var vp_sz: Vector2 = Vector2(live_vp.x * scale_x, live_vp.y * scale_y)
		var cam_r: Rect2 = Rect2(Vector2(cam_c.x * scale_x, cam_c.y * scale_y) - vp_sz * 0.5, vp_sz)
		var inset_rect: Rect2 = rect.grow(-3.0)
		var frame_col: Color = Color(0.86, 0.72, 0.45, 0.46) if is_cave else Color(0.36, 0.28, 0.19, 0.48)
		_minimap_canvas.draw_rect(cam_r.intersection(inset_rect), frame_col, false, 1.0)

	var ppos: Vector2 = combat_ctrl.get_controlled_actor_pos()
	var pp: Vector2 = Vector2(clampf(ppos.x * scale_x, 6.0, rect.size.x - 6.0), clampf(ppos.y * scale_y, 6.0, rect.size.y - 6.0))
	_minimap_canvas.draw_circle(pp, 6.0, Color(0.10, 0.16, 0.14, 0.96))
	_minimap_canvas.draw_arc(pp, 5.4, 0.0, TAU, 18, UIThemeBuilder.COL_BRONZE_GOLD, 1.3, true)
	_minimap_canvas.draw_circle(pp, 3.6, Color("#68D8B2"))
	# 外沿双线古墨锦边
	_minimap_canvas.draw_rect(rect, UIThemeBuilder.COL_BRONZE_GOLD, false, 1.5)
	_minimap_canvas.draw_rect(rect.grow(-2.0), Color(0.24, 0.19, 0.14, 0.72), false, 1.0)


func _draw() -> void:
	if combat_ctrl != null and combat_ctrl.tactical_paused:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.18, 0.34, 0.36, 0.10), true)
		draw_rect(Rect2(Vector2(4.0, 4.0), size - Vector2(8.0, 8.0)), Color(0.55, 0.86, 0.80, 0.55), false, 3.0)
	if _is_box_selecting:
		draw_rect(_box_select_rect, Color(0.46, 0.86, 0.76, 0.18), true)
		draw_rect(_box_select_rect, Color(0.68, 0.94, 0.86, 0.88), false, 2.0)


func _load_tex(path: String) -> Texture2D:
	if path == "":
		return null
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var t: Texture2D = load(path) as Texture2D
		if t != null:
			_tex_cache[path] = t
			return t
	return null


func _load_avatar_or_fallback(av_path: String, portrait_id: String) -> Texture2D:
	var direct: Texture2D = _load_tex(av_path)
	if direct != null:
		return direct
	var fallback_p: String = "res://assets/portraits/%s_calm.png" % portrait_id
	var p_tex: Texture2D = _load_tex(fallback_p)
	if p_tex != null:
		var at: AtlasTexture = AtlasTexture.new()
		at.atlas = p_tex
		at.region = Rect2(256.0, 64.0, 512.0, 512.0)
		return at
	return null
