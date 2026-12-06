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
import sys
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def stage_asset(src: Path, assets_dir: Path, dst_name: str | None = None) -> str:
    name = dst_name or src.name
    dst = assets_dir / name
    shutil.copy2(src, dst)
    return f"./painted-bg-review-assets/{name}"


def build_page(zone_id: str, stage_label: str, out_dir: Path, spec_json: Path | None) -> None:
    if out_dir.exists():
        shutil.rmtree(out_dir)
    assets_dir = out_dir / "painted-bg-review-assets"
    assets_dir.mkdir(parents=True, exist_ok=True)

    zone_src = REPO_ROOT / "assets_src" / "painted_bg" / zone_id
    wb_dir = zone_src / "whitebox"

    baselines: list[dict[str, str]] = []
    for fn, label in [
        ("legacy.png", "当前旧版 3D 整镇画面 (2400×1400)"),
        ("color.png", "整镇结构白模颜色图 (2400×1400)"),
        ("edges.png", "整镇 ID+法线边缘图 (2400×1400)"),
    ]:
        p = wb_dir / fn
        if p.exists():
            baselines.append({"label": label, "url": stage_asset(p, assets_dir, f"wb_{fn}")})

    candidates_data: list[dict[str, Any]] = []
    sun_dir_default = "[0.4557, -0.7547, 0.4719]"
    legend_p = wb_dir / "id_legend.json"
    if legend_p.exists():
        ldoc = json.loads(legend_p.read_text(encoding="utf-8"))
        sun_dir_default = json.dumps(ldoc.get("sun_dir_light_to_scene", [0.4557, -0.7547, 0.4719]))

    extra_notes = ""
    r3_pairs_html = ""
    is_r3_or_r4 = stage_label.strip().upper().startswith(("R3", "R4"))
    if spec_json and spec_json.exists():
        cfg = json.loads(spec_json.read_text(encoding="utf-8"))
        extra_notes = cfg.get("header_note", "")
        for item in cfg.get("candidates", []):
            img_p = (REPO_ROOT / item["path"]).resolve()
            img_url = stage_asset(img_p, assets_dir, item.get("asset_name") or img_p.name)
            ov_url = ""
            if item.get("overlay_path"):
                ov_p = (REPO_ROOT / item["overlay_path"]).resolve()
                if ov_p.exists():
                    ov_url = stage_asset(ov_p, assets_dir, f"ov_{img_p.stem}.png")
            candidates_data.append({
                "id": item["id"],
                "code": item["code"],
                "title": item["title"],
                "img": img_url,
                "overlay": ov_url,
                "sha256": sha256_file(img_p),
                "metrics": item.get("metrics", ""),
                "facts": item.get("facts", ""),
                "issues": item.get("issues", "无已识别结构穿帮"),
            })
        r3_pairs = cfg.get("r3_pairs", [])
        closeups = cfg.get("closeups", [])
        if r3_pairs:
            rows_html = ""
            for pr in r3_pairs:
                p_path = (REPO_ROOT / pr["painted_path"]).resolve()
                p_url = stage_asset(p_path, assets_dir, p_path.name)
                p_sha = sha256_file(p_path)[:16]
                leg_html = ""
                if pr.get("legacy_path"):
                    l_path = (REPO_ROOT / pr["legacy_path"]).resolve()
                    l_url = stage_asset(l_path, assets_dir, l_path.name)
                    leg_html = f"""
                    <div class="card">
                      <img src="{l_url}" style="aspect-ratio:16/9;" alt="{pr['code']} Legacy" onclick="window.open(this.src,'_blank')" />
                      <div class="card-body">
                        <div class="card-title"><span>{pr['code']} · 旧版 3D 同机位对照</span><span class="badge warn">旧版 3D</span></div>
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
                      <div class="card-title"><span>{pr['code']} · {pr['title']}</span><span class="badge">手绘合成 1080p</span></div>
                      <div class="metrics">{pr.get('metrics', '')}</div>
                      <div>{pr.get('notes', '')}</div>
                      <div class="hash">SHA-256: {p_sha}…（点击图片查看 1920×1080 原图）</div>
                    </div>
                  </div>
                </div>"""
            cu_html = ""
            if closeups:
                cu_cards = ""
                for cu in closeups:
                    cu_p = (REPO_ROOT / cu["path"]).resolve()
                    cu_url = stage_asset(cu_p, assets_dir, cu_p.name)
                    cu_cards += f"""
                    <div class="card">
                      <img src="{cu_url}" style="aspect-ratio:auto;object-fit:contain;background:#0d0f0e;" alt="{cu['title']}" onclick="window.open(this.src,'_blank')" />
                      <div class="card-body">
                        <div class="card-title"><span>{cu['title']}</span><span class="badge">局部放大核验</span></div>
                        <div>{cu.get('notes', '')}</div>
                      </div>
                    </div>"""
                cu_html = f'<h2 style="margin-top:18px;">2× 局部放大核验（角色墨线 / 色带 / LUT / 正片叠底投影 & 静止交互物入画）</h2><div class="grid">{cu_cards}</div>'
            r3_pairs_html = f"""
    <section class="panel">
      <h2>0. R3 游戏内 1080p 合成静帧并排核验（4 核心机位 + 2 边缘机位：左=旧版 3D，右=手绘背景+3D 角色合成）</h2>
      {rows_html}
      {cu_html}
    </section>"""
    else:
        gen_dir = zone_src / "gen"
        for p in sorted(gen_dir.glob("composition_*.png")):
            img_url = stage_asset(p, assets_dir, p.name)
            ov_p = gen_dir / "alignment" / f"{p.stem}_overlay.png"
            rep_p = gen_dir / "alignment" / f"{p.stem}_report.json"
            ov_url = stage_asset(ov_p, assets_dir, ov_p.name) if ov_p.exists() else ""
            metrics_str = ""
            issues_str = "待人工审阅"
            if rep_p.exists():
                rep = json.loads(rep_p.read_text(encoding="utf-8"))
                s = rep.get("summary", {})
                metrics_str = (
                    f"边缘均值 {s.get('key_occluder_mean_edge_dist_px', '-')}px | "
                    f"P98 {s.get('key_occluder_p98_edge_dist_px', '-')}px | "
                    f"路界偏差 {s.get('walkable_boundary_dev_px', '-')}px | "
                    f"门洞敞开: {'是' if s.get('yaolu_gate_open_ok') else '否'}"
                )
                if rep.get("failures"):
                    issues_str = "；".join(rep["failures"])
                else:
                    issues_str = "自动对齐与门洞通行检查通过，请重点审阅画风与地面肌理层次"
            candidates_data.append({
                "id": p.stem,
                "code": p.stem.replace("composition_", "构图 "),
                "title": f"整镇构图候选 {p.stem.split('_')[-1]}",
                "img": img_url,
                "overlay": ov_url,
                "sha256": sha256_file(p),
                "metrics": metrics_str,
                "facts": "2400×1400 全镇 1:1 地图像素构图稿（输入：整镇白模 + R0 候选 04 风格基准 + 千里江山标题画）。",
                "issues": issues_str,
            })

    style_refs_html = ""
    for ref_fn, ref_title in [
        ("r0_selected_style_target.png", "R0 已确认风格基准（候选 04 · 工笔青绿润墨）"),
        ("title_qianli_jiangshan.png", "项目自有标题画参考（《千里江山》矿物色板）"),
    ]:
        rp = REPO_ROOT / "assets_src" / "painted_bg" / "style_refs" / ref_fn
        if rp.exists():
            rurl = stage_asset(rp, assets_dir, ref_fn)
            rsha = sha256_file(rp)
            style_refs_html += f"""
            <div class="card">
              <img src="{rurl}" alt="{ref_title}" onclick="window.open(this.src,'_blank')" />
              <div class="card-body">
                <div class="card-title"><span>{ref_title}</span><span class="badge">自有参考</span></div>
                <div class="hash">SHA-256: {rsha}</div>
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
        <div>
          <span class="badge">R0 已确认：候选 04</span>
          <span class="badge warn">当前节点：{stage_label}（待审核人拍板）</span>
        </div>
      </div>
      <div class="meta">
        <span>验证区域：<code>{zone_id}</code>（2400×1400 1:1 地图像素）</span>
        <span>主审机位：药庐门口 <code>(1180, 700)</code></span>
        <span>白模主光方向 <code>sun_dir</code>：<code>{sun_dir_default}</code>（左上 45° 暖天光）</span>
        <span>{extra_notes}</span>
      </div>
    </header>

    {r3_pairs_html}

    <section class="panel">
      <h2>1. 整镇 2400×1400 前后对比滑块（支持切换对齐诊断图 & 1:1 药庐门口原尺寸滚动检视）</h2>
      <div class="controls">
        <label>左侧对照图：
          <select id="baseSelect">
            {base_opts_html}
          </select>
        </label>
        <button id="toggleOverlayBtn" type="button">右侧显示：构图原图（点击切换对齐叠加诊断图）</button>
        <button id="zoomYaoluBtn" type="button">1:1 放大定位至【药庐门口】</button>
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

    <section class="panel">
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
          <tr><td>5. 角色是否清楚，是否像站在场景里？（R3、R4 适用）</td><td><select class="score-sel">{'<option value="">待填</option><option>1</option><option>2</option><option>3</option><option>4</option><option>5</option>' if is_r3_or_r4 else '<option value="N/A">N/A</option><option>1</option><option>2</option><option>3</option><option>4</option><option>5</option>'}</select></td><td><input type="text" class="note-inp" placeholder="评估墨线、色带、LUT与脚底投影融合度" /></td></tr>
          <tr><td>6. 和《永恒之柱》《极乐迪斯科》这类游戏相比，档次差距大吗？（只做人工对比）</td><td><select class="score-sel"><option value="">待填</option><option>1</option><option>2</option><option>3</option><option>4</option><option>5</option></select></td><td><input type="text" class="note-inp" placeholder="选填批注" /></td></tr>
        </tbody>
      </table>
      <div class="controls" style="margin-top:14px;">
        <label>{'阶段签收结论' if is_r3_or_r4 else '选定构图稿'}：<select id="pickSelect">{'<option value="R3 签收通过（前4项平均≥4），推进至 R4 动态录屏验收">R3 签收通过（前4项平均≥4），推进至 R4 动态录屏验收</option><option value="R3 暂不签收，需按批注继续局部调整">R3 暂不签收，需按批注继续局部调整</option>' if is_r3_or_r4 else pick_opts_html + '<option value="需按意见重出">需按意见重出</option>'}</select></label>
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
      rightTag.textContent = '右侧：' + c.code + (useOv ? '（对齐诊断叠加图：绿≤4px / 黄≤12px / 红>12px / 青=2D碰撞墙）' : ' · ' + c.title);
      activeNotes.innerHTML = '<strong>' + c.code + '</strong> ' + (c.metrics ? '[' + c.metrics + '] — ' : '') + c.facts + ' <span style="color:#ebb978;">备注：' + c.issues + '</span>';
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
          <div class="card-title"><span>${{c.code}} · ${{c.title}}</span><span class="badge">2400×1400</span></div>
          ${{c.metrics ? `<div class="metrics">${{c.metrics}}</div>` : ''}}
          <div>${{c.facts}}</div>
          <div class="issue">${{c.issues}}</div>
          <div class="hash">SHA-256: ${{c.sha256}}</div>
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
      zoomYaoluBtn.textContent = nativeZoom ? '退出 1:1 放大（返回全镇 2400×1400 视口）' : '1:1 放大定位至【药庐门口】';
      setTimeout(() => {{
        syncLeftWidth();
        if (nativeZoom) {{
          compareBox.scrollLeft = Math.max(0, 1180 - Math.round(compareBox.clientWidth / 2));
          compareBox.scrollTop = Math.max(0, 700 - Math.round(compareBox.clientHeight / 2));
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
        '### {stage_label} 评审结论',
        '- **选定构图稿**：' + document.getElementById('pickSelect').value,
        '- **确认主光方向 sun_dir**：' + document.getElementById('sunSelect').value,
        '',
        '| 问题 | 分数 (1-5) | 批注 |',
        '|---|---|---|'
      ];
      rows.forEach((tr) => {{
        const q = tr.children[0].textContent.trim();
        const sel = tr.querySelector('select');
        const score = sel ? (sel.value || '-') : 'N/A';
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
    (out_dir / "painted-bg-review.html").write_text(html, encoding="utf-8")
    print(f"[build_review_page] Built {out_dir / 'painted-bg-review.html'} with {len(candidates_data)} candidates.")


def main() -> int:
    ap = argparse.ArgumentParser(description="Build static HTML review page for Painted Backdrop Spike")
    ap.add_argument("--zone", default="tingyu_town")
    ap.add_argument("--stage-label", default="R1 整镇构图稿")
    ap.add_argument("--spec-json", default="", help="Optional JSON listing candidate entries & notes")
    ap.add_argument("--out-dir", required=True, help="Output staging directory")
    args = ap.parse_args()

    spec_p = Path(args.spec_json).resolve() if args.spec_json else None
    build_page(args.zone, args.stage_label, Path(args.out_dir).resolve(), spec_p)
    return 0


if __name__ == "__main__":
    sys.exit(main())
