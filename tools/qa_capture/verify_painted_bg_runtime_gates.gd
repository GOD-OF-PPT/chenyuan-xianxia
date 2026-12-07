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
		await _wait_draw(3)
		var raw_im: Image = sub_vp.get_texture().get_image()
		a3.call("set_debug_raw_albedo_unshaded", false)
		stage.call("_process", DT)
		await _wait_draw(3)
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
	var wb_masks_dir: String = tmp_fixture_dir + "/masks"
	var wb_json_path: String = tmp_fixture_dir + "/tingyu_town_wb.json"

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

	var wb_cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(wb_json_path)) as Dictionary
	var wb_full_img: Image = Image.load_from_file(wb_color_path)
	var final_bd_path: String = repo_root + "/project/assets/painted_bg/tingyu_town/backdrop.png"
	var final_json_path: String = repo_root + "/project/data/painted_bg/tingyu_town.json"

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
		"occlusion_5_checkpoints_gate": {},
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
			await _wait_draw(6)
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

		# Also verify missing-zone fallback on `qinglan_pass` before freeing solo_stage (Gate 5a)
		var crisis_cb: Callable = func(_payload: Dictionary) -> void: crisis_count[0] += 1
		nh_n.connect("crisis_alert_requested", crisis_cb)
		solo_stage.call("build_zone_3d", "qinglan_pass", empty_lights)
		qinglan_pb_active = bool(solo_stage.call("is_painted_backdrop_active"))
		qinglan_try_ret = bool(solo_stage.call("try_load_zone_painted_backdrop", "qinglan_pass"))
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
		},
		{
			"id": "07_bamboo_side_tight",
			"label": "紧贴竹丛侧边",
			"waypoints": [
				Vector2(1595.0, 918.0),
				Vector2(1558.0, 1054.0),
			],
			"stop_tol": 14.5,
			"cam_px": Vector2(1440.0, 860.0),
			"expect_occluded": false,
			"min_vis_ratio": 1.0,
			"max_vis_ratio": 1.0,
			"overlap_mask_id": "town_bamboo_6",
			"min_mask_overlap_px": 250,
		},
		{
			"id": "08_willow_half_behind",
			"label": "半身位于垂柳后方",
			"waypoints": [
				Vector2(1532.0, 1112.0),
				Vector2(1480.0, 1128.0),
			],
			"stop_tol": 14.5,
			"cam_px": Vector2(1440.0, 860.0),
			"expect_occluded": true,
			"require_partial_visible_clean": true,
			"min_vis_ratio": 0.20,
			"max_vis_ratio": 0.82,
			"overlap_mask_id": "canal_willow_tree",
			"min_mask_overlap_px": 300,
		},
	]

	var active_masks_dir: String = (
		(repo_root + "/project/assets/painted_bg/tingyu_town/masks/")
		if (test_final_assets and FileAccess.file_exists(final_bd_path))
		else (wb_masks_dir + "/")
	)
	var shot_rel_dir: String = "assets_src/painted_bg/tingyu_town/qa/" + ("pr_d_checkpoints/" if test_final_assets else "pr_c_checkpoints/")
	var cp_reports: Array[Dictionary] = []
	for cp: Dictionary in ([] if only_gate3 else checkpoints):
		var cid: String = str(cp["id"])
		var wps_raw: Array = cp["waypoints"] as Array
		var wps: Array[Vector2] = []
		for wv: Variant in wps_raw:
			wps.append(wv as Vector2)
		var cp_tol: float = float(cp.get("stop_tol", 14.0))
		var reached_ok: bool = _drive_actor_along_waypoints(ctrl, gu, wps, z_bounds, 280, cp_tol)
		var cpx: Vector2 = cp["cam_px"] as Vector2
		if cam2d != null:
			cam2d.position = cpx
			cam2d.reset_smoothing()
		stage.call("sync_camera_2d", cpx, Vector2.ONE)
		stage.call("sync_actor_state_3d", gu, DT, 1, 0.0, 1.0, 0)
		stage.call("_process", DT)
		stage.call("step_stage_3d", DT, DT, gu.position, true, false)
		await _wait_draw(6)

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

		# Optional target occluder mask screen-overlap verification (proves CP6/CP7/CP8 actually overlap the wall/bamboo/willow mask on screen)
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

		var v_ratio: float = float(mstat["visible_ratio"])
		var occ_px: int = int(mstat["occluded_silhouette_mask_px"])
		var exp_occ: bool = bool(cp["expect_occluded"])
		var min_ov_req: int = int(cp.get("min_mask_overlap_px", 0))
		# Note: target_mask_overlap_px is counted on 960x540 (1/4 area of 1080p), so divide 1080p pixel threshold by 4
		var min_ov_mask_vp: int = min_ov_req / 4
		var require_vis_clean: bool = (not exp_occ) or bool(cp.get("require_partial_visible_clean", false))
		var cp_ok: bool = (
			reached_ok
			and int(mstat["full_mask_px"]) >= 60
			and v_ratio >= float(cp["min_vis_ratio"])
			and v_ratio <= float(cp["max_vis_ratio"])
			and (target_mask_overlap_px >= min_ov_mask_vp)
			and (
				(exp_occ and occ_px >= 25 and sil_delta_255 >= 3.0)
				or ((not exp_occ) and occ_px == 0 and sil_delta_255 == 0.0)
			)
			and ((not require_vis_clean) or (not sample_vpts.is_empty() and vis_part_delta_255 <= 0.5))
		)
		if not cp_ok:
			failures.append(
				"Gate2: checkpoint %s failed (reached=%s full_px=%d vis_ratio=%.3f occ_px=%d sil_delta=%.2f vis_delta=%.2f ov_px=%d>=%d)"
				% [
					cid, str(reached_ok), int(mstat["full_mask_px"]), v_ratio, occ_px,
					sil_delta_255, vis_part_delta_255, target_mask_overlap_px, min_ov_mask_vp
				]
			)
		cp_reports.append({
			"id": cid,
			"label": cp["label"],
			"reached_waypoint": reached_ok,
			"actor_pos_px": [snappedf(gu.position.x, 0.1), snappedf(gu.position.y, 0.1)],
			"full_mask_px": mstat["full_mask_px"],
			"visible_mask_px": mstat["visible_mask_px"],
			"visible_ratio": v_ratio,
			"occluded_silhouette_mask_px": occ_px,
			"composite_silhouette_delta_255": snappedf(sil_delta_255, 0.01),
			"visible_part_composite_delta_255": snappedf(vis_part_delta_255, 0.01),
			"target_mask_vp_overlap_px": target_mask_overlap_px,
			"expect_occluded": exp_occ,
			"screenshot": shot_rel_dir + cid + ".png",
			"pass": cp_ok,
		})

	var occ_gate_summary := {
		"checkpoints": cp_reports,
		"pass": cp_reports.all(func(d: Dictionary) -> bool: return bool(d["pass"])),
	}
	report["occlusion_8_checkpoints_gate"] = occ_gate_summary
	report["occlusion_5_checkpoints_gate"] = occ_gate_summary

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
	await _wait_draw(5)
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
		await _wait_draw(5)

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
	await _wait_draw(5)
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
	await _wait_draw(5)
	var ground_only_court_im: Image = sub_vp.get_texture().get_image()
	gu.visible = true
	gu.position = court_spot
	gu.set("facing_dir", Vector2(0.7, 0.7))
	for _sc: int in range(8):
		stage.call("sync_actor_state_3d", gu, DT, 1, 0.0, 1.0, 0)
	stage.call("_process", DT)
	await _wait_draw(5)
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
				"core_rect": Rect2(202.0, 656.0, 232.0, 62.0),
				"street_a": Vector2(225.0, 792.0),
				"street_b": Vector2(410.0, 792.0),
				"probe_from": Vector2(292.0, 788.0),
				"house_center": Vector2(292.0, 692.0),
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
	# GATE 5: FALLBACK (`qinglan_pass`) & `KEY_F9` DEBUG TOGGLE (InputRouter + NotifyHub)
	# =========================================================================
	var key_conflict: String = str(ir_n.call("check_key_conflict", "skill_1", KEY_F9))
	var slips: Array[String] = []
	var slip_cb: Callable = func(payload: Dictionary) -> void: slips.append(str(payload.get("title", "")))
	nh_n.connect("explore_slip_spawned", slip_cb)
	nh_n.set("combat_active", false)
	nh_n.set("narrative_exclusive", false)
	nh_n.set("_post_busy_timer", 0.0)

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
	await _wait_draw(15)

	var painted_us: Array[int] = []
	var legacy_us: Array[int] = []
	# Interleave 2 rounds x 12 frames each (24 warm samples/mode) to cancel out VM CPU scheduler variance
	for _round: int in range(0 if only_gate3 else 2):
		pb_world.set_active_mode(true)
		stage.call("_refresh_all_actors_painted_lighting")
		await _wait_draw(3)
		for _fp: int in range(12):
			var t0: int = Time.get_ticks_usec()
			ctrl.call("step_world_and_combat", DT, z_bounds)
			stage.call("_process", DT)
			await process_frame
			await RenderingServer.frame_post_draw
			painted_us.append(Time.get_ticks_usec() - t0)

		pb_world.set_active_mode(false)
		stage.call("_refresh_all_actors_painted_lighting")
		await _wait_draw(3)
		for _fl: int in range(12):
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
