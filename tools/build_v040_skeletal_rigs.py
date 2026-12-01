#!/usr/bin/env python3
"""Deterministic v0.4.0 Song-Ming Gongbi 2D Skeletal Rig Atlas & 2.5D Normal Builder.

Builds 8 character rig atlases (`rig_<id>_atlas.png`), 8 Euclidean/luma 2.5D normal
atlases (`rig_<id>_atlas_n.png`), and 8 bone/joint metadata files (`rig_<id>.json`)
under `project/assets/rigs/` from raw masters in `assets_src/rigs/`, enforces 0
fluorescent pixels per `docs/design/20-art-bible.md`, and updates `docs/asset-manifest.json`.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import sys
from pathlib import Path
from typing import Any

import cv2
import numpy as np
from PIL import Image, ImageDraw

REPO_ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO_ROOT))

from tools.e2e.visual_master_inspector import count_fluorescent_pixels  # noqa: E402

SRC_DIR = REPO_ROOT / "assets_src" / "rigs"
OUT_DIR = REPO_ROOT / "project" / "assets" / "rigs"
MANIFEST_PATH = REPO_ROOT / "docs" / "asset-manifest.json"

LICENSE_TEXT = (
    "AI-Assisted First-Party Original Asset (Gemini Imagen Song-Ming Gongbi Style-Locked "
    "in assets_src/rigs/ + tools/build_v040_skeletal_rigs.py Alpha Cutout, Mineral LUT, "
    "2.5D Normal Synthesis & Joint Calibration, Commercial Rights Cleared)"
)


def clamp_mineral_palette(rgba: np.ndarray) -> np.ndarray:
    """Guarantee 0 fluorescent pixels (HSV V >= 245 & S >= 0.92) while preserving Gongbi tones."""
    out = rgba.copy()
    mask = out[..., 3] > 0
    if not np.any(mask):
        return out
    rgb = out[..., :3]
    hsv = cv2.cvtColor(rgb, cv2.COLOR_RGB2HSV).astype(np.float32)
    # OpenCV HSV: H in [0..179], S in [0..255], V in [0..255]
    # Fluorescent rule: V >= 245 and S/255 >= 0.92 (S >= 234.6)
    neon = mask & (hsv[..., 2] >= 240.0) & (hsv[..., 1] >= 218.0)
    if np.any(neon):
        hsv[neon, 1] = np.minimum(hsv[neon, 1], 210.0)
        hsv[neon, 2] = np.minimum(hsv[neon, 2], 238.0)
        out[..., :3] = cv2.cvtColor(hsv.astype(np.uint8), cv2.COLOR_HSV2RGB)
    return out


def extract_clean_part(
    raw_rgb: np.ndarray,
    crop_px: tuple[int, int, int, int],
    max_k: int = 1,
    tol_low: float = 8.0,
    tol_high: float = 18.0,
    seal_segments: list[tuple[int, int, int, int]] | None = None,
) -> np.ndarray:
    """Extract primary foreground island(s) inside crop_px=(x0,y0,x1,y1) with anti-aliased alpha."""
    x0, y0, x1, y1 = crop_px
    rh, rw, _ = raw_rgb.shape
    x0, y0 = max(0, x0), max(0, y0)
    x1, y1 = min(rw, x1), min(rh, y1)
    rgb = raw_rgb[y0:y1, x0:x1].copy()
    h, w, _ = rgb.shape

    border = np.concatenate([rgb[0, :], rgb[-1, :], rgb[:, 0], rgb[:, -1]], axis=0)
    bg = np.median(border.astype(np.float32), axis=0)
    diff = np.linalg.norm(rgb.astype(np.float32) - bg[None, None, :], axis=-1)

    luma = 0.299 * rgb[..., 0].astype(np.float32) + 0.587 * rgb[..., 1].astype(np.float32) + 0.114 * rgb[..., 2].astype(np.float32)
    gx = cv2.Sobel(luma, cv2.CV_32F, 1, 0, ksize=3)
    gy = cv2.Sobel(luma, cv2.CV_32F, 0, 1, ksize=3)
    grad = np.hypot(gx, gy)
    ink_wall = (luma < 208.0) | (grad > 14.0)

    passable = ((diff < tol_high) & (~ink_wall)).astype(np.uint8)
    if seal_segments:
        for sx0, sy0, sx1, sy1 in seal_segments:
            cv2.line(passable, (int(sx0), int(sy0)), (int(sx1), int(sy1)), 0, thickness=3)
    # Flood-fill background from all 4 borders using connectedComponents on passable
    num_l, labels = cv2.connectedComponents(passable, connectivity=4)
    border_ids = set(np.unique(labels[0, :])) | set(np.unique(labels[-1, :])) | set(np.unique(labels[:, 0])) | set(np.unique(labels[:, -1]))
    border_ids.discard(0)
    vis_bg = np.isin(labels, list(border_ids))

    alpha = np.where(vis_bg, np.clip((diff - tol_low) / max(1.0, tol_high - tol_low), 0.0, 1.0) * 0.18, 1.0)
    alpha = np.where(vis_bg & (diff < tol_low), 0.0, alpha)

    fg_bin = (alpha > 0.48).astype(np.uint8)
    n_fg, fg_labels, stats, _ = cv2.connectedComponentsWithStats(fg_bin, connectivity=8)
    if n_fg > 1:
        areas = [(int(stats[i, cv2.CC_STAT_AREA]), i) for i in range(1, n_fg)]
        areas.sort(reverse=True)
        keep = {cid for _, cid in areas[:max_k]}
        fg = np.isin(fg_labels, list(keep))
    else:
        fg = fg_bin > 0

    eroded = cv2.erode(fg.astype(np.uint8), np.ones((3, 3), dtype=np.uint8), iterations=1).astype(np.float32)
    sm = cv2.GaussianBlur(eroded, (3, 3), 0.75)
    final_a = np.where(fg, np.clip(sm * 1.16, 0.0, 1.0), 0.0)

    out = np.zeros((h, w, 4), dtype=np.uint8)
    out[..., :3] = rgb
    out[..., 3] = np.round(final_a * 255.0).astype(np.uint8)
    out[out[..., 3] == 0, :3] = 0

    ys, xs = np.where(out[..., 3] > 16)
    if len(ys) == 0:
        return clamp_mineral_palette(out)
    ty0, ty1 = max(0, int(ys.min()) - 2), min(h, int(ys.max()) + 3)
    tx0, tx1 = max(0, int(xs.min()) - 2), min(w, int(xs.max()) + 3)
    return clamp_mineral_palette(out[ty0:ty1, tx0:tx1])


def make_normal_map(rgba: np.ndarray) -> np.ndarray:
    """Synthesize smooth 2.5D dome/cylinder normal map + ink-fold relief."""
    fg = (rgba[..., 3] > 24).astype(np.uint8)
    if not np.any(fg):
        out = np.zeros_like(rgba)
        out[..., 0] = 128
        out[..., 1] = 128
        out[..., 2] = 255
        out[..., 3] = 255
        return out
    dist = cv2.distanceTransform(fg, cv2.DIST_L2, 5)
    max_d = max(4.0, min(22.0, float(dist.max())))
    u = np.clip(dist / max_d, 0.0, 1.0)
    luma = (0.299 * rgba[..., 0] + 0.587 * rgba[..., 1] + 0.114 * rgba[..., 2]) / 255.0
    height = np.sqrt(np.maximum(0.0, 1.0 - (1.0 - u) ** 2)) * 13.5 + luma * 2.0
    height = cv2.GaussianBlur(height.astype(np.float32), (3, 3), 0.7)
    dzdx = cv2.Sobel(height, cv2.CV_32F, 1, 0, ksize=3) * 0.125
    dzdy = cv2.Sobel(height, cv2.CV_32F, 0, 1, ksize=3) * 0.125
    nx = -dzdx
    ny = -dzdy
    nz = np.full_like(nx, 2.35)
    norm = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    nx /= norm
    ny /= norm
    nz /= norm

    nmap = np.zeros_like(rgba)
    fg_b = fg > 0
    nmap[..., 0] = np.where(fg_b, np.clip(np.round((nx * 0.5 + 0.5) * 255.0), 0, 255), 128).astype(np.uint8)
    nmap[..., 1] = np.where(fg_b, np.clip(np.round((ny * 0.5 + 0.5) * 255.0), 0, 255), 128).astype(np.uint8)
    nmap[..., 2] = np.where(fg_b, np.clip(np.round((nz * 0.5 + 0.5) * 255.0), 0, 255), 255).astype(np.uint8)
    nmap[..., 3] = 255
    return nmap


def tint_leg_trousers(leg_rgba: np.ndarray, rgb_target: tuple[float, float, float], boot_dark: bool = False) -> np.ndarray:
    """Tint upper pale trousers (y < 78%) to match character's canonical trouser color."""
    out = leg_rgba.copy()
    f = out[..., :3].astype(np.float32)
    a = out[..., 3] > 40
    h = out.shape[0]
    yy = np.arange(h)[:, None] < int(h * 0.78)
    luma = 0.299 * f[..., 0] + 0.587 * f[..., 1] + 0.114 * f[..., 2]
    is_pale = a & yy & (luma > 115.0)
    shade = np.clip(luma / 215.0, 0.34, 1.08)
    tr, tg, tb = rgb_target
    out[is_pale, 0] = np.clip(np.round(tr * shade[is_pale]), 14, 155).astype(np.uint8)
    out[is_pale, 1] = np.clip(np.round(tg * shade[is_pale]), 14, 155).astype(np.uint8)
    out[is_pale, 2] = np.clip(np.round(tb * shade[is_pale]), 14, 155).astype(np.uint8)
    if boot_dark:
        # Darken white boot sole for stealth rogue/shaman
        low_y = np.arange(h)[:, None] >= int(h * 0.88)
        sole = a & low_y & (luma > 150.0)
        out[sole, 0] = 48
        out[sole, 1] = 46
        out[sole, 2] = 44
    return clamp_mineral_palette(out)


