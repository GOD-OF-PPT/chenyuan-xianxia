#!/usr/bin/env python3
"""CP-03 / Painted Backdrop Spike: Static Review Page Builder (`painted-bg-review.html`).

Implements Spec Section 3 (`build_review_page.py`):
- Aggregates whitebox outputs (`legacy.png`, `color.png`, `edges.png`), style references,
  composition/final candidates, alignment reports/overlays, and optional R3/R4 in-game captures/videos
  into a self-contained static HTML bundle (`painted-bg-review.html` + `painted-bg-review-assets/`)
  ready for `gh-pages` deployment.
- Strictly uses factual metrics & issue notes (Spec 0.2).
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


REQUIRED_PAINTED_BG_BRANCHES = [
    "codex/painted-bg-docs",
    "codex/painted-bg-tools",
    "codex/painted-bg-runtime",
    "codex/painted-bg-tingyu-assets",
]


def resolve_git_sha7(rev: str = "HEAD") -> str:
    try:
        out = subprocess.check_output(
            ["git", "rev-parse", "--short=7", rev],
            cwd=str(REPO_ROOT),
            text=True,
        ).strip()
        if out:
            return out
    except Exception:
        pass
    return "unknown"


def verify_four_branch_ancestry(build_sha: str, gates_report_rel: str = "") -> dict[str, str]:
    """Enforce §11 C3: build_sha MUST contain the latest commit of all 4 painted-bg branches."""
    branch_shas: dict[str, str] = {}
    missing: list[str] = []
    for br in REQUIRED_PAINTED_BG_BRANCHES:
        b_sha = resolve_git_sha7(br)
        branch_shas[br] = b_sha
        rc = subprocess.call(
            ["git", "merge-base", "--is-ancestor", br, build_sha],
            cwd=str(REPO_ROOT),
        )
        if rc != 0:
            missing.append(f"{br}@{b_sha}")
    if missing:
        raise RuntimeError(
            f"[build_review_page] ABORT: build_sha={build_sha} is missing commits from {missing}! "
            "All 4 painted-bg branches MUST be merged before building R3/R4 review page."
        )
    if gates_report_rel:
        gp = (REPO_ROOT / gates_report_rel).resolve()
        if gp.exists():
            gdoc = json.loads(gp.read_text(encoding="utf-8"))
            g_sha = str(gdoc.get("build_sha", "")).strip()
            if g_sha and g_sha != "unknown":
                rc_diff = subprocess.call(
                    ["git", "diff", "--quiet", g_sha, build_sha, "--", "project", "tools"],
                    cwd=str(REPO_ROOT),
                )
                if rc_diff != 0:
                    raise RuntimeError(
                        f"[build_review_page] ABORT: project/ or tools/ changed between gates build_sha={g_sha} and page build_sha={build_sha}!"
                    )
    return branch_shas


def verify_r3_capture_manifest(
    zone_id: str,
    cfg: dict[str, Any],
    build_sha: str,
    gdoc: dict[str, Any],
) -> str:
    """Enforce H2: EVERY displayed R3 still and closeup must match current-build r3_capture_manifest.json SHA-256."""
    man_rel = str(cfg.get("capture_manifest_path") or f"assets_src/painted_bg/{zone_id}/qa/r3_capture_manifest.json")
    man_p = (REPO_ROOT / man_rel).resolve()
    if not man_p.exists():
        raise RuntimeError(
            f"[build_review_page] ABORT (H2): Missing capture manifest {man_p}. "
            "Run build_r3_closeups.py from fresh captures before building review page."
        )
    mdoc = json.loads(man_p.read_text(encoding="utf-8"))
    m_sha = str(mdoc.get("build_sha", "")).strip()
    g_sha = str(gdoc.get("build_sha", "")).strip() if isinstance(gdoc, dict) else ""
    if not m_sha or m_sha == "unknown":
        raise RuntimeError(f"[build_review_page] ABORT (H2): Invalid build_sha in {man_p}")
    for label_sha, cmp_sha in [("manifest", m_sha), ("gates", g_sha)]:
        if cmp_sha and cmp_sha != "unknown" and cmp_sha != build_sha:
            rc_diff = subprocess.call(
                ["git", "diff", "--quiet", cmp_sha, build_sha, "--", "project", "tools"],
                cwd=str(REPO_ROOT),
            )
            if rc_diff != 0:
                raise RuntimeError(
                    f"[build_review_page] ABORT (H2): {label_sha} build_sha={cmp_sha} mismatches page build_sha={build_sha}!"
                )
    artifacts = mdoc.get("artifacts", {})
    if not isinstance(artifacts, dict) or not artifacts:
        raise RuntimeError(f"[build_review_page] ABORT (H2): Empty artifacts map in {man_p}")

    checked = 0
    required_paths: list[str] = []
    for pr in cfg.get("r3_pairs", []):
        if isinstance(pr, dict):
            if pr.get("painted_path"):
                required_paths.append(str(pr["painted_path"]))
            if pr.get("legacy_path"):
                required_paths.append(str(pr["legacy_path"]))
    for cu in cfg.get("closeups", []):
        if isinstance(cu, dict) and cu.get("path"):
            required_paths.append(str(cu["path"]))

    for rel_str in required_paths:
        src_p = (REPO_ROOT / rel_str).resolve()
        if not src_p.exists():
            raise RuntimeError(f"[build_review_page] ABORT (H2): Missing R3 review image: {rel_str}")
        rel_norm = str(src_p.relative_to(REPO_ROOT))
        entry = artifacts.get(rel_norm)
        if not isinstance(entry, dict):
            raise RuntimeError(
                f"[build_review_page] ABORT (H2): Un-manifested/stale R3 image not in {man_rel}: {rel_norm}"
            )
        live_sha = sha256_file(src_p)
        exp_sha = str(entry.get("sha256", ""))
        if live_sha != exp_sha:
            raise RuntimeError(
                f"[build_review_page] ABORT (H2): SHA-256 mismatch for {rel_norm} (live={live_sha[:12]} vs manifest={exp_sha[:12]})!"
            )
        checked += 1
    return f" | H2 清单已逐张核验 {checked} 张 ({m_sha})"


def stage_asset(
    src: Path,
    assets_dir: Path,
    dst_name: str | None = None,
    build_sha: str = "",
    assets_dir_name: str = "painted-bg-review-assets",
) -> tuple[str, str]:
    raw_name = dst_name or src.name
    p = Path(raw_name)
    if build_sha and not p.stem.endswith(f"_{build_sha}"):
        final_name = f"{p.stem}_{build_sha}{p.suffix}"
    else:
        final_name = raw_name
    dst = assets_dir / final_name
    shutil.copy2(src, dst)
    return f"./{assets_dir_name}/{final_name}", final_name


def _render_gates_table_html(cfg: dict[str, Any], build_sha: str, enforce_e1_f2: bool = False) -> str:
    gp_rel = cfg.get("gates_report_path", "")
    if not gp_rel:
        if enforce_e1_f2:
            raise RuntimeError("[build_review_page] ABORT: E1/F2 未测! Missing gates_report_path in review spec.")
        return ""
    gp = (REPO_ROOT / gp_rel).resolve()
    if not gp.exists():
        if enforce_e1_f2:
            raise RuntimeError(f"[build_review_page] ABORT: E1/F2 未测! Missing gates report file: {gp}")
        return ""
    gdoc = json.loads(gp.read_text(encoding="utf-8"))
    g_zid = str(gdoc.get("zone_id", ""))
    if g_zid in ("qinglan_pass", "cangmu_cave"):
        pm = gdoc.get("projection_math_gate", {})
        oc = gdoc.get("occlusion_h1_g2_gate", {})
        ab = gdoc.get("ab14_readability_gate", {})
        gr = gdoc.get("grounding_and_idle_gate", {})
        lv = gdoc.get("live_interactables_and_f9_gate", {})
        pf = gdoc.get("performance_frame_time_gate", {})
        ck_rows = ""
        for ck in oc.get("checkpoints", []):
            ck_rows += (
                f"<tr><td><strong>{ck.get('id')}</strong> <span class=\"badge\">{'PASS' if ck.get('pass') else 'FAIL'}</span></td>"
                f"<td><code>{ck.get('pos_px')}</code></td>"
                f"<td>预期遮挡: <code>{ck.get('expect_occ')}</code> | 实测遮挡 <code>{ck.get('occ_px')} px</code> | 可见比 <code>{ck.get('visible_ratio')}</code> | H1 内部碎洞 <code>{ck.get('pinhole_px')} px</code></td></tr>"
            )
        ab_rows = ""
        for anm, ad in (ab.get("actors", {}) or {}).items():
            ab_rows += (
                f"<tr><td><strong>{anm}</strong> <span class=\"badge\">{'PASS' if ad.get('pass') else 'FAIL'}</span></td>"
                f"<td>躯干/地面亮度比 <code>{ad.get('torso_to_ground_ratio')}</code>（躯干 {ad.get('torso_luma_255')} / 地面 {ad.get('ground_luma_255')}）</td>"
                f"<td>脚下局部光照采样 <code>{ad.get('local_light_mult')}</code>（门禁 [0.70, 1.30]）</td></tr>"
            )
        g_samples = ", ".join(
            f"{s.get('spot')}: {s.get('err_m')}m" for s in (gr.get("samples", []) or [])
        )
        zone_cn = "苍木灵枢古窟" if g_zid == "cangmu_cave" else "青岚山道"
        g1_desc = "Gate 1 投影数学（含石阶与八卦祭坛）" if g_zid == "cangmu_cave" else "Gate 1 投影数学（含 -5.8m 断崖 G3）"
        g2_hdr = "Gate 2 遮挡 / 盘根石笋 / G2 八卦祭坛台基 / 双古碑检查点" if g_zid == "cangmu_cave" else "Gate 2 遮挡 / H1 树竹无碎洞 / G2 破庙台阶 / 古碑检查点"
        g4_desc = "Gate 4 接地、双云纹石阶与 240 帧待机锁足" if g_zid == "cangmu_cave" else "Gate 4 接地、双栈桥与 240 帧待机锁足"
        if g_zid == "cangmu_cave":
            live_map = lv.get("live_3d_visible") or {}
            live_ok_v = lv.get("live_3d_props_visible") if "live_3d_props_visible" in lv else (bool(live_map) and all(live_map.values()))
            steles_ok_v = lv.get("steles_3d_hidden_in_painted") if "steles_3d_hidden_in_painted" in lv else (
                bool(lv.get("stele_cave_mid_hidden_in_painted")) and bool(lv.get("stele_wolf_altar_hidden_in_painted"))
            )
            t4 = ab.get("t4_w1_01_cave_palette") or {}
            t4_str = f" · T4-W1-01 均亮度 <code>{t4.get('mean_luma')}</code> / 霓虹 <code>{t4.get('neon_pct')}%</code>" if t4 else ""
            g5_detail = (
                f"毒棘墙/石门/幽花/石匣/遗骸 5 项活体 3D 保留: <code>{live_ok_v}</code> · "
                f"双引灵古碑手绘态隐藏旧 3D: <code>{steles_ok_v}</code> · "
                f"F9 对称还原: <code>{lv.get('f9_toggle_symmetric')}</code>{t4_str}"
            )
        else:
            g5_detail = (
                f"受瘴幼兽 3D 可见: <code>{lv.get('injured_beast_live_3d_visible')}</code> · "
                f"赤阳火芝 3D 可见: <code>{lv.get('herb_pass_1_live_3d_visible')}</code> · "
                f"引灵古碑手绘态隐藏旧 3D: <code>{lv.get('stele_3d_hidden_in_painted')}</code> · "
                f"F9 对称还原: <code>{lv.get('f9_toggle_symmetric')}</code>"
            )
        return f"""
      <div id="gates-table" style="margin-top:18px;border:1px solid var(--border);border-radius:8px;padding:12px 14px;background:#171a19;">
        <h3 style="margin:0 0 8px 0;font-size:15px;">{zone_cn} R3 运行时技术门禁实测表（构建 SHA: <code>{build_sha}</code> · 全部门禁: <span class="badge">{'PASS' if gdoc.get('all_gates_pass') else 'FAIL'}</span>）</h3>
        <div style="font-size:13px;color:var(--muted);line-height:1.7;margin-bottom:10px;">
          <div>• <strong>{g1_desc}</strong>：<code>{'PASS' if pm.get('pass') else 'FAIL'}</code>（3 机位最差像素误差 <code>{pm.get('worst_mean_err_255')}/255</code> ≤2.5，边缘偏移 <code>{pm.get('worst_edge_shift_px')} px</code> ≤1.0）</div>
          <div>• <strong>{g4_desc}</strong>：<code>{'PASS' if gr.get('pass') else 'FAIL'}</code>（240 帧脚部最大漂移 <code>{gr.get('idle_240f_max_drift_mm')} mm</code> ≤2.0 mm；采样：<code>{g_samples}</code>）</div>
          <div>• <strong>Gate 5 活体 3D 交互与 F9 对称切换</strong>：<code>{'PASS' if lv.get('pass') else 'FAIL'}</code>（{g5_detail}）</div>
          <div>• <strong>Gate 6 1080p 帧耗时性能</strong>：<code>{'PASS' if pf.get('pass') else 'FAIL'}</code>（手绘 <code>{pf.get('painted_ms')} ms</code> vs 旧版 <code>{pf.get('legacy_ms')} ms</code>，增幅 <code>{pf.get('delta_pct')}%</code> ≤+10%）</div>
        </div>
        <table style="margin-bottom:10px;">
          <thead><tr><th>{g2_hdr}</th><th>坐标 (px)</th><th>实测数值</th></tr></thead>
          <tbody>{ck_rows}</tbody>
        </table>
        <table>
          <thead><tr><th>Gate 3 AB-14 角色进画可读性</th><th>躯干/地面亮度比 (≥0.60)</th><th>脚下局部光照探针 ([0.70, 1.30])</th></tr></thead>
          <tbody>{ab_rows}</tbody>
        </table>
      </div>"""

    cg = gdoc.get("character_readability_and_local_light_gate", {})
    ps = cg.get("party_street_integration", {})
    gc = cg.get("gu_courtyard_integration", {})
    npc_d = cg.get("npc_peddler_cloth_check", {})

    rows_actor = [
        ("顾长青 · 药庐门口街面（深青色辨识色）", ps.get("gu_changqing", {})),
        ("沈清禾 · 药庐门口街面（青绿医衫）", ps.get("shen_qinghe", {})),
        ("裴昭 · 药庐门口街面（米白玄边劲装）", ps.get("pei_zhao", {})),
        ("顾长青 · 药庐外院夯土", gc),
        ("货郎 NPC · 街面（零特例豁免）", npc_d),
    ]
    actor_trs = ""
    for label, d in rows_actor:
        if not d:
            continue
        ratio = d.get("torso_to_ground_ratio", "-")
        tluma = d.get("torso_luma_255", "-")
        gluma = d.get("ground_luma_255", "-")
        hue_drift = d.get("garment_hue_drift_deg", "-")
        sat_ret = d.get("garment_sat_retention", "-")
        sdiff_raw = d.get("sat_rel_diff_vs_raw", d.get("sat_rel_diff", 0.0))
        sdiff_pct = f"{float(sdiff_raw) * 100.0:.1f}%" if isinstance(sdiff_raw, (int, float)) else "-"
        csat = d.get("char_primary_sat", "-")
        rsat = d.get("raw_primary_sat", "-")
        part_dluma = d.get("part_skin_vs_cloth_luma_diff_255", "-")
        part_dhue = d.get("part_skin_vs_cloth_hue_diff_deg", "-")
        ocov = d.get("ink_outline_coverage", 0.0)
        ocov_pct = f"{float(ocov) * 100.0:.1f}%" if isinstance(ocov, (int, float)) else "-"
        cdrop = d.get("contact_shadow_drop_255", "-")
        ddrop = d.get("directional_shadow_drop_255", "-")
        camo_pct = d.get("intra_zone_camo_blotch_pct", d.get("cloth_camo_blotch_pct", 0.0))
        pinholes = d.get("opaque_pinhole_px", 0)
        p_ok = d.get("pass", True)
        p_badge = "PASS" if p_ok else "FAIL"
        actor_trs += f"""
        <tr>
          <td><strong>{label}</strong> <span class="badge">{p_badge}</span></td>
          <td><code>{ratio}</code>（躯干 {tluma} / 地面 {gluma}）</td>
          <td>色相差 <code>{hue_drift}°</code> | 饱和保留 <code>{sat_ret}×</code>（偏差 <code>{sdiff_pct}</code>，实测 {csat} / 原贴图 {rsat}）</td>
          <td>脸衣明度差 <code>{part_dluma}</code> / 色相差 <code>{part_dhue}°</code></td>
          <td>墨线 <code>{ocov_pct}</code> | 接触影 <code>{cdrop}</code> / 方向影 <code>{ddrop}</code></td>
          <td>分区内碎斑 <code>{float(camo_pct):.2f}%</code> | 镂空 <code>{pinholes} px</code></td>
        </tr>"""

    al_summary = ""
    ap_rel = cfg.get("alignment_report_path", "")
    if ap_rel and (REPO_ROOT / ap_rel).exists():
        adoc = json.loads((REPO_ROOT / ap_rel).read_text(encoding="utf-8"))
        asum = adoc.get("summary", {})
        al_summary = (
            f"轮廓对齐：均值 <code>{asum.get('key_occluder_mean_edge_dist_px', '-')} px</code> (≤4) | "
            f"P98 <code>{asum.get('key_occluder_p98_edge_dist_px', '-')} px</code> (≤12) | "
            f"可行走路界 <code>{asum.get('walkable_boundary_dev_px', '-')} px</code> (≤6) | "
            f"2D 碰撞墙对新白模 <code>{asum.get('collision_2d_wall_vs_wb_px', '-')} px</code> (≤8)"
        )

    pm = gdoc.get("projection_math_gate", {})
    gr = gdoc.get("grounding_gate", {})
    pf = gdoc.get("performance_frame_time_gate", {})
    cw = gdoc.get("folkhouses_6_collision_walk_gate", {})
    ig_g = gdoc.get("idle_grounding_stability_gate")
    tg_g = gdoc.get("training_ground_dummy_gate")
    # F3 / G1 / H1: Strict anti-fallback — NEVER fall back to self-referential scan or old 5-checkpoint gate!
    oc_g = gdoc.get("occlusion_8_checkpoints_gate")
    g2_g = gdoc.get("g2_yaolu_main_hall_steps_gate")
    rs_g = gdoc.get("occluder_ring_scan_gate")
    cw_str = ""
    if cw:
        cw_str = (
            f"6 栋移位与修整民居碰撞实走：<code>{'PASS' if cw.get('pass') else 'FAIL'}</code>"
            f"（穿入新屋 <code>{cw.get('house_penetration_count', 0)}</code> / 旧址空气墙阻挡 <code>{cw.get('phantom_airwall_blocks', 0)}</code> / 实走受试 <code>{cw.get('houses_tested', 0)} 栋</code>）"
        )

    cps = oc_g.get("checkpoints", []) if isinstance(oc_g, dict) else []
    cp_by_id = {str(c.get("id", "")): c for c in cps if isinstance(c, dict)}
    required_e1_ids = ("06_wall_front_tight", "07_bamboo_side_tight", "08_willow_half_behind")
    has_full_e1 = isinstance(oc_g, dict) and len(cps) >= 8 and all(k in cp_by_id for k in required_e1_ids)
    has_full_g2 = isinstance(g2_g, dict) and len(g2_g.get("samples", [])) >= 2
    has_full_g1 = (
        isinstance(rs_g, dict)
        and int(rs_g.get("occluders_scanned", 0)) > 0
        and str(rs_g.get("reference_mode", "")) == "legacy_3d_ab"
        and "mismatch_count" in rs_g
    )
    has_full_ig = isinstance(ig_g, dict) and int(ig_g.get("frames_sampled", 0)) >= 120
    has_full_tg = isinstance(tg_g, dict) and int(tg_g.get("dummy_count", 0)) == 3

    if not has_full_e1:
        oc_str = 'E1 遮挡与边缘零误触发：<span class="badge warn">E1 未测</span>'
        if enforce_e1_f2:
            raise RuntimeError(
                "[build_review_page] ABORT: E1 未测! Missing occlusion_8_checkpoints_gate or checkpoints 06/07/08."
            )
    else:
        cp6 = cp_by_id["06_wall_front_tight"]
        cp7 = cp_by_id["07_bamboo_side_tight"]
        cp8 = cp_by_id["08_willow_half_behind"]
        ov6_pct = f"{float(cp6.get('target_mask_overlap_ratio', 0.0)) * 100.0:.0f}%"
        ov7_pct = f"{float(cp7.get('target_mask_overlap_ratio', 0.0)) * 100.0:.0f}%"
        pinhole8 = int(cp8.get("botany_silhouette_pinhole_px", 0))
        g2_note = ""
        if has_full_g2:
            g2_note = (
                f" · <strong>G2</strong> 正堂石阶 <code>(1260,578)/(1300,572)</code> 误触发 <code>{g2_g.get('max_occluded_px', 0)} px</code>"
                f"（<code>{'PASS' if g2_g.get('pass') else 'FAIL'}</code>）"
            )
        oc_str = (
            f"E1/F1/G2/H1 遮挡与台阶零误触发（{len(cps)} 检查点+台阶）：<code>{'PASS' if oc_g.get('pass') and (not has_full_g2 or g2_g.get('pass')) else 'FAIL'}</code>"
            f" | ⑥紧贴墙前误触发 <code>{cp6.get('occluded_silhouette_mask_px', '-')} px</code>（重叠 <code>{ov6_pct}</code>）"
            f" · ⑦紧贴真竹丛侧误触发 <code>{cp7.get('occluded_silhouette_mask_px', '-')} px</code>（<code>{cp7.get('overlap_mask_id', '-')}</code> 坐标 <code>{cp7.get('pos_px', '-')}</code> 重叠 <code>{ov7_pct}</code>）"
            f" · ⑧垂柳半身遮挡可见比 <code>{cp8.get('visible_ratio', '-')}</code>"
            f"（H1 内部碎洞 <code>{pinhole8} px</code> · 未挡区漂移 <code>{cp8.get('visible_part_composite_delta_255', '-')}/255</code>）"
            + g2_note
        )

    if not has_full_g2:
        oc_str += ' | G2 正堂台阶：<span class="badge warn">G2 未测</span>'
        if enforce_e1_f2:
            raise RuntimeError(
                "[build_review_page] ABORT: G2 未测! Missing g2_yaolu_main_hall_steps_gate in gates report."
            )

    if not has_full_g1:
        rs_str = 'G1/H1 独立 3D 基准环形扫描：<span class="badge warn">G1 未测</span>'
        if enforce_e1_f2:
            raise RuntimeError(
                "[build_review_page] ABORT: G1 未测! Missing legacy_3d_ab occluder_ring_scan_gate in gates report."
            )
    else:
        bot_note = ""
        if "botany_card_occluders_scanned" in rs_g:
            bot_note = (
                f" + 树竹 card 双真值 <code>{rs_g.get('botany_card_occluders_scanned', 0)} 个</code>"
                f"（均 IoU <code>{rs_g.get('botany_card_mean_iou', '-')}</code> / 碎洞 <code>{rs_g.get('botany_max_pinhole_pct', 0)}%</code>）"
            )
        rs_str = (
            f"G1/H1 独立基准（F9 实心 <code>legacy_3d_ab</code>{bot_note}）16×2 环形扫描：<code>{'PASS' if rs_g.get('pass') else 'FAIL'}</code>"
            f"（扫描遮挡物 <code>{rs_g.get('occluders_scanned', 0)} 个</code> / 2D 可走环形点 <code>{rs_g.get('walkable_samples_tested', rs_g.get('samples_tested', 0))} 处</code>"
            f" [过滤碰撞墙内点 <code>{rs_g.get('blocked_by_2d_collision_skipped', 0)}</code>]："
            f"8px 误差带均 IoU <code>{rs_g.get('mean_occluded_iou', '-')}</code> · 不一致点 <code>{rs_g.get('mismatch_count', '-')}</code>）"
        )

    if not has_full_ig:
        ig_str = '静止 <code>idle</code> 双足锁地：<span class="badge warn">idle 未测</span>'
        if enforce_e1_f2:
            raise RuntimeError("[build_review_page] ABORT: Missing idle_grounding_stability_gate in gates report.")
    else:
        ig_str = (
            f"静止 <code>idle</code> 锁地稳定性（{ig_g.get('frames_sampled', 240)} 帧）：<code>{'PASS' if ig_g.get('pass') else 'FAIL'}</code>"
            f"（最大 XZ 漂移 <code>{ig_g.get('worst_xz_drift_mm', '-')} mm</code> ≤3.0 · 最大 Y 起伏 <code>{ig_g.get('worst_y_fluct_mm', '-')} mm</code> ≤3.0 · 鞋底范围 <code>{ig_g.get('sole_min_y_range_mm', '-')} mm</code> ∈[0,6]）"
        )

    if not has_full_tg:
        tg_str = '西北演武木人桩：<span class="badge warn">演武未测</span>'
        if enforce_e1_f2:
            raise RuntimeError("[build_review_page] ABORT: Missing training_ground_dummy_gate in gates report.")
    else:
        tg_str = (
            f"西北演武空地 3 尊木人桩：<code>{'PASS' if tg_g.get('pass') else 'FAIL'}</code>"
            f"（打击 <code>{tg_g.get('hits_verified', 0)}</code> · <code>in_combat={tg_g.get('in_combat_during_practice', False)}</code>"
            f" · 零存档/养成污染 <code>{tg_g.get('zero_save_pollution', False)}</code>）"
        )

    gate_sha = gdoc.get("build_sha", build_sha)
    return f"""
      <h2 id="gates-table" style="margin-top:20px;">手绘合成画面实测自动闸门数值表（门禁构建 SHA: <code>{gate_sha}</code>，页面合流 SHA: <code>{build_sha}</code>，全体角色零豁免）</h2>
      <div class="meta" style="margin-bottom:10px;">
        <span>投影误差：<code>{pm.get('worst_mean_err_255', '-')}/255</code> (≤2) / 边缘错位 <code>{pm.get('worst_edge_shift_px', '-')} px</code> (≤1)</span>
        <span>{al_summary}</span>
        <span>{cw_str}</span>
        <span>{oc_str}</span>
        <span>{rs_str}</span>
        <span>{ig_str}</span>
        <span>{tg_str}</span>
        <span>石拱桥高度误差：<code>{gr.get('bridge_walk_sync_max_err_m', '-')} m</code> / 鞋底最低 <code>{gr.get('gu_sole_min_y_m', '-')} m</code></span>
        <span>软件 GL 帧时间回归：<code>{pf.get('delta_pct', '-')}%</code>（硬件 GPU 与 WebGL 实机帧率：<strong>待审核人实机验证</strong>，未测不标通过）</span>
      </div>
      <table>
        <thead>
          <tr>
            <th>实测对象（手绘合成画面 · 零豁免）</th>
            <th>AB-14 躯干/地面比<br/><span style="font-weight:400;color:var(--muted);">门禁：[0.60, 0.85]</span></th>
            <th>D1/D2 材质分区辨识色 & 饱和度保持<br/><span style="font-weight:400;color:var(--muted);">门禁：色相差 ≤12° | 保留 ≥0.80× (偏差 ≤±20%)</span></th>
            <th>D1 部位可分辨（脸/手 vs 主衣）<br/><span style="font-weight:400;color:var(--muted);">门禁：明度差 ≥15/255 或 色相差 ≥20°</span></th>
            <th>外轮廓墨线 & 接触/方向影压暗<br/><span style="font-weight:400;color:var(--muted);">门禁：墨线存在 | 阴影差 ≥8/255</span></th>
            <th>单衣服分区内连续性 & 不透明<br/><span style="font-weight:400;color:var(--muted);">门禁：分区内碎斑 ≤2% | 0 镂空</span></th>
          </tr>
        </thead>
        <tbody>{actor_trs}</tbody>
      </table>"""


def build_page(
    zone_id: str,
    stage_label: str,
    out_dir: Path,
    spec_json: Path | None,
    cli_build_sha: str = "",
    skip_ancestor_check: bool = False,
    html_name: str = "painted-bg-review.html",
    assets_dir_name: str = "painted-bg-review-assets",
) -> None:
    if out_dir.exists():
        shutil.rmtree(out_dir)
    assets_dir = out_dir / assets_dir_name
    assets_dir.mkdir(parents=True, exist_ok=True)

    cfg: dict[str, Any] = {}
    if spec_json and spec_json.exists():
        cfg = json.loads(spec_json.read_text(encoding="utf-8"))

    build_sha = (cli_build_sha or str(cfg.get("build_sha", "")) or resolve_git_sha7()).strip()
    is_r3_or_r4 = stage_label.strip().upper().startswith(("R3", "R4"))
    branch_ancestry_note = ""
    manifest_note = ""
    if is_r3_or_r4:
        gp_rel_top = str(cfg.get("gates_report_path", ""))
        if not skip_ancestor_check:
            b_shas = verify_four_branch_ancestry(build_sha, gp_rel_top)
            branch_ancestry_note = " | 已验合流祖先: " + ", ".join(
                f"{k.replace('codex/painted-bg-', '')}@{v}" for k, v in b_shas.items()
            )
        gdoc_top: dict[str, Any] = {}
        if gp_rel_top and (REPO_ROOT / gp_rel_top).exists():
            gdoc_top = json.loads((REPO_ROOT / gp_rel_top).read_text(encoding="utf-8"))
        manifest_note = verify_r3_capture_manifest(zone_id, cfg, build_sha, gdoc_top)
    status_badge_text = str(cfg.get("status_badge", "")).strip()
    if not status_badge_text:
        if stage_label.strip().upper().startswith("R3"):
            status_badge_text = "R3 返修中（四分支已合流，待审核人打分签收）"
        else:
            status_badge_text = f"{stage_label}（待审核人拍板）"

    zone_focus_map = {
        "tingyu_town": ("药庐门口", 1180, 700, "整镇", "R0/R1/R2 已签收", "门洞敞开"),
        "qinglan_pass": ("破庙前庭与东栈桥", 1650, 580, "青岚山道全区", "R0 全章风格已锁定 · 待 R1 拍板", "双栈桥通行"),
        "cangmu_cave": ("雾隐狼王祭坛", 1850, 540, "苍木古窟全区", "R0 全章风格已锁定 · 待 R1 拍板", "洞道通行"),
    }
    focus_name, focus_x, focus_y, zone_noun, pre_badge_text, pass_label = zone_focus_map.get(
        zone_id, ("核心机位", 1200, 700, zone_id, "R0 风格已锁定", "通行校验")
    )

    zone_src = REPO_ROOT / "assets_src" / "painted_bg" / zone_id
    wb_dir = zone_src / "whitebox"

    baselines: list[dict[str, str]] = []
    for fn, label in [
        ("legacy.png", f"当前旧版 3D {zone_noun}画面 (2400×1400)"),
        ("color.png", f"{zone_noun}结构白模颜色图 (2400×1400)"),
        ("edges.png", f"{zone_noun} ID+法线边缘图 (2400×1400)"),
    ]:
        p = wb_dir / fn
        if p.exists():
            b_url, b_fname = stage_asset(p, assets_dir, f"wb_{fn}", build_sha, assets_dir_name)
            baselines.append({"label": f"{label} [{b_fname}]", "url": b_url})

    candidates_data: list[dict[str, Any]] = []
    sun_dir_default = "[0.4557, -0.7547, 0.4719]"
    legend_p = wb_dir / "id_legend.json"
    if legend_p.exists():
        ldoc = json.loads(legend_p.read_text(encoding="utf-8"))
        sun_dir_default = json.dumps(ldoc.get("sun_dir_light_to_scene", [0.4557, -0.7547, 0.4719]))

    extra_notes = ""
    r3_pairs_html = ""
    is_r3_or_r4 = stage_label.strip().upper().startswith(("R3", "R4"))
    if cfg:
        extra_notes = cfg.get("header_note", "")
        for item in cfg.get("candidates", []):
            img_p = (REPO_ROOT / item["path"]).resolve()
            img_url, img_fname = stage_asset(img_p, assets_dir, item.get("asset_name") or img_p.name, build_sha, assets_dir_name)
            ov_url = ""
            if item.get("overlay_path"):
                ov_p = (REPO_ROOT / item["overlay_path"]).resolve()
                if ov_p.exists():
                    ov_url, _ = stage_asset(ov_p, assets_dir, f"ov_{img_p.stem}.png", build_sha, assets_dir_name)
            candidates_data.append({
                "id": item["id"],
                "code": item["code"],
                "title": item["title"],
                "img": img_url,
                "fname": img_fname,
                "build_sha": build_sha,
                "overlay": ov_url,
                "sha256": sha256_file(img_p),
                "metrics": item.get("metrics", ""),
                "facts": item.get("facts", ""),
                "issues": item.get("issues", "无已识别结构穿帮"),
            })
        r3_pairs = cfg.get("r3_pairs", [])
        closeups = cfg.get("closeups", [])
        gates_tbl_html = _render_gates_table_html(cfg, build_sha, enforce_e1_f2=(is_r3_or_r4 and not skip_ancestor_check))
        if r3_pairs:
            rows_html = ""
            for pr in r3_pairs:
                p_path = (REPO_ROOT / pr["painted_path"]).resolve()
                p_url, p_fname = stage_asset(p_path, assets_dir, p_path.name, build_sha, assets_dir_name)
                p_sha = sha256_file(p_path)[:16]
                leg_html = ""
                if pr.get("legacy_path"):
                    l_path = (REPO_ROOT / pr["legacy_path"]).resolve()
                    l_url, l_fname = stage_asset(l_path, assets_dir, l_path.name, build_sha, assets_dir_name)
                    l_sha = sha256_file(l_path)[:16]
                    leg_html = f"""
                    <div class="card">
                      <img src="{l_url}" style="aspect-ratio:16/9;" alt="{pr['code']} Legacy" onclick="window.open(this.src,'_blank')" />
                      <div class="card-body">
                        <div class="card-title"><span>{pr['code']} · 旧版 3D 同机位对照</span><span class="badge warn">旧版 3D · SHA {build_sha}</span></div>
                        <div class="hash">文件: {l_fname} | 构建 SHA: {build_sha} | SHA-256: {l_sha}…</div>
                      </div>
                    </div>"""
                else:
                    leg_html = f"""
                    <div class="card" style="justify-content:center;align-items:center;padding:24px;color:var(--muted);">
                      <div>{pr['code']} 为手绘遮挡剪影专项机位（旧版使用 55% 屋顶半透而非双视口剪影）</div>
                    </div>"""
                rows_html += f"""
                <div style="display:grid;grid-template-columns:1fr 1fr;gap:14px;margin-bottom:16px;">
                  {leg_html}
                  <div class="card selected">
                    <img src="{p_url}" style="aspect-ratio:16/9;" alt="{pr['code']} Painted" onclick="window.open(this.src,'_blank')" />
                    <div class="card-body">
                      <div class="card-title"><span>{pr['code']} · {pr['title']}</span><span class="badge">手绘合成 1080p · SHA {build_sha}</span></div>
                      <div class="metrics">{pr.get('metrics', '')}</div>
                      <div>{pr.get('notes', '')}</div>
                      <div class="hash">文件: {p_fname} | 构建 SHA: {build_sha} | SHA-256: {p_sha}…（点击查看 1920×1080 无损原图）</div>
                    </div>
                  </div>
                </div>"""
            cu_html = ""
            if closeups:
                cu_cards = ""
                for cu_idx, cu in enumerate(closeups):
                    cu_p = (REPO_ROOT / cu["path"]).resolve()
                    cu_url, cu_fname = stage_asset(cu_p, assets_dir, cu_p.name, build_sha, assets_dir_name)
                    cu_sha = sha256_file(cu_p)[:16]
                    anchor_id = "f4-party-trio-2x" if "party_trio_2x" in cu_p.name else f"closeup-{cu_idx + 1}"
                    cu_cards += f"""
                    <div id="{anchor_id}" class="card">
                      <img src="{cu_url}" style="aspect-ratio:auto;object-fit:contain;background:#0d0f0e;" alt="{cu['title']}" onclick="window.open(this.src,'_blank')" />
                      <div class="card-body">
                        <div class="card-title"><span>{cu['title']}</span><span class="badge">局部放大 · SHA {build_sha}</span></div>
                        <div>{cu.get('notes', '')}</div>
                        <div class="hash">文件: <a href="{cu_url}" target="_blank" style="color:var(--accent);">{cu_fname}</a> | 构建 SHA: {build_sha} | SHA-256: {cu_sha}…</div>
                      </div>
                    </div>"""
                cu_title = cfg.get(
                    "closeups_section_title",
                    "2× / 1:1 局部放大与前后对照无损核验（H1 树竹 card 无碎洞 / H2 同批次清单 / 西北双屋修整 / 演武木人桩 / 静止 idle 锁地 / G1·G2·F4）",
                )
                cu_html = f'<h2 id="closeups" style="margin-top:18px;">{cu_title}</h2><div class="grid">{cu_cards}</div>'
            r3_sec_title = cfg.get(
                "r3_section_title",
                f"0. R3 游戏内 1080p 合成静帧并排核验（4 核心机位 + 2 边缘机位：左=旧版 3D，右=手绘背景+3D 角色合成 · 合流构建 SHA <code>{build_sha}</code>）",
            ).replace("{build_sha}", build_sha)
            r3_pairs_html = f"""
    <section id="r3-stills" class="panel">
      <h2>{r3_sec_title}</h2>
      {rows_html}
      {cu_html}
      {gates_tbl_html}
    </section>"""
    else:
        gen_dir = zone_src / "gen"
        for p in sorted(gen_dir.glob("composition_*.png")):
            img_url, img_fname = stage_asset(p, assets_dir, p.name, build_sha, assets_dir_name)
            ov_p = gen_dir / "alignment" / f"{p.stem}_overlay.png"
            rep_p = gen_dir / "alignment" / f"{p.stem}_report.json"
            ov_url = stage_asset(ov_p, assets_dir, ov_p.name, build_sha, assets_dir_name)[0] if ov_p.exists() else ""
            metrics_str = ""
            issues_str = "待人工审阅"
            if rep_p.exists():
                rep = json.loads(rep_p.read_text(encoding="utf-8"))
                s = rep.get("summary", {})
                metrics_str = (
                    f"边缘均值 {s.get('key_occluder_mean_edge_dist_px', '-')}px | "
                    f"P98 {s.get('key_occluder_p98_edge_dist_px', '-')}px | "
                    f"路界偏差 {s.get('walkable_boundary_dev_px', '-')}px | "
                    f"{pass_label}: {'是' if s.get('yaolu_gate_open_ok') else '否'}"
                )
                if rep.get("failures"):
                    issues_str = "；".join(rep["failures"])
                else:
                    issues_str = "自动对齐与通行检查通过，请重点审阅画风与地面肌理层次"
            candidates_data.append({
                "id": p.stem,
                "code": p.stem.replace("composition_", "构图 "),
                "title": f"{zone_noun}构图候选 {p.stem.split('_')[-1]}",
                "img": img_url,
                "fname": img_fname,
                "build_sha": build_sha,
                "overlay": ov_url,
                "sha256": sha256_file(p),
                "metrics": metrics_str,
                "facts": f"2400×1400 {zone_noun} 1:1 地图像素构图稿（输入：{zone_noun}白模 + R0 候选 04 风格基准 + 千里江山标题画）。",
                "issues": issues_str,
            })

    style_refs_html = ""
    for ref_fn, ref_title in [
        ("r0_selected_style_target.png", "R0 已确认风格基准（候选 04 · 工笔青绿润墨）"),
        ("title_qianli_jiangshan.png", "项目自有标题画参考（《千里江山》矿物色板）"),
    ]:
        rp = REPO_ROOT / "assets_src" / "painted_bg" / "style_refs" / ref_fn
        if rp.exists():
            rurl, rfname = stage_asset(rp, assets_dir, ref_fn, build_sha, assets_dir_name)
            rsha = sha256_file(rp)
            style_refs_html += f"""
            <div class="card">
              <img src="{rurl}" alt="{ref_title}" onclick="window.open(this.src,'_blank')" />
              <div class="card-body">
                <div class="card-title"><span>{ref_title}</span><span class="badge">自有参考 · SHA {build_sha}</span></div>
                <div class="hash">文件: {rfname} | SHA-256: {rsha}</div>
              </div>
            </div>"""

    base_opts_html = "\n".join(
        f'<option value="{b["url"]}">{b["label"]}</option>' for b in baselines
    )
    pick_opts_html = "\n".join(
        f'<option value="{c["id"]}">{c["code"]} · {c["title"]}</option>' for c in candidates_data
    )

    html = f"""<!DOCTYPE html>
