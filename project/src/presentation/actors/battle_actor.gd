class_name BattleActor
extends Node2D
## 第三层战场实体表现与斜向关键帧动画机（主角小队 / 灵宠 / 明雷妖物 / 雾隐狼王 / 城镇NPC）
## 严格对齐 docs/design/20-art-bible.md 第 4.1 节与 21-ui-ux-spec.md 第 3.1.2 节：
## - 精灵严格锚定两脚中心 FeetOrigin（Y-Sort 深度排序零穿模）
## - 动画推进仅受 combat_delta 驱动（Space 战术凝时下 100% 定格）
## - 头顶智能杀意变色姓名板（青玉稳固 / 琥珀预警 / 朱砂OT）+ 琥珀金/暗红吟唱条 + 6秒五行母印古篆徽章 + Tier 1 宣纸气泡。

signal footstep_landed(actor: BattleActor, foot_world_pos: Vector2, is_left_foot: bool)

var actor_id: String = ""
var faction: String = "party" # party / pet / enemy / npc
var display_name: String = ""
var role_badge: String = ""
var sprite_id: String = "gu_changqing"

var alive: bool = true
var is_boss: bool = false
var is_elite: bool = false
var is_controlled: bool = false
var is_box_selected: bool = false
var is_targeted: bool = false
var is_hovered: bool = false

## 战斗属性与状态镜像（由 RtwpCombatController 实时同步）
var hp: int = 120
var max_hp: int = 120
var mp: int = 60
var max_mp: int = 60
var shield: float = 0.0

var ward_current: float = 0.0
var ward_max: float = 0.0
var ward_element: String = "none"
var stagger_timer: float = 0.0

var mother_seal_element: String = ""
var mother_seal_timer: float = 0.0
var miasma_stacks: int = 0
var lockout_timer: float = 0.0

var is_casting: bool = false
var cast_skill_name: String = ""
var cast_anim_state: String = "cast_loop"
var cast_progress: float = 0.0
var cast_duration: float = 1.0
var cast_interruptible: bool = true

var nameplate_threat_state: String = "jade_safe" # jade_safe / amber_warn / cinnabar_ot
var stealth_alpha: float = 1.0
var is_occluded: bool = false
var occlusion_silhouette_alpha: float = 0.0

## 走位与朝向
var facing_dir: Vector2 = Vector2(1.0, 0.5).normalized()
var move_waypoint: Vector2 = Vector2.ZERO
var has_move_waypoint: bool = false
var home_pos: Vector2 = Vector2.ZERO
var patrol_points: Array[Vector2] = []
var patrol_index: int = 0

## 关键帧图集与方案B连续网格骨骼元数据
const SkeletalActorRig2DScript = preload("res://src/presentation/actors/skeletal_actor_rig_2d.gd")

var _sprite: Sprite2D
var _skeletal_rig: Node2D = null
var _rig_reflect_sprite: Sprite2D = null
var _rig_shadow_sprite: Sprite2D = null
var _rig_display_sprite: Sprite2D = null
var _use_skeletal_rig: bool = false
var _rig_sil_shader: Shader = null
var _occlusion_silhouette: Sprite2D
var _aura_canvas: Node2D
var _overlay_canvas: Node2D
var _sheet_meta: Dictionary = {}
var _cell_w: int = 224
var _cell_h: int = 224
var _foot_y: int = 202
var _head_top_px: int = 156
var _anim_state: String = "idle"
var resting_pose_override: String = ""
var _anim_timer: float = 0.0
var _one_shot_state: String = ""
var _one_shot_remaining: float = 0.0
var _death_dissolve: float = 0.0
var _visual_root_offset: Vector2 = Vector2.ZERO
var _gait_lift: float = 0.0
var _last_step_half: int = -1
var _cur_col_offset: int = 0
var _use_back_facing: bool = false
var _prev_anim_world_pos: Vector2 = Vector2.ZERO
var _has_prev_anim_pos: bool = false
var _one_shot_cancel_remaining: float = 0.0
var _smooth_world_spd_mps: float = 0.0
var wet_ground_reflection: bool = false
var active_trail_element: String = ""
var shield_element: String = "wood"

## Tier 1 头顶轻量宣纸气泡
var _bark_text: String = ""
var _bark_timer: float = 0.0
var _bark_duration: float = 3.5
var _pulse_clock: float = 0.0

var _seal_textures: Dictionary = {}
var _shield_dome_tex: Texture2D = null
var _bagua_aura_tex: Texture2D = null
var _orbit_sword_tex: Texture2D = null
var _hit_flash_shader: Shader = null
var _occ_silhouette_shader: Shader = null

var _hit_flash_mat: ShaderMaterial = null
var _hit_flash_timer: float = 0.0
var _hit_flash_duration: float = 0.08
var _hit_flash_peak: float = 0.0
var hit_flash_tint_color: Color = Color(0.42, 0.68, 0.70, 1.0)
var last_hit_dir_2d: Vector2 = Vector2(0.0, 1.0)
var _hit_shake_timer: float = 0.0
var _hp_trail_ratio: float = 1.0
var _ward_trail_ratio: float = 1.0
var _flipped_left: bool = false

## v0.5.0 纯正 Godot 3D 舞台桥接与协战待命态
var use_3d_stage: bool = false
var stage_3d_ref: Node2D = null
var is_assist_standby: bool = false
var combo_stage_visual: int = 1
var base_scale_mult: float = 1.0
var overhead_y_nudge_px: float = 0.0


func _ready() -> void:
	if not SaveManager.settings_changed.is_connected(_on_comfort_settings_changed):
		SaveManager.settings_changed.connect(_on_comfort_settings_changed)


func _on_comfort_settings_changed() -> void:
	if SaveManager.reduced_motion:
		clear_hit_flash()


func setup_actor(
	p_actor_id: String,
	p_faction: String,
	p_name: String,
	p_sprite_id: String,
	p_scale_mult: float = 1.0
) -> void:
	actor_id = p_actor_id
	faction = p_faction
	display_name = p_name
	sprite_id = p_sprite_id
	base_scale_mult = maxf(0.25, p_scale_mult)
	overhead_y_nudge_px = 0.0
	home_pos = position
	_anim_state = "idle"
	_anim_timer = 0.0
	_one_shot_state = ""
	_one_shot_remaining = 0.0
	cast_anim_state = "cast_loop"
	_visual_root_offset = Vector2.ZERO
	_gait_lift = 0.0
	_last_step_half = -1
	_cur_col_offset = 0
	_prev_anim_world_pos = position
	_has_prev_anim_pos = false
	_death_dissolve = 0.0
	_hit_flash_timer = 0.0
	_hit_flash_peak = 0.0
	hit_flash_tint_color = Color(0.42, 0.68, 0.70, 1.0)
	last_hit_dir_2d = Vector2(0.0, 1.0)
	_hit_shake_timer = 0.0
	_hp_trail_ratio = 1.0
	_ward_trail_ratio = 1.0
	is_occluded = false
	occlusion_silhouette_alpha = 0.0
	if p_sprite_id == "boss_mist_wolf_king":
		facing_dir = Vector2(-1.0, 0.35).normalized()
	_flipped_left = facing_dir.x < -0.08
	_use_back_facing = facing_dir.y < -0.22
	visible = true

	if not SaveManager.settings_changed.is_connected(_on_comfort_settings_changed):
		SaveManager.settings_changed.connect(_on_comfort_settings_changed)
	if _rig_sil_shader == null:
		_rig_sil_shader = Shader.new()
		_rig_sil_shader.code = """
shader_type canvas_item;
render_mode unshaded;
uniform vec4 fill_col : source_color = vec4(0.03, 0.05, 0.06, 0.27);
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	COLOR = vec4(fill_col.rgb, t.a * fill_col.a);
}
"""
	if _skeletal_rig == null:
		_skeletal_rig = SkeletalActorRig2DScript.new()
		_skeletal_rig.name = "SkeletalRig2D"
		add_child(_skeletal_rig)
	if _rig_reflect_sprite == null:
		_rig_reflect_sprite = Sprite2D.new()
		_rig_reflect_sprite.name = "RigWetReflect"
		_rig_reflect_sprite.centered = false
		_rig_reflect_sprite.offset = Vector2(-SkeletalActorRig2DScript.ORIGIN_X, -SkeletalActorRig2DScript.ORIGIN_Y)
		_rig_reflect_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var rf_mat: ShaderMaterial = ShaderMaterial.new()
		rf_mat.shader = _rig_sil_shader
		rf_mat.set_shader_parameter("fill_col", Color(0.56, 0.72, 0.76, 0.14))
		_rig_reflect_sprite.material = rf_mat
		add_child(_rig_reflect_sprite)
	if _rig_shadow_sprite == null:
		_rig_shadow_sprite = Sprite2D.new()
		_rig_shadow_sprite.name = "RigObliqueShadow"
		_rig_shadow_sprite.centered = false
		_rig_shadow_sprite.offset = Vector2(-SkeletalActorRig2DScript.ORIGIN_X, -SkeletalActorRig2DScript.ORIGIN_Y)
		_rig_shadow_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var sh_mat: ShaderMaterial = ShaderMaterial.new()
		sh_mat.shader = _rig_sil_shader
		sh_mat.set_shader_parameter("fill_col", Color(0.03, 0.05, 0.06, 0.27))
		_rig_shadow_sprite.material = sh_mat
		add_child(_rig_shadow_sprite)
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.centered = false
		add_child(_sprite)
	if _rig_display_sprite == null:
		_rig_display_sprite = Sprite2D.new()
		_rig_display_sprite.name = "RigShadedDisplay"
		_rig_display_sprite.centered = false
		_rig_display_sprite.offset = Vector2(-SkeletalActorRig2DScript.ORIGIN_X, -SkeletalActorRig2DScript.ORIGIN_Y)
		_rig_display_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		add_child(_rig_display_sprite)
	if _occlusion_silhouette == null:
		_occlusion_silhouette = Sprite2D.new()
		_occlusion_silhouette.name = "OcclusionSilhouette"
		_occlusion_silhouette.centered = false
		_occlusion_silhouette.z_index = 5
		_occlusion_silhouette.visible = false
		_occlusion_silhouette.modulate = Color(1.0, 1.0, 1.0, 0.0)
		if _occ_silhouette_shader == null and ResourceLoader.exists("res://src/presentation/shaders/actor_occlusion_silhouette.gdshader"):
			_occ_silhouette_shader = load("res://src/presentation/shaders/actor_occlusion_silhouette.gdshader") as Shader
		if _occ_silhouette_shader != null:
			var sil_mat: ShaderMaterial = ShaderMaterial.new()
			sil_mat.shader = _occ_silhouette_shader
			_occlusion_silhouette.material = sil_mat
		add_child(_occlusion_silhouette)
	_ensure_hit_flash_material()
	if _rig_display_sprite != null and _hit_flash_mat != null:
		_rig_display_sprite.material = _hit_flash_mat
	if _aura_canvas == null:
		_aura_canvas = Node2D.new()
		_aura_canvas.name = "ShieldAuraCanvas"
		_aura_canvas.z_index = 2
		var aura_mat: CanvasItemMaterial = CanvasItemMaterial.new()
		aura_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_aura_canvas.material = aura_mat
		_aura_canvas.draw.connect(_draw_persistent_aura)
		add_child(_aura_canvas)
	if _overlay_canvas == null:
		_overlay_canvas = Node2D.new()
		_overlay_canvas.z_index = 26
		var ov_mat: CanvasItemMaterial = CanvasItemMaterial.new()
		ov_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_overlay_canvas.material = ov_mat
		_overlay_canvas.draw.connect(_draw_overhead_ui)
		add_child(_overlay_canvas)

	_load_sprite_sheet(p_sprite_id)
	_use_skeletal_rig = SkeletalActorRig2DScript.has_rig_for(p_sprite_id) and _skeletal_rig.setup_rig(p_sprite_id)
	_sprite.scale = Vector2(p_scale_mult, p_scale_mult)
	_sprite.self_modulate = Color(1.0, 1.0, 1.0, 0.0) if _use_skeletal_rig else Color.WHITE
	if _hit_flash_mat != null:
		_hit_flash_mat.set_shader_parameter("rim_strength", 0.025 if _use_skeletal_rig else 0.08)
		_hit_flash_mat.set_shader_parameter("relief_strength", 0.045 if _use_skeletal_rig else 0.11)
		_hit_flash_mat.set_shader_parameter("ground_ao_strength", 0.14 if _use_skeletal_rig else 0.06)
	if _use_skeletal_rig:
		var vp_tex: ViewportTexture = _skeletal_rig.get_viewport_texture()
		var disp_sc: float = SkeletalActorRig2DScript.INV_SS * p_scale_mult
		_rig_display_sprite.visible = true
		_rig_display_sprite.texture = vp_tex
		_rig_display_sprite.scale = Vector2(disp_sc, disp_sc)
		_rig_shadow_sprite.visible = true
		_rig_shadow_sprite.texture = vp_tex
		_rig_reflect_sprite.texture = vp_tex
		if _occlusion_silhouette != null:
			_occlusion_silhouette.texture = vp_tex
			_occlusion_silhouette.region_enabled = false
			_occlusion_silhouette.offset = Vector2(-SkeletalActorRig2DScript.ORIGIN_X, -SkeletalActorRig2DScript.ORIGIN_Y)
			_occlusion_silhouette.scale = Vector2(disp_sc, disp_sc)
	else:
		_rig_display_sprite.visible = false
		_rig_shadow_sprite.visible = false
		_rig_reflect_sprite.visible = false
		if _occlusion_silhouette != null:
			_occlusion_silhouette.scale = Vector2(p_scale_mult, p_scale_mult)
	_ensure_seal_icons()
	_apply_current_frame()
	queue_redraw()
	if _aura_canvas != null:
		_aura_canvas.queue_redraw()
	_overlay_canvas.queue_redraw()


