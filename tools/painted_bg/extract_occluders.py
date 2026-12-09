#!/usr/bin/env python3
"""CP-03 / Painted Backdrop Spike: GrabCut Occluder & Static Interactable Mask Extractor.

Implements Spec Section 2.7, 3 & 4 (`extract_occluders.py`):
- Reads `backdrop.png` (or temporary whitebox `color.png`), whitebox `id.png`, and `id_legend.json`.
- For each occluder object (`is_occluder == true`):
  1. Initializes a GrabCut trimap from the exact whitebox `id.png` region with bounded lateral
     expansion (`<= 8 px`) so masks snap to painted silhouette edges without bleeding onto roads.
  2. Saves 2400x1400 grayscale mask PNG `masks/<object_id>.png` and computes `mask_top_py` +
     `baseline_px` polyline.
- When `--include-painted-interactables` is enabled (P0-2a static interactables painted into backdrop):
  1. Extracts per-interactable refined masks `masks/interact_<id>.png` and builds a compact combined
     `masks/interact_id_lut.png` (`R = index * 32`, `G = 2.5px anti-aliased rim ring`, `B = soft fill`)
     for hover/proximity/Alt mineral rim-glow highlight in `painted_projection.gdshader`.
  2. Registers tall standing interactables (`yaolu_alchemy`, `yaolu_shop`, `stele_tingyu_gate`) as
     vertical `"card"` occluder proxies so characters walking behind them are depth-occluded.
- Exports dynamic overlay masks (`masks/canal_water.png`, `masks/lanterns.png`, `masks/canopy.png`)
  with daytime rain lantern flicker restricted strictly to Yaolu & Tea Pavilion (Spec 2.6 / R3 P2).
"""

from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
import sys
from typing import Any

import cv2
import numpy as np
from PIL import Image

# R3 P2: Daytime rain lantern/hearth flicker restricted ONLY to Tea Pavilion & Yaolu (folk houses unlit)
TINGYU_FLICKER_SPOTS_PX: list[tuple[int, int, int, str]] = [
    (606, 658, 34, "tea_pavilion_lantern"),
    (1136, 718, 34, "yaolu_gate_lantern"),
    (1245, 512, 32, "yaolu_hall_lantern"),
    (1385, 642, 44, "cauldron_fire_01"),
]

# R3.1 P0-2a: Static interactables painted directly into Tingyu Town backdrop
TINGYU_PAINTED_INTERACTABLES: list[dict[str, Any]] = [
    {
        "id": "peddler_stall",
        "index": 1,
        "center_px": [852, 908],
        "bbox_px": [786, 862, 922, 954],
        "core_axes_px": [46, 26],
        "is_card_occluder": False,
    },
    {
        "id": "yaolu_alchemy",
        "index": 2,
        "center_px": [1405, 600],
        "bbox_px": [1354, 528, 1456, 652],
        "core_axes_px": [30, 38],
        "is_card_occluder": True,
        "baseline_px": [[1362, 634], [1448, 634]],
    },
    {
        "id": "yaolu_shop",
        "index": 3,
        "center_px": [1228, 602],
        "bbox_px": [1182, 560, 1276, 640],
        "core_axes_px": [38, 25],
        "is_card_occluder": True,
        "baseline_px": [[1184, 604], [1254, 632], [1274, 614]],
    },
    {
        "id": "yaolu_discarded_pill",
        "index": 4,
        "center_px": [1572, 550],
        "bbox_px": [1534, 516, 1610, 584],
        "core_axes_px": [22, 18],
        "is_card_occluder": False,
    },
    {
        "id": "herb_town_1",
        "index": 5,
        "center_px": [1525, 990],
        "bbox_px": [1488, 952, 1564, 1022],
        "core_axes_px": [22, 18],
        "is_card_occluder": False,
    },
    {
        "id": "town_alley_culprit",
        "index": 6,
        "center_px": [1618, 1082],
        "bbox_px": [1574, 1038, 1666, 1120],
        "core_axes_px": [28, 22],
        "is_card_occluder": False,
    },
    {
        "id": "stele_tingyu_gate",
        "index": 7,
        "center_px": [1900, 728],
        "bbox_px": [1870, 682, 1930, 778],
        "core_axes_px": [18, 38],
        "is_card_occluder": True,
        "baseline_px": [[1877, 770], [1923, 770]],
    },
]

# Zone 2 (qinglan_pass) lantern flicker spots (measured directly from backdrop_graded_r2.png)
QINGLAN_PASS_FLICKER_SPOTS_PX: list[tuple[int, int, int, str]] = [
    (844, 800, 30, "pass_lantern_west"),
    (1540, 638, 30, "pass_lantern_east"),
    (1667, 385, 34, "temple_lantern_1"),
    (1822, 405, 32, "temple_lantern_2"),
    (1946, 411, 32, "temple_lantern_3"),
    (2103, 399, 34, "temple_lantern_4"),
]

# Zone 2 (qinglan_pass) permanent static interactable painted into backdrop (opaque lotus stele)
QINGLAN_PASS_PAINTED_INTERACTABLES: list[dict[str, Any]] = [
    {
        "id": "stele_temple_courtyard",
        "index": 1,
        "center_px": [1695, 563],
        "bbox_px": [1663, 508, 1728, 618],
        "core_axes_px": [26, 48],
        "is_card_occluder": True,
        "baseline_px": [[1664, 614], [1728, 614]],
        "diff_patch_before": "assets_src/painted_bg/qinglan_pass/gen/r2_patches/stele_patch_input.png",
        "diff_patch_after": "assets_src/painted_bg/qinglan_pass/gen/r2_patches/stele_patch_v02.png",
        "diff_patch_origin": [1480, 420],
    },
]

