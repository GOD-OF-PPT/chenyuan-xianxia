"""
Blender 4.0 Subsurf + Solidify + Bevel + 40-Ray BVH Contact AO Character & Boss Builder
for 《尘缘问道》 Subsystem 5 (AB-12 / TA-07).

Exports 6 production .glb models into project/assets/models_3d/:
1. chr_gu_changqing.glb       — 顾长青（青玉莲冠、黛青交领剑袍、左广袖右护臂、双面开衩剑裳、千层白底皂靴）
2. chr_shen_qinghe.glb        — 沈清禾（双环如意髻、米白交领襦衫、青瓷比甲半臂、素白裙门百褶长裙、绣鞋）
3. chr_pei_zhao.glb           — 裴昭（抹额金箍高马尾、月白锦袍、乌革错金肩吞腰甲、朱红绶带、武靴）
4. chr_wuxia_villager.glb     — 江南镇民/医官/散修通用精雕素体（支持按角色配置表动态赋色）
5. prop_herb_basket.glb       — 沈清禾/行脚商挽臂竹编采药篮（Solidify 双层竹篾篮身 + 提梁 + 灵草簇）
6. chr_boss_mist_wolf_king.glb — 雾隐狼王（3.6m 紫黛苍苔瘴纹巨狼：分层蓬松颈鬃脊毛、獠牙怒吻、翡翠妖瞳、抓地四足利爪、流云巨尾）
"""
import math
import os
import sys
import bpy
import bmesh

THIS_DIR = os.path.dirname(os.path.abspath(__file__))
if THIS_DIR not in sys.path:
    sys.path.insert(0, THIS_DIR)

from bmesh_craft_kit import (
    G,
    clear_scene,
    ensure_materials,
    new_mesh_obj,
    add_modifiers,
    create_loft_tube_bm,
    create_grid_surface_bm,
    create_hair_lock_bm,
    realize_and_join,
)
from gu_head_hair_blender import _eval_planar_head_point, build_gu_head_and_hair

REPO_ROOT = os.path.abspath(os.path.join(THIS_DIR, "..", ".."))
OUT_DIR = os.path.join(REPO_ROOT, "project", "assets", "models_3d")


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
        export_yup=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_attributes=True,
        export_materials='EXPORT',
    )
    return out_path


def _add_sculpted_boots(objs: list[bpy.types.Object], mats: dict, boot_mat: str = "mat_leather_dark", sole_mat: str = "mat_sole_felt", with_wraps: bool = True) -> None:
    for side in (-1.0, 1.0):
        lx = side * 0.098
        # Beveled white felt sole (千层布底, Y = 0.000 .. 0.024m)
        bm_sole = create_loft_tube_bm(
            [(lx, 0.001, 0.036), (lx, 0.013, 0.036), (lx, 0.025, 0.034)],
            [(0.052, 0.112), (0.055, 0.116), (0.051, 0.109)],
            segs=14,
        )
        objs.append(add_modifiers(new_mesh_obj(f"BootSole_{side}", bm_sole, mats[sole_mat]), bevel_width=0.002, subsurf_levels=1))

        # Boot foot & ankle shaft (Y = 0.022 .. 0.34m)
        bm_boot = create_loft_tube_bm(
            [
                (lx, 0.022, 0.034),
                (lx, 0.065, 0.028),
                (lx, 0.145, 0.006),
                (lx, 0.285, 0.000),
                (lx, 0.420, 0.000),
            ],
            [
                (0.050, 0.106),
                (0.048, 0.088),
                (0.045, 0.056),
                (0.049, 0.054),
                (0.054, 0.058),
            ],
            segs=14,
        )
        objs.append(add_modifiers(new_mesh_obj(f"BootShaft_{side}", bm_boot, mats[boot_mat]), subsurf_levels=1))

        if with_wraps:
            for wi in range(3):
                wy = 0.18 + wi * 0.055
                bm_w = create_loft_tube_bm([(lx, wy, 0.0), (lx, wy + 0.024, 0.0)], [(0.051, 0.056), (0.051, 0.056)], segs=12, cap_start=False, cap_end=False)
                objs.append(add_modifiers(new_mesh_obj(f"LegWrap_{side}_{wi}", bm_w, mats["mat_cloth_dark"]), solidify_thickness=0.003, subsurf_levels=1))


def _add_sculpted_hands(objs: list[bpy.types.Object], mats: dict, left_pos: tuple[float, float, float] = (-0.375, 0.965, 0.082), right_pos: tuple[float, float, float] = (0.365, 0.975, 0.088)) -> None:
    for side, (hx, hy, hz) in [(-1.0, left_pos), (1.0, right_pos)]:
        # Palm & wrist
        bm_palm = create_loft_tube_bm(
            [
                (hx - side * 0.022, hy + 0.052, hz - 0.018),
                (hx, hy + 0.012, hz),
                (hx + side * 0.008, hy - 0.032, hz + 0.014),
            ],
            [(0.024, 0.022), (0.030, 0.018), (0.026, 0.014)],
            segs=10,
        )
        objs.append(add_modifiers(new_mesh_obj(f"HandPalm_{side}", bm_palm, mats["mat_skin_body"]), subsurf_levels=1))
        # 4 curled fingers + thumb
        for fi in range(4):
            foff = (fi - 1.5) * 0.011
            bm_fg = create_loft_tube_bm(
                [
                    (hx + side * 0.008 + foff * 0.3, hy - 0.028, hz + 0.012 + foff * 0.6),
                    (hx + side * 0.010 + foff * 0.3, hy - 0.062, hz + 0.018 + foff * 0.6),
                    (hx + side * 0.004 + foff * 0.3, hy - 0.084, hz + 0.010 + foff * 0.6),
                ],
                [(0.0065, 0.0065), (0.0055, 0.0055), (0.0040, 0.0040)],
                segs=6,
            )
            objs.append(add_modifiers(new_mesh_obj(f"Finger_{side}_{fi}", bm_fg, mats["mat_skin_body"]), subsurf_levels=1))
        bm_th = create_loft_tube_bm(
            [
                (hx - side * 0.006, hy - 0.004, hz + 0.020),
                (hx - side * 0.012, hy - 0.036, hz + 0.034),
            ],
            [(0.0075, 0.0075), (0.0052, 0.0052)],
            segs=6,
        )
        objs.append(add_modifiers(new_mesh_obj(f"Thumb_{side}", bm_th, mats["mat_skin_body"]), subsurf_levels=1))


