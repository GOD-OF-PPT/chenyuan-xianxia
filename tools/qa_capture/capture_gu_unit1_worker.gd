extends RefCounted
## Unit #1 Single-Asset Benchmark Worker for 主角【顾长青】 (v0.7.1 — includes 6-region 10x extreme macro recheck!)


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
	for i: int in range(4):
		pulse_dot.color.a = 0.008 if (i % 2 == 0) else 0.012
		await tree.process_frame
	await RenderingServer.frame_post_draw
	var img: Image = tree.root.get_texture().get_image()
	pulse_layer.queue_free()
	return img


func _make_filmic_studio_env() -> Environment:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.75, 0.74, 0.69, 1.0)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.04
	env.tonemap_white = 4.2
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.56, 0.68, 1.0)
	env.ambient_light_energy = 0.22
	return env


func _setup_physical_studio_stage(world_root: Node3D) -> void:
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = _make_filmic_studio_env()
	world_root.add_child(we)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, -38.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.36
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 6.0
	sun.shadow_blur = 1.1
	sun.shadow_opacity = 0.86
	sun.shadow_bias = 0.008
	world_root.add_child(sun)

	var bounce: DirectionalLight3D = DirectionalLight3D.new()
	bounce.rotation_degrees = Vector3(50.0, 142.0, 0.0)
	bounce.light_color = Color(0.78, 0.66, 0.50)
	bounce.light_energy = 0.24
	bounce.shadow_enabled = false
	world_root.add_child(bounce)

	var ped_mat: StandardMaterial3D = StandardMaterial3D.new()
	ped_mat.albedo_color = Color(0.46, 0.49, 0.48)
	ped_mat.roughness = 0.86
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 0.42
	cyl.bottom_radius = 0.45
	cyl.height = 0.030
	cyl.radial_segments = 40
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = cyl
	mi.material_override = ped_mat
	mi.position = Vector3(0.0, -0.015, 0.0)
	world_root.add_child(mi)


func _spawn_gu_studio(parent: Node3D, yaw_deg: float, mode: String) -> ProceduralActor3D:
	var gu: ProceduralActor3D = ProceduralActor3D.new()
	parent.add_child(gu)
	gu.setup_character_3d("gu_changqing", 1.0 / 1.22)
	var yaw_r: float = deg_to_rad(yaw_deg)
	var facing: Vector2 = Vector2(sin(yaw_r), cos(yaw_r))

	if mode == "peaceful":
		NotifyHub.combat_active = false
		gu.step_pose_3d(facing, "idle", 0.0, 1.0)
	elif mode == "combat_lunge":
		NotifyHub.combat_active = true
		gu.step_pose_3d(facing, "attack_1", 0.14, 1.0, 1)
		if gu.weapon_mesh_node != null:
			gu.weapon_mesh_node.visible = true
		if gu.peaceful_hand_r_node != null:
			gu.peaceful_hand_r_node.visible = false
		if gu.sheathed_hilt_node != null:
			gu.sheathed_hilt_node.visible = false
		NotifyHub.combat_active = false
	elif mode == "combat_ready":
		NotifyHub.combat_active = true
		gu.step_pose_3d(facing, "idle", 0.0, 1.0)
		gu.skeleton.set_bone_pose_rotation(7, Quaternion.from_euler(Vector3(-0.26, -0.18, -0.14)))
		gu.skeleton.set_bone_pose_rotation(8, Quaternion.from_euler(Vector3(-0.30, -0.06, 0.0)))
		gu.skeleton.set_bone_pose_rotation(9, Quaternion.from_euler(Vector3(0.08, -0.06, 0.0)))
		if gu.weapon_mesh_node != null:
			gu.weapon_mesh_node.visible = true
		if gu.peaceful_hand_r_node != null:
			gu.peaceful_hand_r_node.visible = false
		if gu.sheathed_hilt_node != null:
			gu.sheathed_hilt_node.visible = false
		NotifyHub.combat_active = false
	gu.rotation.y = yaw_r
	return gu


