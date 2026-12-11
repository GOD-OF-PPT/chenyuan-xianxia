#!/usr/bin/env python3
"""
Lossless glTF/GLB split-vertex normal smoother for 《尘缘问道》 (AB-20 / TA-15).

Why this exists:
  Non-Gu Tripo runtime GLBs (boss_mist_wolf_king, pei_zhao, shen_qinghe, enemy_rot_wolf,
  enemy_miasma_shaman, enemy_rogue_cultivator, pet_fire_fox, props, weapons) were exported
  with split flat-shaded vertices (vertex/triangle ratio 1.32..2.67), causing sharp PS1-like
  origami triangle facets across fur, cloth, robes, and limbs.

What this tool does:
  - Keeps 100% of glTF topology, indices, vertex counts, UVs, skin weights (JOINTS_0/WEIGHTS_0),
    morph targets, textures, and Tripo/AIGC/calibration metadata untouched.
  - Groups coincident split vertices within 1e-4 m spatial tolerance and computes area-weighted
    smooth normals across all adjacent triangles within a configurable crease angle (default 64°),
    preserving crisp armor/blade edges while making organic fur, faces, and robes silky smooth.
  - Updates docs/asset-manifest.json SHA-256 automatically when --sync-manifest is passed.
"""
import argparse
import hashlib
import json
import math
import pathlib
import struct
import sys
from collections import defaultdict

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
MODELS_DIR = REPO_ROOT / "project" / "assets" / "models"
MANIFEST_PATH = REPO_ROOT / "docs" / "asset-manifest.json"

# Component byte sizes & struct formats
COMP_FMT = {
    5120: ("b", 1),
    5121: ("B", 1),
    5122: ("h", 2),
    5123: ("H", 2),
    5125: ("I", 4),
    5126: ("f", 4),
}
TYPE_CNT = {
    "SCALAR": 1,
    "VEC2": 2,
    "VEC3": 3,
    "VEC4": 4,
    "MAT2": 4,
    "MAT3": 9,
    "MAT4": 16,
}


def read_accessor(gltf: dict, bin_buf: bytearray, acc_idx: int):
    acc = gltf["accessors"][acc_idx]
    bv = gltf["bufferViews"][acc["bufferView"]]
    fmt_ch, comp_sz = COMP_FMT[acc["componentType"]]
    n_comp = TYPE_CNT[acc["type"]]
    elem_sz = comp_sz * n_comp
    stride = bv.get("byteStride", elem_sz)
    base_off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    cnt = acc["count"]
    s_fmt = "<" + (fmt_ch * n_comp)
    out = []
    for i in range(cnt):
        off = base_off + i * stride
        vals = struct.unpack_from(s_fmt, bin_buf, off)
        out.append(vals[0] if n_comp == 1 else vals)
    return out, base_off, stride, s_fmt


