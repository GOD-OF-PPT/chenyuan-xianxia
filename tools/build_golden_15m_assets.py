#!/usr/bin/env python3
"""
Milestone G1 (`v0.2.0-slice`) — Golden First-15-Minutes Overhaul Deterministic Asset Builder.

Builds and registers 15 Song-Ming gongbi & ink-feibai assets in `docs/asset-manifest.json`:
1. `project/assets/ui/frames/narrative_backdrop_tingyu_rain.png` (1920x1080, lossy mode=1)
2. `project/assets/ui/frames/narrative_backdrop_bamboo_ambush.png` (1920x1080, lossy mode=1)
3. `project/assets/ui/frames/cutin_gu_sword_box.png` (980x200 RGBA)
4. `project/assets/ui/frames/cutin_bond_qinglian.png` (980x200 RGBA)
5. `project/assets/ui/frames/cutin_pei_starfall.png` (980x200 RGBA)
6. `project/assets/portraits/rogue_assassin_calm.png` (1024x1280 RGBA, lossy mode=1)
7. `project/assets/portraits/rogue_assassin_cold.png` (1024x1280 RGBA, lossy mode=1)
8. `project/assets/world/prop_town_waterfront_canal.png` (480x332 RGBA)
9. `project/assets/world/prop_town_moored_boat.png` (460x248 RGBA)
10. `project/assets/world/prop_town_lantern_arch.png` (420x342 RGBA)
11. `project/assets/world/prop_sick_woodcutter_mat.png` (280x126 RGBA)
12. `project/assets/vfx/vfx_ancient_sword_echo.png` (320x250 RGBA)
13. `project/assets/vfx/vfx_interrupt_cross_seal.png` (280x280 RGBA)
14. `project/assets/vfx/vfx_fire_lotus_crater.png` (360x260 RGBA)
15. `project/assets/vfx/vfx_sword_box_phantom.png` (240x360 RGBA)

100% deterministic/idempotent across runs, 0 fluorescent pixels (`max>=245 & sat>=0.92 == 0`).
"""

from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parent.parent
if str(REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))

from tools.build_deep_d1_artifact_ui import (  # noqa: E402
    LIC_D1,
    clamp_song_ming_mineral_hsv,
    count_fluorescent_pixels,
)
from tools.build_deep_d1_5_secondary_ui import extract_cream_foreground_rgba  # noqa: E402


def extract_black_vfx_rgba(rgb_arr: np.ndarray, low_luma: float = 14.0, high_luma: float = 68.0) -> np.ndarray:
    """Cleanly extracts luminous ink/gold/fire VFX from a pitch-black plate without dark halo artifacts."""
    f = rgb_arr.astype(np.float32)
    peak = f.max(axis=-1)
    luma = 0.299 * f[..., 0] + 0.587 * f[..., 1] + 0.114 * f[..., 2]
    signal = np.maximum(peak, luma * 1.15)
    alpha = np.clip((signal - low_luma) / max(1.0, high_luma - low_luma), 0.0, 1.0) ** 0.82
    alpha_u8 = cv2.GaussianBlur((alpha * 255.0).astype(np.uint8), (3, 3), 0.55)
    a_f = np.maximum(0.18, alpha_u8.astype(np.float32) / 255.0)[..., None]
    unpremult = np.clip(f / a_f, 0.0, 255.0).astype(np.uint8)
    out = np.zeros((*rgb_arr.shape[:2], 4), dtype=np.uint8)
    out[..., :3] = unpremult
    out[..., 3] = alpha_u8
    # Zero 2px outer border to guarantee clean sprite boundary
    out[:2, :, 3] = 0
    out[-2:, :, 3] = 0
    out[:, :2, 3] = 0
    out[:, -2:, 3] = 0
    return clamp_song_ming_mineral_hsv(out)