func _load_sprite_sheet(sid: String) -> void:
	var png_path: String = "res://assets/sprites/%s_sheet.png" % sid
	var json_path: String = "res://assets/sprites/%s_sheet.json" % sid
	if ResourceLoader.exists(png_path):
		_sprite.texture = load(png_path) as Texture2D
		if _occlusion_silhouette != null:
			_occlusion_silhouette.texture = _sprite.texture
	if FileAccess.file_exists(json_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
		if parsed is Dictionary:
			_sheet_meta = parsed as Dictionary
			_cell_w = int(_sheet_meta.get("cell_w", 224))
			_cell_h = int(_sheet_meta.get("cell_h", 224))
			_foot_y = int(_sheet_meta.get("foot_y", 202))
			_head_top_px = int(_sheet_meta.get("head_top_px", maxi(80, _foot_y - 44)))
	_sprite.region_enabled = true
	_sprite.offset = Vector2(-float(_cell_w) * 0.5, -float(_foot_y))
	if _occlusion_silhouette != null:
		_occlusion_silhouette.region_enabled = true
		_occlusion_silhouette.offset = _sprite.offset


func _ensure_seal_icons() -> void:
	if _shield_dome_tex == null and ResourceLoader.exists("res://assets/vfx/vfx_lotus_aegis_dome.png"):
		_shield_dome_tex = load("res://assets/vfx/vfx_lotus_aegis_dome.png") as Texture2D
	if _bagua_aura_tex == null and ResourceLoader.exists("res://assets/vfx/vfx_cast_bagua_jade.png"):
		_bagua_aura_tex = load("res://assets/vfx/vfx_cast_bagua_jade.png") as Texture2D
	if _orbit_sword_tex == null and ResourceLoader.exists("res://assets/vfx/vfx_orbit_spirit_sword.png"):
		_orbit_sword_tex = load("res://assets/vfx/vfx_orbit_spirit_sword.png") as Texture2D
	if not _seal_textures.is_empty():
		return
	for elem: String in ["metal", "wood", "water", "fire", "earth"]:
		var p: String = "res://assets/ui/icons/seal_%s.png" % elem
		if ResourceLoader.exists(p):
			_seal_textures[elem] = load(p) as Texture2D


func enable_3d_stage_mode(p_stage_ref: Node) -> void:
	use_3d_stage = true
	stage_3d_ref = p_stage_ref
	_hide_2d_body_sprites()
	queue_redraw()


func _hide_2d_body_sprites() -> void:
	if _sprite != null:
		_sprite.visible = false
	if _rig_display_sprite != null:
		_rig_display_sprite.visible = false
	if _rig_shadow_sprite != null:
		_rig_shadow_sprite.visible = false
	if _rig_reflect_sprite != null:
		_rig_reflect_sprite.visible = false
	if _occlusion_silhouette != null:
		_occlusion_silhouette.visible = false


func set_facing(dir: Vector2) -> void:
	if dir.length_squared() > 0.001:
		facing_dir = dir.normalized()


func is_knocked_down() -> bool:
	return (not alive) or (is_boss and stagger_timer > 4.0)


func has_active_attack_or_cast() -> bool:
	if is_casting:
		return true
	return _one_shot_cancel_remaining > 0.0 and (
		_one_shot_state != ""
		and _one_shot_state != "hit"
		and _one_shot_state != "hit_heavy"
		and _one_shot_state != "dash"
	)


func is_in_attack_commitment() -> bool:
	return _one_shot_cancel_remaining > 0.0 and (
		_one_shot_state != ""
		and _one_shot_state != "hit"
		and _one_shot_state != "hit_heavy"
		and _one_shot_state != "dash"
	)


func play_action_anim(anim_name: String, duration_sec: float = 0.42, cancel_sec: float = -1.0) -> void:
	if is_knocked_down():
		return
	_one_shot_state = anim_name
	_one_shot_remaining = duration_sec
	_one_shot_cancel_remaining = duration_sec if cancel_sec < 0.0 else minf(duration_sec, cancel_sec)
	_anim_state = anim_name
	_anim_timer = 0.0
	_apply_current_frame()


func _ensure_hit_flash_material() -> void:
	if _sprite == null:
		return
	if _hit_flash_shader == null and ResourceLoader.exists("res://src/presentation/shaders/actor_hit_flash.gdshader"):
		_hit_flash_shader = load("res://src/presentation/shaders/actor_hit_flash.gdshader") as Shader
	if _hit_flash_mat == null and _hit_flash_shader != null:
		_hit_flash_mat = ShaderMaterial.new()
		_hit_flash_mat.resource_local_to_scene = true
		_hit_flash_mat.shader = _hit_flash_shader
		_sprite.material = _hit_flash_mat
	if _hit_flash_mat != null:
		_hit_flash_mat.set_shader_parameter("hit_flash", 0.0)
		_hit_flash_mat.set_shader_parameter("occlusion_alpha", occlusion_silhouette_alpha)


func set_occlusion_state(p_occluded: bool, delta: float) -> void:
	var eff_occ: bool = p_occluded and alive
	is_occluded = eff_occ
	var target_a: float = 1.0 if eff_occ else 0.0
	occlusion_silhouette_alpha = move_toward(occlusion_silhouette_alpha, target_a, delta * 5.0)
	if _hit_flash_mat != null:
		_hit_flash_mat.set_shader_parameter("occlusion_alpha", occlusion_silhouette_alpha)
	if _occlusion_silhouette != null:
		var vis_sil: bool = (not use_3d_stage) and alive and (occlusion_silhouette_alpha > 0.02)
		_occlusion_silhouette.visible = vis_sil
		if vis_sil:
			_occlusion_silhouette.modulate = Color(1.0, 1.0, 1.0, occlusion_silhouette_alpha * 0.85 * stealth_alpha)


func clear_hit_flash() -> void:
	_hit_flash_timer = 0.0
	_hit_flash_duration = 0.0
	_hit_flash_peak = 0.0
	_hit_shake_timer = 0.0
	if _hit_flash_mat != null:
		_hit_flash_mat.set_shader_parameter("hit_flash", 0.0)


static func _element_to_hit_flash_tint(element_hint: String) -> Color:
	match element_hint:
		"fire":
			return Color(0.86, 0.44, 0.24, 1.0)
		"wood":
			return Color(0.34, 0.72, 0.54, 1.0)
		"water":
			return Color(0.32, 0.58, 0.78, 1.0)
		"earth":
			return Color(0.76, 0.60, 0.32, 1.0)
		_:
			return Color(0.42, 0.68, 0.70, 1.0)


func trigger_hit_flash(duration: float = 0.08, intensity: float = 0.56, element_hint: String = "metal") -> void:
	if SaveManager.reduced_motion or duration <= 0.0 or intensity <= 0.0:
		clear_hit_flash()
		return
	# AB-17 ④: Strict Gongbi rim-weighted flash cap (peak <= 0.60, crisp <= 0.14s decay, zero white blowout!)
	var dur: float = clampf(duration, 0.03, 0.14)
	var pk: float = clampf(intensity, 0.0, 0.60)
	var cur_val: float = _compute_hit_flash_value()
	if pk >= cur_val or _hit_flash_timer <= 0.0:
		_hit_flash_duration = dur
		_hit_flash_timer = dur
		_hit_flash_peak = pk
		hit_flash_tint_color = _element_to_hit_flash_tint(element_hint)
	if pk >= 0.45:
		_hit_shake_timer = maxf(_hit_shake_timer, minf(0.12, dur * 1.15))
	if _hit_flash_mat != null:
		_hit_flash_mat.set_shader_parameter("hit_flash", _compute_hit_flash_value())


func get_hit_flash_ratio() -> float:
	return _compute_hit_flash_value()


func _compute_hit_flash_value() -> float:
	if _hit_flash_timer <= 0.0 or SaveManager.reduced_motion:
		return 0.0
	var ratio: float = clampf(_hit_flash_timer / maxf(0.001, _hit_flash_duration), 0.0, 1.0)
	return clampf(_hit_flash_peak * ratio * ratio, 0.0, 1.0)


func show_world_bark(text: String, duration_sec: float = 3.5) -> void:
	_bark_text = text
	_bark_duration = maxf(1.5, duration_sec)
	_bark_timer = _bark_duration
	queue_redraw()
	if _overlay_canvas != null:
		_overlay_canvas.queue_redraw()


func has_active_bark() -> bool:
	return _bark_timer > 0.05 and _bark_text != ""


func clear_world_bark() -> void:
	_bark_timer = 0.0
	_bark_text = ""
	if _overlay_canvas != null:
		_overlay_canvas.queue_redraw()


func step_visuals(combat_delta: float, ui_delta: float, is_moving: bool) -> void:
	if _bark_timer > 0.0:
		_bark_timer = maxf(0.0, _bark_timer - ui_delta)
	if SaveManager.reduced_motion:
		_hit_flash_timer = 0.0
		_hit_shake_timer = 0.0
	elif _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - ui_delta)
	if _hit_flash_mat != null:
		_hit_flash_mat.set_shader_parameter("hit_flash", _compute_hit_flash_value())

	# 敌方战败动态倒地（0..0.55s 踉跄扑倒）与化瘴归墟消散（0.55..1.25s 渐隐），彻底告别木桩静帧跪地！
	if not alive and faction == "enemy":
		is_targeted = false
		is_hovered = false
		is_occluded = false
		occlusion_silhouette_alpha = 0.0
		if _hit_flash_mat != null:
			_hit_flash_mat.set_shader_parameter("occlusion_alpha", 0.0)
		if _occlusion_silhouette != null:
			_occlusion_silhouette.visible = false
		_anim_state = "death"
		_death_dissolve += ui_delta
		_anim_timer = _death_dissolve
		if _death_dissolve >= 1.25:
			if visible:
				visible = false
			return
		if _sprite != null:
			var rem_a: float = 1.0 if _death_dissolve < 0.55 else clampf(1.0 - ((_death_dissolve - 0.55) / 0.70), 0.0, 1.0)
			_sprite.modulate = Color(0.68, 0.58, 0.74, rem_a)
			if _rig_display_sprite != null:
				_rig_display_sprite.modulate = _sprite.modulate
			if _rig_shadow_sprite != null:
				_rig_shadow_sprite.modulate = Color(1.0, 1.0, 1.0, rem_a)
			if _rig_reflect_sprite != null:
				_rig_reflect_sprite.visible = false
			_apply_current_frame(ui_delta)
		queue_redraw()
		if _overlay_canvas != null:
			_overlay_canvas.queue_redraw()
		return

	_death_dissolve = 0.0
	if not visible:
		visible = true
	if not alive:
		if is_occluded or occlusion_silhouette_alpha > 0.0:
			is_occluded = false
			occlusion_silhouette_alpha = 0.0
		if _hit_flash_mat != null:
			_hit_flash_mat.set_shader_parameter("occlusion_alpha", 0.0)
		if _occlusion_silhouette != null and _occlusion_silhouette.visible:
			_occlusion_silhouette.visible = false

	var live_hp_r: float = clampf(float(hp) / float(maxi(1, max_hp)), 0.0, 1.0)
	if live_hp_r > _hp_trail_ratio or SaveManager.reduced_motion:
		_hp_trail_ratio = live_hp_r
	var live_ward_r: float = clampf(ward_current / maxf(1.0, ward_max), 0.0, 1.0) if ward_max > 0.0 else 0.0
	if live_ward_r > _ward_trail_ratio or SaveManager.reduced_motion:
		_ward_trail_ratio = live_ward_r

	# 关键帧与脉冲计时严格绑定 combat_delta（Space 凝时与顿帧期间 combat_delta == 0，100% 像素级定格！）
	if combat_delta > 0.0:
		_pulse_clock += combat_delta
		if _hit_shake_timer > 0.0:
			_hit_shake_timer = maxf(0.0, _hit_shake_timer - combat_delta)
		_hp_trail_ratio = move_toward(_hp_trail_ratio, live_hp_r, combat_delta * 0.56)
		_ward_trail_ratio = move_toward(_ward_trail_ratio, live_ward_r, combat_delta * 0.64)
		var world_spd_mps: float = 0.0
		if _has_prev_anim_pos:
			var dvec: Vector2 = position - _prev_anim_world_pos
			if dvec.length_squared() < 8100.0:
				world_spd_mps = GroundMetric.world_speed_mps(dvec, combat_delta)
		if is_moving:
			_smooth_world_spd_mps = lerpf(_smooth_world_spd_mps, world_spd_mps, minf(1.0, combat_delta * 14.0)) if _smooth_world_spd_mps > 0.05 else world_spd_mps
		else:
			_smooth_world_spd_mps = move_toward(_smooth_world_spd_mps, 0.0, combat_delta * 12.0)

		var loco_cfg: Dictionary = AnimClipTiming.get_locomotion_speeds(sprite_id)
		var walk_mps: float = float(loco_cfg.get("walk_mps", 1.03))
		var run_mps: float = float(loco_cfg.get("run_mps", 3.42))
		var walk_to_run_mps: float = float(loco_cfg.get("walk_to_run_mps", 1.80))
		var loco_state: String = "run"
		if AnimClipTiming.is_npc_walk_only(sprite_id):
			loco_state = "walk"
		elif _anim_state == "walk":
			loco_state = "run" if _smooth_world_spd_mps > (walk_to_run_mps + 0.15) else "walk"
		else:
			loco_state = "walk" if _smooth_world_spd_mps < (walk_to_run_mps - 0.10) else "run"

		var next_state: String = "idle"
		if is_knocked_down():
			next_state = "down"
			_one_shot_remaining = 0.0
			_one_shot_cancel_remaining = 0.0
		elif resting_pose_override != "":
			next_state = resting_pose_override
			_one_shot_remaining = 0.0
			_one_shot_cancel_remaining = 0.0
		elif _one_shot_remaining > 0.0:
			_one_shot_remaining = maxf(0.0, _one_shot_remaining - combat_delta)
			_one_shot_cancel_remaining = maxf(0.0, _one_shot_cancel_remaining - combat_delta)
			var is_attack_tail: bool = (
				_one_shot_cancel_remaining <= 0.0
				and _one_shot_state != ""
				and _one_shot_state != "hit"
				and _one_shot_state != "hit_heavy"
				and _one_shot_state != "dash"
			)
			if is_attack_tail and is_moving:
				# Manual movement cleanly cancels post-hit recovery tail without truncating standing follow-through (TA-09 / C3)
				_one_shot_remaining = 0.0
				next_state = loco_state
			elif _one_shot_remaining > 0.0:
				next_state = _one_shot_state
			elif is_casting:
				next_state = cast_anim_state if cast_anim_state != "" else "cast_loop"
			elif stagger_timer > 0.0:
				next_state = "stagger"
			elif is_moving:
				next_state = loco_state
		elif is_casting:
			next_state = cast_anim_state if cast_anim_state != "" else "cast_loop"
		elif stagger_timer > 0.0:
			next_state = "stagger"
		elif is_moving:
			next_state = loco_state

		var anim_dt: float = combat_delta
		if (next_state == "run" or next_state == "walk") and world_spd_mps > 0.05:
			var ref_clip_mps: float = walk_mps if next_state == "walk" else run_mps
			anim_dt = combat_delta * clampf(world_spd_mps / maxf(0.25, ref_clip_mps), 0.35, 2.20)
		_prev_anim_world_pos = position
		_has_prev_anim_pos = true

		if next_state != _anim_state:
			var is_quad_sp: bool = (sprite_id.contains("wolf") or sprite_id.contains("fox") or sprite_id.contains("turtle"))
			if (_anim_state == "walk" and next_state == "run") or (_anim_state == "run" and next_state == "walk"):
				# Normalize walk<->run stride phase by actual GLB clip cycle lengths (2.333s/1.250s humanoid, 0.867s/0.800s quadruped)
				var walk_cyc: float = 0.867 if is_quad_sp else 2.333
				var run_cyc: float = 0.800 if is_quad_sp else 1.250
				var old_cyc: float = walk_cyc if _anim_state == "walk" else run_cyc
				var new_cyc: float = walk_cyc if next_state == "walk" else run_cyc
				_anim_timer = (fposmod(_anim_timer, old_cyc) / old_cyc) * new_cyc + anim_dt
			else:
				# Always reset phase cleanly on idle->walk/run or action start so first step starts from planted contact!
				_anim_timer = 0.0
			_anim_state = next_state
		else:
			_anim_timer += anim_dt

	if _sprite != null:
		var target_alpha: float = stealth_alpha if alive else 0.72
		_sprite.modulate = Color(1.0, 1.0, 1.0, target_alpha)
		if _rig_display_sprite != null:
			_rig_display_sprite.modulate = _sprite.modulate
		if _rig_shadow_sprite != null:
			_rig_shadow_sprite.modulate = Color(1.0, 1.0, 1.0, stealth_alpha)
		_apply_current_frame(combat_delta)

	queue_redraw()
	if _aura_canvas != null:
		_aura_canvas.queue_redraw()
	if _overlay_canvas != null:
		_overlay_canvas.queue_redraw()