<html lang="zh-CN">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>《尘缘问道》手绘背景验证 · {stage_label} 审核台</title>
  <style>
    :root {{
      --bg: #141615;
      --panel: #1d201f;
      --border: #323836;
      --text: #e6e4dc;
      --muted: #9fa6a0;
      --accent: #6da38b;
      --warn: #d49b54;
    }}
    * {{ box-sizing: border-box; }}
    body {{
      margin: 0;
      padding: 24px;
      background: var(--bg);
      color: var(--text);
      font-family: system-ui, -apple-system, "Noto Sans SC", "PingFang SC", sans-serif;
      line-height: 1.55;
    }}
    .wrap {{ max-width: 1520px; margin: 0 auto; }}
    header, .panel {{
      background: var(--panel);
      border: 1px solid var(--border);
      border-radius: 10px;
      padding: 18px 22px;
      margin-bottom: 20px;
    }}
    h1 {{ margin: 0 0 8px 0; font-size: 22px; }}
    h2 {{ margin: 0 0 12px 0; font-size: 17px; }}
    .meta {{ display: flex; flex-wrap: wrap; gap: 10px 18px; font-size: 13px; color: var(--muted); }}
    .badge {{
      display: inline-block;
      padding: 2px 8px;
      border-radius: 4px;
      background: #27332e;
      color: #a9d4c0;
      border: 1px solid #3c544a;
      font-size: 12px;
    }}
    .badge.warn {{ background: #362b1c; color: #eec184; border-color: #5c4628; }}
    .controls {{ display: flex; flex-wrap: wrap; gap: 10px; align-items: center; margin-bottom: 12px; }}
    button, select {{
      background: #252a28;
      color: var(--text);
      border: 1px solid var(--border);
      border-radius: 6px;
      padding: 7px 12px;
      font-size: 13px;
      cursor: pointer;
    }}
    button.active {{ background: #2d463c; border-color: var(--accent); color: #fff; }}
    .compare-box {{
      position: relative;
      width: 100%;
      aspect-ratio: 12 / 7;
      background: #0d0f0e;
      border: 1px solid var(--border);
      border-radius: 8px;
      overflow: hidden;
      user-select: none;
    }}
    .compare-box.native-zoom {{
      aspect-ratio: auto;
      height: 680px;
      overflow: auto;
    }}
    .compare-inner {{ position: relative; width: 100%; height: 100%; }}
    .compare-box.native-zoom .compare-inner {{ width: 2400px; height: 1400px; }}
    .compare-inner img {{
      position: absolute;
      inset: 0;
      width: 100%;
      height: 100%;
      object-fit: cover;
      pointer-events: none;
    }}
    .clip-left {{ position: absolute; inset: 0; overflow: hidden; }}
    .divider-line {{
      position: absolute;
      top: 0;
      bottom: 0;
      width: 2px;
      background: #fff;
      box-shadow: 0 0 6px rgba(0,0,0,0.8);
      pointer-events: none;
    }}
    .corner-tag {{
      position: absolute;
      top: 12px;
      padding: 4px 10px;
      background: rgba(15, 18, 17, 0.84);
      border: 1px solid rgba(255,255,255,0.18);
      border-radius: 4px;
      font-size: 12px;
      pointer-events: none;
    }}
    .corner-tag.left {{ left: 12px; }}
    .corner-tag.right {{ right: 12px; }}
    .slider-row {{ display: flex; align-items: center; gap: 12px; margin-top: 10px; font-size: 13px; color: var(--muted); }}
    .slider-row input[type=range] {{ flex: 1; accent-color: var(--accent); }}
    .grid {{ display: grid; grid-template-columns: repeat(auto-fill, minmax(360px, 1fr)); gap: 14px; }}
    .card {{
      background: #171a19;
      border: 1px solid var(--border);
      border-radius: 8px;
      overflow: hidden;
      display: flex;
      flex-direction: column;
    }}
    .card.selected {{ border-color: var(--accent); box-shadow: 0 0 0 1px var(--accent); }}
    .card img {{ width: 100%; aspect-ratio: 12 / 7; object-fit: cover; cursor: pointer; display: block; }}
    .card-body {{ padding: 11px 13px; font-size: 13px; flex: 1; }}
    .card-title {{ font-weight: 600; font-size: 14px; margin-bottom: 5px; display: flex; justify-content: space-between; gap: 6px; align-items: center; }}
    .metrics {{ font-size: 12px; color: #a9d4c0; margin-bottom: 5px; }}
    .issue {{ color: #ebb978; margin-top: 5px; font-size: 12px; }}
    .hash {{ font-family: ui-monospace, SFMono-Regular, monospace; font-size: 11px; color: var(--muted); margin-top: 5px; word-break: break-all; }}
    table {{ width: 100%; border-collapse: collapse; font-size: 13px; }}
    th, td {{ border: 1px solid var(--border); padding: 8px 10px; text-align: left; vertical-align: top; }}
    th {{ background: #232826; }}
    textarea, input[type=text] {{
      width: 100%;
      background: #141716;
      color: var(--text);
      border: 1px solid var(--border);
      border-radius: 6px;
      padding: 8px;
      font-size: 13px;
    }}
  </style>
</head>
<body>
  <div class="wrap">
    <header>
      <div style="display:flex; flex-wrap:wrap; justify-content:space-between; align-items:center; gap:8px; margin-bottom:6px;">
        <h1>《尘缘问道》手绘背景加 3D 角色验证 · {stage_label} 审核台</h1>
        <div style="display:flex; flex-wrap:wrap; gap:6px;">
          <span class="badge">{pre_badge_text}</span>
          <span class="badge">构建提交 SHA：<code>{build_sha}</code></span>
          <span class="badge warn">当前节点：{status_badge_text}</span>
        </div>
      </div>
      <div class="meta">
        <span>验证区域：<code>{zone_id}</code>（2400×1400 1:1 地图像素）</span>
        <span>主审机位：{focus_name} <code>({focus_x}, {focus_y})</code></span>
        <span>白模主光方向 <code>sun_dir</code>：<code>{sun_dir_default}</code>（左上 45° 暖天光）</span>
        <span>生成提交 SHA：<code>{build_sha}</code>（{branch_ancestry_note or '单区构建'}{manifest_note}）</span>
        <span>{extra_notes}</span>
      </div>
      <div class="controls" style="margin-top:12px; margin-bottom:0;">
        <span style="font-size:13px; color:var(--muted);">快速定位：</span>
        <button type="button" onclick="const el=document.getElementById('fullmap-compare'); if(el) el.scrollIntoView({{behavior:'smooth',block:'start'}});">🖼️ 2400×1400 {zone_noun}对比滑块</button>
        <button type="button" onclick="const el=document.getElementById('scorecard'); if(el) el.scrollIntoView({{behavior:'smooth',block:'center'}});">✍️ 审核打分与签收表</button>
      </div>
    </header>

    {r3_pairs_html}

    <section id="fullmap-compare" class="panel">
      <h2>1. {zone_noun} 2400×1400 前后对比滑块（支持切换对齐诊断图 & 1:1 {focus_name}原尺寸滚动检视）</h2>
      <div class="controls">
        <label>左侧对照图：
          <select id="baseSelect">
            {base_opts_html}
          </select>
        </label>
        <button id="toggleOverlayBtn" type="button">右侧显示：构图原图（点击切换对齐叠加诊断图）</button>
        <button id="zoomYaoluBtn" type="button">1:1 放大定位至【{focus_name}】</button>
      </div>
      <div id="candButtons" class="controls"></div>

      <div id="compareBox" class="compare-box">
        <div id="compareInner" class="compare-inner">
          <img id="rightImg" src="" alt="Candidate" />
          <div id="clipLeft" class="clip-left" style="width: 50%;">
            <img id="leftImg" src="{baselines[0]['url'] if baselines else ''}" alt="Baseline" />
          </div>
          <div id="dividerLine" class="divider-line" style="left: 50%;"></div>
          <div id="leftTag" class="corner-tag left">左侧：当前旧版 3D 画面</div>
          <div id="rightTag" class="corner-tag right">右侧：候选构图</div>
        </div>
      </div>

      <div class="slider-row">
        <span>拖动滑块对比：</span>
        <input id="splitRange" type="range" min="0" max="100" value="50" />
        <span id="splitVal">50%</span>
      </div>
      <div id="activeNotes" style="margin-top:10px; font-size:13px; color:var(--muted);"></div>
    </section>

    <section class="panel">
      <h2>2. 底图候选网格（共 {len(candidates_data)} 张，点击图片载入上方对比器）</h2>
      <div id="candGrid" class="grid"></div>
      <h2 style="margin-top:20px;">输入风格参考（仅限项目自有资产）</h2>
      <div class="grid">{style_refs_html}</div>
    </section>

    <section id="scorecard" class="panel">
      <h2>3. {stage_label} 审核人 1–5 分打分与签收表</h2>
      <table>
        <thead>
          <tr><th style="width:44%;">评审问题</th><th style="width:16%;">分数 (1–5)</th><th>批注 / 圈改位置</th></tr>
        </thead>
        <tbody>
          <tr><td>1. 第一眼，这像一款正经上架的游戏吗？</td><td><select class="score-sel"><option value="">待填</option><option>1</option><option>2</option><option>3</option><option>4</option><option>5</option></select></td><td><input type="text" class="note-inp" placeholder="选填批注" /></td></tr>
          <tr><td>2. 和标题画面是同一种风格吗？</td><td><select class="score-sel"><option value="">待填</option><option>1</option><option>2</option><option>3</option><option>4</option><option>5</option></select></td><td><input type="text" class="note-inp" placeholder="选填批注" /></td></tr>
          <tr><td>3. 有没有一眼看出来“假”或“崩”的地方？（有就圈出来）</td><td><select class="score-sel"><option value="">待填</option><option>1</option><option>2</option><option>3</option><option>4</option><option>5</option></select></td><td><input type="text" class="note-inp" placeholder="选填需局部修正的区域" /></td></tr>
          <tr><td>4. 能看清哪里能走、哪里是墙吗？</td><td><select class="score-sel"><option value="">待填</option><option>1</option><option>2</option><option>3</option><option>4</option><option>5</option></select></td><td><input type="text" class="note-inp" placeholder="选填批注" /></td></tr>
          <tr><td>5. 角色是否清楚，是否像站在场景里？（R3、R4 适用）</td><td><select class="score-sel">{'<option value="">待填</option><option>1</option><option>2</option><option>3</option><option>4</option><option>5</option>' if is_r3_or_r4 else '<option value="N/A">N/A</option><option>1</option><option>2</option><option>3</option><option>4</option><option>5</option>'}</select></td><td><input type="text" class="note-inp" placeholder="评估墨线、色带（无迷彩碎斑）、LUT与脚底投影融合度" /></td></tr>
          <tr><td>6. 和《永恒之柱》《极乐迪斯科》这类游戏相比，档次差距大吗？（只做人工对比）</td><td><select class="score-sel"><option value="">待填</option><option>1</option><option>2</option><option>3</option><option>4</option><option>5</option></select></td><td><input type="text" class="note-inp" placeholder="选填批注" /></td></tr>
        </tbody>
      </table>
      <div class="controls" style="margin-top:14px;">
        <label>{'阶段签收结论' if is_r3_or_r4 else '选定构图稿'}：<select id="pickSelect">{'<option value="R3 签收通过（前4项平均≥4），推进至 R4 实机录屏验收">R3 签收通过（前4项平均≥4），推进至 R4 实机录屏验收</option><option value="R3 暂不签收，需按批注继续局部调整">R3 暂不签收，需按批注继续局部调整</option>' if is_r3_or_r4 else pick_opts_html + '<option value="需按意见重出">需按意见重出</option>'}</select></label>
        <label>确认主光方向 <code>sun_dir</code>：
          <select id="sunSelect">
            <option value="{sun_dir_default}（左上 45° 暖天光，阴影投向右下，与白模一致）">已锁定左上 45° 主光 {sun_dir_default}</option>
            <option value="需微调 sun_dir">需微调 sun_dir</option>
          </select>
        </label>
        <button id="copyMdBtn" type="button" class="active">生成并复制评审结论 Markdown</button>
        <span id="copyHint" style="font-size:12px; color:var(--accent);"></span>
      </div>
      <textarea id="mdOut" rows="6" readonly placeholder="点击上方按钮生成评审结论 Markdown..."></textarea>
    </section>
  </div>

  <script>
    const CANDIDATES = {json.dumps(candidates_data, ensure_ascii=False)};
    let activeIdx = 0;
    let showOverlay = false;
    let nativeZoom = false;

    const baseSelect = document.getElementById('baseSelect');
    const candButtons = document.getElementById('candButtons');
    const candGrid = document.getElementById('candGrid');
    const compareBox = document.getElementById('compareBox');
    const compareInner = document.getElementById('compareInner');
    const leftImg = document.getElementById('leftImg');
    const rightImg = document.getElementById('rightImg');
    const clipLeft = document.getElementById('clipLeft');
    const dividerLine = document.getElementById('dividerLine');
    const leftTag = document.getElementById('leftTag');
    const rightTag = document.getElementById('rightTag');
    const splitRange = document.getElementById('splitRange');
    const splitVal = document.getElementById('splitVal');
    const activeNotes = document.getElementById('activeNotes');
    const toggleOverlayBtn = document.getElementById('toggleOverlayBtn');
    const zoomYaoluBtn = document.getElementById('zoomYaoluBtn');

    function syncLeftWidth() {{
      leftImg.style.width = compareInner.clientWidth + 'px';
      leftImg.style.height = compareInner.clientHeight + 'px';
    }}

    function setSplit(pct) {{
      const v = Math.max(0, Math.min(100, Number(pct)));
      splitRange.value = v;
      splitVal.textContent = v + '%';
      clipLeft.style.width = v + '%';
      dividerLine.style.left = v + '%';
      syncLeftWidth();
    }}

    function refreshRightImage() {{
      if (!CANDIDATES.length) return;
      const c = CANDIDATES[activeIdx];
      const useOv = showOverlay && c.overlay;
      rightImg.src = useOv ? c.overlay : c.img;
      rightTag.textContent = '右侧：' + c.code + (useOv ? '（对齐诊断叠加图：绿≤4px / 黄≤12px / 红>12px / 青=2D碰撞墙）' : ' · ' + c.title + ' [SHA ' + c.build_sha + ']');
      activeNotes.innerHTML = '<strong>' + c.code + '</strong> [构建 SHA: <code>' + c.build_sha + '</code>] ' + (c.metrics ? '[' + c.metrics + '] — ' : '') + c.facts + ' <span style="color:#ebb978;">备注：' + c.issues + '</span>';
    }}

    function selectCandidate(idx) {{
      activeIdx = idx;
      refreshRightImage();
      Array.from(candButtons.children).forEach((b, i) => b.classList.toggle('active', i === idx));
      Array.from(candGrid.children).forEach((card, i) => card.classList.toggle('selected', i === idx));
    }}

    CANDIDATES.forEach((c, idx) => {{
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.textContent = c.code;
      btn.onclick = () => selectCandidate(idx);
      candButtons.appendChild(btn);

      const card = document.createElement('div');
      card.className = 'card';
      card.innerHTML = `
        <img src="${{c.img}}" alt="${{c.code}}" />
        <div class="card-body">
          <div class="card-title"><span>${{c.code}} · ${{c.title}}</span><span class="badge">2400×1400 · SHA ${{c.build_sha}}</span></div>
          ${{c.metrics ? `<div class="metrics">${{c.metrics}}</div>` : ''}}
          <div>${{c.facts}}</div>
          <div class="issue">${{c.issues}}</div>
          <div class="hash">文件: ${{c.fname}} | 构建 SHA: ${{c.build_sha}} | SHA-256: ${{c.sha256}}</div>
        </div>
      `;
      card.querySelector('img').onclick = () => {{
        selectCandidate(idx);
        compareBox.scrollIntoView({{ behavior: 'smooth', block: 'center' }});
      }};
      candGrid.appendChild(card);
    }});

    baseSelect.onchange = () => {{
      leftImg.src = baseSelect.value;
      leftTag.textContent = '左侧：' + baseSelect.options[baseSelect.selectedIndex].text;
    }};

    toggleOverlayBtn.onclick = () => {{
      showOverlay = !showOverlay;
      toggleOverlayBtn.classList.toggle('active', showOverlay);
      toggleOverlayBtn.textContent = showOverlay ? '右侧显示：对齐诊断叠加图（点击返回原图）' : '右侧显示：构图原图（点击切换对齐叠加诊断图）';
      refreshRightImage();
    }};

    zoomYaoluBtn.onclick = () => {{
      nativeZoom = !nativeZoom;
      compareBox.classList.toggle('native-zoom', nativeZoom);
      zoomYaoluBtn.classList.toggle('active', nativeZoom);
      zoomYaoluBtn.textContent = nativeZoom ? '退出 1:1 放大（返回全区 2400×1400 视口）' : '1:1 放大定位至【{focus_name}】';
      setTimeout(() => {{
        syncLeftWidth();
        if (nativeZoom) {{
          compareBox.scrollLeft = Math.max(0, {focus_x} - Math.round(compareBox.clientWidth / 2));
          compareBox.scrollTop = Math.max(0, {focus_y} - Math.round(compareBox.clientHeight / 2));
        }}
      }}, 40);
    }};

    splitRange.oninput = (e) => setSplit(e.target.value);
    let dragging = false;
    compareInner.addEventListener('pointerdown', (e) => {{
      if (nativeZoom) return;
      dragging = true;
      const rect = compareInner.getBoundingClientRect();
      setSplit(Math.round(((e.clientX - rect.left) / rect.width) * 100));
    }});
    window.addEventListener('pointermove', (e) => {{
      if (!dragging || nativeZoom) return;
      const rect = compareInner.getBoundingClientRect();
      setSplit(Math.round(((e.clientX - rect.left) / rect.width) * 100));
    }});
    window.addEventListener('pointerup', () => {{ dragging = false; }});
    window.addEventListener('resize', syncLeftWidth);

    document.getElementById('copyMdBtn').onclick = async () => {{
      const rows = document.querySelectorAll('tbody tr');
      const lines = [
        '### {stage_label} 评审结论（构建 SHA: `{build_sha}`）',
        '- **阶段签收结论**：' + document.getElementById('pickSelect').value,
        '- **确认主光方向 sun_dir**：' + document.getElementById('sunSelect').value,
        '',
        '| 问题 | 分数 (1-5) | 批注 |',
        '|---|---|---|'
      ];
      rows.forEach((tr) => {{
        const sel = tr.querySelector('select.score-sel');
        if (!sel) return;
        const q = tr.children[0].textContent.trim();
        const score = sel.value || '-';
        const note = tr.querySelector('.note-inp').value.trim() || '-';
        lines.push(`| ${{q}} | ${{score}} | ${{note}} |`);
      }});
      const txt = lines.join('\\n');
      document.getElementById('mdOut').value = txt;
      try {{
        await navigator.clipboard.writeText(txt);
        document.getElementById('copyHint').textContent = '已复制到剪贴板';
      }} catch (_e) {{
        document.getElementById('copyHint').textContent = '已生成在下方文本框，请手动复制';
      }}
    }};

    if (CANDIDATES.length) selectCandidate(0);
    setTimeout(() => setSplit(50), 50);
  </script>
</body>
</html>
"""
    (out_dir / html_name).write_text(html, encoding="utf-8")
    print(f"[build_review_page] Built {out_dir / html_name} (build_sha={build_sha}) with {len(candidates_data)} candidates.")


def main() -> int:
    ap = argparse.ArgumentParser(description="Build static HTML review page for Painted Backdrop Spike")
    ap.add_argument("--zone", default="tingyu_town")
    ap.add_argument("--stage-label", default="R1 整镇构图稿")
    ap.add_argument("--spec-json", default="", help="Optional JSON listing candidate entries & notes")
    ap.add_argument("--build-sha", default="", help="Explicit converged 7-char build commit SHA")
    ap.add_argument("--skip-ancestor-check", action="store_true", help="Skip 4-branch ancestor check (R0-R2 only)")
    ap.add_argument("--html-name", default="painted-bg-review.html", help="Output HTML filename")
    ap.add_argument("--assets-dir-name", default="painted-bg-review-assets", help="Output assets subdir name")
    ap.add_argument("--out-dir", required=True, help="Output staging directory")
    args = ap.parse_args()

    spec_p = Path(args.spec_json).resolve() if args.spec_json else None
    build_page(
        args.zone,
        args.stage_label,
        Path(args.out_dir).resolve(),
        spec_p,
        args.build_sha,
        args.skip_ancestor_check,
        args.html_name,
        args.assets_dir_name,
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
