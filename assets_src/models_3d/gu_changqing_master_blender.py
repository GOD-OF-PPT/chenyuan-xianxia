#!/usr/bin/env python3
"""
Blender 4.0 High-Precision Single-Unit Master Sculptor: 主角【顾长青】 (v0.7.1 — AB-12 / TA-07).

Fixes all 6 macro inspection defects with genuine character art topology & tailoring craft:
1. True Cutout-Socket Facial Topology (三庭五眼 1:1:1):
   - Open almond palpebral eye-socket holes with inward-extruded 3D eyelid rims (眼睑水线), recessed spherical
     eyeballs, sculpted lacrimal caruncles (内眦泪阜), supra-tarsal double-eyelid folds (双眼皮), lower tarsals (卧蚕),
     curved dark upper lash fringes, and 5-stroke feathered 3D sword-eyebrows.
   - Angular flat-planed nasal dorsum, alar-facial grooves, recessed dark nostril cavities (-3.8mm), philtrum columns,
     carved oral crevice (-4.5mm), M-shaped Cupid's bow & tubercle (唇珠), diagonal masculine jawline, and exposed 3D ears.
2. Leak-Proof Multi-Fluted Silk Hair & Topknot:
   - Full-coverage grooved scalp shell (0% skin holes behind ears) + 34 multi-ribbed curved hair locks framing a
     balanced M-hairline (y=1.706m), twin-split cheek wisps, coiled topknot with embroidered celadon cloth band &
     nephrite clasp, 14-strand feathered S-wave ponytail, and flowing silk ribbons.
3. 360° Wrap-Around Standing Collars, Tailored Seams & Back Sword Baldric:
   - Full-height nape-covering warm-ivory inner collar + stitched cloud-fret outer 交领右衽 lapel (zero back-neck gap),
     stitched armhole seams, center-back seam, waist gathers, and diagonal silk/leather sword baldric + bronze ring.
4. Coaxial Pleated Sleeve-into-Bracer Tuck:
   - Sleeve, rolled-lip calfskin bracer (3 diagonal straps + dorsal bronze guard + medial cord lacing), and folded
     ivory inner cuff share the exact skeleton forearm axis so the 10-pleat sleeve tucks strictly inside the flared
     bracer mouth with a clean annular shadow gap (zero wall clipping).
5. Articulated 3-Phalanx Anatomical Hands (Peaceful Cascade vs Closed 5-Finger Sword Grip):
   - Sculpted metacarpal palm arch, thenar muscle, thumb-index webbing (虎口), 3-phalanx fingers & fingernails.
   - Exports `prop_gu_hand_r_peaceful.glb` (relaxed cascade) and `prop_gu_qingfeng_unsheathed.glb` (5 fingers curled
     360° tightly around the cord-wrapped hilt with thumb lock, cloud-lobed bronze guard & double-fullered steel blade).
"""
from __future__ import annotations

import math
import os
from typing import Callable

import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(REPO_ROOT, "project", "assets", "models_3d")

SKIN_DEFAULT = 0.0
SKIN_APRON_CENTER = 0.20
SKIN_FLAP_LEFT = 0.40
SKIN_FLAP_RIGHT = 0.60
SKIN_LEG_PURE = 0.80

MAT_NAMES = [
    "mat_skin_face",
    "mat_skin_body",
    "mat_skin_lip",
    "mat_eye_gongbi",
    "mat_hair",
    "mat_cloth_robe",
    "mat_cloth_trim",
    "mat_cloth_white",
    "mat_cloth_sash",
    "mat_cloth_dark",
    "mat_leather_dark",
    "mat_sole_ash",
    "mat_bronze_dark",
    "mat_ebony_wood",
    "mat_metal_steel",
    "mat_blade_fuller",
    "mat_jade",
]


def G(x: float, y: float, z: float) -> Vector:
    """Godot (X right, Y up, Z forward) -> Blender (X right, -Z forward, Y up) so glTF +Y up export matches Godot."""
    return Vector((x, -z, y))


def G_to_godot(co: Vector) -> tuple[float, float, float]:
    return (co.x, co.z, -co.y)


def _clamp(v: float, lo: float, hi: float) -> float:
    return lo if v < lo else (hi if v > hi else v)


