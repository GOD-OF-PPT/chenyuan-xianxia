#!/usr/bin/env python3
"""
Single-Unit Benchmark Builder & Manifest Registrar for 主角【顾长青】 (AB-12 / TA-07).

Runs /usr/bin/blender headless exclusively on assets_src/models_3d/gu_changqing_master_blender.py,
writes provenance JSON files in assets_src/models_3d/, and updates docs/asset-manifest.json.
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
BUILDER_SCRIPT = os.path.join(REPO_ROOT, "assets_src", "models_3d", "gu_changqing_master_blender.py")
OUT_DIR = os.path.join(REPO_ROOT, "project", "assets", "models_3d")
SRC_DIR = os.path.join(REPO_ROOT, "assets_src", "models_3d")
MANIFEST_PATH = os.path.join(REPO_ROOT, "docs", "asset-manifest.json")

GU_UNIT_SPECS = {
    "chr_gu_changqing.glb": "Gu Changqing v0.7.1 Master Body (真实镂空杏仁眼眶+三维水线眼睑+三庭五眼立体鼻唇耳、34缕纵向丝槽乌发高髻、360度绕颈高立交领、同轴十道折裥束袖入镶铜牛皮护腕、斜跨负剑绶带、分片开衩剑裳与小牛皮皂靴; Subsurf L2 + Solidify + Bevel + 56-ray BVH AO)",
    "prop_gu_hand_r_peaceful.glb": "Gu Changqing Peaceful Relaxed Right Hand (解剖级掌弓、大鱼际、虎口连蹼与四指自然阶梯微曲垂掌; Subsurf L2 + 56-ray BVH AO)",
    "prop_gu_back_scabbard.glb": "Gu Changqing Diagonal Back Scabbard (八棱乌木剑鞘、乌铜鲤口、剑璏挂扣与剑珌; Bevel + 56-ray BVH AO)",
    "prop_gu_sword_hilt_sheathed.glb": "Gu Changqing Sheathed Sword Hilt (在鞘缠缑剑柄、乌铜八棱剑首双股剑穗与如意云头剑格; Subsurf + Bevel + 56-ray BVH AO)",
    "prop_gu_qingfeng_unsheathed.glb": "Gu Changqing Drawn Qingfeng Sword with Closed 5-Finger Grip Hand (五指360度紧扣缠缑剑柄+拇指锁压闭环右手、如意云头乌铜剑格与八面双血槽寒铁三尺青锋; Subsurf + Bevel + 56-ray BVH AO)",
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
    os.makedirs(SRC_DIR, exist_ok=True)
    cmd = [BLENDER_BIN, "-b", "--python-exit-code", "1", "-P", BUILDER_SCRIPT]
    clean_env = os.environ.copy()
    clean_env.pop("PYTHONHOME", None)
    clean_env.pop("PYTHONPATH", None)
    clean_env["PATH"] = "/usr/bin:/bin"

    print("Running Blender single-unit master build for Gu Changqing:", " ".join(cmd), flush=True)
    proc = subprocess.run(cmd, cwd=REPO_ROOT, env=clean_env, text=True, capture_output=True)
    print(proc.stdout)
    if proc.returncode != 0:
        print(proc.stderr, file=sys.stderr)
        return proc.returncode

    with open(MANIFEST_PATH, "r", encoding="utf-8") as fh:
        doc = json.load(fh)

    by_path = {e["path"]: e for e in doc.get("assets", [])}
    today_str = str(date.today())

    for fn, desc in GU_UNIT_SPECS.items():
        glb_full = os.path.join(OUT_DIR, fn)
        if not os.path.exists(glb_full):
            print(f"ERROR: Missing expected GLB: {glb_full}", file=sys.stderr)
            return 1

        stem = os.path.splitext(fn)[0]
        src_json_name = f"{stem}_src.json"
        src_json_full = os.path.join(SRC_DIR, src_json_name)
        sha = sha256_file(glb_full)
        size_b = os.path.getsize(glb_full)

        src_meta = {
            "asset": f"project/assets/models_3d/{fn}",
            "generator_tool": "Blender 4.0.2 Headless Python API (Catmull-Clark Subsurf L2 + Solidify + Bevel + 56-Ray BVH Contact AO + Custom Multi-Band UVs)",
            "builder_scripts": [
                "assets_src/models_3d/gu_changqing_master_blender.py",
                "assets_src/models_3d/bmesh_craft_kit.py",
            ],
            "vertex_color_channels": {
                "R": "56-ray golden-spiral hemisphere BVH ambient/contact occlusion",
                "G": "Dihedral ridge curvature + anatomical wear zones",
                "B": "Gravity-aligned Jiangnan rain dampness & hem dust gradient",
                "A": "Garment panel skinning partition tag (0.20 apron, 0.40 left flap, 0.60 right flap, 0.80 pure leg, 1.00 default)",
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

        rel_p = f"project/assets/models_3d/{fn}"
        by_path[rel_p] = {
            "path": rel_p,
            "source_path": f"assets_src/models_3d/{src_json_name}",
            "category": "models_3d_actor",
            "dimensions": "n/a",
            "sha256": sha,
            "creation_method": f"tools/build_gu_changqing_glb.py -> Blender 4.0.2 headless Python (assets_src/models_3d/gu_changqing_master_blender.py) | {desc}",
            "generated_date": today_str,
            "license": "Original Procedural 3D Sculpt & Physical AO Bake (CC0 / First-Party Commercial)",
        }

    doc["assets"] = [by_path[k] for k in sorted(by_path.keys())]
    doc["updated_at"] = today_str
    with open(MANIFEST_PATH, "w", encoding="utf-8") as fh:
        json.dump(doc, fh, ensure_ascii=False, indent=2)
        fh.write("\n")

    print("Successfully built and registered Gu Changqing unit #1 GLBs.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
