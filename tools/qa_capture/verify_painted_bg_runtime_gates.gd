extends SceneTree
## Painted Backdrop Spike (PR-C / TA-10): Automated Runtime Technical Gate Suite (Spec Section 6.1)
## Must run with isolated XDG_DATA_HOME / XDG_CONFIG_HOME / XDG_CACHE_HOME under xvfb-run + opengl3:
##   XDG_DATA_HOME=... XDG_CONFIG_HOME=... XDG_CACHE_HOME=... \
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path project \
##     --display-driver x11 --rendering-driver opengl3 --audio-driver Dummy \
##     --script /abs/path/to/tools/qa_capture/verify_painted_bg_runtime_gates.gd
##
## Verifies and writes raw metrics JSON (exits code 1 on any gate failure):
##   1. Projection Math Gate (3 cameras @ 1920x1080 vs whitebox color.png: mean_err <= 2/255, edge_shift <= 1.0 px)
##   2. 5-Checkpoint Real-Gameplay Occlusion & Silhouette Gate (门楼前 -> 穿门洞 -> 院内檐下 -> 古樟后 -> 院墙前)
##   3. AB-14 Character Readability (torso/ground >= 0.60) & +-30% Underfoot Local Light Probe ([0.70, 1.30])
##   4. Grounding & Bridge Deck Non-Regression Gate ([-0.005, +0.020] m, bridge err <= 0.015 m)
##   5. Missing-Zone Fallback (`qinglan_pass`) & `KEY_F9` Debug A/B Toggle Gate (InputRouter + NotifyHub)
##   6. Frame-Time Performance Gate @ Yaolu Entrance 1080p (painted vs legacy delta <= +10%)

const TripoRigMod = preload("res://src/presentation/world3d/actors/tripo_character_rig_3d.gd")
const DT: float = 1.0 / 60.0
const VIEW_SZ := Vector2i(1920, 1080)


func _init() -> void:
	call_deferred("_run_gates")


func _check_isolated_xdg() -> bool:
	var xdg_data: String = OS.get_environment("XDG_DATA_HOME").strip_edges()
	var home_dir: String = OS.get_environment("HOME").strip_edges()
	if xdg_data == "" or (home_dir != "" and xdg_data == home_dir + "/.local/share"):
		printerr("[verify_painted_bg_runtime_gates] ERROR: Must run with isolated XDG_DATA_HOME / XDG_CONFIG_HOME / XDG_CACHE_HOME.")
		return false
	return true


func _wait_draw(frames: int = 5) -> void:
	RenderingServer.render_loop_enabled = true
	for _i: int in range(frames):
		await process_frame
	await RenderingServer.frame_post_draw


func _measure_projection_pair(proj_img: Image, ref_img: Image) -> Dictionary:
	var w: int = mini(proj_img.get_width(), ref_img.get_width())
	var h: int = mini(proj_img.get_height(), ref_img.get_height())
	var abs_sum_255: float = 0.0
	var max_err_255: float = 0.0
	var hist := PackedInt32Array()
	hist.resize(256)
	hist.fill(0)

	# Compute pixel RGB difference across all 1920x1080 pixels (stride 1!)
	var p_bytes: PackedByteArray = proj_img.get_data()
	var r_bytes: PackedByteArray = ref_img.get_data()
	var use_fast_rgb8: bool = (
		proj_img.get_format() == ref_img.get_format()
		and (proj_img.get_format() == Image.FORMAT_RGB8 or proj_img.get_format() == Image.FORMAT_RGBA8)
	)
	var bpp: int = 3 if proj_img.get_format() == Image.FORMAT_RGB8 else 4
	var total_channels: int = w * h * 3

	if use_fast_rgb8 and p_bytes.size() >= w * h * bpp and r_bytes.size() >= w * h * bpp:
		var n_px: int = w * h
		for i: int in range(n_px):
			var base: int = i * bpp
			var dr: int = absi(int(p_bytes[base]) - int(r_bytes[base]))
			var dg: int = absi(int(p_bytes[base + 1]) - int(r_bytes[base + 1]))
			var db: int = absi(int(p_bytes[base + 2]) - int(r_bytes[base + 2]))
			abs_sum_255 += float(dr + dg + db)
			var m3: int = maxi(dr, maxi(dg, db))
			if float(m3) > max_err_255:
				max_err_255 = float(m3)
			hist[clampi(m3, 0, 255)] += 1
	else:
		for y: int in range(h):
			for x: int in range(w):
				var cp: Color = proj_img.get_pixel(x, y)
				var cr: Color = ref_img.get_pixel(x, y)
				var drf: float = absf(cp.r - cr.r) * 255.0
				var dgf: float = absf(cp.g - cr.g) * 255.0
				var dbf: float = absf(cp.b - cr.b) * 255.0
				abs_sum_255 += drf + dgf + dbf
				var m3f: float = maxf(drf, maxf(dgf, dbf))
				max_err_255 = maxf(max_err_255, m3f)
				hist[clampi(int(round(m3f)), 0, 255)] += 1

	var p99_target: int = int(floor(float(w * h) * 0.99))
	var acc_h: int = 0
	var p99_err_255: int = 0
	for bi: int in range(256):
		acc_h += hist[bi]
		if acc_h >= p99_target:
			p99_err_255 = bi
			break

	# Edge alignment check on 1-pixel grid within central 1880x1040 window (byte buffer scan, exact 1px local search)
	var edge_dists: Array[float] = []
	var ref_edge_grid := PackedByteArray()
	ref_edge_grid.resize(w * h)
	ref_edge_grid.fill(0)

	var p_rgb8: Image = proj_img
	if p_rgb8.get_format() != Image.FORMAT_RGB8:
		p_rgb8 = proj_img.duplicate() as Image
		p_rgb8.convert(Image.FORMAT_RGB8)
	var r_rgb8: Image = ref_img
	if r_rgb8.get_format() != Image.FORMAT_RGB8:
		r_rgb8 = ref_img.duplicate() as Image
		r_rgb8.convert(Image.FORMAT_RGB8)
	var pb: PackedByteArray = p_rgb8.get_data()
	var rb: PackedByteArray = r_rgb8.get_data()
	var stride_b: int = w * 3

	for y: int in range(2, h - 2):
		var row_i: int = y * stride_b
		var row_next: int = (y + 1) * stride_b
		var grid_row: int = y * w
		for x: int in range(2, w - 2):
			var idx: int = row_i + x * 3
			var idx_r: int = idx + 3
			var idx_d: int = row_next + x * 3
			var gx: int = absi(int(rb[idx_r]) - int(rb[idx])) + absi(int(rb[idx_r + 1]) - int(rb[idx + 1])) + absi(int(rb[idx_r + 2]) - int(rb[idx + 2]))
			var gy: int = absi(int(rb[idx_d]) - int(rb[idx])) + absi(int(rb[idx_d + 1]) - int(rb[idx + 1])) + absi(int(rb[idx_d + 2]) - int(rb[idx + 2]))
			if gx + gy > 36:
				ref_edge_grid[grid_row + x] = 1

	for y2: int in range(8, h - 8, 2):
		var row_p: int = y2 * stride_b
		var row_pn: int = (y2 + 1) * stride_b
		for x2: int in range(8, w - 8, 2):
			var pidx: int = row_p + x2 * 3
			var pidx_r: int = pidx + 3
			var pidx_d: int = row_pn + x2 * 3
			var pgx: int = absi(int(pb[pidx_r]) - int(pb[pidx])) + absi(int(pb[pidx_r + 1]) - int(pb[pidx + 1])) + absi(int(pb[pidx_r + 2]) - int(pb[pidx + 2]))
			var pgy: int = absi(int(pb[pidx_d]) - int(pb[pidx])) + absi(int(pb[pidx_d + 1]) - int(pb[pidx + 1])) + absi(int(pb[pidx_d + 2]) - int(pb[pidx + 2]))
			if pgx + pgy <= 36:
				continue
			var best_d2: float = 25.0
			for dy: int in range(-4, 5):
				var row_off: int = (y2 + dy) * w
				for dx: int in range(-4, 5):
					if ref_edge_grid[row_off + x2 + dx] == 1:
						var d2: float = float(dx * dx + dy * dy)
						if d2 < best_d2:
							best_d2 = d2
			edge_dists.append(sqrt(best_d2))

	var mean_edge_shift: float = 0.0
	for ed: float in edge_dists:
		mean_edge_shift += ed
	if not edge_dists.is_empty():
		mean_edge_shift /= float(edge_dists.size())

	var mean_err_255: float = abs_sum_255 / maxf(1.0, float(total_channels))
	return {
		"mean_abs_err_255": snappedf(mean_err_255, 0.001),
		"p99_abs_err_255": p99_err_255,
		"max_abs_err_255": snappedf(max_err_255, 0.1),
		"edge_sample_count": edge_dists.size(),
		"mean_edge_shift_px": snappedf(mean_edge_shift, 0.001),
	}


func _drive_actor_along_waypoints(
	ctrl: Node,
	gu: Node2D,
	waypoints: Array[Vector2],
	z_bounds: Rect2,
	max_frames_per_leg: int = 260,
	stop_tol: float = 14.0
) -> bool:
	var all_reached: bool = true
	for wp: Vector2 in waypoints:
		gu.set("has_move_waypoint", true)
		gu.set("move_waypoint", wp)
		var reached: bool = false
		for _f: int in range(max_frames_per_leg):
			ctrl.call("step_world_and_combat", DT, z_bounds)
			if gu.position.distance_to(wp) <= stop_tol:
				reached = true
				break
		if not reached:
			all_reached = false
	gu.set("has_move_waypoint", false)
	return all_reached


func _measure_actor_mask_visibility(full_img: Image, vis_img: Image) -> Dictionary:
	var w: int = mini(full_img.get_width(), vis_img.get_width())
	var h: int = mini(full_img.get_height(), vis_img.get_height())
	var full_px: int = 0
	var vis_px: int = 0
	var occ_sil_px: int = 0
	var occ_pts: Array[Vector2i] = []
	var vis_pts: Array[Vector2i] = []
	for y: int in range(3, h - 3):
		for x: int in range(3, w - 3):
			var fm: float = full_img.get_pixel(x, y).r
			if fm > 0.45:
				full_px += 1
				var vm: float = vis_img.get_pixel(x, y).r
				if vm > 0.45:
					vis_px += 1
					if (
						vis_pts.size() < 96
						and fm > 0.88
						and vm > 0.88
						and vis_img.get_pixel(x - 3, y).r > 0.85
						and vis_img.get_pixel(x + 3, y).r > 0.85
						and vis_img.get_pixel(x, y - 3).r > 0.85
						and vis_img.get_pixel(x, y + 3).r > 0.85
					):
						vis_pts.append(Vector2i(x, y))
				if (fm - vm) > 0.36 and vm < 0.46:
					occ_sil_px += 1
					if occ_pts.size() < 64:
						occ_pts.append(Vector2i(x, y))
	var ratio: float = float(vis_px) / maxf(1.0, float(full_px))
	return {
		"full_mask_px": full_px,
		"visible_mask_px": vis_px,
		"occluded_silhouette_mask_px": occ_sil_px,
		"visible_ratio": snappedf(ratio, 0.001),
		"sample_occ_pts": occ_pts,
		"sample_vis_pts": vis_pts,
	}


func _hue_deg_from_rgb(c: Color) -> float:
	return c.h * 360.0


func _abs_hue_diff_deg(a: Color, b: Color) -> float:
	return absf(wrapf((a.h - b.h) * 360.0, -180.0, 180.0))


func _measure_actor_style_integration(
	with_actor_img: Image,
	raw_albedo_img: Image,
	ground_only_img: Image,
	full_mask_img: Image,
	fallback_bg_sat: float
) -> Dictionary:
	var w: int = with_actor_img.get_width()
	var h: int = with_actor_img.get_height()
	var cx: int = w / 2
	var cy: int = h / 2
	var has_m: bool = (full_mask_img != null and not full_mask_img.is_empty())
	var mw: int = full_mask_img.get_width() if has_m else 1
	var mh: int = full_mask_img.get_height() if has_m else 1

	# Build 1080p silhouette mask + 2px eroded interior mask (120px-tall actor: cy-122 .. cy-8)
	var roi_x0: int = cx - 44
	var roi_w: int = 89
	var roi_y0: int = cy - 122
	var roi_h: int = 114
	var sil_mask := PackedByteArray()
	sil_mask.resize(roi_w * roi_h)
	sil_mask.fill(0)
	for ry: int in range(roi_h):
		var py_o: int = roi_y0 + ry
		for rx: int in range(roi_w):
			var px_o: int = roi_x0 + rx
			var ca: Color = with_actor_img.get_pixel(px_o, py_o)
			var cg: Color = ground_only_img.get_pixel(px_o, py_o)
			var diff_255: float = maxf(absf(ca.r - cg.r), maxf(absf(ca.g - cg.g), absf(ca.b - cg.b))) * 255.0
			if diff_255 > 7.0:
				sil_mask[ry * roi_w + rx] = 1

	var inner_mask := PackedByteArray()
	inner_mask.resize(roi_w * roi_h)
	inner_mask.fill(0)
	for ry_i: int in range(2, roi_h - 2):
		for rx_i: int in range(2, roi_w - 2):
			var ok_in: bool = true
			for dy_i: int in range(-2, 3):
				for dx_i: int in range(-2, 3):
					if sil_mask[(ry_i + dy_i) * roi_w + (rx_i + dx_i)] == 0:
						ok_in = false
						break
				if not ok_in:
					break
			if ok_in:
				inner_mask[ry_i * roi_w + rx_i] = 1

	var inner_1px := PackedByteArray()
	inner_1px.resize(roi_w * roi_h)
	inner_1px.fill(0)
	for ry_1: int in range(1, roi_h - 1):
		for rx_1: int in range(1, roi_w - 1):
			if (
				sil_mask[ry_1 * roi_w + rx_1] == 1
				and sil_mask[ry_1 * roi_w + rx_1 - 1] == 1
				and sil_mask[ry_1 * roi_w + rx_1 + 1] == 1
				and sil_mask[(ry_1 - 1) * roi_w + rx_1] == 1
				and sil_mask[(ry_1 + 1) * roi_w + rx_1] == 1
			):
				inner_1px[ry_1 * roi_w + rx_1] = 1

	# 1) Partition interior pixels using raw_albedo_img (1:1 unshaded albedo_tex) into:
	#    - skin_face_hand zone (face/neck cy-108..cy-78 or side hands cy-66..cy-40)
	#    - upper+mid torso robe pixels (cy-84..cy-42) -> dominant primary_garment UV cluster
	var torso_sum: float = 0.0
	var torso_cnt: int = 0
	var skin_fin_r: float = 0.0
	var skin_fin_g: float = 0.0
	var skin_fin_b: float = 0.0
	var skin_cnt: int = 0

	var cand_raw_cols: Array[Color] = []
	var cand_fin_cols: Array[Color] = []

	for ry_s: int in range(1, roi_h - 1):
		var py_s: int = roi_y0 + ry_s
		for rx_s: int in range(1, roi_w - 1):
			if inner_1px[ry_s * roi_w + rx_s] == 0:
				continue
			var px_s: int = roi_x0 + rx_s
			var c_raw: Color = raw_albedo_img.get_pixel(px_s, py_s)
			var c_fin: Color = with_actor_img.get_pixel(px_s, py_s)
			var raw_luma_255: float = (0.299 * c_raw.r + 0.587 * c_raw.g + 0.114 * c_raw.b) * 255.0
			var fin_luma_255: float = (0.299 * c_fin.r + 0.587 * c_fin.g + 0.114 * c_fin.b) * 255.0

			var in_head_or_hand: bool = (
				(py_s <= cy - 78 and absi(px_s - cx) <= 13)
				or (absi(px_s - cx) >= 11 and py_s >= cy - 66 and py_s <= cy - 40)
			)
			var is_skin: bool = (
				in_head_or_hand
				and fin_luma_255 >= 48.0
				and (c_raw.r - c_raw.b) > 0.095
				and (c_raw.r - c_raw.g) > 0.050
				and c_raw.r > 0.44
				and c_raw.b > 0.18
			)
			if is_skin:
				skin_fin_r += c_fin.r
				skin_fin_g += c_fin.g
				skin_fin_b += c_fin.b
				skin_cnt += 1

			if inner_mask[ry_s * roi_w + rx_s] == 1 and py_s >= cy - 84 and py_s <= cy - 42 and px_s >= cx - 13 and px_s <= cx + 13:
				if fin_luma_255 >= 38.0:
					torso_sum += fin_luma_255
					torso_cnt += 1
				if (not is_skin) and raw_luma_255 >= 18.0 and raw_luma_255 <= 246.0:
					cand_raw_cols.append(c_raw)
					cand_fin_cols.append(c_fin)

	# Dominant primary_garment material zone: medoid of cand_raw_cols in RGB space (separates robe from belt/collar/scabbard)
	var dom_raw := Color(0.25, 0.25, 0.25)
	if not cand_raw_cols.is_empty():
		var best_neighbors: int = -1
		var step_m: int = maxi(1, cand_raw_cols.size() / 48)
		for idx_m: int in range(0, cand_raw_cols.size(), step_m):
			var cm: Color = cand_raw_cols[idx_m]
			var nb: int = 0
			for c2: Color in cand_raw_cols:
				var d_rgb: float = maxf(absf(cm.r - c2.r), maxf(absf(cm.g - c2.g), absf(cm.b - c2.b)))
				if d_rgb <= 0.085:
					nb += 1
			if nb > best_neighbors:
				best_neighbors = nb
				dom_raw = cm

	var raw_g_r: float = 0.0
	var raw_g_g: float = 0.0
	var raw_g_b: float = 0.0
	var fin_g_r: float = 0.0
	var fin_g_g: float = 0.0
	var fin_g_b: float = 0.0
	var raw_sat_sum: float = 0.0
	var fin_sat_sum: float = 0.0
	var zone_cnt: int = 0
	var patch_fin_cols: Array[Color] = []

	for idx_z: int in range(cand_raw_cols.size()):
		var cr_z: Color = cand_raw_cols[idx_z]
		var cf_z: Color = cand_fin_cols[idx_z]
		var d_dom: float = maxf(absf(cr_z.r - dom_raw.r), maxf(absf(cr_z.g - dom_raw.g), absf(cr_z.b - dom_raw.b)))
		if d_dom <= 0.11:
			raw_g_r += cr_z.r
			raw_g_g += cr_z.g
			raw_g_b += cr_z.b
			fin_g_r += cf_z.r
			fin_g_g += cf_z.g
			fin_g_b += cf_z.b
			var rmax: float = maxf(cr_z.r, maxf(cr_z.g, cr_z.b))
			var rmin: float = minf(cr_z.r, minf(cr_z.g, cr_z.b))
			var fmax: float = maxf(cf_z.r, maxf(cf_z.g, cf_z.b))
			var fmin: float = minf(cf_z.r, minf(cf_z.g, cf_z.b))
			raw_sat_sum += ((rmax - rmin) / maxf(0.001, rmax))
			fin_sat_sum += ((fmax - fmin) / maxf(0.001, fmax))
			zone_cnt += 1
			if d_dom <= 0.042 and _abs_hue_diff_deg(cr_z, dom_raw) <= 12.0:
				patch_fin_cols.append(cf_z)

	var zn_f: float = maxf(1.0, float(zone_cnt))
	var mean_raw_garment := Color(raw_g_r / zn_f, raw_g_g / zn_f, raw_g_b / zn_f)
	var mean_fin_garment := Color(fin_g_r / zn_f, fin_g_g / zn_f, fin_g_b / zn_f)
	var raw_primary_sat: float = raw_sat_sum / zn_f
	var char_primary_sat: float = fin_sat_sum / zn_f
	var garment_sat_retention: float = char_primary_sat / maxf(0.02, raw_primary_sat)
	var sat_rel_diff_vs_raw: float = absf(char_primary_sat - raw_primary_sat) / maxf(0.02, raw_primary_sat)
	var garment_hue_deg: float = _hue_deg_from_rgb(mean_fin_garment)
	var garment_hue_drift_deg: float = (
		_abs_hue_diff_deg(mean_fin_garment, mean_raw_garment)
		if raw_primary_sat >= 0.08
		else 0.0
	)

	# D1.2 Intra-zone camo blotch check strictly inside uniform primary_garment UV patch
	var intra_zone_camo_blotch_pct: float = 0.0
	if patch_fin_cols.size() >= 8:
		var pr_sum: float = 0.0
		var pg_sum: float = 0.0
		var pb_sum: float = 0.0
		for p_acc: Color in patch_fin_cols:
			pr_sum += p_acc.r
			pg_sum += p_acc.g
			pb_sum += p_acc.b
		var pn_f: float = float(patch_fin_cols.size())
		var mean_patch_fin := Color(pr_sum / pn_f, pg_sum / pn_f, pb_sum / pn_f)
		var blotch_cnt: int = 0
		for pf_c: Color in patch_fin_cols:
			var pmax: float = maxf(pf_c.r, maxf(pf_c.g, pf_c.b))
			var pmin: float = minf(pf_c.r, minf(pf_c.g, pf_c.b))
			var psat: float = (pmax - pmin) / maxf(0.001, pmax)
			if psat > 0.09 and _abs_hue_diff_deg(pf_c, mean_patch_fin) > 28.0:
				blotch_cnt += 1
		intra_zone_camo_blotch_pct = float(blotch_cnt) * 100.0 / float(patch_fin_cols.size())

	# D1.3 Body-part distinguishability (face/hand skin vs primary_garment in 1:1 rendered image)
	var part_skin_luma_diff_255: float = 0.0
	var part_skin_hue_diff_deg: float = 0.0
	if skin_cnt > 0 and zone_cnt > 0:
		var sk_f: float = float(skin_cnt)
		var mean_fin_skin := Color(skin_fin_r / sk_f, skin_fin_g / sk_f, skin_fin_b / sk_f)
		var sk_luma_255: float = (0.299 * mean_fin_skin.r + 0.587 * mean_fin_skin.g + 0.114 * mean_fin_skin.b) * 255.0
		var cl_luma_255: float = (0.299 * mean_fin_garment.r + 0.587 * mean_fin_garment.g + 0.114 * mean_fin_garment.b) * 255.0
		part_skin_luma_diff_255 = absf(sk_luma_255 - cl_luma_255)
		part_skin_hue_diff_deg = _abs_hue_diff_deg(mean_fin_skin, mean_fin_garment)

	# 2) Surrounding unshadowed ground brightness (from ground_only_img on left/right of feet)
	var gnd_sum: float = 0.0
	var gnd_cnt: int = 0
	for off_x: int in [-52, 52]:
		for py_g: int in range(cy - 14, cy + 14, 4):
			for px_g: int in range(cx + off_x - 12, cx + off_x + 13, 4):
				var col_g: Color = ground_only_img.get_pixel(px_g, py_g)
				gnd_sum += (0.299 * col_g.r + 0.587 * col_g.g + 0.114 * col_g.b) * 255.0
				gnd_cnt += 1

	# 3) Comparable surrounding painted backdrop chromatic saturation
	var bg_sat_sum: float = 0.0
	var bg_sat_cnt: int = 0
	for py_b: int in range(maxi(0, cy - 220), mini(h, cy + 140), 4):
		for px_b: int in range(maxi(0, cx - 260), mini(w, cx + 260), 4):
			var cb: Color = ground_only_img.get_pixel(px_b, py_b)
			var bmax: float = maxf(cb.r, maxf(cb.g, cb.b))
			var bmin: float = minf(cb.r, minf(cb.g, cb.b))
			if bmax > 0.10:
				var bsat: float = (bmax - bmin) / bmax
				if bsat > 0.08:
					bg_sat_sum += bsat
					bg_sat_cnt += 1

	var t_luma: float = torso_sum / maxf(1.0, float(torso_cnt))
	var g_luma: float = gnd_sum / maxf(1.0, float(gnd_cnt))
	var ratio: float = t_luma / maxf(1.0, g_luma)
	var bg_sat: float = (bg_sat_sum / float(bg_sat_cnt)) if bg_sat_cnt >= 25 else fallback_bg_sat

	# B.3 Interior pinhole check inside solid central torso column (detects discarded/missing fragments)
	var opaque_pinhole_px: int = 0
	for py_p: int in range(cy - 80, cy - 44):
		for px_in: int in range(cx - 7, cx + 8):
			var ca_in: Color = with_actor_img.get_pixel(px_in, py_p)
			var cr_in: Color = raw_albedo_img.get_pixel(px_in, py_p)
			var cg_in: Color = ground_only_img.get_pixel(px_in, py_p)
			var l1_fin: float = (absf(ca_in.r - cg_in.r) + absf(ca_in.g - cg_in.g) + absf(ca_in.b - cg_in.b)) * 255.0
			var l1_raw: float = (absf(cr_in.r - cg_in.r) + absf(cr_in.g - cg_in.g) + absf(cr_in.b - cg_in.b)) * 255.0
			if l1_fin < 1.5 and l1_raw < 1.5:
				opaque_pinhole_px += 1

	var contour_px: int = 0
	var ink_outline_px: int = 0
	var ink_luma_thresh: float = minf(g_luma - 12.0, 96.0)
	for ry2: int in range(1, roi_h - 1):
		var py_c: int = roi_y0 + ry2
		for rx2: int in range(1, roi_w - 1):
			var idx_c: int = ry2 * roi_w + rx2
			if sil_mask[idx_c] == 0:
				continue
			var is_edge: bool = (
				sil_mask[idx_c - 1] == 0
				or sil_mask[idx_c + 1] == 0
				or sil_mask[idx_c - roi_w] == 0
				or sil_mask[idx_c + roi_w] == 0
			)
			if not is_edge:
				continue
			contour_px += 1
			var min_edge_luma: float = 255.0
			for dy_e: int in range(-1, 2):
				for dx_e: int in range(-1, 2):
					if sil_mask[(ry2 + dy_e) * roi_w + (rx2 + dx_e)] == 1:
						var ce: Color = with_actor_img.get_pixel(roi_x0 + rx2 + dx_e, py_c + dy_e)
						var le: float = (0.299 * ce.r + 0.587 * ce.g + 0.114 * ce.b) * 255.0
						if le < min_edge_luma:
							min_edge_luma = le
			if min_edge_luma <= ink_luma_thresh:
				ink_outline_px += 1
	var outline_cov: float = float(ink_outline_px) / maxf(1.0, float(contour_px))

	# 5) P0-1.4 Underfoot contact shadow & sun_dir (+X, +Y) directional multiply shadow visibility (>= 8/255 drop)
	var contact_drop_sum: float = 0.0
	var contact_cnt: int = 0
	for py_cs: int in range(cy - 13, cy + 10):
		for px_cs: int in range(cx - 22, cx + 23):
			if has_m:
				var mx_c: int = clampi(int(floor((float(px_cs) + 0.5) / float(w) * float(mw))), 0, mw - 1)
				var my_c: int = clampi(int(floor((float(py_cs) + 0.5) / float(h) * float(mh))), 0, mh - 1)
				if full_mask_img.get_pixel(mx_c, my_c).r > 0.35:
					continue
			var cg_c: Color = ground_only_img.get_pixel(px_cs, py_cs)
			var ca_c: Color = with_actor_img.get_pixel(px_cs, py_cs)
			var drop_c: float = ((0.299 * cg_c.r + 0.587 * cg_c.g + 0.114 * cg_c.b) - (0.299 * ca_c.r + 0.587 * ca_c.g + 0.114 * ca_c.b)) * 255.0
			if drop_c > 2.0:
				contact_drop_sum += drop_c
				contact_cnt += 1
	var contact_drop_255: float = contact_drop_sum / maxf(1.0, float(contact_cnt))

	var dir_drop_sum: float = 0.0
	var dir_cnt: int = 0
	for py_ds: int in range(cy + 4, cy + 28):
		for px_ds: int in range(cx + 12, cx + 52):
			if has_m:
				var mx_d: int = clampi(int(floor((float(px_ds) + 0.5) / float(w) * float(mw))), 0, mw - 1)
				var my_d: int = clampi(int(floor((float(py_ds) + 0.5) / float(h) * float(mh))), 0, mh - 1)
				if full_mask_img.get_pixel(mx_d, my_d).r > 0.25:
					continue
			var cg_d: Color = ground_only_img.get_pixel(px_ds, py_ds)
			var ca_d: Color = with_actor_img.get_pixel(px_ds, py_ds)
			var drop_d: float = ((0.299 * cg_d.r + 0.587 * cg_d.g + 0.114 * cg_d.b) - (0.299 * ca_d.r + 0.587 * ca_d.g + 0.114 * ca_d.b)) * 255.0
			if drop_d > 2.0:
				dir_drop_sum += drop_d
				dir_cnt += 1
	var dir_drop_255: float = dir_drop_sum / maxf(1.0, float(dir_cnt))

	return {
		"torso_samples": torso_cnt,
		"garment_zone_samples": zone_cnt,
		"skin_zone_samples": skin_cnt,
		"torso_luma_255": snappedf(t_luma, 0.1),
		"ground_luma_255": snappedf(g_luma, 0.1),
		"torso_to_ground_ratio": snappedf(ratio, 0.001),
		"raw_primary_sat": snappedf(raw_primary_sat, 0.001),
		"char_primary_sat": snappedf(char_primary_sat, 0.001),
		"backdrop_comparable_sat": snappedf(bg_sat, 0.001),
		"garment_sat_retention": snappedf(garment_sat_retention, 0.01),
		"sat_rel_diff_vs_raw": snappedf(sat_rel_diff_vs_raw, 0.001),
		"garment_hue_deg": snappedf(garment_hue_deg, 0.1),
		"garment_hue_drift_deg": snappedf(garment_hue_drift_deg, 0.1),
		"intra_zone_camo_blotch_pct": snappedf(intra_zone_camo_blotch_pct, 0.01),
		"part_skin_vs_cloth_luma_diff_255": snappedf(part_skin_luma_diff_255, 0.1),
		"part_skin_vs_cloth_hue_diff_deg": snappedf(part_skin_hue_diff_deg, 0.1),
		"opaque_pinhole_px": opaque_pinhole_px,
		"contour_px": contour_px,
		"ink_outline_px": ink_outline_px,
		"ink_outline_coverage": snappedf(outline_cov, 0.001),
		"contact_shadow_px": contact_cnt,
		"contact_shadow_drop_255": snappedf(contact_drop_255, 0.1),
		"directional_shadow_px": dir_cnt,
		"directional_shadow_drop_255": snappedf(dir_drop_255, 0.1),
	}


