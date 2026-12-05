#!/usr/bin/env python3
"""
Stage 1 Open-Source Realistic Wuxia Character Assembly & PBR Script v4 (Scratch / QA Evaluation Only).
Assembles 100% commercial-compliant open-source 3D assets (CC-BY 4.0 + CC0 + Apache-2.0):
  - Head, Hands, Eyeballs & 1K PBR Skin: 'Monk' by creator424 (@creator4241), CC-BY 4.0
  - Marvelous-Designer Cross-Collar Martial Robe & Waist Sash: 'Samurai' by brand_onart, CC-BY 4.0
  - 1K Strand Hair Cards & Ponytail: 'Hairstyle For Ray II' by ChamberSu1996, CC-BY 4.0
  - Tall Weathered Black Leather Boots: 'Kirza Boots' by unwave, CC-BY 4.0
  - Ancient Chinese Bronze Jian & Rosewood Scabbard: 'Ancient Chinese Sword' by Johanes Chendra, CC-BY 4.0
  - Woven Linen & Leather 1K PBR Maps: Poly Haven denim_fabric_05 & fabric_leather_02, CC0 1.0

v4 Look-Dev Fixes Verified by Raycast & UV Probes:
  1. Preserve studio-authored outward normals on open neck/clavicle shell (no recalc_face_normals flip!) + force Skin Metallic=0.0.
  2. Planar-center eyeball UVs around (+/-0.0302, 1.6198) onto warm chestnut-brown iris + glossy cornea specular (remove hazy eyeshell).
  3. Continuous seam-free front/back garment UVs (eliminates 45-deg MikkTSpace tangent speckles on chest/skirt) + smooth 4-pass AO.
  4. True wrist center (|x|=0.560, y=-0.1562, z=1.3955) + extruded 11cm forearm skin tube seated deep inside leather bracers.
  5. Clean swept-back Wuxia forehead hairline, visible high topknot bun + antique-bronze crown & hairpin.
  6. Crisp Wuxia right-hand Jian grip aligned for clean outward/forward combat blade silhouette.
"""
import math
import os
import struct
import zlib
import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

SCRATCH = os.environ.get("GU_STAGE1_SCRATCH", "/home/antigravity/.gemini/jetski/scratch")
TOP_DIR = os.environ.get("GU_OS_TOP_DIR", f"{SCRATCH}/objaverse_top")
PARTS_DIR = os.environ.get("GU_OS_PARTS_DIR", f"{SCRATCH}/objaverse_parts")
PH_DIR = os.environ.get("GU_OS_PH_DIR", f"{SCRATCH}/polyhaven_cc0")
OUT_DIR = os.environ.get("GU_OS_OUT_DIR", f"{SCRATCH}/gu_stage1/opensource_wuxia")
os.makedirs(OUT_DIR, exist_ok=True)


def write_png_rgba_or_rgb(arr_float, out_png):
    """Pure Python exact 8-bit RGB or 32-bit RGBA PNG writer (preserves full alpha)."""
    arr = np.clip(np.asarray(arr_float, dtype=np.float32), 0.0, 1.0)
    u8 = (arr * 255.0 + 0.5).astype(np.uint8)
    h, w, c = u8.shape
    color_type = 6 if c == 4 else 2
    raw_rows = b"".join(b"\x00" + u8[y].tobytes() for y in range(h))

    def chunk(tag, data):
        return (
            struct.pack(">I", len(data))
            + tag
            + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    ihdr = struct.pack(">IIBBBBB", w, h, 8, color_type, 0, 0, 0)
    idat = zlib.compress(raw_rows, level=6)
    with open(out_png, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", ihdr))
        f.write(chunk(b"IDAT", idat))
        f.write(chunk(b"IEND", b""))


def load_np_image(path, target_w=None, target_h=None):
    im = bpy.data.images.load(path, check_existing=False)
    if target_w and target_h and (im.size[0] != target_w or im.size[1] != target_h):
        im.scale(target_w, target_h)
    w, h = im.size[0], im.size[1]
    buf = np.empty(w * h * 4, dtype=np.float32)
    im.pixels.foreach_get(buf)
    bpy.data.images.remove(im)
    return np.flipud(buf.reshape((h, w, 4)))


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def apply_all_transforms(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def import_glb_objects(filepath):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=filepath)
    added = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in added if o.type == "MESH"]
    for m in meshes:
        mw = m.matrix_world.copy()
        m.parent = None
        m.matrix_world = mw
        for mod in list(m.modifiers):
            if mod.type == "ARMATURE":
                m.modifiers.remove(mod)
        m.vertex_groups.clear()
        apply_all_transforms(m)
    for o in added:
        if o.type != "MESH" and o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)
    return meshes


def set_material_opaque(mat, double_sided=False):
    if hasattr(mat, "blend_method"):
        mat.blend_method = "OPAQUE"
    if hasattr(mat, "shadow_method"):
        mat.shadow_method = "OPAQUE"
    mat.use_backface_culling = not double_sided


def assign_smooth_garment_uvs(mesh_obj, scale_meters=3.2):
    """
    Assign continuous front/back planar-wrap UVs (seam hidden on back at ny > 0.42).
    Avoids 45-degree box-projection jumps so MikkTSpace tangents are 100% smooth across chest, sleeves & skirt!
    """
    me = mesh_obj.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    uv_data = me.uv_layers.active.data
    verts = me.vertices
    for poly in me.polygons:
        is_back = poly.normal.y > 0.42
        for li in poly.loop_indices:
            co = verts[me.loops[li].vertex_index].co
            if not is_back:
                u = (co.x + 0.28 * co.y) * scale_meters
                v = (co.z - 0.12 * co.y) * scale_meters
            else:
                u = (-co.x + 0.28 * co.y) * scale_meters + 0.37
                v = (co.z + 0.12 * co.y) * scale_meters
            uv_data[li].uv = (u, v)


def compute_bvh_ao_and_cavity(mesh_obj, rays=24, max_dist=0.26):
    me = mesh_obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    bm.normal_update()
    bvh = BVHTree.FromBMesh(bm, epsilon=0.0005)

    dirs_local = []
    golden = math.pi * (3.0 - math.sqrt(5.0))
    for i in range(rays):
        z = (i + 0.5) / rays
        r = math.sqrt(max(0.0, 1.0 - z * z))
        theta = golden * i
        dirs_local.append(Vector((r * math.cos(theta), r * math.sin(theta), z)))

    n_verts = len(bm.verts)
    ao = np.ones(n_verts, dtype=np.float32)
    cav = np.zeros(n_verts, dtype=np.float32)

    for i, v in enumerate(bm.verts):
        nrm = v.normal.normalized()
        if nrm.length < 0.1:
            nrm = Vector((0, 0, 1))
        up = Vector((0, 0, 1)) if abs(nrm.z) < 0.9 else Vector((1, 0, 0))
        t1 = nrm.cross(up).normalized()
        t2 = nrm.cross(t1).normalized()
        origin = v.co + nrm * 0.005
        occ = 0.0
        w_sum = 0.0
        for dl in dirs_local:
            dw = (t1 * dl.x + t2 * dl.y + nrm * dl.z).normalized()
            hit, _, _, dist = bvh.ray_cast(origin, dw, max_dist)
            w = dl.z
            w_sum += w
            if hit is not None:
                occ += w * (1.0 - (dist / max_dist) ** 0.78)
        ao[i] = max(0.46, 1.0 - (occ / max(1e-5, w_sum)) * 0.68)

        if v.link_edges:
            nb_mean = Vector((0, 0, 0))
            for e in v.link_edges:
                nb_mean += e.other_vert(v).co
            nb_mean /= len(v.link_edges)
            cav[i] = max(-1.0, min(1.0, (v.co - nb_mean).dot(nrm) * 55.0))

    # 4-pass Laplacian smoothing so cloth AO gradients are silky smooth
    for _ in range(4):
        ao_next = ao.copy()
        for i, v in enumerate(bm.verts):
            if v.link_edges:
                nbs = [ao[e.other_vert(v).index] for e in v.link_edges]
                ao_next[i] = 0.50 * ao[i] + 0.50 * (sum(nbs) / len(nbs))
        ao = ao_next

    bm.free()
    return ao, cav