# Zone 3 (cangmu_cave) 3 bronze beast brazier ember flicker spots (measured directly from backdrop_graded_r2.png)
CANGMU_CAVE_FLICKER_SPOTS_PX: list[tuple[int, int, int, str]] = [
    (380, 943, 38, "cave_brazier_west_0"),
    (594, 898, 38, "cave_brazier_west_1"),
    (1832, 333, 40, "cave_brazier_altar_2"),
]

# Zone 3 (cangmu_cave) two permanent static spirit steles painted into backdrop (opaque mossy lotus steles)
CANGMU_CAVE_PAINTED_INTERACTABLES: list[dict[str, Any]] = [
    {
        "id": "stele_cave_mid",
        "index": 1,
        "center_px": [1292, 706],
        "bbox_px": [1248, 636, 1340, 774],
        "core_axes_px": [34, 60],
        "is_card_occluder": True,
        "baseline_px": [[1254, 766], [1328, 766]],
        "diff_patch_before": "assets_src/painted_bg/cangmu_cave/gen/r2_patches/stele_cave_mid_input.png",
        "diff_patch_after": "assets_src/painted_bg/cangmu_cave/gen/r2_patches/stele_cave_mid_v01.png",
        "diff_patch_origin": [1090, 525],
    },
    {
        "id": "stele_wolf_altar",
        "index": 2,
        "center_px": [1652, 456],
        "bbox_px": [1620, 408, 1684, 502],
        "core_axes_px": [24, 42],
        "is_card_occluder": True,
        "baseline_px": [[1624, 498], [1678, 498]],
        "diff_patch_before": "assets_src/painted_bg/cangmu_cave/gen/r2_patches/stele_wolf_altar_input.png",
        "diff_patch_after": "assets_src/painted_bg/cangmu_cave/gen/r2_patches/stele_wolf_altar_v01.png",
        "diff_patch_origin": [1450, 305],
    },
]


def refine_mask_grabcut(
    bgr_full: np.ndarray,
    init_mask_u8: np.ndarray,
    pad: int = 24,
    iters: int = 3,
    max_expand_px: int = 8,
) -> np.ndarray:
    """Refine binary object mask (0/255) to painted edges using cv2.grabCut with bounded lateral expansion."""
    ys, xs = np.where(init_mask_u8 > 0)
    if len(xs) < 48:
        return init_mask_u8
    h, w = init_mask_u8.shape
    x0 = max(0, int(xs.min()) - pad)
    y0 = max(0, int(ys.min()) - pad)
    x1 = min(w, int(xs.max()) + pad + 1)
    y1 = min(h, int(ys.max()) + pad + 1)

    roi_bgr = bgr_full[y0:y1, x0:x1]
    roi_m = (init_mask_u8[y0:y1, x0:x1] > 0).astype(np.uint8)

    k_core = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9))
    k_bound = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (max_expand_px * 2 + 1, max_expand_px * 2 + 1))

    definite_fg = cv2.erode(roi_m, k_core, iterations=1)
    allowed_band = cv2.dilate(roi_m, k_bound, iterations=1)

    gc_mask = np.full(roi_m.shape, cv2.GC_BGD, dtype=np.uint8)
    gc_mask[allowed_band > 0] = cv2.GC_PR_BGD
    gc_mask[roi_m > 0] = cv2.GC_PR_FGD
    gc_mask[definite_fg > 0] = cv2.GC_FGD

    if not (
        np.any((gc_mask == cv2.GC_FGD) | (gc_mask == cv2.GC_PR_FGD))
        and np.any((gc_mask == cv2.GC_BGD) | (gc_mask == cv2.GC_PR_BGD))
    ):
        return init_mask_u8

    bgd_model = np.zeros((1, 65), np.float64)
    fgd_model = np.zeros((1, 65), np.float64)
    try:
        cv2.grabCut(roi_bgr, gc_mask, None, bgd_model, fgd_model, iters, cv2.GC_INIT_WITH_MASK)
        refined_roi = np.where(
            ((gc_mask == cv2.GC_FGD) | (gc_mask == cv2.GC_PR_FGD)) & (allowed_band > 0),
            255,
            0,
        ).astype(np.uint8)
        orig_area = max(1, int(roi_m.sum()))
        new_area = int((refined_roi > 0).sum())
        if new_area < orig_area * 0.50 or new_area > orig_area * 1.35:
            refined_roi = roi_m * 255
    except cv2.error:
        refined_roi = roi_m * 255

    out = np.zeros_like(init_mask_u8)
    out[y0:y1, x0:x1] = refined_roi
    return out


