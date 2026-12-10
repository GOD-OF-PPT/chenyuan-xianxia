class_name GuCharacterShowcase
extends Control
## TA-08 ④ 独立非正式审查模式：主角【顾长青】3D 模型与动作专项核验台（v0.8.2，与正式存档 100% 物理隔离）
## 完整覆盖《顾长青 3D 模型与动作审查 · 2026-12-03》全部核验要求：
## 1. 真实实机机位对齐：`① 实机俯视` 严格启用 `Camera3D.PROJECTION_ORTHOGONAL`（35° 俯角、同像素人物高度，自动触发 LOD2），`② 半身` / `③ 特写` 切换透视镜头；
## 2. 三套标准光效：中性灰底光棚（校准皮肤/发束/衣革/青锋精细度）、听雨镇烟雨、苍木古窟幽暗点光；
## 3. 慢动作与单帧步进：`1.0x / 0.5x / 0.25x` 倍速 + `-1帧 / +1帧`（60Hz）逐帧检查接触帧拔收剑与三连剑发力；
## 4. 几何表情核验：自动神态 / 全开(0.0) / 半闭(0.5) / 全闭(1.0) / 浅笑 / 凛剑，支持 0°/45°/90° 环绕检验真实眼睑几何闭合；
## 5. 三维调试辅助层（可开关）：左右足接地锁定球（绿=锁定 / 橙=迈步）、髋部重心垂线投影、60 帧青锋剑尖速度轨迹带、平滑滤波 A/B 对照与急转衣发回稳测试。

const TripoCharacterRigMod = preload("res://src/presentation/world3d/actors/tripo_character_rig_3d.gd")
const TripoQuadrupedRigMod = preload("res://src/presentation/world3d/actors/tripo_quadruped_rig_3d.gd")
const TripoWorldLoaderMod = preload("res://src/presentation/world3d/actors/tripo_world_asset_loader_3d.gd")

const SHOWCASE_CATALOG: Array[Array] = [
	["humanoid", "gu_changqing", "00 · 顾长青（配01青锋/02剑鞘 · 拔收剑）", 2.35, 1.18],
	["humanoid", "gu_changqing_jade", "03b · 顾长青（背负03本命断玉剑匣）", 2.35, 1.18],
	["humanoid", "shen_qinghe", "04 · 沈清禾（背负05药篓 · 65骨4动作）", 2.35, 1.08],
	["humanoid", "pei_zhao", "06 · 裴照（配07霜刃剑 · 65骨4动作）", 2.45, 1.16],
	["quadruped", "boss_mist_wolf_king", "08 · 雾隐狼王（首领41骨 · 3.5m）", 4.65, 1.25],
	["quadruped", "enemy_rot_wolf", "09 · 腐爪妖狼（43骨 · 兼容0.76x幼狼）", 2.85, 0.65],
	["humanoid", "enemy_rogue_cultivator", "10 · 散修刀客（配11环首刀 · 65骨）", 2.45, 1.12],
	["humanoid", "enemy_miasma_shaman", "12 · 瘴气巫祝（配13法杖 · 65骨）", 2.45, 1.12],
	["humanoid", "enemy_wood_golem", "14 · 木石傀儡（精英65骨 · 2.26m）", 3.25, 1.28],
	["quadruped", "pet_fire_fox", "15 · 青岚火狐（灵宠39骨）", 2.15, 0.54],
	["quadruped", "pet_spirit_turtle", "16 · 玄甲灵龟（灵宠33骨）", 2.15, 0.42],
	["humanoid", "npc_elder", "17 · 樵夫长者（NPC 65骨）", 2.35, 1.08],
	["humanoid", "npc_peddler", "18 · 云游商贩（NPC 65骨）", 2.35, 1.10],
	["humanoid", "npc_steward_zhou", "19 · 周管事（NPC 65骨）", 2.35, 1.10],
	["static", "prop_spirit_stele", "20 · 引灵石碑（2.8m · 灵纹交互碑）", 4.20, 1.38],
	["static", "prop_alchemy_cauldron", "21 · 济世炼丹炉（1.8m · 暖火丹鼎）", 3.15, 0.92],
	["static", "arch_yaolu_main_hall", "22 · 医馆正堂（7.8m · 宋明三开间）", 11.5, 2.55],
	["static", "arch_stone_arch_bridge", "23 · 江南石拱桥（7.6m · 贯通桥洞）", 9.5, 1.55],
	["static", "arch_qinglan_ruined_temple", "24 · 青岚破庙（8.2m · 残殿剑祠）", 12.2, 2.70],
	["static_weapon", "wpn_gu_qingfeng_sword", "01 · 青锋长剑（握心原点 · 1.08m）", 1.55, 0.52],
	["static_weapon", "wpn_gu_scabbard", "02 · 青锋剑鞘（鲤口校准 · 0.88m）", 1.45, 0.52],
	["static_center", "prop_gu_broken_jade_box", "03 · 本命断玉剑匣（背饰 · 0.95m）", 1.65, 0.55],
	["static_center", "prop_shen_herb_basket", "05 · 竹编采药篓（背饰 · 0.62m）", 1.45, 0.45],
	["static_weapon", "wpn_pei_frost_blade", "07 · 镇岳霜刃剑（握心原点 · 1.12m）", 1.60, 0.52],
	["static_weapon", "wpn_rogue_saber", "11 · 寒铁环首刀（握心原点 · 0.95m）", 1.48, 0.52],
	["static_weapon", "wpn_shaman_staff", "13 · 枯木盘蛇杖（握心原点 · 1.55m）", 2.05, 0.62],
]

const ANIM_STATE_LABELS: Dictionary = {
	"idle": "自然待机",
	"idle_combat": "战斗持械待机",
	"walk": "漫步",
	"walk_combat": "持械步进",
	"run": "疾行",
	"run_combat": "持械疾行",
	"attack_1": "轻击一式",
	"attack_2": "轻击二式",
	"attack_3": "轻击三式",
	"skill_thrust": "踏步突刺",
	"skill_sweep": "旋身横扫",
	"skill_cleave": "裂地重劈",
	"skill_ult": "拍匣万剑落",
	"sword_seal_snap": "锁喉瞬封(Q)",
	"sword_qi_release": "青冥剑气",
	"sword_guard_stance": "回锋御守",
	"needle_seal_snap": "金针瞬封(Q)",
	"needle_heal_point": "点穴渡气",
	"herb_field_kneel": "半跪种药阵",
	"lotus_cast_release": "莲华法印",
	"pei_thrust": "单手孤傲前刺",
	"pei_whirl": "360°旋斩",
	"pei_flurry": "三连疾刺",
	"pei_challenge_point": "指剑挑衅",
	"pei_seal_snap": "镇锋瞬封(Q)",
	"pei_starfall_ult": "双手星落斩",
	"assist_slam": "助阵重砸",
	"rogue_ambush_strike": "伏击瞬劈",
	"shaman_bolt_release": "瘴弹施放",
	"golem_slam": "巨石重捶",
	"wolf_pounce_windup": "蓄势伏地(扑前摇)",
	"wolf_pounce": "腾空飞扑",
	"wolf_roar_windup": "昂首蓄啸(吼前摇)",
	"wolf_roar": "引颈嘶吼",
	"cast_loop": "蓄力引诀",
	"cast_release": "法诀释出",
	"hit": "轻受击",
	"hit_heavy": "重受击",
	"stagger": "破韧跪伏",
	"down": "力竭倒地",
}

var _svp: SubViewport = null
var _world_3d: Node3D = null
var _world_env: WorldEnvironment = null
var _sun_light: DirectionalLight3D = null
var _bounce_light: DirectionalLight3D = null
var _cave_lantern: OmniLight3D = null
var _pedestal_mi: MeshInstance3D = null
var _contact_shadow_mi: MeshInstance3D = null
var _contact_shadow_mat: ShaderMaterial = null
var _cam: Camera3D = null
var _rig: TripoCharacterRig3D = null
var _quad_rig: TripoQuadrupedRig3D = null
var _static_prop: TripoWorldAssetLoader3D = null
var _catalog_idx: int = 0
var _asset_title_lbl: Label = null
var _actor_alpha_val: float = 1.0

