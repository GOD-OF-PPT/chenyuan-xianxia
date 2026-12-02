"""
Gu Changqing Planar-Sculpted Wuxia Head, 4-Layer Socketed 3D Eyes, Volumetric Clump Hair & Assembled Jade Lotus Crown
(Blender 4.0 bmesh + Solidify + Bevel + Catmull-Clark Subsurf Level 2).
Follows AB-11 Object-First Construction:
- Slender 0.62 width-to-height planar Wuxia facial structure (cheekbone half-width 6.6cm, crisp jaw corner, chiseled chin, horizontal under-jaw shadow floor).
- Real recessed orbital eye sockets (-9mm) housing curved 3D sclera eyeballs, concave celadon-slate irises, pupils, corneal catchlight gems, hooded 3D upper/lower eyelids, winged 3D upper lashes, and 3D sword-brows.
- True 3-plane nose with shadowed septum/nostrils + sculpted philtrum & recessed mouth-slit groove.
- Volumetric overlapping hair locks sweeping up into a silk-tied topknot + cohesive gravity S-draped ponytail.
- Physically assembled 青玉莲冠: bronze base collar + 8 thick spoon-curved Solidify+Subsurf jade lotus petals + side hairpin grommet rings + cloud-head jade hairpin.
"""
import math
import bpy
import bmesh
from bmesh_craft_kit import (
    G,
    new_mesh_obj,
    add_modifiers,
    create_loft_tube_bm,
    create_grid_surface_bm,
    create_hair_lock_bm,
)


