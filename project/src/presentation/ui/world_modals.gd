class_name WorldModals
extends Control
## 第三层世界交互模态窗总成（里程碑 D1.5 · 渐进披露排版减负与器物化衍生玩法重构）：
## 1. 青铜蟠龙三足丹鼎（药引投鼎 + 15秒风箱控温/凝丹手印稳脉仪轨 + 开炉丹霞品鉴笺 + 批量速炼）
## 2. 药肆交易与散修小地摊（「坊市购入/行囊寄售」分签减负 + 花梨木八角【掌眼鉴宝圆台】观纹/叩音/催匣三步鉴宝）
## 3. 引灵石碑（左栏同道篝火夜话卡片 + 右栏地脉石碑瞬行）
## 4. 青岚《千里江山》手绘长卷舆图（M 键，朱砂淡墨线索范围圈，零自动寻路）
## 5. 云笈道卷存取（全部/手动/自动分签卡片）与器物音律设置（铜槽翠玉滑块 + 键帽冲突检测改键）
## 6. 第一章通关结卷铭文

signal night_talk_selected(dialogue_id: String)
signal stele_teleport_selected(target_zone: String, spawn_tag: String, stele_id: String)
signal peddler_treasure_bought()
signal save_loaded_reload_zone()
signal return_to_title_requested()
signal modal_closed(kind: String)

var audio_director: AudioDirector = null
var is_standalone_on_title: bool = false

var _backdrop: ColorRect
var _card: PanelContainer
var _card_vbox: VBoxContainer
var _active_kind: String = ""

## 首炼 15 秒丹道仪轨实时状态
var _brew_running: bool = false
var _brew_recipe_id: String = ""
var _brew_elapsed: float = 0.0
var _brew_heat: float = 0.50
var _brew_targets: Array = [0.35, 0.65, 0.40]
var _brew_recorded: Array[float] = []
var _brew_consumed_ings: Array[Dictionary] = []
var _brew_stage_lbl: Label = null
var _brew_target_lbl: Label = null
var _brew_heat_bar: ColorRect = null
var _brew_target_marker: ColorRect = null
var _brew_std_marker: ColorRect = null
var _brew_mudra_btn: Button = null
var _brew_mudra_used_stage: Dictionary = {}
var _brew_mudra_calm_timer: float = 0.0
var _brew_herbs_loaded: Dictionary = {}
var _last_brew_summary: Dictionary = {}
var _cauldron_stage: AlchemyCauldronStage = null
var _brew_phase_badges: Array[PanelContainer] = []
var _brew_phase_labels: Array[Label] = []
var _brew_stage_heat_sum: float = 0.0
var _brew_stage_heat_dt: float = 0.0
var _brew_cancel_confirm_pending: bool = false
var _brew_cancel_confirm_bar: PanelContainer = null
var _modal_tween: Tween = null
var _saved_modal_scrolls: Dictionary = {}

## 商肆/地摊与道卷分签状态
var _shop_mode: String = "buy"
var _save_filter: String = "all"
var _pending_overwrite_slot: int = -1
var _pending_sell_confirm_id: String = ""

## 设置防抖写盘状态
var _settings_save_dirty: bool = false
var _settings_save_debounce: float = 0.0

## 键鼠自定义改键监听状态
var _rebinding_action: String = ""
var _rebind_status_lbl: Label = null
var _rebind_btns: Dictionary = {}
var _rebind_action_cn: Dictionary = {}


class _CauldronForeOverlay extends Control:
	var owner_stage: AlchemyCauldronStage = null

	func _draw() -> void:
		if owner_stage == null:
			return
		owner_stage.draw_foreground_flames(self)


class AlchemyCauldronStage extends Control:
	const STAGE_W: float = 540.0
	const STAGE_H: float = 268.0
	const FLAME_FRAME_W: float = 128.0
	const FLAME_FRAME_H: float = 220.0

	var heat: float = 0.35
	var target_heat: float = 0.35
	var clock: float = 0.0
	var mudra_flash: float = 0.0
	var herb_essences_lit: int = 0
	var is_active_brew: bool = false
	var modals_ref: WorldModals = null

	var _cauldron_tex: TextureRect = null
	var _fore_overlay: _CauldronForeOverlay = null
	var _flame_strip_tex: Texture2D = null

	func _init() -> void:
		custom_minimum_size = Vector2(STAGE_W, STAGE_H)
		size = Vector2(STAGE_W, STAGE_H)
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		clip_contents = true

		if ResourceLoader.exists("res://assets/ui/frames/alchemy_flame_strip.png"):
			_flame_strip_tex = load("res://assets/ui/frames/alchemy_flame_strip.png") as Texture2D

		_cauldron_tex = TextureRect.new()
		_cauldron_tex.position = Vector2.ZERO
		_cauldron_tex.size = Vector2(STAGE_W, STAGE_H)
		_cauldron_tex.custom_minimum_size = Vector2(STAGE_W, STAGE_H)
		_cauldron_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_cauldron_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_cauldron_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if ResourceLoader.exists("res://assets/ui/frames/alchemy_cauldron_stage.png"):
			_cauldron_tex.texture = load("res://assets/ui/frames/alchemy_cauldron_stage.png") as Texture2D
		add_child(_cauldron_tex)

		_fore_overlay = _CauldronForeOverlay.new()
		_fore_overlay.owner_stage = self
		_fore_overlay.position = Vector2.ZERO
		_fore_overlay.size = Vector2(STAGE_W, STAGE_H)
		_fore_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_fore_overlay)

	func trigger_mudra_ripple() -> void:
		mudra_flash = 1.0
		queue_redraw()
		if _fore_overlay != null:
			_fore_overlay.queue_redraw()

	func sync_state(h_val: float, tgt_val: float, dt: float) -> void:
		heat = clampf(h_val, 0.0, 1.0)
		target_heat = clampf(tgt_val, 0.0, 1.0)
		mudra_flash = maxf(0.0, mudra_flash - dt * 1.6)
		if not SaveManager.reduced_motion:
			clock += dt * lerpf(1.0, 2.2, heat)
		if _cauldron_tex != null:
			var cool_tint: Color = Color(0.86, 0.97, 0.94, 1.0)
			var warm_tint: Color = Color(1.0, 0.88, 0.74, 1.0)
			_cauldron_tex.modulate = cool_tint.lerp(warm_tint, heat)
		queue_redraw()
		if _fore_overlay != null:
			_fore_overlay.queue_redraw()

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		if modals_ref != null and modals_ref._brew_running:
			var cur_stg: int = clampi(int(floor(modals_ref._brew_elapsed / 5.0)), 0, 2)
			var tgt: float = float(modals_ref._brew_targets[cur_stg]) if modals_ref._brew_targets.size() > cur_stg else 0.5
			sync_state(modals_ref._brew_heat, tgt, delta)
		elif not is_active_brew:
			sync_state(heat, target_heat, delta * 0.65)

	func _eval_palette(h: float) -> Dictionary:
		if h <= 0.48:
			var t: float = clampf(h / 0.48, 0.0, 1.0)
			return {
				"bg_wash": Color(0.11, 0.25, 0.23, 0.44).lerp(Color(0.32, 0.24, 0.13, 0.50), t),
				"outer": Color("#469282").lerp(Color("#C99642"), t),
				"mid": Color("#7BC0B0").lerp(Color("#DFB868"), t),
				"core": Color("#CCE5DC").lerp(Color("#EAD7A2"), t),
			}
		var t2: float = clampf((h - 0.48) / 0.52, 0.0, 1.0)
		return {
			"bg_wash": Color(0.32, 0.24, 0.13, 0.50).lerp(Color(0.56, 0.19, 0.13, 0.74), t2),
			"outer": Color("#C99642").lerp(Color("#B8442E"), t2),
			"mid": Color("#DFB868").lerp(Color("#DA8642"), t2),
			"core": Color("#EAD7A2").lerp(Color("#ECD294"), t2),
		}

	func _draw() -> void:
		var pal: Dictionary = _eval_palette(heat)
		var c_wash: Color = pal["bg_wash"] as Color
		var c_outer: Color = pal["outer"] as Color
		var c_mid: Color = pal["mid"] as Color

		var box_r: Rect2 = Rect2(4.0, 2.0, STAGE_W - 8.0, STAGE_H - 4.0)
		draw_rect(box_r, Color("#151210"), true)
		draw_rect(box_r, Color("#886A42"), false, 2.0)
		draw_rect(box_r.grow(-5.0), Color(0.68, 0.54, 0.34, 0.38), false, 1.0)

		var cx: float = STAGE_W * 0.5
		var hearth_y: float = 182.0
		var flick: float = 0.0 if SaveManager.reduced_motion else sin(clock * 6.2) * 5.0
		var aura_rx: float = lerpf(88.0, 248.0, heat) + flick
		var aura_ry: float = lerpf(56.0, 150.0, heat) + flick * 0.6

		for ring_i: int in range(4):
			var frac: float = 1.0 - float(ring_i) * 0.21
			var col_a: Color = Color(c_wash.r, c_wash.g, c_wash.b, c_wash.a * (0.36 + float(ring_i) * 0.18))
			draw_set_transform(Vector2(cx, hearth_y - 18.0 * heat), 0.0, Vector2(1.0, aura_ry / maxf(1.0, aura_rx)))
			draw_circle(Vector2.ZERO, aura_rx * frac, col_a)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		draw_set_transform(Vector2(cx, 236.0), 0.0, Vector2(1.0, 0.22))
		draw_circle(Vector2.ZERO, lerpf(82.0, 204.0, heat), Color(c_outer.r, c_outer.g, c_outer.b, lerpf(0.30, 0.68, heat)))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# 鼎腹背后与双耳两侧包抄的宋明工笔文/武火苗
		if _flame_strip_tex != null:
			var f_base: int = 4 if heat >= 0.50 else 0
			var f_anim: int = 0 if SaveManager.reduced_motion else (int(floor(clock * 8.5)) % 4)
			var src_r: Rect2 = Rect2(float((f_base + f_anim) * int(FLAME_FRAME_W)), 0.0, FLAME_FRAME_W, FLAME_FRAME_H)
			var center_w: float = lerpf(98.0, 184.0, heat)
			var center_h: float = lerpf(96.0, 204.0, heat)
			draw_texture_rect_region(
				_flame_strip_tex,
				Rect2(cx - center_w * 0.5, 226.0 - center_h, center_w, center_h),
				src_r,
				Color(1.0, 1.0, 1.0, lerpf(0.78, 0.98, heat))
			)
			if heat > 0.34:
				var side_t: float = clampf((heat - 0.34) / 0.66, 0.0, 1.0)
				var side_w: float = lerpf(58.0, 124.0, side_t)
				var side_h: float = lerpf(68.0, 182.0, side_t)
				var f_anim2: int = 0 if SaveManager.reduced_motion else (int(floor(clock * 8.5 + 2.0)) % 4)
				var src_r2: Rect2 = Rect2(float((f_base + f_anim2) * int(FLAME_FRAME_W)), 0.0, FLAME_FRAME_W, FLAME_FRAME_H)
				for side_s: float in [-1.0, 1.0]:
					var sx: float = cx + side_s * lerpf(74.0, 118.0, side_t) - side_w * 0.5
					draw_texture_rect_region(
						_flame_strip_tex,
						Rect2(sx, 224.0 - side_h, side_w, side_h),
						src_r2,
						Color(c_mid.r, c_mid.g, c_mid.b, 0.88 * side_t)
					)

	func draw_foreground_flames(canvas: Control) -> void:
		var pal: Dictionary = _eval_palette(heat)
		var c_outer: Color = pal["outer"] as Color
		var c_mid: Color = pal["mid"] as Color
		var c_core: Color = pal["core"] as Color
		var cx: float = STAGE_W * 0.5

		# 1. 蟠龙铜鼎炉膛格栅内跃动的炉芯真火（精确对准新工笔铜鼎拱形炉门 y=172, x=cx±28）
		var hearth_glow_r: float = lerpf(16.0, 34.0, heat)
		canvas.draw_circle(Vector2(cx, 166.0), hearth_glow_r, Color(c_outer.r, c_outer.g, c_outer.b, lerpf(0.40, 0.78, heat)))
		var base_y: float = 180.0
		for i: int in range(7):
			var frac: float = (float(i) / 6.0) * 2.0 - 1.0
			var sway: float = 0.0 if SaveManager.reduced_motion else sin(clock * (5.4 + float(i) * 0.65) + float(i) * 1.31) * lerpf(2.5, 8.5, heat)
			var tx: float = cx + frac * 24.0
			var th: float = lerpf(16.0, 52.0, heat) * (1.0 - 0.30 * absf(frac))
			var tw: float = lerpf(5.5, 12.5, heat) * (1.0 - 0.18 * absf(frac))
			var p_out: PackedVector2Array = PackedVector2Array([
				Vector2(tx - tw, base_y),
				Vector2(tx + sway, base_y - th),
				Vector2(tx + tw, base_y),
			])
			canvas.draw_colored_polygon(p_out, Color(c_outer.r, c_outer.g, c_outer.b, 0.84))
			var p_in: PackedVector2Array = PackedVector2Array([
				Vector2(tx - tw * 0.48, base_y),
				Vector2(tx + sway * 0.6, base_y - th * 0.65),
				Vector2(tx + tw * 0.48, base_y),
			])
			canvas.draw_colored_polygon(p_in, Color(c_core.r, c_core.g, c_core.b, 0.90))

		# 2. 已投药引的翠玉灵萃光珠在鼎口上方盘旋入炉
		if herb_essences_lit > 0:
			for h_i: int in range(herb_essences_lit):
				var ang: float = clock * 2.4 + float(h_i) * PI
				var orb_p: Vector2 = Vector2(cx + cos(ang) * 44.0, 56.0 + sin(ang * 1.5) * 8.0)
				canvas.draw_circle(orb_p, 8.5, Color(0.32, 0.74, 0.58, 0.32))
				canvas.draw_circle(orb_p, 4.5, Color("#8CE0C2"))

		# 3. 随火候升腾的金砂火星粒子
		var spark_cnt: int = int(round(lerpf(5.0, 28.0, heat)))
		for s_i: int in range(spark_cnt):
			var seed_a: float = float(s_i) * 1.61803
			var cycle: float = fmod((0.35 if SaveManager.reduced_motion else clock * lerpf(0.35, 0.95, heat)) + seed_a, 1.0)
			var sx: float = cx + sin(seed_a * 4.3) * lerpf(42.0, 138.0, heat) + sin(cycle * TAU + seed_a) * 10.0
			var sy: float = lerpf(214.0, 18.0, cycle)
			var sr: float = lerpf(3.2, 1.2, cycle) * lerpf(0.8, 1.35, heat)
			var sa: float = sin(cycle * PI) * lerpf(0.45, 0.92, heat)
			canvas.draw_circle(Vector2(sx, sy), sr, Color(c_mid.r, c_mid.g, c_mid.b, sa))

		# 4. 鼎盖三叶气孔袅袅丹烟（温区契合 <=0.14 呈翠玉金霞丹香）
		var err: float = absf(heat - target_heat)
		var steam_col: Color = Color(0.48, 0.80, 0.68, 0.50) if err <= 0.14 else (Color(0.82, 0.72, 0.52, 0.38) if err <= 0.34 else Color(0.56, 0.48, 0.44, 0.44))
		for vx: float in [cx - 26.0, cx + 26.0]:
			var pts_s: PackedVector2Array = PackedVector2Array()
			for k: int in range(7):
				var kt: float = float(k) / 6.0
				var wave: float = 0.0 if SaveManager.reduced_motion else sin(clock * 3.1 + kt * 3.4 + vx * 0.05) * (8.0 * kt)
				pts_s.append(Vector2(vx + wave, 42.0 - kt * 36.0))
			canvas.draw_polyline(pts_s, steam_col, 3.0)

		# 5. 【凝丹手印】稳脉道纹波环反馈
		if mudra_flash > 0.01:
			var r_ring: float = lerpf(36.0, 148.0, 1.0 - mudra_flash)
			canvas.draw_arc(Vector2(cx, 128.0), r_ring, 0.0, TAU, 40, Color(0.56, 0.88, 0.74, mudra_flash * 0.85), 3.2, true)
			canvas.draw_arc(Vector2(cx, 128.0), r_ring * 0.72, 0.0, TAU, 32, Color(0.92, 0.78, 0.44, mudra_flash * 0.70), 2.0, true)


