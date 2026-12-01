class_name SkeletalActorRig2D
extends Node2D
## 方案 B 正式角色组件：2× 超采样宋明工笔双朝向连续网格骨骼动画器（docs/design/20-art-bible.md §4.1 / AB-07）
## - 支持正背双象限拆件母版（SE 正斜 + NE 背斜）与水平镜像八向覆盖
## - 髋—膝—踝三段连续双权重网格蒙皮、肩—肘—腕连续衣袖蒙皮、武袍下摆跨步前踢与发带披帛相位摆动
## - 严格受 BattleActor.combat_delta 驱动（Space 战术凝时下 100% 像素级定格）

const VP_SIZE: int = 512
const SS: float = 2.0
const INV_SS: float = 0.5
const ORIGIN_X: float = 256.0
const ORIGIN_Y: float = 424.0

static var _shared_cache: Dictionary = {}
static var _part_shader: Shader = null

var rig_id: String = ""
var _cfg: Dictionary = {}
var _parts_meta: Dictionary = {}
var _atlas_d: Texture2D = null
var _atlas_n: Texture2D = null
var _style: String = "sword"
var _has_back_facing: bool = false
var _base_pelvis_y: float = -80.0

var _sub_vp: SubViewport
var _rig_root: Node2D
var _pelvis: Node2D
var _back_torso_layer: Node2D
var _front_torso_layer: Node2D
var _over_back_layer: Node2D
var _head_pivot: Node2D

var _mesh_ribbons: Polygon2D = null
var _back_prop_spr: Sprite2D = null
var _mesh_arm_l: Polygon2D = null
var _mesh_arm_l_cast: Polygon2D = null
var _offhand_weapon_spr: Sprite2D = null
var _mesh_leg_back: Polygon2D = null
var _mesh_leg_front: Polygon2D = null
var _mesh_skirt: Polygon2D = null
var _torso_spr: Sprite2D = null
var _head_spr: Sprite2D = null
var _weapon_spr: Sprite2D = null
var _mesh_arm_r: Polygon2D = null

var _all_part_items: Array[CanvasItem] = []
var _last_pose_sig: String = ""
var _warmup_frames: int = 4
var _live_weapon_tip: Vector2 = Vector2(44.0, -68.0)
var _live_hand_pos: Vector2 = Vector2(28.0, -82.0)
var front_sole_local: Vector2 = Vector2(5.5, 0.0)
var back_sole_local: Vector2 = Vector2(-6.5, -2.0)


static func has_rig_for(p_sprite_id: String) -> bool:
	var json_p: String = "res://assets/rigs/rig_%s.json" % p_sprite_id
	var png_p: String = "res://assets/rigs/rig_%s_atlas.png" % p_sprite_id
	return FileAccess.file_exists(json_p) and ResourceLoader.exists(png_p)


static func _get_shared_bundle(p_sprite_id: String) -> Dictionary:
	if _shared_cache.has(p_sprite_id):
		return _shared_cache[p_sprite_id] as Dictionary
	var json_p: String = "res://assets/rigs/rig_%s.json" % p_sprite_id
	var d_p: String = "res://assets/rigs/rig_%s_atlas.png" % p_sprite_id
	var n_p: String = "res://assets/rigs/rig_%s_atlas_n.png" % p_sprite_id
	if not FileAccess.file_exists(json_p) or not ResourceLoader.exists(d_p):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_p))
	if not (parsed is Dictionary):
		return {}
	var tex_d: Texture2D = load(d_p) as Texture2D
	var tex_n: Texture2D = load(n_p) as Texture2D if ResourceLoader.exists(n_p) else null
	if tex_d == null:
		return {}
	var bundle: Dictionary = {
		"cfg": parsed as Dictionary,
		"tex_d": tex_d,
		"tex_n": tex_n,
	}
	_shared_cache[p_sprite_id] = bundle
	return bundle


static func _ensure_part_shader() -> Shader:
	if _part_shader != null:
		return _part_shader
	_part_shader = Shader.new()
	_part_shader.code = """
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D norm_tex : filter_linear;
uniform bool has_norm = true;
uniform vec4 part_tint : source_color = vec4(1.0);
uniform float flip_nx = 1.0;

void fragment() {
	// Keep internal limb joins 100% seamless & free of per-piece balloon highlights (20-art-bible.md §4.1);
	// whole-character 2.5D volumetric normal & ground AO are applied once on the composite silhouette.
	vec4 base = texture(TEXTURE, UV) * part_tint;
	COLOR = base;
}
"""
	return _part_shader


func setup_rig(p_sprite_id: String) -> bool:
	var bundle: Dictionary = _get_shared_bundle(p_sprite_id)
	if bundle.is_empty():
		return false
	rig_id = p_sprite_id
	_cfg = bundle["cfg"] as Dictionary
	_parts_meta = _cfg.get("parts", {}) as Dictionary
	_atlas_d = bundle["tex_d"] as Texture2D
	_atlas_n = bundle["tex_n"] as Texture2D
	_style = str(_cfg.get("style", "sword"))
	_has_back_facing = bool(_cfg.get("has_back_facing", false))
	_base_pelvis_y = float(_cfg.get("pelvis_y", -80.0))

	_clear_existing()
	_build_viewport_and_tree()
	_last_pose_sig = ""
	_warmup_frames = 4
	return true


func get_viewport_texture() -> ViewportTexture:
	return _sub_vp.get_texture() if _sub_vp != null else null


