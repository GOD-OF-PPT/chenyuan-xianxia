#!/usr/bin/env python3
"""
Headless Blender 4.2 LTS + MPFB2 Base Mesh Generator (Stage 1 Verification Only).
Generates a lean, young adult East-Asian male swordsman base mesh with MPFB2's
built-in 53-bone `game_engine` skeleton, Subsurf L1 smooth topology, fitted CC0
eyeballs with clean centered corneal UVs, athletic hip trunks zone, and 48-ray BVH AO.
"""
from __future__ import annotations

import importlib
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree


def dynamic_import(pkg: str, key: str):
    for amod in list(sys.modules.keys()):
        if amod.endswith(pkg):
            mod = importlib.import_module(amod)
            return getattr(mod, key)
    raise ValueError(f"MPFB2 module not found: {pkg}.{key}")


def golden_hemisphere_dirs(n: int = 48) -> list[Vector]:
    dirs: list[Vector] = []
    phi = math.pi * (3.0 - math.sqrt(5.0))
    for i in range(n):
        z = (i + 0.5) / n
        r = math.sqrt(max(0.0, 1.0 - z * z))
        theta = phi * i
        dirs.append(Vector((math.cos(theta) * r, math.sin(theta) * r, z)))
    return dirs


def tangent_basis(nrm: Vector) -> tuple[Vector, Vector]:
    up = Vector((0.0, 0.0, 1.0)) if abs(nrm.z) < 0.92 else Vector((1.0, 0.0, 0.0))
    t = up.cross(nrm).normalized()
    b = nrm.cross(t).normalized()
    return t, b