## 3D 调试辅助线节点（足底锁定点 + 重心投影 + 剑尖轨迹）
var _debug_root: Node3D = null
var _foot_l_marker: MeshInstance3D = null
var _foot_r_marker: MeshInstance3D = null
var _com_disc: MeshInstance3D = null
var _trail_mi: MeshInstance3D = null
var _trail_imesh: ImmediateMesh = null
var _mat_locked: StandardMaterial3D = null
var _mat_stepping: StandardMaterial3D = null
var _mat_com: StandardMaterial3D = null
var _mat_trail: StandardMaterial3D = null
var _tip_history: Array[Vector3] = []

var _use_ortho_game_cam: bool = false
var _ortho_size_m: float = 11.2 # ~250px standing height in 1080p viewport (scroll-zoomable up to 17.42m QinglanStage3D full view!)
var _cam_orbit_yaw_deg: float = 18.0
var _cam_orbit_pitch_deg: float = 8.0
var _cam_dist: float = 2.35
var _cam_target_y: float = 1.18
var _active_cam_preset_label: String = "半身 20°"

var _cur_cam_yaw_deg: float = 18.0
var _cur_cam_pitch_deg: float = 8.0
var _cur_cam_dist: float = 2.35
var _cur_cam_target_y: float = 1.18
var _dragging: bool = false

var _anim_mode: String = "idle"
var _anim_clock: float = 0.0
var _playback_speed: float = 1.0
var _paused: bool = false
var _unsheathed: bool = false
var _gaze_cam: bool = false
var _show_debug_gizmos: bool = true
var _lighting_preset: String = "neutral" # neutral / tingyu_town / cangmu_cave
var _sun_yaw_deg: float = -38.0
var _actor_yaw_target: float = 0.0
var _actor_yaw_cur: float = 0.0
var _force_step_dt: float = 0.0
var _force_refresh_while_paused: bool = false
var _capture_manual_clock: bool = false
var _capture_combo_idx: int = 1
var _last_step_u: float = 0.0
var _last_step_t: float = 0.0
var _last_step_dur: float = 0.60

var _control_panel: PanelContainer = null
var _role_clip_hdr: Label = null
var _role_clip_scroll: ScrollContainer = null
var _role_clip_grid: GridContainer = null
var _timeline_bar: Control = null
var _status_lbl: Label = null
var _telemetry_lbl: Label = null
var _sword_btn: Button = null
var _pause_btn: Button = null
var _filter_btn: Button = null
var _debug_btn: Button = null
var _gaze_btn: Button = null
var _light_btn: Button = null
var _speed_btns: Dictionary = {}
var _prev_input_mode: int = InputRouter.MODE_WORLD_COMBAT
var _router_bound: bool = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _contact_shadow_mi != null and is_instance_valid(_contact_shadow_mi):
			_contact_shadow_mi.material_override = null


func set_actor_alpha_preview(val: float) -> void:
	_actor_alpha_val = clampf(val, 0.0, 1.0)
	if _contact_shadow_mat != null:
		_contact_shadow_mat.set_shader_parameter("roof_alpha", _actor_alpha_val)
	if _contact_shadow_mi != null and is_instance_valid(_contact_shadow_mi):
		_contact_shadow_mi.visible = (_actor_alpha_val > 0.001)
	if _paused:
		_force_refresh_while_paused = true


func _parse_query_param(qs: String, key: String) -> String:
	var needle: String = key + "="
	var idx: int = qs.find(needle)
	if idx < 0:
		return ""
	var rest: String = qs.substr(idx + needle.length())
	var amp: int = rest.find("&")
	return (rest.substr(0, amp) if amp >= 0 else rest).uri_decode().strip_edges()


var _prev_sandbox_mode: bool = false


func _ready() -> void:
	_prev_sandbox_mode = CampaignState.sandbox_mode
	CampaignState.sandbox_mode = true
	theme = UIThemeBuilder.get_global_theme()
	if InputRouter != null:
		_prev_input_mode = InputRouter.current_mode
		InputRouter.set_mode(InputRouter.MODE_WORLD_COMBAT)
		if not InputRouter.tactical_pause_toggled.is_connected(_toggle_pause):
			InputRouter.tactical_pause_toggled.connect(_toggle_pause)
		_router_bound = true
	_build_3d_stage()
	_build_debug_gizmos()
	_build_overlay_controls()
	_build_timeline_bar()
	_rebuild_role_clip_buttons()
	_apply_lighting_preset("neutral")
	_apply_camera_transform()
	_apply_sun_direction()
	if OS.has_feature("web"):
		var q_raw: Variant = JavaScriptBridge.eval("window.location.search || ''", true)
		var qs: String = str(q_raw)
		var slug: String = _parse_query_param(qs, "asset")
		if not slug.is_empty():
			select_catalog_asset_by_key(slug)
		var anim_q: String = _parse_query_param(qs, "anim")
		if not anim_q.is_empty():
			_set_anim_mode(anim_q)
		var spd_q: String = _parse_query_param(qs, "speed")
		if not spd_q.is_empty():
			var sv: float = float(spd_q)
			if sv >= 0.1 and sv <= 2.0:
				_playback_speed = sv
		var cam_q: String = _parse_query_param(qs, "cam")
		if not cam_q.is_empty():
			apply_camera_preset(cam_q, true)
		_refresh_toggle_labels()


func _exit_tree() -> void:
	CampaignState.sandbox_mode = _prev_sandbox_mode
	if _contact_shadow_mi != null and is_instance_valid(_contact_shadow_mi):
		_contact_shadow_mi.material_override = null
	if _router_bound and InputRouter != null:
		if InputRouter.tactical_pause_toggled.is_connected(_toggle_pause):
			InputRouter.tactical_pause_toggled.disconnect(_toggle_pause)
		if InputRouter.current_mode == InputRouter.MODE_WORLD_COMBAT:
			InputRouter.set_mode(_prev_input_mode)
		_router_bound = false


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
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.02
	env.tonemap_white = 4.2
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_world_env = WorldEnvironment.new()
	_world_env.environment = env
	_world_3d.add_child(_world_env)

	_sun_light = DirectionalLight3D.new()
	_sun_light.shadow_enabled = true
	_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun_light.directional_shadow_max_distance = 16.0
	_sun_light.shadow_blur = 1.25
	_sun_light.shadow_opacity = 0.86
	_sun_light.shadow_bias = 0.014
	_sun_light.shadow_normal_bias = 1.15
	_world_3d.add_child(_sun_light)

	_bounce_light = DirectionalLight3D.new()
	_bounce_light.shadow_enabled = false
	_world_3d.add_child(_bounce_light)

	_cave_lantern = OmniLight3D.new()
	_cave_lantern.position = Vector3(-1.35, 1.55, 1.25)
	_cave_lantern.light_color = Color(1.0, 0.72, 0.38)
	_cave_lantern.light_energy = 1.65
	_cave_lantern.omni_range = 5.5
	_cave_lantern.omni_attenuation = 1.25
	_cave_lantern.visible = false
	_world_3d.add_child(_cave_lantern)

	var ped_mat: StandardMaterial3D = StandardMaterial3D.new()
	ped_mat.albedo_color = Color(0.42, 0.44, 0.44)
	ped_mat.roughness = 0.88
	var ped_cyl: CylinderMesh = CylinderMesh.new()
	ped_cyl.top_radius = 0.82
	ped_cyl.bottom_radius = 0.86
	ped_cyl.height = 0.04
	ped_cyl.radial_segments = 64
	_pedestal_mi = MeshInstance3D.new()
	_pedestal_mi.mesh = ped_cyl
	_pedestal_mi.material_override = ped_mat
	_pedestal_mi.position = Vector3(0.0, -0.02, 0.0)
	_world_3d.add_child(_pedestal_mi)

	_contact_shadow_mi = SongArchBuilder3D.spawn_contact_shadow_disc_node(_world_3d, 0.48, 0.82, Vector3.ZERO)
	if _contact_shadow_mi != null and _contact_shadow_mi.material_override is ShaderMaterial:
		_contact_shadow_mat = (_contact_shadow_mi.material_override as ShaderMaterial).duplicate() as ShaderMaterial
		_contact_shadow_mi.material_override = _contact_shadow_mat

	_rig = TripoCharacterRigMod.new()
	_world_3d.add_child(_rig)
	_rig.setup_gu_changqing()
	_rig.force_unsheathed_override = 0

	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.fov = 28.0
	_cam.near = 0.08
	_cam.far = 80.0
	_cam.current = true
	_world_3d.add_child(_cam)


