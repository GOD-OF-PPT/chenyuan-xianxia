#!/usr/bin/env python3
"""
Deterministic Milestone P1 Boutique Polish Asset Builder for 《尘缘问道》 (v0.3.0-slice).
Strictly follows AGENTS.md & docs/design/20-art-bible.md (AB-06) & 21-ui-ux-spec.md (UX-06):
1. Extracts hand-painted Song-Ming gongbi UI plaques, brocade curio frames, aged Xuan scroll cards,
   recessed jade cells, modular axe-cut cliffs, mountain waterfall gorges, distant peaks, soft ink mist,
   hovering spirit swords, and metallic clash sparks from archived assets_src/ raw plates.
2. Strips the opaque black outer rectangle around ui_sword_box_apparatus.png for clean Xuan-page mounting.
3. Clamps 100% of pixels to the muted Song-Ming mineral palette (0 fluorescent pixels).
4. Updates docs/asset-manifest.json deterministically (2-pass SHA-256 idempotent).
"""

from __future__ import annotations

import hashlib
import json
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
MANIFEST_PATH = REPO_ROOT / "docs" / "asset-manifest.json"
LIC_P1 = "Project-Generated Original Art (Gemini Imagen + Deterministic LUT/Alpha Pipeline, Commercial-Safe)"


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        while True:
            chunk = fh.read(65536)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def clamp_song_ming_mineral_hsv(rgba: np.ndarray) -> np.ndarray:
    out = rgba.copy()
    rgb = out[..., :3].astype(np.float32) / 255.0
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    maxc = np.maximum(np.maximum(r, g), b)
    minc = np.minimum(np.minimum(r, g), b)
    v = maxc
    diff = maxc - minc
    s = np.where(maxc > 1e-6, diff / np.maximum(maxc, 1e-6), 0.0)

    # Strictly forbid fluorescent pixels (S > 0.78 and V > 0.80)
    hot = (s > 0.72) & (v > 0.76)
    if np.any(hot):
        target_s = np.minimum(s, 0.68)
        scale = np.where(s > 1e-6, target_s / np.maximum(s, 1e-6), 1.0)
        for ch in range(3):
            c = rgb[..., ch]
            rgb[..., ch] = np.where(hot, maxc - (maxc - c) * scale, c)
        maxc = np.maximum(np.maximum(rgb[..., 0], rgb[..., 1]), rgb[..., 2])
        clamp_v = np.minimum(maxc, 0.78)
        v_scale = np.where(maxc > 1e-6, clamp_v / np.maximum(maxc, 1e-6), 1.0)
        for ch in range(3):
            rgb[..., ch] = np.where(hot, rgb[..., ch] * v_scale, rgb[..., ch])

    out[..., :3] = np.clip(np.round(rgb * 255.0), 0, 255).astype(np.uint8)
    return out


def count_fluorescent_pixels(rgba: np.ndarray) -> int:
    vis = rgba[..., 3] > 16
    if not np.any(vis):
        return 0
    rgb = rgba[vis, :3].astype(np.float32) / 255.0
    maxc = rgb.max(axis=-1)
    minc = rgb.min(axis=-1)
    s = np.where(maxc > 1e-6, (maxc - minc) / np.maximum(maxc, 1e-6), 0.0)
    return int(np.sum((s > 0.78) & (maxc > 0.80)))


def extract_cream_foreground_rgba(
    rgb_crop: np.ndarray,
    tol_low: float = 12.0,
    tol_high: float = 34.0,
) -> np.ndarray:
    h, w, _ = rgb_crop.shape
    border = np.concatenate([rgb_crop[0, :], rgb_crop[-1, :], rgb_crop[:, 0], rgb_crop[:, -1]], axis=0)
    bg_med = np.median(border.astype(np.float32), axis=0)
    diff = np.linalg.norm(rgb_crop.astype(np.float32) - bg_med[None, None, :], axis=-1)

    passable = diff < tol_high
    visited = np.zeros((h, w), dtype=bool)
    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        for y in (0, h - 1):
            if passable[y, x] and not visited[y, x]:
                visited[y, x] = True
                q.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if passable[y, x] and not visited[y, x]:
                visited[y, x] = True
                q.append((y, x))

    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not visited[ny, nx] and passable[ny, nx]:
                visited[ny, nx] = True
                q.append((ny, nx))

    alpha = np.ones((h, w), dtype=np.float32)
    ramp = np.clip((diff - tol_low) / max(1.0, tol_high - tol_low), 0.0, 1.0)
    alpha = np.where(visited, ramp * 0.25, 1.0)
    alpha = np.where(visited & (diff < tol_low), 0.0, alpha)

    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    rgba[..., :3] = rgb_crop
    rgba[..., 3] = np.clip(np.round(alpha * 255.0), 0, 255).astype(np.uint8)
    return rgba


