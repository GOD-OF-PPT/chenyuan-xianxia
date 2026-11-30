class_name UIThemeBuilder
extends RefCounted
## 第三层古典器物 UI 样式与字号规范工厂（乌木 · 旧宣 · 错金铜器 · 矿物五色）
## 严格对齐 docs/design/20-art-bible.md 第 3.2 节与 21-ui-ux-spec.md 第 4.1 节：
## 1080p 下锁死全局最小字号 FS_MIN = 16px，正文 18-20px，对白与标题 22-28px。

const FS_MIN: int = 16
const FS_BODY: int = 18
const FS_SUBTITLE: int = 20
const FS_DIALOGUE: int = 22
const FS_HEADER: int = 26
const FS_TITLE: int = 44

const COL_EBONY_BG: Color = Color("#1C1917")
const COL_EBONY_DEEP: Color = Color("#131110")
const COL_XUAN_PAPER: Color = Color("#D8CEBE")
const COL_XUAN_WARM: Color = Color("#E5DDD0")
const COL_INK_DARK: Color = Color("#201B18")
const COL_BRONZE_GOLD: Color = Color("#D6A85A")
const COL_BRONZE_DIM: Color = Color("#7D6339")
const COL_JADE_GREEN: Color = Color("#3E7B67")
const COL_WATER_BLUE: Color = Color("#2E5984")
const COL_CINNABAR_RED: Color = Color("#B84332")
const COL_EARTH_AMBER: Color = Color("#B58942")
const COL_MIASMA_PURPLE: Color = Color("#5A3352")
const COL_BLUE_STUNT: Color = Color("#8FD4E8")

static var _cached_regular_font: Font = null
static var _cached_bold_font: Font = null


static func get_regular_font() -> Font:
	if _cached_regular_font == null and ResourceLoader.exists("res://assets/fonts/NotoSerifCJKsc-Regular.otf"):
		_cached_regular_font = load("res://assets/fonts/NotoSerifCJKsc-Regular.otf") as Font
	if _cached_regular_font != null:
		return _cached_regular_font
	return ThemeDB.fallback_font


static func get_bold_font() -> Font:
	if _cached_bold_font == null and ResourceLoader.exists("res://assets/fonts/NotoSerifCJKsc-Bold.otf"):
		_cached_bold_font = load("res://assets/fonts/NotoSerifCJKsc-Bold.otf") as Font
	if _cached_bold_font != null:
		return _cached_bold_font
	return get_regular_font()


static func clear_cached_fonts() -> void:
	_cached_regular_font = null
	_cached_bold_font = null


static func bind_full_rect(ctrl: Control) -> void:
	var vp: Viewport = ctrl.get_viewport()
	var target_sz: Vector2 = vp.get_visible_rect().size if vp != null else Vector2(1920.0, 1080.0)
	if target_sz.x < 100.0 or target_sz.y < 100.0:
		target_sz = Vector2(1920.0, 1080.0)

	if ctrl.get_parent() is Control:
		ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ctrl.size = (ctrl.get_parent() as Control).size
	else:
		ctrl.anchor_left = 0.0
		ctrl.anchor_top = 0.0
		ctrl.anchor_right = 0.0
		ctrl.anchor_bottom = 0.0
		ctrl.position = Vector2.ZERO
		ctrl.custom_minimum_size = target_sz
		ctrl.size = target_sz
		if vp != null:
			vp.size_changed.connect(func() -> void:
				if is_instance_valid(ctrl) and ctrl.is_inside_tree():
					var nsz: Vector2 = ctrl.get_viewport_rect().size
					ctrl.custom_minimum_size = nsz
					ctrl.size = nsz
			)