def _smoothstep(e0: float, e1: float, x: float) -> float:
    t = _clamp((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _uv_gltf(u: float, v_png_top_down: float) -> tuple[float, float]:
    """Compensate for Blender glTF exporter v_gltf = 1.0 - v_blender."""
    return (u, 1.0 - v_png_top_down)


# ---------------- Multi-Band UV Projectors (Matched to 2048^2 5-Band Atlas) ----------------
def _uv_band0_cloth(gx: float, gy: float, gz: float) -> tuple[float, float]:
    ang = math.atan2(gx, gz) / math.tau + 0.5
    v_png = 0.04 + (gy * 0.62 % 0.42)
    return _uv_gltf(ang * 2.2, v_png)


def _uv_band1_collar(gx: float, gy: float, gz: float) -> tuple[float, float]:
    s_along = (1.52 - gy) * 2.6 + gx * 0.45
    return _uv_gltf(s_along, 0.609)


def _uv_band2_sash(gx: float, gy: float, gz: float) -> tuple[float, float]:
    ang = math.atan2(gx, gz) / math.tau + 0.5
    t = _clamp((gy - 0.895) / 0.115, 0.08, 0.92)
    return _uv_gltf(ang * 2.4, 0.725 + t * 0.140)


def _uv_band3a_leather(gx: float, gy: float, gz: float) -> tuple[float, float]:
    ang = math.atan2(gx, gz) / math.tau + 0.5
    t = _clamp(gy / 0.40, 0.08, 0.92)
    return _uv_gltf(ang * 1.8, 0.880 + t * 0.050)


def _uv_band3b_hair(gx: float, gy: float, gz: float) -> tuple[float, float]:
    ang = math.atan2(gx, gz) / math.tau + 0.5
    return _uv_gltf(ang * 3.0, 0.952 + (gy * 1.4 % 0.038))


def reset_scene() -> dict[str, bpy.types.Material]:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats: dict[str, bpy.types.Material] = {}
    for name in MAT_NAMES:
        m = bpy.data.materials.new(name=name)
        m.use_nodes = True
        mats[name] = m
    return mats


def _assign_skin_tag_attr(mesh: bpy.types.Mesh, tag_val: float) -> None:
    attr = mesh.attributes.get("gu_skin_tag")
    if attr is None:
        attr = mesh.attributes.new(name="gu_skin_tag", type='FLOAT', domain='POINT')
    attr.data.foreach_set("value", [float(tag_val)] * len(mesh.vertices))


def new_gu_obj(
    name: str,
    bm: bmesh.types.BMesh,
    mat: bpy.types.Material,
    uv_fn: Callable[[float, float, float], tuple[float, float]] | None = None,
    skin_tag: float = SKIN_DEFAULT,
    recalc_normals: bool = True,
) -> bpy.types.Object:
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    if recalc_normals:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv_lay = bm.loops.layers.uv.verify()
    for f in bm.faces:
        f.smooth = True
        if uv_fn is not None:
            for loop in f.loops:
                gx, gy, gz = G_to_godot(loop.vert.co)
                loop[uv_lay].uv = uv_fn(gx, gy, gz)

    mesh = bpy.data.meshes.new(name + "_mesh")
    bm.to_mesh(mesh)
    bm.free()
    _assign_skin_tag_attr(mesh, skin_tag)

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def add_modifiers(
    obj: bpy.types.Object,
    solidify_thickness: float = 0.0,
    solidify_offset: float = 0.0,
    bevel_width: float = 0.0,
    bevel_segments: int = 1,
    subsurf_levels: int = 1,
) -> bpy.types.Object:
    if solidify_thickness > 1e-5:
        mod_s = obj.modifiers.new("Solidify", 'SOLIDIFY')
        mod_s.thickness = solidify_thickness
        mod_s.offset = solidify_offset
        mod_s.use_even_offset = True
        mod_s.use_rim = True
    if bevel_width > 1e-5:
        mod_b = obj.modifiers.new("Bevel", 'BEVEL')
        mod_b.width = bevel_width
        mod_b.segments = bevel_segments
        mod_b.limit_method = 'ANGLE'
        mod_b.angle_limit = math.radians(32.0)
        mod_b.harden_normals = False
    if subsurf_levels > 0:
        mod_sub = obj.modifiers.new("Subsurf", 'SUBSURF')
        mod_sub.levels = subsurf_levels
        mod_sub.render_levels = subsurf_levels
        mod_sub.uv_smooth = 'PRESERVE_BOUNDARIES'
    return obj


def create_grid_surface_bm(
    rows: list[list[tuple[float, float, float]]],
    closed_u: bool = False,
    u_scale: float = 1.0,
    v_range: tuple[float, float] = (0.06, 0.44),
) -> bmesh.types.BMesh:
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.verify()
    nv = len(rows)
    nu = len(rows[0])
    vert_grid: list[list[bmesh.types.BMVert]] = []
    for r in rows:
        vert_grid.append([bm.verts.new(G(*pt)) for pt in r])
    bm.verts.ensure_lookup_table()

    u_cnt = nu if closed_u else (nu - 1)
    for iv in range(nv - 1):
        v0 = v_range[0] + (iv / max(1, nv - 1)) * (v_range[1] - v_range[0])
        v1 = v_range[0] + ((iv + 1) / max(1, nv - 1)) * (v_range[1] - v_range[0])
        for iu in range(u_cnt):
            iu_next = (iu + 1) % nu
            u0 = (iu / max(1, u_cnt)) * u_scale
            u1 = ((iu + 1) / max(1, u_cnt)) * u_scale
            try:
                f = bm.faces.new((
                    vert_grid[iv][iu],
                    vert_grid[iv][iu_next],
                    vert_grid[iv + 1][iu_next],
                    vert_grid[iv + 1][iu],
                ))
                f.smooth = True
                f.loops[0][uv_layer].uv = _uv_gltf(u0, v0)
                f.loops[1][uv_layer].uv = _uv_gltf(u1, v0)
                f.loops[2][uv_layer].uv = _uv_gltf(u1, v1)
                f.loops[3][uv_layer].uv = _uv_gltf(u0, v1)
            except ValueError:
                pass
    return bm


def create_loft_tube_bm(
    centers: list[tuple[float, float, float]],
    radii: list[tuple[float, float]],
    segs: int = 16,
    cap_start: bool = True,
    cap_end: bool = True,
    twist_angles: list[float] | None = None,
    v_range: tuple[float, float] = (0.06, 0.44),
) -> bmesh.types.BMesh:
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.verify()
    n = len(centers)
    pts = [G(*c) for c in centers]
    rings: list[list[bmesh.types.BMVert]] = []

    ref_up = Vector((0.0, 1.0, 0.0))
    for i in range(n):
        if i == 0:
            tang = (pts[1] - pts[0]).normalized()
        elif i == n - 1:
            tang = (pts[-1] - pts[-2]).normalized()
        else:
            tang = (pts[i + 1] - pts[i - 1]).normalized()
        if abs(tang.dot(ref_up)) > 0.94:
            ref_up = Vector((1.0, 0.0, 0.0))
        side = tang.cross(ref_up).normalized()
        bnorm = side.cross(tang).normalized()
        tw = twist_angles[i] if twist_angles else 0.0
        rx, rz = radii[i]
        ring: list[bmesh.types.BMVert] = []
        for s in range(segs):
            ang = (s / segs) * math.tau + tw
            off = side * (math.cos(ang) * rx) + bnorm * (math.sin(ang) * rz)
            ring.append(bm.verts.new(pts[i] + off))
        rings.append(ring)

    for i in range(n - 1):
        v0 = v_range[0] + (i / max(1, n - 1)) * (v_range[1] - v_range[0])
        v1 = v_range[0] + ((i + 1) / max(1, n - 1)) * (v_range[1] - v_range[0])
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((rings[i][s], rings[i][sn], rings[i + 1][sn], rings[i + 1][s]))
            f.smooth = True
            f.loops[0][uv_layer].uv = _uv_gltf(s / segs, v0)
            f.loops[1][uv_layer].uv = _uv_gltf((s + 1) / segs, v0)
            f.loops[2][uv_layer].uv = _uv_gltf((s + 1) / segs, v1)
            f.loops[3][uv_layer].uv = _uv_gltf(s / segs, v1)

    if cap_start:
        c0 = bm.verts.new(pts[0])
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((rings[0][sn], rings[0][s], c0))
            f.smooth = True
            for lp in f.loops:
                lp[uv_layer].uv = _uv_gltf(0.5, v_range[0])
    if cap_end:
        c1 = bm.verts.new(pts[-1])
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((rings[-1][s], rings[-1][sn], c1))
            f.smooth = True
            for lp in f.loops:
                lp[uv_layer].uv = _uv_gltf(0.5, v_range[1])
    return bm


def create_fluted_hair_lock_bm(
    pts_g: list[tuple[float, float, float]],
    out_dirs_g: list[tuple[float, float, float]],
    widths: list[float],
    depths: list[float],
    flutes: int = 3,
) -> bmesh.types.BMesh:
    """
    Multi-fluted combed silk-hair lock (16-point cross-section with sculpted strand ridges & valleys on outer surface),
    UV-mapped directly into Band 3b (v in [0.946, 0.992]) for crisp combed hair-strand normal detail!
    """
    bm = bmesh.new()
    uv_lay = bm.loops.layers.uv.verify()
    pts = [G(*p) for p in pts_g]
    outs = [G(*d).normalized() for d in out_dirs_g]
    n = len(pts)
    segs = 16
    rings: list[list[bmesh.types.BMVert]] = []

    for i in range(n):
        if i == 0:
            tang = (pts[1] - pts[0]).normalized()
        elif i == n - 1:
            tang = (pts[-1] - pts[-2]).normalized()
        else:
            tang = (pts[i + 1] - pts[i - 1]).normalized()
        out_v = outs[i] - tang * outs[i].dot(tang)
        if out_v.length < 1e-4:
            out_v = Vector((0.0, -1.0, 0.0))
        else:
            out_v.normalize()
        lat_v = tang.cross(out_v).normalized()
        w, d = widths[i], depths[i]
        ring: list[bmesh.types.BMVert] = []
        for s in range(segs):
            ang = (s / segs) * math.tau
            ca, sa = math.cos(ang), math.sin(ang)
            # Outer crown (sa > 0) has crisp combed multi-strand ridges & valleys!
            ridge_mod = 1.0
            if sa > 0.0:
                ridge_mod = 1.0 + 0.24 * math.cos(ca * math.pi * flutes) * sa
            off = lat_v * (ca * w) + out_v * (sa * d * ridge_mod)
            ring.append(bm.verts.new(pts[i] + off))
        rings.append(ring)

    for i in range(n - 1):
        v0 = 0.946 + (i / max(1, n - 1)) * 0.044
        v1 = 0.946 + ((i + 1) / max(1, n - 1)) * 0.044
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((rings[i][s], rings[i][sn], rings[i + 1][sn], rings[i + 1][s]))
            f.smooth = True
            f.loops[0][uv_lay].uv = _uv_gltf((s / segs) * 2.0, v0)
            f.loops[1][uv_lay].uv = _uv_gltf(((s + 1) / segs) * 2.0, v0)
            f.loops[2][uv_lay].uv = _uv_gltf(((s + 1) / segs) * 2.0, v1)
            f.loops[3][uv_lay].uv = _uv_gltf((s / segs) * 2.0, v1)

    c0 = bm.verts.new(pts[0])
    c1 = bm.verts.new(pts[-1])
    for s in range(segs):
        sn = (s + 1) % segs
        f0 = bm.faces.new((rings[0][sn], rings[0][s], c0))
        f1 = bm.faces.new((rings[-1][s], rings[-1][sn], c1))
        f0.smooth = True
        f1.smooth = True
        for lp in f0.loops:
            lp[uv_lay].uv = _uv_gltf(0.5, 0.946)
        for lp in f1.loops:
            lp[uv_lay].uv = _uv_gltf(0.5, 0.990)
    return bm


# ==============================================================================
# 1. TRUE CUTOUT-SOCKET ANATOMICAL HEAD & LAYERED SILK HAIR (Fixes Image 0 & 1)
# ==============================================================================
def _almond_eye_contour(side: float, theta: float) -> tuple[float, float]:
    """
    Exact analytical Song-Ming phoenix/sword-brow almond eye aperture in Godot (X, Y) meters:
    - Medial tear-duct corner at |x| = 0.0148, y = 1.6398
    - Lateral upturned corner at |x| = 0.0388, y = 1.6444
    - Center at |x| = 0.0268, y = 1.6420, half-width a = 0.0120, upper arch = 0.0046, lower arch = 0.0036
    """
    ct = math.cos(theta)  # -1 = medial, +1 = lateral
    st = math.sin(theta)  # >0 = upper lid, <0 = lower lid
    lx = ct * 0.0120
    if st >= 0.0:
        ly = (st ** 0.86) * 0.0046 * (1.0 + 0.12 * ct)
    else:
        ly = -((-st) ** 0.92) * 0.0036 * (1.0 - 0.10 * ct)
    tilt = 0.190 * ct * 0.0120
    gx = side * (0.0268 + lx)
    gy = 1.6420 + ly + tilt
    return gx, gy


def _eval_anatomical_face_surface(gx_in: float, gy_in: float, back_ang: float | None = None) -> tuple[float, float, float]:
    """
    Evaluate clean, taut, chiseled 20-year-old swordsman craniofacial surface (X, Y, Z):
    - Youthful Xianxia 三庭 proportion (chin 1.550 -> nose base 1.602 -> brow 1.655 -> swept hairline 1.694)
    - Taut convex cheeks & diagonal mandibular jawline (under_jaw strictly below jawbone — ZERO horizontal mouth/cheek dent!)
    - Refined classical nasal bridge, tucked subnasale nostrils, and compact masculine Cupid's-bow lips.
    """
    ang = back_ang if back_ang is not None else 0.0
    sx = math.sin(ang)
    cz = math.cos(ang)
    ax = abs(sx)
    front = max(0.0, cz)

    y = gy_in
    # Neck region (1.440 .. 1.532) — athletic cylindrical neck
    if y < 1.532:
        tn = _clamp((y - 1.440) / 0.092, 0.0, 1.0)
        flare = ((1.0 - tn) ** 2.0) * 0.014
        rx = 0.0368 + flare
        rz = 0.0388 + flare * 0.85
        notch = -0.0015 * front * math.exp(-((sx * 4.5) ** 2)) * ((1.0 - tn) ** 1.4)
        scm = 0.0008 * front * math.exp(-(((ax - 0.50) / 0.18) ** 2)) * tn
        larynx = 0.0014 * front * math.exp(-((sx * 5.8) ** 2)) * math.exp(-(((y - 1.500) / 0.014) ** 2))
        return (sx * rx, y, cz * rz - 0.006 + notch + scm + larynx)

    # Craniofacial height envelope (1.532 .. 1.756)
    if y < 1.642:
        tv = _clamp((y - 1.548) / (1.642 - 1.548), 0.0, 1.0)
        rx = 0.0395 + (tv ** 0.56) * (0.0610 - 0.0395)
        rz_f = 0.0775 + math.sin(tv * math.pi * 0.5) * (0.0815 - 0.0775)
        rz_b = 0.048 + (tv ** 0.62) * (0.078 - 0.048)
    elif y < 1.706:
        tv = (y - 1.642) / (1.706 - 1.642)
        rx = 0.0610 - (tv ** 1.35) * 0.0042
        rz_f = 0.0815 - (tv ** 1.60) * 0.0055
        rz_b = 0.078 + math.sin(tv * math.pi * 0.6) * 0.005
    else:
        tv = _clamp((y - 1.706) / (1.756 - 1.706), 0.0, 1.0)
        dome = math.cos(tv * math.pi * 0.48)
        rx = 0.0568 * dome + 0.003
        rz_f = 0.0760 * dome + 0.003
        rz_b = 0.0810 * dome + 0.003

    px = sx * rx
    pz = (cz * rz_f) if cz >= 0.0 else (cz * rz_b - 0.004)

    # Strictly sub-mandibular transition (ONLY below y_jaw_line — NEVER pulls cheeks or mouth inward!)
    if 1.532 <= y <= 1.625:
        y_jaw_line = 1.548 + 0.032 * (ax ** 1.85) + 0.020 * max(0.0, 0.35 - cz)
        under_jaw = _smoothstep(y_jaw_line, min(1.532, y_jaw_line - 0.016), y)
        tn_sub = _clamp((y - 1.532) / 0.020, 0.0, 1.0)
        neck_x = sx * 0.0368
        neck_z = cz * 0.0388 - 0.006 + (0.0012 * front if tn_sub < 0.5 else 0.0)
        px = px * (1.0 - under_jaw) + neck_x * under_jaw
        pz = pz * (1.0 - under_jaw) + neck_z * under_jaw

        if under_jaw < 0.99 and cz > -0.15:
            v_chin_taper = _clamp((1.610 - y) / (1.610 - 1.548), 0.0, 1.0)
            chin_narrow = (v_chin_taper ** 1.45) * 0.15 * (front ** 1.2) * (1.0 - under_jaw)
            px *= (1.0 - chin_narrow)
            gonial = 0.0022 * math.exp(-(((ax - 0.78) / 0.18) ** 2)) * math.exp(-(((y - 1.580) / 0.016) ** 2)) * (1.0 - under_jaw)
            zygoma = 0.0020 * math.exp(-(((ax - 0.68) / 0.18) ** 2)) * math.exp(-(((y - 1.624) / 0.015) ** 2))
            px += (1.0 if sx >= 0.0 else -1.0) * (gonial + zygoma)
            pz += zygoma * front

    if cz > 0.05:
        ax_m = abs(px)
        # Clean sculpted chin pad & subtle labiomental dip
        chin_pad = 0.0034 * front * math.exp(-((ax_m / 0.016) ** 2)) * math.exp(-(((y - 1.558) / 0.010) ** 2))
        mento_sulcus = -0.0016 * front * math.exp(-((ax_m / 0.013) ** 2)) * math.exp(-(((y - 1.572) / 0.0048) ** 2))

        # Compact, handsome youthful lips (|x| <= 0.0175m, y_slit = 1.5840m) — zero wide horizontal cheek groove!
        lip_w = math.exp(-(((ax_m / 0.0172) ** 2) ** 1.45)) * (1.0 if ax_m < 0.022 else 0.0)
        bow_shift = -0.0008 * math.cos(_clamp(ax_m / 0.016, 0.0, 1.0) * math.pi * 1.5)
        y_slit = 1.5840 + bow_shift
        tubercle = 0.0015 * math.exp(-((ax_m / 0.0040) ** 2)) * math.exp(-(((y - 1.5852) / 0.0028) ** 2))
        up_lip = (0.0042 * lip_w * math.exp(-(((y - (y_slit + 0.0038)) / 0.0034) ** 2)) + tubercle) * front
        lo_lip = 0.0040 * lip_w * math.exp(-((ax_m / 0.0145) ** 2)) * math.exp(-(((y - (y_slit - 0.0042)) / 0.0038) ** 2)) * front
        oral_crevice = -0.0036 * lip_w * math.exp(-(((y - y_slit) / 0.0015) ** 2)) * front
        commissure = -0.0018 * front * math.exp(-(((ax_m - 0.0168) / 0.0026) ** 2)) * math.exp(-(((y - 1.5845) / 0.0030) ** 2))

        # Classical straight nasal dorsum, sculpted tip & subnasale nostrils tucked underneath nose base
        bridge_t = _clamp((1.650 - y) / (1.650 - 1.608), 0.0, 1.0)
        bridge_env = math.exp(-(((y - 1.628) / 0.024) ** 2))
        w_bridge = 0.0054 + bridge_t * 0.0026
        trap_x = math.exp(-(((ax_m / w_bridge) ** 2) ** 1.5))
        nose_dorsum = 0.0122 * front * trap_x * bridge_env
        nose_tip = 0.0154 * front * math.exp(-(((ax_m / 0.0068) ** 2) ** 1.3)) * math.exp(-(((y - 1.6082) / 0.0068) ** 2))
        columella = 0.0068 * front * math.exp(-((ax_m / 0.0028) ** 2)) * math.exp(-(((y - 1.6020) / 0.0034) ** 2))
        alar_lobule = 0.0056 * front * math.exp(-(((ax_m - 0.0112) / 0.0038) ** 2)) * math.exp(-(((y - 1.6052) / 0.0048) ** 2))
        alar_crease = -0.0020 * front * math.exp(-(((ax_m - 0.0148) / 0.0024) ** 2)) * math.exp(-(((y - 1.6062) / 0.0050) ** 2))
        nostril_hole = -0.0036 * front * math.exp(-(((ax_m - 0.0064) / 0.0024) ** 2)) * math.exp(-(((y - 1.6018) / 0.0018) ** 2))
        philtrum_g = -0.0013 * front * math.exp(-((ax_m / 0.0028) ** 2)) * math.exp(-(((y - 1.5945) / 0.0050) ** 2))
        philtrum_r = 0.0010 * front * math.exp(-(((ax_m - 0.0040) / 0.0016) ** 2)) * math.exp(-(((y - 1.5945) / 0.0050) ** 2))

        # Orbital socket, brow ridge & glabella aligned to |x| = 0.0268
        # Upper orbital sulcus indent ONLY above eye center (keeps lower tarsal 卧蚕 & infraorbital cheek plump so eyeball never pokes through!)
        orb_socket = -0.0046 * front * math.exp(-(((ax_m - 0.0268) / 0.0145) ** 2)) * math.exp(-(((y - 1.6465) / 0.0072) ** 2))
        wocan_plump = 0.0014 * front * math.exp(-(((ax_m - 0.0268) / 0.0125) ** 2)) * math.exp(-(((y - 1.6365) / 0.0032) ** 2))
        brow_ridge = 0.0046 * front * math.exp(-(((ax_m - 0.0260) / 0.0190) ** 2)) * math.exp(-(((y - 1.657 + (ax_m - 0.026) * 0.14) / 0.0062) ** 2))
        glabella = 0.0028 * front * math.exp(-((ax_m / 0.0082) ** 2)) * math.exp(-(((y - 1.654) / 0.0072) ** 2))

        pz += (
            chin_pad + mento_sulcus + up_lip + lo_lip + oral_crevice + commissure
            + nose_dorsum + nose_tip + columella + alar_lobule + alar_crease + nostril_hole
            + philtrum_g + philtrum_r + orb_socket + wocan_plump + brow_ridge + glabella
        )
    return (px, y, pz)


def _uv_face_hd(gx: float, gy: float, gz: float) -> tuple[float, float]:
    """Exact mapping to Left Half of 1024x1024 tex_gu_face_iris_albedo.png (gy in [1.740 -> 1.440], gx in [-0.072..+0.072])."""
    if gz < -0.018:
        return _uv_gltf(0.04, 0.88)
    u_f = 0.25 + _clamp(gx / 0.072, -0.94, 0.94) * 0.23
    v_f = _clamp((1.740 - gy) / 0.300, 0.02, 0.98)
    return _uv_gltf(u_f, v_f)


def build_gu_head_and_hair_master(mats: dict[str, bpy.types.Material]) -> list[bpy.types.Object]:
    objs: list[bpy.types.Object] = []

    # ---- 1. Sub-Millimeter Front-Concentrated Craniofacial Mesh with Smooth Almond Cutout Sockets ----
    y_samples: list[float] = []
    for i in range(8):
        y_samples.append(1.440 + (i / 8.0) * (1.534 - 1.440))
    for i in range(56):
        y_samples.append(1.534 + (i / 56.0) * (1.668 - 1.534))
    for i in range(15):
        y_samples.append(1.668 + (i / 14.0) * (1.756 - 1.668))

    # 108 angular columns with non-uniform front concentration (~1.1mm horizontal quad pitch across eyes, nose & lips!)
    u_segs = 108
    bm_head = bmesh.new()

    v_grid: list[list[bmesh.types.BMVert]] = []
    for gy in y_samples:
        row: list[bmesh.types.BMVert] = []
        for iu in range(u_segs):
            tu = (iu / u_segs) * 2.0 - 1.0  # -1 (-pi back) -> 0 (0 front +Z) -> +1 (+pi back)
            sgn = 1.0 if tu >= 0.0 else -1.0
            ang = sgn * (abs(tu) ** 1.48) * math.pi
            pt = _eval_anatomical_face_surface(0.0, gy, back_ang=ang)
            row.append(bm_head.verts.new(G(*pt)))
        v_grid.append(row)

    nv = len(v_grid)
    for iv in range(nv - 1):
        for iu in range(u_segs):
            iun = (iu + 1) % u_segs
            bm_head.faces.new((v_grid[iv][iu], v_grid[iv][iun], v_grid[iv + 1][iun], v_grid[iv + 1][iu]))
    v_apex = bm_head.verts.new(G(0.0, 1.757, -0.005))
    for iu in range(u_segs):
        bm_head.faces.new((v_grid[-1][iu], v_grid[-1][(iu + 1) % u_segs], v_apex))

    bm_head.verts.ensure_lookup_table()
    bm_head.faces.ensure_lookup_table()

    def almond_norm_dist_and_theta(gx: float, gy: float, side: float) -> tuple[float, float]:
        vx = gx - side * 0.0268
        dx = vx * side
        vy = gy - 1.6420 - 0.190 * dx
        theta = math.atan2(vy / 0.0041, dx / 0.0120)
        ct, st = math.cos(theta), math.sin(theta)
        a_r = 0.0120
        b_r = 0.0046 * (1.0 + 0.12 * ct) if st >= 0.0 else 0.0036 * (1.0 - 0.10 * ct)
        r_norm = math.sqrt((vx / a_r) ** 2 + (vy / max(0.0016, b_r)) ** 2)
        return r_norm, theta

    faces_to_delete: list[bmesh.types.BMFace] = []
    for f in bm_head.faces:
        cent = G_to_godot(f.calc_center_median())
        if cent[2] > 0.045 and 1.628 < cent[1] < 1.658:
            side = 1.0 if cent[0] >= 0.0 else -1.0
            rn, _ = almond_norm_dist_and_theta(cent[0], cent[1], side)
            if rn < 0.95:
                faces_to_delete.append(f)
    if faces_to_delete:
        bmesh.ops.delete(bm_head, geom=faces_to_delete, context='FACES')

    boundary_edges: list[bmesh.types.BMEdge] = []
    boundary_verts: set[bmesh.types.BMVert] = set()
    for e in bm_head.edges:
        if e.is_boundary:
            v0g = G_to_godot(e.verts[0].co)
            if v0g[2] > 0.04 and 1.625 < v0g[1] < 1.660:
                boundary_edges.append(e)
                boundary_verts.add(e.verts[0])
                boundary_verts.add(e.verts[1])

    for v in boundary_verts:
        gx, gy, _ = G_to_godot(v.co)
        side = 1.0 if gx >= 0.0 else -1.0
        _, th = almond_norm_dist_and_theta(gx, gy, side)
        ex_c, ey_c = _almond_eye_contour(side, th)
        dx_s = ex_c - side * 0.0268
        dy_s = ey_c - 1.6420
        ez_c = 0.0668 + math.sqrt(max(0.00002, 0.0132 ** 2 - dx_s ** 2 - dy_s ** 2))
        if math.sin(th) > 0.0:
            ez_c += 0.0014 * math.sin(th)
        v.co = G(ex_c, ey_c, ez_c)

    outer_ring: set[bmesh.types.BMVert] = set()
    for v in boundary_verts:
        for e in v.link_edges:
            ov = e.other_vert(v)
            if ov not in boundary_verts:
                outer_ring.add(ov)
    for ov in outer_ring:
        gx, gy, _ = G_to_godot(ov.co)
        side = 1.0 if gx >= 0.0 else -1.0
        rn, th = almond_norm_dist_and_theta(gx, gy, side)
        ex_c, ey_c = _almond_eye_contour(side, th)
        scale_r = max(1.24, rn)
        nx = side * 0.0268 + (ex_c - side * 0.0268) * scale_r
        ny = 1.6420 + (ey_c - 1.6420) * scale_r
        _, _, base_z = _eval_anatomical_face_surface(0.0, ny, back_ang=math.asin(_clamp(nx / 0.0610, -0.98, 0.98)))
        fold_bump = 0.0012 * max(0.0, math.sin(th)) + 0.0014 * max(0.0, -math.sin(th))
        ov.co = G(nx, ny, max(base_z, 0.0778) + fold_bump)

    if boundary_edges:
        ret = bmesh.ops.extrude_edge_only(bm_head, edges=boundary_edges)
        ext_verts = [ele for ele in ret["geom"] if isinstance(ele, bmesh.types.BMVert)]
        for ev in ext_verts:
            gx, gy, gz = G_to_godot(ev.co)
            side = 1.0 if gx >= 0.0 else -1.0
            ix = side * 0.0268 + (gx - side * 0.0268) * 0.88
            iy = 1.6420 + (gy - 1.6420) * 0.86
            ev.co = G(ix, iy, gz - 0.0085)

    obj_head = new_gu_obj("Gu_Cranium", bm_head, mats["mat_skin_face"], uv_fn=_uv_face_hd)
    add_modifiers(obj_head, subsurf_levels=2)
    objs.append(obj_head)

    # ---- 2. Deep-Seated Centered Eyeballs (ez=0.0626, phi trimmed strictly behind palpebral rim — ZERO lower-lid poke-through!) ----
    for side in (-1.0, 1.0):
        ex, ey, ez = side * 0.0268, 1.6420, 0.0626
        bm_eye = bmesh.new()
        uv_e = bm_eye.loops.layers.uv.verify()
        r_ball = 0.0124
        rows_e, cols_e = 20, 26
        e_verts: list[list[bmesh.types.BMVert]] = []
        e_uvs: list[list[tuple[float, float]]] = []

        for iv in range(rows_e):
            # Trim vertical span to [-0.30*pi .. +0.32*pi] so eyeball never extends below y=1.632 or pokes through cheek!
            phi = -0.30 * math.pi + (iv / (rows_e - 1)) * (0.62 * math.pi)
            cp, sp = math.cos(phi), math.sin(phi)
            erow: list[bmesh.types.BMVert] = []
            urow: list[tuple[float, float]] = []
            for iu in range(cols_e):
                lam = (iu / (cols_e - 1) - 0.5) * math.pi * 0.82
                lx = r_ball * cp * math.sin(lam)
                ly = r_ball * sp
                cornea_b = 0.0005 * max(0.0, math.cos(lam * 2.4) * math.cos(phi * 2.4))
                lz = r_ball * cp * math.cos(lam) + cornea_b
                erow.append(bm_eye.verts.new(G(ex + lx, ey + ly, ez + lz)))
                u_png = 0.75 + _clamp((lx / 0.0110), -0.95, 0.95) * 0.23
                v_png = 0.25 - _clamp((ly / 0.0104), -0.95, 0.95) * 0.23
                urow.append(_uv_gltf(u_png, v_png))
            e_verts.append(erow)
            e_uvs.append(urow)

        for iv in range(rows_e - 1):
            for iu in range(cols_e - 1):
                f = bm_eye.faces.new((e_verts[iv][iu], e_verts[iv][iu + 1], e_verts[iv + 1][iu + 1], e_verts[iv + 1][iu]))
                f.smooth = True
                f.loops[0][uv_e].uv = e_uvs[iv][iu]
                f.loops[1][uv_e].uv = e_uvs[iv][iu + 1]
                f.loops[2][uv_e].uv = e_uvs[iv + 1][iu + 1]
                f.loops[3][uv_e].uv = e_uvs[iv + 1][iu]
        objs.append(add_modifiers(new_gu_obj(f"Gu_Eyeball_{side}", bm_eye, mats["mat_eye_gongbi"]), subsurf_levels=1))

        # Medial Lacrimal Caruncle (内眼角泪阜) tucked neatly inside inner canthus
        car_pts = [
            (side * 0.0149, 1.6398, 0.0752),
            (side * 0.0162, 1.6401, 0.0760),
            (side * 0.0172, 1.6399, 0.0754),
        ]
        bm_car = create_loft_tube_bm(car_pts, [(0.0005, 0.0005), (0.0010, 0.0009), (0.0006, 0.0006)], segs=8)
        objs.append(new_gu_obj(f"Gu_Caruncle_{side}", bm_car, mats["mat_skin_lip"]))

        # Sleek Tapered Upper Lash Line hugging the exact Almond Upper Contour
        lash_pts: list[tuple[float, float, float]] = []
        lash_rads: list[tuple[float, float]] = []
        for li in range(13):
            t_l = li / 12.0
            th_l = math.pi * (1.0 - t_l)
            lx_c, ly_c = _almond_eye_contour(side, th_l)
            dx_s = lx_c - ex
            dy_s = ly_c - ey
            lz_c = 0.0668 + math.sqrt(max(0.00002, 0.0131 ** 2 - dx_s ** 2 - dy_s ** 2)) + 0.0015 * math.sin(th_l)
            if li == 12:
                lx_c += side * 0.0016
                ly_c += 0.0007
                lz_c -= 0.0006
            lash_pts.append((lx_c, ly_c, lz_c))
            w_l = 0.00025 + 0.00075 * math.sin(t_l * math.pi * 0.88)
            lash_rads.append((w_l, w_l * 0.72))
        bm_lash = create_loft_tube_bm(lash_pts, lash_rads, segs=8)
        objs.append(add_modifiers(new_gu_obj(f"Gu_UpperLash_{side}", bm_lash, mats["mat_hair"], uv_fn=_uv_band3b_hair), subsurf_levels=1))

        # Feathered 5-Layer Sword-Eyebrows (剑眉分缕立体毛流)
        brow_layers = [
            (-0.0011, 0.0120, 0.0370, 0.70),
            (0.0000,  0.0132, 0.0492, 0.96),
            (0.0010,  0.0155, 0.0510, 0.86),
            (-0.0005, 0.0230, 0.0522, 0.74),
            (0.0015,  0.0270, 0.0500, 0.60),
        ]
        for bi, (by_off, bx0, bx1, bw_s) in enumerate(brow_layers):
            b_pts: list[tuple[float, float, float]] = []
            b_outs: list[tuple[float, float, float]] = []
            for s_i in range(5):
                tb = s_i / 4.0
                bx = side * (bx0 + tb * (bx1 - bx0))
                by = 1.6540 + by_off + tb * 0.0110 + math.sin(tb * math.pi) * 0.0015
                ang_b = math.asin(_clamp(bx / 0.061, -0.95, 0.95))
                _, _, bz_surf = _eval_anatomical_face_surface(0.0, by, back_ang=ang_b)
                b_pts.append((bx, by, bz_surf + 0.0011))
                b_outs.append((side * (0.15 + tb * 0.45), 0.12, 0.92 - tb * 0.25))
            bm_br = create_fluted_hair_lock_bm(
                b_pts,
                b_outs,
                [0.0006 * bw_s, 0.0014 * bw_s, 0.0017 * bw_s, 0.0012 * bw_s, 0.0004 * bw_s],
                [0.0005 * bw_s, 0.0010 * bw_s, 0.0011 * bw_s, 0.0008 * bw_s, 0.0003 * bw_s],
                flutes=2,
            )
            objs.append(add_modifiers(new_gu_obj(f"Gu_BrowLock_{side}_{bi}", bm_br, mats["mat_hair"]), subsurf_levels=1))

    # ---- 3. Exposed Sculpted Anatomical 3D Ears (Helix, Antihelix, Concha, Tragus & Lobule) ----
    for es in (-1.0, 1.0):
        ear_grid = [
            [(es * 0.057, 1.602, 0.002), (es * 0.062, 1.600, -0.004), (es * 0.064, 1.604, -0.011)],
            [(es * 0.058, 1.616, 0.003), (es * 0.063, 1.615, -0.008), (es * 0.069, 1.618, -0.017)],
            [(es * 0.059, 1.633, 0.004), (es * 0.064, 1.633, -0.009), (es * 0.071, 1.635, -0.019)],
            [(es * 0.058, 1.648, 0.003), (es * 0.065, 1.651, -0.006), (es * 0.069, 1.648, -0.015)],
        ]
        obj_ec = new_gu_obj(f"Gu_EarBowl_{es}", create_grid_surface_bm(ear_grid), mats["mat_skin_body"])
        add_modifiers(obj_ec, solidify_thickness=0.0032, subsurf_levels=2)
        objs.append(obj_ec)

        helix_pts = [
            (es * 0.0585, 1.641, 0.005),
            (es * 0.0650, 1.653, -0.003),
            (es * 0.0715, 1.644, -0.017),
            (es * 0.0705, 1.622, -0.018),
            (es * 0.0655, 1.604, -0.009),
            (es * 0.0595, 1.601, 0.002),
        ]
        bm_hx = create_loft_tube_bm(
            helix_pts,
            [(0.0024, 0.0030), (0.0032, 0.0040), (0.0034, 0.0044), (0.0030, 0.0040), (0.0038, 0.0046), (0.0032, 0.0038)],
            segs=10,
        )
        objs.append(add_modifiers(new_gu_obj(f"Gu_EarHelix_{es}", bm_hx, mats["mat_skin_body"]), subsurf_levels=1))

        anti_pts = [
            (es * 0.0635, 1.643, -0.008),
            (es * 0.0655, 1.628, -0.010),
            (es * 0.0625, 1.612, -0.005),
        ]
        bm_ah = create_loft_tube_bm(anti_pts, [(0.0020, 0.0024), (0.0024, 0.0028), (0.0018, 0.0022)], segs=8)
        objs.append(add_modifiers(new_gu_obj(f"Gu_EarAntihelix_{es}", bm_ah, mats["mat_skin_body"]), subsurf_levels=1))

        tragus_pts = [(es * 0.0595, 1.626, 0.005), (es * 0.0612, 1.621, 0.002), (es * 0.0595, 1.616, 0.004)]
        bm_tr = create_loft_tube_bm(tragus_pts, [(0.0016, 0.0020), (0.0024, 0.0028), (0.0016, 0.0020)], segs=8)
        objs.append(add_modifiers(new_gu_obj(f"Gu_EarTragus_{es}", bm_tr, mats["mat_skin_body"]), subsurf_levels=1))

    # ---- 4. Deeply-Fluted Cranial Hair Base + Classic Heart-Arched (八字美人尖) Swept Hairline & Temple Locks ----
    cap_rows: list[list[tuple[float, float, float]]] = []
    cap_specs = [
        (1.512, 0.043, 0.054, 0.42, -0.012),
        (1.562, 0.058, 0.072, 0.44, -0.014),
        (1.618, 0.064, 0.086, 0.45, -0.016),  # strictly behind 3D ears!
        (1.662, 0.068, 0.090, 0.65, -0.006),
        (1.698, 0.064, 0.085, 0.98, -0.001),  # recessed slightly behind arched front hair locks!
        (1.742, 0.058, 0.084, 1.00, -0.004),
        (1.776, 0.030, 0.042, 1.00, -0.020),
    ]
    for ir, (cy, crx, crz, arc_f, zsh) in enumerate(cap_specs):
        crow = []
        for iu in range(49):
            tu = (iu / 48.0) * 2.0 - 1.0
            ang = math.pi + tu * math.pi * arc_f
            sx_c, cz_c = math.sin(ang), math.cos(ang)
            flute_r = 1.0 + 0.026 * math.cos(tu * math.pi * 24.0)
            h_dip = 0.0
            if ir == 4 and cz_c > 0.10:
                # Classic East Asian heart-arch hairline: subtle center widow's peak (1.693) -> gentle upward arch (1.703 at |sx|=0.34) -> temple curve (1.674)
                h_dip = -0.005 * math.exp(-((sx_c * 6.5) ** 2)) + 0.006 * math.exp(-(((abs(sx_c) - 0.34) / 0.18) ** 2)) - 0.020 * (max(0.0, abs(sx_c) - 0.42) ** 1.5)
            crow.append((sx_c * crx * flute_r, cy + h_dip, cz_c * crz * flute_r + zsh))
        cap_rows.append(crow)
    obj_cap = new_gu_obj(
        "Gu_HairCap",
        create_grid_surface_bm(cap_rows, u_scale=3.6, v_range=(0.946, 0.990)),
        mats["mat_hair"],
        uv_fn=_uv_band3b_hair,
    )
    add_modifiers(obj_cap, solidify_thickness=0.0062, solidify_offset=1.0, subsurf_levels=1)
    objs.append(obj_cap)

    # 20 Parietal & Occipital Up-Combed Fluted Hair Streams
    for li in range(20):
        tu = (li / 19.0) * 2.0 - 1.0
        ang = math.pi + tu * math.pi * 0.62
        sx, cz = math.sin(ang), math.cos(ang)
        y0 = 1.525 if cz < -0.45 else 1.662
        r0x = 0.048 if y0 < 1.55 else 0.066
        r0z = 0.060 if y0 < 1.55 else 0.086
        l_pts = [
            (sx * r0x, y0, cz * r0z - 0.010),
            (sx * 0.070, (y0 + 1.742) * 0.5, cz * 0.091 - 0.008),
            (sx * 0.054, 1.756, cz * 0.074 - 0.014),
            (sx * 0.022, 1.784, cz * 0.028 - 0.026),
        ]
        l_outs = [(sx, 0.20, cz), (sx * 0.9, 0.42, cz * 0.9), (sx * 0.65, 0.74, cz * 0.65), (sx * 0.25, 0.95, cz * 0.25)]
        bm_lk = create_fluted_hair_lock_bm(l_pts, l_outs, [0.011, 0.015, 0.013, 0.007], [0.0038, 0.0052, 0.0048, 0.0030], flutes=3)
        objs.append(add_modifiers(new_gu_obj(f"Gu_CrownSweep_{li}", bm_lk, mats["mat_hair"]), subsurf_levels=1))

    # Classic Arched Parted Swept Forehead & Temple Locks (natural 八字美人尖弧度 — zero flat bowl-cut line!)
    for ts in (-1.0, 1.0):
        front_sweeps = [
            # (rx0, ry0, rz0, rx1, ry1, rz1, rx2, ry2, rz2, width)
            (0.003, 1.693, 0.078, 0.011, 1.724, 0.076, 0.018, 1.758, 0.046, 0.0095),
            (0.014, 1.701, 0.076, 0.026, 1.726, 0.070, 0.036, 1.752, 0.038, 0.0115),
            (0.026, 1.703, 0.072, 0.043, 1.716, 0.060, 0.052, 1.740, 0.022, 0.0122),
            (0.037, 1.694, 0.065, 0.055, 1.698, 0.046, 0.064, 1.722, 0.004, 0.0122),
            (0.047, 1.678, 0.055, 0.062, 1.678, 0.030, 0.068, 1.696, -0.014, 0.0115),
        ]
        for fi, (rx0, ry0, rz0, rx1, ry1, rz1, rx2, ry2, rz2, fw_lk) in enumerate(front_sweeps):
            f_pts = [
                (ts * rx0, ry0, rz0),
                (ts * rx1, ry1, rz1),
                (ts * rx2, ry2, rz2),
                (ts * (rx2 * 0.45), 1.780, -0.022),
            ]
            f_outs = [
                (ts * 0.25, 0.30, 0.92),
                (ts * 0.48, 0.48, 0.72),
                (ts * 0.68, 0.65, 0.32),
                (ts * 0.32, 0.92, -0.18),
            ]
            bm_fl = create_fluted_hair_lock_bm(
                f_pts, f_outs,
                [fw_lk * 0.85, fw_lk, fw_lk * 0.92, fw_lk * 0.50],
                [0.0022, 0.0035, 0.0034, 0.0022],
                flutes=3,
            )
            objs.append(add_modifiers(new_gu_obj(f"Gu_HairlineLock_{ts}_{fi}", bm_fl, mats["mat_hair"]), subsurf_levels=1))

        # Graceful Cheek-Hugging Layered Temple Strands
        main_wisp = [
            (ts * 0.030, 1.698, 0.071),
            (ts * 0.047, 1.668, 0.058),
            (ts * 0.055, 1.626, 0.044),
            (ts * 0.052, 1.574, 0.043),
            (ts * 0.046, 1.520, 0.047),
        ]
        w_outs = [
            (ts * 0.42, 0.25, 0.86),
            (ts * 0.72, 0.10, 0.68),
            (ts * 0.86, 0.0, 0.50),
            (ts * 0.84, 0.0, 0.54),
            (ts * 0.76, 0.04, 0.64),
        ]
        bm_mw = create_fluted_hair_lock_bm(
            main_wisp, w_outs,
            [0.0062, 0.0074, 0.0060, 0.0040, 0.0010],
            [0.0022, 0.0028, 0.0025, 0.0019, 0.0007],
            flutes=3,
        )
        objs.append(add_modifiers(new_gu_obj(f"Gu_CheekWispMain_{ts}", bm_mw, mats["mat_hair"]), subsurf_levels=2))

        fine_wisp = [
            (ts * 0.042, 1.680, 0.061),
            (ts * 0.056, 1.650, 0.042),
            (ts * 0.059, 1.610, 0.030),
            (ts * 0.055, 1.564, 0.031),
        ]
        bm_fw = create_fluted_hair_lock_bm(
            fine_wisp, w_outs[:4],
            [0.0032, 0.0038, 0.0028, 0.0008],
            [0.0014, 0.0017, 0.0014, 0.0006],
            flutes=2,
        )
        objs.append(add_modifiers(new_gu_obj(f"Gu_CheekWispFine_{ts}", bm_fw, mats["mat_hair"]), subsurf_levels=2))

    # ---- 5. Multi-Coil Twisted Topknot (盘旋发髻 — NOT a smooth ball!) + Embroidered Band + 14-Strand Feathered Ponytail ----
    # Base fluted hair bun + 3 helical braided/twisted hair coils wrapped around it
    bun_pts = [(0.0, 1.772, -0.026), (0.0, 1.798, -0.028), (0.0, 1.824, -0.030), (0.0, 1.838, -0.031)]
    bm_bun = create_loft_tube_bm(bun_pts, [(0.024, 0.026), (0.029, 0.031), (0.025, 0.027), (0.014, 0.015)], segs=18, v_range=(0.948, 0.990))
    objs.append(add_modifiers(new_gu_obj("Gu_TopknotCore", bm_bun, mats["mat_hair"], uv_fn=_uv_band3b_hair), subsurf_levels=1))

    for ci in range(3):
        c_pts = []
        c_outs = []
        ang0 = ci * (math.tau / 3.0)
        for si in range(11):
            t_c = si / 10.0
            ang_c = ang0 + t_c * math.tau * 0.92
            ry_c = 1.784 + t_c * 0.048
            rr_c = 0.028 - abs(t_c - 0.45) * 0.009
            sx_k, cz_k = math.sin(ang_c), math.cos(ang_c)
            c_pts.append((sx_k * rr_c, ry_c, -0.029 + cz_k * (rr_c + 0.002)))
            c_outs.append((sx_k, 0.18, cz_k))
        bm_coil = create_fluted_hair_lock_bm(c_pts, c_outs, [0.0065] * 11, [0.0038] * 11, flutes=3)
        objs.append(add_modifiers(new_gu_obj(f"Gu_TopknotCoil_{ci}", bm_coil, mats["mat_hair"]), subsurf_levels=1))

    # Woven Celadon-Slate Cloth Hairband (Band 1 cloud-fret brocade!) + Carved Dark-Jade Sword Clasp
    band_pts = [(0.0, 1.770, -0.026), (0.0, 1.780, -0.027), (0.0, 1.790, -0.028)]
    bm_band = create_loft_tube_bm(band_pts, [(0.030, 0.032), (0.032, 0.034), (0.029, 0.031)], segs=24, cap_start=True, cap_end=True, v_range=(0.54, 0.68))
    objs.append(add_modifiers(new_gu_obj("Gu_HairBand", bm_band, mats["mat_cloth_trim"]), bevel_width=0.0008, subsurf_levels=1))

    clasp_pts = [(0.0, 1.772, 0.004), (0.0, 1.781, 0.007), (0.0, 1.789, 0.005)]
    bm_clasp = create_loft_tube_bm(clasp_pts, [(0.0085, 0.0040), (0.0105, 0.0052), (0.0075, 0.0038)], segs=12)
    objs.append(add_modifiers(new_gu_obj("Gu_HairJadeClasp", bm_clasp, mats["mat_jade"]), bevel_width=0.0006, subsurf_levels=1))

    # 14-Strand Multi-Layered Feathered High Ponytail with Natural S-Wave (replaces 4 stiff straight icicle spikes!)
    for pi in range(14):
        ring_layer = 0 if pi < 8 else 1
        sub_n = 8 if ring_layer == 0 else 6
        idx_l = pi if ring_layer == 0 else (pi - 8)
        tu_p = (idx_l / max(1, sub_n - 1) - 0.5) * 2.0
        len_drop = 0.44 + 0.07 * math.cos(tu_p * 1.6) - ring_layer * 0.05 + (pi % 3) * 0.022
        spread_x = tu_p * (0.034 if ring_layer == 0 else 0.022)
        z_layer = -0.008 * ring_layer
        pt_pts = [
            (tu_p * 0.010, 1.816, -0.040 + z_layer * 0.4),
            (tu_p * 0.018, 1.785, -0.076 + z_layer),
            (spread_x * 0.72, 1.675, -0.106 + z_layer),
            (spread_x * 0.96, 1.525, -0.116 + z_layer - 0.006 * math.sin(pi)),
            (spread_x * 1.08 + 0.005 * math.sin(pi * 1.7), 1.816 - len_drop, -0.110 + z_layer),
        ]
        pt_outs = [(tu_p * 0.3, 0.3, -0.9), (tu_p * 0.3, 0.1, -0.95), (tu_p * 0.35, 0.0, -0.94), (tu_p * 0.35, 0.0, -0.94), (tu_p * 0.35, -0.1, -0.94)]
        w_p = 0.0088 if ring_layer == 0 else 0.0072
        bm_pt = create_fluted_hair_lock_bm(
            pt_pts, pt_outs,
            [w_p * 0.75, w_p * 1.15, w_p * 1.25, w_p * 0.90, 0.0014],
            [0.0035, 0.0048, 0.0046, 0.0034, 0.0010],
            flutes=3,
        )
        objs.append(add_modifiers(new_gu_obj(f"Gu_PonytailLock_{pi}", bm_pt, mats["mat_hair"]), subsurf_levels=1))

    # Twin Flowing Embroidered Hair Ribbons with Gentle Wind S-Curve & Swallowtail Tips
    for rs in (-1.0, 1.0):
        rib_grid = []
        r_spine = [
            (rs * 0.015, 1.776, -0.044, 0.007),
            (rs * 0.036, 1.705, -0.088, 0.011),
            (rs * 0.056, 1.590, -0.116, 0.013),
            (rs * 0.068, 1.465, -0.128, 0.012),
            (rs * 0.076, 1.355, -0.122, 0.008),
            (rs * 0.082, 1.285, -0.110, 0.002),
        ]
        for rx_c, ry_c, rz_c, rw in r_spine:
            rib_grid.append([
                (rx_c - rw, ry_c, rz_c + rs * rw * 0.22),
                (rx_c, ry_c, rz_c + 0.0018),
                (rx_c + rw, ry_c, rz_c - rs * rw * 0.22),
            ])
        obj_rib = new_gu_obj(
            f"Gu_HairRibbon_{rs}",
            create_grid_surface_bm(rib_grid, u_scale=0.6, v_range=(0.52, 0.70)),
            mats["mat_cloth_trim"],
        )
        add_modifiers(obj_rib, solidify_thickness=0.0020, bevel_width=0.0005, subsurf_levels=2)
        objs.append(obj_rib)

    return objs


# ==============================================================================
# 2. ANATOMICAL 3-PHALANX HANDS (Peaceful Cascade vs Closed 5-Finger Sword Grip)
# ==============================================================================
def _build_articulated_hand_objs(
    mats: dict[str, bpy.types.Material],
    prefix: str,
    side: float,
    grip_mode: bool,
    to_space_fn: Callable[[Vector], tuple[float, float, float]],
) -> list[bpy.types.Object]:
    """
    Constructs a sculpted anatomical human hand in local hand frame:
    - Origin (0, 0, 0) = Wrist joint center inside the folded white inner cuff
    - Local -Y = distal palm direction, Local -side*X = palmar (inner) normal in peaceful rest,
      Local +Z = thumb / radial edge!
    When grip_mode=True, all 4 3-phalanx fingers curl tightly around the diagonal cord-wrapped sword grip
    and the opposing thumb locks over the index/middle finger!
    """
    h_objs: list[bpy.types.Object] = []

    def P_loc(lx: float, ly: float, lz: float) -> tuple[float, float, float]:
        # lx: +side = dorsal back of hand, -side = palmar hollow
        # ly: 0 = wrist -> -0.082 = MCP knuckle arch
        # lz: + = radial (thumb side, forward), - = ulnar (pinky side, back)
        return to_space_fn(Vector((side * lx, ly, lz)))

    # 1. Sculpted Metacarpal Palm (5 anatomical cross-section rings from wrist to MCP knuckle arch)
    # Includes dorsal tendon convexity, palmar concavity, prominent thenar thumb muscle & hypothenar pad!
    palm_rings_spec = [
        # (ly, half_thick_dorsal, half_thick_palmar, z_radial, z_ulnar, thenar_bulge)
        (0.008,  0.0135, 0.0135,  0.021, -0.020, 0.000),  # tucked inside white inner cuff
        (-0.012, 0.0130, 0.0140,  0.024, -0.022, 0.003),  # wrist crease
        (-0.036, 0.0125, 0.0165,  0.032, -0.027, 0.009),  # proximal palm + full thenar eminence!
        (-0.060, 0.0118, 0.0145,  0.035, -0.031, 0.006),  # mid palm hollow + thumb web (虎口)
        (-0.080, 0.0112, 0.0125,  0.036, -0.033, 0.001),  # distal MCP knuckle arch
    ]
    palm_grid: list[list[tuple[float, float, float]]] = []
    segs_p = 20
    for ly, td, tp, zr, zu, th_b in palm_rings_spec:
        prow: list[tuple[float, float, float]] = []
        zc = 0.5 * (zr + zu)
        zw = 0.5 * (zr - zu)
        for s in range(segs_p):
            ang = (s / segs_p) * math.tau
            ca, sa = math.cos(ang), math.sin(ang)  # ca=+1 dorsal, ca=-1 palmar; sa=+1 radial(thumb), sa=-1 ulnar
            lx = (ca * td) if ca >= 0.0 else (ca * tp)
            lz = zc + sa * zw
            # Sculpt concave central palm hollow & plump radial-palmar thenar eminence!
            if ca < 0.0 and sa > -0.1:
                lx -= th_b * (-ca) * max(0.0, sa + 0.15)
            if ca < -0.3 and abs(sa) < 0.45 and ly < -0.030:
                lx += 0.0026 * (-ca)  # palmar cup hollow
            # Subtle dorsal knuckle/tendon ridges near MCP
            if ca > 0.3 and ly <= -0.055:
                lx += 0.0012 * math.cos(sa * math.pi * 3.5) * ca
            # Slight palmar cup curl in sword-grip mode
            if grip_mode and ly < -0.035:
                lx -= 0.004 * ((-ly - 0.035) / 0.045)
            prow.append(P_loc(lx, ly, lz))
        palm_grid.append(prow)

    bm_palm = create_grid_surface_bm(palm_grid, closed_u=True)
    # Cap top wrist & bottom knuckle web cleanly
    c_top = bm_palm.verts.new(G(*P_loc(0.0, 0.008, 0.0)))
    c_bot = bm_palm.verts.new(G(*P_loc(-0.002 if grip_mode else 0.0, -0.081, 0.001)))
    bm_palm.verts.ensure_lookup_table()
    last_base = (len(palm_rings_spec) - 1) * segs_p
    for s in range(segs_p):
        sn = (s + 1) % segs_p
        bm_palm.faces.new((bm_palm.verts[sn], bm_palm.verts[s], c_top))
        bm_palm.faces.new((bm_palm.verts[last_base + s], bm_palm.verts[last_base + sn], c_bot))
    obj_palm = new_gu_obj(f"{prefix}_Palm", bm_palm, mats["mat_skin_body"])
    obj_palm.modifiers.clear()
    add_modifiers(obj_palm, subsurf_levels=2)
    h_objs.append(obj_palm)

    # 2. Four Articulated 3-Phalanx Fingers (Index, Middle, Ring, Pinky)
    # Finger specs: (name, mcp_ly, mcp_lz, len_p1, len_p2, len_p3, base_r, splay_z)
    finger_specs = [
        ("Index",  -0.078,  0.0265, 0.026, 0.017, 0.013, 0.0068,  0.04),
        ("Middle", -0.081,  0.0090, 0.029, 0.019, 0.014, 0.0072,  0.00),
        ("Ring",   -0.079, -0.0085, 0.027, 0.018, 0.013, 0.0067, -0.04),
        ("Pinky",  -0.075, -0.0250, 0.021, 0.014, 0.011, 0.0058, -0.09),
    ]
    for fi, (fname, m_ly, m_lz, l1, l2, l3, br, splay) in enumerate(finger_specs):
        if not grip_mode:
            # Natural relaxed martial cascade curl (食指微曲 -> 小指渐收)
            a1 = math.radians(16.0 + fi * 7.5)
            a2 = math.radians(22.0 + fi * 7.0)
            a3 = math.radians(13.0 + fi * 4.0)
            z_tilt = splay
        else:
            # Tight 360-degree wrap around the diagonal cord-wrapped sword hilt!
            # Hilt runs diagonally at ~54 deg in (-Y, +Z), radius ~0.0145m inside palm (-lx ~ 0.024m)
            a1 = math.radians(64.0 + fi * 4.0)
            a2 = math.radians(86.0 + fi * 2.0)
            a3 = math.radians(62.0)
            z_tilt = 0.22 - fi * 0.03  # angled naturally along diagonal hammer-grip!

        # Kinematic chain in local hand coordinates (curling from -Y toward -X palmar!)
        p0 = Vector((-0.003 if grip_mode else 0.0, m_ly + 0.004, m_lz))
        j0 = Vector((-0.004 if grip_mode else 0.0, m_ly, m_lz))
        d1 = Vector((-math.sin(a1), -math.cos(a1), z_tilt)).normalized()
        j1 = j0 + d1 * l1
        d2 = Vector((-math.sin(a1 + a2), -math.cos(a1 + a2), z_tilt * 0.6)).normalized()
        j2 = j1 + d2 * l2
        d3 = Vector((-math.sin(a1 + a2 + a3), -math.cos(a1 + a2 + a3), z_tilt * 0.3)).normalized()
        j3 = j2 + d3 * l3

        # Subdivide joints for smooth PIP/DIP knuckle bends & tapered finger pad
        f_chain = [
            p0,
            j0,
            j0.lerp(j1, 0.52),
            j1,
            j1.lerp(j2, 0.52),
            j2,
            j2.lerp(j3, 0.65),
            j3,
        ]
        f_rads = [
            (br * 1.08, br * 1.12),
            (br * 1.02, br * 1.05),
            (br * 0.92, br * 0.95),
            (br * 0.95, br * 0.96),  # PIP knuckle subtle fullness
            (br * 0.84, br * 0.86),
            (br * 0.85, br * 0.85),  # DIP knuckle
            (br * 0.74, br * 0.78),  # plump distal pad
            (br * 0.42, br * 0.46),  # rounded fingertip
        ]
        pts_world = [P_loc(v.x, v.y, v.z) for v in f_chain]
        bm_fg = create_loft_tube_bm(pts_world, f_rads, segs=12)
        h_objs.append(add_modifiers(new_gu_obj(f"{prefix}_{fname}", bm_fg, mats["mat_skin_body"]), subsurf_levels=1))

    # 3. Opposing Anatomical Thumb + Full Thenar Webbing (虎口连蹼 — fixes "不合常规"!)
    if not grip_mode:
        t_chain = [
            Vector((-0.005, -0.026, 0.018)),   # CMC root deep in radial-volar wrist
            Vector((-0.011, -0.044, 0.033)),   # MCP joint with plump thenar cone
            Vector((-0.016, -0.062, 0.040)),   # proximal phalanx
            Vector((-0.020, -0.077, 0.039)),   # IP joint curving gently inward toward index
            Vector((-0.023, -0.090, 0.034)),   # distal thumb pad
        ]
    else:
        # Locked firmly across the cord-wrapped hilt over the index/middle finger!
        t_chain = [
            Vector((-0.006, -0.026, 0.018)),
            Vector((-0.018, -0.042, 0.034)),
            Vector((-0.034, -0.054, 0.033)),
            Vector((-0.044, -0.064, 0.020)),
            Vector((-0.040, -0.071, 0.006)),
        ]
    t_rads = [(0.0125, 0.0135), (0.0102, 0.0108), (0.0082, 0.0086), (0.0078, 0.0082), (0.0052, 0.0058)]
    bm_th = create_loft_tube_bm([P_loc(v.x, v.y, v.z) for v in t_chain], t_rads, segs=12)
    h_objs.append(add_modifiers(new_gu_obj(f"{prefix}_Thumb", bm_th, mats["mat_skin_body"]), subsurf_levels=1))

    # Smooth Thumb-Index Webbing Bridge (虎口蹼面)
    web_grid = [
        [P_loc(-0.004, -0.040, 0.028), P_loc(0.004, -0.048, 0.030)],
        [P_loc(-0.012, -0.052, 0.034), P_loc(0.002, -0.064, 0.031)],
    ]
    obj_web = new_gu_obj(f"{prefix}_ThumbWeb", create_grid_surface_bm(web_grid), mats["mat_skin_body"])
    add_modifiers(obj_web, solidify_thickness=0.0035, subsurf_levels=2)
    h_objs.append(obj_web)

    return h_objs


# ==============================================================================
# 3. GARMENT, COAXIAL SLEEVE-BRACER TUCK, SWORD BALDRIC & BOOTS (Fixes 2 & 5)
# ==============================================================================
def _eval_coaxial_arm_point(side: float, s: float) -> tuple[float, float, float]:
    """
    Continuous 3D arm centerline emerging tangent to the natural 22-deg sloping torso shoulder dome
    at |x|=0.172, y=1.352 (top=1.404m) with ZERO boxy cliff step and ZERO upward ball-joint bump!
    """
    p0 = Vector((side * 0.132, 1.366,  0.000))
    p1 = Vector((side * 0.224, 1.334,  0.012))
    p2 = Vector((side * 0.300, 1.190,  0.035))
    p3 = Vector((side * 0.350, 0.990,  0.090))
    if s <= 0.46:
        t = s / 0.46
        u = 1.0 - t
        v = (u * u) * p0 + (2.0 * u * t) * p1 + (t * t) * p2
    else:
        t = (s - 0.46) / 0.54
        c_mid = Vector((side * 0.328, 1.088, 0.064))
        u = 1.0 - t
        v = (u * u) * p2 + (2.0 * u * t) * c_mid + (t * t) * p3
    return (v.x, v.y, v.z)


def _eval_torso_envelope(y: float) -> tuple[float, float, float]:
    """Exact interpolated (rx, rz, z_shift) of Gu_TorsoRobe at height y for leak-free collar & baldric conformity."""
    rings = [
        (0.910, 0.140, 0.112,  0.000),
        (1.005, 0.143, 0.115,  0.000),
        (1.042, 0.154, 0.124,  0.004),
        (1.120, 0.156, 0.124,  0.004),
        (1.220, 0.160, 0.125,  0.004),
        (1.310, 0.168, 0.118,  0.002),
        (1.378, 0.172, 0.106,  0.000),
        (1.425, 0.146, 0.090, -0.003),
        (1.458, 0.100, 0.076, -0.006),
        (1.476, 0.070, 0.068, -0.006),
    ]
    if y <= rings[0][0]:
        return rings[0][1], rings[0][2], rings[0][3]
    if y >= rings[-1][0]:
        return rings[-1][1], rings[-1][2], rings[-1][3]
    for i in range(len(rings) - 1):
        y0, rx0, rz0, zs0 = rings[i]
        y1, rx1, rz1, zs1 = rings[i + 1]
        if y0 <= y <= y1:
            t = (y - y0) / max(1e-5, y1 - y0)
            return rx0 + t * (rx1 - rx0), rz0 + t * (rz1 - rz0), zs0 + t * (zs1 - zs0)
    return 0.160, 0.120, 0.0


def build_gu_garment_and_boots_master(mats: dict[str, bpy.types.Material]) -> list[bpy.types.Object]:
    objs: list[bpy.types.Object] = []

    # ---- 1. Tailored Song-Ming Upper Robe with Natural Sloping Trapezius-Deltoid Dome ----
    torso_ys = [0.910, 1.005, 1.042, 1.120, 1.220, 1.310, 1.378, 1.425, 1.458, 1.476]
    t_grid: list[list[tuple[float, float, float]]] = []
    u_t = 48
    for ty in torso_ys:
        trx, trz, tzs = _eval_torso_envelope(ty)
        blouse_amp = math.exp(-(((ty - 1.044) / 0.032) ** 2)) * 0.0040
        trow = []
        for iu in range(u_t):
            ang = (iu / u_t) * math.tau
            sx, cz = math.sin(ang), math.cos(ang)
            flute = math.cos(ang * 8.0) * blouse_amp
            back_seam = -0.0022 * max(0.0, -cz) * math.exp(-((sx * 16.0) ** 2)) if ty > 1.02 else 0.0
            front_step = 0.0020 * max(0.0, cz) * _smoothstep(-0.04, 0.04, sx - (1.26 - ty) * 0.30)
            trow.append((sx * (trx + flute), ty, cz * (trz + flute) + tzs + back_seam + front_step))
        t_grid.append(trow)
    obj_torso = new_gu_obj("Gu_TorsoRobe", create_grid_surface_bm(t_grid, closed_u=True, u_scale=1.6), mats["mat_cloth_robe"])
    add_modifiers(obj_torso, solidify_thickness=0.0040, bevel_width=0.0010, subsurf_levels=1)
    objs.append(obj_torso)

    # ---- 2. Overlap-Safe 360-Degree Song-Ming Cross-Collars (交领右衽: OuterOverL > InnerL > OuterUnderR > InnerR) ----
    def build_standing_collar_band(
        cname: str,
        is_outer: bool,
        right_side: bool,
        mat_name: str,
    ) -> bpy.types.Object:
        c_grid: list[list[tuple[float, float, float]]] = []
        steps_s = 20
        side_s = 1.0 if right_side else -1.0
        for i in range(steps_s):
            ts = i / (steps_s - 1)
            if ts <= 0.45:
                tn = ts / 0.45
                ang = math.pi - side_s * tn * (math.pi * 0.52)
                sx_n, cz_n = math.sin(ang), math.cos(ang)
                r_base_x = 0.055 if not is_outer else 0.067
                r_base_z = 0.053 if not is_outer else 0.065
                y_bot = 1.460 if not is_outer else 1.456
                y_top = 1.500 if not is_outer else 1.496
                x_b, z_b = sx_n * (r_base_x + 0.015), cz_n * (r_base_z + 0.013) - 0.006
                x_t, z_t = sx_n * r_base_x, cz_n * r_base_z - 0.006
                c_grid.append([
                    (x_b, y_bot, z_b),
                    (0.5 * (x_b + x_t), 0.5 * (y_bot + y_top), 0.5 * (z_b + z_t) + (0.001 if cz_n > 0 else -0.001)),
                    (x_t, y_top, z_t),
                ])
            else:
                tf = (ts - 0.45) / 0.55
                if not is_outer:
                    if not right_side:
                        # Left white inner collar: rides smoothly inside OuterCollar_OverL down to y=1.245, then tucks cleanly under!
                        y_c = 1.482 - tf * 0.245
                        x_in = -0.052 + tf * 0.068
                        x_out = x_in - 0.022
                        layer_lift = 0.0084 * (1.0 - 0.55 * _smoothstep(0.75, 1.0, tf))
                    else:
                        # Right white inner collar: tucks cleanly underneath at chest center (never pokes through OverL!)
                        y_c = 1.482 - tf * 0.175
                        x_in = 0.052 * (1.0 - tf) + 0.004 * tf
                        x_out = x_in + 0.022
                        layer_lift = 0.0056 * (1.0 - 0.82 * _smoothstep(0.45, 0.95, tf))
                else:
                    if not right_side:
                        # Dominant Left-over-Right celadon brocade lapel sweeping in a gentle S-curve to right waist!
                        y_c = 1.478 - tf * 0.470
                        s_curve = tf + 0.06 * math.sin(tf * math.pi)
                        x_in = -0.064 + s_curve * (0.126 + 0.064)
                        x_out = x_in - 0.036
                        layer_lift = 0.0122
                    else:
                        # Right under-lapel tucking smoothly beneath Left-over-Right lapel at sternum!
                        y_c = 1.478 - tf * 0.215
                        x_in = 0.064 * (1.0 - tf) + 0.008 * tf
                        x_out = x_in + 0.034
                        layer_lift = 0.0082 * (1.0 - 0.78 * _smoothstep(0.50, 0.98, tf))

                trx_c, trz_c, tzs_c = _eval_torso_envelope(y_c)
                z_surf_in = trz_c * math.sqrt(max(0.10, 1.0 - (x_in / max(0.08, trx_c)) ** 2)) + tzs_c
                z_surf_out = trz_c * math.sqrt(max(0.10, 1.0 - (x_out / max(0.08, trx_c)) ** 2)) + tzs_c
                c_grid.append([
                    (x_out, y_c - 0.005, z_surf_out + layer_lift - 0.0012),
                    (0.5 * (x_in + x_out), y_c, 0.5 * (z_surf_in + z_surf_out) + layer_lift + 0.0010),
                    (x_in, y_c + 0.005, z_surf_in + layer_lift),
                ])

        v_rng = (0.08, 0.40) if not is_outer else (0.52, 0.70)
        bm_c = create_grid_surface_bm(c_grid, u_scale=0.35, v_range=v_rng)
        obj_c = new_gu_obj(cname, bm_c, mats[mat_name], uv_fn=(_uv_band1_collar if is_outer else _uv_band0_cloth))
        add_modifiers(obj_c, solidify_thickness=0.0032, bevel_width=0.0008, subsurf_levels=2)
        return obj_c

    objs.append(build_standing_collar_band("Gu_InnerCollar_L", False, False, "mat_cloth_white"))
    objs.append(build_standing_collar_band("Gu_InnerCollar_R", False, True, "mat_cloth_white"))
    objs.append(build_standing_collar_band("Gu_OuterCollar_OverL", True, False, "mat_cloth_trim"))
    objs.append(build_standing_collar_band("Gu_OuterCollar_UnderR", True, True, "mat_cloth_trim"))

    for is_out, m_k, r_z, y0, y1, v_r in [
        (False, "mat_cloth_white", -0.059, 1.460, 1.500, (0.10, 0.35)),
        (True,  "mat_cloth_trim",  -0.071, 1.456, 1.496, (0.53, 0.69)),
    ]:
        nape_grid = [
            [(-0.024, y0, r_z + 0.004), (0.0, y0, r_z), (0.024, y0, r_z + 0.004)],
            [(-0.022, y1, r_z + 0.006), (0.0, y1, r_z + 0.002), (0.022, y1, r_z + 0.006)],
        ]
        obj_nb = new_gu_obj(f"Gu_NapeBridge_{is_out}", create_grid_surface_bm(nape_grid, v_range=v_r), mats[m_k])
        add_modifiers(obj_nb, solidify_thickness=0.0036, bevel_width=0.0008, subsurf_levels=1)
        objs.append(obj_nb)

    # ---- 3. Tangent Drop-Shoulder Coaxial Pleated Sleeve -> Rolled-Lip Bracer -> Folded White Cuff ----
    for side in (-1.0, 1.0):
        sl_rows: list[list[tuple[float, float, float]]] = []
        s_steps = 18
        u_sl = 28
        for i_s in range(s_steps):
            t_s = i_s / (s_steps - 1)
            s_val = t_s * 0.64
            cx, cy, cz = _eval_coaxial_arm_point(side, s_val)
            cx_n, cy_n, cz_n = _eval_coaxial_arm_point(side, min(1.0, s_val + 0.03))
            tang = (G(cx_n, cy_n, cz_n) - G(cx, cy, cz)).normalized()
            ax_u = tang.cross(Vector((0.0, 1.0, 0.0))).normalized()
            ax_v = ax_u.cross(tang).normalized()

            # Tangent shoulder root (r=0.048 inside chest -> r=0.054 at deltoid emergence -> r=0.056 forearm gather)
            if s_val < 0.45:
                tp = s_val / 0.45
                r_base = 0.048 + math.sin(tp * math.pi * 0.62) * 0.0085
                drape_drop = -math.sin(tp * math.pi * 0.85) * 0.008
            else:
                tt = (s_val - 0.45) / (0.64 - 0.45)
                r_base = 0.0565 * (1.0 - _smoothstep(0.0, 0.72, tt)) + 0.0285 * _smoothstep(0.0, 0.72, tt)
                drape_drop = -0.006 * (1.0 - _smoothstep(0.0, 0.55, tt))

            pleat_amp = 0.0038 * math.exp(-(((s_val - 0.50) / 0.075) ** 2)) * (1.0 - _smoothstep(0.55, 0.61, s_val))
            c_bl = G(cx, cy + drape_drop, cz)
            srow: list[tuple[float, float, float]] = []
            for iu in range(u_sl):
                ang = (iu / u_sl) * math.tau
                r_cur = r_base + math.cos(ang * 10.0) * pleat_amp
                # Slightly fuller front-to-back depth near shoulder cap to match torso thickness seamlessly
                depth_scale = 1.14 - 0.12 * _smoothstep(0.0, 0.35, s_val)
                p_bl = c_bl + ax_u * (math.cos(ang) * (r_cur * depth_scale)) + ax_v * (math.sin(ang) * r_cur)
                srow.append(G_to_godot(p_bl))
            sl_rows.append(srow)

        bm_sl = create_grid_surface_bm(sl_rows, closed_u=True, u_scale=1.2)
        c_root_v = bm_sl.verts.new(G(*_eval_coaxial_arm_point(side, 0.0)))
        c_end_v = bm_sl.verts.new(G(*_eval_coaxial_arm_point(side, 0.64)))
        bm_sl.verts.ensure_lookup_table()
        base_idx = (s_steps - 1) * u_sl
        for iu in range(u_sl):
            iun = (iu + 1) % u_sl
            bm_sl.faces.new((bm_sl.verts[iun], bm_sl.verts[iu], c_root_v))
            bm_sl.faces.new((bm_sl.verts[base_idx + iu], bm_sl.verts[base_idx + iun], c_end_v))
        obj_sl = new_gu_obj(f"Gu_Sleeve_{side}", bm_sl, mats["mat_cloth_robe"])
        add_modifiers(obj_sl, subsurf_levels=1)
        objs.append(obj_sl)

        # (c) Coaxial Multi-Layered Calfskin & Antique-Bronze Forearm Bracer (s = 0.565 .. 0.945)
        br_rows: list[list[tuple[float, float, float]]] = []
        b_steps = 15
        u_br = 24
        for ib in range(b_steps):
            tb = ib / (b_steps - 1)
            s_b = 0.565 + tb * (0.945 - 0.565)
            cx, cy, cz = _eval_coaxial_arm_point(side, s_b)
            cx_n, cy_n, cz_n = _eval_coaxial_arm_point(side, min(1.0, s_b + 0.025))
            tang = (G(cx_n, cy_n, cz_n) - G(cx, cy, cz)).normalized()
            ax_u = tang.cross(Vector((0.0, 1.0, 0.0))).normalized()
            ax_v = ax_u.cross(tang).normalized()

            flare_top = 0.0042 * math.exp(-((tb / 0.11) ** 2))
            welt_bot = 0.0020 * math.exp(-(((tb - 0.96) / 0.07) ** 2))
            wrap_step = 0.0018 * math.sin(tb * math.pi * 6.0)
            r_b = 0.0405 * (1.0 - tb) + 0.0332 * tb + flare_top + welt_bot + wrap_step
            c_bl = G(cx, cy, cz)
            brow_pts = []
            for iu in range(u_br):
                ang = (iu / u_br) * math.tau
                diag_ridge = 0.0012 * math.cos(tb * math.pi * 6.0 + math.sin(ang) * 1.4)
                p_bl = c_bl + ax_u * (math.cos(ang) * (r_b + diag_ridge)) + ax_v * (math.sin(ang) * (r_b * 0.96 + diag_ridge))
                brow_pts.append(G_to_godot(p_bl))
            br_rows.append(brow_pts)

        bm_bracer = create_grid_surface_bm(br_rows, closed_u=True, u_scale=1.5, v_range=(0.73, 0.86))
        obj_bracer = new_gu_obj(f"Gu_Bracer_{side}", bm_bracer, mats["mat_leather_dark"], uv_fn=_uv_band2_sash)
        add_modifiers(obj_bracer, solidify_thickness=0.0042, solidify_offset=-1.0, bevel_width=0.0009, subsurf_levels=1)
        objs.append(obj_bracer)

        # Dorsal Sculpted Antique Dark-Bronze Guard Plate
        plate_grid: list[list[tuple[float, float, float]]] = []
        for ip in range(7):
            tp = ip / 6.0
            s_p = 0.61 + tp * 0.28
            cx, cy, cz = _eval_coaxial_arm_point(side, s_p)
            r_pl = (0.0415 * (1.0 - tp) + 0.0355 * tp) + 0.0022
            w_ang = 0.42 * (1.0 - 0.22 * tp)
            prow_g = []
            for ja in (-1.0, 0.0, 1.0):
                ang_p = (0.0 if side > 0 else math.pi) + ja * w_ang
                prow_g.append((cx + math.cos(ang_p) * r_pl, cy, cz + math.sin(ang_p) * r_pl * 0.96))
            plate_grid.append(prow_g)
        obj_pl = new_gu_obj(f"Gu_BracerPlate_{side}", create_grid_surface_bm(plate_grid), mats["mat_bronze_dark"])
        add_modifiers(obj_pl, solidify_thickness=0.0026, bevel_width=0.0008, subsurf_levels=1)
        objs.append(obj_pl)

        # (d) Coaxial Folded Warm-Ivory Inner Shirt Cuff
        cf_pts = [_eval_coaxial_arm_point(side, sv) for sv in (0.925, 0.960, 0.988, 1.002)]
        cf_rads = [(0.0285, 0.0275), (0.0305, 0.0295), (0.0295, 0.0285), (0.0245, 0.0235)]
        bm_cf = create_loft_tube_bm(cf_pts, cf_rads, segs=18, cap_start=False, cap_end=True, v_range=(0.10, 0.36))
        objs.append(add_modifiers(new_gu_obj(f"Gu_InnerCuff_{side}", bm_cf, mats["mat_cloth_white"]), bevel_width=0.0007, subsurf_levels=1))

    # Left Hand baked onto body mesh
    wx_l, wy_l, wz_l = _eval_coaxial_arm_point(-1.0, 1.00)
    wx_lp, wy_lp, wz_lp = _eval_coaxial_arm_point(-1.0, 0.92)
    dir_fore_l = (Vector((wx_l, wy_l, wz_l)) - Vector((wx_lp, wy_lp, wz_lp))).normalized()
    y_ax_l = -dir_fore_l
    z_ax_l = Vector((0.12, 0.22, 0.96)).normalized()
    x_ax_l = y_ax_l.cross(z_ax_l).normalized()
    z_ax_l = x_ax_l.cross(y_ax_l).normalized()
    orig_l = Vector((wx_l, wy_l, wz_l))

    def left_hand_to_godot(v_loc: Vector) -> tuple[float, float, float]:
        wp = orig_l + x_ax_l * v_loc.x + y_ax_l * v_loc.y + z_ax_l * v_loc.z
        return (wp.x, wp.y, wp.z)

    objs.extend(_build_articulated_hand_objs(mats, "Gu_Hand_L", -1.0, False, left_hand_to_godot))

    # ---- 4. Authentic Back-Conforming Embroidered Sword Suspension Y-Harness & Bronze Buckle ----
    # Keeps the front Song-Ming 交领右衽 chest 100% pure & uncrossed (matching Master A & Master B 1:1!),
    # while anchoring the back scabbard physically into both upper shoulder collar seams and the back waist sash
    # with +8mm guaranteed clearance outside Gu_TorsoRobe's back surface (ZERO poke-through, ZERO hip loop)!
    def build_back_strap_segment(
        sname: str,
        ang_a: float,
        y_a: float,
        ang_b: float,
        y_b: float,
    ) -> bpy.types.Object:
        seg_rows: list[list[tuple[float, float, float]]] = []
        n_st = 16
        for k in range(n_st):
            tk = k / (n_st - 1)
            ang = ang_a + tk * (ang_b - ang_a)
            yk = y_a + tk * (y_b - y_a)
            trx_k, trz_k, tzs_k = _eval_torso_envelope(yk)
            sx_k, cz_k = math.sin(ang), math.cos(ang)
            clear_k = 0.0082
            px_k = sx_k * (trx_k + clear_k)
            pz_k = cz_k * (trz_k + clear_k) + tzs_k
            nrm_k = Vector((sx_k, 0.0, cz_k)).normalized()
            tang_k = Vector(((ang_b - ang_a) * math.cos(ang) * 0.14, y_b - y_a, -(ang_b - ang_a) * math.sin(ang) * 0.12)).normalized()
            binorm_k = tang_k.cross(nrm_k).normalized()
            w_h = 0.0105
            c_v = Vector((px_k, yk, pz_k))
            p0 = c_v - binorm_k * w_h
            p1 = c_v + nrm_k * 0.0012
            p2 = c_v + binorm_k * w_h
            seg_rows.append([(p0.x, p0.y, p0.z), (p1.x, p1.y, p1.z), (p2.x, p2.y, p2.z)])
        obj_s = new_gu_obj(sname, create_grid_surface_bm(seg_rows, u_scale=0.35, v_range=(0.53, 0.69)), mats["mat_cloth_trim"])
        add_modifiers(obj_s, solidify_thickness=0.0028, bevel_width=0.0007, subsurf_levels=1)
        return obj_s

    # Upper-left shoulder seam -> Bronze back suspension ring -> Lower-right back waist sash + Upper-right shoulder anchor
    objs.append(build_back_strap_segment("Gu_SwordHarness_UL", math.pi + 0.56, 1.448, math.pi + 0.04, 1.258))
    objs.append(build_back_strap_segment("Gu_SwordHarness_UR", math.pi - 0.52, 1.446, math.pi + 0.04, 1.258))
    objs.append(build_back_strap_segment("Gu_SwordHarness_LowR", math.pi + 0.04, 1.242, math.pi - 0.68, 1.008))
    objs.append(build_back_strap_segment("Gu_SwordHarness_LowL", math.pi + 0.04, 1.242, math.pi + 0.68, 1.008))

    # Antique Dark-Bronze Back Suspension Ring Clasp (乌铜负剑环扣 centered on the back scabbard's 剑璏 slide!)
    ring_pts = []
    for ri in range(17):
        ra = (ri / 16.0) * math.tau
        ring_pts.append((-0.006 + math.cos(ra) * 0.022, 1.250 + math.sin(ra) * 0.022, -0.140))
    bm_rng = create_loft_tube_bm(ring_pts, [(0.0042, 0.0038)] * len(ring_pts), segs=8, cap_start=False, cap_end=False)
    objs.append(add_modifiers(new_gu_obj("Gu_SwordBackBuckle", bm_rng, mats["mat_bronze_dark"]), subsurf_levels=1))

    # ---- 5. 4-Fold Herringbone Waist Sash + Side Tie + Multi-Panel Split Sword-Robe + Calfskin Boots ----
    sash_ys = [0.900, 0.928, 0.956, 0.985, 1.014]
    sash_grid = []
    for iy, sy in enumerate(sash_ys):
        srow = []
        fold_r = 0.0035 * (1.0 if iy % 2 == 1 else -0.3)
        for iu in range(40):
            ang = (iu / 40.0) * math.tau
            sx, cz = math.sin(ang), math.cos(ang)
            srow.append((sx * (0.153 + fold_r), sy, cz * (0.125 + fold_r)))
        sash_grid.append(srow)
    obj_sash = new_gu_obj("Gu_WaistSash", create_grid_surface_bm(sash_grid, closed_u=True, u_scale=2.2, v_range=(0.73, 0.86)), mats["mat_cloth_sash"], uv_fn=_uv_band2_sash)
    add_modifiers(obj_sash, solidify_thickness=0.0045, bevel_width=0.0010, subsurf_levels=1)
    objs.append(obj_sash)

    # Carved dark-bronze & jade waist clasp + crisp side sash tails
    clasp_w = [(-0.025, 0.957, 0.130), (0.0, 0.957, 0.133), (0.025, 0.957, 0.130)]
    bm_wc = create_loft_tube_bm(clasp_w, [(0.014, 0.005), (0.016, 0.006), (0.014, 0.005)], segs=10)
    objs.append(add_modifiers(new_gu_obj("Gu_WaistClasp", bm_wc, mats["mat_bronze_dark"]), bevel_width=0.0008, subsurf_levels=1))

    for ti, (tx_off, t_len, tz_o) in enumerate([(0.0, 0.22, 0.082), (0.014, 0.16, 0.064)]):
        st_grid = []
        for k in range(6):
            tk = k / 5.0
            yk = 0.935 - tk * t_len
            xk = 0.128 + tx_off + tk * 0.012
            zk = tz_o - tk * 0.006
            st_grid.append([(xk, yk, zk - 0.014), (xk + 0.003, yk, zk), (xk, yk, zk + 0.014)])
        obj_st = new_gu_obj(f"Gu_SashTail_{ti}", create_grid_surface_bm(st_grid, u_scale=0.3, v_range=(0.74, 0.85)), mats["mat_cloth_sash"])
        add_modifiers(obj_st, solidify_thickness=0.0032, bevel_width=0.0008, subsurf_levels=1)
        objs.append(obj_st)

    # Multi-Panel Split Sword-Robe Lower Panels (Y = 0.252 .. 0.968)
    def build_robe_panel(
        pname: str,
        ang_start: float,
        ang_end: float,
        y_hem: float,
        y_top: float,
        r_offset: float,
        pleat_count: float,
        mat_key: str,
        skin_tag: float,
        diag_skew: float = 0.0,
    ) -> None:
        p_grid = []
        v_steps, u_steps = 13, 15
        for iv in range(v_steps):
            tv = iv / (v_steps - 1)
            y = y_hem + tv * (y_top - y_hem)
            hip_curve = math.sin(min(1.0, (1.0 - tv) * 1.45) * math.pi * 0.5)
            rx_base = 0.138 + hip_curve * 0.036 + (1.0 - tv) * 0.008 + r_offset
            rz_base = 0.112 + hip_curve * 0.032 + (1.0 - tv) * 0.006 + r_offset
            waist_gather = math.exp(-(((y - 0.938) / 0.036) ** 2)) * 0.0038
            hem_flute_amp = (1.0 - tv * 0.70) * 0.0052
            row = []
            for iu in range(u_steps):
                tu = iu / (u_steps - 1)
                ang = ang_start + (ang_end - ang_start) * tu + diag_skew * (1.0 - tv) * (1.0 - tu)
                flute = math.cos(tu * math.pi * pleat_count) * hem_flute_amp + math.cos(tu * math.pi * 6.0) * waist_gather
                y_adj = y - (0.010 * (tu - 0.5) if diag_skew != 0.0 and iv < 4 else 0.0)
                row.append((math.sin(ang) * (rx_base + flute), y_adj, math.cos(ang) * (rz_base + flute)))
            p_grid.append(row)
        obj_p = new_gu_obj(pname, create_grid_surface_bm(p_grid, u_scale=1.2), mats[mat_key], skin_tag=skin_tag)
        add_modifiers(obj_p, solidify_thickness=0.0040, bevel_width=0.0010, subsurf_levels=1)
        objs.append(obj_p)

    build_robe_panel("Gu_FrontApron", -0.68, 0.76, 0.252, 0.968, 0.008, 3.0, "mat_cloth_robe", SKIN_APRON_CENTER, diag_skew=0.04)
    build_robe_panel("Gu_BackApron", math.pi - 0.70, math.pi + 0.70, 0.256, 0.968, 0.007, 4.0, "mat_cloth_robe", SKIN_APRON_CENTER)
    build_robe_panel("Gu_LeftFlap", -math.pi + 0.64, -0.62, 0.274, 0.965, 0.003, 2.0, "mat_cloth_robe", SKIN_FLAP_LEFT)
    build_robe_panel("Gu_RightFlap", 0.68, math.pi - 0.64, 0.274, 0.965, 0.003, 2.0, "mat_cloth_robe", SKIN_FLAP_RIGHT)
    build_robe_panel("Gu_InnerLining_L", -1.06, -0.54, 0.292, 0.942, -0.005, 2.0, "mat_cloth_white", SKIN_FLAP_LEFT)
    build_robe_panel("Gu_InnerLining_R", 0.56, 1.06, 0.292, 0.942, -0.005, 2.0, "mat_cloth_white", SKIN_FLAP_RIGHT)

    # Sleek Inner Martial Trousers & Molded Calfskin Boots with Stitched Welt Soles
    for side in (-1.0, 1.0):
        lx = side * 0.094
        tr_pts = [(lx, 0.34, -0.002), (lx, 0.43, -0.004), (lx * 0.95, 0.56, -0.008), (lx * 0.90, 0.72, -0.010)]
        tr_rads = [(0.043, 0.044), (0.046, 0.047), (0.045, 0.045), (0.041, 0.041)]
        bm_leg = create_loft_tube_bm(tr_pts, tr_rads, segs=16)
        objs.append(add_modifiers(new_gu_obj(f"Gu_Trouser_{side}", bm_leg, mats["mat_cloth_dark"], skin_tag=SKIN_LEG_PURE), subsurf_levels=1))

        sole_grid = []
        for sy in (0.000, 0.009, 0.019):
            srow = []
            for s in range(20):
                ang = (s / 20.0) * math.tau
                sa, ca = math.sin(ang), math.cos(ang)
                z_len = 0.106 if ca >= 0.0 else 0.058
                x_wid = 0.045 * (1.0 - 0.18 * max(0.0, -ca) - 0.22 * (max(0.0, ca) ** 3))
                srow.append((lx + sa * x_wid, sy, 0.032 + ca * z_len))
            sole_grid.append(srow)
        bm_s = create_grid_surface_bm(sole_grid, closed_u=True, v_range=(0.885, 0.930))
        bot_v = bm_s.verts.new(G(lx, 0.000, 0.032))
        top_v = bm_s.verts.new(G(lx, 0.019, 0.032))
        bm_s.verts.ensure_lookup_table()
        for s in range(20):
            sn = (s + 1) % 20
            bm_s.faces.new((bm_s.verts[sn], bm_s.verts[s], bot_v))
            bm_s.faces.new((bm_s.verts[40 + s], bm_s.verts[40 + sn], top_v))
        objs.append(add_modifiers(new_gu_obj(f"Gu_BootSole_{side}", bm_s, mats["mat_sole_ash"], uv_fn=_uv_band3a_leather, skin_tag=SKIN_LEG_PURE), bevel_width=0.0014, subsurf_levels=1))

        boot_profiles = [
            (0.016, 0.044, 0.102, 0.056, 0.032),
            (0.046, 0.043, 0.096, 0.055, 0.028),
            (0.088, 0.041, 0.062, 0.051, 0.012),
            (0.148, 0.040, 0.048, 0.048, 0.002),
            (0.268, 0.046, 0.052, 0.052, 0.000),
            (0.368, 0.050, 0.056, 0.054, 0.002),
        ]
        b_grid = []
        for by, brx, brz_f, brz_b, bz_c in boot_profiles:
            brow = []
            ankle_fold = 0.0018 * math.cos((by - 0.09) * 85.0) * math.exp(-(((by - 0.105) / 0.035) ** 2))
            for s in range(20):
                ang = (s / 20.0) * math.tau
                sa, ca = math.sin(ang), math.cos(ang)
                zl = brz_f if ca >= 0.0 else brz_b
                xw = (brx + ankle_fold) * (1.0 - 0.20 * (max(0.0, ca) ** 3) * max(0.0, 1.0 - by / 0.11))
                brow.append((lx + sa * xw, by, bz_c + ca * (zl + ankle_fold)))
            b_grid.append(brow)
        bm_b = create_grid_surface_bm(b_grid, closed_u=True, v_range=(0.885, 0.932))
        cap_bv = bm_b.verts.new(G(lx, 0.368, 0.002))
        bm_b.verts.ensure_lookup_table()
        lb_b = (len(boot_profiles) - 1) * 20
        for s in range(20):
            bm_b.faces.new((bm_b.verts[lb_b + s], bm_b.verts[lb_b + ((s + 1) % 20)], cap_bv))
        objs.append(add_modifiers(new_gu_obj(f"Gu_Boot_{side}", bm_b, mats["mat_leather_dark"], uv_fn=_uv_band3a_leather, skin_tag=SKIN_LEG_PURE), bevel_width=0.0012, subsurf_levels=1))

    return objs


# ==============================================================================
# 4. BVH 56-RAY CONTACT AO + CURVATURE WEAR + SKIN TAG PRESERVATION
# ==============================================================================
def realize_and_bake_gu(
    objs: list[bpy.types.Object],
    out_name: str,
    rain_max_y: float = 0.36,
    ao_max_dist: float = 0.28,
) -> bpy.types.Object:
    bpy.ops.object.select_all(action='DESELECT')
    depsgraph = bpy.context.evaluated_depsgraph_get()
    eval_objs: list[bpy.types.Object] = []

    for src in objs:
        ev = src.evaluated_get(depsgraph)
        me = bpy.data.meshes.new_from_object(ev)
        src_tag_attr = src.data.attributes.get("gu_skin_tag")
        tag_val = float(src_tag_attr.data[0].value) if (src_tag_attr and len(src_tag_attr.data) > 0) else SKIN_DEFAULT
        _assign_skin_tag_attr(me, tag_val)
        new_o = bpy.data.objects.new(src.name + "_real", me)
        bpy.context.collection.objects.link(new_o)
        eval_objs.append(new_o)
        bpy.data.objects.remove(src, do_unlink=True)

    bpy.ops.object.select_all(action='DESELECT')
    for o in eval_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = eval_objs[0]
    bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = out_name

    mesh: bpy.types.Mesh = joined.data
    t_attr = mesh.attributes.get("gu_skin_tag")
    preserved_tags = [SKIN_DEFAULT] * len(mesh.vertices)
    if t_attr is not None and len(t_attr.data) == len(mesh.vertices):
        for vi in range(len(mesh.vertices)):
            preserved_tags[vi] = float(t_attr.data[vi].value)

    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    bm.normal_update()
    bvh = BVHTree.FromBMesh(bm, epsilon=1e-5)

    rays: list[Vector] = []
    golden = math.pi * (3.0 - math.sqrt(5.0))
    n_rays = 56
    for i in range(n_rays):
        z = 1.0 - (i / float(n_rays - 1)) * 1.72
        rad = math.sqrt(max(0.0, 1.0 - z * z))
        th = golden * i
        rays.append(Vector((math.cos(th) * rad, math.sin(th) * rad, z)).normalized())

    n_verts = len(bm.verts)
    vert_ao = [1.0] * n_verts
    vert_wear = [0.0] * n_verts
    vert_rain = [0.0] * n_verts

    for v in bm.verts:
        nrm = v.normal.normalized()
        if nrm.length < 1e-4:
            nrm = Vector((0.0, 0.0, 1.0))
        origin = v.co + nrm * 0.0022
        occ, tot = 0.0, 0.0
        for rdir in rays:
            nd = nrm.dot(rdir)
            if nd <= 0.05:
                continue
            tot += nd
            loc, _, _, dist = bvh.ray_cast(origin, rdir, ao_max_dist)
            if loc is not None and dist is not None:
                occ += nd * ((1.0 - min(1.0, dist / ao_max_dist)) ** 1.35)
        ao_val = max(0.08, min(1.0, 1.0 - (occ / max(1e-4, tot)) * 0.90))
        vert_ao[v.index] = ao_val

        conv_sum, conv_cnt = 0.0, 0
        for e in v.link_edges:
            if len(e.link_faces) == 2:
                f0, f1 = e.link_faces[0], e.link_faces[1]
                c_diff = f1.calc_center_median() - f0.calc_center_median()
                if c_diff.dot(f0.normal) < -1e-5:
                    conv_sum += min(1.0, f0.normal.angle(f1.normal, 0.0) / 1.05)
                conv_cnt += 1
        vert_wear[v.index] = max(0.0, min(1.0, (conv_sum / max(1, conv_cnt)) * ao_val))

        _, gy, _ = G_to_godot(v.co)
        if rain_max_y > 0.01 and gy < rain_max_y:
            vert_rain[v.index] = max(0.0, min(1.0, ((rain_max_y - gy) / rain_max_y) ** 1.35))

    smooth_ao = vert_ao[:]
    smooth_wear = vert_wear[:]
    for v in bm.verts:
        nbrs = [e.other_vert(v).index for e in v.link_edges]
        if nbrs:
            smooth_ao[v.index] = vert_ao[v.index] * 0.58 + sum(vert_ao[j] for j in nbrs) / len(nbrs) * 0.42
            smooth_wear[v.index] = vert_wear[v.index] * 0.62 + sum(vert_wear[j] for j in nbrs) / len(nbrs) * 0.38

    bm.to_mesh(mesh)
    bm.free()

    t_attr_post = mesh.attributes.get("gu_skin_tag")
    if t_attr_post is not None and not getattr(t_attr_post, "is_required", False):
        mesh.attributes.remove(t_attr_post)
    while len(mesh.color_attributes) > 0:
        mesh.color_attributes.remove(mesh.color_attributes[0])
    col_attr = mesh.color_attributes.new(name="COLOR_0", type='FLOAT_COLOR', domain='POINT')
    flat_rgba: list[float] = []
    for vi in range(len(mesh.vertices)):
        stag_v = preserved_tags[vi] if vi < len(preserved_tags) else SKIN_DEFAULT
        flat_rgba.extend((smooth_ao[vi], smooth_wear[vi], vert_rain[vi], stag_v))
    col_attr.data.foreach_set("color", flat_rgba)
    mesh.update()
    return joined


def export_glb(obj: bpy.types.Object, filename: str) -> str:
    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, filename)
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format='GLB',
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_normals=True,
        export_tangents=False,
        export_colors=True,
        export_materials='EXPORT',
    )
    return out_path


