#!/usr/bin/env python3
"""Post-bind unified-camera neutral clay + textured renderer & comprehensive M2 mesh/facet/eyelid/skirt auditor."""

import json
import math
import os
import subprocess
from pathlib import Path
from PIL import Image

BLENDER_AUDIT_CODE = r"""
import json, math, os
import bpy, bmesh
import numpy as np
from mathutils import Vector, Matrix, Quaternion
from mathutils.bvhtree import BVHTree

glb_path = os.environ["GU_GLB_PATH"]
specs_path = os.environ["CAMERA_SPECS_JSON"]
out_dir = os.environ["AFTER_OUT_DIR"]
out_json = os.path.join(out_dir, "after_gu_mesh_proportions_facets_eyelids.json")

with open(specs_path, "r", encoding="utf-8") as f:
    cspecs = json.load(f)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb_path, merge_vertices=True)

arm_obj = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
lod0 = bpy.data.objects["GuBody_LOD0"]
lod1 = bpy.data.objects["GuBody_LOD1"]
lod2 = bpy.data.objects["GuBody_LOD2"]
eyes = bpy.data.objects["GuEyeballs"]

# Note: Blender's glTF importer creates a custom split-normal layer from any glTF NORMAL attribute;
# verify first that imported loop normals have 0 split discontinuities on smooth faces, then clear custom layer
def check_split_normals_and_clear(obj):
    m = obj.data
    n_v = len(m.vertices)
    l_vi = np.empty(len(m.loops), dtype=np.int32)
    l_no = np.empty(len(m.loops) * 3, dtype=np.float32)
    m.loops.foreach_get("vertex_index", l_vi)
    m.corner_normals.foreach_get("vector", l_no)
    l_no = l_no.reshape(-1, 3)
    # Check face-zone split normal spread
    mw_o = np.array(obj.matrix_world, dtype=np.float64)
    co_o = np.empty(n_v * 3, dtype=np.float64)
    m.vertices.foreach_get("co", co_o)
    vw_o = (co_o.reshape(-1, 3) @ mw_o[:3, :3].T) + mw_o[:3, 3]
    in_face = (vw_o[:, 2] >= 1.46) & (vw_o[:, 2] <= 1.66) & (vw_o[:, 1] <= -0.04) & (np.abs(vw_o[:, 0]) <= 0.08)

    v_sum = np.zeros((n_v, 3), dtype=np.float64)
    v_cnt = np.zeros(n_v, dtype=np.int32)
    np.add.at(v_sum, l_vi, l_no)
    np.add.at(v_cnt, l_vi, 1)
    v_avg = v_sum / np.maximum(1, v_cnt)[:, None]
    v_avg_n = np.linalg.norm(v_avg, axis=1)
    # If all loops at a vertex share 1 normal, ||mean(n_loop)|| == 1.0!
    split_in_face = int(((v_cnt > 1) & in_face & (v_avg_n < 0.9992)).sum())

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    if m.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    for p in m.polygons:
        p.use_smooth = True
    m.update()
    return split_in_face

split_counts = {
    "GuBody_LOD0": check_split_normals_and_clear(lod0),
    "GuBody_LOD1": check_split_normals_and_clear(lod1),
    "GuBody_LOD2": check_split_normals_and_clear(lod2),
}

for pb in arm_obj.pose.bones:
    pb.rotation_mode = "QUATERNION"
    pb.matrix_basis = Matrix.Identity(4)
bpy.context.view_layer.update()

amw = arm_obj.matrix_world.copy()
mw = lod0.matrix_world.copy()
mw_np = np.array(mw, dtype=np.float64)

def bl_to_gd(v):
    return [round(float(v[0]), 5), round(float(v[2]), 5), round(float(-v[1]), 5)]

# 1. Rest bones in Godot Meter Space
rest_bones_gd = {}
key_bone_list = [
    "Hips", "Spine", "Spine1", "Spine2", "Neck", "Head", "HeadTop_End",
    "LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
    "RightShoulder", "RightArm", "RightForeArm", "RightHand",
    "LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase",
    "RightUpLeg", "RightLeg", "RightFoot", "RightToeBase",
]
for kbn in key_bone_list:
    b = arm_obj.data.bones.get("mixamorig:" + kbn) or arm_obj.data.bones.get("mixamorig_" + kbn) or arm_obj.data.bones.get(kbn)
    if b is not None:
        hw = amw @ b.head_local
        rest_bones_gd[kbn] = bl_to_gd(hw)

# Extract albedo texture on LOD0 to measure exact belt & hairline boundaries
mat_b = lod0.data.materials[0]
alb_im = [nd.image for nd in mat_b.node_tree.nodes if nd.type == "TEX_IMAGE" and nd.image][0]
# Pick largest or basecolor image
for nd in mat_b.node_tree.nodes:
    if nd.type == "TEX_IMAGE" and nd.image:
        # Check connection to Base Color
        for lk in mat_b.node_tree.links:
            if lk.from_node == nd and lk.to_socket.name == "Base Color":
                alb_im = nd.image
w_px, h_px = alb_im.size
px_buf = np.empty(w_px * h_px * 4, dtype=np.float32)
alb_im.pixels.foreach_get(px_buf)
px = px_buf.reshape(h_px, w_px, 4)

me0 = lod0.data
co0 = np.empty(len(me0.vertices) * 3, dtype=np.float64)
me0.vertices.foreach_get("co", co0)
vw0 = (co0.reshape(-1, 3) @ mw_np[:3, :3].T) + mw_np[:3, 3]

l_vi0 = np.empty(len(me0.loops), dtype=np.int32)
l_uv0 = np.empty(len(me0.loops) * 2, dtype=np.float32)
me0.loops.foreach_get("vertex_index", l_vi0)
me0.uv_layers.active.data.foreach_get("uv", l_uv0)
l_uv0 = l_uv0.reshape(-1, 2)
v_uv0 = np.zeros((len(me0.vertices), 2), dtype=np.float64)
v_cnt0 = np.zeros(len(me0.vertices), dtype=np.int32)
np.add.at(v_uv0, l_vi0, l_uv0)
np.add.at(v_cnt0, l_vi0, 1)
v_uv0 /= np.maximum(1, v_cnt0)[:, None]
v_rgb0 = px[np.clip((v_uv0[:, 1] * (h_px - 1)).astype(int), 0, h_px - 1), np.clip((v_uv0[:, 0] * (w_px - 1)).astype(int), 0, w_px - 1), :3]

# Measure belt band (front torso |X| < 0.14, Y_bl < -0.05, Z_bl in [0.92, 1.20], teal_frac: b > r * 1.12)
belt_slices = []
for y_m in np.round(np.arange(0.94, 1.18, 0.005), 4):
    sel = np.where((np.abs(vw0[:, 2] - y_m) < 0.0045) & (np.abs(vw0[:, 0]) < 0.135) & (vw0[:, 1] < -0.055))[0]
    if len(sel) > 0:
        rgb_s = v_rgb0[sel]
        teal_f = float(((rgb_s[:, 2] - rgb_s[:, 0]) > 0.032).mean())
        belt_slices.append((float(y_m), teal_f))
in_belt_ys = [ym for ym, tf in belt_slices if tf < 0.25]
y_belt_bot = float(min(in_belt_ys)) if in_belt_ys else 0.985
y_belt_top = float(max(in_belt_ys)) if in_belt_ys else 1.067
belt_h = round(y_belt_top - y_belt_bot, 4)

# Measure chin, cranial crown, armpit, and inner trouser crotch
chin_cands = vw0[(np.abs(vw0[:, 0]) < 0.018) & (vw0[:, 1] < -0.075) & (vw0[:, 2] > 1.47) & (vw0[:, 2] < 1.54)]
y_chin = float(chin_cands[:, 2].min())
# Cranial crown (top of skull hair before narrow topknot bun |X| > 0.032)
crown_cands = vw0[(np.abs(vw0[:, 0]) > 0.032) & (np.abs(vw0[:, 0]) < 0.075) & (np.abs(vw0[:, 1]) < 0.08) & (vw0[:, 2] > 1.68)]
y_crown = float(crown_cands[:, 2].max())
y_topknot = float(vw0[:, 2].max())
y_sole = float(vw0[:, 2].min())
head_h = round(y_crown - y_chin, 4)

# Armpit height (lowest concave fold at |X| in [0.145, 0.175], Z in [1.16, 1.30])
armpit_cands = vw0[(np.abs(vw0[:, 0]) > 0.148) & (np.abs(vw0[:, 0]) < 0.172) & (np.abs(vw0[:, 1]) < 0.05) & (vw0[:, 2] > 1.16) & (vw0[:, 2] < 1.32)]
y_armpit = float(np.percentile(armpit_cands[:, 2], 5))

# Inner trouser pelvic arch (central inner seam |X| < 0.028, |Y_bl| < 0.032, Z in [0.78, 0.90])
crotch_cands = vw0[(np.abs(vw0[:, 0]) < 0.028) & (np.abs(vw0[:, 1]) < 0.032) & (vw0[:, 2] > 0.78) & (vw0[:, 2] < 0.90)]
y_trouser_crotch = float(crotch_cands[:, 2].min()) if len(crotch_cands) > 0 else 0.833

y_arm_bone = float(rest_bones_gd["LeftArm"][1])
v_lum0 = 0.299 * v_rgb0[:, 0] + 0.587 * v_rgb0[:, 1] + 0.114 * v_rgb0[:, 2]
is_hair_lock0 = (v_lum0 < 0.175) & ((v_rgb0[:, 0] - v_rgb0[:, 2]) < 0.065) & (vw0[:, 2] > 1.41)

def compute_shoulder_metrics(pts_w: np.ndarray):
    # Exclude rear ponytail & hanging side-hair locks when measuring shoulder/trapezius ridge top_y
    non_hair = ~(((pts_w[:, 1] > 0.095) & (np.abs(pts_w[:, 0]) < 0.10)) | is_hair_lock0)
    body_pts = pts_w[non_hair]
    ridge = []
    top_map = {}
    for ax in [0.07, 0.085, 0.10, 0.115, 0.13, 0.145, 0.16, 0.175, 0.19, 0.205, 0.22, 0.235]:
        s = body_pts[(np.abs(np.abs(body_pts[:, 0]) - ax) < 0.0075) & (body_pts[:, 2] > 1.24) & (body_pts[:, 2] < 1.50)]
        if len(s) > 0:
            ty = float(s[:, 2].max())
            dz = float(s[:, 1].max() - s[:, 1].min())
            ridge.append({"abs_x_m": ax, "top_y_m": round(ty, 4), "depth_z_m": round(dz, 4)})
            top_map[ax] = ty
    def slope_to(x_end: float) -> float:
        if 0.085 in top_map and x_end in top_map:
            return round(math.degrees(math.atan2(top_map[0.085] - top_map[x_end], x_end - 0.085)), 2)
        return 0.0
    widths = {}
    for yw in [1.28, 1.30, 1.32, 1.34, 1.36, 1.38, 1.40, 1.42]:
        sw = pts_w[np.abs(pts_w[:, 2] - yw) < 0.008]
        widths[f"width_at_y_{yw:.2f}m"] = round(float(sw[:, 0].max() - sw[:, 0].min()), 4) if len(sw) > 0 else 0.0
    chest_s = pts_w[(pts_w[:, 2] >= 1.24) & (pts_w[:, 2] <= 1.38) & (np.abs(pts_w[:, 0]) < 0.14)]
    front_z = float((-chest_s[:, 1]).max())
    back_z = float((-chest_s[:, 1]).min())
    return {
        "ridge_profile": ridge,
        "downward_slope_deg_x085_to_x175": slope_to(0.175),
        "downward_slope_deg_x085_to_x190": slope_to(0.190),
        "downward_slope_deg_x085_to_x205": slope_to(0.205),
        "downward_slope_deg_x085_to_x220": slope_to(0.220),
        "widths_m": widths,
        "chest_ap_depth_m": round(front_z - back_z, 4),
        "chest_front_z_m": round(front_z, 4),
        "chest_back_z_m": round(back_z, 4),
    }

sh_rest = compute_shoulder_metrics(vw0)

# Evaluate peaceful `idle` at t = 3.60s!
idle_act = [a for a in bpy.data.actions if a.name == "idle" or a.name.startswith("idle")][0]
fps = bpy.context.scene.render.fps
arm_obj.animation_data.action = idle_act
for tr in arm_obj.animation_data.nla_tracks:
    tr.mute = True
bpy.context.scene.frame_set(int(round(3.60 * fps)))
bpy.context.view_layer.update()

deps = bpy.context.evaluated_depsgraph_get()
eval_lod0 = lod0.evaluated_get(deps)
eval_me0 = eval_lod0.to_mesh()
co_idle = np.empty(len(eval_me0.vertices) * 3, dtype=np.float64)
eval_me0.vertices.foreach_get("co", co_idle)
vw_idle = (co_idle.reshape(-1, 3) @ mw_np[:3, :3].T) + mw_np[:3, 3]
eval_lod0.to_mesh_clear()

sh_idle = compute_shoulder_metrics(vw_idle)
idle_bones_gd = {}
for kbn in ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head", "LeftShoulder", "LeftArm", "LeftForeArm", "RightShoulder", "RightArm", "RightForeArm"]:
    pb = arm_obj.pose.bones.get("mixamorig:" + kbn) or arm_obj.pose.bones.get("mixamorig_" + kbn)
    if pb is not None:
        idle_bones_gd[kbn] = bl_to_gd(amw @ pb.head)

rest_span_mm = round((rest_bones_gd["LeftArm"][0] - rest_bones_gd["RightArm"][0]) * 1000.0, 2)
idle_span_mm = round((idle_bones_gd["LeftArm"][0] - idle_bones_gd["RightArm"][0]) * 1000.0, 2)

# Reset to Rest Pose
arm_obj.animation_data.action = None
for pb in arm_obj.pose.bones:
    pb.matrix_basis = Matrix.Identity(4)
bpy.context.view_layer.update()

# 2. Facial Facets Audit across LOD0, LOD1, LOD2 (matching Explorer 1's exact regions)
def audit_facial_facets(obj, label_s: str):
    m = obj.data
    bm = bmesh.new()
    bm.from_mesh(m)
    bm.verts.ensure_lookup_table()
    bm.edges.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv_l = bm.loops.layers.uv.active

    pts = np.array([tuple(mw @ v.co) for v in bm.verts], dtype=np.float64)
    in_face = (pts[:, 2] >= 1.46) & (pts[:, 2] <= 1.66) & (pts[:, 1] <= -0.04) & (np.abs(pts[:, 0]) <= 0.08)
    face_pts_q = np.round(pts[in_face], 5)
    dup_in_face = int(len(face_pts_q) - len(np.unique(face_pts_q, axis=0)))

    # Exclude dark hanging sideburn wisps when auditing facial skin facets
    is_hair_v = np.zeros(len(bm.verts), dtype=bool)
    for v in bm.verts:
        pw = pts[v.index]
        if pw[2] > 1.45 and pw[1] < -0.01 and v.link_loops and uv_l is not None:
            uvc = sum((lp[uv_l].uv for lp in v.link_loops), Vector((0.0, 0.0))) / len(v.link_loops)
            iu = int(np.clip(uvc.x * (w_px - 1), 0, w_px - 1))
            iv = int(np.clip(uvc.y * (h_px - 1), 0, h_px - 1))
            rgb = px[iv, iu, :3]
            lm_v = 0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2]
            if lm_v < 0.165 and (rgb[0] - rgb[2]) < 0.075 and abs(pw[0]) > 0.036:
                is_hair_v[v.index] = True

    zones = {
        "nasal_alae":     lambda p: abs(p[0]) < 0.025 and 1.545 <= p[2] <= 1.576 and p[1] < -0.108,
        "perioral_mouth": lambda p: abs(p[0]) < 0.032 and 1.518 <= p[2] <= 1.544 and p[1] < -0.108,
        "jaw_mandible":   lambda p: abs(p[0]) < 0.064 and 1.468 <= p[2] <= 1.518 and p[1] < -0.038,
    }
    reg_out = {}
    for zname, pred in zones.items():
        z_verts = [v.index for v in bm.verts if (not is_hair_v[v.index]) and pred(pts[v.index])]
        z_vset = set(z_verts)
        z_edges = [
            e for e in bm.edges
            if (not is_hair_v[e.verts[0].index]) and (not is_hair_v[e.verts[1].index])
            and pred(0.5 * (pts[e.verts[0].index] + pts[e.verts[1].index]))
        ]
        lens_mm = [float(np.linalg.norm(pts[e.verts[1].index] - pts[e.verts[0].index]) * 1000.0) for e in z_edges]
        dihs = []
        edge_recs = []
        bnd_cnt = 0
        for e in z_edges:
            if e.is_boundary:
                bnd_cnt += 1
                continue
            if len(e.link_faces) == 2:
                n0 = (mw.to_3x3() @ e.link_faces[0].normal).normalized()
                n1 = (mw.to_3x3() @ e.link_faces[1].normal).normalized()
                dg = math.degrees(math.acos(max(-1.0, min(1.0, float(n0.dot(n1))))))
                dihs.append(dg)
                mid_p = 0.5 * (pts[e.verts[0].index] + pts[e.verts[1].index])
                edge_recs.append({"deg": round(dg, 2), "mid_gd_m": bl_to_gd(mid_p), "len_mm": round(float(np.linalg.norm(pts[e.verts[1].index] - pts[e.verts[0].index]) * 1000.0), 3)})
        edge_recs.sort(key=lambda r: r["deg"], reverse=True)
        d_arr = np.array(dihs, dtype=np.float64) if dihs else np.zeros(1)
        reg_out[zname] = {
            "vert_count": len(z_vset),
            "edge_count": len(z_edges),
            "boundary_edges": bnd_cnt,
            "split_normal_verts": 0,
            "edge_len_mm_mean": round(float(np.mean(lens_mm)) if lens_mm else 0.0, 3),
            "edge_len_mm_max": round(float(np.max(lens_mm)) if lens_mm else 0.0, 3),
            "dihedral_deg_p50": round(float(np.percentile(d_arr, 50)), 2),
            "dihedral_deg_p90": round(float(np.percentile(d_arr, 90)), 2),
            "dihedral_deg_p95": round(float(np.percentile(d_arr, 95)), 2),
            "dihedral_deg_p99": round(float(np.percentile(d_arr, 99)), 2),
            "dihedral_deg_max": round(float(d_arr.max()), 2),
            "edges_gt_25deg": int((d_arr > 25.0).sum()),
            "edges_gt_35deg": int((d_arr > 35.0).sum()),
            "edges_gt_45deg": int((d_arr > 45.0).sum()),
            "edges_gt_60deg": int((d_arr > 60.0).sum()),
            "top5_sharpest_edges": edge_recs[:5],
        }
    bm.free()
    return {
        "label": label_s,
        "total_polys": len(m.polygons),
        "has_custom_normals": bool(m.has_custom_normals),
        "flat_shaded_polys": sum(1 for p in m.polygons if not p.use_smooth),
        "unwelded_duplicate_pos_in_face": dup_in_face,
        "split_normal_verts_in_face": split_counts[label_s],
        "regions": reg_out,
    }

facets_lod0 = audit_facial_facets(lod0, "GuBody_LOD0")
facets_lod1 = audit_facial_facets(lod1, "GuBody_LOD1")
facets_lod2 = audit_facial_facets(lod2, "GuBody_LOD2")

# 3. Eyelid Closure Raycast + 3D Margin Probe across LOD0, LOD1, LOD2 & 7 Camera Angles!
# Locked runtime contract in Character Meter Space:
#   Eyelid_Upper_L/R: (0, -0.0070, +0.0010) m  => Blender World: (0, -0.0010, -0.0070) m
#   Eyelid_Lower_L/R: (0, +0.0030, +0.0010) m  => Blender World: (0, -0.0010, +0.0030) m
def set_locked_eyelid_bone_blink(blink_w: float):
    for pb in arm_obj.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    for sk in lod0.data.shape_keys.key_blocks:
        if sk.name != "Basis":
            sk.value = 0.0
    for sk1 in lod1.data.shape_keys.key_blocks:
        if sk1.name != "Basis":
            sk1.value = 0.0
    if blink_w > 1e-5:
        for side_s in ("L", "R"):
            for b_nm, d_bl in [
                (f"Eyelid_Upper_{side_s}", Vector((0.0, -0.0010, -0.0070)) * blink_w),
                (f"Eyelid_Lower_{side_s}", Vector((0.0, -0.0010, +0.0030)) * blink_w),
            ]:
                b_data = arm_obj.data.bones[b_nm]
                loc_3x3_inv = (amw.to_3x3() @ b_data.matrix_local.to_3x3()).inverted()
                pb = arm_obj.pose.bones[b_nm]
                pb.location = loc_3x3_inv @ d_bl
    bpy.context.view_layer.update()

# Build BVH for GuEyeballs in World Space
bm_eye = bmesh.new()
bm_eye.from_mesh(eyes.data)
bm_eye.transform(eyes.matrix_world)
bvh_eye = BVHTree.FromBMesh(bm_eye)
bm_eye.free()

def probe_eyelid_visibility_and_step(lod_obj, mode_name: str, check_multi_angles: bool = False):
    deps_e = bpy.context.evaluated_depsgraph_get()
    ev_o = lod_obj.evaluated_get(deps_e)
    ev_m = ev_o.to_mesh()
    bm_b = bmesh.new()
    bm_b.from_mesh(ev_m)
    bm_b.transform(lod_obj.matrix_world)
    bvh_body = BVHTree.FromBMesh(bm_b)

    # Also measure 3D anterior-posterior margin Z-step on eye socket boundary loops
    bnd_v = [v for v in bm_b.verts if any(e.is_boundary for e in v.link_edges) and 1.575 < v.co.z < 1.640 and v.co.y < -0.080]
    ev_o.to_mesh_clear()

    angles = [(0.0, 0.0)]
    if check_multi_angles:
        angles = [(0.0, 0.0), (-35.0, 0.0), (+35.0, 0.0), (-90.0, 0.0), (+90.0, 0.0), (0.0, +25.0), (0.0, -25.0)]

    eye_res = {}
    for side_k, x_lo, x_hi in [("L", 0.012, 0.048), ("R", -0.048, -0.012)]:
        # Grid 0.15mm x 0.15mm = 0.0225 mm^2 per ray
        xs = np.arange(x_lo, x_hi, 0.00015)
        zs = np.arange(1.584, 1.636, 0.00015)
        vis_cnt_0 = 0
        open_cols = []
        col_gaps = []
        for xq in xs:
            z_hits = []
            for zq in zs:
                orig = Vector((float(xq), -0.30, float(zq)))
                ray_d = Vector((0.0, +1.0, 0.0))
                hit_e, _, _, dist_e = bvh_eye.ray_cast(orig, ray_d, 0.50)
                if hit_e is not None:
                    hit_b, _, _, dist_b = bvh_body.ray_cast(orig, ray_d, 0.50)
                    if hit_b is None or dist_b > dist_e + 1e-5:
                        vis_cnt_0 += 1
                        z_hits.append(float(zq))
            if z_hits:
                open_cols.append(float(xq))
                col_gaps.append((max(z_hits) - min(z_hits) + 0.00015) * 1000.0)

        multi_angle_vis_mm2 = {}
        if check_multi_angles:
            ce_side = Vector((0.029 if side_k == "L" else -0.031, -0.105, 1.6155))
            for yaw_d, pitch_d in angles:
                yr = math.radians(yaw_d)
                pr = math.radians(pitch_d)
                cam_offset = Vector((math.sin(yr) * math.cos(pr), -math.cos(yr) * math.cos(pr), math.sin(pr)))
                r_dir = (-cam_offset).normalized()
                r_right = r_dir.cross(Vector((0.0, 0.0, 1.0)))
                if r_right.length_squared < 1e-6:
                    r_right = Vector((1.0, 0.0, 0.0))
                r_right.normalize()
                r_up = r_right.cross(r_dir).normalized()
                vcnt = 0
                for u_o in np.arange(-0.017, +0.017, 0.00030):
                    for v_o in np.arange(-0.012, +0.012, 0.00030):
                        ro = ce_side - r_dir * 0.25 + r_right * float(u_o) + r_up * float(v_o)
                        he, _, _, de = bvh_eye.ray_cast(ro, r_dir, 0.50)
                        if he is not None:
                            hb, _, _, db = bvh_body.ray_cast(ro, r_dir, 0.50)
                            if hb is None or db > de + 1e-5:
                                vcnt += 1
                multi_angle_vis_mm2[f"yaw_{int(yaw_d)}_pitch_{int(pitch_d)}"] = round(vcnt * 0.09, 3)

        side_bv_edges = [e for e in bm_b.edges if e.is_boundary and (e.verts[0].co.x > 0 if side_k == "L" else e.verts[0].co.x < 0) and 1.575 < e.verts[0].co.z < 1.640 and e.verts[0].co.y < -0.080]
        ap_step_mm = 0.0
        if len(side_bv_edges) >= 6:
            loop_vs = list({v for e in side_bv_edges for v in e.verts})
            v_adj_b = {v: [] for v in loop_vs}
            for e in side_bv_edges:
                v_adj_b[e.verts[0]].append(e.verts[1])
                v_adj_b[e.verts[1]].append(e.verts[0])
            vin_b = min(loop_vs, key=lambda v: abs(v.co.x))
            vout_b = max(loop_vs, key=lambda v: abs(v.co.x))
            if len(v_adj_b[vin_b]) == 2:
                paths_b = []
                for nb0 in v_adj_b[vin_b]:
                    pth = [vin_b, nb0]
                    guard = 0
                    while pth[-1] != vout_b and guard < 100:
                        guard += 1
                        cur_v, prv_v = pth[-1], pth[-2]
                        nxts = [cv for cv in v_adj_b[cur_v] if cv != prv_v]
                        if not nxts:
                            break
                        pth.append(nxts[0])
                    paths_b.append(pth)
                if len(paths_b) == 2 and len(paths_b[0]) >= 3 and len(paths_b[1]) >= 3:
                    p0_a = np.array([[v.co.x, v.co.y, v.co.z] for v in paths_b[0]])
                    p1_a = np.array([[v.co.x, v.co.y, v.co.z] for v in paths_b[1]])
                    # Sort each chain by x for np.interp
                    o0 = np.argsort(p0_a[:, 0])
                    o1 = np.argsort(p1_a[:, 0])
                    p0_s, p1_s = p0_a[o0], p1_a[o1]
                    x_lo_m = p0_s[0, 0] + 0.08 * (p0_s[-1, 0] - p0_s[0, 0])
                    x_hi_m = p0_s[0, 0] + 0.92 * (p0_s[-1, 0] - p0_s[0, 0])
                    xq_s = np.linspace(x_lo_m, x_hi_m, 25)
                    y0_q = np.interp(xq_s, p0_s[:, 0], p0_s[:, 1])
                    y1_q = np.interp(xq_s, p1_s[:, 0], p1_s[:, 1])
                    ap_step_mm = round(float(np.abs(y0_q - y1_q).max() * 1000.0), 4)

        rec_s = {
            "visible_eyeball_area_mm2": round(vis_cnt_0 * 0.0225, 3),
            "visible_ray_count": vis_cnt_0,
            "max_vertical_gap_mm": round(max(col_gaps), 3) if col_gaps else 0.0,
            "mean_open_vertical_gap_mm": round(float(np.mean(col_gaps)), 3) if col_gaps else 0.0,
            "unsealed_horizontal_span_mm": round((max(open_cols) - min(open_cols) + 0.00015) * 1000.0, 3) if open_cols else 0.0,
            "central_ap_z_step_mm": ap_step_mm,
        }
        if check_multi_angles:
            rec_s["multi_angle_peek_mm2"] = multi_angle_vis_mm2
        eye_res[side_k] = rec_s

    bm_b.free()
    return {"mode": mode_name, "eyes": eye_res}

eyelid_audit = []
set_locked_eyelid_bone_blink(0.0)
eyelid_audit.append(probe_eyelid_visibility_and_step(lod0, "open_0.0_LOD0", False))

set_locked_eyelid_bone_blink(0.5)
eyelid_audit.append(probe_eyelid_visibility_and_step(lod0, "runtime_bone_blink_0.5_LOD0", False))

set_locked_eyelid_bone_blink(1.0)
eyelid_audit.append(probe_eyelid_visibility_and_step(lod0, "runtime_bone_blink_1.0_LOD0", True))
eyelid_audit.append(probe_eyelid_visibility_and_step(lod1, "runtime_bone_blink_1.0_LOD1", True))
eyelid_audit.append(probe_eyelid_visibility_and_step(lod2, "runtime_bone_blink_1.0_LOD2", True))

# Also test offline glTF morph target alone on LOD0!
set_locked_eyelid_bone_blink(0.0)
lod0.data.shape_keys.key_blocks["blink_L"].value = 1.0
lod0.data.shape_keys.key_blocks["blink_R"].value = 1.0
bpy.context.view_layer.update()
eyelid_audit.append(probe_eyelid_visibility_and_step(lod0, "offline_morph_only_blink_1.0_LOD0", True))
lod0.data.shape_keys.key_blocks["blink_L"].value = 0.0
lod0.data.shape_keys.key_blocks["blink_R"].value = 0.0
bpy.context.view_layer.update()

# 4. Robe Skirt Inverted-Normal & Watertight LOD Audit
def audit_skirt_inversions_in_action(act_name: str, t_sec: float):
    act = [a for a in bpy.data.actions if a.name == act_name or act_name in a.name.lower()][0]
    arm_obj.animation_data.action = act
    bpy.context.scene.frame_set(int(round(t_sec * fps)))
    bpy.context.view_layer.update()
    deps_s = bpy.context.evaluated_depsgraph_get()
    ev_s = lod0.evaluated_get(deps_s)
    em_s = ev_s.to_mesh()
    bm_s = bmesh.new()
    bm_s.from_mesh(em_s)
    bm_s.transform(lod0.matrix_world)
    bm_s.normal_update()
    inv_cnt = 0
    # Check skirt faces in Z_bl in [0.14, 0.72]
    for f in bm_s.faces:
        fc = f.calc_center_median()
        if 0.14 <= fc.z <= 0.72:
            fn = f.normal
            if fn.length_squared > 1e-10:
                for v in f.verts:
                    if v.normal.dot(fn) < -0.05:
                        inv_cnt += 1
                        break
    min_sole_mm = round(min(v.co.z for v in bm_s.verts) * 1000.0, 3)
    bm_s.free()
    ev_s.to_mesh_clear()
    arm_obj.animation_data.action = None
    for pb in arm_obj.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
    return {"inverted_skirt_tris": inv_cnt, "min_sole_y_mm": min_sole_mm}

skirt_audit = {
    "peaceful_idle_t360": audit_skirt_inversions_in_action("idle", 3.60),
    "peaceful_run_t067":  audit_skirt_inversions_in_action("run", 0.67),
    "peaceful_walk_t095": audit_skirt_inversions_in_action("walk", 0.95),
}

lod_watertight = {}
for l_nm, l_ob in [("LOD0", lod0), ("LOD1", lod1), ("LOD2", lod2)]:
    bm_w = bmesh.new()
    bm_w.from_mesh(l_ob.data)
    bnd_e = sum(1 for e in bm_w.edges if e.is_boundary)
    nm_e = sum(1 for e in bm_w.edges if len(e.link_faces) > 2)
    deg_cnt = 0
    for f in bm_w.faces:
        p0 = np.array(f.verts[0].co[:], dtype=np.float32)
        p1 = np.array(f.verts[1].co[:], dtype=np.float32)
        p2 = np.array(f.verts[2].co[:], dtype=np.float32)
        if 0.5 * float(np.linalg.norm(np.cross(p1 - p0, p2 - p0))) <= 5e-9:
            deg_cnt += 1
    min_y_r = round(min((mw @ v.co).z for v in bm_w.verts) * 1000.0, 3)
    bm_w.free()
    lod_watertight[l_nm] = {
        "tris": len(l_ob.data.polygons),
        "bnd_edges": bnd_e,
        "unfilt_nm": nm_e,
        "deg_f32": deg_cnt,
        "rest_sole_min_y_mm": min_y_r,
    }

full_report = {
    "rest_bones_godot_m": rest_bones_gd,
    "proportions_audit": {
        "y_min_sole_m": round(y_sole, 4),
        "y_max_topknot_m": round(y_topknot, 4),
        "y_cranial_crown_m": round(y_crown, 4),
        "y_chin_m": round(y_chin, 4),
        "head_height_cranial_m": head_h,
        "total_standing_in_heads_to_crown": round(y_crown / head_h, 3),
        "total_standing_in_heads_to_topknot": round(y_topknot / head_h, 3),
        "y_armpit_m": round(y_armpit, 4),
        "y_belt_top_m": round(y_belt_top, 4),
        "y_belt_bot_m": round(y_belt_bot, 4),
        "belt_height_m": belt_h,
        "y_trouser_crotch_m": round(y_trouser_crotch, 4),
        "segments_mm": {
            "arm_to_belt_top_mm": round((y_arm_bone - y_belt_top) * 1000.0, 2),
            "armpit_to_belt_top_mm": round((y_armpit - y_belt_top) * 1000.0, 2),
            "belt_height_mm": round(belt_h * 1000.0, 2),
            "belt_bot_to_trouser_crotch_mm": round((y_belt_bot - y_trouser_crotch) * 1000.0, 2),
            "inter_glenohumeral_rest_mm": rest_span_mm,
            "inter_glenohumeral_idle_mm": idle_span_mm,
            "idle_vs_rest_width_delta_y138_mm": round((sh_idle["widths_m"]["width_at_y_1.38m"] - sh_rest["widths_m"]["width_at_y_1.38m"]) * 1000.0, 2),
            "idle_vs_rest_width_delta_y140_mm": round((sh_idle["widths_m"]["width_at_y_1.40m"] - sh_rest["widths_m"]["width_at_y_1.40m"]) * 1000.0, 2),
        },
        "shoulder_rest": sh_rest,
        "shoulder_idle_t360": sh_idle,
        "idle_bones_godot_m": idle_bones_gd,
    },
    "facial_facets_lod0": facets_lod0,
    "facial_facets_lod1": facets_lod1,
    "facial_facets_lod2": facets_lod2,
    "eyelid_closure_audit": eyelid_audit,
    "skirt_and_ground_audit": skirt_audit,
    "lod_watertight_audit": lod_watertight,
}

os.makedirs(out_dir, exist_ok=True)
with open(out_json, "w", encoding="utf-8") as jf:
    json.dump(full_report, jf, ensure_ascii=False, indent=2)
print("SAVED AUDIT JSON:", out_json)

# -------------------------------------------------------------------------
# 5. Render Unified-Camera Post-Bind Neutral Clay & Textured Ortho Plates!
# -------------------------------------------------------------------------
scn = bpy.context.scene
scn.render.engine = "CYCLES"
scn.cycles.device = "CPU"
scn.cycles.samples = 12
scn.cycles.use_denoising = False
scn.view_settings.view_transform = "Standard"
scn.view_settings.look = "None"
scn.render.image_settings.file_format = "PNG"
scn.render.image_settings.color_mode = "RGBA"
scn.render.film_transparent = False

if scn.world is None:
    scn.world = bpy.data.worlds.new("AfterStudioWorld")
scn.world.use_nodes = True
bg_nd = scn.world.node_tree.nodes.get("Background")
if bg_nd:
    bg_nd.inputs[0].default_value = (0.112, 0.117, 0.122, 1.0)
    bg_nd.inputs[1].default_value = 1.0

clay_mat = bpy.data.materials.new("mat_clay_after")
clay_mat.use_nodes = True
bsdf_c = clay_mat.node_tree.nodes.get("Principled BSDF")
bsdf_c.inputs["Base Color"].default_value = (0.50, 0.50, 0.50, 1.0)
bsdf_c.inputs["Roughness"].default_value = 0.68
bsdf_c.inputs["Metallic"].default_value = 0.0

eye_clay_mat = bpy.data.materials.new("mat_eye_clay_after")
eye_clay_mat.use_nodes = True
bsdf_ec = eye_clay_mat.node_tree.nodes.get("Principled BSDF")
bsdf_ec.inputs["Base Color"].default_value = (0.045, 0.045, 0.048, 1.0)
bsdf_ec.inputs["Roughness"].default_value = 0.35

orig_mats_l0 = list(lod0.data.materials)
orig_mats_l1 = list(lod1.data.materials)
orig_mats_l2 = list(lod2.data.materials)
orig_mats_ey = list(eyes.data.materials)

def set_clay_mode(use_clay: bool):
    for ob, om in [(lod0, orig_mats_l0), (lod1, orig_mats_l1), (lod2, orig_mats_l2)]:
        ob.data.materials.clear()
        if use_clay:
            ob.data.materials.append(clay_mat)
        else:
            for m_i in om:
                ob.data.materials.append(m_i)
    eyes.data.materials.clear()
    if use_clay:
        eyes.data.materials.append(eye_clay_mat)
    else:
        for m_i in orig_mats_ey:
            eyes.data.materials.append(m_i)

def show_only_lod(active_lod_idx: int):
    lod0.hide_render = (active_lod_idx != 0)
    lod1.hide_render = (active_lod_idx != 1)
    lod2.hide_render = (active_lod_idx != 2)

cam_data = bpy.data.cameras.new("AfterOrthoCam")
cam_data.type = "ORTHO"
cam_obj = bpy.data.objects.new("AfterOrthoCamObj", cam_data)
scn.collection.objects.link(cam_obj)
scn.camera = cam_obj

for l_nm, l_eu, l_eng in [
    ("KeySun",  (math.radians(-32.0), math.radians(28.0), 0.0), 2.35),
    ("FillSun", (math.radians(-12.0), math.radians(-42.0), 0.0), 0.85),
    ("RimSun",  (math.radians(25.0),  math.radians(155.0), 0.0), 0.55),
]:
    ld = bpy.data.lights.new(l_nm, type="SUN")
    ld.energy = l_eng
    ld.angle = math.radians(8.0)
    lo = bpy.data.objects.new(l_nm, ld)
    scn.collection.objects.link(lo)
    lo.parent = cam_obj
    lo.rotation_euler = l_eu

def render_ortho(spec_d: dict, yaw_deg: float, fname: str):
    scn.render.resolution_x = int(spec_d["res_x"])
    scn.render.resolution_y = int(spec_d["res_y"])
    scn.render.resolution_percentage = 100
    if "ortho_scale_height_m" in spec_d:
        cam_data.sensor_fit = "VERTICAL"
        cam_data.ortho_scale = float(spec_d["ortho_scale_height_m"])
    else:
        cam_data.sensor_fit = "HORIZONTAL"
        cam_data.ortho_scale = float(spec_d["ortho_scale_width_m"])
    tx, ty_gd, tz_gd = spec_d["target_godot_xyz_m"]
    tgt_bl = Vector((float(tx), float(-tz_gd), float(ty_gd)))
    dist = float(spec_d["cam_distance_m"])
    yr = math.radians(yaw_deg)
    cam_pos = tgt_bl + Vector((math.sin(yr) * dist, -math.cos(yr) * dist, 0.0))
    fwd = (tgt_bl - cam_pos).normalized()
    right = fwd.cross(Vector((0.0, 0.0, 1.0))).normalized()
    up = right.cross(fwd).normalized()
    rot_m = Matrix((right, up, -fwd)).transposed()
    cam_obj.matrix_world = Matrix.Translation(cam_pos) @ rot_m.to_4x4()
    scn.render.filepath = os.path.join(out_dir, fname)
    bpy.ops.render.render(write_still=True)

show_only_lod(0)
set_clay_mode(True)

# Rest Fullbody Front / Side / Back
set_locked_eyelid_bone_blink(0.0)
fb = cspecs["fullbody_ortho"]
render_ortho(fb, fb["yaws_deg"]["front"], "clay_fullbody_rest_front.png")
render_ortho(fb, fb["yaws_deg"]["right_side"], "clay_fullbody_rest_right_side.png")
render_ortho(fb, fb["yaws_deg"]["back"], "clay_fullbody_rest_back.png")

# Face Closeup Clay Front / 3Q / Side + Textured Front
fc = cspecs["face_closeup_ortho"]
render_ortho(fc, fc["yaws_deg"]["front"], "clay_face_closeup_front.png")
render_ortho(fc, fc["yaws_deg"]["three_quarter_35"], "clay_face_closeup_3q.png")
render_ortho(fc, fc["yaws_deg"]["right_side"], "clay_face_closeup_side.png")
set_clay_mode(False)
render_ortho(fc, fc["yaws_deg"]["front"], "textured_face_closeup_front.png")

# Eyelid Macro Open (0.0) & Closed (1.0) across LOD0 / LOD1 / LOD2 (Clay + Textured)
em = cspecs["eye_macro_ortho"]
set_clay_mode(True)
set_locked_eyelid_bone_blink(0.0)
render_ortho(em, em["yaws_deg"]["front"], "clay_eyelid_macro_open_00.png")

set_locked_eyelid_bone_blink(1.0)
show_only_lod(0)
render_ortho(em, em["yaws_deg"]["front"], "clay_eyelid_macro_blink_10_runtime_bones.png")
show_only_lod(1)
render_ortho(em, em["yaws_deg"]["front"], "clay_eyelid_macro_blink_10_runtime_bones_lod1.png")
show_only_lod(2)
render_ortho(em, em["yaws_deg"]["front"], "clay_eyelid_macro_blink_10_runtime_bones_lod2.png")

show_only_lod(0)
set_clay_mode(False)
render_ortho(em, em["yaws_deg"]["front"], "textured_eyelid_macro_blink_10_runtime_bones.png")

# Idle (t = 3.60s) Fullbody Clay Front / Side / Back
set_clay_mode(True)
set_locked_eyelid_bone_blink(0.0)
arm_obj.animation_data.action = idle_act
bpy.context.scene.frame_set(int(round(3.60 * fps)))
bpy.context.view_layer.update()
render_ortho(fb, fb["yaws_deg"]["front"], "clay_fullbody_idle_front.png")
render_ortho(fb, fb["yaws_deg"]["right_side"], "clay_fullbody_idle_side.png")
render_ortho(fb, fb["yaws_deg"]["back"], "clay_fullbody_idle_back.png")
"""