func get_live_slot_local(slot: String, flipped_left: bool) -> Vector2:
	var sx: float = -1.0 if flipped_left else 1.0
	match slot:
		"weapon":
			return Vector2(maxf(16.0, _live_weapon_tip.x) * sx, minf(-28.0, _live_weapon_tip.y))
		"hand", "cast":
			return Vector2(maxf(12.0, _live_hand_pos.x) * sx, minf(-32.0, _live_hand_pos.y))
		"chest", "body", "center", "hit":
			return Vector2(0.0, _base_pelvis_y - 24.0)
		"head":
			return Vector2(0.0, _base_pelvis_y - 58.0)
		"overhead":
			return Vector2(0.0, _base_pelvis_y - 84.0)
		_:
			return Vector2(16.0 * sx, _base_pelvis_y - 18.0)


func _clear_existing() -> void:
	_all_part_items.clear()
	_mesh_ribbons = null
	_back_prop_spr = null
	_mesh_arm_l = null
	_mesh_arm_l_cast = null
	_offhand_weapon_spr = null
	_mesh_leg_back = null
	_mesh_leg_front = null
	_mesh_skirt = null
	_torso_spr = null
	_head_spr = null
	_weapon_spr = null
	_mesh_arm_r = null
	if _sub_vp != null:
		remove_child(_sub_vp)
		_sub_vp.free()
		_sub_vp = null


func _make_part_mat(tint: Color = Color.WHITE) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = _ensure_part_shader()
	m.set_shader_parameter("part_tint", tint)
	m.set_shader_parameter("has_norm", _atlas_n != null)
	if _atlas_n != null:
		m.set_shader_parameter("norm_tex", _atlas_n)
	return m


func _build_uv_grid_for_rect(rect_arr: Array, cols: int, rows: int) -> Dictionary:
	var rx: float = float(rect_arr[0])
	var ry: float = float(rect_arr[1])
	var rw: float = float(rect_arr[2])
	var rh: float = float(rect_arr[3])
	var atlas_uvs: PackedVector2Array = PackedVector2Array()
	var local_pts: PackedVector2Array = PackedVector2Array()
	for r: int in range(rows + 1):
		var vf: float = float(r) / float(rows)
		for c: int in range(cols + 1):
			var uf: float = float(c) / float(cols)
			local_pts.append(Vector2(uf * rw, vf * rh))
			atlas_uvs.append(Vector2(rx + uf * rw, ry + vf * rh))
	return {"local_pts": local_pts, "atlas_uvs": atlas_uvs, "size": Vector2(rw, rh)}


func _create_part_polygon(part_key: String, cols: int, rows: int, tint: Color = Color.WHITE) -> Polygon2D:
	var pmeta: Dictionary = _parts_meta[part_key] as Dictionary
	var rect_arr: Array = pmeta["rect"] as Array
	var grid: Dictionary = _build_uv_grid_for_rect(rect_arr, cols, rows)

	var poly: Polygon2D = Polygon2D.new()
	poly.texture = _atlas_d
	poly.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	poly.material = _make_part_mat(tint)

	var polys: Array = []
	var stride: int = cols + 1
	for r: int in range(rows):
		for c: int in range(cols):
			var i00: int = r * stride + c
			var i10: int = i00 + 1
			var i01: int = (r + 1) * stride + c
			var i11: int = i01 + 1
			polys.append(PackedInt32Array([i00, i10, i11]))
			polys.append(PackedInt32Array([i00, i11, i01]))

	poly.uv = grid["atlas_uvs"]
	poly.polygon = grid["local_pts"]
	poly.polygons = polys
	poly.set_meta("local_pts", grid["local_pts"])
	poly.set_meta("atlas_uvs", grid["atlas_uvs"])
	poly.set_meta("part_size", grid["size"])
	poly.set_meta("cols", cols)
	poly.set_meta("rows", rows)
	_all_part_items.append(poly)
	return poly


func _create_part_sprite(part_key: String, tint: Color = Color.WHITE) -> Sprite2D:
	var pmeta: Dictionary = _parts_meta[part_key] as Dictionary
	var r: Array = pmeta["rect"] as Array
	var piv: Array = pmeta.get("pivot", [float(r[2]) * 0.5, float(r[3]) * 0.5]) as Array
	var spr: Sprite2D = Sprite2D.new()
	spr.texture = _atlas_d
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	spr.material = _make_part_mat(tint)
	spr.centered = false
	spr.region_enabled = true
	spr.region_rect = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
	spr.offset = Vector2(-float(piv[0]), -float(piv[1]))
	var sc_val: Variant = pmeta.get("scale", 0.22)
	if sc_val is Array:
		var sa: Array = sc_val as Array
		spr.scale = Vector2(float(sa[0]), float(sa[1]))
	else:
		var sf: float = float(sc_val)
		spr.scale = Vector2(sf, sf)
	_all_part_items.append(spr)
	return spr


func _apply_sprite_part_key(spr: Sprite2D, part_key: String) -> void:
	if spr == null or not _parts_meta.has(part_key):
		return
	var pmeta: Dictionary = _parts_meta[part_key] as Dictionary
	var r: Array = pmeta["rect"] as Array
	var piv: Array = pmeta.get("pivot", [float(r[2]) * 0.5, float(r[3]) * 0.5]) as Array
	spr.region_rect = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
	spr.offset = Vector2(-float(piv[0]), -float(piv[1]))
	var sc_val: Variant = pmeta.get("scale", 0.22)
	if sc_val is Array:
		var sa: Array = sc_val as Array
		spr.scale = Vector2(float(sa[0]), float(sa[1]))
	else:
		var sf: float = float(sc_val)
		spr.scale = Vector2(sf, sf)


