#!/usr/bin/env python3
"""Deterministic orchestrator for Chapter 1 24-asset Tripo runtime GLB generation & provenance (TA-08 / AB-13 v0.9.0).

1. Reads untouched 4K masters from `assets_src/tripo-batch-20261203-01/`;
2. Runs `tools/blender_ch01_tripo_worker.py` in parallel batches to produce all 24 calibrated `intended_runtime_target` `.glb` files;
3. Preserves original Tripo `asset.generator="Tripo"` and `asset.extras.AIGC` metadata inside every output `.glb` JSON header;
4. Writes explicit `.glb.import` sidecar files (`gltf/embedded_image_handling=3`, `tripo_glb_post_import.gd`).
"""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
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
BATCH_SRC = REPO_ROOT / "assets_src" / "tripo-batch-20261203-01"
WORKER_PY = REPO_ROOT / "tools" / "blender_ch01_tripo_worker.py"


def _cyclic_wpn_mat(sx: float, sy: float, sz: float, y_grip: float) -> list[list[float]]:
    """Map old_z -> +new_x*sx, old_x -> +new_y*sy, (old_y - y_grip) -> +new_z*sz (det = +1)."""
    return [
        [0.0, 0.0, sx, 0.0],
        [sy, 0.0, 0.0, 0.0],
        [0.0, sz, 0.0, -y_grip * sz],
        [0.0, 0.0, 0.0, 1.0],
    ]


def _staff_wpn_mat(sx: float, sy: float, sz: float, y_grip: float) -> list[list[float]]:
    """Map old_z -> -new_x*sx, old_x -> +new_y*sy, (old_y - y_grip) -> -new_z*sz (crystal at y=1 -> -Z tip, det = +1)."""
    return [
        [0.0, 0.0, -sx, 0.0],
        [sy, 0.0, 0.0, 0.0],
        [0.0, -sz, 0.0, +y_grip * sz],
        [0.0, 0.0, 0.0, 1.0],
    ]


def _dorsal_prop_mat(scale: float, y_center: float, z_back_touch: float) -> list[list[float]]:
    """Rotate 180 deg around Y (`new_x = -old_x`, `new_z = -old_z`) so +Z front ornament faces -Z character dorsal outward."""
    return [
        [-scale, 0.0, 0.0, 0.0],
        [0.0, scale, 0.0, -y_center * scale],
        [0.0, 0.0, -scale, z_back_touch * scale],
        [0.0, 0.0, 0.0, 1.0],
    ]


def _uniform_world_mat(scale: float) -> list[list[float]]:
    return [
        [scale, 0.0, 0.0, 0.0],
        [0.0, scale, 0.0, 0.0],
        [0.0, 0.0, scale, 0.0],
        [0.0, 0.0, 0.0, 1.0],
    ]


