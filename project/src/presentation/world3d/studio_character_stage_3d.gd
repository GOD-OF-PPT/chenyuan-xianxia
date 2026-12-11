class_name StudioCharacterStage3D
extends Control
## 可复用 3D 高模近景透视影棚舞台组件（AB-19 / AB-20 / TA-14 / TA-15）
## - 封装独立 own_world_3d SubViewport + FOV=28° 透视 Camera3D + 单主光投射阴影 + 柔和上行反光（杜绝三灯叠加死白）
## - 实时开启眼神注视相机（has_gaze_target）与满配 LOD0，不可见自动置 UPDATE_DISABLED 零战斗开销

signal framing_changed(mode: String)

const TripoCharacterRigMod = preload("res://src/presentation/world3d/actors/tripo_character_rig_3d.gd")
const TripoQuadrupedRigMod = preload("res://src/presentation/world3d/actors/tripo_quadruped_rig_3d.gd")

@export var transparent_stage: bool = true
@export var interactive_orbit: bool = false
@export var show_pedestal: bool = false
@export var enable_mouse_parallax: bool = false
@export var viewport_resolution: Vector2i = Vector2i(768, 768)

var _svc: SubViewportContainer = null
var _svp: SubViewport = null
var _world_3d: Node3D = null
var _cam: Camera3D = null
var _key_light: DirectionalLight3D = null
var _rim_light: DirectionalLight3D = null
var _fill_light: DirectionalLight3D = null
var _pedestal_mi: MeshInstance3D = null
var _rig_human: TripoCharacterRig3D = null
var _rig_quad: TripoQuadrupedRig3D = null

var current_actor_id: String = ""
var current_framing: String = "full"

var _orbit_yaw: float = deg_to_rad(18.0)
var _target_yaw: float = deg_to_rad(18.0)
var _cam_pitch: float = deg_to_rad(5.0)
var _cam_dist: float = 3.95
var _target_dist: float = 3.95
var _cam_target_y: float = 0.92
var _target_y: float = 0.92
var _cam_shift_x: float = 0.0
var _target_shift_x: float = 0.0
var _dragging: bool = false
var _last_drag_x: float = 0.0
var _parallax_offset: Vector2 = Vector2.ZERO

var _anim_state: String = "idle"
var _anim_timer: float = 0.0
var _action_hold_timer: float = 0.0
var _combo_idx: int = 1
var _force_unsheathed: int = 1 # 1=持械演武, 0=自动/入鞘
var _frozen: bool = false
var _cutin_push_t: float = 0.0
var _cached_eq_map: Dictionary = {}
var _stage_built: bool = false


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP if interactive_orbit else Control.MOUSE_FILTER_IGNORE
	_build_stage()
	if current_actor_id != "":
		set_actor(current_actor_id, _cached_eq_map)


