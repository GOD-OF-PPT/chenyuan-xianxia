class_name QinglanWorld
extends Node2D
## 第三层青岚境三连无缝箱庭主世界控制器（听雨镇&药庐 <-> 风雨山道&破庙 <-> 苍木灵枢古窟）
## 严格对齐 docs/design/12-exploration-and-levels.md 与 20-art-bible.md 第 5 节：
## - Layer 0 远景视差山水 / Layer 1 无缝矿物地表与道路 / Layer 2 Y-Sort 独立建筑树木遮挡 55% 半透 / Layer 3 斜风雨丝氛围
## - 完整串联：左键点选框选、右键自动平砍/走位/交互、Space 战术凝时、F 键破除火木水五行禁制与回环石门、三层叙事演出与动态民乐。

const ZONE_BOUNDS: Rect2 = Rect2(0.0, 0.0, 2400.0, 1400.0)
const CAM_ZOOM_MIN: float = 1.00
const CAM_ZOOM_DEFAULT: float = 1.35
const CAM_ZOOM_MAX: float = 1.85
const CAM_ZOOM_STEP: float = 0.12

var _audio: AudioDirector
var _camera: Camera2D
var _user_zoom_target: float = CAM_ZOOM_DEFAULT
var _cur_zoom: float = CAM_ZOOM_DEFAULT
var _zoom_pulse: float = 0.0
var _zoom_pulse_timer: float = 0.0
var _zoom_pulse_duration: float = 0.55
var _last_applied_zoom: float = CAM_ZOOM_DEFAULT
var _parallax_bg: Sprite2D
var _ground_layer: Node2D
var _ground_base_sub: Node2D
var _road_feather_sub: Node2D
var _road_stone_sub: Node2D
var _road_curb_sub: Node2D
var _ground_decor_layer: Node2D
var _stage_3d: QinglanStage3D = null
var _ysort_root: Node2D
var _ground_vfx: CombatVfxOverlay
var _sky_vfx: CombatVfxOverlay
var _rain_overlay: Node2D
var _mood_modulate: CanvasModulate
var _combat_ctrl: RtwpCombatController
var _lmb_combo_hold_timer: float = 0.0

## UI 层（挂载在 CanvasLayer 10）
var _ui_canvas: CanvasLayer
var _hud: CombatHud
var _casket: DaoCasketPanel
var _modals: WorldModals
var _narrative: NarrativeStage
var _recap_scroll: DefeatRecapScroll
var _notify_overlay: NotificationOverlay
var _cutin_3d: CinematicCutin3D = null

## 场景内可遮挡建筑树木、可交互器物、过图传送带与小地图轮廓缓存
var _occluder_sprites: Array[Dictionary] = [] # [{sprite: Sprite2D, rect: Rect2}]
var _interactables: Array[Dictionary] = []    # [{id, kind, pos, radius, title, sprite, obstacle_idx}]
var _zone_portals: Array[Dictionary] = []     # [{rect: Rect2, target_zone: String, target_spawn: String, label: String}]
var _portal_markers: Array[Node2D] = []
var _npc_actors: Array[BattleActor] = []
var _mm_roads: Array[PackedVector2Array] = []
var _mm_buildings: Array[Rect2] = []
var _mm_steles: Array[Vector2] = []
var _mm_portals: Array[Vector2] = []

## 鼠标左键拖拽框选状态
var _lmb_down: bool = false
var _lmb_start_screen: Vector2 = Vector2.ZERO
var _is_dragging_box: bool = false

## 环境气泡与鼠标指针缓存
var _bark_cooldown: float = 4.0
var _rain_streaks: Array[Vector2] = []
var _cursor_normal: Texture2D = null
var _cursor_attack: Texture2D = null
var _cursor_interact: Texture2D = null
var _current_cursor_mode: int = -1
var _hover_outline_shader: Shader = null
var _wet_bluestone_shader: Shader = null
var _light_radial_tex: Texture2D = null
var _fg_bamboo_tex: Texture2D = null
var _fg_cave_stalactite_tex: Texture2D = null
var _alt_nameplate_overlay: Node2D = null
var _xuan_nameplate_tex: Texture2D = null
var _hovered_interactable_id: String = ""
var _hover_fresh_clock: float = 0.0
var _alt_key_down: bool = false
var _tex_hit_images: Dictionary = {}
var _fg_bamboo_leaves: Array[Dictionary] = []
var _zone_point_lights: Array[Dictionary] = []
var _wet_road_materials: Array[ShaderMaterial] = []
var _light_flicker_clock: float = 0.0
var _env_ground_fx_overlay: Node2D = null
var _interact_bagua_tex: Texture2D = null
var _puddle_zones: Array[Vector2] = []
var _eave_drip_points: Array[Vector2] = []
var _reactive_foliage: Array[Dictionary] = []
var _env_step_rings: Array[Dictionary] = []
var _bound_footstep_ids: Dictionary = {}
var _eave_drip_timer: float = 0.0
var _env_anim_clock: float = 0.0
var _tea_spy_actor: BattleActor = null
var _sick_villager_actor: BattleActor = null
var _canal_water_canvas: Node2D = null
var _ink_mist_tex: Texture2D = null
var _cliff_edge_tex: Texture2D = null
var _ravine_gorge_tex: Texture2D = null
var _distant_peak_tex: Texture2D = null
var _cliff_mist_nodes: Array[Dictionary] = []
var _pending_auto_interact: Dictionary = {}
var _zone_fade_rect: ColorRect = null
var _zone_fade_tween: Tween = null
var _recap_return_on_modal_close: bool = false
var _last_defeat_recap: Dictionary = {}


func _ready() -> void:
	if ResourceLoader.exists("res://src/presentation/shaders/hover_outline.gdshader"):
		_hover_outline_shader = load("res://src/presentation/shaders/hover_outline.gdshader") as Shader
	if ResourceLoader.exists("res://src/presentation/shaders/wet_bluestone.gdshader"):
		_wet_bluestone_shader = load("res://src/presentation/shaders/wet_bluestone.gdshader") as Shader
	if ResourceLoader.exists("res://assets/world/light_radial_soft.png"):
		_light_radial_tex = load("res://assets/world/light_radial_soft.png") as Texture2D
	if ResourceLoader.exists("res://assets/world/fg_bamboo_leaf.png"):
		_fg_bamboo_tex = load("res://assets/world/fg_bamboo_leaf.png") as Texture2D
	if ResourceLoader.exists("res://assets/world/fg_cave_stalactite.png"):
		_fg_cave_stalactite_tex = load("res://assets/world/fg_cave_stalactite.png") as Texture2D
	if ResourceLoader.exists("res://assets/ui/frames/casket_xuan_nameplate.png"):
		_xuan_nameplate_tex = load("res://assets/ui/frames/casket_xuan_nameplate.png") as Texture2D
	if ResourceLoader.exists("res://assets/vfx/vfx_cast_bagua_jade.png"):
		_interact_bagua_tex = load("res://assets/vfx/vfx_cast_bagua_jade.png") as Texture2D
	if ResourceLoader.exists("res://assets/vfx/vfx_ink_cloud_mist.png"):
		_ink_mist_tex = load("res://assets/vfx/vfx_ink_cloud_mist.png") as Texture2D
	if ResourceLoader.exists("res://assets/world/prop_cliff_edge_modular.png"):
		_cliff_edge_tex = load("res://assets/world/prop_cliff_edge_modular.png") as Texture2D
	if ResourceLoader.exists("res://assets/world/prop_ravine_waterfall_gorge.png"):
		_ravine_gorge_tex = load("res://assets/world/prop_ravine_waterfall_gorge.png") as Texture2D
	if ResourceLoader.exists("res://assets/world/prop_distant_sword_peak.png"):
		_distant_peak_tex = load("res://assets/world/prop_distant_sword_peak.png") as Texture2D
	_load_custom_cursors()
	_build_scene_layers()
	_build_ui_layers()
	_connect_global_signals()
	var use_exact_saved: bool = CampaignState.pending_load_use_saved_pos
	CampaignState.pending_load_use_saved_pos = false
	load_zone(CampaignState.current_zone_id, "" if use_exact_saved else CampaignState.current_spawn_tag, true)


func _load_custom_cursors() -> void:
	if ResourceLoader.exists("res://assets/ui/cursors/cursor_jade_pin.png"):
		_cursor_normal = load("res://assets/ui/cursors/cursor_jade_pin.png") as Texture2D
	if ResourceLoader.exists("res://assets/ui/cursors/cursor_bronze_sword.png"):
		_cursor_attack = load("res://assets/ui/cursors/cursor_bronze_sword.png") as Texture2D
	if ResourceLoader.exists("res://assets/ui/cursors/cursor_spirit_hand.png"):
		_cursor_interact = load("res://assets/ui/cursors/cursor_spirit_hand.png") as Texture2D
	_set_cursor_mode(0)


func _set_cursor_mode(mode: int) -> void:
	if _current_cursor_mode == mode:
		return
	_current_cursor_mode = mode
	var tex: Texture2D = _cursor_normal
	if mode == 1 and _cursor_attack != null:
		tex = _cursor_attack
	elif mode == 2 and _cursor_interact != null:
		tex = _cursor_interact
	if tex != null:
		Input.set_custom_mouse_cursor(tex, Input.CURSOR_ARROW, Vector2(2.0, 2.0))


func _build_scene_layers() -> void:
	_audio = AudioDirector.new()
	add_child(_audio)

	# Layer 0：远景底图（3D 舞台启用时由 WorldEnvironment 与 3D 远景承接）
	var bg_canvas: CanvasLayer = CanvasLayer.new()
	bg_canvas.layer = -2
	add_child(bg_canvas)
	_parallax_bg = Sprite2D.new()
	_parallax_bg.centered = false
	if ResourceLoader.exists("res://assets/cg/title_qianli_jiangshan.png"):
		_parallax_bg.texture = load("res://assets/cg/title_qianli_jiangshan.png") as Texture2D
	_parallax_bg.scale = Vector2(1.12, 1.12)
	_parallax_bg.visible = false
	bg_canvas.add_child(_parallax_bg)

	# Layer 1 / 1.5：保留逻辑多边形供表面材质判定与路径查询，视觉完全由 QinglanStage3D 100% 接管
	_ground_layer = Node2D.new()
	_ground_layer.modulate = Color(1.0, 1.0, 1.0, 0.0)
	add_child(_ground_layer)

	_ground_decor_layer = Node2D.new()
	_ground_decor_layer.modulate = Color(1.0, 1.0, 1.0, 0.0)
	add_child(_ground_decor_layer)

	# 原生 Godot 4.3 全代码 3D 三渲二仙侠世界主舞台
	_stage_3d = QinglanStage3D.new()
	_stage_3d.name = "QinglanStage3D"
	add_child(_stage_3d)

	# Layer 1.6：独立地表互动水波/屋檐滴水/落步尘烟/器物近距灵韵阵环层（UNSHADED，叠映于 3D 地面之上）
	_env_ground_fx_overlay = Node2D.new()
	_env_ground_fx_overlay.name = "EnvGroundFxOverlay"
	var env_fx_mat: CanvasItemMaterial = CanvasItemMaterial.new()
	env_fx_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_env_ground_fx_overlay.material = env_fx_mat
	_env_ground_fx_overlay.draw.connect(_draw_env_ground_fx)
	add_child(_env_ground_fx_overlay)

	# 地面危招朱砂阵纹与走位路径层（数据与 UNSHADED 契约保底；3D 舞台启用时地面贴花由 QinglanStage3D GroundDecalRoot3D 承接）
	_ground_vfx = CombatVfxOverlay.new()
	_ground_vfx.is_ground_layer = true
	_ground_vfx.defer_ground_to_3d = (_stage_3d != null)
	add_child(_ground_vfx)
	if _stage_3d != null:
		_stage_3d.bind_ground_vfx_overlay(_ground_vfx)

	# Layer 2：核心 Y-Sort 实体深度排序与头顶题签/气泡挂载层
	_ysort_root = Node2D.new()
	_ysort_root.y_sort_enabled = true
	add_child(_ysort_root)

	# 空中粒子、打断古篆交叉标与预排连线层（3D 舞台启用时自动去重 2D 刀光/飞剑/波浪贴图，消除双影叠加）
	_sky_vfx = CombatVfxOverlay.new()
	_sky_vfx.is_ground_layer = false
	_sky_vfx.use_3d_stage_dedup = (_stage_3d != null)
	add_child(_sky_vfx)

	# Alt 键场景交互器物与 NPC 旧宣纸题签层（挂载在 _ysort_root 之外，z_index = 8，UNSHADED 保持高对比可读）
	_alt_nameplate_overlay = Node2D.new()
	_alt_nameplate_overlay.z_index = 8
	var np_mat: CanvasItemMaterial = CanvasItemMaterial.new()
	np_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_alt_nameplate_overlay.material = np_mat
	_alt_nameplate_overlay.draw.connect(_draw_alt_xuan_nameplates)
	add_child(_alt_nameplate_overlay)

	# Layer 3：由 QinglanStage3D 内 CPUParticles3D 立体斜风雨丝与飘叶承接
	_rain_overlay = Node2D.new()
	_rain_overlay.z_index = 20
	_rain_overlay.visible = false
	_rain_overlay.draw.connect(_draw_atmosphere_rain)
	add_child(_rain_overlay)
	for _i: int in range(95):
		_rain_streaks.append(Vector2(randf_range(0.0, 2400.0), randf_range(0.0, 1400.0)))

	_mood_modulate = CanvasModulate.new()
	_mood_modulate.color = Color.WHITE
	add_child(_mood_modulate)

	_camera = Camera2D.new()
	_camera.limit_left = 0
	_camera.limit_top = 0
	_camera.limit_right = int(ZONE_BOUNDS.size.x)
	_camera.limit_bottom = int(ZONE_BOUNDS.size.y)
	_camera.position_smoothing_enabled = true
	_camera.position_smoothing_speed = 7.5
	_camera.zoom = Vector2(CAM_ZOOM_DEFAULT, CAM_ZOOM_DEFAULT)
	_last_applied_zoom = CAM_ZOOM_DEFAULT
	add_child(_camera)

	_combat_ctrl = RtwpCombatController.new()
	_combat_ctrl.stage_3d = _stage_3d
	add_child(_combat_ctrl)


func _build_ui_layers() -> void:
	_ui_canvas = CanvasLayer.new()
	_ui_canvas.layer = 10
	add_child(_ui_canvas)

	_hud = CombatHud.new()
	_ui_canvas.add_child(_hud)

	_cutin_3d = CinematicCutin3D.new()
	_ui_canvas.add_child(_cutin_3d)

	_casket = DaoCasketPanel.new()
	_casket.audio_director = _audio
	_ui_canvas.add_child(_casket)

	_modals = WorldModals.new()
	_modals.audio_director = _audio
	_ui_canvas.add_child(_modals)

	_narrative = NarrativeStage.new()
	_narrative.audio_director = _audio
	_ui_canvas.add_child(_narrative)

	_recap_scroll = DefeatRecapScroll.new()
	_ui_canvas.add_child(_recap_scroll)

	_notify_overlay = NotificationOverlay.new()
	_notify_overlay.world_camera = _camera
	_ui_canvas.add_child(_notify_overlay)

	_zone_fade_rect = ColorRect.new()
	_zone_fade_rect.color = Color(0.04, 0.06, 0.06, 0.0)
	_zone_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_zone_fade_rect.visible = false
	_ui_canvas.add_child(_zone_fade_rect)
	UIThemeBuilder.bind_full_rect(_zone_fade_rect)


func _exit_tree() -> void:
	if InputRouter != null and InputRouter.camera_zoom_step.is_connected(_on_camera_zoom_step):
		InputRouter.camera_zoom_step.disconnect(_on_camera_zoom_step)


func _connect_global_signals() -> void:
	InputRouter.tactical_pause_toggled.connect(func() -> void: _combat_ctrl.toggle_tactical_pause())
	InputRouter.camera_zoom_step.connect(_on_camera_zoom_step)
	InputRouter.dash_evade_pressed.connect(func() -> void: _combat_ctrl.trigger_dash_evade(get_global_mouse_position(), ZONE_BOUNDS))
	InputRouter.skill_hotkey_pressed.connect(func(code: String) -> void: _combat_ctrl.trigger_hotkey_slot(code))
	InputRouter.party_select_pressed.connect(func(slot_n: int, dbl: bool) -> void: _combat_ctrl.switch_controlled_party_slot(slot_n, dbl))
	InputRouter.pet_skill_pressed.connect(func(pslot: int) -> void: _combat_ctrl.trigger_pet_manual_skill(pslot))
	InputRouter.target_tab_pressed.connect(func() -> void: _combat_ctrl.cycle_tab_enemy_target())
	InputRouter.interact_pressed.connect(_try_interact_nearest)
	InputRouter.map_toggled.connect(func() -> void:
		if _recap_scroll.visible or _narrative.visible:
			return
		if _modals.visible:
			_modals.close_modal()
		elif InputRouter.current_mode == InputRouter.MODE_WORLD_COMBAT:
			_modals.open_world_map_modal()
	)
	InputRouter.dao_casket_tab_requested.connect(func(tab_id: String) -> void:
		if _recap_scroll.visible or _narrative.visible:
			return
		if _modals.visible:
			_modals.close_modal()
		_casket.open_tab(tab_id)
	)
	InputRouter.escape_pressed.connect(_on_escape_key)
	InputRouter.alt_highlight_changed.connect(func(active: bool) -> void:
		if not active and not Input.is_key_pressed(KEY_ALT) and InputRouter.current_mode != InputRouter.MODE_WORLD_COMBAT:
			_alt_key_down = false
		_update_interact_prompt_and_cursor()
		if _alt_nameplate_overlay != null:
			_alt_nameplate_overlay.queue_redraw()
	)

	_hud.open_casket_requested.connect(func(tab_id: String) -> void:
		if _recap_scroll.visible or _narrative.visible:
			return
		_casket.open_tab(tab_id)
	)
	_hud.open_map_requested.connect(func() -> void:
		if _recap_scroll.visible or _narrative.visible:
			return
		_modals.open_world_map_modal()
	)
	_hud.open_save_modal_requested.connect(func() -> void:
		if _recap_scroll.visible or _narrative.visible:
			return
		_modals.open_save_load_modal(true)
	)
	_hud.open_settings_requested.connect(func() -> void:
		if _recap_scroll.visible or _narrative.visible:
			return
		_modals.open_settings_modal()
	)

	_casket.replay_cg_requested.connect(func(cg_id: String) -> void: _narrative.play_standalone_cg(cg_id))
	_casket.breakthrough_completed.connect(func(cid: String, r_name: String, g_id: String) -> void:
		if _cutin_3d != null:
			var eq_m: Dictionary = (CampaignState.party_members.get(cid, {}) as Dictionary).get("equipped", {}) as Dictionary
			var g_cn: String = "天道无瑕道基成！" if g_id == "flawless" else ("裂脉强渡 · 须炼洗髓灵露调养" if g_id == "cracked" else "地道稳固 · 周天贯通")
			var bt_anim: String = "skill_ult" if cid == "gu_changqing" else ("pei_starfall_ult" if cid == "pei_zhao" else "lotus_cast_release")
			_cutin_3d.play_cutin(cid, bt_anim, "境界破关 · %s" % r_name, g_cn, "#58A68C", eq_m, 1.05)
	)

	_modals.night_talk_selected.connect(func(dlg_id: String) -> void:
		_audio.play_special_bgm("res://assets/audio/bgm/bgm_night_qinglian.ogg", "night_talk")
		_narrative.start_dialogue(dlg_id, true)
	)
	_modals.stele_teleport_selected.connect(func(t_zone: String, t_spawn: String, _sid: String) -> void:
		load_zone(t_zone, t_spawn, false, true)
	)
	_modals.save_loaded_reload_zone.connect(func() -> void:
		_recap_return_on_modal_close = false
		CampaignState.pending_load_use_saved_pos = false
		load_zone(CampaignState.current_zone_id, "", true)
	)
	_modals.modal_closed.connect(func(_closed_kind: String) -> void:
		if _recap_return_on_modal_close:
			_recap_return_on_modal_close = false
			_recap_scroll.show_recap(_last_defeat_recap)
		elif _narrative != null and _narrative.visible:
			InputRouter.set_mode(InputRouter.MODE_DIALOGUE)
	)
	_modals.return_to_title_requested.connect(func() -> void:
		_recap_return_on_modal_close = false
		NotifyHub.clear_all_transient()
		_set_cursor_mode(0)
		get_tree().change_scene_to_file("res://src/presentation/ui/title_screen.tscn")
	)
	_modals.peddler_treasure_bought.connect(_on_peddler_treasure_bought)

	_narrative.dialogue_action_triggered.connect(_execute_dialogue_action)
	_narrative.dialogue_finished.connect(_on_dialogue_finished)
	_narrative.open_settings_requested.connect(func() -> void:
		_modals.open_settings_modal()
	)

	_combat_ctrl.encounter_cleared.connect(_on_encounter_cleared)
	_combat_ctrl.cinematic_3d_cutin_requested.connect(func(aid: String, astate: String, t_txt: String, s_txt: String, acc_hex: String, z_str: float) -> void:
		if z_str > 0.01:
			trigger_combat_zoom_pulse(z_str, 0.58)
		if _cutin_3d != null and aid != "":
			var eq_m2: Dictionary = (CampaignState.party_members.get(aid, {}) as Dictionary).get("equipped", {}) as Dictionary
			_cutin_3d.play_cutin(aid, astate, t_txt, s_txt, acc_hex, eq_m2, 0.92)
	)
	_combat_ctrl.party_wiped.connect(func(recap: Dictionary) -> void:
		_last_defeat_recap = recap.duplicate(true)
		_recap_return_on_modal_close = false
		_recap_scroll.show_recap(recap)
	)

	_recap_scroll.respawn_at_stele_requested.connect(func() -> void:
		_recap_return_on_modal_close = false
		_respawn_at_latest_stele()
	)
	_recap_scroll.open_load_menu_requested.connect(func() -> void:
		_recap_return_on_modal_close = true
		_modals.open_save_load_modal(false)
	)

	_notify_overlay.backup_recovery_chosen.connect(func(slot_id: String) -> void:
		var res: Dictionary = SaveManager.load_slot(slot_id, true)
		if bool(res.get("ok", false)):
			_recap_return_on_modal_close = false
			CampaignState.pending_load_use_saved_pos = false
			load_zone(CampaignState.current_zone_id, "", true)
	)


func _on_escape_key() -> void:
	if _notify_overlay != null and _notify_overlay.is_crisis_modal_open():
		_notify_overlay.dismiss_crisis_modal()
		return
	if _modals.visible:
		_modals.handle_escape()
		return
	if _narrative.visible:
		return
	if _recap_scroll.visible:
		return
	if _casket.visible:
		if _casket.try_close_submodal():
			return
		_casket.close_casket()
		return
	if not _hud.is_quick_drawer_open():
		_modals.open_settings_modal()
	else:
		_hud.toggle_quick_drawer()