ASSET_SPECS: list[dict[str, Any]] = [
    {
        "dir": "01-wpn_gu_qingfeng_sword",
        "slug": "wpn_gu_qingfeng_sword",
        "target": "project/assets/models/weapons/wpn_gu_qingfeng_sword.glb",
        "kind": "weapon",
        "tex_dim": 512,
        "lod0_tris": 3400,
        "lod1_tris": 1050,
        "gltf_matrix": _cyclic_wpn_mat(0.46, 0.80, 1.004, 0.802),
    },
    {
        "dir": "02-wpn_gu_scabbard",
        "slug": "wpn_gu_scabbard",
        "target": "project/assets/models/weapons/wpn_gu_scabbard.glb",
        "kind": "weapon",
        "tex_dim": 512,
        "lod0_tris": 3200,
        "lod1_tris": 1000,
        "gltf_matrix": _cyclic_wpn_mat(0.28, 0.52, 0.776, 1.075),
    },
    {
        "dir": "03-prop_gu_broken_jade_box",
        "slug": "prop_gu_broken_jade_box",
        "target": "project/assets/models/props/prop_gu_broken_jade_box.glb",
        "kind": "prop",
        "tex_dim": 512,
        "lod0_tris": 3400,
        "lod1_tris": 1150,
        "gltf_matrix": _dorsal_prop_mat(0.92, 0.50, -0.1015),
    },
    {
        "dir": "04-shen_qinghe",
        "slug": "shen_qinghe",
        "target": "project/assets/models/characters/shen_qinghe.glb",
        "kind": "humanoid",
        "target_height_m": 1.66,
        "tex_dim": 1024,
        "lod0_tris": 11500,
        "lod1_tris": 3800,
    },
    {
        "dir": "05-prop_shen_herb_basket",
        "slug": "prop_shen_herb_basket",
        "target": "project/assets/models/props/prop_shen_herb_basket.glb",
        "kind": "prop",
        "tex_dim": 512,
        "lod0_tris": 19500,
        "lod1_tris": 1250,
        "gltf_matrix": _dorsal_prop_mat(0.56, 0.48, -0.24),
    },
    {
        "dir": "06-pei_zhao",
        "slug": "pei_zhao",
        "target": "project/assets/models/characters/pei_zhao.glb",
        "kind": "humanoid",
        "target_height_m": 1.82,
        "tex_dim": 1024,
        "lod0_tris": 12800,
        "lod1_tris": 4000,
    },
    {
        "dir": "07-wpn_pei_frost_blade",
        "slug": "wpn_pei_frost_blade",
        "target": "project/assets/models/weapons/wpn_pei_frost_blade.glb",
        "kind": "weapon",
        "tex_dim": 512,
        "lod0_tris": 3400,
        "lod1_tris": 1100,
        "gltf_matrix": _cyclic_wpn_mat(0.44, 0.58, 1.04, 0.865),
    },
    {
        "dir": "08-boss_mist_wolf_king",
        "slug": "boss_mist_wolf_king",
        "target": "project/assets/models/enemies/boss_mist_wolf_king.glb",
        "kind": "quadruped",
        "scale_mult": 3.55,
        "tex_dim": 1024,
        "lod0_tris": 15000,
        "lod1_tris": 4800,
    },
    {
        "dir": "09-enemy_rot_wolf",
        "slug": "enemy_rot_wolf",
        "target": "project/assets/models/enemies/enemy_rot_wolf.glb",
        "kind": "quadruped",
        "scale_mult": 1.85,
        "tex_dim": 768,
        "lod0_tris": 12000,
        "lod1_tris": 3000,
    },
    {
        "dir": "10-enemy_rogue_cultivator",
        "slug": "enemy_rogue_cultivator",
        "target": "project/assets/models/enemies/enemy_rogue_cultivator.glb",
        "kind": "humanoid",
        "target_height_m": 1.78,
        "tex_dim": 768,
        "lod0_tris": 11800,
        "lod1_tris": 3100,
    },
    {
        "dir": "11-wpn_rogue_saber",
        "slug": "wpn_rogue_saber",
        "target": "project/assets/models/weapons/wpn_rogue_saber.glb",
        "kind": "weapon",
        "tex_dim": 512,
        "lod0_tris": 3200,
        "lod1_tris": 1000,
        "gltf_matrix": _cyclic_wpn_mat(0.46, 0.66, 0.98, 0.83),
    },
    {
        "dir": "12-enemy_miasma_shaman",
        "slug": "enemy_miasma_shaman",
        "target": "project/assets/models/enemies/enemy_miasma_shaman.glb",
        "kind": "humanoid",
        "target_height_m": 1.74,
        "tex_dim": 768,
        "lod0_tris": 13200,
        "lod1_tris": 3100,
    },
    {
        "dir": "13-wpn_shaman_staff",
        "slug": "wpn_shaman_staff",
        "target": "project/assets/models/weapons/wpn_shaman_staff.glb",
        "kind": "weapon",
        "tex_dim": 512,
        "lod0_tris": 10200,
        "lod1_tris": 1150,
        "gltf_matrix": _staff_wpn_mat(0.56, 0.62, 1.48, 0.44),
    },
    {
        "dir": "14-enemy_wood_golem",
        "slug": "enemy_wood_golem",
        "target": "project/assets/models/enemies/enemy_wood_golem.glb",
        "kind": "humanoid",
        "target_height_m": 2.26,
        "tex_dim": 768,
        "lod0_tris": 9800,
        "lod1_tris": 3400,
    },
    {
        "dir": "15-pet_fire_fox",
        "slug": "pet_fire_fox",
        "target": "project/assets/models/pets/pet_fire_fox.glb",
        "kind": "quadruped",
        "scale_mult": 1.08,
        "tex_dim": 768,
        "lod0_tris": 15200,
        "lod1_tris": 3400,
    },
    {
        "dir": "16-pet_spirit_turtle",
        "slug": "pet_spirit_turtle",
        "target": "project/assets/models/pets/pet_spirit_turtle.glb",
        "kind": "quadruped",
        "scale_mult": 1.32,
        "tex_dim": 768,
        "lod0_tris": 7600,
        "lod1_tris": 2600,
    },
    {
        "dir": "17-npc_elder",
        "slug": "npc_elder",
        "target": "project/assets/models/characters/npc_elder.glb",
        "kind": "humanoid",
        "target_height_m": 1.69,
        "tex_dim": 768,
        "lod0_tris": 7600,
        "lod1_tris": 2600,
    },
    {
        "dir": "18-npc_peddler",
        "slug": "npc_peddler",
        "target": "project/assets/models/characters/npc_peddler.glb",
        "kind": "humanoid",
        "target_height_m": 1.74,
        "tex_dim": 768,
        "lod0_tris": 7600,
        "lod1_tris": 2600,
    },
    {
        "dir": "19-npc_steward_zhou",
        "slug": "npc_steward_zhou",
        "target": "project/assets/models/characters/npc_steward_zhou.glb",
        "kind": "humanoid",
        "target_height_m": 1.75,
        "tex_dim": 768,
        "lod0_tris": 7600,
        "lod1_tris": 2600,
    },
    {
        "dir": "20-prop_spirit_stele",
        "slug": "prop_spirit_stele",
        "target": "project/assets/models/world/prop_spirit_stele.glb",
        "kind": "world",
        "tex_dim": 768,
        "lod0_tris": 6000,
        "lod1_tris": 2200,
        "gltf_matrix": _uniform_world_mat(1.0),
        "ground_y_zero": True,
    },
    {
        "dir": "21-prop_alchemy_cauldron",
        "slug": "prop_alchemy_cauldron",
        "target": "project/assets/models/world/prop_alchemy_cauldron.glb",
        "kind": "world",
        "tex_dim": 768,
        "lod0_tris": 6000,
        "lod1_tris": 2200,
        "gltf_matrix": _uniform_world_mat(1.0),
        "ground_y_zero": True,
    },
    {
        "dir": "22-arch_yaolu_main_hall",
        "slug": "arch_yaolu_main_hall",
        "target": "project/assets/models/world/arch_yaolu_main_hall.glb",
        "kind": "world",
        "tex_dim": 1024,
        "lod0_tris": 14800,
        "lod1_tris": 4500,
        "gltf_matrix": _uniform_world_mat(7.8),
        "ground_y_zero": True,
    },
    {
        "dir": "23-arch_stone_arch_bridge",
        "slug": "arch_stone_arch_bridge",
        "target": "project/assets/models/world/arch_stone_arch_bridge.glb",
        "kind": "world",
        "tex_dim": 1024,
        "lod0_tris": 10800,
        "lod1_tris": 4000,
        "gltf_matrix": _uniform_world_mat(7.6),
        "ground_y_zero": True,
    },
    {
        "dir": "24-arch_qinglan_ruined_temple",
        "slug": "arch_qinglan_ruined_temple",
        "target": "project/assets/models/world/arch_qinglan_ruined_temple.glb",
        "kind": "world",
        "tex_dim": 1024,
        "lod0_tris": 11800,
        "lod1_tris": 4400,
        "gltf_matrix": _uniform_world_mat(8.2),
        "ground_y_zero": True,
    },
]