func _evaluate_actor_gate_pass(actor_id: String, stat: Dictionary) -> Dictionary:
	## Unified non-exempt gate predicate (D1 + D2): identical rules for all heroes & NPCs.
	var ratio: float = float(stat["torso_to_ground_ratio"])
	var sat_ret: float = float(stat["garment_sat_retention"])
	var sat_diff_raw: float = float(stat["sat_rel_diff_vs_raw"])
	var csat: float = float(stat["char_primary_sat"])
	var bsat: float = float(stat["backdrop_comparable_sat"])
	var hue_drift: float = float(stat["garment_hue_drift_deg"])
	var hue_deg: float = float(stat["garment_hue_deg"])
	var camo_pct: float = float(stat["intra_zone_camo_blotch_pct"])
	var skin_cnt: int = int(stat["skin_zone_samples"])
	var part_dluma: float = float(stat["part_skin_vs_cloth_luma_diff_255"])
	var part_dhue: float = float(stat["part_skin_vs_cloth_hue_diff_deg"])
	var pinholes: int = int(stat["opaque_pinhole_px"])
	var out_px: int = int(stat["ink_outline_px"])
	var out_cov: float = float(stat["ink_outline_coverage"])
	var c_shd: float = float(stat["contact_shadow_drop_255"])
	var d_shd: float = float(stat["directional_shadow_drop_255"])

	var gu_cyan_ok: bool = true
	if actor_id.begins_with("gu_changqing"):
		# D1.4: Gu Changqing primary robe MUST stay in deep cyan-teal band (~185-225 deg), never purple (>232 deg)
		gu_cyan_ok = (hue_deg >= 175.0 and hue_deg <= 228.0)

	var ok: bool = (
		ratio >= 0.60
		and ratio <= 0.85
		and sat_ret >= 0.80
		and sat_diff_raw <= 0.20
		and csat <= bsat * 1.20
		and hue_drift <= 12.0
		and gu_cyan_ok
		and camo_pct <= 2.0
		and skin_cnt >= 3
		and (part_dluma >= 15.0 or part_dhue >= 20.0)
		and pinholes == 0
		and out_px >= 55
		and out_cov >= 0.45
		and c_shd >= 8.0
		and d_shd >= 8.0
	)
	var reason: String = (
		"ratio=%.3f [0.60..0.85], hue_drift=%.1fdeg <=12 (hue=%.1fdeg), sat_ret=%.2f >=0.80 (diff_raw=%.3f <=0.20, csat=%.3f <=%.3f), part_diff=(%.1f luma / %.1fdeg, skin_px=%d), camo=%.2f%% <=2%%, pinholes=%d, outline=%dpx/%.2f, shd=(%.1f, %.1f)"
		% [
			ratio, hue_drift, hue_deg, sat_ret, sat_diff_raw, csat, bsat * 1.20,
			part_dluma, part_dhue, skin_cnt, camo_pct, pinholes, out_px, out_cov, c_shd, d_shd
		]
	)
	return {"ok": ok, "reason": reason}


func _capture_actor_raw_albedo(stage: Node, pnode: Node2D, sub_vp: SubViewport) -> Image:
	var amap: Dictionary = stage.get("actor_3d_map") as Dictionary
	var a3: Node = amap.get(pnode.get_instance_id(), null) as Node
	if a3 != null and is_instance_valid(a3) and a3.has_method("set_debug_raw_albedo_unshaded"):
		a3.call("set_debug_raw_albedo_unshaded", true)
		stage.call("_process", DT)
		await _wait_draw(1)
		var raw_im: Image = sub_vp.get_texture().get_image()
		a3.call("set_debug_raw_albedo_unshaded", false)
		stage.call("_process", DT)
		await _wait_draw(1)
		return raw_im
	return sub_vp.get_texture().get_image()


func _collect_actor_min_y_m(node3d: Node3D) -> float:
	var min_y: float = 9999.0
	var root_inv: Transform3D = node3d.global_transform.affine_inverse()
	var stack: Array[Node] = [node3d]
	while not stack.is_empty():
		var cur: Node = stack.pop_back() as Node
		for ch: Node in cur.get_children():
			stack.append(ch)
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if (
				not mi.visible
				or mi.mesh == null
				or mi.name == "PaintedSilhouetteWhite3D"
				or mi.name == "ActorSunShadowDecal3D"
				or mi.name.begins_with("ContactShadow")
			):
				continue
			var rel: Transform3D = root_inv * mi.global_transform
			var skel: Skeleton3D = mi.get_parent() as Skeleton3D
			var skin_res: Skin = mi.skin
			for si: int in range(mi.mesh.get_surface_count()):
				var arr: Array = mi.mesh.surface_get_arrays(si)
				if arr.size() <= Mesh.ARRAY_VERTEX:
					continue
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
				var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES] as PackedInt32Array if arr.size() > Mesh.ARRAY_BONES and arr[Mesh.ARRAY_BONES] != null else PackedInt32Array()
				var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array if arr.size() > Mesh.ARRAY_WEIGHTS and arr[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
				if skel != null and not bones.is_empty() and not weights.is_empty():
					var skel_rel: Transform3D = root_inv * skel.global_transform
					var bcnt: int = skel.get_bone_count()
					var skin_mats: Array[Transform3D] = []
					if skin_res != null and skin_res.get_bind_count() > 0:
						var scnt: int = skin_res.get_bind_count()
						skin_mats.resize(scnt)
						for j: int in range(scnt):
							var b_name: StringName = skin_res.get_bind_name(j)
							var b_i: int = skel.find_bone(b_name) if String(b_name) != "" else skin_res.get_bind_bone(j)
							if b_i >= 0 and b_i < bcnt:
								skin_mats[j] = skel.get_bone_global_pose(b_i) * skin_res.get_bind_pose(j)
							else:
								skin_mats[j] = Transform3D.IDENTITY
					else:
						skin_mats.resize(bcnt)
						for bi: int in range(bcnt):
							skin_mats[bi] = skel.get_bone_global_pose(bi) * skel.get_bone_global_rest(bi).affine_inverse()
					var b_per_v: int = bones.size() / maxi(1, verts.size())
					var mat_cnt: int = skin_mats.size()
					for vi: int in range(0, verts.size(), 2):
						var vp: Vector3 = verts[vi]
						var acc: Vector3 = Vector3.ZERO
						var wsum: float = 0.0
						var base_i: int = vi * b_per_v
						for k: int in range(b_per_v):
							var w_f: float = weights[base_i + k]
							if w_f > 0.0001:
								var bidx: int = bones[base_i + k]
								if bidx >= 0 and bidx < mat_cnt:
									acc += (skin_mats[bidx] * vp) * w_f
									wsum += w_f
						var p_sk: Vector3 = (acc / wsum) if wsum > 0.001 else vp
						var py: float = (skel_rel * p_sk).y
						if py < min_y:
							min_y = py
				else:
					for vi2: int in range(0, verts.size(), 2):
						var py2: float = (rel * verts[vi2]).y
						if py2 < min_y:
							min_y = py2
	return min_y if min_y < 9000.0 else 0.0


func _eval_ring_poly_y(poly: Array[Vector2], x_val: float) -> float:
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


func _build_ring_occ_meta(occ: Dictionary, masks_dir: String, pb_world: PaintedBackdrop3D) -> Dictionary:
	var oid: String = str(occ.get("id", ""))
	var cat: String = str(occ.get("category", "")).to_lower()
	var proxy_mode: String = str(occ.get("proxy", "card"))
	var mask_rel: String = str(occ.get("mask", ""))
	var mask_file: String = mask_rel.get_file()
	var mask_path: String = masks_dir + mask_file
	if not FileAccess.file_exists(mask_path) and FileAccess.file_exists(mask_rel):
		mask_path = mask_rel
	var mask_im: Image = Image.load_from_file(mask_path) if FileAccess.file_exists(mask_path) else null
	if mask_im != null and mask_im.is_compressed():
		mask_im.decompress()
	if mask_im != null and mask_im.get_format() != Image.FORMAT_L8:
		mask_im.convert(Image.FORMAT_L8)

	var w: int = mask_im.get_width() if mask_im != null else 2400
	var h: int = mask_im.get_height() if mask_im != null else 1400
	var m_bytes: PackedByteArray = mask_im.get_data() if mask_im != null else PackedByteArray()
	var mask_min_x: int = w
	var mask_max_x: int = 0
	var mask_min_y: int = h
	var mask_max_y: int = 0
	if not m_bytes.is_empty():
		for y: int in range(0, h, 2):
			var row_o: int = y * w
			for x: int in range(0, w, 2):
				if int(m_bytes[row_o + x]) > 89:
					if x < mask_min_x:
						mask_min_x = x
					if x > mask_max_x:
						mask_max_x = x
					if y < mask_min_y:
						mask_min_y = y
					if y > mask_max_y:
						mask_max_y = y
	if mask_max_x < mask_min_x:
		mask_min_x = 0
		mask_max_x = 0
		mask_min_y = 0
		mask_max_y = 0

	var poly_pts: Array[Vector2] = []
	var b_arr: Array = occ.get("baseline_px", []) as Array
	for pt_v: Variant in b_arr:
		if pt_v is Array and (pt_v as Array).size() >= 2:
			var pa: Array = pt_v as Array
			poly_pts.append(Vector2(float(pa[0]), float(pa[1])))
	poly_pts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)

	var is_card: bool = (proxy_mode == "card" or cat == "painted_interactable")
	var id_low: String = oid.to_lower()
	var card_kind: String = "solid"
	if cat == "bamboo" or id_low.contains("bamboo"):
		card_kind = "bamboo"
	elif cat == "tree" or id_low.contains("tree"):
		card_kind = "tree"
	elif cat == "painted_interactable":
		card_kind = "interactable"
	elif cat == "building":
		card_kind = "building"

	var min_x: float = maxf(0.0, float(mask_min_x) - 3.0)
	var max_x: float = minf(2400.0, float(mask_max_x + 2) + 3.0)
	var fb_top: int = int(occ.get("mask_top_py", -1))
	var raw_top: float = minf(float(fb_top) if fb_top >= 0 else float(mask_min_y), float(mask_min_y))
	var top_py: float = maxf(0.0, raw_top - 4.0)

	var segs: int = 24
	var seg_bots := PackedFloat32Array()
	seg_bots.resize(segs + 1)
	seg_bots.fill(-1.0)
	if not m_bytes.is_empty() and max_x > min_x + 1.0:
		for i: int in range(segs + 1):
			var cx_s: float = lerpf(min_x, max_x, float(i) / float(segs))
			var x0: int = clampi(int(floor(cx_s - 7.0)), 0, w - 1)
			var x1: int = clampi(int(ceil(cx_s + 7.0)), 0, w - 1)
			var bot_y: int = -1
			for x: int in range(x0, x1 + 1, 2):
				for y: int in range(h - 1, 0, -2):
					if int(m_bytes[y * w + x]) > 122:
						if y > bot_y:
							bot_y = y
						break
			if bot_y >= 0:
				seg_bots[i] = float(bot_y)
		var lv: float = -1.0
		for i2: int in range(segs + 1):
			if seg_bots[i2] > 0.0:
				lv = seg_bots[i2]
			elif lv > 0.0:
				seg_bots[i2] = lv
		lv = -1.0
		for i3: int in range(segs, -1, -1):
			if seg_bots[i3] > 0.0:
				lv = seg_bots[i3]
			elif lv > 0.0:
				seg_bots[i3] = lv
		if cat == "building":
			var mid_i: int = segs / 2
			for il: int in range(mid_i - 1, -1, -1):
				if seg_bots[il + 1] - seg_bots[il] > 36.0:
					seg_bots[il] = seg_bots[il + 1]
			for ir: int in range(mid_i + 1, segs + 1):
				if seg_bots[ir - 1] - seg_bots[ir] > 36.0:
					seg_bots[ir] = seg_bots[ir - 1]

	var by_trunk: float = 0.0
	if not poly_pts.is_empty():
		var cx_p: float = 0.5 * (poly_pts[0].x + poly_pts[poly_pts.size() - 1].x)
		var hb_p: float = maxf(16.0, 0.5 * (poly_pts[poly_pts.size() - 1].x - poly_pts[0].x))
		by_trunk = _eval_ring_poly_y(poly_pts, cx_p)
		if card_kind == "bamboo" or card_kind == "tree":
			var chw: float = maxf(18.0, hb_p * 0.42) if (card_kind == "bamboo") else maxf(24.0, hb_p * 0.55)
			var y_root_core: float = -1.0
			for si: int in range(segs + 1):
				var sx_i: float = lerpf(min_x, max_x, float(si) / float(segs))
				if absf(sx_i - cx_p) <= chw and seg_bots[si] > y_root_core:
					y_root_core = seg_bots[si]
			if y_root_core > 0.0:
				by_trunk = minf(by_trunk, y_root_core)

	var sil_nodes: Array = pb_world.get_sil_nodes_for_occluder(oid) if pb_world != null else []
	var card_live_by := PackedFloat32Array()
	if is_card and not sil_nodes.is_empty() and sil_nodes[0] is MeshInstance3D:
		var cmi := sil_nodes[0] as MeshInstance3D
		if cmi.mesh != null and cmi.mesh.get_surface_count() > 0:
			var carrs: Array = cmi.mesh.surface_get_arrays(0)
			if carrs.size() > Mesh.ARRAY_VERTEX and carrs[Mesh.ARRAY_VERTEX] is PackedVector3Array:
				var cvts: PackedVector3Array = carrs[Mesh.ARRAY_VERTEX] as PackedVector3Array
				if cvts.size() == segs * 6:
					var cxf: Transform3D = cmi.global_transform
					card_live_by.resize(segs + 1)
					min_x = (cxf * cvts[0]).x * 62.0
					max_x = (cxf * cvts[(segs - 1) * 6 + 1]).x * 62.0
					for qi: int in range(segs):
						card_live_by[qi] = (cxf * cvts[qi * 6]).z * 0.573576436 * 62.0
					card_live_by[segs] = (cxf * cvts[(segs - 1) * 6 + 1]).z * 0.573576436 * 62.0

	var mesh_min_x_px: float = float(mask_min_x)
	var mesh_max_x_px: float = float(mask_max_x)
	var mesh_front_y := PackedFloat32Array()
	var mesh_back_y := PackedFloat32Array()
	var mesh_ground_front_y := PackedFloat32Array()
	mesh_front_y.resize(segs + 1)
	mesh_back_y.resize(segs + 1)
	mesh_ground_front_y.resize(segs + 1)
	mesh_front_y.fill(-1.0)
	mesh_back_y.fill(-1.0)
	mesh_ground_front_y.fill(-1.0)

	if not is_card and not sil_nodes.is_empty():
		var vx_list: PackedFloat32Array = PackedFloat32Array()
		var vy_g_list: PackedFloat32Array = PackedFloat32Array()
		var vx_low_list: PackedFloat32Array = PackedFloat32Array()
		var vy_low_list: PackedFloat32Array = PackedFloat32Array()
		var m_xmin: float = 99999.0
		var m_xmax: float = -99999.0
		for sn_v: Variant in sil_nodes:
			if sn_v is MeshInstance3D:
				var smi := sn_v as MeshInstance3D
				if smi.mesh == null or smi.name.contains("ContactShadowSkirt"):
					continue
				var min_wy_meta: float = float(smi.get_meta("min_world_y", -99.0))
				if min_wy_meta < -50.0:
					if oid == "yaolu_main_hall":
						min_wy_meta = 0.58
					elif oid in [
						"folk_house_nw_1", "folk_house_west_mid",
						"folk_house_sw_1", "folk_house_sw_2", "folk_house_sw_3", "folk_house_se",
						"wayside_earth_shrine", "north_exit_signpost", "tea_pavilion_3d", "yaolu_alchemy_pavilion"
					]:
						min_wy_meta = 0.46
				var max_ground_y: float = (min_wy_meta + 0.85) if min_wy_meta > -50.0 else 0.85
				var xf: Transform3D = smi.global_transform
				for surf_i: int in range(smi.mesh.get_surface_count()):
					var arrs: Array = smi.mesh.surface_get_arrays(surf_i)
					if arrs.size() > Mesh.ARRAY_VERTEX and arrs[Mesh.ARRAY_VERTEX] is PackedVector3Array:
						var vts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array
						for v_loc: Vector3 in vts:
							var vw: Vector3 = xf * v_loc
							if vw.y <= min_wy_meta:
								continue
							var px_v: float = vw.x * 62.0
							var py_g: float = vw.z * 0.573576436 * 62.0
							vx_list.append(px_v)
							vy_g_list.append(py_g)
							if vw.y <= max_ground_y:
								vx_low_list.append(px_v)
								vy_low_list.append(py_g)
							if px_v < m_xmin:
								m_xmin = px_v
							if px_v > m_xmax:
								m_xmax = px_v
		if m_xmax > m_xmin:
			mesh_min_x_px = m_xmin
			mesh_max_x_px = m_xmax
			for bi: int in range(segs + 1):
				var bx: float = lerpf(mesh_min_x_px, mesh_max_x_px, float(bi) / float(segs))
				var fmax: float = -1.0
				var bmin: float = 99999.0
				for vi: int in range(vx_list.size()):
					if absf(vx_list[vi] - bx) <= 22.0:
						var gy: float = vy_g_list[vi]
						if gy > fmax:
							fmax = gy
						if gy < bmin:
							bmin = gy
				if fmax > 0.0:
					mesh_front_y[bi] = fmax
					mesh_back_y[bi] = bmin
				var gfmax: float = -1.0
				for lvi: int in range(vx_low_list.size()):
					if absf(vx_low_list[lvi] - bx) <= 22.0:
						var lgy: float = vy_low_list[lvi]
						if lgy > gfmax:
							gfmax = lgy
				if gfmax > 0.0:
					mesh_ground_front_y[bi] = gfmax
				elif fmax > 0.0:
					mesh_ground_front_y[bi] = fmax
			var lf: float = -1.0
			var lb: float = -1.0
			var lgf: float = -1.0
			for bi2: int in range(segs + 1):
				if mesh_front_y[bi2] > 0.0:
					lf = mesh_front_y[bi2]
					lb = mesh_back_y[bi2]
				elif lf > 0.0:
					mesh_front_y[bi2] = lf
					mesh_back_y[bi2] = lb
				if mesh_ground_front_y[bi2] > 0.0:
					lgf = mesh_ground_front_y[bi2]
				elif lgf > 0.0:
					mesh_ground_front_y[bi2] = lgf
			lf = -1.0
			lb = -1.0
			lgf = -1.0
			for bi3: int in range(segs, -1, -1):
				if mesh_front_y[bi3] > 0.0:
					lf = mesh_front_y[bi3]
					lb = mesh_back_y[bi3]
				elif lf > 0.0:
					mesh_front_y[bi3] = lf
					mesh_back_y[bi3] = lb
				if mesh_ground_front_y[bi3] > 0.0:
					lgf = mesh_ground_front_y[bi3]
				elif lgf > 0.0:
					mesh_ground_front_y[bi3] = lgf

	var gx0: float = float(mask_min_x) + 2.0
	var gx1: float = maxf(gx0 + 8.0, float(mask_max_x) - 2.0)
	if is_card and (card_kind == "bamboo" or card_kind == "tree") and poly_pts.size() >= 2:
		gx0 = clampf(maxf(float(mask_min_x) + 4.0, poly_pts[0].x), 12.0, 2388.0)
		gx1 = clampf(minf(float(mask_max_x) - 4.0, poly_pts[poly_pts.size() - 1].x), gx0 + 12.0, 2388.0)
	elif not is_card:
		gx0 = maxf(float(mask_min_x) + 4.0, mesh_min_x_px + 4.0)
		gx1 = maxf(gx0 + 12.0, minf(float(mask_max_x) - 4.0, mesh_max_x_px - 4.0))

	return {
		"id": oid,
		"category": cat,
		"proxy": proxy_mode,
		"is_card": is_card,
		"card_kind": card_kind,
		"mask_im": mask_im,
		"mask_bytes": m_bytes,
		"mask_w": w,
		"mask_h": h,
		"mask_min_x": mask_min_x,
		"mask_max_x": mask_max_x,
		"mask_min_y": mask_min_y,
		"mask_max_y": mask_max_y,
		"min_x": min_x,
		"max_x": max_x,
		"top_py": top_py,
		"poly_pts": poly_pts,
		"seg_bots": seg_bots,
		"card_live_by": card_live_by,
		"by_trunk": by_trunk,
		"sil_nodes": sil_nodes,
		"mesh_min_x_px": mesh_min_x_px,
		"mesh_max_x_px": mesh_max_x_px,
		"mesh_front_y": mesh_front_y,
		"mesh_back_y": mesh_back_y,
		"mesh_ground_front_y": mesh_ground_front_y,
		"gx0": gx0,
		"gx1": gx1,
	}


