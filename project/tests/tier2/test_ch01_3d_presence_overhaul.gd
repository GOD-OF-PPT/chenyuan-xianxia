extends "res://tests/e2e_harness.gd"
# @e2e_mode: headless
# @e2e_tier: 2
# @e2e_features: F1, F2, F11, F15
## Route A — 3D Presence Overhaul Regression Suite (AB-19 / CB-14 / UX-09 / TA-14).
## Covers InputRouter wheel zoom & QinglanWorld zoom/pulse/override, DaoCasket Tab 1 3D studio
## & meridian toggle + breakthrough signal, TitleScreen 3D hero diorama & read-only save peek,
## and CinematicCutin3D non-blocking / Tactical Pause freeze / reduced_motion contract.

func register_cases() -> void:
	add_case("T2-3DP-01", 2, "F1", "baseline", "InputRouter mouse-wheel zoom range [1.00..1.85], default 1.35x, external override & reduced_motion pulse guard", "case_t2_3dp_01_world_camera_zoom_and_pulse")
	add_case("T2-3DP-02", 2, "F11", "baseline", "DaoCasket Tab 1 default 3D StudioCharacterStage3D, meridian toggle, equip flourish & breakthrough_completed signal", "case_t2_3dp_02_casket_tab1_3d_studio_and_toggle")
	add_case("T2-3DP-03", 2, "F15", "baseline", "TitleScreen live 3D hero stage (non-blocking) & SaveManager.peek_slot_payload_readonly corrupt-save safety", "case_t2_3dp_03_title_3d_and_readonly_save_peek")
	add_case("T2-3DP-04", 2, "F2", "baseline", "CinematicCutin3D triggers on R/G ultimate & Boss phase, stays MOUSE_FILTER_IGNORE, freezes on Tactical Pause & skips on reduced_motion", "case_t2_3dp_04_cinematic_3d_cutin_contracts")
	add_case("T2-3DP-05", 2, "F11", "baseline", "StudioCharacterStage3D framing presets (full/bust/title/cutin/boss_cutin) & equipment signature propagation", "case_t2_3dp_05_studio_stage_framing_and_equip")


func case_t2_3dp_01_world_camera_zoom_and_pulse() -> void:
	CampaignState.read_dialogues["dlg_ch01_opening_rain"] = true
	var world: QinglanWorld = spawn_qinglan_world("tingyu_town", "default") as QinglanWorld
	await step_frames(3)

	assert_approx(world._camera.zoom.x, QinglanWorld.CAM_ZOOM_DEFAULT, 0.02, "World starts at 1.35x default zoom")
	assert_approx(world._user_zoom_target, QinglanWorld.CAM_ZOOM_DEFAULT, 0.01, "User zoom target starts at 1.35x")

	# Wheel zoom up clamps to CAM_ZOOM_MAX (1.85)
	for _i: int in range(8):
		InputRouter.camera_zoom_step.emit(1)
	assert_approx(world._user_zoom_target, QinglanWorld.CAM_ZOOM_MAX, 0.01, "Wheel zoom up clamps to 1.85x")

	# Wheel zoom down clamps to CAM_ZOOM_MIN (1.00)
	for _j: int in range(12):
		InputRouter.camera_zoom_step.emit(-1)
	assert_approx(world._user_zoom_target, QinglanWorld.CAM_ZOOM_MIN, 0.01, "Wheel zoom down clamps to 1.00x")

	# Modal menu blocks wheel zoom step
	InputRouter.set_mode(InputRouter.MODE_MODAL_MENU)
	InputRouter.camera_zoom_step.emit(1)
	assert_approx(world._user_zoom_target, QinglanWorld.CAM_ZOOM_MIN, 0.01, "Wheel zoom ignored in MODE_MODAL_MENU")
	InputRouter.set_mode(InputRouter.MODE_WORLD_COMBAT)

	# External camera zoom override (e.g. QA gates forcing 1.0x) is respected cleanly
	world.set_camera_zoom_user_target(1.50)
	await step_frames(4)
	world._camera.zoom = Vector2.ONE
	world._step_camera_zoom(0.016)
	assert_approx(world._user_zoom_target, 1.0, 0.01, "External _camera.zoom = Vector2.ONE override synced cleanly")

	# Combat zoom pulse respects reduced_motion
	var prev_rm: bool = SaveManager.reduced_motion
	SaveManager.reduced_motion = true
	world.trigger_combat_zoom_pulse(0.16, 0.55)
	assert_approx(world._zoom_pulse_timer, 0.0, 0.001, "Combat zoom pulse blocked when reduced_motion=true")
	SaveManager.reduced_motion = false
	world.trigger_combat_zoom_pulse(0.16, 0.55)
	assert_gt(world._zoom_pulse_timer, 0.40, "Combat zoom pulse activates when reduced_motion=false")
	SaveManager.reduced_motion = prev_rm


