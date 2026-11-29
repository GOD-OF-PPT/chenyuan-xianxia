#!/usr/bin/env python3
"""
Milestone D1 (`v0.1.11-slice`) — Full-Stack Song-Ming Classical Artifact UI Builder.

Deterministically builds and registers in `docs/asset-manifest.json`:
1. 33+ Unified `96x96` Dark-Obsidian-Jade (`#121916`) & Antique-Bronze Recessed Medallion Icons:
   - 16 primary HUD skill/pill/Bagua/talisman icons + 2 distinct mineral variants (`item_dew`, `pill_breakthrough`)
     from `assets_src/ui/d1_dark_jade_icons_raw.jpg`
   - 12 equipment icons + 3 derived treasure/curio icons (`tr_qingnang`, `tr_tassel`, `item_sword_shard`)
     harmonized from `assets_src/ui/ui_icon_sheet_equips_raw.jpg`
   - 7 item/herb/treasure icons (`tr_sword_box`, `pill_burnt`, `herb_ningqi`, `herb_qingmu`, `herb_corrupt`,
     `herb_chiyang`, `item_pouch`) cleanly extracted from `assets_src/ui/ui_icon_sheet_items_skills_raw.jpg`
     and mounted onto matching radial-vignetted dark-obsidian-jade wells (eliminating all white postage-stamp squares!)
2. 14 Sculpted Song-Ming Rosewood/Ebony, Gilt-Bronze & Silk-Mounted Scroll UI Frames (`project/assets/ui/frames/`):
   - `hud_action_bar_bg.png`, `hud_bar_wing_l.png`, `hud_bar_wing_r.png`, `hud_avatar_frame.png`,
     `hud_slot_frame.png`, `hud_formation_plaque.png`, `hud_boss_plaque_bg.png`,
     `hud_party_card_bg.png`, `hud_subbar_plaque.png`, `hud_minimap_scroll_frame.png`,
     `ui_xuan_loot_slip.png`, `ui_modal_scroll_frame.png`, `ui_btn_ebony_normal.png`, `ui_btn_ebony_hover.png`,
     `ui_qinglan_world_map.png`.

100% idempotent, zero fluorescent pixels (`max>=245 & sat>=0.92 == 0`), clean alpha edges.
"""

from __future__ import annotations

import hashlib
import json
import math
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

REPO_ROOT = Path(__file__).resolve().parent.parent
LIC_D1 = (
    "Project-Generated Song-Ming Gongbi Classical Artifact UI Asset "
    "(Gemini Imagen raw source in assets_src/ui/ + deterministic D1 pipeline in tools/build_deep_d1_artifact_ui.py)"
)


def count_fluorescent_pixels(arr: np.ndarray) -> int:
    rgb = arr[..., :3].astype(np.float32)
    mx = rgb.max(axis=-1)
    mn = rgb.min(axis=-1)
    sat = np.where(mx > 0.0, (mx - mn) / np.maximum(1.0, mx), 0.0)
    mask = (mx >= 245.0) & (sat >= 0.92)
    if arr.shape[-1] == 4:
        mask &= arr[..., 3] > 0
    return int(np.count_nonzero(mask))


def clamp_song_ming_mineral_hsv(arr: np.ndarray, max_sat_bright: float = 0.84) -> np.ndarray:
    """Guarantees 0 fluorescent pixels while preserving rich mineral pigments & gilt highlights."""
    out = arr.copy()
    rgb = out[..., :3].astype(np.uint8)
    hsv = cv2.cvtColor(rgb, cv2.COLOR_RGB2HSV).astype(np.float32)
    s = hsv[..., 1] / 255.0
    v = hsv[..., 2] / 255.0

    # Gently roll off ultra-high saturation on bright highlights so mineral colors never look neon
    cap_s = np.where(v > 0.82, max_sat_bright, 0.90)
    s_clamped = np.minimum(s, cap_s)
    v_clamped = np.minimum(v, 0.965)

    hsv[..., 1] = np.clip(np.round(s_clamped * 255.0), 0.0, 255.0)
    hsv[..., 2] = np.clip(np.round(v_clamped * 255.0), 0.0, 255.0)
    clean_rgb = cv2.cvtColor(hsv.astype(np.uint8), cv2.COLOR_HSV2RGB)
    out[..., :3] = clean_rgb
    assert count_fluorescent_pixels(out) == 0, "Fluorescent pixels remained after HSV clamp!"
    return out


def make_obsidian_jade_well_bg(size: int = 192) -> np.ndarray:
    """2x-supersampled radial-vignetted deep Song-Ming obsidian-jade (`#121A17` -> `#0B100E`) lacquer well."""
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    cx = (size - 1) * 0.5
    cy = (size - 1) * 0.46
    dist = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / (size * 0.68)
    t = np.clip(dist, 0.0, 1.0)

    # Center: subtle deep celadon-jade glow (#1B2823), edges: deep obsidian (#0D1210)
    r = 27.0 * (1.0 - t) + 12.0 * t
    g = 40.0 * (1.0 - t) + 18.0 * t
    b = 35.0 * (1.0 - t) + 16.0 * t

    # Subtle diagonal lacquer sheen
    diag = np.clip(1.0 - np.abs((xx + yy * 0.85 - size * 0.72) / (size * 0.42)), 0.0, 1.0) ** 2
    r += diag * 5.0
    g += diag * 8.0
    b += diag * 7.0

    rgba = np.zeros((size, size, 4), dtype=np.uint8)
    rgba[..., 0] = np.clip(np.round(r), 0, 255).astype(np.uint8)
    rgba[..., 1] = np.clip(np.round(g), 0, 255).astype(np.uint8)
    rgba[..., 2] = np.clip(np.round(b), 0, 255).astype(np.uint8)
    rgba[..., 3] = 255
    return rgba