func _eval_ring_seg_bot(meta: Dictionary, x_val: float) -> float:
	var sb: PackedFloat32Array = meta["seg_bots"] as PackedFloat32Array
	var min_x: float = float(meta["min_x"])
	var max_x: float = float(meta["max_x"])
	var n: int = sb.size() - 1
	if n <= 0 or max_x <= min_x:
		return -1.0
	var t: float = clampf((x_val - min_x) / (max_x - min_x), 0.0, 1.0) * float(n)
	var i0: int = clampi(int(floor(t)), 0, n)
	var i1: int = mini(n, i0 + 1)
	return lerpf(sb[i0], sb[i1], t - float(i0))


func _eval_ring_card_baseline_y(meta: Dictionary, x_val: float) -> float:
	var live_by: PackedFloat32Array = meta.get("card_live_by", PackedFloat32Array()) as PackedFloat32Array
	var min_x: float = float(meta["min_x"])
	var max_x: float = float(meta["max_x"])
	if live_by.size() >= 2 and max_x > min_x:
		var nl: int = live_by.size() - 1
		var tl: float = clampf((x_val - min_x) / (max_x - min_x), 0.0, 1.0) * float(nl)
		var il0: int = clampi(int(floor(tl)), 0, nl)
		var il1: int = mini(nl, il0 + 1)
		return lerpf(live_by[il0], live_by[il1], tl - float(il0))
	var poly_pts: Array[Vector2] = meta["poly_pts"] as Array[Vector2]
	var card_kind: String = str(meta["card_kind"])
	var top_py: float = float(meta["top_py"])
	var by: float = _eval_ring_poly_y(poly_pts, x_val)
	var sb: float = _eval_ring_seg_bot(meta, x_val)
	if card_kind == "solid":
		if sb > 0.0:
			by = minf(by, sb - 6.5)
	elif card_kind == "interactable":
		by = minf(by, sb - 6.5) if sb > 0.0 else (by - 6.5)
	elif card_kind == "bamboo" or card_kind == "tree":
		var p_first: Vector2 = poly_pts[0]
		var p_last: Vector2 = poly_pts[poly_pts.size() - 1]
		var cx: float = 0.5 * (p_first.x + p_last.x)
		var half_base: float = maxf(16.0, 0.5 * (p_last.x - p_first.x))
		var is_bamb: bool = (card_kind == "bamboo")
		var by_core: float = float(meta["by_trunk"]) - 5.5
		var core_hw: float = maxf(18.0, half_base * 0.42) if is_bamb else maxf(24.0, half_base * 0.55)
		var dx: float = absf(x_val - cx)
		if dx <= core_hw:
			by = by_core
		else:
			var wing_w: float = maxf(20.0, (max_x - (cx + core_hw)) if x_val >= cx else ((cx - core_hw) - min_x))
			var t_lat: float = clampf((dx - core_hw) / wing_w, 0.0, 1.0)
			var s_lat: float = t_lat * t_lat * (3.0 - 2.0 * t_lat)
			by = by_core - ((16.0 if is_bamb else 18.0) * s_lat)
	return maxf(top_py + 16.0, by)


func _eval_ring_front_and_back_y(meta: Dictionary, x_val: float) -> Vector2:
	if bool(meta["is_card"]):
		var y_occ: float = _eval_ring_card_baseline_y(meta, x_val)
		var ck: String = str(meta["card_kind"])
		var inset_px: float = 5.5 if (ck == "bamboo" or ck == "tree") else 6.5
		var y_front: float = y_occ + inset_px
		if ck == "bamboo" or ck == "tree":
			y_front = maxf(y_front, float(meta["by_trunk"]))
		else:
			var sb: float = _eval_ring_seg_bot(meta, x_val)
			if sb > 0.0:
				y_front = maxf(y_front, minf(_eval_ring_poly_y(meta["poly_pts"] as Array[Vector2], x_val) + inset_px, sb))
		return Vector2(y_front, y_occ)
	var mf: PackedFloat32Array = meta["mesh_front_y"] as PackedFloat32Array
	var mb: PackedFloat32Array = meta["mesh_back_y"] as PackedFloat32Array
	var m0: float = float(meta["mesh_min_x_px"])
	var m1: float = float(meta["mesh_max_x_px"])
	var n: int = mf.size() - 1
	if n <= 0 or m1 <= m0 or mf[0] < 0.0:
		var poly_f: float = _eval_ring_poly_y(meta["poly_pts"] as Array[Vector2], x_val)
		return Vector2(poly_f, poly_f - 40.0)
	var t: float = clampf((x_val - m0) / (m1 - m0), 0.0, 1.0) * float(n)
	var i0: int = clampi(int(floor(t)), 0, n)
	var i1: int = mini(n, i0 + 1)
	var yf: float = lerpf(mf[i0], mf[i1], t - float(i0))
	var yb: float = lerpf(mb[i0], mb[i1], t - float(i0))
	return Vector2(yf, yb)


func _eval_ring_ground_front_y(meta: Dictionary, x_val: float) -> float:
	if bool(meta["is_card"]):
		return _eval_ring_front_and_back_y(meta, x_val).x
	var mgf: PackedFloat32Array = meta.get("mesh_ground_front_y", PackedFloat32Array()) as PackedFloat32Array
	var m0: float = float(meta["mesh_min_x_px"])
	var m1: float = float(meta["mesh_max_x_px"])
	var n: int = mgf.size() - 1
	if n <= 0 or m1 <= m0 or mgf[0] < 0.0:
		return _eval_ring_front_and_back_y(meta, x_val).x
	var t: float = clampf((x_val - m0) / (m1 - m0), 0.0, 1.0) * float(n)
	var i0: int = clampi(int(floor(t)), 0, n)
	var i1: int = mini(n, i0 + 1)
	return lerpf(mgf[i0], mgf[i1], t - float(i0))


func _draw_ring_dot(img: Image, cx: int, cy: int, rad: int, col: Color) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var r2: int = rad * rad
	for dy: int in range(-rad, rad + 1):
		var py: int = cy + dy
		if py < 0 or py >= h:
			continue
		for dx: int in range(-rad, rad + 1):
			if dx * dx + dy * dy <= r2:
				var px: int = cx + dx
				if px >= 0 and px < w:
					img.set_pixel(px, py, col)


func _is_walkable_ring_pt_2d(
	ctrl: Node,
	pt: Vector2,
	z_bounds: Rect2,
	water_bytes: PackedByteArray,
	water_w: int,
	water_h: int
) -> bool:
	if pt.x < 36.0 or pt.x > 2364.0 or pt.y < 95.0 or pt.y > 1368.0:
		return false
	if not water_bytes.is_empty():
		var wx: int = clampi(int(round(pt.x)), 0, water_w - 1)
		var wy: int = clampi(int(round(pt.y)), 0, water_h - 1)
		if int(water_bytes[wy * water_w + wx]) > 140:
			return false
	if pt.y >= 1198.0 and absf(pt.x - 1165.0) > 95.0:
		return false
	var res_pt: Vector2 = ctrl.call("_resolve_move_collision", pt, pt, z_bounds) as Vector2
	if res_pt.distance_to(pt) > 0.45:
		return false
	for dir_i: int in range(8):
		var ang: float = float(dir_i) * PI * 0.25
		var step_v: Vector2 = Vector2(cos(ang), sin(ang)) * 16.0
		var cur: Vector2 = pt
		var dir_ok: bool = true
		for _s: int in range(10):
			var nxt: Vector2 = cur + step_v
			if nxt.x < 36.0 or nxt.x > 2364.0 or nxt.y < 52.0 or nxt.y > 1368.0:
				dir_ok = false
				break
			if not water_bytes.is_empty():
				var nwx: int = clampi(int(round(nxt.x)), 0, water_w - 1)
				var nwy: int = clampi(int(round(nxt.y)), 0, water_h - 1)
				if int(water_bytes[nwy * water_w + nwx]) > 140:
					dir_ok = false
					break
			var step_res: Vector2 = ctrl.call("_resolve_move_collision", cur, nxt, z_bounds) as Vector2
			if step_res.distance_to(nxt) > 0.6:
				dir_ok = false
				break
			cur = nxt
		if dir_ok:
			return true
	return false