static func get_global_theme() -> Theme:
	var th: Theme = Theme.new()
	th.default_font_size = FS_BODY
	th.default_font = get_regular_font()

	var btn_normal: StyleBox = make_ebony_button_style(false, 20.0, 9.0)
	var btn_hover: StyleBox = make_ebony_button_style(true, 20.0, 9.0)
	var btn_pressed: StyleBox = make_jade_primary_button_style(false, 20.0, 10.0)

	var btn_disabled: StyleBox = make_ebony_button_style(false, 20.0, 9.0)
	if btn_disabled is StyleBoxTexture:
		(btn_disabled as StyleBoxTexture).modulate_color = Color(0.62, 0.60, 0.58, 0.78)

	th.set_stylebox("normal", "Button", btn_normal)
	th.set_stylebox("hover", "Button", btn_hover)
	th.set_stylebox("pressed", "Button", btn_pressed)
	th.set_stylebox("focus", "Button", btn_hover)
	th.set_stylebox("disabled", "Button", btn_disabled)
	th.set_color("font_color", "Button", COL_XUAN_WARM)
	th.set_color("font_hover_color", "Button", COL_GILT_BRIGHT)
	th.set_color("font_pressed_color", "Button", Color("#FAF4E4"))
	th.set_color("font_disabled_color", "Button", Color("#B4AA9A"))
	th.set_font_size("font_size", "Button", FS_BODY)

	th.set_color("font_color", "Label", COL_XUAN_WARM)
	th.set_font_size("font_size", "Label", FS_BODY)
	th.set_font_size("normal_font_size", "RichTextLabel", FS_BODY)
	th.set_font_size("bold_font_size", "RichTextLabel", FS_BODY)

	var panel_sb: StyleBoxFlat = make_ebony_box(Color(0.11, 0.10, 0.09, 0.95), COL_BRONZE_DIM, 2, 6)
	th.set_stylebox("panel", "PanelContainer", panel_sb)

	# 铜槽翠玉滑块与雕花滚动条（彻底淘汰引擎默认灰塑料滑条）
	var slider_bg: StyleBoxFlat = StyleBoxFlat.new()
	slider_bg.bg_color = Color("#1B1714")
	slider_bg.border_color = COL_BRONZE_DIM
	slider_bg.set_border_width_all(1)
	slider_bg.set_corner_radius_all(4)
	slider_bg.content_margin_top = 5.0
	slider_bg.content_margin_bottom = 5.0
	var slider_fill: StyleBoxFlat = StyleBoxFlat.new()
	slider_fill.bg_color = COL_JADE_GREEN
	slider_fill.border_color = COL_BRONZE_GOLD
	slider_fill.set_border_width_all(1)
	slider_fill.set_corner_radius_all(4)
	slider_fill.content_margin_top = 5.0
	slider_fill.content_margin_bottom = 5.0
	var slider_fill_hi: StyleBoxFlat = slider_fill.duplicate() as StyleBoxFlat
	slider_fill_hi.bg_color = Color("#4D947C")
	th.set_stylebox("slider", "HSlider", slider_bg)
	th.set_stylebox("grabber_area", "HSlider", slider_fill)
	th.set_stylebox("grabber_area_highlight", "HSlider", slider_fill_hi)

	var grab_img: Image = Image.create(18, 22, false, Image.FORMAT_RGBA8)
	grab_img.fill(Color("#231D17"))
	for gx: int in range(18):
		for gy: int in range(22):
			if gx <= 1 or gx >= 16 or gy <= 1 or gy >= 20:
				grab_img.set_pixel(gx, gy, COL_BRONZE_GOLD)
			elif gx >= 7 and gx <= 10 and gy >= 5 and gy <= 16:
				grab_img.set_pixel(gx, gy, Color("#62B095"))
	var grab_tex: ImageTexture = ImageTexture.create_from_image(grab_img)
	th.set_icon("grabber", "HSlider", grab_tex)
	th.set_icon("grabber_highlight", "HSlider", grab_tex)

	# 乌木朱砂/翠玉印记勾选框
	var cb_normal: StyleBoxFlat = StyleBoxFlat.new()
	cb_normal.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	cb_normal.content_margin_left = 6.0
	cb_normal.content_margin_right = 6.0
	cb_normal.content_margin_top = 4.0
	cb_normal.content_margin_bottom = 4.0
	th.set_stylebox("normal", "CheckBox", cb_normal)
	th.set_stylebox("hover", "CheckBox", cb_normal)
	th.set_stylebox("pressed", "CheckBox", cb_normal)
	th.set_stylebox("hover_pressed", "CheckBox", cb_normal)
	th.set_color("font_color", "CheckBox", COL_INK_DARK)
	th.set_color("font_hover_color", "CheckBox", Color("#5A3320"))
	th.set_color("font_pressed_color", "CheckBox", Color("#1F4E3D"))
	th.set_color("font_hover_pressed_color", "CheckBox", Color("#1F4E3D"))
	th.set_font_size("font_size", "CheckBox", FS_BODY)

	var scroll_bg: StyleBoxFlat = StyleBoxFlat.new()
	scroll_bg.bg_color = Color(0.14, 0.11, 0.09, 0.35)
	scroll_bg.set_corner_radius_all(3)
	scroll_bg.content_margin_left = 4.0
	scroll_bg.content_margin_right = 4.0
	var scroll_grab: StyleBoxFlat = StyleBoxFlat.new()
	scroll_grab.bg_color = COL_BRONZE_DIM
	scroll_grab.set_corner_radius_all(3)
	var scroll_grab_hi: StyleBoxFlat = scroll_grab.duplicate() as StyleBoxFlat
	scroll_grab_hi.bg_color = COL_BRONZE_GOLD
	th.set_stylebox("scroll", "VScrollBar", scroll_bg)
	th.set_stylebox("grabber", "VScrollBar", scroll_grab)
	th.set_stylebox("grabber_highlight", "VScrollBar", scroll_grab_hi)
	th.set_stylebox("grabber_pressed", "VScrollBar", scroll_grab_hi)

	return th



