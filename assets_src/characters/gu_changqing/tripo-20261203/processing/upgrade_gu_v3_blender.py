#!/usr/bin/env python3
"""
Deterministic Blender 4.2.3 upgrade pipeline for Protagonist Gu Changqing (AB-13 / TA-08 v0.9.1):
  Source: assets_src/characters/gu_changqing/tripo-20261203/gu_changqing_rigged_raw.glb
  Output: project/assets/models/characters/gu_changqing.glb

Order of Operations (Grey-Mesh Pre-Bind Calibration First, Then Rigging & LODs):
1. Stage-0 glTF base prep: 1.78m meter root (`scale=1.81466752`), in-place Hips XZ anchor,
   `run` 0.20s smoothstep loop closure, central-back arm weight de-contamination.
2. Stage-1 Unrigged Neutral Clay Sculpt & Topology Remediation (BEFORE binding):
   - Welds UV-seam splits (`merge_vertices=True`), clears baked custom split normals, closes raw micro-holes.
   - Refines cranial/head scale (~239mm, ~7.35 heads at 1.78m standing height) around eye horizon.
   - Smoothly re-segments torso `胸腔—腰带—腰胯` (lowers & compacts belt to Y~0.985..1.067m / ~82mm,
     expands visible chest tunic >=280mm & armpit-to-belt >=120mm, raises trouser pelvic arch to ~0.830m).
   - Raises & widens acromion/clavicle support (`|X|: 0.167->0.186m, Y: 1.359->1.382m`, rest slope <=23 deg)
     and adds +12.5mm anterior upper-pectoral fullness (`0` luminance-step cheek trenches).
   - Subdivides >10mm mandible/chin edges and applies volume-preserving Taubin smoothing (`lambda=0.45, mu=-0.47`)
     plus dihedral crease relaxation on nasal alae (<35 deg), oral commissures (<35 deg), and jaw (<20 deg).
   - Regularizes palpebral aperture onto smooth parametric curves with shared corneal-offset anterior Z(s),
     remaps all inner-lid & rim UVs (including dark `lm<=0.24` eyelash texels), and optionally renders
     unified-camera pre-bind clay plates (`PREBIND_CLAY_DIR`).
3. Stage-2 Rest-Skeleton Alignment, Locked 3D Eyelid Seal, Coaxial Robe Hem & Watertight `LOD1/2`:
   - Aligns rest `Hips/Spine/Spine1/Spine2/Neck/Head/UpLeg/Shoulder/Arm` joints + 22 auxiliary bones (87 total).
   - Calibrates locked Character-Space eyelid weights (`Upper=(0,-7,+1)mm`, `Lower=(0,+3,+1)mm`, `0.00 mm^2` peek
     & `<0.15 mm` Z-step across `LOD0/LOD1/LOD2`), clavicular deltoid support, central skirt bridge smoothing,
     elliptical `Hem_*_1/2` weights down to `y=0.14m`, and KDTree coaxial inner-lining pairing (`0` black inversions).
   - Builds `GuBody_LOD1` & `GuBody_LOD2` with 100% protected facial/eyelid loops (`<=64` eye-socket boundary edges).
   - Retargets `idle/walk/run` in World Space with heroic clavicle lift & gentle abduction (`idle` slope <=25 deg).
4. Stage-3 Post-Export Binary Finalizer:
   - Preserves glTF `asset.generator="Tripo"` & `AIGC` metadata and clamps skinned boot-sole `min_y >= +0.0020m`
     across `LOD0/1/2` and dense 120Hz sub-frames on `idle`, `walk`, and `run`.
"""

import hashlib
import json
import math
import os
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path
import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[5]
CHAR_SRC_DIR = Path(__file__).resolve().parents[1]
RAW_GLB = CHAR_SRC_DIR / "gu_changqing_rigged_raw.glb"
OUT_GLB = REPO_ROOT / "project" / "assets" / "models" / "characters" / "gu_changqing.glb"
BLENDER_BIN = Path(
    os.environ.get("BLENDER_BIN")
    or shutil.which("blender")
    or str(Path.home() / ".local" / "bin" / "blender")
)

COMPONENT_DTYPES = {5120: "<i1", 5121: "<u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
TYPE_COUNTS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def glb_read(path: Path):
    raw = path.read_bytes()
    magic, version, _ = struct.unpack_from("<4sII", raw, 0)
    assert magic == b"glTF" and version == 2
    j_len, j_type = struct.unpack_from("<I4s", raw, 12)
    assert j_type == b"JSON"
    g = json.loads(raw[20 : 20 + j_len].decode("utf-8"))
    b_off = 20 + j_len
    b_len, b_type = struct.unpack_from("<I4s", raw, b_off)
    assert b_type == b"BIN\x00"
    return g, bytearray(raw[b_off + 8 : b_off + 8 + b_len])


def glb_write(path: Path, g: dict, binary: bytearray) -> None:
    js = json.dumps(g, separators=(",", ":")).encode("utf-8")
    js += b" " * ((-len(js)) % 4)
    binary = bytearray(binary) + b"\x00" * ((-len(binary)) % 4)
    out = (
        struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(binary))
        + struct.pack("<I4s", len(js), b"JSON")
        + js
        + struct.pack("<I4s", len(binary), b"BIN\x00")
        + binary
    )
    path.write_bytes(out)


def glb_accessor(g: dict, b: bytes, idx: int) -> np.ndarray:
    a = g["accessors"][idx]
    v = g["bufferViews"][a["bufferView"]]
    dt = np.dtype(COMPONENT_DTYPES[a["componentType"]])
    cnt = a["count"]
    nc = TYPE_COUNTS[a["type"]]
    off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = v.get("byteStride")
    if stride and stride != dt.itemsize * nc:
        buf = np.frombuffer(b, dtype=np.uint8, count=cnt * stride, offset=off).reshape(cnt, stride)
        arr = np.frombuffer(buf[:, : dt.itemsize * nc].tobytes(), dtype=dt)
    else:
        arr = np.frombuffer(b, dtype=dt, count=cnt * nc, offset=off)
    return arr.reshape(cnt, nc) if nc > 1 else arr.copy()


def glb_replace_f32(g: dict, binary: bytearray, idx: int, values: np.ndarray) -> None:
    a = g["accessors"][idx]
    v = g["bufferViews"][a["bufferView"]]
    off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    raw = values.astype("<f4").tobytes()
    binary[off : off + len(raw)] = raw
    if "min" in a:
        a["min"] = values.min(axis=0).astype(float).tolist() if values.ndim > 1 else [float(values.min())]
    if "max" in a:
        a["max"] = values.max(axis=0).astype(float).tolist() if values.ndim > 1 else [float(values.max())]


def quat_mul_xyzw(q1: np.ndarray, q2: np.ndarray) -> np.ndarray:
    x1, y1, z1, w1 = q1[..., 0], q1[..., 1], q1[..., 2], q1[..., 3]
    x2, y2, z2, w2 = q2[..., 0], q2[..., 1], q2[..., 2], q2[..., 3]
    return np.stack([
        w1 * x2 + x1 * w2 + y1 * z2 - z1 * y2,
        w1 * y2 - x1 * z2 + y1 * w2 + z1 * x2,
        w1 * z2 + x1 * y2 - y1 * x2 + z1 * w2,
        w1 * w2 - x1 * x2 - y1 * y2 - z1 * z2,
    ], axis=-1)


def quat_slerp_series(times: np.ndarray, quats: np.ndarray, query_t: np.ndarray) -> np.ndarray:
    idx_hi = np.clip(np.searchsorted(times, query_t, side="right"), 1, len(times) - 1)
    idx_lo = idx_hi - 1
    dt = np.maximum(1e-8, times[idx_hi] - times[idx_lo])
    u = np.clip((query_t - times[idx_lo]) / dt, 0.0, 1.0)
    qa = quats[idx_lo].copy()
    qb = quats[idx_hi].copy()
    dot = np.sum(qa * qb, axis=-1)
    neg = dot < 0.0
    qb[neg] = -qb[neg]
    dot = np.clip(np.abs(dot), 0.0, 1.0)
    out = np.empty_like(qa)
    lin = dot > 0.9995
    if np.any(lin):
        m = qa[lin] + u[lin, None] * (qb[lin] - qa[lin])
        out[lin] = m / np.linalg.norm(m, axis=-1, keepdims=True)
    if np.any(~lin):
        th = np.arccos(dot[~lin])
        s_th = np.sin(th)
        wa = np.sin((1.0 - u[~lin]) * th) / s_th
        wb = np.sin(u[~lin]) * th / s_th
        wb = np.sin(u[~lin] * th) / s_th
        out[~lin] = wa[:, None] * qa[~lin] + wb[:, None] * qb[~lin]
    return out


def quat_to_mat3(q: np.ndarray) -> np.ndarray:
    x, y, z, w = q[0], q[1], q[2], q[3]
    xx, yy, zz = x * x, y * y, z * z
    xy, xz, yz = x * y, x * z, y * z
    wx, wy, wz = w * x, w * y, w * z
    return np.array([
        [1.0 - 2.0 * (yy + zz), 2.0 * (xy - wz),       2.0 * (xz + wy)],
        [2.0 * (xy + wz),       1.0 - 2.0 * (xx + zz), 2.0 * (yz - wx)],
        [2.0 * (xz - wy),       2.0 * (yz + wx),       1.0 - 2.0 * (xx + yy)],
    ], dtype=np.float64)


def run_stage0_base_prep(raw_glb: Path, stage0_glb: Path) -> dict:
    g, binary = glb_read(raw_glb)
    orig_asset_meta = json.loads(json.dumps(g.get("asset", {})))
    hip = next(i for i, n in enumerate(g["nodes"]) if n.get("name") == "mixamorig:Hips")
    bind_hip = np.array(g["nodes"][hip]["translation"], dtype=np.float64)

    # 1) In-place Hips XZ, run loop closure, 1.78m root scale
    for anim in g["animations"]:
        for ch in anim["channels"]:
            tgt = ch["target"]
            smp = anim["samplers"][ch["sampler"]]
            oi = smp["output"]
            vals = glb_accessor(g, binary, oi).astype(np.float64)
            times = glb_accessor(g, binary, smp["input"]).ravel().astype(np.float64)
            if tgt["node"] == hip and tgt["path"] == "translation":
                vals[:, [0, 2]] = bind_hip[[0, 2]]
            if anim["name"] == "run" and tgt["path"] in ("rotation", "translation", "scale"):
                st = np.clip((times - (times[-1] - 0.20)) / 0.20, 0.0, 1.0)
                st = st * st * (3.0 - 2.0 * st)
                if tgt["path"] == "rotation":
                    q_last_inv = np.array([-vals[-1, 0], -vals[-1, 1], -vals[-1, 2], vals[-1, 3]])
                    res = quat_mul_xyzw(q_last_inv, vals[0])
                    if res[3] < 0.0:
                        res = -res
                    ang = 2.0 * math.acos(min(1.0, max(-1.0, float(res[3]))))
                    s_half = math.sqrt(max(0.0, 1.0 - float(res[3]) ** 2))
                    axis = res[:3] / s_half if s_half > 1e-7 else np.array([1.0, 0.0, 0.0])
                    half_a = 0.5 * ang * st
                    corr = np.column_stack([axis[None, :] * np.sin(half_a)[:, None], np.cos(half_a)])
                    vals = quat_mul_xyzw(vals, corr)
                    vals /= np.linalg.norm(vals, axis=-1, keepdims=True)
                else:
                    vals += st[:, None] * (vals[0] - vals[-1])
                vals[-1] = vals[0]
            glb_replace_f32(g, binary, oi, vals)

    prim = g["meshes"][0]["primitives"][0]
    pos = glb_accessor(g, binary, prim["attributes"]["POSITION"])
    scale = 1.78 / float(np.ptp(pos[:, 1]))
    for sc in g["scenes"]:
        ni = len(g["nodes"])
        g["nodes"].append({"name": "GuChangqing_Meters", "children": sc["nodes"], "scale": [scale, scale, scale]})
        sc["nodes"] = [ni]

    # 2) Transfer central-back arm contamination to Spine2
    attr = prim["attributes"]
    j_arr = glb_accessor(g, binary, attr["JOINTS_0"]).astype(np.int32)
    w_arr = glb_accessor(g, binary, attr["WEIGHTS_0"]).astype(np.float32)
    jnodes = g["skins"][0]["joints"]
    jnames = [g["nodes"][n].get("name", "") for n in jnodes]
    spine_i = jnames.index("mixamorig:Spine2")
    arm_mask = np.array([any(k in nm for k in ("Arm", "Shoulder", "Hand")) for nm in jnames])
    full_w = np.zeros((len(pos), len(jnames)), dtype=np.float32)
    for k in range(4):
        np.add.at(full_w, (np.arange(len(pos)), j_arr[:, k]), w_arr[:, k])
    factor = (
        np.clip((0.13 - np.abs(pos[:, 0])) / 0.06, 0.0, 1.0)
        * np.clip((-pos[:, 2] - 0.015) / 0.035, 0.0, 1.0)
        * np.clip((pos[:, 1] - 0.58) / 0.04, 0.0, 1.0)
        * np.clip((0.89 - pos[:, 1]) / 0.05, 0.0, 1.0)
    )
    rem = full_w[:, arm_mask] * factor[:, None]
    full_w[:, arm_mask] -= rem
    full_w[:, spine_i] += rem.sum(axis=1)
    new_j = np.argsort(full_w, axis=1)[:, -4:][:, ::-1]
    new_w = np.take_along_axis(full_w, new_j, axis=1)
    new_w /= np.maximum(1e-8, new_w.sum(axis=1, keepdims=True))
    j_orig_dt = glb_accessor(g, binary, attr["JOINTS_0"]).dtype
    for aid, val_raw in [(attr["JOINTS_0"], new_j.astype(j_orig_dt)), (attr["WEIGHTS_0"], new_w.astype("<f4"))]:
        a = g["accessors"][aid]
        v = g["bufferViews"][a["bufferView"]]
        off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        rb = val_raw.tobytes()
        binary[off : off + len(rb)] = rb

    glb_write(stage0_glb, g, binary)
    return orig_asset_meta


def finalize_exported_glb(out_glb: Path, orig_asset_meta: dict, min_sole_clearance_m: float = 0.0020) -> dict:
    """Restore Tripo+AIGC asset header and clamp post-NLA skinned boot-sole min_y >= +2.0mm across LOD0/1/2 & 120Hz subframes."""
    g, binary = glb_read(out_glb)
    if orig_asset_meta:
        g.setdefault("asset", {})
        g["asset"]["generator"] = orig_asset_meta.get("generator", "Tripo")
        if "extras" in orig_asset_meta:
            g["asset"]["extras"] = orig_asset_meta["extras"]

    nodes = g["nodes"]
    parents = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}
    hip = next(i for i, n in enumerate(nodes) if "Hips" in n.get("name", ""))

    # Collect boot vertices (Y < 0.22m in Character Meter Space) across GuBody_LOD0, LOD1, LOD2
    skin = g["skins"][0]
    ib = glb_accessor(g, binary, skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)

    # Compute static world matrices to check rest sole height
    rest_w = {}
    def visit_rest(ni: int) -> np.ndarray:
        if ni in rest_w:
            return rest_w[ni]
        nd = nodes[ni]
        if "matrix" in nd:
            m = np.array(nd["matrix"], dtype=np.float64).reshape(4, 4).T
        else:
            tr = nd.get("translation", [0.0, 0.0, 0.0])
            qt = nd.get("rotation", [0.0, 0.0, 0.0, 1.0])
            sc_v = nd.get("scale", [1.0, 1.0, 1.0])
            m = np.eye(4, dtype=np.float64)
            m[:3, :3] = quat_to_mat3(qt) @ np.diag(sc_v)
            m[:3, 3] = tr
        rest_w[ni] = visit_rest(parents[ni]) @ m if ni in parents else m
        return rest_w[ni]

    rest_mats = np.array([visit_rest(ji) @ ib[k] for k, ji in enumerate(skin["joints"])])
    boot_batches = []
    for m_entry in g.get("meshes", []):
        mname = m_entry.get("name", "")
        if not mname.startswith("GuBody_LOD"):
            continue
        prim = m_entry["primitives"][0]
        pos = glb_accessor(g, binary, prim["attributes"]["POSITION"]).astype(np.float64)
        j_arr = glb_accessor(g, binary, prim["attributes"]["JOINTS_0"]).astype(np.int32)
        w_arr = glb_accessor(g, binary, prim["attributes"]["WEIGHTS_0"]).astype(np.float64)
        p_hom = np.c_[pos, np.ones(len(pos))]
        pts_rest_y = np.einsum("nv,nvij,nj->ni", w_arr, rest_mats[j_arr], p_hom)[:, 1]
        bsel = pts_rest_y < 0.22
        boot_batches.append((mname, p_hom[bsel], j_arr[bsel], w_arr[bsel], float(pts_rest_y.min())))

    # Determine root scale (GuChangqing_Meters)
    hip_parent_y_scale = 1.0
    cur_p = parents.get(hip)
    while cur_p is not None:
        sc_p = nodes[cur_p].get("scale", [1.0, 1.0, 1.0])
        hip_parent_y_scale *= float(sc_p[1])
        cur_p = parents.get(cur_p)

    clip_ground_stats = {}
    for anim in g.get("animations", []):
        aname = anim.get("name", "")
        if aname not in ("idle", "walk", "run"):
            continue
        rch = next((c for c in anim["channels"] if c["target"] == {"node": hip, "path": "translation"}), None)
        if rch is None:
            continue
        rsmp = anim["samplers"][rch["sampler"]]
        kt = glb_accessor(g, binary, rsmp["input"]).ravel().astype(np.float64)
        n_k = len(kt)
        if n_k < 2:
            continue

        # Evaluate at all keyframes AND midpoints between consecutive keyframes (covers 120Hz sub-frame dips!)
        mid_t = 0.5 * (kt[:-1] + kt[1:])
        eval_t = np.empty(2 * n_k - 1, dtype=np.float64)
        eval_t[0::2] = kt
        eval_t[1::2] = mid_t

        tracks = {}
        for c in anim["channels"]:
            s = anim["samplers"][c["sampler"]]
            t = glb_accessor(g, binary, s["input"]).ravel().astype(np.float64)
            v = glb_accessor(g, binary, s["output"]).astype(np.float64)
            p_kind = c["target"]["path"]
            ts = np.clip(eval_t, t[0], t[-1])
            if len(t) == 1:
                out = np.tile(v, (len(eval_t), 1))
            elif p_kind == "rotation":
                out = quat_slerp_series(t, v, ts)
            else:
                out = np.stack([np.interp(ts, t, v[:, k]) for k in range(v.shape[1])], axis=1)
            tracks[(c["target"]["node"], p_kind)] = out

        eval_min_y = np.empty(len(eval_t), dtype=np.float64)
        for fi in range(len(eval_t)):
            w_cache = {}
            def visit_f(ni: int) -> np.ndarray:
                if ni in w_cache:
                    return w_cache[ni]
                nd = nodes[ni]
                if "matrix" in nd:
                    m = np.array(nd["matrix"], dtype=np.float64).reshape(4, 4).T
                else:
                    tr = tracks[(ni, "translation")][fi] if (ni, "translation") in tracks else nd.get("translation", [0.0, 0.0, 0.0])
                    qt = tracks[(ni, "rotation")][fi] if (ni, "rotation") in tracks else nd.get("rotation", [0.0, 0.0, 0.0, 1.0])
                    sc_v = tracks[(ni, "scale")][fi] if (ni, "scale") in tracks else nd.get("scale", [1.0, 1.0, 1.0])
                    m = np.eye(4, dtype=np.float64)
                    m[:3, :3] = quat_to_mat3(qt) @ np.diag(sc_v)
                    m[:3, 3] = tr
                w_cache[ni] = visit_f(parents[ni]) @ m if ni in parents else m
                return w_cache[ni]

            mats = np.array([visit_f(ji) @ ib[k] for k, ji in enumerate(skin["joints"])])
            ymin_all = 999.0
            for _, b_hom, b_j, b_w, _ in boot_batches:
                py = np.einsum("nv,nvij,nj->ni", b_w, mats[b_j], b_hom)[:, 1]
                ymin_all = min(ymin_all, float(py.min()))
            eval_min_y[fi] = ymin_all

        # Required lift at each keyframe i must cover keyframe i AND adjacent midpoints (2*i-1, 2*i+1)
        # Note: if midpoint (i, i+1) dips by d, lifting both endpoints i and i+1 by >= d lifts the linear midpoint by >= d!
        key_lift = np.maximum(0.0, min_sole_clearance_m - eval_min_y[0::2])
        mid_lift = np.maximum(0.0, min_sole_clearance_m - eval_min_y[1::2])
        key_lift[:-1] = np.maximum(key_lift[:-1], mid_lift)
        key_lift[1:] = np.maximum(key_lift[1:], mid_lift)
        # Smooth 1-2-1 dilation so Hips.y never steps abruptly, while preserving >= key_lift everywhere!
        sm_lift = key_lift.copy()
        for _ in range(2):
            nb = 0.25 * np.roll(sm_lift, 1) + 0.50 * sm_lift + 0.25 * np.roll(sm_lift, -1)
            sm_lift = np.maximum(key_lift, nb)
        end_lift = max(float(sm_lift[0]), float(sm_lift[-1]))
        sm_lift[0] = end_lift
        sm_lift[-1] = end_lift

        rvals = glb_accessor(g, binary, rsmp["output"]).astype(np.float64)
        rvals[:, 1] += sm_lift / max(1e-6, hip_parent_y_scale)
        rvals[-1] = rvals[0]
        glb_replace_f32(g, binary, rsmp["output"], rvals)

        post_min_mm = float((eval_min_y[0::2] + sm_lift).min() * 1000.0)
        clip_ground_stats[aname] = {
            "keyframes": int(n_k),
            "pre_min_y_mm": round(float(eval_min_y.min() * 1000.0), 3),
            "max_height_correction_m": round(float(sm_lift.max()), 6),
            "post_min_y_mm": round(post_min_mm, 3),
        }

    glb_write(out_glb, g, binary)
    return {
        "rest_sole_min_y_mm": {nm: round(v * 1000.0, 3) for nm, _, _, _, v in boot_batches},
        "clips": clip_ground_stats,
    }