def build_stage_backdrops() -> list[dict[str, str]]:
    updates: list[dict[str, str]] = []
    font_path = REPO_ROOT / "project/assets/fonts/NotoSerifCJKsc-Bold.otf"

    # 1. Tingyu Town Rainy Night Street Backdrop (1920x1080)
    src_tingyu = "assets_src/ui/g1_tingyu_rain_stage_raw.jpg"
    arr_t = np.asarray(Image.open(REPO_ROOT / src_tingyu).convert("RGB"), dtype=np.uint8).copy()

    # Clean tiny corner scribble at (1000..1062, 700..726) via deterministic OpenCV Telea inpaint
    mask_corner = np.zeros(arr_t.shape[:2], dtype=np.uint8)
    mask_corner[698:728, 998:1066] = 255
    arr_t = cv2.inpaint(arr_t, mask_corner, 4.0, cv2.INPAINT_TELEA)

    # Replace traditional '草藥鋪' plaque (726..802, 378..410) with clean ebony plaque + Simplified '济世外院'
    pil_t = Image.fromarray(arr_t, mode="RGB")
    drw_t = ImageDraw.Draw(pil_t)
    drw_t.rectangle([727, 380, 801, 407], fill=(48, 39, 30), outline=(146, 118, 72), width=2)
    if font_path.is_file():
        fnt = ImageFont.truetype(str(font_path), 15)
        drw_t.text((764, 393), "济世外院", font=fnt, fill=(214, 184, 126), anchor="mm")

    pil_t_1080 = pil_t.resize((1920, 1080), Image.Resampling.LANCZOS).convert("RGBA")
    rgba_t = clamp_song_ming_mineral_hsv(np.asarray(pil_t_1080, dtype=np.uint8))
    rgba_t[..., 3] = 255
    assert count_fluorescent_pixels(rgba_t) == 0
    rel_t = "project/assets/ui/frames/narrative_backdrop_tingyu_rain.png"
    Image.fromarray(rgba_t, mode="RGBA").save(REPO_ROOT / rel_t, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_t,
            "source_path": src_tingyu,
            "category": "ui_frame",
            "creation_method": (
                f"Gemini Imagen (2026-11-29, Song-Ming rainy night Tingyu street & apothecary backdrop: {src_tingyu}) + "
                "tools/build_golden_15m_assets.py Simplified-Chinese plaque retouch & mineral LUT clamp"
            ),
            "license": LIC_D1,
        }
    )

    # 2. Stormy Bamboo Pass Ambush Backdrop (1920x1080)
    src_bam = "assets_src/ui/g1_bamboo_ambush_stage_raw.jpg"
    pil_b = Image.open(REPO_ROOT / src_bam).convert("RGB").resize((1920, 1080), Image.Resampling.LANCZOS).convert("RGBA")
    rgba_b = clamp_song_ming_mineral_hsv(np.asarray(pil_b, dtype=np.uint8))
    rgba_b[..., 3] = 255
    assert count_fluorescent_pixels(rgba_b) == 0
    rel_b = "project/assets/ui/frames/narrative_backdrop_bamboo_ambush.png"
    Image.fromarray(rgba_b, mode="RGBA").save(REPO_ROOT / rel_b, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_b,
            "source_path": src_bam,
            "category": "ui_frame",
            "creation_method": (
                f"Gemini Imagen (2026-11-29, Song-Ming stormy bamboo mountain pass ambush backdrop: {src_bam}) + "
                "tools/build_golden_15m_assets.py 1080p mineral LUT clamp"
            ),
            "license": LIC_D1,
        }
    )
    return updates


