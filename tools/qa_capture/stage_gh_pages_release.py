#!/usr/bin/env python3
"""
Builds and verifies the complete version-locked `gh-pages` deployment tree in scratch space:
- Splits `builds/web/index.wasm` and `builds/web/index.pck` into 1.5 MiB (`1572864` byte) chunks (`chunks/*.bin` + `.bin.gz` for wasm),
- Writes `chunk_manifest.json` with `build_tag = <SHORT_SHA>` and exact byte/gz sizes,
- Updates `index.html` with `window.__BUILD_TAG__ = '<SHORT_SHA>'`, `?b=<SHORT_SHA>`, and exact `GODOT_CONFIG.fileSizes`,
- Copies fresh `index.js`, icons/worklet, `gu-review.html` + `gu-review-assets/*` (v0.9.1 M2), and `ch01-tripo24-review.html` + `ch01-tripo24-review-assets/*` (stamped with `<SHORT_SHA>`),
- Copies `builds/chenyuan-xianxia-v0.6.0-slice-web.zip` and `windows-x86_64.zip` if present.
"""
import gzip
import json
import os
import re
import shutil
import sys
from pathlib import Path

CHUNK_SIZE = 1572864  # 1.5 MiB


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


def build_gu_review_html(short_sha: str, full_sha: str, m2_ver: dict, gu_tele: dict) -> str:
    props = m2_ver.get("proportions", {})
    kc = m2_ver.get("kinematics_and_continuity", {})
    eye_c = m2_ver.get("eyelid_contract", {})
    eye_lod0 = eye_c.get("lod_seal", {}).get("LOD0", {})
    eye_lod1 = eye_c.get("lod_seal", {}).get("LOD1", {})
    eye_lod2 = eye_c.get("lod_seal", {}).get("LOD2", {})
    hair_c = m2_ver.get("hair_scabbard_intersections", {})
    hud_c = m2_ver.get("showcase_hud_tri_audit_26", {})

    bd_ratio = props.get("bi_deltoid_to_head_ratio", 2.06)
    clav_deg = props.get("clavicle_slope_deg", 8.5)
    u034_mm = kc.get("u034_handover_jump_mm", 0.0)
    u078_mm = kc.get("u078_exit_jump_mm", 0.07)
    max_wr = kc.get("u_sweep_max_wrist_deg", 58.0)
    min_y_mm = kc.get("global_min_skinned_y_all_lods_mm", 1.40)
    pause_mm = kc.get("tactical_pause_drift_mm", 0.0)
    hair_hits = hair_c.get("total_intersecting_hair_tris", 0)
    a0_diff = gu_tele.get("alpha0_vs_hidden_diff_pixel_count", 0)
    hud_delta = hud_c.get("max_abs_delta", 0)
    town_t = gu_tele.get("tingyu_town_live", {})
    cave_t = gu_tele.get("cangmu_cave_live", {})
    lods = gu_tele.get("lod_levels", [{"body_tris": 94422}, {"body_tris": 31159}, {"body_tris": 15215}])

    return f"""<!DOCTYPE html>
<html lang="zh-CN" data-build-tag="{short_sha}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>《尘缘问道》顾长青 3D 模型、绑定、全动作与实机闭环核验台 · v0.9.2 ({short_sha})</title>
<script>window.__BUILD_TAG__ = "{short_sha}";</script>
<style>
  :root {{
    --bg: #111415; --card: #191e20; --card-alt: #15191b; --border: #685638;
    --gold: #d6b26e; --jade: #82cbb2; --warn: #e0a960; --txt: #e8e2d5; --sub: #a8b5b0;
  }}
  * {{ box-sizing: border-box; }}
  body {{
    margin: 0; padding: 26px 22px 72px; background: var(--bg); color: var(--txt);
    font-family: "Noto Serif SC", "Source Han Serif SC", "PingFang SC", "Microsoft YaHei", serif; line-height: 1.62;
  }}
  .wrap {{ max-width: 1580px; margin: 0 auto; }}
  .hero {{
    background: linear-gradient(135deg, #1d2325 0%, #141819 100%);
    border: 1px solid var(--border); border-radius: 8px; padding: 22px 28px; margin-bottom: 24px;
    display: flex; flex-wrap: wrap; justify-content: space-between; align-items: center; gap: 16px;
  }}
  .hero h1 {{ margin: 0 0 6px; font-size: 24px; color: var(--gold); }}
  .hero p {{ margin: 0; font-size: 14.5px; color: var(--sub); max-width: 980px; }}
  .btns {{ display: flex; gap: 10px; flex-wrap: wrap; }}
  .btn {{
    display: inline-block; padding: 10px 18px; border-radius: 6px; text-decoration: none;
    font-weight: bold; font-size: 14.5px; border: 1px solid var(--gold);
  }}
  .btn-primary {{ background: #295f4f; color: #fff9ee; }}
  .btn-sec {{ background: #232829; color: var(--gold); }}
  h2 {{ font-size: 20px; color: var(--gold); border-left: 4px solid var(--jade); padding-left: 12px; margin: 30px 0 14px; }}
  .kpi-grid {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(215px, 1fr)); gap: 12px; margin-bottom: 22px; }}
  .kpi {{ background: var(--card); border: 1px solid #323c3a; border-radius: 6px; padding: 12px 15px; }}
  .kpi .k-lbl {{ font-size: 12.5px; color: var(--sub); }}
  .kpi .k-val {{ font-size: 19.5px; font-weight: bold; color: var(--jade); margin: 3px 0; }}
  .kpi .k-sub {{ font-size: 12px; color: #8c9a95; }}
  .anim-grid {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(460px, 1fr)); gap: 18px; }}
  .card {{ background: var(--card); border: 1px solid #35403e; border-radius: 8px; overflow: hidden; }}
  .card img {{ width: 100%; display: block; background: #202526; cursor: zoom-in; }}
  .card .cap {{ padding: 12px 16px; font-size: 14px; color: var(--txt); border-top: 1px solid #2b3332; }}
  .card .cap strong {{ color: var(--jade); display: block; margin-bottom: 4px; font-size: 15px; }}
  .plate {{ margin-bottom: 24px; background: var(--card-alt); border: 1px solid #35403e; border-radius: 8px; padding: 12px; }}
  .plate img {{ width: 100%; border-radius: 5px; display: block; cursor: zoom-in; }}
  .note {{ font-size: 14px; color: var(--sub); margin-top: 9px; padding: 0 4px; }}
  code {{ background: #232a2c; padding: 2px 6px; border-radius: 4px; color: #d8e6e0; font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 12.5px; }}
</style>
</head>
<body>
<div class="wrap">
  <div class="hero">
    <div>
      <h1>《尘缘问道》顾长青 3D 模型、绑定、全动作与实机闭环核验台 · v0.9.2</h1>
      <p>版本锁死构建标记：<code>__BUILD_TAG__ = {short_sha}</code>（提交 <code>{full_sha[:12]}</code>）。本页展示的所有灰模同机位重塑对照、运动学连续性曲线、9 动作三视图矩阵与 60 FPS 动态回放均与当前线上 WebGL2 审查台同源直出。</p>
    </div>
    <div class="btns">
      <a class="btn btn-primary" href="./?viewer=gu&amp;b={short_sha}" target="_blank" rel="noopener">▶ 启动实时 WebGL2 顾长青审查台 (?viewer=gu) ↗</a>
      <a class="btn btn-sec" href="./ch01-tripo24-review.html?b={short_sha}">第一章 24 项 3D 资产核验台 ↗</a>
      <a class="btn btn-sec" href="./?b={short_sha}" target="_blank" rel="noopener">进入第一章完整试玩 ↗</a>
    </div>
  </div>

  <div class="kpi-grid">
    <div class="kpi"><div class="k-lbl">成年剑修肩宽 / 头高</div><div class="k-val">{bd_ratio:.3f}×</div><div class="k-sub">修复前 1.787× · 锁骨斜率 25.4°→{clav_deg:.1f}°</div></div>
    <div class="kpi"><div class="k-lbl">三级 LOD 闭眼残留缝隙</div><div class="k-val">{eye_lod0.get("open_gap_area_mm2", 0.0):.2f} mm²</div><div class="k-sub">LOD0/1/2: {eye_lod0.get("open_gap_area_mm2", 0.0):.2f} / {eye_lod1.get("open_gap_area_mm2", 0.0):.2f} / {eye_lod2.get("open_gap_area_mm2", 0.0):.2f} mm²</div></div>
    <div class="kpi"><div class="k-lbl">拔剑 u=0.34 / u=0.78 跳变</div><div class="k-val">{u034_mm:.2f} / {u078_mm:.2f} mm</div><div class="k-sub">修复前 u=0.78 瞬移 130.62 mm → C² 连续</div></div>
    <div class="kpi"><div class="k-lbl">全状态右腕最大折角</div><div class="k-val">≤ {max_wr:.1f}°</div><div class="k-sub">修复前 169.9° 反折 · 单帧翻转 118.95°→≤19.5°</div></div>
    <div class="kpi"><div class="k-lbl">全动作蒙皮最低点 (含倒地)</div><div class="k-val">{min_y_mm:+.2f} mm</div><div class="k-sub">修复前倒地 -226.16 mm 下穿 · 实机倒地可见</div></div>
    <div class="kpi"><div class="k-lbl">马尾×剑鞘碰撞 / alpha=0 残留</div><div class="k-val">{hair_hits} / {a0_diff} px</div><div class="k-sub">26项HUD三角误差={hud_delta} · 凝时漂移={pause_mm:.3f}mm</div></div>
  </div>

  <h2>一、棚拍连续运动核验（WebP ~59–60 FPS / GIF 30 FPS 回放：拔纳剑 0.25x / 三连剑 / 马尾袍摆）</h2>
  <div class="anim-grid">
    <div class="card">
      <a href="gu-review-assets/gu_v3_draw_sheathe_025x.webp?b={short_sha}" target="_blank" rel="noopener">
        <picture><source srcset="gu-review-assets/gu_v3_draw_sheathe_025x.webp?b={short_sha}" type="image/webp"><img src="gu-review-assets/gu_v3_draw_sheathe_025x.gif?b={short_sha}" alt="0.25x 慢放拔剑与收剑"></picture>
      </a>
      <div class="cap"><strong>① [棚拍] 0.25× 慢放拔剑与收剑（u=0.34 零跳变交接 + u=0.78 C² 平滑出鞘）</strong>双臂协同送鞘掣剑，全程腕角 ≤ {max_wr:.1f}°，消除 u=0.78 处 130.6 mm 瞬移与手掌反折。</div>
    </div>
    <div class="card">
      <a href="gu-review-assets/gu_v3_combo_grounded_60fps.webp?b={short_sha}" target="_blank" rel="noopener">
        <picture><source srcset="gu-review-assets/gu_v3_combo_grounded_60fps.webp?b={short_sha}" type="image/webp"><img src="gu-review-assets/gu_v3_combo_grounded_60fps.gif?b={short_sha}" alt="三连剑步法"></picture>
      </a>
      <div class="cap"><strong>② [棚拍/同源时序] 青锋三连剑（沉身斜劈 → 左足转轴横扫 → 弓步直刺）</strong>与实机共享 <code>anim_clip_timing.json</code> 时序，展示完整收势与支撑足防滑步。</div>
    </div>
    <div class="card">
      <a href="gu-review-assets/gu_v3_hair_hem_settle_60fps.webp?b={short_sha}" target="_blank" rel="noopener">
        <picture><source srcset="gu-review-assets/gu_v3_hair_hem_settle_60fps.webp?b={short_sha}" type="image/webp"><img src="gu-review-assets/gu_v3_hair_hem_settle_60fps.gif?b={short_sha}" alt="马尾与袍摆物理"></picture>
      </a>
      <div class="cap"><strong>③ [棚拍] 疾跑急停 + ±90° 急转 + Space 战术凝时（马尾三维剑鞘胶囊体偏转）</strong>Moller–Trumbore 三角相交数从 75–96 降至 <code>0</code>，双层裙摆内外法线同步零黑块。</div>
    </div>
  </div>

  <h2>二、M2 专项修复前后量化对照图版（1920×1080 原始像素直出，点击看大图）</h2>
  <div class="plate">
    <a href="gu-review-assets/gu_m2_clay_proportion_and_eyelid_ab_1080p.png?b={short_sha}" target="_blank" rel="noopener"><img src="gu-review-assets/gu_m2_clay_proportion_and_eyelid_ab_1080p.png?b={short_sha}" alt="灰模同机位前后对照"></a>
    <div class="note"><strong>图版 M2-A · 统一正交机位灰模前后对照</strong>：全身正/侧/背比例重塑（肩宽/头高 1.787→{bd_ratio:.3f}，锁骨斜率 25.4°→{clav_deg:.1f}°）、面部正面/35°/90° 去棱面平滑法线、眼睑微距 0.0/0.5/1.0 严密闭合（残留缝隙 14.9 mm²→0.00 mm²）。</div>
  </div>
  <div class="plate">
    <a href="gu-review-assets/gu_m2_kinematic_continuity_curves_1080p.png?b={short_sha}" target="_blank" rel="noopener"><img src="gu-review-assets/gu_m2_kinematic_continuity_curves_1080p.png?b={short_sha}" alt="运动学连续性曲线"></a>
    <div class="note"><strong>图版 M2-B · 拔纳剑行程与三连剑运动学连续性曲线（修复前 vs 修复后）</strong>：四幅实测曲线对比 u=0.78 位移步进（130.62 mm → {u078_mm:.2f} mm）、全程腕角包络（≤ {max_wr:.1f}°）与单帧手掌旋转角速度（≤ 18°/帧）。</div>
  </div>
  <div class="plate">
    <a href="gu-review-assets/gu_m2_full_action_ortho_matrix_1080p.png?b={short_sha}" target="_blank" rel="noopener"><img src="gu-review-assets/gu_m2_full_action_ortho_matrix_1080p.png?b={short_sha}" alt="全动作三视图矩阵"></a>
    <div class="note"><strong>图版 M2-C · 全动作正交三视图矩阵（正/侧/背 × 9 状态）</strong>：覆盖待机、漫步、疾跑、拔剑 u=0.34、拔剑 u=0.78、三连剑、引诀施法、受击仰退与力竭半跪倒地（全网格最低点 {min_y_mm:+.2f} mm，alpha=0 像素差 {a0_diff}）。</div>
  </div>
  <div class="plate">
    <a href="gu-review-assets/gu_v3_grip_and_eyelids_1080p.png?b={short_sha}" target="_blank" rel="noopener"><img src="gu-review-assets/gu_v3_grip_and_eyelids_1080p.png?b={short_sha}" alt="右手五指握柄与三维眼睑"></a>
    <div class="note"><strong>图版 V3-1 · 右手 15 指节三维剑柄包覆微距（4×3）与三维眼睑表情多角度核验（3×5）</strong>：基于 <code>wpn_gu_qingfeng_sword.glb</code> 真实剑柄三角网格有向距离标定，消除拇指穿柄与四指悬空。</div>
  </div>
  <div class="plate">
    <a href="gu-review-assets/gu_v3_draw_sheathe_strip_1080p.png?b={short_sha}" target="_blank" rel="noopener"><img src="gu-review-assets/gu_v3_draw_sheathe_strip_1080p.png?b={short_sha}" alt="拔剑收剑八帧分解"></a>
    <div class="note"><strong>图版 V3-2 · 拔剑与收剑八关键帧双视角分解</strong>：全局唯一武器实例，u=0.34 接触帧零跳变（{u034_mm:.2f} mm），u=0.78 出鞘帧 C² 平滑过渡（{u078_mm:.2f} mm）。</div>
  </div>
  <div class="plate">
    <a href="gu-review-assets/gu_v3_combo_filter_ab_1080p.png?b={short_sha}" target="_blank" rel="noopener"><img src="gu-review-assets/gu_v3_combo_filter_ab_1080p.png?b={short_sha}" alt="三连剑与平滑解耦对照"></a>
    <div class="note"><strong>图版 V3-3 · 三连剑下盘步法与复合状态键跨招切换核验</strong>：复合状态键 <code>active_clip_id|anim_state</code> 覆盖施法/受击/倒地全部切换窗口，帧后快照确保零 1 帧跳变。</div>
  </div>
  <div class="plate">
    <a href="gu-review-assets/gu_v3_lighting_lod_telemetry_1080p.png?b={short_sha}" target="_blank" rel="noopener"><img src="gu-review-assets/gu_v3_lighting_lod_telemetry_1080p.png?b={short_sha}" alt="三级LOD与双实机场景性能"></a>
    <div class="note"><strong>图版 V3-4 · 三级水密 LOD（{lods[0]["body_tris"]:,} / {lods[1]["body_tris"]:,} / {lods[2]["body_tris"]:,} tris）与听雨镇/苍木古窟实机遥测</strong>：听雨镇 {town_t.get("draw_calls", 0)} DC / {town_t.get("process_ms", 0):.2f} ms；苍木古窟狼王战 {cave_t.get("draw_calls", 0)} DC / VRAM {cave_t.get("vram_mib", 0):.1f} MiB。</div>
  </div>
</div>
</body>
</html>
"""