def apply_unified_jade_bronze_bevel_96(inner_rgb_or_rgba: Image.Image) -> np.ndarray:
    """
    Mounts any icon artwork into our 2x-supersampled (192x192 -> 96x96) recessed obsidian-jade
    & double-line antique gilt-bronze medallion frame so ALL 35+ icons share 100% identical craftsmanship.
    """
    ss = 192
    well = Image.fromarray(make_obsidian_jade_well_bg(ss), mode="RGBA")

    art = inner_rgb_or_rgba.resize((ss - 16, ss - 16), Image.Resampling.LANCZOS)
    if art.mode == "RGBA":
        well.alpha_composite(art, dest=(8, 8))
    else:
        # Softly vignette outer 6px of opaque square art into the obsidian-jade well so zero seam shows
        art_rgba = art.convert("RGBA")
        arr_a = np.asarray(art_rgba, dtype=np.float32).copy()
        h_a, w_a, _ = arr_a.shape
        yy, xx = np.mgrid[0:h_a, 0:w_a].astype(np.float32)
        edge_d = np.minimum(np.minimum(xx, w_a - 1 - xx), np.minimum(yy, h_a - 1 - yy))
        alpha_m = np.clip(edge_d / 7.0, 0.0, 1.0)
        arr_a[..., 3] = np.round(alpha_m * 255.0)
        well.alpha_composite(Image.fromarray(arr_a.astype(np.uint8), mode="RGBA"), dest=(8, 8))

    dr = ImageDraw.Draw(well)
    # Recessed inner shadow just inside the bronze bezel
    dr.rounded_rectangle([8, 8, ss - 9, ss - 9], radius=12, outline=(7, 9, 8, 215), width=4)
    # Outer obsidian-ebony casing
    dr.rounded_rectangle([0, 0, ss - 1, ss - 1], radius=14, outline=(18, 15, 13, 255), width=4)
    # Chiseled antique gilt-bronze main rim + warm top catchlight
    dr.rounded_rectangle([4, 4, ss - 5, ss - 5], radius=12, outline=(186, 146, 82, 255), width=4)
    dr.line([(16, 5), (ss - 17, 5)], fill=(228, 192, 122, 220), width=2)
    dr.line([(16, ss - 6), (ss - 17, ss - 6)], fill=(112, 84, 46, 235), width=2)
    # Delicate corner filigree ticks (Song-Ming Ruyi corner brackets)
    c_col = (212, 172, 102, 215)
    for cx, cy, sx, sy in [(11, 11, 1, 1), (ss - 12, 11, -1, 1), (11, ss - 12, 1, -1), (ss - 12, ss - 12, -1, -1)]:
        dr.line([(cx, cy), (cx + sx * 14, cy)], fill=c_col, width=2)
        dr.line([(cx, cy), (cx, cy + sy * 14)], fill=c_col, width=2)

    out96 = well.resize((96, 96), Image.Resampling.LANCZOS)
    arr96 = clamp_song_ming_mineral_hsv(np.asarray(out96, dtype=np.uint8))
    return arr96


def extract_object_from_cream_card(card_rgb: np.ndarray) -> Image.Image:
    """
    Strips the `#F4EFE3` cream card & corner cloud border from `ui_icon_sheet_items_skills_raw.jpg`
    cells, returning a clean defringed RGBA Gongbi object with subtle drop shadow for dark-jade mounting.
    """
    h, w, _ = card_rgb.shape
    # Crop inside the thin inner card border (18px inset) and mask the bottom-right cloud corner ornament
    inset = 18
    sub = card_rgb[inset : h - inset, inset : w - inset].copy()
    sh, sw, _ = sub.shape
    bg_col = np.median(
        np.concatenate(
            [sub[:8, :40].reshape(-1, 3), sub[:40, :8].reshape(-1, 3), sub[:8, sw - 40 :].reshape(-1, 3)],
            axis=0,
        ).astype(np.float32),
        axis=0,
    )
    # Erase small corner cloud motif in bottom-right (last 34x26 px) back to bg_col before flood-fill
    sub[sh - 28 :, sw - 38 :] = np.round(bg_col).astype(np.uint8)

    rgb_f = sub.astype(np.float32)
    diff = np.linalg.norm(rgb_f - bg_col[None, None, :], axis=2)
    bg_cand = (diff < 28.0).astype(np.uint8)
    num_l, labels = cv2.connectedComponents(bg_cand, connectivity=8)
    border_ids = (
        set(np.unique(labels[0, :]))
        | set(np.unique(labels[sh - 1, :]))
        | set(np.unique(labels[:, 0]))
        | set(np.unique(labels[:, sw - 1]))
    )
    border_ids.discard(0)
    ext_bg = np.isin(labels, list(border_ids))

    # Also clear uniform enclosed cream holes (e.g. inside cord loops)
    holes = (diff < 16.0) & (~ext_bg)
    nh, hl, hst, _ = cv2.connectedComponentsWithStats(holes.astype(np.uint8), connectivity=8)
    for lid in range(1, nh):
        if int(hst[lid, cv2.CC_STAT_AREA]) >= 20:
            comp = hl == lid
            if float(np.std(rgb_f[comp])) < 9.5:
                ext_bg |= comp

    fg = (~ext_bg).astype(np.uint8) * 255
    fg_er = cv2.erode(fg, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3)), iterations=1)
    alpha = cv2.GaussianBlur(fg_er, (3, 3), 0.75)

    # Defringe boundary toward dark ink (#181C19) so zero cream halo appears on dark obsidian-jade!
    clean = rgb_f.copy()
    edge = (alpha > 6) & (alpha < 242)
    ink = np.array([22.0, 26.0, 24.0], dtype=np.float32)
    w_a = np.clip((alpha.astype(np.float32) - 24.0) / 200.0, 0.15, 1.0)[..., None]
    clean[edge] = clean[edge] * w_a[edge] + ink * (1.0 - w_a[edge])

    rgba = np.dstack([np.clip(clean, 0, 255).astype(np.uint8), alpha])
    ys, xs = np.where(alpha > 14)
    if ys.size > 0:
        rgba = rgba[int(ys.min()) : int(ys.max()) + 1, int(xs.min()) : int(xs.max()) + 1]

    # Center on 176x176 transparent canvas with soft ambient shadow
    canvas_sz = 176
    pil_obj = Image.fromarray(rgba, mode="RGBA")
    scale = min((canvas_sz - 28) / max(1, pil_obj.width), (canvas_sz - 28) / max(1, pil_obj.height))
    nw = max(1, int(round(pil_obj.width * scale)))
    nh_px = max(1, int(round(pil_obj.height * scale)))
    pil_obj = pil_obj.resize((nw, nh_px), Image.Resampling.LANCZOS)

    out = Image.new("RGBA", (canvas_sz, canvas_sz), (0, 0, 0, 0))
    ox = (canvas_sz - nw) // 2
    oy = (canvas_sz - nh_px) // 2

    # Subtle warm rim-glow / shadow behind object so dark objects (`pill_burnt`, `tr_sword_box`) pop on dark jade
    a_chan = pil_obj.split()[3]
    glow = Image.new("RGBA", (canvas_sz, canvas_sz), (0, 0, 0, 0))
    glow_mask = Image.new("L", (canvas_sz, canvas_sz), 0)
    glow_mask.paste(a_chan, (ox, oy))
    glow_blur = glow_mask.filter(ImageFilter.GaussianBlur(radius=6.0))
    g_arr = np.zeros((canvas_sz, canvas_sz, 4), dtype=np.uint8)
    g_arr[..., 0] = 86
    g_arr[..., 1] = 112
    g_arr[..., 2] = 96
    g_arr[..., 3] = np.clip(np.asarray(glow_blur, dtype=np.float32) * 0.42, 0, 110).astype(np.uint8)
    out.alpha_composite(Image.fromarray(g_arr, mode="RGBA"))
    out.alpha_composite(pil_obj, dest=(ox, oy))
    return out