func _resolve_effective_lookup_key() -> String:
	if is_knocked_down():
		return "down"
	if _one_shot_remaining > 0.0 and _one_shot_state != "":
		return _one_shot_state
	if is_casting and _anim_state != "cast_release":
		return cast_anim_state if cast_anim_state != "" else "cast_loop"
	if facing_dir.y < -0.22:
		_use_back_facing = true
	elif facing_dir.y > -0.06:
		_use_back_facing = false
	if _anim_state == "idle":
		return "idle_ne" if _use_back_facing else "idle_se"
	if _anim_state == "run" or _anim_state == "walk":
		return "run_ne" if _use_back_facing else "run_se"
	return _anim_state


func _apply_current_frame(step_dt: float = 0.0) -> void:
	if _sprite == null or _sprite.texture == null:
		return
	var rows_dict: Dictionary = _sheet_meta.get("rows", {}) as Dictionary
	var lookup_key: String = _resolve_effective_lookup_key()

	var rinfo: Dictionary = rows_dict.get(lookup_key, {"row": 0, "frames": 4, "fps": 6.0, "loop": true}) as Dictionary
	var row_idx: int = int(rinfo.get("row", 0))
	var start_col: int = int(rinfo.get("start_col", 0))
	var frame_cnt: int = maxi(1, int(rinfo.get("frames", 4)))
	var fps: float = maxf(1.0, float(rinfo.get("fps", 6.0)))
	var loops: bool = bool(rinfo.get("loop", true))

	var raw_frame: int = int(floor(_anim_timer * fps))
	var col_offset: int = (raw_frame % frame_cnt) if loops else mini(frame_cnt - 1, raw_frame)
	_cur_col_offset = col_offset
	var final_col: int = start_col + col_offset

	_sprite.region_rect = Rect2(float(final_col * _cell_w), float(row_idx * _cell_h), float(_cell_w), float(_cell_h))
	# 基础素材默认朝右下（+X）；交战竖向拉扯时启用轻回差防左右频闪，脱战保持确定性八向响应（契合 T1-F06-04）
	var flip: bool = facing_dir.x < -0.08
	if NotifyHub.combat_active:
		flip = (facing_dir.x < 0.05) if _flipped_left else (facing_dir.x < -0.11)
	_flipped_left = flip
	_sprite.flip_h = flip

	var dir_n: Vector2 = facing_dir.normalized() if facing_dir.length_squared() > 0.001 else Vector2(0.894, 0.447)
	var target_root: Vector2 = Vector2.ZERO
	var is_run_key: bool = (lookup_key == "run_se" or lookup_key == "run_ne")
	if not is_run_key:
		_last_step_half = -1
		if step_dt > 0.0:
			_gait_lift = 0.0

	var suppress_2d_lunge_3d: bool = use_3d_stage
	if SaveManager.reduced_motion or not alive or is_knocked_down() or suppress_2d_lunge_3d:
		# AB-17 ②: In 3D stage mode, all actors carry true baked/procedural root motion; avoid fake 2D root-offset sliding!
		if is_run_key and use_3d_stage and step_dt > 0.0 and alive and not is_knocked_down():
			var cyc_u3: float = fmod(_anim_timer * fps, float(frame_cnt)) / float(frame_cnt)
			_gait_lift = absf(sin(cyc_u3 * TAU))
			var half_f3: float = maxf(1.0, float(frame_cnt) * 0.5)
			var cur_h3: int = int(floor((_anim_timer * fps) / half_f3))
			if cur_h3 != _last_step_half:
				var emit3: bool = (_last_step_half >= 0) or (_anim_timer > 0.015)
				_last_step_half = cur_h3
				if emit3 and is_inside_tree():
					var is_l3: bool = (cur_h3 % 2 == 0)
					var perp3: Vector2 = Vector2(-dir_n.y, dir_n.x) * (6.5 if is_l3 else -6.5)
					footstep_landed.emit(self, global_position + dir_n * 5.0 + perp3, is_l3)
		_visual_root_offset = Vector2.ZERO
		if not is_run_key:
			_gait_lift = 0.0
	else:
		if is_run_key:
			if step_dt > 0.0:
				var cyc_u: float = fmod(_anim_timer * fps, float(frame_cnt)) / float(frame_cnt)
				_gait_lift = absf(sin(cyc_u * TAU))
				var half_frames: float = maxf(1.0, float(frame_cnt) * 0.5)
				var cur_half: int = int(floor((_anim_timer * fps) / half_frames))
				if cur_half != _last_step_half:
					var should_emit: bool = (_last_step_half >= 0) or (_anim_timer > 0.015)
					_last_step_half = cur_half
					if should_emit and is_inside_tree():
						var is_left_step: bool = (cur_half % 2 == 0)
						var perp_f: Vector2 = Vector2(-dir_n.y, dir_n.x) * (6.5 if is_left_step else -6.5)
						footstep_landed.emit(self, global_position + dir_n * 5.0 + perp_f, is_left_step)
			# 行走期间精灵原点 100% 锁死 FeetOrigin (0, 0)（骨盆轻微沉降已内嵌于关键帧，支撑靴底绝不离地漂浮！）
			target_root = Vector2.ZERO
			if step_dt > 0.0:
				_visual_root_offset = Vector2.ZERO
		elif lookup_key == "attack_1" or lookup_key == "attack_2" or lookup_key == "cast_release":
			var u_atk: float = clampf(_anim_timer / 0.36, 0.0, 1.0)
			var lunge_curve: float = 0.0
			if u_atk < 0.18:
				lunge_curve = -0.22 * sin((u_atk / 0.18) * PI * 0.5)
			elif u_atk < 0.52:
				lunge_curve = sin(((u_atk - 0.18) / 0.34) * PI * 0.5)
			else:
				lunge_curve = cos(((u_atk - 0.52) / 0.48) * PI * 0.5)
			var max_lunge: float = 28.0 if is_boss else (14.0 if lookup_key == "cast_release" else 22.0)
			target_root = dir_n * lunge_curve * max_lunge
			if step_dt > 0.0:
				_visual_root_offset = _visual_root_offset.move_toward(target_root, step_dt * 360.0)
		elif lookup_key == "hit" or lookup_key == "hit_heavy" or _hit_shake_timer > 0.0:
			var perp_h: Vector2 = Vector2(-dir_n.y, dir_n.x)
			var sh_amp: float = clampf(_hit_shake_timer / 0.16, 0.0, 1.0)
			var knock: float = (5.5 if is_boss else 10.0) * (1.0 if (lookup_key == "hit" or lookup_key == "hit_heavy") else sh_amp * 0.65)
			target_root = -dir_n * knock + perp_h * (sin(_pulse_clock * 54.0) * 4.5 * sh_amp)
			if step_dt > 0.0:
				_visual_root_offset = _visual_root_offset.move_toward(target_root, step_dt * 260.0)
		else:
			if step_dt > 0.0:
				_visual_root_offset = _visual_root_offset.move_toward(Vector2.ZERO, step_dt * 180.0)
				if _visual_root_offset.length_squared() < 0.04:
					_visual_root_offset = Vector2.ZERO
	_sprite.position = _visual_root_offset
	if _hit_flash_mat != null:
		_hit_flash_mat.set_shader_parameter("flip_nx", 1.0 if _use_skeletal_rig else (-1.0 if flip else 1.0))
	if use_3d_stage:
		_hide_2d_body_sprites()
	elif _use_skeletal_rig and _skeletal_rig != null:
		_skeletal_rig.apply_state(
			lookup_key,
			_anim_timer,
			_pulse_clock,
			flip,
			_use_back_facing,
			step_dt,
			SaveManager.reduced_motion or not alive
		)
		var disp_sc: float = SkeletalActorRig2DScript.INV_SS * absf(_sprite.scale.x)
		_rig_display_sprite.position = _visual_root_offset
		_rig_shadow_sprite.transform = Transform2D(
			Vector2(disp_sc, 0.0),
			Vector2(-0.38 * disp_sc, -0.22 * disp_sc),
			_visual_root_offset + Vector2(0.0, 1.0)
		)
		var show_ref: bool = wet_ground_reflection and not SaveManager.reduced_motion and alive and not is_knocked_down()
		_rig_reflect_sprite.visible = show_ref
		if show_ref:
			_rig_reflect_sprite.transform = Transform2D(
				Vector2(disp_sc, 0.0),
				Vector2(0.04 * disp_sc, -0.38 * disp_sc),
				_visual_root_offset + Vector2(0.0, 2.0)
			)
		if _occlusion_silhouette != null:
			_occlusion_silhouette.flip_h = false
			_occlusion_silhouette.position = _visual_root_offset
	else:
		if _occlusion_silhouette != null:
			_occlusion_silhouette.region_rect = _sprite.region_rect
			_occlusion_silhouette.flip_h = flip
			_occlusion_silhouette.position = _visual_root_offset


