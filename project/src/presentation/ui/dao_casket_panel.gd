class_name DaoCasketPanel
extends ColorRect
## 第三层唯一功能菜单《万象道匣》（里程碑 D1.5 · 渐进披露减负与器物化衍生玩法重构）
## 严格对齐 docs/design/21-ui-ux-spec.md UX-05 与 Gate 3 样片 master_d_dao_casket.png：
## - 外框：雕花乌木如意纹深匣（#1C1815） + 顶部 4 大核心页签（C / N / B / J，未开放 P 灵兽袋彻底隐藏）
## - Tab 1【修行·兵甲 (C)】：宋明盘膝坐忘水墨奇经八脉图（支持穴位悬停/点选检视）+ 三槽器物化破境台 + 3+2 兵甲槽 + 递减账本与蓝字对比卡
## - Tab 2【道途·奇门 (N)】：6槽玄玉技能图标带 + 图形化【四象奇门八卦阵盘】点选互换站位
## - Tab 3【行囊·剑匣 (B)】：4列玄玉图标网格行囊（告别长串文字堆叠）+ 可视机关暗格【断玉剑匣】快捷投料与三剑纹充能
## - Tab 5【问道手札 (J)】：左页「竹简目录签 + 下卷详读页」+ 右页「金兰声望 / 道心绘卷」双子卷切换

signal replay_cg_requested(cg_id: String)
signal casket_closed()
signal breakthrough_completed(char_id: String, realm_name: String, grade_id: String)

const StudioStageMod = preload("res://src/presentation/world3d/studio_character_stage_3d.gd")

const TEX_OUTER_FRAME: String = "res://assets/ui/frames/casket_ebony_outer_frame.png"
const TEX_TOME_SPREAD: String = "res://assets/ui/frames/casket_xuan_tome_spread.png"
const TEX_PAGE_FLIP_LEAF: String = "res://assets/ui/frames/casket_page_flip_leaf.png"
const TEX_MERIDIAN_FIG: String = "res://assets/ui/frames/casket_meridian_figure.png"
const TEX_SLOT_EMBOSSED: String = "res://assets/ui/frames/casket_slot_embossed.png"
const TEX_SLOT_SELECTED: String = "res://assets/ui/frames/casket_slot_selected.png"
const TEX_POT_BAR_BG: String = "res://assets/ui/frames/casket_potential_bar_bg.png"
const TEX_POT_BAR_FILL: String = "res://assets/ui/frames/casket_potential_bar_fill.png"
const TEX_TAB_ACTIVE: String = "res://assets/ui/frames/casket_tab_active.png"
const TEX_TAB_INACTIVE: String = "res://assets/ui/frames/casket_tab_inactive.png"
const TEX_BAGUA_DISC: String = "res://assets/ui/frames/ui_bagua_compass_disc.png"
const TEX_SWORDBOX_TRAY: String = "res://assets/ui/frames/ui_sword_box_apparatus.png"

var audio_director: AudioDirector = null
var active_tab: String = "cultivation"
var selected_char_id: String = "gu_changqing"
var selected_inv_filter: String = "all"
var selected_item_id: String = ""
var selected_journal_vol: String = "main"
var _selected_journal_entry_key: String = ""
var _journal_right_subtab: String = "bonds"
var _selected_equip_slot: String = "pendant"
var _slot_manually_selected: bool = false
var _selected_acupoint_id: String = "dantian"
var _pending_formation_swap_slot: int = 0
var _pending_marrow_reset_confirm: bool = false
var _tab1_view_mode: String = "3d"
var _tab1_studio_stage: StudioCharacterStage3D = null
var _pending_equip_flourish: bool = false

var _tab_buttons: Dictionary = {}
var _top_bar: HBoxContainer = null
var _content_root: MarginContainer
var _tome_rig: Control = null
var _crease_overlay: _TomeCreaseOverlay = null
var _page_flip_veil: ColorRect = null
var _page_flip_leaf: TextureRect = null
var _active_tween: Tween = null
var _prev_focus_owner: Control = null
var _breakthrough_modal: CenterContainer = null
var _saved_scroll_offsets: Dictionary = {}
var _tex_cache: Dictionary = {}


class _TomeCreaseOverlay extends Control:
	var is_three_page: bool = true

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 100.0 or h < 100.0:
			return
		var hairline_outer: Color = Color(0.50, 0.40, 0.28, 0.56)
		var hairline_inner: Color = Color(0.62, 0.51, 0.37, 0.38)

		if is_three_page:
			_draw_fold_gutter(604.0, h)
			_draw_fold_gutter(1144.0, h)
			_draw_filigree_box(Rect2(624.0, 24.0, 500.0, 384.0), hairline_outer, hairline_inner)
			_draw_filigree_box(Rect2(624.0, 420.0, 500.0, 418.0), hairline_outer, hairline_inner)
			_draw_filigree_box(Rect2(1164.0, 24.0, 502.0, 368.0), hairline_outer, hairline_inner)
			_draw_filigree_box(Rect2(1164.0, 404.0, 502.0, 434.0), hairline_outer, hairline_inner)
		else:
			_draw_fold_gutter(876.0, h)
			_draw_filigree_box(Rect2(32.0, 22.0, 824.0, h - 44.0), hairline_outer, hairline_inner)
			_draw_filigree_box(Rect2(896.0, 22.0, 774.0, h - 44.0), hairline_outer, hairline_inner)

	func _draw_fold_gutter(cx: float, h: float) -> void:
		for band_i: int in range(7):
			var hw: float = float(7 - band_i) * 3.0
			var a: float = 0.026 * float(band_i + 1)
			draw_rect(Rect2(cx - hw, 14.0, hw * 2.0, h - 30.0), Color(0.24, 0.19, 0.14, a), true)
		draw_line(Vector2(cx, 14.0), Vector2(cx, h - 16.0), Color(0.32, 0.25, 0.18, 0.58), 1.6)
		draw_line(Vector2(cx + 1.5, 14.0), Vector2(cx + 1.5, h - 16.0), Color(0.92, 0.88, 0.79, 0.42), 1.0)
		for sy: float in [116.0, 312.0, 536.0, 734.0]:
			draw_line(Vector2(cx - 7.0, sy), Vector2(cx + 7.0, sy), Color(0.36, 0.29, 0.21, 0.72), 2.0)

	func _draw_filigree_box(r: Rect2, c_out: Color, c_in: Color) -> void:
		draw_rect(r, c_out, false, 1.5)
		draw_rect(r.grow(-4.0), c_in, false, 1.0)
		var cs: float = 12.0
		for corner: Vector2 in [
			r.position,
			Vector2(r.end.x - cs, r.position.y),
			Vector2(r.position.x, r.end.y - cs),
			Vector2(r.end.x - cs, r.end.y - cs),
		]:
			draw_rect(Rect2(corner + Vector2(2.0, 2.0), Vector2(cs - 4.0, cs - 4.0)), c_out, false, 1.2)


class _MeridianAcupointCanvas extends Control:
	signal acupoint_focused(acu_id: String)

	var realm_id: String = "mortal"
	var foundation_grade: String = "solid"
	var meridian_bruise: int = 0
	var selected_acu: String = "dantian"
	var fig_offset: Vector2 = Vector2(42.0, 2.0)
	var pulse_clock: float = 0.0
	var draw_3d_halo_only: bool = false
	var hide_foot_ring: bool = false

	func get_acupoint_defs() -> Array[Dictionary]:
		var ox: float = fig_offset.x
		var oy: float = fig_offset.y
		var cx: float = ox + 230.0
		return [
			{"id": "baihui", "pos": Vector2(cx, oy + 48.0), "r": 13.0, "label": tr("CASKET_ACU_BAIHUI"), "side": -1.0, "lx": ox + 104.0},
			{"id": "niwan", "pos": Vector2(cx, oy + 96.0), "r": 9.0, "label": tr("CASKET_ACU_NIWAN"), "side": 1.0, "lx": ox + 372.0},
			{"id": "shanzhong", "pos": Vector2(cx, oy + 236.0), "r": 16.0, "label": tr("CASKET_ACU_SHANZHONG"), "side": -1.0, "lx": ox + 52.0},
			{"id": "zhongwan", "pos": Vector2(cx, oy + 294.0), "r": 12.5, "label": tr("CASKET_ACU_ZHONGWAN"), "side": 1.0, "lx": ox + 378.0},
			{"id": "qihai", "pos": Vector2(cx, oy + 340.0), "r": 16.5, "label": tr("CASKET_ACU_QIHAI"), "side": -1.0, "lx": ox + 50.0},
			{"id": "dantian", "pos": Vector2(cx, oy + 388.0), "r": 18.5, "label": tr("CASKET_ACU_DANTIAN"), "side": 1.0, "lx": ox + 378.0},
			{"id": "laogong_l", "pos": Vector2(ox + 84.0, oy + 408.0), "r": 11.5, "label": tr("CASKET_ACU_LAOGONG"), "side": -1.0, "lx": ox - 12.0},
			{"id": "laogong_r", "pos": Vector2(ox + 374.0, oy + 410.0), "r": 11.5, "label": "", "side": 1.0, "lx": ox + 392.0},
		]

	func _gui_input(event: InputEvent) -> void:
		if draw_3d_halo_only:
			return
		var check_pos: Vector2 = Vector2(-1.0, -1.0)
		var is_click: bool = false
		if event is InputEventMouseMotion:
			check_pos = (event as InputEventMouseMotion).position
		elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			check_pos = (event as InputEventMouseButton).position
			is_click = true
		if check_pos.x < 0.0:
			return
		for p_dict: Dictionary in get_acupoint_defs():
			var p: Vector2 = p_dict["pos"] as Vector2
			var hit_r: float = maxf(20.0, float(p_dict["r"]) + 8.0)
			if check_pos.distance_to(p) <= hit_r:
				var aid: String = str(p_dict["id"])
				if aid == "laogong_r":
					aid = "laogong_l"
				if selected_acu != aid or is_click:
					selected_acu = aid
					acupoint_focused.emit(aid)
					queue_redraw()
				break

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		if not SaveManager.reduced_motion:
			pulse_clock += delta
			queue_redraw()

	func _draw_3d_spiritual_halo(pulse: float) -> void:
		if not hide_foot_ring:
			var foot_c: Vector2 = Vector2(278.0, 444.0)
			var rx: float = 160.0
			var ry: float = 34.0
			var outer_pts: PackedVector2Array = PackedVector2Array()
			var inner_pts: PackedVector2Array = PackedVector2Array()
			for i: int in range(65):
				var a: float = (float(i) / 64.0) * TAU
				outer_pts.append(foot_c + Vector2(cos(a) * rx, sin(a) * ry))
				inner_pts.append(foot_c + Vector2(cos(a) * (rx * 0.78), sin(a) * (ry * 0.74)))
			draw_colored_polygon(outer_pts, Color(0.22, 0.58, 0.45, 0.16 + 0.05 * pulse))
			draw_polyline(outer_pts, Color(0.18, 0.58, 0.44, 0.88), 3.2, true)
			draw_polyline(inner_pts, Color(0.32, 0.70, 0.55, 0.72), 1.8, true)

			# 足下阵台六处温润青玉符珠（避开人物五官与躯干，仅映衬真身足畔）
			for k: int in range(6):
				var ka: float = deg_to_rad(20.0 + float(k) * 60.0)
				var kp: Vector2 = foot_c + Vector2(cos(ka) * rx, sin(ka) * ry)
				draw_circle(kp, 9.5 + pulse * 1.8, Color(0.24, 0.64, 0.48, 0.34))
				draw_circle(kp, 5.2, Color(0.18, 0.62, 0.46, 0.92))
				draw_arc(kp, 6.4, 0.0, TAU, 20, Color(0.80, 0.65, 0.36, 0.78), 1.4, true)

		# 人物背后左右两翼宋明背光青玉细弧（避开左上暖宣留白与人物面部）
		var halo_c: Vector2 = Vector2(278.0, 294.0)
		var halo_r: float = 184.0
		draw_arc(halo_c, halo_r, deg_to_rad(142.0), deg_to_rad(202.0), 32, Color(0.20, 0.58, 0.45, 0.66), 2.4, true)
		draw_arc(halo_c, halo_r - 8.0, deg_to_rad(148.0), deg_to_rad(196.0), 24, Color(0.76, 0.62, 0.36, 0.48), 1.3, true)
		draw_arc(halo_c, halo_r, deg_to_rad(-28.0), deg_to_rad(38.0), 32, Color(0.20, 0.58, 0.45, 0.66), 2.4, true)
		draw_arc(halo_c, halo_r - 8.0, deg_to_rad(-22.0), deg_to_rad(32.0), 24, Color(0.76, 0.62, 0.36, 0.48), 1.3, true)
		for side_p: Vector2 in [Vector2(106.0, 348.0), Vector2(450.0, 348.0)]:
			draw_circle(side_p, 11.0 + pulse * 2.0, Color(0.24, 0.64, 0.49, 0.32))
			draw_arc(side_p, 7.5, 0.0, TAU, 24, Color(0.18, 0.60, 0.46, 0.90), 2.4, true)
			if foundation_grade == "flawless":
				draw_arc(side_p, 10.5, 0.0, TAU, 24, Color(0.84, 0.67, 0.34, 0.85), 1.6, true)

	func _draw() -> void:
		var pulse: float = 0.0 if SaveManager.reduced_motion else (0.5 + 0.5 * sin(pulse_clock * 2.6))
		if draw_3d_halo_only:
			_draw_3d_spiritual_halo(pulse)
			return
		var ox: float = fig_offset.x
		var oy: float = fig_offset.y
		var cx: float = ox + 230.0
		var pts: Array[Dictionary] = get_acupoint_defs()

		var flow_alpha: float = 0.36 if realm_id == "mortal" else (0.68 if realm_id == "qi_refining_1" else 0.88)
		var jade_line: Color = Color(0.26, 0.62, 0.50, flow_alpha)
		draw_line(Vector2(cx, oy + 96.0), Vector2(cx, oy + 388.0), jade_line, 3.0)
		if realm_id != "mortal":
			var left_arm: PackedVector2Array = PackedVector2Array([
				Vector2(cx, oy + 236.0),
				Vector2(ox + 170.0, oy + 206.0),
				Vector2(ox + 126.0, oy + 292.0),
				Vector2(ox + 84.0, oy + 408.0),
			])
			var right_arm: PackedVector2Array = PackedVector2Array([
				Vector2(cx, oy + 236.0),
				Vector2(ox + 290.0, oy + 206.0),
				Vector2(ox + 334.0, oy + 292.0),
				Vector2(ox + 374.0, oy + 410.0),
			])
			draw_polyline(left_arm, Color(0.28, 0.66, 0.53, flow_alpha * 0.86), 2.4)
			draw_polyline(right_arm, Color(0.28, 0.66, 0.53, flow_alpha * 0.86), 2.4)

		for p_dict: Dictionary in pts:
			var p: Vector2 = p_dict["pos"] as Vector2
			var base_r: float = float(p_dict["r"])
			var aid: String = str(p_dict["id"])
			var is_sel: bool = (aid == selected_acu) or (aid == "laogong_r" and selected_acu == "laogong_l")
			var aura_r: float = base_r + (5.5 if is_sel else 3.0) + pulse * 2.8
			draw_circle(p, aura_r, Color(0.30, 0.66, 0.54, 0.26 + 0.10 * pulse))
			draw_arc(p, base_r * 0.78, 0.0, TAU, 28, Color(0.26, 0.64, 0.50, 0.94), maxf(2.4, base_r * 0.34))
			draw_arc(p, base_r * 0.95, 0.0, TAU, 28, Color(0.42, 0.75, 0.62, 0.86), 1.6)
			if is_sel:
				draw_arc(p, base_r + 4.2, 0.0, TAU, 32, Color(0.84, 0.67, 0.34, 0.92), 2.2)
			elif foundation_grade == "flawless" and (aid == "baihui" or aid == "dantian"):
				draw_arc(p, base_r + 2.4, 0.0, TAU, 28, Color(0.80, 0.64, 0.34, 0.86), 1.8)
			if foundation_grade == "cracked" or meridian_bruise > 0:
				if aid == "shanzhong" or aid == "qihai":
					draw_line(p + Vector2(-9.0, -7.0), p + Vector2(8.0, 7.0), Color(0.69, 0.23, 0.18, 0.85), 2.0)

			var lbl_txt: String = str(p_dict["label"])
			if lbl_txt != "":
				var side_s: float = float(p_dict["side"])
				var lx: float = float(p_dict["lx"])
				var start_x: float = p.x + side_s * (base_r + 4.0)
				var end_x: float = lx + (36.0 if side_s < 0.0 else -6.0)
				var line_col: Color = Color(0.26, 0.21, 0.16, 0.72)
				var dot_col: Color = Color(0.32, 0.25, 0.18, 0.85)
				if aid == "dantian":
					var bend_y: float = oy + 468.0
					var dantian_pts: PackedVector2Array = PackedVector2Array([
						Vector2(start_x, p.y),
						Vector2(ox + 318.0, p.y),
						Vector2(ox + 318.0, bend_y),
						Vector2(end_x, bend_y),
					])
					draw_polyline(dantian_pts, line_col, 1.2)
					draw_circle(Vector2(end_x, bend_y), 2.0, dot_col)
				else:
					draw_line(Vector2(start_x, p.y), Vector2(end_x, p.y), line_col, 1.2)
					draw_circle(Vector2(end_x, p.y), 2.0, dot_col)


class _BaguaCompassCanvas extends Control:
	var disc_tex: Texture2D = null
	var node_centers: Array[Vector2] = []
	var active_swap_idx: int = -1
	var anim_clock: float = 0.0

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		if not SaveManager.reduced_motion:
			anim_clock += delta
			queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var rot_a: float = 0.0 if SaveManager.reduced_motion else sin(anim_clock * 0.45) * 0.035
		draw_circle(c, 134.0, Color(0.16, 0.13, 0.10, 0.20))
		if disc_tex != null:
			draw_set_transform(c, rot_a, Vector2.ONE)
			draw_texture_rect(disc_tex, Rect2(Vector2(-124.0, -124.0), Vector2(248.0, 248.0)), false)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_arc(c, 118.0, 0.0, TAU, 48, UIThemeBuilder.COL_BRONZE_GOLD, 3.0, true)

		# 四象方位引脉线
		for idx: int in range(node_centers.size()):
			var np: Vector2 = node_centers[idx]
			var dir_v: Vector2 = (np - c).normalized()
			var p_from: Vector2 = c + dir_v * 116.0
			var is_sel: bool = (idx == active_swap_idx)
			var lcol: Color = UIThemeBuilder.COL_GILT_BRIGHT if is_sel else Color(0.46, 0.36, 0.22, 0.68)
			draw_line(p_from, np, lcol, 2.4 if is_sel else 1.6, true)


class _SwordBoxConduitOverlay extends Control:
	var is_occupied: bool = false
	var lit_runes: int = 0
	var anim_clock: float = 0.0

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		if not SaveManager.reduced_motion and is_occupied:
			anim_clock += delta
			queue_redraw()

	func _draw() -> void:
		var left_c: Vector2 = Vector2(120.0, 121.0)
		var right_c: Vector2 = Vector2(560.0, 117.0)
		var pulse: float = 0.5 + 0.5 * sin(anim_clock * 3.2)

		if not is_occupied:
			draw_arc(left_c, 42.0, 0.0, TAU, 32, Color(0.46, 0.80, 0.68, 0.45), 2.0, true)
			return

		# 点亮中间三道剑纹灵槽（y = 66, 123, 180, x = 236..442）
		var rune_ys: Array[float] = [66.0, 123.0, 180.0]
		for r_i: int in range(3):
			var ry: float = rune_ys[r_i]
			var is_lit: bool = (r_i < lit_runes)
			if is_lit:
				draw_rect(Rect2(246.0, ry - 11.0, 186.0, 22.0), Color(0.32, 0.78, 0.60, 0.28 + pulse * 0.14), true)
				draw_rect(Rect2(246.0, ry - 11.0, 186.0, 22.0), Color(0.62, 0.90, 0.76, 0.82), false, 1.8)
				var mote_t: float = fmod(anim_clock * 0.55 + float(r_i) * 0.31, 1.0)
				var mx: float = lerpf(252.0, 426.0, mote_t)
				draw_circle(Vector2(mx, ry), 4.2, Color("#9AF0CE"))
			else:
				draw_rect(Rect2(246.0, ry - 11.0, 186.0, 22.0), Color(0.18, 0.24, 0.21, 0.22), false, 1.0)

		draw_arc(left_c, 44.0, 0.0, TAU, 36, Color(0.52, 0.86, 0.72, 0.82), 2.2, true)
		if lit_runes >= 3:
			draw_circle(right_c, 46.0 + pulse * 4.0, Color(0.88, 0.72, 0.36, 0.28 + pulse * 0.12))
			draw_arc(right_c, 45.0, 0.0, TAU, 36, UIThemeBuilder.COL_GILT_BRIGHT, 2.8, true)


func _get_cached_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if path != "" and ResourceLoader.exists(path):
		var t: Texture2D = load(path) as Texture2D
		if t != null:
			_tex_cache[path] = t
			return t
	return null


func _make_tex_stylebox(
	path: String,
	ml: int,
	mt: int,
	mr: int,
	mb: int,
	cl: float,
	ct: float,
	cr: float,
	cb: float,
	fallback_bg: Color,
	fallback_border: Color
) -> StyleBox:
	var tex: Texture2D = _get_cached_tex(path)
	if tex != null:
		var sbt: StyleBoxTexture = StyleBoxTexture.new()
		sbt.texture = tex
		sbt.texture_margin_left = float(ml)
		sbt.texture_margin_top = float(mt)
		sbt.texture_margin_right = float(mr)
		sbt.texture_margin_bottom = float(mb)
		sbt.content_margin_left = cl
		sbt.content_margin_top = ct
		sbt.content_margin_right = cr
		sbt.content_margin_bottom = cb
		return sbt
	var fb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(fallback_bg, fallback_border, 2, 4)
	fb.content_margin_left = cl
	fb.content_margin_top = ct
	fb.content_margin_right = cr
	fb.content_margin_bottom = cb
	return fb