def harmonize_dark_equip_card(card_rgb: np.ndarray) -> Image.Image:
    """
    Takes a dark-background equipment cell from `ui_icon_sheet_equips_raw.jpg` (`#23201C` bg)
    and smoothly remaps its dark studio backdrop into our `#121916` obsidian-jade tone while keeping
    100% of painted blade/jade/silk highlights crisp.
    """
    h, w, _ = card_rgb.shape
    sub = card_rgb[8 : h - 8, 8 : w - 8].astype(np.float32)
    sh, sw, _ = sub.shape
    bg = np.median(
        np.concatenate([sub[:10, :10].reshape(-1, 3), sub[:10, sw - 10 :].reshape(-1, 3)], axis=0),
        axis=0,
    )
    diff = np.linalg.norm(sub - bg[None, None, :], axis=2)
    fg_weight = np.clip((diff - 7.0) / 18.0, 0.0, 1.0)[..., None]

    pil_sub = Image.fromarray(np.clip(sub, 0, 255).astype(np.uint8), mode="RGB").resize(
        (176, 176), Image.Resampling.LANCZOS
    )
    pil_w = Image.fromarray(np.round(fg_weight[..., 0] * 255.0).astype(np.uint8), mode="L").resize(
        (176, 176), Image.Resampling.BILINEAR
    )
    # Feather outer 6px to 0 so zero square edge ever shows
    w_arr = np.asarray(pil_w, dtype=np.float32) / 255.0
    yy, xx = np.mgrid[0:176, 0:176].astype(np.float32)
    edge_d = np.minimum(np.minimum(xx, 175.0 - xx), np.minimum(yy, 175.0 - yy))
    w_arr *= np.clip(edge_d / 8.0, 0.0, 1.0)

    rgb_arr = np.asarray(pil_sub, dtype=np.uint8)
    rgba = np.dstack([rgb_arr, np.round(w_arr * 255.0).astype(np.uint8)])
    return Image.fromarray(rgba, mode="RGBA")


def tint_rgba_artwork(art: Image.Image, mul_rgb: tuple[float, float, float], add_rgb: tuple[float, float, float] = (0.0, 0.0, 0.0)) -> Image.Image:
    arr = np.asarray(art.convert("RGBA"), dtype=np.float32).copy()
    for c in range(3):
        arr[..., c] = np.clip(arr[..., c] * mul_rgb[c] + add_rgb[c], 0.0, 255.0)
    return Image.fromarray(arr.astype(np.uint8), mode="RGBA")


def extract_ornament_rgba(
    src_rgb: np.ndarray,
    box: tuple[int, int, int, int],
    bg_col: np.ndarray,
    low_tol: float = 24.0,
    high_tol: float = 42.0,
    punch_inner_hole: bool = False,
) -> Image.Image:
    """
    Cleanly extracts sculpted ebony/gilt-bronze/scroll ornaments from `d1_ebony_hud_ornaments_raw.jpg`,
    rejecting soft studio cast shadows on the `#999282` backdrop and guaranteeing `border == 0`.
    """
    x0, y0, x1, y1 = box
    sub = src_rgb[y0:y1, x0:x1].astype(np.float32)
    h, w, _ = sub.shape
    diff = np.linalg.norm(sub - bg_col[None, None, :], axis=2)

    # Also detect neutral grey shadow pixels that are merely darkened versions of bg_col!
    bg_unit = bg_col / max(1.0, float(np.linalg.norm(bg_col)))
    sub_norm = np.maximum(1.0, np.linalg.norm(sub, axis=2))
    cos_sim = np.sum(sub * bg_unit[None, None, :], axis=2) / sub_norm
    luma = 0.299 * sub[..., 0] + 0.587 * sub[..., 1] + 0.114 * sub[..., 2]
    bg_luma = float(0.299 * bg_col[0] + 0.587 * bg_col[1] + 0.114 * bg_col[2])

    # Cast shadow on neutral backdrop has very high cosine similarity to bg_col and luma between 55%..104% of bg_luma
    is_backdrop_or_shadow = (diff < low_tol) | ((cos_sim > 0.9965) & (luma > bg_luma * 0.56) & (luma < bg_luma * 1.06))
    num_l, labels = cv2.connectedComponents(is_backdrop_or_shadow.astype(np.uint8), connectivity=8)
    border_ids = (
        set(np.unique(labels[0, :]))
        | set(np.unique(labels[h - 1, :]))
        | set(np.unique(labels[:, 0]))
        | set(np.unique(labels[:, w - 1]))
    )
    border_ids.discard(0)
    ext_bg = np.isin(labels, list(border_ids))

    if punch_inner_hole:
        # Center of square avatar frame is backdrop
        cy, cx = h // 2, w // 2
        center_id = int(labels[cy, cx])
        if center_id > 0:
            ext_bg |= labels == center_id

    # Keep main connected foreground component(s)
    fg_bin = (~ext_bg).astype(np.uint8)
    nf, fl, fst, _ = cv2.connectedComponentsWithStats(fg_bin, connectivity=8)
    if nf > 1:
        max_a = int(fst[1:, cv2.CC_STAT_AREA].max())
        keep = np.zeros_like(fg_bin, dtype=bool)
        for idx in range(1, nf):
            if int(fst[idx, cv2.CC_STAT_AREA]) >= max(120, int(max_a * 0.08)):
                keep |= fl == idx
        fg_bin = keep.astype(np.uint8)

    # Smooth alpha transition without halo
    fg_er = cv2.erode(fg_bin * 255, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3)), iterations=1)
    alpha = cv2.GaussianBlur(fg_er, (3, 3), 0.75)

    # Defringe semi-transparent edge pixels toward dark ebony (#1A1512)
    clean = sub.copy()
    edge = (alpha > 4) & (alpha < 242)
    ebony = np.array([26.0, 21.0, 18.0], dtype=np.float32)
    wa = np.clip((alpha.astype(np.float32) - 20.0) / 205.0, 0.10, 1.0)[..., None]
    clean[edge] = clean[edge] * wa[edge] + ebony * (1.0 - wa[edge])

    rgba = np.dstack([np.clip(clean, 0, 255).astype(np.uint8), alpha])
    ys, xs = np.where(alpha > 12)
    if ys.size > 0:
        rgba = rgba[int(ys.min()) : int(ys.max()) + 1, int(xs.min()) : int(xs.max()) + 1]

    # Add 2px transparent safety margin on all 4 sides so outer border alpha == 0
    padded = np.zeros((rgba.shape[0] + 4, rgba.shape[1] + 4, 4), dtype=np.uint8)
    padded[2:-2, 2:-2] = rgba
    return Image.fromarray(padded, mode="RGBA")


