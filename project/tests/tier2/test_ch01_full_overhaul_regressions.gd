extends "res://tests/e2e_harness.gd"
# @e2e_mode: headless
# @e2e_tier: 2
# @e2e_features: F1, F2, F6, F7, F15
## M1-M5 Chapter 01 Full Overhaul Regression Suite.
## Covers StatLedger skill scaling, pei_blaze_slash timing, swept fence collision & leash disengage,
## Boss HUD status badges & solo-Gu OT fix, Esc/Stele save entries & swapped keybinds,
## alchemy cancel refund, wipe anti-softlocks & replay reward guard, and save/state invariants.

func register_cases() -> void:
	add_case("T2-OVH-01", 2, "F1", "baseline", "M1 StatLedger skill scaling & Shen HoT duration ticks", "case_t2_ovh_01_skill_scaling_and_hot")
	add_case("T2-OVH-02", 2, "F6", "baseline", "M2 dedicated pei_blaze_slash timing & enemy hit_heavy clips", "case_t2_ovh_02_anim_clips_and_timing")
	add_case("T2-OVH-03", 2, "F1", "baseline", "M4 swept obstacle anti-tunneling & leash non-victory disengage", "case_t2_ovh_03_swept_collision_and_leash")
	add_case("T2-OVH-04", 2, "F2", "baseline", "M4 Boss HUD Mother Seal/Lockout badges & solo-Gu jade_safe threat", "case_t2_ovh_04_boss_hud_and_solo_threat")
	add_case("T2-OVH-05", 2, "F15", "baseline", "M5 Esc/Stele Cloud Scroll save access & InputRouter key-swap persistence", "case_t2_ovh_05_save_access_and_keyswap")
	add_case("T2-OVH-06", 2, "F15", "baseline", "M5 Alchemy mid-brew cancel 100% herb refund", "case_t2_ovh_06_alchemy_cancel_refund")
	add_case("T2-OVH-07", 2, "F7", "baseline", "M5 enc_temple_wolves & enc_rogue_ambush wipe anti-softlock + replay reward guard", "case_t2_ovh_07_wipe_antisoftlock_and_replay")
	add_case("T2-OVH-08", 2, "F15", "baseline", "M5 Save exact pos, .bak-only recovery, epilogue mode lock, realm downgrade & pill guard", "case_t2_ovh_08_state_and_save_invariants")


func _collect_button_texts(root_node: Node) -> Array[String]:
	var out: Array[String] = []
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Button:
			out.append((cur as Button).text)
		for ch: Node in cur.get_children():
			stack.append(ch)
	return out


