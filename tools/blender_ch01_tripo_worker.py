"""Blender 4.2 headless worker for building Chapter 1 Tripo runtime GLBs (TA-08 / AB-13 v0.9.0).

Processes one or more specification entries passed via JSON config path (`--spec-json`),
producing calibrated 1:1 meter runtime `.glb` assets with watertight `LOD0` + `LOD1` meshes
and tiered PBR texture resolutions while leaving `assets_src/tripo-batch-20261203-01/` untouched.
"""

from __future__ import annotations

import json
import math
import os
import sys

from collections import deque
import bmesh
import bpy
from mathutils import Matrix, Vector
import numpy as np


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def resize_all_images(max_dim: int) -> None:
    for img in list(bpy.data.images):
        if img.size[0] <= 0 or img.size[1] <= 0:
            continue
        w, h = int(img.size[0]), int(img.size[1])
        if w > max_dim or h > max_dim:
            scale = float(max_dim) / float(max(w, h))
            nw = max(4, int(round(w * scale)))
            nh = max(4, int(round(h * scale)))
            img.scale(nw, nh)


def _collect_protected_vgroup_sets(
    mesh_obj: bpy.types.Object,
    arm_obj: bpy.types.Object | None,
    is_humanoid: bool,
) -> tuple[set[int], set[int], set[int]]:
    """Classify vertex groups into (hi_head, hi_paw, mid) using bone names and Armature ancestor chains."""
    hi_head: set[int] = set()
    hi_paw: set[int] = set()
    mid: set[int] = set()

    ancestors: dict[str, list[str]] = {}
    if arm_obj is not None and arm_obj.type == "ARMATURE":
        for b in arm_obj.data.bones:
            chain: list[str] = []
            cur = b
            while cur is not None:
                chain.append(cur.name.lower())
                cur = cur.parent
            ancestors[b.name] = chain

    for vg in mesh_obj.vertex_groups:
        chain = ancestors.get(vg.name, [vg.name.lower()])
        low_self = vg.name.lower()
        if is_humanoid:
            if any(any(k in nm for k in ("hand", "thumb", "index", "middle", "ring", "pinky")) for nm in chain):
                hi_paw.add(vg.index)
            elif any(any(k in nm for k in ("head", "neck")) for nm in chain):
                hi_head.add(vg.index)
            elif any(k in low_self for k in ("forearm", "foot", "toe")):
                mid.add(vg.index)
        else:
            if any(any(k in nm for k in ("limb_2", "limb_3", "limb_4")) for nm in chain):
                hi_paw.add(vg.index)
            elif any("head" in nm for nm in chain):
                hi_head.add(vg.index)
            elif "limb_1" in low_self:
                mid.add(vg.index)
    return hi_head, hi_paw, mid


def build_balanced_lod_vgroup(
    mesh_obj: bpy.types.Object,
    arm_obj: bpy.types.Object | None,
    is_humanoid: bool,
) -> str | None:
    """Create protection vertex group [0.0 .. 0.93] for Decimate with invert_vertex_group=True."""
    if not mesh_obj.vertex_groups:
        return None
    vg_name = "__LodProtect__"
    if vg_name in mesh_obj.vertex_groups:
        mesh_obj.vertex_groups.remove(mesh_obj.vertex_groups[vg_name])

    hi_head, hi_paw, mid_indices = _collect_protected_vgroup_sets(mesh_obj, arm_obj, is_humanoid)

    # Detect oversized headgear/hair-crown vertex sets on humanoids (>6500 head verts) so facial features
    # keep 0.93 protection while wide bamboo hats / tall bone crowns get 0.55 mid-tier protection.
    head_coords: list[Vector] = []
    if is_humanoid and hi_head:
        for v in mesh_obj.data.vertices:
            wh0 = sum(g.weight for g in v.groups if g.group in hi_head)
            if wh0 >= 0.25:
                head_coords.append(v.co)

    has_oversized_headgear = is_humanoid and len(head_coords) > 6500
    hx_mid = hy_lim = hz_lim = hx_half = 0.0
    if has_oversized_headgear:
        hxs = [c.x for c in head_coords]
        hys = [c.y for c in head_coords]
        hzs = [c.z for c in head_coords]
        hx_mid = 0.5 * (min(hxs) + max(hxs))
        hx_half = max(0.04, 0.38 * (max(hxs) - min(hxs)))
        # In Blender Z-up glTF import, -Y is forward (+Z in glTF) and +Z is up (+Y in glTF)
        hy_lim = min(hys) + 0.60 * (max(hys) - min(hys))
        hz_lim = min(hzs) + 0.74 * (max(hzs) - min(hzs))

    protect_vg = mesh_obj.vertex_groups.new(name=vg_name)
    for v in mesh_obj.data.vertices:
        w_head = 0.0
        w_paw = 0.0
        w_mid = 0.0
        for g in v.groups:
            if g.group in hi_paw:
                w_paw += g.weight
            elif g.group in hi_head:
                w_head += g.weight
            elif g.group in mid_indices:
                w_mid += g.weight

        head_w_cap = 0.92
        if has_oversized_headgear and w_head > 0.01:
            in_face_box = (abs(v.co.x - hx_mid) <= hx_half) and (v.co.y <= hy_lim) and (v.co.z <= hz_lim)
            head_w_cap = 0.93 if in_face_box else 0.55

        val = min(
            0.94,
            max(
                0.93 * min(1.0, w_paw),
                head_w_cap * min(1.0, w_head),
                0.55 * min(1.0, w_mid),
            ),
        )
        protect_vg.add([v.index], val, "REPLACE")
    return vg_name


def prune_pre_decimate_micro_shells(
    mesh_obj: bpy.types.Object,
    arm_obj: bpy.types.Object | None,
    is_humanoid: bool,
) -> None:
    """Prune tiny disconnected interior/floating marching-cubes shells (<150 tris) before RuntimeDecimate."""
    mesh = mesh_obj.data
    if len(mesh.polygons) < 500:
        return

    protected_verts: set[int] = set()
    if mesh_obj.vertex_groups:
        hi_head, hi_paw, _ = _collect_protected_vgroup_sets(mesh_obj, arm_obj, is_humanoid)
        hi_all = hi_head | hi_paw
        for v in mesh.vertices:
            if sum(g.weight for g in v.groups if g.group in hi_all) >= 0.25:
                protected_verts.add(v.index)

    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()
    bm.edges.ensure_lookup_table()
    bm.faces.ensure_lookup_table()

    vis: set[int] = set()
    comps: list[list[bmesh.types.BMFace]] = []
    for f in bm.faces:
        if f.index in vis:
            continue
        q: deque[bmesh.types.BMFace] = deque([f])
        vis.add(f.index)
        comp: list[bmesh.types.BMFace] = []
        while q:
            cf = q.popleft()
            comp.append(cf)
            for e in cf.edges:
                for nf in e.link_faces:
                    if nf.index not in vis:
                        vis.add(nf.index)
                        q.append(nf)
        comps.append(comp)

    changed = False
    if len(comps) > 1:
        comps.sort(key=len, reverse=True)
        # Protect static asset small parts (weapon tassels, hilts, ornaments); only prune tiny stray dust (<12 faces) on static meshes.
        min_keep_faces = 12 if arm_obj is None else 150
        to_del: list[bmesh.types.BMFace] = []
        for comp in comps[1:]:
            if len(comp) < min_keep_faces and not any(v.index in protected_verts for cf in comp for v in cf.verts):
                to_del.extend(comp)
        if to_del:
            bmesh.ops.delete(bm, geom=to_del, context="FACES")
            changed = True

    loose_e = [e for e in bm.edges if not e.link_faces]
    if loose_e:
        bmesh.ops.delete(bm, geom=loose_e, context="EDGES")
        changed = True
    loose_v = [v for v in bm.verts if not v.link_faces]
    if loose_v:
        bmesh.ops.delete(bm, geom=loose_v, context="VERTS")
        changed = True

    if changed:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(mesh)
        mesh.validate(verbose=False)
        mesh.update()
    bm.free()