def preserve_tripo_aigc_header(src_glb: Path, dst_glb: Path) -> None:
    """Copy original Tripo `asset.generator` and `asset.extras` (including AIGC identifier) into runtime GLB."""
    with src_glb.open("rb") as sf:
        sf.read(12)
        sj_len, _ = struct.unpack("<I4s", sf.read(8))
        src_gltf = json.loads(sf.read(sj_len).decode("utf-8"))

    raw = dst_glb.read_bytes()
    magic, ver, _total_len = struct.unpack_from("<4sII", raw, 0)
    dj_len, dj_type = struct.unpack_from("<I4s", raw, 12)
    dst_gltf = json.loads(raw[20 : 20 + dj_len].decode("utf-8"))
    rest_chunks = raw[20 + dj_len :]

    orig_asset = dict(src_gltf.get("asset", {}))
    merged_asset = dict(dst_gltf.get("asset", {}))
    merged_asset["generator"] = orig_asset.get("generator", "Tripo")
    merged_extras = dict(orig_asset.get("extras", {}))
    merged_extras["runtime_pipeline"] = "tools/build_ch01_tripo_runtime_glbs.py (TA-08 v0.9.0)"
    merged_asset["extras"] = merged_extras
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


def write_import_sidecar(target_rel: str, has_anim: bool) -> None:
    res_path = "res://" + target_rel[len("project/") :]
    imp_path = REPO_ROOT / (target_rel + ".import")
    # Preserve existing UID if already present on disk (e.g. wpn_gu_qingfeng_sword / scabbard)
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
animation/import={"true" if has_anim else "false"}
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


