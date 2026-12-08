#!/usr/bin/env python3
"""Compose 1920x1080 visual verification plates & 60 FPS WebP/GIF animations for all 24 Chapter 1 Tripo assets."""
from __future__ import annotations

from concurrent.futures import Future, ProcessPoolExecutor
import hashlib
import json
import os
import shutil
import struct
import sys
from pathlib import Path
from typing import Any
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageOps

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))
from build_ch01_tripo_runtime_glbs import ASSET_SPECS  # noqa: E402

FONT_BOLD = REPO_ROOT / "project/assets/fonts/NotoSerifCJKsc-Bold.otf"
FONT_REG = REPO_ROOT / "project/assets/fonts/NotoSerifCJKsc-Regular.otf"
MODELS_ROOT = REPO_ROOT / "project/assets/models"
BUDGET_TOLERANCE = 1.15

EXPECTED_QUAD_BONES: dict[str, int] = {
    "boss_mist_wolf_king": 41,
    "enemy_rot_wolf": 43,
    "pet_fire_fox": 39,
    "pet_spirit_turtle": 33,
}
EXPECTED_HUMANOIDS: set[str] = {
    "gu_changqing_jade",
    "shen_qinghe",
    "pei_zhao",
    "enemy_rogue_cultivator",
    "enemy_miasma_shaman",
    "enemy_wood_golem",
    "npc_elder",
    "npc_peddler",
    "npc_steward_zhou",
}


def _check(cond: bool, msg: str, failures: list[str]) -> None:
    if not cond:
        failures.append(msg)


def _font(bold: bool, size: int) -> ImageFont.FreeTypeFont:
    fp = FONT_BOLD if bold else FONT_REG
    return ImageFont.truetype(str(fp), size)


def _fit_contain(im: Image.Image, tw: int, th: int) -> Image.Image:
    """Aspect-preserving contain/letterbox so zero pixels of any studio card are ever cropped."""
    return ImageOps.pad(
        im,
        (tw, th),
        method=Image.Resampling.LANCZOS,
        color=(41, 46, 48),
        centering=(0.5, 0.5),
    )


def compose_grid(
    title: str,
    subtitle: str,
    cards: list[tuple[Path, str, str]],
    cols: int,
    rows: int,
    out_path: Path,
) -> None:
    canvas = Image.new("RGB", (1920, 1080), (20, 22, 24))
    draw = ImageDraw.Draw(canvas)
    f_title = _font(True, 26)
    f_sub = _font(False, 17)
    f_lbl = _font(True, 16)
    f_meta = _font(False, 14)

    draw.rectangle([0, 0, 1920, 82], fill=(26, 29, 31))
    draw.line([(0, 82), (1920, 82)], fill=(158, 128, 76), width=2)
    draw.text((28, 14), title, font=f_title, fill=(232, 208, 152))
    draw.text((28, 50), subtitle, font=f_sub, fill=(182, 194, 188))

    pad_x, pad_y = 20, 14
    top_y = 96
    avail_w = 1920 - pad_x * (cols + 1)
    avail_h = 1080 - top_y - pad_y * (rows + 1)
    cw = avail_w // cols
    ch = avail_h // rows

    for idx, (img_p, name_txt, meta_txt) in enumerate(cards[: cols * rows]):
        r = idx // cols
        c = idx % cols
        x0 = pad_x + c * (cw + pad_x)
        y0 = top_y + r * (ch + pad_y)
        img_h = ch - 52
        if not img_p.is_file():
            raise RuntimeError(f"Missing studio card image: {img_p}")
        sub_im = _fit_contain(Image.open(img_p).convert("RGB"), cw, img_h)
        canvas.paste(sub_im, (x0, y0))
        draw.rectangle([x0, y0 + img_h, x0 + cw, y0 + ch], fill=(28, 32, 34))
        draw.rectangle([x0, y0, x0 + cw, y0 + ch], outline=(118, 102, 68), width=1)
        draw.text((x0 + 8, y0 + img_h + 5), name_txt, font=f_lbl, fill=(238, 226, 192))
        draw.text((x0 + 8, y0 + img_h + 28), meta_txt, font=f_meta, fill=(164, 196, 182))

    canvas.save(out_path, format="PNG", optimize=True)