class _CurioAppraisalCanvas extends Control:
	var tray_tex: Texture2D = null
	var item_tex: Texture2D = null
	var active_step: int = 0 # 0=初置, 1=观纹, 2=叩音, 3=催匣共鸣
	var is_resonant: bool = false
	var anim_clock: float = 0.0

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		if not SaveManager.reduced_motion and active_step > 0:
			anim_clock += delta
			queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		if tray_tex != null:
			draw_texture_rect(tray_tex, Rect2(c - Vector2(112.0, 112.0), Vector2(224.0, 224.0)), false)
		else:
			draw_circle(c, 98.0, Color("#1A2420"))
			draw_arc(c, 98.0, 0.0, TAU, 36, UIThemeBuilder.COL_BRONZE_GOLD, 3.0, true)

		# 鉴宝动态视觉波纹（观纹放大镜弧 / 叩击声波环 / 剑匣金翠灵韵）
		var pulse: float = 0.5 + 0.5 * sin(anim_clock * 3.8)
		if active_step == 1:
			draw_arc(c, 54.0, anim_clock * 1.2, anim_clock * 1.2 + PI * 1.35, 28, Color(0.86, 0.72, 0.44, 0.84), 2.4, true)
			draw_arc(c, 64.0, -anim_clock * 0.9, -anim_clock * 0.9 + PI * 0.85, 22, Color(0.68, 0.84, 0.76, 0.56), 1.6, true)
		elif active_step == 2:
			for w_i: int in range(3):
				var wf: float = fmod(anim_clock * 0.85 + float(w_i) * 0.33, 1.0)
				var wr: float = lerpf(34.0, 74.0, wf)
				var wa: float = (1.0 - wf) * (0.80 if is_resonant else 0.44)
				var wcol: Color = Color(0.84, 0.72, 0.46, wa) if is_resonant else Color(0.62, 0.58, 0.52, wa)
				draw_arc(c, wr, 0.0, TAU, 32, wcol, 2.0, true)
		elif active_step == 3:
			if is_resonant:
				draw_circle(c, 52.0 + pulse * 5.0, Color(0.32, 0.74, 0.58, 0.28 + pulse * 0.12))
				draw_arc(c, 58.0, 0.0, TAU, 36, Color(0.92, 0.78, 0.42, 0.92), 2.5, true)
				draw_arc(c, 68.0, anim_clock * 1.5, anim_clock * 1.5 + TAU * 0.75, 32, Color(0.52, 0.88, 0.74, 0.85), 2.0, true)
			else:
				draw_arc(c, 54.0, 0.2, TAU - 0.4, 24, Color(0.52, 0.48, 0.44, 0.45), 1.6, true)

		if item_tex != null:
			# 器物自然卧于翠绒底垫之上（底部柔和椭圆压痕暗影，剔除生硬外贴直角方框）
			draw_set_transform(c + Vector2(0.0, 6.0), 0.0, Vector2(1.0, 0.62))
			draw_circle(Vector2.ZERO, 44.0, Color(0.04, 0.06, 0.05, 0.56))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			var ir: Rect2 = Rect2(c - Vector2(39.0, 39.0), Vector2(78.0, 78.0))
			draw_texture_rect(item_tex, ir, false)


func _ready() -> void:
	UIThemeBuilder.bind_full_rect(self)
	z_index = 25
	visible = false
	theme = UIThemeBuilder.get_global_theme()

	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.05, 0.04, 0.04, 0.82)
	add_child(_backdrop)
	UIThemeBuilder.bind_full_rect(_backdrop)

	var center: CenterContainer = CenterContainer.new()
	add_child(center)
	UIThemeBuilder.bind_full_rect(center)
	center.gui_input.connect(func(ev: InputEvent) -> void:
		if not visible:
			return
		if ev is InputEventMouseButton:
			var mb: InputEventMouseButton = ev as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				if _active_kind == "alchemy_active" or _rebinding_action != "":
					return
				if _card != null and not _card.get_global_rect().has_point(get_global_mouse_position()):
					close_modal()
	)

	_card = PanelContainer.new()
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.custom_minimum_size = Vector2(1220.0, 680.0)
	_card.add_theme_stylebox_override("panel", UIThemeBuilder.make_modal_scroll_box(34.0, 24.0, 34.0, 24.0))
	center.add_child(_card)

	_card_vbox = VBoxContainer.new()
	_card_vbox.add_theme_constant_override("separation", 10)
	_card.add_child(_card_vbox)


func get_active_kind() -> String:
	return _active_kind


func handle_escape() -> void:
	if not visible:
		return
	if _rebinding_action != "":
		_rebinding_action = ""
		InputRouter.rebinding_active = false
		open_settings_modal()
		return
	if _active_kind == "alchemy_active" and _brew_running:
		if not _brew_cancel_confirm_pending:
			_brew_cancel_confirm_pending = true
			if _brew_cancel_confirm_bar != null and is_instance_valid(_brew_cancel_confirm_bar):
				_brew_cancel_confirm_bar.visible = true
			return
	close_modal()


func _collect_modal_scrolls(node: Node, out_list: Array[ScrollContainer]) -> void:
	if node == null:
		return
	if node is ScrollContainer:
		out_list.append(node as ScrollContainer)
	for ch: Node in node.get_children():
		if not ch.is_queued_for_deletion():
			_collect_modal_scrolls(ch, out_list)


func _restore_modal_scrolls(kind: String) -> void:
	if not visible or _active_kind != kind or _card_vbox == null:
		return
	var scrolls: Array[ScrollContainer] = []
	_collect_modal_scrolls(_card_vbox, scrolls)
	var saved_arr: Array = _saved_modal_scrolls.get(kind, []) as Array
	for i: int in range(mini(scrolls.size(), saved_arr.size())):
		scrolls[i].scroll_vertical = int(saved_arr[i])


func _schedule_settings_save() -> void:
	SaveManager._apply_audio_buses()
	_settings_save_dirty = true
	_settings_save_debounce = 0.25


func _flush_settings_save() -> void:
	if _settings_save_dirty:
		_settings_save_dirty = false
		_settings_save_debounce = 0.0
		SaveManager.save_settings()


func _teardown_alchemy_runtime() -> void:
	if _brew_running and not _brew_consumed_ings.is_empty():
		for ing: Dictionary in _brew_consumed_ings:
			CampaignState.add_item(str(ing.get("id", "")), int(ing.get("count", 1)), true)
		_brew_consumed_ings.clear()
		NotifyHub.push_explore_slip("收火退鼎", "炼丹中途收火，已完整退回本炉所投药材。", "loot")
	_brew_running = false
	_brew_stage_heat_sum = 0.0
	_brew_stage_heat_dt = 0.0
	_brew_cancel_confirm_pending = false
	_brew_cancel_confirm_bar = null
	_rebinding_action = ""
	InputRouter.rebinding_active = false
	_rebind_btns.clear()
	_flush_settings_save()
	if _modal_tween != null and _modal_tween.is_valid():
		_modal_tween.kill()
	_modal_tween = null
	_cauldron_stage = null
	_brew_stage_lbl = null
	_brew_target_lbl = null
	_brew_heat_bar = null
	_brew_target_marker = null
	_brew_std_marker = null
	_brew_mudra_btn = null
	_brew_mudra_used_stage.clear()
	_brew_mudra_calm_timer = 0.0
	_brew_phase_badges.clear()
	_brew_phase_labels.clear()


func close_modal() -> void:
	_teardown_alchemy_runtime()
	if not visible:
		return
	var closed_kind: String = _active_kind
	var vp: Viewport = get_viewport()
	if vp != null:
		var f_owner: Control = vp.gui_get_focus_owner()
		if f_owner != null and is_instance_valid(f_owner) and is_ancestor_of(f_owner):
			f_owner.release_focus()
	for ch: Node in _card_vbox.get_children():
		ch.queue_free()
	visible = false
	_active_kind = ""
	_pending_overwrite_slot = -1
	_pending_sell_confirm_id = ""
	_saved_modal_scrolls.clear()
	if not is_standalone_on_title:
		InputRouter.set_mode(InputRouter.MODE_WORLD_COMBAT)
	if audio_director != null:
		audio_director.play_sfx("sfx_ui_jade_click", AudioDirector.TIER_B, true)
	modal_closed.emit(closed_kind)


func _open_base(kind: String, min_size: Vector2 = Vector2(1180.0, 720.0)) -> void:
	var preserve_scroll: bool = visible and _active_kind == kind and kind in ["shop", "save_load", "settings"]
	if preserve_scroll:
		var prev_scrolls: Array[ScrollContainer] = []
		_collect_modal_scrolls(_card_vbox, prev_scrolls)
		var vals: Array[int] = []
		for sc: ScrollContainer in prev_scrolls:
			vals.append(sc.scroll_vertical)
		_saved_modal_scrolls[kind] = vals
	else:
		_saved_modal_scrolls.erase(kind)
	_teardown_alchemy_runtime()
	_active_kind = kind
	_card.custom_minimum_size = min_size
	for ch: Node in _card_vbox.get_children():
		ch.queue_free()
	visible = true
	InputRouter.set_mode(InputRouter.MODE_BREW_MINIGAME if kind == "alchemy_active" else InputRouter.MODE_MODAL_MENU)
	if preserve_scroll:
		call_deferred("_restore_modal_scrolls", kind)


func _add_header(title_txt: String) -> void:
	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	_card_vbox.add_child(hb)

	var seal_tag: PanelContainer = PanelContainer.new()
	seal_tag.custom_minimum_size = Vector2(34.0, 34.0)
	var s_sb: StyleBoxFlat = StyleBoxFlat.new()
	s_sb.bg_color = Color("#982E22")
	s_sb.border_color = Color("#E8D6BA")
	s_sb.set_border_width_all(1)
	s_sb.set_corner_radius_all(3)
	seal_tag.add_theme_stylebox_override("panel", s_sb)
	var seal_l: Label = Label.new()
	seal_l.text = "印"
	seal_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	seal_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	seal_l.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	seal_l.add_theme_font_size_override("font_size", 16)
	seal_l.add_theme_color_override("font_color", Color("#F5EDE0"))
	seal_tag.add_child(seal_l)
	hb.add_child(seal_tag)

	var tl: Label = Label.new()
	tl.text = title_txt
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	tl.add_theme_font_size_override("font_size", UIThemeBuilder.FS_HEADER)
	tl.add_theme_color_override("font_color", Color("#4A2818"))
	hb.add_child(tl)

	var cb: Button = Button.new()
	cb.text = tr("UI_BTN_CLOSE")
	cb.focus_mode = Control.FOCUS_NONE
	cb.pressed.connect(handle_escape if _active_kind == "alchemy_active" else close_modal)
	hb.add_child(cb)

	var rule_line: ColorRect = ColorRect.new()
	rule_line.custom_minimum_size = Vector2(0.0, 2.0)
	rule_line.color = Color(0.46, 0.35, 0.22, 0.55)
	rule_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_vbox.add_child(rule_line)


func _make_mode_tab_btn(txt: String, is_active: bool) -> Button:
	var b: Button = Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(188.0, 40.0)
	var sb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(
		Color("#2B2118") if is_active else Color("#C8B99E"),
		UIThemeBuilder.COL_BRONZE_GOLD if is_active else Color("#7E6849"),
		2 if is_active else 1, 4
	)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_color_override("font_color", UIThemeBuilder.COL_GILT_BRIGHT if is_active else UIThemeBuilder.COL_INK_DARK)
	b.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	b.add_theme_font_size_override("font_size", 17)
	return b


