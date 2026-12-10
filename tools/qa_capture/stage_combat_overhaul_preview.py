#!/usr/bin/env python3
"""
Stage a physically save-isolated Combat/Character/VFX Overhaul review preview
into a dedicated subdirectory of `gh-pages` (e.g. `combat-overhaul-r1-1-preview/`),
without touching the formal root Web build (`index.html`, `chunks/`, etc.).

Hard safety guarantees (AGENTS.md / TA-11 / TA-12):
1. Preview `index.html` forces `"persistentPaths": []` (zero IndexedDB `/userfs` mount),
   verified by an explicit assertion before completion.
2. Web bundle size (`index.pck + index.wasm`) is strictly checked against the unified
   ceiling from `tools/qa_capture/combat_gate_thresholds.json` (`85 + 6 * n_painted_zones` MiB).
3. Generates `combat-motion-review.html` reading ALL gate redlines dynamically from
   `tools/qa_capture/combat_gate_thresholds.json` (zero duplicated thresholds), embedding
   1080p full-roster 0.25x studio showcase MP4s, 1080p gameplay MP4s, side-by-side stills,
   full G-C1..G-C11 metrics table, and launch buttons for both the isolated WebGL2 game
   preview and interactive `?viewer=roster` 3D action showcase.
"""
import argparse
import gzip
import html
import json
import re
import shutil
from pathlib import Path

CHUNK_SIZE = 1572864  # 1.5 MiB

STAGE_META = {
    "r1": {
        "title": "R1 评审台 · 全角色动作库 / 打击帧同步 / 3D 受击闪白与锚点校准",
        "badge": "PR-2 / Review Gate R1",
        "summary": "涵盖 O2（3D 受击闪白接通 + 减动效尊重）、O3（真实 3D 武器/口部/胸口锚点 + 桥面高程 + 精确等距偏航）、O4（PendingHitTimeline hit_u 打击帧同步 + 战术凝时冻结 + Q 即时打断）与 O5（全阵容专属骨骼动作库 + 狼王动态受击回弹）。",
        "active_gates": {
            "G_C2_3d_hit_flash",
            "G_C3_sockets_elev_yaw",
            "G_C4_hit_u_and_interrupt",
            "G_C5_role_anims_and_quad_hit",
        },
    },
    "r1_1": {
        "title": "R1.1 专项整改评审台 · 全员差异化动作语义 / SSOT 打击帧闭环 / 60Hz 足锁与狼王腾空扑杀",
        "badge": "PR-2 R1.1 / Review Gate R1.1",
        "summary": "严格落实 R1 评审意见与 CB-12 / AB-17 / TA-12 契约：① 消除 skills.json 双源时间并建立 AnimClipTiming 单一真相源（0 静默回落、全 46 技能 / 97 组角色状态语义映射）；② 补齐专属战斗待机与新动作（全库 61 支人形动作）并重构裴照单手孤傲突刺/360°旋斩/三连疾刺/双手星落、沈清禾半跪药阵、狼王伏地扑前摇 vs 昂首吼前摇及真正腾空飞扑；③ 全面根治全 9 名人形角色与 4 类四足妖兽灵兽的反物理骨骼动作（含顾长青 M2 与全部 61 支人形动作 60Hz CI 硬门禁：1-DOF 肘/膝生理铰链平面偏差 ≤12°、肩/髋轴向扭转与骨盆-脚向差受限、颈胸相对偏航/俯仰受限、平刺剑刃仰角 ≤20.9°、手腕总弯折 ≤26.8° / 屈伸 ≤23.0° / 尺桡偏 ≤19.5° / 扭转 ≤12.0°、全五指单关节弯折 ≤56.0° / 反折 0.0°、锁定脚掌贴地仰角 0.0°、掌心斜握兵器挂点对齐、肘腕椭圆柱躯干净空、人形/四足倒地及待机双向贴地不浮空不穿地、四足 4 掌双骨 IK 钉地与侧卧蜷缩倒地）；④ 3D 受击边光压顶 ≤0.60 杜绝惨白过曝 + 首领霸体微震 + 伤害数字躯干错列；⑤ 开放全阵容 1080p 0.25x 动作审查台（?viewer=roster）。注：G-C1 与 G-C6 计划于 PR-3 / R2 落地。",
        "active_gates": {
            "G_C2_3d_hit_flash",
            "G_C3_sockets_elev_yaw",
            "G_C4_hit_u_and_interrupt",
            "G_C4_plus_timing_ssot",
            "G_C5_role_anims_and_quad_hit",
            "G_C5_plus_fallbacks_and_traj",
            "G_C10_foot_lock_60hz",
            "G_C11_boss_windup_and_pounce",
        },
    },
    "r2": {
        "title": "R2 评审台 · 3D 水墨工笔技能特效 / 贴地法阵贴花 / 剑锋拖尾与残影池",
        "badge": "PR-3 / Review Gate R2",
        "summary": "涵盖 O6（3D 贴地法阵与预警贴花彻底压在角色脚底）、O7（统一 3D 宋明矿物青绿/丹砂/水墨粒子、剑光拖尾丝带、冲刺水墨残影对象池、零 2D/3D 重复叠加与动态技能补光）。",
        "active_gates": {
            "G_C1_ground_under_actors",
            "G_C2_3d_hit_flash",
            "G_C3_sockets_elev_yaw",
            "G_C4_hit_u_and_interrupt",
            "G_C4_plus_timing_ssot",
            "G_C5_role_anims_and_quad_hit",
            "G_C5_plus_fallbacks_and_traj",
            "G_C6_pool_dedup_gamut",
            "G_C10_foot_lock_60hz",
            "G_C11_boss_windup_and_pounce",
        },
    },
    "r3": {
        "title": "R3 终审台 · 全角色工笔铁线描质感融合与全量回归验收",
        "badge": "PR-4 / Review Gate R3 (Go/No-Go)",
        "summary": "涵盖 O1（离线工笔漫反射贴图融合、铁线描变宽轮廓与柔化明暗阶跃、3D 模式移除遮挡 2D 护盾圈）及全量 G-C1..G-C11 / 自然度 / M2 / E2E 终审。",
        "active_gates": {
            "G_C1_ground_under_actors",
            "G_C2_3d_hit_flash",
            "G_C3_sockets_elev_yaw",
            "G_C4_hit_u_and_interrupt",
            "G_C4_plus_timing_ssot",
            "G_C5_role_anims_and_quad_hit",
            "G_C5_plus_fallbacks_and_traj",
            "G_C6_pool_dedup_gamut",
            "G_C10_foot_lock_60hz",
            "G_C11_boss_windup_and_pounce",
        },
    },
}


