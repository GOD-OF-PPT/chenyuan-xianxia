class_name AnimClipTiming
extends RefCounted
## 单一动画时序与步速契约加载器（TA-09 / CB-09 / CB-12 / AB-17 / TA-12）
## 由离线烘焙器 build_ch01_combat_anims.gd 回写 project/data/anim_clip_timing.json，
## 由战斗实机（BattleActor / RtwpCombatController / TripoCharacterRig3D / TripoQuadrupedRig3D）与审查台共同只读消费。
## 严禁静默回落至 humanoid_default：缺失 (actor, anim_state) 将触发 push_error 并计入 fallback_count。

const DATA_PATH: String = "res://data/anim_clip_timing.json"

const ROLE_ALIASES: Dictionary = {
	"bamboo_rogue": "enemy_rogue_cultivator",
	"rogue_cultivator": "enemy_rogue_cultivator",
	"miasma_shaman": "enemy_miasma_shaman",
	"wood_golem": "enemy_wood_golem",
	"mist_wolf_king": "boss_mist_wolf_king",
	"rot_wolf": "enemy_rot_wolf",
	"corrupt_wolf": "enemy_rot_wolf",
	"wolf_pup": "enemy_rot_wolf",
	"fire_fox": "pet_fire_fox",
	"spirit_turtle": "pet_spirit_turtle",
}

static var _cache: Dictionary = {}
static var _loaded: bool = false
static var fallback_count: int = 0
static var fallback_log: Array[String] = []


static func reload_cache() -> void:
	_loaded = false
	_cache.clear()
	_ensure_loaded()


static func reset_fallback_telemetry() -> void:
	fallback_count = 0
	fallback_log.clear()


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	if FileAccess.file_exists(DATA_PATH):
		var raw: String = FileAccess.get_file_as_string(DATA_PATH)
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			_cache = parsed as Dictionary


static func canonical_role_id(sprite_id: String) -> String:
	return str(ROLE_ALIASES.get(sprite_id, sprite_id))


static func has_role_action_timing(sprite_id: String, anim_state: String, combo_idx: int = 1) -> bool:
	_ensure_loaded()
	var rid: String = canonical_role_id(sprite_id)
	if not _cache.has(rid):
		return false
	var sec: Dictionary = _cache[rid] as Dictionary
	if sec.has(anim_state) and sec[anim_state] is Dictionary:
		return true
	if rid == "gu_changqing" and (anim_state == "attack_1" or anim_state == "attack_2" or anim_state == "attack_3"):
		var ckey: String = "combo_%d" % clampi(2 if (anim_state == "attack_2" or combo_idx == 2) else (3 if (anim_state == "attack_3" or combo_idx >= 3) else 1), 1, 3)
		return sec.has(ckey) and sec[ckey] is Dictionary
	return false


static func get_gu_combo(step_idx: int) -> Dictionary:
	_ensure_loaded()
	var gu_d: Dictionary = _cache.get("gu_changqing", {}) as Dictionary
	var key: String = "combo_%d" % clampi(step_idx, 1, 3)
	if gu_d.has(key) and gu_d[key] is Dictionary:
		return gu_d[key] as Dictionary
	return get_role_action_timing("gu_changqing", key, step_idx)


static func get_role_action_timing(sprite_id: String, anim_state: String, combo_idx: int = 1) -> Dictionary:
	_ensure_loaded()
	var rid: String = canonical_role_id(sprite_id)
	if _cache.has(rid) and _cache[rid] is Dictionary:
		var sec: Dictionary = _cache[rid] as Dictionary
		if rid == "gu_changqing" and (anim_state == "attack_1" or anim_state == "attack_2" or anim_state == "attack_3"):
			var stp: int = 2 if (anim_state == "attack_2" or combo_idx == 2) else (3 if (anim_state == "attack_3" or combo_idx >= 3) else 1)
			var ckey: String = "combo_%d" % stp
			if sec.has(ckey) and sec[ckey] is Dictionary:
				return sec[ckey] as Dictionary
		if sec.has(anim_state) and sec[anim_state] is Dictionary:
			return sec[anim_state] as Dictionary

	# TA-12 ①: No silent fallback to humanoid_default — loudly record & push_error!
	fallback_count += 1
	var miss_tag: String = "%s:%s" % [rid, anim_state]
	if not fallback_log.has(miss_tag):
		fallback_log.append(miss_tag)
	push_error("AnimClipTiming: Missing timing registration for (%s, %s) — fallback forbidden by TA-12!" % [rid, anim_state])
	return {
		"clip": "",
		"clip_len": 0.72,
		"play_rate": 1.0,
		"contact_u": 0.28,
		"cancel_sec": 0.36,
		"visual_duration": 0.72,
		"window_class": "unregistered",
	}


static func derive_delay_from_cfg(cfg: Dictionary, cu: float) -> float:
	var clen: float = float(cfg.get("clip_len", 0.72))
	var prate: float = maxf(0.25, float(cfg.get("play_rate", 1.0)))
	return maxf(0.0, (clen * clampf(cu, 0.0, 1.0)) / prate)