func _build_debug_gizmos() -> void:
	_debug_root = Node3D.new()
	_debug_root.name = "AuditDebugGizmos"
	_world_3d.add_child(_debug_root)

	_mat_locked = StandardMaterial3D.new()
	_mat_locked.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_locked.albedo_color = Color(0.18, 0.94, 0.52)

	_mat_stepping = StandardMaterial3D.new()
	_mat_stepping.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_stepping.albedo_color = Color(0.98, 0.64, 0.18)

	_mat_com = StandardMaterial3D.new()
	_mat_com.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_com.albedo_color = Color(0.98, 0.84, 0.26)

	_mat_trail = StandardMaterial3D.new()
	_mat_trail.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_trail.vertex_color_use_as_albedo = true

	var sp_f: SphereMesh = SphereMesh.new()
	sp_f.radius = 0.026
	sp_f.height = 0.052
	_foot_l_marker = MeshInstance3D.new()
	_foot_l_marker.mesh = sp_f
	_foot_l_marker.material_override = _mat_locked
	_debug_root.add_child(_foot_l_marker)

	_foot_r_marker = MeshInstance3D.new()
	_foot_r_marker.mesh = sp_f
	_foot_r_marker.material_override = _mat_locked
	_debug_root.add_child(_foot_r_marker)

	var com_cyl: CylinderMesh = CylinderMesh.new()
	com_cyl.top_radius = 0.042
	com_cyl.bottom_radius = 0.042
	com_cyl.height = 0.008
	_com_disc = MeshInstance3D.new()
	_com_disc.mesh = com_cyl
	_com_disc.material_override = _mat_com
	_debug_root.add_child(_com_disc)

	_trail_imesh = ImmediateMesh.new()
	_trail_mi = MeshInstance3D.new()
	_trail_mi.mesh = _trail_imesh
	_trail_mi.material_override = _mat_trail
	_debug_root.add_child(_trail_mi)


func _build_overlay_controls() -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.offset_left = 24.0
	panel.offset_top = 16.0
	panel.offset_right = 548.0
	panel.offset_bottom = 964.0
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.10, 0.11, 0.90)
	sb.border_color = Color(0.68, 0.56, 0.34, 0.85)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)
	_control_panel = panel

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	margin.add_child(vb)

	var title_l: Label = Label.new()
	var app_ver: String = str(ProjectSettings.get_setting("application/config/version", "0.9.2-slice"))
	title_l.text = "《尘缘问道》全阵容 3D 动作与资产审查台（v%s）" % app_ver
	title_l.add_theme_font_override("font", UIThemeBuilder.get_bold_font())
	title_l.add_theme_font_size_override("font_size", 18)
	title_l.add_theme_color_override("font_color", UIThemeBuilder.COL_BRONZE_GOLD)
	vb.add_child(title_l)

	# Asset Switcher Row (0 PopupMenu, 100% compliant with T2-F15-05!)
	var sw_row: HBoxContainer = HBoxContainer.new()
	sw_row.add_theme_constant_override("separation", 6)
	vb.add_child(sw_row)

	var prev_a_btn: Button = Button.new()
	prev_a_btn.text = "◀ 上一项"
	prev_a_btn.pressed.connect(func() -> void: _switch_catalog_asset(-1))
	sw_row.add_child(prev_a_btn)

	_asset_title_lbl = Label.new()
	_asset_title_lbl.text = str(SHOWCASE_CATALOG[0][2])
	_asset_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_asset_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_asset_title_lbl.add_theme_font_size_override("font_size", 16)
	_asset_title_lbl.add_theme_color_override("font_color", Color(0.95, 0.88, 0.68))
	sw_row.add_child(_asset_title_lbl)

	var next_a_btn: Button = Button.new()
	next_a_btn.text = "下一项 ▶"
	next_a_btn.pressed.connect(func() -> void: _switch_catalog_asset(1))
	sw_row.add_child(next_a_btn)

	var hint_l: Label = Label.new()
	hint_l.text = "左键拖拽：360°旋转 · 滚轮：缩放 · Space：凝时 · 正式存档零读写"
	hint_l.add_theme_font_size_override("font_size", 15)
	hint_l.add_theme_color_override("font_color", Color(0.76, 0.80, 0.78))
	vb.add_child(hint_l)

	# 1. Camera Presets (① True 35-deg Ortho vs ② Half-body vs ③ Close-up vs ④ Side 90-deg)
	var cam_row: GridContainer = GridContainer.new()
	cam_row.columns = 2
	cam_row.add_theme_constant_override("h_separation", 5)
	cam_row.add_theme_constant_override("v_separation", 5)
	vb.add_child(cam_row)

	for cp_def: Array in [
		["game_35", "① 实机正交 35°"],
		["half_20", "② 半身 20°"],
		["closeup", "③ 眼手微距"],
		["side_90", "④ 侧视 90°"],
	]:
		var cp_id: String = str(cp_def[0])
		var cb: Button = Button.new()
		cb.text = str(cp_def[1])
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.pressed.connect(func() -> void: apply_camera_preset(cp_id, false))
		cam_row.add_child(cb)

	# 2. Base Actions + Turn Impulse Test
	var anim_row: GridContainer = GridContainer.new()
	anim_row.columns = 3
	anim_row.add_theme_constant_override("h_separation", 5)
	anim_row.add_theme_constant_override("v_separation", 5)
	vb.add_child(anim_row)
	for adef: Array in [
		["idle", "自然待机"],
		["walk", "青衫漫步"],
		["run", "疾行御风"],
		["slash", "青锋三连"],
		["cast_loop", "引诀施法"],
		["hit", "受击仰退"],
		["down", "力竭倒地"],
	]:
		var ks: String = str(adef[0])
		var ab: Button = Button.new()
		ab.text = str(adef[1])
		ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ab.pressed.connect(func() -> void: _set_anim_mode(ks))
		anim_row.add_child(ab)

	_sword_btn = Button.new()
	_sword_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sword_btn.pressed.connect(_toggle_unsheathed)
	anim_row.add_child(_sword_btn)

	var turn_btn: Button = Button.new()
	turn_btn.text = "急转 ±90° (验衣发)"
	turn_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	turn_btn.pressed.connect(func() -> void:
		_actor_yaw_target = wrapf(_actor_yaw_target + deg_to_rad(90.0), -PI, PI)
	)
	anim_row.add_child(turn_btn)

	# 2b. Dynamic SSOT Role Combat Clip Grid (TA-12 ⑤)
	_role_clip_hdr = Label.new()
	_role_clip_hdr.text = "当前角色全量招式库（SSOT · AnimClipTiming）："
	_role_clip_hdr.add_theme_font_size_override("font_size", 15)
	_role_clip_hdr.add_theme_color_override("font_color", Color(0.84, 0.90, 0.84))
	vb.add_child(_role_clip_hdr)

	_role_clip_scroll = ScrollContainer.new()
	_role_clip_scroll.custom_minimum_size = Vector2(0.0, 124.0)
	_role_clip_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(_role_clip_scroll)

	_role_clip_grid = GridContainer.new()
	_role_clip_grid.columns = 3
	_role_clip_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_role_clip_grid.add_theme_constant_override("h_separation", 4)
	_role_clip_grid.add_theme_constant_override("v_separation", 4)
	_role_clip_scroll.add_child(_role_clip_grid)

	# 3. Playback Speed (1.0x / 0.5x / 0.25x) + Pause + Single-Frame Step (-1f / +1f)
	var spd_row: HBoxContainer = HBoxContainer.new()
	spd_row.add_theme_constant_override("separation", 5)
	vb.add_child(spd_row)

	for sp_v: float in [1.0, 0.5, 0.25]:
		var sb_b: Button = Button.new()
		sb_b.text = ("%.2fx" % sp_v).replace(".00x", ".0x").replace("0x", "x") if sp_v == 0.5 else ("%.2fx" % sp_v).replace(".00x", ".0x")
		sb_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sv_cap: float = sp_v
		sb_b.pressed.connect(func() -> void:
			_playback_speed = sv_cap
			_refresh_toggle_labels()
		)
		spd_row.add_child(sb_b)
		_speed_btns[sp_v] = sb_b

	_pause_btn = Button.new()
	_pause_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_btn.pressed.connect(_toggle_pause)
	spd_row.add_child(_pause_btn)

	var step_back_b: Button = Button.new()
	step_back_b.text = "-1帧"
	step_back_b.pressed.connect(func() -> void:
		_paused = true
		var dt_f: float = (1.0 / 60.0) * _playback_speed
		_anim_clock = maxf(0.0, _anim_clock - dt_f)
		if _rig != null and _rig.draw_progress_u > 0.0001 and _rig.draw_progress_u < 0.9999:
			var rev_target: float = 0.0 if _unsheathed else 1.0
			_rig.draw_progress_u = move_toward(_rig.draw_progress_u, rev_target, dt_f / 0.72)
		_force_refresh_while_paused = true
		_refresh_toggle_labels()
	)
	spd_row.add_child(step_back_b)

	var step_fwd_b: Button = Button.new()
	step_fwd_b.text = "+1帧"
	step_fwd_b.pressed.connect(func() -> void:
		_paused = true
		_force_step_dt = (1.0 / 60.0) * _playback_speed
		_refresh_toggle_labels()
	)
	spd_row.add_child(step_fwd_b)

	# 4. Geometric Eyelid & Facial Morph Target Inspector (`Audit #2`)
	var expr_lbl: Label = Label.new()
	expr_lbl.text = "几何眼睑与表情形态键检验（支持 0° / 45° / 90° 侧颜核验）："
	expr_lbl.add_theme_font_size_override("font_size", 16)
	vb.add_child(expr_lbl)

	var expr_row: GridContainer = GridContainer.new()
	expr_row.columns = 3
	expr_row.add_theme_constant_override("h_separation", 5)
	expr_row.add_theme_constant_override("v_separation", 5)
	vb.add_child(expr_row)
	for edef: Array in [
		["auto", "自动眨眼"],
		["neutral", "全开 (0.0)"],
		["blink_half", "半闭 (0.5)"],
		["blink_closed", "全闭 (1.0)"],
		["smile", "温润浅笑"],
		["combat_focus", "凛剑蹙眉"],
	]:
		var ek: String = str(edef[0])
		var eb: Button = Button.new()
		eb.text = str(edef[1])
		eb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eb.pressed.connect(func() -> void:
			if _rig != null:
				_rig.expression_override = ek
			if _paused:
				_force_refresh_while_paused = true
			_refresh_toggle_labels()
		)
		expr_row.add_child(eb)

	# 5. Lighting Preset + Pose Filter A/B + Debug Gizmos + Gaze
	var util_grid: GridContainer = GridContainer.new()
	util_grid.columns = 2
	util_grid.add_theme_constant_override("h_separation", 5)
	util_grid.add_theme_constant_override("v_separation", 5)
	vb.add_child(util_grid)

	_light_btn = Button.new()
	_light_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_light_btn.pressed.connect(_cycle_lighting_preset)
	util_grid.add_child(_light_btn)

	_debug_btn = Button.new()
	_debug_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_debug_btn.pressed.connect(func() -> void:
		_show_debug_gizmos = not _show_debug_gizmos
		if _debug_root != null:
			_debug_root.visible = _show_debug_gizmos
		_refresh_toggle_labels()
	)
	util_grid.add_child(_debug_btn)

	_filter_btn = Button.new()
	_filter_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_filter_btn.pressed.connect(func() -> void:
		if _rig != null:
			_rig.enable_pose_smoothing_filter = not _rig.enable_pose_smoothing_filter
		_refresh_toggle_labels()
	)
	util_grid.add_child(_filter_btn)

	_gaze_btn = Button.new()
	_gaze_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gaze_btn.pressed.connect(_toggle_gaze)
	util_grid.add_child(_gaze_btn)

	# 6. Sun azimuth slider
	var sun_row: HBoxContainer = HBoxContainer.new()
	sun_row.add_theme_constant_override("separation", 8)
	vb.add_child(sun_row)
	var sun_lbl: Label = Label.new()
	sun_lbl.text = "主光水平角："
	sun_lbl.add_theme_font_size_override("font_size", 16)
	sun_row.add_child(sun_lbl)

	var sun_slider: HSlider = HSlider.new()
	sun_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sun_slider.min_value = -180.0
	sun_slider.max_value = 180.0
	sun_slider.step = 1.0
	sun_slider.value = _sun_yaw_deg
	sun_slider.value_changed.connect(func(v: float) -> void:
		_sun_yaw_deg = v
		_apply_sun_direction()
	)
	sun_row.add_child(sun_slider)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 16)
	_status_lbl.add_theme_color_override("font_color", Color(0.68, 0.88, 0.80))
	vb.add_child(_status_lbl)

	_telemetry_lbl = Label.new()
	_telemetry_lbl.add_theme_font_size_override("font_size", 16)
	_telemetry_lbl.add_theme_color_override("font_color", Color(0.92, 0.84, 0.58))
	vb.add_child(_telemetry_lbl)

	_refresh_toggle_labels()


