class_name HeroGuChangqing3D
extends RefCounted
## Bespoke Character Master Orchestrator (AB-10 / TA-05): 【顾长青 · 青云宗执匣剑修】(1.78m, 32 L3 Atomic Parts, ~14,500 Tris)
## 严格执行 L3 超高面数微雕规范，聚合 5 大独立器官与衣片微雕子模块：
## 1) GuHeadCranium3D   ([L3-01..06]): 48x34 解剖骨相颅颌颈、挺拔山根鼻翼、双瓣唇珠、三维飞梢上睫与三环耳廓
## 2) GuHairCrown3D     ([L3-07..14]): 18棱发流后颅壳、月牙截面7缕潇湘刘海、双层龙须鬓缕、9股分层高马尾、12瓣青玉仰莲冠、云头玉簪与双飘带
## 3) GuSleevesHands3D  ([L3-15..19]): 左手五褶潇湘流云广袖、雪白中衣内袖、14节真五指捏剑诀左手、右臂八瓣镶玉乌革护臂、14节真五指握剑右手
## 4) GuGarmentBoots3D  ([L3-20..28]): 30x13 束腰剑袍上衣、三叠交领右衽+立体金丝滚边、斜跨皮绶带+八棱八卦护心镜、七銙青玉革带、镂空双鱼玉佩+7缕朱红流苏、四片双面高开衩流云剑裳、玄青武裤、6道螺旋十字行滕绑腿与千层白底如意云头剑靴
## 5) GuWeaponsCasket3D ([L3-29..32]): 八面寒铁凹槽七星青玉脉+10匝菱格缠缑【三尺青锋】、玉璏八棱乌木剑鞘、北斗七星折线金脉+子母双古剑【断玉剑匣】

const M = preload("res://src/presentation/world3d/actors/actor_micro_craft_3d.gd")
const HeadMod = preload("res://src/presentation/world3d/actors/gu/gu_head_cranium_3d.gd")
const HairMod = preload("res://src/presentation/world3d/actors/gu/gu_hair_crown_3d.gd")
const SleevesMod = preload("res://src/presentation/world3d/actors/gu/gu_sleeves_hands_3d.gd")
const GarmentMod = preload("res://src/presentation/world3d/actors/gu/gu_garment_boots_3d.gd")
const WeaponsMod = preload("res://src/presentation/world3d/actors/gu/gu_weapons_casket_3d.gd")

static var _cached_body_mesh: ArrayMesh = null


static func get_palette() -> Dictionary:
	return {
		"robe": Color(0.15, 0.27, 0.32, M.TAG_SILK),
		"robe_deep": Color(0.10, 0.19, 0.24, M.TAG_SILK),
		"trim": Color(0.45, 0.61, 0.60, M.TAG_SILK),
		"white": Color(0.87, 0.88, 0.85, M.TAG_SILK),
		"leather": Color(0.24, 0.16, 0.11, M.TAG_MATTE),
		"jade": Color(0.38, 0.70, 0.66, M.TAG_METAL),
		"gilt": Color(0.75, 0.60, 0.29, M.TAG_METAL),
		"hair": Color(0.08, 0.10, 0.13, M.TAG_HAIR),
		"skin": Color(0.86, 0.75, 0.66, M.TAG_FACE),
	}


static func build_skinned_body_mesh() -> ArrayMesh:
	if _cached_body_mesh != null:
		return _cached_body_mesh

	var pal: Dictionary = get_palette()
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	HeadMod.build_into(st, pal["skin"] as Color, pal["hair"] as Color)
	HairMod.build_into(st, pal["hair"] as Color, pal["trim"] as Color)
	SleevesMod.build_into(
		st,
		pal["robe"] as Color,
		pal["robe_deep"] as Color,
		pal["trim"] as Color,
		pal["white"] as Color,
		pal["leather"] as Color,
		pal["jade"] as Color,
		pal["gilt"] as Color,
		pal["skin"] as Color
	)
	GarmentMod.build_into(
		st,
		pal["robe"] as Color,
		pal["robe_deep"] as Color,
		pal["trim"] as Color,
		pal["white"] as Color,
		pal["leather"] as Color,
		pal["jade"] as Color,
		pal["gilt"] as Color
	)

	_cached_body_mesh = st.commit()
	return _cached_body_mesh


static func get_weapon_mesh_and_tip() -> Dictionary:
	return WeaponsMod.get_qingfeng_sword_mesh_and_tip()


static func get_scabbard_mesh() -> ArrayMesh:
	return WeaponsMod.get_qingfeng_scabbard_mesh()


static func get_casket_mesh() -> ArrayMesh:
	return WeaponsMod.get_duanyu_sword_casket_mesh()


static func _count_mesh_tris(m: ArrayMesh) -> int:
	if m == null or m.get_surface_count() == 0:
		return 0
	var arr: Array = m.surface_get_arrays(0)
	if arr[Mesh.ARRAY_INDEX] is PackedInt32Array:
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] as PackedInt32Array
		if not idx.is_empty():
			return idx.size() / 3
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
	return verts.size() / 3


static func get_triangle_breakdown() -> Dictionary:
	var pal: Dictionary = get_palette()

	var st1: SurfaceTool = SurfaceTool.new()
	st1.begin(Mesh.PRIMITIVE_TRIANGLES)
	HeadMod.build_into(st1, pal["skin"] as Color, pal["hair"] as Color)
	var t_head: int = _count_mesh_tris(st1.commit())

	var st2: SurfaceTool = SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	HairMod.build_into(st2, pal["hair"] as Color, pal["trim"] as Color)
	var t_hair: int = _count_mesh_tris(st2.commit())

	var st3: SurfaceTool = SurfaceTool.new()
	st3.begin(Mesh.PRIMITIVE_TRIANGLES)
	SleevesMod.build_into(st3, pal["robe"] as Color, pal["robe_deep"] as Color, pal["trim"] as Color, pal["white"] as Color, pal["leather"] as Color, pal["jade"] as Color, pal["gilt"] as Color, pal["skin"] as Color)
	var t_sleeves: int = _count_mesh_tris(st3.commit())

	var st4: SurfaceTool = SurfaceTool.new()
	st4.begin(Mesh.PRIMITIVE_TRIANGLES)
	GarmentMod.build_into(st4, pal["robe"] as Color, pal["robe_deep"] as Color, pal["trim"] as Color, pal["white"] as Color, pal["leather"] as Color, pal["jade"] as Color, pal["gilt"] as Color)
	var t_garment: int = _count_mesh_tris(st4.commit())

	var wd: Dictionary = get_weapon_mesh_and_tip()
	var t_sword: int = _count_mesh_tris(wd["mesh"] as ArrayMesh)
	var t_scabbard: int = _count_mesh_tris(get_scabbard_mesh())
	var t_casket: int = _count_mesh_tris(get_casket_mesh())
	var t_skinned: int = t_head + t_hair + t_sleeves + t_garment
	var t_regalia: int = t_sword + t_scabbard + t_casket
	return {
		"m1_head_cranium": t_head,
		"m2_hair_crown": t_hair,
		"m3_sleeves_hands": t_sleeves,
		"m4_garment_boots": t_garment,
		"m5_qingfeng_sword": t_sword,
		"m5_waist_scabbard": t_scabbard,
		"m5_duanyu_casket": t_casket,
		"skinned_total": t_skinned,
		"regalia_total": t_regalia,
		"grand_total": t_skinned + t_regalia,
		"l3_part_count": 32,
	}