static func get_hit_delay_sec(sprite_id: String, anim_state: String, combo_idx: int = 1) -> float:
	var cfg: Dictionary = get_role_action_timing(sprite_id, anim_state, combo_idx)
	var cu: float = float(cfg.get("contact_u", 0.0))
	if cu <= 0.0 and cfg.has("contact_events"):
		var evs: Array = cfg["contact_events"] as Array
		if not evs.is_empty():
			cu = float(evs[0])
	return derive_delay_from_cfg(cfg, cu)


static func get_hit_delays_sec(sprite_id: String, anim_state: String, combo_idx: int = 1) -> Array[float]:
	var cfg: Dictionary = get_role_action_timing(sprite_id, anim_state, combo_idx)
	var out: Array[float] = []
	if cfg.has("contact_events"):
		for v: Variant in (cfg["contact_events"] as Array):
			out.append(derive_delay_from_cfg(cfg, float(v)))
		if not out.is_empty():
			return out
	out.append(derive_delay_from_cfg(cfg, float(cfg.get("contact_u", 0.0))))
	return out


static func get_damage_splits(sprite_id: String, anim_state: String, combo_idx: int = 1) -> Array[float]:
	var cfg: Dictionary = get_role_action_timing(sprite_id, anim_state, combo_idx)
	var out: Array[float] = []
	if cfg.has("damage_splits"):
		for v: Variant in (cfg["damage_splits"] as Array):
			out.append(float(v))
		if not out.is_empty():
			return out
	var n: int = maxi(1, get_hit_delays_sec(sprite_id, anim_state, combo_idx).size())
	for _i: int in range(n):
		out.append(1.0 / float(n))
	return out


static func get_contact_u(sprite_id: String, anim_state: String, combo_idx: int = 1) -> float:
	var cfg: Dictionary = get_role_action_timing(sprite_id, anim_state, combo_idx)
	return float(cfg.get("contact_u", 0.0))


static func get_contact_events_u(sprite_id: String, anim_state: String, combo_idx: int = 1) -> Array[float]:
	var cfg: Dictionary = get_role_action_timing(sprite_id, anim_state, combo_idx)
	var out: Array[float] = []
	if cfg.has("contact_events"):
		for v: Variant in (cfg["contact_events"] as Array):
			out.append(float(v))
		return out
	var cu: float = float(cfg.get("contact_u", 0.0))
	if cu > 0.0:
		out.append(cu)
	return out


static func get_play_rate(sprite_id: String, anim_state: String, combo_idx: int = 1) -> float:
	if not has_role_action_timing(sprite_id, anim_state, combo_idx):
		return 1.0
	var cfg: Dictionary = get_role_action_timing(sprite_id, anim_state, combo_idx)
	return maxf(0.25, float(cfg.get("play_rate", 1.0)))


static func get_visual_duration(sprite_id: String, anim_state: String, combo_idx: int = 1) -> float:
	var cfg: Dictionary = get_role_action_timing(sprite_id, anim_state, combo_idx)
	var clen: float = float(cfg.get("clip_len", 0.72))
	var prate: float = maxf(0.25, float(cfg.get("play_rate", 1.0)))
	return float(cfg.get("visual_duration", clen / prate))


static func get_cancel_sec(sprite_id: String, anim_state: String, combo_idx: int = 1) -> float:
	var cfg: Dictionary = get_role_action_timing(sprite_id, anim_state, combo_idx)
	return float(cfg.get("cancel_sec", get_visual_duration(sprite_id, anim_state, combo_idx) * 0.55))


static func get_clip_id(sprite_id: String, anim_state: String, combo_idx: int = 1) -> String:
	if not has_role_action_timing(sprite_id, anim_state, combo_idx):
		return ""
	var cfg: Dictionary = get_role_action_timing(sprite_id, anim_state, combo_idx)
	return str(cfg.get("clip", ""))


static func list_role_states(sprite_id: String) -> Array[String]:
	_ensure_loaded()
	var rid: String = canonical_role_id(sprite_id)
	var out: Array[String] = []
	if not _cache.has(rid) or not (_cache[rid] is Dictionary):
		return out
	var sec: Dictionary = _cache[rid] as Dictionary
	for k: Variant in sec.keys():
		if sec[k] is Dictionary:
			out.append(str(k))
	out.sort()
	return out


static func get_locomotion_speeds(sprite_id: String) -> Dictionary:
	_ensure_loaded()
	var rid: String = canonical_role_id(sprite_id)
	var sec_key: String = rid if _cache.has(rid) else "humanoid_default"
	var d: Dictionary = _cache.get(sec_key, {}) as Dictionary
	return {
		"walk_mps": float(d.get("walk_mps", 1.03)),
		"run_mps": float(d.get("run_mps", 3.42)),
		"walk_to_run_mps": float(d.get("walk_to_run_mps", 1.80)),
	}


static func is_npc_walk_only(sprite_id: String) -> bool:
	_ensure_loaded()
	var arr: Array = _cache.get("npc_walk_only", ["npc_elder", "npc_peddler", "npc_steward_zhou"]) as Array
	return arr.has(sprite_id)