def bake_vertex_color_ao(mesh_obj, ao_arr, cav_arr, is_robe=True):
    me = mesh_obj.data
    while me.color_attributes:
        me.color_attributes.remove(me.color_attributes[0])
    ca = me.color_attributes.new(name="Col", type="BYTE_COLOR", domain="CORNER")

    v_shd = np.ones((len(me.vertices), 4), dtype=np.float32)
    for i, v in enumerate(me.vertices):
        a = float(ao_arr[i])
        c = float(cav_arr[i])
        mult = np.clip(0.50 + 0.50 * a + 0.06 * c, 0.48, 1.04)
        if is_robe:
            hem = np.clip((0.72 - v.co.z) / 0.72, 0.0, 1.0) * 0.12
            mult *= 1.0 - hem
        v_shd[i] = (mult, mult, mult, 1.0)

    flat = np.empty(len(me.loops) * 4, dtype=np.float32)
    for li, lp in enumerate(me.loops):
        flat[li * 4 : (li + 1) * 4] = v_shd[lp.vertex_index]
    ca.data.foreach_set("color", flat)


def make_seamless_tinted_fabric_png(diff_src, out_png, target_srgb):
    rgba = load_np_image(diff_src, 512, 512)
    lum = 0.299 * rgba[:, :, 0] + 0.587 * rgba[:, :, 1] + 0.114 * rgba[:, :, 2]
    weave = np.clip(1.0 + (lum - lum.mean()) * 0.80, 0.84, 1.16)
    col = np.clip(weave[:, :, None] * np.array(target_srgb, dtype=np.float32)[None, None, :], 0.0, 1.0)
    write_png_rgba_or_rgb(col, out_png)
    return out_png


def make_tiled_pbr_material(name, albedo_png, nor_png, rough_png, nor_strength=0.55, double_sided=True, use_vcol=False):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    set_material_opaque(mat, double_sided=double_sided)
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Specular IOR Level"].default_value = 0.20
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_a = nt.nodes.new("ShaderNodeTexImage")
    tex_a.image = bpy.data.images.load(albedo_png, check_existing=True)
    tex_a.image.colorspace_settings.name = "sRGB"
    if use_vcol:
        vc = nt.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Col"
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        nt.links.new(tex_a.outputs["Color"], mix.inputs[6])
        nt.links.new(vc.outputs["Color"], mix.inputs[7])
        nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    else:
        nt.links.new(tex_a.outputs["Color"], bsdf.inputs["Base Color"])

    tex_n = nt.nodes.new("ShaderNodeTexImage")
    tex_n.image = bpy.data.images.load(nor_png, check_existing=True)
    tex_n.image.colorspace_settings.name = "Non-Color"
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.inputs["Strength"].default_value = nor_strength
    nt.links.new(tex_n.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])

    tex_r = nt.nodes.new("ShaderNodeTexImage")
    tex_r.image = bpy.data.images.load(rough_png, check_existing=True)
    tex_r.image.colorspace_settings.name = "Non-Color"
    nt.links.new(tex_r.outputs["Color"], bsdf.inputs["Roughness"])
    return mat


def create_tailored_inner_collar(robe_obj, collar_mat):
    """
    Extract V-neck border from pre-decimated `Gu_MartialRobe`, smooth boundary loops,
    shift inward 6.5mm + upward 8mm, and solidify 2.5mm for a clean Song-Ming inner cotton lapel (`中衣交领`).
    """
    bm = bmesh.new()
    bm.from_mesh(robe_obj.data)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()

    del_f = []
    for f in bm.faces:
        c = f.calc_center_median()
        # Clean Song-Ming V-neck inner cotton collar band
        v_half_w = 0.048 + max(0.0, (c.z - 1.30) / 0.19) * 0.052
        in_collar = (1.30 < c.z < 1.505) and (c.y < 0.025) and (abs(c.x) < v_half_w)
        if not in_collar:
            del_f.append(f)
    bmesh.ops.delete(bm, geom=del_f, context="FACES")

    for _ in range(4):
        moves = {}
        for v in bm.verts:
            if v.link_edges:
                avg = Vector((0, 0, 0))
                for e in v.link_edges:
                    avg += e.other_vert(v).co
                avg /= len(v.link_edges)
                moves[v] = v.co.lerp(avg, 0.45)
        for v, nc in moves.items():
            v.co = nc

    for v in bm.verts:
        neck_c = Vector((0.0, -0.028, v.co.z))
        to_neck = neck_c - v.co
        to_neck.z = 0.0
        if to_neck.length > 1e-4:
            v.co += to_neck.normalized() * 0.0085
        v.co.z += 0.0095

    bm.normal_update()
    me = bpy.data.meshes.new("Gu_InnerCollarMesh")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new("Gu_InnerCollar", me)
    bpy.context.scene.collection.objects.link(obj)

    sol = obj.modifiers.new("SolidCollar", "SOLIDIFY")
    sol.thickness = 0.0025
    sol.offset = -1.0
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier="SolidCollar")

    for p in obj.data.polygons:
        p.use_smooth = True
    assign_smooth_garment_uvs(obj, scale_meters=4.2)
    obj.data.materials.append(collar_mat)
    return obj


