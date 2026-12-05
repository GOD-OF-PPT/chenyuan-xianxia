#!/usr/bin/env python3
"""
Deterministic PBR texture & Blender 4.2.3 builder for Gu Changqing's Song-Ming weapons:
  1. project/assets/models/weapons/wpn_gu_qingfeng_sword.glb
  2. project/assets/models/weapons/wpn_gu_scabbard.glb

Audit Remediation (#1 & #7):
- Exact Grip-Center Origin (0, 0, 0) inside the oval silk-corded hilt (36 mm behind guard rear face).
- Exact Axis Contract in Godot space:
    -Z = Blade tip direction (tip at Z = -0.805 m, guard at Z = [-0.064, -0.036] m, grip at [-0.036, +0.118] m)
    +Y = Forward cutting edge (knuckle side), -Y = Rear cutting edge (thumb/heel side)
    +/-X = Blade flat faces
- Identical seated origin (0, 0, 0) on wpn_gu_scabbard.glb with a real recessed throat slot (koiguchi),
  so seated sword transform relative to scabbard is Transform3D.IDENTITY (0.00 mm handover reference).
- High-detail 1024x1024 PBR Albedo + Tangent Normal + ORM maps (folded steel grain, carved Song cloud-scroll
  dark bronze, woven silk-cord grip over ray-skin, fine longitudinal ebony wood grain) matching the 4K character.
"""

import hashlib
import json
import math
import os
import shutil
import subprocess
import sys
from pathlib import Path
import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[3]
SRC_DIR = Path(__file__).resolve().parent
TEX_TMP_DIR = Path(os.environ.get("CHENYUAN_SCRATCH_DIR", str(Path.home() / ".gemini" / "jetski" / "scratch"))) / "gu_wpn_pbr_tex"
OUT_WPN_DIR = REPO_ROOT / "project" / "assets" / "models" / "weapons"
BLENDER_BIN = Path(os.environ.get("BLENDER_BIN") or shutil.which("blender") or "blender")