func case_t2_ovh_01_skill_scaling_and_hot() -> void:
	CampaignState.read_dialogues["dlg_ch01_opening_rain"] = true
	CampaignState.recruit_companion("shen_qinghe", 2)
	var world: QinglanWorld = spawn_qinglan_world("qinglan_pass", "from_town") as QinglanWorld
	await step_frames(2)
	var ctrl: RtwpCombatController = world._combat_ctrl
	var gu: BattleActor = ctrl.party_actors["gu_changqing"] as BattleActor
	var enemy: BattleActor = ctrl.spawn_enemy_unit("wood_golem", gu.position + Vector2(95.0, 0.0), "enc_ovh_scale")
	enemy.max_hp = 5000
	enemy.hp = 5000
	var eu: Dictionary = ctrl.unit_states[enemy.actor_id] as Dictionary
	eu["max_hp"] = 5000
	eu["hp"] = 5000
	ctrl.engage_enemy_group("enc_ovh_scale", "gu_changqing", false)
	ctrl.set_locked_enemy(enemy.actor_id, false)

	var gu_m: Dictionary = CampaignState.party_members["gu_changqing"] as Dictionary
	var base_sheet: Dictionary = (gu_m.get("sheet", {}) as Dictionary).duplicate(true)
	base_sheet["crit_pct"] = 0.0
	base_sheet["phys_power"] = 14.0
	gu_m["sheet"] = base_sheet
	var gu_u: Dictionary = ctrl.unit_states["gu_changqing"] as Dictionary
	gu_u["sheet"] = base_sheet
	gu_u["gcd_timer"] = 0.0
	gu_u["auto_timer"] = 99.0
	var hp_before_low: int = enemy.hp
	ctrl._try_execute_party_skill("gu_changqing", "sk_gu_qingming_qi", enemy.actor_id, false)
	step_until_pending_hits_resolved(ctrl, QinglanWorld.ZONE_BOUNDS)
	var dmg_low: int = hp_before_low - enemy.hp

	# Boost Gu's phys_power by +60 and cast again -> damage must increase strictly!
	var high_sheet: Dictionary = base_sheet.duplicate(true)
	high_sheet["phys_power"] = 74.0
	gu_m["sheet"] = high_sheet
	gu_u["sheet"] = high_sheet
	gu_u["gcd_timer"] = 0.0
	gu_u["auto_timer"] = 99.0
	(gu_u.get("cooldowns", {}) as Dictionary).clear()
	var hp_before_high: int = enemy.hp
	ctrl._try_execute_party_skill("gu_changqing", "sk_gu_qingming_qi", enemy.actor_id, false)
	step_until_pending_hits_resolved(ctrl, QinglanWorld.ZONE_BOUNDS)
	var dmg_high: int = hp_before_high - enemy.hp
	assert_gt(float(dmg_low), 0.0, "Base skill dealt positive damage")
	assert_gt(float(dmg_high), float(dmg_low), "M1 skill damage scales up monotonically with StatLedger phys_power")

	# Verify Shen HoT ticks over time after casting sk_shen_rejuvenate on Gu
	ctrl.set_assist_companion_mode(false)
	gu.hp = maxi(1, int(floor(float(gu.max_hp) * 0.35)))
	var hp_before_heal: int = gu.hp
	var shen_u: Dictionary = ctrl.unit_states["shen_qinghe"] as Dictionary
	shen_u["gcd_timer"] = 0.0
	(shen_u.get("cooldowns", {}) as Dictionary).clear()
	ctrl._try_execute_party_skill("shen_qinghe", "sk_shen_rejuvenate", "gu_changqing", false)
	step_until_pending_hits_resolved(ctrl, QinglanWorld.ZONE_BOUNDS)
	var hp_after_direct: int = gu.hp
	assert_gt(float(hp_after_direct), float(hp_before_heal), "sk_shen_rejuvenate restores direct HP")
	# Keep Gu below max_hp and neutralize enemy auto-attacks so HoT ticks are cleanly observable
	gu.hp = mini(gu.hp, gu.max_hp - 40)
	eu["auto_timer"] = 99.0
	eu["cast_gap_timer"] = 99.0
	var hp_pre_hot: int = gu.hp
	for _i: int in range(25):
		ctrl.step_world_and_combat(0.10, QinglanWorld.ZONE_BOUNDS)
	assert_gt(float(gu.hp), float(hp_pre_hot), "sk_shen_rejuvenate HoT ticks restore additional HP over time")


func case_t2_ovh_02_anim_clips_and_timing() -> void:
	AnimClipTiming.reset_fallback_telemetry()
	var t_pei: Dictionary = AnimClipTiming.get_role_action_timing("pei_zhao", "pei_blaze_slash")
	var t_rogue: Dictionary = AnimClipTiming.get_role_action_timing("enemy_rogue_cultivator", "hit_heavy")
	var t_shaman: Dictionary = AnimClipTiming.get_role_action_timing("enemy_miasma_shaman", "hit_heavy")
	var t_golem: Dictionary = AnimClipTiming.get_role_action_timing("enemy_wood_golem", "hit_heavy")
	assert_eq(AnimClipTiming.fallback_count, 0, "All M2 dedicated clips registered with zero fallback")
	assert_eq(str(t_pei.get("clip", "")), "pei/pei_blaze_slash", "Pei blaze slash uses dedicated pei/pei_blaze_slash")
	assert_eq(str(t_rogue.get("clip", "")), "enemy/rogue_hit_heavy", "Rogue uses dedicated enemy/rogue_hit_heavy")
	assert_eq(str(t_shaman.get("clip", "")), "enemy/shaman_hit_heavy", "Shaman uses dedicated enemy/shaman_hit_heavy")
	assert_eq(str(t_golem.get("clip", "")), "enemy/golem_hit_heavy", "Golem uses dedicated enemy/golem_hit_heavy")