## ==================== 三大无缝箱庭加载与装配 ====================
func load_zone(zone_id: String, spawn_tag: String = "", use_saved_pos_if_empty: bool = false, fade_transition: bool = false) -> void:
	var epoch: int = CampaignState.bump_scene_epoch()
	CampaignState.current_zone_id = zone_id
	if spawn_tag != "":
		CampaignState.current_spawn_tag = spawn_tag
	if _rain_overlay != null:
		_rain_overlay.queue_redraw()

	NotifyHub.clear_all_transient()
	_clear_all_hover_outlines()
	_hovered_interactable_id = ""
	if _hud != null:
		_hud.set_interact_prompt("")
	for ch: Node in _ground_layer.get_children():
		ch.queue_free()
	for ch_d: Node in _ground_decor_layer.get_children():
		ch_d.queue_free()
	for ch2: Node in _ysort_root.get_children():
		ch2.queue_free()

	_ground_base_sub = Node2D.new()
	_road_feather_sub = Node2D.new()
	_road_stone_sub = Node2D.new()
	_road_curb_sub = Node2D.new()
	_ground_layer.add_child(_ground_base_sub)
	_ground_layer.add_child(_road_feather_sub)
	_ground_layer.add_child(_road_stone_sub)
	_ground_layer.add_child(_road_curb_sub)

	for pm_old: Node2D in _portal_markers:
		if is_instance_valid(pm_old):
			pm_old.queue_free()
	_occluder_sprites.clear()
	_interactables.clear()
	_zone_portals.clear()
	_portal_markers.clear()
	_npc_actors.clear()
	_tea_spy_actor = null
	_sick_villager_actor = null
	_canal_water_canvas = null
	_cliff_mist_nodes.clear()
	_pending_auto_interact.clear()
	_zone_point_lights.clear()
	_wet_road_materials.clear()
	_puddle_zones.clear()
	_eave_drip_points.clear()
	_reactive_foliage.clear()
	_env_step_rings.clear()
	_bound_footstep_ids.clear()
	_eave_drip_timer = 0.0
	_hovered_interactable_id = ""
	_mm_roads.clear()
	_mm_buildings.clear()
	_mm_steles.clear()
	_mm_portals.clear()
	_combat_ctrl.reset_for_zone(_ysort_root, _ground_vfx, _sky_vfx, _camera, _audio)
	if _alt_nameplate_overlay != null:
		_alt_nameplate_overlay.queue_redraw()
	if _env_ground_fx_overlay != null:
		_env_ground_fx_overlay.queue_redraw()

	var spawn_pos: Vector2 = CampaignState.saved_player_pos if (spawn_tag == "" and use_saved_pos_if_empty) else _get_spawn_coords(zone_id, spawn_tag)

	match zone_id:
		"tingyu_town":
			_assemble_tingyu_town()
			_mood_modulate.color = Color(0.94, 0.95, 0.96, 1.0)
			_audio.start_qinglan_dual_stem(true)
		"qinglan_pass":
			_assemble_qinglan_pass()
			_mood_modulate.color = Color(0.93, 0.95, 0.96, 1.0)
			_audio.start_qinglan_dual_stem(true)
		"cangmu_cave":
			_assemble_cangmu_cave()
			_mood_modulate.color = Color(0.90, 0.93, 0.95, 1.0)
			_audio.start_qinglan_dual_stem(false)

	_combat_ctrl.spawn_party_at(spawn_pos)
	_camera.position = spawn_pos
	_camera.reset_smoothing()
	_update_interact_prompt_and_cursor()
	if _stage_3d != null:
		_stage_3d.build_zone_3d(zone_id, _zone_point_lights)
		for inter_3d: Dictionary in _interactables:
			_stage_3d.spawn_interactable_prop_3d(
				str(inter_3d.get("id", "")),
				str(inter_3d.get("kind", "")),
				inter_3d.get("pos", Vector2.ZERO) as Vector2
			)
		if zone_id == "cangmu_cave":
			_stage_3d.set_cave_pool_cleansed_3d(bool(CampaignState.world_flags.get("miasma_pool_cleansed", false)))
			_stage_3d.set_shortcut_gate_open_3d(bool(CampaignState.world_flags.get("shortcut_gate_opened", false)))
		_sync_all_world_actors_into_3d(0.0)
		_stage_3d.sync_camera_2d(spawn_pos, _camera.zoom)
		if zone_id == "tingyu_town":
			PaintedBackdrop3D.prewarm_zone_async("qinglan_pass")
		elif zone_id == "qinglan_pass":
			PaintedBackdrop3D.prewarm_zone_async("cangmu_cave")
	_bind_all_actor_footsteps()
	_rebuild_foreground_bamboo_leaves(zone_id != "cangmu_cave")
	_sync_foreground_bamboo_positions(0.0)
	_hud.bind_combat_controller(_combat_ctrl)
	_hud.set_minimap_zone_geometry(_mm_roads, _mm_buildings, _mm_steles, _mm_portals, _npc_actors)
	if fade_transition and _zone_fade_rect != null and not SaveManager.reduced_motion:
		if _zone_fade_tween != null and _zone_fade_tween.is_valid():
			_zone_fade_tween.kill()
		_zone_fade_rect.visible = true
		_zone_fade_rect.color = Color(0.04, 0.06, 0.06, 0.90)
		_zone_fade_tween = create_tween()
		_zone_fade_tween.tween_property(_zone_fade_rect, "color:a", 0.0, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_zone_fade_tween.tween_callback(func() -> void:
			if _zone_fade_rect != null:
				_zone_fade_rect.visible = false
		)
	InputRouter.set_mode(InputRouter.MODE_WORLD_COMBAT)

	# 新开局入镇自动触发雨中独白（带纪元守卫防残留！）
	if zone_id == "tingyu_town" and not CampaignState.read_dialogues.has("dlg_ch01_opening_rain"):
		get_tree().create_timer(0.45).timeout.connect(func() -> void:
			if CampaignState.scene_epoch == epoch:
				_narrative.start_dialogue("dlg_ch01_opening_rain")
		)


func _get_spawn_coords(zone_id: String, spawn_tag: String) -> Vector2:
	match zone_id:
		"tingyu_town":
			if spawn_tag == "from_pass":
				return Vector2(2110.0, 605.0)
			if spawn_tag == "stele_tingyu_gate":
				return Vector2(1855.0, 645.0)
			return Vector2(360.0, 790.0)
		"qinglan_pass":
			if spawn_tag == "from_cave":
				return Vector2(1950.0, 645.0)
			if spawn_tag == "stele_temple_courtyard":
				return Vector2(1725.0, 645.0)
			return Vector2(220.0, 960.0)
		"cangmu_cave":
			if spawn_tag == "stele_cave_mid":
				return Vector2(1290.0, 775.0)
			if spawn_tag == "stele_wolf_altar":
				return Vector2(1680.0, 570.0)
			return Vector2(240.0, 1090.0)
	return Vector2(400.0, 700.0)


## ==================== 区域 ①：听雨镇 & 济世药庐外院 ====================
func _assemble_tingyu_town() -> void:
	_add_tiled_ground("res://assets/world/tex_moss_earth.png", ZONE_BOUNDS)

	# 1. 35° 斜向青石药庐内院大坪 + 茶寮至散修顺滑连坪 + 蜿蜒湿青石主街 + 街南门廊踏跺带 + 东南曲径庭院支巷（挂载受光 wet_bluestone.gdshader！）
	_add_road_polygon(PackedVector2Array([
		Vector2(916.0, 620.0), Vector2(1340.0, 416.0), Vector2(1742.0, 607.0), Vector2(1336.0, 822.0)
	]), "res://assets/world/tex_bluestone_wet.png")
	_add_road_polygon(PackedVector2Array([
		Vector2(382.0, 560.0), Vector2(722.0, 550.0), Vector2(974.0, 704.0),
		Vector2(1024.0, 902.0), Vector2(666.0, 926.0), Vector2(368.0, 778.0)
	]), "res://assets/world/tex_bluestone_wet.png")
	_add_road_polygon(PackedVector2Array([
		Vector2(-180.0, 748.0), Vector2(420.0, 718.0), Vector2(740.0, 708.0), Vector2(936.0, 706.0),
		Vector2(1062.0, 748.0), Vector2(1196.0, 812.0), Vector2(1336.0, 864.0), Vector2(1318.0, 988.0),
		Vector2(1168.0, 972.0), Vector2(996.0, 942.0), Vector2(740.0, 916.0), Vector2(410.0, 910.0), Vector2(-180.0, 922.0)
	]), "res://assets/world/tex_bluestone_wet.png")
	_add_road_polygon(PackedVector2Array([
		Vector2(1298.0, 854.0), Vector2(1468.0, 774.0), Vector2(1638.0, 690.0), Vector2(1802.0, 616.0), Vector2(2040.0, 544.0),
		Vector2(2580.0, 488.0), Vector2(2580.0, 702.0), Vector2(2045.0, 768.0),
		Vector2(1822.0, 846.0), Vector2(1560.0, 938.0), Vector2(1318.0, 988.0)
	]), "res://assets/world/tex_bluestone_wet.png")
	# 街南三户不同制式江南民居的连续青石街沿踏跺带（直抵三户木廊阶前，彻底消除草地悬空断层！）
	_add_road_polygon(PackedVector2Array([
		Vector2(138.0, 908.0), Vector2(420.0, 906.0), Vector2(740.0, 912.0), Vector2(1078.0, 952.0),
		Vector2(1086.0, 1296.0), Vector2(616.0, 1236.0), Vector2(168.0, 1176.0)
	]), "res://assets/world/tex_bluestone_wet.png")
	# 东南竹篱小筑曲径石巷（直抵东南木格廊轩阶前，彻底告别大面积空旷死绿草坪！）
	_add_road_polygon(PackedVector2Array([
		Vector2(1312.0, 946.0), Vector2(1564.0, 914.0), Vector2(1826.0, 974.0), Vector2(2052.0, 1068.0),
		Vector2(2038.0, 1218.0), Vector2(1782.0, 1202.0), Vector2(1692.0, 1082.0), Vector2(1498.0, 1022.0), Vector2(1288.0, 994.0)
	]), "res://assets/world/tex_bluestone_wet.png")

	# 2. 左街与东南宋明工笔粉墙黛瓦聚落（北街二层楼阁 NW1 + 西街硬山民居 WestMid + 茶寮；南岸三栋民居 SW1..SW3 + 东南民居 SE，2D 碰撞墙与新白模 1:1 同步！）
	_add_ysort_structure("res://assets/world/prop_folk_house_b.png", Vector2(438.0, 412.0), 0.0, true)
	_add_ysort_structure("res://assets/world/prop_folk_house_a.png", Vector2(262.0, 716.0), 0.0, true)
	_add_ysort_structure("res://assets/world/prop_tea_pavilion.png", Vector2(576.0, 654.0), 0.0, true)
	_add_ysort_structure("res://assets/world/prop_folk_roof_eave.png", Vector2(236.0, 1166.0), 0.0, true)
	_add_ysort_structure("res://assets/world/prop_folk_house_c.png", Vector2(588.0, 1208.0), 0.0, true)
	_add_ysort_structure("res://assets/world/prop_folk_house_south.png", Vector2(936.0, 1250.0), 0.0, true)
	_add_ysort_structure("res://assets/world/prop_folk_house_c.png", Vector2(1892.0, 1188.0), 0.0, true)

	# FolkHouse_NW1 (438, 388) ground-floor wall footprint
	_append_wall_segment_obstacles(Vector2(316.0, 342.0), Vector2(562.0, 342.0), 22.0, 24.0)
	_append_wall_segment_obstacles(Vector2(562.0, 342.0), Vector2(562.0, 438.0), 22.0, 24.0)
	_append_wall_segment_obstacles(Vector2(562.0, 438.0), Vector2(316.0, 438.0), 22.0, 24.0)
	_append_wall_segment_obstacles(Vector2(316.0, 438.0), Vector2(316.0, 342.0), 22.0, 24.0)
	# FolkHouse_WestMid (262, 692) + left firewood shed (opens >55px gap before TeaPavilion3D)
	_append_wall_segment_obstacles(Vector2(132.0, 646.0), Vector2(368.0, 646.0), 22.0, 24.0)
	_append_wall_segment_obstacles(Vector2(368.0, 646.0), Vector2(368.0, 728.0), 22.0, 24.0)
	_append_wall_segment_obstacles(Vector2(368.0, 728.0), Vector2(132.0, 728.0), 22.0, 24.0)
	_append_wall_segment_obstacles(Vector2(132.0, 728.0), Vector2(132.0, 646.0), 22.0, 24.0)
	# TeaPavilion3D (576, 622) central wooden table obstacle (forecourt & street open)
	_append_wall_segment_obstacles(Vector2(548.0, 616.0), Vector2(604.0, 616.0), 22.0, 24.0)
	# FolkHouse_SW1 (236, 1142)
	_append_wall_segment_obstacles(Vector2(138.0, 1094.0), Vector2(336.0, 1094.0), 22.0, 24.0)
	_append_wall_segment_obstacles(Vector2(336.0, 1094.0), Vector2(336.0, 1190.0), 22.0, 24.0)
	_append_wall_segment_obstacles(Vector2(336.0, 1190.0), Vector2(138.0, 1190.0), 22.0, 24.0)
	_append_wall_segment_obstacles(Vector2(138.0, 1190.0), Vector2(138.0, 1094.0), 22.0, 24.0)
	# FolkHouse_SW2 (588, 1184)
	_append_wall_segment_obstacles(Vector2(474.0, 1134.0), Vector2(702.0, 1134.0), 22.0, 24.0)
	_append_wall_segment_obstacles(Vector2(702.0, 1134.0), Vector2(702.0, 1230.0), 22.0, 24.0)
	_append_wall_segment_obstacles(Vector2(702.0, 1230.0), Vector2(474.0, 1230.0), 22.0, 24.0)
	_append_wall_segment_obstacles(Vector2(474.0, 1230.0), Vector2(474.0, 1134.0), 22.0, 24.0)
	# FolkHouse_SW3 (936, 1226) + left firewood shed
	_append_wall_segment_obstacles(Vector2(784.0, 1180.0), Vector2(1048.0, 1180.0), 22.0, 24.0)
	_append_wall_segment_obstacles(Vector2(1048.0, 1180.0), Vector2(1048.0, 1264.0), 22.0, 24.0)
	_append_wall_segment_obstacles(Vector2(1048.0, 1264.0), Vector2(784.0, 1264.0), 22.0, 24.0)
	_append_wall_segment_obstacles(Vector2(784.0, 1264.0), Vector2(784.0, 1180.0), 22.0, 24.0)
	# FolkHouse_SE (1892, 1165) + right firewood stack
	_append_wall_segment_obstacles(Vector2(1756.0, 1112.0), Vector2(2076.0, 1112.0), 22.0, 24.0)
	_append_wall_segment_obstacles(Vector2(2076.0, 1112.0), Vector2(2076.0, 1216.0), 22.0, 24.0)
	_append_wall_segment_obstacles(Vector2(2076.0, 1216.0), Vector2(1756.0, 1216.0), 22.0, 24.0)
	_append_wall_segment_obstacles(Vector2(1756.0, 1216.0), Vector2(1756.0, 1112.0), 22.0, 24.0)
	# WaysideEarthShrine3D (1980, 315)
	_append_wall_segment_obstacles(Vector2(1945.0, 295.0), Vector2(2038.0, 300.0), 24.0, 24.0)

	# 3. 右侧全闭合真 35° 斜向围合式【济世药庐】院落（双青石台基 + 晒药竹匾药瓮 + 无缝粉墙搭接零竖向黑缝！）
	_add_ground_decor_prop("res://assets/world/prop_yaolu_alchemy_terrace.png", Vector2(1406.0, 692.0), "YaoluAlchemyTerrace")
	_add_ground_decor_prop("res://assets/world/prop_yaolu_alchemy_terrace.png", Vector2(1596.0, 628.0), "YaoluEastFlagstone")
	_add_ysort_structure("res://assets/world/prop_yaolu_hall.png", Vector2(1245.0, 485.0), 92.0, true)
	# Align 2D collision wings with rotated 7.78m x 6.23m 3D arch_yaolu_main_hall (+0.42 rad at 1245,485)
	_combat_ctrl.obstacle_circles.append({"pos": Vector2(1120.0, 517.0), "radius": 78.0})
	_combat_ctrl.obstacle_circles.append({"pos": Vector2(1370.0, 453.0), "radius": 78.0})
	_add_ysort_structure("res://assets/world/prop_yaolu_alchemy_pavilion.png", Vector2(1306.0, 688.0), 0.0, true)
	_add_ysort_structure("res://assets/world/prop_yaolu_drying_rack.png", Vector2(1558.0, 560.0), 0.0, false)

	# 中段采用去右山墙羽化短模块 prop_yaolu_wall_mid.png，端头采用完整山墙收口模块，彻底根除院墙竖向黑缝与东角腰斩感！
	_add_ysort_wall_module("res://assets/world/prop_yaolu_wall_mid.png", Vector2(968.0, 594.0), false, -108.0)
	_add_ysort_wall_module("res://assets/world/prop_yaolu_courtyard_wall.png", Vector2(1064.0, 542.0), false, -108.0)
	_add_ysort_wall_module("res://assets/world/prop_yaolu_wall_mid.png", Vector2(972.0, 648.0), true, -108.0)
	_add_ysort_wall_module("res://assets/world/prop_yaolu_gatehouse.png", Vector2(1134.0, 728.0), false, -228.0)
	_add_ysort_wall_module("res://assets/world/prop_yaolu_side_wall.png", Vector2(1336.0, 822.0), false, -149.0)
	_add_ysort_wall_module("res://assets/world/prop_yaolu_wall_mid.png", Vector2(1456.0, 756.0), false, -108.0)
	_add_ysort_wall_module("res://assets/world/prop_yaolu_wall_mid.png", Vector2(1552.0, 704.0), false, -108.0)
	_add_ysort_wall_module("res://assets/world/prop_yaolu_wall_mid.png", Vector2(1648.0, 652.0), false, -108.0)
	_add_ysort_wall_module("res://assets/world/prop_yaolu_courtyard_wall.png", Vector2(1708.0, 620.0), false, -108.0)
	_add_ysort_wall_module("res://assets/world/prop_yaolu_wall_mid.png", Vector2(1692.0, 578.0), true, -108.0)
	_add_ysort_wall_module("res://assets/world/prop_yaolu_courtyard_wall.png", Vector2(1596.0, 526.0), true, -108.0)

	_append_wall_segment_obstacles(Vector2(916.0, 620.0), Vector2(1118.0, 518.0), 26.0, 24.0)
	_append_wall_segment_obstacles(Vector2(916.0, 620.0), Vector2(1080.0, 702.0), 26.0, 24.0)
	_append_wall_segment_obstacles(Vector2(1192.0, 758.0), Vector2(1336.0, 822.0), 26.0, 24.0)
	_append_wall_segment_obstacles(Vector2(1336.0, 822.0), Vector2(1724.0, 615.0), 26.0, 24.0)
	_append_wall_segment_obstacles(Vector2(1724.0, 615.0), Vector2(1532.0, 500.0), 26.0, 24.0)

	# 4. 古樟树、江南竹篱水缸石灯小景、苔石花圃与净透翠竹簇（保留 Vector2(835, 595) 香樟门禁，右下增配实体翠竹呼应前景竹叶！）
	_add_ground_decor_prop("res://assets/world/prop_town_garden_patch.png", Vector2(784.0, 1236.0), "SouthGardenPatch")
	_add_ground_decor_prop("res://assets/world/prop_town_garden_patch.png", Vector2(1392.0, 1118.0), "MidGardenPatch")
	_add_ground_decor_prop("res://assets/world/prop_town_garden_patch.png", Vector2(1988.0, 796.0), "SteleGardenPatch")
	_add_ground_decor_prop("res://assets/world/prop_town_garden_patch.png", Vector2(2092.0, 1142.0), "EastGardenPatch")
	_add_ysort_structure("res://assets/world/prop_camphor_tree.png", Vector2(835.0, 595.0), 52.0, true)
	_add_ysort_structure("res://assets/world/prop_camphor_tree.png", Vector2(1818.0, 560.0), 52.0, true)
	_add_ysort_structure("res://assets/world/prop_bamboo_cluster.png", Vector2(128.0, 565.0), 38.0, true)
	_add_ysort_structure("res://assets/world/prop_bamboo_cluster.png", Vector2(2152.0, 886.0), 46.0, true)
	_add_ysort_structure("res://assets/world/prop_bamboo_cluster.png", Vector2(2148.0, 1189.0), 34.0, true)
	_add_ysort_structure("res://assets/world/prop_bamboo_cluster.png", Vector2(88.0, 1286.0), 38.0, true)
	_add_ysort_structure("res://assets/world/prop_town_fence_vignette.png", Vector2(434.0, 1178.0), 26.0, false)
	_add_ysort_structure("res://assets/world/prop_town_fence_vignette.png", Vector2(1692.0, 1138.0), 28.0, false)
	_add_ysort_structure("res://assets/world/prop_town_rockery.png", Vector2(1262.0, 1204.0), 28.0, false)
	_add_ysort_structure("res://assets/world/prop_town_rockery.png", Vector2(1748.0, 626.0), 0.0, false)

	# 4.5 R9 江南雨巷积水浅洼、散落竹叶苔石、街角酒坛药篓油纸伞与屋檐滴水点（零碰撞阻挡，踩水溅起双层涟漪！）
	for puddle_pt: Vector2 in [
		Vector2(448.0, 826.0), Vector2(724.0, 838.0), Vector2(1124.0, 886.0),
		Vector2(1492.0, 868.0), Vector2(1318.0, 618.0), Vector2(1768.0, 704.0),
	]:
		_add_puddle_decal(puddle_pt)
	for leaf_pt: Vector2 in [
		Vector2(186.0, 622.0), Vector2(318.0, 948.0), Vector2(648.0, 956.0),
		Vector2(1028.0, 716.0), Vector2(1645.0, 764.0), Vector2(1956.0, 668.0), Vector2(2068.0, 935.0),
	]:
		_add_ground_decor_prop("res://assets/world/prop_fallen_bamboo_scatter.png", leaf_pt, "TownBambooScatter")
	for jar_pt: Vector2 in [
		Vector2(362.0, 738.0), Vector2(946.0, 668.0), Vector2(1498.0, 566.0), Vector2(1798.0, 1172.0),
	]:
		_add_ysort_structure("res://assets/world/prop_street_barrels_baskets.png", jar_pt, 0.0, false)
	_eave_drip_points.append_array([
		Vector2(228.0, 742.0), Vector2(496.0, 668.0), Vector2(644.0, 668.0), Vector2(1088.0, 748.0),
		Vector2(1296.0, 704.0), Vector2(276.0, 1176.0), Vector2(632.0, 1226.0), Vector2(1888.0, 1198.0),
	])

	# 4.8 G1 烟雨江南【听雨漕河 · 石栏水埠 · 乌篷药船】与镇西飞檐牌坊名场面构图（彻底消除南岸空旷草坪，开局首屏即入画！）
	_build_town_waterfront_canal()
	_add_ysort_structure("res://assets/world/prop_town_lantern_arch.png", Vector2(218.0, 916.0), 0.0, true)

	# 5. 专属城镇 NPC 序列帧与开局雨夜强冲突叙事布景
	var elder_a: BattleActor = _spawn_npc("npc_elder", "听雨镇老樵夫", "npc_elder", Vector2(568.0, 695.0), "tea_elder")
	if elder_a != null:
		elder_a.set_facing(Vector2(0.68, 0.73))

	# 茶寮檐角蓑衣暗哨（地摊残铁未购入前隐于檐影窥伺地摊；购入刹那化影北遁设伏！）
	if not bool(CampaignState.world_flags.get("peddler_gem_bought", false)):
		_tea_spy_actor = BattleActor.new()
		_tea_spy_actor.position = Vector2(648.0, 654.0)
		_tea_spy_actor.setup_actor("ambient_tea_spy", "npc", "蓑衣刀客", "enemy_rogue_cultivator", 0.94)
		_tea_spy_actor.set_facing(Vector2(-0.68, 0.73))
		_tea_spy_actor.modulate = Color(0.68, 0.72, 0.75, 0.96)
		_ysort_root.add_child(_tea_spy_actor)

	var ped_a: BattleActor = _spawn_npc("npc_peddler", "游方摆摊散修", "npc_peddler", Vector2(832.0, 756.0), "peddler")
	if ped_a != null:
		ped_a.set_facing(Vector2(0.68, 0.73))
	_combat_ctrl.obstacle_circles.append({"pos": Vector2(832.0, 746.0), "radius": 34.0})
	_add_interactable("peddler_stall", "stall", Vector2(852.0, 908.0), 144.0, "散修小地摊 [F 掌眼淘旧物]", "res://assets/world/prop_peddler_stall.png", -1, true)

	# 药庐柴门外染瘴咳血樵夫草席（未散尽灵雨前呈现仙凡冷暖危机实景，零碰撞且不入 _npc_actors 免抢 F 键！）
	if str(CampaignState.world_flags.get("marrow_choice", "")) != "scatter":
		_add_ground_decor_prop("res://assets/world/prop_sick_woodcutter_mat.png", Vector2(1148.0, 846.0), "SickWoodcutterMat")
		if not bool(CampaignState.world_flags.get("met_shen_qinghe", false)):
			_sick_villager_actor = BattleActor.new()
			_sick_villager_actor.position = Vector2(1136.0, 834.0)
			_sick_villager_actor.setup_actor("ambient_sick_woodcutter", "npc", "染瘴樵夫", "npc_elder", 0.90)
			_sick_villager_actor.resting_pose_override = "down"
			_sick_villager_actor.set_facing(Vector2(0.76, -0.64))
			_sick_villager_actor.modulate = Color(0.84, 0.80, 0.88, 0.96)
			_ysort_root.add_child(_sick_villager_actor)

	if not bool(CampaignState.world_flags.get("met_shen_qinghe", false)):
		var shen_a: BattleActor = _spawn_npc("shen_npc", "沈清禾 · 药庐医修", "shen_qinghe", Vector2(1218.0, 782.0), "meet_shen")
		if shen_a != null:
			shen_a.set_facing(Vector2(-0.68, 0.73))

	# 药庐外院实体器物三件套：青铜丹炉 + 内推避墙药肆木柜 + 无遮挡弃置废丹竹篓
	var furnace_obs: int = _combat_ctrl.obstacle_circles.size()
	_combat_ctrl.obstacle_circles.append({"pos": Vector2(1405.0, 610.0), "radius": 52.0})
	_add_interactable("yaolu_alchemy", "alchemy", Vector2(1405.0, 646.0), 158.0, "济世青铜丹炉 [F 控火炼丹]", "res://assets/world/prop_alchemy_furnace.png", furnace_obs)

	var counter_obs: int = _combat_ctrl.obstacle_circles.size()
	_combat_ctrl.obstacle_circles.append({"pos": Vector2(1226.0, 604.0), "radius": 36.0})
	_add_interactable("yaolu_shop", "shop", Vector2(1229.0, 600.0), 136.0, "药庐外院药肆 [F 购草寄售]", "res://assets/world/prop_yaolu_counter.png", counter_obs)

	if not CampaignState.opened_containers.has("yaolu_discarded_pill"):
		_add_interactable("yaolu_discarded_pill", "burnt_pill_pickup", Vector2(1572.0, 550.0), 132.0, "丹炉旁弃置药篓 [F 翻检废丹]", "res://assets/world/prop_discarded_pill_basket.png")

	if not bool(CampaignState.world_flags.get("yaolu_spy_resolved", false)):
		var zhou_a: BattleActor = _spawn_npc("npc_zhou", "药庐周执事", "npc_steward_zhou", Vector2(1572.0, 604.0), "steward_zhou")
		if zhou_a != null:
			zhou_a.set_facing(Vector2(-0.82, 0.57))

	# 灵草采集点 1（完整工笔石绿灵叶丛，设于街南曲径岩竹坡畔）
	if not CampaignState.opened_containers.has("herb_town_1"):
		_add_interactable("herb_town_1", "herb", Vector2(1525.0, 995.0), 96.0, "青木灵叶丛 [F 采摘]", "res://assets/world/prop_spirit_herb_node.png", -1, true)

	# G1 东南竹篱暗巷【腐毒药渣】初阵热身钩子（前 3 分钟即可在镇内巷战亮剑试招，赢取 45 灵石助购地摊残铁！）
	if not CampaignState.cleared_encounters.has("enc_town_alley_culprit"):
		_add_puddle_decal(Vector2(1602.0, 1096.0))
		_add_interactable("town_alley_culprit", "alley_culprit", Vector2(1618.0, 1088.0), 92.0, "暗巷倾倒的腐毒药渣桶 [F 查验异状]", "res://assets/world/prop_discarded_pill_basket.png")

	# 镇口引灵石碑设于东南官道路台 (1896, 768)，配苔石花圃基座，远离右上角小地图遮挡！
	var stele_obs: int = _combat_ctrl.obstacle_circles.size()
	_combat_ctrl.obstacle_circles.append({"pos": Vector2(1896.0, 744.0), "radius": 40.0})
	_add_interactable("stele_tingyu_gate", "stele", Vector2(1896.0, 768.0), 156.0, "听雨镇驿口 · 引灵石碑 [F 休整/夜话/传送]", "res://assets/world/prop_stele_lit.png", stele_obs)

	# 西北演武空地（x in [622, 818], y in [106, 232]）低栏碰撞与 3 尊常驻 3D 演武木人桩（正南/西南全敞通行）
	_append_wall_segment_obstacles(Vector2(624.0, 108.0), Vector2(816.0, 108.0), 10.0, 18.0)
	_append_wall_segment_obstacles(Vector2(816.0, 108.0), Vector2(816.0, 204.0), 10.0, 18.0)
	_append_wall_segment_obstacles(Vector2(624.0, 108.0), Vector2(624.0, 182.0), 10.0, 18.0)
	var dummy_positions: Array[Vector2] = [
		Vector2(656.0, 184.0),
		Vector2(720.0, 166.0),
		Vector2(784.0, 184.0),
	]
	for dpos: Vector2 in dummy_positions:
		_combat_ctrl.obstacle_circles.append({"pos": dpos, "radius": 18.0})
		_combat_ctrl.spawn_enemy_unit("training_wooden_dummy", dpos, "tingyu_training_dummies")

	# Stage C 动态暖/冷光源（每盏均精准锚定实体灯笼/丹炉/石碑发光体，全区严格 6 盏 <= 8 盏/屏）
	_add_stage_c_point_light(Vector2(218.0, 720.0), Color(0.96, 0.68, 0.34, 1.0), 0.52, 1.60, 0.9)
	_add_stage_c_point_light(Vector2(606.0, 658.0), Color(0.96, 0.68, 0.34, 1.0), 0.50, 1.62, 0.4)
	_add_stage_c_point_light(Vector2(887.0, 798.0), Color(0.95, 0.66, 0.32, 1.0), 0.46, 1.45, 1.7)
	_add_stage_c_point_light(Vector2(1196.0, 724.0), Color(0.96, 0.68, 0.34, 1.0), 0.48, 1.48, 2.9)
	_add_stage_c_point_light(Vector2(1385.0, 642.0), Color(1.00, 0.60, 0.20, 1.0), 1.52, 2.75, 4.1)
	_add_stage_c_point_light(Vector2(1896.0, 750.0), Color(0.32, 0.84, 0.76, 1.0), 0.58, 1.88, -1.0)

	# 东北出镇官道 -> 风雨青岚山道
	_add_zone_portal(Rect2(2265.0, 505.0, 130.0, 210.0), "qinglan_pass", "from_town", "北出听雨镇 ──▶ 风雨青岚山道")


## ==================== 区域 ②：风雨青岚山道 & 破庙庭院 ====================
func _assemble_qinglan_pass() -> void:
	_add_tiled_ground("res://assets/world/tex_moss_earth.png", ZONE_BOUNDS)
	# 两道横断山涧飞泉深壑（绘于道路下层，由两座杉木栈桥严丝合缝跨越天堑！）
	_build_pass_mountain_ravines()

	# 三段被山涧隔开的山道青石路 + 东南临渊观景支路（桥头精准对接栈桥青石桥台，挂载 wet_bluestone.gdshader！）
	_add_road_polygon(PackedVector2Array([
		Vector2(60, 900), Vector2(720, 820), Vector2(888, 762),
		Vector2(922, 876), Vector2(760, 990), Vector2(60, 1060)
	]), "res://assets/world/tex_bluestone_wet.png")
	_add_road_polygon(PackedVector2Array([
		Vector2(1062, 704), Vector2(1296, 624),
		Vector2(1332, 738), Vector2(1098, 818)
	]), "res://assets/world/tex_bluestone_wet.png")
	_add_road_polygon(PackedVector2Array([
		Vector2(1474, 566), Vector2(1620, 560), Vector2(2210, 560),
		Vector2(2210, 710), Vector2(1650, 715), Vector2(1506, 682)
	]), "res://assets/world/tex_bluestone_wet.png")
	_add_road_polygon(PackedVector2Array([
		Vector2(1245, 725), Vector2(1395, 755), Vector2(1450, 920), Vector2(1310, 930)
	]), "res://assets/world/tex_bluestone_wet.png")

	# 东南云海断崖深渊与对岸孤峰古修秘匣（物理阻断不可徒步跨越，彻底自洽“百丈绝壁金丹御剑”伏笔！）
	_build_pass_cliff_abyss()

	# M4 山道临渊杉木栈桥（跨越东西两道山涧深壑，桥台严丝合缝搭接两岸青石路肩，并以苔石奇峰压边收口！）
	_add_ground_decor_prop("res://assets/world/prop_mountain_plank_bridge.png", Vector2(978.0, 874.0), "PassPlankBridgeWest")
	_add_ground_decor_prop("res://assets/world/prop_mountain_plank_bridge.png", Vector2(1388.0, 734.0), "PassPlankBridgeEast")
	_add_ysort_structure("res://assets/world/prop_town_rockery.png", Vector2(902.0, 916.0), 0.0, false)
	_add_ysort_structure("res://assets/world/prop_town_rockery.png", Vector2(1078.0, 710.0), 0.0, false)
	_add_ysort_structure("res://assets/world/prop_town_rockery.png", Vector2(1312.0, 774.0), 0.0, false)
	_add_ysort_structure("res://assets/world/prop_town_rockery.png", Vector2(1488.0, 568.0), 0.0, false)

	# 掩体巨石（支持魔兽式卡远程法怪视野 Pulling！）与 M4 苍翠竹海（>= 7 处竹丛）+ 破庙
	_add_ysort_structure("res://assets/world/prop_cliff_rock.png", Vector2(690.0, 740.0), 68.0, false)
	_add_ysort_structure("res://assets/world/prop_cliff_rock.png", Vector2(1220.0, 560.0), 68.0, false)
	_add_ysort_structure("res://assets/world/prop_camphor_tree.png", Vector2(520.0, 430.0), 58.0, true)
	_add_ysort_structure("res://assets/world/prop_bamboo_cluster.png", Vector2(205.0, 835.0), 0.0, true)
	_add_ysort_structure("res://assets/world/prop_bamboo_cluster.png", Vector2(415.0, 805.0), 0.0, true)
	_add_ysort_structure("res://assets/world/prop_bamboo_cluster.png", Vector2(885.0, 625.0), 0.0, true)
	_add_ysort_structure("res://assets/world/prop_bamboo_cluster.png", Vector2(1060.0, 880.0), 52.0, true)
	_add_ysort_structure("res://assets/world/prop_bamboo_cluster.png", Vector2(1215.0, 930.0), 52.0, true)
	_add_ysort_structure("res://assets/world/prop_bamboo_cluster.png", Vector2(1515.0, 515.0), 0.0, true)
	_add_ysort_structure("res://assets/world/prop_bamboo_cluster.png", Vector2(2115.0, 495.0), 0.0, true)
	_add_ysort_structure("res://assets/world/prop_ruined_temple.png", Vector2(1890.0, 470.0), 105.0, true)
	# Align 2D collision wings with 8.07m x 7.73m 3D arch_qinglan_ruined_temple (-0.06 rad at 1890,475)
	_combat_ctrl.obstacle_circles.append({"pos": Vector2(1735.0, 455.0), "radius": 88.0})
	_combat_ctrl.obstacle_circles.append({"pos": Vector2(2045.0, 465.0), "radius": 88.0})

	# R9 风雨山道水洼、散落竹叶苔石与破庙檐下旧酒坛油纸伞
	for p_pass: Vector2 in [Vector2(380.0, 955.0), Vector2(640.0, 912.0), Vector2(1188.0, 738.0), Vector2(1775.0, 636.0)]:
		_add_puddle_decal(p_pass)
	for l_pass: Vector2 in [
		Vector2(255.0, 885.0), Vector2(485.0, 855.0), Vector2(852.0, 818.0),
		Vector2(1115.0, 832.0), Vector2(1495.0, 612.0), Vector2(1995.0, 588.0), Vector2(1352.0, 845.0),
	]:
		_add_ground_decor_prop("res://assets/world/prop_fallen_bamboo_scatter.png", l_pass, "PassBambooScatter")
	_add_ysort_structure("res://assets/world/prop_street_barrels_baskets.png", Vector2(1772.0, 526.0), 0.0, false)
	_add_ysort_structure("res://assets/world/prop_street_barrels_baskets.png", Vector2(2012.0, 528.0), 0.0, false)
	_eave_drip_points.append_array([Vector2(1812.0, 540.0), Vector2(1968.0, 540.0)])

	# 支线 ②：古樟下救护受瘴幼兽契约初生灵宠（火狐 / 灵龟二选一）
	if CampaignState.active_pet_id == "":
		_add_interactable("injured_beast", "beast_rescue", Vector2(560.0, 495.0), 105.0, "受瘴哀鸣的通灵幼兽 [F 施药救治契宠]", "res://assets/world/prop_spirit_herb_node.png", -1, true)

	# 临渊观景石台（对岸孤峰石匣在 _build_pass_cliff_abyss 中隔渊陈列）
	_add_interactable("cliff_chest_vista", "cliff_vista", Vector2(1385.0, 895.0), 110.0, "临渊远眺绝壁对岸的古修石匣 [F]", "")

	# 山道采集点
	if not CampaignState.opened_containers.has("herb_pass_1"):
		_add_interactable("herb_pass_1", "herb_fire", Vector2(880.0, 470.0), 85.0, "雷击木赤阳火芝 [F 采摘]", "res://assets/world/prop_spirit_herb_node.png", -1, true)

	# 明雷敌群 1：山道前段巡逻腐爪妖狼 + 瘴林毒巫（读条怪，练习 Tab+Q 打断与拉怪！）
	if not CampaignState.cleared_encounters.has("enc_pass_pack_1"):
		_combat_ctrl.spawn_enemy_unit("rot_wolf", Vector2(780.0, 860.0), "enc_pass_pack_1", [Vector2(740.0, 860.0), Vector2(920.0, 790.0)])
		_combat_ctrl.spawn_enemy_unit("miasma_shaman", Vector2(860.0, 890.0), "enc_pass_pack_1")

	if not CampaignState.cleared_encounters.has("enc_pass_pack_2"):
		_combat_ctrl.spawn_enemy_unit("rot_wolf", Vector2(1355.0, 655.0), "enc_pass_pack_2")
		_combat_ctrl.spawn_enemy_unit("rot_wolf", Vector2(1405.0, 685.0), "enc_pass_pack_2")

	# 破庙前庭引灵石碑（未点亮时为苍苔暗刻石碑，点亮后绽放青莲灵纹）
	var temple_stele_lit: bool = CampaignState.unlocked_steles.has("stele_temple_courtyard")
	var temple_stele_obs: int = _combat_ctrl.obstacle_circles.size()
	_combat_ctrl.obstacle_circles.append({"pos": Vector2(1655.0, 594.0), "radius": 38.0})
	_add_interactable(
		"stele_temple_courtyard", "stele", Vector2(1655.0, 610.0), 105.0,
		"青岚破庙前庭 · 引灵石碑 [F 休整/夜话/传送]",
		"res://assets/world/prop_stele_lit.png" if temple_stele_lit else "res://assets/world/prop_stele_dim.png",
		temple_stele_obs
	)

	# Stage C 动态暖/冷光源（全区严格 4 盏 <= 8 盏/屏）
	_add_stage_c_point_light(Vector2(560.0, 495.0), Color(0.45, 0.88, 0.78, 1.0), 0.72, 1.95, -1.0)
	_add_stage_c_point_light(Vector2(985.0, 795.0), Color(0.98, 0.66, 0.30, 1.0), 0.82, 2.15, 1.1)
	_add_stage_c_point_light(Vector2(1655.0, 600.0), Color(0.38, 0.90, 0.82, 1.0), 0.94, 2.15, -1.0)
	_add_stage_c_point_light(Vector2(1890.0, 560.0), Color(0.98, 0.64, 0.28, 1.0), 0.86, 2.05, 2.6)

	# 破庙主事件或地底古窟入口（若初阵团灭仍未清剿 enc_temple_wolves，保留重战入口防软锁！）
	if not CampaignState.cleared_encounters.has("enc_temple_wolves"):
		var temple_prompt: String = "踏入【青岚破庙】查探狼啸异变 [F]" if not bool(CampaignState.world_flags.get("met_pei_zhao", false)) else "重返【青岚破庙】清剿腐狼群 [F]"
		_add_interactable("temple_event_trigger", "temple_clash", Vector2(1890.0, 640.0), 145.0, temple_prompt, "")
	else:
		_add_zone_portal(Rect2(2060.0, 565.0, 150.0, 130.0), "cangmu_cave", "from_pass", "破庙地脉石阶 ──▶ 苍木灵枢古窟")

	_add_zone_portal(Rect2(10.0, 870.0, 120.0, 220.0), "tingyu_town", "from_pass", "◀── 南返听雨镇")


## ==================== 区域 ③：苍木灵枢古窟（三段回环五行秘境 + 雾隐狼王） ====================
func _assemble_cangmu_cave() -> void:
	_add_tiled_ground("res://assets/world/tex_cave_flagstone.png", ZONE_BOUNDS)
	# 1. 四段自然斜切地底古窟岩板洞室（专属地底无缝石灰岩铺地 tex_cave_pathway.png，完整覆盖北侧潜行石室、南侧泉窟与八卦首领祭坛，消除窄条拼接与小地图悬空！）
	_add_road_polygon(PackedVector2Array([
		Vector2(60, 1018), Vector2(410, 1008), Vector2(815, 1002), Vector2(1235, 675),
		Vector2(1625, 428), Vector2(1840, 368), Vector2(2190, 362), Vector2(2320, 445),
		Vector2(2310, 625), Vector2(2095, 665), Vector2(1745, 642), Vector2(1335, 835),
		Vector2(890, 1152), Vector2(430, 1162), Vector2(60, 1165)
	]), "res://assets/world/tex_cave_pathway.png")
	_add_road_polygon(PackedVector2Array([
		Vector2(422, 1030), Vector2(418, 742), Vector2(482, 672), Vector2(1275, 668),
		Vector2(1275, 782), Vector2(578, 786), Vector2(552, 822), Vector2(556, 1030)
	]), "res://assets/world/tex_cave_pathway.png")
	_add_road_polygon(PackedVector2Array([
		Vector2(768, 695), Vector2(736, 515), Vector2(748, 256), Vector2(822, 184),
		Vector2(1148, 184), Vector2(1224, 258), Vector2(1232, 512), Vector2(1196, 695)
	]), "res://assets/world/tex_cave_pathway.png")
	_add_road_polygon(PackedVector2Array([
		Vector2(855, 1068), Vector2(1325, 1086), Vector2(1412, 1138),
		Vector2(1392, 1236), Vector2(1140, 1252), Vector2(868, 1202)
	]), "res://assets/world/tex_cave_pathway.png")

	# 2. 地底斧劈皴玄岩实体山壁（彻底封死毒棘墙与回环石门两侧，消除直角黑块与亮青描边，严禁室外香樟树与竹丛！）
	_add_cavern_rock_mass(PackedVector2Array([
		Vector2(0, 0), Vector2(690, 0), Vector2(685, 608), Vector2(438, 648), Vector2(380, 712), Vector2(380, 975), Vector2(0, 975)
	]))
	_add_cavern_rock_mass(PackedVector2Array([
		Vector2(600, 815), Vector2(718, 808), Vector2(742, 892), Vector2(735, 985), Vector2(600, 985)
	]))
	_add_cavern_rock_mass(PackedVector2Array([
		Vector2(0, 1205), Vector2(760, 1205), Vector2(900, 1292), Vector2(1455, 1288),
		Vector2(1560, 920), Vector2(1748, 682), Vector2(2140, 688), Vector2(2400, 648), Vector2(2400, 1400), Vector2(0, 1400)
	]))
	_add_cavern_rock_mass(PackedVector2Array([
		Vector2(690, 0), Vector2(2400, 0), Vector2(2400, 322), Vector2(1820, 332), Vector2(1660, 352),
		Vector2(1385, 535), Vector2(1272, 535), Vector2(1258, 218), Vector2(1182, 148), Vector2(768, 148), Vector2(690, 218)
	]))

	# 3. 八卦首领古祭坛地坪（对标 master_b_cangmu_rtwp.png）与宋明工笔青苔石阶
	_add_ground_decor_prop("res://assets/world/prop_cave_bagua_altar.png", Vector2(1985.0, 628.0), "CaveBossBaguaAltar")
	_add_ground_decor_prop("res://assets/world/prop_cave_stone_steps.png", Vector2(1078.0, 932.0), "CaveStoneStepsMid")
	_add_ground_decor_prop("res://assets/world/prop_cave_stone_steps.png", Vector2(1485.0, 622.0), "CaveStoneStepsAltar")

	# 4. 扎根苔石的巨型盘根古木（开启 55% 半透遮挡）+ 顺应 35° 斜壁走势的立面洞壁与石笋群（双侧石墩嵌合回环石门，零遮挡门洞！）
	_add_ysort_structure("res://assets/world/prop_cave_gnarled_roots.png", Vector2(242.0, 968.0), 38.0, true)
	_add_ysort_structure("res://assets/world/prop_cave_gnarled_roots.png", Vector2(716.0, 382.0), 0.0, true)
	_add_ysort_structure("res://assets/world/prop_cave_gnarled_roots.png", Vector2(1435.0, 498.0), 38.0, true)
	_add_ysort_structure("res://assets/world/prop_cave_gnarled_roots.png", Vector2(1965.0, 366.0), 38.0, true)

	_add_ysort_structure("res://assets/world/prop_cave_cliff_wall.png", Vector2(1528.0, 446.0), 0.0, false)
	_add_ysort_structure("res://assets/world/prop_cave_cliff_wall.png", Vector2(1748.0, 362.0), 0.0, false)

	_add_ysort_structure("res://assets/world/prop_cave_stalagmite.png", Vector2(382.0, 876.0), 0.0, false)
	_add_ysort_structure("res://assets/world/prop_cave_stalagmite.png", Vector2(604.0, 878.0), 0.0, false)
	_add_ysort_structure("res://assets/world/prop_cave_stalagmite.png", Vector2(692.0, 616.0), 0.0, false)
	_add_ysort_structure("res://assets/world/prop_cave_stalagmite.png", Vector2(978.0, 178.0), 0.0, false)
	_add_ysort_structure("res://assets/world/prop_cave_stalagmite.png", Vector2(1286.0, 548.0), 0.0, false)
	_add_ysort_structure("res://assets/world/prop_cave_stalagmite.png", Vector2(1562.0, 928.0), 0.0, false)
	_add_ysort_structure("res://assets/world/prop_cave_stalagmite.png", Vector2(2215.0, 362.0), 0.0, false)

	_add_ysort_structure("res://assets/world/prop_cliff_rock.png", Vector2(698.0, 936.0), 44.0, false)
	_add_ysort_structure("res://assets/world/prop_cliff_rock.png", Vector2(1322.0, 520.0), 48.0, false)
	_add_ysort_structure("res://assets/world/prop_cliff_rock.png", Vector2(1612.0, 342.0), 48.0, false)

	# 5. 实体雕纹石火盆（独立立于石门南侧与祭坛阶侧零遮挡位，精准托举洞窟暖色炭火 PointLight2D！） + R9 幽光灵蕈苔岩簇与渗水洼
	_add_ysort_structure("res://assets/world/prop_cave_stone_brazier.png", Vector2(384.0, 1006.0), 22.0, false)
	_add_ysort_structure("res://assets/world/prop_cave_stone_brazier.png", Vector2(598.0, 962.0), 0.0, false)
	_add_ysort_structure("res://assets/world/prop_cave_stone_brazier.png", Vector2(1832.0, 390.0), 22.0, false)
	for moss_pt: Vector2 in [
		Vector2(296.0, 1154.0), Vector2(526.0, 736.0), Vector2(772.0, 318.0), Vector2(1188.0, 312.0),
		Vector2(962.0, 1192.0), Vector2(1382.0, 786.0), Vector2(1588.0, 542.0), Vector2(2158.0, 432.0),
	]:
		_add_ysort_structure("res://assets/world/prop_cave_glow_moss.png", moss_pt, 0.0, false)
	for p_cave: Vector2 in [Vector2(335.0, 1086.0), Vector2(1022.0, 1138.0), Vector2(1225.0, 742.0)]:
		_add_puddle_decal(p_cave)

	# 五行禁制 ①：火焚腐瘴毒棘墙（严密卡死主通道咽喉 x=640,y=1085，未焚毁前 100% 不可通行！）
	if not bool(CampaignState.world_flags.get("vine_wall_burned", false)):
		var obs_idx: int = _combat_ctrl.obstacle_circles.size()
		_combat_ctrl.obstacle_circles.append({"pos": Vector2(640.0, 1085.0), "radius": 96.0})
		_add_interactable("barrier_vine", "fire_barrier", Vector2(640.0, 1085.0), 145.0, "【五行禁制】腐瘴毒棘墙 [按 F 引真火焚毁]", "res://assets/world/prop_vine_barrier.png", obs_idx)

	# 北侧【敛息符】越级潜行偷草岔路：巡逻守窟木傀在南侧 y=430 镇守，与北侧 y=235 秘匣拉开 195px 纵深绝不重叠！
	if not CampaignState.cleared_encounters.has("enc_cave_golem"):
		_combat_ctrl.spawn_enemy_unit("wood_golem", Vector2(980.0, 430.0), "enc_cave_golem", [Vector2(845.0, 430.0), Vector2(1115.0, 430.0)])
	if not CampaignState.opened_containers.has("herb_cave_stealth"):
		_add_interactable("herb_cave_stealth", "herb_corrupt", Vector2(835.0, 235.0), 90.0, "腐骨幽花丛 [F 屏息采摘]", "res://assets/world/prop_spirit_herb_node.png", -1, true)
	if not CampaignState.opened_containers.has("chest_poxue_pendant"):
		_add_interactable("chest_poxue_pendant", "chest_poxue", Vector2(1125.0, 235.0), 95.0, "古修秘藏石匣 [F 开启]", "res://assets/world/prop_treasure_chest.png")

	# 南侧五行禁制 ②：水净瘴池（贴地层，不遮挡人物） & 坐化古修遗骸
	var pool_clean: bool = bool(CampaignState.world_flags.get("miasma_pool_cleansed", false))
	_add_interactable(
		"barrier_pool", "water_barrier", Vector2(1120.0, 1155.0), 0.0 if pool_clean else 125.0,
		"清冽灵泉池" if pool_clean else "【五行禁制】死水腐瘴潭 [按 F 唤沈清禾玄水净池]",
		"res://assets/world/prop_miasma_pool_clean.png" if pool_clean else "res://assets/world/prop_miasma_pool.png",
		-1, true
	)
	var remains_read: bool = CampaignState.read_dialogues.has("dlg_ch01_ancient_remains")
	_add_interactable("ancient_remains", "remains", Vector2(1310.0, 1165.0), 0.0 if remains_read else 105.0, "百年前坐化古修遗骸 [F 参悟遗刻]", "res://assets/world/prop_ancient_remains.png")

	# 古窟中段明雷群（拉开 135px 横向站位间距，使双怪头顶姓名血条清晰并列零叠压！）
	if not CampaignState.cleared_encounters.has("enc_cave_pack_1"):
		_combat_ctrl.spawn_enemy_unit("rot_wolf", Vector2(900.0, 1005.0), "enc_cave_pack_1")
		_combat_ctrl.spawn_enemy_unit("miasma_shaman", Vector2(1035.0, 975.0), "enc_cave_pack_1")

	# 回环捷径石门（设在 x=490,y=885 竖直近路咽喉，两侧连接实体岩壁，须从北侧内廊开启！）
	var gate_open: bool = bool(CampaignState.world_flags.get("shortcut_gate_opened", false))
	var gate_obs: int = -1
	if not gate_open:
		gate_obs = _combat_ctrl.obstacle_circles.size()
		_combat_ctrl.obstacle_circles.append({"pos": Vector2(490.0, 885.0), "radius": 96.0})
	_add_interactable(
		"shortcut_gate", "shortcut_gate", Vector2(490.0, 885.0), 0.0 if gate_open else 135.0,
		"回环捷径石门（已贯通）" if gate_open else "古窟回环机关石门 [F 自北侧内廊开启]",
		"res://assets/world/prop_cave_arch_gate.png", gate_obs
	)

	# 中枢石碑与首领祭坛门前石碑（首领门前必设石碑铁律！）
	var cave_mid_stele_obs: int = _combat_ctrl.obstacle_circles.size()
	_combat_ctrl.obstacle_circles.append({"pos": Vector2(1290.0, 709.0), "radius": 38.0})
	_add_interactable(
		"stele_cave_mid", "stele", Vector2(1290.0, 725.0), 105.0,
		"苍木古窟中枢 · 引灵石碑 [F 休整/夜话/传送]",
		"res://assets/world/prop_stele_lit.png" if CampaignState.unlocked_steles.has("stele_cave_mid") else "res://assets/world/prop_stele_dim.png",
		cave_mid_stele_obs
	)
	var wolf_altar_stele_obs: int = _combat_ctrl.obstacle_circles.size()
	_combat_ctrl.obstacle_circles.append({"pos": Vector2(1650.0, 489.0), "radius": 38.0})
	_add_interactable(
		"stele_wolf_altar", "stele", Vector2(1650.0, 505.0), 105.0,
		"灵枢祭坛门前 · 引灵石碑 [F 战前休整/夜话]",
		"res://assets/world/prop_stele_lit.png" if CampaignState.unlocked_steles.has("stele_wolf_altar") else "res://assets/world/prop_stele_dim.png",
		wolf_altar_stele_obs
	)

	# Stage C 地底动态暖/冷光源（全区严格 6 盏 <= 8 盏/屏，暖光全部锚定石火盆火芯，冷光锚定石碑与灵池！）
	_add_stage_c_point_light(Vector2(384.0, 950.0), Color(0.98, 0.62, 0.26, 1.0), 0.84, 2.00, 0.7)
	_add_stage_c_point_light(Vector2(598.0, 906.0), Color(0.96, 0.62, 0.28, 1.0), 0.78, 1.92, 2.1)
	_add_stage_c_point_light(Vector2(1832.0, 336.0), Color(0.98, 0.60, 0.24, 1.0), 0.78, 1.95, 3.4)
	_add_stage_c_point_light(Vector2(1120.0, 1145.0), Color(0.36, 0.86, 0.82, 1.0), 0.82, 2.05, -1.0)
	_add_stage_c_point_light(Vector2(1290.0, 715.0), Color(0.38, 0.90, 0.82, 1.0), 0.95, 2.20, -1.0)
	_add_stage_c_point_light(Vector2(1650.0, 505.0), Color(0.38, 0.92, 0.84, 1.0), 1.04, 2.30, -1.0)

	# 章节双阶段主首领：【雾隐狼王】（镇守八卦古祭坛 x=2025,y=545，远离右上角小地图遮挡，踏上 x=1875 祭坛即触发对峙！）
	if not bool(CampaignState.world_flags.get("wolf_king_defeated", false)):
		var boss: BattleActor = _combat_ctrl.spawn_enemy_unit("boss_mist_wolf_king", Vector2(2025.0, 545.0), "enc_boss_wolf_king")
		if boss != null:
			var bu: Dictionary = _combat_ctrl.unit_states[boss.actor_id] as Dictionary
			bu["aggro_radius_px"] = 235.0
			_add_interactable("wolf_altar_trigger", "boss_intro", Vector2(1875.0, 505.0), 150.0, "踏上苍木灵枢祭坛迎战【雾隐狼王】 [F]", "")

	_add_zone_portal(Rect2(35.0, 1005.0, 130.0, 170.0), "qinglan_pass", "from_cave", "◀── 拾级返回青岚破庙")


## ==================== 物理帧循环、Y-Sort 55% 遮挡半透与纯键鼠交互 ====================
func _is_alt_highlight_active() -> bool:
	if InputRouter.current_mode != InputRouter.MODE_WORLD_COMBAT or _combat_ctrl.in_combat:
		return false
	return InputRouter.alt_held or _alt_key_down


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_alt_key_down = false
		if _alt_nameplate_overlay != null:
			_alt_nameplate_overlay.queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		var kcode: Key = kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode
		if kcode == KEY_ALT:
			_alt_key_down = kev.pressed and (InputRouter.current_mode == InputRouter.MODE_WORLD_COMBAT)
			_update_interact_prompt_and_cursor()
			if _alt_nameplate_overlay != null:
				_alt_nameplate_overlay.queue_redraw()


func _sync_single_ambient_actor_3d(act: BattleActor, dt: float) -> void:
	if _stage_3d == null or act == null or not is_instance_valid(act):
		return
	act.use_3d_stage = true
	act.stage_3d_ref = _stage_3d
	if act._sprite != null:
		act._sprite.visible = false
	if act._skeletal_rig != null:
		act._skeletal_rig.visible = false
	_stage_3d.ensure_actor_3d(act, 0.96)
	_stage_3d.sync_actor_state_3d(act, dt, 1, act.get_hit_flash_ratio(), act.modulate.a if act.visible else 0.0, 0)


func _sync_all_world_actors_into_3d(dt: float) -> void:
	if _stage_3d == null:
		return
	for pa_v: Variant in _combat_ctrl.party_actors.values():
		var pa_3d: BattleActor = pa_v as BattleActor
		if pa_3d != null and is_instance_valid(pa_3d):
			_stage_3d.ensure_actor_3d(pa_3d, 1.0)
			var orb_cnt: int = 0
			if pa_3d.actor_id == "gu_changqing" and _combat_ctrl.in_combat:
				orb_cnt = 3 if bool(CampaignState.world_flags.get("met_pei_zhao", false)) else (2 if bool(CampaignState.world_flags.get("peddler_gem_bought", false)) else 1)
			_stage_3d.sync_actor_state_3d(pa_3d, dt, pa_3d.combo_stage_visual, pa_3d.get_hit_flash_ratio(), 0.0 if pa_3d.is_assist_standby else 1.0, orb_cnt)
	if _combat_ctrl.pet_actor != null and is_instance_valid(_combat_ctrl.pet_actor):
		_stage_3d.ensure_actor_3d(_combat_ctrl.pet_actor, 0.95)
		_stage_3d.sync_actor_state_3d(_combat_ctrl.pet_actor, dt, 1, _combat_ctrl.pet_actor.get_hit_flash_ratio(), 1.0, 0)
	for ea_3d: BattleActor in _combat_ctrl.enemy_actors:
		if ea_3d != null and is_instance_valid(ea_3d):
			_stage_3d.ensure_actor_3d(ea_3d, ea_3d.base_scale_mult)
			var ea_alpha: float = 1.0 if (ea_3d.alive or ea_3d._death_dissolve < 0.55) else clampf(1.0 - (ea_3d._death_dissolve - 0.55) / 0.70, 0.0, 1.0)
			_stage_3d.sync_actor_state_3d(ea_3d, dt, 1, ea_3d.get_hit_flash_ratio(), ea_alpha, 0)
	for npc_3d: BattleActor in _npc_actors:
		_sync_single_ambient_actor_3d(npc_3d, dt)
	_sync_single_ambient_actor_3d(_tea_spy_actor, dt)
	_sync_single_ambient_actor_3d(_sick_villager_actor, dt)


func _physics_process(delta: float) -> void:
	if InputRouter.current_mode == InputRouter.MODE_WORLD_COMBAT:
		_combat_ctrl.step_world_and_combat(delta, ZONE_BOUNDS)
		if _lmb_down and not _is_dragging_box and not _combat_ctrl.tactical_paused:
			_lmb_combo_hold_timer -= delta
			if _lmb_combo_hold_timer <= 0.0:
				_lmb_combo_hold_timer = 0.08
				_combat_ctrl.trigger_lmb_sword_combo(get_global_mouse_position(), ZONE_BOUNDS)
		for npc_step: BattleActor in _npc_actors:
			if is_instance_valid(npc_step):
				npc_step.step_visuals(delta, delta, false)
				_sync_single_ambient_actor_3d(npc_step, delta)
		if _tea_spy_actor != null and is_instance_valid(_tea_spy_actor):
			_tea_spy_actor.step_visuals(delta, delta, false)
			_sync_single_ambient_actor_3d(_tea_spy_actor, delta)
		if _sick_villager_actor != null and is_instance_valid(_sick_villager_actor):
			_sick_villager_actor.step_visuals(delta, delta, false)
			_sync_single_ambient_actor_3d(_sick_villager_actor, delta)
		_step_pending_auto_interact()
		_check_dynamic_zone_triggers()
		_check_portal_overlap()
		_update_interact_prompt_and_cursor()
		_step_ambient_world_barks(delta)
	else:
		_lmb_down = false
		_alt_key_down = false
		_pending_auto_interact.clear()
		_clear_all_hover_outlines()
	if _alt_nameplate_overlay != null:
		_alt_nameplate_overlay.queue_redraw()
	if _canal_water_canvas != null and is_instance_valid(_canal_water_canvas) and not SaveManager.reduced_motion:
		_canal_water_canvas.queue_redraw()
	if not SaveManager.reduced_motion and not _combat_ctrl.tactical_paused and CampaignState.current_zone_id != "cangmu_cave":
		for r_i: int in range(_rain_streaks.size()):
			var rp: Vector2 = _rain_streaks[r_i] + Vector2(-210.0, 520.0) * delta
			if rp.x < 0.0:
				rp.x += ZONE_BOUNDS.size.x
			if rp.y > ZONE_BOUNDS.size.y:
				rp.y -= ZONE_BOUNDS.size.y
			_rain_streaks[r_i] = rp
	if not _cliff_mist_nodes.is_empty() and not SaveManager.reduced_motion:
		for cm: Dictionary in _cliff_mist_nodes:
			var csp: Sprite2D = cm.get("sprite", null) as Sprite2D
			if csp != null and is_instance_valid(csp):
				var base_mp: Vector2 = cm.get("base_pos", Vector2.ZERO) as Vector2
				var m_seed: float = float(cm.get("seed", 0.0))
				csp.position = base_mp + Vector2(sin(_env_anim_clock * 0.24 + m_seed) * 42.0, cos(_env_anim_clock * 0.18 + m_seed) * 6.0)

	# 镜头平滑跟随当前主控角色（Space 凝时允许 WASD 自由巡览战场），并以 force_update_scroll() 实现 2D/3D 0-帧绝对同步！
	if _hover_fresh_clock > 0.0:
		_hover_fresh_clock = maxf(0.0, _hover_fresh_clock - delta)
	_step_camera_zoom(delta)
	if _cutin_3d != null:
		_cutin_3d.set_tactical_paused(_combat_ctrl.tactical_paused)
	if _notify_overlay != null:
		_notify_overlay.tactical_paused = _combat_ctrl.tactical_paused
	var ctrl_pos: Vector2 = _combat_ctrl.get_controlled_actor_pos()
	if not _combat_ctrl.tactical_paused:
		_camera.position = ctrl_pos
	elif InputRouter.current_mode == InputRouter.MODE_WORLD_COMBAT:
		var pan_v: Vector2 = InputRouter.get_movement_vector()
		if pan_v.length_squared() > 0.001:
			var pan_spd: float = 540.0 / maxf(0.6, _camera.zoom.x)
			var next_cam: Vector2 = _camera.position + pan_v * pan_spd * minf(delta, 0.05)
			var half_v: Vector2 = (get_viewport_rect().size * 0.5) / maxf(0.5, _camera.zoom.x)
			_camera.position = Vector2(
				clampf(next_cam.x, ZONE_BOUNDS.position.x + half_v.x, maxf(ZONE_BOUNDS.position.x + half_v.x, ZONE_BOUNDS.end.x - half_v.x)),
				clampf(next_cam.y, ZONE_BOUNDS.position.y + half_v.y, maxf(ZONE_BOUNDS.position.y + half_v.y, ZONE_BOUNDS.end.y - half_v.y))
			)
	_camera.force_update_scroll()
	if _stage_3d != null:
		_stage_3d.sync_camera_2d(_camera.get_screen_center_position(), _camera.zoom)
	_parallax_bg.position = -_camera.get_screen_center_position() * 0.08 - Vector2(60.0, 40.0)
	_step_m4_lighting_and_foreground(delta)
	_step_r9_world_interactions(delta)
	for pm: Node2D in _portal_markers:
		if is_instance_valid(pm):
			pm.queue_redraw()

	# Layer 2 屋檐与古树树冠 55% 遮挡半透平滑过渡 + 角色淡青墨剪影（20-art-bible.md 第 5.3 节）
	_update_ysort_occlusion_fade(delta)


func _on_camera_zoom_step(delta_steps: int) -> void:
	if InputRouter.current_mode != InputRouter.MODE_WORLD_COMBAT:
		return
	if _casket.visible or _modals.visible or _narrative.visible or _recap_scroll.visible:
		return
	set_camera_zoom_user_target(_user_zoom_target + float(delta_steps) * CAM_ZOOM_STEP)


func set_camera_zoom_user_target(target_z: float) -> void:
	_user_zoom_target = clampf(target_z, CAM_ZOOM_MIN, CAM_ZOOM_MAX)


func trigger_combat_zoom_pulse(strength: float = 0.14, hold_sec: float = 0.55) -> void:
	if SaveManager.reduced_motion or _combat_ctrl == null or _combat_ctrl.tactical_paused:
		return
	_zoom_pulse = maxf(_zoom_pulse, clampf(strength, 0.0, 0.24))
	_zoom_pulse_duration = maxf(0.20, hold_sec)
	_zoom_pulse_timer = _zoom_pulse_duration


func _step_camera_zoom(delta: float) -> void:
	if _camera == null:
		return
	# Detect explicit external zoom override (e.g. QA gates forcing 1.0x 1:1 backdrop calibration)
	if absf(_camera.zoom.x - _last_applied_zoom) > 0.002:
		var ext_z: float = clampf(_camera.zoom.x, 0.50, CAM_ZOOM_MAX)
		_user_zoom_target = ext_z
		_cur_zoom = ext_z
		_zoom_pulse = 0.0
		_zoom_pulse_timer = 0.0
		_last_applied_zoom = ext_z
		return
	var dt: float = clampf(delta, 0.0, 0.08)
	var pulse_add: float = 0.0
	if _zoom_pulse_timer > 0.0 and not SaveManager.reduced_motion:
		if not (_combat_ctrl != null and _combat_ctrl.tactical_paused):
			_zoom_pulse_timer = maxf(0.0, _zoom_pulse_timer - dt)
		var u: float = _zoom_pulse_timer / maxf(0.05, _zoom_pulse_duration)
		# Smooth rise-hold-ease-out envelope (peaks fast, returns softly)
		var env: float = sin(minf(1.0, (1.0 - u) * 3.0) * PI * 0.5) * u
		pulse_add = _zoom_pulse * env
		if _zoom_pulse_timer <= 0.001:
			_zoom_pulse = 0.0
	var want_z: float = clampf(_user_zoom_target + pulse_add, CAM_ZOOM_MIN, CAM_ZOOM_MAX + 0.12)
	if SaveManager.reduced_motion:
		_cur_zoom = _user_zoom_target
	else:
		_cur_zoom = lerpf(_cur_zoom, want_z, clampf(dt * 9.5, 0.0, 1.0))
	if absf(_cur_zoom - _camera.zoom.x) > 0.0005:
		_camera.zoom = Vector2(_cur_zoom, _cur_zoom)
	_last_applied_zoom = _camera.zoom.x


func _step_pending_auto_interact() -> void:
	if _pending_auto_interact.is_empty():
		return
	if _combat_ctrl.in_combat or InputRouter.get_movement_vector().length_squared() > 0.001:
		_pending_auto_interact.clear()
		return
	var ctrl_a: BattleActor = _combat_ctrl.get_controlled_actor()
	if ctrl_a != null and not ctrl_a.has_move_waypoint:
		var check_pos: Vector2 = ctrl_a.position
		var pkind_s: String = str(_pending_auto_interact.get("kind", ""))
		var pid_s: String = str(_pending_auto_interact.get("id", ""))
		var near_ok: bool = false
		if pkind_s == "npc":
			for n_c: BattleActor in _npc_actors:
				if is_instance_valid(n_c) and n_c.actor_id == pid_s and n_c.position.distance_to(check_pos) <= 232.0:
					near_ok = true
					break
		elif pkind_s == "inter":
			for i_c: Dictionary in _interactables:
				if str(i_c.get("id", "")) == pid_s and _interact_distance_to(check_pos, i_c.get("pos", Vector2.ZERO) as Vector2) <= maxf(212.0, float(i_c.get("radius", 120.0))):
					near_ok = true
					break
		if not near_ok:
			_pending_auto_interact.clear()
			return
	var ctrl_pos: Vector2 = _combat_ctrl.get_controlled_actor_pos()
	var pkind: String = str(_pending_auto_interact.get("kind", ""))
	var pid: String = str(_pending_auto_interact.get("id", ""))
	if pkind == "npc":
		var target_npc: BattleActor = null
		for npc: BattleActor in _npc_actors:
			if is_instance_valid(npc) and npc.actor_id == pid:
				target_npc = npc
				break
		if target_npc == null:
			_pending_auto_interact.clear()
			return
		if target_npc.position.distance_to(ctrl_pos) <= 232.0:
			_pending_auto_interact.clear()
			_combat_ctrl.command_move_selected_to(ctrl_pos)
			_trigger_npc_dialogue(target_npc.actor_id)
	elif pkind == "inter":
		var target_inter: Dictionary = {}
		for inter: Dictionary in _interactables:
			if str(inter.get("id", "")) == pid:
				target_inter = inter
				break
		if target_inter.is_empty():
			_pending_auto_interact.clear()
			return
		var ipos: Vector2 = target_inter.get("pos", Vector2.ZERO) as Vector2
		if _interact_distance_to(ctrl_pos, ipos) <= maxf(212.0, float(target_inter.get("radius", 120.0))):
			_pending_auto_interact.clear()
			_combat_ctrl.command_move_selected_to(ctrl_pos)
			_activate_interactable(target_inter)


func _update_ysort_occlusion_fade(delta: float) -> void:
	var living_actors: Array[BattleActor] = []
	for cid_var: Variant in _combat_ctrl.party_actors.keys():
		var pa: BattleActor = _combat_ctrl.party_actors[str(cid_var)] as BattleActor
		if pa != null and is_instance_valid(pa):
			if pa.alive and not pa.is_assist_standby:
				living_actors.append(pa)
			else:
				pa.set_occlusion_state(false, delta)
	if _combat_ctrl.pet_actor != null and is_instance_valid(_combat_ctrl.pet_actor):
		if _combat_ctrl.pet_actor.alive:
			living_actors.append(_combat_ctrl.pet_actor)
		else:
			_combat_ctrl.pet_actor.set_occlusion_state(false, delta)

	for occ: Dictionary in _occluder_sprites:
		var sp: Sprite2D = occ["sprite"] as Sprite2D
		if not is_instance_valid(sp):
			continue
		var canopy_rect: Rect2 = occ["rect"] as Rect2
		var occluded: bool = false
		for act: BattleActor in living_actors:
			var ppos: Vector2 = act.position
			if ppos.y < sp.position.y - 6.0 and canopy_rect.has_point(ppos + Vector2(0.0, -65.0)):
				occluded = true
				break
		var target_a: float = 0.55 if occluded else 1.0
		sp.modulate.a = move_toward(sp.modulate.a, target_a, delta * 3.5)

	for act_occ: BattleActor in living_actors:
		var actor_occluded: bool = false
		for occ2: Dictionary in _occluder_sprites:
			var sp2: Sprite2D = occ2["sprite"] as Sprite2D
			if not is_instance_valid(sp2):
				continue
			var crect2: Rect2 = occ2["rect"] as Rect2
			if act_occ.position.y < sp2.position.y - 6.0 and crect2.has_point(act_occ.position + Vector2(0.0, -65.0)):
				actor_occluded = true
				break
		act_occ.set_occlusion_state(actor_occluded, delta)


func _unhandled_input(event: InputEvent) -> void:
	if InputRouter.current_mode != InputRouter.MODE_WORLD_COMBAT:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		var world_pt: Vector2 = get_canvas_transform().affine_inverse() * mb.position

		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_lmb_start_screen = mb.position
				_is_dragging_box = false
				if _combat_ctrl.tactical_paused:
					_lmb_down = true
				_handle_left_click_world(world_pt)
			else:
				_lmb_down = false
				if _is_dragging_box:
					_finish_box_selection(mb.position)
					_is_dragging_box = false
					_hud.set_box_selection_visual(false, Rect2())

		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_handle_right_click_world(world_pt)

	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _lmb_down and _combat_ctrl.tactical_paused:
			if (mm.position - _lmb_start_screen).length() >= 18.0:
				_is_dragging_box = true
				var r_pos: Vector2 = Vector2(minf(_lmb_start_screen.x, mm.position.x), minf(_lmb_start_screen.y, mm.position.y))
				_hud.set_box_selection_visual(true, Rect2(r_pos, (mm.position - _lmb_start_screen).abs()))
		var w_override: Vector2 = get_canvas_transform().affine_inverse() * mm.position
		_update_interact_prompt_and_cursor(true, w_override)


func _clear_box_selection() -> void:
	if _combat_ctrl == null:
		return
	_combat_ctrl.box_selected_ids.clear()
	for pa_v: Variant in _combat_ctrl.party_actors.values():
		var pa: BattleActor = pa_v as BattleActor
		if is_instance_valid(pa):
			pa.is_box_selected = false
	if _combat_ctrl.pet_actor != null and is_instance_valid(_combat_ctrl.pet_actor):
		_combat_ctrl.pet_actor.is_box_selected = false


func _handle_left_click_world(world_pt: Vector2) -> void:
	# 1. 脱战状态下直点城镇 NPC 或可交互器物：保持就近交谈或自动趋近交互（EL-06）
	if not _combat_ctrl.in_combat:
		for npc_l: BattleActor in _npc_actors:
			if is_instance_valid(npc_l) and _is_npc_hit_point(npc_l, world_pt, false):
				_lmb_down = false
				_clear_box_selection()
				if npc_l.position.distance_to(_combat_ctrl.get_controlled_actor_pos()) <= 240.0:
					_pending_auto_interact.clear()
					_trigger_npc_dialogue(npc_l.actor_id)
				else:
					_pending_auto_interact = {"kind": "npc", "id": npc_l.actor_id}
					_combat_ctrl.command_move_selected_to(npc_l.position)
				return
		var lut_hit_l: String = _stage_3d.sample_painted_interactable_id_at(world_pt) if _stage_3d != null else ""
		for inter_l: Dictionary in _interactables:
			if _is_interactable_hit_point(inter_l, world_pt, false, lut_hit_l):
				_lmb_down = false
				_clear_box_selection()
				var ipos_l: Vector2 = inter_l.get("pos", Vector2.ZERO) as Vector2
				if _interact_distance_to(_combat_ctrl.get_controlled_actor_pos(), ipos_l) <= maxf(220.0, float(inter_l.get("radius", 120.0))):
					_pending_auto_interact.clear()
					_activate_interactable(inter_l)
				else:
					_pending_auto_interact = {"kind": "inter", "id": str(inter_l.get("id", ""))}
					_combat_ctrl.command_move_selected_to(ipos_l)
				return

	# 2. 检测是否点击到敌方目标（含演武木人桩）
	_pending_auto_interact.clear()
	var clicked_enemy: BattleActor = null
	for ea: BattleActor in _combat_ctrl.enemy_actors:
		if is_instance_valid(ea) and ea.alive and ea.contains_world_point(world_pt):
			clicked_enemy = ea
			_combat_ctrl.set_locked_enemy(ea.actor_id, false)
			break

	# UX-10 / A2: 城镇脱战安全区点击空地绝不抽剑砍空气（仅点击敌人/木人桩，或在演武空地/野外交战态才挥剑！）
	if not _combat_ctrl.in_combat and clicked_enemy == null:
		if not _combat_ctrl.tactical_paused:
			_clear_box_selection()
		var in_town_safe: bool = (CampaignState.current_zone_id == "tingyu_town" and not RtwpCombatController.TRAINING_GROUND_RECT.has_point(_combat_ctrl.get_controlled_actor_pos()))
		if in_town_safe:
			_lmb_down = false
			return

	_lmb_down = true
	_lmb_combo_hold_timer = 0.26
	_combat_ctrl.trigger_lmb_sword_combo(world_pt, ZONE_BOUNDS)


func _interact_distance_to(pt: Vector2, ipos: Vector2) -> float:
	# 兼顾贴图底边与立面器物腹心（y-46），使角色环绕丹炉/药柜任意方位均无交互死角！
	return minf(pt.distance_to(ipos), pt.distance_to(ipos + Vector2(0.0, -46.0)))


func _is_npc_hit_point(npc: BattleActor, pt: Vector2, _include_hovered: bool = false) -> bool:
	if not is_instance_valid(npc):
		return false
	if npc.use_3d_stage:
		return npc.contains_world_point(pt)
	if npc._sprite != null and npc._sprite.texture != null:
		var local_pt: Vector2 = npc._sprite.to_local(pt) - npc._sprite.offset
		var reg: Rect2 = npc._sprite.region_rect
		var rw: int = int(reg.size.x) if npc._sprite.region_enabled else npc._sprite.texture.get_width()
		var rh: int = int(reg.size.y) if npc._sprite.region_enabled else npc._sprite.texture.get_height()
		if local_pt.x >= -6.0 and local_pt.x < float(rw) + 6.0 and local_pt.y >= -6.0 and local_pt.y < float(rh) + 6.0:
			var img: Image = _get_cached_tex_image(npc._sprite.texture)
			if img != null and not img.is_empty():
				var lx: float = (float(rw) - 1.0 - local_pt.x) if npc._sprite.flip_h else local_pt.x
				var bx: int = int(floor(lx)) + (int(reg.position.x) if npc._sprite.region_enabled else 0)
				var by: int = int(floor(local_pt.y)) + (int(reg.position.y) if npc._sprite.region_enabled else 0)
				for off: Vector2i in [Vector2i(0, 0), Vector2i(-6, 0), Vector2i(6, 0), Vector2i(0, -6), Vector2i(0, 6)]:
					var sx: int = clampi(bx + off.x, 0, img.get_width() - 1)
					var sy: int = clampi(by + off.y, 0, img.get_height() - 1)
					if img.get_pixel(sx, sy).a > 0.08:
						return true
				return pt.distance_to(npc.position + Vector2(0.0, -32.0)) <= 30.0
	return npc.contains_world_point(pt)


func _get_cached_tex_image(tex: Texture2D) -> Image:
	if tex == null:
		return null
	var key: String = tex.resource_path if tex.resource_path != "" else str(tex.get_instance_id())
	if _tex_hit_images.has(key):
		return _tex_hit_images[key] as Image
	var img: Image = tex.get_image()
	if img != null and not img.is_empty() and img.is_compressed():
		img.decompress()
	_tex_hit_images[key] = img
	return img


func _is_interactable_hit_point(inter: Dictionary, pt: Vector2, _include_hovered: bool = false, pre_lut_id: String = "") -> bool:
	if float(inter.get("radius", 0.0)) <= 0.0:
		return false
	var iid: String = str(inter.get("id", ""))
	if iid != "":
		var lut_id: String = pre_lut_id if pre_lut_id != "" else (_stage_3d.sample_painted_interactable_id_at(pt) if _stage_3d != null else "")
		if lut_id == iid:
			return true
	var ipos: Vector2 = inter.get("pos", Vector2.ZERO) as Vector2
	var d_i: float = _interact_distance_to(pt, ipos)
	var raw_sp: Variant = inter.get("sprite", null)
	var sp: Sprite2D = (raw_sp as Sprite2D) if (raw_sp != null and is_instance_valid(raw_sp)) else null
	if sp != null and sp.texture != null:
		var local_pt: Vector2 = sp.to_local(pt) - sp.offset
		var w_px: int = sp.texture.get_width()
		var h_px: int = sp.texture.get_height()
		if local_pt.x >= -6.0 and local_pt.x < float(w_px) + 6.0 and local_pt.y >= -6.0 and local_pt.y < float(h_px) + 6.0:
			var img: Image = _get_cached_tex_image(sp.texture)
			if img != null and not img.is_empty():
				var bx: int = int(floor(local_pt.x))
				var by: int = int(floor(local_pt.y))
				for off: Vector2i in [Vector2i(0, 0), Vector2i(-6, 0), Vector2i(6, 0), Vector2i(0, -6), Vector2i(0, 6)]:
					var sx: int = clampi(bx + off.x, 0, img.get_width() - 1)
					var sy: int = clampi(by + off.y, 0, img.get_height() - 1)
					if img.get_pixel(sx, sy).a > 0.08:
						return true
				return d_i <= 46.0
			var cx: float = float(w_px) * 0.5
			var cy: float = float(h_px) * 0.52
			var d_diamond: float = absf(local_pt.x - cx) / maxf(1.0, float(w_px) * 0.44) + absf(local_pt.y - cy) / maxf(1.0, float(h_px) * 0.46)
			return d_diamond <= 1.04
		return d_i <= 46.0
	return d_i <= 78.0


func _handle_right_click_world(world_pt: Vector2) -> void:
	# 1. 右键敌人：锁定并开启自动平砍（若为演武木人桩则仅锁定/趋近并保持脱战，绝不误拉进真实战斗）！
	for ea: BattleActor in _combat_ctrl.enemy_actors:
		if is_instance_valid(ea) and ea.alive and (ea.contains_world_point(world_pt) or (_hover_fresh_clock > 0.0 and ea.is_hovered)):
			_pending_auto_interact.clear()
			_combat_ctrl.set_locked_enemy(ea.actor_id, true)
			if not _combat_ctrl.in_combat:
				var eu: Dictionary = _combat_ctrl.unit_states.get(ea.actor_id, {}) as Dictionary
				if bool(eu.get("is_training_dummy", false)):
					var cur_p: Vector2 = _combat_ctrl.get_controlled_actor_pos()
					var d_dum: float = ea.position.distance_to(cur_p)
					if d_dum > 135.0:
						var appr_d: Vector2 = (ea.position - cur_p).normalized()
						_combat_ctrl.command_move_selected_to(ea.position - appr_d * 86.0)
					return
				if ea.position.distance_to(_combat_ctrl.get_controlled_actor_pos()) <= 420.0:
					_combat_ctrl.engage_enemy_group(str(eu.get("group_id", "")), _combat_ctrl.get_controlled_char_id(), true)
				else:
					_combat_ctrl.command_move_selected_to(ea.position)
			return

	# 2. 右键 NPC 或交互器物：近处直接交谈/开启，远处自动趋近并在抵达瞬间触发交互（绝不误生地面青玉水波）！
	if not _combat_ctrl.in_combat:
		for npc: BattleActor in _npc_actors:
			if is_instance_valid(npc) and (_is_npc_hit_point(npc, world_pt, false) or (_hover_fresh_clock > 0.0 and npc.is_hovered)):
				if npc.position.distance_to(_combat_ctrl.get_controlled_actor_pos()) <= 240.0:
					_pending_auto_interact.clear()
					_trigger_npc_dialogue(npc.actor_id)
				else:
					_pending_auto_interact = {"kind": "npc", "id": npc.actor_id}
					_combat_ctrl.command_move_selected_to(npc.position)
				return
		var lut_hit_r: String = _stage_3d.sample_painted_interactable_id_at(world_pt) if _stage_3d != null else ""
		for inter: Dictionary in _interactables:
			if _is_interactable_hit_point(inter, world_pt, false, lut_hit_r):
				var ipos: Vector2 = inter.get("pos", Vector2.ZERO) as Vector2
				if _interact_distance_to(_combat_ctrl.get_controlled_actor_pos(), ipos) <= maxf(220.0, float(inter.get("radius", 120.0))):
					_pending_auto_interact.clear()
					_activate_interactable(inter)
				else:
					_pending_auto_interact = {"kind": "inter", "id": str(inter.get("id", ""))}
					_combat_ctrl.command_move_selected_to(ipos)
				return

	# 3. 右键地面：指挥选中队员或当前主控角色移动走位，并绽放青玉水波落点（敌/NPC/器物已提前返回，绝不误生水波）！
	_pending_auto_interact.clear()
	_combat_ctrl.command_move_selected_to(world_pt)
	if _ground_vfx != null:
		_ground_vfx.spawn_move_ripple(world_pt)


func _finish_box_selection(end_screen: Vector2) -> void:
	var r_pos: Vector2 = Vector2(minf(_lmb_start_screen.x, end_screen.x), minf(_lmb_start_screen.y, end_screen.y))
	var r_size: Vector2 = (end_screen - _lmb_start_screen).abs()
	var srect: Rect2 = Rect2(r_pos, r_size)
	_combat_ctrl.box_selected_ids.clear()

	var vp_half: Vector2 = get_viewport_rect().size * 0.5
	var cam_c: Vector2 = _camera.get_screen_center_position()

	for cid_var: Variant in _combat_ctrl.party_actors.keys():
		var cid: String = str(cid_var)
		var pa: BattleActor = _combat_ctrl.party_actors[cid] as BattleActor
		var scr_pt: Vector2 = (pa.position - Vector2(0.0, 55.0) - cam_c) * _camera.zoom + vp_half
		var hit: bool = pa.alive and srect.has_point(scr_pt)
		pa.is_box_selected = hit
		if hit:
			_combat_ctrl.box_selected_ids.append(cid)

	if _combat_ctrl.pet_actor != null and _combat_ctrl.pet_actor.alive:
		var p_scr: Vector2 = (_combat_ctrl.pet_actor.position - Vector2(0.0, 35.0) - cam_c) * _camera.zoom + vp_half
		var phit: bool = srect.has_point(p_scr)
		_combat_ctrl.pet_actor.is_box_selected = phit
		if phit:
			_combat_ctrl.box_selected_ids.append(_combat_ctrl.pet_actor.actor_id)


func _clear_all_hover_outlines() -> void:
	_hovered_interactable_id = ""
	if _combat_ctrl != null:
		_combat_ctrl.hovered_world_actor_id = ""
		for ea_c: BattleActor in _combat_ctrl.enemy_actors:
			if is_instance_valid(ea_c) and ea_c.is_hovered:
				ea_c.is_hovered = false
				ea_c.queue_redraw()
		for pa_var_c: Variant in _combat_ctrl.party_actors.values():
			var pa_c: BattleActor = pa_var_c as BattleActor
			if is_instance_valid(pa_c) and pa_c.is_hovered:
				pa_c.is_hovered = false
				pa_c.queue_redraw()
	for inter_c: Dictionary in _interactables:
		var raw_sp_c: Variant = inter_c.get("sprite", null)
		if raw_sp_c != null and is_instance_valid(raw_sp_c):
			var sp_c: Sprite2D = raw_sp_c as Sprite2D
			if sp_c != null and sp_c.material is ShaderMaterial:
				(sp_c.material as ShaderMaterial).set_shader_parameter("outline_intensity", 0.0)
	for npc_c: BattleActor in _npc_actors:
		if is_instance_valid(npc_c):
			if npc_c.is_hovered:
				npc_c.is_hovered = false
				npc_c.queue_redraw()
			if npc_c._overlay_canvas != null and is_instance_valid(npc_c._overlay_canvas):
				npc_c._overlay_canvas.queue_redraw()
			if npc_c._sprite != null and is_instance_valid(npc_c._sprite) and npc_c._sprite.material is ShaderMaterial:
				(npc_c._sprite.material as ShaderMaterial).set_shader_parameter("outline_intensity", 0.0)
	if _hud != null:
		_hud.set_interact_prompt("")
	_set_cursor_mode(0)


func _find_best_nearby_interact_target(ctrl_pos: Vector2) -> Dictionary:
	if _combat_ctrl.in_combat:
		return {}
	var best_npc: BattleActor = null
	var best_nd: float = 175.0
	for npc: BattleActor in _npc_actors:
		if is_instance_valid(npc):
			var dn: float = ctrl_pos.distance_to(npc.position)
			if dn <= best_nd:
				best_nd = dn
				best_npc = npc

	var best_inter: Dictionary = {}
	var best_idist: float = 9999.0
	for inter: Dictionary in _interactables:
		var irad: float = float(inter.get("radius", 120.0))
		if irad <= 0.0:
			continue
		var ipos: Vector2 = inter.get("pos", Vector2.ZERO) as Vector2
		var di: float = _interact_distance_to(ctrl_pos, ipos)
		if di <= irad and di < best_idist:
			best_idist = di
			best_inter = inter

	if best_npc != null and best_npc.actor_id == "shen_npc" and best_nd <= 135.0 and str(best_inter.get("id", "")) == "yaolu_shop":
		return {"kind": "npc", "npc": best_npc}
	if not best_inter.is_empty() and (best_npc == null or best_idist <= best_nd + 18.0):
		return {"kind": "inter", "inter": best_inter}
	if best_npc != null:
		return {"kind": "npc", "npc": best_npc}
	return {}


func _update_interact_prompt_and_cursor(has_world_override: bool = false, world_override: Vector2 = Vector2.ZERO) -> void:
	if has_world_override:
		_hover_fresh_clock = 0.08
	var wmouse: Vector2 = world_override if has_world_override else get_global_mouse_position()
	_combat_ctrl.hovered_world_actor_id = ""
	var over_enemy: bool = false
	var over_interact: bool = false
	var alt_active: bool = _is_alt_highlight_active()

	for ea: BattleActor in _combat_ctrl.enemy_actors:
		if is_instance_valid(ea):
			var next_ehov: bool = ea.alive and ea.contains_world_point(wmouse)
			if ea.is_hovered != next_ehov:
				ea.is_hovered = next_ehov
				ea.queue_redraw()
			if ea.is_hovered:
				over_enemy = true

	for cid_var: Variant in _combat_ctrl.party_actors.keys():
		var cid: String = str(cid_var)
		var raw_pa: Variant = _combat_ctrl.party_actors[cid]
		if raw_pa != null and is_instance_valid(raw_pa):
			var pa: BattleActor = raw_pa as BattleActor
			var next_phov: bool = pa.alive and pa.contains_world_point(wmouse)
			if pa.is_hovered != next_phov:
				pa.is_hovered = next_phov
				pa.queue_redraw()
			if pa.is_hovered:
				_combat_ctrl.hovered_world_actor_id = cid

	for npc: BattleActor in _npc_actors:
		if is_instance_valid(npc):
			var next_nhov: bool = (not _combat_ctrl.in_combat) and _is_npc_hit_point(npc, wmouse, false)
			if npc.is_hovered != next_nhov:
				npc.is_hovered = next_nhov
				npc.queue_redraw()
				if npc._overlay_canvas != null and is_instance_valid(npc._overlay_canvas):
					npc._overlay_canvas.queue_redraw()
			if npc.is_hovered:
				over_interact = true
			if npc._sprite != null and is_instance_valid(npc._sprite) and npc._sprite.material is ShaderMaterial:
				var npc_sm: ShaderMaterial = npc._sprite.material as ShaderMaterial
				npc_sm.set_shader_parameter("outline_intensity", 1.0 if npc.is_hovered else (0.38 if alt_active else 0.0))

	# 器物悬停像素级精准拾取（优先采样手绘底图 LUT，再退化至贴图透明像素与坐标半径）
	var best_hover_inter_idx: int = -1
	var best_hover_dist: float = 99999.0
	if not _combat_ctrl.in_combat:
		var lut_hit_h: String = _stage_3d.sample_painted_interactable_id_at(wmouse) if _stage_3d != null else ""
		for idx_i: int in range(_interactables.size()):
			var inter_h: Dictionary = _interactables[idx_i]
			if not _is_interactable_hit_point(inter_h, wmouse, false, lut_hit_h):
				continue
			if lut_hit_h != "" and str(inter_h.get("id", "")) == lut_hit_h:
				best_hover_inter_idx = idx_i
				break
			var ipos_h: Vector2 = inter_h.get("pos", Vector2.ZERO) as Vector2
			var d_h: float = _interact_distance_to(wmouse, ipos_h)
			if d_h < best_hover_dist:
				best_hover_dist = d_h
				best_hover_inter_idx = idx_i

	_hovered_interactable_id = ""
	if best_hover_inter_idx >= 0:
		over_interact = true
		_hovered_interactable_id = str(_interactables[best_hover_inter_idx].get("id", ""))

	for idx_u: int in range(_interactables.size()):
		var inter_u: Dictionary = _interactables[idx_u]
		var raw_sp_u: Variant = inter_u.get("sprite", null)
		if raw_sp_u != null and is_instance_valid(raw_sp_u):
			var sp_u: Sprite2D = raw_sp_u as Sprite2D
			if sp_u != null and sp_u.material is ShaderMaterial:
				var sm_u: ShaderMaterial = sp_u.material as ShaderMaterial
				var is_hov: bool = (idx_u == best_hover_inter_idx)
				var valid_u: bool = (float(inter_u.get("radius", 0.0)) > 0.0)
				var out_str: float = 1.0 if is_hov else (0.38 if (alt_active and valid_u) else 0.0)
				sm_u.set_shader_parameter("outline_intensity", out_str)

	var ctrl_pos: Vector2 = _combat_ctrl.get_controlled_actor_pos()
	var best_prompt: String = ""
	var best_world_anchor: Vector2 = Vector2(-1.0, -1.0)
	var best_target_pos: Vector2 = Vector2(-1.0, -1.0)
	var nearby_inter_id: String = ""
	var valid_inter_ids: Dictionary = {}
	for inter_v: Dictionary in _interactables:
		if float(inter_v.get("radius", 0.0)) > 0.0:
			valid_inter_ids[str(inter_v.get("id", ""))] = true

	var key_f_lbl: String = InputRouter.get_key_label("interact")
	var best_near: Dictionary = _find_best_nearby_interact_target(ctrl_pos)
	var near_kind: String = str(best_near.get("kind", ""))
	if near_kind == "npc":
		var npc2: BattleActor = best_near.get("npc", null) as BattleActor
		if npc2 != null and is_instance_valid(npc2):
			best_prompt = "[%s / 右键] 与 %s 交谈" % [key_f_lbl, npc2.display_name]
			best_target_pos = npc2.position
			best_world_anchor = npc2.position + Vector2(0.0, -168.0)
	elif near_kind == "inter":
		var inter_b: Dictionary = best_near.get("inter", {}) as Dictionary
		nearby_inter_id = str(inter_b.get("id", ""))
		var raw_title_b: String = str(inter_b.get("title", "[F] 交互"))
		best_prompt = raw_title_b.replace("[F ", "[%s " % key_f_lbl).replace("[F]", "[%s]" % key_f_lbl)
		var ipos_b: Vector2 = inter_b.get("pos", Vector2.ZERO) as Vector2
		best_target_pos = ipos_b
		var anchor_y: float = minf(ipos_b.y - 148.0, ctrl_pos.y - 182.0)
		best_world_anchor = Vector2(ipos_b.x, anchor_y)

	if _stage_3d != null:
		_stage_3d.sync_painted_interactable_highlights(
			_hovered_interactable_id,
			nearby_inter_id,
			alt_active and (not _combat_ctrl.in_combat),
			valid_inter_ids
		)

	var place_below: bool = false
	if best_prompt != "" and best_target_pos.x >= 0.0:
		if _has_nearby_active_bark(best_target_pos) or _has_nearby_active_bark(ctrl_pos):
			place_below = true
			best_world_anchor = Vector2(best_target_pos.x, maxf(best_target_pos.y, ctrl_pos.y) + 14.0)

	var scr_anchor: Vector2 = Vector2(-1.0, -1.0)
	if best_prompt != "" and best_world_anchor.x >= 0.0:
		var vp_half: Vector2 = get_viewport_rect().size * 0.5
		var cam_c: Vector2 = _camera.get_screen_center_position()
		scr_anchor = (best_world_anchor - cam_c) * _camera.zoom + vp_half
	_hud.set_interact_prompt(best_prompt, scr_anchor, place_below)
	if over_enemy:
		_set_cursor_mode(1)
	elif over_interact:
		_set_cursor_mode(2)
	else:
		_set_cursor_mode(0)


func _has_nearby_active_bark(ref_pos: Vector2) -> bool:
	for pa_var: Variant in _combat_ctrl.party_actors.values():
		var pa: BattleActor = pa_var as BattleActor
		if is_instance_valid(pa) and pa.has_active_bark() and pa.position.distance_to(ref_pos) <= 320.0:
			return true
	for npc: BattleActor in _npc_actors:
		if is_instance_valid(npc) and npc.has_active_bark() and npc.position.distance_to(ref_pos) <= 320.0:
			return true
	return false


func _clear_all_world_barks() -> void:
	for pa_var: Variant in _combat_ctrl.party_actors.values():
		var pa: BattleActor = pa_var as BattleActor
		if is_instance_valid(pa):
			pa.clear_world_bark()
	for npc: BattleActor in _npc_actors:
		if is_instance_valid(npc):
			npc.clear_world_bark()


func _try_interact_nearest() -> void:
	if _combat_ctrl.in_combat:
		return
	var ctrl_pos: Vector2 = _combat_ctrl.get_controlled_actor_pos()
	var best_near: Dictionary = _find_best_nearby_interact_target(ctrl_pos)
	var kind_n: String = str(best_near.get("kind", ""))
	if kind_n == "inter":
		_activate_interactable(best_near.get("inter", {}) as Dictionary)
	elif kind_n == "npc":
		var npc_t: BattleActor = best_near.get("npc", null) as BattleActor
		if npc_t != null and is_instance_valid(npc_t):
			_trigger_npc_dialogue(npc_t.actor_id)


func _trigger_npc_dialogue(npc_id: String) -> void:
	var ctrl_a: BattleActor = _combat_ctrl.get_controlled_actor()
	for n_face: BattleActor in _npc_actors:
		if is_instance_valid(n_face) and n_face.actor_id == npc_id:
			if ctrl_a != null and ctrl_a.alive:
				var to_hero: Vector2 = ctrl_a.position - n_face.position
				if to_hero.length_squared() > 1.0:
					n_face.set_facing(to_hero)
					ctrl_a.set_facing(-to_hero)
			break
	match npc_id:
		"npc_elder":
			if str(CampaignState.world_flags.get("marrow_choice", "")) == "scatter":
				_clear_all_world_barks()
				for n: BattleActor in _npc_actors:
					if n.actor_id == "npc_elder":
						n.show_world_bark("多亏灵雨天降，全镇染瘴乡亲都除根痊愈啦！恩公大德！", 4.5)
			else:
				_narrative.start_dialogue("dlg_ch01_tea_gossip")
		"npc_peddler":
			if not CampaignState.read_dialogues.has("dlg_ch01_peddler_resonance"):
				_narrative.start_dialogue("dlg_ch01_peddler_resonance")
			else:
				_modals.open_shop_modal("shop_tingyu_peddler")
		"shen_npc":
			_narrative.start_dialogue("dlg_ch01_meet_shen")
		"npc_zhou":
			if CampaignState.get_item_count("item_yaolu_jade_token") > 0 or CampaignState.unlocked_clues.has("clue_yaolu_spy_token"):
				_narrative.start_dialogue("dlg_ch01_confront_zhou")
			else:
				_clear_all_world_barks()
				for nz: BattleActor in _npc_actors:
					if nz.actor_id == "npc_zhou":
						nz.show_world_bark("咳……药庐灵草紧缺，闲杂散修莫在库房附近乱转。", 3.8)


func _activate_interactable(inter: Dictionary) -> void:
	var kind: String = str(inter.get("kind", ""))
	var iid: String = str(inter.get("id", ""))

	match kind:
		"stele":
			var sp: Sprite2D = inter.get("sprite", null) as Sprite2D
			if sp != null and ResourceLoader.exists("res://assets/world/prop_stele_lit.png"):
				sp.texture = load("res://assets/world/prop_stele_lit.png") as Texture2D
			_modals.open_stele_modal(iid, str(inter.get("title", "引灵石碑")))
		"alchemy":
			_modals.open_alchemy_furnace()
		"shop":
			_modals.open_shop_modal("shop_yaolu_pharmacy")
		"stall":
			if not CampaignState.read_dialogues.has("dlg_ch01_peddler_resonance"):
				_narrative.start_dialogue("dlg_ch01_peddler_resonance")
			else:
				_modals.open_shop_modal("shop_tingyu_peddler")
		"burnt_pill_pickup":
			if not CampaignState.opened_containers.has(iid):
				CampaignState.opened_containers[iid] = true
				CampaignState.add_item("item_burnt_pill", 1, false)
				NotifyHub.push_explore_slip("翻得弃置废丹", "拾获药童弃置的【焦黑废丹】×1，可按 B 置入断玉剑匣试炼提纯！", "loot")
				_remove_interactable_visual(inter)
		"herb":
			if not CampaignState.opened_containers.has(iid):
				CampaignState.opened_containers[iid] = true
				CampaignState.add_item("item_qingmu_leaf", 2, false)
				CampaignState.add_item("item_ningqi_herb", 2, false)
				_remove_interactable_visual(inter)
		"herb_fire":
			if not CampaignState.opened_containers.has(iid):
				CampaignState.opened_containers[iid] = true
				CampaignState.add_item("item_chiyang_fungus", 2, false)
				_remove_interactable_visual(inter)
		"herb_corrupt":
			if not CampaignState.opened_containers.has(iid):
				CampaignState.opened_containers[iid] = true
				CampaignState.add_item("item_corrupt_flower", 2, false)
				_remove_interactable_visual(inter)
		"chest_poxue":
			if not CampaignState.opened_containers.has(iid):
				CampaignState.opened_containers[iid] = true
				CampaignState.add_item("eq_pendant_poxue", 1, false)
				CampaignState.add_spirit_stones(65, false)
				_audio.play_sfx("sfx_alchemy_success", AudioDirector.TIER_A, true)
				_remove_interactable_visual(inter)
		"cliff_vista":
			CampaignState.unlock_clue("clue_golden_core_cliff")
			_clear_all_world_barks()
			var ctrl_a: BattleActor = _combat_ctrl.get_controlled_actor()
			if ctrl_a != null:
				ctrl_a.show_world_bark("断崖绝壁相隔百丈，待日后结成金丹御剑飞行再来取此秘匣。", 4.2)
		"beast_rescue":
			CampaignState.quest_states["q_side_spirit_pet"] = "stage_rescue_beast"
			_narrative.start_dialogue("dlg_ch01_rescue_beast")
		"temple_clash":
			if not bool(CampaignState.world_flags.get("met_pei_zhao", false)):
				_narrative.start_dialogue("dlg_ch01_temple_clash")
			elif not CampaignState.cleared_encounters.has("enc_temple_wolves") and not _has_living_enemy_group("enc_temple_wolves"):
				_execute_dialogue_action({"type": "spawn_temple_pack"})
		"fire_barrier":
			# 五行破禁 ①：火焚毒棘墙
			CampaignState.world_flags["vine_wall_burned"] = true
			_clear_all_world_barks()
			_audio.play_element_sfx("fire", AudioDirector.TIER_A)
			_sky_vfx.spawn_ring_burst(inter.get("pos", Vector2.ZERO) as Vector2, 160.0, UIThemeBuilder.COL_CINNABAR_RED, 0.55)
			NotifyHub.push_explore_slip("五行破禁 · 真火焚棘", "引赤阳剑火焚尽阻路腐瘴毒棘！", "unlock")
			_clear_obstacle_and_remove(inter)
		"water_barrier":
			if not bool(CampaignState.world_flags.get("miasma_pool_cleansed", false)):
				CampaignState.world_flags["miasma_pool_cleansed"] = true
				_audio.play_element_sfx("water", AudioDirector.TIER_A)
				var sp_p: Sprite2D = inter.get("sprite", null) as Sprite2D
				if sp_p != null and ResourceLoader.exists("res://assets/world/prop_miasma_pool_clean.png"):
					sp_p.texture = load("res://assets/world/prop_miasma_pool_clean.png") as Texture2D
				if _stage_3d != null:
					_stage_3d.set_cave_pool_cleansed_3d(true)
				inter["title"] = "清冽灵泉池（已由沈清禾玄水净化）"
				inter["radius"] = 0.0
				CampaignState.add_item("item_marrow_dew", 1, false)
				NotifyHub.push_explore_slip("五行破禁 · 玄水净池", "死水化作清泉，池畔古修遗刻显露真容！", "unlock")
		"remains":
			if not bool(CampaignState.world_flags.get("miasma_pool_cleansed", false)):
				_clear_all_world_barks()
				var ctrl_b: BattleActor = _combat_ctrl.get_controlled_actor()
				if ctrl_b != null:
					ctrl_b.show_world_bark("池中腐瘴扑面，须先按 F 净化前方瘴毒潭方可靠近。", 3.8)
			elif not CampaignState.read_dialogues.has("dlg_ch01_ancient_remains"):
				_narrative.start_dialogue("dlg_ch01_ancient_remains")
		"shortcut_gate":
			if not bool(CampaignState.world_flags.get("shortcut_gate_opened", false)):
				if _combat_ctrl.get_controlled_actor_pos().y > 895.0:
					_clear_all_world_barks()
					var ctrl_g: BattleActor = _combat_ctrl.get_controlled_actor()
					if ctrl_g != null:
						ctrl_g.show_world_bark("此回环石门机括设在北侧内廊，须先焚毁东侧毒棘绕回开启。", 3.8)
				else:
					CampaignState.world_flags["shortcut_gate_opened"] = true
					_audio.play_sfx("sfx_stele_activate", AudioDirector.TIER_A)
					NotifyHub.push_explore_slip("奇门捷径贯通", "古窟回环石门已开启，可直通入口石阶！", "unlock")
					var obs_i: int = int(inter.get("obstacle_idx", -1))
					if obs_i >= 0 and obs_i < _combat_ctrl.obstacle_circles.size():
						_combat_ctrl.obstacle_circles[obs_i] = {"pos": Vector2(-9999.0, -9999.0), "radius": 1.0}
					if _stage_3d != null:
						_stage_3d.set_shortcut_gate_open_3d(true)
					inter["title"] = "回环捷径石门（已贯通）"
					inter["radius"] = 0.0
		"boss_intro":
			_narrative.start_dialogue("dlg_ch01_wolf_king_intro")
		"alley_culprit":
			_narrative.start_dialogue("dlg_ch01_alley_culprit")


func _has_living_enemy_group(group_id: String) -> bool:
	for ea: BattleActor in _combat_ctrl.enemy_actors:
		if not is_instance_valid(ea) or not ea.alive:
			continue
		var eu: Dictionary = _combat_ctrl.unit_states.get(ea.actor_id, {}) as Dictionary
		if str(eu.get("group_id", "")) == group_id:
			return true
	return false


func _on_peddler_treasure_bought() -> void:
	if _audio != null:
		_audio.play_sfx("sfx_sword_box_hum", AudioDirector.TIER_S, true)
	var ctrl_a: BattleActor = _combat_ctrl.get_controlled_actor()
	if ctrl_a != null and _sky_vfx != null:
		_sky_vfx.spawn_sword_box_phantom_seal(ctrl_a.position + Vector2(0.0, -56.0), 0.72, 0.75)
		_sky_vfx.spawn_shockwave_ring(ctrl_a.position, 165.0, UIThemeBuilder.COL_BRONZE_GOLD, 0.56)
		_sky_vfx.spawn_particle_burst(ctrl_a.get_vfx_origin_world("chest"), "syn_earth_metal", 28)
	if _tea_spy_actor != null and is_instance_valid(_tea_spy_actor):
		if _sky_vfx != null:
			_sky_vfx.spawn_dash_afterimage(_tea_spy_actor, _tea_spy_actor.position, Color(0.56, 0.86, 0.84, 0.55), 0.55)
		_tea_spy_actor.queue_free()
		_tea_spy_actor = null
	NotifyHub.push_explore_slip("剑匣吞铁 · 剑魄觉醒", "习得【吞铁·分光】（主动剑诀分化双道古剑魄追击破罡）！茶寮蓑衣刀客已悄然离席潜往北山……", "unlock")
	_combat_ctrl.combat_hud_dirty.emit()


func _check_dynamic_zone_triggers() -> void:
	if _combat_ctrl.in_combat or _narrative.visible or _modals.visible or _casket.visible:
		return
	var ppos: Vector2 = _combat_ctrl.get_controlled_actor_pos()

	# 山道竹林“怀璧招劫”事件链：在地摊捡漏古剑魄残铁后路过竹林触发黑衣劫修二人组伏击（败退重返可再战防软锁）
	if CampaignState.current_zone_id == "qinglan_pass":
		if bool(CampaignState.world_flags.get("peddler_gem_bought", false)) and not bool(CampaignState.world_flags.get("rogue_ambush_cleared", false)):
			if ppos.distance_to(Vector2(1120.0, 820.0)) <= 220.0 and not _has_living_enemy_group("enc_rogue_ambush"):
				if not CampaignState.read_dialogues.has("dlg_ch01_rogue_ambush"):
					_narrative.start_dialogue("dlg_ch01_rogue_ambush")
				else:
					_execute_dialogue_action({"type": "spawn_rogue_ambush"})

		# 走近破庙大门自动触发破庙初阵与全屏动态 CG（若初阵败退未清剿腐狼群，重返大门直接再战防软锁）
		if not CampaignState.cleared_encounters.has("enc_temple_wolves") and ppos.distance_to(Vector2(1890.0, 640.0)) <= 155.0 and not _has_living_enemy_group("enc_temple_wolves"):
			if not bool(CampaignState.world_flags.get("met_pei_zhao", false)):
				_narrative.start_dialogue("dlg_ch01_temple_clash")
			else:
				_execute_dialogue_action({"type": "spawn_temple_pack"})

	elif CampaignState.current_zone_id == "cangmu_cave":
		if not bool(CampaignState.world_flags.get("wolf_king_defeated", false)) and (ppos.distance_to(Vector2(1875.0, 505.0)) <= 175.0 or ppos.distance_to(Vector2(2025.0, 545.0)) <= 325.0):
			if not CampaignState.read_dialogues.has("dlg_ch01_wolf_king_intro"):
				_narrative.start_dialogue("dlg_ch01_wolf_king_intro")


func _check_portal_overlap() -> void:
	if _combat_ctrl.in_combat:
		return
	var ppos: Vector2 = _combat_ctrl.get_controlled_actor_pos()
	for portal: Dictionary in _zone_portals:
		var prect: Rect2 = portal["rect"] as Rect2
		if prect.has_point(ppos):
			var tzone: String = str(portal["target_zone"])
			var tspawn: String = str(portal["target_spawn"])
			load_zone(tzone, tspawn, false, true)
			SaveManager.save_rolling_auto()
			return


func _execute_dialogue_action(act: Dictionary) -> void:
	var atype: String = str(act.get("type", ""))
	match atype:
		"set_flag":
			CampaignState.world_flags[str(act.get("key", ""))] = act.get("value", true)
		"recruit":
			var cid: String = str(act.get("char_id", ""))
			var slot_n: int = int(act.get("slot", 2))
			CampaignState.recruit_companion(cid, slot_n)
			_combat_ctrl.sync_party_roster_in_place()
			if cid == "shen_qinghe":
				_remove_npc_by_id("shen_npc")
				if _sick_villager_actor != null and is_instance_valid(_sick_villager_actor):
					_sick_villager_actor.queue_free()
					_sick_villager_actor = null
		"unlock_formation":
			CampaignState.unlock_formation(str(act.get("id", "dizai")), bool(act.get("auto_equip", false)))
			_combat_ctrl.sync_party_roster_in_place()
		"advance_realm":
			CampaignState.advance_member_realm(str(act.get("char_id", "gu_changqing")), str(act.get("realm_id", "qi_refining_1")), str(act.get("grade", "flawless")))
			_combat_ctrl.sync_party_roster_in_place()
		"contract_pet":
			CampaignState.contract_spirit_pet(str(act.get("pet_id", "pet_fire_fox")))
			_combat_ctrl.sync_pet_actor(_combat_ctrl.get_controlled_actor_pos() + Vector2(42.0, 32.0))
			_remove_interactable_by_id("injured_beast")
		"set_quest_stage":
			CampaignState.quest_states[str(act.get("quest_id", ""))] = str(act.get("stage", ""))
			CampaignState.journal_updated.emit()
		"unlock_clue":
			CampaignState.unlock_clue(str(act.get("id", "")))
		"add_stones":
			CampaignState.add_spirit_stones(int(act.get("amount", 0)), false)
		"add_item":
			CampaignState.add_item(str(act.get("id", "")), int(act.get("count", 1)), false)
		"add_rep":
			CampaignState.add_faction_reputation(str(act.get("faction_id", "")), int(act.get("amount", 0)))
		"add_bond":
			CampaignState.add_companion_bond(str(act.get("char_id", "")), int(act.get("amount", 1)))
		"mark_night_talk":
			var ntid: String = str(act.get("id", ""))
			if not CampaignState.viewed_night_talks.has(ntid):
				CampaignState.viewed_night_talks.append(ntid)
		"stamp_seal":
			CampaignState.stamp_ink_seal(str(act.get("seal_id", "")), str(act.get("axis", "")))
		"spawn_temple_pack":
			_remove_interactable_by_id("temple_event_trigger")
			var ppos: Vector2 = _combat_ctrl.get_controlled_actor_pos()
			var w1: BattleActor = _combat_ctrl.spawn_enemy_unit("rot_wolf", ppos + Vector2(165.0, -35.0), "enc_temple_wolves")
			var w2: BattleActor = _combat_ctrl.spawn_enemy_unit("rot_wolf", ppos + Vector2(185.0, 45.0), "enc_temple_wolves")
			var sh: BattleActor = _combat_ctrl.spawn_enemy_unit("miasma_shaman", ppos + Vector2(245.0, 5.0), "enc_temple_wolves")
			if w1 != null or w2 != null or sh != null:
				_combat_ctrl.engage_enemy_group("enc_temple_wolves", "pei_zhao", false)
		"spawn_rogue_ambush":
			var rpos: Vector2 = _combat_ctrl.get_controlled_actor_pos()
			_combat_ctrl.spawn_enemy_unit("rogue_cultivator", rpos + Vector2(150.0, -30.0), "enc_rogue_ambush")
			_combat_ctrl.spawn_enemy_unit("rogue_cultivator", rpos + Vector2(160.0, 50.0), "enc_rogue_ambush")
			_combat_ctrl.engage_enemy_group("enc_rogue_ambush", "gu_changqing", false)
		"spawn_town_alley_culprit":
			_remove_interactable_by_id("town_alley_culprit")
			var apos: Vector2 = _combat_ctrl.get_controlled_actor_pos()
			var rc_alley: BattleActor = _combat_ctrl.spawn_enemy_unit("rogue_cultivator", _combat_ctrl._clamp_to_walkable(apos + Vector2(138.0, -24.0)), "enc_town_alley_culprit")
			var rw_alley: BattleActor = _combat_ctrl.spawn_enemy_unit("rot_wolf", _combat_ctrl._clamp_to_walkable(apos + Vector2(148.0, 46.0)), "enc_town_alley_culprit")
			if rc_alley != null and _combat_ctrl.unit_states.has(rc_alley.actor_id):
				var rcu: Dictionary = _combat_ctrl.unit_states[rc_alley.actor_id] as Dictionary
				var scaled_hp: int = maxi(85, int(round(float(rc_alley.max_hp) * 0.72)))
				rc_alley.max_hp = scaled_hp
				rc_alley.hp = scaled_hp
				rcu["max_hp"] = scaled_hp
				rcu["hp"] = scaled_hp
			if rw_alley != null and _combat_ctrl.unit_states.has(rw_alley.actor_id):
				var rwu: Dictionary = _combat_ctrl.unit_states[rw_alley.actor_id] as Dictionary
				var scaled_whp: int = maxi(65, int(round(float(rw_alley.max_hp) * 0.72)))
				rw_alley.max_hp = scaled_whp
				rw_alley.hp = scaled_whp
				rwu["max_hp"] = scaled_whp
				rwu["hp"] = scaled_whp
			_combat_ctrl.engage_enemy_group("enc_town_alley_culprit", _combat_ctrl.get_controlled_char_id(), false)
		"engage_boss_wolf_king":
			_remove_interactable_by_id("wolf_altar_trigger")
			_combat_ctrl.engage_enemy_group("enc_boss_wolf_king", _combat_ctrl.get_controlled_char_id(), false)
		"show_chapter_complete_scroll":
			SaveManager.save_rolling_auto()
			_modals.open_chapter_complete_modal()


func _on_dialogue_finished(dialogue_id: String) -> void:
	if dialogue_id.begins_with("dlg_night_talk_"):
		_audio.stop_special_bgm_return_to_field()
	elif dialogue_id == "dlg_ch01_peddler_resonance":
		_modals.open_shop_modal("shop_tingyu_peddler")
	elif dialogue_id == "dlg_ch01_confront_zhou":
		_remove_npc_by_id("npc_zhou")
	elif dialogue_id == "dlg_ch01_ancient_remains":
		for inter_r: Dictionary in _interactables:
			if str(inter_r.get("id", "")) == "ancient_remains":
				inter_r["radius"] = 0.0
				break


func _on_encounter_cleared(group_id: String, _was_boss: bool) -> void:
	var epoch: int = CampaignState.scene_epoch
	if group_id == "enc_temple_wolves":
		# 0.8s 战意收束静默收剑后再进立绘对话（14-narrative-design.md 第 8 节铁律！）
		get_tree().create_timer(0.80).timeout.connect(func() -> void:
			if CampaignState.scene_epoch != epoch:
				return
			_add_zone_portal(Rect2(2060.0, 565.0, 150.0, 130.0), "cangmu_cave", "from_pass", "破庙地脉石阶 ──▶ 苍木灵枢古窟")
			_narrative.start_dialogue("dlg_ch01_temple_aftermath")
		)
	elif group_id == "enc_town_alley_culprit":
		CampaignState.add_spirit_stones(45, false)
		CampaignState.add_item("item_chiyang_fungus", 1, false)
		CampaignState.add_item("item_ningqi_herb", 2, false)
		NotifyHub.push_explore_slip("巷战诛邪 · 截获黑袋", "缴获灵石 ×45、【赤阳火芝】×1、【凝气草】×2（可赴地摊鉴宝或入鼎炼丹）！", "loot")
	elif group_id == "enc_rogue_ambush":
		CampaignState.world_flags["rogue_ambush_cleared"] = true
		CampaignState.add_item("item_bloodied_pouch", 1, false)
		CampaignState.quest_states["q_side_yaolu_spy"] = "stage_confront_zhou"
		NotifyHub.push_explore_slip("反杀夺宝成功", "搜出【染血储物袋】，可按 B 在行囊中开启查验！", "loot")
	elif group_id == "enc_boss_wolf_king":
		CampaignState.world_flags["wolf_king_defeated"] = true
		CampaignState.quest_states["q_main_ch01"] = "stage_marrow_choice"
		get_tree().create_timer(0.85).timeout.connect(func() -> void:
			if CampaignState.scene_epoch != epoch:
				return
			_narrative.start_dialogue("dlg_ch01_marrow_choice")
		)


func _respawn_at_latest_stele() -> void:
	var sid: String = CampaignState.last_rested_stele_id
	CampaignState.rest_at_stele(sid)
	var target_z: String = "tingyu_town"
	if sid == "stele_temple_courtyard":
		target_z = "qinglan_pass"
	elif sid.begins_with("stele_cave") or sid.begins_with("stele_wolf"):
		target_z = "cangmu_cave"
	load_zone(target_z, sid, false)


## ==================== 场景拼装底层辅助 ====================
func _add_tiled_ground(tex_path: String, rect: Rect2) -> void:
	var bleed_rect: Rect2 = rect.grow(320.0)
	var poly: Polygon2D = Polygon2D.new()
	poly.polygon = PackedVector2Array([
		bleed_rect.position,
		Vector2(bleed_rect.end.x, bleed_rect.position.y),
		bleed_rect.end,
		Vector2(bleed_rect.position.x, bleed_rect.end.y),
	])
	if ResourceLoader.exists(tex_path):
		poly.texture = load(tex_path) as Texture2D
		poly.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	else:
		poly.color = Color("#343E3A")
	_ground_base_sub.add_child(poly)


func _add_road_polygon(pts: PackedVector2Array, tex_path: String) -> void:
	var poly_idx: int = _mm_roads.size()
	_mm_roads.append(pts)

	# 0. 路肩湿泥青苔柔化晕边（绘于 _road_feather_sub 底层，使青石路缘自然嵌入泥土草坡零刀切感！）
	var feather: Node2D = Node2D.new()
	feather.draw.connect(func() -> void:
		var n_pts: int = pts.size()
		for fi: int in range(n_pts):
			var fa: Vector2 = pts[fi]
			var fb: Vector2 = pts[(fi + 1) % n_pts]
			var flen: float = fa.distance_to(fb)
			if flen < 24.0 or (fa.x <= 65.0 and fb.x <= 65.0) or (fa.x >= 2345.0 and fb.x >= 2345.0):
				continue
			var fdir: Vector2 = (fb - fa) / flen
			var fnorm: Vector2 = Vector2(-fdir.y, fdir.x)
			if Geometry2D.is_point_in_polygon((fa + fb) * 0.5 + fnorm * 6.0, pts):
				fnorm = -fnorm
			var fsteps: int = maxi(1, int(floor(flen / 68.0)))
			for fs: int in range(fsteps):
				var ft0: float = float(fs) / float(fsteps)
				var ft1: float = float(fs + 1) / float(fsteps)
				var sa: Vector2 = fa.lerp(fb, ft0)
				var sb: Vector2 = fa.lerp(fb, ft1)
				var smid: Vector2 = (sa + sb) * 0.5
				var inside_adj: bool = false
				for o_i: int in range(_mm_roads.size()):
					if o_i != poly_idx and Geometry2D.is_point_in_polygon(smid + fnorm * 10.0, _mm_roads[o_i]):
						inside_adj = true
						break
				if not inside_adj:
					feather.draw_colored_polygon(
						PackedVector2Array([sa - fnorm * 2.5, sb - fnorm * 2.5, sb + fnorm * 28.0, sa + fnorm * 28.0]),
						Color(0.11, 0.17, 0.14, 0.24)
					)
					feather.draw_colored_polygon(
						PackedVector2Array([sa - fnorm * 1.5, sb - fnorm * 1.5, sb + fnorm * 11.0, sa + fnorm * 11.0]),
						Color(0.06, 0.09, 0.08, 0.36)
					)
	)
	_road_feather_sub.add_child(feather)

	# 1. 不透明青石板主体（雨中听雨镇与山道挂载受光 wet_bluestone.gdshader 呈现水膜天光与暖/冷灯火倒影！）
	var poly: Polygon2D = Polygon2D.new()
	poly.polygon = pts
	if ResourceLoader.exists(tex_path):
		poly.texture = load(tex_path) as Texture2D
		poly.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		poly.color = Color(0.86, 0.90, 0.87, 1.0)
	else:
		poly.color = Color("#56615E")
	if CampaignState.current_zone_id != "cangmu_cave" and _wet_bluestone_shader != null:
		var rmat: ShaderMaterial = ShaderMaterial.new()
		rmat.shader = _wet_bluestone_shader
		rmat.set_shader_parameter("wetness", 0.78)
		rmat.set_shader_parameter("ripple_speed", 0.0 if SaveManager.reduced_motion else 1.0)
		rmat.set_shader_parameter("ripple_strength", 0.38)
		poly.material = rmat
		_wet_road_materials.append(rmat)
	_road_stone_sub.add_child(poly)

	# 2. 沿通路切线排布宋明工笔风化倒角青石压边条石与苍苔草簇（彻底根除现代水泥马路牙子感！）
	var is_cave_road: bool = (CampaignState.current_zone_id == "cangmu_cave")
	var curb: Node2D = Node2D.new()
	curb.draw.connect(func() -> void:
		var count_pts: int = pts.size()
		for i: int in range(count_pts):
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[(i + 1) % count_pts]
			var seg_len: float = a.distance_to(b)
			if seg_len < 24.0:
				continue
			if (a.x <= 65.0 and b.x <= 65.0) or (a.x >= 2345.0 and b.x >= 2345.0):
				continue
			var dir_v: Vector2 = (b - a) / seg_len
			var norm_v: Vector2 = Vector2(-dir_v.y, dir_v.x)
			if Geometry2D.is_point_in_polygon((a + b) * 0.5 + norm_v * 6.0, pts):
				norm_v = -norm_v
			var step_span: float = 42.0 if is_cave_road else 46.0
			var steps: int = maxi(2, int(floor(seg_len / step_span)))
			var half_len: float = (seg_len / float(steps)) * (0.42 if is_cave_road else 0.44)
			var half_thk: float = 6.2 if is_cave_road else 4.2
			for s_i: int in range(steps):
				var t: float = (float(s_i) + 0.5) / float(steps)
				var base_p: Vector2 = a.lerp(b, t)
				var inside_other: bool = false
				for o_idx: int in range(_mm_roads.size()):
					if o_idx == poly_idx:
						continue
					var o_poly: PackedVector2Array = _mm_roads[o_idx]
					if (
						Geometry2D.is_point_in_polygon(base_p, o_poly)
						or Geometry2D.is_point_in_polygon(base_p + norm_v * 9.0, o_poly)
						or Geometry2D.is_point_in_polygon(base_p - norm_v * 9.0, o_poly)
					):
						inside_other = true
						break
				if inside_other:
					continue
				var h_seed: float = sin(float(i * 31 + s_i * 17) * 1.73)
				var h_seed2: float = cos(float(i * 19 + s_i * 29) * 2.11)
				if is_cave_road:
					var c_center: Vector2 = base_p + norm_v * (h_seed * 2.6)
					var hl_a: float = half_len * (0.82 + 0.28 * absf(h_seed))
					var ht_a: float = half_thk * (0.76 + 0.36 * absf(h_seed2))
					var cobble: PackedVector2Array = PackedVector2Array([
						c_center - dir_v * hl_a - norm_v * (ht_a * 0.65),
						c_center - dir_v * (hl_a * 0.25) - norm_v * ht_a,
						c_center + dir_v * hl_a - norm_v * (ht_a * 0.55),
						c_center + dir_v * (hl_a * 0.85) + norm_v * (ht_a * 0.80),
						c_center + dir_v * (hl_a * 0.10) + norm_v * (ht_a * 1.08),
						c_center - dir_v * (hl_a * 0.88) + norm_v * (ht_a * 0.72),
					])
					curb.draw_colored_polygon(
						cobble,
						Color(0.24 + 0.03 * h_seed, 0.29 + 0.03 * h_seed, 0.27 + 0.02 * h_seed2, 0.90)
					)
					curb.draw_polyline(
						PackedVector2Array([cobble[0], cobble[1], cobble[2], cobble[3], cobble[4], cobble[5], cobble[0]]),
						Color(0.10, 0.13, 0.12, 0.82),
						1.5
					)
				else:
					var s_center: Vector2 = base_p + norm_v * (h_seed * 1.4)
					var hl_t: float = half_len * (0.84 + 0.22 * absf(h_seed))
					var ht_t: float = half_thk * (0.82 + 0.32 * absf(h_seed2))
					var slab: PackedVector2Array = PackedVector2Array([
						s_center - dir_v * (hl_t * 0.86) - norm_v * ht_t,
						s_center + dir_v * (hl_t * 0.88) - norm_v * (ht_t * 0.92),
						s_center + dir_v * hl_t,
						s_center + dir_v * (hl_t * 0.82) + norm_v * (ht_t * 1.05),
						s_center - dir_v * (hl_t * 0.84) + norm_v * (ht_t * 0.96),
						s_center - dir_v * hl_t,
					])
					var sh_off: Vector2 = norm_v * 2.0 + Vector2(0.8, 1.4)
					curb.draw_colored_polygon(
						PackedVector2Array([slab[0] + sh_off, slab[1] + sh_off, slab[3] + sh_off, slab[4] + sh_off]),
						Color(0.10, 0.14, 0.12, 0.22)
					)
					var stone_tone: float = 0.028 * h_seed
					curb.draw_colored_polygon(
						slab,
						Color(0.30 + stone_tone, 0.37 + stone_tone, 0.35 + stone_tone, 0.78)
					)
					curb.draw_polyline(
						PackedVector2Array([slab[0], slab[1], slab[2], slab[3], slab[4], slab[5], slab[0]]),
						Color(0.15, 0.20, 0.18, 0.50),
						1.1,
						true
					)
					if (s_i + i) % 2 == 0:
						var moss_c: Vector2 = s_center + dir_v * (hl_t * 0.78 * signf(h_seed2 + 0.01)) + norm_v * (ht_t * 0.92)
						curb.draw_circle(moss_c, 3.4 + 1.2 * absf(h_seed), Color(0.19, 0.28, 0.21, 0.56))
	)
	_road_curb_sub.add_child(curb)


func _add_ground_contact_ao(center_pos: Vector2, width_px: float, height_px: float, alpha_val: float) -> void:
	if _light_radial_tex == null or width_px <= 8.0 or height_px <= 6.0:
		return
	var ao_sp: Sprite2D = Sprite2D.new()
	ao_sp.texture = _light_radial_tex
	ao_sp.centered = true
	ao_sp.position = center_pos
	var bsz: Vector2 = _light_radial_tex.get_size()
	ao_sp.scale = Vector2(width_px / maxf(1.0, bsz.x), height_px / maxf(1.0, bsz.y))
	ao_sp.modulate = Color(0.02, 0.04, 0.04, alpha_val)
	_ground_decor_layer.add_child(ao_sp)


func _add_ysort_structure(tex_path: String, base_pos: Vector2, collision_r: float, can_occlude: bool) -> Sprite2D:
	var sp: Sprite2D = Sprite2D.new()
	sp.position = base_pos
	sp.centered = false
	if ResourceLoader.exists(tex_path):
		var tex: Texture2D = load(tex_path) as Texture2D
		sp.texture = tex
		var tw: float = float(tex.get_width())
		var th: float = float(tex.get_height())
		sp.offset = Vector2(-tw * 0.5, -th)
		if not tex_path.contains("moored_boat"):
			var ao_w: float = tw * (0.82 if can_occlude else 0.72)
			var ao_h: float = clampf(th * 0.22, 24.0, 74.0)
			var ao_a: float = 0.36 if can_occlude else 0.28
			_add_ground_contact_ao(base_pos + Vector2(0.0, -6.0), ao_w, ao_h, ao_a)
		if can_occlude:
			var occ_rect: Rect2 = Rect2(base_pos.x - tw * 0.44, base_pos.y - th * 0.94, tw * 0.88, th * 0.80)
			if tex_path.contains("alchemy_pavilion") or tex_path.contains("lantern_arch"):
				occ_rect = Rect2(base_pos.x - tw * 0.46, base_pos.y - th * 0.96, tw * 0.92, th * 0.42)
			elif tex_path.contains("bamboo_cluster"):
				occ_rect = Rect2(base_pos.x - tw * 0.36, base_pos.y - th * 0.82, tw * 0.72, th * 0.68)
			elif tex_path.contains("folk_house") or tex_path.contains("folk_roof_eave") or tex_path.contains("yaolu_hall") or tex_path.contains("tea_pavilion") or tex_path.contains("ruined_temple"):
				occ_rect = Rect2(base_pos.x - tw * 0.44, base_pos.y - th * 0.94, tw * 0.88, th * 0.66)
			_occluder_sprites.append({
				"sprite": sp,
				"rect": occ_rect,
			})
		var is_arch_bldg: bool = (
			tex_path.contains("folk_house")
			or tex_path.contains("folk_roof_eave")
			or tex_path.contains("tea_pavilion")
			or tex_path.contains("yaolu_hall")
			or tex_path.contains("alchemy_pavilion")
			or tex_path.contains("ruined_temple")
		)
		if is_arch_bldg or collision_r >= 85.0:
			_mm_buildings.append(Rect2(base_pos.x - tw * 0.36, base_pos.y - th * 0.55, tw * 0.72, th * 0.48))
	if _stage_3d != null:
		sp.self_modulate = Color(1.0, 1.0, 1.0, 0.0)
	_ysort_root.add_child(sp)
	if collision_r > 0.0:
		_combat_ctrl.obstacle_circles.append({"pos": base_pos + Vector2(0.0, -24.0), "radius": collision_r})
	if tex_path.contains("bamboo_cluster") or tex_path.contains("cave_glow_moss"):
		_register_reactive_foliage(sp, base_pos, "glow_moss" if tex_path.contains("cave_glow_moss") else "bamboo")
	return sp


func _add_ysort_wall_module(tex_path: String, mid_ground_pos: Vector2, flip_x: bool, offset_y: float) -> Sprite2D:
	var sp: Sprite2D = Sprite2D.new()
	sp.position = mid_ground_pos
	sp.centered = false
	sp.flip_h = flip_x
	if ResourceLoader.exists(tex_path):
		var tex: Texture2D = load(tex_path) as Texture2D
		sp.texture = tex
		var tw: float = float(tex.get_width())
		var th: float = float(tex.get_height())
		var safe_off_y: float = clampf(offset_y, -th - 2.0, -th * 0.785)
		sp.offset = Vector2(-tw * 0.5, safe_off_y)
		_add_ground_contact_ao(mid_ground_pos + Vector2(0.0, 2.0), tw * 0.90, 44.0, 0.34)
		if tex_path.contains("gatehouse"):
			_occluder_sprites.append({
				"sprite": sp,
				"rect": Rect2(mid_ground_pos.x - tw * 0.36, mid_ground_pos.y + safe_off_y + 10.0, tw * 0.72, th * 0.46),
			})
			_mm_buildings.append(Rect2(mid_ground_pos.x - tw * 0.32, mid_ground_pos.y - th * 0.32, tw * 0.64, th * 0.30))
	if _stage_3d != null:
		sp.self_modulate = Color(1.0, 1.0, 1.0, 0.0)
	_ysort_root.add_child(sp)
	return sp


func _add_ground_decor_prop(tex_path: String, base_pos: Vector2, node_name: String) -> Sprite2D:
	var sp: Sprite2D = Sprite2D.new()
	sp.name = node_name
	sp.position = base_pos
	sp.centered = false
	if ResourceLoader.exists(tex_path):
		var tex: Texture2D = load(tex_path) as Texture2D
		sp.texture = tex
		sp.offset = Vector2(-float(tex.get_width()) * 0.5, -float(tex.get_height()))
	_ground_decor_layer.add_child(sp)
	if tex_path.contains("garden_patch"):
		_register_reactive_foliage(sp, base_pos + Vector2(0.0, -48.0), "shrub")
	return sp


func _add_puddle_decal(center_pos: Vector2) -> void:
	_puddle_zones.append(center_pos)
	var idx: int = _puddle_zones.size()
	var sp: Sprite2D = Sprite2D.new()
	sp.name = "RainPuddleDecal_%d" % idx
	sp.position = center_pos
	sp.centered = true
	if ResourceLoader.exists("res://assets/world/prop_wet_puddle_decal.png"):
		sp.texture = load("res://assets/world/prop_wet_puddle_decal.png") as Texture2D
	sp.flip_h = (idx % 2 == 0)
	sp.scale = Vector2(0.84 + 0.08 * float(idx % 3), 0.78 + 0.07 * float((idx + 1) % 3))
	var alpha_p: float = 0.26 if CampaignState.current_zone_id == "cangmu_cave" else 0.34
	sp.modulate = Color(0.72, 0.84, 0.88, alpha_p)
	_ground_decor_layer.add_child(sp)


func _register_reactive_foliage(sp: Sprite2D, anchor_pos: Vector2, fkind: String) -> void:
	if sp == null:
		return
	_reactive_foliage.append({
		"sprite": sp,
		"pos": anchor_pos,
		"kind": fkind,
		"skew_vel": 0.0,
		"skew_cur": 0.0,
		"puff_cd": 0.0,
		"last_actor_pos": Vector2(-9999.0, -9999.0),
	})


func _bind_actor_footstep(actor: BattleActor) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	var iid: int = actor.get_instance_id()
	if _bound_footstep_ids.has(iid):
		return
	_bound_footstep_ids[iid] = true
	if not actor.footstep_landed.is_connected(_on_actor_footstep_landed):
		actor.footstep_landed.connect(_on_actor_footstep_landed)


func _bind_all_actor_footsteps() -> void:
	for pa_v: Variant in _combat_ctrl.party_actors.values():
		var pa_b: BattleActor = pa_v as BattleActor
		_bind_actor_footstep(pa_b)
		if pa_b != null and is_instance_valid(pa_b):
			var surf_p: String = _detect_surface_at(pa_b.global_position)
			pa_b.wet_ground_reflection = (surf_p == "wet_stone" or surf_p == "puddle")
	if _combat_ctrl.pet_actor != null and is_instance_valid(_combat_ctrl.pet_actor):
		_bind_actor_footstep(_combat_ctrl.pet_actor)
		var surf_pet: String = _detect_surface_at(_combat_ctrl.pet_actor.global_position)
		_combat_ctrl.pet_actor.wet_ground_reflection = (surf_pet == "wet_stone" or surf_pet == "puddle")
	for ea: BattleActor in _combat_ctrl.enemy_actors:
		if ea != null and is_instance_valid(ea):
			_bind_actor_footstep(ea)
			var surf_e: String = _detect_surface_at(ea.global_position)
			ea.wet_ground_reflection = (surf_e == "wet_stone" or surf_e == "puddle")
	for npc_a: BattleActor in _npc_actors:
		if npc_a != null and is_instance_valid(npc_a):
			var surf_n: String = _detect_surface_at(npc_a.global_position)
			npc_a.wet_ground_reflection = (surf_n == "wet_stone" or surf_n == "puddle")


func _detect_surface_at(world_pt: Vector2) -> String:
	if CampaignState.current_zone_id == "cangmu_cave":
		for pz_c: Vector2 in _puddle_zones:
			if world_pt.distance_to(pz_c) <= 64.0:
				return "puddle"
		return "cave_slate"
	for pz: Vector2 in _puddle_zones:
		if world_pt.distance_to(pz) <= 68.0:
			return "puddle"
	for poly: PackedVector2Array in _mm_roads:
		if Geometry2D.is_point_in_polygon(world_pt, poly):
			return "wet_stone"
	return "moss_earth"


func _on_actor_footstep_landed(actor: BattleActor, foot_world_pos: Vector2, is_left_foot: bool) -> void:
	if SaveManager.reduced_motion or _combat_ctrl.tactical_paused:
		return
	if actor == null or not is_instance_valid(actor) or not actor.alive:
		return
	# 视口外远端单位不生成脚印水花以节省绘制预算
	var cam_c: Vector2 = _camera.get_screen_center_position() if _camera != null else foot_world_pos
	if foot_world_pos.distance_to(cam_c) > 1080.0:
		return

	var surf: String = _detect_surface_at(foot_world_pos)
	if _env_step_rings.size() >= 28:
		_env_step_rings.pop_front()
	var max_r: float = 21.0
	var dur: float = 0.46
	if surf == "puddle":
		max_r = 35.0
		dur = 0.62
	elif surf == "moss_earth":
		max_r = 16.0
		dur = 0.38
	elif surf == "cave_slate":
		max_r = 18.0
		dur = 0.42
	_env_step_rings.append({
		"kind": surf,
		"pos": foot_world_pos,
		"elapsed": 0.0,
		"duration": dur,
		"max_r": max_r,
		"seed": float(_env_step_rings.size()) * 1.73 + (0.0 if is_left_foot else 2.1),
	})
	if _env_ground_fx_overlay != null:
		_env_ground_fx_overlay.queue_redraw()

	if _audio != null and (actor.is_controlled or (actor.faction == "party" and actor.position.distance_to(_combat_ctrl.get_controlled_actor_pos()) <= 240.0)):
		var sfx_surf: String = "wet_stone" if surf == "puddle" else surf
		_audio.play_footstep_sfx(sfx_surf, is_left_foot, actor.is_controlled)


func _step_r9_world_interactions(delta: float) -> void:
	_bind_all_actor_footsteps()
	var paused_or_reduced: bool = _combat_ctrl.tactical_paused or SaveManager.reduced_motion
	var eff_dt: float = 0.0 if paused_or_reduced else delta

	if eff_dt > 0.0:
		_env_anim_clock += eff_dt
		# 1. 推进落步水纹/尘烟与屋檐雨滴水花生命周期
		for ri: int in range(_env_step_rings.size() - 1, -1, -1):
			var sr: Dictionary = _env_step_rings[ri]
			var nel: float = float(sr.get("elapsed", 0.0)) + eff_dt
			if nel >= float(sr.get("duration", 0.45)):
				_env_step_rings.remove_at(ri)
			else:
				sr["elapsed"] = nel

		# 2. 室外雨天屋檐滴水与积水浅洼自然雨点涟漪
		if CampaignState.current_zone_id != "cangmu_cave":
			_eave_drip_timer -= eff_dt
			if _eave_drip_timer <= 0.0:
				_eave_drip_timer = 0.13
				var cam_c: Vector2 = _camera.get_screen_center_position()
				var candidates: Array[Vector2] = []
				for ep: Vector2 in _eave_drip_points:
					if ep.distance_to(cam_c) <= 980.0:
						candidates.append(ep + Vector2(randf_range(-28.0, 28.0), randf_range(-4.0, 8.0)))
				for pz: Vector2 in _puddle_zones:
					if pz.distance_to(cam_c) <= 980.0:
						candidates.append(pz + Vector2(randf_range(-46.0, 46.0), randf_range(-18.0, 18.0)))
				if not candidates.is_empty() and _env_step_rings.size() < 28:
					var pick_pt: Vector2 = candidates[randi() % candidates.size()]
					_env_step_rings.append({
						"kind": "rain_drip",
						"pos": pick_pt,
						"elapsed": 0.0,
						"duration": 0.54,
						"max_r": randf_range(13.0, 22.0),
						"seed": randf() * TAU,
					})

		# 3. 角色/同伴/妖物擦过翠竹丛、草木花圃与洞窟荧光苔簇时的物理枝叶轻摆与落叶/萤火惊起！
		var movers: Array[BattleActor] = []
		for pa_v: Variant in _combat_ctrl.party_actors.values():
			var pa_m: BattleActor = pa_v as BattleActor
			if pa_m != null and is_instance_valid(pa_m) and pa_m.alive and pa_m._anim_state == "run":
				movers.append(pa_m)
		if _combat_ctrl.pet_actor != null and is_instance_valid(_combat_ctrl.pet_actor) and _combat_ctrl.pet_actor.alive and _combat_ctrl.pet_actor._anim_state == "run":
			movers.append(_combat_ctrl.pet_actor)
		for ea_m: BattleActor in _combat_ctrl.enemy_actors:
			if ea_m != null and is_instance_valid(ea_m) and ea_m.alive and ea_m._anim_state == "run":
				movers.append(ea_m)

		for fol: Dictionary in _reactive_foliage:
			var fsp: Sprite2D = fol.get("sprite", null) as Sprite2D
			if fsp == null or not is_instance_valid(fsp):
				continue
			var fpos: Vector2 = fol["pos"] as Vector2
			var p_cd: float = maxf(0.0, float(fol.get("puff_cd", 0.0)) - eff_dt)
			var skew_cur: float = float(fol.get("skew_cur", 0.0))
			var skew_vel: float = float(fol.get("skew_vel", 0.0))
			var fkind: String = str(fol.get("kind", "bamboo"))
			var trig_r: float = 118.0 if fkind == "bamboo" else 92.0
			for mv: BattleActor in movers:
				var d_f: float = mv.position.distance_to(fpos)
				if d_f <= trig_r:
					var push_sign: float = 1.0 if mv.facing_dir.x >= 0.0 else -1.0
					skew_vel += push_sign * (1.0 - d_f / trig_r) * 1.15 * eff_dt * 12.0
					if p_cd <= 0.0 and _sky_vfx != null:
						p_cd = 1.35
						if fkind == "glow_moss":
							_sky_vfx.spawn_particle_burst(fpos + Vector2(0.0, -28.0), "heal_motes", 6)
						else:
							_sky_vfx.spawn_particle_burst(fpos + Vector2(0.0, -44.0), "hit_wood", 5)
					break
			# 阻尼弹簧复位，清雅自然不抽搐
			skew_vel += (-28.0 * skew_cur - 5.6 * skew_vel) * eff_dt
			skew_cur = clampf(skew_cur + skew_vel * eff_dt, -0.075, 0.075)
			if absf(skew_cur) < 0.0008 and absf(skew_vel) < 0.002:
				skew_cur = 0.0
				skew_vel = 0.0
			fsp.skew = skew_cur
			fol["skew_cur"] = skew_cur
			fol["skew_vel"] = skew_vel
			fol["puff_cd"] = p_cd

	if _env_ground_fx_overlay != null:
		_env_ground_fx_overlay.queue_redraw()


func _draw_env_ground_fx() -> void:
	if _env_ground_fx_overlay == null:
		return

	# 1. 绘制脱战走近交互器物与城镇 NPC 时的原位脚下青玉/古铜灵韵唤醒阵环（零污染 hover_outline.gdshader！）
	if InputRouter.current_mode == InputRouter.MODE_WORLD_COMBAT and not _combat_ctrl.in_combat:
		var ctrl_pos: Vector2 = _combat_ctrl.get_controlled_actor_pos()
		var pb_fx_on: bool = (_stage_3d != null and _stage_3d.has_method("is_painted_backdrop_active") and bool(_stage_3d.call("is_painted_backdrop_active")))
		for inter: Dictionary in _interactables:
			var rad: float = float(inter.get("radius", 0.0))
			if rad <= 0.0 or str(inter.get("title", "")) == "":
				continue
			if pb_fx_on and str(inter.get("id", "")) != "injured_beast":
				continue
			var ipos: Vector2 = inter.get("pos", Vector2.ZERO) as Vector2
			var di: float = _interact_distance_to(ctrl_pos, ipos)
			var sense_r: float = rad + 125.0
			if di <= sense_r:
				var wake: float = clampf((sense_r - di) / 125.0, 0.0, 1.0)
				var in_range: bool = (di <= rad)
				var pulse_i: float = 0.88 + 0.12 * sin(_env_anim_clock * 4.2 + ipos.x * 0.03)
				var r_col: Color = Color(0.94, 0.80, 0.48, (0.58 if in_range else 0.28) * wake * pulse_i)
				var ikind: String = str(inter.get("kind", ""))
				if ikind == "stele" or ikind.begins_with("herb") or ikind == "water_barrier":
					r_col = Color(0.52, 0.92, 0.80, (0.60 if in_range else 0.30) * wake * pulse_i)
				if _interact_bagua_tex != null:
					var bsz: Vector2 = _interact_bagua_tex.get_size()
					var b_sc: float = (92.0 if in_range else 76.0) / maxf(1.0, bsz.x)
					_env_ground_fx_overlay.draw_set_transform(ipos + Vector2(0.0, 2.0), _env_anim_clock * (0.55 if in_range else 0.22), Vector2(b_sc, b_sc * 0.44))
					_env_ground_fx_overlay.draw_texture_rect(_interact_bagua_tex, Rect2(-bsz * 0.5, bsz), false, r_col)
				if in_range:
					_env_ground_fx_overlay.draw_set_transform(ipos + Vector2(0.0, 2.0), 0.0, Vector2(1.0, 0.44))
					_env_ground_fx_overlay.draw_arc(Vector2.ZERO, 48.0 * pulse_i, 0.0, TAU, 32, Color(r_col.r, r_col.g, r_col.b, 0.65), 2.0)

		for npc_w: BattleActor in _npc_actors:
			if is_instance_valid(npc_w):
				var dn: float = ctrl_pos.distance_to(npc_w.position)
				if dn <= 235.0:
					var n_wake: float = clampf((235.0 - dn) / 90.0, 0.0, 1.0)
					var n_in: bool = (dn < 175.0)
					_env_ground_fx_overlay.draw_set_transform(npc_w.position, 0.0, Vector2(1.0, 0.44))
					_env_ground_fx_overlay.draw_arc(
						Vector2.ZERO,
						38.0 if n_in else 34.0,
						0.0,
						TAU,
						28,
						Color(0.88, 0.78, 0.52, (0.55 if n_in else 0.24) * n_wake),
						2.2 if n_in else 1.5
					)
		if not _pending_auto_interact.is_empty():
			var beacon_pos: Vector2 = Vector2(-9999.0, -9999.0)
			var p_kind: String = str(_pending_auto_interact.get("kind", ""))
			var p_id: String = str(_pending_auto_interact.get("id", ""))
			if p_kind == "npc":
				for npc_p: BattleActor in _npc_actors:
					if is_instance_valid(npc_p) and npc_p.actor_id == p_id:
						beacon_pos = npc_p.position
						break
			elif p_kind == "inter":
				for inter_p: Dictionary in _interactables:
					if str(inter_p.get("id", "")) == p_id:
						beacon_pos = inter_p.get("pos", Vector2.ZERO) as Vector2
						break
			if beacon_pos.x > -1000.0:
				var bp: float = 0.86 + 0.14 * sin(_env_anim_clock * 6.0)
				_env_ground_fx_overlay.draw_set_transform(beacon_pos + Vector2(0.0, 2.0), 0.0, Vector2(1.0, 0.44))
				_env_ground_fx_overlay.draw_arc(Vector2.ZERO, 44.0 * bp, 0.0, TAU, 36, Color(0.56, 0.94, 0.82, 0.85), 2.5)
				_env_ground_fx_overlay.draw_arc(Vector2.ZERO, 54.0 / maxf(0.5, bp), 0.0, TAU, 36, Color(0.96, 0.84, 0.48, 0.52), 1.4)
		_env_ground_fx_overlay.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 2. 绘制角色落步踩水波纹/飞溅水珠、泥草微尘、古窟石粉与屋檐雨滴同心圆
	for sr: Dictionary in _env_step_rings:
		var skind: String = str(sr.get("kind", "wet_stone"))
		var spos: Vector2 = sr.get("pos", Vector2.ZERO) as Vector2
		var st: float = clampf(float(sr.get("elapsed", 0.0)) / maxf(0.08, float(sr.get("duration", 0.45))), 0.0, 1.0)
		var ease_s: float = 1.0 - pow(1.0 - st, 2.0)
		var max_r: float = float(sr.get("max_r", 20.0))
		var r_cur: float = lerpf(4.0, max_r, ease_s)
		var fade_s: float = pow(1.0 - st, 0.92)
		var s_seed: float = float(sr.get("seed", 0.0))

		if skind == "puddle" or skind == "wet_stone" or skind == "rain_drip":
			var base_a: float = (0.72 if skind == "puddle" else (0.52 if skind == "wet_stone" else 0.38)) * fade_s
			_env_ground_fx_overlay.draw_set_transform(spos, 0.0, Vector2(1.0, 0.46))
			_env_ground_fx_overlay.draw_arc(Vector2.ZERO, r_cur, 0.0, TAU, 24, Color(0.80, 0.92, 0.92, base_a), 2.0 if skind == "puddle" else 1.5)
			if skind == "puddle" and st > 0.10:
				_env_ground_fx_overlay.draw_arc(Vector2.ZERO, r_cur * 0.62, 0.0, TAU, 20, Color(0.62, 0.86, 0.84, base_a * 0.78), 1.4)
			if (skind == "puddle" or skind == "wet_stone") and st < 0.58:
				_env_ground_fx_overlay.draw_set_transform(spos, 0.0, Vector2.ONE)
				var bt: float = st / 0.58
				var n_drops: int = 4 if skind == "puddle" else 2
				for di_b: int in range(n_drops):
					var ang_b: float = s_seed + float(di_b) * (TAU / float(n_drops))
					var dx_b: float = cos(ang_b) * lerpf(3.0, 15.0 if skind == "puddle" else 9.0, bt)
					var dy_b: float = sin(ang_b) * 4.0 - sin(bt * PI) * (11.0 if skind == "puddle" else 6.5)
					_env_ground_fx_overlay.draw_circle(Vector2(dx_b, dy_b), 2.1 if skind == "puddle" else 1.6, Color(0.86, 0.95, 0.95, base_a * 1.1))
		elif skind == "moss_earth":
			_env_ground_fx_overlay.draw_set_transform(spos, 0.0, Vector2.ONE)
			for pi_m: int in range(3):
				var ang_m: float = s_seed + float(pi_m) * 2.1
				var mp: Vector2 = Vector2(cos(ang_m) * r_cur * 0.75, sin(ang_m) * r_cur * 0.32 - st * 8.0)
				_env_ground_fx_overlay.draw_circle(mp, lerpf(4.2, 1.8, st), Color(0.54, 0.58, 0.44, 0.36 * fade_s))
		elif skind == "cave_slate":
			_env_ground_fx_overlay.draw_set_transform(spos, 0.0, Vector2(1.0, 0.46))
			_env_ground_fx_overlay.draw_arc(Vector2.ZERO, r_cur, 0.0, TAU, 20, Color(0.56, 0.78, 0.74, 0.34 * fade_s), 1.4)
			_env_ground_fx_overlay.draw_set_transform(spos, 0.0, Vector2.ONE)
			var sp_y: float = -st * 14.0
			_env_ground_fx_overlay.draw_circle(Vector2(cos(s_seed) * 6.0, sp_y), 2.0, Color(0.58, 0.94, 0.86, 0.52 * fade_s))
	_env_ground_fx_overlay.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _add_stage_c_point_light(
	pos: Vector2,
	col: Color,
	energy_val: float,
	tex_scale: float,
	flicker_phase: float = -1.0
) -> PointLight2D:
	if _light_radial_tex == null:
		return null
	var pl: PointLight2D = PointLight2D.new()
	pl.name = "StageCPointLight_%d" % _zone_point_lights.size()
	pl.position = pos
	pl.texture = _light_radial_tex
	pl.texture_scale = tex_scale
	pl.color = col
	pl.energy = energy_val
	pl.blend_mode = Light2D.BLEND_MODE_ADD
	pl.range_z_min = -100
	pl.range_z_max = 100
	pl.enabled = true
	_ground_decor_layer.add_child(pl)
	_zone_point_lights.append({
		"light": pl,
		"base_energy": energy_val,
		"flicker_phase": flicker_phase,
	})
	return pl


func _rebuild_foreground_bamboo_leaves(enable_outdoor: bool) -> void:
	_fg_bamboo_leaves.clear()
	if _rain_overlay == null:
		return
	var stale: Array[Node] = []
	for ch: Node in _rain_overlay.get_children():
		stale.append(ch)
	for st: Node in stale:
		_rain_overlay.remove_child(st)
		st.queue_free()
	if not enable_outdoor:
		if CampaignState.current_zone_id == "cangmu_cave" and _fg_cave_stalactite_tex != null:
			# 地底古窟左上穹顶与右下岩角挂载宋明工笔钟乳盘根暗角（严避右上角小地图与左下角小队框，静态微视差不随风摇曳！）
			var cave_presets: Array[Dictionary] = [
				{"corner": Vector2(-1.0, -1.0), "inset": Vector2(102.0, 88.0), "scale": Vector2(0.86, 0.86), "rot": 0.0, "phase": 0.0, "flip_h": true, "flip_v": false},
				{"corner": Vector2(1.0, 1.0), "inset": Vector2(-102.0, -88.0), "scale": Vector2(0.84, 0.84), "rot": 0.0, "phase": 0.0, "flip_h": false, "flip_v": true},
			]
			for ci: int in range(cave_presets.size()):
				var ccfg: Dictionary = cave_presets[ci]
				var csp: Sprite2D = Sprite2D.new()
				csp.name = "FgCaveStalactite_%d" % ci
				csp.texture = _fg_cave_stalactite_tex
				csp.flip_h = bool(ccfg["flip_h"])
				csp.flip_v = bool(ccfg["flip_v"])
				csp.scale = ccfg["scale"] as Vector2
				csp.rotation = float(ccfg["rot"])
				csp.modulate = Color(0.54, 0.60, 0.58, 0.64)
				_rain_overlay.add_child(csp)
				_fg_bamboo_leaves.append({
					"node": csp,
					"corner": ccfg["corner"] as Vector2,
					"inset": ccfg["inset"] as Vector2,
					"base_rot": float(ccfg["rot"]),
					"phase": 0.0,
					"sway": false,
				})
		return
	if _fg_bamboo_tex == null:
		return

	# 严格锚定于视口外框边角（左上角、顶左檐、右下角、右中下缘），竹枝根部全部伸出画框之外，绝不漂移至画幅中央或遮挡 HUD/气泡！
	var presets: Array[Dictionary] = [
		{"corner": Vector2(-1.0, -1.0), "inset": Vector2(88.0, 56.0), "scale": Vector2(1.06, 1.06), "rot": 0.04, "phase": 0.0, "flip_h": false, "flip_v": false},
		{"corner": Vector2(-1.0, -1.0), "inset": Vector2(268.0, 34.0), "scale": Vector2(0.88, 0.88), "rot": -0.14, "phase": 1.6, "flip_h": false, "flip_v": false},
		{"corner": Vector2(1.0, 1.0), "inset": Vector2(-86.0, -54.0), "scale": Vector2(1.04, 1.04), "rot": 0.05, "phase": 3.1, "flip_h": true, "flip_v": true},
		{"corner": Vector2(1.0, 1.0), "inset": Vector2(-78.0, -212.0), "scale": Vector2(0.92, 0.92), "rot": -0.10, "phase": 4.7, "flip_h": true, "flip_v": false},
	]
	for i: int in range(presets.size()):
		var cfg: Dictionary = presets[i]
		var lsp: Sprite2D = Sprite2D.new()
		lsp.name = "FgBambooLeaf_%d" % i
		lsp.texture = _fg_bamboo_tex
		lsp.flip_h = bool(cfg["flip_h"])
		lsp.flip_v = bool(cfg["flip_v"])
		lsp.scale = cfg["scale"] as Vector2
		lsp.rotation = float(cfg["rot"])
		var fg_a: float = 0.34 if CampaignState.current_zone_id == "tingyu_town" else 0.45
		lsp.modulate = Color(0.18, 0.28, 0.23, fg_a)
		_rain_overlay.add_child(lsp)
		_fg_bamboo_leaves.append({
			"node": lsp,
			"corner": cfg["corner"] as Vector2,
			"inset": cfg["inset"] as Vector2,
			"base_rot": float(cfg["rot"]),
			"phase": float(cfg["phase"]),
			"sway": true,
		})


func _sync_foreground_bamboo_positions(_delta: float) -> void:
	if _fg_bamboo_leaves.is_empty() or _camera == null:
		return
	var cam_c: Vector2 = _camera.get_screen_center_position()
	var vp_world: Vector2 = get_viewport_rect().size / _camera.zoom
	if vp_world.x < 200.0 or vp_world.y < 200.0:
		vp_world = Vector2(1920.0, 1080.0)
	var half_vp: Vector2 = vp_world * 0.5
	# 微幅视差严格钳制在 ±12px 内，既响应镜头平移又确保竹枝根部永远紧贴视口边角！
	var micro_parallax: Vector2 = Vector2(
		clampf(-(_camera.position.x - 1200.0) * 0.025, -12.0, 12.0),
		clampf(-(_camera.position.y - 700.0) * 0.025, -10.0, 10.0)
	)
	var sway_on: bool = not SaveManager.reduced_motion
	for entry: Dictionary in _fg_bamboo_leaves:
		var lsp: Sprite2D = entry["node"] as Sprite2D
		if not is_instance_valid(lsp):
			continue
		var corner: Vector2 = entry["corner"] as Vector2
		var inset: Vector2 = entry["inset"] as Vector2
		var ph: float = float(entry["phase"])
		var base_rot: float = float(entry["base_rot"])
		var wind_vec: Vector2 = Vector2.ZERO
		var rot_add: float = 0.0
		if sway_on and bool(entry.get("sway", true)):
			wind_vec = Vector2(sin(_light_flicker_clock * 2.1 + ph) * 7.5, cos(_light_flicker_clock * 1.6 + ph) * 4.0)
			rot_add = sin(_light_flicker_clock * 2.4 + ph) * 0.055
		var edge_anchor: Vector2 = Vector2(corner.x * half_vp.x, corner.y * half_vp.y) + inset
		lsp.position = cam_c + edge_anchor + micro_parallax + wind_vec
		lsp.rotation = base_rot + rot_add


func _step_m4_lighting_and_foreground(delta: float) -> void:
	var target_ripple_spd: float = 0.0 if SaveManager.reduced_motion else 1.0
	for rmat: ShaderMaterial in _wet_road_materials:
		if rmat != null:
			rmat.set_shader_parameter("ripple_speed", target_ripple_spd)

	if not SaveManager.reduced_motion:
		_light_flicker_clock += delta
	for linfo: Dictionary in _zone_point_lights:
		var pl: PointLight2D = linfo["light"] as PointLight2D
		if pl == null or not is_instance_valid(pl):
			continue
		var base_e: float = float(linfo["base_energy"])
		var fphase: float = float(linfo["flicker_phase"])
		if fphase >= 0.0 and not SaveManager.reduced_motion:
			var wave: float = 0.055 * sin(_light_flicker_clock * 4.8 + fphase) + 0.03 * sin(_light_flicker_clock * 8.3 + fphase * 1.7)
			pl.energy = maxf(0.05, base_e * (1.0 + wave))
		else:
			pl.energy = base_e

	_sync_foreground_bamboo_positions(delta)


func _resolve_interactable_plaque_name(id_str: String, fallback_title: String) -> String:
	var key_map: Dictionary = {
		"peddler_stall": "PROP_PEDDLER_STALL_NAME",
		"yaolu_alchemy": "PROP_YAOLU_ALCHEMY_NAME",
		"yaolu_shop": "PROP_YAOLU_SHOP_NAME",
		"yaolu_discarded_pill": "PROP_DISCARDED_BASKET_NAME",
		"herb_town_1": "PROP_HERB_QINGMU_NAME",
		"herb_pass_1": "PROP_HERB_CHIYANG_NAME",
		"herb_cave_stealth": "PROP_HERB_CORRUPT_NAME",
		"stele_tingyu_gate": "PROP_STELE_TINGYU_NAME",
		"stele_temple_courtyard": "PROP_STELE_TEMPLE_NAME",
		"stele_cave_mid": "PROP_STELE_CAVE_MID_NAME",
		"stele_wolf_altar": "PROP_STELE_ALTAR_NAME",
		"injured_beast": "PROP_INJURED_BEAST_NAME",
		"cliff_chest_vista": "PROP_CLIFF_VISTA_NAME",
		"temple_event_trigger": "PROP_TEMPLE_ENTRY_NAME",
		"barrier_vine": "PROP_BARRIER_VINE_NAME",
		"chest_poxue_pendant": "PROP_ANCIENT_CHEST_NAME",
		"ancient_remains": "PROP_ANCIENT_REMAINS_NAME",
		"shortcut_gate": "PROP_SHORTCUT_GATE_NAME",
		"wolf_altar_trigger": "PROP_WOLF_ALTAR_NAME",
	}
	if id_str == "barrier_pool":
		var clean_p: bool = bool(CampaignState.world_flags.get("miasma_pool_cleansed", false))
		return tr("PROP_CLEAN_POOL_NAME" if clean_p else "PROP_MIASMA_POOL_NAME")
	if key_map.has(id_str):
		return tr(str(key_map[id_str]))
	var bracket_i: int = fallback_title.find(" [")
	if bracket_i > 0:
		return fallback_title.substr(0, bracket_i)
	return fallback_title


func _add_interactable(
	id_str: String,
	kind: String,
	pos: Vector2,
	radius: float,
	title: String,
	tex_path: String,
	obs_idx: int = -1,
	is_flat_ground: bool = false
) -> void:
	var sp: Sprite2D = null
	if tex_path != "" and ResourceLoader.exists(tex_path):
		sp = Sprite2D.new()
		sp.position = pos
		sp.centered = false
		var tex: Texture2D = load(tex_path) as Texture2D
		sp.texture = tex
		var itw: float = float(tex.get_width())
		var ith: float = float(tex.get_height())
		sp.offset = Vector2(-itw * 0.5, -ith)
		if _hover_outline_shader != null:
			var sm: ShaderMaterial = ShaderMaterial.new()
			sm.shader = _hover_outline_shader
			sm.set_shader_parameter("use_uv_border_clamp", true)
			sm.set_shader_parameter("outline_intensity", 0.0)
			sp.material = sm
		if _stage_3d != null:
			sp.self_modulate = Color(1.0, 1.0, 1.0, 0.0)
		if is_flat_ground:
			_ground_decor_layer.add_child(sp)
		else:
			if not tex_path.contains("miasma") and not tex_path.contains("water"):
				_add_ground_contact_ao(pos + Vector2(0.0, -4.0), itw * 0.70, clampf(ith * 0.24, 18.0, 44.0), 0.30)
			_ysort_root.add_child(sp)

	if kind == "stele":
		_mm_steles.append(pos)

	_interactables.append({
		"id": id_str,
		"kind": kind,
		"pos": pos,
		"radius": radius,
		"title": title,
		"clean_name": _resolve_interactable_plaque_name(id_str, title),
		"sprite": sp,
		"obstacle_idx": obs_idx,
	})


func _add_zone_portal(rect: Rect2, target_zone: String, target_spawn: String, label_txt: String) -> void:
	_zone_portals.append({
		"rect": rect,
		"target_zone": target_zone,
		"target_spawn": target_spawn,
		"label": label_txt,
	})
	_mm_portals.append(rect.get_center())
	# 走近出口 760px 内平滑浮现乌木错金八角路引牌，并实时钳制于当前镜头视口与 HUD 安全区内，彻底根除屏幕边缘半截裁切！
	var marker: Node2D = Node2D.new()
	marker.position = rect.get_center()
	marker.z_index = 6
	var mk_mat: CanvasItemMaterial = CanvasItemMaterial.new()
	mk_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	marker.material = mk_mat
	marker.draw.connect(func() -> void:
		var cpos: Vector2 = marker.position
		var dist: float = _combat_ctrl.get_controlled_actor_pos().distance_to(cpos)
		if dist > 240.0:
			return
		var fade_a: float = clampf((240.0 - dist) / 72.0, 0.0, 1.0)
		var font: Font = UIThemeBuilder.get_bold_font()
		var w: float = font.get_string_size(label_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 18).x + 38.0
		var vp_sz: Vector2 = get_viewport_rect().size / _camera.zoom
		var cam_c: Vector2 = _camera.get_screen_center_position()
		var cam_rect: Rect2 = Rect2(cam_c - vp_sz * 0.5, vp_sz)
		var world_x: float = clampf(cpos.x - w * 0.5, maxf(24.0, cam_rect.position.x + 24.0), minf(ZONE_BOUNDS.size.x - w - 24.0, cam_rect.end.x - w - 24.0))
		var world_y: float = clampf(cpos.y - 22.0, maxf(24.0, cam_rect.position.y + 24.0), minf(ZONE_BOUNDS.size.y - 60.0, cam_rect.end.y - 60.0))
		if world_x + w > cam_rect.end.x - 462.0 / _camera.zoom.x and world_y < cam_rect.position.y + 116.0 / _camera.zoom.y:
			world_y = cam_rect.position.y + 118.0 / _camera.zoom.y
		if world_x < cam_rect.position.x + 356.0 / _camera.zoom.x and world_y + 38.0 > cam_rect.end.y - 340.0 / _camera.zoom.y:
			world_y = cam_rect.end.y - 380.0 / _camera.zoom.y
		var box: Rect2 = Rect2(world_x - cpos.x, world_y - cpos.y, w, 38.0)
		var ch: float = 6.0
		var oct: PackedVector2Array = PackedVector2Array([
			Vector2(box.position.x + ch, box.position.y),
			Vector2(box.end.x - ch, box.position.y),
			Vector2(box.end.x, box.position.y + ch),
			Vector2(box.end.x, box.end.y - ch),
			Vector2(box.end.x - ch, box.end.y),
			Vector2(box.position.x + ch, box.end.y),
			Vector2(box.position.x, box.end.y - ch),
			Vector2(box.position.x, box.position.y + ch),
		])
		marker.draw_colored_polygon(oct, Color(0.09, 0.11, 0.10, 0.94 * fade_a))
		var oct_closed: PackedVector2Array = oct.duplicate()
		oct_closed.append(oct[0])
		marker.draw_polyline(oct_closed, Color(UIThemeBuilder.COL_BRONZE_GOLD.r, UIThemeBuilder.COL_BRONZE_GOLD.g, UIThemeBuilder.COL_BRONZE_GOLD.b, fade_a), 2.0)
		marker.draw_rect(box.grow(-4.0), Color(0.32, 0.64, 0.54, 0.44 * fade_a), false, 1.0)
		marker.draw_string(font, Vector2(box.position.x + 19.0, box.position.y + 26.0), label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.98, 0.90, 0.66, fade_a))
	)
	add_child(marker)
	_portal_markers.append(marker)