def _eval_planar_head_point(u: float, v: float) -> tuple[float, float, float]:
    """
    Evaluate slender planar-sculpted Wuxia cranium & neck control cage in Godot meters.
    v in [0..1]: 0.0 = neck base (y=1.435), 0.28 = neck top (y=1.538), 0.33 = under-jaw shelf -> chin (y=1.548),
                 1.0 = cranium apex (y=1.762).
    ang = u * TAU: 0 = +Z front center, PI/2 = +X right, PI = -Z back.
    """
    ang = u * math.tau
    sx = math.sin(ang)
    cz = math.cos(ang)
    abs_sx = abs(sx)
    front_m = max(0.0, cz)

    if v < 0.28:
        # Athletic slender neck with sternocleidomastoid taper & clavicle flare at bottom
        tv = v / 0.28
        y = 1.435 + tv * (1.538 - 1.435)
        flare = (1.0 - tv) ** 2.2 * 0.016
        rx = 0.041 + flare
        rz = 0.044 + flare * 0.85
        # Suprasternal notch (锁骨窝微凹) at front base of neck
        notch = -0.005 * front_m * math.exp(-((sx * 5.0) ** 2)) * ((1.0 - tv) ** 1.6)
        return (sx * rx, y, cz * rz + notch)

    if v < 0.33:
        # Crisp horizontal submandibular under-jaw shadow floor!
        tv = (v - 0.28) / 0.05
        y = 1.538 + tv * 0.010
        rx = 0.041 + tv * (0.048 - 0.041)
        rz = 0.044 + (tv ** 0.75) * (0.084 - 0.044)
    elif v < 0.58:
        # Chiseled V-jawline -> mandibular corner -> slender cheekbones (y = 1.548 .. 1.635)
        tv = (v - 0.33) / 0.25
        y = 1.548 + tv * (1.635 - 1.548)
        rx = 0.048 + (tv ** 0.72) * (0.067 - 0.048)
        rz = 0.084 + math.sin(tv * math.pi * 0.5) * (0.094 - 0.084)
    elif v < 0.82:
        # Orbital sockets -> brow ridge -> clean planar forehead (y = 1.635 .. 1.714)
        tv = (v - 0.58) / 0.24
        y = 1.635 + tv * (1.714 - 1.635)
        rx = 0.067 - tv * 0.003
        rz = 0.094 - (tv ** 1.6) * 0.006
    else:
        # Cranial dome (y = 1.714 .. 1.762)
        tv = (v - 0.82) / 0.18
        y = 1.714 + tv * (1.762 - 1.714)
        dome = math.cos(tv * math.pi * 0.48)
        rx = 0.064 * dome + 0.003
        rz = 0.088 * dome + 0.003

    px = sx * rx
    pz = cz * rz

    # 1. Planar facial side-temple & buccal cheek sculpting (eliminates round balloon cheeks!)
    if 0.32 <= v <= 0.78 and cz > -0.15:
        # Taper front jaw sharply into a clean V-chin while preserving mandibular angle at |sx| ~ 0.82
        jaw_v_weight = math.exp(-(((v - 0.37) / 0.11) ** 2))
        px *= (1.0 - 0.34 * jaw_v_weight * (front_m ** 0.85))
        # Subtle buccal hollow below cheekbone
        buccal = -0.0045 * math.exp(-(((abs_sx - 0.62) / 0.20) ** 2)) * math.exp(-(((v - 0.46) / 0.07) ** 2)) * front_m
        px += (1.0 if sx >= 0.0 else -1.0) * buccal
        # Slight planar flattening across forehead & cheek planes so light breaks cleanly
        pz -= 0.004 * (front_m ** 2) * math.exp(-(((abs_sx - 0.48) / 0.24) ** 2))

    # 2. Chiseled chin pad & mentolabial crease (唇下颏沟)
    chin_pad = 0.011 * front_m * math.exp(-((sx * 4.8) ** 2)) * math.exp(-(((v - 0.345) / 0.026) ** 2))
    chin_crease = -0.0038 * front_m * math.exp(-((sx * 4.5) ** 2)) * math.exp(-(((v - 0.382) / 0.014) ** 2))

    # 3. Recessed mouth-slit & oral barrel (y ~ 1.578, v ~ 0.418) + corner dimples (口角窝)
    mouth_w = math.exp(-((sx * 4.6) ** 2)) * front_m
    upper_lip = 0.0055 * mouth_w * math.exp(-(((v - 0.432) / 0.014) ** 2))
    lower_lip = 0.0048 * mouth_w * math.exp(-(((v - 0.402) / 0.014) ** 2))
    mouth_seam = -0.0048 * math.exp(-((sx * 4.1) ** 2)) * front_m * math.exp(-(((v - 0.417) / 0.007) ** 2))
    corner_pit = -0.0035 * front_m * math.exp(-(((abs_sx - 0.24) / 0.06) ** 2)) * math.exp(-(((v - 0.418) / 0.016) ** 2))

    # 4. Crisp 3-plane Wuxia nose: root (山根), straight dorsum (鼻梁), defined tip (悬胆鼻尖), alar wings (鼻翼)
    nose_x_sharp = math.exp(-((sx * 9.5) ** 2))
    nose_bridge = 0.015 * front_m * nose_x_sharp * math.exp(-(((v - 0.545) / 0.058) ** 2))
    nose_tip = 0.021 * front_m * math.exp(-((sx * 8.2) ** 2)) * math.exp(-(((v - 0.485) / 0.025) ** 2))
    nostril_wing = 0.0065 * front_m * math.exp(-(((abs_sx - 0.145) / 0.055) ** 2)) * math.exp(-(((v - 0.476) / 0.016) ** 2))
    philtrum = -0.0022 * front_m * math.exp(-((sx * 12.0) ** 2)) * math.exp(-(((v - 0.452) / 0.016) ** 2))

    # 5. Deep recessed 3D orbital eye cavities (-10mm!) + commanding supraorbital brow ridge!
    # Eye center at |sx| ~ 0.42 (x ~ ±0.028m), v ~ 0.585 (y ~ 1.636m)
    eye_x_mask = math.exp(-(((abs_sx - 0.42) / 0.19) ** 2))
    eye_socket = -0.0115 * front_m * eye_x_mask * math.exp(-(((v - 0.585) / 0.036) ** 2))
    brow_ridge = 0.0072 * front_m * math.exp(-(((abs_sx - 0.36) / 0.28) ** 2)) * math.exp(-(((v - 0.652) / 0.024) ** 2))
    glabella = 0.0045 * front_m * math.exp(-((sx * 5.5) ** 2)) * math.exp(-(((v - 0.635) / 0.024) ** 2))

    pz += chin_pad + chin_crease + upper_lip + lower_lip + mouth_seam + corner_pit + nose_bridge + nose_tip + nostril_wing + philtrum + eye_socket + brow_ridge + glabella
    return (px, y, pz)