## ==================== 1. 济世药庐青铜丹炉（投药入鼎 · 15s风箱控温/凝印稳脉 · 开炉品鉴 · 速炼） ====================
func open_alchemy_furnace(selected_rid: String = "") -> void:
	_open_base("alchemy", Vector2(1196.0, 716.0))
	_add_header("【济世药庐 · 青铜蟠龙丹鼎】丹方投药与文武火候仪轨")

	if selected_rid == "" and not CampaignState.unlocked_recipes.is_empty():
		selected_rid = CampaignState.unlocked_recipes[0]
	_brew_recipe_id = selected_rid

	# 顶部横向竹简丹方签条（一眼切换丹方，绝不纵向挤占炉台空间）
	var recipe_bar: HBoxContainer = HBoxContainer.new()
	recipe_bar.add_theme_constant_override("separation", 10)
	_card_vbox.add_child(recipe_bar)
	recipe_bar.add_child(_inline_lbl("◆ 丹方谱：", 18, Color("#5A3320")))

	for rid: String in CampaignState.unlocked_recipes:
		var rdef_tab: Dictionary = DataDB.get_recipe(rid)
		var qb: bool = CampaignState.quick_brew_recipes.has(rid)
		var r_btn: Button = _make_mode_tab_btn(
			"%s%s%s" % ["★ " if rid == selected_rid else "", DataDB.loc(str(rdef_tab.get("name_key", rid))), " [已通速炼]" if qb else ""],
			rid == selected_rid
		)
		r_btn.pressed.connect(func() -> void:
			_last_brew_summary.clear()
			open_alchemy_furnace(rid)
		)
		recipe_bar.add_child(r_btn)

	var cols: HBoxContainer = HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 18)
	_card_vbox.add_child(cols)

	# 左栏：青铜蟠龙三足鼎舞台 + 器物化【药引投鼎槽】
	var left_v: VBoxContainer = VBoxContainer.new()
	left_v.custom_minimum_size = Vector2(548.0, 540.0)
	left_v.add_theme_constant_override("separation", 10)
	cols.add_child(left_v)

	var preview_cauldron: AlchemyCauldronStage = AlchemyCauldronStage.new()
	preview_cauldron.is_active_brew = false
	var loaded_cnt: int = int(_brew_herbs_loaded.get(selected_rid, 0))
	preview_cauldron.herb_essences_lit = loaded_cnt
	preview_cauldron.sync_state(0.28 + float(loaded_cnt) * 0.08, 0.35, 0.0)
	left_v.add_child(preview_cauldron)

	var rdef_cur: Dictionary = DataDB.get_recipe(selected_rid)
	if rdef_cur.is_empty():
		return

	# 器物化【药引投鼎台】（点击灵草槽或【投药入鼎】可见灵萃飞旋入炉，告别枯燥项目符号列表！）
	var mortar_card: PanelContainer = PanelContainer.new()
	var mortar_sb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.14, 0.12, 0.11, 0.96), UIThemeBuilder.COL_BRONZE_DIM, 2, 6)
	mortar_sb.content_margin_left = 14.0
	mortar_sb.content_margin_right = 14.0
	mortar_sb.content_margin_top = 10.0
	mortar_sb.content_margin_bottom = 10.0
	mortar_card.add_theme_stylebox_override("panel", mortar_sb)
	left_v.add_child(mortar_card)

	var mortar_vb: VBoxContainer = VBoxContainer.new()
	mortar_vb.add_theme_constant_override("separation", 8)
	mortar_card.add_child(mortar_vb)

	var mortar_top: HBoxContainer = HBoxContainer.new()
	mortar_top.alignment = BoxContainer.ALIGNMENT_CENTER
	mortar_top.add_theme_constant_override("separation", 14)
	mortar_vb.add_child(mortar_top)

	var max_craftable: int = 99
	var ings_arr: Array = rdef_cur.get("ingredients", []) as Array
	for idx_i: int in range(ings_arr.size()):
		var raw_ing: Variant = ings_arr[idx_i]
		if not (raw_ing is Dictionary):
			continue
		var ing: Dictionary = raw_ing as Dictionary
		var mid: String = str(ing.get("item_id", ""))
		var need: int = maxi(1, int(ing.get("count", 1)))
		var have: int = CampaignState.get_item_count(mid)
		max_craftable = mini(max_craftable, int(floor(float(have) / float(need))))
		var mdef: Dictionary = DataDB.get_any_item_or_equip(mid)
		var is_lit: bool = (loaded_cnt > idx_i and have >= need)

		var chip: PanelContainer = PanelContainer.new()
		chip.custom_minimum_size = Vector2(246.0, 68.0)
		var csb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(
			Color(0.12, 0.19, 0.16, 0.98) if is_lit else Color(0.17, 0.15, 0.13, 0.96),
			Color("#68C8A6") if is_lit else (UIThemeBuilder.COL_BRONZE_GOLD if have >= need else Color("#A64B3A")),
			2 if is_lit else 1, 5
		)
		csb.content_margin_left = 8.0
		csb.content_margin_right = 10.0
		csb.content_margin_top = 6.0
		csb.content_margin_bottom = 6.0
		chip.add_theme_stylebox_override("panel", csb)
		chip.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and have >= need:
				_brew_herbs_loaded[selected_rid] = mini(ings_arr.size(), maxi(loaded_cnt, idx_i + 1))
				if audio_director != null:
					audio_director.play_sfx("sfx_ui_jade_click", AudioDirector.TIER_B, true)
				open_alchemy_furnace(selected_rid)
		)
		mortar_top.add_child(chip)

		var chb: HBoxContainer = HBoxContainer.new()
		chb.mouse_filter = Control.MOUSE_FILTER_PASS
		chb.add_theme_constant_override("separation", 10)
		chip.add_child(chb)
		chb.add_child(_make_icon_slot(str(mdef.get("icon", "")), 52.0))

		var cvb: VBoxContainer = VBoxContainer.new()
		cvb.alignment = BoxContainer.ALIGNMENT_CENTER
		cvb.add_theme_constant_override("separation", 2)
		chb.add_child(cvb)

		var role_tag: String = "君药" if idx_i == 0 else "臣佐"
		var m_title: Label = Label.new()
		m_title.text = "%s · %s" % [role_tag, DataDB.loc(str(mdef.get("name_key", mid)))]
		m_title.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
		m_title.add_theme_font_size_override("font_size", 16)
		m_title.add_theme_color_override("font_color", UIThemeBuilder.COL_XUAN_WARM)
		cvb.add_child(m_title)

		var cnt_lbl: Label = Label.new()
		cnt_lbl.text = ("✓ 已投鼎 (%d/%d)" if is_lit else "存量 %d / 需 %d（点此入鼎）") % [have, need]
		cnt_lbl.add_theme_font_size_override("font_size", 16)
		cnt_lbl.add_theme_color_override("font_color", Color("#8EE0C0") if have >= need else Color("#E68B74"))
		cvb.add_child(cnt_lbl)

	var burnt_cnt: int = CampaignState.get_item_count("item_burnt_pill")
	if burnt_cnt > 0:
		var burnt_tip: Label = _ink_lbl("❖ 行囊存有【焦黑废丹】×%d，按 B 置入【断玉剑匣】蕴灵 3 战可化无瑕极品。" % burnt_cnt, 16, Color("#9EE0C4"))
		burnt_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mortar_vb.add_child(burnt_tip)

	# 右栏：开炉品鉴笺（刚出丹时置顶展示）+ 成丹图鉴卡 + 三候火谱牌 + 起火/速炼操作台
	var right_box: PanelContainer = PanelContainer.new()
	right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rb_sb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.13, 0.12, 0.11, 0.96), UIThemeBuilder.COL_BRONZE_GOLD, 2, 6)
	rb_sb.content_margin_left = 18.0
	rb_sb.content_margin_right = 18.0
	rb_sb.content_margin_top = 14.0
	rb_sb.content_margin_bottom = 14.0
	right_box.add_theme_stylebox_override("panel", rb_sb)
	cols.add_child(right_box)

	var rv: VBoxContainer = VBoxContainer.new()
	rv.add_theme_constant_override("separation", 12)
	right_box.add_child(rv)

	# 若刚完成一次开炉控火，醒目展示【开炉丹霞 · 品鉴笺】结算仪式！
	if str(_last_brew_summary.get("recipe_id", "")) == selected_rid:
		var q_str: String = str(_last_brew_summary.get("quality", "standard"))
		var out_item: String = str(_last_brew_summary.get("output_item_id", ""))
		var out_def_res: Dictionary = DataDB.get_any_item_or_equip(out_item)
		var res_banner: PanelContainer = PanelContainer.new()
		var rcol: Color = Color("#68D8B2") if q_str == "flawless" else (UIThemeBuilder.COL_BRONZE_GOLD if q_str == "standard" else Color("#C85A46"))
		var rbg: Color = Color(0.10, 0.20, 0.17, 0.98) if q_str == "flawless" else (Color(0.18, 0.15, 0.11, 0.98) if q_str == "standard" else Color(0.20, 0.11, 0.10, 0.98))
		var rsb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(rbg, rcol, 2, 6)
		rsb.content_margin_left = 12.0
		rsb.content_margin_right = 12.0
		rsb.content_margin_top = 8.0
		rsb.content_margin_bottom = 8.0
		res_banner.add_theme_stylebox_override("panel", rsb)
		rv.add_child(res_banner)

		var rhb_res: HBoxContainer = HBoxContainer.new()
		rhb_res.add_theme_constant_override("separation", 12)
		res_banner.add_child(rhb_res)

		var res_ico_path: String = "res://assets/ui/icons/ui_flawless_lotus_pill.png" if q_str == "flawless" else str(out_def_res.get("icon", ""))
		rhb_res.add_child(_make_icon_slot(res_ico_path, 56.0))

		var rvb_res: VBoxContainer = VBoxContainer.new()
		rvb_res.add_theme_constant_override("separation", 2)
		rhb_res.add_child(rvb_res)

		var stamp_title: String = "【开炉丹霞 · 无瑕丹纹天成！】" if q_str == "flawless" else ("【开炉成丹 · 药力稳固】" if q_str == "standard" else "【火燥偏焦 · 结成废丹】")
		var out_cnt: int = maxi(1, int(_last_brew_summary.get("count", 1)))
		var st_l: Label = Label.new()
		st_l.text = "%s 获【%s】×%d" % [stamp_title, DataDB.loc(str(out_def_res.get("name_key", out_item))), out_cnt]
		st_l.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
		st_l.add_theme_font_size_override("font_size", 17)
		st_l.add_theme_color_override("font_color", rcol)
		rvb_res.add_child(st_l)

		var err_pct: int = int(round(float(_last_brew_summary.get("avg_error", 0.0)) * 100.0))
		var sub_res: Label = Label.new()
		sub_res.text = "三候均差 %d%% · %s" % [
			err_pct,
			"已永久点亮下方【一键完美速炼】！" if q_str == "flawless" else ("差值 ≤14% 即可凝练无瑕极品" if q_str == "standard" else "可按 B 投入【断玉剑匣】化腐朽为无瑕丹")
		]
		sub_res.add_theme_font_size_override("font_size", 16)
		sub_res.add_theme_color_override("font_color", UIThemeBuilder.COL_XUAN_WARM)
		rvb_res.add_child(sub_res)

	# 成丹预览头卡
	var flaw_id: String = str(rdef_cur.get("flawless_item_id", rdef_cur.get("output_item_id", "")))
	var flaw_def: Dictionary = DataDB.get_any_item_or_equip(flaw_id)
	var pill_hdr: HBoxContainer = HBoxContainer.new()
	pill_hdr.add_theme_constant_override("separation", 14)
	rv.add_child(pill_hdr)
	pill_hdr.add_child(_make_icon_slot(str(flaw_def.get("icon", "")), 64.0))

	var ptitle_vb: VBoxContainer = VBoxContainer.new()
	ptitle_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ptitle_vb.add_theme_constant_override("separation", 4)
	pill_hdr.add_child(ptitle_vb)

	var rtitle: Label = Label.new()
	rtitle.text = "【%s】" % DataDB.loc(str(rdef_cur.get("name_key", selected_rid)))
	rtitle.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	rtitle.add_theme_font_size_override("font_size", 22)
	rtitle.add_theme_color_override("font_color", UIThemeBuilder.COL_BRONZE_GOLD)
	ptitle_vb.add_child(rtitle)

	var rdesc: Label = Label.new()
	rdesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rdesc.text = DataDB.loc(str(rdef_cur.get("desc_key", "")))
	rdesc.add_theme_font_size_override("font_size", 16)
	rdesc.add_theme_color_override("font_color", UIThemeBuilder.COL_XUAN_PAPER)
	ptitle_vb.add_child(rdesc)

	# 器物化三候火谱牌（替代生硬长串箭头文字）
	var f_targets: Array = rdef_cur.get("fire_targets", [0.35, 0.65, 0.40]) as Array
	if f_targets.size() >= 3:
		var f_row: HBoxContainer = HBoxContainer.new()
		f_row.add_theme_constant_override("separation", 8)
		rv.add_child(f_row)
		var stg_short: Array[String] = ["壹候·融草", "贰候·化液", "叁候·收丹"]
		for fi: int in range(3):
			var fv: float = float(f_targets[fi])
			var f_chip: PanelContainer = PanelContainer.new()
			f_chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var fcol: Color = Color("#58B49B") if fv <= 0.45 else Color("#D88448")
			var fsb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.16, 0.14, 0.12, 0.96), fcol, 1, 4)
			fsb.content_margin_left = 8.0
			fsb.content_margin_right = 8.0
			fsb.content_margin_top = 6.0
			fsb.content_margin_bottom = 6.0
			f_chip.add_theme_stylebox_override("panel", fsb)
			f_row.add_child(f_chip)
			var fl: Label = Label.new()
			fl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			fl.text = "%s\n%s %d%%" % [stg_short[fi], "文火" if fv <= 0.48 else "武火", int(round(fv * 100.0))]
			fl.add_theme_font_size_override("font_size", 16)
			fl.add_theme_color_override("font_color", fcol)
			f_chip.add_child(fl)

	var guide_lbl: Label = _ink_lbl("仪轨秘要：开炉后以风箱控火契合三候温区，每候可施 1 次【凝丹手印 (E)】瞬间稳脉平抑燥火。", 16, Color("#A8D8C4"))
	rv.add_child(guide_lbl)

	var start_fire_btn: Button = Button.new()
	start_fire_btn.custom_minimum_size = Vector2(0.0, 48.0)
	start_fire_btn.text = "起火开炉 · 15秒丹道控火仪轨"
	start_fire_btn.focus_mode = Control.FOCUS_NONE
	UIThemeBuilder.apply_jade_primary_button(start_fire_btn, 22.0, 10.0)
	start_fire_btn.disabled = max_craftable <= 0
	start_fire_btn.pressed.connect(func() -> void: _start_15s_fire_minigame(selected_rid))
	rv.add_child(start_fire_btn)

	if CampaignState.quick_brew_recipes.has(selected_rid):
		var qb_card: PanelContainer = PanelContainer.new()
		var qbsb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.11, 0.18, 0.15, 0.96), UIThemeBuilder.COL_JADE_GREEN, 1, 5)
		qbsb.content_margin_left = 12.0
		qbsb.content_margin_right = 12.0
		qbsb.content_margin_top = 10.0
		qbsb.content_margin_bottom = 10.0
		qb_card.add_theme_stylebox_override("panel", qbsb)
		rv.add_child(qb_card)

		var qb_box: HBoxContainer = HBoxContainer.new()
		qb_box.add_theme_constant_override("separation", 12)
		qb_card.add_child(qb_box)

		var slider: HSlider = HSlider.new()
		slider.focus_mode = Control.FOCUS_NONE
		slider.min_value = 1.0
		slider.max_value = float(maxi(1, max_craftable))
		slider.step = 1.0
		slider.value = 1.0
		slider.custom_minimum_size = Vector2(180.0, 34.0)
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		qb_box.add_child(slider)

		var qb_btn: Button = Button.new()
		qb_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qb_btn.text = "一键完美速炼 ×1 枚无瑕极品"
		qb_btn.focus_mode = Control.FOCUS_NONE
		UIThemeBuilder.apply_jade_primary_button(qb_btn, 18.0, 8.0)
		qb_btn.disabled = max_craftable <= 0
		slider.value_changed.connect(func(val: float) -> void:
			qb_btn.text = "一键完美速炼 ×%d 枚无瑕极品" % int(val)
		)
		qb_btn.pressed.connect(func() -> void:
			var batch: int = clampi(int(slider.value), 1, max_craftable)
			for _k: int in range(batch):
				_consume_recipe_ingredients(rdef_cur)
			var out_flaw: String = str(rdef_cur.get("flawless_item_id", ""))
			CampaignState.add_item(out_flaw, batch, false)
			_last_brew_summary = {
				"recipe_id": selected_rid,
				"quality": "flawless",
				"output_item_id": out_flaw,
				"count": batch,
				"avg_error": 0.0,
			}
			if audio_director != null:
				audio_director.play_sfx("sfx_alchemy_success", AudioDirector.TIER_A, true)
			open_alchemy_furnace(selected_rid)
		)
		qb_box.add_child(qb_btn)


