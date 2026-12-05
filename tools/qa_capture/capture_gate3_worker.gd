extends RefCounted


func _grab_clean_1080p(tree: SceneTree) -> Image:
	RenderingServer.render_loop_enabled = true
	var pulse_layer: CanvasLayer = CanvasLayer.new()
	pulse_layer.layer = 120
	var pulse_dot: ColorRect = ColorRect.new()
	pulse_dot.size = Vector2(1.0, 1.0)
	pulse_dot.position = Vector2(0.0, 1079.0)
	pulse_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pulse_dot.color = Color(0.0, 0.0, 0.0, 0.008)
	pulse_layer.add_child(pulse_dot)
	tree.root.add_child(pulse_layer)
	for i: int in range(2):
		pulse_dot.color.a = 0.008 if (i % 2 == 0) else 0.012
		await tree.process_frame
	await RenderingServer.frame_post_draw
	var img: Image = tree.root.get_texture().get_image()
	pulse_layer.queue_free()
	RenderingServer.render_loop_enabled = false
	return img


func run_capture(tree: SceneTree, out_dir: String) -> void:
	RenderingServer.render_loop_enabled = false
	CampaignState.start_new_campaign("cultivation")
	CampaignState.sandbox_mode = true
	SaveManager.reduced_motion = false
	CampaignState.read_dialogues["dlg_ch01_opening_rain"] = true
	CampaignState.world_flags["met_shen_qinghe"] = true
	CampaignState.world_flags["yaolu_spy_resolved"] = true
	CampaignState.recruit_companion("shen_qinghe", 2)

	var packed: PackedScene = load("res://src/presentation/world/qinglan_world.tscn") as PackedScene
	var world: QinglanWorld = packed.instantiate() as QinglanWorld
	tree.root.add_child(world)
	world.load_zone("tingyu_town", "town_south_entry", false)
	for _i: int in range(3):
		await tree.process_frame

	world.set_physics_process(false)
	if world._narrative != null:
		world._narrative.visible = false
	if world._alt_nameplate_overlay != null:
		world._alt_nameplate_overlay.visible = false
	if world._env_ground_fx_overlay != null:
		world._env_ground_fx_overlay.visible = false

	var ctrl: RtwpCombatController = world._combat_ctrl
	ctrl.set_assist_companion_mode(false)
	var gu: BattleActor = ctrl.get_controlled_actor()
	if gu != null:
		gu.position = Vector2(1012.0, 824.0)
		gu.facing_dir = Vector2(0.42, 0.91).normalized()
		gu.has_move_waypoint = false
	if ctrl.party_actors.has("shen_qinghe"):
		var shen: BattleActor = ctrl.party_actors["shen_qinghe"] as BattleActor
		if shen != null:
			shen.is_assist_standby = false
			shen.visible = true
			shen.position = Vector2(1090.0, 818.0)
			shen.facing_dir = Vector2(-0.44, 0.90).normalized()
			shen.has_move_waypoint = false
	for npc: BattleActor in world._npc_actors:
		if is_instance_valid(npc) and npc.position.distance_to(Vector2(1055.0, 805.0)) < 180.0:
			npc.position += Vector2(-220.0, -90.0)

	world._camera.position_smoothing_enabled = false
	world._camera.zoom = Vector2.ONE
	world._camera.position = Vector2(1140.0, 825.0)
	world._camera.reset_smoothing()
	if world._stage_3d != null:
		world._stage_3d.sync_camera_2d(Vector2(1140.0, 825.0), Vector2.ONE)
		for cid_v: Variant in ctrl.party_actors.keys():
			var pa: BattleActor = ctrl.party_actors[cid_v] as BattleActor
			if pa != null:
				world._stage_3d.sync_actor_state_3d(pa, 0.0, 1, 0.0, 1.0, 0)

	var img_town: Image = await _grab_clean_1080p(tree)
	img_town.save_png(out_dir.path_join("live_town.png"))

	# Shot 2: Cangmu Cave Boss Arena
	CampaignState.cleared_encounters["enc_cave_pack_1"] = true
	CampaignState.cleared_encounters["enc_cave_golem"] = true
	CampaignState.world_flags["wolf_king_defeated"] = true
	CampaignState.recruit_companion("pei_zhao", 2)
	CampaignState.contract_spirit_pet("pet_fire_fox")
	CampaignState.unlock_formation("dizai", true)
	world.load_zone("cangmu_cave", "stele_wolf_altar", false)
	for _i3: int in range(3):
		await tree.process_frame

	world.set_physics_process(false)
	if world._env_ground_fx_overlay != null:
		world._env_ground_fx_overlay.visible = false
	ctrl.obstacle_circles.clear()
	ctrl.set_assist_companion_mode(false)
	var gu2: BattleActor = ctrl.party_actors["gu_changqing"] as BattleActor
	var pei2: BattleActor = ctrl.party_actors["pei_zhao"] as BattleActor
	var shen2: BattleActor = ctrl.party_actors["shen_qinghe"] as BattleActor
	if gu2 != null:
		gu2.is_assist_standby = false
		gu2.visible = true
		gu2.position = Vector2(1852.0, 522.0)
		gu2.facing_dir = Vector2(0.90, 0.42).normalized()
		gu2.has_move_waypoint = false
	if pei2 != null:
		pei2.is_assist_standby = false
		pei2.visible = true
		pei2.position = Vector2(1855.0, 628.0)
		pei2.facing_dir = Vector2(0.88, -0.26).normalized()
		pei2.has_move_waypoint = false
	if shen2 != null:
		shen2.is_assist_standby = false
		shen2.visible = true
		shen2.position = Vector2(1755.0, 566.0)
		shen2.facing_dir = Vector2(0.94, 0.12).normalized()
		shen2.has_move_waypoint = false
	if ctrl.pet_actor != null:
		ctrl.pet_actor.position = Vector2(1795.0, 468.0)
		ctrl.pet_actor.facing_dir = Vector2(0.92, 0.22).normalized()

	var boss: BattleActor = ctrl.spawn_enemy_unit("boss_mist_wolf_king", Vector2(2168.0, 520.0), "enc_qa_boss")
	var eu_b: Dictionary = ctrl.unit_states[boss.actor_id] as Dictionary
	ctrl.engage_enemy_group("enc_qa_boss", "pei_zhao", false)
	ctrl.set_assist_companion_mode(false)
	ctrl.set_locked_enemy(boss.actor_id, true)
	eu_b["phase"] = 2
	eu_b["hp"] = 3120
	boss.hp = 3120
	eu_b["ward_current"] = 295.0
	boss.ward_current = 295.0
	ctrl._start_enemy_cast(eu_b, boss, "sk_boss_roar_miasma", DataDB.get_skill("sk_boss_roar_miasma"), pei2)
	boss.facing_dir = Vector2(-0.72, 0.69).normalized()
	eu_b["cast_progress"] = 1.60
	boss.cast_progress = 1.60
	gu2.facing_dir = Vector2(0.58, 0.81).normalized()
	gu2.play_action_anim("attack_1", 0.40)
	gu2._anim_timer = 0.14
	shen2.play_action_anim("cast_release", 0.45)

	world._camera.position_smoothing_enabled = false
	world._camera.zoom = Vector2.ONE
	world._camera.position = Vector2(1965.0, 545.0)
	world._camera.reset_smoothing()
	if world._stage_3d != null:
		world._stage_3d.sync_camera_2d(Vector2(1965.0, 545.0), Vector2.ONE)
		for cid_v2: Variant in ctrl.party_actors.keys():
			var pa2: BattleActor = ctrl.party_actors[cid_v2] as BattleActor
			if pa2 != null:
				world._stage_3d.sync_actor_state_3d(pa2, 0.16, 1, 0.0, 1.0, 2 if str(cid_v2) == "gu_changqing" else 0)
		if ctrl.pet_actor != null:
			world._stage_3d.sync_actor_state_3d(ctrl.pet_actor, 0.16, 1, 0.0, 1.0, 0)
		world._stage_3d.sync_actor_state_3d(boss, 0.16, 1, 0.0, 1.0, 0)
		world._stage_3d.spawn_slash_arc_3d(gu2.position, Vector2(0.78, 0.62).normalized(), 1, "metal")

	var img_cave: Image = await _grab_clean_1080p(tree)
	img_cave.save_png(out_dir.path_join("live_cave.png"))
	world.queue_free()