static func make_ebony_box(bg: Color, border: Color, border_w: int = 2, radius: int = 4) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 6
	return sb


static func make_xuan_paper_box(border_col: Color = Color("#8C7352"), border_w: int = 2) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = COL_XUAN_PAPER
	sb.border_color = border_col
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 14.0
	sb.content_margin_bottom = 14.0
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.38)
	sb.shadow_size = 8
	return sb


## 五行矿物色 + 无障碍双编码古篆徽章符号
static func get_element_color(elem: String) -> Color:
	match elem:
		"metal":
			return COL_BRONZE_GOLD
		"wood":
			return COL_JADE_GREEN
		"water":
			return Color("#6EA5C4")
		"fire":
			return COL_CINNABAR_RED
		"earth":
			return COL_EARTH_AMBER
		_:
			return COL_XUAN_WARM


static func get_element_dual_badge(elem: String) -> String:
	match elem:
		"metal":
			return "◇金"
		"wood":
			return "❖木"
		"water":
			return "≈水"
		"fire":
			return "▲火"
		"earth":
			return "■土"
		_:
			return "·凡"


const COL_BOSS_EBONY: Color = Color("#181513")
const COL_CARVED_EBONY: Color = Color("#292620")
const COL_HP_VERMILION: Color = Color("#B03A2E")
const COL_MP_CELADON: Color = Color("#3D7696")
const COL_CAST_AMBER: Color = Color("#D6A244")
const COL_CAST_LOCKED: Color = Color("#8E2822")
const COL_GILT_BRIGHT: Color = Color("#FCE088")


static func make_texture_or_ebony_box(
	tex_path: String,
	margin_l: int,
	margin_t: int,
	margin_r: int,
	margin_b: int,
	fallback_bg: Color,
	fallback_border: Color,
	border_w: int = 2,
	radius: int = 5
) -> StyleBox:
	if tex_path != "" and ResourceLoader.exists(tex_path):
		var tex: Texture2D = load(tex_path) as Texture2D
		if tex != null:
			var sbt: StyleBoxTexture = StyleBoxTexture.new()
			sbt.texture = tex
			sbt.texture_margin_left = float(margin_l)
			sbt.texture_margin_top = float(margin_t)
			sbt.texture_margin_right = float(margin_r)
			sbt.texture_margin_bottom = float(margin_b)
			sbt.content_margin_left = float(margin_l)
			sbt.content_margin_top = float(margin_t)
			sbt.content_margin_right = float(margin_r)
			sbt.content_margin_bottom = float(margin_b)
			return sbt
	return make_ebony_box(fallback_bg, fallback_border, border_w, radius)