func _apply_lighting_preset(preset: String) -> void:
	_lighting_preset = preset
	if _world_env == null or _sun_light == null or _bounce_light == null:
		return
	var env: Environment = _world_env.environment
	if preset == "tingyu_town":
		env.background_color = Color(0.75, 0.77, 0.71)
		env.ambient_light_color = Color(0.38, 0.54, 0.68)
		env.ambient_light_energy = 0.22
		_sun_light.light_color = Color(1.0, 0.93, 0.80)
		_sun_light.light_energy = 1.32
		_bounce_light.light_color = Color(0.80, 0.67, 0.50)
		_bounce_light.light_energy = 0.22
		if _cave_lantern != null:
			_cave_lantern.visible = false
	elif preset == "cangmu_cave":
		env.background_color = Color(0.08, 0.10, 0.09)
		env.ambient_light_color = Color(0.32, 0.44, 0.48)
		env.ambient_light_energy = 0.17
		_sun_light.light_color = Color(0.92, 0.86, 0.74)
		_sun_light.light_energy = 0.68
		_bounce_light.light_color = Color(0.62, 0.52, 0.39)
		_bounce_light.light_energy = 0.16
		if _cave_lantern != null:
			_cave_lantern.visible = true
	else:
		# Neutral Gray Studio (`Audit #7`: zero color bias for skin/hair/cloth/weapon calibration!)
		env.background_color = Color(0.48, 0.49, 0.50)
		env.ambient_light_color = Color(0.72, 0.74, 0.76)
		env.ambient_light_energy = 0.22
		_sun_light.light_color = Color(0.99, 0.98, 0.96)
		_sun_light.light_energy = 1.24
		_bounce_light.light_color = Color(0.74, 0.73, 0.72)
		_bounce_light.light_energy = 0.20
		if _cave_lantern != null:
			_cave_lantern.visible = false
	_refresh_toggle_labels()


func _cycle_lighting_preset() -> void:
	if _lighting_preset == "neutral":
		_apply_lighting_preset("tingyu_town")
	elif _lighting_preset == "tingyu_town":
		_apply_lighting_preset("cangmu_cave")
	else:
		_apply_lighting_preset("neutral")


func _switch_catalog_asset(delta_idx: int) -> void:
	var total: int = SHOWCASE_CATALOG.size()
	if total <= 0:
		return
	_catalog_idx = posmod(_catalog_idx + delta_idx, total)
	_spawn_catalog_entry(_catalog_idx)


func select_catalog_asset_by_key(target_key: String) -> bool:
	for i: int in range(SHOWCASE_CATALOG.size()):
		if str(SHOWCASE_CATALOG[i][1]) == target_key:
			_catalog_idx = i
			_spawn_catalog_entry(i)
			return true
	return false