def _f32_tri_area_and_alt(f: bmesh.types.BMFace) -> tuple[float, float]:
    """Compute exact float32 triangle area and minimum altitude matching exported glTF POSITION buffer."""
    vs = f.verts
    if len(vs) < 3:
        return 0.0, 0.0
    p0 = np.array([vs[0].co.x, vs[0].co.y, vs[0].co.z], dtype=np.float32)
    p1 = np.array([vs[1].co.x, vs[1].co.y, vs[1].co.z], dtype=np.float32)
    p2 = np.array([vs[2].co.x, vs[2].co.y, vs[2].co.z], dtype=np.float32)
    e01 = p1 - p0
    e02 = p2 - p0
    e12 = p2 - p1
    area = 0.5 * float(np.linalg.norm(np.cross(e01, e02)))
    max_e = max(float(np.linalg.norm(e01)), float(np.linalg.norm(e02)), float(np.linalg.norm(e12)), 1e-12)
    alt = (2.0 * area) / max_e
    return area, alt


def _triangulate_avoiding_collinear(bm: bmesh.types.BMesh, faces: list[bmesh.types.BMFace]) -> None:
    """Split 4-gons along a manifold diagonal maximizing min(area_1, area_2) so T-junctions never form 0-area or non-manifold tris."""
    quads = [f for f in faces if f.is_valid and len(f.verts) == 4]
    for qf in quads:
        if not qf.is_valid or len(qf.verts) != 4:
            continue
        v0, v1, v2, v3 = qf.verts[0], qf.verts[1], qf.verts[2], qf.verts[3]
        has_02 = bm.edges.get((v0, v2)) is not None
        has_13 = bm.edges.get((v1, v3)) is not None
        a_02 = -1.0 if has_02 else min(
            (v1.co - v0.co).cross(v2.co - v0.co).length,
            (v2.co - v0.co).cross(v3.co - v0.co).length,
        )
        a_13 = -1.0 if has_13 else min(
            (v1.co - v0.co).cross(v3.co - v0.co).length,
            (v2.co - v1.co).cross(v3.co - v1.co).length,
        )
        if a_02 < 0.0 and a_13 < 0.0:
            continue
        pair = [v0, v2] if a_02 >= a_13 else [v1, v3]
        try:
            bmesh.ops.connect_verts(bm, verts=pair)
        except Exception:
            pass
    rem = [f for f in bm.faces if f.is_valid and len(f.verts) > 3]
    if rem:
        bmesh.ops.triangulate(bm, faces=rem, quad_method="BEAUTY", ngon_method="EAR_CLIP")


def _ensure_outward_winding_bmesh(bm: bmesh.types.BMesh) -> None:
    """Guarantee positive signed volume (outward face winding) on every connected closed/major shell."""
    bm.faces.ensure_lookup_table()
    visited: set[int] = set()
    for f0 in bm.faces:
        if not f0.is_valid or f0.index in visited:
            continue
        island: list[bmesh.types.BMFace] = []
        stack = [f0]
        visited.add(f0.index)
        while stack:
            cf = stack.pop()
            island.append(cf)
            for e in cf.edges:
                for nf in e.link_faces:
                    if nf.is_valid and nf.index not in visited:
                        visited.add(nf.index)
                        stack.append(nf)
        if len(island) < 4:
            continue
        sv = 0.0
        for f in island:
            vs = [v.co for v in f.verts]
            v0 = vs[0]
            for k in range(1, len(vs) - 1):
                sv += v0.dot(vs[k].cross(vs[k + 1])) / 6.0
        if sv < -1e-9:
            bmesh.ops.reverse_faces(bm, faces=island)
    bm.normal_update()