def generate_pbr_textures(tex_dir: Path) -> None:
    tex_dir.mkdir(parents=True, exist_ok=True)
    S = 1024
    # UV Atlas Layout (4 horizontal bands in V: [0..0.25]=Blade, [0.25..0.50]=Bronze, [0.50..0.75]=GripCord, [0.75..1.00]=EbonyWood)
    # Note: image row 0 is top (V=1.0 in glTF/Blender UV when flipped, let's compute in UV v_uv = 1.0 - y/(S-1))
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    u = xx / float(S - 1)
    v = 1.0 - yy / float(S - 1)

    albedo = np.zeros((S, S, 3), dtype=np.float32)
    height = np.zeros((S, S), dtype=np.float32)
    ao = np.ones((S, S), dtype=np.float32)
    rough = np.full((S, S), 0.5, dtype=np.float32)
    metal = np.zeros((S, S), dtype=np.float32)

    #Deterministic pseudo-noise helper
    def fbm(uu: np.ndarray, vv: np.ndarray, fx: float, fy: float, seed: float) -> np.ndarray:
        n = np.zeros_like(uu)
        amp = 0.5
        for oct_i in range(4):
            p1 = (uu * fx + seed * 1.37) * (2.0 ** oct_i) * 2.0 * math.pi
            p2 = (vv * fy - seed * 0.91) * (2.0 ** oct_i) * 2.0 * math.pi
            n += amp * (np.sin(p1 + 0.6 * np.cos(p2 * 1.3)) * np.cos(p2 - 0.5 * np.sin(p1 * 0.7)))
            amp *= 0.5
        return n

    # --- Band 1: v in [0.00, 0.25) -> Cold-Forged Song Folded Steel Blade ---
    m_blade = v < 0.25
    bv = np.clip(v / 0.25, 0.0, 1.0)  # across blade width: 0=center ridge, 0.35=fuller, 1.0=sharp bevel edge
    grain = fbm(u, bv, 28.0, 6.0, 1.1)
    damascus = 0.5 + 0.5 * np.sin(u * 95.0 + grain * 4.2 + bv * 8.0)
    fuller_mask = np.exp(-((bv - 0.30) / 0.11) ** 2)
    edge_hone = np.clip((bv - 0.62) / 0.38, 0.0, 1.0)
    base_steel = np.stack([
        0.58 + 0.04 * damascus - 0.16 * fuller_mask + 0.10 * edge_hone,
        0.62 + 0.04 * damascus - 0.15 * fuller_mask + 0.10 * edge_hone,
        0.66 + 0.045 * damascus - 0.14 * fuller_mask + 0.11 * edge_hone,
    ], axis=-1)
    # Subtle engraved cloud-collar near blade forte (u < 0.10)
    forte_f = np.clip((0.09 - u) / 0.09, 0.0, 1.0)
    scroll = np.sin(u * 180.0) * np.cos(bv * 42.0) * forte_f
    albedo[m_blade] = np.clip(base_steel[m_blade] - 0.08 * np.maximum(0.0, scroll[m_blade])[:, None], 0.05, 0.92)
    height[m_blade] = (-0.35 * fuller_mask + 0.04 * damascus - 0.18 * np.maximum(0.0, scroll))[m_blade]
    ao[m_blade] = np.clip(1.0 - 0.28 * fuller_mask - 0.15 * np.maximum(0.0, scroll), 0.45, 1.0)[m_blade]
    rough[m_blade] = np.clip(0.27 + 0.14 * fuller_mask - 0.07 * edge_hone + 0.03 * damascus, 0.16, 0.55)[m_blade]
    metal[m_blade] = (0.92 - 0.06 * fuller_mask)[m_blade]

    # --- Band 2: v in [0.25, 0.50) -> Patinated Song Antique Dark Bronze + Celadon Jade Boss (u > 0.86) ---
    m_bronze = (v >= 0.25) & (v < 0.50)
    zv = (v - 0.25) / 0.25
    patina = fbm(u, zv, 14.0, 14.0, 2.7)
    relief = (
        np.sin(u * 24.0 * 2.0 * math.pi + 0.8 * np.sin(zv * 6.0 * math.pi))
        * np.cos(zv * 8.0 * 2.0 * math.pi + 0.8 * np.cos(u * 18.0 * math.pi))
    )
    ridge_b = np.clip(relief * 0.5 + 0.5, 0.0, 1.0)
    brz_col = np.stack([
        0.21 + 0.15 * ridge_b + 0.03 * patina,
        0.18 + 0.13 * ridge_b + 0.03 * patina,
        0.13 + 0.09 * ridge_b + 0.02 * patina,
    ], axis=-1)
    # Celadon jade inlay sub-region (u >= 0.86)
    m_jade = m_bronze & (u >= 0.86)
    m_brz_only = m_bronze & (~m_jade)
    albedo[m_brz_only] = np.clip(brz_col[m_brz_only], 0.04, 0.65)
    height[m_brz_only] = (0.32 * ridge_b + 0.06 * patina)[m_brz_only]
    ao[m_brz_only] = np.clip(0.58 + 0.40 * ridge_b, 0.38, 1.0)[m_brz_only]
    rough[m_brz_only] = np.clip(0.52 - 0.18 * ridge_b + 0.04 * patina, 0.28, 0.72)[m_brz_only]
    metal[m_brz_only] = np.clip(0.78 + 0.12 * ridge_b, 0.65, 0.92)[m_brz_only]

    jade_vein = fbm(u, zv, 18.0, 18.0, 5.4)
    jade_col = np.stack([
        0.40 + 0.06 * jade_vein,
        0.56 + 0.07 * jade_vein,
        0.50 + 0.06 * jade_vein,
    ], axis=-1)
    albedo[m_jade] = np.clip(jade_col[m_jade], 0.15, 0.78)
    height[m_jade] = 0.05 * jade_vein[m_jade]
    ao[m_jade] = 0.94
    rough[m_jade] = 0.24
    metal[m_jade] = 0.02

    # --- Band 3: v in [0.50, 0.75) -> Silk-Corded Jian Hilt (缠缑丝绦 + 乌鲛皮底) ---
    m_grip = (v >= 0.50) & (v < 0.75)
    gv = (v - 0.50) / 0.25
    # Crisscross diamond cord wrap: u = axial along grip, gv = around circumference
    d1 = (u * 15.0 + gv * 2.0) % 1.0
    d2 = (u * 15.0 - gv * 2.0) % 1.0
    strap1 = np.exp(-((d1 - 0.5) / 0.23) ** 2)
    strap2 = np.exp(-((d2 - 0.5) / 0.23) ** 2)
    cord_h = np.maximum(strap1, strap2 * 0.94)
    cord_mask = cord_h > 0.36
    fiber = 0.5 + 0.5 * np.sin((u * 180.0 + gv * 60.0) * math.pi)
    rayskin = 0.5 + 0.5 * (np.sin(u * 260.0) * np.cos(gv * 210.0))
    # Dark ink-teal silk cord matching Gu Changqing's outer tunic palette!
    cord_rgb = np.stack([
        0.09 + 0.05 * cord_h + 0.015 * fiber,
        0.15 + 0.07 * cord_h + 0.020 * fiber,
        0.17 + 0.08 * cord_h + 0.022 * fiber,
    ], axis=-1)
    skin_rgb = np.stack([
        0.07 + 0.04 * rayskin,
        0.07 + 0.04 * rayskin,
        0.08 + 0.04 * rayskin,
    ], axis=-1)
    grip_col = np.where(cord_mask[..., None], cord_rgb, skin_rgb)
    albedo[m_grip] = np.clip(grip_col[m_grip], 0.03, 0.45)
    height[m_grip] = np.where(cord_mask, 0.55 * cord_h + 0.05 * fiber, 0.12 * rayskin)[m_grip]
    ao[m_grip] = np.clip(np.where(cord_mask, 0.52 + 0.46 * cord_h, 0.36 + 0.18 * rayskin), 0.32, 1.0)[m_grip]
    rough[m_grip] = np.where(cord_mask, 0.74 - 0.08 * fiber, 0.62)[m_grip]
    metal[m_grip] = 0.02

    # --- Band 4: v in [0.75, 1.00] -> Fine Octagonal Ebony Scabbard Wood + Braided Leather Strap (u > 0.82) ---
    m_wood = v >= 0.75
    wv = (v - 0.75) / 0.25
    m_strap = m_wood & (u >= 0.82)
    m_ebony = m_wood & (~m_strap)
    wgrain = fbm(u, wv, 6.0, 48.0, 8.2)
    streak = 0.5 + 0.5 * np.sin(wv * 130.0 + wgrain * 5.0)
    eb_col = np.stack([
        0.10 + 0.035 * streak + 0.015 * wgrain,
        0.085 + 0.028 * streak + 0.012 * wgrain,
        0.075 + 0.022 * streak + 0.010 * wgrain,
    ], axis=-1)
    albedo[m_ebony] = np.clip(eb_col[m_ebony], 0.03, 0.28)
    height[m_ebony] = (0.10 * streak + 0.05 * wgrain)[m_ebony]
    ao[m_ebony] = np.clip(0.82 + 0.16 * streak, 0.65, 1.0)[m_ebony]
    rough[m_ebony] = np.clip(0.44 + 0.10 * (1.0 - streak), 0.34, 0.62)[m_ebony]
    metal[m_ebony] = 0.03

    lth = fbm(u, wv, 36.0, 36.0, 3.9)
    st_col = np.stack([
        0.14 + 0.03 * lth,
        0.10 + 0.02 * lth,
        0.08 + 0.02 * lth,
    ], axis=-1)
    albedo[m_strap] = np.clip(st_col[m_strap], 0.04, 0.30)
    height[m_strap] = 0.14 * lth[m_strap]
    ao[m_strap] = 0.86
    rough[m_strap] = 0.66
    metal[m_strap] = 0.02

    # Convert height -> tangent normal map
    dy, dx = np.gradient(height * 3.2)
    nx = -dx
    ny = dy  # OpenGL +Y up normal convention
    nz = np.ones_like(height)
    nlen = np.sqrt(nx * nx + ny * ny + nz * nz)
    nrm_rgb = np.stack([(nx / nlen) * 0.5 + 0.5, (ny / nlen) * 0.5 + 0.5, (nz / nlen) * 0.5 + 0.5], axis=-1)

    # Convert linear albedo -> sRGB PNG
    alb_srgb = np.clip(np.power(np.clip(albedo, 0.0, 1.0), 1.0 / 2.2) * 255.0, 0, 255).astype(np.uint8)
    nrm_u8 = np.clip(nrm_rgb * 255.0, 0, 255).astype(np.uint8)
    orm_u8 = np.clip(np.stack([ao, rough, metal], axis=-1) * 255.0, 0, 255).astype(np.uint8)

    Image.fromarray(alb_srgb, mode="RGB").save(tex_dir / "wpn_qingfeng_albedo.png")
    Image.fromarray(nrm_u8, mode="RGB").save(tex_dir / "wpn_qingfeng_normal.png")
    Image.fromarray(orm_u8, mode="RGB").save(tex_dir / "wpn_qingfeng_orm.png")