# ==============================================================================
# 5. PEACEFUL RIGHT HAND + BACK SCABBARD + SHEATHED HILT + 5-FINGER GRIP SWORD
# ==============================================================================
def _make_right_hand_frame_fn() -> Callable[[Vector], tuple[float, float, float]]:
    """Transform local hand coordinates into `hand_r` BoneAttachment3D local space (origin = (0.350, 0.990, 0.090))."""
    wx_r, wy_r, wz_r = _eval_coaxial_arm_point(1.0, 1.00)
    wx_rp, wy_rp, wz_rp = _eval_coaxial_arm_point(1.0, 0.92)
    dir_fore_r = (Vector((wx_r, wy_r, wz_r)) - Vector((wx_rp, wy_rp, wz_rp))).normalized()
    y_ax_r = -dir_fore_r
    z_ax_r = Vector((-0.12, 0.22, 0.96)).normalized()
    x_ax_r = y_ax_r.cross(z_ax_r).normalized()
    z_ax_r = x_ax_r.cross(y_ax_r).normalized()

    def right_hand_local_to_hand_r(v_loc: Vector) -> tuple[float, float, float]:
        wp = x_ax_r * v_loc.x + y_ax_r * v_loc.y + z_ax_r * v_loc.z
        return (wp.x, wp.y, wp.z)

    return right_hand_local_to_hand_r