def _add_hanfu_torso_and_collars(
    objs: list[bpy.types.Object],
    mats: dict,
    torso_mat: str = "mat_cloth_robe",
    collar_mat: str = "mat_cloth_trim",
    inner_mat: str = "mat_cloth_white",
    slender_scale: float = 1.0,
) -> None:
    # Torso tunic (Y = 0.88 .. 1.49m)
    tr_grid = []
    ys = [0.88, 0.96, 1.06, 1.18, 1.30, 1.41, 1.485]
    rxs = [0.148, 0.140, 0.152, 0.168, 0.178, 0.156, 0.066]
    rzs = [0.118, 0.112, 0.120, 0.128, 0.130, 0.112, 0.064]
    segs = 24
    for y, rx, rz in zip(ys, rxs, rzs):
        row = []
        for s in range(segs):
            ang = (s / segs) * math.tau
            row.append((math.sin(ang) * rx * slender_scale, y, math.cos(ang) * rz * slender_scale))
        tr_grid.append(row)
    obj_tr = new_mesh_obj("TorsoTunic", create_grid_surface_bm(tr_grid, closed_u=True), mats[torso_mat])
    add_modifiers(obj_tr, subsurf_levels=1)
    objs.append(obj_tr)

    # White inner collar (中衣雪白护领) + Right-over-left crossed outer lapel (Solidify 4.5mm real cloth thickness!)
    for sgn, mat_k, y_bot, z_off in [
        (-1.0, inner_mat, 1.28, 0.004),
        (1.0, inner_mat, 1.28, 0.004),
        (1.0, collar_mat, 1.20, 0.010),
        (-1.0, collar_mat, 0.98, 0.016),
    ]:
        lap_grid = []
        steps = 6
        for i in range(steps):
            t = i / (steps - 1)
            if t < 0.35:
                tt = t / 0.35
                cx = sgn * (0.052 + tt * 0.022) * slender_scale
                cy = 1.505 - tt * 0.045
                cz = -0.022 + tt * 0.088 + z_off * 0.4
            else:
                tt = (t - 0.35) / 0.65
                end_x = -sgn * 0.095 * slender_scale if (sgn < 0 and mat_k == collar_mat) else 0.0
                cx = (sgn * 0.074 * (1.0 - tt) + end_x * tt) * slender_scale
                cy = 1.460 * (1.0 - tt) + y_bot * tt
                cz = (0.126 + 0.012 * math.sin(tt * math.pi)) * slender_scale + z_off
            hw = 0.018 if mat_k == collar_mat else 0.013
            lap_grid.append([(cx - hw * 0.6, cy, cz - 0.003), (cx + hw * 0.6, cy, cz + 0.002)])
        obj_lap = new_mesh_obj(f"CollarLapel_{sgn}_{mat_k}", create_grid_surface_bm(lap_grid), mats[mat_k])
        add_modifiers(obj_lap, solidify_thickness=0.005, bevel_width=0.0012, subsurf_levels=1)
        objs.append(obj_lap)


def _add_hanfu_sleeves(
    objs: list[bpy.types.Object],
    mats: dict,
    left_wide: bool = True,
    right_wide: bool = False,
    sleeve_mat: str = "mat_cloth_robe",
    cuff_mat: str = "mat_cloth_trim",
    slender_scale: float = 1.0,
) -> None:
    for side, is_wide in [(-1.0, left_wide), (1.0, right_wide)]:
        drop = 0.165 if is_wide else 0.068
        pts = [
            (side * 0.145 * slender_scale, 1.435, 0.000),
            (side * 0.245 * slender_scale, 1.285, 0.012),
            (side * 0.330 * slender_scale, 1.135, 0.042),
            (side * 0.375 * slender_scale, 0.995, 0.076),
        ]
        rads = [
            (0.072, 0.076),
            (0.076, 0.112 if is_wide else 0.070),
            (0.080 if is_wide else 0.056, drop),
            (0.068 if is_wide else 0.044, drop * 0.88),
        ]
        # Build open cuff sleeve with Solidify so the open sleeve mouth has real cloth rim & dark interior AO!
        sl_grid = []
        segs = 16
        for (px, py, pz), (rx, ry_d) in zip(pts, rads):
            row = []
            for s in range(segs):
                ang = (s / segs) * math.tau
                dy = math.sin(ang) * (ry_d if math.sin(ang) < 0.0 else min(0.068, ry_d * 0.55))
                dz = math.cos(ang) * rx
                row.append((px + math.sin(ang) * 0.012 * side, py + dy, pz + dz))
            sl_grid.append(row)
        obj_sl = new_mesh_obj(f"Sleeve_{side}", create_grid_surface_bm(sl_grid, closed_u=True), mats[sleeve_mat])
        add_modifiers(obj_sl, solidify_thickness=0.0045, solidify_offset=-1.0, subsurf_levels=1)
        objs.append(obj_sl)

        if not is_wide:
            # Sculpted leather bracer + gilt cuff ring on narrow martial sleeve
            bm_br = create_loft_tube_bm(
                [
                    (side * 0.305 * slender_scale, 1.165, 0.035),
                    (side * 0.365 * slender_scale, 1.015, 0.072),
                ],
                [(0.055, 0.058), (0.042, 0.045)],
                segs=12,
                cap_start=False,
                cap_end=False,
            )
            objs.append(add_modifiers(new_mesh_obj(f"Bracer_{side}", bm_br, mats["mat_leather"]), solidify_thickness=0.004, bevel_width=0.0012, subsurf_levels=1))
        else:
            # Trim cuff band on wide flowing sleeve
            cuff_row0 = sl_grid[-2]
            cuff_row1 = sl_grid[-1]
            cuff_g = [[(p0[0] * 0.25 + p1[0] * 0.75, p0[1] * 0.25 + p1[1] * 0.75, p0[2] * 0.25 + p1[2] * 0.75) for p0, p1 in zip(cuff_row0, cuff_row1)], cuff_row1]
            obj_cf = new_mesh_obj(f"SleeveCuff_{side}", create_grid_surface_bm(cuff_g, closed_u=True), mats[cuff_mat])
            add_modifiers(obj_cf, solidify_thickness=0.0055, subsurf_levels=1)
            objs.append(obj_cf)


def build_gu_changqing_glb() -> str:
    clear_scene()
    mats = ensure_materials()
    # Align Gu's robe palette to Master A Song-Ming deep slate-teal (#2b454b)
    mats["mat_cloth_robe"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.17, 0.27, 0.30, 1.0)
    mats["mat_cloth_dark"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.10, 0.16, 0.19, 1.0)
    mats["mat_cloth_trim"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.34, 0.48, 0.49, 1.0)

    objs = build_gu_head_and_hair(mats)
    # Clamp subsurf to 1 across head/hair parts for crisp silhouette & fast BVH bake
    for o in objs:
        for m in o.modifiers:
            if m.type == 'SUBSURF' and m.levels > 1:
                m.levels = 1
                m.render_levels = 1

    _add_sculpted_boots(objs, mats, "mat_leather_dark", "mat_sole_felt", with_wraps=True)
    # Inner dark martial trousers (Y = 0.36 .. 0.88)
    for side in (-1.0, 1.0):
        bm_tr = create_loft_tube_bm(
            [(side * 0.098, 0.38, 0.0), (side * 0.100, 0.64, 0.0), (side * 0.096, 0.88, 0.0)],
            [(0.062, 0.066), (0.074, 0.078), (0.078, 0.082)],
            segs=12,
        )
        objs.append(add_modifiers(new_mesh_obj(f"Gu_Trouser_{side}", bm_tr, mats["mat_cloth_dark"]), subsurf_levels=1))

    _add_hanfu_torso_and_collars(objs, mats, "mat_cloth_robe", "mat_cloth_trim", "mat_cloth_white", 1.0)
    _add_hanfu_sleeves(objs, mats, left_wide=True, right_wide=False, sleeve_mat="mat_cloth_robe", cuff_mat="mat_cloth_trim", slender_scale=1.0)
    _add_sculpted_hands(objs, mats)

    # 4-panel Solidified Split Martial Robe Skirt (高开衩四片剑裳, Y = 0.16 .. 0.92m — real cloth thickness & natural side slits!)
    panel_arcs = [
        ("FrontPanel", -0.36, 0.36, 0.006),
        ("BackPanel", math.pi - 0.38, math.pi + 0.38, 0.006),
        ("LeftPanel", -math.pi + 0.34, -0.34, 0.000),
        ("RightPanel", 0.34, math.pi - 0.34, 0.000),
    ]
    for pname, a0, a1, r_boost in panel_arcs:
        pgrid = []
        for iv in range(7):
            tv = iv / 6.0  # 0 = hem (0.165), 1 = waist (0.92)
            y = 0.165 + tv * (0.92 - 0.165)
            rx = (0.245 * (1.0 - tv) + 0.146 * tv) + r_boost
            rz = (0.205 * (1.0 - tv) + 0.118 * tv) + r_boost
            prow = []
            for iu in range(9):
                tu = iu / 8.0
                ang = a0 + (a1 - a0) * tu
                pleat = math.cos(tu * math.pi * 4.0) * 0.009 * (1.0 - tv)
                prow.append((math.sin(ang) * (rx + pleat), y, math.cos(ang) * (rz + pleat)))
            pgrid.append(prow)
        obj_p = new_mesh_obj(f"Gu_{pname}", create_grid_surface_bm(pgrid), mats["mat_cloth_robe"])
        add_modifiers(obj_p, solidify_thickness=0.0045, bevel_width=0.001, subsurf_levels=1)
        objs.append(obj_p)

    # Multi-layered Pleated Waist Sash + Leather Belt + Jade Buckle (束腰大带与青玉带扣)
    bm_sash = create_loft_tube_bm(
        [(0.0, 0.885, 0.0), (0.0, 0.945, 0.0), (0.0, 1.005, 0.0)],
        [(0.158, 0.128), (0.162, 0.132), (0.156, 0.126)],
        segs=24,
        cap_start=False,
        cap_end=False,
    )
    objs.append(add_modifiers(new_mesh_obj("Gu_WaistSash", bm_sash, mats["mat_cloth_dark"]), solidify_thickness=0.006, bevel_width=0.0015, subsurf_levels=1))

    bm_belt = create_loft_tube_bm(
        [(0.0, 0.930, 0.0), (0.0, 0.962, 0.0)],
        [(0.165, 0.135), (0.165, 0.135)],
        segs=24,
        cap_start=False,
        cap_end=False,
    )
    objs.append(add_modifiers(new_mesh_obj("Gu_LeatherBelt", bm_belt, mats["mat_leather"]), solidify_thickness=0.004, bevel_width=0.0012, subsurf_levels=1))

    bm_clasp = create_loft_tube_bm(
        [(0.0, 0.922, 0.134), (0.0, 0.970, 0.136)],
        [(0.032, 0.012), (0.032, 0.012)],
        segs=8,
    )
    objs.append(add_modifiers(new_mesh_obj("Gu_JadeClasp", bm_clasp, mats["mat_jade"]), bevel_width=0.0015, subsurf_levels=1))

    joined = realize_and_join(
        objs,
        "ChrGuChangqing",
        wear_zones_g=[((0.0, 0.95, 0.14), 0.12, 0.35), ((0.35, 1.05, 0.06), 0.14, 0.32)],
        rain_max_y=0.38,
    )
    return export_glb(joined, "chr_gu_changqing.glb")