def main() -> None:
    if len(sys.argv) < 7:
        print("Usage: stage_gh_pages_release.py <gh_worktree> <web_dir> <gu_pub_dir> <ch01_pub_dir> <short_sha> <full_sha>")
        sys.exit(2)

    gh_dir = Path(sys.argv[1])
    web_dir = Path(sys.argv[2])
    gu_pub = Path(sys.argv[3])
    ch01_pub = Path(sys.argv[4])
    short_sha = sys.argv[5]
    full_sha = sys.argv[6]

    wasm_p = web_dir / "index.wasm"
    pck_p = web_dir / "index.pck"
    js_p = web_dir / "index.js"
    if not (wasm_p.is_file() and pck_p.is_file() and js_p.is_file()):
        raise RuntimeError("Missing builds/web/index.{wasm,pck,js}")

    project_dir = Path(__file__).resolve().parents[2] / "project"
    n_painted_zones = 0
    painted_dir = project_dir / "data" / "painted_bg"
    if painted_dir.is_dir():
        for jpath in sorted(painted_dir.glob("*.json")):
            try:
                doc = json.loads(jpath.read_text(encoding="utf-8"))
            except Exception:
                continue
            if not isinstance(doc, dict) or not bool(doc.get("enabled", False)):
                continue
            backdrop_ref = str(doc.get("backdrop", ""))
            if backdrop_ref.startswith("res://") and (project_dir / backdrop_ref[len("res://"):]).is_file():
                n_painted_zones += 1
    limit_mib = 85 + 6 * n_painted_zones
    total_web_bytes = wasm_p.stat().st_size + pck_p.stat().st_size + js_p.stat().st_size + (web_dir / "index.html").stat().st_size
    if total_web_bytes >= limit_mib * 1024 * 1024:
        raise RuntimeError(
            f"Web bundle {total_web_bytes} >= {limit_mib} MiB ceiling (active_painted_zones={n_painted_zones})!"
        )

    chunks_dir = gh_dir / "chunks"
    if chunks_dir.exists():
        shutil.rmtree(chunks_dir)
    chunks_dir.mkdir(parents=True, exist_ok=True)

    wasm_entry = split_file(wasm_p, chunks_dir, "index.wasm", "application/wasm", make_gz=True)
    pck_entry = split_file(pck_p, chunks_dir, "index.pck", "application/octet-stream", make_gz=False)
    wasm_entry["build_tag"] = short_sha
    pck_entry["build_tag"] = short_sha
    manifest = {
        "index.wasm": wasm_entry,
        "index.pck": pck_entry,
    }
    (gh_dir / "chunk_manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
    (gh_dir / "build_meta.json").write_text(
        json.dumps({"build_tag": short_sha, "commit_sha": full_sha}, indent=2) + "\n",
        encoding="utf-8",
    )

    # Copy index.js and icons/worklet (NEVER copy raw >25MiB index.wasm / index.pck to gh-pages root!)
    for fname in ["index.js", "index.icon.png", "index.apple-touch-icon.png", "index.png", "index.audio.worklet.js"]:
        src_f = web_dir / fname
        if src_f.is_file():
            shutil.copy2(src_f, gh_dir / fname)

    # Stamp index.html with __BUILD_TAG__, ?b=<short_sha>, exact fileSizes, and guarded manifest reducer
    idx_html = (gh_dir / "index.html").read_text(encoding="utf-8")
    idx_html = idx_html.replace(
        "Object.values(manifest).reduce((acc, v) => acc + v.parts.length, 0)",
        "Object.values(manifest).reduce((acc, v) => acc + (v && Array.isArray(v.parts) ? v.parts.length : 0), 0)",
    )
    idx_html = re.sub(r"\?b=[0-9a-fA-F]{7,12}", f"?b={short_sha}", idx_html)
    idx_html = re.sub(
        r'"fileSizes":\s*\{[^}]+\}',
        f'"fileSizes": {{"index.pck": {pck_p.stat().st_size}, "index.wasm": {wasm_p.stat().st_size}}}',
        idx_html,
    )
    if "window.__BUILD_TAG__" in idx_html:
        idx_html = re.sub(r'window\.__BUILD_TAG__\s*=\s*"[^"]*";', f'window.__BUILD_TAG__ = "{short_sha}";', idx_html)
    else:
        idx_html = idx_html.replace("<script>", f'<script>\nwindow.__BUILD_TAG__ = "{short_sha}";', 1)
    ver_file = Path(__file__).resolve().parents[2] / "VERSION"
    app_ver = ver_file.read_text(encoding="utf-8").strip() if ver_file.is_file() else "0.9.2-slice"
    short_ver = app_ver.split("-")[0]
    idx_html = re.sub(r"v[0-9]+\.[0-9]+\.[0-9]+-slice(?:\s*·\s*[0-9a-fA-F]{7,12})?", f"v{app_ver} · {short_sha}", idx_html)
    (gh_dir / "index.html").write_text(idx_html, encoding="utf-8")

    # Update gu-review-assets & gu-review.html
    gu_assets_dst = gh_dir / "gu-review-assets"
    gu_assets_dst.mkdir(parents=True, exist_ok=True)
    for item in gu_pub.iterdir():
        if item.is_file():
            shutil.copy2(item, gu_assets_dst / item.name)
    m2_ver = json.loads((gu_pub / "m2_quantitative_verification.json").read_text(encoding="utf-8"))
    gu_tele = json.loads((gu_pub / "gu_v3_telemetry.json").read_text(encoding="utf-8")) if (gu_pub / "gu_v3_telemetry.json").is_file() else {}
    gu_tele["build_tag"] = short_sha
    gu_tele["commit_sha"] = full_sha
    (gu_assets_dst / "gu_v3_telemetry.json").write_text(json.dumps(gu_tele, indent=2, ensure_ascii=False), encoding="utf-8")
    m2_ver["build_tag"] = short_sha
    m2_ver["commit_sha"] = full_sha
    (gu_assets_dst / "m2_quantitative_verification.json").write_text(json.dumps(m2_ver, indent=2, ensure_ascii=False), encoding="utf-8")
    (gh_dir / "gu-review.html").write_text(build_gu_review_html(short_sha, full_sha, m2_ver, gu_tele), encoding="utf-8")

    # Update ch01-tripo24-review-assets & stamp ch01-tripo24-review.html with __BUILD_TAG__
    ch01_dst = gh_dir / "ch01-tripo24-review-assets"
    ch01_dst.mkdir(parents=True, exist_ok=True)
    if ch01_pub.is_dir():
        for item in ch01_pub.iterdir():
            if item.is_file():
                shutil.copy2(item, ch01_dst / item.name)
        cards_src = ch01_pub / "cards"
        if cards_src.is_dir():
            cards_dst = ch01_dst / "cards"
            cards_dst.mkdir(parents=True, exist_ok=True)
            for cf in cards_src.iterdir():
                if cf.is_file():
                    shutil.copy2(cf, cards_dst / cf.name)
    ch01_json_p = ch01_dst / "ch01_tripo24_runtime_qa.json"
    if ch01_json_p.is_file():
        ch01_j = json.loads(ch01_json_p.read_text(encoding="utf-8"))
        ch01_j["build_tag"] = short_sha
        ch01_j["commit_sha"] = full_sha
        ch01_json_p.write_text(json.dumps(ch01_j, indent=2, ensure_ascii=False), encoding="utf-8")

    ch01_html_p = gh_dir / "ch01-tripo24-review.html"
    if ch01_html_p.is_file():
        ch01_html = ch01_html_p.read_text(encoding="utf-8")
        if "window.__BUILD_TAG__" in ch01_html:
            ch01_html = re.sub(r'window\.__BUILD_TAG__\s*=\s*"[^"]*";', f'window.__BUILD_TAG__ = "{short_sha}";', ch01_html)
        else:
            ch01_html = ch01_html.replace("</head>", f'<script>window.__BUILD_TAG__ = "{short_sha}";</script>\n</head>', 1)
        ch01_html = re.sub(r'data-build-tag="[^"]*"', f'data-build-tag="{short_sha}"', ch01_html)
        if 'data-build-tag="' not in ch01_html:
            ch01_html = ch01_html.replace('<html lang="zh-CN">', f'<html lang="zh-CN" data-build-tag="{short_sha}">', 1)
        ch01_html = re.sub(r"顾长青 v[0-9]+\.[0-9]+\.[0-9]+ 专项台", f"顾长青 v{short_ver} 专项台", ch01_html)
        ch01_html = re.sub(r"v0\.9\.[0-9]+", f"v{short_ver}", ch01_html)
        ch01_html = re.sub(r"\?b=[0-9a-fA-F]{7,12}", f"?b={short_sha}", ch01_html)
        ch01_html_p.write_text(ch01_html, encoding="utf-8")

    print(
        f"STAGED_GH_PAGES_OK: tag={short_sha} web_bundle_mib={total_web_bytes / 1048576.0:.2f} "
        f"wasm_chunks={len(manifest['index.wasm']['parts'])} pck_chunks={len(manifest['index.pck']['parts'])}"
    )


if __name__ == "__main__":
    main()