func _build_legacy_ref_mask_viewport(
	stage: Node,
	pb_world: Node,
	sub_vp: SubViewport,
	occ_meta_by_id: Dictionary
) -> Dictionary:
	var leg_vp := SubViewport.new()
	leg_vp.name = "LegacyRefMaskVisVP"
	leg_vp.size = Vector2i(960, 540)
	leg_vp.own_world_3d = false
	leg_vp.world_3d = sub_vp.find_world_3d()
	leg_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	leg_vp.transparent_bg = false
	leg_vp.msaa_3d = Viewport.MSAA_DISABLED
	leg_vp.use_taa = false
	pb_world.add_child(leg_vp)

	var leg_env := Environment.new()
	leg_env.background_mode = Environment.BG_COLOR
	leg_env.background_color = Color.BLACK
	leg_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR

	var leg_cam := Camera3D.new()
	leg_cam.name = "LegacyRefMaskCam"
	leg_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	leg_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	leg_cam.near = 0.5
	leg_cam.far = 140.0
	leg_cam.cull_mask = 16 | 8
	leg_cam.environment = leg_env
	leg_cam.current = true
	var main_cam: Camera3D = stage.get("camera_3d") as Camera3D
	if main_cam != null:
		leg_cam.global_transform = main_cam.global_transform
		leg_cam.size = main_cam.size
	leg_vp.add_child(leg_cam)

	var leg_proxies_root := Node3D.new()
	leg_proxies_root.name = "LegacyRefProxies3D"
	sub_vp.add_child(leg_proxies_root)

	var leg_shader := Shader.new()
	leg_shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled;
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
		vec4 tc = texture(alpha_tex, UV);
		if (tc.a < alpha_cutoff) {
			discard;
		}
	}
	ALBEDO = vec3(0.0);
}
"""

	var orig_by_iid: Dictionary = {}
	var saved_states_v: Variant = pb_world.get("_saved_mesh_states")
	if saved_states_v is Array:
		for st_v: Variant in (saved_states_v as Array):
			if st_v is Dictionary:
				var st_d := st_v as Dictionary
				var mi_v: Variant = st_d.get("mi", null)
				if is_instance_valid(mi_v):
					orig_by_iid[(mi_v as Node).get_instance_id()] = st_d

	var zone_env_root: Node3D = stage.get("zone_env_root") as Node3D
	var clone_cnt: int = 0
	var cloned_tops: Array[String] = []
	if zone_env_root != null:
		for top_ch: Node in zone_env_root.get_children():
			if not (top_ch is Node3D) or top_ch == pb_world:
				continue
			var top_n3 := top_ch as Node3D
			var top_nm: String = top_n3.name
			if (
				top_nm.begins_with("TerrainBluestoneChunk")
				or top_nm.begins_with("TrainingGroundPad")
				or top_nm.begins_with("TownBamboo_")
				or top_nm.contains("CamphorTree")
				or top_nm.contains("WillowTree")
				or top_nm.contains("Water")
				or top_nm.contains("Embankment")
				or top_nm.begins_with("TingyuStoneArchBridge")
				or top_nm.begins_with("WupengBoat")
			):
				continue
			if top_nm.begins_with("YaoluBronzeCauldron"):
				if not occ_meta_by_id.has("painted_yaolu_alchemy"):
					continue
			elif top_nm.begins_with("Stele"):
				if not occ_meta_by_id.has("painted_stele_tingyu_gate"):
					continue
			elif top_nm == "InteractProp3D_yaolu_shop":
				if not occ_meta_by_id.has("painted_yaolu_shop"):
					continue
			elif top_nm == "YaoluHerbDryingRack3D":
				if not occ_meta_by_id.has("yaolu_herb_rack"):
					continue
			elif top_nm.begins_with("InteractProp3D_") or top_nm.begins_with("PassDistantPeakChest"):
				continue

			var is_pavilion: bool = top_nm.contains("Pavilion")
			var min_world_y: float = -99.0
			if top_nm == "YaoluMainHall3D":
				min_world_y = 0.58
			elif (
				top_nm.begins_with("FolkHouse_")
				or top_nm == "WaysideEarthShrine3D"
				or top_nm == "NorthExitSignpost3D"
				or is_pavilion
			):
				min_world_y = 0.46
			elif top_nm == "TownBamboo_6" and not occ_meta_by_id.has("town_bamboo_6"):
				min_world_y = 1.65

			var stack: Array[Node] = [top_n3]
			while not stack.is_empty():
				var cur: Node = stack.pop_back() as Node
				for sub: Node in cur.get_children():
					stack.append(sub)
				if not (cur is MeshInstance3D):
					continue
				var mi := cur as MeshInstance3D
				if (
					mi.mesh == null
					or mi.name == "PaintedSilhouetteWhite3D"
					or mi.name == "ContactShadowSkirt"
					or mi.name.contains("_LOD1")
					or mi.name.contains("_LOD2")
				):
					continue
				var has_st: bool = orig_by_iid.has(mi.get_instance_id())
				var orig_st: Dictionary = (orig_by_iid[mi.get_instance_id()] as Dictionary) if has_st else {}
				if has_st and not bool(orig_st.get("visible", true)):
					continue
				if is_pavilion and mi.get_aabb().end.y <= 0.48:
					continue

				var orig_mat: Material = null
				if has_st:
					var m_ov: Variant = orig_st.get("mat_override", null)
					if is_instance_valid(m_ov):
						orig_mat = m_ov as Material
				elif is_instance_valid(mi.material_override):
					orig_mat = mi.material_override
				if orig_mat == null and mi.mesh.get_surface_count() > 0:
					orig_mat = mi.get_surface_override_material(0)
				if orig_mat == null and mi.mesh.get_surface_count() > 0:
					orig_mat = mi.mesh.surface_get_material(0)

				var spath: String = ""
				if orig_mat is ShaderMaterial and (orig_mat as ShaderMaterial).shader != null:
					spath = (orig_mat as ShaderMaterial).shader.resource_path
					if spath.ends_with("contact_shadow_3d.gdshader") or spath.ends_with("ink_outline_hull.gdshader"):
						continue

				var leg_mat := ShaderMaterial.new()
				leg_mat.shader = leg_shader
				leg_mat.set_shader_parameter("min_world_y", min_world_y)
				leg_mat.set_shader_parameter("use_contact_skirt_discard", spath.ends_with("cel_ink_arch.gdshader"))

				var use_alpha: bool = false
				var alpha_tex: Texture2D = null
				var alpha_cut: float = 0.38
				if orig_mat is ShaderMaterial:
					var orig_sm := orig_mat as ShaderMaterial
					if spath.ends_with("foliage_ink_card.gdshader"):
						var ft_v: Variant = orig_sm.get_shader_parameter("foliage_tex")
						if ft_v is Texture2D:
							use_alpha = true
							alpha_tex = ft_v as Texture2D
							var ar_v: Variant = orig_sm.get_shader_parameter("alpha_ref")
							alpha_cut = float(ar_v) if ar_v != null else 0.38
					elif spath.contains("alpha"):
						var uat_v: Variant = orig_sm.get_shader_parameter("use_albedo_tex")
						if uat_v != null and bool(uat_v):
							var at_v: Variant = orig_sm.get_shader_parameter("albedo_tex")
							if at_v is Texture2D:
								use_alpha = true
								alpha_tex = at_v as Texture2D
				elif orig_mat is BaseMaterial3D:
					var bmat := orig_mat as BaseMaterial3D
					if bmat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and bmat.albedo_texture != null:
						use_alpha = true
						alpha_tex = bmat.albedo_texture
						alpha_cut = 0.40

				leg_mat.set_shader_parameter("has_alpha_tex", use_alpha)
				if use_alpha and alpha_tex != null:
					leg_mat.set_shader_parameter("alpha_tex", alpha_tex)
					leg_mat.set_shader_parameter("alpha_cutoff", alpha_cut)

				var clone_mi := MeshInstance3D.new()
				clone_mi.mesh = mi.mesh
				clone_mi.layers = 16
				clone_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				clone_mi.material_override = leg_mat
				leg_proxies_root.add_child(clone_mi)
				clone_mi.global_transform = mi.global_transform
				clone_cnt += 1

	return {
		"vp": leg_vp,
		"cam": leg_cam,
		"proxies_root": leg_proxies_root,
		"clone_count": clone_cnt,
	}


func _run_gates() -> void:
	if not _check_isolated_xdg():
		quit(2)
		return
	if DisplayServer.get_name() == "headless":
		printerr("[verify_painted_bg_runtime_gates] ERROR: Requires xvfb-run + --rendering-driver opengl3.")
		quit(2)
		return

	var repo_root: String = ProjectSettings.globalize_path("res://..").simplify_path()
	var test_final_assets: bool = (OS.get_environment("PAINTED_BG_TEST_FINAL").strip_edges() == "1")
	var only_gate3: bool = (OS.get_environment("PAINTED_BG_ONLY_GATE3").strip_edges() == "1")
	var qa_dir: String = OS.get_environment("PAINTED_BG_QA_OUT").strip_edges()
	if qa_dir == "":
		qa_dir = repo_root + "/assets_src/painted_bg/tingyu_town/qa"
	var shots_dir: String = qa_dir + ("/pr_d_checkpoints" if test_final_assets else "/pr_c_checkpoints")
	var tmp_fixture_dir: String = OS.get_environment("XDG_CACHE_HOME") + "/wb_painted_fixture"
	DirAccess.make_dir_recursive_absolute(qa_dir)
	DirAccess.make_dir_recursive_absolute(shots_dir)
	DirAccess.make_dir_recursive_absolute(tmp_fixture_dir)

	var wb_dir: String = repo_root + "/assets_src/painted_bg/tingyu_town/whitebox"
	var wb_color_path: String = wb_dir + "/color.png"
	var final_bd_path: String = repo_root + "/project/assets/painted_bg/tingyu_town/backdrop.png"
	var final_json_path: String = repo_root + "/project/data/painted_bg/tingyu_town.json"
	var wb_masks_dir: String = tmp_fixture_dir + "/masks"
	var wb_json_path: String = tmp_fixture_dir + "/tingyu_town_wb.json"
	var wb_cfg: Dictionary = {}
	var wb_full_img: Image = null

	if not (test_final_assets and FileAccess.file_exists(final_bd_path) and FileAccess.file_exists(final_json_path)):
		# Prepare exact whitebox masks & zone JSON via tools/painted_bg/extract_occluders.py --skip-grabcut
		var py_out: Array = []
		var py_rc: int = OS.execute(
			"python3",
			PackedStringArray([
				repo_root + "/tools/painted_bg/extract_occluders.py",
				"--backdrop", wb_color_path,
				"--whitebox-dir", wb_dir,
				"--masks-dir", wb_masks_dir,
				"--zone-json-out", wb_json_path,
				"--backdrop-res-path", wb_color_path,
				"--masks-rel-prefix", wb_masks_dir + "/",
				"--skip-grabcut",
			]),
			py_out,
			true
		)
		if py_rc != 0 or not FileAccess.file_exists(wb_json_path):
			printerr("[verify_painted_bg_runtime_gates] ERROR: extract_occluders.py failed: ", py_out)
			quit(2)
			return
		wb_cfg = JSON.parse_string(FileAccess.get_file_as_string(wb_json_path)) as Dictionary
		wb_full_img = Image.load_from_file(wb_color_path)

	root.size = VIEW_SZ
	for al_def: Array in [
		["DataDB", "res://src/game_state/data_db.gd"],
		["NotifyHub", "res://src/game_state/notify_hub.gd"],
		["InputRouter", "res://src/game_state/input_router.gd"],
		["CampaignState", "res://src/game_state/campaign_state.gd"],
		["SaveManager", "res://src/game_state/save_manager.gd"],
	]:
		var anm: String = str(al_def[0])
		if root.get_node_or_null(anm) == null:
			var sc_a: GDScript = load(str(al_def[1])) as GDScript
			var in_a: Node = sc_a.new() as Node
			in_a.name = anm
			root.add_child(in_a)
	await process_frame

	var cs_n: Node = root.get_node("CampaignState")
	var sm_n: Node = root.get_node("SaveManager")
	var nh_n: Node = root.get_node("NotifyHub")
	var ir_n: Node = root.get_node("InputRouter")
	cs_n.call("start_new_campaign", "cultivation")
	cs_n.set("sandbox_mode", true)
	sm_n.set("reduced_motion", false)
	(cs_n.get("read_dialogues") as Dictionary)["dlg_ch01_opening_rain"] = true
	(cs_n.get("world_flags") as Dictionary)["met_shen_qinghe"] = true
	(cs_n.get("world_flags") as Dictionary)["met_pei_zhao"] = true
	cs_n.call("recruit_companion", "shen_qinghe", 2)
	cs_n.call("recruit_companion", "pei_zhao", 2)

	var build_sha: String = OS.get_environment("PAINTED_BG_BUILD_SHA").strip_edges()
	if build_sha == "":
		var sha_out: Array = []
		if OS.execute("git", PackedStringArray(["-C", repo_root, "rev-parse", "--short=7", "HEAD"]), sha_out, false) == 0 and not sha_out.is_empty():
			build_sha = str(sha_out[0]).strip_edges()
	var failures: Array[String] = []
	var report: Dictionary = {
		"gate_suite": "painted_bg_runtime_pr_d_r3_2" if test_final_assets else "painted_bg_runtime_pr_c_r3_1",
		"build_sha": build_sha,
		"baseline_commit": "2613cc52",
		"renderer": RenderingServer.get_video_adapter_name(),
		"projection_math_gate": {},
		"occlusion_8_checkpoints_gate": {},
		"g2_yaolu_main_hall_steps_gate": {},
		"occluder_ring_scan_gate": {},
		"character_readability_and_local_light_gate": {},
		"grounding_gate": {},
		"fallback_and_f9_toggle_gate": {},
		"performance_frame_time_gate": {},
		"failures": [],
		"overall_pass": false,
	}

	# =========================================================================
	# GATE 1: PROJECTION MATH GATE (3 cameras @ 1920x1080 vs backdrop image)
	# =========================================================================
	var crisis_count: Array[int] = [0]
	var qinglan_pb_active: bool = false
	var qinglan_try_ret: bool = false
	if not only_gate3:
		var stage_script: GDScript = load("res://src/presentation/world3d/qinglan_stage_3d.gd") as GDScript
		var solo_stage: Node = stage_script.new() as Node
		root.add_child(solo_stage)
		await process_frame
		await process_frame

		var empty_lights: Array[Dictionary] = []
		solo_stage.call("build_zone_3d", "tingyu_town", empty_lights)
		var solo_vp: SubViewport = solo_stage.get("sub_vp") as SubViewport
		solo_vp.size = VIEW_SZ
		solo_vp.msaa_3d = Viewport.MSAA_DISABLED

		# Hide weather particles so 1:1 pixel diff measures pure projection shader math
		var wp_s: CPUParticles3D = solo_stage.get("weather_particles_3d") as CPUParticles3D
		if wp_s != null:
			wp_s.emitting = false
			wp_s.visible = false
		var lp_s: CPUParticles3D = solo_stage.get("leaf_particles_3d") as CPUParticles3D
		if lp_s != null:
			lp_s.emitting = false
			lp_s.visible = false

		var ok_override: bool = true
		var proj_ref_img: Image = wb_full_img
		if test_final_assets and FileAccess.file_exists(final_bd_path) and FileAccess.file_exists(final_json_path):
			ok_override = bool(solo_stage.call("is_painted_backdrop_active"))
			proj_ref_img = Image.load_from_file(final_bd_path)
		else:
			ok_override = bool(solo_stage.call("setup_painted_backdrop_override", wb_cfg))
		var pb_solo: PaintedBackdrop3D = solo_stage.get("painted_backdrop") as PaintedBackdrop3D
		if not ok_override or pb_solo == null:
			failures.append("Gate1: painted backdrop setup failed on solo_stage")
		else:
			pb_solo.set_overlays_enabled(false)

		var proj_cams: Array[Array] = [
			["cam_yaolu_entrance", Vector2(1180.0, 700.0)],
			["cam_west_street", Vector2(960.0, 680.0)],
			["cam_east_bridge", Vector2(1420.0, 840.0)],
		]
		var proj_results: Dictionary = {}
		var max_cam_err_255: float = 0.0
		var max_cam_edge_px: float = 0.0
		for cspec: Array in proj_cams:
			var cname: String = str(cspec[0])
			var cpos: Vector2 = cspec[1] as Vector2
			solo_stage.call("sync_camera_2d", cpos, Vector2.ONE)
			await _wait_draw(3)
			var proj_im: Image = solo_vp.get_texture().get_image()
			var crop_rect := Rect2i(int(cpos.x) - 960, int(cpos.y) - 540, 1920, 1080)
			var ref_im: Image = proj_ref_img.get_region(crop_rect)
			var pm_stat: Dictionary = _measure_projection_pair(proj_im, ref_im)
			pm_stat["camera_center_px"] = [cpos.x, cpos.y]
			proj_results[cname] = pm_stat
			var cerr: float = float(pm_stat["mean_abs_err_255"])
			var cedge: float = float(pm_stat["mean_edge_shift_px"])
			max_cam_err_255 = maxf(max_cam_err_255, cerr)
			max_cam_edge_px = maxf(max_cam_edge_px, cedge)
			if cerr > 2.0:
				failures.append("Gate1: %s mean_abs_err %.3f/255 > 2.0/255" % [cname, cerr])
			if cedge > 1.0:
				failures.append("Gate1: %s mean_edge_shift %.3f px > 1.0 px" % [cname, cedge])

		report["projection_math_gate"] = {
			"threshold_mean_err_255": 2.0,
			"threshold_edge_shift_px": 1.0,
			"worst_mean_err_255": snappedf(max_cam_err_255, 0.001),
			"worst_edge_shift_px": snappedf(max_cam_edge_px, 0.001),
			"cameras": proj_results,
			"pass": (max_cam_err_255 <= 2.0 and max_cam_edge_px <= 1.0 and ok_override),
		}

		# Also verify missing-zone fallback on un-painted Zone 3 (`cangmu_cave`) before freeing solo_stage (Gate 5a)
		var crisis_cb: Callable = func(_payload: Dictionary) -> void: crisis_count[0] += 1
		nh_n.connect("crisis_alert_requested", crisis_cb)
		solo_stage.call("build_zone_3d", "cangmu_cave", empty_lights)
		qinglan_pb_active = bool(solo_stage.call("is_painted_backdrop_active"))
		qinglan_try_ret = bool(solo_stage.call("try_load_zone_painted_backdrop", "cangmu_cave"))
		nh_n.disconnect("crisis_alert_requested", crisis_cb)

		solo_stage.free()
		await process_frame

	# =========================================================================
	# GATE 2, 3, 4, 5b, 6: FULL QINGLAN_WORLD SIMULATION IN TINGYU_TOWN
	# =========================================================================
	var w_packed: PackedScene = load("res://src/presentation/world/qinglan_world.tscn") as PackedScene
	var world: Node = w_packed.instantiate()
	root.add_child(world)
	world.call("load_zone", "tingyu_town", "stele_tingyu_gate", false)
	for _w0: int in range(5):
		await process_frame
	world.set_physics_process(false)
	var narr_n: CanvasItem = world.get("_narrative") as CanvasItem
	if narr_n != null:
		narr_n.visible = false
	var hud_n: CanvasItem = world.get("_hud") as CanvasItem
	if hud_n != null:
		hud_n.visible = false
	var rain_ov_n: CanvasItem = world.get("_rain_overlay") as CanvasItem
	if rain_ov_n != null:
		rain_ov_n.visible = false
	var fx_ov_n: CanvasItem = world.get("_env_ground_fx_overlay") as CanvasItem
	if fx_ov_n != null:
		fx_ov_n.visible = false
	var p_markers_v: Variant = world.get("_portal_markers")
	if p_markers_v is Array:
		for pm_v: Variant in (p_markers_v as Array):
			if pm_v is CanvasItem:
				(pm_v as CanvasItem).visible = false
	ir_n.call("set_mode", 0)

	var ctrl: Node = world.get("_combat_ctrl") as Node
	var stage: Node = world.get("_stage_3d") as Node
	var cam2d: Camera2D = world.get("_camera") as Camera2D
	var sub_vp: SubViewport = stage.get("sub_vp") as SubViewport
	sub_vp.size = VIEW_SZ

	var ok_world_pb: bool = true
	if test_final_assets and FileAccess.file_exists(final_bd_path) and FileAccess.file_exists(final_json_path):
		ok_world_pb = bool(stage.call("is_painted_backdrop_active"))
	else:
		ok_world_pb = bool(stage.call("setup_painted_backdrop_override", wb_cfg))
	var pb_world: PaintedBackdrop3D = stage.get("painted_backdrop") as PaintedBackdrop3D
	if not ok_world_pb or pb_world == null:
		failures.append("Gate2: painted backdrop setup failed on QinglanWorld")

	var z_bounds := Rect2(0.0, 0.0, 2400.0, 1400.0)
	var p_dict: Dictionary = ctrl.get("party_actors") as Dictionary
	var gu: Node2D = p_dict.get("gu_changqing") as Node2D
	var shen: Node2D = p_dict.get("shen_qinghe") as Node2D
	var pei: Node2D = p_dict.get("pei_zhao") as Node2D
	# Keep companions parked far east during single-actor occlusion ratio measurement so mask counts reflect Gu alone
	if shen != null:
		shen.position = Vector2(2150.0, 740.0)
		shen.visible = false
	if pei != null:
		pei.position = Vector2(2180.0, 740.0)
		pei.visible = false
	var gu_a3: Node3D = stage.call("ensure_actor_3d", gu, 1.0) as Node3D

	# Place Gu at start of walk path just south-west of Yaolu Gatehouse
	gu.position = Vector2(1075.0, 825.0)
	if cam2d != null:
		cam2d.position_smoothing_enabled = false
		cam2d.zoom = Vector2.ONE

	var checkpoints: Array[Dictionary] = [
		{
			"id": "01_gatehouse_front",
			"label": "门楼前",
			"waypoints": [Vector2(1105.0, 785.0)],
			"cam_px": Vector2(1180.0, 700.0),
			"expect_occluded": false,
			"min_vis_ratio": 0.99,
			"max_vis_ratio": 1.0,
		},
		{
			"id": "02_gatehouse_archway",
			"label": "穿门洞",
			"waypoints": [Vector2(1136.0, 730.0), Vector2(1152.0, 652.0)],
			"cam_px": Vector2(1180.0, 700.0),
			"expect_occluded": true,
			"min_vis_ratio": 0.0,
			"max_vis_ratio": 0.85,
		},
		{
			"id": "03_courtyard_eaves",
			"label": "院内檐下",
			"waypoints": [Vector2(1230.0, 650.0), Vector2(1508.0, 560.0)],
			"cam_px": Vector2(1360.0, 640.0),
			"expect_occluded": true,
			"min_vis_ratio": 0.0,
			"max_vis_ratio": 0.65,
		},
		{
			"id": "04_behind_camphor",
			"label": "古樟后",
			"waypoints": [
				Vector2(1230.0, 650.0),
				Vector2(1136.0, 730.0),
				Vector2(1085.0, 775.0),
				Vector2(885.0, 690.0),
				Vector2(715.0, 585.0),
				Vector2(835.0, 505.0),
			],
			"cam_px": Vector2(960.0, 620.0),
			"expect_occluded": true,
			"min_vis_ratio": 0.0,
			"max_vis_ratio": 0.35,
			"overlap_mask_id": "ancient_camphor_tree",
			"check_botany_pinholes": true,
		},
		{
			"id": "05_courtyard_wall_front",
			"label": "院墙前",
			"waypoints": [
				Vector2(715.0, 585.0),
				Vector2(955.0, 760.0),
				Vector2(1265.0, 845.0),
			],
			"cam_px": Vector2(1220.0, 760.0),
			"expect_occluded": false,
			"min_vis_ratio": 0.99,
			"max_vis_ratio": 1.0,
		},
		{
			"id": "06_wall_front_tight",
			"label": "紧贴院墙前方",
			"waypoints": [
				Vector2(1360.0, 856.0),
				Vector2(1513.0, 778.0),
			],
			"stop_tol": 14.5,
			"cam_px": Vector2(1440.0, 760.0),
			"expect_occluded": false,
			"min_vis_ratio": 1.0,
			"max_vis_ratio": 1.0,
			"overlap_mask_id": "yaolu_wall_3",
			"min_mask_overlap_px": 400,
			"min_mask_overlap_ratio": 0.25,
			"require_foot_front_of_occ": true,
		},
		{
			"id": "07_bamboo_side_tight",
			"label": "紧贴竹丛侧边",
			"waypoints": [
				Vector2(1820.0, 860.0),
				Vector2(2236.0, 1166.0),
				Vector2(2192.0, 1164.0),
			],
			"stop_tol": 14.5,
			"cam_px": Vector2(1440.0, 860.0),
			"expect_occluded": false,
			"min_vis_ratio": 1.0,
			"max_vis_ratio": 1.0,
			"overlap_mask_id": "town_bamboo_5",
			"min_mask_overlap_px": 250,
			"min_mask_overlap_ratio": 0.25,
			"require_foot_front_of_occ": true,
		},
		{
			"id": "08_willow_half_behind",
			"label": "半身位于垂柳后方",
			"waypoints": [
				Vector2(2225.0, 1020.0),
				Vector2(1635.0, 1020.0),
				Vector2(1556.0, 1132.0),
				Vector2(1500.0, 1132.0),
			],
			"stop_tol": 14.5,
			"cam_px": Vector2(1440.0, 860.0),
			"expect_occluded": true,
			"require_partial_visible_clean": true,
			"check_botany_pinholes": true,
			"min_vis_ratio": 0.30,
			"max_vis_ratio": 0.70,
			"overlap_mask_id": "canal_willow_tree",
			"min_mask_overlap_px": 300,
			"min_mask_overlap_ratio": 0.25,
		},
	]

	var active_masks_dir: String = (
		(repo_root + "/project/assets/painted_bg/tingyu_town/masks/")
		if (test_final_assets and FileAccess.file_exists(final_bd_path))
		else (wb_masks_dir + "/")
	)
	var active_cfg_dict: Dictionary = wb_cfg
	if test_final_assets and FileAccess.file_exists(final_json_path):
		var parsed_final: Variant = JSON.parse_string(FileAccess.get_file_as_string(final_json_path))
		if parsed_final is Dictionary:
			active_cfg_dict = parsed_final as Dictionary

	var ring_occ_list: Array[Dictionary] = []
	var occ_meta_by_id: Dictionary = {}
	for occ_cfg_v: Variant in (active_cfg_dict.get("occluders", []) as Array):
		if occ_cfg_v is Dictionary:
			var occ_cfg_d := occ_cfg_v as Dictionary
			if str(occ_cfg_d.get("category", "")).to_lower() == "bridge":
				continue
			var rmeta: Dictionary = _build_ring_occ_meta(occ_cfg_d, active_masks_dir, pb_world)
			ring_occ_list.append(rmeta)
			occ_meta_by_id[str(rmeta["id"])] = rmeta

	var shot_rel_dir: String = "assets_src/painted_bg/tingyu_town/qa/" + ("pr_d_checkpoints/" if test_final_assets else "pr_c_checkpoints/")
	var cp_reports: Array[Dictionary] = []
	for cp: Dictionary in ([] if only_gate3 else checkpoints):
		var cid: String = str(cp["id"])
		var wps_raw: Array = cp["waypoints"] as Array
		var wps: Array[Vector2] = []
		for wv: Variant in wps_raw:
			wps.append(wv as Vector2)
		var cp_tol: float = float(cp.get("stop_tol", 14.0))
		var reached_ok: bool = _drive_actor_along_waypoints(ctrl, gu, wps, z_bounds, 700, cp_tol)
		var cpx: Vector2 = cp["cam_px"] as Vector2
		if cam2d != null:
			cam2d.position = cpx
			cam2d.reset_smoothing()
		stage.call("sync_camera_2d", cpx, Vector2.ONE)
		stage.call("sync_actor_state_3d", gu, DT, 1, 0.0, 1.0, 0)
		stage.call("_process", DT)
		stage.call("step_stage_3d", DT, DT, gu.position, true, false)
		await _wait_draw(3)

		var m_vps: Dictionary = pb_world.get_mask_viewports() if pb_world != null else {}
		var vp_full: SubViewport = m_vps.get("full", null) as SubViewport
		var vp_vis: SubViewport = m_vps.get("vis", null) as SubViewport
		var full_im: Image = vp_full.get_texture().get_image() if vp_full != null else Image.create(16, 16, false, Image.FORMAT_RGB8)
		var vis_im: Image = vp_vis.get_texture().get_image() if vp_vis != null else Image.create(16, 16, false, Image.FORMAT_RGB8)
		var mstat: Dictionary = _measure_actor_mask_visibility(full_im, vis_im)

		var comp_im: Image = root.get_texture().get_image()
		var shot_path: String = shots_dir + "/" + cid + ".png"
		comp_im.save_png(shot_path)
		var disp_sp: Sprite2D = stage.get("display_sprite") as Sprite2D
		var comp_mat: ShaderMaterial = (disp_sp.material as ShaderMaterial) if (disp_sp != null and disp_sp.material is ShaderMaterial) else null
		var prev_world_pm: Node.ProcessMode = world.process_mode
		var prev_sub_upd: SubViewport.UpdateMode = sub_vp.render_target_update_mode
		var prev_full_upd: SubViewport.UpdateMode = vp_full.render_target_update_mode if vp_full != null else SubViewport.UPDATE_ALWAYS
		var prev_vis_upd: SubViewport.UpdateMode = vp_vis.render_target_update_mode if vp_vis != null else SubViewport.UPDATE_ALWAYS
		world.process_mode = Node.PROCESS_MODE_DISABLED
		sub_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if vp_full != null:
			vp_full.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if vp_vis != null:
			vp_vis.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if comp_mat != null:
			comp_mat.set_shader_parameter("silhouette_enabled", false)
			await _wait_draw(2)
		var raw_sub_im: Image = root.get_texture().get_image()
		if comp_mat != null:
			comp_mat.set_shader_parameter("silhouette_enabled", true)
		sub_vp.render_target_update_mode = prev_sub_upd
		if vp_full != null:
			vp_full.render_target_update_mode = prev_full_upd
		if vp_vis != null:
			vp_vis.render_target_update_mode = prev_vis_upd
		world.process_mode = prev_world_pm
		await _wait_draw(1)

		# Measure 2D composite silhouette pixel delta at occluded mask locations
		var sil_delta_sum: float = 0.0
		var sample_pts: Array = mstat["sample_occ_pts"] as Array
		var mw: float = maxf(1.0, float(full_im.get_width()))
		var mh: float = maxf(1.0, float(full_im.get_height()))
		for pt_v: Variant in sample_pts:
			var pti: Vector2i = pt_v as Vector2i
			var sx: int = clampi(int(round((float(pti.x) + 0.5) / mw * float(VIEW_SZ.x))), 0, VIEW_SZ.x - 1)
			var sy: int = clampi(int(round((float(pti.y) + 0.5) / mh * float(VIEW_SZ.y))), 0, VIEW_SZ.y - 1)
			var cc: Color = comp_im.get_pixel(sx, sy)
			var cr: Color = raw_sub_im.get_pixel(sx, sy)
			sil_delta_sum += (absf(cc.r - cr.r) + absf(cc.g - cr.g) + absf(cc.b - cr.b)) * 255.0 / 3.0
		var sil_delta_255: float = sil_delta_sum / maxf(1.0, float(sample_pts.size())) if not sample_pts.is_empty() else 0.0

		# Measure 2D composite drift on directly visible character pixels (must stay <= 0.5/255: zero whole-body tint or bleed!)
		var vis_delta_sum: float = 0.0
		var sample_vpts: Array = mstat["sample_vis_pts"] as Array
		for vpt_v: Variant in sample_vpts:
			var vpti: Vector2i = vpt_v as Vector2i
			var vsx: int = clampi(int(round((float(vpti.x) + 0.5) / mw * float(VIEW_SZ.x))), 0, VIEW_SZ.x - 1)
			var vsy: int = clampi(int(round((float(vpti.y) + 0.5) / mh * float(VIEW_SZ.y))), 0, VIEW_SZ.y - 1)
			var vcc: Color = comp_im.get_pixel(vsx, vsy)
			var vcr: Color = raw_sub_im.get_pixel(vsx, vsy)
			vis_delta_sum += (absf(vcc.r - vcr.r) + absf(vcc.g - vcr.g) + absf(vcc.b - vcr.b)) * 255.0 / 3.0
		var vis_part_delta_255: float = vis_delta_sum / maxf(1.0, float(sample_vpts.size())) if not sample_vpts.is_empty() else 0.0

		# Target occluder mask screen-overlap & foot-vs-baseline verification (§14.2 & §15.2 F1/F3)
		var target_mask_overlap_px: int = 0
		var ov_mask_id: String = str(cp.get("overlap_mask_id", ""))
		if ov_mask_id != "":
			var ov_m_path: String = active_masks_dir + ov_mask_id + ".png"
			if FileAccess.file_exists(ov_m_path):
				var ov_im: Image = Image.load_from_file(ov_m_path)
				if ov_im != null and not ov_im.is_empty():
					var cam_r: Vector2 = cpx.round()
					for my_i: int in range(full_im.get_height()):
						for mx_i: int in range(full_im.get_width()):
							if full_im.get_pixel(mx_i, my_i).r > 0.45:
								var scr_x: float = (float(mx_i) + 0.5) / mw * float(VIEW_SZ.x)
								var scr_y: float = (float(my_i) + 0.5) / mh * float(VIEW_SZ.y)
								var map_x: int = clampi(int(round(cam_r.x - float(VIEW_SZ.x) * 0.5 + scr_x)), 0, ov_im.get_width() - 1)
								var map_y: int = clampi(int(round(cam_r.y - float(VIEW_SZ.y) * 0.5 + scr_y)), 0, ov_im.get_height() - 1)
								if ov_im.get_pixel(map_x, map_y).r > 0.45:
									target_mask_overlap_px += 1

		var full_mask_cnt: int = int(mstat["full_mask_px"])
		var target_mask_overlap_ratio: float = float(target_mask_overlap_px) / maxf(1.0, float(full_mask_cnt))
		var min_ov_ratio_req: float = float(cp.get("min_mask_overlap_ratio", 0.0))
		var req_foot_front: bool = bool(cp.get("require_foot_front_of_occ", false))
		var target_baseline_y: float = -1.0
		var foot_front_ok: bool = true
		if ov_mask_id != "" and occ_meta_by_id.has(ov_mask_id):
			var occ_m_d: Dictionary = occ_meta_by_id[ov_mask_id] as Dictionary
			var fb_pair: Vector2 = _eval_ring_front_and_back_y(occ_m_d, gu.position.x)
			var g_front_y: float = _eval_ring_ground_front_y(occ_m_d, gu.position.x)
			target_baseline_y = fb_pair.y
			if req_foot_front:
				foot_front_ok = (gu.position.y >= g_front_y - 1.0)
		elif req_foot_front:
			foot_front_ok = false

		var botany_silhouette_pinhole_px: int = 0
		if bool(cp.get("check_botany_pinholes", false)) and ov_mask_id != "" and occ_meta_by_id.has(ov_mask_id):
			var ov_m_im: Image = (occ_meta_by_id[ov_mask_id] as Dictionary).get("mask_im", null) as Image
			if ov_m_im != null and not ov_m_im.is_empty():
				var cam_rb: Vector2 = cpx.round()
				var fw_b: int = full_im.get_width()
				var fh_b: int = full_im.get_height()
				var mw_pb: int = ov_m_im.get_width()
				var mh_pb: int = ov_m_im.get_height()
				for my_b: int in range(2, fh_b - 2):
					for mx_b: int in range(2, fw_b - 2):
						if (
							full_im.get_pixel(mx_b, my_b).r > 0.85
							and full_im.get_pixel(mx_b - 2, my_b).r > 0.75
							and full_im.get_pixel(mx_b + 2, my_b).r > 0.75
							and full_im.get_pixel(mx_b, my_b - 2).r > 0.75
							and full_im.get_pixel(mx_b, my_b + 2).r > 0.75
						):
							var sxb: float = (float(mx_b) + 0.5) / mw * float(VIEW_SZ.x)
							var syb: float = (float(my_b) + 0.5) / mh * float(VIEW_SZ.y)
							var mxb: int = clampi(int(round(cam_rb.x - float(VIEW_SZ.x) * 0.5 + sxb)), 4, mw_pb - 5)
							var myb: int = clampi(int(round(cam_rb.y - float(VIEW_SZ.y) * 0.5 + syb)), 4, mh_pb - 5)
							if (
								float(myb) <= target_baseline_y - 8.0
								and ov_m_im.get_pixel(mxb, myb).r > 0.80
								and ov_m_im.get_pixel(mxb - 4, myb).r > 0.80
								and ov_m_im.get_pixel(mxb + 4, myb).r > 0.80
								and ov_m_im.get_pixel(mxb, myb - 4).r > 0.80
								and ov_m_im.get_pixel(mxb, myb + 4).r > 0.80
							):
								if vis_im.get_pixel(mx_b, my_b).r > 0.45:
									botany_silhouette_pinhole_px += 1

		var v_ratio: float = float(mstat["visible_ratio"])
		var occ_px: int = int(mstat["occluded_silhouette_mask_px"])
		var exp_occ: bool = bool(cp["expect_occluded"])
		var min_ov_req: int = int(cp.get("min_mask_overlap_px", 0))
		# Note: target_mask_overlap_px is counted on 960x540 (1/4 area of 1080p), so divide 1080p pixel threshold by 4
		var min_ov_mask_vp: int = min_ov_req / 4
		var require_vis_clean: bool = (not exp_occ) or bool(cp.get("require_partial_visible_clean", false))
		var cp_ok: bool = (
			reached_ok
			and full_mask_cnt >= 60
			and v_ratio >= float(cp["min_vis_ratio"])
			and v_ratio <= float(cp["max_vis_ratio"])
			and (target_mask_overlap_px >= min_ov_mask_vp)
			and (target_mask_overlap_ratio >= min_ov_ratio_req)
			and foot_front_ok
			and ((not bool(cp.get("check_botany_pinholes", false))) or botany_silhouette_pinhole_px == 0)
			and (
				(exp_occ and occ_px >= 25 and sil_delta_255 >= 3.0)
				or ((not exp_occ) and occ_px == 0 and sil_delta_255 == 0.0)
			)
			and ((not require_vis_clean) or (not sample_vpts.is_empty() and vis_part_delta_255 <= 0.5))
		)
		if not cp_ok:
			failures.append(
				"Gate2: checkpoint %s failed (reached=%s full_px=%d vis_ratio=%.3f occ_px=%d sil_delta=%.2f vis_delta=%.2f ov_px=%d>=%d ov_ratio=%.3f>=%.2f foot_front=%s pinhole=%d)"
				% [
					cid, str(reached_ok), full_mask_cnt, v_ratio, occ_px,
					sil_delta_255, vis_part_delta_255, target_mask_overlap_px, min_ov_mask_vp,
					target_mask_overlap_ratio, min_ov_ratio_req, str(foot_front_ok), botany_silhouette_pinhole_px
				]
			)
		var cp_entry: Dictionary = {
			"id": cid,
			"label": cp["label"],
			"reached_waypoint": reached_ok,
			"actor_pos_px": [snappedf(gu.position.x, 0.1), snappedf(gu.position.y, 0.1)],
			"pos_px": [snappedf(gu.position.x, 0.1), snappedf(gu.position.y, 0.1)],
			"cam_px": [snappedf(cpx.x, 0.1), snappedf(cpx.y, 0.1)],
			"full_mask_px": full_mask_cnt,
			"visible_mask_px": mstat["visible_mask_px"],
			"visible_ratio": v_ratio,
			"occluded_silhouette_mask_px": occ_px,
			"botany_silhouette_pinhole_px": botany_silhouette_pinhole_px,
			"composite_silhouette_delta_255": snappedf(sil_delta_255, 0.01),
			"visible_part_composite_delta_255": snappedf(vis_part_delta_255, 0.01),
			"target_mask_vp_overlap_px": target_mask_overlap_px,
			"target_mask_overlap_ratio": snappedf(target_mask_overlap_ratio, 0.001),
			"expect_occluded": exp_occ,
			"screenshot": shot_rel_dir + cid + ".png",
			"pass": cp_ok,
		}
		if ov_mask_id != "":
			cp_entry["overlap_mask_id"] = ov_mask_id
			cp_entry["target_baseline_y"] = snappedf(target_baseline_y, 0.1)
			cp_entry["foot_front_of_baseline_ok"] = foot_front_ok
		cp_reports.append(cp_entry)

	var occ_gate_summary := {
		"checkpoints": cp_reports,
		"pass": (not cp_reports.is_empty()) and cp_reports.all(func(d: Dictionary) -> bool: return bool(d["pass"])),
	}
	report["occlusion_8_checkpoints_gate"] = occ_gate_summary

	# =========================================================================
	# GATE 2A-G2: YAOLU MAIN HALL STAIRS WALKABLE NON-OCCLUSION GATE (§16 G2)
	# =========================================================================
	if not only_gate3 and pb_world != null:
		var g2_targets: Array[Dictionary] = [
			{
				"id": "hall_step_1260_578",
				"target": Vector2(1260.0, 578.0),
				"waypoints": [Vector2(1300.0, 584.0), Vector2(1260.0, 578.0)],
			},
			{
				"id": "hall_step_1300_572",
				"target": Vector2(1300.0, 572.0),
				"waypoints": [Vector2(1300.0, 572.0)],
			},
		]
		gu.position = Vector2(1306.0, 648.0)
		var g2_samples: Array[Dictionary] = []
		var g2_max_occ_px: int = 0
		var g2_all_ok: bool = true
		var g2_cam_px := Vector2(1260.0, 580.0)
		var g2_m_vps: Dictionary = pb_world.get_mask_viewports()
		var g2_vp_full: SubViewport = g2_m_vps.get("full", null) as SubViewport
		var g2_vp_vis: SubViewport = g2_m_vps.get("vis", null) as SubViewport
		var g2_disp_sp: Sprite2D = stage.get("display_sprite") as Sprite2D
		var g2_comp_mat: ShaderMaterial = (g2_disp_sp.material as ShaderMaterial) if (g2_disp_sp != null and g2_disp_sp.material is ShaderMaterial) else null

		for g2_t: Dictionary in g2_targets:
			var g2_id: String = str(g2_t["id"])
			var g2_pt: Vector2 = g2_t["target"] as Vector2
			var g2_wps_raw: Array = g2_t["waypoints"] as Array
			var g2_wps: Array[Vector2] = []
			for wv_g2: Variant in g2_wps_raw:
				g2_wps.append(wv_g2 as Vector2)
			var g2_walk_res: Vector2 = ctrl.call("_resolve_move_collision", g2_pt, g2_pt, z_bounds) as Vector2
			var g2_walkable: bool = (g2_walk_res.distance_to(g2_pt) <= 0.5)
			var g2_reached: bool = _drive_actor_along_waypoints(ctrl, gu, g2_wps, z_bounds, 360, 14.5)
			gu.position = g2_pt
			gu.set("has_move_waypoint", false)
			gu.set("_anim_state", "idle")
			gu.set("facing_dir", Vector2(0.0, 1.0))
			for _settle_i: int in range(24):
				gu.call("step_visuals", DT, DT, false)
				stage.call("sync_actor_state_3d", gu, DT, 1, 0.0, 1.0, 0)
			if cam2d != null:
				cam2d.position = g2_cam_px
				cam2d.reset_smoothing()
			pb_world.set_active_mode(true)
			stage.call("_refresh_all_actors_painted_lighting")
			stage.call("sync_camera_2d", g2_cam_px, Vector2.ONE)
			stage.call("sync_actor_state_3d", gu, DT, 1, 0.0, 1.0, 0)
			stage.call("_process", DT)
			stage.call("step_stage_3d", DT, DT, gu.position, true, false)
			await _wait_draw(3)

			var g2_full_im: Image = g2_vp_full.get_texture().get_image() if g2_vp_full != null else Image.create(16, 16, false, Image.FORMAT_RGB8)
			var g2_vis_im: Image = g2_vp_vis.get_texture().get_image() if g2_vp_vis != null else Image.create(16, 16, false, Image.FORMAT_RGB8)
			var g2_mstat: Dictionary = _measure_actor_mask_visibility(g2_full_im, g2_vis_im)
			var g2_occ_px: int = int(g2_mstat["occluded_silhouette_mask_px"])
			var g2_vis_ratio: float = float(g2_mstat["visible_ratio"])
			var g2_full_px: int = int(g2_mstat["full_mask_px"])
			g2_max_occ_px = maxi(g2_max_occ_px, g2_occ_px)

			var g2_painted_im: Image = root.get_texture().get_image()
			var g2_p_fn: String = "g2_%s_painted.png" % g2_id
			g2_painted_im.save_png(shots_dir + "/" + g2_p_fn)

			var prev_world_pm_g2: Node.ProcessMode = world.process_mode
			var prev_sub_upd_g2: SubViewport.UpdateMode = sub_vp.render_target_update_mode
			var prev_full_upd_g2: SubViewport.UpdateMode = g2_vp_full.render_target_update_mode if g2_vp_full != null else SubViewport.UPDATE_ALWAYS
			var prev_vis_upd_g2: SubViewport.UpdateMode = g2_vp_vis.render_target_update_mode if g2_vp_vis != null else SubViewport.UPDATE_ALWAYS
			world.process_mode = Node.PROCESS_MODE_DISABLED
			sub_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
			if g2_vp_full != null:
				g2_vp_full.render_target_update_mode = SubViewport.UPDATE_DISABLED
			if g2_vp_vis != null:
				g2_vp_vis.render_target_update_mode = SubViewport.UPDATE_DISABLED
			if g2_comp_mat != null:
				g2_comp_mat.set_shader_parameter("silhouette_enabled", false)
				await _wait_draw(2)
			var g2_raw_im: Image = root.get_texture().get_image()
			if g2_comp_mat != null:
				g2_comp_mat.set_shader_parameter("silhouette_enabled", true)
			sub_vp.render_target_update_mode = prev_sub_upd_g2
			if g2_vp_full != null:
				g2_vp_full.render_target_update_mode = prev_full_upd_g2
			if g2_vp_vis != null:
				g2_vp_vis.render_target_update_mode = prev_vis_upd_g2
			world.process_mode = prev_world_pm_g2

			var g2_vis_delta_sum: float = 0.0
			var g2_vpts: Array = g2_mstat["sample_vis_pts"] as Array
			var g2_mw: float = maxf(1.0, float(g2_full_im.get_width()))
			var g2_mh: float = maxf(1.0, float(g2_full_im.get_height()))
			for vpt_g2: Variant in g2_vpts:
				var vpi_g2: Vector2i = vpt_g2 as Vector2i
				var vsx_g2: int = clampi(int(round((float(vpi_g2.x) + 0.5) / g2_mw * float(VIEW_SZ.x))), 0, VIEW_SZ.x - 1)
				var vsy_g2: int = clampi(int(round((float(vpi_g2.y) + 0.5) / g2_mh * float(VIEW_SZ.y))), 0, VIEW_SZ.y - 1)
				var vcc_g2: Color = g2_painted_im.get_pixel(vsx_g2, vsy_g2)
				var vcr_g2: Color = g2_raw_im.get_pixel(vsx_g2, vsy_g2)
				g2_vis_delta_sum += (absf(vcc_g2.r - vcr_g2.r) + absf(vcc_g2.g - vcr_g2.g) + absf(vcc_g2.b - vcr_g2.b)) * 255.0 / 3.0
			var g2_vis_delta_255: float = g2_vis_delta_sum / maxf(1.0, float(g2_vpts.size())) if not g2_vpts.is_empty() else 0.0

			pb_world.set_active_mode(false)
			stage.call("_refresh_all_actors_painted_lighting")
			stage.call("_process", DT)
			await _wait_draw(3)
			var g2_l_fn: String = "g2_%s_legacy.png" % g2_id
			root.get_texture().get_image().save_png(shots_dir + "/" + g2_l_fn)
			pb_world.set_active_mode(true)
			stage.call("_refresh_all_actors_painted_lighting")
			await _wait_draw(2)

			var g2_s_ok: bool = (
				g2_walkable
				and g2_reached
				and g2_full_px >= 60
				and g2_occ_px == 0
				and g2_vis_ratio >= 0.99
				and not g2_vpts.is_empty()
				and g2_vis_delta_255 <= 0.5
			)
			if not g2_s_ok:
				g2_all_ok = false
				failures.append(
					"Gate2(G2): hall step %s failed (walk=%s reached=%s occ_px=%d vis_ratio=%.3f vis_delta=%.2f)"
					% [g2_id, str(g2_walkable), str(g2_reached), g2_occ_px, g2_vis_ratio, g2_vis_delta_255]
				)
			g2_samples.append({
				"id": g2_id,
				"target_px": [snappedf(g2_pt.x, 0.1), snappedf(g2_pt.y, 0.1)],
				"actor_pos_px": [snappedf(gu.position.x, 0.1), snappedf(gu.position.y, 0.1)],
				"walkable_2d": g2_walkable,
				"reached_by_walk": g2_reached,
				"full_mask_px": g2_full_px,
				"visible_ratio": g2_vis_ratio,
				"occluded_silhouette_mask_px": g2_occ_px,
				"visible_part_composite_delta_255": snappedf(g2_vis_delta_255, 0.01),
				"painted_screenshot": shot_rel_dir + g2_p_fn,
				"legacy_screenshot": shot_rel_dir + g2_l_fn,
				"pass": g2_s_ok,
			})
		report["g2_yaolu_main_hall_steps_gate"] = {
			"samples": g2_samples,
			"max_occluded_px": g2_max_occ_px,
			"pass": g2_all_ok,
		}

	# =========================================================================
	# GATE 2B: G1 INDEPENDENT 3D-REFERENCE A/B 16x2 RING SCAN GATE (§16 G1)
	#   16 directions x 2 radii (10 px, 25 px) around every non-bridge occluder:
	#   - Reject/snap 2D unwalkable ring points (zero wall-interior teleports)
	#   - Compare F9 OFF Legacy/Whitebox 3D (`LegacyRefMaskVisVP`, excluding <=0.46m plinths)
	#     vs F9 ON Painted Backdrop (`PaintedMaskVisVP`, all proxies active simultaneously)
	#   - 8 px 1080p tolerance band (4 vp-px radius on 960x540), pass iff IoU >= 0.80 or diff <= 40 px
	# =========================================================================
	if not only_gate3 and pb_world != null:
		var water_im: Image = null
		var water_bytes := PackedByteArray()
		var water_w: int = 2400
		var water_h: int = 1400
		var water_m_path: String = active_masks_dir + "canal_water.png"
		if FileAccess.file_exists(water_m_path):
			water_im = Image.load_from_file(water_m_path)
			if water_im != null:
				if water_im.is_compressed():
					water_im.decompress()
				if water_im.get_format() != Image.FORMAT_L8:
					water_im.convert(Image.FORMAT_L8)
				water_w = water_im.get_width()
				water_h = water_im.get_height()
				water_bytes = water_im.get_data()

		var ring_map_im: Image = Image.load_from_file(final_bd_path) if (test_final_assets and FileAccess.file_exists(final_bd_path)) else wb_full_img.duplicate()
		if ring_map_im != null:
			if ring_map_im.is_compressed():
				ring_map_im.decompress()
			ring_map_im.convert(Image.FORMAT_RGB8)
			var rm_data: PackedByteArray = ring_map_im.get_data()
			for bi_m: int in range(rm_data.size()):
				rm_data[bi_m] = int(float(rm_data[bi_m]) * 0.62)
			ring_map_im = Image.create_from_data(ring_map_im.get_width(), ring_map_im.get_height(), false, Image.FORMAT_RGB8, rm_data)

		var ring_err_dir: String = qa_dir + "/ring_scan_errors"
		if DirAccess.dir_exists_absolute(ring_err_dir):
			var da_old: DirAccess = DirAccess.open(ring_err_dir)
			if da_old != null:
				da_old.list_dir_begin()
				var old_f: String = da_old.get_next()
				while old_f != "":
					if not da_old.current_is_dir() and old_f.ends_with(".png"):
						da_old.remove(old_f)
					old_f = da_old.get_next()
				da_old.list_dir_end()
		var ring_err_rel_dir: String = "assets_src/painted_bg/tingyu_town/qa/ring_scan_errors/"
		var ring_radii: Array[float] = [10.0, 25.0]
		var m_vps_r: Dictionary = pb_world.get_mask_viewports()
		var vp_full_r: SubViewport = m_vps_r.get("full", null) as SubViewport
		var vp_vis_r: SubViewport = m_vps_r.get("vis", null) as SubViewport
		var disp_sp_r: Sprite2D = stage.get("display_sprite") as Sprite2D
		var main_cam3d_r: Camera3D = stage.get("camera_3d") as Camera3D
		var prev_main_cam_mask_r: int = main_cam3d_r.cull_mask if main_cam3d_r != null else 0
		if main_cam3d_r != null:
			main_cam3d_r.cull_mask = prev_main_cam_mask_r & (~16)

		pb_world.set_active_mode(true)
		pb_world.set_only_occluder_sil_visible("")
		var leg_ref: Dictionary = _build_legacy_ref_mask_viewport(stage, pb_world, sub_vp, occ_meta_by_id)
		var vp_leg_r: SubViewport = leg_ref.get("vp", null) as SubViewport
		var cam_leg_r: Camera3D = leg_ref.get("cam", null) as Camera3D
		var leg_proxies_root: Node3D = leg_ref.get("proxies_root", null) as Node3D

		var prev_sub_ring: SubViewport.UpdateMode = sub_vp.render_target_update_mode
		var prev_disp_vis_r: bool = disp_sp_r.visible if disp_sp_r != null else true
		var prev_world_proc_r: bool = world.is_processing()
		var saved_w2d_items: Array[CanvasItem] = []
		for wch: Node in world.get_children():
			if wch is CanvasItem and (wch as CanvasItem).visible:
				saved_w2d_items.append(wch as CanvasItem)
				(wch as CanvasItem).visible = false
		world.set_process(false)
		sub_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if disp_sp_r != null:
			disp_sp_r.visible = false

		var total_ring_samples: int = 0
		var skipped_2d_count: int = 0
		var occluded_union_samples: int = 0
		var occluded_iou_sum: float = 0.0
		var all_iou_sum: float = 0.0
		var mismatch_count: int = 0
		var fp_count: int = 0
		var fn_count: int = 0
		var mismatch_samples: Array[Dictionary] = []
		var per_occ_reports: Array[Dictionary] = []
		var missing_sil_proxies: Array[String] = []

		gu.visible = true
		gu.set("_anim_state", "idle")
		gu.set("facing_dir", Vector2(0.0, 1.0))

		var disk_dx := PackedInt32Array()
		var disk_dy := PackedInt32Array()
		for ddy: int in range(-4, 5):
			for ddx: int in range(-4, 5):
				if ddx * ddx + ddy * ddy <= 16:
					disk_dx.append(ddx)
					disk_dy.append(ddy)
		var disk_n: int = disk_dx.size()

		var BotanyFlag := {}
		var botany_occ_ids: Dictionary = {}
		for rm_chk: Dictionary in ring_occ_list:
			var rcat_chk: String = str(rm_chk["category"]).to_lower()
			if rcat_chk == "tree" or rcat_chk == "bamboo":
				botany_occ_ids[str(rm_chk["id"])] = true
		BotanyFlag["ready"] = true
		var solid_occ_cnt: int = 0
		var botany_occ_cnt: int = 0
		var botany_iou_sum: float = 0.0
		var botany_iou_n: int = 0
		var botany_max_pinhole_pct: float = 0.0

		for rmeta_d: Dictionary in ring_occ_list:
			var roid: String = str(rmeta_d["id"])
			var rcat: String = str(rmeta_d["category"])
			var rproxy: String = str(rmeta_d["proxy"])
			var ris_card: bool = bool(rmeta_d["is_card"])
			var rsil_nodes: Array = rmeta_d["sil_nodes"] as Array
			if rsil_nodes.is_empty():
				missing_sil_proxies.append(roid)
				failures.append("Gate2B: occluder '%s' spawned 0 silhouette proxy nodes" % roid)
				continue

			var rcat_low: String = rcat.to_lower()
			var is_botany_card: bool = ris_card and (rcat_low == "tree" or rcat_low == "bamboo")
			if is_botany_card:
				botany_occ_cnt += 1
				pb_world.set_only_occluder_sil_visible(roid)
			else:
				solid_occ_cnt += 1
				pb_world.set_only_occluder_sil_visible("")
				pb_world.set_botany_sil_visible(false, botany_occ_ids)

			var m_bytes_b: PackedByteArray = rmeta_d.get("mask_bytes", PackedByteArray()) as PackedByteArray
			var mw_b: int = int(rmeta_d.get("mask_w", 2400))
			var mh_b: int = int(rmeta_d.get("mask_h", 1400))
			var gx0: float = float(rmeta_d["gx0"])
			var gx1: float = float(rmeta_d["gx1"])
			var cx_g: float = 0.5 * (gx0 + gx1)
			var hx_g: float = 0.5 * (gx1 - gx0)
			var m_min_x: int = int(rmeta_d["mask_min_x"])
			var m_max_x: int = int(rmeta_d["mask_max_x"])

			if ring_map_im != null:
				for bx_step: int in range(int(round(gx0)), int(round(gx1)) + 1, 2):
					var fb_draw: Vector2 = _eval_ring_front_and_back_y(rmeta_d, float(bx_step))
					_draw_ring_dot(ring_map_im, bx_step, int(round(fb_draw.y)), 1, Color(1.0, 0.86, 0.22))

			var occ_tested: int = 0
			var occ_skipped_2d: int = 0
			var occ_union_n: int = 0
			var occ_iou_sum_i: float = 0.0
			var occ_mismatches: int = 0

			for rad_px: float in ring_radii:
				for dir_i: int in range(16):
					var theta: float = TAU * float(dir_i) / 16.0
					var cs: float = cos(theta)
					var sn: float = sin(theta)
					var px: float = cx_g + (hx_g + rad_px) * cs
					var x_ref: float = clampf(px, gx0, gx1)
					var is_front_or_side: bool = (sn >= -0.001)
					var py: float = 0.0
					if is_front_or_side:
						var yf_max: float = _eval_ring_front_and_back_y(rmeta_d, x_ref).x
						for dx_s: float in [-26.0, -18.0, -9.0, 0.0, 9.0, 18.0, 26.0]:
							var sx_p: float = px + dx_s
							if sx_p >= float(m_min_x) - 18.0 and sx_p <= float(m_max_x) + 18.0:
								var yf_c: float = _eval_ring_front_and_back_y(rmeta_d, clampf(sx_p, gx0, gx1)).x
								if yf_c > yf_max:
									yf_max = yf_c
						py = yf_max + rad_px * maxf(0.0, sn) + (3.5 if sn < 0.40 else 0.0)
					else:
						var yb_min: float = _eval_ring_front_and_back_y(rmeta_d, x_ref).y
						for dx_b: float in [-24.0, -16.0, -8.0, 0.0, 8.0, 16.0, 24.0]:
							var yb_c: float = _eval_ring_front_and_back_y(rmeta_d, clampf(px + dx_b, gx0, gx1)).y
							if yb_c < yb_min:
								yb_min = yb_c
						py = yb_min + rad_px * sn - (6.5 if is_botany_card else 2.5)

					# 2D Walkability filter (zero wall-interior teleports or outward snaps into neighbors)
					var cand_pt := Vector2(px, py)
					if not _is_walkable_ring_pt_2d(ctrl, cand_pt, z_bounds, water_bytes, water_w, water_h):
						skipped_2d_count += 1
						occ_skipped_2d += 1
						if ring_map_im != null and cand_pt.x >= 0.0 and cand_pt.x < float(ring_map_im.get_width()) and cand_pt.y >= 0.0 and cand_pt.y < float(ring_map_im.get_height()):
							_draw_ring_dot(ring_map_im, int(round(cand_pt.x)), int(round(cand_pt.y)), 1, Color(0.38, 0.40, 0.44))
						continue

					var cam_c := Vector2(clampf(round(px), 960.0, 1440.0), clampf(round(py), 540.0, 860.0))
					gu.position = Vector2(px, py)
					if cam2d != null:
						cam2d.position = cam_c
						cam2d.reset_smoothing()
					stage.call("sync_camera_2d", cam_c, Vector2.ONE)
					pb_world.sync_camera_with_main(main_cam3d_r, VIEW_SZ)
					if cam_leg_r != null and main_cam3d_r != null:
						cam_leg_r.global_transform = main_cam3d_r.global_transform
						cam_leg_r.size = main_cam3d_r.size
					stage.call("sync_actor_state_3d", gu, DT, 1, 0.0, 1.0, 0)
					pb_world.sync_party_actor_silhouette(gu_a3, true, true)
					await _wait_draw(1)

					var f_im: Image = vp_full_r.get_texture().get_image()
					var v_im: Image = vp_vis_r.get_texture().get_image()
					var l_im: Image = vp_leg_r.get_texture().get_image()
					var vpw: int = f_im.get_width()
					var vph: int = f_im.get_height()
					var fbpp: int = 3 if f_im.get_format() == Image.FORMAT_RGB8 else 4
					var vbpp: int = 3 if v_im.get_format() == Image.FORMAT_RGB8 else 4
					var lbpp: int = 3 if l_im.get_format() == Image.FORMAT_RGB8 else 4
					var f_data: PackedByteArray = f_im.get_data()
					var v_data: PackedByteArray = v_im.get_data()
					var l_data: PackedByteArray = l_im.get_data()

					var scr_fx: float = (px - (cam_c.x - float(VIEW_SZ.x) * 0.5)) / float(VIEW_SZ.x) * float(vpw)
					var scr_fy: float = (py - (cam_c.y - float(VIEW_SZ.y) * 0.5)) / float(VIEW_SZ.y) * float(vph)
					var vx0: int = clampi(int(floor(scr_fx)) - 46, 0, vpw - 1)
					var vx1: int = clampi(int(ceil(scr_fx)) + 46, 0, vpw - 1)
					var vy0: int = clampi(int(floor(scr_fy)) - 96, 0, vph - 1)
					var vy1: int = clampi(int(ceil(scr_fy)) + 20, 0, vph - 1)
					var rw: int = maxi(1, vx1 - vx0 + 1)
					var rh: int = maxi(1, vy1 - vy0 + 1)
					var roi_sz: int = rw * rh

					var p_mask := PackedByteArray()
					p_mask.resize(roi_sz)
					p_mask.fill(0)
					var l_mask := PackedByteArray()
					l_mask.resize(roi_sz)
					l_mask.fill(0)
					var sample_full_px: int = 0
					var core_bot_total: int = 0
					var core_bot_pinhole: int = 0

					for ry_r: int in range(rh):
						var yy: int = vy0 + ry_r
						var row_vp: int = yy * vpw
						var row_roi: int = ry_r * rw
						for rx_r: int in range(rw):
							var xx: int = vx0 + rx_r
							var idx_vp: int = row_vp + xx
							var f_val: int = int(f_data[idx_vp * fbpp])
							if f_val > 115:
								sample_full_px += 1
								var v_val: int = int(v_data[idx_vp * vbpp])
								if v_val < 115:
									p_mask[row_roi + rx_r] = 1
								if is_botany_card:
									if (not is_front_or_side) and (not m_bytes_b.is_empty()):
										var scr_px_b: float = (float(xx) + 0.5) / float(vpw) * float(VIEW_SZ.x)
										var scr_py_b: float = (float(yy) + 0.5) / float(vph) * float(VIEW_SZ.y)
										var map_xb: int = clampi(int(round(cam_c.x - float(VIEW_SZ.x) * 0.5 + scr_px_b)), 0, mw_b - 1)
										var map_yb: int = clampi(int(round(cam_c.y - float(VIEW_SZ.y) * 0.5 + scr_py_b)), 0, mh_b - 1)
										var bl_b: float = _eval_ring_card_baseline_y(rmeta_d, float(map_xb))
										var mv_b: int = int(m_bytes_b[map_yb * mw_b + map_xb])
										if mv_b > 97 and float(map_yb) <= bl_b:
											l_mask[row_roi + rx_r] = 1
											if (
												f_val > 210
												and float(map_yb) <= bl_b - 6.0
												and mv_b > 200
												and map_xb >= 3 and map_xb < mw_b - 3
												and map_yb >= 3 and map_yb < mh_b - 3
												and int(m_bytes_b[map_yb * mw_b + (map_xb - 3)]) > 200
												and int(m_bytes_b[map_yb * mw_b + (map_xb + 3)]) > 200
												and int(m_bytes_b[(map_yb - 3) * mw_b + map_xb]) > 200
												and int(m_bytes_b[(map_yb + 3) * mw_b + map_xb]) > 200
											):
												core_bot_total += 1
												if v_val >= 115:
													core_bot_pinhole += 1
								elif int(l_data[idx_vp * lbpp]) < 115:
									l_mask[row_roi + rx_r] = 1

					# 4 vp-px radius == 8 px tolerance band at 1920x1080 (exact lazy boundary evaluation)
					var painted_occ_vp: int = 0
					var legacy_occ_vp: int = 0
					var union_vp: int = 0
					var raw_inter_vp: int = 0
					var excess_painted_vp: int = 0
					var missing_painted_vp: int = 0
					for ry_i: int in range(rh):
						var row_i: int = ry_i * rw
						for rx_i: int in range(rw):
							var i_roi: int = row_i + rx_i
							var pv: int = int(p_mask[i_roi])
							var lv: int = int(l_mask[i_roi])
							if pv == 0 and lv == 0:
								continue
							painted_occ_vp += pv
							legacy_occ_vp += lv
							union_vp += 1
							if pv == 1 and lv == 1:
								raw_inter_vp += 1
							elif pv == 1:
								var hit_l: bool = false
								for di: int in range(disk_n):
									var ny: int = ry_i + disk_dy[di]
									var nx: int = rx_i + disk_dx[di]
									if ny >= 0 and ny < rh and nx >= 0 and nx < rw and l_mask[ny * rw + nx] == 1:
										hit_l = true
										break
								if not hit_l:
									excess_painted_vp += 1
							else:
								var hit_p: bool = false
								for di2: int in range(disk_n):
									var ny2: int = ry_i + disk_dy[di2]
									var nx2: int = rx_i + disk_dx[di2]
									if ny2 >= 0 and ny2 < rh and nx2 >= 0 and nx2 < rw and p_mask[ny2 * rw + nx2] == 1:
										hit_p = true
										break
								if not hit_p:
									missing_painted_vp += 1

					var tol_diff_vp: int = excess_painted_vp + missing_painted_vp
					var tol_diff_1080p: int = tol_diff_vp * 4
					var tol_iou: float = 1.0 if union_vp == 0 else float(maxi(0, union_vp - tol_diff_vp)) / float(union_vp)
					var pinhole_pct: float = (float(core_bot_pinhole) * 100.0 / float(core_bot_total)) if core_bot_total >= 10 else 0.0
					if is_botany_card and (not is_front_or_side) and core_bot_total >= 10:
						botany_max_pinhole_pct = maxf(botany_max_pinhole_pct, pinhole_pct)
					var sample_ok: bool = false
					if is_botany_card:
						if is_front_or_side:
							sample_ok = (tol_diff_1080p <= 16)
						else:
							sample_ok = ((tol_iou >= 0.85) or (tol_diff_1080p <= 40)) and (pinhole_pct <= 2.0)
							if union_vp > 0:
								botany_iou_sum += tol_iou
								botany_iou_n += 1
					else:
						sample_ok = (tol_iou >= 0.80) or (tol_diff_1080p <= 40)

					occ_tested += 1
					total_ring_samples += 1
					all_iou_sum += tol_iou
					if union_vp > 0:
						occluded_union_samples += 1
						occluded_iou_sum += tol_iou
						occ_union_n += 1
						occ_iou_sum_i += tol_iou

					if not sample_ok:
						mismatch_count += 1
						occ_mismatches += 1
						if excess_painted_vp >= missing_painted_vp:
							fp_count += 1
						else:
							fn_count += 1
						var p_shot_rel: String = ""
						var l_shot_rel: String = ""
						if mismatch_count <= 16:
							DirAccess.make_dir_recursive_absolute(ring_err_dir)
							var base_fn: String = "ab_mismatch_%s_r%d_d%02d" % [roid, int(rad_px), dir_i]
							for wci_e: CanvasItem in saved_w2d_items:
								if is_instance_valid(wci_e):
									wci_e.visible = true
							if disp_sp_r != null:
								disp_sp_r.visible = true
							sub_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
							stage.call("_process", DT)
							await _wait_draw(2)
							root.get_texture().get_image().save_png(ring_err_dir + "/" + base_fn + "_painted.png")
							pb_world.set_active_mode(false)
							stage.call("_refresh_all_actors_painted_lighting")
							stage.call("_process", DT)
							await _wait_draw(2)
							root.get_texture().get_image().save_png(ring_err_dir + "/" + base_fn + "_legacy.png")
							pb_world.set_active_mode(true)
							if is_botany_card:
								pb_world.set_only_occluder_sil_visible(roid)
							else:
								pb_world.set_only_occluder_sil_visible("")
								pb_world.set_botany_sil_visible(false, botany_occ_ids)
							stage.call("_refresh_all_actors_painted_lighting")
							sub_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
							for wci_e2: CanvasItem in saved_w2d_items:
								if is_instance_valid(wci_e2):
									wci_e2.visible = false
							if disp_sp_r != null:
								disp_sp_r.visible = false
							p_shot_rel = ring_err_rel_dir + base_fn + "_painted.png"
							l_shot_rel = ring_err_rel_dir + base_fn + "_legacy.png"
						mismatch_samples.append({
							"occluder_id": roid,
							"oracle": "botany_card_dual" if is_botany_card else "legacy_3d_ab",
							"dir_idx": dir_i,
							"radius_px": int(rad_px),
							"pos_px": [snappedf(px, 0.1), snappedf(py, 0.1)],
							"full_mask_px": sample_full_px,
							"painted_occluded_vp_px": painted_occ_vp,
							"legacy_occluded_vp_px": legacy_occ_vp,
							"raw_inter_vp_px": raw_inter_vp,
							"union_vp_px": union_vp,
							"excess_painted_vp_px": excess_painted_vp,
							"missing_painted_vp_px": missing_painted_vp,
							"tol_diff_1080p_px": tol_diff_1080p,
							"tol_iou": snappedf(tol_iou, 0.001),
							"pinhole_pct": snappedf(pinhole_pct, 0.01),
							"painted_screenshot": p_shot_rel,
							"legacy_screenshot": l_shot_rel,
						})
						if ring_map_im != null:
							_draw_ring_dot(ring_map_im, int(round(px)), int(round(py)), 4, Color(1.0, 0.18, 0.18))
					elif ring_map_im != null:
						if union_vp > 0:
							_draw_ring_dot(ring_map_im, int(round(px)), int(round(py)), 2, Color(0.24, 0.95, 0.42))
						else:
							_draw_ring_dot(ring_map_im, int(round(px)), int(round(py)), 2, Color(0.20, 0.90, 1.0))

			var occ_mean_iou: float = 1.0 if occ_union_n == 0 else (occ_iou_sum_i / float(occ_union_n))
			per_occ_reports.append({
				"id": roid,
				"category": rcat,
				"proxy": "card" if ris_card else rproxy,
				"oracle": "botany_card_dual" if is_botany_card else "legacy_3d_ab",
				"walkable_samples_tested": occ_tested,
				"samples_tested": occ_tested,
				"blocked_2d_skipped": occ_skipped_2d,
				"occluded_ab_samples": occ_union_n,
				"mean_occluded_iou": snappedf(occ_mean_iou, 0.001),
				"mismatches": occ_mismatches,
				"pass": (occ_mismatches == 0),
			})

		if leg_proxies_root != null and is_instance_valid(leg_proxies_root):
			leg_proxies_root.free()
		if vp_leg_r != null and is_instance_valid(vp_leg_r):
			vp_leg_r.free()
		if main_cam3d_r != null:
			main_cam3d_r.cull_mask = prev_main_cam_mask_r

		pb_world.set_only_occluder_sil_visible("")
		pb_world.set_botany_sil_visible(true, botany_occ_ids)
		for wci_r: CanvasItem in saved_w2d_items:
			if is_instance_valid(wci_r):
				wci_r.visible = true
		if disp_sp_r != null:
			disp_sp_r.visible = prev_disp_vis_r
		sub_vp.render_target_update_mode = prev_sub_ring
		world.set_process(prev_world_proc_r)
		stage.call("_process", DT)
		await _wait_draw(2)

		var mean_occ_iou: float = 1.0 if occluded_union_samples == 0 else (occluded_iou_sum / float(occluded_union_samples))
		var mean_all_iou: float = 1.0 if total_ring_samples == 0 else (all_iou_sum / float(total_ring_samples))
		var ring_map_fname: String = "pr_d_ring_scan_map.png" if test_final_assets else "pr_c_ring_scan_map.png"
		if ring_map_im != null:
			ring_map_im.save_png(qa_dir + "/" + ring_map_fname)

		if mismatch_count > 0:
			failures.append(
				"Gate2B(G1 legacy_3d_ab): %d mismatch(es) across %d walkable samples (mean_occ_iou=%.3f)"
				% [mismatch_count, total_ring_samples, mean_occ_iou]
			)

		var all_occ_ring_ok: bool = (
			missing_sil_proxies.is_empty()
			and not per_occ_reports.is_empty()
			and mismatch_count == 0
			and total_ring_samples > 0
			and botany_max_pinhole_pct <= 2.0
			and per_occ_reports.all(func(d: Dictionary) -> bool: return bool(d["pass"]))
		)
		var bot_mean_iou: float = 1.0 if botany_iou_n == 0 else (botany_iou_sum / float(botany_iou_n))
		report["occluder_ring_scan_gate"] = {
			"reference_mode": "legacy_3d_ab",
			"solid_occluders_scanned": solid_occ_cnt,
			"botany_card_occluders_scanned": botany_occ_cnt,
			"botany_card_mean_iou": snappedf(bot_mean_iou, 0.001),
			"botany_max_pinhole_pct": snappedf(botany_max_pinhole_pct, 0.01),
			"tolerance_band_1080p_px": 8,
			"iou_threshold": 0.80,
			"max_diff_1080p_px_fallback": 40,
			"occluders_scanned": per_occ_reports.size(),
			"directions_per_occluder": 16,
			"radii_px": [10, 25],
			"walkable_samples_tested": total_ring_samples,
			"samples_tested": total_ring_samples,
			"blocked_by_2d_collision_skipped": skipped_2d_count,
			"occluded_ab_samples": occluded_union_samples,
			"mean_occluded_iou": snappedf(mean_occ_iou, 0.001),
			"mean_all_samples_iou": snappedf(mean_all_iou, 0.001),
			"mismatch_count": mismatch_count,
			"false_positive_count": fp_count,
			"false_negative_count": fn_count,
			"missing_sil_proxies": missing_sil_proxies,
			"mismatch_samples": mismatch_samples,
			"error_samples": mismatch_samples,
			"diagnostic_map": "assets_src/painted_bg/tingyu_town/qa/" + ring_map_fname,
			"per_occluder": per_occ_reports,
			"pass": all_occ_ring_ok,
		}

	# =========================================================================
	# GATE 3: R3.1 CHARACTER-IN-PAINTING INTEGRATION GATES (Section 9.2 P0-1.5 & 9.3.2)
	#   1) AB-14 Closed Luminance Ratio: 0.60 <= torso/ground <= 0.85 (Gu, Shen, Pei)
	#   2) Saturation Match: |char_sat - backdrop_sat| / backdrop_sat <= 0.20 (+-20%)
	#   3) Inverted-Hull Ink Outline Presence: ink_outline_px >= 60 & coverage >= 0.45
	#   4) Contact & Sun-Dir Multiply Shadow Visibility: luma drop >= 8.0 / 255
	#   5) +-30% Local Light Probe Bounds: [0.70, 1.30]
	# =========================================================================
	var wp_w: CPUParticles3D = stage.get("weather_particles_3d") as CPUParticles3D
	var lp_w: CPUParticles3D = stage.get("leaf_particles_3d") as CPUParticles3D
	if wp_w != null:
		wp_w.visible = false
	if lp_w != null:
		lp_w.visible = false

	# Select painted backdrop for Gate 3: final runtime backdrop.png when PAINTED_BG_TEST_FINAL=1, else R1/reference painted sample
	if not (test_final_assets and FileAccess.file_exists(final_bd_path)):
		var g3_bd_path: String = repo_root + "/assets_src/painted_bg/tingyu_town/gen/composition_01.png"
		if not FileAccess.file_exists(g3_bd_path):
			g3_bd_path = wb_dir + "/legacy.png"
		var g3_cfg: Dictionary = wb_cfg.duplicate(true)
		g3_cfg["backdrop"] = g3_bd_path
		stage.call("setup_painted_backdrop_override", g3_cfg)
		pb_world = stage.get("painted_backdrop") as PaintedBackdrop3D
	pb_world.set_overlays_enabled(false)

	var test_spot := Vector2(1085.0, 805.0)
	if cam2d != null:
		cam2d.position = test_spot
		cam2d.reset_smoothing()
	stage.call("sync_camera_2d", test_spot, Vector2.ONE)

	# Hide all actors (party + nearby NPCs) to capture exact 1080p unshadowed ground reference
	var saved_npc_vis: Array[Array] = []
	var ysort_r: Node = world.get("_ysort_root") as Node
	if ysort_r != null:
		for yn: Node in ysort_r.get_children():
			if yn is Node2D and yn != gu and yn != shen and yn != pei:
				var yn2 := yn as Node2D
				if yn2.position.distance_to(test_spot) < 260.0 and yn2.visible:
					saved_npc_vis.append([yn2, yn2.visible])
					yn2.visible = false
	gu.visible = false
	if shen != null:
		shen.visible = false
	if pei != null:
		pei.visible = false
	stage.call("_process", DT)
	await _wait_draw(2)
	var ground_only_street_im: Image = sub_vp.get_texture().get_image()

	var party_specs: Array[Array] = [
		["gu_changqing", gu],
		["shen_qinghe", shen],
		["pei_zhao", pei],
	]
	var party_metrics: Dictionary = {}
	var all_party_ok: bool = true
	for pspec: Array in party_specs:
		var pid: String = str(pspec[0])
		var pnode: Node2D = pspec[1] as Node2D
		if pnode == null:
			continue
		gu.visible = false
		if shen != null:
			shen.visible = false
		if pei != null:
			pei.visible = false
		pnode.visible = true
		pnode.set("is_assist_standby", false)
		pnode.position = test_spot
		pnode.set("facing_dir", Vector2(0.7, 0.7))
		pnode.set("_anim_state", "idle")
		stage.call("ensure_actor_3d", pnode, 1.0)
		for _sp: int in range(12):
			stage.call("sync_actor_state_3d", pnode, DT, 1, 0.0, 1.0, 0)
		stage.call("_process", DT)
		await _wait_draw(2)

		var m_vps_p: Dictionary = pb_world.get_mask_viewports()
		var vp_f_p: SubViewport = m_vps_p.get("full", null) as SubViewport
		var actor_im_p: Image = sub_vp.get_texture().get_image()
		var full_mask_p: Image = vp_f_p.get_texture().get_image() if vp_f_p != null else null
		var raw_im_p: Image = await _capture_actor_raw_albedo(stage, pnode, sub_vp)
		if only_gate3:
			actor_im_p.get_region(Rect2i(840, 400, 240, 240)).save_png(shots_dir + "/gate3_" + pid + ".png")
			raw_im_p.get_region(Rect2i(840, 400, 240, 240)).save_png(shots_dir + "/gate3_" + pid + "_raw.png")
		var pstat: Dictionary = _measure_actor_style_integration(
			actor_im_p,
			raw_im_p,
			ground_only_street_im,
			full_mask_p,
			pb_world.get_ref_chromatic_sat()
		)
		var peval: Dictionary = _evaluate_actor_gate_pass(pid, pstat)
		var pok: bool = bool(peval["ok"])
		pstat["pass"] = pok
		party_metrics[pid] = pstat
		if not pok:
			all_party_ok = false
			failures.append("Gate3(%s): style integration failed (%s)" % [pid, str(peval["reason"])])
	if party_metrics.size() < 3:
		all_party_ok = false
		failures.append("Gate3: expected 3 party heroes (gu/shen/pei), got %d" % party_metrics.size())

	# D1 + D2: Verify low-chroma townsfolk NPC (`npc_peddler` with modulate.a=0.96) under the EXACT SAME non-exempt gate predicate
	gu.visible = false
	if shen != null:
		shen.visible = false
	if pei != null:
		pei.visible = false
	var ba_script: GDScript = load("res://src/presentation/actors/battle_actor.gd") as GDScript
	var ped_test: Node2D = ba_script.new() as Node2D
	ysort_r.add_child(ped_test)
	ped_test.position = test_spot
	ped_test.call("setup_actor", "qa_peddler_check", "npc", "货郎核验", "npc_peddler", 0.96)
	ped_test.call("set_facing", Vector2(0.7, 0.7))
	ped_test.modulate = Color(0.84, 0.82, 0.86, 0.96)
	ped_test.set("use_3d_stage", true)
	ped_test.set("stage_3d_ref", stage)
	if ped_test.get("_sprite") != null:
		(ped_test.get("_sprite") as CanvasItem).visible = false
	stage.call("ensure_actor_3d", ped_test, 0.96)
	for _sp_n: int in range(12):
		stage.call("sync_actor_state_3d", ped_test, DT, 1, 0.0, 0.96, 0)
	stage.call("_process", DT)
	await _wait_draw(2)
	var m_vps_ped: Dictionary = pb_world.get_mask_viewports()
	var vp_f_ped: SubViewport = m_vps_ped.get("full", null) as SubViewport
	var ped_im: Image = sub_vp.get_texture().get_image()
	var ped_mask_im: Image = vp_f_ped.get_texture().get_image() if vp_f_ped != null else null
	var ped_raw_im: Image = await _capture_actor_raw_albedo(stage, ped_test, sub_vp)
	if only_gate3:
		ped_im.get_region(Rect2i(840, 400, 240, 240)).save_png(shots_dir + "/gate3_npc_peddler.png")
		ped_raw_im.get_region(Rect2i(840, 400, 240, 240)).save_png(shots_dir + "/gate3_npc_peddler_raw.png")
	var ped_stat: Dictionary = _measure_actor_style_integration(
		ped_im,
		ped_raw_im,
		ground_only_street_im,
		ped_mask_im,
		pb_world.get_ref_chromatic_sat()
	)
	var ped_eval: Dictionary = _evaluate_actor_gate_pass("npc_peddler", ped_stat)
	var ped_ok: bool = bool(ped_eval["ok"])
	ped_stat["pass"] = ped_ok
	if not ped_ok:
		all_party_ok = false
		failures.append("Gate3(npc_peddler): style integration failed (%s)" % str(ped_eval["reason"]))
	var ped_map: Dictionary = stage.get("actor_3d_map") as Dictionary
	var ped_iid: int = ped_test.get_instance_id()
	if ped_map.has(ped_iid):
		var ped_a3: Node = ped_map[ped_iid] as Node
		if is_instance_valid(ped_a3):
			ped_a3.queue_free()
		ped_map.erase(ped_iid)
	ped_test.queue_free()
	await process_frame

	# Also verify Yaolu courtyard integration for Gu Changqing under the same unified predicate
	var court_spot := Vector2(1265.0, 685.0)
	if shen != null:
		shen.visible = false
	if pei != null:
		pei.visible = false
	gu.visible = false
	if cam2d != null:
		cam2d.position = court_spot
		cam2d.reset_smoothing()
	stage.call("sync_camera_2d", court_spot, Vector2.ONE)
	stage.call("_process", DT)
	await _wait_draw(2)
	var ground_only_court_im: Image = sub_vp.get_texture().get_image()
	gu.visible = true
	gu.position = court_spot
	gu.set("facing_dir", Vector2(0.7, 0.7))
	for _sc: int in range(8):
		stage.call("sync_actor_state_3d", gu, DT, 1, 0.0, 1.0, 0)
	stage.call("_process", DT)
	await _wait_draw(2)
	var m_vps_c: Dictionary = pb_world.get_mask_viewports()
	var vp_f_c: SubViewport = m_vps_c.get("full", null) as SubViewport
	var gu_court_im: Image = sub_vp.get_texture().get_image()
	var gu_court_mask_im: Image = vp_f_c.get_texture().get_image() if vp_f_c != null else null
	var gu_court_raw_im: Image = await _capture_actor_raw_albedo(stage, gu, sub_vp)
	var luma_courtyard: Dictionary = _measure_actor_style_integration(
		gu_court_im,
		gu_court_raw_im,
		ground_only_court_im,
		gu_court_mask_im,
		pb_world.get_ref_chromatic_sat()
	)
	var court_eval: Dictionary = _evaluate_actor_gate_pass("gu_changqing_courtyard", luma_courtyard)
	var court_ok: bool = bool(court_eval["ok"])
	luma_courtyard["pass"] = court_ok
	if not court_ok:
		all_party_ok = false
		failures.append("Gate3(gu_courtyard): style integration failed (%s)" % str(court_eval["reason"]))

	for nv: Array in saved_npc_vis:
		(nv[0] as Node2D).visible = bool(nv[1])
	if wp_w != null:
		wp_w.visible = true
	if lp_w != null:
		lp_w.visible = true
	pb_world.set_overlays_enabled(true)

	# Restore wb_cfg if not testing final assets
	if not (test_final_assets and FileAccess.file_exists(final_bd_path)):
		stage.call("setup_painted_backdrop_override", wb_cfg)
		pb_world = stage.get("painted_backdrop") as PaintedBackdrop3D

	var min_mult: float = 999.0
	var max_mult: float = 0.0
	for gy: int in range(14):
		for gx: int in range(24):
			var sp := Vector2(50.0 + float(gx) * 100.0, 50.0 + float(gy) * 100.0)
			var mv: Vector3 = pb_world.sample_local_light_mult(sp)
			min_mult = minf(min_mult, minf(mv.x, minf(mv.y, mv.z)))
			max_mult = maxf(max_mult, maxf(mv.x, maxf(mv.y, mv.z)))

	var g3_ok: bool = (
		all_party_ok
		and min_mult >= 0.699
		and max_mult <= 1.301
		and (max_mult - min_mult) > 0.05
	)
	if not g3_ok and all_party_ok:
		failures.append("Gate3: local light bounds failed (mult=[%.3f, %.3f])" % [min_mult, max_mult])
	report["character_readability_and_local_light_gate"] = {
		"party_street_integration": party_metrics,
		"npc_peddler_cloth_check": ped_stat,
		"gu_courtyard_integration": luma_courtyard,
		"local_light_mult_min": snappedf(min_mult, 0.001),
		"local_light_mult_max": snappedf(max_mult, 0.001),
		"pass": g3_ok,
	}

	# =========================================================================
	# GATE 4: GROUNDING & STONE ARCH BRIDGE DECK NON-REGRESSION
	# =========================================================================
	var gu_sole_y: float = _collect_actor_min_y_m(gu_a3)
	var max_bridge_diff: float = 0.0
	for bi_s: int in range(9):
		var py_b: float = lerpf(1195.0, 1295.0, float(bi_s) / 8.0)
		var p2_b := Vector2(1165.0, py_b)
		gu.position = p2_b
		stage.call("sync_actor_state_3d", gu, DT, 1, 0.0, 1.0, 0)
		stage.call("_process", DT)
		var expected_y: float = float(stage.call("sample_ground_height", p2_b))
		max_bridge_diff = maxf(max_bridge_diff, absf(gu_a3.position.y - expected_y))
	var g4_ok: bool = (gu_sole_y >= -0.005 and gu_sole_y <= 0.020 and max_bridge_diff <= 0.005)
	if not g4_ok:
		failures.append("Gate4: grounding regression (sole_min_y=%.4f m, bridge_sync_diff=%.4f m)" % [gu_sole_y, max_bridge_diff])
	report["grounding_gate"] = {
		"gu_sole_min_y_m": snappedf(gu_sole_y, 0.001),
		"bridge_walk_sync_max_err_m": snappedf(max_bridge_diff, 0.001),
		"pass": g4_ok,
	}

	# =========================================================================
	# GATE 4B: IDLE DUAL-FOOT GROUND-LOCK & ZERO FOOT-DRIFT STABILITY (240 FRAMES @ 60Hz)
	# =========================================================================
	if not only_gate3:
		var prev_assist_ig: bool = bool(ctrl.get("assist_companion_mode"))
		ctrl.call("set_assist_companion_mode", false)
		var ig_ped_ba: Node2D = (load("res://src/presentation/actors/battle_actor.gd") as GDScript).new() as Node2D
		ysort_r.add_child(ig_ped_ba)
		ig_ped_ba.call("setup_actor", "qa_ig_peddler", "npc", "货郎站桩", "npc_peddler", 0.96)
		ig_ped_ba.position = Vector2(1204.0, 805.0)
		ig_ped_ba.set("use_3d_stage", true)
		ig_ped_ba.set("stage_3d_ref", stage)
		if ig_ped_ba.get("_sprite") != null:
			(ig_ped_ba.get("_sprite") as CanvasItem).visible = false
		stage.call("ensure_actor_3d", ig_ped_ba, 0.96)

		var ig_spots: Array[Array] = [
			["gu_changqing", gu, Vector2(1085.0, 805.0), Vector2(0.7, 0.7)],
			["shen_qinghe", shen, Vector2(1056.0, 760.0), Vector2(0.65, 0.75)],
			["pei_zhao", pei, Vector2(1018.0, 778.0), Vector2(0.72, 0.69)],
			["npc_peddler", ig_ped_ba, Vector2(1204.0, 805.0), Vector2(-0.65, 0.75)],
		]
		var ig_rigs: Dictionary = {}
		var ustates_ig: Dictionary = ctrl.get("unit_states") as Dictionary
		for ig_sp: Array in ig_spots:
			var aid_i: String = str(ig_sp[0])
			var ba_i: Node2D = ig_sp[1] as Node2D
			if ba_i == null:
				continue
			ba_i.visible = true
			ba_i.set("is_assist_standby", false)
			ba_i.set("has_move_waypoint", false)
			ba_i.position = ig_sp[2] as Vector2
			ba_i.call("set_facing", ig_sp[3] as Vector2)
			ba_i.set("_anim_state", "idle")
			if ustates_ig.has(aid_i):
				var u_i: Dictionary = ustates_ig[aid_i] as Dictionary
				u_i["is_following"] = false
				u_i["follow_back_dir"] = -(gu.get("facing_dir") as Vector2).normalized()
			var a3_i: Node3D = stage.call("ensure_actor_3d", ba_i, 0.96 if aid_i == "npc_peddler" else 1.0) as Node3D
			var rig_i: Node = a3_i.get("tripo_rig") as Node if a3_i != null else null
			if rig_i != null:
				ig_rigs[aid_i] = [ba_i, rig_i]

		ctrl.set("_prev_ctrl_pos_for_follow", gu.position)
		if cam2d != null:
			cam2d.position = Vector2(1120.0, 760.0)
			cam2d.reset_smoothing()
		stage.call("sync_camera_2d", Vector2(1120.0, 760.0), Vector2.ONE)
		pb_world.set_active_mode(true)
		stage.call("_refresh_all_actors_painted_lighting")

		for _ig_w: int in range(32):
			ctrl.call("step_world_and_combat", DT, z_bounds)
			stage.call("sync_actor_state_3d", ig_ped_ba, DT, 1, 0.0, 0.96, 0)
			stage.call("_process", DT)

		var ig_ref_lf: Dictionary = {}
		var ig_ref_rf: Dictionary = {}
		var ig_lf_min_y: Dictionary = {}
		var ig_lf_max_y: Dictionary = {}
		var ig_rf_min_y: Dictionary = {}
		var ig_rf_max_y: Dictionary = {}
		var ig_xz_max: Dictionary = {}
		var ig_sole_min: Dictionary = {}
		var ig_sole_max: Dictionary = {}
		for _ig_f: int in range(240):
			ctrl.call("step_world_and_combat", DT, z_bounds)
			stage.call("sync_actor_state_3d", ig_ped_ba, DT, 1, 0.0, 0.96, 0)
			stage.call("_process", DT)
			for aid_k: String in ig_rigs.keys():
				var rig_k: Node = (ig_rigs[aid_k] as Array)[1] as Node
				var tel: Dictionary = rig_k.call("sample_foot_sole_telemetry_world") as Dictionary
				var lf_w: Vector3 = tel["left_foot_world"] as Vector3
				var rf_w: Vector3 = tel["right_foot_world"] as Vector3
				var sole_mm: float = float(tel["sole_min_y_m"]) * 1000.0
				if not ig_ref_lf.has(aid_k):
					ig_ref_lf[aid_k] = lf_w
					ig_ref_rf[aid_k] = rf_w
					ig_lf_min_y[aid_k] = lf_w.y
					ig_lf_max_y[aid_k] = lf_w.y
					ig_rf_min_y[aid_k] = rf_w.y
					ig_rf_max_y[aid_k] = rf_w.y
					ig_xz_max[aid_k] = 0.0
					ig_sole_min[aid_k] = sole_mm
					ig_sole_max[aid_k] = sole_mm
				else:
					var dl_xz: float = Vector2(lf_w.x - (ig_ref_lf[aid_k] as Vector3).x, lf_w.z - (ig_ref_lf[aid_k] as Vector3).z).length() * 1000.0
					var dr_xz: float = Vector2(rf_w.x - (ig_ref_rf[aid_k] as Vector3).x, rf_w.z - (ig_ref_rf[aid_k] as Vector3).z).length() * 1000.0
					ig_xz_max[aid_k] = maxf(float(ig_xz_max[aid_k]), maxf(dl_xz, dr_xz))
					ig_lf_min_y[aid_k] = minf(float(ig_lf_min_y[aid_k]), lf_w.y)
					ig_lf_max_y[aid_k] = maxf(float(ig_lf_max_y[aid_k]), lf_w.y)
					ig_rf_min_y[aid_k] = minf(float(ig_rf_min_y[aid_k]), rf_w.y)
					ig_rf_max_y[aid_k] = maxf(float(ig_rf_max_y[aid_k]), rf_w.y)
					ig_sole_min[aid_k] = minf(float(ig_sole_min[aid_k]), sole_mm)
					ig_sole_max[aid_k] = maxf(float(ig_sole_max[aid_k]), sole_mm)

		var ig_actors_rep: Dictionary = {}
		var worst_xz_mm: float = 0.0
		var worst_y_mm: float = 0.0
		var global_sole_min_mm: float = 999.0
		var global_sole_max_mm: float = -999.0
		var ig_ok: bool = (ig_rigs.size() == 4)
		for aid_k2: String in ig_rigs.keys():
			var xzd: float = float(ig_xz_max.get(aid_k2, 0.0))
			var smin: float = float(ig_sole_min.get(aid_k2, 0.0))
			var smax: float = float(ig_sole_max.get(aid_k2, 0.0))
			var yfl_l: float = (float(ig_lf_max_y.get(aid_k2, 0.0)) - float(ig_lf_min_y.get(aid_k2, 0.0))) * 1000.0
			var yfl_r: float = (float(ig_rf_max_y.get(aid_k2, 0.0)) - float(ig_rf_min_y.get(aid_k2, 0.0))) * 1000.0
			var yfl: float = maxf(maxf(yfl_l, yfl_r), smax - smin)
			worst_xz_mm = maxf(worst_xz_mm, xzd)
			worst_y_mm = maxf(worst_y_mm, yfl)
			global_sole_min_mm = minf(global_sole_min_mm, smin)
			global_sole_max_mm = maxf(global_sole_max_mm, smax)
			var a_ok: bool = (xzd <= 3.0 and yfl <= 3.0 and smin >= 0.0 and smax <= 6.0)
			if not a_ok:
				ig_ok = false
			ig_actors_rep[aid_k2] = {
				"max_xz_drift_mm": snappedf(xzd, 0.01),
				"max_y_fluct_mm": snappedf(yfl, 0.01),
				"min_sole_y_mm": snappedf(smin, 0.01),
				"max_sole_y_mm": snappedf(smax, 0.01),
				"pass": a_ok,
			}

		var ped_map_ig: Dictionary = stage.get("actor_3d_map") as Dictionary
		var ped_iid_ig: int = ig_ped_ba.get_instance_id()
		if ped_map_ig.has(ped_iid_ig):
			var ped_a3_ig: Node = ped_map_ig[ped_iid_ig] as Node
			if is_instance_valid(ped_a3_ig):
				ped_a3_ig.queue_free()
			ped_map_ig.erase(ped_iid_ig)
		ig_ped_ba.queue_free()
		ctrl.call("set_assist_companion_mode", prev_assist_ig)
		if shen != null:
			shen.visible = false
		if pei != null:
			pei.visible = false

		if not ig_ok:
			failures.append(
				"Gate4B(idle_grounding_stability): failed (actors=%d worst_xz=%.2fmm worst_y=%.2fmm sole=[%.2f..%.2f]mm)"
				% [ig_rigs.size(), worst_xz_mm, worst_y_mm, global_sole_min_mm, global_sole_max_mm]
			)
		report["idle_grounding_stability_gate"] = {
			"frames_sampled": 240,
			"sample_hz": 60,
			"worst_xz_drift_mm": snappedf(worst_xz_mm, 0.01),
			"worst_y_fluct_mm": snappedf(worst_y_mm, 0.01),
			"sole_min_y_range_mm": "%.2f..%.2f" % [snappedf(global_sole_min_mm, 0.01), snappedf(global_sole_max_mm, 0.01)],
			"actors": ig_actors_rep,
			"pass": ig_ok,
		}

	# =========================================================================
	# GATE 7 (D4 / §11 C4-1): REAL-GAMEPLAY WALK & COLLISION GATE FOR ALL 6 RELOCATED FOLK HOUSES
	#   1) Drive Gu Changqing straight across old pre-R3.2 circles (204, 536) & (428, 524) -> 0 air-wall blocks
	#   2) Walk along street frontage & probe into all 6 relocated houses -> 0 penetrations, 0 stuck states
	# =========================================================================
	var phantom_airwall_blocks: int = 0
	var house_penetration_count: int = 0
	var stuck_count: int = 0
	var house_walk_details: Array[Dictionary] = []

	if not only_gate3:
		var airwall_probes: Array[Dictionary] = [
			{"id": "old_nw_bamboo_204_542", "start": Vector2(182.0, 536.0), "end": Vector2(268.0, 536.0)},
			{"id": "old_nw_yard_428_524", "start": Vector2(360.0, 524.0), "end": Vector2(495.0, 524.0)},
			{"id": "westmid_east_shed_gap_418", "start": Vector2(418.0, 742.0), "end": Vector2(418.0, 646.0)},
		]
		for aw: Dictionary in airwall_probes:
			gu.position = aw["start"] as Vector2
			var aw_wps: Array[Vector2] = [aw["end"] as Vector2]
			var aw_ok: bool = _drive_actor_along_waypoints(ctrl, gu, aw_wps, z_bounds, 120)
			if not aw_ok:
				phantom_airwall_blocks += 1

		var house_specs: Array[Dictionary] = [
			{
				"id": "FolkHouse_NW1",
				"core_rect": Rect2(328.0, 352.0, 222.0, 76.0),
				"street_a": Vector2(355.0, 498.0),
				"street_b": Vector2(515.0, 498.0),
				"probe_from": Vector2(438.0, 495.0),
				"house_center": Vector2(438.0, 388.0),
			},
			{
				"id": "FolkHouse_WestMid",
				"core_rect": Rect2(142.0, 656.0, 218.0, 64.0),
				"street_a": Vector2(165.0, 792.0),
				"street_b": Vector2(360.0, 792.0),
				"probe_from": Vector2(262.0, 788.0),
				"house_center": Vector2(262.0, 692.0),
			},
			{
				"id": "FolkHouse_SW1",
				"core_rect": Rect2(150.0, 1104.0, 174.0, 76.0),
				"street_a": Vector2(168.0, 1020.0),
				"street_b": Vector2(312.0, 1020.0),
				"probe_from": Vector2(236.0, 1030.0),
				"house_center": Vector2(236.0, 1142.0),
			},
			{
				"id": "FolkHouse_SW2",
				"core_rect": Rect2(486.0, 1144.0, 204.0, 76.0),
				"street_a": Vector2(500.0, 1055.0),
				"street_b": Vector2(672.0, 1055.0),
				"probe_from": Vector2(588.0, 1068.0),
				"house_center": Vector2(588.0, 1184.0),
			},
			{
				"id": "FolkHouse_SW3",
				"core_rect": Rect2(794.0, 1190.0, 242.0, 66.0),
				"street_a": Vector2(800.0, 1098.0),
				"street_b": Vector2(1010.0, 1098.0),
				"probe_from": Vector2(936.0, 1112.0),
				"house_center": Vector2(936.0, 1226.0),
			},
			{
				"id": "FolkHouse_SE",
				"core_rect": Rect2(1768.0, 1122.0, 296.0, 84.0),
				"street_a": Vector2(1800.0, 1032.0),
				"street_b": Vector2(2015.0, 1032.0),
				"probe_from": Vector2(1892.0, 1046.0),
				"house_center": Vector2(1892.0, 1165.0),
			},
		]
		for hs: Dictionary in house_specs:
			var hid: String = str(hs["id"])
			var crect: Rect2 = hs["core_rect"] as Rect2
			var sa: Vector2 = hs["street_a"] as Vector2
			var sb: Vector2 = hs["street_b"] as Vector2
			var pfrom: Vector2 = hs["probe_from"] as Vector2
			var hcenter: Vector2 = hs["house_center"] as Vector2

			gu.position = sa
			var street_wps: Array[Vector2] = [sb]
			var street_ok: bool = _drive_actor_along_waypoints(ctrl, gu, street_wps, z_bounds, 150)

			gu.position = pfrom
			gu.set("has_move_waypoint", true)
			gu.set("move_waypoint", hcenter)
			var penetrated: bool = false
			for _pf: int in range(48):
				ctrl.call("step_world_and_combat", DT, z_bounds)
				if crect.has_point(gu.position):
					penetrated = true
					break
			var wall_stop_pos: Vector2 = gu.position
			if penetrated:
				house_penetration_count += 1

			var retreat_wps: Array[Vector2] = [pfrom]
			var retreat_ok: bool = _drive_actor_along_waypoints(ctrl, gu, retreat_wps, z_bounds, 90)
			if (not street_ok) or (not retreat_ok):
				stuck_count += 1

			var h_ok: bool = street_ok and (not penetrated) and retreat_ok
			house_walk_details.append({
				"id": hid,
				"street_walk_ok": street_ok,
				"penetrated_core": penetrated,
				"wall_stop_pos_px": [snappedf(wall_stop_pos.x, 0.1), snappedf(wall_stop_pos.y, 0.1)],
				"retreat_ok": retreat_ok,
				"pass": h_ok,
			})

	var g7_ok: bool = (
		phantom_airwall_blocks == 0
		and house_penetration_count == 0
		and stuck_count == 0
		and (only_gate3 or house_walk_details.size() == 6)
	)
	if not g7_ok:
		failures.append(
			"Gate7(folkhouses_6_collision_walk): failed (phantom_airwalls=%d, penetrations=%d, stuck=%d)"
			% [phantom_airwall_blocks, house_penetration_count, stuck_count]
		)
	report["folkhouses_6_collision_walk_gate"] = {
		"houses_tested": house_walk_details.size(),
		"houses_verified": house_walk_details.size(),
		"phantom_airwall_blocks": phantom_airwall_blocks,
		"house_penetration_count": house_penetration_count,
		"stuck_count": stuck_count,
		"houses": house_walk_details,
		"pass": g7_ok,
	}

	# =========================================================================
	# GATE 8: NW TRAINING GROUND CLEARING & 3 LIVE 3D WOODEN DUMMIES
	# =========================================================================
	if not only_gate3 and pb_world != null:
		var tg_stones0: int = int(cs_n.get("spirit_stones"))
		var tg_inv0: Array = (cs_n.get("inventory") as Array).duplicate(true)
		var tg_clr0: Dictionary = (cs_n.get("cleared_encounters") as Dictionary).duplicate(true)
		var tg_flags0: Dictionary = (cs_n.get("world_flags") as Dictionary).duplicate(true)
		var tg_sb0: Dictionary = (cs_n.get("sword_box_slot") as Dictionary).duplicate(true)
		var tg_pm0: Dictionary = (cs_n.get("party_members") as Dictionary).duplicate(true)
		var tg_att0: float = float(ctrl.get("team_attunement"))

		var save_snap0: Dictionary = {}
		var da_s0: DirAccess = DirAccess.open("user://saves")
		if da_s0 != null:
			da_s0.list_dir_begin()
			var sf0: String = da_s0.get_next()
			while sf0 != "":
				if not da_s0.current_is_dir():
					save_snap0[sf0] = FileAccess.get_md5("user://saves/" + sf0)
				sf0 = da_s0.get_next()
			da_s0.list_dir_end()

		gu.position = Vector2(668.0, 620.0)
		var tg_entered: bool = _drive_actor_along_waypoints(ctrl, gu, [Vector2(680.0, 340.0), Vector2(720.0, 224.0)], z_bounds, 420, 16.0)
		tg_entered = tg_entered and bool(ctrl.get("_in_training_ground_practice"))

		var ustates_tg: Dictionary = ctrl.get("unit_states") as Dictionary
		var eactors_tg: Array = ctrl.get("enemy_actors") as Array
		var dummy_actors: Array[Node2D] = []
		var dummy_occ_overlap_px: int = 0
		for ea_v: Variant in eactors_tg:
			var ea_d := ea_v as Node2D
			if ea_d == null or not is_instance_valid(ea_d):
				continue
			var d_uid: String = str(ea_d.get("actor_id"))
			var du: Dictionary = ustates_tg.get(d_uid, {}) as Dictionary
			if bool(du.get("is_training_dummy", false)) and bool(ea_d.get("alive")):
				dummy_actors.append(ea_d)
				for rmeta_tg: Dictionary in ring_occ_list:
					var mb_tg: PackedByteArray = rmeta_tg.get("mask_bytes", PackedByteArray()) as PackedByteArray
					if mb_tg.is_empty():
						continue
					var mw_tg: int = int(rmeta_tg.get("mask_w", 2400))
					var mh_tg: int = int(rmeta_tg.get("mask_h", 1400))
					var dpx: int = int(round(ea_d.position.x))
					var dpy: int = int(round(ea_d.position.y))
					for oy_t: int in range(maxi(0, dpy - 18), mini(mh_tg, dpy + 19), 3):
						for ox_t: int in range(maxi(0, dpx - 18), mini(mw_tg, dpx + 19), 3):
							if (ox_t - dpx) * (ox_t - dpx) + (oy_t - dpy) * (oy_t - dpy) <= 324:
								if int(mb_tg[oy_t * mw_tg + ox_t]) > 115:
									dummy_occ_overlap_px += 1

		for _cw: int in range(145):
			ctrl.call("step_world_and_combat", DT, z_bounds)
			stage.call("_process", DT)
		var tg_att_charged: float = float(ctrl.get("team_attunement"))

		ctrl.call("cycle_tab_enemy_target")
		var tab_locked: String = str(ctrl.get("locked_enemy_id"))
		var in_combat_any: bool = bool(ctrl.get("in_combat"))

		var hits_before_tg: int = int(ctrl.get("dummy_total_hits_received"))
		var vfx_before_tg: int = int(stage.get("total_dummy_vfx_spawned"))
		var max_dummy_tilt: float = 0.0

		var tgt_dummy_pos: Vector2 = dummy_actors[1].position if dummy_actors.size() >= 2 else Vector2(720.0, 166.0)
		for _c3: int in range(3):
			ctrl.call("trigger_lmb_sword_combo", tgt_dummy_pos, z_bounds)
			for _sf: int in range(24):
				ctrl.call("step_world_and_combat", DT, z_bounds)
				stage.call("_process", DT)
				in_combat_any = in_combat_any or bool(ctrl.get("in_combat"))
				for da_i: Node2D in dummy_actors:
					var d3_i: Node = stage.call("get_actor_3d_by_id", str(da_i.get("actor_id")))
					if d3_i != null:
						max_dummy_tilt = maxf(max_dummy_tilt, float(d3_i.call("get_dummy_tilt_deg")))

		for hk: String in ["G", "Q", "E", "1"]:
			ctrl.call("trigger_hotkey_slot", hk)
			var wait_f: int = 96 if hk == "G" else 14
			for _hf: int in range(wait_f):
				ctrl.call("step_world_and_combat", DT, z_bounds)
				stage.call("_process", DT)
				in_combat_any = in_combat_any or bool(ctrl.get("in_combat"))
				for da_h: Node2D in dummy_actors:
					var d3_h: Node = stage.call("get_actor_3d_by_id", str(da_h.get("actor_id")))
					if d3_h != null:
						max_dummy_tilt = maxf(max_dummy_tilt, float(d3_h.call("get_dummy_tilt_deg")))

		ctrl.call("trigger_pet_manual_skill", 1)
		for _pf_i: int in range(8):
			ctrl.call("step_world_and_combat", DT, z_bounds)
			stage.call("_process", DT)
			in_combat_any = in_combat_any or bool(ctrl.get("in_combat"))

		# Capture live shot of Gu hitting the central wooden dummy with chips + tilt active
		var tg_cam_px := Vector2(960.0, 540.0)
		if cam2d != null:
			cam2d.position = tg_cam_px
			cam2d.reset_smoothing()
		pb_world.set_active_mode(true)
		stage.call("_refresh_all_actors_painted_lighting")
		stage.call("sync_camera_2d", tg_cam_px, Vector2.ONE)
		ctrl.call("trigger_lmb_sword_combo", tgt_dummy_pos, z_bounds)
		for _cf: int in range(3):
			ctrl.call("step_world_and_combat", DT, z_bounds)
			stage.call("_process", DT)
			for da_c: Node2D in dummy_actors:
				var d3_c: Node = stage.call("get_actor_3d_by_id", str(da_c.get("actor_id")))
				if d3_c != null:
					max_dummy_tilt = maxf(max_dummy_tilt, float(d3_c.call("get_dummy_tilt_deg")))
		await _wait_draw(2)
		var tg_shot_fn: String = "11_training_ground_dummies.png"
		root.get_texture().get_image().save_png(shots_dir + "/" + tg_shot_fn)

		var hits_verified: int = int(ctrl.get("dummy_total_hits_received")) - hits_before_tg
		var vfx_verified: int = int(stage.get("total_dummy_vfx_spawned")) - vfx_before_tg

		var reset_slips: Array[String] = []
		var tg_slip_cb: Callable = func(payload: Dictionary) -> void: reset_slips.append(str(payload.get("title", "")))
		nh_n.connect("explore_slip_spawned", tg_slip_cb)
		nh_n.set("combat_active", false)
		nh_n.set("narrative_exclusive", false)
		nh_n.set("_post_busy_timer", 0.0)
		ctrl.set("auto_attack_enabled", false)
		for _rf: int in range(250):
			ctrl.call("step_world_and_combat", DT, z_bounds)
			stage.call("_process", DT)
			nh_n.call("_process", DT)
		nh_n.disconnect("explore_slip_spawned", tg_slip_cb)

		var all_dummies_full: bool = true
		for da_f: Node2D in dummy_actors:
			if (not bool(da_f.get("alive"))) or int(da_f.get("hp")) != int(da_f.get("max_hp")):
				all_dummies_full = false

		var exited_tg: bool = _drive_actor_along_waypoints(ctrl, gu, [Vector2(720.0, 320.0)], z_bounds, 180, 16.0)
		for _ef: int in range(6):
			ctrl.call("step_world_and_combat", DT, z_bounds)
		exited_tg = exited_tg and (not bool(ctrl.get("_in_training_ground_practice")))
		var tg_att_after_exit: float = float(ctrl.get("team_attunement"))
		var lock_after_exit: String = str(ctrl.get("locked_enemy_id"))

		var save_snap1: Dictionary = {}
		var da_s1: DirAccess = DirAccess.open("user://saves")
		if da_s1 != null:
			da_s1.list_dir_begin()
			var sf1: String = da_s1.get_next()
			while sf1 != "":
				if not da_s1.current_is_dir():
					save_snap1[sf1] = FileAccess.get_md5("user://saves/" + sf1)
				sf1 = da_s1.get_next()
			da_s1.list_dir_end()

		var zero_save_poll: bool = (
			int(cs_n.get("spirit_stones")) == tg_stones0
			and (cs_n.get("inventory") as Array) == tg_inv0
			and (cs_n.get("cleared_encounters") as Dictionary) == tg_clr0
			and (cs_n.get("world_flags") as Dictionary) == tg_flags0
			and (cs_n.get("sword_box_slot") as Dictionary) == tg_sb0
			and (cs_n.get("party_members") as Dictionary) == tg_pm0
			and save_snap1 == save_snap0
		)

		var tg_ok: bool = (
			tg_entered
			and exited_tg
			and dummy_actors.size() == 3
			and dummy_occ_overlap_px == 0
			and tg_att_charged >= 99.0
			and tab_locked != ""
			and not in_combat_any
			and hits_verified >= 5
			and vfx_verified >= 5
			and max_dummy_tilt >= 2.0
			and all_dummies_full
			and not reset_slips.is_empty()
			and absf(tg_att_after_exit - tg_att0) <= 0.1
			and lock_after_exit == ""
			and zero_save_poll
		)
		if not tg_ok:
			failures.append(
				"Gate8(training_ground_dummies): failed (entered=%s dummies=%d ov=%d att=%.1f->%.1f hits=%d vfx=%d tilt=%.2f slips=%d in_combat=%s save0=%s)"
				% [str(tg_entered), dummy_actors.size(), dummy_occ_overlap_px, tg_att_charged, tg_att_after_exit, hits_verified, vfx_verified, max_dummy_tilt, reset_slips.size(), str(in_combat_any), str(zero_save_poll)]
			)
		report["training_ground_dummy_gate"] = {
			"dummy_count": dummy_actors.size(),
			"occluder_mask_overlap_px": dummy_occ_overlap_px,
			"entered_clearing": tg_entered,
			"exited_clearing": exited_tg,
			"in_combat_during_practice": in_combat_any,
			"hits_verified": hits_verified,
			"vfx_spawned": vfx_verified,
			"max_dummy_tilt_deg": snappedf(max_dummy_tilt, 0.01),
			"auto_refill_slips": reset_slips,
			"all_dummies_full_after_idle": all_dummies_full,
			"attunement_exit_restored": absf(tg_att_after_exit - tg_att0) <= 0.1,
			"zero_save_pollution": zero_save_poll,
			"cam_px": [960, 540],
			"focus_px": [720, 175],
			"screenshot": shot_rel_dir + tg_shot_fn,
			"pass": tg_ok,
		}

	# =========================================================================
	# GATE 5: FALLBACK (`qinglan_pass`) & `KEY_F9` DEBUG TOGGLE (InputRouter + NotifyHub)
	# =========================================================================
	var key_conflict: String = str(ir_n.call("check_key_conflict", "skill_1", KEY_F9))
	nh_n.set("combat_active", false)
	nh_n.set("narrative_exclusive", false)
	nh_n.set("_post_busy_timer", 0.0)
	nh_n.call("_process", 5.0)
	nh_n.call("_process", 5.0)
	var slips: Array[String] = []
	var slip_cb: Callable = func(payload: Dictionary) -> void: slips.append(str(payload.get("title", "")))
	nh_n.connect("explore_slip_spawned", slip_cb)

	var ev_f9_1 := InputEventKey.new()
	ev_f9_1.keycode = KEY_F9
	ev_f9_1.physical_keycode = KEY_F9
	ev_f9_1.pressed = true
	ir_n.call("_input", ev_f9_1)
	nh_n.call("_process", 0.1)
	var after_f9_off: bool = bool(stage.call("is_painted_backdrop_active"))

	var ev_f9_2 := InputEventKey.new()
	ev_f9_2.keycode = KEY_F9
	ev_f9_2.physical_keycode = KEY_F9
	ev_f9_2.pressed = true
	ir_n.call("_input", ev_f9_2)
	nh_n.call("_process", 0.1)
	var after_f9_on: bool = bool(stage.call("is_painted_backdrop_active"))
	nh_n.disconnect("explore_slip_spawned", slip_cb)

	var g5_ok: bool = (
		(not qinglan_pb_active)
		and (not qinglan_try_ret)
		and crisis_count[0] == 0
		and key_conflict == "debug_painted_bg"
		and (not after_f9_off)
		and after_f9_on
		and slips.size() >= 2
	)
	if not g5_ok:
		failures.append(
			"Gate5: fallback or KEY_F9 toggle failed (qinglan_active=%s crisis=%d conflict=%s off=%s on=%s slips=%s)"
			% [str(qinglan_pb_active), crisis_count[0], key_conflict, str(after_f9_off), str(after_f9_on), str(slips)]
		)
	report["fallback_and_f9_toggle_gate"] = {
		"qinglan_pass_painted_active": qinglan_pb_active,
		"qinglan_pass_crisis_popups": crisis_count[0],
		"f9_keybind_conflict_guard": key_conflict,
		"after_first_f9_active": after_f9_off,
		"after_second_f9_active": after_f9_on,
		"notify_hub_slips": slips,
		"pass": g5_ok,
	}

	# =========================================================================
	# GATE 6: PERFORMANCE FRAME-TIME GATE @ YAOLU ENTRANCE (1920x1080, <= +10%)
	# =========================================================================
	if shen != null:
		shen.position = Vector2(1155.0, 775.0)
		shen.visible = true
	if pei != null:
		pei.position = Vector2(1065.0, 795.0)
		pei.visible = true
	gu.position = Vector2(1110.0, 780.0)
	if cam2d != null:
		cam2d.position = Vector2(1180.0, 700.0)
		cam2d.reset_smoothing()
	stage.call("sync_camera_2d", Vector2(1180.0, 700.0), Vector2.ONE)
	pb_world.set_overlays_enabled(true)
	await _wait_draw(4)

	var painted_us: Array[int] = []
	var legacy_us: Array[int] = []
	# Interleave 2 rounds x 5 frames each (10 warm samples/mode) to cancel out VM CPU scheduler variance
	for _round: int in range(0 if only_gate3 else 2):
		pb_world.set_active_mode(true)
		stage.call("_refresh_all_actors_painted_lighting")
		await _wait_draw(2)
		for _fp: int in range(5):
			var t0: int = Time.get_ticks_usec()
			ctrl.call("step_world_and_combat", DT, z_bounds)
			stage.call("_process", DT)
			await process_frame
			await RenderingServer.frame_post_draw
			painted_us.append(Time.get_ticks_usec() - t0)

		pb_world.set_active_mode(false)
		stage.call("_refresh_all_actors_painted_lighting")
		await _wait_draw(2)
		for _fl: int in range(5):
			var t1: int = Time.get_ticks_usec()
			ctrl.call("step_world_and_combat", DT, z_bounds)
			stage.call("_process", DT)
			await process_frame
			await RenderingServer.frame_post_draw
			legacy_us.append(Time.get_ticks_usec() - t1)

	pb_world.set_active_mode(true)
	var sum_p: float = 0.0
	for v_p: int in painted_us:
		sum_p += float(v_p) / 1000.0
	var sum_l: float = 0.0
	for v_l: int in legacy_us:
		sum_l += float(v_l) / 1000.0
	var mean_painted_ms: float = sum_p / maxf(1.0, float(painted_us.size()))
	var mean_legacy_ms: float = sum_l / maxf(1.0, float(legacy_us.size()))
	var delta_pct: float = 0.0 if only_gate3 else (((mean_painted_ms - mean_legacy_ms) / maxf(0.01, mean_legacy_ms)) * 100.0)
	var g6_ok: bool = true if only_gate3 else (delta_pct <= 10.0)
	if not g6_ok:
		failures.append(
			"Gate6: frame time regression %.2f%% > +10.0%% (painted=%.2f ms, legacy=%.2f ms)"
			% [delta_pct, mean_painted_ms, mean_legacy_ms]
		)
	report["performance_frame_time_gate"] = {
		"samples_per_mode": painted_us.size(),
		"legacy_mean_frame_ms": snappedf(mean_legacy_ms, 0.01),
		"painted_mean_frame_ms": snappedf(mean_painted_ms, 0.01),
		"delta_pct": snappedf(delta_pct, 0.01),
		"threshold_max_delta_pct": 10.0,
		"pass": g6_ok,
	}

	world.free()
	await process_frame

	report["failures"] = failures
	report["overall_pass"] = failures.is_empty()

	var out_json_path: String = qa_dir + ("/pr_d_runtime_gates.json" if test_final_assets else "/pr_c_runtime_gates.json")
	var jf: FileAccess = FileAccess.open(out_json_path, FileAccess.WRITE)
	if jf != null:
		jf.store_string(JSON.stringify(report, "  ") + "\n")
		jf.close()

	print("[verify_painted_bg_runtime_gates] DONE overall_pass=%s failures=%d report=%s" % [str(failures.is_empty()), failures.size(), out_json_path])
	for fm: String in failures:
		printerr("  [GATE_FAIL] " + fm)
	await process_frame
	quit(0 if failures.is_empty() else 1)