func _build_pass_mountain_ravines() -> void:
	# 在两座杉木栈桥正下方（且高于青石路面层、低于栈桥与山石层）装配宋明工笔手绘飞瀑深壑与水墨流岚，彻底消除路面斜切水花！
	var ravine_root: Node2D = Node2D.new()
	ravine_root.name = "PassMountainRavines"
	_ground_decor_layer.add_child(ravine_root)

	var bridge_gorges: Array[Dictionary] = [
		{"center": Vector2(984.0, 824.0), "rot": 0.12, "flip": false, "sc": 0.86},
		{"center": Vector2(1378.0, 708.0), "rot": 0.10, "flip": true, "sc": 0.80},
	]
	for bg: Dictionary in bridge_gorges:
		var c_pt: Vector2 = bg["center"] as Vector2
		var b_rot: float = float(bg["rot"])
		var b_flip: bool = bool(bg["flip"])
		var b_sc: float = float(bg["sc"])
		if _light_radial_tex != null:
			var chasm_ao: Sprite2D = Sprite2D.new()
			chasm_ao.texture = _light_radial_tex
			chasm_ao.centered = true
			chasm_ao.position = c_pt
			chasm_ao.rotation = b_rot
			chasm_ao.scale = Vector2(246.0 / 256.0, 392.0 / 256.0) * (b_sc / 0.86)
			chasm_ao.modulate = Color(0.05, 0.09, 0.08, 0.76)
			ravine_root.add_child(chasm_ao)
		if _ravine_gorge_tex != null:
			for sub_i: int in range(2):
				var gsp: Sprite2D = Sprite2D.new()
				gsp.texture = _ravine_gorge_tex
				gsp.centered = true
				gsp.flip_h = b_flip if sub_i == 0 else (not b_flip)
				gsp.position = c_pt + ((Vector2(-22.0, -82.0) if sub_i == 0 else Vector2(22.0, 78.0)) * (b_sc / 0.86))
				gsp.rotation = b_rot * 0.45
				gsp.scale = (Vector2(1.0, 1.04) if sub_i == 0 else Vector2(0.95, 1.0)) * b_sc
				ravine_root.add_child(gsp)
		if _ink_mist_tex != null:
			var msp: Sprite2D = Sprite2D.new()
			msp.texture = _ink_mist_tex
			msp.centered = true
			msp.position = c_pt + Vector2(0.0, 24.0)
			msp.scale = Vector2(0.74, 0.54)
			msp.modulate = Color(0.86, 0.94, 0.92, 0.28)
			ravine_root.add_child(msp)
			_cliff_mist_nodes.append({"sprite": msp, "base_pos": msp.position, "seed": c_pt.x * 0.01})
	# 在东西两道飞瀑出水口与东桥台护岸压边苔石，令山涧水口浑然融于苍苔泥坡！
	_add_ysort_structure("res://assets/world/prop_town_rockery.png", Vector2(1018.0, 996.0), 0.0, false)
	_add_ysort_structure("res://assets/world/prop_town_rockery.png", Vector2(1426.0, 846.0), 0.0, false)