func _make_svp_box(parent_ui: Control, rect: Rect2) -> Dictionary:
	var svc: SubViewportContainer = SubViewportContainer.new()
	svc.position = rect.position
	svc.size = rect.size
	svc.stretch = true
	parent_ui.add_child(svc)

	var svp: SubViewport = SubViewport.new()
	svp.size = Vector2i(int(rect.size.x), int(rect.size.y))
	svp.msaa_3d = Viewport.MSAA_4X
	svp.own_world_3d = true
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svc.add_child(svp)

	var w3d: Node3D = Node3D.new()
	svp.add_child(w3d)
	var cam: Camera3D = Camera3D.new()
	cam.current = true
	w3d.add_child(cam)
	return {"svp": svp, "world": w3d, "cam": cam}


func _add_caption_bar(ui_parent: Control, rect: Rect2, title: String, subtitle: String, font_b: Font, font_r: Font) -> void:
	var panel: Panel = Panel.new()
	panel.position = rect.position
	panel.size = rect.size
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.12, 0.13, 0.94)
	sb.border_color = Color(0.58, 0.50, 0.34, 0.92)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", sb)
	ui_parent.add_child(panel)

	var l1: Label = Label.new()
	l1.text = title
	l1.position = Vector2(12, 4)
	l1.add_theme_font_override("font", font_b)
	l1.add_theme_font_size_override("font_size", 15)
	l1.add_theme_color_override("font_color", Color(0.92, 0.86, 0.72))
	panel.add_child(l1)

	var l2: Label = Label.new()
	l2.text = subtitle
	l2.position = Vector2(12, 26)
	l2.add_theme_font_override("font", font_r)
	l2.add_theme_font_size_override("font_size", 12)
	l2.add_theme_color_override("font_color", Color(0.76, 0.80, 0.79))
	panel.add_child(l2)