def _build_custom_head_and_hair(mats: dict, prefix: str, fem_scale: float = 1.0, style: str = "chignon") -> list[bpy.types.Object]:
    objs: list[bpy.types.Object] = []
    u_segs, v_rings = 36, 26
    head_grid = []
    for iv in range(v_rings + 1):
        v = iv / v_rings
        row = []
        for iu in range(u_segs):
            px, py, pz = _eval_planar_head_point(iu / u_segs, v)
            row.append((px * fem_scale, py, pz * (0.96 if fem_scale < 0.98 else 1.0)))
        head_grid.append(row)
    bm_head = create_grid_surface_bm(head_grid, closed_u=True)
    top_ring = [bm_head.verts[v_rings * u_segs + iu] for iu in range(u_segs)]
    v_apex = bm_head.verts.new(G(0.0, 1.762, -0.005))
    for iu in range(u_segs):
        bm_head.faces.new((top_ring[iu], top_ring[(iu + 1) % u_segs], v_apex))
    objs.append(add_modifiers(new_mesh_obj(f"{prefix}_HeadSkin", bm_head, mats["mat_skin_face"]), subsurf_levels=1))

    # Lips
    lip_grid = []
    for lv, v_val in enumerate([0.398, 0.415, 0.418, 0.434]):
        lrow = []
        for lu in range(7):
            ang_u = ((lu / 6.0) - 0.5) * 0.058
            u_norm = ang_u if ang_u >= 0.0 else (1.0 + ang_u)
            px, py, pz = _eval_planar_head_point(u_norm, v_val)
            lrow.append((px * fem_scale, py, pz * (0.96 if fem_scale < 0.98 else 1.0) + 0.0005))
        lip_grid.append(lrow)
    objs.append(add_modifiers(new_mesh_obj(f"{prefix}_Lips", create_grid_surface_bm(lip_grid), mats["mat_skin_lip"]), subsurf_levels=1))

    # Socketed 3D Eyes & Brows
    for side in (-1.0, 1.0):
        ex = side * 0.0265 * fem_scale
        ey = 1.636
        ez = 0.077
        bm_scl = create_loft_tube_bm([(ex, ey, ez - 0.003), (ex, ey, ez + 0.006)], [(0.012, 0.008), (0.005, 0.004)], segs=12)
        objs.append(add_modifiers(new_mesh_obj(f"{prefix}_Sclera_{side}", bm_scl, mats["mat_eye_sclera"]), subsurf_levels=1))
        bm_ir = create_loft_tube_bm([(ex, ey, ez + 0.005), (ex, ey, ez + 0.0072)], [(0.0058, 0.0060), (0.0022, 0.0022)], segs=12, cap_start=False, cap_end=True)
        objs.append(new_mesh_obj(f"{prefix}_Iris_{side}", bm_ir, mats["mat_eye_iris"]))
        bm_pu = create_loft_tube_bm([(ex, ey, ez + 0.0068), (ex, ey, ez + 0.0078)], [(0.0028, 0.0028), (0.0012, 0.0012)], segs=10, cap_start=False, cap_end=True)
        objs.append(new_mesh_obj(f"{prefix}_Pupil_{side}", bm_pu, mats["mat_eye_pupil"]))
        bm_sp = create_loft_tube_bm([(ex - 0.0018, ey + 0.002, ez + 0.0076), (ex - 0.0018, ey + 0.002, ez + 0.0084)], [(0.0013, 0.0013), (0.0005, 0.0005)], segs=8)
        objs.append(new_mesh_obj(f"{prefix}_Spark_{side}", bm_sp, mats["mat_eye_spark"]))
        lash_pts = [(ex - side * 0.011, ey - 0.001, ez + 0.006), (ex, ey + 0.0052, ez + 0.008), (ex + side * 0.013, ey + 0.0018, ez + 0.004)]
        objs.append(add_modifiers(new_mesh_obj(f"{prefix}_Lash_{side}", create_loft_tube_bm(lash_pts, [(0.0010, 0.0010), (0.0018, 0.0018), (0.0008, 0.0008)], segs=6), mats["mat_hair"]), subsurf_levels=1))
        brow_y2 = 1.656 if style == "chignon" else 1.662
        b_pts = [(side * 0.011, 1.651, 0.088), (side * 0.028, 1.655, 0.086), (side * 0.048, brow_y2, 0.072)]
        objs.append(add_modifiers(new_mesh_obj(f"{prefix}_Brow_{side}", create_hair_lock_bm(b_pts, [(0, 0.1, 1), (side * 0.3, 0.1, 0.9), (side * 0.6, 0.1, 0.7)], [0.0020, 0.0026, 0.0008], [0.0015, 0.0020, 0.0008]), mats["mat_hair"]), subsurf_levels=1))

    # Hair cap
    cap_grid = []
    for (cy, crx, crz, arc_frac) in [
        (1.535, 0.056, 0.068, 0.58),
        (1.595, 0.080, 0.090, 0.66),
        (1.655, 0.086, 0.098, 0.72),
        (1.710, 0.086, 0.098, 0.82),
        (1.755, 0.072, 0.084, 0.96),
        (1.780, 0.036, 0.042, 1.00),
    ]:
        crow = []
        for iu in range(17):
            ang = math.pi + ((iu / 16.0) - 0.5) * 2.0 * math.pi * arc_frac
            crow.append((math.sin(ang) * crx * fem_scale, cy, math.cos(ang) * crz - 0.008))
        cap_grid.append(crow)
    objs.append(add_modifiers(new_mesh_obj(f"{prefix}_HairCap", create_grid_surface_bm(cap_grid), mats["mat_hair"]), solidify_thickness=0.008, solidify_offset=1.0, subsurf_levels=1))

    # Curtain fringe & temple locks
    for side in (-1.0, 1.0):
        fr_pts = [(side * 0.008, 1.748, 0.078), (side * 0.044, 1.724, 0.084), (side * 0.072 * fem_scale, 1.668, 0.062)]
        objs.append(add_modifiers(new_mesh_obj(f"{prefix}_Fringe_{side}", create_hair_lock_bm(fr_pts, [(0, 0.3, 0.9), (side * 0.4, 0.2, 0.8), (side * 0.7, 0.1, 0.6)], [0.015, 0.018, 0.005], [0.006, 0.007, 0.003]), mats["mat_hair"]), subsurf_levels=1))
        tl_pts = [(side * 0.066 * fem_scale, 1.685, 0.052), (side * 0.072 * fem_scale, 1.595, 0.046), (side * 0.062 * fem_scale, 1.485, 0.062)]
        objs.append(add_modifiers(new_mesh_obj(f"{prefix}_Temple_{side}", create_hair_lock_bm(tl_pts, [(side, 0, 0.4), (side, 0, 0.5), (side * 0.7, 0, 0.7)], [0.011, 0.013, 0.003], [0.005, 0.006, 0.002]), mats["mat_hair"]), subsurf_levels=1))

    if style == "chignon":
        # Shen Qinghe Song-Ming Coiled Twin Chignon Buns + Celadon Jade Hairpins + Draped Back Tresses
        bm_top = create_loft_tube_bm([(0.0, 1.760, -0.028), (0.0, 1.825, -0.036), (0.0, 1.855, -0.040)], [(0.052, 0.048), (0.058, 0.046), (0.032, 0.028)], segs=14)
        objs.append(add_modifiers(new_mesh_obj("Shen_ChignonBun", bm_top, mats["mat_hair"]), subsurf_levels=1))
        for side in (-1.0, 1.0):
            loop_pts = [
                (side * 0.025, 1.795, -0.035),
                (side * 0.068, 1.815, -0.038),
                (side * 0.072, 1.758, -0.042),
                (side * 0.028, 1.748, -0.038),
            ]
            objs.append(add_modifiers(new_mesh_obj(f"Shen_HairLoop_{side}", create_loft_tube_bm(loop_pts, [(0.016, 0.016), (0.020, 0.018), (0.018, 0.016), (0.014, 0.014)], segs=10), mats["mat_hair"]), subsurf_levels=1))
            pin_pts = [(side * 0.022, 1.805, -0.026), (side * 0.105, 1.828, -0.018)]
            objs.append(add_modifiers(new_mesh_obj(f"Shen_JadePin_{side}", create_loft_tube_bm(pin_pts, [(0.005, 0.005), (0.010, 0.012)], segs=10), mats["mat_jade"]), subsurf_levels=1))
        # Soft back hair drape
        bh_pts = [(0.0, 1.66, -0.095), (0.0, 1.44, -0.128), (0.0, 1.20, -0.145)]
        objs.append(add_modifiers(new_mesh_obj("Shen_BackHair", create_hair_lock_bm(bh_pts, [(0, 0, -1), (0, 0, -1), (0, 0, -1)], [0.068, 0.082, 0.045], [0.016, 0.018, 0.010]), mats["mat_hair"]), subsurf_levels=1))
    elif style == "pei_martial":
        # Pei Zhao Gilt Forehead Circlet (抹额金箍) + High Martial Topknot & Ponytail
        bm_hb = create_loft_tube_bm([(0.0, 1.698, -0.006), (0.0, 1.716, -0.006)], [(0.086, 0.098), (0.086, 0.098)], segs=20, cap_start=False, cap_end=False)
        objs.append(add_modifiers(new_mesh_obj("Pei_GiltCirclet", bm_hb, mats["mat_metal_gilt"]), solidify_thickness=0.004, bevel_width=0.001, subsurf_levels=1))
        bm_kn = create_loft_tube_bm([(0.0, 1.770, -0.020), (0.0, 1.845, -0.024)], [(0.038, 0.042), (0.028, 0.030)], segs=12)
        objs.append(add_modifiers(new_mesh_obj("Pei_Topknot", bm_kn, mats["mat_hair"]), subsurf_levels=1))
        bm_gc = create_loft_tube_bm([(0.0, 1.778, -0.020), (0.0, 1.812, -0.022)], [(0.044, 0.048), (0.042, 0.046)], segs=14, cap_start=False, cap_end=False)
        objs.append(add_modifiers(new_mesh_obj("Pei_CrownRing", bm_gc, mats["mat_metal_gilt"]), solidify_thickness=0.004, subsurf_levels=1))
        for pi, ox in enumerate([-0.016, 0.0, 0.016]):
            p_pts = [(ox * 0.4, 1.835, -0.040), (ox, 1.855, -0.115), (ox * 1.3, 1.640, -0.178), (ox * 1.5, 1.320, -0.190)]
            objs.append(add_modifiers(new_mesh_obj(f"Pei_Pony_{pi}", create_hair_lock_bm(p_pts, [(0, 0.8, -0.5), (0, 0.4, -0.9), (0, 0, -1), (0, -0.1, -1)], [0.018, 0.026, 0.024, 0.005], [0.008, 0.012, 0.010, 0.003]), mats["mat_hair"]), subsurf_levels=1))
    else:
        # Villager / Scholar simple tied bun
        bm_vn = create_loft_tube_bm([(0.0, 1.768, -0.020), (0.0, 1.835, -0.022)], [(0.040, 0.044), (0.026, 0.028)], segs=12)
        objs.append(add_modifiers(new_mesh_obj(f"{prefix}_Bun", bm_vn, mats["mat_hair"]), subsurf_levels=1))
        bm_vt = create_loft_tube_bm([(0.0, 1.772, -0.020), (0.0, 1.792, -0.020)], [(0.044, 0.048), (0.044, 0.048)], segs=14, cap_start=False, cap_end=False)
        objs.append(add_modifiers(new_mesh_obj(f"{prefix}_BunTie", bm_vt, mats["mat_cloth_trim"]), solidify_thickness=0.0035, subsurf_levels=1))

    return objs