func _ready() -> void:
	UIThemeBuilder.bind_full_rect(self)
	z_index = 20
	color = Color(0.04, 0.03, 0.03, 0.88)
	visible = false
	theme = UIThemeBuilder.get_global_theme()

	var outer_frame: TextureRect = TextureRect.new()
	outer_frame.name = "OuterEbonyFrame"
	outer_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer_frame.custom_minimum_size = Vector2(1920.0, 1080.0)
	outer_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	outer_frame.stretch_mode = TextureRect.STRETCH_SCALE
	outer_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_frame.texture = _get_cached_tex(TEX_OUTER_FRAME)
	add_child(outer_frame)

	var top_bar: HBoxContainer = HBoxContainer.new()
	_top_bar = top_bar
	top_bar.name = "TopHeaderBar"
	top_bar.anchor_left = 0.5
	top_bar.anchor_right = 0.5
	top_bar.offset_left = -764.0
	top_bar.offset_right = 826.0
	top_bar.offset_top = 34.0
	top_bar.offset_bottom = 96.0
	top_bar.custom_minimum_size = Vector2(1590.0, 62.0)
	top_bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	top_bar.add_theme_constant_override("separation", 18)
	add_child(top_bar)

	var tabs_meta: Array[Array] = [
		["cultivation", tr("HUD_TAB_CASKET_1")],
		["specialization", tr("HUD_TAB_CASKET_2")],
		["inventory", tr("HUD_TAB_CASKET_3")],
		["journal", tr("HUD_TAB_CASKET_5")],
	]
	for tpair: Array in tabs_meta:
		var tid: String = str(tpair[0])
		var tlabel: String = str(tpair[1])
		var tbtn: Button = Button.new()
		tbtn.text = tlabel
		tbtn.focus_mode = Control.FOCUS_NONE
		tbtn.custom_minimum_size = Vector2(256.0, 56.0)
		tbtn.pressed.connect(func() -> void: open_tab(tid))
		top_bar.add_child(tbtn)
		_tab_buttons[tid] = tbtn

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)

	var stones_badge: Label = Label.new()
	stones_badge.name = "StonesBadge"
	stones_badge.add_theme_font_size_override("font_size", UIThemeBuilder.FS_SUBTITLE)
	stones_badge.add_theme_color_override("font_color", UIThemeBuilder.COL_BRONZE_GOLD)
	top_bar.add_child(stones_badge)

	var close_btn: Button = Button.new()
	close_btn.text = tr("UI_BTN_CLOSE")
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(170.0, 48.0)
	close_btn.pressed.connect(close_casket)
	top_bar.add_child(close_btn)

	_tome_rig = Control.new()
	_tome_rig.name = "TomeSpreadRig"
	_tome_rig.anchor_left = 0.5
	_tome_rig.anchor_right = 0.5
	_tome_rig.anchor_top = 0.5
	_tome_rig.anchor_bottom = 0.5
	_tome_rig.offset_left = -852.0
	_tome_rig.offset_right = 852.0
	_tome_rig.offset_top = -394.0
	_tome_rig.offset_bottom = 470.0
	_tome_rig.custom_minimum_size = Vector2(1704.0, 864.0)
	_tome_rig.pivot_offset = Vector2(852.0, 432.0)
	add_child(_tome_rig)

	var tome_plate: TextureRect = TextureRect.new()
	tome_plate.name = "TomeSpreadPlate"
	tome_plate.position = Vector2.ZERO
	tome_plate.size = Vector2(1704.0, 864.0)
	tome_plate.custom_minimum_size = Vector2(1704.0, 864.0)
	tome_plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tome_plate.stretch_mode = TextureRect.STRETCH_SCALE
	tome_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tome_plate.texture = _get_cached_tex(TEX_TOME_SPREAD)
	_tome_rig.add_child(tome_plate)

	_crease_overlay = _TomeCreaseOverlay.new()
	_crease_overlay.name = "TomeCreaseOverlay"
	_crease_overlay.position = Vector2.ZERO
	_crease_overlay.size = Vector2(1704.0, 864.0)
	_crease_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tome_rig.add_child(_crease_overlay)

	_content_root = MarginContainer.new()
	_content_root.position = Vector2.ZERO
	_content_root.size = Vector2(1704.0, 864.0)
	_content_root.custom_minimum_size = Vector2(1704.0, 864.0)
	_content_root.add_theme_constant_override("margin_left", 34)
	_content_root.add_theme_constant_override("margin_right", 34)
	_content_root.add_theme_constant_override("margin_top", 20)
	_content_root.add_theme_constant_override("margin_bottom", 22)
	_tome_rig.add_child(_content_root)

	_page_flip_leaf = TextureRect.new()
	_page_flip_leaf.name = "PageFlipLeaf"
	_page_flip_leaf.position = Vector2(552.0, 4.0)
	_page_flip_leaf.size = Vector2(600.0, 856.0)
	_page_flip_leaf.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_page_flip_leaf.stretch_mode = TextureRect.STRETCH_SCALE
	_page_flip_leaf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page_flip_leaf.texture = _get_cached_tex(TEX_PAGE_FLIP_LEAF)
	_page_flip_leaf.visible = false
	_tome_rig.add_child(_page_flip_leaf)

	_page_flip_veil = ColorRect.new()
	_page_flip_veil.name = "PageFlipVeil"
	_page_flip_veil.position = Vector2.ZERO
	_page_flip_veil.size = Vector2(1704.0, 864.0)
	_page_flip_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page_flip_veil.color = Color(0.85, 0.80, 0.72, 0.0)
	_tome_rig.add_child(_page_flip_veil)

	_breakthrough_modal = CenterContainer.new()
	_breakthrough_modal.name = "BreakthroughConfirmModal"
	UIThemeBuilder.bind_full_rect(_breakthrough_modal)
	_breakthrough_modal.visible = false
	add_child(_breakthrough_modal)


func open_tab(tab_id: String) -> void:
	if visible and active_tab == tab_id:
		close_casket()
		return
	var was_open: bool = visible
	var tab_changed: bool = (active_tab != tab_id)
	if not was_open:
		var vp: Viewport = get_viewport()
		_prev_focus_owner = null
		if vp != null:
			var cur_f: Control = vp.gui_get_focus_owner()
			if cur_f != null and is_instance_valid(cur_f) and not is_ancestor_of(cur_f) and cur_f.focus_mode != Control.FOCUS_NONE:
				_prev_focus_owner = cur_f
			if cur_f != null and is_instance_valid(cur_f):
				cur_f.release_focus()

	active_tab = tab_id
	_slot_manually_selected = false
	_pending_formation_swap_slot = 0
	_pending_marrow_reset_confirm = false
	if not CampaignState.recruited_order.has(selected_char_id):
		selected_char_id = "gu_changqing"
	if _breakthrough_modal != null:
		_breakthrough_modal.visible = false
	visible = true
	InputRouter.set_mode(InputRouter.MODE_MODAL_MENU)
	if audio_director != null:
		audio_director.play_sfx("sfx_ui_page_turn", AudioDirector.TIER_B, true)
	rebuild_current_tab()
	_play_tome_transition(not was_open, tab_changed)


func try_close_submodal() -> bool:
	if _breakthrough_modal != null and _breakthrough_modal.visible:
		_breakthrough_modal.visible = false
		if audio_director != null:
			audio_director.play_sfx("sfx_ui_jade_click", AudioDirector.TIER_B, true)
		return true
	if _pending_marrow_reset_confirm:
		_pending_marrow_reset_confirm = false
		rebuild_current_tab()
		return true
	return false