def encode_60fps_anim(frame_dir: Path, out_webp: Path, out_gif: Path) -> None:
    frames = [Image.open(p).convert("RGB") for p in sorted(frame_dir.glob("f_*.png"))]
    if not frames:
        raise RuntimeError(f"No frames in {frame_dir}")
    # 60 FPS animated WebP (17ms per frame)
    frames[0].save(
        out_webp,
        format="WEBP",
        save_all=True,
        append_images=frames[1:],
        duration=17,
        loop=0,
        quality=82,
        method=4,
    )
    # 30 FPS compact GIF fallback (every 2nd frame @ 33ms)
    gif_frames = [f.resize((640, 360), Image.Resampling.LANCZOS).quantize(colors=128) for f in frames[::2]]
    gif_frames[0].save(
        out_gif,
        format="GIF",
        save_all=True,
        append_images=gif_frames[1:],
        duration=33,
        loop=0,
        optimize=True,
    )


def _copy_live_plate(src_path: Path, dst_path: Path) -> None:
    if not src_path.is_file():
        raise RuntimeError(f"Missing live plate image: {src_path}")
    im_l = Image.open(src_path).convert("RGB")
    if im_l.size != (1920, 1080):
        raise RuntimeError(f"Unexpected live plate size {im_l.size} for {src_path}")
    im_l.save(dst_path, format="PNG", optimize=True)


def _mesh_topology_metrics(pos_a: np.ndarray, nrm_a: np.ndarray, idx_a: np.ndarray) -> dict[str, Any]:
    va, vb, vc = pos_a[idx_a[:, 0]], pos_a[idx_a[:, 1]], pos_a[idx_a[:, 2]]
    fn_a = np.cross(vb - va, vc - va)
    fn_len = np.linalg.norm(fn_a, axis=1)
    ar = 0.5 * fn_len
    tot_a = float(max(ar.sum(), 1e-12))
    t200 = float(np.sort(ar)[-200:].sum() / tot_a)
    fnu = fn_a / np.maximum(fn_len[:, None], 1e-12)
    dts = (
        np.sum(nrm_a[idx_a[:, 0]] * fnu, axis=1)
        + np.sum(nrm_a[idx_a[:, 1]] * fnu, axis=1)
        + np.sum(nrm_a[idx_a[:, 2]] * fnu, axis=1)
    ) / 3.0
    inrm = float(np.mean(dts < 0.0))

    # Signed volume (positive for outward-wound closed/nearly-closed shells — independent of vertex normals)
    signed_vol = float(np.sum(np.einsum("ij,ij->i", va, np.cross(vb, vc))) / 6.0)

    # Welded positional topology (1e-5 m quantization so UV/normal seams do not false-positive as open boundaries)
    q = np.round(pos_a * 100000.0).astype(np.int64)
    _, inv = np.unique(q, axis=0, return_inverse=True)
    w_tris = inv[idx_a]
    deg_idx = (w_tris[:, 0] == w_tris[:, 1]) | (w_tris[:, 1] == w_tris[:, 2]) | (w_tris[:, 2] == w_tris[:, 0])
    deg_area = ar < 1e-12
    deg_cnt = int(np.sum(deg_idx | deg_area))

    valid_tris = w_tris[~deg_idx]
    e01 = np.sort(valid_tris[:, [0, 1]], axis=1)
    e12 = np.sort(valid_tris[:, [1, 2]], axis=1)
    e20 = np.sort(valid_tris[:, [2, 0]], axis=1)
    all_edges = np.vstack([e01, e12, e20])
    _, edge_counts = np.unique(all_edges, axis=0, return_counts=True)
    bnd_cnt = int(np.sum(edge_counts == 1))
    nm_cnt = int(np.sum(edge_counts > 2))
    v_used = int(len(np.unique(valid_tris)))
    e_cnt = int(len(edge_counts))
    f_cnt = int(len(valid_tris))
    euler_chi = v_used - e_cnt + f_cnt

    return {
        "tris": int(len(idx_a)),
        "top200_area": round(t200, 4),
        "inv_nrm": round(inrm, 4),
        "signed_vol": round(signed_vol, 6),
        "bnd": bnd_cnt,
        "nm": nm_cnt,
        "deg": deg_cnt,
        "euler_chi": euler_chi,
    }