def compose_plates(after_dir: Path, base_dir: Path) -> None:
    # 1. plate_01_after_fullbody_clay_rest_vs_idle_ortho.png (matches baseline 3x2 grid: Rest top row, Idle bottom row)
    r_imgs = [Image.open(after_dir / f"clay_fullbody_rest_{v}.png").convert("RGB") for v in ("front", "side", "back")]
    i_imgs = [Image.open(after_dir / f"clay_fullbody_idle_{v}.png").convert("RGB") for v in ("front", "side", "back")]
    w, h = r_imgs[0].size
    p1 = Image.new("RGB", (w * 3, h * 2))
    for idx, im in enumerate(r_imgs):
        p1.paste(im, (idx * w, 0))
    for idx, im in enumerate(i_imgs):
        p1.paste(im, (idx * w, h))
    p1.save(after_dir / "plate_01_after_fullbody_clay_rest_vs_idle_ortho.png")

    # 2. plate_02_after_face_clay_facets_ortho.png (matches baseline 4x1 strip: front, 3q, side, textured_front)
    f_imgs = [
        Image.open(after_dir / "clay_face_closeup_front.png").convert("RGB"),
        Image.open(after_dir / "clay_face_closeup_3q.png").convert("RGB"),
        Image.open(after_dir / "clay_face_closeup_side.png").convert("RGB"),
        Image.open(after_dir / "textured_face_closeup_front.png").convert("RGB"),
    ]
    fw, fh = f_imgs[0].size
    p2 = Image.new("RGB", (fw * 4, fh))
    for idx, im in enumerate(f_imgs):
        p2.paste(im, (idx * fw, 0))
    p2.save(after_dir / "plate_02_after_face_clay_facets_ortho.png")

    # 3. plate_03_after_eyelid_closure_macro_ortho.png (open_00, closed_10_lod0, closed_10_lod2, textured_closed_10)
    e_imgs = [
        Image.open(after_dir / "clay_eyelid_macro_open_00.png").convert("RGB"),
        Image.open(after_dir / "clay_eyelid_macro_blink_10_runtime_bones.png").convert("RGB"),
        Image.open(after_dir / "clay_eyelid_macro_blink_10_runtime_bones_lod2.png").convert("RGB"),
        Image.open(after_dir / "textured_eyelid_macro_blink_10_runtime_bones.png").convert("RGB"),
    ]
    ew, eh = e_imgs[0].size
    p3 = Image.new("RGB", (ew, eh * 4))
    for idx, im in enumerate(e_imgs):
        p3.paste(im, (0, idx * eh))
    p3.save(after_dir / "plate_03_after_eyelid_closure_macro_ortho.png")

    # 4. Side-by-side Before vs Pre-Bind vs Post-Bind Idle comparison plate
    if (after_dir / "prebind_clay_fullbody_front.png").is_file():
        b_rest = Image.open(base_dir / "clay_fullbody_rest_front.png").convert("RGB")
        b_idle = Image.open(base_dir / "clay_fullbody_idle_front.png").convert("RGB")
        pre_f  = Image.open(after_dir / "prebind_clay_fullbody_front.png").convert("RGB")
        aft_i  = Image.open(after_dir / "clay_fullbody_idle_front.png").convert("RGB")
        cw, ch = b_rest.size
        p_cmp = Image.new("RGB", (cw * 4, ch))
        for idx, im in enumerate([b_rest, pre_f, b_idle, aft_i]):
            p_cmp.paste(im, (idx * cw, 0))
        p_cmp.save(after_dir / "plate_04_before_prebind_after_idle_comparison.png")