func _spawn_catalog_entry(idx: int) -> void:
	if _world_3d == null or idx < 0 or idx >= SHOWCASE_CATALOG.size():
		return
	if _rig != null and is_instance_valid(_rig):
		_rig.free()
	_rig = null
	if _quad_rig != null and is_instance_valid(_quad_rig):
		_quad_rig.free()
	_quad_rig = null
	if _static_prop != null and is_instance_valid(_static_prop):
		_static_prop.free()
	_static_prop = null
	_tip_history.clear()
	if _trail_imesh != null:
		_trail_imesh.clear_surfaces()

	var entry: Array = SHOWCASE_CATALOG[idx]
	var kind: String = str(entry[0])
	var key: String = str(entry[1])
	var label_txt: String = str(entry[2])
	var def_dist: float = float(entry[3])
	var def_ty: float = float(entry[4])

	if _asset_title_lbl != null:
		_asset_title_lbl.text = label_txt

	_actor_yaw_target = 0.0
	_actor_yaw_cur = 0.0
	_anim_clock = 0.0
	_use_ortho_game_cam = false
	_cam_orbit_yaw_deg = 18.0
	_cam_orbit_pitch_deg = 14.0 if kind.begins_with("static") else 8.0
	_cam_dist = def_dist
	_cam_target_y = def_ty

	var ped_scale: float = 1.0
	if key.begins_with("arch_"):
		ped_scale = 5.4
	elif key == "boss_mist_wolf_king" or key.begins_with("prop_spirit") or key.begins_with("prop_alchemy"):
		ped_scale = 2.4
	if _pedestal_mi != null:
		_pedestal_mi.scale = Vector3(ped_scale, 1.0, ped_scale)

	if kind == "humanoid":
		_rig = TripoCharacterRigMod.new()
		_world_3d.add_child(_rig)
		var rig_key: String = "gu_changqing" if key == "gu_changqing_jade" else key
		_rig.setup_humanoid(rig_key)
		if key == "gu_changqing_jade":
			_rig.set_jade_box_visible(true)
			_cam_orbit_yaw_deg = 152.0
			_rig.force_unsheathed_override = 1 if _unsheathed else 0
		elif key == "gu_changqing":
			_rig.set_jade_box_visible(false)
			_rig.force_unsheathed_override = 1 if _unsheathed else 0
		else:
			if key == "shen_qinghe":
				_cam_orbit_yaw_deg = 32.0
			_unsheathed = (_rig.weapon_mesh_node != null)
			_rig.force_unsheathed_override = 1 if _unsheathed else 0
	elif kind == "quadruped":
		_quad_rig = TripoQuadrupedRigMod.new()
		_world_3d.add_child(_quad_rig)
		_quad_rig.setup_quadruped(key)
	else:
		_static_prop = TripoWorldLoaderMod.new()
		_world_3d.add_child(_static_prop)
		var opts: Dictionary = {"cast_shadow": true}
		if key == "prop_spirit_stele":
			opts["emissive_tint"] = Color(0.28, 0.72, 0.62)
			opts["emissive_strength"] = 0.16
		elif key == "prop_alchemy_cauldron":
			opts["emissive_tint"] = Color(0.92, 0.48, 0.22)
			opts["emissive_strength"] = 0.14
		_static_prop.setup_static_asset(key, opts)
		if kind == "static_center":
			_static_prop.position = Vector3(0.0, 0.48, 0.0)
		elif kind == "static_weapon":
			_static_prop.position = Vector3(0.0, 0.52, 0.0)
			_static_prop.rotation_degrees = Vector3(-28.0, 35.0, 0.0)

	if _debug_root != null:
		_debug_root.visible = _show_debug_gizmos and (_rig != null)
	_rebuild_role_clip_buttons()
	_force_refresh_while_paused = true
	_refresh_toggle_labels()
	if _timeline_bar != null:
		_timeline_bar.queue_redraw()


func _get_active_rig_key() -> String:
	if _catalog_idx < 0 or _catalog_idx >= SHOWCASE_CATALOG.size():
		return "gu_changqing"
	var key: String = str(SHOWCASE_CATALOG[_catalog_idx][1])
	if key == "gu_changqing_jade":
		return "gu_changqing"
	return key


func _is_looping_state(st: String) -> bool:
	return st in ["idle", "idle_combat", "walk", "walk_combat", "run", "run_combat", "cast_loop", "stagger", "down"]


func _rebuild_role_clip_buttons() -> void:
	if _role_clip_grid == null:
		return
	for ch: Node in _role_clip_grid.get_children():
		ch.queue_free()
	var is_actor: bool = (_rig != null or _quad_rig != null)
	if _role_clip_hdr != null:
		_role_clip_hdr.visible = is_actor
	if _role_clip_scroll != null:
		_role_clip_scroll.visible = is_actor
	if not is_actor:
		return
	var rig_key: String = _get_active_rig_key()
	var states: Array[String] = AnimClipTiming.list_role_states(rig_key)
	for st: String in states:
		var st_btn: String = st
		var btn_lbl: String = str(ANIM_STATE_LABELS.get(st, st))
		if st == "combo_1":
			st_btn = "attack_1"; btn_lbl = "平A一式"
		elif st == "combo_2":
			st_btn = "attack_2"; btn_lbl = "平A二式"
		elif st == "combo_3":
			st_btn = "attack_3"; btn_lbl = "平A三式"
		var b: Button = Button.new()
		b.text = btn_lbl
		b.tooltip_text = "%s (%s)" % [btn_lbl, st_btn]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 14)
		var st_cap: String = st_btn
		b.pressed.connect(func() -> void: _set_anim_mode(st_cap))
		_role_clip_grid.add_child(b)


func apply_camera_preset(preset_id: String, snap_immediately: bool = false) -> void:
	var def_dist: float = 2.35
	var def_ty: float = 1.18
	var key: String = _get_active_rig_key()
	if _catalog_idx >= 0 and _catalog_idx < SHOWCASE_CATALOG.size():
		def_dist = float(SHOWCASE_CATALOG[_catalog_idx][3])
		def_ty = float(SHOWCASE_CATALOG[_catalog_idx][4])

	if preset_id == "game_35":
		_use_ortho_game_cam = true
		_ortho_size_m = 11.2
		_cam_orbit_yaw_deg = 0.0
		_cam_orbit_pitch_deg = 35.0
		_cam_dist = 18.0
		_cam_target_y = 0.92
		_active_cam_preset_label = "实机正交 35°"
	elif preset_id == "studio_35":
		_use_ortho_game_cam = true
		if key == "boss_mist_wolf_king":
			_ortho_size_m = 5.4
			_cam_target_y = 0.80
		elif key == "enemy_wood_golem":
			_ortho_size_m = 4.6
			_cam_target_y = 0.94
		else:
			_ortho_size_m = 3.65
			_cam_target_y = 0.74
		_cam_orbit_yaw_deg = 22.0
		_cam_orbit_pitch_deg = 35.0
		_cam_dist = 18.0
		_active_cam_preset_label = "正交 35° 近景"
	elif preset_id == "side_90":
		_use_ortho_game_cam = false
		_cam_orbit_yaw_deg = 90.0
		_cam_orbit_pitch_deg = 6.0
		if key == "boss_mist_wolf_king":
			_cam_dist = 6.8
			_cam_target_y = 0.88
		elif key == "enemy_wood_golem":
			_cam_dist = 5.4
			_cam_target_y = 0.95
		else:
			_cam_dist = maxf(4.35, def_dist * 1.78)
			_cam_target_y = 0.74
		_active_cam_preset_label = "侧视 90°"
	elif preset_id == "three_quarter":
		_use_ortho_game_cam = false
		_cam_orbit_yaw_deg = 34.0
		_cam_orbit_pitch_deg = 12.0
		if key == "boss_mist_wolf_king":
			_cam_dist = 6.3
			_cam_target_y = 0.88
		elif key == "enemy_wood_golem":
			_cam_dist = 5.2
			_cam_target_y = 0.95
		else:
			_cam_dist = maxf(4.25, def_dist * 1.72)
			_cam_target_y = 0.74
		_active_cam_preset_label = "三四侧 34°"
	elif preset_id == "closeup":
		_use_ortho_game_cam = false
		_cam_orbit_yaw_deg = 8.0
		_cam_orbit_pitch_deg = 3.0
		_cam_dist = 0.78
		_cam_target_y = 1.58
		_active_cam_preset_label = "眼手微距"
	else:
		_use_ortho_game_cam = false
		_cam_orbit_yaw_deg = 18.0
		_cam_orbit_pitch_deg = 8.0
		_cam_dist = def_dist
		_cam_target_y = def_ty
		_active_cam_preset_label = "半身 20°"

	if snap_immediately:
		_cur_cam_yaw_deg = _cam_orbit_yaw_deg
		_cur_cam_pitch_deg = _cam_orbit_pitch_deg
		_cur_cam_dist = _cam_dist
		_cur_cam_target_y = _cam_target_y
		_apply_camera_transform()
	if _timeline_bar != null:
		_timeline_bar.queue_redraw()


func _build_timeline_bar() -> void:
	_timeline_bar = Control.new()
	_timeline_bar.name = "CombatTimelineBar"
	_timeline_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timeline_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_timeline_bar.offset_left = 568.0
	_timeline_bar.offset_right = -32.0
	_timeline_bar.offset_top = -86.0
	_timeline_bar.offset_bottom = -16.0
	_timeline_bar.draw.connect(_draw_timeline_bar)
	add_child(_timeline_bar)