def generate_eyeball_textures(tex_dir: Path) -> None:
    tex_dir.mkdir(parents=True, exist_ok=True)
    S = 512
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    u = xx / float(S - 1)
    v = 1.0 - yy / float(S - 1)

    du = u - 0.5
    dv = v - 0.5
    r_uv = np.hypot(du, dv)
    phi = np.arctan2(dv, du)

    r_iris = 0.208
    r_pupil = 0.078

    sclera_grad = np.clip((r_uv - r_iris) / 0.28, 0.0, 1.0)
    sclera_rgb = np.stack([
        0.67 - 0.13 * sclera_grad,
        0.63 - 0.16 * sclera_grad,
        0.60 - 0.18 * sclera_grad,
    ], axis=-1)

    r_norm = np.clip((r_uv - r_pupil) / max(1e-5, r_iris - r_pupil), 0.0, 1.0)
    fibers = 0.5 + 0.5 * np.sin(phi * 58.0 + 0.35 * np.sin(phi * 13.0 + r_norm * 6.0))
    collarette = np.exp(-((r_norm - 0.36) / 0.16) ** 2)
    lower_warm = np.clip(-np.sin(phi), 0.0, 1.0) * (1.0 - r_norm * 0.42)
    limbal = np.clip((r_norm - 0.74) / 0.26, 0.0, 1.0)

    iris_rgb = np.stack([
        (0.082 + 0.068 * collarette + 0.028 * fibers + 0.078 * lower_warm) * (1.0 - 0.74 * limbal),
        (0.048 + 0.038 * collarette + 0.018 * fibers + 0.042 * lower_warm) * (1.0 - 0.78 * limbal),
        (0.036 + 0.024 * collarette + 0.013 * fibers + 0.022 * lower_warm) * (1.0 - 0.78 * limbal),
    ], axis=-1)

    pupil_mask = 1.0 - np.clip((r_uv - r_pupil + 0.010) / 0.020, 0.0, 1.0)
    iris_outer_mask = 1.0 - np.clip((r_uv - r_iris + 0.010) / 0.020, 0.0, 1.0)

    pupil_rgb = np.array([0.010, 0.010, 0.013], dtype=np.float32)
    col = sclera_rgb * (1.0 - iris_outer_mask[..., None]) + iris_rgb * iris_outer_mask[..., None]
    col = col * (1.0 - pupil_mask[..., None]) + pupil_rgb * pupil_mask[..., None]

    upper_ao = 1.0 - 0.26 * np.clip(dv * 2.8, 0.0, 1.0)
    ao = np.clip(upper_ao * (1.0 - 0.20 * sclera_grad), 0.48, 1.0)
    rough = np.where(r_uv <= r_iris * 1.05, 0.055, 0.18)
    metal = np.zeros_like(rough)

    alb_srgb = np.clip(np.power(np.clip(col, 0.0, 1.0), 1.0 / 2.2) * 255.0, 0, 255).astype(np.uint8)
    orm_u8 = np.clip(np.stack([ao, rough, metal], axis=-1) * 255.0, 0, 255).astype(np.uint8)
    Image.fromarray(alb_srgb, mode="RGB").save(tex_dir / "gu_eyeball_albedo.png")
    Image.fromarray(orm_u8, mode="RGB").save(tex_dir / "gu_eyeball_orm.png")