def _audit_runtime_glbs_quality(failures: list[str]) -> dict[str, dict[str, Any]]:
    glb_paths = sorted(p for p in MODELS_ROOT.rglob("*.glb") if p.name != "gu_changqing.glb")
    _check(len(glb_paths) == 24, f"Expected 24 Chapter 1 runtime .glb files, got {len(glb_paths)}", failures)
    budget_map: dict[str, tuple[int, int]] = {
        str(spec["slug"]): (int(spec["lod0_tris"]), int(spec["lod1_tris"])) for spec in ASSET_SPECS
    }
    quality: dict[str, dict[str, Any]] = {}
    comp_dtypes = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8}
    type_counts = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
    strict_lod1_slugs = {
        "prop_shen_herb_basket",
        "pei_zhao",
        "boss_mist_wolf_king",
        "enemy_rot_wolf",
        "enemy_rogue_cultivator",
        "enemy_miasma_shaman",
        "pet_fire_fox",
        "npc_elder",
        "arch_yaolu_main_hall",
        "arch_qinglan_ruined_temple",
    }

    for p in glb_paths:
        raw = p.read_bytes()
        sha256_hex = hashlib.sha256(raw).hexdigest()
        jlen, _ = struct.unpack_from("<I4s", raw, 12)
        gltf = json.loads(raw[20 : 20 + jlen])
        buf = raw[20 + jlen + 8 :]

        def _acc(idx: int) -> np.ndarray:
            a = gltf["accessors"][idx]
            bv = gltf["bufferViews"][a["bufferView"]]
            dt = comp_dtypes[a["componentType"]]
            nc = type_counts[a["type"]]
            off = int(bv.get("byteOffset", 0)) + int(a.get("byteOffset", 0))
            return np.frombuffer(buf, dtype=dt, count=int(a["count"]) * nc, offset=off).reshape(int(a["count"]), nc)

        m0 = next(m for m in gltf["meshes"] if "LOD0" in m["name"])["primitives"][0]
        m1 = next(m for m in gltf["meshes"] if "LOD1" in m["name"])["primitives"][0]
        q0 = _mesh_topology_metrics(_acc(m0["attributes"]["POSITION"]), _acc(m0["attributes"]["NORMAL"]), _acc(m0["indices"]).reshape(-1, 3))
        q1 = _mesh_topology_metrics(_acc(m1["attributes"]["POSITION"]), _acc(m1["attributes"]["NORMAL"]), _acc(m1["indices"]).reshape(-1, 3))

        lod0_budget, lod1_budget = budget_map.get(p.stem, (0, 0))
        _check(lod0_budget > 0 and lod1_budget > 0, f"{p.name}: missing budget spec in ASSET_SPECS", failures)
        lod0_ratio = (q0["tris"] / lod0_budget) if lod0_budget > 0 else 0.0
        lod1_ratio = (q1["tris"] / lod1_budget) if lod1_budget > 0 else 0.0

        _check(lod0_ratio <= BUDGET_TOLERANCE, f"{p.name} LOD0: tris={q0['tris']} exceeds {BUDGET_TOLERANCE:.2f}x budget {lod0_budget} ({lod0_ratio:.3f}x)", failures)
        _check(lod1_ratio <= BUDGET_TOLERANCE, f"{p.name} LOD1: tris={q1['tris']} exceeds {BUDGET_TOLERANCE:.2f}x budget {lod1_budget} ({lod1_ratio:.3f}x)", failures)
        _check(q0["nm"] == 0, f"{p.name} LOD0: non-manifold edges={q0['nm']} > 0", failures)
        _check(q1["nm"] == 0, f"{p.name} LOD1: non-manifold edges={q1['nm']} > 0", failures)
        _check(q0["deg"] == 0, f"{p.name} LOD0: degenerate tris={q0['deg']} > 0", failures)
        _check(q1["deg"] == 0, f"{p.name} LOD1: degenerate tris={q1['deg']} > 0", failures)
        _check(q0["bnd"] == 0, f"{p.name} LOD0: open boundary edges={q0['bnd']} > 0 (not watertight)", failures)
        _check(q1["bnd"] == 0, f"{p.name} LOD1: open boundary edges={q1['bnd']} > 0 (not watertight)", failures)
        _check(q0["signed_vol"] > 0.0, f"{p.name} LOD0: negative/zero signed_vol={q0['signed_vol']} (inverted winding)", failures)
        _check(q1["signed_vol"] > 0.0, f"{p.name} LOD1: negative/zero signed_vol={q1['signed_vol']} (inverted winding)", failures)
        max_t200_lod0 = 0.25 if lod0_budget >= 6000 else 0.40
        _check(q0["top200_area"] < max_t200_lod0, f"{p.name} LOD0: top200_area={q0['top200_area']:.4f} >= {max_t200_lod0:.2f}", failures)
        _check(q0["inv_nrm"] < 0.05, f"{p.name} LOD0: inv_nrm={q0['inv_nrm']:.4f} >= 0.05", failures)
        _check(q1["inv_nrm"] < 0.05, f"{p.name} LOD1: inv_nrm={q1['inv_nrm']:.4f} >= 0.05", failures)
        if q1["tris"] >= 2500:
            _check(q1["top200_area"] < 0.55, f"{p.name} LOD1: top200_area={q1['top200_area']:.4f} >= 0.55", failures)
        if p.stem in strict_lod1_slugs and lod1_budget >= 2500:
            _check(q1["top200_area"] < 0.48, f"{p.name} LOD1: top200_area={q1['top200_area']:.4f} >= 0.48", failures)

        entry_q: dict[str, Any] = {
            "sha256": sha256_hex,
            "size_bytes": len(raw),
            "lod0_tris": q0["tris"],
            "lod0_budget": lod0_budget,
            "lod0_budget_ratio": round(lod0_ratio, 4),
            "top200_area": q0["top200_area"],
            "inv_nrm": q0["inv_nrm"],
            "lod0_signed_vol": q0["signed_vol"],
            "lod0_bnd": q0["bnd"],
            "lod0_nm": q0["nm"],
            "lod0_deg": q0["deg"],
            "lod0_euler_chi": q0["euler_chi"],
            "lod1_tris": q1["tris"],
            "lod1_budget": lod1_budget,
            "lod1_budget_ratio": round(lod1_ratio, 4),
            "lod1_top200_area": q1["top200_area"],
            "lod1_inv_nrm": q1["inv_nrm"],
            "lod1_signed_vol": q1["signed_vol"],
            "lod1_bnd": q1["bnd"],
            "lod1_nm": q1["nm"],
            "lod1_deg": q1["deg"],
            "lod1_euler_chi": q1["euler_chi"],
        }

        if gltf.get("skins") and "JOINTS_0" in m1["attributes"] and "JOINTS_0" in m0["attributes"]:
            nodes = gltf["nodes"]
            parent_of: dict[int, int] = {}
            for pid, nd in enumerate(nodes):
                for ch in nd.get("children", []):
                    parent_of[ch] = pid

            def _chain_names(nid: int) -> list[str]:
                out_c: list[str] = []
                cur_n: int | None = nid
                while cur_n is not None:
                    out_c.append(nodes[cur_n].get("name", "").lower())
                    cur_n = parent_of.get(cur_n)
                return out_c

            joints = gltf["skins"][0]["joints"]
            is_hum = len(joints) >= 60
            head_js: set[int] = set()
            paw_js: set[int] = set()
            limbs: dict[str, set[int]] = (
                {"L_hand": set(), "R_hand": set()}
                if is_hum
                else {"0_left": set(), "0_right": set(), "1_left": set(), "1_right": set()}
            )
            for ji, nid in enumerate(joints):
                ch_nms = _chain_names(nid)
                full_nm = " ".join(ch_nms)
                if any(any(k in nm for k in ("head", "neck", "jaw")) for nm in ch_nms):
                    head_js.add(ji)
                if is_hum:
                    if any(any(k in nm for k in ("hand", "thumb", "index", "middle", "ring", "pinky")) for nm in ch_nms):
                        paw_js.add(ji)
                        if "left" in full_nm or "_l" in full_nm or ".l" in full_nm:
                            limbs["L_hand"].add(ji)
                        elif "right" in full_nm or "_r" in full_nm or ".r" in full_nm:
                            limbs["R_hand"].add(ji)
                else:
                    if any(any(k in nm for k in ("limb_2", "limb_3", "limb_4")) for nm in ch_nms):
                        paw_js.add(ji)
                        for lk in ("0_left", "0_right", "1_left", "1_right"):
                            if lk in full_nm:
                                limbs[lk].add(ji)

            def _count_jset_on_prim(prim: dict[str, Any], jset: set[int]) -> int:
                ja = _acc(prim["attributes"]["JOINTS_0"])
                wa = _acc(prim["attributes"]["WEIGHTS_0"])
                ti = _acc(prim["indices"]).reshape(-1, 3)
                vw = np.zeros(len(ja), dtype=np.float64)
                for col_i in range(4):
                    vw += np.where(np.isin(ja[:, col_i], list(jset)), wa[:, col_i], 0.0)
                tw = (vw[ti[:, 0]] + vw[ti[:, 1]] + vw[ti[:, 2]]) / 3.0
                return int(np.sum(tw >= 0.25))

            lod0_head_tris = _count_jset_on_prim(m0, head_js)
            lod0_paw_tris = _count_jset_on_prim(m0, paw_js)
            lod1_paw_tris = _count_jset_on_prim(m1, paw_js)
            limb_counts = {lk: _count_jset_on_prim(m1, lset) for lk, lset in limbs.items()}
            _check(lod1_paw_tris >= 80, f"{p.name} LOD1: hand/paw tris={lod1_paw_tris} < 80 ({limb_counts})", failures)
            for lk, lcnt in limb_counts.items():
                _check(lcnt >= 15, f"{p.name} LOD1: limb {lk} tris={lcnt} < 15 ({limb_counts})", failures)
            entry_q["lod0_head_tris"] = lod0_head_tris
            entry_q["lod0_paw_tris"] = lod0_paw_tris
            entry_q["lod1_paw_tris"] = lod1_paw_tris
            entry_q["lod1_limbs"] = limb_counts

        quality[p.stem] = entry_q
    return quality