func _build_viewport_and_tree() -> void:
	_sub_vp = SubViewport.new()
	_sub_vp.size = Vector2i(VP_SIZE, VP_SIZE)
	_sub_vp.transparent_bg = true
	_sub_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_sub_vp)

	_rig_root = Node2D.new()
	_rig_root.position = Vector2(ORIGIN_X, ORIGIN_Y)
	_sub_vp.add_child(_rig_root)

	_pelvis = Node2D.new()
	_pelvis.position = Vector2(0.0, _base_pelvis_y)
	_rig_root.add_child(_pelvis)

	# 1. Back Torso Layer (behind legs & skirt in SE view)
	_back_torso_layer = Node2D.new()
	_pelvis.add_child(_back_torso_layer)

	if _parts_meta.has("ribbons"):
		_mesh_ribbons = _create_part_polygon("ribbons", 6, 12, Color(0.94, 0.96, 0.97))
		var r_sc: float = float((_parts_meta["ribbons"] as Dictionary).get("scale", 0.18))
		_mesh_ribbons.scale = Vector2(r_sc, r_sc)
		_back_torso_layer.add_child(_mesh_ribbons)

	if _parts_meta.has("back_prop"):
		_back_prop_spr = _create_part_sprite("back_prop", Color(0.95, 0.95, 0.95))
		_back_torso_layer.add_child(_back_prop_spr)

	if _parts_meta.has("arm_l"):
		_mesh_arm_l = _create_part_polygon("arm_l", 9, 12, Color(0.90, 0.92, 0.94))
		var al_sc: float = float((_parts_meta["arm_l"] as Dictionary).get("scale", 0.16))
		_mesh_arm_l.scale = Vector2(al_sc, al_sc)
		if _parts_meta.has("weapon") and bool((_parts_meta["weapon"] as Dictionary).get("dual_offhand", false)):
			_offhand_weapon_spr = _create_part_sprite("weapon", Color(0.90, 0.92, 0.94))
			_back_torso_layer.add_child(_offhand_weapon_spr)
		elif _style == "staff" and _parts_meta.has("weapon"):
			_offhand_weapon_spr = _create_part_sprite("weapon", Color.WHITE)
			_back_torso_layer.add_child(_offhand_weapon_spr)
		_back_torso_layer.add_child(_mesh_arm_l)

	if _parts_meta.has("arm_l_cast"):
		_mesh_arm_l_cast = _create_part_polygon("arm_l_cast", 10, 8, Color(0.92, 0.94, 0.95))
		var alc_sc: float = float((_parts_meta["arm_l_cast"] as Dictionary).get("scale", 0.19))
		_mesh_arm_l_cast.scale = Vector2(alc_sc, alc_sc)
		_mesh_arm_l_cast.visible = false
		_back_torso_layer.add_child(_mesh_arm_l_cast)

	# 2. Legs & Pleated Martial Skirt (back leg depth-tinted & 4% foreshortened for 35-deg isometric 丁字步)
	var leg_sc: float = float((_parts_meta["leg"] as Dictionary).get("scale", 0.24))
	_mesh_leg_back = _create_part_polygon("leg", 7, 16, Color(0.72, 0.76, 0.80))
	_mesh_leg_back.scale = Vector2(leg_sc, leg_sc * 0.96)
	_pelvis.add_child(_mesh_leg_back)

	_mesh_leg_front = _create_part_polygon("leg", 7, 16, Color.WHITE)
	_mesh_leg_front.scale = Vector2(leg_sc, leg_sc)
	_pelvis.add_child(_mesh_leg_front)

	_mesh_skirt = _create_part_polygon("skirt", 10, 12, Color.WHITE)
	var sk_arr: Array = (_parts_meta["skirt"] as Dictionary)["scale"] as Array
	_mesh_skirt.scale = Vector2(float(sk_arr[0]), float(sk_arr[1]))
	if _has_back_facing and _parts_meta.has("skirt_ne"):
		var ne_grid: Dictionary = _build_uv_grid_for_rect((_parts_meta["skirt_ne"] as Dictionary)["rect"] as Array, 10, 12)
		_mesh_skirt.set_meta("ne_grid", ne_grid)
		_mesh_skirt.set_meta("se_grid", {
			"local_pts": _mesh_skirt.get_meta("local_pts"),
			"atlas_uvs": _mesh_skirt.get_meta("atlas_uvs"),
			"size": _mesh_skirt.get_meta("part_size"),
		})
	_pelvis.add_child(_mesh_skirt)

	# 3. Front Torso & Head Layer
	_front_torso_layer = Node2D.new()
	_pelvis.add_child(_front_torso_layer)

	_torso_spr = _create_part_sprite("torso", Color.WHITE)
	_front_torso_layer.add_child(_torso_spr)

	_head_pivot = Node2D.new()
	_front_torso_layer.add_child(_head_pivot)

	_head_spr = _create_part_sprite("head", Color.WHITE)
	_head_pivot.add_child(_head_spr)

	# Over-back layer (right on top of torso_ne/head_ne when walking NE so sword-box / cape / basket shows on back!)
	_over_back_layer = Node2D.new()
	_front_torso_layer.add_child(_over_back_layer)

	if _parts_meta.has("weapon") and _style != "staff":
		_weapon_spr = _create_part_sprite("weapon", Color.WHITE)
		_front_torso_layer.add_child(_weapon_spr)

	if _parts_meta.has("arm_r"):
		_mesh_arm_r = _create_part_polygon("arm_r", 9, 12, Color.WHITE)
		var ar_sc: float = float((_parts_meta["arm_r"] as Dictionary).get("scale", 0.20))
		_mesh_arm_r.scale = Vector2(ar_sc, ar_sc)
		_front_torso_layer.add_child(_mesh_arm_r)