func case_t2_ovh_03_swept_collision_and_leash() -> void:
	CampaignState.read_dialogues["dlg_ch01_opening_rain"] = true
	var world: QinglanWorld = spawn_qinglan_world("tingyu_town", "stele_tingyu_gate") as QinglanWorld
	await step_frames(2)
	var ctrl: RtwpCombatController = world._combat_ctrl

	# Place a clean tight fence wall of circles (step=10, radius=18) at x=900, y=500..700
	ctrl.obstacle_circles.clear()
	for yi: int in range(500, 701, 10):
		ctrl.obstacle_circles.append({"pos": Vector2(900.0, float(yi)), "radius": 18.0})
	var start_pt: Vector2 = Vector2(855.0, 600.0)
	var across_pt: Vector2 = Vector2(955.0, 600.0)
	var resolved: Vector2 = ctrl._resolve_move_collision(start_pt, across_pt, QinglanWorld.ZONE_BOUNDS)
	assert_lt(resolved.x, 895.0, "Swept collision blocks high-speed tunneling through fence line")

	# Verify leash reset ends combat cleanly WITHOUT victory or Sword Box progression
	CampaignState.add_item("item_burnt_pill", 1, true)
	assert_true(CampaignState.start_sword_box_purify("item_burnt_pill"), "Loaded burnt pill into Sword Box")
	var rem_before: int = int(CampaignState.sword_box_slot.get("battles_remaining", 3))

	var gu: BattleActor = ctrl.party_actors["gu_changqing"] as BattleActor
	gu.position = Vector2(400.0, 600.0)
	var wolf: BattleActor = ctrl.spawn_enemy_unit("rot_wolf", Vector2(520.0, 600.0), "enc_ovh_leash")
	ctrl.engage_enemy_group("enc_ovh_leash", "gu_changqing", false)
	assert_true(ctrl.in_combat, "Entered combat with wolf")
	# Move Gu & wolf far past leash radius (620px)
	gu.position = Vector2(1400.0, 600.0)
	wolf.position = Vector2(1280.0, 600.0)
	ctrl.step_world_and_combat(0.05, QinglanWorld.ZONE_BOUNDS)
	assert_false(ctrl.in_combat, "Leash disengage exits combat cleanly")
	assert_false(CampaignState.cleared_encounters.has("enc_ovh_leash"), "Leash disengage does NOT mark encounter cleared")
	assert_eq(int(CampaignState.sword_box_slot.get("battles_remaining", 0)), rem_before, "Leash disengage does NOT advance Sword Box")