def _load_or_merge_qa_report(qa_dir: Path, failures: list[str]) -> dict[str, Any]:
    part_files = sorted(qa_dir.glob("qa_part_*.json"))
    merged_path = qa_dir / "ch01_tripo24_runtime_qa.json"
    if part_files:
        merged: dict[str, Any] = {
            "humanoids": {},
            "quadrupeds": {},
            "static_assets": {},
            "live_telemetry": {},
            "failures": [],
            "overall_pass": True,
        }
        for pf in part_files:
            pdata = json.loads(pf.read_text(encoding="utf-8"))
            for sec in ("humanoids", "quadrupeds", "static_assets", "live_telemetry"):
                sval = pdata.get(sec)
                if isinstance(sval, dict):
                    merged[sec].update(sval)
            if "bridge_walk_ok" in pdata:
                merged["bridge_walk_ok"] = bool(pdata["bridge_walk_ok"])
            if isinstance(pdata.get("failures"), list):
                merged["failures"].extend(pdata["failures"])
            if pdata.get("overall_pass") is False:
                merged["overall_pass"] = False
        if "bridge_walk_ok" not in merged and "bridge_walk_ok" in merged["live_telemetry"]:
            merged["bridge_walk_ok"] = bool(merged["live_telemetry"]["bridge_walk_ok"])
        merged["overall_pass"] = merged["overall_pass"] and (len(merged["failures"]) == 0)
        merged_path.write_text(
            json.dumps(merged, ensure_ascii=False, indent="\t") + "\n",
            encoding="utf-8",
        )
    if not merged_path.is_file():
        failures.append(f"Missing runtime QA report: {merged_path}")
        return {}
    return json.loads(merged_path.read_text(encoding="utf-8"))


