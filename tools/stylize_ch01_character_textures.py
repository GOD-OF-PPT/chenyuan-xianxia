#!/usr/bin/env python3
"""Offline PR-4 (O7 / AB-18) Gongbi Texture Stylization & In-Place GLB Repacker for Chapter 1.

Strictly complies with AGENTS.md, 20-art-bible.md (AB-18), and 30-tech-architecture-godot.md (TA-13):
1. Reads untouched 4K masters strictly read-only from `assets_src/`;
2. Performs edge-preserving Song-Ming Gongbi flat-wash smoothing, cavity/crease ink-wash shading
   (分染墨晕, skin-protected), mineral-pigment saturation guarding, and subtle Xuan-paper micro-grain;
3. Repacks ONLY embedded image `bufferView` entries inside the 20 runtime `.glb` files
   (13 characters/enemies/pets + 7 handheld weapons/dorsal props), preserving 100% of mesh/skin/
   morph/animation bytes, 48/48 watertightness, `asset.generator="Tripo"`, and all `asset.extras`
   (`AIGC`, `batch_animation_cleanup`, `runtime_pipeline`);
4. Updates `docs/asset-manifest.json` SHA-256 & provenance notes for all 20 runtime GLBs.
"""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import hashlib
import io
import json
import math
from pathlib import Path
import struct
import sys
from typing import Any

from PIL import Image, ImageChops, ImageEnhance, ImageFilter

REPO_ROOT = Path(__file__).resolve().parent.parent
MANIFEST_PATH = REPO_ROOT / "docs" / "asset-manifest.json"