def build_shen_qinghe_glb() -> str:
    """Build Shen Qinghe 1:1 faithful to Master A (ivory inner tunic + celadon vest & pleated skirt with ivory front apron panel!)."""
    clear_scene()
    mats = ensure_materials()
    # Master A Shen Qinghe exact mineral palette:
    # mat_cloth_white = warm ivory-cream (#e2dcc8), mat_cloth_robe = celadon-sage (#5a866e), mat_cloth_trim = deep celadon-jade (#3d6350)
    mats["mat_cloth_white"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.86, 0.83, 0.74, 1.0)
    mats["mat_cloth_robe"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.34, 0.53, 0.43, 1.0)
    mats["mat_cloth_trim"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.23, 0.39, 0.31, 1.0)
    mats["mat_eye_iris"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.22, 0.48, 0.38, 1.0)

    objs = _build_custom_head_and_hair(mats, "Shen", fem_scale=0.92, style="chignon")
    _add_sculpted_boots(objs, mats, "mat_cloth_trim", "mat_sole_felt", with_wraps=False)

    # Ivory inner 交领襦衫 + wide cream sleeves (Master A!)
    _add_hanfu_torso_and_collars(objs, mats, "mat_cloth_white", "mat_cloth_trim", "mat_cloth_white", slender_scale=0.90)
    _add_hanfu_sleeves(objs, mats, left_wide=True, right_wide=True, sleeve_mat="mat_cloth_white", cuff_mat="mat_cloth_robe", slender_scale=0.90)
    _add_sculpted_hands(objs, mats, left_pos=(-0.345, 0.985, 0.085), right_pos=(0.345, 0.985, 0.085))

    # Celadon sleeveless Song Bijia vest (比甲半臂, Solidify 4.5mm over the ivory inner tunic!)
    vest_grid = []
    for y, rx, rz in [(0.94, 0.146, 0.118), (1.14, 0.156, 0.124), (1.34, 0.162, 0.124), (1.46, 0.132, 0.104)]:
        vrow = []
        for iu in range(17):
            # Leave front center V-opening (-0.28..+0.28 rad) open so ivory inner tunic shows!
            ang = 0.28 + (iu / 16.0) * (math.tau - 0.56)
            vrow.append((math.sin(ang) * rx * 0.93, y, math.cos(ang) * rz * 0.93))
        vest_grid.append(vrow)
    objs.append(add_modifiers(new_mesh_obj("Shen_CeladonVest", create_grid_surface_bm(vest_grid), mats["mat_cloth_robe"]), solidify_thickness=0.005, bevel_width=0.001, subsurf_levels=1))

    # Full-length Song Pleated Skirt (百褶长裙, Y = 0.06 .. 0.96m) in Celadon + Ivory Front Apron Panel (素白裙门)!
    sk_grid = []
    for iv in range(8):
        tv = iv / 7.0
        y = 0.065 + tv * (0.96 - 0.065)
        rx = 0.255 * (1.0 - tv * 0.45)
        rz = 0.218 * (1.0 - tv * 0.45)
        srow = []
        for iu in range(28):
            ang = (iu / 28.0) * math.tau
            pleat = math.cos(ang * 14.0) * 0.011 * (1.0 - tv)
            srow.append((math.sin(ang) * (rx + pleat), y, math.cos(ang) * (rz + pleat)))
        sk_grid.append(srow)
    objs.append(add_modifiers(new_mesh_obj("Shen_PleatedSkirt", create_grid_surface_bm(sk_grid, closed_u=True), mats["mat_cloth_white"]), subsurf_levels=1))

    # Celadon outer wrap overskirt panels (leaving front ivory apron [-0.30..+0.30] visible just like Master A!)
    wrap_grid = []
    for iv in range(7):
        tv = iv / 6.0
        y = 0.13 + tv * (0.96 - 0.13)
        rx = 0.258 * (1.0 - tv * 0.45) + 0.005
        rz = 0.220 * (1.0 - tv * 0.45) + 0.005
        wrow = []
        for iu in range(21):
            ang = 0.32 + (iu / 20.0) * (math.tau - 0.64)
            pleat = math.cos(ang * 12.0) * 0.008 * (1.0 - tv)
            wrow.append((math.sin(ang) * (rx + pleat), y, math.cos(ang) * (rz + pleat)))
        wrap_grid.append(wrow)
    objs.append(add_modifiers(new_mesh_obj("Shen_CeladonOverskirt", create_grid_surface_bm(wrap_grid), mats["mat_cloth_robe"]), solidify_thickness=0.0045, subsurf_levels=1))

    # Celadon waist sash + two long front hanging sash ribbons (Master A signature detail!)
    bm_ws = create_loft_tube_bm([(0.0, 0.93, 0.0), (0.0, 1.00, 0.0)], [(0.146, 0.122), (0.142, 0.118)], segs=22, cap_start=False, cap_end=False)
    objs.append(add_modifiers(new_mesh_obj("Shen_WaistSash", bm_ws, mats["mat_cloth_trim"]), solidify_thickness=0.005, subsurf_levels=1))
    for rs in (-1.0, 1.0):
        rib_g = [
            [(rs * 0.036 - 0.014, 0.95, 0.126), (rs * 0.036 + 0.014, 0.95, 0.126)],
            [(rs * 0.044 - 0.016, 0.62, 0.172), (rs * 0.044 + 0.016, 0.62, 0.172)],
            [(rs * 0.050 - 0.014, 0.28, 0.205), (rs * 0.050 + 0.014, 0.28, 0.205)],
        ]
        objs.append(add_modifiers(new_mesh_obj(f"Shen_FrontRibbon_{rs}", create_grid_surface_bm(rib_g), mats["mat_cloth_trim"]), solidify_thickness=0.003, subsurf_levels=1))

    joined = realize_and_join(objs, "ChrShenQinghe", rain_max_y=0.34)
    return export_glb(joined, "chr_shen_qinghe.glb")