KIND_COST: dict[str, int] = {
    "humanoid": 4,
    "quadruped": 3,
    "world": 2,
    "prop": 1,
    "weapon": 1,
}


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        while True:
            chunk = fh.read(65536)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def sync_runtime_glbs_in_manifest(targets: list[str]) -> int:
    manifest_path = REPO_ROOT / "docs" / "asset-manifest.json"
    doc = json.loads(manifest_path.read_text(encoding="utf-8"))
    sha_by_target = {rel: sha256_file(REPO_ROOT / rel) for rel in targets}
    updated = 0
    for entry in doc.get("assets", []):
        rel = entry.get("path", "")
        if rel in sha_by_target:
            new_sha = sha_by_target[rel]
            if entry.get("sha256") != new_sha:
                entry["sha256"] = new_sha
            updated += 1
    manifest_path.write_text(json.dumps(doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return updated


def run_batch(
    blender_bin: str,
    blender_threads: int,
    batch_id: int,
    batch_entries: list[dict[str, Any]],
    work_dir: Path,
) -> list[dict[str, Any]]:
    spec_file = work_dir / f"spec_{batch_id}.json"
    rep_file = work_dir / f"report_{batch_id}.json"
    batch_tmp = work_dir / f"tmp_{batch_id}"
    batch_cfg = work_dir / f"cfg_{batch_id}"
    batch_cache = work_dir / f"cache_{batch_id}"
    batch_tmp.mkdir(parents=True, exist_ok=True)
    batch_cfg.mkdir(parents=True, exist_ok=True)
    batch_cache.mkdir(parents=True, exist_ok=True)

    spec_file.write_text(json.dumps(batch_entries, indent=2), encoding="utf-8")
    env = os.environ.copy()
    path_parts = [p for p in env.get("PATH", "").split(os.pathsep) if "pyenv" not in p]
    env["PATH"] = os.pathsep.join(path_parts)
    env["TMPDIR"] = str(batch_tmp)
    env["TEMP"] = str(batch_tmp)
    env["TMP"] = str(batch_tmp)
    env["XDG_CONFIG_HOME"] = str(batch_cfg)
    env["XDG_CACHE_HOME"] = str(batch_cache)

    proc = subprocess.run(
        [
            blender_bin,
            "--background",
            "--factory-startup",
            "-t",
            str(blender_threads),
            "--python-exit-code",
            "1",
            "--python",
            str(WORKER_PY),
            "--",
            "--spec-json",
            str(spec_file),
            "--report-json",
            str(rep_file),
        ],
        cwd=str(REPO_ROOT),
        env=env,
        capture_output=True,
        text=True,
        check=False,
        timeout=600.0,
    )
    if proc.returncode != 0:
        raise RuntimeError(f"Blender batch {batch_id} failed:\nSTDOUT:\n{proc.stdout[-1500:]}\nSTDERR:\n{proc.stderr[-1500:]}")
    reports = json.loads(rep_file.read_text(encoding="utf-8"))
    for e in batch_entries:
        preserve_tripo_aigc_header(Path(e["src_glb"]), Path(e["dst_glb"]))
        write_import_sidecar(e["target"], e["kind"] in ("humanoid", "quadruped"))
    return reports


def main() -> int:
    import tempfile

    default_blender = os.environ.get("BLENDER_BIN") or shutil.which("blender") or "blender"
    default_jobs = os.cpu_count() or 2
    parser = argparse.ArgumentParser()
    parser.add_argument("--blender", default=default_blender)
    parser.add_argument("--only", default="", help="Comma-separated slugs to rebuild")
    parser.add_argument("--jobs", type=int, default=default_jobs)
    parser.add_argument(
        "--sync-manifest",
        action=argparse.BooleanOptionalAction,
        default=False,
        help="Explicitly opt-in to sync rebuilt runtime GLB SHA-256 digests into docs/asset-manifest.json",
    )
    parser.add_argument(
        "--budget-tolerance",
        type=float,
        default=1.15,
        help="Maximum allowed ratio above target lod0_tris / lod1_tris budget (default 1.15 = +15%%)",
    )
    args = parser.parse_args()

    # Record exact Blender version for build reproducibility
    bver_proc = subprocess.run([args.blender, "--version"], capture_output=True, text=True, check=False)
    blender_ver_line = (bver_proc.stdout.splitlines()[0].strip() if bver_proc.stdout else "unknown")
    print(f"==> Builder environment: {blender_ver_line} (jobs={args.jobs})")

    only_set = {s.strip() for s in args.only.split(",") if s.strip()}
    selected: list[dict[str, Any]] = []
    for sp in ASSET_SPECS:
        if only_set and sp["slug"] not in only_set:
            continue
        item = dict(sp)
        item["src_glb"] = str(BATCH_SRC / sp["dir"] / (sp["slug"] + ".glb"))
        item["dst_glb"] = str(REPO_ROOT / sp["target"])
        selected.append(item)

    if not selected:
        print("No matching assets selected.")
        return 0

    scratch_parent = Path(os.environ.get("CHENYUAN_SCRATCH_DIR", tempfile.gettempdir()))
    scratch_parent.mkdir(parents=True, exist_ok=True)
    # Never rmtree CHENYUAN_SCRATCH_DIR directly — always allocate an isolated temporary subdirectory!
    work_dir = Path(tempfile.mkdtemp(prefix="tripo_ch01_build_", dir=str(scratch_parent)))

    n_jobs = max(1, min(args.jobs, len(selected)))
    blender_threads = max(1, (os.cpu_count() or 2) // n_jobs)

    # Greedy LPT (Longest-Processing-Time-first) bucket assignment to avoid modulo stride skew
    lpt_sorted = sorted(
        selected,
        key=lambda it: (
            KIND_COST.get(str(it.get("kind", "")), 1),
            int(it.get("lod0_tris", 0)),
            int(it.get("tex_dim", 0)),
        ),
        reverse=True,
    )
    chunks: list[list[dict[str, Any]]] = [[] for _ in range(n_jobs)]
    bucket_loads: list[float] = [0.0 for _ in range(n_jobs)]
    for item in lpt_sorted:
        cost = float(KIND_COST.get(str(item.get("kind", "")), 1)) + float(item.get("lod0_tris", 0)) / 20000.0
        bi = min(range(n_jobs), key=lambda idx: (bucket_loads[idx], len(chunks[idx])))
        chunks[bi].append(item)
        bucket_loads[bi] += cost

    all_reports: list[dict[str, Any]] = []
    try:
        with ThreadPoolExecutor(max_workers=n_jobs) as pool:
            futs = {
                pool.submit(run_batch, args.blender, blender_threads, bi, ch, work_dir): bi
                for bi, ch in enumerate(chunks)
                if ch
            }
            for fut in as_completed(futs):
                all_reports.extend(fut.result())
    finally:
        shutil.rmtree(work_dir, ignore_errors=True)

    all_reports.sort(key=lambda r: r["slug"])
    total_mib = 0.0
    budget_failures: list[str] = []
    for r in all_reports:
        spec = next(s for s in ASSET_SPECS if s["slug"] == r["slug"])
        p = REPO_ROOT / spec["target"]
        mb = p.stat().st_size / (1024.0 * 1024.0)
        total_mib += mb
        l0_lim = int(round(int(spec["lod0_tris"]) * args.budget_tolerance))
        l1_lim = int(round(int(spec["lod1_tris"]) * args.budget_tolerance)) if int(spec.get("lod1_tris", 0)) > 0 else 0
        over_l0 = r["lod0_tris"] > l0_lim
        over_l1 = (l1_lim > 0 and r["lod1_tris"] > l1_lim)
        tag = "[FAIL]" if (over_l0 or over_l1) else "[OK]  "
        if over_l0:
            budget_failures.append(f"{r['slug']} LOD0={r['lod0_tris']} > limit {l0_lim} (target {spec['lod0_tris']})")
        if over_l1:
            budget_failures.append(f"{r['slug']} LOD1={r['lod1_tris']} > limit {l1_lim} (target {spec['lod1_tris']})")
        print(
            f"{tag} {r['slug']:28s} -> {spec['target']} | "
            f"LOD0={r['lod0_tris']:5d}/{spec['lod0_tris']:5d} LOD1={r['lod1_tris']:5d}/{spec['lod1_tris']:5d} | "
            f"size={r['gltf_size']}m | {mb:.2f} MiB"
        )
    if args.sync_manifest:
        synced_n = sync_runtime_glbs_in_manifest([it["target"] for it in selected])
        print(f"==> Synced {synced_n} runtime GLB SHA-256 digests in docs/asset-manifest.json.")
    print(f"==> Built {len(all_reports)} runtime GLBs ({total_mib:.2f} MiB total on disk) using {blender_ver_line}.")
    if budget_failures:
        for bf in budget_failures:
            print(f"BUDGET ERROR: {bf}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