# 13 characters/enemies/pets + 7 weapons/dorsal props = 20 runtime GLBs
ASSETS: list[dict[str, Any]] = [
    # --- 13 Characters / Enemies / Pets ---
    {
        "slug": "gu_changqing",
        "kind": "hero",
        "src_glb": "assets_src/characters/gu_changqing/tripo-20261203/gu_changqing_source.glb",
        "run_glb": "project/assets/models/characters/gu_changqing.glb",
        "target_dim": 2048,
        "crease_strength": 0.12,
        "sat_cap": 0.68,
        "smooth_radius": 1.15,
        "grain_amp": 2.0,
    },
    {
        "slug": "shen_qinghe",
        "kind": "hero",
        "src_glb": "assets_src/tripo-batch-20261203-01/04-shen_qinghe/shen_qinghe_source.glb",
        "run_glb": "project/assets/models/characters/shen_qinghe.glb",
        "target_dim": 1024,
        "crease_strength": 0.11,
        "sat_cap": 0.66,
        "smooth_radius": 1.05,
        "grain_amp": 2.0,
    },
    {
        "slug": "pei_zhao",
        "kind": "hero",
        "src_glb": "assets_src/tripo-batch-20261203-01/06-pei_zhao/pei_zhao_source.glb",
        "run_glb": "project/assets/models/characters/pei_zhao.glb",
        "target_dim": 1024,
        "crease_strength": 0.12,
        "sat_cap": 0.66,
        "smooth_radius": 1.05,
        "grain_amp": 2.0,
    },
    {
        "slug": "npc_elder",
        "kind": "npc",
        "src_glb": "assets_src/tripo-batch-20261203-01/17-npc_elder/npc_elder_source.glb",
        "run_glb": "project/assets/models/characters/npc_elder.glb",
        "target_dim": 768,
        "crease_strength": 0.13,
        "sat_cap": 0.62,
        "smooth_radius": 1.00,
        "grain_amp": 2.2,
    },
    {
        "slug": "npc_peddler",
        "kind": "npc",
        "src_glb": "assets_src/tripo-batch-20261203-01/18-npc_peddler/npc_peddler_source.glb",
        "run_glb": "project/assets/models/characters/npc_peddler.glb",
        "target_dim": 768,
        "crease_strength": 0.13,
        "sat_cap": 0.62,
        "smooth_radius": 1.00,
        "grain_amp": 2.2,
    },
    {
        "slug": "npc_steward_zhou",
        "kind": "npc",
        "src_glb": "assets_src/tripo-batch-20261203-01/19-npc_steward_zhou/npc_steward_zhou_source.glb",
        "run_glb": "project/assets/models/characters/npc_steward_zhou.glb",
        "target_dim": 768,
        "crease_strength": 0.13,
        "sat_cap": 0.64,
        "smooth_radius": 1.00,
        "grain_amp": 2.2,
    },
    {
        "slug": "boss_mist_wolf_king",
        "kind": "beast",
        "src_glb": "assets_src/tripo-batch-20261203-01/08-boss_mist_wolf_king/boss_mist_wolf_king_source.glb",
        "run_glb": "project/assets/models/enemies/boss_mist_wolf_king.glb",
        "target_dim": 1024,
        "crease_strength": 0.16,
        "sat_cap": 0.66,
        "smooth_radius": 1.00,
        "grain_amp": 2.2,
    },
    {
        "slug": "enemy_rot_wolf",
        "kind": "beast",
        "src_glb": "assets_src/tripo-batch-20261203-01/09-enemy_rot_wolf/enemy_rot_wolf_source.glb",
        "run_glb": "project/assets/models/enemies/enemy_rot_wolf.glb",
        "target_dim": 768,
        "crease_strength": 0.15,
        "sat_cap": 0.64,
        "smooth_radius": 0.95,
        "grain_amp": 2.0,
    },
    {
        "slug": "enemy_rogue_cultivator",
        "kind": "enemy",
        "src_glb": "assets_src/tripo-batch-20261203-01/10-enemy_rogue_cultivator/enemy_rogue_cultivator_source.glb",
        "run_glb": "project/assets/models/enemies/enemy_rogue_cultivator.glb",
        "target_dim": 768,
        "crease_strength": 0.14,
        "sat_cap": 0.64,
        "smooth_radius": 1.00,
        "grain_amp": 2.0,
    },
    {
        "slug": "enemy_miasma_shaman",
        "kind": "enemy",
        "src_glb": "assets_src/tripo-batch-20261203-01/12-enemy_miasma_shaman/enemy_miasma_shaman_source.glb",
        "run_glb": "project/assets/models/enemies/enemy_miasma_shaman.glb",
        "target_dim": 768,
        "crease_strength": 0.15,
        "sat_cap": 0.66,
        "smooth_radius": 1.00,
        "grain_amp": 2.0,
    },
    {
        "slug": "enemy_wood_golem",
        "kind": "golem",
        "src_glb": "assets_src/tripo-batch-20261203-01/14-enemy_wood_golem/enemy_wood_golem_source.glb",
        "run_glb": "project/assets/models/enemies/enemy_wood_golem.glb",
        "target_dim": 768,
        "crease_strength": 0.17,
        "sat_cap": 0.64,
        "smooth_radius": 0.95,
        "grain_amp": 2.4,
    },
    {
        "slug": "pet_fire_fox",
        "kind": "pet",
        "src_glb": "assets_src/tripo-batch-20261203-01/15-pet_fire_fox/pet_fire_fox_source.glb",
        "run_glb": "project/assets/models/pets/pet_fire_fox.glb",
        "target_dim": 768,
        "crease_strength": 0.12,
        "sat_cap": 0.70,
        "smooth_radius": 0.95,
        "grain_amp": 1.8,
    },
    {
        "slug": "pet_spirit_turtle",
        "kind": "pet",
        "src_glb": "assets_src/tripo-batch-20261203-01/16-pet_spirit_turtle/pet_spirit_turtle_source.glb",
        "run_glb": "project/assets/models/pets/pet_spirit_turtle.glb",
        "target_dim": 768,
        "crease_strength": 0.15,
        "sat_cap": 0.66,
        "smooth_radius": 0.95,
        "grain_amp": 2.0,
    },
    # --- 7 Handheld Weapons & Dorsal Props ---
    {
        "slug": "wpn_gu_qingfeng_sword",
        "kind": "weapon",
        "src_glb": "assets_src/tripo-batch-20261203-01/01-wpn_gu_qingfeng_sword/wpn_gu_qingfeng_sword_source.glb",
        "run_glb": "project/assets/models/weapons/wpn_gu_qingfeng_sword.glb",
        "target_dim": 512,
        "crease_strength": 0.15,
        "sat_cap": 0.64,
        "smooth_radius": 0.85,
        "grain_amp": 1.5,
    },
    {
        "slug": "wpn_gu_scabbard",
        "kind": "weapon",
        "src_glb": "assets_src/tripo-batch-20261203-01/02-wpn_gu_scabbard/wpn_gu_scabbard_source.glb",
        "run_glb": "project/assets/models/weapons/wpn_gu_scabbard.glb",
        "target_dim": 512,
        "crease_strength": 0.15,
        "sat_cap": 0.64,
        "smooth_radius": 0.85,
        "grain_amp": 1.5,
    },
    {
        "slug": "prop_gu_broken_jade_box",
        "kind": "prop",
        "src_glb": "assets_src/tripo-batch-20261203-01/03-prop_gu_broken_jade_box/prop_gu_broken_jade_box_source.glb",
        "run_glb": "project/assets/models/props/prop_gu_broken_jade_box.glb",
        "target_dim": 512,
        "crease_strength": 0.15,
        "sat_cap": 0.66,
        "smooth_radius": 0.85,
        "grain_amp": 1.6,
    },
    {
        "slug": "prop_shen_herb_basket",
        "kind": "prop",
        "src_glb": "assets_src/tripo-batch-20261203-01/05-prop_shen_herb_basket/prop_shen_herb_basket_source.glb",
        "run_glb": "project/assets/models/props/prop_shen_herb_basket.glb",
        "target_dim": 512,
        "crease_strength": 0.14,
        "sat_cap": 0.64,
        "smooth_radius": 0.85,
        "grain_amp": 1.8,
    },
    {
        "slug": "wpn_pei_frost_blade",
        "kind": "weapon",
        "src_glb": "assets_src/tripo-batch-20261203-01/07-wpn_pei_frost_blade/wpn_pei_frost_blade_source.glb",
        "run_glb": "project/assets/models/weapons/wpn_pei_frost_blade.glb",
        "target_dim": 512,
        "crease_strength": 0.15,
        "sat_cap": 0.64,
        "smooth_radius": 0.85,
        "grain_amp": 1.5,
    },
    {
        "slug": "wpn_rogue_saber",
        "kind": "weapon",
        "src_glb": "assets_src/tripo-batch-20261203-01/11-wpn_rogue_saber/wpn_rogue_saber_source.glb",
        "run_glb": "project/assets/models/weapons/wpn_rogue_saber.glb",
        "target_dim": 512,
        "crease_strength": 0.16,
        "sat_cap": 0.62,
        "smooth_radius": 0.85,
        "grain_amp": 1.5,
    },
    {
        "slug": "wpn_shaman_staff",
        "kind": "weapon",
        "src_glb": "assets_src/tripo-batch-20261203-01/13-wpn_shaman_staff/wpn_shaman_staff_source.glb",
        "run_glb": "project/assets/models/weapons/wpn_shaman_staff.glb",
        "target_dim": 512,
        "crease_strength": 0.16,
        "sat_cap": 0.66,
        "smooth_radius": 0.85,
        "grain_amp": 1.6,
    },
]