func _deform_leg(poly: Polygon2D, hip_pos: Vector2, hip_deg: float, knee_deg: float, ankle_deg: float) -> Vector2:
	poly.position = hip_pos
	var lmeta: Dictionary = _parts_meta["leg"] as Dictionary
	var hip_a: Array = lmeta["hip"] as Array
	var knee_a: Array = lmeta["knee"] as Array
	var ank_a: Array = lmeta["ankle"] as Array
	var sole_a: Array = lmeta["sole"] as Array

	var hip_piv: Vector2 = Vector2(float(hip_a[0]), float(hip_a[1]))
	var knee_piv: Vector2 = Vector2(float(knee_a[0]), float(knee_a[1]))
	var ank_piv: Vector2 = Vector2(float(ank_a[0]), float(ank_a[1]))
	var sole_piv: Vector2 = Vector2(float(sole_a[0]), float(sole_a[1]))

	var r_hip: float = deg_to_rad(hip_deg)
	var r_knee: float = deg_to_rad(hip_deg + knee_deg)
	var r_ank: float = deg_to_rad(hip_deg + knee_deg + ankle_deg)

	var t_hip: Transform2D = Transform2D(r_hip, Vector2.ZERO)
	var knee_w: Vector2 = t_hip * (knee_piv - hip_piv)
	var t_knee: Transform2D = Transform2D(r_knee, knee_w)
	var ank_w: Vector2 = knee_w + Transform2D(r_knee, Vector2.ZERO) * (ank_piv - knee_piv)
	var t_ank: Transform2D = Transform2D(r_ank, ank_w)

	var pts: PackedVector2Array = poly.get_meta("local_pts")
	var out_v: PackedVector2Array = PackedVector2Array()
	out_v.resize(pts.size())
	for i: int in range(pts.size()):
		var p: Vector2 = pts[i]
		var wk: float = smoothstep(knee_piv.y - 40.0, knee_piv.y + 40.0, p.y)
		var wa: float = smoothstep(ank_piv.y - 22.0, ank_piv.y + 18.0, p.y)
		var v_b: Vector2 = (t_hip * (p - hip_piv)).lerp(t_knee * (p - knee_piv), wk)
		out_v[i] = v_b.lerp(t_ank * (p - ank_piv), wa)

	poly.polygon = out_v
	return hip_pos + (t_ank * (sole_piv - ank_piv)) * poly.scale


func _deform_arm(poly: Polygon2D, meta_key: String, sh_pos: Vector2, sh_deg: float, elb_deg: float) -> Vector2:
	poly.position = sh_pos
	var ameta: Dictionary = _parts_meta[meta_key] as Dictionary
	var sh_a: Array = ameta["sh"] as Array
	var elb_a: Array = ameta["elb"] as Array
	var fist_a: Array = ameta["fist"] as Array
	var is_horiz: bool = str(ameta.get("mode", "")) == "horiz"
	var base_r: float = float(ameta.get("base_rot", 0.0))

	var sh_piv: Vector2 = Vector2(float(sh_a[0]), float(sh_a[1]))
	var elb_piv: Vector2 = Vector2(float(elb_a[0]), float(elb_a[1]))
	var fist_piv: Vector2 = Vector2(float(fist_a[0]), float(fist_a[1]))

	var r_sh: float = deg_to_rad(base_r + sh_deg)
	var r_elb: float = deg_to_rad(base_r + sh_deg + elb_deg)
	var t_sh: Transform2D = Transform2D(r_sh, Vector2.ZERO)
	var elb_w: Vector2 = t_sh * (elb_piv - sh_piv)
	var t_elb: Transform2D = Transform2D(r_elb, elb_w)

	var pts: PackedVector2Array = poly.get_meta("local_pts")
	var out_v: PackedVector2Array = PackedVector2Array()
	out_v.resize(pts.size())
	for i: int in range(pts.size()):
		var p: Vector2 = pts[i]
		var w_e: float = 0.0
		if is_horiz:
			w_e = smoothstep(elb_piv.x - 24.0, elb_piv.x + 32.0, p.x)
		else:
			var metric: float = (p.y - (elb_piv.y - 20.0)) + maxf(0.0, p.x - (elb_piv.x + 12.0)) * 0.7
			w_e = smoothstep(0.0, 56.0, metric)
		out_v[i] = (t_sh * (p - sh_piv)).lerp(t_elb * (p - elb_piv), w_e)

	poly.polygon = out_v
	return sh_pos + (t_elb * (fist_piv - elb_piv)) * poly.scale


func _deform_skirt(part_key: String, waist_pos: Vector2, front_push: float, back_kick: float, wave_clock: float) -> void:
	_mesh_skirt.position = waist_pos
	var smeta: Dictionary = _parts_meta[part_key] as Dictionary
	var piv_a: Array = smeta["pivot"] as Array
	var sc_a: Array = smeta["scale"] as Array
	_mesh_skirt.scale = Vector2(float(sc_a[0]), float(sc_a[1]))
	var piv: Vector2 = Vector2(float(piv_a[0]), float(piv_a[1]))

	if _has_back_facing and _mesh_skirt.has_meta("ne_grid"):
		var g: Dictionary = _mesh_skirt.get_meta("ne_grid" if part_key == "skirt_ne" else "se_grid") as Dictionary
		_mesh_skirt.uv = g["atlas_uvs"]
		_mesh_skirt.set_meta("local_pts", g["local_pts"])
		_mesh_skirt.set_meta("part_size", g["size"])

	var pts: PackedVector2Array = _mesh_skirt.get_meta("local_pts")
	var sz: Vector2 = _mesh_skirt.get_meta("part_size")
	var out_v: PackedVector2Array = PackedVector2Array()
	out_v.resize(pts.size())

	for i: int in range(pts.size()):
		var p: Vector2 = pts[i]
		var u: float = p.x / maxf(1.0, sz.x)
		var v: float = clampf((p.y - piv.y) / maxf(1.0, sz.y - piv.y), 0.0, 1.0)
		var vq: float = v * v
		var s_dx: float = lerpf(-back_kick, front_push, smoothstep(0.15, 0.85, u)) * vq
		var r_dx: float = sin(wave_clock * TAU * 1.35 - v * 3.2 + u * 4.0) * 7.0 * vq
		var lift_dy: float = -absf(s_dx) * 0.15 * v
		out_v[i] = (p - piv) + Vector2(s_dx + r_dx, lift_dy)

	_mesh_skirt.polygon = out_v