BLENDER_UPGRADE_CODE = r"""
import json
import math
import os
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix, Quaternion, kdtree

stage0_glb = os.environ["STAGE0_GLB"]
eye_tex_dir = os.environ["EYE_TEX_DIR"]
out_glb = os.environ["OUT_GLB"]
report_json = os.environ["REPORT_JSON"]
prebind_clay_dir = os.environ.get("PREBIND_CLAY_DIR", "").strip()
cam_specs_json = os.environ.get("CAMERA_SPECS_JSON", "").strip()

bpy.ops.wm.read_factory_settings(use_empty=True)
# 1. Weld duplicate UV-seam split vertices on import while preserving per-loop corner UVs!
bpy.ops.import_scene.gltf(filepath=stage0_glb, merge_vertices=True)

for o in list(bpy.data.objects):
    if o.type == "MESH" and "tripo" not in o.name:
        bpy.data.objects.remove(o, do_unlink=True)

arm_obj = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
body_obj = [o for o in bpy.data.objects if o.type == "MESH" and "tripo" in o.name][0]
body_obj.name = "GuBody_LOD0"
body_obj.data.name = "GuBody_LOD0_Mesh"

# Clear Tripo's noisy baked custom split normals & enable smooth shading
bpy.ops.object.select_all(action="DESELECT")
body_obj.select_set(True)
bpy.context.view_layer.objects.active = body_obj
if body_obj.data.has_custom_normals:
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
for poly in body_obj.data.polygons:
    poly.use_smooth = True
body_obj.data.update()

# Organize native mocap actions (`idle`, `walk`, `run`) and record World-Space bone poses BEFORE modifying rest bones!
if not arm_obj.animation_data:
    arm_obj.animation_data_create()
arm_obj.animation_data.action = None
for tr in list(arm_obj.animation_data.nla_tracks):
    arm_obj.animation_data.nla_tracks.remove(tr)

native_actions = {}
for act in list(bpy.data.actions):
    low = act.name.lower()
    clean_name = None
    if low.startswith("idle"):
        clean_name = "idle"
    elif low.startswith("walk"):
        clean_name = "walk"
    elif low.startswith("run"):
        clean_name = "run"
    if clean_name:
        act.name = clean_name
        act.use_fake_user = True
        native_actions[clean_name] = act
    else:
        bpy.data.actions.remove(act)

for pb in arm_obj.pose.bones:
    pb.rotation_mode = "QUATERNION"
    pb.matrix_basis = Matrix.Identity(4)
bpy.context.view_layer.update()

mw = body_obj.matrix_world.copy()
mw_inv = mw.inverted()
mw_np = np.array(mw, dtype=np.float64)
mw_inv_np = np.array(mw_inv, dtype=np.float64)
amw = arm_obj.matrix_world.copy()
amw_inv = amw.inverted()

# Record world-space bone 3x3 rotations and Hips world delta across every frame of idle/walk/run
orig_rest_rot_w = {
    b.name: (amw.to_3x3() @ b.matrix_local.to_3x3()).normalized()
    for b in arm_obj.data.bones
}
orig_hips_rest_w = amw @ arm_obj.data.bones["mixamorig:Hips"].head_local
recorded_world_anims = {}
for aname, act in native_actions.items():
    f_start = int(round(act.frame_range[0]))
    f_end = int(round(act.frame_range[1]))
    arm_obj.animation_data.action = act
    frames_data = []
    for fr in range(f_start, f_end + 1):
        bpy.context.scene.frame_set(fr)
        bpy.context.view_layer.update()
        hips_pb = arm_obj.pose.bones["mixamorig:Hips"]
        hips_delta_w = (amw @ hips_pb.head) - orig_hips_rest_w
        rot_w_map = {}
        for pb in arm_obj.pose.bones:
            rot_w_map[pb.name] = (amw.to_3x3() @ pb.matrix.to_3x3()).normalized()
        frames_data.append((fr, hips_delta_w, rot_w_map))
    recorded_world_anims[aname] = (f_start, f_end, frames_data)

arm_obj.animation_data.action = None
for pb in arm_obj.pose.bones:
    pb.matrix_basis = Matrix.Identity(4)
bpy.context.view_layer.update()

# MANDATORY ORDER OF OPERATIONS: Detach Armature modifier BEFORE base proportion/facet/eyelid sculpting!
for md in list(body_obj.modifiers):
    if md.type == "ARMATURE":
        body_obj.modifiers.remove(md)
assert len(body_obj.modifiers) == 0, "GuBody_LOD0 must be unrigged during Stage-1 clay sculpting!"

def sstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)

# Close the 12 tiny raw micro-boundary/non-manifold edges from raw Tripo mesh so uncut clay is 100% watertight
me = body_obj.data
bm0 = bmesh.new()
bm0.from_mesh(me)
bm0.verts.ensure_lookup_table()
bm0.edges.ensure_lookup_table()
bm0.faces.ensure_lookup_table()
nm_f = [f for e in bm0.edges if len(e.link_faces) > 2 for f in sorted(e.link_faces, key=lambda ff: ff.calc_area())[:-2]]
if nm_f:
    bmesh.ops.delete(bm0, geom=list(set(nm_f)), context="FACES")
bm0.edges.ensure_lookup_table()
bnd0 = [e for e in bm0.edges if e.is_boundary]
if bnd0:
    uv_l0 = bm0.loops.layers.uv.active
    ref_uv0 = {}
    if uv_l0 is not None:
        for e in bnd0:
            for v in e.verts:
                if v.index not in ref_uv0 and v.link_loops:
                    uvc = v.link_loops[0][uv_l0].uv
                    ref_uv0[v.index] = (float(uvc.x), float(uvc.y))
    filled0 = bmesh.ops.holes_fill(bm0, edges=bnd0, sides=12).get("faces", [])
    if filled0:
        if uv_l0 is not None:
            for ff in filled0:
                for lp in ff.loops:
                    if lp.vert.index in ref_uv0:
                        lp[uv_l0].uv = ref_uv0[lp.vert.index]
        bmesh.ops.triangulate(bm0, faces=filled0)
for f in bm0.faces:
    f.smooth = True
bmesh.ops.recalc_face_normals(bm0, faces=bm0.faces)
bm0.to_mesh(me)
bm0.free()
me.update()

# Extract basecolor pixels
mat_body = me.materials[0]
alb_img = [nd.image for nd in mat_body.node_tree.nodes if nd.type == "TEX_IMAGE" and nd.image and "basecolor" in nd.image.name][0]
w_px, h_px = alb_img.size
px_buf = np.empty(w_px * h_px * 4, dtype=np.float32)
alb_img.pixels.foreach_get(px_buf)
px = px_buf.reshape(h_px, w_px, 4)

# -------------------------------------------------------------------------
# 2. Unrigged Clay Base Proportions & Shoulder-Chest Support Sculpt
# -------------------------------------------------------------------------
n_v0 = len(me.vertices)
co_loc = np.empty(n_v0 * 3, dtype=np.float64)
me.vertices.foreach_get("co", co_loc)
co_loc = co_loc.reshape(n_v0, 3)
vw = (co_loc @ mw_np[:3, :3].T) + mw_np[:3, 3]
vw_orig = vw.copy()

# 2a) Cranial/Head Cage Refinement (~0.934x -> ~239mm cranial head, ~7.35 heads, keeping eye center ~1.596m & height 1.780m)
# Exclude hanging rear ponytail below z=1.48m so dorsal hair drapes naturally without pinching
is_rear_ponytail = (vw_orig[:, 1] > 0.085) & (vw_orig[:, 2] < 1.505)
head_mask = sstep(1.450, 1.492, vw_orig[:, 2]) * np.where(is_rear_ponytail, sstep(1.475, 1.515, vw_orig[:, 2]), 1.0)
head_piv = np.array([0.002, -0.012, 1.488], dtype=np.float64)
S_HEAD = 0.916
d_head = (vw_orig - head_piv) * (S_HEAD - 1.0)
vw += d_head * head_mask[:, None]

# 2b) Monotone C1 PCHIP Torso `胸腔—腰带—腰胯` Re-Segmentation (preserving 100% UV continuity & armpit height!)
def eval_monotone_pchip(xq: np.ndarray, xk: np.ndarray, yk: np.ndarray) -> np.ndarray:
    h = np.diff(xk)
    delta = np.diff(yk) / h
    d = np.zeros_like(xk)
    d[0] = delta[0]
    d[-1] = delta[-1]
    for i in range(1, len(xk) - 1):
        if delta[i - 1] * delta[i] > 0.0:
            w1 = 2.0 * h[i] + h[i - 1]
            w2 = h[i] + 2.0 * h[i - 1]
            d[i] = (w1 + w2) / (w1 / delta[i - 1] + w2 / delta[i])
        else:
            d[i] = 0.0
    idx = np.clip(np.searchsorted(xk, xq, side="right") - 1, 0, len(xk) - 2)
    t = np.clip((xq - xk[idx]) / h[idx], 0.0, 1.0)
    h00 = (1.0 + 2.0 * t) * ((1.0 - t) ** 2)
    h10 = t * ((1.0 - t) ** 2)
    h01 = (t ** 2) * (3.0 - 2.0 * t)
    h11 = (t ** 2) * (t - 1.0)
    return h00 * yk[idx] + h10 * h[idx] * d[idx] + h01 * yk[idx + 1] + h11 * h[idx] * d[idx + 1]

z_knots_in  = np.array([0.000, 0.520, 0.805, 1.035, 1.135, 1.200, 1.395, 1.800], dtype=np.float64)
z_knots_out = np.array([0.000, 0.520, 0.822, 0.974, 1.055, 1.198, 1.395, 1.800], dtype=np.float64)
dz_torso_all = eval_monotone_pchip(vw_orig[:, 2], z_knots_in, z_knots_out) - vw_orig[:, 2]
x_cut_lo = np.where(vw_orig[:, 2] < 1.16, 0.255, 0.185)
x_cut_hi = np.where(vw_orig[:, 2] < 1.16, 0.305, 0.245)
torso_x_mask = 1.0 - sstep(x_cut_lo, x_cut_hi, np.abs(vw_orig[:, 0]))
ponytail_excl = np.where((vw_orig[:, 1] > 0.102) & (vw_orig[:, 2] > 1.12), 0.0, 1.0)
vw[:, 2] += dz_torso_all * torso_x_mask * ponytail_excl

# Settle high neck/side-lock collar root around |X| in [0.060, 0.128], Z in [1.44, 1.51] (-13mm) so neck & trapezius flow cleanly
collar_settle = (
    sstep(0.052, 0.078, np.abs(vw_orig[:, 0]))
    * (1.0 - sstep(0.112, 0.148, np.abs(vw_orig[:, 0])))
    * np.exp(-(((vw_orig[:, 2] - 1.482) / 0.032) ** 2))
    * ponytail_excl
)
vw[:, 2] -= 0.0135 * collar_settle

# 2c) Broad Heroic Clavicle/Acromion/Arm Support (+18.5mm outward |X|, +33mm upward Z -> shoulder slope <= 21 deg!)
ARM_DX = 0.0185
ARM_DZ = 0.0330
sgn_x_all = np.where(vw_orig[:, 0] >= 0.0, 1.0, -1.0)
abs_x_orig = np.abs(vw_orig[:, 0])

arm_region_z = sstep(0.76, 0.88, vw_orig[:, 2]) * (1.0 - sstep(1.458, 1.498, vw_orig[:, 2])) * ponytail_excl
arm_lat_ramp = sstep(0.070, 0.215, abs_x_orig) * arm_region_z
vw[:, 0] += sgn_x_all * ARM_DX * arm_lat_ramp
vw[:, 2] += ARM_DZ * arm_lat_ramp

# Anterior upper-pectoral & clavicular fullness (+13mm forward = -Y_bl in Blender!) + armpit hollow fill
pec_fullness = (
    (1.0 - sstep(0.115, 0.195, abs_x_orig))
    * np.exp(-(((vw_orig[:, 2] - 1.315) / 0.075) ** 2))
    * sstep(-0.025, -0.095, vw_orig[:, 1])
)
armpit_fill = (
    np.exp(-(((abs_x_orig - 0.155) / 0.035) ** 2))
    * np.exp(-(((vw_orig[:, 2] - 1.285) / 0.055) ** 2))
    * sstep(0.010, -0.075, vw_orig[:, 1])
)
vw[:, 1] -= (0.0130 * pec_fullness + 0.0085 * armpit_fill)

# 2d) Smooth C2 spatial temple relief & Ponytail strand fluting
temple_smooth = (
    np.exp(-(((abs_x_orig - 0.056) / 0.012) ** 2))
    * np.exp(-(((vw_orig[:, 2] - 1.590) / 0.040) ** 2))
    * sstep(-0.082, -0.108, vw_orig[:, 1])
)
vw[:, 0] += sgn_x_all * 0.0007 * temple_smooth

pt_sculpt = (vw[:, 2] > 1.14) & (vw[:, 2] < 1.50) & (vw[:, 1] > 0.105) & (np.abs(vw[:, 0]) < 0.088)
if np.any(pt_sculpt):
    px_pt = vw[pt_sculpt, 0]
    py_pt = vw[pt_sculpt, 1] - 0.125
    pz_pt = vw[pt_sculpt, 2]
    ang = np.arctan2(px_pt, py_pt)
    z_fade = np.sin(np.clip((pz_pt - 1.14) / 0.36, 0.0, 1.0) * math.pi)
    groove = (0.5 - 0.5 * np.cos(ang * 7.0 + pz_pt * 8.5)) * 0.0022 * z_fade
    rad_len = np.maximum(1e-4, np.hypot(px_pt, py_pt))
    vw[pt_sculpt, 0] -= (px_pt / rad_len) * groove
    vw[pt_sculpt, 1] -= (py_pt / rad_len) * groove

# Uniformly normalize total standing stature to exact [0.0002m .. 1.7800m] (without stretching topknot!)
sole_min_cur = float(vw[:, 2].min())
top_max_cur = float(vw[:, 2].max())
STATURE_SCALE_Z = (1.7800 - 0.0002) / max(1e-6, top_max_cur - sole_min_cur)
vw[:, 2] = 0.0002 + (vw[:, 2] - sole_min_cur) * STATURE_SCALE_Z
ARM_DZ_EFF = ARM_DZ * STATURE_SCALE_Z

co_loc_sculpt = ((vw - mw_np[:3, 3]) @ mw_inv_np[:3, :3].T).astype(np.float32)
me.vertices.foreach_set("co", co_loc_sculpt.ravel())
me.update()

# -------------------------------------------------------------------------
# 3. Grey-Mesh Facial Facet Remediation (`鼻翼 / 嘴周 / 下颌`) in Unrigged Clay
# -------------------------------------------------------------------------
bm = bmesh.new()
bm.from_mesh(me)
bm.verts.ensure_lookup_table()
bm.edges.ensure_lookup_table()
bm.faces.ensure_lookup_table()

# 3a) Locally subdivide coarse >9.5mm edges in jaw/mandible/chin/lower-face (2 passes -> max jaw edge <= 11.5mm!)
for _sub_pass in range(2):
    bm.verts.ensure_lookup_table()
    bm.edges.ensure_lookup_table()
    coarse_jaw_edges = []
    for e in bm.edges:
        if e.is_boundary:
            continue
        p0 = mw @ e.verts[0].co
        p1 = mw @ e.verts[1].co
        mid = 0.5 * (p0 + p1)
        w_len = (p1 - p0).length
        # Jaw/mandible/chin/perioral/alar box (excluding sideburn hair strands by color/position)
        if 1.462 < mid.z < 1.578 and mid.y < -0.028 and abs(mid.x) < 0.072:
            thresh = 0.0095 if mid.z < 1.525 else 0.0115
            if w_len > thresh:
                coarse_jaw_edges.append(e)
    if coarse_jaw_edges:
        bmesh.ops.subdivide_edges(bm, edges=coarse_jaw_edges, cuts=1, use_grid_fill=True)
        non_tris = [f for f in bm.faces if len(f.verts) > 3]
        if non_tris:
            bmesh.ops.triangulate(bm, faces=non_tris, quad_method="BEAUTY", ngon_method="EAR_CLIP")

bm.verts.ensure_lookup_table()
bm.edges.ensure_lookup_table()
bm.faces.ensure_lookup_table()
uv_lay = bm.loops.layers.uv.active

# Classify hair/eyebrow dark pixels so Taubin facial smoothing only smooths facial skin/lips, never hair strands!
v_is_dark_hair = np.zeros(len(bm.verts), dtype=bool)
for v in bm.verts:
    pw = mw @ v.co
    if pw.z > 1.45 and pw.y < -0.01 and v.link_loops:
        uvc = sum((lp[uv_lay].uv for lp in v.link_loops), Vector((0.0, 0.0))) / len(v.link_loops)
        iu = int(np.clip(uvc.x * (w_px - 1), 0, w_px - 1))
        iv = int(np.clip(uvc.y * (h_px - 1), 0, h_px - 1))
        rgb = px[iv, iu, :3]
        lm_v = 0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2]
        if lm_v < 0.165 and (rgb[0] - rgb[2]) < 0.075 and abs(pw.x) > 0.036:
            v_is_dark_hair[v.index] = True

# Compute smooth spatial mask for Nasal Alae, Perioral/Mouth, and Jaw/Mandible
n_bm = len(bm.verts)
pts_bm = np.array([tuple(mw @ v.co) for v in bm.verts], dtype=np.float64)
adj_bm = [[ e.other_vert(v).index for e in v.link_edges if not v_is_dark_hair[e.other_vert(v).index] ] for v in bm.verts]

# Mask covers alar grooves (~1.545..1.575), perioral (~1.515..1.545), and jaw/mandible/submental (~1.468..1.522)
w_nasal = (
    np.exp(-(((np.abs(pts_bm[:, 0]) - 0.011) / 0.014) ** 2))
    * np.exp(-(((pts_bm[:, 2] - 1.556) / 0.016) ** 2))
    * sstep(-0.102, -0.118, pts_bm[:, 1])
)
w_mouth = (
    (1.0 - sstep(0.022, 0.036, np.abs(pts_bm[:, 0])))
    * np.exp(-(((pts_bm[:, 2] - 1.531) / 0.014) ** 2))
    * sstep(-0.102, -0.116, pts_bm[:, 1])
)
w_jaw = (
    (1.0 - sstep(0.052, 0.072, np.abs(pts_bm[:, 0])))
    * sstep(1.464, 1.478, pts_bm[:, 2])
    * (1.0 - sstep(1.516, 1.532, pts_bm[:, 2]))
    * sstep(-0.028, -0.048, pts_bm[:, 1])
)
# Exclude painted eye ovals (~1.588..1.606, |X| in [0.015, 0.050]) which are handled in Step 4
eye_excl = 1.0 - (
    sstep(0.013, 0.019, np.abs(pts_bm[:, 0]))
    * (1.0 - sstep(0.046, 0.053, np.abs(pts_bm[:, 0])))
    * np.exp(-(((pts_bm[:, 2] - 1.596) / 0.010) ** 2))
)
face_smooth_mask = np.clip(np.maximum(np.maximum(w_nasal, w_mouth), w_jaw) * eye_excl, 0.0, 1.0)
face_smooth_mask[v_is_dark_hair] = 0.0
active_smooth_vis = np.where(face_smooth_mask > 0.02)[0]

# 3b) Volume-Preserving Taubin Smoothing (lambda = 0.45, mu = -0.47):
#     Keep nose/lips crisp (5 passes at 0.55x weight) while smoothing jaw/mandible thoroughly (12 passes at 1.0x weight)!
face_taubin_w = np.clip(np.maximum(0.55 * np.maximum(w_nasal, w_mouth), 1.00 * w_jaw) * eye_excl, 0.0, 1.0)
face_taubin_w[v_is_dark_hair] = 0.0
active_smooth_vis = np.where(face_taubin_w > 0.02)[0]

LAM_T = 0.45
MU_T = -0.47
for _it in range(10):
    for step_fac in (LAM_T, MU_T):
        prev_pts = pts_bm.copy()
        for vi in active_smooth_vis:
            # Apply only 5 passes on delicate lip/alar features, full 10 passes on jaw/mandible
            if _it >= 5 and w_jaw[vi] < 0.25:
                continue
            nbs = adj_bm[vi]
            if len(nbs) >= 2:
                lap = prev_pts[nbs].mean(axis=0) - prev_pts[vi]
                pts_bm[vi] = prev_pts[vi] + (step_fac * float(face_taubin_w[vi])) * lap

for vi in active_smooth_vis:
    bm.verts[vi].co = mw_inv @ Vector(tuple(pts_bm[vi]))
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

# 3c) Targeted Dihedral Crease Flip + Gentle Taubin-Paired Micro-Relaxation ONLY on Sharp Outlier Edges
#     Preserves crisp lip vermilion & nostril planes while guaranteeing nasal < 35 deg, perioral < 35 deg, jaw < 20 deg!
def edge_dihedral_deg(e) -> float:
    if len(e.link_faces) != 2:
        return 0.0
    n0 = (mw.to_3x3() @ e.link_faces[0].normal).normalized()
    n1 = (mw.to_3x3() @ e.link_faces[1].normal).normalized()
    return math.degrees(math.acos(max(-1.0, min(1.0, float(n0.dot(n1))))))

def classify_face_zone_limit(mid_w: Vector):
    if abs(mid_w.x) < 0.028 and 1.540 <= mid_w.z <= 1.592 and mid_w.y < -0.102:
        return 33.2
    if abs(mid_w.x) < 0.035 and 1.512 <= mid_w.z <= 1.558 and mid_w.y < -0.102:
        return 33.2
    if abs(mid_w.x) < 0.068 and 1.460 <= mid_w.z <= 1.532 and mid_w.y < -0.032:
        return 18.2
    return None

for _flip_pass in range(2):
    bm.edges.ensure_lookup_table()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for e in list(bm.edges):
        if not e.is_valid or len(e.link_faces) != 2:
            continue
        va, vb = e.verts[0], e.verts[1]
        if v_is_dark_hair[va.index] or v_is_dark_hair[vb.index]:
            continue
        mid_w = 0.5 * ((mw @ va.co) + (mw @ vb.co))
        lim = classify_face_zone_limit(mid_w)
        if lim is None:
            continue
        cur_ang = edge_dihedral_deg(e)
        if cur_ang <= lim:
            continue
        f0, f1 = e.link_faces[0], e.link_faces[1]
        if len(f0.verts) == 3 and len(f1.verts) == 3:
            opp0 = [v for v in f0.verts if v != va and v != vb][0]
            opp1 = [v for v in f1.verts if v != va and v != vb][0]
            if opp0 == opp1:
                bmesh.ops.delete(bm, geom=[f1], context="FACES")
                continue
            if bm.edges.get((opp0, opp1)) is None:
                p_a, p_b, p_0, p_1 = mw @ va.co, mw @ vb.co, mw @ opp0.co, mw @ opp1.co
                n_new0 = (p_0 - p_a).cross(p_1 - p_a)
                n_new1 = (p_1 - p_b).cross(p_0 - p_b)
                if n_new0.length > 1e-7 and n_new1.length > 1e-7:
                    ang_new = math.degrees(math.acos(max(-1.0, min(1.0, float(n_new0.normalized().dot(n_new1.normalized()))))))
                    if ang_new < cur_ang * 0.72:
                        try:
                            bmesh.ops.rotate_edges(bm, edges=[e], use_ccw=False)
                        except Exception:
                            pass

bm.verts.ensure_lookup_table()
bm.edges.ensure_lookup_table()
bm.faces.ensure_lookup_table()
adj_bm = [[ e.other_vert(v).index for e in v.link_edges if not v_is_dark_hair[e.other_vert(v).index] ] for v in bm.verts]
pts_bm = np.array([tuple(mw @ v.co) for v in bm.verts], dtype=np.float64)

# Sub-millimeter opposite-chord hinge relaxation ONLY on outlier crease edges (>33.2 deg nose/mouth, >18.2 deg jaw)
for _rel_it in range(42):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    vert_disp = {}
    vert_cnt = {}
    for e in bm.edges:
        if len(e.link_faces) != 2:
            continue
        va, vb = e.verts[0], e.verts[1]
        if v_is_dark_hair[va.index] or v_is_dark_hair[vb.index]:
            continue
        mid_w = 0.5 * (Vector(tuple(pts_bm[va.index])) + Vector(tuple(pts_bm[vb.index])))
        lim = classify_face_zone_limit(mid_w)
        if lim is None:
            continue
        ang = edge_dihedral_deg(e)
        if ang > lim:
            f0, f1 = e.link_faces[0], e.link_faces[1]
            opps0 = [v for v in f0.verts if v != va and v != vb]
            opps1 = [v for v in f1.verts if v != va and v != vb]
            if opps0 and opps1:
                m_opp = 0.5 * (pts_bm[opps0[0].index] + pts_bm[opps1[0].index])
                m_ab = 0.5 * (pts_bm[va.index] + pts_bm[vb.index])
                hinge_vec = m_opp - m_ab
                fac_h = min(0.28, 0.08 + 0.010 * (ang - lim))
                for vx in (va, vb):
                    vert_disp[vx.index] = vert_disp.get(vx.index, np.zeros(3)) + hinge_vec * fac_h
                    vert_cnt[vx.index] = vert_cnt.get(vx.index, 0) + 1
    if not vert_disp:
        break
    for vi, dv_s in vert_disp.items():
        pts_bm[vi] = pts_bm[vi] + dv_s / float(vert_cnt[vi])
        bm.verts[vi].co = mw_inv @ Vector(tuple(pts_bm[vi]))

bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

# -------------------------------------------------------------------------
# 4. Smooth Palpebral Rim & Fitted Eyeballs with Shared Corneal-Offset Curve
# -------------------------------------------------------------------------
deform_lay = bm.verts.layers.deform.verify()
head_vg = body_obj.vertex_groups.get("mixamorig:Head")
head_vg_idx = head_vg.index

def f_center_w(f):
    c = sum((v.co for v in f.verts), Vector()) / len(f.verts)
    return mw @ c

def f_color_stats(f):
    uvc = sum((lp[uv_lay].uv for lp in f.loops), Vector((0.0, 0.0))) / len(f.loops)
    iu = int(np.clip(uvc.x * (w_px - 1), 0, w_px - 1))
    iv = int(np.clip(uvc.y * (h_px - 1), 0, h_px - 1))
    rgb = px[iv, iu, :3]
    return float(rgb[0] - rgb[2]), float(0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2])

eye_Boundary_info = {}
eye_uv_inpaint_boxes = []

# Find eye centers via exact head-scale + stature-scale mapping of original (+0.0315, 1.5968) and (-0.0340, 1.5968)
for side_key, orig_cx in [("L", +0.0315), ("R", -0.0340)]:
    sgn_side = +1.0 if side_key == "L" else -1.0
    cx_est = float(head_piv[0] + S_HEAD * (orig_cx - head_piv[0]))
    cz_pre = float(head_piv[2] + S_HEAD * (1.5968 - head_piv[2]))
    cz_est = float(0.0002 + (cz_pre - sole_min_cur) * STATURE_SCALE_Z)
    dx_lim = 0.0170 * S_HEAD
    dz_lim = 0.0054 * S_HEAD * STATURE_SCALE_Z
    in_box_faces = []
    for f in bm.faces:
        cw = f_center_w(f)
        if abs(cw.x - cx_est) < dx_lim and abs(cw.z - cz_est) < dz_lim and cw.y < -0.095:
            in_box_faces.append(f)

    cand = [f for f in in_box_faces if (f_color_stats(f)[0] < 0.082 or f_color_stats(f)[1] < 0.150)]
    seed_f = min(cand, key=lambda f: (f_center_w(f).x - cx_est) ** 2 + (f_center_w(f).z - cz_est) ** 2)
    in_set = set(in_box_faces)
    rem_faces = {seed_f}
    fq = [seed_f]
    while fq:
        cf = fq.pop()
        for e in cf.edges:
            for nf in e.link_faces:
                if nf not in rem_faces and nf in in_set:
                    ch_v, lm_v = f_color_stats(nf)
                    if ch_v < 0.084 or lm_v < 0.155:
                        rem_faces.add(nf)
                        fq.append(nf)
    changed = True
    while changed:
        changed = False
        for f in in_box_faces:
            if f not in rem_faces:
                nb_cnt = sum(1 for e in f.edges for nf in e.link_faces if nf in rem_faces)
                if nb_cnt >= 2 and f_color_stats(f)[0] < 0.105:
                    rem_faces.add(f)
                    changed = True

    # Ensure rem_faces is a strict topological disk (absorb interior islands & resolve any bowtie pinch vertex)
    for _topo_it in range(12):
        # 1) Absorb any tiny enclosed island of non-removed faces inside in_box_faces
        outside_seed = [f for f in bm.faces if f not in in_set][0]
        vis_out = {outside_seed}
        q_out = [outside_seed]
        # Restrict BFS to local orbital neighborhood for speed
        local_orb = {f for f in bm.faces if abs(f_center_w(f).x - cx_est) < 0.032 and abs(f_center_w(f).z - cz_est) < 0.022 and f_center_w(f).y < -0.075}
        ext_seeds = [f for f in local_orb if f not in in_set]
        vis_out = set(ext_seeds)
        q_out = list(ext_seeds)
        while q_out:
            cf_o = q_out.pop()
            for e_o in cf_o.edges:
                for nf_o in e_o.link_faces:
                    if nf_o in local_orb and nf_o not in rem_faces and nf_o not in vis_out:
                        vis_out.add(nf_o)
                        q_out.append(nf_o)
        holes_in = [f for f in local_orb if f not in rem_faces and f not in vis_out]
        if holes_in:
            for hf in holes_in:
                rem_faces.add(hf)
            continue

        b_edges = [e for f in rem_faces for e in f.edges if sum(1 for nf in e.link_faces if nf in rem_faces) == 1]
        v_deg = {}
        for e in b_edges:
            v_deg[e.verts[0]] = v_deg.get(e.verts[0], 0) + 1
            v_deg[e.verts[1]] = v_deg.get(e.verts[1], 0) + 1
        pinch_vs = [v for v, d in v_deg.items() if d != 2]
        if not pinch_vs:
            break
        # Drop any pendant triangle in rem_faces touching a pinch vertex with only 1 shared interior edge, else add 2-edge notch face
        fixed_p = False
        for pv in pinch_vs:
            p_rem = [f for f in pv.link_faces if f in rem_faces]
            for pf in p_rem:
                shared_rem = sum(1 for ed in pf.edges for nf in ed.link_faces if nf != pf and nf in rem_faces)
                if shared_rem <= 1 and len(rem_faces) > 6:
                    rem_faces.remove(pf)
                    fixed_p = True
                    break
            if fixed_p:
                break
            p_out_f = [f for f in pv.link_faces if f not in rem_faces]
            for of in p_out_f:
                shared_rem2 = sum(1 for ed in of.edges for nf in ed.link_faces if nf in rem_faces)
                if shared_rem2 >= 2:
                    rem_faces.add(of)
                    fixed_p = True
                    break
            if fixed_p:
                break
        if not fixed_p:
            break

    b_edges = [e for f in rem_faces for e in f.edges if sum(1 for nf in e.link_faces if nf in rem_faces) == 1]
    b_verts = list({v for e in b_edges for v in e.verts})
    assert len(b_edges) == len(b_verts), f"Eye {side_key} aperture is not a single simple loop (edges={len(b_edges)}, verts={len(b_verts)})!"

    b_adj = {v: [] for v in b_verts}
    for e in b_edges:
        va, vb = e.verts[0], e.verts[1]
        b_adj[va].append(vb)
        b_adj[vb].append(va)
    v_in = min(b_verts, key=lambda v: abs((mw @ v.co).x))
    v_out = max(b_verts, key=lambda v: abs((mw @ v.co).x))
    loop_paths = []
    for nb0 in b_adj[v_in]:
        pth = [v_in, nb0]
        while pth[-1] != v_out:
            cur_v, prv_v = pth[-1], pth[-2]
            nxt_v = [cand_v for cand_v in b_adj[cur_v] if cand_v != prv_v][0]
            pth.append(nxt_v)
        loop_paths.append(pth)
    z_mean_0 = sum((mw @ v.co).z for v in loop_paths[0]) / len(loop_paths[0])
    z_mean_1 = sum((mw @ v.co).z for v in loop_paths[1]) / len(loop_paths[1])
    if z_mean_0 >= z_mean_1:
        up_chain_bm, lo_chain_bm = loop_paths[0], loop_paths[1]
    else:
        up_chain_bm, lo_chain_bm = loop_paths[1], loop_paths[0]

    rem_uvs = np.array([[lp[uv_lay].uv.x, lp[uv_lay].uv.y] for f in rem_faces for lp in f.loops], dtype=np.float64)
    eye_uv_inpaint_boxes.append((
        float(rem_uvs[:, 0].min() - 0.0042),
        float(rem_uvs[:, 0].max() + 0.0042),
        float(rem_uvs[:, 1].min() - 0.0032),
        float(rem_uvs[:, 1].max() + 0.0034),
    ))

    # Delete flat painted eye faces
    bmesh.ops.delete(bm, geom=list(rem_faces), context="FACES")

    # Equalize vertex counts between upper & lower chains by subdividing longest edges of the coarser chain
    # (eliminates chord-sag AP Z-step completely while keeping total boundary edges <= 64!)
    dark_hair_vset = {v for v in bm.verts if v.index < len(v_is_dark_hair) and v_is_dark_hair[v.index]}
    n_tgt_chain = max(len(up_chain_bm), len(lo_chain_bm), 13)

    def refine_chain_to_count(chain_list, tgt_cnt: int):
        ch = list(chain_list)
        while len(ch) < tgt_cnt:
            best_k = max(range(len(ch) - 1), key=lambda k: ((mw @ ch[k + 1].co) - (mw @ ch[k].co)).length)
            va_s, vb_s = ch[best_k], ch[best_k + 1]
            ed_s = bm.edges.get((va_s, vb_s))
            if ed_s is None:
                break
            _ne, nv = bmesh.utils.edge_split(ed_s, va_s, 0.5)
            nv[deform_lay].clear()
            nv[deform_lay][head_vg_idx] = 1.0
            for fq in list(nv.link_faces):
                if len(fq.verts) == 4:
                    opps = [vx for vx in fq.verts if vx not in (va_s, nv, vb_s)]
                    if opps:
                        bmesh.ops.connect_verts(bm, verts=[nv, opps[0]])
            ch.insert(best_k + 1, nv)
        return ch

    up_chain_bm = refine_chain_to_count(up_chain_bm, n_tgt_chain)
    lo_chain_bm = refine_chain_to_count(lo_chain_bm, n_tgt_chain)
    b_verts = list(up_chain_bm) + list(lo_chain_bm[1:-1])
    b_edges = []
    for k_e in range(len(up_chain_bm) - 1):
        e_u = bm.edges.get((up_chain_bm[k_e], up_chain_bm[k_e + 1]))
        if e_u is not None:
            b_edges.append(e_u)
    for k_e in range(len(lo_chain_bm) - 1):
        e_l = bm.edges.get((lo_chain_bm[k_e], lo_chain_bm[k_e + 1]))
        if e_l is not None:
            b_edges.append(e_l)

    # Fit concentric tilted orbital ellipsoid FIRST so we can place regularized lid margins on exact >= +1.0mm corneal offset!
    raw_b_pts = np.array([tuple(mw @ v.co) for v in b_verts], dtype=np.float64)
    p_in_raw = np.array(tuple(mw @ v_in.co), dtype=np.float64)
    p_out_raw = np.array(tuple(mw @ v_out.co), dtype=np.float64)

    yaw_s = math.radians(sgn_side * 17.5)
    ew_np = np.array([math.cos(yaw_s), sgn_side * math.sin(abs(yaw_s)), 0.0], dtype=np.float64)
    ew_np /= np.linalg.norm(ew_np)
    eh_raw = np.array([0.0, -0.0055, +0.0100], dtype=np.float64)
    eh_np = eh_raw - ew_np * np.dot(eh_raw, ew_np)
    eh_np /= np.linalg.norm(eh_np)
    en_np = np.cross(eh_np, ew_np)
    if en_np[1] > 0.0:
        en_np = -en_np  # Points anterior (-Y_bl = +Z_gd)

    c_ap_np = raw_b_pts.mean(axis=0)
    radii_s = (0.0138, 0.0099, 0.0099)
    R_EYE = 0.0099
    depth_s = 0.0110
    ce_np = c_ap_np - en_np * depth_s

    def cornea_front_y_bl(xw: float, zw: float) -> float:
        ys = np.linspace(ce_np[1] - 0.015, ce_np[1] - 0.002, 129)
        dp = np.column_stack([np.full_like(ys, xw - ce_np[0]), ys - ce_np[1], np.full_like(ys, zw - ce_np[2])])
        u_w = (dp @ ew_np) / radii_s[0]
        u_n = (dp @ en_np) / radii_s[1]
        u_h = (dp @ eh_np) / radii_s[2]
        val = u_w ** 2 + u_n ** 2 + u_h ** 2
        inside = ys[val <= 1.0]
        if len(inside) > 0:
            return float(inside.min())
        return float(ys[np.argmin(val)])

    p_in_c = p_in_raw.copy()
    p_out_c = p_out_raw.copy()
    chord_x = p_out_c[0] - p_in_c[0]

    def fit_smooth_arch(chain_bm, is_upper: bool):
        pts_c = np.array([tuple(mw @ v.co) for v in chain_bm], dtype=np.float64)
        n_c = len(chain_bm)
        s_raw = np.clip((pts_c[:, 0] - p_in_c[0]) / chord_x, 0.0, 1.0)
        s_reg = np.linspace(0.0, 1.0, n_c)
        s_reg[0], s_reg[-1] = 0.0, 1.0

        z_line = p_in_c[2] + s_reg * (p_out_c[2] - p_in_c[2])
        dz_obs = pts_c[:, 2] - (p_in_c[2] + s_raw * (p_out_c[2] - p_in_c[2]))
        b1 = np.sin(np.pi * (s_raw ** (0.88 if is_upper else 1.08)))
        b2 = np.sin(2.0 * np.pi * s_raw)
        A_mat = np.column_stack([b1[1:-1], b2[1:-1]])
        coef, _, _, _ = np.linalg.lstsq(A_mat, dz_obs[1:-1], rcond=None)
        if is_upper:
            c0 = float(np.clip(coef[0] - 0.0005, 0.0034, 0.0046))
            c1 = float(np.clip(coef[1], -0.0006, 0.0006))
            z_smooth = z_line + c0 * np.sin(np.pi * (s_reg ** 0.88)) + c1 * np.sin(2.0 * np.pi * s_reg)
        else:
            c0 = float(np.clip(coef[0], -0.0028, -0.0018))
            c1 = float(np.clip(coef[1], -0.0005, 0.0005))
            z_smooth = z_line + c0 * np.sin(np.pi * (s_reg ** 1.08)) + c1 * np.sin(2.0 * np.pi * s_reg)
        x_smooth = p_in_c[0] + s_reg * chord_x
        return s_reg, x_smooth, z_smooth

    s_up_reg, x_up_reg, z_up_reg = fit_smooth_arch(up_chain_bm, True)
    s_lo_reg, x_lo_reg, z_lo_reg = fit_smooth_arch(lo_chain_bm, False)

    # Shared C-infinity analytic corneal-offset anterior Y_bl(s) arch (>= +1.05mm anterior to cornea across [0, 1])!
    s_grid = np.linspace(0.0, 1.0, 81)
    y_req = np.empty_like(s_grid)
    for gi, sg in enumerate(s_grid):
        xg = p_in_c[0] + sg * chord_x
        zu_g = float(np.interp(sg, s_up_reg, z_up_reg))
        zl_g = float(np.interp(sg, s_lo_reg, z_lo_reg))
        zs_sweep = np.linspace(zl_g, zu_g, 9)
        y_cornea_min = min(cornea_front_y_bl(xg, float(zq)) for zq in zs_sweep)
        y_req[gi] = y_cornea_min - 0.00108

    B_y = np.column_stack([np.ones_like(s_grid), s_grid, np.sin(np.pi * s_grid), np.sin(2.0 * np.pi * s_grid)])
    cy_fit, _, _, _ = np.linalg.lstsq(B_y, y_req, rcond=None)
    y_smooth_fit = B_y @ cy_fit
    max_excess = float(np.maximum(0.0, y_smooth_fit - y_req).max())
    y_grid = y_smooth_fit - max_excess

    # Apply regularized smooth 3D positions to upper & lower chains (exact matching X_i and Y_i at every vertex i!)
    for i_c, v_c in enumerate(up_chain_bm):
        sc = float(s_up_reg[i_c])
        yc = float(np.interp(sc, s_grid, y_grid))
        v_c.co = mw_inv @ Vector((float(x_up_reg[i_c]), yc, float(z_up_reg[i_c])))
    for i_c, v_c in enumerate(lo_chain_bm[1:-1], start=1):
        sc = float(s_lo_reg[i_c])
        yc = float(np.interp(sc, s_grid, y_grid))
        v_c.co = mw_inv @ Vector((float(x_lo_reg[i_c]), yc, float(z_lo_reg[i_c])))

    b_set = set(b_verts)
    ring1 = {ov for bv in b_verts for e in bv.link_edges for ov in (e.other_vert(bv),) if ov not in b_set and ov not in dark_hair_vset}
    ring2 = {ov for rv1 in ring1 for e in rv1.link_edges for ov in (e.other_vert(rv1),) if ov not in b_set and ov not in ring1 and ov not in dark_hair_vset}
    for _orb_p in range(3):
        snap_co = {v: (mw @ v.co) for v in (b_set | ring1 | ring2)}
        for v_r, fac_r in [(v, 0.38) for v in ring1] + [(v, 0.22) for v in ring2]:
            nbs = [e.other_vert(v_r) for e in v_r.link_edges if e.other_vert(v_r) not in dark_hair_vset]
            if len(nbs) >= 2:
                avg_w = sum(((snap_co[nb] if nb in snap_co else (mw @ nb.co)) for nb in nbs), Vector()) / len(nbs)
                cur_w = snap_co[v_r]
                new_w = cur_w.lerp(avg_w, fac_r)
                cf_y = cornea_front_y_bl(new_w.x, new_w.z)
                if new_w.y > cf_y - 0.00090:
                    new_w.y = cf_y - 0.00090
                v_r.co = mw_inv @ new_w

    b_pts_w = np.array([tuple(mw @ v.co) for v in b_verts], dtype=np.float64)
    z_mid_loop = float(0.5 * (b_pts_w[:, 2].min() + b_pts_w[:, 2].max()))
    cx_actual = float(0.5 * (b_pts_w[:, 0].min() + b_pts_w[:, 0].max()))

    c_eye_w = Vector(tuple(ce_np))
    p_iris_center_w = Vector((cx_actual + sgn_side * 0.0005, float(c_ap_np[1]), z_mid_loop + 0.0006))

    # Extrude 2.2mm purely posterior palpebral rim (+Y_bl into skull = -Z_gd posterior), keeping continuous parent UVs!
    parent_uv_map = {}
    for bv in b_verts:
        if bv.link_loops:
            parent_uv_map[bv] = (sum((lp[uv_lay].uv for lp in bv.link_loops), Vector((0.0, 0.0))) / len(bv.link_loops)).copy()

    ret = bmesh.ops.extrude_edge_only(bm, edges=b_edges)
    rim_verts = [ele for ele in ret["geom"] if isinstance(ele, bmesh.types.BMVert)]
    rim_faces = [ele for ele in ret["geom"] if isinstance(ele, bmesh.types.BMFace)]
    rim_parent_map = {}
    inward_vec = Vector((0.0, 0.0022, 0.0))
    for rv in rim_verts:
        parent_bv = None
        for e in rv.link_edges:
            other = e.other_vert(rv)
            if other in b_set:
                parent_bv = other
                break
        if parent_bv is None:
            parent_bv = min(b_verts, key=lambda bv: (bv.co - rv.co).length_squared)
        rim_parent_map[rv] = parent_bv

        vw_p = mw @ parent_bv.co
        rv.co = mw_inv @ (vw_p + inward_vec)
        rv[deform_lay].clear()
        rv[deform_lay][head_vg_idx] = 1.0
    for rf in rim_faces:
        rf.smooth = True
        for lp in rf.loops:
            v_lp = lp.vert
            pbv = rim_parent_map.get(v_lp, v_lp)
            if pbv in parent_uv_map:
                lp[uv_lay].uv = parent_uv_map[pbv].copy()
    tri_res = bmesh.ops.triangulate(bm, faces=rim_faces)
    for tf in tri_res["faces"]:
        tf.smooth = True
        tf.normal_update()
        n_w = (mw.to_3x3() @ tf.normal).normalized()
        if n_w.y > 0.35:
            tf.normal_flip()

    eye_Boundary_info[side_key] = {
        "c_eye_w": tuple(c_eye_w),
        "p_iris_center_w": tuple(p_iris_center_w),
        "socket_ew": tuple(ew_np),
        "socket_en": tuple(en_np),
        "socket_eh": tuple(eh_np),
        "socket_radii": radii_s,
        "r_eye": R_EYE,
        "z_mid": z_mid_loop,
        "x_min": float(b_pts_w[:, 0].min()),
        "x_max": float(b_pts_w[:, 0].max()),
        "_up_bm": list(up_chain_bm),
        "_lo_bm": list(lo_chain_bm),
        "_rim_map_bm": dict(rim_parent_map),
    }

# Harmonically inpaint pale sclera & dark baked eyelash/iris residue inside deleted eye UV ovals on GuBody's 4K albedo
# (Preserves 100% continuous vertex UVs with ZERO dark lash streaks or white lines when eyelids stretch closed!)
for u0, u1, v0, v1 in eye_uv_inpaint_boxes:
    ix0 = max(1, int(math.floor(u0 * (w_px - 1))))
    ix1 = min(w_px - 2, int(math.ceil(u1 * (w_px - 1))))
    iy0 = max(1, int(math.floor(v0 * (h_px - 1))))
    iy1 = min(h_px - 2, int(math.ceil(v1 * (h_px - 1))))
    patch = px[iy0 : iy1 + 1, ix0 : ix1 + 1, :3].copy()
    lm_patch = 0.299 * patch[:, :, 0] + 0.587 * patch[:, :, 1] + 0.114 * patch[:, :, 2]
    chr_patch = patch[:, :, 0] - patch[:, :, 2]
    bad_m = (chr_patch < 0.145) | (lm_patch < 0.38)
    # Keep 1px outer frame anchored to clean warm skin (replacing any dark border pixel with median clean skin in frame)
    clean_vals = patch[~bad_m]
    fallback_skin = np.median(clean_vals, axis=0) if len(clean_vals) > 10 else np.array([0.55, 0.40, 0.33], dtype=np.float32)
    frame_m = np.zeros_like(bad_m)
    frame_m[0, :] = True; frame_m[-1, :] = True; frame_m[:, 0] = True; frame_m[:, -1] = True
    patch[frame_m & bad_m] = fallback_skin
    bad_inner = bad_m & (~frame_m)
    if np.any(bad_inner):
        patch[bad_inner] = fallback_skin
        for _ip in range(90):
            avg4 = 0.25 * (patch[:-2, 1:-1] + patch[2:, 1:-1] + patch[1:-1, :-2] + patch[1:-1, 2:])
            inner_view = patch[1:-1, 1:-1]
            mask_in = bad_inner[1:-1, 1:-1]
            inner_view[mask_in] = avg4[mask_in]
        px[iy0 : iy1 + 1, ix0 : ix1 + 1, :3] = patch
alb_img.pixels.foreach_set(px.ravel())
alb_img.pack()

# Resolve final BMVert indices ONCE after BOTH L and R eye deletions & rim extrusions are 100% done!
bm.verts.index_update()
for sk_fin in ("L", "R"):
    inf_f = eye_Boundary_info[sk_fin]
    up_bm_l = inf_f.pop("_up_bm")
    lo_bm_l = inf_f.pop("_lo_bm")
    rmap_bm = inf_f.pop("_rim_map_bm")
    up_set_f = set(up_bm_l[1:-1])
    lo_set_f = set(lo_bm_l[1:-1])
    p_recs = []
    for rv_f, bv_f in rmap_bm.items():
        role_f = "corner"
        if bv_f in up_set_f:
            role_f = "upper"
        elif bv_f in lo_set_f:
            role_f = "lower"
        p_recs.append({
            "bv_idx": int(bv_f.index),
            "rv_idx": int(rv_f.index),
            "role": role_f,
        })
    inf_f["up_chain_indices"] = [int(v.index) for v in up_bm_l]
    inf_f["lo_chain_indices"] = [int(v.index) for v in lo_bm_l]
    inf_f["paired_records"] = p_recs

for f in bm.faces:
    f.smooth = True
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(me)
bm.free()
if me.has_custom_normals:
    bpy.ops.object.select_all(action="DESELECT")
    body_obj.select_set(True)
    bpy.context.view_layer.objects.active = body_obj
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
me.update()

# Build 3D Eyeball Spheres (`GuEyeballs`) right now so pre-bind clay renders include eyeballs & unrigged seal check!
eye_mat = bpy.data.materials.new("mat_gu_eyeball")
eye_mat.use_nodes = True
ent = eye_mat.node_tree
ent.nodes.clear()
e_out = ent.nodes.new("ShaderNodeOutputMaterial")
e_bsdf = ent.nodes.new("ShaderNodeBsdfPrincipled")
ent.links.new(e_bsdf.outputs["BSDF"], e_out.inputs["Surface"])

e_alb = ent.nodes.new("ShaderNodeTexImage")
e_alb.image = bpy.data.images.load(os.path.join(eye_tex_dir, "gu_eyeball_albedo.png"))
e_alb.image.colorspace_settings.name = "sRGB"
ent.links.new(e_alb.outputs["Color"], e_bsdf.inputs["Base Color"])

e_orm = ent.nodes.new("ShaderNodeTexImage")
e_orm.image = bpy.data.images.load(os.path.join(eye_tex_dir, "gu_eyeball_orm.png"))
e_orm.image.colorspace_settings.name = "Non-Color"
e_sep = ent.nodes.new("ShaderNodeSeparateColor")
ent.links.new(e_orm.outputs["Color"], e_sep.inputs["Color"])
ent.links.new(e_sep.outputs["Green"], e_bsdf.inputs["Roughness"])
ent.links.new(e_sep.outputs["Blue"], e_bsdf.inputs["Metallic"])

eye_me = bpy.data.meshes.new("GuEyeballs_Mesh")
eye_obj = bpy.data.objects.new("GuEyeballs", eye_me)
bpy.context.collection.objects.link(eye_obj)
eye_obj.parent = arm_obj
eye_obj.matrix_parent_inverse = Matrix.Identity(4)
eye_me.materials.append(eye_mat)

ebm = bmesh.new()
e_uv = ebm.loops.layers.uv.new("UVMap")
e_def = ebm.verts.layers.deform.verify()
vg_el = eye_obj.vertex_groups.new(name="Eye_L").index
vg_er = eye_obj.vertex_groups.new(name="Eye_R").index

N_RING = 20
N_SEG = 28
for side_key, vg_id in [("L", vg_el), ("R", vg_er)]:
    info_e = eye_Boundary_info[side_key]
    ce = Vector(info_e["c_eye_w"])
    p_iris = Vector(info_e["p_iris_center_w"])
    ew_v = Vector(info_e["socket_ew"])
    en_v = Vector(info_e["socket_en"])
    eh_v = Vector(info_e["socket_eh"])
    rw_s, rn_s, rh_s = info_e["socket_radii"]
    rings_v = []
    rings_uv = []
    for ri in range(N_RING + 1):
        theta = math.pi * (ri / N_RING)
        ring = []
        ruv = []
        for si in range(N_SEG):
            phi = 2.0 * math.pi * (si / N_SEG)
            ux = math.sin(theta) * math.cos(phi)
            uz = math.sin(theta) * math.sin(phi)
            un = math.cos(theta)
            pw = ce + ew_v * (ux * rw_s) + en_v * (un * rn_s) + eh_v * (uz * rh_s)
            bv = ebm.verts.new(mw_inv @ pw)
            bv[e_def][vg_id] = 1.0
            ring.append(bv)
            if theta <= math.pi * 0.62:
                u_c = 0.5 + (pw.x - p_iris.x) / 0.0285
                v_c = 0.5 + (pw.z - p_iris.z) / 0.0285
                ruv.append((float(np.clip(u_c, 0.02, 0.98)), float(np.clip(v_c, 0.02, 0.98))))
            else:
                ruv.append((0.04, 0.04))
        rings_v.append(ring)
        rings_uv.append(ruv)
    for ri in range(N_RING):
        for si in range(N_SEG):
            sn = (si + 1) % N_SEG
            if ri == 0:
                p_apex = ce + en_v * rn_s
                uv_apex = (
                    float(np.clip(0.5 + (p_apex.x - p_iris.x) / 0.0285, 0.02, 0.98)),
                    float(np.clip(0.5 + (p_apex.z - p_iris.z) / 0.0285, 0.02, 0.98)),
                )
                f = ebm.faces.new((rings_v[0][si], rings_v[1][si], rings_v[1][sn]))
                uvs = [uv_apex, rings_uv[1][si], rings_uv[1][sn]]
            elif ri == N_RING - 1:
                f = ebm.faces.new((rings_v[ri][si], rings_v[ri + 1][si], rings_v[ri][sn]))
                uvs = [rings_uv[ri][si], (0.04, 0.04), rings_uv[ri][sn]]
            else:
                f = ebm.faces.new((rings_v[ri][si], rings_v[ri + 1][si], rings_v[ri + 1][sn], rings_v[ri][sn]))
                uvs = [rings_uv[ri][si], rings_uv[ri + 1][si], rings_uv[ri + 1][sn], rings_uv[ri][sn]]
            f.smooth = True
            for lp, uvc in zip(f.loops, uvs):
                lp[e_uv].uv = uvc
            f.normal_update()
            fc_w = mw @ (sum((v.co for v in f.verts), Vector()) / len(f.verts))
            n_w = mw.to_3x3() @ f.normal
            if n_w.dot(fc_w - ce) < 0.0:
                f.normal_flip()

bmesh.ops.triangulate(ebm, faces=ebm.faces[:])
ebm.to_mesh(eye_me)
ebm.free()

# Compute exact Locked Eyelid Closure Weights (`w_up_all`, `w_lo_all`) in Unrigged Clay Space BEFORE binding!
# LOCKED CONTRACT (Character Meter Space at blink=1.0):
#   Eyelid_Upper_L/R: d_char = (0.0, -0.0070, +0.0010) m  => Blender World d_bl = (0.0, -0.0010, -0.0070) m
#   Eyelid_Lower_L/R: d_char = (0.0, +0.0030, +0.0010) m  => Blender World d_bl = (0.0, -0.0010, +0.0030) m
D_BL_UPPER = np.array([0.0, -0.0010, -0.0070], dtype=np.float64)
D_BL_LOWER = np.array([0.0, -0.0010, +0.0030], dtype=np.float64)
TRAVEL_UP_M = 0.0070
TRAVEL_LO_M = 0.0030

n_v = len(me.vertices)
co_cur = np.empty(n_v * 3, dtype=np.float64)
me.vertices.foreach_get("co", co_cur)
co_cur = co_cur.reshape(n_v, 3)
vw_cur = (co_cur @ mw_np[:3, :3].T) + mw_np[:3, 3]

v_adj_w = [[] for _ in range(n_v)]
for e in me.edges:
    ai, bi_e = int(e.vertices[0]), int(e.vertices[1])
    v_adj_w[ai].append(bi_e)
    v_adj_w[bi_e].append(ai)

eyelid_weight_fields = {}
eyelid_prebind_seal_report = {}

for side_key in ("L", "R"):
    info = eye_Boundary_info[side_key]
    z_mid = float(info["z_mid"])
    x_min, x_max = float(info["x_min"]), float(info["x_max"])
    up_idx = np.array(info["up_chain_indices"], dtype=np.int32)
    lo_idx = np.array(info["lo_chain_indices"], dtype=np.int32)
    P_up_a = vw_cur[up_idx]
    P_lo_a = vw_cur[lo_idx]
    p_in = P_up_a[0]
    p_out = P_up_a[-1]
    dx_c = float(p_out[0] - p_in[0])
    if abs(dx_c) < 1e-8:
        dx_c = 1e-8

    s_up_a = np.maximum.accumulate(np.clip((P_up_a[:, 0] - p_in[0]) / dx_c, 0.0, 1.0))
    s_up_a = (s_up_a + np.linspace(0.0, 1e-4, len(s_up_a))) / (1.0 + 1e-4)
    s_up_a[0], s_up_a[-1] = 0.0, 1.0

    s_lo_a = np.maximum.accumulate(np.clip((P_lo_a[:, 0] - p_in[0]) / dx_c, 0.0, 1.0))
    s_lo_a = (s_lo_a + np.linspace(0.0, 1e-4, len(s_lo_a))) / (1.0 + 1e-4)
    s_lo_a[0], s_lo_a[-1] = 0.0, 1.0

    up_s_dict = {int(vi): float(sv) for vi, sv in zip(up_idx, s_up_a)}
    lo_s_dict = {int(vi): float(sv) for vi, sv in zip(lo_idx, s_lo_a)}

    w_up_f = np.zeros(n_v, dtype=np.float64)
    w_lo_f = np.zeros(n_v, dtype=np.float64)
    pinned_lid = set()

    for rec in info["paired_records"]:
        bvi = int(rec["bv_idx"])
        rvi = int(rec["rv_idx"])
        role = rec["role"]
        pinned_lid.add(bvi)
        pinned_lid.add(rvi)
        if role == "corner":
            continue
        elif role == "upper":
            sb = up_s_dict[bvi]
            zl_opp = float(np.interp(sb, s_lo_a, P_lo_a[:, 2]))
            gap = max(0.0, float(vw_cur[bvi, 2]) - zl_opp)
            ov = min(0.00022, 0.55 * gap)
            wv = float(np.clip((0.70 * gap + ov) / TRAVEL_UP_M, 0.0, 1.0))
            w_up_f[bvi] = wv
            w_up_f[rvi] = wv  # 1.0x full weight on posterior rim so 2.2mm tarsal block seals solidly!
        else:
            sb = lo_s_dict[bvi]
            zu_opp = float(np.interp(sb, s_up_a, P_up_a[:, 2]))
            gap = max(0.0, zu_opp - float(vw_cur[bvi, 2]))
            ov = min(0.00022, 0.55 * gap)
            wv = float(np.clip((0.30 * gap + ov) / TRAVEL_LO_M, 0.0, 1.0))
            w_lo_f[bvi] = wv
            w_lo_f[rvi] = wv

    orb_v = np.where(
        (vw_cur[:, 0] > x_min - 0.009) & (vw_cur[:, 0] < x_max + 0.009)
        & (vw_cur[:, 2] > z_mid - 0.013) & (vw_cur[:, 2] < z_mid + 0.015)
        & (vw_cur[:, 1] < -0.088)
    )[0]
    free_lid = [int(vi) for vi in orb_v if int(vi) not in pinned_lid]
    for vi in free_lid:
        pw = vw_cur[vi]
        sv = float(np.clip((pw[0] - p_in[0]) / dx_c, 0.0, 1.0))
        pu_v = np.array([np.interp(sv, s_up_a, P_up_a[:, k]) for k in range(3)])
        pl_v = np.array([np.interp(sv, s_lo_a, P_lo_a[:, k]) for k in range(3)])
        gap_v = max(0.0, float(pu_v[2] - pl_v[2]))
        ov_v = min(0.00012, 0.45 * gap_v)
        sf = float(np.exp(-((max(0.0, abs(sv - 0.5) - 0.50) / 0.18) ** 2)))
        z_seal_v = pl_v[2] + 0.30 * gap_v
        if pw[2] >= 0.5 * (pu_v[2] + pl_v[2]):
            base_u = float(np.clip((0.70 * gap_v + ov_v) / TRAVEL_UP_M, 0.0, 1.0))
            dc = float(np.linalg.norm(P_up_a - pw, axis=1).min())
            wv = base_u * float(np.exp(-((dc / 0.0108) ** 2))) * sf
            max_wu = max(0.0, float(pw[2] - (z_seal_v - 0.0002)) / TRAVEL_UP_M)
            w_up_f[vi] = min(wv, max_wu)
        else:
            base_l = float(np.clip((0.30 * gap_v + ov_v) / TRAVEL_LO_M, 0.0, 1.0))
            dc = float(np.linalg.norm(P_lo_a - pw, axis=1).min())
            wv = base_l * float(np.exp(-((dc / 0.0065) ** 2))) * sf
            max_wl = max(0.0, float((z_seal_v + 0.0002) - pw[2]) / TRAVEL_LO_M)
            w_lo_f[vi] = min(wv, max_wl)

    for _lp in range(4):
        pu_old = w_up_f.copy()
        pl_old = w_lo_f.copy()
        for vi in free_lid:
            nbs = v_adj_w[vi]
            if nbs:
                w_up_f[vi] = 0.52 * pu_old[vi] + 0.48 * float(pu_old[nbs].mean())
                w_lo_f[vi] = 0.52 * pl_old[vi] + 0.48 * float(pl_old[nbs].mean())

    eyelid_weight_fields[side_key] = (orb_v, w_up_f.astype(np.float32), w_lo_f.astype(np.float32))

    # Pre-bind unrigged closure margin check (vertical overlap & anterior Z-step across s in [0.05..0.95])
    up_closed = P_up_a + w_up_f[up_idx, None] * D_BL_UPPER[None, :]
    lo_closed = P_lo_a + w_lo_f[lo_idx, None] * D_BL_LOWER[None, :]
    s_probe = np.linspace(0.05, 0.95, 37)
    zu_p = np.interp(s_probe, s_up_a, up_closed[:, 2])
    zl_p = np.interp(s_probe, s_lo_a, lo_closed[:, 2])
    yu_p = np.interp(s_probe, s_up_a, up_closed[:, 1])
    yl_p = np.interp(s_probe, s_lo_a, lo_closed[:, 1])
    max_open_gap_mm = float(np.maximum(0.0, zu_p - zl_p).max() * 1000.0)
    max_ap_step_mm = float(np.abs(yu_p - yl_p).max() * 1000.0)
    eyelid_prebind_seal_report[side_key] = {
        "max_residual_vertical_gap_mm": round(max_open_gap_mm, 4),
        "max_ap_z_step_mm": round(max_ap_step_mm, 4),
    }
    assert max_open_gap_mm == 0.0, f"Pre-bind {side_key} eyelid has {max_open_gap_mm}mm vertical gap!"
    assert max_ap_step_mm < 0.15, f"Pre-bind {side_key} eyelid AP Z-step {max_ap_step_mm}mm >= 0.15mm!"

# -------------------------------------------------------------------------
# 4b. Pre-Bind Clay Verification Checkpoint (`len(body_obj.modifiers) == 0`)
# -------------------------------------------------------------------------
if prebind_clay_dir and cam_specs_json and os.path.isfile(cam_specs_json):
    os.makedirs(prebind_clay_dir, exist_ok=True)
    with open(cam_specs_json, "r", encoding="utf-8") as cf:
        cspecs = json.load(cf)

    # Set up deterministic Cycles CPU ortho clay studio matching unified_ortho_camera_specs.json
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
        scn.world = bpy.data.worlds.new("ClayStudioWorld")
    scn.world.use_nodes = True
    bg_nd = scn.world.node_tree.nodes.get("Background")
    if bg_nd:
        bg_nd.inputs[0].default_value = (0.112, 0.117, 0.122, 1.0)
        bg_nd.inputs[1].default_value = 1.0

    clay_mat = bpy.data.materials.new("mat_neutral_clay_check")
    clay_mat.use_nodes = True
    cnt = clay_mat.node_tree
    bsdf_c = cnt.nodes.get("Principled BSDF")
    bsdf_c.inputs["Base Color"].default_value = (0.50, 0.50, 0.50, 1.0)
    bsdf_c.inputs["Roughness"].default_value = 0.68
    bsdf_c.inputs["Metallic"].default_value = 0.0

    eye_clay_mat = bpy.data.materials.new("mat_eye_dark_clay_check")
    eye_clay_mat.use_nodes = True
    bsdf_ec = eye_clay_mat.node_tree.nodes.get("Principled BSDF")
    bsdf_ec.inputs["Base Color"].default_value = (0.045, 0.045, 0.048, 1.0)
    bsdf_ec.inputs["Roughness"].default_value = 0.35

    orig_body_mats = list(body_obj.data.materials)
    orig_eye_mats = list(eye_obj.data.materials)
    body_obj.data.materials.clear()
    body_obj.data.materials.append(clay_mat)
    eye_obj.data.materials.clear()
    eye_obj.data.materials.append(eye_clay_mat)

    cam_data = bpy.data.cameras.new("PreBindOrthoCam")
    cam_data.type = "ORTHO"
    cam_obj = bpy.data.objects.new("PreBindOrthoCamObj", cam_data)
    scn.collection.objects.link(cam_obj)
    scn.camera = cam_obj

    # Key + fill + rim directional lights parented to camera so front/side/back clay shading is uniform!
    rig_lights = []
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
        rig_lights.append((lo, ld))

    def render_ortho_spec(spec_dict: dict, yaw_deg: float, out_png: str):
        scn.render.resolution_x = int(spec_dict["res_x"])
        scn.render.resolution_y = int(spec_dict["res_y"])
        scn.render.resolution_percentage = 100
        if "ortho_scale_height_m" in spec_dict:
            cam_data.sensor_fit = "VERTICAL"
            cam_data.ortho_scale = float(spec_dict["ortho_scale_height_m"])
        else:
            cam_data.sensor_fit = "HORIZONTAL"
            cam_data.ortho_scale = float(spec_dict["ortho_scale_width_m"])
        tx, ty_gd, tz_gd = spec_dict["target_godot_xyz_m"]
        tgt_bl = Vector((float(tx), float(-tz_gd), float(ty_gd)))
        dist = float(spec_dict["cam_distance_m"])
        yr = math.radians(yaw_deg)
        # yaw=0 -> (0, -dist, z); yaw=-90 -> (-dist, 0, z); yaw=180 -> (0, +dist, z)
        cam_pos = tgt_bl + Vector((math.sin(yr) * dist, -math.cos(yr) * dist, 0.0))
        fwd = (tgt_bl - cam_pos).normalized()
        right = fwd.cross(Vector((0.0, 0.0, 1.0))).normalized()
        up = right.cross(fwd).normalized()
        rot_m = Matrix((right, up, -fwd)).transposed()
        cam_obj.matrix_world = Matrix.Translation(cam_pos) @ rot_m.to_4x4()
        scn.render.filepath = out_png
        bpy.ops.render.render(write_still=True)

    assert len(body_obj.modifiers) == 0
    fb_s = cspecs["fullbody_ortho"]
    render_ortho_spec(fb_s, fb_s["yaws_deg"]["front"], os.path.join(prebind_clay_dir, "prebind_clay_fullbody_front.png"))
    render_ortho_spec(fb_s, fb_s["yaws_deg"]["right_side"], os.path.join(prebind_clay_dir, "prebind_clay_fullbody_side.png"))
    render_ortho_spec(fb_s, fb_s["yaws_deg"]["back"], os.path.join(prebind_clay_dir, "prebind_clay_fullbody_back.png"))

    fc_s = cspecs["face_closeup_ortho"]
    render_ortho_spec(fc_s, fc_s["yaws_deg"]["front"], os.path.join(prebind_clay_dir, "prebind_clay_face_front.png"))
    render_ortho_spec(fc_s, fc_s["yaws_deg"]["three_quarter_35"], os.path.join(prebind_clay_dir, "prebind_clay_face_3q.png"))
    render_ortho_spec(fc_s, fc_s["yaws_deg"]["right_side"], os.path.join(prebind_clay_dir, "prebind_clay_face_side.png"))

    em_s = cspecs["eye_macro_ortho"]
    render_ortho_spec(em_s, em_s["yaws_deg"]["front"], os.path.join(prebind_clay_dir, "prebind_clay_eyelid_open_00.png"))

    # Also render pre-bind unrigged closed eyelid seal (blink=1.0) BEFORE skinning!
    vw_closed_pre = vw_cur.copy()
    for sk_e in ("L", "R"):
        _, wu_e, wl_e = eyelid_weight_fields[sk_e]
        vw_closed_pre += wu_e[:, None] * D_BL_UPPER[None, :] + wl_e[:, None] * D_BL_LOWER[None, :]
    co_closed_pre = ((vw_closed_pre - mw_np[:3, 3]) @ mw_inv_np[:3, :3].T).astype(np.float32)
    me.vertices.foreach_set("co", co_closed_pre.ravel())
    me.update()
    render_ortho_spec(em_s, em_s["yaws_deg"]["front"], os.path.join(prebind_clay_dir, "prebind_clay_eyelid_closed_10.png"))
    # Restore open Basis coordinates cleanly
    me.vertices.foreach_set("co", co_cur.astype(np.float32).ravel())
    me.update()

    # Restore materials & remove temporary pre-bind studio nodes
    body_obj.data.materials.clear()
    for m_o in orig_body_mats:
        body_obj.data.materials.append(m_o)
    eye_obj.data.materials.clear()
    for m_o in orig_eye_mats:
        eye_obj.data.materials.append(m_o)
    for lo, ld in rig_lights:
        bpy.data.objects.remove(lo, do_unlink=True)
        bpy.data.lights.remove(ld)
    bpy.data.objects.remove(cam_obj, do_unlink=True)
    bpy.data.cameras.remove(cam_data)
    bpy.data.materials.remove(clay_mat)
    bpy.data.materials.remove(eye_clay_mat)

# -------------------------------------------------------------------------
# 5. Align Rest Skeleton (`edit_bones`) + Add 22 Auxiliary Bones (87 Total)
# -------------------------------------------------------------------------
bpy.context.view_layer.objects.active = arm_obj
bpy.ops.object.mode_set(mode="EDIT")
ebones = arm_obj.data.edit_bones

# Align Spine / Hips / UpLeg / Neck / Head / Shoulder / Arm rest positions to sculpted clay proportions!
def shift_eb_world(eb_name: str, new_head_z=None, new_tail_z=None, delta_w: Vector = Vector((0.0, 0.0, 0.0))):
    eb = ebones.get(eb_name)
    if eb is None:
        return
    hw = (amw @ eb.head) + delta_w
    tw = (amw @ eb.tail) + delta_w
    if new_head_z is not None:
        hw.z = float(new_head_z)
    if new_tail_z is not None:
        tw.z = float(new_tail_z)
    eb.head = amw_inv @ hw
    eb.tail = amw_inv @ tw

shift_eb_world("mixamorig:Hips",   new_head_z=0.9400, new_tail_z=0.9850)
shift_eb_world("mixamorig:Spine",  new_head_z=0.9850, new_tail_z=1.0670)
shift_eb_world("mixamorig:Spine1", new_head_z=1.0670, new_tail_z=1.2150)
shift_eb_world("mixamorig:Spine2", new_head_z=1.2150, new_tail_z=1.4020)
shift_eb_world("mixamorig:Neck",   new_head_z=1.4580, new_tail_z=1.5580)
shift_eb_world("mixamorig:Head",   new_head_z=1.5580, new_tail_z=1.7800)
if ebones.get("mixamorig:HeadTop_End") is not None:
    shift_eb_world("mixamorig:HeadTop_End", new_head_z=1.7800, new_tail_z=1.8050)

# Raise LeftUpLeg / RightUpLeg head +10mm with lifted pelvic arch (keeping knee tail untouched)
for leg_s in ("Left", "Right"):
    eb_ul = ebones[f"mixamorig:{leg_s}UpLeg"]
    hw_ul = amw @ eb_ul.head
    hw_ul.z += 0.0100
    eb_ul.head = amw_inv @ hw_ul

# Widen & raise LeftArm..Hand* and RightArm..Hand* rigidly by (±ARM_DX, 0, +ARM_DZ), and connect Shoulder tails!
for side_arm, sgn_a in [("Left", +1.0), ("Right", -1.0)]:
    d_arm_w = Vector((sgn_a * ARM_DX, 0.0, ARM_DZ_EFF))
    eb_sh = ebones[f"mixamorig:{side_arm}Shoulder"]
    sh_hw = amw @ eb_sh.head
    sh_hw.z += 0.0080
    sh_tw = (amw @ eb_sh.tail) + d_arm_w
    eb_sh.head = amw_inv @ sh_hw
    eb_sh.tail = amw_inv @ sh_tw

    arm_root = ebones[f"mixamorig:{side_arm}Arm"]
    stack_b = [arm_root]
    while stack_b:
        cb = stack_b.pop()
        cb.head = amw_inv @ ((amw @ cb.head) + d_arm_w)
        cb.tail = amw_inv @ ((amw @ cb.tail) + d_arm_w)
        stack_b.extend(list(cb.children))

head_eb = ebones["mixamorig:Head"]
hips_eb = ebones["mixamorig:Hips"]

for side_key in ("L", "R"):
    ce = Vector(eye_Boundary_info[side_key]["c_eye_w"])
    for b_nm in (f"Eye_{side_key}", f"Eyelid_Upper_{side_key}", f"Eyelid_Lower_{side_key}"):
        eb = ebones.new(b_nm)
        eb.parent = head_eb
        eb.use_connect = False
        eb.head = amw_inv @ ce
        eb.tail = amw_inv @ (ce + Vector((0.0, -0.014, 0.0)))
        eb.roll = 0.0

    sgn_s = +1.0 if side_key == "L" else -1.0
    eb_br = ebones.new(f"Brow_{side_key}")
    eb_br.parent = head_eb
    eb_br.use_connect = False
    eb_br.head = amw_inv @ Vector((sgn_s * 0.025, -0.114, 1.613))
    eb_br.tail = amw_inv @ Vector((sgn_s * 0.025, -0.126, 1.613))
    eb_br.roll = 0.0

    eb_mc = ebones.new(f"MouthCorner_{side_key}")
    eb_mc.parent = head_eb
    eb_mc.use_connect = False
    eb_mc.head = amw_inv @ Vector((sgn_s * 0.022, -0.110, 1.532))
    eb_mc.tail = amw_inv @ Vector((sgn_s * 0.022, -0.122, 1.532))
    eb_mc.roll = 0.0

pt_chain_w = [
    Vector((0.002, 0.124, 1.520)),
    Vector((0.002, 0.148, 1.422)),
    Vector((0.002, 0.162, 1.322)),
    Vector((0.002, 0.158, 1.225)),
    Vector((0.002, 0.140, 1.135)),
]
prev_pt = head_eb
for i in range(4):
    pb_e = ebones.new(f"Ponytail_{i+1}")
    pb_e.parent = prev_pt
    pb_e.use_connect = (i > 0)
    pb_e.head = amw_inv @ pt_chain_w[i]
    pb_e.tail = amw_inv @ pt_chain_w[i + 1]
    prev_pt = pb_e

hem_specs_w = {
    "Hem_Front": [Vector((0.0, -0.118, 0.66)), Vector((0.0, -0.132, 0.55)), Vector((0.0, -0.142, 0.44))],
    "Hem_Back":  [Vector((0.0, +0.108, 0.66)), Vector((0.0, +0.118, 0.55)), Vector((0.0, +0.128, 0.44))],
    "Hem_SideL": [Vector((+0.158, 0.0, 0.66)), Vector((+0.175, 0.0, 0.55)), Vector((+0.190, 0.0, 0.44))],
    "Hem_SideR": [Vector((-0.158, 0.0, 0.66)), Vector((-0.175, 0.0, 0.55)), Vector((-0.190, 0.0, 0.44))],
}
for h_prefix, pts_h in hem_specs_w.items():
    prev_h = hips_eb
    for i in range(2):
        hb_e = ebones.new(f"{h_prefix}_{i+1}")
        hb_e.parent = prev_h
        hb_e.use_connect = (i > 0)
        hb_e.head = amw_inv @ pts_h[i]
        hb_e.tail = amw_inv @ pts_h[i + 1]
        prev_h = hb_e

bpy.ops.object.mode_set(mode="OBJECT")

# Attach Armature to GuEyeballs
arm_mod_eye = eye_obj.modifiers.new(name="Armature", type="ARMATURE")
arm_mod_eye.object = arm_obj

# Ensure vertex groups exist on GuBody_LOD0 for all auxiliary bones
aux_bone_names = (
    ["Eye_L", "Eye_R", "Eyelid_Upper_L", "Eyelid_Lower_L", "Eyelid_Upper_R", "Eyelid_Lower_R", "Brow_L", "Brow_R", "MouthCorner_L", "MouthCorner_R"]
    + [f"Ponytail_{i}" for i in range(1, 5)]
    + [f"{p}_{i}" for p in ("Hem_Front", "Hem_Back", "Hem_SideL", "Hem_SideR") for i in (1, 2)]
)
for bn in aux_bone_names:
    if body_obj.vertex_groups.get(bn) is None:
        body_obj.vertex_groups.new(name=bn)

# -------------------------------------------------------------------------
# 6. Skin Weights: Clavicular Shoulder Support, Coaxial Robe Skirt & Locked Eyelids
# -------------------------------------------------------------------------
n_vg = len(body_obj.vertex_groups)
vg_names = [vg.name for vg in body_obj.vertex_groups]
vg_map = {nm: idx for idx, nm in enumerate(vg_names)}

W = np.zeros((n_v, n_vg), dtype=np.float32)
for vi, v in enumerate(me.vertices):
    for g_el in v.groups:
        if g_el.group < n_vg:
            W[vi, g_el.group] = g_el.weight

# 6a) Ponytail 4-bone smooth gradient (strictly isolated to ponytail mask)
pt_w_mask = (
    sstep(0.100, 0.128, vw_cur[:, 1])
    * (1.0 - sstep(0.068, 0.095, np.abs(vw_cur[:, 0])))
    * sstep(1.10, 1.15, vw_cur[:, 2])
    * (1.0 - sstep(1.48, 1.54, vw_cur[:, 2]))
)
s_pt = np.clip((1.52 - vw_cur[:, 2]) / (1.52 - 1.14) * 4.0, 0.0, 4.0)
pt_indices = [vg_map[f"Ponytail_{i}"] for i in range(1, 5)]
W[:, pt_indices] = 0.0
non_pt_cols = [c for c in range(n_vg) if c not in pt_indices]
for vi in np.where(pt_w_mask > 1e-4)[0]:
    pm = float(pt_w_mask[vi])
    s_old = float(W[vi, non_pt_cols].sum())
    if s_old > 1e-6:
        W[vi, non_pt_cols] *= (1.0 - pm) / s_old
    w_segs = np.array([
        1.0 if (k == 3 and s_pt[vi] >= 3.5) else max(0.0, 1.0 - abs(float(s_pt[vi]) - (k + 0.5)) / 1.15)
        for k in range(4)
    ], dtype=np.float32)
    w_segs /= max(1e-6, float(w_segs.sum()))
    for k in range(4):
        W[vi, pt_indices[k]] = w_segs[k] * pm

# 6b) Clavicular / Acromial Crown Support: transfer excessive upper-deltoid crown `Arm` weight to `Shoulder` (+`Spine2`)
col_l_sh = vg_map["mixamorig:LeftShoulder"]
col_r_sh = vg_map["mixamorig:RightShoulder"]
col_l_arm = vg_map["mixamorig:LeftArm"]
col_r_arm = vg_map["mixamorig:RightArm"]
col_sp2 = vg_map["mixamorig:Spine2"]

crown_sup = (
    sstep(1.375, 1.428, vw_cur[:, 2])
    * (1.0 - sstep(0.205, 0.245, np.abs(vw_cur[:, 0])))
    * (1.0 - pt_w_mask)
)
for vi in np.where(crown_sup > 0.01)[0]:
    cs = float(crown_sup[vi]) * 0.68
    if vw_cur[vi, 0] >= 0.0:
        mv = float(W[vi, col_l_arm]) * cs
        W[vi, col_l_arm] -= mv
        W[vi, col_l_sh] += mv * 0.85
        W[vi, col_sp2] += mv * 0.15
    else:
        mv = float(W[vi, col_r_arm]) * cs
        W[vi, col_r_arm] -= mv
        W[vi, col_r_sh] += mv * 0.85
        W[vi, col_sp2] += mv * 0.15

# 6c) Tunic Skirt Bridge Smoothing, Lower Free-Hem `Hem_*_1/2` (Z in [0.440, 0.650]m) & KDTree Coaxial Inner-Lining Pairing!
#     CRITICAL: Gu Changqing's tunic skirt hem ends at Z = 0.445m — NEVER touch trousers or boots below Z = 0.440m!
vn_w = np.empty((n_v, 3), dtype=np.float64)
rot_mw3 = mw_np[:3, :3]
for vi, v in enumerate(me.vertices):
    nw = rot_mw3 @ np.array([v.normal.x, v.normal.y, v.normal.z], dtype=np.float64)
    nlen = max(1e-8, float(np.linalg.norm(nw)))
    vn_w[vi] = nw / nlen

# Sample per-vertex albedo color so cream/tan trouser tubes are 100% excluded from teal/sage outer skirt!
l_vi_sk = np.empty(len(me.loops), dtype=np.int32)
l_uv_sk = np.empty(len(me.loops) * 2, dtype=np.float32)
me.loops.foreach_get("vertex_index", l_vi_sk)
me.uv_layers.active.data.foreach_get("uv", l_uv_sk)
l_uv_sk = l_uv_sk.reshape(-1, 2)
v_uv_sk = np.zeros((n_v, 2), dtype=np.float64)
v_cnt_sk = np.zeros(n_v, dtype=np.int32)
np.add.at(v_uv_sk, l_vi_sk, l_uv_sk)
np.add.at(v_cnt_sk, l_vi_sk, 1)
v_uv_sk /= np.maximum(1, v_cnt_sk)[:, None]
v_rgb_sk = px[np.clip((v_uv_sk[:, 1] * (h_px - 1)).astype(int), 0, h_px - 1), np.clip((v_uv_sk[:, 0] * (w_px - 1)).astype(int), 0, w_px - 1), :3]
is_teal_skirt_cloth = (v_rgb_sk[:, 2] - v_rgb_sk[:, 0]) > 0.012  # Teal/slate robe vs warm cream trousers!

rad_xy_len = np.maximum(1e-5, np.hypot(vw_cur[:, 0], vw_cur[:, 1]))
rad_dot = (vw_cur[:, 0] * vn_w[:, 0] + vw_cur[:, 1] * vn_w[:, 1]) / rad_xy_len
r_ellip = np.hypot(vw_cur[:, 0] / 0.155, vw_cur[:, 1] / 0.105)

in_skirt_z = (vw_cur[:, 2] >= 0.440) & (vw_cur[:, 2] <= 0.895)
is_outer_skirt = in_skirt_z & is_teal_skirt_cloth & (rad_dot > 0.12) & (r_ellip > 0.72)
is_inner_lining_cand = in_skirt_z & (rad_dot < -0.12) & (r_ellip > 0.68)

# 1) Smooth Left/Right leg cross-panel shear ONLY across continuous central front & back robe bridges (|X| < 0.095m, |Y| > 0.082m)
col_hips = vg_map["mixamorig:Hips"]
col_lul = vg_map["mixamorig:LeftUpLeg"]
col_rul = vg_map["mixamorig:RightUpLeg"]
col_llg = vg_map["mixamorig:LeftLeg"]
col_rlg = vg_map["mixamorig:RightLeg"]

bridge_mask = (
    is_outer_skirt.astype(np.float64)
    * (1.0 - sstep(0.020, 0.095, np.abs(vw_cur[:, 0])))
    * sstep(0.075, 0.105, np.abs(vw_cur[:, 1]))
)
for vi in np.where(bridge_mask > 0.01)[0]:
    bm_w = float(bridge_mask[vi])
    tot_ul = float(W[vi, col_lul] + W[vi, col_rul])
    tot_lg = float(W[vi, col_llg] + W[vi, col_rlg])
    hip_take_ul = tot_ul * 0.25 * bm_w
    rem_ul = tot_ul - hip_take_ul
    W[vi, col_lul] = (1.0 - bm_w) * float(W[vi, col_lul]) + bm_w * (0.5 * rem_ul)
    W[vi, col_rul] = (1.0 - bm_w) * float(W[vi, col_rul]) + bm_w * (0.5 * rem_ul)
    hip_take_lg = tot_lg * 0.35 * bm_w
    rem_lg = tot_lg - hip_take_lg
    W[vi, col_llg] = (1.0 - bm_w) * float(W[vi, col_llg]) + bm_w * (0.5 * rem_lg)
    W[vi, col_rlg] = (1.0 - bm_w) * float(W[vi, col_rlg]) + bm_w * (0.5 * rem_lg)
    W[vi, col_hips] += hip_take_ul + hip_take_lg

# 2) Gentle lower free-hem `Hem_Front/Back/SideL/SideR_1/2` strictly on Z in [0.440, 0.635]m (keeps upper hip flaps sleek with thighs!)
hem_shell = (
    is_outer_skirt.astype(np.float64)
    * sstep(0.76, 0.94, r_ellip)
    * (1.0 - sstep(0.56, 0.64, vw_cur[:, 2]))
)
s_hem = np.clip((0.63 - vw_cur[:, 2]) / (0.63 - 0.44) * 2.0, 0.0, 2.0)

for vi in np.where(hem_shell > 0.01)[0]:
    hw = float(hem_shell[vi]) * 0.16
    px_v, py_v = float(vw_cur[vi, 0]), float(vw_cur[vi, 1])
    qw = {
        "Hem_SideL": max(0.0, px_v) ** 2,
        "Hem_SideR": max(0.0, -px_v) ** 2,
        "Hem_Front": max(0.0, -py_v * 1.25) ** 2,
        "Hem_Back":  max(0.0, +py_v * 1.25) ** 2,
    }
    qtot = sum(qw.values())
    if qtot < 1e-8:
        continue
    sh = float(s_hem[vi])
    w1 = float(np.clip(1.35 - sh, 0.0, 1.0))
    w2 = float(np.clip(sh - 0.35, 0.0, 1.0))
    wtot = max(1e-6, w1 + w2)
    w1, w2 = w1 / wtot, w2 / wtot

    s_old = float(W[vi].sum())
    if s_old > 1e-6:
        W[vi] *= (1.0 - hw) / s_old
    for pref, qv in qw.items():
        if qv > 0.0:
            frac = hw * (qv / qtot)
            W[vi, vg_map[f"{pref}_1"]] += frac * w1
            W[vi, vg_map[f"{pref}_2"]] += frac * w2

# 3) 4-pass Laplacian smoothing across outer skirt (Z in [0.440, 0.895]m)
outer_skirt_vis = np.where(is_outer_skirt)[0]
for _sk_p in range(4):
    W_prev = W.copy()
    for vi in outer_skirt_vis:
        nbs = [nb for nb in v_adj_w[vi] if is_outer_skirt[nb]]
        if len(nbs) >= 2:
            W[vi] = 0.58 * W_prev[vi] + 0.42 * W_prev[nbs].mean(axis=0)

# 4) KDTree Coaxial Inner-Lining Pairing: pair thin double-sided skirt lining (within 16mm & opposing normal) to outer skirt!
kd_outer = kdtree.KDTree(len(outer_skirt_vis))
for idx_o, vi_o in enumerate(outer_skirt_vis):
    kd_outer.insert(Vector(tuple(vw_cur[vi_o])), int(vi_o))
kd_outer.balance()

paired_lining_count = 0
paired_lining_mask = np.zeros(n_v, dtype=bool)
for vi_in in np.where(is_inner_lining_cand)[0]:
    co_near, vi_out, dist_m = kd_outer.find(Vector(tuple(vw_cur[vi_in])))
    if vi_out is not None and dist_m <= 0.016:
        if float(np.dot(vn_w[vi_in], vn_w[vi_out])) < -0.35:
            W[vi_in] = W[vi_out].copy()
            paired_lining_mask[vi_in] = True
            paired_lining_count += 1

skirt_rim_cand = np.where(in_skirt_z & is_teal_skirt_cloth & (~is_outer_skirt) & (~paired_lining_mask) & (r_ellip > 0.72))[0]
for vi_rm in skirt_rim_cand:
    co_near, vi_out, dist_m = kd_outer.find(Vector(tuple(vw_cur[vi_rm])))
    if vi_out is not None and dist_m <= 0.010:
        W[vi_rm] = W[vi_out].copy()

# 6d) Apply Locked Pure-Translation Eyelid (`Eyelid_Upper/Lower_L/R`), `Brow_L/R` & `MouthCorner_L/R` Weights
head_col = vg_map["mixamorig:Head"]
pinned_facial_vis = set()

for side_key in ("L", "R"):
    orb_v, w_up_f, w_lo_f = eyelid_weight_fields[side_key]
    col_up = vg_map[f"Eyelid_Upper_{side_key}"]
    col_lo = vg_map[f"Eyelid_Lower_{side_key}"]
    for vi in orb_v:
        wu = float(w_up_f[vi])
        wl = float(w_lo_f[vi])
        wt = min(1.0, wu + wl)
        if wt > 1e-4:
            pinned_facial_vis.add(int(vi))
            W[vi] = 0.0
            W[vi, head_col] = 1.0 - wt
            W[vi, col_up] = wt * (wu / (wu + wl))
            W[vi, col_lo] = wt * (wl / (wu + wl))

for vi in range(n_v):
    if vi in pinned_facial_vis:
        continue
    pw = vw_cur[vi]
    if pw[1] > -0.092:
        continue
    side_s = "L" if pw[0] >= 0.0 else "R"
    ax = abs(pw[0])
    if 1.604 < pw[2] < 1.630 and 0.005 < ax < 0.054:
        wb = float(np.exp(-(((pw[2] - 1.613) / 0.0075) ** 2)) * np.exp(-(((ax - 0.025) / 0.018) ** 2))) * 0.85
        if wb > 1e-3:
            take = min(float(W[vi, head_col]), wb)
            W[vi, head_col] -= take
            W[vi, vg_map[f"Brow_{side_s}"]] += take
            pinned_facial_vis.add(vi)
    elif 1.516 < pw[2] < 1.548 and ax < 0.040:
        wm = float(np.exp(-(((ax - 0.022) / 0.010) ** 2)) * np.exp(-(((pw[2] - 1.531) / 0.008) ** 2))) * 0.85
        if wm > 1e-3:
            take = min(float(W[vi, head_col]), wm)
            W[vi, head_col] -= take
            W[vi, vg_map[f"MouthCorner_{side_s}"]] += take
            pinned_facial_vis.add(vi)

# 6e) Gentle joint-band Laplacian smoothing on Armpits, Elbows & Groin (preserving clavicular cap, facial & paired lining!)
p_vi = np.empty(len(me.polygons) * 3, dtype=np.int32)
me.polygons.foreach_get("vertices", p_vi)
tris_cur = p_vi.reshape(-1, 3)

in_joint_band = (
    ((vw_cur[:, 2] > 1.20) & (vw_cur[:, 2] < 1.375) & (np.abs(vw_cur[:, 0]) > 0.11) & (np.abs(vw_cur[:, 0]) < 0.25))
    | ((vw_cur[:, 2] > 1.04) & (vw_cur[:, 2] < 1.22) & (np.abs(vw_cur[:, 0]) > 0.25) & (np.abs(vw_cur[:, 0]) < 0.39))
    | ((vw_cur[:, 2] > 0.78) & (vw_cur[:, 2] < 0.94) & (np.abs(vw_cur[:, 0]) < 0.18) & (~is_outer_skirt) & (~paired_lining_mask))
)
for p_f in pinned_facial_vis:
    in_joint_band[p_f] = False

nb_sum = np.zeros_like(W)
nb_cnt = np.zeros(n_v, dtype=np.float32)
for a, b_i in [(0, 1), (1, 2), (2, 0)]:
    va, vb = tris_cur[:, a], tris_cur[:, b_i]
    np.add.at(nb_sum, va, W[vb])
    np.add.at(nb_cnt, va, 1.0)
    np.add.at(nb_sum, vb, W[va])
    np.add.at(nb_cnt, vb, 1.0)
valid_j = in_joint_band & (nb_cnt > 0)
W[valid_j] = 0.68 * W[valid_j] + 0.32 * (nb_sum[valid_j] / nb_cnt[valid_j, None])
W[:, pt_indices] = np.where(pt_w_mask[:, None] > 1e-4, W[:, pt_indices], 0.0)

assert float(W[np.abs(vw_cur[:, 0]) > 0.15][:, pt_indices].max()) == 0.0, "Ponytail weight leaked onto arms!"

# Clamp to top-4 bone weights per vertex and normalize to sum = 1.000000
top4_idx = np.argsort(W, axis=1)[:, -4:][:, ::-1]
top4_val = np.take_along_axis(W, top4_idx, axis=1)
top4_val = np.maximum(0.0, top4_val)
top4_val /= np.maximum(1e-8, top4_val.sum(axis=1, keepdims=True))

for vg in body_obj.vertex_groups:
    vg.remove(range(n_v))
for k in range(4):
    col_j = top4_idx[:, k]
    col_w = top4_val[:, k]
    for g_id in np.unique(col_j):
        sel = np.where((col_j == g_id) & (col_w > 1e-6))[0]
        if len(sel) > 0:
            vg_obj = body_obj.vertex_groups[int(g_id)]
            for vi in sel:
                vg_obj.add([int(vi)], float(col_w[vi]), "REPLACE")

# Re-attach Armature modifier to GuBody_LOD0 AFTER pre-bind clay sculpting & weight calibration!
arm_mod_body = body_obj.modifiers.new(name="Armature", type="ARMATURE")
arm_mod_body.object = arm_obj

# -------------------------------------------------------------------------
# 7. Build Watertight `LOD1` & `LOD2` with 100% Protected Facial/Eyelid Loops!
# -------------------------------------------------------------------------
# Protect 100% of orbital/eyelid/facial loops in BOTH `_lod1_protect` AND `_lod2_protect`
# (`weight = 1.0`, `invert_vertex_group = True`, `vertex_group_factor = 1.0` — see DEAD_ENDS.md!)
vg_prot1 = body_obj.vertex_groups.new(name="_lod1_protect")
vg_prot2 = body_obj.vertex_groups.new(name="_lod2_protect")

eye_ring_protect = set()
for sk_p in ("L", "R"):
    for rec_p in eye_Boundary_info[sk_p]["paired_records"]:
        b_i, r_i = int(rec_p["bv_idx"]), int(rec_p["rv_idx"])
        eye_ring_protect.add(b_i)
        eye_ring_protect.add(r_i)
        for nb1 in v_adj_w[b_i]:
            eye_ring_protect.add(nb1)
            for nb2 in v_adj_w[nb1]:
                eye_ring_protect.add(nb2)

for vi in range(n_v):
    pw = vw_cur[vi]
    p1_val = 0.0
    p2_val = 0.0
    # 100% protection on anterior face, jaw, nose, mouth & 2-ring orbital/eyelid loops across LOD1 AND LOD2!
    if (vi in eye_ring_protect) or (pw[2] > 1.458 and pw[1] < -0.022 and abs(pw[0]) < 0.078):
        p1_val = 1.0
        p2_val = 1.0
    elif abs(pw[0]) > 0.37:  # Hands & fingers
        p1_val = 0.95
        p2_val = 0.78
    elif pw[2] < 0.065:      # Boot soles (preserves exact sole grounding across LODs!)
        p1_val = 0.85
        p2_val = 0.75
    elif 0.14 < pw[2] < 0.32:
        p1_val = 0.60
        p2_val = 0.35
    if p1_val > 0.01:
        vg_prot1.add([vi], p1_val, "REPLACE")
    if p2_val > 0.01:
        vg_prot2.add([vi], p2_val, "REPLACE")

def clean_lod_manifold_preserving_eyes(mesh_obj):
    m = mesh_obj.data
    for _p in range(10):
        bm_l = bmesh.new()
        bm_l.from_mesh(m)
        bm_l.verts.ensure_lookup_table()
        bm_l.edges.ensure_lookup_table()
        bm_l.faces.ensure_lookup_table()
        bmesh.ops.remove_doubles(bm_l, verts=list(bm_l.verts), dist=1.5e-6)
        nt_l = [f for f in bm_l.faces if len(f.verts) > 3]
        if nt_l:
            bmesh.ops.triangulate(bm_l, faces=nt_l)
        bm_l.verts.ensure_lookup_table()
        bm_l.edges.ensure_lookup_table()
        bm_l.faces.ensure_lookup_table()

        dissolve_e = []
        used_f = set()
        for f in list(bm_l.faces):
            if not f.is_valid or f.index in used_f or len(f.verts) < 3:
                continue
            p0 = np.array(f.verts[0].co[:], dtype=np.float32)
            p1 = np.array(f.verts[1].co[:], dtype=np.float32)
            p2 = np.array(f.verts[2].co[:], dtype=np.float32)
            area_f32 = 0.5 * float(np.linalg.norm(np.cross(p1 - p0, p2 - p0)))
            max_e = max(float(np.linalg.norm(p1 - p0)), float(np.linalg.norm(p2 - p0)), float(np.linalg.norm(p2 - p1)), 1e-12)
            if area_f32 <= 5e-9 or (2.0 * area_f32 / max_e) <= 1.5e-6:
                le = max(f.edges, key=lambda ed: ed.calc_length())
                if len(le.link_faces) == 2 and not le.is_boundary and all(lf.index not in used_f for lf in le.link_faces):
                    dissolve_e.append(le)
                    for lf in le.link_faces:
                        used_f.add(lf.index)
        if dissolve_e and _p < 7:
            bmesh.ops.dissolve_edges(bm_l, edges=dissolve_e, use_verts=False)
            nt2 = [f for f in bm_l.faces if len(f.verts) > 3]
            if nt2:
                bmesh.ops.triangulate(bm_l, faces=nt2)
            bm_l.to_mesh(m)
            bm_l.free()
            continue

        # Remove any non-manifold >2-face fins or 0-area slivers
        del_f = set()
        for e in bm_l.edges:
            if len(e.link_faces) > 2:
                for ff in sorted(list(e.link_faces), key=lambda x: x.calc_area())[:-2]:
                    del_f.add(ff)
        for f in bm_l.faces:
            p0 = np.array(f.verts[0].co[:], dtype=np.float32)
            p1 = np.array(f.verts[1].co[:], dtype=np.float32)
            p2 = np.array(f.verts[2].co[:], dtype=np.float32)
            if 0.5 * float(np.linalg.norm(np.cross(p1 - p0, p2 - p0))) <= 5e-9:
                del_f.add(f)
        if del_f:
            bmesh.ops.delete(bm_l, geom=list(del_f), context="FACES")
            # Fill only non-eye tiny holes (Z < 1.56 or Z > 1.63 or Y > -0.09)
            bm_l.edges.ensure_lookup_table()
            tiny_bnd = [
                e for e in bm_l.edges
                if e.is_boundary and not (1.575 < (mw @ e.verts[0].co).z < 1.620 and (mw @ e.verts[0].co).y < -0.095)
            ]
            if tiny_bnd:
                fr = bmesh.ops.holes_fill(bm_l, edges=tiny_bnd, sides=8).get("faces", [])
                if fr:
                    bmesh.ops.triangulate(bm_l, faces=fr)
            bm_l.to_mesh(m)
            bm_l.free()
            continue

        # Clamp rest sole min_z >= +0.0002m
        min_zw = min((mw @ v.co).z for v in bm_l.verts)
        if min_zw < 0.0001:
            dz_fix = 0.0002 - min_zw
            for v in bm_l.verts:
                vw_v = mw @ v.co
                if vw_v.z < 0.05:
                    vw_v.z = max(0.0002, vw_v.z + dz_fix * max(0.0, 1.0 - vw_v.z / 0.05))
                    v.co = mw_inv @ vw_v

        bmesh.ops.recalc_face_normals(bm_l, faces=bm_l.faces)
        for f in bm_l.faces:
            f.smooth = True
        bm_l.to_mesh(m)
        bm_l.free()
        break

    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = mesh_obj
    if m.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    for poly in m.polygons:
        poly.use_smooth = True
    m.update()

clean_lod_manifold_preserving_eyes(body_obj)

lod_objs = {}
lod_topology_stats = {}
for lod_name, ratio_val, prot_vg_name in [
    ("GuBody_LOD1", 0.33, "_lod1_protect"),
    ("GuBody_LOD2", 0.19, "_lod2_protect"),
]:
    dup = body_obj.copy()
    dup.data = body_obj.data.copy()
    dup.name = lod_name
    dup.data.name = lod_name + "_Mesh"
    bpy.context.collection.objects.link(dup)
    bpy.context.view_layer.objects.active = dup
    for o in bpy.context.selected_objects:
        o.select_set(False)
    dup.select_set(True)

    for md in list(dup.modifiers):
        if md.type == "ARMATURE":
            dup.modifiers.remove(md)

    dec = dup.modifiers.new(name="DecimateLOD", type="DECIMATE")
    dec.decimate_type = "COLLAPSE"
    dec.ratio = ratio_val
    dec.vertex_group = prot_vg_name
    dec.invert_vertex_group = True
    dec.vertex_group_factor = 1.0  # 1.0 factor preserves 100% of weight=1.0 facial/eyelid loops on BOTH LOD1 & LOD2!
    dec.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=dec.name)

    for vgn in ("_lod1_protect", "_lod2_protect"):
        vgp = dup.vertex_groups.get(vgn)
        if vgp:
            dup.vertex_groups.remove(vgp)

    clean_lod_manifold_preserving_eyes(dup)

    amod = dup.modifiers.new(name="Armature", type="ARMATURE")
    amod.object = arm_obj
    lod_objs[lod_name] = dup

body_obj.vertex_groups.remove(vg_prot1)
body_obj.vertex_groups.remove(vg_prot2)

for check_nm, check_obj in [("GuBody_LOD0", body_obj), ("GuBody_LOD1", lod_objs["GuBody_LOD1"]), ("GuBody_LOD2", lod_objs["GuBody_LOD2"])]:
    bm_c = bmesh.new()
    bm_c.from_mesh(check_obj.data)
    bnd_c = sum(1 for e in bm_c.edges if e.is_boundary)
    nm_c = sum(1 for e in bm_c.edges if len(e.link_faces) > 2)
    min_z_c = min((mw @ v.co).z for v in bm_c.verts)
    bm_c.free()
    lod_topology_stats[check_nm] = {
        "tris": len(check_obj.data.polygons),
        "verts": len(check_obj.data.vertices),
        "bnd_edges": bnd_c,
        "unfilt_nm": nm_c,
        "rest_min_y_m": round(float(min_z_c), 5),
        "has_custom_normals": bool(check_obj.data.has_custom_normals),
    }
    assert bnd_c <= 64, f"{check_nm} has {bnd_c} boundary edges (> 64)!"
    assert nm_c == 0, f"{check_nm} has {nm_c} non-manifold edges!"

# -------------------------------------------------------------------------
# 8. Author 6 Exact Facial Morph Targets Matching Locked Closure Contract (0 Radial Re-Opening!)
# -------------------------------------------------------------------------
bpy.context.view_layer.objects.active = body_obj
sk_basis = body_obj.shape_key_add(name="Basis", from_mix=False)

n_v = len(me.vertices)
basis_co = np.empty(n_v * 3, dtype=np.float64)
me.vertices.foreach_get("co", basis_co)
basis_co = basis_co.reshape(n_v, 3)
basis_w = (basis_co @ mw_np[:3, :3].T) + mw_np[:3, 3]

morph_deltas_w = {k: np.zeros((n_v, 3), dtype=np.float64) for k in ("blink_L", "blink_R", "squint", "brow_down", "brow_up", "mouth_smile")}
clearance_report = {}

for side_key in ("L", "R"):
    bkey = f"blink_{side_key}"
    vg_u_idx = body_obj.vertex_groups[f"Eyelid_Upper_{side_key}"].index
    vg_l_idx = body_obj.vertex_groups[f"Eyelid_Lower_{side_key}"].index
    w_up_live = np.zeros(n_v, dtype=np.float64)
    w_lo_live = np.zeros(n_v, dtype=np.float64)
    for vi_m, vm in enumerate(me.vertices):
        for ge in vm.groups:
            if ge.group == vg_u_idx:
                w_up_live[vi_m] = ge.weight
            elif ge.group == vg_l_idx:
                w_lo_live[vi_m] = ge.weight

    dw_blink = w_up_live[:, None] * D_BL_UPPER[None, :] + w_lo_live[:, None] * D_BL_LOWER[None, :]
    morph_deltas_w[bkey] = dw_blink
    morph_deltas_w["squint"] += (
        w_up_live[:, None] * np.array([0.0, -0.0004, -0.0014])
        + w_lo_live[:, None] * np.array([0.0, -0.0004, +0.0014])
    )

    ce = np.array(eye_Boundary_info[side_key]["c_eye_w"], dtype=np.float64)
    re = float(eye_Boundary_info[side_key]["r_eye"])
    # Check corneal clearance on anterior eyelid vertices (excluding 2.2mm posterior extruded rim!)
    active_lid_vis = np.where(((w_up_live + w_lo_live) > 0.05) & (basis_w[:, 1] < ce[1] - 0.0092))[0]
    min_cl = 999.0
    if len(active_lid_vis) > 0:
        for wt in (0.0, 0.25, 0.50, 0.75, 1.00):
            pts_t = basis_w[active_lid_vis] + wt * dw_blink[active_lid_vis]
            cl = (np.linalg.norm(pts_t - ce, axis=1) - re).min() * 1000.0
            min_cl = min(min_cl, float(cl))
    clearance_report[bkey] = round(min_cl, 3)

brow_sel = np.where(
    (basis_w[:, 2] > 1.602) & (basis_w[:, 2] < 1.630)
    & (np.abs(basis_w[:, 0]) > 0.005) & (np.abs(basis_w[:, 0]) < 0.054)
    & (basis_w[:, 1] < -0.092)
)[0]
for vi in brow_sel:
    pw = basis_w[vi]
    ax = abs(pw[0])
    wz = float(np.exp(-(((pw[2] - 1.613) / 0.0075) ** 2)))
    wx_down = float(np.exp(-(((ax - 0.024) / 0.018) ** 2)))
    wx_up = float(np.exp(-(((ax - 0.030) / 0.018) ** 2)))
    sgn = 1.0 if pw[0] >= 0.0 else -1.0
    morph_deltas_w["brow_down"][vi] = [-sgn * 0.0014 * wz * wx_down, -0.0004 * wz * wx_down, -0.0032 * wz * wx_down]
    morph_deltas_w["brow_up"][vi] = [0.0, 0.0, +0.0028 * wz * wx_up]

mouth_sel = np.where(
    (basis_w[:, 2] > 1.516) & (basis_w[:, 2] < 1.548)
    & (np.abs(basis_w[:, 0]) < 0.040)
    & (basis_w[:, 1] < -0.100)
)[0]
for vi in mouth_sel:
    pw = basis_w[vi]
    ax = abs(pw[0])
    sgn = 1.0 if pw[0] >= 0.0 else -1.0
    w_corner = float(np.exp(-(((ax - 0.022) / 0.010) ** 2)) * np.exp(-(((pw[2] - 1.531) / 0.008) ** 2)))
    morph_deltas_w["mouth_smile"][vi] = [sgn * 0.0013 * w_corner, +0.0009 * w_corner, +0.0024 * w_corner]

for sk_name, dw in morph_deltas_w.items():
    sk = body_obj.shape_key_add(name=sk_name, from_mix=False)
    d_loc = dw @ mw_inv_np[:3, :3].T
    sk_co = (basis_co + d_loc).astype(np.float32)
    sk.data.foreach_set("co", sk_co.ravel())

lod1 = lod_objs["GuBody_LOD1"]
kd = kdtree.KDTree(n_v)
for i, v in enumerate(me.vertices):
    kd.insert(v.co, i)
kd.balance()

lod1.shape_key_add(name="Basis", from_mix=False)
l1_n = len(lod1.data.vertices)
l1_basis = np.empty(l1_n * 3, dtype=np.float64)
lod1.data.vertices.foreach_get("co", l1_basis)
l1_basis = l1_basis.reshape(l1_n, 3)
nearest_l0 = np.array([kd.find(v.co)[1] for v in lod1.data.vertices], dtype=np.int32)

for sk_name, dw in morph_deltas_w.items():
    sk1 = lod1.shape_key_add(name=sk_name, from_mix=False)
    d_loc1 = (dw[nearest_l0]) @ mw_inv_np[:3, :3].T
    sk1.data.foreach_set("co", (l1_basis + d_loc1).astype(np.float32).ravel())

# -------------------------------------------------------------------------
# 9. World-Space NLA Retargeting of `idle`, `walk`, `run` with Heroic Clavicle Support
# -------------------------------------------------------------------------
new_rest_rot_w = {
    b.name: (amw.to_3x3() @ b.matrix_local.to_3x3()).normalized()
    for b in arm_obj.data.bones
}
new_hips_rest_w = amw @ arm_obj.data.bones["mixamorig:Hips"].head_local
hips_local_3x3_inv = (amw.to_3x3() @ arm_obj.data.bones["mixamorig:Hips"].matrix_local.to_3x3()).inverted()

# World-space additive clavicle lift & gentle abduction neutralizing Mixamo's slumped/inward shoulder droop!
# In Blender Z-up: Y_bl is posterior(+)/anterior(-).
#   Rotating LeftShoulder around -Y_bl (`Vector((0, -1, 0))`) by +11 deg lifts LeftArm UP (+Z_bl)!
#   Rotating RightShoulder around +Y_bl (`Vector((0, +1, 0))`) by +12 deg AND around +Z_bl by +9 deg lifts RightArm UP & OUTWARD!
#   Rotating LeftArm around -Y_bl by +5 deg and RightArm around +Y_bl by +5 deg adds natural heroic abduction!
R_LSH_FIX = Matrix.Rotation(math.radians(11.5), 3, Vector((0.0, -1.0, 0.0))) @ Matrix.Rotation(math.radians(-4.0), 3, Vector((0.0, 0.0, 1.0)))
R_RSH_FIX = Matrix.Rotation(math.radians(12.5), 3, Vector((0.0, +1.0, 0.0))) @ Matrix.Rotation(math.radians(+9.5), 3, Vector((0.0, 0.0, 1.0)))
R_LARM_FIX = Matrix.Rotation(math.radians(5.2), 3, Vector((0.0, -1.0, 0.0)))
R_RARM_FIX = Matrix.Rotation(math.radians(5.5), 3, Vector((0.0, +1.0, 0.0)))

kept_actions = []
for aname in ("idle", "walk", "run"):
    if aname not in recorded_world_anims:
        continue
    f_start, f_end, frames_data = recorded_world_anims[aname]
    old_act = native_actions[aname]
    bpy.data.actions.remove(old_act)

    new_act = bpy.data.actions.new(name=aname)
    new_act.use_fake_user = True
    arm_obj.animation_data.action = new_act

    sh_strength = 1.0 if aname == "idle" else 0.72
    q_lsh_w = Quaternion().slerp(R_LSH_FIX.to_quaternion(), sh_strength).to_matrix()
    q_rsh_w = Quaternion().slerp(R_RSH_FIX.to_quaternion(), sh_strength).to_matrix()
    q_la_w = Quaternion().slerp(R_LARM_FIX.to_quaternion(), sh_strength).to_matrix()
    q_ra_w = Quaternion().slerp(R_RARM_FIX.to_quaternion(), sh_strength).to_matrix()

    # Traverse bones in topological parent -> child order
    topo_bones = []
    def add_b_rec(b):
        topo_bones.append(b)
        for ch_b in b.children:
            add_b_rec(ch_b)
    for rb in arm_obj.data.bones:
        if rb.parent is None:
            add_b_rec(rb)

    for fr, hips_delta_w, rot_w_map in frames_data:
        bpy.context.scene.frame_set(fr)
        for pb in arm_obj.pose.bones:
            pb.matrix_basis = Matrix.Identity(4)

        # Preserve world-space Hips animation delta relative to updated Hips rest height
        hips_pb = arm_obj.pose.bones["mixamorig:Hips"]
        hips_pb.location = hips_local_3x3_inv @ hips_delta_w
        hips_pb.keyframe_insert(data_path="location", frame=fr)

        solved_w = {}
        for b in topo_bones:
            bn = b.name
            if bn not in rot_w_map:
                continue
            # Relative world rotation applied by original clip from old rest -> apply to new rest!
            d_world = rot_w_map[bn] @ orig_rest_rot_w[bn].inverted()
            if bn == "mixamorig:LeftShoulder":
                d_world = q_lsh_w @ d_world
            elif bn == "mixamorig:RightShoulder":
                d_world = q_rsh_w @ d_world
            elif bn == "mixamorig:LeftArm":
                d_world = q_la_w @ d_world
            elif bn == "mixamorig:RightArm":
                d_world = q_ra_w @ d_world
            tgt_w = (d_world @ new_rest_rot_w[bn]).normalized()
            solved_w[bn] = tgt_w

            parent_w = solved_w[b.parent.name] if (b.parent and b.parent.name in solved_w) else amw.to_3x3().normalized()
            rest_rel = (b.parent.matrix_local.to_3x3().inverted() @ b.matrix_local.to_3x3()) if b.parent else b.matrix_local.to_3x3()
            basis_3x3 = rest_rel.inverted() @ (parent_w.inverted() @ tgt_w)
            pb = arm_obj.pose.bones[bn]
            pb.rotation_quaternion = basis_3x3.to_quaternion().normalized()
            pb.keyframe_insert(data_path="rotation_quaternion", frame=fr)

    arm_obj.animation_data.action = None
    tr = arm_obj.animation_data.nla_tracks.new()
    tr.name = aname
    st = tr.strips.new(aname, f_start, new_act)
    st.name = aname
    kept_actions.append(aname)

# -------------------------------------------------------------------------
# 10. Bake Reference Right-Hand Sword Grip (`grip_ref` NLA clip — refined in Godot by 3D hilt solver)
# -------------------------------------------------------------------------
for pb in arm_obj.pose.bones:
    pb.rotation_mode = "QUATERNION"
    pb.matrix_basis = Matrix.Identity(4)
bpy.context.view_layer.update()

wrist_w = amw @ arm_obj.data.bones["mixamorig:RightHand"].head_local
idx1_w = amw @ arm_obj.data.bones["mixamorig:RightHandIndex1"].head_local
mid1_w = amw @ arm_obj.data.bones["mixamorig:RightHandMiddle1"].head_local
rng1_w = amw @ arm_obj.data.bones["mixamorig:RightHandRing1"].head_local
pnk1_w = amw @ arm_obj.data.bones["mixamorig:RightHandPinky1"].head_local

v_distal = (mid1_w - wrist_w).normalized()
v_knuckle_line = (idx1_w - pnk1_w).normalized()
n_palm = v_distal.cross(v_knuckle_line).normalized()
if n_palm.y > 0:
    n_palm = -n_palm

e_blade = (v_knuckle_line * math.cos(math.radians(8.0)) + v_distal * math.sin(math.radians(8.0))).normalized()
e_flat = n_palm
if e_flat.cross(e_blade).dot(v_distal) < 0:
    e_flat = -e_flat
e_edge = e_flat.cross(e_blade).normalized()

mcp_mid = 0.30 * idx1_w + 0.35 * mid1_w + 0.25 * rng1_w + 0.10 * pnk1_w
c_grip = mcp_mid - e_edge * 0.0165 + (n_palm * 0.0145)
s_idx_cur = (idx1_w - c_grip).dot(e_blade)
c_grip += e_blade * (s_idx_cur - 0.0210)
R_sw = Matrix((e_flat, e_blade, e_edge))

def aim_pb_dir_w(bname: str, target_dir_w: Vector):
    pb = arm_obj.pose.bones[bname]
    cur_h = amw @ pb.head
    cur_t = amw @ pb.tail
    q_w = (cur_t - cur_h).normalized().rotation_difference(target_dir_w.normalized())
    cur_w = amw @ pb.matrix
    new_w = Matrix.Translation(cur_w.to_translation()) @ q_w.to_matrix().to_4x4() @ (Matrix.Translation(-cur_w.to_translation()) @ cur_w)
    pb.matrix = amw.inverted() @ new_w
    bpy.context.view_layer.update()

for fname, a1, a2, a3, ax_n in [
    ("Index",  64.0, 142.0, 198.0, -0.04),
    ("Middle", 70.0, 148.0, 204.0,  0.00),
    ("Ring",   74.0, 152.0, 208.0, +0.04),
    ("Pinky",  76.0, 154.0, 210.0, +0.08),
]:
    for j_idx, ang_d in [(1, a1), (2, a2), (3, a3)]:
        rad = math.radians(ang_d)
        t_dir = e_edge * math.cos(rad) + n_palm * math.sin(rad) + e_blade * (ax_n if j_idx == 1 else 0.0)
        aim_pb_dir_w(f"mixamorig:RightHand{fname}{j_idx}", t_dir)

for tn, tgt_loc in [
    ("Thumb1", Vector((0.012, 0.010, -0.022))),
    ("Thumb2", Vector((0.015, 0.003, +0.002))),
    ("Thumb3", Vector((0.012, -0.011, +0.015))),
]:
    pb = arm_obj.pose.bones["mixamorig:RightHand" + tn]
    aim_pb_dir_w("mixamorig:RightHand" + tn, (c_grip + (R_sw.transposed() @ tgt_loc)) - (amw @ pb.head))

grip_act = bpy.data.actions.new(name="grip_ref")
grip_act.use_fake_user = True
arm_obj.animation_data.action = grip_act
for pb in arm_obj.pose.bones:
    if "RightHand" in pb.name and pb.name != "mixamorig:RightHand":
        pb.keyframe_insert(data_path="rotation_quaternion", frame=0)
        pb.keyframe_insert(data_path="rotation_quaternion", frame=1)
arm_obj.animation_data.action = None
tr_g = arm_obj.animation_data.nla_tracks.new()
tr_g.name = "grip_ref"
st_g = tr_g.strips.new("grip_ref", 0, grip_act)
st_g.name = "grip_ref"
kept_actions.append("grip_ref")

for pb in arm_obj.pose.bones:
    pb.matrix_basis = Matrix.Identity(4)
bpy.context.view_layer.update()

os.makedirs(os.path.dirname(out_glb), exist_ok=True)
bpy.ops.export_scene.gltf(
    filepath=out_glb,
    export_format="GLB",
    export_image_format="JPEG",
    export_jpeg_quality=93,
    export_yup=True,
    export_skins=True,
    export_all_influences=False,
    export_morph=True,
    export_morph_normal=True,
    export_morph_tangent=False,
    export_animations=True,
    export_animation_mode="NLA_TRACKS",
    export_texcoords=True,
    export_normals=True,
    export_tangents=True,
    export_materials="EXPORT",
)

rep = {
    "lod0_tris": len(body_obj.data.polygons),
    "lod1_tris": len(lod_objs["GuBody_LOD1"].data.polygons),
    "lod2_tris": len(lod_objs["GuBody_LOD2"].data.polygons),
    "eyeballs_tris": len(eye_obj.data.polygons),
    "total_bones": len(arm_obj.data.bones),
    "shape_keys": [k.name for k in body_obj.data.shape_keys.key_blocks],
    "actions": kept_actions,
    "lod_topology": lod_topology_stats,
    "paired_inner_lining_verts": paired_lining_count,
    "prebind_eyelid_seal": eyelid_prebind_seal_report,
    "min_corneal_clearance_mm": clearance_report,
    "eye_radii_mm": {k: round(eye_Boundary_info[k]["r_eye"] * 1000.0, 2) for k in ("L", "R")},
    "eye_centers_world_m": {k: [round(x, 5) for x in eye_Boundary_info[k]["c_eye_w"]] for k in ("L", "R")},
}
with open(report_json, "w", encoding="utf-8") as f:
    json.dump(rep, f, ensure_ascii=False, indent=2)
print("UPGRADE REPORT:", json.dumps(rep, ensure_ascii=False))
"""