def build_cutin_banners() -> list[dict[str, str]]:
    updates: list[dict[str, str]] = []
    src_rel = "assets_src/ui/g1_cutin_ink_banners_raw.jpg"
    raw_pil = Image.open(REPO_ROOT / src_rel).convert("RGB")

    specs = [
        ("cutin_gu_sword_box.png", (150, 36, 1226, 252), (206, 168, 96), "Gu Changqing Broken-Jade Sword Box myriad-blade cut-in"),
        ("cutin_bond_qinglian.png", (150, 276, 1226, 492), (96, 186, 152), "Gu Changqing & Shen Qinghe Qinglian Bond Ultimate cut-in"),
        ("cutin_pei_starfall.png", (150, 517, 1226, 732), (222, 180, 94), "Pei Zhao Starfall Sword Natal Treasure cut-in"),
    ]
    out_w, out_h = 980, 200
    xx = np.linspace(0.0, 1.0, out_w, dtype=np.float32)[None, :]
    horiz_taper = np.clip(np.minimum(xx / 0.08, (1.0 - xx) / 0.08), 0.0, 1.0)

    for fname, crop_box, border_rgb, desc in specs:
        art = raw_pil.crop(crop_box).resize((out_w, out_h - 8), Image.Resampling.LANCZOS)
        canvas = Image.new("RGBA", (out_w, out_h), (12, 10, 9, 0))
        canvas.paste(art.convert("RGBA"), (0, 4))
        arr = np.asarray(canvas, dtype=np.uint8).copy()

        # Soft ink-scroll horizontal alpha taper + sleek gilt-bronze top/bottom hairlines
        base_a = np.where((arr[..., 3] > 0), (242.0 * horiz_taper).astype(np.uint8), 0)
        arr[..., 3] = base_a
        for ry in (2, 3, out_h - 4, out_h - 3):
            arr[ry, :, 0] = border_rgb[0]
            arr[ry, :, 1] = border_rgb[1]
            arr[ry, :, 2] = border_rgb[2]
            arr[ry, :, 3] = (235.0 * horiz_taper[0]).astype(np.uint8)

        arr = clamp_song_ming_mineral_hsv(arr)
        assert count_fluorescent_pixels(arr) == 0
        rel_p = f"project/assets/ui/frames/{fname}"
        Image.fromarray(arr, mode="RGBA").save(REPO_ROOT / rel_p, format="PNG", optimize=False)
        updates.append(
            {
                "path": rel_p,
                "source_path": src_rel,
                "category": "ui_frame",
                "creation_method": (
                    f"Gemini Imagen (2026-11-29, {desc}: {src_rel}) + "
                    "tools/build_golden_15m_assets.py 980x200 feathered Song-Ming ink scroll banner"
                ),
                "license": LIC_D1,
            }
        )
    return updates


