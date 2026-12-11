class_name PaintedBackdrop3D
extends Node3D
## TA-10 / Painted Backdrop Spike Runtime Compositor (`project/src/presentation/world3d/painted/`).
## Implements Spec Sections 2.1 - 2.6:
## - 2.1 `painted_projection.gdshader` 1:1 map-pixel projection on all proxy geometry (`cast_shadow = OFF`)
## - 2.2 Ground proxies (terrain + water) and Occluder proxies (`"card"` vertical baseline cards & `"mesh"` 3D proxies)
## - 2.3 Scene switches (hides legacy procedural/Tripo building & botany visible meshes, disables roof_occluders fade,
##       logs stderr fallback when zone has no painted assets without showing player popups)
## - 2.4 Zone light/shadow matching (`sun_dir`, `sun_color`, `ambient_color`, `shadow_tint`) + +-30% underfoot local light probe
## - 2.5 Dual low-res SubViewport occluded character silhouette (`gl_compatibility` without stencil buffer)
## - 2.6 Dynamic overlays (`water` <=3px, `flicker` 0.5-2Hz synced to OmniLight3D, `sway` <=2px)

const METERS_PER_PX: float = 1.0 / 62.0
const SIN_PITCH: float = 0.573576436
const COS_PITCH: float = 0.819152044

const LAYER_MAIN_3D: int = 1
const LAYER_SIL_PROXY_BLACK: int = 4
const LAYER_SIL_ACTOR_WHITE: int = 8

var zone_id: String = ""
var is_loaded: bool = false
var is_active: bool = false
var overlays_enabled: bool = true

var _stage: Node = null
var _proj_shader: Shader = null
var _sil_2d_shader: Shader = null
var _sil_black_shader: Shader = null
var _sil_white_shader: Shader = null
var _sil_white_mat: ShaderMaterial = null

var _backdrop_tex: Texture2D = null
var _origin_px: Vector2 = Vector2.ZERO
var _size_px: Vector2 = Vector2(2400.0, 1400.0)

var _shared_ground_mat: ShaderMaterial = null
var _all_proj_mats: Array[ShaderMaterial] = []
var _spawned_proxy_nodes: Array[Node3D] = []
var _sil_nodes_by_occ_id: Dictionary = {} # occ_id (String) -> Array[MeshInstance3D]
var _saved_mesh_states: Array[Dictionary] = []

# Saved legacy lighting/material state for instant KEY_F9 debug A/B toggle
var _saved_sun_xform: Transform3D = Transform3D.IDENTITY
var _saved_sun_col: Color = Color.WHITE
var _saved_sun_energy: float = 1.32
var _saved_amb_col: Color = Color(0.38, 0.54, 0.68)
var _saved_amb_energy: float = 0.22
var _saved_bg_col: Color = Color(0.75, 0.77, 0.71)
var _saved_tonemap_mode: Environment.ToneMapper = Environment.TONE_MAPPER_FILMIC
var _saved_tonemap_exposure: float = 1.04
var _saved_tonemap_white: float = 4.2
var _saved_display_mat: Material = null
var _composite_display_mat: ShaderMaterial = null

var _zone_sun_dir: Vector3 = Vector3(0.4557, -0.7547, 0.4719)
var _zone_sun_col: Color = Color(1.0, 0.93, 0.80)
var _zone_amb_col: Color = Color(0.38, 0.54, 0.68)
var _zone_shadow_tint: Color = Color(0.42, 0.47, 0.52)

# Dual low-res SubViewports for occluded character silhouette (Spec 2.5)
var _vp_mask_full: SubViewport = null
var _vp_mask_vis: SubViewport = null
var _cam_mask_full: Camera3D = null
var _cam_mask_vis: Camera3D = null
var _mask_env: Environment = null
var _actor_sil_meshes: Dictionary = {} # actor3d instance_id (int) -> MeshInstance3D

# Downsampled 120x70 smoothed backdrop image for +-30% underfoot local light sampling (Spec 2.4)
var _light_probe_img: Image = null
var _light_probe_sat_img: Image = null
var _ref_ground_luma: float = 0.52
var _ref_ground_rgb: Vector3 = Vector3(0.52, 0.54, 0.50)
var _ref_chromatic_sat: float = 0.24

# Exact set of snapshotted MeshInstance3D ids that act as ground/mesh projection proxies (guarantees 100% symmetric F9 toggle)
var _snapshotted_mesh_ids: Dictionary = {}
var _kept_proj_meshes: Dictionary = {}

# P0-2a Painted static interactable LUT & highlight state
var _interact_lut_tex: Texture2D = null
var _interact_lut_img: Image = null
var _interact_index_by_id: Dictionary = {} # id_str -> int (1..8)
var _interact_id_by_index: Dictionary = {} # int (1..8) -> id_str

var _anim_clock: float = 0.0
var _flicker_gain: float = 1.0
var _last_zoom_detail_w: float = -1.0


func setup_for_stage(
	stage_node: Node,
	p_zone_id: String,
	override_cfg: Dictionary = {},
	override_textures: Dictionary = {}
) -> bool:
	cleanup_painted_backdrop()
	_stage = stage_node
	zone_id = p_zone_id

	var cfg: Dictionary = override_cfg
	var base_dir: String = "res://assets/painted_bg/" + p_zone_id + "/"
	if cfg.is_empty():
		var json_path: String = "res://data/painted_bg/%s.json" % p_zone_id
		if not FileAccess.file_exists(json_path):
			printerr("[PaintedBackdrop3D] Missing config '%s' for zone '%s'; falling back to legacy 3D." % [json_path, p_zone_id])
			return false
		var raw_txt: String = FileAccess.get_file_as_string(json_path)
		var parsed: Variant = JSON.parse_string(raw_txt)
		if not (parsed is Dictionary):
			printerr("[PaintedBackdrop3D] Invalid JSON in '%s'; falling back to legacy 3D." % json_path)
			return false
		cfg = parsed as Dictionary

	if not bool(cfg.get("enabled", true)):
		printerr("[PaintedBackdrop3D] Painted backdrop disabled in config for zone '%s'; using legacy 3D." % p_zone_id)
		return false

	var bd_path: String = str(cfg.get("backdrop", ""))
	if bd_path != "" and bd_path.get_base_dir() != "":
		base_dir = bd_path.get_base_dir() + "/"
	_backdrop_tex = _resolve_tex(bd_path, "", override_textures)
	if _backdrop_tex == null:
		printerr("[PaintedBackdrop3D] Missing backdrop texture '%s' for zone '%s'; falling back to legacy 3D." % [bd_path, p_zone_id])
		return false

	var orig_arr: Array = cfg.get("origin_px", [0.0, 0.0]) as Array
	var size_arr: Array = cfg.get("size_px", [2400.0, 1400.0]) as Array
	if orig_arr.size() >= 2:
		_origin_px = Vector2(float(orig_arr[0]), float(orig_arr[1]))
	if size_arr.size() >= 2:
		_size_px = Vector2(maxf(1.0, float(size_arr[0])), maxf(1.0, float(size_arr[1])))

	_ensure_shaders()
	_build_local_light_probe(_backdrop_tex)
	_parse_light_config(cfg.get("light", {}) as Dictionary)
	_parse_painted_interactables(cfg, base_dir, override_textures)

	var overlay_tex_map: Dictionary = _load_overlay_masks(cfg.get("overlays", []) as Array, base_dir, override_textures)
	_save_stage_lighting_and_display()
	_init_silhouette_viewports()
	_build_proxies(cfg.get("occluders", []) as Array, base_dir, override_textures, overlay_tex_map)

	is_loaded = true
	set_active_mode(true)
	return true


static var _tex_cache: Dictionary = {} # res_path -> Texture2D
static var _prewarmed_zones: Dictionary = {} # zone_id -> true
static var _threaded_paths: Dictionary = {} # res_path -> true


