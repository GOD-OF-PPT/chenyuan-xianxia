#!/usr/bin/env python3
"""
Compose Stage 1 1920x1080 comparison plates for Gu Changqing base-mesh evaluation:
1. stage1_v073_vs_mpfb2_3views_1080p.png:
   Three-group side-by-side under identical lighting & camera (In-game ~250px, Half-body, Face front/side).
2. stage1_master_ab_overview_1080p.png:
   Side-by-side with visual masters Master A & Master B (400x400 native 1:1) + current live town/cave + 250px ortho pairs.

Strictly factual captions (zero exaggerated claims).
"""
from __future__ import annotations

import argparse
import os
from PIL import Image, ImageDraw, ImageFont


FONT_BOLD_CANDIDATES = [
    "/home/antigravity/GOD-OF-PPT/chenyuan-xianxia/project/assets/fonts/NotoSerifCJKsc-Bold.otf",
    "/usr/share/fonts/opentype/noto/NotoSerifCJK-Bold.ttc",
]
FONT_REG_CANDIDATES = [
    "/home/antigravity/GOD-OF-PPT/chenyuan-xianxia/project/assets/fonts/NotoSerifCJKsc-Regular.otf",
    "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
]


def load_font(paths: list[str], size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for fp in paths:
        if os.path.exists(fp):
            try:
                return ImageFont.truetype(fp, size)
            except Exception:
                pass
    return ImageFont.load_default()


def crop_clamped(img: Image.Image, cx: int, cy: int, w: int, h: int) -> Image.Image:
    x0 = max(0, min(img.width - w, cx - w // 2))
    y0 = max(0, min(img.height - h, cy - h // 2))
    return img.crop((x0, y0, x0 + w, y0 + h))


def fit_center_crop(img: Image.Image, target_w: int, target_h: int) -> Image.Image:
    src_ratio = img.width / max(1, img.height)
    dst_ratio = target_w / max(1, target_h)
    if src_ratio > dst_ratio:
        new_w = int(round(img.height * dst_ratio))
        x0 = (img.width - new_w) // 2
        cropped = img.crop((x0, 0, x0 + new_w, img.height))
    else:
        new_h = int(round(img.width / dst_ratio))
        y0 = (img.height - new_h) // 2
        cropped = img.crop((0, y0, img.width, y0 + new_h))
    if cropped.size != (target_w, target_h):
        return cropped.resize((target_w, target_h), Image.Resampling.BICUBIC)
    return cropped


def draw_badge(draw: ImageDraw.ImageDraw, x: int, y: int, text: str, font: ImageFont.ImageFont, bg=(26, 32, 34), fg=(232, 224, 206)) -> None:
    bbox = draw.textbbox((0, 0), text, font=font)
    tw = bbox[2] - bbox[0]
    th = bbox[3] - bbox[1]
    draw.rectangle([x, y, x + tw + 16, y + th + 10], fill=bg, outline=(112, 124, 118), width=1)
    draw.text((x + 8, y + 4), text, font=font, fill=fg)


def build_plate_3views(raw_dir: str, master_a: Image.Image, out_path: str) -> None:
    f_h1 = load_font(FONT_BOLD_CANDIDATES, 21)
    f_sub = load_font(FONT_REG_CANDIDATES, 14)
    f_sec = load_font(FONT_BOLD_CANDIDATES, 16)
    f_lbl = load_font(FONT_BOLD_CANDIDATES, 14)
    f_note = load_font(FONT_REG_CANDIDATES, 13)

    canvas = Image.new("RGB", (1920, 1080), (20, 24, 26))
    draw = ImageDraw.Draw(canvas)

    # Header
    draw.rectangle([18, 12, 1902, 72], fill=(28, 34, 36), outline=(96, 110, 104), width=1)
    draw.text(
        (32, 18),
        "阶段 1 底模对比验证 · 顾长青 v0.7.3（Python 公式手捏） vs MPFB2 成年男性底模（清瘦少年剑客体型）",
        font=f_h1,
        fill=(234, 226, 208),
    )
    draw.text(
        (32, 46),
        "渲染条件一致：Godot 4.3 gl_compatibility (opengl3) · 同一左上 40° 暖主光 + 地面反弹光 + 同参数材质 · 三组机位（实机 ~250px / 半身 / 面部正侧）",
        font=f_sub,
        fill=(168, 180, 174),
    )

    ig_v073 = Image.open(os.path.join(raw_dir, "ingame_250px_peaceful_v073.png")).convert("RGB")
    ig_mpfb = Image.open(os.path.join(raw_dir, "ingame_250px_peaceful_mpfb2.png")).convert("RGB")
    hb_v073 = Image.open(os.path.join(raw_dir, "halfbody_20deg_v073.png")).convert("RGB")
    hb_mpfb = Image.open(os.path.join(raw_dir, "halfbody_20deg_mpfb2.png")).convert("RGB")
    ff_v073 = Image.open(os.path.join(raw_dir, "face_front_6deg_v073.png")).convert("RGB")
    ff_mpfb = Image.open(os.path.join(raw_dir, "face_front_6deg_mpfb2.png")).convert("RGB")
    fs_v073 = Image.open(os.path.join(raw_dir, "face_side_48deg_v073.png")).convert("RGB")
    fs_mpfb = Image.open(os.path.join(raw_dir, "face_side_48deg_mpfb2.png")).convert("RGB")

    # ==================== COLUMN 1: 实机视角 (~250 px) ====================
    c1_x, c1_y, c1_w, c1_h = 18, 84, 594, 980
    draw.rectangle([c1_x, c1_y, c1_x + c1_w, c1_y + c1_h], fill=(26, 31, 33), outline=(84, 98, 92), width=1)
    draw.rectangle([c1_x, c1_y, c1_x + c1_w, c1_y + 36], fill=(36, 45, 47))
    draw.text((c1_x + 12, c1_y + 8), "① 实机视角（35° 正交俯视 · 原生 1:1 角色高度 ≈ 250 px）", font=f_sec, fill=(234, 224, 202))

    # Three 184x340 native 1:1 strips: Master A | v0.7.3 | MPFB2
    strip_w, strip_h = 184, 340
    m_strip = crop_clamped(master_a, 742, 706, strip_w, strip_h)
    v_strip = crop_clamped(ig_v073, 200, 202, strip_w, strip_h)
    p_strip = crop_clamped(ig_mpfb, 200, 202, strip_w, strip_h)

    strips = [
        (m_strip, "母版 Master A (1:1)"),
        (v_strip, "v0.7.3 手捏 (1:1)"),
        (p_strip, "MPFB2 底模 (1:1)"),
    ]
    for idx, (s_img, s_lbl) in enumerate(strips):
        sx = c1_x + 12 + idx * (strip_w + 9)
        sy = c1_y + 48
        canvas.paste(s_img, (sx, sy))
        draw.rectangle([sx - 1, sy - 1, sx + strip_w, sy + strip_h], outline=(108, 120, 114), width=1)
        # 250px height reference ruler on right edge of each strip (feet ~ y+298, head ~ y+48)
        rx = sx + strip_w - 8
        draw.line([(rx, sy + 46), (rx, sy + 296)], fill=(214, 184, 116), width=1)
        draw.line([(rx - 4, sy + 46), (rx + 2, sy + 46)], fill=(214, 184, 116), width=1)
        draw.line([(rx - 4, sy + 296), (rx + 2, sy + 296)], fill=(214, 184, 116), width=1)
        draw.rectangle([sx, sy + strip_h + 4, sx + strip_w, sy + strip_h + 30], fill=(32, 38, 40))
        draw.text((sx + 6, sy + strip_h + 8), s_lbl, font=f_note, fill=(220, 214, 198))

    # Lower half of Col 1: 2x Nearest Loupe of upper body + head at 250px resolution
    loupe_y = c1_y + 432
    draw.text((c1_x + 12, loupe_y), "实机 250px 原图 2.0× 最近邻像素放大（核验远景头肩比例与轮廓）：", font=f_lbl, fill=(212, 206, 188))
    lw, lh = 184, 416
    m_l2 = crop_clamped(master_a, 742, 655, lw // 2, lh // 2).resize((lw, lh), Image.Resampling.NEAREST)
    v_l2 = crop_clamped(ig_v073, 200, 156, lw // 2, lh // 2).resize((lw, lh), Image.Resampling.NEAREST)
    p_l2 = crop_clamped(ig_mpfb, 200, 156, lw // 2, lh // 2).resize((lw, lh), Image.Resampling.NEAREST)
    for idx, (l_img, l_lbl) in enumerate([(m_l2, "母版 2× 像素"), (v_l2, "v0.7.3 2× 像素"), (p_l2, "MPFB2 2× 像素")]):
        sx = c1_x + 12 + idx * (lw + 9)
        sy = loupe_y + 26
        canvas.paste(l_img, (sx, sy))
        draw.rectangle([sx - 1, sy - 1, sx + lw, sy + lh], outline=(98, 110, 104), width=1)
        draw_badge(draw, sx + 6, sy + 6, l_lbl, f_note)

    draw.text(
        (c1_x + 12, c1_y + 886),
        "实机视角观察：\n• v0.7.3 双臂向两侧硬撑约 30°，下摆呈直筒；当前实机镜头下仅约 105px 高。\n• MPFB2 53 骨骼自然垂臂贴身，肩颈与腿部比例协调；目前为光头裸底模，尚未加发髻与交领袍。",
        font=f_note,
        fill=(186, 196, 190),
    )

    # ==================== COLUMN 2: 半身视角 ====================
    c2_x, c2_y, c2_w, c2_h = 626, 84, 628, 980
    draw.rectangle([c2_x, c2_y, c2_x + c2_w, c2_y + c2_h], fill=(26, 31, 33), outline=(84, 98, 92), width=1)
    draw.rectangle([c2_x, c2_y, c2_x + c2_w, c2_y + 36], fill=(36, 45, 47))
    draw.text((c2_x + 12, c2_y + 8), "② 半身视角（偏航 20° · FOV 21.5° 同机位同灯光并排）", font=f_sec, fill=(234, 224, 202))

    hw, hh = 296, 760
    hb_v_crop = fit_center_crop(hb_v073, hw, hh)
    hb_p_crop = fit_center_crop(hb_mpfb, hw, hh)
    for idx, (h_img, h_lbl) in enumerate([
        (hb_v_crop, "v0.7.3 顾长青（公式手捏 · 45.8万三角面）"),
        (hb_p_crop, "MPFB2 清瘦少年剑客底模（10.8万三角面）"),
    ]):
        hx = c2_x + 12 + idx * (hw + 12)
        hy = c2_y + 48
        canvas.paste(h_img, (hx, hy))
        draw.rectangle([hx - 1, hy - 1, hx + hw, hy + hh], outline=(108, 120, 114), width=1)
        draw.rectangle([hx, hy + hh + 4, hx + hw, hy + hh + 32], fill=(32, 38, 40))
        draw.text((hx + 8, hy + hh + 9), h_lbl, font=f_note, fill=(224, 218, 202))

    draw.text(
        (c2_x + 12, c2_y + 854),
        "半身形体观察：\n• 改进处：MPFB2 的斜方肌—锁骨—三角肌—前臂—手腕过渡连贯，五指长度与掌弓比例自然；\n  消除了 v0.7.3 躯干圆筒感、外撑充气袖管与缩水僵硬手掌。\n• 待补处：MPFB2 默认头身比偏写实（约 7.5 头身），阶段 3 需略微放大头手比例并穿戴宋明交领剑袍。",
        font=f_note,
        fill=(186, 196, 190),
    )

    # ==================== COLUMN 3: 面部视角（正颜 + 侧颜） ====================
    c3_x, c3_y, c3_w, c3_h = 1268, 84, 634, 980
    draw.rectangle([c3_x, c3_y, c3_x + c3_w, c3_y + c3_h], fill=(26, 31, 33), outline=(84, 98, 92), width=1)
    draw.rectangle([c3_x, c3_y, c3_x + c3_w, c3_y + 36], fill=(36, 45, 47))
    draw.text((c3_x + 12, c3_y + 8), "③ 面部特写（上排正微偏 6° / 下排侧偏 48° · 同机位同灯光）", font=f_sec, fill=(234, 224, 202))

    fw, fh = 298, 376
    face_grid = [
        (0, 0, fit_center_crop(ff_v073, fw, fh), "v0.7.3 正颜 6°（公式捏脸）"),
        (1, 0, fit_center_crop(ff_mpfb, fw, fh), "MPFB2 正颜 6°（东亚青年底模）"),
        (0, 1, fit_center_crop(fs_v073, fw, fh), "v0.7.3 侧颜 48°（耳廓/鼻翼/下睑）"),
        (1, 1, fit_center_crop(fs_mpfb, fw, fh), "MPFB2 侧颜 48°（颅颌面与外耳廓）"),
    ]
    for col_i, row_i, f_img, f_cap in face_grid:
        fx = c3_x + 12 + col_i * (fw + 14)
        fy = c3_y + 48 + row_i * (fh + 38)
        canvas.paste(f_img, (fx, fy))
        draw.rectangle([fx - 1, fy - 1, fx + fw, fy + fh], outline=(108, 120, 114), width=1)
        draw.rectangle([fx, fy + fh + 2, fx + fw, fy + fh + 28], fill=(32, 38, 40))
        draw.text((fx + 8, fy + fh + 6), f_cap, font=f_note, fill=(224, 218, 202))

    draw.text(
        (c3_x + 12, c3_y + 876),
        "面部结构观察：\n• 改进处：MPFB2 眼睑紧贴眼球无灰边，鼻梁—鼻翼—人中—口裂—下颌角与外耳轮结构完整。\n• 仍不足处：写实底模眼裂偏窄、高光偏软，缺剑眉、发际线与面部 SDF 硬边光影（需阶段 3 NPR 解决）。",
        font=f_note,
        fill=(186, 196, 190),
    )

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    canvas.save(out_path, optimize=True)
    print("Saved Stage 1 3-views plate ->", out_path)


def build_plate_master_ab(raw_dir: str, baseline_dir: str, master_a: Image.Image, master_b: Image.Image, out_path: str) -> None:
    f_h1 = load_font(FONT_BOLD_CANDIDATES, 21)
    f_sub = load_font(FONT_REG_CANDIDATES, 14)
    f_sec = load_font(FONT_BOLD_CANDIDATES, 15)
    f_note = load_font(FONT_REG_CANDIDATES, 13)

    canvas = Image.new("RGB", (1920, 1080), (20, 24, 26))
    draw = ImageDraw.Draw(canvas)

    draw.rectangle([18, 12, 1902, 72], fill=(28, 34, 36), outline=(96, 110, 104), width=1)
    draw.text(
        (32, 18),
        "阶段 1 母版同视角 1:1 对照总览 · Master A（听雨镇和平态） & Master B（苍木古窟拔剑态）",
        font=f_h1,
        fill=(234, 226, 208),
    )
    draw.text(
        (32, 46),
        "全部采用 400×400 零缩放原生像素并排：对比视觉母版、现有实机画面、v0.7.3（250px 同视角）与 MPFB2 底模（250px 同视角）",
        font=f_sub,
        fill=(168, 180, 174),
    )

    live_town = Image.open(os.path.join(baseline_dir, "live_town.png")).convert("RGB")
    live_cave = Image.open(os.path.join(baseline_dir, "live_cave.png")).convert("RGB")
    ig_p_v073 = Image.open(os.path.join(raw_dir, "ingame_250px_peaceful_v073.png")).convert("RGB")
    ig_p_mpfb = Image.open(os.path.join(raw_dir, "ingame_250px_peaceful_mpfb2.png")).convert("RGB")
    ig_c_v073 = Image.open(os.path.join(raw_dir, "ingame_250px_combat_v073.png")).convert("RGB")
    ig_c_mpfb = Image.open(os.path.join(raw_dir, "ingame_250px_combat_mpfb2.png")).convert("RGB")

    row_configs = [
        (
            88,
            [
                (crop_clamped(master_a, 780, 705, 400, 400), "① 母版 Master A · 听雨镇（角色 ≈ 250px）"),
                (crop_clamped(live_town, 835, 450, 400, 400), "② 现有实机 Live Town（角色仅 ≈ 105px）"),
                (ig_p_v073, "③ v0.7.3 手捏（同 35° 俯角放大至 250px）"),
                (ig_p_mpfb, "④ MPFB2 底模（同 35° 俯角 250px 和平立姿）"),
            ],
        ),
        (
            568,
            [
                (crop_clamped(master_b, 875, 485, 400, 400), "⑤ 母版 Master B · 苍木古窟（拔剑弓步）"),
                (crop_clamped(live_cave, 1485, 435, 400, 400), "⑥ 现有实机 Live Cave（角色偏小）"),
                (ig_c_v073, "⑦ v0.7.3 手捏（同 35° 俯角出鞘弓步）"),
                (ig_c_mpfb, "⑧ MPFB2 底模（53 骨骼驱动出鞘弓步姿态）"),
            ],
        ),
    ]

    for ry, items in row_configs:
        for idx, (img400, cap) in enumerate(items):
            px = 20 + idx * 420
            canvas.paste(img400, (px, ry))
            draw.rectangle([px - 1, ry - 1, px + 400, ry + 400], outline=(106, 120, 112), width=1)
            draw.rectangle([px, ry + 404, px + 400, ry + 436], fill=(30, 36, 38), outline=(74, 86, 82), width=1)
            draw.text((px + 8, ry + 410), cap, font=f_note, fill=(224, 218, 202))

    # Right narrow summary column (x = 1700 .. 1902)
    sx0, sx1 = 1700, 1902
    draw.rectangle([sx0, 88, sx1, 1004], fill=(27, 33, 35), outline=(92, 106, 100), width=1)
    draw.rectangle([sx0, 88, sx1, 126], fill=(38, 48, 50))
    draw.text((sx0 + 12, 97), "底模路线选型要点", font=f_sec, fill=(236, 226, 204))

    summary_lines = [
        "【A. MPFB2 底模】",
        "• 许可证：素材 CC0",
        "• 管线：Blender 4.2",
        "  无界面脚本直出",
        "• 优点：人体与骨相",
        "  结构扎实，自带 53",
        "  骨骼与五指关节，",
        "  气质贴近写实武侠",
        "• 缺点：偏写实且无",
        "  现成古装/发丝，需",
        "  阶段 3 做比例风格",
        "  化、建模服饰发髻",
        "  并配 NPR 着色器",
        "",
        "【B. VRoid 底模】",
        "• 优点：自带二次元",
        "  大眼脸型、表情键",
        "  与发丝卡片",
        "• 缺点：仅 Win/Mac",
        "  GUI 需您手动导出",
        "  VRM；二次元幼态感",
        "  较重，需改宋明剑",
        "  客气质与交领衣袍",
    ]
    ty = 140
    for ln in summary_lines:
        is_hdr = ln.startswith("【")
        draw.text(
            (sx0 + 10, ty),
            ln,
            font=f_sec if is_hdr else f_note,
            fill=(230, 214, 174) if is_hdr else (190, 200, 194),
        )
        ty += 31 if is_hdr else 26

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    canvas.save(out_path, optimize=True)
    print("Saved Stage 1 Master A/B overview plate ->", out_path)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--raw-dir", required=True)
    ap.add_argument("--baseline-dir", required=True)
    ap.add_argument("--out-dir", required=True)
    args = ap.parse_args()

    repo = "/home/antigravity/GOD-OF-PPT/chenyuan-xianxia"
    master_a = Image.open(os.path.join(repo, "docs/reviews/gate3_masters/master_a_tingyu_town.png")).convert("RGB")
    master_b = Image.open(os.path.join(repo, "docs/reviews/gate3_masters/master_b_cangmu_rtwp.png")).convert("RGB")

    build_plate_3views(
        args.raw_dir,
        master_a,
        os.path.join(args.out_dir, "stage1_v073_vs_mpfb2_3views_1080p.png"),
    )
    build_plate_master_ab(
        args.raw_dir,
        args.baseline_dir,
        master_a,
        master_b,
        os.path.join(args.out_dir, "stage1_master_ab_overview_1080p.png"),
    )


if __name__ == "__main__":
    main()
