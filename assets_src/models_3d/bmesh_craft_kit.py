"""
Blender 4.0 Industrial Modeling & Physical Baking Toolkit for 《尘缘问道》 (AB-11 / TA-06).
Provides:
1. Exact Godot <-> Blender coordinate mapping G(x, y, z) where x=Right, y=Up, z=Front(+Z).
2. Clean named PBR material factory (Silk, Linen, Leather, Lacquered Wood, Nephrite Jade, Gilt Bronze, Forged Steel, Skin, Hair).
3. Quad-lofting, Solidify (real wall thickness), Bevel (chamfered structural edges), Catmull-Clark Subdivision, and Surface-Offset helpers.
4. Full-character 3D BVH Ray-Cast Ambient Occlusion (COLOR.r), Dihedral Edge Curvature + Usage Wear (COLOR.g), and Gravity Rain/Dust (COLOR.b) baker.
"""
import math
import bpy
import bmesh
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree


def G(x: float, y: float, z: float) -> Vector:
    """Convert Godot (X_right, Y_up, Z_front) meters to Blender (X_right, Y_back_neg, Z_up) for glTF export_yup=True."""
    return Vector((float(x), -float(z), float(y)))


def G_to_godot(v_bl: Vector) -> tuple[float, float, float]:
    """Convert Blender Vector back to Godot (x, y, z)."""
    return (v_bl.x, v_bl.z, -v_bl.y)


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def ensure_materials() -> dict[str, bpy.types.Material]:
    specs = {
        "mat_skin_face":   ((0.86, 0.74, 0.65, 1.0), 0.0, 0.68),
        "mat_skin_lip":    ((0.73, 0.49, 0.45, 1.0), 0.0, 0.52),
        "mat_skin_body":   ((0.84, 0.72, 0.63, 1.0), 0.0, 0.70),
        "mat_eye_sclera":  ((0.90, 0.91, 0.92, 1.0), 0.0, 0.18),
        "mat_eye_iris":    ((0.20, 0.44, 0.46, 1.0), 0.0, 0.10),
        "mat_eye_pupil":   ((0.03, 0.04, 0.05, 1.0), 0.0, 0.08),
        "mat_eye_spark":   ((0.96, 0.98, 1.00, 1.0), 0.0, 0.05),
        "mat_hair":        ((0.08, 0.09, 0.12, 1.0), 0.0, 0.46),
        "mat_cloth_robe":  ((0.14, 0.25, 0.30, 1.0), 0.0, 0.84),
        "mat_cloth_dark":  ((0.09, 0.15, 0.20, 1.0), 0.0, 0.86),
        "mat_cloth_trim":  ((0.40, 0.54, 0.54, 1.0), 0.0, 0.64),
        "mat_cloth_white": ((0.83, 0.82, 0.78, 1.0), 0.0, 0.82),
        "mat_cloth_red":   ((0.68, 0.19, 0.16, 1.0), 0.0, 0.74),
        "mat_sole_felt":   ((0.80, 0.78, 0.73, 1.0), 0.0, 0.92),
        "mat_leather":     ((0.22, 0.14, 0.09, 1.0), 0.0, 0.52),
        "mat_leather_dark":((0.12, 0.10, 0.09, 1.0), 0.0, 0.48),
        "mat_metal_gilt":  ((0.68, 0.53, 0.25, 1.0), 0.86, 0.30),
        "mat_metal_steel": ((0.75, 0.80, 0.84, 1.0), 0.92, 0.20),
        "mat_jade":        ((0.34, 0.61, 0.56, 1.0), 0.0, 0.26),
        "mat_jade_glow":   ((0.42, 0.78, 0.72, 1.0), 0.0, 0.20),
        "mat_ebony_wood":  ((0.11, 0.09, 0.09, 1.0), 0.0, 0.34),
    }
    mats: dict[str, bpy.types.Material] = {}
    for name, (rgba, met, rough) in specs.items():
        mat = bpy.data.materials.new(name=name)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if bsdf is not None:
            bsdf.inputs["Base Color"].default_value = rgba
            bsdf.inputs["Metallic"].default_value = met
            bsdf.inputs["Roughness"].default_value = rough
        mats[name] = mat
    return mats