func case_t2_ovh_04_boss_hud_and_solo_threat() -> void:
	# 1. Solo Gu threat should stay jade_safe (never permanent red OT border with 1 alive ally)
	var threat_res: Dictionary = RtwpSimStep.update_threat_and_pick_target(
		{"gu_changqing": 120.0},
		"gu_changqing",
		"",
		0.0,
		[{"id": "gu_changqing", "alive": true}],
		"gu_changqing"
	)
	assert_eq(str(threat_res.get("nameplate_state", "")), "jade_safe", "Solo Gu remains jade_safe instead of red OT")

	# 2. Boss HUD plaque shows Mother Seal & Lockout badges
	CampaignState.read_dialogues["dlg_ch01_opening_rain"] = true
	var world: QinglanWorld = spawn_qinglan_world("cangmu_cave", "stele_wolf_altar") as QinglanWorld
	await step_frames(2)
	var ctrl: RtwpCombatController = world._combat_ctrl
	var boss: BattleActor = null
	for ea: BattleActor in ctrl.enemy_actors:
		if ea.is_boss:
			boss = ea
			break
	assert_not_null(boss, "Found Boss in cangmu_cave")
	ctrl.engage_enemy_group("enc_boss_wolf_king", "gu_changqing", false)
	boss.mother_seal_element = "wood"
	boss.mother_seal_timer = 6.5
	boss.lockout_timer = 3.2
	world._hud._process(0.1)
	assert_true(world._hud._boss_status_row.visible, "Boss HUD status badge row visible with active seal/lockout")
	var badge_texts: Array[String] = []
	for ch: Node in world._hud._boss_status_row.get_children():
		for sub: Node in ch.get_children():
			if sub is Label:
				badge_texts.append((sub as Label).text)
	var joined: String = " | ".join(badge_texts)
	assert_true(joined.contains("母印"), "Boss HUD displays Mother Seal badge")
	assert_true(joined.contains("破功封脉"), "Boss HUD displays Lockout badge")


func case_t2_ovh_05_save_access_and_keyswap() -> void:
	CampaignState.read_dialogues["dlg_ch01_opening_rain"] = true
	var world: QinglanWorld = spawn_qinglan_world("tingyu_town", "stele_tingyu_gate") as QinglanWorld
	await step_frames(2)

	# 1. Settings modal (Esc) exposes Cloud Scroll Save/Load entry
	world._modals.open_settings_modal()
	var set_btns: Array[String] = _collect_button_texts(world._modals)
	var has_set_save: bool = false
	for bt: String in set_btns:
		if bt.contains("云笈道卷"):
			has_set_save = true
			break
	assert_true(has_set_save, "Esc Settings modal includes Cloud Scroll Save/Load entry")
	world._modals.close_modal()

	# 2. Stele modal exposes Cloud Scroll Save/Load entry
	world._modals.open_stele_modal("stele_tingyu_gate", "听雨镇北驿")
	var stele_btns: Array[String] = _collect_button_texts(world._modals)
	var has_stele_save: bool = false
	for bt2: String in stele_btns:
		if bt2.contains("云笈道卷"):
			has_stele_save = true
			break
	assert_true(has_stele_save, "Stele modal includes Cloud Scroll Save/Load entry")
	world._modals.close_modal()

	# 3. InputRouter swapped keybind pair (Q <-> E) persists cleanly across export/import, and reserved keys rejected
	assert_eq(InputRouter.check_key_conflict("skill_q", KEY_ESCAPE), "RESERVED_SYSTEM_KEY", "KEY_ESCAPE reserved")
	assert_eq(InputRouter.check_key_conflict("skill_q", KEY_F1), "RESERVED_SYSTEM_KEY", "KEY_F1 reserved")
	var swapped: Dictionary = InputRouter.export_keybinds_dict()
	swapped["skill_q"] = KEY_E
	swapped["skill_e"] = KEY_Q
	InputRouter.import_keybinds_dict(swapped)
	assert_eq(int(InputRouter.keybinds.get("skill_q", 0)), KEY_E, "Swapped skill_q=KEY_E preserved on import")
	assert_eq(int(InputRouter.keybinds.get("skill_e", 0)), KEY_Q, "Swapped skill_e=KEY_Q preserved on import")
	InputRouter.reset_default_keybinds()