def _build_sword_hilt_on_axis(
    mats: dict[str, bpy.types.Material],
    prefix: str,
    grip_center: Vector,
    axis_dir: Vector,
    flat_dir: Vector,
) -> list[bpy.types.Object]:
    """Build antique Song-Ming cord-wrapped hilt, bronze pommel + tassel, and ruyi cloud-lobed guard along axis_dir."""
    s_objs: list[bpy.types.Object] = []
    u_ax = axis_dir.normalized()
    f_ax = (flat_dir - u_ax * flat_dir.dot(u_ax)).normalized()
    w_ax = u_ax.cross(f_ax).normalized()

    def S(along: float, w_off: float = 0.0, f_off: float = 0.0) -> tuple[float, float, float]:
        p = grip_center + u_ax * along + w_ax * w_off + f_ax * f_off
        return (p.x, p.y, p.z)

    # 1. Chiseled Octagonal Antique Bronze Pommel (乌铜八棱剑首: along = -0.105 .. -0.082)
    pom_pts = [S(-0.108), S(-0.098), S(-0.084), S(-0.078)]
    pom_rads = [(0.013, 0.011), (0.020, 0.015), (0.017, 0.013), (0.013, 0.011)]
    bm_pom = create_loft_tube_bm(pom_pts, pom_rads, segs=8)
    s_objs.append(add_modifiers(new_gu_obj(f"{prefix}_Pommel", bm_pom, mats["mat_bronze_dark"]), bevel_width=0.0008, subsurf_levels=1))

    # Subtle twin silk pommel cord & celadon jade bead tassel
    tas_pts = [
        S(-0.110),
        (S(-0.122)[0], S(-0.122)[1] - 0.018, S(-0.122)[2] - 0.006),
        (S(-0.128)[0], S(-0.128)[1] - 0.048, S(-0.128)[2] - 0.010),
        (S(-0.130)[0], S(-0.130)[1] - 0.082, S(-0.130)[2] - 0.012),
    ]
    bm_tas = create_loft_tube_bm(tas_pts, [(0.0035, 0.0035), (0.0052, 0.0052), (0.0075, 0.0075), (0.0022, 0.0022)], segs=10, v_range=(0.54, 0.68))
    s_objs.append(add_modifiers(new_gu_obj(f"{prefix}_Tassel", bm_tas, mats["mat_cloth_trim"]), subsurf_levels=1))

    # 2. Cord-Wrapped Grip (缠缑剑柄: along = -0.078 .. +0.064) with 9 sculpted cord ridges!
    g_pts = []
    g_rads = []
    for k in range(19):
        tk = k / 18.0
        al = -0.078 + tk * 0.142
        rib = 0.0014 * (1.0 if k % 2 == 1 else -0.5)
        g_pts.append(S(al))
        g_rads.append((0.0136 + rib, 0.0108 + rib))
    bm_grp = create_loft_tube_bm(g_pts, g_rads, segs=12, v_range=(0.74, 0.85))
    s_objs.append(add_modifiers(new_gu_obj(f"{prefix}_Grip", bm_grp, mats["mat_cloth_sash"]), subsurf_levels=1))

    # 3. Sculpted Ruyi Cloud-Lobed Antique Bronze Guard (如意云头剑格: along = +0.064 .. +0.086)
    gd_pts = [
        S(0.074, -0.056, 0.0),
        S(0.070, -0.036, 0.0),
        S(0.075,  0.000, 0.0),
        S(0.070,  0.036, 0.0),
        S(0.074,  0.056, 0.0),
    ]
    gd_rads = [(0.0055, 0.0065), (0.0135, 0.0115), (0.0185, 0.0145), (0.0135, 0.0115), (0.0055, 0.0065)]
    bm_gd = create_loft_tube_bm(gd_pts, gd_rads, segs=12)
    s_objs.append(add_modifiers(new_gu_obj(f"{prefix}_Guard", bm_gd, mats["mat_bronze_dark"]), bevel_width=0.0010, subsurf_levels=1))

    col_pts = [S(0.080), S(0.098)]
    bm_cl = create_loft_tube_bm(col_pts, [(0.018, 0.010), (0.016, 0.008)], segs=8)
    s_objs.append(add_modifiers(new_gu_obj(f"{prefix}_BladeCollar", bm_cl, mats["mat_bronze_dark"]), bevel_width=0.0008, subsurf_levels=1))
    return s_objs