def build_all_d1_icons() -> list[dict[str, str]]:
    updates: list[dict[str, str]] = []

    # 1. 16 Primary Dark-Jade Icons + 2 Mineral Variants from `d1_dark_jade_icons_raw.jpg`
    d1_ic_src = "assets_src/ui/d1_dark_jade_icons_raw.jpg"
    d1_ic = np.asarray(Image.open(REPO_ROOT / d1_ic_src).convert("RGB"))

    col_spans = [(28, 242), (279, 493), (530, 744), (781, 995)]
    row_spans = [(28, 242), (279, 493), (530, 744), (781, 995)]

    grid_specs = [
        (0, 0, "sk_metal_sword.png", "celadon crescent-moon sword"),
        (0, 1, "sk_fire_blade.png", "blazing cinnabar-flame sword"),
        (0, 2, "sk_water_stream.png", "indigo-celadon surging stream wave"),
        (0, 3, "sk_wood_gale.png", "emerald bamboo wind leaves"),
        (1, 0, "sk_wood_heal.png", "luminous celadon healing lotus"),
        (1, 1, "sk_sweet_rain.png", "celadon sweet-rain porcelain vase"),
        (1, 2, "sk_interrupt_seal.png", "gilt-bronze sword-mudra interrupt seal"),
        (1, 3, "sk_lotus_shield.png", "celadon-gold lotus ward bell"),
        (2, 0, "sk_taunt_bell.png", "antique bronze guardian taunt bell"),
        (2, 1, "sk_earth_cleave.png", "ochre-bronze heavy mountain greatsword"),
        (2, 2, "sk_bond_qinglian.png", "twin crossed swords over celadon lotus"),
        (2, 3, "hud_formation_bagua.png", "antique bronze and celadon Yin-Yang Bagua disc"),
        (3, 0, "pill_huichun.png", "celadon-jade medicine gourd"),
        (3, 1, "pill_juqi.png", "golden qi-gathering pill in lacquer dish"),
        (3, 2, "pill_qingmu.png", "Qingmu detox herb dispelling miasma"),
        (3, 3, "item_talisman_stealth.png", "ochre-gilt stealth talisman with cinnabar runes"),
    ]

    raw_cells: dict[str, Image.Image] = {}
    for r_i, c_i, fname, desc in grid_specs:
        x0, x1 = col_spans[c_i]
        y0, y1 = row_spans[r_i]
        cell_im = Image.fromarray(d1_ic[y0:y1, x0:x1], mode="RGB")
        raw_cells[fname] = cell_im
        arr96 = apply_unified_jade_bronze_bevel_96(cell_im)
        rel = f"project/assets/ui/icons/{fname}"
        Image.fromarray(arr96, mode="RGBA").save(REPO_ROOT / rel, format="PNG", optimize=False)
        updates.append(
            {
                "path": rel,
                "source_path": d1_ic_src,
                "category": "ui_icon",
                "creation_method": (
                    f"Gemini Imagen (2026-11-29, Song-Ming dark-obsidian-jade icon: {desc}) + "
                    "tools/build_deep_d1_artifact_ui.py 2x-supersampled bronze-jade bezel"
                ),
                "license": LIC_D1,
            }
        )

    # Derived mineral variants from `d1_dark_jade_icons_raw.jpg`
    dew_cell = tint_rgba_artwork(raw_cells["pill_huichun.png"], (0.82, 1.02, 1.18), (0.0, 4.0, 10.0)).convert("RGB")
    bt_cell = tint_rgba_artwork(raw_cells["pill_juqi.png"], (1.08, 0.94, 0.82), (8.0, 0.0, -4.0)).convert("RGB")
    for fname, var_im, desc in [
        ("item_dew.png", dew_cell, "celadon-azure marrow-cleansing spring gourd"),
        ("pill_breakthrough.png", bt_cell, "radiant crimson-gold breakthrough pill"),
    ]:
        arr96 = apply_unified_jade_bronze_bevel_96(var_im)
        rel = f"project/assets/ui/icons/{fname}"
        Image.fromarray(arr96, mode="RGBA").save(REPO_ROOT / rel, format="PNG", optimize=False)
        updates.append(
            {
                "path": rel,
                "source_path": d1_ic_src,
                "category": "ui_icon",
                "creation_method": (
                    f"Gemini Imagen ({d1_ic_src}) + tools/build_deep_d1_artifact_ui.py mineral hue variant ({desc})"
                ),
                "license": LIC_D1,
            }
        )

    # 2. 12 Equipment Icons + 3 Derived Treasure/Shard Icons from `ui_icon_sheet_equips_raw.jpg`
    eq_src = "assets_src/ui/ui_icon_sheet_equips_raw.jpg"
    eq_im = np.asarray(Image.open(REPO_ROOT / eq_src).convert("RGB"))
    eq_boxes = [
        ("eq_sword_iron.png", (118, 54, 314, 249)),
        ("eq_robe_rain.png", (404, 54, 600, 250)),
        ("eq_boots_mist.png", (709, 52, 904, 247)),
        ("eq_needle_silver.png", (1062, 54, 1257, 247)),
        ("eq_robe_herb.png", (118, 287, 312, 482)),
        ("eq_wrist_dew.png", (403, 287, 600, 480)),
        ("eq_sword_qingyun.png", (704, 287, 904, 480)),
        ("eq_robe_cloud.png", (1061, 288, 1257, 482)),
        ("eq_boots_wind.png", (118, 521, 314, 716)),
        ("eq_sword_ancient.png", (403, 522, 601, 715)),
        ("eq_pendant_jade.png", (709, 519, 904, 715)),
        ("eq_pendant_tiger.png", (1061, 520, 1257, 715)),
    ]
    eq_art_map: dict[str, Image.Image] = {}
    for fname, (x0, y0, x1, y1) in eq_boxes:
        art_rgba = harmonize_dark_equip_card(eq_im[y0:y1, x0:x1])
        eq_art_map[fname] = art_rgba
        arr96 = apply_unified_jade_bronze_bevel_96(art_rgba)
        rel = f"project/assets/ui/icons/{fname}"
        Image.fromarray(arr96, mode="RGBA").save(REPO_ROOT / rel, format="PNG", optimize=False)
        updates.append(
            {
                "path": rel,
                "source_path": eq_src,
                "category": "ui_icon",
                "creation_method": (
                    f"Gemini Imagen ({eq_src}) + tools/build_deep_d1_artifact_ui.py dark-obsidian-jade harmonization"
                ),
                "license": LIC_D1,
            }
        )

    for fname, base_key, mul_c in [
        ("item_sword_shard.png", "eq_sword_ancient.png", (0.88, 1.05, 0.96)),
        ("tr_qingnang.png", "eq_wrist_dew.png", (0.86, 1.12, 0.94)),
        ("tr_tassel.png", "eq_pendant_tiger.png", (1.06, 0.95, 0.78)),
    ]:
        art_t = tint_rgba_artwork(eq_art_map[base_key], mul_c)
        arr96 = apply_unified_jade_bronze_bevel_96(art_t)
        rel = f"project/assets/ui/icons/{fname}"
        Image.fromarray(arr96, mode="RGBA").save(REPO_ROOT / rel, format="PNG", optimize=False)
        updates.append(
            {
                "path": rel,
                "source_path": eq_src,
                "category": "ui_icon",
                "creation_method": (
                    f"Gemini Imagen ({eq_src}) + tools/build_deep_d1_artifact_ui.py obsidian-jade treasure variant ({fname})"
                ),
                "license": LIC_D1,
            }
        )

    # 3. 7 Cream-Card Item/Herb/Treasure Icons Extracted onto Obsidian-Jade Wells (`ui_icon_sheet_items_skills_raw.jpg`)
    it_src = "assets_src/ui/ui_icon_sheet_items_skills_raw.jpg"
    it_im = np.asarray(Image.open(REPO_ROOT / it_src).convert("RGB"))
    it_extractions = [
        ("tr_sword_box.png", (135, 36, 345, 244), (1.0, 1.0, 1.0)),
        ("pill_burnt.png", (1031, 36, 1241, 244), (1.0, 1.0, 1.0)),
        ("herb_ningqi.png", (135, 281, 345, 489), (1.0, 1.0, 1.0)),
        ("herb_qingmu.png", (135, 281, 345, 489), (0.82, 1.08, 0.92)),
        ("herb_corrupt.png", (435, 281, 646, 489), (1.0, 1.0, 1.0)),
        ("herb_chiyang.png", (730, 281, 941, 489), (1.0, 1.0, 1.0)),
        ("item_pouch.png", (135, 525, 345, 733), (1.0, 1.0, 1.0)),
    ]
    for fname, (x0, y0, x1, y1), mul_c in it_extractions:
        cut_obj = extract_object_from_cream_card(it_im[y0:y1, x0:x1])
        if mul_c != (1.0, 1.0, 1.0):
            cut_obj = tint_rgba_artwork(cut_obj, mul_c)
        arr96 = apply_unified_jade_bronze_bevel_96(cut_obj)
        rel = f"project/assets/ui/icons/{fname}"
        Image.fromarray(arr96, mode="RGBA").save(REPO_ROOT / rel, format="PNG", optimize=False)
        updates.append(
            {
                "path": rel,
                "source_path": it_src,
                "category": "ui_icon",
                "creation_method": (
                    f"Gemini Imagen ({it_src}) + tools/build_deep_d1_artifact_ui.py cream-card removal & "
                    "dark-obsidian-jade medallion compositing"
                ),
                "license": LIC_D1,
            }
        )

    return updates