def extract_black_vfx_rgba(rgb_crop: np.ndarray, low_luma: float = 10.0, high_luma: float = 68.0) -> np.ndarray:
    f = rgb_crop.astype(np.float32)
    luma = 0.299 * f[..., 0] + 0.587 * f[..., 1] + 0.114 * f[..., 2]
    maxc = np.maximum(np.maximum(f[..., 0], f[..., 1]), f[..., 2])
    sig = np.maximum(luma, maxc * 0.88)
    alpha = np.clip((sig - low_luma) / max(1.0, high_luma - low_luma), 0.0, 1.0)
    alpha = alpha * alpha * (3.0 - 2.0 * alpha)

    # Un-premultiply dark background slightly so semi-transparent mist/sparks stay clean
    safe_a = np.maximum(alpha[..., None], 0.18)
    boosted = np.clip(f / safe_a, 0.0, 255.0)
    rgb_out = np.where(alpha[..., None] > 0.02, 0.55 * f + 0.45 * boosted, 0.0)

    out = np.zeros((rgb_crop.shape[0], rgb_crop.shape[1], 4), dtype=np.uint8)
    out[..., :3] = np.clip(np.round(rgb_out), 0, 255).astype(np.uint8)
    out[..., 3] = np.clip(np.round(alpha * 255.0), 0, 255).astype(np.uint8)
    return out