func get_visual_root_offset_2d() -> Vector2:
	return _visual_root_offset


func get_hit_rect_local() -> Rect2:
	if use_3d_stage:
		var top3: float = maxf(76.0, get_overhead_top_px_3d())
		var w3: float = 285.0 if is_boss else clampf(top3 * 0.72, 62.0, 126.0)
		var h3: float = 195.0 if is_boss else clampf(top3 + 12.0, 84.0, 152.0)
		return Rect2(-w3 * 0.5, -h3, w3, h3 + 16.0)
	var sc_x: float = absf(_sprite.scale.x) if _sprite != null else 1.0
	var sc_y: float = absf(_sprite.scale.y) if _sprite != null else 1.0
	var base_w: float = 524.0 if is_boss else maxf(104.0, float(_cell_w) * 0.58)
	var w: float = base_w * sc_x
	var top_h: float = float(_head_top_px) * sc_y + 18.0
	var bot_pad: float = (28.0 if is_boss else 16.0) * sc_y
	return Rect2(_visual_root_offset.x - w * 0.5, _visual_root_offset.y - top_h, w, top_h + bot_pad)


func contains_world_point(world_pt: Vector2) -> bool:
	if is_assist_standby:
		return false
	return get_hit_rect_local().has_point(to_local(world_pt))