def extract_painted_interactable_mask(bgr_full: np.ndarray, spec: dict[str, Any]) -> np.ndarray:
    """Extract clean silhouette mask of a painted static interactable inside its gameplay bbox."""
    h, w = bgr_full.shape[:2]
    bx0, by0, bx1, by1 = [int(v) for v in spec["bbox_px"]]
    if spec.get("diff_patch_before") and spec.get("diff_patch_after"):
        repo_root = Path(__file__).resolve().parents[2]
        pb = repo_root / str(spec["diff_patch_before"])
        pa = repo_root / str(spec["diff_patch_after"])
        if pb.is_file() and pa.is_file():
            ox, oy = [int(v) for v in spec.get("diff_patch_origin", [0, 0])]
            arr_b = np.asarray(Image.open(pb).convert("RGB"), dtype=np.float32)
            arr_a = np.asarray(Image.open(pa).convert("RGB"), dtype=np.float32)
            lx0, ly0 = max(0, bx0 - ox), max(0, by0 - oy)
            lx1, ly1 = min(arr_b.shape[1], bx1 - ox), min(arr_b.shape[0], by1 - oy)
            sub_b = arr_b[ly0:ly1, lx0:lx1]
            sub_a = arr_a[ly0:ly1, lx0:lx1]
            d = np.linalg.norm(sub_b - sub_a, axis=2)
            is_shadow = (sub_a[:, :, 1] > sub_a[:, :, 2] + 8) & (sub_a.mean(axis=2) < sub_b.mean(axis=2) - 8) & (d < 52)
            fg = ((d > 26.0) & (~is_shadow)).astype(np.uint8) * 255
            fg = cv2.morphologyEx(fg, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)))
            fg = cv2.morphologyEx(fg, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5)))
            nl, labels, stats, _ = cv2.connectedComponentsWithStats(fg)
            if nl > 1:
                best = 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA]))
                fg = (labels == best).astype(np.uint8) * 255
            cnts, hier = cv2.findContours(fg, cv2.RETR_CCOMP, cv2.CHAIN_APPROX_SIMPLE)
            if hier is not None:
                for ci, c in enumerate(cnts):
                    if hier[0][ci][3] >= 0:
                        cv2.drawContours(fg, [c], -1, 255, -1)
            out = np.zeros((h, w), dtype=np.uint8)
            out[oy + ly0 : oy + ly1, ox + lx0 : ox + lx1] = fg
            return out

    cx, cy = [int(v) for v in spec["center_px"]]
    ax, ay = [int(v) for v in spec["core_axes_px"]]

    pad = 24
    x0 = max(0, bx0 - pad)
    y0 = max(0, by0 - pad)
    x1 = min(w, bx1 + pad)
    y1 = min(h, by1 + pad)

    roi_bgr = bgr_full[y0:y1, x0:x1]
    rh, rw = roi_bgr.shape[:2]
    gc_mask = np.full((rh, rw), cv2.GC_BGD, dtype=np.uint8)

    # Probable foreground inside bbox; definite foreground inside central core ellipse
    gc_mask[by0 - y0 : by1 - y0, bx0 - x0 : bx1 - x0] = cv2.GC_PR_BGD
    prob_ell = np.zeros((rh, rw), dtype=np.uint8)
    cv2.ellipse(prob_ell, (cx - x0, cy - y0), (int(ax * 1.42), int(ay * 1.36)), 0, 0, 360, 255, -1)
    gc_mask[prob_ell > 0] = cv2.GC_PR_FGD

    core_ell = np.zeros((rh, rw), dtype=np.uint8)
    cv2.ellipse(core_ell, (cx - x0, cy - y0), (max(6, int(ax * 0.62)), max(6, int(ay * 0.62))), 0, 0, 360, 255, -1)
    gc_mask[core_ell > 0] = cv2.GC_FGD

    bgd_model = np.zeros((1, 65), np.float64)
    fgd_model = np.zeros((1, 65), np.float64)
    fallback_ell = np.zeros((rh, rw), dtype=np.uint8)
    cv2.ellipse(fallback_ell, (cx - x0, cy - y0), (ax, ay), 0, 0, 360, 255, -1)

    try:
        cv2.grabCut(roi_bgr, gc_mask, None, bgd_model, fgd_model, 4, cv2.GC_INIT_WITH_MASK)
        raw_fg = np.where((gc_mask == cv2.GC_FGD) | (gc_mask == cv2.GC_PR_FGD), 255, 0).astype(np.uint8)
        # Keep only components overlapping core_ell and smooth jagged 1px spurs
        num_l, labels = cv2.connectedComponents(raw_fg)
        keep_ids = set(np.unique(labels[core_ell > 0])) - {0}
        fg_clean = np.isin(labels, list(keep_ids)).astype(np.uint8) * 255
        fg_clean = cv2.morphologyEx(fg_clean, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5)))
        ref_area = max(1, int((fallback_ell > 0).sum()))
        got_area = int((fg_clean > 0).sum())
        if got_area < ref_area * 0.35 or got_area > ref_area * 2.35:
            fg_clean = fallback_ell
    except cv2.error:
        fg_clean = fallback_ell

    out = np.zeros((h, w), dtype=np.uint8)
    out[y0:y1, x0:x1] = fg_clean
    return out


def load_wb_elevation_and_z(
    wb_dir: Path,
    raw_by_id: dict[str, np.ndarray],
) -> tuple[np.ndarray | None, np.ndarray | None]:
    """Decode 3D world height h_3d (m) and ground-equivalent Z_px (at y=0) from whitebox depth16.png."""
    dep_path = wb_dir / "depth16.png"
    if not dep_path.is_file():
        return None, None
    dep16 = np.asarray(Image.open(dep_path), dtype=np.float64)
    if dep16.shape[:2] != (1400, 2400):
        return None, None

    sin35 = float(np.sin(np.radians(35.0)))
    cos35 = float(np.cos(np.radians(35.0)))
    d_m = 10.0 + (dep16 / 65535.0) * (60.0 - 10.0)
    slope = (1.0 / 62.0) * (cos35 / sin35)
    y_grid = np.arange(1400, dtype=np.float64)[:, None]

    tg_mask = raw_by_id.get("terrain_ground")
    d_intercept = float(d_m[795, 1080] + 795.0 * slope)
    if tg_mask is not None:
        tg_mid = (tg_mask > 127) & (y_grid >= 650.0) & (y_grid <= 950.0)
        if int(tg_mid.sum()) >= 500:
            y_bcast = np.broadcast_to(y_grid, d_m.shape)
            d_intercept = float(np.median(d_m[tg_mid] + y_bcast[tg_mid] * slope))

    d_flat = d_intercept - y_grid * slope
    h_3d = (d_flat - d_m) * sin35
    z_px = y_grid + h_3d * (62.0 * cos35)
    return h_3d, z_px