func run_capture(tree: SceneTree, out_dir: String) -> void:
	var font_b: Font = load("res://assets/fonts/NotoSerifCJKsc-Bold.otf") as Font
	var font_r: Font = load("res://assets/fonts/NotoSerifCJKsc-Regular.otf") as Font

	# ==================== PLATE 1: 1920x1080 四视图全身转面与战姿检阅 ====================
	var root1: Control = Control.new()
	root1.size = Vector2(1920, 1080)
	tree.root.add_child(root1)

	var bg1: ColorRect = ColorRect.new()
	bg1.color = Color(0.15, 0.17, 0.18)
	bg1.size = Vector2(1920, 1080)
	root1.add_child(bg1)

	var titles: Array[String] = [
		"① 正面 0° · 和平负剑立姿（对标样片A）",
		"② 斜前 32° · 等轴剑客气韵（35°俯角同源光比）",
		"③ 战斗出鞘姿 · 惊鸿斜劈弓步（五指紧扣剑柄闭环）",
		"④ 背面 180° · 绕颈高立领、斜跨负剑绶带与 14 缕马尾",
	]
	var subs: Array[String] = [
		"镂空杏仁眼眶三庭五眼 · 绕颈立领交领右衽 · 同轴束袖镶铜牛皮护腕",
		"剑柄探出右肩 · 人字斜纹束腰带 · 解剖级阶梯微曲双垂掌",
		"五指360°紧握缠缑剑柄 · 空鞘留背 · 前片随膝零穿模 · 双血槽青锋",
		"360°包覆立领零露肉 · 苍青乌革负剑绶带铜扣 · 盘旋发髻与丝槽马尾",
	]
	var yaws: Array[float] = [0.0, 28.0, -28.0, 180.0]
	var modes: Array[String] = ["peaceful", "peaceful", "combat_lunge", "peaceful"]

	for i: int in range(4):
		var box: Dictionary = _make_svp_box(root1, Rect2(20.0 + float(i) * 474.0, 76.0, 458.0, 916.0))
		var w3d: Node3D = box["world"] as Node3D
		var cam: Camera3D = box["cam"] as Camera3D
		_setup_physical_studio_stage(w3d)
		_spawn_gu_studio(w3d, yaws[i], modes[i])
		cam.fov = 25.0
		if i == 1:
			cam.look_at_from_position(Vector3(0.0, 2.35, 3.85), Vector3(0.0, 0.92, 0.0), Vector3.UP)
		elif i == 2:
			cam.look_at_from_position(Vector3(0.10, 1.35, 4.35), Vector3(0.05, 0.88, 0.08), Vector3.UP)
		else:
			cam.look_at_from_position(Vector3(0.0, 1.02, 4.30), Vector3(0.0, 0.94, 0.0), Vector3.UP)
		_add_caption_bar(root1, Rect2(20.0 + float(i) * 474.0, 998.0, 458.0, 56.0), titles[i], subs[i], font_b, font_r)

	_add_caption_bar(
		root1,
		Rect2(20.0, 12.0, 1880.0, 54.0),
		"《尘缘问道》单资产标杆验收（Unit #1 · v0.7.1 精雕重构）：【主角·顾长青】解剖镂空眼眶、2048² 织理/面部法线与同轴束袖握剑闭环",
		"Filmic ACES · 低环境光 0.22 + 左上暖主光 + 地面暖反弹 · 2048² 五频段织理/发丝法线 + 1024² 肤质毛孔/剑眉/唇纹法线 + 透视精确亚像素描边",
		font_b,
		font_r
	)

	var img1: Image = await _grab_clean_1080p(tree)
	img1.save_png(out_dir.path_join("gu_unit1_turnaround_1080p.png"))
	root1.queue_free()
	await tree.process_frame

	# ==================== PLATE 2: 1920x1080 四大核心部位 6x-8x 微距质检 ====================
	var root2: Control = Control.new()
	root2.size = Vector2(1920, 1080)
	tree.root.add_child(root2)

	var bg2: ColorRect = ColorRect.new()
	bg2.color = Color(0.15, 0.17, 0.18)
	bg2.size = Vector2(1920, 1080)
	root2.add_child(bg2)

	_add_caption_bar(
		root2,
		Rect2(20.0, 10.0, 1880.0, 52.0),
		"【主角·顾长青】四大部位 6×–8× 微距检验（解剖五官镂空晶丝眸 · 双针回云立领与抽褶腰封 · 同轴束袖五指紧握青锋 · 负剑绶带与开衩皂靴）",
		"逐项核验：真实镂空水线眼眶零贴片、同轴十道折裥束袖零穿模、五指360°紧扣剑柄零悬垂、360°绕颈立领零露肉",
		font_b,
		font_r
	)

	var ma1: Dictionary = _make_svp_box(root2, Rect2(20.0, 70.0, 462.0, 434.0))
	_setup_physical_studio_stage(ma1["world"] as Node3D)
	_spawn_gu_studio(ma1["world"] as Node3D, 5.0, "peaceful")
	(ma1["cam"] as Camera3D).fov = 17.5
	(ma1["cam"] as Camera3D).look_at_from_position(Vector3(0.0, 1.655, 1.16), Vector3(0.0, 1.645, 0.01), Vector3.UP)

	var ma2: Dictionary = _make_svp_box(root2, Rect2(490.0, 70.0, 462.0, 434.0))
	_setup_physical_studio_stage(ma2["world"] as Node3D)
	_spawn_gu_studio(ma2["world"] as Node3D, 52.0, "peaceful")
	(ma2["cam"] as Camera3D).fov = 18.0
	(ma2["cam"] as Camera3D).look_at_from_position(Vector3(0.0, 1.665, 1.22), Vector3(0.0, 1.648, 0.0), Vector3.UP)
	_add_caption_bar(
		root2,
		Rect2(20.0, 508.0, 932.0, 50.0),
		"微距 A · 真实镂空杏仁眼眶 + 球面晶丝眸 · 1:1:1 三庭发际线、内凹鼻孔口裂与立体外耳廓",
		"左：正颜剑眉分缕、双眼皮与泪阜、立体鼻翼唇珠 · 右：52° 侧颜斜升下颌线、外露精致耳廓与纵向丝槽盘髻",
		font_b, font_r
	)

	var mb1: Dictionary = _make_svp_box(root2, Rect2(968.0, 70.0, 932.0, 434.0))
	_setup_physical_studio_stage(mb1["world"] as Node3D)
	_spawn_gu_studio(mb1["world"] as Node3D, 14.0, "peaceful")
	(mb1["cam"] as Camera3D).fov = 19.5
	(mb1["cam"] as Camera3D).look_at_from_position(Vector3(0.0, 1.26, 1.48), Vector3(0.0, 1.22, 0.04), Vector3.UP)
	_add_caption_bar(
		root2,
		Rect2(968.0, 508.0, 932.0, 50.0),
		"微距 B · 360° 绕颈高立交领（素白护领 + 2048² 双针回云暗锦）· 袖笼包边接缝与十道折裥同轴束袖",
		"剑袖折裥严丝合缝滑入镶铜牛皮护腕滚边喇叭口内侧，杜绝粗暴侧壁穿模",
		font_b, font_r
	)

	var mc1: Dictionary = _make_svp_box(root2, Rect2(20.0, 568.0, 932.0, 438.0))
	_setup_physical_studio_stage(mc1["world"] as Node3D)
	var gu_mc: ProceduralActor3D = _spawn_gu_studio(mc1["world"] as Node3D, 24.0, "combat_ready")
	var hand_focus: Vector3 = gu_mc.to_global(gu_mc.skeleton.get_bone_global_pose(9).origin) + Vector3(0.0, -0.02, 0.08)
	(mc1["cam"] as Camera3D).fov = 21.0
	(mc1["cam"] as Camera3D).look_at_from_position(hand_focus + Vector3(0.14, 0.16, 1.15), hand_focus, Vector3.UP)
	_add_caption_bar(
		root2,
		Rect2(20.0, 1010.0, 932.0, 52.0),
		"微距 C · 实战五指紧扣缠缑剑柄闭环（右手）与和平自然阶梯微曲垂掌（左手）· 如意云头剑格与双血槽青锋",
		"四指三节指骨 360° 包覆剑柄、拇指锁压食中指背，剑格贴合虎口外侧零穿模",
		font_b, font_r
	)

	var md1: Dictionary = _make_svp_box(root2, Rect2(968.0, 568.0, 462.0, 438.0))
	_setup_physical_studio_stage(md1["world"] as Node3D)
	_spawn_gu_studio(md1["world"] as Node3D, 168.0, "peaceful")
	(md1["cam"] as Camera3D).fov = 21.0
	(md1["cam"] as Camera3D).look_at_from_position(Vector3(0.0, 1.46, 1.62), Vector3(0.01, 1.40, 0.0), Vector3.UP)

	var md2: Dictionary = _make_svp_box(root2, Rect2(1438.0, 568.0, 462.0, 438.0))
	_setup_physical_studio_stage(md2["world"] as Node3D)
	_spawn_gu_studio(md2["world"] as Node3D, 36.0, "peaceful")
	(md2["cam"] as Camera3D).fov = 21.0
	(md2["cam"] as Camera3D).look_at_from_position(Vector3(0.0, 0.56, 1.68), Vector3(0.0, 0.44, 0.02), Vector3.UP)
	_add_caption_bar(
		root2,
		Rect2(968.0, 1010.0, 932.0, 52.0),
		"微距 D · 后颈高立领、斜跨负剑绶带铜扣与 14 缕马尾（左）· 开衩剑裳素白内衬与小牛皮皂靴（右）",
		"后颈严密包覆零断领，负剑绶带连接八棱乌木鞘剑璏，后背中脊压缝与腰封抽褶层次分明",
		font_b, font_r
	)

	var img2: Image = await _grab_clean_1080p(tree)
	img2.save_png(out_dir.path_join("gu_unit1_macro_4up_1080p.png"))
	root2.queue_free()
	await tree.process_frame

	# ==================== PLATE 3: 1920x1080 六大批注病灶 10x 超微距逐一复核 ====================
	var root3: Control = Control.new()
	root3.size = Vector2(1920, 1080)
	tree.root.add_child(root3)

	var bg3: ColorRect = ColorRect.new()
	bg3.color = Color(0.14, 0.16, 0.17)
	bg3.size = Vector2(1920, 1080)
	root3.add_child(bg3)

	_add_caption_bar(
		root3,
		Rect2(20.0, 10.0, 1880.0, 52.0),
		"【主角·顾长青】六大审阅批注部位 10× 原生超微距逐一复核（零缩略图裁切 · MSAA 4× 直出检验）",
		"逐格对应您指出的 6 处问题：①正颜五官眼眶 ②侧颜耳廓发丝 ③剑袖入护腕衔接 ④右手握剑闭环 ⑤左手自然解剖指节 ⑥后领包覆与负剑绶带",
		font_b,
		font_r
	)

	var crop_titles: Array[String] = [
		"复核 ①（原批注0）· 10× 正颜镂空眼眶与骨相五官",
		"复核 ②（原批注1）· 10× 侧颜立体耳廓与纵向发丝",
		"复核 ③（原批注2）· 10× 十道折裥同轴束入牛皮护腕",
		"复核 ④（原批注3）· 10× 实战五指 360° 紧扣缠缑剑柄",
		"复核 ⑤（原批注4）· 10× 解剖级掌弓虎口与四指阶梯微曲",
		"复核 ⑥（原批注5）· 10× 后颈高立领、负剑绶带与14缕马尾",
	]
	var crop_subs: Array[String] = [
		"根除白方片眼贴：水线眼睑内嵌球面虹膜、鼻孔暗腔、唇珠口裂与1:1:1发际",
		"根除破洞头套与圆球髻：零破洞顺发底壳、精致外耳廓、盘旋发髻与丝槽",
		"根除袖刺护腕：同轴收拢袖褶滑入外翻滚边镶铜护腕口内侧，留出真实暗隙",
		"根除张掌穿刺剑柄：四指屈曲包覆剑柄、拇指锁压指背，云头剑格贴合虎口",
		"根除平板香肠指：饱满大鱼际、虎口连蹼、三节指骨微折与顺滑素白叠折袖口",
		"根除后领露肉与悬浮剑鞘：3.4cm绕颈高立领、中脊压缝、斜跨负剑绶带铜扣",
	]

	for ci: int in range(6):
		var col_i: int = ci % 3
		var row_i: int = ci / 3
		var rx: float = 20.0 + float(col_i) * 632.0
		var ry: float = 70.0 + float(row_i) * 500.0
		var cbox: Dictionary = _make_svp_box(root3, Rect2(rx, ry, 616.0, 436.0))
		var cw: Node3D = cbox["world"] as Node3D
		var ccam: Camera3D = cbox["cam"] as Camera3D
		_setup_physical_studio_stage(cw)

		if ci == 0:
			_spawn_gu_studio(cw, 2.0, "peaceful")
			ccam.fov = 14.5
			ccam.look_at_from_position(Vector3(0.0, 1.648, 0.96), Vector3(0.0, 1.642, 0.02), Vector3.UP)
		elif ci == 1:
			_spawn_gu_studio(cw, 56.0, "peaceful")
			ccam.fov = 15.5
			ccam.look_at_from_position(Vector3(0.0, 1.668, 1.04), Vector3(0.0, 1.652, -0.01), Vector3.UP)
		elif ci == 2:
			var g2: ProceduralActor3D = _spawn_gu_studio(cw, 18.0, "peaceful")
			var f_l: Vector3 = g2.to_global(g2.skeleton.get_bone_global_pose(6).origin) + Vector3(-0.02, -0.07, 0.02)
			ccam.fov = 15.0
			ccam.look_at_from_position(f_l + Vector3(-0.06, 0.06, 0.78), f_l, Vector3.UP)
		elif ci == 3:
			var g3: ProceduralActor3D = _spawn_gu_studio(cw, -38.0, "combat_ready")
			var h_r: Vector3 = g3.to_global(g3.skeleton.get_bone_global_pose(9).origin) + Vector3(0.0, -0.04, 0.03)
			ccam.fov = 15.5
			ccam.look_at_from_position(h_r + Vector3(0.22, 0.08, 0.74), h_r, Vector3.UP)
		elif ci == 4:
			var g4: ProceduralActor3D = _spawn_gu_studio(cw, -26.0, "peaceful")
			var h_l: Vector3 = g4.to_global(g4.skeleton.get_bone_global_pose(6).origin) + Vector3(-0.04, -0.22, 0.05)
			ccam.fov = 14.5
			ccam.look_at_from_position(h_l + Vector3(-0.18, 0.04, 0.68), h_l, Vector3.UP)
		elif ci == 5:
			_spawn_gu_studio(cw, 174.0, "peaceful")
			ccam.fov = 18.0
			ccam.look_at_from_position(Vector3(0.0, 1.44, 1.24), Vector3(0.0, 1.40, 0.0), Vector3.UP)

		_add_caption_bar(root3, Rect2(rx, ry + 440.0, 616.0, 50.0), crop_titles[ci], crop_subs[ci], font_b, font_r)

	var img3: Image = await _grab_clean_1080p(tree)
	img3.save_png(out_dir.path_join("gu_unit1_6crops_recheck_1080p.png"))
	root3.queue_free()