func _play_tome_transition(is_unfold: bool, tab_changed: bool) -> void:
	if _tome_rig == null:
		return
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
		_active_tween = null

	_tome_rig.pivot_offset = Vector2(852.0, 432.0)
	if SaveManager.reduced_motion or not is_inside_tree() or (not is_unfold and not tab_changed):
		_tome_rig.scale = Vector2.ONE
		_tome_rig.modulate = Color.WHITE
		if _page_flip_veil != null:
			_page_flip_veil.color = Color(0.85, 0.80, 0.72, 0.0)
		if _page_flip_leaf != null:
			_page_flip_leaf.visible = false
		return

	_active_tween = create_tween()
	_active_tween.set_parallel(true)
	if is_unfold:
		_tome_rig.scale = Vector2(0.955, 0.978)
		_tome_rig.modulate = Color(1.0, 0.99, 0.96, 0.88)
		_page_flip_veil.color = Color(0.85, 0.80, 0.72, 0.22)
		_page_flip_leaf.visible = false
		_active_tween.tween_property(_tome_rig, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_active_tween.tween_property(_tome_rig, "modulate", Color.WHITE, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_active_tween.tween_property(_page_flip_veil, "color:a", 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		_tome_rig.scale = Vector2(0.985, 1.0)
		_tome_rig.modulate = Color.WHITE
		_page_flip_veil.color = Color(0.86, 0.81, 0.73, 0.24)
		_page_flip_leaf.position = Vector2(880.0, 4.0)
		_page_flip_leaf.modulate = Color(1.0, 1.0, 1.0, 0.52)
		_page_flip_leaf.visible = (_page_flip_leaf.texture != null)
		_active_tween.tween_property(_tome_rig, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_active_tween.tween_property(_page_flip_veil, "color:a", 0.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_active_tween.tween_property(_page_flip_leaf, "position:x", 220.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_active_tween.tween_property(_page_flip_leaf, "modulate:a", 0.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_active_tween.chain().tween_callback(func() -> void:
			if _page_flip_leaf != null:
				_page_flip_leaf.visible = false
		)


func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if _breakthrough_modal != null and _breakthrough_modal.visible:
				return
			var gpos: Vector2 = get_global_mouse_position()
			var inside_tome: bool = (_tome_rig != null and _tome_rig.get_global_rect().has_point(gpos))
			var inside_top: bool = (_top_bar != null and _top_bar.get_global_rect().has_point(gpos))
			if not inside_tome and not inside_top:
				close_casket()
				accept_event()


func _collect_scroll_containers(node: Node, out_list: Array[ScrollContainer]) -> void:
	if node == null:
		return
	if node is ScrollContainer:
		out_list.append(node as ScrollContainer)
	for ch: Node in node.get_children():
		if not ch.is_queued_for_deletion():
			_collect_scroll_containers(ch, out_list)


func _restore_saved_scroll_offsets(tab_key: String) -> void:
	if not visible or active_tab != tab_key or _content_root == null:
		return
	var scrolls: Array[ScrollContainer] = []
	_collect_scroll_containers(_content_root, scrolls)
	for i: int in range(scrolls.size()):
		var skey: String = "%s:%d" % [tab_key, i]
		if _saved_scroll_offsets.has(skey):
			scrolls[i].scroll_vertical = int(_saved_scroll_offsets[skey])


func close_casket() -> void:
	if not visible:
		return
	_pending_marrow_reset_confirm = false
	_saved_scroll_offsets.clear()
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
		_active_tween = null
	if _page_flip_leaf != null:
		_page_flip_leaf.visible = false
	if _page_flip_veil != null:
		_page_flip_veil.color.a = 0.0
	if _tome_rig != null:
		_tome_rig.scale = Vector2.ONE
		_tome_rig.modulate = Color.WHITE
	if _breakthrough_modal != null:
		_breakthrough_modal.visible = false

	visible = false
	var vp: Viewport = get_viewport()
	if vp != null:
		var cur_f: Control = vp.gui_get_focus_owner()
		if cur_f != null and is_instance_valid(cur_f):
			cur_f.release_focus()
		if _prev_focus_owner != null and is_instance_valid(_prev_focus_owner) and _prev_focus_owner.is_visible_in_tree() and _prev_focus_owner.focus_mode != Control.FOCUS_NONE:
			_prev_focus_owner.grab_focus()
	_prev_focus_owner = null

	InputRouter.set_mode(InputRouter.MODE_WORLD_COMBAT)
	if audio_director != null:
		audio_director.play_sfx("sfx_ui_jade_click", AudioDirector.TIER_B, true)
	casket_closed.emit()


func rebuild_current_tab() -> void:
	if not visible:
		return
	CampaignState.recalculate_all_party_stats(false)

	var prev_scrolls: Array[ScrollContainer] = []
	_collect_scroll_containers(_content_root, prev_scrolls)
	for si: int in range(prev_scrolls.size()):
		_saved_scroll_offsets["%s:%d" % [active_tab, si]] = prev_scrolls[si].scroll_vertical

	var sb_act: StyleBox = _make_tex_stylebox(
		TEX_TAB_ACTIVE, 44, 10, 44, 16, 26.0, 6.0, 26.0, 11.0,
		Color(0.22, 0.13, 0.10, 0.98), UIThemeBuilder.COL_BRONZE_GOLD
	)
	var sb_idle: StyleBox = _make_tex_stylebox(
		TEX_TAB_INACTIVE, 44, 10, 44, 14, 26.0, 6.0, 26.0, 10.0,
		Color(0.12, 0.10, 0.09, 0.94), UIThemeBuilder.COL_BRONZE_DIM
	)
	var sb_hov: StyleBox = _make_tex_stylebox(
		TEX_TAB_ACTIVE, 44, 10, 44, 16, 26.0, 6.0, 26.0, 11.0,
		Color(0.18, 0.12, 0.10, 0.96), UIThemeBuilder.COL_BRONZE_GOLD
	)

	for tid_var: Variant in _tab_buttons.keys():
		var tid: String = str(tid_var)
		var b: Button = _tab_buttons[tid] as Button
		var is_cur: bool = (tid == active_tab)
		var st: StyleBox = sb_act if is_cur else sb_idle
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", sb_act if is_cur else sb_hov)
		b.add_theme_stylebox_override("pressed", sb_act)
		b.add_theme_color_override("font_color", UIThemeBuilder.COL_GILT_BRIGHT if is_cur else UIThemeBuilder.COL_XUAN_WARM)
		b.add_theme_color_override("font_hover_color", UIThemeBuilder.COL_GILT_BRIGHT)
		b.add_theme_font_size_override("font_size", 19 if is_cur else 18)

	var sb_lbl: Label = find_child("StonesBadge", true, false) as Label
	if sb_lbl != null:
		sb_lbl.text = "◆ %s：%d  " % [tr("TERM_SPIRIT_STONE"), CampaignState.spirit_stones]

	if _crease_overlay != null:
		_crease_overlay.is_three_page = (active_tab == "cultivation")
		_crease_overlay.queue_redraw()

	if _tab1_studio_stage != null and is_instance_valid(_tab1_studio_stage):
		var st_p: Node = _tab1_studio_stage.get_parent()
		if st_p != null and st_p != self:
			st_p.remove_child(_tab1_studio_stage)
			add_child(_tab1_studio_stage)
		_tab1_studio_stage.visible = false

	for ch: Node in _content_root.get_children():
		ch.queue_free()

	match active_tab:
		"cultivation":
			_build_tab_cultivation()
		"specialization":
			_build_tab_specialization()
		"inventory":
			_build_tab_inventory_and_sword_box()
		"journal":
			_build_tab_journal()

	call_deferred("_restore_saved_scroll_offsets", active_tab)


## ==================== 三槽器物化【破境叩关祭坛】与无丹【裂脉强渡】二次确认 ====================
func _next_breakthrough_realm(cur_realm: String) -> String:
	if cur_realm == "mortal":
		return "qi_refining_1"
	elif cur_realm == "qi_refining_1":
		return "qi_refining_2"
	return ""


func request_breakthrough(char_id: String = "", force_cracked: bool = false) -> bool:
	var cid: String = char_id if char_id != "" else selected_char_id
	if NotifyHub.combat_active or not CampaignState.party_members.has(cid):
		return false
	var m: Dictionary = CampaignState.party_members[cid] as Dictionary
	var next_r: String = _next_breakthrough_realm(str(m.get("realm_id", "mortal")))
	if next_r == "":
		open_breakthrough_confirm(cid)
		return false
	var pill_cnt: int = CampaignState.get_item_count("item_ningqi_vein_pill")
	if pill_cnt <= 0 and not force_cracked:
		open_breakthrough_confirm(cid)
		return false
	var final_grade: String = "cracked"
	if pill_cnt > 0:
		CampaignState.remove_item("item_ningqi_vein_pill", 1)
		var max_bond: int = maxi(int(CampaignState.companion_bonds.get("shen_qinghe", 1)), int(CampaignState.companion_bonds.get("pei_zhao", 1)))
		var eval_d: Dictionary = StatLedger.evaluate_breakthrough_grade(true, CampaignState.unlocked_formations.size() >= 2, max_bond, true, false)
		final_grade = str(eval_d.get("grade", "solid"))
		CampaignState.advance_member_realm(cid, next_r, final_grade)
	else:
		CampaignState.advance_member_realm(cid, next_r, "cracked")
	if _breakthrough_modal != null:
		_breakthrough_modal.visible = false
	if audio_director != null:
		audio_director.play_sfx("sfx_ui_seal_stamp", AudioDirector.TIER_A, true)
	_pending_equip_flourish = true
	rebuild_current_tab()
	var next_rdef: Dictionary = DataDB.get_realm(next_r)
	breakthrough_completed.emit(cid, DataDB.loc(str(next_rdef.get("name_key", next_r))), final_grade)
	return true


func open_breakthrough_confirm(char_id: String = "") -> void:
	var cid: String = char_id if char_id != "" else selected_char_id
	if _breakthrough_modal == null or not CampaignState.party_members.has(cid):
		return
	for ch: Node in _breakthrough_modal.get_children():
		ch.queue_free()

	var m: Dictionary = CampaignState.party_members[cid] as Dictionary
	var cur_r: String = str(m.get("realm_id", "mortal"))
	var next_r: String = _next_breakthrough_realm(cur_r)
	var pill_cnt: int = CampaignState.get_item_count("item_ningqi_vein_pill")
	var has_array: bool = CampaignState.unlocked_formations.size() >= 2
	var max_bond: int = maxi(int(CampaignState.companion_bonds.get("shen_qinghe", 1)), int(CampaignState.companion_bonds.get("pei_zhao", 1)))

	var backdrop_dim: ColorRect = ColorRect.new()
	backdrop_dim.custom_minimum_size = Vector2(1920.0, 1080.0)
	backdrop_dim.color = Color(0.03, 0.03, 0.02, 0.65)
	_breakthrough_modal.add_child(backdrop_dim)

	var center_in: CenterContainer = CenterContainer.new()
	UIThemeBuilder.bind_full_rect(center_in)
	backdrop_dim.add_child(center_in)

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(860.0, 448.0)
	card.add_theme_stylebox_override("panel", UIThemeBuilder.make_modal_scroll_box(32.0, 24.0, 32.0, 24.0))
	center_in.add_child(card)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)

	var title_txt: String = tr("CASKET_CONFIRM_CRACKED_TITLE") if pill_cnt <= 0 else "【破境静室 · 三器共鸣叩关台】"
	var t_lbl: Label = _dark_label(title_txt, 24, Color("#8E2822") if pill_cnt <= 0 else Color("#4A2818"))
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	vb.add_child(t_lbl)

	# 三槽器物化叩关台（主丹鼎槽 · 奇门阵盘 · 同道金兰印）
	var altar_hb: HBoxContainer = HBoxContainer.new()
	altar_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	altar_hb.add_theme_constant_override("separation", 16)
	vb.add_child(altar_hb)

	var vessels: Array[Dictionary] = [
		{
			"icon": "res://assets/ui/icons/pill_breakthrough.png",
			"title": "主丹鼎槽",
			"sub": ("凝气护脉丹 ×%d" % pill_cnt) if pill_cnt > 0 else "尚无护脉主丹",
			"lit": pill_cnt > 0,
			"warn": pill_cnt <= 0,
		},
		{
			"icon": "res://assets/ui/icons/hud_formation_bagua.png",
			"title": "辅材阵盘",
			"sub": "奇门阵图已共鸣" if has_array else "待参悟奇门阵图",
			"lit": has_array,
			"warn": false,
		},
		{
			"icon": "res://assets/ui/icons/sk_bond_qinglian.png",
			"title": "同道护法",
			"sub": "金兰 %d 阶护脉" % max_bond,
			"lit": max_bond >= 2,
			"warn": false,
		},
	]
	for vd: Dictionary in vessels:
		var is_lit: bool = bool(vd["lit"])
		var is_warn: bool = bool(vd["warn"])
		var vcard: PanelContainer = PanelContainer.new()
		vcard.custom_minimum_size = Vector2(242.0, 158.0)
		var vsb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(
			Color(0.11, 0.18, 0.15, 0.96) if is_lit else (Color(0.20, 0.11, 0.10, 0.96) if is_warn else Color(0.15, 0.13, 0.12, 0.94)),
			Color("#68D8B2") if is_lit else (UIThemeBuilder.COL_CINNABAR_RED if is_warn else UIThemeBuilder.COL_BRONZE_DIM),
			2 if (is_lit or is_warn) else 1, 6
		)
		vsb.content_margin_left = 12.0
		vsb.content_margin_right = 12.0
		vsb.content_margin_top = 12.0
		vsb.content_margin_bottom = 10.0
		vcard.add_theme_stylebox_override("panel", vsb)
		altar_hb.add_child(vcard)

		var vvb: VBoxContainer = VBoxContainer.new()
		vvb.alignment = BoxContainer.ALIGNMENT_CENTER
		vvb.add_theme_constant_override("separation", 6)
		vcard.add_child(vvb)

		var ic_wrap: CenterContainer = CenterContainer.new()
		vvb.add_child(ic_wrap)
		var ic_rect: TextureRect = TextureRect.new()
		ic_rect.custom_minimum_size = Vector2(60.0, 60.0)
		ic_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic_rect.texture = _get_cached_tex(str(vd["icon"]))
		ic_rect.modulate = Color.WHITE if is_lit else Color(0.65, 0.62, 0.58, 0.85)
		ic_wrap.add_child(ic_rect)

		var vt: Label = Label.new()
		vt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vt.text = "%s %s" % ["✓" if is_lit else ("▲" if is_warn else "○"), str(vd["title"])]
		vt.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
		vt.add_theme_font_size_override("font_size", 17)
		vt.add_theme_color_override("font_color", Color("#8EE0C0") if is_lit else (Color("#F0927E") if is_warn else UIThemeBuilder.COL_XUAN_WARM))
		vvb.add_child(vt)

		var vs: Label = Label.new()
		vs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vs.text = str(vd["sub"])
		vs.add_theme_font_size_override("font_size", 16)
		vs.add_theme_color_override("font_color", UIThemeBuilder.COL_XUAN_PAPER)
		vvb.add_child(vs)

	if next_r == "":
		var cap_l: Label = _dark_label("当前角色已臻第一章修为圆满（炼气二层），待东赴青云山门再叩筑基仙关。", 18, Color("#1F4E3D"))
		cap_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(cap_l)
	elif pill_cnt <= 0:
		vb.add_child(_dark_label(tr("CASKET_CONFIRM_CRACKED_BODY"), 17, Color("#8E2822")))
	else:
		var next_name: String = DataDB.loc(str(DataDB.get_realm(next_r).get("name_key", next_r)))
		var will_flawless: bool = has_array and max_bond >= 2
		var summary_txt: String = ""
		if will_flawless:
			summary_txt = "三器齐备，天人交泰！此次服丹叩关将晋入【%s】并直铸【天道无瑕道基 · 全五维 +8%%】！" % next_name
		else:
			var miss_arr: PackedStringArray = PackedStringArray()
			if not has_array:
				miss_arr.append("【奇门辅阵】")
			if max_bond < 2:
				miss_arr.append("【二阶同道金兰】")
			summary_txt = "主丹已备（尚缺%s护法），当前服丹叩关将晋入【%s】并稳铸【地道稳固道基】。" % ["与".join(miss_arr), next_name]
		var ok_l: Label = _dark_label(summary_txt, 17, Color("#1F4E3D") if will_flawless else Color("#4A331C"))
		ok_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(ok_l)

	var btn_hb: HBoxContainer = HBoxContainer.new()
	btn_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_hb.add_theme_constant_override("separation", 20)
	vb.add_child(btn_hb)

	var cancel_b: Button = Button.new()
	cancel_b.custom_minimum_size = Vector2(160.0, 42.0)
	cancel_b.text = tr("UI_BTN_CANCEL")
	cancel_b.focus_mode = Control.FOCUS_NONE
	cancel_b.pressed.connect(func() -> void: _breakthrough_modal.visible = false)
	btn_hb.add_child(cancel_b)

	if next_r != "":
		var confirm_b: Button = Button.new()
		confirm_b.custom_minimum_size = Vector2(240.0, 42.0)
		confirm_b.focus_mode = Control.FOCUS_NONE
		confirm_b.disabled = NotifyHub.combat_active
		if pill_cnt <= 0:
			confirm_b.text = "%s（%s）" % [tr("UI_BTN_CONFIRM"), tr("CASKET_BTN_FORCE_CRACKED")]
			confirm_b.pressed.connect(func() -> void:
				if not NotifyHub.combat_active:
					request_breakthrough(cid, true)
			)
		else:
			confirm_b.text = "%s · 服丹叩关" % tr("UI_BTN_CONFIRM")
			confirm_b.pressed.connect(func() -> void:
				if not NotifyHub.combat_active:
					request_breakthrough(cid, false)
			)
		btn_hb.add_child(confirm_b)

	_breakthrough_modal.visible = true


## ==================== Tab 1：【修行 · 兵甲】（盘膝坐忘水墨奇经八脉交互图 + 3+2 兵甲 + 账本对比） ====================
func _build_tab_cultivation() -> void:
	var cols: HBoxContainer = HBoxContainer.new()
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 0)
	_content_root.add_child(cols)

	var m: Dictionary = CampaignState.party_members.get(selected_char_id, {}) as Dictionary
	var cdef: Dictionary = DataDB.get_character(selected_char_id)
	var realm_id_s: String = str(m.get("realm_id", "mortal"))
	var rdef: Dictionary = DataDB.get_realm(realm_id_s)
	var sheet: Dictionary = m.get("sheet", {}) as Dictionary
	var foundation_grade: String = str(m.get("dao_foundation_grade", "solid"))
	var bruise_cnt: int = int(m.get("meridian_bruise", 0))

	# 左页（宽 556px，确保 Rect2i(160..320, 240..380) 暖宣底纸 R > B 且 mean_luma > 0.50）
	var left_col: VBoxContainer = VBoxContainer.new()
	left_col.custom_minimum_size = Vector2(556.0, 820.0)
	left_col.add_theme_constant_override("separation", 4)
	cols.add_child(left_col)

	var char_row: HBoxContainer = HBoxContainer.new()
	char_row.custom_minimum_size = Vector2(556.0, 36.0)
	char_row.add_theme_constant_override("separation", 6)
	left_col.add_child(char_row)
	for cid: String in CampaignState.recruited_order:
		var cd: Dictionary = DataDB.get_character(cid)
		var cb: Button = _make_xuan_slip_button(
			("★ " if cid == selected_char_id else "") + DataDB.loc(str(cd.get("name_key", cid))),
			cid == selected_char_id
		)
		cb.custom_minimum_size = Vector2(96.0, 34.0)
		cb.pressed.connect(func() -> void:
			selected_char_id = cid
			rebuild_current_tab()
		)
		char_row.add_child(cb)

	var spacer_ch: Control = Control.new()
	spacer_ch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	char_row.add_child(spacer_ch)

	var mode_btn: Button = _make_xuan_slip_button(
		"八脉古图" if _tab1_view_mode == "3d" else "3D真身",
		false
	)
	mode_btn.name = "Tab1ViewModeToggle"
	mode_btn.custom_minimum_size = Vector2(106.0, 34.0)
	mode_btn.tooltip_text = "切换【3D 实时演武真身】与【宋明水墨奇经八脉图】"
	mode_btn.pressed.connect(func() -> void:
		_tab1_view_mode = "meridian" if _tab1_view_mode == "3d" else "3d"
		if audio_director != null:
			audio_director.play_sfx("sfx_ui_jade_click", AudioDirector.TIER_B, true)
		rebuild_current_tab()
	)
	char_row.add_child(mode_btn)

	var meridian_stage: Control = Control.new()
	meridian_stage.name = "MeridianStage"
	meridian_stage.custom_minimum_size = Vector2(556.0, 552.0)
	meridian_stage.size = Vector2(556.0, 552.0)
	left_col.add_child(meridian_stage)

	var acu_canvas: _MeridianAcupointCanvas = _MeridianAcupointCanvas.new()
	acu_canvas.position = Vector2.ZERO
	acu_canvas.size = Vector2(556.0, 552.0)
	acu_canvas.realm_id = realm_id_s
	acu_canvas.foundation_grade = foundation_grade
	acu_canvas.meridian_bruise = bruise_cnt
	acu_canvas.selected_acu = _selected_acupoint_id
	acu_canvas.fig_offset = Vector2(42.0, 2.0)

	if _tab1_view_mode == "3d":
		# 先在 3D 真身背后绘制温润青玉足畔阵环与宋明背光细弧（零遮挡人物五官与躯干，不抢拖拽事件）
		acu_canvas.draw_3d_halo_only = true
		acu_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
		meridian_stage.add_child(acu_canvas)

		if _tab1_studio_stage == null or not is_instance_valid(_tab1_studio_stage):
			_tab1_studio_stage = StudioStageMod.new()
			_tab1_studio_stage.name = "DaoCasketStudio3D"
			_tab1_studio_stage.transparent_stage = true
			_tab1_studio_stage.interactive_orbit = true
			_tab1_studio_stage.show_pedestal = false
			_tab1_studio_stage.viewport_resolution = Vector2i(768, 768)
		if _tab1_studio_stage.get_parent() != null:
			_tab1_studio_stage.get_parent().remove_child(_tab1_studio_stage)
		_tab1_studio_stage.position = Vector2(22.0, 0.0)
		_tab1_studio_stage.size = Vector2(512.0, 504.0)
		_tab1_studio_stage.custom_minimum_size = Vector2(512.0, 504.0)
		_tab1_studio_stage.visible = true
		meridian_stage.add_child(_tab1_studio_stage)

		var eq_live: Dictionary = m.get("equipped", {}) as Dictionary
		_tab1_studio_stage.set_unsheathed_mode(1, true)
		_tab1_studio_stage.set_actor(selected_char_id, eq_live)
		if _pending_equip_flourish:
			_pending_equip_flourish = false
			_tab1_studio_stage.trigger_equip_flourish()

		var cartouche_3d: PanelContainer = PanelContainer.new()
		cartouche_3d.position = Vector2(502.0, 14.0)
		cartouche_3d.custom_minimum_size = Vector2(42.0, 148.0)
		cartouche_3d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb_cart3: StyleBoxFlat = StyleBoxFlat.new()
		sb_cart3.bg_color = Color(0.84, 0.79, 0.70, 0.90)
		sb_cart3.border_color = Color("#3F3224")
		sb_cart3.set_border_width_all(2)
		sb_cart3.content_margin_left = 6.0
		sb_cart3.content_margin_right = 6.0
		sb_cart3.content_margin_top = 8.0
		sb_cart3.content_margin_bottom = 8.0
		cartouche_3d.add_theme_stylebox_override("panel", sb_cart3)
		meridian_stage.add_child(cartouche_3d)
		var cart3_lbl: Label = Label.new()
		cart3_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cart3_lbl.text = "真\n身\n演\n武\n鉴"
		cart3_lbl.add_theme_font_size_override("font_size", 17)
		cart3_lbl.add_theme_color_override("font_color", Color("#241D17"))
		cartouche_3d.add_child(cart3_lbl)

		# 底部演武操控条（360° 拖拽提示 + 待机 / 挥招 / 半身特写，全字号 >= 16px）
		var ctrl_bar: HBoxContainer = HBoxContainer.new()
		ctrl_bar.position = Vector2(8.0, 510.0)
		ctrl_bar.size = Vector2(540.0, 36.0)
		ctrl_bar.alignment = BoxContainer.ALIGNMENT_CENTER
		ctrl_bar.add_theme_constant_override("separation", 8)
		meridian_stage.add_child(ctrl_bar)

		var btn_idle: Button = _make_xuan_slip_button("持械待机", false)
		btn_idle.custom_minimum_size = Vector2(96.0, 34.0)
		btn_idle.pressed.connect(func() -> void:
			if _tab1_studio_stage != null and is_instance_valid(_tab1_studio_stage):
				_tab1_studio_stage.set_unsheathed_mode(1, true)
				_tab1_studio_stage.play_preview_action("idle", 0.25, 1)
		)
		ctrl_bar.add_child(btn_idle)

		var btn_act: Button = _make_xuan_slip_button("挥招演武", false)
		btn_act.custom_minimum_size = Vector2(96.0, 34.0)
		btn_act.pressed.connect(func() -> void:
			if _tab1_studio_stage != null and is_instance_valid(_tab1_studio_stage):
				var demo_st: String = "skill_ult"
				if selected_char_id == "pei_zhao":
					demo_st = "pei_whirl"
				elif selected_char_id == "shen_qinghe":
					demo_st = "lotus_cast_release"
				_tab1_studio_stage.play_preview_action(demo_st, 1.55, 1)
				if audio_director != null:
					audio_director.play_sfx("sfx_ui_jade_click", AudioDirector.TIER_B, true)
		)
		ctrl_bar.add_child(btn_act)

		var is_bust_now: bool = (_tab1_studio_stage.current_framing == "bust")
		acu_canvas.hide_foot_ring = is_bust_now
		acu_canvas.queue_redraw()
		var btn_frame: Button = _make_xuan_slip_button("全身总览" if is_bust_now else "半身特写", is_bust_now)
		btn_frame.custom_minimum_size = Vector2(96.0, 34.0)
		btn_frame.pressed.connect(func() -> void:
			if _tab1_studio_stage != null and is_instance_valid(_tab1_studio_stage):
				var nxt_f: String = "full" if _tab1_studio_stage.current_framing == "bust" else "bust"
				_tab1_studio_stage.set_camera_framing(nxt_f, false)
		)
		for conn_d: Dictionary in _tab1_studio_stage.framing_changed.get_connections():
			var old_cb: Callable = conn_d.get("callable", Callable()) as Callable
			if old_cb.is_valid():
				_tab1_studio_stage.framing_changed.disconnect(old_cb)
		_tab1_studio_stage.framing_changed.connect(func(mode_s: String) -> void:
			var bust_on: bool = (mode_s == "bust")
			if is_instance_valid(btn_frame):
				btn_frame.text = "全身总览" if bust_on else "半身特写"
			if is_instance_valid(acu_canvas):
				acu_canvas.hide_foot_ring = bust_on
				acu_canvas.queue_redraw()
		)
		ctrl_bar.add_child(btn_frame)

		var drag_hint: Label = _dark_label("左键拖转 · 滚轮拉近", 16, Color("#564636"))
		drag_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
		drag_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ctrl_bar.add_child(drag_hint)
	else:
		var fig_rect: TextureRect = TextureRect.new()
		fig_rect.name = "MeridianFigureRect"
		fig_rect.position = Vector2(42.0, 2.0)
		fig_rect.size = Vector2(460.0, 550.0)
		fig_rect.custom_minimum_size = Vector2(460.0, 550.0)
		fig_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fig_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		fig_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fig_rect.texture = _get_cached_tex(TEX_MERIDIAN_FIG)
		meridian_stage.add_child(fig_rect)

		meridian_stage.add_child(acu_canvas)

		var callouts: Array[Array] = [
			[tr("CASKET_ACU_BAIHUI"), Vector2(142.0, 36.0)],
			[tr("CASKET_ACU_NIWAN"), Vector2(416.0, 84.0)],
			[tr("CASKET_ACU_SHANZHONG"), Vector2(88.0, 224.0)],
			[tr("CASKET_ACU_ZHONGWAN"), Vector2(422.0, 282.0)],
			[tr("CASKET_ACU_QIHAI"), Vector2(86.0, 328.0)],
			[tr("CASKET_ACU_DANTIAN"), Vector2(422.0, 456.0)],
			[tr("CASKET_ACU_LAOGONG"), Vector2(26.0, 396.0)],
		]
		for co: Array in callouts:
			var cl: Label = Label.new()
			cl.text = str(co[0])
			cl.position = co[1] as Vector2
			cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cl.add_theme_font_size_override("font_size", 16)
			cl.add_theme_color_override("font_color", Color("#261F19"))
			meridian_stage.add_child(cl)

		var cartouche: PanelContainer = PanelContainer.new()
		cartouche.position = Vector2(500.0, 22.0)
		cartouche.custom_minimum_size = Vector2(42.0, 148.0)
		cartouche.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb_cart: StyleBoxFlat = StyleBoxFlat.new()
		sb_cart.bg_color = Color(0.84, 0.79, 0.70, 0.92)
		sb_cart.border_color = Color("#3F3224")
		sb_cart.set_border_width_all(2)
		sb_cart.content_margin_left = 6.0
		sb_cart.content_margin_right = 6.0
		sb_cart.content_margin_top = 8.0
		sb_cart.content_margin_bottom = 8.0
		cartouche.add_theme_stylebox_override("panel", sb_cart)
		meridian_stage.add_child(cartouche)
		var cart_lbl: Label = Label.new()
		cart_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cart_lbl.text = "奇\n经\n八\n脉\n图"
		cart_lbl.add_theme_font_size_override("font_size", 17)
		cart_lbl.add_theme_color_override("font_color", Color("#241D17"))
		cartouche.add_child(cart_lbl)

	# 左页底部：道基牌匾 + 悬停穴位释义 + 【破境试炼】入口
	var plaque_box: PanelContainer = PanelContainer.new()
	plaque_box.custom_minimum_size = Vector2(552.0, 214.0)
	var sb_plaque: StyleBoxFlat = StyleBoxFlat.new()
	sb_plaque.bg_color = Color(0.84, 0.79, 0.70, 0.96)
	sb_plaque.border_color = Color("#8E2822") if foundation_grade == "cracked" else Color("#7A6344")
	sb_plaque.set_border_width_all(2)
	sb_plaque.set_corner_radius_all(3)
	sb_plaque.content_margin_left = 14.0
	sb_plaque.content_margin_right = 14.0
	sb_plaque.content_margin_top = 10.0
	sb_plaque.content_margin_bottom = 10.0
	plaque_box.add_theme_stylebox_override("panel", sb_plaque)
	left_col.add_child(plaque_box)

	var pvb: VBoxContainer = VBoxContainer.new()
	pvb.add_theme_constant_override("separation", 5)
	plaque_box.add_child(pvb)

	var realm_cn: String = DataDB.loc(str(rdef.get("name_key", "")))
	var grade_badge: String = "【地道稳固道基】"
	var grade_col: Color = Color("#2C241D")
	if foundation_grade == "flawless":
		grade_badge = "【天道无瑕】（全五维 +8%）"
		grade_col = Color("#1F4E3D")
	elif foundation_grade == "cracked":
		grade_badge = tr("CASKET_FOUNDATION_CRACKED")
		grade_col = Color("#8E2822")

	var g_hdr: Label = _dark_label("当前道基：%s · %s" % [realm_cn, grade_badge], 18, grade_col)
	g_hdr.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	pvb.add_child(g_hdr)

	var bruise_note: String = (" · 经脉暗伤 %d 层" % bruise_cnt) if bruise_cnt > 0 else ""
	var sub_line: String = "%s · 寿元上限 %d 载%s" % [
		DataDB.loc(str(cdef.get("title_key", ""))),
		int(sheet.get("lifespan_max", 80)),
		bruise_note,
	]
	pvb.add_child(_dark_label(sub_line, 16, Color("#8E2822") if bruise_cnt > 0 else Color("#245242")))

	var acu_notes: Dictionary = {
		"baihui": "❖【百会祖窍】诸阳之会，天道无瑕道基成时神光自顶门贯通。",
		"niwan": "❖【泥丸神庭】神识凝聚之所，主司仙术清明与破妄灵觉。",
		"shanzhong": "❖【膻中气府】宗气流转中枢，经脉暗伤淤积时首当其冲。",
		"zhongwan": "❖【中脘丹枢】受纳灵药精华，化解丹毒温养五脏。",
		"qihai": "❖【气海灵源】生发先天元气，辅佐护体罡气绵延不绝。",
		"dantian": "❖【下丹田炉】周天真元归藏总枢（移至穴位玉环可逐处探脉）。",
		"laogong_l": "❖【双掌劳宫】炼气贯通双臂后，催发剑气与法印收放自如。",
	}
	var init_note_txt: String = (
		"❖【3D 实时演武真身】左键拖拽 360° 旋观人物与器物挂件，点右上【八脉古图】可探奇经。"
		if _tab1_view_mode == "3d"
		else str(acu_notes.get(_selected_acupoint_id, acu_notes["dantian"]))
	)
	var acu_info_lbl: Label = _dark_label(init_note_txt, 16, Color("#4A331C"))
	pvb.add_child(acu_info_lbl)

	acu_canvas.acupoint_focused.connect(func(aid: String) -> void:
		_selected_acupoint_id = aid
		acu_info_lbl.text = str(acu_notes.get(aid, acu_notes["dantian"]))
		if audio_director != null:
			audio_director.play_sfx("sfx_ui_jade_click", AudioDirector.TIER_B, true)
	)

	var bt_row: HBoxContainer = HBoxContainer.new()
	bt_row.alignment = BoxContainer.ALIGNMENT_END
	pvb.add_child(bt_row)

	var bt_btn: Button = _make_bronze_action_button("【%s】" % tr("CASKET_BTN_BREAKTHROUGH"), Vector2(224.0, 36.0))
	bt_btn.disabled = NotifyHub.combat_active
	bt_btn.pressed.connect(func() -> void:
		if not NotifyHub.combat_active:
			open_breakthrough_confirm(selected_char_id)
	)
	bt_row.add_child(bt_btn)

	var gutter_1: Control = Control.new()
	gutter_1.custom_minimum_size = Vector2(28.0, 10.0)
	cols.add_child(gutter_1)

	# 中页：3+2 浮雕双线兵甲器物槽 + 5 条错金铜框五维潜能条
	var mid_col: VBoxContainer = VBoxContainer.new()
	mid_col.custom_minimum_size = Vector2(512.0, 820.0)
	mid_col.add_theme_constant_override("separation", 8)
	cols.add_child(mid_col)

	var slots_box: VBoxContainer = VBoxContainer.new()
	slots_box.custom_minimum_size = Vector2(512.0, 382.0)
	slots_box.alignment = BoxContainer.ALIGNMENT_CENTER
	slots_box.add_theme_constant_override("separation", 12)
	mid_col.add_child(slots_box)

	var eq_map: Dictionary = m.get("equipped", {}) as Dictionary
	var cand_info: Dictionary = _resolve_comparison_candidate(eq_map)
	var active_cmp_slot: String = str(cand_info.get("slot", _selected_equip_slot))

	var row_top: HBoxContainer = HBoxContainer.new()
	row_top.alignment = BoxContainer.ALIGNMENT_CENTER
	row_top.add_theme_constant_override("separation", 18)
	slots_box.add_child(row_top)
	for sk_top: String in ["weapon", "robe", "boots"]:
		row_top.add_child(_build_embossed_equip_slot(sk_top, str(eq_map.get(sk_top, "")), sk_top == active_cmp_slot))

	var row_bot: HBoxContainer = HBoxContainer.new()
	row_bot.alignment = BoxContainer.ALIGNMENT_CENTER
	row_bot.add_theme_constant_override("separation", 26)
	slots_box.add_child(row_bot)
	for sk_bot: String in ["pendant", "treasure"]:
		row_bot.add_child(_build_embossed_equip_slot(sk_bot, str(eq_map.get(sk_bot, "")), sk_bot == active_cmp_slot))

	var pot_box: VBoxContainer = VBoxContainer.new()
	pot_box.custom_minimum_size = Vector2(512.0, 418.0)
	pot_box.add_theme_constant_override("separation", 10)
	mid_col.add_child(pot_box)

	var pot_pad: MarginContainer = MarginContainer.new()
	pot_pad.add_theme_constant_override("margin_left", 18)
	pot_pad.add_theme_constant_override("margin_right", 18)
	pot_pad.add_theme_constant_override("margin_top", 10)
	pot_box.add_child(pot_pad)

	var pot_inner: VBoxContainer = VBoxContainer.new()
	pot_inner.add_theme_constant_override("separation", 12)
	pot_pad.add_child(pot_inner)

	var free_pts: int = int(m.get("free_potential", 0))
	var pot_hdr: Label = _dark_label("◆ %s（余 %d 点自由潜能）" % [tr("TERM_FIVE_STATS"), free_pts], 18, Color("#4A331C"))
	pot_hdr.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	pot_inner.add_child(pot_hdr)

	var five_vals: Dictionary = sheet.get("five_stats", {}) as Dictionary
	var alloc_vals: Dictionary = m.get("allocated_potential", {}) as Dictionary
	var dew_cnt: int = CampaignState.get_item_count("item_marrow_dew")
	var total_alloc: int = 0
	for ak_var: Variant in alloc_vals.keys():
		total_alloc += int(alloc_vals[str(ak_var)])

	var sb_bar_bg: StyleBox = _make_tex_stylebox(
		TEX_POT_BAR_BG, 12, 6, 12, 6, 4.0, 3.0, 4.0, 3.0,
		Color("#2A231B"), Color("#7D6339")
	)
	var sb_bar_fill: StyleBox = _make_tex_stylebox(
		TEX_POT_BAR_FILL, 4, 4, 4, 4, 0.0, 0.0, 0.0, 0.0,
		Color("#B89149"), Color("#DFBA70")
	)

	var five_meta: Array[Array] = [
		["con", tr("TERM_STAT_CON"), "+12 气血上限 / 脱战回血"],
		["spi", tr("TERM_STAT_SPI"), "+8 真元 / +1.5 仙术 / +0.8 治疗"],
		["str", tr("TERM_STAT_STR"), "+1.6 兵刃飞剑强度 / 破罡力"],
		["end", tr("TERM_STAT_END"), "+2.2 护甲与五灵抗性"],
		["agi", tr("TERM_STAT_AGI"), "+1.2 暴击等级 / +0.15% 移速"],
	]
	for fmeta: Array in five_meta:
		var fkey: String = str(fmeta[0])
		var fcn: String = str(fmeta[1])
		var ftip: String = str(fmeta[2])
		var cur_v: int = int(five_vals.get(fkey, 6))
		var cur_alloc: int = int(alloc_vals.get(fkey, 0))

		var fhb: HBoxContainer = HBoxContainer.new()
		fhb.alignment = BoxContainer.ALIGNMENT_CENTER
		fhb.add_theme_constant_override("separation", 8)
		fhb.tooltip_text = "%s：%d（已投 +%d）· %s" % [fcn, cur_v, cur_alloc, ftip]
		pot_inner.add_child(fhb)

		var flbl: Label = Label.new()
		flbl.custom_minimum_size = Vector2(96.0, 34.0)
		flbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		flbl.text = "%s  %d" % [fcn, cur_v]
		flbl.add_theme_font_size_override("font_size", 19)
		flbl.add_theme_color_override("font_color", UIThemeBuilder.COL_INK_DARK)
		fhb.add_child(flbl)

		var pbar: ProgressBar = ProgressBar.new()
		pbar.custom_minimum_size = Vector2(236.0, 24.0)
		pbar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pbar.min_value = 0.0
		pbar.max_value = 30.0
		pbar.step = 1.0
		pbar.value = clampf(float(cur_v), 0.0, 30.0)
		pbar.show_percentage = false
		pbar.add_theme_stylebox_override("background", sb_bar_bg)
		pbar.add_theme_stylebox_override("fill", sb_bar_fill)
		fhb.add_child(pbar)

		var plus_b: Button = _make_bronze_action_button("+", Vector2(36.0, 34.0))
		plus_b.tooltip_text = "投入 1 点自由潜能（%s）" % ftip
		plus_b.disabled = free_pts <= 0 or NotifyHub.combat_active
		plus_b.pressed.connect(func() -> void:
			if not NotifyHub.combat_active and CampaignState.allocate_potential_point(selected_char_id, fkey, 1):
				rebuild_current_tab()
		)
		fhb.add_child(plus_b)

		var minus_b: Button = _make_bronze_action_button("-", Vector2(36.0, 34.0))
		minus_b.tooltip_text = "服用【洗髓灵露】洗髓归元（需二次确认，100% 无损退回全部潜能点）"
		minus_b.disabled = cur_alloc <= 0 or dew_cnt <= 0 or NotifyHub.combat_active
		minus_b.pressed.connect(func() -> void:
			if not NotifyHub.combat_active:
				_pending_marrow_reset_confirm = true
				rebuild_current_tab()
		)
		fhb.add_child(minus_b)

	if _pending_marrow_reset_confirm and dew_cnt > 0 and total_alloc > 0 and not NotifyHub.combat_active:
		var mconf_hb: HBoxContainer = HBoxContainer.new()
		mconf_hb.add_theme_constant_override("separation", 8)
		pot_inner.add_child(mconf_hb)
		var mconf_l: Label = _dark_label("消耗【洗髓灵露】×1 重置五维？", 16, UIThemeBuilder.COL_CINNABAR_RED)
		mconf_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mconf_hb.add_child(mconf_l)
		var mconf_ok: Button = _make_bronze_action_button("确认洗髓", Vector2(108.0, 36.0))
		UIThemeBuilder.apply_jade_primary_button(mconf_ok, 12.0, 6.0)
		mconf_ok.pressed.connect(func() -> void:
			_pending_marrow_reset_confirm = false
			if not NotifyHub.combat_active and CampaignState.reset_potential_points(selected_char_id):
				rebuild_current_tab()
		)
		mconf_hb.add_child(mconf_ok)
		var mconf_no: Button = _make_bronze_action_button("取消", Vector2(74.0, 36.0))
		mconf_no.pressed.connect(func() -> void:
			_pending_marrow_reset_confirm = false
			rebuild_current_tab()
		)
		mconf_hb.add_child(mconf_no)
	else:
		var reset_btn: Button = _make_bronze_action_button(
			"服用【洗髓灵露】无损重置五维（存量：%d）" % dew_cnt,
			Vector2(460.0, 38.0)
		)
		reset_btn.disabled = dew_cnt <= 0 or total_alloc <= 0 or NotifyHub.combat_active
		reset_btn.pressed.connect(func() -> void:
			if not NotifyHub.combat_active:
				_pending_marrow_reset_confirm = true
				rebuild_current_tab()
		)
		pot_inner.add_child(reset_btn)

	var gutter_2: Control = Control.new()
	gutter_2.custom_minimum_size = Vector2(28.0, 10.0)
	cols.add_child(gutter_2)

	# 右页：双栏细线分格递减账本 + 并排双色装备与蓝字特技对比卡
	var right_col: VBoxContainer = VBoxContainer.new()
	right_col.custom_minimum_size = Vector2(512.0, 820.0)
	right_col.add_theme_constant_override("separation", 8)
	cols.add_child(right_col)

	var ledger_margin: MarginContainer = MarginContainer.new()
	ledger_margin.custom_minimum_size = Vector2(512.0, 366.0)
	ledger_margin.add_theme_constant_override("margin_left", 16)
	ledger_margin.add_theme_constant_override("margin_right", 16)
	ledger_margin.add_theme_constant_override("margin_top", 10)
	right_col.add_child(ledger_margin)

	var ledger_vb: VBoxContainer = VBoxContainer.new()
	ledger_vb.add_theme_constant_override("separation", 6)
	ledger_margin.add_child(ledger_vb)

	var ldg_hdr: Label = _dark_label("◆ 最终生效面板（45/35/20 递减实算）", 18, Color("#4A331C"))
	ldg_hdr.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	ledger_vb.add_child(ldg_hdr)

	var ledger_pairs: Array[Array] = [
		[
			"气血  %d / %d" % [int(m.get("hp", 120)), int(sheet.get("max_hp", 120))],
			"暴击率  %.1f%%" % (float(sheet.get("crit_pct", 0.05)) * 100.0),
		],
		[
			"真元  %d / %d" % [int(m.get("mp", 60)), int(sheet.get("max_mp", 60))],
			"急速  %.1f%% (%.2fs)" % [float(sheet.get("haste_pct", 0.0)) * 100.0, float(sheet.get("gcd_sec", 1.50))],
		],
		[
			"兵刃强度  %.1f" % float(sheet.get("phys_power", 14.0)),
			"破罡精通  %.1f%%" % (float(sheet.get("mastery_pct", 0.0)) * 100.0),
		],
		[
			"仙术强度  %.1f" % float(sheet.get("spell_power", 14.0)),
			"综合减伤  %.1f%%" % (float(sheet.get("mitigation_pct", 0.15)) * 100.0),
		],
		[
			"治疗强度  %.1f" % float(sheet.get("heal_power", 12.0)),
			"御守减伤  %.1f%%" % (float(sheet.get("vers_pct", 0.0)) * 100.0),
		],
		[
			"护甲抗性  %.0f" % float(sheet.get("defense", 18.0)),
			"移速/杀意  %.0f / ×%.2f" % [float(sheet.get("move_speed_px", 215.0)), float(sheet.get("threat_mult", 1.0))],
		],
	]
	for pair_row: Array in ledger_pairs:
		var rhb: HBoxContainer = HBoxContainer.new()
		rhb.add_theme_constant_override("separation", 14)
		ledger_vb.add_child(rhb)

		var l_cell: Label = Label.new()
		l_cell.custom_minimum_size = Vector2(226.0, 28.0)
		l_cell.text = str(pair_row[0])
		l_cell.add_theme_font_size_override("font_size", 17)
		l_cell.add_theme_color_override("font_color", UIThemeBuilder.COL_INK_DARK)
		rhb.add_child(l_cell)

		var r_cell: Label = Label.new()
		r_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r_cell.text = str(pair_row[1])
		r_cell.add_theme_font_size_override("font_size", 17)
		r_cell.add_theme_color_override("font_color", UIThemeBuilder.COL_INK_DARK)
		rhb.add_child(r_cell)

		var rule: ColorRect = ColorRect.new()
		rule.custom_minimum_size = Vector2(468.0, 1.0)
		rule.color = Color(0.50, 0.40, 0.28, 0.38)
		ledger_vb.add_child(rule)

	var set_counts: Dictionary = sheet.get("set_counts", {}) as Dictionary
	if not set_counts.is_empty():
		var set_parts: PackedStringArray = PackedStringArray()
		var set_tips: PackedStringArray = PackedStringArray()
		for sid_var: Variant in set_counts.keys():
			var sid: String = str(sid_var)
			var cnt: int = int(set_counts[sid])
			var sdef: Dictionary = DataDB.equip_sets.get(sid, {}) as Dictionary
			set_parts.append("【%s】(%d/3)" % [DataDB.loc(str(sdef.get("name_key", sid))), cnt])
			set_tips.append("【%s】(%d/3)：\n· %s\n· %s" % [
				DataDB.loc(str(sdef.get("name_key", sid))),
				cnt,
				DataDB.loc(str(sdef.get("desc_2pc_key", ""))),
				DataDB.loc(str(sdef.get("desc_3pc_key", ""))),
			])
		var set_lbl: Label = _dark_label("套装共鸣：" + "  ".join(set_parts) + "（悬停查阅词条）", 16, Color("#214B3F"))
		set_lbl.tooltip_text = "\n".join(set_tips)
		ledger_vb.add_child(set_lbl)

	var cmp_margin: MarginContainer = MarginContainer.new()
	cmp_margin.custom_minimum_size = Vector2(512.0, 434.0)
	cmp_margin.add_theme_constant_override("margin_left", 14)
	cmp_margin.add_theme_constant_override("margin_right", 14)
	cmp_margin.add_theme_constant_override("margin_top", 10)
	cmp_margin.add_theme_constant_override("margin_bottom", 8)
	right_col.add_child(cmp_margin)

	cmp_margin.add_child(_build_side_by_side_comparison_card(selected_char_id, eq_map, cand_info))


func _build_embossed_equip_slot(slot_key: String, eq_id: String, is_selected: bool) -> PanelContainer:
	var edef: Dictionary = DataDB.get_equipment(eq_id)
	var has_stunt: bool = (eq_id != "" and str(edef.get("blue_stunt_id", "")) != "")

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(144.0, 156.0)
	var sbt: StyleBox = _make_tex_stylebox(
		TEX_SLOT_SELECTED if is_selected else TEX_SLOT_EMBOSSED,
		16, 16, 16, 42, 10.0, 14.0, 10.0, 8.0,
		Color("#ACA089"), UIThemeBuilder.COL_BRONZE_GOLD if is_selected else UIThemeBuilder.COL_BRONZE_DIM
	)
	card.add_theme_stylebox_override("panel", sbt)

	var eq_name: String = DataDB.loc(str(edef.get("name_key", ""))) if eq_id != "" else "未佩器物"
	var slot_title: String = tr("CASKET_SLOT_" + slot_key.to_upper())
	card.tooltip_text = "【%s】%s" % [slot_title, eq_name]
	card.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_selected_equip_slot = slot_key
			_slot_manually_selected = true
			if selected_item_id != "":
				var sel_eq: Dictionary = DataDB.get_equipment(selected_item_id)
				if str(sel_eq.get("slot", "")) != slot_key:
					selected_item_id = ""
			rebuild_current_tab()
	)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_PASS
	vb.alignment = BoxContainer.ALIGNMENT_BEGIN
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)

	var icon_wrap: CenterContainer = CenterContainer.new()
	icon_wrap.custom_minimum_size = Vector2(120.0, 96.0)
	icon_wrap.mouse_filter = Control.MOUSE_FILTER_PASS
	vb.add_child(icon_wrap)

	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(74.0, 74.0)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.mouse_filter = Control.MOUSE_FILTER_PASS
	if eq_id != "":
		icon_rect.texture = _get_cached_tex(str(edef.get("icon", "")))
		icon_rect.modulate = Color.WHITE
	if icon_rect.texture == null:
		icon_rect.texture = _get_cached_tex("res://assets/ui/icons/slot_silhouette_%s.png" % slot_key)
		icon_rect.modulate = Color(1.0, 1.0, 1.0, 0.86)
	icon_wrap.add_child(icon_rect)

	var slot_lbl: Label = Label.new()
	slot_lbl.custom_minimum_size = Vector2(0.0, 26.0)
	slot_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slot_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	slot_lbl.text = slot_title
	slot_lbl.add_theme_font_size_override("font_size", 16)
	slot_lbl.add_theme_color_override("font_color", UIThemeBuilder.COL_BLUE_STUNT if has_stunt else Color("#EFE6D5"))
	vb.add_child(slot_lbl)

	return card


func _resolve_comparison_candidate(eq_map: Dictionary) -> Dictionary:
	if _slot_manually_selected:
		if selected_item_id != "" and DataDB.equipment.has(selected_item_id) and CampaignState.get_item_count(selected_item_id) > 0:
			var mdef: Dictionary = DataDB.get_equipment(selected_item_id)
			if str(mdef.get("slot", "")) == _selected_equip_slot:
				return {"cand_id": selected_item_id, "slot": _selected_equip_slot}
		var slot_cand: String = ""
		for entry_m: Dictionary in CampaignState.inventory:
			var iid_m: String = str(entry_m.get("id", ""))
			if int(entry_m.get("count", 0)) > 0 and DataDB.equipment.has(iid_m):
				var ed_m: Dictionary = DataDB.get_equipment(iid_m)
				if str(ed_m.get("slot", "")) == _selected_equip_slot:
					if str(ed_m.get("blue_stunt_id", "")) != "":
						return {"cand_id": iid_m, "slot": _selected_equip_slot}
					if slot_cand == "":
						slot_cand = iid_m
		return {"cand_id": slot_cand, "slot": _selected_equip_slot}

	if selected_item_id != "" and DataDB.equipment.has(selected_item_id) and CampaignState.get_item_count(selected_item_id) > 0:
		var sdef: Dictionary = DataDB.get_equipment(selected_item_id)
		return {"cand_id": selected_item_id, "slot": str(sdef.get("slot", _selected_equip_slot))}
	for entry: Dictionary in CampaignState.inventory:
		var iid: String = str(entry.get("id", ""))
		if int(entry.get("count", 0)) > 0 and DataDB.equipment.has(iid):
			var ed: Dictionary = DataDB.get_equipment(iid)
			if str(ed.get("slot", "")) == _selected_equip_slot:
				return {"cand_id": iid, "slot": _selected_equip_slot}
	var fallback_cand: String = ""
	var fallback_slot: String = _selected_equip_slot
	for entry2: Dictionary in CampaignState.inventory:
		var iid2: String = str(entry2.get("id", ""))
		if int(entry2.get("count", 0)) > 0 and DataDB.equipment.has(iid2):
			var ed2: Dictionary = DataDB.get_equipment(iid2)
			if str(ed2.get("blue_stunt_id", "")) != "":
				return {"cand_id": iid2, "slot": str(ed2.get("slot", "pendant"))}
			if fallback_cand == "":
				fallback_cand = iid2
				fallback_slot = str(ed2.get("slot", _selected_equip_slot))
	if fallback_cand != "":
		return {"cand_id": fallback_cand, "slot": fallback_slot}
	var inspect_slot: String = _selected_equip_slot
	if str(eq_map.get(inspect_slot, "")) == "":
		inspect_slot = "weapon"
	return {"cand_id": "", "slot": inspect_slot}


func _build_side_by_side_comparison_card(char_id: String, eq_map: Dictionary, cand_info: Dictionary) -> HBoxContainer:
	var cmp_slot: String = str(cand_info.get("slot", "pendant"))
	var cand_id: String = str(cand_info.get("cand_id", ""))
	var eq_id: String = str(eq_map.get(cmp_slot, ""))
	var eq_def: Dictionary = DataDB.get_equipment(eq_id)
	var cand_def: Dictionary = DataDB.get_equipment(cand_id)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hb.add_theme_constant_override("separation", 10)

	var left_sub: PanelContainer = PanelContainer.new()
	left_sub.custom_minimum_size = Vector2(236.0, 408.0)
	left_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb_l: StyleBoxFlat = StyleBoxFlat.new()
	sb_l.bg_color = Color("#C5B69B")
	sb_l.border_color = Color("#856E4E")
	sb_l.set_border_width_all(1)
	sb_l.set_corner_radius_all(3)
	sb_l.content_margin_left = 12.0
	sb_l.content_margin_right = 12.0
	sb_l.content_margin_top = 10.0
	sb_l.content_margin_bottom = 10.0
	left_sub.add_theme_stylebox_override("panel", sb_l)
	hb.add_child(left_sub)

	var lvb: VBoxContainer = VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 6)
	left_sub.add_child(lvb)

	lvb.add_child(_dark_label("%s · %s" % [tr("CASKET_COMPARE_EQUIPPED"), tr("CASKET_SLOT_" + cmp_slot.to_upper())], 16, Color("#584530")))
	var eq_title: String = DataDB.loc(str(eq_def.get("name_key", ""))) if eq_id != "" else "尚无佩器"
	var eq_title_lbl: Label = _dark_label(eq_title, 19, UIThemeBuilder.COL_INK_DARK)
	eq_title_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	lvb.add_child(eq_title_lbl)

	var l_div: ColorRect = ColorRect.new()
	l_div.custom_minimum_size = Vector2(180.0, 1.0)
	l_div.color = Color(0.32, 0.25, 0.18, 0.55)
	lvb.add_child(l_div)

	var eq_stats: Dictionary = eq_def.get("stats", {}) as Dictionary
	var stat_labels: Dictionary = _equip_stat_labels()
	if eq_id != "":
		for k_var: Variant in stat_labels.keys():
			var k: String = str(k_var)
			var v: float = float(eq_stats.get(k, 0.0))
			if absf(v) > 0.001:
				var fmt_v: String = ("%.2fs" % v) if k == "attack_interval" else ("%s%.0f" % ["+" if v >= 0.0 else "", v])
				lvb.add_child(_dark_label("%s: %s" % [str(stat_labels[k]), fmt_v], 16, UIThemeBuilder.COL_INK_DARK))
		var eq_set_id: String = str(eq_def.get("set_id", ""))
		if eq_set_id != "" and DataDB.equip_sets.has(eq_set_id):
			var sdef_eq: Dictionary = DataDB.equip_sets[eq_set_id] as Dictionary
			lvb.add_child(_dark_label("套装：%s" % DataDB.loc(str(sdef_eq.get("name_key", eq_set_id))), 16, Color("#245242")))
		var eq_stunt: String = str(eq_def.get("blue_stunt_id", ""))
		if eq_stunt != "":
			var st_d: Dictionary = DataDB.get_skill(eq_stunt)
			var st_badge: PanelContainer = PanelContainer.new()
			var sb_st: StyleBoxFlat = StyleBoxFlat.new()
			sb_st.bg_color = Color("#2C393F")
			sb_st.border_color = Color("#638594")
			sb_st.set_border_width_all(1)
			sb_st.set_corner_radius_all(3)
			sb_st.content_margin_left = 8.0
			sb_st.content_margin_right = 8.0
			sb_st.content_margin_top = 6.0
			sb_st.content_margin_bottom = 6.0
			st_badge.add_theme_stylebox_override("panel", sb_st)
			lvb.add_child(st_badge)
			var st_l: Label = Label.new()
			st_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			st_l.text = "【%s】\n%s" % [
				DataDB.loc(str(st_d.get("name_key", eq_stunt))),
				DataDB.loc(str(st_d.get("desc_key", ""))),
			]
			st_l.add_theme_font_size_override("font_size", 16)
			st_l.add_theme_color_override("font_color", UIThemeBuilder.COL_BLUE_STUNT)
			st_badge.add_child(st_l)
		else:
			var eq_desc_short: Label = _dark_label(DataDB.loc(str(eq_def.get("desc_key", ""))), 16, Color("#3F352B"))
			eq_desc_short.max_lines_visible = 3
			eq_desc_short.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			lvb.add_child(eq_desc_short)
		if cmp_slot != "treasure":
			var unwear_b: Button = _make_bronze_action_button("卸下此器物", Vector2(180.0, 34.0))
			unwear_b.disabled = NotifyHub.combat_active
			unwear_b.pressed.connect(func() -> void:
				if not NotifyHub.combat_active and CampaignState.unequip_item_on_member(char_id, cmp_slot):
					if audio_director != null:
						audio_director.play_sfx("sfx_ui_jade_click", AudioDirector.TIER_B, true)
					_pending_equip_flourish = true
					rebuild_current_tab()
			)
			lvb.add_child(unwear_b)
	else:
		lvb.add_child(_dark_label("此部位尚未佩戴法器，可在【行囊·剑匣 (B)】或右侧备选中穿戴。", 16, Color("#4D4032")))

	var right_sub: PanelContainer = PanelContainer.new()
	right_sub.custom_minimum_size = Vector2(236.0, 408.0)
	right_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb_r: StyleBoxFlat = StyleBoxFlat.new()
	sb_r.bg_color = Color("#354147")
	sb_r.border_color = Color("#6C8A96")
	sb_r.set_border_width_all(1)
	sb_r.set_corner_radius_all(3)
	sb_r.content_margin_left = 12.0
	sb_r.content_margin_right = 12.0
	sb_r.content_margin_top = 10.0
	sb_r.content_margin_bottom = 10.0
	right_sub.add_theme_stylebox_override("panel", sb_r)
	hb.add_child(right_sub)

	var rvb: VBoxContainer = VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 5)
	right_sub.add_child(rvb)

	rvb.add_child(_dark_label(tr("CASKET_COMPARE_CANDIDATE"), 16, Color("#B9C9CF")))

	if cand_id != "" and not cand_def.is_empty():
		var cand_stunt: String = str(cand_def.get("blue_stunt_id", ""))
		var c_title: Label = Label.new()
		c_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		c_title.text = DataDB.loc(str(cand_def.get("name_key", cand_id)))
		c_title.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
		c_title.add_theme_font_size_override("font_size", 19)
		c_title.add_theme_color_override("font_color", UIThemeBuilder.COL_BLUE_STUNT if cand_stunt != "" else Color("#EAE4D7"))
		rvb.add_child(c_title)

		var r_div: ColorRect = ColorRect.new()
		r_div.custom_minimum_size = Vector2(180.0, 1.0)
		r_div.color = Color(0.56, 0.78, 0.86, 0.45)
		rvb.add_child(r_div)

		var n_stats: Dictionary = cand_def.get("stats", {}) as Dictionary
		var short_labels: Dictionary = {
			"hp": "气血", "mp": "真元", "phys_power": "兵刃", "spell_power": "仙术",
			"heal_power": "治疗", "defense": "护甲", "crit_rating": "暴击",
			"haste_rating": "急速", "mastery_rating": "破罡", "vers_rating": "御守",
			"move_speed_px": "移速", "attack_interval": "攻间", "attack_range_px": "攻距",
		}
		var delta_entries: Array[Dictionary] = []
		for k2_var: Variant in stat_labels.keys():
			var k2: String = str(k2_var)
			var nv: float = float(n_stats.get(k2, 0.0))
			var cv: float = float(eq_stats.get(k2, 0.0))
			if absf(nv) > 0.001 or absf(cv) > 0.001:
				var diff: float = nv - cv
				var is_good: bool = (diff < -0.001) if k2 == "attack_interval" else (diff > 0.001)
				var is_bad: bool = (diff > 0.001) if k2 == "attack_interval" else (diff < -0.001)
				var d_str: String = ("%s%.2f" % ["+" if diff >= 0.0 else "", diff]) if k2 == "attack_interval" else ("%s%.0f" % ["+" if diff >= 0.0 else "", diff])
				var line_col: Color = Color("#8AD6B0") if is_good else (Color("#E28B7A") if is_bad else Color("#E4DFD3"))
				delta_entries.append({
					"full_lbl": str(stat_labels[k2]),
					"short_lbl": str(short_labels.get(k2, stat_labels[k2])),
					"nv": nv,
					"is_float": k2 == "attack_interval",
					"d_str": d_str,
					"col": line_col,
				})
		if delta_entries.size() > 4:
			var d_grid: GridContainer = GridContainer.new()
			d_grid.columns = 2
			d_grid.add_theme_constant_override("h_separation", 8)
			d_grid.add_theme_constant_override("v_separation", 3)
			rvb.add_child(d_grid)
			for de: Dictionary in delta_entries:
				var sl_g: Label = Label.new()
				var nv_s: String = ("%.2f" % float(de["nv"])) if bool(de["is_float"]) else ("+%.0f" % float(de["nv"]))
				sl_g.text = "%s%s(%s)" % [str(de["short_lbl"]), nv_s, str(de["d_str"])]
				sl_g.add_theme_font_size_override("font_size", 16)
				sl_g.add_theme_color_override("font_color", de["col"] as Color)
				d_grid.add_child(sl_g)
		else:
			for de2: Dictionary in delta_entries:
				var sl: Label = Label.new()
				var nv_s2: String = ("%.2fs" % float(de2["nv"])) if bool(de2["is_float"]) else ("+%.0f" % float(de2["nv"]))
				sl.text = "%s: %s (%s)" % [str(de2["full_lbl"]), nv_s2, str(de2["d_str"])]
				sl.add_theme_font_size_override("font_size", 16)
				sl.add_theme_color_override("font_color", de2["col"] as Color)
				rvb.add_child(sl)

		if cand_stunt != "":
			var cst_def: Dictionary = DataDB.get_skill(cand_stunt)
			var cst_lbl: Label = Label.new()
			cst_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cst_lbl.text = "【%s】%s" % [
				DataDB.loc(str(cst_def.get("name_key", cand_stunt))),
				DataDB.loc(str(cst_def.get("desc_key", ""))),
			]
			cst_lbl.add_theme_font_size_override("font_size", 16)
			cst_lbl.add_theme_color_override("font_color", UIThemeBuilder.COL_BLUE_STUNT)
			rvb.add_child(cst_lbl)

		var cand_allowed: Array = cand_def.get("allowed_characters", []) as Array
		var can_char_wear: bool = cand_allowed.is_empty() or cand_allowed.has(char_id)
		var wear_b: Button = Button.new()
		wear_b.text = "穿戴此器物" if can_char_wear else "当前同道不可佩带"
		wear_b.focus_mode = Control.FOCUS_NONE
		wear_b.disabled = NotifyHub.combat_active or (not can_char_wear)
		wear_b.pressed.connect(func() -> void:
			if not NotifyHub.combat_active and CampaignState.equip_item_on_member(char_id, cand_id):
				if audio_director != null:
					audio_director.play_sfx("sfx_ui_seal_stamp", AudioDirector.TIER_B, true)
				_pending_equip_flourish = true
				rebuild_current_tab()
		)
		rvb.add_child(wear_b)
	else:
		var empty_cmp: Label = _dark_label("行囊暂无可替换的同部位法器。\n获宝后在此并排呈列属性增减与【古宝蓝字特技】。", 16, Color("#CFD9DD"))
		rvb.add_child(empty_cmp)

	return hb


## ==================== Tab 2：【道途 · 奇门】（6槽玄玉技能带 + 图形化【四象奇门八卦阵盘】点选互换） ====================
func _build_tab_specialization() -> void:
	var pages: Dictionary = _make_two_page_spread(false)
	var lv: VBoxContainer = pages["left"] as VBoxContainer
	var rv: VBoxContainer = pages["right"] as VBoxContainer

	# 左页：同道切换 + 双分支道途专精卡（玄玉技能图标带 + 阶梯心法牌，告别纯文字墙）
	var char_row: HBoxContainer = HBoxContainer.new()
	char_row.add_theme_constant_override("separation", 8)
	lv.add_child(char_row)
	for cid: String in CampaignState.recruited_order:
		var cd: Dictionary = DataDB.get_character(cid)
		var cb: Button = _make_xuan_slip_button(
			("★ " if cid == selected_char_id else "") + DataDB.loc(str(cd.get("name_key", cid))),
			cid == selected_char_id
		)
		cb.pressed.connect(func() -> void:
			selected_char_id = cid
			rebuild_current_tab()
		)
		char_row.add_child(cb)

	var m: Dictionary = CampaignState.party_members.get(selected_char_id, {}) as Dictionary
	var cdef: Dictionary = DataDB.get_character(selected_char_id)
	var specs: Dictionary = cdef.get("specializations", {}) as Dictionary
	var active_sp: String = str(m.get("active_spec", "spec_a"))
	var unlocked_nodes: Array = m.get("unlocked_talents", []) as Array

	var spec_hb: HBoxContainer = HBoxContainer.new()
	spec_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spec_hb.add_theme_constant_override("separation", 14)
	lv.add_child(spec_hb)

	for skey: String in ["spec_a", "spec_b"]:
		var sp_def: Dictionary = specs.get(skey, {}) as Dictionary
		var is_cur: bool = (active_sp == skey)
		var scard: PanelContainer = PanelContainer.new()
		scard.custom_minimum_size = Vector2(382.0, 720.0)
		scard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb_scard: StyleBoxFlat = UIThemeBuilder.make_ebony_box(
			Color(0.14, 0.12, 0.11, 0.96),
			UIThemeBuilder.COL_BRONZE_GOLD if is_cur else UIThemeBuilder.COL_BRONZE_DIM,
			3 if is_cur else 1, 6
		)
		sb_scard.content_margin_left = 14.0
		sb_scard.content_margin_right = 14.0
		sb_scard.content_margin_top = 12.0
		sb_scard.content_margin_bottom = 12.0
		scard.add_theme_stylebox_override("panel", sb_scard)
		spec_hb.add_child(scard)

		var sv: VBoxContainer = VBoxContainer.new()
		sv.add_theme_constant_override("separation", 10)
		scard.add_child(sv)

		var stitle: Label = Label.new()
		stitle.text = "%s【%s】" % ["★ 主修 · " if is_cur else "◇ 备选 · ", DataDB.loc(str(sp_def.get("name_key", skey)))]
		stitle.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
		stitle.add_theme_font_size_override("font_size", 20)
		stitle.add_theme_color_override("font_color", UIThemeBuilder.COL_GILT_BRIGHT if is_cur else UIThemeBuilder.COL_XUAN_WARM)
		sv.add_child(stitle)

		var sdesc: Label = Label.new()
		sdesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sdesc.text = DataDB.loc(str(sp_def.get("desc_key", "")))
		sdesc.add_theme_font_size_override("font_size", 16)
		sdesc.add_theme_color_override("font_color", UIThemeBuilder.COL_XUAN_PAPER)
		sv.add_child(sdesc)

		var sw_btn: Button = Button.new()
		sw_btn.custom_minimum_size = Vector2(0.0, 40.0)
		sw_btn.text = "✓ 当前运功流派" if is_cur else "脱战切换至此道途"
		sw_btn.focus_mode = Control.FOCUS_NONE
		sw_btn.disabled = is_cur or NotifyHub.combat_active
		if is_cur:
			UIThemeBuilder.apply_active_seal_disabled_style(sw_btn)
		sw_btn.pressed.connect(func() -> void:
			if not NotifyHub.combat_active and CampaignState.switch_specialization(selected_char_id, skey):
				rebuild_current_tab()
		)
		sv.add_child(sw_btn)

		# 6 槽玄玉技能图标带（悬停阅览招式详情，淘汰 6 行纯文字堆砌）
		sv.add_child(_dark_label("◆ 流派专属剑诀（悬停检视）：", 16, Color("#9EE0C4")))
		var bar_preview: Dictionary = sp_def.get("skill_bar", {}) as Dictionary
		var icon_strip: HBoxContainer = HBoxContainer.new()
		icon_strip.alignment = BoxContainer.ALIGNMENT_CENTER
		icon_strip.add_theme_constant_override("separation", 6)
		sv.add_child(icon_strip)
		for k_slot: String in ["1", "2", "3", "4", "Q", "E"]:
			var skid: String = str(bar_preview.get(k_slot, ""))
			if skid == "":
				continue
			var sk_d: Dictionary = DataDB.get_skill(skid)
			var sk_cell: VBoxContainer = VBoxContainer.new()
			sk_cell.alignment = BoxContainer.ALIGNMENT_CENTER
			sk_cell.add_theme_constant_override("separation", 2)
			sk_cell.tooltip_text = "[%s]【%s】\n%s" % [
				k_slot,
				DataDB.loc(str(sk_d.get("name_key", skid))),
				DataDB.loc(str(sk_d.get("desc_key", ""))),
			]
			icon_strip.add_child(sk_cell)

			var ico_p: PanelContainer = _make_casket_icon_box(str(sk_d.get("icon", "")), 48.0, is_cur)
			ico_p.mouse_filter = Control.MOUSE_FILTER_PASS
			sk_cell.add_child(ico_p)

			var kl: Label = Label.new()
			kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			kl.text = k_slot
			kl.add_theme_font_size_override("font_size", 16)
			kl.add_theme_color_override("font_color", UIThemeBuilder.COL_BRONZE_GOLD if is_cur else Color("#B8B0A2"))
			sk_cell.add_child(kl)

		sv.add_child(_dark_label("◆ 道途三阶心法印：", 16, UIThemeBuilder.COL_BRONZE_GOLD))
		for raw_nd: Variant in (sp_def.get("nodes", []) as Array):
			if raw_nd is Dictionary:
				var nd: Dictionary = raw_nd as Dictionary
				var nid: String = str(nd.get("id", ""))
				var lit: bool = is_cur and unlocked_nodes.has(nid)
				var nd_box: PanelContainer = PanelContainer.new()
				var nd_sb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(
					Color(0.11, 0.18, 0.15, 0.96) if lit else Color(0.17, 0.15, 0.14, 0.90),
					Color("#68D8B2") if lit else UIThemeBuilder.COL_BRONZE_DIM,
					1, 4
				)
				nd_sb.content_margin_left = 10.0
				nd_sb.content_margin_right = 10.0
				nd_sb.content_margin_top = 6.0
				nd_sb.content_margin_bottom = 6.0
				nd_box.add_theme_stylebox_override("panel", nd_sb)
				sv.add_child(nd_box)

				var nlbl: Label = Label.new()
				nlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				nlbl.text = "%s 第%d境·【%s】\n%s" % [
					"●" if lit else "○",
					int(nd.get("tier", 1)),
					DataDB.loc(str(nd.get("name_key", ""))),
					DataDB.loc(str(nd.get("desc_key", ""))),
				]
				nlbl.add_theme_font_size_override("font_size", 16)
				nlbl.add_theme_color_override("font_color", Color("#EAE4D6") if lit else Color("#A59D92"))
				nd_box.add_child(nlbl)

	# 右页：顶部 3 阵图签牌 + 中央图形化【四象奇门八卦阵盘】点选互换站位！
	var right_hdr: Label = _dark_label("◆ 奇门常驻阵图（脱战点选切阵 · 全场自由走位生效）：", 19, Color("#4A2818"))
	right_hdr.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	rv.add_child(right_hdr)

	var form_tabs_hb: HBoxContainer = HBoxContainer.new()
	form_tabs_hb.add_theme_constant_override("separation", 10)
	rv.add_child(form_tabs_hb)

	for fid: String in ["scatter", "tianfu", "dizai"]:
		var fdef: Dictionary = DataDB.get_formation(fid)
		var is_unlocked: bool = CampaignState.unlocked_formations.has(fid)
		var is_active: bool = (CampaignState.active_formation_id == fid)
		var fbtn: Button = _make_xuan_slip_button(
			"%s%s%s" % ["★ " if is_active else "", DataDB.loc(str(fdef.get("name_key", fid))), "" if is_unlocked else " (破庙领悟)"],
			is_active
		)
		fbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fbtn.custom_minimum_size = Vector2(0.0, 42.0)
		fbtn.disabled = (not is_unlocked) or NotifyHub.combat_active
		fbtn.pressed.connect(func() -> void:
			if not NotifyHub.combat_active and is_unlocked:
				CampaignState.set_active_formation(fid)
				rebuild_current_tab()
		)
		form_tabs_hb.add_child(fbtn)

	var cur_fdef: Dictionary = DataDB.get_formation(CampaignState.active_formation_id)
	var f_aura_box: PanelContainer = PanelContainer.new()
	var fasb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.14, 0.12, 0.11, 0.95), UIThemeBuilder.COL_BRONZE_GOLD, 1, 5)
	fasb.content_margin_left = 14.0
	fasb.content_margin_right = 14.0
	fasb.content_margin_top = 8.0
	fasb.content_margin_bottom = 8.0
	f_aura_box.add_theme_stylebox_override("panel", fasb)
	rv.add_child(f_aura_box)
	var f_aura_lbl: Label = _dark_label(
		"【%s】阵理：%s" % [DataDB.loc(str(cur_fdef.get("name_key", ""))), DataDB.loc(str(cur_fdef.get("desc_key", "")))],
		16, UIThemeBuilder.COL_XUAN_WARM
	)
	f_aura_box.add_child(f_aura_lbl)

	# 图形化【四象奇门八卦阵盘】（点击任意两处方位牌即可互换主坦/阵眼/灵枢站位！）
	var swap_hint_txt: String = (
		"❖ 已选定【%d号阵位】，请再点击另一处八卦方位牌立即互换站位！" % _pending_formation_swap_slot
		if _pending_formation_swap_slot > 0
		else "◆ 四象奇门八卦阵盘（先后点击任意两处方位牌，即可自由调配主坦与阵眼）："
	)
	rv.add_child(_dark_label(swap_hint_txt, 17, Color("#1F5240") if _pending_formation_swap_slot > 0 else Color("#4A2818")))

	var compass_stage: _BaguaCompassCanvas = _BaguaCompassCanvas.new()
	compass_stage.custom_minimum_size = Vector2(736.0, 386.0)
	compass_stage.size = Vector2(736.0, 386.0)
	compass_stage.disc_tex = _get_cached_tex(TEX_BAGUA_DISC)
	compass_stage.active_swap_idx = _pending_formation_swap_slot - 1
	rv.add_child(compass_stage)

	# 四个方位节点排布（左：1号青龙阵眼 | 上：2号玄武镇岳 | 下：3号朱雀灵枢 | 右：4号白虎破锐）
	var slot_rects: Array[Rect2] = [
		Rect2(10.0, 140.0, 224.0, 104.0),
		Rect2(256.0, 4.0, 224.0, 100.0),
		Rect2(256.0, 280.0, 224.0, 100.0),
		Rect2(502.0, 140.0, 224.0, 104.0),
	]
	for sr: Rect2 in slot_rects:
		compass_stage.node_centers.append(sr.get_center())

	var avatar_map: Dictionary = {
		"gu_changqing": "res://assets/ui/icons/avatar_gu_changqing.png",
		"shen_qinghe": "res://assets/ui/icons/avatar_shen_qinghe.png",
		"pei_zhao": "res://assets/ui/icons/avatar_pei_zhao.png",
	}

	for s_i: int in range(4):
		var slot_n: int = s_i + 1
		var occ_id: String = CampaignState.formation_slots[s_i]
		var smod: Dictionary = FormationRules.get_slot_modifiers(cur_fdef, slot_n)
		var is_sel_swap: bool = (_pending_formation_swap_slot == slot_n)
		var sr_cur: Rect2 = slot_rects[s_i]

		var node_card: PanelContainer = PanelContainer.new()
		node_card.position = sr_cur.position
		node_card.size = sr_cur.size
		node_card.custom_minimum_size = sr_cur.size
		var nsb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(
			Color(0.11, 0.21, 0.18, 0.98) if is_sel_swap else Color(0.14, 0.12, 0.11, 0.96),
			UIThemeBuilder.COL_GILT_BRIGHT if is_sel_swap else (UIThemeBuilder.COL_BRONZE_GOLD if occ_id != "" else UIThemeBuilder.COL_BRONZE_DIM),
			3 if is_sel_swap else 2, 6
		)
		nsb.content_margin_left = 10.0
		nsb.content_margin_right = 10.0
		nsb.content_margin_top = 8.0
		nsb.content_margin_bottom = 8.0
		node_card.add_theme_stylebox_override("panel", nsb)
		node_card.gui_input.connect(func(ev: InputEvent) -> void:
			if NotifyHub.combat_active:
				return
			if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				if _pending_formation_swap_slot == 0:
					_pending_formation_swap_slot = slot_n
				elif _pending_formation_swap_slot == slot_n:
					_pending_formation_swap_slot = 0
				else:
					CampaignState.swap_formation_slots(_pending_formation_swap_slot, slot_n)
					_pending_formation_swap_slot = 0
				if audio_director != null:
					audio_director.play_sfx("sfx_ui_jade_click", AudioDirector.TIER_B, true)
				rebuild_current_tab()
		)
		compass_stage.add_child(node_card)

		var nhb: HBoxContainer = HBoxContainer.new()
		nhb.mouse_filter = Control.MOUSE_FILTER_PASS
		nhb.add_theme_constant_override("separation", 8)
		node_card.add_child(nhb)

		var av_path: String = str(avatar_map.get(occ_id, "res://assets/ui/icons/hud_formation_bagua.png"))
		var av_slot: PanelContainer = _make_casket_icon_box(av_path, 52.0, occ_id != "")
		nhb.add_child(av_slot)

		var nvb: VBoxContainer = VBoxContainer.new()
		nvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nvb.alignment = BoxContainer.ALIGNMENT_CENTER
		nvb.add_theme_constant_override("separation", 2)
		nhb.add_child(nvb)

		var rtitle_l: Label = Label.new()
		rtitle_l.text = "%d·%s" % [slot_n, str(smod.get("role_title", ""))]
		rtitle_l.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
		rtitle_l.add_theme_font_size_override("font_size", 16)
		rtitle_l.add_theme_color_override("font_color", UIThemeBuilder.COL_GILT_BRIGHT if is_sel_swap else UIThemeBuilder.COL_BRONZE_GOLD)
		nvb.add_child(rtitle_l)

		var occ_name: String = DataDB.loc(str(DataDB.get_character(occ_id).get("name_key", ""))) if occ_id != "" else "空置阵眼"
		var oname_l: Label = Label.new()
		oname_l.text = occ_name
		oname_l.add_theme_font_size_override("font_size", 17)
		oname_l.add_theme_color_override("font_color", UIThemeBuilder.COL_XUAN_WARM if occ_id != "" else Color("#9C9386"))
		nvb.add_child(oname_l)

		var mod_parts: PackedStringArray = PackedStringArray([
			"伤×%.2f" % float(smod.get("damage_mult", 1.0)),
			"承×%.2f" % float(smod.get("damage_taken_mult", 1.0)),
		])
		var tm_f: float = float(smod.get("threat_mult", 1.0))
		if absf(tm_f - 1.0) > 0.01:
			mod_parts.append("仇×%.2f" % tm_f)
		var hm_f: float = float(smod.get("heal_mult", 1.0))
		if absf(hm_f - 1.0) > 0.01:
			mod_parts.append("疗×%.2f" % hm_f)
		var ms_f: float = float(smod.get("move_speed_mult", 1.0))
		if absf(ms_f - 1.0) > 0.01:
			mod_parts.append("速×%.2f" % ms_f)
		var mod_l: Label = Label.new()
		mod_l.text = " · ".join(mod_parts)
		mod_l.add_theme_font_size_override("font_size", 16)
		mod_l.add_theme_color_override("font_color", Color("#9EE0C4"))
		nvb.add_child(mod_l)

	# 底部快捷邻位互换条（兼顾一键顺手微调）
	var quick_swap_hb: HBoxContainer = HBoxContainer.new()
	quick_swap_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	quick_swap_hb.add_theme_constant_override("separation", 14)
	rv.add_child(quick_swap_hb)
	for sp_i: int in [1, 2, 3]:
		var swap_b: Button = _make_bronze_action_button("↕ 互换 %d / %d 号位" % [sp_i, sp_i + 1], Vector2(180.0, 36.0))
		swap_b.disabled = NotifyHub.combat_active
		swap_b.pressed.connect(func() -> void:
			if not NotifyHub.combat_active:
				CampaignState.swap_formation_slots(sp_i, sp_i + 1)
				_pending_formation_swap_slot = 0
				rebuild_current_tab()
		)
		quick_swap_hb.add_child(swap_b)

	# 同道战策预设（AI 切换）与灵宠脱战姿态切换栏
	var tact_v: VBoxContainer = VBoxContainer.new()
	tact_v.add_theme_constant_override("separation", 6)
	rv.add_child(tact_v)

	if selected_char_id != "gu_changqing" and CampaignState.party_members.has(selected_char_id):
		var m_ai: Dictionary = CampaignState.party_members[selected_char_id] as Dictionary
		var cur_preset: int = int(m_ai.get("ai_preset_index", 0))
		var preset_names: Array[String] = ["稳健护脉(72%疗)", "均衡策应(52%疗)", "专注攻伐(不抢断)"]
		if selected_char_id != "shen_qinghe":
			preset_names = ["锋锐游走", "镇岳主坦(吸仇)", "稳守蓄势"]
		var ai_hb: HBoxContainer = HBoxContainer.new()
		ai_hb.alignment = BoxContainer.ALIGNMENT_CENTER
		ai_hb.add_theme_constant_override("separation", 8)
		tact_v.add_child(ai_hb)
		var ai_lbl: Label = _dark_label("同道战策：", 16, Color("#4A2818"))
		ai_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		ai_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ai_hb.add_child(ai_lbl)
		for pi: int in range(preset_names.size()):
			var p_btn: Button = _make_xuan_slip_button(
				("★ " if cur_preset == pi else "") + preset_names[pi],
				cur_preset == pi
			)
			p_btn.custom_minimum_size = Vector2(0.0, 34.0)
			p_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			p_btn.pressed.connect(func() -> void:
				m_ai["ai_preset_index"] = pi
				CampaignState.party_updated.emit()
				rebuild_current_tab()
			)
			ai_hb.add_child(p_btn)

	if CampaignState.active_pet_id != "":
		var pet_hb: HBoxContainer = HBoxContainer.new()
		pet_hb.alignment = BoxContainer.ALIGNMENT_CENTER
		pet_hb.add_theme_constant_override("separation", 8)
		tact_v.add_child(pet_hb)
		var pet_lbl: Label = _dark_label("灵宠姿态：", 16, Color("#245242"))
		pet_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		pet_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pet_hb.add_child(pet_lbl)
		for pet_pair: Array in [["assist", "协助"], ["follow", "跟随"], ["hold", "坚守"]]:
			var st_k: String = str(pet_pair[0])
			var st_b: Button = _make_xuan_slip_button(
				("★ " if CampaignState.pet_stance == st_k else "") + str(pet_pair[1]),
				CampaignState.pet_stance == st_k
			)
			st_b.custom_minimum_size = Vector2(104.0, 34.0)
			st_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			st_b.pressed.connect(func() -> void:
				CampaignState.pet_stance = st_k
				CampaignState.party_updated.emit()
				rebuild_current_tab()
			)
			pet_hb.add_child(st_b)