def new_mesh_obj(name: str, bm: bmesh.types.BMesh, mat: bpy.types.Material, shade_smooth: bool = True) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    # Generate basic spherical/cylindrical UVs if UV layer absent
    uv_layer = bm.loops.layers.uv.verify()
    for f in bm.faces:
        f.smooth = shade_smooth
        for loop in f.loops:
            gx, gy, gz = G_to_godot(loop.vert.co)
            ang = math.atan2(gx, gz) / (2.0 * math.pi) + 0.5
            loop[uv_layer].uv = (ang, gy)
    mesh = bpy.data.meshes.new(name + "_mesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def add_modifiers(
    obj: bpy.types.Object,
    solidify_thickness: float = 0.0,
    solidify_offset: float = -1.0,
    bevel_width: float = 0.0,
    bevel_segments: int = 2,
    subsurf_levels: int = 0,
) -> bpy.types.Object:
    if solidify_thickness != 0.0:
        mod_s = obj.modifiers.new(name="Solidify", type='SOLIDIFY')
        mod_s.thickness = solidify_thickness
        mod_s.offset = solidify_offset
        mod_s.use_even_offset = True
        mod_s.use_rim = True
    if bevel_width > 0.0:
        mod_b = obj.modifiers.new(name="Bevel", type='BEVEL')
        mod_b.width = bevel_width
        mod_b.segments = bevel_segments
        mod_b.limit_method = 'ANGLE'
        mod_b.angle_limit = math.radians(28.0)
        mod_b.harden_normals = False
    if subsurf_levels > 0:
        mod_sub = obj.modifiers.new(name="Subsurf", type='SUBSURF')
        mod_sub.levels = subsurf_levels
        mod_sub.render_levels = subsurf_levels
        mod_sub.uv_smooth = 'PRESERVE_BOUNDARIES'
    return obj


def create_loft_tube_bm(
    centers_g: list[tuple[float, float, float]],
    radii_xz: list[tuple[float, float]],
    segs: int = 12,
    cap_start: bool = True,
    cap_end: bool = True,
    flatten_back: float = 1.0,
    twist_rad: float = 0.0,
) -> bmesh.types.BMesh:
    """Build a parallel-transport quad-mesh tube in Godot coordinates using bmesh."""
    bm = bmesh.new()
    pts = [G(*c) for c in centers_g]
    n = len(pts)
    rings_verts: list[list[bmesh.types.BMVert]] = []
    prev_right = Vector((1.0, 0.0, 0.0))

    for i in range(n):
        c = pts[i]
        rx, rz = radii_xz[i]
        if i < n - 1 and (pts[i + 1] - c).length > 1e-6:
            tang = (pts[i + 1] - c).normalized()
        elif i > 0 and (c - pts[i - 1]).length > 1e-6:
            tang = (c - pts[i - 1]).normalized()
        else:
            tang = Vector((0.0, 0.0, 1.0))

        if i == 0:
            ref = Vector((0.0, 1.0, 0.0)) if abs(tang.z) > 0.90 else Vector((0.0, 0.0, 1.0))
            right_v = tang.cross(ref).normalized()
        else:
            right_v = prev_right - tang * prev_right.dot(tang)
            if right_v.length < 1e-4:
                right_v = tang.cross(Vector((0.0, 1.0, 0.0))).normalized()
            else:
                right_v.normalize()
        prev_right = right_v
        fwd_v = right_v.cross(tang).normalized()

        t_frac = i / max(1, n - 1)
        rot_ang = twist_rad * t_frac
        ring: list[bmesh.types.BMVert] = []
        for s in range(segs):
            ang = (s / segs) * math.tau + rot_ang
            ca = math.cos(ang)
            sa = math.sin(ang)
            rz_eff = rz * (flatten_back if sa < 0.0 else 1.0)
            pos = c + right_v * (ca * rx) + fwd_v * (sa * rz_eff)
            ring.append(bm.verts.new(pos))
        rings_verts.append(ring)

    for i in range(n - 1):
        r0 = rings_verts[i]
        r1 = rings_verts[i + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))

    if cap_start and len(rings_verts[0]) >= 3:
        c0 = sum((v.co for v in rings_verts[0]), Vector()) / segs
        if n > 1:
            d0 = (pts[1] - pts[0]).normalized()
            c0 -= d0 * min(0.008, (radii_xz[0][0] + radii_xz[0][1]) * 0.22)
        vc0 = bm.verts.new(c0)
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((rings_verts[0][sn], rings_verts[0][s], vc0))

    if cap_end and len(rings_verts[-1]) >= 3:
        c1 = sum((v.co for v in rings_verts[-1]), Vector()) / segs
        if n > 1:
            d1 = (pts[-1] - pts[-2]).normalized()
            c1 += d1 * min(0.008, (radii_xz[-1][0] + radii_xz[-1][1]) * 0.22)
        vc1 = bm.verts.new(c1)
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((rings_verts[-1][s], rings_verts[-1][sn], vc1))

    return bm