func _start_15s_fire_minigame(recipe_id: String) -> void:
	var rdef: Dictionary = DataDB.get_recipe(recipe_id)
	if not _consume_recipe_ingredients(rdef):
		return
	_open_base("alchemy_active", Vector2(1080.0, 696.0))
	_brew_consumed_ings.clear()
	for raw_ing: Variant in (rdef.get("ingredients", []) as Array):
		if raw_ing is Dictionary:
			var ing_d: Dictionary = raw_ing as Dictionary
			_brew_consumed_ings.append({"id": str(ing_d.get("item_id", "")), "count": int(ing_d.get("count", 1))})
	_add_header("【丹鼎行火中】A/D、滚轮或点按控温尺调火 · 按 E 施【凝丹手印】稳脉凝纹！")

	_brew_recipe_id = recipe_id
	_brew_targets = (rdef.get("fire_targets", [0.35, 0.65, 0.40]) as Array).duplicate()
	_brew_recorded.clear()
	_brew_mudra_used_stage.clear()
	_brew_mudra_calm_timer = 0.0
	_brew_stage_heat_sum = 0.0
	_brew_stage_heat_dt = 0.0
	_brew_cancel_confirm_pending = false
	_brew_elapsed = 0.0
	_brew_heat = 0.50
	_brew_running = true

	# 0.5 中途收火二次确认提示条（首次按 Esc 或点关闭时浮现，防误操作断炉）
	_brew_cancel_confirm_bar = PanelContainer.new()
	_brew_cancel_confirm_bar.visible = false
	var ccb_sb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.24, 0.11, 0.09, 0.96), UIThemeBuilder.COL_CINNABAR_RED, 2, 5)
	ccb_sb.content_margin_left = 14.0
	ccb_sb.content_margin_right = 14.0
	ccb_sb.content_margin_top = 6.0
	ccb_sb.content_margin_bottom = 6.0
	_brew_cancel_confirm_bar.add_theme_stylebox_override("panel", ccb_sb)
	_card_vbox.add_child(_brew_cancel_confirm_bar)

	var ccb_hb: HBoxContainer = HBoxContainer.new()
	ccb_hb.add_theme_constant_override("separation", 12)
	_brew_cancel_confirm_bar.add_child(ccb_hb)
	var ccb_lbl: Label = _ink_lbl("◆ 炉火未毕：再按一次 Esc 或点击【确认收火】退鼎并全额退还药材", 16, UIThemeBuilder.COL_XUAN_WARM)
	ccb_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ccb_hb.add_child(ccb_lbl)
	var ccb_yes: Button = Button.new()
	ccb_yes.text = "确认收火"
	ccb_yes.focus_mode = Control.FOCUS_NONE
	ccb_yes.pressed.connect(close_modal)
	ccb_hb.add_child(ccb_yes)
	var ccb_no: Button = Button.new()
	ccb_no.text = "继续炼丹"
	ccb_no.focus_mode = Control.FOCUS_NONE
	ccb_no.pressed.connect(func() -> void:
		_brew_cancel_confirm_pending = false
		if _brew_cancel_confirm_bar != null:
			_brew_cancel_confirm_bar.visible = false
	)
	ccb_hb.add_child(ccb_no)

	# 1. 三候朱砂印鉴火候牌（高度 46px < 110px，不干扰 find_alchemy_cauldron_rect）
	var phase_hb: HBoxContainer = HBoxContainer.new()
	phase_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	phase_hb.add_theme_constant_override("separation", 14)
	_card_vbox.add_child(phase_hb)

	var seal_tex: Texture2D = null
	if ResourceLoader.exists("res://assets/ui/icons/casket_seal_phase.png"):
		seal_tex = load("res://assets/ui/icons/casket_seal_phase.png") as Texture2D

	var phase_titles: Array[String] = ["第一候 · 文火融草", "第二候 · 催灵化液", "第三候 · 武收丹纹"]
	for p_idx: int in range(3):
		var pcard: PanelContainer = PanelContainer.new()
		pcard.custom_minimum_size = Vector2(284.0, 46.0)
		pcard.add_theme_stylebox_override("panel", UIThemeBuilder.make_ebony_box(
			Color(0.15, 0.13, 0.11, 0.96),
			UIThemeBuilder.COL_BRONZE_GOLD if p_idx == 0 else UIThemeBuilder.COL_BRONZE_DIM,
			2 if p_idx == 0 else 1, 5
		))
		phase_hb.add_child(pcard)
		_brew_phase_badges.append(pcard)

		var phb_in: HBoxContainer = HBoxContainer.new()
		phb_in.alignment = BoxContainer.ALIGNMENT_CENTER
		phb_in.add_theme_constant_override("separation", 8)
		pcard.add_child(phb_in)

		if seal_tex != null:
			var s_icon: TextureRect = TextureRect.new()
			s_icon.custom_minimum_size = Vector2(26.0, 26.0)
			s_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			s_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			s_icon.texture = seal_tex
			phb_in.add_child(s_icon)

		var tgt_pct: int = int(round(float(_brew_targets[p_idx]) * 100.0)) if _brew_targets.size() > p_idx else 50
		var plbl: Label = Label.new()
		plbl.text = "%s (%d%%)" % [phase_titles[p_idx], tgt_pct]
		plbl.add_theme_font_size_override("font_size", 16)
		plbl.add_theme_color_override("font_color", UIThemeBuilder.COL_BRONZE_GOLD if p_idx == 0 else UIThemeBuilder.COL_XUAN_WARM)
		phb_in.add_child(plbl)
		_brew_phase_labels.append(plbl)

	# 2. 宋明工笔青铜蟠龙三足鼎舞台（540x268，唯一 >=110px 视觉舞台节点）
	_cauldron_stage = AlchemyCauldronStage.new()
	_cauldron_stage.is_active_brew = true
	_cauldron_stage.herb_essences_lit = 2
	_cauldron_stage.modals_ref = self
	_cauldron_stage.sync_state(_brew_heat, float(_brew_targets[0]), 0.0)
	_card_vbox.add_child(_cauldron_stage)

	# 3. 实时火候与温区状态题签
	_brew_stage_lbl = Label.new()
	_brew_stage_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_brew_stage_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brew_stage_lbl.text = "第一候 · 文火融草（0.0s / 15.0s）"
	_brew_stage_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	_brew_stage_lbl.add_theme_font_size_override("font_size", 20)
	_brew_stage_lbl.add_theme_color_override("font_color", Color("#5A3320"))
	_card_vbox.add_child(_brew_stage_lbl)

	_brew_target_lbl = Label.new()
	_brew_target_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_brew_target_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brew_target_lbl.text = "当前炉温 50%  ·  理想翠玉丹心区 32%（点击火尺左右鼓风/敛火）"
	_brew_target_lbl.add_theme_font_size_override("font_size", 17)
	_brew_target_lbl.add_theme_color_override("font_color", Color("#23483E"))
	_card_vbox.add_child(_brew_target_lbl)

	# 4. 雕花乌木鎏金风箱控温尺（860x54 < 110px，支持点击火标左右风箱推力与平稳滑调，杜绝瞬移作弊！）
	var gauge_wrap: Control = Control.new()
	gauge_wrap.custom_minimum_size = Vector2(860.0, 54.0)
	gauge_wrap.size = Vector2(860.0, 54.0)
	gauge_wrap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	gauge_wrap.gui_input.connect(func(ev: InputEvent) -> void:
		if not _brew_running:
			return
		if ev is InputEventMouseButton:
			var mb: InputEventMouseButton = ev as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				var click_ratio: float = clampf(mb.position.x / 860.0, 0.0, 1.0)
				if click_ratio < _brew_heat - 0.015:
					_adjust_brew_heat(-0.07)
				elif click_ratio > _brew_heat + 0.015:
					_adjust_brew_heat(0.07)
		elif ev is InputEventMouseMotion:
			var mm: InputEventMouseMotion = ev as InputEventMouseMotion
			if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
				var drag_ratio: float = clampf(mm.position.x / 860.0, 0.0, 1.0)
				_brew_heat = move_toward(_brew_heat, drag_ratio, 0.025)
	)
	_card_vbox.add_child(gauge_wrap)

	if ResourceLoader.exists("res://assets/ui/frames/alchemy_fire_gauge_bg.png"):
		var gauge_tex: TextureRect = TextureRect.new()
		gauge_tex.position = Vector2.ZERO
		gauge_tex.size = Vector2(860.0, 54.0)
		gauge_tex.custom_minimum_size = Vector2(860.0, 54.0)
		gauge_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		gauge_tex.stretch_mode = TextureRect.STRETCH_SCALE
		gauge_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gauge_tex.texture = load("res://assets/ui/frames/alchemy_fire_gauge_bg.png") as Texture2D
		gauge_wrap.add_child(gauge_tex)

	# 外圈成丹稳固带 (±34%) 与核心无瑕翠玉温区 (±14%)
	var init_t: float = float(_brew_targets[0])
	_brew_std_marker = ColorRect.new()
	_brew_std_marker.size = Vector2(292.0, 38.0)
	_brew_std_marker.position = Vector2(clampf(init_t * 860.0 - 146.0, 6.0, 562.0), 8.0)
	_brew_std_marker.color = Color(0.84, 0.66, 0.34, 0.22)
	_brew_std_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gauge_wrap.add_child(_brew_std_marker)

	_brew_target_marker = ColorRect.new()
	_brew_target_marker.size = Vector2(124.0, 44.0)
	_brew_target_marker.position = Vector2(clampf(init_t * 860.0 - 62.0, 6.0, 730.0), 5.0)
	_brew_target_marker.color = Color(0.30, 0.76, 0.58, 0.54)
	_brew_target_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gauge_wrap.add_child(_brew_target_marker)

	_brew_heat_bar = ColorRect.new()
	_brew_heat_bar.size = Vector2(14.0, 58.0)
	_brew_heat_bar.position = Vector2(423.0, -2.0)
	_brew_heat_bar.color = UIThemeBuilder.COL_CINNABAR_RED
	_brew_heat_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gauge_wrap.add_child(_brew_heat_bar)

	# 5. 风箱控火与【凝丹手印】互动操作栏
	var ctrl_hb: HBoxContainer = HBoxContainer.new()
	ctrl_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	ctrl_hb.add_theme_constant_override("separation", 20)
	_card_vbox.add_child(ctrl_hb)

	var wen_b: Button = Button.new()
	wen_b.custom_minimum_size = Vector2(204.0, 44.0)
	wen_b.text = "◀ 启阀敛火 (A)"
	wen_b.focus_mode = Control.FOCUS_NONE
	wen_b.pressed.connect(func() -> void: _adjust_brew_heat(-0.08))
	ctrl_hb.add_child(wen_b)

	_brew_mudra_btn = Button.new()
	_brew_mudra_btn.custom_minimum_size = Vector2(286.0, 46.0)
	_brew_mudra_btn.text = "❖ 掐诀凝丹印 · 稳脉归中 (E)"
	_brew_mudra_btn.focus_mode = Control.FOCUS_NONE
	UIThemeBuilder.apply_jade_primary_button(_brew_mudra_btn, 18.0, 8.0)
	UIThemeBuilder.apply_active_seal_disabled_style(_brew_mudra_btn)
	if ResourceLoader.exists("res://assets/ui/icons/ui_alchemy_mudra_seal.png"):
		_brew_mudra_btn.icon = load("res://assets/ui/icons/ui_alchemy_mudra_seal.png") as Texture2D
		_brew_mudra_btn.expand_icon = true
	_brew_mudra_btn.pressed.connect(_cast_brew_stabilize_mudra)
	ctrl_hb.add_child(_brew_mudra_btn)

	var wu_b: Button = Button.new()
	wu_b.custom_minimum_size = Vector2(204.0, 44.0)
	wu_b.text = "鼓风催焰 (D) ▶"
	wu_b.focus_mode = Control.FOCUS_NONE
	wu_b.pressed.connect(func() -> void: _adjust_brew_heat(0.08))
	ctrl_hb.add_child(wu_b)


func _cast_brew_stabilize_mudra() -> void:
	if not _brew_running:
		return
	var cur_stg: int = clampi(int(floor(_brew_elapsed / 5.0)), 0, 2)
	if bool(_brew_mudra_used_stage.get(cur_stg, false)):
		return
	_brew_mudra_used_stage[cur_stg] = true
	_brew_mudra_calm_timer = 2.4
	var tgt: float = float(_brew_targets[cur_stg]) if _brew_targets.size() > cur_stg else 0.5
	_brew_heat = lerpf(_brew_heat, tgt, 0.65)
	if _cauldron_stage != null:
		_cauldron_stage.trigger_mudra_ripple()
		_cauldron_stage.sync_state(_brew_heat, tgt, 0.0)
	if audio_director != null:
		audio_director.play_sfx("sfx_ui_seal_stamp", AudioDirector.TIER_A, true)


func _adjust_brew_heat(delta_h: float) -> void:
	_brew_heat = clampf(_brew_heat + delta_h, 0.0, 1.0)
	if _cauldron_stage != null:
		var cur_stg: int = clampi(int(floor(_brew_elapsed / 5.0)), 0, 2)
		var tgt: float = float(_brew_targets[cur_stg]) if _brew_targets.size() > cur_stg else 0.5
		_cauldron_stage.sync_state(_brew_heat, tgt, 0.0)
	if audio_director != null:
		audio_director.play_sfx("sfx_alchemy_fire", AudioDirector.TIER_B, true)


func _refresh_brew_phase_badges(cur_stage: int) -> void:
	var phase_titles: Array[String] = ["第一候 · 文火融草", "第二候 · 催灵化液", "第三候 · 武收丹纹"]
	for idx: int in range(mini(3, _brew_phase_badges.size())):
		var badge: PanelContainer = _brew_phase_badges[idx]
		var lbl: Label = _brew_phase_labels[idx]
		if not is_instance_valid(badge) or not is_instance_valid(lbl):
			continue
		var tgt_pct: int = int(round(float(_brew_targets[idx]) * 100.0)) if _brew_targets.size() > idx else 50
		var is_cur: bool = (idx == cur_stage)
		badge.add_theme_stylebox_override("panel", UIThemeBuilder.make_ebony_box(
			Color(0.18, 0.15, 0.12, 0.98) if is_cur else Color(0.13, 0.12, 0.11, 0.94),
			UIThemeBuilder.COL_BRONZE_GOLD if is_cur else UIThemeBuilder.COL_BRONZE_DIM,
			2 if is_cur else 1, 5
		))
		if _brew_recorded.size() > idx:
			var err: float = absf(float(_brew_recorded[idx]) - float(_brew_targets[idx]))
			var stamp: String = "【无瑕】" if err <= 0.14 else ("【平稳】" if err <= 0.34 else "【焦偏】")
			var scol: Color = Color("#7FD0B2") if err <= 0.14 else (UIThemeBuilder.COL_BRONZE_GOLD if err <= 0.34 else Color("#D46A56"))
			lbl.text = "%s %s" % [phase_titles[idx], stamp]
			lbl.add_theme_color_override("font_color", scol)
		else:
			lbl.text = "%s (%d%%)" % [phase_titles[idx], tgt_pct]
			lbl.add_theme_color_override("font_color", UIThemeBuilder.COL_BRONZE_GOLD if is_cur else UIThemeBuilder.COL_XUAN_WARM)


func _process(delta: float) -> void:
	if _settings_save_dirty:
		_settings_save_debounce -= delta
		if _settings_save_debounce <= 0.0:
			_flush_settings_save()
	if not visible or not _brew_running:
		return
	# Clamp real engine frame spikes (tab suspend / lag), while allowing deterministic programmatic stepping without magic numbers
	if is_equal_approx(delta, get_process_delta_time()):
		delta = minf(delta, 0.08)

	_brew_mudra_calm_timer = maxf(0.0, _brew_mudra_calm_timer - delta)
	var k_left: Key = int(InputRouter.keybinds.get("move_left", KEY_A)) as Key
	var k_right: Key = int(InputRouter.keybinds.get("move_right", KEY_D)) as Key
	if Input.is_physical_key_pressed(k_left) or Input.is_physical_key_pressed(KEY_LEFT):
		_brew_heat = clampf(_brew_heat - delta * 0.56, 0.0, 1.0)
	if Input.is_physical_key_pressed(k_right) or Input.is_physical_key_pressed(KEY_RIGHT):
		_brew_heat = clampf(_brew_heat + delta * 0.56, 0.0, 1.0)

	# 炉内灵火呼吸涌动（施展凝丹手印后平抑波动）
	var drift_amp: float = 0.03 if _brew_mudra_calm_timer > 0.0 else 0.12
	_brew_heat = clampf(_brew_heat + sin(_brew_elapsed * 2.8) * delta * drift_amp, 0.0, 1.0)
	_brew_stage_heat_sum += _brew_heat * delta
	_brew_stage_heat_dt += delta

	var prev_stage: int = int(floor(_brew_elapsed / 5.0))
	_brew_elapsed += delta
	var cur_stage: int = mini(2, int(floor(_brew_elapsed / 5.0)))

	if cur_stage > prev_stage and _brew_recorded.size() < 3:
		var avg_stage_h: float = (_brew_stage_heat_sum / _brew_stage_heat_dt) if _brew_stage_heat_dt > 0.001 else _brew_heat
		_brew_recorded.append(avg_stage_h)
		_brew_stage_heat_sum = 0.0
		_brew_stage_heat_dt = 0.0
		if audio_director != null:
			audio_director.play_sfx("sfx_alchemy_fire", AudioDirector.TIER_A, true)

	if _brew_elapsed >= 15.0:
		var avg_final_h: float = (_brew_stage_heat_sum / _brew_stage_heat_dt) if _brew_stage_heat_dt > 0.001 else _brew_heat
		while _brew_recorded.size() < 3:
			_brew_recorded.append(avg_final_h)
		_brew_stage_heat_sum = 0.0
		_brew_stage_heat_dt = 0.0
		_brew_running = false
		_finish_15s_fire_minigame()
		return

	var target_v: float = float(_brew_targets[cur_stage])
	var cur_err: float = absf(_brew_heat - target_v)
	var zone_tag: String = "★ 翠玉无瑕区内" if cur_err <= 0.14 else ("· 琥珀成丹区内" if cur_err <= 0.34 else "▲ 偏离温区·谨防焦丹")
	var stage_names: Array[String] = ["第一候 · 文火融草", "第二候 · 催灵化液", "第三候 · 武收丹纹"]
	if _brew_stage_lbl != null:
		_brew_stage_lbl.text = "%s（%.1fs / 15.0s）  %s" % [stage_names[cur_stage], _brew_elapsed, zone_tag]
	if _brew_target_lbl != null:
		_brew_target_lbl.text = "当前炉温 %d%%  ·  理想丹心 %d%%（%s）" % [
			int(round(_brew_heat * 100.0)),
			int(round(target_v * 100.0)),
			"护脉手印镇定中" if _brew_mudra_calm_timer > 0.0 else "可按 E 掐诀稳脉"
		]
	if _brew_std_marker != null:
		_brew_std_marker.position.x = clampf(target_v * 860.0 - 146.0, 6.0, 562.0)
	if _brew_target_marker != null:
		_brew_target_marker.position.x = clampf(target_v * 860.0 - 62.0, 6.0, 730.0)
	if _brew_heat_bar != null:
		_brew_heat_bar.position.x = clampf(_brew_heat * 860.0 - 7.0, 0.0, 846.0)
		_brew_heat_bar.color = Color("#469282").lerp(UIThemeBuilder.COL_CINNABAR_RED, _brew_heat)
	if _brew_mudra_btn != null:
		var used_m: bool = bool(_brew_mudra_used_stage.get(cur_stage, false))
		_brew_mudra_btn.disabled = used_m
		_brew_mudra_btn.text = "✓ 本候已凝印稳脉" if used_m else "❖ 掐诀凝丹印 · 稳脉归中 (E)"
	_refresh_brew_phase_badges(cur_stage)
	if _cauldron_stage != null:
		_cauldron_stage.sync_state(_brew_heat, target_v, 0.0)


func _finish_15s_fire_minigame() -> void:
	_brew_consumed_ings.clear()
	var rdef: Dictionary = DataDB.get_recipe(_brew_recipe_id)
	var res: Dictionary = EconomyRules.evaluate_first_brew_fire(_brew_targets, _brew_recorded, rdef)
	var out_id: String = str(res.get("output_item_id", ""))
	CampaignState.add_item(out_id, 1, false)
	if bool(res.get("unlock_quick_brew", false)) and not CampaignState.quick_brew_recipes.has(_brew_recipe_id):
		CampaignState.quick_brew_recipes.append(_brew_recipe_id)
	_brew_herbs_loaded.erase(_brew_recipe_id)
	_last_brew_summary = {
		"recipe_id": _brew_recipe_id,
		"count": 1,
		"quality": str(res.get("quality", "standard")),
		"output_item_id": out_id,
		"avg_error": float(res.get("avg_error", 0.0)),
	}
	if audio_director != null:
		audio_director.play_sfx("sfx_alchemy_success", AudioDirector.TIER_A, true)
	NotifyHub.push_explore_slip("丹炉出丹", tr(str(res.get("result_key", "UI_BREW_STANDARD"))), "alchemy")
	open_alchemy_furnace(_brew_recipe_id)