## ==================== Tab 3：【行囊 · 剑匣】（4列玄玉图标宝格 + 可视机关暗格【断玉剑匣】装置） ====================
func _build_tab_inventory_and_sword_box() -> void:
	var pages: Dictionary = _make_two_page_spread(false)
	var lv: VBoxContainer = pages["left"] as VBoxContainer
	var rv: VBoxContainer = pages["right"] as VBoxContainer

	# 左页顶部：分类签 + 按品阶整理
	var filter_hb: HBoxContainer = HBoxContainer.new()
	filter_hb.add_theme_constant_override("separation", 8)
	lv.add_child(filter_hb)
	for fpair: Array in [["all", "全部宝物"], ["equip", "兵甲灵佩"], ["pill", "丹药灵符"], ["mat", "灵材奇物"]]:
		var fk: String = str(fpair[0])
		var fb: Button = _make_xuan_slip_button(
			("★ " if selected_inv_filter == fk else "") + str(fpair[1]),
			selected_inv_filter == fk
		)
		fb.pressed.connect(func() -> void:
			selected_inv_filter = fk
			rebuild_current_tab()
		)
		filter_hb.add_child(fb)

	var sort_b: Button = _make_bronze_action_button("按品阶整理", Vector2(154.0, 36.0))
	sort_b.pressed.connect(func() -> void:
		CampaignState.sort_inventory_by_grade()
		rebuild_current_tab()
	)
	filter_hb.add_child(sort_b)

	var split_hb: HBoxContainer = HBoxContainer.new()
	split_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split_hb.add_theme_constant_override("separation", 12)
	lv.add_child(split_hb)

	# 左子栏（372px）：宋锦绫裱博古宝格匣（四周 26x28 内距完整落入 328x672 内凹紫檀底板，零压边框）+ 4×7 内凹青玉格！
	var grid_tray: PanelContainer = PanelContainer.new()
	grid_tray.custom_minimum_size = Vector2(372.0, 720.0)
	grid_tray.add_theme_stylebox_override("panel", UIThemeBuilder.make_brocade_tray_style(26.0, 28.0, 26.0, 28.0))
	split_hb.add_child(grid_tray)

	var tray_vb: VBoxContainer = VBoxContainer.new()
	tray_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tray_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tray_vb.add_theme_constant_override("separation", 6)
	grid_tray.add_child(tray_vb)

	var grid_scroll: ScrollContainer = ScrollContainer.new()
	grid_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tray_vb.add_child(grid_scroll)

	var bag_grid: GridContainer = GridContainer.new()
	bag_grid.columns = 4
	bag_grid.add_theme_constant_override("h_separation", 8)
	bag_grid.add_theme_constant_override("v_separation", 8)
	grid_scroll.add_child(bag_grid)

	var filtered_entries: Array[Dictionary] = []
	var visible_inv_ids: Array[String] = []
	var purifiable_bag_items: Array[Dictionary] = []

	for entry: Dictionary in CampaignState.inventory:
		var iid: String = str(entry.get("id", ""))
		var cnt: int = int(entry.get("count", 0))
		if cnt <= 0:
			continue
		var is_eq: bool = DataDB.equipment.has(iid)
		var idef: Dictionary = DataDB.get_any_item_or_equip(iid)
		if str(idef.get("purify_into_item_id", "")) != "":
			purifiable_bag_items.append({"id": iid, "count": cnt, "idef": idef})
		var cat: String = str(idef.get("category", "equip" if is_eq else "material"))
		if selected_inv_filter == "equip" and not is_eq:
			continue
		if selected_inv_filter == "pill" and not ["instant_pill", "elixir", "talisman", "breakthrough"].has(cat):
			continue
		if selected_inv_filter == "mat" and (is_eq or ["instant_pill", "elixir", "talisman"].has(cat)):
			continue
		filtered_entries.append({"id": iid, "count": cnt, "idef": idef})
		visible_inv_ids.append(iid)

	if visible_inv_ids.is_empty():
		selected_item_id = ""
	elif not visible_inv_ids.has(selected_item_id):
		selected_item_id = visible_inv_ids[0]

	var total_cells: int = maxi(28, int(ceil(float(filtered_entries.size()) / 4.0)) * 4)
	for cell_i: int in range(total_cells):
		var cell_p: PanelContainer = PanelContainer.new()
		cell_p.custom_minimum_size = Vector2(74.0, 74.0)

		if cell_i < filtered_entries.size():
			var fentry: Dictionary = filtered_entries[cell_i]
			var iid: String = str(fentry["id"])
			var cnt: int = int(fentry["count"])
			var idef: Dictionary = fentry["idef"] as Dictionary
			var is_sel_cell: bool = (selected_item_id == iid)
			var can_pur: bool = (str(idef.get("purify_into_item_id", "")) != "")

			cell_p.add_theme_stylebox_override("panel", UIThemeBuilder.make_jade_slot_style(is_sel_cell, 5.0))
			cell_p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			cell_p.tooltip_text = "%s ×%d%s\n（双击或右键可快捷穿戴 / 服用 / 入匣）" % [
				DataDB.loc(str(idef.get("name_key", iid))),
				cnt,
				" · 可置断玉剑匣提纯" if can_pur else ""
			]
			cell_p.mouse_entered.connect(func() -> void:
				cell_p.modulate = Color(1.14, 1.13, 1.08, 1.0)
			)
			cell_p.mouse_exited.connect(func() -> void:
				cell_p.modulate = Color.WHITE
			)
			cell_p.gui_input.connect(func(ev: InputEvent) -> void:
				if ev is InputEventMouseButton:
					var mb: InputEventMouseButton = ev as InputEventMouseButton
					if mb.pressed:
						if mb.button_index == MOUSE_BUTTON_RIGHT or (mb.button_index == MOUSE_BUTTON_LEFT and mb.double_click):
							selected_item_id = iid
							_execute_smart_bag_item_action(iid, idef)
						elif mb.button_index == MOUSE_BUTTON_LEFT:
							selected_item_id = iid
							if audio_director != null:
								audio_director.play_sfx("sfx_ui_jade_click", AudioDirector.TIER_B, true)
							rebuild_current_tab()
			)

			var cell_layer: Control = Control.new()
			cell_layer.mouse_filter = Control.MOUSE_FILTER_PASS
			cell_p.add_child(cell_layer)

			var ico_r: TextureRect = TextureRect.new()
			ico_r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			ico_r.offset_left = 3.0
			ico_r.offset_top = 3.0
			ico_r.offset_right = -3.0
			ico_r.offset_bottom = -3.0
			ico_r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ico_r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ico_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ico_r.texture = _get_cached_tex(str(idef.get("icon", "")))
			cell_layer.add_child(ico_r)

			if can_pur:
				var pur_pip: Label = Label.new()
				pur_pip.position = Vector2(2.0, 0.0)
				pur_pip.text = "◆"
				pur_pip.add_theme_font_size_override("font_size", 16)
				pur_pip.add_theme_color_override("font_color", Color("#7AE8C2"))
				pur_pip.add_theme_constant_override("outline_size", 3)
				pur_pip.add_theme_color_override("font_outline_color", Color("#0A100E"))
				pur_pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
				cell_layer.add_child(pur_pip)

			if CampaignState.quick_pill_5_id == iid or CampaignState.quick_pill_6_id == iid:
				var q_chip: PanelContainer = PanelContainer.new()
				q_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
				q_chip.anchor_left = 1.0
				q_chip.anchor_right = 1.0
				q_chip.offset_left = -30.0
				q_chip.offset_right = -1.0
				q_chip.offset_top = 1.0
				q_chip.offset_bottom = 21.0
				var q_sb: StyleBoxFlat = StyleBoxFlat.new()
				q_sb.bg_color = Color(0.10, 0.08, 0.07, 0.92)
				q_sb.border_color = UIThemeBuilder.COL_BRONZE_GOLD
				q_sb.set_border_width_all(1)
				q_sb.set_corner_radius_all(3)
				q_chip.add_theme_stylebox_override("panel", q_sb)
				cell_layer.add_child(q_chip)

				var q_lbl: Label = Label.new()
				q_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				q_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				q_lbl.text = "5" if CampaignState.quick_pill_5_id == iid else "6"
				q_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
				q_lbl.add_theme_font_size_override("font_size", 16)
				q_lbl.add_theme_color_override("font_color", UIThemeBuilder.COL_GILT_BRIGHT)
				q_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				q_chip.add_child(q_lbl)

			if cnt > 1:
				var cnt_chip: PanelContainer = PanelContainer.new()
				cnt_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
				cnt_chip.anchor_left = 1.0
				cnt_chip.anchor_right = 1.0
				cnt_chip.anchor_top = 1.0
				cnt_chip.anchor_bottom = 1.0
				cnt_chip.offset_left = -36.0
				cnt_chip.offset_right = -1.0
				cnt_chip.offset_top = -21.0
				cnt_chip.offset_bottom = -1.0
				var c_sb: StyleBoxFlat = StyleBoxFlat.new()
				c_sb.bg_color = Color(0.07, 0.09, 0.08, 0.88)
				c_sb.set_corner_radius_all(3)
				cnt_chip.add_theme_stylebox_override("panel", c_sb)
				cell_layer.add_child(cnt_chip)

				var cnt_l: Label = Label.new()
				cnt_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				cnt_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				cnt_l.text = "×%d" % cnt
				cnt_l.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
				cnt_l.add_theme_font_size_override("font_size", 16)
				cnt_l.add_theme_color_override("font_color", Color("#FAF2DF"))
				cnt_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
				cnt_chip.add_child(cnt_l)
		else:
			var empty_slot: StyleBox = UIThemeBuilder.make_jade_slot_style(false, 5.0)
			if empty_slot is StyleBoxTexture:
				(empty_slot as StyleBoxTexture).modulate_color = Color(0.76, 0.78, 0.76, 0.72)
			cell_p.add_theme_stylebox_override("panel", empty_slot)

		bag_grid.add_child(cell_p)

	var hint_pill: PanelContainer = PanelContainer.new()
	var hp_sb: StyleBoxFlat = StyleBoxFlat.new()
	hp_sb.bg_color = Color(0.11, 0.09, 0.08, 0.88)
	hp_sb.border_color = Color(0.56, 0.46, 0.30, 0.55)
	hp_sb.set_border_width_all(1)
	hp_sb.set_corner_radius_all(4)
	hp_sb.content_margin_left = 8.0
	hp_sb.content_margin_right = 8.0
	hp_sb.content_margin_top = 3.0
	hp_sb.content_margin_bottom = 3.0
	hint_pill.add_theme_stylebox_override("panel", hp_sb)
	tray_vb.add_child(hint_pill)

	var bag_hint: Label = Label.new()
	bag_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bag_hint.text = "左键检视 · 双击或右键快捷穿戴 / 服用 / 入匣"
	bag_hint.add_theme_font_size_override("font_size", 16)
	bag_hint.add_theme_color_override("font_color", Color("#EAE0CC"))
	hint_pill.add_child(bag_hint)

	# 右子栏（392px）：熟宣乌丝栏鉴宝笺（彻底废除生硬大黑框，融于古籍书页且留白底托祥云暗纹！）
	var detail_box: PanelContainer = PanelContainer.new()
	detail_box.custom_minimum_size = Vector2(392.0, 720.0)
	detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_box.add_theme_stylebox_override("panel", UIThemeBuilder.make_curio_scroll_card_style(30.0, 28.0, 30.0, 26.0))
	split_hb.add_child(detail_box)

	var detail_scroll: ScrollContainer = ScrollContainer.new()
	detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_box.add_child(detail_scroll)

	var dv: VBoxContainer = VBoxContainer.new()
	dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dv.add_theme_constant_override("separation", 11)
	detail_scroll.add_child(dv)

	if selected_item_id != "" and CampaignState.get_item_count(selected_item_id) > 0:
		var sel_def: Dictionary = DataDB.get_any_item_or_equip(selected_item_id)
		var is_sel_eq: bool = DataDB.equipment.has(selected_item_id)
		var has_blue: bool = (str(sel_def.get("blue_stunt_id", "")) != "")
		var grade_key: String = str(sel_def.get("grade", "mortal"))
		var grade_cn_map: Dictionary = {"mortal": "凡品", "spirit": "灵品", "mystic": "玄品", "earth": "地品"}
		var grade_cn: String = str(grade_cn_map.get(grade_key, "凡品"))

		var d_hdr: HBoxContainer = HBoxContainer.new()
		d_hdr.add_theme_constant_override("separation", 12)
		dv.add_child(d_hdr)
		d_hdr.add_child(_make_casket_icon_box(str(sel_def.get("icon", "")), 68.0, true))

		var d_hdr_vb: VBoxContainer = VBoxContainer.new()
		d_hdr_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d_hdr_vb.alignment = BoxContainer.ALIGNMENT_CENTER
		d_hdr_vb.add_theme_constant_override("separation", 4)
		d_hdr.add_child(d_hdr_vb)

		var dtitle: Label = Label.new()
		dtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dtitle.text = "【%s】" % DataDB.loc(str(sel_def.get("name_key", selected_item_id)))
		dtitle.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
		dtitle.add_theme_font_size_override("font_size", 21)
		dtitle.add_theme_color_override("font_color", Color("#174C6B") if has_blue else Color("#5C2318"))
		d_hdr_vb.add_child(dtitle)

		var meta_row: HBoxContainer = HBoxContainer.new()
		meta_row.add_theme_constant_override("separation", 10)
		d_hdr_vb.add_child(meta_row)

		var seal_stamp: PanelContainer = PanelContainer.new()
		var st_sb: StyleBoxFlat = StyleBoxFlat.new()
		st_sb.bg_color = Color("#8E2C22") if grade_key != "mortal" else Color("#5C4A38")
		st_sb.set_corner_radius_all(3)
		st_sb.content_margin_left = 7.0
		st_sb.content_margin_right = 7.0
		st_sb.content_margin_top = 1.0
		st_sb.content_margin_bottom = 1.0
		seal_stamp.add_theme_stylebox_override("panel", st_sb)
		var seal_l: Label = Label.new()
		seal_l.text = grade_cn
		seal_l.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
		seal_l.add_theme_font_size_override("font_size", 16)
		seal_l.add_theme_color_override("font_color", Color("#FAF2E4"))
		seal_stamp.add_child(seal_l)
		meta_row.add_child(seal_stamp)

		var cnt_meta: Label = Label.new()
		cnt_meta.text = "行囊现存：%d 件" % CampaignState.get_item_count(selected_item_id)
		cnt_meta.add_theme_font_size_override("font_size", 16)
		cnt_meta.add_theme_color_override("font_color", Color("#245242"))
		meta_row.add_child(cnt_meta)

		var div_line: ColorRect = ColorRect.new()
		div_line.custom_minimum_size = Vector2(0.0, 2.0)
		div_line.color = Color(0.54, 0.36, 0.24, 0.42)
		dv.add_child(div_line)

		var ddesc: Label = Label.new()
		ddesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ddesc.text = DataDB.loc(str(sel_def.get("desc_key", "")))
		ddesc.add_theme_font_size_override("font_size", 18)
		ddesc.add_theme_color_override("font_color", UIThemeBuilder.COL_INK_DARK)
		dv.add_child(ddesc)

		if is_sel_eq:
			var slot_s: String = str(sel_def.get("slot", "weapon"))
			if CampaignState.recruited_order.size() > 1:
				var cmp_char_hb: HBoxContainer = HBoxContainer.new()
				cmp_char_hb.add_theme_constant_override("separation", 6)
				dv.add_child(cmp_char_hb)
				cmp_char_hb.add_child(_dark_label("比对：", 16, Color("#5C4C3A")))
				for cmp_cid: String in CampaignState.recruited_order:
					var cmp_cn: String = DataDB.loc(str(DataDB.get_character(cmp_cid).get("name_key", cmp_cid)))
					var cmp_btn: Button = _make_xuan_slip_button(cmp_cn, cmp_cid == selected_char_id)
					cmp_btn.pressed.connect(func() -> void:
						selected_char_id = cmp_cid
						rebuild_current_tab()
					)
					cmp_char_hb.add_child(cmp_btn)

			var cmp_card: PanelContainer = PanelContainer.new()
			var cmp_sb: StyleBoxFlat = StyleBoxFlat.new()
			cmp_sb.bg_color = Color(0.16, 0.22, 0.19, 0.94)
			cmp_sb.border_color = UIThemeBuilder.COL_BRONZE_DIM
			cmp_sb.set_border_width_all(1)
			cmp_sb.set_corner_radius_all(4)
			cmp_sb.content_margin_left = 12.0
			cmp_sb.content_margin_right = 12.0
			cmp_sb.content_margin_top = 8.0
			cmp_sb.content_margin_bottom = 8.0
			cmp_card.add_theme_stylebox_override("panel", cmp_sb)
			dv.add_child(cmp_card)

			var cmp_vb: VBoxContainer = VBoxContainer.new()
			cmp_vb.add_theme_constant_override("separation", 6)
			cmp_card.add_child(cmp_vb)

			var cmp_lbl: Label = Label.new()
			cmp_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cmp_lbl.text = _format_equip_comparison(selected_char_id, sel_def, slot_s)
			cmp_lbl.add_theme_font_size_override("font_size", 16)
			cmp_lbl.add_theme_color_override("font_color", Color("#C8EFE0"))
			cmp_vb.add_child(cmp_lbl)

			var stunt_id_inv: String = str(sel_def.get("blue_stunt_id", ""))
			if stunt_id_inv != "":
				var st_def_inv: Dictionary = DataDB.get_skill(stunt_id_inv)
				var st_lbl_inv: Label = Label.new()
				st_lbl_inv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				st_lbl_inv.text = "★ 蓝字特技：【%s】\n%s" % [
					DataDB.loc(str(st_def_inv.get("name_key", stunt_id_inv))),
					DataDB.loc(str(st_def_inv.get("desc_key", ""))),
				]
				st_lbl_inv.add_theme_font_size_override("font_size", 16)
				st_lbl_inv.add_theme_color_override("font_color", UIThemeBuilder.COL_BLUE_STUNT)
				cmp_vb.add_child(st_lbl_inv)

			var allowed_inv: Array = sel_def.get("allowed_characters", []) as Array
			for eq_idx: int in range(CampaignState.recruited_order.size()):
				var target_cid: String = CampaignState.recruited_order[eq_idx]
				var tname: String = DataDB.loc(str(DataDB.get_character(target_cid).get("name_key", target_cid)))
				var can_wear_t: bool = allowed_inv.is_empty() or allowed_inv.has(target_cid)
				var eq_b: Button = Button.new()
				eq_b.custom_minimum_size = Vector2(0.0, 42.0)
				eq_b.text = ("由【%s】穿戴此器物" % tname) if can_wear_t else ("【%s】不可佩带（非适配器物）" % tname)
				eq_b.focus_mode = Control.FOCUS_NONE
				eq_b.disabled = NotifyHub.combat_active or (not can_wear_t)
				if eq_idx == 0 and can_wear_t:
					UIThemeBuilder.apply_jade_primary_button(eq_b, 18.0, 8.0)
				eq_b.pressed.connect(func() -> void:
					if not NotifyHub.combat_active and CampaignState.equip_item_on_member(target_cid, selected_item_id):
						if audio_director != null:
							audio_director.play_sfx("sfx_ui_seal_stamp", AudioDirector.TIER_B, true)
						rebuild_current_tab()
				)
				dv.add_child(eq_b)
		else:
			var icat: String = str(sel_def.get("category", ""))
			if ["elixir", "instant_pill", "storage_pouch"].has(icat):
				var use_b: Button = Button.new()
				use_b.custom_minimum_size = Vector2(0.0, 44.0)
				use_b.text = "开启搜刮【储物袋】" if icat == "storage_pouch" else "立即服用此丹药"
				use_b.focus_mode = Control.FOCUS_NONE
				use_b.disabled = NotifyHub.combat_active
				UIThemeBuilder.apply_jade_primary_button(use_b, 18.0, 8.0)
				use_b.pressed.connect(func() -> void:
					if not NotifyHub.combat_active:
						var ures: Dictionary = CampaignState.use_out_of_combat_item(selected_item_id)
						if bool(ures.get("ok", false)):
							if audio_director != null:
								audio_director.play_sfx("sfx_ui_seal_stamp", AudioDirector.TIER_B, true)
						else:
							NotifyHub.push_explore_slip("暂无需服用", str(ures.get("msg", "")), "info")
						rebuild_current_tab()
				)
				dv.add_child(use_b)

			if icat == "instant_pill" or icat == "talisman":
				var slot_hb: HBoxContainer = HBoxContainer.new()
				slot_hb.add_theme_constant_override("separation", 8)
				dv.add_child(slot_hb)
				for qslot: String in ["5", "6"]:
					var bind_b: Button = Button.new()
					bind_b.custom_minimum_size = Vector2(0.0, 40.0)
					bind_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					bind_b.text = "装入槽 [%s]" % qslot
					bind_b.focus_mode = Control.FOCUS_NONE
					bind_b.disabled = NotifyHub.combat_active
					bind_b.pressed.connect(func() -> void:
						if not NotifyHub.combat_active:
							if qslot == "5":
								if CampaignState.quick_pill_6_id == selected_item_id:
									CampaignState.quick_pill_6_id = CampaignState.quick_pill_5_id
								CampaignState.quick_pill_5_id = selected_item_id
							else:
								if CampaignState.quick_pill_5_id == selected_item_id:
									CampaignState.quick_pill_5_id = CampaignState.quick_pill_6_id
								CampaignState.quick_pill_6_id = selected_item_id
							CampaignState.inventory_updated.emit()
							rebuild_current_tab()
					)
					slot_hb.add_child(bind_b)

			if str(sel_def.get("purify_into_item_id", "")) != "":
				var pur_b: Button = Button.new()
				pur_b.custom_minimum_size = Vector2(0.0, 44.0)
				pur_b.text = "置入右页【断玉剑匣】蕴灵提纯"
				pur_b.focus_mode = Control.FOCUS_NONE
				pur_b.disabled = (not CampaignState.sword_box_slot.is_empty()) or NotifyHub.combat_active
				UIThemeBuilder.apply_jade_primary_button(pur_b, 18.0, 8.0)
				pur_b.pressed.connect(func() -> void:
					if not NotifyHub.combat_active and CampaignState.start_sword_box_purify(selected_item_id):
						if audio_director != null:
							audio_director.play_sfx("sfx_sword_box_hum", AudioDirector.TIER_A, true)
						rebuild_current_tab()
				)
				dv.add_child(pur_b)
	else:
		dv.add_child(_dark_label("（点选左侧青玉宝格即可品鉴器物详情）", 17, Color("#5C4C3A")))

	# ==================== 右页：可视机关暗格【断玉剑匣】装置 + 图标化丹方图谱 ====================
	var sb_hdr: Label = _dark_label("◆ 本命古宝【断玉剑匣 · 混元提纯机关格】", 21, Color("#1F4E3D"))
	sb_hdr.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	rv.add_child(sb_hdr)
	rv.add_child(_dark_label("左格纳废丹、灵草或残铁，历 3 战（或石碑调息）贯通三道混沌剑纹，右格化生无瑕至宝：", 16, UIThemeBuilder.COL_INK_DARK))

	var sb_stage_center: CenterContainer = CenterContainer.new()
	rv.add_child(sb_stage_center)

	var sb_stage: Control = Control.new()
	sb_stage.custom_minimum_size = Vector2(680.0, 248.0)
	sb_stage.size = Vector2(680.0, 248.0)
	sb_stage_center.add_child(sb_stage)

	var tray_bg: TextureRect = TextureRect.new()
	tray_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tray_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tray_bg.stretch_mode = TextureRect.STRETCH_SCALE
	tray_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tray_bg.texture = _get_cached_tex(TEX_SWORDBOX_TRAY)
	sb_stage.add_child(tray_bg)

	var is_box_busy: bool = not CampaignState.sword_box_slot.is_empty()
	var rem_battles: int = int(CampaignState.sword_box_slot.get("battles_remaining", 3)) if is_box_busy else 3
	var lit_cnt: int = clampi(3 - rem_battles, 0, 3) if is_box_busy else 0

	var conduit_fx: _SwordBoxConduitOverlay = _SwordBoxConduitOverlay.new()
	conduit_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	conduit_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	conduit_fx.is_occupied = is_box_busy
	conduit_fx.lit_runes = lit_cnt
	sb_stage.add_child(conduit_fx)

	var oct_sh: Shader = load("res://src/presentation/shaders/octagonal_socket_clip.gdshader") as Shader if ResourceLoader.exists("res://src/presentation/shaders/octagonal_socket_clip.gdshader") else null

	if is_box_busy:
		var in_id: String = str(CampaignState.sword_box_slot.get("input_item_id", ""))
		var out_id: String = str(CampaignState.sword_box_slot.get("output_item_id", ""))
		var in_def: Dictionary = DataDB.get_any_item_or_equip(in_id)
		var out_def: Dictionary = DataDB.get_any_item_or_equip(out_id)

		var in_ico: TextureRect = TextureRect.new()
		in_ico.position = Vector2(120.0 - 29.0, 121.0 - 29.0)
		in_ico.size = Vector2(58.0, 58.0)
		in_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		in_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		in_ico.texture = _get_cached_tex(str(in_def.get("icon", "")))
		if oct_sh != null:
			var sm_in: ShaderMaterial = ShaderMaterial.new()
			sm_in.shader = oct_sh
			sm_in.set_shader_parameter("bevel_tint", Color(0.56, 0.86, 0.74, 0.48))
			in_ico.material = sm_in
		sb_stage.add_child(in_ico)

		var out_ico: TextureRect = TextureRect.new()
		out_ico.position = Vector2(560.0 - 29.0, 117.0 - 29.0)
		out_ico.size = Vector2(58.0, 58.0)
		out_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		out_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		out_ico.texture = _get_cached_tex(str(out_def.get("icon", "")))
		out_ico.modulate = Color.WHITE if rem_battles <= 0 else Color(0.86, 0.90, 0.86, 0.58)
		if oct_sh != null:
			var sm_out: ShaderMaterial = ShaderMaterial.new()
			sm_out.shader = oct_sh
			sm_out.set_shader_parameter("bevel_tint", Color(0.92, 0.76, 0.42, 0.52))
			out_ico.material = sm_out
		if rem_battles <= 0 and not NotifyHub.combat_active:
			out_ico.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			out_ico.tooltip_text = "点击直接收取提纯至宝"
			out_ico.gui_input.connect(func(ev_o: InputEvent) -> void:
				if ev_o is InputEventMouseButton and (ev_o as InputEventMouseButton).pressed and (ev_o as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
					if CampaignState.claim_sword_box_output():
						if audio_director != null:
							audio_director.play_sfx("sfx_alchemy_success", AudioDirector.TIER_A, true)
						rebuild_current_tab()
			)
		sb_stage.add_child(out_ico)
	else:
		var idle_in_l: Label = Label.new()
		idle_in_l.position = Vector2(120.0 - 36.0, 121.0 - 13.0)
		idle_in_l.size = Vector2(72.0, 26.0)
		idle_in_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		idle_in_l.text = "待纳物"
		idle_in_l.add_theme_font_size_override("font_size", 16)
		idle_in_l.add_theme_color_override("font_color", Color("#C8EFE0"))
		idle_in_l.add_theme_constant_override("outline_size", 2)
		idle_in_l.add_theme_color_override("font_outline_color", Color("#11211B"))
		sb_stage.add_child(idle_in_l)

		var idle_out_l: Label = Label.new()
		idle_out_l.position = Vector2(560.0 - 36.0, 117.0 - 13.0)
		idle_out_l.size = Vector2(72.0, 26.0)
		idle_out_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		idle_out_l.text = "化极品"
		idle_out_l.add_theme_font_size_override("font_size", 16)
		idle_out_l.add_theme_color_override("font_color", Color("#FAE6B4"))
		idle_out_l.add_theme_constant_override("outline_size", 2)
		idle_out_l.add_theme_color_override("font_outline_color", Color("#261B0D"))
		sb_stage.add_child(idle_out_l)

	# 本命古宝【剑魄神通谱】三阶觉醒印谱（零缺字：采用标准 ◆ 菱印！）
	var echo_unlocked: bool = bool(CampaignState.world_flags.get("peddler_gem_bought", false))
	var syn_unlocked: bool = bool(CampaignState.world_flags.get("met_pei_zhao", false))
	var trait_row: HBoxContainer = HBoxContainer.new()
	trait_row.alignment = BoxContainer.ALIGNMENT_CENTER
	trait_row.add_theme_constant_override("separation", 8)
	rv.add_child(trait_row)

	var sword_traits: Array[Dictionary] = [
		{
			"lit": true,
			"title": "◆ 一阶·蕴灵洗丹 [已通]",
			"tip": "【混元蕴灵】将焦黑废丹、灵草或残铁置入剑匣，历 3 战涤尽杂质化生无瑕极品至宝。",
		},
		{
			"lit": echo_unlocked,
			"title": "◆ 二阶·吞铁分光 [%s]" % ("已醒" if echo_unlocked else "散修摊寻机缘"),
			"tip": "【剑魄 · 吞铁分光】于听雨镇散修地摊掌眼购得古剑魄残铁后立时觉醒：顾长青施展主动剑诀或普攻三连终式时，分化双道追踪古剑魄裂斩敌阵并额外削减护体灵罡！",
		},
		{
			"lit": syn_unlocked,
			"title": "◆ 三阶·三才归元 [%s]" % ("已醒" if syn_unlocked else "破庙入道待醒"),
			"tip": "【三才 · 归元剑脉】于青岚破庙引气入道结成三才战阵后觉醒：全队每次触发【五行相生连携】引爆，立即缩减全员主动技能冷却 0.45 秒并额外回补 +5 点同调气机！",
		},
	]
	for tr_info: Dictionary in sword_traits:
		var t_lit: bool = bool(tr_info["lit"])
		var t_badge: PanelContainer = PanelContainer.new()
		t_badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tb_sb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(
			Color("#1D3930") if t_lit else Color("#241F1B"),
			UIThemeBuilder.COL_BRONZE_GOLD if t_lit else UIThemeBuilder.COL_BRONZE_DIM,
			2 if t_lit else 1,
			4
		)
		tb_sb.content_margin_left = 8.0
		tb_sb.content_margin_right = 8.0
		tb_sb.content_margin_top = 6.0
		tb_sb.content_margin_bottom = 6.0
		t_badge.add_theme_stylebox_override("panel", tb_sb)
		t_badge.tooltip_text = str(tr_info["tip"])
		trait_row.add_child(t_badge)

		var t_lbl: Label = Label.new()
		t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t_lbl.clip_text = true
		t_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		t_lbl.text = str(tr_info["title"])
		t_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font() if t_lit else UIThemeBuilder.get_regular_font())
		t_lbl.add_theme_font_size_override("font_size", 16)
		t_lbl.add_theme_color_override("font_color", UIThemeBuilder.COL_GILT_BRIGHT if t_lit else Color("#B8B0A0"))
		t_lbl.add_theme_constant_override("outline_size", 2)
		t_lbl.add_theme_color_override("font_outline_color", Color("#0C1210"))
		t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t_badge.add_child(t_lbl)

	# 剑匣下方熟宣镶边互动签（空匣一键入匣；满溢一键开匣取宝！）
	var sb_ctrl_card: PanelContainer = PanelContainer.new()
	var sc_sb: StyleBoxFlat = StyleBoxFlat.new()
	sc_sb.bg_color = Color(0.85, 0.80, 0.70, 0.90)
	sc_sb.border_color = Color("#7A5E3A")
	sc_sb.set_border_width_all(2)
	sc_sb.set_corner_radius_all(5)
	sc_sb.content_margin_left = 12.0
	sc_sb.content_margin_right = 12.0
	sc_sb.content_margin_top = 8.0
	sc_sb.content_margin_bottom = 8.0
	sb_ctrl_card.add_theme_stylebox_override("panel", sc_sb)
	rv.add_child(sb_ctrl_card)

	var sc_vb: VBoxContainer = VBoxContainer.new()
	sc_vb.add_theme_constant_override("separation", 8)
	sb_ctrl_card.add_child(sc_vb)

	if not is_box_busy:
		if purifiable_bag_items.is_empty():
			var empty_feed: Label = _dark_label("【蕴灵格空置】行囊暂无废丹、凝气草、腐骨幽花或残铁片可投入。", 16, Color("#245242"))
			empty_feed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sc_vb.add_child(empty_feed)
		else:
			sc_vb.add_child(_dark_label("◆ 点击下方器物直接置入剑匣左格（或于左页行囊右键直投）：", 16, Color("#1F4E3D")))
			var feed_hb: HFlowContainer = HFlowContainer.new()
			feed_hb.add_theme_constant_override("h_separation", 8)
			feed_hb.add_theme_constant_override("v_separation", 8)
			sc_vb.add_child(feed_hb)
			for p_ent: Dictionary in purifiable_bag_items:
				var pid: String = str(p_ent["id"])
				var pdef: Dictionary = p_ent["idef"] as Dictionary
				var fbtn: Button = Button.new()
				fbtn.focus_mode = Control.FOCUS_NONE
				fbtn.disabled = NotifyHub.combat_active
				fbtn.text = "投入【%s】" % DataDB.loc(str(pdef.get("name_key", pid)))
				fbtn.icon = _get_cached_tex(str(pdef.get("icon", "")))
				fbtn.expand_icon = true
				fbtn.custom_minimum_size = Vector2(172.0, 40.0)
				fbtn.pressed.connect(func() -> void:
					if not NotifyHub.combat_active and CampaignState.start_sword_box_purify(pid):
						if audio_director != null:
							audio_director.play_sfx("sfx_sword_box_hum", AudioDirector.TIER_A, true)
						rebuild_current_tab()
				)
				feed_hb.add_child(fbtn)
	else:
		var in_id2: String = str(CampaignState.sword_box_slot.get("input_item_id", ""))
		var out_id2: String = str(CampaignState.sword_box_slot.get("output_item_id", ""))
		var in_nm: String = DataDB.loc(str(DataDB.get_any_item_or_equip(in_id2).get("name_key", in_id2)))
		var out_nm: String = DataDB.loc(str(DataDB.get_any_item_or_equip(out_id2).get("name_key", out_id2)))

		var st_hb: HBoxContainer = HBoxContainer.new()
		st_hb.add_theme_constant_override("separation", 10)
		sc_vb.add_child(st_hb)

		var st_lbl: Label = Label.new()
		st_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		st_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		st_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		st_lbl.text = "【%s】──▶【%s】（剑纹充能 %d/3 · %s）" % [
			in_nm, out_nm, lit_cnt,
			"已圆满可开匣！" if rem_battles <= 0 else ("余 %d 战或石碑休整" % rem_battles)
		]
		st_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
		st_lbl.add_theme_font_size_override("font_size", 16)
		st_lbl.add_theme_color_override("font_color", Color("#6B2418") if rem_battles <= 0 else Color("#1D4A3A"))
		st_hb.add_child(st_lbl)

		var claim_b: Button = Button.new()
		claim_b.text = "开匣取宝"
		claim_b.focus_mode = Control.FOCUS_NONE
		claim_b.custom_minimum_size = Vector2(142.0, 42.0)
		claim_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		claim_b.disabled = (rem_battles > 0) or NotifyHub.combat_active
		UIThemeBuilder.apply_jade_primary_button(claim_b, 16.0, 8.0)
		claim_b.pressed.connect(func() -> void:
			if not NotifyHub.combat_active and CampaignState.claim_sword_box_output():
				if audio_director != null:
					audio_director.play_sfx("sfx_alchemy_success", AudioDirector.TIER_A, true)
				rebuild_current_tab()
		)
		st_hb.add_child(claim_b)

	# 右页下半：熟宣绢边【已悟丹道图谱】紧凑横牌（融于书页，告别突兀黑条！）
	var rec_hdr: Label = _dark_label("◆ 已参悟丹道配伍谱（赴济世药庐青铜丹鼎即可开炉）：", 19, Color("#4A2818"))
	rec_hdr.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	rv.add_child(rec_hdr)

	for rid: String in CampaignState.unlocked_recipes:
		var rdef: Dictionary = DataDB.get_recipe(rid)
		var is_qb: bool = CampaignState.quick_brew_recipes.has(rid)
		var out_p_id: String = str(rdef.get("flawless_item_id", rdef.get("output_item_id", "")))
		var out_p_def: Dictionary = DataDB.get_any_item_or_equip(out_p_id)

		var rstrip: PanelContainer = PanelContainer.new()
		var rssb: StyleBoxFlat = StyleBoxFlat.new()
		rssb.bg_color = Color(0.86, 0.81, 0.72, 0.88)
		rssb.border_color = Color("#8E5A2B") if is_qb else Color("#8A7354")
		rssb.set_border_width_all(2 if is_qb else 1)
		rssb.set_corner_radius_all(4)
		rssb.content_margin_left = 12.0
		rssb.content_margin_right = 12.0
		rssb.content_margin_top = 6.0
		rssb.content_margin_bottom = 6.0
		rstrip.add_theme_stylebox_override("panel", rssb)
		rv.add_child(rstrip)

		var rhb_r: HBoxContainer = HBoxContainer.new()
		rhb_r.alignment = BoxContainer.ALIGNMENT_BEGIN
		rhb_r.add_theme_constant_override("separation", 8)
		rstrip.add_child(rhb_r)

		var ings_r: Array = rdef.get("ingredients", []) as Array
		for i_idx: int in range(ings_r.size()):
			if i_idx > 0:
				rhb_r.add_child(_inline_dark_label("+", 18, Color("#6E3D1E")))
			var ing_d: Dictionary = ings_r[i_idx] as Dictionary
			var mid_r: String = str(ing_d.get("item_id", ""))
			var mdef_r: Dictionary = DataDB.get_any_item_or_equip(mid_r)
			rhb_r.add_child(_make_casket_icon_box(str(mdef_r.get("icon", "")), 42.0, false))
			rhb_r.add_child(_inline_dark_label("×%d(存%d)" % [int(ing_d.get("count", 1)), CampaignState.get_item_count(mid_r)], 16, UIThemeBuilder.COL_INK_DARK))

		rhb_r.add_child(_inline_dark_label("──▶", 17, Color("#6E3D1E")))
		rhb_r.add_child(_make_casket_icon_box(str(out_p_def.get("icon", "")), 44.0, is_qb))

		var rname_l: Label = _inline_dark_label(
			"【%s】%s" % [DataDB.loc(str(rdef.get("name_key", rid))), " ★无瑕速炼" if is_qb else ""],
			17, Color("#1D5642") if is_qb else UIThemeBuilder.COL_INK_DARK
		)
		rname_l.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
		rname_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rhb_r.add_child(rname_l)