def build_gu_head_and_hair(mats: dict[str, bpy.types.Material]) -> list[bpy.types.Object]:
    objs: list[bpy.types.Object] = []

    # ==================== 1. Planar-Sculpted Head & Neck (Subsurf Level 1 on 44x30 Cage) ====================
    u_segs = 44
    v_rings = 30
    head_grid: list[list[tuple[float, float, float]]] = []
    for iv in range(v_rings + 1):
        v = iv / v_rings
        row = [_eval_planar_head_point(iu / u_segs, v) for iu in range(u_segs)]
        head_grid.append(row)
    bm_head = create_grid_surface_bm(head_grid, closed_u=True)
    # Cap apex cleanly
    top_ring = [bm_head.verts[(v_rings) * u_segs + iu] for iu in range(u_segs)]
    v_apex = bm_head.verts.new(G(0.0, 1.764, -0.005))
    for iu in range(u_segs):
        bm_head.faces.new((top_ring[iu], top_ring[(iu + 1) % u_segs], v_apex))
    obj_head = new_mesh_obj("Gu_HeadSkin", bm_head, mats["mat_skin_face"])
    add_modifiers(obj_head, subsurf_levels=1)
    objs.append(obj_head)

    # Subtle natural lip pad tucked into the sculpted lip contour (delicate warm-rose tint, zero clown border)
    lip_grid = []
    for lv, v_val in enumerate([0.398, 0.415, 0.418, 0.434]):
        lrow = []
        for lu in range(9):
            ang_u = ((lu / 8.0) - 0.5) * 0.062
            u_norm = ang_u if ang_u >= 0.0 else (1.0 + ang_u)
            px, py, pz = _eval_planar_head_point(u_norm, v_val)
            inset = -0.0008 if lv in (0, 3) else (0.0005 if lv == 1 else 0.0006)
            lrow.append((px, py, pz + inset))
        lip_grid.append(lrow)
    obj_lips = new_mesh_obj("Gu_Lips", create_grid_surface_bm(lip_grid, closed_u=False), mats["mat_skin_lip"])
    add_modifiers(obj_lips, subsurf_levels=1)
    objs.append(obj_lips)

    # ==================== 2. Real 4-Layer Socketed 3D Eyes, Eyelid Hoods, Lashes & Sword-Brows ====================
    for side in (-1.0, 1.0):
        ex = side * 0.0275
        ey = 1.636
        ez = 0.0795
        eye_yaw = side * 0.19  # Natural cranial curvature angle (~11 deg)

        def rot_eye(lx: float, ly: float, lz: float) -> tuple[float, float, float]:
            ca, sa = math.cos(eye_yaw), math.sin(eye_yaw)
            rx_w = lx * ca + lz * sa
            rz_w = -lx * sa + lz * ca
            return (ex + rx_w, ey + ly, ez + rz_w)

        # (a) Curved 3D Sclera Eyeball Dome nestled inside orbital cavity
        sclera_grid = []
        for iv in range(7):
            phi = (iv / 6.0 - 0.5) * 0.95
            srow = []
            for iu in range(9):
                theta = (iu / 8.0 - 0.5) * 1.35
                r_ball = 0.0135
                lx = math.sin(theta) * math.cos(phi) * r_ball * 1.12
                ly = math.sin(phi) * r_ball * 0.86
                lz = math.cos(theta) * math.cos(phi) * r_ball
                srow.append(rot_eye(lx, ly, lz - 0.0045))
            sclera_grid.append(srow)
        obj_scl = new_mesh_obj(f"Gu_Sclera_{side}", create_grid_surface_bm(sclera_grid), mats["mat_eye_sclera"])
        add_modifiers(obj_scl, subsurf_levels=1)
        objs.append(obj_scl)

        # (b) Slightly Concave 3D Celadon-Slate Iris Disc + Deep Black Pupil + 3D Corneal Catchlight Gem!
        bm_iris = create_loft_tube_bm(
            [rot_eye(0.0, 0.0004, 0.0086), rot_eye(0.0, 0.0004, 0.0078)],
            [(0.0058, 0.0062), (0.0022, 0.0024)],
            segs=14,
            cap_start=False,
            cap_end=True,
        )
        objs.append(add_modifiers(new_mesh_obj(f"Gu_Iris_{side}", bm_iris, mats["mat_eye_iris"]), subsurf_levels=1))

        bm_pupil = create_loft_tube_bm(
            [rot_eye(0.0, 0.0004, 0.0083), rot_eye(0.0, 0.0004, 0.0089)],
            [(0.0028, 0.0031), (0.0012, 0.0014)],
            segs=12,
            cap_start=False,
            cap_end=True,
        )
        objs.append(new_mesh_obj(f"Gu_Pupil_{side}", bm_pupil, mats["mat_eye_pupil"]))

        bm_spark = create_loft_tube_bm(
            [rot_eye(-0.0020, 0.0022, 0.0091), rot_eye(-0.0020, 0.0022, 0.0098)],
            [(0.0014, 0.0014), (0.0005, 0.0005)],
            segs=8,
            cap_start=True,
            cap_end=True,
        )
        objs.append(new_mesh_obj(f"Gu_EyeSpark_{side}", bm_spark, mats["mat_eye_spark"]))

        # (c) Sculpted Thick Upper & Lower Eyelid Folds (wrapping over the sclera to cast real lid AO!)
        ulid_pts = []
        for i in range(7):
            t = i / 6.0  # 0 = inner canthus, 1 = outer winged corner
            lx = side * (-0.0125 + t * 0.0265)
            arch = math.sin(t * math.pi * 0.82) * 0.0058 + t * 0.0015
            lz = 0.0082 + math.sin(t * math.pi) * 0.0028 - t * 0.0025
            ulid_pts.append(rot_eye(lx, arch, lz))
        bm_ulid = create_loft_tube_bm(
            ulid_pts,
            [(0.0016, 0.0020), (0.0024, 0.0028), (0.0028, 0.0032), (0.0028, 0.0032), (0.0025, 0.0028), (0.0020, 0.0022), (0.0012, 0.0014)],
            segs=8,
        )
        objs.append(add_modifiers(new_mesh_obj(f"Gu_UpperLid_{side}", bm_ulid, mats["mat_skin_face"]), subsurf_levels=1))

        llid_pts = []
        for i in range(6):
            t = i / 5.0
            lx = side * (-0.0115 + t * 0.0245)
            dip = -math.sin(t * math.pi * 0.85) * 0.0044 + t * 0.0012
            lz = 0.0076 + math.sin(t * math.pi) * 0.0020 - t * 0.0022
            llid_pts.append(rot_eye(lx, dip, lz))
        bm_llid = create_loft_tube_bm(
            llid_pts,
            [(0.0012, 0.0015), (0.0018, 0.0020), (0.0020, 0.0022), (0.0019, 0.0021), (0.0016, 0.0018), (0.0010, 0.0012)],
            segs=8,
        )
        objs.append(add_modifiers(new_mesh_obj(f"Gu_LowerLid_{side}", bm_llid, mats["mat_skin_face"]), subsurf_levels=1))

        # (d) Sculpted 3D Dark Winged Upper Eyelash Arch
        lash_pts = []
        for i in range(7):
            t = i / 6.0
            lx = side * (-0.0120 + t * 0.0285)
            arch = math.sin(t * math.pi * 0.78) * 0.0052 + (t ** 1.6) * 0.0026
            lz = 0.0092 + math.sin(t * math.pi * 0.9) * 0.0026 - t * 0.0028
            lash_pts.append(rot_eye(lx, arch, lz))
        bm_lash = create_loft_tube_bm(
            lash_pts,
            [(0.0007, 0.0009), (0.0014, 0.0016), (0.0018, 0.0020), (0.0020, 0.0022), (0.0022, 0.0022), (0.0016, 0.0015), (0.0005, 0.0005)],
            segs=6,
        )
        objs.append(add_modifiers(new_mesh_obj(f"Gu_Lash_{side}", bm_lash, mats["mat_hair"]), subsurf_levels=1))

        # (e) Sculpted 3D Heroic Sword-Eyebrow (剑眉入鬓)
        brow_pts = [
            (side * 0.011, 1.651, 0.092),
            (side * 0.024, 1.655, 0.091),
            (side * 0.039, 1.659, 0.084),
            (side * 0.052, 1.663, 0.071),
        ]
        bm_brow = create_hair_lock_bm(
            brow_pts,
            [(side * 0.15, 0.15, 0.98), (side * 0.25, 0.15, 0.95), (side * 0.45, 0.15, 0.88), (side * 0.65, 0.15, 0.74)],
            [0.0022, 0.0032, 0.0028, 0.0008],
            [0.0018, 0.0024, 0.0020, 0.0008],
        )
        objs.append(add_modifiers(new_mesh_obj(f"Gu_Brow_{side}", bm_brow, mats["mat_hair"]), subsurf_levels=1))

    # ==================== 3. Anatomical Subsurf Sculpted Ears ====================
    for es in (-1.0, 1.0):
        # Smooth C-helix rim + antihelix bowl + rounded lobule (Subsurf Level 2 -> buttery organic curve!)
        helix_pts = [
            (es * 0.064, 1.638, 0.014),
            (es * 0.073, 1.650, 0.004),
            (es * 0.079, 1.636, -0.012),
            (es * 0.076, 1.612, -0.010),
            (es * 0.068, 1.594, 0.004),
            (es * 0.063, 1.602, 0.012),
        ]
        bm_ear = create_loft_tube_bm(
            helix_pts,
            [(0.0042, 0.0055), (0.0052, 0.0068), (0.0056, 0.0085), (0.0052, 0.0080), (0.0058, 0.0075), (0.0040, 0.0050)],
            segs=8,
        )
        objs.append(add_modifiers(new_mesh_obj(f"Gu_EarHelix_{es}", bm_ear, mats["mat_skin_body"]), subsurf_levels=2))

        # Inner ear concha backing plate
        concha_grid = [
            [(es * 0.063, 1.642, 0.010), (es * 0.073, 1.640, -0.006)],
            [(es * 0.063, 1.620, 0.010), (es * 0.074, 1.620, -0.008)],
            [(es * 0.063, 1.599, 0.008), (es * 0.070, 1.600, -0.003)],
        ]
        obj_con = new_mesh_obj(f"Gu_EarConcha_{es}", create_grid_surface_bm(concha_grid), mats["mat_skin_body"])
        add_modifiers(obj_con, solidify_thickness=0.004, subsurf_levels=2)
        objs.append(obj_con)

    # ==================== 4. Volumetric Clump Hair Mass & Swept Wuxia Locks ====================
    # (a) Base cranial hair volume cushion (frames the slender 6.6cm face with rich 9.2cm hair silhouette!)
    cap_grid = []
    cap_profiles = [
        (1.535, 0.056, 0.068, 0.56),
        (1.585, 0.078, 0.088, 0.62),
        (1.640, 0.086, 0.098, 0.68),
        (1.695, 0.088, 0.102, 0.76),
        (1.742, 0.078, 0.092, 0.92),
        (1.774, 0.044, 0.052, 1.00),
    ]
    for (cy, crx, crz, arc_frac) in cap_profiles:
        crow = []
        for iu in range(19):
            t_u = (iu / 18.0 - 0.5) * 2.0
            ang = math.pi + t_u * math.pi * arc_frac
            crow.append((math.sin(ang) * crx, cy, math.cos(ang) * crz - 0.008))
        cap_grid.append(crow)
    obj_cap = new_mesh_obj("Gu_HairBase", create_grid_surface_bm(cap_grid), mats["mat_hair"])
    add_modifiers(obj_cap, solidify_thickness=0.008, solidify_offset=1.0, subsurf_levels=2)
    objs.append(obj_cap)

    # (b) 10 Overlapping Up-Swept Cranial Hair Clumps (real sculpted ridges converging into the topknot!)
    for li in range(10):
        ang = math.pi + ((li / 9.0) - 0.5) * math.pi * 1.42
        sx, cz = math.sin(ang), math.cos(ang)
        lock_pts = [
            (sx * 0.066, 1.555, cz * 0.078 - 0.010),
            (sx * 0.088, 1.635, cz * 0.100 - 0.010),
            (sx * 0.086, 1.715, cz * 0.098 - 0.012),
            (sx * 0.040, 1.776, cz * 0.046 - 0.018),
        ]
        outs = [(sx, 0.15, cz), (sx, 0.20, cz), (sx, 0.45, cz), (sx * 0.5, 0.85, cz * 0.5)]
        bm_lk = create_hair_lock_bm(lock_pts, outs, [0.016, 0.024, 0.022, 0.012], [0.006, 0.010, 0.009, 0.006])
        objs.append(add_modifiers(new_mesh_obj(f"Gu_CranialLock_{li}", bm_lk, mats["mat_hair"]), subsurf_levels=2))

    # (c) Asymmetric Swept Curtain Fringe & Delicate Accent Wisps (frames forehead cleanly WITHOUT crowding brows!)
    fringe_defs = [
        # Right-swept main heroic lock
        ([(-0.016, 1.748, 0.078), (0.018, 1.732, 0.094), (0.052, 1.696, 0.086), (0.074, 1.650, 0.064)], 0.020, 0.008),
        # Right-swept upper layered lock
        ([(-0.006, 1.756, 0.074), (0.038, 1.736, 0.086), (0.072, 1.694, 0.070), (0.084, 1.652, 0.044)], 0.015, 0.007),
        # Subtle center-right airy wisp
        ([(-0.014, 1.744, 0.080), (0.004, 1.716, 0.096), (0.018, 1.686, 0.093)], 0.0075, 0.0045),
        # Left-swept curtain lock
        ([(-0.020, 1.748, 0.078), (-0.050, 1.724, 0.088), (-0.074, 1.682, 0.072), (-0.082, 1.640, 0.048)], 0.019, 0.008),
        # Left-swept upper accent lock
        ([(-0.030, 1.754, 0.072), (-0.066, 1.722, 0.076), (-0.084, 1.674, 0.050)], 0.014, 0.0065),
    ]
    for fi, (fpts, fw, fth) in enumerate(fringe_defs):
        n_p = len(fpts)
        fouts = [(p[0] * 6.0, 0.25, max(0.35, p[2] * 7.0)) for p in fpts]
        hws = [fw * (0.55 if k == 0 else (0.18 if k == n_p - 1 else 1.0)) for k in range(n_p)]
        ths = [fth * (0.60 if k == 0 else (0.25 if k == n_p - 1 else 1.0)) for k in range(n_p)]
        bm_fr = create_hair_lock_bm(fpts, fouts, hws, ths)
        objs.append(add_modifiers(new_mesh_obj(f"Gu_Fringe_{fi}", bm_fr, mats["mat_hair"]), subsurf_levels=2))

    # (d) Cheek-Framing Temple Locks (龙须鬓发: hug the side of the cheekbones down to the collarbones!)
    for ts in (-1.0, 1.0):
        t_pts = [
            (ts * 0.068, 1.696, 0.056),
            (ts * 0.076, 1.628, 0.048),
            (ts * 0.068, 1.548, 0.058),
            (ts * 0.058, 1.462, 0.078),
            (ts * 0.054, 1.388, 0.094),
        ]
        t_outs = [(ts * 0.85, 0.05, 0.52), (ts * 0.88, 0.0, 0.45), (ts * 0.78, 0.0, 0.62), (ts * 0.58, 0.08, 0.80), (ts * 0.45, 0.12, 0.88)]
        bm_tl = create_hair_lock_bm(t_pts, t_outs, [0.012, 0.015, 0.013, 0.009, 0.0025], [0.006, 0.007, 0.006, 0.0045, 0.002])
        objs.append(add_modifiers(new_mesh_obj(f"Gu_TempleLock_{ts}", bm_tl, mats["mat_hair"]), subsurf_levels=2))

    # (e) Gathered Topknot & Cohesive Gravity S-Draped High Ponytail (NO spiky straight icicles!)
    bm_knot = create_loft_tube_bm(
        [(0.0, 1.768, -0.020), (0.0, 1.815, -0.022), (0.0, 1.862, -0.024)],
        [(0.036, 0.040), (0.040, 0.044), (0.026, 0.028)],
        segs=14,
    )
    objs.append(add_modifiers(new_mesh_obj("Gu_Topknot", bm_knot, mats["mat_hair"]), subsurf_levels=1))

    # Cohesive 5-clump gravity-draped ponytail arching out of the topknot and hanging naturally with soft S-wave
    pony_offsets = [
        (0.000, 0.000, 0.028, 0.013, 1.15),
        (-0.018, -0.006, 0.020, 0.010, 1.22),
        (0.020, -0.005, 0.021, 0.010, 1.20),
        (-0.010, 0.008, 0.017, 0.008, 1.28),
        (0.012, 0.008, 0.017, 0.008, 1.26),
    ]
    for pi, (ox, oz, pw, pth, y_tip) in enumerate(pony_offsets):
        p_pts = [
            (ox * 0.35, 1.838, -0.042 + oz * 0.3),
            (0.038 + ox * 0.75, 1.866, -0.112 + oz),
            (0.092 + ox * 1.10, 1.710, -0.178 + oz),
            (0.128 + ox * 1.25, 1.460, -0.196 + oz),
            (0.140 + ox * 1.35, y_tip, -0.180 + oz + 0.012),
        ]
        p_outs = [(0.2, 0.85, -0.5), (0.25, 0.5, -0.85), (0.3, 0.05, -0.95), (0.3, -0.08, -0.95), (0.3, -0.15, -0.94)]
        bm_py = create_hair_lock_bm(p_pts, p_outs, [pw * 0.65, pw, pw * 1.08, pw * 0.82, 0.003], [pth * 0.7, pth, pth, pth * 0.75, 0.002])
        objs.append(add_modifiers(new_mesh_obj(f"Gu_Ponytail_{pi}", bm_py, mats["mat_hair"]), subsurf_levels=2))

    # ==================== 5. Physically Assembled 青玉莲冠 (Bronze Base + 8 Thick Jade Petals + Grommets + Hairpin) ====================
    # (a) Silk hair-tie cord inside base
    bm_tie = create_loft_tube_bm([(0.0, 1.772, -0.020), (0.0, 1.784, -0.020)], [(0.041, 0.045), (0.041, 0.045)], segs=16, cap_start=False, cap_end=False)
    objs.append(add_modifiers(new_mesh_obj("Gu_CrownSilkTie", bm_tie, mats["mat_cloth_red"]), solidify_thickness=0.003, subsurf_levels=1))

    # (b) Cast Gilt-Bronze Crown Base Collar with rolled upper & lower rims
    bm_cbase = create_loft_tube_bm(
        [(0.0, 1.778, -0.020), (0.0, 1.784, -0.020), (0.0, 1.796, -0.020), (0.0, 1.802, -0.020)],
        [(0.046, 0.050), (0.044, 0.048), (0.044, 0.048), (0.047, 0.051)],
        segs=20,
        cap_start=False,
        cap_end=False,
    )
    objs.append(add_modifiers(new_mesh_obj("Gu_CrownBronzeBase", bm_cbase, mats["mat_metal_gilt"]), solidify_thickness=0.004, bevel_width=0.0012, subsurf_levels=1))

    # (c) 8 Thick Spoon-Curved Carved Celadon-Jade Lotus Petals (Solidify 4.5mm + Subsurf Level 2!)
    for pi in range(8):
        ang = (pi / 8.0) * math.tau
        is_primary = (pi % 2 == 0)
        r_offset = 0.0025 if is_primary else 0.0
        p_height = 0.072 if is_primary else 0.060
        p_half_w = 0.021 if is_primary else 0.018

        ca, sa = math.cos(ang), math.sin(ang)
        # Build 4x4 curved lotus petal surface in local petal frame then rotate around topknot center (0, y, -0.020)
        pet_grid = []
        for iv in range(4):
            tv = iv / 3.0
            py = 1.794 + tv * p_height
            # Cup inward slightly at mid-height, flare gracefully outward at lotus tip!
            r_rad = 0.044 + r_offset + math.sin(tv * math.pi * 0.65) * 0.005 + (tv ** 2.4) * 0.008
            w_scale = math.sin(max(0.12, tv) * math.pi * 0.86) * (0.35 if iv == 3 else 1.0)
            prow = []
            for iu in range(5):
                tu = (iu / 4.0 - 0.5) * 2.0  # -1 .. +1 across petal width
                lx = tu * p_half_w * w_scale
                # Spoon cup + central dorsal lotus spine ridge
                cup_r = r_rad - (tu * tu) * 0.0045 + (1.0 - abs(tu)) * 0.0022 * math.sin(tv * math.pi)
                wx = sa * cup_r + ca * lx
                wz = -0.020 + ca * cup_r - sa * lx
                prow.append((wx, py, wz))
            pet_grid.append(prow)
        obj_pet = new_mesh_obj(f"Gu_CrownPetal_{pi}", create_grid_surface_bm(pet_grid), mats["mat_jade"])
        add_modifiers(obj_pet, solidify_thickness=0.0045, solidify_offset=-1.0, bevel_width=0.001, subsurf_levels=2)
        objs.append(obj_pet)

    # (d) Front Gilt-Bronze Cloud Bezel & Cabochon Jade Medallion on front petal
    bm_bez = create_loft_tube_bm(
        [(0.0, 1.825, 0.028), (0.0, 1.825, 0.035)],
        [(0.013, 0.018), (0.011, 0.015)],
        segs=12,
    )
    objs.append(add_modifiers(new_mesh_obj("Gu_CrownBezel", bm_bez, mats["mat_metal_gilt"]), bevel_width=0.001, subsurf_levels=1))

    bm_cab = create_loft_tube_bm(
        [(0.0, 1.825, 0.033), (0.0, 1.825, 0.040)],
        [(0.009, 0.013), (0.004, 0.006)],
        segs=12,
    )
    objs.append(add_modifiers(new_mesh_obj("Gu_CrownCabochon", bm_cab, mats["mat_jade_glow"]), subsurf_levels=1))

    # (e) Two Side Bronze Grommet Rings (簪孔护圈) + Carved Cloud-Head Jade Hairpin (碧玉横簪)
    for gs in (-1.0, 1.0):
        bm_grom = create_loft_tube_bm(
            [(gs * 0.046, 1.828, -0.020), (gs * 0.053, 1.828, -0.020)],
            [(0.009, 0.009), (0.008, 0.008)],
            segs=12,
        )
        objs.append(add_modifiers(new_mesh_obj(f"Gu_PinGrommet_{gs}", bm_grom, mats["mat_metal_gilt"]), subsurf_levels=1))

    bm_pin = create_loft_tube_bm(
        [
            (-0.118, 1.828, -0.020),
            (-0.098, 1.828, -0.020),
            (-0.084, 1.828, -0.020),
            (0.084, 1.828, -0.020),
            (0.122, 1.828, -0.020),
        ],
        [(0.011, 0.015), (0.013, 0.018), (0.0055, 0.0055), (0.0050, 0.0050), (0.0018, 0.0018)],
        segs=12,
    )
    objs.append(add_modifiers(new_mesh_obj("Gu_JadeHairpin", bm_pin, mats["mat_jade"]), subsurf_levels=2))

    # Decorative gilt collar on hairpin head
    bm_pcol = create_loft_tube_bm([(-0.086, 1.828, -0.020), (-0.076, 1.828, -0.020)], [(0.007, 0.007), (0.007, 0.007)], segs=12)
    objs.append(add_modifiers(new_mesh_obj("Gu_PinCollar", bm_pcol, mats["mat_metal_gilt"]), subsurf_levels=1))

    # (f) Two Soft Draped Crown Silk Ribbons (hanging naturally behind shoulders)
    for rs in (-1.0, 1.0):
        rib_grid = []
        r_spine = [
            (rs * 0.032, 1.780, -0.048),
            (rs * 0.072, 1.620, -0.135),
            (rs * 0.112, 1.390, -0.178),
            (rs * 0.136, 1.150, -0.192),
        ]
        for iv, (rx, ry, rz) in enumerate(r_spine):
            hw = 0.010 if iv == 0 else (0.015 if iv < 3 else 0.006)
            rib_grid.append([(rx - hw, ry, rz), (rx, ry, rz - 0.002), (rx + hw, ry, rz)])
        obj_rib = new_mesh_obj(f"Gu_CrownRibbon_{rs}", create_grid_surface_bm(rib_grid), mats["mat_cloth_trim"])
        add_modifiers(obj_rib, solidify_thickness=0.0025, subsurf_levels=2)
        objs.append(obj_rib)

    return objs