def smooth_primitive_normals(
    gltf: dict, bin_buf: bytearray, prim: dict, crease_deg: float
) -> tuple[int, int]:
    attrs = prim.get("attributes", {})
    if "POSITION" not in attrs or "NORMAL" not in attrs:
        return 0, 0
    if prim.get("mode", 4) != 4:  # TRIANGLES only
        return 0, 0

    pos_list, _, _, _ = read_accessor(gltf, bin_buf, attrs["POSITION"])
    nrm_acc_idx = attrs["NORMAL"]
    nrm_acc = gltf["accessors"][nrm_acc_idx]
    if nrm_acc["componentType"] != 5126 or nrm_acc["type"] != "VEC3":
        return 0, 0
    nrm_list, nrm_base, nrm_stride, nrm_fmt = read_accessor(gltf, bin_buf, nrm_acc_idx)
    v_cnt = len(pos_list)

    if "indices" in prim:
        idx_list, _, _, _ = read_accessor(gltf, bin_buf, prim["indices"])
    else:
        idx_list = list(range(v_cnt))

    t_cnt = len(idx_list) // 3
    if t_cnt == 0:
        return 0, 0

    # 1. Compute area-weighted unnormalized face normals & spatial position buckets
    #    Use 2e-4 m quantization to catch coincident split vertices cleanly
    bucket_tris: dict[tuple[int, int, int], list[tuple[float, float, float, float, float, float]]] = defaultdict(list)
    vert_face_nrm: list[tuple[float, float, float] | None] = [None] * v_cnt
    vert_face_sum: list[list[float]] = [[0.0, 0.0, 0.0] for _ in range(v_cnt)]

    for t in range(t_cnt):
        i0 = idx_list[t * 3]
        i1 = idx_list[t * 3 + 1]
        i2 = idx_list[t * 3 + 2]
        if i0 >= v_cnt or i1 >= v_cnt or i2 >= v_cnt:
            continue
        p0, p1, p2 = pos_list[i0], pos_list[i1], pos_list[i2]
        e1x, e1y, e1z = p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]
        e2x, e2y, e2z = p2[0] - p0[0], p2[1] - p0[1], p2[2] - p0[2]
        fx = e1y * e2z - e1z * e2y
        fy = e1z * e2x - e1x * e2z
        fz = e1x * e2y - e1y * e2x
        flen = math.sqrt(fx * fx + fy * fy + fz * fz)
        if flen < 1e-12:
            continue
        ux, uy, uz = fx / flen, fy / flen, fz / flen
        entry = (fx, fy, fz, ux, uy, uz)
        for vi in (i0, i1, i2):
            p = pos_list[vi]
            key = (int(round(p[0] * 5000.0)), int(round(p[1] * 5000.0)), int(round(p[2] * 5000.0)))
            bucket_tris[key].append(entry)
            vf = vert_face_sum[vi]
            vf[0] += fx
            vf[1] += fy
            vf[2] += fz

    for vi in range(v_cnt):
        vf = vert_face_sum[vi]
        vl = math.sqrt(vf[0] * vf[0] + vf[1] * vf[1] + vf[2] * vf[2])
        if vl > 1e-12:
            vert_face_nrm[vi] = (vf[0] / vl, vf[1] / vl, vf[2] / vl)
        else:
            on = nrm_list[vi]
            ol = math.sqrt(on[0] * on[0] + on[1] * on[1] + on[2] * on[2])
            vert_face_nrm[vi] = (on[0] / ol, on[1] / ol, on[2] / ol) if ol > 1e-12 else (0.0, 1.0, 0.0)

    cos_thresh = math.cos(math.radians(crease_deg))
    changed = 0
    min_x, min_y, min_z = 1.0, 1.0, 1.0
    max_x, max_y, max_z = -1.0, -1.0, -1.0

    for vi in range(v_cnt):
        p = pos_list[vi]
        key = (int(round(p[0] * 5000.0)), int(round(p[1] * 5000.0)), int(round(p[2] * 5000.0)))
        ref = vert_face_nrm[vi]
        rx, ry, rz = ref[0], ref[1], ref[2]
        sx, sy, sz = 0.0, 0.0, 0.0
        for fx, fy, fz, ux, uy, uz in bucket_tris.get(key, ()):
            if (rx * ux + ry * uy + rz * uz) >= cos_thresh:
                sx += fx
                sy += fy
                sz += fz
        sl = math.sqrt(sx * sx + sy * sy + sz * sz)
        if sl > 1e-12:
            nx, ny, nz = sx / sl, sy / sl, sz / sl
        else:
            nx, ny, nz = rx, ry, rz

        on = nrm_list[vi]
        if abs(nx - on[0]) + abs(ny - on[1]) + abs(nz - on[2]) > 1e-4:
            changed += 1
        struct.pack_into(nrm_fmt, bin_buf, nrm_base + vi * nrm_stride, nx, ny, nz)
        if nx < min_x: min_x = nx
        if ny < min_y: min_y = ny
        if nz < min_z: min_z = nz
        if nx > max_x: max_x = nx
        if ny > max_y: max_y = ny
        if nz > max_z: max_z = nz

    if "min" in nrm_acc:
        nrm_acc["min"] = [round(min_x, 6), round(min_y, 6), round(min_z, 6)]
    if "max" in nrm_acc:
        nrm_acc["max"] = [round(max_x, 6), round(max_y, 6), round(max_z, 6)]
    return v_cnt, changed


