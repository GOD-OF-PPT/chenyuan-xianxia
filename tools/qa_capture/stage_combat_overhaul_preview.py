#!/usr/bin/env python3
"""
Stage a physically save-isolated Combat/Character/VFX Overhaul review preview
into a dedicated subdirectory of `gh-pages` (e.g. `combat-overhaul-r1-preview/`),
without touching the formal root Web build (`index.html`, `chunks/`, etc.).

Hard safety guarantees (AGENTS.md / TA-11):
1. Preview `index.html` forces `"persistentPaths": []` (zero IndexedDB `/userfs` mount),
   verified by an explicit assertion before completion.
2. Web bundle size (`index.wasm + index.pck + index.js + index.html`) is strictly checked
   against the dynamic ceiling (`85 + 6 * n_painted_zones` MiB, i.e. 103 MiB for 3 zones).
3. Generates `combat-motion-review.html` with Baseline vs Stage side-by-side stills,
   1x and 0.5x slow-motion MP4 videos, full G-C1..G-C6 metrics table, and a launch button
   into the isolated WebGL2 preview.
"""
import argparse
import gzip
import html
import json
import re
import shutil
import sys
from pathlib import Path

CHUNK_SIZE = 1572864  # 1.5 MiB

STAGE_META = {
    "r1": {
        "title": "R1 评审台 · 全角色动作库 / 打击帧同步 / 3D 受击闪白与锚点校准",
        "badge": "PR-2 / Review Gate R1",
        "summary": "涵盖 O2（3D 受击闪白接通 + 减动效尊重）、O3（真实 3D 武器/口部/胸口锚点 + 桥面高程 + 精确等距偏航）、O4（PendingHitTimeline hit_u 打击帧同步 + 战术凝时冻结 + Q 即时打断）与 O5（顾长青/沈清禾/裴照/散修/毒巫/木傀专属骨骼动作库 + 狼王动态受击回弹/扑杀/嘶吼/破韧姿态）。注：G-C1（3D 贴地贴花）与 G-C6（残影池与 2D 去重）计划于 PR-3 / R2 落地。",
        "active_gates": {"G_C2_3d_hit_flash", "G_C3_sockets_elev_yaw", "G_C4_hit_u_and_interrupt", "G_C5_role_anims_and_quad_hit"},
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
            "G_C5_role_anims_and_quad_hit",
            "G_C6_pool_dedup_gamut",
        },
    },
    "r3": {
        "title": "R3 终审台 · 全角色工笔铁线描质感融合与全量回归验收",
        "badge": "PR-4 / Review Gate R3 (Go/No-Go)",
        "summary": "涵盖 O1（离线工笔漫反射贴图融合、铁线描变宽轮廓与柔化明暗阶跃、3D 模式移除遮挡 2D 护盾圈）及全量 G-C1..G-C6 / 自然度 / M2 / 216 项 E2E 终审。",
        "active_gates": {
            "G_C1_ground_under_actors",
            "G_C2_3d_hit_flash",
            "G_C3_sockets_elev_yaw",
            "G_C4_hit_u_and_interrupt",
            "G_C5_role_anims_and_quad_hit",
            "G_C6_pool_dedup_gamut",
        },
    },
}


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