def create_grid_surface_bm(grid_g: list[list[tuple[float, float, float]]], closed_u: bool = False) -> bmesh.types.BMesh:
    """Create a clean quad grid surface from 2D array of Godot (x,y,z) points."""
    bm = bmesh.new()
    rows = len(grid_g)
    cols = len(grid_g[0])
    v_grid: list[list[bmesh.types.BMVert]] = []
    for r in range(rows):
        v_row = [bm.verts.new(G(*pt)) for pt in grid_g[r]]
        v_grid.append(v_row)

    u_limit = cols if closed_u else (cols - 1)
    for r in range(rows - 1):
        for c in range(u_limit):
            cn = (c + 1) % cols
            try:
                bm.faces.new((v_grid[r][c], v_grid[r][cn], v_grid[r + 1][cn], v_grid[r + 1][c]))
            except ValueError:
                pass
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    return bm


def create_hair_lock_bm(
    spine_g: list[tuple[float, float, float]],
    out_normals_g: list[tuple[float, float, float]],
    half_widths: list[float],
    thicknesses: list[float],
) -> bmesh.types.BMesh:
    """Create a 6-vertex diamond-crescent volumetric hair clump quad-cage ready for Subsurf Level 2!"""
    bm = bmesh.new()
    n = len(spine_g)
    pts = [G(*p) for p in spine_g]
    outs = [G(*o).normalized() for o in out_normals_g]
    rings: list[list[bmesh.types.BMVert]] = []

    for i in range(n):
        p = pts[i]
        hw = max(0.0012, half_widths[i])
        th = max(0.0010, thicknesses[i])
        if i < n - 1 and (pts[i + 1] - p).length > 1e-6:
            tang = (pts[i + 1] - p).normalized()
        else:
            tang = (p - pts[i - 1]).normalized()
        out_v = outs[i]
        side_v = tang.cross(out_v)
        if side_v.length < 1e-4:
            side_v = Vector((1.0, 0.0, 0.0))
        else:
            side_v.normalize()
        out_v = side_v.cross(tang).normalized()
        if out_v.dot(outs[i]) < 0.0:
            out_v = -out_v
            side_v = -side_v

        # 6-point sculpted hair lock cross-section: sharp left/right edges, arched outer crest, slightly concave inner underside
        ring = [
            bm.verts.new(p - side_v * hw),
            bm.verts.new(p - side_v * (hw * 0.38) + out_v * (th * 0.82)),
            bm.verts.new(p + out_v * th),
            bm.verts.new(p + side_v * (hw * 0.38) + out_v * (th * 0.82)),
            bm.verts.new(p + side_v * hw),
            bm.verts.new(p - out_v * (th * 0.25)),
        ]
        rings.append(ring)

    for i in range(n - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(6):
            sn = (s + 1) % 6
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))

    # Cap root & tip cleanly
    vr = bm.verts.new(pts[0] - (pts[1] - pts[0]).normalized() * 0.004)
    for s in range(6):
        bm.faces.new((rings[0][(s + 1) % 6], rings[0][s], vr))
    vt = bm.verts.new(pts[-1] + (pts[-1] - pts[-2]).normalized() * 0.006)
    for s in range(6):
        bm.faces.new((rings[-1][s], rings[-1][(s + 1) % 6], vt))
    return bm


