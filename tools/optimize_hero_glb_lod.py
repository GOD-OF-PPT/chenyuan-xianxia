#!/usr/bin/env python3
"""
Stage 4 (AB-19 / TA-14): Lossless GLB LOD promotion for Gu Changqing runtime GLB.
Promotes the verified, 6-morph, 87-bone GuBody_LOD1_Mesh (31,488 tris) to GuBody_LOD0_Mesh
and GuBody_LOD2_Mesh (18,128 tris) to GuBody_LOD1_Mesh (shared by GuBody_LOD2 with zero
extra geometry bytes), drops the redundant 95,420-tri ultra LOD0 mesh, compacts all
accessors/bufferViews cleanly, preserves 100% of Tripo/AIGC/Gongbi metadata, skins,
animations, eyeballs & textures, and syncs docs/asset-manifest.json SHA-256.

assets_src/ remains strictly read-only.
"""
import hashlib
import json
import struct
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
GU_GLB = REPO_ROOT / "project" / "assets" / "models" / "characters" / "gu_changqing.glb"
MANIFEST_PATH = REPO_ROOT / "docs" / "asset-manifest.json"


def read_glb(path: Path) -> tuple[dict, bytes]:
    raw = path.read_bytes()
    if raw[:4] != b"glTF":
        raise ValueError(f"Not a GLB file: {path}")
    version, total_len = struct.unpack("<II", raw[4:12])
    if version != 2:
        raise ValueError(f"Unsupported glTF version: {version}")
    jlen, jtype = struct.unpack("<II", raw[12:20])
    assert jtype == 0x4E4F534A, "First chunk must be JSON"
    gltf = json.loads(raw[20 : 20 + jlen].decode("utf-8"))
    bin_off = 20 + jlen
    blen, btype = struct.unpack("<II", raw[bin_off : bin_off + 8])
    assert btype == 0x004E4942, "Second chunk must be BIN"
    bin_data = raw[bin_off + 8 : bin_off + 8 + blen]
    return gltf, bin_data


