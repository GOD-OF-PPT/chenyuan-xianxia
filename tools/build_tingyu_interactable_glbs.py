#!/usr/bin/env python3
"""Deterministic builder for the 5 Tingyu Town Tripo interactable runtime GLBs (TA-08 / AB-13 / Spec 2.7).

Reads unmodified 4K static masters from `assets_src/tripo-batch-tingyu-interactables/` (PR #55),
invokes `tools/blender_ch01_tripo_worker.py` in isolated XDG directories to produce meter-calibrated
`LOD0 + LOD1` runtime `.glb` files at `project/assets/models/world/prop_*.glb` (`512x512` PBR WebP,
`Y=0` grounded, `+Z` forward), preserves original Tripo `asset.generator` metadata without fabricating
fields, writes `.glb.import` sidecars, and registers SHA-256 provenance in `docs/asset-manifest.json`.
"""

from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
from typing import Any

REPO_ROOT = Path(__file__).resolve().parent.parent
BATCH_DIR = REPO_ROOT / "assets_src" / "tripo-batch-tingyu-interactables"
WORKER_PY = REPO_ROOT / "tools" / "blender_ch01_tripo_worker.py"
MANIFEST_PATH = REPO_ROOT / "docs" / "asset-manifest.json"
REPORT_OUT = REPO_ROOT / "assets_src" / "painted_bg" / "tingyu_town" / "qa" / "tingyu_interactables_runtime_report.json"


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def read_source_position_bounds(glb_path: Path) -> tuple[list[float], list[float], dict[str, Any]]:
    raw = glb_path.read_bytes()
    jlen, _ = struct.unpack_from("<I4s", raw, 12)
    gltf = json.loads(raw[20 : 20 + jlen].decode("utf-8"))
    pos_idx = gltf["meshes"][0]["primitives"][0]["attributes"]["POSITION"]
    acc = gltf["accessors"][pos_idx]
    return [float(x) for x in acc["min"]], [float(x) for x in acc["max"]], dict(gltf.get("asset", {}))


def build_anisotropic_centered_matrix(
    bmin: list[float],
    bmax: list[float],
    target_xyz: list[float],
) -> list[list[float]]:
    ext = [max(1e-6, bmax[i] - bmin[i]) for i in range(3)]
    sx = float(target_xyz[0]) / ext[0]
    sy = float(target_xyz[1]) / ext[1]
    sz = float(target_xyz[2]) / ext[2]
    cx = 0.5 * (bmin[0] + bmax[0])
    cz = 0.5 * (bmin[2] + bmax[2])
    return [
        [sx, 0.0, 0.0, -cx * sx],
        [0.0, sy, 0.0, -bmin[1] * sy],
        [0.0, 0.0, sz, -cz * sz],
        [0.0, 0.0, 0.0, 1.0],
    ]