def build_pei_zhao_glb() -> str:
    """Build Pei Zhao 1:1 faithful to Master B (ivory-gold martial robe + dark bronze-leather armor & crimson sash)."""
    clear_scene()
    mats = ensure_materials()
    mats["mat_cloth_robe"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.84, 0.80, 0.69, 1.0)
    mats["mat_cloth_dark"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.20, 0.15, 0.11, 1.0)
    mats["mat_cloth_trim"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.68, 0.50, 0.22, 1.0)
    mats["mat_eye_iris"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.62, 0.44, 0.18, 1.0)

    objs = _build_custom_head_and_hair(mats, "Pei", fem_scale=1.02, style="pei_martial")
    _add_sculpted_boots(objs, mats, "mat_leather_dark", "mat_sole_felt", with_wraps=True)
    for side in (-1.0, 1.0):
        bm_tr = create_loft_tube_bm([(side * 0.10, 0.38, 0.0), (side * 0.10, 0.88, 0.0)], [(0.066, 0.070), (0.080, 0.084)], segs=12)
        objs.append(add_modifiers(new_mesh_obj(f"Pei_Trouser_{side}", bm_tr, mats["mat_cloth_dark"]), subsurf_levels=1))

    _add_hanfu_torso_and_collars(objs, mats, "mat_cloth_robe", "mat_cloth_trim", "mat_cloth_white", slender_scale=1.04)
    _add_hanfu_sleeves(objs, mats, left_wide=False, right_wide=False, sleeve_mat="mat_cloth_robe", cuff_mat="mat_cloth_trim", slender_scale=1.04)
    _add_sculpted_hands(objs, mats)

    # Armored leather-gilt shoulder pauldrons (肩吞)
    for side in (-1.0, 1.0):
        p_grid = [
            [(side * 0.12, 1.48, -0.07), (side * 0.12, 1.49, 0.0), (side * 0.12, 1.48, 0.07)],
            [(side * 0.23, 1.41, -0.08), (side * 0.24, 1.42, 0.0), (side * 0.23, 1.41, 0.08)],
            [(side * 0.26, 1.32, -0.06), (side * 0.27, 1.33, 0.0), (side * 0.26, 1.32, 0.06)],
        ]
        objs.append(add_modifiers(new_mesh_obj(f"Pei_Pauldron_{side}", create_grid_surface_bm(p_grid), mats["mat_leather"]), solidify_thickness=0.006, bevel_width=0.0015, subsurf_levels=1))

    # Split ivory martial skirt + leather waist tassets + crimson sash
    for pname, a0, a1 in [("Front", -0.38, 0.38), ("Back", math.pi - 0.40, math.pi + 0.40), ("Left", -math.pi + 0.36, -0.36), ("Right", 0.36, math.pi - 0.36)]:
        pgrid = []
        for iv in range(6):
            tv = iv / 5.0
            y = 0.22 + tv * (0.92 - 0.22)
            rx = 0.24 * (1.0 - tv) + 0.152 * tv
            rz = 0.20 * (1.0 - tv) + 0.122 * tv
            pgrid.append([(math.sin(a0 + (a1 - a0) * (iu / 7.0)) * rx, y, math.cos(a0 + (a1 - a0) * (iu / 7.0)) * rz) for iu in range(8)])
        objs.append(add_modifiers(new_mesh_obj(f"Pei_Skirt_{pname}", create_grid_surface_bm(pgrid), mats["mat_cloth_robe"]), solidify_thickness=0.0045, subsurf_levels=1))

    bm_belt = create_loft_tube_bm([(0.0, 0.89, 0.0), (0.0, 0.99, 0.0)], [(0.166, 0.136), (0.162, 0.132)], segs=22, cap_start=False, cap_end=False)
    objs.append(add_modifiers(new_mesh_obj("Pei_GiltBelt", bm_belt, mats["mat_leather"]), solidify_thickness=0.006, bevel_width=0.0015, subsurf_levels=1))
    bm_red = create_loft_tube_bm([(0.0, 0.925, 0.0), (0.0, 0.958, 0.0)], [(0.171, 0.140), (0.171, 0.140)], segs=22, cap_start=False, cap_end=False)
    objs.append(add_modifiers(new_mesh_obj("Pei_RedCord", bm_red, mats["mat_cloth_red"]), solidify_thickness=0.004, subsurf_levels=1))

    joined = realize_and_join(objs, "ChrPeiZhao", rain_max_y=0.38)
    return export_glb(joined, "chr_pei_zhao.glb")