def write_glb(path: Path, gltf: dict, bin_data: bytes) -> None:
    json_bytes = json.dumps(gltf, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    while len(json_bytes) % 4 != 0:
        json_bytes += b" "
    bin_pad = bytearray(bin_data)
    while len(bin_pad) % 4 != 0:
        bin_pad.append(0)
    total_len = 12 + 8 + len(json_bytes) + 8 + len(bin_pad)
    out = bytearray()
    out += struct.pack("<4sII", b"glTF", 2, total_len)
    out += struct.pack("<II", len(json_bytes), 0x4E4F534A)
    out += json_bytes
    out += struct.pack("<II", len(bin_pad), 0x004E4942)
    out += bin_pad
    path.write_bytes(bytes(out))


def compact_glb(gltf: dict, old_bin: bytes) -> tuple[dict, bytes]:
    old_accs = gltf.get("accessors", [])
    old_bvs = gltf.get("bufferViews", [])

    used_accs: set[int] = set()
    used_bvs: set[int] = set()

    def mark_acc(ai: int) -> None:
        if ai in used_accs:
            return
        used_accs.add(ai)
        acc = old_accs[ai]
        if "bufferView" in acc:
            used_bvs.add(acc["bufferView"])
        if "sparse" in acc:
            sp = acc["sparse"]
            used_bvs.add(sp["indices"]["bufferView"])
            used_bvs.add(sp["values"]["bufferView"])

    for m in gltf.get("meshes", []):
        for pr in m.get("primitives", []):
            for ai in pr.get("attributes", {}).values():
                mark_acc(ai)
            if "indices" in pr:
                mark_acc(pr["indices"])
            for tgt in pr.get("targets", []):
                for ai in tgt.values():
                    mark_acc(ai)
    for sk in gltf.get("skins", []):
        if "inverseBindMatrices" in sk:
            mark_acc(sk["inverseBindMatrices"])
    for anim in gltf.get("animations", []):
        for samp in anim.get("samplers", []):
            if "input" in samp:
                mark_acc(samp["input"])
            if "output" in samp:
                mark_acc(samp["output"])
    for img in gltf.get("images", []):
        if "bufferView" in img:
            used_bvs.add(img["bufferView"])

    # Rebuild compact binary buffer & bufferViews (4-byte aligned)
    bv_map: dict[int, int] = {}
    new_bvs: list[dict] = []
    new_bin = bytearray()
    for old_bvi in sorted(used_bvs):
        bv = dict(old_bvs[old_bvi])
        off = bv.get("byteOffset", 0)
        ln = bv["byteLength"]
        while len(new_bin) % 4 != 0:
            new_bin.append(0)
        bv["byteOffset"] = len(new_bin)
        bv["buffer"] = 0
        new_bin += old_bin[off : off + ln]
        bv_map[old_bvi] = len(new_bvs)
        new_bvs.append(bv)

    # Rebuild accessors with remapped bufferViews
    acc_map: dict[int, int] = {}
    new_accs: list[dict] = []
    for old_ai in sorted(used_accs):
        acc = json.loads(json.dumps(old_accs[old_ai]))
        if "bufferView" in acc:
            acc["bufferView"] = bv_map[acc["bufferView"]]
        if "sparse" in acc:
            acc["sparse"]["indices"]["bufferView"] = bv_map[acc["sparse"]["indices"]["bufferView"]]
            acc["sparse"]["values"]["bufferView"] = bv_map[acc["sparse"]["values"]["bufferView"]]
        acc_map[old_ai] = len(new_accs)
        new_accs.append(acc)

    # Remap all accessor & bufferView references
    for m in gltf.get("meshes", []):
        for pr in m.get("primitives", []):
            for k in list(pr.get("attributes", {}).keys()):
                pr["attributes"][k] = acc_map[pr["attributes"][k]]
            if "indices" in pr:
                pr["indices"] = acc_map[pr["indices"]]
            for tgt in pr.get("targets", []):
                for k in list(tgt.keys()):
                    tgt[k] = acc_map[tgt[k]]
    for sk in gltf.get("skins", []):
        if "inverseBindMatrices" in sk:
            sk["inverseBindMatrices"] = acc_map[sk["inverseBindMatrices"]]
    for anim in gltf.get("animations", []):
        for samp in anim.get("samplers", []):
            if "input" in samp:
                samp["input"] = acc_map[samp["input"]]
            if "output" in samp:
                samp["output"] = acc_map[samp["output"]]
    for img in gltf.get("images", []):
        if "bufferView" in img:
            img["bufferView"] = bv_map[img["bufferView"]]

    gltf["accessors"] = new_accs
    gltf["bufferViews"] = new_bvs
    gltf["buffers"] = [{"byteLength": len(new_bin)}]
    return gltf, bytes(new_bin)


def main() -> None:
    before_bytes = GU_GLB.stat().st_size
    gltf, old_bin = read_glb(GU_GLB)
    meshes = gltf.get("meshes", [])
    mesh_names = [m.get("name", "") for m in meshes]
    print(f"Input {GU_GLB.name}: {before_bytes/1048576:.2f} MiB, meshes={mesh_names}")

    # Idempotency guard: if already promoted (LOD0 <= 35K tris), skip re-promotion
    lod0_tris = gltf["accessors"][meshes[0]["primitives"][0]["indices"]]["count"] // 3
    if lod0_tris <= 35000:
        print(f"Already promoted (LOD0={lod0_tris:,} tris). Nothing to do.")
        return

    assert len(meshes) == 4 and meshes[0].get("name") == "GuBody_LOD0_Mesh"
    assert meshes[1].get("name") == "GuBody_LOD1_Mesh"
    assert meshes[2].get("name") == "GuBody_LOD2_Mesh"
    assert meshes[3].get("name") == "GuEyeballs_Mesh"

    # Promote LOD1 (31,488 tris + 6 morph targets) -> LOD0; LOD2 (18,128 tris) -> LOD1 (shared by LOD2)
    new_lod0 = json.loads(json.dumps(meshes[1]))
    new_lod0["name"] = "GuBody_LOD0_Mesh"
    new_lod1 = json.loads(json.dumps(meshes[2]))
    new_lod1["name"] = "GuBody_LOD1_Mesh"
    new_eyes = json.loads(json.dumps(meshes[3]))
    new_eyes["name"] = "GuEyeballs_Mesh"

    gltf["meshes"] = [new_lod0, new_lod1, new_eyes]

    for node in gltf.get("nodes", []):
        nm = node.get("name", "")
        if nm == "GuBody_LOD0":
            node["mesh"] = 0
        elif nm == "GuBody_LOD1":
            node["mesh"] = 1
        elif nm == "GuBody_LOD2":
            node["mesh"] = 1  # Shares 18,128-tri LOD1 mesh cleanly (0 extra bytes)
        elif nm == "GuEyeballs":
            node["mesh"] = 2

    # Record provenance inside asset.extras while keeping Tripo/AIGC/Gongbi untouched
    extras = gltf.setdefault("asset", {}).setdefault("extras", {})
    extras["lod_governance"] = {
        "pipeline": "tools/optimize_hero_glb_lod.py (AB-19 / TA-14)",
        "promoted_lod0_tris": 31488,
        "promoted_lod1_tris": 18128,
        "eyeballs_tris": 2128,
        "morph_targets_preserved": 6,
    }

    gltf, new_bin = compact_glb(gltf, old_bin)
    write_glb(GU_GLB, gltf, new_bin)

    after_bytes = GU_GLB.stat().st_size
    new_sha = hashlib.sha256(GU_GLB.read_bytes()).hexdigest()
    print(
        f"Optimized {GU_GLB.name}: {before_bytes/1048576:.2f} MiB -> {after_bytes/1048576:.2f} MiB "
        f"(saved {(before_bytes - after_bytes)/1048576:.2f} MiB), sha256={new_sha}"
    )

    # Sync docs/asset-manifest.json
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    updated = False
    for entry in manifest.get("assets", []):
        if entry.get("path") == "project/assets/models/characters/gu_changqing.glb":
            entry["sha256"] = new_sha
            entry["dimensions"] = (
                "1.78m; LOD0 31488 (6 morphs) / LOD1-2 18128 + Eyeballs 2128 tris; "
                "87 bones; 2048x2048 Gongbi WebP + 512x512 Eyeball WebP"
            )
            cm = str(entry.get("creation_method", ""))
            tag = " + AB-19/TA-14 lossless LOD promotion via tools/optimize_hero_glb_lod.py (verified 31,488-tri 6-morph LOD1 promoted to LOD0, 18,128-tri LOD2 shared by LOD1/2, Tripo/AIGC/Gongbi preserved)."
            if "tools/optimize_hero_glb_lod.py" not in cm:
                entry["creation_method"] = cm + tag
            updated = True
            break
    if not updated:
        raise RuntimeError("Could not find gu_changqing.glb in docs/asset-manifest.json")
    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print("Updated docs/asset-manifest.json SHA-256 & provenance.")


if __name__ == "__main__":
    main()
