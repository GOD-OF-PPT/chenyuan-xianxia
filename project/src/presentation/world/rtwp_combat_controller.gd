class_name RtwpCombatController
extends Node
## 第三层无缝大地图 RTwP 战斗运行时调度器
## 将世界场景中的 BattleActor 实体与第一层纯规则（StatLedger / FormationRules / RtwpSimStep）桥接，
## 完整实现：combat_delta 与 Space【战术凝时】解耦、明雷视野拉怪与敛息潜行、锁定自动平砍（走A不重置）、
## 1.5s GCD 与 Off-GCD 秒断、Mouseover 悬停施法、五行破罡与相生母印引爆、双阶段雾隐狼王及败北复盘溯源。

signal encounter_cleared(group_id: String, was_boss: bool)
signal party_wiped(recap_data: Dictionary)
signal boss_combat_changed(boss_actor: BattleActor)
signal combat_hud_dirty()
signal ultimate_cutin_triggered(banner_key: String, title_text: String, subtitle_text: String)
signal cinematic_3d_cutin_requested(actor_id: String, anim_state: String, title_text: String, subtitle_text: String, accent_hex: String, zoom_strength: float)
signal skill_slot_rejected(slot_code: String, reason: String)

var audio_director: AudioDirector = null
var ground_vfx: CombatVfxOverlay = null
var sky_vfx: CombatVfxOverlay = null
var ysort_root: Node2D = null
var world_camera: Camera2D = null
var stage_3d: QinglanStage3D = null

## v0.5.0 主控剑修 3D 动作连斩 + 御风瞬身 + Q/E 同伴协战状态
var assist_companion_mode: bool = true
var combo_step: int = 0
var combo_reset_timer: float = 0.0
var combo_swing_cd: float = 0.0
var dash_cd_timer: float = 0.0
var dash_iframe_timer: float = 0.0

## 战场实体注册表
var party_actors: Dictionary = {} # char_id -> BattleActor
var pet_actor: BattleActor = null
var enemy_actors: Array[BattleActor] = []
var obstacle_circles: Array[Dictionary] = [] # [{pos: Vector2, radius: float}]

## 战斗全局状态（严格绑定 combat_delta）
var in_combat: bool = false
var tactical_paused: bool = false
var combat_clock_sec: float = 0.0
var out_of_combat_sec: float = 10.0

var team_attunement: float = 0.0
var preemptive_buff_timer: float = 0.0
var stealth_timer: float = 0.0
var pill_cooldown_timer: float = 0.0
var pill_cooldown_total: float = RtwpSimStep.PILL_TOXICITY_COOLDOWN_SEC
var formation_switch_cd: float = 0.0
var formation_switch_cd_total: float = FormationRules.FORMATION_SWITCH_COOLDOWN_SEC
var party_haste_buff_timer: float = 0.0
var party_haste_buff_val: float = 0.0
var loyal_guard_timer: float = 0.0
var loyal_guard_share: float = 0.50

var _hitstop_timer: float = 0.0
var _minor_hitstop_cd: float = 0.0
var _ult_slowmo_timer: float = 0.0
var _reject_sfx_cd: float = 0.0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.18
var _shake_amplitude: float = 0.0
var _shake_impulse_dir: Vector2 = Vector2.ZERO
var _shake_phase: float = 0.0
var _pending_hits: Array[Dictionary] = []
var _combat_num_side_seq: int = 0
var _last_zone_bounds: Rect2 = Rect2(0.0, 0.0, 2400.0, 1400.0)
var _stunt_used_this_fight: bool = false

## 西北演武空地（非入战零污染木人桩练习区）与待机防脚滑位移死区
const TRAINING_GROUND_RECT: Rect2 = Rect2(596.0, 92.0, 248.0, 164.0)
var dummy_total_hits_received: int = 0
var _in_training_ground_practice: bool = false
var _pre_practice_snap: Dictionary = {}
var _dummy_reset_slip_cd_sec: float = 0.0
var _prev_ctrl_pos_for_follow: Vector2 = Vector2(-99999.0, -99999.0)
var _combat_enemies_slain: int = 0
var _actor_slides: Dictionary = {} # actor_id -> {actor, total_delta, dur, elapsed, prev_u, bounds, afterimage_marks}
var _lmb_buffer_timer: float = 0.0
var _lmb_buffer_aim: Vector2 = Vector2.ZERO
var _wasd_smooth_vel: Vector2 = Vector2.ZERO
var _astar_grid: AStarGrid2D = null
var _astar_obs_sig: int = -1


func _play_ssot_anim(actor: BattleActor, anim_state: String, combo_idx: int = 1) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	var t: Dictionary = AnimClipTiming.get_role_action_timing(actor.sprite_id, anim_state, combo_idx)
	var vis_d: float = maxf(0.16, float(t.get("visual_duration", 0.50)))
	var can_d: float = float(t.get("cancel_sec", vis_d * 0.55))
	actor.play_action_anim(anim_state, vis_d, can_d)


func _combat_num_anchor(actor: BattleActor, extra_y: float = 0.0) -> Vector2:
	# AB-17 ⑤: 返回头顶中轴实测基准点，左右外抛由 NotificationOverlay 单源控制，彻底消除正负抵消！
	var top_px: float = actor.get_overhead_top_px_3d() if actor.has_method("get_overhead_top_px_3d") else (184.0 if actor.is_boss else 124.0)
	return actor.position + Vector2(0.0, -top_px - 8.0 + extra_y)


func _is_training_dummy_unit(u: Dictionary) -> bool:
	return bool(u.get("is_training_dummy", false))


func _is_ctrl_in_training_ground() -> bool:
	var ca: BattleActor = get_controlled_actor()
	return (not in_combat) and ca != null and ca.alive and TRAINING_GROUND_RECT.has_point(ca.position)

## 交互选中与悬停指向
var locked_enemy_id: String = ""
var hovered_ally_id: String = ""
var hovered_world_actor_id: String = ""
var box_selected_ids: Array[String] = []
var auto_attack_enabled: bool = false

## 每个单位的详细战斗状态表 unit_id -> Dictionary
var unit_states: Dictionary = {}
var death_ring_buffer: Array = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	SaveManager.settings_changed.connect(_on_comfort_settings_changed)
	CampaignState.party_updated.connect(_on_campaign_party_updated)


func _exit_tree() -> void:
	Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW)


func _on_campaign_party_updated() -> void:
	if ysort_root != null and not party_actors.is_empty():
		sync_party_roster_in_place()


func _process(delta: float) -> void:
	if InputRouter.current_mode != InputRouter.MODE_WORLD_COMBAT:
		if _shake_timer > 0.0 or (world_camera != null and world_camera.offset != Vector2.ZERO):
			_step_camera_shake(delta)


func _on_comfort_settings_changed() -> void:
	if SaveManager.reduced_motion:
		for pa_var: Variant in party_actors.values():
			var pa: BattleActor = pa_var as BattleActor
			if is_instance_valid(pa):
				pa.clear_hit_flash()
		if pet_actor != null and is_instance_valid(pet_actor):
			pet_actor.clear_hit_flash()
		for ea: BattleActor in enemy_actors:
			if is_instance_valid(ea):
				ea.clear_hit_flash()
	if SaveManager.reduced_motion or SaveManager.screen_shake_pct <= 0.001:
		_hitstop_timer = 0.0
		_shake_timer = 0.0
		_shake_amplitude = 0.0
		if world_camera != null:
			world_camera.offset = Vector2.ZERO


func trigger_hitstop(duration_sec: float, is_major: bool = true) -> void:
	if duration_sec <= 0.0 or SaveManager.reduced_motion or SaveManager.screen_shake_pct <= 0.001:
		return
	if not is_major and _minor_hitstop_cd > 0.0:
		return
	var comfort_scale: float = lerpf(0.65, 1.0, clampf(SaveManager.screen_shake_pct / 0.40, 0.0, 1.0))
	var eff_dur: float = duration_sec * comfort_scale
	_hitstop_timer = maxf(_hitstop_timer, eff_dur)
	if not is_major:
		_minor_hitstop_cd = 0.16


func trigger_camera_shake(amplitude_px: float, duration_sec: float = 0.18, impulse_dir: Vector2 = Vector2.ZERO) -> void:
	if SaveManager.reduced_motion or SaveManager.screen_shake_pct <= 0.001 or world_camera == null:
		_shake_timer = 0.0
		_shake_amplitude = 0.0
		if world_camera != null:
			world_camera.offset = Vector2.ZERO
		return
	var eff_amp: float = clampf(amplitude_px, 0.0, 16.0) * clampf(SaveManager.screen_shake_pct, 0.0, 1.0)
	if eff_amp <= 0.05:
		return
	var cur_amp: float = 0.0
	if _shake_timer > 0.0 and _shake_duration > 0.001:
		var r: float = clampf(_shake_timer / _shake_duration, 0.0, 1.0)
		cur_amp = _shake_amplitude * r * r
	if eff_amp >= cur_amp or _shake_timer <= 0.0:
		_shake_amplitude = eff_amp
		_shake_duration = maxf(0.06, duration_sec)
		_shake_timer = _shake_duration
		_shake_impulse_dir = impulse_dir.normalized() if impulse_dir.length_squared() > 0.001 else Vector2.ZERO


func _step_camera_shake(ui_delta: float) -> void:
	if world_camera == null:
		return
	if SaveManager.reduced_motion or SaveManager.screen_shake_pct <= 0.001:
		_shake_timer = 0.0
		_shake_amplitude = 0.0
		world_camera.offset = Vector2.ZERO
		if stage_3d != null:
			stage_3d.set_camera_shaking(false)
		return
	if _shake_timer <= 0.0:
		if world_camera.offset != Vector2.ZERO:
			world_camera.offset = world_camera.offset.move_toward(Vector2.ZERO, ui_delta * 60.0)
		if stage_3d != null:
			stage_3d.set_camera_shaking(world_camera.offset.length_squared() > 0.01)
		return
	_shake_timer = maxf(0.0, _shake_timer - ui_delta)
	_shake_phase += ui_delta * 46.0
	if _shake_timer <= 0.0:
		world_camera.offset = Vector2.ZERO
		if stage_3d != null:
			stage_3d.set_camera_shaking(false)
		return
	var ratio: float = clampf(_shake_timer / maxf(0.001, _shake_duration), 0.0, 1.0)
	var env: float = ratio * ratio
	var osc: Vector2 = Vector2(sin(_shake_phase * 1.13), cos(_shake_phase * 1.47 + 0.6))
	var kick: Vector2 = _shake_impulse_dir * sin(ratio * PI) * 0.55
	world_camera.offset = (osc * 0.75 + kick) * (_shake_amplitude * env)
	if stage_3d != null:
		stage_3d.set_camera_shaking(true)


func reset_for_zone(p_ysort: Node2D, p_ground_vfx: CombatVfxOverlay, p_sky_vfx: CombatVfxOverlay, p_cam: Camera2D, p_audio: AudioDirector) -> void:
	ysort_root = p_ysort
	ground_vfx = p_ground_vfx
	sky_vfx = p_sky_vfx
	world_camera = p_cam
	audio_director = p_audio

	if ground_vfx != null:
		ground_vfx.clear_all_fx()
	if sky_vfx != null:
		sky_vfx.clear_all_fx()

	_hitstop_timer = 0.0
	_ult_slowmo_timer = 0.0
	_minor_hitstop_cd = 0.0
	_shake_timer = 0.0
	_shake_amplitude = 0.0
	_pending_hits.clear()
	if world_camera != null:
		world_camera.offset = Vector2.ZERO

	in_combat = false
	tactical_paused = false
	InputRouter.combat_engaged = false
	NotifyHub.set_combat_active(false)
	if audio_director != null:
		audio_director.set_tactical_pause_filter(false)
		audio_director.set_combat_engaged(false)

	party_actors.clear()
	pet_actor = null
	enemy_actors.clear()
	obstacle_circles.clear()
	unit_states.clear()
	death_ring_buffer.clear()
	locked_enemy_id = ""
	box_selected_ids.clear()
	auto_attack_enabled = false
	combat_clock_sec = 0.0
	out_of_combat_sec = 10.0
	combo_step = 0
	combo_reset_timer = 0.0
	combo_swing_cd = 0.0
	dash_cd_timer = 0.0
	dash_iframe_timer = 0.0
	dummy_total_hits_received = 0
	_in_training_ground_practice = false
	_pre_practice_snap.clear()
	_dummy_reset_slip_cd_sec = 0.0
	_prev_ctrl_pos_for_follow = Vector2(-99999.0, -99999.0)


func _bind_actor_to_3d(actor: BattleActor, scale_mult: float = 1.0) -> void:
	if stage_3d != null and is_instance_valid(stage_3d):
		actor.enable_3d_stage_mode(stage_3d)
		if not actor.is_assist_standby:
			stage_3d.ensure_actor_3d(actor, scale_mult)
			stage_3d.sync_actor_state_3d(actor, 0.0, 1, 0.0, 1.0, 0)


func set_assist_companion_mode(enabled: bool) -> void:
	assist_companion_mode = enabled
	for cid_v: Variant in party_actors.keys():
		var cid: String = str(cid_v)
		var pa: BattleActor = party_actors[cid] as BattleActor
		if pa != null:
			pa.is_assist_standby = enabled and (cid != "gu_changqing")
			pa.visible = not pa.is_assist_standby
			if not pa.is_assist_standby:
				_bind_actor_to_3d(pa, 1.0)
	if enabled and party_actors.has("gu_changqing"):
		CampaignState.controlled_slot = CampaignState.get_member_formation_slot("gu_changqing")
		for cid2_v: Variant in party_actors.keys():
			var k2: String = str(cid2_v)
			(party_actors[k2] as BattleActor).is_controlled = (k2 == "gu_changqing")


func spawn_party_at(origin_pos: Vector2) -> void:
	if ysort_root == null:
		return
	for old_pa_var: Variant in party_actors.values():
		var old_pa: BattleActor = old_pa_var as BattleActor
		if is_instance_valid(old_pa):
			old_pa.queue_free()
	party_actors.clear()
	CampaignState.recalculate_all_party_stats(false)
	var active_ids: Array[String] = CampaignState.get_active_party_ids()
	var offsets: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(48.0, -24.0),
		Vector2(-52.0, 26.0),
		Vector2(-24.0, -42.0),
	]
	var init_lead_id: String = active_ids[0] if not active_ids.is_empty() else "gu_changqing"
	var c_slot_idx: int = clampi(CampaignState.controlled_slot - 1, 0, 3)
	var saved_slot_cid: String = CampaignState.formation_slots[c_slot_idx]
	if saved_slot_cid != "" and active_ids.has(saved_slot_cid):
		init_lead_id = saved_slot_cid

	for idx: int in range(active_ids.size()):
		var cid: String = active_ids[idx]
		var cdef: Dictionary = DataDB.get_character(cid)
		var mstate: Dictionary = CampaignState.party_members.get(cid, {}) as Dictionary
		var sheet: Dictionary = mstate.get("sheet", {}) as Dictionary
		var actor: BattleActor = BattleActor.new()
		actor.position = origin_pos if (assist_companion_mode and cid != init_lead_id) else (origin_pos + offsets[0 if assist_companion_mode else mini(idx, offsets.size() - 1)])
		actor.setup_actor(cid, "party", DataDB.loc(str(cdef.get("name_key", cid))), str(cdef.get("sprite_id", cid)), 1.0)
		actor.is_assist_standby = assist_companion_mode and (cid != init_lead_id)
		actor.visible = not actor.is_assist_standby
		actor.is_controlled = (cid == init_lead_id)
		ysort_root.add_child(actor)
		_bind_actor_to_3d(actor, 1.0)
		party_actors[cid] = actor
		_init_party_unit_state(cid, actor, mstate, sheet)

	CampaignState.controlled_slot = CampaignState.get_member_formation_slot(init_lead_id)
	sync_pet_actor(origin_pos + Vector2(46.0, 42.0))


func sync_party_roster_in_place() -> void:
	if ysort_root == null:
		return
	var leader_pos: Vector2 = get_controlled_actor_pos()
	CampaignState.recalculate_all_party_stats(false)
	var active_ids: Array[String] = CampaignState.get_active_party_ids()
	for idx: int in range(active_ids.size()):
		var cid: String = active_ids[idx]
		var mstate: Dictionary = CampaignState.party_members.get(cid, {}) as Dictionary
		var sheet: Dictionary = mstate.get("sheet", {}) as Dictionary
		if not party_actors.has(cid):
			var cdef: Dictionary = DataDB.get_character(cid)
			var actor: BattleActor = BattleActor.new()
			actor.position = leader_pos
			actor.setup_actor(cid, "party", DataDB.loc(str(cdef.get("name_key", cid))), str(cdef.get("sprite_id", cid)), 1.0)
			ysort_root.add_child(actor)
			_bind_actor_to_3d(actor, 1.0)
			party_actors[cid] = actor
			_init_party_unit_state(cid, actor, mstate, sheet)
		else:
			var existing: BattleActor = party_actors[cid] as BattleActor
			_bind_actor_to_3d(existing, 1.0)
			_refresh_party_unit_sheet(cid, existing, mstate, sheet, true)

	_ensure_valid_controlled_slot()
	var ctrl_id: String = get_controlled_char_id()
	for cid2_var: Variant in party_actors.keys():
		var cid2: String = str(cid2_var)
		var pa: BattleActor = party_actors[cid2] as BattleActor
		pa.is_controlled = (cid2 == ctrl_id)
		pa.is_assist_standby = assist_companion_mode and (cid2 != ctrl_id)
		pa.visible = not pa.is_assist_standby

	sync_pet_actor(leader_pos + Vector2(46.0, 42.0))
	combat_hud_dirty.emit()


func sync_pet_actor(spawn_pos: Vector2) -> void:
	if ysort_root == null:
		return
	var pid: String = CampaignState.active_pet_id
	if pid == "":
		if pet_actor != null:
			unit_states.erase(pet_actor.actor_id)
			pet_actor.queue_free()
			pet_actor = null
		return

	var pdef: Dictionary = DataDB.get_pet(pid)
	if pdef.is_empty():
		return
	var uid: String = "pet_" + pid
	var same_pet_exists: bool = (pet_actor != null and pet_actor.actor_id == uid)
	var prev_u: Dictionary = (unit_states.get(uid, {}) as Dictionary) if same_pet_exists else {}
	if pet_actor != null and pet_actor.actor_id != uid:
		unit_states.erase(pet_actor.actor_id)
		pet_actor.queue_free()
		pet_actor = null

	var gu_m: Dictionary = CampaignState.party_members.get("gu_changqing", {}) as Dictionary
	var rdef: Dictionary = DataDB.get_realm(str(gu_m.get("realm_id", "mortal")))
	var realm_scale: float = 1.0 + float(int(rdef.get("sub_realm_total_index", 0))) * 0.28
	var max_hp: int = int(round(float(pdef.get("base_hp", 160)) * realm_scale))
	var pwr: float = float(pdef.get("base_power", 20.0)) * realm_scale

	if pet_actor == null:
		pet_actor = BattleActor.new()
		pet_actor.position = spawn_pos
		pet_actor.setup_actor(uid, "pet", DataDB.loc(str(pdef.get("name_key", pid))), str(pdef.get("sprite_id", pid)), 1.0)
		ysort_root.add_child(pet_actor)
	_bind_actor_to_3d(pet_actor, 1.0)

	pet_actor.max_hp = max_hp
	if same_pet_exists and in_combat:
		pet_actor.hp = clampi(pet_actor.hp, 0, max_hp)
		pet_actor.alive = pet_actor.hp > 0
	else:
		pet_actor.hp = maxi(1, int(round(float(max_hp) * clampf(CampaignState.pet_hp_ratio, 0.2, 1.0))))
		pet_actor.alive = true
	unit_states[uid] = {
		"id": uid,
		"pet_def_id": pid,
		"faction": "pet",
		"actor": pet_actor,
		"max_hp": max_hp,
		"hp": pet_actor.hp,
		"power": pwr,
		"attack_interval": float(pdef.get("attack_interval", 1.7)),
		"attack_timer": float(prev_u.get("attack_timer", 0.4)),
		"attack_range_px": float(pdef.get("attack_range_px", 240.0)),
		"move_speed_px": float(pdef.get("move_speed_px", 220.0)),
		"damage_taken_mult": 0.80,
		"threat_mult": 1.35 if pid == "pet_spirit_turtle" else 0.75,
		"is_tank_role": pid == "pet_spirit_turtle",
		"cooldowns": prev_u.get("cooldowns", {}) as Dictionary,
		"cooldown_totals": prev_u.get("cooldown_totals", {}) as Dictionary,
		"shield": float(prev_u.get("shield", 0.0)),
	}


func spawn_enemy_unit(enemy_def_id: String, pos: Vector2, group_id: String, patrol_pts: Array[Vector2] = []) -> BattleActor:
	if ysort_root == null:
		return null
	var edef: Dictionary = DataDB.get_enemy(enemy_def_id)
	if edef.is_empty():
		return null
	var uid: String = "%s_%d" % [enemy_def_id, enemy_actors.size() + 1]
	var is_dummy: bool = bool(edef.get("is_training_dummy", false))
	var is_boss_def: bool = bool(edef.get("is_boss", false))
	var scale_m: float = float(edef.get("scale_mult", 1.55 if is_boss_def else 1.0))
	var actor: BattleActor = BattleActor.new()
	actor.position = pos
	actor.setup_actor(uid, "enemy", DataDB.loc(str(edef.get("name_key", enemy_def_id))), str(edef.get("sprite_id", enemy_def_id)), scale_m)
	actor.is_boss = is_boss_def
	actor.is_elite = bool(edef.get("is_elite", false))
	actor.patrol_points = patrol_pts.duplicate()
	actor.home_pos = pos
	if is_dummy:
		actor.set_facing(Vector2(0.0, 1.0))

	var hp_mult: float = CampaignState.get_difficulty_enemy_hp_mult()
	var dmg_mult: float = CampaignState.get_difficulty_enemy_damage_mult()
	var max_hp: int = maxi(30, int(round(float(edef.get("max_hp", 180)) * hp_mult)))
	var w_max: float = float(edef.get("ward_max", 0.0))
	actor.max_hp = max_hp
	actor.hp = max_hp
	actor.ward_max = w_max
	actor.ward_current = w_max
	actor.ward_element = str(edef.get("ward_element", "none"))

	ysort_root.add_child(actor)
	_bind_actor_to_3d(actor, scale_m)
	enemy_actors.append(actor)

	unit_states[uid] = {
		"id": uid,
		"enemy_def_id": enemy_def_id,
		"edef": edef,
		"group_id": group_id,
		"faction": "enemy",
		"is_training_dummy": is_dummy,
		"dummy_damaged": false,
		"dummy_idle_reset_sec": 0.0,
		"actor": actor,
		"engaged": false,
		"phase": 1,
		"summoned_p1": false,
		"max_hp": max_hp,
		"hp": max_hp,
		"power": float(edef.get("power", 16.0)) * dmg_mult,
		"damage_taken_mult": clampf(100.0 / (100.0 + float(edef.get("defense", 14.0)) / 32.0), 0.45, 1.0),
		"ward_max": w_max,
		"ward_current": w_max,
		"ward_element": actor.ward_element,
		"stagger_timer": 0.0,
		"stun_timer": 0.0,
		"lockout_timer": 0.0,
		"mother_seal_element": "",
		"mother_seal_timer": 0.0,
		"slow_timer": 0.0,
		"slow_pct": 0.0,
		"atk_slow_timer": 0.0,
		"dot_timer": 0.0,
		"dot_dps": 0.0,
		"dot_leech_pct": 0.0,
		"shield": 0.0,
		"attack_interval": float(edef.get("attack_interval", 1.85)),
		"attack_timer": 0.65,
		"attack_range_px": float(edef.get("attack_range_px", 130.0)),
		"move_speed_px": float(edef.get("move_speed_px", 195.0)),
		"aggro_radius_px": float(edef.get("aggro_radius_px", 250.0)),
		"leash_radius_px": float(edef.get("leash_radius_px", 580.0)),
		"vision_type": str(edef.get("vision_type", "circle")),
		"formation_id": str(edef.get("formation_id", "scatter")),
		"threat_table": {},
		"target_id": "",
		"taunt_target_id": "",
		"taunt_timer": 0.0,
		"cooldowns": {},
		"cooldown_totals": {},
		"casting": false,
		"cast_skill_id": "",
		"cast_progress": 0.0,
		"cast_duration": 0.0,
		"cast_interruptible": true,
		"cast_origin": Vector2.ZERO,
		"cast_dir": Vector2.RIGHT,
	}
	return actor


func _init_party_unit_state(cid: String, actor: BattleActor, mstate: Dictionary, sheet: Dictionary) -> void:
	unit_states[cid] = {
		"id": cid,
		"faction": "party",
		"actor": actor,
		"gcd_timer": 0.0,
		"gcd_total": StatLedger.BASE_GCD_SEC,
		"attack_timer": 0.25,
		"aa_flip": false,
		"cooldowns": {},
		"cooldown_totals": {},
		"casting": false,
		"cast_skill_id": "",
		"cast_target_id": "",
		"cast_progress": 0.0,
		"cast_duration": 0.0,
		"queued_slot": "",
		"queued_target_id": "",
		"shield": 0.0,
		"dr_buff_timer": 0.0,
		"dr_buff_pct": 0.0,
		"ward_buff_timer": 0.0,
		"hot_timer": 0.0,
		"hot_hps": 0.0,
		"miasma_stacks": 0,
		"miasma_tick_timer": 0.0,
		"miasma_immune_timer": 0.0,
	}
	_refresh_party_unit_sheet(cid, actor, mstate, sheet)


func _refresh_party_unit_sheet(cid: String, actor: BattleActor, mstate: Dictionary, sheet: Dictionary, is_live_refresh: bool = false) -> void:
	if not unit_states.has(cid):
		return
	var u: Dictionary = unit_states[cid] as Dictionary
	var slot_idx: int = CampaignState.get_member_formation_slot(cid)
	var fdef: Dictionary = DataDB.get_formation(CampaignState.active_formation_id)
	var smod: Dictionary = FormationRules.get_slot_modifiers(fdef, slot_idx)

	u["sheet"] = sheet
	u["slot_index"] = slot_idx
	u["is_tank_role"] = (slot_idx == 2) or (str(mstate.get("active_spec", "spec_a")) == "spec_b" and cid == "gu_changqing")
	actor.role_badge = str(smod.get("role_title", "青龙位"))
	actor.max_hp = int(sheet.get("max_hp", 120))
	actor.max_mp = int(sheet.get("max_mp", 60))
	if is_live_refresh and in_combat:
		actor.hp = clampi(actor.hp, 0, actor.max_hp)
		actor.mp = clampi(actor.mp, 0, actor.max_mp)
	else:
		actor.hp = clampi(int(mstate.get("hp", actor.max_hp)), 0, actor.max_hp)
		actor.mp = clampi(int(mstate.get("mp", actor.max_mp)), 0, actor.max_mp)
	actor.alive = actor.hp > 0


func _ensure_valid_controlled_slot() -> void:
	var packed: Array[int] = get_occupied_formation_slots()
	if packed.is_empty():
		return
	var idx: int = clampi(CampaignState.controlled_slot - 1, 0, 3)
	var cur_cid: String = CampaignState.formation_slots[idx]
	if cur_cid == "" or not party_actors.has(cur_cid):
		CampaignState.controlled_slot = packed[0]


func get_controlled_char_id() -> String:
	var idx: int = clampi(CampaignState.controlled_slot - 1, 0, 3)
	var cid: String = CampaignState.formation_slots[idx]
	if cid != "" and party_actors.has(cid):
		return cid
	var packed: Array[int] = get_occupied_formation_slots()
	if not packed.is_empty():
		return CampaignState.formation_slots[packed[0] - 1]
	for k_var: Variant in party_actors.keys():
		return str(k_var)
	return "gu_changqing"


func get_controlled_actor() -> BattleActor:
	var cid: String = get_controlled_char_id()
	return party_actors.get(cid, null) as BattleActor


func get_controlled_actor_pos() -> Vector2:
	var a: BattleActor = get_controlled_actor()
	return a.position if a != null else Vector2(360.0, 620.0)


func toggle_tactical_pause() -> void:
	if not in_combat and not tactical_paused:
		# 仅在进入战斗时开启战术凝时（避免平时逛街误按空格冻住自己）
		return
	tactical_paused = not tactical_paused
	if audio_director != null:
		audio_director.set_tactical_pause_filter(tactical_paused)
	combat_hud_dirty.emit()


func switch_controlled_party_slot(slot_num: int, center_camera: bool = false) -> void:
	var packed: Array[int] = get_occupied_formation_slots()
	if slot_num < 1 or slot_num > packed.size():
		return
	var resolved_slot: int = packed[slot_num - 1]
	var cid: String = CampaignState.formation_slots[resolved_slot - 1]
	if cid == "" or not party_actors.has(cid):
		return
	var target_pa: BattleActor = party_actors[cid] as BattleActor
	if target_pa == null or not target_pa.alive:
		return
	var prev_pos: Vector2 = get_controlled_actor_pos()
	CampaignState.controlled_slot = resolved_slot
	for k_var: Variant in party_actors.keys():
		var k: String = str(k_var)
		var pa: BattleActor = party_actors[k] as BattleActor
		pa.is_controlled = (k == cid)
		if assist_companion_mode:
			pa.is_assist_standby = (k != cid)
			pa.visible = not pa.is_assist_standby
			if k == cid:
				pa.position = prev_pos
				_bind_actor_to_3d(pa, 1.0)
	if center_camera and world_camera != null:
		world_camera.position = target_pa.position
	combat_hud_dirty.emit()


func switch_controlled_member(cid: String, center_camera: bool = false) -> void:
	if cid == "" or not party_actors.has(cid):
		return
	var f_slot: int = CampaignState.get_member_formation_slot(cid)
	if f_slot < 1:
		return
	var packed_idx: int = get_occupied_formation_slots().find(f_slot) + 1
	if packed_idx >= 1:
		switch_controlled_party_slot(packed_idx, center_camera)


func get_occupied_formation_slots() -> Array[int]:
	var out: Array[int] = []
	for i: int in range(CampaignState.formation_slots.size()):
		var cid: String = CampaignState.formation_slots[i]
		if cid != "" and party_actors.has(cid):
			out.append(i + 1)
	return out


func cycle_tab_enemy_target() -> void:
	var ctrl_pos: Vector2 = get_controlled_actor_pos()
	var casting_candidates: Array[BattleActor] = []
	var normal_candidates: Array[BattleActor] = []
	for ea: BattleActor in enemy_actors:
		if not ea.alive:
			continue
		var eu_t: Dictionary = unit_states.get(ea.actor_id, {}) as Dictionary
		if in_combat and _is_training_dummy_unit(eu_t):
			continue
		if ea.position.distance_to(ctrl_pos) <= 680.0:
			if ea.is_casting and ea.cast_interruptible:
				casting_candidates.append(ea)
			else:
				normal_candidates.append(ea)

	# 优先切正在读琥珀金条的施法怪！
	var ordered: Array[BattleActor] = []
	ordered.append_array(casting_candidates)
	ordered.append_array(normal_candidates)
	if ordered.is_empty():
		return

	var cur_idx: int = -1
	for i: int in range(ordered.size()):
		if ordered[i].actor_id == locked_enemy_id:
			cur_idx = i
			break
	var next_ea: BattleActor = ordered[(cur_idx + 1) % ordered.size()]
	set_locked_enemy(next_ea.actor_id, in_combat)


func set_locked_enemy(enemy_uid: String, enable_auto_atk: bool = false) -> void:
	locked_enemy_id = enemy_uid
	if enable_auto_atk and enemy_uid != "":
		auto_attack_enabled = true
	for ea: BattleActor in enemy_actors:
		ea.is_targeted = (ea.actor_id == locked_enemy_id)
	combat_hud_dirty.emit()


func command_move_selected_to(world_dest: Vector2) -> void:
	var targets: Array[BattleActor] = []
	if not box_selected_ids.is_empty():
		for sid: String in box_selected_ids:
			if party_actors.has(sid):
				targets.append(party_actors[sid] as BattleActor)
			elif pet_actor != null and pet_actor.actor_id == sid:
				targets.append(pet_actor)
	else:
		var ctrl: BattleActor = get_controlled_actor()
		if ctrl != null:
			targets.append(ctrl)

	if targets.is_empty():
		return
	var spread_offsets: Array[Vector2] = [
		Vector2.ZERO,
		Vector2(-44.0, 26.0),
		Vector2(44.0, 26.0),
		Vector2(0.0, 48.0),
	]
	for i: int in range(targets.size()):
		var act: BattleActor = targets[i]
		if not act.alive:
			continue
		var final_dest: Vector2 = _clamp_to_walkable(world_dest + spread_offsets[mini(i, spread_offsets.size() - 1)])
		act.move_waypoint = final_dest
		act.has_move_waypoint = true
		# 移动立即打断该角色未完成的读条并清空超射程待发队列（CB-13 ②/③：零延迟走位躲圈且退还已扣蓝）
		if unit_states.has(act.actor_id):
			var st: Dictionary = unit_states[act.actor_id] as Dictionary
			st["move_path"] = _compute_astar_path(act.position, final_dest)
			st["wp_stuck_timer"] = 0.0
			_clear_unit_skill_queue(st)
			_cancel_unit_cast_with_refund(act.actor_id, act, st)


func _clear_unit_skill_queue(u: Dictionary) -> void:
	u["queued_slot"] = ""
	u["queued_skill_id"] = ""
	u["queued_target_id"] = ""
	u["queued_assist_slot"] = ""
	u["queued_buffer_timer"] = 0.0


func _notify_skill_rejected(slot_code: String, reason: String) -> void:
	if slot_code != "":
		skill_slot_rejected.emit(slot_code, reason)
	if audio_director != null and _reject_sfx_cd <= 0.0:
		_reject_sfx_cd = 0.16
		audio_director.play_sfx("sfx_ui_jade_click", AudioDirector.TIER_C, true, 0.64, -5.5)


func _cancel_unit_cast_with_refund(_cid: String, actor: BattleActor, u: Dictionary) -> void:
	if not bool(u.get("casting", false)):
		return
	var was_pre: bool = bool(u.get("pre_release_started", false))
	u["casting"] = false
	u["pre_release_started"] = false
	actor.is_casting = false
	actor._one_shot_cancel_remaining = 0.0
	actor._one_shot_remaining = 0.0
	var ref_mp: int = int(u.get("cast_refund_mp", 0))
	if ref_mp > 0:
		actor.mp = mini(actor.max_mp, actor.mp + ref_mp)
	var ref_att: float = float(u.get("cast_refund_att", 0.0))
	if ref_att > 0.0:
		team_attunement = minf(RtwpSimStep.MAX_ATTUNEMENT, team_attunement + ref_att)
	u["cast_refund_mp"] = 0
	u["cast_refund_att"] = 0.0
	if was_pre:
		actor.action_anim_timer = 0.0
		actor.action_cancel_timer = 0.0
	combat_hud_dirty.emit()


func activate_stealth_talisman() -> bool:
	if in_combat:
		NotifyHub.push_combat_banner("已入斗法杀局，敛息符无法掩盖气机！", "warn", "none")
		return false
	if CampaignState.get_item_count("item_stealth_talisman") <= 0:
		return false
	CampaignState.remove_item("item_stealth_talisman", 1)
	stealth_timer = 20.0
	if audio_director != null:
		audio_director.play_sfx("sfx_skill_cast_seal", AudioDirector.TIER_A, false)
	NotifyHub.push_explore_slip(tr("ITEM_STEALTH_TALISMAN_NAME"), tr("HUD_STEALTH_ACTIVE"), "stealth")
	combat_hud_dirty.emit()
	return true


## 响应快捷栏按键（1~4, Q, E, R, G, 5, 6, STUNT）
func trigger_hotkey_slot(slot_code: String) -> void:
	var ctrl_id: String = get_controlled_char_id()
	if not unit_states.has(ctrl_id):
		return

	if slot_code == "5" or slot_code == "6":
		if tactical_paused:
			NotifyHub.push_combat_banner("战术凝时期间不可直接服丹，按空格解冻后立即生效！", "warn", "wood")
			_notify_skill_rejected(slot_code, "paused")
			return
		_use_instant_combat_pill(ctrl_id, CampaignState.quick_pill_5_id if slot_code == "5" else CampaignState.quick_pill_6_id)
		return

	var caster_id: String = ctrl_id
	var skill_id: String = ""
	if slot_code == "G":
		if CampaignState.unlocked_bond_ultimates.has("ult_qinglian_sword") or _is_ctrl_in_training_ground():
			skill_id = "ult_qinglian_sword"
		else:
			return
	elif slot_code == "STUNT":
		var stunt_info: Dictionary = get_active_blue_stunt_info()
		skill_id = str(stunt_info.get("skill_id", ""))
		var owner_id: String = str(stunt_info.get("owner_id", ""))
		if owner_id != "" and unit_states.has(owner_id):
			var owner_a: BattleActor = party_actors.get(owner_id, null) as BattleActor
			# 协战待命模式下若特技装在隐身同伴身上，由当前主控代为施展（共享原持有者冷却）
			if owner_a != null and owner_a.alive and not owner_a.is_assist_standby:
				caster_id = owner_id
			else:
				caster_id = ctrl_id
	else:
		var bar: Dictionary = CampaignState.get_member_active_skills(ctrl_id)
		skill_id = str(bar.get(slot_code, ""))

	if skill_id == "":
		return

	var sdef: Dictionary = DataDB.get_skill(skill_id)
	if sdef.is_empty():
		return

	var target_id: String = _resolve_skill_target_id(ctrl_id, sdef)
	var caster_a: BattleActor = party_actors.get(caster_id, null) as BattleActor
	var u: Dictionary = unit_states[caster_id] as Dictionary
	if caster_a == null or not caster_a.alive:
		return

	if tactical_paused:
		# 战术凝时期间：校验施法者存活与资源/冷却后预排下一个技能、目标及 Q/E 协战意图
		var q_cds: Dictionary = u.get("cooldowns", {}) as Dictionary
		if q_cds.has(skill_id):
			_notify_skill_rejected(slot_code, "cooldown")
			return
		if bool(sdef.get("is_blue_stunt", false)):
			var st_owner: String = _resolve_blue_stunt_owner_id(caster_id, skill_id)
			if (unit_states.get(st_owner, {}) as Dictionary).get("cooldowns", {}).has(skill_id):
				_notify_skill_rejected(slot_code, "cooldown")
				return
		var q_mp_cost: int = int(sdef.get("mp_cost", 0))
		if caster_a.mp < q_mp_cost:
			NotifyHub.push_combat_banner("真元不足，解冻前可先预排平砍或灵丹", "warn", "water")
			_notify_skill_rejected(slot_code, "mp")
			return
		var q_att_cost: float = float(sdef.get("attunement_cost", 0.0))
		if q_att_cost > 0.0 and team_attunement < q_att_cost:
			NotifyHub.push_combat_banner("同调气机未满 %.0f 点！" % q_att_cost, "warn", "wood")
			_notify_skill_rejected(slot_code, "attunement")
			return
		u["queued_slot"] = slot_code
		u["queued_skill_id"] = skill_id
		u["queued_target_id"] = target_id
		u["queued_assist_slot"] = slot_code if (assist_companion_mode and ctrl_id == "gu_changqing" and (slot_code == "Q" or slot_code == "E")) else ""
		u["queued_buffer_timer"] = 0.0
		if audio_director != null:
			audio_director.play_sfx("sfx_ui_jade_click", AudioDirector.TIER_B, true)
		combat_hud_dirty.emit()
		return

	if assist_companion_mode and ctrl_id == "gu_changqing" and (slot_code == "Q" or slot_code == "E"):
		var q_cds_live: Dictionary = u.get("cooldowns", {}) as Dictionary
		if q_cds_live.has(skill_id):
			_notify_skill_rejected(slot_code, "cooldown")
			return
		if _try_trigger_companion_assist(slot_code):
			return

	# CB-15: 0.25s 实时技能输入缓冲（仅在公 CD 剩余 <= 0.25s 且个人 CD 与真元/气机就绪时缓存，杜绝 1->2 吞键！）
	var uses_gcd_l: bool = bool(sdef.get("uses_gcd", true))
	var rem_gcd: float = float(u.get("gcd_timer", 0.0))
	if uses_gcd_l and rem_gcd > 0.0:
		var cds_l: Dictionary = u.get("cooldowns", {}) as Dictionary
		var mp_l: int = int(sdef.get("mp_cost", 0))
		var att_l: float = float(sdef.get("attunement_cost", 0.0))
		if rem_gcd <= 0.25 and not cds_l.has(skill_id) and caster_a.mp >= mp_l and team_attunement >= att_l and not bool(u.get("casting", false)):
			u["queued_slot"] = slot_code
			u["queued_skill_id"] = skill_id
			u["queued_target_id"] = target_id
			u["queued_assist_slot"] = ""
			u["queued_buffer_timer"] = 0.28
			return
		_notify_skill_rejected(slot_code, "gcd")
		return

	if not _try_execute_party_skill(caster_id, skill_id, target_id, true):
		# 未入队自动走近射程时给出轻巧拒发反馈
		if str(u.get("queued_skill_id", "")) != skill_id:
			var rej_reason: String = "cooldown" if (u.get("cooldowns", {}) as Dictionary).has(skill_id) else ("mp" if caster_a.mp < int(sdef.get("mp_cost", 0)) else "invalid")
			_notify_skill_rejected(slot_code, rej_reason)


func _start_actor_slide(
	actor: BattleActor,
	delta_2d: Vector2,
	dur_sec: float,
	zone_bounds: Rect2,
	afterimage_marks: Array[float] = []
) -> void:
	if actor == null or not is_instance_valid(actor) or delta_2d.length_squared() < 0.25:
		return
	_actor_slides[actor.actor_id] = {
		"actor": actor,
		"total_delta": delta_2d,
		"dur": maxf(0.06, dur_sec),
		"elapsed": 0.0,
		"prev_u": 0.0,
		"bounds": zone_bounds,
		"dir": delta_2d.normalized(),
		"afterimage_marks": afterimage_marks.duplicate(),
	}


func _step_actor_slides(combat_delta: float, zone_bounds: Rect2) -> void:
	if _actor_slides.is_empty() or combat_delta <= 0.0:
		return
	var done_ids: Array[String] = []
	for aid_v: Variant in _actor_slides.keys():
		var aid: String = str(aid_v)
		var sd: Dictionary = _actor_slides[aid] as Dictionary
		var actor: BattleActor = sd.get("actor", null) as BattleActor
		if actor == null or not is_instance_valid(actor) or not actor.alive:
			done_ids.append(aid)
			continue
		var dur: float = float(sd["dur"])
		var prev_el: float = float(sd["elapsed"])
		var el: float = minf(dur, prev_el + combat_delta)
		sd["elapsed"] = el
		var raw_t: float = clampf(el / dur, 0.0, 1.0)
		var u_now: float = 1.0 - pow(1.0 - raw_t, 3.0) # Crisp cubic ease-out burst
		var du: float = u_now - float(sd["prev_u"])
		sd["prev_u"] = u_now
		var step_v: Vector2 = (sd["total_delta"] as Vector2) * du
		var b_rect: Rect2 = sd.get("bounds", zone_bounds) as Rect2
		if step_v.length_squared() > 0.0001:
			actor.position = _resolve_move_collision(actor.position, actor.position + step_v, b_rect)
		var marks: Array = sd.get("afterimage_marks", []) as Array
		if not marks.is_empty() and stage_3d != null:
			for mi_idx: int in range(marks.size() - 1, -1, -1):
				var mt: float = float(marks[mi_idx])
				if prev_el <= mt and el >= mt:
					stage_3d.spawn_dash_afterimage_3d(actor.position, sd["dir"] as Vector2, actor.sprite_id)
					marks.remove_at(mi_idx)
		if el >= dur - 0.0001:
			done_ids.append(aid)
	for did: String in done_ids:
		_actor_slides.erase(did)


## v0.5.0 鼠标左键指向三段三维流云剑招（惊鸿斜劈 -> 流云旋斩 -> 破竹突刺）
func trigger_lmb_sword_combo(aim_world_pos: Vector2, zone_bounds: Rect2 = Rect2(0.0, 0.0, 2400.0, 1400.0)) -> bool:
	if SaveManager.reduced_motion or SaveManager.screen_shake_pct <= 0.001:
		_hitstop_timer = 0.0
	if tactical_paused or _hitstop_timer > 0.0:
		return false
	var gu: BattleActor = get_controlled_actor()
	if gu == null or not gu.alive:
		return false
	if combo_swing_cd > 0.0:
		# 0.18s combo input buffer so pressing slightly before cancel_sec chains smoothly without clipping current strike!
		if combo_swing_cd <= 0.18:
			_lmb_buffer_timer = 0.18
			_lmb_buffer_aim = aim_world_pos
		return false
	_lmb_buffer_timer = 0.0
	var gu_u: Dictionary = unit_states.get(gu.actor_id, {}) as Dictionary
	_clear_unit_skill_queue(gu_u)
	_cancel_unit_cast_with_refund(gu.actor_id, gu, gu_u)

	combo_step = (combo_step % 3) + 1
	combo_reset_timer = 1.45
	# 防止手动左键连斩与自动平砍同帧叠刀（CB-13 ①）
	var gu_sheet_atk: Dictionary = gu_u.get("sheet", {}) as Dictionary
	gu_u["attack_timer"] = maxf(float(gu_u.get("attack_timer", 0.0)), float(gu_sheet_atk.get("attack_interval", 1.75)) * 0.65)

	var dir: Vector2 = aim_world_pos - gu.position
	if dir.length_squared() < 9.0:
		var locked_e: BattleActor = _find_enemy_actor(locked_enemy_id)
		if locked_e != null and locked_e.alive:
			dir = locked_e.position - gu.position
		else:
			dir = gu.facing_dir
	dir = dir.normalized() if dir.length_squared() > 0.001 else Vector2(1.0, 0.4).normalized()
	gu.set_facing(dir)
	gu.has_move_waypoint = false
	gu.combo_stage_visual = combo_step
	var is_shen_c: bool = (gu.actor_id == "shen_qinghe")
	var is_pei_c: bool = (gu.actor_id == "pei_zhao")
	var atk_anim: String = "attack_2" if combo_step == 2 else ("attack_3" if combo_step >= 3 else "attack_1")
	var c_timing: Dictionary = AnimClipTiming.get_gu_combo(combo_step)
	if is_shen_c:
		atk_anim = "needle_flick_2" if combo_step == 2 else "needle_flick_1"
		c_timing = AnimClipTiming.get_role_action_timing(gu.sprite_id, atk_anim, 1)
	elif is_pei_c:
		atk_anim = "pei_blaze_slash" if combo_step >= 3 else ("attack_2" if combo_step == 2 else "attack_1")
		c_timing = AnimClipTiming.get_role_action_timing(gu.sprite_id, atk_anim, mini(combo_step, 2))
	var vis_dur: float = float(c_timing.get("visual_duration", 0.75 if combo_step == 1 else (0.66 if combo_step == 2 else 1.00)))
	var can_dur: float = float(c_timing.get("cancel_sec", 0.34 if combo_step < 3 else 0.42))
	var hit_delay: float = AnimClipTiming.get_hit_delay_sec(gu.sprite_id, atk_anim, 1 if is_shen_c else (mini(combo_step, 2) if is_pei_c else combo_step))
	# Gate next combo swing strictly at or after cancel_sec & hit contact so Pei's attack_2 (0.307s) is never truncated!
	combo_swing_cd = maxf(maxf(0.28, can_dur), hit_delay + 0.05)
	gu.play_action_anim(atk_anim, vis_dur, can_dur)

	# 踏步平滑突进（0.12s 速度曲线代替 1 帧瞬移，并在剑尖交锋距前止步防撞怀穿模！）
	var lunge_px: float = 0.0 if is_shen_c else (20.0 if combo_step < 3 else 34.0)
	if lunge_px > 0.1:
		for ea_lg: BattleActor in enemy_actors:
			if is_instance_valid(ea_lg) and ea_lg.alive:
				var to_lg: Vector2 = ea_lg.position - gu.position
				var proj_lg: float = to_lg.dot(dir)
				if proj_lg > 0.0:
					var perp_lg: float = absf(to_lg.x * dir.y - to_lg.y * dir.x)
					var stand_off: float = 78.0 + _get_actor_body_pad(ea_lg)
					if perp_lg < stand_off:
						lunge_px = minf(lunge_px, maxf(0.0, proj_lg - stand_off))
	if lunge_px > 2.0:
		_start_actor_slide(gu, dir * lunge_px, 0.12 if combo_step < 3 else 0.15, zone_bounds)

	if audio_director != null:
		if is_shen_c:
			audio_director.play_sfx("sfx_elem_wood", AudioDirector.TIER_A, false, 1.16 if combo_step < 3 else 1.24, -2.5)
		elif is_pei_c:
			audio_director.play_sfx("sfx_elem_fire" if combo_step == 3 else "sfx_auto_slash", AudioDirector.TIER_A, false, 0.84, 1.0)
		else:
			audio_director.play_sfx("sfx_elem_metal" if combo_step == 3 else "sfx_auto_slash", AudioDirector.TIER_A, false, 1.04 if combo_step < 3 else 1.0)

	_pending_hits.append({
		"kind": "lmb_combo",
		"delay": hit_delay,
		"caster_id": gu.actor_id,
		"combo_step": combo_step,
		"dir": dir,
		"zone_bounds": zone_bounds,
	})
	return true


func _execute_pending_lmb_hit(entry: Dictionary, zone_bounds: Rect2) -> void:
	var cid: String = str(entry.get("caster_id", "gu_changqing"))
	var gu: BattleActor = party_actors.get(cid, null) as BattleActor
	if gu == null or not is_instance_valid(gu) or not gu.alive:
		return
	var gu_u: Dictionary = unit_states.get(gu.actor_id, {}) as Dictionary
	var c_step: int = int(entry.get("combo_step", 1))
	var dir: Vector2 = (entry.get("dir", gu.facing_dir) as Vector2).normalized()
	if dir.length_squared() < 0.001:
		dir = Vector2(1.0, 0.4).normalized()

	var is_shen_lmb: bool = (cid == "shen_qinghe")
	var is_pei_lmb: bool = (cid == "pei_zhao")
	var lmb_elem: String = "wood" if is_shen_lmb else ("gold_assist" if is_pei_lmb else "metal")
	gu.active_trail_element = lmb_elem
	if stage_3d != null:
		if is_shen_lmb:
			stage_3d.spawn_flying_sword_3d(gu.position + dir * 18.0, gu.position + dir * 240.0, "wood", 0.16, 0.0, 0.22, "needle")
		else:
			stage_3d.spawn_slash_arc_3d(gu.position, dir, c_step, lmb_elem, gu)
			if c_step == 3:
				stage_3d.spawn_flying_sword_3d(gu.position + dir * 24.0, gu.position + dir * 210.0, lmb_elem)
	if sky_vfx != null:
		sky_vfx.spawn_slash_arc(gu.get_vfx_origin_world("weapon"), dir, "jade_wood" if is_shen_lmb else "ink_cyan", 122.0 if c_step < 3 else 148.0, 0.24, c_step == 2)

	# CB-13 ①: 读取 StatLedger 真实字段（phys_power / spell_power / synergy_dmg_mult），全面继承破境/兵甲/阵法成长
	var sheet: Dictionary = gu_u.get("sheet", {}) as Dictionary
	var pwr: float = float(sheet.get("spell_power", 26.0)) if is_shen_lmb else float(sheet.get("phys_power", 26.0))
	var crit_r: float = float(sheet.get("crit_pct", 0.12))
	var crit_m: float = float(sheet.get("crit_mult", 1.55))
	var w_mult: float = float(sheet.get("ward_break_mult", 1.0))
	var syn_mult: float = float(sheet.get("synergy_dmg_mult", 1.0))
	var threat_m: float = float(sheet.get("threat_mult", 1.0))
	var coeff: float = 0.92 if c_step == 1 else (1.14 if c_step == 2 else 1.48)
	var lmb_ward: float = 9.0 if c_step == 1 else (10.0 if c_step == 2 else 18.0)
	var reach_px: float = 240.0 if is_shen_lmb else (172.0 if c_step < 3 else 218.0)
	var arc_cos: float = -0.15 if c_step == 2 else 0.18
	var g_dir_lmb: Vector2 = GroundMetric.ground_dir_2d(dir)

	var hit_any: bool = false
	var hit_non_dummy: bool = false
	for ea: BattleActor in enemy_actors:
		if not is_instance_valid(ea) or not ea.alive:
			continue
		var eu_l: Dictionary = unit_states.get(ea.actor_id, {}) as Dictionary
		var is_dummy_l: bool = _is_training_dummy_unit(eu_l)
		if in_combat and is_dummy_l:
			continue
		var dist: float = GroundMetric.ground_dist_px(gu.position, ea.position)
		var eff_reach: float = reach_px + _get_actor_body_pad(ea)
		if dist <= eff_reach:
			var g_to_e: Vector2 = GroundMetric.ground_dir_2d(ea.position - gu.position)
			if dist < 56.0 or g_dir_lmb.dot(g_to_e) >= arc_cos:
				hit_any = true
				if not is_dummy_l:
					hit_non_dummy = true
				if locked_enemy_id == "" or not _is_enemy_alive(locked_enemy_id):
					set_locked_enemy(ea.actor_id, not is_dummy_l)
				if stage_3d != null and not is_dummy_l:
					stage_3d.spawn_combat_particles_3d(ea.position, lmb_elem, 12 if c_step < 3 else 18, 0.85 if c_step < 3 else 1.12, "spark")
				_deal_damage_to_enemy(
					gu.actor_id, gu.position, ea, pwr, coeff, lmb_elem,
					lmb_ward, crit_r, crit_m, c_step == 3,
					0.0, w_mult, syn_mult,
					c_step == 3, threat_m, 0.0, ""
				)
				if ea.alive and not ea.is_boss and not is_dummy_l:
					var kb: float = 24.0 if c_step < 3 else 44.0
					_start_actor_slide(ea, dir * kb, 0.14 if c_step < 3 else 0.18, zone_bounds)

	if hit_any:
		gu.mp = mini(gu.max_mp, gu.mp + (3 if c_step < 3 else 6))
		team_attunement = minf(RtwpSimStep.MAX_ATTUNEMENT, team_attunement + (3.0 if c_step < 3 else 6.0))
		if hit_non_dummy and audio_director != null and c_step == 3:
			audio_director.play_sfx("sfx_skill_heavy_impact", AudioDirector.TIER_C)
		trigger_hitstop(0.038 if c_step < 3 else 0.068, c_step == 3)
		trigger_camera_shake(3.2 if c_step < 3 else 6.2, 0.12, dir)


## v0.5.0 Shift 御风瞬身（0.24s 无敌帧 + 平滑 0.18s 御风疾驰轨迹 + 三维青玉残影 + 危招看破回气）
func trigger_dash_evade(aim_world_pos: Vector2 = Vector2.INF, zone_bounds: Rect2 = Rect2(0.0, 0.0, 2400.0, 1400.0)) -> bool:
	if tactical_paused or dash_cd_timer > 0.0:
		return false
	var gu: BattleActor = get_controlled_actor()
	if gu == null or not gu.alive:
		return false

	var move_v: Vector2 = InputRouter.get_movement_vector()
	var dash_dir: Vector2 = move_v
	if dash_dir.length_squared() < 0.01:
		if aim_world_pos.is_finite() and aim_world_pos.distance_to(gu.position) > 8.0:
			dash_dir = (aim_world_pos - gu.position).normalized()
		else:
			dash_dir = gu.facing_dir.normalized() if gu.facing_dir.length_squared() > 0.001 else Vector2.RIGHT

	var gu_u: Dictionary = unit_states.get(gu.actor_id, {}) as Dictionary
	_clear_unit_skill_queue(gu_u)
	_cancel_unit_cast_with_refund(gu.actor_id, gu, gu_u)
	# Shift 闪避立即暂停自动追敌，绝不放手后自动往 Boss 红圈里冲回去（A2）
	auto_attack_enabled = false

	var start_pos: Vector2 = gu.position
	gu.set_facing(dash_dir)
	gu.has_move_waypoint = false
	if stage_3d != null:
		stage_3d.spawn_dash_afterimage_3d(start_pos, dash_dir, gu.sprite_id)
		stage_3d.spawn_dash_afterimage_3d(_clamp_to_walkable(start_pos + dash_dir * 26.0), dash_dir, gu.sprite_id)
	_start_actor_slide(gu, dash_dir * 162.0, 0.18, zone_bounds, [0.07, 0.13])
	gu.play_action_anim("dash", 0.24)

	dash_cd_timer = 0.85
	dash_iframe_timer = 0.26

	if audio_director != null:
		audio_director.play_sfx("sfx_auto_slash", AudioDirector.TIER_B, false, 1.42, -3.5)

	# 检测是否在敌方高危读条圈内触发【剑心看破】完美闪避
	for ea: BattleActor in enemy_actors:
		if ea.alive and ea.is_casting and start_pos.distance_to(ea.position) <= 240.0:
			gu.mp = mini(gu.max_mp, gu.mp + 16)
			team_attunement = minf(RtwpSimStep.MAX_ATTUNEMENT, team_attunement + 12.0)
			NotifyHub.push_combat_banner("【剑心看破】瞬身避锋，真元+16 · 同调+12！", "stunt", "water")
			break
	combat_hud_dirty.emit()
	return true


## v0.5.0 Q（裴照破罡断法）/ E（沈清禾青囊净世）三维天降同伴破招协战
func _try_trigger_companion_assist(slot_code: String) -> bool:
	var gu: BattleActor = party_actors.get("gu_changqing", null) as BattleActor
	if gu == null or not gu.alive:
		return false
	var gu_u: Dictionary = unit_states.get("gu_changqing", {}) as Dictionary
	var gu_bar: Dictionary = CampaignState.get_member_active_skills("gu_changqing")

	if slot_code == "Q" and party_actors.has("pei_zhao"):
		var pei_u: Dictionary = unit_states.get("pei_zhao", {}) as Dictionary
		var q_sk_id: String = str(gu_bar.get("Q", "sk_gu_throat_seal"))
		var gu_cds: Dictionary = gu_u.get("cooldowns", {}) as Dictionary
		if gu_cds.has(q_sk_id):
			return true
		# 优先锁定正在琥珀金读条的敌人！
		var best_e: BattleActor = null
		for ea: BattleActor in enemy_actors:
			if ea.alive and ea.is_casting and ea.cast_interruptible and ea.position.distance_to(gu.position) <= 420.0:
				best_e = ea
				break
		if best_e == null:
			best_e = _find_enemy_actor(locked_enemy_id)
		if best_e == null or not best_e.alive:
			best_e = _pick_ai_enemy_target(gu.position)
		if best_e == null:
			return false

		# 先执行顾长青原 Q 打断技契约结算（确保冷却、打断封脉与 T1-F01-03 100% 一致），再叠加裴照天降震岳协战！
		var ok_q: bool = _try_execute_party_skill("gu_changqing", q_sk_id, best_e.actor_id, true)
		if ok_q:
			var pei_sh: Dictionary = pei_u.get("sheet", {}) as Dictionary
			var pei_pwr: float = maxf(float(pei_sh.get("phys_power", 30.0)), float(pei_sh.get("spell_power", 20.0)))
			var pei_crit: float = float(pei_sh.get("crit_pct", 0.20))
			var pei_crit_m: float = float(pei_sh.get("crit_mult", 1.6))
			var pei_wb_m: float = float(pei_sh.get("ward_break_mult", 1.15)) * 1.20
			var pei_syn_m: float = float(pei_sh.get("synergy_dmg_mult", 1.0))
			var pei_thr_m: float = float(pei_sh.get("threat_mult", 1.5))
			if stage_3d != null:
				stage_3d.spawn_companion_assist_3d("pei_zhao", gu.position, best_e.position)
			if audio_director != null:
				audio_director.play_sfx("sfx_skill_heavy_impact", AudioDirector.TIER_A, false)
			var pei_dummy_only: bool = (not in_combat) and _is_training_dummy_unit(unit_states.get(best_e.actor_id, {}) as Dictionary)
			for ea2: BattleActor in enemy_actors:
				if ea2.alive and ea2.position.distance_to(best_e.position) <= 155.0 + _get_actor_body_pad(ea2):
					var eu2: Dictionary = unit_states.get(ea2.actor_id, {}) as Dictionary
					if pei_dummy_only and not _is_training_dummy_unit(eu2):
						continue
					if in_combat and _is_training_dummy_unit(eu2):
						continue
					if bool(eu2.get("casting", false)) and bool(eu2.get("cast_interruptible", false)):
						var i_res: Dictionary = RtwpSimStep.try_interrupt_cast(
							true,
							true,
							float(eu2.get("ward_max", 0.0)),
							float(eu2.get("ward_current", 0.0))
						)
						if bool(i_res.get("interrupted", false)):
							eu2["casting"] = false
							ea2.is_casting = false
							eu2["lockout_timer"] = float(i_res.get("lockout_sec", 3.0))
							ea2.lockout_timer = float(eu2["lockout_timer"])
							if stage_3d != null:
								stage_3d.spawn_element_spell_3d("interrupt_seal", best_e.position, ea2.position, "gold_assist", 1.10, 0.40)
							_apply_ward_damage_only(eu2, ea2, float(i_res.get("bonus_ward_damage", 35.0)))
					_deal_damage_to_enemy("pei_zhao", best_e.position, ea2, pei_pwr, 1.25, "metal", 52.0, pei_crit, pei_crit_m, false, 0.15, pei_wb_m, pei_syn_m, true, pei_thr_m, 40.0, "")
			trigger_hitstop(0.065, true)
			trigger_camera_shake(6.8, 0.18, Vector2.DOWN)
			NotifyHub.push_combat_banner("【裴照协战 · 玄武震岳】破罡断法！", "stunt", "metal")
		return true

	if slot_code == "E" and party_actors.has("shen_qinghe"):
		var shen_u: Dictionary = unit_states.get("shen_qinghe", {}) as Dictionary
		var e_sk_id: String = str(gu_bar.get("E", "sk_gu_ward_guard"))
		var gu_cds2: Dictionary = gu_u.get("cooldowns", {}) as Dictionary
		if gu_cds2.has(e_sk_id):
			return true
		var e_sdef: Dictionary = DataDB.get_skill(e_sk_id)
		var e_ttype: String = str(e_sdef.get("target_type", "self"))
		var ok_e: bool = false
		if e_ttype == "enemy":
			# CB-13 ③: 顾长青 spec_b 的 E 槽为敌向嘲讽（镇岳喝令）；优先尝试对敌嘲讽，即使周围无敌或超射程仍正常触发沈清禾进画治疗！
			var taunt_tgt: String = _resolve_skill_target_id("gu_changqing", e_sdef)
			var taunt_ea: BattleActor = _find_enemy_actor(taunt_tgt)
			var taunt_rng: float = float(e_sdef.get("range_px", 360.0)) + (_get_actor_body_pad(taunt_ea) if taunt_ea != null else 0.0)
			if taunt_ea != null and taunt_ea.alive and gu.position.distance_to(taunt_ea.position) <= taunt_rng + 32.0:
				ok_e = _try_execute_party_skill("gu_changqing", e_sk_id, taunt_ea.actor_id, true)
			else:
				var e_mp: int = int(e_sdef.get("mp_cost", 0))
				if gu.mp < e_mp:
					NotifyHub.push_combat_banner("真元不足，可服回元灵丹或平砍回气", "warn", "water")
					return true
				gu.mp = maxi(0, gu.mp - e_mp)
				var e_cd: float = float(e_sdef.get("cooldown_sec", 10.0))
				gu_cds2[e_sk_id] = e_cd
				(gu_u.get("cooldown_totals", {}) as Dictionary)[e_sk_id] = e_cd
				ok_e = true
		else:
			ok_e = _try_execute_party_skill("gu_changqing", e_sk_id, "gu_changqing", true)
		if ok_e:
			var shen_sh: Dictionary = shen_u.get("sheet", {}) as Dictionary
			var shen_heal_pwr: float = maxf(float(shen_sh.get("heal_power", 28.0)), float(shen_sh.get("spell_power", 24.0)))
			var shen_atk_pwr: float = maxf(float(shen_sh.get("spell_power", 24.0)), float(shen_sh.get("heal_power", 24.0)))
			var shen_crit: float = float(shen_sh.get("crit_pct", 0.12))
			var shen_crit_m: float = float(shen_sh.get("crit_mult", 1.5))
			var shen_syn_m: float = float(shen_sh.get("synergy_dmg_mult", 1.15))
			var heal_v: int = maxi(42, int(round(float(gu.max_hp) * 0.28 + shen_heal_pwr * 1.15)))
			_apply_ally_heal("gu_changqing", gu, heal_v, true, "shen_qinghe")
			var lotus_pos: Vector2 = gu.position + Vector2(-38.0, 22.0)
			if stage_3d != null:
				stage_3d.spawn_companion_assist_3d("shen_qinghe", gu.position, lotus_pos)
			if audio_director != null:
				audio_director.play_sfx("sfx_heal_chime", AudioDirector.TIER_A, false)
			# 为周围敌人附着 6 秒【苍木母印】，令顾长青接火系剑诀瞬间引爆【木生火·燎原】！
			for ea3: BattleActor in enemy_actors:
				if ea3.alive and ea3.position.distance_to(gu.position) <= 260.0 + _get_actor_body_pad(ea3):
					var eu3: Dictionary = unit_states.get(ea3.actor_id, {}) as Dictionary
					if in_combat and _is_training_dummy_unit(eu3):
						continue
					if (not in_combat) and not _is_training_dummy_unit(eu3):
						continue
					_deal_damage_to_enemy("shen_qinghe", lotus_pos, ea3, shen_atk_pwr, 0.85, "wood", 28.0, shen_crit, shen_crit_m, false, 0.0, 1.0, shen_syn_m, true, 0.5, 0.0, "shen_assist")
			NotifyHub.push_combat_banner("【沈清禾协战 · 青囊灵枢】净瘴回春 · 苍木挂印！", "synergy", "wood")
			combat_hud_dirty.emit()
		return true

	return false


func _is_enemy_alive(uid: String) -> bool:
	var e: BattleActor = _find_enemy_actor(uid)
	return e != null and e.alive


func trigger_pet_manual_skill(pet_slot_idx: int) -> void:
	if tactical_paused or pet_actor == null or not pet_actor.alive:
		return
	var pstate: Dictionary = unit_states.get(pet_actor.actor_id, {}) as Dictionary
	var pdef: Dictionary = DataDB.get_pet(str(pstate.get("pet_def_id", "")))
	var sk_id: String = str(pdef.get("skill_1" if pet_slot_idx == 1 else "skill_2", ""))
	if sk_id == "":
		return
	_execute_pet_skill(pstate, DataDB.get_skill(sk_id))


func try_switch_formation(new_formation_id: String) -> bool:
	if not CampaignState.unlocked_formations.has(new_formation_id):
		return false
	if new_formation_id == CampaignState.active_formation_id:
		return false
	if in_combat and formation_switch_cd > 0.0:
		return false
	CampaignState.set_active_formation(new_formation_id)
	sync_party_roster_in_place()
	if in_combat:
		formation_switch_cd = FormationRules.FORMATION_SWITCH_COOLDOWN_SEC
		formation_switch_cd_total = FormationRules.FORMATION_SWITCH_COOLDOWN_SEC
	if audio_director != null:
		audio_director.play_sfx("sfx_stele_activate", AudioDirector.TIER_A)
	var fdef: Dictionary = DataDB.get_formation(new_formation_id)
	NotifyHub.push_combat_banner("奇门变阵 ·【%s】！" % DataDB.loc(str(fdef.get("name_key", new_formation_id))), "formation", "earth")
	return true


## ==================== 主步进入口（由世界场景每物理帧调用） ====================
func step_world_and_combat(raw_delta: float, zone_bounds: Rect2) -> void:
	_last_zone_bounds = zone_bounds
	var ui_delta: float = raw_delta
	if SaveManager.reduced_motion or SaveManager.screen_shake_pct <= 0.001:
		_hitstop_timer = 0.0
		_ult_slowmo_timer = 0.0
	if _minor_hitstop_cd > 0.0:
		_minor_hitstop_cd = maxf(0.0, _minor_hitstop_cd - ui_delta)
	if _reject_sfx_cd > 0.0:
		_reject_sfx_cd = maxf(0.0, _reject_sfx_cd - ui_delta)

	var in_hitstop: bool = _hitstop_timer > 0.0
	if _hitstop_timer > 0.0:
		_hitstop_timer = maxf(0.0, _hitstop_timer - ui_delta)

	var slowmo_mult: float = 1.0
	if _ult_slowmo_timer > 0.0 and not tactical_paused and not in_hitstop:
		_ult_slowmo_timer = maxf(0.0, _ult_slowmo_timer - ui_delta)
		slowmo_mult = 0.50

	var combat_delta: float = 0.0 if (tactical_paused or in_hitstop) else (raw_delta * slowmo_mult)
	_step_camera_shake(ui_delta)

	if stealth_timer > 0.0 and combat_delta > 0.0:
		stealth_timer = maxf(0.0, stealth_timer - combat_delta)

	# 0. 记录本物理帧步进前各实体坐标，确保无论 WASD、右键路点、脱战跟随还是自动追击均精准驱动跑步步态（彻底根除冰上滑行！）
	var prev_party_pos: Dictionary = {}
	for cid_p_var: Variant in party_actors.keys():
		var cid_p: String = str(cid_p_var)
		var pa_p: BattleActor = party_actors[cid_p] as BattleActor
		if pa_p != null:
			prev_party_pos[cid_p] = pa_p.position
	var prev_pet_pos: Vector2 = pet_actor.position if pet_actor != null else Vector2.ZERO
	var prev_enemy_pos: Dictionary = {}
	for ea_p: BattleActor in enemy_actors:
		if is_instance_valid(ea_p):
			prev_enemy_pos[ea_p.actor_id] = ea_p.position

	# 1. 更新当前主控角色 WASD 走位（带自然加减速、出招硬直降速防滑冰、并立即暂停自动追敌避免松手跑回红圈！）
	var ctrl_actor: BattleActor = get_controlled_actor()
	var move_vec: Vector2 = InputRouter.get_movement_vector()
	var ctrl_moving_wasd: bool = false

	if not tactical_paused and not in_hitstop and ctrl_actor != null and ctrl_actor.alive and move_vec.length_squared() > 0.001:
		ctrl_moving_wasd = true
		ctrl_actor.has_move_waypoint = false
		auto_attack_enabled = false # A2: WASD 主动走位立即停用自动追敌，绝不松手后自动跑回 Boss 红圈
		var ctrl_u: Dictionary = unit_states.get(ctrl_actor.actor_id, {}) as Dictionary
		# 走位立即清空超射程待发队列并中断自身未完成吟唱（退还真元，且绝不重置自动平砍计时器！）
		_clear_unit_skill_queue(ctrl_u)
		_cancel_unit_cast_with_refund(ctrl_actor.actor_id, ctrl_actor, ctrl_u)
		var spd: float = float((ctrl_u.get("sheet", {}) as Dictionary).get("move_speed_px", 220.0))
		if stealth_timer > 0.0:
			spd *= 0.90
		var in_swing_commit: bool = in_combat and ctrl_actor.is_in_attack_commitment()
		if in_swing_commit:
			spd *= 0.35
		var tgt_vel: Vector2 = GroundMetric.step_input_2d(move_vec, spd, 1.0)
		_wasd_smooth_vel = _wasd_smooth_vel.move_toward(tgt_vel, 1450.0 * maxf(0.008, combat_delta))
		var step_wasd: Vector2 = _wasd_smooth_vel * combat_delta
		if not (in_combat and ctrl_actor.has_active_attack_or_cast()) and step_wasd.length_squared() > 1e-8:
			ctrl_actor.set_facing(step_wasd)
		ctrl_actor.position = _resolve_move_collision(ctrl_actor.position, ctrl_actor.position + step_wasd, zone_bounds)
	elif combat_delta > 0.0 and _wasd_smooth_vel.length_squared() > 1.0:
		_wasd_smooth_vel = _wasd_smooth_vel.move_toward(Vector2.ZERO, 1750.0 * combat_delta)
		if not tactical_paused and not in_hitstop and ctrl_actor != null and ctrl_actor.alive and not ctrl_actor.has_move_waypoint and not _actor_slides.has(ctrl_actor.actor_id):
			ctrl_actor.position = _resolve_move_collision(ctrl_actor.position, ctrl_actor.position + _wasd_smooth_vel * combat_delta, zone_bounds)
	elif combat_delta > 0.0:
		_wasd_smooth_vel = Vector2.ZERO

	# 2. 步进所有战斗时钟、平滑突进/击退曲线、明雷视野、AI 与技能结算
	if combat_delta > 0.0:
		_step_actor_slides(combat_delta, zone_bounds)
		if combo_swing_cd > 0.0:
			combo_swing_cd = maxf(0.0, combo_swing_cd - combat_delta)
		if _lmb_buffer_timer > 0.0:
			_lmb_buffer_timer = maxf(0.0, _lmb_buffer_timer - combat_delta)
			if combo_swing_cd <= 0.0 and not tactical_paused and not in_hitstop:
				var buf_aim: Vector2 = _lmb_buffer_aim
				_lmb_buffer_timer = 0.0
				trigger_lmb_sword_combo(buf_aim, zone_bounds)
		if combo_reset_timer > 0.0:
			combo_reset_timer = maxf(0.0, combo_reset_timer - combat_delta)
			if combo_reset_timer <= 0.0:
				combo_step = 0
		if dash_cd_timer > 0.0:
			dash_cd_timer = maxf(0.0, dash_cd_timer - combat_delta)
		if dash_iframe_timer > 0.0:
			dash_iframe_timer = maxf(0.0, dash_iframe_timer - combat_delta)

		_step_global_timers(combat_delta)
		_check_overwatch_aggro_and_leash(combat_delta, zone_bounds)
		_step_party_units(combat_delta, ctrl_moving_wasd, zone_bounds)
		_step_pet_unit(combat_delta, zone_bounds)
		_step_enemy_units(combat_delta, zone_bounds)
		_step_pending_hits(combat_delta, zone_bounds)
		_enforce_party_spacing(combat_delta, zone_bounds)
		_enforce_enemy_surround_spacing(combat_delta, zone_bounds)
		_check_combat_resolution()

	_nameplate_nudge_accum += ui_delta
	if _nameplate_nudge_accum >= 0.08:
		_nameplate_nudge_accum = 0.0
		_update_overhead_nameplate_nudges()
	# 3. 同步地面危招阵纹与凝时走位预览线（即使 Space 凝时也 60fps 实时刷新，同时把粒子锁定为 0.0！）
	_refresh_vfx_overlays(combat_delta, ui_delta)

	# 4. 步进所有实体关键帧与 3D 骨骼状态同步
	var move_eps: float = maxf(0.18, 15.0 * combat_delta)
	var gu_orbit_swords: int = 0
	if in_combat or (ctrl_actor != null and ctrl_actor.has_active_attack_or_cast()):
		gu_orbit_swords = 1
		if bool(CampaignState.world_flags.get("peddler_gem_bought", false)) or not CampaignState.sword_box_slot.is_empty():
			gu_orbit_swords = 2
		if bool(CampaignState.world_flags.get("met_pei_zhao", false)) or CampaignState.cleared_encounters.has("enc_temple_wolves"):
			gu_orbit_swords = 3

	for cid_var: Variant in party_actors.keys():
		var cid: String = str(cid_var)
		var pa: BattleActor = party_actors[cid] as BattleActor
		if pa.is_assist_standby:
			if ctrl_actor != null and not pa.has_move_waypoint:
				pa.position = ctrl_actor.position
			pa.visible = false
			continue
		pa.stealth_alpha = 0.52 if (stealth_timer > 0.0 and not in_combat) else 1.0
		var prev_p: Vector2 = prev_party_pos.get(cid, pa.position) as Vector2
		var moved_now: bool = (combat_delta > 0.0 and pa.position.distance_to(prev_p) > move_eps)
		var is_mov: bool = moved_now or (combat_delta <= 0.0 and pa.has_move_waypoint)
		pa.step_visuals(combat_delta, ui_delta, is_mov)
		if stage_3d != null:
			stage_3d.sync_actor_state_3d(pa, combat_delta, pa.combo_stage_visual, pa.get_hit_flash_ratio(), pa.stealth_alpha, gu_orbit_swords if cid == "gu_changqing" else 0)

	if pet_actor != null:
		pet_actor.stealth_alpha = 0.52 if (stealth_timer > 0.0 and not in_combat) else 1.0
		var pet_moved: bool = (combat_delta > 0.0 and pet_actor.position.distance_to(prev_pet_pos) > move_eps) or (combat_delta <= 0.0 and pet_actor.has_move_waypoint)
		pet_actor.step_visuals(combat_delta, ui_delta, pet_moved)
		if stage_3d != null:
			stage_3d.sync_actor_state_3d(pet_actor, combat_delta, 1, pet_actor.get_hit_flash_ratio(), pet_actor.stealth_alpha, 0)

	for ea: BattleActor in enemy_actors:
		if is_instance_valid(ea):
			var eu: Dictionary = unit_states.get(ea.actor_id, {}) as Dictionary
			var prev_ep: Vector2 = prev_enemy_pos.get(ea.actor_id, ea.position) as Vector2
			var ea_moved: bool = bool(eu.get("is_moving", false)) or (combat_delta > 0.0 and ea.position.distance_to(prev_ep) > move_eps)
			ea.step_visuals(combat_delta, ui_delta, ea_moved)
			if stage_3d != null:
				var e_alpha: float = 1.0 if ea.alive else clampf(1.0 - (ea._death_dissolve / 1.15), 0.0, 1.0)
				stage_3d.sync_actor_state_3d(ea, combat_delta, 1, ea.get_hit_flash_ratio(), e_alpha, 0)

	if stage_3d != null:
		var lpos: Vector2 = ctrl_actor.position if ctrl_actor != null else Vector2(960.0, 540.0)
		var lalive: bool = ctrl_actor != null and ctrl_actor.alive
		stage_3d.step_stage_3d(combat_delta, ui_delta, lpos, lalive, tactical_paused or in_hitstop)

	if ctrl_actor != null:
		CampaignState.saved_player_pos = ctrl_actor.position


func _dispatch_pending_hit(hit_d: Dictionary, zone_bounds: Rect2) -> void:
	var kind: String = str(hit_d.get("kind", ""))
	var zb: Rect2 = hit_d.get("zone_bounds", zone_bounds) as Rect2
	if kind == "lmb_combo":
		_execute_pending_lmb_hit(hit_d, zb)
	elif kind == "party_skill_launch":
		_execute_pending_party_skill_launch(hit_d)
	elif kind == "party_skill":
		_execute_pending_party_skill_hit(hit_d)
	elif kind == "party_support":
		_execute_pending_party_support(hit_d)
	elif kind == "party_taunt":
		_execute_pending_party_taunt(hit_d)
	elif kind == "party_auto":
		_execute_pending_party_auto_hit(hit_d)
	elif kind == "pet_auto":
		_execute_pending_pet_auto_hit(hit_d)
	elif kind == "pet_skill":
		_execute_pending_pet_skill_hit(hit_d)
	elif kind == "enemy_auto":
		_execute_pending_enemy_auto_hit(hit_d)
	elif kind == "enemy_cast_finish":
		_execute_pending_enemy_cast_finish(hit_d)


func _step_pending_hits(dt: float, zone_bounds: Rect2) -> void:
	if _pending_hits.is_empty():
		return
	var ready: Array[Dictionary] = []
	var keep: Array[Dictionary] = []
	for item: Dictionary in _pending_hits:
		var rem: float = float(item.get("delay", 0.0)) - dt
		item["delay"] = rem
		if rem <= 0.0001:
			ready.append(item)
		else:
			keep.append(item)
	_pending_hits = keep
	for hit_d: Dictionary in ready:
		_dispatch_pending_hit(hit_d, zone_bounds)


func flush_pending_hits(zone_bounds: Rect2 = Rect2(0.0, 0.0, 2400.0, 1400.0)) -> void:
	var batch: Array[Dictionary] = _pending_hits.duplicate()
	_pending_hits.clear()
	for hit_d: Dictionary in batch:
		_dispatch_pending_hit(hit_d, zone_bounds)


func _step_global_timers(dt: float) -> void:
	if in_combat:
		combat_clock_sec += dt
		out_of_combat_sec = 0.0
	else:
		out_of_combat_sec += dt
	_dummy_reset_slip_cd_sec = maxf(0.0, _dummy_reset_slip_cd_sec - dt)

	var in_tg: bool = _is_ctrl_in_training_ground()
	if in_tg and not _in_training_ground_practice:
		_in_training_ground_practice = true
		var mp_snap: Dictionary = {}
		var hp_snap: Dictionary = {}
		for cid_s_var: Variant in party_actors.keys():
			var cid_s: String = str(cid_s_var)
			var pa_s: BattleActor = party_actors[cid_s] as BattleActor
			if pa_s != null:
				mp_snap[cid_s] = pa_s.mp
				hp_snap[cid_s] = pa_s.hp
		_pre_practice_snap = {
			"team_attunement": team_attunement,
			"mp": mp_snap,
			"hp": hp_snap,
		}
	elif (not in_tg) and _in_training_ground_practice:
		_in_training_ground_practice = false
		if not in_combat:
			team_attunement = float(_pre_practice_snap.get("team_attunement", 0.0))
			var mp_restore: Dictionary = _pre_practice_snap.get("mp", {}) as Dictionary
			for cid_r_var: Variant in party_actors.keys():
				var cid_r: String = str(cid_r_var)
				var pa_r: BattleActor = party_actors[cid_r] as BattleActor
				if pa_r != null:
					pa_r.mp = maxi(pa_r.mp, int(mp_restore.get(cid_r, pa_r.mp)))
					var ur: Dictionary = unit_states.get(cid_r, {}) as Dictionary
					(ur.get("cooldowns", {}) as Dictionary).clear()
					(ur.get("cooldown_totals", {}) as Dictionary).clear()
					ur["gcd_timer"] = 0.0
					ur["shield"] = 0.0
					pa_r.shield = 0.0
			if locked_enemy_id != "":
				var le_r: Dictionary = unit_states.get(locked_enemy_id, {}) as Dictionary
				if _is_training_dummy_unit(le_r):
					set_locked_enemy("", false)
					auto_attack_enabled = false
		_pre_practice_snap.clear()

	if _in_training_ground_practice:
		team_attunement = minf(RtwpSimStep.MAX_ATTUNEMENT, team_attunement + 48.0 * dt)
		for cid_p_var: Variant in party_actors.keys():
			var cid_p: String = str(cid_p_var)
			var pa_p: BattleActor = party_actors[cid_p] as BattleActor
			if pa_p != null and pa_p.alive and pa_p.mp < pa_p.max_mp:
				pa_p.mp = mini(pa_p.max_mp, pa_p.mp + maxi(1, int(round(45.0 * dt))))

	if preemptive_buff_timer > 0.0:
		preemptive_buff_timer = maxf(0.0, preemptive_buff_timer - dt)
	if pill_cooldown_timer > 0.0:
		pill_cooldown_timer = maxf(0.0, pill_cooldown_timer - dt)
	if formation_switch_cd > 0.0:
		formation_switch_cd = maxf(0.0, formation_switch_cd - dt)
	if party_haste_buff_timer > 0.0:
		party_haste_buff_timer = maxf(0.0, party_haste_buff_timer - dt)
		if party_haste_buff_timer <= 0.0:
			party_haste_buff_val = 0.0
	if loyal_guard_timer > 0.0:
		loyal_guard_timer = maxf(0.0, loyal_guard_timer - dt)

	# 脱战满 3 秒自然回血回真元
	if not in_combat and not _in_training_ground_practice and out_of_combat_sec >= 3.0:
		for cid_var: Variant in party_actors.keys():
			var cid: String = str(cid_var)
			var pa: BattleActor = party_actors[cid] as BattleActor
			if not pa.alive:
				continue
			var u: Dictionary = unit_states[cid] as Dictionary
			var sh: Dictionary = u.get("sheet", {}) as Dictionary
			var hp_reg: float = float(sh.get("ooc_hp_regen_per_sec", 8.0)) * dt * 2.2
			var mp_reg: float = float(sh.get("ooc_mp_regen_per_sec", 6.0)) * dt * 2.5
			if pa.hp < pa.max_hp:
				pa.hp = mini(pa.max_hp, pa.hp + maxi(1, int(round(hp_reg))))
			if pa.mp < pa.max_mp:
				pa.mp = mini(pa.max_mp, pa.mp + maxi(1, int(round(mp_reg))))
			var mstate: Dictionary = CampaignState.party_members.get(cid, {}) as Dictionary
			mstate["hp"] = pa.hp
			mstate["mp"] = pa.mp


func _check_overwatch_aggro_and_leash(dt: float, zone_bounds: Rect2) -> void:
	var active_party_list: Array[BattleActor] = []
	for cid_var: Variant in party_actors.keys():
		var pa: BattleActor = party_actors[str(cid_var)] as BattleActor
		if pa.alive and not pa.is_assist_standby:
			active_party_list.append(pa)
	if active_party_list.is_empty():
		return

	var stealth_mult: float = 0.30 if stealth_timer > 0.0 else 1.0

	for ea: BattleActor in enemy_actors:
		if not ea.alive:
			continue
		var eu: Dictionary = unit_states.get(ea.actor_id, {}) as Dictionary
		if _is_training_dummy_unit(eu):
			eu["engaged"] = false
			eu["is_moving"] = false
			ea.position = ea.home_pos
			continue
		var engaged: bool = bool(eu.get("engaged", false))

		if not engaged:
			# 110 巡逻移动
			if ea.patrol_points.size() >= 2:
				var pt_target: Vector2 = ea.patrol_points[ea.patrol_index]
				var to_pt: Vector2 = pt_target - ea.position
				if to_pt.length() <= 14.0:
					ea.patrol_index = (ea.patrol_index + 1) % ea.patrol_points.size()
					eu["is_moving"] = false
				else:
					var dir_p: Vector2 = to_pt.normalized()
					ea.set_facing(dir_p)
					var step_p: Vector2 = GroundMetric.step_toward_2d(to_pt, float(eu.get("move_speed_px", 170.0)) * 0.68, dt)
					ea.position = _resolve_move_collision(ea.position, ea.position + step_p, zone_bounds)
					eu["is_moving"] = true
			else:
				var back_home: Vector2 = ea.home_pos - ea.position
				if back_home.length() > 16.0:
					var dir_h: Vector2 = back_home.normalized()
					ea.set_facing(dir_h)
					ea.position += GroundMetric.step_toward_2d(back_home, 220.0, dt)
					eu["is_moving"] = true
				else:
					eu["is_moving"] = false

			# 视野警戒检测（含障碍柱遮挡 Line of Sight 判断！）
			var eff_aggro: float = float(eu.get("aggro_radius_px", 250.0)) * (1.0 if ea.is_boss else stealth_mult)
			var vtype: String = str(eu.get("vision_type", "circle"))
			for pa2: BattleActor in active_party_list:
				var dist: float = ea.position.distance_to(pa2.position)
				if dist > eff_aggro:
					continue
				if _is_line_of_sight_blocked(ea.position, pa2.position):
					continue
				if vtype == "cone_120" and dist > eff_aggro * 0.48:
					var to_ally: Vector2 = (pa2.position - ea.position).normalized()
					if ea.facing_dir.dot(to_ally) < 0.35:
						continue
				_engage_enemy_group(str(eu.get("group_id", "")), pa2.actor_id, false)
				break
		else:
			# 牵引边界（Leash）脱战归位检测
			var leash_r: float = float(eu.get("leash_radius_px", 580.0))
			if ea.position.distance_to(ea.home_pos) > leash_r:
				_reset_enemy_leash(eu, ea)


func _is_line_of_sight_blocked(a: Vector2, b: Vector2) -> bool:
	var seg: Vector2 = b - a
	var seg_len_sq: float = seg.length_squared()
	if seg_len_sq < 1.0:
		return false
	for obs: Dictionary in obstacle_circles:
		var c: Vector2 = obs.get("pos", Vector2.ZERO) as Vector2
		var r: float = float(obs.get("radius", 40.0)) * 0.85
		var t: float = clampf((c - a).dot(seg) / seg_len_sq, 0.0, 1.0)
		var closest: Vector2 = a + seg * t
		if closest.distance_to(c) < r:
			return true
	return false


func engage_enemy_group(group_id: String, initial_target_id: String, is_preemptive_pull: bool) -> void:
	_engage_enemy_group(group_id, initial_target_id, is_preemptive_pull)


func _engage_enemy_group(group_id: String, initial_target_id: String, is_preemptive_pull: bool) -> void:
	if group_id == "tingyu_training_dummies":
		return
	var matched_non_dummy: bool = false
	for ea_chk: BattleActor in enemy_actors:
		if not ea_chk.alive:
			continue
		var eu_chk: Dictionary = unit_states.get(ea_chk.actor_id, {}) as Dictionary
		if not _is_training_dummy_unit(eu_chk) and str(eu_chk.get("group_id", "")) == group_id:
			matched_non_dummy = true
			break
	if not matched_non_dummy:
		return
	var newly_entered: bool = not in_combat
	var boss_found: BattleActor = null

	for ea: BattleActor in enemy_actors:
		if not ea.alive:
			continue
		var eu: Dictionary = unit_states.get(ea.actor_id, {}) as Dictionary
		if _is_training_dummy_unit(eu):
			continue
		if str(eu.get("group_id", "")) == group_id or ea.position.distance_to(get_controlled_actor_pos()) < 260.0 and str(eu.get("group_id", "")) == group_id:
			if not bool(eu.get("engaged", false)):
				eu["engaged"] = true
				var tbl: Dictionary = eu.get("threat_table", {}) as Dictionary
				# 初始给 2 号玄武位一定天然接怪注意，方便主坦稳接
				for cid_var: Variant in party_actors.keys():
					var cid: String = str(cid_var)
					var pu: Dictionary = unit_states[cid] as Dictionary
					tbl[cid] = 28.0 if bool(pu.get("is_tank_role", false)) else 10.0
				tbl[initial_target_id] = float(tbl.get(initial_target_id, 10.0)) + 25.0
				eu["target_id"] = initial_target_id
			if ea.is_boss:
				boss_found = ea

	stealth_timer = 0.0
	if newly_entered:
		in_combat = true
		combat_clock_sec = 0.0
		_combat_enemies_slain = 0
		_stunt_used_this_fight = false
		death_ring_buffer.clear()
		InputRouter.combat_engaged = true
		NotifyHub.set_combat_active(true)
		if is_preemptive_pull:
			preemptive_buff_timer = RtwpSimStep.PREEMPTIVE_PULL_DURATION_SEC
			NotifyHub.push_combat_banner(tr("HUD_PREEMPTIVE_BUFF"), "preemptive", "metal")
		if audio_director != null:
			if boss_found != null:
				audio_director.play_special_bgm("res://assets/audio/bgm/bgm_boss_wolf_king.ogg", "boss_wolf")
			else:
				audio_director.set_combat_engaged(true)

	if boss_found != null:
		boss_combat_changed.emit(boss_found)
		NotifyHub.push_combat_banner("【古窟妖尊 · %s】腐木瘴威临世，留心 Q 破招打断！" % boss_found.display_name, "boss_phase", "wood")
	if locked_enemy_id == "":
		cycle_tab_enemy_target()
	auto_attack_enabled = true
	combat_hud_dirty.emit()


func _reset_enemy_leash(eu: Dictionary, ea: BattleActor) -> void:
	eu["engaged"] = false
	eu["casting"] = false
	eu["post_cast_telegraph"] = false
	eu["pre_release_started"] = false
	eu["threat_table"] = {}
	eu["target_id"] = ""
	eu["phase"] = 1
	eu["summoned_p1"] = false
	eu["cast_gap_timer"] = 0.0
	eu["dot_timer"] = 0.0
	eu["slow_timer"] = 0.0
	eu["atk_slow_timer"] = 0.0
	eu["lockout_timer"] = 0.0
	eu["taunt_timer"] = 0.0
	eu["stun_timer"] = 0.0
	eu["mother_seal_element"] = ""
	eu["mother_seal_timer"] = 0.0
	eu["hp"] = int(eu.get("max_hp", 200))
	eu["ward_current"] = float(eu.get("ward_max", 0.0))
	eu["stagger_timer"] = 0.0
	ea.hp = int(eu["hp"])
	ea.ward_current = float(eu["ward_current"])
	ea.stagger_timer = 0.0
	ea.lockout_timer = 0.0
	ea.mother_seal_element = ""
	ea.mother_seal_timer = 0.0
	ea.nameplate_threat_state = "jade_safe"
	ea.is_casting = false
	ea.cast_anim_state = "cast_loop"
	var kept_hits: Array[Dictionary] = []
	for h_item: Dictionary in _pending_hits:
		if str(h_item.get("enemy_id", "")) != ea.actor_id:
			kept_hits.append(h_item)
	_pending_hits = kept_hits


func _step_party_units(dt: float, _ctrl_moving_wasd: bool, zone_bounds: Rect2) -> void:
	var ctrl_id: String = get_controlled_char_id()
	var ctrl_actor: BattleActor = get_controlled_actor()
	var ctrl_moved_for_follow: bool = false
	if ctrl_actor != null:
		if _prev_ctrl_pos_for_follow.x < -9000.0 or ctrl_actor.position.distance_to(_prev_ctrl_pos_for_follow) >= 0.5:
			_prev_ctrl_pos_for_follow = ctrl_actor.position
			ctrl_moved_for_follow = true

	for idx_slot: int in range(CampaignState.formation_slots.size()):
		var cid: String = CampaignState.formation_slots[idx_slot]
		if cid == "" or not party_actors.has(cid):
			continue
		var actor: BattleActor = party_actors[cid] as BattleActor
		var u: Dictionary = unit_states[cid] as Dictionary
		if not actor.alive:
			continue

		var sheet: Dictionary = u.get("sheet", {}) as Dictionary
		var eff_haste: float = clampf(
			float(sheet.get("haste_pct", 0.0)) + party_haste_buff_val + (0.15 if preemptive_buff_timer > 0.0 else 0.0),
			0.0, 0.45
		)

		# 冷却与 Buff 计时
		u["gcd_timer"] = maxf(0.0, float(u.get("gcd_timer", 0.0)) - dt)
		u["attack_timer"] = maxf(0.0, float(u.get("attack_timer", 0.0)) - dt * (1.0 + eff_haste * 0.5))
		u["dr_buff_timer"] = maxf(0.0, float(u.get("dr_buff_timer", 0.0)) - dt)
		u["ward_buff_timer"] = maxf(0.0, float(u.get("ward_buff_timer", 0.0)) - dt)
		u["miasma_immune_timer"] = maxf(0.0, float(u.get("miasma_immune_timer", 0.0)) - dt)

		var cd_step_dt: float = dt * (4.0 if _in_training_ground_practice else 1.0)
		var cds: Dictionary = u.get("cooldowns", {}) as Dictionary
		var cd_tots: Dictionary = u.get("cooldown_totals", {}) as Dictionary
		for sk_k_var: Variant in cds.keys():
			var sk_k: String = str(sk_k_var)
			var rem_cd: float = float(cds[sk_k]) - cd_step_dt
			if rem_cd <= 0.0:
				cds.erase(sk_k)
				cd_tots.erase(sk_k)
			else:
				cds[sk_k] = rem_cd

		# 持续回春 HoT 与腐瘴 DoT
		if float(u.get("hot_timer", 0.0)) > 0.0:
			var prev_hot: float = float(u["hot_timer"])
			u["hot_timer"] = maxf(0.0, prev_hot - dt)
			if int(floor(prev_hot)) != int(floor(float(u["hot_timer"]))):
				var tick_heal: int = maxi(2, int(round(float(u.get("hot_hps", 8.0)))))
				_apply_ally_heal(cid, actor, tick_heal, false)

		var m_stacks: int = int(u.get("miasma_stacks", 0))
		actor.miasma_stacks = m_stacks
		if m_stacks > 0:
			var mt: float = float(u.get("miasma_tick_timer", 0.0)) + dt
			if mt >= 2.0:
				mt -= 2.0
				var m_dmg: int = maxi(3, m_stacks * 6)
				_apply_damage_to_ally(cid, actor, m_dmg, "腐木疫瘴", "腐瘴侵脉", "wood", false, false)
			u["miasma_tick_timer"] = mt

		actor.shield = float(u.get("shield", 0.0))

		# 处理右键指定走位点（沿 32px A* 路径避障行进 + 0.5s 卡墙防死锁）或脱战跟随队形
		if actor.has_move_waypoint:
			var m_path: Array = u.get("move_path", []) as Array
			var cur_goal: Vector2 = actor.move_waypoint
			while not m_path.is_empty():
				var head_pt: Vector2 = m_path[0] as Vector2
				if head_pt.distance_to(actor.position) <= (14.0 if m_path.size() == 1 else 26.0):
					m_path.remove_at(0)
				else:
					cur_goal = head_pt
					break
			var to_wp: Vector2 = cur_goal - actor.position
			if to_wp.length() <= 14.0 and m_path.is_empty():
				actor.has_move_waypoint = false
				u["wp_stuck_timer"] = 0.0
			else:
				var mdir: Vector2 = to_wp.normalized()
				if not (in_combat and actor.has_active_attack_or_cast()):
					actor.set_facing(mdir)
				var prev_wp_pos: Vector2 = actor.position
				var step_wp: Vector2 = GroundMetric.step_toward_2d(to_wp, float(sheet.get("move_speed_px", 215.0)), dt)
				actor.position = _resolve_move_collision(actor.position, actor.position + step_wp, zone_bounds)
				if actor.position.distance_to(prev_wp_pos) < 0.85 * maxf(0.15, step_wp.length() * 0.12):
					var stk_t: float = float(u.get("wp_stuck_timer", 0.0)) + dt
					u["wp_stuck_timer"] = stk_t
					if stk_t >= 0.50:
						actor.has_move_waypoint = false
						m_path.clear()
						u["wp_stuck_timer"] = 0.0
				else:
					u["wp_stuck_timer"] = 0.0
		elif cid != ctrl_id and not in_combat and ctrl_actor != null:
			var raw_back: Vector2 = -ctrl_actor.facing_dir.normalized() if ctrl_actor.facing_dir.length_squared() > 0.001 else Vector2(-0.89, -0.45)
			var prev_back: Vector2 = u.get("follow_back_dir", Vector2(-1.0, 0.0)) as Vector2
			var trail_back: Vector2 = prev_back.move_toward(raw_back, dt * 3.2).normalized() if (ctrl_moved_for_follow or bool(u.get("is_following", false))) else prev_back.normalized()
			if trail_back.length_squared() < 0.01:
				trail_back = Vector2(-1.0, 0.0)
			u["follow_back_dir"] = trail_back
			var trail_side: Vector2 = Vector2(-trail_back.y, trail_back.x) * float((idx_slot % 2) * 2 - 1)
			var follow_offset: Vector2 = trail_back * (46.0 + 18.0 * float(idx_slot)) + trail_side * 24.0
			var follow_goal: Vector2 = ctrl_actor.position + follow_offset
			var to_f: Vector2 = follow_goal - actor.position
			var f_dist: float = to_f.length()
			var was_following: bool = bool(u.get("is_following", false))
			var should_follow: bool = (f_dist > 34.0) if was_following else (f_dist > 66.0)
			u["is_following"] = should_follow
			if should_follow and f_dist > 1.0:
				var fdir: Vector2 = to_f / f_dist
				actor.set_facing(fdir)
				var prev_fpos: Vector2 = actor.position
				var spd_ramp: float = clampf((f_dist - 24.0) / 48.0, 0.54, 1.06)
				var step_f: Vector2 = GroundMetric.step_toward_2d(to_f, float(sheet.get("move_speed_px", 215.0)) * spd_ramp, dt)
				actor.position = _resolve_move_collision(actor.position, actor.position + step_f, zone_bounds)
				if actor.position.distance_to(prev_fpos) < 0.2:
					u["is_following"] = false

		# 吟唱读条推进（CB-12 ④：施法完结前 rel_contact 提前启播释放动作，令触敌帧精准对齐读条完结）
		if bool(u.get("casting", false)):
			var cp: float = float(u.get("cast_progress", 0.0)) + dt
			var cdur: float = float(u.get("cast_duration", 1.0))
			u["cast_progress"] = cp
			actor.is_casting = true
			actor.cast_progress = cp
			actor.cast_duration = cdur
			var csk_id: String = str(u.get("cast_skill_id", ""))
			var ctgt_id: String = str(u.get("cast_target_id", ""))
			var csdef: Dictionary = DataDB.get_skill(csk_id)
			var rel_anim: String = str(csdef.get("anim_state", "cast_release"))
			if rel_anim == "":
				rel_anim = "cast_release"
			var rel_contact: float = AnimClipTiming.get_hit_delay_sec(actor.sprite_id, rel_anim, 1)
			var face_tgt_live: BattleActor = _find_any_actor(ctgt_id)
			if face_tgt_live != null and face_tgt_live != actor and face_tgt_live.alive:
				u["cast_fallback_pos"] = face_tgt_live.position
			if not bool(u.get("pre_release_started", false)) and rel_contact > 0.01 and (cdur - cp) <= rel_contact:
				u["pre_release_started"] = true
				if face_tgt_live != null and face_tgt_live != actor and face_tgt_live.alive:
					actor.set_facing(face_tgt_live.position - actor.position)
				_play_ssot_anim(actor, rel_anim, 1)
			if cp >= cdur:
				var did_pre: bool = bool(u.get("pre_release_started", false))
				u["casting"] = false
				u["pre_release_started"] = false
				u["cast_refund_mp"] = 0
				u["cast_refund_att"] = 0.0
				actor.is_casting = false
				if not did_pre:
					_play_ssot_anim(actor, rel_anim, 1)
				_resolve_party_skill_effect(cid, csk_id, ctgt_id, true)
			continue

		# 执行战术凝时预排 / 0.25s 输入缓冲 / 超距接近队列（支持 Q/E 协战意图，杜绝 60Hz 狂刷重排与丢 Q 协战）
		var q_sk: String = str(u.get("queued_skill_id", ""))
		if q_sk != "":
			var q_buf: float = float(u.get("queued_buffer_timer", 0.0))
			if q_buf > 0.0:
				q_buf = maxf(0.0, q_buf - dt)
				u["queued_buffer_timer"] = q_buf
				if q_buf <= 0.0 and float(u.get("gcd_timer", 0.0)) > 0.0:
					_clear_unit_skill_queue(u)
					q_sk = ""
		if q_sk != "":
			var q_sdef: Dictionary = DataDB.get_skill(q_sk)
			var q_uses_gcd: bool = bool(q_sdef.get("uses_gcd", true))
			var q_tgt: String = str(u.get("queued_target_id", ""))
			var q_assist: String = str(u.get("queued_assist_slot", ""))
			var q_ttype: String = str(q_sdef.get("target_type", "enemy"))
			var in_range_now: bool = true
			if q_ttype == "enemy":
				var q_ea: BattleActor = _find_enemy_actor(q_tgt)
				if q_ea == null or not q_ea.alive:
					q_ea = _find_enemy_actor(locked_enemy_id)
					if q_ea != null and q_ea.alive:
						q_tgt = q_ea.actor_id
						u["queued_target_id"] = q_tgt
				if q_ea != null and q_ea.alive:
					var q_max_r: float = float(q_sdef.get("range_px", 260.0)) + _get_actor_body_pad(q_ea)
					if actor.position.distance_to(q_ea.position) > q_max_r + 24.0:
						in_range_now = false
						var goal_wp: Vector2 = q_ea.position + (actor.position - q_ea.position).normalized() * (q_max_r * 0.85)
						if not actor.has_move_waypoint or actor.move_waypoint.distance_to(goal_wp) > 36.0:
							actor.move_waypoint = _clamp_to_walkable(goal_wp)
							actor.has_move_waypoint = true
			if in_range_now and ((not q_uses_gcd) or float(u.get("gcd_timer", 0.0)) <= 0.0):
				_clear_unit_skill_queue(u)
				actor.has_move_waypoint = false
				if q_assist != "" and assist_companion_mode and cid == "gu_changqing":
					if _try_trigger_companion_assist(q_assist):
						continue
				if _try_execute_party_skill(cid, q_sk, q_tgt, cid == ctrl_id):
					continue

		# 主控角色自动普攻 vs AI 队友协同职责循环
		if cid == ctrl_id:
			var did_ctrl_chase: bool = false
			if auto_attack_enabled and locked_enemy_id != "":
				var tgt_ea: BattleActor = _find_enemy_actor(locked_enemy_id)
				if tgt_ea != null and tgt_ea.alive:
					var atk_rng: float = float(sheet.get("attack_range_px", 145.0)) + _get_actor_body_pad(tgt_ea)
					var dist_e: float = actor.position.distance_to(tgt_ea.position)
					if dist_e > atk_rng and not _ctrl_moving_wasd and not actor.has_move_waypoint:
						did_ctrl_chase = true
						var to_chase: Vector2 = tgt_ea.position - actor.position
						actor.set_facing(to_chase.normalized())
						var step_ch: Vector2 = GroundMetric.step_toward_2d(to_chase, float(sheet.get("move_speed_px", 220.0)), dt)
						actor.position = _resolve_move_collision(actor.position, actor.position + step_ch, zone_bounds)
					elif dist_e <= atk_rng + 12.0 and float(u.get("attack_timer", 0.0)) <= 0.0:
						_perform_party_auto_attack(cid, actor, u, tgt_ea)
			if in_combat and not did_ctrl_chase and not _ctrl_moving_wasd and not actor.has_move_waypoint and not actor.has_active_attack_or_cast():
				# AB-17 ⑥: Combat idle continuously faces locked or nearest living enemy (even while waiting on auto-attack CD)
				var face_e: BattleActor = _find_enemy_actor(locked_enemy_id)
				if face_e == null or not face_e.alive:
					face_e = _pick_ai_enemy_target(actor.position)
				if face_e != null and face_e.alive:
					actor.set_facing(face_e.position - actor.position)
		elif in_combat and not actor.is_assist_standby:
			_run_companion_ai(cid, actor, u, dt, zone_bounds)
			if not actor.has_move_waypoint and not actor.has_active_attack_or_cast() and not bool(u.get("is_following", false)):
				var face_e2: BattleActor = _pick_ai_enemy_target(actor.position)
				if face_e2 != null and face_e2.alive:
					actor.set_facing(face_e2.position - actor.position)

		# 实时回写气血真元至 CampaignState（演武空地练习期间零正式存档/属性污染）
		if not _in_training_ground_practice:
			var m_sync: Dictionary = CampaignState.party_members.get(cid, {}) as Dictionary
			m_sync["hp"] = actor.hp
			m_sync["mp"] = actor.mp


func _compute_telegraph_escape_dir(actor_pos: Vector2) -> Vector2:
	for ea: BattleActor in enemy_actors:
		if not is_instance_valid(ea) or not ea.alive:
			continue
		var eu: Dictionary = unit_states.get(ea.actor_id, {}) as Dictionary
		if not bool(eu.get("casting", false)) and not bool(eu.get("post_cast_telegraph", false)):
			continue
		var sdef: Dictionary = DataDB.get_skill(str(eu.get("cast_skill_id", "")))
		var ttype: String = str(sdef.get("target_type", ""))
		if ttype == "ground_circle":
			var orig: Vector2 = eu.get("cast_origin", ea.position) as Vector2
			var rad: float = float(sdef.get("telegraph_radius_px", 135.0)) + 24.0
			var diff: Vector2 = actor_pos - orig
			if GroundMetric.ground_dist_px(orig, actor_pos) <= rad:
				return diff.normalized() if diff.length_squared() > 4.0 else Vector2(1.0, 0.4).normalized()
		elif ttype == "ground_cone":
			var orig_c: Vector2 = eu.get("cast_origin", ea.position) as Vector2
			var cdir: Vector2 = (eu.get("cast_dir", Vector2.RIGHT) as Vector2).normalized()
			var g_cdir: Vector2 = GroundMetric.ground_dir_2d(cdir)
			var rad_c: float = float(sdef.get("telegraph_radius_px", 245.0)) + 22.0
			var half_cos: float = cos(deg_to_rad(float(sdef.get("telegraph_angle_deg", 95.0)) * 0.5 + 8.0))
			var dv: Vector2 = actor_pos - orig_c
			var g_dist: float = GroundMetric.ground_dist_px(orig_c, actor_pos)
			if g_dist <= rad_c and (g_dist < 24.0 or g_cdir.dot(GroundMetric.ground_dir_2d(dv)) >= half_cos):
				var side_vec: Vector2 = Vector2(-cdir.y, cdir.x)
				var side_sign: float = 1.0 if dv.dot(side_vec) >= 0.0 else -1.0
				return (side_vec * side_sign * 0.85 - cdir * 0.35).normalized()
	return Vector2.ZERO


func _run_companion_ai(cid: String, actor: BattleActor, u: Dictionary, dt: float, zone_bounds: Rect2) -> void:
	if actor.has_move_waypoint:
		return
	var mstate: Dictionary = CampaignState.party_members.get(cid, {}) as Dictionary
	var preset_idx: int = int(mstate.get("ai_preset_index", 0))
	var bar: Dictionary = CampaignState.get_member_active_skills(cid)
	var sheet: Dictionary = u.get("sheet", {}) as Dictionary

	# 1. 优先响应可打断琥珀金读条（裴照破罡断法 / 沈清禾远程银针）
	var q_skill_id: String = str(bar.get("Q", ""))
	if q_skill_id != "" and not (u.get("cooldowns", {}) as Dictionary).has(q_skill_id):
		var allow_q_ai: bool = (cid == "pei_zhao" and preset_idx == 0) or (cid == "shen_qinghe" and preset_idx != 2)
		if allow_q_ai:
			for ea: BattleActor in enemy_actors:
				if ea.alive and ea.is_casting and ea.cast_interruptible and ea.cast_progress >= ea.cast_duration * 0.42:
					if _try_execute_party_skill(cid, q_skill_id, ea.actor_id, false):
						return

	# 2. 沈清禾医修职责 AI：主动躲红圈/扇形 + 保持远程安全距 + 完整兼容 spec_a（济世）/ spec_b（枯荣吸血）
	if cid == "shen_qinghe":
		var dodge_dir: Vector2 = _compute_telegraph_escape_dir(actor.position)
		if dodge_dir.length_squared() > 0.01:
			actor.set_facing(dodge_dir)
			var step_dg: Vector2 = GroundMetric.step_toward_2d(dodge_dir * 120.0, float(sheet.get("move_speed_px", 212.0)) * 1.06, dt)
			actor.position = _resolve_move_collision(actor.position, actor.position + step_dg, zone_bounds)
			return

		# 若近身敌人逼近 < 150px，轻步拉远至 220..300px 安全施法距
		var nearest_e: BattleActor = null
		var nearest_d: float = 99999.0
		for ea_s: BattleActor in enemy_actors:
			if ea_s.alive and bool((unit_states.get(ea_s.actor_id, {}) as Dictionary).get("engaged", false)):
				var ds: float = actor.position.distance_to(ea_s.position)
				if ds < nearest_d:
					nearest_d = ds
					nearest_e = ea_s
		if nearest_e != null and nearest_d < 150.0:
			var away_v: Vector2 = actor.position - nearest_e.position
			var kite_dir: Vector2 = away_v.normalized() if away_v.length_squared() > 1.0 else Vector2(-1.0, 0.3).normalized()
			actor.set_facing(kite_dir)
			var step_kt: Vector2 = GroundMetric.step_toward_2d(kite_dir * 120.0, float(sheet.get("move_speed_px", 212.0)), dt)
			actor.position = _resolve_move_collision(actor.position, actor.position + step_kt, zone_bounds)
			return

		if float(u.get("gcd_timer", 0.0)) <= 0.0:
			var lowest_id: String = ""
			var lowest_ratio: float = 1.0
			var total_ratio: float = 0.0
			var living_cnt: int = 0
			var miasma_ally_id: String = ""
			for pid_var: Variant in party_actors.keys():
				var pid: String = str(pid_var)
				var pa: BattleActor = party_actors[pid] as BattleActor
				if not pa.alive or pa.is_assist_standby:
					continue
				var r: float = float(pa.hp) / float(maxi(1, pa.max_hp))
				total_ratio += r
				living_cnt += 1
				if r < lowest_ratio:
					lowest_ratio = r
					lowest_id = pid
				if pa.miasma_stacks > 0:
					miasma_ally_id = pid
			var avg_ratio: float = (total_ratio / float(living_cnt)) if living_cnt > 0 else 1.0

			var threshold: float = 0.52 if preset_idx == 2 else 0.72
			var s1_id: String = str(bar.get("1", ""))
			var s2_id: String = str(bar.get("2", ""))
			var s3_id: String = str(bar.get("3", ""))
			var s4_id: String = str(bar.get("4", ""))
			var se_id: String = str(bar.get("E", ""))
			var s1_def: Dictionary = DataDB.get_skill(s1_id)
			var s2_def: Dictionary = DataDB.get_skill(s2_id)
			var s3_def: Dictionary = DataDB.get_skill(s3_id)

			# 驱散毒瘴优先找带 cleanse_debuff 的可用技能（spec_a 甘霖/莲华，spec_b 绽放）
			if miasma_ally_id != "":
				for cl_sk: String in [s2_id, se_id, s3_id]:
					var cl_def: Dictionary = DataDB.get_skill(cl_sk)
					if bool(cl_def.get("cleanse_debuff", false)) and _can_cast_skill(u, actor, cl_sk):
						var cl_tgt: String = miasma_ally_id if str(cl_def.get("target_type", "")) == "ally" else cid
						if _try_execute_party_skill(cid, cl_sk, cl_tgt, false):
							return

			# 危血救场（E 护盾/群抬）
			if lowest_id != "" and lowest_ratio < 0.55 and _can_cast_skill(u, actor, se_id):
				if _try_execute_party_skill(cid, se_id, lowest_id, false):
					return

			# 常规单抬/群抬（spec_a 1/3 号，spec_b 3 号回春术）
			if lowest_id != "" and lowest_ratio < threshold:
				var heal_sk: String = ""
				if float(s1_def.get("heal_coeff", 0.0)) > 0.0 and _can_cast_skill(u, actor, s1_id):
					heal_sk = s1_id
				elif float(s3_def.get("heal_coeff", 0.0)) > 0.0 and _can_cast_skill(u, actor, s3_id):
					heal_sk = s3_id
				if heal_sk != "":
					if _try_execute_party_skill(cid, heal_sk, lowest_id, false):
						return

			# 非省蓝模式：主动挂母印与 spec_b 枯荣吸血循环
			if preset_idx != 2:
				var focus_e: BattleActor = _pick_ai_enemy_target(actor.position)
				if focus_e != null:
					# spec_b 蚀骨荆棘（直伤 60% 群体吸血）与枯荣刺（木印+DoT吸血）
					if float(s2_def.get("leech_party_heal_pct", 0.0)) > 0.0 and avg_ratio < 0.88 and _can_cast_skill(u, actor, s2_id):
						if _try_execute_party_skill(cid, s2_id, focus_e.actor_id, false):
							return
					if str(s1_def.get("target_type", "")) == "enemy" and _can_cast_skill(u, actor, s1_id):
						if _try_execute_party_skill(cid, s1_id, focus_e.actor_id, false):
							return
					if str(DataDB.get_skill(s4_id).get("target_type", "")) == "enemy" and (focus_e.mother_seal_element == "" or preset_idx == 1) and _can_cast_skill(u, actor, s4_id):
						if _try_execute_party_skill(cid, s4_id, focus_e.actor_id, false):
							return

	# 3. 裴照 / 顾长青 AI：玄武位嘲讽接怪 + 五行相生引爆 + 破罡循环 + 近战侧翼扇角站位
	var target_enemy: BattleActor = _pick_ai_enemy_target(actor.position)
	if target_enemy == null:
		return

	if bool(u.get("is_tank_role", false)) or (cid == "pei_zhao" and preset_idx == 1):
		var e_sk: String = str(bar.get("E", ""))
		var e_def: Dictionary = DataDB.get_skill(e_sk)
		if bool(e_def.get("is_taunt", false)) and _can_cast_skill(u, actor, e_sk):
			var eu_t: Dictionary = unit_states.get(target_enemy.actor_id, {}) as Dictionary
			if str(eu_t.get("target_id", "")) != cid:
				_try_execute_party_skill(cid, e_sk, target_enemy.actor_id, false)

	var atk_range: float = float(sheet.get("attack_range_px", 145.0)) + _get_actor_body_pad(target_enemy)
	var dist: float = actor.position.distance_to(target_enemy.position)
	if dist > atk_range:
		var chase_goal: Vector2 = target_enemy.position
		if atk_range < 220.0:
			var lead_a: BattleActor = get_controlled_actor()
			if lead_a != null and lead_a != actor and lead_a.alive:
				var lead_v: Vector2 = lead_a.position - target_enemy.position
				var base_dir: Vector2 = lead_v.normalized() if lead_v.length_squared() > 4.0 else Vector2(-1.0, 0.3).normalized()
				var flank_sign: float = 1.0 if cid == "pei_zhao" else -1.0
				var flank_dir: Vector2 = base_dir.rotated(flank_sign * 0.78)
				chase_goal = target_enemy.position + flank_dir * maxf(68.0, atk_range * 0.78)
		var to_c: Vector2 = chase_goal - actor.position
		if to_c.length_squared() > 4.0:
			actor.set_facing(to_c.normalized())
			var step_c: Vector2 = GroundMetric.step_toward_2d(to_c, float(sheet.get("move_speed_px", 215.0)), dt)
			actor.position = _resolve_move_collision(actor.position, actor.position + step_c, zone_bounds)
	else:
		actor.set_facing(target_enemy.position - actor.position)
		if float(u.get("gcd_timer", 0.0)) <= 0.0 and cid != "shen_qinghe":
			# 优先施放能引爆母印的子属性技能
			for slot_try: String in ["3", "2", "1"]:
				var try_id: String = str(bar.get(slot_try, ""))
				if _can_cast_skill(u, actor, try_id):
					var s_elem: String = str(DataDB.get_skill(try_id).get("element", "none"))
					if _does_trigger_synergy(target_enemy.mother_seal_element, s_elem):
						if _try_execute_party_skill(cid, try_id, target_enemy.actor_id, false):
							return
			var s1: String = str(bar.get("1", ""))
			if _can_cast_skill(u, actor, s1):
				if _try_execute_party_skill(cid, s1, target_enemy.actor_id, false):
					return

		if float(u.get("attack_timer", 0.0)) <= 0.0:
			_perform_party_auto_attack(cid, actor, u, target_enemy)


func _step_pet_unit(dt: float, zone_bounds: Rect2) -> void:
	if pet_actor == null or not pet_actor.alive or not unit_states.has(pet_actor.actor_id):
		return
	var pu: Dictionary = unit_states[pet_actor.actor_id] as Dictionary
	pu["attack_timer"] = maxf(0.0, float(pu.get("attack_timer", 0.0)) - dt)
	var cds: Dictionary = pu.get("cooldowns", {}) as Dictionary
	var p_cd_tots: Dictionary = pu.get("cooldown_totals", {}) as Dictionary
	for k_var: Variant in cds.keys():
		var k: String = str(k_var)
		var rem: float = float(cds[k]) - dt
		if rem <= 0.0:
			cds.erase(k)
			p_cd_tots.erase(k)
		else:
			cds[k] = rem

	if pet_actor.has_move_waypoint:
		var to_wp: Vector2 = pet_actor.move_waypoint - pet_actor.position
		if to_wp.length() <= 14.0:
			pet_actor.has_move_waypoint = false
		else:
			pet_actor.set_facing(to_wp.normalized())
			var step_pwp: Vector2 = GroundMetric.step_toward_2d(to_wp, float(pu.get("move_speed_px", 220.0)), dt)
			pet_actor.position = _resolve_move_collision(pet_actor.position, pet_actor.position + step_pwp, zone_bounds)
		return

	var leader: BattleActor = get_controlled_actor()
	if not in_combat or CampaignState.pet_stance == "follow":
		if leader != null:
			var goal: Vector2 = leader.position + Vector2(44.0, 34.0)
			var to_goal: Vector2 = goal - pet_actor.position
			var p_dist: float = to_goal.length()
			var pet_was_f: bool = bool(pu.get("is_following", false))
			var pet_do_f: bool = (p_dist > 34.0) if pet_was_f else (p_dist > 56.0)
			pu["is_following"] = pet_do_f
			if pet_do_f and p_dist > 1.0:
				pet_actor.set_facing(to_goal / p_dist)
				var prev_ppos: Vector2 = pet_actor.position
				var step_pf: Vector2 = GroundMetric.step_toward_2d(to_goal, float(pu.get("move_speed_px", 220.0)), dt)
				pet_actor.position = _resolve_move_collision(pet_actor.position, pet_actor.position + step_pf, zone_bounds)
				if pet_actor.position.distance_to(prev_ppos) < 0.2:
					pu["is_following"] = false
		return

	if CampaignState.pet_stance == "hold":
		return

	var target_e: BattleActor = _pick_ai_enemy_target(pet_actor.position)
	if target_e == null:
		return
	var rng: float = float(pu.get("attack_range_px", 220.0)) + _get_actor_body_pad(target_e) * 0.5
	if pet_actor.position.distance_to(target_e.position) > rng:
		var to_te: Vector2 = target_e.position - pet_actor.position
		pet_actor.set_facing(to_te.normalized())
		var step_pc: Vector2 = GroundMetric.step_toward_2d(to_te, float(pu.get("move_speed_px", 220.0)), dt)
		pet_actor.position = _resolve_move_collision(pet_actor.position, pet_actor.position + step_pc, zone_bounds)
	elif float(pu.get("attack_timer", 0.0)) <= 0.0:
		pu["attack_timer"] = float(pu.get("attack_interval", 1.75))
		pet_actor.set_facing(target_e.position - pet_actor.position)
		_play_ssot_anim(pet_actor, "attack_1", 1)
		var p_delay: float = AnimClipTiming.get_hit_delay_sec(pet_actor.sprite_id, "attack_1", 1)
		_pending_hits.append({
			"kind": "pet_auto",
			"delay": p_delay,
			"target_id": target_e.actor_id,
		})
	elif not pet_actor.has_active_attack_or_cast():
		pet_actor.set_facing(target_e.position - pet_actor.position)


func _execute_pending_pet_auto_hit(entry: Dictionary) -> void:
	if pet_actor == null or not is_instance_valid(pet_actor) or not pet_actor.alive or not unit_states.has(pet_actor.actor_id):
		return
	var target_e: BattleActor = _find_enemy_actor(str(entry.get("target_id", "")))
	if target_e == null or not is_instance_valid(target_e) or not target_e.alive:
		return
	var pu: Dictionary = unit_states[pet_actor.actor_id] as Dictionary
	var pdef: Dictionary = DataDB.get_pet(str(pu.get("pet_def_id", "")))
	var p_elem: String = str(pdef.get("element", "fire" if str(pu.get("pet_def_id", "")) == "pet_fire_fox" else "water"))
	if stage_3d != null:
		if str(pu.get("pet_def_id", "")) == "pet_fire_fox":
			stage_3d.spawn_flying_sword_3d(pet_actor.position, target_e.position, "fire", 0.17, 0.0, 0.24, "fire_bolt")
			stage_3d.spawn_element_spell_3d("ink_burst", pet_actor.position, target_e.position, "fire", 0.72, 0.22)
		else:
			stage_3d.spawn_slash_arc_3d(pet_actor.position, target_e.position - pet_actor.position, 1, "water", pet_actor)
			stage_3d.spawn_element_spell_3d("ink_burst", pet_actor.position, target_e.position, "water", 0.68, 0.22)
	if sky_vfx != null:
		if str(pu.get("pet_def_id", "")) == "pet_fire_fox":
			sky_vfx.spawn_element_bolt(pet_actor.get_vfx_origin_world("mouth"), target_e.get_vfx_origin_world("chest"), "fire", 0.19)
		else:
			sky_vfx.spawn_slash_arc(pet_actor.get_vfx_origin_world("mouth"), target_e.position - pet_actor.position, "water_frost", 78.0, 0.24, false)
	if audio_director != null:
		audio_director.play_element_sfx(p_elem, AudioDirector.TIER_C)
	_deal_damage_to_enemy(pet_actor.actor_id, pet_actor.position, target_e, float(pu.get("power", 18.0)), 1.0, p_elem, 14.0, 0.08, 1.5, false, 0.0, 1.0, 1.0, false, float(pu.get("threat_mult", 1.0)), 0.0, "")


func _reset_training_dummy(eu: Dictionary, ea: BattleActor, emit_slip: bool) -> void:
	eu["hp"] = int(eu.get("max_hp", ea.max_hp))
	ea.hp = int(eu["hp"])
	eu["ward_current"] = float(eu.get("ward_max", ea.ward_max))
	ea.ward_current = float(eu["ward_current"])
	eu["stagger_timer"] = 0.0
	ea.stagger_timer = 0.0
	eu["stun_timer"] = 0.0
	eu["lockout_timer"] = 0.0
	ea.lockout_timer = 0.0
	eu["dot_timer"] = 0.0
	eu["mother_seal_timer"] = 0.0
	eu["mother_seal_element"] = ""
	ea.mother_seal_timer = 0.0
	ea.mother_seal_element = ""
	eu["dummy_damaged"] = false
	eu["dummy_idle_reset_sec"] = 0.0
	if emit_slip and _dummy_reset_slip_cd_sec <= 0.0:
		_dummy_reset_slip_cd_sec = 3.0
		NotifyHub.push_explore_slip(DataDB.loc("NOTIFY_DUMMY_RESET_TITLE"), DataDB.loc("NOTIFY_DUMMY_RESET_DESC"), "explore")


func _step_enemy_units(dt: float, zone_bounds: Rect2) -> void:
	var ctrl_id: String = get_controlled_char_id()
	for i: int in range(enemy_actors.size()):
		var ea: BattleActor = enemy_actors[i]
		if not is_instance_valid(ea) or not ea.alive:
			continue
		var eu: Dictionary = unit_states.get(ea.actor_id, {}) as Dictionary
		if _is_training_dummy_unit(eu):
			eu["engaged"] = false
			eu["is_moving"] = false
			ea.position = ea.home_pos
			eu["lockout_timer"] = maxf(0.0, float(eu.get("lockout_timer", 0.0)) - dt)
			ea.lockout_timer = float(eu["lockout_timer"])
			if float(eu.get("mother_seal_timer", 0.0)) > 0.0:
				eu["mother_seal_timer"] = maxf(0.0, float(eu["mother_seal_timer"]) - dt)
				if float(eu["mother_seal_timer"]) <= 0.0:
					eu["mother_seal_element"] = ""
			ea.mother_seal_element = str(eu.get("mother_seal_element", ""))
			ea.mother_seal_timer = float(eu.get("mother_seal_timer", 0.0))
			if float(eu.get("stagger_timer", 0.0)) > 0.0:
				eu["stagger_timer"] = maxf(0.0, float(eu["stagger_timer"]) - dt)
				ea.stagger_timer = float(eu["stagger_timer"])
				if float(eu["stagger_timer"]) <= 0.0 and float(eu.get("ward_max", 0.0)) > 0.0:
					eu["ward_current"] = float(eu["ward_max"])
					ea.ward_current = float(eu["ward_current"])
			if bool(eu.get("dummy_damaged", false)) or ea.hp < ea.max_hp or ea.ward_current < ea.ward_max:
				eu["dummy_idle_reset_sec"] = float(eu.get("dummy_idle_reset_sec", 0.0)) + dt
				if float(eu["dummy_idle_reset_sec"]) >= 3.5:
					_reset_training_dummy(eu, ea, true)
			continue
		if not bool(eu.get("engaged", false)):
			continue

		eu["is_moving"] = false
		eu["taunt_timer"] = maxf(0.0, float(eu.get("taunt_timer", 0.0)) - dt)
		eu["lockout_timer"] = maxf(0.0, float(eu.get("lockout_timer", 0.0)) - dt)
		eu["cast_gap_timer"] = maxf(0.0, float(eu.get("cast_gap_timer", 0.0)) - dt)
		eu["slow_timer"] = maxf(0.0, float(eu.get("slow_timer", 0.0)) - dt)
		eu["atk_slow_timer"] = maxf(0.0, float(eu.get("atk_slow_timer", 0.0)) - dt)
		eu["hit_shudder_cd"] = maxf(0.0, float(eu.get("hit_shudder_cd", 0.0)) - dt)
		ea.lockout_timer = float(eu["lockout_timer"])

		if float(eu.get("mother_seal_timer", 0.0)) > 0.0:
			eu["mother_seal_timer"] = maxf(0.0, float(eu["mother_seal_timer"]) - dt)
			if float(eu["mother_seal_timer"]) <= 0.0:
				eu["mother_seal_element"] = ""
		ea.mother_seal_element = str(eu.get("mother_seal_element", ""))
		ea.mother_seal_timer = float(eu.get("mother_seal_timer", 0.0))

		# DoT 持续伤害与枯荣吸血
		if float(eu.get("dot_timer", 0.0)) > 0.0:
			var prev_d: float = float(eu["dot_timer"])
			eu["dot_timer"] = maxf(0.0, prev_d - dt)
			if int(floor(prev_d)) != int(floor(float(eu["dot_timer"]))):
				var tick_d: int = maxi(2, int(round(float(eu.get("dot_dps", 6.0)))))
				_apply_direct_enemy_hp_loss(eu, ea, tick_d, "wood", false, "", true)
				var leech: float = float(eu.get("dot_leech_pct", 0.0))
				if leech > 0.0:
					_heal_lowest_party_member(maxi(2, int(round(float(tick_d) * leech))))
				if not ea.alive:
					continue

		# 破罡 6 秒【气机破绽】窗口恢复
		if float(eu.get("stagger_timer", 0.0)) > 0.0:
			eu["stagger_timer"] = maxf(0.0, float(eu["stagger_timer"]) - dt)
			ea.stagger_timer = float(eu["stagger_timer"])
			if float(eu["stagger_timer"]) <= 0.0 and float(eu.get("ward_max", 0.0)) > 0.0:
				eu["ward_current"] = float(eu["ward_max"])
				ea.ward_current = float(eu["ward_current"])

		# 雾隐狼王二阶段转阶优先于破罡眩晕检测，确保狂暴重聚护罡时立刻挣脱旧眩晕并放吼！
		if ea.is_boss:
			var hp_pct_pre: float = float(ea.hp) / float(maxi(1, ea.max_hp))
			var edef_pre: Dictionary = eu.get("edef", {}) as Dictionary
			if int(eu.get("phase", 1)) == 1 and hp_pct_pre <= float(edef_pre.get("phase2_hp_ratio", 0.55)):
				eu["phase"] = 2
				eu["ward_current"] = float(eu.get("ward_max", 450.0))
				ea.ward_current = float(eu["ward_current"])
				eu["stagger_timer"] = 0.0
				ea.stagger_timer = 0.0
				eu["stun_timer"] = 0.0
				eu["cast_gap_timer"] = 0.0
				if audio_director != null:
					audio_director.play_sfx("sfx_boss_cast_chime", AudioDirector.TIER_S, false, 0.88)
					audio_director.play_sfx("sfx_skill_heavy_impact", AudioDirector.TIER_A, false, 0.78)
				ea.show_world_bark(tr("BARK_BOSS_P2"), 4.5)
				_play_ssot_anim(ea, "wolf_roar", 1)
				if stage_3d != null:
					stage_3d.spawn_element_spell_3d("shockwave", ea.position, ea.position, "miasma", 2.25, 0.56)
					stage_3d.spawn_combat_particles_3d(ea.position, "miasma", 24, 1.30, "ink")
				NotifyHub.push_combat_banner("【雾隐狼王 · 二阶段狂暴】护体木罡重聚！留好 Q 打断腐木咆哮！", "boss_phase", "wood")

		if float(eu.get("stun_timer", 0.0)) > 0.0:
			eu["stun_timer"] = maxf(0.0, float(eu["stun_timer"]) - dt)
			continue

		var ecds: Dictionary = eu.get("cooldowns", {}) as Dictionary
		for ek_var: Variant in ecds.keys():
			var ek: String = str(ek_var)
			var erem: float = float(ecds[ek]) - dt
			if erem <= 0.0:
				ecds.erase(ek)
			else:
				ecds[ek] = erem

		# 雾隐狼王一阶段幼狼召唤机制
		if ea.is_boss:
			var hp_pct: float = float(ea.hp) / float(maxi(1, ea.max_hp))
			var edef: Dictionary = eu.get("edef", {}) as Dictionary
			if not bool(eu.get("summoned_p1", false)) and hp_pct <= 0.84:
				eu["summoned_p1"] = true
				var pup_id: String = str(edef.get("summon_p1_enemy_id", "wolf_pup"))
				var pup_cnt: int = int(edef.get("summon_p1_count", 2))
				for p_i: int in range(pup_cnt):
					var offset_p: Vector2 = Vector2(-95.0 + 190.0 * float(p_i), 55.0)
					var pup: BattleActor = spawn_enemy_unit(pup_id, _clamp_to_walkable(ea.position + offset_p), str(eu.get("group_id", "")))
					if pup != null:
						var pup_u: Dictionary = unit_states[pup.actor_id] as Dictionary
						pup_u["engaged"] = true
						pup_u["target_id"] = ctrl_id
				if audio_director != null:
					audio_director.play_sfx("sfx_elem_wood", AudioDirector.TIER_A, false, 0.78)
				ea.show_world_bark("嗷——群狼听令，撕碎闯坛者！", 3.5)
				NotifyHub.push_combat_banner("【雾隐狼王】唤出腐木幼狼冲击后排！", "warn", "wood")

		# 吟唱读条推进（CB-12 ②/④：常规小怪吟唱读条尾部提前启播释放动作；首领扑击/咆哮与木傀儡重砸在读条满后走 PendingHitTimeline 终段前摇结算）
		var cast_spd_mult: float = 0.75 if float(eu.get("atk_slow_timer", 0.0)) > 0.0 else 1.0
		if bool(eu.get("post_cast_telegraph", false)):
			continue
		if bool(eu.get("casting", false)):
			var cp: float = float(eu.get("cast_progress", 0.0)) + dt * cast_spd_mult
			var cdur: float = float(eu.get("cast_duration", 2.0))
			eu["cast_progress"] = cp
			ea.is_casting = true
			ea.cast_progress = cp
			ea.cast_duration = cdur
			var csk_id: String = str(eu.get("cast_skill_id", ""))
			var csk_def: Dictionary = DataDB.get_skill(csk_id)
			var e_rel_anim: String = str(csk_def.get("anim_state", "cast_release"))
			if e_rel_anim == "":
				e_rel_anim = "cast_release"
			var is_post_windup: bool = (e_rel_anim == "wolf_pounce" or e_rel_anim == "wolf_roar" or e_rel_anim == "golem_slam")
			var e_rel_contact: float = AnimClipTiming.get_hit_delay_sec(ea.sprite_id, e_rel_anim, 1)
			if (not is_post_windup) and (not bool(eu.get("pre_release_started", false))) and e_rel_contact > 0.01 and (cdur - cp) <= e_rel_contact * cast_spd_mult:
				eu["pre_release_started"] = true
				_play_ssot_anim(ea, e_rel_anim, 1)
			if cp >= cdur:
				var did_pre_e: bool = bool(eu.get("pre_release_started", false))
				eu["casting"] = false
				eu["pre_release_started"] = false
				if is_post_windup and e_rel_contact > 0.01:
					_play_ssot_anim(ea, e_rel_anim, 1)
					eu["post_cast_telegraph"] = true
					ea.is_casting = true
					ea.cast_progress = cdur
					ea.cast_duration = cdur
					ea.cast_interruptible = false
					_pending_hits.append({
						"kind": "enemy_cast_finish",
						"delay": e_rel_contact,
						"enemy_id": ea.actor_id,
						"skill_id": csk_id,
					})
				else:
					ea.is_casting = false
					if not did_pre_e:
						_play_ssot_anim(ea, e_rel_anim, 1)
					_resolve_enemy_cast_finish(eu, ea)
			continue

		# 杀意（Threat Table）目标选择与防抖
		var candidates: Array = _build_ally_threat_candidates(ea.position, _get_actor_body_pad(ea))
		var threat_res: Dictionary = RtwpSimStep.update_threat_and_pick_target(
			eu.get("threat_table", {}) as Dictionary,
			str(eu.get("target_id", "")),
			str(eu.get("taunt_target_id", "")),
			float(eu.get("taunt_timer", 0.0)),
			candidates,
			ctrl_id
		)
		var tgt_id: String = str(threat_res.get("target_id", ""))
		eu["target_id"] = tgt_id
		ea.nameplate_threat_state = str(threat_res.get("nameplate_state", "jade_safe"))
		var tgt_actor: BattleActor = _find_ally_or_pet_actor(tgt_id)
		if tgt_actor == null:
			continue

		# 检查是否发起敌方危招吟唱（封脉与首领招式间隔期间不可连发危招）
		if float(eu.get("lockout_timer", 0.0)) <= 0.0 and float(eu.get("cast_gap_timer", 0.0)) <= 0.0:
			var sk_list: Array = _get_enemy_available_skills(eu)
			for raw_sk: Variant in sk_list:
				var esk_id: String = str(raw_sk)
				if not ecds.has(esk_id):
					var esdef: Dictionary = DataDB.get_skill(esk_id)
					if ea.position.distance_to(tgt_actor.position) <= float(esdef.get("range_px", 260.0)) + _get_actor_body_pad(ea):
						_start_enemy_cast(eu, ea, esk_id, esdef, tgt_actor)
						break
			if bool(eu.get("casting", false)):
				continue

		# 追击与平砍
		eu["attack_timer"] = maxf(0.0, float(eu.get("attack_timer", 0.0)) - dt * cast_spd_mult)
		var dist_t: float = ea.position.distance_to(tgt_actor.position)
		var erange: float = float(eu.get("attack_range_px", 130.0)) + _get_actor_body_pad(ea)
		if dist_t > erange:
			var move_mult: float = (1.0 - float(eu.get("slow_pct", 0.0))) if float(eu.get("slow_timer", 0.0)) > 0.0 else 1.0
			var to_t: Vector2 = tgt_actor.position - ea.position
			ea.set_facing(to_t.normalized())
			var step_e: Vector2 = GroundMetric.step_toward_2d(to_t, float(eu.get("move_speed_px", 190.0)) * move_mult, dt)
			ea.position = _resolve_move_collision(ea.position, ea.position + step_e, zone_bounds)
			eu["is_moving"] = true
		elif float(eu.get("attack_timer", 0.0)) <= 0.0:
			eu["attack_timer"] = float(eu.get("attack_interval", 1.85))
			ea.set_facing(tgt_actor.position - ea.position)
			var e_flip: bool = not bool(eu.get("aa_flip", false))
			eu["aa_flip"] = e_flip
			var ea_anim: String = "attack_2" if e_flip else "attack_1"
			_play_ssot_anim(ea, ea_anim, 2 if e_flip else 1)
			var e_delay: float = AnimClipTiming.get_hit_delay_sec(ea.sprite_id, ea_anim, 2 if e_flip else 1)
			var raw_hit: int = maxi(4, int(round(float(eu.get("power", 16.0)))))
			_pending_hits.append({
				"kind": "enemy_auto",
				"delay": e_delay,
				"enemy_id": ea.actor_id,
				"target_id": tgt_id,
				"erange": erange,
				"raw_hit": raw_hit,
				"enemy_def_id": str(eu.get("enemy_def_id", "")),
				"formation_id": str(eu.get("formation_id", "scatter")),
				"element": str((eu.get("edef", {}) as Dictionary).get("element", "none")),
			})
		elif not ea.has_active_attack_or_cast():
			ea.set_facing(tgt_actor.position - ea.position)


func _execute_pending_enemy_cast_finish(entry: Dictionary) -> void:
	var ea: BattleActor = _find_enemy_actor(str(entry.get("enemy_id", "")))
	if ea == null or not is_instance_valid(ea) or not unit_states.has(ea.actor_id):
		return
	var eu: Dictionary = unit_states[ea.actor_id] as Dictionary
	eu["post_cast_telegraph"] = false
	ea.is_casting = false
	if not ea.alive or ea.stagger_timer > 0.0:
		return
	_resolve_enemy_cast_finish(eu, ea)


func _execute_pending_enemy_auto_hit(entry: Dictionary) -> void:
	var ea: BattleActor = _find_enemy_actor(str(entry.get("enemy_id", "")))
	if ea == null or not is_instance_valid(ea) or not ea.alive or ea.stagger_timer > 0.0:
		return
	var tgt_id: String = str(entry.get("target_id", ""))
	var tgt_actor: BattleActor = _find_ally_or_pet_actor(tgt_id)
	if tgt_actor == null or not is_instance_valid(tgt_actor) or not tgt_actor.alive:
		return
	var erange: float = float(entry.get("erange", 130.0))
	var edef_id: String = str(entry.get("enemy_def_id", ""))
	if stage_3d != null:
		if erange >= 220.0:
			stage_3d.spawn_flying_sword_3d(ea.position, tgt_actor.position, "miasma", 0.22, 0.0, 0.28, "miasma")
		else:
			var e3_elem: String = "metal" if edef_id == "rogue_cultivator" else "miasma"
			stage_3d.spawn_slash_arc_3d(ea.position, tgt_actor.position - ea.position, 2 if ea.is_boss else 1, e3_elem, ea)
	if sky_vfx != null:
		if erange >= 220.0:
			sky_vfx.spawn_element_bolt(ea.get_vfx_origin_world("cast"), tgt_actor.get_vfx_origin_world("chest"), "miasma", 0.22)
		else:
			var e_style: String = "ink_cyan" if edef_id == "rogue_cultivator" else "feral_claw"
			sky_vfx.spawn_slash_arc(ea.get_vfx_origin_world("weapon"), tgt_actor.position - ea.position, e_style, 142.0 if ea.is_boss else 84.0, 0.24, false)
	if audio_director != null:
		if erange >= 220.0:
			audio_director.play_sfx("sfx_elem_wood", AudioDirector.TIER_C, false, 0.88)
		elif ea.is_boss:
			audio_director.play_sfx("sfx_auto_slash", AudioDirector.TIER_B, false, 0.72, 1.5)
		elif edef_id == "rogue_cultivator":
			audio_director.play_sfx("sfx_auto_slash", AudioDirector.TIER_C, false, 1.08)
		else:
			audio_director.play_sfx("sfx_auto_slash", AudioDirector.TIER_C, false, 0.82)
	# CB-13 ④: 敌方近战普通攻击于接触帧复检距离（<= erange + 42px），允许玩家靠及时走位或早闪规避平砍！
	if erange < 220.0 and ea.position.distance_to(tgt_actor.position) > erange + 42.0:
		return
	var e_form_id: String = str(entry.get("formation_id", "scatter"))
	_apply_damage_to_ally(tgt_id, tgt_actor, int(entry.get("raw_hit", 6)), ea.display_name, "利爪重击", str(entry.get("element", "none")), false, false, false, ea.position, e_form_id)


func _enforce_party_spacing(dt: float, zone_bounds: Rect2) -> void:
	if not in_combat:
		return
	var active_allies: Array[BattleActor] = []
	for cid_var: Variant in party_actors.keys():
		var pa: BattleActor = party_actors[str(cid_var)] as BattleActor
		if pa != null and is_instance_valid(pa) and pa.alive and not pa.is_assist_standby:
			active_allies.append(pa)
	if pet_actor != null and is_instance_valid(pet_actor) and pet_actor.alive:
		active_allies.append(pet_actor)
	var cnt: int = active_allies.size()
	if cnt <= 1:
		return
	var ctrl_id: String = get_controlled_char_id()
	for i: int in range(cnt):
		var a: BattleActor = active_allies[i]
		for j: int in range(i + 1, cnt):
			var b: BattleActor = active_allies[j]
			var min_d: float = 46.0 if (a == pet_actor or b == pet_actor) else 56.0
			var diff: Vector2 = a.position - b.position
			var d: float = diff.length()
			if d < min_d:
				var dir_s: Vector2 = (diff / d) if d > 0.1 else Vector2(cos(float(i + j + 1) * 1.7), sin(float(i + j + 1) * 1.7))
				var sep_step: Vector2 = dir_s * (min_d - d) * 3.8 * dt
				var a_is_ctrl: bool = (a.actor_id == ctrl_id)
				var b_is_ctrl: bool = (b.actor_id == ctrl_id)
				if not a_is_ctrl and not a.has_move_waypoint:
					a.position = _resolve_move_collision(a.position, a.position + sep_step, zone_bounds)
				if not b_is_ctrl and not b.has_move_waypoint:
					b.position = _resolve_move_collision(b.position, b.position - sep_step, zone_bounds)


var _nameplate_nudge_accum: float = 0.0


func _update_overhead_nameplate_nudges() -> void:
	var visible_plates: Array[Dictionary] = []
	for ea: BattleActor in enemy_actors:
		if not is_instance_valid(ea):
			continue
		ea.overhead_y_nudge_px = 0.0
		if not ea.alive or ea.is_assist_standby:
			continue
		if ea.use_3d_stage and ea.is_boss and NotifyHub.combat_active:
			continue
		if ea.use_3d_stage and not ea.is_boss and not NotifyHub.combat_active and not ea.is_targeted and not ea.is_hovered and not ea.has_active_bark() and ea.hp >= ea.max_hp:
			continue
		if ea.use_3d_stage and ea.sprite_id == "training_wooden_dummy" and not ea.is_targeted and not ea.is_hovered and not ea.has_active_bark():
			continue
		var top_h: float = ea.get_overhead_top_px_3d()
		var bar_h: float = 46.0 + (16.0 if ea.ward_max > 0.0 else 0.0) + (22.0 if (ea.is_casting or ea.lockout_timer > 0.0) else 0.0)
		visible_plates.append({
			"actor": ea,
			"x": ea.position.x,
			"y": ea.position.y - top_h,
			"w": 134.0,
			"h": bar_h,
		})
	if visible_plates.size() <= 1:
		return
	visible_plates.sort_custom(func(da: Dictionary, db: Dictionary) -> bool:
		return float(da["y"]) > float(db["y"])
	)
	for pass_idx: int in range(2):
		for i: int in range(visible_plates.size()):
			var pa_d: Dictionary = visible_plates[i]
			var xa: float = float(pa_d["x"])
			var ya: float = float(pa_d["y"]) - (pa_d["actor"] as BattleActor).overhead_y_nudge_px
			var ha: float = float(pa_d["h"])
			for j: int in range(i + 1, visible_plates.size()):
				var pb_d: Dictionary = visible_plates[j]
				if absf(xa - float(pb_d["x"])) >= 128.0:
					continue
				var act_b: BattleActor = pb_d["actor"] as BattleActor
				var yb: float = float(pb_d["y"]) - act_b.overhead_y_nudge_px
				var min_gap: float = maxf(ha, float(pb_d["h"])) * 0.72
				if absf(ya - yb) < min_gap:
					var push_up: float = min_gap - (ya - yb)
					if push_up > 0.0:
						act_b.overhead_y_nudge_px = minf(110.0, act_b.overhead_y_nudge_px + push_up)


func _enforce_enemy_surround_spacing(dt: float, zone_bounds: Rect2) -> void:
	if not in_combat:
		return
	var lead: BattleActor = get_controlled_actor()
	var n: int = enemy_actors.size()
	for i: int in range(n):
		var a: BattleActor = enemy_actors[i]
		if not is_instance_valid(a) or not a.alive:
			continue
		var ua: Dictionary = unit_states.get(a.actor_id, {}) as Dictionary
		if not bool(ua.get("engaged", false)) or _is_training_dummy_unit(ua) or bool(ua.get("casting", false)) or bool(ua.get("post_cast_telegraph", false)):
			continue
		var push: Vector2 = Vector2.ZERO
		# Keep clean >= 64px personal standoff from lead swordsman so models never overlap on one pixel!
		if lead != null and lead.alive:
			var min_lead_d: float = 115.0 if a.is_boss else 64.0
			var diff_l: Vector2 = a.position - lead.position
			var dl: float = diff_l.length()
			if dl < min_lead_d:
				var dir_l: Vector2 = (diff_l / dl) if dl > 0.1 else Vector2(cos(float(i) * 2.1), sin(float(i) * 2.1))
				push += dir_l * (min_lead_d - dl) * 5.5
		# Keep >= 76px pairwise separation between enemies (surround ring!)
		for j: int in range(i + 1, n):
			var b: BattleActor = enemy_actors[j]
			if not is_instance_valid(b) or not b.alive:
				continue
			var ub: Dictionary = unit_states.get(b.actor_id, {}) as Dictionary
			if _is_training_dummy_unit(ub):
				continue
			var min_pair_d: float = 128.0 if (a.is_boss or b.is_boss) else 76.0
			var diff_p: Vector2 = a.position - b.position
			var dp: float = diff_p.length()
			if dp < min_pair_d:
				var dir_p: Vector2 = (diff_p / dp) if dp > 0.1 else Vector2(cos(float(i + j)), sin(float(i + j)))
				var sep: Vector2 = dir_p * (min_pair_d - dp) * 4.2
				push += sep
				if not b.is_boss:
					b.position = _resolve_move_collision(b.position, b.position - sep * dt, zone_bounds)
		if push.length_squared() > 0.01:
			a.position = _resolve_move_collision(a.position, a.position + push * dt, zone_bounds)


func _start_enemy_cast(eu: Dictionary, ea: BattleActor, sk_id: String, sdef: Dictionary, tgt_actor: BattleActor) -> void:
	var ctime: float = maxf(1.2, float(sdef.get("cast_time_sec", 2.0)))
	var intr: bool = bool(sdef.get("interruptible", true))
	var ecds: Dictionary = eu.get("cooldowns", {}) as Dictionary
	var ecd_tots: Dictionary = eu.get("cooldown_totals", {}) as Dictionary
	var c_cd: float = float(sdef.get("cooldown_sec", 9.0))
	ecds[sk_id] = c_cd
	ecd_tots[sk_id] = c_cd

	eu["casting"] = true
	eu["pre_release_started"] = false
	eu["post_cast_telegraph"] = false
	eu["cast_skill_id"] = sk_id
	eu["cast_progress"] = 0.0
	eu["cast_duration"] = ctime
	eu["cast_interruptible"] = intr
	var cast_d_norm: Vector2 = (tgt_actor.position - ea.position).normalized()
	var ttype_c: String = str(sdef.get("target_type", ""))
	if ttype_c == "ground_circle":
		eu["cast_origin"] = tgt_actor.position
	elif ttype_c == "ground_cone" and ea.is_boss:
		eu["cast_origin"] = ea.position + cast_d_norm * 95.0
	else:
		eu["cast_origin"] = ea.position
	eu["cast_dir"] = cast_d_norm
	ea.set_facing(cast_d_norm)

	ea.is_casting = true
	ea.cast_skill_name = DataDB.loc(str(sdef.get("name_key", sk_id)))
	ea.cast_anim_state = str(sdef.get("cast_anim_state", "cast_loop"))
	ea.cast_progress = 0.0
	ea.cast_duration = ctime
	ea.cast_interruptible = intr

	if sky_vfx != null:
		var c_elem: String = "metal" if str(eu.get("enemy_def_id", "")) == "rogue_cultivator" else "miasma"
		sky_vfx.spawn_qi_ribbon(ea, ea.get_vfx_origin_world("cast"), c_elem, 1.25 if ea.is_boss else 0.88, minf(ctime, 0.85))

	if intr and audio_director != null:
		# Tier S 青铜古钟危招警报，闭眼也能听出按 Q 打断时机！
		audio_director.play_sfx("sfx_boss_cast_chime", AudioDirector.TIER_S)


func _resolve_enemy_cast_finish(eu: Dictionary, ea: BattleActor) -> void:
	var sk_id: String = str(eu.get("cast_skill_id", ""))
	var sdef: Dictionary = DataDB.get_skill(sk_id)
	var ttype: String = str(sdef.get("target_type", "enemy"))
	var coeff: float = float(sdef.get("power_coeff", 1.8))
	var raw_dmg: int = maxi(8, int(round(float(eu.get("power", 18.0)) * coeff)))
	var sname: String = DataDB.loc(str(sdef.get("name_key", sk_id)))
	var elem: String = str(sdef.get("element", "wood"))
	var intr: bool = bool(sdef.get("interruptible", true))
	var add_miasma: bool = bool(sdef.get("apply_miasma", false))
	var e_form_id: String = str(eu.get("formation_id", "scatter"))
	if ea.is_boss:
		eu["cast_gap_timer"] = 1.5

	if audio_director != null:
		audio_director.play_element_sfx(elem, AudioDirector.TIER_A)

	if ttype == "ground_circle":
		var orig: Vector2 = eu.get("cast_origin", ea.position) as Vector2
		var rad: float = float(sdef.get("telegraph_radius_px", 135.0))
		if ground_vfx != null:
			ground_vfx.spawn_ground_scorch_or_frost(orig, "earth", rad, 1.40)
		if stage_3d != null:
			stage_3d.spawn_element_spell_3d("earth_crag", orig, orig, "earth", 1.18 if ea.is_boss else 0.96, 0.60)
			stage_3d.spawn_element_spell_3d("shockwave", orig, orig, "fire", clampf(rad / 86.0, 1.0, 2.4), 0.50)
			stage_3d.spawn_element_spell_3d("ink_burst", orig, orig, "earth", 1.08, 0.34)
		if sky_vfx != null:
			sky_vfx.spawn_earth_crag_eruption(orig, 1.12 if ea.is_boss else 0.96, 0.58)
			sky_vfx.spawn_shockwave_ring(orig, rad, UIThemeBuilder.COL_CINNABAR_RED, 0.48)
			sky_vfx.spawn_ink_impact_burst(orig + Vector2(0.0, -34.0), "earth", 1.04, 0.30)
			sky_vfx.spawn_particle_burst(orig, "syn_fire_earth", 26)
		if audio_director != null:
			audio_director.play_sfx("sfx_skill_heavy_impact", AudioDirector.TIER_A)
		trigger_hitstop(0.080 if ea.is_boss else 0.060, true)
		trigger_camera_shake(10.0 if ea.is_boss else 7.5, 0.24, Vector2(0.0, 1.0))
		for ally: BattleActor in _get_all_living_allies_and_pet():
			if GroundMetric.ground_dist_px(orig, ally.position) <= rad:
				_apply_damage_to_ally(ally.actor_id, ally, raw_dmg, ea.display_name, sname, elem, intr, true, add_miasma, orig, e_form_id)

	elif ttype == "ground_cone":
		var orig_c: Vector2 = eu.get("cast_origin", ea.position) as Vector2
		var cdir: Vector2 = (eu.get("cast_dir", Vector2.RIGHT) as Vector2).normalized()
		var g_cdir: Vector2 = GroundMetric.ground_dir_2d(cdir)
		var rad_c: float = float(sdef.get("telegraph_radius_px", 245.0))
		var half_cos: float = cos(deg_to_rad(float(sdef.get("telegraph_angle_deg", 95.0)) * 0.5))
		if stage_3d != null:
			stage_3d.spawn_slash_arc_3d(orig_c, cdir, 2, "miasma", ea)
			stage_3d.spawn_slash_arc_3d(orig_c, cdir.rotated(0.20), 3, "miasma", ea)
			stage_3d.spawn_element_spell_3d("ink_burst", orig_c, orig_c + cdir * (rad_c * 0.52), "miasma", 1.18, 0.34)
		if sky_vfx != null:
			sky_vfx.spawn_slash_arc(orig_c + Vector2(0.0, -48.0), cdir, "feral_claw", rad_c * 0.90, 0.34, false)
			sky_vfx.spawn_slash_arc(orig_c + Vector2(0.0, -42.0), cdir.rotated(0.18), "feral_claw", rad_c * 0.78, 0.30, true, 0.04)
			sky_vfx.spawn_ink_impact_burst(orig_c + cdir * (rad_c * 0.52) + Vector2(0.0, -36.0), "miasma", 1.15, 0.32, 0.05)
			sky_vfx.spawn_particle_burst(orig_c + cdir * (rad_c * 0.55), "hit_miasma", 30)
		if audio_director != null:
			audio_director.play_sfx("sfx_skill_heavy_impact", AudioDirector.TIER_A)
		trigger_hitstop(0.080 if ea.is_boss else 0.060, true)
		trigger_camera_shake(10.0 if ea.is_boss else 7.5, 0.26, cdir)
		for ally2: BattleActor in _get_all_living_allies_and_pet():
			var delta_v: Vector2 = ally2.position - orig_c
			var g_dist_c: float = GroundMetric.ground_dist_px(orig_c, ally2.position)
			if g_dist_c <= rad_c and (g_dist_c < 18.0 or g_cdir.dot(GroundMetric.ground_dir_2d(delta_v)) >= half_cos):
				_apply_damage_to_ally(ally2.actor_id, ally2, raw_dmg, ea.display_name, sname, elem, intr, true, add_miasma, orig_c, e_form_id)

	elif ttype == "party_aoe":
		var aoe_rad: float = float(sdef.get("aoe_radius_px", 520.0))
		if ground_vfx != null:
			ground_vfx.spawn_cast_seal(ea.position, "wood", minf(aoe_rad, 320.0), 1.10)
		if stage_3d != null:
			stage_3d.spawn_element_spell_3d("shockwave", ea.position, ea.position, "miasma", 2.45, 0.58)
			stage_3d.spawn_element_spell_3d("shockwave", ea.position, ea.position, "fire", 1.72, 0.44)
			stage_3d.spawn_element_spell_3d("ink_burst", ea.position, ea.position, "miasma", 1.24, 0.36)
		if sky_vfx != null:
			sky_vfx.spawn_shockwave_ring(ea.position, minf(aoe_rad, 360.0), UIThemeBuilder.COL_MIASMA_PURPLE, 0.58)
			sky_vfx.spawn_shockwave_ring(ea.position, 195.0, UIThemeBuilder.COL_CINNABAR_RED, 0.44)
			sky_vfx.spawn_ink_impact_burst(ea.get_vfx_origin_world("mouth"), "miasma", 1.18, 0.34)
			sky_vfx.spawn_particle_burst(ea.get_vfx_origin_world("mouth"), "hit_miasma", 36)
		trigger_hitstop(0.080, true)
		trigger_camera_shake(9.5, 0.26, Vector2.ZERO)
		for ally3: BattleActor in _get_all_living_allies_and_pet():
			if aoe_rad <= 0.0 or GroundMetric.ground_dist_px(ea.position, ally3.position) <= aoe_rad:
				_apply_damage_to_ally(ally3.actor_id, ally3, raw_dmg, ea.display_name, sname, elem, intr, false, add_miasma, ea.position, e_form_id)

	else:
		var tgt: BattleActor = _find_ally_or_pet_actor(str(eu.get("target_id", "")))
		if tgt != null and tgt.alive:
			if stage_3d != null:
				if sk_id == "sk_enemy_rogue_ambush":
					stage_3d.spawn_slash_arc_3d(ea.position, tgt.position - ea.position, 2, "metal", ea)
					stage_3d.spawn_element_spell_3d("ink_burst", ea.position, tgt.position, "metal", 0.85, 0.26)
				else:
					stage_3d.spawn_flying_sword_3d(ea.position, tgt.position, "miasma", 0.20, 0.0, 0.28, "miasma")
					stage_3d.spawn_element_spell_3d("ink_burst", ea.position, tgt.position, "miasma", 0.78, 0.26)
			if sky_vfx != null:
				if sk_id == "sk_enemy_rogue_ambush":
					sky_vfx.spawn_slash_arc(ea.get_vfx_origin_world("weapon"), tgt.position - ea.position, "ink_cyan", 124.0, 0.26, false)
					sky_vfx.spawn_ink_impact_burst(tgt.get_vfx_origin_world("chest"), "metal", 0.78, 0.24)
				else:
					sky_vfx.spawn_element_bolt(ea.get_vfx_origin_world("cast"), tgt.get_vfx_origin_world("chest"), "miasma", 0.20)
					sky_vfx.spawn_ink_impact_burst(tgt.get_vfx_origin_world("chest"), "miasma", 0.72, 0.24, 0.18)
			_apply_damage_to_ally(tgt.actor_id, tgt, raw_dmg, ea.display_name, sname, elem, intr, false, add_miasma, ea.position, e_form_id)


func _perform_party_auto_attack(cid: String, actor: BattleActor, u: Dictionary, tgt_ea: BattleActor) -> void:
	var sheet: Dictionary = u.get("sheet", {}) as Dictionary
	u["attack_timer"] = float(sheet.get("attack_interval", 1.75))
	var flip_aa: bool = not bool(u.get("aa_flip", false))
	u["aa_flip"] = flip_aa
	actor.set_facing(tgt_ea.position - actor.position)
	var aa_idx: int = 2 if flip_aa else 1
	var aa_anim: String = "attack_2" if flip_aa else "attack_1"
	var aa_t: Dictionary = AnimClipTiming.get_role_action_timing(actor.sprite_id, aa_anim, aa_idx)
	actor.play_action_anim(aa_anim, float(aa_t.get("visual_duration", 0.75)), float(aa_t.get("cancel_sec", 0.35)))
	if audio_director != null:
		if cid == "shen_qinghe":
			audio_director.play_sfx("sfx_elem_wood", AudioDirector.TIER_C, false, 1.18, -3.0)
		elif cid == "pei_zhao":
			audio_director.play_sfx("sfx_auto_slash", AudioDirector.TIER_C, false, 0.84, 1.5)
		else:
			audio_director.play_sfx("sfx_auto_slash", AudioDirector.TIER_C, false, 1.04)

	var hit_delay: float = AnimClipTiming.get_hit_delay_sec(actor.sprite_id, aa_anim, aa_idx)
	_pending_hits.append({
		"kind": "party_auto",
		"delay": hit_delay,
		"caster_id": cid,
		"target_id": tgt_ea.actor_id,
		"flip_aa": flip_aa,
	})


func _execute_pending_party_auto_hit(entry: Dictionary) -> void:
	var cid: String = str(entry.get("caster_id", ""))
	if not party_actors.has(cid) or not unit_states.has(cid):
		return
	var actor: BattleActor = party_actors[cid] as BattleActor
	if actor == null or not is_instance_valid(actor) or not actor.alive:
		return
	var tgt_ea: BattleActor = _find_enemy_actor(str(entry.get("target_id", "")))
	if tgt_ea == null or not is_instance_valid(tgt_ea) or not tgt_ea.alive:
		return
	var u: Dictionary = unit_states[cid] as Dictionary
	var sheet: Dictionary = u.get("sheet", {}) as Dictionary
	var flip_aa: bool = bool(entry.get("flip_aa", false))

	_spawn_party_auto_attack_vfx(cid, actor, u, tgt_ea, flip_aa)

	var pwr: float = maxf(float(sheet.get("phys_power", 16.0)), float(sheet.get("spell_power", 14.0)) * 0.85)
	_deal_damage_to_enemy(
		cid, actor.position, tgt_ea, pwr, 0.92, "none", 10.0,
		float(sheet.get("crit_pct", 0.05)), float(sheet.get("crit_mult", 1.6)),
		false, 0.0, float(sheet.get("ward_break_mult", 1.0)), float(sheet.get("synergy_dmg_mult", 1.0)),
		false, float(sheet.get("threat_mult", 1.0)), 0.0, ""
	)
	if (
		cid == "gu_changqing"
		and int(u.get("aa_combo", 0)) == 2
		and bool(CampaignState.world_flags.get("peddler_gem_bought", false))
		and tgt_ea.alive
		and unit_states.has(tgt_ea.actor_id)
	):
		var eu_aa_ec: Dictionary = unit_states[tgt_ea.actor_id] as Dictionary
		_apply_ward_damage_only(eu_aa_ec, tgt_ea, 6.0 * float(sheet.get("ward_break_mult", 1.0)))
		_apply_direct_enemy_hp_loss(
			eu_aa_ec, tgt_ea, maxi(3, int(round(pwr * 0.25))), "metal", false,
			"aa_echo_%d" % int(combat_clock_sec * 10.0)
		)


func _spawn_party_auto_attack_vfx(cid: String, actor: BattleActor, u: Dictionary, tgt_ea: BattleActor, flip_aa: bool) -> void:
	var combo_idx: int = (int(u.get("aa_combo", -1)) + 1) % 3
	u["aa_combo"] = combo_idx
	var is_finisher: bool = (combo_idx == 2)
	var sheet: Dictionary = u.get("sheet", {}) as Dictionary
	var wpn_pos: Vector2 = actor.get_vfx_origin_world("weapon")
	var tgt_chest: Vector2 = tgt_ea.get_vfx_origin_world("chest")
	var dir: Vector2 = tgt_ea.position - actor.position
	var dir_n: Vector2 = dir.normalized() if dir.length_squared() > 0.01 else Vector2.RIGHT

	if stage_3d != null:
		if cid == "shen_qinghe":
			stage_3d.spawn_flying_sword_3d(actor.position, tgt_ea.position, "wood", 0.17, 0.0, 0.24, "needle")
			if is_finisher:
				stage_3d.spawn_flying_sword_3d(actor.position + Vector2(0.0, -14.0), tgt_ea.position, "water", 0.18, 0.04, 0.32, "needle")
				stage_3d.spawn_element_spell_3d("ink_burst", actor.position, tgt_ea.position, "wood", 0.65, 0.24)
		elif cid == "pei_zhao":
			var m_pei3: Dictionary = CampaignState.party_members.get("pei_zhao", {}) as Dictionary
			var is_fire3: bool = (str(m_pei3.get("active_spec", "spec_a")) == "spec_b")
			var p3_elem: String = "fire" if is_fire3 else "gold_assist"
			stage_3d.spawn_slash_arc_3d(actor.position + dir_n * 22.0, dir_n, 2 if is_finisher else 1, p3_elem, actor)
			if is_finisher:
				stage_3d.spawn_element_spell_3d("ink_burst", actor.position, tgt_ea.position, p3_elem, 0.80, 0.26)
				stage_3d.spawn_element_spell_3d("shockwave", tgt_ea.position, tgt_ea.position, p3_elem, 1.05, 0.32)
		else:
			var has_echo3: bool = bool(CampaignState.world_flags.get("peddler_gem_bought", false))
			if float(sheet.get("attack_range_px", 145.0)) >= 190.0:
				stage_3d.spawn_flying_sword_3d(actor.position, tgt_ea.position, "metal", 0.16, 0.0, 0.26, "sword")
				if is_finisher:
					stage_3d.spawn_flying_sword_3d(actor.position + Vector2(0.0, -18.0), tgt_ea.position, "water", 0.17, 0.04, 0.36, "sword")
					if has_echo3:
						stage_3d.spawn_flying_sword_3d(actor.position + Vector2(0.0, -34.0), tgt_ea.position, "gold_assist", 0.17, 0.06, 0.44, "sword")
					stage_3d.spawn_element_spell_3d("ink_burst", actor.position, tgt_ea.position, "metal", 0.76, 0.24)
			else:
				stage_3d.spawn_slash_arc_3d(actor.position + dir_n * 20.0, dir_n, 2 if is_finisher else 1, "metal", actor)
				if is_finisher:
					if has_echo3:
						stage_3d.spawn_flying_sword_3d(actor.position + Vector2(0.0, -28.0), tgt_ea.position, "gold_assist", 0.16, 0.04, 0.38, "sword")
					stage_3d.spawn_element_spell_3d("ink_burst", actor.position, tgt_ea.position, "metal", 0.78, 0.24)

	if sky_vfx == null:
		return
	if cid == "shen_qinghe":
		var cast_p: Vector2 = actor.get_vfx_origin_world("cast")
		sky_vfx.spawn_needle_projectile(cast_p, tgt_chest, "wood", 0.16)
		if is_finisher:
			sky_vfx.spawn_needle_projectile(cast_p + Vector2(0.0, -14.0), tgt_chest + Vector2(0.0, -10.0), "water", 0.17, 0.04)
			sky_vfx.spawn_ink_impact_burst(tgt_chest, "wood", 0.58, 0.22, 0.15)
		sky_vfx.spawn_particle_burst(tgt_chest, "hit_wood", 12 if is_finisher else 7)
	elif cid == "pei_zhao":
		var m_pei: Dictionary = CampaignState.party_members.get("pei_zhao", {}) as Dictionary
		var is_fire_spec: bool = (str(m_pei.get("active_spec", "spec_a")) == "spec_b")
		var p_style: String = "fire_blade" if is_fire_spec else "metal_gold"
		var arc_r: float = 132.0 if is_finisher else 112.0
		sky_vfx.spawn_slash_arc(wpn_pos, dir, p_style, arc_r, 0.25, flip_aa)
		sky_vfx.spawn_sword_clash_spark(tgt_chest, 0.68 if is_finisher else 0.50, 0.20, 0.02)
		if is_finisher:
			sky_vfx.spawn_slash_arc(wpn_pos, dir.rotated(0.22), "ink_cyan", 118.0, 0.24, not flip_aa, 0.04)
			sky_vfx.spawn_ink_impact_burst(tgt_chest, "fire" if is_fire_spec else "metal", 0.72, 0.24, 0.04)
			sky_vfx.spawn_shockwave_ring(tgt_ea.position, 82.0, UIThemeBuilder.COL_CINNABAR_RED if is_fire_spec else UIThemeBuilder.COL_BRONZE_GOLD, 0.30)
		sky_vfx.spawn_particle_burst(tgt_chest, "hit_fire" if is_fire_spec else "hit_metal", 16 if is_finisher else 10)
	else:
		var has_echo: bool = bool(CampaignState.world_flags.get("peddler_gem_bought", false))
		if float(sheet.get("attack_range_px", 145.0)) >= 190.0:
			sky_vfx.spawn_sword_projectile(wpn_pos, tgt_chest, "metal", 0.15, 14.0, 0.96, 0.0, true)
			sky_vfx.spawn_sword_clash_spark(tgt_chest, 0.64 if is_finisher else 0.48, 0.20, 0.14)
			if is_finisher:
				sky_vfx.spawn_sword_projectile(wpn_pos + Vector2(0.0, -18.0), tgt_chest, "water", 0.16, -12.0, 0.88, 0.04, false)
				if has_echo:
					sky_vfx.spawn_ancient_echo_sword(actor.position + Vector2(0.0, -58.0), tgt_chest, 26.0, 0.05)
				sky_vfx.spawn_ink_impact_burst(tgt_chest, "metal", 0.68, 0.24, 0.14)
			sky_vfx.spawn_particle_burst(tgt_chest, "hit_metal", 14 if is_finisher else 8)
		else:
			sky_vfx.spawn_slash_arc(wpn_pos, dir, "ink_cyan", 124.0 if is_finisher else 108.0, 0.25, flip_aa)
			sky_vfx.spawn_sword_clash_spark(tgt_chest, 0.68 if is_finisher else 0.52, 0.20, 0.02)
			if is_finisher:
				sky_vfx.spawn_slash_arc(wpn_pos, dir.rotated(-0.24), "metal_gold", 116.0, 0.24, not flip_aa, 0.04)
				if has_echo:
					sky_vfx.spawn_ancient_echo_sword(actor.position + Vector2(0.0, -54.0), tgt_chest, 22.0, 0.04)
				sky_vfx.spawn_ink_impact_burst(tgt_chest, "metal", 0.70, 0.24, 0.04)
			sky_vfx.spawn_particle_burst(tgt_chest, "hit_metal", 15 if is_finisher else 9)


func _try_execute_party_skill(cid: String, skill_id: String, target_id: String, is_player_input: bool) -> bool:
	if skill_id == "" or not party_actors.has(cid):
		return false
	var actor: BattleActor = party_actors[cid] as BattleActor
	if not actor.alive:
		return false
	var u: Dictionary = unit_states[cid] as Dictionary
	var sdef: Dictionary = DataDB.get_skill(skill_id)
	if sdef.is_empty():
		return false

	var uses_gcd: bool = bool(sdef.get("uses_gcd", true))
	if uses_gcd and float(u.get("gcd_timer", 0.0)) > 0.0:
		return false
	if bool(u.get("casting", false)) and uses_gcd:
		return false

	var cds: Dictionary = u.get("cooldowns", {}) as Dictionary
	if cds.has(skill_id):
		return false
	if bool(sdef.get("is_blue_stunt", false)):
		var stunt_owner: String = _resolve_blue_stunt_owner_id(cid, skill_id)
		var owner_cds: Dictionary = (unit_states.get(stunt_owner, {}) as Dictionary).get("cooldowns", {}) as Dictionary
		if owner_cds.has(skill_id):
			return false

	var mp_cost: int = int(sdef.get("mp_cost", 0))
	if actor.mp < mp_cost:
		if is_player_input:
			NotifyHub.push_combat_banner("真元不足，可服回元灵丹或平砍回气", "warn", "water")
		return false

	var att_cost: float = float(sdef.get("attunement_cost", 0.0))
	if att_cost > 0.0 and team_attunement < att_cost:
		if is_player_input:
			NotifyHub.push_combat_banner("同调气机未满 %.0f 点！" % att_cost, "warn", "wood")
		return false

	# 敌向技能距离与先手开怪校验
	var ttype: String = str(sdef.get("target_type", "enemy"))
	var resolved_target: String = target_id if target_id != "" else _resolve_skill_target_id(cid, sdef)
	if ttype == "enemy":
		var ea: BattleActor = _find_enemy_actor(resolved_target)
		if ea == null or not ea.alive:
			cycle_tab_enemy_target()
			ea = _find_enemy_actor(locked_enemy_id)
			if ea == null or not ea.alive:
				return false
			resolved_target = ea.actor_id
		var max_r: float = float(sdef.get("range_px", 260.0)) + _get_actor_body_pad(ea)
		if actor.position.distance_to(ea.position) > max_r + 32.0:
			if is_player_input:
				# 自动走近射程并入队执行
				actor.move_waypoint = ea.position + (actor.position - ea.position).normalized() * (max_r * 0.85)
				actor.has_move_waypoint = true
				u["queued_skill_id"] = skill_id
				u["queued_target_id"] = resolved_target
			return false
		# 脱战先手远程施法直接开怪并赋【先机】（木人桩不入战）
		var eu: Dictionary = unit_states.get(ea.actor_id, {}) as Dictionary
		if not bool(eu.get("engaged", false)) and not _is_training_dummy_unit(eu):
			_engage_enemy_group(str(eu.get("group_id", "")), cid, true)

	# 扣除资源与启动 GCD
	actor.mp = maxi(0, actor.mp - mp_cost)
	if att_cost > 0.0:
		team_attunement = maxf(0.0, team_attunement - att_cost)

	var sheet: Dictionary = u.get("sheet", {}) as Dictionary
	var eff_haste: float = clampf(float(sheet.get("haste_pct", 0.0)) + party_haste_buff_val + (0.15 if preemptive_buff_timer > 0.0 else 0.0), 0.0, 0.45)
	if uses_gcd:
		var gcd_dur: float = maxf(StatLedger.MIN_GCD_SEC, StatLedger.BASE_GCD_SEC / (1.0 + eff_haste))
		u["gcd_timer"] = gcd_dur
		u["gcd_total"] = gcd_dur

	var base_cast: float = float(sdef.get("cast_time_sec", 0.0))
	if base_cast > 0.0:
		var actual_cast: float = StatLedger.compute_actual_cast_time(base_cast, eff_haste)
		u["casting"] = true
		u["pre_release_started"] = false
		u["cast_skill_id"] = skill_id
		u["cast_target_id"] = resolved_target
		u["cast_progress"] = 0.0
		u["cast_duration"] = actual_cast
		u["cast_refund_mp"] = mp_cost
		u["cast_refund_att"] = att_cost
		actor.is_casting = true
		actor.cast_skill_name = DataDB.loc(str(sdef.get("name_key", skill_id)))
		actor.cast_anim_state = str(sdef.get("cast_anim_state", "cast_loop"))
		actor.cast_progress = 0.0
		actor.cast_duration = actual_cast
		actor.cast_interruptible = true
		var cast_tgt_a: BattleActor = _find_any_actor(resolved_target)
		if cast_tgt_a != null and cast_tgt_a != actor and cast_tgt_a.alive:
			actor.set_facing(cast_tgt_a.position - actor.position)
			u["cast_fallback_pos"] = cast_tgt_a.position
		else:
			u["cast_fallback_pos"] = actor.position + actor.facing_dir * 120.0
		if ground_vfx != null:
			ground_vfx.spawn_cast_seal(actor.position, str(sdef.get("element", "wood")), 92.0, actual_cast + 0.22)
		if sky_vfx != null and not sky_vfx.use_3d_stage_dedup:
			sky_vfx.spawn_qi_ribbon(actor, actor.get_vfx_origin_world("cast"), str(sdef.get("element", "wood")), 1.02, maxf(0.18, actual_cast - 0.16))
		if audio_director != null:
			audio_director.play_sfx("sfx_skill_cast_seal", AudioDirector.TIER_C)
		combat_hud_dirty.emit()
		return true

	_resolve_party_skill_effect(cid, skill_id, resolved_target, false)
	combat_hud_dirty.emit()
	return true


func _resolve_party_skill_effect(cid: String, skill_id: String, target_id: String, from_cast_finish: bool = false) -> void:
	if not party_actors.has(cid):
		return
	var actor: BattleActor = party_actors[cid] as BattleActor
	var u: Dictionary = unit_states[cid] as Dictionary
	var sheet: Dictionary = u.get("sheet", {}) as Dictionary
	var sdef: Dictionary = DataDB.get_skill(skill_id)
	var cd_owner_id: String = _resolve_blue_stunt_owner_id(cid, skill_id) if bool(sdef.get("is_blue_stunt", false)) else cid
	var cd_owner_u: Dictionary = unit_states.get(cd_owner_id, u) as Dictionary
	var cds: Dictionary = cd_owner_u.get("cooldowns", {}) as Dictionary
	var cd_tots: Dictionary = cd_owner_u.get("cooldown_totals", {}) as Dictionary
	var cd_sec: float = float(sdef.get("cooldown_sec", 0.0))
	if cd_sec > 0.0:
		cds[skill_id] = cd_sec
		cd_tots[skill_id] = cd_sec

	var elem: String = str(sdef.get("element", "none"))
	var ttype: String = str(sdef.get("target_type", "enemy"))
	var sname: String = DataDB.loc(str(sdef.get("name_key", skill_id)))
	var att_gain: float = float(sdef.get("attunement_gain", 4.0))
	team_attunement = minf(RtwpSimStep.MAX_ATTUNEMENT, team_attunement + att_gain)
	actor.active_trail_element = elem if (elem != "" and elem != "none") else ("gold_assist" if cid == "pei_zhao" else "metal")

	var is_ctrl: bool = (cid == get_controlled_char_id())
	var sfx_tier: int = AudioDirector.TIER_A if is_ctrl else AudioDirector.TIER_B
	if ground_vfx != null and (from_cast_finish or ttype == "ally" or ttype == "party" or ttype == "self"):
		ground_vfx.spawn_cast_seal(actor.position, elem if elem != "none" else "metal", 88.0, 0.72)

	# A1: 单一宋明工笔墨卷大招横幅（绝不叠加 3D 灰方框遮挡首领血条）+ 0.18s 瞬间缓时演出
	if bool(sdef.get("is_bond_ultimate", false)):
		if audio_director != null:
			audio_director.play_sfx("sfx_bond_ult_qinglian", AudioDirector.TIER_S)
		ultimate_cutin_triggered.emit("cutin_bond_qinglian", "双人羁绊合击 · 青莲引剑", "青莲剑渡 · 涤荡群妖护罡")
		NotifyHub.push_combat_banner("【双人羁绊合击 · %s】剑莲涤世！" % sname, "ultimate", "wood")
		if not SaveManager.reduced_motion:
			_ult_slowmo_timer = maxf(_ult_slowmo_timer, 0.12)
	elif skill_id == "sk_gu_sword_box_burst":
		if audio_director != null:
			audio_director.play_sfx("sfx_sword_box_hum", AudioDirector.TIER_S)
		ultimate_cutin_triggered.emit("cutin_gu_sword_box", "本命古宝 · 断玉混元引", "剑匣初鸣 · 万剑破罡")
		NotifyHub.push_combat_banner("【断玉剑匣 · %s】古匣吞光万剑破罡！" % sname, "ultimate", "metal")
		if not SaveManager.reduced_motion:
			_ult_slowmo_timer = maxf(_ult_slowmo_timer, 0.12)
	elif skill_id == "sk_pei_starfall_sword":
		if audio_director != null:
			audio_director.play_sfx("sfx_sword_box_hum", AudioDirector.TIER_S)
		ultimate_cutin_triggered.emit("cutin_pei_starfall", "剑阁灵宝 · 天剑坠星", "惊鸿剑穗 · 天外金芒")
		NotifyHub.push_combat_banner("【剑阁灵宝 · %s】金芒坠星贯日！" % sname, "ultimate", "metal")
		if not SaveManager.reduced_motion:
			_ult_slowmo_timer = maxf(_ult_slowmo_timer, 0.12)
	elif skill_id == "sk_shen_herb_field":
		ultimate_cutin_triggered.emit("cutin_bond_qinglian", "青囊绝学 · %s" % sname, "百草生机 · 济世净瘴")
		NotifyHub.push_combat_banner("【青囊绝学 · %s】百草生机域展开！" % sname, "ultimate", "wood")

	# 蓝字特技提示与实战使用标记
	if bool(sdef.get("is_blue_stunt", false)):
		_stunt_used_this_fight = true
		NotifyHub.push_combat_banner("【古宝蓝字特技 · %s】！" % sname, "stunt", elem)

	var sk_is_aoe: bool = float(sdef.get("aoe_radius_px", 0.0)) > 0.0
	var sk_idx: int = 2 if sk_is_aoe else 1
	var sk_anim: String = str(sdef.get("anim_state", ""))
	if sk_anim == "":
		sk_anim = "cast_release" if (ttype == "ally" or ttype == "party" or ttype == "self") else ("attack_2" if sk_is_aoe else "attack_1")

	if ttype == "ally" or ttype == "party" or ttype == "self":
		var sup_tgt_id: String = target_id
		if ttype == "ally":
			var ally: BattleActor = _find_ally_or_pet_actor(target_id)
			if ally == null or not ally.alive:
				ally = actor
			sup_tgt_id = ally.actor_id
			if ally != actor:
				actor.set_facing(ally.position - actor.position)
		if not from_cast_finish:
			_play_ssot_anim(actor, sk_anim, 1)
		var sup_delay: float = 0.0 if from_cast_finish else maxf(0.0, AnimClipTiming.get_hit_delay_sec(actor.sprite_id, sk_anim, 1) + float(sdef.get("hit_offset_override_sec", 0.0)))
		var sup_payload: Dictionary = {
			"kind": "party_support",
			"delay": sup_delay,
			"caster_id": cid,
			"skill_id": skill_id,
			"target_id": sup_tgt_id,
			"sfx_tier": sfx_tier,
		}
		if sup_delay > 0.001:
			_pending_hits.append(sup_payload)
		else:
			_execute_pending_party_support(sup_payload)
		return

	# ==================== 敌向攻击 / 打断 / 嘲讽 / 范围技 ====================
	var main_ea: BattleActor = _find_enemy_actor(target_id)
	var allow_fallback_aoe: bool = sk_is_aoe or float(sdef.get("party_heal_coeff", 0.0)) > 0.0
	var fallback_pos: Vector2 = u.get("cast_fallback_pos", actor.position + actor.facing_dir * 120.0) as Vector2
	var dummy_only_hint: bool = false
	if main_ea != null and is_instance_valid(main_ea) and main_ea.alive:
		fallback_pos = main_ea.position
		dummy_only_hint = (not in_combat) and _is_training_dummy_unit(unit_states.get(main_ea.actor_id, {}) as Dictionary)
	elif not allow_fallback_aoe:
		return

	var pre_dash_pos: Vector2 = actor.position
	if main_ea != null and is_instance_valid(main_ea) and main_ea.alive:
		var dash_pad: float = _get_actor_body_pad(main_ea)
		if bool(sdef.get("dash_to_melee", false)) and actor.position.distance_to(main_ea.position) > 105.0 + dash_pad:
			var raw_dash_dest: Vector2 = main_ea.position + (actor.position - main_ea.position).normalized() * (88.0 + dash_pad)
			var clamped_dest: Vector2 = _resolve_move_collision(pre_dash_pos, raw_dash_dest, _last_zone_bounds)
			var dash_delta: Vector2 = clamped_dest - pre_dash_pos
			var dash_dir: Vector2 = (main_ea.position - pre_dash_pos).normalized()
			if stage_3d != null:
				stage_3d.spawn_dash_afterimage_3d(pre_dash_pos, dash_dir, actor.sprite_id)
			elif sky_vfx != null:
				sky_vfx.spawn_dash_afterimage(actor, pre_dash_pos, Color(0.62, 0.94, 0.86, 0.56), 0.32)
			_start_actor_slide(actor, dash_delta, 0.16, _last_zone_bounds, [0.06, 0.12])

	actor.set_facing(fallback_pos - actor.position)
	if not from_cast_finish:
		_play_ssot_anim(actor, sk_anim, sk_idx)

	# 1. 处理嘲讽（Taunt：CB-12 ④ 对齐振锋/指剑挑衅 contact_u 帧排程）
	if bool(sdef.get("is_taunt", false)):
		if main_ea == null or not is_instance_valid(main_ea) or not main_ea.alive:
			return
		var t_delay: float = 0.0 if from_cast_finish else maxf(0.0, AnimClipTiming.get_hit_delay_sec(actor.sprite_id, sk_anim, sk_idx) + float(sdef.get("hit_offset_override_sec", 0.0)))
		var t_payload: Dictionary = {
			"kind": "party_taunt",
			"delay": t_delay,
			"caster_id": cid,
			"skill_id": skill_id,
			"target_id": main_ea.actor_id,
			"sfx_tier": sfx_tier,
		}
		if t_delay > 0.001:
			_pending_hits.append(t_payload)
		else:
			_execute_pending_party_taunt(t_payload)
		return

	# 2. 处理专属打断技（Q 键，<50ms 瞬发判定，动作已压缩为 0.25s 瞬刺 contact_u=0.06）
	if bool(sdef.get("is_interrupt", false)) and main_ea != null and is_instance_valid(main_ea) and main_ea.alive:
		var eu_int: Dictionary = unit_states.get(main_ea.actor_id, {}) as Dictionary
		var int_res: Dictionary = RtwpSimStep.try_interrupt_cast(
			bool(eu_int.get("casting", false)),
			bool(eu_int.get("cast_interruptible", true)),
			float(eu_int.get("ward_max", 0.0)),
			float(eu_int.get("ward_current", 0.0))
		)
		if bool(int_res.get("interrupted", false)):
			eu_int["casting"] = false
			eu_int["post_cast_telegraph"] = false
			eu_int["pre_release_started"] = false
			eu_int["lockout_timer"] = float(int_res.get("lockout_sec", 3.0))
			main_ea.is_casting = false
			main_ea.lockout_timer = float(eu_int["lockout_timer"])
			main_ea.trigger_hit_flash(0.09, 0.60, "metal")
			trigger_hitstop(0.085, true)
			trigger_camera_shake(8.2, 0.22, (main_ea.position - pre_dash_pos).normalized())
			if stage_3d != null:
				stage_3d.spawn_element_spell_3d("interrupt_seal", actor.position, main_ea.position, "gold_assist", 1.18, 0.42)
				stage_3d.spawn_element_spell_3d("ink_burst", actor.position, main_ea.position, "gold_assist", 1.28, 0.34)
				stage_3d.spawn_element_spell_3d("shockwave", main_ea.position, main_ea.position, "gold_assist", 1.85, 0.44)
			if sky_vfx != null:
				sky_vfx.spawn_interrupt_cross_seal(main_ea.get_vfx_origin_world("chest"), 0.92, 0.38)
				sky_vfx.spawn_ink_impact_burst(main_ea.get_vfx_origin_world("chest"), "metal", 1.15, 0.30)
				sky_vfx.spawn_particle_burst(main_ea.get_vfx_origin_world("overhead"), "interrupt_shatter", 26)
			var bonus_wd: float = float(int_res.get("bonus_ward_damage", 0.0))
			if bonus_wd > 0.0:
				_apply_ward_damage_only(eu_int, main_ea, bonus_wd)
			# 青云惊鸿套 3件效果：成功打断后 5 秒削罡 +20%
			if (sheet.get("active_set_effects", []) as Array).has("interrupt_ward_buff_20"):
				u["ward_buff_timer"] = 5.0
			if audio_director != null:
				audio_director.play_sfx("sfx_interrupt_shatter", AudioDirector.TIER_S)
			NotifyHub.push_combat_banner("【打断破功】%s 封脉 3 秒！" % main_ea.display_name, "interrupt", "metal")
		elif str(int_res.get("reason", "")) == "uninterruptible_red":
			NotifyHub.push_combat_banner("暗红锁链危招不可常规打断，速走位或击破护罡！", "warn", "fire")

	# 3. 严格由 AnimClipTiming SSOT + 真多段弹道抵达同步（CB-15）派生命中时间点
	var hit_override: float = float(sdef.get("hit_offset_override_sec", 0.0))
	var eff_tgt_id: String = main_ea.actor_id if (main_ea != null and is_instance_valid(main_ea)) else target_id
	var barrage_spec: Dictionary = _get_skill_barrage_spec(skill_id, actor.position, fallback_pos)
	var flight_sec: float = float(barrage_spec.get("flight_sec", 0.0))
	var b_offsets: Array = barrage_spec.get("offsets", []) as Array
	var b_splits: Array = barrage_spec.get("splits", []) as Array

	if bool(sdef.get("is_interrupt", false)):
		_execute_pending_party_skill_hit({
			"kind": "party_skill",
			"delay": 0.0,
			"caster_id": cid,
			"skill_id": skill_id,
			"target_id": eff_tgt_id,
			"fallback_pos": fallback_pos,
			"dummy_only_hint": dummy_only_hint,
			"pre_dash_pos": pre_dash_pos,
			"sfx_tier": sfx_tier,
			"damage_split": 1.0,
			"hit_index": 0,
			"hit_count": 1,
			"is_final_hit": true,
			"skip_launch_vfx": false,
		})
		return

	var base_release_delays: Array[float] = [0.0]
	var base_splits: Array[float] = [1.0]
	if not from_cast_finish and float(sdef.get("cast_time_sec", 0.0)) <= 0.0:
		base_release_delays = AnimClipTiming.get_hit_delays_sec(actor.sprite_id, sk_anim, sk_idx)
		base_splits = AnimClipTiming.get_damage_splits(actor.sprite_id, sk_anim, sk_idx)
		if base_release_delays.is_empty():
			base_release_delays.append(0.0)

	# 远程投射物或多段剑阵：出手帧发射飞剑/法浪，抵达瞬间才逐段跳伤与爆点！
	if not b_offsets.is_empty() or flight_sec > 0.005:
		var rel_d0: float = maxf(0.0, base_release_delays[0] + hit_override)
		var launch_payload: Dictionary = {
			"kind": "party_skill_launch",
			"delay": rel_d0,
			"caster_id": cid,
			"skill_id": skill_id,
			"target_id": eff_tgt_id,
			"fallback_pos": fallback_pos,
			"pre_dash_pos": pre_dash_pos,
			"sfx_tier": sfx_tier,
			"flight_sec": flight_sec,
		}
		if rel_d0 > 0.001:
			_pending_hits.append(launch_payload)
		else:
			_execute_pending_party_skill_launch(launch_payload)

		var eff_offsets: Array = b_offsets if not b_offsets.is_empty() else [0.0]
		var eff_splits: Array = b_splits if not b_splits.is_empty() else [1.0]
		var b_cnt: int = eff_offsets.size()
		for bi: int in range(b_cnt):
			var arr_delay: float = rel_d0 + flight_sec + float(eff_offsets[bi])
			var sp_b: float = float(eff_splits[bi]) if bi < eff_splits.size() else (1.0 / float(b_cnt))
			var hit_p: Dictionary = {
				"kind": "party_skill",
				"delay": arr_delay,
				"caster_id": cid,
				"skill_id": skill_id,
				"target_id": eff_tgt_id,
				"fallback_pos": fallback_pos,
				"dummy_only_hint": dummy_only_hint,
				"pre_dash_pos": pre_dash_pos,
				"sfx_tier": sfx_tier,
				"damage_split": sp_b,
				"hit_index": bi,
				"hit_count": b_cnt,
				"is_final_hit": (bi == b_cnt - 1),
				"skip_launch_vfx": true,
			}
			if arr_delay > 0.001:
				_pending_hits.append(hit_p)
			else:
				_execute_pending_party_skill_hit(hit_p)
		return

	var hit_cnt: int = base_release_delays.size()
	for hi: int in range(hit_cnt):
		var d_i: float = maxf(0.0, base_release_delays[hi] + hit_override)
		var sp_i: float = base_splits[hi] if hi < base_splits.size() else (1.0 / float(hit_cnt))
		var payload_i: Dictionary = {
			"kind": "party_skill",
			"delay": d_i,
			"caster_id": cid,
			"skill_id": skill_id,
			"target_id": eff_tgt_id,
			"fallback_pos": fallback_pos,
			"dummy_only_hint": dummy_only_hint,
			"pre_dash_pos": pre_dash_pos,
			"sfx_tier": sfx_tier,
			"damage_split": sp_i,
			"hit_index": hi,
			"hit_count": hit_cnt,
			"is_final_hit": (hi == hit_cnt - 1),
			"skip_launch_vfx": false,
		}
		if d_i > 0.001:
			_pending_hits.append(payload_i)
		else:
			_execute_pending_party_skill_hit(payload_i)


func _get_skill_barrage_spec(skill_id: String, caster_pos: Vector2, target_pos: Vector2) -> Dictionary:
	var dist_px: float = caster_pos.distance_to(target_pos)
	var proj_t: float = clampf(dist_px / 2200.0, 0.05, 0.13)
	match skill_id:
		"sk_gu_sword_box_burst":
			return {
				"flight_sec": 0.04,
				"offsets": [0.0, 0.028, 0.056, 0.084, 0.112, 0.144],
				"splits": [0.14, 0.14, 0.15, 0.15, 0.18, 0.24],
			}
		"sk_pei_starfall_sword":
			return {
				"flight_sec": 0.04,
				"offsets": [0.0, 0.028, 0.056, 0.084, 0.112, 0.144],
				"splits": [0.14, 0.14, 0.15, 0.15, 0.18, 0.24],
			}
		"ult_qinglian_sword":
			return {
				"flight_sec": 0.02,
				"offsets": [0.0, 0.022, 0.044, 0.066, 0.088],
				"splits": [0.16, 0.17, 0.18, 0.21, 0.28],
			}
		"sk_gu_qingming_qi":
			return {
				"flight_sec": proj_t,
				"offsets": [0.0, 0.042, 0.086],
				"splits": [0.30, 0.32, 0.38],
			}
		"sk_gu_gale_blades":
			# 吟唱 1.1s 结束瞬间首道风刃立刻贯敌，后续两道紧随切割（三段真多段！）
			return {
				"flight_sec": 0.0,
				"offsets": [0.0, 0.058, 0.118],
				"splits": [0.30, 0.32, 0.38],
			}
		"stunt_poxue_assault":
			# 破血狂攻：契合描述“狂劈两记重锋”真二段重斩！
			return {
				"flight_sec": 0.0,
				"offsets": [0.0, 0.125],
				"splits": [0.46, 0.54],
			}
		"sk_gu_flame_sword":
			return {
				"flight_sec": clampf(dist_px / 3200.0, 0.03, 0.08),
				"offsets": [0.0],
				"splits": [1.0],
			}
		"sk_gu_frost_stream", "sk_shen_wither_thorn", "sk_shen_frost_dew", "sk_shen_leech_briar", "sk_pei_prairie_array":
			return {
				"flight_sec": proj_t,
				"offsets": [0.0],
				"splits": [1.0],
			}
		_:
			return {}


func _execute_pending_party_skill_launch(entry: Dictionary) -> void:
	var cid: String = str(entry.get("caster_id", ""))
	var skill_id: String = str(entry.get("skill_id", ""))
	if not party_actors.has(cid):
		return
	var actor: BattleActor = party_actors[cid] as BattleActor
	if actor == null or not is_instance_valid(actor) or not actor.alive:
		return
	var sdef: Dictionary = DataDB.get_skill(skill_id)
	if sdef.is_empty():
		return
	var main_ea: BattleActor = _find_enemy_actor(str(entry.get("target_id", "")))
	var main_alive: bool = (main_ea != null and is_instance_valid(main_ea) and main_ea.alive)
	var target_pos: Vector2 = main_ea.position if main_alive else (entry.get("fallback_pos", actor.position + actor.facing_dir * 120.0) as Vector2)
	var pre_dash_pos: Vector2 = entry.get("pre_dash_pos", actor.position) as Vector2
	var elem: String = str(sdef.get("element", "metal"))
	var sfx_tier: int = int(entry.get("sfx_tier", AudioDirector.TIER_B))

	if ground_vfx != null:
		ground_vfx.spawn_cast_seal(actor.position, elem if elem != "none" else "metal", 84.0, 0.58)
	if not bool(sdef.get("is_bond_ultimate", false)) and audio_director != null:
		audio_director.play_element_sfx(elem, sfx_tier)
	_spawn_party_skill_vfx(cid, actor, skill_id, sdef, main_ea if main_alive else null, target_pos, pre_dash_pos, 0, 1)


func _execute_pending_party_support(entry: Dictionary) -> void:
	var cid: String = str(entry.get("caster_id", ""))
	var skill_id: String = str(entry.get("skill_id", ""))
	if not party_actors.has(cid) or not unit_states.has(cid):
		return
	var actor: BattleActor = party_actors[cid] as BattleActor
	if actor == null or not is_instance_valid(actor) or not actor.alive:
		return
	var u: Dictionary = unit_states[cid] as Dictionary
	var sheet: Dictionary = u.get("sheet", {}) as Dictionary
	var sdef: Dictionary = DataDB.get_skill(skill_id)
	if sdef.is_empty():
		return
	var elem: String = str(sdef.get("element", "none"))
	var ttype: String = str(sdef.get("target_type", "self"))
	var sfx_tier: int = int(entry.get("sfx_tier", AudioDirector.TIER_B))

	if ttype == "ally":
		var ally: BattleActor = _find_ally_or_pet_actor(str(entry.get("target_id", "")))
		if ally == null or not ally.alive:
			ally = actor
		if audio_director != null:
			audio_director.play_sfx("sfx_heal_chime", sfx_tier)
		if ground_vfx != null:
			ground_vfx.spawn_ground_healing_lotus(ally.position, 128.0 if skill_id == "sk_shen_sweet_rain" else 98.0, 1.55)
		if stage_3d != null:
			if ally != actor:
				stage_3d.spawn_flying_sword_3d(actor.position, ally.position, elem, 0.16, 0.0, 0.24, "needle")
			stage_3d.spawn_element_spell_3d("wood_lotus", ally.position, ally.position, elem if elem != "none" else "wood", 1.15 if skill_id == "sk_shen_sweet_rain" else 0.92, 0.62)
			stage_3d.spawn_element_spell_3d("shockwave", ally.position, ally.position, elem if elem != "none" else "wood", 1.25 if skill_id == "sk_shen_sweet_rain" else 0.96, 0.44)
		if sky_vfx != null:
			if ally != actor:
				sky_vfx.spawn_needle_projectile(actor.get_vfx_origin_world("cast"), ally.get_vfx_origin_world("chest"), elem, 0.14)
			sky_vfx.spawn_heal_ribbons(ally, elem, 1.42 if skill_id == "sk_shen_sweet_rain" else 1.12)
			sky_vfx.spawn_shockwave_ring(ally.position, 118.0 if skill_id == "sk_shen_sweet_rain" else 88.0, UIThemeBuilder.COL_JADE_GREEN, 0.42)
		var heal_amt: int = maxi(6, int(round(float(sheet.get("heal_power", 20.0)) * float(sdef.get("heal_coeff", 1.4)))))
		_apply_ally_heal(ally.actor_id, ally, heal_amt, bool(sdef.get("cleanse_debuff", false)), cid)
		if float(sdef.get("hot_duration_sec", 0.0)) > 0.0 and unit_states.has(ally.actor_id):
			var au: Dictionary = unit_states[ally.actor_id] as Dictionary
			au["hot_timer"] = float(sdef.get("hot_duration_sec", 6.0))
			au["hot_hps"] = float(sheet.get("heal_power", 20.0)) * float(sdef.get("hot_coeff", 0.35))
		combat_hud_dirty.emit()
		return

	if audio_director != null:
		audio_director.play_sfx("sfx_skill_cast_seal" if float(sdef.get("shield_coeff", 0.0)) > 0.0 else "sfx_heal_chime", sfx_tier)
	var targets: Array[BattleActor] = []
	if ttype == "self":
		targets.append(actor)
	else:
		targets = _get_all_living_allies_and_pet()
	var h_coeff: float = float(sdef.get("heal_coeff", 0.0))
	var h_pct: float = float(sdef.get("heal_max_hp_pct", 0.0))
	var sh_coeff: float = float(sdef.get("shield_coeff", 0.0))
	var dr_val: float = float(sdef.get("dr_pct", 0.0))
	var b_dur: float = float(sdef.get("buff_duration_sec", 5.0))
	if ground_vfx != null:
		if skill_id == "sk_shen_herb_field":
			ground_vfx.spawn_ground_healing_lotus(actor.position, 236.0, 3.60)
		elif skill_id == "sk_gu_ward_guard":
			ground_vfx.spawn_cast_seal(actor.position, "metal", 122.0, 1.15)
		elif skill_id == "stunt_jingqing_jade":
			ground_vfx.spawn_cast_seal(actor.position, "water", 168.0, 1.55)
		elif h_coeff > 0.0 or h_pct > 0.0:
			ground_vfx.spawn_ground_healing_lotus(actor.position, 178.0, 2.05)
		else:
			ground_vfx.spawn_cast_seal(actor.position, elem if elem != "none" else "metal", 116.0, 1.05)
	if stage_3d != null:
		var sup_vfx_style: String = str(sdef.get("vfx_style", ""))
		if sup_vfx_style == "earth_aegis" or skill_id == "sk_gu_mountain_stance":
			stage_3d.spawn_shield_dome_3d(actor.position, "earth", 1.48, 0.72)
			stage_3d.spawn_element_spell_3d("shockwave", actor.position, actor.position, "earth", 1.68, 0.52)
		elif sup_vfx_style == "fire_mantle" or skill_id == "sk_pei_flame_mantle":
			stage_3d.spawn_shield_dome_3d(actor.position, "fire", 1.52, 0.72)
			stage_3d.spawn_element_spell_3d("shockwave", actor.position, actor.position, "fire", 1.72, 0.52)
		elif sup_vfx_style == "jade_ward_guard" or skill_id == "sk_gu_ward_guard":
			stage_3d.spawn_shield_dome_3d(actor.position, "gold_assist", 1.48, 0.72)
			stage_3d.spawn_element_spell_3d("shockwave", actor.position, actor.position, "gold_assist", 1.65, 0.50)
		elif sup_vfx_style == "wood_lotus_aegis" or skill_id == "sk_shen_lotus_aegis":
			stage_3d.spawn_shield_dome_3d(actor.position, "wood", 1.65, 0.76)
			stage_3d.spawn_element_spell_3d("wood_lotus", actor.position, actor.position, "wood", 1.24, 0.66)
			stage_3d.spawn_element_spell_3d("shockwave", actor.position, actor.position, "wood", 1.85, 0.54)
		elif sup_vfx_style == "water_spring_wave" or sup_vfx_style == "water_cleanse_jade" or skill_id == "sk_shen_spring_wave" or skill_id == "stunt_jingqing_jade":
			stage_3d.spawn_element_spell_3d("water_dragon", actor.position + Vector2(-80.0, 12.0), actor.position + Vector2(95.0, -14.0), "water", 1.15, 0.52)
			stage_3d.spawn_element_spell_3d("shockwave", actor.position, actor.position, "water", 1.75, 0.52)
		elif h_coeff > 0.0 or h_pct > 0.0:
			stage_3d.spawn_element_spell_3d("wood_lotus", actor.position, actor.position, "wood", 1.45 if skill_id == "sk_shen_herb_field" else 1.15, 0.72)
			stage_3d.spawn_element_spell_3d("shockwave", actor.position, actor.position, "wood", 2.25 if skill_id == "sk_shen_herb_field" else 1.65, 0.52)
		else:
			var wave_elem3: String = elem if elem != "none" else "wood"
			stage_3d.spawn_element_spell_3d("shockwave", actor.position, actor.position, wave_elem3, 1.65, 0.52)
	if sky_vfx != null and (skill_id == "sk_shen_spring_wave" or skill_id == "stunt_jingqing_jade"):
		sky_vfx.spawn_water_dragon_wave(actor.get_vfx_origin_world("cast") + Vector2(-80.0, 12.0), actor.get_vfx_origin_world("cast") + Vector2(95.0, -14.0), 1.05, 0.46)
	var hot_dur_p: float = float(sdef.get("hot_duration_sec", 0.0))
	var hot_coeff_p: float = float(sdef.get("hot_coeff", 0.0))
	for t_ally: BattleActor in targets:
		var tu: Dictionary = unit_states.get(t_ally.actor_id, {}) as Dictionary
		var tot_h: int = 0
		if h_coeff > 0.0:
			tot_h += int(round(float(sheet.get("heal_power", 20.0)) * h_coeff))
		if h_pct > 0.0:
			tot_h += int(round(float(t_ally.max_hp) * h_pct))
		if tot_h > 0 or bool(sdef.get("cleanse_debuff", false)):
			_apply_ally_heal(t_ally.actor_id, t_ally, tot_h, bool(sdef.get("cleanse_debuff", false)), cid)
		if hot_dur_p > 0.0 and hot_coeff_p > 0.0 and not tu.is_empty():
			# CB-13 ③: 补齐沈清禾大招 sk_shen_herb_field 全队 6s 持续回春 HoT
			tu["hot_timer"] = hot_dur_p
			tu["hot_hps"] = float(sheet.get("heal_power", 20.0)) * hot_coeff_p
		if sh_coeff > 0.0:
			var add_sh: float = maxf(float(sheet.get("heal_power", 18.0)), float(sheet.get("phys_power", 18.0))) * sh_coeff
			tu["shield"] = float(tu.get("shield", 0.0)) + add_sh
			t_ally.shield = float(tu["shield"])
			var sh_el_t: String = "gold_assist" if skill_id == "sk_gu_ward_guard" else (elem if elem != "none" else "wood")
			t_ally.shield_element = sh_el_t
			if stage_3d != null and t_ally != actor and not t_ally.is_assist_standby:
				stage_3d.spawn_shield_dome_3d(t_ally.position, sh_el_t, 1.32, 0.62)
		if dr_val > 0.0:
			tu["dr_buff_pct"] = dr_val
			tu["dr_buff_timer"] = b_dur
		if ground_vfx != null and sh_coeff > 0.0:
			ground_vfx.spawn_cast_seal(t_ally.position, elem if elem != "none" else "wood", 78.0, 0.85)
		if sky_vfx != null:
			if ttype == "self":
				if not sky_vfx.use_3d_stage_dedup:
					sky_vfx.spawn_qi_ribbon(t_ally, t_ally.get_vfx_origin_world("chest"), elem if elem != "none" else "metal", 1.15, 0.72)
				sky_vfx.spawn_particle_burst(t_ally.get_vfx_origin_world("chest"), "heal_motes", 16)
			else:
				sky_vfx.spawn_heal_ribbons(t_ally, elem if elem != "none" else "wood", 1.25 if skill_id == "sk_shen_herb_field" else 1.05)
	if sky_vfx != null:
		var wave_r: float = 240.0 if skill_id == "sk_shen_herb_field" else 178.0
		sky_vfx.spawn_shockwave_ring(actor.position, wave_r, UIThemeBuilder.get_element_color(elem if elem != "none" else "wood"), 0.52)
	combat_hud_dirty.emit()


func _execute_pending_party_taunt(entry: Dictionary) -> void:
	var cid: String = str(entry.get("caster_id", ""))
	var skill_id: String = str(entry.get("skill_id", ""))
	if not party_actors.has(cid) or not unit_states.has(cid):
		return
	var actor: BattleActor = party_actors[cid] as BattleActor
	if actor == null or not is_instance_valid(actor) or not actor.alive:
		return
	var main_ea: BattleActor = _find_enemy_actor(str(entry.get("target_id", "")))
	if main_ea == null or not is_instance_valid(main_ea) or not main_ea.alive:
		return
	var u: Dictionary = unit_states[cid] as Dictionary
	var sheet: Dictionary = u.get("sheet", {}) as Dictionary
	var sdef: Dictionary = DataDB.get_skill(skill_id)
	var elem: String = str(sdef.get("element", "earth"))
	var sname: String = DataDB.loc(str(sdef.get("name_key", skill_id)))
	var sfx_tier: int = int(entry.get("sfx_tier", AudioDirector.TIER_B))

	var eu_taunt: Dictionary = unit_states.get(main_ea.actor_id, {}) as Dictionary
	var tbl_t: Dictionary = eu_taunt.get("threat_table", {}) as Dictionary
	var top_t: float = 10.0
	for tv: Variant in tbl_t.values():
		top_t = maxf(top_t, float(tv))
	tbl_t[cid] = top_t + float(sdef.get("flat_threat", 180.0))
	var dr_dur: float = float(sdef.get("buff_duration_sec", 4.5))
	eu_taunt["taunt_target_id"] = cid
	eu_taunt["taunt_timer"] = 3.5
	eu_taunt["target_id"] = cid
	u["shield"] = float(u.get("shield", 0.0)) + float(sheet.get("phys_power", 20.0)) * float(sdef.get("shield_coeff", 1.5))
	actor.shield = float(u["shield"])
	u["dr_buff_pct"] = float(sdef.get("dr_pct", 0.22))
	u["dr_buff_timer"] = dr_dur
	var is_metal_taunt: bool = (elem == "metal" or skill_id == "sk_pei_qingyun_challenge")
	actor.shield_element = "gold_assist" if is_metal_taunt else "earth"
	if ground_vfx != null:
		ground_vfx.spawn_ground_scorch_or_frost(actor.position, "metal" if is_metal_taunt else "earth", 148.0, 1.25)
	if stage_3d != null:
		stage_3d.spawn_shield_dome_3d(actor.position, "gold_assist" if is_metal_taunt else "earth", 1.46, 0.68)
		stage_3d.spawn_element_spell_3d("shockwave", actor.position, actor.position, "gold_assist" if is_metal_taunt else "earth", 1.88, 0.48)
		stage_3d.spawn_element_spell_3d("ink_burst", actor.position, main_ea.position, "gold_assist" if is_metal_taunt else elem, 0.96, 0.30)
	if sky_vfx != null:
		if not is_metal_taunt:
			sky_vfx.spawn_earth_crag_eruption(actor.position, 0.88, 0.50)
		sky_vfx.spawn_shockwave_ring(actor.position, 175.0, UIThemeBuilder.get_element_color(elem), 0.48)
		sky_vfx.spawn_ink_impact_burst(main_ea.get_vfx_origin_world("chest"), elem, 0.85, 0.26)
		sky_vfx.spawn_particle_burst(main_ea.get_vfx_origin_world("chest"), "hit_metal", 16)
	trigger_camera_shake(4.5, 0.14, (main_ea.position - actor.position).normalized())
	NotifyHub.push_combat_banner("%s【%s】强锁杀意 3.5 秒！" % [actor.display_name, sname], "taunt", "metal" if is_metal_taunt else "earth")
	if audio_director != null:
		if is_metal_taunt:
			audio_director.play_sfx("sfx_elem_metal", sfx_tier, false, 0.86, 1.0)
			audio_director.play_sfx("sfx_skill_heavy_impact", AudioDirector.TIER_B, false, 0.95, -3.0)
		else:
			audio_director.play_sfx("sfx_skill_heavy_impact", sfx_tier, false, 0.88, 0.5)
	combat_hud_dirty.emit()


func _execute_pending_party_skill_hit(entry: Dictionary) -> void:
	var cid: String = str(entry.get("caster_id", ""))
	var skill_id: String = str(entry.get("skill_id", ""))
	if not party_actors.has(cid) or not unit_states.has(cid):
		return
	var actor: BattleActor = party_actors[cid] as BattleActor
	if actor == null or not is_instance_valid(actor) or not actor.alive:
		return
	var u: Dictionary = unit_states[cid] as Dictionary
	var sheet: Dictionary = u.get("sheet", {}) as Dictionary
	var sdef: Dictionary = DataDB.get_skill(skill_id)
	if sdef.is_empty():
		return
	var aoe_r: float = float(sdef.get("aoe_radius_px", 0.0))
	var has_party_heal: bool = float(sdef.get("party_heal_coeff", 0.0)) > 0.0
	var main_ea: BattleActor = _find_enemy_actor(str(entry.get("target_id", "")))
	var main_alive: bool = (main_ea != null and is_instance_valid(main_ea) and main_ea.alive)
	if not main_alive and aoe_r <= 0.0 and not has_party_heal:
		return
	var target_pos: Vector2 = main_ea.position if main_alive else (entry.get("fallback_pos", actor.position + actor.facing_dir * 120.0) as Vector2)
	var elem: String = str(sdef.get("element", "none"))
	var pre_dash_pos: Vector2 = entry.get("pre_dash_pos", actor.position) as Vector2
	var sfx_tier: int = int(entry.get("sfx_tier", AudioDirector.TIER_B))
	var dmg_split: float = clampf(float(entry.get("damage_split", 1.0)), 0.05, 1.0)
	var is_final_hit: bool = bool(entry.get("is_final_hit", true))
	var hit_idx: int = int(entry.get("hit_index", 0))
	var hit_cnt: int = int(entry.get("hit_count", 1))
	var skip_launch_vfx: bool = bool(entry.get("skip_launch_vfx", false))
	var eff_elem_vfx: String = elem if (elem != "" and elem != "none") else "metal"

	if not skip_launch_vfx:
		if ground_vfx != null and hit_idx == 0:
			ground_vfx.spawn_cast_seal(actor.position, eff_elem_vfx, 84.0, 0.58)
		if not bool(sdef.get("is_bond_ultimate", false)) and audio_director != null:
			if hit_cnt <= 1 or hit_idx == 0 or is_final_hit:
				audio_director.play_element_sfx(elem, sfx_tier)
			if is_final_hit and (float(sdef.get("power_coeff", 1.0)) >= 1.55 or aoe_r >= 130.0):
				audio_director.play_sfx("sfx_skill_heavy_impact", AudioDirector.TIER_B)
		_spawn_party_skill_vfx(cid, actor, skill_id, sdef, main_ea if main_alive else null, target_pos, pre_dash_pos, hit_idx, hit_cnt)
	else:
		# 远程弹道/多段剑阵抵达瞬间：逐段爆裂、火星粒子与实打实命中音效！
		if stage_3d != null:
			var imp_sc: float = 1.12 if is_final_hit else 0.78
			stage_3d.spawn_element_spell_3d("ink_burst", actor.position, target_pos, eff_elem_vfx, imp_sc, 0.28 if is_final_hit else 0.22)
			if is_final_hit and aoe_r > 0.0:
				stage_3d.spawn_element_spell_3d("shockwave", target_pos, target_pos, eff_elem_vfx, clampf(aoe_r / 84.0, 1.15, 2.35), 0.48)
		if audio_director != null:
			if is_final_hit:
				audio_director.play_sfx("sfx_skill_heavy_impact", AudioDirector.TIER_B, false, 1.0, -1.5)
			elif hit_idx % 2 == 0:
				audio_director.play_sfx("sfx_auto_slash", AudioDirector.TIER_C, false, 1.12 + float(hit_idx) * 0.05, -4.5)

	var dummy_only_sk: bool = bool(entry.get("dummy_only_hint", false))
	var main_pad: float = 0.0
	if main_alive:
		var main_eu: Dictionary = unit_states.get(main_ea.actor_id, {}) as Dictionary
		dummy_only_sk = (not in_combat) and _is_training_dummy_unit(main_eu)
		main_pad = _get_actor_body_pad(main_ea)
	var hit_enemies: Array[BattleActor] = []
	if main_alive:
		hit_enemies.append(main_ea)
	if aoe_r > 0.0:
		for other_e: BattleActor in enemy_actors:
			if other_e != main_ea and other_e.alive and GroundMetric.ground_dist_px(target_pos, other_e.position) <= aoe_r + main_pad + _get_actor_body_pad(other_e):
				var other_eu: Dictionary = unit_states.get(other_e.actor_id, {}) as Dictionary
				if dummy_only_sk and not _is_training_dummy_unit(other_eu):
					continue
				if in_combat and _is_training_dummy_unit(other_eu):
					continue
				hit_enemies.append(other_e)

	var base_pwr: float = maxf(float(sheet.get("phys_power", 18.0)), float(sheet.get("spell_power", 18.0)))
	var ward_mult_total: float = float(sheet.get("ward_break_mult", 1.0)) * (1.20 if float(u.get("ward_buff_timer", 0.0)) > 0.0 else 1.0)
	var eff_coeff: float = float(sdef.get("power_coeff", 1.2)) * dmg_split
	var eff_ward: float = float(sdef.get("ward_damage", 24.0)) * dmg_split
	var eff_seal: bool = is_final_hit and bool(sdef.get("applies_mother_seal", false))
	var eff_sdef: Dictionary = sdef if is_final_hit else {}
	var kb_dir: Vector2 = (target_pos - actor.position).normalized() if target_pos.distance_squared_to(actor.position) > 4.0 else actor.facing_dir
	var p_coeff_full: float = float(sdef.get("power_coeff", 1.2))
	var kb_px: float = 0.0
	if is_final_hit:
		if bool(sdef.get("is_bond_ultimate", false)) or skill_id == "sk_gu_sword_box_burst" or skill_id == "sk_pei_starfall_sword":
			kb_px = 46.0
		elif p_coeff_full >= 1.75 or bool(sdef.get("is_blue_stunt", false)):
			kb_px = 36.0
		elif p_coeff_full >= 1.38 or aoe_r > 0.0:
			kb_px = 26.0
		else:
			kb_px = 16.0

	for hit_e: BattleActor in hit_enemies:
		# 逐目标独立跳字（merge_tag = ""），绝不把两个怪的伤害合并飘在中间空气里！
		_deal_damage_to_enemy(
			cid, actor.position, hit_e, base_pwr, eff_coeff,
			elem, eff_ward,
			float(sheet.get("crit_pct", 0.05)), float(sheet.get("crit_mult", 1.6)),
			false, 0.0, ward_mult_total, float(sheet.get("synergy_dmg_mult", 1.0)),
			eff_seal,
			float(sheet.get("threat_mult", 1.0)), float(sdef.get("flat_threat", 0.0)) * dmg_split,
			"", eff_sdef, is_final_hit
		)
		if kb_px > 1.0 and hit_e.alive and not hit_e.is_boss:
			var h_eu: Dictionary = unit_states.get(hit_e.actor_id, {}) as Dictionary
			if not _is_training_dummy_unit(h_eu):
				var push_d: Vector2 = (hit_e.position - actor.position).normalized() if hit_e.position.distance_squared_to(actor.position) > 4.0 else kb_dir
				_start_actor_slide(hit_e, push_d * kb_px, 0.14 if kb_px < 30.0 else 0.17, _last_zone_bounds)

	# CB-15: 全员 1~4 主动技与绝学在终段接触帧均具备专属顿帧与清晰震屏（手感到位，不拖慢前段多段同步！）
	if is_final_hit and not hit_enemies.is_empty():
		var is_ctrl_sk: bool = (cid == get_controlled_char_id())
		if bool(sdef.get("is_bond_ultimate", false)):
			trigger_hitstop(0.085, true)
			trigger_camera_shake(9.5, 0.28, Vector2.ZERO)
		elif skill_id == "sk_gu_sword_box_burst" or skill_id == "sk_pei_starfall_sword":
			trigger_hitstop(0.072, true)
			trigger_camera_shake(8.2, 0.24, kb_dir)
		elif is_ctrl_sk:
			if p_coeff_full >= 1.75 or bool(sdef.get("is_blue_stunt", false)):
				trigger_hitstop(0.055, true)
				trigger_camera_shake(6.2, 0.17, kb_dir)
			elif p_coeff_full >= 1.38 or aoe_r > 0.0:
				trigger_hitstop(0.044, false)
				trigger_camera_shake(4.8, 0.15, kb_dir)
			else:
				trigger_hitstop(0.032, false)
				trigger_camera_shake(3.6, 0.12, kb_dir)

	# 4. 本命古宝【断玉剑匣 · 吞铁分光】觉醒质变（仅在终段结算一次）
	if is_final_hit and cid == "gu_changqing" and bool(CampaignState.world_flags.get("peddler_gem_bought", false)):
		var echo_targets: Array[BattleActor] = []
		if main_alive and main_ea.alive:
			echo_targets.append(main_ea)
		for extra_e: BattleActor in enemy_actors:
			if extra_e != main_ea and extra_e.alive and extra_e.position.distance_to(target_pos) <= 225.0:
				var extra_eu: Dictionary = unit_states.get(extra_e.actor_id, {}) as Dictionary
				if dummy_only_sk and not _is_training_dummy_unit(extra_eu):
					continue
				if in_combat and _is_training_dummy_unit(extra_eu):
					continue
				echo_targets.append(extra_e)
				if echo_targets.size() >= 2:
					break
		if echo_targets.size() == 1:
			echo_targets.append(echo_targets[0])
		if sky_vfx != null and skill_id != "sk_gu_sword_box_burst":
			sky_vfx.spawn_sword_box_phantom_seal(actor.position + Vector2(0.0, -52.0), 0.56, 0.46)
		var echo_dmg: int = maxi(4, int(round(base_pwr * 0.28)))
		for e_idx: int in range(echo_targets.size()):
			var e_tgt: BattleActor = echo_targets[e_idx]
			if not e_tgt.alive or not unit_states.has(e_tgt.actor_id):
				continue
			if sky_vfx != null:
				var arc_h: float = 30.0 if e_idx == 0 else -26.0
				sky_vfx.spawn_ancient_echo_sword(actor.position + Vector2(0.0, -58.0), e_tgt.get_vfx_origin_world("chest"), arc_h, 0.04 + float(e_idx) * 0.05)
			var eu_ec: Dictionary = unit_states[e_tgt.actor_id] as Dictionary
			_apply_ward_damage_only(eu_ec, e_tgt, 8.0 * ward_mult_total)
			_apply_direct_enemy_hp_loss(eu_ec, e_tgt, echo_dmg, "metal", false, "echo_%d_%d" % [e_idx, int(combat_clock_sec * 10.0)], false, actor.position, false)

	# 合击附带全队回血护盾与净化（含待命协战同伴，仅终段结算一次）
	if is_final_hit and has_party_heal:
		var p_heal: int = int(round(base_pwr * float(sdef.get("party_heal_coeff", 1.5))))
		var p_sh: float = base_pwr * float(sdef.get("party_shield_coeff", 1.0))
		var full_roster: Array[BattleActor] = []
		for pa_all_v: Variant in party_actors.values():
			var pa_all: BattleActor = pa_all_v as BattleActor
			if pa_all != null and pa_all.alive:
				full_roster.append(pa_all)
		if pet_actor != null and pet_actor.alive:
			full_roster.append(pet_actor)
		for ally_u: BattleActor in full_roster:
			_apply_ally_heal(ally_u.actor_id, ally_u, p_heal, true, cid)
			if sky_vfx != null and not ally_u.is_assist_standby:
				sky_vfx.spawn_heal_ribbons(ally_u, "wood", 1.15)
			if p_sh > 0.0 and unit_states.has(ally_u.actor_id):
				var au2: Dictionary = unit_states[ally_u.actor_id] as Dictionary
				au2["shield"] = float(au2.get("shield", 0.0)) + p_sh
				ally_u.shield = float(au2["shield"])
				ally_u.shield_element = "wood"
				if stage_3d != null and not ally_u.is_assist_standby:
					stage_3d.spawn_shield_dome_3d(ally_u.position, "wood", 1.24, 0.56)


func _spawn_party_skill_vfx(
	cid: String,
	actor: BattleActor,
	skill_id: String,
	sdef: Dictionary,
	main_ea: BattleActor,
	target_pos: Vector2,
	pre_dash_pos: Vector2,
	hit_idx: int = 0,
	hit_cnt: int = 1
) -> void:
	var elem: String = str(sdef.get("element", "metal"))
	var vfx_style: String = str(sdef.get("vfx_style", ""))
	var dir: Vector2 = target_pos - actor.position
	var dir_n: Vector2 = dir.normalized() if dir.length_squared() > 0.01 else Vector2.RIGHT
	var aoe_r: float = float(sdef.get("aoe_radius_px", 0.0))

	if stage_3d != null:
		match skill_id:
			"ult_qinglian_sword":
				stage_3d.spawn_painted_card_3d("vfx_sword_box_phantom.png", actor.position, actor.position, "wood", Vector2(3.1, 2.9), 0.72, false, 1.62, 0.36, 0.62, 1.14, 0.0)
				stage_3d.spawn_element_spell_3d("wood_lotus", target_pos, target_pos, "wood", 1.55, 0.78)
				stage_3d.spawn_element_spell_3d("metal_sword_fan", actor.position, target_pos, "wood", 1.32, 0.42)
				stage_3d.spawn_element_spell_3d("shockwave", target_pos, target_pos, "wood", 2.35, 0.68)
				for i_u: int in range(7):
					var ang_u: float = -PI * 0.66 + float(i_u) * (PI * 0.22)
					var sp_u: Vector2 = target_pos + Vector2(cos(ang_u) * 210.0, sin(ang_u) * 120.0 - 40.0)
					stage_3d.spawn_flying_sword_3d(sp_u, target_pos, "wood" if i_u % 2 == 0 else "metal", 0.20, float(i_u) * 0.032, 0.48, "sword")
				stage_3d.spawn_slash_arc_3d(target_pos, dir_n, 3, "wood", actor)
				stage_3d.spawn_element_spell_3d("ink_burst", actor.position, target_pos, "wood", 1.35, 0.38)
			"sk_gu_sword_box_burst":
				stage_3d.spawn_painted_card_3d("vfx_sword_box_phantom.png", actor.position, actor.position, "gold_assist", Vector2(3.2, 3.0), 0.74, false, 1.66, 0.36, 0.60, 1.16, 0.0)
				stage_3d.spawn_element_spell_3d("metal_sword_fan", actor.position, target_pos, "gold_assist", 1.30, 0.38)
				var e5_3d: Array[String] = ["metal", "fire", "water", "wood", "earth"]
				for i2_3: int in range(6):
					var off3: Vector2 = Vector2(-46.0 + float(i2_3) * 18.0, -40.0 - float(i2_3 % 3) * 18.0)
					stage_3d.spawn_flying_sword_3d(actor.position + off3, target_pos, e5_3d[i2_3 % 5], 0.19, float(i2_3) * 0.028, 0.52, "sword")
				stage_3d.spawn_element_spell_3d("shockwave", target_pos, target_pos, "gold_assist", 1.92, 0.52)
				stage_3d.spawn_slash_arc_3d(target_pos, dir_n, 2, "metal", actor)
				stage_3d.spawn_element_spell_3d("ink_burst", actor.position, target_pos, "gold_assist", 1.25, 0.34)
			"sk_pei_starfall_sword":
				stage_3d.spawn_element_spell_3d("metal_sword_fan", target_pos + Vector2(-70.0, -90.0), target_pos, "gold_assist", 1.24, 0.36)
				for i3_3: int in range(6):
					var sx3: float = -76.0 + float(i3_3) * 30.0
					stage_3d.spawn_flying_sword_3d(target_pos + Vector2(sx3, -120.0), target_pos, "gold_assist", 0.18, float(i3_3) * 0.026, 0.85, "sword")
				stage_3d.spawn_element_spell_3d("shockwave", target_pos, target_pos, "gold_assist", 1.85, 0.50)
				stage_3d.spawn_element_spell_3d("ink_burst", actor.position, target_pos, "gold_assist", 1.20, 0.34)
			"sk_pei_prairie_array":
				stage_3d.spawn_element_spell_3d("fire_lotus", actor.position, target_pos, "fire", 1.28, 0.48)
				for i4_3: int in range(4):
					var fx3: float = -54.0 + float(i4_3) * 36.0
					stage_3d.spawn_flying_sword_3d(target_pos + Vector2(fx3, -95.0), target_pos, "fire", 0.18, float(i4_3) * 0.032, 0.65, "sword")
				stage_3d.spawn_element_spell_3d("shockwave", target_pos, target_pos, "fire", 1.88, 0.50)
				stage_3d.spawn_element_spell_3d("ink_burst", actor.position, target_pos, "fire", 1.18, 0.34)
			"sk_gu_qingming_qi":
				stage_3d.spawn_element_spell_3d("metal_sword_fan", actor.position, target_pos, "metal", 1.08, 0.32)
				stage_3d.spawn_flying_sword_3d(actor.position, target_pos, "metal", 0.17, 0.0, 0.28, "sword")
				stage_3d.spawn_flying_sword_3d(actor.position + Vector2(-12.0, -14.0), target_pos, "water", 0.18, 0.035, 0.42, "sword")
				stage_3d.spawn_flying_sword_3d(actor.position + Vector2(12.0, -20.0), target_pos, "metal", 0.19, 0.070, 0.50, "sword")
				stage_3d.spawn_element_spell_3d("ink_burst", actor.position, target_pos, "metal", 0.96, 0.28)
			"sk_gu_flame_sword":
				stage_3d.spawn_element_spell_3d("fire_lotus", actor.position, target_pos, "fire", 1.18, 0.44)
				stage_3d.spawn_slash_arc_3d(actor.position + dir_n * 24.0, dir_n, 2, "fire", actor)
				stage_3d.spawn_element_spell_3d("shockwave", target_pos, target_pos, "fire", 1.48, 0.46)
				stage_3d.spawn_element_spell_3d("ink_burst", actor.position, target_pos, "fire", 1.04, 0.30)
			"sk_gu_frost_stream", "sk_shen_frost_dew":
				stage_3d.spawn_element_spell_3d("water_dragon", actor.position, target_pos, "water", 1.16 if cid == "gu_changqing" else 0.98, 0.46)
				stage_3d.spawn_element_spell_3d("shockwave", target_pos, target_pos, "water", 1.32, 0.46)
				stage_3d.spawn_element_spell_3d("ink_burst", actor.position, target_pos, "water", 0.96, 0.28)
			"sk_gu_gale_blades":
				stage_3d.spawn_element_spell_3d("wood_lotus", target_pos, target_pos, "wood", 1.18, 0.48)
				for i5_3: int in range(3):
					stage_3d.spawn_flying_sword_3d(actor.position, target_pos, "wood", 0.18, float(i5_3) * 0.036, 0.34 + float(i5_3) * 0.10, "sword")
				stage_3d.spawn_slash_arc_3d(target_pos, dir_n, 2, "wood", actor)
				stage_3d.spawn_element_spell_3d("shockwave", target_pos, target_pos, "wood", 1.62, 0.48)
			"sk_pei_jinghong_thrust", "sk_pei_sky_pierce":
				stage_3d.spawn_element_spell_3d("metal_sword_fan", actor.position, target_pos, "gold_assist", 1.14 if skill_id == "sk_pei_sky_pierce" else 0.96, 0.32)
				stage_3d.spawn_slash_arc_3d(actor.position + dir_n * 24.0, dir_n, 3 if skill_id == "sk_pei_sky_pierce" else 2, "gold_assist", actor)
				stage_3d.spawn_element_spell_3d("ink_burst", actor.position, target_pos, "gold_assist", 1.06, 0.28)
			"sk_pei_flash_flurry":
				# 多段连刺每段仅生成 1 道错角剑弧，终段叠加墨爆（根治 3×2=6 重叠刀光）
				var flurry_rot: float = -0.18 if hit_idx == 0 else (0.22 if hit_idx == 1 else 0.0)
				stage_3d.spawn_slash_arc_3d(actor.position + dir_n * 22.0, dir_n.rotated(flurry_rot), 1 + (hit_idx % 3), "metal" if hit_idx == 1 else "gold_assist", actor)
				if hit_idx >= hit_cnt - 1:
					stage_3d.spawn_element_spell_3d("ink_burst", actor.position, target_pos, "gold_assist", 1.02, 0.28)
			"sk_gu_metal_rend":
				stage_3d.spawn_slash_arc_3d(actor.position + dir_n * 24.0, dir_n, 2, "gold_assist", actor)
				stage_3d.spawn_slash_arc_3d(actor.position + dir_n * 24.0, dir_n, 1, "metal", actor)
				stage_3d.spawn_element_spell_3d("ink_burst", actor.position, target_pos, "metal", 1.0, 0.28)
			"sk_gu_earth_cleave":
				stage_3d.spawn_element_spell_3d("earth_crag", target_pos, target_pos, "earth", 1.06, 0.56)
				stage_3d.spawn_slash_arc_3d(actor.position + dir_n * 24.0, dir_n, 2, "earth", actor)
				stage_3d.spawn_element_spell_3d("shockwave", target_pos, target_pos, "earth", 1.40, 0.44)
			"sk_gu_searing_sweep", "sk_pei_sun_flare", "sk_pei_blaze_slash", "sk_pei_crimson_whirl":
				stage_3d.spawn_element_spell_3d("fire_lotus", actor.position, target_pos, "fire", 1.04, 0.40)
				stage_3d.spawn_slash_arc_3d(actor.position + dir_n * 24.0, dir_n, 2, "fire", actor)
				if aoe_r > 0.0:
					stage_3d.spawn_element_spell_3d("shockwave", target_pos, target_pos, "fire", clampf(aoe_r / 88.0, 1.0, 2.2), 0.46)
			"stunt_poxue_assault":
				stage_3d.spawn_element_spell_3d("metal_sword_fan", actor.position, target_pos, "gold_assist", 1.12, 0.32)
				stage_3d.spawn_slash_arc_3d(actor.position + dir_n * 24.0, dir_n, 2, "fire", actor)
				stage_3d.spawn_element_spell_3d("ink_burst", actor.position, target_pos, "gold_assist", 1.15, 0.30)
			"sk_gu_throat_seal", "sk_pei_sword_interrupt":
				stage_3d.spawn_flying_sword_3d(pre_dash_pos, target_pos, "metal", 0.14, 0.0, 0.18, "sword")
				stage_3d.spawn_slash_arc_3d(actor.position + dir_n * 20.0, dir_n, 3, "metal", actor)
				stage_3d.spawn_element_spell_3d("ink_burst", pre_dash_pos, target_pos, "gold_assist", 1.02, 0.26)
			"sk_shen_needle_seal":
				stage_3d.spawn_flying_sword_3d(actor.position, target_pos, "metal", 0.14, 0.0, 0.16, "needle")
				stage_3d.spawn_flying_sword_3d(actor.position + Vector2(0.0, -12.0), target_pos, "water", 0.15, 0.025, 0.24, "needle")
				stage_3d.spawn_element_spell_3d("ink_burst", actor.position, target_pos, "metal", 0.88, 0.24)
			"sk_shen_vine_bind", "sk_shen_leech_briar", "sk_shen_wither_thorn":
				stage_3d.spawn_flying_sword_3d(actor.position, target_pos, "wood", 0.17, 0.0, 0.22, "needle")
				stage_3d.spawn_flying_sword_3d(actor.position + Vector2(0.0, -14.0), target_pos, "wood", 0.18, 0.04, 0.30, "needle")
				stage_3d.spawn_element_spell_3d("wood_lotus", target_pos, target_pos, "wood", 1.05, 0.56)
				if aoe_r > 0.0:
					stage_3d.spawn_element_spell_3d("shockwave", target_pos, target_pos, "wood", clampf(aoe_r / 88.0, 1.0, 2.0), 0.46)
			_:
				if vfx_style.begins_with("fire_"):
					stage_3d.spawn_element_spell_3d("fire_lotus", actor.position, target_pos, "fire", 1.02, 0.40)
				elif vfx_style.begins_with("water_"):
					stage_3d.spawn_element_spell_3d("water_dragon", actor.position, target_pos, "water", 1.00, 0.44)
				elif vfx_style.begins_with("earth_"):
					stage_3d.spawn_element_spell_3d("earth_crag", target_pos, target_pos, "earth", 1.00, 0.48)
				elif vfx_style.begins_with("wood_"):
					stage_3d.spawn_element_spell_3d("wood_lotus", target_pos, target_pos, "wood", 1.00, 0.46)
				elif cid == "shen_qinghe":
					stage_3d.spawn_flying_sword_3d(actor.position, target_pos, elem, 0.18, 0.0, 0.22, "needle")
				elif float(sdef.get("range_px", 165.0)) >= 210.0:
					stage_3d.spawn_flying_sword_3d(actor.position, target_pos, elem, 0.19, 0.0, 0.28, "sword")
				else:
					stage_3d.spawn_slash_arc_3d(actor.position + dir_n * 24.0, dir_n, 2 if aoe_r > 0.0 else 1, elem, actor)
				if aoe_r > 0.0:
					stage_3d.spawn_element_spell_3d("shockwave", target_pos, target_pos, elem, clampf(aoe_r / 88.0, 1.0, 2.0), 0.44)

	if sky_vfx == null:
		return
	var wpn: Vector2 = actor.get_vfx_origin_world("weapon")
	var cast_p: Vector2 = actor.get_vfx_origin_world("cast")
	var tgt_chest: Vector2 = main_ea.get_vfx_origin_world("chest") if (main_ea != null and is_instance_valid(main_ea)) else (target_pos + Vector2(0.0, -48.0))

	match skill_id:
		"ult_qinglian_sword":
			if ground_vfx != null:
				ground_vfx.spawn_ground_healing_lotus(target_pos, 240.0, 2.50)
			sky_vfx.spawn_sword_box_phantom_seal(actor.position + Vector2(0.0, -58.0), 0.76, 0.62)
			sky_vfx.spawn_shockwave_ring(target_pos, 250.0, UIThemeBuilder.COL_JADE_GREEN, 0.72)
			sky_vfx.spawn_metal_sword_fan(cast_p, tgt_chest, 1.25, 0.34)
			for i: int in range(9):
				var ang: float = -PI * 0.72 + float(i) * (PI * 0.18)
				var start_p: Vector2 = tgt_chest + Vector2(cos(ang) * 235.0, sin(ang) * 145.0 - 125.0)
				sky_vfx.spawn_sword_projectile(start_p, tgt_chest + Vector2(cos(ang) * 22.0, sin(ang) * 10.0), "wood" if i % 2 == 0 else "metal", 0.18, 10.0, 1.18, float(i) * 0.03, i % 3 == 2)
			sky_vfx.spawn_ink_impact_burst(tgt_chest, "wood", 1.32, 0.36, 0.14)
			sky_vfx.spawn_particle_burst(tgt_chest, "bond_qinglian", 42)
		"sk_gu_sword_box_burst":
			if ground_vfx != null:
				ground_vfx.spawn_ground_scorch_or_frost(target_pos, "metal", 180.0, 1.65)
			sky_vfx.spawn_sword_box_phantom_seal(actor.position + Vector2(0.0, -58.0), 0.82, 0.68)
			sky_vfx.spawn_metal_sword_fan(actor.position + Vector2(0.0, -76.0), tgt_chest, 1.18, 0.32)
			var elems_5: Array[String] = ["metal", "fire", "water", "wood", "earth"]
			for i2: int in range(8):
				var off_v: Vector2 = Vector2(-56.0 + float(i2) * 16.0, -96.0 - float(i2 % 3) * 24.0)
				sky_vfx.spawn_sword_projectile(actor.position + off_v, tgt_chest + Vector2(-24.0 + float(i2 % 4) * 16.0, 0.0), elems_5[i2 % 5], 0.17, 28.0, 1.08, float(i2) * 0.028, i2 == 7)
			sky_vfx.spawn_shockwave_ring(target_pos, 185.0, UIThemeBuilder.COL_BRONZE_GOLD, 0.54)
			sky_vfx.spawn_ink_impact_burst(tgt_chest, "metal", 1.24, 0.34, 0.16)
			sky_vfx.spawn_particle_burst(tgt_chest, "syn_earth_metal", 34)
		"sk_pei_starfall_sword":
			if ground_vfx != null:
				ground_vfx.spawn_ground_scorch_or_frost(target_pos, "metal", 165.0, 1.55)
			sky_vfx.spawn_metal_sword_fan(target_pos + Vector2(-90.0, -240.0), tgt_chest, 1.16, 0.30)
			for i3: int in range(8):
				var sx: float = -98.0 + float(i3) * 28.0
				sky_vfx.spawn_sword_projectile(target_pos + Vector2(sx, -320.0), tgt_chest + Vector2(sx * 0.28, 0.0), "metal", 0.16, 4.0, 1.12, float(i3) * 0.026, i3 == 7)
			sky_vfx.spawn_shockwave_ring(target_pos, 168.0, UIThemeBuilder.COL_BRONZE_GOLD, 0.52)
			sky_vfx.spawn_ink_impact_burst(tgt_chest, "metal", 1.22, 0.32, 0.15)
			sky_vfx.spawn_particle_burst(tgt_chest, "syn_earth_metal", 32)
		"sk_pei_prairie_array":
			if ground_vfx != null:
				ground_vfx.spawn_ground_fire_lotus_crater(target_pos, 176.0, 1.65)
			sky_vfx.spawn_fire_lotus_surge(wpn, tgt_chest, 1.16, 0.42)
			for i4: int in range(5):
				var fx_x: float = -72.0 + float(i4) * 36.0
				sky_vfx.spawn_sword_projectile(target_pos + Vector2(fx_x, -260.0), tgt_chest, "fire", 0.16, 4.0, 1.05, float(i4) * 0.03, i4 == 4)
			sky_vfx.spawn_shockwave_ring(target_pos, 172.0, UIThemeBuilder.COL_CINNABAR_RED, 0.52)
			sky_vfx.spawn_ink_impact_burst(tgt_chest, "fire", 1.16, 0.32, 0.14)
			sky_vfx.spawn_particle_burst(tgt_chest, "syn_wood_fire", 32)
		"sk_gu_qingming_qi":
			sky_vfx.spawn_metal_sword_fan(cast_p, tgt_chest, 0.98, 0.28)
			sky_vfx.spawn_sword_projectile(wpn, tgt_chest, "metal", 0.14, 18.0, 1.08, 0.0, true)
			sky_vfx.spawn_sword_projectile(cast_p + Vector2(-12.0, -16.0), tgt_chest + Vector2(0.0, -8.0), "water", 0.15, -15.0, 0.94, 0.035, false)
			sky_vfx.spawn_sword_projectile(cast_p + Vector2(12.0, -24.0), tgt_chest + Vector2(0.0, 6.0), "metal", 0.16, 26.0, 0.92, 0.070, false)
			sky_vfx.spawn_ink_impact_burst(tgt_chest, "metal", 0.94, 0.28, 0.13)
			sky_vfx.spawn_particle_burst(tgt_chest, "hit_metal", 22)
		"sk_gu_flame_sword":
			if ground_vfx != null:
				ground_vfx.spawn_ground_fire_lotus_crater(target_pos, 144.0, 1.50)
			sky_vfx.spawn_fire_lotus_surge(cast_p, tgt_chest, 1.08, 0.40)
			sky_vfx.spawn_slash_arc(tgt_chest, dir, "fire_blade", 138.0, 0.28, false, 0.06)
			sky_vfx.spawn_shockwave_ring(target_pos, 126.0, UIThemeBuilder.COL_CINNABAR_RED, 0.46)
			sky_vfx.spawn_ink_impact_burst(tgt_chest, "fire", 0.98, 0.28, 0.15)
			sky_vfx.spawn_particle_burst(tgt_chest, "hit_fire", 26)
		"sk_gu_frost_stream", "sk_shen_frost_dew":
			if ground_vfx != null:
				ground_vfx.spawn_ground_scorch_or_frost(target_pos, "water", 108.0, 1.40)
			sky_vfx.spawn_water_dragon_wave(cast_p, tgt_chest, 1.06 if cid == "gu_changqing" else 0.92, 0.42)
			sky_vfx.spawn_shockwave_ring(target_pos, 108.0, UIThemeBuilder.COL_WATER_BLUE, 0.46)
			sky_vfx.spawn_ink_impact_burst(tgt_chest, "water", 0.90, 0.28, 0.16)
			sky_vfx.spawn_particle_burst(tgt_chest, "hit_water", 24)
		"sk_gu_gale_blades":
			if ground_vfx != null:
				ground_vfx.spawn_ground_scorch_or_frost(target_pos, "wood", 152.0, 1.35)
			sky_vfx.spawn_metal_sword_fan(cast_p, tgt_chest, 1.02, 0.30)
			for i5: int in range(4):
				sky_vfx.spawn_sword_projectile(cast_p, tgt_chest, "wood", 0.16, 22.0 - float(i5) * 8.0, 0.96, float(i5) * 0.035, false)
			sky_vfx.spawn_slash_arc(tgt_chest, dir, "wood_gale", 142.0, 0.28, false)
			sky_vfx.spawn_slash_arc(tgt_chest, -dir, "wood_gale", 134.0, 0.28, true, 0.05)
			sky_vfx.spawn_shockwave_ring(target_pos, 154.0, UIThemeBuilder.COL_JADE_GREEN, 0.48)
			sky_vfx.spawn_ink_impact_burst(tgt_chest, "wood", 0.98, 0.28, 0.10)
			sky_vfx.spawn_particle_burst(tgt_chest, "hit_wood", 28)
		"sk_pei_jinghong_thrust", "sk_pei_sky_pierce":
			sky_vfx.spawn_metal_sword_fan(wpn, tgt_chest, 1.12 if skill_id == "sk_pei_sky_pierce" else 0.94, 0.28)
			sky_vfx.spawn_slash_arc(wpn, dir, "metal_gold", 136.0, 0.26, false)
			sky_vfx.spawn_ink_impact_burst(tgt_chest, "metal", 1.08 if skill_id == "sk_pei_sky_pierce" else 0.88, 0.28, 0.08)
			sky_vfx.spawn_particle_burst(tgt_chest, "syn_earth_metal", 24)
		"sk_pei_flash_flurry":
			if hit_idx == 0:
				sky_vfx.spawn_metal_sword_fan(wpn, tgt_chest, 0.96, 0.28)
			sky_vfx.spawn_slash_arc(wpn, dir.rotated(-0.18 + float(hit_idx) * 0.20), "ink_cyan" if hit_idx == 1 else "metal_gold", 122.0, 0.22, hit_idx == 1, 0.0)
			if hit_idx >= hit_cnt - 1:
				sky_vfx.spawn_ink_impact_burst(tgt_chest, "metal", 0.96, 0.28, 0.08)
				sky_vfx.spawn_particle_burst(tgt_chest, "hit_metal", 22)
		"sk_gu_metal_rend":
			sky_vfx.spawn_slash_arc(wpn, dir, "metal_gold", 126.0, 0.24, false, 0.0)
			sky_vfx.spawn_slash_arc(wpn, dir, "ink_cyan", 126.0, 0.24, true, 0.05)
			sky_vfx.spawn_ink_impact_burst(tgt_chest, "metal", 0.98, 0.28, 0.06)
			sky_vfx.spawn_particle_burst(tgt_chest, "hit_metal", 22)
		"sk_gu_earth_cleave":
			if ground_vfx != null:
				ground_vfx.spawn_ground_scorch_or_frost(target_pos, "earth", 116.0, 1.35)
			sky_vfx.spawn_earth_crag_eruption(target_pos, 0.96, 0.54)
			sky_vfx.spawn_slash_arc(wpn, dir, "earth_heavy", 134.0, 0.28, false)
			sky_vfx.spawn_shockwave_ring(target_pos, 118.0, UIThemeBuilder.COL_EARTH_AMBER, 0.44)
			sky_vfx.spawn_ink_impact_burst(tgt_chest, "earth", 0.92, 0.26, 0.06)
			sky_vfx.spawn_particle_burst(tgt_chest, "hit_earth", 22)
		"sk_gu_searing_sweep", "sk_pei_sun_flare", "sk_pei_blaze_slash", "sk_pei_crimson_whirl":
			if ground_vfx != null and aoe_r > 0.0:
				ground_vfx.spawn_ground_scorch_or_frost(target_pos, "fire", aoe_r, 1.35)
			sky_vfx.spawn_fire_lotus_surge(wpn, tgt_chest, 0.96, 0.36)
			sky_vfx.spawn_slash_arc(wpn, dir, "fire_blade", 142.0 if aoe_r > 0.0 else 124.0, 0.28, false)
			if skill_id == "sk_pei_crimson_whirl":
				sky_vfx.spawn_slash_arc(wpn, -dir, "fire_blade", 136.0, 0.28, true, 0.04)
			if aoe_r > 0.0:
				sky_vfx.spawn_shockwave_ring(target_pos, aoe_r, UIThemeBuilder.COL_CINNABAR_RED, 0.46)
			sky_vfx.spawn_ink_impact_burst(tgt_chest, "fire", 0.94, 0.28, 0.08)
			sky_vfx.spawn_particle_burst(tgt_chest, "hit_fire", 24)
		"stunt_poxue_assault":
			sky_vfx.spawn_metal_sword_fan(wpn, tgt_chest, 1.06, 0.28)
			sky_vfx.spawn_slash_arc(wpn, dir, "fire_blade", 132.0, 0.25, false, 0.0)
			sky_vfx.spawn_slash_arc(wpn, dir, "metal_gold", 132.0, 0.25, true, 0.06)
			sky_vfx.spawn_ink_impact_burst(tgt_chest, "metal", 1.12, 0.30, 0.06)
			sky_vfx.spawn_particle_burst(tgt_chest, "syn_earth_metal", 28)
		"sk_gu_throat_seal", "sk_pei_sword_interrupt":
			sky_vfx.spawn_sword_projectile(pre_dash_pos + Vector2(0.0, -52.0), tgt_chest, "metal", 0.11, 4.0, 1.06, 0.0, true)
			sky_vfx.spawn_ink_impact_burst(tgt_chest, "metal", 0.95, 0.26, 0.08)
		"sk_shen_needle_seal":
			sky_vfx.spawn_needle_projectile(cast_p, tgt_chest, "metal", 0.10)
			sky_vfx.spawn_needle_projectile(cast_p + Vector2(0.0, -12.0), tgt_chest, "water", 0.11, 0.02)
			sky_vfx.spawn_ink_impact_burst(tgt_chest, "metal", 0.84, 0.24, 0.10)
		"sk_shen_vine_bind", "sk_shen_leech_briar", "sk_shen_wither_thorn":
			if ground_vfx != null:
				ground_vfx.spawn_ground_healing_lotus(target_pos, maxf(96.0, aoe_r), 1.25)
			sky_vfx.spawn_needle_projectile(cast_p, tgt_chest, "wood", 0.15)
			sky_vfx.spawn_needle_projectile(cast_p + Vector2(0.0, -14.0), tgt_chest + Vector2(0.0, -10.0), "wood", 0.16, 0.04)
			if main_ea != null and is_instance_valid(main_ea) and not sky_vfx.use_3d_stage_dedup:
				sky_vfx.spawn_qi_ribbon(main_ea, tgt_chest, "wood", 1.10, 0.68)
			if aoe_r > 0.0:
				sky_vfx.spawn_shockwave_ring(target_pos, aoe_r, UIThemeBuilder.COL_JADE_GREEN, 0.46)
			sky_vfx.spawn_ink_impact_burst(tgt_chest, "wood", 0.82, 0.25, 0.14)
			sky_vfx.spawn_particle_burst(tgt_chest, "hit_wood", 20)
		_:
			if cid == "shen_qinghe":
				sky_vfx.spawn_needle_projectile(cast_p, tgt_chest, elem, 0.16)
				sky_vfx.spawn_ink_impact_burst(tgt_chest, elem, 0.76, 0.24, 0.15)
			elif float(sdef.get("range_px", 165.0)) >= 220.0:
				sky_vfx.spawn_sword_projectile(cast_p, tgt_chest, elem, 0.17, 16.0, 1.05, 0.0, true)
				sky_vfx.spawn_ink_impact_burst(tgt_chest, elem, 0.82, 0.26, 0.16)
			else:
				var st_fb: String = "fire_blade" if elem == "fire" else ("metal_gold" if cid == "pei_zhao" else "ink_cyan")
				sky_vfx.spawn_slash_arc(wpn, dir, st_fb, 122.0, 0.26, false)
				sky_vfx.spawn_ink_impact_burst(tgt_chest, elem, 0.80, 0.24, 0.05)
			if aoe_r > 0.0:
				sky_vfx.spawn_shockwave_ring(target_pos, aoe_r, UIThemeBuilder.get_element_color(elem), 0.44)


func _execute_pet_skill(pu: Dictionary, sdef: Dictionary) -> void:
	if sdef.is_empty() or pet_actor == null:
		return
	var sk_id: String = str(sdef.get("id", ""))
	var cds: Dictionary = pu.get("cooldowns", {}) as Dictionary
	var cd_tots: Dictionary = pu.get("cooldown_totals", {}) as Dictionary
	if cds.has(sk_id):
		return
	var p_cd: float = float(sdef.get("cooldown_sec", 10.0))
	var elem: String = str(sdef.get("element", "fire"))
	var sname: String = DataDB.loc(str(sdef.get("name_key", sk_id)))

	var p_anim_def: String = str(sdef.get("anim_state", "fox_flare"))
	if p_anim_def == "":
		p_anim_def = "attack_1"

	if float(sdef.get("party_haste_bonus", 0.0)) > 0.0:
		cds[sk_id] = p_cd
		cd_tots[sk_id] = p_cd
		if ground_vfx != null:
			ground_vfx.spawn_cast_seal(pet_actor.position, elem, 72.0, 0.65)
		_play_ssot_anim(pet_actor, p_anim_def, 1)
		party_haste_buff_val = float(sdef.get("party_haste_bonus", 0.14))
		party_haste_buff_timer = float(sdef.get("buff_duration_sec", 6.0))
		team_attunement = minf(RtwpSimStep.MAX_ATTUNEMENT, team_attunement + float(sdef.get("attunement_gain", 12.0)))
		if stage_3d != null:
			stage_3d.spawn_element_spell_3d("shockwave", pet_actor.position, pet_actor.position, "wood", 1.55, 0.48)
			stage_3d.spawn_element_spell_3d("wood_lotus", pet_actor.position, pet_actor.position, "wood", 0.92, 0.56)
			stage_3d.trigger_skill_light_pulse(pet_actor.position, "wood", 0.85, 4.4, 0.42)
		if sky_vfx != null:
			sky_vfx.spawn_shockwave_ring(pet_actor.position, 155.0, UIThemeBuilder.COL_JADE_GREEN, 0.45)
			for ally_h: BattleActor in _get_all_living_allies_and_pet():
				sky_vfx.spawn_qi_ribbon(ally_h, ally_h.get_vfx_origin_world("chest"), "wood", 0.88, 0.60)
		NotifyHub.push_combat_banner("%s【%s】全队急速 +14%%！" % [pet_actor.display_name, sname], "pet", "wood")
		if audio_director != null:
			audio_director.play_element_sfx("wood", AudioDirector.TIER_B)
		return

	if float(sdef.get("loyal_guard_share_pct", 0.0)) > 0.0:
		cds[sk_id] = p_cd
		cd_tots[sk_id] = p_cd
		if ground_vfx != null:
			ground_vfx.spawn_cast_seal(pet_actor.position, elem, 72.0, 0.65)
		_play_ssot_anim(pet_actor, p_anim_def, 1)
		loyal_guard_share = float(sdef.get("loyal_guard_share_pct", 0.50))
		loyal_guard_timer = float(sdef.get("buff_duration_sec", 8.0))
		var sh_val: float = float(pu.get("power", 16.0)) * float(sdef.get("shield_coeff", 1.8))
		for ally: BattleActor in _get_all_living_allies_and_pet():
			if unit_states.has(ally.actor_id):
				var au: Dictionary = unit_states[ally.actor_id] as Dictionary
				au["shield"] = float(au.get("shield", 0.0)) + sh_val
				ally.shield = float(au["shield"])
				ally.shield_element = "water"
			if stage_3d != null and not ally.is_assist_standby and ally != pet_actor:
				stage_3d.spawn_shield_dome_3d(ally.position, "water", 1.18, 0.56)
			if sky_vfx != null:
				sky_vfx.spawn_qi_ribbon(ally, ally.get_vfx_origin_world("chest"), "water", 0.88, 0.64)
		if stage_3d != null:
			stage_3d.spawn_shield_dome_3d(pet_actor.position, "water", 1.48, 0.72)
			stage_3d.spawn_element_spell_3d("shockwave", pet_actor.position, pet_actor.position, "water", 1.62, 0.52)
			stage_3d.trigger_skill_light_pulse(pet_actor.position, "water", 0.90, 4.6, 0.46)
		if sky_vfx != null:
			sky_vfx.spawn_shockwave_ring(pet_actor.position, 158.0, UIThemeBuilder.COL_WATER_BLUE, 0.48)
		NotifyHub.push_combat_banner("%s【%s】替队友分担五成重伤！" % [pet_actor.display_name, sname], "pet", "water")
		if audio_director != null:
			audio_director.play_element_sfx("water", AudioDirector.TIER_B)
		return

	var tgt_e: BattleActor = _pick_ai_enemy_target(pet_actor.position)
	if tgt_e == null:
		return
	cds[sk_id] = p_cd
	cd_tots[sk_id] = p_cd
	if ground_vfx != null:
		ground_vfx.spawn_cast_seal(pet_actor.position, elem, 72.0, 0.65)
	var eu0: Dictionary = unit_states.get(tgt_e.actor_id, {}) as Dictionary
	var dummy_only_aoe: bool = (not in_combat) and _is_training_dummy_unit(eu0)
	if not in_combat and not _is_training_dummy_unit(eu0):
		_engage_enemy_group(str(eu0.get("group_id", "")), get_controlled_char_id(), true)

	pet_actor.set_facing(tgt_e.position - pet_actor.position)
	_play_ssot_anim(pet_actor, p_anim_def, 2)
	if audio_director != null:
		audio_director.play_element_sfx(elem, AudioDirector.TIER_B)
	var p_delay: float = AnimClipTiming.get_hit_delay_sec(pet_actor.sprite_id, p_anim_def, 2)
	_pending_hits.append({
		"kind": "pet_skill",
		"delay": p_delay,
		"skill_id": sk_id,
		"sdef": sdef.duplicate(true),
		"target_id": tgt_e.actor_id,
		"fallback_pos": tgt_e.position,
		"dummy_only_aoe": dummy_only_aoe,
		"pet_power": float(pu.get("power", 20.0)),
		"threat_mult": float(pu.get("threat_mult", 1.0)),
	})


func _execute_pending_pet_skill_hit(entry: Dictionary) -> void:
	if pet_actor == null or not is_instance_valid(pet_actor) or not pet_actor.alive:
		return
	var sk_id: String = str(entry.get("skill_id", ""))
	var sdef: Dictionary = entry.get("sdef", {}) as Dictionary
	if sdef.is_empty():
		return
	var elem: String = str(sdef.get("element", "fire"))
	var tgt_e: BattleActor = _find_enemy_actor(str(entry.get("target_id", "")))
	var impact_pos: Vector2 = tgt_e.position if (tgt_e != null and is_instance_valid(tgt_e) and tgt_e.alive) else (entry.get("fallback_pos", pet_actor.position + pet_actor.facing_dir * 120.0) as Vector2)
	var tgt_chest: Vector2 = tgt_e.get_vfx_origin_world("chest") if (tgt_e != null and is_instance_valid(tgt_e) and tgt_e.alive) else (impact_pos + Vector2(0.0, -48.0))
	var aoe_r: float = float(sdef.get("aoe_radius_px", 125.0))
	var dummy_only_aoe: bool = bool(entry.get("dummy_only_aoe", false))
	var p_pwr: float = float(entry.get("pet_power", 20.0))
	var p_threat: float = float(entry.get("threat_mult", 1.0))

	if ground_vfx != null:
		ground_vfx.spawn_ground_scorch_or_frost(impact_pos, elem, aoe_r, 1.20)
	if stage_3d != null:
		stage_3d.spawn_element_spell_3d("fire_lotus" if elem == "fire" else "water_dragon", pet_actor.position, impact_pos, elem, 0.96, 0.42)
		stage_3d.spawn_element_spell_3d("shockwave", impact_pos, impact_pos, elem, clampf(aoe_r / 88.0, 1.0, 2.0), 0.46)
		stage_3d.spawn_element_spell_3d("ink_burst", pet_actor.position, impact_pos, elem, 0.90, 0.28)
		stage_3d.trigger_skill_light_pulse(impact_pos, elem, 0.95, 4.6, 0.40)
	if sky_vfx != null:
		if elem == "fire":
			sky_vfx.spawn_fire_lotus_surge(pet_actor.get_vfx_origin_world("mouth"), tgt_chest, 0.90, 0.38)
		else:
			sky_vfx.spawn_water_dragon_wave(pet_actor.get_vfx_origin_world("mouth"), tgt_chest, 0.90, 0.40)
		sky_vfx.spawn_shockwave_ring(impact_pos, aoe_r, UIThemeBuilder.get_element_color(elem), 0.46)
		sky_vfx.spawn_ink_impact_burst(tgt_chest, elem, 0.86, 0.28, 0.12)
		sky_vfx.spawn_particle_burst(tgt_chest, "hit_fire" if elem == "fire" else "hit_water", 22)
	for ea: BattleActor in enemy_actors:
		if ea.alive and GroundMetric.ground_dist_px(ea.position, impact_pos) <= aoe_r + _get_actor_body_pad(ea):
			var eu_p: Dictionary = unit_states.get(ea.actor_id, {}) as Dictionary
			if dummy_only_aoe and not _is_training_dummy_unit(eu_p):
				continue
			if (not dummy_only_aoe) and _is_training_dummy_unit(eu_p):
				continue
			_deal_damage_to_enemy(
				pet_actor.actor_id, pet_actor.position, ea, p_pwr,
				float(sdef.get("power_coeff", 1.4)), elem, float(sdef.get("ward_damage", 30.0)),
				0.10, 1.55, false, 0.0, 1.0, 1.0, bool(sdef.get("applies_mother_seal", true)),
				p_threat, 0.0, ""
			)
	if float(sdef.get("party_heal_coeff", 0.0)) > 0.0:
		var ph: int = int(round(p_pwr * float(sdef.get("party_heal_coeff", 0.85))))
		if stage_3d != null:
			stage_3d.spawn_element_spell_3d("wood_lotus", pet_actor.position, pet_actor.position, "water", 0.95, 0.52)
		for ally2: BattleActor in _get_all_living_allies_and_pet():
			_apply_ally_heal(ally2.actor_id, ally2, ph, false)
			if sky_vfx != null:
				sky_vfx.spawn_heal_ribbons(ally2, "water", 0.85)


func _deal_damage_to_enemy(
	attacker_id: String,
	_attacker_pos: Vector2,
	ea: BattleActor,
	raw_power: float,
	coeff: float,
	elem: String,
	ward_dmg: float,
	crit_pct: float,
	crit_mult: float,
	force_crit: bool,
	ignore_armor: float,
	mastery_ward_mult: float,
	synergy_mult: float,
	applies_seal: bool,
	threat_mult: float,
	flat_threat: float,
	merge_tag: String,
	sdef: Dictionary = {},
	allow_hitstop: bool = true
) -> void:
	if not ea.alive or not unit_states.has(ea.actor_id):
		return
	var eu: Dictionary = unit_states[ea.actor_id] as Dictionary
	var is_dummy: bool = _is_training_dummy_unit(eu)
	if not bool(eu.get("engaged", false)) and not is_dummy:
		_engage_enemy_group(str(eu.get("group_id", "")), attacker_id, true)

	# 阵法相克加成修正
	var form_counter: Dictionary = FormationRules.evaluate_counter(CampaignState.active_formation_id, str(eu.get("formation_id", "scatter")))
	var adj_power: float = raw_power * float(form_counter.get("damage_mult", 1.0))

	# 先检查【土生金·淬锋】是否触发必暴无视护甲
	var pre_syn: Dictionary = RtwpSimStep.resolve_elemental_synergy(
		str(eu.get("mother_seal_element", "")),
		float(eu.get("mother_seal_timer", 0.0)),
		elem,
		applies_seal,
		adj_power,
		synergy_mult
	)
	var syn_id: String = str(pre_syn.get("synergy_id", ""))
	if syn_id == "earth_metal":
		force_crit = true
		ignore_armor = 0.40

	var target_snapshot: Dictionary = {
		"ward_current": float(eu.get("ward_current", 0.0)),
		"ward_max": float(eu.get("ward_max", 0.0)),
		"ward_element": str(eu.get("ward_element", "none")),
		"stagger_timer": float(eu.get("stagger_timer", 0.0)),
		"damage_taken_mult": float(eu.get("damage_taken_mult", 1.0)),
		"shield_current": float(eu.get("shield", 0.0)),
	}
	var outcome: Dictionary = RtwpSimStep.compute_hit_outcome(
		adj_power, coeff, elem, ward_dmg, crit_pct, crit_mult, force_crit, ignore_armor,
		mastery_ward_mult, preemptive_buff_timer > 0.0, target_snapshot, _rng.randf()
	)
	preemptive_buff_timer = 0.0 if preemptive_buff_timer > 0.0 and ward_dmg > 15.0 else preemptive_buff_timer

	var hp_dmg: int = int(outcome.get("hp_damage", 1))
	eu["shield"] = float(outcome.get("remaining_shield", 0.0))
	eu["ward_current"] = float(outcome.get("new_ward", 0.0))
	ea.ward_current = float(eu["ward_current"])

	var hit_prefix: String = ""
	if bool(outcome.get("ward_broken_now", false)):
		hit_prefix = "破罡!"
	elif syn_id == "earth_metal":
		hit_prefix = "淬锋·必暴!"
	else:
		var rel: String = str(outcome.get("element_relation", "neutral"))
		if rel == "counter":
			hit_prefix = "克制"
		elif rel == "resisted":
			hit_prefix = "抵抗"

	_apply_direct_enemy_hp_loss(eu, ea, hp_dmg, elem, bool(outcome.get("is_crit", false)), merge_tag, false, _attacker_pos, allow_hitstop, hit_prefix)
	if is_dummy:
		var hit_dir: Vector2 = (ea.position - _attacker_pos).normalized() if ea.position.distance_squared_to(_attacker_pos) > 1.0 else Vector2(1.0, 0.0)
		var strength: float = clampf(coeff * (1.25 if bool(outcome.get("is_crit", false)) else 0.95), 0.55, 1.85)
		if stage_3d != null:
			stage_3d.spawn_wood_dummy_hit_3d(ea.position, hit_dir, strength, ea.actor_id)
		if audio_director != null:
			audio_director.play_sfx("sfx_wood_dummy_hit", AudioDirector.TIER_A)
	else:
		RtwpSimStep.add_damage_threat(eu.get("threat_table", {}) as Dictionary, attacker_id, hp_dmg, threat_mult, flat_threat)

	# 附加减速 / 持续伤害 / 直伤吸血回全队（如沈清禾【枯荣荆棘】60% 直伤化作全队气血）
	if float(sdef.get("slow_duration_sec", 0.0)) > 0.0:
		eu["slow_pct"] = float(sdef.get("slow_pct", 0.30))
		eu["slow_timer"] = float(sdef.get("slow_duration_sec", 4.0))
	var direct_leech_pct: float = float(sdef.get("leech_party_heal_pct", 0.0))
	if float(sdef.get("dot_duration_sec", 0.0)) > 0.0:
		eu["dot_timer"] = float(sdef.get("dot_duration_sec", 4.0))
		eu["dot_dps"] = adj_power * float(sdef.get("dot_dps_coeff", 0.25))
		eu["dot_leech_pct"] = direct_leech_pct
	elif direct_leech_pct > 0.0 and hp_dmg > 0:
		var leech_heal: int = maxi(4, int(round(float(hp_dmg) * direct_leech_pct)))
		for ally_l: BattleActor in _get_all_living_allies_and_pet():
			_apply_ally_heal(ally_l.actor_id, ally_l, leech_heal, false, attacker_id)
			if sky_vfx != null:
				sky_vfx.spawn_heal_ribbons(ally_l, "wood", 0.65)

	# 结算护体灵罡击碎 -> 6 秒【气机破绽】！
	if bool(outcome.get("ward_broken_now", false)):
		_trigger_enemy_ward_stagger(eu, ea)

	# 结算【五行母印】更新或【五行相生连携】大爆发！
	eu["mother_seal_element"] = str(pre_syn.get("new_seal_element", ""))
	eu["mother_seal_timer"] = float(pre_syn.get("new_seal_timer", 0.0))
	ea.mother_seal_element = str(eu["mother_seal_element"])
	ea.mother_seal_timer = float(eu["mother_seal_timer"])

	if bool(pre_syn.get("triggered", false)):
		_execute_synergy_detonation(attacker_id, eu, ea, pre_syn)


func _apply_ward_damage_only(eu: Dictionary, ea: BattleActor, bonus_ward_loss: float) -> void:
	if float(eu.get("ward_current", 0.0)) <= 0.0:
		return
	eu["ward_current"] = maxf(0.0, float(eu["ward_current"]) - bonus_ward_loss)
	ea.ward_current = float(eu["ward_current"])
	if float(eu["ward_current"]) <= 0.0:
		_trigger_enemy_ward_stagger(eu, ea)


func _trigger_enemy_ward_stagger(eu: Dictionary, ea: BattleActor) -> void:
	eu["casting"] = false
	eu["post_cast_telegraph"] = false
	eu["pre_release_started"] = false
	ea.is_casting = false
	eu["stagger_timer"] = RtwpSimStep.STAGGER_DURATION_SEC
	eu["stun_timer"] = RtwpSimStep.STAGGER_STUN_SEC
	ea.stagger_timer = RtwpSimStep.STAGGER_DURATION_SEC
	ea.trigger_hit_flash(0.09, 0.60, "earth")
	trigger_hitstop(0.115 if ea.is_boss else 0.085, true)
	trigger_camera_shake(12.5 if ea.is_boss else 8.5, 0.30 if ea.is_boss else 0.22, Vector2.ZERO)
	if audio_director != null:
		audio_director.play_sfx("sfx_ward_break_thunder", AudioDirector.TIER_S)
	if stage_3d != null:
		stage_3d.spawn_element_spell_3d("shockwave", ea.position, ea.position, "gold_assist", 2.05, 0.56)
		stage_3d.spawn_element_spell_3d("ink_burst", ea.position, ea.position, "gold_assist", 1.24, 0.36)
	if sky_vfx != null:
		sky_vfx.spawn_shockwave_ring(ea.position, 185.0, UIThemeBuilder.COL_BRONZE_GOLD, 0.55)
		sky_vfx.spawn_particle_burst(ea.get_vfx_origin_world("chest"), "ward_break", 30)
	NotifyHub.push_combat_banner("【破罡重创】%s 陷入 6 秒气机破绽（承伤+35%%）！" % ea.display_name, "ward_break", "metal")


func _execute_synergy_detonation(attacker_id: String, eu: Dictionary, ea: BattleActor, syn_res: Dictionary) -> void:
	var syn_id: String = str(syn_res.get("synergy_id", ""))
	var bonus_dmg: int = maxi(8, int(round(float(syn_res.get("bonus_damage", 24.0)))))
	team_attunement = minf(RtwpSimStep.MAX_ATTUNEMENT, team_attunement + float(syn_res.get("attunement_gain", 15.0)))

	var syn_elem: String = "fire" if syn_id.contains("fire") else ("earth" if syn_id.contains("earth") else ("water" if syn_id.contains("water") else "wood"))
	ea.trigger_hit_flash(0.09, 0.60, syn_elem)
	if stage_3d != null:
		stage_3d.sync_actor_state_3d(ea, 0.0, 1, ea.get_hit_flash_ratio(), 1.0, 0)
		stage_3d.spawn_synergy_burst_3d(ea.position, syn_id)
		stage_3d.spawn_slash_arc_3d(ea.position, Vector2(1.0, 0.25).normalized(), 2, syn_elem)
	trigger_hitstop(0.080, true)
	trigger_camera_shake(8.0, 0.22, Vector2.ZERO)

	if audio_director != null:
		audio_director.play_sfx("sfx_synergy_burst", AudioDirector.TIER_A)
	NotifyHub.push_combat_banner(tr(str(syn_res.get("title_key", "SYN_WOOD_FIRE"))), "synergy", syn_id)

	var tank_actor: BattleActor = null
	for cid_t_var: Variant in party_actors.keys():
		var cid_t: String = str(cid_t_var)
		var pu_t: Dictionary = unit_states.get(cid_t, {}) as Dictionary
		var pa_t: BattleActor = party_actors[cid_t] as BattleActor
		if pa_t.alive and bool(pu_t.get("is_tank_role", false)):
			tank_actor = pa_t
			break
	if tank_actor == null:
		tank_actor = get_controlled_actor()

	if sky_vfx != null:
		sky_vfx.spawn_synergy_burst(ea.position, syn_id, tank_actor, party_actors.get(attacker_id, null) as BattleActor)

	# 青岚行者套 3件套回真元
	if party_actors.has(attacker_id):
		var au: Dictionary = unit_states[attacker_id] as Dictionary
		var sh: Dictionary = au.get("sheet", {}) as Dictionary
		if (sh.get("active_set_effects", []) as Array).has("synergy_restore_mp_8"):
			var pa: BattleActor = party_actors[attacker_id] as BattleActor
			pa.mp = mini(pa.max_mp, pa.mp + 8)

	# 本命古宝【断玉剑匣 · 三才归元剑脉】二阶质变（破庙引气入道结成三才后，每次触发五行相生引爆缩减全队技能冷却 0.45 秒并额外回气 +5）
	if bool(CampaignState.world_flags.get("met_pei_zhao", false)):
		team_attunement = minf(RtwpSimStep.MAX_ATTUNEMENT, team_attunement + 5.0)
		for cid_cd_var: Variant in party_actors.keys():
			var cid_cd: String = str(cid_cd_var)
			var pa_cd: BattleActor = party_actors[cid_cd] as BattleActor
			if not pa_cd.alive or not unit_states.has(cid_cd):
				continue
			var u_cd: Dictionary = unit_states[cid_cd] as Dictionary
			var cds_map: Dictionary = u_cd.get("cooldowns", {}) as Dictionary
			var cd_tots_map: Dictionary = u_cd.get("cooldown_totals", {}) as Dictionary
			for sk_k_var: Variant in cds_map.keys():
				var sk_k: String = str(sk_k_var)
				var next_rem: float = float(cds_map[sk_k]) - 0.45
				if next_rem <= 0.0:
					cds_map.erase(sk_k)
					cd_tots_map.erase(sk_k)
				else:
					cds_map[sk_k] = next_rem

	match syn_id:
		"wood_fire":
			if ground_vfx != null:
				ground_vfx.spawn_ground_fire_lotus_crater(ea.position, 172.0, 1.60)
			var src_is_dummy: bool = _is_training_dummy_unit(eu)
			for other_e: BattleActor in enemy_actors:
				if other_e.alive and GroundMetric.ground_dist_px(other_e.position, ea.position) <= 165.0 + _get_actor_body_pad(ea) + _get_actor_body_pad(other_e):
					var oeu: Dictionary = unit_states[other_e.actor_id] as Dictionary
					if _is_training_dummy_unit(oeu) != src_is_dummy:
						continue
					_apply_direct_enemy_hp_loss(oeu, other_e, bonus_dmg, "fire", true, "", false, ea.position, false, "燎原!")
					oeu["dot_timer"] = 4.0
					oeu["dot_dps"] = float(bonus_dmg) * 0.22
		"fire_earth":
			eu["slow_pct"] = 0.40
			eu["slow_timer"] = 5.0
			_apply_direct_enemy_hp_loss(eu, ea, int(round(float(bonus_dmg) * 0.85)), "earth", false, "", false, Vector2.INF, false, "熔岩!")
			# 为当前主坦附加岩石护盾 + 3D 玄土护盾罩
			for cid_var: Variant in party_actors.keys():
				var cid: String = str(cid_var)
				var pu: Dictionary = unit_states[cid] as Dictionary
				if bool(pu.get("is_tank_role", false)):
					pu["shield"] = float(pu.get("shield", 0.0)) + float(bonus_dmg) * 1.15
					var pa_tk: BattleActor = party_actors[cid] as BattleActor
					if pa_tk != null:
						pa_tk.shield = float(pu["shield"])
						pa_tk.shield_element = "earth"
						if stage_3d != null and not pa_tk.is_assist_standby:
							stage_3d.spawn_shield_dome_3d(pa_tk.position, "earth", 1.28, 0.58)
		"earth_metal":
			_apply_ward_damage_only(eu, ea, 45.0)
			_apply_direct_enemy_hp_loss(eu, ea, bonus_dmg, "metal", true, "", false, Vector2.INF, false, "淬锋!")
		"metal_water":
			eu["atk_slow_timer"] = 5.0
			_apply_direct_enemy_hp_loss(eu, ea, int(round(float(bonus_dmg) * 0.9)), "water", false, "", false, Vector2.INF, false, "寒锋!")
			if party_actors.has(attacker_id):
				var pa2: BattleActor = party_actors[attacker_id] as BattleActor
				pa2.mp = mini(pa2.max_mp, pa2.mp + maxi(6, int(round(float(pa2.max_mp) * 0.08))))
		"water_wood":
			var heal_v: int = maxi(12, int(round(float(bonus_dmg) * 0.95)))
			_heal_lowest_party_member(heal_v, true)
			_heal_lowest_party_member(int(round(float(heal_v) * 0.75)), true)


func _apply_direct_enemy_hp_loss(
	eu: Dictionary,
	ea: BattleActor,
	dmg: int,
	elem: String,
	is_crit: bool = false,
	merge_tag: String = "",
	is_dot: bool = false,
	attacker_pos: Vector2 = Vector2.INF,
	allow_hitstop: bool = true,
	prefix_label: String = ""
) -> void:
	if not ea.alive or dmg <= 0:
		return
	var is_dummy: bool = _is_training_dummy_unit(eu)
	var next_hp: int = maxi(0, int(eu.get("hp", ea.hp)) - dmg)
	eu["hp"] = next_hp
	ea.hp = next_hp
	if is_dummy:
		dummy_total_hits_received += 1
		eu["dummy_damaged"] = true
		eu["dummy_idle_reset_sec"] = 0.0
	if attacker_pos.is_finite() and ea.position.distance_squared_to(attacker_pos) > 1.0:
		ea.last_hit_dir_2d = (ea.position - attacker_pos).normalized()
	else:
		ea.last_hit_dir_2d = -ea.facing_dir
	# AB-17 ④: Crisp rim-weighted hit flash (DoT 0.30/0.06s, Normal 0.54/0.08s, Crit 0.60/0.09s)
	ea.trigger_hit_flash(0.06 if is_dot else (0.09 if is_crit else 0.08), 0.30 if is_dot else (0.60 if is_crit else 0.54), elem)
	if allow_hitstop and is_crit and not is_dot:
		trigger_hitstop(0.045, false)
		trigger_camera_shake(4.5, 0.14, Vector2.ZERO)
	if not is_dot and not is_dummy:
		# CB-12 ⑦ / AB-17 ④: Boss/Elite super-armor NEVER interrupts windup/cast; play additive upper-body shudder (0.60s CD, 0.40s while staggered)
		if ea.is_boss or ea.is_elite:
			if float(eu.get("hit_shudder_cd", 0.0)) <= 0.0:
				eu["hit_shudder_cd"] = 0.40 if ea.stagger_timer > 0.0 else 0.60
				if stage_3d != null:
					stage_3d.trigger_actor_shudder_3d(ea, ea.last_hit_dir_2d, 0.18)
		elif not bool(eu.get("casting", false)) and not bool(eu.get("post_cast_telegraph", false)):
			var is_heavy_h: bool = is_crit or float(dmg) >= float(maxi(1, ea.max_hp)) * 0.14
			if is_heavy_h or not ea.has_active_attack_or_cast():
				_play_ssot_anim(ea, "hit_heavy" if is_heavy_h else "hit", 1)
	NotifyHub.push_combat_number(_combat_num_anchor(ea), dmg, false, is_crit, elem, merge_tag, prefix_label)

	if next_hp <= 0:
		if is_dummy:
			_reset_training_dummy(eu, ea, true)
			return
		_combat_enemies_slain += 1
		ea.alive = false
		ea.is_targeted = false
		ea.is_hovered = false
		eu["engaged"] = false
		eu["casting"] = false
		eu["post_cast_telegraph"] = false
		eu["pre_release_started"] = false
		ea.is_casting = false
		_grant_enemy_drops(eu, ea)
		if ea.actor_id == locked_enemy_id:
			set_locked_enemy("", false)
			if in_combat:
				cycle_tab_enemy_target()


func _grant_enemy_drops(eu: Dictionary, _ea: BattleActor) -> void:
	if _is_training_dummy_unit(eu):
		return
	var edef: Dictionary = eu.get("edef", {}) as Dictionary
	var stones: int = int(edef.get("drop_stones", 0))
	if stones > 0:
		CampaignState.add_spirit_stones(stones, false)
	var drops: Array = edef.get("drop_items", []) as Array
	for raw_d: Variant in drops:
		if raw_d is Dictionary:
			var d: Dictionary = raw_d as Dictionary
			if _rng.randf() <= float(d.get("chance", 0.5)):
				CampaignState.add_item(str(d.get("id", "")), 1, false)


func _apply_damage_to_ally(
	uid: String,
	actor: BattleActor,
	raw_enemy_damage: int,
	source_name: String,
	skill_name: String,
	elem: String,
	was_interruptible: bool,
	was_telegraph: bool,
	add_miasma: bool = false,
	attacker_pos: Vector2 = Vector2.INF,
	enemy_formation_id: String = ""
) -> void:
	if not actor.alive or not unit_states.has(uid):
		return
	if actor.is_assist_standby and skill_name == "腐瘴侵脉":
		return
	if dash_iframe_timer > 0.0 and actor.is_controlled and skill_name != "腐瘴侵脉":
		team_attunement = minf(RtwpSimStep.MAX_ATTUNEMENT, team_attunement + 6.0)
		NotifyHub.push_combat_banner("【剑影瞬身 · 化劲】无伤避锋，气机 +6！", "dodge", "water")
		combat_hud_dirty.emit()
		return
	var u: Dictionary = unit_states[uid] as Dictionary
	var taken_mult: float = 0.80
	if u.get("faction", "party") == "party":
		var sh: Dictionary = u.get("sheet", {}) as Dictionary
		taken_mult = float(sh.get("damage_taken_mult", 0.85))
		if enemy_formation_id != "" and enemy_formation_id != "scatter":
			var form_def: Dictionary = FormationRules.evaluate_counter(CampaignState.active_formation_id, enemy_formation_id)
			taken_mult *= float(form_def.get("damage_taken_mult", 1.0))
		if float(u.get("dr_buff_timer", 0.0)) > 0.0:
			taken_mult *= (1.0 - float(u.get("dr_buff_pct", 0.0)))

	var final_dmg: float = maxf(1.0, float(raw_enemy_damage) * taken_mult)

	# 玄甲灵龟【忠心护主】分担 50% 伤害
	if loyal_guard_timer > 0.0 and pet_actor != null and pet_actor.alive and actor != pet_actor:
		var shared: int = int(round(final_dmg * loyal_guard_share))
		final_dmg -= float(shared)
		pet_actor.hp = maxi(0, pet_actor.hp - shared)
		if pet_actor.hp <= 0:
			pet_actor.alive = false
			NotifyHub.push_combat_banner("灵宠【%s】护主力竭退场！" % pet_actor.display_name, "warn", "water")

	var cur_sh: float = float(u.get("shield", 0.0))
	var absorbed: float = minf(cur_sh, final_dmg)
	u["shield"] = maxf(0.0, cur_sh - absorbed)
	actor.shield = float(u["shield"])
	var hp_loss: int = int(round(maxf(0.0, final_dmg - absorbed)))

	if add_miasma and u.get("faction", "") == "party" and float(u.get("miasma_immune_timer", 0.0)) <= 0.0:
		u["miasma_stacks"] = mini(4, int(u.get("miasma_stacks", 0)) + 1)
		actor.miasma_stacks = int(u["miasma_stacks"])

	if hp_loss > 0:
		actor.hp = maxi(0, actor.hp - hp_loss)
		var is_miasma_tick: bool = (skill_name == "腐瘴侵脉")
		if attacker_pos.is_finite() and actor.position.distance_squared_to(attacker_pos) > 1.0:
			actor.last_hit_dir_2d = (actor.position - attacker_pos).normalized()
		else:
			actor.last_hit_dir_2d = -actor.facing_dir
		actor.trigger_hit_flash(0.06 if is_miasma_tick else 0.08, 0.30 if is_miasma_tick else 0.54, elem)
		var is_heavy_a: bool = was_telegraph or float(hp_loss) >= float(maxi(1, actor.max_hp)) * 0.14
		if not is_miasma_tick and not bool(u.get("casting", false)) and not actor.has_active_attack_or_cast():
			_play_ssot_anim(actor, "hit_heavy" if is_heavy_a else "hit", 1)
		if audio_director != null and not is_miasma_tick:
			if is_heavy_a:
				audio_director.play_sfx("sfx_skill_heavy_impact", AudioDirector.TIER_B, false, 0.88, -2.0)
			else:
				audio_director.play_sfx("sfx_skill_heavy_impact", AudioDirector.TIER_C, false, 1.22, -7.5)
		if was_telegraph and actor.is_controlled:
			trigger_camera_shake(6.5, 0.18, Vector2.ZERO)
		NotifyHub.push_combat_number(_combat_num_anchor(actor), hp_loss, false, false, elem)
		RtwpSimStep.record_damage_event(
			death_ring_buffer, combat_clock_sec, source_name, skill_name, elem,
			hp_loss, was_interruptible, was_telegraph, actor.display_name
		)
		if actor.hp <= 0:
			actor.alive = false
			u["casting"] = false
			actor.is_casting = false
			if audio_director != null:
				audio_director.play_sfx("sfx_skill_heavy_impact", AudioDirector.TIER_A, false, 0.68, 0.0)
			if u.get("faction", "") == "party":
				NotifyHub.push_combat_banner("%s 重伤倒地！" % actor.display_name, "warn", "fire")
				if not assist_companion_mode and uid == get_controlled_char_id():
					for next_cid_v: Variant in party_actors.keys():
						var next_cid: String = str(next_cid_v)
						var next_pa: BattleActor = party_actors[next_cid] as BattleActor
						if next_cid != uid and next_pa != null and next_pa.alive and not next_pa.is_assist_standby:
							switch_controlled_member(next_cid, false)
							break

	combat_hud_dirty.emit()


func _apply_ally_heal(uid: String, actor: BattleActor, heal_amount: int, cleanse: bool, healer_id: String = "") -> void:
	if not actor.alive or not unit_states.has(uid):
		return
	var u: Dictionary = unit_states[uid] as Dictionary
	if cleanse and u.get("faction", "") == "party":
		u["miasma_stacks"] = 0
		actor.miasma_stacks = 0
	if heal_amount <= 0:
		return
	var missing: int = maxi(0, actor.max_hp - actor.hp)
	var eff_heal: int = mini(missing, heal_amount)
	var overheal: int = maxi(0, heal_amount - missing)
	actor.hp = mini(actor.max_hp, actor.hp + heal_amount)
	NotifyHub.push_combat_number(_combat_num_anchor(actor, -6.0), heal_amount, true, false, "wood")

	# 药庐长生套 3件效果：过量治疗 50% 转木灵护盾！
	if overheal > 2 and healer_id != "" and unit_states.has(healer_id):
		var hu: Dictionary = unit_states[healer_id] as Dictionary
		var hsh: Dictionary = hu.get("sheet", {}) as Dictionary
		if (hsh.get("active_set_effects", []) as Array).has("overheal_wood_shield_50"):
			u["shield"] = minf(float(actor.max_hp) * 0.45, float(u.get("shield", 0.0)) + float(overheal) * 0.50)
			actor.shield = float(u["shield"])

	# 治疗杀意均摊计入当前交战敌人杀意表
	if eff_heal > 0 and healer_id != "" and unit_states.has(healer_id):
		var hu2: Dictionary = unit_states[healer_id] as Dictionary
		var h_mult: float = float((hu2.get("sheet", {}) as Dictionary).get("threat_mult", 0.85))
		var engaged_tables: Array = []
		for ea: BattleActor in enemy_actors:
			if ea.alive:
				var eu: Dictionary = unit_states.get(ea.actor_id, {}) as Dictionary
				if bool(eu.get("engaged", false)):
					engaged_tables.append(eu.get("threat_table", {}))
		RtwpSimStep.add_heal_threat_split(engaged_tables, healer_id, eff_heal, h_mult)


func _use_instant_combat_pill(cid: String, pill_id: String) -> void:
	if pill_id == "" or CampaignState.get_item_count(pill_id) <= 0:
		NotifyHub.push_combat_banner("快捷丹符槽已空！", "warn", "none")
		return
	var idef: Dictionary = DataDB.get_any_item_or_equip(pill_id)
	if str(idef.get("category", "")) == "talisman":
		activate_stealth_talisman()
		return
	if pill_cooldown_timer > 0.0:
		NotifyHub.push_combat_banner("丹毒调息中（剩余 %.1fs）" % pill_cooldown_timer, "warn", "wood")
		return
	if str(idef.get("category", "")) != "instant_pill":
		return
	var target_id: String = cid
	if hovered_ally_id != "" and party_actors.has(hovered_ally_id):
		var ha_p: BattleActor = party_actors[hovered_ally_id] as BattleActor
		if ha_p != null and ha_p.alive and not ha_p.is_assist_standby:
			target_id = hovered_ally_id
	var target_actor: BattleActor = party_actors.get(target_id, party_actors.get(cid, null)) as BattleActor
	if target_actor == null or not target_actor.alive:
		return

	CampaignState.remove_item(pill_id, 1)
	pill_cooldown_timer = RtwpSimStep.PILL_TOXICITY_COOLDOWN_SEC
	pill_cooldown_total = RtwpSimStep.PILL_TOXICITY_COOLDOWN_SEC
	var heal_amt: int = maxi(15, int(round(float(target_actor.max_hp) * float(idef.get("heal_hp_pct", 0.35)))))
	_apply_ally_heal(target_actor.actor_id, target_actor, heal_amt, bool(idef.get("cleanse_miasma", false)), cid)
	if sky_vfx != null:
		sky_vfx.spawn_heal_ribbons(target_actor, "wood", 0.85)
	var imm: float = float(idef.get("miasma_immune_sec", 0.0))
	if imm > 0.0 and unit_states.has(target_actor.actor_id):
		(unit_states[target_actor.actor_id] as Dictionary)["miasma_immune_timer"] = imm
	if audio_director != null:
		audio_director.play_sfx("sfx_pill_drink", AudioDirector.TIER_A)
	NotifyHub.push_combat_banner("%s 服下【%s】！" % [target_actor.display_name, DataDB.loc(str(idef.get("name_key", pill_id)))], "pill", "wood")
	combat_hud_dirty.emit()


func _check_combat_resolution() -> void:
	if not in_combat:
		return

	# 1. 检测我方是否全灭 -> 弹出【问道败北复盘卷轴】
	var any_party_alive: bool = false
	for cid_var: Variant in party_actors.keys():
		var pa: BattleActor = party_actors[str(cid_var)] as BattleActor
		if pa.alive and not pa.is_assist_standby:
			any_party_alive = true
			break

	if not any_party_alive:
		in_combat = false
		tactical_paused = false
		_pending_hits.clear()
		_hitstop_timer = 0.0
		_shake_timer = minf(_shake_timer, 0.10)
		InputRouter.combat_engaged = false
		NotifyHub.set_combat_active(false)
		if audio_director != null:
			audio_director.set_tactical_pause_filter(false)
			audio_director.stop_special_bgm_return_to_field()
			audio_director.set_combat_engaged(false)
		var unused_pills: int = CampaignState.get_item_count(CampaignState.quick_pill_5_id) + CampaignState.get_item_count(CampaignState.quick_pill_6_id)
		var stunt_id: String = _find_party_blue_stunt_id()
		var stunt_name: String = ""
		if stunt_id != "" and not _stunt_used_this_fight:
			stunt_name = DataDB.loc(str(DataDB.get_skill(stunt_id).get("name_key", "")))
		var recap: Dictionary = RtwpSimStep.build_defeat_recap(death_ring_buffer, combat_clock_sec, CampaignState.active_formation_id, unused_pills, stunt_name)
		boss_combat_changed.emit(null)
		party_wiped.emit(recap)
		return

	# 2. 检测当前交战敌群是否全部肃清或拉脱脱战
	var any_enemy_engaged: bool = false
	var any_enemy_dead: bool = false
	for ea: BattleActor in enemy_actors:
		var eu: Dictionary = unit_states.get(ea.actor_id, {}) as Dictionary
		if _is_training_dummy_unit(eu):
			continue
		if ea.alive:
			if bool(eu.get("engaged", false)):
				any_enemy_engaged = true
				break
		else:
			any_enemy_dead = true

	if not any_enemy_engaged:
		if _combat_enemies_slain > 0 or any_enemy_dead:
			_finish_combat_victory()
		else:
			_finish_combat_disengage()


func _finish_combat_disengage() -> void:
	# CB-13 ④: 纯拉脱归位脱战绝不记作战斗胜利、绝不推进剑匣进度或清场标记！
	in_combat = false
	tactical_paused = false
	_pending_hits.clear()
	_hitstop_timer = 0.0
	_shake_timer = minf(_shake_timer, 0.10)
	auto_attack_enabled = false
	InputRouter.combat_engaged = false
	NotifyHub.set_combat_active(false)
	boss_combat_changed.emit(null)
	if audio_director != null:
		audio_director.set_tactical_pause_filter(false)
		audio_director.stop_special_bgm_return_to_field()
		audio_director.set_combat_engaged(false)
	for cid_var: Variant in party_actors.keys():
		var cid: String = str(cid_var)
		var pa: BattleActor = party_actors[cid] as BattleActor
		var mstate: Dictionary = CampaignState.party_members.get(cid, {}) as Dictionary
		if not pa.alive:
			pa.alive = true
			pa.hp = maxi(15, int(round(float(pa.max_hp) * 0.20)))
			mstate["meridian_bruise"] = mini(3, int(mstate.get("meridian_bruise", 0)) + 1)
		mstate["hp"] = pa.hp
		mstate["mp"] = pa.mp
	NotifyHub.push_combat_banner("已脱离交战，妖物归巢休整", "warn", "none")
	combat_hud_dirty.emit()


func _finish_combat_victory() -> void:
	in_combat = false
	tactical_paused = false
	_pending_hits.clear()
	_hitstop_timer = 0.0
	_shake_timer = minf(_shake_timer, 0.10)
	auto_attack_enabled = false
	InputRouter.combat_engaged = false
	NotifyHub.set_combat_active(false)
	boss_combat_changed.emit(null)

	if audio_director != null:
		audio_director.set_tactical_pause_filter(false)
		audio_director.stop_special_bgm_return_to_field()
		audio_director.set_combat_engaged(false)

	# 重伤倒地队友自动以 20% 气血复苏（附 1 层经脉暗伤）
	for cid_var: Variant in party_actors.keys():
		var cid: String = str(cid_var)
		var pa: BattleActor = party_actors[cid] as BattleActor
		var mstate: Dictionary = CampaignState.party_members.get(cid, {}) as Dictionary
		if not pa.alive:
			pa.alive = true
			pa.hp = maxi(15, int(round(float(pa.max_hp) * 0.20)))
			mstate["meridian_bruise"] = mini(3, int(mstate.get("meridian_bruise", 0)) + 1)
		mstate["hp"] = pa.hp
		mstate["mp"] = pa.mp

	if pet_actor != null:
		if not pet_actor.alive:
			pet_actor.alive = true
			pet_actor.hp = maxi(20, int(round(float(pet_actor.max_hp) * 0.35)))
		CampaignState.pet_hp_ratio = float(pet_actor.hp) / float(maxi(1, pet_actor.max_hp))

	# 推进【断玉剑匣】废丹提纯进度！
	CampaignState.advance_sword_box_progress(1)
	CampaignState.recalculate_all_party_stats(false)

	# 检查已彻底消灭的 group_id 并派发事件（如破庙狼群清场、竹林劫修掉落储物袋、雾隐狼王灵髓抉择）
	var groups_alive: Dictionary = {}
	var all_groups: Dictionary = {}
	var boss_group_cleared: String = ""
	for ea: BattleActor in enemy_actors:
		var eu: Dictionary = unit_states.get(ea.actor_id, {}) as Dictionary
		var gid: String = str(eu.get("group_id", ""))
		if gid == "":
			continue
		all_groups[gid] = bool(all_groups.get(gid, false)) or ea.is_boss
		if ea.alive:
			groups_alive[gid] = true

	for gid_var: Variant in all_groups.keys():
		var g: String = str(gid_var)
		if not groups_alive.has(g) and not CampaignState.cleared_encounters.has(g):
			CampaignState.cleared_encounters[g] = true
			var was_b: bool = bool(all_groups[g])
			if was_b:
				boss_group_cleared = g
			encounter_cleared.emit(g, was_b)

	if boss_group_cleared == "":
		SaveManager.save_rolling_auto()
	combat_hud_dirty.emit()


func _refresh_vfx_overlays(combat_delta: float, ui_delta: float = 0.0) -> void:
	if ground_vfx == null or sky_vfx == null:
		return
	ground_vfx.active_telegraphs.clear()
	ground_vfx.move_previews.clear()
	sky_vfx.queued_skill_lines.clear()

	for ea: BattleActor in enemy_actors:
		if not ea.alive:
			continue
		var eu: Dictionary = unit_states.get(ea.actor_id, {}) as Dictionary
		if bool(eu.get("casting", false)) or bool(eu.get("post_cast_telegraph", false)):
			var sdef: Dictionary = DataDB.get_skill(str(eu.get("cast_skill_id", "")))
			var ttype: String = str(sdef.get("target_type", ""))
			var prog: float = 1.0 if bool(eu.get("post_cast_telegraph", false)) else (float(eu.get("cast_progress", 0.0)) / maxf(0.1, float(eu.get("cast_duration", 1.0))))
			var is_intr: bool = bool(eu.get("cast_interruptible", false)) and not bool(eu.get("post_cast_telegraph", false))
			if ttype == "ground_circle":
				ground_vfx.active_telegraphs.append({
					"type": "circle",
					"origin": eu.get("cast_origin", ea.position),
					"radius": float(sdef.get("telegraph_radius_px", 135.0)),
					"progress": prog,
					"interruptible": is_intr,
				})
			elif ttype == "ground_cone":
				ground_vfx.active_telegraphs.append({
					"type": "cone",
					"origin": eu.get("cast_origin", ea.position),
					"dir": eu.get("cast_dir", Vector2.RIGHT),
					"radius": float(sdef.get("telegraph_radius_px", 245.0)),
					"angle_deg": float(sdef.get("telegraph_angle_deg", 95.0)),
					"progress": prog,
					"interruptible": is_intr,
				})
			elif ttype == "party_aoe":
				var aoe_rad_t: float = float(sdef.get("aoe_radius_px", 222.0 if ea.is_boss else 155.0))
				ground_vfx.active_telegraphs.append({
					"type": "circle",
					"origin": ea.position,
					"radius": aoe_rad_t,
					"progress": prog,
					"interruptible": is_intr,
				})

	var preview_roster: Array[BattleActor] = []
	for pa_pr_v: Variant in party_actors.values():
		var pa_pr: BattleActor = pa_pr_v as BattleActor
		if pa_pr != null and pa_pr.alive:
			preview_roster.append(pa_pr)
	if pet_actor != null and pet_actor.alive:
		preview_roster.append(pet_actor)
	for ally: BattleActor in preview_roster:
		if ally.has_move_waypoint:
			ground_vfx.move_previews.append({
				"from": ally.position,
				"to": ally.move_waypoint,
				"label": ally.display_name if tactical_paused else "",
			})
		var au: Dictionary = unit_states.get(ally.actor_id, {}) as Dictionary
		var q_sk: String = str(au.get("queued_skill_id", ""))
		if q_sk != "":
			var qtgt: BattleActor = _find_any_actor(str(au.get("queued_target_id", "")))
			if qtgt != null:
				var qsdef: Dictionary = DataDB.get_skill(q_sk)
				sky_vfx.queued_skill_lines.append({
					"from": ally.position,
					"to": qtgt.position,
					"skill_name": DataDB.loc(str(qsdef.get("name_key", q_sk))),
					"color": UIThemeBuilder.get_element_color(str(qsdef.get("element", "metal"))),
				})

	ground_vfx.step_fx(combat_delta, ui_delta)
	sky_vfx.step_fx(combat_delta, ui_delta)


## ==================== 辅助目标解析与几何碰撞 ====================
func _resolve_skill_target_id(caster_id: String, sdef: Dictionary) -> String:
	var ttype: String = str(sdef.get("target_type", "enemy"))
	if ttype == "ally":
		# 原生魔兽式 Mouseover（鼠标悬停小队框或场景友方小人直接施法！）
		if hovered_ally_id != "" and party_actors.has(hovered_ally_id):
			var ha: BattleActor = party_actors[hovered_ally_id] as BattleActor
			if ha.alive:
				return hovered_ally_id
		if hovered_world_actor_id != "" and party_actors.has(hovered_world_actor_id):
			var hwa: BattleActor = party_actors[hovered_world_actor_id] as BattleActor
			if hwa.alive:
				return hovered_world_actor_id
		# 否则智能选中在场气血比例最低的存活队友（不误把奶交给离场待命协战同伴）
		var best_id: String = caster_id
		var best_r: float = 2.0
		for cid_var: Variant in party_actors.keys():
			var cid: String = str(cid_var)
			var pa: BattleActor = party_actors[cid] as BattleActor
			if pa.alive and not pa.is_assist_standby:
				var r: float = float(pa.hp) / float(maxi(1, pa.max_hp))
				if r < best_r:
					best_r = r
					best_id = cid
		return best_id
	elif ttype == "self" or ttype == "party":
		return caster_id

	if locked_enemy_id != "":
		var le: BattleActor = _find_enemy_actor(locked_enemy_id)
		if le != null and le.alive:
			return locked_enemy_id
	var caster_actor: BattleActor = party_actors.get(caster_id, null) as BattleActor
	var near_e: BattleActor = _pick_ai_enemy_target(caster_actor.position if caster_actor != null else Vector2.ZERO)
	if near_e != null:
		set_locked_enemy(near_e.actor_id, true)
		return near_e.actor_id
	return ""


func _pick_ai_enemy_target(from_pos: Vector2) -> BattleActor:
	if locked_enemy_id != "":
		var le: BattleActor = _find_enemy_actor(locked_enemy_id)
		if le != null and le.alive:
			var leu: Dictionary = unit_states.get(le.actor_id, {}) as Dictionary
			if (bool(leu.get("engaged", false)) and not _is_training_dummy_unit(leu)) or not in_combat:
				return le
	var best: BattleActor = null
	var best_d: float = 999999.0
	for ea: BattleActor in enemy_actors:
		if not ea.alive:
			continue
		var eu: Dictionary = unit_states.get(ea.actor_id, {}) as Dictionary
		if in_combat and (not bool(eu.get("engaged", false)) or _is_training_dummy_unit(eu)):
			continue
		var d: float = from_pos.distance_to(ea.position)
		if d < best_d:
			best_d = d
			best = ea
	return best


func _get_actor_body_pad(a: BattleActor) -> float:
	return 95.0 if (a != null and a.is_boss) else 0.0


func _build_ally_threat_candidates(enemy_pos: Vector2, body_pad: float = 0.0) -> Array:
	var list: Array = []
	var melee_r: float = 175.0 + body_pad
	for cid_var: Variant in party_actors.keys():
		var cid: String = str(cid_var)
		var pa: BattleActor = party_actors[cid] as BattleActor
		if pa.is_assist_standby:
			continue
		var pu: Dictionary = unit_states[cid] as Dictionary
		list.append({
			"id": cid,
			"alive": pa.alive,
			"is_melee_range": enemy_pos.distance_to(pa.position) <= melee_r,
			"is_tank_role": bool(pu.get("is_tank_role", false)),
		})
	if pet_actor != null and pet_actor.alive and unit_states.has(pet_actor.actor_id):
		var pet_u: Dictionary = unit_states[pet_actor.actor_id] as Dictionary
		list.append({
			"id": pet_actor.actor_id,
			"alive": true,
			"is_melee_range": enemy_pos.distance_to(pet_actor.position) <= melee_r,
			"is_tank_role": bool(pet_u.get("is_tank_role", false)),
		})
	return list


func _get_enemy_available_skills(eu: Dictionary) -> Array:
	var edef: Dictionary = eu.get("edef", {}) as Dictionary
	if bool(edef.get("is_boss", false)):
		var phase: int = int(eu.get("phase", 1))
		return (edef.get("skills_p2" if phase >= 2 else "skills_p1", []) as Array)
	return (edef.get("skills", []) as Array)


func _can_cast_skill(u: Dictionary, actor: BattleActor, sk_id: String) -> bool:
	if sk_id == "":
		return false
	if (u.get("cooldowns", {}) as Dictionary).has(sk_id):
		return false
	var sdef: Dictionary = DataDB.get_skill(sk_id)
	return actor.mp >= int(sdef.get("mp_cost", 0))


func _does_trigger_synergy(seal_elem: String, skill_elem: String) -> bool:
	if seal_elem == "" or not RtwpSimStep.ELEMENT_SYNERGY_MAP.has(seal_elem):
		return false
	var rule: Dictionary = RtwpSimStep.ELEMENT_SYNERGY_MAP[seal_elem] as Dictionary
	return str(rule.get("child", "")) == skill_elem


func _heal_lowest_party_member(amount: int, cleanse: bool = false) -> void:
	var best_a: BattleActor = null
	var best_r: float = 2.0
	for cid_var: Variant in party_actors.keys():
		var pa: BattleActor = party_actors[str(cid_var)] as BattleActor
		if pa.alive:
			var r: float = float(pa.hp) / float(maxi(1, pa.max_hp))
			if r < best_r:
				best_r = r
				best_a = pa
	if best_a != null:
		_apply_ally_heal(best_a.actor_id, best_a, amount, cleanse)


func _get_member_blue_stunt_ids(cid: String) -> Array:
	var sh: Dictionary = (unit_states.get(cid, {}) as Dictionary).get("sheet", {}) as Dictionary
	var stunts: Array = sh.get("blue_stunt_ids", []) as Array
	if stunts.is_empty():
		var pm: Dictionary = CampaignState.party_members.get(cid, {}) as Dictionary
		var cs_sh: Dictionary = pm.get("sheet", {}) as Dictionary
		stunts = cs_sh.get("blue_stunt_ids", []) as Array
	return stunts


func _char_has_blue_stunt(cid: String, skill_id: String) -> bool:
	var stunts: Array = _get_member_blue_stunt_ids(cid)
	for st_var: Variant in stunts:
		if str(st_var) == skill_id:
			return true
	return false


func _resolve_blue_stunt_owner_id(fallback_cid: String, skill_id: String) -> String:
	if fallback_cid != "" and _char_has_blue_stunt(fallback_cid, skill_id):
		return fallback_cid
	var packed: Array[int] = get_occupied_formation_slots()
	for fslot: int in packed:
		var cid: String = CampaignState.formation_slots[fslot - 1]
		if cid != "" and _char_has_blue_stunt(cid, skill_id):
			return cid
	for cid_var: Variant in party_actors.keys():
		var k: String = str(cid_var)
		if _char_has_blue_stunt(k, skill_id):
			return k
	return fallback_cid


func get_active_blue_stunt_info() -> Dictionary:
	var candidates: Array[String] = []
	var ctrl_id: String = get_controlled_char_id()
	if ctrl_id != "" and party_actors.has(ctrl_id):
		candidates.append(ctrl_id)
	var packed: Array[int] = get_occupied_formation_slots()
	for fslot: int in packed:
		var cid: String = CampaignState.formation_slots[fslot - 1]
		if cid != "" and not candidates.has(cid):
			candidates.append(cid)
	for cid_var: Variant in party_actors.keys():
		var k: String = str(cid_var)
		if not candidates.has(k):
			candidates.append(k)

	for cid2: String in candidates:
		if not party_actors.has(cid2):
			continue
		var pa: BattleActor = party_actors[cid2] as BattleActor
		if not pa.alive:
			continue
		var stunts: Array = _get_member_blue_stunt_ids(cid2)
		if not stunts.is_empty():
			return {
				"skill_id": str(stunts[0]),
				"owner_id": cid2,
			}
	return {"skill_id": "", "owner_id": ""}


func _find_party_blue_stunt_id() -> String:
	return str(get_active_blue_stunt_info().get("skill_id", ""))


func get_active_blue_stunt_id() -> String:
	return str(get_active_blue_stunt_info().get("skill_id", ""))


func _get_all_living_allies_and_pet() -> Array[BattleActor]:
	var out: Array[BattleActor] = []
	for cid_var: Variant in party_actors.keys():
		var pa: BattleActor = party_actors[str(cid_var)] as BattleActor
		if pa.alive and not pa.is_assist_standby:
			out.append(pa)
	if pet_actor != null and pet_actor.alive:
		out.append(pet_actor)
	return out


func _find_enemy_actor(uid: String) -> BattleActor:
	for ea: BattleActor in enemy_actors:
		if is_instance_valid(ea) and ea.actor_id == uid:
			return ea
	return null


func _find_ally_or_pet_actor(uid: String) -> BattleActor:
	if party_actors.has(uid):
		return party_actors[uid] as BattleActor
	if pet_actor != null and pet_actor.actor_id == uid:
		return pet_actor
	return null


func _find_any_actor(uid: String) -> BattleActor:
	var a: BattleActor = _find_ally_or_pet_actor(uid)
	if a != null:
		return a
	return _find_enemy_actor(uid)


func _compute_obstacle_sig() -> int:
	var h: int = obstacle_circles.size() * 1315423911
	for obs: Dictionary in obstacle_circles:
		var c: Vector2 = obs.get("pos", Vector2.ZERO) as Vector2
		var r: float = float(obs.get("radius", 40.0))
		h = hash([h, int(round(c.x)), int(round(c.y)), int(round(r))])
	return h


func _ensure_astar_grid() -> void:
	var sig: int = _compute_obstacle_sig()
	if _astar_grid != null and _astar_obs_sig == sig:
		return
	_astar_obs_sig = sig
	var g := AStarGrid2D.new()
	g.region = Rect2i(0, 0, 75, 44)
	g.cell_size = Vector2(32.0, 32.0)
	g.offset = Vector2(16.0, 16.0)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g.update()
	for gx: int in range(75):
		g.set_point_solid(Vector2i(gx, 0), true)
		g.set_point_solid(Vector2i(gx, 43), true)
	for gy: int in range(44):
		g.set_point_solid(Vector2i(0, gy), true)
		g.set_point_solid(Vector2i(74, gy), true)
	for obs: Dictionary in obstacle_circles:
		var c: Vector2 = obs.get("pos", Vector2.ZERO) as Vector2
		var r: float = float(obs.get("radius", 40.0))
		if r <= 1.0:
			continue
		var eff_r: float = maxf(6.0, r - 8.0)
		var min_gx: int = clampi(int(floor((c.x - eff_r) / 32.0)), 1, 73)
		var max_gx: int = clampi(int(ceil((c.x + eff_r) / 32.0)), 1, 73)
		var min_gy: int = clampi(int(floor((c.y - eff_r) / 32.0)), 1, 42)
		var max_gy: int = clampi(int(ceil((c.y + eff_r) / 32.0)), 1, 42)
		var r2: float = eff_r * eff_r
		for gy_o: int in range(min_gy, max_gy + 1):
			var cy_o: float = float(gy_o) * 32.0 + 16.0
			for gx_o: int in range(min_gx, max_gx + 1):
				var cx_o: float = float(gx_o) * 32.0 + 16.0
				var dx_o: float = cx_o - c.x
				var dy_o: float = cy_o - c.y
				if dx_o * dx_o + dy_o * dy_o <= r2:
					g.set_point_solid(Vector2i(gx_o, gy_o), true)
	_astar_grid = g


func _find_nearest_free_grid_cell(cell: Vector2i) -> Vector2i:
	var c0 := Vector2i(clampi(cell.x, 1, 73), clampi(cell.y, 1, 42))
	if not _astar_grid.is_point_solid(c0):
		return c0
	for rad: int in range(1, 6):
		for dy: int in range(-rad, rad + 1):
			for dx: int in range(-rad, rad + 1):
				if abs(dx) != rad and abs(dy) != rad:
					continue
				var cand := Vector2i(clampi(c0.x + dx, 1, 73), clampi(c0.y + dy, 1, 42))
				if not _astar_grid.is_point_solid(cand):
					return cand
	return c0


func _compute_astar_path(from_pt: Vector2, to_pt: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if from_pt.distance_to(to_pt) <= 56.0:
		out.append(to_pt)
		return out
	_ensure_astar_grid()
	var s_cell: Vector2i = _find_nearest_free_grid_cell(Vector2i(int(floor(from_pt.x / 32.0)), int(floor(from_pt.y / 32.0))))
	var e_cell: Vector2i = _find_nearest_free_grid_cell(Vector2i(int(floor(to_pt.x / 32.0)), int(floor(to_pt.y / 32.0))))
	if s_cell == e_cell:
		out.append(to_pt)
		return out
	var raw_pts: PackedVector2Array = _astar_grid.get_point_path(s_cell, e_cell)
	if raw_pts.size() <= 1:
		out.append(to_pt)
		return out
	for i: int in range(1, raw_pts.size() - 1):
		out.append(raw_pts[i])
	out.append(to_pt)
	return out


func _clamp_to_walkable(pt: Vector2) -> Vector2:
	var res: Vector2 = pt
	for _pass_w: int in range(3):
		var moved: bool = false
		for obs: Dictionary in obstacle_circles:
			var c: Vector2 = obs.get("pos", Vector2.ZERO) as Vector2
			var r: float = float(obs.get("radius", 40.0))
			var diff: Vector2 = res - c
			var dist: float = diff.length()
			if dist < r and dist > 0.001:
				res = c + diff.normalized() * (r + 1.5)
				moved = true
		if not moved:
			break
	return res


func _resolve_move_collision(from_pt: Vector2, to_pt: Vector2, bounds: Rect2) -> Vector2:
	var min_x: float = bounds.position.x + 36.0
	var max_x: float = bounds.end.x - 36.0
	var min_y: float = bounds.position.y + 52.0
	var max_y: float = bounds.end.y - 32.0
	var start_clamped: Vector2 = Vector2(
		clampf(from_pt.x, min_x, max_x),
		clampf(from_pt.y, min_y, max_y)
	)
	var target_clamped: Vector2 = Vector2(
		clampf(to_pt.x, min_x, max_x),
		clampf(to_pt.y, min_y, max_y)
	)
	var move_vec: Vector2 = target_clamped - start_clamped
	var total_dist: float = move_vec.length()
	var steps: int = maxi(1, int(ceil(total_dist / 12.0)))
	var step_vec: Vector2 = move_vec / float(steps)
	var cur: Vector2 = start_clamped
	for _s: int in range(steps):
		var prev_cur: Vector2 = cur
		cur = Vector2(
			clampf(cur.x + step_vec.x, min_x, max_x),
			clampf(cur.y + step_vec.y, min_y, max_y)
		)
		var hit_wall: bool = false
		for _pass_c: int in range(3):
			var pushed: bool = false
			for obs: Dictionary in obstacle_circles:
				var c: Vector2 = obs["pos"] as Vector2
				var r: float = float(obs["radius"])
				var dx: float = cur.x - c.x
				var dy: float = cur.y - c.y
				var d2: float = dx * dx + dy * dy
				if d2 < r * r:
					hit_wall = true
					pushed = true
					if d2 > 0.0001:
						var inv_d: float = r / sqrt(d2)
						cur = Vector2(c.x + dx * inv_d, c.y + dy * inv_d)
					else:
						cur = prev_cur
			cur = Vector2(
				clampf(cur.x, min_x, max_x),
				clampf(cur.y, min_y, max_y)
			)
			if not pushed:
				break
		if hit_wall and total_dist > 18.0 and (cur - prev_cur).dot(step_vec) <= 0.05:
			break
	return cur