def make_principled_mat(name: str, rgba: tuple[float, float, float, float], rough: float = 0.65) -> bpy.types.Material:
    m = bpy.data.materials.new(name=name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = rough
    return m


def main() -> None:
    out_glb = os.environ.get("MPFB2_OUT_GLB", "/home/antigravity/.gemini/jetski/scratch/gu_stage1/mpfb2_lean_swordsman_base.glb")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.preferences.addon_enable(module="bl_ext.user_default.mpfb")

    HumanService = dynamic_import("mpfb.services.humanservice", "HumanService")
    TargetService = dynamic_import("mpfb.services.targetservice", "TargetService")
    LocationService = dynamic_import("mpfb.services.locationservice", "LocationService")
    HumanObjectProperties = dynamic_import("mpfb.entities.objectproperties", "HumanObjectProperties")

    bm_obj = HumanService.create_human(
        mask_helpers=False,
        detailed_helpers=True,
        extra_vertex_groups=True,
        feet_on_ground=True,
        scale=0.1,
    )

    # 1. Macro phenotype: adult male, lean young swordsman (~20 yr, East Asian, ~1.77m)
    HumanObjectProperties.set_value("gender", 1.0, entity_reference=bm_obj)
    HumanObjectProperties.set_value("age", 0.47, entity_reference=bm_obj)
    HumanObjectProperties.set_value("asian", 0.90, entity_reference=bm_obj)
    HumanObjectProperties.set_value("caucasian", 0.10, entity_reference=bm_obj)
    HumanObjectProperties.set_value("african", 0.0, entity_reference=bm_obj)
    HumanObjectProperties.set_value("muscle", 0.44, entity_reference=bm_obj)
    HumanObjectProperties.set_value("weight", 0.25, entity_reference=bm_obj)
    HumanObjectProperties.set_value("proportions", 0.68, entity_reference=bm_obj)
    HumanObjectProperties.set_value("height", 0.63, entity_reference=bm_obj)
    TargetService.reapply_macro_details(bm_obj)

    # 2. Bundled MPFB2 targets for clean young swordsman proportions (zero manual vertex math)
    targets_root = LocationService.get_mpfb_data("targets")
    micro_targets = [
        ("head", "head-fat-decr.target.gz", 0.28),
        ("head", "head-invertedtriangular.target.gz", 0.20),
        ("chin", "chin-width-decr.target.gz", 0.20),
        ("cheek", "cheek-bones-incr.target.gz", 0.15),
        ("eyes", "eye-epicanthus-in-out.target.gz", 0.18),
        ("nose", "nose-scale-horiz-decr.target.gz", 0.14),
        ("torso", "torso-vshape-incr.target.gz", 0.22),
        ("torso", "measure-waist-circ-decr.target.gz", 0.22),
        ("hands", "hand-fingers-length-incr.target.gz", 0.18),
    ]
    for sub, fn, w in micro_targets:
        tpath = os.path.join(targets_root, sub, fn)
        if os.path.exists(tpath):
            TargetService.load_target(bm_obj, tpath, weight=w)

    # 3. Add MPFB2's official 53-bone game_engine skeleton BEFORE baking shape keys
    rig = HumanService.add_builtin_rig(bm_obj, "game_engine")
    bpy.context.view_layer.update()

    # Bake all MPFB2 shape keys into base mesh geometry
    TargetService.bake_targets(bm_obj)

    # 4. Keep body + fitted eyeballs + upper eyelash rim; remove bodysuit/cube helpers
    bpy.context.view_layer.objects.active = bm_obj
    mesh = bm_obj.data
    vg_map = {vg.name: vg.index for vg in bm_obj.vertex_groups}
    eye_l_idx = vg_map["helper-l-eye"]
    eye_r_idx = vg_map["helper-r-eye"]
    lash_l_idx = vg_map["helper-l-eyelashes-1"]
    lash_r_idx = vg_map["helper-r-eyelashes-1"]
    body_idx = vg_map["body"]

    head_vg = bm_obj.vertex_groups.get("head")
    if head_vg is None:
        head_vg = bm_obj.vertex_groups.new(name="head")
    eye_lash_vids: list[int] = []
    for v in mesh.vertices:
        g_ids = {g.group for g in v.groups if g.weight > 0.5}
        if g_ids & {eye_l_idx, eye_r_idx, lash_l_idx, lash_r_idx}:
            eye_lash_vids.append(v.index)

    rig_bone_names = {b.name for b in rig.data.bones}
    for vg in bm_obj.vertex_groups:
        if vg.name in rig_bone_names and vg.name != "head":
            vg.remove(eye_lash_vids)
    head_vg.add(eye_lash_vids, 1.0, 'REPLACE')

    poly_tags: list[int] = []  # 0=delete, 1=body, 2=eye_l, 3=eye_r, 4=lash
    for p in mesh.polygons:
        v_sets = [{g.group for g in mesh.vertices[vi].groups if g.weight > 0.5} for vi in p.vertices]
        common = set.intersection(*v_sets) if v_sets else set()
        if body_idx in common:
            poly_tags.append(1)
        elif eye_l_idx in common:
            poly_tags.append(2)
        elif eye_r_idx in common:
            poly_tags.append(3)
        elif (lash_l_idx in common) or (lash_r_idx in common):
            poly_tags.append(4)
        else:
            poly_tags.append(0)

    # Compute exact eyeball front-dome bounding centers (x_mid, y_min, z_mid) and radii
    eye_domes: list[tuple[float, float, float]] = []  # (x_mid, z_mid, radius)
    for tag_id in (2, 3):
        pts = [mesh.vertices[vi].co.copy() for pi, p in enumerate(mesh.polygons) if poly_tags[pi] == tag_id for vi in p.vertices]
        xs = [pt.x for pt in pts]
        zs = [pt.z for pt in pts]
        x_mid = 0.5 * (min(xs) + max(xs))
        z_mid = 0.5 * (min(zs) + max(zs))
        rad = max(0.008, 0.5 * max(max(xs) - min(xs), max(zs) - min(zs)))
        eye_domes.append((x_mid, z_mid, rad))
    print("Eyeball domes (x_mid, z_mid, rad):", eye_domes)

    mesh.materials.clear()
    mesh.materials.append(make_principled_mat("mat_mpfb_skin", (0.76, 0.57, 0.45, 1.0), 0.64))    # 0
    mesh.materials.append(make_principled_mat("mat_mpfb_eye", (0.86, 0.84, 0.80, 1.0), 0.12))     # 1
    mesh.materials.append(make_principled_mat("mat_mpfb_lash", (0.08, 0.08, 0.09, 1.0), 0.75))    # 2

    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.faces.ensure_lookup_table()
    to_del = []
    for fi, f in enumerate(bm.faces):
        t = poly_tags[fi]
        if t == 0:
            to_del.append(f)
        elif t == 1:
            f.material_index = 0
        elif t in (2, 3):
            f.material_index = 1
        elif t == 4:
            f.material_index = 2
    bmesh.ops.delete(bm, geom=to_del, context='FACES')
    loose_verts = [v for v in bm.verts if not v.link_faces]
    if loose_verts:
        bmesh.ops.delete(bm, geom=loose_verts, context='VERTS')
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(mesh)
    bm.free()

    for vg in list(bm_obj.vertex_groups):
        if vg.name not in rig_bone_names:
            bm_obj.vertex_groups.remove(vg)

    for md in list(bm_obj.modifiers):
        if md.type == 'MASK':
            bm_obj.modifiers.remove(md)
    sub = bm_obj.modifiers.new(name="SmoothSubsurf", type='SUBSURF')
    sub.levels = 1
    sub.render_levels = 1
    bpy.ops.object.modifier_move_to_index(modifier=sub.name, index=0)
    bpy.ops.object.modifier_apply(modifier=sub.name)

    # Project dead-center corneal UV (0.5, 0.5) on eyeball domes & bake 48-ray BVH AO into COLOR_0
    bm_ao = bmesh.new()
    bm_ao.from_mesh(mesh)
    bm_ao.verts.ensure_lookup_table()
    bm_ao.faces.ensure_lookup_table()
    uv_lay = bm_ao.loops.layers.uv.verify()

    for f in bm_ao.faces:
        if f.material_index == 1:
            fc = f.calc_center_median()
            xm, zm, rad = min(eye_domes, key=lambda d: (fc.x - d[0]) ** 2 + (fc.z - d[1]) ** 2)
            for loop in f.loops:
                dx = (loop.vert.co.x - xm) / rad
                dz = (loop.vert.co.z - zm) / rad
                u = 0.5 + dx * 0.5
                # Compensate for Blender glTF exporter V_gltf = 1.0 - V_blender
                v_bl = 0.5 + dz * 0.5
                loop[uv_lay].uv = (max(0.01, min(0.99, u)), max(0.01, min(0.99, v_bl)))

    bvh = BVHTree.FromBMesh(bm_ao, epsilon=1e-5)
    hemi_dirs = golden_hemisphere_dirs(48)
    max_dist = 0.28

    vert_ao = [1.0] * len(bm_ao.verts)
    vert_ridge = [0.0] * len(bm_ao.verts)
    for v in bm_ao.verts:
        nrm = v.normal.normalized()
        if nrm.length_squared < 1e-6:
            continue
        t_ax, b_ax = tangent_basis(nrm)
        origin = v.co + nrm * 0.0018
        hits = 0.0
        for hd in hemi_dirs:
            wdir = (t_ax * hd.x + b_ax * hd.y + nrm * hd.z).normalized()
            loc, _, _, dist = bvh.ray_cast(origin, wdir, max_dist)
            if loc is not None and dist is not None:
                hits += 1.0 - (dist / max_dist) * 0.65
        vert_ao[v.index] = max(0.10, min(1.0, 1.0 - (hits / len(hemi_dirs)) * 0.90))

        if len(v.link_edges) > 0:
            ang_sum = 0.0
            cnt = 0
            for e in v.link_edges:
                if len(e.link_faces) == 2:
                    ang_sum += e.calc_face_angle_signed(0.0)
                    cnt += 1
            if cnt > 0:
                vert_ridge[v.index] = max(0.0, min(1.0, (ang_sum / cnt) * 1.4))

    col_layer = bm_ao.loops.layers.color.new("COLOR_0")
    for f in bm_ao.faces:
        is_eye = (f.material_index == 1)
        for loop in f.loops:
            vi = loop.vert.index
            vz = loop.vert.co.z
            vx = abs(loop.vert.co.x)
            ao_c = max(0.78, vert_ao[vi]) if is_eye else vert_ao[vi]
            rg_c = 0.0 if is_eye else vert_ridge[vi]
            damp_c = max(0.0, min(1.0, (0.35 - vz) / 0.35)) * 0.25
            # Smooth athletic trunks mask in alpha: 0.0 inside hip shorts (0.79..0.97m), 1.0 on skin
            in_trunks = (not is_eye) and (0.79 <= vz <= 0.97) and (vx <= 0.21)
            alpha_tag = 0.0 if in_trunks else 1.0
            loop[col_layer] = (ao_c, rg_c, damp_c, alpha_tag)

    bm_ao.to_mesh(mesh)
    bm_ao.free()
    mesh.update()

    min_z = min(v.co.z for v in mesh.vertices)
    rig.location.z -= min_z
    bpy.context.view_layer.update()

    zs = [v.co.z - min_z for v in mesh.vertices]
    print(
        f"Exporting MPFB2 GLB -> {out_glb} | verts={len(mesh.vertices)} polys={len(mesh.polygons)} "
        f"height={max(zs):.3f}m bones={len(rig.data.bones)}"
    )

    os.makedirs(os.path.dirname(out_glb), exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    rig.select_set(True)
    bm_obj.select_set(True)
    bpy.context.view_layer.objects.active = rig

    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format='GLB',
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_skins=True,
        export_all_influences=False,
        export_morph=False,
        export_lights=False,
        export_cameras=False,
        export_attributes=True,
    )
    print("MPFB2 GLB EXPORT COMPLETE:", out_glb)


if __name__ == "__main__":
    main()