func get_vfx_origin_world(slot: String = "weapon") -> Vector2:
	if use_3d_stage and stage_3d_ref != null and is_instance_valid(stage_3d_ref):
		if slot == "weapon" or slot == "hand" or slot == "mouth" or slot == "roar" or slot == "cast" or slot == "chest" or slot == "body" or slot == "center" or slot == "hit" or slot == "overhead" or slot == "head":
			var eff_3d_slot: String = "mouth" if slot == "roar" else ("overhead" if slot == "head" else ("weapon" if slot == "hand" else slot))
			return stage_3d_ref.call("get_actor_socket_2d", self, eff_3d_slot) as Vector2
		if slot == "feet" or slot == "ground":
			return global_position

	var sc: Vector2 = _sprite.scale if _sprite != null else Vector2.ONE
	var sign_x: float = -1.0 if _flipped_left else 1.0
	var lookup_key: String = _resolve_effective_lookup_key()
	var eff_slot: String = "mouth" if slot == "roar" else slot

	# 0. Live 2D skeletal hand / blade tip origin when SkeletalActorRig2D is active!
	if _use_skeletal_rig and _skeletal_rig != null and (slot == "weapon" or slot == "hand" or slot == "cast"):
		var live_pt: Vector2 = _skeletal_rig.get_live_slot_local(slot, _flipped_left)
		return global_position + _visual_root_offset + Vector2(live_pt.x * absf(sc.x), live_pt.y * absf(sc.y))

	# 1. M2 per-animation-state anchor: {"state_anchors": {"attack_1": {"weapon": [78, -82]}}}
	var state_anchors_raw: Variant = _sheet_meta.get("state_anchors", null)
	if state_anchors_raw is Dictionary:
		var sa_dict: Dictionary = state_anchors_raw as Dictionary
		var st_entry_raw: Variant = sa_dict.get(lookup_key, null)
		if st_entry_raw is Dictionary:
			var st_d: Dictionary = st_entry_raw as Dictionary
			var raw_st: Variant = st_d.get(slot, st_d.get(eff_slot, null))
			var parsed_st: Vector2 = _parse_anchor_offset(raw_st, Vector2.INF)
			if parsed_st.is_finite():
				return global_position + _visual_root_offset + Vector2(parsed_st.x * sign_x * sc.x, parsed_st.y * sc.y)

	# 2. Actor-level anchor in *_sheet.json: {"anchors": {"weapon": [54, -76], "hand": [36, -88]}}
	var anchors_raw: Variant = _sheet_meta.get("anchors", null)
	if anchors_raw is Dictionary:
		var anc_d: Dictionary = anchors_raw as Dictionary
		var raw_a: Variant = anc_d.get(slot, anc_d.get(eff_slot, null))
		var parsed_a: Vector2 = _parse_anchor_offset(raw_a, Vector2.INF)
		if parsed_a.is_finite():
			return global_position + _visual_root_offset + Vector2(parsed_a.x * sign_x * sc.x, parsed_a.y * sc.y)

	# 3. Clean M1 proportional fallbacks relative to FeetOrigin (0, 0)
	var h: float = maxf(64.0, float(_head_top_px))
	var dir_n: Vector2 = facing_dir.normalized() if facing_dir.length_squared() > 0.001 else Vector2(0.894, 0.447)
	var local_off: Vector2 = Vector2.ZERO
	match slot:
		"feet", "ground":
			local_off = Vector2.ZERO
		"chest", "body", "center", "hit":
			local_off = Vector2(0.0, -h * 0.52 * sc.y)
		"head":
			local_off = Vector2(0.0, -h * 0.88 * sc.y)
		"overhead":
			local_off = Vector2(0.0, -h * sc.y - 14.0)
		"hand", "cast":
			local_off = Vector2(sign_x * h * 0.24 * sc.x, -h * 0.56 * sc.y) + dir_n * (8.0 * sc.x)
		"mouth", "roar":
			var reach_m: float = 92.0 if is_boss else 42.0
			local_off = Vector2(dir_n.x * reach_m * sc.x, -h * (0.56 if is_boss else 0.62) * sc.y + dir_n.y * 14.0 * sc.y)
		_:
			var reach_w: float = 78.0 if is_boss else (h * 0.32)
			local_off = Vector2(sign_x * reach_w * sc.x, -h * 0.50 * sc.y) + dir_n * (10.0 * sc.x)
	return global_position + _visual_root_offset + local_off


func _parse_anchor_offset(raw_val: Variant, fallback: Vector2) -> Vector2:
	if raw_val is Array:
		var arr: Array = raw_val as Array
		if arr.size() >= 2:
			return Vector2(float(arr[0]), float(arr[1]))
	elif raw_val is Dictionary:
		var d: Dictionary = raw_val as Dictionary
		if d.has("x") and d.has("y"):
			return Vector2(float(d["x"]), float(d["y"]))
	return fallback


func _draw() -> void:
	if is_assist_standby:
		return
	if use_3d_stage:
		# UX-10 / TA-15: 3D 模式下选定/锁定/悬停脚环全部由 QinglanStage3D.ground_decals_root_3d 贴地渲染于靴底之下，严禁 2D 覆涂压过小腿！
		return

	var sh_alpha_mult: float = stealth_alpha
	if not alive and faction == "enemy":
		if _death_dissolve >= 1.15:
			return
		sh_alpha_mult = clampf(1.0 - (_death_dissolve / 1.15), 0.0, 1.0)

	var sc_s: float = absf(_sprite.scale.x) if _sprite != null else 1.0
	var lookup_s: String = _resolve_effective_lookup_key()
	var is_quad: bool = sprite_id.begins_with("pet_") or sprite_id == "enemy_rot_wolf" or sprite_id == "enemy_wolf_pup"
	var flip_sign: float = -1.0 if _flipped_left else 1.0

	if _use_skeletal_rig and _skeletal_rig != null:
		for sole_v: Vector2 in [_skeletal_rig.back_sole_local, _skeletal_rig.front_sole_local]:
			var lift_fade: float = clampf(1.0 - maxf(0.0, -sole_v.y - 1.5) / 10.0, 0.25, 1.0)
			var boot_c: Vector2 = _visual_root_offset + Vector2(sole_v.x * sc_s, maxf(-1.5, sole_v.y * 0.35) * sc_s + 0.5)
			_draw_filled_ellipse(boot_c, 8.2 * sc_s, 3.0 * sc_s, Color(0.02, 0.04, 0.05, 0.20 * lift_fade * sh_alpha_mult))
	else:
		if wet_ground_reflection and not SaveManager.reduced_motion and alive and not is_knocked_down() and _sprite != null and _sprite.texture != null:
			var reg: Rect2 = _sprite.region_rect
			var y_top: int = clampi(_foot_y - 52, 0, maxi(0, _cell_h - 6))
			var y_bot: int = clampi(_foot_y + 9, y_top + 6, _cell_h)
			var strip_h: float = float(y_bot - y_top)
			var src_strip: Rect2 = Rect2(reg.position.x, reg.position.y + float(y_top), float(_cell_w), strip_h)
			draw_set_transform(Vector2(_visual_root_offset.x, 1.0 * sc_s), 0.0, Vector2(flip_sign * sc_s, -sc_s * 0.32))
			draw_texture_rect_region(
				_sprite.texture,
				Rect2(-float(_cell_w) * 0.5, -strip_h, float(_cell_w), strip_h),
				src_strip,
				Color(0.06, 0.09, 0.11, 0.22 * sh_alpha_mult)
			)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		if _sprite != null and _sprite.texture != null:
			var sh_xf: Transform2D = Transform2D(
				Vector2(flip_sign * sc_s, 0.0),
				Vector2(-0.38 * sc_s, -0.22 * sc_s),
				Vector2(_visual_root_offset.x, 1.0 * sc_s)
			)
			draw_set_transform_matrix(sh_xf)
			draw_texture_rect_region(
				_sprite.texture,
				Rect2(-float(_cell_w) * 0.5, -float(_foot_y), float(_cell_w), float(_cell_h)),
				_sprite.region_rect,
				Color(0.02, 0.04, 0.05, 0.26 * sh_alpha_mult)
			)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		var ao_rx: float = 96.0 if is_boss else (20.0 if is_quad else 16.0)
		var ao_ry: float = ao_rx * 0.34
		var sh_center: Vector2 = Vector2(_visual_root_offset.x * 0.65, 0.0)
		_draw_filled_ellipse(sh_center, ao_rx * sc_s, ao_ry * sc_s, Color(0.02, 0.04, 0.04, 0.18 * sh_alpha_mult))
		_draw_filled_ellipse(sh_center, ao_rx * 0.58 * sc_s, ao_ry * 0.58 * sc_s, Color(0.02, 0.03, 0.03, 0.22 * sh_alpha_mult))

	if not alive and faction == "enemy":
		return

	var ring_rx: float = 34.0 if not is_boss else 178.0
	var ring_ry: float = 15.0 if not is_boss else 70.0
	if is_controlled:
		var ring_a: float = 0.88 if NotifyHub.combat_active else 0.34
		_draw_compass_foot_ring(Vector2.ZERO, ring_rx, ring_ry, Color(0.35, 0.80, 0.68, ring_a), 2.6 if NotifyHub.combat_active else 1.8, NotifyHub.combat_active)
	elif is_box_selected:
		_draw_compass_foot_ring(Vector2.ZERO, ring_rx, ring_ry, Color(0.52, 0.78, 0.92, 0.86), 2.4, true)
	elif is_targeted and faction == "enemy":
		var pulse: float = 0.78 + 0.22 * sin(_pulse_clock * 6.0)
		_draw_compass_foot_ring(Vector2.ZERO, ring_rx + 4.0, ring_ry + 2.0, Color(0.88, 0.28, 0.22, pulse), 3.0, true)
	elif is_hovered:
		_draw_compass_foot_ring(Vector2.ZERO, ring_rx, ring_ry, Color(0.88, 0.74, 0.44, 0.68), 2.0, false)