def load_thresholds(repo_root: Path) -> dict:
    th_p = repo_root / "tools" / "qa_capture" / "combat_gate_thresholds.json"
    return json.loads(th_p.read_text(encoding="utf-8"))


def split_file(src: Path, chunks_dir: Path, name: str, mime: str, make_gz: bool) -> dict:
    data = src.read_bytes()
    total = len(data)
    parts = []
    idx = 0
    for off in range(0, total, CHUNK_SIZE):
        chunk = data[off : off + CHUNK_SIZE]
        rel = f"chunks/{name}.{idx:03d}.bin"
        out_bin = chunks_dir.parent / rel
        out_bin.write_bytes(chunk)
        gz_bytes = gzip.compress(chunk, compresslevel=9, mtime=0)
        gz_size = len(gz_bytes)
        if make_gz:
            (chunks_dir.parent / (rel + ".gz")).write_bytes(gz_bytes)
        parts.append({"url": rel, "size": len(chunk), "gz_size": gz_size})
        idx += 1
    return {"total_size": total, "mime": mime, "parts": parts}


def check_web_bundle_ceiling(web_dir: Path, project_dir: Path, thresholds: dict) -> tuple[float, float]:
    wasm_p = web_dir / "index.wasm"
    pck_p = web_dir / "index.pck"
    js_p = web_dir / "index.js"
    html_p = web_dir / "index.html"
    for req in (wasm_p, pck_p, js_p, html_p):
        if not req.is_file():
            raise RuntimeError(f"Missing Web export artifact: {req}")

    n_painted = 0
    painted_dir = project_dir / "data" / "painted_bg"
    if painted_dir.is_dir():
        for jpath in sorted(painted_dir.glob("*.json")):
            try:
                doc = json.loads(jpath.read_text(encoding="utf-8"))
            except Exception:
                continue
            if not isinstance(doc, dict) or not bool(doc.get("enabled", False)):
                continue
            bref = str(doc.get("backdrop", ""))
            if bref.startswith("res://") and (project_dir / bref[len("res://") :]).is_file():
                n_painted += 1

    bb = thresholds.get("bundle_budget", {})
    base_mib = float(bb.get("base_mib", 85.0))
    per_zone_mib = float(bb.get("per_painted_zone_mib", 6.0))
    limit_mib = base_mib + per_zone_mib * n_painted
    # TA-12 ③ unified measurement: index.pck + index.wasm
    total_bytes = wasm_p.stat().st_size + pck_p.stat().st_size
    total_mib = total_bytes / (1024.0 * 1024.0)
    if total_bytes >= int(limit_mib * 1024 * 1024):
        raise RuntimeError(
            f"Web bundle (index.pck + index.wasm) {total_mib:.2f} MiB exceeds {limit_mib:.2f} MiB ceiling (active painted zones={n_painted})!"
        )
    return total_mib, limit_mib


def make_isolated_preview_index(
    src_html: str,
    stage: str,
    short_sha: str,
    wasm_size: int,
    pck_size: int,
    total_chunks: int,
) -> str:
    out = src_html
    out = re.sub(
        r'"persistentPaths"\s*:\s*[^,\n}]+',
        '"persistentPaths": []',
        out,
    )
    if "/userfs" in out:
        raise RuntimeError("Isolation check failed: /userfs still present in preview index.html!")
    if '"persistentPaths": []' not in out:
        raise RuntimeError('Isolation check failed: "persistentPaths": [] not found in preview index.html!')

    out = re.sub(
        r'"fileSizes"\s*:\s*\{[^}]+\}',
        f'"fileSizes": {{"index.pck": {pck_size}, "index.wasm": {wasm_size}}}',
        out,
    )
    out = re.sub(r"totalChunks:\s*\d+", f"totalChunks: {total_chunks}", out)
    out = re.sub(r"\?b=[0-9a-fA-F]+", f"?b={short_sha}", out)

    stage_upper = stage.upper().replace("_", ".")
    out = out.replace(
        "<title>尘缘问道 · 第一章青岚境</title>",
        f"<title>尘缘问道 · 战斗与角色改造 {stage_upper} 隔离预览 ({short_sha})</title>",
    )
    out = out.replace(
        "第一卷 · 山雨欲来风满楼（青岚境 v0.9.2-slice）",
        f"战斗与角色动作/特效改造 · {stage_upper} 隔离预览（{short_sha} · 纯内存试玩，不写入正式存档）",
    )
    ribbon = (
        f'<a href="./combat-motion-review.html?b={short_sha}" '
        'style="position:fixed;top:6px;left:50%;transform:translateX(-50%);z-index:20;'
        'background:rgba(20,24,25,0.82);color:#d6b26e;border:1px solid #685638;border-radius:4px;'
        'padding:3px 10px;font-size:12px;text-decoration:none;backdrop-filter:blur(2px);">'
        f'[{stage_upper} 隔离预览 · 无本地存档写入] 返回对照评审台 ↗</a>'
    )
    out = out.replace("</body>", f"\n\t\t{ribbon}\n\t</body>", 1)
    return out