func _build_stage() -> void:
	if _stage_built:
		return
	_stage_built = true
	if DisplayServer.get_name() == "headless":
		return

	_svc = SubViewportContainer.new()
	_svc.name = "StudioViewportContainer"
	_svc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_svc.stretch = true
	_svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_svc)

	_svp = SubViewport.new()
	_svp.name = "StudioSubViewport"
	_svp.size = viewport_resolution
	_svp.own_world_3d = true
	_svp.transparent_bg = transparent_stage
	_svp.msaa_3d = Viewport.MSAA_4X
	_svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	_svc.add_child(_svp)

	_world_3d = Node3D.new()
	_world_3d.name = "StudioWorld3D"
	_svp.add_child(_world_3d)

	var env: Environment = Environment.new()
	if transparent_stage:
		env.background_mode = Environment.BG_CLEAR_COLOR
	else:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.14, 0.13, 0.12, 1.0)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.88
	env.tonemap_white = 2.8
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.54, 0.58, 0.62)
	env.ambient_light_energy = 0.06
	var wenv: WorldEnvironment = WorldEnvironment.new()
	wenv.environment = env
	_world_3d.add_child(wenv)

	# 单下行暖宣主光（投射面部/衣领自阴影，兼顾白袍/肤色高光留白不过曝死白）
	_key_light = DirectionalLight3D.new()
	_key_light.light_color = Color(1.0, 0.94, 0.86)
	_key_light.light_energy = 0.74
	_key_light.rotation_degrees = Vector3(-34.0, 32.0, 0.0)
	_key_light.shadow_enabled = true
	_key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_key_light.directional_shadow_max_distance = 10.0
	_key_light.shadow_opacity = 0.48
	_key_light.shadow_bias = 0.03
	_world_3d.add_child(_key_light)

	# 唯一上行青岚冷反光（world_l.y < 0.0 -> 走 shader 柔和地面反光分支，保留立面层次）
	_fill_light = DirectionalLight3D.new()
	_fill_light.light_color = Color(0.66, 0.78, 0.84)
	_fill_light.light_energy = 0.18
	_fill_light.rotation_degrees = Vector3(28.0, -48.0, 0.0)
	_fill_light.shadow_enabled = false
	_world_3d.add_child(_fill_light)

	if show_pedestal:
		var ped_mat: StandardMaterial3D = StandardMaterial3D.new()
		ped_mat.albedo_color = Color(0.30, 0.31, 0.30, 0.92)
		ped_mat.roughness = 0.86
		var cyl: CylinderMesh = CylinderMesh.new()
		cyl.top_radius = 0.72
		cyl.bottom_radius = 0.78
		cyl.height = 0.05
		cyl.radial_segments = 48
		_pedestal_mi = MeshInstance3D.new()
		_pedestal_mi.mesh = cyl
		_pedestal_mi.material_override = ped_mat
		_pedestal_mi.position = Vector3(0.0, -0.025, 0.0)
		_world_3d.add_child(_pedestal_mi)

	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.fov = 28.0
	_cam.near = 0.08
	_cam.far = 40.0
	_cam.current = true
	_world_3d.add_child(_cam)
	_update_camera_transform()


func set_actor(actor_id: String, eq_map: Dictionary = {}) -> void:
	_cached_eq_map = eq_map.duplicate(true)
	if not _stage_built:
		_build_stage()
	if DisplayServer.get_name() == "headless" or _world_3d == null:
		current_actor_id = actor_id
		return
	if actor_id == current_actor_id and (_rig_human != null or _rig_quad != null):
		apply_equipment_visuals(_cached_eq_map)
		return

	_clear_current_rig()
	current_actor_id = actor_id
	if actor_id == "":
		return

	if TripoCharacterRigMod.is_available_for(actor_id):
		var rig: TripoCharacterRig3D = TripoCharacterRigMod.new()
		rig.name = "StudioHumanRig"
		_world_3d.add_child(rig)
		if rig.setup_humanoid(actor_id):
			_rig_human = rig
			_rig_human.lod_override = 0 # 近景特写强制满配 LOD0（完整五官/发丝/手指）
			_rig_human.force_unsheathed_override = _force_unsheathed
			if _rig_human.has_method("apply_equipment_visuals"):
				_rig_human.apply_equipment_visuals(_cached_eq_map)
			_rig_human.draw_progress_u = 1.0 if (_force_unsheathed == 1 and _rig_human.weapon_mesh_node != null) else 0.0
			_anim_state = "idle"
			_anim_timer = 0.0
			_action_hold_timer = 0.0
			if _cam != null and is_instance_valid(_cam):
				_rig_human.has_gaze_target = true
				_rig_human.gaze_target_world = _cam.global_position
			_rig_human.force_instant_pose = true
			_rig_human.step_rig("idle", 0.0, 0.0, 1, 0.0, 1.0, 0.0, 0.0)
			_rig_human.force_instant_pose = false
		else:
			rig.queue_free()
	elif TripoQuadrupedRigMod.is_available_for(actor_id):
		var qrig: TripoQuadrupedRig3D = TripoQuadrupedRigMod.new()
		qrig.name = "StudioQuadRig"
		_world_3d.add_child(qrig)
		if qrig.setup_quadruped(actor_id):
			_rig_quad = qrig
			_rig_quad.lod_override = 0
			_anim_state = "idle"
			_anim_timer = 0.0
			_action_hold_timer = 0.0
			_rig_quad.step_rig("idle", 0.0, 0.0, 1, 0.0, 1.0, 0.0)
		else:
			qrig.queue_free()

	set_camera_framing(current_framing, true)


func _clear_current_rig() -> void:
	if _rig_human != null and is_instance_valid(_rig_human):
		_rig_human.queue_free()
	_rig_human = null
	if _rig_quad != null and is_instance_valid(_rig_quad):
		_rig_quad.queue_free()
	_rig_quad = null