func _consume_recipe_ingredients(rdef: Dictionary) -> bool:
	var ings: Array = rdef.get("ingredients", []) as Array
	for raw_i: Variant in ings:
		if raw_i is Dictionary:
			var ing: Dictionary = raw_i as Dictionary
			if CampaignState.get_item_count(str(ing.get("item_id", ""))) < int(ing.get("count", 1)):
				return false
	for raw_i2: Variant in ings:
		if raw_i2 is Dictionary:
			var ing2: Dictionary = raw_i2 as Dictionary
			CampaignState.remove_item(str(ing2.get("item_id", "")), int(ing2.get("count", 1)))
	return true


## ==================== 2. 药肆商店与散修小地摊（购/售分签减负 + 花梨木八角【掌眼鉴宝圆台】） ====================
func open_shop_modal(shop_id: String, confirm_item_id: String = "") -> void:
	_shop_mode = "buy"
	_render_shop_modal_internal(shop_id, confirm_item_id, "buy", "")


func _render_shop_modal_internal(shop_id: String, confirm_item_id: String, mode_s: String, selected_sid: String) -> void:
	_open_base("shop", Vector2(1240.0, 690.0))
	_shop_mode = mode_s
	var sdef: Dictionary = DataDB.get_shop(shop_id)
	var is_peddler: bool = bool(sdef.get("is_peddler_stall", false))
	var fac_id: String = str(sdef.get("faction_id", ""))
	var rep_pts: int = int(CampaignState.faction_reputation.get(fac_id, 0)) if fac_id != "" else 0
	var disc_info: Dictionary = EconomyRules.get_reputation_tier_info(rep_pts)
	var disc_mult: float = float(disc_info.get("discount_mult", 1.0))

	_add_header("【%s】随身灵石：%d 枚%s" % [
		DataDB.loc(str(sdef.get("name_key", shop_id))),
		CampaignState.spirit_stones,
		(" · 同道优待 %d折" % int(round(disc_mult * 100.0))) if (not is_peddler and disc_mult < 0.999) else ""
	])

	# 计算可寄售寻常丹草总数（严格剔除锁护奇物/信物/本命法宝/储物袋）
	var sellable_entries: Array[Dictionary] = []
	for entry: Dictionary in CampaignState.inventory:
		var iid_chk: String = str(entry.get("id", ""))
		var cnt_chk: int = int(entry.get("count", 0))
		if cnt_chk <= 0:
			continue
		var idef_chk: Dictionary = DataDB.get_any_item_or_equip(iid_chk)
		if bool(idef_chk.get("unsellable", false)):
			continue
		var cat_chk: String = str(idef_chk.get("category", ""))
		if cat_chk == "quest" or cat_chk == "storage_pouch" or str(idef_chk.get("slot", "")) == "treasure":
			continue
		var sp_chk: int = EconomyRules.compute_sell_price(int(idef_chk.get("buy_price", 20)), int(idef_chk.get("sell_price", -1)))
		if sp_chk <= 0 or int(idef_chk.get("buy_price", 0)) <= 0:
			continue
		sellable_entries.append({"id": iid_chk, "count": cnt_chk, "idef": idef_chk, "sell_price": sp_chk})

	# 顶部「购入 / 寄售」分签栏（告别左右两列满屏文字同时堆叠！）
	var tab_hb: HBoxContainer = HBoxContainer.new()
	tab_hb.add_theme_constant_override("separation", 12)
	_card_vbox.add_child(tab_hb)

	var buy_tab_b: Button = _make_mode_tab_btn(
		"◆ 摊席寻宝（掌眼鉴宝）" if is_peddler else "◆ 药庐陈列（选购丹草）",
		_shop_mode == "buy"
	)
	buy_tab_b.pressed.connect(func() -> void: _render_shop_modal_internal(shop_id, "", "buy", ""))
	tab_hb.add_child(buy_tab_b)

	var sell_tab_b: Button = _make_mode_tab_btn(
		"◇ 行囊寄售（可兑 %d 项）" % sellable_entries.size(),
		_shop_mode == "sell"
	)
	sell_tab_b.pressed.connect(func() -> void: _render_shop_modal_internal(shop_id, "", "sell", ""))
	tab_hb.add_child(sell_tab_b)

	var tab_spacer: Control = Control.new()
	tab_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_hb.add_child(tab_spacer)

	tab_hb.add_child(_inline_lbl(
		"注：奇物、洗髓灵露与本命信物已自动锁护免误售" if _shop_mode == "sell" else ("点选器物置入右侧【鉴宝台】细验真赝" if is_peddler else "点选货架条目可在右侧详览药效"),
		16, Color("#5A3B22")
	))

	# >=60 灵石大额购入二次确认条
	if confirm_item_id != "":
		var c_idef: Dictionary = DataDB.get_any_item_or_equip(confirm_item_id)
		var c_price: int = EconomyRules.compute_buy_price(int(c_idef.get("buy_price", 50)), rep_pts)
		var cpanel: PanelContainer = PanelContainer.new()
		var csb2: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.20, 0.13, 0.10, 0.98), UIThemeBuilder.COL_BRONZE_GOLD, 2, 6)
		csb2.content_margin_left = 16.0
		csb2.content_margin_right = 16.0
		csb2.content_margin_top = 8.0
		csb2.content_margin_bottom = 8.0
		cpanel.add_theme_stylebox_override("panel", csb2)
		_card_vbox.add_child(cpanel)
		var chb: HBoxContainer = HBoxContainer.new()
		chb.add_theme_constant_override("separation", 16)
		cpanel.add_child(chb)
		var clbl: Label = Label.new()
		clbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		clbl.text = "确认耗费 %d 枚灵石购入【%s】？" % [c_price, DataDB.loc(str(c_idef.get("name_key", confirm_item_id)))]
		chb.add_child(clbl)
		var yes_b: Button = Button.new()
		yes_b.text = tr("UI_BTN_CONFIRM")
		yes_b.focus_mode = Control.FOCUS_NONE
		yes_b.custom_minimum_size = Vector2(96.0, 38.0)
		UIThemeBuilder.apply_jade_primary_button(yes_b, 16.0, 7.0)
		yes_b.pressed.connect(func() -> void: _execute_shop_purchase(shop_id, confirm_item_id, c_price))
		chb.add_child(yes_b)
		var no_b: Button = Button.new()
		no_b.text = tr("UI_BTN_CANCEL")
		no_b.focus_mode = Control.FOCUS_NONE
		no_b.pressed.connect(func() -> void: _render_shop_modal_internal(shop_id, "", "buy", confirm_item_id))
		chb.add_child(no_b)

	var cols: HBoxContainer = HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 18)
	_card_vbox.add_child(cols)

	# 左栏：极简清爽单行货架（仅图标 + 名号标价 + 动作钮，绝不在列表内塞入长篇说明！）
	var left_col: VBoxContainer = VBoxContainer.new()
	left_col.custom_minimum_size = Vector2(548.0, 500.0)
	left_col.add_theme_constant_override("separation", 8)
	cols.add_child(left_col)

	var list_scroll: ScrollContainer = ScrollContainer.new()
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_col.add_child(list_scroll)

	var list_v: VBoxContainer = VBoxContainer.new()
	list_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_v.add_theme_constant_override("separation", 8)
	list_scroll.add_child(list_v)

	# 右栏：花梨乌木【掌眼鉴宝圆台】（散修地摊）或【器物丹方详鉴卷】（药庐）
	var stage_panel: PanelContainer = PanelContainer.new()
	stage_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var st_sb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.13, 0.11, 0.10, 0.97), UIThemeBuilder.COL_BRONZE_GOLD, 2, 6)
	st_sb.content_margin_left = 20.0
	st_sb.content_margin_right = 20.0
	st_sb.content_margin_top = 16.0
	st_sb.content_margin_bottom = 16.0
	stage_panel.add_theme_stylebox_override("panel", st_sb)
	cols.add_child(stage_panel)

	var stage_vb: VBoxContainer = VBoxContainer.new()
	stage_vb.add_theme_constant_override("separation", 10)
	stage_panel.add_child(stage_vb)

	var stage_hdr_lbl: Label = Label.new()
	stage_hdr_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stage_hdr_lbl.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	stage_hdr_lbl.add_theme_font_size_override("font_size", 21)
	stage_hdr_lbl.add_theme_color_override("font_color", UIThemeBuilder.COL_BRONZE_GOLD)
	stage_vb.add_child(stage_hdr_lbl)

	var appraisal_canvas: _CurioAppraisalCanvas = _CurioAppraisalCanvas.new()
	appraisal_canvas.custom_minimum_size = Vector2(220.0, 214.0)
	appraisal_canvas.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if ResourceLoader.exists("res://assets/ui/frames/ui_appraisal_tray.png"):
		appraisal_canvas.tray_tex = load("res://assets/ui/frames/ui_appraisal_tray.png") as Texture2D
	stage_vb.add_child(appraisal_canvas)

	var stage_desc_lbl: Label = Label.new()
	stage_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stage_desc_lbl.add_theme_font_size_override("font_size", 17)
	stage_desc_lbl.add_theme_color_override("font_color", UIThemeBuilder.COL_XUAN_WARM)
	stage_vb.add_child(stage_desc_lbl)

	# 散修地摊专属：三步互动鉴宝按钮组（①观纹辨质 · ②叩击听音 · ③催动剑匣）
	var act_row: HBoxContainer = HBoxContainer.new()
	act_row.alignment = BoxContainer.ALIGNMENT_CENTER
	act_row.add_theme_constant_override("separation", 10)
	act_row.visible = (is_peddler and _shop_mode == "buy")
	stage_vb.add_child(act_row)

	var sense_box: PanelContainer = PanelContainer.new()
	var s_box_sb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.09, 0.13, 0.12, 0.95), UIThemeBuilder.COL_BRONZE_DIM, 1, 5)
	s_box_sb.content_margin_left = 12.0
	s_box_sb.content_margin_right = 12.0
	s_box_sb.content_margin_top = 8.0
	s_box_sb.content_margin_bottom = 8.0
	sense_box.add_theme_stylebox_override("panel", s_box_sb)
	stage_vb.add_child(sense_box)

	var sense_lbl: Label = Label.new()
	sense_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sense_lbl.add_theme_font_size_override("font_size", 16)
	sense_lbl.add_theme_color_override("font_color", Color("#B8B0A2"))
	sense_box.add_child(sense_lbl)

	var current_target_ref: Array[String] = [""]
	var locked_target_ref: Array[String] = [""]
	var last_hum_ref: Array[String] = [""]

	var apply_appraisal_step: Callable = func(target_id: String, step_mode: int) -> void:
		var tdef: Dictionary = DataDB.get_any_item_or_equip(target_id)
		if tdef.is_empty():
			return
		current_target_ref[0] = target_id
		var icon_p: String = str(tdef.get("icon", ""))
		appraisal_canvas.item_tex = (load(icon_p) as Texture2D) if (icon_p != "" and ResourceLoader.exists(icon_p)) else null
		var is_res: bool = bool(tdef.get("sword_box_resonance", false))
		appraisal_canvas.is_resonant = is_res
		appraisal_canvas.active_step = step_mode
		appraisal_canvas.queue_redraw()

		var have_n: int = CampaignState.get_item_count(target_id)
		var lock_tag: String = "  【已置台锁定】" if (locked_target_ref[0] == target_id and target_id != "") else ""
		stage_hdr_lbl.text = "【%s】  ·  行囊现存：%d%s" % [DataDB.loc(str(tdef.get("name_key", target_id))), have_n, lock_tag]
		stage_desc_lbl.text = DataDB.loc(str(tdef.get("desc_key", "")))

		if is_peddler and str(tdef.get("category", "")) == "curio":
			if step_mode == 1:
				if audio_director != null:
					audio_director.play_sfx("sfx_ui_page_turn", AudioDirector.TIER_B, true)
				sense_lbl.text = (
					"【观纹辨质】铁片边缘虽覆满赤褐泥锈，断口深处却隐约可见细密如星辰的寒铁暗纹（背上【断玉剑匣】似有微弱温热）……"
					if is_res
					else "【观纹辨质】表面风化裂隙粗浅松散，仅是山野寻常陈旧器物，怀中器物亦毫无动静。"
				)
				sense_lbl.add_theme_color_override("font_color", Color("#E6CFA0") if is_res else Color("#B0A79A"))
			elif step_mode == 2:
				if audio_director != null:
					audio_director.play_sfx("sfx_ui_jade_click", AudioDirector.TIER_B, true)
				sense_lbl.text = (
					"【叩击听音】指节轻叩之下并非凡铁闷响，竟有一缕清越剑吟余韵绵延不绝，【断玉剑匣】随之泛起温热轻颤！"
					if is_res
					else "【叩击听音】轻叩声闷涩嘶哑，内里灵髓早已枯竭中空，怀中剑匣毫无动静。"
				)
				sense_lbl.add_theme_color_override("font_color", Color("#E8D49E") if is_res else Color("#B0A79A"))
			elif step_mode == 3:
				if is_res:
					if audio_director != null:
						audio_director.play_sfx("sfx_sword_box_hum", AudioDirector.TIER_A, true)
					sense_lbl.text = "❖【鉴宝定论 · 古宝残胎】催动神识刹那，背上【断玉剑匣】传来阵阵温热共鸣！此片绝非凡铁，购回置入剑匣必有一番机缘！"
					sense_lbl.add_theme_color_override("font_color", Color("#8FE3C0"))
				else:
					sense_lbl.text = "·【鉴宝定论 · 凡俗旧物】神识探入如泥牛入海，器表灵气涣散，怀中剑匣毫无动静。"
					sense_lbl.add_theme_color_override("font_color", Color("#9E9589"))
			else:
				# step_mode == 0（初置托盘微感，兼容悬停直觉并引导点击锁定后三法深鉴）
				if is_res:
					sense_lbl.text = "初置托盘：靠近时背上【断玉剑匣】似有一丝极淡温热异样（左键点选此物锁定托盘后，可细验【观纹 / 叩音 / 剑匣共鸣】）。"
					sense_lbl.add_theme_color_override("font_color", Color("#C9D8CC"))
					if audio_director != null and last_hum_ref[0] != target_id:
						last_hum_ref[0] = target_id
						audio_director.play_sfx("sfx_sword_box_hum", AudioDirector.TIER_B, true)
				else:
					last_hum_ref[0] = target_id
					sense_lbl.text = "初置托盘：器表古旧斑驳，怀中器物似毫无动静（左键点选此物锁定托盘后，可细验三法）。"
					sense_lbl.add_theme_color_override("font_color", Color("#A69D90"))
		else:
			var is_eq_t: bool = DataDB.equipment.has(target_id)
			if is_eq_t:
				var slot_k: String = str(tdef.get("slot", "robe"))
				sense_lbl.text = "◆ 法器部位：%s  ·  购入后可按 C 或 B 为同道换装。" % tr("CASKET_SLOT_" + slot_k.to_upper())
			else:
				var cat_cn_map: Dictionary = {
					"instant_pill": "瞬发救急散",
					"elixir": "长效灵韵丹",
					"talisman": "镇煞灵符",
					"material": "草木妖材",
					"curio": "掌眼旧物",
					"breakthrough": "护脉破境丹",
					"quest": "因果信物",
					"storage_pouch": "行囊锦袋",
				}
				var raw_cat: String = str(tdef.get("category", "material"))
				sense_lbl.text = "◆ 丹草品阶：%s  ·  可用于济世药庐开炉炼丹或装入快捷栏。" % str(cat_cn_map.get(raw_cat, "灵草丹材"))
			sense_lbl.add_theme_color_override("font_color", Color("#A9D8C4"))

	for step_pair: Array in [[1, "① 观纹辨质"], [2, "② 叩击听音"], [3, "③ 剑匣共鸣"]]:
		var sm: int = int(step_pair[0])
		var stxt: String = str(step_pair[1])
		var abtn: Button = Button.new()
		abtn.text = stxt
		abtn.focus_mode = Control.FOCUS_NONE
		abtn.custom_minimum_size = Vector2(152.0, 38.0)
		abtn.pressed.connect(func() -> void:
			var tgt_eval: String = locked_target_ref[0] if locked_target_ref[0] != "" else current_target_ref[0]
			if tgt_eval != "":
				locked_target_ref[0] = tgt_eval
				apply_appraisal_step.call(tgt_eval, sm)
		)
		act_row.add_child(abtn)

	var first_id: String = selected_sid
	if _shop_mode == "buy":
		for raw_sid: Variant in (sdef.get("stock", []) as Array):
			var sid: String = str(raw_sid)
			if sid == "item_stall_sword_shard" and bool(CampaignState.world_flags.get("peddler_gem_bought", false)):
				continue
			if first_id == "":
				first_id = sid
			var idef: Dictionary = DataDB.get_any_item_or_equip(sid)
			var price: int = EconomyRules.compute_buy_price(int(idef.get("buy_price", 30)), rep_pts)
			var owned_cnt: int = CampaignState.get_item_count(sid)

			# 严守 T1-F10-04：全部货架卡采用统一 COL_BRONZE_DIM StyleBoxFlat 边色，绝不在列表框剧透！
			var row_p: PanelContainer = PanelContainer.new()
			var row_sb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.14, 0.12, 0.11, 0.96), UIThemeBuilder.COL_BRONZE_DIM, 1, 5)
			row_sb.content_margin_left = 10.0
			row_sb.content_margin_right = 12.0
			row_sb.content_margin_top = 7.0
			row_sb.content_margin_bottom = 7.0
			row_p.add_theme_stylebox_override("panel", row_sb)
			row_p.mouse_entered.connect(func() -> void:
				if locked_target_ref[0] == "" and (current_target_ref[0] != sid or appraisal_canvas.active_step <= 0):
					apply_appraisal_step.call(sid, 0)
			)
			row_p.gui_input.connect(func(ev: InputEvent) -> void:
				if ev is InputEventMouseButton:
					var rmb: InputEventMouseButton = ev as InputEventMouseButton
					if rmb.pressed and rmb.button_index == MOUSE_BUTTON_LEFT:
						locked_target_ref[0] = sid
						apply_appraisal_step.call(sid, 1 if is_peddler else 0)
			)
			list_v.add_child(row_p)

			var rhb: HBoxContainer = HBoxContainer.new()
			rhb.mouse_filter = Control.MOUSE_FILTER_PASS
			rhb.add_theme_constant_override("separation", 12)
			row_p.add_child(rhb)

			rhb.add_child(_make_icon_slot(str(idef.get("icon", "")), 50.0))

			var ilbl: Label = Label.new()
			ilbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ilbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			var owned_tag: String = ("  [行囊×%d]" % owned_cnt) if owned_cnt > 0 else ""
			ilbl.text = "【%s】· %d 灵石%s" % [
				DataDB.loc(str(idef.get("name_key", sid))),
				price,
				owned_tag
			]
			ilbl.add_theme_font_size_override("font_size", 17)
			ilbl.add_theme_color_override("font_color", UIThemeBuilder.COL_XUAN_WARM)
			rhb.add_child(ilbl)

			var buy_b: Button = Button.new()
			buy_b.text = "购入"
			buy_b.focus_mode = Control.FOCUS_NONE
			buy_b.custom_minimum_size = Vector2(88.0, 38.0)
			UIThemeBuilder.apply_jade_primary_button(buy_b, 14.0, 7.0)
			buy_b.disabled = CampaignState.spirit_stones < price
			buy_b.mouse_entered.connect(func() -> void:
				if locked_target_ref[0] == "" and (current_target_ref[0] != sid or appraisal_canvas.active_step <= 0):
					apply_appraisal_step.call(sid, 0)
			)
			buy_b.pressed.connect(func() -> void:
				if price >= 60:
					_render_shop_modal_internal(shop_id, sid, "buy", sid)
				else:
					_execute_shop_purchase(shop_id, sid, price)
			)
			rhb.add_child(buy_b)
	else:
		if _pending_sell_confirm_id != "":
			var c_idef: Dictionary = DataDB.get_any_item_or_equip(_pending_sell_confirm_id)
			var c_price: int = EconomyRules.compute_sell_price(int(c_idef.get("buy_price", 20)), int(c_idef.get("sell_price", -1)))
			var sc_bar: PanelContainer = PanelContainer.new()
			sc_bar.add_theme_stylebox_override("panel", UIThemeBuilder.make_ebony_box(Color(0.24, 0.12, 0.10, 0.96), UIThemeBuilder.COL_CINNABAR_RED, 2, 5))
			list_v.add_child(sc_bar)
			var sc_hb: HBoxContainer = HBoxContainer.new()
			sc_hb.add_theme_constant_override("separation", 10)
			sc_bar.add_child(sc_hb)
			var sc_lbl: Label = _ink_lbl("◆ 珍稀器物确认：确定将玄品以上【%s】以 %d 灵石寄售？" % [DataDB.loc(str(c_idef.get("name_key", _pending_sell_confirm_id))), c_price], 16, UIThemeBuilder.COL_XUAN_WARM)
			sc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sc_hb.add_child(sc_lbl)
			var sc_ok: Button = Button.new()
			sc_ok.text = "确认售出"
			sc_ok.focus_mode = Control.FOCUS_NONE
			var target_sell_id: String = _pending_sell_confirm_id
			sc_ok.pressed.connect(func() -> void:
				_pending_sell_confirm_id = ""
				if CampaignState.remove_item(target_sell_id, 1):
					CampaignState.add_spirit_stones(c_price, true)
				_render_shop_modal_internal(shop_id, "", "sell", target_sell_id)
			)
			sc_hb.add_child(sc_ok)
			var sc_no: Button = Button.new()
			sc_no.text = "取消"
			sc_no.focus_mode = Control.FOCUS_NONE
			sc_no.pressed.connect(func() -> void:
				_pending_sell_confirm_id = ""
				_render_shop_modal_internal(shop_id, "", "sell", selected_sid)
			)
			sc_hb.add_child(sc_no)

		if sellable_entries.is_empty():
			list_v.add_child(_ink_lbl("（行囊中暂无可寄售的寻常灵草丹散）", 17, Color("#5F5346")))
		else:
			for s_ent: Dictionary in sellable_entries:
				var iid2: String = str(s_ent["id"])
				var cnt2: int = int(s_ent["count"])
				var idef2: Dictionary = s_ent["idef"] as Dictionary
				var s_price2: int = int(s_ent["sell_price"])
				var grade2: String = str(idef2.get("grade", "mortal"))
				var needs_sell_confirm: bool = grade2 in ["mystic", "earth", "heaven", "immortal"]
				if first_id == "":
					first_id = iid2

				var s_card: PanelContainer = PanelContainer.new()
				var s_sb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.15, 0.13, 0.12, 0.95), UIThemeBuilder.COL_BRONZE_DIM, 1, 5)
				s_sb.content_margin_left = 10.0
				s_sb.content_margin_right = 12.0
				s_sb.content_margin_top = 7.0
				s_sb.content_margin_bottom = 7.0
				s_card.add_theme_stylebox_override("panel", s_sb)
				s_card.mouse_entered.connect(func() -> void: apply_appraisal_step.call(iid2, 0))
				list_v.add_child(s_card)

				var shb: HBoxContainer = HBoxContainer.new()
				shb.add_theme_constant_override("separation", 12)
				s_card.add_child(shb)

				shb.add_child(_make_icon_slot(str(idef2.get("icon", "")), 48.0))

				var slbl: Label = Label.new()
				slbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				slbl.text = "【%s】×%d  ·  收兑 +%d 灵石" % [DataDB.loc(str(idef2.get("name_key", iid2))), cnt2, s_price2]
				slbl.add_theme_font_size_override("font_size", 17)
				slbl.add_theme_color_override("font_color", UIThemeBuilder.COL_XUAN_WARM)
				shb.add_child(slbl)

				var sb_btn: Button = Button.new()
				sb_btn.text = "售出 1"
				sb_btn.focus_mode = Control.FOCUS_NONE
				sb_btn.custom_minimum_size = Vector2(88.0, 38.0)
				sb_btn.pressed.connect(func() -> void:
					if needs_sell_confirm:
						_pending_sell_confirm_id = iid2
						_render_shop_modal_internal(shop_id, "", "sell", iid2)
					elif CampaignState.remove_item(iid2, 1):
						CampaignState.add_spirit_stones(s_price2, true)
						_render_shop_modal_internal(shop_id, "", "sell", iid2)
				)
				shb.add_child(sb_btn)

	if first_id != "":
		apply_appraisal_step.call(first_id, 0)
	else:
		stage_hdr_lbl.text = "【行囊清寂】"
		stage_desc_lbl.text = "暂无可收兑的寻常草木丹散。"