def clean_manifold_and_normals(
    mesh_obj: bpy.types.Object,
    regularize_lod0: bool = False,
    max_tris: int = 0,
) -> None:
    """Repair slivers, cap small boundary loops, eliminate float32 zero-area/non-manifold faces, and smooth normals within face budget."""
    mesh = mesh_obj.data

    # Phase 1: Iterative hole filling (sides=16), sliver purge, and budget-respecting facet regularization
    for _pass in range(5):
        mesh.validate(verbose=False)
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bm.verts.ensure_lookup_table()
        bm.edges.ensure_lookup_table()
        bm.faces.ensure_lookup_table()

        changed = False
        seen: dict[tuple[tuple[float, float, float], ...], bmesh.types.BMFace] = {}
        bad_faces: set[bmesh.types.BMFace] = set()
        for f in bm.faces:
            if all(e.is_boundary for e in f.edges):
                bad_faces.add(f)
                continue
            pts = [
                (float(np.float32(v.co.x)), float(np.float32(v.co.y)), float(np.float32(v.co.z)))
                for v in f.verts
            ]
            if len(set(pts)) < 3 or f.calc_area() <= 1e-11:
                bad_faces.add(f)
                continue
            key = tuple(sorted(pts))
            if key in seen:
                bad_faces.add(f)
                bad_faces.add(seen[key])
            else:
                seen[key] = f

        for e in bm.edges:
            if len(e.link_faces) > 2:
                lfs = sorted(list(e.link_faces), key=lambda ff: ff.calc_area())
                for ff in lfs[:-2]:
                    bad_faces.add(ff)

        if bad_faces:
            bmesh.ops.delete(bm, geom=list(bad_faces), context="FACES")
            changed = True
            bm.verts.ensure_lookup_table()
            bm.edges.ensure_lookup_table()
            bm.faces.ensure_lookup_table()

        bnd_edges = [e for e in bm.edges if e.is_boundary]
        if bnd_edges:
            uv_layer = bm.loops.layers.uv.active
            vert_ref_uv: dict[int, tuple[float, float]] = {}
            if uv_layer is not None:
                for e in bnd_edges:
                    for v in e.verts:
                        if v.index not in vert_ref_uv and v.link_loops:
                            uv = v.link_loops[0][uv_layer].uv
                            vert_ref_uv[v.index] = (float(uv.x), float(uv.y))
            fill_res = bmesh.ops.holes_fill(bm, edges=bnd_edges, sides=16)
            filled_faces = fill_res.get("faces", [])
            if filled_faces:
                if uv_layer is not None:
                    for f in filled_faces:
                        for lp in f.loops:
                            ref_uv = vert_ref_uv.get(lp.vert.index)
                            if ref_uv is not None:
                                lp[uv_layer].uv = ref_uv
                _triangulate_avoiding_collinear(bm, filled_faces)
                changed = True
            else:
                # Fallback manifold fan cap for small simple loops (e.g. 4-16 edge pinhole openings)
                if _cap_simple_boundary_loops_manifold(bm, max_sides=24, max_diag_ratio=0.12) > 0:
                    changed = True

        non_tris = [f for f in bm.faces if len(f.verts) > 3]
        if non_tris:
            _triangulate_avoiding_collinear(bm, non_tris)
            changed = True

        # Respect face-count budget: only subdivide oversized triangles if strictly under max_tris headroom!
        budget_ok = (max_tris <= 0) or (len(bm.faces) < int(max_tris * 0.96))
        if regularize_lod0 and budget_ok and len(bm.faces) > 300:
            areas = np.array([f.calc_area() for f in bm.faces], dtype=np.float64)
            pos_areas = areas[areas > 1e-12]
            if len(pos_areas) > 200:
                s_a = np.sort(areas)
                med = float(np.median(pos_areas))
                top200 = float(s_a[-200:].sum() / max(s_a.sum(), 1e-12))
                p99_m = float(np.percentile(s_a, 99) / max(med, 1e-12))
                if top200 > 0.195 or p99_m > 26.0:
                    headroom = max(0, (int(max_tris) - len(bm.faces)) // 4) if max_tris > 0 else 120
                    k_top = min(headroom, min(96, max(16, len(s_a) // 48)))
                    if k_top >= 8:
                        thresh = float(s_a[-k_top])
                        big_edges: set[bmesh.types.BMEdge] = set()
                        for idx_f, f in enumerate(bm.faces):
                            if areas[idx_f] >= thresh:
                                for e in f.edges:
                                    big_edges.add(e)
                        if big_edges:
                            bmesh.ops.subdivide_edges(bm, edges=list(big_edges), cuts=1, use_grid_fill=True)
                            nt2 = [f for f in bm.faces if len(f.verts) > 3]
                            if nt2:
                                _triangulate_avoiding_collinear(bm, nt2)
                            changed = True

        loose_e = [e for e in bm.edges if not e.link_faces]
        if loose_e:
            bmesh.ops.delete(bm, geom=loose_e, context="EDGES")
            changed = True
        loose_v = [v for v in bm.verts if not v.link_faces]
        if loose_v:
            bmesh.ops.delete(bm, geom=loose_v, context="VERTS")
            changed = True

        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(mesh)
        bm.free()
        if not changed:
            break

    # Phase 2: Strict float32 zero-area & unfiltered non-manifold elimination + razor-fold normal guard
    for _final in range(24):
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bm.verts.ensure_lookup_table()
        bm.edges.ensure_lookup_table()
        bm.faces.ensure_lookup_table()

        # Weld any sub-micrometer coincident vertices so distinct indices never share float32 coords
        bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1.5e-6)
        nt = [f for f in bm.faces if len(f.verts) > 3]
        if nt:
            _triangulate_avoiding_collinear(bm, nt)

        bm.verts.ensure_lookup_table()
        bm.edges.ensure_lookup_table()
        bm.faces.ensure_lookup_table()

        # First try dissolving the longest shared edge of non-adjacent collinear zero-area triangles (preserves bnd=0!)
        dissolve_batch: list[bmesh.types.BMEdge] = []
        used_faces: set[int] = set()
        for f in list(bm.faces):
            if not f.is_valid or f.index in used_faces:
                continue
            area_f32, alt_f32 = _f32_tri_area_and_alt(f)
            if area_f32 <= 5e-9 or alt_f32 <= 2.0e-6:
                long_e = max(f.edges, key=lambda e: e.calc_length())
                if len(long_e.link_faces) == 2 and all(lf.index not in used_faces for lf in long_e.link_faces):
                    dissolve_batch.append(long_e)
                    for lf in long_e.link_faces:
                        used_faces.add(lf.index)
        if dissolve_batch and _final < 16:
            bmesh.ops.dissolve_edges(bm, edges=dissolve_batch, use_verts=False)
            nt3 = [f for f in bm.faces if len(f.verts) > 3]
            if nt3:
                _triangulate_avoiding_collinear(bm, nt3)
            bm.to_mesh(mesh)
            bm.free()
            continue

        # Delete any remaining degenerate/duplicate faces or >2-face non-manifold edges in exact float32 space
        f32_pos = {
            v.index: (float(np.float32(v.co.x)), float(np.float32(v.co.y)), float(np.float32(v.co.z)))
            for v in bm.verts
        }
        edge_faces: dict[tuple[tuple[float, float, float], tuple[float, float, float]], list[bmesh.types.BMFace]] = {}
        seen_tris: dict[tuple[tuple[float, float, float], ...], bmesh.types.BMFace] = {}
        del_faces: set[bmesh.types.BMFace] = set()

        for f in bm.faces:
            pts = [f32_pos[v.index] for v in f.verts]
            area_f32, _ = _f32_tri_area_and_alt(f)
            if len(set(pts)) < 3 or area_f32 <= 5e-9:
                del_faces.add(f)
                continue
            tkey = tuple(sorted(pts))
            if tkey in seen_tris:
                del_faces.add(f)
                del_faces.add(seen_tris[tkey])
                continue
            seen_tris[tkey] = f
            for i in range(len(pts)):
                pa, pb = pts[i], pts[(i + 1) % len(pts)]
                ekey = (pa, pb) if pa < pb else (pb, pa)
                edge_faces.setdefault(ekey, []).append(f)

        for flist in edge_faces.values():
            if len(flist) > 2:
                flist_s = sorted(flist, key=lambda ff: ff.calc_area())
                for ff in flist_s[:-2]:
                    del_faces.add(ff)

        if del_faces:
            bmesh.ops.delete(bm, geom=list(del_faces), context="FACES")
            # Re-close any tiny <=8-edge hole opened by removing a non-manifold fin
            bm.edges.ensure_lookup_table()
            bnd2 = [e for e in bm.edges if e.is_boundary]
            if bnd2:
                uv_l = bm.loops.layers.uv.active
                v_uv2: dict[int, tuple[float, float]] = {}
                if uv_l is not None:
                    for e in bnd2:
                        for v in e.verts:
                            if v.index not in v_uv2 and v.link_loops:
                                uvc = v.link_loops[0][uv_l].uv
                                v_uv2[v.index] = (float(uvc.x), float(uvc.y))
                fr2 = bmesh.ops.holes_fill(bm, edges=bnd2, sides=8).get("faces", [])
                if fr2:
                    if uv_l is not None:
                        for ff in fr2:
                            for lp in ff.loops:
                                ruv = v_uv2.get(lp.vert.index)
                                if ruv is not None:
                                    lp[uv_l].uv = ruv
                    bmesh.ops.triangulate(bm, faces=fr2)
            le2 = [e for e in bm.edges if not e.link_faces]
            if le2:
                bmesh.ops.delete(bm, geom=le2, context="EDGES")
            lv2 = [v for v in bm.verts if not v.link_faces]
            if lv2:
                bmesh.ops.delete(bm, geom=lv2, context="VERTS")
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            bm.to_mesh(mesh)
            bm.free()
            continue

        le3 = [e for e in bm.edges if not e.link_faces]
        if le3:
            bmesh.ops.delete(bm, geom=le3, context="EDGES")
        lv3 = [v for v in bm.verts if not v.link_faces]
        if lv3:
            bmesh.ops.delete(bm, geom=lv3, context="VERTS")

        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        _ensure_outward_winding_bmesh(bm)
        for f in bm.faces:
            f.smooth = True
        for e in bm.edges:
            if len(e.link_faces) == 2:
                n0 = e.link_faces[0].normal
                n1 = e.link_faces[1].normal
                e.smooth = (n0.dot(n1) >= -0.42)
            else:
                e.smooth = True
        bm.to_mesh(mesh)
        bm.free()
        break

    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = mesh_obj
    if mesh.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    mesh.update()


def decimate_mesh_object(
    mesh_obj: bpy.types.Object,
    target_tris: int,
    vg_name: str | None,
    regularize_lod0: bool = False,
) -> int:
    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = mesh_obj
    cur_tris = sum(max(0, len(p.vertices) - 2) for p in mesh_obj.data.polygons)
    if cur_tris > target_tris and cur_tris > 100:
        ratio = max(0.05, min(0.98, float(target_tris) / float(cur_tris)))
        mod = mesh_obj.modifiers.new(name="RuntimeDecimate", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        if vg_name and vg_name in mesh_obj.vertex_groups:
            mod.vertex_group = vg_name
            mod.invert_vertex_group = True
            mod.vertex_group_factor = 0.90
        while mesh_obj.modifiers.find(mod.name) > 0:
            bpy.ops.object.modifier_move_up(modifier=mod.name)
        bpy.ops.object.modifier_apply(modifier=mod.name)
    if vg_name and vg_name in mesh_obj.vertex_groups:
        mesh_obj.vertex_groups.remove(mesh_obj.vertex_groups[vg_name])
    clean_manifold_and_normals(mesh_obj, regularize_lod0=regularize_lod0, max_tris=int(round(target_tris * 1.10)))
    return sum(max(0, len(p.vertices) - 2) for p in mesh_obj.data.polygons)


def _classify_lod1_bones(
    mesh_obj: bpy.types.Object,
    arm_obj: bpy.types.Object | None,
    is_humanoid: bool,
) -> tuple[set[int], set[int], set[int], set[int], set[int], dict[str, set[int]]]:
    """Classify vertex groups for LOD1 silhouette protection: (hi_paw, hi_head, hi_muzzle, limb_strong, torso_mid, limb_buckets)."""
    hi_paw: set[int] = set()
    hi_head: set[int] = set()
    hi_muzzle: set[int] = set()
    limb_strong: set[int] = set()
    torso_mid: set[int] = set()
    limb_buckets: dict[str, set[int]] = (
        {"L_hand": set(), "R_hand": set()}
        if is_humanoid
        else {"0_left": set(), "0_right": set(), "1_left": set(), "1_right": set()}
    )

    ancestors: dict[str, list[str]] = {}
    descendants: dict[str, list[str]] = {}
    if arm_obj is not None and arm_obj.type == "ARMATURE":
        for b in arm_obj.data.bones:
            chain: list[str] = []
            cur = b
            while cur is not None:
                chain.append(cur.name.lower())
                cur = cur.parent
            ancestors[b.name] = chain
        for b in arm_obj.data.bones:
            dlist: list[str] = []
            stack = list(b.children)
            while stack:
                cb = stack.pop()
                dlist.append(cb.name.lower())
                stack.extend(cb.children)
            descendants[b.name] = dlist

    for vg in mesh_obj.vertex_groups:
        chain = ancestors.get(vg.name, [vg.name.lower()])
        desc = descendants.get(vg.name, [])
        low_self = vg.name.lower()
        full_chain = " ".join(chain)

        if is_humanoid:
            if any(any(k in nm for k in ("hand", "thumb", "index", "middle", "ring", "pinky")) for nm in chain):
                hi_paw.add(vg.index)
                if "left" in full_chain or "_l" in full_chain or ".l" in full_chain:
                    limb_buckets["L_hand"].add(vg.index)
                elif "right" in full_chain or "_r" in full_chain or ".r" in full_chain:
                    limb_buckets["R_hand"].add(vg.index)
            elif any(any(k in nm for k in ("head", "neck")) for nm in chain):
                hi_head.add(vg.index)
                if "neck" in low_self:
                    torso_mid.add(vg.index)
            elif any(k in low_self for k in ("shoulder", "clavicle", "arm", "forearm")):
                limb_strong.add(vg.index)
            elif any(k in low_self for k in ("hips", "pelvis", "spine", "chest", "upleg", "thigh", "leg", "calf", "foot", "toe")):
                torso_mid.add(vg.index)
        else:
            has_limb_desc = any("limb_" in d for d in desc)
            if any(any(k in nm for k in ("limb_2", "limb_3", "limb_4")) for nm in chain):
                hi_paw.add(vg.index)
                for lk in ("0_left", "0_right", "1_left", "1_right"):
                    if lk in full_chain:
                        limb_buckets[lk].add(vg.index)
            elif any(k in low_self for k in ("limb_0", "limb_1")) or has_limb_desc:
                limb_strong.add(vg.index)
            elif any("tail" in nm for nm in chain):
                torso_mid.add(vg.index)
            elif any(any(k in nm for k in ("head_1", "head_2", "head_3", "head_4")) for nm in chain):
                hi_muzzle.add(vg.index)
                hi_head.add(vg.index)
            elif any("head" in nm for nm in chain):
                if arm_obj is not None and len(arm_obj.data.bones) == 33:
                    torso_mid.add(vg.index)
            else:
                torso_mid.add(vg.index)

    return hi_paw, hi_head, hi_muzzle, limb_strong, torso_mid, limb_buckets


def _find_humanoid_lod1_face_box(
    mesh_obj: bpy.types.Object,
    arm_obj: bpy.types.Object | None,
    hi_head: set[int],
) -> tuple[float, float, float, float, float]:
    """Compute local-space anterior facial box (chin to forehead, front -Y half, central X) on humanoids."""
    if arm_obj is not None and arm_obj.type == "ARMATURE":
        m_b2m = mesh_obj.matrix_world.inverted() @ arm_obj.matrix_world
        head_bone = None
        for b in arm_obj.data.bones:
            low = b.name.lower()
            if low.endswith(":head") or low == "head" or ("head" in low and "top" not in low and "end" not in low):
                head_bone = b
                break
        if head_bone is not None:
            hp = m_b2m @ head_bone.head_local
            return (hp.x, 0.068, hp.y + 0.018, hp.z - 0.038, hp.z + 0.096)

    hcoords = [v.co for v in mesh_obj.data.vertices if sum(g.weight for g in v.groups if g.group in hi_head) >= 0.25]
    if not hcoords:
        return (0.0, 0.07, 0.0, 0.3, 0.5)
    xs = [c.x for c in hcoords]
    ys = [c.y for c in hcoords]
    zs = [c.z for c in hcoords]
    return (
        0.5 * (min(xs) + max(xs)),
        max(0.05, 0.32 * (max(xs) - min(xs))),
        min(ys) + 0.52 * (max(ys) - min(ys)),
        min(zs),
        min(zs) + 0.62 * (max(zs) - min(zs)),
    )


def _mesh_bbox_diag(bm: bmesh.types.BMesh) -> float:
    if not bm.verts:
        return 1.0
    xs = [v.co.x for v in bm.verts]
    ys = [v.co.y for v in bm.verts]
    zs = [v.co.z for v in bm.verts]
    return max(1e-3, ((max(xs) - min(xs)) ** 2 + (max(ys) - min(ys)) ** 2 + (max(zs) - min(zs)) ** 2) ** 0.5)


def _cap_simple_boundary_loops_manifold(
    bm: bmesh.types.BMesh,
    max_sides: int = 160,
    max_diag_ratio: float = 0.75,
) -> int:
    """Cap simple closed boundary loops via a fresh centroid vertex so interior chord collisions never occur."""
    bm.verts.ensure_lookup_table()
    bm.edges.ensure_lookup_table()
    bm.faces.ensure_lookup_table()

    bnd_edges = [e for e in bm.edges if e.is_boundary]
    if not bnd_edges:
        return 0

    max_diag = max_diag_ratio * _mesh_bbox_diag(bm)
    uv_layer = bm.loops.layers.uv.active
    dlayer = bm.verts.layers.deform.active

    vert_bnds: dict[bmesh.types.BMVert, list[bmesh.types.BMEdge]] = {}
    for e in bnd_edges:
        for v in e.verts:
            vert_bnds.setdefault(v, []).append(e)

    visited_e: set[bmesh.types.BMEdge] = set()
    capped = 0

    for start_e in bnd_edges:
        if start_e in visited_e or not start_e.is_valid:
            continue
        comp_e: list[bmesh.types.BMEdge] = []
        q: deque[bmesh.types.BMEdge] = deque([start_e])
        visited_e.add(start_e)
        is_simple = True
        comp_v: set[bmesh.types.BMVert] = set()
        while q:
            ce = q.popleft()
            comp_e.append(ce)
            for v in ce.verts:
                comp_v.add(v)
                adj = vert_bnds.get(v, [])
                if len(adj) != 2:
                    is_simple = False
                for ne in adj:
                    if ne not in visited_e:
                        visited_e.add(ne)
                        q.append(ne)

        if not is_simple or len(comp_e) < 3 or len(comp_e) > max_sides:
            continue

        pts = [v.co for v in comp_v]
        dx = max(p.x for p in pts) - min(p.x for p in pts)
        dy = max(p.y for p in pts) - min(p.y for p in pts)
        dz = max(p.z for p in pts) - min(p.z for p in pts)
        diag = (dx * dx + dy * dy + dz * dz) ** 0.5
        if diag > max_diag:
            continue

        directed = []
        for ce in comp_e:
            if len(ce.link_loops) != 1:
                is_simple = False
                break
            lp = ce.link_loops[0]
            u_v = lp.link_loop_next.vert
            w_v = lp.vert
            uv_u = lp.link_loop_next[uv_layer].uv.copy() if uv_layer is not None else None
            uv_w = lp[uv_layer].uv.copy() if uv_layer is not None else None
            directed.append((u_v, w_v, uv_u, uv_w))
        if not is_simple:
            continue

        centroid = sum((v.co for v in comp_v), Vector((0.0, 0.0, 0.0))) / float(len(comp_v))

        vc = bm.verts.new(centroid)
        if dlayer is not None:
            w_acc: dict[int, float] = {}
            for v in comp_v:
                dv = v[dlayer]
                for gi, gw in dv.items():
                    w_acc[gi] = w_acc.get(gi, 0.0) + float(gw)
            tot_w = sum(w_acc.values())
            if tot_w > 1e-6:
                top4 = sorted(w_acc.items(), key=lambda kv: kv[1], reverse=True)[:4]
                s4 = sum(val for _, val in top4)
                dvc = vc[dlayer]
                for gi, val in top4:
                    dvc[gi] = val / s4

        avg_uv = None
        if uv_layer is not None:
            uvs = [uv_u for _, _, uv_u, _ in directed if uv_u is not None]
            if uvs:
                avg_uv = sum(uvs, Vector((0.0, 0.0))) / float(len(uvs))

        created_any = False
        for u_v, w_v, uv_u, uv_w in directed:
            try:
                nf = bm.faces.new((u_v, w_v, vc))
                created_any = True
                if uv_layer is not None and avg_uv is not None:
                    for lp in nf.loops:
                        if lp.vert == u_v and uv_u is not None:
                            lp[uv_layer].uv = uv_u
                        elif lp.vert == w_v and uv_w is not None:
                            lp[uv_layer].uv = uv_w
                        else:
                            lp[uv_layer].uv = avg_uv
            except ValueError:
                pass
        if created_any:
            capped += 1
        else:
            bm.verts.remove(vc)
    return capped


def _sanitize_lod1_bmesh_closed(mesh_obj: bpy.types.Object, require_zero_bnd: bool) -> None:
    """Guarantee unfilt_nm == 0, filt_nm == 0, deg_f32 == 0, zero normal foldovers, and closed boundaries on LOD1."""
    mesh = mesh_obj.data
    diag_ratio = 0.85 if require_zero_bnd else 0.20

    for _it in range(36):
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bm.verts.ensure_lookup_table()
        bm.edges.ensure_lookup_table()
        bm.faces.ensure_lookup_table()

        bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1.5e-6)
        nt = [f for f in bm.faces if len(f.verts) > 3]
        if nt:
            _triangulate_avoiding_collinear(bm, nt)

        bm.verts.ensure_lookup_table()
        bm.edges.ensure_lookup_table()
        bm.faces.ensure_lookup_table()

        dissolve_batch: list[bmesh.types.BMEdge] = []
        used_faces: set[int] = set()
        for f in list(bm.faces):
            if not f.is_valid or f.index in used_faces:
                continue
            area_f32, alt_f32 = _f32_tri_area_and_alt(f)
            if area_f32 <= 5e-9 or alt_f32 <= 2.0e-6:
                long_e = max(f.edges, key=lambda e: e.calc_length())
                if len(long_e.link_faces) == 2 and all(lf.index not in used_faces for lf in long_e.link_faces):
                    dissolve_batch.append(long_e)
                    for lf in long_e.link_faces:
                        used_faces.add(lf.index)
        if dissolve_batch and _it < 8:
            bmesh.ops.dissolve_edges(bm, edges=dissolve_batch, use_verts=False)
            nt2 = [f for f in bm.faces if len(f.verts) > 3]
            if nt2:
                _triangulate_avoiding_collinear(bm, nt2)
            bm.to_mesh(mesh)
            bm.free()
            continue

        f32_pos = {
            v.index: (float(np.float32(v.co.x)), float(np.float32(v.co.y)), float(np.float32(v.co.z)))
            for v in bm.verts
        }
        edge_faces: dict[tuple[tuple[float, float, float], tuple[float, float, float]], list[bmesh.types.BMFace]] = {}
        seen_tris: dict[tuple[tuple[float, float, float], ...], bmesh.types.BMFace] = {}
        del_faces: set[bmesh.types.BMFace] = set()

        for f in bm.faces:
            pts = [f32_pos[v.index] for v in f.verts]
            area_f32, _ = _f32_tri_area_and_alt(f)
            if len(set(pts)) < 3 or area_f32 <= 5e-9:
                del_faces.add(f)
                continue
            tkey = tuple(sorted(pts))
            if tkey in seen_tris:
                del_faces.add(f)
                del_faces.add(seen_tris[tkey])
                continue
            seen_tris[tkey] = f
            for i in range(len(pts)):
                pa, pb = pts[i], pts[(i + 1) % len(pts)]
                ekey = (pa, pb) if pa < pb else (pb, pa)
                edge_faces.setdefault(ekey, []).append(f)

        for flist in edge_faces.values():
            if len(flist) > 2:
                flist_s = sorted(flist, key=lambda ff: ff.calc_area())
                for ff in flist_s[:-2]:
                    del_faces.add(ff)

        if not del_faces and _it < 28:
            bnd_deg: dict[bmesh.types.BMVert, int] = {}
            for e in bm.edges:
                if e.is_boundary:
                    for v in e.verts:
                        bnd_deg[v] = bnd_deg.get(v, 0) + 1
            bowties = [v for v, d in bnd_deg.items() if d > 2]
            if bowties:
                for bv in bowties:
                    lfs = sorted(list(bv.link_faces), key=lambda ff: ff.calc_area())
                    if lfs:
                        del_faces.add(lfs[0])

        if del_faces:
            bmesh.ops.delete(bm, geom=list(del_faces), context="FACES")
            _cap_simple_boundary_loops_manifold(bm, max_sides=200 if require_zero_bnd else 32, max_diag_ratio=diag_ratio)
            le = [e for e in bm.edges if not e.link_faces]
            if le:
                bmesh.ops.delete(bm, geom=le, context="EDGES")
            lv = [v for v in bm.verts if not v.link_faces]
            if lv:
                bmesh.ops.delete(bm, geom=lv, context="VERTS")
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            bm.to_mesh(mesh)
            bm.free()
            continue

        capped_now = _cap_simple_boundary_loops_manifold(
            bm,
            max_sides=240 if require_zero_bnd else 24,
            max_diag_ratio=diag_ratio,
        )
        if capped_now > 0 and _it < 32:
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            bm.to_mesh(mesh)
            bm.free()
            continue

        le3 = [e for e in bm.edges if not e.link_faces]
        if le3:
            bmesh.ops.delete(bm, geom=le3, context="EDGES")
        lv3 = [v for v in bm.verts if not v.link_faces]
        if lv3:
            bmesh.ops.delete(bm, geom=lv3, context="VERTS")

        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        _ensure_outward_winding_bmesh(bm)
        for f in bm.faces:
            f.smooth = True
        for e in bm.edges:
            if len(e.link_faces) == 2:
                n0 = e.link_faces[0].normal
                n1 = e.link_faces[1].normal
                e.smooth = (n0.dot(n1) >= -0.05)
            else:
                e.smooth = True
        bm.to_mesh(mesh)
        bm.free()
        break

    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = mesh_obj
    if mesh.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    mesh.update()


def _pre_relieve_lod1_micro_tunnels(
    mesh_obj: bpy.types.Object,
    arm_obj: bpy.types.Object | None,
    is_humanoid: bool,
    src_was_closed: bool,
) -> None:
    """Break high-genus connected micro-tunnels on lod1_obj while protecting hands, paws, ankles, and anterior face."""
    mesh = mesh_obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    chi = len(bm.verts) - len(bm.edges) + len(bm.faces)
    bm.free()
    if chi >= -180:
        return

    protected_vidx: set[int] = set()
    hi_paw_set: set[int] = set()
    if mesh_obj.vertex_groups and arm_obj is not None:
        hi_paw, hi_head, hi_muzzle, limb_strong, _, _ = _classify_lod1_bones(mesh_obj, arm_obj, is_humanoid)
        hi_paw_set = hi_paw
        zs_all = [v.co.z for v in mesh.vertices]
        z_min = min(zs_all) if zs_all else 0.0
        z_span = max(max(zs_all) - z_min, 1e-4) if zs_all else 1.0
        face_box = _find_humanoid_lod1_face_box(mesh_obj, arm_obj, hi_head) if is_humanoid else None

        for v in mesh.vertices:
            w_paw = sum(g.weight for g in v.groups if g.group in hi_paw)
            if w_paw >= 0.08:
                protected_vidx.add(v.index)
                continue
            if is_humanoid:
                w_hd = sum(g.weight for g in v.groups if g.group in hi_head)
                if w_hd >= 0.20 and face_box is not None:
                    fx, fxh, fymax, fzmin, fzmax = face_box
                    if abs(v.co.x - fx) <= fxh and v.co.y <= fymax and fzmin <= v.co.z <= fzmax:
                        protected_vidx.add(v.index)
            else:
                w_muz = sum(g.weight for g in v.groups if g.group in hi_muzzle)
                w_limb = sum(g.weight for g in v.groups if g.group in limb_strong)
                if w_muz >= 0.35:
                    protected_vidx.add(v.index)
                elif (w_paw + w_limb) >= 0.15 and (v.co.z <= z_min + 0.30 * z_span):
                    protected_vidx.add(v.index)

    bm_diag_chk = bmesh.new()
    bm_diag_chk.from_mesh(mesh)
    b_diag = _mesh_bbox_diag(bm_diag_chk)
    bm_diag_chk.free()
    # Scale weld distance relative to mesh bounding-box diagonal while capping at 8.5mm so large buildings never over-weld!
    weld_dist = min(0.0085, max(0.0055, b_diag * (0.0078 if chi < -1000 else 0.0062)))

    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()
    weld_verts = [v for v in bm.verts if v.index not in protected_vidx]
    if weld_verts:
        bmesh.ops.remove_doubles(bm, verts=weld_verts, dist=weld_dist)
    nt = [f for f in bm.faces if len(f.verts) > 3]
    if nt:
        _triangulate_avoiding_collinear(bm, nt)

    bm.faces.ensure_lookup_table()
    vis: set[int] = set()
    comps: list[list[bmesh.types.BMFace]] = []
    for f in bm.faces:
        if f.index in vis:
            continue
        q: deque[bmesh.types.BMFace] = deque([f])
        vis.add(f.index)
        comp: list[bmesh.types.BMFace] = []
        while q:
            cf = q.popleft()
            comp.append(cf)
            for e in cf.edges:
                for nf in e.link_faces:
                    if nf.index not in vis:
                        vis.add(nf.index)
                        q.append(nf)
        comps.append(comp)
    if len(comps) > 1:
        comps.sort(key=len, reverse=True)
        dlay = bm.verts.layers.deform.active
        del_c: list[bmesh.types.BMFace] = []
        min_c = 12 if arm_obj is None else 220
        for c in comps[1:]:
            if len(c) < min_c:
                has_paw = False
                if dlay is not None and hi_paw_set:
                    for cf in c:
                        for v in cf.verts:
                            dv = v[dlay]
                            if sum(dv[gi] for gi in hi_paw_set if gi in dv) >= 0.15:
                                has_paw = True
                                break
                        if has_paw:
                            break
                if not has_paw:
                    del_c.extend(c)
        if del_c:
            bmesh.ops.delete(bm, geom=del_c, context="FACES")

    bm.to_mesh(mesh)
    bm.free()

    _sanitize_lod1_bmesh_closed(mesh_obj, require_zero_bnd=src_was_closed)


def _build_lod1_protect_vgroup(
    mesh_obj: bpy.types.Object,
    arm_obj: bpy.types.Object | None,
    is_humanoid: bool,
) -> str | None:
    """Create __Lod1Protect__ vgroup protecting hands/paws, anterior face/muzzle, arms/legs, and torso baseline."""
    if not mesh_obj.vertex_groups or arm_obj is None:
        return None
    vg_name = "__Lod1Protect__"
    if vg_name in mesh_obj.vertex_groups:
        mesh_obj.vertex_groups.remove(mesh_obj.vertex_groups[vg_name])

    hi_paw, hi_head, hi_muzzle, limb_strong, torso_mid, limb_buckets = _classify_lod1_bones(mesh_obj, arm_obj, is_humanoid)
    face_box = _find_humanoid_lod1_face_box(mesh_obj, arm_obj, hi_head) if is_humanoid else None
    is_turtle = len(arm_obj.data.bones) == 33

    mesh = mesh_obj.data
    limb_vert_w = {lk: np.zeros(len(mesh.vertices), dtype=np.float32) for lk in limb_buckets}
    for v in mesh.vertices:
        for g in v.groups:
            for lk, lset in limb_buckets.items():
                if g.group in lset:
                    limb_vert_w[lk][v.index] += g.weight
    limb_tri_counts: dict[str, int] = {}
    for lk, vw in limb_vert_w.items():
        cnt = 0
        for p in mesh.polygons:
            if len(p.vertices) >= 3 and sum(float(vw[vi]) for vi in p.vertices) / len(p.vertices) >= 0.25:
                cnt += 1
        limb_tri_counts[lk] = cnt

    limb_cap: dict[str, float] = {}
    for lk, cnt in limb_tri_counts.items():
        if is_turtle:
            limb_cap[lk] = 0.72
        elif cnt <= 280:
            limb_cap[lk] = 1.0
        elif cnt <= 340:
            limb_cap[lk] = 0.996
        elif cnt <= 600:
            limb_cap[lk] = 0.992
        else:
            limb_cap[lk] = 0.978

    pvg = mesh_obj.vertex_groups.new(name=vg_name)
    for v in mesh.vertices:
        w_head = 0.0
        w_muz = 0.0
        w_limb = 0.0
        w_torso = 0.0
        best_paw_val = 0.0
        for lk, vw in limb_vert_w.items():
            lw = float(vw[v.index])
            if lw > 0.0:
                eff = 1.0 if (limb_cap[lk] >= 1.0 and lw >= 0.22) else min(1.0, lw)
                best_paw_val = max(best_paw_val, limb_cap[lk] * eff)

        for g in v.groups:
            gi = g.group
            gw = g.weight
            if gi in hi_head:
                w_head += gw
            if gi in hi_muzzle:
                w_muz += gw
            if gi in limb_strong:
                w_limb += gw
            if gi in torso_mid:
                w_torso += gw

        if is_humanoid:
            in_face = False
            if w_head > 0.05 and face_box is not None:
                fx, fxh, fymax, fzmin, fzmax = face_box
                in_face = (abs(v.co.x - fx) <= fxh) and (v.co.y <= fymax) and (fzmin <= v.co.z <= fzmax)
            head_f = 0.95 if in_face else 0.0
            val = min(
                1.0,
                max(
                    best_paw_val,
                    head_f * min(1.0, w_head),
                    0.50 * min(1.0, w_limb),
                    0.40 * min(1.0, w_torso),
                ),
            )
        else:
            muz_cap = 0.72 if is_turtle else 0.90
            val = min(
                1.0,
                max(
                    best_paw_val,
                    muz_cap * min(1.0, w_muz),
                    0.54 * min(1.0, w_limb),
                    0.40 * min(1.0, w_torso),
                ),
            )
        pvg.add([v.index], val, "REPLACE")
    return vg_name


def _regularize_lod1_top_facets(mesh_obj: bpy.types.Object, max_top200: float = 0.42, max_tris: int = 0) -> None:
    """Subdivide oversized facets on >=1500-tri LOD1 meshes ONLY within the face-count budget ceiling."""
    mesh = mesh_obj.data
    if len(mesh.polygons) < 1500 or (max_tris > 0 and max_tris < 2000):
        return
    for _it in range(4):
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bm.faces.ensure_lookup_table()
        if len(bm.faces) < 1500:
            bm.free()
            return
        if max_tris > 0 and len(bm.faces) >= int(max_tris * 0.96):
            bm.free()
            return
        areas = np.array([f.calc_area() for f in bm.faces], dtype=np.float64)
        tot = float(max(areas.sum(), 1e-12))
        s_a = np.sort(areas)
        top200 = float(s_a[-200:].sum() / tot)
        if top200 <= max_top200:
            bm.free()
            return
        headroom = max(0, (int(max_tris) - len(bm.faces)) // 10) if max_tris > 0 else 48
        k_top = min(headroom, min(36, max(8, len(s_a) // 65)))
        if k_top < 6:
            bm.free()
            return
        thresh = float(s_a[-k_top])
        big_edges: set[bmesh.types.BMEdge] = set()
        for idx_f, f in enumerate(bm.faces):
            if areas[idx_f] >= thresh:
                for e in f.edges:
                    big_edges.add(e)
        if not big_edges:
            bm.free()
            return
        bmesh.ops.subdivide_edges(bm, edges=list(big_edges), cuts=1, use_grid_fill=True)
        nt = [f for f in bm.faces if len(f.verts) > 3]
        if nt:
            _triangulate_avoiding_collinear(bm, nt)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(mesh)
        bm.free()


def _post_transform_lod1_static(mesh_obj: bpy.types.Object, max_tris: int = 0) -> None:
    src_closed = bool(mesh_obj.get("__lod1_src_closed__", True))
    if "__lod1_src_closed__" in mesh_obj:
        del mesh_obj["__lod1_src_closed__"]
    _regularize_lod1_top_facets(mesh_obj, max_top200=0.42, max_tris=max_tris)
    _sanitize_lod1_bmesh_closed(mesh_obj, require_zero_bnd=src_closed)


def duplicate_mesh_for_lod1(
    src_obj: bpy.types.Object,
    arm_obj: bpy.types.Object | None,
    lod0_name: str,
    lod1_name: str,
    lod1_tris: int,
    is_humanoid: bool,
) -> tuple[int, int]:
    src_obj.name = lod0_name
    src_obj.data.name = lod0_name + "_Mesh"

    bm_chk = bmesh.new()
    bm_chk.from_mesh(src_obj.data)
    src_bnd = sum(1 for e in bm_chk.edges if e.is_boundary)
    bm_chk.free()
    src_was_closed = (src_bnd == 0)

    lod1_obj = src_obj.copy()
    lod1_obj.data = src_obj.data.copy()
    lod1_obj.name = lod1_name
    lod1_obj.data.name = lod1_name + "_Mesh"
    for col in src_obj.users_collection:
        col.objects.link(lod1_obj)
    lod1_obj.parent = src_obj.parent
    lod1_obj.matrix_parent_inverse = src_obj.matrix_parent_inverse.copy()
    lod1_obj.matrix_local = src_obj.matrix_local.copy()
    if arm_obj is None:
        lod1_obj["__lod1_src_closed__"] = bool(src_was_closed)

    _pre_relieve_lod1_micro_tunnels(lod1_obj, arm_obj, is_humanoid, src_was_closed=src_was_closed)
    vg1 = _build_lod1_protect_vgroup(lod1_obj, arm_obj, is_humanoid)

    dec_target = int(round(lod1_tris * 0.90)) if lod1_tris >= 2400 else lod1_tris

    bpy.ops.object.select_all(action="DESELECT")
    lod1_obj.select_set(True)
    bpy.context.view_layer.objects.active = lod1_obj
    cur_tris = sum(max(0, len(p.vertices) - 2) for p in lod1_obj.data.polygons)
    if cur_tris > dec_target and cur_tris > 100:
        ratio = max(0.05, min(0.98, float(dec_target) / float(cur_tris)))
        mod = lod1_obj.modifiers.new(name="RuntimeDecimate", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        if vg1 and vg1 in lod1_obj.vertex_groups:
            mod.vertex_group = vg1
            mod.invert_vertex_group = True
            mod.vertex_group_factor = 1.0
        while lod1_obj.modifiers.find(mod.name) > 0:
            bpy.ops.object.modifier_move_up(modifier=mod.name)
        bpy.ops.object.modifier_apply(modifier=mod.name)

    cur_tris = sum(max(0, len(p.vertices) - 2) for p in lod1_obj.data.polygons)
    if cur_tris > int(round(lod1_tris * 1.04)) and cur_tris > 120:
        paw_vg_name: str | None = None
        if lod1_obj.vertex_groups and arm_obj is not None:
            hi_paw_b, _, _, _, _, _ = _classify_lod1_bones(lod1_obj, arm_obj, is_humanoid)
            if hi_paw_b:
                paw_vg_name = "__lod1_paw_only_tmp__"
                if paw_vg_name in lod1_obj.vertex_groups:
                    lod1_obj.vertex_groups.remove(lod1_obj.vertex_groups[paw_vg_name])
                pvg2 = lod1_obj.vertex_groups.new(name=paw_vg_name)
                for v in lod1_obj.data.vertices:
                    wp = sum(g.weight for g in v.groups if g.group in hi_paw_b)
                    if wp >= 0.08:
                        pvg2.add([v.index], 1.0, "REPLACE")
        ratio2 = max(0.15, min(0.95, float(lod1_tris * 0.72) / float(cur_tris)))
        mod2 = lod1_obj.modifiers.new(name="RuntimeDecimateBudget", type="DECIMATE")
        mod2.decimate_type = "COLLAPSE"
        mod2.ratio = ratio2
        mod2.use_collapse_triangulate = True
        if paw_vg_name and paw_vg_name in lod1_obj.vertex_groups:
            mod2.vertex_group = paw_vg_name
            mod2.invert_vertex_group = True
            mod2.vertex_group_factor = 0.55
        while lod1_obj.modifiers.find(mod2.name) > 0:
            bpy.ops.object.modifier_move_up(modifier=mod2.name)
        bpy.ops.object.modifier_apply(modifier=mod2.name)
        if paw_vg_name and paw_vg_name in lod1_obj.vertex_groups:
            lod1_obj.vertex_groups.remove(lod1_obj.vertex_groups[paw_vg_name])

    if vg1 and vg1 in lod1_obj.vertex_groups:
        lod1_obj.vertex_groups.remove(lod1_obj.vertex_groups[vg1])

    prune_pre_decimate_micro_shells(lod1_obj, arm_obj, is_humanoid)
    _regularize_lod1_top_facets(lod1_obj, max_top200=0.42, max_tris=int(round(lod1_tris * 1.10)))
    _sanitize_lod1_bmesh_closed(lod1_obj, require_zero_bnd=src_was_closed)

    t1 = sum(max(0, len(p.vertices) - 2) for p in lod1_obj.data.polygons)
    t0 = sum(max(0, len(p.vertices) - 2) for p in src_obj.data.polygons)
    return t0, t1


def compute_quadruped_blender_z_rot(arm_obj: bpy.types.Object) -> float:
    """In Blender space (Z-up, where -Y_blender exports to +Z_gltf), rotate around +Z_blender so forward maps to (0, -1, 0)."""
    bones = arm_obj.data.bones
    front_pts: list[Vector] = []
    hind_pts: list[Vector] = []
    for b in bones:
        w_head = arm_obj.matrix_world @ b.head_local
        nm = b.name
        if "0_Left_Limb_0" in nm or "0_Right_Limb_0" in nm:
            front_pts.append(w_head)
        elif "1_Left_Limb_0" in nm or "1_Right_Limb_0" in nm:
            hind_pts.append(w_head)
    if not (front_pts and hind_pts):
        return 0.0
    f_mid = sum(front_pts, Vector((0.0, 0.0, 0.0))) / float(len(front_pts))
    h_mid = sum(hind_pts, Vector((0.0, 0.0, 0.0))) / float(len(hind_pts))
    vx = f_mid.x - h_mid.x
    vy = f_mid.y - h_mid.y
    if vx * vx + vy * vy < 1e-8:
        return 0.0
    # Current angle in Blender XY plane: (vx, vy) = r * (cos a, sin a).
    # Target direction for +Z_gltf is -Y_blender = (0, -1), angle = -pi/2.
    cur_ang = math.atan2(vy, vx)
    tgt_ang = -math.pi * 0.5
    return tgt_ang - cur_ang


def apply_gltf_matrix_to_static_meshes(mesh_objs: list[bpy.types.Object], gltf_mat_rows: list[list[float]]) -> None:
    """Apply a 4x4 transform defined in glTF Y-up coordinates directly to static mesh vertices in Blender Z-up space."""
    # Coordinate change: p_gltf = C * p_blender, where x_g = x_b, y_g = z_b, z_g = -y_b
    c_b2g = Matrix((
        (1.0, 0.0, 0.0, 0.0),
        (0.0, 0.0, 1.0, 0.0),
        (0.0, -1.0, 0.0, 0.0),
        (0.0, 0.0, 0.0, 1.0),
    ))
    c_g2b = c_b2g.inverted()
    m_gltf = Matrix([tuple(r) for r in gltf_mat_rows])

    for obj in mesh_objs:
        # Bake existing object world matrix into vertices first so object sits at identity
        wmat = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world = Matrix.Identity(4)
        full_b = c_g2b @ m_gltf @ c_b2g @ wmat
        obj.data.transform(full_b)
        obj.data.update()


def process_entry(entry: dict) -> dict:
    reset_scene()
    src_glb = entry["src_glb"]
    dst_glb = entry["dst_glb"]
    kind = entry["kind"]
    slug = entry["slug"]
    tex_dim = int(entry["tex_dim"])
    lod0_tris = int(entry["lod0_tris"])
    lod1_tris = int(entry.get("lod1_tris", 0))

    bpy.ops.import_scene.gltf(filepath=src_glb, merge_vertices=True)
    resize_all_images(tex_dim)

    mesh_objs = [o for o in bpy.data.objects if o.type == "MESH"]
    arm_objs = [o for o in bpy.data.objects if o.type == "ARMATURE"]

    if kind in ("humanoid", "quadruped"):
        is_hum = (kind == "humanoid")
        arm = arm_objs[0]
        main_mesh = max(mesh_objs, key=lambda o: len(o.data.polygons))
        for extra in mesh_objs:
            if extra != main_mesh:
                bpy.data.objects.remove(extra, do_unlink=True)

        prune_pre_decimate_micro_shells(main_mesh, arm, is_hum)
        vg0 = build_balanced_lod_vgroup(main_mesh, arm, is_hum)
        decimate_mesh_object(main_mesh, lod0_tris, vg0, regularize_lod0=False)
        prefix = "".join(part.capitalize() for part in slug.split("_"))
        t0, t1 = duplicate_mesh_for_lod1(
            main_mesh,
            arm,
            f"{prefix}_LOD0",
            f"{prefix}_LOD1",
            lod1_tris,
            is_hum,
        )
        clean_manifold_and_normals(main_mesh, regularize_lod0=True, max_tris=int(round(lod0_tris * 1.10)))
        t0 = sum(max(0, len(p.vertices) - 2) for p in main_mesh.data.polygons)

        # Measure raw standing height in Blender Z-up space
        zs = [(arm.matrix_world @ main_mesh.matrix_local @ v.co).z for v in main_mesh.data.vertices]
        raw_h = max(0.05, max(zs) - min(zs))
        raw_min_z = min(zs)

        if is_hum:
            scale_f = float(entry["target_height_m"]) / raw_h
            z_rot = 0.0
        else:
            scale_f = float(entry["scale_mult"])
            z_rot = compute_quadruped_blender_z_rot(arm)

        # Wrap Armature inside <Prefix>_Meters parent Empty so 100% of skeletal animation tracks stay invariant!
        wrapper = bpy.data.objects.new(f"{prefix}_Meters", None)
        bpy.context.scene.collection.objects.link(wrapper)
        old_arm_w = arm.matrix_world.copy()
        arm.parent = wrapper
        arm.matrix_parent_inverse = Matrix.Identity(4)
        arm.matrix_local = old_arm_w

        wrapper.scale = (scale_f, scale_f, scale_f)
        wrapper.rotation_mode = "XYZ"
        wrapper.rotation_euler = (0.0, 0.0, z_rot)
        # Ensure min Z >= 0.002m in meters
        ground_lift = max(0.0, 0.002 - raw_min_z * scale_f)
        wrapper.location = (0.0, 0.0, ground_lift)
        bpy.context.view_layer.update()

    else:
        # Static weapon, dorsal prop, monument, or landmark building:
        # Preserve world transforms before removing parent empties
        bpy.context.view_layer.update()
        saved_wmats = {o.name: o.matrix_world.copy() for o in bpy.data.objects if o.type == "MESH"}
        for o in list(bpy.data.objects):
            if o.type == "MESH":
                o.parent = None
                o.matrix_world = saved_wmats[o.name]
        for o in list(bpy.data.objects):
            if o.type != "MESH":
                bpy.data.objects.remove(o, do_unlink=True)
        bpy.context.view_layer.update()

        mesh_objs = [o for o in bpy.data.objects if o.type == "MESH"]
        if len(mesh_objs) > 1:
            bpy.ops.object.select_all(action="DESELECT")
            for o in mesh_objs:
                o.select_set(True)
            bpy.context.view_layer.objects.active = mesh_objs[0]
            bpy.ops.object.join()
            mesh_objs = [bpy.context.view_layer.objects.active]

        main_mesh = mesh_objs[0]
        prune_pre_decimate_micro_shells(main_mesh, None, False)
        # Decimate at native [-1, 1] scale BEFORE applying gltf_matrix downscaling
        decimate_mesh_object(main_mesh, lod0_tris, None, regularize_lod0=False)
        prefix = "".join(part.capitalize() for part in slug.split("_"))
        if lod1_tris > 0:
            t0, t1 = duplicate_mesh_for_lod1(
                main_mesh,
                None,
                f"{prefix}_LOD0",
                f"{prefix}_LOD1",
                lod1_tris,
                False,
            )
        else:
            main_mesh.name = f"{prefix}_LOD0"
            main_mesh.data.name = f"{prefix}_LOD0_Mesh"
            t0 = sum(max(0, len(p.vertices) - 2) for p in main_mesh.data.polygons)
            t1 = 0

        bpy.context.view_layer.update()
        static_lods = [o for o in bpy.data.objects if o.type == "MESH"]
        apply_gltf_matrix_to_static_meshes(static_lods, entry["gltf_matrix"])

        if entry.get("ground_y_zero", False):
            # In Blender Z-up, ground is Z = 0.0; shift LOD0 & LOD1 identically using LOD0 base
            lod0_static = next(o for o in static_lods if o.name.endswith("_LOD0"))
            min_z = min(v.co.z for v in lod0_static.data.vertices)
            if abs(min_z) > 1e-5:
                shift = Matrix.Translation((0.0, 0.0, -min_z))
                for so in static_lods:
                    so.data.transform(shift)
                    so.data.update()
        for so in static_lods:
            if so.name.endswith("_LOD1"):
                _post_transform_lod1_static(so, max_tris=int(round(lod1_tris * 1.10)) if lod1_tris > 0 else 0)
            else:
                clean_manifold_and_normals(
                    so,
                    regularize_lod0=so.name.endswith("_LOD0"),
                    max_tris=int(round(lod0_tris * 1.10)),
                )
        lod0_s = next(o for o in static_lods if o.name.endswith("_LOD0"))
        t0 = sum(max(0, len(p.vertices) - 2) for p in lod0_s.data.polygons)
        lod1_list = [o for o in static_lods if o.name.endswith("_LOD1")]
        if lod1_list:
            t1 = sum(max(0, len(p.vertices) - 2) for p in lod1_list[0].data.polygons)

    os.makedirs(os.path.dirname(dst_glb), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=dst_glb,
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_tangents=False,
        export_materials="EXPORT",
        export_image_format="WEBP",
        export_image_quality=86,
        export_skins=True,
        export_all_influences=False,
        export_morph=False,
        export_animations=(kind in ("humanoid", "quadruped")),
        export_force_sampling=False,
        export_optimize_animation_size=True,
        export_optimize_animation_keep_anim_armature=True,
        export_optimize_animation_keep_anim_object=False,
    )

    # Measure final glTF bounds in Blender (x_g = x_b, y_g = z_b, z_g = -y_b)
    bpy.context.view_layer.update()
    lod0_obj = next(o for o in bpy.data.objects if o.type == "MESH" and o.name.endswith("_LOD0"))
    pts_g = []
    wm = lod0_obj.matrix_world
    for v in lod0_obj.data.vertices:
        wb = wm @ v.co
        pts_g.append((wb.x, wb.z, -wb.y))
    xs = [p[0] for p in pts_g]
    ys = [p[1] for p in pts_g]
    zs = [p[2] for p in pts_g]
    return {
        "slug": slug,
        "lod0_tris": t0,
        "lod1_tris": t1,
        "gltf_min": [round(min(xs), 4), round(min(ys), 4), round(min(zs), 4)],
        "gltf_max": [round(max(xs), 4), round(max(ys), 4), round(max(zs), 4)],
        "gltf_size": [round(max(xs) - min(xs), 4), round(max(ys) - min(ys), 4), round(max(zs) - min(zs), 4)],
    }


def main() -> None:
    argv = sys.argv
    if "--" not in argv:
        raise SystemExit("Missing '--' separator for worker arguments")
    user_args = argv[argv.index("--") + 1 :]
    spec_path = ""
    out_path = ""
    for i, a in enumerate(user_args):
        if a == "--spec-json" and i + 1 < len(user_args):
            spec_path = user_args[i + 1]
        elif a == "--report-json" and i + 1 < len(user_args):
            out_path = user_args[i + 1]
    entries = json.loads(open(spec_path, "r", encoding="utf-8").read())
    results = [process_entry(e) for e in entries]
    if out_path:
        with open(out_path, "w", encoding="utf-8") as fh:
            json.dump(results, fh, indent=2)


if __name__ == "__main__":
    main()