def subtract_walkable_steps_and_plinths(
    oid: str,
    cat: str,
    mask_u8: np.ndarray,
    raw_wb_u8: np.ndarray,
    h_3d: np.ndarray | None,
    z_px: np.ndarray | None,
    orig_baseline: list[Any],
) -> tuple[np.ndarray, list[list[float]]]:
    """G2/G3: Exclude walkable steps/plinths from masks and derive elevation-corrected ground baseline."""
    if h_3d is None or cat != "building":
        return mask_u8, orig_baseline

    out = mask_u8.copy()
    h, w = out.shape
    ys_m, xs_m = np.where(out > 127)
    if len(xs_m) == 0:
        return out, orig_baseline

    x0 = max(0, int(xs_m.min()))
    x1 = min(w - 1, int(xs_m.max()))

    # Vertical wall/pillar band sitting above low stone plinths/steps (2-step plinths <= 0.46m; Yaolu Main Hall 3-step slab <= 0.571m)
    wall_wb = (raw_wb_u8 > 127) & (h_3d >= 0.49) & (h_3d <= 2.35)
    low_wb = (raw_wb_u8 > 127) & (h_3d < 0.49)
    low_contact_max_h = 0.82
    if oid == "wayside_earth_shrine":
        # Shrine plinth is 0.36m, shrine body starts at 0.38m above ground
        wall_wb = (raw_wb_u8 > 127) & (h_3d >= 0.42) & (h_3d <= 2.10)
        low_wb = (raw_wb_u8 > 127) & (h_3d < 0.42)
    elif oid == "yaolu_main_hall":
        wall_wb = (raw_wb_u8 > 127) & (h_3d >= 0.60) & (h_3d <= 2.35)
        low_wb = (raw_wb_u8 > 127) & (h_3d < 0.60)
        low_contact_max_h = 0.92
    elif oid == "ruined_mountain_temple":
        wall_wb = (raw_wb_u8 > 127) & (h_3d >= 0.56) & (h_3d <= 2.35)
        low_wb = (raw_wb_u8 > 127) & (h_3d < 0.56)
        low_contact_max_h = 0.90

    low_contact = (raw_wb_u8 > 127) & (h_3d <= low_contact_max_h)
    grounded_cols_x: list[int] = []
    grounded_cols_y: list[int] = []
    wall_cols_x: list[int] = []
    wall_cols_y: list[int] = []
    for x in range(x0, x1 + 1):
        wy = np.where(wall_wb[:, x])[0]
        if len(wy) >= 2:
            wall_cols_x.append(x)
            wall_cols_y.append(int(wy.max()))
            if bool(np.any(low_contact[:, x])):
                grounded_cols_x.append(x)
                grounded_cols_y.append(int(wy.max()))

    if len(grounded_cols_x) >= 6:
        wall_cols_x = grounded_cols_x
        wall_cols_y = grounded_cols_y

    if len(wall_cols_x) < 6:
        return out, orig_baseline

    # Median-smooth wall bottom contour across 9px window to suppress tiny door-frame gaps
    wx_arr = np.array(wall_cols_x, dtype=np.int32)
    wy_arr = np.array(wall_cols_y, dtype=np.float64)
    wy_smooth = np.empty_like(wy_arr)
    for i in range(len(wx_arr)):
        lo = max(0, i - 4)
        hi = min(len(wx_arr), i + 5)
        wy_smooth[i] = float(np.median(wy_arr[lo:hi]))

    # Propagate wall baseline across side gable overhangs (columns outside wall_cols interpolate from nearest wall)
    cut_y_by_x = np.full(w, -1.0, dtype=np.float64)
    min_wx = int(wx_arr[0])
    max_wx = int(wx_arr[-1])
    for x in range(x0, x1 + 1):
        if x < min_wx:
            cut_y_by_x[x] = wy_smooth[0] + 2.0
        elif x > max_wx:
            cut_y_by_x[x] = wy_smooth[-1] + 2.0
        else:
            cut_y_by_x[x] = float(np.interp(float(x), wx_arr, wy_smooth)) + 2.0

    # Zero out mask pixels below the vertical wall/pillar base line wherever walkable steps/plinths protrude
    step_zone = cv2.dilate(low_wb.astype(np.uint8) * 255, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (17, 17))) > 0
    for x in range(x0, x1 + 1):
        yc = int(round(cut_y_by_x[x]))
        if yc < 0 or yc >= h - 1:
            continue
        col_mask = out[:, x] > 127
        ys_c = np.where(col_mask)[0]
        if len(ys_c) == 0:
            continue
        orig_bot = int(ys_c.max())
        # Only trim pixels below yc + 1 when the mask extends onto a step/plinth in front of the wall base
        if orig_bot > yc + 1:
            has_low = bool(np.any(step_zone[yc + 1 : orig_bot + 1, x]))
            if has_low or (x >= min_wx and x <= max_wx):
                out[yc + 1 :, x] = 0
        if oid == "wayside_earth_shrine":
            # Keep right-hand shrine post/plinth shadow from protruding past y=314
            out[315:, x] = 0

    # Remove tiny disconnected debris left below the trimmed contour
    num_l, labels, stats, _ = cv2.connectedComponentsWithStats(out)
    if num_l > 1:
        cleaned = np.zeros_like(out)
        for lbl in range(1, num_l):
            if int(stats[lbl, cv2.CC_STAT_AREA]) >= 64:
                cleaned[labels == lbl] = 255
        out = cleaned

    # Build multi-point baseline_px anchored on G3 elevation-aware z_px = y_screen + 50.79 * h
    ys_new, xs_new = np.where(out > 127)
    if len(xs_new) == 0:
        return mask_u8, orig_baseline

    nx0 = int(xs_new.min())
    nx1 = int(xs_new.max())
    n_pts = 13
    seg_x = np.linspace(float(nx0), float(nx1), n_pts)
    mid_wall_mask = (raw_wb_u8 > 127) & (h_3d >= 0.85) & (h_3d <= 1.95)
    z_samples: list[float | None] = []
    for sx in seg_x:
        ix0 = max(0, int(round(sx)) - 5)
        ix1 = min(w - 1, int(round(sx)) + 5)
        if z_px is not None:
            sub_mid = mid_wall_mask[:, ix0 : ix1 + 1]
            if int(sub_mid.sum()) >= 4:
                z_vals = z_px[:, ix0 : ix1 + 1][sub_mid]
                z_samples.append(float(np.percentile(z_vals, 92)))
                continue
        z_samples.append(None)

    valid_z_idx = [i for i, zv in enumerate(z_samples) if zv is not None]
    if len(valid_z_idx) >= 2:
        interp_z = np.interp(
            seg_x,
            seg_x[valid_z_idx],
            np.array([float(z_samples[i]) for i in valid_z_idx], dtype=np.float64),
        )
        poly_y: list[float] = [float(v) for v in interp_z]
    else:
        poly_y = []
        for sx in seg_x:
            ix0 = max(0, int(round(sx)) - 5)
            ix1 = min(w - 1, int(round(sx)) + 5)
            col_bots: list[int] = []
            for cx_i in range(ix0, ix1 + 1):
                yc_i = np.where(out[:, cx_i] > 127)[0]
                if len(yc_i) > 0:
                    col_bots.append(int(yc_i.max()))
            if col_bots:
                poly_y.append(float(np.median(col_bots)))
            else:
                poly_y.append(float(round(cut_y_by_x[clamp_int(int(round(sx)), x0, x1)])))

    # Smooth outward under side gable overhangs if any sharp > 32 px jump remains
    mid = len(poly_y) // 2
    for il in range(mid - 1, -1, -1):
        if poly_y[il + 1] - poly_y[il] > 32.0:
            poly_y[il] = poly_y[il + 1]
    for ir in range(mid + 1, len(poly_y)):
        if poly_y[ir - 1] - poly_y[ir] > 32.0:
            poly_y[ir] = poly_y[ir - 1]

    new_baseline = [[round(float(seg_x[i]), 1), round(float(poly_y[i]), 1)] for i in range(n_pts)]
    return out, new_baseline