func _make_icon_slot(icon_path: String, box_px: float) -> PanelContainer:
	var frame: PanelContainer = PanelContainer.new()
	frame.custom_minimum_size = Vector2(box_px, box_px)
	frame.add_theme_stylebox_override("panel", UIThemeBuilder.make_jade_slot_style(false, 4.0))
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var tr_icon: TextureRect = TextureRect.new()
	tr_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon_path != "" and ResourceLoader.exists(icon_path):
		tr_icon.texture = load(icon_path) as Texture2D
	frame.add_child(tr_icon)
	return frame


func _execute_shop_purchase(shop_id: String, item_id: String, price: int) -> void:
	if not CampaignState.add_spirit_stones(-price, true):
		return
	CampaignState.add_item(item_id, 1, false)
	if item_id == "item_stall_sword_shard":
		CampaignState.world_flags["peddler_gem_bought"] = true
		CampaignState.quest_states["q_side_yaolu_spy"] = "stage_ambush_clue"
		CampaignState.unlock_clue("clue_peddler_shard")
		peddler_treasure_bought.emit()
	open_shop_modal(shop_id, "")


## ==================== 3. 引灵石碑（左右双栏减负：左篝火夜话同道卡 · 右地脉石碑瞬行） ====================
func open_stele_modal(stele_id: String, stele_title: String) -> void:
	CampaignState.rest_at_stele(stele_id)
	SaveManager.save_rolling_auto()
	if audio_director != null:
		audio_director.play_sfx("sfx_stele_activate", AudioDirector.TIER_A)

	_open_base("stele", Vector2(1100.0, 580.0))
	_add_header("【引灵石碑 · %s】灵脉调息圆满 · 气血真元充盈" % stele_title)

	var cols: HBoxContainer = HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 20)
	_card_vbox.add_child(cols)

	# 左栏：篝火夜话（同道头像 + 词牌奖励短笺）
	var left_v: VBoxContainer = VBoxContainer.new()
	left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_v.add_theme_constant_override("separation", 10)
	cols.add_child(left_v)
	left_v.add_child(_ink_lbl("◆ 篝火夜话（叙心晋升同道金兰词牌）：", 19, Color("#4A2818")))

	var talks: Array[Dictionary] = [
		{
			"id": "night_talk_1",
			"dlg": "dlg_night_talk_1",
			"avatar": "res://assets/ui/icons/avatar_shen_qinghe.png",
			"btn": "夜话一 · 沈清禾《温药护脉与青莲旧事》",
			"sub": "叙后晋升二阶金兰 · 开启双人合击【青莲引剑】",
			"ok": CampaignState.recruited_order.has("shen_qinghe"),
		},
		{
			"id": "night_talk_2",
			"dlg": "dlg_night_talk_2",
			"avatar": "res://assets/ui/icons/avatar_pei_zhao.png",
			"btn": "夜话二 · 裴照《青云封卷与试锋之疑》",
			"sub": "叙后增进同道默契（裴照入阵后可叙）",
			"ok": CampaignState.recruited_order.has("pei_zhao"),
		},
		{
			"id": "night_talk_3",
			"dlg": "dlg_night_talk_3",
			"avatar": "res://assets/ui/icons/avatar_gu_changqing.png",
			"btn": "夜话三 · 古窟战前《灵枢同心誓》",
			"sub": "深入苍木古窟后可叙 · 获赠无瑕聚气丸",
			"ok": CampaignState.current_zone_id == "cangmu_cave",
		},
	]
	for td: Dictionary in talks:
		var tid: String = str(td["id"])
		var dlg_id: String = str(td["dlg"])
		var cond: bool = bool(td["ok"])
		var seen: bool = CampaignState.viewed_night_talks.has(tid)

		var tcard: PanelContainer = PanelContainer.new()
		var tsb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(
			Color(0.14, 0.12, 0.11, 0.95),
			UIThemeBuilder.COL_BRONZE_GOLD if (cond and not seen) else UIThemeBuilder.COL_BRONZE_DIM,
			2 if (cond and not seen) else 1, 5
		)
		tsb.content_margin_left = 10.0
		tsb.content_margin_right = 12.0
		tsb.content_margin_top = 8.0
		tsb.content_margin_bottom = 8.0
		tcard.add_theme_stylebox_override("panel", tsb)
		left_v.add_child(tcard)

		var thb: HBoxContainer = HBoxContainer.new()
		thb.add_theme_constant_override("separation", 12)
		tcard.add_child(thb)
		thb.add_child(_make_icon_slot(str(td["avatar"]), 52.0))

		var tvb: VBoxContainer = VBoxContainer.new()
		tvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tvb.add_theme_constant_override("separation", 3)
		thb.add_child(tvb)

		var tb: Button = Button.new()
		tb.focus_mode = Control.FOCUS_NONE
		tb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tb.text = "%s%s" % ["[可重温] " if seen else "★ ", str(td["btn"])]
		tb.disabled = not cond
		tb.pressed.connect(func() -> void:
			close_modal()
			night_talk_selected.emit(dlg_id)
		)
		tvb.add_child(tb)

		var sub_l: Label = Label.new()
		sub_l.text = str(td["sub"])
		sub_l.add_theme_font_size_override("font_size", 16)
		sub_l.add_theme_color_override("font_color", Color("#9EE0C4") if cond else Color("#8E8579"))
		tvb.add_child(sub_l)

	# 右栏：地脉石碑传送
	var right_v: VBoxContainer = VBoxContainer.new()
	right_v.custom_minimum_size = Vector2(460.0, 420.0)
	right_v.add_theme_constant_override("separation", 10)
	cols.add_child(right_v)
	right_v.add_child(_ink_lbl("◆ 地脉石碑瞬行（已点亮节点自由往返）：", 19, Color("#23483E")))

	var all_steles: Array[Array] = [
		["stele_tingyu_gate", "tingyu_town", "stele_tingyu_gate", "听雨镇 · 北驿口引灵石碑"],
		["stele_temple_courtyard", "qinglan_pass", "stele_temple_courtyard", "青岚山道 · 破庙前庭石碑"],
		["stele_cave_mid", "cangmu_cave", "stele_cave_mid", "苍木古窟 · 中枢回环门石碑"],
		["stele_wolf_altar", "cangmu_cave", "stele_wolf_altar", "苍木古窟 · 灵枢祭坛门前石碑"],
	]
	for smeta: Array in all_steles:
		var sid: String = str(smeta[0])
		var szone: String = str(smeta[1])
		var sspawn: String = str(smeta[2])
		var sname: String = str(smeta[3])
		if not CampaignState.unlocked_steles.has(sid):
			continue
		var sb: Button = Button.new()
		sb.custom_minimum_size = Vector2(0.0, 46.0)
		sb.focus_mode = Control.FOCUS_NONE
		sb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sb.text = ("● 当前驻足 · " if sid == stele_id else "▶ 缩地前往 · ") + sname
		sb.disabled = (sid == stele_id)
		sb.pressed.connect(func() -> void:
			close_modal()
			stele_teleport_selected.emit(szone, sspawn, sid)
		)
		right_v.add_child(sb)

	var stele_spacer: Control = Control.new()
	stele_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_v.add_child(stele_spacer)

	var stele_save_btn: Button = Button.new()
	stele_save_btn.custom_minimum_size = Vector2(0.0, 44.0)
	stele_save_btn.focus_mode = Control.FOCUS_NONE
	stele_save_btn.text = "云笈道卷 · 手动留存 / 重温旧卷"
	UIThemeBuilder.apply_jade_primary_button(stele_save_btn, 16.0, 8.0)
	stele_save_btn.pressed.connect(func() -> void: open_save_load_modal(true))
	right_v.add_child(stele_save_btn)