func _execute_smart_bag_item_action(iid: String, idef: Dictionary) -> void:
	if NotifyHub.combat_active or iid == "" or CampaignState.get_item_count(iid) <= 0:
		rebuild_current_tab()
		return
	if DataDB.equipment.has(iid):
		var target_c: String = selected_char_id if CampaignState.party_members.has(selected_char_id) else "gu_changqing"
		if CampaignState.equip_item_on_member(target_c, iid):
			if audio_director != null:
				audio_director.play_sfx("sfx_ui_seal_stamp", AudioDirector.TIER_B, true)
	else:
		var cat: String = str(idef.get("category", ""))
		if ["elixir", "instant_pill", "storage_pouch"].has(cat):
			CampaignState.use_out_of_combat_item(iid)
			if audio_director != null:
				audio_director.play_sfx("sfx_ui_seal_stamp", AudioDirector.TIER_B, true)
		elif str(idef.get("purify_into_item_id", "")) != "" and CampaignState.sword_box_slot.is_empty():
			if CampaignState.start_sword_box_purify(iid) and audio_director != null:
				audio_director.play_sfx("sfx_sword_box_hum", AudioDirector.TIER_A, true)
		elif cat == "talisman":
			CampaignState.quick_pill_6_id = iid
			CampaignState.inventory_updated.emit()
			if audio_director != null:
				audio_director.play_sfx("sfx_ui_jade_click", AudioDirector.TIER_B, true)
	rebuild_current_tab()