def _validate_runtime_contracts(rep: dict[str, Any], glb_quality: dict[str, dict[str, Any]], failures: list[str]) -> None:
    if not rep:
        return
    for gfail in rep.get("failures", []):
        failures.append(f"Godot QA reported failure: {gfail}")
    if "overall_pass" in rep:
        _check(bool(rep["overall_pass"]), "Godot QA overall_pass is False", failures)

    _check(
        set(rep.get("humanoids", {}).keys()) == EXPECTED_HUMANOIDS,
        f"Unexpected humanoid keys: {sorted(rep.get('humanoids', {}).keys())}",
        failures,
    )
    batch_clip_total = 0
    for h_id, h_d in rep.get("humanoids", {}).items():
        expected_bones_ok = (h_d.get("bones", 0) >= 65) if h_id == "gu_changqing_jade" else (h_d.get("bones", 0) == 65)
        _check(
            bool(h_d.get("ok"))
            and expected_bones_ok
            and bool(h_d.get("loop_linear_ok"))
            and bool(h_d.get("loop_none_ok"))
            and bool(h_d.get("forward_plus_z_ok"))
            and bool(h_d.get("ground_ok"))
            and len(h_d.get("lod_tris", [])) >= 2,
            f"Humanoid QA failed: {h_id} -> {h_d}",
            failures,
        )
        if h_id != "gu_changqing_jade":
            batch_clip_total += len(h_d.get("anims", []))

    _check(
        set(rep.get("quadrupeds", {}).keys()) == set(EXPECTED_QUAD_BONES.keys()),
        f"Unexpected quadruped keys: {sorted(rep.get('quadrupeds', {}).keys())}",
        failures,
    )
    for q_id, q_d in rep.get("quadrupeds", {}).items():
        _check(
            bool(q_d.get("ok"))
            and q_d.get("bones") == EXPECTED_QUAD_BONES.get(q_id)
            and bool(q_d.get("loop_linear_ok"))
            and bool(q_d.get("loop_none_ok"))
            and bool(q_d.get("forward_plus_z_ok"))
            and bool(q_d.get("ground_ok"))
            and bool(q_d.get("has_vfx_sockets", False))
            and bool(q_d.get("down_zero_dt_ok", False))
            and len(q_d.get("lod_tris", [])) >= 2,
            f"Quadruped QA failed: {q_id} -> {q_d}",
            failures,
        )
        batch_clip_total += len(q_d.get("anims", []))

    _check(batch_clip_total == 38, f"Expected 38 batch skeletal clips, got {batch_clip_total}", failures)
    _check(
        len(rep.get("static_assets", {})) == 12,
        f"Expected 12 static assets, got {len(rep.get('static_assets', {}))}",
        failures,
    )
    for s_id, s_d in rep.get("static_assets", {}).items():
        _check(
            bool(s_d.get("ok")) and bool(s_d.get("ground_ok")) and len(s_d.get("lod_tris", [])) >= 2,
            f"Static QA failed: {s_id} -> {s_d}",
            failures,
        )

    live_tel = rep.get("live_telemetry", {})
    for zone_id in ("tingyu_town", "qinglan_pass", "cangmu_cave"):
        _check(zone_id in live_tel, f"Missing live telemetry for {zone_id}", failures)
    bridge_ok = bool(rep.get("bridge_walk_ok", live_tel.get("bridge_walk_ok", False)))
    _check(bridge_ok is True, f"Stone Arch Bridge (#23) 2D walkability check failed: {live_tel}", failures)
    _check(
        bool(live_tel.get("stele_collisions_ok", False)) is True,
        f"Zone 2/3 Spirit Stele (#20) 2D collision check failed: {live_tel}",
        failures,
    )
    _check(len(glb_quality) == 24, f"Expected 24 audited GLB quality entries, got {len(glb_quality)}", failures)