func _draw_timeline_bar() -> void:
	if _timeline_bar == null or not _timeline_bar.visible:
		return
	if _rig == null and _quad_rig == null:
		return
	var sz: Vector2 = _timeline_bar.size
	if sz.x < 240.0 or sz.y < 40.0:
		return
	var f_body: Font = UIThemeBuilder.get_regular_font()
	var f_bold: Font = UIThemeBuilder.get_bold_font()
	var rect_bg := Rect2(Vector2.ZERO, sz)
	_timeline_bar.draw_rect(rect_bg, Color(0.08, 0.09, 0.10, 0.88), true)
	_timeline_bar.draw_rect(rect_bg, Color(0.68, 0.56, 0.34, 0.82), false, 1.5)

	var rig_key: String = _get_active_rig_key()
	var eff_state: String = _anim_mode
	var eff_combo: int = _capture_combo_idx if _capture_manual_clock else 1
	if _anim_mode == "slash" and _rig != null and _rig.is_gu_hero:
		eff_state = "attack_1"
	var role_title: String = str(SHOWCASE_CATALOG[_catalog_idx][2]).split("（")[0]
	var state_cn: String = str(ANIM_STATE_LABELS.get(_anim_mode, _anim_mode))
	var delays: Array[float] = []
	var contact_us: Array[float] = []
	if AnimClipTiming.has_role_action_timing(rig_key, eff_state, eff_combo):
		delays = AnimClipTiming.get_hit_delays_sec(rig_key, eff_state, eff_combo)
		contact_us = AnimClipTiming.get_contact_events_u(rig_key, eff_state, eff_combo)
	var delay_parts: PackedStringArray = PackedStringArray()
	for dl: float in delays:
		if dl > 0.0005:
			delay_parts.append("%dms" % int(round(dl * 1000.0)))
	var delay_str: String = " / ".join(delay_parts) if not delay_parts.is_empty() else "—"

	var hdr_txt: String = "%s · %s (%s)  |  打击帧: %s  |  %.2fx  |  %s" % [
		role_title, state_cn, _anim_mode, delay_str, _playback_speed, _active_cam_preset_label
	]
	_timeline_bar.draw_string(f_bold, Vector2(16.0, 23.0), hdr_txt, HORIZONTAL_ALIGNMENT_LEFT, sz.x - 320.0, 15, Color(0.95, 0.88, 0.68))

	# Right-side Foot-Lock / Quadruped Root-Lift Badges
	var badge_y: float = 8.0
	var badge_h: float = 22.0
	if _rig != null:
		var fl_on: bool = _rig.left_foot_locked
		var fr_on: bool = _rig.right_foot_locked
		var r_rect := Rect2(sz.x - 134.0, badge_y, 118.0, badge_h)
		var l_rect := Rect2(sz.x - 260.0, badge_y, 118.0, badge_h)
		_timeline_bar.draw_rect(l_rect, Color(0.14, 0.44, 0.30, 0.92) if fl_on else Color(0.56, 0.36, 0.12, 0.92), true)
		_timeline_bar.draw_rect(l_rect, Color(0.42, 0.92, 0.62) if fl_on else Color(0.98, 0.72, 0.30), false, 1.0)
		_timeline_bar.draw_string(f_body, l_rect.position + Vector2(8.0, 16.0), "左足: LOCKED" if fl_on else "左足: STEP", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.96, 0.98, 0.96))

		_timeline_bar.draw_rect(r_rect, Color(0.14, 0.44, 0.30, 0.92) if fr_on else Color(0.56, 0.36, 0.12, 0.92), true)
		_timeline_bar.draw_rect(r_rect, Color(0.42, 0.92, 0.62) if fr_on else Color(0.98, 0.72, 0.30), false, 1.0)
		_timeline_bar.draw_string(f_body, r_rect.position + Vector2(8.0, 16.0), "右足: LOCKED" if fr_on else "右足: STEP", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.96, 0.98, 0.96))
	elif _quad_rig != null:
		var lift_pct: float = _quad_rig.get_current_root_lift_ratio() * 100.0
		var run_b: bool = _quad_rig.is_using_run_loop_base()
		var q_rect := Rect2(sz.x - 292.0, badge_y, 276.0, badge_h)
		_timeline_bar.draw_rect(q_rect, Color(0.18, 0.32, 0.36, 0.92), true)
		_timeline_bar.draw_rect(q_rect, Color(0.76, 0.66, 0.40), false, 1.0)
		_timeline_bar.draw_string(
			f_body,
			q_rect.position + Vector2(8.0, 16.0),
			"根骨抬升: %+.0f%% hip_h | 基准:%s" % [lift_pct, "run" if run_b else "idle"],
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			13,
			Color(0.95, 0.93, 0.85)
		)

	# Timeline progress track + contact_u ticks
	var tr_x0: float = 16.0
	var tr_x1: float = sz.x - 185.0
	var tr_w: float = maxf(120.0, tr_x1 - tr_x0)
	var tr_y: float = 44.0
	var tr_h: float = 12.0
	var u_cur: float = clampf(_last_step_u, 0.0, 1.0)

	_timeline_bar.draw_rect(Rect2(tr_x0, tr_y, tr_w, tr_h), Color(0.18, 0.21, 0.22, 1.0), true)
	_timeline_bar.draw_rect(Rect2(tr_x0, tr_y, tr_w * u_cur, tr_h), Color(0.24, 0.64, 0.56, 0.95), true)
	_timeline_bar.draw_rect(Rect2(tr_x0, tr_y, tr_w, tr_h), Color(0.45, 0.48, 0.46, 0.75), false, 1.0)

	var near_contact: bool = false
	for cu: float in contact_us:
		if cu <= 0.001 or cu >= 0.999:
			continue
		var cx: float = tr_x0 + tr_w * clampf(cu, 0.0, 1.0)
		var active_c: bool = absf(u_cur - cu) <= 0.045
		if active_c:
			near_contact = true
		var tick_col: Color = Color(1.0, 0.92, 0.36) if active_c else Color(0.90, 0.36, 0.26)
		_timeline_bar.draw_line(Vector2(cx, tr_y - 6.0), Vector2(cx, tr_y + tr_h + 6.0), tick_col, 3.0 if active_c else 2.2)
		var dia: PackedVector2Array = PackedVector2Array([
			Vector2(cx, tr_y - 10.0), Vector2(cx + 5.0, tr_y - 5.0),
			Vector2(cx, tr_y), Vector2(cx - 5.0, tr_y - 5.0),
		])
		_timeline_bar.draw_colored_polygon(dia, tick_col)

	# Playhead cursor
	var px: float = tr_x0 + tr_w * u_cur
	_timeline_bar.draw_line(Vector2(px, tr_y - 4.0), Vector2(px, tr_y + tr_h + 4.0), Color(0.98, 0.96, 0.90), 2.5)

	var time_s: String = "u=%.2f  %.2f/%.2fs" % [u_cur, _last_step_t, _last_step_dur]
	if near_contact:
		time_s = "★ HIT  " + time_s
	_timeline_bar.draw_string(
		f_bold if near_contact else f_body,
		Vector2(tr_x1 + 10.0, tr_y + 11.0),
		time_s,
		HORIZONTAL_ALIGNMENT_LEFT,
		172.0,
		13,
		Color(1.0, 0.90, 0.36) if near_contact else Color(0.84, 0.88, 0.86)
	)


func set_review_capture_mode(hide_panel: bool, show_timeline: bool, cam_preset: String = "studio_35", show_gizmos: bool = true) -> void:
	if _control_panel != null:
		_control_panel.visible = not hide_panel
	_show_debug_gizmos = show_gizmos
	if _debug_root != null:
		_debug_root.visible = _show_debug_gizmos and (_rig != null)
	if _timeline_bar != null:
		_timeline_bar.visible = show_timeline
		_timeline_bar.offset_left = 72.0 if hide_panel else 568.0
		_timeline_bar.offset_right = -72.0 if hide_panel else -32.0
		_timeline_bar.queue_redraw()
	apply_camera_preset(cam_preset, true)