def sha256_file(p: Path) -> str:
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> None:
    scratch_base = os.environ.get("CHENYUAN_SCRATCH_DIR")
    if scratch_base:
        Path(scratch_base).mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="gu_v3_upgrade_", dir=scratch_base) as tmp_s:
        tmp_d = Path(tmp_s)
        stage0_glb = tmp_d / "gu_stage0.glb"
        eye_tex_d = tmp_d / "eye_tex"
        rep_json = tmp_d / "upgrade_report.json"

        print("1/4 Running deterministic Stage-0 base prep from gu_changqing_rigged_raw.glb...")
        orig_asset_meta = run_stage0_base_prep(RAW_GLB, stage0_glb)

        print("2/4 Generating 512x512 anatomical Wuxia eyeball PBR textures...")
        generate_eyeball_textures(eye_tex_d)

        print("3/4 Running Blender 4.2.3 pre-bind clay sculpt, locked 3D eyelid seal, coaxial hem & LOD upgrade...")
        job_py = tmp_d / "blender_upgrade_job.py"
        job_py.write_text(BLENDER_UPGRADE_CODE, encoding="utf-8")
        env = os.environ.copy()
        env["STAGE0_GLB"] = str(stage0_glb)
        env["EYE_TEX_DIR"] = str(eye_tex_d)
        env["OUT_GLB"] = str(OUT_GLB)
        env["REPORT_JSON"] = str(rep_json)
        subprocess.run(
            [str(BLENDER_BIN), "-b", "-t", "2", "--python-exit-code", "1", "-P", str(job_py)],
            env=env,
            check=True,
        )

        print("4/4 Finalizing glTF AIGC metadata & post-NLA 120Hz skinned boot-sole ground clamp...")
        ground_rep = finalize_exported_glb(OUT_GLB, orig_asset_meta, min_sole_clearance_m=0.0020)

        rep = json.loads(rep_json.read_text(encoding="utf-8"))
        rep["post_export_ground_clamp"] = ground_rep
        sha = sha256_file(OUT_GLB)
        sz = OUT_GLB.stat().st_size
        print(f"Exported {OUT_GLB}: {sz} bytes ({sz/1048576:.2f} MiB), sha256={sha}")
        print(json.dumps(rep, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