func _draw_compass_foot_ring(center: Vector2, rx: float, ry: float, col: Color, width: float, show_chevron: bool) -> void:
	_draw_ellipse(center, rx, ry, col, width)
	_draw_ellipse(center, rx * 0.82, ry * 0.82, Color(col.r, col.g, col.b, col.a * 0.38), 1.1)
	for tick_a: float in [0.0, PI * 0.5, PI, PI * 1.5]:
		var p_in: Vector2 = center + Vector2(cos(tick_a) * rx * 0.84, sin(tick_a) * ry * 0.84)
		var p_out: Vector2 = center + Vector2(cos(tick_a) * rx * 1.05, sin(tick_a) * ry * 1.05)
		draw_line(p_in, p_out, Color(col.r, col.g, col.b, col.a * 0.75), 1.6, true)
	if show_chevron:
		var fdir: Vector2 = facing_dir.normalized() if facing_dir.length_squared() > 0.001 else Vector2(1.0, 0.4)
		var fang: float = atan2(fdir.y / maxf(0.25, ry / maxf(1.0, rx)), fdir.x)
		var rim_c: Vector2 = center + Vector2(cos(fang) * rx * 1.04, sin(fang) * ry * 1.04)
		var out_n: Vector2 = Vector2(cos(fang), sin(fang) * 0.52).normalized()
		var tan_n: Vector2 = Vector2(-out_n.y, out_n.x) * (10.0 if is_boss else 5.2)
		var tip_pt: Vector2 = rim_c + out_n * (14.0 if is_boss else 7.2)
		draw_colored_polygon(
			PackedVector2Array([tip_pt, rim_c + tan_n, rim_c - tan_n]),
			Color(minf(1.0, col.r + 0.14), minf(1.0, col.g + 0.12), minf(1.0, col.b + 0.10), col.a)
		)


func _draw_persistent_aura() -> void:
	if _aura_canvas == null or not alive or faction == "npc" or is_assist_standby or use_3d_stage:
		return
	var sc_y: float = absf(_sprite.scale.y) if _sprite != null else 1.0
	var used_xform: bool = false

	# 0. 顾长青本命古剑匣【御剑悬空】随身灵剑（3D 模式下由 ProceduralActor3D 真三维飞剑渲染，此处仅非 3D 回退使用）
	if not use_3d_stage and actor_id == "gu_changqing" and _orbit_sword_tex != null and (NotifyHub.combat_active or has_active_attack_or_cast()):
		var sword_cnt: int = 1
		if bool(CampaignState.world_flags.get("peddler_gem_bought", false)) or not CampaignState.sword_box_slot.is_empty():
			sword_cnt = 2
		if bool(CampaignState.world_flags.get("met_pei_zhao", false)) or CampaignState.cleared_encounters.has("enc_temple_wolves"):
			sword_cnt = 3
		var back_x: float = 1.0 if _flipped_left else -1.0
		var aim_dir: Vector2 = facing_dir.normalized() if facing_dir.length_squared() > 0.001 else Vector2(0.89, 0.45)
		var aim_ang: float = aim_dir.angle()
		var ssz: Vector2 = _orbit_sword_tex.get_size()
		var is_striking: bool = (_one_shot_remaining > 0.0 and (_one_shot_state == "attack_1" or _one_shot_state == "attack_2" or _one_shot_state == "cast_release"))
		for s_idx: int in range(sword_cnt):
			var phase_s: float = _pulse_clock * 2.8 + float(s_idx) * 2.09
			var bob_y: float = sin(phase_s) * 4.5
			var arc_u: float = 0.0 if sword_cnt == 1 else (float(s_idx) / float(sword_cnt - 1) - 0.5)
			var anchor_s: Vector2 = Vector2(
				_visual_root_offset.x + back_x * 36.0 + arc_u * 44.0,
				_visual_root_offset.y - (108.0 + (1.0 - absf(arc_u)) * 18.0) * sc_y + bob_y
			)
			# 背负悬剑阵：平时剑尖斜扬护肩（如青莲剑翼折扇悬空），挥剑瞬间首剑化虹直指敌阵！
			var rot_s: float = -PI * 0.5 + arc_u * 0.54 - back_x * 0.18 + sin(phase_s * 0.7) * 0.04
			var alpha_s: float = 0.96 * stealth_alpha
			if is_striking and s_idx == 0:
				anchor_s = Vector2(_visual_root_offset.x, _visual_root_offset.y - 84.0 * sc_y) + aim_dir * 34.0
				rot_s = aim_ang
				alpha_s = 1.0 * stealth_alpha
			var sc_sw: float = 0.48 * sc_y
			_aura_canvas.draw_set_transform(anchor_s, rot_s, Vector2(sc_sw * 1.16, sc_sw * 1.38))
			used_xform = true
			_aura_canvas.draw_texture_rect(
				_orbit_sword_tex,
				Rect2(-ssz * 0.5, ssz),
				false,
				Color(0.46, 0.98, 0.84, 0.36 * alpha_s)
			)
			_aura_canvas.draw_set_transform(anchor_s, rot_s, Vector2(sc_sw, sc_sw))
			_aura_canvas.draw_texture_rect(
				_orbit_sword_tex,
				Rect2(-ssz * 0.5, ssz),
				false,
				Color(1.0, 1.0, 0.98, alpha_s)
			)

	# 1. 敌方挂载五行母印期间：脚下旋转八卦母印法环，令相生连携清晰可辨！
	if faction == "enemy" and mother_seal_element != "" and mother_seal_timer > 0.0 and _bagua_aura_tex != null:
		var ecol: Color = UIThemeBuilder.get_element_color(mother_seal_element)
		var b_sc: float = 1.24 if is_boss else 0.48
		var fade_m: float = clampf(mother_seal_timer / 0.5, 0.0, 1.0)
		var bsz: Vector2 = _bagua_aura_tex.get_size()
		_aura_canvas.draw_set_transform(Vector2(0.0, 2.0), _pulse_clock * 0.95, Vector2(b_sc, b_sc * 0.44))
		used_xform = true
		_aura_canvas.draw_texture_rect(
			_bagua_aura_tex,
			Rect2(-bsz * 0.5, bsz),
			false,
			Color(ecol.r, ecol.g, ecol.b, 0.42 * fade_m * stealth_alpha)
		)

	# 2. 护体灵罡 / 青莲剑盾 / 烈焰战衣 / 玄龟护主驻留期间：环身旋转青玉莲华护罩与脚下八卦金环！
	if shield > 0.5:
		var breath: float = 0.5 + 0.5 * sin(_pulse_clock * 3.8)
		if _bagua_aura_tex != null:
			var rsz: Vector2 = _bagua_aura_tex.get_size()
			var r_sc: float = (0.40 if sprite_id.begins_with("pet_") else 0.52) * sc_y
			_aura_canvas.draw_set_transform(Vector2(0.0, 3.0), -_pulse_clock * 1.15, Vector2(r_sc, r_sc * 0.44))
			used_xform = true
			_aura_canvas.draw_texture_rect(
				_bagua_aura_tex,
				Rect2(-rsz * 0.5, rsz),
				false,
				Color(0.76, 0.96, 0.88, (0.46 + 0.12 * breath) * stealth_alpha)
			)
			_aura_canvas.draw_arc(Vector2.ZERO, rsz.x * 0.47, 0.0, TAU, 36, Color(0.62, 0.94, 0.82, (0.48 + 0.14 * breath) * stealth_alpha), 3.2)
		if _shield_dome_tex != null:
			var dsz: Vector2 = _shield_dome_tex.get_size()
			var d_sc: float = (0.54 if sprite_id.begins_with("pet_") else 0.70) * sc_y * (0.98 + 0.04 * breath)
			var chest_y: float = -float(_head_top_px) * sc_y * 0.50 + _visual_root_offset.y
			_aura_canvas.draw_set_transform(Vector2(_visual_root_offset.x, chest_y), 0.0, Vector2(d_sc, d_sc))
			used_xform = true
			_aura_canvas.draw_texture_rect(
				_shield_dome_tex,
				Rect2(-dsz * 0.5, dsz),
				false,
				Color(0.86, 1.0, 0.95, (0.24 + 0.07 * breath) * stealth_alpha)
			)

	if used_xform:
		_aura_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


var _cached_top_px_3d: float = -1.0
var _cached_top_scale_3d: float = -1.0


func get_overhead_top_px_3d() -> float:
	if use_3d_stage and _cached_top_px_3d > 24.0 and is_equal_approx(_cached_top_scale_3d, base_scale_mult):
		return _cached_top_px_3d
	if use_3d_stage and stage_3d_ref != null and is_instance_valid(stage_3d_ref) and stage_3d_ref.has_method("get_actor_standing_height_px_3d"):
		var h_px: float = float(stage_3d_ref.call("get_actor_standing_height_px_3d", self))
		if h_px > 24.0:
			_cached_top_px_3d = h_px + 14.0
			_cached_top_scale_3d = base_scale_mult
			return _cached_top_px_3d
	if is_boss or sprite_id == "boss_mist_wolf_king":
		return 184.0
	if sprite_id == "enemy_wood_golem":
		return 162.0
	if sprite_id.begins_with("pet_"):
		return 68.0
	if sprite_id == "enemy_rot_wolf" or sprite_id == "corrupt_wolf":
		return 84.0 * clampf(base_scale_mult, 0.65, 1.35)
	if sprite_id == "training_wooden_dummy":
		return 118.0
	return 124.0 * clampf(base_scale_mult, 0.70, 1.40)


func _get_current_overhead_top_px() -> float:
	if use_3d_stage:
		return get_overhead_top_px_3d()
	var top_px: float = float(_head_top_px)
	var state_anchors_raw: Variant = _sheet_meta.get("state_anchors", null)
	if state_anchors_raw is Dictionary:
		var sa_dict: Dictionary = state_anchors_raw as Dictionary
		var st_raw: Variant = sa_dict.get(_resolve_effective_lookup_key(), null)
		if st_raw is Dictionary:
			var ov_vec: Vector2 = _parse_anchor_offset((st_raw as Dictionary).get("overhead", null), Vector2.INF)
			if ov_vec.is_finite():
				top_px = maxf(top_px, -ov_vec.y)
	return top_px