func apply_equipment_visuals(eq_map: Dictionary) -> void:
	_cached_eq_map = eq_map.duplicate(true)
	if _rig_human != null and is_instance_valid(_rig_human) and _rig_human.has_method("apply_equipment_visuals"):
		_rig_human.apply_equipment_visuals(_cached_eq_map)


func set_unsheathed_mode(unsheathed: int, snap: bool = false) -> void:
	_force_unsheathed = unsheathed
	if _rig_human != null and is_instance_valid(_rig_human):
		_rig_human.force_unsheathed_override = unsheathed
		if snap:
			_rig_human.draw_progress_u = 1.0 if (unsheathed == 1 and _rig_human.weapon_mesh_node != null) else 0.0


func set_camera_framing(mode: String, snap: bool = false) -> void:
	var changed: bool = (current_framing != mode)
	current_framing = mode
	var h: float = _rig_human.standing_height_m if (_rig_human != null and is_instance_valid(_rig_human)) else (_rig_quad.standing_height_m if (_rig_quad != null and is_instance_valid(_rig_quad)) else 1.78)
	var h_ratio: float = clampf(h / 1.78, 0.55, 1.85)
	match mode:
		"bust":
			_target_y = h * 0.80
			_target_dist = 1.72 * h_ratio
			_cam_pitch = deg_to_rad(2.5)
			_target_shift_x = 0.0
		"title":
			_target_y = h * 0.54
			_target_dist = 3.45 * h_ratio
			_cam_pitch = deg_to_rad(-2.5)
			_target_yaw = deg_to_rad(-16.0)
			_target_shift_x = 0.0
		"cutin":
			_target_y = h * 0.78
			_target_dist = 2.38 * h_ratio
			_cam_pitch = deg_to_rad(-3.5)
			_target_yaw = deg_to_rad(20.0)
			_target_shift_x = 0.0
			_cutin_push_t = 0.0
		"boss_cutin":
			_target_y = h * 0.56
			_target_dist = 4.65 * maxf(1.0, h_ratio)
			_cam_pitch = deg_to_rad(-4.0)
			_target_yaw = deg_to_rad(-32.0)
			_target_shift_x = 0.0
			_cutin_push_t = 0.0
		_: # "full"
			_target_y = h * 0.51
			_target_dist = 3.88 * h_ratio
			_cam_pitch = deg_to_rad(5.5)
			_target_shift_x = 0.0

	if snap:
		_orbit_yaw = _target_yaw
		_cam_dist = _target_dist
		_cam_target_y = _target_y
		_cam_shift_x = _target_shift_x
		_update_camera_transform()
	if changed:
		framing_changed.emit(current_framing)


func play_preview_action(anim_state: String, duration_sec: float = 1.35, combo_stage: int = 1, snap_pose: bool = false) -> void:
	_anim_state = anim_state
	_anim_timer = 0.0
	_action_hold_timer = maxf(0.15, duration_sec)
	_combo_idx = combo_stage
	if _rig_human != null and is_instance_valid(_rig_human):
		_rig_human.force_unsheathed_override = 1
		if snap_pose:
			if _rig_human.weapon_mesh_node != null:
				_rig_human.draw_progress_u = 1.0
			_rig_human.force_instant_pose = true
			_rig_human.step_rig(_anim_state, 0.12, 0.0, _combo_idx, 0.0, 1.0, 0.0, 0.0)
			_rig_human.force_instant_pose = false
			_anim_timer = 0.12
	elif _rig_quad != null and is_instance_valid(_rig_quad) and snap_pose:
		_rig_quad.step_rig(_anim_state, 0.16, 0.0, _combo_idx, 0.0, 1.0, 0.0)
		_anim_timer = 0.16


func trigger_equip_flourish() -> void:
	var st: String = "attack_1"
	if current_actor_id == "pei_zhao":
		st = "pei_thrust"
	elif current_actor_id == "shen_qinghe":
		st = "needle_heal_point"
	play_preview_action(st, 0.85, 1)


func set_frozen(is_frozen: bool) -> void:
	_frozen = is_frozen


