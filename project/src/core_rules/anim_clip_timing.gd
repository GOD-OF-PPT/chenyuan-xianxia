class_name AnimClipTiming
extends RefCounted
## 单一动画时序与步速契约加载器（TA-09 / CB-09 / CB-11 / TA-11）
## 由战斗实机（BattleActor / RtwpCombatController / TripoCharacterRig3D）与审查台（GuCharacterShowcase）共同读取。

const DATA_PATH: String = "res://data/anim_clip_timing.json"

static var _cache: Dictionary = {}
static var _loaded: bool = false


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	if FileAccess.file_exists(DATA_PATH):
		var raw: String = FileAccess.get_file_as_string(DATA_PATH)
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			_cache = parsed as Dictionary


static func get_gu_combo(step_idx: int) -> Dictionary:
	_ensure_loaded()
	var gu_d: Dictionary = _cache.get("gu_changqing", {}) as Dictionary
	var key: String = "combo_%d" % clampi(step_idx, 1, 3)
	var fallback: Dictionary = {
		"clip": "wuxia/sword_slash_%d" % clampi(step_idx, 1, 3),
		"clip_len": 0.84 if step_idx == 1 else (0.72 if step_idx == 2 else 1.20),
		"play_rate": 1.15 if step_idx == 1 else (1.12 if step_idx == 2 else 1.22),
		"hit_u": 0.24 if step_idx < 3 else 0.22,
		"hit_delay_sec": 0.17 if step_idx == 1 else (0.15 if step_idx == 2 else 0.21),
		"cancel_sec": 0.34 if step_idx < 3 else 0.42,
		"visual_duration": 0.75 if step_idx == 1 else (0.66 if step_idx == 2 else 1.00),
	}
	return gu_d.get(key, fallback) as Dictionary


static func get_role_action_timing(sprite_id: String, anim_state: String, combo_idx: int = 1) -> Dictionary:
	_ensure_loaded()
	var sec_key: String = sprite_id if _cache.has(sprite_id) else "humanoid_default"
	var sec: Dictionary = _cache.get(sec_key, {}) as Dictionary
	if sec.has(anim_state) and sec[anim_state] is Dictionary:
		return sec[anim_state] as Dictionary
	if sprite_id == "gu_changqing" and (anim_state == "attack_1" or anim_state == "attack_2" or anim_state == "attack_3"):
		var stp: int = 2 if (anim_state == "attack_2" or combo_idx == 2) else (3 if (anim_state == "attack_3" or combo_idx >= 3) else 1)
		return get_gu_combo(stp)
	var hd: Dictionary = _cache.get("humanoid_default", {}) as Dictionary
	if hd.has(anim_state) and hd[anim_state] is Dictionary:
		return hd[anim_state] as Dictionary
	var h_idx: int = 2 if (anim_state == "attack_2" or anim_state == "skill_sweep" or combo_idx == 2) else (3 if (anim_state == "attack_3" or anim_state == "skill_ult" or combo_idx >= 3) else 1)
	return get_humanoid_attack(h_idx)


static func get_hit_delay_sec(sprite_id: String, anim_state: String, combo_idx: int = 1) -> float:
	var cfg: Dictionary = get_role_action_timing(sprite_id, anim_state, combo_idx)
	if cfg.has("hit_delay_sec"):
		return clampf(float(cfg["hit_delay_sec"]), 0.0, 0.30)
	var clen: float = float(cfg.get("clip_len", 0.72))
	var prate: float = maxf(0.25, float(cfg.get("play_rate", 1.15)))
	var hu: float = float(cfg.get("hit_u", 0.25))
	return clampf((clen * hu) / prate, 0.08, 0.24)


static func get_humanoid_attack(combo_idx: int) -> Dictionary:
	_ensure_loaded()
	var hd: Dictionary = _cache.get("humanoid_default", {}) as Dictionary
	var key: String = "attack_%d" % clampi(combo_idx, 1, 3)
	var fallback: Dictionary = {
		"start_t": 0.55 if combo_idx == 1 else (1.85 if combo_idx == 2 else 3.25),
		"end_t": 1.55 if combo_idx == 1 else (2.95 if combo_idx == 2 else 4.45),
		"play_rate": 1.18,
		"hit_u": 0.28,
		"hit_delay_sec": 0.16 if combo_idx == 1 else (0.18 if combo_idx == 2 else 0.20),
		"cancel_sec": 0.38 if combo_idx == 1 else (0.40 if combo_idx == 2 else 0.44),
		"visual_duration": 0.86 if combo_idx == 1 else (0.94 if combo_idx == 2 else 1.02),
	}
	return hd.get(key, fallback) as Dictionary


static func get_locomotion_speeds(sprite_id: String) -> Dictionary:
	_ensure_loaded()
	var sec_key: String = sprite_id if _cache.has(sprite_id) else "humanoid_default"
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