def build_pei_noble_leg(gu_slate_leg: np.ndarray, pei_raw: np.ndarray) -> np.ndarray:
    """Splice Pei Zhao's vertical gold-trimmed black Qingyun noble boot onto straight slate thigh."""
    boot = extract_clean_part(pei_raw, (885, 546, 1012, 736))
    out = gu_slate_leg.copy()
    h, w, _ = out.shape
    # Clear lower shin+boot below y=184 on gu_slate_leg and paste Pei's noble boot aligned to shin x-center!
    shin_xs = np.where(out[180, :, 3] > 32)[0]
    target_cx = float(np.mean(shin_xs)) if len(shin_xs) else 50.0
    boot_top_xs = np.where(boot[12, :, 3] > 32)[0]
    boot_cx = float(np.mean(boot_top_xs)) if len(boot_top_xs) else boot.shape[1] * 0.35

    target_h = h - 180
    bh, bw, _ = boot.shape
    scale = target_h / max(1.0, float(bh))
    nw = max(1, int(round(bw * scale)))
    nh = target_h
    boot_rs = cv2.resize(boot, (nw, nh), interpolation=cv2.INTER_AREA)

    # Feather old leg out over y=180..198
    for ry in range(180, h):
        fade = max(0.0, 1.0 - (ry - 180) / 16.0)
        out[ry, :, 3] = np.round(out[ry, :, 3].astype(np.float32) * fade).astype(np.uint8)
        out[ry, out[ry, :, 3] == 0, :3] = 0

    ox = int(round(target_cx - boot_cx * scale))
    canvas_w = max(w, ox + nw + 2)
    if canvas_w > w:
        padded = np.zeros((h, canvas_w, 4), dtype=np.uint8)
        padded[:, :w] = out
        out = padded
        w = canvas_w

    for by in range(nh):
        dy = 180 + by
        if dy >= h:
            break
        fade_in = min(1.0, (by + 1) / 12.0)
        for bx in range(nw):
            dx = ox + bx
            if 0 <= dx < w:
                sa = (boot_rs[by, bx, 3] / 255.0) * fade_in
                if sa <= 0.005:
                    continue
                da = out[dy, dx, 3] / 255.0
                oa = sa + da * (1.0 - sa)
                out[dy, dx, :3] = np.clip(
                    (boot_rs[by, bx, :3].astype(np.float32) * sa + out[dy, dx, :3].astype(np.float32) * da * (1.0 - sa)) / max(1e-5, oa),
                    0,
                    255,
                ).astype(np.uint8)
                out[dy, dx, 3] = int(round(oa * 255.0))
    return clamp_mineral_palette(out)


def rotate_rgba(rgba: np.ndarray, angle_deg: float) -> np.ndarray:
    """Rotate RGBA counter-clockwise by angle_deg and tight-crop alpha."""
    im = Image.fromarray(rgba, mode="RGBA").rotate(angle_deg, resample=Image.Resampling.BICUBIC, expand=True)
    arr = np.asarray(im, dtype=np.uint8)
    ys, xs = np.where(arr[..., 3] > 16)
    if len(ys) == 0:
        return arr
    return clamp_mineral_palette(arr[max(0, int(ys.min()) - 2) : min(arr.shape[0], int(ys.max()) + 3), max(0, int(xs.min()) - 2) : min(arr.shape[1], int(xs.max()) + 3)])


def _band_cx(rgba: np.ndarray, y0f: float, y1f: float, fallback: float) -> float:
    h, w, _ = rgba.shape
    r0 = max(0, min(h - 1, int(round(h * y0f))))
    r1 = max(r0 + 1, min(h, int(round(h * y1f))))
    ys, xs = np.where(rgba[r0:r1, :, 3] > 32)
    return round(float(np.mean(xs)), 1) if len(xs) else round(fallback, 1)


def _band_span(rgba: np.ndarray, y0f: float, y1f: float) -> tuple[float, float]:
    h, w, _ = rgba.shape
    r0 = max(0, min(h - 1, int(round(h * y0f))))
    r1 = max(r0 + 1, min(h, int(round(h * y1f))))
    ys, xs = np.where(rgba[r0:r1, :, 3] > 32)
    if len(xs) == 0:
        return (w * 0.15, w * 0.85)
    return (float(xs.min()), float(xs.max()))