func _build_pass_cliff_abyss() -> void:
	# 1. 近岸断崖自然弧形折线与深渊青黛墨谷基底（由南端斜切东北，拉开 430px 云海天堑）
	var rim_pts: PackedVector2Array = PackedVector2Array([
		Vector2(1175.0, 1400.0),
		Vector2(1230.0, 1170.0),
		Vector2(1290.0, 985.0),
		Vector2(1485.0, 965.0),
		Vector2(1615.0, 815.0),
		Vector2(2400.0, 785.0),
	])
	var abyss_pts: PackedVector2Array = PackedVector2Array()
	for pt: Vector2 in rim_pts:
		abyss_pts.append(pt)
	abyss_pts.append(Vector2(2400.0, 1400.0))

	var abyss_poly: Polygon2D = Polygon2D.new()
	abyss_poly.polygon = abyss_pts
	abyss_poly.color = Color(0.05, 0.08, 0.09, 0.98)
	_ground_decor_layer.add_child(abyss_poly)

	# 1.5 悬崖底衬青黛暗岩幕墙（填平相邻崖块下缘 V 形齿隙，绝不露出生硬水平草皮裁切线！）
	var rock_curtain: Polygon2D = Polygon2D.new()
	rock_curtain.polygon = PackedVector2Array([
		Vector2(1165.0, 1400.0),
		Vector2(1222.0, 1166.0),
		Vector2(1284.0, 980.0),
		Vector2(1482.0, 960.0),
		Vector2(1612.0, 810.0),
		Vector2(2400.0, 780.0),
		Vector2(2400.0, 928.0),
		Vector2(1655.0, 956.0),
		Vector2(1522.0, 1098.0),
		Vector2(1345.0, 1126.0),
		Vector2(1285.0, 1400.0),
	])
	rock_curtain.color = Color(0.11, 0.15, 0.14, 0.96)
	_ground_decor_layer.add_child(rock_curtain)

	# 2. 沿近岸断崖紧密交错叠拼宋明斧劈皴苔岩绝壁模块（草皮上唇上探 68px 完整遮盖多边形切边！）
	var cliff_root: Node2D = Node2D.new()
	cliff_root.name = "PassCliffLandscape"
	_ground_decor_layer.add_child(cliff_root)

	if _cliff_edge_tex != null:
		var cliff_placements: Array[Dictionary] = [
			{"pos": Vector2(1202.0, 1335.0), "rot": -0.44, "scale": Vector2(0.72, 0.92), "flip": false},
			{"pos": Vector2(1245.0, 1165.0), "rot": -0.40, "scale": Vector2(0.74, 0.92), "flip": true},
			{"pos": Vector2(1292.0, 1020.0), "rot": -0.26, "scale": Vector2(0.72, 0.94), "flip": false},
			{"pos": Vector2(1412.0, 976.0), "rot": -0.08, "scale": Vector2(0.74, 0.94), "flip": true},
			{"pos": Vector2(1548.0, 902.0), "rot": -0.34, "scale": Vector2(0.72, 0.92), "flip": false},
			{"pos": Vector2(1688.0, 818.0), "rot": -0.06, "scale": Vector2(0.78, 0.94), "flip": true},
			{"pos": Vector2(1885.0, 808.0), "rot": -0.03, "scale": Vector2(0.80, 0.96), "flip": false},
			{"pos": Vector2(2088.0, 798.0), "rot": -0.04, "scale": Vector2(0.80, 0.94), "flip": true},
			{"pos": Vector2(2292.0, 790.0), "rot": -0.03, "scale": Vector2(0.82, 0.95), "flip": false},
		]
		for cp: Dictionary in cliff_placements:
			var csp: Sprite2D = Sprite2D.new()
			csp.texture = _cliff_edge_tex
			csp.centered = false
			csp.offset = Vector2(-280.0, -68.0)
			csp.position = cp["pos"] as Vector2
			csp.rotation = float(cp["rot"])
			csp.scale = cp["scale"] as Vector2
			csp.flip_h = bool(cp["flip"])
			cliff_root.add_child(csp)

	# 渊底前半层轻岚云海（衬托于孤峰背后）
	if _ink_mist_tex != null:
		for mb_back: Dictionary in [
			{"pos": Vector2(1515.0, 1055.0), "sc": Vector2(1.06, 0.72), "a": 0.28, "seed": 0.4},
			{"pos": Vector2(1985.0, 975.0), "sc": Vector2(1.14, 0.76), "a": 0.24, "seed": 2.1},
		]:
			var bm_sp: Sprite2D = Sprite2D.new()
			bm_sp.texture = _ink_mist_tex
			bm_sp.centered = true
			bm_sp.position = mb_back["pos"] as Vector2
			bm_sp.scale = mb_back["sc"] as Vector2
			bm_sp.modulate = Color(0.82, 0.92, 0.90, float(mb_back["a"]))
			cliff_root.add_child(bm_sp)
			_cliff_mist_nodes.append({"sprite": bm_sp, "base_pos": bm_sp.position, "seed": float(mb_back["seed"])})

	# 对岸百丈青绿孤峰石柱（顶部苔台精准承托古修秘匣）
	if _distant_peak_tex != null:
		var peak_sp: Sprite2D = Sprite2D.new()
		peak_sp.texture = _distant_peak_tex
		peak_sp.centered = false
		peak_sp.offset = Vector2(-162.0, -88.0)
		peak_sp.position = Vector2(1785.0, 1085.0)
		peak_sp.scale = Vector2(1.08, 1.06)
		cliff_root.add_child(peak_sp)

	# 渊底前景流岚云气（轻拂孤峰山腰，营造百丈深渊纵深感）
	if _ink_mist_tex != null:
		for mb_front: Dictionary in [
			{"pos": Vector2(1445.0, 1165.0), "sc": Vector2(1.18, 0.78), "a": 0.30, "seed": 1.3},
			{"pos": Vector2(1775.0, 1295.0), "sc": Vector2(1.24, 0.82), "a": 0.34, "seed": 3.2},
			{"pos": Vector2(2115.0, 1185.0), "sc": Vector2(1.10, 0.74), "a": 0.25, "seed": 4.7},
		]:
			var fm_sp: Sprite2D = Sprite2D.new()
			fm_sp.texture = _ink_mist_tex
			fm_sp.centered = true
			fm_sp.position = mb_front["pos"] as Vector2
			fm_sp.scale = mb_front["sc"] as Vector2
			fm_sp.modulate = Color(0.84, 0.93, 0.91, float(mb_front["a"]))
			cliff_root.add_child(fm_sp)
			_cliff_mist_nodes.append({"sprite": fm_sp, "base_pos": fm_sp.position, "seed": float(mb_front["seed"])})

	# 3. 沿近岸整条弧形悬崖边沿铺设严密物理空气墙圆，100% 阻断徒步下渊！
	for seg_i2: int in range(rim_pts.size() - 1):
		_append_wall_segment_obstacles(rim_pts[seg_i2], rim_pts[seg_i2 + 1], 40.0, 44.0)

	# 近岸观景台两侧镇崖巨石 + 对岸孤峰苔台上的古修石匣（纯视觉隔渊相望！）
	_add_ysort_structure("res://assets/world/prop_cliff_rock.png", Vector2(1255.0, 985.0), 46.0, false)
	_add_ysort_structure("res://assets/world/prop_cliff_rock.png", Vector2(1540.0, 925.0), 46.0, false)
	if ResourceLoader.exists("res://assets/world/prop_treasure_chest.png"):
		var far_chest: Sprite2D = Sprite2D.new()
		far_chest.position = Vector2(1776.0, 1088.0)
		far_chest.centered = false
		var ctex: Texture2D = load("res://assets/world/prop_treasure_chest.png") as Texture2D
		far_chest.texture = ctex
		far_chest.scale = Vector2(0.84, 0.84)
		far_chest.offset = Vector2(-float(ctex.get_width()) * 0.5, -float(ctex.get_height()))
		if _stage_3d != null:
			far_chest.self_modulate = Color(1.0, 1.0, 1.0, 0.0)
		_add_ground_contact_ao(Vector2(1776.0, 1084.0), 82.0, 26.0, 0.34)
		_ysort_root.add_child(far_chest)


