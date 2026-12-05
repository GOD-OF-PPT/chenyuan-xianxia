#!/usr/bin/env python3
"""
High-Definition Offline Multi-Channel Texture Baker for Unit #1 Benchmark: 主角【顾长青】 (AB-12 / TA-07).

Generates 4 production textures into project/assets/models_3d/ and registers SHA-256 + provenance in
assets_src/models_3d/ and docs/asset-manifest.json:
1. tex_gu_garment_albedo_ao.png  (2048x2048 RGBA: 5-zone slub-silk/cloud-fret/herringbone/calfskin/hair-strand albedo & stitch/cavity AO)
2. tex_gu_garment_norm_rough.png (2048x2048 RGBA: RG = tangent-space normal; B = signed roughness offset; A = 255)
3. tex_gu_face_iris_albedo.png   (1024x1024 RGBA, 2x supersampled: anatomical facial complexion, vector baby-hairs & feathered sword-brows, double-eyelid crease, nose/alar planes, Cupid's-bow lips & high-def radial gongbi iris)
4. tex_gu_face_norm_rough.png    (1024x1024 RGBA, 2x supersampled: tangent-space skin micro-pores, brow hair relief, eyelid/alar/lip-crevice & vertical lip-line normals + roughness map)
"""
from __future__ import annotations

import hashlib
import json
import math
import os
from datetime import date

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT_DIR = os.path.join(REPO_ROOT, "project", "assets", "models_3d")
SRC_DIR = os.path.join(REPO_ROOT, "assets_src", "models_3d")
MANIFEST_PATH = os.path.join(REPO_ROOT, "docs", "asset-manifest.json")