func select_role_and_clip(asset_key: String, anim_state: String, playback_speed: float = 0.25, unsheathed: bool = true, combo_idx: int = 1) -> Dictionary:
	if _get_active_rig_key() != asset_key and str(SHOWCASE_CATALOG[_catalog_idx][1]) != asset_key:
		select_catalog_asset_by_key(asset_key)
	_playback_speed = playback_speed
	_capture_combo_idx = combo_idx
	_unsheathed = unsheathed
	if _rig != null:
		_rig.force_unsheathed_override = 1 if _unsheathed else 0
		_rig.draw_progress_u = 1.0 if _unsheathed else 0.0
	_set_anim_mode(anim_state)
	var rig_key: String = _get_active_rig_key()
	var spec: Dictionary = {}
	if AnimClipTiming.has_role_action_timing(rig_key, anim_state, combo_idx):
		spec = AnimClipTiming.get_role_action_timing(rig_key, anim_state, combo_idx)
	_last_step_dur = maxf(0.20, float(spec.get("visual_duration", 0.80)))
	_last_step_t = 0.0
	_last_step_u = 0.0
	if _timeline_bar != null:
		_timeline_bar.queue_redraw()
	return spec


func step_capture_frame(clip_time_sec: float, step_dt: float, combo_idx: int = 1) -> void:
	_capture_manual_clock = true
	_capture_combo_idx = combo_idx
	_paused = true
	_anim_clock = maxf(0.0, clip_time_sec)
	var rig_key: String = _get_active_rig_key()
	var vdur: float = 0.80
	if AnimClipTiming.has_role_action_timing(rig_key, _anim_mode, combo_idx):
		vdur = maxf(0.18, AnimClipTiming.get_visual_duration(rig_key, _anim_mode, combo_idx))
	_last_step_dur = vdur
	_last_step_t = clampf(clip_time_sec, 0.0, vdur)
	_last_step_u = clampf(_last_step_t / vdur, 0.0, 1.0)
	_apply_camera_transform()
	if _rig != null:
		_rig.rotation.y = _actor_yaw_cur
		_rig.step_rig(_anim_mode, _anim_clock, maxf(0.0001, step_dt), combo_idx, 0.0, _actor_alpha_val, 0.0, _actor_yaw_cur)
	elif _quad_rig != null:
		_quad_rig.rotation.y = _actor_yaw_cur
		_quad_rig.step_rig(_anim_mode, _anim_clock, maxf(0.0001, step_dt), combo_idx, 0.0, _actor_alpha_val, 0.0)
	_update_debug_gizmos_and_hud(maxf(0.0001, step_dt), maxf(0.0001, step_dt))
	if _timeline_bar != null:
		_timeline_bar.queue_redraw()


func _set_anim_mode(m: String) -> void:
	_anim_mode = m
	_anim_clock = 0.0
	_tip_history.clear()
	var is_combat_clip: bool = not (m in ["idle", "walk", "run", "down"])
	if is_combat_clip and not _unsheathed:
		if _rig != null and _rig.weapon_mesh_node != null:
			_unsheathed = true
			_rig.force_unsheathed_override = 1
	if _paused:
		_force_refresh_while_paused = true
	_refresh_toggle_labels()
	if _timeline_bar != null:
		_timeline_bar.queue_redraw()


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
		_sword_btn.text = "收剑入鞘" if _unsheathed else "拔剑出鞘"
	if _pause_btn != null:
		_pause_btn.text = "继续" if _paused else "凝时"
	if _gaze_btn != null:
		_gaze_btn.text = "眼球+头颈注视：开" if _gaze_cam else "眼球+头颈注视：关"
	if _debug_btn != null:
		_debug_btn.text = "调试层(足/心/剑)：开" if _show_debug_gizmos else "调试层(足/心/剑)：关"
	if _filter_btn != null:
		var filt_on: bool = (_rig != null and _rig.enable_pose_smoothing_filter)
		_filter_btn.text = "平滑：常驻开启(对照)" if filt_on else "平滑：仅切换窗口(默认)"
	if _light_btn != null:
		var l_map: Dictionary = {"neutral": "光效：中性灰棚", "tingyu_town": "光效：听雨镇", "cangmu_cave": "光效：苍木古窟"}
		_light_btn.text = str(l_map.get(_lighting_preset, "光效：中性灰棚"))


func _apply_camera_transform() -> void:
	if _cam == null:
		return
	if _use_ortho_game_cam:
		_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_cam.size = _ortho_size_m
	else:
		_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		_cam.fov = 28.0

	var yaw_r: float = deg_to_rad(_cur_cam_yaw_deg)
	var pitch_r: float = deg_to_rad(_cur_cam_pitch_deg)
	var tgt: Vector3 = Vector3(0.0, _cur_cam_target_y, 0.0)
	var eff_d: float = 24.0 if _use_ortho_game_cam else _cur_cam_dist
	var offset: Vector3 = Vector3(
		sin(yaw_r) * cos(pitch_r),
		sin(pitch_r),
		cos(yaw_r) * cos(pitch_r)
	) * eff_d
	_cam.look_at_from_position(tgt + offset, tgt, Vector3.UP)


