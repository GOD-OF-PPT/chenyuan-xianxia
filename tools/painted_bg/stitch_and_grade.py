#!/usr/bin/env python3
"""CP-03 / Painted Backdrop Spike: Multi-Band Laplacian Seam Blending & Song-Ming Mineral Grading.

Implements Spec Section 3 (`stitch_and_grade.py`):
1. Stitches overlapping refined tiles (`>= 25%` overlap) onto the native `2400x1400` canvas using
   low-detail-biased seam weights (preferring road/grass low-gradient regions from whitebox `id.png`)
   and multi-band Laplacian pyramid blending (5 pyramid levels) to eliminate visible tile seams.
2. Saves ungraded stitched master to `assets_src/painted_bg/<zone>/final_src/backdrop_master.png`.
3. Applies `apply_song_ming_lut` imported directly from `tools/build_step2_assets.py` and writes
   the native `2400x1400` graded backdrop without any secondary scaling.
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

REPO_ROOT = Path(__file__).resolve().parents[2]
if str(REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))

from tools.build_step2_assets import apply_song_ming_lut  # noqa: E402


def build_gaussian_pyramid(img: np.ndarray, levels: int) -> list[np.ndarray]:
    pyr = [img.astype(np.float32)]
    for _ in range(levels - 1):
        pyr.append(cv2.pyrDown(pyr[-1]))
    return pyr


def build_laplacian_pyramid(img: np.ndarray, levels: int) -> list[np.ndarray]:
    g_pyr = build_gaussian_pyramid(img, levels)
    l_pyr: list[np.ndarray] = []
    for i in range(levels - 1):
        up = cv2.pyrUp(g_pyr[i + 1], dstsize=(g_pyr[i].shape[1], g_pyr[i].shape[0]))
        l_pyr.append(g_pyr[i] - up)
    l_pyr.append(g_pyr[-1])
    return l_pyr


def reconstruct_from_laplacian(l_pyr: list[np.ndarray]) -> np.ndarray:
    cur = l_pyr[-1]
    for i in range(len(l_pyr) - 2, -1, -1):
        up = cv2.pyrUp(cur, dstsize=(l_pyr[i].shape[1], l_pyr[i].shape[0]))
        cur = up + l_pyr[i]
    return cur


def compute_tile_base_weight(h: int, w: int, low_detail_bonus: np.ndarray | None = None) -> np.ndarray:
    """Raised-cosine interior distance weight biased toward low-detail road/grass pixels."""
    wy = np.hanning(h + 2)[1:-1].astype(np.float32)
    wx = np.hanning(w + 2)[1:-1].astype(np.float32)
    base = np.outer(wy, wx)
    base = np.maximum(base, 1e-3) ** 1.35
    if low_detail_bonus is not None:
        base = base * low_detail_bonus
    return base


def harmonize_tile_lowfreq_to_base(tile_rgb: np.ndarray, base_crop_rgb: np.ndarray, strength: float = 0.72) -> np.ndarray:
    """Anchor ultra-low-frequency (sigma=64px) Lab luminance & chroma to R1 base composition while preserving 100% 1:1 detail."""
    t_lab = cv2.cvtColor(tile_rgb.astype(np.uint8), cv2.COLOR_RGB2LAB).astype(np.float32)
    b_lab = cv2.cvtColor(base_crop_rgb.astype(np.uint8), cv2.COLOR_RGB2LAB).astype(np.float32)
    t_low = cv2.GaussianBlur(t_lab, (0, 0), 64.0)
    b_low = cv2.GaussianBlur(b_lab, (0, 0), 64.0)
    adjusted = np.clip(t_lab + (b_low - t_low) * strength, 0.0, 255.0).astype(np.uint8)
    return cv2.cvtColor(adjusted, cv2.COLOR_LAB2RGB).astype(np.float32)


def stitch_multiband(
    tiles: list[dict[str, Any]],
    canvas_w: int = 2400,
    canvas_h: int = 1400,
    levels: int = 6,
    id_img_rgb: np.ndarray | None = None,
    terrain_rgb: list[int] | None = None,
    legend_objects: list[dict[str, Any]] | None = None,
    base_comp_rgb: np.ndarray | None = None,
) -> np.ndarray:
    """Multi-band Burt & Adelson Laplacian pyramid stitch with whitebox object-coherent seam routing."""
    n_tiles = len(tiles)
    full_imgs: list[np.ndarray] = []
    raw_weights: list[np.ndarray] = []
    tile_arrays: list[np.ndarray] = []

    low_detail_map: np.ndarray | None = None
    if id_img_rgb is not None and terrain_rgb is not None:
        is_ground = (
            (id_img_rgb[:, :, 0] == terrain_rgb[0])
            & (id_img_rgb[:, :, 1] == terrain_rgb[1])
            & (id_img_rgb[:, :, 2] == terrain_rgb[2])
        )
        low_detail_map = cv2.GaussianBlur(np.where(is_ground, 1.25, 0.90).astype(np.float32), (41, 41), 10.0)

    accum_rgb = np.zeros((canvas_h, canvas_w, 3), dtype=np.float32)
    accum_w = np.zeros((canvas_h, canvas_w, 1), dtype=np.float32)

    for t in tiles:
        x, y, w, h = int(t["x"]), int(t["y"]), int(t["w"]), int(t["h"])
        prio = float(t.get("priority", 1.0))
        arr = np.asarray(Image.open(t["path"]).convert("RGB"), dtype=np.float32)
        if arr.shape[0] != h or arr.shape[1] != w:
            raise ValueError(f"Tile {t['path']} size {arr.shape[1]}x{arr.shape[0]} != expected {w}x{h}")
        if base_comp_rgb is not None:
            arr = harmonize_tile_lowfreq_to_base(arr, base_comp_rgb[y : y + h, x : x + w])
        tile_arrays.append(arr)

        bonus = low_detail_map[y : y + h, x : x + w] if low_detail_map is not None else None
        tw = compute_tile_base_weight(h, w, bonus) * prio
        w_canvas = np.zeros((canvas_h, canvas_w), dtype=np.float32)
        w_canvas[y : y + h, x : x + w] = tw
        raw_weights.append(w_canvas)

        accum_rgb[y : y + h, x : x + w] += arr * tw[:, :, None]
        accum_w[y : y + h, x : x + w] += tw[:, :, None]

    base_composite = accum_rgb / np.maximum(accum_w, 1e-6)

    for idx, t in enumerate(tiles):
        x, y, w, h = int(t["x"]), int(t["y"]), int(t["w"]), int(t["h"])
        padded = base_composite.copy()
        padded[y : y + h, x : x + w] = tile_arrays[idx]
        full_imgs.append(padded)

    w_stack = np.stack(raw_weights, axis=0)
    winner_idx = np.argmax(w_stack, axis=0)

    # Object-coherent lock: assign every discrete building/pavilion/bridge/tree/bamboo/boat (+14px halo)
    # to the single tile that best covers it so seams NEVER slice across a roof ridge or structure!
    if id_img_rgb is not None and legend_objects:
        id_i16 = id_img_rgb.astype(np.int16)
        halo_k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (29, 29))
        for obj in legend_objects:
            oid = obj.get("object_id", "")
            cat = obj.get("category", "")
            if oid == "terrain_ground" or cat in {"ground", "water"}:
                continue
            tgt = np.array(obj["id_rgb"], dtype=np.int16)[None, None, :]
            omask = (np.max(np.abs(id_i16 - tgt), axis=2) <= 2).astype(np.uint8)
            if int(omask.sum()) < 80:
                continue
            halo = cv2.dilate(omask, halo_k, iterations=1) > 0
            ys_o, xs_o = np.where(halo)
            ox0, oy0, ox1, oy1 = int(xs_o.min()), int(ys_o.min()), int(xs_o.max()), int(ys_o.max())
            best_t = -1
            best_score = -1.0
            for idx, t in enumerate(tiles):
                tx0, ty0 = int(t["x"]), int(t["y"])
                tx1, ty1 = tx0 + int(t["w"]), ty0 + int(t["h"])
                if tx0 <= ox0 + 4 and ty0 <= oy0 + 4 and tx1 >= ox1 - 4 and ty1 >= oy1 - 4:
                    sc = float(np.mean(w_stack[idx][halo]))
                    if sc > best_score:
                        best_score = sc
                        best_t = idx
            if best_t >= 0:
                winner_idx[halo] = best_t

    sharp_masks = []
    for idx in range(n_tiles):
        m = (winner_idx == idx).astype(np.float32)
        m_blur = cv2.GaussianBlur(m, (9, 9), 2.6)
        m_blur = np.where(raw_weights[idx] > 0.0, m_blur, 0.0)
        sharp_masks.append(m_blur)
    s_stack = np.stack(sharp_masks, axis=0)
    s_sum = np.maximum(np.sum(s_stack, axis=0, keepdims=True), 1e-6)
    norm_weights = s_stack / s_sum

    blended_l_pyr: list[np.ndarray] | None = None
    for idx in range(n_tiles):
        l_pyr = build_laplacian_pyramid(full_imgs[idx], levels)
        w_pyr = build_gaussian_pyramid(norm_weights[idx], levels)
        if blended_l_pyr is None:
            blended_l_pyr = [lp * wp[:, :, None] for lp, wp in zip(l_pyr, w_pyr)]
        else:
            for lvl in range(levels):
                blended_l_pyr[lvl] += l_pyr[lvl] * w_pyr[lvl][:, :, None]

    if blended_l_pyr is None:
        raise RuntimeError("No tiles provided to stitch_multiband.")
    out = np.clip(reconstruct_from_laplacian(blended_l_pyr), 0.0, 255.0).astype(np.uint8)

    # Unify horizontal low-frequency chroma/luma drift across open canal water (excluding boats/bridge)
    # while keeping vertical shore-reflection depth gradients and 1:1 gongbi water ripples intact.
    if id_img_rgb is not None and legend_objects:
        id_i16 = id_img_rgb.astype(np.int16)
        wmask = np.zeros((canvas_h, canvas_w), dtype=np.uint8)
        for obj in legend_objects:
            if obj.get("category") == "water":
                tgt = np.array(obj["id_rgb"], dtype=np.int16)[None, None, :]
                wmask |= np.where(np.max(np.abs(id_i16 - tgt), axis=2) <= 2, 255, 0).astype(np.uint8)
        if int((wmask > 0).sum()) > 500:
            # Erode slightly away from shore/boat/bridge edges so crisp silhouettes are untouched
            w_inner = cv2.erode(wmask, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)), iterations=1).astype(np.float32) / 255.0
            w_soft = cv2.GaussianBlur(w_inner, (15, 15), 4.0)
            lab = cv2.cvtColor(out, cv2.COLOR_RGB2LAB).astype(np.float32)
            # Compute row-wise target median Lab across water pixels so left/center/right canal share one mineral jade palette
            ys_w, _ = np.where(wmask > 0)
            y0_w, y1_w = int(ys_w.min()), int(ys_w.max()) + 1
            local_low = cv2.GaussianBlur(lab[y0_w:y1_w], (161, 31), 45.0)
            row_tgt = np.zeros_like(local_low)
            wm_sub = wmask[y0_w:y1_w] > 0
            global_med = np.median(lab[wmask > 0], axis=0)
            for ry in range(y1_w - y0_w):
                row_px = lab[y0_w + ry][wm_sub[ry]]
                med = np.median(row_px, axis=0) if len(row_px) >= 40 else global_med
                row_tgt[ry, :, :] = med[None, :]
            row_tgt = cv2.GaussianBlur(row_tgt, (1, 31), 7.0)
            # Pull 65% of horizontal low-freq L drift and 85% of a/b hue drift toward row median
            delta = row_tgt - local_low
            delta[:, :, 0] *= 0.65
            delta[:, :, 1] *= 0.85
            delta[:, :, 2] *= 0.85
            lab[y0_w:y1_w] = np.clip(lab[y0_w:y1_w] + delta * w_soft[y0_w:y1_w, :, None], 0.0, 255.0)
            out = cv2.cvtColor(lab.astype(np.uint8), cv2.COLOR_LAB2RGB)

    return out


def main() -> int:
    ap = argparse.ArgumentParser(description="Multi-band tile stitcher + Song-Ming LUT color grader")
    ap.add_argument("--manifest", help="JSON manifest listing tiles [{path, x, y, w, h}] or single --single-image")
    ap.add_argument("--single-image", help="Grade a single 2400x1400 image without tile stitching")
    ap.add_argument("--base-composition", default="", help="Optional 2400x1400 R1 composition for low-freq tone lock")
    ap.add_argument("--id-map", default="", help="Optional whitebox id.png for ground-aware seam weighting")
    ap.add_argument("--id-legend", default="", help="Optional whitebox id_legend.json")
    ap.add_argument("--master-out", required=True, help="Output path for ungraded backdrop_master.png")
    ap.add_argument("--graded-out", required=True, help="Output path for Song-Ming LUT graded backdrop.png")
    ap.add_argument("--warmth", type=float, default=1.0)
    ap.add_argument("--sat-scale", type=float, default=0.88)
    ap.add_argument("--levels", type=int, default=6)
    args = ap.parse_args()

    if args.single_image:
        master_im = Image.open(args.single_image).convert("RGB")
        if master_im.size != (2400, 1400):
            raise ValueError(f"Single image must be native 2400x1400, got {master_im.size}")
    elif args.manifest:
        with open(args.manifest, "r", encoding="utf-8") as fh:
            spec = json.load(fh)
        tiles = spec["tiles"] if isinstance(spec, dict) else spec
        id_rgb = None
        terr_rgb = None
        legend_objs = None
        base_rgb = None
        if args.base_composition and Path(args.base_composition).exists():
            base_rgb = np.asarray(Image.open(args.base_composition).convert("RGB"))
        if args.id_map and Path(args.id_map).exists():
            id_rgb = np.asarray(Image.open(args.id_map).convert("RGB"))
        if args.id_legend and Path(args.id_legend).exists():
            with open(args.id_legend, "r", encoding="utf-8") as lf:
                ldoc = json.load(lf)
            legend_objs = ldoc.get("objects", [])
            for obj in legend_objs:
                if obj.get("object_id") == "terrain_ground":
                    terr_rgb = obj.get("id_rgb")
                    break
        stitched_arr = stitch_multiband(
            tiles,
            canvas_w=2400,
            canvas_h=1400,
            levels=args.levels,
            id_img_rgb=id_rgb,
            terrain_rgb=terr_rgb,
            legend_objects=legend_objs,
            base_comp_rgb=base_rgb,
        )
        master_im = Image.fromarray(stitched_arr, mode="RGB")
    else:
        print("ERROR: Must specify either --manifest or --single-image.", file=sys.stderr)
        return 2

    master_out = Path(args.master_out)
    master_out.parent.mkdir(parents=True, exist_ok=True)
    master_im.save(master_out, format="PNG", optimize=True)

    graded_im = apply_song_ming_lut(master_im, warmth=args.warmth, sat_scale=args.sat_scale)
    graded_out = Path(args.graded_out)
    graded_out.parent.mkdir(parents=True, exist_ok=True)
    graded_im.save(graded_out, format="PNG", optimize=True)

    print(f"[stitch_and_grade] Saved master={master_out} and graded={graded_out} ({graded_im.size[0]}x{graded_im.size[1]})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