BLENDER_SCRIPT = r"""
import math
import os
import sys
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector

tex_dir = Path(os.environ["WPN_TEX_DIR"])
out_dir = Path(os.environ["WPN_OUT_DIR"])
out_dir.mkdir(parents=True, exist_ok=True)


def make_shared_pbr_material(name: str):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out_n = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out_n.inputs["Surface"])

    tex_alb = nt.nodes.new("ShaderNodeTexImage")
    tex_alb.image = bpy.data.images.load(str(tex_dir / "wpn_qingfeng_albedo.png"))
    tex_alb.image.colorspace_settings.name = "sRGB"
    nt.links.new(tex_alb.outputs["Color"], bsdf.inputs["Base Color"])

    tex_orm = nt.nodes.new("ShaderNodeTexImage")
    tex_orm.image = bpy.data.images.load(str(tex_dir / "wpn_qingfeng_orm.png"))
    tex_orm.image.colorspace_settings.name = "Non-Color"
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tex_orm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

    # glTF Occlusion output node so exporter writes occlusionTexture (ORM.r)!
    gltf_out = nt.nodes.new("ShaderNodeGroup")
    ng = bpy.data.node_groups.new("glTF Settings", "ShaderNodeTree")
    ng.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    gltf_out.node_tree = ng
    nt.links.new(sep.outputs["Red"], gltf_out.inputs["Occlusion"])

    tex_nrm = nt.nodes.new("ShaderNodeTexImage")
    tex_nrm.image = bpy.data.images.load(str(tex_dir / "wpn_qingfeng_normal.png"))
    tex_nrm.image.colorspace_settings.name = "Non-Color"
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nmap.inputs["Strength"].default_value = 0.95
    nt.links.new(tex_nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def add_lofted_sections(bm, uv_layer, sections, v_band, u_range=(0.02, 0.80), cap_start=False, cap_end=False, sharp_creases=False):
    # Note: Blender (X, Y, Z) -> Godot (X, Z, -Y)!
    # So Godot Z_g maps to Blender Y_b = -Z_g, and Godot Y_g maps to Blender Z_b = +Y_g!
    rings = []
    n_s = len(sections)
    for si, (y_b, pts_xz) in enumerate(sections):
        ring_v = []
        for px, pz in pts_xz:
            ring_v.append(bm.verts.new((px, y_b, pz)))
        rings.append(ring_v)

    m_pts = len(rings[0])
    v0, v1 = v_band
    u0, u1 = u_range
    for si in range(n_s - 1):
        r_a = rings[si]
        r_b = rings[si + 1]
        ua = u0 + (u1 - u0) * (si / max(1, n_s - 1))
        ub = u0 + (u1 - u0) * ((si + 1) / max(1, n_s - 1))
        for k in range(m_pts):
            kn = (k + 1) % m_pts
            va_k = v0 + (v1 - v0) * (k / m_pts)
            va_kn = v0 + (v1 - v0) * ((k + 1) / m_pts)
            f = bm.faces.new((r_a[k], r_a[kn], r_b[kn], r_b[k]))
            f.smooth = not sharp_creases
            uvs = [(ua, va_k), (ua, va_kn), (ub, va_kn), (ub, va_k)]
            for loop, uv_c in zip(f.loops, uvs):
                loop[uv_layer].uv = uv_c

    if cap_start and m_pts >= 3:
        c0 = sum((v.co for v in rings[0]), Vector()) / m_pts
        vc = bm.verts.new(c0)
        for k in range(m_pts):
            kn = (k + 1) % m_pts
            f = bm.faces.new((rings[0][kn], rings[0][k], vc))
            f.smooth = False
            for loop in f.loops:
                loop[uv_layer].uv = (u0, 0.5 * (v0 + v1))

    if cap_end and m_pts >= 3:
        c1 = sum((v.co for v in rings[-1]), Vector()) / m_pts
        vc = bm.verts.new(c1)
        for k in range(m_pts):
            kn = (k + 1) % m_pts
            f = bm.faces.new((rings[-1][k], rings[-1][kn], vc))
            f.smooth = False
            for loop in f.loops:
                loop[uv_layer].uv = (u1, 0.5 * (v0 + v1))
    return rings


def oct_blade_profile(half_w: float, half_t: float, fuller_depth: float):
    # 12-point refined 8-bevel Song Jian profile in (X_flat, Z_edge):
    #Sharp edges at (0, +half_w) and (0, -half_w); central spine ridges at (+/-half_t, 0)
    bevel_z = half_w * 0.64
    bevel_x = half_t * 0.52
    fuller_z = half_w * 0.28
    spine_x = max(0.0005, half_t - fuller_depth)
    return [
        (0.0, +half_w),
        (+bevel_x, +bevel_z),
        (+spine_x, +fuller_z),
        (+half_t, 0.0),
        (+spine_x, -fuller_z),
        (+bevel_x, -bevel_z),
        (0.0, -half_w),
        (-bevel_x, -bevel_z),
        (-spine_x, -fuller_z),
        (-half_t, 0.0),
        (-spine_x, +fuller_z),
        (-bevel_x, +bevel_z),
    ]


def oval_ring(rx: float, rz: float, n: int = 20, oct_bias: float = 0.0):
    pts = []
    for i in range(n):
        ang = 2.0 * math.pi * i / n
        cx = math.cos(ang)
        sz = math.sin(ang)
        if oct_bias > 0.0:
            # Subtle octagonal faceting
            r_mod = 1.0 - oct_bias * (0.5 - 0.5 * math.cos(8.0 * ang))
            cx *= r_mod
            sz *= r_mod
        pts.append((rx * cx, rz * sz))
    return pts


def build_qingfeng_sword():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat = make_shared_pbr_material("mat_wpn_qingfeng")
    me = bpy.data.meshes.new("QingfengSwordMesh")
    obj = bpy.data.objects.new("QingfengSword", me)
    bpy.context.collection.objects.link(obj)
    me.materials.append(mat)

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # Remember: Godot Z_g -> Blender Y_b = -Z_g!
    # Origin (0,0,0) = Right-hand grip center!
    # 1) Blade: Z_g from -0.060 to -0.805 => Y_b from +0.060 to +0.805 (length 0.745 m)
    blade_specs = [
        (0.056, 0.0146, 0.0032, 0.0005),  # tang inside guard collar
        (0.066, 0.0144, 0.0031, 0.0007),  # forte
        (0.180, 0.0136, 0.0029, 0.0008),
        (0.360, 0.0124, 0.0026, 0.0008),
        (0.550, 0.0110, 0.0023, 0.0006),
        (0.700, 0.0094, 0.0019, 0.0002),
        (0.768, 0.0056, 0.0012, 0.0000),
        (0.796, 0.0018, 0.0005, 0.0000),
        (0.806, 0.0002, 0.00015, 0.0000), # crisp spear tip
    ]
    blade_secs = [(yb, oct_blade_profile(hw, ht, fd)) for (yb, hw, ht, fd) in blade_specs]
    # Custom symmetrical blade V mapping so center spine=0.02 and edge=0.23
    rings_b = add_lofted_sections(bm, uv_layer, blade_secs, (0.02, 0.23), (0.02, 0.96), cap_start=False, cap_end=True, sharp_creases=True)
    # Remap blade loop V symmetrically from spine (X_max) to edges (Z_max)
    for f in bm.faces:
        for loop in f.loops:
            uv = loop[uv_layer].uv
            if uv.y < 0.245:
                co = loop.vert.co
                # normalized edge fraction
                ef = min(1.0, abs(co.z) / max(0.0015, 0.0145))
                loop[uv_layer].uv = (uv.x, 0.015 + 0.22 * ef)

    # 2) Bronze Blade Collar / Tunkou (吞口护刃): Z_g in [-0.088, -0.062] => Y_b in [0.062, 0.088]
    collar_secs = [
        (0.061, oval_ring(0.0054, 0.0175, 16, 0.08)),
        (0.076, oval_ring(0.0048, 0.0165, 16, 0.08)),
        (0.089, oval_ring(0.0038, 0.0152, 16, 0.08)),
    ]
    add_lofted_sections(bm, uv_layer, collar_secs, (0.27, 0.48), (0.05, 0.38), cap_start=True, cap_end=True, sharp_creases=False)

    # 3) Song Openwork Ruyi Cloud Crossguard (如意云头乌铜剑格): Z_g in [-0.064, -0.036] => Y_b in [0.036, 0.064]
    # Sculpted curved Ruyi wing profile swept from hilt ferrule (+0.036) to swept wing tips (+0.064)
    def ruyi_ring(rx: float, rz: float, wing_Droop_y: float, y_base: float):
        pts = []
        n = 24
        for i in range(n):
            ang = 2.0 * math.pi * i / n
            cx = math.cos(ang)
            sz = math.sin(ang)
            # Ruyi cloud trilobe silhouette
            lobe = 1.0 + 0.16 * math.cos(2.0 * ang) - 0.08 * math.cos(4.0 * ang)
            px = rx * cx * (1.0 + 0.12 * (1.0 - abs(sz)))
            pz = rz * sz * lobe
            py = y_base + wing_Droop_y * (sz * sz)
            pts.append((px, py, pz))
        return pts

    g_specs = [
        (0.0062, 0.0145, 0.000, 0.035),
        (0.0074, 0.0285, 0.006, 0.041),
        (0.0078, 0.0395, 0.011, 0.049),
        (0.0068, 0.0380, 0.013, 0.058),
        (0.0052, 0.0215, 0.004, 0.063),
    ]
    g_rings = []
    for rx, rz, wy, yb in g_specs:
        g_rings.append([bm.verts.new(p) for p in ruyi_ring(rx, rz, wy, yb)])
    m_g = len(g_rings[0])
    for si in range(len(g_rings) - 1):
        ra, rb = g_rings[si], g_rings[si + 1]
        ua = 0.08 + 0.72 * (si / (len(g_rings) - 1))
        ub = 0.08 + 0.72 * ((si + 1) / (len(g_rings) - 1))
        for k in range(m_g):
            kn = (k + 1) % m_g
            va = 0.27 + 0.21 * (k / m_g)
            vb = 0.27 + 0.21 * ((k + 1) / m_g)
            f = bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))
            f.smooth = True
            for lp, uvc in zip(f.loops, [(ua, va), (ua, vb), (ub, vb), (ub, va)]):
                lp[uv_layer].uv = uvc
    # Cap front & back of Ruyi guard
    for cap_r, rev in [(g_rings[0], True), (g_rings[-1], False)]:
        cc = sum((v.co for v in cap_r), Vector()) / m_g
        vc = bm.verts.new(cc)
        for k in range(m_g):
            kn = (k + 1) % m_g
            f = bm.faces.new((cap_r[kn], cap_r[k], vc) if rev else (cap_r[k], cap_r[kn], vc))
            f.smooth = False
            for lp in f.loops:
                lp[uv_layer].uv = (0.42, 0.38)

    # 3b) Twin Celadon-Jade Cabochon Inlays on +/-X centers of Crossguard (u in [0.88, 0.98], v in [0.28, 0.48])
    for sgn in (-1.0, 1.0):
        j_secs = [
            (0.045, [(sgn * 0.0072, 0.0075 * math.sin(a), 0.0055 * math.cos(a)) for a in [2 * math.pi * i / 12 for i in range(12)]]),
        ]
        # Small raised oval boss on +/-X face at Y_b = 0.049, Z_b = 0.0
        ring_base = [bm.verts.new((sgn * 0.0071, 0.049 + 0.0055 * math.cos(2 * math.pi * i / 12), 0.0082 * math.sin(2 * math.pi * i / 12))) for i in range(12)]
        ring_top = [bm.verts.new((sgn * 0.0088, 0.049 + 0.0036 * math.cos(2 * math.pi * i / 12), 0.0054 * math.sin(2 * math.pi * i / 12))) for i in range(12)]
        apex = bm.verts.new((sgn * 0.0094, 0.049, 0.0))
        for k in range(12):
            kn = (k + 1) % 12
            verts_q = (ring_base[k], ring_base[kn], ring_top[kn], ring_top[k]) if sgn > 0 else (ring_base[kn], ring_base[k], ring_top[k], ring_top[kn])
            fq = bm.faces.new(verts_q)
            fq.smooth = True
            for lp in fq.loops:
                lp[uv_layer].uv = (0.92, 0.38)
            verts_t = (ring_top[k], ring_top[kn], apex) if sgn > 0 else (ring_top[kn], ring_top[k], apex)
            ft = bm.faces.new(verts_t)
            ft.smooth = True
            for lp in ft.loops:
                lp[uv_layer].uv = (0.93, 0.40)

    # 4) Ergonomic Oval Silk-Corded Hilt (缠缑剑柄): Z_g in [-0.036, +0.118] => Y_b in [-0.118, +0.036]
    # Origin (0,0,0) is right inside this grip! Radius X = 7.4mm (14.8mm wide), Radius Z = 10.6mm (21.2mm deep)
    hilt_secs = []
    n_h = 17
    for i in range(n_h):
        t = i / (n_h - 1)
        yb = 0.036 - t * (0.036 + 0.118)  # +0.036 down to -0.118
        # Gentle ergonomic waist around t=0.35 (Y_b ~ -0.018..0.005) and subtle flare at guard & pommel
        waist = 1.0 - 0.06 * math.sin(math.pi * t)
        rx = 0.0074 * waist
        rz = 0.0106 * waist
        hilt_secs.append((yb, oval_ring(rx, rz, 20, 0.0)))
    add_lofted_sections(bm, uv_layer, hilt_secs, (0.52, 0.73), (0.04, 0.96), cap_start=False, cap_end=False, sharp_creases=False)

    # Hilt bronze ferrule ring at guard base (Y_b in [0.028, 0.036]) and mid-menuki ring
    ferrule_secs = [
        (0.027, oval_ring(0.0078, 0.0112, 18, 0.06)),
        (0.036, oval_ring(0.0083, 0.0122, 18, 0.06)),
    ]
    add_lofted_sections(bm, uv_layer, ferrule_secs, (0.28, 0.47), (0.15, 0.42), cap_start=True, cap_end=True, sharp_creases=False)

    # 5) Octagonal Song Bronze Pommel (八棱乌铜剑首 + 剑穗纽环): Z_g in [+0.118, +0.160] => Y_b in [-0.160, -0.118]
    pom_secs = [
        (-0.117, oval_ring(0.0076, 0.0108, 16, 0.10)),
        (-0.126, oval_ring(0.0092, 0.0136, 16, 0.12)),
        (-0.144, oval_ring(0.0108, 0.0162, 16, 0.14)),
        (-0.156, oval_ring(0.0096, 0.0142, 16, 0.14)),
        (-0.161, oval_ring(0.0052, 0.0078, 16, 0.10)),
    ]
    add_lofted_sections(bm, uv_layer, pom_secs, (0.27, 0.48), (0.42, 0.80), cap_start=True, cap_end=True, sharp_creases=True)

    # Compact braided silk lanyard knot at pommel end (Y_b in [-0.198, -0.160], non-floppy short scholar knot)
    knot_secs = [
        (-0.160, oval_ring(0.0032, 0.0042, 12, 0.0)),
        (-0.172, oval_ring(0.0058, 0.0068, 12, 0.0)),
        (-0.184, oval_ring(0.0046, 0.0054, 12, 0.0)),
        (-0.198, oval_ring(0.0018, 0.0022, 12, 0.0)),
    ]
    add_lofted_sections(bm, uv_layer, knot_secs, (0.53, 0.72), (0.20, 0.55), cap_start=True, cap_end=True, sharp_creases=False)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()

    # Triangulate cleanly & compute custom split normals
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    mod = obj.modifiers.new("Tri", "TRIANGULATE")
    bpy.ops.object.modifier_apply(modifier=mod.name)

    out_path = out_dir / "wpn_gu_qingfeng_sword.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_tangents=True,
        export_materials="EXPORT",
    )
    print(f"Exported {out_path.name}: verts={len(obj.data.vertices)} tris={len(obj.data.polygons)}")


def build_qingfeng_scabbard():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat = make_shared_pbr_material("mat_wpn_scabbard")
    me = bpy.data.meshes.new("QingfengScabbardMesh")
    obj = bpy.data.objects.new("QingfengScabbard", me)
    bpy.context.collection.objects.link(obj)
    me.materials.append(mat)

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # Seated origin (0,0,0) matches wpn_gu_qingfeng_sword.glb 1:1!
    # Crossguard front face sits at Y_b = +0.063; scabbard mouth (鲤口) starts at Y_b = +0.064 down to chape Y_b = +0.832!
    # 1) Recessed dark inner mouth cavity (Y_b from +0.064 into +0.135) so drawing the blade visibly exits a hollow slot!
    slot_outer = oval_ring(0.0082, 0.0182, 16, 0.12)
    slot_inner = oval_ring(0.0038, 0.0150, 16, 0.08)
    r_lip_out = [bm.verts.new((px, 0.064, pz)) for px, pz in slot_outer]
    r_lip_in = [bm.verts.new((px, 0.064, pz)) for px, pz in slot_inner]
    r_cav_in = [bm.verts.new((px * 0.92, 0.135, pz * 0.92)) for px, pz in slot_inner]
    for k in range(16):
        kn = (k + 1) % 16
        # Rim lip face (facing -Y_b toward hilt)
        f_rim = bm.faces.new((r_lip_out[kn], r_lip_out[k], r_lip_in[k], r_lip_in[kn]))
        f_rim.smooth = False
        for lp in f_rim.loops:
            lp[uv_layer].uv = (0.35, 0.36)
        # Inner dark throat wall (facing inward)
        f_wall = bm.faces.new((r_lip_in[kn], r_lip_in[k], r_cav_in[k], r_cav_in[kn]))
        f_wall.smooth = False
        for lp in f_wall.loops:
            lp[uv_layer].uv = (0.10, 0.78)
    c_bot = bm.verts.new((0.0, 0.135, 0.0))
    for k in range(16):
        kn = (k + 1) % 16
        f_b = bm.faces.new((r_cav_in[kn], r_cav_in[k], c_bot))
        for lp in f_b.loops:
            lp[uv_layer].uv = (0.10, 0.78)

    # 2) Octagonal Ebony Scabbard Body (Y_b from +0.064 to +0.805)
    scab_specs = [
        (0.064, 0.0082, 0.0182),
        (0.120, 0.0080, 0.0178),
        (0.320, 0.0076, 0.0170),
        (0.560, 0.0070, 0.0158),
        (0.755, 0.0062, 0.0140),
        (0.805, 0.0048, 0.0108),
    ]
    scab_rings = [r_lip_out]
    for yb, rx, rz in scab_specs[1:]:
        scab_rings.append([bm.verts.new((px, yb, pz)) for px, pz in oval_ring(rx, rz, 16, 0.12)])
    for si in range(len(scab_rings) - 1):
        ra, rb = scab_rings[si], scab_rings[si + 1]
        ua = 0.04 + 0.74 * (si / (len(scab_rings) - 1))
        ub = 0.04 + 0.74 * ((si + 1) / (len(scab_rings) - 1))
        for k in range(16):
            kn = (k + 1) % 16
            va = 0.77 + 0.21 * (k / 16)
            vb = 0.77 + 0.21 * ((k + 1) / 16)
            f = bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))
            f.smooth = False
            for lp, uvc in zip(f.loops, [(ua, va), (ua, vb), (ub, vb), (ub, va)]):
                lp[uv_layer].uv = uvc

    # 3) Bronze Koiguchi Throat Fitting (乌铜鲤口吞箍, Y_b in [0.064, 0.118])
    koi_secs = [
        (0.0645, oval_ring(0.0088, 0.0190, 16, 0.10)),
        (0.092, oval_ring(0.0086, 0.0186, 16, 0.10)),
        (0.118, oval_ring(0.0083, 0.0181, 16, 0.10)),
    ]
    add_lofted_sections(bm, uv_layer, koi_secs, (0.27, 0.48), (0.06, 0.36), cap_start=True, cap_end=True, sharp_creases=True)

    # 4) Song Sword Slide / Suspension Clasp + Braided Leather Wrap (乌铜璏扣与革带, Y_b in [0.255, 0.355])
    slide_secs = [
        (0.255, oval_ring(0.0084, 0.0182, 16, 0.10)),
        (0.275, oval_ring(0.0088, 0.0188, 16, 0.10)),
        (0.335, oval_ring(0.0088, 0.0188, 16, 0.10)),
        (0.355, oval_ring(0.0084, 0.0182, 16, 0.10)),
    ]
    add_lofted_sections(bm, uv_layer, slide_secs, (0.27, 0.48), (0.38, 0.68), cap_start=True, cap_end=True, sharp_creases=True)
    # Leather baldric wrap bands flanking the bronze slide
    for y_l0, y_l1 in [(0.232, 0.255), (0.355, 0.378)]:
        l_secs = [
            (y_l0, oval_ring(0.0083, 0.0180, 16, 0.06)),
            (y_l1, oval_ring(0.0083, 0.0180, 16, 0.06)),
        ]
        add_lofted_sections(bm, uv_layer, l_secs, (0.78, 0.96), (0.84, 0.97), cap_start=True, cap_end=True, sharp_creases=False)

    # Raised Jianzhi bridge loop on +X side (outward dorsal bridge)
    br_secs = [
        (0.268, [(0.0082, -0.006), (0.0145, -0.005), (0.0145, +0.005), (0.0082, +0.006)]),
        (0.342, [(0.0082, -0.006), (0.0145, -0.005), (0.0145, +0.005), (0.0082, +0.006)]),
    ]
    add_lofted_sections(bm, uv_layer, br_secs, (0.30, 0.46), (0.45, 0.65), cap_start=True, cap_end=True, sharp_creases=True)

    # 5) Lower Bronze Band & Openwork Ruyi Chape (乌铜剑珌, Y_b in [0.750, 0.834])
    chape_secs = [
        (0.750, oval_ring(0.0068, 0.0148, 16, 0.12)),
        (0.778, oval_ring(0.0072, 0.0154, 16, 0.12)),
        (0.812, oval_ring(0.0058, 0.0126, 16, 0.12)),
        (0.834, oval_ring(0.0022, 0.0048, 16, 0.10)),
    ]
    add_lofted_sections(bm, uv_layer, chape_secs, (0.27, 0.48), (0.50, 0.82), cap_start=True, cap_end=True, sharp_creases=True)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()

    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    mod = obj.modifiers.new("Tri", "TRIANGULATE")
    bpy.ops.object.modifier_apply(modifier=mod.name)

    out_path = out_dir / "wpn_gu_scabbard.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_tangents=True,
        export_materials="EXPORT",
    )
    print(f"Exported {out_path.name}: verts={len(obj.data.vertices)} tris={len(obj.data.polygons)}")


build_qingfeng_sword()
build_qingfeng_scabbard()
"""