func _make_casket_icon_box(icon_path: String, px: float, highlight: bool) -> PanelContainer:
	var box: PanelContainer = PanelContainer.new()
	box.custom_minimum_size = Vector2(px, px)
	box.add_theme_stylebox_override("panel", UIThemeBuilder.make_jade_slot_style(highlight, 3.0))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tr_i: TextureRect = TextureRect.new()
	tr_i.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr_i.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr_i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr_i.texture = _get_cached_tex(icon_path)
	box.add_child(tr_i)
	return box


func _equip_stat_labels() -> Dictionary:
	return {
		"hp": "气血",
		"mp": "真元",
		"phys_power": "兵刃强度",
		"spell_power": "仙术强度",
		"heal_power": "治疗强度",
		"defense": "护甲抗性",
		"crit_rating": "暴击等级",
		"haste_rating": "急速等级",
		"mastery_rating": "破罡精通",
		"vers_rating": "御守等级",
		"move_speed_px": "移动速度",
		"attack_interval": "攻击间隔",
		"attack_range_px": "攻击距离",
	}


func _format_equip_comparison(char_id: String, new_def: Dictionary, slot_s: String) -> String:
	var m: Dictionary = CampaignState.party_members.get(char_id, {}) as Dictionary
	var eq_map: Dictionary = m.get("equipped", {}) as Dictionary
	var cur_id: String = str(eq_map.get(slot_s, ""))
	var cur_def: Dictionary = DataDB.get_equipment(cur_id)
	var cur_name: String = DataDB.loc(str(cur_def.get("name_key", ""))) if cur_id != "" else "无"
	var lines: PackedStringArray = PackedStringArray([
		"【与 %s 当前穿戴（%s）对比】：" % [
			DataDB.loc(str(DataDB.get_character(char_id).get("name_key", char_id))),
			cur_name,
		]
	])
	var n_st: Dictionary = new_def.get("stats", {}) as Dictionary
	var c_st: Dictionary = cur_def.get("stats", {}) as Dictionary
	var labels: Dictionary = _equip_stat_labels()
	for k_var: Variant in labels.keys():
		var k: String = str(k_var)
		var nv: float = float(n_st.get(k, 0.0))
		var cv: float = float(c_st.get(k, 0.0))
		if absf(nv) > 0.001 or absf(cv) > 0.001:
			var diff: float = nv - cv
			if k == "attack_interval":
				lines.append("  · %s：%.2fs (%s%.2fs)" % [str(labels[k]), nv, "+" if diff >= 0.0 else "", diff])
			else:
				lines.append("  · %s：%.0f (%s%.0f)" % [str(labels[k]), nv, "+" if diff >= 0.0 else "", diff])
	var n_set: String = str(new_def.get("set_id", ""))
	if n_set != "" and DataDB.equip_sets.has(n_set):
		var sdef_n: Dictionary = DataDB.equip_sets[n_set] as Dictionary
		lines.append("  ◆ 套装归属：【%s】" % DataDB.loc(str(sdef_n.get("name_key", n_set))))
	return "\n".join(lines)