static func make_ebony_button_style(is_hover: bool, pad_h: float = 30.0, pad_v: float = 8.0) -> StyleBox:
	if pad_h >= 15.0:
		var p: String = "res://assets/ui/frames/ui_btn_ebony_hover.png" if is_hover else "res://assets/ui/frames/ui_btn_ebony_normal.png"
		var eff_h: float = maxf(pad_h, 30.0)
		if ResourceLoader.exists(p):
			var tex: Texture2D = load(p) as Texture2D
			if tex != null:
				var sbt: StyleBoxTexture = StyleBoxTexture.new()
				sbt.texture = tex
				sbt.texture_margin_left = 30.0
				sbt.texture_margin_top = 10.0
				sbt.texture_margin_right = 30.0
				sbt.texture_margin_bottom = 10.0
				sbt.content_margin_left = eff_h
				sbt.content_margin_right = eff_h
				sbt.content_margin_top = pad_v
				sbt.content_margin_bottom = pad_v
				return sbt
	var fb: StyleBoxFlat = make_ebony_box(
		Color(0.22, 0.19, 0.16, 0.98) if is_hover else Color(0.14, 0.12, 0.10, 0.95),
		COL_BRONZE_GOLD if is_hover else COL_BRONZE_DIM,
		1 if pad_h < 15.0 else 2,
		3 if pad_h < 15.0 else 4
	)
	fb.shadow_size = 2 if pad_h < 15.0 else 6
	fb.content_margin_left = pad_h
	fb.content_margin_right = pad_h
	fb.content_margin_top = pad_v
	fb.content_margin_bottom = pad_v
	return fb


static func make_jade_primary_button_style(is_hover: bool = false, pad_h: float = 30.0, pad_v: float = 9.0) -> StyleBox:
	var p: String = "res://assets/ui/frames/ui_btn_jade_primary.png"
	var eff_h: float = maxf(pad_h, 30.0)
	if ResourceLoader.exists(p):
		var tex: Texture2D = load(p) as Texture2D
		if tex != null:
			var sbt: StyleBoxTexture = StyleBoxTexture.new()
			sbt.texture = tex
			sbt.texture_margin_left = 30.0
			sbt.texture_margin_top = 10.0
			sbt.texture_margin_right = 30.0
			sbt.texture_margin_bottom = 10.0
			sbt.content_margin_left = eff_h
			sbt.content_margin_right = eff_h
			sbt.content_margin_top = pad_v
			sbt.content_margin_bottom = pad_v
			sbt.modulate_color = Color(1.14, 1.14, 1.08, 1.0) if is_hover else Color.WHITE
			return sbt
	return make_ebony_button_style(is_hover, eff_h, pad_v)


static func apply_jade_primary_button(btn: Button, pad_h: float = 30.0, pad_v: float = 9.0) -> void:
	var sb_n: StyleBox = make_jade_primary_button_style(false, pad_h, pad_v)
	var sb_h: StyleBox = make_jade_primary_button_style(true, pad_h, pad_v)
	var sb_p: StyleBox = make_jade_primary_button_style(false, pad_h, pad_v + 1.0)
	var sb_d: StyleBox = make_ebony_button_style(false, pad_h, pad_v)
	if sb_d is StyleBoxTexture:
		(sb_d as StyleBoxTexture).modulate_color = Color(0.66, 0.66, 0.64, 0.84)
	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_p)
	btn.add_theme_stylebox_override("focus", sb_h)
	btn.add_theme_stylebox_override("disabled", sb_d)
	btn.add_theme_color_override("font_color", Color("#FAF3E0"))
	btn.add_theme_color_override("font_hover_color", COL_GILT_BRIGHT)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color("#C8C0B0"))
	btn.add_theme_constant_override("outline_size", 2)
	btn.add_theme_color_override("font_outline_color", Color("#0D1512"))


static func make_jade_slot_style(is_selected: bool, pad: float = 5.0) -> StyleBox:
	var p: String = "res://assets/ui/frames/casket_jade_cell_selected.png" if is_selected else "res://assets/ui/frames/casket_jade_cell_empty.png"
	if ResourceLoader.exists(p):
		var tex: Texture2D = load(p) as Texture2D
		if tex != null:
			var sbt: StyleBoxTexture = StyleBoxTexture.new()
			sbt.texture = tex
			sbt.texture_margin_left = 16.0
			sbt.texture_margin_top = 16.0
			sbt.texture_margin_right = 16.0
			sbt.texture_margin_bottom = 16.0
			sbt.content_margin_left = pad
			sbt.content_margin_right = pad
			sbt.content_margin_top = pad
			sbt.content_margin_bottom = pad
			return sbt
	return make_ebony_box(Color("#121B18"), COL_GILT_BRIGHT if is_selected else COL_BRONZE_DIM, 2 if is_selected else 1, 5)