def realize_and_join(objs: list[bpy.types.Object], target_name: str, wear_zones_g: list[tuple[tuple[float, float, float], float, float]] | None = None, rain_max_y: float = 0.42) -> bpy.types.Object:
    """
    Evaluate all modifiers (Solidify, Bevel, Subsurf, Shrinkwrap), join into a single clean multi-material mesh,
    and bake physical vertex COLOR_0:
      R = 48-ray Hemisphere BVH Ambient Occlusion (contact & crevice shadows)
      G = Convex Dihedral Edge Curvature + Usage Wear Zones (worn edges & hand-rubbed grips)
      B = Vertical Gravity Rain-Dampness & Travel Dust
      A = 1.0
    """
    depsgraph = bpy.context.evaluated_depsgraph_get()
    eval_objs: list[bpy.types.Object] = []
    for o in objs:
        eo = o.evaluated_get(depsgraph)
        new_m = bpy.data.meshes.new_from_object(eo, preserve_all_data_layers=True, depsgraph=depsgraph)
        new_m.transform(o.matrix_world)
        no = bpy.data.objects.new(o.name + "_eval", new_m)
        bpy.context.collection.objects.link(no)
        eval_objs.append(no)
        bpy.data.objects.remove(o, do_unlink=True)

    bpy.ops.object.select_all(action='DESELECT')
    for eo in eval_objs:
        eo.select_set(True)
    bpy.context.view_layer.objects.active = eval_objs[0]
    if len(eval_objs) > 1:
        bpy.ops.object.join()

    joined = bpy.context.view_layer.objects.active
    joined.name = target_name
    mesh: bpy.types.Mesh = joined.data

    # Triangulate cleanly for deterministic BVH & glTF tangents/normals
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.verts.ensure_lookup_table()
    bm.edges.ensure_lookup_table()
    bm.faces.ensure_lookup_table()

    bvh = BVHTree.FromBMesh(bm, epsilon=0.0002)

    # Golden-spiral hemisphere directions (40 rays)
    local_dirs: list[Vector] = []
    num_rays = 40
    golden_angle = math.pi * (3.0 - math.sqrt(5.0))
    for i in range(num_rays):
        z_h = (i + 0.5) / num_rays  # cosine-ish upward bias
        r_h = math.sqrt(max(0.0, 1.0 - z_h * z_h))
        theta = i * golden_angle
        local_dirs.append(Vector((math.cos(theta) * r_h, math.sin(theta) * r_h, z_h)).normalized())

    max_ao_dist = 0.20
    vert_ao = [1.0] * len(bm.verts)
    vert_wear = [0.0] * len(bm.verts)
    vert_rain = [0.0] * len(bm.verts)

    for v in bm.verts:
        nrm = v.normal.normalized()
        if nrm.length < 1e-4:
            nrm = Vector((0.0, -1.0, 0.0))

        # Build tangent frame around nrm
        ref = Vector((1.0, 0.0, 0.0)) if abs(nrm.z) > 0.9 else Vector((0.0, 0.0, 1.0))
        t1 = nrm.cross(ref).normalized()
        t2 = nrm.cross(t1).normalized()

        origin = v.co + nrm * 0.0018
        occ_sum = 0.0
        for ld in local_dirs:
            ray_dir = (t1 * ld.x + t2 * ld.y + nrm * ld.z).normalized()
            hit_loc, _, _, hit_dist = bvh.ray_cast(origin, ray_dir, max_ao_dist)
            if hit_loc is not None and hit_dist is not None:
                occ_sum += (1.0 - (hit_dist / max_ao_dist) ** 0.65)
        ao_val = max(0.08, min(1.0, 1.0 - (occ_sum / num_rays) * 1.15))
        vert_ao[v.index] = ao_val

        # Convex ridge curvature for natural edge wear
        conv_sum = 0.0
        conv_cnt = 0
        for e in v.link_edges:
            if len(e.link_faces) == 2:
                f0, f1 = e.link_faces[0], e.link_faces[1]
                c_diff = f1.calc_center_median() - f0.calc_center_median()
                # Convex if f1 center is behind f0's normal plane
                if c_diff.dot(f0.normal) < -1e-5:
                    ang = f0.normal.angle(f1.normal, 0.0)
                    conv_sum += min(1.0, ang / 1.05)
                conv_cnt += 1
        curv = (conv_sum / max(1, conv_cnt)) * ao_val

        gx, gy, gz = G_to_godot(v.co)
        if wear_zones_g:
            for (wx, wy, wz), wrad, wboost in wear_zones_g:
                d = math.sqrt((gx - wx) ** 2 + (gy - wy) ** 2 + (gz - wz) ** 2)
                if d < wrad:
                    curv = max(curv, wboost * (1.0 - d / wrad))
        vert_wear[v.index] = max(0.0, min(1.0, curv))

        # Gravity rain dampness near hem / boots
        if rain_max_y > 0.01 and gy < rain_max_y:
            vert_rain[v.index] = max(0.0, min(1.0, ((rain_max_y - gy) / rain_max_y) ** 1.35))

    # Smooth AO & wear 1-ring once so vertex shading is buttery-smooth without faceted noise
    smooth_ao = vert_ao[:]
    smooth_wear = vert_wear[:]
    for v in bm.verts:
        nbrs = [ ( e.other_vert(v) ).index for e in v.link_edges ]
        if nbrs:
            smooth_ao[v.index] = vert_ao[v.index] * 0.55 + sum(vert_ao[j] for j in nbrs) / len(nbrs) * 0.45
            smooth_wear[v.index] = vert_wear[v.index] * 0.60 + sum(vert_wear[j] for j in nbrs) / len(nbrs) * 0.40

    bm.to_mesh(mesh)
    bm.free()

    # Write linear FLOAT_COLOR attribute COLOR_0 for glTF 2.0 export
    while len(mesh.color_attributes) > 0:
        mesh.color_attributes.remove(mesh.color_attributes[0])
    col_attr = mesh.color_attributes.new(name="COLOR_0", type='FLOAT_COLOR', domain='POINT')
    flat_rgba: list[float] = []
    for vi in range(len(mesh.vertices)):
        flat_rgba.extend((smooth_ao[vi], smooth_wear[vi], vert_rain[vi], 1.0))
    col_attr.data.foreach_set("color", flat_rgba)
    mesh.update()
    return joined