static func prewarm_zone_async(target_zone_id: String) -> void:
	if target_zone_id == "" or _prewarmed_zones.has(target_zone_id) or OS.has_feature("web"):
		return
	var json_path: String = "res://data/painted_bg/%s.json" % target_zone_id
	if not FileAccess.file_exists(json_path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if not (parsed is Dictionary):
		return
	var cfg := parsed as Dictionary
	if not bool(cfg.get("enabled", true)):
		return
	_prewarmed_zones[target_zone_id] = true
	var bd_path: String = str(cfg.get("backdrop", ""))
	var base_dir: String = (bd_path.get_base_dir() + "/") if (bd_path != "" and bd_path.get_base_dir() != "") else ("res://assets/painted_bg/" + target_zone_id + "/")
	var req_paths: Array[String] = []
	if bd_path != "":
		req_paths.append(bd_path)
	var ilut: String = str(cfg.get("interact_lut", ""))
	if ilut != "":
		req_paths.append(ilut if ilut.begins_with("res://") else (base_dir + ilut))
	for ov_v: Variant in (cfg.get("overlays", []) as Array):
		if ov_v is Dictionary:
			var om: String = str((ov_v as Dictionary).get("mask", ""))
			if om != "":
				req_paths.append(om if om.begins_with("res://") else (base_dir + om))
	for occ_v: Variant in (cfg.get("occluders", []) as Array):
		if occ_v is Dictionary:
			var occ := occ_v as Dictionary
			var oc_cat: String = str(occ.get("category", "")).to_lower()
			var oc_px: String = str(occ.get("proxy", "card"))
			if oc_px != "card" and oc_cat != "tree" and oc_cat != "bamboo" and oc_cat != "painted_interactable":
				continue
			var pm: String = str(occ.get("mask", ""))
			if pm != "":
				req_paths.append(pm if pm.begins_with("res://") else (base_dir + pm))
	for rp: String in req_paths:
		if _tex_cache.has(rp) or _threaded_paths.has(rp):
			continue
		if rp.begins_with("res://") and ResourceLoader.exists(rp):
			var err: Error = ResourceLoader.load_threaded_request(rp, "Texture2D", false)
			if err == OK:
				_threaded_paths[rp] = true


func _resolve_tex(path_or_rel: String, base_dir: String, overrides: Dictionary, srgb_color: bool = true) -> Texture2D:
	if path_or_rel == "":
		return null
	if overrides.has(path_or_rel) and overrides[path_or_rel] is Texture2D:
		return overrides[path_or_rel] as Texture2D
	var full_p: String = path_or_rel
	if not path_or_rel.begins_with("res://") and not path_or_rel.begins_with("/"):
		full_p = base_dir + path_or_rel
	if overrides.has(full_p) and overrides[full_p] is Texture2D:
		return overrides[full_p] as Texture2D
	if _tex_cache.has(full_p):
		return _tex_cache[full_p] as Texture2D
	if full_p.begins_with("res://") and ResourceLoader.exists(full_p):
		var tex: Texture2D = null
		if _threaded_paths.has(full_p):
			var st_th: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(full_p)
			if st_th == ResourceLoader.THREAD_LOAD_LOADED or st_th == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				tex = ResourceLoader.load_threaded_get(full_p) as Texture2D
			_threaded_paths.erase(full_p)
		if tex == null:
			tex = load(full_p) as Texture2D
		if tex != null:
			_tex_cache[full_p] = tex
		return tex
	if FileAccess.file_exists(full_p):
		var im: Image = Image.load_from_file(full_p)
		if im != null and not im.is_empty():
			if srgb_color:
				im.generate_mipmaps()
			return ImageTexture.create_from_image(im)
	return null


func _parse_painted_interactables(cfg: Dictionary, base_dir: String, overrides: Dictionary) -> void:
	_interact_lut_tex = null
	_interact_lut_img = null
	_interact_index_by_id.clear()
	_interact_id_by_index.clear()
	var lut_p: String = str(cfg.get("interact_lut", ""))
	if lut_p != "":
		_interact_lut_tex = _resolve_tex(lut_p, base_dir, overrides, false)
		if _interact_lut_tex != null:
			var raw_im: Image = _interact_lut_tex.get_image()
			if raw_im != null and not raw_im.is_empty():
				if raw_im.is_compressed():
					raw_im.decompress()
				_interact_lut_img = raw_im
	var raw_i: Variant = cfg.get("interactables", [])
	if raw_i is Array:
		for item_v: Variant in (raw_i as Array):
			if item_v is Dictionary:
				var d := item_v as Dictionary
				var iid: String = str(d.get("id", ""))
				var idx: int = int(d.get("index", 0))
				if iid != "" and idx >= 1 and idx <= 8:
					_interact_index_by_id[iid] = idx
					_interact_id_by_index[idx] = iid
	elif raw_i is Dictionary:
		var dm := raw_i as Dictionary
		for k_v: Variant in dm.keys():
			var iid2: String = str(k_v)
			var val: Variant = dm[k_v]
			var idx2: int = int((val as Dictionary).get("index", 0)) if (val is Dictionary) else int(val)
			if iid2 != "" and idx2 >= 1 and idx2 <= 8:
				_interact_index_by_id[iid2] = idx2
				_interact_id_by_index[idx2] = iid2


func sample_painted_interactable_id_at(world_pt: Vector2) -> String:
	if not is_loaded or not is_active or _interact_lut_img == null or _interact_id_by_index.is_empty():
		return ""
	var u: float = (world_pt.x - _origin_px.x) / maxf(1.0, _size_px.x)
	var v: float = (world_pt.y - _origin_px.y) / maxf(1.0, _size_px.y)
	if u < 0.0 or u > 1.0 or v < 0.0 or v > 1.0:
		return ""
	var iw: int = _interact_lut_img.get_width()
	var ih: int = _interact_lut_img.get_height()
	if iw <= 0 or ih <= 0:
		return ""
	var px: int = clampi(int(floor(u * float(iw))), 0, iw - 1)
	var py: int = clampi(int(floor(v * float(ih))), 0, ih - 1)
	for off: Vector2i in [Vector2i(0, 0), Vector2i(-3, 0), Vector2i(3, 0), Vector2i(0, -3), Vector2i(0, 3)]:
		var sx: int = clampi(px + off.x, 0, iw - 1)
		var sy: int = clampi(py + off.y, 0, ih - 1)
		var r_idx: int = int(round((_interact_lut_img.get_pixel(sx, sy).r * 255.0) / 32.0))
		if r_idx >= 1 and r_idx <= 8 and _interact_id_by_index.has(r_idx):
			return str(_interact_id_by_index[r_idx])
	return ""


func _ensure_shaders() -> void:
	if _proj_shader == null:
		_proj_shader = load("res://src/presentation/shaders_3d/painted_projection.gdshader") as Shader
	if _sil_2d_shader == null:
		_sil_2d_shader = load("res://src/presentation/shaders_3d/stage_silhouette_composite_2d.gdshader") as Shader
	if _sil_black_shader == null:
		_sil_black_shader = Shader.new()
		_sil_black_shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled;
const float METERS_PER_PX = 1.0 / 62.0;
const float SIN_PITCH = 0.573576436;
const float COS_PITCH = 0.819152044;
uniform vec2 bg_origin_px = vec2(0.0, 0.0);
uniform vec2 bg_size_px = vec2(2400.0, 1400.0);
uniform bool use_mask = false;
uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform float mask_threshold = 0.45;
uniform float min_world_y = -99.0;
uniform bool use_contact_skirt_discard = false;
uniform bool has_alpha_tex = false;
uniform sampler2D alpha_tex : filter_linear;
uniform float alpha_cutoff = 0.38;
varying vec3 v_wpos;
varying float v_col_a;
void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_col_a = COLOR.a;
}
void fragment() {
	if (v_wpos.y <= min_world_y) {
		discard;
	}
	if (use_contact_skirt_discard && v_col_a < 0.09) {
		discard;
	}
	if (has_alpha_tex) {
		if (texture(alpha_tex, UV).a < alpha_cutoff) {
			discard;
		}
	}
	if (use_mask) {
		vec2 map_px = vec2(v_wpos.x, v_wpos.z * SIN_PITCH - v_wpos.y * COS_PITCH) / METERS_PER_PX;
		vec2 uv = clamp((map_px - bg_origin_px) / max(bg_size_px, vec2(1.0)), vec2(0.0), vec2(1.0));
		if (texture(mask_tex, uv).r < mask_threshold) {
			discard;
		}
	}
	ALBEDO = vec3(0.0);
}
"""
	if _sil_white_shader == null:
		_sil_white_shader = Shader.new()
		_sil_white_shader.code = """
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, fog_disabled;
void fragment() {
	ALBEDO = vec3(1.0);
}
"""
		_sil_white_mat = ShaderMaterial.new()
		_sil_white_mat.shader = _sil_white_shader


func _make_projection_material(
	mask_tex: Texture2D,
	overlay_tex_map: Dictionary,
	min_world_y: float = -99.0,
	use_contact_skirt_discard: bool = false,
	alpha_tex: Texture2D = null,
	alpha_cutoff: float = 0.38
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _proj_shader
	mat.set_shader_parameter("backdrop_tex", _backdrop_tex)
	mat.set_shader_parameter("bg_origin_px", _origin_px)
	mat.set_shader_parameter("bg_size_px", _size_px)
	mat.set_shader_parameter("enable_overlays", overlays_enabled)
	if mask_tex != null:
		mat.set_shader_parameter("use_mask", true)
		mat.set_shader_parameter("mask_tex", mask_tex)
	else:
		mat.set_shader_parameter("use_mask", false)
	mat.set_shader_parameter("min_world_y", min_world_y)
	mat.set_shader_parameter("use_contact_skirt_discard", use_contact_skirt_discard)
	if alpha_tex != null:
		mat.set_shader_parameter("has_alpha_tex", true)
		mat.set_shader_parameter("alpha_tex", alpha_tex)
		mat.set_shader_parameter("alpha_cutoff", alpha_cutoff)
	else:
		mat.set_shader_parameter("has_alpha_tex", false)

	if overlay_tex_map.has("water"):
		mat.set_shader_parameter("has_water_mask", true)
		mat.set_shader_parameter("water_mask_tex", overlay_tex_map["water"])
	if overlay_tex_map.has("flicker"):
		mat.set_shader_parameter("has_flicker_mask", true)
		mat.set_shader_parameter("flicker_mask_tex", overlay_tex_map["flicker"])
	if overlay_tex_map.has("sway"):
		mat.set_shader_parameter("has_sway_mask", true)
		mat.set_shader_parameter("sway_mask_tex", overlay_tex_map["sway"])
	if _interact_lut_tex != null and not _interact_index_by_id.is_empty():
		mat.set_shader_parameter("has_interact_lut", true)
		mat.set_shader_parameter("interact_lut_tex", _interact_lut_tex)
	else:
		mat.set_shader_parameter("has_interact_lut", false)

	_all_proj_mats.append(mat)
	return mat


func _make_sil_black_material(
	mask_tex: Texture2D,
	min_world_y: float = -99.0,
	use_contact_skirt_discard: bool = false,
	alpha_tex: Texture2D = null,
	alpha_cutoff: float = 0.38
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _sil_black_shader
	mat.set_shader_parameter("bg_origin_px", _origin_px)
	mat.set_shader_parameter("bg_size_px", _size_px)
	if mask_tex != null:
		mat.set_shader_parameter("use_mask", true)
		mat.set_shader_parameter("mask_tex", mask_tex)
	else:
		mat.set_shader_parameter("use_mask", false)
	mat.set_shader_parameter("min_world_y", min_world_y)
	mat.set_shader_parameter("use_contact_skirt_discard", use_contact_skirt_discard)
	if alpha_tex != null:
		mat.set_shader_parameter("has_alpha_tex", true)
		mat.set_shader_parameter("alpha_tex", alpha_tex)
		mat.set_shader_parameter("alpha_cutoff", alpha_cutoff)
	else:
		mat.set_shader_parameter("has_alpha_tex", false)
	return mat


func _load_overlay_masks(overlays: Array, base_dir: String, overrides: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for ov_v: Variant in overlays:
		if not (ov_v is Dictionary):
			continue
		var ov := ov_v as Dictionary
		var kind: String = str(ov.get("type", ""))
		var mpath: String = str(ov.get("mask", ""))
		var tex: Texture2D = _resolve_tex(mpath, base_dir, overrides, false)
		if tex != null and (kind == "water" or kind == "flicker" or kind == "sway"):
			out[kind] = tex
	return out


func _parse_light_config(ld: Dictionary) -> void:
	var sdir: Array = ld.get("sun_dir", [0.4557, -0.7547, 0.4719]) as Array
	if sdir.size() >= 3:
		var v := Vector3(float(sdir[0]), float(sdir[1]), float(sdir[2]))
		if v.length_squared() > 0.001:
			# Support both conventions: light-to-scene (y < 0) or surface-to-sun (y > 0 -> negate)
			_zone_sun_dir = v.normalized() if v.y < 0.0 else (-v.normalized())
	var scol: Array = ld.get("sun_color", [1.0, 0.93, 0.80]) as Array
	if scol.size() >= 3:
		_zone_sun_col = Color(float(scol[0]), float(scol[1]), float(scol[2]), 1.0)
	var acol: Array = ld.get("ambient_color", [0.38, 0.54, 0.68]) as Array
	if acol.size() >= 3:
		_zone_amb_col = Color(float(acol[0]), float(acol[1]), float(acol[2]), 1.0)
	var stint: Array = ld.get("shadow_tint", [0.42, 0.47, 0.52]) as Array
	if stint.size() >= 3:
		_zone_shadow_tint = Color(float(stint[0]), float(stint[1]), float(stint[2]), 1.0)


func _build_local_light_probe(tex: Texture2D) -> void:
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return
	var small: Image = img.duplicate() as Image
	if small.is_compressed():
		small.decompress()
	small.convert(Image.FORMAT_RGB8)
	var sat_im: Image = small.duplicate() as Image
	sat_im.resize(240, 140, Image.INTERPOLATE_BILINEAR)
	_light_probe_sat_img = sat_im
	var g_sat_sum: float = 0.0
	var g_sat_cnt: int = 0
	for sy_i: int in range(0, 140, 2):
		for sx_i: int in range(0, 240, 2):
			var sc_i: Color = sat_im.get_pixel(sx_i, sy_i)
			var smax_i: float = maxf(sc_i.r, maxf(sc_i.g, sc_i.b))
			var smin_i: float = minf(sc_i.r, minf(sc_i.g, sc_i.b))
			if smax_i > 0.10:
				var hs_i: float = (smax_i - smin_i) / smax_i
				if hs_i > 0.08:
					g_sat_sum += hs_i
					g_sat_cnt += 1
	_ref_chromatic_sat = clampf((g_sat_sum / float(g_sat_cnt)) * 1.08, 0.18, 0.38) if g_sat_cnt > 10 else 0.25

	small.resize(120, 70, Image.INTERPOLATE_CUBIC)
	# Smooth 3x3 box pass so roof/brick micro-contrast doesn't cause step-to-step light flicker
	var smoothed: Image = Image.create(120, 70, false, Image.FORMAT_RGB8)
	var lumas: Array[float] = []
	var r_sum: float = 0.0
	var g_sum: float = 0.0
	var b_sum: float = 0.0
	var cnt: int = 0
	for y: int in range(70):
		for x: int in range(120):
			var acc := Color(0.0, 0.0, 0.0, 1.0)
			var w: float = 0.0
			for dy: int in range(-1, 2):
				for dx: int in range(-1, 2):
					var sx: int = clampi(x + dx, 0, 119)
					var sy: int = clampi(y + dy, 0, 69)
					acc += small.get_pixel(sx, sy)
					w += 1.0
			var c: Color = acc / w
			smoothed.set_pixel(x, y, c)
			# Sample central street band (y in 28..48) as reference open-street brightness
			if y >= 28 and y <= 48 and x >= 15 and x <= 105:
				var lm: float = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
				lumas.append(lm)
				r_sum += c.r
				g_sum += c.g
				b_sum += c.b
				cnt += 1
	_light_probe_img = smoothed
	var road_pts: Array[Vector2] = [
		Vector2(480.0, 820.0),
		Vector2(760.0, 818.0),
		Vector2(1080.0, 795.0),
		Vector2(1460.0, 855.0),
		Vector2(1940.0, 680.0),
	]
	if zone_id == "qinglan_pass":
		road_pts = [
			Vector2(360.0, 960.0),
			Vector2(660.0, 895.0),
			Vector2(1180.0, 725.0),
			Vector2(1760.0, 635.0),
			Vector2(2060.0, 625.0),
		]
	elif zone_id == "cangmu_cave":
		road_pts = [
			Vector2(300.0, 1090.0),
			Vector2(960.0, 440.0),
			Vector2(1220.0, 760.0),
			Vector2(1580.0, 560.0),
			Vector2(2000.0, 540.0),
		]
	var r_lumas: Array[float] = []
	var rr: float = 0.0
	var rg: float = 0.0
	var rb: float = 0.0
	for rpt: Vector2 in road_pts:
		var rx: int = clampi(int(round(((rpt.x - _origin_px.x) / _size_px.x) * 119.0)), 0, 119)
		var ry: int = clampi(int(round(((rpt.y - _origin_px.y) / _size_px.y) * 69.0)), 0, 69)
		var rc: Color = smoothed.get_pixel(rx, ry)
		r_lumas.append(0.299 * rc.r + 0.587 * rc.g + 0.114 * rc.b)
		rr += rc.r
		rg += rc.g
		rb += rc.b
	if not r_lumas.is_empty():
		r_lumas.sort()
		_ref_ground_luma = maxf(0.18, r_lumas[r_lumas.size() / 2])
		var n_r: float = float(road_pts.size())
		_ref_ground_rgb = Vector3(rr / n_r, rg / n_r, rb / n_r)
	elif not lumas.is_empty():
		lumas.sort()
		_ref_ground_luma = maxf(0.18, lumas[lumas.size() / 2])
		_ref_ground_rgb = Vector3(r_sum / float(cnt), g_sum / float(cnt), b_sum / float(cnt))


func sample_local_chromatic_sat(map_pos_2d: Vector2) -> float:
	if _light_probe_sat_img == null or not is_active:
		return _ref_chromatic_sat
	var u: float = clampf((map_pos_2d.x - _origin_px.x) / _size_px.x, 0.0, 1.0)
	var v: float = clampf((map_pos_2d.y - _origin_px.y) / _size_px.y, 0.0, 1.0)
	var cx: int = clampi(int(round(u * 239.0)), 0, 239)
	var cy: int = clampi(int(round(v * 139.0)), 0, 139)
	var s_sum: float = 0.0
	var s_cnt: int = 0
	for py: int in range(maxi(0, cy - 22), mini(140, cy + 15), 2):
		for px: int in range(maxi(0, cx - 26), mini(240, cx + 27), 2):
			var c: Color = _light_probe_sat_img.get_pixel(px, py)
			var cmax: float = maxf(c.r, maxf(c.g, c.b))
			var cmin: float = minf(c.r, minf(c.g, c.b))
			if cmax > 0.10:
				var hs: float = (cmax - cmin) / cmax
				if hs > 0.08:
					s_sum += hs
					s_cnt += 1
	return clampf((s_sum / float(s_cnt)) * 1.08, 0.16, 0.40) if s_cnt >= 6 else _ref_chromatic_sat


func sample_local_light_mult(map_pos_2d: Vector2) -> Vector3:
	if _light_probe_img == null or not is_active:
		return Vector3.ONE
	var u: float = clampf((map_pos_2d.x - _origin_px.x) / _size_px.x, 0.0, 1.0)
	var v: float = clampf((map_pos_2d.y - _origin_px.y) / _size_px.y, 0.0, 1.0)
	var px: int = clampi(int(round(u * 119.0)), 0, 119)
	var py: int = clampi(int(round(v * 69.0)), 0, 69)
	var c: Color = _light_probe_img.get_pixel(px, py)
	var loc_luma: float = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
	# Guard open courtyard/street ground next to dark roof tiles while preserving true under-eave darkening
	var open_nb_max: float = loc_luma
	for dy_p: int in [-1, 0, 1]:
		for dx_p: int in [-2, 0, 2]:
			var c_nb: Color = _light_probe_img.get_pixel(clampi(px + dx_p, 0, 119), clampi(py + dy_p, 0, 69))
			var lm_nb: float = 0.299 * c_nb.r + 0.587 * c_nb.g + 0.114 * c_nb.b
			if lm_nb > open_nb_max:
				open_nb_max = lm_nb
	loc_luma = maxf(loc_luma, 0.94 * open_nb_max)
	# Modulate within +-30% ([0.70, 1.30]) per Spec 2.4
	var luma_mult: float = clampf(loc_luma / maxf(0.12, _ref_ground_luma), 0.70, 1.30)
	var tint_vec := Vector3(
		c.r / maxf(0.12, _ref_ground_rgb.x),
		c.g / maxf(0.12, _ref_ground_rgb.y),
		c.b / maxf(0.12, _ref_ground_rgb.z)
	)
	var tint_norm: float = (tint_vec.x + tint_vec.y + tint_vec.z) / 3.0
	if tint_norm > 0.01:
		tint_vec /= tint_norm
	tint_vec = Vector3.ONE.lerp(tint_vec, 0.28)
	return Vector3(
		clampf(luma_mult * tint_vec.x, 0.70, 1.30),
		clampf(luma_mult * tint_vec.y, 0.70, 1.30),
		clampf(luma_mult * tint_vec.z, 0.70, 1.30)
	)


func _save_stage_lighting_and_display() -> void:
	var sun_l: DirectionalLight3D = _stage.get("sun_light_3d") as DirectionalLight3D
	if sun_l != null:
		_saved_sun_xform = sun_l.transform
		_saved_sun_col = sun_l.light_color
		_saved_sun_energy = sun_l.light_energy
	var wenv: WorldEnvironment = _stage.get("world_env_node") as WorldEnvironment
	if wenv != null and wenv.environment != null:
		_saved_amb_col = wenv.environment.ambient_light_color
		_saved_amb_energy = wenv.environment.ambient_light_energy
		_saved_bg_col = wenv.environment.background_color
		_saved_tonemap_mode = wenv.environment.tonemap_mode
		_saved_tonemap_exposure = wenv.environment.tonemap_exposure
		_saved_tonemap_white = wenv.environment.tonemap_white
	var cam_3d: Camera3D = _stage.get("camera_3d") as Camera3D
	if cam_3d != null:
		cam_3d.cull_mask = LAYER_MAIN_3D
	var disp: Sprite2D = _stage.get("display_sprite") as Sprite2D
	if disp != null:
		_saved_display_mat = disp.material


func _compute_mask_vp_size(main_vp_size: Vector2i) -> Vector2i:
	return Vector2i(clampi(main_vp_size.x / 2, 480, 1280), clampi(main_vp_size.y / 2, 270, 720))


func _init_silhouette_viewports() -> void:
	var main_vp: SubViewport = _stage.get("sub_vp") as SubViewport
	if main_vp == null:
		return
	var mask_sz: Vector2i = _compute_mask_vp_size(main_vp.size)

	_mask_env = Environment.new()
	_mask_env.background_mode = Environment.BG_COLOR
	_mask_env.background_color = Color(0.0, 0.0, 0.0, 1.0)
	_mask_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_mask_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_mask_env.ambient_light_energy = 0.0
	_mask_env.glow_enabled = false
	_mask_env.fog_enabled = false

	_vp_mask_full = SubViewport.new()
	_vp_mask_full.name = "PaintedMaskFullVP"
	_vp_mask_full.size = mask_sz
	_vp_mask_full.world_3d = main_vp.world_3d
	_vp_mask_full.msaa_3d = Viewport.MSAA_DISABLED
	_vp_mask_full.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp_mask_full)

	_cam_mask_full = Camera3D.new()
	_cam_mask_full.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam_mask_full.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam_mask_full.near = 0.5
	_cam_mask_full.far = 140.0
	_cam_mask_full.cull_mask = LAYER_SIL_ACTOR_WHITE
	_cam_mask_full.environment = _mask_env
	_cam_mask_full.current = true
	_vp_mask_full.add_child(_cam_mask_full)

	_vp_mask_vis = SubViewport.new()
	_vp_mask_vis.name = "PaintedMaskVisVP"
	_vp_mask_vis.size = mask_sz
	_vp_mask_vis.world_3d = main_vp.world_3d
	_vp_mask_vis.msaa_3d = Viewport.MSAA_DISABLED
	_vp_mask_vis.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp_mask_vis)

	_cam_mask_vis = Camera3D.new()
	_cam_mask_vis.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam_mask_vis.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam_mask_vis.near = 0.5
	_cam_mask_vis.far = 140.0
	_cam_mask_vis.cull_mask = LAYER_SIL_PROXY_BLACK | LAYER_SIL_ACTOR_WHITE
	_cam_mask_vis.environment = _mask_env
	_cam_mask_vis.current = true
	_vp_mask_vis.add_child(_cam_mask_vis)

	_composite_display_mat = ShaderMaterial.new()
	_composite_display_mat.shader = _sil_2d_shader
	_composite_display_mat.set_shader_parameter("silhouette_enabled", true)
	_composite_display_mat.set_shader_parameter("mask_full_tex", _vp_mask_full.get_texture())
	_composite_display_mat.set_shader_parameter("mask_vis_tex", _vp_mask_vis.get_texture())


func _snapshot_mesh(mi: MeshInstance3D) -> void:
	var iid: int = mi.get_instance_id()
	if _snapshotted_mesh_ids.has(iid):
		return
	_snapshotted_mesh_ids[iid] = true
	_saved_mesh_states.append({
		"mi": mi,
		"visible": mi.visible,
		"mat_override": mi.material_override,
		"cast_shadow": mi.cast_shadow,
		"layers": mi.layers,
	})


func _is_live_3d_interactable_name(nm: String) -> bool:
	return (
		nm == "InteractProp3D_injured_beast"
		or nm == "InteractProp3D_herb_pass_1"
		or nm == "InteractProp3D_barrier_vine"
		or nm == "InteractProp3D_shortcut_gate"
		or nm == "InteractProp3D_herb_cave_stealth"
		or nm == "InteractProp3D_chest_poxue_pendant"
		or nm == "InteractProp3D_ancient_remains"
	)


func _is_static_interactable_or_disc_top_node(top_n3: Node3D) -> bool:
	var nm: String = top_n3.name
	if _is_live_3d_interactable_name(nm):
		return false
	if (
		nm.begins_with("YaoluBronzeCauldron")
		or nm.begins_with("Stele")
		or nm.begins_with("InteractProp3D_")
		or nm.begins_with("PassDistantPeakChest")
	):
		return true
	if top_n3 is MeshInstance3D:
		var mi := top_n3 as MeshInstance3D
		if mi.material_override is ShaderMaterial:
			var sm := mi.material_override as ShaderMaterial
			if sm.shader != null and sm.shader.resource_path.ends_with("contact_shadow_3d.gdshader"):
				return true
	return false


func register_static_interactable_node(root_n: Node3D) -> void:
	if not is_loaded or root_n == null or not is_instance_valid(root_n):
		return
	if _is_live_3d_interactable_name(root_n.name):
		return
	var stack: Array[Node] = [root_n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back() as Node
		for sub: Node in cur.get_children():
			stack.append(sub)
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			_snapshot_mesh(mi)
			if is_active:
				mi.visible = false


func _build_proxies(occluders: Array, base_dir: String, overrides: Dictionary, overlay_tex_map: Dictionary) -> void:
	var zone_env_root: Node3D = _stage.get("zone_env_root") as Node3D
	if zone_env_root == null:
		return

	_shared_ground_mat = _make_projection_material(null, overlay_tex_map)

	# Index mesh-proxy node names declared in zone JSON
	var mesh_proxy_by_node_name: Dictionary = {}
	var wall_nodes_ordered: Array[Node3D] = []
	for ch_w: Node in zone_env_root.get_children():
		if ch_w is Node3D:
			var wn: String = ch_w.name
			if wn.contains("Wall") or wn.begins_with("@MeshInstance3D") or wn.begins_with("MeshInstance3D"):
				if not _is_static_interactable_or_disc_top_node(ch_w as Node3D):
					wall_nodes_ordered.append(ch_w as Node3D)

	for occ_v: Variant in occluders:
		if not (occ_v is Dictionary):
			continue
		var occ := occ_v as Dictionary
		var proxy_mode: String = str(occ.get("proxy", "card"))
		var occ_cat_cfg: String = str(occ.get("category", "")).to_lower()
		var oid: String = str(occ.get("id", ""))
		# Spec 2.2 / G1 / H1: Pure painted_interactable props and all botany (`tree` / `bamboo`) force clean painted-mask `"card"` proxies,
		# never perforated 3D foliage cutout cards; solid structures retain `"mesh"` proxies.
		var use_ground_card: bool = (occ_cat_cfg == "painted_interactable" or occ_cat_cfg == "tree" or occ_cat_cfg == "bamboo")
		if proxy_mode == "mesh" and not use_ground_card:
			var nnames: Array = occ.get("node_names", []) as Array
			for nn_v: Variant in nnames:
				mesh_proxy_by_node_name[str(nn_v)] = occ
			if occ_cat_cfg == "wall" and (oid.begins_with("yaolu_wall_") or oid.begins_with("qinglan_pass_wall_")):
				var w_suf: String = oid.trim_prefix("yaolu_wall_") if oid.begins_with("yaolu_wall_") else oid.trim_prefix("qinglan_pass_wall_")
				if oid.begins_with("yaolu_wall_"):
					mesh_proxy_by_node_name["YaoluWall_" + w_suf] = occ
				var w_idx: int = int(w_suf) if w_suf.is_valid_int() else -1
				if w_idx >= 0 and w_idx < wall_nodes_ordered.size():
					mesh_proxy_by_node_name[wall_nodes_ordered[w_idx].name] = occ
			if oid == "yaolu_gatehouse":
				mesh_proxy_by_node_name["YaoluTimberGatehouse"] = occ
			elif oid == "entry_paifang":
				mesh_proxy_by_node_name["TingyuEntryPaifang"] = occ
			elif oid == "wayside_earth_shrine":
				mesh_proxy_by_node_name["WaysideEarthShrine3D"] = occ
			elif oid == "stone_arch_bridge":
				mesh_proxy_by_node_name["TingyuStoneArchBridge"] = occ
				mesh_proxy_by_node_name["TingyuStoneArchBridgeFallback"] = occ

	var mesh_mask_cache: Dictionary = {} # oid -> Texture2D (or null)
	var sub_mat_cache: Dictionary = {} # mat_key -> {"proj": ShaderMaterial, "sil": ShaderMaterial}

	# 1) Configure existing scene meshes: Ground Proxies, Mask/Elevation-Gated Mesh Occluder Proxies, or Hidden (including P0-2a static interactables!)
	for top_ch: Node in zone_env_root.get_children():
		if not (top_ch is Node3D) or top_ch == self:
			continue
		var top_n3 := top_ch as Node3D
		if _is_live_3d_interactable_name(top_n3.name):
			continue

		var top_nm: String = top_n3.name
		var is_static_inter: bool = _is_static_interactable_or_disc_top_node(top_n3)
		var is_ground_or_water: bool = (not is_static_inter) and (
			top_nm.begins_with("TerrainBluestoneChunk")
			or top_nm.begins_with("TrainingGroundPad")
			or top_nm.contains("Water")
			or top_nm.contains("Pool")
			or top_nm.contains("Stairs")
			or top_nm.contains("Embankment")
		)
		var is_mesh_proxy: bool = (not is_static_inter) and mesh_proxy_by_node_name.has(top_nm)
		var mesh_occ_d: Dictionary = (mesh_proxy_by_node_name.get(top_nm, {}) as Dictionary) if is_mesh_proxy else {}
		var occ_cat: String = str(mesh_occ_d.get("category", "")).to_lower() if is_mesh_proxy else ""
		var mesh_occ_id: String = str(mesh_occ_d.get("id", top_nm)) if is_mesh_proxy else ""
		var mesh_mask_tex: Texture2D = null

		var min_wy: float = -99.0
		if is_mesh_proxy:
			if top_nm == "YaoluMainHall3D":
				min_wy = 0.58
			elif top_nm == "RuinedMountainTemple3D":
				min_wy = 0.92
			elif top_nm == "WolfKingStoneAltar3D":
				min_wy = 0.28
			elif (
				top_nm.begins_with("FolkHouse_")
				or top_nm == "WaysideEarthShrine3D"
				or top_nm == "NorthExitSignpost3D"
				or top_nm.contains("Pavilion")
			):
				min_wy = 0.46
			elif top_nm == "TownBamboo_6" and mesh_occ_id == "canal_willow_tree":
				min_wy = 1.65

		var stack: Array[Node] = [top_n3]
		while not stack.is_empty():
			var cur: Node = stack.pop_back() as Node
			for sub: Node in cur.get_children():
				stack.append(sub)
			if cur is MeshInstance3D:
				var mi := cur as MeshInstance3D
				_snapshot_mesh(mi)
				if is_ground_or_water or is_mesh_proxy:
					# Skip contact shadow / outline helper meshes, inactive LOD1/LOD2 duplicates, and open pavilion low plinths
					var skip_helper: bool = (
						mi.mesh == null
						or not mi.visible
						or mi.name == "ContactShadowSkirt"
						or mi.name.contains("_LOD1")
						or mi.name.contains("_LOD2")
					)
					if not skip_helper and occ_cat == "pavilion" and mi.get_aabb().end.y <= 0.48:
						skip_helper = true

					var orig_mat: Material = mi.material_override
					if orig_mat == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
						orig_mat = mi.get_surface_override_material(0)
					if orig_mat == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
						orig_mat = mi.mesh.surface_get_material(0)

					var spath: String = ""
					if orig_mat is ShaderMaterial and (orig_mat as ShaderMaterial).shader != null:
						spath = (orig_mat as ShaderMaterial).shader.resource_path
						if spath.ends_with("contact_shadow_3d.gdshader") or spath.ends_with("ink_outline_hull.gdshader"):
							skip_helper = true

					if skip_helper:
						mi.visible = false
						continue

					var use_mat: ShaderMaterial = _shared_ground_mat
					var use_skirt: bool = false
					var alpha_tex: Texture2D = null
					var alpha_cut: float = 0.38
					if is_mesh_proxy:
						use_skirt = spath.ends_with("cel_ink_arch.gdshader")
						if orig_mat is ShaderMaterial:
							var orig_sm := orig_mat as ShaderMaterial
							if spath.ends_with("foliage_ink_card.gdshader"):
								var ft_v: Variant = orig_sm.get_shader_parameter("foliage_tex")
								if ft_v is Texture2D:
									alpha_tex = ft_v as Texture2D
									var ar_v: Variant = orig_sm.get_shader_parameter("alpha_ref")
									alpha_cut = float(ar_v) if ar_v != null else 0.38
							elif spath.contains("alpha"):
								var uat_v: Variant = orig_sm.get_shader_parameter("use_albedo_tex")
								if uat_v != null and bool(uat_v):
									var at_v: Variant = orig_sm.get_shader_parameter("albedo_tex")
									if at_v is Texture2D:
										alpha_tex = at_v as Texture2D
						elif orig_mat is BaseMaterial3D:
							var bmat := orig_mat as BaseMaterial3D
							if bmat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and bmat.albedo_texture != null:
								alpha_tex = bmat.albedo_texture
								alpha_cut = 0.40

						var mask_key: String = mesh_occ_id if mesh_mask_tex != null else "_nomask"
						var alpha_key: int = alpha_tex.get_instance_id() if alpha_tex != null else 0
						var sub_key: String = "%s|%.2f|%d|%d|%.2f" % [
							mask_key, min_wy, 1 if use_skirt else 0, alpha_key, alpha_cut
						]
						if not sub_mat_cache.has(sub_key):
							var pm_s: ShaderMaterial = _make_projection_material(
								mesh_mask_tex, overlay_tex_map, min_wy, use_skirt, alpha_tex, alpha_cut
							)
							var sm_s: ShaderMaterial = _make_sil_black_material(
								mesh_mask_tex, min_wy, use_skirt, alpha_tex, alpha_cut
							)
							sub_mat_cache[sub_key] = {"proj": pm_s, "sil": sm_s}
						var cached_sub: Dictionary = sub_mat_cache[sub_key] as Dictionary
						use_mat = cached_sub["proj"] as ShaderMaterial
						if occ_cat != "bridge":
							_spawn_sil_black_clone(
								mi, mesh_mask_tex, mesh_occ_id, cached_sub["sil"] as ShaderMaterial, min_wy
							)

					_kept_proj_meshes[mi.get_instance_id()] = use_mat
					mi.visible = true
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					mi.layers = LAYER_MAIN_3D
					mi.material_override = use_mat
				else:
					mi.visible = false

	# 2) Spawn vertical Card Occluder Proxies (`"proxy": "card"` + `painted_interactable`)
	for occ_v2: Variant in occluders:
		if not (occ_v2 is Dictionary):
			continue
		var occ2 := occ_v2 as Dictionary
		var cat2: String = str(occ2.get("category", "")).to_lower()
		var proxy2: String = str(occ2.get("proxy", "card"))
		var force_card2: bool = (cat2 == "painted_interactable" or cat2 == "tree" or cat2 == "bamboo")
		if proxy2 != "card" and not force_card2:
			continue
		var oid2: String = str(occ2.get("id", "card"))
		var mask_rel: String = str(occ2.get("mask", ""))
		var mask_tex: Texture2D = _resolve_tex(mask_rel, base_dir, overrides, false)
		if mask_tex == null:
			continue
		var b_arr: Array = occ2.get("baseline_px", []) as Array
		if b_arr.size() < 2:
			continue
		var poly_pts: Array[Vector2] = []
		for pt_v: Variant in b_arr:
			if pt_v is Array and (pt_v as Array).size() >= 2:
				var pa: Array = pt_v as Array
				poly_pts.append(Vector2(float(pa[0]), float(pa[1])))
		if poly_pts.size() < 2:
			continue
		poly_pts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)

		var mask_bounds: Vector4
		var pre_mb: Variant = occ2.get("mask_bounds_px", null)
		if pre_mb is Array and (pre_mb as Array).size() >= 4:
			var mba := pre_mb as Array
			mask_bounds = Vector4(float(mba[0]), float(mba[1]), float(mba[2]), float(mba[3]))
		else:
			mask_bounds = _compute_mask_pixel_bounds(mask_tex, int(occ2.get("mask_top_py", -1)))
		var min_x: float = maxf(0.0, mask_bounds.x - 3.0)
		var max_x: float = minf(_size_px.x, mask_bounds.z + 3.0)
		var top_py: float = maxf(0.0, mask_bounds.y - 4.0)
		if max_x <= min_x + 1.0:
			continue

		var id_low: String = oid2.to_lower()
		var card_kind: String = "solid"
		if cat2 == "bamboo" or id_low.contains("bamboo"):
			card_kind = "bamboo"
		elif cat2 == "tree" or id_low.contains("tree"):
			card_kind = "tree"
		elif cat2 == "painted_interactable":
			card_kind = "interactable"
		elif cat2 == "building":
			card_kind = "building"
		elif cat2 == "pavilion" or id_low.contains("pavilion"):
			card_kind = "overhang"
		var smooth_gable: bool = (cat2 == "building")
		var seg_bots := PackedFloat32Array()
		var pre_sb: Variant = occ2.get("mask_seg_bots_24", null)
		if pre_sb is Array and (pre_sb as Array).size() == 25:
			var sba := pre_sb as Array
			seg_bots.resize(25)
			for sbi: int in range(25):
				seg_bots[sbi] = float(sba[sbi])
		else:
			seg_bots = _compute_mask_segment_bottoms(mask_tex, min_x, max_x, 24, smooth_gable, int(mask_bounds.w))

		var card_mesh: ArrayMesh = _build_vertical_card_mesh(min_x, max_x, top_py, poly_pts, seg_bots, card_kind)
		var card_mi := MeshInstance3D.new()
		card_mi.name = "PaintedCardProxy_" + oid2
		card_mi.mesh = card_mesh
		card_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		card_mi.layers = LAYER_MAIN_3D
		card_mi.material_override = _make_projection_material(mask_tex, overlay_tex_map)
		add_child(card_mi)
		_spawned_proxy_nodes.append(card_mi)

		var sil_card := MeshInstance3D.new()
		sil_card.name = "SilBlackCard_" + oid2
		sil_card.mesh = card_mesh
		sil_card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sil_card.layers = LAYER_SIL_PROXY_BLACK
		sil_card.material_override = _make_sil_black_material(mask_tex)
		add_child(sil_card)
		_spawned_proxy_nodes.append(sil_card)
		_register_sil_node_for_occ(oid2, sil_card)


func _register_sil_node_for_occ(occ_id: String, sil_mi: MeshInstance3D) -> void:
	if occ_id == "" or sil_mi == null:
		return
	if not _sil_nodes_by_occ_id.has(occ_id):
		_sil_nodes_by_occ_id[occ_id] = []
	(_sil_nodes_by_occ_id[occ_id] as Array).append(sil_mi)


func _spawn_sil_black_clone(
	src_mi: MeshInstance3D,
	mask_tex: Texture2D,
	occ_id: String = "",
	override_mat: ShaderMaterial = null,
	min_world_y: float = -99.0
) -> void:
	if src_mi.mesh == null:
		return
	var clone := MeshInstance3D.new()
	clone.name = "SilBlackMesh_" + src_mi.name
	clone.mesh = src_mi.mesh
	clone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	clone.layers = LAYER_SIL_PROXY_BLACK
	clone.material_override = override_mat if override_mat != null else _make_sil_black_material(mask_tex, min_world_y)
	clone.set_meta("min_world_y", min_world_y)
	add_child(clone)
	clone.global_transform = src_mi.global_transform
	_spawned_proxy_nodes.append(clone)
	_register_sil_node_for_occ(occ_id, clone)


static var _mask_bounds_cache: Dictionary = {}
static var _mask_segbots_cache: Dictionary = {}


static func _image_bytes_per_pixel(fmt: Image.Format) -> int:
	if fmt == Image.FORMAT_L8 or fmt == Image.FORMAT_R8:
		return 1
	if fmt == Image.FORMAT_LA8 or fmt == Image.FORMAT_RG8:
		return 2
	if fmt == Image.FORMAT_RGB8:
		return 3
	if fmt == Image.FORMAT_RGBA8:
		return 4
	return 0


func _compute_mask_pixel_bounds(mask_tex: Texture2D, fallback_top_py: int) -> Vector4:
	var ckey: String = (mask_tex.resource_path + "|" + str(fallback_top_py)) if mask_tex.resource_path != "" else ""
	if ckey != "" and _mask_bounds_cache.has(ckey):
		return _mask_bounds_cache[ckey] as Vector4
	var im: Image = mask_tex.get_image()
	if im == null or im.is_empty():
		return Vector4(0.0, maxf(0.0, float(fallback_top_py)), _size_px.x, _size_px.y)
	if im.is_compressed():
		im.decompress()
	var bpp: int = _image_bytes_per_pixel(im.get_format())
	if bpp == 0:
		im.convert(Image.FORMAT_L8)
		bpp = 1
	var w: int = im.get_width()
	var h: int = im.get_height()
	var raw: PackedByteArray = im.get_data()
	var row_stride: int = w * bpp
	var min_x: int = w
	var max_x: int = -1
	var min_y: int = h
	var max_y: int = -1
	# Coarse stride-8 byte scan (16x fewer reads than stride-2, zero Color allocations)
	for y: int in range(0, h, 8):
		var ro: int = y * row_stride
		for x: int in range(0, w, 8):
			if int(raw[ro + x * bpp]) > 90:
				if x < min_x:
					min_x = x
				if x > max_x:
					max_x = x
				if y < min_y:
					min_y = y
				if y > max_y:
					max_y = y
	if max_x < min_x:
		var empty_res := Vector4(0.0, maxf(0.0, float(fallback_top_py)), 0.0, 0.0)
		if ckey != "":
			_mask_bounds_cache[ckey] = empty_res
		return empty_res
	# Refine exact ±8px border bands at stride-2 so bounds match full stride-2 scan
	var rx0: int = maxi(0, min_x - 8)
	var rx1: int = mini(w - 1, max_x + 8)
	var ry0: int = maxi(0, min_y - 8)
	var ry1: int = mini(h - 1, max_y + 8)
	for y_t: int in range(ry0, mini(ry1 + 1, min_y + 2), 2):
		var ro_t: int = y_t * row_stride
		for x_t: int in range(rx0, rx1 + 1, 2):
			if int(raw[ro_t + x_t * bpp]) > 90:
				if y_t < min_y:
					min_y = y_t
				if x_t < min_x:
					min_x = x_t
				if x_t > max_x:
					max_x = x_t
				break
	for y_b: int in range(ry1, maxi(ry0 - 1, max_y - 2), -2):
		var ro_b: int = y_b * row_stride
		for x_b: int in range(rx0, rx1 + 1, 2):
			if int(raw[ro_b + x_b * bpp]) > 90:
				if y_b > max_y:
					max_y = y_b
				break
	for y_s: int in range(ry0, ry1 + 1, 2):
		var ro_s: int = y_s * row_stride
		for x_l: int in range(rx0, mini(rx1 + 1, min_x), 2):
			if int(raw[ro_s + x_l * bpp]) > 90:
				min_x = x_l
				break
		for x_r: int in range(rx1, maxi(rx0 - 1, max_x), -2):
			if int(raw[ro_s + x_r * bpp]) > 90:
				max_x = x_r
				break
	var top_py: float = float(fallback_top_py) if fallback_top_py >= 0 else float(min_y)
	var res := Vector4(float(min_x), minf(top_py, float(min_y)), float(max_x + 2), float(max_y + 2))
	if ckey != "":
		_mask_bounds_cache[ckey] = res
	return res


func _compute_mask_segment_bottoms(
	mask_tex: Texture2D,
	min_x: float,
	max_x: float,
	segs: int,
	smooth_gable_eaves: bool = false,
	y_start_hint: int = -1
) -> PackedFloat32Array:
	var ckey: String = ""
	if mask_tex.resource_path != "":
		ckey = "%s|%d|%d|%d|%d" % [mask_tex.resource_path, int(min_x), int(max_x), segs, 1 if smooth_gable_eaves else 0]
		if _mask_segbots_cache.has(ckey):
			return (_mask_segbots_cache[ckey] as PackedFloat32Array).duplicate()
	var out := PackedFloat32Array()
	out.resize(segs + 1)
	out.fill(-1.0)
	var im: Image = mask_tex.get_image()
	if im == null or im.is_empty():
		return out
	if im.is_compressed():
		im.decompress()
	var bpp: int = _image_bytes_per_pixel(im.get_format())
	if bpp == 0:
		im.convert(Image.FORMAT_L8)
		bpp = 1
	var w: int = im.get_width()
	var h: int = im.get_height()
	var raw: PackedByteArray = im.get_data()
	var row_stride: int = w * bpp
	var y_hi: int = mini(h - 1, y_start_hint + 6) if y_start_hint > 0 else (h - 1)
	for i: int in range(segs + 1):
		var cx: float = lerpf(min_x, max_x, float(i) / float(segs))
		var x0: int = clampi(int(floor(cx - 7.0)), 0, w - 1)
		var x1: int = clampi(int(ceil(cx + 7.0)), 0, w - 1)
		var bot_y: int = -1
		for x: int in range(x0, x1 + 1, 2):
			var xb: int = x * bpp
			for y: int in range(y_hi, 0, -2):
				if int(raw[y * row_stride + xb]) > 122:
					if y > bot_y:
						bot_y = y
					break
		if bot_y >= 0:
			out[i] = float(bot_y)
	# Propagate nearest valid bottom so 3-px side margins on diagonal walls never snap to southern bbox y_max
	var last_valid: float = -1.0
	for i2: int in range(segs + 1):
		if out[i2] > 0.0:
			last_valid = out[i2]
		elif last_valid > 0.0:
			out[i2] = last_valid
	last_valid = -1.0
	for i3: int in range(segs, -1, -1):
		if out[i3] > 0.0:
			last_valid = out[i3]
		elif last_valid > 0.0:
			out[i3] = last_valid
	# TA-10 §7.2: On solid buildings, overhanging side gable roof eaves jump upward abruptly (>36 px in 1 seg)
	# with no wall underneath; inherit adjacent wall ground baseline so actors walking behind side eaves stay occluded.
	if smooth_gable_eaves and segs >= 4:
		var mid_i: int = segs / 2
		for il: int in range(mid_i - 1, -1, -1):
			if out[il + 1] - out[il] > 36.0:
				out[il] = out[il + 1]
		for ir: int in range(mid_i + 1, segs + 1):
			if out[ir - 1] - out[ir] > 36.0:
				out[ir] = out[ir - 1]
	if ckey != "":
		_mask_segbots_cache[ckey] = out.duplicate()
	return out


func _eval_polyline_y(poly: Array[Vector2], x_val: float) -> float:
	if poly.is_empty():
		return 0.0
	if x_val <= poly[0].x:
		return poly[0].y
	var last_i: int = poly.size() - 1
	if x_val >= poly[last_i].x:
		return poly[last_i].y
	for i: int in range(last_i):
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[i + 1]
		if x_val >= a.x and x_val <= b.x:
			var dx: float = maxf(0.001, b.x - a.x)
			return lerpf(a.y, b.y, clampf((x_val - a.x) / dx, 0.0, 1.0))
	return poly[last_i].y


func _eval_card_baseline_y(
	x_val: float,
	seg_idx: int,
	min_x: float,
	max_x: float,
	top_py: float,
	poly_pts: Array[Vector2],
	seg_bots: PackedFloat32Array,
	card_kind: String
) -> float:
	var by: float = _eval_polyline_y(poly_pts, x_val)
	var sb: float = seg_bots[seg_idx] if (seg_idx >= 0 and seg_idx < seg_bots.size()) else -1.0
	if card_kind == "solid":
		# Anchor 6.5 px inside painted ground-contact bottom edge so actor 3D back-hair/scabbard thickness never pokes behind a wall/building the actor stands in front of
		if sb > 0.0:
			by = minf(by, sb - 6.5)
	elif card_kind == "building":
		by = by - 3.5
	elif card_kind == "interactable":
		by = minf(by, sb - 6.5) if sb > 0.0 else (by - 6.5)
	elif card_kind == "bamboo" or card_kind == "tree":
		# TA-10 §7.2 / F2: First-principles circular/elliptical 3D crown ground centerline:
		# transitions smoothly by at most 16-18 px from central root/culm ground contact to lateral crown diameter,
		# NEVER clamping outer lateral canopy wings to elevated mid-air canopy bottoms sb(x).
		var p_first: Vector2 = poly_pts[0]
		var p_last: Vector2 = poly_pts[poly_pts.size() - 1]
		var cx: float = 0.5 * (p_first.x + p_last.x)
		var half_base: float = maxf(16.0, 0.5 * (p_last.x - p_first.x))
		var by_trunk: float = _eval_polyline_y(poly_pts, cx)
		var is_bamb: bool = (card_kind == "bamboo")
		var core_hw: float = maxf(18.0, half_base * 0.42) if is_bamb else maxf(24.0, half_base * 0.55)
		# If the painted central trunk/culm base actually terminates north of whitebox center (e.g. culms rooted higher up on slope),
		# respect the central root base without ever clamping lateral foliage wings to mid-air sb(x).
		var n_sb: int = seg_bots.size()
		if n_sb >= 2 and max_x > min_x + 1.0:
			var y_root_core: float = -1.0
			for si: int in range(n_sb):
				var sx_i: float = lerpf(min_x, max_x, float(si) / float(n_sb - 1))
				if absf(sx_i - cx) <= core_hw and seg_bots[si] > y_root_core:
					y_root_core = seg_bots[si]
			if y_root_core > 0.0:
				by_trunk = minf(by_trunk, y_root_core)
		var by_core: float = by_trunk - 5.5
		var dx: float = absf(x_val - cx)
		if dx <= core_hw:
			by = by_core
		else:
			var wing_w: float = maxf(20.0, (max_x - (cx + core_hw)) if x_val >= cx else ((cx - core_hw) - min_x))
			var t_lat: float = clampf((dx - core_hw) / wing_w, 0.0, 1.0)
			var s_lat: float = t_lat * t_lat * (3.0 - 2.0 * t_lat)
			by = by_core - ((16.0 if is_bamb else 18.0) * s_lat)
	return maxf(top_py + 16.0, by)


func _build_vertical_card_mesh(
	min_x: float,
	max_x: float,
	top_py: float,
	poly_pts: Array[Vector2],
	seg_bots: PackedFloat32Array,
	card_kind: String = "solid"
) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 24
	for i: int in range(segs):
		var t0: float = float(i) / float(segs)
		var t1: float = float(i + 1) / float(segs)
		var x0: float = lerpf(min_x, max_x, t0)
		var x1: float = lerpf(min_x, max_x, t1)
		var by0: float = _eval_card_baseline_y(x0, i, min_x, max_x, top_py, poly_pts, seg_bots, card_kind)
		var by1: float = _eval_card_baseline_y(x1, i + 1, min_x, max_x, top_py, poly_pts, seg_bots, card_kind)
		var sb0: float = seg_bots[i] if (i < seg_bots.size() and seg_bots[i] > 0.0) else by0
		var sb1: float = seg_bots[i + 1] if ((i + 1) < seg_bots.size() and seg_bots[i + 1] > 0.0) else by1
		# Spec 2.1/2.2 projection formula: map_px.y = (z * SIN_PITCH - y * COS_PITCH) / METERS_PER_PX is referenced to y = 0.0;
		# anchoring p0_root/p1_root at height_m = 0.0 guarantees top reaches top_py - 4 and bottom covers sb + 4 even on raised terraces.
		var h0: float = maxf(0.20, (by0 - top_py + 4.0) * METERS_PER_PX / COS_PITCH)
		var h1: float = maxf(0.20, (by1 - top_py + 4.0) * METERS_PER_PX / COS_PITCH)
		var drop0: float = maxf(0.0, (sb0 + 4.0 - by0) * METERS_PER_PX / COS_PITCH)
		var drop1: float = maxf(0.0, (sb1 + 4.0 - by1) * METERS_PER_PX / COS_PITCH)
		var p0_root: Vector3 = _stage.call("pos_2d_to_3d", Vector2(x0, by0), 0.0) as Vector3
		var p1_root: Vector3 = _stage.call("pos_2d_to_3d", Vector2(x1, by1), 0.0) as Vector3
		var p0_bot: Vector3 = p0_root - Vector3(0.0, drop0, 0.0)
		var p1_bot: Vector3 = p1_root - Vector3(0.0, drop1, 0.0)
		var p0_top: Vector3 = p0_root + Vector3(0.0, h0, 0.0)
		var p1_top: Vector3 = p1_root + Vector3(0.0, h1, 0.0)

		st.set_normal(Vector3.BACK)
		st.add_vertex(p0_bot)
		st.add_vertex(p1_bot)
		st.add_vertex(p1_top)
		st.set_normal(Vector3.BACK)
		st.add_vertex(p0_bot)
		st.add_vertex(p1_top)
		st.add_vertex(p0_top)
	return st.commit()


func set_active_mode(enable: bool) -> void:
	if not is_loaded:
		return
	is_active = enable
	ProceduralMeshLib3D.set_arch_painted_lighting(enable)
	var sun_l: DirectionalLight3D = _stage.get("sun_light_3d") as DirectionalLight3D
	var wenv: WorldEnvironment = _stage.get("world_env_node") as WorldEnvironment
	var disp: Sprite2D = _stage.get("display_sprite") as Sprite2D

	if enable:
		for st: Dictionary in _saved_mesh_states:
			var mi_v: Variant = st.get("mi", null)
			if not is_instance_valid(mi_v):
				continue
			var mi: MeshInstance3D = mi_v as MeshInstance3D
			if _kept_proj_meshes.has(mi.get_instance_id()):
				var assigned_m: Variant = _kept_proj_meshes[mi.get_instance_id()]
				mi.visible = true
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.layers = LAYER_MAIN_3D
				mi.material_override = (assigned_m as ShaderMaterial) if (assigned_m is ShaderMaterial) else _shared_ground_mat
			else:
				mi.visible = false
		for pn: Node3D in _spawned_proxy_nodes:
			if is_instance_valid(pn):
				pn.visible = true
		if _vp_mask_full != null:
			_vp_mask_full.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		if _vp_mask_vis != null:
			_vp_mask_vis.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		if sun_l != null:
			var target_pt: Vector3 = Vector3.ZERO
			var from_pt: Vector3 = -_zone_sun_dir * 30.0
			if sun_l.is_inside_tree():
				sun_l.look_at_from_position(from_pt, target_pt, Vector3.UP)
			sun_l.light_color = _zone_sun_col
		if wenv != null and wenv.environment != null:
			wenv.environment.ambient_light_color = _zone_amb_col
			wenv.environment.ambient_light_energy = 0.0
			wenv.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
			wenv.environment.tonemap_exposure = 1.0
		if disp != null and _composite_display_mat != null:
			_composite_display_mat.set_shader_parameter("silhouette_enabled", true)
			disp.material = _composite_display_mat
	else:
		for st2: Dictionary in _saved_mesh_states:
			var mi2_v: Variant = st2.get("mi", null)
			if is_instance_valid(mi2_v):
				var mi2: MeshInstance3D = mi2_v as MeshInstance3D
				var m2_v: Variant = st2.get("mat_override", null)
				mi2.visible = bool(st2["visible"])
				mi2.material_override = (m2_v as Material) if is_instance_valid(m2_v) else null
				mi2.cast_shadow = int(st2["cast_shadow"]) as GeometryInstance3D.ShadowCastingSetting
				mi2.layers = int(st2["layers"])
		for pn2: Node3D in _spawned_proxy_nodes:
			if is_instance_valid(pn2):
				pn2.visible = false
		if _vp_mask_full != null:
			_vp_mask_full.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if _vp_mask_vis != null:
			_vp_mask_vis.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if sun_l != null:
			sun_l.transform = _saved_sun_xform
			sun_l.light_color = _saved_sun_col
			sun_l.light_energy = _saved_sun_energy
		if wenv != null and wenv.environment != null:
			wenv.environment.ambient_light_color = _saved_amb_col
			wenv.environment.ambient_light_energy = _saved_amb_energy
			wenv.environment.background_color = _saved_bg_col
			wenv.environment.tonemap_mode = _saved_tonemap_mode
			wenv.environment.tonemap_exposure = _saved_tonemap_exposure
			wenv.environment.tonemap_white = _saved_tonemap_white
		if disp != null:
			disp.material = _saved_display_mat
		var occs: Array = _stage.get("roof_occluders") as Array
		for occ_d: Variant in occs:
			if occ_d is Dictionary:
				var rmat: ShaderMaterial = (occ_d as Dictionary).get("mat", null) as ShaderMaterial
				if rmat != null:
					rmat.set_shader_parameter("roof_alpha", float((occ_d as Dictionary).get("cur_alpha", 1.0)))


func get_zone_sun_dir() -> Vector3:
	return _zone_sun_dir


func get_zone_ambient_color() -> Color:
	return _zone_amb_col


func get_zone_shadow_tint() -> Color:
	return _zone_shadow_tint


func get_ref_chromatic_sat() -> float:
	return _ref_chromatic_sat


func set_interactable_highlights(
	hovered_id: String,
	nearby_id: String,
	alt_active: bool,
	valid_ids: Dictionary
) -> void:
	if not is_loaded or _interact_lut_tex == null or _interact_index_by_id.is_empty():
		return
	var w := PackedFloat32Array()
	w.resize(9)
	w.fill(0.0)
	for iid_v: Variant in _interact_index_by_id.keys():
		var iid: String = str(iid_v)
		var idx: int = int(_interact_index_by_id[iid])
		if idx < 1 or idx > 8 or not valid_ids.has(iid):
			continue
		var wt: float = 0.0
		if iid == hovered_id:
			wt = 1.0
		elif iid == nearby_id:
			wt = 0.58
		elif alt_active:
			wt = 0.44
		w[idx] = wt
	var v14 := Vector4(w[1], w[2], w[3], w[4])
	var v58 := Vector4(w[5], w[6], w[7], w[8])
	for pm: ShaderMaterial in _all_proj_mats:
		if pm != null:
			pm.set_shader_parameter("interact_w_1_4", v14)
			pm.set_shader_parameter("interact_w_5_8", v58)


func sync_dynamic_lights(synced_lights: Array) -> void:
	if not is_loaded or not is_active or zone_id != "tingyu_town":
		return
	var has_fire: bool = false
	var fire_px := Vector2(1385.0, 642.0)
	var fire_ratio: float = 1.0
	for ld_v: Variant in synced_lights:
		if ld_v is Dictionary:
			var ld := ld_v as Dictionary
			var pl2d: PointLight2D = ld.get("pl2d", null) as PointLight2D
			if is_instance_valid(pl2d) and pl2d.position.distance_to(Vector2(1405.0, 618.0)) < 145.0:
				has_fire = true
				fire_px = pl2d.position
				if pl2d.enabled and pl2d.visible:
					var orig_e: float = maxf(0.1, float(ld.get("orig_pl_energy", 1.0)))
					fire_ratio = clampf(pl2d.energy / orig_e, 0.0, 1.5)
				else:
					fire_ratio = 0.0
				break
	for pm: ShaderMaterial in _all_proj_mats:
		if pm != null:
			pm.set_shader_parameter("has_cauldron_fire", has_fire)
			pm.set_shader_parameter("cauldron_fire_px", fire_px)
			pm.set_shader_parameter("cauldron_fire_ratio", fire_ratio)


func set_overlays_enabled(enable: bool) -> void:
	overlays_enabled = enable
	for pm: ShaderMaterial in _all_proj_mats:
		if pm != null:
			pm.set_shader_parameter("enable_overlays", enable)


func sync_camera_with_main(main_cam: Camera3D, main_vp_size: Vector2i) -> void:
	if not is_loaded or main_cam == null:
		return
	var want_sz: Vector2i = _compute_mask_vp_size(main_vp_size)
	if _vp_mask_full != null and _vp_mask_full.size != want_sz:
		_vp_mask_full.size = want_sz
	if _vp_mask_vis != null and _vp_mask_vis.size != want_sz:
		_vp_mask_vis.size = want_sz
	if _cam_mask_full != null:
		_cam_mask_full.global_transform = main_cam.global_transform
		_cam_mask_full.size = main_cam.size
	if _cam_mask_vis != null:
		_cam_mask_vis.global_transform = main_cam.global_transform
		_cam_mask_vis.size = main_cam.size
	var base_cam_sz: float = 1080.0 / 62.0
	var cur_zoom_est: float = base_cam_sz / maxf(1.0, main_cam.size)
	var zd_w: float = clampf((cur_zoom_est - 1.12) / 0.65, 0.0, 1.0)
	if absf(zd_w - _last_zoom_detail_w) > 0.015:
		_last_zoom_detail_w = zd_w
		for pm_z: ShaderMaterial in _all_proj_mats:
			if pm_z != null:
				pm_z.set_shader_parameter("zoom_detail_w", zd_w)


func sync_party_actor_silhouette(a3: Node3D, is_party: bool, actor_visible: bool) -> void:
	if not is_loaded or a3 == null or not is_instance_valid(a3):
		return
	var iid: int = a3.get_instance_id()
	if not is_party:
		if _actor_sil_meshes.has(iid):
			var old_m_v: Variant = _actor_sil_meshes[iid]
			if is_instance_valid(old_m_v):
				(old_m_v as Node).queue_free()
			_actor_sil_meshes.erase(iid)
		return

	var src_mi: MeshInstance3D = a3.get("body_mesh_inst") as MeshInstance3D
	if src_mi == null or not is_instance_valid(src_mi) or src_mi.get_parent() == null:
		return

	var sil_mi_v: Variant = _actor_sil_meshes.get(iid, null)
	var sil_mi: MeshInstance3D = (sil_mi_v as MeshInstance3D) if is_instance_valid(sil_mi_v) else null
	if sil_mi == null or sil_mi.get_parent() != src_mi.get_parent():
		if sil_mi != null:
			sil_mi.queue_free()
		sil_mi = MeshInstance3D.new()
		sil_mi.name = "PaintedSilhouetteWhite3D"
		sil_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sil_mi.layers = LAYER_SIL_ACTOR_WHITE
		sil_mi.material_override = _sil_white_mat
		src_mi.get_parent().add_child(sil_mi)
		_actor_sil_meshes[iid] = sil_mi

	var body_vis_mi: MeshInstance3D = a3.get("body_mesh_inst") as MeshInstance3D
	var body_ok: bool = (body_vis_mi != null and body_vis_mi.visible) if body_vis_mi != null else src_mi.visible
	sil_mi.visible = is_active and actor_visible and body_ok
	if sil_mi.visible:
		sil_mi.transform = src_mi.transform
		if sil_mi.mesh != src_mi.mesh:
			sil_mi.mesh = src_mi.mesh
		if sil_mi.skin != src_mi.skin:
			sil_mi.skin = src_mi.skin
		var skel_n: Skeleton3D = a3.get("skeleton") as Skeleton3D
		if skel_n != null and is_instance_valid(skel_n):
			var want_sp: NodePath = sil_mi.get_path_to(skel_n)
			if sil_mi.skeleton != want_sp:
				sil_mi.skeleton = want_sp
		elif sil_mi.skeleton != src_mi.skeleton:
			sil_mi.skeleton = src_mi.skeleton


func step_overlays(delta: float, reduced_motion: bool, synced_lights: Array) -> void:
	if not is_loaded or not is_active:
		return
	sync_dynamic_lights(synced_lights)
	var eff_en: bool = overlays_enabled and (not reduced_motion)
	if delta > 0.0 and eff_en:
		_anim_clock += delta
	# Smooth 0.85 Hz + 1.45 Hz dual-sine lantern/fire breath strictly inside [0.5, 2.0] Hz (Spec 2.6)
	_flicker_gain = 1.0 + (0.09 * sin(_anim_clock * TAU * 0.85) + 0.05 * sin(_anim_clock * TAU * 1.42)) if eff_en else 1.0
	for pm: ShaderMaterial in _all_proj_mats:
		if pm != null:
			pm.set_shader_parameter("enable_overlays", eff_en)
			pm.set_shader_parameter("anim_time", _anim_clock)
			pm.set_shader_parameter("flicker_gain", _flicker_gain)
	if eff_en:
		for ld_v: Variant in synced_lights:
			if ld_v is Dictionary:
				var omni_v: Variant = (ld_v as Dictionary).get("omni", null)
				if is_instance_valid(omni_v):
					var omni: OmniLight3D = omni_v as OmniLight3D
					if omni.light_color.r > omni.light_color.b:
						omni.light_energy *= _flicker_gain


func get_mask_viewports() -> Dictionary:
	return {"full": _vp_mask_full, "vis": _vp_mask_vis}


func get_sil_nodes_for_occluder(occ_id: String) -> Array:
	return (_sil_nodes_by_occ_id.get(occ_id, []) as Array).duplicate()


func set_only_occluder_sil_visible(only_occ_id: String = "") -> void:
	var show_all: bool = (only_occ_id == "")
	for k_v: Variant in _sil_nodes_by_occ_id.keys():
		var kid: String = str(k_v)
		var vis_k: bool = is_active and (show_all or kid == only_occ_id)
		var arr: Array = _sil_nodes_by_occ_id[k_v] as Array
		for n_v: Variant in arr:
			if is_instance_valid(n_v):
				(n_v as Node3D).visible = vis_k


func set_botany_sil_visible(enable: bool, botany_ids: Dictionary) -> void:
	for k_v: Variant in botany_ids.keys():
		var kid: String = str(k_v)
		if not _sil_nodes_by_occ_id.has(kid):
			continue
		var arr: Array = _sil_nodes_by_occ_id[kid] as Array
		for n_v: Variant in arr:
			if is_instance_valid(n_v):
				(n_v as Node3D).visible = is_active and enable


func cleanup_painted_backdrop() -> void:
	if is_loaded and is_active:
		set_active_mode(false)
	else:
		ProceduralMeshLib3D.set_arch_painted_lighting(false)
	for iid_v: Variant in _actor_sil_meshes.keys():
		var sm_v: Variant = _actor_sil_meshes[iid_v]
		if is_instance_valid(sm_v):
			var sm_n: Node = sm_v as Node
			if sm_n.get_parent() != null:
				sm_n.get_parent().remove_child(sm_n)
			sm_n.queue_free()
	_actor_sil_meshes.clear()
	for pn: Node3D in _spawned_proxy_nodes:
		if is_instance_valid(pn):
			if pn.get_parent() != null:
				pn.get_parent().remove_child(pn)
			pn.queue_free()
	_spawned_proxy_nodes.clear()
	_sil_nodes_by_occ_id.clear()
	_saved_mesh_states.clear()
	_snapshotted_mesh_ids.clear()
	_kept_proj_meshes.clear()
	_interact_lut_tex = null
	_interact_lut_img = null
	_interact_index_by_id.clear()
	_interact_id_by_index.clear()
	_all_proj_mats.clear()
	if is_instance_valid(_vp_mask_full):
		_vp_mask_full.queue_free()
	if is_instance_valid(_vp_mask_vis):
		_vp_mask_vis.queue_free()
	_vp_mask_full = null
	_vp_mask_vis = null
	_cam_mask_full = null
	_cam_mask_vis = null
	is_loaded = false
	is_active = false