def build_gu_weapons_and_hands_glbs() -> list[str]:
    exported: list[str] = []
    rh_fn = _make_right_hand_frame_fn()

    # ---- A. Peaceful Relaxed Right Hand (`prop_gu_hand_r_peaceful.glb`) ----
    mats = reset_scene()
    rh_peace_objs = _build_articulated_hand_objs(mats, "Gu_Hand_R_Peaceful", 1.0, False, rh_fn)
    joined_rh = realize_and_bake_gu(rh_peace_objs, "Prop_Gu_HandR_Peaceful", rain_max_y=0.0, ao_max_dist=0.10)
    exported.append(export_glb(joined_rh, "prop_gu_hand_r_peaceful.glb"))

    # ---- B. Diagonal Back Scabbard (`prop_gu_back_scabbard.glb` in `chest` local space: chest = (0, 1.34, 0)) ----
    mats = reset_scene()
    p_mouth = Vector((0.128, 0.138, -0.156))   # sits cleanly behind right shoulder with zero cloth clipping!
    p_tip = Vector((-0.215, -0.685, -0.164))   # sits cleanly behind left hip!
    sc_axis = (p_mouth - p_tip).normalized()   # points up-right toward mouth!
    sc_flat = Vector((0.0, 0.0, -1.0))

    sc_objs: list[bpy.types.Object] = []
    sc_pts = [tuple(p_tip.lerp(p_mouth, k / 8.0)) for k in range(9)]
    sc_rads = [(0.016, 0.010)] + [(0.022, 0.013)] * 7 + [(0.024, 0.014)]
    bm_sc = create_loft_tube_bm(sc_pts, sc_rads, segs=8, v_range=(0.885, 0.930))
    sc_objs.append(add_modifiers(new_gu_obj("Gu_ScabbardWood", bm_sc, mats["mat_ebony_wood"]), bevel_width=0.0010, subsurf_levels=1))

    # Throat bronze fitting, carved middle suspension slide (剑璏 connecting directly to back buckle!), and chape (剑珌)
    for tag_n, t0, t1, r_s in [("Chape", 0.0, 0.11, 1.12), ("Slide", 0.48, 0.62, 1.16), ("Throat", 0.88, 1.00, 1.15)]:
        f_pts = [tuple(p_tip.lerp(p_mouth, t0)), tuple(p_tip.lerp(p_mouth, t1))]
        bm_f = create_loft_tube_bm(f_pts, [(0.022 * r_s, 0.013 * r_s)] * 2, segs=8)
        sc_objs.append(add_modifiers(new_gu_obj(f"Gu_Scabbard_{tag_n}", bm_f, mats["mat_bronze_dark"]), bevel_width=0.0009, subsurf_levels=1))

    joined_sc = realize_and_bake_gu(sc_objs, "Prop_Gu_BackScabbard", rain_max_y=0.0)
    exported.append(export_glb(joined_sc, "prop_gu_back_scabbard.glb"))

    # ---- C. Sheathed Sword Hilt in Back Scabbard (`prop_gu_sword_hilt_sheathed.glb`) ----
    mats = reset_scene()
    hilt_c_back = p_mouth + sc_axis * 0.095
    sh_objs = _build_sword_hilt_on_axis(mats, "Gu_Sheathed", hilt_c_back, -sc_axis, sc_flat)
    joined_sh = realize_and_bake_gu(sh_objs, "Prop_Gu_SwordHiltSheathed", rain_max_y=0.0)
    exported.append(export_glb(joined_sh, "prop_gu_sword_hilt_sheathed.glb"))

    # ---- D. Unsheathed `三尺青锋` + Closed 5-Finger Sword-Grip Right Hand (`prop_gu_qingfeng_unsheathed.glb`) ----
    mats = reset_scene()
    un_objs: list[bpy.types.Object] = []
    # 1. Closed 5-finger right hand wrapped around local grip channel (-0.025, -0.056, +0.016)
    un_objs.extend(_build_articulated_hand_objs(mats, "Gu_Hand_R_Grip", 1.0, True, rh_fn))

    # 2. Exact sword axis passing directly through the closed palmar grip tunnel!
    g_p0 = Vector(rh_fn(Vector((-0.024, -0.072, -0.012))))  # pinky edge of closed palm
    g_p1 = Vector(rh_fn(Vector((-0.022, -0.044,  0.036))))  # index/thumb edge of closed palm
    grip_mid = (g_p0 + g_p1) * 0.5
    sw_axis = (g_p1 - g_p0).normalized()
    sw_flat = Vector(rh_fn(Vector((1.0, 0.0, 0.0)))) - Vector(rh_fn(Vector((0.0, 0.0, 0.0))))

    un_objs.extend(_build_sword_hilt_on_axis(mats, "Gu_Drawn", grip_mid, sw_axis, sw_flat))

    # 3. 8-Bevel Forged Steel Double-Fullered `三尺青锋` Blade extending cleanly along `sw_axis`!
    u_ax = sw_axis
    f_ax = (sw_flat - u_ax * sw_flat.dot(sw_flat)).normalized()
    w_ax = u_ax.cross(f_ax).normalized()

    def B_pt(along: float, w_o: float, f_o: float) -> tuple[float, float, float]:
        p = grip_mid + u_ax * along + w_ax * w_o + f_ax * f_o
        return (p.x, p.y, p.z)

    bl_rows: list[list[tuple[float, float, float]]] = []
    bl_stations = [
        (0.095, 0.0195, 0.0046),
        (0.240, 0.0185, 0.0043),
        (0.480, 0.0170, 0.0039),
        (0.720, 0.0148, 0.0034),
        (0.885, 0.0108, 0.0025),
        (0.965, 0.0014, 0.0009),
    ]
    for al, hw, ht in bl_stations:
        bl_rows.append([
            B_pt(al,  0.00,      ht),
            B_pt(al,  hw * 0.45, ht * 0.76),
            B_pt(al,  hw,        0.00),
            B_pt(al,  hw * 0.45, -ht * 0.76),
            B_pt(al,  0.00,      -ht),
            B_pt(al, -hw * 0.45, -ht * 0.76),
            B_pt(al, -hw,        0.00),
            B_pt(al, -hw * 0.45, ht * 0.76),
        ])
    bm_bl = create_grid_surface_bm(bl_rows, closed_u=True)
    tip_v = bm_bl.verts.new(G(*B_pt(0.985, 0.0, 0.0)))
    bm_bl.verts.ensure_lookup_table()
    lb_s = (len(bl_stations) - 1) * 8
    for s in range(8):
        bm_bl.faces.new((bm_bl.verts[lb_s + s], bm_bl.verts[lb_s + ((s + 1) % 8)], tip_v))
    un_objs.append(add_modifiers(new_gu_obj("Gu_BladeSteel", bm_bl, mats["mat_metal_steel"]), bevel_width=0.0004, subsurf_levels=1))

    # Recessed dark blood-fuller inlays (双血槽) on both blade faces
    for fs in (-1.0, 1.0):
        fl_pts = [B_pt(0.105, 0.0, fs * 0.0044), B_pt(0.680, 0.0, fs * 0.0034)]
        bm_fl = create_loft_tube_bm(fl_pts, [(0.0036, 0.0008), (0.0022, 0.0006)], segs=8)
        un_objs.append(new_gu_obj(f"Gu_BladeFuller_{fs}", bm_fl, mats["mat_blade_fuller"]))

    joined_un = realize_and_bake_gu(un_objs, "Prop_Gu_QingfengUnsheathed", rain_max_y=0.0, ao_max_dist=0.12)
    exported.append(export_glb(joined_un, "prop_gu_qingfeng_unsheathed.glb"))

    return exported


def build_all_gu_unit1() -> None:
    mats = reset_scene()
    body_objs: list[bpy.types.Object] = []
    body_objs.extend(build_gu_head_and_hair_master(mats))
    body_objs.extend(build_gu_garment_and_boots_master(mats))
    joined_gu = realize_and_bake_gu(body_objs, "Chr_Gu_Changqing_Master", rain_max_y=0.36, ao_max_dist=0.26)
    gu_path = export_glb(joined_gu, "chr_gu_changqing.glb")
    print(f"Exported Gu Changqing Master Body: {gu_path} ({len(joined_gu.data.polygons)} tris)")

    w_paths = build_gu_weapons_and_hands_glbs()
    for wp in w_paths:
        print(f"Exported Gu Changqing Regalia/Hand: {wp}")


if __name__ == "__main__":
    build_all_gu_unit1()
