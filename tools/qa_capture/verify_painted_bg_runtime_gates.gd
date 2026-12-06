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
	max_frames_per_leg: int = 260
) -> bool:
	var all_reached: bool = true
	for wp: Vector2 in waypoints:
		gu.set("has_move_waypoint", true)
		gu.set("move_waypoint", wp)
		var reached: bool = false
		for _f: int in range(max_frames_per_leg):
			ctrl.call("step_world_and_combat", DT, z_bounds)
			if gu.position.distance_to(wp) <= 14.0:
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
	for y: int in range(h):
		for x: int in range(w):
			var fm: float = full_img.get_pixel(x, y).r
			if fm > 0.45:
				full_px += 1
				var vm: float = vis_img.get_pixel(x, y).r
				if vm > 0.45:
					vis_px += 1
				if (fm - vm) > 0.35:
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
	}


func _measure_actor_style_integration(
	with_actor_img: Image,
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

	# 1) Torso brightness, primary garment saturation & 1:1 cloth hue coherence (B.2 zero camo blotches)
	var torso_sum: float = 0.0
	var torso_cnt: int = 0
	var char_sat_sum: float = 0.0
	var char_sat_cnt: int = 0
	var hue_rads: PackedFloat32Array = PackedFloat32Array()
	var sin_h_sum: float = 0.0
	var cos_h_sum: float = 0.0
	for py_i: int in range(cy - 58, cy - 22):
		for px_i: int in range(cx - 13, cx + 14):
			if has_m:
				var mx: int = clampi(int(floor((float(px_i) + 0.5) / float(w) * float(mw))), 0, mw - 1)
				var my: int = clampi(int(floor((float(py_i) + 0.5) / float(h) * float(mh))), 0, mh - 1)
				if full_mask_img.get_pixel(mx, my).r < 0.78:
					continue
			else:
				var cg_t: Color = ground_only_img.get_pixel(px_i, py_i)
				var ca_t0: Color = with_actor_img.get_pixel(px_i, py_i)
				var dt0: float = maxf(absf(ca_t0.r - cg_t.r), maxf(absf(ca_t0.g - cg_t.g), absf(ca_t0.b - cg_t.b))) * 255.0
				if dt0 < 9.0:
					continue
			var col_t: Color = with_actor_img.get_pixel(px_i, py_i)
			var lm_t: float = (0.299 * col_t.r + 0.587 * col_t.g + 0.114 * col_t.b) * 255.0
			# Exclude dark ink outline / black hair / sword scabbard (< 42/255) so we measure garment cloth surface
			if lm_t < 42.0:
				continue
			torso_sum += lm_t
			torso_cnt += 1
			var tmax: float = maxf(col_t.r, maxf(col_t.g, col_t.b))
			var tmin: float = minf(col_t.r, minf(col_t.g, col_t.b))
			if tmax > 0.08:
				var tsat: float = (tmax - tmin) / tmax
				if tsat > 0.04:
					char_sat_sum += tsat
					char_sat_cnt += 1
				# Sample pure mid-torso cloth pixels (exclude V-neck skin collar & upper-back sword hilt by using cx-7..cx+7, cy-46..cy-26)
				if tsat > 0.09 and px_i >= cx - 7 and px_i <= cx + 7 and py_i >= cy - 46 and py_i <= cy - 26:
					var h_rad: float = col_t.h * TAU
					hue_rads.append(h_rad)
					sin_h_sum += sin(h_rad)
					cos_h_sum += cos(h_rad)

	var cloth_hue_std_deg: float = 0.0
	var cloth_camo_blotch_pct: float = 0.0
	if hue_rads.size() >= 8:
		var mean_h: float = atan2(sin_h_sum, cos_h_sum)
		var sq_sum: float = 0.0
		var outlier_cnt: int = 0
		for hr: float in hue_rads:
			var d_deg: float = absf(rad_to_deg(wrapf(hr - mean_h, -PI, PI)))
			sq_sum += d_deg * d_deg
			if d_deg > 42.0:
				outlier_cnt += 1
		cloth_hue_std_deg = sqrt(sq_sum / float(hue_rads.size()))
		cloth_camo_blotch_pct = float(outlier_cnt) * 100.0 / float(hue_rads.size())

	# 2) Surrounding unshadowed ground brightness (from ground_only_img on left/right of feet)
	var gnd_sum: float = 0.0
	var gnd_cnt: int = 0
	for off_x: int in [-52, 52]:
		for py_g: int in range(cy - 14, cy + 14, 4):
			for px_g: int in range(cx + off_x - 12, cx + off_x + 13, 4):
				var col_g: Color = ground_only_img.get_pixel(px_g, py_g)
				gnd_sum += (0.299 * col_g.r + 0.587 * col_g.g + 0.114 * col_g.b) * 255.0
				gnd_cnt += 1

	# 3) Comparable surrounding painted backdrop chromatic saturation (520x360 window in ground_only_img)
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
	var char_sat: float = (char_sat_sum / float(char_sat_cnt)) if char_sat_cnt > 0 else 0.0
	var bg_sat: float = (bg_sat_sum / float(bg_sat_cnt)) if bg_sat_cnt >= 25 else fallback_bg_sat
	var sat_rel_diff: float = absf(char_sat - bg_sat) / maxf(0.05, bg_sat)

	# 4) Exact 1080p pixel-diff outer contour check for P0-1.1 inverted-hull ink outline & B.3 interior pinhole check
	var roi_x0: int = cx - 44
	var roi_w: int = 89
	var roi_y0: int = cy - 104
	var roi_h: int = 92 # cy-104 .. cy-13 (strictly above ground contact shadow)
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

	# B.3 Interior pinhole check inside solid central torso column (cx-7..cx+7, cy-54..cy-26): detects Bayer dither discard holes without false-firing on arm-waist air gap
	var opaque_pinhole_px: int = 0
	for py_p: int in range(cy - 54, cy - 26):
		for px_in: int in range(cx - 7, cx + 8):
			var ca_in: Color = with_actor_img.get_pixel(px_in, py_p)
			var cg_in: Color = ground_only_img.get_pixel(px_in, py_p)
			var d_in: float = maxf(absf(ca_in.r - cg_in.r), maxf(absf(ca_in.g - cg_in.g), absf(ca_in.b - cg_in.b))) * 255.0
			if d_in < 3.5:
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
	for py_cs: int in range(cy - 3, cy + 9):
		for px_cs: int in range(cx - 14, cx + 15):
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
		"torso_luma_255": snappedf(t_luma, 0.1),
		"ground_luma_255": snappedf(g_luma, 0.1),
		"torso_to_ground_ratio": snappedf(ratio, 0.001),
		"char_primary_sat": snappedf(char_sat, 0.001),
		"backdrop_comparable_sat": snappedf(bg_sat, 0.001),
		"sat_rel_diff": snappedf(sat_rel_diff, 0.001),
		"cloth_hue_std_deg": snappedf(cloth_hue_std_deg, 0.1),
		"cloth_camo_blotch_pct": snappedf(cloth_camo_blotch_pct, 0.01),
		"opaque_pinhole_px": opaque_pinhole_px,
		"contour_px": contour_px,
		"ink_outline_px": ink_outline_px,
		"ink_outline_coverage": snappedf(outline_cov, 0.001),
		"contact_shadow_px": contact_cnt,
		"contact_shadow_drop_255": snappedf(contact_drop_255, 0.1),
		"directional_shadow_px": dir_cnt,
		"directional_shadow_drop_255": snappedf(dir_drop_255, 0.1),
	}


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
			"min_vis_ratio": 0.88,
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
			"min_vis_ratio": 0.88,
			"max_vis_ratio": 1.0,
		},
	]

	var shot_rel_dir: String = "assets_src/painted_bg/tingyu_town/qa/" + ("pr_d_checkpoints/" if test_final_assets else "pr_c_checkpoints/")
	var cp_reports: Array[Dictionary] = []
	for cp: Dictionary in ([] if only_gate3 else checkpoints):
		var cid: String = str(cp["id"])
		var wps_raw: Array = cp["waypoints"] as Array
		var wps: Array[Vector2] = []
		for wv: Variant in wps_raw:
			wps.append(wv as Vector2)
		var reached_ok: bool = _drive_actor_along_waypoints(ctrl, gu, wps, z_bounds, 280)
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
		var raw_sub_im: Image = sub_vp.get_texture().get_image()
		var shot_path: String = shots_dir + "/" + cid + ".png"
		comp_im.save_png(shot_path)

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
		var sil_delta_255: float = sil_delta_sum / maxf(1.0, float(sample_pts.size()))

		var v_ratio: float = float(mstat["visible_ratio"])
		var occ_px: int = int(mstat["occluded_silhouette_mask_px"])
		var exp_occ: bool = bool(cp["expect_occluded"])
		var cp_ok: bool = (
			reached_ok
			and int(mstat["full_mask_px"]) >= 20
			and v_ratio >= float(cp["min_vis_ratio"])
			and v_ratio <= float(cp["max_vis_ratio"])
			and ((not exp_occ) or (occ_px >= 10 and sil_delta_255 >= 3.0))
		)
		if not cp_ok:
			failures.append(
				"Gate2: checkpoint %s failed (reached=%s full_px=%d vis_ratio=%.3f occ_px=%d sil_delta=%.2f)"
				% [cid, str(reached_ok), int(mstat["full_mask_px"]), v_ratio, occ_px, sil_delta_255]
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
			"expect_occluded": exp_occ,
			"screenshot": shot_rel_dir + cid + ".png",
			"pass": cp_ok,
		})

	report["occlusion_5_checkpoints_gate"] = {
		"checkpoints": cp_reports,
		"pass": cp_reports.all(func(d: Dictionary) -> bool: return bool(d["pass"])),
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
		if only_gate3:
			actor_im_p.get_region(Rect2i(840, 400, 240, 240)).save_png(shots_dir + "/gate3_" + pid + ".png")
		var pstat: Dictionary = _measure_actor_style_integration(
			actor_im_p,
			ground_only_street_im,
			vp_f_p.get_texture().get_image() if vp_f_p != null else null,
			pb_world.get_ref_chromatic_sat()
		)
		var pratio: float = float(pstat["torso_to_ground_ratio"])
		var psat_diff: float = float(pstat["sat_rel_diff"])
		var pout_px: int = int(pstat["ink_outline_px"])
		var pout_cov: float = float(pstat["ink_outline_coverage"])
		var pcs_drop: float = float(pstat["contact_shadow_drop_255"])
		var pds_drop: float = float(pstat["directional_shadow_drop_255"])
		var pcamo: float = float(pstat["cloth_camo_blotch_pct"])
		var phue_std: float = float(pstat["cloth_hue_std_deg"])
		var ppinholes: int = int(pstat["opaque_pinhole_px"])
		var pok: bool = (
			pratio >= 0.60
			and pratio <= 0.85
			and psat_diff <= 0.20
			and pout_px >= 60
			and pout_cov >= 0.45
			and pcs_drop >= 8.0
			and pds_drop >= 8.0
			and pcamo <= 2.0
			and phue_std <= 18.0
			and ppinholes == 0
		)
		pstat["pass"] = pok
		party_metrics[pid] = pstat
		if not pok:
			all_party_ok = false
			failures.append(
				"Gate3(%s): style integration failed (ratio=%.3f [0.60..0.85], sat_diff=%.3f <=0.20, camo=%.2f%%/%.1fdeg, pinholes=%d, outline=%dpx/%.2f, c_shd=%.1f, d_shd=%.1f)"
				% [pid, pratio, psat_diff, pcamo, phue_std, ppinholes, pout_px, pout_cov, pcs_drop, pds_drop]
			)
	if party_metrics.size() < 3:
		all_party_ok = false
		failures.append("Gate3: expected 3 party heroes (gu/shen/pei), got %d" % party_metrics.size())

	# B.2 & B.3: Verify low-chroma townsfolk NPC (`npc_peddler` with modulate.a=0.96) has zero camo blotches & zero dither pinholes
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
	var ped_im: Image = sub_vp.get_texture().get_image()
	if only_gate3:
		ped_im.get_region(Rect2i(840, 400, 240, 240)).save_png(shots_dir + "/gate3_npc_peddler.png")
	var ped_stat: Dictionary = _measure_actor_style_integration(
		ped_im,
		ground_only_street_im,
		null,
		pb_world.get_ref_chromatic_sat()
	)
	var ped_ok: bool = (
		float(ped_stat["torso_to_ground_ratio"]) >= 0.60
		and float(ped_stat["torso_to_ground_ratio"]) <= 0.85
		and float(ped_stat["char_primary_sat"]) <= float(ped_stat["backdrop_comparable_sat"]) * 1.20
		and float(ped_stat["cloth_camo_blotch_pct"]) <= 2.0
		and float(ped_stat["cloth_hue_std_deg"]) <= 18.0
		and int(ped_stat["opaque_pinhole_px"]) == 0
		and int(ped_stat["ink_outline_px"]) >= 50
	)
	ped_stat["pass"] = ped_ok
	if not ped_ok:
		all_party_ok = false
		failures.append(
			"Gate3(npc_peddler): failed (ratio=%.3f, sat=%.3f, camo=%.2f%%/%.1fdeg, pinholes=%d)"
			% [
				float(ped_stat["torso_to_ground_ratio"]),
				float(ped_stat["char_primary_sat"]),
				float(ped_stat["cloth_camo_blotch_pct"]),
				float(ped_stat["cloth_hue_std_deg"]),
				int(ped_stat["opaque_pinhole_px"]),
			]
		)
	var ped_map: Dictionary = stage.get("actor_3d_map") as Dictionary
	var ped_iid: int = ped_test.get_instance_id()
	if ped_map.has(ped_iid):
		var ped_a3: Node = ped_map[ped_iid] as Node
		if is_instance_valid(ped_a3):
			ped_a3.queue_free()
		ped_map.erase(ped_iid)
	ped_test.queue_free()
	await process_frame

	# Also verify Yaolu courtyard ratio for Gu Changqing ([0.60, 0.85])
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
	for _sc: int in range(8):
		stage.call("sync_actor_state_3d", gu, DT, 1, 0.0, 1.0, 0)
	stage.call("_process", DT)
	await _wait_draw(5)
	var m_vps_c: Dictionary = pb_world.get_mask_viewports()
	var vp_f_c: SubViewport = m_vps_c.get("full", null) as SubViewport
	var luma_courtyard: Dictionary = _measure_actor_style_integration(
		sub_vp.get_texture().get_image(),
		ground_only_court_im,
		vp_f_c.get_texture().get_image() if vp_f_c != null else null,
		pb_world.get_ref_chromatic_sat()
	)
	var r_court: float = float(luma_courtyard["torso_to_ground_ratio"])
	if r_court < 0.60 or r_court > 0.85 or float(luma_courtyard["cloth_camo_blotch_pct"]) > 2.0 or int(luma_courtyard["opaque_pinhole_px"]) > 0:
		all_party_ok = false
		failures.append(
			"Gate3(gu_courtyard): ratio %.3f [0.60..0.85], camo=%.2f%%, pinholes=%d"
			% [r_court, float(luma_courtyard["cloth_camo_blotch_pct"]), int(luma_courtyard["opaque_pinhole_px"])]
		)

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