func _add_cavern_rock_mass(poly: PackedVector2Array) -> void:
	if poly.size() < 3:
		return

	# 1. 将洞内非极边折线细分为自然参差的斧劈皴碎岩轮廓（世界外边界点严格不动，消除 90° 死黑碰撞块！）
	var crag_poly: PackedVector2Array = PackedVector2Array()
	for idx_e: int in range(poly.size()):
		var pa: Vector2 = poly[idx_e]
		var pb: Vector2 = poly[(idx_e + 1) % poly.size()]
		crag_poly.append(pa)
		var is_border_edge: bool = (
			(pa.x <= 1.0 and pb.x <= 1.0)
			or (pa.x >= 2399.0 and pb.x >= 2399.0)
			or (pa.y <= 1.0 and pb.y <= 1.0)
			or (pa.y >= 1399.0 and pb.y >= 1399.0)
		)
		var seg_d: float = pa.distance_to(pb)
		if not is_border_edge and seg_d >= 72.0:
			var ed_v: Vector2 = (pb - pa) / seg_d
			var nrm_v: Vector2 = Vector2(-ed_v.y, ed_v.x)
			if Geometry2D.is_point_in_polygon((pa + pb) * 0.5 + nrm_v * 8.0, poly):
				nrm_v = -nrm_v
			var n_sub: int = maxi(2, int(floor(seg_d / 48.0)))
			for sub_i: int in range(1, n_sub):
				var u: float = float(sub_i) / float(n_sub)
				var base_pt: Vector2 = pa.lerp(pb, u)
				var h1: float = sin(base_pt.x * 0.043 + base_pt.y * 0.031 + float(idx_e * 7 + sub_i * 13))
				var h2: float = cos(base_pt.x * 0.027 - base_pt.y * 0.053 + float(sub_i * 19))
				crag_poly.append(base_pt + nrm_v * (h1 * 11.0 + 3.0) + ed_v * (h2 * 6.0))

	# 2. 玄岩顶盖层挂载暗调无缝石灰岩肌理（不再是死黑纯色 Polygon2D）
	var body: Polygon2D = Polygon2D.new()
	body.polygon = crag_poly
	if ResourceLoader.exists("res://assets/world/tex_cave_flagstone.png"):
		body.texture = load("res://assets/world/tex_cave_flagstone.png") as Texture2D
		body.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		body.color = Color(0.28, 0.32, 0.30, 0.99)
	else:
		body.color = Color(0.11, 0.14, 0.13, 0.99)
	_ground_decor_layer.add_child(body)

	# 3. 沿非世界边界岩沿绘制宋明工笔双层斧劈皴立面断崖、青苔石缝与浓墨勾勒（彻底废除霓虹青双线 Line2D！）
	var cliff_bevel: Node2D = Node2D.new()
	cliff_bevel.draw.connect(func() -> void:
		var n_c: int = crag_poly.size()
		for ci: int in range(n_c):
			var ca: Vector2 = crag_poly[ci]
			var cb: Vector2 = crag_poly[(ci + 1) % n_c]
			if (
				(ca.x <= 2.0 and cb.x <= 2.0)
				or (ca.x >= 2398.0 and cb.x >= 2398.0)
				or (ca.y <= 2.0 and cb.y <= 2.0)
				or (ca.y >= 1398.0 and cb.y >= 1398.0)
			):
				continue
			var clen: float = ca.distance_to(cb)
			if clen < 6.0:
				continue
			var cdir: Vector2 = (cb - ca) / clen
			var cnorm: Vector2 = Vector2(-cdir.y, cdir.x)
			if Geometry2D.is_point_in_polygon((ca + cb) * 0.5 + cnorm * 6.0, crag_poly):
				cnorm = -cnorm
			var drop_vec: Vector2 = cnorm * 16.0 + Vector2(0.0, 9.0)
			var mid_vec: Vector2 = cnorm * 8.5 + Vector2(0.0, 4.5)
			cliff_bevel.draw_colored_polygon(
				PackedVector2Array([ca, cb, cb + drop_vec * 1.45, ca + drop_vec * 1.45]),
				Color(0.04, 0.06, 0.06, 0.54)
			)
			cliff_bevel.draw_colored_polygon(
				PackedVector2Array([ca, cb, cb + drop_vec, ca + drop_vec]),
				Color(0.16, 0.20, 0.19, 0.96)
			)
			var tone_j: float = 0.025 * sin(float(ci * 23) * 1.41)
			cliff_bevel.draw_colored_polygon(
				PackedVector2Array([ca - cnorm * 3.0, cb - cnorm * 3.0, cb + mid_vec, ca + mid_vec]),
				Color(0.23 + tone_j, 0.28 + tone_j, 0.25 + tone_j, 0.95)
			)
			cliff_bevel.draw_line(ca + mid_vec * 0.4, ca + drop_vec, Color(0.08, 0.10, 0.10, 0.80), 1.8)
			cliff_bevel.draw_line(ca, cb, Color(0.09, 0.12, 0.11, 0.92), 2.2)
			cliff_bevel.draw_line(ca + drop_vec, cb + drop_vec, Color(0.07, 0.09, 0.09, 0.88), 1.8)
	)
	_ground_decor_layer.add_child(cliff_bevel)

	for i: int in range(poly.size()):
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		# 跳过外框世界极边以节省无谓碰撞圆，洞内所有岩壁边 100% 密铺阻挡圆！
		var on_world_border: bool = (
			(a.x <= 1.0 and b.x <= 1.0)
			or (a.x >= 2399.0 and b.x >= 2399.0)
			or (a.y <= 1.0 and b.y <= 1.0)
			or (a.y >= 1399.0 and b.y >= 1399.0)
		)
		if not on_world_border:
			_append_wall_segment_obstacles(a, b, 38.0, 44.0)


