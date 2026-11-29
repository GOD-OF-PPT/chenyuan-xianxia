#!/usr/bin/env python3
"""
Milestone D1.5 (`v0.1.12-slice`) — Secondary Panel Apparatus & Gongbi Sub-Game Asset Builder.

Deterministically builds and registers in `docs/asset-manifest.json`:
1. `project/assets/ui/frames/alchemy_cauldron_stage.png` (540x268 RGBA — Song-Ming coiled-dragon bronze Ding)
2. `project/assets/ui/frames/alchemy_flame_strip.png` (1024x220 RGBA — 8x 128x220 gongbi Wen/Wu flame strip)
3. `project/assets/ui/frames/alchemy_fire_gauge_bg.png` (860x54 RGBA — sculpted ebony-bronze bellows gauge)
4. `project/assets/ui/frames/casket_meridian_figure.png` (460x550 RGBA — ink-alpha seated Daoist meridian figure)
5. `project/assets/ui/frames/ui_bagua_compass_disc.png` (360x360 RGBA — gilt-bronze & celadon-jade Bagua disc)
6. `project/assets/ui/frames/ui_sword_box_apparatus.png` (680x248 RGBA — open Broken Jade Sword Box mechanism tray)
7. `project/assets/ui/frames/ui_appraisal_tray.png` (340x340 RGBA — carved rosewood & obsidian-jade appraisal tray)
8. `project/assets/ui/icons/mat_wolf_core.png` (96x96 RGBA — twilight-jade wolf core medallion, replacing glyph stub)
9. `project/assets/ui/icons/item_scroll_page.png` (96x96 RGBA — red-corded ancient scripture scroll medallion)
10. `project/assets/ui/icons/ui_alchemy_mudra_seal.png` (96x96 RGBA — celadon hand-mudra stabilizing seal)
11. `project/assets/ui/icons/ui_flawless_lotus_pill.png` (96x96 RGBA — golden-veined emerald pill on lotus dish)

100% deterministic/idempotent, zero fluorescent pixels (`max>=245 & sat>=0.92 == 0`).
"""

from __future__ import annotations

import hashlib
import json
import math
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

REPO_ROOT = Path(__file__).resolve().parent.parent
if str(REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))

from tools.build_deep_d1_artifact_ui import (  # noqa: E402
    LIC_D1,
    apply_unified_jade_bronze_bevel_96,
    clamp_song_ming_mineral_hsv,
    count_fluorescent_pixels,
    make_carved_ebony_woodgrain,
)


def extract_cream_foreground_rgba(rgb_arr: np.ndarray, tol_low: float = 16.0, tol_high: float = 42.0) -> np.ndarray:
    """Cleanly keys out external flat cream background via border floodfill + soft edge feather."""
    h, w, _ = rgb_arr.shape
    border_px = np.concatenate(
        [
            rgb_arr[:8, :, :].reshape(-1, 3),
            rgb_arr[-8:, :, :].reshape(-1, 3),
            rgb_arr[:, :8, :].reshape(-1, 3),
            rgb_arr[:, -8:, :].reshape(-1, 3),
        ],
        axis=0,
    ).astype(np.float32)
    bg = np.median(border_px, axis=0)
    dist = np.linalg.norm(rgb_arr.astype(np.float32) - bg[None, None, :], axis=-1)

    # Flood-fill exterior cream region from all 4 borders so interior pale highlights stay 100% intact
    bg_cand = (dist < tol_high).astype(np.uint8)
    ff = bg_cand.copy()
    mask = np.zeros((h + 2, w + 2), dtype=np.uint8)
    for x in range(0, w, 4):
        if ff[0, x] == 1:
            cv2.floodFill(ff, mask, (x, 0), 2)
        if ff[h - 1, x] == 1:
            cv2.floodFill(ff, mask, (x, h - 1), 2)
    for y in range(0, h, 4):
        if ff[y, 0] == 1:
            cv2.floodFill(ff, mask, (0, y), 2)
        if ff[y, w - 1] == 1:
            cv2.floodFill(ff, mask, (w - 1, y), 2)

    ext_bg = ff == 2
    alpha = np.ones((h, w), dtype=np.float32)
    ramp = np.clip((dist - tol_low) / max(1.0, tol_high - tol_low), 0.0, 1.0)
    alpha = np.where(ext_bg, ramp * 0.15, 1.0)
    alpha = np.where(dist < tol_low, 0.0, alpha)

    # Smooth 1px anti-aliased silhouette edge
    alpha_u8 = cv2.GaussianBlur((alpha * 255.0).astype(np.uint8), (3, 3), 0.65)
    # Decontaminate cream halo on semi-transparent edge pixels
    a_f = (alpha_u8.astype(np.float32) / 255.0)[..., None]
    clean_rgb = np.where(
        a_f > 0.05,
        np.clip((rgb_arr.astype(np.float32) - (1.0 - a_f) * bg[None, None, :]) / np.maximum(0.22, a_f), 0.0, 255.0),
        0.0,
    ).astype(np.uint8)

    out = np.zeros((h, w, 4), dtype=np.uint8)
    out[..., :3] = clean_rgb
    out[..., 3] = alpha_u8
    return clamp_song_ming_mineral_hsv(out)