func case_t2_ovh_06_alchemy_cancel_refund() -> void:
	CampaignState.read_dialogues["dlg_ch01_opening_rain"] = true
	CampaignState.add_item("item_qingmu_leaf", 3, true)
	CampaignState.add_item("item_ningqi_herb", 3, true)
	var leaf_before: int = CampaignState.get_item_count("item_qingmu_leaf")
	var herb_before: int = CampaignState.get_item_count("item_ningqi_herb")

	var modals: WorldModals = WorldModals.new()
	mount_node(modals)
	await step_frames(2)
	modals._start_15s_fire_minigame("recipe_huichun_powder")
	assert_true(modals._brew_running, "Brew minigame started")
	assert_lt(CampaignState.get_item_count("item_qingmu_leaf") + CampaignState.get_item_count("item_ningqi_herb"), leaf_before + herb_before, "Ingredients deducted on brew start")

	modals.close_modal()
	assert_eq(CampaignState.get_item_count("item_qingmu_leaf"), leaf_before, "Cancelled brew refunded 100% item_qingmu_leaf")
	assert_eq(CampaignState.get_item_count("item_ningqi_herb"), herb_before, "Cancelled brew refunded 100% item_ningqi_herb")


func case_t2_ovh_07_wipe_antisoftlock_and_replay() -> void:
	CampaignState.read_dialogues["dlg_ch01_opening_rain"] = true
	# Simulate post-wipe state for BOTH enc_temple_wolves and enc_rogue_ambush:
	# Dialogues already read / met_pei_zhao already true, yet encounters NOT cleared!
	CampaignState.world_flags["met_pei_zhao"] = true
	CampaignState.world_flags["peddler_gem_bought"] = true
	CampaignState.read_dialogues["dlg_ch01_temple_clash"] = true
	CampaignState.read_dialogues["dlg_ch01_rogue_ambush"] = true
	CampaignState.cleared_encounters.erase("enc_temple_wolves")
	CampaignState.world_flags.erase("rogue_ambush_cleared")

	var world: QinglanWorld = spawn_qinglan_world("qinglan_pass", "stele_temple_courtyard") as QinglanWorld
	await step_frames(2)
	var ctrl: RtwpCombatController = world._combat_ctrl

	# 1. temple_event_trigger still exists and approaching temple respawns enc_temple_wolves!
	var gu: BattleActor = ctrl.party_actors["gu_changqing"] as BattleActor
	gu.position = Vector2(1890.0, 640.0)
	world._check_dynamic_zone_triggers()
	assert_true(world._has_living_enemy_group("enc_temple_wolves"), "Returning after wipe respawns enc_temple_wolves (no main quest softlock)")

	# Clear combat and verify enc_rogue_ambush also respawns on return after wipe!
	ctrl.enemy_actors.clear()
	ctrl.in_combat = false
	NotifyHub.set_combat_active(false)
	gu.position = Vector2(1120.0, 820.0)
	world._check_dynamic_zone_triggers()
	assert_true(world._has_living_enemy_group("enc_rogue_ambush"), "Returning after wipe respawns enc_rogue_ambush (no side quest softlock)")

	# 2. Replaying an already-read night-talk grants ZERO duplicate bond or items
	ctrl.enemy_actors.clear()
	ctrl.in_combat = false
	NotifyHub.set_combat_active(false)
	CampaignState.read_dialogues["dlg_night_talk_1"] = true
	var bond_before: int = int(CampaignState.companion_bonds.get("shen_qinghe", 1))
	world._narrative.start_dialogue("dlg_night_talk_1", true)
	assert_true(world._narrative._is_replay_dialogue, "force_replay on read dialogue sets _is_replay_dialogue=true")
	world._narrative._finish_current_dialogue()
	assert_eq(int(CampaignState.companion_bonds.get("shen_qinghe", 1)), bond_before, "Replaying night talk grants 0 duplicate bond")