## ==================== Tab 5：【问道手札】（左目录签+下卷详读 · 右「金兰声望 / 道心绘卷」双子卷减负） ====================
func _build_tab_journal() -> void:
	var pages: Dictionary = _make_two_page_spread(false)
	var lv: VBoxContainer = pages["left"] as VBoxContainer
	var rv: VBoxContainer = pages["right"] as VBoxContainer

	# 左页顶部：四大分卷签
	var vol_hb: HBoxContainer = HBoxContainer.new()
	vol_hb.add_theme_constant_override("separation", 8)
	lv.add_child(vol_hb)
	for vpair: Array in [["main", "求仙主脉"], ["side", "红尘奇遇"], ["relic", "残碑秘辛"], ["lore", "博物风土"]]:
		var vk: String = str(vpair[0])
		var vb: Button = _make_xuan_slip_button(
			("★ " if selected_journal_vol == vk else "") + str(vpair[1]),
			selected_journal_vol == vk
		)
		vb.pressed.connect(func() -> void:
			selected_journal_vol = vk
			_selected_journal_entry_key = ""
			rebuild_current_tab()
		)
		vol_hb.add_child(vb)

	# 收集当前分卷下所有可阅览条目（主支线进展 + 手札线索），目录与正文分层展示！
	var vol_entries: Array[Dictionary] = []
	for qid_var: Variant in CampaignState.quest_states.keys():
		var qid: String = str(qid_var)
		var qst: String = str(CampaignState.quest_states[qid])
		if qst == "inactive":
			continue
		var qdef: Dictionary = DataDB.quests.get(qid, {}) as Dictionary
		if str(qdef.get("volume", "main")) != selected_journal_vol:
			continue
		var stages_d: Dictionary = qdef.get("stages", {}) as Dictionary
		vol_entries.append({
			"key": "quest:" + qid,
			"badge": "【行迹卷】",
			"title": DataDB.loc(str(qdef.get("title_key", qid))),
			"body": DataDB.loc(str(stages_d.get(qst, qst))),
		})

	for clue_id: String in CampaignState.unlocked_clues:
		var cdef: Dictionary = DataDB.journal_entries.get(clue_id, {}) as Dictionary
		if str(cdef.get("volume", "main")) != selected_journal_vol:
			continue
		vol_entries.append({
			"key": "clue:" + clue_id,
			"badge": "【风物笺】",
			"title": DataDB.loc(str(cdef.get("title_key", clue_id))),
			"body": DataDB.loc(str(cdef.get("body_key", ""))),
		})

	if vol_entries.is_empty():
		_selected_journal_entry_key = ""
	else:
		var found_k: bool = false
		for ve: Dictionary in vol_entries:
			if str(ve["key"]) == _selected_journal_entry_key:
				found_k = true
				break
		if not found_k:
			_selected_journal_entry_key = str(vol_entries[0]["key"])

	lv.add_child(_dark_label("◆ 卷宗竹简目录（点选条目在下方书页展读）：", 18, Color("#4A2818")))

	var idx_panel: PanelContainer = PanelContainer.new()
	idx_panel.custom_minimum_size = Vector2(780.0, 250.0)
	var ip_sb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.14, 0.12, 0.11, 0.94), UIThemeBuilder.COL_BRONZE_DIM, 1, 5)
	ip_sb.content_margin_left = 10.0
	ip_sb.content_margin_right = 10.0
	ip_sb.content_margin_top = 8.0
	ip_sb.content_margin_bottom = 8.0
	idx_panel.add_theme_stylebox_override("panel", ip_sb)
	lv.add_child(idx_panel)

	var idx_scroll: ScrollContainer = ScrollContainer.new()
	idx_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	idx_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	idx_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	idx_panel.add_child(idx_scroll)

	var idx_vb: VBoxContainer = VBoxContainer.new()
	idx_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	idx_vb.add_theme_constant_override("separation", 6)
	idx_scroll.add_child(idx_vb)

	var selected_entry_dict: Dictionary = {}
	if vol_entries.is_empty():
		idx_vb.add_child(_dark_label("（此分卷暂未录入新线索，游历听雨镇与山道古窟时将自动落笔）", 16, Color("#ACA395")))
	else:
		for ve2: Dictionary in vol_entries:
			var ek: String = str(ve2["key"])
			var is_sel_e: bool = (ek == _selected_journal_entry_key)
			if is_sel_e:
				selected_entry_dict = ve2
			var ebtn: Button = Button.new()
			ebtn.focus_mode = Control.FOCUS_NONE
			ebtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			ebtn.custom_minimum_size = Vector2(0.0, 40.0)
			ebtn.text = "%s%s %s" % ["▶ " if is_sel_e else "  ", str(ve2["badge"]), str(ve2["title"])]
			ebtn.pressed.connect(func() -> void:
				_selected_journal_entry_key = ek
				rebuild_current_tab()
			)
			idx_vb.add_child(ebtn)

	# 左页下半：大留白旧宣批注正文书页
	var read_leaf: PanelContainer = PanelContainer.new()
	read_leaf.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var rl_sb: StyleBoxFlat = StyleBoxFlat.new()
	rl_sb.bg_color = Color(0.85, 0.80, 0.71, 0.96)
	rl_sb.border_color = Color("#7E6544")
	rl_sb.set_border_width_all(2)
	rl_sb.set_corner_radius_all(4)
	rl_sb.content_margin_left = 22.0
	rl_sb.content_margin_right = 22.0
	rl_sb.content_margin_top = 18.0
	rl_sb.content_margin_bottom = 18.0
	read_leaf.add_theme_stylebox_override("panel", rl_sb)
	lv.add_child(read_leaf)

	var rl_vb: VBoxContainer = VBoxContainer.new()
	rl_vb.add_theme_constant_override("separation", 12)
	read_leaf.add_child(rl_vb)

	if selected_entry_dict.is_empty():
		rl_vb.add_child(_dark_label("【素笺留白】\n烟雨青岚，前路漫漫。待道友寻访旧迹、掌眼识宝或破除禁制后，手书批注将展录于此。", 18, Color("#4D4134")))
	else:
		var r_title: Label = _dark_label("%s %s" % [str(selected_entry_dict["badge"]), str(selected_entry_dict["title"])], 22, Color("#4A2818"))
		r_title.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
		rl_vb.add_child(r_title)

		var r_rule: ColorRect = ColorRect.new()
		r_rule.custom_minimum_size = Vector2(0.0, 2.0)
		r_rule.color = Color(0.48, 0.36, 0.22, 0.48)
		rl_vb.add_child(r_rule)

		var r_body: Label = _dark_label(str(selected_entry_dict["body"]), 19, UIThemeBuilder.COL_INK_DARK)
		rl_vb.add_child(r_body)

	# ==================== 右页：「金兰羁绊与声望」 vs 「道心印鉴与绘卷」双子卷切换 ====================
	var sub_hb: HBoxContainer = HBoxContainer.new()
	sub_hb.add_theme_constant_override("separation", 10)
	rv.add_child(sub_hb)

	for spair: Array in [["bonds", "◆ 同道金兰与九州声望"], ["seals", "❖ 道心朱砂印与前尘绘卷"]]:
		var sk_sub: String = str(spair[0])
		var sb_sub: Button = _make_xuan_slip_button(str(spair[1]), _journal_right_subtab == sk_sub)
		sb_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb_sub.custom_minimum_size = Vector2(0.0, 40.0)
		sb_sub.pressed.connect(func() -> void:
			_journal_right_subtab = sk_sub
			rebuild_current_tab()
		)
		sub_hb.add_child(sb_sub)

	if _journal_right_subtab == "bonds":
		var b_hdr: Label = _dark_label("◆ 同道五阶金兰谱（二阶解锁 G 键双人合击绝技）：", 19, Color("#4A2818"))
		b_hdr.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
		rv.add_child(b_hdr)

		var comp_avatars: Dictionary = {
			"shen_qinghe": "res://assets/ui/icons/avatar_shen_qinghe.png",
			"pei_zhao": "res://assets/ui/icons/avatar_pei_zhao.png",
		}
		var shown_bonds: int = 0
		for comp_id: String in ["shen_qinghe", "pei_zhao"]:
			if not CampaignState.recruited_order.has(comp_id):
				continue
			shown_bonds += 1
			var btier: int = clampi(int(CampaignState.companion_bonds.get(comp_id, 1)), 1, 5)
			var cname: String = DataDB.loc(str(DataDB.get_character(comp_id).get("name_key", comp_id)))
			var pips: String = "●".repeat(btier) + "○".repeat(5 - btier)

			var bcard: PanelContainer = PanelContainer.new()
			var bsb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.14, 0.13, 0.11, 0.95), UIThemeBuilder.COL_BRONZE_GOLD if btier >= 2 else UIThemeBuilder.COL_BRONZE_DIM, 1, 6)
			bsb.content_margin_left = 14.0
			bsb.content_margin_right = 14.0
			bsb.content_margin_top = 10.0
			bsb.content_margin_bottom = 10.0
			bcard.add_theme_stylebox_override("panel", bsb)
			rv.add_child(bcard)

			var bhb: HBoxContainer = HBoxContainer.new()
			bhb.add_theme_constant_override("separation", 14)
			bcard.add_child(bhb)
			bhb.add_child(_make_casket_icon_box(str(comp_avatars.get(comp_id, "")), 58.0, btier >= 2))

			var bvb: VBoxContainer = VBoxContainer.new()
			bvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bvb.add_theme_constant_override("separation", 4)
			bhb.add_child(bvb)

			var bt_l: Label = _dark_label("【%s】· %s  [%s]" % [cname, tr(CampaignState.BOND_TIER_KEYS[btier - 1]), pips], 18, UIThemeBuilder.COL_GILT_BRIGHT if btier >= 2 else UIThemeBuilder.COL_XUAN_WARM)
			bvb.add_child(bt_l)

			var ult_note: String = "✓ 已领悟双人合击【青莲引剑 (G)】" if (comp_id == "shen_qinghe" and btier >= 2) else "可于引灵石碑【篝火夜话】叙心升温"
			bvb.add_child(_dark_label(ult_note, 16, Color("#8EE0C0") if btier >= 2 else Color("#B8B0A2")))

		if shown_bonds == 0:
			rv.add_child(_dark_label("（游历青岚结识同道后，金兰词牌将载录于此）", 17, Color("#5B5248")))

		var f_hdr: Label = _dark_label("◆ 九州五大宗门商盟声望：", 19, Color("#4A2818"))
		f_hdr.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
		rv.add_child(f_hdr)

		var fac_grid: GridContainer = GridContainer.new()
		fac_grid.columns = 2
		fac_grid.add_theme_constant_override("h_separation", 10)
		fac_grid.add_theme_constant_override("v_separation", 10)
		rv.add_child(fac_grid)

		for fid_var: Variant in DataDB.factions.keys():
			var fid: String = str(fid_var)
			var fdef2: Dictionary = DataDB.factions[fid] as Dictionary
			var pts: int = int(CampaignState.faction_reputation.get(fid, 0))
			var tinfo: Dictionary = EconomyRules.get_reputation_tier_info(pts)
			var disc_m: float = float(tinfo.get("discount_mult", 1.0))

			var fcard: PanelContainer = PanelContainer.new()
			fcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var fcsb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.15, 0.13, 0.12, 0.94), UIThemeBuilder.COL_BRONZE_GOLD if pts >= 1000 else UIThemeBuilder.COL_BRONZE_DIM, 1, 5)
			fcsb.content_margin_left = 12.0
			fcsb.content_margin_right = 12.0
			fcsb.content_margin_top = 8.0
			fcsb.content_margin_bottom = 8.0
			fcard.add_theme_stylebox_override("panel", fcsb)
			fac_grid.add_child(fcard)

			var fcvb: VBoxContainer = VBoxContainer.new()
			fcvb.add_theme_constant_override("separation", 3)
			fcard.add_child(fcvb)
			fcvb.add_child(_dark_label(DataDB.loc(str(fdef2.get("name_key", fid))), 17, UIThemeBuilder.COL_XUAN_WARM))
			fcvb.add_child(_dark_label(
				"%s (%d)%s" % [tr(str(tinfo.get("name_key", "REP_TIER_0"))), pts, (" · %d折" % int(round(disc_m * 100.0))) if disc_m < 0.999 else ""],
				16, Color("#8EE0C0") if pts >= 1000 else Color("#B4ABA0")
			))
	else:
		var s_hdr: Label = _dark_label("◆ 道心轨迹 · 朱砂因果水墨签（不绑功利数值，唯铭本心抉择）：", 19, Color("#8E2822"))
		s_hdr.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
		rv.add_child(s_hdr)

		if CampaignState.ink_seals.is_empty():
			var empty_seal: PanelContainer = PanelContainer.new()
			empty_seal.add_theme_stylebox_override("panel", UIThemeBuilder.make_xuan_paper_box(Color("#8C7352"), 1))
			rv.add_child(empty_seal)
			empty_seal.add_child(_dark_label("（尚未落印重大章节因果签；在药庐暗桩与灵枢去留间作出抉择后将朱砂铭刻于此）", 17, Color("#5B5248")))
		else:
			for seal_id: String in CampaignState.ink_seals:
				var sdef: Dictionary = DataDB.ink_seals.get(seal_id, {}) as Dictionary
				var scard2: PanelContainer = PanelContainer.new()
				scard2.add_theme_stylebox_override("panel", UIThemeBuilder.make_xuan_paper_box(Color("#982E22"), 2))
				rv.add_child(scard2)
				scard2.add_child(_dark_label(
					"【朱砂道心印 · %s】\n“%s”" % [DataDB.loc(str(sdef.get("name_key", seal_id))), DataDB.loc(str(sdef.get("poem_key", "")) )],
					18, Color("#7A2018")
				))

		var cg_hdr: Label = _dark_label("◆ 前尘绘卷（全屏四层视差水墨 CG 鉴赏）：", 19, Color("#4A2818"))
		cg_hdr.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
		rv.add_child(cg_hdr)

		var cg_card: PanelContainer = PanelContainer.new()
		var cgsb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.14, 0.12, 0.11, 0.96), UIThemeBuilder.COL_BRONZE_GOLD, 2, 6)
		cgsb.content_margin_left = 18.0
		cgsb.content_margin_right = 18.0
		cgsb.content_margin_top = 16.0
		cgsb.content_margin_bottom = 16.0
		cg_card.add_theme_stylebox_override("panel", cgsb)
		rv.add_child(cg_card)

		var cgvb: VBoxContainer = VBoxContainer.new()
		cgvb.add_theme_constant_override("separation", 10)
		cg_card.add_child(cgvb)
		cgvb.add_child(_dark_label("第一卷名场面：《破庙剑鸣会少年》", 19, UIThemeBuilder.COL_BRONZE_GOLD))
		cgvb.add_child(_dark_label("夜雨青岚破庙，寒门执剑客与青云试锋少年隔火相望，剑匣微鸣。", 16, UIThemeBuilder.COL_XUAN_PAPER))

		var cg_btn: Button = _make_bronze_action_button(
			"展卷重温：《破庙剑鸣会少年》" if CampaignState.unlocked_cgs.has("cg_ch01_ruined_temple") else "待破庙初会后解锁鉴赏",
			Vector2(360.0, 42.0)
		)
		cg_btn.disabled = (not CampaignState.unlocked_cgs.has("cg_ch01_ruined_temple")) or NotifyHub.combat_active
		cg_btn.pressed.connect(func() -> void:
			if not NotifyHub.combat_active:
				close_casket()
				replay_cg_requested.emit("cg_ch01_ruined_temple")
		)
		cgvb.add_child(cg_btn)


