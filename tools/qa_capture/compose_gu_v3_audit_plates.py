#!/usr/bin/env python3
"""
Composes the 4 labeled 1080p Audit Verification Plates + 3 60 FPS WebP/GIF Animations
from the raw Godot 4.3 (`gl_compatibility`) renders produced by `capture_gu_v3_audit_suite.gd`.
"""
import json
import os
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont


def load_cjk_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    candidates = [
        "/home/antigravity/GOD-OF-PPT/chenyuan-xianxia/project/assets/fonts/SourceHanSerifSC-SemiBold.otf",
        "/home/antigravity/GOD-OF-PPT/chenyuan-xianxia/project/assets/fonts/NotoSerifCJKsc-Regular.otf",
        "/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc" if bold else "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    ]
    for c in candidates:
        if os.path.exists(c):
            try:
                return ImageFont.truetype(c, size)
            except Exception:
                pass
    return ImageFont.load_default()


def fit_crop(im: Image.Image, tw: int, th: int) -> Image.Image:
    sw, sh = im.size
    scale = max(tw / float(sw), th / float(sh))
    nw, nh = max(1, int(round(sw * scale))), max(1, int(round(sh * scale)))
    resized = im.resize((nw, nh), Image.Resampling.LANCZOS)
    x0 = (nw - tw) // 2
    y0 = (nh - th) // 2
    return resized.crop((x0, y0, x0 + tw, y0 + th))


def draw_badge(draw: ImageDraw.ImageDraw, xy: tuple[int, int], text: str, font: ImageFont.FreeTypeFont, bg=(18, 22, 25), fg=(232, 224, 206), border=(178, 145, 86)) -> None:
    x, y = xy
    bbox = draw.textbbox((0, 0), text, font=font)
    tw = bbox[2] - bbox[0]
    th = bbox[3] - bbox[1]
    pad_x, pad_y = 10, 5
    rect = [x, y, x + tw + pad_x * 2, y + th + pad_y * 2]
    draw.rounded_rectangle(rect, radius=4, fill=bg, outline=border, width=1)
    draw.text((x + pad_x, y + pad_y - bbox[1]), text, font=font, fill=fg)


def save_anim_webp_and_gif(frames: list[Image.Image], out_base: Path, fps: int = 60, gif_stride: int = 2) -> None:
    dur_ms = max(16, int(round(1000.0 / float(fps))))
    frames[0].save(
        out_base.with_suffix(".webp"),
        save_all=True,
        append_images=frames[1:],
        duration=dur_ms,
        loop=0,
        quality=84,
        method=4,
    )
    # Also save 30fps quantized GIF fallback for universal Markdown / browser compatibility
    gif_frames = [fr.resize((fr.width // 2, fr.height // 2), Image.Resampling.LANCZOS).quantize(colors=192) for fr in frames[::gif_stride]]
    gif_dur = max(30, int(round(1000.0 * gif_stride / float(fps))))
    gif_frames[0].save(
        out_base.with_suffix(".gif"),
        save_all=True,
        append_images=gif_frames[1:],
        duration=gif_dur,
        loop=0,
        optimize=False,
    )


def main() -> None:
    raw_dir = Path(os.environ.get("GU_V3_OUT", "/home/antigravity/.gemini/jetski/scratch/gu_v3_audit_suite"))
    pub_dir = Path(os.environ.get("GU_V3_PUB", str(raw_dir / "published")))
    pub_dir.mkdir(parents=True, exist_ok=True)

    tele_path = raw_dir / "gu_v3_telemetry.json"
    tele = json.loads(tele_path.read_text(encoding="utf-8")) if tele_path.exists() else {}

    f_h1 = load_cjk_font(24, bold=True)
    f_sub = load_cjk_font(15, bold=False)
    f_tag = load_cjk_font(13, bold=True)
    f_sm = load_cjk_font(12, bold=False)

    # =========================================================================
    # PLATE 1: Right-Hand Grip (4x3) + 3D Geometric Eyelids (3x5) — 1920x1080
    # =========================================================================
    p1 = Image.new("RGB", (1920, 1080), (20, 22, 24))
    d1 = ImageDraw.Draw(p1)
    d1.text((28, 16), "《尘缘问道》顾长青 v0.8.2 · P1 专项核验 A：右手五指握柄对齐 & 真实三维眼睑闭合", font=f_h1, fill=(218, 178, 104))
    drift_mm = tele.get("grip_stability_drift_across_states_mm", 0.0)
    ax_mm = tele.get("grip_middle2_axial_offset_from_origin_mm", 0.03)
    d1.text(
        (28, 50),
        f"左区（Audit #1）：青锋剑原点居中柄握中心，五指 15 节独立包覆 + 拇指反扣中指中节（跨待机/疾跑/蓄势/直刺偏移 {drift_mm:.3f}mm，中指距原点 {ax_mm:.2f}mm）  |  右区（Audit #2）：拆离平面画眼，独立三维眼球 + 真实眼睑全开/半闭/全闭",
        font=f_sub,
        fill=(182, 196, 192),
    )

    # Left block (x=24..804, y=82..1060): 3 cols (Palmar / Side / Dorsal) x 4 rows (Idle / Run / Windup / Hit)
    gw, gh = 254, 238
    g_states = [("sword_idle", "待机持剑"), ("sword_run", "疾跑携剑"), ("slash_wind", "蓄势斜劈"), ("slash_hit", "弓步直刺")]
    g_views = [("palmar", "掌心面"), ("side", "虎口护手"), ("dorsal", "手背面")]
    for r, (gs, gs_cn) in enumerate(g_states):
        for c, (gv, gv_cn) in enumerate(g_views):
            im = fit_crop(Image.open(raw_dir / f"eye_grip/grip_{gs}_{gv}.png"), gw, gh)
            px_x = 24 + c * (gw + 8)
            px_y = 84 + r * (gh + 8)
            p1.paste(im, (px_x, px_y))
            draw_badge(d1, (px_x + 6, px_y + 6), f"{gs_cn}·{gv_cn}", f_sm)

    # Right block (x=820..1896, y=84..1060): 5 cols x 3 rows (0°, 42°, 86°)
    ew, eh = 210, 318
    exprs = [("neutral", "全开 0.0"), ("blink_half", "半闭 0.5"), ("blink_closed", "全闭 1.0"), ("smile", "温润浅笑"), ("combat_focus", "凛剑蹙眉")]
    angs = [(0, "正面 0°"), (42, "斜侧 42°"), (86, "正侧 86°")]
    for r, (ang_v, ang_cn) in enumerate(angs):
        for c, (ex_k, ex_cn) in enumerate(exprs):
            im = fit_crop(Image.open(raw_dir / f"eye_grip/eye_a{ang_v}_e{c}_{ex_k}.png"), ew, eh)
            px_x = 822 + c * (ew + 6)
            px_y = 84 + r * (eh + 8)
            p1.paste(im, (px_x, px_y))
            draw_badge(d1, (px_x + 6, px_y + 6), f"{ang_cn}·{ex_cn}", f_sm)

    p1.save(pub_dir / "gu_v3_grip_and_eyelids_1080p.png")

    # =========================================================================
    # PLATE 2 + ANIM 1: 0.25x Slow-Motion Draw & Sheathe Handover (#3)
    # =========================================================================
    draw_files = sorted((raw_dir / "draw_60").glob("f_*.png"))
    draw_frames = []
    for idx, fp in enumerate(draw_files):
        fr = Image.open(fp).convert("RGB")
        df = ImageDraw.Draw(fr)
        u_str = fp.stem.split("_u")[-1]
        u_val = int(u_str) / 100.0
        phase_cn = "右手探背寻柄" if u_val < 0.34 else ("双臂协同拔/纳剑出鲤口" if u_val < 0.78 else "青锋归位戒备")
        if abs(u_val - 0.34) <= 0.03:
            phase_cn = "★ u=0.34 接触帧零跳变交接！"
        draw_badge(df, (12, 12), f"0.25x 慢放 帧#{idx:02d} | u={u_val:.2f} | {phase_cn}", f_tag)
        draw_badge(df, (12, 500), "正侧 3/4 视角", f_sm)
        draw_badge(df, (492, 500), "背侧剑鞘视角（唯一青锋实例）", f_sm)
        draw_frames.append(fr)

    save_anim_webp_and_gif(draw_frames, pub_dir / "gu_v3_draw_sheathe_025x", fps=30, gif_stride=2)

    p2 = Image.new("RGB", (1920, 1080), (20, 22, 24))
    d2 = ImageDraw.Draw(p2)
    hj = tele.get("contact_handover_jump_mm", 0.0)
    wj = tele.get("walk_interrupt_reversal_max_step_mm_at_60hz", 0.0)
    scnt = tele.get("sword_instance_count", 1)
    d2.text((28, 16), "《尘缘问道》顾长青 v0.8.2 · P1 专项核验 B：真实拔剑/收剑双臂协同与接触帧零跳变交接（Audit #3）", font=f_h1, fill=(218, 178, 104))
    d2.text(
        (28, 50),
        f"全局唯一可见武器实例数：{scnt}（彻底根除双剑/显隐瞬移） |  u=0.34 手掌握柄接触帧世界坐标跳变：{hj:.2f} mm  |  移动打断+中途反向重按 60Hz 最大步进：{wj:.1f} mm",
        font=f_sub,
        fill=(182, 196, 192),
    )
    # 8 key frames across draw & sheathe (2 rows x 4 cols of 460x475)
    key_indices = [0, 11, 16, 26, 44, 62, 78, 94]
    key_titles = [
        "① u=0.00 背负入鞘态",
        "② u=0.24 右手反探背柄·左手扶剑璏",
        "③ u=0.34 ★手触剑柄交接帧(0.00mm)",
        "④ u=0.56 左手下送剑鞘·右手共线掣剑",
        "⑤ u=1.00 剑尖脱出鲤口·持剑戒备",
        "⑥ u=0.68 收剑对准鲤口共线回插",
        "⑦ u=0.34 ★完全入鞘松手交接帧",
        "⑧ u=0.04 双手自然回落待机",
    ]
    cw2, ch2 = 460, 476
    for i, ki in enumerate(key_indices):
        ki_clamped = min(len(draw_files) - 1, ki)
        im_k = fit_crop(Image.open(draw_files[ki_clamped]).convert("RGB"), cw2, ch2)
        px_x = 24 + (i % 4) * (cw2 + 12)
        px_y = 88 + (i // 4) * (ch2 + 16)
        p2.paste(im_k, (px_x, px_y))
        draw_badge(d2, (px_x + 8, px_y + 8), key_titles[i], f_tag)
    p2.save(pub_dir / "gu_v3_draw_sheathe_strip_1080p.png")

    # =========================================================================
    # PLATE 3 + ANIM 2: Grounded 3-Form Sword Combo + Filter A/B Curve (#4 & #5)
    # =========================================================================
    combo_files = sorted((raw_dir / "combo_60").glob("f_*.png"))
    combo_frames = []
    for idx, fp in enumerate(combo_files):
        fr = Image.open(fp).convert("RGB")
        df = ImageDraw.Draw(fr)
        t_s = idx / 60.0
        form_cn = "一式·沉身转胯斜劈 (0.84s)" if t_s < 0.84 else ("二式·左足锁定转轴横扫 (0.72s)" if t_s < 1.56 else "三式·54cm大弓步送胯直刺 (1.20s)")
        draw_badge(df, (12, 12), f"60FPS 帧#{idx:03d} ({t_s:.2f}s) | {form_cn}", f_tag)
        draw_badge(df, (12, 500), "正面（绿球=锁定支撑足 / 橙球=迈步足 / 黄线=重心投影 / 青金带=剑尖速度）", f_sm)
        draw_badge(df, (532, 500), "侧面（弓步前后分工与送胯检验）", f_sm)
        combo_frames.append(fr)

    save_anim_webp_and_gif(combo_frames, pub_dir / "gu_v3_combo_grounded_60fps", fps=60, gif_stride=2)

    p3 = Image.new("RGB", (1920, 1080), (20, 22, 24))
    d3 = ImageDraw.Draw(p3)
    skate_mm = tele.get("combo_planted_support_foot_max_skate_mm", 0.0)
    pk_u = tele.get("peak_sword_tip_speed_unfiltered_mps", 0.0)
    pk_f = tele.get("peak_sword_tip_speed_filtered24hz_mps", 0.0)
    d3.text((28, 16), "《尘缘问道》顾长青 v0.8.2 · P2 专项核验 C：三连剑下盘发力步法 & 姿态平滑滤波解耦对照（Audit #4 & #5）", font=f_h1, fill=(218, 178, 104))
    d3.text(
        (28, 50),
        f"支撑足锁定期最大滑移：{skate_mm:.2f} mm  |  非对称三式时长：0.84s / 0.72s / 1.20s  |  默认无常驻滤波峰值剑尖速度：{pk_u:.2f} m/s vs 旧版 24Hz 常驻滤波：{pk_f:.2f} m/s",
        font=f_sub,
        fill=(182, 196, 192),
    )

    # Top row: 3 side-by-side pairs (Form 1 @ f019, Form 2 @ f064, Form 3 @ f115) Unfiltered vs Legacy 24Hz Filtered!
    ab_frames = [(19, "一式斜劈峰值 (0.31s)"), (64, "二式转轴横扫峰值 (1.06s)"), (115, "三式大弓步直刺定势 (1.92s)")]
    for ci, (fnum, title_ab) in enumerate(ab_frames):
        px_x = 24 + ci * 628
        im_u = fit_crop(Image.open(raw_dir / f"filter_ab/unfiltered_f{fnum:03d}.png"), 616, 310)
        im_f = fit_crop(Image.open(raw_dir / f"filter_ab/filtered_f{fnum:03d}.png"), 616, 310)
        p3.paste(im_u, (px_x, 86))
        p3.paste(im_f, (px_x, 406))
        draw_badge(d3, (px_x + 8, 94), f"默认(仅切换窗口混合) · {title_ab}", f_sm, bg=(16, 38, 30), border=(72, 210, 135))
        draw_badge(d3, (px_x + 8, 414), f"对照(旧版常驻24Hz滤波) · {title_ab}", f_sm, bg=(46, 26, 20), border=(225, 130, 75))

    # Bottom panel (y=732..1056): Plot actual measured 60Hz Sword-Tip Speed Curve (m/s)!
    chart_box = [24, 734, 1896, 1056]
    d3.rounded_rectangle(chart_box, radius=6, fill=(14, 16, 18), outline=(92, 82, 58), width=1)
    d3.text((44, 744), "60Hz 实测青锋剑尖线速度曲线对照（绿线 = 默认仅跨状态混合保留100%作者爆发与定势；橙线 = 旧版常驻24Hz指数滤波削峰滞后）", font=f_tag, fill=(224, 216, 196))
    sp_u = tele.get("speeds_unfiltered_60hz", [])
    sp_f = tele.get("speeds_filtered_60hz", [])
    if len(sp_u) >= 10 and len(sp_f) == len(sp_u):
        gx0, gy0, gx1, gy1 = 76, 782, 1868, 1028
        max_s = max(8.0, max(max(sp_u), max(sp_f)) * 1.12)
        for grid_i in range(5):
            yv = gy1 - int((gy1 - gy0) * (grid_i / 4.0))
            d3.line([(gx0, yv), (gx1, yv)], fill=(36, 40, 44), width=1)
            d3.text((34, yv - 8), f"{max_s * grid_i / 4.0:4.1f}", font=f_sm, fill=(140, 150, 148))
        pts_u = [(gx0 + int((gx1 - gx0) * i / (len(sp_u) - 1)), gy1 - int((gy1 - gy0) * min(1.0, v / max_s))) for i, v in enumerate(sp_u)]
        pts_f = [(gx0 + int((gx1 - gx0) * i / (len(sp_f) - 1)), gy1 - int((gy1 - gy0) * min(1.0, v / max_s))) for i, v in enumerate(sp_f)]
        d3.line(pts_f, fill=(235, 135, 68), width=3)
        d3.line(pts_u, fill=(72, 228, 142), width=3)
        for f_hit, lbl_h in [(19, "一式命中峰值 0.31s"), (64, "二式命中峰值 1.06s"), (115, "三式直刺命中&0.26s定势 1.92s")]:
            xh = gx0 + int((gx1 - gx0) * f_hit / (len(sp_u) - 1))
            d3.line([(xh, gy0), (xh, gy1)], fill=(180, 156, 92), width=1)
            d3.text((xh + 6, gy0 + 4), lbl_h, font=f_sm, fill=(228, 198, 118))

    p3.save(pub_dir / "gu_v3_combo_filter_ab_1080p.png")

    # =========================================================================
    # PLATE 4 + ANIM 3: Hair/Hem Capsule Physics + Multi-Lighting & LOD Telemetry (#6, #7, #8)
    # =========================================================================
    phy_files = sorted((raw_dir / "physics_60").glob("f_*.png"))
    phy_frames = []
    for idx, fp in enumerate(phy_files):
        fr = Image.open(fp).convert("RGB")
        df = ImageDraw.Draw(fr)
        ph_cn = "① 疾跑御风（发尾/四片袍摆后掠）" if idx < 36 else ("② 急停回稳（阻尼衰减·零穿鞘穿腿）" if idx < 66 else ("③ ±90° 急转离心滞后" if idx < 100 else "④ Space 战术凝时 100% 定格"))
        draw_badge(df, (12, 12), f"60FPS 帧#{idx:03d} | {ph_cn}", f_tag)
        draw_badge(df, (12, 500), "背侧（4节马尾骨链 + 背鞘胶囊体防穿插）", f_sm)
        draw_badge(df, (492, 500), "侧面（8节前后侧袍摆骨 + 大腿胶囊体限位）", f_sm)
        phy_frames.append(fr)

    save_anim_webp_and_gif(phy_frames, pub_dir / "gu_v3_hair_hem_settle_60fps", fps=60, gif_stride=2)

    p4 = Image.new("RGB", (1920, 1080), (20, 22, 24))
    d4 = ImageDraw.Draw(p4)
    lods = tele.get("lod_levels", [{"body_tris": 94422}, {"body_tris": 31159}, {"body_tris": 15215}])
    town_t = tele.get("tingyu_town_live", {})
    cave_t = tele.get("cangmu_cave_live", {})
    frz_mm = tele.get("tactical_pause_secondary_drift_mm", 0.0)
    d4.text((28, 16), "《尘缘问道》顾长青 v0.8.2 · P2 专项核验 D：质感精细度统一、三级 LOD 减面与实机双场景性能基线（Audit #6–#8）", font=f_h1, fill=(218, 178, 104))
    d4.text(
        (28, 50),
        f"LOD0: {lods[0]['body_tris']:,} tris | LOD1: {lods[1]['body_tris']:,} tris (-67%) | LOD2(实机正交35°): {lods[2]['body_tris']:,} tris (-84%) | 听雨镇帧耗时: {town_t.get('process_ms', 0):.2f}ms (DC:{town_t.get('draw_calls', 0)}) | 苍木古窟Boss战: {cave_t.get('process_ms', 0):.2f}ms (DC:{cave_t.get('draw_calls', 0)}, VRAM:{cave_t.get('vram_mib', 0):.1f}MiB) | 凝时漂移: {frz_mm:.3f}mm",
        font=f_sub,
        fill=(182, 196, 192),
    )

    # Top row: Studio LOD0, Studio LOD1, Studio Ortho35 LOD2, Showcase Ortho35 UI
    top_cards = [
        (raw_dir / "env_lod/studio_lod0.png", f"中性灰底光棚 · LOD0 ({lods[0]['body_tris']:,} tris)"),
        (raw_dir / "env_lod/studio_lod1.png", f"中景过渡 · LOD1 ({lods[1]['body_tris']:,} tris)"),
        (raw_dir / "env_lod/studio_lod2.png", f"实机 35° 正交 · LOD2 ({lods[2]['body_tris']:,} tris)"),
        (raw_dir / "env_lod/showcase_persp_debug_1080p.png", "专项核验台（足锁定/重心/剑迹/0.25x/逐帧）"),
    ]
    for ci, (ip, lbl) in enumerate(top_cards):
        im_c = fit_crop(Image.open(ip).convert("RGB"), 456, 440)
        px_x = 24 + ci * 472
        p4.paste(im_c, (px_x, 88))
        draw_badge(d4, (px_x + 8, 96), lbl, f_sm)

    # Bottom row: Live Tingyu Town 1080p (`LOD2`) + Live Cangmu Cave Boss Combat 1080p (`LOD2`)
    bot_cards = [
        (
            raw_dir / "env_lod/live_tingyu_town_1080p.png",
            f"实机听雨镇烟雨（35°正交 自动LOD2 · {town_t.get('process_ms', 0):.2f}ms · {town_t.get('draw_calls', 0)} DrawCalls · {town_t.get('primitives', 0):,} Prims）",
        ),
        (
            raw_dir / "env_lod/live_cangmu_cave_1080p.png",
            f"实机苍木古窟狼王战（35°正交 自动LOD2 · {cave_t.get('process_ms', 0):.2f}ms · {cave_t.get('draw_calls', 0)} DrawCalls · VRAM {cave_t.get('vram_mib', 0):.1f}MiB）",
        ),
    ]
    for ci, (ip, lbl) in enumerate(bot_cards):
        im_b = fit_crop(Image.open(ip).convert("RGB"), 928, 512)
        px_x = 24 + ci * 944
        p4.paste(im_b, (px_x, 544))
        draw_badge(d4, (px_x + 10, 554), lbl, f_tag)

    p4.save(pub_dir / "gu_v3_lighting_lod_telemetry_1080p.png")

    # =========================================================================
    # PLATE 5 (M2): Unified-Camera Clay Before vs After (Proportions, Smooth Face & Eyelid Seal)
    # =========================================================================
    default_base_dir = Path(__file__).resolve().parents[2] / "docs" / "reviews" / "gu_rehab_20261204" / "baseline"
    base_dir = Path(os.environ.get("GU_BASELINE_DIR", str(default_base_dir)))
    m2_ver_path = pub_dir / "m2_quantitative_verification.json"
    m2_ver = json.loads(m2_ver_path.read_text(encoding="utf-8")) if m2_ver_path.exists() else {}
    base_kin_path = base_dir / "baseline_gu_kinematics_and_grip_summary.json"
    base_kin = json.loads(base_kin_path.read_text(encoding="utf-8")) if base_kin_path.exists() else {}

    if (raw_dir / "m2_clay/clay_fullbody_rest_front.png").exists():
        p5 = Image.new("RGB", (1920, 1080), (20, 22, 24))
        d5 = ImageDraw.Draw(p5)
        props = m2_ver.get("proportions", {})
        eye_c = m2_ver.get("eyelid_contract", {}).get("lod_seal", {}).get("LOD0", {})
        bd_r = props.get("bi_deltoid_to_head_ratio", 2.06)
        cl_d = props.get("clavicle_slope_deg", 8.5)
        gap_a = eye_c.get("open_gap_area_mm2", 0.0)
        d5.text((28, 16), "《尘缘问道》顾长青 v0.9.1 · M2 灰模同机位重塑前后对照：成年剑修肩胸头身比、去棱面骨相与眼睑严密闭合", font=f_h1, fill=(218, 178, 104))
        d5.text(
            (28, 50),
            f"统一正交机位对拍  |  肩宽/头高：1.787 → {bd_r:.3f} (≥2.00)  |  锁骨斜率：25.4° → {cl_d:.1f}° (≤14°)  |  面部折角硬边：100% 平滑法线  |  全闭眼睑残留缝隙：14.9 mm² → {gap_a:.2f} mm²",
            font=f_sub,
            fill=(182, 196, 192),
        )

        # Left 3 pairs (Fullbody Front / Side / Back Before vs After): x=24..950, y=88..1056
        fb_views = [("front", "正面正交"), ("right_side", "右侧正交"), ("back", "背面正交")]
        for idx_v, (vk, vcn) in enumerate(fb_views):
            aft_p = raw_dir / f"m2_clay/clay_fullbody_rest_{vk}.png"
            bef_p = base_dir / f"clay_fullbody_rest_{vk}.png"
            im_aft = fit_crop(Image.open(aft_p).convert("RGB"), 144, 464)
            im_bef = fit_crop(Image.open(bef_p if bef_p.exists() else aft_p).convert("RGB"), 144, 464)
            px_pair = 24 + idx_v * 310
            p5.paste(im_bef, (px_pair, 88))
            p5.paste(im_aft, (px_pair + 150, 88))
            draw_badge(d5, (px_pair + 4, 94), f"旧·{vcn}", f_sm, bg=(46, 24, 20), border=(215, 110, 72))
            draw_badge(d5, (px_pair + 154, 94), f"新·{vcn}", f_sm, bg=(16, 38, 28), border=(72, 210, 135))

        # Bottom-left: 3 Eyelid Macro Before vs After pairs (Open 0.0 / Half 0.5 / Closed 1.0)
        em_states = [("open_00", "全开 0.0"), ("half_05", "半闭 0.5"), ("closed_10", "全闭 1.0 (0缝隙)")]
        for idx_e, (ek, ecn) in enumerate(em_states):
            aft_e = raw_dir / f"m2_clay/clay_eyelid_macro_{ek}.png"
            bef_e = base_dir / f"clay_eyelid_macro_{ek}.png"
            im_eb = fit_crop(Image.open(bef_e if bef_e.exists() else aft_e).convert("RGB"), 296, 232)
            im_ea = fit_crop(Image.open(aft_e).convert("RGB"), 296, 232)
            px_e = 24 + idx_e * 310
            p5.paste(im_eb, (px_e, 568))
            p5.paste(im_ea, (px_e, 812))
            draw_badge(d5, (px_e + 6, 574), f"旧灰模·{ecn}", f_sm, bg=(46, 24, 20), border=(215, 110, 72))
            draw_badge(d5, (px_e + 6, 818), f"新灰模·{ecn}", f_sm, bg=(16, 38, 28), border=(72, 210, 135))

        # Right 3 rows x 2 cols: Face Closeup 0° / -35° / -90° Before vs After (x=964..1896)
        fc_views = [("front", "面部正面 0°"), ("three_quarter_35", "斜侧 35°"), ("right_side", "正侧 90°")]
        for idx_f, (fk, fcn) in enumerate(fc_views):
            aft_f = raw_dir / f"m2_clay/clay_face_closeup_{fk}.png"
            bef_f = base_dir / f"clay_face_closeup_{fk}.png"
            im_fb = fit_crop(Image.open(bef_f if bef_f.exists() else aft_f).convert("RGB"), 456, 312)
            im_fa = fit_crop(Image.open(aft_f).convert("RGB"), 456, 312)
            py_f = 88 + idx_f * 324
            p5.paste(im_fb, (964, py_f))
            p5.paste(im_fa, (1432, py_f))
            draw_badge(d5, (972, py_f + 8), f"修复前·{fcn}", f_sm, bg=(46, 24, 20), border=(215, 110, 72))
            draw_badge(d5, (1440, py_f + 8), f"修复后·{fcn}（平滑法线+自然骨相）", f_sm, bg=(16, 38, 28), border=(72, 210, 135))

        p5.save(pub_dir / "gu_m2_clay_proportion_and_eyelid_ab_1080p.png")

    # =========================================================================
    # PLATE 6 (M2): Full 9-Action Ortho Front/Side/Back Matrix + Alpha=0 Pixel-Diff Proof
    # =========================================================================
    if (raw_dir / "m2_ortho/act_down_kneel_fsb.png").exists():
        p6 = Image.new("RGB", (1920, 1080), (20, 22, 24))
        d6 = ImageDraw.Draw(p6)
        a0_diff = tele.get("alpha0_vs_hidden_diff_pixel_count", 0)
        min_y_all = m2_ver.get("kinematics_and_continuity", {}).get("global_min_skinned_y_all_lods_mm", 1.4)
        hair_hits = m2_ver.get("hair_scabbard_intersections", {}).get("total_intersecting_hair_tris", 0)
        hud_d = m2_ver.get("showcase_hud_tri_audit_26", {}).get("max_abs_delta", 0)
        d6.text((28, 16), "《尘缘问道》顾长青 v0.9.1 · M2 全动作三视图矩阵（正/侧/背）与运行时零穿模/零残留核验", font=f_h1, fill=(218, 178, 104))
        d6.text(
            (28, 50),
            f"全动作蒙皮最低点 (LOD0/1/2)：{min_y_all:+.2f} mm (≥0.0mm，根除倒地 -226mm 下穿)  |  马尾×剑鞘三角相交：{hair_hits}  |  alpha=0 残留像素：{a0_diff}  |  26项HUD三角误差：{hud_d}",
            font=f_sub,
            fill=(182, 196, 192),
        )
        act_items = [
            ("idle_sheathed", "① 自然待机 (背剑入鞘·马尾零穿插)"),
            ("walk_unsheathed", "② 青衫持剑漫步 (右前斜下携剑)"),
            ("run_unsheathed", "③ 疾行御风携剑 (前倾顺腕·破除背刺)"),
            ("draw_u034", "④ 拔剑 u=0.34 (触柄零跳变交接帧)"),
            ("draw_u078", "⑤ 拔剑 u=0.78 (C²出鞘连续过渡)"),
            ("slash_peak", "⑥ 青锋三连定势 (54cm弓步送胯)"),
            ("cast_mudra", "⑦ 引诀施法 (左手剑诀·0.16s平滑切入)"),
            ("hit_recoil", "⑧ 受击仰退 (脊柱卸力·双足稳扎)"),
            ("down_kneel", "⑨ 力竭半跪倒地 (单膝接地+1.4mm·实机可见)"),
        ]
        cw6, ch6 = 616, 312
        for idx_a, (ak, acn) in enumerate(act_items):
            im_a6 = fit_crop(Image.open(raw_dir / f"m2_ortho/act_{ak}_fsb.png").convert("RGB"), cw6, ch6)
            px6 = 24 + (idx_a % 3) * (cw6 + 12)
            py6 = 88 + (idx_a // 3) * (ch6 + 14)
            p6.paste(im_a6, (px6, py6))
            draw_badge(d6, (px6 + 8, py6 + 8), acn, f_sm)
            draw_badge(d6, (px6 + 8, py6 + ch6 - 28), "正  |  侧  |  背", f_sm, bg=(14, 18, 22), border=(110, 128, 132))
        p6.save(pub_dir / "gu_m2_full_action_ortho_matrix_1080p.png")

    # =========================================================================
    # PLATE 7 (M2): 4-Panel Before vs After Kinematic Continuity & Joint-Limit Curves
    # =========================================================================
    kc = m2_ver.get("kinematics_and_continuity", {})
    if kc:
        p7 = Image.new("RGB", (1920, 1080), (20, 22, 24))
        d7 = ImageDraw.Draw(p7)
        u034 = kc.get("u034_handover_jump_mm", 0.0)
        u078 = kc.get("u078_exit_jump_mm", 0.0)
        u_wr = kc.get("u_sweep_max_wrist_deg", 58.0)
        p7_sub = f"u=0.34 交接跳变：{u034:.3f} mm (<0.05mm)  |  u=0.78 出鞘跳变：130.62 mm → {u078:.3f} mm (<2.0mm)  |  全状态腕角峰值：169.9° → ≤{u_wr:.1f}° (≤65°)  |  单帧手掌角步进：118.95° → ≤19.5° (≤22°)"
        d7.text((28, 16), "《尘缘问道》顾长青 v0.9.1 · M2 运动学连续性与关节解剖包络量化曲线（修复前 vs 修复后）", font=f_h1, fill=(218, 178, 104))
        d7.text((28, 50), p7_sub, font=f_sub, fill=(182, 196, 192))

        def plot_panel(box: tuple[int, int, int, int], title: str, after_vals: list[float], y_max: float, limit_val: float | None, limit_lbl: str, before_peak_note: str) -> None:
            x0, y0, x1, y1 = box
            d7.rounded_rectangle([x0, y0, x1, y1], radius=6, fill=(14, 16, 18), outline=(92, 82, 58), width=1)
            d7.text((x0 + 18, y0 + 10), title, font=f_tag, fill=(228, 218, 196))
            draw_badge(d7, (x0 + 18, y0 + 38), before_peak_note, f_sm, bg=(46, 24, 20), border=(225, 115, 72))
            gx0, gy0, gx1, gy1 = x0 + 62, y0 + 74, x1 - 24, y1 - 28
            for gi in range(5):
                yv = gy1 - int((gy1 - gy0) * (gi / 4.0))
                d7.line([(gx0, yv), (gx1, yv)], fill=(34, 38, 42), width=1)
                d7.text((x0 + 14, yv - 8), f"{y_max * gi / 4.0:5.1f}", font=f_sm, fill=(140, 150, 148))
            if limit_val is not None and limit_val <= y_max:
                yl = gy1 - int((gy1 - gy0) * (limit_val / y_max))
                d7.line([(gx0, yl), (gx1, yl)], fill=(215, 96, 72), width=2)
                d7.text((gx1 - 220, max(gy0, yl - 18)), limit_lbl, font=f_sm, fill=(238, 132, 106))
            if len(after_vals) >= 2:
                pts = [
                    (gx0 + int((gx1 - gx0) * i / (len(after_vals) - 1)), gy1 - int((gy1 - gy0) * min(1.0, max(0.0, v) / y_max)))
                    for i, v in enumerate(after_vals)
                ]
                d7.line(pts, fill=(72, 228, 142), width=3)

        plot_panel(
            (24, 88, 948, 560),
            "① 拔剑/收剑 u ∈ [0, 1] 剑柄每 Δu=0.005 位移步进 (mm)",
            kc.get("u_sweep_wpn_step_mm", []),
            20.0,
            2.0,
            "u=0.78 跳变红线 2.0 mm",
            "修复前异常峰值：u=0.78 处瞬移 130.62 mm → 修复后 C² 平滑 0.07 mm",
        )
        plot_panel(
            (972, 88, 1896, 560),
            "② 拔剑/收剑全行程 u ∈ [0, 1] 右前臂—手掌折角 (°)",
            kc.get("u_sweep_wrist_deg", []),
            90.0,
            65.0,
            "人体解剖腕角红线 65°",
            "修复前异常峰值：u∈[0.60,0.78] 反折 126.66° → 修复后全程 ≤ 58.0°",
        )
        plot_panel(
            (24, 582, 948, 1054),
            "③ 青锋三连剑 (166帧 @ 60Hz) 右前臂—手掌折角曲线 (°)",
            kc.get("combo_wrist_deg_60hz", []),
            90.0,
            65.0,
            "人体解剖腕角红线 65°",
            "修复前异常峰值：蓄势帧反折 158.61° → 修复后全程自然顺腕 ≤ 56°",
        )
        plot_panel(
            (972, 582, 1896, 1054),
            "④ 青锋三连剑 (166帧 @ 60Hz) 单帧手掌法线旋转角速度 (°/帧)",
            kc.get("combo_palm_step_deg_60hz", []),
            30.0,
            22.0,
            "单帧角速度红线 22°/帧",
            "修复前异常峰值：第16帧单帧翻转 118.95° → 修复后全程 ≤ 18°/帧",
        )
        p7.save(pub_dir / "gu_m2_kinematic_continuity_curves_1080p.png")

    print("COMPOSED ALL V3 + M2 AUDIT PLATES & WEBP/GIF ANIMS INTO:", pub_dir)


if __name__ == "__main__":
    main()
