#!/usr/bin/env python3
"""CP-03 / Painted Backdrop Spike: Multi-Band Seam/Inpaint Blending, Wet Rain Atmosphere & Song-Ming LUT.

Implements Spec Section 3 (`stitch_and_grade.py`):
1. Stitches overlapping refined tiles (`>= 25%` overlap) onto the native `2400x1400` canvas using
   object-coherent whitebox seam routing and 6-level Laplacian pyramid blending.
2. Optionally composites localized inpaint patches (`--patches-manifest`) onto a base master image
   via feathered multi-band Laplacian blending so aligned structures outside each patch mask remain untouched.
3. Optionally applies R3.2 post-rain Jiangnan wet bluestone reflections (subtle mirrored eave/tree &
   Yaolu/Teahouse lantern sheen on wet streets) and distant/perimeter valley rain-mist (`--wet-street-and-mist`).
4. Saves ungraded master to `assets_src/painted_bg/<zone>/final_src/backdrop_master.png` and applies
   `apply_song_ming_lut` (`sat_scale = 0.88`) to output the native `2400x1400` `backdrop.png`.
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

# Walkable bluestone street polygons in Tingyu Town (matching qinglan_world.gd:534-553)
TINGYU_WET_STREET_POLYS: list[list[tuple[int, int]]] = [
    [
        (-180, 748), (420, 718), (740, 708), (936, 706),
        (1062, 748), (1196, 812), (1336, 864), (1318, 988),
        (1168, 972), (996, 942), (740, 916), (410, 910), (-180, 922),
    ],
    [
        (1298, 854), (1468, 774), (1638, 690), (1802, 616), (2040, 544),
        (2420, 492), (2420, 700), (2045, 768),
        (1822, 846), (1560, 938), (1318, 988),
    ],
    [
        (382, 560), (722, 550), (974, 704),
        (1024, 902), (666, 926), (368, 778),
    ],
]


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


def multiband_blend_two(dst_rgb: np.ndarray, src_rgb: np.ndarray, mask_f32: np.ndarray, levels: int = 5) -> np.ndarray:
    """Blend src_rgb onto dst_rgb using smooth [0..1] mask_f32 via Laplacian pyramid."""
    l_dst = build_laplacian_pyramid(dst_rgb, levels)
    l_src = build_laplacian_pyramid(src_rgb, levels)
    g_msk = build_gaussian_pyramid(np.clip(mask_f32, 0.0, 1.0), levels)
    blended = [ls * gm[:, :, None] + ld * (1.0 - gm[:, :, None]) for ld, ls, gm in zip(l_dst, l_src, g_msk)]
    return np.clip(reconstruct_from_laplacian(blended), 0.0, 255.0).astype(np.uint8)


def compute_tile_base_weight(h: int, w: int, low_detail_bonus: np.ndarray | None = None) -> np.ndarray:
    wy = np.hanning(h + 2)[1:-1].astype(np.float32)
    wx = np.hanning(w + 2)[1:-1].astype(np.float32)
    base = np.outer(wy, wx)
    base = np.maximum(base, 1e-3) ** 1.35
    if low_detail_bonus is not None:
        base = base * low_detail_bonus
    return base


def harmonize_tile_lowfreq_to_base(tile_rgb: np.ndarray, base_crop_rgb: np.ndarray, strength: float = 0.72) -> np.ndarray:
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

    if id_img_rgb is not None and legend_objects:
        id_i16 = id_img_rgb.astype(np.int16)
        wmask = np.zeros((canvas_h, canvas_w), dtype=np.uint8)
        for obj in legend_objects:
            if obj.get("category") == "water" and obj.get("object_id") != "pass_ravine_water":
                tgt = np.array(obj["id_rgb"], dtype=np.int16)[None, None, :]
                wmask |= np.where(np.max(np.abs(id_i16 - tgt), axis=2) <= 2, 255, 0).astype(np.uint8)
        if int((wmask > 0).sum()) > 500:
            w_inner = cv2.erode(wmask, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)), iterations=1).astype(np.float32) / 255.0
            w_soft = cv2.GaussianBlur(w_inner, (15, 15), 4.0)
            lab = cv2.cvtColor(out, cv2.COLOR_RGB2LAB).astype(np.float32)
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
            delta = row_tgt - local_low
            delta[:, :, 0] *= 0.65
            delta[:, :, 1] *= 0.85
            delta[:, :, 2] *= 0.85
            lab[y0_w:y1_w] = np.clip(lab[y0_w:y1_w] + delta * w_soft[y0_w:y1_w, :, None], 0.0, 255.0)
            out = cv2.cvtColor(lab.astype(np.uint8), cv2.COLOR_LAB2RGB)

    return out


def apply_inpaint_patches(base_rgb: np.ndarray, patches: list[dict[str, Any]]) -> np.ndarray:
    """Composite localized R3.2 inpaint patches onto 2400x1400 base_rgb using feathered multi-band blending."""
    cur = base_rgb.copy()
    h_full, w_full = cur.shape[:2]
    for p in patches:
        px, py, pw, ph = int(p["x"]), int(p["y"]), int(p["w"]), int(p["h"])
        feather = int(p.get("feather_px", 36))
        harm_str = float(p.get("harmonize_strength", 0.30))
        patch_im = Image.open(p["path"]).convert("RGB")
        if patch_im.size != (pw, ph):
            patch_im = patch_im.resize((pw, ph), Image.Resampling.LANCZOS)
        p_arr = np.asarray(patch_im, dtype=np.float32)
        if harm_str > 0.01:
            p_arr = harmonize_tile_lowfreq_to_base(p_arr, cur[py : py + ph, px : px + pw], strength=harm_str)

        src_full = cur.astype(np.float32).copy()
        src_full[py : py + ph, px : px + pw] = p_arr

        mask_full = np.zeros((h_full, w_full), dtype=np.float32)
        if p.get("mask_path"):
            m_im = Image.open(p["mask_path"]).convert("L")
            if m_im.size == (w_full, h_full):
                mask_full = np.asarray(m_im, dtype=np.float32) / 255.0
            else:
                m_sub = np.asarray(m_im.resize((pw, ph), Image.Resampling.BILINEAR), dtype=np.float32) / 255.0
                mask_full[py : py + ph, px : px + pw] = m_sub
        elif p.get("keep_rects") or p.get("paint_polys"):
            sub_m = np.zeros((ph, pw), dtype=np.uint8)
            for poly in p.get("paint_polys", []):
                pts = np.array([[int(pt[0] - px), int(pt[1] - py)] for pt in poly], dtype=np.int32)
                cv2.fillPoly(sub_m, [pts], 255)
            if not p.get("paint_polys"):
                sub_m[:, :] = 255
            for kr in p.get("keep_rects", []):
                kx0, ky0, kx1, ky1 = [int(v) for v in kr]
                sub_m[max(0, ky0 - py) : min(ph, ky1 - py), max(0, kx0 - px) : min(pw, kx1 - px)] = 0
            mask_full[py : py + ph, px : px + pw] = sub_m.astype(np.float32) / 255.0
        else:
            # Smooth interior window tapering to 0 at non-canvas edges
            sub_m_f = np.ones((ph, pw), dtype=np.float32)
            ramp = max(8, feather)
            if px > 0:
                sub_m_f *= np.minimum(1.0, np.arange(pw, dtype=np.float32) / ramp)[None, :]
            if px + pw < w_full:
                sub_m_f *= np.minimum(1.0, np.arange(pw - 1, -1, -1, dtype=np.float32) / ramp)[None, :]
            if py > 0:
                sub_m_f *= np.minimum(1.0, np.arange(ph, dtype=np.float32) / ramp)[:, None]
            if py + ph < h_full:
                sub_m_f *= np.minimum(1.0, np.arange(ph - 1, -1, -1, dtype=np.float32) / ramp)[:, None]
            mask_full[py : py + ph, px : px + pw] = sub_m_f

        if feather > 1:
            k_sz = feather | 1
            mask_full = cv2.GaussianBlur(mask_full, (k_sz, k_sz), feather * 0.36)
        cur = multiband_blend_two(cur, src_full, mask_full, levels=4)
    return cur


def apply_wet_street_and_mist(
    rgb_u8: np.ndarray,
    id_img_rgb: np.ndarray | None = None,
    terrain_rgb: list[int] | None = None,
) -> np.ndarray:
    """R3.2 P1-2 & P1-3: Add subtle wet bluestone eave/lantern reflections and post-rain distant/edge mist."""
    h, w = rgb_u8.shape[:2]
    arr = rgb_u8.astype(np.float32)

    # 1) Build clean walkable wet bluestone street mask (excluding occluders & painted peddler stall)
    street_m = np.zeros((h, w), dtype=np.uint8)
    for poly in TINGYU_WET_STREET_POLYS:
        cv2.fillPoly(street_m, [np.array(poly, dtype=np.int32)], 255)
    # Exclude peddler stall ground cloth region so stall items stay crisp
    cv2.ellipse(street_m, (852, 908), (72, 46), 0, 0, 360, 0, -1)
    if id_img_rgb is not None and terrain_rgb is not None:
        is_ground = (
            (id_img_rgb[:, :, 0] == terrain_rgb[0])
            & (id_img_rgb[:, :, 1] == terrain_rgb[1])
            & (id_img_rgb[:, :, 2] == terrain_rgb[2])
        )
        street_m = np.where(is_ground, street_m, 0).astype(np.uint8)
    street_inner = cv2.erode(street_m, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (11, 11)), iterations=1)
    wet_w = cv2.GaussianBlur(street_inner.astype(np.float32) / 255.0, (25, 25), 7.0)

    # Subtle vertically shifted & horizontally rippled reflection of north-side eaves/trees onto wet flagstones
    shifted = np.roll(arr, shift=54, axis=0)
    shifted[:54, :, :] = arr[:54, :, :]
    refl_blur = cv2.GaussianBlur(shifted, (23, 9), 5.2)
    # Cool wet-slate tint on dark reflected eaves + slight sky sheen in rain puddles
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    puddle_mod = 0.55 + 0.45 * np.sin(xx * 0.014 + np.cos(yy * 0.019) * 1.6) * np.cos(yy * 0.017 - xx * 0.008)
    refl_alpha = wet_w * (0.08 + 0.09 * np.clip(puddle_mod, 0.0, 1.0))
    cool_refl = refl_blur * np.array([0.90, 0.96, 1.03], dtype=np.float32)[None, None, :]
    arr = arr * (1.0 - refl_alpha[:, :, None]) + cool_refl * refl_alpha[:, :, None]

    # Subtle warm wet lantern reflection ONLY below Tea Pavilion & Yaolu Gatehouse (P1-3 & P2)
    for lx, ly, rx_r, ry_r, gain in [
        (606.0, 742.0, 48.0, 68.0, 0.11),
        (1130.0, 790.0, 52.0, 76.0, 0.12),
    ]:
        gl = np.exp(-(((xx - lx) / rx_r) ** 2 + ((yy - ly) / ry_r) ** 2) * 0.5) * wet_w * gain
        arr += np.array([46.0, 28.0, 8.0], dtype=np.float32)[None, None, :] * gl[:, :, None]

    # 2) Distant north valley rain-mist + subtle perimeter mist vignette (matching R0 rainwash atmosphere)
    north_mist = np.clip((265.0 - yy) / 265.0, 0.0, 1.0) ** 1.55 * 0.34
    west_mist = np.clip((115.0 - xx) / 115.0, 0.0, 1.0) ** 1.75 * 0.18
    east_mist = np.clip((xx - (w - 145.0)) / 145.0, 0.0, 1.0) ** 1.65 * 0.24
    # Modulate mist with gentle organic cloud waves so it reads as painted mountain mist
    cloud_wave = 0.82 + 0.18 * np.sin(xx * 0.0045 + 0.7) * np.cos(yy * 0.0065 + 0.4)
    mist_alpha = np.clip(np.maximum(north_mist, np.maximum(west_mist, east_mist)) * cloud_wave, 0.0, 0.38)
    mist_col = np.array([204.0, 214.0, 206.0], dtype=np.float32)[None, None, :]
    arr = arr * (1.0 - mist_alpha[:, :, None]) + mist_col * mist_alpha[:, :, None]

    return np.clip(arr, 0.0, 255.0).astype(np.uint8)


def main() -> int:
    ap = argparse.ArgumentParser(description="Multi-band tile/patch stitcher + wet rain atmosphere + Song-Ming LUT")
    ap.add_argument("--manifest", help="JSON manifest listing tiles [{path, x, y, w, h}]")
    ap.add_argument("--single-image", help="Start from a single 2400x1400 master image")
    ap.add_argument("--patches-manifest", default="", help="Optional JSON list of localized inpaint patches")
    ap.add_argument("--base-composition", default="", help="Optional 2400x1400 R1 composition for low-freq tone lock")
    ap.add_argument("--id-map", default="", help="Optional whitebox id.png for ground-aware seam & wet-street masking")
    ap.add_argument("--id-legend", default="", help="Optional whitebox id_legend.json")
    ap.add_argument("--wet-street-and-mist", action="store_true", help="Apply post-rain wet street reflections & edge mist")
    ap.add_argument("--master-out", required=True, help="Output path for ungraded backdrop_master.png")
    ap.add_argument("--graded-out", required=True, help="Output path for Song-Ming LUT graded backdrop.png")
    ap.add_argument("--warmth", type=float, default=1.0)
    ap.add_argument("--sat-scale", type=float, default=0.88)
    ap.add_argument("--levels", type=int, default=6)
    args = ap.parse_args()

    id_rgb = None
    terr_rgb = None
    legend_objs = None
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

    if args.single_image:
        base_im = Image.open(args.single_image).convert("RGB")
        if base_im.size != (2400, 1400):
            raise ValueError(f"Single image must be native 2400x1400, got {base_im.size}")
        master_arr = np.asarray(base_im, dtype=np.uint8)
    elif args.manifest:
        with open(args.manifest, "r", encoding="utf-8") as fh:
            spec = json.load(fh)
        tiles = spec["tiles"] if isinstance(spec, dict) else spec
        base_comp_rgb = None
        if args.base_composition and Path(args.base_composition).exists():
            base_comp_rgb = np.asarray(Image.open(args.base_composition).convert("RGB"), dtype=np.float32)
        master_arr = stitch_multiband(
            tiles,
            canvas_w=2400,
            canvas_h=1400,
            levels=args.levels,
            id_img_rgb=id_rgb,
            terrain_rgb=terr_rgb,
            legend_objects=legend_objs,
            base_comp_rgb=base_comp_rgb,
        )
    else:
        print("ERROR: Must specify either --manifest or --single-image.", file=sys.stderr)
        return 2

    if args.patches_manifest and Path(args.patches_manifest).exists():
        with open(args.patches_manifest, "r", encoding="utf-8") as pfh:
            pdoc = json.load(pfh)
        patches = pdoc["patches"] if isinstance(pdoc, dict) else pdoc
        master_arr = apply_inpaint_patches(master_arr, patches)

    master_out = Path(args.master_out)
    master_out.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(master_arr, mode="RGB").save(master_out, format="PNG", optimize=True)

    pre_lut_arr = apply_wet_street_and_mist(master_arr, id_rgb, terr_rgb) if args.wet_street_and_mist else master_arr
    graded_im = apply_song_ming_lut(Image.fromarray(pre_lut_arr, mode="RGB"), warmth=args.warmth, sat_scale=args.sat_scale)
    graded_out = Path(args.graded_out)
    graded_out.parent.mkdir(parents=True, exist_ok=True)
    graded_im.save(graded_out, format="PNG", optimize=True)

    print(f"[stitch_and_grade] Saved master={master_out} and graded={graded_out} ({graded_im.size[0]}x{graded_im.size[1]})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