## ==================== 宣纸双页与铜器按钮通用构造 ====================
func _make_two_page_spread(scrollable_outer: bool = false) -> Dictionary:
	var cols: HBoxContainer = HBoxContainer.new()
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 0)
	_content_root.add_child(cols)

	var lv: VBoxContainer = VBoxContainer.new()
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 10)

	if scrollable_outer:
		var l_scroll: ScrollContainer = ScrollContainer.new()
		l_scroll.custom_minimum_size = Vector2(812.0, 816.0)
		l_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		cols.add_child(l_scroll)
		var l_pad: MarginContainer = MarginContainer.new()
		l_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l_pad.add_theme_constant_override("margin_left", 14)
		l_pad.add_theme_constant_override("margin_right", 14)
		l_pad.add_theme_constant_override("margin_top", 12)
		l_pad.add_theme_constant_override("margin_bottom", 12)
		l_scroll.add_child(l_pad)
		l_pad.add_child(lv)
	else:
		var l_pad2: MarginContainer = MarginContainer.new()
		l_pad2.custom_minimum_size = Vector2(812.0, 816.0)
		l_pad2.add_theme_constant_override("margin_left", 14)
		l_pad2.add_theme_constant_override("margin_right", 14)
		l_pad2.add_theme_constant_override("margin_top", 12)
		l_pad2.add_theme_constant_override("margin_bottom", 12)
		cols.add_child(l_pad2)
		l_pad2.add_child(lv)

	var spine_spacer: Control = Control.new()
	spine_spacer.custom_minimum_size = Vector2(48.0, 10.0)
	cols.add_child(spine_spacer)

	var rv: VBoxContainer = VBoxContainer.new()
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_theme_constant_override("separation", 10)

	if scrollable_outer:
		var r_scroll: ScrollContainer = ScrollContainer.new()
		r_scroll.custom_minimum_size = Vector2(768.0, 816.0)
		r_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		cols.add_child(r_scroll)
		var r_pad: MarginContainer = MarginContainer.new()
		r_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r_pad.add_theme_constant_override("margin_left", 14)
		r_pad.add_theme_constant_override("margin_right", 14)
		r_pad.add_theme_constant_override("margin_top", 12)
		r_pad.add_theme_constant_override("margin_bottom", 12)
		r_scroll.add_child(r_pad)
		r_pad.add_child(rv)
	else:
		var r_pad2: MarginContainer = MarginContainer.new()
		r_pad2.custom_minimum_size = Vector2(768.0, 816.0)
		r_pad2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r_pad2.add_theme_constant_override("margin_left", 14)
		r_pad2.add_theme_constant_override("margin_right", 14)
		r_pad2.add_theme_constant_override("margin_top", 12)
		r_pad2.add_theme_constant_override("margin_bottom", 12)
		cols.add_child(r_pad2)
		r_pad2.add_child(rv)

	return {"left": lv, "right": rv}


func _make_xuan_slip_button(txt: String, is_selected: bool) -> Button:
	var b: Button = Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(118.0, 36.0)
	if is_selected:
		var sb_act: StyleBox = UIThemeBuilder.make_ebony_button_style(true, 14.0, 6.0)
		b.add_theme_stylebox_override("normal", sb_act)
		b.add_theme_stylebox_override("hover", sb_act)
		b.add_theme_stylebox_override("pressed", sb_act)
		b.add_theme_stylebox_override("disabled", sb_act)
		b.add_theme_color_override("font_color", UIThemeBuilder.COL_GILT_BRIGHT)
		b.add_theme_color_override("font_hover_color", UIThemeBuilder.COL_GILT_BRIGHT)
		b.add_theme_color_override("font_disabled_color", UIThemeBuilder.COL_GILT_BRIGHT)
		b.add_theme_constant_override("outline_size", 2)
		b.add_theme_color_override("font_outline_color", Color("#120E0B"))
	else:
		var sb_n: StyleBoxFlat = StyleBoxFlat.new()
		sb_n.bg_color = Color("#DFD4BE")
		sb_n.border_color = Color("#876D4B")
		sb_n.set_border_width_all(1)
		sb_n.border_width_bottom = 2
		sb_n.set_corner_radius_all(4)
		sb_n.content_margin_left = 12.0
		sb_n.content_margin_right = 12.0
		sb_n.content_margin_top = 5.0
		sb_n.content_margin_bottom = 5.0
		sb_n.shadow_color = Color(0.14, 0.10, 0.06, 0.18)
		sb_n.shadow_size = 3
		var sb_h: StyleBoxFlat = sb_n.duplicate() as StyleBoxFlat
		sb_h.bg_color = Color("#ECE2CE")
		sb_h.border_color = Color("#B58942")
		sb_h.set_border_width_all(2)
		var sb_d: StyleBoxFlat = sb_n.duplicate() as StyleBoxFlat
		sb_d.bg_color = Color("#CFC4B0")
		b.add_theme_stylebox_override("normal", sb_n)
		b.add_theme_stylebox_override("hover", sb_h)
		b.add_theme_stylebox_override("pressed", sb_h)
		b.add_theme_stylebox_override("disabled", sb_d)
		b.add_theme_color_override("font_color", Color("#261E18"))
		b.add_theme_color_override("font_hover_color", Color("#5C2618"))
		b.add_theme_color_override("font_disabled_color", Color("#5B4E3F"))
	b.add_theme_font_size_override("font_size", 16)
	return b


func _make_bronze_action_button(txt: String, min_sz: Vector2) -> Button:
	var b: Button = Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_sz
	if min_sz.x >= 112.0:
		var sb_n: StyleBox = UIThemeBuilder.make_ebony_button_style(false, 30.0, 6.0)
		var sb_h: StyleBox = UIThemeBuilder.make_ebony_button_style(true, 30.0, 6.0)
		var sb_p: StyleBox = UIThemeBuilder.make_jade_primary_button_style(false, 30.0, 7.0)
		var sb_d: StyleBox = UIThemeBuilder.make_ebony_button_style(false, 30.0, 6.0)
		if sb_d is StyleBoxTexture:
			(sb_d as StyleBoxTexture).modulate_color = Color(0.58, 0.56, 0.54, 0.72)
		b.add_theme_stylebox_override("normal", sb_n)
		b.add_theme_stylebox_override("hover", sb_h)
		b.add_theme_stylebox_override("pressed", sb_p)
		b.add_theme_stylebox_override("disabled", sb_d)
	else:
		var cpad: float = 10.0 if min_sz.x >= 68.0 else 6.0
		var sb_cn: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color("#221C18"), UIThemeBuilder.COL_BRONZE_DIM, 2, 4)
		sb_cn.content_margin_left = cpad
		sb_cn.content_margin_right = cpad
		sb_cn.content_margin_top = 4.0
		sb_cn.content_margin_bottom = 4.0
		var sb_ch: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color("#30261E"), UIThemeBuilder.COL_GILT_BRIGHT, 2, 4)
		sb_ch.content_margin_left = cpad
		sb_ch.content_margin_right = cpad
		sb_ch.content_margin_top = 4.0
		sb_ch.content_margin_bottom = 4.0
		var sb_cd: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color("#36312C"), Color("#6C5F4E"), 1, 4)
		sb_cd.content_margin_left = cpad
		sb_cd.content_margin_right = cpad
		sb_cd.content_margin_top = 4.0
		sb_cd.content_margin_bottom = 4.0
		b.add_theme_stylebox_override("normal", sb_cn)
		b.add_theme_stylebox_override("hover", sb_ch)
		b.add_theme_stylebox_override("pressed", sb_ch)
		b.add_theme_stylebox_override("disabled", sb_cd)
	b.add_theme_color_override("font_color", Color("#F5EDE0"))
	b.add_theme_color_override("font_hover_color", UIThemeBuilder.COL_GILT_BRIGHT)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color("#9E9484"))
	b.add_theme_constant_override("outline_size", 2)
	b.add_theme_color_override("font_outline_color", Color("#120E0B"))
	b.add_theme_font_size_override("font_size", 17 if txt.length() <= 2 else 16)
	return b


func _dark_label(txt: String, fsize: int, col: Color) -> Label:
	var l: Label = Label.new()
	l.text = txt
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", maxi(UIThemeBuilder.FS_MIN, fsize))
	l.add_theme_color_override("font_color", col)
	return l


func _inline_dark_label(txt: String, fsize: int, col: Color) -> Label:
	var l: Label = Label.new()
	l.text = txt
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", maxi(UIThemeBuilder.FS_MIN, fsize))
	l.add_theme_color_override("font_color", col)
	return l