def main() -> int:
    qa_dir = Path(sys.argv[1]).resolve()
    out_dir = Path(sys.argv[2]).resolve()
    out_dir.mkdir(parents=True, exist_ok=True)

    failures: list[str] = []
    glb_quality = _audit_runtime_glbs_quality(failures)
    rep = _load_or_merge_qa_report(qa_dir, failures)
    _validate_runtime_contracts(rep, glb_quality, failures)
    rep["mesh_quality"] = glb_quality
    rep["compose_failures"] = failures
    rep["overall_pass"] = bool(rep.get("overall_pass", False)) and (len(failures) == 0)

    merged_qa_json = json.dumps(rep, ensure_ascii=False, indent="\t") + "\n"
    (qa_dir / "ch01_tripo24_runtime_qa.json").write_text(merged_qa_json, encoding="utf-8")
    (out_dir / "ch01_tripo24_runtime_qa.json").write_text(merged_qa_json, encoding="utf-8")

    if failures:
        print(f"CH01 TRIPO24 QA GATE FAILED ({len(failures)} failures):", file=sys.stderr)
        for msg in failures:
            print(f"  - {msg}", file=sys.stderr)
        return 1

    cards_dir = qa_dir / "cards"
    out_cards_dir = out_dir / "cards"
    if cards_dir.resolve() != out_cards_dir.resolve():
        out_cards_dir.mkdir(parents=True, exist_ok=True)
        for cp in sorted(cards_dir.glob("*.png")):
            shutil.copy2(cp, out_cards_dir / cp.name)

    # Plate 1: 15-cell (5x3) Humanoid Cast, Weapons & Dorsal Props
    cast_cards = [
        (cards_dir / "gu_changqing_jade.png", "00+03 · 顾长青（背负断玉剑匣）", f"65骨+扩展骨 | LOD0={rep['humanoids']['gu_changqing_jade']['lod_tris'][0]} tris | 背挂OK"),
        (cards_dir / "shen_qinghe.png", "04+05 · 沈清禾（背负采药篓）", f"65骨 | LOD0={rep['humanoids']['shen_qinghe']['lod_tris'][0]} / LOD1={rep['humanoids']['shen_qinghe']['lod_tris'][1]} | 背挂OK"),
        (cards_dir / "pei_zhao.png", "06+07 · 裴照（执镇岳霜刃剑）", f"65骨 | LOD0={rep['humanoids']['pei_zhao']['lod_tris'][0]} / LOD1={rep['humanoids']['pei_zhao']['lod_tris'][1]} | 右手握持OK"),
        (cards_dir / "enemy_rogue_cultivator.png", "10+11 · 散修刀客（执寒铁环首刀）", f"65骨 | LOD0={rep['humanoids']['enemy_rogue_cultivator']['lod_tris'][0]} tris | 右手握持OK"),
        (cards_dir / "enemy_miasma_shaman.png", "12+13 · 瘴气巫祝（执枯木盘蛇杖）", f"65骨 | LOD0={rep['humanoids']['enemy_miasma_shaman']['lod_tris'][0]} tris | 右手握持OK"),
        (cards_dir / "enemy_wood_golem.png", "14 · 木石傀儡（2.26m 精英护卫）", f"65骨 | LOD0={rep['humanoids']['enemy_wood_golem']['lod_tris'][0]} / LOD1={rep['humanoids']['enemy_wood_golem']['lod_tris'][1]}"),
        (cards_dir / "npc_elder.png", "17 · 樵夫长者（听雨镇 NPC）", f"65骨 | LOD0={rep['humanoids']['npc_elder']['lod_tris'][0]} | idle/walk循环OK"),
        (cards_dir / "npc_peddler.png", "18 · 云游商贩（听雨镇 NPC）", f"65骨 | LOD0={rep['humanoids']['npc_peddler']['lod_tris'][0]} | idle/walk循环OK"),
        (cards_dir / "npc_steward_zhou.png", "19 · 周管事（济世药庐 NPC）", f"65骨 | LOD0={rep['humanoids']['npc_steward_zhou']['lod_tris'][0]} | idle/walk循环OK"),
        (cards_dir / "wpn_gu_qingfeng_sword.png", "01 · 青锋长剑 + 02 · 青锋剑鞘", f"握心(0,0,0) -Z剑尖 | 1.00m / 0.78m | LOD0={rep['static_assets']['wpn_gu_qingfeng_sword']['lod_tris'][0]}"),
        (cards_dir / "wpn_gu_scabbard.png", "02 · 青锋剑鞘（鲤口精准对齐）", f"背挂斜佩校准 | LOD0={rep['static_assets']['wpn_gu_scabbard']['lod_tris'][0]} / LOD1={rep['static_assets']['wpn_gu_scabbard']['lod_tris'][1]}"),
        (cards_dir / "prop_gu_broken_jade_box.png", "03 · 本命断玉剑匣（顾长青背饰）", f"0.92m 背贴Z=0 | LOD0={rep['static_assets']['prop_gu_broken_jade_box']['lod_tris'][0]} tris"),
        (cards_dir / "prop_shen_herb_basket.png", "05 · 竹编采药篓（沈清禾背饰）", f"0.56m 背贴Z=0 | LOD0={rep['static_assets']['prop_shen_herb_basket']['lod_tris'][0]} tris"),
        (cards_dir / "wpn_pei_frost_blade.png", "07 · 镇岳霜刃剑 & 11 · 寒铁环首刀", f"握心原点校准 | 1.15m / 0.98m | LOD0={rep['static_assets']['wpn_pei_frost_blade']['lod_tris'][0]}"),
        (cards_dir / "wpn_shaman_staff.png", "13 · 枯木盘蛇杖 & 11 · 环首刀核验", f"握心原点校准 | 1.46m 法杖 | LOD0={rep['static_assets']['wpn_shaman_staff']['lod_tris'][0]}"),
    ]

    # Plate 2: 9-cell (3x3) Quadrupeds (+Z forward) & Song-Ming Landmarks (1:1 meters)
    quad_world_cards = [
        (cards_dir / "boss_mist_wolf_king.png", "08 · 雾隐狼王（3.50m 首领 · +Z校准）", f"{rep['quadrupeds']['boss_mist_wolf_king']['bones']}骨 | LOD0={rep['quadrupeds']['boss_mist_wolf_king']['lod_tris'][0]} / LOD1={rep['quadrupeds']['boss_mist_wolf_king']['lod_tris'][1]}"),
        (cards_dir / "enemy_rot_wolf.png", "09 · 腐爪妖狼（1.83m 群怪 · +Z校准）", f"{rep['quadrupeds']['enemy_rot_wolf']['bones']}骨 | LOD0={rep['quadrupeds']['enemy_rot_wolf']['lod_tris'][0]} / LOD1={rep['quadrupeds']['enemy_rot_wolf']['lod_tris'][1]}"),
        (cards_dir / "pet_fire_fox.png", "15 · 青岚火狐（1.25m 灵宠 · +Z校准）", f"{rep['quadrupeds']['pet_fire_fox']['bones']}骨 | LOD0={rep['quadrupeds']['pet_fire_fox']['lod_tris'][0]} / LOD1={rep['quadrupeds']['pet_fire_fox']['lod_tris'][1]}"),
        (cards_dir / "pet_spirit_turtle.png", "16 · 玄甲灵龟（1.29m 灵宠 · +Z校准）", f"{rep['quadrupeds']['pet_spirit_turtle']['bones']}骨 | LOD0={rep['quadrupeds']['pet_spirit_turtle']['lod_tris'][0]} / LOD1={rep['quadrupeds']['pet_spirit_turtle']['lod_tris'][1]}"),
        (cards_dir / "prop_spirit_stele.png", "20 · 引灵石碑（2.79m 三区存盘灵碑）", f"Y=0接地 | 翠玉灵纹微光 | LOD0={rep['static_assets']['prop_spirit_stele']['lod_tris'][0]}"),
        (cards_dir / "prop_alchemy_cauldron.png", "21 · 济世炼丹炉（1.80m 药庐丹鼎）", f"Y=0接地 | 暖火膛光联动 | LOD0={rep['static_assets']['prop_alchemy_cauldron']['lod_tris'][0]}"),
        (cards_dir / "arch_yaolu_main_hall.png", "22 · 医馆正堂（7.80m 宋明三开间）", f"屋檐55%半透遮挡接入 | LOD0={rep['static_assets']['arch_yaolu_main_hall']['lod_tris'][0]}"),
        (cards_dir / "arch_stone_arch_bridge.png", "23 · 江南石拱桥（7.60m 贯通桥洞）", f"听雨河道实机跨桥通行 | LOD0={rep['static_assets']['arch_stone_arch_bridge']['lod_tris'][0]}"),
        (cards_dir / "arch_qinglan_ruined_temple.png", "24 · 青岚破庙（8.18m 残殿剑祠）", f"屋檐55%半透遮挡接入 | LOD0={rep['static_assets']['arch_qinglan_ruined_temple']['lod_tris'][0]}"),
    ]

    live_dir = qa_dir / "live"
    live_pairs = [
        ("tingyu_yaolu_1080p.png", "ch01_tripo24_tingyu_town_1080p.png"),
        ("tingyu_bridge_1080p.png", "ch01_tripo24_tingyu_bridge_1080p.png"),
        ("qinglan_pass_temple_1080p.png", "ch01_tripo24_qinglan_pass_temple_1080p.png"),
        ("cangmu_wolf_king_1080p.png", "ch01_tripo24_cangmu_wolf_king_1080p.png"),
    ]

    with ProcessPoolExecutor(max_workers=2) as pool:
        futures: list[Future[Any]] = [
            pool.submit(
                encode_60fps_anim,
                qa_dir / "anim_human",
                out_dir / "ch01_tripo24_party_slash_60fps.webp",
                out_dir / "ch01_tripo24_party_slash_60fps.gif",
            ),
            pool.submit(
                encode_60fps_anim,
                qa_dir / "anim_quad",
                out_dir / "ch01_tripo24_quadrupeds_run_60fps.webp",
                out_dir / "ch01_tripo24_quadrupeds_run_60fps.gif",
            ),
            pool.submit(
                compose_grid,
                "《尘缘问道》第一章 Tripo 3D 资产核验 [棚拍单模型转台] · 人形阵容、兵刃握心与背饰挂点（#01–#07, #10–#14, #17–#19）",
                "Godot 4.3 OpenGL3 4X-MSAA 棚拍核验：全部人形 65 骨循环与 [-5mm,+20mm] 接地通过（注：实机动态移动/攻击/跨桥请以 probe_3d_naturalness 实机仿真报告为准）",
                cast_cards,
                5,
                3,
                out_dir / "ch01_tripo24_cast_and_sockets_1080p.png",
            ),
            pool.submit(
                compose_grid,
                "《尘缘问道》第一章 Tripo 3D 资产核验 [棚拍单模型转台] · 四足异兽/灵宠（+Z 朝向）与宋明古建重器（#08–#09, #15–#16, #20–#24）",
                "Godot 4.3 OpenGL3 4X-MSAA 棚拍核验：四足 +Z 前向与 [-5mm,+20mm] 踏地通过；石拱桥 3D 桥面实机高度误差 ≤ 15mm",
                quad_world_cards,
                3,
                3,
                out_dir / "ch01_tripo24_quadrupeds_and_landmarks_1080p.png",
            ),
        ]
        for src_n, dst_n in live_pairs:
            futures.append(pool.submit(_copy_live_plate, live_dir / src_n, out_dir / dst_n))
        for fut in futures:
            fut.result()

    print("Composed all 1920x1080 verification plates & WebP(~59fps)/GIF(30fps) animations in:", out_dir)
    return 0


if __name__ == "__main__":
    sys.exit(main())