func _deform_ribbons(tie_pos: Vector2, trail_px: float, wave_clock: float) -> void:
	if _mesh_ribbons == null:
		return
	_mesh_ribbons.position = tie_pos
	var rmeta: Dictionary = _parts_meta["ribbons"] as Dictionary
	var piv_a: Array = rmeta["pivot"] as Array
	var piv: Vector2 = Vector2(float(piv_a[0]), float(piv_a[1]))
	var pts: PackedVector2Array = _mesh_ribbons.get_meta("local_pts")
	var sz: Vector2 = _mesh_ribbons.get_meta("part_size")
	var out_v: PackedVector2Array = PackedVector2Array()
	out_v.resize(pts.size())

	for i: int in range(pts.size()):
		var p: Vector2 = pts[i]
		var v: float = clampf((p.y - piv.y) / maxf(1.0, sz.y - piv.y), 0.0, 1.0)
		var side_ph: float = 0.0 if p.x < piv.x else 1.1
		var wx: float = -trail_px * pow(v, 1.45) + sin(wave_clock * TAU * 1.4 - v * 4.0 + side_ph) * 16.0 * pow(v, 1.3)
		var wy: float = -absf(wx) * 0.12 * v
		out_v[i] = (p - piv) + Vector2(wx, wy)

	_mesh_ribbons.polygon = out_v