func _apply_sun_direction() -> void:
	if _sun_light != null:
		_sun_light.rotation_degrees = Vector3(-42.0, _sun_yaw_deg, 0.0)
	if _bounce_light != null:
		_bounce_light.rotation_degrees = Vector3(50.0, wrapf(_sun_yaw_deg + 180.0, -180.0, 180.0), 0.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if _use_ortho_game_cam:
				_ortho_size_m = clampf(_ortho_size_m * 0.90, 2.4, 22.0)
			else:
				_cam_dist = clampf(_cam_dist * 0.90, 0.50, 18.0)
				if _rig != null:
					_cam_target_y = lerpf(1.59, 0.95, clampf((_cam_dist - 0.78) / 4.2, 0.0, 1.0))
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if _use_ortho_game_cam:
				_ortho_size_m = clampf(_ortho_size_m * 1.11, 2.4, 22.0)
			else:
				_cam_dist = clampf(_cam_dist * 1.11, 0.50, 18.0)
				if _rig != null:
					_cam_target_y = lerpf(1.59, 0.95, clampf((_cam_dist - 0.78) / 4.2, 0.0, 1.0))
	elif event is InputEventMouseMotion and _dragging:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_cam_orbit_yaw_deg = wrapf(_cam_orbit_yaw_deg - mm.relative.x * 0.35, -180.0, 180.0)
		_cam_orbit_pitch_deg = clampf(_cam_orbit_pitch_deg + mm.relative.y * 0.25, -8.0, 62.0)


func _process(delta: float) -> void:
	if _capture_manual_clock:
		return
	var cam_alpha: float = 1.0 - exp(-delta * 14.0)
	var dyaw_cam: float = wrapf(_cam_orbit_yaw_deg - _cur_cam_yaw_deg, -180.0, 180.0)
	_cur_cam_yaw_deg = wrapf(_cur_cam_yaw_deg + dyaw_cam * cam_alpha, -180.0, 180.0)
	_cur_cam_pitch_deg = lerpf(_cur_cam_pitch_deg, _cam_orbit_pitch_deg, cam_alpha)
	_cur_cam_dist = lerpf(_cur_cam_dist, _cam_dist, cam_alpha)
	_cur_cam_target_y = lerpf(_cur_cam_target_y, _cam_target_y, cam_alpha)
	_apply_camera_transform()

	var combat_dt: float = 0.0
	if _force_step_dt > 0.0:
		combat_dt = _force_step_dt
		_force_step_dt = 0.0
	elif not _paused:
		combat_dt = delta * _playback_speed

	if combat_dt > 0.0:
		var dy_a: float = wrapf(_actor_yaw_target - _actor_yaw_cur, -PI, PI)
		_actor_yaw_cur = wrapf(_actor_yaw_cur + dy_a * minf(1.0, combat_dt * 12.0), -PI, PI)

	_anim_clock += combat_dt

	if _contact_shadow_mat != null:
		_contact_shadow_mat.set_shader_parameter("roof_alpha", _actor_alpha_val)
	if _contact_shadow_mi != null and is_instance_valid(_contact_shadow_mi):
		_contact_shadow_mi.visible = (_actor_alpha_val > 0.001)

	var rig_key: String = _get_active_rig_key()
	if _rig != null:
		_rig.rotation.y = _actor_yaw_cur
		_rig.has_gaze_target = _gaze_cam and (_cam != null)
		if _cam != null:
			_rig.gaze_target_world = _cam.global_position
		var step_mode: String = _anim_mode
		var step_clk: float = _anim_clock
		var step_combo: int = 1
		if _anim_mode == "slash" and _rig.is_gu_hero:
			# 1:1 parity with live combat combo sequence via shared AnimClipTiming table (TA-09 / C12)
			var d1: float = float(AnimClipTiming.get_gu_combo(1).get("visual_duration", 0.75))
			var d2: float = float(AnimClipTiming.get_gu_combo(2).get("visual_duration", 0.66))
			var d3: float = float(AnimClipTiming.get_gu_combo(3).get("visual_duration", 1.00))
			var tot_d: float = d1 + d2 + d3
			var cyc_t: float = fposmod(_anim_clock, tot_d)
			if cyc_t < d1:
				step_mode = "attack_1"; step_clk = cyc_t; step_combo = 1; _last_step_dur = d1
			elif cyc_t < d1 + d2:
				step_mode = "attack_2"; step_clk = cyc_t - d1; step_combo = 2; _last_step_dur = d2
			else:
				step_mode = "attack_1"; step_clk = cyc_t - d1 - d2; step_combo = 3; _last_step_dur = d3
			_last_step_t = step_clk
			_last_step_u = clampf(step_clk / maxf(0.1, _last_step_dur), 0.0, 1.0)
		else:
			var vdur_h: float = 1.0
			if AnimClipTiming.has_role_action_timing(rig_key, _anim_mode, 1):
				vdur_h = maxf(0.20, AnimClipTiming.get_visual_duration(rig_key, _anim_mode, 1))
			_last_step_dur = vdur_h
			if not _is_looping_state(_anim_mode):
				var cyc_h: float = fposmod(_anim_clock, vdur_h + 0.35)
				step_clk = minf(cyc_h, vdur_h)
				_last_step_t = step_clk
				_last_step_u = clampf(step_clk / vdur_h, 0.0, 1.0)
			else:
				step_clk = _anim_clock
				_last_step_t = fposmod(_anim_clock, vdur_h)
				_last_step_u = clampf(_last_step_t / vdur_h, 0.0, 1.0)
		if _force_refresh_while_paused:
			_rig.force_instant_pose = false
			_rig.step_rig(step_mode, step_clk, 0.0001, step_combo, 0.0, _actor_alpha_val, 0.0, _actor_yaw_cur)
			_force_refresh_while_paused = false
		else:
			_rig.step_rig(step_mode, step_clk, combat_dt, step_combo, 0.0, _actor_alpha_val, 0.0, _actor_yaw_cur)
	elif _quad_rig != null:
		_quad_rig.rotation.y = _actor_yaw_cur
		var step_dt: float = 0.0001 if _force_refresh_while_paused else combat_dt
		_force_refresh_while_paused = false
		var vdur_q: float = 1.0
		if AnimClipTiming.has_role_action_timing(rig_key, _anim_mode, 1):
			vdur_q = maxf(0.20, AnimClipTiming.get_visual_duration(rig_key, _anim_mode, 1))
		var q_clk: float = _anim_clock
		if not _is_looping_state(_anim_mode):
			var cyc_q: float = fposmod(_anim_clock, vdur_q + 0.35)
			q_clk = minf(cyc_q, vdur_q)
			_last_step_t = q_clk
			_last_step_u = clampf(q_clk / vdur_q, 0.0, 1.0)
		else:
			_last_step_t = fposmod(_anim_clock, vdur_q)
			_last_step_u = clampf(_last_step_t / vdur_q, 0.0, 1.0)
		_last_step_dur = vdur_q
		var q_combo: int = (int(floor(_anim_clock / 0.45)) % 2) + 1
		_quad_rig.step_rig(_anim_mode, q_clk, step_dt, q_combo, 0.0, _actor_alpha_val, 0.0)
	elif _static_prop != null:
		_static_prop.rotation.y = _actor_yaw_cur
		_force_refresh_while_paused = false
		var want_lod: int = 1 if (_use_ortho_game_cam or _cur_cam_dist > 13.5) else 0
		_static_prop.set_lod_level(want_lod)
		_static_prop.set_actor_tint(0.0, _actor_alpha_val)

	_update_debug_gizmos_and_hud(combat_dt, delta)
	if _timeline_bar != null:
		_timeline_bar.queue_redraw()


func _update_debug_gizmos_and_hud(combat_dt: float, raw_delta: float) -> void:
	var frame_idx: int = int(round(_anim_clock * 60.0))
	var proj_s: String = ("正交35°(%.1fm)" % _ortho_size_m) if _use_ortho_game_cam else ("透视(%.2fm)" % _cur_cam_dist)

	if _rig != null:
		if _debug_root != null:
			_debug_root.visible = _show_debug_gizmos
		if _show_debug_gizmos and _debug_root != null:
			_foot_l_marker.global_position = _rig.left_foot_contact_world
			_foot_l_marker.material_override = _mat_locked if _rig.left_foot_locked else _mat_stepping
			_foot_r_marker.global_position = _rig.right_foot_contact_world
			_foot_r_marker.material_override = _mat_locked if _rig.right_foot_locked else _mat_stepping
			_com_disc.global_position = _rig.pelvis_com_ground_world

			if combat_dt > 0.0 and _rig.draw_progress_u >= 0.34:
				_tip_history.append(_rig.sword_tip_world)
				if _tip_history.size() > 54:
					_tip_history.pop_front()
			elif _rig.draw_progress_u < 0.34:
				_tip_history.clear()

			_trail_imesh.clear_surfaces()
			if _tip_history.size() >= 2:
				_trail_imesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
				var n_pts: int = _tip_history.size()
				for i: int in range(n_pts):
					var age_f: float = float(i) / float(maxi(1, n_pts - 1))
					var spd_m: float = 0.0
					if i > 0:
						spd_m = _tip_history[i].distance_to(_tip_history[i - 1]) * 60.0
					var c_tr: Color = Color(0.25, 0.78, 0.88).lerp(Color(1.0, 0.88, 0.35), clampf(spd_m / 6.5, 0.0, 1.0)) * age_f
					_trail_imesh.surface_set_color(c_tr)
					_trail_imesh.surface_add_vertex(_tip_history[i])
				_trail_imesh.surface_end()

			_trail_imesh.surface_begin(Mesh.PRIMITIVE_LINES)
			_trail_imesh.surface_set_color(Color(0.98, 0.84, 0.26, 0.85))
			_trail_imesh.surface_add_vertex(_rig.pelvis_com_ground_world)
			_trail_imesh.surface_add_vertex(_rig.pelvis_com_ground_world + Vector3(0.0, 0.88, 0.0))
			_trail_imesh.surface_end()

		if _status_lbl != null:
			_status_lbl.text = "动作：%s (帧 #%d, %.2fx) | 拔剑 u=%.2f | %s" % [
				_anim_mode, frame_idx, _playback_speed, _rig.draw_progress_u, proj_s
			]
		if _telemetry_lbl != null:
			var fl_s: String = "锁" if _rig.left_foot_locked else "步"
			var fr_s: String = "锁" if _rig.right_foot_locked else "步"
			_telemetry_lbl.text = "LOD%d (%d tris) | 足接触[左:%s 右:%s] | 表情:%s | 帧耗时:%.2fms" % [
				_rig.active_lod_level, _rig.active_triangle_count, fl_s, fr_s, _rig.expression_override, raw_delta * 1000.0
			]
	elif _quad_rig != null:
		if _debug_root != null:
			_debug_root.visible = false
		if _status_lbl != null:
			_status_lbl.text = "四足动作：%s (帧 #%d, %.2fx) | 朝向 +Z 校准 | %s" % [
				_anim_mode, frame_idx, _playback_speed, proj_s
			]
		if _telemetry_lbl != null:
			var q_bones: int = _quad_rig.skeleton.get_bone_count() if _quad_rig.skeleton != null else 0
			_telemetry_lbl.text = "LOD%d (%d tris) | 骨骼数:%d | 肩高:%.2fm | 帧耗时:%.2fms" % [
				_quad_rig.active_lod_level, _quad_rig.active_triangle_count, q_bones, _quad_rig.standing_height_m, raw_delta * 1000.0
			]
	elif _static_prop != null:
		if _debug_root != null:
			_debug_root.visible = false
		var st_lod: int = _static_prop.active_lod_level
		var st_tris: int = _static_prop.lod_tri_counts[st_lod] if st_lod < _static_prop.lod_tri_counts.size() else 0
		if _status_lbl != null:
			_status_lbl.text = "静态重器/古建：%s | 物理米制 1:1 | %s" % [
				_static_prop.asset_key, proj_s
			]
		if _telemetry_lbl != null:
			_telemetry_lbl.text = "LOD%d (%d tris) | PBR 矿物色阶守卫 | 帧耗时:%.2fms" % [
				st_lod, st_tris, raw_delta * 1000.0
			]