def preserve_provider_asset_header(src_asset_meta: dict[str, Any], dst_glb: Path) -> None:
    raw = dst_glb.read_bytes()
    magic, ver, _ = struct.unpack_from("<4sII", raw, 0)
    dj_len, dj_type = struct.unpack_from("<I4s", raw, 12)
    dst_gltf = json.loads(raw[20 : 20 + dj_len].decode("utf-8"))
    rest_chunks = raw[20 + dj_len :]

    merged_asset = dict(dst_gltf.get("asset", {}))
    merged_asset["generator"] = src_asset_meta.get("generator", "Tripo")
    extras: dict[str, Any] = {}
    if isinstance(src_asset_meta.get("extras"), dict):
        extras.update(src_asset_meta["extras"])
    extras["runtime_pipeline"] = "tools/build_tingyu_interactable_glbs.py + tools/blender_ch01_tripo_worker.py"
    merged_asset["extras"] = extras
    dst_gltf["asset"] = merged_asset

    new_json_bytes = json.dumps(dst_gltf, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    pad = (4 - (len(new_json_bytes) % 4)) % 4
    new_json_bytes += b" " * pad
    new_total = 12 + 8 + len(new_json_bytes) + len(rest_chunks)

    out = bytearray()
    out += struct.pack("<4sII", magic, ver, new_total)
    out += struct.pack("<I4s", len(new_json_bytes), dj_type)
    out += new_json_bytes
    out += rest_chunks
    dst_glb.write_bytes(bytes(out))


def write_import_sidecar(target_rel: str) -> None:
    res_path = "res://" + target_rel[len("project/") :]
    imp_path = REPO_ROOT / (target_rel + ".import")
    uid_str = ""
    if imp_path.is_file():
        for ln in imp_path.read_text(encoding="utf-8").splitlines():
            if ln.startswith("uid="):
                uid_str = ln
                break
    if not uid_str:
        h = hashlib.md5(res_path.encode("utf-8")).hexdigest()[:12]
        uid_str = f'uid="uid://trp{h}"'

    content = f"""[remap]

importer="scene"
importer_version=1
type="PackedScene"
{uid_str}

[deps]

source_file="{res_path}"

[params]

nodes/root_type=""
nodes/root_name=""
nodes/apply_root_scale=true
nodes/root_scale=1.0
nodes/import_as_skeleton_bones=false
meshes/ensure_tangents=false
meshes/generate_lods=false
meshes/create_shadow_meshes=false
meshes/light_baking=1
meshes/lightmap_texel_size=0.2
meshes/force_disable_compression=false
skins/use_named_skins=true
animation/import=false
animation/fps=20
animation/trimming=false
animation/remove_immutable_tracks=true
animation/import_rest_as_RESET=false
import_script/path="res://src/presentation/world3d/actors/tripo_glb_post_import.gd"
_subresources={{}}
gltf/naming_version=1
gltf/embedded_image_handling=3
"""
    imp_path.write_text(content, encoding="utf-8")


def main() -> int:
    dm_path = BATCH_DIR / "delivery-manifest.json"
    if not dm_path.is_file():
        print(f"ERROR: Missing {dm_path}", file=sys.stderr)
        return 2
    dm = json.loads(dm_path.read_text(encoding="utf-8"))

    work_dir = Path("/tmp/tingyu_interactables_blender_build")
    if work_dir.exists():
        shutil.rmtree(work_dir)
    for sub in ("cfg", "cache", "data", "tmp"):
        (work_dir / sub).mkdir(parents=True, exist_ok=True)

    worker_entries: list[dict[str, Any]] = []
    meta_by_slug: dict[str, dict[str, Any]] = {}

    for item in dm["assets"]:
        slug = item["asset_id"]
        src_rel = f"assets_src/tripo-batch-tingyu-interactables/{item['source_file']}"
        src_path = REPO_ROOT / src_rel
        dst_rel = f"project/assets/models/world/{slug}.glb"
        dst_path = REPO_ROOT / dst_rel

        bmin, bmax, src_asset_meta = read_source_position_bounds(src_path)
        target_xyz = [float(v) for v in item["target_dimensions_m_xyz"]]
        lod0_cap = int(item["runtime_lod_budget"]["LOD0"])
        lod1_cap = int(item["runtime_lod_budget"]["LOD1"])

        # Aim at 76% of cap so post-decimate manifold regularization stays strictly <= budget
        worker_entries.append({
            "slug": slug,
            "src_glb": str(src_path),
            "dst_glb": str(dst_path),
            "kind": "world",
            "tex_dim": 512,
            "lod0_tris": int(lod0_cap * 0.92),
            "lod1_tris": int(lod1_cap * 0.92),
            "lod0_cap": lod0_cap,
            "lod1_cap": lod1_cap,
            "gltf_matrix": build_anisotropic_centered_matrix(bmin, bmax, target_xyz),
            "ground_y_zero": True,
        })
        meta_by_slug[slug] = {
            "item": item,
            "src_rel": src_rel,
            "dst_rel": dst_rel,
            "src_asset_meta": src_asset_meta,
            "lod0_cap": lod0_cap,
            "lod1_cap": lod1_cap,
            "target_xyz": target_xyz,
        }

    spec_json = work_dir / "spec.json"
    rep_json = work_dir / "report.json"
    wrap_py = work_dir / "tingyu_blender_entry.py"
    spec_json.write_text(json.dumps(worker_entries, indent=2), encoding="utf-8")
    wrap_py.write_text(
        f"""import json, sys, bpy
sys.path.insert(0, {repr(str(REPO_ROOT / 'tools'))})
import blender_ch01_tripo_worker as w

def count_tris(obj):
    return sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)

def trim_to_cap(obj, cap):
    import bmesh
    for step in range(4):
        cur = count_tris(obj)
        if cur <= cap:
            break
        if step >= 1:
            bm = bmesh.new()
            bm.from_mesh(obj.data)
            bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=0.004 * step)
            bmesh.ops.triangulate(bm, faces=list(bm.faces))
            bm.to_mesh(obj.data)
            bm.free()
            obj.data.update()
            cur = count_tris(obj)
            if cur <= cap:
                break
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new(name="CapTrim", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = max(0.08, min(0.95, float(int(cap * 0.92)) / float(cur)))
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)

argv = sys.argv[sys.argv.index("--") + 1:]
spec_path = argv[argv.index("--spec-json") + 1]
out_path = argv[argv.index("--report-json") + 1]
entries = json.loads(open(spec_path, "r", encoding="utf-8").read())
results = []
for e in entries:
    res = w.process_entry(e)
    lod0_obj = next(o for o in bpy.data.objects if o.type == "MESH" and o.name.endswith("_LOD0"))
    lod1_obj = next(o for o in bpy.data.objects if o.type == "MESH" and o.name.endswith("_LOD1"))
    need_reexport = False
    if count_tris(lod0_obj) > int(e["lod0_cap"]):
        trim_to_cap(lod0_obj, int(e["lod0_cap"]))
        need_reexport = True
    if count_tris(lod1_obj) > int(e["lod1_cap"]):
        trim_to_cap(lod1_obj, int(e["lod1_cap"]))
        need_reexport = True
    if need_reexport:
        bpy.ops.export_scene.gltf(
            filepath=e["dst_glb"],
            export_format="GLB",
            export_yup=True,
            export_apply=False,
            export_texcoords=True,
            export_normals=True,
            export_tangents=False,
            export_materials="EXPORT",
            export_image_format="WEBP",
            export_image_quality=86,
            export_skins=False,
            export_morph=False,
            export_animations=False,
        )
        res["lod0_tris"] = count_tris(lod0_obj)
        res["lod1_tris"] = count_tris(lod1_obj)
    results.append(res)
open(out_path, "w", encoding="utf-8").write(json.dumps(results, indent=2))
""",
        encoding="utf-8",
    )

    env = dict(os.environ)
    env["PATH"] = os.pathsep.join(p for p in env.get("PATH", "").split(os.pathsep) if "pyenv" not in p)
    env.pop("PYTHONPATH", None)
    env.pop("PYTHONHOME", None)
    env["XDG_CONFIG_HOME"] = str(work_dir / "cfg")
    env["XDG_CACHE_HOME"] = str(work_dir / "cache")
    env["XDG_DATA_HOME"] = str(work_dir / "data")
    env["TMPDIR"] = str(work_dir / "tmp")

    blender_bin = shutil.which("blender") or "/usr/bin/blender"
    cmd = [
        blender_bin,
        "-b",
        "-noaudio",
        "--factory-startup",
        "-t",
        "4",
        "--python-exit-code",
        "1",
        "-P",
        str(wrap_py),
        "--",
        "--spec-json",
        str(spec_json),
        "--report-json",
        str(rep_json),
    ]
    proc = subprocess.run(cmd, env=env, capture_output=True, text=True, check=False)
    if proc.returncode != 0 or not rep_json.is_file():
        print(proc.stdout[-2000:], file=sys.stderr)
        print(proc.stderr[-2000:], file=sys.stderr)
        raise RuntimeError(f"Blender worker failed with exit code {proc.returncode}")

    results = json.loads(rep_json.read_text(encoding="utf-8"))
    manifest_doc = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    assets_list: list[dict[str, Any]] = manifest_doc.get("assets", [])
    by_path = {a.get("path", ""): a for a in assets_list}

    blender_ver_proc = subprocess.run([blender_bin, "--version"], capture_output=True, text=True, check=False)
    blender_ver_line = (blender_ver_proc.stdout.splitlines() or ["Blender headless"])[0].strip()

    report_items: list[dict[str, Any]] = []
    total_bytes = 0
    for res in results:
        slug = res["slug"]
        m = meta_by_slug[slug]
        dst_path = REPO_ROOT / m["dst_rel"]
        preserve_provider_asset_header(m["src_asset_meta"], dst_path)
        write_import_sidecar(m["dst_rel"])

        t0 = int(res["lod0_tris"])
        t1 = int(res["lod1_tris"])
        if t0 > m["lod0_cap"] or t1 > m["lod1_cap"]:
            raise AssertionError(
                f"{slug} exceeded LOD budget: LOD0={t0}/{m['lod0_cap']}, LOD1={t1}/{m['lod1_cap']}"
            )
        fsize = dst_path.stat().st_size
        total_bytes += fsize
        sha = sha256_file(dst_path)
        prov_rel = str(Path(m["src_rel"]).parent / "provenance.json").replace("\\", "/")
        lic_rel = str(Path(m["src_rel"]).parent / "LICENSE.md").replace("\\", "/")

        # Update source master status in manifest without altering its SHA
        if m["src_rel"] in by_path:
            by_path[m["src_rel"]]["intended_runtime_target"] = m["dst_rel"]
            by_path[m["src_rel"]]["runtime_status"] = (
                f"4K static source master (unmodified); runtime LOD0/LOD1 derivative integrated at {m['dst_rel']}."
            )

        rt_entry = {
            "path": m["dst_rel"],
            "source_path": m["src_rel"],
            "category": "models_3d_tripo_world",
            "dimensions": (
                f"Runtime LOD0={t0} / LOD1={t1} tris; size={res['gltf_size']}m (+Z forward, Y=0 ground); "
                f"512x512 WebP PBR from ({m['item']['triangles']} tris 4096x4096 master)"
            ),
            "sha256": sha,
            "creation_method": (
                f"tools/build_tingyu_interactable_glbs.py + tools/blender_ch01_tripo_worker.py "
                f"({blender_ver_line} headless LOD0/LOD1 decimation, target meter calibration {m['target_xyz']}m, "
                f"Y=0 grounding, 512x512 WebP PBR & original Tripo generator header preservation) from {m['src_rel']} | "
                f"Tripo Studio H3.5 Preview Ultra 4K PBR+Delight (exact prompts/tasks in {prov_rel})."
            ),
            "generated_date": "2026-12-05",
            "license": f"Tripo platform User Assets terms (2026-11-13), section 5.2; {lic_rel}; https://www.tripo3d.ai/terms",
            "provenance_path": prov_rel,
        }
        if m["dst_rel"] in by_path:
            by_path[m["dst_rel"]].update(rt_entry)
        else:
            assets_list.append(rt_entry)
            by_path[m["dst_rel"]] = rt_entry

        report_items.append({
            "slug": slug,
            "runtime_path": m["dst_rel"],
            "bytes": fsize,
            "sha256": sha,
            "lod0_tris": t0,
            "lod0_budget": m["lod0_cap"],
            "lod1_tris": t1,
            "lod1_budget": m["lod1_cap"],
            "target_size_m": m["target_xyz"],
            "measured_size_m": res["gltf_size"],
            "measured_min_m": res["gltf_min"],
            "measured_max_m": res["gltf_max"],
        })

    MANIFEST_PATH.write_text(json.dumps(manifest_doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    REPORT_OUT.parent.mkdir(parents=True, exist_ok=True)
    REPORT_OUT.write_text(
        json.dumps(
            {
                "blender_version": blender_ver_line,
                "total_runtime_glb_bytes": total_bytes,
                "total_runtime_glb_mb": round(total_bytes / (1024.0 * 1024.0), 3),
                "assets": report_items,
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    shutil.rmtree(work_dir, ignore_errors=True)
    print(
        f"[build_tingyu_interactable_glbs] Built 5 runtime GLBs "
        f"(total={total_bytes / (1024.0 * 1024.0):.3f} MB), report={REPORT_OUT}"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