func _gui_input(event: InputEvent) -> void:
	if not interactive_orbit:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			_last_drag_x = mb.position.x
			accept_event()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			if current_framing != "bust":
				set_camera_framing("bust", false)
			accept_event()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if current_framing != "full":
				set_camera_framing("full", false)
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var dx: float = mm.position.x - _last_drag_x
		_last_drag_x = mm.position.x
		_target_yaw += dx * 0.011
		_orbit_yaw = _target_yaw
		_update_camera_transform()
		accept_event()


func _process(delta: float) -> void:
	if _svp == null or not is_instance_valid(_svp):
		return
	var vis: bool = is_visible_in_tree()
	if not vis:
		if _svp.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			_svp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	if _svp.render_target_update_mode != SubViewport.UPDATE_ALWAYS:
		_svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS

	var dt: float = 0.0 if _frozen else clampf(delta, 0.0, 0.05)

	if _action_hold_timer > 0.0:
		_action_hold_timer = maxf(0.0, _action_hold_timer - dt)
		if _action_hold_timer <= 0.0:
			_anim_state = "idle"
			_anim_timer = 0.0
			if _rig_human != null and is_instance_valid(_rig_human):
				_rig_human.force_unsheathed_override = _force_unsheathed

	_anim_timer += dt

	if current_framing == "cutin" or current_framing == "boss_cutin":
		_cutin_push_t = minf(1.0, _cutin_push_t + dt * 1.45)

	if enable_mouse_parallax and not SaveManager.reduced_motion and get_viewport() != null:
		var vp_sz: Vector2 = get_viewport_rect().size
		if vp_sz.x > 10.0 and vp_sz.y > 10.0:
			var mpos: Vector2 = get_viewport().get_mouse_position()
			var norm_m: Vector2 = Vector2((mpos.x / vp_sz.x) * 2.0 - 1.0, (mpos.y / vp_sz.y) * 2.0 - 1.0)
			_parallax_offset = _parallax_offset.lerp(norm_m.clamp(Vector2(-1.0, -1.0), Vector2(1.0, 1.0)), clampf(dt * 4.5, 0.0, 1.0))

	if not _dragging:
		_orbit_yaw = lerpf(_orbit_yaw, _target_yaw, clampf(dt * 8.0, 0.0, 1.0))
	_cam_dist = lerpf(_cam_dist, _target_dist, clampf(dt * 8.0, 0.0, 1.0))
	_cam_target_y = lerpf(_cam_target_y, _target_y, clampf(dt * 8.0, 0.0, 1.0))
	_cam_shift_x = lerpf(_cam_shift_x, _target_shift_x, clampf(dt * 8.0, 0.0, 1.0))
	_update_camera_transform()

	if _rig_human != null and is_instance_valid(_rig_human):
		if _cam != null and is_instance_valid(_cam):
			_rig_human.has_gaze_target = (_action_hold_timer <= 0.0)
			_rig_human.gaze_target_world = _cam.global_position
		_rig_human.step_rig(_anim_state, _anim_timer, dt, _combo_idx, 0.0, 1.0, 0.0, 0.0)
	elif _rig_quad != null and is_instance_valid(_rig_quad):
		_rig_quad.step_rig(_anim_state, _anim_timer, dt, _combo_idx, 0.0, 1.0, 0.0)


func _update_camera_transform() -> void:
	if _cam == null or not is_instance_valid(_cam):
		return
	var push_mul: float = (1.0 - 0.14 * _cutin_push_t) if (current_framing == "cutin" or current_framing == "boss_cutin") else 1.0
	var yaw_eff: float = _orbit_yaw + (_parallax_offset.x * deg_to_rad(5.5) if enable_mouse_parallax else 0.0)
	var pitch_eff: float = _cam_pitch + (_parallax_offset.y * deg_to_rad(2.2) if enable_mouse_parallax else 0.0)
	var dist_eff: float = maxf(0.85, _cam_dist * push_mul)
	var tgt: Vector3 = Vector3(_cam_shift_x, _cam_target_y, 0.0)
	var horiz: float = cos(pitch_eff) * dist_eff
	var cam_pos: Vector3 = tgt + Vector3(sin(yaw_eff) * horiz, sin(pitch_eff) * dist_eff, cos(yaw_eff) * horiz)
	if _cam.is_inside_tree():
		_cam.look_at_from_position(cam_pos, tgt, Vector3.UP)
	else:
		_cam.position = cam_pos