func case_t2_ovh_08_state_and_save_invariants() -> void:
	CampaignState.sandbox_mode = false

	# 1. Realm downgrade blocked, same-realm grade update allowed
	CampaignState.advance_member_realm("gu_changqing", "qi_refining_2", "flawless")
	var free_before_dg: int = int((CampaignState.party_members["gu_changqing"] as Dictionary).get("free_potential", 0))
	CampaignState.advance_member_realm("gu_changqing", "mortal", "cracked")
	assert_eq(str((CampaignState.party_members["gu_changqing"] as Dictionary).get("realm_id", "")), "qi_refining_2", "advance_member_realm blocks downgrade")
	assert_eq(int((CampaignState.party_members["gu_changqing"] as Dictionary).get("free_potential", 0)), free_before_dg, "Blocked downgrade grants 0 potential")

	# 2. Full-HP OOC instant_pill guard does not waste pill
	CampaignState.recalculate_all_party_stats(true)
	var pills_before: int = CampaignState.get_item_count("item_huichun_powder")
	var ooc_res: Dictionary = CampaignState.use_out_of_combat_item("item_huichun_powder")
	assert_false(bool(ooc_res.get("ok", true)), "instant_pill refused when full party at 100% HP and 0 bruise")
	assert_eq(CampaignState.get_item_count("item_huichun_powder"), pills_before, "Pill count preserved when refused at full HP")

	# 3. Unequip returns non-treasure item to inventory and blocks treasure unequip
	CampaignState.add_item("eq_pendant_poxue", 1, true)
	assert_true(CampaignState.equip_item_on_member("gu_changqing", "eq_pendant_poxue"), "Equipped pendant")
	assert_true(CampaignState.unequip_item_on_member("gu_changqing", "pendant"), "Unequipped pendant cleanly")
	assert_ge(CampaignState.get_item_count("eq_pendant_poxue"), 1, "Unequipped pendant returned to inventory")
	assert_false(CampaignState.unequip_item_on_member("gu_changqing", "treasure"), "Signature treasure slot cannot be unequipped")

	# 4. Missing base .json with healthy .bak reports corrupted + has_backup=true and allows backup load
	CampaignState.saved_player_pos = Vector2(777.0, 555.0)
	assert_true(bool(SaveManager.save_manual_slot(19).get("ok", false)), "Initial write slot_19")
	CampaignState.spirit_stones = 999
	assert_true(bool(SaveManager.save_manual_slot(19).get("ok", false)), "Second write slot_19 creates healthy .bak")
	var base_abs: String = ProjectSettings.globalize_path("user://saves/slot_19.json")
	DirAccess.remove_absolute(base_abs)
	var info: Dictionary = SaveManager.inspect_slot("slot_19", false)
	assert_eq(str(info.get("status", "")), "corrupted", "Missing base with healthy .bak reports corrupted instead of empty")
	assert_true(bool(info.get("has_backup", false)), "Missing base with healthy .bak reports has_backup=true")
	var bak_load: Dictionary = SaveManager.load_slot("slot_19", true)
	assert_true(bool(bak_load.get("ok", false)), "Loaded healthy .bak cleanly")
	assert_true(CampaignState.pending_load_use_saved_pos, "deserialize_payload arms pending_load_use_saved_pos=true")

	# 5. Epilogue modal stays in MODE_MODAL_MENU after NarrativeStage closes
	CampaignState.read_dialogues["dlg_ch01_opening_rain"] = true
	var world: QinglanWorld = spawn_qinglan_world("cangmu_cave", "stele_wolf_altar") as QinglanWorld
	await step_frames(2)
	world._narrative.start_dialogue("dlg_ch01_marrow_choice", true)
	world._narrative._finish_current_dialogue([{"type": "show_chapter_complete_scroll"}])
	assert_true(world._modals.visible, "Chapter complete modal opened after epilogue dialogue")
	assert_eq(InputRouter.current_mode, InputRouter.MODE_MODAL_MENU, "InputRouter remains MODE_MODAL_MENU for epilogue modal (not clobbered by _close_stage)")
	world._modals.close_modal()
	CampaignState.sandbox_mode = true