def create_leather_bracers(mat_leather, mat_bronze):
    objs = []
    for sgn, tag in ((1.0, "L"), (-1.0, "R")):
        p_elbow = Vector((sgn * 0.422, -0.048, 1.175))
        p_wrist = Vector((sgn * 0.558, -0.066, 1.042))
        axis = (p_wrist - p_elbow).normalized()
        bm = bmesh.new()
        segs, rings = 24, 8
        u_ax = axis.cross(Vector((0, 1, 0))).normalized()
        v_ax = axis.cross(u_ax).normalized()
        grid = []
        for ri in range(rings + 1):
            t = ri / rings
            center = p_elbow.lerp(p_wrist, t)
            rx = 0.048 * (1.0 - t) + 0.034 * t
            ry = 0.044 * (1.0 - t) + 0.031 * t
            ring_v = []
            for si in range(segs):
                ang = (si / segs) * math.tau
                ring_v.append(bm.verts.new(center + u_ax * (math.cos(ang) * rx) + v_ax * (math.sin(ang) * ry)))
            grid.append(ring_v)
        for ri in range(rings):
            for si in range(segs):
                sn = (si + 1) % segs
                bm.faces.new((grid[ri][si], grid[ri][sn], grid[ri + 1][sn], grid[ri + 1][si]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        me = bpy.data.meshes.new(f"Bracer_{tag}_Mesh")
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(f"Bracer_{tag}", me)
        bpy.context.scene.collection.objects.link(ob)
        sol = ob.modifiers.new("Solid", "SOLIDIFY")
        sol.thickness = 0.0038
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier="Solid")
        for p in ob.data.polygons:
            p.use_smooth = True
        assign_smooth_garment_uvs(ob, scale_meters=3.5)
        ob.data.materials.append(mat_leather)
        objs.append(ob)

        for t_ring, r_scale in ((0.04, 1.03), (0.96, 1.04)):
            c_pos = p_elbow.lerp(p_wrist, t_ring)
            rx = (0.048 * (1.0 - t_ring) + 0.034 * t_ring) * r_scale
            bpy.ops.mesh.primitive_torus_add(
                major_radius=rx, minor_radius=0.0028, major_segments=24, minor_segments=8, location=c_pos
            )
            ring_ob = bpy.context.active_object
            ring_ob.name = f"BracerRing_{tag}_{t_ring:.2f}"
            ring_ob.rotation_euler = axis.to_track_quat("Z", "Y").to_euler()
            apply_all_transforms(ring_ob)
            for p in ring_ob.data.polygons:
                p.use_smooth = True
            ring_ob.data.materials.append(mat_bronze)
            objs.append(ring_ob)
    return objs


def build_enhanced_eye_texture(orig_eye_img, out_png):
    """Enhance `Image_6` sclera warmth & rich dark-chestnut Wuxia iris with subtle upper-lid soft shading."""
    w, h = orig_eye_img.size
    px = np.flipud(np.array(orig_eye_img.pixels[:], dtype=np.float32).reshape((h, w, 4))).copy()
    yy, xx = np.mgrid[0:h, 0:w]
    u = (xx + 0.5) / w
    v = 1.0 - (yy + 0.5) / h  # v=1 top, v=0 bottom
    r = np.sqrt((u - 0.5) ** 2 + (v - 0.5) ** 2)

    # Warm clean sclera outside r > 0.185 (original was 0.63 grey)
    sclera_mask = np.clip((r - 0.175) / 0.025, 0.0, 1.0)
    warm_sclera = np.clip(px[:, :, :3] * np.array([1.28, 1.24, 1.18])[None, None, :], 0.0, 0.88)

    # Rich dark-chestnut East Asian iris in r in [0.065 .. 0.185] with dark limbal ring
    iris_ring = np.clip((0.185 - r) / 0.022, 0.0, 1.0) * np.clip((r - 0.062) / 0.020, 0.0, 1.0)
    limbal = np.exp(-(((r - 0.174) / 0.018) ** 2))
    lower_amber = np.clip((0.50 - v) / 0.16, 0.0, 1.0) * iris_ring
    iris_col = px[:, :, :3] * np.array([1.15, 0.92, 0.76])[None, None, :]
    iris_col = iris_col + lower_amber[:, :, None] * np.array([0.11, 0.055, 0.02])[None, None, :]
    iris_col = iris_col * (1.0 - 0.55 * limbal[:, :, None])

    rgb = iris_col * (1.0 - sclera_mask[:, :, None]) + warm_sclera * sclera_mask[:, :, None]
    # Keep deep black pupil core (r < 0.072)
    pupil_w = np.clip((0.075 - r) / 0.016, 0.0, 1.0)
    rgb = rgb * (1.0 - pupil_w[:, :, None]) + np.array([0.025, 0.025, 0.030])[None, None, :] * pupil_w[:, :, None]

    # Subtle upper-eyelid ambient shadow across top of eye + crisp upper-left sun corneal catchlight
    lid_shd = 1.0 - np.clip((v - 0.54) / 0.22, 0.0, 1.0) * 0.26
    rgb = np.clip(rgb * lid_shd[:, :, None], 0.0, 1.0)
    hl_r = np.sqrt((u - 0.455) ** 2 + (v - 0.548) ** 2)
    hl_w = np.clip((0.026 - hl_r) / 0.012, 0.0, 1.0) * 0.88
    rgb = rgb * (1.0 - hl_w[:, :, None]) + np.array([0.96, 0.95, 0.92])[None, None, :] * hl_w[:, :, None]

    out_rgba = np.concatenate([rgb, np.ones((h, w, 1), dtype=np.float32)], axis=-1)
    write_png_rgba_or_rgb(out_rgba, out_png)
    return out_png


def build_character(combat_sword_drawn=False, out_glb_path=""):
    clear_scene()

    robe_tile_png = make_seamless_tinted_fabric_png(
        f"{PH_DIR}/denim_fabric_05_Diffuse.png",
        f"{OUT_DIR}/tile_robe_ink_celadon.png",
        (0.240, 0.332, 0.352),  # Muted Ink-Celadon (墨青灰)
    )
    sash_tile_png = make_seamless_tinted_fabric_png(
        f"{PH_DIR}/denim_fabric_05_Diffuse.png",
        f"{OUT_DIR}/tile_sash_slate.png",
        (0.130, 0.168, 0.190),  # Deep 玄青 slate sash
    )
    collar_tile_png = make_seamless_tinted_fabric_png(
        f"{PH_DIR}/denim_fabric_05_Diffuse.png",
        f"{OUT_DIR}/tile_collar_offwhite.png",
        (0.85, 0.82, 0.76),     # Warm unbleached Song-Ming inner cotton lapel
    )
    leather_tile_png = make_seamless_tinted_fabric_png(
        f"{PH_DIR}/fabric_leather_02_Diffuse.png",
        f"{OUT_DIR}/tile_dark_leather.png",
        (0.155, 0.130, 0.112),
    )

    mat_robe = make_tiled_pbr_material(
        "Mat_GuRobe", robe_tile_png, f"{PH_DIR}/denim_fabric_05_nor_gl.png", f"{PH_DIR}/denim_fabric_05_Rough.png", 0.48, True, True
    )
    mat_sash = make_tiled_pbr_material(
        "Mat_GuSash", sash_tile_png, f"{PH_DIR}/denim_fabric_05_nor_gl.png", f"{PH_DIR}/denim_fabric_05_Rough.png", 0.55, True, True
    )
    mat_collar = make_tiled_pbr_material(
        "Mat_GuInnerCollar", collar_tile_png, f"{PH_DIR}/denim_fabric_05_nor_gl.png", f"{PH_DIR}/denim_fabric_05_Rough.png", 0.35, True, False
    )
    mat_leather = make_tiled_pbr_material(
        "Mat_GuLeather", leather_tile_png, f"{PH_DIR}/fabric_leather_02_nor_gl.png", f"{PH_DIR}/fabric_leather_02_Rough.png", 0.78, False, False
    )

    mat_bronze = bpy.data.materials.new("Mat_AntiqueBronze")
    mat_bronze.use_nodes = True
    set_material_opaque(mat_bronze, double_sided=False)
    bsdf_b = mat_bronze.node_tree.nodes.get("Principled BSDF")
    bsdf_b.inputs["Base Color"].default_value = (0.34, 0.27, 0.17, 1.0)
    bsdf_b.inputs["Metallic"].default_value = 0.86
    bsdf_b.inputs["Roughness"].default_value = 0.36

    # ── 1. Marvelous-Designer Martial Robe & Sash (`brand_onart`, CC-BY 4.0) ───────────
    sam_meshes = import_glb_objects(f"{TOP_DIR}/05_samurai_whiterobe_382k.glb")
    sam_by_name = {o.name: o for o in sam_meshes}
    o5, o6, o8 = sam_by_name["Object_5"], sam_by_name["Object_6"], sam_by_name["Object_8"]
    for extra in sam_meshes:
        if extra not in (o5, o6, o8):
            bpy.data.objects.remove(extra, do_unlink=True)

    bpy.ops.object.select_all(action="DESELECT")
    o5.select_set(True)
    o6.select_set(True)
    bpy.context.view_layer.objects.active = o5
    bpy.ops.object.join()
    robe = o5
    robe.name = "Gu_MartialRobe"
    sash = o8
    sash.name = "Gu_WaistSash"

    s_sam = 1.74 / 83.351
    for ob in (robe, sash):
        ob.scale = (s_sam, s_sam, s_sam)
        apply_all_transforms(ob)

    # Extract clean inner collar BEFORE decimating robe so topology is dense & smooth!
    inner_collar = create_tailored_inner_collar(robe, mat_collar)

    for ob, dec_ratio in ((robe, 0.32), (sash, 0.40)):
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0002)
        if ob == robe:
            for v in bm.verts:
                ax = abs(v.co.x)
                if ax > 0.43 and v.co.z > 0.90:
                    sgn = 1.0 if v.co.x > 0 else -1.0
                    t = min(1.0, (ax - 0.43) / 0.15)
                    u = min(0.76, max(0.0, (ax - 0.422) / (0.558 - 0.422)))
                    center = Vector((
                        sgn * (0.422 + u * (0.558 - 0.422)),
                        -0.048 + u * (-0.066 + 0.048),
                        1.175 + u * (1.042 - 1.175),
                    ))
                    if ax > 0.520:
                        v.co.x = sgn * 0.520
                    delta = v.co - center
                    max_r = 0.050 * (1.0 - t) + 0.021 * t
                    if delta.length > max_r:
                        v.co = center + delta.normalized() * max_r
        bm.normal_update()
        bm.to_mesh(ob.data)
        bm.free()

        dec = ob.modifiers.new("Dec", "DECIMATE")
        dec.ratio = dec_ratio
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier="Dec")
        for p in ob.data.polygons:
            p.use_smooth = True
        assign_smooth_garment_uvs(ob, scale_meters=3.2)

    robe_ao, robe_cav = compute_bvh_ao_and_cavity(robe, rays=24, max_dist=0.26)
    sash_ao, sash_cav = compute_bvh_ao_and_cavity(sash, rays=24, max_dist=0.22)
    bake_vertex_color_ao(robe, robe_ao, robe_cav, is_robe=True)
    bake_vertex_color_ao(sash, sash_ao, sash_cav, is_robe=False)

    robe.data.materials.clear()
    robe.data.materials.append(mat_robe)
    sash.data.materials.clear()
    sash.data.materials.append(mat_sash)

    # ── 2. Youthful East Asian Male Head, Hands & Centered Brown Eyes (`creator4241`, CC-BY 4.0) ──
    monk_meshes = import_glb_objects(f"{TOP_DIR}/01_monk_143likes.glb")
    m_map = {o.name: o for o in monk_meshes}
    man = m_map["man001_man_0"]
    eye_iris = m_map["Object002_eye_0"]
    for extra in monk_meshes:
        if extra not in (man, eye_iris):
            bpy.data.objects.remove(extra, do_unlink=True)

    s_monk = 0.01088
    offset_monk = Vector((0.0, 0.0215, 0.008))
    for ob in (man, eye_iris):
        ob.scale = (s_monk, s_monk, s_monk)
        apply_all_transforms(ob)
        ob.location = offset_monk
        apply_all_transforms(ob)

    bm = bmesh.new()
    bm.from_mesh(man.data)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()

    # Keep full head + neck + upper clavicle chest (`z > 1.24` & `|x| < 0.175`) + hands/wrists (`|x| > 0.42`)
    to_del = []
    for v in bm.verts:
        x, y, z = v.co.x, v.co.y, v.co.z
        ax = abs(x)
        keep_head_chest = (z > 1.24) and (ax < 0.175) and (y < 0.075)
        keep_forearm_hand = (ax > 0.42) and (z > 1.26)
        if not (keep_head_chest or keep_forearm_hand):
            to_del.append(v)
    bmesh.ops.delete(bm, geom=to_del, context="VERTS")
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    bm.normal_update()

    # Remove wrist stump cap faces (normal pointing mostly inward along -sgn*X near |x| ~ 0.543)
    # and extrude open wrist boundary 3 rings inward (11 cm) so a seamless skin forearm sits deep inside each bracer!
    cap_faces = []
    for f in bm.faces:
        c = f.calc_center_median()
        if abs(c.x) > 0.40 and abs(c.x) < 0.552 and c.z > 1.26:
            sgn = 1.0 if c.x > 0 else -1.0
            if f.normal.x * sgn < -0.55:
                cap_faces.append(f)
    if cap_faces:
        bmesh.ops.delete(bm, geom=cap_faces, context="FACES")

    for sgn in (1.0, -1.0):
        wrist_edges = [
            e for e in bm.edges
            if e.is_boundary
            and e.verts[0].co.x * sgn > 0.48
            and e.verts[0].co.x * sgn < 0.565
            and e.verts[0].co.z > 1.26
        ]
        cur_edges = wrist_edges
        for step_i in range(3):
            if not cur_edges:
                break
            ret = bmesh.ops.extrude_edge_only(bm, edges=cur_edges)
            geom = ret["geom"]
            ext_verts = [ele for ele in geom if isinstance(ele, bmesh.types.BMVert)]
            cur_edges = [ele for ele in geom if isinstance(ele, bmesh.types.BMEdge)]
            for v in ext_verts:
                v.co.x -= sgn * 0.038  # 3 * 3.8 cm = 11.4 cm forearm extension!
                # Gently taper toward forearm axis (-0.1562, 1.3955) so it never pokes outside bracer
                arm_c = Vector((v.co.x, -0.1562, 1.3955))
                v.co = arm_c + (v.co - arm_c) * 0.90

    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    bm.normal_update()

    # Push ONLY outer lateral chest edges (`|x| > 0.085` or `z < 1.30`) slightly inward so robe outer cloth never clips,
    # while keeping central V-neck skin (`|x| <= 0.080, z >= 1.31`) proud & naturally lit!
    for v in bm.verts:
        if abs(v.co.x) < 0.19 and v.co.z < 1.38:
            if abs(v.co.x) > 0.082 or v.co.z < 1.305:
                t_in = min(1.0, max((abs(v.co.x) - 0.082) / 0.05, (1.305 - v.co.z) / 0.05))
                v.co -= v.normal * (0.007 * t_in)

    # Youthful 22yo Wuxia face proportions:
    # (a) Smooth out 50yo nasolabial cheek folds & under-eye bags
    cheek_verts = [
        v for v in bm.verts
        if 0.016 < abs(v.co.x) < 0.068 and -0.146 < v.co.y < -0.088 and 1.540 < v.co.z < 1.612
    ]
    for _ in range(4):
        moves = {}
        for v in cheek_verts:
            if v.link_edges:
                avg = Vector((0, 0, 0))
                for e in v.link_edges:
                    avg += e.other_vert(v).co
                avg /= len(v.link_edges)
                moves[v] = v.co.lerp(avg, 0.48)
        for v, new_co in moves.items():
            v.co = new_co

    # (b) Open upper eyelids (+2.2mm) & lower eyelids (-0.7mm) slightly + lift sword-brows (+3.5mm) for clear, spirited gaze!
    for v in bm.verts:
        ax = abs(v.co.x)
        if 0.016 < ax < 0.048 and -0.142 < v.co.y < -0.115 and 1.619 < v.co.z < 1.632:
            ex = math.exp(-(((ax - 0.0305) / 0.0115) ** 2))
            v.co.z += 0.0022 * ex
        elif 0.018 < ax < 0.046 and -0.140 < v.co.y < -0.116 and 1.608 < v.co.z <= 1.618:
            ex = math.exp(-(((ax - 0.0305) / 0.0110) ** 2))
            v.co.z -= 0.0007 * ex
        if 0.020 < ax < 0.064 and -0.148 < v.co.y < -0.098 and 1.632 < v.co.z < 1.666:
            wx = math.exp(-(((ax - 0.045) / 0.016) ** 2))
            wz = math.exp(-(((v.co.z - 1.644) / 0.014) ** 2))
            v.co.z += 0.0035 * wx * wz

    # Rotate forearm+wrist+hand around TRUE T-pose wrist `(sgn*0.562, -0.1562, 1.3955)`
    # directly onto A-pose bracer cuff `(sgn*0.556, -0.066, 1.044)` aligned with `(p_wrist - p_elbow)`!
    for sgn in (1.0, -1.0):
        arm_verts = [v for v in bm.verts if v.co.x * sgn > 0.35 and v.co.z < 1.48]
        if not arm_verts:
            continue

        # Natural relaxed finger adduction + curl in horizontal T-pose space
        for v in arm_verts:
            ax = abs(v.co.x)
            if ax > 0.628:
                f = min(1.0, (ax - 0.628) / 0.108)
                # Gently bring splayed fingers 22% closer to middle-finger Y (-0.156)
                if v.co.y > -0.195:  # exclude thumb (thumb sits more anterior -Y)
                    v.co.y = -0.156 + (v.co.y + 0.156) * (1.0 - 0.24 * f)
                is_sword_hand = combat_sword_drawn and (sgn < 0)
                curl_ang = math.radians(74.0 if is_sword_hand else 34.0) * (f ** 1.22)
                knuckle_piv = Vector((sgn * 0.630, v.co.y, 1.392))
                rot_c = Matrix.Rotation(sgn * curl_ang, 3, "Y")
                v.co = knuckle_piv + rot_c @ (v.co - knuckle_piv)

        src_wrist = Vector((sgn * 0.562, -0.1562, 1.3955))
        dst_wrist = Vector((sgn * 0.555, -0.066, 1.045))
        p_elbow = Vector((sgn * 0.422, -0.048, 1.175))
        p_wrist = Vector((sgn * 0.558, -0.066, 1.042))
        src_dir = Vector((sgn * 1.0, 0.0, 0.0))
        dst_dir = (p_wrist - p_elbow).normalized()
        rot_align = src_dir.rotation_difference(dst_dir).to_matrix()
        for v in arm_verts:
            v.co = dst_wrist + (rot_align @ (v.co - src_wrist)) * 0.96

    # CRITICAL: Do NOT call recalc_face_normals on `man` (it flips open neck shells!).
    # Only fix any newly extruded forearm faces whose radial normal points inward toward forearm axis:
    p_elb_l, p_wri_l = Vector((0.422, -0.048, 1.175)), Vector((0.558, -0.066, 1.042))
    p_elb_r, p_wri_r = Vector((-0.422, -0.048, 1.175)), Vector((-0.558, -0.066, 1.042))
    bm.normal_update()
    flip_arm_faces = []
    for f in bm.faces:
        c = f.calc_center_median()
        if abs(c.x) > 0.38 and abs(c.x) < 0.565 and c.z < 1.25:
            pa, pb = (p_elb_l, p_wri_l) if c.x > 0 else (p_elb_r, p_wri_r)
            ab = pb - pa
            t = max(0.0, min(1.0, (c - pa).dot(ab) / ab.length_squared))
            radial = c - (pa + ab * t)
            if radial.dot(f.normal) < 0.0:
                flip_arm_faces.append(f)
    if flip_arm_faces:
        bmesh.ops.reverse_faces(bm, faces=flip_arm_faces)
    bm.normal_update()
    bm.to_mesh(man.data)
    bm.free()
    for p in man.data.polygons:
        p.use_smooth = True

    man.name = "Gu_HeadAndHands"
    eye_iris.name = "Gu_EyesIris"

    # Rebuild Skin Material cleanly: OPAQUE, Metallic=0.0 strictly (disconnect Image_11 B=1.0!), Roughness=0.55, Normal=0.16
    for m in man.data.materials:
        if m and m.use_nodes:
            set_material_opaque(m, double_sided=False)
            nt = m.node_tree
            img_base = None
            img_norm = None
            for n in nt.nodes:
                if n.type == "TEX_IMAGE" and n.image:
                    if n.image.colorspace_settings.name == "sRGB" or "10" in n.image.name:
                        img_base = n.image
                    elif "12" in n.image.name:
                        img_norm = n.image
            if img_base:
                nt.nodes.clear()
                out = nt.nodes.new("ShaderNodeOutputMaterial")
                bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
                bsdf.inputs["Metallic"].default_value = 0.0
                bsdf.inputs["Roughness"].default_value = 0.54
                bsdf.inputs["Specular IOR Level"].default_value = 0.28
                nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

                ta = nt.nodes.new("ShaderNodeTexImage")
                ta.image = img_base
                ta.image.colorspace_settings.name = "sRGB"
                nt.links.new(ta.outputs["Color"], bsdf.inputs["Base Color"])

                if img_norm:
                    tn = nt.nodes.new("ShaderNodeTexImage")
                    tn.image = img_norm
                    tn.image.colorspace_settings.name = "Non-Color"
                    nm = nt.nodes.new("ShaderNodeNormalMap")
                    nm.inputs["Strength"].default_value = 0.16
                    nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
                    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])

    # Planar-map `eye_iris` front hemisphere dead-center onto true palpebral fissure `cz=1.6152`!
    me_eye = eye_iris.data
    if not me_eye.uv_layers:
        me_eye.uv_layers.new(name="UVMap")
    eye_uv = me_eye.uv_layers.active.data
    for poly in me_eye.polygons:
        poly.use_smooth = True
        for li in poly.loop_indices:
            co = me_eye.vertices[me_eye.loops[li].vertex_index].co
            cx = 0.0306 if co.x >= 0.0 else -0.0306
            cz = 1.6152
            # Natural expressive East Asian iris scale (~6.8mm radius -> 0.18 UV units => 26.2 UV/m)
            u = 0.50 + max(-0.42, min(0.42, (co.x - cx) * 26.2))
            v = 0.50 + max(-0.42, min(0.42, (co.z - cz) * 26.2))
            eye_uv[li].uv = (u, v)

    # Blend eyeball normals toward forward-up `(0, -0.92, +0.39)` so recessed lower sclera receives warm key light
    fwd_up = Vector((0.0, -0.92, 0.39)).normalized()
    custom_nrms = []
    for v in me_eye.vertices:
        vn = v.normal.normalized()
        custom_nrms.append(vn.lerp(fwd_up, 0.58).normalized())
    me_eye.normals_split_custom_set_from_vertices(custom_nrms)

    orig_eye_im = None
    for m in eye_iris.data.materials:
        if m and m.use_nodes:
            for n in m.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image:
                    orig_eye_im = n.image
                    break
    eye_png = f"{OUT_DIR}/gu_eye_chestnut_v5.png"
    if orig_eye_im:
        build_enhanced_eye_texture(orig_eye_im, eye_png)
        mat_eye = bpy.data.materials.new("Mat_GuEyes")
        mat_eye.use_nodes = True
        set_material_opaque(mat_eye, double_sided=False)
        nt_e = mat_eye.node_tree
        nt_e.nodes.clear()
        out_e = nt_e.nodes.new("ShaderNodeOutputMaterial")
        bsdf_e = nt_e.nodes.new("ShaderNodeBsdfPrincipled")
        bsdf_e.inputs["Metallic"].default_value = 0.0
        bsdf_e.inputs["Roughness"].default_value = 0.04  # Crisp wet corneal specular catchlight!
        bsdf_e.inputs["Specular IOR Level"].default_value = 0.92
        nt_e.links.new(bsdf_e.outputs["BSDF"], out_e.inputs["Surface"])
        te = nt_e.nodes.new("ShaderNodeTexImage")
        te.image = bpy.data.images.load(eye_png, check_existing=False)
        te.image.colorspace_settings.name = "sRGB"
        nt_e.links.new(te.outputs["Color"], bsdf_e.inputs["Base Color"])
        eye_iris.data.materials.clear()
        eye_iris.data.materials.append(mat_eye)

    # ── 3. Fitted Leather Forearm Bracers ──────────────────────────────────────────────
    gear_objs = create_leather_bracers(mat_leather, mat_bronze)

    # ── 4. Sleek Male Wuxia Hair Cards + Temple Sideburns + Nestled Topknot Crown ──────
    hair_meshes = import_glb_objects(f"{PARTS_DIR}/hair_ray2_chambersu.glb")
    h_map = {o.name: o for o in hair_meshes}
    h_scalp = h_map["Ponytail.002_HairFix_0"]
    h_tail = h_map["Ponytail.003_HairFix_0"]
    for extra in hair_meshes:
        if extra not in (h_scalp, h_tail):
            bpy.data.objects.remove(extra, do_unlink=True)

    s_hair = 0.01195
    for ob in (h_scalp, h_tail):
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        for v in bm.verts:
            v.co.x = (v.co.x - 50.0) * s_hair
            v.co.y = (v.co.y + 3.70) * s_hair - 0.040
            v.co.z = (v.co.z - 148.5) * s_hair + 1.620
            # Keep top crown sleek & close-fitted to skull (zero bouffant puffiness!)
            if v.co.z > 1.705:
                v.co.z = 1.705 + (v.co.z - 1.705) * 0.72
            # Sweep ONLY central forehead bangs back (`|x| < 0.050`), preserving natural temple side-locks!
            if v.co.y < -0.072 and v.co.z < 1.696 and abs(v.co.x) < 0.054:
                front_w = min(1.0, (-0.072 - v.co.y) / 0.052)
                center_w = max(0.0, 1.0 - (abs(v.co.x) / 0.054) ** 2)
                lift = (1.696 - v.co.z) * front_w * center_w * 0.92
                v.co.z += lift
                v.co.y += lift * 0.38
        bm.to_mesh(ob.data)
        bm.free()

    h_scalp.name = "Gu_HairScalpCards"
    h_tail.name = "Gu_HairPonytailCards"

    orig_hmat = h_scalp.data.materials[0]
    img_strand_nor = None
    for n in orig_hmat.node_tree.nodes:
        if n.type == "TEX_IMAGE" and n.image and "1" in n.image.name:
            img_strand_nor = n.image

    lum_rgba = load_np_image(f"{PARTS_DIR}/ray2_Image_0.png")
    lum_np = lum_rgba[:, :, 0]
    r_ch = 0.042 + lum_np * 0.092
    g_ch = 0.046 + lum_np * 0.104
    b_ch = 0.055 + lum_np * 0.120
    a_ch = np.clip((lum_np - 0.09) * 1.65, 0.0, 1.0)
    hair_rgba_path = f"{OUT_DIR}/gu_hair_strand_rgba_v5.png"
    write_png_rgba_or_rgb(np.stack([r_ch, g_ch, b_ch, a_ch], axis=-1), hair_rgba_path)

    mat_hair = bpy.data.materials.new("Mat_GuHairCards")
    mat_hair.use_nodes = True
    mat_hair.blend_method = "CLIP"
    mat_hair.alpha_threshold = 0.28
    mat_hair.use_backface_culling = False
    nt = mat_hair.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Roughness"].default_value = 0.42
    bsdf.inputs["Specular IOR Level"].default_value = 0.40
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_ha = nt.nodes.new("ShaderNodeTexImage")
    tex_ha.image = bpy.data.images.load(hair_rgba_path, check_existing=False)
    tex_ha.image.colorspace_settings.name = "sRGB"
    nt.links.new(tex_ha.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex_ha.outputs["Alpha"], bsdf.inputs["Alpha"])

    if img_strand_nor:
        tex_hn = nt.nodes.new("ShaderNodeTexImage")
        tex_hn.image = img_strand_nor
        tex_hn.image.colorspace_settings.name = "Non-Color"
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = 0.65
        nt.links.new(tex_hn.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])

    for ob in (h_scalp, h_tail):
        ob.data.materials.clear()
        ob.data.materials.append(mat_hair)

    # Matte raven-black Scalp Cap: covers cranium + natural male temple sideburns (`鬓角`) in front of ears,
    # while staying cleanly receded above `z > 1.695` across the central forehead!
    mat_scalp = bpy.data.materials.new("Mat_GuHairBase")
    mat_scalp.use_nodes = True
    set_material_opaque(mat_scalp, double_sided=False)
    bsdf_s = mat_scalp.node_tree.nodes.get("Principled BSDF")
    bsdf_s.inputs["Base Color"].default_value = (0.042, 0.046, 0.054, 1.0)
    bsdf_s.inputs["Roughness"].default_value = 0.68
    bsdf_s.inputs["Specular IOR Level"].default_value = 0.18

    bm_cap = bmesh.new()
    bm_cap.from_mesh(man.data)
    del_cap = [
        v for v in bm_cap.verts
        if not (
            (v.co.z > 1.694 and v.co.y > -0.106)
            or (abs(v.co.x) > 0.052 and v.co.z > 1.592 and v.co.y > -0.090)
            or (v.co.z > 1.595 and v.co.y > -0.040)
            or (v.co.z > 1.545 and v.co.y > 0.008)
        )
    ]
    bmesh.ops.delete(bm_cap, geom=del_cap, context="VERTS")
    bm_cap.normal_update()
    for v in bm_cap.verts:
        v.co += v.normal * 0.0008
    me_cap = bpy.data.meshes.new("Gu_ScalpCapMesh")
    bm_cap.to_mesh(me_cap)
    bm_cap.free()
    scalp_cap = bpy.data.objects.new("Gu_ScalpCap", me_cap)
    bpy.context.scene.collection.objects.link(scalp_cap)
    for p in scalp_cap.data.polygons:
        p.use_smooth = True
    scalp_cap.data.materials.append(mat_scalp)

    # Sleek Nestled Song-Ming Antique-Bronze Hair Crown (`束发乌铜小冠`) & Hairpin right at the real ponytail gather!
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=28, radius=0.024, depth=0.025, end_fill_type="TRIFAN", location=(0.0, 0.036, 1.712)
    )
    crown = bpy.context.active_object
    crown.name = "Gu_TopknotCrown"
    crown.rotation_euler = (math.radians(-32.0), 0.0, 0.0)
    apply_all_transforms(crown)
    for p in crown.data.polygons:
        p.use_smooth = True
    crown.data.materials.append(mat_bronze)

    bpy.ops.mesh.primitive_cylinder_add(
        vertices=12, radius=0.0026, depth=0.112, end_fill_type="TRIFAN", location=(0.0, 0.036, 1.714)
    )
    pin = bpy.context.active_object
    pin.name = "Gu_Hairpin"
    pin.rotation_euler = (0.0, math.radians(90.0), 0.0)
    apply_all_transforms(pin)
    for p in pin.data.polygons:
        p.use_smooth = True
    pin.data.materials.append(mat_bronze)

    # ── 5. Tall Weathered Black Leather Martial Boots (`unwave`, CC-BY 4.0) ────────────
    boot_meshes = import_glb_objects(f"{PARTS_DIR}/boots_top1.glb")
    b_map = {o.name: o for o in boot_meshes}
    boot_r_src = b_map["Cube.004_kirza_0"]
    for extra in boot_meshes:
        if extra != boot_r_src:
            bpy.data.objects.remove(extra, do_unlink=True)

    s_boot = 0.0084
    bm = bmesh.new()
    bm.from_mesh(boot_r_src.data)
    for v in bm.verts:
        v.co.x = (v.co.x + 8.5) * s_boot
        v.co.y = (v.co.y - 2.0) * s_boot
        v.co.z = (v.co.z + 0.08) * s_boot
        if v.co.z > 0.10:
            t = min(1.0, (v.co.z - 0.10) / 0.18)
            v.co.x *= 1.0 - 0.38 * t
            v.co.y *= 1.0 - 0.38 * t
    bm.to_mesh(boot_r_src.data)
    bm.free()
    for m in boot_r_src.data.materials:
        if m:
            set_material_opaque(m, double_sided=False)

    boot_r = boot_r_src
    boot_r.name = "Gu_Boot_R"
    boot_r.location = (-0.142, -0.012, 0.0)
    apply_all_transforms(boot_r)

    boot_l = boot_r_src.copy()
    boot_l.data = boot_r_src.data.copy()
    boot_l.name = "Gu_Boot_L"
    bpy.context.scene.collection.objects.link(boot_l)
    bm = bmesh.new()
    bm.from_mesh(boot_l.data)
    for v in bm.verts:
        v.co.x = -v.co.x
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(boot_l.data)
    bm.free()

    # ── 6. Ancient Chinese Bronze Lozenge Jian & Scabbard (`Johanes Chendra`, CC-BY 4.0) ──
    sword_meshes = import_glb_objects(f"{PARTS_DIR}/chinese_sword_chendra.glb")
    sw_map = {o.name: o for o in sword_meshes}
    sword_ob = sw_map["Sword_Sword_0"]
    scab_ob = sw_map["Scabbard_Scabbard_0"]
    for m_ob in (sword_ob, scab_ob):
        for m in m_ob.data.materials:
            if m:
                set_material_opaque(m, double_sided=False)

    def align_along_z(obj, p_top_hint, target_len):
        vv = np.array([tuple(v.co) for v in obj.data.vertices], dtype=np.float64)
        c = vv.mean(axis=0)
        _, _, vt = np.linalg.svd(vv - c, full_matrices=False)
        ax1 = Vector(vt[0]).normalized()
        if ax1.dot(Vector(p_top_hint) - Vector(c)) < 0:
            ax1 = -ax1
        ax2 = Vector(vt[1]).normalized()
        ax3 = ax1.cross(ax2).normalized()
        ax2 = ax3.cross(ax1).normalized()
        rot_m = Matrix((ax2, ax3, ax1)).to_4x4()
        proj = (vv - c) @ np.array([ax1.x, ax1.y, ax1.z])
        sc = target_len / max(1e-5, float(proj.max() - proj.min()))
        top_z = float(proj.max()) * sc
        bm_w = bmesh.new()
        bm_w.from_mesh(obj.data)
        for v in bm_w.verts:
            p = rot_m @ (v.co - Vector(c)) * sc
            p.z -= top_z
            v.co = p
        bmesh.ops.recalc_face_normals(bm_w, faces=bm_w.faces)
        bm_w.to_mesh(obj.data)
        bm_w.free()

    align_along_z(sword_ob, (-0.144, 0.001, 0.208), 1.00)
    bm_s = bmesh.new()
    bm_s.from_mesh(sword_ob.data)
    for v in bm_s.verts:
        v.co.z += 0.132  # Grip center at (0,0,0), pommel +0.132, blade tip -0.868
    bm_s.to_mesh(sword_ob.data)
    bm_s.free()

    align_along_z(scab_ob, (-0.146, -0.078, 0.052), 0.85)

    scab_ob.name = "Gu_BackScabbard"
    back_rot = Matrix.Rotation(math.radians(-4.0), 4, "X") @ Matrix.Rotation(math.radians(-26.0), 4, "Y")
    scab_ob.matrix_world = Matrix.Translation((-0.078, 0.118, 1.420)) @ back_rot
    apply_all_transforms(scab_ob)

    sword_ob.name = "Gu_JianSword"
    if not combat_sword_drawn:
        sword_ob.matrix_world = Matrix.Translation((-0.078, 0.118, 1.420)) @ back_rot @ Matrix.Translation((0.0, 0.0, 0.078))
        apply_all_transforms(sword_ob)
    else:
        # Grip seated cleanly inside curled RightHand fingers `(-0.614, -0.086, 0.988)`,
        # blade extending diagonally forward-right so full 1.00m Jian reads clearly inside 400x400 frame!
        r_palm = Vector((-0.614, -0.086, 0.988))
        blade_dir = Vector((-0.24, -0.92, 0.30)).normalized()
        sword_z = -blade_dir
        sword_x = Vector((0, 0, 1)).cross(sword_z).normalized()
        sword_y = sword_z.cross(sword_x).normalized()
        basis4 = Matrix((sword_x, sword_y, sword_z)).transposed().to_4x4()
        sword_ob.matrix_world = Matrix.Translation(r_palm) @ basis4
        apply_all_transforms(sword_ob)

    # ── 7. Unified Humanoid Armature & Coherent Multi-Layer Skinning ───────────────────
    arm_data = bpy.data.armatures.new("GuArmature")
    arm_obj = bpy.data.objects.new("GuArmature", arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def add_bone(name, head, tail, parent=None, connect=False):
        b = eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent:
            b.parent = eb[parent]
            b.use_connect = connect
        return b

    add_bone("Hips", (0.0, -0.015, 0.96), (0.0, -0.015, 1.08))
    add_bone("Spine1", (0.0, -0.015, 1.08), (0.0, -0.018, 1.20), "Hips", True)
    add_bone("Spine2", (0.0, -0.018, 1.20), (0.0, -0.020, 1.32), "Spine1", True)
    add_bone("Spine3", (0.0, -0.020, 1.32), (0.0, -0.022, 1.43), "Spine2", True)
    add_bone("Neck", (0.0, -0.022, 1.43), (0.0, -0.028, 1.52), "Spine3", True)
    add_bone("Head", (0.0, -0.028, 1.52), (0.0, -0.032, 1.74), "Neck", True)
    add_bone("Eye_L", (0.0302, -0.1172, 1.620), (0.0302, -0.142, 1.620), "Head", False)
    add_bone("Eye_R", (-0.0302, -0.1172, 1.620), (-0.0302, -0.142, 1.620), "Head", False)
    add_bone("Ponytail1", (0.0, 0.042, 1.71), (0.0, 0.088, 1.55), "Head", False)
    add_bone("Ponytail2", (0.0, 0.088, 1.55), (0.0, 0.112, 1.38), "Ponytail1", True)

    for sgn, side in ((1.0, "Left"), (-1.0, "Right")):
        add_bone(f"{side}Shoulder", (sgn * 0.052, -0.022, 1.395), (sgn * 0.155, -0.026, 1.372), "Spine3", False)
        add_bone(f"{side}Arm", (sgn * 0.155, -0.026, 1.372), (sgn * 0.422, -0.048, 1.175), f"{side}Shoulder", True)
        add_bone(f"{side}ForeArm", (sgn * 0.422, -0.048, 1.175), (sgn * 0.558, -0.066, 1.042), f"{side}Arm", True)
        add_bone(f"{side}Hand", (sgn * 0.558, -0.066, 1.042), (sgn * 0.655, -0.082, 0.950), f"{side}ForeArm", True)

        add_bone(f"{side}UpLeg", (sgn * 0.105, -0.015, 0.94), (sgn * 0.128, -0.022, 0.51), "Hips", False)
        add_bone(f"{side}Leg", (sgn * 0.128, -0.022, 0.51), (sgn * 0.142, -0.008, 0.09), f"{side}UpLeg", True)
        add_bone(f"{side}Foot", (sgn * 0.142, -0.008, 0.09), (sgn * 0.142, -0.115, 0.025), f"{side}Leg", True)
        add_bone(f"{side}ToeBase", (sgn * 0.142, -0.115, 0.025), (sgn * 0.142, -0.195, 0.015), f"{side}Foot", True)

    bpy.ops.object.mode_set(mode="OBJECT")

    deform_bones = [
        "Hips", "Spine1", "Spine2", "Spine3", "Neck", "Head",
        "LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
        "RightShoulder", "RightArm", "RightForeArm", "RightHand",
        "LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase",
        "RightUpLeg", "RightLeg", "RightFoot", "RightToeBase",
    ]
    seg_data = [
        (bn, np.array(arm_data.bones[bn].head_local, dtype=np.float32), np.array(arm_data.bones[bn].tail_local, dtype=np.float32))
        for bn in deform_bones
    ]

    def skin_soft_mesh(obj, allowed_bones=None):
        active_segs = [s for s in seg_data if (allowed_bones is None or s[0] in allowed_bones)]
        vgs = {bn: obj.vertex_groups.new(name=bn) for bn, _, _ in active_segs}
        co = np.array([tuple(v.co) for v in obj.data.vertices], dtype=np.float32)
        n_v = len(co)
        n_b = len(active_segs)
        dists = np.zeros((n_v, n_b), dtype=np.float32)

        for bi, (bn, a, b) in enumerate(active_segs):
            ab = b - a
            ab_len2 = max(1e-6, float(np.dot(ab, ab)))
            t = np.clip(((co - a) @ ab) / ab_len2, 0.0, 1.0)
            closest = a[None, :] + t[:, None] * ab[None, :]
            d = np.linalg.norm(co - closest, axis=1)
            if "Left" in bn and ("Leg" in bn or "Foot" in bn or "Toe" in bn):
                d += np.maximum(0.0, -co[:, 0] + 0.02) * 0.85
            elif "Right" in bn and ("Leg" in bn or "Foot" in bn or "Toe" in bn):
                d += np.maximum(0.0, co[:, 0] + 0.02) * 0.85
            if ("Arm" in bn or "Hand" in bn) and "Left" in bn:
                d += np.maximum(0.0, 0.14 - co[:, 0]) * 1.4 + np.maximum(0.0, 0.92 - co[:, 2]) * 1.2
            elif ("Arm" in bn or "Hand" in bn) and "Right" in bn:
                d += np.maximum(0.0, 0.14 + co[:, 0]) * 1.4 + np.maximum(0.0, 0.92 - co[:, 2]) * 1.2
            dists[:, bi] = d

        sigma = 0.072
        raw_w = np.exp(-((dists / sigma) ** 2)) + 1e-4 / (dists + 0.02) ** 3
        top4 = np.argsort(raw_w, axis=1)[:, -4:]
        for vi in range(n_v):
            idxs = top4[vi]
            ws = raw_w[vi, idxs]
            ws = ws / np.maximum(1e-8, ws.sum())
            for bi, w in zip(idxs, ws):
                if w > 0.005:
                    vgs[active_segs[bi][0]].add([vi], float(w), "REPLACE")

        obj.parent = arm_obj
        mod = obj.modifiers.new("Armature", "ARMATURE")
        mod.object = arm_obj

    def skin_rigid(obj, bone_name):
        vg = obj.vertex_groups.new(name=bone_name)
        vg.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
        obj.parent = arm_obj
        mod = obj.modifiers.new("Armature", "ARMATURE")
        mod.object = arm_obj

    for soft_ob in [robe, sash, inner_collar, man, boot_l, boot_r]:
        skin_soft_mesh(soft_ob)

    for g_ob in gear_objs:
        if "_L" in g_ob.name:
            skin_soft_mesh(g_ob, allowed_bones={"LeftArm", "LeftForeArm", "LeftHand"})
        else:
            skin_soft_mesh(g_ob, allowed_bones={"RightArm", "RightForeArm", "RightHand"})

    vg_l = eye_iris.vertex_groups.new(name="Eye_L")
    vg_r = eye_iris.vertex_groups.new(name="Eye_R")
    for vi, v in enumerate(eye_iris.data.vertices):
        if v.co.x >= 0.0:
            vg_l.add([vi], 1.0, "REPLACE")
        else:
            vg_r.add([vi], 1.0, "REPLACE")
    eye_iris.parent = arm_obj
    mod_e = eye_iris.modifiers.new("Armature", "ARMATURE")
    mod_e.object = arm_obj

    for head_ob in (h_scalp, scalp_cap, crown, pin):
        skin_rigid(head_ob, "Head")

    vg_h = h_tail.vertex_groups.new(name="Head")
    vg_p1 = h_tail.vertex_groups.new(name="Ponytail1")
    vg_p2 = h_tail.vertex_groups.new(name="Ponytail2")
    for vi, v in enumerate(h_tail.data.vertices):
        z = v.co.z
        if z >= 1.66:
            vg_h.add([vi], 1.0, "REPLACE")
        elif z >= 1.52:
            t = (1.66 - z) / 0.14
            vg_h.add([vi], 1.0 - t, "REPLACE")
            vg_p1.add([vi], t, "REPLACE")
        else:
            t = min(1.0, (1.52 - z) / 0.16)
            vg_p1.add([vi], 1.0 - t, "REPLACE")
            vg_p2.add([vi], t, "REPLACE")
    h_tail.parent = arm_obj
    mod_t = h_tail.modifiers.new("Armature", "ARMATURE")
    mod_t.object = arm_obj

    skin_rigid(scab_ob, "Spine3")
    skin_rigid(sword_ob, "Spine3" if not combat_sword_drawn else "RightHand")

    bpy.ops.export_scene.gltf(
        filepath=out_glb_path,
        export_format="GLB",
        export_texcoords=True,
        export_normals=True,
        export_tangents=True,
        export_vertex_color="ACTIVE",
        export_materials="EXPORT",
        export_skins=True,
        export_yup=True,
    )
    total_tris = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
    print(f"Exported v4 {out_glb_path} ({os.path.getsize(out_glb_path)//1024} KB, polys={total_tris})")


if __name__ == "__main__":
    build_character(combat_sword_drawn=False, out_glb_path=f"{OUT_DIR}/gu_opensource_sheathed_rigged.glb")
    build_character(combat_sword_drawn=True, out_glb_path=f"{OUT_DIR}/gu_opensource_drawn_rigged.glb")