def build_rogue_portraits() -> list[dict[str, str]]:
    updates: list[dict[str, str]] = []
    src_rel = "assets_src/ui/g1_rogue_portrait_raw.jpg"
    raw_rgb = np.asarray(Image.open(REPO_ROOT / src_rel).convert("RGB"), dtype=np.uint8)
    rgba = extract_cream_foreground_rgba(raw_rgb, tol_low=12.0, tol_high=36.0)

    ys, xs = np.where(rgba[..., 3] > 20)
    tight = Image.fromarray(rgba[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1], mode="RGBA")
    scale = min(940.0 / tight.width, 1220.0 / tight.height)
    nw, nh = int(round(tight.width * scale)), int(round(tight.height * scale))
    resized = tight.resize((nw, nh), Image.Resampling.LANCZOS)

    base_canvas = Image.new("RGBA", (1024, 1280), (0, 0, 0, 0))
    base_canvas.alpha_composite(resized, ((1024 - nw) // 2, 1280 - nh))
    calm_arr = clamp_song_ming_mineral_hsv(np.asarray(base_canvas, dtype=np.uint8))
    assert count_fluorescent_pixels(calm_arr) == 0

    # Cold variant: deeper bamboo-hat brow shadow & cooler blade glint
    cold_f = calm_arr.astype(np.float32).copy()
    yy_grid = np.arange(1280, dtype=np.float32)[:, None]
    brow_shade = np.where((yy_grid >= 180.0) & (yy_grid <= 460.0), 0.86, 0.94)[..., None]
    cold_f[..., 0] = np.clip(cold_f[..., 0] * brow_shade[..., 0], 0.0, 255.0)
    cold_f[..., 1] = np.clip(cold_f[..., 1] * (brow_shade[..., 0] * 0.98 + 0.02), 0.0, 255.0)
    cold_f[..., 2] = np.clip(cold_f[..., 2] * 1.04 + 4.0, 0.0, 255.0)
    cold_arr = clamp_song_ming_mineral_hsv(cold_f.astype(np.uint8))
    cold_arr[..., 3] = calm_arr[..., 3]
    assert count_fluorescent_pixels(cold_arr) == 0

    for suffix, arr_out in [("calm", calm_arr), ("cold", cold_arr)]:
        rel_p = f"project/assets/portraits/rogue_assassin_{suffix}.png"
        Image.fromarray(arr_out, mode="RGBA").save(REPO_ROOT / rel_p, format="PNG", optimize=False)
        updates.append(
            {
                "path": rel_p,
                "source_path": src_rel,
                "category": "portrait",
                "creation_method": (
                    f"Gemini Imagen (2026-11-29, Song-Ming gongbi straw-cloak rogue cultivator portrait [{suffix}]: {src_rel}) + "
                    "tools/build_golden_15m_assets.py 1024x1280 alpha extraction & mineral LUT clamp"
                ),
                "license": LIC_D1,
            }
        )
    return updates


def _dehalo_warm_lantern_glow(
    arr: np.ndarray,
    boxes: list[tuple[int, int, int, int]],
    protected_cores: list[tuple[int, int, int, int]] | None = None,
) -> np.ndarray:
    from collections import deque

    out = arr.copy()
    prot_global = np.zeros(out.shape[:2], dtype=bool)
    if protected_cores:
        for px0, py0, px1, py1 in protected_cores:
            prot_global[py0:py1, px0:px1] = True

    for bx0, by0, bx1, by1 in boxes:
        sub = out[by0:by1, bx0:bx1]
        prot = prot_global[by0:by1, bx0:bx1]
        sh, sw, _ = sub.shape
        r = sub[..., 0].astype(np.int32)
        g = sub[..., 1].astype(np.int32)
        b = sub[..., 2].astype(np.int32)
        a = sub[..., 3].astype(np.int32)
        luma = (r * 299 + g * 587 + b * 114) // 1000
        min_c = np.minimum(np.minimum(r, g), b)
        # Never allow flood-fill or enclosed-cream seed to enter protected solid lantern interiors
        passable = (~prot) & ((a <= 30) | ((luma >= 106) & ((r - b) < 145)))
        ext = np.zeros((sh, sw), dtype=bool)
        q: deque[tuple[int, int]] = deque()
        for y in range(sh):
            for x in range(sw):
                is_border_or_air = (a[y, x] <= 20) or (x in (0, sw - 1)) or (y in (0, sh - 1))
                is_enclosed_cream = (min_c[y, x] >= 145) and (luma[y, x] >= 178) and ((r[y, x] - b[y, x]) < 95)
                if (is_border_or_air or is_enclosed_cream) and passable[y, x]:
                    ext[y, x] = True
                    q.append((y, x))
        while q:
            cy, cx = q.popleft()
            for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                if 0 <= ny < sh and 0 <= nx < sw and not ext[ny, nx] and passable[ny, nx]:
                    ext[ny, nx] = True
                    q.append((ny, nx))

        halo = ext & (a > 0)
        warmth = np.maximum(0, r - b)
        glow_a = np.where(warmth >= 48, np.clip((warmth - 44) * 0.42, 0.0, 34.0), 0.0).astype(np.uint8)
        sub[halo, 0] = 224
        sub[halo, 1] = 146
        sub[halo, 2] = 54
        sub[halo, 3] = glow_a[halo]

        ext_pad = np.pad(ext, 1, mode="edge")
        near_ext = ext_pad[:-2, 1:-1] | ext_pad[2:, 1:-1] | ext_pad[1:-1, :-2] | ext_pad[1:-1, 2:]
        fringe = (~ext) & (~prot) & near_ext & (a > 0) & (min_c >= 132)
        sub[fringe, 3] = 0
    return out


def _clean_arch_left_banner(arr: np.ndarray) -> np.ndarray:
    out = arr.copy()
    # Clean AI pseudo-calligraphy inside left cloth banner (y=174..222, x=8..52), replacing with clean Song-Ming linen & cinnabar emblem
    for y in range(174, 223):
        row_a = out[y, 8:53, 3]
        opaque_idx = np.where(row_a > 175)[0] + 8
        if len(opaque_idx) < 8:
            continue
        xl = int(opaque_idx.min()) + 3
        gaps = np.where(out[y, int(opaque_idx.min()) : 53, 3] < 80)[0]
        xr_raw = (int(opaque_idx.min()) + int(gaps[0]) - 1) if len(gaps) > 0 else int(opaque_idx.max())
        xr = xr_raw - 3
        if xr <= xl:
            continue
        t = (y - 174) / 48.0
        weave = 3 if (y % 2 == 0) else -2
        base_r = int(round(158 * (1.0 - t) + 136 * t)) + weave
        base_g = int(round(138 * (1.0 - t) + 116 * t)) + weave
        base_b = int(round(112 * (1.0 - t) + 92 * t)) + weave
        out[y, xl : xr + 1, 0] = np.clip(base_r, 0, 255)
        out[y, xl : xr + 1, 1] = np.clip(base_g, 0, 255)
        out[y, xl : xr + 1, 2] = np.clip(base_b, 0, 255)
        mid_x = (xl + xr) // 2
        dy = abs(y - 197)
        if dy <= 8:
            half_w = max(0, (8 - dy) // 2)
            for sx in range(max(xl + 1, mid_x - half_w), min(xr, mid_x + half_w + 1)):
                if abs(sx - mid_x) == half_w or dy in (0, 8):
                    out[y, sx, :3] = (144, 64, 52)
    return out


def _clean_waterfront_canal_slab(arr: np.ndarray, apply_side_feather: bool = True) -> np.ndarray:
    out = arr.copy()
    h, w, _ = out.shape
    raw_toe = np.zeros(w, dtype=np.int32)
    # 1. Find the lowest stone/masonry pixel per column (ignoring bottom 10px frame border & dark teal water)
    for x in range(w):
        col = out[: h - 10, x]
        r = col[:, 0].astype(np.int32)
        g = col[:, 1].astype(np.int32)
        a = col[:, 3].astype(np.int32)
        luma = (r * 299 + g * 587 + col[:, 2].astype(np.int32) * 114) // 1000
        stone_rows = np.where((a > 120) & (g - r <= 6) & (luma >= 44))[0]
        raw_toe[x] = int(stone_rows.max()) if len(stone_rows) > 0 else 0

    # Smooth across mortar joints (17px max-then-mean envelope) so stone waterline is a smooth architectural edge
    smooth_toe = np.zeros(w, dtype=np.int32)
    for x in range(w):
        win = raw_toe[max(0, x - 9) : min(w, x + 10)]
        smooth_toe[x] = int(np.percentile(win, 80)) + 3
    final_toe = np.zeros(w, dtype=np.int32)
    for x in range(w):
        final_toe[x] = int(round(smooth_toe[max(0, x - 6) : min(w, x + 7)].mean()))

    for x in range(w):
        toe_y = final_toe[x]
        for y in range(max(0, toe_y + 1), h):
            dist = y - toe_y
            if dist <= 7 and out[y, x, 3] > 20:
                fade = (8.0 - float(dist)) / 8.0
                out[y, x, 0] = 16
                out[y, x, 1] = 34
                out[y, x, 2] = 36
                out[y, x, 3] = int(round(fade * 110.0))
            else:
                out[y, x, 3] = 0

    if apply_side_feather:
        feather_w = 28
        for dx in range(feather_w):
            factor = (float(dx) + 0.5) / float(feather_w)
            smooth = factor * factor * (3.0 - 2.0 * factor)
            out[:, dx, 3] = np.round(out[:, dx, 3].astype(np.float32) * smooth).astype(np.uint8)
            rx = w - 1 - dx
            out[:, rx, 3] = np.round(out[:, rx, 3].astype(np.float32) * smooth).astype(np.uint8)
    return out


def build_waterfront_world_props() -> list[dict[str, str]]:
    updates: list[dict[str, str]] = []
    src_rel = "assets_src/world/g1_tingyu_waterfront_props_raw.jpg"
    raw_rgb = np.asarray(Image.open(REPO_ROOT / src_rel).convert("RGB"), dtype=np.uint8)

    prop_specs = [
        ("prop_town_waterfront_canal.png", (124, 24, 602, 358), (480, 268), "carved bluestone canal balustrade & mossy stone steps"),
        ("prop_town_moored_boat.png", (784, 64, 1290, 342), (460, 248), "black-awned Jiangnan apothecary boat with bow lantern"),
        ("prop_town_lantern_arch.png", (132, 382, 586, 754), (420, 342), "weathered dark-timber Tingyu Town archway with hanging lanterns"),
        ("prop_sick_woodcutter_mat.png", (784, 465, 1298, 694), (280, 126), "woven straw mat with spilled clay medicine bowl & herbs"),
    ]
    for fname, (x0, y0, x1, y1), (tw, th), desc in prop_specs:
        sub_rgb = raw_rgb[y0:y1, x0:x1]
        rgba = extract_cream_foreground_rgba(sub_rgb, tol_low=12.0, tol_high=34.0)
        if fname == "prop_town_waterfront_canal.png":
            # Trim 8px side frame borders AFTER cream extraction so pale limestone masonry stays 100% solid
            rgba = rgba[:, 8:-8]
            rgba = _clean_waterfront_canal_slab(rgba, apply_side_feather=False)
        ys, xs = np.where(rgba[..., 3] > 20)
        tight = Image.fromarray(rgba[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1], mode="RGBA")
        scale = min((tw - 8) / tight.width, (th - 8) / tight.height)
        nw, nh = max(16, int(round(tight.width * scale))), max(16, int(round(tight.height * scale)))
        rs = tight.resize((nw, nh), Image.Resampling.LANCZOS)

        canvas = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
        canvas.alpha_composite(rs, ((tw - nw) // 2, th - 2 - nh))
        out_arr = np.asarray(canvas, dtype=np.uint8).copy()
        if fname == "prop_town_moored_boat.png":
            # Protect inner candle-flame core (64..86, 76..118) strictly inside the rounded lantern body
            out_arr = _dehalo_warm_lantern_glow(out_arr, [(16, 48, 112, 156)], protected_cores=[(64, 76, 86, 118)])
        elif fname == "prop_town_lantern_arch.png":
            out_arr = _dehalo_warm_lantern_glow(
                out_arr,
                [(112, 158, 286, 266)],
                protected_cores=[(147, 178, 163, 212), (232, 176, 249, 212)],
            )
            # Clean tiny enclosed cream speck in left drum-stone notch (x=106..122, y=238..258)
            notch = out_arr[238:258, 106:122]
            notch_cream = np.minimum(np.minimum(notch[..., 0], notch[..., 1]), notch[..., 2]) >= 148
            notch[notch_cream, 3] = 0
            out_arr = _clean_arch_left_banner(out_arr)
        elif fname == "prop_town_waterfront_canal.png":
            out_arr = _clean_waterfront_canal_slab(out_arr, apply_side_feather=True)

        out_arr = clamp_song_ming_mineral_hsv(out_arr)
        assert count_fluorescent_pixels(out_arr) == 0

        rel_p = f"project/assets/world/{fname}"
        Image.fromarray(out_arr, mode="RGBA").save(REPO_ROOT / rel_p, format="PNG", optimize=False)
        updates.append(
            {
                "path": rel_p,
                "source_path": src_rel,
                "category": "world_prop",
                "creation_method": (
                    f"Gemini Imagen (2026-11-29, 35-deg Song-Ming gongbi {desc}: {src_rel}) + "
                    "tools/build_golden_15m_assets.py border-floodfill, lantern halo alpha-clean & Y-Sort baseline anchor"
                ),
                "license": LIC_D1,
            }
        )
    return updates


def build_sword_box_vfx() -> list[dict[str, str]]:
    updates: list[dict[str, str]] = []
    src_rel = "assets_src/ui/g1_sword_echo_vfx_raw.jpg"
    raw_rgb = np.asarray(Image.open(REPO_ROOT / src_rel).convert("RGB"), dtype=np.uint8)

    vfx_specs = [
        ("vfx_ancient_sword_echo.png", (48, 84, 488, 430), (320, 250), "ancient bronze-celadon Sword-Box echo blade with wind streaks"),
        ("vfx_interrupt_cross_seal.png", (584, 58, 962, 444), (280, 280), "gilt-bronze & sumi-e cross-slash interrupt seal"),
        ("vfx_fire_lotus_crater.png", (36, 590, 512, 944), (360, 260), "foreshortened cinnabar-amber wood-to-fire lotus fissure"),
        ("vfx_sword_box_phantom.png", (616, 506, 916, 958), (240, 360), "spectral open Broken-Jade Sword Box erupting sword rays"),
    ]
    for fname, (x0, y0, x1, y1), (tw, th), desc in vfx_specs:
        sub_rgb = raw_rgb[y0:y1, x0:x1]
        rgba = extract_black_vfx_rgba(sub_rgb, low_luma=14.0, high_luma=66.0)
        ys, xs = np.where(rgba[..., 3] > 20)
        tight = Image.fromarray(rgba[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1], mode="RGBA")
        scale = min((tw - 10) / tight.width, (th - 10) / tight.height)
        nw, nh = max(16, int(round(tight.width * scale))), max(16, int(round(tight.height * scale)))
        rs = tight.resize((nw, nh), Image.Resampling.LANCZOS)

        canvas = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
        canvas.alpha_composite(rs, ((tw - nw) // 2, (th - nh) // 2))
        out_arr = clamp_song_ming_mineral_hsv(np.asarray(canvas, dtype=np.uint8))
        assert count_fluorescent_pixels(out_arr) == 0

        rel_p = f"project/assets/vfx/{fname}"
        Image.fromarray(out_arr, mode="RGBA").save(REPO_ROOT / rel_p, format="PNG", optimize=False)
        updates.append(
            {
                "path": rel_p,
                "source_path": src_rel,
                "category": "vfx",
                "creation_method": (
                    f"Gemini Imagen (2026-11-29, Song-Ming martial-arts {desc}: {src_rel}) + "
                    "tools/build_golden_15m_assets.py unpremultiplied luminous alpha extraction & mineral LUT clamp"
                ),
                "license": LIC_D1,
            }
        )
    return updates


def update_manifest(entries: list[dict[str, str]]) -> None:
    manifest_path = REPO_ROOT / "docs/asset-manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    by_path = {item["path"]: item for item in manifest["assets"]}

    for spec in entries:
        rel = spec["path"]
        abs_f = REPO_ROOT / rel
        sha = hashlib.sha256(abs_f.read_bytes()).hexdigest()
        by_path[rel] = {
            "path": rel,
            "source_path": spec["source_path"],
            "category": spec["category"],
            "creation_method": spec["creation_method"],
            "license": spec["license"],
            "sha256": sha,
        }

    manifest["assets"] = [by_path[k] for k in sorted(by_path.keys())]
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"[build_golden_15m_assets] Built & registered {len(entries)} assets (manifest={len(manifest['assets'])}).")


def main() -> int:
    all_updates: list[dict[str, str]] = []
    all_updates.extend(build_stage_backdrops())
    all_updates.extend(build_cutin_banners())
    all_updates.extend(build_rogue_portraits())
    all_updates.extend(build_waterfront_world_props())
    all_updates.extend(build_sword_box_vfx())
    update_manifest(all_updates)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