def build_wuxia_villager_glb() -> str:
    """Build clean universal Subsurf+Solidify+BVH-AO humanoid body for NPCs & Rogue/Shaman cultivators."""
    clear_scene()
    mats = ensure_materials()
    objs = _build_custom_head_and_hair(mats, "Vil", fem_scale=0.98, style="villager")
    _add_sculpted_boots(objs, mats, "mat_leather_dark", "mat_sole_felt", with_wraps=True)
    _add_hanfu_torso_and_collars(objs, mats, "mat_cloth_robe", "mat_cloth_trim", "mat_cloth_white", slender_scale=0.98)
    _add_hanfu_sleeves(objs, mats, left_wide=True, right_wide=True, sleeve_mat="mat_cloth_robe", cuff_mat="mat_cloth_trim", slender_scale=0.98)
    _add_sculpted_hands(objs, mats)

    sk_grid = []
    for iv in range(7):
        tv = iv / 6.0
        y = 0.15 + tv * (0.92 - 0.15)
        rx = 0.245 * (1.0 - tv * 0.42)
        rz = 0.205 * (1.0 - tv * 0.42)
        srow = []
        for iu in range(24):
            ang = (iu / 24.0) * math.tau
            pleat = math.cos(ang * 10.0) * 0.008 * (1.0 - tv)
            srow.append((math.sin(ang) * (rx + pleat), y, math.cos(ang) * (rz + pleat)))
        sk_grid.append(srow)
    objs.append(add_modifiers(new_mesh_obj("Vil_Skirt", create_grid_surface_bm(sk_grid, closed_u=True), mats["mat_cloth_dark"]), solidify_thickness=0.004, subsurf_levels=1))

    bm_sash = create_loft_tube_bm([(0.0, 0.90, 0.0), (0.0, 0.98, 0.0)], [(0.158, 0.128), (0.154, 0.125)], segs=20, cap_start=False, cap_end=False)
    objs.append(add_modifiers(new_mesh_obj("Vil_Sash", bm_sash, mats["mat_leather"]), solidify_thickness=0.005, subsurf_levels=1))

    joined = realize_and_join(objs, "ChrWuxiaVillager", rain_max_y=0.36)
    return export_glb(joined, "chr_wuxia_villager.glb")


def build_herb_basket_glb() -> str:
    """Build Shen Qinghe's woven bamboo herb basket (竹编采药篮 filled with green herbs) matching Master A!"""
    clear_scene()
    mats = ensure_materials()
    # Warm woven bamboo ochre + fresh medicinal jade-green herbs
    mats["mat_leather"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.58, 0.46, 0.27, 1.0)
    mats["mat_cloth_trim"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.30, 0.48, 0.34, 1.0)

    objs: list[bpy.types.Object] = []
    # Open woven basket body (centered around handle grip at (0, 0, 0) so BoneAttachment3D hangs naturally!)
    b_grid = []
    for y, rx, rz in [(-0.28, 0.095, 0.082), (-0.22, 0.132, 0.112), (-0.13, 0.138, 0.116), (-0.05, 0.122, 0.104)]:
        b_grid.append([(math.sin((s / 18.0) * math.tau) * rx, y, math.cos((s / 18.0) * math.tau) * rz) for s in range(18)])
    objs.append(add_modifiers(new_mesh_obj("BasketBody", create_grid_surface_bm(b_grid, closed_u=True), mats["mat_leather"]), solidify_thickness=0.008, bevel_width=0.002, subsurf_levels=1))

    bm_bot = create_loft_tube_bm([(0.0, -0.285, 0.0), (0.0, -0.272, 0.0)], [(0.092, 0.080), (0.098, 0.084)], segs=16)
    objs.append(add_modifiers(new_mesh_obj("BasketBase", bm_bot, mats["mat_leather"]), subsurf_levels=1))

    # Rolled rim + arched handle (提梁穿过手腕 (0, 0.06, 0))
    bm_rim = create_loft_tube_bm([(0.0, -0.056, 0.0), (0.0, -0.042, 0.0)], [(0.126, 0.108), (0.126, 0.108)], segs=18, cap_start=False, cap_end=False)
    objs.append(add_modifiers(new_mesh_obj("BasketRim", bm_rim, mats["mat_leather"]), solidify_thickness=0.008, subsurf_levels=1))

    h_pts = [(-0.122, -0.048, 0.0), (-0.115, 0.045, 0.0), (0.0, 0.092, 0.0), (0.115, 0.045, 0.0), (0.122, -0.048, 0.0)]
    objs.append(add_modifiers(new_mesh_obj("BasketHandle", create_loft_tube_bm(h_pts, [(0.010, 0.012)] * 5, segs=8), mats["mat_leather"]), subsurf_levels=1))

    # Gathered medicinal herb leaves inside basket
    for hi in range(7):
        ang = (hi / 7.0) * math.tau
        hp0 = (math.sin(ang) * 0.04, -0.11, math.cos(ang) * 0.035)
        hp1 = (math.sin(ang) * 0.085, -0.035 + (hi % 2) * 0.02, math.cos(ang) * 0.075)
        objs.append(add_modifiers(new_mesh_obj(f"HerbCluster_{hi}", create_loft_tube_bm([hp0, hp1], [(0.028, 0.024), (0.012, 0.010)], segs=8), mats["mat_cloth_trim"]), subsurf_levels=1))

    joined = realize_and_join(objs, "PropHerbBasket", rain_max_y=0.0)
    return export_glb(joined, "prop_herb_basket.glb")