## ==================== 4. 青岚境《千里江山》手绘青绿长卷舆图（M 键，朱砂淡墨线索范围圈，零自动寻路） ====================
func open_world_map_modal() -> void:
	_open_base("map", Vector2(1112.0, 710.0))
	_add_header("【青岚境 · 山水风物舆图】点击下方已点亮石碑可直接缩地瞬行（脱战可用 · 无自动寻路）")

	var map_center: CenterContainer = CenterContainer.new()
	map_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_card_vbox.add_child(map_center)

	var map_stage: Control = Control.new()
	map_stage.custom_minimum_size = Vector2(1024.0, 520.0)
	map_stage.size = Vector2(1024.0, 520.0)
	map_center.add_child(map_stage)

	var map_tex: TextureRect = TextureRect.new()
	map_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map_tex.stretch_mode = TextureRect.STRETCH_SCALE
	map_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists("res://assets/ui/frames/ui_qinglan_world_map.png"):
		map_tex.texture = load("res://assets/ui/frames/ui_qinglan_world_map.png") as Texture2D
	map_stage.add_child(map_tex)

	var overlay: Control = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(func() -> void:
		var font: Font = UIThemeBuilder.get_bold_font()
		if font == null:
			font = ThemeDB.fallback_font

		if map_tex.texture == null:
			overlay.draw_rect(Rect2(Vector2.ZERO, overlay.size), Color("#CEC3B0"), true)

		var title_box: Rect2 = Rect2(26.0, 24.0, 442.0, 72.0)
		overlay.draw_rect(title_box, Color(0.87, 0.82, 0.72, 0.88), true)
		overlay.draw_rect(title_box, Color(0.38, 0.28, 0.18, 0.86), false, 2.0)
		overlay.draw_rect(Rect2(36.0, 34.0, 46.0, 48.0), Color("#982E22"), true)
		overlay.draw_rect(Rect2(39.0, 37.0, 40.0, 42.0), Color("#F2E6D2"), false, 1.0)
		overlay.draw_string(font, Vector2(43.0, 66.0), "青岚", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#F6EFE2"))
		overlay.draw_string(font, Vector2(94.0, 53.0), "青岚三境 · 千里烟雨风物全卷", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#241B14"))
		overlay.draw_string(font, Vector2(94.0, 80.0), "朱砂圈：主脉线索  ·  石绿圈：支线奇遇", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#8E2822"))

		var zones: Array[Dictionary] = [
			{
				"id": "tingyu_town",
				"pin": Vector2(276.0, 366.0),
				"plaque": Rect2(28.0, 144.0, 272.0, 62.0),
				"title": "壹 · 听雨镇与济世药庐",
				"sub": "茶寮听风 · 药肆丹炉 · 散修地摊",
			},
			{
				"id": "qinglan_pass",
				"pin": Vector2(588.0, 214.0),
				"plaque": Rect2(374.0, 426.0, 308.0, 62.0),
				"title": "贰 · 风雨山道与青岚破庙",
				"sub": "救兽契宠 · 竹林劫修 · 悬崖石匣",
			},
			{
				"id": "cangmu_cave",
				"pin": Vector2(892.0, 128.0),
				"plaque": Rect2(698.0, 426.0, 298.0, 62.0),
				"title": "叁 · 苍木灵枢古窟",
				"sub": "焚棘净池 · 敛息采药 · 雾隐狼王",
			},
		]

		var main_st: String = str(CampaignState.quest_states.get("q_main_ch01", ""))
		if main_st != "completed":
			var hint_pt: Vector2 = zones[0]["pin"] as Vector2
			if main_st == "stage_go_temple":
				hint_pt = zones[1]["pin"] as Vector2
			elif main_st.begins_with("stage_enter") or main_st.begins_with("stage_wolf") or main_st == "stage_marrow_choice":
				hint_pt = zones[2]["pin"] as Vector2
			overlay.draw_arc(hint_pt, 66.0, 0.12, TAU - 0.18, 44, Color(0.72, 0.20, 0.15, 0.78), 3.2, true)
			overlay.draw_arc(hint_pt + Vector2(2.0, -1.5), 71.0, 0.55, TAU - 0.42, 40, Color(0.64, 0.18, 0.14, 0.42), 1.6, true)

		# 支线淡石绿线索圈（仅在对应支线活跃且未完成时绘制）
		var spy_st: String = str(CampaignState.quest_states.get("q_side_yaolu_spy", "inactive"))
		if spy_st != "inactive" and spy_st != "completed":
			var spy_pt: Vector2 = (zones[1]["pin"] as Vector2) if spy_st == "stage_ambush_clue" else (zones[0]["pin"] as Vector2)
			overlay.draw_arc(spy_pt, 52.0, 0.35, TAU - 0.25, 36, Color(0.24, 0.56, 0.44, 0.76), 2.6, true)
		var pet_st: String = str(CampaignState.quest_states.get("q_side_spirit_pet", "inactive"))
		if pet_st != "inactive" and pet_st != "completed":
			var pet_pt: Vector2 = zones[1]["pin"] as Vector2
			overlay.draw_arc(pet_pt, 56.0, 0.85, TAU - 0.10, 36, Color(0.26, 0.58, 0.48, 0.70), 2.4, true)

		for zd: Dictionary in zones:
			var zp: Vector2 = zd["pin"] as Vector2
			var pr: Rect2 = zd["plaque"] as Rect2
			var zid: String = str(zd["id"])
			var is_cur: bool = (CampaignState.current_zone_id == zid)

			var anchor_edge: Vector2 = Vector2(
				clampf(zp.x, pr.position.x + 24.0, pr.end.x - 24.0),
				pr.end.y if pr.get_center().y < zp.y else pr.position.y
			)
			overlay.draw_line(anchor_edge, zp, UIThemeBuilder.COL_BRONZE_GOLD if is_cur else Color(0.24, 0.19, 0.14, 0.76), 2.0, true)
			overlay.draw_circle(zp, 11.0, Color("#1A3C32") if is_cur else Color("#28211B"))
			overlay.draw_arc(zp, 11.5, 0.0, TAU, 24, UIThemeBuilder.COL_GILT_BRIGHT if is_cur else UIThemeBuilder.COL_BRONZE_GOLD, 2.2, true)
			overlay.draw_circle(zp, 5.2, Color("#68D8B2") if is_cur else UIThemeBuilder.COL_BRONZE_GOLD)

			overlay.draw_rect(pr, Color(0.12, 0.10, 0.09, 0.92) if is_cur else Color(0.15, 0.13, 0.11, 0.88), true)
			overlay.draw_rect(pr, UIThemeBuilder.COL_BRONZE_GOLD if is_cur else UIThemeBuilder.COL_BRONZE_DIM, false, 2.0 if is_cur else 1.5)
			overlay.draw_string(font, pr.position + Vector2(12.0, 26.0), str(zd["title"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UIThemeBuilder.COL_GILT_BRIGHT if is_cur else UIThemeBuilder.COL_XUAN_WARM)
			overlay.draw_string(font, pr.position + Vector2(12.0, 50.0), str(zd["sub"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#B9DFD0") if is_cur else Color("#C8BCA6"))

			if is_cur:
				var badge_r: Rect2 = Rect2(zp.x - 52.0, zp.y - 38.0, 104.0, 24.0)
				overlay.draw_rect(badge_r, Color(0.11, 0.24, 0.20, 0.94), true)
				overlay.draw_rect(badge_r, UIThemeBuilder.COL_GILT_BRIGHT, false, 1.5)
				overlay.draw_string(font, badge_r.position + Vector2(6.0, 18.0), "【当前所在】", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UIThemeBuilder.COL_GILT_BRIGHT)
	)
	map_stage.add_child(overlay)

	# 底部地脉石碑直达瞬行条（玩家点击任意已点亮石碑即可跨区直达，脱战可用）
	var ft_bar: PanelContainer = PanelContainer.new()
	var ft_sb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.13, 0.12, 0.11, 0.94), UIThemeBuilder.COL_BRONZE_DIM, 1, 5)
	ft_sb.content_margin_left = 14.0
	ft_sb.content_margin_right = 14.0
	ft_sb.content_margin_top = 6.0
	ft_sb.content_margin_bottom = 6.0
	ft_bar.add_theme_stylebox_override("panel", ft_sb)
	_card_vbox.add_child(ft_bar)

	var ft_hb: HBoxContainer = HBoxContainer.new()
	ft_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	ft_hb.add_theme_constant_override("separation", 10)
	ft_bar.add_child(ft_hb)
	ft_hb.add_child(_inline_lbl("◆ 地脉石碑瞬行：", 16, UIThemeBuilder.COL_BRONZE_GOLD))

	var map_steles: Array[Array] = [
		["stele_tingyu_gate", "tingyu_town", "stele_tingyu_gate", "听雨镇·北驿口"],
		["stele_temple_courtyard", "qinglan_pass", "stele_temple_courtyard", "青岚山道·破庙"],
		["stele_cave_mid", "cangmu_cave", "stele_cave_mid", "苍木古窟·中枢"],
		["stele_wolf_altar", "cangmu_cave", "stele_wolf_altar", "苍木古窟·灵枢坛"],
	]
	var unlocked_any: bool = false
	for sm: Array in map_steles:
		var sid: String = str(sm[0])
		var szone: String = str(sm[1])
		var sspawn: String = str(sm[2])
		var sname: String = str(sm[3])
		if not CampaignState.unlocked_steles.has(sid):
			continue
		unlocked_any = true
		var ft_btn: Button = Button.new()
		ft_btn.focus_mode = Control.FOCUS_NONE
		ft_btn.custom_minimum_size = Vector2(188.0, 38.0)
		ft_btn.text = "▶ " + sname
		UIThemeBuilder.apply_jade_primary_button(ft_btn, 12.0, 6.0)
		ft_btn.pressed.connect(func() -> void:
			if NotifyHub.combat_active:
				NotifyHub.push_explore_slip("交战受阻", "当前正处交战之中，暂不可借地脉石碑瞬行。", "combat")
				return
			close_modal()
			stele_teleport_selected.emit(szone, sspawn, sid)
		)
		ft_hb.add_child(ft_btn)
	if not unlocked_any:
		ft_hb.add_child(_inline_lbl("（尚未点亮任何引灵石碑，前往镇北驿口即可感应激活）", 16, Color("#B8B0A2")))


## ==================== 5. 云笈道卷存取 & 4 总线器物设置（剔除工程术语 · 卡片分签减负） ====================
func open_save_load_modal(allow_save: bool = true) -> void:
	_render_save_load_internal(allow_save, _save_filter)


func _render_save_load_internal(allow_save: bool, filter_mode: String) -> void:
	_open_base("save_load", Vector2(1100.0, 700.0))
	_save_filter = filter_mode
	var check_save: Dictionary = SaveManager.can_save_now()
	var can_write: bool = allow_save and bool(check_save.get("ok", false))
	_add_header("【云笈道卷 · 留存与重温】灵匣封存 · 原卷无损护持")

	var filter_hb: HBoxContainer = HBoxContainer.new()
	filter_hb.add_theme_constant_override("separation", 10)
	_card_vbox.add_child(filter_hb)
	for fpair: Array in [["all", "全部云笈"], ["manual", "亲笔手书卷 (20)"], ["auto", "天机自动留痕 (3)"]]:
		var fk: String = str(fpair[0])
		var fb: Button = _make_mode_tab_btn(str(fpair[1]), _save_filter == fk)
		fb.pressed.connect(func() -> void: _render_save_load_internal(allow_save, fk))
		filter_hb.add_child(fb)

	if allow_save and not can_write:
		var reason_k: String = str(check_save.get("reason_key", "MSG_SAVE_COMBAT_BLOCKED"))
		var reason_txt: String = tr(reason_k)
		if reason_txt == "MSG_SAVE_NARRATIVE_BLOCKED":
			reason_txt = "剧情演剧期间暂不可留存道卷"
		var warn_l: Label = _inline_lbl("◆ %s" % reason_txt, 17, UIThemeBuilder.COL_CINNABAR_RED)
		warn_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		warn_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		filter_hb.add_child(warn_l)

	if allow_save and can_write and _pending_overwrite_slot > 0:
		var ov_bar: PanelContainer = PanelContainer.new()
		ov_bar.add_theme_stylebox_override("panel", UIThemeBuilder.make_ebony_box(Color(0.24, 0.13, 0.11, 0.96), UIThemeBuilder.COL_BRONZE_GOLD, 2, 5))
		_card_vbox.add_child(ov_bar)
		var ov_hb: HBoxContainer = HBoxContainer.new()
		ov_hb.add_theme_constant_override("separation", 12)
		ov_bar.add_child(ov_hb)
		var ov_lbl: Label = _ink_lbl("◆ 覆写确认：手书道卷 第%02d卷 已有旧录，确认以当前进度覆盖写入？（旧卷将自动轮转至 .bak 备份）" % _pending_overwrite_slot, 16, UIThemeBuilder.COL_XUAN_WARM)
		ov_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ov_hb.add_child(ov_lbl)
		var ov_slot: int = _pending_overwrite_slot
		var ov_yes: Button = Button.new()
		ov_yes.text = "确认覆盖写入"
		ov_yes.focus_mode = Control.FOCUS_NONE
		UIThemeBuilder.apply_jade_primary_button(ov_yes, 14.0, 6.0)
		ov_yes.pressed.connect(func() -> void:
			_pending_overwrite_slot = -1
			SaveManager.save_manual_slot(ov_slot)
			_render_save_load_internal(allow_save, _save_filter)
		)
		ov_hb.add_child(ov_yes)
		var ov_no: Button = Button.new()
		ov_no.text = "取消"
		ov_no.focus_mode = Control.FOCUS_NONE
		ov_no.pressed.connect(func() -> void:
			_pending_overwrite_slot = -1
			_render_save_load_internal(allow_save, _save_filter)
		)
		ov_hb.add_child(ov_no)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_card_vbox.add_child(scroll)

	var list_v: VBoxContainer = VBoxContainer.new()
	list_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_v.add_theme_constant_override("separation", 8)
	scroll.add_child(list_v)

	for entry: Dictionary in SaveManager.list_all_slots():
		var sid: String = str(entry.get("slot_id", ""))
		var is_auto: bool = bool(entry.get("is_auto", false))
		if _save_filter == "manual" and is_auto:
			continue
		if _save_filter == "auto" and not is_auto:
			continue
		var status: String = str(entry.get("status", "empty"))

		var row_p: PanelContainer = PanelContainer.new()
		var rsb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(
			Color(0.14, 0.13, 0.12, 0.96) if status != "empty" else Color(0.12, 0.11, 0.10, 0.88),
			UIThemeBuilder.COL_CINNABAR_RED if status == "corrupted" else (UIThemeBuilder.COL_BRONZE_GOLD if status == "valid" else UIThemeBuilder.COL_BRONZE_DIM),
			1, 5
		)
		rsb.content_margin_left = 14.0
		rsb.content_margin_right = 14.0
		rsb.content_margin_top = 8.0
		rsb.content_margin_bottom = 8.0
		row_p.add_theme_stylebox_override("panel", rsb)
		list_v.add_child(row_p)

		var hb: HBoxContainer = HBoxContainer.new()
		hb.add_theme_constant_override("separation", 14)
		row_p.add_child(hb)

		var slot_badge: String = ""
		if is_auto:
			slot_badge = "【自动道卷 · 第%d卷】" % maxi(1, int(sid.trim_prefix("auto_")))
		else:
			slot_badge = "【手书道卷 · 第%02d卷】" % maxi(1, int(sid.trim_prefix("slot_")))

		var desc_txt: String = slot_badge + "  "
		if status == "empty":
			desc_txt += "—— 素帛待书 ——"
		elif status == "corrupted":
			desc_txt += "【印信受损 · 原卷已封存保护】" + ("（可由天机备份恢复）" if bool(entry.get("has_backup", false)) else "")
		else:
			var mins: int = int(floor(float(int(entry.get("playtime_sec", 0))) / 60.0))
			desc_txt += "%s  ·  %s  ·  灵石 %d  ·  游历 %d 分钟" % [
				str(entry.get("location", "")),
				str(entry.get("realm", "")),
				int(entry.get("spirit_stones", 0)),
				mins,
			]

		var slbl: Label = Label.new()
		slbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slbl.text = desc_txt
		slbl.add_theme_font_size_override("font_size", 17)
		slbl.add_theme_color_override("font_color", UIThemeBuilder.COL_CINNABAR_RED if status == "corrupted" else (UIThemeBuilder.COL_XUAN_WARM if status == "valid" else Color("#9C9386")))
		hb.add_child(slbl)

		if not is_auto and allow_save:
			var num_idx: int = int(sid.trim_prefix("slot_"))
			var save_b: Button = Button.new()
			save_b.text = "写入此卷"
			save_b.focus_mode = Control.FOCUS_NONE
			save_b.custom_minimum_size = Vector2(108.0, 38.0)
			UIThemeBuilder.apply_jade_primary_button(save_b, 14.0, 7.0)
			save_b.disabled = (not can_write) or (status == "corrupted")
			save_b.pressed.connect(func() -> void:
				if status == "valid":
					_pending_overwrite_slot = num_idx
					_render_save_load_internal(allow_save, _save_filter)
				else:
					_pending_overwrite_slot = -1
					SaveManager.save_manual_slot(num_idx)
					_render_save_load_internal(allow_save, _save_filter)
			)
			hb.add_child(save_b)

		var load_b: Button = Button.new()
		load_b.text = "展卷读取"
		load_b.focus_mode = Control.FOCUS_NONE
		load_b.disabled = (status == "empty")
		load_b.pressed.connect(func() -> void:
			_pending_overwrite_slot = -1
			var lres: Dictionary = SaveManager.load_slot(sid, false)
			if bool(lres.get("ok", false)):
				close_modal()
				save_loaded_reload_zone.emit()
		)
		hb.add_child(load_b)


func open_settings_modal() -> void:
	_open_base("settings", Vector2(1180.0, 740.0))
	_add_header("【器物与音律设置】丝竹声道 · 舒适护目 · 键位定制")

	var cols: HBoxContainer = HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 20)
	_card_vbox.add_child(cols)

	# 左栏：分匣收纳「四声道音律」与「舒适无障碍/难度」
	var lv: VBoxContainer = VBoxContainer.new()
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 10)
	cols.add_child(lv)

	var audio_card: PanelContainer = PanelContainer.new()
	var ac_sb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.84, 0.79, 0.70, 0.92), Color("#7D6339"), 1, 5)
	ac_sb.content_margin_left = 14.0
	ac_sb.content_margin_right = 14.0
	ac_sb.content_margin_top = 8.0
	ac_sb.content_margin_bottom = 8.0
	audio_card.add_theme_stylebox_override("panel", ac_sb)
	lv.add_child(audio_card)

	var ac_vb: VBoxContainer = VBoxContainer.new()
	ac_vb.add_theme_constant_override("separation", 6)
	audio_card.add_child(ac_vb)
	ac_vb.add_child(_ink_lbl("◆ 丝竹音律四声道：", 18, Color("#5A3320")))
	_add_slider_row(ac_vb, "主音量总控", SaveManager.master_volume, func(v: float) -> void:
		SaveManager.master_volume = v
		_schedule_settings_save()
	)
	_add_slider_row(ac_vb, "山水民乐 (BGM)", SaveManager.bgm_volume, func(v: float) -> void:
		SaveManager.bgm_volume = v
		_schedule_settings_save()
	)
	_add_slider_row(ac_vb, "斗法金石 (SFX)", SaveManager.combat_sfx_volume, func(v: float) -> void:
		SaveManager.combat_sfx_volume = v
		_schedule_settings_save()
	)
	_add_slider_row(ac_vb, "烟雨器物 (UI)", SaveManager.ambient_ui_volume, func(v: float) -> void:
		SaveManager.ambient_ui_volume = v
		_schedule_settings_save()
	)

	var mute_hb: HBoxContainer = HBoxContainer.new()
	mute_hb.add_theme_constant_override("separation", 18)
	ac_vb.add_child(mute_hb)

	var mute_cb: CheckBox = CheckBox.new()
	mute_cb.text = "总静音"
	mute_cb.button_pressed = SaveManager.master_muted
	mute_cb.focus_mode = Control.FOCUS_NONE
	mute_cb.toggled.connect(func(on: bool) -> void:
		SaveManager.master_muted = on
		SaveManager.save_settings()
	)
	mute_hb.add_child(mute_cb)

	var bg_mute_cb: CheckBox = CheckBox.new()
	bg_mute_cb.text = "窗口切后台时自动静音"
	bg_mute_cb.button_pressed = SaveManager.mute_on_unfocus
	bg_mute_cb.focus_mode = Control.FOCUS_NONE
	bg_mute_cb.toggled.connect(func(on: bool) -> void:
		SaveManager.mute_on_unfocus = on
		SaveManager.save_settings()
	)
	mute_hb.add_child(bg_mute_cb)

	var comf_card: PanelContainer = PanelContainer.new()
	comf_card.add_theme_stylebox_override("panel", ac_sb.duplicate())
	lv.add_child(comf_card)
	var cf_vb: VBoxContainer = VBoxContainer.new()
	cf_vb.add_theme_constant_override("separation", 6)
	comf_card.add_child(cf_vb)
	cf_vb.add_child(_ink_lbl("◆ 舒适护目与问道难度（随时可调）：", 18, Color("#5A3320")))
	_add_slider_row(cf_vb, "受击震屏幅度", SaveManager.screen_shake_pct, func(v: float) -> void:
		SaveManager.screen_shake_pct = v
		_schedule_settings_save()
	)

	var a11y_hb: HBoxContainer = HBoxContainer.new()
	a11y_hb.add_theme_constant_override("separation", 14)
	cf_vb.add_child(a11y_hb)

	var rm_cb: CheckBox = CheckBox.new()
	rm_cb.text = "减弱动态与闪光效果"
	rm_cb.button_pressed = SaveManager.reduced_motion
	rm_cb.focus_mode = Control.FOCUS_NONE
	rm_cb.toggled.connect(func(on: bool) -> void:
		SaveManager.reduced_motion = on
		SaveManager.save_settings()
	)
	a11y_hb.add_child(rm_cb)

	var cb_dual: CheckBox = CheckBox.new()
	cb_dual.text = "色盲双编码（五行符号+文字）"
	cb_dual.button_pressed = SaveManager.colorblind_dual_code
	cb_dual.focus_mode = Control.FOCUS_NONE
	cb_dual.toggled.connect(func(on: bool) -> void:
		SaveManager.colorblind_dual_code = on
		SaveManager.save_settings()
	)
	a11y_hb.add_child(cb_dual)

	var diff_hb: HBoxContainer = HBoxContainer.new()
	diff_hb.add_theme_constant_override("separation", 8)
	cf_vb.add_child(diff_hb)
	for dpair: Array in [["ask_heart", "问心(剧情)"], ["cultivation", "修行(标准)"], ["tribulation", "渡劫(苦修)"]]:
		var dk: String = str(dpair[0])
		var db: Button = Button.new()
		db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		db.focus_mode = Control.FOCUS_NONE
		db.text = ("★ " if CampaignState.difficulty == dk else "") + str(dpair[1])
		db.pressed.connect(func() -> void:
			CampaignState.difficulty = dk
			open_settings_modal()
		)
		diff_hb.add_child(db)

	if not is_standalone_on_title:
		var sys_hb: HBoxContainer = HBoxContainer.new()
		sys_hb.add_theme_constant_override("separation", 10)
		lv.add_child(sys_hb)

		var save_nav_btn: Button = Button.new()
		save_nav_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		save_nav_btn.custom_minimum_size = Vector2(0.0, 42.0)
		save_nav_btn.text = "云笈道卷（存 / 读档）"
		save_nav_btn.focus_mode = Control.FOCUS_NONE
		UIThemeBuilder.apply_jade_primary_button(save_nav_btn, 16.0, 8.0)
		save_nav_btn.pressed.connect(func() -> void:
			_flush_settings_save()
			open_save_load_modal(true)
		)
		sys_hb.add_child(save_nav_btn)

		var title_btn: Button = Button.new()
		title_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_btn.custom_minimum_size = Vector2(0.0, 42.0)
		title_btn.text = "合卷返回标题主画卷"
		title_btn.focus_mode = Control.FOCUS_NONE
		title_btn.pressed.connect(func() -> void:
			close_modal()
			return_to_title_requested.emit()
		)
		sys_hb.add_child(title_btn)

	# 右栏：乌木铜键帽映射匣（全量可改键 ScrollContainer）
	var right_card: PanelContainer = PanelContainer.new()
	right_card.custom_minimum_size = Vector2(520.0, 560.0)
	var rc_sb: StyleBoxFlat = UIThemeBuilder.make_ebony_box(Color(0.14, 0.12, 0.11, 0.96), UIThemeBuilder.COL_BRONZE_DIM, 2, 6)
	rc_sb.content_margin_left = 16.0
	rc_sb.content_margin_right = 16.0
	rc_sb.content_margin_top = 12.0
	rc_sb.content_margin_bottom = 12.0
	right_card.add_theme_stylebox_override("panel", rc_sb)
	cols.add_child(right_card)

	var rv: VBoxContainer = VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	right_card.add_child(rv)

	rv.add_child(_ink_lbl("◆ 键鼠热键谱（点击铜键即可重绑 · Esc 取消）：", 19, UIThemeBuilder.COL_BRONZE_GOLD))
	_rebind_status_lbl = _ink_lbl("注：Space 禁绑对话，Enter 锁定【推进对话】，F1-F4/Esc 保留。", 16, Color("#9EE0C4"))
	rv.add_child(_rebind_status_lbl)

	var kb_scroll: ScrollContainer = ScrollContainer.new()
	kb_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	kb_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rv.add_child(kb_scroll)

	var kb_list: VBoxContainer = VBoxContainer.new()
	kb_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kb_list.add_theme_constant_override("separation", 5)
	kb_scroll.add_child(kb_list)

	var rebind_rows: Array[Array] = [
		["move_up", "上行移动 (W)"],
		["move_down", "下行移动 (S)"],
		["move_left", "左行移动 (A)"],
		["move_right", "右行移动 (D)"],
		["dash_evade", "剑影瞬身闪避 (Shift)"],
		["tactical_pause", "战场【战术凝时】 (Space)"],
		["cycle_target", "切换锁定敌方 (Tab)"],
		["skill_1", "五行剑招 一式 (1)"],
		["skill_2", "五行剑招 二式 (2)"],
		["skill_3", "五行剑招 三式 (3)"],
		["skill_4", "五行剑招 四式 (4)"],
		["skill_q", "打断 / 封脉 / 助阵 (Q)"],
		["skill_e", "职责招牌 / 助阵 (E)"],
		["skill_r", "本命法宝绝技 (R)"],
		["skill_g", "双人羁绊合击 (G)"],
		["pill_5", "快捷丹药槽一 (5)"],
		["pill_6", "快捷丹药槽二 (6)"],
		["interact", "场景交互 / 破禁 (F)"],
		["world_map", "青岚舆图 (M)"],
		["drawer_z", "左下收纳匣 (Z)"],
		["casket_cultivation", "修行·兵甲 (C)"],
		["casket_specialization", "心法·阵法 (N)"],
		["casket_inventory", "行囊·剑匣 (B)"],
		["casket_journal", "问道手札 (J)"],
	]
	_rebind_btns.clear()
	_rebind_action_cn = {
		"dialogue_confirm": "推进对话 (Enter)",
		"RESERVED_SYSTEM_KEY": "系统保留键（Esc/F1-F4/修饰键）",
	}
	for rpair: Array in rebind_rows:
		var act_id: String = str(rpair[0])
		var act_label: String = str(rpair[1])
		_rebind_action_cn[act_id] = act_label
		var khb: HBoxContainer = HBoxContainer.new()
		kb_list.add_child(khb)
		var klbl: Label = _ink_lbl(act_label, 16, UIThemeBuilder.COL_XUAN_WARM)
		klbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		khb.add_child(klbl)
		var kbtn: Button = Button.new()
		kbtn.focus_mode = Control.FOCUS_NONE
		kbtn.custom_minimum_size = Vector2(132.0, 32.0)
		kbtn.text = "请按键..." if _rebinding_action == act_id else InputRouter.get_key_label(act_id)
		_rebind_btns[act_id] = kbtn
		kbtn.pressed.connect(func() -> void:
			_rebinding_action = act_id
			InputRouter.rebinding_active = true
			for bk_var: Variant in _rebind_btns.keys():
				var bk: String = str(bk_var)
				var bref: Button = _rebind_btns[bk] as Button
				if bref != null and is_instance_valid(bref):
					bref.text = "请按键..." if bk == act_id else InputRouter.get_key_label(bk)
			_rebind_status_lbl.text = "请按下新按键绑定【%s】（按 Esc 取消）..." % act_label
			_rebind_status_lbl.add_theme_color_override("font_color", UIThemeBuilder.COL_BRONZE_GOLD)
		)
		khb.add_child(kbtn)

	var reset_kb: Button = Button.new()
	reset_kb.text = "恢复出厂黄金键位"
	reset_kb.focus_mode = Control.FOCUS_NONE
	reset_kb.pressed.connect(func() -> void:
		_rebinding_action = ""
		InputRouter.rebinding_active = false
		InputRouter.reset_default_keybinds()
		SaveManager.save_settings()
		open_settings_modal()
	)
	rv.add_child(reset_kb)


func open_chapter_complete_modal() -> void:
	_open_base("chapter_done", Vector2(920.0, 560.0))
	_add_header("【第一卷 · 山雨欲来风满楼 · 圆满收卷】")

	var choice: String = str(CampaignState.world_flags.get("marrow_choice", "scatter"))
	var seal_txt: String = "朱砂签 ·【纳髓入匣】（执道孤峰，直破炼气二层）" if choice == "absorb" else "朱砂签 ·【一念化雨】（悬壶济镇，无瑕炼气二层）"

	var summary: Label = _ink_lbl(
		"恭喜道友打通《尘缘问道》第一章青岚境精品垂直切片！\n\n"
		+ "◆ 当前修为：炼气二层（天道无瑕道基 · 寿元 120 载）\n"
		+ "◆ 本章道心烙印：%s\n" % seal_txt
		+ "◆ 同道羁绊：沈清禾（%s） · 裴照（%s）\n" % [
			tr(CampaignState.BOND_TIER_KEYS[clampi(int(CampaignState.companion_bonds.get("shen_qinghe", 1)) - 1, 0, 4)]),
			tr(CampaignState.BOND_TIER_KEYS[clampi(int(CampaignState.companion_bonds.get("pei_zhao", 1)) - 1, 0, 4)])
		]
		+ "\n您可合卷继续在青岚三连箱庭自由游历、炼丹、探索支线并留存道卷，以待第二章【青云境 · 云台冷眼试青锋】开启！",
		19, UIThemeBuilder.COL_INK_DARK
	)
	_card_vbox.add_child(summary)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 24)
	_card_vbox.add_child(hb)

	var cont_b: Button = Button.new()
	cont_b.text = "继续游历青岚境"
	cont_b.focus_mode = Control.FOCUS_NONE
	cont_b.pressed.connect(close_modal)
	hb.add_child(cont_b)

	var title_b: Button = Button.new()
	title_b.text = "留存自动道卷并返回标题"
	title_b.focus_mode = Control.FOCUS_NONE
	title_b.pressed.connect(func() -> void:
		SaveManager.save_rolling_auto()
		close_modal()
		return_to_title_requested.emit()
	)
	hb.add_child(title_b)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _brew_running:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				_adjust_brew_heat(0.06)
			elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_adjust_brew_heat(-0.06)
			return
		elif event is InputEventKey:
			var kev_b: InputEventKey = event as InputEventKey
			if kev_b.pressed and not kev_b.echo:
				var kc_b: Key = kev_b.physical_keycode if kev_b.physical_keycode != KEY_NONE else kev_b.keycode
				var k_mudra_e: Key = int(InputRouter.keybinds.get("skill_e", KEY_E)) as Key
				var k_mudra_w: Key = int(InputRouter.keybinds.get("move_up", KEY_W)) as Key
				if kc_b == k_mudra_e or kc_b == k_mudra_w:
					_cast_brew_stabilize_mudra()
					get_viewport().set_input_as_handled()
					return

	if _rebinding_action != "" and event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		if kev.pressed and not kev.echo:
			var code: Key = kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode
			if code == KEY_ESCAPE:
				_rebinding_action = ""
				InputRouter.rebinding_active = false
				open_settings_modal()
			else:
				var res: Dictionary = InputRouter.rebind_action(_rebinding_action, int(code))
				if bool(res.get("ok", false)):
					_rebinding_action = ""
					InputRouter.rebinding_active = false
					SaveManager.save_settings()
					open_settings_modal()
				else:
					var conf_code: String = str(res.get("conflict", ""))
					var conf_txt: String = str(_rebind_action_cn.get(conf_code, conf_code))
					_rebind_status_lbl.text = "【键位冲突】该键已被【%s】占用，请换用其他键！（按 Esc 取消）" % conf_txt
					_rebind_status_lbl.add_theme_color_override("font_color", UIThemeBuilder.COL_CINNABAR_RED)
			get_viewport().set_input_as_handled()


func _add_slider_row(parent: VBoxContainer, label_txt: String, init_val: float, on_change: Callable) -> void:
	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	parent.add_child(hb)
	var l: Label = _ink_lbl("%s (%d%%)" % [label_txt, int(round(init_val * 100.0))], 16, UIThemeBuilder.COL_INK_DARK)
	l.custom_minimum_size = Vector2(228.0, 28.0)
	hb.add_child(l)
	var sl: HSlider = HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = init_val
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.value_changed.connect(func(v: float) -> void:
		l.text = "%s (%d%%)" % [label_txt, int(round(v * 100.0))]
		on_change.call(v)
	)
	hb.add_child(sl)


func _ink_lbl(txt: String, fsize: int, col: Color) -> Label:
	var l: Label = Label.new()
	l.text = txt
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", maxi(UIThemeBuilder.FS_MIN, fsize))
	l.add_theme_color_override("font_color", col)
	return l


func _inline_lbl(txt: String, fsize: int, col: Color) -> Label:
	var l: Label = Label.new()
	l.text = txt
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", maxi(UIThemeBuilder.FS_MIN, fsize))
	l.add_theme_color_override("font_color", col)
	return l
