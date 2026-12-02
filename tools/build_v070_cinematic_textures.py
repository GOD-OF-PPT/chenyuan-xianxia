#!/usr/bin/env python3
"""
Offline Multi-Channel High-Res Texture & Coverage-Preserving Foliage Atlas Builder (v0.7.0 / AB-12 / TA-07).

Replaces cheap single-layer fragment `value_noise + sin()` procedural hacks with genuine 512x512 - 1024x1024
seamless multi-channel textures (Albedo micro-variation + Mortar/Mask + Tangent-Space Normal + Cavity AO),
2D vector-drawn Song-Ming architectural carvings, and EDT color-dilated botanical foliage sheets.
"""
from __future__ import annotations

import hashlib
import json
import math
import os
from datetime import date
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT_DIR = os.path.join(REPO_ROOT, "project", "assets", "world_3d")
SRC_DIR = os.path.join(REPO_ROOT, "assets_src", "world_3d")
MANIFEST_PATH = os.path.join(REPO_ROOT, "docs", "asset-manifest.json")


def tileable_noise(res: int, freq: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    grid = rng.random((freq, freq), dtype=np.float32)
    # Pad circularly for cubic/bilinear periodic upsampling
    pad = 2
    g_pad = np.pad(grid, pad, mode="wrap")
    zoom_f = res / float(freq)
    up = ndimage.zoom(g_pad, zoom_f, order=3, mode="wrap")
    margin = int(round(pad * zoom_f))
    out = up[margin : margin + res, margin : margin + res]
    mn, mx = float(out.min()), float(out.max())
    return (out - mn) / max(1e-5, mx - mn)


def tileable_fbm(res: int, base_freq: int, octaves: int, seed: int, gain: float = 0.52) -> np.ndarray:
    acc = np.zeros((res, res), dtype=np.float32)
    amp = 1.0
    norm = 0.0
    f = base_freq
    for i in range(octaves):
        if f >= res // 2:
            break
        acc += amp * tileable_noise(res, f, seed + i * 97)
        norm += amp
        amp *= gain
        f *= 2
    out = acc / max(1e-5, norm)
    return np.clip(out, 0.0, 1.0)


def height_to_tangent_normal(height: np.ndarray, strength: float = 3.0) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    # Periodic central finite differences: +X right, +Y down (OpenGL / Godot UV tangent frame)
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * strength
    nx = -dx
    ny = -dy
    nz = np.ones_like(height, dtype=np.float32)
    inv_len = 1.0 / np.maximum(1e-5, np.sqrt(nx * nx + ny * ny + nz * nz))
    return nx * inv_len, ny * inv_len, nz * inv_len


def bake_cavity_ao(height: np.ndarray, sigmas: tuple[float, ...] = (2.0, 6.0, 16.0), strength: float = 1.8) -> np.ndarray:
    occ = np.zeros_like(height, dtype=np.float32)
    weights = [0.45, 0.35, 0.20]
    for s, w in zip(sigmas, weights):
        local_avg = ndimage.gaussian_filter(height, sigma=s, mode="wrap")
        deficit = np.maximum(0.0, local_avg - height)
        occ += w * deficit
    ao = 1.0 - np.clip(occ * strength, 0.0, 0.78)
    return np.clip(ao, 0.18, 1.0)


def dilate_rgba_colors(rgba: np.ndarray, alpha_thresh: float = 0.04) -> np.ndarray:
    """Exact Voronoi Euclidean Distance Transform RGB color dilation into transparent pixels."""
    out = rgba.copy()
    mask_empty = out[:, :, 3] < alpha_thresh
    if not np.any(mask_empty) or np.all(mask_empty):
        return out
    indices = ndimage.distance_transform_edt(mask_empty, return_distances=False, return_indices=True)
    for c in range(3):
        out[:, :, c] = out[indices[0], indices[1], c]
    return out


def save_asset_pair(rel_name: str, rgba_u8: np.ndarray, src_meta: dict, category: str, spec_desc: str, registry: list[dict]) -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    os.makedirs(SRC_DIR, exist_ok=True)
    dst_full = os.path.join(OUT_DIR, rel_name)
    src_name = os.path.splitext(rel_name)[0] + "_src.json"
    src_full = os.path.join(SRC_DIR, src_name)

    im = Image.fromarray(rgba_u8, mode="RGBA")
    im.save(dst_full, format="PNG", compress_level=6)

    with open(src_full, "w", encoding="utf-8") as fh:
        json.dump(src_meta, fh, ensure_ascii=False, indent=2)

    h = hashlib.sha256()
    with open(dst_full, "rb") as fh:
        h.update(fh.read())

    registry.append({
        "path": f"project/assets/world_3d/{rel_name}",
        "source_path": f"assets_src/world_3d/{src_name}",
        "category": category,
        "dimensions": f"{im.width}x{im.height}",
        "sha256": h.hexdigest(),
        "creation_method": f"tools/build_v070_cinematic_textures.py (Multi-channel NumPy/SciPy heightfield/AO/TBN normal baking & PIL 2D vector curves) | Spec: {spec_desc}",
        "generated_date": str(date.today()),
        "license": "Original Procedural & Vector Multi-Channel Material Synthesis (CC0 / First-Party Commercial)",
    })


def build_gobo_and_macro(registry: list[dict]) -> None:
    # 1. Cloud & Bamboo Canopy Light Gobo (512x512)
    res = 512
    cloud = tileable_fbm(res, 3, 5, 1001, gain=0.55)
    cloud = np.clip((cloud - 0.36) / 0.42, 0.0, 1.0)
    cloud = cloud * cloud * (3.0 - 2.0 * cloud)

    # Dappled bamboo/camphor canopy spots (medium + fine organic leaf openings)
    canopy_coarse = tileable_fbm(res, 6, 4, 1023, gain=0.58)
    canopy_fine = tileable_fbm(res, 18, 3, 1049, gain=0.50)
    dapple = np.clip((canopy_coarse * 0.65 + canopy_fine * 0.35 - 0.34) / 0.38, 0.0, 1.0)
    dapple = dapple * dapple * (3.0 - 2.0 * dapple)

    mist = tileable_fbm(res, 4, 5, 1087, gain=0.54)

    rgba = np.stack([
        np.clip(cloud * 255.0, 0, 255),
        np.clip(dapple * 255.0, 0, 255),
        np.clip(mist * 255.0, 0, 255),
        np.full((res, res), 255.0),
    ], axis=-1).astype(np.uint8)
    save_asset_pair(
        "tex_cloud_bamboo_gobo.png",
        rgba,
        {"generator": "build_gobo_and_macro", "channels": "R=cloud_gobo, G=canopy_dapple, B=valley_mist", "res": res},
        "world_3d_tex",
        "Seamless 512x512 Cloud & Bamboo Canopy Light Gobo + Valley Mist Swirl",
        registry,
    )

    # 2. Macro Weather, Puddle, Temperature & Moss Colony Map (512x512)
    puddle = tileable_fbm(res, 4, 5, 2003, gain=0.55)
    temp_drift = tileable_fbm(res, 3, 4, 2029, gain=0.50)
    moss_col = tileable_fbm(res, 5, 5, 2063, gain=0.56)
    turf_pebble = tileable_fbm(res, 16, 4, 2099, gain=0.55)
    rgba_m = np.stack([
        np.clip(puddle * 255.0, 0, 255),
        np.clip(temp_drift * 255.0, 0, 255),
        np.clip(moss_col * 255.0, 0, 255),
        np.clip(turf_pebble * 255.0, 0, 255),
    ], axis=-1).astype(np.uint8)
    save_asset_pair(
        "tex_macro_weather_moss.png",
        rgba_m,
        {"generator": "build_gobo_and_macro", "channels": "R=puddle_basin, G=warm_cool_drift, B=moss_colony, A=turf_pebble", "res": res},
        "world_3d_tex",
        "Seamless 512x512 Multi-Scale Terrain Weathering, Puddle Basin & Moss Colony Map",
        registry,
    )


def build_bluestone_slabs(registry: list[dict]) -> None:
    res = 1024
    yy, xx = np.meshgrid(np.linspace(0.0, 1.0, res, endpoint=False), np.linspace(0.0, 1.0, res, endpoint=False), indexing="ij")
    wobble_x = (tileable_fbm(res, 6, 3, 3011) - 0.5) * 0.016
    wobble_y = (tileable_fbm(res, 6, 3, 3037) - 0.5) * 0.014

    n_rows = 8
    ry = (yy + wobble_y) * n_rows
    row_id = np.floor(ry).astype(np.int32) % n_rows
    fy = ry - np.floor(ry)

    rng = np.random.default_rng(3079)
    row_shifts = rng.uniform(0.0, 1.0, size=n_rows).astype(np.float32)
    row_cols = np.array([4, 5, 4, 5, 4, 3, 5, 4], dtype=np.int32)

    nc = row_cols[row_id]
    rx = ((xx + wobble_x) * nc + row_shifts[row_id] + (row_id % 2) * 0.47)
    col_id = np.floor(rx).astype(np.int32) % 16
    fx = rx - np.floor(rx)

    # Distance to mortar joint in normalized physical width
    edge_y = np.minimum(fy, 1.0 - fy)
    edge_x = np.minimum(fx, 1.0 - fx) * (n_rows / nc.astype(np.float32))
    edge_chip = (tileable_fbm(res, 24, 3, 3109) - 0.5) * 0.028
    edge_d = np.minimum(edge_x, edge_y) + edge_chip

    # Recessed mortar groove + chamfered slab bevel + slightly crowned slab center
    mortar_mask = 1.0 - np.clip((edge_d - 0.026) / 0.042, 0.0, 1.0)
    bevel_ramp = np.clip((edge_d - 0.024) / 0.085, 0.0, 1.0)
    bevel_ramp = bevel_ramp * bevel_ramp * (3.0 - 2.0 * bevel_ramp)

    # Per-slab hash for hue/value variation & chisel orientation
    slab_lut = rng.uniform(0.0, 1.0, size=(n_rows, 16, 3)).astype(np.float32)
    s_val = slab_lut[row_id, col_id, 0]
    s_warm = slab_lut[row_id, col_id, 1]
    s_ang = slab_lut[row_id, col_id, 2] * math.pi * 0.5 + 0.35

    # Chiseled diagonal tool marks + fine mineral stone grain
    fine_grain = tileable_fbm(res, 32, 4, 3163)
    micro_pit = tileable_fbm(res, 96, 2, 3191)
    chisel_phase = (xx * np.cos(s_ang) + yy * np.sin(s_ang)) * 150.0 + fine_grain * 2.6
    chisel = 0.5 + 0.5 * np.sin(chisel_phase)

    height = bevel_ramp * (0.76 + 0.14 * s_val + 0.06 * chisel + 0.08 * fine_grain - 0.05 * micro_pit)
    height = height * (1.0 - mortar_mask * 0.72)

    nx, ny, _ = height_to_tangent_normal(height, strength=7.5)
    ao = bake_cavity_ao(height, sigmas=(2.5, 7.0, 18.0), strength=2.3)

    # Warm-slate vs cool-celadon Jiangnan bluestone palette (aligned with Master A)
    cool_slate = np.array([0.38, 0.43, 0.45], dtype=np.float32)
    warm_slate = np.array([0.46, 0.45, 0.41], dtype=np.float32)
    deep_slate = np.array([0.25, 0.29, 0.31], dtype=np.float32)
    mortar_col = np.array([0.16, 0.19, 0.19], dtype=np.float32)
    moss_tint = np.array([0.22, 0.31, 0.23], dtype=np.float32)

    base_rgb = deep_slate[None, None, :] + (cool_slate[None, None, :] - deep_slate[None, None, :]) * (0.30 + 0.65 * s_val[:, :, None])
    base_rgb = base_rgb * (1.0 - 0.42 * s_warm[:, :, None]) + warm_slate[None, None, :] * (0.42 * s_warm[:, :, None])
    # Subtle bevel highlight & chisel micro-contrast
    bevel_edge_hi = np.clip((edge_d - 0.045) / 0.045, 0.0, 1.0) * (1.0 - np.clip((edge_d - 0.095) / 0.06, 0.0, 1.0))
    base_rgb *= (0.91 + 0.12 * fine_grain[:, :, None] + 0.045 * chisel[:, :, None] + 0.07 * bevel_edge_hi[:, :, None])

    joint_moss = mortar_mask * np.clip((fine_grain - 0.42) * 2.2, 0.0, 1.0)
    joint_rgb = mortar_col[None, None, :] * (1.0 - joint_moss[:, :, None] * 0.55) + moss_tint[None, None, :] * (joint_moss[:, :, None] * 0.55)
    albedo = base_rgb * (1.0 - mortar_mask[:, :, None]) + joint_rgb * mortar_mask[:, :, None]

    micro_rough = np.clip(0.58 + 0.22 * (1.0 - s_val) + 0.18 * mortar_mask + 0.08 * (1.0 - fine_grain) - 0.10 * bevel_edge_hi, 0.22, 0.96)

    rgba_alb = np.concatenate([
        np.clip(albedo * 255.0, 0, 255),
        np.clip(ao[:, :, None] * 255.0, 0, 255),
    ], axis=-1).astype(np.uint8)
    rgba_nrm = np.stack([
        np.clip((nx * 0.5 + 0.5) * 255.0, 0, 255),
        np.clip((ny * 0.5 + 0.5) * 255.0, 0, 255),
        np.clip(mortar_mask * 255.0, 0, 255),
        np.clip(micro_rough * 255.0, 0, 255),
    ], axis=-1).astype(np.uint8)

    save_asset_pair("tex_bluestone_albedo_ao.png", rgba_alb, {"res": res, "rows": n_rows, "channels": "RGB=albedo, A=cavity_ao"}, "world_3d_tex", "1024x1024 Cut Jiangnan Bluestone Slabs Albedo + Cavity AO", registry)
    save_asset_pair("tex_bluestone_norm_mask.png", rgba_nrm, {"res": res, "channels": "RG=tangent_normal, B=mortar_mask, A=micro_roughness"}, "world_3d_tex", "1024x1024 Cut Jiangnan Bluestone Slabs Tangent Normal + Mortar/Roughness", registry)


def build_roof_tiles(registry: list[dict]) -> None:
    res = 1024
    yy, xx = np.meshgrid(np.linspace(0.0, 1.0, res, endpoint=False), np.linspace(0.0, 1.0, res, endpoint=False), indexing="ij")
    n_cols = 16
    n_rows = 12

    cu = xx * n_cols
    col_i = np.floor(cu).astype(np.int32) % n_cols
    fu = cu - np.floor(cu) # 0..1 within one pan+cover repeat

    # Cover rib (筒瓦) centered around fu=0.5 (width ~0.30), broad concave pan tile (板瓦) in valley
    dist_rib = np.abs(fu - 0.5)
    is_rib = np.clip((0.18 - dist_rib) / 0.04, 0.0, 1.0)
    rib_prof = np.sqrt(np.maximum(0.0, 1.0 - np.minimum(1.0, dist_rib / 0.18) ** 2))
    pan_prof = 0.22 * ((dist_rib - 0.16) / 0.34) ** 2

    # Course overlap steps (叠瓦唇影)
    rv = yy * n_rows + is_rib * 0.08
    row_i = np.floor(rv).astype(np.int32) % n_rows
    fv = rv - np.floor(rv)
    course_lip = np.clip(fv / 0.14, 0.0, 1.0)

    rng = np.random.default_rng(4021)
    tile_jit = rng.uniform(0.0, 1.0, size=(n_rows, n_cols)).astype(np.float32)[row_i, col_i]
    clay_grain = tileable_fbm(res, 36, 3, 4057)
    moss_noise = tileable_fbm(res, 10, 4, 4093)

    height = (rib_prof * 0.62 * is_rib + pan_prof * (1.0 - is_rib)) + 0.22 * (1.0 - fv * 0.45) * course_lip + 0.04 * clay_grain
    nx, ny, _ = height_to_tangent_normal(height, strength=8.2)
    ao = bake_cavity_ao(height, sigmas=(2.5, 8.0, 20.0), strength=2.4)
    # Extra under-lip overlap AO
    ao *= (0.58 + 0.42 * np.clip(fv / 0.22, 0.0, 1.0))

    slate_dark = np.array([0.14, 0.18, 0.22], dtype=np.float32)
    slate_mid = np.array([0.23, 0.29, 0.34], dtype=np.float32)
    slate_warm = np.array([0.28, 0.30, 0.31], dtype=np.float32)
    mortar_lip = np.array([0.42, 0.43, 0.40], dtype=np.float32)
    moss_c = np.array([0.20, 0.29, 0.21], dtype=np.float32)

    t_shade = np.clip(0.28 + 0.48 * rib_prof * is_rib + 0.24 * tile_jit + 0.10 * clay_grain, 0.0, 1.0)
    rgb = slate_dark[None, None, :] * (1.0 - t_shade[:, :, None]) + slate_mid[None, None, :] * t_shade[:, :, None]
    rgb = rgb * (1.0 - 0.25 * tile_jit[:, :, None]) + slate_warm[None, None, :] * (0.25 * tile_jit[:, :, None])

    # Crisp subtle warm mortar highlight right at the tile overlap lip & rib seam
    lip_edge = np.exp(-((fv - 0.07) / 0.035) ** 2) * 0.26
    rgb = rgb * (1.0 - lip_edge[:, :, None]) + mortar_lip[None, None, :] * lip_edge[:, :, None]

    valley_moss = (1.0 - is_rib) * np.clip((moss_noise - 0.56) * 2.4, 0.0, 1.0) * 0.42
    rgb = rgb * (1.0 - valley_moss[:, :, None]) + moss_c[None, None, :] * valley_moss[:, :, None]

    rough = np.clip(0.46 + 0.20 * (1.0 - is_rib) + 0.22 * valley_moss + 0.08 * (1.0 - clay_grain), 0.28, 0.90)

    rgba_alb = np.concatenate([np.clip(rgb * 255.0, 0, 255), np.clip(ao[:, :, None] * 255.0, 0, 255)], axis=-1).astype(np.uint8)
    rgba_nrm = np.stack([
        np.clip((nx * 0.5 + 0.5) * 255.0, 0, 255),
        np.clip((ny * 0.5 + 0.5) * 255.0, 0, 255),
        np.clip(valley_moss * 255.0, 0, 255),
        np.clip(rough * 255.0, 0, 255),
    ], axis=-1).astype(np.uint8)

    save_asset_pair("tex_roof_tile_albedo_ao.png", rgba_alb, {"res": res, "cols": n_cols, "rows": n_rows}, "world_3d_tex", "1024x1024 Song-Ming Curved Clay Roof Tiles Albedo + Cavity AO", registry)
    save_asset_pair("tex_roof_tile_norm_mask.png", rgba_nrm, {"res": res, "channels": "RG=tangent_normal, B=moss, A=roughness"}, "world_3d_tex", "1024x1024 Song-Ming Curved Clay Roof Tiles Tangent Normal + Roughness", registry)


def build_plaster_timber_thatch(registry: list[dict]) -> None:
    # 1. Weathered Xuan-Paper Whitewash Plaster Wall + Eave Water Stains + Ashlar Plinth (1024x1024)
    res = 1024
    yy, xx = np.meshgrid(np.linspace(0.0, 1.0, res, endpoint=False), np.linspace(0.0, 1.0, res, endpoint=False), indexing="ij")
    trowel = tileable_fbm(res, 12, 4, 5009)
    fine_lime = tileable_fbm(res, 48, 3, 5039)
    drip_streaks = tileable_fbm(res, 24, 4, 5077)
    # Stretch drip streaks vertically for authentic rainwater runoff under eaves & above plinth
    drip_v = ndimage.zoom(drip_streaks[:256, :], (4.0, 1.0), order=1)[:res, :res]

    eave_damp = np.exp(-yy / 0.16) * (0.45 + 0.55 * drip_v)
    base_damp = np.exp(-np.maximum(0.0, 0.82 - yy) / 0.11) * (0.40 + 0.60 * drip_v) * (yy <= 0.82)

    # Warm Xuan-paper lime plaster (matches Master A warm ivory-parchment walls!)
    lime_hi = np.array([0.84, 0.81, 0.74], dtype=np.float32)
    lime_mid = np.array([0.76, 0.73, 0.66], dtype=np.float32)
    stain_col = np.array([0.55, 0.53, 0.47], dtype=np.float32)

    wall_rgb = lime_mid[None, None, :] + (lime_hi - lime_mid)[None, None, :] * (0.35 + 0.50 * trowel[:, :, None] + 0.15 * fine_lime[:, :, None])
    stain_w = np.clip(eave_damp * 0.58 + base_damp * 0.42, 0.0, 0.72)
    wall_rgb = wall_rgb * (1.0 - stain_w[:, :, None]) + stain_col[None, None, :] * stain_w[:, :, None]
    wall_h = 0.55 + 0.12 * trowel + 0.06 * fine_lime - 0.08 * stain_w

    # Bottom 18% (yy >= 0.82): Chamfered Ashlar Bluestone Plinth (青石错缝勒脚墙裙)
    is_plinth = (yy >= 0.82).astype(np.float32)
    py = np.clip((yy - 0.82) / 0.18, 0.0, 0.9999) * 3.0
    p_row = np.floor(py).astype(np.int32)
    pfy = py - np.floor(py)
    px = xx * 8.0 + (p_row % 2) * 0.5
    p_col = np.floor(px).astype(np.int32) % 8
    pfx = px - np.floor(px)
    pedge = np.minimum(np.minimum(pfx, 1.0 - pfx) * 1.6, np.minimum(pfy, 1.0 - pfy))
    pmortar = 1.0 - np.clip((pedge - 0.04) / 0.05, 0.0, 1.0)
    pbevel = np.clip((pedge - 0.03) / 0.11, 0.0, 1.0)

    rng = np.random.default_rng(5113)
    blk_v = rng.uniform(0.0, 1.0, size=(4, 8)).astype(np.float32)[p_row % 4, p_col]
    stone_c = np.array([0.36, 0.39, 0.40], dtype=np.float32) * (0.84 + 0.28 * blk_v[:, :, None]) * (0.94 + 0.12 * fine_lime[:, :, None])
    mortar_c = np.array([0.17, 0.19, 0.20], dtype=np.float32)
    plinth_rgb = stone_c * (1.0 - pmortar[:, :, None]) + mortar_c[None, None, :] * pmortar[:, :, None]
    plinth_h = 0.62 + 0.28 * pbevel * (1.0 - pmortar * 0.8) + 0.05 * fine_lime

    rgb = wall_rgb * (1.0 - is_plinth[:, :, None]) + plinth_rgb * is_plinth[:, :, None]
    h_all = wall_h * (1.0 - is_plinth) + plinth_h * is_plinth
    nx, ny, _ = height_to_tangent_normal(h_all, strength=5.5)
    ao = bake_cavity_ao(h_all, sigmas=(2.0, 6.0, 14.0), strength=2.0)
    ao *= (1.0 - 0.24 * np.exp(-yy / 0.06)) # Eave soffit crease AO

    rgba_alb = np.concatenate([np.clip(rgb * 255.0, 0, 255), np.clip(ao[:, :, None] * 255.0, 0, 255)], axis=-1).astype(np.uint8)
    rgba_nrm = np.stack([
        np.clip((nx * 0.5 + 0.5) * 255.0, 0, 255),
        np.clip((ny * 0.5 + 0.5) * 255.0, 0, 255),
        np.clip(is_plinth * pmortar * 255.0, 0, 255),
        np.clip((0.88 - 0.16 * is_plinth) * 255.0, 0, 255),
    ], axis=-1).astype(np.uint8)
    save_asset_pair("tex_plaster_wall_albedo_ao.png", rgba_alb, {"res": res}, "world_3d_tex", "1024x1024 Jiangnan Xuan Whitewash Wall & Ashlar Plinth Albedo + AO", registry)
    save_asset_pair("tex_plaster_wall_norm_mask.png", rgba_nrm, {"res": res}, "world_3d_tex", "1024x1024 Jiangnan Xuan Whitewash Wall & Ashlar Plinth Normal + Mask", registry)

    # 2. Aged Cedar Timber Grain (512x512)
    r5 = 512
    y5, x5 = np.meshgrid(np.linspace(0.0, 1.0, r5, endpoint=False), np.linspace(0.0, 1.0, r5, endpoint=False), indexing="ij")
    warp = tileable_fbm(r5, 6, 4, 5209)
    pores = tileable_fbm(r5, 48, 2, 5233)
    rings = 0.5 + 0.5 * np.sin((x5 * 14.0 + warp * 2.4) * 2.0 * math.pi)
    wood_dark = np.array([0.24, 0.16, 0.11], dtype=np.float32)
    wood_warm = np.array([0.44, 0.30, 0.19], dtype=np.float32)
    t_w = np.clip(0.32 + 0.44 * rings + 0.24 * warp - 0.08 * pores, 0.0, 1.0)
    w_rgb = wood_dark[None, None, :] * (1.0 - t_w[:, :, None]) + wood_warm[None, None, :] * t_w[:, :, None]
    w_h = 0.5 + 0.30 * rings - 0.15 * pores
    rgba_wood = np.concatenate([np.clip(w_rgb * 255.0, 0, 255), np.clip(w_h[:, :, None] * 255.0, 0, 255)], axis=-1).astype(np.uint8)
    save_asset_pair("tex_cedar_timber_albedo_norm.png", rgba_wood, {"res": r5}, "world_3d_tex", "512x512 Aged Cedar Timber Growth-Ring Albedo + Pore Height", registry)

    # 3. Layered Golden-Ochre Reed Thatch + Bamboo Poles (512x512)
    reed_coarse = tileable_fbm(r5, 24, 3, 5303)
    reed_strands = 0.5 + 0.5 * np.sin((x5 * 96.0 + reed_coarse * 1.8) * 2.0 * math.pi)
    tier_v = (y5 * 4.0) % 1.0
    tier_lip = np.clip(tier_v / 0.14, 0.0, 1.0)
    # Horizontal bamboo binding pole at tier_v ~ 0.22
    pole_mask = np.exp(-((tier_v - 0.20) / 0.032) ** 2)
    straw_lo = np.array([0.38, 0.31, 0.19], dtype=np.float32)
    straw_hi = np.array([0.66, 0.56, 0.36], dtype=np.float32)
    bamboo_pole_c = np.array([0.52, 0.46, 0.28], dtype=np.float32)
    th_t = np.clip(0.25 + 0.38 * reed_coarse + 0.25 * reed_strands + 0.18 * tier_lip, 0.0, 1.0)
    th_rgb = straw_lo[None, None, :] * (1.0 - th_t[:, :, None]) + straw_hi[None, None, :] * th_t[:, :, None]
    th_rgb = th_rgb * (1.0 - pole_mask[:, :, None] * 0.7) + bamboo_pole_c[None, None, :] * (pole_mask[:, :, None] * 0.7)
    th_rgb *= (1.0 - 0.22 * np.clip((y5 - 0.78) / 0.22, 0.0, 1.0))[:, :, None]
    th_h = np.clip(0.35 + 0.28 * reed_strands + 0.25 * tier_lip + 0.20 * pole_mask, 0.0, 1.0)
    rgba_th = np.concatenate([np.clip(th_rgb * 255.0, 0, 255), np.clip(th_h[:, :, None] * 255.0, 0, 255)], axis=-1).astype(np.uint8)
    save_asset_pair("tex_thatch_albedo_norm.png", rgba_th, {"res": r5}, "world_3d_tex", "512x512 Layered Reed Thatch & Bamboo Binding Poles Albedo + Height", registry)


def build_vector_carvings(registry: list[dict]) -> None:
    res = 512
    # 1. Vector-Drawn Song-Ming 步步锦 Lattice Window + Warm Candle-Lit Xuan Paper (512x512)
    paper = Image.new("RGBA", (res, res), (0, 0, 0, 255))
    y_idx, x_idx = np.meshgrid(np.linspace(0.0, 1.0, res), np.linspace(0.0, 1.0, res), indexing="ij")
    fiber = tileable_fbm(res, 24, 3, 6007)
    # Warm radial candle glow from lower-center indoor lantern
    glow = np.exp(-(((x_idx - 0.5) / 0.48) ** 2 + ((y_idx - 0.58) / 0.52) ** 2))
    p_lo = np.array([0.66, 0.57, 0.42], dtype=np.float32)
    p_hi = np.array([0.88, 0.73, 0.48], dtype=np.float32)
    p_rgb = p_lo[None, None, :] + (p_hi - p_lo)[None, None, :] * np.clip(glow * 0.85 + fiber * 0.15, 0.0, 1.0)[:, :, None]
    paper = Image.fromarray(np.concatenate([np.clip(p_rgb * 255.0, 0, 255), np.full((res, res, 1), 255.0)], axis=-1).astype(np.uint8), "RGBA")

    frame_mask = Image.new("L", (res, res), 0)
    df = ImageDraw.Draw(frame_mask)
    # Outer heavy stile & rail
    df.rectangle([0, 0, res - 1, res - 1], outline=255, width=34)
    df.rectangle([34, 34, res - 35, res - 35], outline=200, width=8)
    # Step-by-step brocade (步步锦) symmetrical mullions
    for pos in [128, 256, 384]:
        df.line([(pos, 34), (pos, res - 35)], fill=255, width=10)
        df.line([(34, pos), (res - 35, pos)], fill=255, width=10)
    # Center octagonal Haitang medallion
    oct_pts = [(216, 156), (296, 156), (356, 216), (356, 296), (296, 356), (216, 356), (156, 296), (156, 216)]
    df.polygon(oct_pts, outline=255, width=12)
    # Corner fretwork brackets
    for sx in [1, -1]:
        for sy in [1, -1]:
            cx = 256 + sx * 160
            cy = 256 + sy * 160
            df.rectangle([cx - 32, cy - 32, cx + 32, cy + 32], outline=255, width=9)

    f_arr = np.asarray(frame_mask, dtype=np.float32) / 255.0
    f_soft = ndimage.gaussian_filter(f_arr, sigma=1.2)
    wood_c = np.array([0.21, 0.13, 0.09], dtype=np.float32)[None, None, :] * (0.88 + 0.24 * fiber[:, :, None])
    win_rgb = p_rgb * (1.0 - f_arr[:, :, None]) + wood_c * f_arr[:, :, None]
    # Frame shadow onto paper
    win_rgb *= (1.0 - 0.22 * np.clip(f_soft - f_arr, 0.0, 1.0)[:, :, None])
    emit_a = (1.0 - f_arr) * np.clip(0.35 + 0.65 * glow, 0.0, 1.0)
    rgba_win = np.concatenate([np.clip(win_rgb * 255.0, 0, 255), np.clip(emit_a[:, :, None] * 255.0, 0, 255)], axis=-1).astype(np.uint8)
    save_asset_pair("tex_lattice_window_albedo_emit.png", rgba_win, {"res": res, "style": "bubujin_haitang_vector"}, "world_3d_tex", "512x512 Vector-Drawn Song-Ming Bubujin Lattice Window + Candle Glow Mask", registry)

    # 2. Vector-Drawn Double-Leaf Geshan Carved Door + Gilt Brass Knockers (512x512)
    door_im = Image.new("RGB", (res, res), (56, 36, 24))
    dd = ImageDraw.Draw(door_im)
    relief = Image.new("L", (res, res), 140)
    dr = ImageDraw.Draw(relief)
    for leaf in range(2):
        x0 = leaf * 256
        x1 = x0 + 255
        # Outer leaf stile
        dd.rectangle([x0 + 4, 6, x1 - 4, res - 7], fill=(74, 48, 32), outline=(38, 24, 16), width=14)
        dr.rectangle([x0 + 4, 6, x1 - 4, res - 7], fill=175, outline=85, width=14)
        # Upper lattice heart (格心, y: 28..236)
        dd.rectangle([x0 + 24, 28, x1 - 24, 236], fill=(96, 74, 52), outline=(44, 28, 18), width=8)
        dr.rectangle([x0 + 24, 28, x1 - 24, 236], fill=125, outline=195, width=8)
        for gx in range(x0 + 58, x1 - 28, 48):
            dd.line([(gx, 28), (gx, 236)], fill=(48, 31, 20), width=7)
            dr.line([(gx, 28), (gx, 236)], fill=205, width=7)
        for gy in range(62, 234, 42):
            dd.line([(x0 + 24, gy), (x1 - 24, gy)], fill=(48, 31, 20), width=7)
            dr.line([(x0 + 24, gy), (x1 - 24, gy)], fill=205, width=7)
        # Waist carved floral panel (绦环板, y: 250..324)
        dd.rectangle([x0 + 24, 250, x1 - 24, 324], fill=(82, 54, 35), outline=(42, 26, 17), width=7)
        dd.ellipse([x0 + 78, 262, x1 - 78, 312], fill=(108, 72, 46), outline=(52, 34, 22), width=5)
        dr.ellipse([x0 + 78, 262, x1 - 78, 312], fill=220, outline=110, width=5)
        # Lower apron panel (裙板, y: 338..490)
        dd.rectangle([x0 + 24, 338, x1 - 24, 490], fill=(70, 45, 30), outline=(40, 25, 16), width=8)
        dd.rectangle([x0 + 40, 354, x1 - 40, 474], outline=(92, 62, 42), width=5)
        dr.rectangle([x0 + 40, 354, x1 - 40, 474], outline=210, width=5)

    # Center seam & dual gilt-brass beast-mask knockers (铺首门环)
    dd.line([(256, 0), (256, res)], fill=(22, 14, 10), width=6)
    dr.line([(256, 0), (256, res)], fill=30, width=6)
    for kx in [222, 290]:
        ky = 286
        dd.polygon([(kx, ky - 22), (kx + 20, ky), (kx, ky + 22), (kx - 20, ky)], fill=(176, 142, 72), outline=(92, 70, 32))
        dd.ellipse([kx - 16, ky + 4, kx + 16, ky + 38], outline=(196, 160, 84), width=6)
        dr.ellipse([kx - 16, ky + 4, kx + 16, ky + 38], outline=250, width=6)

    d_rgb = (np.asarray(door_im, dtype=np.float32) / 255.0) * (0.92 + 0.16 * fiber[:, :, None])
    d_rel = np.asarray(relief, dtype=np.float32) / 255.0
    rgba_door = np.concatenate([np.clip(d_rgb * 255.0, 0, 255), np.clip(d_rel[:, :, None] * 255.0, 0, 255)], axis=-1).astype(np.uint8)
    save_asset_pair("tex_geshan_door_albedo_norm.png", rgba_door, {"res": res, "style": "geshan_double_door_vector"}, "world_3d_tex", "512x512 Vector-Drawn Song-Ming Geshan Carved Door & Brass Knockers", registry)

    # 3. Vector-Drawn Archaic Bronze Cloud-Thunder Motif + Verdigris Patina (512x512)
    brz_im = Image.new("L", (res, res), 90)
    db = ImageDraw.Draw(brz_im)
    # Horizontal raised Taotie / bowstring bands + spiral cloud-thunder (云雷纹) meanders
    for by in [48, 196, 260, 408]:
        db.line([(0, by), (res, by)], fill=235, width=12)
    for cell_y in [76, 288]:
        for cell_x in range(8, res, 64):
            db.rectangle([cell_x, cell_y, cell_x + 52, cell_y + 96], outline=220, width=6)
            db.rectangle([cell_x + 12, cell_y + 14, cell_x + 40, cell_y + 82], outline=195, width=5)
            db.line([(cell_x + 26, cell_y + 28), (cell_x + 26, cell_y + 68)], fill=215, width=5)

    b_rel = ndimage.gaussian_filter(np.asarray(brz_im, dtype=np.float32) / 255.0, sigma=0.8)
    patina_n = tileable_fbm(res, 10, 4, 6113)
    bronze_dark = np.array([0.22, 0.17, 0.11], dtype=np.float32)
    bronze_gilt = np.array([0.58, 0.47, 0.26], dtype=np.float32)
    verdigris = np.array([0.21, 0.39, 0.33], dtype=np.float32)
    b_rgb = bronze_dark[None, None, :] * (1.0 - b_rel[:, :, None]) + bronze_gilt[None, None, :] * b_rel[:, :, None]
    verd_w = (1.0 - b_rel) * np.clip((patina_n - 0.44) * 2.1, 0.0, 1.0) * 0.62
    b_rgb = b_rgb * (1.0 - verd_w[:, :, None]) + verdigris[None, None, :] * verd_w[:, :, None]
    rgba_brz = np.concatenate([np.clip(b_rgb * 255.0, 0, 255), np.clip(b_rel[:, :, None] * 255.0, 0, 255)], axis=-1).astype(np.uint8)
    save_asset_pair("tex_bronze_motif_albedo_norm.png", rgba_brz, {"res": res, "style": "yunlei_bronze_vector"}, "world_3d_tex", "512x512 Vector-Drawn Archaic Bronze Yunlei Relief & Verdigris Patina", registry)


def _draw_botanical_leaf_poly(draw: ImageDraw.ImageDraw, base: tuple[float, float], angle: float, length: float, width: float, col_lit: tuple[int, int, int], col_shd: tuple[int, int, int], col_vein: tuple[int, int, int], bend: float = 0.0) -> None:
    dx, dy = math.cos(angle), math.sin(angle)
    px, py = -dy, dx
    steps = 10
    left_pts = []
    right_pts = []
    spine_pts = []
    for i in range(steps + 1):
        t = i / float(steps)
        c_off = bend * length * (t * (1.0 - t) * 0.9 + t * t * 0.22)
        prof = math.sin((t ** 0.80) * math.pi)
        hw = width * 0.5 * prof
        cx = base[0] + dx * length * t + px * c_off
        cy = base[1] + dy * length * t + py * c_off
        spine_pts.append((cx, cy))
        left_pts.append((cx + px * hw, cy + py * hw))
        right_pts.append((cx - px * hw, cy - py * hw))
    # Two-sided leaf shading along midrib (zero thick black cartoon border!)
    poly_l = spine_pts + list(reversed(left_pts))
    poly_r = spine_pts + list(reversed(right_pts))
    draw.polygon(poly_l, fill=(*col_lit, 255))
    draw.polygon(poly_r, fill=(*col_shd, 255))
    draw.line(spine_pts[:8], fill=(*col_vein, 235), width=max(1, int(round(width * 0.09))))


def build_dilated_foliage_sheets(registry: list[dict]) -> None:
    res = 512
    # 1. Camphor Botanical Cluster (512x512, fine Song-Ming 夹叶/小樟叶 twigs + dilated RGB!)
    im_c = Image.new("RGBA", (res, res), (0, 0, 0, 0))
    dc = ImageDraw.Draw(im_c)
    rng = np.random.default_rng(7001)
    # Fine forked dark-bark sub-twigs inside cluster
    twig_segs = [
        ((256, 468), (252, 248), 7),
        ((254, 360), (132, 238), 5),
        ((254, 336), (382, 232), 5),
        ((186, 292), (104, 178), 4),
        ((322, 282), (408, 172), 4),
        ((252, 252), (196, 132), 4),
        ((252, 252), (316, 128), 4),
    ]
    for p0, p1, w_t in twig_segs:
        dc.line([p0, p1], fill=(54, 42, 33, 245), width=w_t)

    lobes = [
        (124, 214, -2.35), (388, 208, -0.78), (202, 146, -1.82), (312, 142, -1.32),
        (168, 296, -2.62), (346, 292, -0.52), (256, 218, -1.57), (256, 118, -1.57),
    ]
    # Muted scholarly Song-Ming mineral olive-slate greens (zero cartoon grass-green!)
    palettes = [
        ((42, 58, 46), (32, 45, 36), (56, 74, 58)),
        ((58, 78, 60), (45, 62, 48), (74, 96, 74)),
        ((76, 98, 74), (60, 80, 60), (94, 118, 88)),
    ]
    for layer_idx, (c_lit, c_shd, c_vein) in enumerate(palettes):
        n_per_lobe = 24 if layer_idx < 2 else 16
        for lx, ly, main_a in lobes:
            for i in range(n_per_lobe):
                spread = (i / max(1, n_per_lobe - 1) - 0.5) * 2.85 + float(rng.uniform(-0.28, 0.28))
                ang = main_a + spread
                r_off = float(rng.uniform(8.0, 62.0)) * (1.0 - 0.10 * layer_idx)
                bx = lx + math.cos(ang) * r_off + float(rng.uniform(-12.0, 12.0))
                by = ly + math.sin(ang) * r_off + float(rng.uniform(-10.0, 10.0))
                llen = float(rng.uniform(28.0, 46.0)) * (1.0 - 0.08 * layer_idx)
                lw = float(rng.uniform(13.0, 19.5)) * (1.0 - 0.06 * layer_idx)
                _draw_botanical_leaf_poly(dc, (bx, by), ang, llen, lw, c_lit, c_shd, c_vein, float(rng.uniform(-0.22, 0.22)))

    im_c = im_c.filter(ImageFilter.SMOOTH)
    arr_c = dilate_rgba_colors(np.asarray(im_c, dtype=np.float32) / 255.0)
    save_asset_pair("tex_foliage_camphor_512.png", np.clip(arr_c * 255.0, 0, 255).astype(np.uint8), {"res": res, "dilated_rgb": True, "scale": "fine_song_micro_leaf"}, "world_3d_tex", "512x512 RGB-Dilated Song-Ming Camphor Fine Leaf Cluster", registry)

    # 2. Xiaoxiang Bamboo Sprig (512x512, 個/介-shaped sword leaves in muted mineral jade-olive, dilated RGB!)
    im_b = Image.new("RGBA", (res, res), (0, 0, 0, 0))
    dbm = ImageDraw.Draw(im_b)
    dbm.line([(256, 48), (248, 250)], fill=(62, 78, 58, 250), width=6)
    dbm.line([(252, 136), (142, 248)], fill=(62, 78, 58, 245), width=5)
    dbm.line([(250, 152), (368, 256)], fill=(62, 78, 58, 245), width=5)

    hubs = [
        ((146, 240), [1.06, 1.38, 1.70, 2.04, 2.38, 1.54]),
        ((364, 248), [0.76, 1.08, 1.40, 1.74, 2.06, 1.24]),
        ((248, 224), [0.94, 1.24, 1.56, 1.88, 2.20, 1.42]),
        ((202, 152), [1.80, 2.14, 2.48, 1.96]),
        ((306, 164), [0.64, 0.94, 1.26, 0.80]),
    ]
    for (hx, hy), angs in hubs:
        for ai, a_rad in enumerate(angs):
            lit_b = (72, 98, 74) if (ai % 2 == 0) else (56, 78, 60)
            shd_b = (44, 62, 48) if (ai % 2 == 0) else (36, 52, 40)
            vein_b = (94, 120, 92)
            llen = 162.0 if ai in (1, 2) else 128.0
            bend = 0.14 if math.cos(a_rad) >= 0.0 else -0.14
            _draw_botanical_leaf_poly(dbm, (hx, hy), a_rad, llen, 22.0, lit_b, shd_b, vein_b, bend)

    im_b = im_b.filter(ImageFilter.SMOOTH)
    arr_b = dilate_rgba_colors(np.asarray(im_b, dtype=np.float32) / 255.0)
    save_asset_pair("tex_foliage_bamboo_512.png", np.clip(arr_b * 255.0, 0, 255).astype(np.uint8), {"res": res, "dilated_rgb": True}, "world_3d_tex", "512x512 RGB-Dilated Song-Ming Bamboo Sprig", registry)

    # 3. Jiangnan Weeping Willow Fronds (512x512, muted misty olive-celadon willow, dilated RGB!)
    im_w = Image.new("RGBA", (res, res), (0, 0, 0, 0))
    dw = ImageDraw.Draw(im_w)
    rng_w = np.random.default_rng(7057)
    for si in range(11):
        sx0 = 42.0 + si * 43.0 + float(rng_w.uniform(-7.0, 7.0))
        sway = math.sin(si * 0.75 + 0.4) * 34.0 + 12.0
        slen = float(rng_w.uniform(360.0, 468.0))
        prev = (sx0, 16.0)
        for seg in range(1, 12):
            tf = seg / 11.0
            cur = (sx0 + sway * tf * tf, 16.0 + slen * tf)
            dw.line([prev, cur], fill=(64, 82, 60, 240), width=max(2, int(round(4.0 * (1.0 - 0.55 * tf)))))
            for sgn in [-1.0, 1.0]:
                ang = math.atan2(0.90, sgn * 0.42 + 0.06)
                lit_w = (78, 104, 76) if ((si + seg) % 2 == 0) else (64, 88, 66)
                shd_w = (48, 68, 52)
                _draw_botanical_leaf_poly(dw, prev, ang, float(rng_w.uniform(40.0, 58.0)), 11.5, lit_w, shd_w, (98, 124, 94), sgn * 0.16)
            prev = cur

    im_w = im_w.filter(ImageFilter.SMOOTH)
    arr_w = dilate_rgba_colors(np.asarray(im_w, dtype=np.float32) / 255.0)
    save_asset_pair("tex_foliage_willow_512.png", np.clip(arr_w * 255.0, 0, 255).astype(np.uint8), {"res": res, "dilated_rgb": True}, "world_3d_tex", "512x512 RGB-Dilated Jiangnan Weeping Willow Fronds", registry)


def update_manifest(registry: list[dict]) -> None:
    with open(MANIFEST_PATH, "r", encoding="utf-8") as fh:
        doc = json.load(fh)
    by_path = {e["path"]: e for e in doc.get("assets", [])}
    for entry in registry:
        by_path[entry["path"]] = entry
    doc["assets"] = [by_path[k] for k in sorted(by_path.keys())]
    doc["updated_at"] = str(date.today())
    with open(MANIFEST_PATH, "w", encoding="utf-8") as fh:
        json.dump(doc, fh, ensure_ascii=False, indent=2)
        fh.write("\n")


def main() -> int:
    registry: list[dict] = []
    build_gobo_and_macro(registry)
    build_bluestone_slabs(registry)
    build_roof_tiles(registry)
    build_plaster_timber_thatch(registry)
    build_vector_carvings(registry)
    build_dilated_foliage_sheets(registry)
    update_manifest(registry)
    print(f"Built and registered {len(registry)} high-res multi-channel 3D textures.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