def clamp_int(v: int, lo: int, hi: int) -> int:
    return max(lo, min(hi, v))


def precompute_card_mask_bounds_and_segbots(
    mask_u8: np.ndarray,
    fallback_top_py: int,
    size_x: float = 2400.0,
    smooth_gable: bool = False,
) -> tuple[list[float], list[float]]:
    """Precompute exact runtime mask_bounds_px & 25-sample seg_bots offline so PaintedBackdrop3D skips GPU readback."""
    h, w = mask_u8.shape
    sub = mask_u8[0:h:2, 0:w:2] > 89
    ys, xs = np.where(sub)
    if len(xs) == 0:
        return [0.0, max(0.0, float(fallback_top_py)), 0.0, 0.0], [-1.0] * 25
    min_x = int(xs.min()) * 2
    max_x = int(xs.max()) * 2
    min_y = int(ys.min()) * 2
    max_y = int(ys.max()) * 2
    top_py = float(fallback_top_py) if fallback_top_py >= 0 else float(min_y)
    bounds = [float(min_x), min(top_py, float(min_y)), float(max_x + 2), float(max_y + 2)]

    mx0 = max(0.0, bounds[0] - 3.0)
    mx1 = min(size_x, bounds[2] + 3.0)
    segs = 24
    out = [-1.0] * (segs + 1)
    for i in range(segs + 1):
        cx = mx0 + (mx1 - mx0) * (float(i) / float(segs))
        x0 = clamp_int(int(math.floor(cx - 7.0)), 0, w - 1)
        x1 = clamp_int(int(math.ceil(cx + 7.0)), 0, w - 1)
        bot_y = -1
        for x in range(x0, x1 + 1, 2):
            col = mask_u8[h - 1 : 0 : -2, x]
            hits = np.where(col > 122)[0]
            if len(hits) > 0:
                y_hit = (h - 1) - int(hits[0]) * 2
                if y_hit > bot_y:
                    bot_y = y_hit
        if bot_y >= 0:
            out[i] = float(bot_y)
    last_v = -1.0
    for i in range(segs + 1):
        if out[i] > 0.0:
            last_v = out[i]
        elif last_v > 0.0:
            out[i] = last_v
    last_v = -1.0
    for i in range(segs, -1, -1):
        if out[i] > 0.0:
            last_v = out[i]
        elif last_v > 0.0:
            out[i] = last_v
    if smooth_gable and segs >= 4:
        mid_i = segs // 2
        for il in range(mid_i - 1, -1, -1):
            if out[il + 1] - out[il] > 36.0:
                out[il] = out[il + 1]
        for ir in range(mid_i + 1, segs + 1):
            if out[ir - 1] - out[ir] > 36.0:
                out[ir] = out[ir - 1]
    return bounds, out