def warp_flame_frame(rgba: np.ndarray, phase_rad: float, scale_x: float, scale_y: float) -> Image.Image:
    """Applies deterministic organic lateral tongue sway & vertical stretch for smooth 4-frame flame animation."""
    h, w, _ = rgba.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    # Normalized height from base (0 at bottom -> 1 at tip)
    yn = np.clip(1.0 - yy / max(1.0, float(h - 1)), 0.0, 1.0)
    sway = np.sin(yn * 4.4 + phase_rad) * (yn ** 1.35) * 6.5
    cx = w * 0.5
    src_x = (xx - cx - sway) / scale_x + cx
    src_y = float(h - 4) - (float(h - 4) - yy) / scale_y
    warped = cv2.remap(
        rgba,
        src_x.astype(np.float32),
        src_y.astype(np.float32),
        interpolation=cv2.INTER_LINEAR,
        borderMode=cv2.BORDER_CONSTANT,
        borderValue=(0, 0, 0, 0),
    )
    return Image.fromarray(clamp_song_ming_mineral_hsv(warped), mode="RGBA")


def build_alchemy_assets() -> list[dict[str, str]]:
    updates: list[dict[str, str]] = []
    src_rel = "assets_src/ui/d1_5_cauldron_flames_raw.jpg"
    raw = np.asarray(Image.open(REPO_ROOT / src_rel).convert("RGB"))

    # 1. `alchemy_cauldron_stage.png` (540x268 RGBA)
    caul_crop = raw[108:708, 64:634]
    caul_rgba = extract_cream_foreground_rgba(caul_crop, tol_low=18.0, tol_high=46.0)
    # Fit cleanly into 540x268 centered stage (`y = 6..264`)
    caul_pil = Image.fromarray(caul_rgba, mode="RGBA")
    target_h = 258
    target_w = int(round(caul_pil.width * (target_h / caul_pil.height)))
    caul_resized = caul_pil.resize((target_w, target_h), Image.Resampling.LANCZOS)
    stage_im = Image.new("RGBA", (540, 268), (0, 0, 0, 0))
    stage_im.alpha_composite(caul_resized, dest=((540 - target_w) // 2, 6))
    stage_out = clamp_song_ming_mineral_hsv(np.asarray(stage_im, dtype=np.uint8))
    rel_caul = "project/assets/ui/frames/alchemy_cauldron_stage.png"
    Image.fromarray(stage_out, mode="RGBA").save(REPO_ROOT / rel_caul, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_caul,
            "source_path": src_rel,
            "category": "ui_frame",
            "creation_method": (
                f"Gemini Imagen (2026-11-29, Song-Ming coiled-dragon bronze pill cauldron: {src_rel}) + "
                "tools/build_deep_d1_5_secondary_ui.py border-floodfill alpha extraction & mineral LUT"
            ),
            "license": LIC_D1,
        }
    )

    # 2. `alchemy_flame_strip.png` (1024x220 RGBA = 8 frames x 128x220: 0..3 Wen celadon, 4..7 Wu vermilion)
    wen_rgba = extract_cream_foreground_rgba(raw[246:614, 750:996], tol_low=18.0, tol_high=44.0)
    wu_rgba = extract_cream_foreground_rgba(raw[64:622, 1036:1312], tol_low=18.0, tol_high=44.0)

    def fit_flame_cell(f_rgba: np.ndarray, cell_h: int) -> np.ndarray:
        pil_f = Image.fromarray(f_rgba, mode="RGBA")
        nh = cell_h
        nw = min(118, int(round(pil_f.width * (nh / pil_f.height))))
        rs = pil_f.resize((nw, nh), Image.Resampling.LANCZOS)
        cell = Image.new("RGBA", (128, 220), (0, 0, 0, 0))
        cell.alpha_composite(rs, dest=((128 - nw) // 2, 220 - nh - 2))
        return np.asarray(cell, dtype=np.uint8)

    wen_base = fit_flame_cell(wen_rgba, 136)
    wu_base = fit_flame_cell(wu_rgba, 208)

    strip = Image.new("RGBA", (1024, 220), (0, 0, 0, 0))
    wen_specs = [
        (0.0, 1.00, 0.98),
        (1.57, 0.96, 1.05),
        (3.14, 1.03, 0.96),
        (4.71, 0.98, 1.03),
    ]
    wu_specs = [
        (0.0, 1.00, 0.97),
        (1.57, 1.05, 1.03),
        (3.14, 0.95, 1.00),
        (4.71, 1.03, 1.04),
    ]
    for i, (ph, sx, sy) in enumerate(wen_specs):
        strip.alpha_composite(warp_flame_frame(wen_base, ph, sx, sy), dest=(i * 128, 0))
    for i, (ph, sx, sy) in enumerate(wu_specs):
        strip.alpha_composite(warp_flame_frame(wu_base, ph, sx, sy), dest=((4 + i) * 128, 0))

    strip_out = clamp_song_ming_mineral_hsv(np.asarray(strip, dtype=np.uint8))
    rel_strip = "project/assets/ui/frames/alchemy_flame_strip.png"
    Image.fromarray(strip_out, mode="RGBA").save(REPO_ROOT / rel_strip, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_strip,
            "source_path": src_rel,
            "category": "ui_frame",
            "creation_method": (
                f"Gemini Imagen ({src_rel}) + tools/build_deep_d1_5_secondary_ui.py 8-frame gongbi Wen/Wu flame strip"
            ),
            "license": LIC_D1,
        }
    )

    # 3. `alchemy_fire_gauge_bg.png` (860x54 RGBA — sculpted ebony, celadon-to-cinnabar lacquer trough & gilt scale)
    gw, gh = 1720, 108
    g_im = Image.new("RGBA", (gw, gh), (0, 0, 0, 0))
    wood = Image.fromarray(make_carved_ebony_woodgrain(gw - 8, gh - 8, (26, 22, 19)), mode="RGBA")
    w_mask = Image.new("L", (gw - 8, gh - 8), 0)
    ImageDraw.Draw(w_mask).rounded_rectangle([0, 0, gw - 9, gh - 9], radius=16, fill=255)
    wood.putalpha(w_mask)
    g_im.alpha_composite(wood, dest=(4, 4))

    # Subtle Wen (cool jade-slate) -> Mid (warm bronze) -> Wu (deep ember-lacquer) inner trough gradient
    tw, th = gw - 44, gh - 32
    yy, xx = np.mgrid[0:th, 0:tw].astype(np.float32)
    xn = xx / max(1.0, float(tw - 1))
    yn = yy / max(1.0, float(th - 1))
    bevel = 0.85 + 0.25 * np.sin(yn * math.pi)
    r_ch = ((20.0 * (1.0 - xn) + 68.0 * xn) * bevel).clip(0, 255)
    g_ch = ((36.0 * (1.0 - xn) + 28.0 * xn) * bevel).clip(0, 255)
    b_ch = ((38.0 * (1.0 - xn) + 22.0 * xn) * bevel).clip(0, 255)
    trough = np.stack([r_ch, g_ch, b_ch, np.full_like(r_ch, 255.0)], axis=-1).astype(np.uint8)
    g_im.alpha_composite(Image.fromarray(trough, mode="RGBA"), dest=(22, 16))

    gdr = ImageDraw.Draw(g_im)
    gdr.rounded_rectangle([4, 4, gw - 5, gh - 5], radius=16, outline=(196, 154, 86, 255), width=4)
    gdr.rounded_rectangle([18, 14, gw - 19, gh - 15], radius=8, outline=(124, 96, 56, 235), width=2)
    for tick_i in range(1, 20):
        tx = int(round(22 + (tw - 1) * (tick_i / 20.0)))
        major = (tick_i % 5) == 0
        t_len = 18 if major else 10
        col_t = (214, 172, 98, 225) if major else (148, 118, 72, 165)
        w_t = 3 if major else 2
        gdr.line([(tx, 16), (tx, 16 + t_len)], fill=col_t, width=w_t)
        gdr.line([(tx, gh - 16 - t_len), (tx, gh - 16)], fill=col_t, width=w_t)

    g_out = clamp_song_ming_mineral_hsv(
        np.asarray(g_im.resize((860, 54), Image.Resampling.LANCZOS), dtype=np.uint8)
    )
    rel_gauge = "project/assets/ui/frames/alchemy_fire_gauge_bg.png"
    Image.fromarray(g_out, mode="RGBA").save(REPO_ROOT / rel_gauge, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_gauge,
            "source_path": src_rel,
            "category": "ui_frame",
            "creation_method": (
                "tools/build_deep_d1_5_secondary_ui.py 2x-supersampled carved ebony-bronze Wen/Wu bellows gauge"
            ),
            "license": LIC_D1,
        }
    )
    return updates


def build_casket_and_appraisal_frames() -> list[dict[str, str]]:
    updates: list[dict[str, str]] = []

    # 4. `casket_meridian_figure.png` (460x550 RGBA — pure ink-alpha seated Daoist figure on transparent paper)
    mer_src = "assets_src/ui/d1_5_meridian_seated_raw.jpg"
    mer_raw = np.asarray(Image.open(REPO_ROOT / mer_src).convert("RGB"))
    mer_crop = mer_raw[118:1090, 26:870]
    mer_pil = Image.fromarray(mer_crop, mode="RGB")
    # Fit into 460x550 preserving aspect ratio
    scale_m = min(444.0 / mer_pil.width, 534.0 / mer_pil.height)
    mw = int(round(mer_pil.width * scale_m))
    mh = int(round(mer_pil.height * scale_m))
    mer_rs = np.asarray(mer_pil.resize((mw, mh), Image.Resampling.LANCZOS), dtype=np.float32)

    # Convert cream paper background into transparent alpha so underlying `casket_xuan_tome_spread.png` shines through!
    paper_bg = np.median(
        np.concatenate([mer_rs[:10, :, :].reshape(-1, 3), mer_rs[:, :10, :].reshape(-1, 3)], axis=0), axis=0
    )
    ink_darkness = np.clip(
        (paper_bg.mean() - mer_rs.mean(axis=-1)) / max(1.0, paper_bg.mean() - 32.0), 0.0, 1.0
    )
    # Soft threshold so paper grain (<0.07) is 100% transparent (`alpha=0`) and brush lines stay crisp dark sepia ink
    ink_alpha = np.clip((ink_darkness - 0.065) / 0.62, 0.0, 1.0) ** 0.88
    # Gentle subtle warm inner-robe wash inside the figure silhouette (`alpha ~ 0.08`) so figure has scholarly depth
    mer_canvas = np.zeros((550, 460, 4), dtype=np.uint8)
    ox = (460 - mw) // 2
    oy = (550 - mh) // 2
    sub_rgba = np.zeros((mh, mw, 4), dtype=np.uint8)
    sub_rgba[..., 0] = 36
    sub_rgba[..., 1] = 28
    sub_rgba[..., 2] = 22
    sub_rgba[..., 3] = np.clip(np.round(ink_alpha * 242.0), 0.0, 255.0).astype(np.uint8)
    mer_canvas[oy : oy + mh, ox : ox + mw] = sub_rgba
    mer_out = clamp_song_ming_mineral_hsv(mer_canvas)
    rel_mer = "project/assets/ui/frames/casket_meridian_figure.png"
    Image.fromarray(mer_out, mode="RGBA").save(REPO_ROOT / rel_mer, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_mer,
            "source_path": mer_src,
            "category": "ui_frame",
            "creation_method": (
                f"Gemini Imagen (2026-11-29, Song-Ming seated Daoist brush-ink meridian scroll: {mer_src}) + "
                "tools/build_deep_d1_5_secondary_ui.py luminance-keyed sepia ink alpha extraction"
            ),
            "license": LIC_D1,
        }
    )

    # 5. `ui_bagua_compass_disc.png` (360x360 RGBA — circular antique bronze & celadon-jade Bagua disc)
    bg_src = "assets_src/ui/d1_5_bagua_compass_raw.jpg"
    bg_raw = np.asarray(Image.open(REPO_ROOT / bg_src).convert("RGB"))
    # Exact circle bbox was (800, 158, 1251, 609) -> center=(1025.5, 383.5), radius=225.5
    disc_crop = bg_raw[154:614, 796:1256]
    disc_rs = Image.fromarray(disc_crop, mode="RGB").resize((360, 360), Image.Resampling.LANCZOS)
    disc_np = np.asarray(disc_rs, dtype=np.uint8)
    yy, xx = np.mgrid[0:360, 0:360].astype(np.float32)
    rr = np.sqrt((xx - 179.5) ** 2 + (yy - 179.5) ** 2)
    c_alpha = np.clip((176.5 - rr) / 2.2, 0.0, 1.0)
    disc_rgba = np.zeros((360, 360, 4), dtype=np.uint8)
    disc_rgba[..., :3] = disc_np
    disc_rgba[..., 3] = np.round(c_alpha * 255.0).astype(np.uint8)
    disc_out = clamp_song_ming_mineral_hsv(disc_rgba)
    rel_disc = "project/assets/ui/frames/ui_bagua_compass_disc.png"
    Image.fromarray(disc_out, mode="RGBA").save(REPO_ROOT / rel_disc, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_disc,
            "source_path": bg_src,
            "category": "ui_frame",
            "creation_method": (
                f"Gemini Imagen (2026-11-29, antique gilt-bronze & celadon-jade Bagua compass: {bg_src}) + "
                "tools/build_deep_d1_5_secondary_ui.py radial anti-aliased extraction"
            ),
            "license": LIC_D1,
        }
    )

    # 6. `ui_sword_box_apparatus.png` (680x248 RGBA — open Broken Jade Sword Box lower mechanism tray)
    sb_src = "assets_src/ui/d1_5_swordbox_icons_raw.jpg"
    sb_raw = np.asarray(Image.open(REPO_ROOT / sb_src).convert("RGB"))
    # Lower mechanism tray of the open sword casket (`y=356..614, x=48..690` -> 642x258)
    tray_crop = sb_raw[356:614, 48:690]
    tray_rs = Image.fromarray(tray_crop, mode="RGB").resize((680, 248), Image.Resampling.LANCZOS).convert("RGBA")
    t_mask = Image.new("L", (680, 248), 0)
    ImageDraw.Draw(t_mask).rounded_rectangle([2, 2, 677, 245], radius=12, fill=255)
    tray_rs.putalpha(t_mask)
    tdr = ImageDraw.Draw(tray_rs)
    tdr.rounded_rectangle([2, 2, 677, 245], radius=12, outline=(188, 148, 84, 245), width=2)
    tray_out = clamp_song_ming_mineral_hsv(np.asarray(tray_rs, dtype=np.uint8))
    rel_tray = "project/assets/ui/frames/ui_sword_box_apparatus.png"
    Image.fromarray(tray_out, mode="RGBA").save(REPO_ROOT / rel_tray, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_tray,
            "source_path": sb_src,
            "category": "ui_frame",
            "creation_method": (
                f"Gemini Imagen (2026-11-29, Broken Jade Sword Box 3-rune mechanism tray: {sb_src}) + "
                "tools/build_deep_d1_5_secondary_ui.py bevel framing"
            ),
            "license": LIC_D1,
        }
    )

    # 7. `ui_appraisal_tray.png` (340x340 RGBA — Song-Ming gongbi carved rosewood & celadon-velvet octagonal appraisal stage)
    ap_src = "assets_src/ui/d1_5_appraisal_curios_raw.jpg"
    ap_raw_rgb = np.asarray(Image.open(REPO_ROOT / ap_src).convert("RGB"))
    tray_crop = ap_raw_rgb[52:714, 122:780]
    tray_rgba = extract_cream_foreground_rgba(tray_crop, tol_low=14.0, tol_high=36.0)
    ys_t, xs_t = np.where(tray_rgba[..., 3] > 24)
    tray_tight = Image.fromarray(
        tray_rgba[int(ys_t.min()) : int(ys_t.max()) + 1, int(xs_t.min()) : int(xs_t.max()) + 1],
        mode="RGBA",
    )
    ap_canvas = Image.new("RGBA", (340, 340), (0, 0, 0, 0))
    tw_s, th_s = tray_tight.size
    sc_t = min(328.0 / float(tw_s), 328.0 / float(th_s))
    nw_t, nh_t = int(round(tw_s * sc_t)), int(round(th_s * sc_t))
    tray_rs = tray_tight.resize((nw_t, nh_t), Image.Resampling.LANCZOS)
    ap_canvas.alpha_composite(tray_rs, ((340 - nw_t) // 2, (340 - nh_t) // 2))
    ap_out = clamp_song_ming_mineral_hsv(np.asarray(ap_canvas, dtype=np.uint8))
    assert count_fluorescent_pixels(ap_out) == 0
    rel_ap = "project/assets/ui/frames/ui_appraisal_tray.png"
    Image.fromarray(ap_out, mode="RGBA").save(REPO_ROOT / rel_ap, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_ap,
            "source_path": ap_src,
            "category": "ui_frame",
            "creation_method": (
                f"Gemini Imagen (2026-11-29, Song-Ming gongbi carved rosewood & celadon-velvet octagonal appraisal tray: {ap_src}) + "
                "tools/build_deep_d1_5_secondary_ui.py border floodfill extraction"
            ),
            "license": LIC_D1,
        }
    )
    return updates


def build_d1_5_icons() -> list[dict[str, str]]:
    updates: list[dict[str, str]] = []
    sb_src = "assets_src/ui/d1_5_swordbox_icons_raw.jpg"
    sb_pil = Image.open(REPO_ROOT / sb_src).convert("RGB")
    ap_src = "assets_src/ui/d1_5_appraisal_curios_raw.jpg"
    ap_pil = Image.open(REPO_ROOT / ap_src).convert("RGB")

    icon_specs = [
        (sb_pil, sb_src, "mat_wolf_core.png", (752, 97, 1006, 350), "twilight-jade wolf demon core in silver fangs"),
        (sb_pil, sb_src, "item_scroll_page.png", (1065, 97, 1320, 350), "red-corded ancient bamboo & Xuan scripture scroll"),
        (sb_pil, sb_src, "ui_alchemy_mudra_seal.png", (751, 417, 1006, 672), "celadon-jade stabilizing hand-mudra alchemy seal"),
        (sb_pil, sb_src, "ui_flawless_lotus_pill.png", (1065, 417, 1320, 671), "golden-veined flawless pill on bronze lotus dish"),
        (ap_pil, ap_src, "item_stall_rusted_bell.png", (972, 81, 1221, 331), "mud-crusted green-patina eroded bronze curio bell"),
        (ap_pil, ap_src, "item_stall_cracked_bone.png", (972, 437, 1221, 686), "weathered dry cracked beast bone curio"),
    ]
    for src_img, src_rel_p, fname, crop_box, desc in icon_specs:
        art = src_img.crop(crop_box)
        medallion = apply_unified_jade_bronze_bevel_96(art)
        assert count_fluorescent_pixels(medallion) == 0
        rel_ico = f"project/assets/ui/icons/{fname}"
        Image.fromarray(medallion, mode="RGBA").save(REPO_ROOT / rel_ico, format="PNG", optimize=False)
        updates.append(
            {
                "path": rel_ico,
                "source_path": src_rel_p,
                "category": "ui_icon",
                "creation_method": (
                    f"Gemini Imagen (2026-11-29, {desc}: {src_rel_p}) + "
                    "tools/build_deep_d1_5_secondary_ui.py 96x96 dark-obsidian-jade & gilt-bronze medallion"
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
    print(f"[build_deep_d1_5_secondary_ui] Updated {len(entries)} assets cleanly (manifest={len(manifest['assets'])}).")


def main() -> int:
    all_updates: list[dict[str, str]] = []
    all_updates.extend(build_alchemy_assets())
    all_updates.extend(build_casket_and_appraisal_frames())
    all_updates.extend(build_d1_5_icons())
    update_manifest(all_updates)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