func _append_wall_segment_obstacles(a: Vector2, b: Vector2, step_px: float, radius_px: float) -> void:
	var dist: float = a.distance_to(b)
	var steps: int = maxi(1, int(ceil(dist / maxf(16.0, step_px))))
	for s_i: int in range(steps + 1):
		var t: float = float(s_i) / float(steps)
		_combat_ctrl.obstacle_circles.append({
			"pos": a.lerp(b, t),
			"radius": radius_px,
		})


func _spawn_npc(npc_id: String, name_str: String, sprite_id: String, pos: Vector2, _tag: String) -> BattleActor:
	var npc: BattleActor = BattleActor.new()
	npc.position = pos
	npc.setup_actor(npc_id, "npc", name_str, sprite_id, 0.96)
	if npc._sprite != null and _hover_outline_shader != null:
		var nsm: ShaderMaterial = ShaderMaterial.new()
		nsm.shader = _hover_outline_shader
		nsm.set_shader_parameter("use_uv_border_clamp", false)
		nsm.set_shader_parameter("outline_intensity", 0.0)
		npc._sprite.material = nsm
	_ysort_root.add_child(npc)
	_npc_actors.append(npc)
	return npc


func _remove_npc_by_id(npc_id: String) -> void:
	for i: int in range(_npc_actors.size() - 1, -1, -1):
		var n: BattleActor = _npc_actors[i]
		if is_instance_valid(n) and n.actor_id == npc_id:
			n.queue_free()
			_npc_actors.remove_at(i)