# Song-Ming warm charcoal-ink tone (#2C2623) matching painted backdrop linework
INK_R, INK_G, INK_B = 44.0, 38.0, 35.0


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        while True:
            chunk = fh.read(65536)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def parse_glb(path: Path) -> tuple[dict[str, Any], bytes]:
    raw = path.read_bytes()
    if len(raw) < 20 or raw[:4] != b"glTF":
        raise ValueError(f"Invalid GLB header: {path}")
    json_len, json_type = struct.unpack("<II", raw[12:20])
    if json_type != 0x4E4F534A:
        raise ValueError(f"First chunk is not JSON in {path}")
    gltf = json.loads(raw[20 : 20 + json_len].decode("utf-8"))
    bin_off = 20 + json_len
    bin_len, bin_type = struct.unpack("<II", raw[bin_off : bin_off + 8])
    if bin_type != 0x004E4942:
        raise ValueError(f"Second chunk is not BIN in {path}")
    bin_chunk = raw[bin_off + 8 : bin_off + 8 + bin_len]
    return gltf, bin_chunk


def write_glb(path: Path, gltf: dict[str, Any], bin_chunk: bytes) -> None:
    json_bytes = json.dumps(gltf, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    json_pad = (-len(json_bytes)) % 4
    if json_pad:
        json_bytes += b" " * json_pad
    bin_pad = (-len(bin_chunk)) % 4
    if bin_pad:
        bin_chunk = bin_chunk + (b"\x00" * bin_pad)
    total_len = 12 + 8 + len(json_bytes) + 8 + len(bin_chunk)
    header = struct.pack("<III", 0x46546C67, 2, total_len)
    c0 = struct.pack("<II", len(json_bytes), 0x4E4F534A)
    c1 = struct.pack("<II", len(bin_chunk), 0x004E4942)
    tmp_path = path.with_suffix(".glb.tmp")
    with tmp_path.open("wb") as fh:
        fh.write(header)
        fh.write(c0)
        fh.write(json_bytes)
        fh.write(c1)
        fh.write(bin_chunk)
    tmp_path.replace(path)


def _tex_source_index(gltf: dict[str, Any], tex_idx: int) -> int:
    tex = gltf["textures"][tex_idx]
    if "source" in tex:
        return int(tex["source"])
    ext = tex.get("extensions", {})
    if "EXT_texture_webp" in ext and "source" in ext["EXT_texture_webp"]:
        return int(ext["EXT_texture_webp"]["source"])
    raise KeyError(f"Texture {tex_idx} has no image source")


def _extract_image(gltf: dict[str, Any], bin_chunk: bytes, img_idx: int) -> Image.Image:
    im_def = gltf["images"][img_idx]
    bv = gltf["bufferViews"][int(im_def["bufferView"])]
    off = int(bv.get("byteOffset", 0))
    ln = int(bv["byteLength"])
    return Image.open(io.BytesIO(bin_chunk[off : off + ln])).convert("RGB")


def _material_pbr_image_indices(gltf: dict[str, Any], mat_idx: int = 0) -> dict[str, int]:
    mat = gltf["materials"][mat_idx]
    pbr = mat.get("pbrMetallicRoughness", {})
    out: dict[str, int] = {}
    if "baseColorTexture" in pbr:
        out["albedo"] = _tex_source_index(gltf, int(pbr["baseColorTexture"]["index"]))
    if "normalTexture" in mat:
        out["normal"] = _tex_source_index(gltf, int(mat["normalTexture"]["index"]))
    if "metallicRoughnessTexture" in pbr:
        out["orm"] = _tex_source_index(gltf, int(pbr["metallicRoughnessTexture"]["index"]))
    return out


def _build_xuan_paper_grain(dim: int) -> list[float]:
    """Deterministic subtle horizontal/vertical Xuan-paper fiber modulation in [-1.0, +1.0]."""
    out = [0.0] * (dim * dim)
    inv_d = 1.0 / float(dim)
    for y in range(dim):
        fy = y * inv_d
        row_off = y * dim
        sy1 = math.sin(fy * 190.0)
        sy2 = math.cos(fy * 47.0 + 0.7)
        for x in range(dim):
            fx = x * inv_d
            v = (
                0.45 * math.sin(fx * 165.0 + sy2 * 1.4)
                + 0.35 * sy1 * math.cos(fx * 73.0)
                + 0.20 * math.sin((fx + fy) * 310.0)
            )
            out[row_off + x] = v
    return out


_GRAIN_CACHE: dict[int, list[float]] = {}


def _get_grain(dim: int) -> list[float]:
    g = _GRAIN_CACHE.get(dim)
    if g is None:
        g = _build_xuan_paper_grain(dim)
        _GRAIN_CACHE[dim] = g
    return g


def stylize_gongbi_textures(
    albedo_4k: Image.Image,
    normal_4k: Image.Image | None,
    orm_4k: Image.Image | None,
    spec: dict[str, Any],
) -> tuple[Image.Image, Image.Image | None, Image.Image | None]:
    dim = int(spec["target_dim"])
    crease_strength = float(spec["crease_strength"])
    sat_cap = float(spec["sat_cap"])
    smooth_radius = float(spec["smooth_radius"])
    grain_amp = float(spec["grain_amp"])
    protect_skin = spec["kind"] in ("hero", "npc", "enemy")

    alb = albedo_4k.resize((dim, dim), Image.Resampling.LANCZOS)
    nrm = normal_4k.resize((dim, dim), Image.Resampling.LANCZOS) if normal_4k is not None else None
    orm = orm_4k.resize((dim, dim), Image.Resampling.LANCZOS) if orm_4k is not None else None

    # 1. Edge-preserving Gongbi flat-wash smoothing:
    # Smooth interior fabric/fur planes while keeping eyes, trim, runes & silhouettes razor sharp.
    med = alb.filter(ImageFilter.MedianFilter(size=3))
    wash = med.filter(ImageFilter.GaussianBlur(radius=smooth_radius))
    luma_img = alb.convert("L")
    edge_img = luma_img.filter(ImageFilter.FIND_EDGES).filter(ImageFilter.GaussianBlur(radius=0.75))
    edge_img = ImageEnhance.Contrast(edge_img).enhance(2.2)

    # 2. Gentle cavity/crease ink-wash (分染) + Song-Ming mineral saturation ceiling + Xuan grain
    alb_px = list(alb.get_flattened_data())
    wash_px = list(wash.get_flattened_data())
    edge_px = list(edge_img.get_flattened_data())
    nrm_px = list(nrm.get_flattened_data()) if nrm is not None else None
    orm_px = list(orm.get_flattened_data()) if orm is not None else None
    grain = _get_grain(dim)

    out_alb_bytes = bytearray(dim * dim * 3)
    for i in range(dim * dim):
        ar, ag, ab = alb_px[i]
        wr, wg, wb = wash_px[i]
        # Edge mask: 0 = flat plane (prefer clean Gongbi wash), 1 = detail edge (keep sharp original)
        e_w = min(1.0, edge_px[i] / 72.0)
        # Keep 35% of original high-frequency texture even on flat areas so faces/embroidery never look plastic
        wash_blend = 0.65 * (1.0 - e_w)
        r = ar + (wr - ar) * wash_blend
        g = ag + (wg - ag) * wash_blend
        b = ab + (wb - ab) * wash_blend

        # Skin protection detector (preserves clean warm porcelain complexion on humanoid faces/hands)
        skin_w = 0.0
        if protect_skin and r > 105.0 and (r - b) > 18.0 and (r - g) > 6.0 and b > 45.0:
            skin_w = min(1.0, ((r - b) - 18.0) / 36.0) * min(1.0, (r - 105.0) / 55.0)

        # Crease/fold ink-wash from baked AO (orm.R) + tangent normal tilt
        crease = 0.0
        if orm_px is not None:
            ao_val = orm_px[i][0] / 255.0
            if ao_val < 0.78:
                crease += (0.78 - ao_val) / 0.78
        if nrm_px is not None:
            nx = (nrm_px[i][0] - 128.0) / 128.0
            ny = (nrm_px[i][1] - 128.0) / 128.0
            ndev = math.sqrt(nx * nx + ny * ny)
            if ndev > 0.24:
                crease += min(0.85, (ndev - 0.24) * 1.15)
        if crease > 0.0:
            c_w = min(1.0, crease) * crease_strength * (1.0 - 0.70 * skin_w)
            r = r + (INK_R - r) * c_w
            g = g + (INK_G - g) * c_w
            b = b + (INK_B - b) * c_w

        # Song-Ming mineral pigment saturation ceiling (hue-preserving, zero camo blotches!)
        cmax = max(r, g, b)
        cmin = min(r, g, b)
        if cmax > 12.0:
            sat = (cmax - cmin) / cmax
            if sat > sat_cap:
                luma = 0.299 * r + 0.587 * g + 0.114 * b
                # Smooth compression above sat_cap (gentle knee)
                target_sat = sat_cap + (sat - sat_cap) * 0.28
                scale = target_sat / sat
                r = luma + (r - luma) * scale
                g = luma + (g - luma) * scale
                b = luma + (b - luma) * scale

        # Subtle Xuan-paper fiber modulation (excluded from facial skin)
        if grain_amp > 0.0 and skin_w < 0.4:
            g_delta = grain[i] * grain_amp * (1.0 - skin_w)
            r += g_delta
            g += g_delta * 0.98
            b += g_delta * 0.94

        o = i * 3
        out_alb_bytes[o] = 0 if r < 0.0 else (255 if r > 255.0 else int(r + 0.5))
        out_alb_bytes[o + 1] = 0 if g < 0.0 else (255 if g > 255.0 else int(g + 0.5))
        out_alb_bytes[o + 2] = 0 if b < 0.0 else (255 if b > 255.0 else int(b + 0.5))

    stylized_alb = Image.frombytes("RGB", (dim, dim), bytes(out_alb_bytes))
    # Subtle micro-unsharp mask strictly for clean Gongbi stroke crispness
    stylized_alb = stylized_alb.filter(ImageFilter.UnsharpMask(radius=0.85, percent=36, threshold=6))

    # Smooth micro-noise in normal map slightly for cleaner legacy PBR & shadow transitions
    out_nrm = nrm.filter(ImageFilter.GaussianBlur(radius=0.55)) if nrm is not None else None

    # Lift crushed AO floor gently in ORM so deep creases stay legible as ink-wash instead of pitch black
    out_orm: Image.Image | None = None
    if orm is not None:
        orm_b = bytearray(dim * dim * 3)
        for i in range(dim * dim):
            or_r, or_g, or_b = orm_px[i]
            lifted_ao = int(round(82.0 + (or_r / 255.0) * 173.0)) if or_r < 255 else 255
            o = i * 3
            orm_b[o] = lifted_ao
            orm_b[o + 1] = or_g
            orm_b[o + 2] = or_b
        out_orm = Image.frombytes("RGB", (dim, dim), bytes(orm_b))

    return stylized_alb, out_nrm, out_orm


def encode_webp(img: Image.Image, quality: int = 86) -> bytes:
    buf = io.BytesIO()
    img.save(buf, format="WEBP", quality=quality, method=5)
    return buf.getvalue()


def repack_runtime_glb(spec: dict[str, Any], dry_run: bool = False) -> dict[str, Any]:
    slug = str(spec["slug"])
    src_path = REPO_ROOT / str(spec["src_glb"])
    run_path = REPO_ROOT / str(spec["run_glb"])
    if not src_path.is_file():
        raise FileNotFoundError(f"Missing read-only 4K source GLB: {src_path}")
    if not run_path.is_file():
        raise FileNotFoundError(f"Missing runtime GLB: {run_path}")

    src_sha = sha256_file(src_path)
    before_bytes = run_path.stat().st_size

    src_gltf, src_bin = parse_glb(src_path)
    run_gltf, run_bin = parse_glb(run_path)

    src_idx = _material_pbr_image_indices(src_gltf, 0)
    run_idx = _material_pbr_image_indices(run_gltf, 0)

    alb_4k = _extract_image(src_gltf, src_bin, src_idx["albedo"])
    nrm_4k = _extract_image(src_gltf, src_bin, src_idx["normal"]) if "normal" in src_idx else None
    orm_4k = _extract_image(src_gltf, src_bin, src_idx["orm"]) if "orm" in src_idx else None

    sty_alb, sty_nrm, sty_orm = stylize_gongbi_textures(alb_4k, nrm_4k, orm_4k, spec)

    # Build map of replacement image bytes (img_idx -> (mime, payload))
    replacements: dict[int, tuple[str, bytes]] = {}
    replacements[run_idx["albedo"]] = ("image/webp", encode_webp(sty_alb, quality=88))
    if "normal" in run_idx and sty_nrm is not None:
        replacements[run_idx["normal"]] = ("image/webp", encode_webp(sty_nrm, quality=84))
    if "orm" in run_idx and sty_orm is not None:
        replacements[run_idx["orm"]] = ("image/webp", encode_webp(sty_orm, quality=84))

    # Also convert any remaining non-WebP images (e.g. Gu's 512x512 eyeball albedo/orm) to clean WebP
    for img_i, im_def in enumerate(run_gltf.get("images", [])):
        if img_i in replacements:
            continue
        if im_def.get("mimeType") != "image/webp":
            raw_im = _extract_image(run_gltf, run_bin, img_i)
            replacements[img_i] = ("image/webp", encode_webp(raw_im, quality=92))

    # Map bufferView indices that belong strictly to images
    bv_to_img: dict[int, int] = {}
    for img_i, im_def in enumerate(run_gltf.get("images", [])):
        if "bufferView" in im_def:
            bv_to_img[int(im_def["bufferView"])] = img_i

    # Verify zero overlap with any geometry/skin/animation accessor bufferViews
    acc_bvs = {int(a["bufferView"]) for a in run_gltf.get("accessors", []) if "bufferView" in a}
    overlap = acc_bvs & set(bv_to_img.keys())
    if overlap:
        raise RuntimeError(f"{slug}: Image bufferViews overlap accessor bufferViews: {overlap}")

    # Rebuild BIN chunk in-place: copy every non-image bufferView byte-for-byte, swap image payloads
    new_bin = bytearray()
    new_bvs: list[dict[str, Any]] = []
    for bv_i, bv in enumerate(run_gltf.get("bufferViews", [])):
        # Enforce 4-byte alignment for every bufferView
        pad = (-len(new_bin)) % 4
        if pad:
            new_bin.extend(b"\x00" * pad)
        new_off = len(new_bin)
        bv_copy = dict(bv)
        if bv_i in bv_to_img and bv_to_img[bv_i] in replacements:
            mime, payload = replacements[bv_to_img[bv_i]]
            new_bin.extend(payload)
            bv_copy["byteOffset"] = new_off
            bv_copy["byteLength"] = len(payload)
            run_gltf["images"][bv_to_img[bv_i]]["mimeType"] = mime
        else:
            old_off = int(bv.get("byteOffset", 0))
            old_len = int(bv["byteLength"])
            new_bin.extend(run_bin[old_off : old_off + old_len])
            bv_copy["byteOffset"] = new_off
            bv_copy["byteLength"] = old_len
        new_bvs.append(bv_copy)

    run_gltf["bufferViews"] = new_bvs
    run_gltf["buffers"][0]["byteLength"] = len(new_bin)

    # Ensure EXT_texture_webp extension is properly declared & referenced on textures
    ext_used = list(run_gltf.get("extensionsUsed", []))
    if "EXT_texture_webp" not in ext_used:
        ext_used.append("EXT_texture_webp")
    run_gltf["extensionsUsed"] = ext_used
    ext_req = list(run_gltf.get("extensionsRequired", []))
    if "EXT_texture_webp" not in ext_req:
        ext_req.append("EXT_texture_webp")
    run_gltf["extensionsRequired"] = ext_req

    for tex in run_gltf.get("textures", []):
        if "source" in tex:
            src_i = int(tex.pop("source"))
            ext_d = tex.setdefault("extensions", {})
            ext_d["EXT_texture_webp"] = {"source": src_i}

    # Preserve asset.generator="Tripo" and all existing extras (AIGC, runtime_pipeline, etc.)
    asset_hdr = run_gltf.setdefault("asset", {})
    if asset_hdr.get("generator") != "Tripo":
        asset_hdr["generator"] = "Tripo"
    extras = asset_hdr.setdefault("extras", {})
    extras["gongbi_stylize"] = {
        "pipeline": "tools/stylize_ch01_character_textures.py (PR-4 O7 / AB-18)",
        "source_glb": str(spec["src_glb"]),
        "source_sha256": src_sha,
        "target_dim": int(spec["target_dim"]),
        "mesh_and_skin_bytes": "preserved_verbatim",
    }

    if not dry_run:
        write_glb(run_path, run_gltf, bytes(new_bin))

    after_bytes = run_path.stat().st_size if not dry_run else len(new_bin)
    new_sha = sha256_file(run_path) if not dry_run else ""
    return {
        "slug": slug,
        "run_glb": str(spec["run_glb"]),
        "target_dim": int(spec["target_dim"]),
        "before_kb": before_bytes // 1024,
        "after_kb": after_bytes // 1024,
        "delta_kb": (after_bytes - before_bytes) // 1024,
        "sha256": new_sha,
    }


def update_manifest(results: list[dict[str, Any]]) -> None:
    doc = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    by_path = {r["run_glb"]: r for r in results}
    updated = 0
    note_tag = "PR-4 (O7/AB-18) Gongbi texture stylization via tools/stylize_ch01_character_textures.py"
    for entry in doc.get("assets", []):
        p = str(entry.get("path", ""))
        if p not in by_path:
            continue
        r = by_path[p]
        entry["sha256"] = r["sha256"]
        cm = str(entry.get("creation_method", ""))
        if note_tag not in cm:
            entry["creation_method"] = (
                f"{cm} + {note_tag} (read-only 4K master -> edge-preserving Gongbi flat-wash, "
                f"skin-protected AO ink-wash, Song-Ming mineral palette, {r['target_dim']}x{r['target_dim']} WebP in-place GLB repack)."
            )
        if p.endswith("gu_changqing.glb"):
            entry["dimensions"] = str(entry.get("dimensions", "")).replace(
                "4096x4096 PBR", "2048x2048 Gongbi WebP + 512x512 Eyeball WebP"
            )
        updated += 1
    doc["updated_at"] = "2026-12-10"
    MANIFEST_PATH.write_text(json.dumps(doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"[stylize_ch01] Updated {updated}/{len(results)} runtime entries in docs/asset-manifest.json")


def main() -> int:
    parser = argparse.ArgumentParser(description="PR-4 (O7) Ch01 Gongbi character/weapon GLB texture stylizer")
    parser.add_argument("--dry-run", action="store_true", help="Run without writing files")
    parser.add_argument("--only", type=str, default="", help="Comma-separated slugs to process")
    args = parser.parse_args()

    only_set = {s.strip() for s in args.only.split(",") if s.strip()}
    selected = [a for a in ASSETS if not only_set or a["slug"] in only_set]
    print(f"[stylize_ch01] Processing {len(selected)} Ch01 runtime GLBs from read-only 4K assets_src masters...")

    results: list[dict[str, Any]] = []
    with ThreadPoolExecutor(max_workers=6) as pool:
        futs = {pool.submit(repack_runtime_glb, spec, args.dry_run): spec["slug"] for spec in selected}
        for fut in as_completed(futs):
            res = fut.result()
            results.append(res)
            print(
                f"  [OK] {res['slug']:24s} dim={res['target_dim']:4d} "
                f"{res['before_kb']:5d}KB -> {res['after_kb']:5d}KB ({res['delta_kb']:+d}KB)"
            )

    results.sort(key=lambda r: r["slug"])
    tot_before = sum(r["before_kb"] for r in results)
    tot_after = sum(r["after_kb"] for r in results)
    print(f"[stylize_ch01] Total across {len(results)} GLBs: {tot_before}KB -> {tot_after}KB ({tot_after - tot_before:+d}KB)")

    if not args.dry_run:
        update_manifest(results)
    return 0


if __name__ == "__main__":
    sys.exit(main())
