#!/usr/bin/env python3
"""CP-03 / Painted Backdrop Spike: GrabCut Occluder Mask & Baseline Extractor.

Implements Spec Section 3 & 4 (`extract_occluders.py`):
- Reads `backdrop.png` (or temporary whitebox `color.png`), whitebox `id.png`, and `id_legend.json`.
- For each occluder object (`is_occluder == true`):
  1. Initializes a GrabCut trimap from the exact whitebox `id.png` region:
     - eroded core -> `GC_FGD` (definite foreground)
     - transition band around contour -> `GC_PR_FGD` / `GC_PR_BGD`
     - far exterior -> `GC_BGD` (definite background)
  2. Runs OpenCV `cv2.grabCut` (BSD license, zero external weights) within a padded ROI so the
     final mask snaps cleanly to the painted silhouette edges while staying anchored to geometry.
     (When `--skip-grabcut` is set, e.g. for exact whitebox projection math testing, exports the
     exact `id.png` mask directly.)
  3. Saves 2400x1400 grayscale mask PNG `masks/<object_id>.png` and computes `mask_top_py` +
     `baseline_px` polyline.
- Also exports dynamic overlay masks (`masks/canal_water.png`, `masks/lanterns.png`, `masks/canopy.png`)
  and writes/updates `zone_id.json` schema per Spec Section 4.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import sys
from typing import Any

import cv2
import numpy as np
from PIL import Image

# Tingyu Town Stage C lantern/fire light positions in 2D map pixels (qinglan_world.gd:702-706)
TINGYU_FLICKER_SPOTS_PX: list[tuple[int, int, int, str]] = [
    (218, 720, 34, "lantern_01"),
    (606, 658, 34, "lantern_02"),
    (887, 798, 30, "lantern_03"),
    (1196, 724, 34, "lantern_04"),
    (1385, 642, 42, "cauldron_fire_01"),
]


def refine_mask_grabcut(
    bgr_full: np.ndarray,
    init_mask_u8: np.ndarray,
    pad: int = 28,
    iters: int = 3,
) -> np.ndarray:
    """Refine binary object mask (0/255) to painted edges using cv2.grabCut inside a tight ROI."""
    ys, xs = np.where(init_mask_u8 > 0)
    if len(xs) < 64:
        return init_mask_u8
    h, w = init_mask_u8.shape
    x0 = max(0, int(xs.min()) - pad)
    y0 = max(0, int(ys.min()) - pad)
    x1 = min(w, int(xs.max()) + pad + 1)
    y1 = min(h, int(ys.max()) + pad + 1)

    roi_bgr = bgr_full[y0:y1, x0:x1]
    roi_m = (init_mask_u8[y0:y1, x0:x1] > 0).astype(np.uint8)

    k_core = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9))
    k_prob_fg = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))
    k_prob_bg = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (17, 17))

    definite_fg = cv2.erode(roi_m, k_core, iterations=1)
    prob_fg = cv2.dilate(roi_m, k_prob_fg, iterations=1)
    prob_bg = cv2.dilate(roi_m, k_prob_bg, iterations=1)

    gc_mask = np.full(roi_m.shape, cv2.GC_BGD, dtype=np.uint8)
    gc_mask[prob_bg > 0] = cv2.GC_PR_BGD
    gc_mask[roi_m > 0] = cv2.GC_PR_FGD
    gc_mask[definite_fg > 0] = cv2.GC_FGD

    # Guard: GrabCut requires both FG and BG samples
    if not (np.any((gc_mask == cv2.GC_FGD) | (gc_mask == cv2.GC_PR_FGD)) and np.any((gc_mask == cv2.GC_BGD) | (gc_mask == cv2.GC_PR_BGD))):
        return init_mask_u8

    bgd_model = np.zeros((1, 65), np.float64)
    fgd_model = np.zeros((1, 65), np.float64)
    try:
        cv2.grabCut(roi_bgr, gc_mask, None, bgd_model, fgd_model, iters, cv2.GC_INIT_WITH_MASK)
        refined_roi = np.where((gc_mask == cv2.GC_FGD) | (gc_mask == cv2.GC_PR_FGD), 255, 0).astype(np.uint8)
        # Bound lateral bleeding to the 8px transition band (`prob_bg`) around whitebox geometry
        refined_roi = np.where(prob_bg > 0, refined_roi, 0).astype(np.uint8)
        orig_area = max(1, int(roi_m.sum()))
        new_area = int((refined_roi > 0).sum())
        if new_area < orig_area * 0.45 or new_area > orig_area * 1.40:
            refined_roi = roi_m * 255
    except cv2.error:
        refined_roi = roi_m * 255

    out = np.zeros_like(init_mask_u8)
    out[y0:y1, x0:x1] = refined_roi
    return out


def main() -> int:
    ap = argparse.ArgumentParser(description="Extract occluder & overlay masks + zone JSON config")
    ap.add_argument("--backdrop", required=True, help="Path to 2400x1400 backdrop PNG")
    ap.add_argument("--whitebox-dir", required=True, help="Directory with id.png and id_legend.json")
    ap.add_argument("--masks-dir", required=True, help="Output directory for masks/<id>.png")
    ap.add_argument("--zone-json-out", required=True, help="Output path for zone JSON (e.g. tingyu_town.json)")
    ap.add_argument("--backdrop-res-path", default="res://assets/painted_bg/tingyu_town/backdrop.png")
    ap.add_argument("--masks-rel-prefix", default="masks/")
    ap.add_argument("--skip-grabcut", action="store_true", help="Use exact id.png masks without GrabCut")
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
    id_code = (
        (id_rgb[:, :, 0].astype(np.int32) << 16)
        | (id_rgb[:, :, 1].astype(np.int32) << 8)
        | id_rgb[:, :, 2].astype(np.int32)
    )
    with (wb_dir / "id_legend.json").open("r", encoding="utf-8") as fh:
        legend = json.load(fh)

    occluders_json: list[dict[str, Any]] = []
    canopy_union = np.zeros((1400, 2400), dtype=np.uint8)
    water_union = np.zeros((1400, 2400), dtype=np.uint8)

    mesh_categories = {"gatehouse", "wall", "bridge", "pavilion", "rockery", "prop"}
    id_i16 = id_rgb.astype(np.int16)
    for obj in legend.get("objects", []):
        oid = obj["object_id"]
        cat = obj.get("category", "")
        tgt = np.array(obj["id_rgb"], dtype=np.int16)[None, None, :]
        raw_mask = np.where(np.max(np.abs(id_i16 - tgt), axis=2) <= 2, 255, 0).astype(np.uint8)

        if cat == "water":
            water_union = np.maximum(water_union, raw_mask)
        if cat in {"tree", "bamboo"}:
            # Upper 78% of tree/bamboo mask sways as foliage canopy (keep lower trunk base stationary)
            ys_t, _ = np.where(raw_mask > 0)
            if len(ys_t) > 0:
                y_cut = int(ys_t.min() + 0.78 * (ys_t.max() - ys_t.min()))
                canopy_part = raw_mask.copy()
                canopy_part[y_cut:, :] = 0
                canopy_union = np.maximum(canopy_union, canopy_part)

        if not obj.get("is_occluder", False):
            continue
        if int((raw_mask > 0).sum()) < 40:
            continue

        final_mask = raw_mask if args.skip_grabcut else refine_mask_grabcut(bgr_full, raw_mask)
        mask_fn = f"{oid}.png"
        Image.fromarray(final_mask, mode="L").save(masks_dir / mask_fn, format="PNG", optimize=True)

        ys_m, xs_m = np.where(final_mask > 127)
        mask_top_py = int(ys_m.min()) if len(ys_m) > 0 else int(obj.get("mask_top_py", 0))
        proxy_kind = "mesh" if cat in mesh_categories else obj.get("default_proxy", "card")
        entry: dict[str, Any] = {
            "id": oid,
            "category": cat,
            "proxy": proxy_kind,
            "node_names": obj.get("node_names", []),
            "mask": f"{args.masks_rel_prefix}{mask_fn}",
            "mask_top_py": mask_top_py,
            "baseline_px": obj.get("baseline_px", [[0, 0], [0, 0]]),
        }
        occluders_json.append(entry)

    # Save overlay masks: water, flicker, sway
    water_smooth = cv2.GaussianBlur(water_union, (7, 7), 1.8)
    Image.fromarray(water_smooth, mode="L").save(masks_dir / "canal_water.png", format="PNG", optimize=True)

    canopy_smooth = cv2.GaussianBlur(canopy_union, (9, 9), 2.2)
    Image.fromarray(canopy_smooth, mode="L").save(masks_dir / "canopy.png", format="PNG", optimize=True)

    flicker_mask = np.zeros((1400, 2400), dtype=np.float32)
    yy, xx = np.mgrid[0:1400, 0:2400]
    light_ids: list[str] = []
    for lx, ly, rad, lid in TINGYU_FLICKER_SPOTS_PX:
        d2 = (xx - lx) ** 2 + (yy - ly) ** 2
        spot = np.exp(-d2 / (2.0 * (rad * 0.55) ** 2))
        flicker_mask = np.maximum(flicker_mask, spot)
        light_ids.append(lid)
    flicker_u8 = np.clip(flicker_mask * 255.0, 0.0, 255.0).astype(np.uint8)
    Image.fromarray(flicker_u8, mode="L").save(masks_dir / "lanterns.png", format="PNG", optimize=True)

    sun_dir = legend.get("sun_dir_light_to_scene", [0.4559, -0.7547, 0.4718])
    zone_doc = {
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

    z_out = Path(args.zone_json_out)
    z_out.parent.mkdir(parents=True, exist_ok=True)
    with z_out.open("w", encoding="utf-8") as fh:
        json.dump(zone_doc, fh, ensure_ascii=False, indent=2)
        fh.write("\n")

    print(
        f"[extract_occluders] Extracted {len(occluders_json)} occluder masks + 3 overlay masks -> {masks_dir}, "
        f"wrote {z_out}"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