static func make_brocade_tray_style(pad_l: float = 26.0, pad_t: float = 28.0, pad_r: float = 26.0, pad_b: float = 28.0) -> StyleBox:
	var p: String = "res://assets/ui/frames/casket_grid_brocade_frame.png"
	if ResourceLoader.exists(p):
		var tex: Texture2D = load(p) as Texture2D
		if tex != null:
			var sbt: StyleBoxTexture = StyleBoxTexture.new()
			sbt.texture = tex
			sbt.texture_margin_left = 24.0
			sbt.texture_margin_top = 26.0
			sbt.texture_margin_right = 24.0
			sbt.texture_margin_bottom = 26.0
			sbt.content_margin_left = pad_l
			sbt.content_margin_top = pad_t
			sbt.content_margin_right = pad_r
			sbt.content_margin_bottom = pad_b
			return sbt
	return make_ebony_box(Color(0.14, 0.12, 0.10, 0.95), COL_BRONZE_DIM, 2, 6)


static func make_curio_scroll_card_style(pad_l: float = 30.0, pad_t: float = 26.0, pad_r: float = 30.0, pad_b: float = 26.0) -> StyleBox:
	var p: String = "res://assets/ui/frames/casket_curio_scroll_card.png"
	if ResourceLoader.exists(p):
		var tex: Texture2D = load(p) as Texture2D
		if tex != null:
			var sbt: StyleBoxTexture = StyleBoxTexture.new()
			sbt.texture = tex
			sbt.texture_margin_left = 28.0
			sbt.texture_margin_top = 28.0
			sbt.texture_margin_right = 28.0
			sbt.texture_margin_bottom = 28.0
			sbt.content_margin_left = pad_l
			sbt.content_margin_top = pad_t
			sbt.content_margin_right = pad_r
			sbt.content_margin_bottom = pad_b
			return sbt
	return make_xuan_paper_box(Color("#8A6E45"), 2)


static func make_modal_scroll_box(
	pad_l: float = 34.0,
	pad_t: float = 30.0,
	pad_r: float = 34.0,
	pad_b: float = 30.0
) -> StyleBox:
	var p: String = "res://assets/ui/frames/ui_modal_scroll_frame.png"
	if ResourceLoader.exists(p):
		var tex: Texture2D = load(p) as Texture2D
		if tex != null:
			var sbt: StyleBoxTexture = StyleBoxTexture.new()
			sbt.texture = tex
			sbt.texture_margin_left = 42.0
			sbt.texture_margin_top = 36.0
			sbt.texture_margin_right = 42.0
			sbt.texture_margin_bottom = 36.0
			sbt.content_margin_left = pad_l
			sbt.content_margin_top = pad_t
			sbt.content_margin_right = pad_r
			sbt.content_margin_bottom = pad_b
			return sbt
	var fb: StyleBoxFlat = make_xuan_paper_box(Color("#6E5233"), 3)
	fb.content_margin_left = pad_l
	fb.content_margin_top = pad_t
	fb.content_margin_right = pad_r
	fb.content_margin_bottom = pad_b
	return fb


static func make_xuan_loot_slip_box() -> StyleBox:
	var p: String = "res://assets/ui/frames/ui_xuan_loot_slip.png"
	if ResourceLoader.exists(p):
		var tex: Texture2D = load(p) as Texture2D
		if tex != null:
			var sbt: StyleBoxTexture = StyleBoxTexture.new()
			sbt.texture = tex
			sbt.texture_margin_left = 56.0
			sbt.texture_margin_top = 12.0
			sbt.texture_margin_right = 40.0
			sbt.texture_margin_bottom = 12.0
			sbt.content_margin_left = 58.0
			sbt.content_margin_top = 9.0
			sbt.content_margin_right = 40.0
			sbt.content_margin_bottom = 9.0
			return sbt
	return make_xuan_paper_box(Color("#7D6339"), 2)


static func apply_active_seal_disabled_style(btn: Button) -> void:
	var sb_seal: StyleBoxFlat = make_ebony_box(Color("#132822"), Color("#68C8A6"), 2, 4)
	sb_seal.content_margin_left = 14.0
	sb_seal.content_margin_right = 14.0
	sb_seal.content_margin_top = 6.0
	sb_seal.content_margin_bottom = 6.0
	btn.add_theme_stylebox_override("disabled", sb_seal)
	btn.add_theme_color_override("font_disabled_color", Color("#B8F4DC"))