def main() -> int:
    ap = argparse.ArgumentParser(description="Extract occluder, interactable & overlay masks + zone JSON config")
    ap.add_argument("--backdrop", required=True, help="Path to 2400x1400 backdrop PNG")
    ap.add_argument("--whitebox-dir", required=True, help="Directory with id.png and id_legend.json")
    ap.add_argument("--masks-dir", required=True, help="Output directory for masks/<id>.png")
    ap.add_argument("--zone-json-out", required=True, help="Output path for zone JSON (e.g. tingyu_town.json)")
    ap.add_argument("--backdrop-res-path", default="res://assets/painted_bg/tingyu_town/backdrop.png")
    ap.add_argument("--masks-rel-prefix", default="masks/")
    ap.add_argument("--skip-grabcut", action="store_true", help="Use exact id.png masks without GrabCut")
    ap.add_argument(
        "--include-painted-interactables",
        action="store_true",
        help="Extract static painted interactable highlight/occluder masks (P0-2a)",
    )
    args = ap.parse_args()

    wb_dir = Path(args.whitebox_dir)
    masks_dir = Path(args.masks_dir)
    masks_dir.mkdir(parents=True, exist_ok=True)

    bgr_full = cv2.imread(str(args.backdrop), cv2.IMREAD_COLOR)
    if bgr_full is None:
        raise FileNotFoundError(f"Missing backdrop: {args.backdrop}")
    if (bgr_full.shape[1], bgr_full.shape[0]) != (2400, 1400):
        bgr_full = cv2.resize(bgr_full, (2400, 1400), interpolation=cv2.INTER_LANCZOS4)

    id_rgb = np.asarray(Image.open(wb_dir / "id.png").convert("RGB"))
    with (wb_dir / "id_legend.json").open("r", encoding="utf-8") as fh:
        legend = json.load(fh)

    occluders_json: list[dict[str, Any]] = []
    canopy_union = np.zeros((1400, 2400), dtype=np.uint8)
    water_union = np.zeros((1400, 2400), dtype=np.uint8)

    id_i16 = id_rgb.astype(np.int16)
    zone_name = legend.get("zone_id", "tingyu_town")
    is_painted_tingyu = (not args.skip_grabcut) and (zone_name == "tingyu_town")

    # Pre-extract raw whitebox masks by object_id for F1 semantic crown merge, building subtraction & G2 step removal
    raw_by_id: dict[str, np.ndarray] = {}
    for obj in legend.get("objects", []):
        oid = obj["object_id"]
        tgt = np.array(obj["id_rgb"], dtype=np.int16)[None, None, :]
        raw_by_id[oid] = np.where(np.max(np.abs(id_i16 - tgt), axis=2) <= 2, 255, 0).astype(np.uint8)

    h_3d, z_px = load_wb_elevation_and_z(wb_dir, raw_by_id)

    # F1: On Tingyu Town's painted backdrop.png, whitebox `town_bamboo_6` was painted as the upper-east
    # bough of `canal_willow_tree` (zero ground bamboo culms), and `yaolu_herb_rack` was not painted.
    # On Qinglan Pass's painted backdrop.png, `pass_temple_sword_mound` east of the temple was left open mossy grass.
    is_painted_qinglan = (not args.skip_grabcut) and (zone_name == "qinglan_pass")
    merged_into_parent: dict[str, str] = {"town_bamboo_6": "canal_willow_tree"} if is_painted_tingyu else {}
    unpainted_props: set[str] = (
        {"yaolu_herb_rack"}
        if is_painted_tingyu
        else ({"pass_temple_sword_mound"} if is_painted_qinglan else set())
    )

    # Pass 1: Refine solid buildings, walls, gatehouses & pavilions first (applying G2 walkable step/plinth subtraction)
    refined_cache: dict[str, np.ndarray] = {}
    baseline_cache: dict[str, list[list[float]]] = {}
    solid_occluder_union = np.zeros((1400, 2400), dtype=np.uint8)
    for obj in legend.get("objects", []):
        oid = obj["object_id"]
        cat = obj.get("category", "")
        if oid in merged_into_parent or oid in unpainted_props:
            continue
        if not obj.get("is_occluder", False):
            continue
        raw_m = raw_by_id[oid]
        if int((raw_m > 0).sum()) < 40:
            continue
        if cat in {"building", "wall", "gatehouse", "pavilion"}:
            ref_m = raw_m if args.skip_grabcut else np.maximum(refine_mask_grabcut(bgr_full, raw_m), raw_m)
            base_poly = obj.get("baseline_px", [[0, 0], [0, 0]])
            if cat in {"building", "wall"}:
                ref_m, base_poly = subtract_walkable_steps_and_plinths(oid, cat, ref_m, raw_m, h_3d, z_px, base_poly)
                baseline_cache[oid] = base_poly
            refined_cache[oid] = ref_m
            solid_occluder_union = np.maximum(solid_occluder_union, ref_m)

    # Map oid -> node_names for forwarding merged children (e.g. TownBamboo_6 -> canal_willow_tree)
    raw_node_names_by_id: dict[str, list[str]] = {
        str(o.get("object_id", "")): [str(n) for n in o.get("node_names", [])]
        for o in legend.get("objects", [])
    }

    for obj in legend.get("objects", []):
        oid = obj["object_id"]
        cat = obj.get("category", "")
        raw_mask = raw_by_id[oid].copy()

        if cat in {"water", "waterfall"}:
            water_union = np.maximum(water_union, raw_mask)

        if oid in merged_into_parent or oid in unpainted_props:
            stale_p = masks_dir / f"{oid}.png"
            if stale_p.exists():
                stale_p.unlink()
            continue

        if not obj.get("is_occluder", False):
            continue

        node_names: list[str] = [str(n) for n in obj.get("node_names", [])]
        if oid.startswith("yaolu_wall_") and not node_names:
            wall_idx = oid.split("_")[-1]
            node_names = [f"YaoluWall_{wall_idx}"]

        for child_oid, parent_oid in merged_into_parent.items():
            if parent_oid == oid and child_oid in raw_by_id:
                raw_mask = np.maximum(raw_mask, raw_by_id[child_oid])
                for cn in raw_node_names_by_id.get(child_oid, []):
                    if cn not in node_names:
                        node_names.append(cn)

        if int((raw_mask > 0).sum()) < 40:
            continue

        # H1: Trees & bamboo MUST use clean painted-mask `"card"` proxies (never perforated 3D foliage cutout cards),
        # while solid structures (including cangmu_cave sculpted banyan roots which have zero foliage cards) retain `"mesh"`.
        proxy_mode = obj.get("default_proxy", "card")
        if oid.startswith("cave_gnarled_root") and len(node_names) > 0:
            cat = "cave_root"
            proxy_mode = "mesh"
        elif cat in {"tree", "bamboo"}:
            proxy_mode = "card"
        elif (
            cat in {"building", "pavilion", "gatehouse", "bridge", "wall", "rockery", "prop"}
            and len(node_names) > 0
        ):
            proxy_mode = "mesh"

        if oid in refined_cache:
            final_mask = refined_cache[oid]
            use_baseline = baseline_cache.get(oid, obj.get("baseline_px", [[0, 0], [0, 0]]))
        else:
            raw_for_refine = raw_mask.copy()
            if cat in {"tree", "bamboo"}:
                # Close leaf-cutout pinholes from whitebox foliage alpha before GrabCut
                k_botany_close = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9))
                closed_botany = cv2.morphologyEx(raw_for_refine, cv2.MORPH_CLOSE, k_botany_close)
                contours_b, hierarchy_b = cv2.findContours(closed_botany, cv2.RETR_CCOMP, cv2.CHAIN_APPROX_SIMPLE)
                if hierarchy_b is not None:
                    for c_idx, cnt_b in enumerate(contours_b):
                        if hierarchy_b[0][c_idx][3] >= 0 and cv2.contourArea(cnt_b) <= 3600.0:
                            cv2.drawContours(closed_botany, [cnt_b], -1, 255, -1)
                raw_for_refine = closed_botany
            final_mask = raw_for_refine if args.skip_grabcut else np.maximum(refine_mask_grabcut(bgr_full, raw_for_refine), raw_for_refine)
            if cat in {"tree", "bamboo"}:
                k_hole = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))
                final_mask = cv2.morphologyEx(final_mask, cv2.MORPH_CLOSE, k_hole)
                # Fill any remaining interior pinholes inside canopy/culm silhouettes
                cnts_f, hier_f = cv2.findContours(final_mask, cv2.RETR_CCOMP, cv2.CHAIN_APPROX_SIMPLE)
                if hier_f is not None:
                    for c_idx, cnt_f in enumerate(cnts_f):
                        if hier_f[0][c_idx][3] >= 0 and cv2.contourArea(cnt_f) <= 3600.0:
                            cv2.drawContours(final_mask, [cnt_f], -1, 255, -1)
                # Subtract adjacent solid building/wall/gatehouse/pavilion mask bleed outside foreground raw whitebox
                final_mask[(solid_occluder_union > 127) & (raw_mask == 0)] = 0
            use_baseline = obj.get("baseline_px", [[0, 0], [0, 0]])

        if cat in {"tree", "bamboo"} and zone_name != "cangmu_cave":
            ys_t, _ = np.where(final_mask > 127)
            if len(ys_t) > 0:
                y_cut = int(ys_t.min() + 0.70 * (ys_t.max() - ys_t.min()))
                canopy_part = final_mask.copy()
                canopy_part[y_cut:, :] = 0
                canopy_part[solid_occluder_union > 127] = 0
                if zone_name == "tingyu_town":
                    canopy_part[95:240, 615:825] = 0  # Keep NW training ground clear of foliage sway
                canopy_union = np.maximum(canopy_union, canopy_part)

        mask_fn = f"{oid}.png"
        Image.fromarray(final_mask, mode="L").save(masks_dir / mask_fn, format="PNG", optimize=True)

        ys_m, xs_m = np.where(final_mask > 127)
        mask_top_py = int(ys_m.min()) if len(ys_m) > 0 else int(obj.get("mask_top_py", 0))
        entry: dict[str, Any] = {
            "id": oid,
            "category": cat,
            "proxy": proxy_mode,
            "node_names": node_names,
            "mask": f"{args.masks_rel_prefix}{mask_fn}",
            "mask_top_py": mask_top_py,
            "baseline_px": use_baseline,
        }
        if proxy_mode == "card" or cat in ("tree", "bamboo", "painted_interactable"):
            mb_c, sb_c = precompute_card_mask_bounds_and_segbots(final_mask, mask_top_py, 2400.0, cat == "building")
            entry["mask_bounds_px"] = mb_c
            entry["mask_seg_bots_24"] = sb_c
        occluders_json.append(entry)

    interactables_json: list[dict[str, Any]] = []
    interact_lut_rel = ""
    if zone_name == "tingyu_town":
        zone_inter_specs = TINGYU_PAINTED_INTERACTABLES
    elif zone_name == "qinglan_pass":
        zone_inter_specs = QINGLAN_PASS_PAINTED_INTERACTABLES
    elif zone_name == "cangmu_cave":
        zone_inter_specs = CANGMU_CAVE_PAINTED_INTERACTABLES
    else:
        zone_inter_specs = []
    if args.include_painted_interactables and zone_inter_specs:
        lut_rgb = np.zeros((1400, 2400, 3), dtype=np.uint8)
        k_outer = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))
        k_inner = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5))
        for ispec in zone_inter_specs:
            iid = str(ispec["id"])
            idx_val = int(ispec["index"])
            imask = extract_painted_interactable_mask(bgr_full, ispec)
            imask_fn = f"interact_{iid}.png"
            Image.fromarray(imask, mode="L").save(masks_dir / imask_fn, format="PNG", optimize=True)

            dil = cv2.dilate(imask, k_outer, iterations=1)
            ero = cv2.erode(imask, k_inner, iterations=1)
            rim = cv2.GaussianBlur(cv2.subtract(dil, ero), (5, 5), 1.1)
            fill_soft = cv2.GaussianBlur(imask, (7, 7), 1.6)
            active_px = dil > 16
            lut_rgb[active_px, 0] = idx_val * 32
            lut_rgb[active_px, 1] = np.maximum(lut_rgb[active_px, 1], rim[active_px])
            lut_rgb[active_px, 2] = np.maximum(lut_rgb[active_px, 2], fill_soft[active_px])

            interactables_json.append(
                {
                    "id": iid,
                    "index": idx_val,
                    "mask": f"{args.masks_rel_prefix}{imask_fn}",
                    "bbox_px": ispec["bbox_px"],
                }
            )

            if bool(ispec.get("is_card_occluder", False)):
                ys_i, _ = np.where(imask > 127)
                top_py_i = int(ys_i.min()) if len(ys_i) > 0 else int(ispec["bbox_px"][1])
                mb_i, sb_i = precompute_card_mask_bounds_and_segbots(imask, top_py_i, 2400.0, False)
                occluders_json.append(
                    {
                        "id": f"painted_{iid}",
                        "category": "painted_interactable",
                        "proxy": "card",
                        "node_names": [],
                        "mask": f"{args.masks_rel_prefix}{imask_fn}",
                        "mask_top_py": top_py_i,
                        "baseline_px": ispec["baseline_px"],
                        "mask_bounds_px": mb_i,
                        "mask_seg_bots_24": sb_i,
                    }
                )

        Image.fromarray(lut_rgb, mode="RGB").save(masks_dir / "interact_id_lut.png", format="PNG", optimize=True)
        interact_lut_rel = f"{args.masks_rel_prefix}interact_id_lut.png"

    # For cangmu_cave, extract the painted south turquoise mineral spring water surface for subtle water ripple overlay
    if zone_name == "cangmu_cave":
        rgb_f = cv2.cvtColor(bgr_full, cv2.COLOR_BGR2RGB).astype(np.float32)
        sub_r = rgb_f[1050:1245, 1040:1430]
        wm = (sub_r[:, :, 2] > sub_r[:, :, 0] + 6.0) & (sub_r[:, :, 1] > sub_r[:, :, 0] + 14.0) & (sub_r[:, :, 1] > 105.0)
        wm_u8 = (wm.astype(np.uint8) * 255)
        wm_u8 = cv2.morphologyEx(wm_u8, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9)))
        wm_u8 = cv2.morphologyEx(wm_u8, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5)))
        water_union[1050:1245, 1040:1430] = np.maximum(water_union[1050:1245, 1040:1430], wm_u8)

    # Save overlay masks: water, flicker, sway
    water_smooth = cv2.GaussianBlur(water_union, (7, 7), 1.8)
    Image.fromarray(water_smooth, mode="L").save(masks_dir / "canal_water.png", format="PNG", optimize=True)

    canopy_smooth = cv2.GaussianBlur(canopy_union, (9, 9), 2.2)
    Image.fromarray(canopy_smooth, mode="L").save(masks_dir / "canopy.png", format="PNG", optimize=True)

    flicker_mask = np.zeros((1400, 2400), dtype=np.float32)
    yy, xx = np.mgrid[0:1400, 0:2400]
    light_ids: list[str] = []
    if zone_name == "qinglan_pass":
        flicker_spots = QINGLAN_PASS_FLICKER_SPOTS_PX
    elif zone_name == "cangmu_cave":
        flicker_spots = CANGMU_CAVE_FLICKER_SPOTS_PX
    else:
        flicker_spots = TINGYU_FLICKER_SPOTS_PX
    for lx, ly, rad, lid in flicker_spots:
        d2 = (xx - lx) ** 2 + (yy - ly) ** 2
        spot = np.exp(-d2 / (2.0 * (rad * 0.55) ** 2))
        flicker_mask = np.maximum(flicker_mask, spot)
        light_ids.append(lid)
    flicker_u8 = np.clip(flicker_mask * 255.0, 0.0, 255.0).astype(np.uint8)
    Image.fromarray(flicker_u8, mode="L").save(masks_dir / "lanterns.png", format="PNG", optimize=True)

    sun_dir = legend.get("sun_dir_light_to_scene", [0.4557, -0.7547, 0.4719])
    zone_doc: dict[str, Any] = {
        "zone_id": legend.get("zone_id", "tingyu_town"),
        "enabled": True,
        "backdrop": args.backdrop_res_path,
        "origin_px": [0, 0],
        "size_px": [2400, 1400],
        "light": {
            "sun_dir": sun_dir,
            "sun_color": [1.0, 0.93, 0.80],
            "ambient_color": [0.38, 0.54, 0.68],
            "shadow_tint": [0.42, 0.47, 0.52],
        },
        "occluders": occluders_json,
        "overlays": [
            {"type": "water", "mask": f"{args.masks_rel_prefix}canal_water.png"},
            {"type": "flicker", "mask": f"{args.masks_rel_prefix}lanterns.png", "light_ids": light_ids},
            {"type": "sway", "mask": f"{args.masks_rel_prefix}canopy.png"},
        ],
    }
    if interact_lut_rel:
        zone_doc["interact_lut"] = interact_lut_rel
        zone_doc["interactables"] = interactables_json

    z_out = Path(args.zone_json_out)
    z_out.parent.mkdir(parents=True, exist_ok=True)
    with z_out.open("w", encoding="utf-8") as fh:
        json.dump(zone_doc, fh, ensure_ascii=False, indent=2)
        fh.write("\n")

    print(
        f"[extract_occluders] Extracted {len(occluders_json)} occluders, "
        f"{len(interactables_json)} painted interactables + 3 overlays -> {masks_dir}, wrote {z_out}"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