func _remove_interactable_by_id(id_str: String) -> void:
	for i: int in range(_interactables.size() - 1, -1, -1):
		var inter: Dictionary = _interactables[i]
		if str(inter.get("id", "")) == id_str:
			_remove_interactable_visual(inter)
			_interactables.remove_at(i)
			return


func _remove_interactable_visual(inter: Dictionary) -> void:
	if _stage_3d != null:
		_stage_3d.remove_interactable_prop_3d(str(inter.get("id", "")))
	var sp: Sprite2D = inter.get("sprite", null) as Sprite2D
	if sp != null and is_instance_valid(sp):
		sp.queue_free()
	inter["radius"] = 0.0
	inter["title"] = ""


func _clear_obstacle_and_remove(inter: Dictionary) -> void:
	var obs_i: int = int(inter.get("obstacle_idx", -1))
	if obs_i >= 0 and obs_i < _combat_ctrl.obstacle_circles.size():
		_combat_ctrl.obstacle_circles[obs_i] = {"pos": Vector2(-9999.0, -9999.0), "radius": 1.0}
	_remove_interactable_by_id(str(inter.get("id", "")))


func _step_ambient_world_barks(delta: float) -> void:
	if _combat_ctrl.in_combat or _narrative.visible or _modals.visible or _casket.visible:
		return
	_bark_cooldown -= delta
	if _bark_cooldown > 0.0:
		return
	_bark_cooldown = 9.5

	# 同一时刻全屏最多仅允许 1 条世界气泡，彻底杜绝多气泡叠字喧宾夺主！
	for pa_chk_var: Variant in _combat_ctrl.party_actors.values():
		var pa_chk: BattleActor = pa_chk_var as BattleActor
		if is_instance_valid(pa_chk) and pa_chk.has_active_bark():
			return
	for npc_chk: BattleActor in _npc_actors:
		if is_instance_valid(npc_chk) and npc_chk.has_active_bark():
			return

	var ctrl_pos: Vector2 = _combat_ctrl.get_controlled_actor_pos()
	if CampaignState.current_zone_id == "tingyu_town" and not _npc_actors.is_empty():
		var nearby_npcs: Array[BattleActor] = []
		for cand: BattleActor in _npc_actors:
			if is_instance_valid(cand) and cand.position.distance_to(ctrl_pos) <= 640.0:
				nearby_npcs.append(cand)
		if nearby_npcs.is_empty():
			return
		var pick: BattleActor = nearby_npcs[randi() % nearby_npcs.size()]
		if pick.actor_id == "shen_npc":
			pick.show_world_bark(tr("BARK_SHEN_1"), 4.0)
		elif pick.actor_id == "npc_zhou":
			pick.show_world_bark(tr("BARK_ZHOU_1"), 4.0)
		else:
			var keys: Array[String] = ["BARK_TOWN_1", "BARK_TOWN_2", "BARK_TOWN_3"]
			pick.show_world_bark(tr(keys[randi() % keys.size()]), 4.0)
	elif CampaignState.current_zone_id == "cangmu_cave":
		var ctrl_a: BattleActor = _combat_ctrl.get_controlled_actor()
		if (
			ctrl_a != null
			and not bool(CampaignState.world_flags.get("vine_wall_burned", false))
			and ctrl_a.position.distance_to(Vector2(640.0, 1085.0)) <= 320.0
		):
			ctrl_a.show_world_bark(tr("BARK_CAVE_1"), 3.5)