def sha256_file(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        while True:
            chunk = fh.read(65536)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def _tileable_fbm(h: int, w: int, freq_y: int, freq_x: int, octaves: int = 4, seed: int = 42) -> np.ndarray:
    """Generate seamlessly tileable 2D FBM noise in [-1, 1]."""
    rng = np.random.default_rng(seed)
    acc = np.zeros((h, w), dtype=np.float32)
    amp = 1.0
    amp_sum = 0.0
    fy, fx = max(1, freq_y), max(1, freq_x)
    ys = np.linspace(0.0, 1.0, h, endpoint=False, dtype=np.float32)
    xs = np.linspace(0.0, 1.0, w, endpoint=False, dtype=np.float32)

    for _ in range(octaves):
        grid = rng.standard_normal((fy, fx)).astype(np.float32)
        gy = ys * fy
        gx = xs * fx
        iy0 = np.floor(gy).astype(np.int32) % fy
        ix0 = np.floor(gx).astype(np.int32) % fx
        iy1 = (iy0 + 1) % fy
        ix1 = (ix0 + 1) % fx
        ty = (gy - np.floor(gy)).astype(np.float32)
        tx = (gx - np.floor(gx)).astype(np.float32)
        sy = ty * ty * (3.0 - 2.0 * ty)
        sx = tx * tx * (3.0 - 2.0 * tx)

        c00 = grid[np.ix_(iy0, ix0)]
        c10 = grid[np.ix_(iy0, ix1)]
        c01 = grid[np.ix_(iy1, ix0)]
        c11 = grid[np.ix_(iy1, ix1)]
        top = c00 * (1.0 - sx[None, :]) + c10 * sx[None, :]
        bot = c01 * (1.0 - sx[None, :]) + c11 * sx[None, :]
        val = top * (1.0 - sy[:, None]) + bot * sy[:, None]
        acc += val * amp
        amp_sum += amp
        amp *= 0.52
        fy = min(h // 2, fy * 2)
        fx = min(w // 2, fx * 2)

    acc /= max(1e-5, amp_sum)
    mx = np.max(np.abs(acc))
    return acc / max(1e-5, mx)


def _render_vector_trim_band(width: int, height: int) -> tuple[np.ndarray, np.ndarray]:
    """
    Vector Song-Ming woven collar/cuff/baldric brocade trim band:
    - Rolled piping lips + recessed seam channels
    - Discrete double-needle lockstitches with pinhole AO
    - Woven tone-on-tone ruyi cloud-fret (回云暗锦纹)
    """
    W, H = width, height
    im_emboss = Image.new("L", (W, H), 128)
    draw = ImageDraw.Draw(im_emboss)

    y_top_groove = int(H * 0.14)
    y_bot_groove = int(H * 0.86)
    draw.line([(0, y_top_groove), (W, y_top_groove)], fill=34, width=max(3, H // 90))
    draw.line([(0, y_bot_groove), (W, y_bot_groove)], fill=34, width=max(3, H // 90))
    draw.line([(0, y_top_groove - 6), (W, y_top_groove - 6)], fill=198, width=max(3, H // 95))
    draw.line([(0, y_bot_groove + 6), (W, y_bot_groove + 6)], fill=198, width=max(3, H // 95))

    im_stitch = Image.new("L", (W, H), 0)
    ds = ImageDraw.Draw(im_stitch)
    num_stitches = 96
    step_x = W / num_stitches
    for i in range(num_stitches):
        x0 = i * step_x + step_x * 0.16
        x1 = i * step_x + step_x * 0.78
        for y_st in (int(H * 0.205), int(H * 0.795)):
            ds.rounded_rectangle([x0, y_st - 2, x1, y_st + 2], radius=2, fill=242)
            draw.rounded_rectangle([x0, y_st - 2, x1, y_st + 2], radius=2, fill=224)
            draw.ellipse([x0 - 2, y_st - 2, x0 + 2, y_st + 2], fill=54)
            draw.ellipse([x1 - 2, y_st - 2, x1 + 2, y_st + 2], fill=54)

    repeats = 20
    cell_w = W / repeats
    cy = H * 0.50
    hh = H * 0.21
    lw = max(3, H // 80)
    for r in range(repeats):
        bx = r * cell_w
        pts_outer = [
            (bx + cell_w * 0.06, cy + hh * 0.78),
            (bx + cell_w * 0.06, cy - hh * 0.78),
            (bx + cell_w * 0.46, cy - hh * 0.78),
            (bx + cell_w * 0.46, cy + hh * 0.24),
            (bx + cell_w * 0.22, cy + hh * 0.24),
            (bx + cell_w * 0.22, cy - hh * 0.30),
            (bx + cell_w * 0.34, cy - hh * 0.30),
        ]
        pts_inner = [
            (bx + cell_w * 0.54, cy - hh * 0.78),
            (bx + cell_w * 0.94, cy - hh * 0.78),
            (bx + cell_w * 0.94, cy + hh * 0.78),
            (bx + cell_w * 0.54, cy + hh * 0.78),
            (bx + cell_w * 0.54, cy - hh * 0.24),
            (bx + cell_w * 0.78, cy - hh * 0.24),
            (bx + cell_w * 0.78, cy + hh * 0.30),
            (bx + cell_w * 0.66, cy + hh * 0.30),
        ]
        draw.line(pts_outer, fill=174, width=lw, joint="curve")
        draw.line(pts_inner, fill=174, width=lw, joint="curve")
        draw.line([(bx, cy + hh * 0.78), (bx + cell_w * 0.07, cy + hh * 0.78)], fill=158, width=lw)

    im_emboss = im_emboss.filter(ImageFilter.GaussianBlur(radius=0.85))
    im_stitch = im_stitch.filter(ImageFilter.GaussianBlur(radius=0.45))
    emb = (np.asarray(im_emboss, dtype=np.float32) - 128.0) / 127.0
    stm = np.asarray(im_stitch, dtype=np.float32) / 255.0
    return emb, stm


def build_garment_textures() -> tuple[str, str]:
    """
    Build 2048x2048 5-band garment/leather/hair-strand multi-channel atlas:
    - Band 0 (rows 0..1024,    v=0.000..0.500): Song-Ming hand-woven slub silk-linen
    - Band 1 (rows 1024..1472, v=0.500..0.719): Double-needle lockstitched cloud-fret brocade trim
    - Band 2 (rows 1472..1792, v=0.719..0.875): Herringbone twill sash & stitched leather bracer wrap
    - Band 3a(rows 1792..1920, v=0.875..0.938): Fine oiled calfskin boot leather grain
    - Band 3b(rows 1920..2048, v=0.938..1.000): Dense combed silk-hair longitudinal strand micro-grooves
    """
    N = 2048
    albedo = np.full((N, N, 3), 0.80, dtype=np.float32)
    ao = np.ones((N, N), dtype=np.float32)
    height = np.zeros((N, N), dtype=np.float32)
    rough_off = np.zeros((N, N), dtype=np.float32)

    # ---- Band 0 (0..1024): Quiet Matte Song-Ming Hand-Woven Mineral Silk-Linen (Zero periodic moire!) ----
    b0_h = 1024
    slub_weft = _tileable_fbm(b0_h, N, 64, 8, octaves=3, seed=101)
    slub_warp = _tileable_fbm(b0_h, N, 8, 96, octaves=3, seed=102)
    dye_cloud = _tileable_fbm(b0_h, N, 5, 5, octaves=4, seed=103)
    fine_grain = _tileable_fbm(b0_h, N, 128, 128, octaves=2, seed=104)
    weave_h = slub_weft * 0.28 + slub_warp * 0.24 + fine_grain * 0.18

    albedo[:b0_h, :, 0] = 0.80 + 0.022 * dye_cloud + 0.009 * weave_h
    albedo[:b0_h, :, 1] = 0.80 + 0.021 * dye_cloud + 0.009 * weave_h
    albedo[:b0_h, :, 2] = 0.80 + 0.018 * dye_cloud + 0.008 * weave_h
    height[:b0_h, :] = weave_h * 0.32
    ao[:b0_h, :] = np.clip(0.96 + 0.04 * weave_h - 0.02 * np.abs(dye_cloud), 0.86, 1.0)
    rough_off[:b0_h, :] = 0.03 * dye_cloud - 0.02 * weave_h

    # ---- Band 1 (1024..1472): Stitched Cloud-Fret Brocade Trim ----
    r1_a, r1_b = 1024, 1472
    b1_h = r1_b - r1_a
    emb_b1, stitch_b1 = _render_vector_trim_band(N, b1_h)
    silk_b1 = _tileable_fbm(b1_h, N, 96, 256, octaves=2, seed=202) * 0.14
    albedo[r1_a:r1_b, :, 0] = 0.78 + 0.050 * emb_b1 + 0.085 * stitch_b1 + 0.010 * silk_b1
    albedo[r1_a:r1_b, :, 1] = 0.78 + 0.052 * emb_b1 + 0.085 * stitch_b1 + 0.010 * silk_b1
    albedo[r1_a:r1_b, :, 2] = 0.79 + 0.050 * emb_b1 + 0.080 * stitch_b1 + 0.010 * silk_b1
    height[r1_a:r1_b, :] = emb_b1 * 0.95 + stitch_b1 * 0.45 + silk_b1
    ao[r1_a:r1_b, :] = np.clip(0.92 + 0.24 * np.minimum(0.0, emb_b1) + 0.05 * stitch_b1, 0.56, 1.0)
    rough_off[r1_a:r1_b, :] = -0.09 * np.maximum(0.0, emb_b1) - 0.06 * stitch_b1

    # ---- Band 2 (1472..1792): Herringbone Twill Sash & Embossed Bracer Wrap ----
    r2_a, r2_b = 1472, 1792
    b2_h = r2_b - r2_a
    yy, xx = np.meshgrid(
        np.linspace(0.0, 1.0, b2_h, endpoint=False, dtype=np.float32),
        np.linspace(0.0, 1.0, N, endpoint=False, dtype=np.float32),
        indexing="ij",
    )
    herring = np.sin((xx * 240.0 + np.abs(np.mod(yy * 18.0, 2.0) - 1.0) * 8.0) * math.tau) * 0.24
    strap_grooves = -np.exp(-(((np.mod(yy * 4.0, 1.0) - 0.08) / 0.035) ** 2)) * 0.65
    strap_stitches = (
        np.exp(-(((np.mod(yy * 4.0, 1.0) - 0.15) / 0.018) ** 2))
        * (np.sin(xx * 128.0 * math.tau) > 0.1).astype(np.float32)
        * 0.35
    )
    twill_org = _tileable_fbm(b2_h, N, 32, 64, octaves=3, seed=302) * 0.18
    sash_h = herring + strap_grooves + strap_stitches + twill_org
    albedo[r2_a:r2_b, :, 0] = 0.80 + 0.042 * sash_h + 0.04 * strap_stitches
    albedo[r2_a:r2_b, :, 1] = 0.80 + 0.044 * sash_h + 0.04 * strap_stitches
    albedo[r2_a:r2_b, :, 2] = 0.80 + 0.046 * sash_h + 0.04 * strap_stitches
    height[r2_a:r2_b, :] = sash_h * 0.88
    ao[r2_a:r2_b, :] = np.clip(0.92 + 0.22 * strap_grooves + 0.04 * herring, 0.58, 1.0)
    rough_off[r2_a:r2_b, :] = -0.07 * strap_stitches + 0.04 * twill_org

    # ---- Band 3a (1792..1920): Oiled Calfskin Martial Boot Grain ----
    r3_a, r3_b = 1792, 1920
    b3_h = r3_b - r3_a
    pebble_a = _tileable_fbm(b3_h, N, 42, 320, octaves=3, seed=401)
    pebble_b = _tileable_fbm(b3_h, N, 84, 620, octaves=2, seed=402)
    leather_cells = 1.0 - np.abs(pebble_a) * 0.85 - np.abs(pebble_b) * 0.35
    leather_wear = _tileable_fbm(b3_h, N, 6, 16, octaves=3, seed=403)
    albedo[r3_a:r3_b, :, :] = (0.80 + 0.026 * leather_cells + 0.020 * leather_wear)[:, :, None]
    height[r3_a:r3_b, :] = leather_cells * 0.45
    ao[r3_a:r3_b, :] = np.clip(0.92 + 0.08 * leather_cells, 0.74, 1.0)
    rough_off[r3_a:r3_b, :] = -0.08 * leather_wear - 0.04 * leather_cells

    # ---- Band 3b (1920..2048): Smooth Combed Silk-Hair Longitudinal Strand Micro-Grooves ----
    r4_a, r4_b = 1920, N
    b4_h = r4_b - r4_a
    _, hx = np.meshgrid(
        np.linspace(0.0, 1.0, b4_h, endpoint=False, dtype=np.float32),
        np.linspace(0.0, 1.0, N, endpoint=False, dtype=np.float32),
        indexing="ij",
    )
    strands_fine = (
        0.52 * np.sin(hx * 64.0 * math.tau)
        + 0.30 * np.sin(hx * 128.0 * math.tau + 0.5)
        + 0.18 * _tileable_fbm(b4_h, N, 2, 96, octaves=2, seed=502)
    )
    albedo[r4_a:r4_b, :, 0] = 0.80 + 0.032 * strands_fine
    albedo[r4_a:r4_b, :, 1] = 0.80 + 0.036 * strands_fine
    albedo[r4_a:r4_b, :, 2] = 0.80 + 0.040 * strands_fine
    height[r4_a:r4_b, :] = strands_fine * 0.45
    ao[r4_a:r4_b, :] = np.clip(0.92 + 0.08 * strands_fine, 0.78, 1.0)
    rough_off[r4_a:r4_b, :] = -0.05 * strands_fine

    # Convert heightfield -> Tangent-Space Normal
    dh_dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 1.65
    dh_dy = np.zeros_like(height)
    dh_dy[1:-1, :] = (height[2:, :] - height[:-2, :]) * 1.65
    for boundary in (1024, 1472, 1792, 1920):
        dh_dy[max(0, boundary - 4):min(N, boundary + 4), :] = 0.0

    nx = -dh_dx
    ny = -dh_dy
    nz = np.ones_like(height)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    nx *= inv_len
    ny *= inv_len

    alb_rgba = np.zeros((N, N, 4), dtype=np.uint8)
    alb_rgba[:, :, 0:3] = np.clip(albedo * 255.0, 0.0, 255.0).astype(np.uint8)
    alb_rgba[:, :, 3] = np.clip(ao * 255.0, 0.0, 255.0).astype(np.uint8)

    nrm_rgba = np.zeros((N, N, 4), dtype=np.uint8)
    nrm_rgba[:, :, 0] = np.clip((nx * 0.5 + 0.5) * 255.0, 0.0, 255.0).astype(np.uint8)
    nrm_rgba[:, :, 1] = np.clip((ny * 0.5 + 0.5) * 255.0, 0.0, 255.0).astype(np.uint8)
    nrm_rgba[:, :, 2] = np.clip((0.5 + rough_off) * 255.0, 0.0, 255.0).astype(np.uint8)
    nrm_rgba[:, :, 3] = 255

    os.makedirs(OUT_DIR, exist_ok=True)
    p_alb = os.path.join(OUT_DIR, "tex_gu_garment_albedo_ao.png")
    p_nrm = os.path.join(OUT_DIR, "tex_gu_garment_norm_rough.png")
    Image.fromarray(alb_rgba, mode="RGBA").save(p_alb, optimize=True)
    Image.fromarray(nrm_rgba, mode="RGBA").save(p_nrm, optimize=True)
    return p_alb, p_nrm


def build_face_and_iris_textures() -> tuple[str, str]:
    """
    1024x1024 RGBA Albedo + 1024x1024 RGBA Tangent-Space Normal & Roughness (2x supersampled at 2048x2048):
    - Left half (u in [0.0, 0.5], v in [0.0, 1.0]):
      Mapped to gy in [1.740 -> 1.440], gx in [-0.072 .. +0.072]:
      * Vector-drawn baby-hair hairline root wisps along M-arch (gy=1.706 -> v=0.113)
      * Vector-drawn feathered sword-eyebrow hairs (gy=1.656..1.666 -> v=0.280..0.247)
      * Crisp double-eyelid fold, medial tear-duct caruncle blush, lash liner & lower tarsal (卧蚕)
      * Nasal dorsum highlight, lateral nasal wall planes, alar crease & deep nostril cavity shadow
      * Sculpted philtrum, pale Cupid's-bow highlight rim, vertical lip vermilion creases & oral crevice
      * Fine dermal skin micro-pore normal + zone roughness (matte forehead/neck, subtle sheen on nose/lower lip)
    - Top-right quadrant (u in [0.5, 1.0], v in [0.0, 0.5]):
      High-definition Song-Ming gongbi porcelain sclera + 3-layer radial ink-celadon-amber iris + twin catchlights.
    """
    S = 2048  # 2x supersample -> 1024x1024
    fw = S // 2  # 1024 cols for face half

    img_alb = np.full((S, S, 4), 204.0, dtype=np.float32)
    img_alb[:, :, 3] = 255.0

    face_h = np.zeros((S, fw), dtype=np.float32)
    face_rough = np.zeros((S, fw), dtype=np.float32)

    v_grid, u_grid = np.meshgrid(
        np.linspace(0.0, 1.0, S, dtype=np.float32),
        np.linspace(-1.0, 1.0, fw, dtype=np.float32),
        indexing="ij",
    )

    # 1. Fine dermal skin micro-pores (eliminates flat CG plastic skin)
    pores_fine = _tileable_fbm(S, fw, 260, 130, octaves=3, seed=701)
    pores_med = _tileable_fbm(S, fw, 64, 32, octaves=3, seed=702)
    pore_zone = np.exp(-(((v_grid - 0.42) / 0.28) ** 2)) * np.exp(-((u_grid / 0.78) ** 2))
    face_h += (pores_fine * 0.14 + pores_med * 0.08) * pore_zone

    # 2. Vector baby-hair wisps along youthful swept hairline (gy=1.694 -> v=0.153 at center, sweeping smoothly across forehead corners)
    im_hair_wisps = Image.new("L", (fw, S), 0)
    dh = ImageDraw.Draw(im_hair_wisps)
    rng = np.random.default_rng(705)
    for i in range(300):
        ux = rng.uniform(-0.92, 0.92)
        v_hairline_base = 0.148 + 0.016 * math.exp(-((ux * 5.0) ** 2)) + 0.045 * (abs(ux) ** 1.6) + 0.14 * max(0.0, abs(ux) - 0.52) ** 1.5
        px0 = (ux * 0.5 + 0.5) * fw
        py0 = (v_hairline_base - rng.uniform(0.010, 0.028)) * S
        ang_w = math.pi * 0.5 + ux * 0.48 + rng.uniform(-0.12, 0.12)
        length_px = rng.uniform(24.0, 56.0)
        px1 = px0 + math.cos(ang_w) * length_px * 0.42
        py1 = py0 + math.sin(ang_w) * length_px
        dh.line([(px0, py0), (px1, py1)], fill=int(rng.uniform(105, 220)), width=2)

    # 3. Vector feathered sword-eyebrow individual hair strokes (gy=1.655..1.666 -> v=0.283..0.247, |u|=0.16..0.68)
    im_brows = Image.new("L", (fw, S), 0)
    db = ImageDraw.Draw(im_brows)
    for side in (-1.0, 1.0):
        for bi in range(145):
            t = bi / 144.0
            u_c = side * (0.165 + t * 0.505)
            v_c = 0.282 - t * 0.032 - math.sin(t * math.pi) * 0.005
            half_thick = (0.0105 * math.sin(min(1.0, t * 1.35) * math.pi * 0.78) + 0.0028) * (1.0 - 0.46 * (t ** 2))
            off_v = rng.uniform(-half_thick, half_thick)
            px0 = ((u_c - side * 0.014) * 0.5 + 0.5) * fw
            py0 = (v_c + off_v + 0.003) * S
            slant = (0.36 + t * 0.54) * side
            px1 = px0 + slant * 34.0
            py1 = py0 - rng.uniform(10.0, 20.0) * (1.0 - t * 0.45)
            alpha_b = int(235 * math.sin(min(1.0, (t + 0.08) * 1.05) * math.pi * 0.85))
            db.line([(px0, py0), (px1, py1)], fill=max(40, alpha_b), width=2)

    wisp_arr = np.asarray(im_hair_wisps.filter(ImageFilter.GaussianBlur(radius=2.0)), dtype=np.float32) / 255.0
    brow_arr = np.asarray(im_brows.filter(ImageFilter.GaussianBlur(radius=0.72)), dtype=np.float32) / 255.0
    face_h += brow_arr * 0.55 + wisp_arr * 0.12

    # Soft swept hairline scalp transition shadow
    m_curve = 0.148 + 0.016 * np.exp(-((u_grid * 5.0) ** 2)) + 0.045 * (np.abs(u_grid) ** 1.6) + 0.14 * np.maximum(0.0, np.abs(u_grid) - 0.52) ** 1.5
    hair_root_shd = np.clip((m_curve + 0.018 - v_grid) / 0.048, 0.0, 1.0) * 0.26 + wisp_arr * 0.14

    # 4. Orbital socket, crisp supra-tarsal double-eyelid crease (v~0.304), tear-duct blush & lower tarsal (卧蚕)
    au = np.abs(u_grid)
    eye_u0 = 0.372
    orbital_shd = np.exp(-(((au - eye_u0) / 0.18) ** 2 + ((v_grid - 0.318) / 0.038) ** 2)) * 0.10
    crease_v = 0.304 - 0.0065 * np.sin(np.clip((au - 0.19) / 0.35, 0.0, 1.0) * math.pi) + (au - eye_u0) * (-0.018)
    crease_mask = np.exp(-(((v_grid - crease_v) / 0.0022) ** 2)) * np.exp(-(((au - 0.372) / 0.170) ** 4))
    wocan_glow = np.exp(-(((v_grid - 0.350) / 0.0052) ** 2)) * np.exp(-(((au - 0.372) / 0.150) ** 2))
    wocan_groove = np.exp(-(((v_grid - 0.360) / 0.0026) ** 2)) * np.exp(-(((au - 0.372) / 0.140) ** 2))
    caruncle = np.exp(-(((au - 0.205) / 0.020) ** 2 + ((v_grid - 0.332) / 0.0068) ** 2))
    face_h += -0.62 * crease_mask + 0.18 * wocan_glow - 0.22 * wocan_groove

    # 5. Clean classical nose planes (subtle lateral bridge transition, tucked subnasale nostrils)
    nose_ridge = np.exp(-((u_grid / 0.036) ** 2)) * np.exp(-(((v_grid - 0.390) / 0.066) ** 2))
    nose_tip_glow = np.exp(-((u_grid / 0.042) ** 2 + ((v_grid - 0.440) / 0.017) ** 2))
    nose_wall_shd = np.exp(-(((au - 0.095) / 0.045) ** 2)) * np.exp(-(((v_grid - 0.392) / 0.058) ** 2))
    alar_groove = np.exp(-(((au - 0.188) / 0.020) ** 2 + ((v_grid - 0.448) / 0.018) ** 2))
    nostril_cav = np.exp(-(((au - 0.084) / 0.030) ** 2 + ((v_grid - 0.463) / 0.0075) ** 2))
    philtrum_groove = np.exp(-((u_grid / 0.024) ** 2 + ((v_grid - 0.492) / 0.018) ** 2))
    philtrum_ridge = np.exp(-(((au - 0.040) / 0.014) ** 2 + ((v_grid - 0.492) / 0.018) ** 2))
    face_h += -0.36 * alar_groove - 0.55 * nostril_cav - 0.18 * philtrum_groove + 0.16 * philtrum_ridge

    # 6. Compact, refined youthful swordsman lips (gy=1.584 -> v=0.520, |u| <= 0.242)
    lip_x = u_grid / 0.242
    lip_mask_x = np.exp(-((lip_x ** 2) ** 1.55) * 2.4) * (au < 0.28)
    bow_y = 0.520 - 0.0028 * np.cos(np.clip(lip_x, -1.0, 1.0) * math.pi * 1.5)
    upper_lip = np.exp(-(((v_grid - (bow_y - 0.0082)) / 0.0075) ** 2)) * lip_mask_x
    lower_lip = np.exp(-(((v_grid - (bow_y + 0.0102)) / 0.0096) ** 2)) * lip_mask_x * np.exp(-((lip_x * 0.88) ** 2))
    cupid_rim = np.exp(-(((v_grid - (bow_y - 0.0152)) / 0.0020) ** 2)) * lip_mask_x * np.exp(-((lip_x * 0.90) ** 2))
    mouth_crevice = np.exp(-(((v_grid - bow_y) / 0.0018) ** 2)) * np.exp(-((lip_x * 1.04) ** 2)) * (au < 0.25)
    commissure = np.exp(-(((au - 0.232) / 0.018) ** 2 + ((v_grid - 0.519) / 0.0050) ** 2))
    chin_sulcus = np.exp(-((u_grid / 0.125) ** 2 + ((v_grid - 0.562) / 0.011) ** 2))
    lip_vert_lines = np.sin(u_grid * 150.0 * math.pi) * (upper_lip * 0.45 + lower_lip * 0.80) * 0.22
    face_h += 0.28 * cupid_rim - 0.72 * mouth_crevice - 0.28 * commissure + lip_vert_lines - 0.18 * chin_sulcus

    # 7. Subsurface cheek/ear/chin warmth & submental shadow strictly under the chin
    cheek_warm = np.exp(-(((au - 0.44) / 0.22) ** 2 + ((v_grid - 0.430) / 0.065) ** 2))
    sub_warm = np.clip(cheek_warm * 0.042 + nose_tip_glow * 0.038 + wocan_glow * 0.022, 0.0, 0.062)
    jaw_under_shd = np.clip((v_grid - 0.655) / 0.055, 0.0, 1.0) * np.exp(-(((v_grid - 0.695) / 0.055) ** 2)) * 0.12

    r_m = np.full((S, fw), 0.80, dtype=np.float32)
    g_m = np.full((S, fw), 0.80, dtype=np.float32)
    b_m = np.full((S, fw), 0.80, dtype=np.float32)

    struct_shd = (
        orbital_shd * 0.90
        + crease_mask * 0.30
        + wocan_groove * 0.08
        + nose_wall_shd * 0.065
        + alar_groove * 0.14
        + nostril_cav * 0.38
        + philtrum_groove * 0.055
        + chin_sulcus * 0.065
        + jaw_under_shd
    )
    r_m -= struct_shd * 0.80 + hair_root_shd * 0.56 + brow_arr * 0.66
    g_m -= struct_shd * 0.92 + hair_root_shd * 0.54 + brow_arr * 0.65
    b_m -= struct_shd * 0.88 + hair_root_shd * 0.50 + brow_arr * 0.62

    hi_lift = nose_ridge * 0.036 + nose_tip_glow * 0.034 + cupid_rim * 0.036 + philtrum_ridge * 0.016 + wocan_glow * 0.018
    r_m += sub_warm * 0.68 + hi_lift + caruncle * 0.075
    g_m += -sub_warm * 0.16 + hi_lift * 0.92 - caruncle * 0.085
    b_m += -sub_warm * 0.26 + hi_lift * 0.84 - caruncle * 0.095

    lip_tex_mod = 1.0 + lip_vert_lines * 0.10
    r_m = r_m * (1.0 - 0.12 * upper_lip - 0.05 * lower_lip - 0.48 * mouth_crevice - 0.20 * commissure) * lip_tex_mod
    g_m = g_m * (1.0 - 0.27 * upper_lip - 0.18 * lower_lip - 0.58 * mouth_crevice - 0.25 * commissure) * lip_tex_mod
    b_m = b_m * (1.0 - 0.26 * upper_lip - 0.19 * lower_lip - 0.56 * mouth_crevice - 0.24 * commissure) * lip_tex_mod

    face_rough = (
        -0.10 * (nose_ridge + nose_tip_glow)
        - 0.14 * (upper_lip * 0.6 + lower_lip)
        + 0.06 * pores_fine * pore_zone
        + 0.08 * brow_arr
    )

    img_alb[:, :fw, 0] = np.clip(r_m * 255.0, 0.0, 255.0)
    img_alb[:, :fw, 1] = np.clip(g_m * 255.0, 0.0, 255.0)
    img_alb[:, :fw, 2] = np.clip(b_m * 255.0, 0.0, 255.0)

    # ---- Top-Right Quadrant (cols 1024..2048, rows 0..1024): High-Def Gongbi Eye ----
    ew = S // 2
    ey_v, ex_u = np.meshgrid(
        np.linspace(-1.0, 1.0, ew, dtype=np.float32),
        np.linspace(-1.0, 1.0, ew, dtype=np.float32),
        indexing="ij",
    )
    # Soft porcelain-ivory sclera with realistic upper-lid cast shadow & subtle corner vascular/AO shading
    scl_r = np.full((ew, ew), 0.76, dtype=np.float32)
    scl_g = np.full((ew, ew), 0.76, dtype=np.float32)
    scl_b = np.full((ew, ew), 0.75, dtype=np.float32)

    lid_shd = np.clip((0.08 - ey_v) / 0.62, 0.0, 1.0) ** 1.20
    lower_lid_ao = np.clip((ey_v - 0.26) / 0.52, 0.0, 1.0) ** 1.35
    corner_shd = np.clip((np.abs(ex_u) - 0.34) / 0.48, 0.0, 1.0) ** 1.25
    scl_r *= (1.0 - 0.44 * lid_shd - 0.20 * lower_lid_ao - corner_shd * 0.22)
    scl_g *= (1.0 - 0.42 * lid_shd - 0.22 * lower_lid_ao - corner_shd * 0.28)
    scl_b *= (1.0 - 0.38 * lid_shd - 0.24 * lower_lid_ao - corner_shd * 0.30)

    dx = ex_u
    dy = ey_v - 0.01
    rad = np.sqrt(dx * dx + dy * dy)
    ang = np.arctan2(dy, dx)
    r_iris = 0.585
    r_norm = rad / r_iris

    iris_mask = 1.0 - np.clip((rad - r_iris + 0.012) / 0.024, 0.0, 1.0)
    limbal = np.exp(-(((r_norm - 0.92) / 0.095) ** 2))
    collarette = np.exp(-(((r_norm - 0.46) / 0.048) ** 2))

    fibers = (
        0.46 * np.sin(ang * 56.0 + 0.35 * np.sin(ang * 9.0))
        + 0.32 * np.sin(ang * 94.0 - 0.50 * np.cos(ang * 13.0))
        + 0.22 * np.cos(ang * 148.0 + r_norm * 4.0)
    )
    fiber_band = np.exp(-(((r_norm - 0.64) / 0.24) ** 2)) * (0.5 + 0.5 * fibers)
    lower_crescent = (np.clip((dy / r_iris + 0.22) / 0.85, 0.0, 1.0) ** 1.30) * np.exp(-(((r_norm - 0.64) / 0.24) ** 2))

    # Deep scholarly ink-obsidian upper iris -> warm celadon-jade lower iris crescent
    ir_r = 0.08 + 0.17 * lower_crescent + 0.07 * fiber_band + 0.06 * collarette
    ir_g = 0.11 + 0.27 * lower_crescent + 0.11 * fiber_band + 0.08 * collarette
    ir_b = 0.13 + 0.25 * lower_crescent + 0.10 * fiber_band + 0.06 * collarette

    upper_iris_shd = np.clip((-dy / r_iris + 0.20) / 0.78, 0.0, 1.0) * 0.62
    darken = np.clip(1.0 - limbal * 0.72 - upper_iris_shd, 0.12, 1.0)
    ir_r *= darken
    ir_g *= darken
    ir_b *= darken

    pupil_mask = 1.0 - np.clip((r_norm - 0.36) / 0.038, 0.0, 1.0)
    ir_r = ir_r * (1.0 - pupil_mask) + 0.020 * pupil_mask
    ir_g = ir_g * (1.0 - pupil_mask) + 0.024 * pupil_mask
    ir_b = ir_b * (1.0 - pupil_mask) + 0.030 * pupil_mask

    # Crisp primary upper-left sun catchlight + secondary lower-right ambient bounce glint
    c1_d = np.sqrt(((dx + 0.165) / 0.082) ** 2 + ((dy + 0.155) / 0.066) ** 2)
    c2_d = np.sqrt(((dx - 0.150) / 0.038) ** 2 + ((dy - 0.145) / 0.032) ** 2)
    glint = np.clip(1.0 - (c1_d - 0.72) / 0.30, 0.0, 1.0) * 0.96 + np.clip(1.0 - (c2_d - 0.68) / 0.34, 0.0, 1.0) * 0.62

    fin_r = scl_r * (1.0 - iris_mask) + ir_r * iris_mask + glint * 0.94
    fin_g = scl_g * (1.0 - iris_mask) + ir_g * iris_mask + glint * 0.95
    fin_b = scl_b * (1.0 - iris_mask) + ir_b * iris_mask + glint * 0.93

    img_alb[:ew, ew:, 0] = np.clip(fin_r * 255.0, 0.0, 255.0)
    img_alb[:ew, ew:, 1] = np.clip(fin_g * 255.0, 0.0, 255.0)
    img_alb[:ew, ew:, 2] = np.clip(fin_b * 255.0, 0.0, 255.0)
    img_alb[:ew, ew:, 3] = 255.0

    # Build full S x S tangent-space normal + roughness map for face & cornea
    full_h = np.zeros((S, S), dtype=np.float32)
    full_r = np.zeros((S, S), dtype=np.float32)
    full_h[:, :fw] = face_h
    full_r[:, :fw] = face_rough
    full_r[:ew, ew:] = -0.35  # glassy wet cornea

    dh_dx = np.zeros_like(full_h)
    dh_dy = np.zeros_like(full_h)
    dh_dx[:, 1:-1] = (full_h[:, 2:] - full_h[:, :-2]) * 1.85
    dh_dy[1:-1, :] = (full_h[2:, :] - full_h[:-2, :]) * 1.85
    dh_dx[:, fw - 3:fw + 3] = 0.0

    nx = -dh_dx
    ny = -dh_dy
    nz = np.ones_like(full_h)
    inv_l = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    nx *= inv_l
    ny *= inv_l

    img_nrm = np.zeros((S, S, 4), dtype=np.uint8)
    img_nrm[:, :, 0] = np.clip((nx * 0.5 + 0.5) * 255.0, 0.0, 255.0).astype(np.uint8)
    img_nrm[:, :, 1] = np.clip((ny * 0.5 + 0.5) * 255.0, 0.0, 255.0).astype(np.uint8)
    img_nrm[:, :, 2] = np.clip((0.5 + full_r) * 255.0, 0.0, 255.0).astype(np.uint8)
    img_nrm[:, :, 3] = 255

    os.makedirs(OUT_DIR, exist_ok=True)
    p_face_alb = os.path.join(OUT_DIR, "tex_gu_face_iris_albedo.png")
    p_face_nrm = os.path.join(OUT_DIR, "tex_gu_face_norm_rough.png")
    Image.fromarray(img_alb.astype(np.uint8), mode="RGBA").resize((1024, 1024), Image.Resampling.LANCZOS).save(p_face_alb, optimize=True)
    Image.fromarray(img_nrm, mode="RGBA").resize((1024, 1024), Image.Resampling.BILINEAR).save(p_face_nrm, optimize=True)
    return p_face_alb, p_face_nrm


def register_textures(paths_and_descs: list[tuple[str, str]]) -> None:
    os.makedirs(SRC_DIR, exist_ok=True)
    with open(MANIFEST_PATH, "r", encoding="utf-8") as fh:
        doc = json.load(fh)

    by_path = {e["path"]: e for e in doc.get("assets", [])}
    today_str = str(date.today())

    for full_p, desc in paths_and_descs:
        fn = os.path.basename(full_p)
        stem = os.path.splitext(fn)[0]
        src_json_name = f"{stem}_src.json"
        src_json_full = os.path.join(SRC_DIR, src_json_name)
        sha = sha256_file(full_p)
        with Image.open(full_p) as im:
            dims = f"{im.width}x{im.height}"

        src_meta = {
            "asset": f"project/assets/models_3d/{fn}",
            "generator_tool": "tools/build_gu_changqing_textures.py (2048^2 Multi-Band Weave/Trim/Twill/Leather/Hair-Strand + 2x Supersampled Anatomical Face/Brow/Lip-Line Normals & Gongbi Iris)",
            "specification": desc,
            "dimensions": dims,
            "generated_date": today_str,
            "sha256": sha,
            "license": "Original Procedural Multi-Channel Texture Bake (CC0 / First-Party Commercial)",
        }
        with open(src_json_full, "w", encoding="utf-8") as sfh:
            json.dump(src_meta, sfh, ensure_ascii=False, indent=2)
            sfh.write("\n")

        rel_p = f"project/assets/models_3d/{fn}"
        by_path[rel_p] = {
            "path": rel_p,
            "source_path": f"assets_src/models_3d/{src_json_name}",
            "category": "models_3d_actor_tex",
            "dimensions": dims,
            "sha256": sha,
            "creation_method": f"tools/build_gu_changqing_textures.py | {desc}",
            "generated_date": today_str,
            "license": "Original Procedural Multi-Channel Texture Bake (CC0 / First-Party Commercial)",
        }

    doc["assets"] = [by_path[k] for k in sorted(by_path.keys())]
    doc["updated_at"] = today_str
    with open(MANIFEST_PATH, "w", encoding="utf-8") as fh:
        json.dump(doc, fh, ensure_ascii=False, indent=2)
        fh.write("\n")


def main() -> int:
    p_alb, p_nrm = build_garment_textures()
    p_face_alb, p_face_nrm = build_face_and_iris_textures()
    register_textures([
        (p_alb, "Gu Changqing 2048x2048 5-band slub-silk/cloud-fret/herringbone/calfskin/hair-strand albedo & stitch/cavity AO"),
        (p_nrm, "Gu Changqing 2048x2048 5-band tangent-space normal & signed micro-roughness atlas"),
        (p_face_alb, "Gu Changqing 1024x1024 2x-supersampled anatomical facial complexion, vector hairline/sword-brows, Cupid's-bow lips & gongbi radial iris"),
        (p_face_nrm, "Gu Changqing 1024x1024 2x-supersampled tangent-space dermal pores, brow hairs, double-eyelid crease, vertical lip lines & roughness"),
    ])
    print("Built and registered HD Gu Changqing textures:", p_alb, p_nrm, p_face_alb, p_face_nrm)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