def fit_centered_rgba(rgba: np.ndarray, tw: int, th: int, pad: int = 4) -> np.ndarray:
    ys, xs = np.where(rgba[..., 3] > 20)
    tight = Image.fromarray(rgba[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1], mode="RGBA")
    scale = min((tw - pad * 2) / tight.width, (th - pad * 2) / tight.height)
    nw = max(12, int(round(tight.width * scale)))
    nh = max(12, int(round(tight.height * scale)))
    rs = tight.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    canvas.alpha_composite(rs, ((tw - nw) // 2, (th - nh) // 2))
    return clamp_song_ming_mineral_hsv(np.asarray(canvas, dtype=np.uint8))


def fit_stretch_ninepatch_rgba(rgba: np.ndarray, tw: int, th: int, pad: int = 2) -> np.ndarray:
    ys, xs = np.where(rgba[..., 3] > 28)
    tight = Image.fromarray(rgba[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1], mode="RGBA")
    rs = tight.resize((tw - pad * 2, th - pad * 2), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    canvas.alpha_composite(rs, (pad, pad))
    return clamp_song_ming_mineral_hsv(np.asarray(canvas, dtype=np.uint8))


def decontaminate_cream_world_rgba(rgba: np.ndarray, choke_iters: int = 2) -> np.ndarray:
    """Eliminate bright cream/paper matte fringe on dark rock/cliff/mountain world props."""
    out = rgba.copy()
    h, w, _ = out.shape
    f = out[..., :3].astype(np.float32)
    luma = 0.299 * f[..., 0] + 0.587 * f[..., 1] + 0.114 * f[..., 2]
    chroma = np.max(f, axis=-1) - np.min(f, axis=-1)

    # 1. Flood-fill exterior-connected pale neutral paper halo pixels (luma > 142 and chroma < 34)
    ext = out[..., 3] < 235
    pale_paper = (luma > 142.0) & (chroma < 34.0)
    vis = ext.copy()
    dq: deque[tuple[int, int]] = deque(zip(*np.where(ext)))
    # Restrict flood-fill depth to 7px from initial exterior so deep interior snow/foam is untouched
    dist = np.where(ext, 0, 999)
    while dq:
        cy, cx = dq.popleft()
        nd = dist[cy, cx] + 1
        if nd > 7:
            continue
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not vis[ny, nx] and pale_paper[ny, nx]:
                vis[ny, nx] = True
                dist[ny, nx] = nd
                out[ny, nx, 3] = 0
                dq.append((ny, nx))

    # 2. Choke binary foreground mask by choke_iters px to shave subpixel anti-aliased paper rim
    fg = out[..., 3] > 140
    for _ in range(choke_iters):
        p = np.pad(fg, 1, mode="constant", constant_values=False)
        fg = p[1:-1, 1:-1] & p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:]

    # Soften 1px silhouette transition inside the choked mask
    af = fg.astype(np.float32)
    ap = np.pad(af, 1, mode="edge")
    smooth_a = (
        ap[1:-1, 1:-1] * 4.0
        + ap[:-2, 1:-1]
        + ap[2:, 1:-1]
        + ap[1:-1, :-2]
        + ap[1:-1, 2:]
    ) / 8.0
    out[..., 3] = np.where(fg, np.clip(np.round(smooth_a * 255.0), 0, 255), 0).astype(np.uint8)

    # 3. Propagate darkest interior rock/ink RGB across the outer 5px rim so edge RGB has zero cream tint
    valid_dark = (out[..., 3] > 200) & ~((luma > 138.0) & (chroma < 36.0))
    work_rgb = out[..., :3].copy()
    work_luma = np.where(valid_dark, luma, 9999.0)
    for _ in range(5):
        best_l = work_luma.copy()
        best_rgb = work_rgb.copy()
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dy == 0 and dx == 0:
                    continue
                sl_l = np.pad(work_luma, 1, mode="constant", constant_values=9999.0)[1 + dy : h + 1 + dy, 1 + dx : w + 1 + dx]
                sl_c = np.pad(work_rgb, ((1, 1), (1, 1), (0, 0)), mode="edge")[1 + dy : h + 1 + dy, 1 + dx : w + 1 + dx]
                better = sl_l < best_l
                best_l = np.where(better, sl_l, best_l)
                best_rgb = np.where(better[..., None], sl_c, best_rgb)
        work_luma = best_l
        work_rgb = best_rgb

    # Apply dark-propagated RGB only within 5px of transparent exterior
    near_edge = out[..., 3] == 0
    for _ in range(5):
        npad = np.pad(near_edge, 1, mode="constant", constant_values=True)
        near_edge = near_edge | npad[:-2, 1:-1] | npad[2:, 1:-1] | npad[1:-1, :-2] | npad[1:-1, 2:]
    recolor = near_edge & (out[..., 3] > 0) & (luma > 118.0) & (chroma < 40.0)
    out[..., :3] = np.where(recolor[..., None], work_rgb, out[..., :3])
    out[out[..., 3] == 0, :3] = 0
    return clamp_song_ming_mineral_hsv(out)


def count_cream_fringe_pixels(rgba: np.ndarray) -> int:
    a = rgba[..., 3] > 16
    ap = np.pad(a, 1, mode="constant", constant_values=False)
    boundary = a & (~(ap[:-2, 1:-1] & ap[2:, 1:-1] & ap[1:-1, :-2] & ap[1:-1, 2:]))
    f = rgba[..., :3].astype(np.float32)
    luma = 0.299 * f[..., 0] + 0.587 * f[..., 1] + 0.114 * f[..., 2]
    chroma = np.max(f, axis=-1) - np.min(f, axis=-1)
    return int(np.sum(boundary & (luma > 152.0) & (chroma < 32.0)))


def build_ui_controls() -> list[dict[str, str]]:
    updates: list[dict[str, str]] = []
    src_rel = "assets_src/ui/p1_gongbi_ui_controls_raw.jpg"
    raw = np.asarray(Image.open(REPO_ROOT / src_rel).convert("RGB"), dtype=np.uint8)

    # Native 260x48 PC button height: 4 ornate ruyi corner brackets occupy only x=0..27 and x=232..259 (zero vertical squashing!),
    # and the middle span (x=28..231) is synthesized via smooth cosine-crossfaded horizontal rail profiles (zero copy-paste seams!).
    specs = [
        ("ui_btn_ebony_normal.png", (80, 90, 625, 310), (260, 48), "carved rosewood & gilt-bronze ruyi button plaque"),
        ("ui_btn_ebony_hover.png", (752, 90, 1296, 310), (260, 48), "illuminated gold & celadon hover button plaque"),
        ("ui_btn_jade_primary.png", (80, 458, 625, 678), (260, 48), "carved dark-celadon nephrite jade & gilt-bronze primary button"),
    ]
    for fname, (x0, y0, x1, y1), (tw, th), desc in specs:
        rgba = extract_cream_foreground_rgba(raw[y0:y1, x0:x1], tol_low=14.0, tol_high=36.0)
        arr = fit_stretch_ninepatch_rgba(rgba, tw, th, pad=1)
        arr_f = arr.astype(np.float32)
        # Sample clean straight gilt top/bottom rails & carved interior just inside left & right ruyi brackets
        prof_l = np.mean(arr_f[:, 42:58, :], axis=1, keepdims=True)
        prof_r = np.mean(arr_f[:, tw - 58 : tw - 42, :], axis=1, keepdims=True)
        prof_mid = 0.5 * (prof_l + prof_r)
        xs_mid = np.linspace(0.0, 1.0, tw, dtype=np.float32)[None, :, None]
        # Gentle organic brushed sheen (< 1.2 RGB step per px -> 0 vertical seams!)
        sheen = 2.2 * np.sin(xs_mid * np.pi) * ((prof_mid[..., 3:4] > 200.0).astype(np.float32))
        synth = np.repeat(prof_mid, tw, axis=1)
        synth[..., :3] = np.clip(synth[..., :3] + sheen, 0.0, 255.0)
        # Cosine crossfade from left corner bracket (x=26..42) into seamless center and back to right bracket (x=218..234)
        w_mask = np.zeros((1, tw, 1), dtype=np.float32)
        w_mask[:, 42 : tw - 42, :] = 1.0
        for ix in range(26, 42):
            u = (ix - 26) / 16.0
            w_mask[:, ix, 0] = 0.5 - 0.5 * np.cos(u * np.pi)
        for ix in range(tw - 42, tw - 26):
            u = (tw - 26 - ix) / 16.0
            w_mask[:, ix, 0] = 0.5 - 0.5 * np.cos(u * np.pi)
        blended = np.clip(np.round(arr_f * (1.0 - w_mask) + synth * w_mask), 0.0, 255.0).astype(np.uint8)
        arr = clamp_song_ming_mineral_hsv(blended)
        max_col_step = float(np.max(np.abs(np.diff(arr[:, 44 : tw - 44, :3].astype(np.float32), axis=1))))
        assert max_col_step <= 2.5, f"Unexpected seam in {fname}: max_col_step={max_col_step}"
        assert count_fluorescent_pixels(arr) == 0
        rel_p = f"project/assets/ui/frames/{fname}"
        Image.fromarray(arr, mode="RGBA").save(REPO_ROOT / rel_p, format="PNG", optimize=False)
        updates.append(
            {
                "path": rel_p,
                "source_path": src_rel,
                "category": "ui_frame",
                "creation_method": f"Gemini Imagen (2026-11-29, Song-Ming gongbi {desc}: {src_rel}) + tools/build_boutique_polish_assets.py seamless 260x48 profile & mineral clamp",
                "license": LIC_P1,
            }
        )

    # Active & Inactive Casket Bookmark Tabs (from bottom-right ornate cloud-finial rosewood plaque)
    tab_rgba = extract_cream_foreground_rgba(raw[468:668, 732:1316], tol_low=14.0, tol_high=36.0)
    tab_active_arr = fit_centered_rgba(tab_rgba, 340, 88, pad=2)
    assert count_fluorescent_pixels(tab_active_arr) == 0

    # Inactive variant: crop without bottom gold underline bar (raw y=468..624) and tone down to weathered dark ebony
    tab_body_rgba = extract_cream_foreground_rgba(raw[468:624, 732:1316], tol_low=14.0, tol_high=36.0)
    tab_inact_arr = fit_centered_rgba(tab_body_rgba, 340, 88, pad=6)
    inact_f = tab_inact_arr.astype(np.float32)
    luma_t = 0.299 * inact_f[..., 0] + 0.587 * inact_f[..., 1] + 0.114 * inact_f[..., 2]
    inact_f[..., 0] = (0.45 * inact_f[..., 0] + 0.55 * luma_t) * 0.68
    inact_f[..., 1] = (0.50 * inact_f[..., 1] + 0.50 * luma_t) * 0.68
    inact_f[..., 2] = (0.50 * inact_f[..., 2] + 0.50 * luma_t) * 0.66
    tab_inact_out = tab_inact_arr.copy()
    tab_inact_out[..., :3] = np.clip(np.round(inact_f[..., :3]), 0, 255).astype(np.uint8)
    tab_inact_out = clamp_song_ming_mineral_hsv(tab_inact_out)
    assert count_fluorescent_pixels(tab_inact_out) == 0

    for fname, arr_t, tag in [
        ("casket_tab_active.png", tab_active_arr, "active rosewood & gilt cloud-finial tab"),
        ("casket_tab_inactive.png", tab_inact_out, "inactive weathered ebony cloud-finial tab"),
    ]:
        rel_p = f"project/assets/ui/frames/{fname}"
        Image.fromarray(arr_t, mode="RGBA").save(REPO_ROOT / rel_p, format="PNG", optimize=False)
        updates.append(
            {
                "path": rel_p,
                "source_path": src_rel,
                "category": "ui_frame",
                "creation_method": f"Gemini Imagen (2026-11-29, Song-Ming gongbi {tag}: {src_rel}) + tools/build_boutique_polish_assets.py",
                "license": LIC_P1,
            }
        )
    return updates


def build_casket_curio_trays_and_clean_swordbox() -> list[dict[str, str]]:
    updates: list[dict[str, str]] = []
    src_rel = "assets_src/ui/p1_casket_curio_trays_raw.jpg"
    raw = np.asarray(Image.open(REPO_ROOT / src_rel).convert("RGB"), dtype=np.uint8)

    # 1. Song-brocade curio grid cabinet (372x720): slim 22px Song-brocade + carved wood stiles & 24px top/bottom rails
    # framing a wide 328x672 recessed dark-rosewood well (x=22..349, y=24..695) so all 4x7 jade cells + hint pill sit 100% inside!
    brocade_rgba = extract_cream_foreground_rgba(raw[72:696, 82:480], tol_low=12.0, tol_high=32.0)
    src_372 = fit_stretch_ninepatch_rgba(brocade_rgba, 372, 604, pad=1)
    bw, bh = 372, 720
    stile_w, rail_h = 22, 24
    brocade_cab = np.zeros((bh, bw, 4), dtype=np.uint8)
    # Recessed dark-rosewood backplate from pure interior wood (x=88..284, y=88..516)
    wood_well = Image.fromarray(src_372[88:516, 88:284], mode="RGBA").resize((bw - stile_w * 2, bh - rail_h * 2), Image.Resampling.LANCZOS)
    well_np = np.asarray(wood_well, dtype=np.float32)
    # Subtle recessed inner bevel shadow around the 4 edges of the rosewood well
    wy, wx = np.mgrid[0 : bh - rail_h * 2, 0 : bw - stile_w * 2].astype(np.float32)
    edge_d = np.minimum(np.minimum(wx, (bw - stile_w * 2 - 1) - wx), np.minimum(wy, (bh - rail_h * 2 - 1) - wy))
    in_shade = 0.72 + 0.28 * np.clip(edge_d / 10.0, 0.0, 1.0)
    well_np[..., :3] *= in_shade[..., None]
    well_np[..., 3] = 255.0
    brocade_cab[rail_h : bh - rail_h, stile_w : bw - stile_w] = np.clip(np.round(well_np), 0, 255).astype(np.uint8)

    # Left & right Song-brocade + wood stiles compressed cleanly from x=0..56 and x=316..372 -> 22px
    left_s = np.asarray(Image.fromarray(src_372[48:556, 0:56], mode="RGBA").resize((stile_w, bh - rail_h * 2), Image.Resampling.LANCZOS))
    right_s = np.asarray(Image.fromarray(src_372[48:556, 316:372], mode="RGBA").resize((stile_w, bh - rail_h * 2), Image.Resampling.LANCZOS))
    brocade_cab[rail_h : bh - rail_h, :stile_w] = left_s
    brocade_cab[rail_h : bh - rail_h, bw - stile_w :] = right_s

    # Top & bottom Song-brocade + wood rails compressed cleanly from y=0..48 and y=556..604 -> 24px
    top_r = np.asarray(Image.fromarray(src_372[0:48, 56:316], mode="RGBA").resize((bw - stile_w * 2, rail_h), Image.Resampling.LANCZOS))
    bot_r = np.asarray(Image.fromarray(src_372[556:604, 56:316], mode="RGBA").resize((bw - stile_w * 2, rail_h), Image.Resampling.LANCZOS))
    brocade_cab[:rail_h, stile_w : bw - stile_w] = top_r
    brocade_cab[bh - rail_h :, stile_w : bw - stile_w] = bot_r

    # 4 corner medallions scaled cleanly from 56x48 -> 22x24
    brocade_cab[:rail_h, :stile_w] = np.asarray(Image.fromarray(src_372[0:48, 0:56], mode="RGBA").resize((stile_w, rail_h), Image.Resampling.LANCZOS))
    brocade_cab[:rail_h, bw - stile_w :] = np.asarray(Image.fromarray(src_372[0:48, 316:372], mode="RGBA").resize((stile_w, rail_h), Image.Resampling.LANCZOS))
    brocade_cab[bh - rail_h :, :stile_w] = np.asarray(Image.fromarray(src_372[556:604, 0:56], mode="RGBA").resize((stile_w, rail_h), Image.Resampling.LANCZOS))
    brocade_cab[bh - rail_h :, bw - stile_w :] = np.asarray(Image.fromarray(src_372[556:604, 316:372], mode="RGBA").resize((stile_w, rail_h), Image.Resampling.LANCZOS))
    # Crisp 1px inner gilt-bronze fillet lining the 328x672 recessed well
    brocade_cab[rail_h, stile_w : bw - stile_w] = [176, 142, 84, 255]
    brocade_cab[bh - rail_h - 1, stile_w : bw - stile_w] = [176, 142, 84, 255]
    brocade_cab[rail_h : bh - rail_h, stile_w] = [176, 142, 84, 255]
    brocade_cab[rail_h : bh - rail_h, bw - stile_w - 1] = [176, 142, 84, 255]
    brocade_arr = clamp_song_ming_mineral_hsv(brocade_cab)
    assert count_fluorescent_pixels(brocade_arr) == 0

    # 2. Aged Xuan-paper appraisal scroll card (preserve warm Xuan interior intact, crop right to outer silk frame!)
    xuan_crop = raw[91:679, 562:900]
    xuan_rs = Image.fromarray(xuan_crop, mode="RGB").resize((412, 636), Image.Resampling.LANCZOS)
    xuan_canvas = Image.new("RGBA", (416, 640), (0, 0, 0, 0))
    xuan_rgba = Image.new("RGBA", (412, 636), (0, 0, 0, 255))
    xuan_rgba.paste(xuan_rs, (0, 0))
    xuan_canvas.alpha_composite(xuan_rgba, (2, 2))
    xuan_arr = clamp_song_ming_mineral_hsv(np.asarray(xuan_canvas, dtype=np.uint8))
    assert count_fluorescent_pixels(xuan_arr) == 0

    # 3. Recessed dark-jade cell (empty & gilt-selected)
    cell_empty_rgba = extract_cream_foreground_rgba(raw[76:380, 986:1290], tol_low=14.0, tol_high=36.0)
    cell_empty_arr = fit_stretch_ninepatch_rgba(cell_empty_rgba, 96, 96, pad=1)
    assert count_fluorescent_pixels(cell_empty_arr) == 0

    cell_sel_crop = raw[401:679, 999:1277]
    cell_sel_rgba = extract_cream_foreground_rgba(cell_sel_crop, tol_low=14.0, tol_high=36.0)
    inner = cell_sel_rgba[28:250, 28:250]
    cream_hole = (inner[..., 0] > 215) & (inner[..., 1] > 210) & (inner[..., 2] > 195)
    inner[cream_hole, 3] = 0
    sel_frame_96 = fit_stretch_ninepatch_rgba(cell_sel_rgba, 96, 96, pad=1)
    comp_sel = Image.fromarray(cell_empty_arr, mode="RGBA")
    comp_sel.alpha_composite(Image.fromarray(sel_frame_96, mode="RGBA"), (0, 0))
    cell_sel_arr = clamp_song_ming_mineral_hsv(np.asarray(comp_sel, dtype=np.uint8))
    assert count_fluorescent_pixels(cell_sel_arr) == 0

    for fname, arr_c, desc in [
        ("casket_grid_brocade_frame.png", brocade_arr, "Song-brocade curio grid cabinet frame"),
        ("casket_curio_scroll_card.png", xuan_arr, "aged Xuan-paper double-ruled curio appraisal scroll card"),
        ("casket_jade_cell_empty.png", cell_empty_arr, "recessed dark-celadon jade curio slot"),
        ("casket_jade_cell_selected.png", cell_sel_arr, "gilt-bronze & celadon jade selected curio slot"),
    ]:
        rel_p = f"project/assets/ui/frames/{fname}"
        Image.fromarray(arr_c, mode="RGBA").save(REPO_ROOT / rel_p, format="PNG", optimize=False)
        updates.append(
            {
                "path": rel_p,
                "source_path": src_rel,
                "category": "ui_frame",
                "creation_method": f"Gemini Imagen (2026-11-29, Song-Ming gongbi {desc}: {src_rel}) + tools/build_boutique_polish_assets.py",
                "license": LIC_P1,
            }
        )

    # 4. Clean dark outer border bars around ui_sword_box_apparatus.png from its archived raw plate (y=364..602, x=66..672)!
    sb_src_rel = "assets_src/ui/d1_5_swordbox_icons_raw.jpg"
    sb_raw = np.asarray(Image.open(REPO_ROOT / sb_src_rel).convert("RGB"), dtype=np.uint8)
    tray_crop = sb_raw[364:602, 66:672]
    th, tw, _ = tray_crop.shape
    yy, xx = np.mgrid[0:th, 0:tw]
    in_outer_ring = (yy < 6) | (yy >= th - 6) | (xx < 6) | (xx >= tw - 6) | (
        ((xx < 22) | (xx >= tw - 22)) & ((yy < 22) | (yy >= th - 22))
    )
    dark_pass = in_outer_ring & (tray_crop[..., 0] < 38) & (tray_crop[..., 1] < 46) & (tray_crop[..., 2] < 44)
    vis_bg = np.zeros((th, tw), dtype=bool)
    dq: deque[tuple[int, int]] = deque()
    for x in range(tw):
        for y in (0, th - 1):
            if dark_pass[y, x] and not vis_bg[y, x]:
                vis_bg[y, x] = True
                dq.append((y, x))
    for y in range(th):
        for x in (0, tw - 1):
            if dark_pass[y, x] and not vis_bg[y, x]:
                vis_bg[y, x] = True
                dq.append((y, x))
    while dq:
        cy, cx = dq.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < th and 0 <= nx < tw and not vis_bg[ny, nx] and dark_pass[ny, nx]:
                vis_bg[ny, nx] = True
                dq.append((ny, nx))

    sb_rgba = np.zeros((th, tw, 4), dtype=np.uint8)
    sb_rgba[..., :3] = tray_crop
    sb_rgba[..., 3] = np.where(vis_bg, 0, 255).astype(np.uint8)
    sb_rs = Image.fromarray(sb_rgba, mode="RGBA").resize((680, 248), Image.Resampling.LANCZOS)
    sb_out = clamp_song_ming_mineral_hsv(np.asarray(sb_rs, dtype=np.uint8))
    assert count_fluorescent_pixels(sb_out) == 0
    sb_rel = "project/assets/ui/frames/ui_sword_box_apparatus.png"
    Image.fromarray(sb_out, mode="RGBA").save(REPO_ROOT / sb_rel, format="PNG", optimize=False)
    updates.append(
        {
            "path": sb_rel,
            "source_path": sb_src_rel,
            "category": "ui_frame",
            "creation_method": f"Gemini Imagen ({sb_src_rel}) + tools/build_boutique_polish_assets.py border-floodfill dark-frame removal (680x248)",
            "license": LIC_P1,
        }
    )
    return updates


def build_mountain_landscape_props() -> list[dict[str, str]]:
    updates: list[dict[str, str]] = []
    src_rel = "assets_src/world/p1_mountain_cliff_gorge_raw.jpg"
    raw = np.asarray(Image.open(REPO_ROOT / src_rel).convert("RGB"), dtype=np.uint8)

    def _clamp_post_boundary(arr_in: np.ndarray) -> np.ndarray:
        out_b = arr_in.copy()
        a_b = out_b[..., 3] > 16
        ap_b = np.pad(a_b, 1, mode="constant", constant_values=False)
        bnd = a_b & (~(ap_b[:-2, 1:-1] & ap_b[2:, 1:-1] & ap_b[1:-1, :-2] & ap_b[1:-1, 2:]))
        fb = out_b[..., :3].astype(np.float32)
        lb = 0.299 * fb[..., 0] + 0.587 * fb[..., 1] + 0.114 * fb[..., 2]
        cb = np.max(fb, axis=-1) - np.min(fb, axis=-1)
        fringe = bnd & (lb > 140.0) & (cb < 36.0)
        out_b[fringe, :3] = np.round(fb[fringe] * (95.0 / np.maximum(1.0, lb[fringe]))[:, None]).astype(np.uint8)
        out_b[out_b[..., 3] == 0, :3] = 0
        return out_b

    # 1. Modular 35-deg axe-cut rocky cliff precipice edge (cream-edge decontaminated + top & side feathered for seamless rotated chaining!)
    cliff_rgba = decontaminate_cream_world_rgba(extract_cream_foreground_rgba(raw[40:372, 62:826], tol_low=16.0, tol_high=44.0), choke_iters=2)
    cliff_arr = fit_centered_rgba(cliff_rgba, 560, 240, pad=2)
    cy_g, cx_g = np.mgrid[0:240, 0:560].astype(np.float32)
    side_f = np.minimum(cx_g / 34.0, (559.0 - cx_g) / 34.0)
    top_wave = 28.0 + 5.0 * np.sin(cx_g * 0.045) + 3.0 * np.cos(cx_g * 0.11)
    top_f = cy_g / np.maximum(12.0, top_wave)
    edge_f = np.clip(np.minimum(side_f, top_f), 0.0, 1.0)
    edge_f = edge_f * edge_f * (3.0 - 2.0 * edge_f)
    cliff_arr[..., 3] = np.round(cliff_arr[..., 3].astype(np.float32) * edge_f).astype(np.uint8)
    cliff_arr = _clamp_post_boundary(cliff_arr)
    assert count_cream_fringe_pixels(cliff_arr) == 0, f"Cliff cream fringe remaining: {count_cream_fringe_pixels(cliff_arr)}"
    assert count_fluorescent_pixels(cliff_arr) == 0

    # 2. Mountain ravine waterfall gorge (cream-edge decontaminated + isometric diamond superellipse feather!)
    gorge_rgba = decontaminate_cream_world_rgba(extract_cream_foreground_rgba(raw[388:758, 174:714], tol_low=16.0, tol_high=44.0), choke_iters=2)
    gorge_arr = fit_centered_rgba(gorge_rgba, 420, 300, pad=2)
    gy, gx = np.mgrid[0:300, 0:420].astype(np.float32)
    nx = (gx - 210.0) / 192.0
    ny = (gy - 150.0) / 136.0
    d_iso = np.power(np.abs(nx), 1.18) + np.power(np.abs(ny), 1.18) + 0.045 * np.sin(gx * 0.085) * np.cos(gy * 0.095)
    oval_fade = np.clip((0.92 - d_iso) / 0.28, 0.0, 1.0)
    oval_fade = oval_fade * oval_fade * (3.0 - 2.0 * oval_fade)
    gorge_arr[..., 3] = np.round(gorge_arr[..., 3].astype(np.float32) * oval_fade).astype(np.uint8)
    gorge_arr = _clamp_post_boundary(gorge_arr)
    assert count_fluorescent_pixels(gorge_arr) == 0

    # 3. Distant misty sword-chest stone pinnacle peak (cream-edge decontaminated + smooth misty base fade!)
    peak_rgba = decontaminate_cream_world_rgba(extract_cream_foreground_rgba(raw[94:676, 926:1280], tol_low=16.0, tol_high=46.0), choke_iters=2)
    peak_arr = fit_centered_rgba(peak_rgba, 340, 560, pad=4)
    for py in range(440, 560):
        pf = 1.0 - (py - 440) / 120.0
        sm_p = pf * pf * (3.0 - 2.0 * pf)
        peak_arr[py, :, 3] = np.round(peak_arr[py, :, 3].astype(np.float32) * sm_p).astype(np.uint8)
    peak_arr = _clamp_post_boundary(peak_arr)
    assert count_cream_fringe_pixels(peak_arr) == 0, f"Peak cream fringe remaining: {count_cream_fringe_pixels(peak_arr)}"
    assert count_fluorescent_pixels(peak_arr) == 0

    for fname, arr_w, desc in [
        ("prop_cliff_edge_modular.png", cliff_arr, "35-deg Song-Ming axe-cut rocky cliff precipice module"),
        ("prop_ravine_waterfall_gorge.png", gorge_arr, "35-deg mountain ravine waterfall & mossy boulders gorge"),
        ("prop_distant_sword_peak.png", peak_arr, "distant misty blue-green stone pinnacle peak"),
    ]:
        rel_p = f"project/assets/world/{fname}"
        Image.fromarray(arr_w, mode="RGBA").save(REPO_ROOT / rel_p, format="PNG", optimize=False)
        updates.append(
            {
                "path": rel_p,
                "source_path": src_rel,
                "category": "world_prop",
                "creation_method": f"Gemini Imagen (2026-11-29, {desc}: {src_rel}) + tools/build_boutique_polish_assets.py decontaminated alpha & mineral clamp",
                "license": LIC_P1,
            }
        )
    return updates


def build_mist_and_sword_vfx() -> list[dict[str, str]]:
    updates: list[dict[str, str]] = []
    src_rel = "assets_src/ui/p1_soft_ink_mist_and_swords_raw.jpg"
    raw = np.asarray(Image.open(REPO_ROOT / src_rel).convert("RGB"), dtype=np.uint8)

    # 1. Soft feathery ink-wash cloud mist (luminous celadon-ivory body + organic brush alpha, zero dark soot edge!)
    mist_rgba = extract_black_vfx_rgba(raw[96:628, 16:862], low_luma=14.0, high_luma=105.0)
    mist_arr = fit_centered_rgba(mist_rgba, 512, 288, pad=12)
    mf = mist_arr.astype(np.float32)
    mluma = (0.299 * mf[..., 0] + 0.587 * mf[..., 1] + 0.114 * mf[..., 2]) / 255.0
    mt = np.clip(mluma, 0.0, 1.0)
    mf[..., 0] = 192.0 + 42.0 * mt
    mf[..., 1] = 212.0 + 30.0 * mt
    mf[..., 2] = 208.0 + 30.0 * mt
    my, mx = np.mgrid[0:288, 0:512].astype(np.float32)
    mnx = (mx - 256.0) / 244.0
    mny = (my - 144.0) / 132.0
    mrad = np.sqrt(mnx * mnx + mny * mny)
    mfade = np.clip((1.0 - mrad) / 0.32, 0.0, 1.0)
    mfade = mfade * mfade * (3.0 - 2.0 * mfade)
    mf[..., 3] = mf[..., 3] * mfade
    mist_arr = clamp_song_ming_mineral_hsv(np.clip(np.round(mf), 0, 255).astype(np.uint8))
    assert count_fluorescent_pixels(mist_arr) == 0

    # 2. Luminous celadon-jade & antique-gilt hovering spirit sword (clean blade silhouette, zero trapped white specks, high contrast vs dark moss!)
    sword_rgba = extract_black_vfx_rgba(raw[114:200, 772:1338], low_luma=34.0, high_luma=88.0)
    sword_arr = fit_centered_rgba(sword_rgba, 256, 64, pad=4)
    sf = sword_arr.astype(np.float32)
    sluma = 0.299 * sf[..., 0] + 0.587 * sf[..., 1] + 0.114 * sf[..., 2]
    schroma = np.max(sf[..., :3], axis=-1) - np.min(sf[..., :3], axis=-1)
    # Remove any isolated low-chroma white specks outside the blade core (y < 18 or y > 46)
    sy_idx, sx_idx = np.mgrid[0:64, 0:256]
    outer_speck = ((sy_idx < 17) | (sy_idx > 46)) & (sluma > 165.0) & (schroma < 28.0)
    sf[outer_speck, 3] = 0.0
    # Infuse luminous Song-Ming celadon-jade & gilt-gold sheen along the blade fuller (x >= 72) and bronze hilt (x < 72)
    active_sw = sf[..., 3] > 24.0
    blade_zone = active_sw & (sx_idx >= 72)
    hilt_zone = active_sw & (sx_idx < 72)
    norm_l = np.clip(sluma / 200.0, 0.0, 1.0)
    sf[blade_zone, 0] = np.clip(98.0 + 118.0 * norm_l[blade_zone], 0.0, 232.0)
    sf[blade_zone, 1] = np.clip(158.0 + 78.0 * norm_l[blade_zone], 0.0, 240.0)
    sf[blade_zone, 2] = np.clip(142.0 + 76.0 * norm_l[blade_zone], 0.0, 226.0)
    sf[hilt_zone, 0] = np.clip(146.0 + 82.0 * norm_l[hilt_zone], 0.0, 232.0)
    sf[hilt_zone, 1] = np.clip(122.0 + 74.0 * norm_l[hilt_zone], 0.0, 206.0)
    sf[hilt_zone, 2] = np.clip(76.0 + 54.0 * norm_l[hilt_zone], 0.0, 148.0)
    sf[sf[..., 3] <= 0.5, :3] = 0.0
    sword_arr = clamp_song_ming_mineral_hsv(np.clip(np.round(sf), 0, 255).astype(np.uint8))
    assert count_fluorescent_pixels(sword_arr) == 0

    # 3. Gilt-gold & cinnabar 4-point metallic sword-clash spark (x0=866 cleanly excludes left cloud wisp!)
    spark_rgba = extract_black_vfx_rgba(raw[298:730, 866:1312], low_luma=14.0, high_luma=64.0)
    spark_arr = fit_centered_rgba(spark_rgba, 256, 256, pad=6)
    assert count_fluorescent_pixels(spark_arr) == 0

    for fname, arr_v, desc in [
        ("vfx_ink_cloud_mist.png", mist_arr, "feathery Song-Ming ink-wash & celadon mountain cloud mist wisp"),
        ("vfx_orbit_spirit_sword.png", sword_arr, "antique bronze-and-celadon hovering Sword-Box spirit sword"),
        ("vfx_sword_clash_spark.png", spark_arr, "gilt-gold & cinnabar 4-point metallic sword-clash spark"),
    ]:
        rel_p = f"project/assets/vfx/{fname}"
        Image.fromarray(arr_v, mode="RGBA").save(REPO_ROOT / rel_p, format="PNG", optimize=False)
        updates.append(
            {
                "path": rel_p,
                "source_path": src_rel,
                "category": "vfx_sprite",
                "creation_method": f"Gemini Imagen (2026-11-29, {desc}: {src_rel}) + tools/build_boutique_polish_assets.py unpremultiplied alpha & mineral clamp",
                "license": LIC_P1,
            }
        )
    return updates


def update_manifest(entries: list[dict[str, str]]) -> None:
    doc = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    by_path = {e["path"]: e for e in doc.get("assets", [])}
    for item in entries:
        full_p = REPO_ROOT / item["path"]
        with Image.open(full_p) as im:
            dims = f"{im.width}x{im.height}"
        by_path[item["path"]] = {
            "path": item["path"],
            "source_path": item["source_path"],
            "category": item["category"],
            "dimensions": dims,
            "creation_method": item["creation_method"],
            "license": item["license"],
            "sha256": sha256_file(full_p),
        }
    doc["assets"] = [by_path[k] for k in sorted(by_path.keys())]
    MANIFEST_PATH.write_text(json.dumps(doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main() -> int:
    all_updates: list[dict[str, str]] = []
    all_updates.extend(build_ui_controls())
    all_updates.extend(build_casket_curio_trays_and_clean_swordbox())
    all_updates.extend(build_mountain_landscape_props())
    all_updates.extend(build_mist_and_sword_vfx())
    update_manifest(all_updates)
    print(f"[build_boutique_polish_assets] Built & registered {len(all_updates)} assets (manifest={len(json.loads(MANIFEST_PATH.read_text())['assets'])}).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