def make_carved_ebony_woodgrain(w: int, h: int, base_rgb: tuple[int, int, int] = (24, 20, 17)) -> np.ndarray:
    """Deterministic subtle horizontal rosewood/ebony grain with warm vignette."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    grain = (
        np.sin(yy * 0.55 + np.sin(xx * 0.045) * 1.8) * 2.2
        + np.cos(yy * 1.35 - xx * 0.02) * 1.3
    )
    vy = 1.0 - 0.22 * np.abs((yy - h * 0.5) / max(1.0, h * 0.5)) ** 1.6
    arr = np.zeros((h, w, 4), dtype=np.uint8)
    for idx, c in enumerate(base_rgb):
        arr[..., idx] = np.clip(np.round((c + grain) * vy), 8, 255).astype(np.uint8)
    arr[..., 3] = 255
    return arr


def build_all_d1_frames_and_maps() -> list[dict[str, str]]:
    updates: list[dict[str, str]] = []

    orn_src = "assets_src/ui/d1_ebony_hud_ornaments_raw.jpg"
    orn_rgb = np.asarray(Image.open(REPO_ROOT / orn_src).convert("RGB"))
    bg_orn = np.median(orn_rgb[:24, :24].astype(np.float32), axis=(0, 1))

    # 1. `hud_action_bar_bg.png` (960x112 RGBA, 9-slice 68, 14, 68, 14)
    # Extract sculpted carved rosewood bar + gilt-bronze Ruyi cloud end-clasps
    raw_bar = extract_ornament_rgba(orn_rgb, (96, 20, 1286, 220), bg_orn)
    bar_960 = raw_bar.resize((960, 112), Image.Resampling.LANCZOS)
    bar_arr = np.asarray(bar_960, dtype=np.float32).copy()
    # Darken center slot-bed slightly (`x=76..884, y=14..98`) so mean_luma stays rich dark ebony (< 60)
    # while keeping the sculpted gilt-bronze Ruyi end-clasps luminous!
    yy_b, xx_b = np.mgrid[0:112, 0:960].astype(np.float32)
    in_bed = (
        np.clip((xx_b - 68.0) / 28.0, 0.0, 1.0)
        * np.clip((892.0 - xx_b) / 28.0, 0.0, 1.0)
        * np.clip((yy_b - 10.0) / 8.0, 0.0, 1.0)
        * np.clip((102.0 - yy_b) / 8.0, 0.0, 1.0)
    )[..., None]
    bar_arr[..., :3] = bar_arr[..., :3] * (1.0 - 0.42 * in_bed) + np.array([18.0, 15.0, 13.0]) * (0.42 * in_bed)
    bar_out = clamp_song_ming_mineral_hsv(np.clip(np.round(bar_arr), 0, 255).astype(np.uint8))
    rel_bar = "project/assets/ui/frames/hud_action_bar_bg.png"
    Image.fromarray(bar_out, mode="RGBA").save(REPO_ROOT / rel_bar, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_bar,
            "source_path": orn_src,
            "category": "ui_frame",
            "creation_method": (
                f"Gemini Imagen ({orn_src}) + tools/build_deep_d1_artifact_ui.py carved rosewood & gilt-bronze "
                "Ruyi action-bar pedestal extraction"
            ),
            "license": LIC_D1,
        }
    )

    # 2. `hud_bar_wing_l.png` & `hud_bar_wing_r.png` (152x88 RGBA — mirrored pair for 100% symmetry!)
    wing_l_raw = extract_ornament_rgba(orn_rgb, (98, 248, 467, 480), bg_orn)
    wing_l_im = wing_l_raw.resize((152, 88), Image.Resampling.LANCZOS)
    wing_l_arr = clamp_song_ming_mineral_hsv(np.asarray(wing_l_im, dtype=np.uint8))
    wing_r_arr = wing_l_arr[:, ::-1, :].copy()
    for rel_w, w_arr, side_desc in [
        ("project/assets/ui/frames/hud_bar_wing_l.png", wing_l_arr, "left"),
        ("project/assets/ui/frames/hud_bar_wing_r.png", wing_r_arr, "right"),
    ]:
        Image.fromarray(w_arr, mode="RGBA").save(REPO_ROOT / rel_w, format="PNG", optimize=False)
        updates.append(
            {
                "path": rel_w,
                "source_path": orn_src,
                "category": "ui_frame",
                "creation_method": (
                    f"Gemini Imagen ({orn_src}) + tools/build_deep_d1_artifact_ui.py sculpted ebony-gilt "
                    f"{side_desc} cloud wing cutout"
                ),
                "license": LIC_D1,
            }
        )

    # 3. `hud_avatar_frame.png` (96x96 RGBA — carved gilt-bronze & dark-jade bezel with crisp transparent window)
    av_raw = extract_ornament_rgba(orn_rgb, (882, 200, 1218, 520), bg_orn, punch_inner_hole=True)
    av_96 = av_raw.resize((96, 96), Image.Resampling.LANCZOS)
    av_arr = np.asarray(av_96, dtype=np.uint8).copy()
    # Guarantee crisp rectangular inner portrait window (14..82) with soft 2px bevel shadow
    av_arr[15:81, 15:81, 3] = 0
    av_dr = ImageDraw.Draw(Image.fromarray(av_arr, mode="RGBA"))
    av_pil = Image.fromarray(av_arr, mode="RGBA")
    av_dr = ImageDraw.Draw(av_pil)
    av_dr.rectangle([14, 14, 81, 81], outline=(16, 26, 22, 230), width=2)
    av_dr.rectangle([12, 12, 83, 83], outline=(168, 134, 74, 240), width=1)
    av_out = clamp_song_ming_mineral_hsv(np.asarray(av_pil, dtype=np.uint8))
    rel_av = "project/assets/ui/frames/hud_avatar_frame.png"
    Image.fromarray(av_out, mode="RGBA").save(REPO_ROOT / rel_av, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_av,
            "source_path": orn_src,
            "category": "ui_frame",
            "creation_method": (
                f"Gemini Imagen ({orn_src}) + tools/build_deep_d1_artifact_ui.py 96x96 gilt-bronze & "
                "dark-jade portrait frame with transparent inner window"
            ),
            "license": LIC_D1,
        }
    )

    # 4. `ui_xuan_loot_slip.png` (364x62 RGBA — silk-mounted wooden-roller Xuan loot slip with cinnabar diamond seal)
    slip_raw = extract_ornament_rgba(orn_rgb, (96, 480, 1290, 764), bg_orn)
    slip_im = slip_raw.resize((364, 62), Image.Resampling.LANCZOS)
    slip_out = clamp_song_ming_mineral_hsv(np.asarray(slip_im, dtype=np.uint8))
    rel_slip = "project/assets/ui/frames/ui_xuan_loot_slip.png"
    Image.fromarray(slip_out, mode="RGBA").save(REPO_ROOT / rel_slip, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_slip,
            "source_path": orn_src,
            "category": "ui_frame",
            "creation_method": (
                f"Gemini Imagen ({orn_src}) + tools/build_deep_d1_artifact_ui.py silk-mounted wooden-roller "
                "Xuan loot scroll extraction"
            ),
            "license": LIC_D1,
        }
    )

    # Extract authentic gilt-bronze Ruyi corner clasp from `raw_bar` for cohesive frame corners
    clasp_l = raw_bar.crop((0, 0, int(raw_bar.width * 0.13), raw_bar.height))

    # 5. `hud_slot_frame.png` (64x90 RGBA — 2x-supersampled dark-jade recessed slot + spacious lower bronze keycap badge)
    ss_w, ss_h = 128, 180
    slot_im = Image.fromarray(make_carved_ebony_woodgrain(ss_w, ss_h, (24, 20, 17)), mode="RGBA")
    sdr = ImageDraw.Draw(slot_im)
    # Outer chamfered bronze-ebony casing
    sdr.rounded_rectangle([1, 1, ss_w - 2, ss_h - 2], radius=10, outline=(14, 12, 10, 255), width=3)
    sdr.rounded_rectangle([4, 4, ss_w - 5, ss_h - 5], radius=8, outline=(138, 108, 62, 245), width=2)
    # Upper recessed obsidian-jade icon well (8..119, 8..116)
    sdr.rounded_rectangle([8, 8, ss_w - 9, 116], radius=8, fill=(13, 19, 17, 255), outline=(176, 140, 80, 235), width=2)
    sdr.line([(14, 10), (ss_w - 15, 10)], fill=(7, 10, 9, 240), width=3)
    # Spacious lower engraved antique-bronze keycap badge (8..119, 122..170 — zero inner rivets colliding with '5(3)'/'特技')
    sdr.rounded_rectangle([8, 122, ss_w - 9, ss_h - 9], radius=6, fill=(32, 26, 21, 255), outline=(168, 132, 74, 235), width=2)
    sdr.line([(14, 124), (ss_w - 15, 124)], fill=(214, 176, 106, 145), width=2)
    # Clear 4 corner pixels outside rounded rect
    mask_slot = Image.new("L", (ss_w, ss_h), 0)
    ImageDraw.Draw(mask_slot).rounded_rectangle([1, 1, ss_w - 2, ss_h - 2], radius=10, fill=255)
    slot_im.putalpha(mask_slot)
    slot_64 = clamp_song_ming_mineral_hsv(np.asarray(slot_im.resize((64, 90), Image.Resampling.LANCZOS), dtype=np.uint8))
    rel_slot = "project/assets/ui/frames/hud_slot_frame.png"
    Image.fromarray(slot_64, mode="RGBA").save(REPO_ROOT / rel_slot, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_slot,
            "source_path": orn_src,
            "category": "ui_frame",
            "creation_method": (
                "tools/build_deep_d1_artifact_ui.py 2x-supersampled obsidian-jade recessed slot & "
                "engraved bronze keycap housing"
            ),
            "license": LIC_D1,
        }
    )

    # 6. `hud_formation_plaque.png` (316x44 RGBA — stepped rosewood & gilt-bronze Ruyi Qimen plaque)
    fp_im = Image.new("RGBA", (632, 88), (0, 0, 0, 0))
    fp_dr = ImageDraw.Draw(fp_im)
    poly_fp = [(36, 6), (596, 6), (626, 44), (596, 82), (36, 82), (6, 44)]
    fp_dr.polygon(poly_fp, fill=(28, 23, 19, 250), outline=(198, 158, 88, 255))
    fp_dr.line(poly_fp + [poly_fp[0]], fill=(198, 158, 88, 255), width=4)
    poly_in = [(44, 14), (588, 14), (612, 44), (588, 74), (44, 74), (20, 44)]
    fp_dr.line(poly_in + [poly_in[0]], fill=(88, 148, 124, 190), width=2)
    for cx_d in [38, 594]:
        fp_dr.polygon([(cx_d, 34), (cx_d + 10, 44), (cx_d, 54), (cx_d - 10, 44)], fill=(214, 172, 98, 235))
    fp_out = clamp_song_ming_mineral_hsv(np.asarray(fp_im.resize((316, 44), Image.Resampling.LANCZOS), dtype=np.uint8))
    rel_fp = "project/assets/ui/frames/hud_formation_plaque.png"
    Image.fromarray(fp_out, mode="RGBA").save(REPO_ROOT / rel_fp, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_fp,
            "source_path": orn_src,
            "category": "ui_frame",
            "creation_method": (
                "tools/build_deep_d1_artifact_ui.py 2x-supersampled stepped ebony-gilt & celadon Qimen formation plaque"
            ),
            "license": LIC_D1,
        }
    )

    # 7. `hud_boss_plaque_bg.png` (648x188 RGBA — dark rosewood Ruyi boss plaque with gilt clasps)
    bp_im = Image.new("RGBA", (648, 188), (0, 0, 0, 0))
    bp_body = Image.fromarray(make_carved_ebony_woodgrain(636, 176, (22, 18, 16)), mode="RGBA")
    bp_mask = Image.new("L", (636, 176), 0)
    ImageDraw.Draw(bp_mask).rounded_rectangle([0, 0, 635, 175], radius=10, fill=246)
    bp_body.putalpha(bp_mask)
    bp_im.alpha_composite(bp_body, dest=(6, 6))
    bp_dr = ImageDraw.Draw(bp_im)
    bp_dr.rounded_rectangle([6, 6, 641, 181], radius=10, outline=(196, 154, 84, 255), width=3)
    bp_dr.rounded_rectangle([12, 12, 635, 175], radius=7, outline=(112, 86, 48, 215), width=1)
    # Composite scaled Ruyi clasps on left & right flanks
    clasp_bp_l = clasp_l.resize((54, 164), Image.Resampling.LANCZOS)
    clasp_bp_r = clasp_bp_l.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    bp_im.alpha_composite(clasp_bp_l, dest=(2, 12))
    bp_im.alpha_composite(clasp_bp_r, dest=(648 - 56, 12))
    bp_out = clamp_song_ming_mineral_hsv(np.asarray(bp_im, dtype=np.uint8))
    rel_bp = "project/assets/ui/frames/hud_boss_plaque_bg.png"
    Image.fromarray(bp_out, mode="RGBA").save(REPO_ROOT / rel_bp, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_bp,
            "source_path": orn_src,
            "category": "ui_frame",
            "creation_method": (
                f"Gemini Imagen ({orn_src}) + tools/build_deep_d1_artifact_ui.py dark-ebony & gilt-Ruyi boss plaque"
            ),
            "license": LIC_D1,
        }
    )

    # 8. `hud_party_card_bg.png` (408x88 RGBA — unified ebony-bronze party chassis docking portrait + HP/MP bars)
    pc_im = Image.new("RGBA", (816, 176), (0, 0, 0, 0))
    pc_wood = Image.fromarray(make_carved_ebony_woodgrain(804, 164, (23, 19, 17)), mode="RGBA")
    pc_mask = Image.new("L", (804, 164), 0)
    ImageDraw.Draw(pc_mask).rounded_rectangle([0, 0, 803, 163], radius=14, fill=238)
    pc_wood.putalpha(pc_mask)
    pc_im.alpha_composite(pc_wood, dest=(6, 6))
    pc_dr = ImageDraw.Draw(pc_im)
    pc_dr.rounded_rectangle([6, 6, 809, 169], radius=14, outline=(158, 124, 68, 245), width=3)
    pc_dr.rounded_rectangle([12, 12, 803, 163], radius=10, outline=(86, 68, 40, 190), width=2)
    # Recessed portrait cradle on left (`10..166, 10..166`) + vertical bronze divider bar
    pc_dr.rounded_rectangle([12, 12, 166, 164], radius=8, fill=(14, 18, 16, 250), outline=(182, 144, 80, 235), width=2)
    pc_dr.line([(172, 18), (172, 158)], fill=(176, 138, 76, 200), width=3)
    pc_out = clamp_song_ming_mineral_hsv(np.asarray(pc_im.resize((408, 88), Image.Resampling.LANCZOS), dtype=np.uint8))
    rel_pc = "project/assets/ui/frames/hud_party_card_bg.png"
    Image.fromarray(pc_out, mode="RGBA").save(REPO_ROOT / rel_pc, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_pc,
            "source_path": orn_src,
            "category": "ui_frame",
            "creation_method": (
                "tools/build_deep_d1_artifact_ui.py 2x-supersampled unified ebony-bronze party frame chassis"
            ),
            "license": LIC_D1,
        }
    )

    # 9. `hud_subbar_plaque.png` (320x38 RGBA — sculpted shoulder cradle for Pet bar & Attunement lotus gauge)
    sb_im = Image.new("RGBA", (640, 76), (0, 0, 0, 0))
    sb_dr = ImageDraw.Draw(sb_im)
    sb_poly = [(22, 6), (618, 6), (634, 38), (618, 70), (22, 70), (6, 38)]
    sb_dr.polygon(sb_poly, fill=(24, 21, 18, 242), outline=(172, 136, 76, 245))
    sb_dr.line(sb_poly + [sb_poly[0]], fill=(172, 136, 76, 245), width=3)
    sb_in = [(28, 12), (612, 12), (624, 38), (612, 64), (28, 64), (16, 38)]
    sb_dr.line(sb_in + [sb_in[0]], fill=(76, 128, 108, 175), width=2)
    sb_out = clamp_song_ming_mineral_hsv(np.asarray(sb_im.resize((320, 38), Image.Resampling.LANCZOS), dtype=np.uint8))
    rel_sb = "project/assets/ui/frames/hud_subbar_plaque.png"
    Image.fromarray(sb_out, mode="RGBA").save(REPO_ROOT / rel_sb, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_sb,
            "source_path": orn_src,
            "category": "ui_frame",
            "creation_method": (
                "tools/build_deep_d1_artifact_ui.py 2x-supersampled ebony-jade shoulder sub-plaque"
            ),
            "license": LIC_D1,
        }
    )

    # 10. `hud_minimap_scroll_frame.png` (356x256 RGBA — carved ebony & gilt Ruyi cartography box)
    mm_im = Image.new("RGBA", (356, 256), (0, 0, 0, 0))
    mm_wood = Image.fromarray(make_carved_ebony_woodgrain(348, 248, (22, 19, 17)), mode="RGBA")
    mm_mask = Image.new("L", (348, 248), 0)
    ImageDraw.Draw(mm_mask).rounded_rectangle([0, 0, 347, 247], radius=10, fill=244)
    mm_wood.putalpha(mm_mask)
    mm_im.alpha_composite(mm_wood, dest=(4, 4))
    mm_dr = ImageDraw.Draw(mm_im)
    mm_dr.rounded_rectangle([4, 4, 351, 251], radius=10, outline=(188, 148, 82, 250), width=2)
    mm_dr.rounded_rectangle([9, 9, 346, 246], radius=7, outline=(96, 76, 44, 200), width=1)
    # Corner Ruyi brackets
    for cx, cy, sx, sy in [(11, 11, 1, 1), (344, 11, -1, 1), (11, 244, 1, -1), (344, 244, -1, -1)]:
        mm_dr.line([(cx, cy), (cx + sx * 16, cy)], fill=(216, 174, 98, 235), width=2)
        mm_dr.line([(cx, cy), (cx, cy + sy * 16)], fill=(216, 174, 98, 235), width=2)
    mm_out = clamp_song_ming_mineral_hsv(np.asarray(mm_im, dtype=np.uint8))
    rel_mm = "project/assets/ui/frames/hud_minimap_scroll_frame.png"
    Image.fromarray(mm_out, mode="RGBA").save(REPO_ROOT / rel_mm, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_mm,
            "source_path": orn_src,
            "category": "ui_frame",
            "creation_method": (
                "tools/build_deep_d1_artifact_ui.py carved rosewood & gilt-filigree minimap cartography frame"
            ),
            "license": LIC_D1,
        }
    )

    # 11. `ui_btn_ebony_normal.png` & `ui_btn_ebony_hover.png` (180x44 RGBA, 9-slice 18, 8, 18, 8)
    for fname, base_c, rim_c, inner_c, desc in [
        ("ui_btn_ebony_normal.png", (27, 23, 20), (144, 112, 64, 245), (78, 62, 38, 180), "normal"),
        ("ui_btn_ebony_hover.png", (42, 34, 27), (218, 174, 96, 255), (96, 164, 138, 205), "hover"),
    ]:
        bt_im = Image.new("RGBA", (360, 88), (0, 0, 0, 0))
        bt_wood = Image.fromarray(make_carved_ebony_woodgrain(352, 80, base_c), mode="RGBA")
        bt_mask = Image.new("L", (352, 80), 0)
        ImageDraw.Draw(bt_mask).rounded_rectangle([0, 0, 351, 79], radius=12, fill=248)
        bt_wood.putalpha(bt_mask)
        bt_im.alpha_composite(bt_wood, dest=(4, 4))
        bdr = ImageDraw.Draw(bt_im)
        bdr.rounded_rectangle([4, 4, 355, 83], radius=12, outline=rim_c, width=3)
        bdr.rounded_rectangle([10, 10, 349, 77], radius=8, outline=inner_c, width=2)
        bdr.line([(20, 6), (339, 6)], fill=(232, 198, 128, 120 if desc == "normal" else 200), width=2)
        for cx, cy, sx, sy in [(11, 11, 1, 1), (348, 11, -1, 1), (11, 76, 1, -1), (348, 76, -1, -1)]:
            bdr.line([(cx, cy), (cx + sx * 12, cy)], fill=rim_c, width=2)
            bdr.line([(cx, cy), (cx, cy + sy * 10)], fill=rim_c, width=2)
        bt_out = clamp_song_ming_mineral_hsv(np.asarray(bt_im.resize((180, 44), Image.Resampling.LANCZOS), dtype=np.uint8))
        rel_bt = f"project/assets/ui/frames/{fname}"
        Image.fromarray(bt_out, mode="RGBA").save(REPO_ROOT / rel_bt, format="PNG", optimize=False)
        updates.append(
            {
                "path": rel_bt,
                "source_path": orn_src,
                "category": "ui_frame",
                "creation_method": (
                    f"tools/build_deep_d1_artifact_ui.py 2x-supersampled carved ebony-bronze button plate ({desc})"
                ),
                "license": LIC_D1,
            }
        )

    # 12. `ui_qinglan_world_map.png` (1024x544 RGBA) & `ui_modal_scroll_frame.png` (640x480 RGBA)
    map_src = "assets_src/ui/d1_qinglan_scroll_map_raw.jpg"
    map_raw = Image.open(REPO_ROOT / map_src).convert("RGB")
    map_enh = ImageEnhance.Color(map_raw).enhance(0.92)
    map_1024 = map_enh.resize((1024, 544), Image.Resampling.LANCZOS).convert("RGBA")
    mdr = ImageDraw.Draw(map_1024)
    mdr.rectangle([0, 0, 1023, 543], outline=(62, 46, 28, 255), width=3)
    mdr.rectangle([4, 4, 1019, 539], outline=(168, 134, 78, 220), width=1)
    map_out = clamp_song_ming_mineral_hsv(np.asarray(map_1024, dtype=np.uint8))
    rel_map = "project/assets/ui/frames/ui_qinglan_world_map.png"
    Image.fromarray(map_out, mode="RGBA").save(REPO_ROOT / rel_map, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_map,
            "source_path": map_src,
            "category": "ui_frame",
            "creation_method": (
                f"Gemini Imagen (2026-11-29, Song-Ming Qianli Jiangshan pictorial scroll map: {map_src}) + "
                "tools/build_deep_d1_artifact_ui.py mineral LUT & silk-border framing"
            ),
            "license": LIC_D1,
        }
    )

    # `ui_modal_scroll_frame.png`: Silk-mounted aged Xuan-paper scroll panel with carved ebony outer rim
    # Sample authentic warm Xuan paper texture from the calm upper-left sky area of `d1_qinglan_scroll_map_raw.jpg`
    map_np = np.asarray(map_raw, dtype=np.float32)
    xuan_patch = Image.fromarray(np.clip(map_np[38:240, 48:360], 0, 255).astype(np.uint8), mode="RGB").resize(
        (640, 480), Image.Resampling.BICUBIC
    )
    # Soften texture variance so modal ink text has >= 9:1 contrast everywhere
    xp_arr = np.asarray(xuan_patch, dtype=np.float32)
    xp_mean = xp_arr.mean(axis=(0, 1), keepdims=True)
    xp_soft = np.clip((xp_arr - xp_mean) * 0.28 + np.array([220.0, 210.0, 192.0])[None, None, :], 0, 255).astype(np.uint8)
    modal_im = Image.new("RGBA", (640, 480), (0, 0, 0, 0))
    # Outer carved ebony frame
    ebony_outer = Image.fromarray(make_carved_ebony_woodgrain(632, 472, (28, 23, 19)), mode="RGBA")
    eb_mask = Image.new("L", (632, 472), 0)
    ImageDraw.Draw(eb_mask).rounded_rectangle([0, 0, 631, 471], radius=12, fill=252)
    ebony_outer.putalpha(eb_mask)
    modal_im.alpha_composite(ebony_outer, dest=(4, 4))
    # Silk brocade mounting strip (`14..626, 14..466`)
    md_dr = ImageDraw.Draw(modal_im)
    md_dr.rounded_rectangle([12, 12, 627, 467], radius=8, fill=(178, 164, 138, 255), outline=(188, 148, 84, 255), width=2)
    # Inner aged Xuan paper sheet (`22..618, 22..458`)
    xuan_inner = Image.fromarray(xp_soft[22:458, 22:618], mode="RGB").convert("RGBA")
    modal_im.alpha_composite(xuan_inner, dest=(22, 22))
    md_dr = ImageDraw.Draw(modal_im)
    md_dr.rounded_rectangle([4, 4, 635, 475], radius=12, outline=(194, 154, 86, 255), width=2)
    md_dr.rectangle([22, 22, 617, 457], outline=(118, 92, 56, 225), width=2)
    md_dr.rectangle([26, 26, 613, 453], outline=(156, 128, 86, 145), width=1)
    for cx, cy, sx, sy in [(14, 14, 1, 1), (625, 14, -1, 1), (14, 465, 1, -1), (625, 465, -1, -1)]:
        md_dr.line([(cx, cy), (cx + sx * 22, cy)], fill=(218, 176, 102, 245), width=3)
        md_dr.line([(cx, cy), (cx, cy + sy * 22)], fill=(218, 176, 102, 245), width=3)
    modal_out = clamp_song_ming_mineral_hsv(np.asarray(modal_im, dtype=np.uint8))
    rel_modal = "project/assets/ui/frames/ui_modal_scroll_frame.png"
    Image.fromarray(modal_out, mode="RGBA").save(REPO_ROOT / rel_modal, format="PNG", optimize=False)
    updates.append(
        {
            "path": rel_modal,
            "source_path": map_src,
            "category": "ui_frame",
            "creation_method": (
                f"Gemini Imagen ({map_src} Xuan texture) + tools/build_deep_d1_artifact_ui.py silk-mounted "
                "ebony-and-gilt modal scroll frame"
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
    print(f"[build_deep_d1_artifact_ui] Updated {len(entries)} UI assets cleanly (manifest={len(manifest['assets'])}).")


def main() -> int:
    all_updates: list[dict[str, str]] = []
    all_updates.extend(build_all_d1_icons())
    all_updates.extend(build_all_d1_frames_and_maps())
    update_manifest(all_updates)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