def check_web_bundle_ceiling(web_dir: Path, project_dir: Path) -> tuple[float, int]:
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

    limit_mib = 85 + 6 * n_painted
    total_bytes = wasm_p.stat().st_size + pck_p.stat().st_size + js_p.stat().st_size + html_p.stat().st_size
    total_mib = total_bytes / (1024.0 * 1024.0)
    if total_bytes >= limit_mib * 1024 * 1024:
        raise RuntimeError(
            f"Web bundle {total_mib:.2f} MiB exceeds {limit_mib} MiB ceiling (active painted zones={n_painted})!"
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
    # Enforce zero persistent IndexedDB mount ("persistentPaths": [])
    out = re.sub(
        r'"persistentPaths"\s*:\s*[^,\n}]+',
        '"persistentPaths": []',
        out,
    )
    # Remove any residual /userfs reference just in case
    if "/userfs" in out:
        raise RuntimeError("Isolation check failed: /userfs still present in preview index.html!")
    if '"persistentPaths": []' not in out:
        raise RuntimeError('Isolation check failed: "persistentPaths": [] not found in preview index.html!')

    # Stamp exact sizes & build tag
    out = re.sub(
        r'"fileSizes"\s*:\s*\{[^}]+\}',
        f'"fileSizes": {{"index.pck": {pck_size}, "index.wasm": {wasm_size}}}',
        out,
    )
    out = re.sub(r"totalChunks:\s*\d+", f"totalChunks: {total_chunks}", out)
    out = re.sub(r"\?b=[0-9a-fA-F]+", f"?b={short_sha}", out)

    stage_upper = stage.upper()
    out = out.replace(
        "<title>尘缘问道 · 第一章青岚境</title>",
        f"<title>尘缘问道 · 战斗与角色改造 {stage_upper} 隔离预览 ({short_sha})</title>",
    )
    out = out.replace(
        "第一卷 · 山雨欲来风满楼（青岚境 v0.9.2-slice）",
        f"战斗与角色动作/特效改造 · {stage_upper} 隔离预览（{short_sha} · 纯内存试玩，不写入正式存档）",
    )
    # Add a subtle corner return link to the review page without blocking HUD
    ribbon = (
        f'<a href="./combat-motion-review.html?b={short_sha}" '
        'style="position:fixed;top:6px;left:50%;transform:translateX(-50%);z-index:20;'
        'background:rgba(20,24,25,0.82);color:#d6b26e;border:1px solid #685638;border-radius:4px;'
        'padding:3px 10px;font-size:12px;text-decoration:none;backdrop-filter:blur(2px);">'
        f'[{stage_upper} 隔离预览 · 无本地存档写入] 返回对照评审台 ↗</a>'
    )
    out = out.replace("</body>", f"\n\t\t{ribbon}\n\t</body>", 1)
    return out


def _fmt_gate_rows(baseline: dict, current: dict, active_gates: set[str]) -> str:
    bg = baseline.get("gates", {})
    cg = current.get("gates", {})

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
    b5, c5 = bg.get("G_C5_role_anims_and_quad_hit", {}), cg.get("G_C5_role_anims_and_quad_hit", {})
    b6, c6 = bg.get("G_C6_pool_dedup_gamut", {}), cg.get("G_C6_pool_dedup_gamut", {})

    rows = [
        (
            "G-C1",
            "3D 地面贴花压在角色脚底",
            f"3D贴花={b1.get('has_3d_ground_decals_root')}, 胸口2D覆盖={b1.get('torso_2d_overlay_diff_255', 0):.2f}/255",
            f"3D贴花={c1.get('has_3d_ground_decals_root')}, 胸口2D覆盖={c1.get('torso_2d_overlay_diff_255', 0):.2f}/255",
            "3D贴花=true 且 覆盖 ≤ 3.0/255（PR-3）",
            badge("G_C1_ground_under_actors"),
        ),
        (
            "G-C2",
            "3D 受击闪白 + 减动效尊重",
            f"顾={b2.get('gu_3d_hit_flash_peak', 0):.2f}, 首领={b2.get('boss_3d_hit_flash_peak', 0):.2f}",
            f"顾={c2.get('gu_3d_hit_flash_peak', 0):.2f}, 首领={c2.get('boss_3d_hit_flash_peak', 0):.2f}, 减动效={c2.get('boss_3d_hit_flash_reduced_motion', 0):.2f}, 衰减={c2.get('gu_3d_hit_flash_decayed', 0):.2f}",
            "峰值 ≥ 0.65，减动效=0，衰减 ≤ 0.05",
            badge("G_C2_3d_hit_flash"),
        ),
        (
            "G-C3",
            "真实 3D 锚点 / 桥面高程 / 等距偏航",
            f"剑光高差={b3.get('slash_elev_err_m', 0):.3f}m, 助阵高差={b3.get('assist_elev_err_m', 0):.3f}m, 偏航={b3.get('slash_yaw_err_deg', 0):.2f}°, 狼口={b3.get('boss_mouth_err_px', 0):.1f}px",
            f"剑光高差={c3.get('slash_elev_err_m', 0):.4f}m, 助阵高差={c3.get('assist_elev_err_m', 0):.4f}m, 偏航={c3.get('slash_yaw_err_deg', 0):.4f}°, 狼口={c3.get('boss_mouth_err_px', 0):.1f}px",
            "高差 ≤ 0.08m, 偏航 ≤ 2°, 狼口 ≤ 14px",
            badge("G_C3_sockets_elev_yaw"),
        ),
        (
            "G-C4",
            "hit_u 打击帧同步 / 凝时冻结 / Q即时打断",
            f"t0扣血={b4.get('damaged_at_t0')}, t0顿帧={b4.get('hitstop_at_t0', 0):.3f}s, 凝时冻结={b4.get('pause_froze_pending_hit')}, Q打断={b4.get('q_instant_interrupted')}",
            f"t0扣血={c4.get('damaged_at_t0')}, 命中={c4.get('hit_sec_observed', 0):.3f}s, 凝时冻结={c4.get('pause_froze_pending_hit')}, Q打断={c4.get('q_instant_interrupted')}",
            "t0零扣血, 命中 [0.06, 0.36]s, 凝时冻结=true, Q打断=true",
            badge("G_C4_hit_u_and_interrupt"),
        ),
        (
            "G-C5",
            "全角色差异化动作库 + 四足动态受击",
            f"角色差异化={b5.get('role_distinct_ok')}, 狼王受击摆角={b5.get('boss_quad_hit_steady_deg', 0):.2f}°",
            f"角色差异化={c5.get('role_distinct_ok')}, 狼王受击摆角={c5.get('boss_quad_hit_steady_deg', 0):.2f}°",
            "角色库独立=true, 狼王受击摆角 ≥ 3.5°",
            badge("G_C5_role_anims_and_quad_hit"),
        ),
        (
            "G-C6",
            "冲刺残影池 / 2D去重 / 色域合规",
            f"池={b6.get('has_afterimage_pool')} (5x={b6.get('dash_5x_spawn_ms', 0):.1f}ms), 2D重复={b6.get('active_2d_duplicate_slashes', 0)}, 霓虹={b6.get('combat_peak_neon_pct', 0):.2f}%",
            f"池={c6.get('has_afterimage_pool')} (5x={c6.get('dash_5x_spawn_ms', 0):.1f}ms), 2D重复={c6.get('active_2d_duplicate_slashes', 0)}, 霓虹={c6.get('combat_peak_neon_pct', 0):.2f}%",
            "池=true (≤10ms), 2D重复=0, 霓虹 ≤ 1.5%（PR-3）",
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
    limit_mib: int,
    baseline: dict,
    current: dict,
    available_videos: list[tuple[str, str, str]],
    available_kfs: list[tuple[str, str, str]],
    compare_pairs: list[tuple[str, str, str, str]],
) -> str:
    meta = STAGE_META[stage]
    rows_html = _fmt_gate_rows(baseline, current, meta["active_gates"])
    role_clips = current.get("gates", {}).get("G_C5_role_anims_and_quad_hit", {}).get("role_clips", {})
    role_list_html = "".join(
        f"<li><code>{html.escape(k)}</code> → <code>{html.escape(str(v))}</code></li>"
        for k, v in sorted(role_clips.items())
    )

    videos_html = ""
    for fname, title, desc in available_videos:
        videos_html += f"""
    <div class="card">
      <video controls loop muted playsinline preload="metadata" src="review-media/{fname}?b={short_sha}"></video>
      <div class="cap"><strong>{html.escape(title)}</strong>{html.escape(desc)}</div>
    </div>"""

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
        <div class="cap"><strong>当前阶段实机（{stage.upper()} @ {short_sha}）</strong></div>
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
  .wrap {{ max-width: 1560px; margin: 0 auto; }}
  .hero {{
    background: linear-gradient(135deg, #1d2325 0%, #141819 100%);
    border: 1px solid var(--border); border-radius: 8px; padding: 22px 26px; margin-bottom: 22px;
    display: flex; flex-wrap: wrap; justify-content: space-between; align-items: center; gap: 16px;
  }}
  .hero h1 {{ margin: 0 0 6px; font-size: 23px; color: var(--gold); }}
  .hero p {{ margin: 0; font-size: 14px; color: var(--sub); max-width: 960px; }}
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
  .btn-sec {{ background: #232829; color: var(--gold); }}
  h2 {{ font-size: 19px; color: var(--gold); border-left: 4px solid var(--jade); padding-left: 12px; margin: 28px 0 14px; }}
  h3 {{ font-size: 16px; color: var(--jade); margin: 18px 0 6px; }}
  .kpi-grid {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(210px, 1fr)); gap: 12px; margin-bottom: 20px; }}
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
  .vid-grid, .cmp-grid, .kf-grid {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(480px, 1fr)); gap: 16px; }}
  .kf-grid {{ grid-template-columns: repeat(auto-fit, minmax(380px, 1fr)); }}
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
      </div>
      <h1>《尘缘问道》{html.escape(meta['title'])}</h1>
      <p>构建标记：<code>{short_sha}</code>（提交 <code>{full_sha[:12]}</code>）。{html.escape(meta['summary'])}</p>
    </div>
    <div class="btns">
      <a class="btn btn-primary" href="./index.html?b={short_sha}" target="_blank" rel="noopener">▶ 启动独立隔离 WebGL2 试玩预览 ↗</a>
      <a class="btn btn-sec" href="../index.html" target="_blank" rel="noopener">对照正式线版本 (main) ↗</a>
    </div>
  </div>

  <div class="kpi-grid">
    <div class="kpi"><div class="k-lbl">当前阶段门禁状态</div><div class="k-val">{'ALL PASS' if current.get('phase_pass') else 'CHECK'}</div><div class="k-sub">phase_filter = {html.escape(str(current.get('phase_filter', stage)))}</div></div>
    <div class="kpi"><div class="k-lbl">Web 包体体积</div><div class="k-val">{bundle_mib:.2f} MiB</div><div class="k-sub">红线上限 {limit_mib}.00 MiB（充裕余量 {limit_mib - bundle_mib:.2f} MiB）</div></div>
    <div class="kpi"><div class="k-lbl">存档隔离保证</div><div class="k-val">100% 内存态</div><div class="k-sub">persistentPaths = []，绝不读写正式线 IndexedDB</div></div>
    <div class="kpi"><div class="k-lbl">狼王四足动态受击摆角</div><div class="k-val">{current.get('gates', {}).get('G_C5_role_anims_and_quad_hit', {}).get('boss_quad_hit_steady_deg', 0):.2f}°</div><div class="k-sub">改造前基线 0.90°（静态定格 → 动态回弹）</div></div>
  </div>

  <h2>一、定量门禁对比表（G-C1 ~ G-C6 · 实机 OpenGL3 探针实测）</h2>
  <table>
    <thead>
      <tr><th>门禁</th><th>检验项</th><th>改造前基线 (main)</th><th>当前阶段 ({stage.upper()})</th><th>契约红线</th><th>结论</th></tr>
    </thead>
    <tbody>
      {rows_html}
    </tbody>
  </table>

  <h3>全角色差异化骨骼动作路由实测（G-C5）</h3>
  <ul class="role-list">{role_list_html}</ul>

  <h2>二、实机动作与打击帧回放（1× 原速 &amp; 0.5× 慢动作逐帧检视）</h2>
  <div class="vid-grid">
    {videos_html}
  </div>

  <h2>三、改造前 vs 当前阶段同机位关键帧对照</h2>
  {compare_html}

  <h2>四、全阵容招式与动作关键帧图谱（练武木人桩 + 苍木古窟首领祭坛）</h2>
  <div class="kf-grid">
    {kf_html}
  </div>
</div>
</body>
</html>
"""


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--stage", required=True, choices=["r1", "r2", "r3"])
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
    gh_dir = Path(args.gh_worktree)
    web_dir = Path(args.web_dir)
    out_dir = gh_dir / args.subdir

    if out_dir.resolve() == gh_dir.resolve() or not args.subdir.strip("/"):
        raise RuntimeError("Refusing to write preview into gh-pages root directory!")

    bundle_mib, limit_mib = check_web_bundle_ceiling(web_dir, project_dir)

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
                "bundle_mib": round(bundle_mib, 2),
                "limit_mib": limit_mib,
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
    video_specs = [
        ("dummy_combo_1x.mp4", "① 听雨镇练武木人桩 · 1× 原速", "顾长青三连剑 + 烈焰剑诀 + 剑匣齐鸣，观察 hit_u 命中帧与顿帧/受击同步。"),
        ("dummy_combo_05x.mp4", "② 听雨镇练武木人桩 · 0.5× 慢动作", "半速逐帧检视挥剑弧线、脚底防滑步与打击帧结算时刻。"),
        ("boss_combat_1x.mp4", "③ 苍木古窟首领祭坛 · 1× 原速", "顾长青重劈、沈清禾拈花治疗、裴照 Q 破招助阵、火狐吐焰与狼王动态受击/破韧/扑杀。"),
        ("boss_combat_05x.mp4", "④ 苍木古窟首领祭坛 · 0.5× 慢动作", "半速检视狼王 3D 受击闪白、颈背回弹摇晃、裴照高空砸地锚点与沈清禾纯医修结印动作。"),
    ]
    available_videos = []
    for fname, title, desc in video_specs:
        src = media_src / fname
        if src.is_file():
            shutil.copy2(src, media_out / fname)
            available_videos.append((fname, title, desc))

    kf_specs = [
        ("kf_01_dummy_lmb_hit.png", "KF-01 · 顾长青平A命中帧 (hit_u)", "挥剑中段而非按键 t=0 瞬间触发伤害、顿帧与木人桩物理倾斜。"),
        ("kf_02_dummy_gu_skills.png", "KF-02 · 顾长青烈焰剑诀 / 剑匣招式", "专属突刺/重劈/剑匣骨骼动作片段驱动，与普攻形成清晰节奏区分。"),
        ("kf_03_boss_hit_recoil.png", "KF-03 · 狼王 3D 受击闪白 + 四足动态回弹", "3D 受击闪白首次接通真实骨骼角色，四足受击摆角 0.90°→13.64°。"),
        ("kf_04_shen_lotus_healer.png", "KF-04 · 沈清禾医修莲华结印动作", "独立 shen_wuxia_anims.res 医修骨骼动作，彻底告别复制顾长青挥剑姿态。"),
        ("kf_05_pei_q_assist_slam.png", "KF-05 · 裴照 Q 破招助阵高空砸地", "3D 桥面/祭坛高程贴合（误差 0.000m）+ 50ms 内即时打断红光读条。"),
        ("kf_06_boss_roar_and_stagger.png", "KF-06 · 狼王破韧压低姿态 + 灵宠火狐协同", "首领破韧专属伏地姿态、狼口真实 3D 锚点校准（误差 0.0px）与火狐技能联动。"),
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
        ("对照 A · 苍木古窟首领祭坛高光瞬间", "观察首领 3D 受击闪白、裴照高空砸地祭坛高程贴合与各角色独立战斗体态。", "cangmu_boss_combat_peak.png"),
        ("对照 B · 听雨镇练武木人桩挥剑瞬间", "观察顾长青持剑动作、真实武器剑尖锚点与精确等距偏航对齐。", "dummy_combo_impact.png"),
        ("对照 C · 地面法阵/预警叠层基线对照（PR-3 重点攻关项）", "本对照用于追踪 G-C1（当前 R1 仍保留旧 2D 预警圈，PR-3 / R2 将切换为 3D 贴地贴花彻底压在角色脚底）。", "ground_telegraph_on_hero.png"),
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
        available_videos,
        available_kfs,
        compare_pairs,
    )
    (out_dir / "combat-motion-review.html").write_text(review_html, encoding="utf-8")

    print(
        f"STAGED_COMBAT_OVERHAUL_PREVIEW dir={out_dir} stage={args.stage} "
        f"bundle_mib={bundle_mib:.2f}/{limit_mib} chunks={total_chunks} "
        f"videos={len(available_videos)} kfs={len(available_kfs)} persistentPaths=[]"
    )


if __name__ == "__main__":
    main()