def sha256_file(p: Path) -> str:
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> None:
    generate_pbr_textures(TEX_TMP_DIR)
    env = os.environ.copy()
    env["WPN_TEX_DIR"] = str(TEX_TMP_DIR)
    env["WPN_OUT_DIR"] = str(OUT_WPN_DIR)
    subprocess.run(
        [str(BLENDER_BIN), "-b", "--python-expr", BLENDER_SCRIPT],
        env=env,
        check=True,
    )

    for fn, title in [
        ("wpn_gu_qingfeng_sword.glb", "Gu Changqing Song-Ming Qingfeng Sword (grip-origin centered 0,0,0; 8-bevel folded steel blade, openwork bronze Ruyi guard with celadon jade inlay, oval silk-corded hilt; 1024x1024 PBR)"),
        ("wpn_gu_scabbard.glb", "Gu Changqing Song-Ming Octagonal Ebony & Bronze Scabbard (matched seated-sword origin 0,0,0 with hollow koiguchi throat slot, Jianzhi slide, leather wrap & Ruyi chape; 1024x1024 PBR)"),
    ]:
        glb_p = OUT_WPN_DIR / fn
        src_json = SRC_DIR / (fn.replace(".glb", "_src.json"))
        rec = {
            "asset": f"project/assets/models/weapons/{fn}",
            "builder_script": "assets_src/weapons/gu_qingfeng/build_gu_weapons_blender.py",
            "blender_version": "4.2.3 LTS",
            "description": title,
            "origin_contract": "Exact right-hand grip center at (0, 0, 0); blade tip along -Z; cutting edges along +/-Y; blade flats along +/-X; seated sword in scabbard = Transform3D.IDENTITY",
            "bytes": glb_p.stat().st_size,
            "sha256": sha256_file(glb_p),
            "license": "Original First-Party Procedural 3D & PBR Texture Build (CC0 / Project Proprietary)",
        }
        src_json.write_text(json.dumps(rec, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(f"Wrote {src_json}: sha256={rec['sha256']} ({rec['bytes']} bytes)")


if __name__ == "__main__":
    main()