def measure_arm_joints(rgba: np.ndarray, is_right_near: bool) -> dict[str, list[float]]:
    """Auto-measure shoulder, elbow, and hand/fist coordinates inside an arm crop."""
    h, w, _ = rgba.shape
    # Top-left or top-center cap is always the shoulder socket!
    top_ys, top_xs = np.where(rgba[: max(12, int(h * 0.28)), :, 3] > 32)
    if not is_right_near and w > h * 1.05:
        # Horizontal raised arm (like Gu/Pei mudra arm_l or Shen vial arm_l): shoulder is left-top!
        left_ys, left_xs = np.where(rgba[:, : max(16, int(w * 0.25)), 3] > 32)
        sh_x = float(np.mean(left_xs)) if len(left_xs) else w * 0.18
        sh_y = float(np.mean(left_ys)) if len(left_ys) else h * 0.24
        elb_x = round(w * 0.44, 1)
        elb_y = round(h * 0.76, 1)
        fist_x = round(w * 0.88, 1)
        fist_y = round(_band_cx(np.transpose(rgba, (1, 0, 2)), 0.80, 0.98, h * 0.35), 1)
        return {"sh": [round(sh_x, 1), round(sh_y, 1)], "elb": [elb_x, elb_y], "fist": [fist_x, fist_y], "mode": "horiz"}

    sh_x = float(np.mean(top_xs)) if len(top_xs) else w * 0.38
    sh_y = float(np.percentile(top_ys, 35)) if len(top_ys) else h * 0.12
    elb_x = _band_cx(rgba, 0.50, 0.64, w * 0.36)
    elb_y = round(h * 0.57, 1)
    # Fist/hand is near bottom-right (or rightmost lower half)
    low_r0 = int(h * 0.45)
    lys, lxs = np.where(rgba[low_r0:, :, 3] > 32)
    if len(lxs):
        # Pick 88th percentile x in lower half for forward-reaching hand, or bottom-most centroid for vertical arm
        max_x = float(np.percentile(lxs, 90))
        sel = lxs >= (max_x - 18.0)
        fist_x = float(np.mean(lxs[sel]))
        fist_y = low_r0 + float(np.mean(lys[sel]))
    else:
        fist_x, fist_y = w * 0.75, h * 0.88
    return {"sh": [round(sh_x, 1), round(sh_y, 1)], "elb": [round(elb_x, 1), elb_y], "fist": [round(fist_x, 1), round(fist_y, 1)]}


def pack_atlas_shelf(parts: dict[str, np.ndarray], pad: int = 8) -> tuple[np.ndarray, np.ndarray, dict[str, list[int]]]:
    """Pack RGBA parts + synthesized normal maps into matching compact atlases with `pad` px margin."""
    items = sorted(parts.items(), key=lambda kv: kv[1].shape[0], reverse=True)
    total_area = sum((arr.shape[1] + pad * 2) * (arr.shape[0] + pad * 2) for _, arr in items)
    max_w = max(arr.shape[1] + pad * 2 for _, arr in items)
    target_w = max(max_w, int(2 ** math.ceil(math.log2(max(256.0, math.sqrt(total_area * 1.25))))))
    if target_w > 1024 and max_w <= 1024:
        target_w = 1024

    placements: dict[str, list[int]] = {}
    cur_x, cur_y, row_h = pad, pad, 0
    for name, arr in items:
        h, w, _ = arr.shape
        if cur_x + w + pad > target_w and cur_x > pad:
            cur_x = pad
            cur_y += row_h + pad
            row_h = 0
        placements[name] = [cur_x, cur_y, w, h]
        cur_x += w + pad
        row_h = max(row_h, h)

    atlas_h = cur_y + row_h + pad
    # Round height to multiple of 16 for clean GPU mipmaps
    atlas_h = int(math.ceil(atlas_h / 16.0) * 16)
    atlas_d = np.zeros((atlas_h, target_w, 4), dtype=np.uint8)
    atlas_n = np.zeros((atlas_h, target_w, 4), dtype=np.uint8)
    atlas_n[..., 0] = 128
    atlas_n[..., 1] = 128
    atlas_n[..., 2] = 255
    atlas_n[..., 3] = 255

    for name, arr in items:
        ox, oy, w, h = placements[name]
        atlas_d[oy : oy + h, ox : ox + w] = arr
        atlas_n[oy : oy + h, ox : ox + w] = make_normal_map(arr)

    return clamp_mineral_palette(atlas_d), atlas_n, placements


def load_raw_rgb(fn: str) -> np.ndarray:
    return np.asarray(Image.open(SRC_DIR / fn).convert("RGB"), dtype=np.uint8)


def assemble_preview_card(
    canvas: Image.Image,
    atlas_d: np.ndarray,
    cfg: dict[str, Any],
    origin_xy: tuple[int, int],
    use_back: bool = False,
) -> None:
    """Render static rest-pose assembly onto calibration preview board to verify every joint."""
    ox, oy = origin_xy
    pelvis_y = float(cfg["pelvis_y"])
    parts_meta: dict[str, Any] = cfg["parts"]

    def paste_part(pname: str, world_pos: tuple[float, float], scale_xy: tuple[float, float], rot_deg: float = 0.0, piv_override: list[float] | None = None) -> None:
        if pname not in parts_meta:
            return
        pm = parts_meta[pname]
        rx, ry, rw, rh = pm["rect"]
        crop = Image.fromarray(atlas_d[ry : ry + rh, rx : rx + rw], mode="RGBA")
        piv = piv_override if piv_override is not None else pm.get("pivot", [rw * 0.5, rh * 0.5])
        sw = max(1, int(round(rw * abs(scale_xy[0]))))
        sh = max(1, int(round(rh * abs(scale_xy[1]))))
        scaled = crop.resize((sw, sh), Image.Resampling.LANCZOS)
        if scale_xy[0] < 0:
            scaled = scaled.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        px = piv[0] * abs(scale_xy[0])
        py = piv[1] * abs(scale_xy[1])
        if scale_xy[0] < 0:
            px = sw - px
        if abs(rot_deg) > 0.2:
            # Pad around pivot so rotation pivots cleanly around (px, py)
            rad = max(sw, sh) + 20
            tmp = Image.new("RGBA", (rad * 2, rad * 2), (0, 0, 0, 0))
            tmp.paste(scaled, (int(round(rad - px)), int(round(rad - py))))
            # PIL rotate is counter-clockwise; Godot +deg is clockwise -> -rot_deg!
            tmp = tmp.rotate(-rot_deg, resample=Image.Resampling.BICUBIC)
            canvas.alpha_composite(tmp, (int(round(ox + world_pos[0] - rad)), int(round(oy + world_pos[1] - rad))))
        else:
            canvas.alpha_composite(scaled, (int(round(ox + world_pos[0] - px)), int(round(oy + world_pos[1] - py))))

    torso_key = "torso_ne" if (use_back and "torso_ne" in parts_meta) else "torso"
    head_key = "head_ne" if (use_back and "head_ne" in parts_meta) else "head"
    skirt_key = "skirt_ne" if (use_back and "skirt_ne" in parts_meta) else "skirt"

    t_meta = parts_meta[torso_key]
    t_sc_val = t_meta["scale"]
    if isinstance(t_sc_val, list):
        t_scx, t_scy = float(t_sc_val[0]), float(t_sc_val[1])
    else:
        t_scx = t_scy = float(t_sc_val)
    t_piv = t_meta["pivot"]
    neck_off = [(t_meta["neck"][0] - t_piv[0]) * t_scx, (t_meta["neck"][1] - t_piv[1]) * t_scy]
    shr_off = [(t_meta["sh_r"][0] - t_piv[0]) * t_scx, (t_meta["sh_r"][1] - t_piv[1]) * t_scy]
    shl_off = [(t_meta["sh_l"][0] - t_piv[0]) * t_scx, (t_meta["sh_l"][1] - t_piv[1]) * t_scy]
    if use_back:
        shr_off, shl_off = shl_off, shr_off

    leg_sc = float(parts_meta["leg"]["scale"])
    leg_hip = parts_meta["leg"]["hip"]
    sk_sc = parts_meta[skirt_key]["scale"]

    # Back-to-front draw order
    if "ribbons" in parts_meta:
        rm = parts_meta["ribbons"]
        r_sc = float(rm["scale"])
        if rm.get("anchor", "crown") == "waist":
            paste_part("ribbons", (-4.0, pelvis_y - 3.0), (r_sc, r_sc))
        elif not use_back:
            paste_part("ribbons", (neck_off[0] - 6.0, pelvis_y + neck_off[1] - 24.0), (r_sc, r_sc))

    if not use_back and "back_prop" in parts_meta:
        bp = parts_meta["back_prop"]
        paste_part("back_prop", (bp["pos"][0], pelvis_y + bp["pos"][1]), (bp["scale"], bp["scale"]), bp["rot"])

    if "arm_l" in parts_meta:
        al = parts_meta["arm_l"]
        paste_part("arm_l", (shl_off[0], pelvis_y + shl_off[1]), (al["scale"], al["scale"]), float(al.get("base_rot", 0.0)), al["sh"])

    if use_back and "arm_r" in parts_meta:
        ar = parts_meta["arm_r"]
        ar_sc = float(ar["scale"])
        fist_dx = (ar["fist"][0] - ar["sh"][0]) * ar_sc
        fist_dy = (ar["fist"][1] - ar["sh"][1]) * ar_sc
        if "weapon" in parts_meta:
            wp = parts_meta["weapon"]
            paste_part("weapon", (shr_off[0] + fist_dx, pelvis_y + shr_off[1] + fist_dy), (wp["scale"], wp["scale"]), wp["base_rot"])
        paste_part("arm_r", (shr_off[0], pelvis_y + shr_off[1]), (ar_sc, ar_sc), float(ar.get("base_rot", 0.0)), ar["sh"])

    paste_part("leg", (-6.5, pelvis_y - 2.5), (leg_sc, leg_sc * 0.96), 9.0, leg_hip)
    paste_part("leg", (5.5, pelvis_y + 2.0), (leg_sc, leg_sc), -8.0, leg_hip)
    paste_part(skirt_key, (0.0, pelvis_y - 2.0), (sk_sc[0], sk_sc[1]))
    paste_part(torso_key, (0.0, pelvis_y), (t_scx, t_scy))

    h_sc = float(parts_meta[head_key]["scale"])
    paste_part(head_key, (neck_off[0], pelvis_y + neck_off[1]), (h_sc, h_sc))

    if use_back:
        if "ribbons" in parts_meta:
            rm = parts_meta["ribbons"]
            if rm.get("anchor", "crown") == "crown" and not rm.get("hide_ne", False):
                r_sc = float(rm["scale"])
                paste_part("ribbons", (neck_off[0] - 6.0, pelvis_y + neck_off[1] - 22.0), (r_sc, r_sc))
        if "back_prop" in parts_meta:
            bp = parts_meta["back_prop"]
            paste_part("back_prop", (bp.get("pos_ne", bp["pos"])[0], pelvis_y + bp.get("pos_ne", bp["pos"])[1]), (bp["scale"], bp["scale"]), bp.get("rot_ne", bp["rot"]))

    if (not use_back) and "arm_r" in parts_meta:
        ar = parts_meta["arm_r"]
        ar_sc = float(ar["scale"])
        fist_dx = (ar["fist"][0] - ar["sh"][0]) * ar_sc
        fist_dy = (ar["fist"][1] - ar["sh"][1]) * ar_sc
        if "weapon" in parts_meta:
            wp = parts_meta["weapon"]
            paste_part("weapon", (shr_off[0] + fist_dx, pelvis_y + shr_off[1] + fist_dy), (wp["scale"], wp["scale"]), wp["base_rot"])
        paste_part("arm_r", (shr_off[0], pelvis_y + shr_off[1]), (ar_sc, ar_sc), float(ar.get("base_rot", 0.0)), ar["sh"])