func _build_town_waterfront_canal() -> void:
	# 0. 东西两处临水石埠踏跺铺装带（严丝合缝衔接街巷与河岸石栏，彻底消除岸际草皮夹层！）
	_add_road_polygon(PackedVector2Array([
		Vector2(168.0, 1168.0), Vector2(616.0, 1218.0),
		Vector2(572.0, 1242.0), Vector2(168.0, 1216.0),
	]), "res://assets/world/tex_bluestone_wet.png")
	_add_road_polygon(PackedVector2Array([
		Vector2(1248.0, 1118.0), Vector2(1512.0, 1024.0), Vector2(1776.0, 1126.0),
		Vector2(1768.0, 1212.0), Vector2(1476.0, 1212.0), Vector2(1188.0, 1308.0),
	]), "res://assets/world/tex_bluestone_wet.png")

	var bank_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-240.0, 1202.0),
		Vector2(210.0, 1206.0),
		Vector2(560.0, 1222.0),
		Vector2(760.0, 1268.0),
		Vector2(960.0, 1314.0),
		Vector2(1180.0, 1304.0),
		Vector2(1480.0, 1198.0),
		Vector2(1755.0, 1198.0),
		Vector2(1875.0, 1252.0),
		Vector2(2420.0, 1286.0),
	])
	var water_poly_pts: PackedVector2Array = PackedVector2Array()
	for bp: Vector2 in bank_pts:
		water_poly_pts.append(bp)
	water_poly_pts.append(Vector2(2420.0, 1680.0))
	water_poly_pts.append(Vector2(-240.0, 1680.0))

	var canal_canvas: Node2D = Node2D.new()
	canal_canvas.name = "TingyuWaterfrontCanal"
	canal_canvas.draw.connect(func() -> void:
		# 1. 江南烟雨深碧水脉底色与青石驳岸立面
		canal_canvas.draw_colored_polygon(water_poly_pts, Color(0.09, 0.18, 0.19, 1.0))
		for bi: int in range(bank_pts.size() - 1):
			var ba: Vector2 = bank_pts[bi]
			var bb: Vector2 = bank_pts[bi + 1]
			var wall_quad: PackedVector2Array = PackedVector2Array([
				ba - Vector2(0.0, 10.0),
				bb - Vector2(0.0, 10.0),
				bb + Vector2(0.0, 20.0),
				ba + Vector2(0.0, 20.0),
			])
			canal_canvas.draw_colored_polygon(wall_quad, Color(0.20, 0.25, 0.24, 0.98))
			canal_canvas.draw_line(ba - Vector2(0.0, 10.0), bb - Vector2(0.0, 10.0), Color(0.36, 0.43, 0.40, 0.94), 5.0)
			canal_canvas.draw_line(ba + Vector2(0.0, 20.0), bb + Vector2(0.0, 20.0), Color(0.06, 0.12, 0.13, 0.90), 3.0)

		# 2. 水波流纹、雨滴涟漪与东西双泊乌篷船头暖橘油灯水影
		var t_w: float = 0.0 if SaveManager.reduced_motion else _env_anim_clock
		for wi: int in range(15):
			var wx: float = -20.0 + float(wi) * 124.0 + sin(t_w * 0.9 + float(wi)) * 14.0
			var wy: float = 1282.0 + float(wi % 4) * 26.0
			canal_canvas.draw_line(
				Vector2(wx, wy),
				Vector2(wx + 70.0, wy + 2.0),
				Color(0.28, 0.44, 0.43, 0.24 + 0.06 * sin(t_w * 1.8 + float(wi))),
				2.0
			)
		for lamp_pt: Vector2 in [Vector2(316.0, 1348.0), Vector2(1738.0, 1344.0)]:
			for li: int in range(5):
				var wob: float = sin(t_w * 3.4 + float(li) * 1.3 + lamp_pt.x * 0.01) * (5.0 + float(li) * 2.0)
				var lw: float = 26.0 - float(li) * 4.0
				var ly: float = lamp_pt.y + float(li) * 8.0
				canal_canvas.draw_line(
					Vector2(lamp_pt.x - lw + wob, ly),
					Vector2(lamp_pt.x + lw + wob, ly),
					Color(0.78, 0.56, 0.28, 0.24 - float(li) * 0.038),
					3.0
				)
		for ri: int in range(6):
			var phase_r: float = fposmod(t_w * 0.65 + float(ri) * 0.37, 1.0)
			var r_pos: Vector2 = Vector2(180.0 + float(ri) * 275.0, 1318.0 + float(ri % 3) * 22.0)
			canal_canvas.draw_set_transform(r_pos, 0.0, Vector2(1.0, 0.44))
			canal_canvas.draw_arc(Vector2.ZERO, lerpf(6.0, 34.0, phase_r), 0.0, TAU, 20, Color(0.66, 0.80, 0.78, (1.0 - phase_r) * 0.28), 1.4)
		canal_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	)
	_canal_water_canvas = canal_canvas
	_ground_decor_layer.add_child(canal_canvas)

	# 3. 雕花青石水埠石阶、太湖石收边与双水湾停泊乌篷药船（100% 浮于深碧河面，零搁浅、零硬切边！）
	var canal_step_w: Sprite2D = _add_ground_decor_prop("res://assets/world/prop_town_waterfront_canal.png", Vector2(384.0, 1248.0), "TownCanalBalustradeWest")
	if canal_step_w != null:
		canal_step_w.flip_h = true
		canal_step_w.scale = Vector2(0.72, 0.72)
	var canal_step_e: Sprite2D = _add_ground_decor_prop("res://assets/world/prop_town_waterfront_canal.png", Vector2(1338.0, 1306.0), "TownCanalBalustradeEast")
	if canal_step_e != null:
		canal_step_e.scale = Vector2(0.72, 0.72)

	var rock_w1: Sprite2D = _add_ysort_structure("res://assets/world/prop_town_rockery.png", Vector2(204.0, 1218.0), 0.0, false)
	if rock_w1 != null:
		rock_w1.scale = Vector2(0.74, 0.74)
	var rock_w2: Sprite2D = _add_ysort_structure("res://assets/world/prop_town_rockery.png", Vector2(560.0, 1236.0), 0.0, false)
	if rock_w2 != null:
		rock_w2.scale = Vector2(0.76, 0.76)
		rock_w2.flip_h = true
	var rock_e2: Sprite2D = _add_ysort_structure("res://assets/world/prop_town_rockery.png", Vector2(1508.0, 1212.0), 0.0, false)
	if rock_e2 != null:
		rock_e2.scale = Vector2(0.78, 0.78)

	var boat_main: Sprite2D = _add_ysort_structure("res://assets/world/prop_town_moored_boat.png", Vector2(436.0, 1392.0), 0.0, false)
	if boat_main != null:
		boat_main.scale = Vector2(0.76, 0.76)
	var boat_east: Sprite2D = _add_ysort_structure("res://assets/world/prop_town_moored_boat.png", Vector2(1618.0, 1388.0), 0.0, false)
	if boat_east != null:
		boat_east.scale = Vector2(0.76, 0.76)
		boat_east.flip_h = true

	# 4. 沿驳岸石栏铺设防落水物理阻挡圆（在 #23 江南石拱桥桥洞处精准开口，增设东西石栏与南岸桥台围护！）
	for bi2: int in range(bank_pts.size() - 1):
		if bi2 == 4:
			_append_wall_segment_obstacles(bank_pts[4] - Vector2(0.0, 8.0), Vector2(1085.0, 1300.0), 36.0, 32.0)
		elif bi2 == 5:
			_append_wall_segment_obstacles(Vector2(1245.0, 1273.0), bank_pts[6] - Vector2(0.0, 8.0), 36.0, 32.0)
		else:
			_append_wall_segment_obstacles(bank_pts[bi2] - Vector2(0.0, 8.0), bank_pts[bi2 + 1] - Vector2(0.0, 8.0), 44.0, 36.0)
	_append_wall_segment_obstacles(Vector2(1015.0, 1232.0), Vector2(1085.0, 1228.0), 32.0, 28.0)
	_append_wall_segment_obstacles(Vector2(1245.0, 1228.0), Vector2(1320.0, 1228.0), 32.0, 28.0)
	_append_wall_segment_obstacles(Vector2(1085.0, 1200.0), Vector2(1085.0, 1345.0), 32.0, 30.0)
	_append_wall_segment_obstacles(Vector2(1245.0, 1200.0), Vector2(1245.0, 1345.0), 32.0, 30.0)
	_append_wall_segment_obstacles(Vector2(1085.0, 1348.0), Vector2(1245.0, 1348.0), 32.0, 30.0)


func _draw_atmosphere_rain() -> void:
	if CampaignState.current_zone_id == "cangmu_cave" or SaveManager.reduced_motion:
		return
	# 1. 宋明山水低空水墨流岚雨雾（轻柔羽毛晕化飘浮于街巷与竹林山腰，彻底淘汰 16 边形硬切灰椭圆！）
	if _ink_mist_tex != null:
		var mist_seeds: Array[Vector2] = [
			Vector2(380.0, 1185.0),
			Vector2(920.0, 1245.0),
			Vector2(1540.0, 1165.0),
			Vector2(680.0, 520.0),
			Vector2(1780.0, 540.0),
		]
		for mi: int in range(mist_seeds.size()):
			var mp: Vector2 = mist_seeds[mi] + Vector2(sin(_env_anim_clock * 0.28 + float(mi) * 1.7) * 56.0, 0.0)
			var mw: float = 520.0 if (mi % 2 == 0) else -520.0
			_rain_overlay.draw_texture_rect(
				_ink_mist_tex,
				Rect2(mp.x - absf(mw) * 0.5, mp.y - 96.0, mw, 192.0),
				false,
				Color(0.82, 0.90, 0.90, 0.085)
			)

	# 2. 斜风雨丝双段飞白笔触
	for idx_r: int in range(_rain_streaks.size()):
		var rp: Vector2 = _rain_streaks[idx_r]
		var is_fine: bool = (idx_r % 2 == 0)
		var vec_r: Vector2 = Vector2(-11.0, 30.0) if is_fine else Vector2(-16.0, 44.0)
		var tail_col: Color = Color(0.76, 0.85, 0.86, 0.08 if is_fine else 0.13)
		var tip_col: Color = Color(0.82, 0.90, 0.91, 0.16 if is_fine else 0.22)
		_rain_overlay.draw_line(rp, rp + vec_r * 0.55, tail_col, 1.0, true)
		_rain_overlay.draw_line(rp + vec_r * 0.45, rp + vec_r, tip_col, 1.0 if is_fine else 1.25, true)


func _draw_xuan_plaque_at(center_pt: Vector2, text_str: String, is_hovered: bool) -> void:
	if _alt_nameplate_overlay == null or text_str == "":
		return
	var font: Font = UIThemeBuilder.get_bold_font()
	if font == null:
		font = ThemeDB.fallback_font
	var text_w: float = font.get_string_size(text_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var bw: float = maxf(116.0, text_w + 34.0)
	var bh: float = 30.0
	var bx: float = center_pt.x - bw * 0.5
	var by: float = center_pt.y - bh * 0.5
	var rect: Rect2 = Rect2(bx, by, bw, bh)

	if _xuan_nameplate_tex != null:
		_alt_nameplate_overlay.draw_texture_rect(_xuan_nameplate_tex, rect.grow(2.0), false)
	else:
		_alt_nameplate_overlay.draw_rect(Rect2(bx + 2.0, by + 3.0, bw, bh), Color(0.06, 0.05, 0.04, 0.52), true)
		_alt_nameplate_overlay.draw_rect(rect, Color("#ECE3D3"), true)
		_alt_nameplate_overlay.draw_rect(rect, UIThemeBuilder.COL_BRONZE_GOLD if is_hovered else Color("#5A3E28"), false, 2.0)
		_alt_nameplate_overlay.draw_rect(rect.grow(-3.0), Color("#B69766"), false, 1.0)

	if is_hovered:
		_alt_nameplate_overlay.draw_rect(rect, UIThemeBuilder.COL_BRONZE_GOLD, false, 2.0)

	# 左侧朱砂菱形小印
	var seal_c: Vector2 = Vector2(bx + 12.0, center_pt.y)
	var seal_pts: PackedVector2Array = PackedVector2Array([
		seal_c + Vector2(0.0, -4.2),
		seal_c + Vector2(4.2, 0.0),
		seal_c + Vector2(0.0, 4.2),
		seal_c + Vector2(-4.2, 0.0),
	])
	_alt_nameplate_overlay.draw_colored_polygon(seal_pts, Color("#B84332"))
	_alt_nameplate_overlay.draw_string(
		font,
		Vector2(bx + 22.0, by + 21.0),
		text_str,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		16,
		Color("#201B18")
	)


func _append_actor_bark_world_rect(actor: BattleActor, font: Font, out_rects: Array[Rect2]) -> void:
	if not is_instance_valid(actor) or not actor.has_active_bark():
		return
	var head_h_b: float = 136.0
	if actor._sprite != null:
		head_h_b = float(actor._head_top_px) * actor._sprite.scale.y
	var single_w: float = font.get_string_size(actor._bark_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var wrap_w: float = minf(272.0, maxf(116.0, single_w + 8.0))
	var box_w: float = wrap_w + 26.0
	var box_h: float = 54.0
	var anchor_y: float = -head_h_b - 46.0
	var bark_r: Rect2 = Rect2(actor.position.x - box_w * 0.5, actor.position.y + anchor_y - box_h - 8.0, box_w, box_h + 12.0).grow(4.0)
	out_rects.append(bark_r)


func _draw_alt_xuan_nameplates() -> void:
	if _alt_nameplate_overlay == null:
		return
	if not _is_alt_highlight_active():
		return

	var font: Font = UIThemeBuilder.get_bold_font()
	if font == null:
		font = ThemeDB.fallback_font
	var placed_rects: Array[Rect2] = []

	var inv_vp: Transform2D = get_canvas_transform().affine_inverse()
	var vp_world_tl: Vector2 = inv_vp * Vector2(12.0, 12.0)
	var vp_world_br: Vector2 = inv_vp * Vector2(1908.0, 1068.0)
	var vp_min_x: float = minf(vp_world_tl.x, vp_world_br.x)
	var vp_max_x: float = maxf(vp_world_tl.x, vp_world_br.x)

	# 预留当前可见 HUD [F] 近距交互提示框与头顶宣纸气泡的世界空间矩形，确保 Alt 题签自动上移避让零遮挡！
	if _hud != null and _hud._interact_prompt_box != null and _hud._interact_prompt_box.visible:
		var p_srect: Rect2 = _hud._interact_prompt_box.get_global_rect()
		var p_min_sz: Vector2 = _hud._interact_prompt_box.get_combined_minimum_size()
		p_srect.size.x = maxf(p_srect.size.x, p_min_sz.x)
		p_srect.size.y = maxf(p_srect.size.y, maxf(40.0, p_min_sz.y))
		var p_tl: Vector2 = inv_vp * p_srect.position
		var p_br: Vector2 = inv_vp * p_srect.end
		placed_rects.append(Rect2(p_tl, p_br - p_tl).abs().grow(4.0))

	if _combat_ctrl != null:
		for pa_var_b: Variant in _combat_ctrl.party_actors.values():
			if pa_var_b != null and is_instance_valid(pa_var_b):
				_append_actor_bark_world_rect(pa_var_b as BattleActor, font, placed_rects)
	for npc_b: BattleActor in _npc_actors:
		_append_actor_bark_world_rect(npc_b, font, placed_rects)

	for inter: Dictionary in _interactables:
		if float(inter.get("radius", 0.0)) <= 0.0 or str(inter.get("title", "")) == "":
			continue
		var iid: String = str(inter.get("id", ""))
		var clean_name: String = _resolve_interactable_plaque_name(iid, str(inter.get("title", "")))
		var ipos: Vector2 = inter.get("pos", Vector2.ZERO) as Vector2
		var raw_sp_a: Variant = inter.get("sprite", null)
		var sp: Sprite2D = (raw_sp_a as Sprite2D) if (raw_sp_a != null and is_instance_valid(raw_sp_a)) else null
		var tex_h: float = 140.0
		if sp != null and sp.texture != null:
			tex_h = float(sp.texture.get_height())
		var center_y: float = ipos.y - clampf(tex_h * 0.78, 88.0, 142.0)
		var est_w: float = maxf(116.0, font.get_string_size(clean_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 34.0)
		var plaque_cx: float = ipos.x
		if ipos.x >= vp_min_x - 36.0 and ipos.x <= vp_max_x + 36.0 and (vp_max_x - vp_min_x) > est_w + 16.0:
			plaque_cx = clampf(ipos.x, vp_min_x + est_w * 0.5, vp_max_x - est_w * 0.5)
		var cand_r: Rect2 = Rect2(plaque_cx - est_w * 0.5, center_y - 16.0, est_w, 32.0)
		for _guard_i: int in range(4):
			var hit_prev: bool = false
			for pr: Rect2 in placed_rects:
				if cand_r.intersects(pr):
					hit_prev = true
					break
			if not hit_prev:
				break
			center_y -= 34.0
			cand_r.position.y = center_y - 16.0
		placed_rects.append(cand_r)
		_draw_xuan_plaque_at(Vector2(plaque_cx, center_y), clean_name, iid == _hovered_interactable_id)

	for npc: BattleActor in _npc_actors:
		if not is_instance_valid(npc):
			continue
		var head_h: float = 136.0
		if npc._sprite != null:
			head_h = float(npc._head_top_px) * npc._sprite.scale.y
		var npc_cy: float = npc.position.y - head_h - 22.0
		var npc_w: float = maxf(116.0, font.get_string_size(npc.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 34.0)
		var npc_cx: float = npc.position.x
		if npc.position.x >= vp_min_x - 36.0 and npc.position.x <= vp_max_x + 36.0 and (vp_max_x - vp_min_x) > npc_w + 16.0:
			npc_cx = clampf(npc.position.x, vp_min_x + npc_w * 0.5, vp_max_x - npc_w * 0.5)
		var npc_r: Rect2 = Rect2(npc_cx - npc_w * 0.5, npc_cy - 16.0, npc_w, 32.0)
		for _guard_j: int in range(4):
			var hit_n: bool = false
			for pr2: Rect2 in placed_rects:
				if npc_r.intersects(pr2):
					hit_n = true
					break
			if not hit_n:
				break
			npc_cy -= 34.0
			npc_r.position.y = npc_cy - 16.0
		placed_rects.append(npc_r)
		_draw_xuan_plaque_at(Vector2(npc_cx, npc_cy), npc.display_name, npc.is_hovered)