def _fmt_gate_rows(baseline: dict, current: dict, active_gates: set[str], th: dict) -> str:
    bg = baseline.get("gates", {})
    cg = current.get("gates", {})
    th_c1 = th.get("G_C1", {})
    th_c2 = th.get("G_C2", {})
    th_c3 = th.get("G_C3", {})
    th_c4 = th.get("G_C4", {})
    th_c4p = th.get("G_C4_plus", {})
    th_c5 = th.get("G_C5", {})
    th_c5p = th.get("G_C5_plus", {})
    th_c6 = th.get("G_C6", {})
    th_c10 = th.get("G_C10", {})
    th_c11 = th.get("G_C11", {})

    def badge(key: str) -> str:
        passed = bool(cg.get(key, {}).get("pass", False))
        if passed:
            return '<span class="badge pass">PASS</span>'
        if key not in active_gates:
            return '<span class="badge pending">待后续阶段</span>'
        return '<span class="badge fail">FAIL</span>'

    b1, c1 = bg.get("G_C1_ground_under_actors", {}), cg.get("G_C1_ground_under_actors", {})
    b2, c2 = bg.get("G_C2_3d_hit_flash", {}), cg.get("G_C2_3d_hit_flash", {})
    b3, c3 = bg.get("G_C3_sockets_elev_yaw", {}), cg.get("G_C3_sockets_elev_yaw", {})
    b4, c4 = bg.get("G_C4_hit_u_and_interrupt", {}), cg.get("G_C4_hit_u_and_interrupt", {})
    c4p = cg.get("G_C4_plus_timing_ssot", {})
    b5, c5 = bg.get("G_C5_role_anims_and_quad_hit", {}), cg.get("G_C5_role_anims_and_quad_hit", {})
    c5p = cg.get("G_C5_plus_fallbacks_and_traj", {})
    b6, c6 = bg.get("G_C6_pool_dedup_gamut", {}), cg.get("G_C6_pool_dedup_gamut", {})
    c10 = cg.get("G_C10_foot_lock_60hz", {})
    c11 = cg.get("G_C11_boss_windup_and_pounce", {})

    ls = c4p.get("live_sync", {})
    lmb_e = ls.get("gu_lmb_light", {}).get("err_ms", "—")
    clv_e = ls.get("gu_heavy_cleave", {}).get("err_ms", "—")
    flr_e = ls.get("pei_flurry_3hit", {}).get("max_err_ms", "—")
    pnc_e = ls.get("boss_pounce_post_cast", {}).get("err_ms", "—")

    trajs = c5p.get("cross_role_trajectories", {})
    traj_summary = ", ".join(
        f"{k}={v.get('effective_diff_m', 0):.2f}m"
        for k, v in sorted(trajs.items())
    ) or "—"

    rows = [
        (
            "G-C1",
            "3D 地面贴花压在角色脚底",
            f"3D贴花={b1.get('has_3d_ground_decals_root')}, 胸口2D覆盖={b1.get('torso_2d_overlay_diff_255', 0):.2f}/255",
            f"3D贴花={c1.get('has_3d_ground_decals_root')}, 胸口2D覆盖={c1.get('torso_2d_overlay_diff_255', 0):.2f}/255",
            f"3D贴花=true 且 覆盖 ≤ {th_c1.get('torso_2d_overlay_diff_max_255', 0.5)}/255（PR-3）",
            badge("G_C1_ground_under_actors"),
        ),
        (
            "G-C2",
            "3D 受击边光压顶 + 减动效尊重",
            f"顾={b2.get('gu_3d_hit_flash_peak', 0):.2f}, 首领={b2.get('boss_3d_hit_flash_peak', 0):.2f}",
            f"顾={c2.get('gu_3d_hit_flash_peak', 0):.2f}, 首领={c2.get('boss_3d_hit_flash_peak', 0):.2f}, 衰减={c2.get('gu_3d_hit_flash_decayed', 0):.2f}, 减动效={c2.get('boss_3d_hit_flash_reduced_motion', 0):.3f}",
            f"峰值 [{th_c2.get('hit_flash_peak_min', 0.45)}, {th_c2.get('hit_flash_peak_max', 0.60)}]，衰减 ≤ {th_c2.get('hit_flash_decayed_max', 0.05)}，减动效 ≤ {th_c2.get('hit_flash_reduced_motion_max', 0.001)}",
            badge("G_C2_3d_hit_flash"),
        ),
        (
            "G-C3",
            "去循环 3D 骨骼锚点 / 桥面剑尖高程 / 等距偏航",
            f"剑光高差={b3.get('slash_elev_err_m', 0):.3f}m, 助阵高差={b3.get('assist_elev_err_m', 0):.3f}m, 偏航={b3.get('slash_yaw_err_deg', 0):.2f}°, 狼口={b3.get('boss_mouth_err_px', 0):.1f}px",
            f"剑尖高差={c3.get('slash_elev_err_m', 0):.4f}m, 助阵高差={c3.get('assist_elev_err_m', 0):.4f}m, 偏航={c3.get('slash_yaw_err_deg', 0):.3f}°, 狼口独立骨骼差={c3.get('boss_mouth_err_px', 0):.1f}px (高于胸口 {c3.get('boss_mouth_above_chest_px', 0):.1f}px)",
            f"高差 ≤ {th_c3.get('elev_err_max_m', 0.05)}m, 偏航 ≤ {th_c3.get('yaw_err_max_deg', 2.0)}°, 狼口 ≤ {th_c3.get('boss_mouth_err_max_px', 14.0)}px 且高于胸口 ≥ {th_c3.get('boss_mouth_above_chest_min_px', 1.0)}px",
            badge("G_C3_sockets_elev_yaw"),
        ),
        (
            "G-C4",
            "contact_u 打击帧同步 / 凝时冻结 / Q即时打断",
            f"t0扣血={b4.get('damaged_at_t0')}, t0顿帧={b4.get('hitstop_at_t0', 0):.3f}s, 凝时冻结={b4.get('pause_froze_pending_hit')}, Q打断={b4.get('q_instant_interrupted')}",
            f"t0扣血={c4.get('damaged_at_t0')}, 命中={c4.get('hit_sec_observed', 0):.3f}s (SSOT {c4.get('hit_sec_expected', 0):.3f}s), 凝时冻结={c4.get('pause_froze_pending_hit')}, Q打断={c4.get('q_instant_interrupted')}",
            f"t0零扣血, LMB命中 [{th_c4.get('lmb_hit_min_sec', 0.10)}, {th_c4.get('lmb_hit_max_sec', 0.24)}]s, 凝时冻结=true, Q打断 ≤ {th_c4.get('interrupt_max_sec', 0.05)*1000:.0f}ms",
            badge("G_C4_hit_u_and_interrupt"),
        ),
        (
            "G-C4+",
            "全量 46 技能 SSOT 时序窗 + 实机多段/后摇同步",
            "R1 仅测 LMB + Q（存在 skills.json 双源时间）",
            f"核验技能={c4p.get('skills_audited', 0)}, 违规={len(c4p.get('ssot_violations', []))}; 实机误差: LMB={lmb_e}ms, 重劈={clv_e}ms, 裴三连={flr_e}ms, 狼扑后摇={pnc_e}ms",
            f"0 违规; 轻击误差 ≤ {th_c4p.get('light_sync_err_max_ms', 17.0):.0f}ms, 重/终结/多段/首领 ≤ {th_c4p.get('heavy_ult_sync_err_max_ms', 33.0):.0f}ms",
            badge("G_C4_plus_timing_ssot"),
        ),
        (
            "G-C5",
            "全角色差异化动作库 + 四足动态受击",
            f"角色差异化={b5.get('role_distinct_ok')}, 狼王受击摆角={b5.get('boss_quad_hit_steady_deg', 0):.2f}°",
            f"角色差异化={c5.get('role_distinct_ok')}, 狼王受击摆角={c5.get('boss_quad_hit_steady_deg', 0):.2f}°",
            f"角色库独立=true, 狼王受击摆角 ≥ {th_c5.get('quad_hit_steady_min_deg', 8.0):.1f}°",
            badge("G_C5_role_anims_and_quad_hit"),
        ),
        (
            "G-C5+",
            "零静默回落 + 跨角色 3D 动作轨迹差异",
            "R1 存在 humanoid_default 静默回落风险",
            f"fallback_count={c5p.get('fallback_count', -1)}; 轨迹均差: {traj_summary}",
            f"fallback_count ≤ {th_c5p.get('max_fallbacks', 0)}, 跨角色归一化轨迹均差 ≥ {th_c5p.get('cross_role_traj_mean_diff_min_m', 0.12)}m",
            badge("G_C5_plus_fallbacks_and_traj"),
        ),
        (
            "G-C10",
            "60Hz 实机足底锁定一致性（防滑步）",
            "R1 未检（存在固定 0.16s 滑步窗口）",
            f"实机最大锁足漂移={c10.get('max_locked_drift_mm', -1):.2f}mm（覆盖 6 支核心跨步动作）",
            f"锁足阶段世界 XZ 漂移 ≤ {th_c10.get('foot_lock_world_drift_max_mm', 5.0):.1f}mm",
            badge("G_C10_foot_lock_60hz"),
        ),
        (
            "G-C11",
            "狼王双前摇姿态区分 + 真正腾空飞扑",
            "R1 扑/吼共用 run 循环，根骨抬升仅 1.2cm",
            f"扑/吼前摇角差={c11.get('windup_pose_dist_deg', 0):.2f}°, 扑杀最高抬升={c11.get('pounce_max_lift_ratio', 0)*100:.1f}% hip_h, 使用run循环={c11.get('pounce_used_run_loop_base')}",
            f"前摇姿态角差 ≥ {th_c11.get('boss_windup_pose_dist_min_deg', 18.0):.1f}°, 腾空 ≥ {th_c11.get('boss_pounce_jump_min_hip_ratio', 0.35)*100:.0f}% hip_h 且禁用 run 循环",
            badge("G_C11_boss_windup_and_pounce"),
        ),
        (
            "G-C6",
            "冲刺残影池 / 2D去重 / 色域合规",
            f"池={b6.get('has_afterimage_pool')} (5x={b6.get('dash_5x_spawn_ms', 0):.1f}ms), 2D重复={b6.get('active_2d_duplicate_slashes', 0)}, 霓虹={b6.get('combat_peak_neon_pct', 0):.2f}%",
            f"池={c6.get('has_afterimage_pool')} (5x={c6.get('dash_5x_spawn_ms', 0):.1f}ms), 2D重复={c6.get('active_2d_duplicate_slashes', 0)}, 霓虹={c6.get('combat_peak_neon_pct', 0):.2f}%",
            f"池=true (≤{th_c6.get('dash_5x_spawn_max_ms', 10.0):.0f}ms), 2D重复=0, 霓虹 < {th_c6.get('neon_max_pct', 0.20):.2f}%（PR-3）",
            badge("G_C6_pool_dedup_gamut"),
        ),
    ]
    out = []
    for gid, name, btxt, ctxt, tgt, bdg in rows:
        out.append(
            f"<tr><td><code>{gid}</code></td><td><strong>{html.escape(name)}</strong></td>"
            f"<td>{html.escape(btxt)}</td><td>{html.escape(ctxt)}</td>"
            f"<td>{html.escape(tgt)}</td><td>{bdg}</td></tr>"
        )
    return "\n".join(out)