def make_torso_entry(arr: np.ndarray, rect: list[int], scale: float, waist_yf: float = 0.69, width_aspect: float = 0.90) -> dict[str, Any]:
    h, w, _ = arr.shape
    wy = round(h * waist_yf, 1)
    wx = _band_cx(arr, waist_yf - 0.06, waist_yf + 0.06, w * 0.52)
    nx = _band_cx(arr, 0.02, 0.16, w * 0.50)
    ny = round(h * 0.14, 1)
    x_min, x_max = _band_span(arr, 0.20, 0.36)
    return {
        "rect": rect,
        "pivot": [wx, wy],
        "scale": [round(scale * width_aspect, 4), round(scale, 4)],
        "neck": [nx, ny],
        "sh_r": [round(x_min + w * 0.22, 1), round(h * 0.30, 1)],
        "sh_l": [round(x_max - w * 0.21, 1), round(h * 0.30, 1)],
    }


def make_head_entry(arr: np.ndarray, rect: list[int], target_px_h: float, neck_yf: float = 0.92) -> dict[str, Any]:
    h, w, _ = arr.shape
    nx = _band_cx(arr, 0.80, 0.98, w * 0.52)
    ny = round(h * neck_yf, 1)
    sc = target_px_h / max(1.0, ny)
    return {"rect": rect, "pivot": [nx, ny], "scale": round(sc, 4)}


def make_skirt_entry(arr: np.ndarray, rect: list[int], target_w_px: float, target_h_px: float) -> dict[str, Any]:
    h, w, _ = arr.shape
    wx = _band_cx(arr, 0.02, 0.14, w * 0.50)
    wy = round(h * 0.05, 1)
    return {
        "rect": rect,
        "pivot": [wx, wy],
        "scale": [round(target_w_px / max(1.0, float(w)), 4), round(target_h_px / max(1.0, h - wy), 4)],
    }


