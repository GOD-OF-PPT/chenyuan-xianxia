#!/usr/bin/env python3
"""
Blender 4.0 Subsurf + Solidify + Bevel + 40-Ray BVH Contact AO .glb Builder & Manifest Registrar
for 《尘缘问道》 Subsystem 5 (AB-12 / TA-07).

Invokes /usr/bin/blender headless on assets_src/models_3d/build_actor_cast_blender.py,
writes per-asset provenance JSON records in assets_src/models_3d/, and updates docs/asset-manifest.json
with exact SHA-256 checksums.
"""
from __future__ import annotations

import hashlib
import json
import os
import subprocess
import sys
from datetime import date

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
BLENDER_BIN = "/usr/bin/blender"
BUILDER_SCRIPT = os.path.join(REPO_ROOT, "assets_src", "models_3d", "build_actor_cast_blender.py")
OUT_DIR = os.path.join(REPO_ROOT, "project", "assets", "models_3d")
SRC_DIR = os.path.join(REPO_ROOT, "assets_src", "models_3d")
MANIFEST_PATH = os.path.join(REPO_ROOT, "docs", "asset-manifest.json")

ASSET_SPECS = {
    "chr_gu_changqing.glb": "Gu Changqing (青玉莲冠、黛青交领剑袍、左广袖右护臂、四片高开衩剑裳、千层白底皂靴; Subsurf+Solidify+Bevel+40-ray BVH AO)",
    "chr_shen_qinghe.glb": "Shen Qinghe (双环如意髻玉簪、米白交领襦衫、青瓷比甲半臂、素白裙门百褶长裙; Subsurf+Solidify+Bevel+40-ray BVH AO)",
    "chr_pei_zhao.glb": "Pei Zhao (抹额金箍高马尾、月白锦袍、乌革错金肩吞腰甲、朱红绶带; Subsurf+Solidify+Bevel+40-ray BVH AO)",
    "chr_wuxia_villager.glb": "Jiangnan Wuxia Villager / Scholar / Rogue Base Body (交领广袖襦裳、束腰大带、千层底靴; Subsurf+Solidify+Bevel+40-ray BVH AO)",
    "prop_herb_basket.glb": "Woven Bamboo Medicinal Herb Basket (双层竹篾篮身、卷边提梁与灵草簇; Solidify+Bevel+40-ray BVH AO)",
    "chr_boss_mist_wolf_king.glb": "Mist Wolf King 3.6m Boss (紫黛苍苔瘴纹巨狼、蓬松分层颈鬃脊毛、獠牙怒吻翡翠妖瞳、抓地四足利爪与流云巨尾; Subsurf+40-ray BVH AO)",
}


def sha256_file(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        while True:
            chunk = fh.read(65536)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def main() -> int:
    if not os.path.exists(BLENDER_BIN):
        print(f"ERROR: Blender binary not found at {BLENDER_BIN}", file=sys.stderr)
        return 1

    os.makedirs(OUT_DIR, exist_ok=True)
    cmd = [BLENDER_BIN, "-b", "--python-exit-code", "1", "-P", BUILDER_SCRIPT]
    clean_env = os.environ.copy()
    clean_env.pop("PYTHONHOME", None)
    clean_env.pop("PYTHONPATH", None)
    clean_env["PATH"] = "/usr/bin:/bin"
    print("Running Blender .glb cast build:", " ".join(cmd), flush=True)
    proc = subprocess.run(cmd, cwd=REPO_ROOT, env=clean_env, text=True, capture_output=True)
    print(proc.stdout)
    if proc.returncode != 0:
        print(proc.stderr, file=sys.stderr)
        return proc.returncode

    with open(MANIFEST_PATH, "r", encoding="utf-8") as fh:
        doc = json.load(fh)

    # Remove any obsolete models_3d entries no longer on disk
    by_path = {
        e["path"]: e
        for e in doc.get("assets", [])
        if not (e["path"].startswith("project/assets/models_3d/") and not os.path.exists(os.path.join(REPO_ROOT, e["path"])))
    }

    today_str = str(date.today())
    for fn, desc in ASSET_SPECS.items():
        glb_full = os.path.join(OUT_DIR, fn)
        if not os.path.exists(glb_full):
            print(f"ERROR: Expected exported GLB missing: {glb_full}", file=sys.stderr)
            return 1

        stem = os.path.splitext(fn)[0]
        src_json_name = f"{stem}_src.json"
        src_json_full = os.path.join(SRC_DIR, src_json_name)
        sha = sha256_file(glb_full)
        size_b = os.path.getsize(glb_full)

        src_meta = {
            "asset": f"project/assets/models_3d/{fn}",
            "generator_tool": "Blender 4.0.2 Headless Python API (bmesh + Solidify + Bevel + Catmull-Clark Subsurf + 40-Ray BVHTree Contact AO)",
            "builder_scripts": [
                "assets_src/models_3d/build_actor_cast_blender.py",
                "assets_src/models_3d/bmesh_craft_kit.py",
                "assets_src/models_3d/gu_head_hair_blender.py",
            ],
            "vertex_color_channels": {
                "R": "40-ray golden-spiral hemisphere BVH ambient/contact occlusion",
                "G": "Dihedral ridge curvature + anatomical wear zones",
                "B": "Gravity-aligned Jiangnan rain dampness & hem dust gradient",
                "A": "1.0",
            },
            "specification": desc,
            "generated_date": today_str,
            "byte_size": size_b,
            "sha256": sha,
            "license": "Original Procedural 3D Sculpt & Physical AO Bake (CC0 / First-Party Commercial)",
        }
        with open(src_json_full, "w", encoding="utf-8") as sfh:
            json.dump(src_meta, sfh, ensure_ascii=False, indent=2)
            sfh.write("\n")

        rel_path = f"project/assets/models_3d/{fn}"
        by_path[rel_path] = {
            "path": rel_path,
            "source_path": f"assets_src/models_3d/{src_json_name}",
            "category": "models_3d_actor",
            "dimensions": "n/a",
            "sha256": sha,
            "creation_method": f"tools/build_v070_actor_glbs.py -> Blender 4.0.2 headless Python (assets_src/models_3d/build_actor_cast_blender.py) | {desc}",
            "generated_date": today_str,
            "license": "Original Procedural 3D Sculpt & Physical AO Bake (CC0 / First-Party Commercial)",
        }

    doc["assets"] = [by_path[k] for k in sorted(by_path.keys())]
    doc["updated_at"] = today_str
    with open(MANIFEST_PATH, "w", encoding="utf-8") as fh:
        json.dump(doc, fh, ensure_ascii=False, indent=2)
        fh.write("\n")

    print(f"Successfully built and registered {len(ASSET_SPECS)} Blender .glb assets.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