func _draw_overhead_ui() -> void:
	if _overlay_canvas == null or is_assist_standby:
		return
	# 极简去噪（21-ui-ux-spec.md §3.1.2）：脱战巡逻且未锁定未悬停的普通小怪隐藏头顶血条框，仅在交战/瞄准/悬停或有气泡时浮现！
	if use_3d_stage and faction == "enemy" and alive and not is_boss and not NotifyHub.combat_active and not is_targeted and not is_hovered and not has_active_bark() and hp >= max_hp:
		return
	# 演武三尊木人桩间距仅 64px：仅当前瞄准/悬停中的木人桩显示铭牌，杜绝溅射后相邻桩名牌重叠（AB-17 ⑤）
	if use_3d_stage and sprite_id == "training_wooden_dummy" and alive and not is_targeted and not is_hovered and not has_active_bark():
		return

	# 战败妖物化瘴青紫墨烟升腾消散演出
	if not alive and faction == "enemy":
		if _death_dissolve > 0.0 and _death_dissolve < 1.15:
			var prog: float = _death_dissolve / 1.15
			var wisp_a: float = clampf((1.0 - prog) * 0.72, 0.0, 0.72)
			for wi: int in range(6):
				var seed_f: float = float(wi) * 1.37
				var wx: float = sin(seed_f * 2.3 + prog * 4.0) * (24.0 + float(wi) * 6.0)
				var wy: float = -18.0 - prog * (58.0 + float(wi) * 14.0)
				var wr: float = (12.0 + float(wi % 3) * 5.0) * (1.0 - prog * 0.45)
				_overlay_canvas.draw_circle(Vector2(wx, wy), wr, Color(0.26, 0.19, 0.32, wisp_a))
		return

	var font: Font = UIThemeBuilder.get_bold_font()
	if font == null:
		font = ThemeDB.fallback_font

	var sc_y: float = 1.0 if use_3d_stage else (_sprite.scale.y if _sprite != null else 1.0)
	var top_px_cur: float = _get_current_overhead_top_px()
	var head_y: float = -top_px_cur * sc_y - 10.0 - overhead_y_nudge_px

	# 1. NPC 简化名牌与气泡
	if faction == "npc":
		if is_hovered and not InputRouter.alt_held and not Input.is_key_pressed(KEY_ALT) and InputRouter.current_mode == InputRouter.MODE_WORLD_COMBAT:
			var tw_npc: float = font.get_string_size(display_name, HORIZONTAL_ALIGNMENT_CENTER, -1, 16).x + 20.0
			var nrect: Rect2 = Rect2(-tw_npc * 0.5, head_y - 24.0, tw_npc, 24.0)
			_overlay_canvas.draw_rect(nrect, Color(0.11, 0.10, 0.09, 0.88), true)
			_overlay_canvas.draw_rect(nrect, UIThemeBuilder.COL_BRONZE_DIM, false, 1.5)
			_overlay_canvas.draw_string_outline(font, Vector2(-tw_npc * 0.5 + 10.0, head_y - 6.0), display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 3, Color(0.06, 0.05, 0.04, 0.95))
			_overlay_canvas.draw_string(font, Vector2(-tw_npc * 0.5 + 10.0, head_y - 6.0), display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UIThemeBuilder.COL_XUAN_WARM)
		_draw_bark_bubble(font, head_y - 28.0)
		return

	# 首领交战时屏幕顶部正中已挂载专用【首领血条与护罡/打断牌匾】（对齐母版 B），不在狼首眉心重复糊一层小怪血条框
	if use_3d_stage and is_boss and NotifyHub.combat_active:
		_draw_bark_bubble(font, head_y - 18.0)
		return

	# 2. 战斗头顶姓名板（位于 _overlay_canvas 顶层，绝不被高大精英怪自身头肩遮挡！）
	var bar_w: float = 116.0 if not is_boss else 182.0
	var bar_h: float = 11.0 if not is_boss else 14.0
	var bx: float = -bar_w * 0.5
	var by: float = head_y

	if faction == "enemy":
		var has_cast_line: bool = (is_casting and cast_duration > 0.0) or lockout_timer > 0.0
		var stack_below_by: float = bar_h + (16.0 if ward_max > 0.0 else 5.0) + (22.0 if has_cast_line else 0.0)
		by = -top_px_cur * sc_y - stack_below_by - 8.0 - overhead_y_nudge_px
		var seal_extra_w: float = 82.0 if (mother_seal_element != "" and mother_seal_timer > 0.0) else 8.0
		var vp_sz: Vector2 = get_viewport_rect().size
		if vp_sz.x > 200.0:
			var xform_c: Transform2D = get_global_transform_with_canvas()
			var scr_o: Vector2 = xform_c.origin
			var z_x: float = maxf(0.1, xform_c.get_scale().x)
			var z_y: float = maxf(0.1, xform_c.get_scale().y)
			# 脱战态下若远端未交战敌人处于视口边缘或正被右上角题名区遮蔽（且未被悬停），直接隐去远端浮空名牌
			if not NotifyHub.combat_active and not is_hovered:
				if scr_o.x < 68.0 or scr_o.x > vp_sz.x - 68.0 or scr_o.y < 52.0 or scr_o.y > vp_sz.y - 42.0:
					return
				if scr_o.y + (by - 26.0) * z_y < 114.0 and scr_o.x + (bx + bar_w + seal_extra_w) * z_x > vp_sz.x - 462.0:
					return
			if scr_o.y + (by - 25.0) * z_y < 16.0:
				by = (16.0 - scr_o.y) / z_y + 25.0
			# 避让右上角极简题名与灵石角标（456x112，淘汰已删除的 368x268 小地图幽灵区！）
			if scr_o.y + (by - 25.0) * z_y < 116.0 and scr_o.x + (bx + bar_w + seal_extra_w) * z_x > vp_sz.x - 462.0:
				var cand_bx: float = ((vp_sz.x - 462.0) - scr_o.x) / z_x - bar_w - seal_extra_w
				if cand_bx >= -bar_w * 0.5 - 92.0:
					bx = cand_bx
				else:
					by = (116.0 - scr_o.y) / z_y + 25.0
					bx = clampf(bx, (16.0 - scr_o.x) / z_x, (vp_sz.x - 16.0 - scr_o.x) / z_x - bar_w - seal_extra_w)
			# 避让顶中首领铭牌（Rect2(vp_sz.x*0.5 - 326, 0, 652, 196)，木人桩演武非首领战不驱离名牌）
			var plaque_l: float = vp_sz.x * 0.5 - 326.0
			var plaque_r: float = vp_sz.x * 0.5 + 326.0
			if NotifyHub.combat_active and sprite_id != "training_wooden_dummy" and scr_o.y + (by - 25.0) * z_y < 196.0:
				if scr_o.x + (bx + bar_w + seal_extra_w) * z_x > plaque_l and scr_o.x + (bx - 6.0) * z_x < plaque_r:
					if scr_o.x >= vp_sz.x * 0.5 and (plaque_r + 8.0 + (bar_w + seal_extra_w) * z_x) <= vp_sz.x - 462.0:
						bx = (plaque_r + 8.0 - scr_o.x) / z_x
					elif scr_o.x < vp_sz.x * 0.5 and (plaque_l - 8.0 - (bar_w + seal_extra_w) * z_x) >= 16.0:
						bx = (plaque_l - 8.0 - scr_o.x) / z_x - bar_w - seal_extra_w
					else:
						by = (196.0 - scr_o.y) / z_y + 25.0

		var border_col: Color = UIThemeBuilder.COL_JADE_GREEN
		var border_w: float = 2.0
		if nameplate_threat_state == "amber_warn":
			border_col = Color("#E09A3B")
			border_w = 2.5
		elif nameplate_threat_state == "cinnabar_ot":
			var flash: float = 0.75 + 0.25 * sin(_pulse_clock * 9.0)
			border_col = Color(0.92, 0.26, 0.20, flash)
			border_w = 3.0

		# 名字乌木金边底衬 + >=16px 描边文字，始终随 bx 居中对齐
		var name_w: float = font.get_string_size(display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var name_x: float = bx + (bar_w - name_w) * 0.5
		_overlay_canvas.draw_rect(Rect2(name_x - 7.0, by - 24.0, name_w + 14.0, 20.0), Color(0.08, 0.07, 0.06, 0.86), true)
		_overlay_canvas.draw_rect(Rect2(name_x - 7.0, by - 24.0, name_w + 14.0, 20.0), Color(0.54, 0.44, 0.28, 0.52), false, 1.0)
		_overlay_canvas.draw_string_outline(font, Vector2(name_x, by - 8.0), display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 3, Color(0.06, 0.05, 0.04, 0.96))
		_overlay_canvas.draw_string(font, Vector2(name_x, by - 8.0), display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UIThemeBuilder.COL_XUAN_WARM)

		# 气血条 + 泥金掉血缓降残影条 + 顶部矿物反光高光 + 杀意变色外框
		var hp_ratio: float = clampf(float(hp) / float(maxi(1, max_hp)), 0.0, 1.0)
		var trail_r: float = maxf(hp_ratio, _hp_trail_ratio)
		_overlay_canvas.draw_rect(Rect2(bx - 2.0, by - 2.0, bar_w + 4.0, bar_h + 4.0), Color(0.08, 0.07, 0.07, 0.95), true)
		if trail_r > hp_ratio + 0.005:
			_overlay_canvas.draw_rect(Rect2(bx, by, bar_w * trail_r, bar_h), Color("#F2D99B"), true)
		_overlay_canvas.draw_rect(Rect2(bx, by, bar_w * hp_ratio, bar_h), UIThemeBuilder.COL_CINNABAR_RED, true)
		if hp_ratio > 0.01:
			_overlay_canvas.draw_rect(Rect2(bx, by, bar_w * hp_ratio, 2.5), Color(1.0, 0.84, 0.76, 0.26), true)
		_overlay_canvas.draw_rect(Rect2(bx - 2.0, by - 2.0, bar_w + 4.0, bar_h + 4.0), border_col, false, border_w)

		# 护体灵罡条（含破罡缓降残影条）
		var next_y: float = by + bar_h + 5.0
		if ward_max > 0.0:
			var w_ratio: float = clampf(ward_current / ward_max, 0.0, 1.0)
			var w_trail: float = maxf(w_ratio, _ward_trail_ratio)
			_overlay_canvas.draw_rect(Rect2(bx, next_y, bar_w, 7.0), Color(0.10, 0.12, 0.11, 0.92), true)
			if stagger_timer > 0.0:
				_overlay_canvas.draw_rect(Rect2(bx, next_y, bar_w, 7.0), Color(0.92, 0.72, 0.32, 0.85), true)
			else:
				if w_trail > w_ratio + 0.005:
					_overlay_canvas.draw_rect(Rect2(bx, next_y, bar_w * w_trail, 7.0), Color(0.96, 0.92, 0.78, 0.85), true)
				_overlay_canvas.draw_rect(Rect2(bx, next_y, bar_w * w_ratio, 7.0), UIThemeBuilder.get_element_color(ward_element), true)
			_overlay_canvas.draw_rect(Rect2(bx, next_y, bar_w, 7.0), Color(0.55, 0.48, 0.36, 0.85), false, 1.0)
			next_y += 11.0

		# 吟唱读条（自动适配招式文字总宽，绝不越界溢出！）
		if is_casting and cast_duration > 0.0:
			var c_ratio: float = clampf(cast_progress / cast_duration, 0.0, 1.0)
			var c_col: Color = Color("#D6A85A") if cast_interruptible else Color("#8E2822")
			var c_border: Color = Color("#FCE29C") if cast_interruptible else Color("#D45A52")
			var prefix: String = "[Q断] " if cast_interruptible else "[危] "
			var full_cast_txt: String = prefix + cast_skill_name
			var cast_txt_w: float = font.get_string_size(full_cast_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			var cast_w: float = maxf(bar_w, cast_txt_w + 14.0)
			var cast_x: float = bx + (bar_w - cast_w) * 0.5
			_overlay_canvas.draw_rect(Rect2(cast_x, next_y, cast_w, 18.0), Color(0.10, 0.09, 0.08, 0.95), true)
			_overlay_canvas.draw_rect(Rect2(cast_x + 1.0, next_y + 1.0, (cast_w - 2.0) * c_ratio, 16.0), c_col, true)
			_overlay_canvas.draw_rect(Rect2(cast_x, next_y, cast_w, 18.0), c_border, false, 1.8)
			_overlay_canvas.draw_string_outline(font, Vector2(cast_x + 6.0, next_y + 14.0), full_cast_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0.08, 0.06, 0.05, 0.96))
			_overlay_canvas.draw_string(font, Vector2(cast_x + 6.0, next_y + 14.0), full_cast_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
		elif lockout_timer > 0.0:
			var lk_txt: String = "【破功封脉 %.1fs】" % lockout_timer
			_overlay_canvas.draw_string_outline(font, Vector2(bx, next_y + 14.0), lk_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0.07, 0.05, 0.04, 0.96))
			_overlay_canvas.draw_string(font, Vector2(bx, next_y + 14.0), lk_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UIThemeBuilder.COL_BRONZE_GOLD)

		# 右侧挂载 6 秒【五行母印】古篆大徽章
		if mother_seal_element != "" and mother_seal_timer > 0.0:
			var seal_pos: Vector2 = Vector2(bx + bar_w + 8.0, by - 10.0)
			var tex: Texture2D = _seal_textures.get(mother_seal_element, null) as Texture2D
			if tex != null:
				_overlay_canvas.draw_texture_rect(tex, Rect2(seal_pos, Vector2(34.0, 34.0)), false)
			else:
				_overlay_canvas.draw_rect(Rect2(seal_pos, Vector2(34.0, 34.0)), UIThemeBuilder.get_element_color(mother_seal_element), true)
			var seal_t_txt: String = "%.1fs" % mother_seal_timer
			_overlay_canvas.draw_string_outline(font, seal_pos + Vector2(36.0, 23.0), seal_t_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0.06, 0.05, 0.04, 0.96))
			_overlay_canvas.draw_string(font, seal_pos + Vector2(36.0, 23.0), seal_t_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UIThemeBuilder.get_element_color(mother_seal_element))
	else:
		# 我方小队/灵宠头顶精简血条与护盾条（脱战满血零毒瘴时自动隐去，还古镇澄澈画面）
		if NotifyHub.combat_active or hp < max_hp or miasma_stacks > 0 or shield > 0.5:
			var ally_ratio: float = clampf(float(hp) / float(maxi(1, max_hp)), 0.0, 1.0)
			var ally_trail: float = maxf(ally_ratio, _hp_trail_ratio)
			var a_w: float = 82.0
			var a_x: float = -a_w * 0.5
			_overlay_canvas.draw_rect(Rect2(a_x - 1.5, by - 1.5, a_w + 3.0, 10.0), Color(0.08, 0.08, 0.08, 0.90), true)
			if ally_trail > ally_ratio + 0.005:
				_overlay_canvas.draw_rect(Rect2(a_x, by, a_w * ally_trail, 7.0), Color("#F2D99B"), true)
			_overlay_canvas.draw_rect(Rect2(a_x, by, a_w * ally_ratio, 7.0), Color("#499B6E") if alive else Color("#7A322C"), true)
			_overlay_canvas.draw_rect(Rect2(a_x - 1.5, by - 1.5, a_w + 3.0, 10.0), Color(0.56, 0.48, 0.34, 0.65), false, 1.0)
			if shield > 0.5:
				var sh_ratio: float = clampf(shield / float(maxi(1, max_hp)), 0.0, 1.0)
				_overlay_canvas.draw_rect(Rect2(a_x, by - 4.0, a_w * sh_ratio, 3.0), Color("#8CE0D4"), true)
			if miasma_stacks > 0:
				var mia_txt: String = "瘴×%d" % miasma_stacks
				_overlay_canvas.draw_string_outline(font, Vector2(a_x, by - 6.0), mia_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0.07, 0.05, 0.06, 0.96))
				_overlay_canvas.draw_string(font, Vector2(a_x, by - 6.0), mia_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#C978DF"))

	_draw_bark_bubble(font, by - 28.0)


func _draw_bark_bubble(font: Font, anchor_y: float) -> void:
	if _bark_timer <= 0.0 or _bark_text == "" or _overlay_canvas == null:
		return
	var bark_font: Font = font if font != null else UIThemeBuilder.get_regular_font()
	var fade: float = clampf(_bark_timer / 0.35, 0.0, 1.0)
	var max_content_w: float = 272.0
	var single_w: float = bark_font.get_string_size(_bark_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var wrap_w: float = minf(max_content_w, maxf(116.0, single_w + 8.0))
	var cjk_brk: int = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_GRAPHEME_BOUND
	var msize: Vector2 = bark_font.get_multiline_string_size(_bark_text, HORIZONTAL_ALIGNMENT_LEFT, wrap_w, 16, -1, cjk_brk)
	var box_w: float = wrap_w + 26.0
	var box_h: float = maxf(36.0, msize.y + 18.0)
	var rect: Rect2 = Rect2(-box_w * 0.5, anchor_y - box_h - 8.0, box_w, box_h)

	# 视口左右、顶部与右上极简题名簇安全边界内推（按真实镜头缩放换算，1.35x 绝不跑偏！）
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x > 200.0:
		var xf_b: Transform2D = get_global_transform_with_canvas()
		var scr_origin: Vector2 = xf_b.origin
		var bz_x: float = maxf(0.1, xf_b.get_scale().x)
		var bz_y: float = maxf(0.1, xf_b.get_scale().y)
		if scr_origin.x + rect.position.x * bz_x < 18.0:
			rect.position.x = (18.0 - scr_origin.x) / bz_x
		elif scr_origin.x + rect.end.x * bz_x > vp_size.x - 18.0:
			rect.position.x = (vp_size.x - 18.0 - scr_origin.x) / bz_x - box_w
		if scr_origin.y + rect.position.y * bz_y < 16.0:
			rect.position.y = (16.0 - scr_origin.y) / bz_y
		if scr_origin.y + rect.position.y * bz_y < 116.0 and scr_origin.x + rect.end.x * bz_x > vp_size.x - 462.0:
			rect.position.x = (vp_size.x - 462.0 - scr_origin.x) / bz_x - box_w

	var tail_x: float = clampf(0.0, rect.position.x + 14.0, rect.end.x - 14.0)

	# 高对比不透光熟宣底衬 + 深墨阴影 + 双层乌铜描边 + 指向尾角（叠在浅色茅草屋檐上依然清亮锐利！）
	_overlay_canvas.draw_rect(Rect2(rect.position + Vector2(3.0, 4.0), rect.size), Color(0.04, 0.03, 0.03, 0.64 * fade), true)
	_overlay_canvas.draw_rect(rect, Color(0.97, 0.94, 0.87, 0.99 * fade), true)
	_overlay_canvas.draw_rect(rect, Color(0.26, 0.18, 0.11, 1.0 * fade), false, 2.2)
	_overlay_canvas.draw_rect(Rect2(rect.position + Vector2(3.0, 3.0), rect.size - Vector2(6.0, 6.0)), Color(0.68, 0.54, 0.34, 0.62 * fade), false, 1.0)
	var tail_pts: PackedVector2Array = PackedVector2Array([
		Vector2(tail_x - 7.5, rect.end.y - 1.0),
		Vector2(tail_x + 7.5, rect.end.y - 1.0),
		Vector2(tail_x * 0.4, rect.end.y + 8.0),
	])
	_overlay_canvas.draw_colored_polygon(tail_pts, Color(0.97, 0.94, 0.87, 0.99 * fade))
	_overlay_canvas.draw_line(tail_pts[0], tail_pts[2], Color(0.26, 0.18, 0.11, 1.0 * fade), 2.0)
	_overlay_canvas.draw_line(tail_pts[1], tail_pts[2], Color(0.26, 0.18, 0.11, 1.0 * fade), 2.0)
	_overlay_canvas.draw_multiline_string(
		bark_font,
		Vector2(rect.position.x + 13.0, rect.position.y + 22.0),
		_bark_text,
		HORIZONTAL_ALIGNMENT_LEFT,
		wrap_w,
		16,
		-1,
		Color(0.08, 0.06, 0.04, fade),
		cjk_brk
	)


func _draw_filled_ellipse(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var steps: int = 24
	for i: int in range(steps):
		var a: float = (TAU * float(i)) / float(steps)
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)


func _draw_ellipse(center: Vector2, rx: float, ry: float, col: Color, width: float) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var steps: int = 28
	for i: int in range(steps + 1):
		var a: float = (TAU * float(i)) / float(steps)
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_polyline(pts, col, width, true)