def build_all_rigs(preview_out: Path | None = None) -> list[dict[str, Any]]:
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    raw_gu = load_raw_rgb("gu_skeletal_parts_raw.jpg")
    raw_pei = load_raw_rgb("pei_skeletal_parts_raw.jpg")
    raw_shen = load_raw_rgb("shen_skeletal_parts_raw.jpg")
    raw_back = load_raw_rgb("party_back_parts_raw.jpg")
    raw_back_clean = load_raw_rgb("party_back_clean_raw.jpg")
    raw_relax = load_raw_rgb("party_relaxed_arms_swords_raw.jpg")
    raw_enem = load_raw_rgb("enemies_humanoid_parts_raw.jpg")
    raw_npcs = load_raw_rgb("npcs_town_parts_raw.jpg")

    # Shared canonical straight 3/4-right leg bases (129x367, hip=(40,24), knee=(50,180), ankle=(56,326), sole=(74,358))
    leg_martial_raw = extract_clean_part(raw_gu, (1000, 345, 1148, 745))
    leg_cloth_raw = extract_clean_part(raw_shen, (1000, 345, 1148, 745))

    gu_leg = tint_leg_trousers(leg_martial_raw, (48.0, 64.0, 62.0))
    pei_leg = build_pei_noble_leg(tint_leg_trousers(leg_martial_raw, (58.0, 72.0, 74.0)), raw_pei)
    shen_leg = leg_cloth_raw.copy()
    rogue_leg = tint_leg_trousers(leg_martial_raw, (38.0, 40.0, 42.0), boot_dark=True)
    shaman_leg = tint_leg_trousers(leg_cloth_raw, (76.0, 60.0, 44.0), boot_dark=True)
    elder_leg = tint_leg_trousers(leg_cloth_raw, (92.0, 74.0, 52.0), boot_dark=True)
    peddler_leg = tint_leg_trousers(leg_martial_raw, (74.0, 84.0, 82.0), boot_dark=True)
    zhou_leg = tint_leg_trousers(leg_cloth_raw, (66.0, 72.0, 56.0), boot_dark=False)

    # Trim peddler torso tiny right-side sleeve stub (x > 642 on raw_npcs) so arm_l attaches cleanly
    ped_torso_crop = raw_npcs[178:500, 470:656].copy()
    ped_torso = extract_clean_part(ped_torso_crop, (0, 0, ped_torso_crop.shape[1], ped_torso_crop.shape[0]))

    # Rogue dagger in raw_enem is angled ~ +26 deg down-right; rotate +25 deg CCW so blade points straight +X like sword!
    rogue_dagger = rotate_rgba(extract_clean_part(raw_enem, (385, 582, 612, 692)), 25.0)

    specs: list[dict[str, Any]] = [
        {
            "id": "gu_changqing",
            "src": "assets_src/rigs/gu_skeletal_parts_raw.jpg",
            "ne_src": "assets_src/rigs/party_back_parts_raw.jpg + assets_src/rigs/party_relaxed_arms_swords_raw.jpg",
            "prompt": (
                "Song-Ming Gongbi ink-and-mineral heavy-color 2D skeletal rig exploded parts sheet on warm Xuan parchment, "
                "35-deg isometric SE front-oblique & NE back-oblique views, 5-head-tall young Taoist swordsman Gu Changqing "
                "in slate-cyan martial robe, relaxed hanging closed-fist offhand sleeve, jade hair-crown, dark bronze-jade sword-box & long jian sword, "
                "crisp iron-wire ink outlines, traditional mineral pigments, zero neon"
            ),
            "post_notes": (
                "Replaced raised mudra offhand arm in Idle/Run with natural downward-hanging closed-fist sleeve (keeping mudra in arm_l_cast for Cast only), "
                "paired classical long jian sword, calibrated 5.0-head-tall proportions & ankle-length skirt, and clamped 0 fluorescent pixels via tools/build_v040_skeletal_rigs.py"
            ),
            "pelvis_y": -80.0,
            "style": "sword",
            "has_back": True,
            "head_px": 37.5,
            "torso_sc": 0.232,
            "torso_width_aspect": 0.87,
            "skirt_wh": (48.0, 72.0),
            "arm_r_sc": 0.188,
            "arm_l_sc": 0.148,
            "arm_l_cast_sc": 0.192,
            "raw_parts": {
                "head": extract_clean_part(raw_gu, (82, 24, 330, 352)),
                "ribbons": extract_clean_part(raw_gu, (344, 24, 536, 396), max_k=2),
                "torso": extract_clean_part(raw_gu, (564, 24, 838, 376)),
                "back_prop": extract_clean_part(raw_gu, (908, 24, 1086, 352)),
                "arm_r": extract_clean_part(raw_gu, (42, 368, 275, 720)),
                "arm_l": extract_clean_part(raw_relax, (150, 50, 370, 475)),
                "arm_l_cast": extract_clean_part(raw_gu, (248, 368, 508, 645)),
                "skirt": extract_clean_part(raw_gu, (510, 376, 825, 745)),
                "leg": gu_leg,
                "weapon": extract_clean_part(raw_relax, (60, 612, 655, 712)),
                "head_ne": extract_clean_part(raw_back, (76, 38, 262, 200)),
                "torso_ne": extract_clean_part(raw_back, (74, 195, 264, 456)),
                "skirt_ne": extract_clean_part(raw_back, (48, 458, 276, 736)),
            },
            "arm_l_override": {"sh": [48.0, 28.0], "elb": [72.0, 225.0], "fist": [155.0, 372.0], "base_rot": -6.0},
            "weapon_cfg": {"grip_xf": 0.135, "scale": 0.148, "base_rot": 34.0},
            "back_cfg": {"scale": 0.232, "pos": [-6.0, -24.0], "rot": -26.0, "pos_ne": [0.0, -24.0], "rot_ne": -24.0},
            "ribbons_sc": 0.180,
            "ribbon_anchor": "crown",
        },
        {
            "id": "pei_zhao",
            "src": "assets_src/rigs/pei_skeletal_parts_raw.jpg",
            "ne_src": "assets_src/rigs/party_back_clean_raw.jpg + assets_src/rigs/party_relaxed_arms_swords_raw.jpg",
            "prompt": (
                "Song-Ming Gongbi ink-and-mineral heavy-color 2D skeletal rig exploded parts sheet on warm Xuan parchment, "
                "35-deg isometric SE front-oblique & NE back-oblique views, noble Qingyun Sect senior swordsman Pei Zhao "
                "in ivory-white & gold-cloud brocade martial robe, relaxed hanging closed-fist sleeve, white-gold cloud cape & long broadsword, "
                "crisp iron-wire ink outlines, traditional mineral pigments, zero neon"
            ),
            "post_notes": (
                "Replaced raised mudra offhand arm in Idle/Run with natural downward-hanging closed-fist ivory sleeve (keeping mudra in arm_l_cast for Cast only), "
                "paired long Qingyun broad-jian sword, sealed ivory silk seams, calibrated 5.0-head-tall proportions & ankle-length skirt via tools/build_v040_skeletal_rigs.py"
            ),
            "pelvis_y": -82.0,
            "style": "greatsword",
            "has_back": True,
            "head_px": 38.0,
            "torso_sc": 0.240,
            "torso_width_aspect": 0.88,
            "skirt_wh": (50.0, 74.0),
            "arm_r_sc": 0.195,
            "arm_l_sc": 0.152,
            "arm_l_cast_sc": 0.198,
            "raw_parts": {
                "head": extract_clean_part(raw_pei, (125, 34, 300, 320)),
                "ribbons": extract_clean_part(raw_pei, (365, 34, 520, 396), max_k=2),
                "torso": extract_clean_part(raw_pei, (595, 36, 815, 368), seal_segments=[(37, 302, 196, 302)]),
                "back_prop": extract_clean_part(raw_pei, (895, 36, 1225, 380)),
                "arm_r": extract_clean_part(raw_pei, (68, 380, 258, 690), seal_segments=[(63, 19, 97, 70)]),
                "arm_l": extract_clean_part(raw_relax, (555, 50, 765, 475)),
                "arm_l_cast": extract_clean_part(raw_pei, (256, 405, 500, 600), seal_segments=[(34, 14, 7, 50)]),
                "skirt": extract_clean_part(raw_pei, (526, 395, 802, 726), seal_segments=[(89, 20, 194, 20)]),
                "leg": pei_leg,
                "weapon": extract_clean_part(raw_relax, (705, 605, 1340, 716)),
                "head_ne": extract_clean_part(raw_back_clean, (82, 36, 260, 412)),
                "torso_ne": extract_clean_part(raw_back_clean, (375, 52, 602, 310)),
                "skirt_ne": extract_clean_part(raw_back_clean, (356, 330, 636, 738)),
            },
            "arm_l_override": {"sh": [46.0, 28.0], "elb": [68.0, 225.0], "fist": [146.0, 372.0], "base_rot": -6.0},
            "head_ne_override": {"pivot": [104.0, 148.0], "scale": 0.252},
            "torso_ne_waist_yf": 0.82,
            "weapon_cfg": {"grip_xf": 0.145, "scale": 0.150, "base_rot": 32.0},
            "back_cfg": {"scale": 0.205, "pos": [-3.0, -43.0], "rot": -2.0, "piv_yf": 0.08, "pos_ne": [0.0, -45.0], "rot_ne": 0.0},
            "ribbons_sc": 0.180,
            "ribbon_anchor": "crown",
            "ribbon_hide_ne": True,
        },
        {
            "id": "shen_qinghe",
            "src": "assets_src/rigs/shen_skeletal_parts_raw.jpg",
            "ne_src": "assets_src/rigs/party_back_clean_raw.jpg + assets_src/rigs/party_relaxed_arms_swords_raw.jpg",
            "prompt": (
                "Song-Ming Gongbi ink-and-mineral heavy-color 2D skeletal rig exploded parts sheet on warm Xuan parchment, "
                "35-deg isometric SE front-oblique & NE back-oblique views, Jishi Pharmacy healer Shen Qinghe in ivory silk "
                "top & celadon-green pleated skirt, downward-draping wide silk sleeve, braided bun, woven bamboo herb basket, "
                "crisp iron-wire ink outlines, traditional mineral pigments, zero neon"
            ),
            "post_notes": (
                "Replaced raised bottle offhand sleeve in Idle/Run with natural downward-draping celadon-trimmed wide silk sleeve "
                "(keeping celadon vial in arm_l_cast for Cast only), calibrated 5.0-head-tall proportions & ankle-length pleated skirt via tools/build_v040_skeletal_rigs.py"
            ),
            "pelvis_y": -75.0,
            "style": "healer",
            "has_back": True,
            "head_px": 34.5,
            "torso_sc": 0.214,
            "torso_width_aspect": 0.90,
            "skirt_wh": (49.0, 72.0),
            "arm_r_sc": 0.165,
            "arm_l_sc": 0.125,
            "arm_l_cast_sc": 0.168,
            "raw_parts": {
                "head": extract_clean_part(raw_shen, (96, 56, 302, 320)),
                "ribbons": extract_clean_part(raw_shen, (378, 34, 510, 398), max_k=2),
                "torso": extract_clean_part(raw_shen, (598, 36, 810, 412)),
                "back_prop": extract_clean_part(raw_shen, (925, 62, 1136, 322)),
                "arm_r": extract_clean_part(raw_shen, (66, 382, 286, 722), max_k=2, seal_segments=[(76, 13, 89, 53)]),
                "arm_l": extract_clean_part(raw_relax, (965, 50, 1230, 568)),
                "arm_l_cast": extract_clean_part(raw_shen, (262, 408, 516, 686), seal_segments=[(33, 13, 7, 61)]),
                "skirt": extract_clean_part(raw_shen, (528, 396, 800, 726)),
                "leg": shen_leg,
                "head_ne": extract_clean_part(raw_back_clean, (756, 46, 948, 256)),
                "torso_ne": extract_clean_part(raw_back_clean, (1072, 66, 1284, 336)),
                "skirt_ne": extract_clean_part(raw_back_clean, (1054, 338, 1308, 738)),
            },
            "arm_r_override": {"sh": [42.0, 26.0], "elb": [56.0, 210.0], "fist": [132.0, 165.0], "base_rot": 10.0},
            "arm_l_override": {"sh": [42.0, 28.0], "elb": [82.0, 240.0], "fist": [205.0, 382.0], "base_rot": 2.0},
            "arm_l_cast_override": {"sh": [30.0, 28.0], "elb": [112.0, 175.0], "fist": [204.0, 112.0], "mode": "horiz"},
            "torso_waist_yf": 0.62,
            "torso_ne_waist_yf": 0.72,
            "head_ne_neck_yf": 0.89,
            "back_cfg": {"scale": 0.166, "pos": [-7.5, -24.0], "rot": -6.0, "pos_ne": [-1.0, -25.0], "rot_ne": -2.0},
            "ribbons_sc": 0.168,
            "ribbon_anchor": "waist",
        },
        {
            "id": "enemy_rogue_cultivator",
            "src": "assets_src/rigs/enemies_humanoid_parts_raw.jpg",
            "prompt": (
                "Song-Ming Gongbi ink-and-mineral heavy-color 2D skeletal rig exploded parts sheet on warm Xuan parchment, "
                "35-deg isometric SE view, bamboo-hat rogue cultivator assassin in charcoal robe with dual short blades "
                "and hooded miasma shaman in woven straw cloak with gnarled staff, crisp iron-wire ink outlines, zero neon"
            ),
            "post_notes": (
                "Alpha cutout, rotated angled short blade +25 deg CCW to align horizontal grip pivot, darkened stealth cloth "
                "trousers & boot soles, calibrated 5.0-head-tall proportions & clamped 0 fluorescent pixels via tools/build_v040_skeletal_rigs.py"
            ),
            "pelvis_y": -78.0,
            "style": "dagger",
            "has_back": False,
            "head_px": 34.5,
            "torso_sc": 0.224,
            "torso_width_aspect": 0.90,
            "torso_waist_yf": 0.82,
            "skirt_wh": (50.0, 68.0),
            "arm_r_sc": 0.205,
            "arm_l_sc": 0.205,
            "raw_parts": {
                "head": extract_clean_part(raw_enem, (54, 42, 304, 252)),
                "torso": extract_clean_part(raw_enem, (304, 82, 498, 330)),
                "skirt": extract_clean_part(raw_enem, (66, 364, 308, 716)),
                "leg": rogue_leg,
                "arm_r": extract_clean_part(raw_enem, (330, 354, 490, 568)),
                "arm_l": extract_clean_part(raw_enem, (518, 120, 680, 356)),
                "weapon": rogue_dagger,
            },
            "weapon_cfg": {"grip_xf": 0.18, "scale": 0.235, "base_rot": 22.0, "dual_offhand": True},
        },
        {
            "id": "enemy_miasma_shaman",
            "src": "assets_src/rigs/enemies_humanoid_parts_raw.jpg",
            "prompt": (
                "Song-Ming Gongbi ink-and-mineral heavy-color 2D skeletal rig exploded parts sheet on warm Xuan parchment, "
                "35-deg isometric SE view, bamboo-hat rogue cultivator assassin in charcoal robe with dual short blades "
                "and hooded miasma shaman in woven straw cloak with gnarled staff, crisp iron-wire ink outlines, zero neon"
            ),
            "post_notes": (
                "Alpha cutout of straw-cloaked shaman parts & tall gnarled miasma staff, earthy-brown trouser LUT tint, "
                "calibrated 5.0-head-tall proportions & clamped 0 fluorescent pixels via tools/build_v040_skeletal_rigs.py"
            ),
            "pelvis_y": -74.0,
            "style": "staff",
            "has_back": False,
            "head_px": 31.0,
            "torso_sc": 0.212,
            "torso_width_aspect": 0.92,
            "torso_waist_yf": 0.80,
            "skirt_wh": (54.0, 66.0),
            "arm_r_sc": 0.200,
            "arm_l_sc": 0.200,
            "raw_parts": {
                "head": extract_clean_part(raw_enem, (774, 48, 938, 236)),
                "torso": extract_clean_part(raw_enem, (908, 114, 1232, 390)),
                "skirt": extract_clean_part(raw_enem, (702, 380, 972, 724)),
                "leg": shaman_leg,
                "arm_r": extract_clean_part(raw_enem, (972, 448, 1108, 692)),
                "arm_l": extract_clean_part(raw_enem, (1114, 448, 1230, 706)),
                "weapon": extract_clean_part(raw_enem, (1246, 230, 1330, 718)),
            },
            "weapon_cfg": {"grip_xf": 0.50, "grip_yf": 0.44, "scale": 0.255, "base_rot": 8.0},
        },
        {
            "id": "npc_elder",
            "src": "assets_src/rigs/npcs_town_parts_raw.jpg",
            "prompt": (
                "Song-Ming Gongbi ink-and-mineral heavy-color 2D skeletal rig exploded parts sheet on warm Xuan parchment, "
                "35-deg isometric SE view, three Tingyu Town folk NPCs: elderly white-haired woodcutter in patched tan coat, "
                "bamboo-hat wandering curio peddler with gourd, and portly shop steward Zhou with abacus, crisp ink lines, zero neon"
            ),
            "post_notes": (
                "Alpha cutout of elderly woodcutter head/coat/skirt, warm ochre-brown trouser & cloth-shoe LUT tint, "
                "calibrated 5.0-head-tall proportions & clamped 0 fluorescent pixels via tools/build_v040_skeletal_rigs.py"
            ),
            "pelvis_y": -74.0,
            "style": "npc_calm",
            "has_back": False,
            "head_px": 31.5,
            "torso_sc": 0.215,
            "torso_width_aspect": 0.92,
            "torso_waist_yf": 0.68,
            "skirt_wh": (50.0, 56.0),
            "arm_r_sc": 0.200,
            "raw_parts": {
                "head": extract_clean_part(raw_npcs, (132, 28, 246, 200)),
                "torso": extract_clean_part(raw_npcs, (48, 198, 324, 532)),
                "skirt": extract_clean_part(raw_npcs, (84, 530, 294, 730)),
                "leg": elder_leg,
            },
        },
        {
            "id": "npc_peddler",
            "src": "assets_src/rigs/npcs_town_parts_raw.jpg",
            "prompt": (
                "Song-Ming Gongbi ink-and-mineral heavy-color 2D skeletal rig exploded parts sheet on warm Xuan parchment, "
                "35-deg isometric SE view, three Tingyu Town folk NPCs: elderly white-haired woodcutter in patched tan coat, "
                "bamboo-hat wandering curio peddler with gourd, and portly shop steward Zhou with abacus, crisp ink lines, zero neon"
            ),
            "post_notes": (
                "Trimmed right-shoulder sleeve stub at x=656 for clean arm_l attachment, slate-grey trouser LUT tint, "
                "calibrated 5.0-head-tall proportions & clamped 0 fluorescent pixels via tools/build_v040_skeletal_rigs.py"
            ),
            "pelvis_y": -78.0,
            "style": "npc_calm",
            "has_back": False,
            "head_px": 35.0,
            "torso_sc": 0.222,
            "torso_width_aspect": 0.90,
            "torso_waist_yf": 0.72,
            "skirt_wh": (50.0, 66.0),
            "arm_r_sc": 0.198,
            "arm_l_sc": 0.198,
            "raw_parts": {
                "head": extract_clean_part(raw_npcs, (482, 32, 708, 194)),
                "torso": ped_torso,
                "skirt": extract_clean_part(raw_npcs, (466, 496, 682, 736)),
                "leg": peddler_leg,
                "arm_r": extract_clean_part(raw_npcs, (688, 466, 878, 698)),
                "arm_l": extract_clean_part(raw_npcs, (298, 474, 404, 678)),
            },
            "arm_r_override": {"sh": [30.0, 28.0], "elb": [48.0, 145.0], "fist": [148.0, 192.0], "base_rot": -16.0},
            "arm_l_override": {"sh": [26.0, 28.0], "elb": [52.0, 128.0], "fist": [78.0, 185.0]},
        },
        {
            "id": "npc_steward_zhou",
            "src": "assets_src/rigs/npcs_town_parts_raw.jpg",
            "prompt": (
                "Song-Ming Gongbi ink-and-mineral heavy-color 2D skeletal rig exploded parts sheet on warm Xuan parchment, "
                "35-deg isometric SE view, three Tingyu Town folk NPCs: elderly white-haired woodcutter in patched tan coat, "
                "bamboo-hat wandering curio peddler with gourd, and portly shop steward Zhou with abacus, crisp ink lines, zero neon"
            ),
            "post_notes": (
                "Alpha cutout of shop steward Zhou & abacus arms, rotated left arm -18 deg CW for natural resting pose, "
                "olive-cloth trouser LUT tint, calibrated 5.0-head-tall proportions & clamped 0 fluorescent pixels via tools/build_v040_skeletal_rigs.py"
            ),
            "pelvis_y": -77.0,
            "style": "npc_abacus",
            "has_back": False,
            "head_px": 32.5,
            "torso_sc": 0.224,
            "torso_width_aspect": 0.93,
            "torso_waist_yf": 0.86,
            "skirt_wh": (52.0, 68.0),
            "arm_r_sc": 0.192,
            "arm_l_sc": 0.185,
            "raw_parts": {
                "head": extract_clean_part(raw_npcs, (970, 28, 1074, 190)),
                "torso": extract_clean_part(raw_npcs, (912, 186, 1116, 400)),
                "skirt": extract_clean_part(raw_npcs, (910, 398, 1128, 736)),
                "leg": zhou_leg,
                "arm_r": extract_clean_part(raw_npcs, (1130, 464, 1354, 708)),
                "arm_l": rotate_rgba(extract_clean_part(raw_npcs, (1150, 212, 1302, 498)), -18.0),
            },
            "arm_r_override": {"sh": [32.0, 26.0], "elb": [46.0, 165.0], "fist": [152.0, 112.0]},
            "arm_l_override": {"sh": [36.0, 28.0], "elb": [72.0, 155.0], "fist": [96.0, 235.0]},
        },
    ]

    built_records: list[dict[str, Any]] = []
    preview_items: list[tuple[str, np.ndarray, dict[str, Any], bool]] = []

    for sp in specs:
        rid = sp["id"]
        rparts: dict[str, np.ndarray] = sp["raw_parts"]
        atlas_d, atlas_n, rects = pack_atlas_shelf(rparts, pad=8)

        fl_cnt = count_fluorescent_pixels(atlas_d)
        if fl_cnt != 0:
            raise RuntimeError(f"Fluorescent pixel violation on {rid}: {fl_cnt}")

        parts_json: dict[str, Any] = {}
        parts_json["head"] = make_head_entry(rparts["head"], rects["head"], float(sp["head_px"]))
        w_asp = float(sp.get("torso_width_aspect", 0.90))
        parts_json["torso"] = make_torso_entry(
            rparts["torso"], rects["torso"], float(sp["torso_sc"]), float(sp.get("torso_waist_yf", 0.69)), w_asp
        )
        sw_px, sh_px = sp["skirt_wh"]
        parts_json["skirt"] = make_skirt_entry(rparts["skirt"], rects["skirt"], sw_px, sh_px)

        leg_h = rparts["leg"].shape[0]
        leg_sc = abs(float(sp["pelvis_y"])) / max(1.0, 334.0)
        parts_json["leg"] = {
            "rect": rects["leg"],
            "scale": round(leg_sc, 4),
            "hip": [40.0, 24.0],
            "knee": [50.0, 180.0],
            "ankle": [56.0, 326.0],
            "sole": [74.0, float(min(leg_h - 6, 358))],
        }

        if "arm_r" in rparts:
            aj_r = dict(sp["arm_r_override"]) if "arm_r_override" in sp else measure_arm_joints(rparts["arm_r"], is_right_near=True)
            aj_r["rect"] = rects["arm_r"]
            aj_r["scale"] = round(float(sp["arm_r_sc"]), 4)
            parts_json["arm_r"] = aj_r

        if "arm_l" in rparts:
            aj_l = dict(sp["arm_l_override"]) if "arm_l_override" in sp else measure_arm_joints(rparts["arm_l"], is_right_near=False)
            aj_l["rect"] = rects["arm_l"]
            aj_l["scale"] = round(float(sp["arm_l_sc"]), 4)
            parts_json["arm_l"] = aj_l

        if "arm_l_cast" in rparts:
            aj_lc = (
                dict(sp["arm_l_cast_override"])
                if "arm_l_cast_override" in sp
                else measure_arm_joints(rparts["arm_l_cast"], is_right_near=False)
            )
            aj_lc["rect"] = rects["arm_l_cast"]
            aj_lc["scale"] = round(float(sp.get("arm_l_cast_sc", sp["arm_l_sc"])), 4)
            parts_json["arm_l_cast"] = aj_lc

        if "weapon" in rparts:
            wc = sp["weapon_cfg"]
            wh, ww, _ = rparts["weapon"].shape
            gx = round(ww * float(wc.get("grip_xf", 0.16)), 1)
            gy = round(wh * float(wc.get("grip_yf", 0.50)), 1)
            parts_json["weapon"] = {
                "rect": rects["weapon"],
                "pivot": [gx, gy],
                "scale": round(float(wc["scale"]), 4),
                "base_rot": float(wc["base_rot"]),
                "dual_offhand": bool(wc.get("dual_offhand", False)),
            }

        if "back_prop" in rparts:
            bc = sp["back_cfg"]
            bh, bw, _ = rparts["back_prop"].shape
            pyf = float(bc.get("piv_yf", 0.50))
            parts_json["back_prop"] = {
                "rect": rects["back_prop"],
                "pivot": [round(bw * 0.50, 1), round(bh * pyf, 1)],
                "scale": round(float(bc["scale"]), 4),
                "pos": bc["pos"],
                "rot": float(bc["rot"]),
                "pos_ne": bc.get("pos_ne", bc["pos"]),
                "rot_ne": float(bc.get("rot_ne", bc["rot"])),
            }

        if "ribbons" in rparts:
            rh, rw, _ = rparts["ribbons"].shape
            rx = _band_cx(rparts["ribbons"], 0.01, 0.12, rw * 0.50)
            parts_json["ribbons"] = {
                "rect": rects["ribbons"],
                "pivot": [rx, 10.0],
                "scale": round(float(sp["ribbons_sc"]), 4),
                "anchor": str(sp.get("ribbon_anchor", "crown")),
                "hide_ne": bool(sp.get("ribbon_hide_ne", False)),
            }

        if sp["has_back"]:
            if "head_ne_override" in sp:
                ov_h = dict(sp["head_ne_override"])
                ov_h["rect"] = rects["head_ne"]
                parts_json["head_ne"] = ov_h
            else:
                parts_json["head_ne"] = make_head_entry(
                    rparts["head_ne"],
                    rects["head_ne"],
                    float(sp.get("head_ne_px", sp["head_px"])),
                    float(sp.get("head_ne_neck_yf", 0.92)),
                )
            se_t = parts_json["torso"]
            se_t_scy = float(se_t["scale"][1]) if isinstance(se_t["scale"], list) else float(se_t["scale"])
            se_span_px = (float(se_t["pivot"][1]) - float(se_t["neck"][1])) * se_t_scy
            ne_wyf = float(sp.get("torso_ne_waist_yf", 0.69))
            ne_raw_h = float(rparts["torso_ne"].shape[0])
            ne_span_local = max(1.0, ne_raw_h * (ne_wyf - 0.14))
            ne_torso_sc = se_span_px / ne_span_local
            parts_json["torso_ne"] = make_torso_entry(
                rparts["torso_ne"], rects["torso_ne"], ne_torso_sc, ne_wyf, w_asp
            )
            parts_json["skirt_ne"] = make_skirt_entry(rparts["skirt_ne"], rects["skirt_ne"], sw_px, sh_px)

        cfg_doc = {
            "rig_id": rid,
            "atlas_w": int(atlas_d.shape[1]),
            "atlas_h": int(atlas_d.shape[0]),
            "pelvis_y": float(sp["pelvis_y"]),
            "style": sp["style"],
            "has_back_facing": bool(sp["has_back"]),
            "parts": parts_json,
        }

        d_path = OUT_DIR / f"rig_{rid}_atlas.png"
        n_path = OUT_DIR / f"rig_{rid}_atlas_n.png"
        j_path = OUT_DIR / f"rig_{rid}.json"

        Image.fromarray(atlas_d, mode="RGBA").save(d_path, "PNG", optimize=True)
        Image.fromarray(atlas_n, mode="RGBA").save(n_path, "PNG", optimize=True)
        j_path.write_text(json.dumps(cfg_doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

        print(f"Built rig_{rid}: {atlas_d.shape[1]}x{atlas_d.shape[0]} ({d_path.stat().st_size // 1024}KB + {n_path.stat().st_size // 1024}KB)")

        src_desc = sp["src"] if "ne_src" not in sp else f"{sp['src']} + {sp['ne_src']}"
        for out_p, kind in [(d_path, "diffuse"), (n_path, "normal")]:
            built_records.append({
                "path": f"project/assets/rigs/{out_p.name}",
                "src": sp["src"],
                "src_all": src_desc,
                "prompt": sp["prompt"],
                "post_notes": sp["post_notes"],
                "dim": f"{atlas_d.shape[1]}x{atlas_d.shape[0]}",
                "kind": kind,
            })

        preview_items.append((f"{rid} (SE)", atlas_d, cfg_doc, False))
        if sp["has_back"]:
            preview_items.append((f"{rid} (NE)", atlas_d, cfg_doc, True))

    if preview_out is not None:
        cols = 6
        rows = math.ceil(len(preview_items) / cols)
        cw, ch = 220, 240
        board = Image.new("RGBA", (cols * cw, rows * ch), (42, 54, 54, 255))
        dr = ImageDraw.Draw(board)
        for idx, (label, ad, cdoc, is_ne) in enumerate(preview_items):
            c = idx % cols
            r = idx // cols
            ox = c * cw + cw // 2
            oy = r * ch + 205
            dr.line([(c * cw + 16, oy), ((c + 1) * cw - 16, oy)], fill=(196, 158, 92, 180), width=1)
            dr.line([(ox, r * ch + 20), (ox, r * ch + ch - 10)], fill=(120, 150, 148, 90), width=1)
            assemble_preview_card(board, ad, cdoc, (ox, oy), use_back=is_ne)
            dr.text((c * cw + 10, r * ch + 8), label, fill=(238, 228, 204, 255))
        preview_out.parent.mkdir(parents=True, exist_ok=True)
        board.convert("RGB").save(preview_out, "PNG")
        print(f"Saved preview -> {preview_out}")

    return built_records


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def update_manifest(records: list[dict[str, Any]]) -> None:
    doc = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    by_path = {e["path"]: e for e in doc.get("assets", [])}
    for rec in records:
        rel = rec["path"]
        full = REPO_ROOT / rel
        by_path[rel] = {
            "path": rel,
            "source_path": rec["src"],
            "category": "character_skeletal_rig",
            "dimensions": rec["dim"],
            "sha256": sha256_file(full),
            "creation_method": (
                f"AI Tool: Gemini Imagen (generated 2026-11-30; sources: {rec['src_all']}; "
                f"prompt: \"{rec['prompt']}\") | Manual/Script Refinement ({rec['kind']} atlas): {rec['post_notes']}"
            ),
            "generated_date": "2026-11-30",
            "license": LICENSE_TEXT,
        }
    doc["assets"] = [by_path[k] for k in sorted(by_path.keys())]
    MANIFEST_PATH.write_text(json.dumps(doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--preview", type=str, default="", help="Optional preview PNG path")
    args = ap.parse_args()
    prev = Path(args.preview) if args.preview else None
    recs = build_all_rigs(prev)
    update_manifest(recs)
    # 2nd pass verify
    update_manifest(recs)
    print(f"Updated docs/asset-manifest.json with {len(recs)} rig atlas entries.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