def build_review_html(
    stage: str,
    short_sha: str,
    full_sha: str,
    bundle_mib: float,
    limit_mib: float,
    baseline: dict,
    current: dict,
    thresholds: dict,
    studio_videos: list[tuple[str, str, str]],
    gameplay_videos: list[tuple[str, str, str]],
    available_kfs: list[tuple[str, str, str]],
    compare_pairs: list[tuple[str, str, str, str]],
) -> str:
    meta = STAGE_META[stage]
    stage_disp = stage.upper().replace("_", ".")
    rows_html = _fmt_gate_rows(baseline, current, meta["active_gates"], thresholds)
    role_clips = current.get("gates", {}).get("G_C5_role_anims_and_quad_hit", {}).get("role_clips", {})
    role_list_html = "".join(
        f"<li><code>{html.escape(k)}</code> → <code>{html.escape(str(v))}</code></li>"
        for k, v in sorted(role_clips.items())
    )

    def _render_vids(vlist: list[tuple[str, str, str]]) -> str:
        parts = []
        for fname, title, desc in vlist:
            parts.append(
                f"""
    <div class="card">
      <video controls loop muted playsinline preload="metadata" src="review-media/{fname}?b={short_sha}"></video>
      <div class="cap"><strong>{html.escape(title)}</strong>{html.escape(desc)}</div>
    </div>"""
            )
        return "".join(parts)

    studio_html = _render_vids(studio_videos)
    gameplay_html = _render_vids(gameplay_videos)

    compare_html = ""
    for title, desc, b_img, c_img in compare_pairs:
        compare_html += f"""
  <div class="cmp-block">
    <h3>{html.escape(title)}</h3>
    <p class="note">{html.escape(desc)}</p>
    <div class="cmp-grid">
      <div class="card">
        <a href="review-media/{b_img}?b={short_sha}" target="_blank" rel="noopener"><img src="review-media/{b_img}?b={short_sha}" alt="Baseline"></a>
        <div class="cap"><strong>改造前基线（Baseline @ main）</strong></div>
      </div>
      <div class="card">
        <a href="review-media/{c_img}?b={short_sha}" target="_blank" rel="noopener"><img src="review-media/{c_img}?b={short_sha}" alt="Current Stage"></a>
        <div class="cap"><strong>当前阶段实机（{stage_disp} @ {short_sha}）</strong></div>
      </div>
    </div>
  </div>"""

    kf_html = ""
    for fname, title, desc in available_kfs:
        kf_html += f"""
    <div class="card">
      <a href="review-media/{fname}?b={short_sha}" target="_blank" rel="noopener"><img src="review-media/{fname}?b={short_sha}" alt="{html.escape(title)}"></a>
      <div class="cap"><strong>{html.escape(title)}</strong>{html.escape(desc)}</div>
    </div>"""

    c10_drift = current.get("gates", {}).get("G_C10_foot_lock_60hz", {}).get("max_locked_drift_mm", 0.0)
    c11_lift = current.get("gates", {}).get("G_C11_boss_windup_and_pounce", {}).get("pounce_max_lift_ratio", 0.0) * 100.0
    c11_wu = current.get("gates", {}).get("G_C11_boss_windup_and_pounce", {}).get("windup_pose_dist_deg", 0.0)

    return f"""<!DOCTYPE html>
<html lang="zh-CN" data-build-tag="{short_sha}" data-stage="{stage}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>《尘缘问道》{html.escape(meta['title'])} ({short_sha})</title>
<style>
  :root {{
    --bg: #111415; --card: #191e20; --card-alt: #15191b; --border: #685638;
    --gold: #d6b26e; --jade: #82cbb2; --crimson: #d97062; --txt: #e8e2d5; --sub: #a8b5b0;
  }}
  * {{ box-sizing: border-box; }}
  body {{
    margin: 0; padding: 24px 20px 72px; background: var(--bg); color: var(--txt);
    font-family: "Noto Serif SC", "Source Han Serif SC", "PingFang SC", "Microsoft YaHei", serif; line-height: 1.6;
  }}
  .wrap {{ max-width: 1620px; margin: 0 auto; }}
  .hero {{
    background: linear-gradient(135deg, #1d2325 0%, #141819 100%);
    border: 1px solid var(--border); border-radius: 8px; padding: 22px 26px; margin-bottom: 22px;
    display: flex; flex-wrap: wrap; justify-content: space-between; align-items: center; gap: 16px;
  }}
  .hero h1 {{ margin: 0 0 6px; font-size: 23px; color: var(--gold); }}
  .hero p {{ margin: 0; font-size: 14px; color: var(--sub); max-width: 980px; }}
  .pill {{
    display: inline-block; padding: 2px 9px; border-radius: 999px; font-size: 12px;
    border: 1px solid var(--jade); color: var(--jade); margin-right: 8px; vertical-align: middle;
  }}
  .pill-safe {{ border-color: var(--gold); color: var(--gold); }}
  .btns {{ display: flex; gap: 10px; flex-wrap: wrap; }}
  .btn {{
    display: inline-block; padding: 10px 18px; border-radius: 6px; text-decoration: none;
    font-weight: bold; font-size: 14.5px; border: 1px solid var(--gold);
  }}
  .btn-primary {{ background: #295f4f; color: #fff9ee; }}
  .btn-amber {{ background: #5a411f; color: #fff6e0; }}
  .btn-sec {{ background: #232829; color: var(--gold); }}
  h2 {{ font-size: 19px; color: var(--gold); border-left: 4px solid var(--jade); padding-left: 12px; margin: 28px 0 14px; }}
  h3 {{ font-size: 16px; color: var(--jade); margin: 18px 0 6px; }}
  .kpi-grid {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 12px; margin-bottom: 20px; }}
  .kpi {{ background: var(--card); border: 1px solid #323c3a; border-radius: 6px; padding: 12px 15px; }}
  .kpi .k-lbl {{ font-size: 12px; color: var(--sub); }}
  .kpi .k-val {{ font-size: 18px; font-weight: bold; color: var(--jade); margin: 3px 0; }}
  .kpi .k-sub {{ font-size: 12px; color: #8c9a95; }}
  table {{ width: 100%; border-collapse: collapse; background: var(--card); border: 1px solid #35403e; border-radius: 6px; overflow: hidden; font-size: 13.5px; }}
  th, td {{ padding: 10px 12px; border-bottom: 1px solid #2b3332; text-align: left; vertical-align: top; }}
  th {{ background: #151a1c; color: var(--gold); }}
  .badge {{ display: inline-block; padding: 2px 8px; border-radius: 4px; font-size: 12px; font-weight: bold; }}
  .badge.pass {{ background: #224d3e; color: #b7f5dc; border: 1px solid #4ca183; }}
  .badge.pending {{ background: #3b3322; color: #edd19b; border: 1px solid #8a7342; }}
  .badge.fail {{ background: #5a2320; color: #ffd0c9; border: 1px solid #c95d52; }}
  .vid-grid, .cmp-grid, .kf-grid {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(500px, 1fr)); gap: 16px; }}
  .kf-grid {{ grid-template-columns: repeat(auto-fit, minmax(400px, 1fr)); }}
  .card {{ background: var(--card); border: 1px solid #35403e; border-radius: 8px; overflow: hidden; }}
  .card img, .card video {{ width: 100%; display: block; background: #141819; }}
  .card .cap {{ padding: 11px 14px; font-size: 13.5px; color: var(--txt); border-top: 1px solid #2b3332; }}
  .card .cap strong {{ color: var(--jade); display: block; margin-bottom: 3px; font-size: 14.5px; }}
  .cmp-block {{ margin-bottom: 22px; background: var(--card-alt); border: 1px solid #2d3635; border-radius: 8px; padding: 14px 16px; }}
  .note {{ font-size: 13.5px; color: var(--sub); margin: 4px 0 12px; }}
  ul.role-list {{ columns: 2; gap: 24px; background: var(--card); border: 1px solid #35403e; border-radius: 6px; padding: 14px 28px; font-size: 13.5px; }}
  code {{ background: #232a2c; padding: 2px 6px; border-radius: 4px; color: #d8e6e0; font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 12px; }}
</style>
</head>
<body>
<div class="wrap">
  <div class="hero">
    <div>
      <div>
        <span class="pill">{html.escape(meta['badge'])}</span>
        <span class="pill pill-safe">物理存档隔离 · persistentPaths: []</span>
        <span class="pill">统一阈值源 · combat_gate_thresholds.json</span>
      </div>
      <h1>《尘缘问道》{html.escape(meta['title'])}</h1>
      <p>构建标记：<code>{short_sha}</code>（提交 <code>{full_sha[:12]}</code>）。{html.escape(meta['summary'])}</p>
    </div>
    <div class="btns">
      <a class="btn btn-primary" href="./index.html?b={short_sha}" target="_blank" rel="noopener">▶ 启动独立隔离 WebGL2 试玩预览 ↗</a>
      <a class="btn btn-amber" href="./index.html?viewer=roster&b={short_sha}" target="_blank" rel="noopener">✦ 打开全阵容 3D 动作审查台 (?viewer=roster) ↗</a>
      <a class="btn btn-sec" href="../index.html" target="_blank" rel="noopener">对照正式线版本 (main) ↗</a>
    </div>
  </div>

  <div class="kpi-grid">
    <div class="kpi"><div class="k-lbl">当前阶段门禁状态</div><div class="k-val">{'ALL PASS' if current.get('phase_pass') else 'CHECK'}</div><div class="k-sub">phase_filter = {html.escape(str(current.get('phase_filter', stage)))}</div></div>
    <div class="kpi"><div class="k-lbl">Web 包体 (pck + wasm)</div><div class="k-val">{bundle_mib:.2f} MiB</div><div class="k-sub">统一红线上限 {limit_mib:.2f} MiB（余量 {limit_mib - bundle_mib:.2f} MiB）</div></div>
    <div class="kpi"><div class="k-lbl">60Hz 实机锁足漂移 (G-C10)</div><div class="k-val">{c10_drift:.2f} mm</div><div class="k-sub">红线 ≤ {thresholds.get('G_C10', {}).get('foot_lock_world_drift_max_mm', 5.0):.1f} mm（0 静默回落）</div></div>
    <div class="kpi"><div class="k-lbl">狼王前摇区分 / 腾空 (G-C11)</div><div class="k-val">{c11_wu:.1f}° / +{c11_lift:.0f}%</div><div class="k-sub">前摇 ≥ {thresholds.get('G_C11', {}).get('boss_windup_pose_dist_min_deg', 18.0):.0f}°，腾空 ≥ {thresholds.get('G_C11', {}).get('boss_pounce_jump_min_hip_ratio', 0.35)*100:.0f}% hip_h</div></div>
  </div>

  <h2>一、定量门禁对比表（G-C1 ~ G-C11 · 阈值单源读取自 combat_gate_thresholds.json）</h2>
  <table>
    <thead>
      <tr><th>门禁</th><th>检验项</th><th>改造前基线 (main)</th><th>当前阶段 ({stage_disp})</th><th>契约红线</th><th>结论</th></tr>
    </thead>
    <tbody>
      {rows_html}
    </tbody>
  </table>

  <h3>全角色差异化骨骼动作路由实测（G-C5 · 14 项代表招式）</h3>
  <ul class="role-list">{role_list_html}</ul>

  <h2>二、全阵容逐招 1080p 0.25× 慢动作展示台（含 contact_u 打击帧与足锁状态条）</h2>
  <p class="note">以下视频在中性灰棚下以 1920×1080、0.25× 逐帧采集，底部实时标出 SSOT <code>contact_u</code> 菱形标记与左右足锁定状态（绿=LOCKED / 橙=STEP），可直接校验发力、脚跟离地、重心转移与裴照单手孤傲体态。</p>
  <div class="vid-grid">
    {studio_html}
  </div>

  <h2>三、实机 1080p 战斗演练与首领战回放（1× 原速 &amp; 0.5× 慢动作）</h2>
  <div class="vid-grid">
    {gameplay_html}
  </div>

  <h2>四、改造前 vs 当前阶段同机位关键帧对照</h2>
  {compare_html}

  <h2>五、1080p 关键帧逐项检视图谱（灰棚侧视体态 + 实机木人桩与首领战）</h2>
  <div class="kf-grid">
    {kf_html}
  </div>
</div>
</body>
</html>
"""


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--stage", required=True, choices=["r1", "r1_1", "r2", "r3"])
    ap.add_argument("--gh-worktree", required=True)
    ap.add_argument("--subdir", required=True)
    ap.add_argument("--web-dir", required=True)
    ap.add_argument("--baseline-json", required=True)
    ap.add_argument("--stage-json", required=True)
    ap.add_argument("--baseline-stills", required=True)
    ap.add_argument("--stage-stills", required=True)
    ap.add_argument("--media-dir", required=True)
    ap.add_argument("--short-sha", required=True)
    ap.add_argument("--full-sha", required=True)
    args = ap.parse_args()

    repo_root = Path(__file__).resolve().parents[2]
    project_dir = repo_root / "project"
    thresholds = load_thresholds(repo_root)
    gh_dir = Path(args.gh_worktree)
    web_dir = Path(args.web_dir)
    out_dir = gh_dir / args.subdir

    if out_dir.resolve() == gh_dir.resolve() or not args.subdir.strip("/"):
        raise RuntimeError("Refusing to write preview into gh-pages root directory!")

    bundle_mib, limit_mib = check_web_bundle_ceiling(web_dir, project_dir, thresholds)

    if out_dir.exists():
        shutil.rmtree(out_dir)
    chunks_dir = out_dir / "chunks"
    media_out = out_dir / "review-media"
    chunks_dir.mkdir(parents=True, exist_ok=True)
    media_out.mkdir(parents=True, exist_ok=True)

    # 1. Stage chunked Web bundle inside isolated subdir
    wasm_entry = split_file(web_dir / "index.wasm", chunks_dir, "index.wasm", "application/wasm", make_gz=True)
    pck_entry = split_file(web_dir / "index.pck", chunks_dir, "index.pck", "application/octet-stream", make_gz=False)
    wasm_entry["build_tag"] = args.short_sha
    pck_entry["build_tag"] = args.short_sha
    manifest = {"index.wasm": wasm_entry, "index.pck": pck_entry}
    (out_dir / "chunk_manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
    (out_dir / "build_meta.json").write_text(
        json.dumps(
            {
                "stage": args.stage,
                "build_tag": args.short_sha,
                "commit_sha": args.full_sha,
                "save_isolation": "persistentPaths=[]",
                "bundle_measurement": "index.pck + index.wasm",
                "bundle_mib": round(bundle_mib, 2),
                "limit_mib": round(limit_mib, 2),
            },
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )

    for aux in ["index.js", "index.icon.png", "index.apple-touch-icon.png", "index.audio.worklet.js"]:
        sp = web_dir / aux
        if sp.is_file():
            shutil.copy2(sp, out_dir / aux)

    total_chunks = len(wasm_entry["parts"]) + len(pck_entry["parts"])
    iso_html = make_isolated_preview_index(
        (web_dir / "index.html").read_text(encoding="utf-8"),
        args.stage,
        args.short_sha,
        wasm_entry["total_size"],
        pck_entry["total_size"],
        total_chunks,
    )
    (out_dir / "index.html").write_text(iso_html, encoding="utf-8")

    # 2. Copy videos & stills into review-media/
    media_src = Path(args.media_dir)
    studio_specs = [
        ("showcase_gu_r1_1.mp4", "① 顾长青 · 0.25× 逐招展示（1080p）", "锁喉瞬封(Q) / 青冥剑气 / 回锋御守 / 踏步突刺(侧视90°) / 拍匣万剑落（三段式拍匣→擎指→下压）。"),
        ("showcase_shen_r1_1.mp4", "② 沈清禾 · 0.25× 逐招展示（1080p）", "医修战斗待机 / 金针瞬封(Q) / 点穴渡气 / 半跪种药阵(侧视90°清晰膝脚贴地) / 莲华法印。"),
        ("showcase_pei_r1_1.mp4", "③ 裴照 · 0.25× 逐招展示（1080p）", "单手孤傲待机 / 单手孤傲前刺(左手负后，侧视90°) / 360°旋斩 / 三连疾刺(3个contact_u刻度) / 指剑挑衅 / 双手星落斩。"),
        ("showcase_boss_enemies_r1_1.mp4", "④ 雾隐狼王 & 三大敌怪 · 0.25× 展示（1080p）", "狼王伏地扑前摇 vs 腾空飞扑(+44% hip_h 零run循环) vs 昂首吼前摇 / 木石傀儡沉重蓄力(0.84x) / 散修伏击瞬劈 / 毒巫瘴弹。"),
    ]
    studio_videos = []
    for fname, title, desc in studio_specs:
        src = media_src / fname
        if src.is_file():
            shutil.copy2(src, media_out / fname)
            studio_videos.append((fname, title, desc))

    gameplay_specs = [
        ("dummy_combo_1x.mp4", "⑤ 听雨镇演武木人桩 · 1× 原速（1080p）", "清晰居框无顶部挤压、仅击中木桩显名牌、明显弹性受击回晃 + 顾长青三连/烈焰/拍匣终结。"),
        ("dummy_combo_05x.mp4", "⑥ 听雨镇演武木人桩 · 0.5× 慢动作（1080p）", "半速校验 60Hz 足底锁地防滑、contact_u 命中帧与木桩弹性受击摆动。"),
        ("boss_combat_1x.mp4", "⑦ 苍木古窟首领祭坛 · 1× 原速（1080p）", "全队协同：顾重劈触发边光受击(无惨白过曝)与躯干错列伤害数字、沈半跪药阵、裴三连疾刺、Q 瞬断吼前摇、狼王伏地蓄扑→腾空飞扑。"),
        ("boss_combat_05x.mp4", "⑧ 苍木古窟首领祭坛 · 0.5× 慢动作（1080p）", "半速检视狼王边光压顶色温、霸体受击微震不打断读条、读条结束持续预警至腾空扑落帧。"),
    ]
    gameplay_videos = []
    for fname, title, desc in gameplay_specs:
        src = media_src / fname
        if src.is_file():
            shutil.copy2(src, media_out / fname)
            gameplay_videos.append((fname, title, desc))

    kf_specs = [
        ("kf_s1_pei_thrust_profile.png", "Studio-01 · 裴照单手孤傲前刺（侧视 90°）", "单手直刺探身、左手稳负身后、后足跟自然离地蹬伸，与顾长青双手剑诀体态截然不同。"),
        ("kf_s2_shen_kneel_profile.png", "Studio-02 · 沈清禾半跪种药阵（侧视 90°）", "清晰单膝跪地贴地种阵，膝足均受 120Hz 地面限位守护，零穿模零浮空。"),
        ("kf_s3_wolf_pounce_apex.png", "Studio-03 · 雾隐狼王腾空飞扑最高点（侧视 90°）", "根骨实测抬升 ≥ +35% 臀高、后肢蹬离、前爪前探，彻底告别原地跑步循环。"),
        ("kf_s4_wolf_windup_roar.png", "Studio-04 · 雾隐狼王昂首蓄啸前摇（侧视 90°）", "弓背抬首吸气，与伏地蓄扑形成清晰可辨的剪影角差（G-C11 ≥ 18°）。"),
        ("kf_01_dummy_lmb_hit.png", "Game-01 · 木人桩受击回晃与单一清晰名牌", "居中 1080p 构图、消除相邻桩名牌重叠、弹性受击倾斜幅度清晰可读。"),
        ("kf_02_dummy_gu_skills.png", "Game-02 · 顾长青拍匣万剑落终结技", "拍匣→御剑→下压完整节奏与 3D 剑尖锚点同步。"),
        ("kf_03_boss_hit_recoil.png", "Game-03 · 狼王边光受击压顶 + 躯干错列伤害数字", "Fresnel 边光压顶 ≤0.60 保留毛发暗部层次，彻底消除 R1 惨白过曝，伤害数字错列不遮脸。"),
        ("kf_04_shen_lotus_healer.png", "Game-04 · 沈清禾实机半跪药阵施法", "战斗内独立医修动作树与草木灵气协同。"),
        ("kf_05_pei_flurry_and_q.png", "Game-05 · 裴照三连疾刺多段命中", "三段 contact_events 分段跳字，尾击独占顿帧与母印。"),
        ("kf_06_boss_pounce_leap.png", "Game-06 · 首领读条后飞扑实战", "暗红读条结束后预警保持至腾空扑落帧结算，零早判零瞬移。"),
    ]
    available_kfs = []
    for fname, title, desc in kf_specs:
        src = media_src / fname
        if src.is_file():
            shutil.copy2(src, media_out / fname)
            available_kfs.append((fname, title, desc))

    b_stills = Path(args.baseline_stills)
    c_stills = Path(args.stage_stills)
    compare_specs = [
        ("对照 A · 苍木古窟首领祭坛高光瞬间", "观察首领 3D 边光受击（告别惨白过曝）、狼王前摇与各角色独立战斗体态。", "cangmu_boss_combat_peak.png"),
        ("对照 B · 听雨镇演武木人桩挥剑瞬间", "观察顾长青持剑动作、真实武器剑尖高程对齐与精确等距偏航。", "dummy_combo_impact.png"),
        ("对照 C · 地面法阵/预警叠层对照（PR-3 重点攻关项）", "持续追踪 G-C1（当前 R1.1 仍保留旧 2D 预警圈，PR-3 / R2 将切换为 3D 贴地贴花彻底压在角色脚底）。", "ground_telegraph_on_hero.png"),
    ]
    compare_pairs = []
    for title, desc, fname in compare_specs:
        bp = b_stills / fname
        cp = c_stills / fname
        if bp.is_file() and cp.is_file():
            b_dst = f"baseline_{fname}"
            c_dst = f"{args.stage}_{fname}"
            shutil.copy2(bp, media_out / b_dst)
            shutil.copy2(cp, media_out / c_dst)
            compare_pairs.append((title, desc, b_dst, c_dst))

    baseline_doc = json.loads(Path(args.baseline_json).read_text(encoding="utf-8"))
    stage_doc = json.loads(Path(args.stage_json).read_text(encoding="utf-8"))
    review_html = build_review_html(
        args.stage,
        args.short_sha,
        args.full_sha,
        bundle_mib,
        limit_mib,
        baseline_doc,
        stage_doc,
        thresholds,
        studio_videos,
        gameplay_videos,
        available_kfs,
        compare_pairs,
    )
    (out_dir / "combat-motion-review.html").write_text(review_html, encoding="utf-8")

    print(
        f"STAGED_COMBAT_OVERHAUL_PREVIEW dir={out_dir} stage={args.stage} "
        f"bundle_mib={bundle_mib:.2f}/{limit_mib:.2f} chunks={total_chunks} "
        f"studio_videos={len(studio_videos)} gameplay_videos={len(gameplay_videos)} "
        f"kfs={len(available_kfs)} persistentPaths=[]"
    )


if __name__ == "__main__":
    main()