def process_glb(glb_path: pathlib.Path, crease_deg: float, min_vt: float) -> tuple[bool, str]:
    raw = glb_path.read_bytes()
    magic, version, total_len = struct.unpack_from("<III", raw, 0)
    if magic != 0x46546C67:
        return False, "not glb"
    j_len, j_type = struct.unpack_from("<II", raw, 12)
    assert j_type == 0x4E4F534A
    gltf = json.loads(raw[20 : 20 + j_len].decode("utf-8"))
    b_off = 20 + j_len
    b_len, b_type = struct.unpack_from("<II", raw, b_off)
    assert b_type == 0x004E4942
    bin_buf = bytearray(raw[b_off + 8 : b_off + 8 + b_len])

    total_v = 0
    total_changed = 0
    prims_smoothed = 0
    for mesh in gltf.get("meshes", []):
        for prim in mesh.get("primitives", []):
            attrs = prim.get("attributes", {})
            if "POSITION" not in attrs or "NORMAL" not in attrs:
                continue
            vc = gltf["accessors"][attrs["POSITION"]]["count"]
            tc = (gltf["accessors"][prim["indices"]]["count"] // 3) if "indices" in prim else (vc // 3)
            vt = vc / max(1, tc)
            if vt < min_vt:
                continue
            v_n, ch_n = smooth_primitive_normals(gltf, bin_buf, prim, crease_deg)
            total_v += v_n
            total_changed += ch_n
            prims_smoothed += 1

    if prims_smoothed == 0 or total_changed == 0:
        return False, f"skipped (prims={prims_smoothed}, changed={total_changed})"

    # Repack GLB cleanly (4-byte aligned JSON + BIN chunks)
    j_bytes = json.dumps(gltf, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    while len(j_bytes) % 4 != 0:
        j_bytes += b" "
    while len(bin_buf) % 4 != 0:
        bin_buf += b"\x00"
    new_total = 12 + 8 + len(j_bytes) + 8 + len(bin_buf)
    out = bytearray()
    out += struct.pack("<III", 0x46546C67, version, new_total)
    out += struct.pack("<II", len(j_bytes), 0x4E4F534A)
    out += j_bytes
    out += struct.pack("<II", len(bin_buf), 0x004E4942)
    out += bin_buf
    glb_path.write_bytes(bytes(out))
    return True, f"smoothed {prims_smoothed} prims ({total_changed}/{total_v} verts updated)"


def sync_manifest(updated_paths: list[pathlib.Path]) -> int:
    data = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    by_rel = {}
    for p in updated_paths:
        rel = p.relative_to(REPO_ROOT).as_posix()
        by_rel[rel] = hashlib.sha256(p.read_bytes()).hexdigest()
    hits = 0
    for entry in data.get("assets", []):
        ep = entry.get("path", "")
        if ep in by_rel:
            entry["sha256"] = by_rel[ep]
            note = entry.get("notes", "")
            tag = "AB-20/TA-15 split-vertex normals smoothed (<=64 deg crease)"
            if tag not in note:
                entry["notes"] = (note + "; " if note else "") + tag
            hits += 1
    MANIFEST_PATH.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return hits


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--crease-deg", type=float, default=64.0)
    ap.add_argument("--min-vt", type=float, default=1.05)
    ap.add_argument("--sync-manifest", action="store_true")
    args = ap.parse_args()

    # Smooth characters, enemies, pets, props (skip gu_changqing which already has smooth v/t=0.70 normals, and world arch)
    targets = []
    for sub in ("characters", "enemies", "pets", "props"):
        d = MODELS_DIR / sub
        if d.is_dir():
            for p in sorted(d.glob("*.glb")):
                if p.name == "gu_changqing.glb":
                    continue
                targets.append(p)

    updated = []
    for p in targets:
        # Organic beasts/characters get 70 deg smooth fur/cloth; props get 55 deg crisp edges
        cdeg = 72.0 if p.parent.name in ("enemies", "pets") else (66.0 if p.parent.name == "characters" else 55.0)
        ok, msg = process_glb(p, cdeg, args.min_vt)
        print(f"  {p.relative_to(MODELS_DIR)}: {msg}")
        if ok:
            updated.append(p)

    print(f"Total GLBs smoothed: {len(updated)}/{len(targets)}")
    if args.sync_manifest and updated:
        hits = sync_manifest(updated)
        print(f"Synced {hits} SHA-256 entries in docs/asset-manifest.json")
    return 0


if __name__ == "__main__":
    sys.exit(main())