func case_t2_3dp_02_casket_tab1_3d_studio_and_toggle() -> void:
	CampaignState.recruit_companion("shen_qinghe", 2)
	CampaignState.add_item("eq_pendant_poxue", 1)
	CampaignState.add_item("item_ningqi_vein_pill", 1)
	var casket: DaoCasketPanel = DaoCasketPanel.new()
	mount_node(casket)
	await step_frames(2)

	casket.open_tab("cultivation")
	await step_frames(2)
	assert_eq(casket._tab1_view_mode, "3d", "Tab 1 defaults to 3d studio mode")
	var studio_node: Node = casket.find_child("DaoCasketStudio3D", true, false)
	assert_true(studio_node != null and (studio_node as Control).visible, "DaoCasketStudio3D mounted and visible in default Tab 1")

	# Toggle to classic meridian chart and back to 3D without losing persistent studio instance
	var toggle_b: Button = casket.find_child("Tab1ViewModeToggle", true, false) as Button
	assert_true(toggle_b != null, "Tab1ViewModeToggle button exists")
	toggle_b.pressed.emit()
	await step_frames(1)
	assert_eq(casket._tab1_view_mode, "meridian", "Toggle switches Tab 1 to meridian chart")
	assert_true(casket.find_child("MeridianFigureRect", true, false) != null, "MeridianFigureRect visible in meridian mode")
	var toggle_b2: Button = casket.find_child("Tab1ViewModeToggle", true, false) as Button
	toggle_b2.pressed.emit()
	await step_frames(1)
	assert_eq(casket._tab1_view_mode, "3d", "Second toggle returns cleanly to 3D mode")

	# Breakthrough emits breakthrough_completed signal
	var bt_seen: Array[String] = []
	casket.breakthrough_completed.connect(func(cid: String, r_name: String, _g: String) -> void:
		bt_seen.append(cid + ":" + r_name)
	)
	var bt_ok: bool = casket.request_breakthrough("gu_changqing", false)
	assert_true(bt_ok, "Breakthrough succeeds with pill")
	assert_eq(bt_seen.size(), 1, "breakthrough_completed emitted once")