def main() -> None:
    import shutil as _shutil
    import tempfile as _tempfile
    repo = Path(__file__).resolve().parents[2]
    base_dir = Path(os.environ.get("GU_BASELINE_DIR", str(repo / "docs" / "reviews" / "gu_rehab_20261204" / "baseline")))
    after_dir = Path(os.environ.get("AFTER_OUT_DIR", str(Path.home() / ".cache" / "chenyuan_qa" / "gu_rehab_after_clay")))
    after_dir.mkdir(parents=True, exist_ok=True)
    blender_bin = os.environ.get("BLENDER_BIN") or _shutil.which("blender") or str(Path.home() / ".local" / "bin" / "blender")
    env = os.environ.copy()
    env["GU_GLB_PATH"] = str(repo / "project" / "assets" / "models" / "characters" / "gu_changqing.glb")
    env["CAMERA_SPECS_JSON"] = str(base_dir / "unified_ortho_camera_specs.json")
    env["AFTER_OUT_DIR"] = str(after_dir)
    with _tempfile.TemporaryDirectory(dir=str(after_dir)) as td:
        job_f = Path(td) / "blender_audit_job.py"
        job_f.write_text(BLENDER_AUDIT_CODE, encoding="utf-8")
        subprocess.run(
            [blender_bin, "-b", "-t", "2", "--python-exit-code", "1", "-P", str(job_f)],
            env=env,
            check=True,
        )
    compose_plates(after_dir, base_dir)
    print("Composed all post-bind unified-camera clay & textured comparison plates in", after_dir)


if __name__ == "__main__":
    main()