func apply_state(
	lookup_key: String,
	anim_timer: float,
	pulse_clock: float,
	flipped_left: bool,
	use_back: bool,
	step_dt: float,
	reduced_motion: bool
) -> void:
	if _sub_vp == null or _rig_root == null:
		return

	var pose_sig: String = "%s|%.3f|%.3f|%d|%d|%d" % [
		lookup_key,
		anim_timer,
		pulse_clock,
		1 if flipped_left else 0,
		1 if use_back else 0,
		1 if reduced_motion else 0,
	]
	if not is_inside_tree():
		_sub_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	elif _warmup_frames > 0:
		_warmup_frames -= 1
		_sub_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_last_pose_sig = pose_sig
	elif step_dt <= 0.0 and pose_sig == _last_pose_sig:
		_sub_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	else:
		_last_pose_sig = pose_sig
		_sub_vp.render_target_update_mode = SubViewport.UPDATE_ONCE

	var flip_sign: float = -1.0 if flipped_left else 1.0
	_rig_root.scale = Vector2(flip_sign * SS, SS)
	for ci: CanvasItem in _all_part_items:
		var sm: ShaderMaterial = ci.material as ShaderMaterial
		if sm != null:
			sm.set_shader_parameter("flip_nx", flip_sign)

	var eff_back: bool = use_back and _has_back_facing
	var torso_key: String = "torso_ne" if eff_back else "torso"
	var head_key: String = "head_ne" if eff_back else "head"
	var skirt_key: String = "skirt_ne" if eff_back else "skirt"

	_apply_sprite_part_key(_torso_spr, torso_key)
	_apply_sprite_part_key(_head_spr, head_key)

	# Reparent back_prop, arms/weapons & ribbons between SE (front-oblique) and NE (back-oblique)!
	if _back_prop_spr != null:
		var bmeta: Dictionary = _parts_meta["back_prop"] as Dictionary
		var target_parent: Node2D = _over_back_layer if eff_back else _back_torso_layer
		if _back_prop_spr.get_parent() != target_parent:
			_back_prop_spr.get_parent().remove_child(_back_prop_spr)
			target_parent.add_child(_back_prop_spr)
		var bpos_a: Array = (bmeta["pos_ne"] if eff_back else bmeta["pos"]) as Array
		_back_prop_spr.position = Vector2(float(bpos_a[0]), float(bpos_a[1]))
		_back_prop_spr.rotation_degrees = float(bmeta["rot_ne"] if eff_back else bmeta["rot"])

	# When facing away NE, both arms and main-hand weapon are forward of the chest (behind torso_ne & back_prop)!
	var arm_r_parent: Node2D = _back_torso_layer if eff_back else _front_torso_layer
	if _weapon_spr != null and _weapon_spr.get_parent() != arm_r_parent:
		_weapon_spr.get_parent().remove_child(_weapon_spr)
		arm_r_parent.add_child(_weapon_spr)
	if _mesh_arm_r != null and _mesh_arm_r.get_parent() != arm_r_parent:
		_mesh_arm_r.get_parent().remove_child(_mesh_arm_r)
		arm_r_parent.add_child(_mesh_arm_r)

	if _mesh_ribbons != null:
		var rmeta_vis: Dictionary = _parts_meta["ribbons"] as Dictionary
		var r_anchor: String = str(rmeta_vis.get("anchor", "crown"))
		var hide_ne: bool = bool(rmeta_vis.get("hide_ne", false))
		_mesh_ribbons.visible = not (eff_back and hide_ne)
		var r_parent: Node2D = _over_back_layer if (eff_back and r_anchor == "crown") else _back_torso_layer
		if _mesh_ribbons.get_parent() != r_parent:
			_mesh_ribbons.get_parent().remove_child(_mesh_ribbons)
			r_parent.add_child(_mesh_ribbons)
		# Keep back_prop (sword-box / cape / basket) above headband ribbons when both share _over_back_layer
		if eff_back and r_parent == _over_back_layer and _back_prop_spr != null and _back_prop_spr.get_parent() == _over_back_layer:
			_over_back_layer.move_child(_mesh_ribbons, 0)

	var tmeta: Dictionary = _parts_meta[torso_key] as Dictionary
	var t_sc_val: Variant = tmeta["scale"]
	var t_scx: float = 0.22
	var t_scy: float = 0.22
	if t_sc_val is Array:
		var tsa: Array = t_sc_val as Array
		t_scx = float(tsa[0])
		t_scy = float(tsa[1])
	else:
		t_scx = float(t_sc_val)
		t_scy = t_scx
	var t_piv: Array = tmeta["pivot"] as Array
	var t_neck: Array = tmeta["neck"] as Array
	var t_shr: Array = tmeta["sh_r"] as Array
	var t_shl: Array = tmeta["sh_l"] as Array

	var neck_pos: Vector2 = Vector2((float(t_neck[0]) - float(t_piv[0])) * t_scx, (float(t_neck[1]) - float(t_piv[1])) * t_scy)
	var shr_pos: Vector2 = Vector2((float(t_shr[0]) - float(t_piv[0])) * t_scx, (float(t_shr[1]) - float(t_piv[1])) * t_scy)
	var shl_pos: Vector2 = Vector2((float(t_shl[0]) - float(t_piv[0])) * t_scx, (float(t_shl[1]) - float(t_piv[1])) * t_scy)
	if eff_back:
		# Viewed from behind (NE), anatomical right shoulder is on +X (t_shl) and left shoulder is on -X (t_shr)!
		var tmp_sh: Vector2 = shr_pos
		shr_pos = shl_pos
		shl_pos = tmp_sh + Vector2(3.0, 1.5)
		if rig_id == "pei_zhao" and _head_pivot.get_index() < _over_back_layer.get_index():
			_front_torso_layer.move_child(_head_pivot, _over_back_layer.get_index())
	elif _head_pivot.get_index() > _over_back_layer.get_index():
		_front_torso_layer.move_child(_head_pivot, _over_back_layer.get_index())

	_pelvis.position = Vector2(0.0, _base_pelvis_y)
	_pelvis.rotation_degrees = 0.0
	_head_pivot.position = neck_pos
	_head_pivot.rotation_degrees = 0.0

	var torso_rot: float = 0.0
	var f_hip: float = -8.0
	var f_knee: float = 6.0
	var f_ank: float = -2.0
	var b_hip: float = 9.0
	var b_knee: float = 5.0
	var b_ank: float = -6.0
	var leg_back_origin: Vector2 = Vector2(-6.5, -2.5)
	var leg_front_origin: Vector2 = Vector2(5.5, 2.0)

	var ar_sh: float = 2.0
	var ar_elb: float = 2.0
	var al_sh: float = -2.0
	var al_elb: float = 4.0

	var wp_base_rot: float = float((_parts_meta["weapon"] as Dictionary).get("base_rot", 32.0)) if _parts_meta.has("weapon") else 0.0
	var wp_rot: float = wp_base_rot
	var sk_front: float = 8.0
	var sk_back: float = 7.0
	var rib_trail: float = 14.0
	var wave_t: float = 0.0 if reduced_motion else pulse_clock * 0.55

	var is_idle: bool = lookup_key.begins_with("idle")
	var is_run: bool = lookup_key.begins_with("run")
	var is_cast_pose: bool = (lookup_key == "cast_loop" or lookup_key == "cast_release") and not eff_back

	if is_idle:
		# Subtle phase offset by rig style so party trio breathes asynchronously & naturally
		var ph_off: float = 1.1 if _style == "greatsword" else (2.3 if _style == "healer" else 0.0)
		var br: float = 0.0 if reduced_motion else sin(pulse_clock * 2.2 + ph_off)
		var base_lean: float = -1.2 if _style == "greatsword" else (1.0 if _style == "healer" else 0.4)
		_pelvis.position.y = _base_pelvis_y - br * 0.75
		torso_rot = base_lean + br * 0.85
		_head_pivot.rotation_degrees = -base_lean * 0.6 - br * 0.75
		ar_sh = (0.0 if _style == "greatsword" else 2.5) + br * 1.5
		ar_elb = 2.0 - br * 1.2
		al_sh = -3.0 - br * 1.6
		al_elb = 4.0 + br * 1.2
		wp_rot = wp_base_rot + br * 1.4
		sk_front = 8.0 + br * 2.0
		sk_back = 7.0 - br * 1.8
		rib_trail = 14.0 + br * 4.0

	elif is_run:
		# Synchronize stride cycle 1:1 with BattleActor 6-frame run cycle (6 frames / 10.6 fps = 0.566s)
		var cyc_sec: float = 6.0 / 10.6
		var ph: float = (anim_timer / cyc_sec) * TAU
		var sw: float = sin(ph)
		var sw_opp: float = sin(ph + PI)
		var bounce: float = 0.0 if reduced_motion else absf(cos(ph)) * 2.6

		leg_back_origin = Vector2(-4.5, -1.0)
		leg_front_origin = Vector2(3.5, 1.8)
		_pelvis.position = Vector2(0.0, _base_pelvis_y + 1.4 - bounce)
		_pelvis.rotation_degrees = 1.8 + sw * 1.6
		torso_rot = 3.8 - sw * 2.2
		_head_pivot.rotation_degrees = -2.8 + sw * 1.2

		f_hip = -sw * 27.0
		f_knee = (maxf(5.0, -cos(ph) * 43.0) if cos(ph) < 0.0 else 6.0 + absf(sw) * 7.0)
		f_ank = clampf(-f_hip * 0.35 - f_knee * 0.25, -18.0, 18.0)

		b_hip = -sw_opp * 27.0
		b_knee = (maxf(5.0, -cos(ph + PI) * 43.0) if cos(ph + PI) < 0.0 else 6.0 + absf(sw_opp) * 7.0)
		b_ank = clampf(-b_hip * 0.35 - b_knee * 0.25, -18.0, 18.0)

		var arm_amp: float = 10.0 if _style.begins_with("npc") else 22.0
		al_sh = -sw * arm_amp
		al_elb = 6.0 + maxf(0.0, -sw) * 14.0
		ar_sh = 6.0 + sw * arm_amp
		ar_elb = 6.0 + maxf(0.0, -sw) * 12.0
		wp_rot = wp_base_rot + 4.0 + sw * 12.0

		sk_front = 12.0 + maxf(0.0, maxf(-f_hip, -b_hip)) * 1.40
		sk_back = 13.0 + maxf(0.0, maxf(f_hip, b_hip)) * 1.30
		rib_trail = 34.0
		wave_t = anim_timer * 1.8

	elif lookup_key == "attack_1":
		var u: float = clampf(anim_timer / 0.40, 0.0, 1.0)
		var thrust: float = sin(clampf((u - 0.12) / 0.56, 0.0, 1.0) * PI)
		var coil: float = sin(clampf(u / 0.22, 0.0, 1.0) * PI) if u < 0.22 else 0.0

		_pelvis.position = Vector2(thrust * 10.0 - coil * 4.0, _base_pelvis_y + thrust * 6.5)
		_pelvis.rotation_degrees = 7.0 * thrust - 4.0 * coil
		torso_rot = 11.0 * thrust - 7.0 * coil
		_head_pivot.rotation_degrees = -12.0 * thrust + 5.0 * coil

		b_hip = 32.0 * thrust - 8.0 * coil
		b_knee = 10.0 + 8.0 * thrust
		b_ank = -16.0 * thrust
		f_hip = -38.0 * thrust + 10.0 * coil
		f_knee = 44.0 * thrust + 8.0
		f_ank = -6.0

		if _style == "healer":
			ar_sh = lerpf(4.0, -48.0, thrust)
			ar_elb = lerpf(2.0, -18.0, thrust)
			al_sh = lerpf(-4.0, -28.0, thrust)
		elif _style == "staff":
			al_sh = lerpf(-6.0, -54.0, thrust) + coil * 24.0
			ar_sh = lerpf(8.0, 34.0, thrust)
			wp_rot = lerpf(wp_base_rot, 42.0, thrust) - coil * 22.0
		else:
			al_sh = lerpf(-4.0, 32.0, thrust)
			al_elb = lerpf(4.0, 18.0, thrust)
			ar_sh = lerpf(10.0, -54.0, thrust) + coil * 24.0
			ar_elb = lerpf(12.0, -20.0, thrust) + coil * 16.0
			wp_rot = lerpf(wp_base_rot, -4.0, thrust) + coil * 26.0

		sk_front = 14.0 + 50.0 * thrust
		sk_back = 15.0 + 44.0 * thrust
		rib_trail = 26.0 + 58.0 * thrust
		wave_t = anim_timer * 2.2

	elif lookup_key == "attack_2":
		# Wide sweeping overhead-to-diagonal martial cleave (横扫千军)
		var u2: float = clampf(anim_timer / 0.42, 0.0, 1.0)
		var raise: float = sin(clampf(u2 / 0.34, 0.0, 1.0) * PI) if u2 < 0.34 else 0.0
		var cleave: float = sin(clampf((u2 - 0.24) / 0.62, 0.0, 1.0) * PI)

		_pelvis.position = Vector2(cleave * 9.0 - raise * 5.0, _base_pelvis_y + cleave * 7.5 - raise * 3.0)
		torso_rot = 15.0 * cleave - 12.0 * raise
		_head_pivot.rotation_degrees = -14.0 * cleave + 10.0 * raise

		b_hip = 30.0 * cleave
		b_knee = 14.0
		f_hip = -36.0 * cleave + 14.0 * raise
		f_knee = 42.0 * cleave + 10.0

		ar_sh = -76.0 * raise + 28.0 * cleave
		ar_elb = -24.0 * raise + 12.0 * cleave
		al_sh = 34.0 * cleave - 18.0 * raise
		wp_rot = lerpf(wp_base_rot, -58.0, raise) + cleave * 52.0

		sk_front = 16.0 + 48.0 * cleave
		sk_back = 16.0 + 46.0 * cleave
		rib_trail = 32.0 + 54.0 * cleave
		wave_t = anim_timer * 2.2

	elif lookup_key == "cast_loop":
		var cp: float = 0.0 if reduced_motion else sin(pulse_clock * 5.2)
		_pelvis.position = Vector2(0.0, _base_pelvis_y - 2.5 - cp * 1.6)
		torso_rot = -3.0 + cp * 1.4
		_head_pivot.rotation_degrees = -3.5 - cp * 1.2
		ar_sh = -36.0 + cp * 4.5
		ar_elb = -28.0 + cp * 3.5
		al_sh = -18.0 - cp * 4.5
		al_elb = -12.0 - cp * 3.0
		wp_rot = wp_base_rot - 36.0 + cp * 5.0
		sk_front = 16.0 + cp * 5.0
		sk_back = 16.0 - cp * 5.0
		rib_trail = 32.0 + cp * 8.0
		wave_t = pulse_clock * 1.3

	elif lookup_key == "cast_release":
		var ur: float = clampf(anim_timer / 0.36, 0.0, 1.0)
		var push: float = sin(ur * PI)
		_pelvis.position = Vector2(push * 7.0, _base_pelvis_y + push * 3.5)
		torso_rot = 9.0 * push
		_head_pivot.rotation_degrees = -9.0 * push
		b_hip = 22.0 * push
		f_hip = -26.0 * push
		f_knee = 30.0 * push + 6.0
		ar_sh = -52.0 * push
		ar_elb = -16.0 * push
		al_sh = -32.0 * push
		al_elb = -8.0 * push
		wp_rot = wp_base_rot - 24.0 * push
		sk_front = 16.0 + 42.0 * push
		sk_back = 18.0 + 38.0 * push
		rib_trail = 46.0 * push + 18.0

	elif lookup_key == "hit":
		var uh: float = clampf(1.0 - anim_timer / 0.28, 0.0, 1.0)
		_pelvis.position = Vector2(-5.5 * uh, _base_pelvis_y + 3.0 * uh)
		torso_rot = -12.0 * uh
		_head_pivot.rotation_degrees = 14.0 * uh
		f_hip = 12.0 * uh
		f_knee = 18.0 * uh + 6.0
		ar_sh = -26.0 * uh
		al_sh = 18.0 * uh
		sk_front = 22.0 * uh + 8.0
		rib_trail = -12.0 * uh

	elif lookup_key == "down":
		# Wounded one-knee martial kneel (单膝跪地拄剑)
		_pelvis.position = Vector2(-2.0, _base_pelvis_y + 24.0)
		_pelvis.rotation_degrees = 6.0
		torso_rot = 18.0
		_head_pivot.rotation_degrees = 12.0
		b_hip = 42.0
		b_knee = 58.0
		b_ank = 14.0
		f_hip = -56.0
		f_knee = 72.0
		f_ank = -14.0
		ar_sh = 14.0
		ar_elb = 12.0
		al_sh = 18.0
		wp_rot = 68.0
		sk_front = 32.0
		sk_back = 24.0
		rib_trail = 10.0

	_back_torso_layer.rotation_degrees = torso_rot
	_front_torso_layer.rotation_degrees = torso_rot

	var b_sole: Vector2 = _deform_leg(_mesh_leg_back, leg_back_origin, b_hip, b_knee, b_ank)
	var f_sole: Vector2 = _deform_leg(_mesh_leg_front, leg_front_origin, f_hip, f_knee, f_ank)
	back_sole_local = Vector2((_pelvis.position.x + b_sole.x) * flip_sign, clampf(_pelvis.position.y + b_sole.y, -14.0, 6.0))
	front_sole_local = Vector2((_pelvis.position.x + f_sole.x) * flip_sign, clampf(_pelvis.position.y + f_sole.y, -14.0, 6.0))
	_deform_skirt(skirt_key, Vector2(0.0, -2.0), sk_front, sk_back, wave_t)

	var fist_l_pos: Vector2 = shl_pos
	var use_cast_arm_l: bool = is_cast_pose and (_mesh_arm_l_cast != null)
	if _mesh_arm_l_cast != null:
		_mesh_arm_l_cast.visible = use_cast_arm_l
	if _mesh_arm_l != null:
		_mesh_arm_l.visible = not use_cast_arm_l
	if use_cast_arm_l:
		fist_l_pos = _deform_arm(_mesh_arm_l_cast, "arm_l_cast", shl_pos, al_sh, al_elb)
	elif _mesh_arm_l != null:
		fist_l_pos = _deform_arm(_mesh_arm_l, "arm_l", shl_pos, al_sh, al_elb)
		if _offhand_weapon_spr != null:
			_offhand_weapon_spr.position = fist_l_pos
			_offhand_weapon_spr.rotation_degrees = wp_rot if _style == "staff" else (-22.0 + al_sh * 0.6)

	var fist_r_pos: Vector2 = shr_pos
	if _mesh_arm_r != null:
		fist_r_pos = _deform_arm(_mesh_arm_r, "arm_r", shr_pos, ar_sh, ar_elb)
		if _weapon_spr != null:
			_weapon_spr.position = fist_r_pos
			_weapon_spr.rotation_degrees = wp_rot

	if _mesh_ribbons != null and _mesh_ribbons.visible:
		var r_anch: String = str((_parts_meta["ribbons"] as Dictionary).get("anchor", "crown"))
		var tie_off: Vector2 = (
			Vector2(-4.0, -3.0)
			if r_anch == "waist"
			else (_head_pivot.position + Transform2D(_head_pivot.rotation, Vector2.ZERO) * Vector2(-6.0, -23.0))
		)
		_deform_ribbons(tie_off, rib_trail, wave_t)

	# Compute live world-scale anchor points relative to FeetOrigin (0, 0) for VFX spawning!
	var torso_xf: Transform2D = Transform2D(deg_to_rad(torso_rot), _pelvis.position)
	var hand_pt: Vector2 = torso_xf * (fist_l_pos if _style == "staff" else fist_r_pos)
	_live_hand_pos = hand_pt
	if _weapon_spr != null:
		var reach: float = 46.0 if _style == "sword" or _style == "greatsword" else 24.0
		_live_weapon_tip = hand_pt + Vector2.RIGHT.rotated(deg_to_rad(torso_rot + wp_rot)) * reach
	elif _style == "staff" and _offhand_weapon_spr != null:
		_live_weapon_tip = hand_pt + Vector2.UP.rotated(deg_to_rad(torso_rot + wp_rot)) * 42.0
	else:
		_live_weapon_tip = hand_pt + Vector2(14.0, -8.0)