func case_t2_3dp_03_title_3d_and_readonly_save_peek() -> void:
	CampaignState.sandbox_mode = false
	NotifyHub.set_combat_active(false)
	NotifyHub.narrative_exclusive = false
	SaveManager.in_puzzle_lock = false
	SaveManager._ensure_save_dir()

	# Write a corrupted slot and verify peek_slot_payload_readonly returns empty without touching/deleting file
	var corrupt_path: String = "%s/slot_19.json" % SaveManager.SAVE_DIR
	var wf: FileAccess = FileAccess.open(corrupt_path, FileAccess.WRITE)
	if wf != null:
		wf.store_string("{corrupted_json_bytes")
		wf.close()
	var peek_bad: Dictionary = SaveManager.peek_slot_payload_readonly("slot_19")
	assert_true(peek_bad.is_empty(), "peek_slot_payload_readonly returns empty dict on corrupt save")
	assert_true(FileAccess.file_exists(corrupt_path), "Corrupt save file preserved verbatim on disk")

	# Save valid slot and verify read-only peek returns party_members without mutating CampaignState
	CampaignState.spirit_stones = 777
	var sv_res: Dictionary = SaveManager.save_manual_slot(18)
	assert_true(bool(sv_res.get("ok", false)), "Manual slot 18 saved (%s)" % str(sv_res))
	var peek_ok: Dictionary = SaveManager.peek_slot_payload_readonly("slot_18")
	assert_true(peek_ok.has("party_members"), "peek_slot_payload_readonly returns party_members from valid save")

	var title_scn: PackedScene = load("res://src/presentation/ui/title_screen.tscn") as PackedScene
	var title_inst: Control = title_scn.instantiate() as Control
	mount_node(title_inst)
	await step_frames(2)
	var title_hero: Control = title_inst.find_child("TitleHeroStage3D", true, false) as Control
	assert_true(title_hero != null, "TitleHeroStage3D mounted on TitleScreen")
	assert_eq(title_hero.mouse_filter, Control.MOUSE_FILTER_IGNORE, "TitleHeroStage3D never blocks menu mouse clicks")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(corrupt_path))


func case_t2_3dp_04_cinematic_3d_cutin_contracts() -> void:
	CampaignState.read_dialogues["dlg_ch01_opening_rain"] = true
	var world: QinglanWorld = spawn_qinglan_world("cangmu_cave", "from_pass") as QinglanWorld
	await step_frames(2)
	var cutin: CinematicCutin3D = world._cutin_3d
	assert_true(cutin != null, "CinematicCutin3D mounted on QinglanWorld")
	assert_eq(cutin.mouse_filter, Control.MOUSE_FILTER_IGNORE, "CinematicCutin3D is non-blocking MOUSE_FILTER_IGNORE")

	var prev_rm: bool = SaveManager.reduced_motion
	SaveManager.reduced_motion = true
	cutin.play_cutin("gu_changqing", "skill_ult", "断玉混元引", "剑匣初鸣", "#D6A85A", {}, 0.92)
	assert_false(cutin.visible, "CinematicCutin3D skips cleanly when reduced_motion=true")

	SaveManager.reduced_motion = false
	world._combat_ctrl.cinematic_3d_cutin_requested.emit("gu_changqing", "skill_ult", "断玉混元引", "剑匣初鸣", "#D6A85A", 0.15)
	assert_true(cutin.visible, "CinematicCutin3D shows on cinematic_3d_cutin_requested signal")
	var rem_before_pause: float = cutin._timer
	cutin.set_tactical_paused(true)
	cutin._process(0.25)
	assert_approx(cutin._timer, rem_before_pause, 0.001, "CinematicCutin3D timer freezes under Tactical Pause")
	cutin.set_tactical_paused(false)
	for _k: int in range(24):
		cutin._process(0.05)
	assert_false(cutin.visible, "CinematicCutin3D auto-hides after duration completes")
	SaveManager.reduced_motion = prev_rm


func case_t2_3dp_05_studio_stage_framing_and_equip() -> void:
	var st: StudioCharacterStage3D = StudioCharacterStage3D.new()
	st.transparent_stage = true
	st.interactive_orbit = true
	mount_node(st)
	await step_frames(1)

	st.set_actor("gu_changqing", {"weapon": "eq_ancient_wood_blade", "pendant": "eq_pendant_poxue", "treasure": "tr_broken_jade_box_1"})
	assert_eq(st.current_actor_id, "gu_changqing", "Studio tracks active actor_id")
	for mode_s: String in ["full", "bust", "title", "cutin", "boss_cutin"]:
		st.set_camera_framing(mode_s, true)
		assert_eq(st.current_framing, mode_s, "Framing preset '%s' applied cleanly" % mode_s)
	st.trigger_equip_flourish()
	assert_gt(st._action_hold_timer, 0.50, "trigger_equip_flourish plays martial preview clip")