def build_mist_wolf_king_glb() -> str:
    """Build Mist Wolf King 1:1 faithful to Master B: hunched shoulders, deep chest + tucked lupine waist, splayed pounce limbs, lowered snarling fanged skull, and 52 swept-back fur plumes (zero sausage tubes or shark fins!)."""
    clear_scene()
    mats = ensure_materials()
    mats["mat_cloth_robe"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.24, 0.18, 0.29, 1.0)
    mats["mat_cloth_dark"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.13, 0.10, 0.17, 1.0)
    mats["mat_cloth_trim"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.21, 0.36, 0.28, 1.0)
    mats["mat_jade_glow"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.36, 0.82, 0.62, 1.0)
    mats["mat_skin_lip"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.46, 0.17, 0.19, 1.0)

    objs: list[bpy.types.Object] = []

    # 1. Anatomical Lupine Torso Grid (Subsurf Level 2): narrow tucked greyhound waist -> deep keel chest & towering hunched shoulders -> lowered predatory neck!
    torso_sections = [
        # (y_center, z_pos, rx_width, ry_top, ry_belly_depth)
        (1.24, -1.06, 0.16, 0.18, 0.16),  # Tail base / rump
        (1.34, -0.78, 0.28, 0.28, 0.26),  # Muscular pelvis / haunches
        (1.36, -0.36, 0.21, 0.24, 0.17),  # Tucked lupine abdomen (high tucked waist!)
        (1.44,  0.14, 0.35, 0.36, 0.38),  # Mid ribcage
        (1.56,  0.62, 0.43, 0.46, 0.46),  # Towering hunched scapula & deep sternum!
        (1.48,  1.02, 0.35, 0.36, 0.34),  # Muscular lowered predatory neck
        (1.40,  1.28, 0.26, 0.26, 0.24),  # Skull base
    ]
    t_grid = []
    segs_t = 20
    for yc, zc, rx, ry_up, ry_dn in torso_sections:
        row = []
        for s in range(segs_t):
            ang = (s / segs_t) * math.tau
            sa, ca = math.sin(ang), math.cos(ang)
            ry = ry_up if ca >= 0.0 else ry_dn
            # Slight lateral shoulder/rib definition
            x_pt = sa * rx * (1.06 if abs(ca) < 0.45 else 0.94)
            y_pt = yc + ca * ry
            row.append((x_pt, y_pt, zc))
        t_grid.append(row)
    objs.append(add_modifiers(new_mesh_obj("Wolf_AnatomicalTorso", create_grid_surface_bm(t_grid, closed_u=True), mats["mat_cloth_robe"]), subsurf_levels=2))

    # 2. Four Splayed Predatory Pounce Limbs (wide forward-lunging front stance + muscular digitigrade hind legs!)
    front_legs = [
        ("FL", -1.0, 1.06, 0.14),  # Left front lunging forward-wide like Master B!
        ("FR",  1.0, 0.76, -0.04),
    ]
    for tag, sgn, paw_z, z_shift in front_legs:
        lpts = [
            (sgn * 0.34, 1.44, 0.62 + z_shift),   # Scapula
            (sgn * 0.46, 0.96, 0.50 + z_shift),   # Angled elbow (tucked back)
            (sgn * 0.52, 0.48, paw_z - 0.18),     # Forearm / wrist
            (sgn * 0.55, 0.16, paw_z - 0.04),     # Sloped pastern
            (sgn * 0.56, 0.03, paw_z + 0.06),     # Wide planted paw
        ]
        lrads = [(0.22, 0.28), (0.15, 0.19), (0.10, 0.12), (0.09, 0.11), (0.15, 0.18)]
        objs.append(add_modifiers(new_mesh_obj(f"Wolf_Leg_{tag}", create_loft_tube_bm(lpts, lrads, segs=12), mats["mat_cloth_robe"]), subsurf_levels=2))
        # Swept elbow fur tuft
        ef_pts = [(sgn * 0.46, 1.02, 0.46 + z_shift), (sgn * 0.52, 0.92, 0.24 + z_shift), (sgn * 0.50, 0.84, 0.08 + z_shift)]
        objs.append(add_modifiers(new_mesh_obj(f"Wolf_ElbowTuft_{tag}", create_hair_lock_bm(ef_pts, [(sgn, 0.2, -0.8)] * 3, [0.07, 0.09, 0.015], [0.035, 0.04, 0.01]), mats["mat_cloth_robe"]), subsurf_levels=1))
        px, _, pz = lpts[-1]
        for ci in range(4):
            ca = (ci - 1.5) * 0.25 + sgn * 0.08
            cx0, cz0 = px + math.sin(ca) * 0.11, pz + math.cos(ca) * 0.13
            cpts = [(cx0, 0.07, cz0), (cx0 + math.sin(ca) * 0.05, 0.04, cz0 + 0.09), (cx0 + math.sin(ca) * 0.07, 0.004, cz0 + 0.17)]
            objs.append(add_modifiers(new_mesh_obj(f"Wolf_Claw_{tag}_{ci}", create_loft_tube_bm(cpts, [(0.030, 0.034), (0.020, 0.022), (0.005, 0.006)], segs=6), mats["mat_leather_dark"]), subsurf_levels=1))

    hind_legs = [
        ("BL", -1.0, -0.78),
        ("BR",  1.0, -0.90),
    ]
    for tag, sgn, paw_z in hind_legs:
        lpts = [
            (sgn * 0.28, 1.28, -0.74),            # Hip / femur head
            (sgn * 0.44, 0.90, -0.58),            # Forward stifle (knee)
            (sgn * 0.46, 0.54, -1.06),            # Sharp backward hock!
            (sgn * 0.47, 0.16, paw_z - 0.08),     # Metatarsus
            (sgn * 0.48, 0.03, paw_z + 0.06),     # Planted hind paw
        ]
        lrads = [(0.24, 0.32), (0.17, 0.23), (0.10, 0.14), (0.085, 0.105), (0.14, 0.17)]
        objs.append(add_modifiers(new_mesh_obj(f"Wolf_Leg_{tag}", create_loft_tube_bm(lpts, lrads, segs=12), mats["mat_cloth_dark"]), subsurf_levels=2))
        px, _, pz = lpts[-1]
        for ci in range(4):
            ca = (ci - 1.5) * 0.23
            cx0, cz0 = px + math.sin(ca) * 0.10, pz + math.cos(ca) * 0.12
            cpts = [(cx0, 0.065, cz0), (cx0 + math.sin(ca) * 0.05, 0.035, cz0 + 0.08), (cx0 + math.sin(ca) * 0.06, 0.004, cz0 + 0.15)]
            objs.append(add_modifiers(new_mesh_obj(f"Wolf_Claw_{tag}_{ci}", create_loft_tube_bm(cpts, [(0.026, 0.030), (0.018, 0.020), (0.005, 0.006)], segs=6), mats["mat_leather_dark"]), subsurf_levels=1))

    # 3. Fierce Lowered Snarling Wolf Skull, Cheek Ruffs, Scowling Brow, Fangs & Emerald Eyes (lowered predatory head ~(0, 1.38, 1.50))
    skull_sec = [
        (1.42, 1.20, 0.30, 0.27, 0.24),  # Occiput
        (1.43, 1.42, 0.32, 0.26, 0.20),  # Wide zygomatic cheekbones & brow
        (1.36, 1.64, 0.17, 0.15, 0.11),  # Snarling muzzle bridge
        (1.31, 1.88, 0.11, 0.10, 0.08),  # Snout tip
        (1.30, 1.95, 0.06, 0.06, 0.05),  # Nose pad
    ]
    sk_grid = []
    for yc, zc, rx, ry_u, ry_d in skull_sec:
        srow = []
        for s in range(16):
            ang = (s / 16.0) * math.tau
            sa, ca = math.sin(ang), math.cos(ang)
            srow.append((sa * rx, yc + ca * (ry_u if ca >= 0.0 else ry_d), zc))
        sk_grid.append(srow)
    objs.append(add_modifiers(new_mesh_obj("Wolf_Skull", create_grid_surface_bm(sk_grid, closed_u=True), mats["mat_cloth_robe"]), subsurf_levels=2))

    # Black wet nose tip
    objs.append(add_modifiers(new_mesh_obj("Wolf_Nose", create_loft_tube_bm([(0.0, 1.32, 1.91), (0.0, 1.32, 1.98)], [(0.065, 0.055), (0.035, 0.030)], segs=10), mats["mat_leather_dark"]), subsurf_levels=1))

    # Wide-open roaring lower jaw (-28 deg downward gape!) + crimson mouth interior
    jaw_pts = [(0.0, 1.28, 1.38), (0.0, 1.15, 1.62), (0.0, 1.06, 1.83)]
    objs.append(add_modifiers(new_mesh_obj("Wolf_LowerJaw", create_loft_tube_bm(jaw_pts, [(0.19, 0.10), (0.13, 0.07), (0.085, 0.048)], segs=12), mats["mat_cloth_dark"]), subsurf_levels=2))
    tongue_pts = [(0.0, 1.23, 1.44), (0.0, 1.14, 1.74)]
    objs.append(add_modifiers(new_mesh_obj("Wolf_Mouth", create_loft_tube_bm(tongue_pts, [(0.11, 0.04), (0.065, 0.025)], segs=8), mats["mat_skin_lip"]), subsurf_levels=1))

    for side in (-1.0, 1.0):
        # Curved upper & lower ivory canine fangs + carnassial teeth
        uf = [(side * 0.085, 1.28, 1.82), (side * 0.082, 1.16, 1.84)]
        lf = [(side * 0.070, 1.09, 1.79), (side * 0.074, 1.20, 1.80)]
        objs.append(add_modifiers(new_mesh_obj(f"Wolf_UFang_{side}", create_loft_tube_bm(uf, [(0.024, 0.024), (0.003, 0.003)], segs=8), mats["mat_cloth_white"]), subsurf_levels=1))
        objs.append(add_modifiers(new_mesh_obj(f"Wolf_LFang_{side}", create_loft_tube_bm(lf, [(0.020, 0.020), (0.003, 0.003)], segs=8), mats["mat_cloth_white"]), subsurf_levels=1))
        for ti in range(3):
            tz = 1.62 + ti * 0.055
            objs.append(new_mesh_obj(f"Wolf_Tooth_{side}_{ti}", create_loft_tube_bm([(side * 0.095, 1.29, tz), (side * 0.092, 1.23, tz)], [(0.013, 0.013), (0.003, 0.003)], segs=6), mats["mat_cloth_white"]))

        # Long fierce swept-back wolf ears (Master B!)
        e_pts = [(side * 0.19, 1.56, 1.34), (side * 0.30, 1.82, 1.18), (side * 0.36, 2.02, 1.04)]
        objs.append(add_modifiers(new_mesh_obj(f"Wolf_Ear_{side}", create_hair_lock_bm(e_pts, [(side * 0.5, 0.5, -0.7)] * 3, [0.105, 0.078, 0.012], [0.048, 0.034, 0.008]), mats["mat_cloth_robe"]), subsurf_levels=1))

        # Cheek fur ruffs flaring sideways from jaw
        for ci in range(3):
            cy_off = 1.38 - ci * 0.09
            c_pts = [(side * 0.25, cy_off, 1.38), (side * 0.40, cy_off - 0.02, 1.20), (side * 0.46, cy_off - 0.06, 1.02)]
            objs.append(add_modifiers(new_mesh_obj(f"Wolf_CheekRuff_{side}_{ci}", create_hair_lock_bm(c_pts, [(side * 0.85, 0.1, -0.5)] * 3, [0.065, 0.085, 0.014], [0.030, 0.038, 0.008]), mats["mat_cloth_robe"]), subsurf_levels=1))

        # Glowing angled emerald spirit eyes under scowling brow ridge
        eye_p = [(side * 0.155, 1.44, 1.56), (side * 0.180, 1.45, 1.60)]
        objs.append(new_mesh_obj(f"Wolf_Eye_{side}", create_loft_tube_bm(eye_p, [(0.038, 0.022), (0.014, 0.009)], segs=10), mats["mat_jade_glow"]))

    # Forehead emerald diamond mark (Master B signature!)
    gem_p = [(0.0, 1.55, 1.50), (0.0, 1.62, 1.54), (0.0, 1.68, 1.50)]
    objs.append(new_mesh_obj("Wolf_ForeheadGem", create_loft_tube_bm(gem_p, [(0.014, 0.012), (0.032, 0.018), (0.008, 0.008)], segs=8), mats["mat_jade_glow"]))

    # 4. 36 Layered Swept-Back Neck & Hunched-Shoulder Mane Plumes (sweeping naturally backward along the body, ZERO vertical shark fins!)
    mane_rings = [
        # (z_start, z_end, radius_x, y_center, count, moss_mod)
        (1.18, 0.62, 0.34, 1.50, 12, 5),
        (0.88, 0.22, 0.44, 1.60, 14, 4),
        (0.46, -0.24, 0.40, 1.54, 10, 4),
        (-0.10, -0.72, 0.28, 1.44, 6, 3),
    ]
    for r_idx, (z0, z2, rx_m, yc_m, cnt_m, moss_mod) in enumerate(mane_rings):
        for li in range(cnt_m):
            frac = (li / max(1, cnt_m - 1)) - 0.5  # -0.5 .. +0.5 across top & flanks
            ang = frac * math.pi * 1.25
            sx, ca = math.sin(ang), math.cos(ang)
            is_moss = ((li + r_idx) % moss_mod == 1) and abs(frac) < 0.38
            mat_f = mats["mat_cloth_trim"] if is_moss else mats["mat_cloth_robe"]
            zm = (z0 + z2) * 0.5
            p0 = (sx * rx_m * 0.92, yc_m + ca * 0.34, z0)
            p1 = (sx * (rx_m + 0.14), yc_m + ca * 0.44 + 0.05, zm)
            p2 = (sx * (rx_m + 0.10), yc_m + ca * 0.38 + 0.02, z2)
            objs.append(add_modifiers(new_mesh_obj(f"Wolf_Mane_{r_idx}_{li}", create_hair_lock_bm([p0, p1, p2], [(sx * 0.7, max(0.25, ca), -0.35)] * 3, [0.09, 0.13, 0.018], [0.04, 0.055, 0.01]), mat_f), subsurf_levels=1))

    # 5. Sweeping 9-Plume Giant S-Curved Bushy Wolf Tail (Master B!)
    tail_specs = [
        (0.00,  0.00, "mat_cloth_robe", 1.15),
        (-0.10, 0.03, "mat_cloth_robe", 0.95),
        (0.10,  0.03, "mat_cloth_robe", 0.95),
        (-0.06, 0.10, "mat_cloth_trim", 0.85),
        (0.06,  0.10, "mat_cloth_robe", 0.88),
        (0.00, -0.08, "mat_cloth_dark", 0.92),
        (-0.12,-0.04, "mat_cloth_dark", 0.80),
        (0.12, -0.04, "mat_cloth_dark", 0.80),
        (0.00,  0.13, "mat_cloth_robe", 0.78),
    ]
    for ti, (ox, oy, m_key, w_sc) in enumerate(tail_specs):
        t_pts = [
            (ox * 0.3, 1.26 + oy * 0.3, -1.00),
            (ox * 0.9, 1.18 + oy * 0.8, -1.42),
            (ox * 1.2, 1.44 + oy * 1.0, -1.82),
            (ox * 0.8, 1.92 + oy * 0.8, -1.98),
            (ox * 0.3, 2.28 + oy * 0.4, -1.84),
        ]
        objs.append(add_modifiers(new_mesh_obj(f"Wolf_Tail_{ti}", create_hair_lock_bm(t_pts, [(ox * 2.0, 0.65, -0.75)] * 5, [0.11 * w_sc, 0.20 * w_sc, 0.24 * w_sc, 0.16 * w_sc, 0.02], [0.07 * w_sc, 0.12 * w_sc, 0.14 * w_sc, 0.08 * w_sc, 0.01]), mats[m_key]), subsurf_levels=1))

    joined = realize_and_join(objs, "ChrBossMistWolfKing", rain_max_y=0.45)
    return export_glb(joined, "chr_boss_mist_wolf_king.glb")


def main() -> int:
    built = [
        build_gu_changqing_glb(),
        build_shen_qinghe_glb(),
        build_pei_zhao_glb(),
        build_wuxia_villager_glb(),
        build_herb_basket_glb(),
        build_mist_wolf_king_glb(),
    ]
    for p in built:
        print("EXPORTED_GLB:", p, os.path.getsize(p))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
