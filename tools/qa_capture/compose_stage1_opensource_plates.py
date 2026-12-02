#!/usr/bin/env python3
"""
Compose Stage 1 1920x1080 comparison plates for Open-Source Realistic Wuxia Gu Changqing candidate:
1. stage1_v073_vs_opensource_wuxia_3views_1080p.png:
   Three-group side-by-side under identical Godot 4.3 gl_compatibility lighting & cameras
   (In-game ~250px 1:1 + 2x pixel loupe, Half-body 20 deg, Face 6 deg & 48 deg).
2. stage1_master_ab_opensource_overview_1080p.png:
   400x400 native 1:1 comparison across Master A & B, current live town/cave, v0.7.3,
   and Open-Source Realistic Wuxia candidate (peaceful sheathed & combat sword-drawn).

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


def draw_badge(
    draw: ImageDraw.ImageDraw,
    x: int,
    y: int,
    text: str,
    font: ImageFont.ImageFont,
    bg=(26, 32, 34),
    fg=(232, 224, 206),
) -> None:
    bbox = draw.textbbox((0, 0), text, font=font)
    tw = bbox[2] - bbox[0]
    th = bbox[3] - bbox[1]
    draw.rectangle([x, y, x + tw + 16, y + th + 10], fill=bg, outline=(112, 124, 118), width=1)
    draw.text((x + 8, y + 4), text, font=font, fill=fg)


def build_plate_3views(v073_dir: str, os_dir: str, master_a: Image.Image, out_path: str) -> None:
    f_h1 = load_font(FONT_BOLD_CANDIDATES, 21)
    f_sub = load_font(FONT_REG_CANDIDATES, 14)
    f_sec = load_font(FONT_BOLD_CANDIDATES, 16)
    f_lbl = load_font(FONT_BOLD_CANDIDATES, 14)
    f_note = load_font(FONT_REG_CANDIDATES, 13)

    canvas = Image.new("RGB", (1920, 1080), (20, 24, 26))
    draw = ImageDraw.Draw(canvas)

    draw.rectangle([18, 12, 1902, 72], fill=(28, 34, 36), outline=(96, 110, 104), width=1)
    draw.text(
        (32, 18),
        "阶段 1 开源写实武侠方案对比验证 · 顾长青 v0.7.3（Python 公式手捏） vs 开源 CC-BY 4.0 / CC0 写实武侠组装样片",
        font=f_h1,
        fill=(234, 226, 208),
    )
    draw.text(
        (32, 46),
        "渲染条件一致：Godot 4.3 gl_compatibility (opengl3) · 同一左上 40° 暖主光 + 地面反弹光 · 三组同机位（实机 ~250px / 半身 20° / 面部正侧）",
        font=f_sub,
        fill=(168, 180, 174),
    )

    ig_v073 = Image.open(os.path.join(v073_dir, "ingame_250px_peaceful_v073.png")).convert("RGB")
    ig_os = Image.open(os.path.join(os_dir, "ingame_250px_peaceful_os.png")).convert("RGB")
    hb_v073 = Image.open(os.path.join(v073_dir, "halfbody_20deg_v073.png")).convert("RGB")
    hb_os = Image.open(os.path.join(os_dir, "halfbody_20deg_os.png")).convert("RGB")
    ff_v073 = Image.open(os.path.join(v073_dir, "face_front_6deg_v073.png")).convert("RGB")
    ff_os = Image.open(os.path.join(os_dir, "face_front_6deg_os.png")).convert("RGB")
    fs_v073 = Image.open(os.path.join(v073_dir, "face_side_48deg_v073.png")).convert("RGB")
    fs_os = Image.open(os.path.join(os_dir, "face_side_48deg_os.png")).convert("RGB")

    # ==================== COLUMN 1: 实机视角 (~250 px) ====================
    c1_x, c1_y, c1_w, c1_h = 18, 84, 594, 980
    draw.rectangle([c1_x, c1_y, c1_x + c1_w, c1_y + c1_h], fill=(26, 31, 33), outline=(84, 98, 92), width=1)
    draw.rectangle([c1_x, c1_y, c1_x + c1_w, c1_y + 36], fill=(36, 45, 47))
    draw.text((c1_x + 12, c1_y + 8), "① 实机视角（35° 正交俯视 · 原生 1:1 角色高度 ≈ 250 px）", font=f_sec, fill=(234, 224, 202))

    strip_w, strip_h = 184, 340
    m_strip = crop_clamped(master_a, 742, 706, strip_w, strip_h)
    v_strip = crop_clamped(ig_v073, 200, 202, strip_w, strip_h)
    o_strip = crop_clamped(ig_os, 200, 202, strip_w, strip_h)

    strips = [
        (m_strip, "母版 Master A (1:1)"),
        (v_strip, "v0.7.3 公式手捏 (1:1)"),
        (o_strip, "开源写实武侠候选 (1:1)"),
    ]
    for idx, (s_img, s_lbl) in enumerate(strips):
        sx = c1_x + 12 + idx * (strip_w + 9)
        sy = c1_y + 48
        canvas.paste(s_img, (sx, sy))
        draw.rectangle([sx - 1, sy - 1, sx + strip_w, sy + strip_h], outline=(108, 120, 114), width=1)
        rx = sx + strip_w - 8
        draw.line([(rx, sy + 46), (rx, sy + 296)], fill=(214, 184, 116), width=1)
        draw.line([(rx - 4, sy + 46), (rx + 2, sy + 46)], fill=(214, 184, 116), width=1)
        draw.line([(rx - 4, sy + 296), (rx + 2, sy + 296)], fill=(214, 184, 116), width=1)
        draw.rectangle([sx, sy + strip_h + 4, sx + strip_w, sy + strip_h + 30], fill=(32, 38, 40))
        draw.text((sx + 6, sy + strip_h + 8), s_lbl, font=f_note, fill=(220, 214, 198))

    loupe_y = c1_y + 432
    draw.text((c1_x + 12, loupe_y), "实机 250px 原图 2.0× 最近邻像素放大（核验衣袍垂坠、护腕与负剑轮廓）：", font=f_lbl, fill=(212, 206, 188))
    lw, lh = 184, 416
    m_l2 = crop_clamped(master_a, 742, 655, lw // 2, lh // 2).resize((lw, lh), Image.Resampling.NEAREST)
    v_l2 = crop_clamped(ig_v073, 200, 156, lw // 2, lh // 2).resize((lw, lh), Image.Resampling.NEAREST)
    o_l2 = crop_clamped(ig_os, 200, 156, lw // 2, lh // 2).resize((lw, lh), Image.Resampling.NEAREST)
    for idx, (l_img, l_lbl) in enumerate([(m_l2, "母版 2× 像素"), (v_l2, "v0.7.3 2× 像素"), (o_l2, "开源武侠 2× 像素")]):
        sx = c1_x + 12 + idx * (lw + 9)
        sy = loupe_y + 26
        canvas.paste(l_img, (sx, sy))
        draw.rectangle([sx - 1, sy - 1, sx + lw, sy + lh], outline=(98, 110, 104), width=1)
        draw_badge(draw, sx + 6, sy + 6, l_lbl, f_note)

    draw.text(
        (c1_x + 12, c1_y + 886),
        "实机视角观察：\n• 改进处：墨青灰交领武袍具备真实布料垂坠褶皱与玄青腰带层次，乌革护腕、皂靴与背负青铜古剑\n  轮廓清晰，双臂自然垂落不再生硬外撑。\n• 待补处：白色中衣内领边缘仍偏薄；腰带与马尾目前为静态/预设骨骼，阶段 3 需接弹簧骨骼。",
        font=f_note,
        fill=(186, 196, 190),
    )

    # ==================== COLUMN 2: 半身视角 ====================
    c2_x, c2_y, c2_w, c2_h = 626, 84, 628, 980
    draw.rectangle([c2_x, c2_y, c2_x + c2_w, c2_y + c2_h], fill=(26, 31, 33), outline=(84, 98, 92), width=1)
    draw.rectangle([c2_x, c2_y, c2_x + c2_w, c2_y + 36], fill=(36, 45, 47))
    draw.text((c2_x + 12, c2_y + 8), "② 半身视角（偏航 20° · FOV 28.5° 同机位同灯光并排）", font=f_sec, fill=(234, 224, 202))

    hw, hh = 296, 760
    hb_v_crop = fit_center_crop(hb_v073, hw, hh)
    hb_o_crop = fit_center_crop(hb_os, hw, hh)
    for idx, (h_img, h_lbl) in enumerate([
        (hb_v_crop, "v0.7.3 顾长青（公式手捏 · 45.8万面）"),
        (hb_o_crop, "开源写实武侠候选（CC-BY 4.0 + CC0 · 8.1万面）"),
    ]):
        hx = c2_x + 12 + idx * (hw + 12)
        hy = c2_y + 48
        canvas.paste(h_img, (hx, hy))
        draw.rectangle([hx - 1, hy - 1, hx + hw, hy + hh], outline=(108, 120, 114), width=1)
        draw.rectangle([hx, hy + hh + 4, hx + hw, hy + hh + 32], fill=(32, 38, 40))
        draw.text((hx + 8, hy + hh + 9), h_lbl, font=f_note, fill=(224, 218, 202))

    draw.text(
        (c2_x + 12, c2_y + 854),
        "半身形体与材质观察：\n• 改进处：采用 Marvelous Designer 布料解算武袍 + Poly Haven CC0 亚麻织物与旧皮革法线贴图，\n  锁骨颈部皮肤、束袖褶皱、五指关节结构真实，面数由 45.8 万降至约 8.1 万。\n• 待补处：中衣白领贴边仍有细碎折面，阶段 3 将重拓扑为干净四边面领边。",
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
        (1, 0, fit_center_crop(ff_os, fw, fh), "开源写实武侠 正颜 6°（1K 皮肤 + 发片）"),
        (0, 1, fit_center_crop(fs_v073, fw, fh), "v0.7.3 侧颜 48°（管状发条/耳鼻）"),
        (1, 1, fit_center_crop(fs_os, fw, fh), "开源写实武侠 侧颜 48°（束发马尾 + 鬓角）"),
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
        "面部与发片观察：\n• 改进处：1K 写实皮肤肌理、鼻翼人中唇形与耳廓自然；1K Alpha 发片取代硬管状头发，瞳孔居中。\n• 仍不足处：原雕刻头模眼型偏细长内敛、眉毛偏淡柔，近景发梢 Alpha 裁切有轻微锯齿，且尚未\n  制作眨眼/神态 BlendShape（阶段 3 补齐剑眉妆容、眨眼形态键与角色着色微调）。",
        font=f_note,
        fill=(186, 196, 190),
    )

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    canvas.save(out_path, optimize=True)
    print("Saved Stage 1 Open-Source 3-views plate ->", out_path)


def build_plate_master_ab(
    v073_dir: str, os_dir: str, baseline_dir: str, master_a: Image.Image, master_b: Image.Image, out_path: str
) -> None:
    f_h1 = load_font(FONT_BOLD_CANDIDATES, 21)
    f_sub = load_font(FONT_REG_CANDIDATES, 14)
    f_sec = load_font(FONT_BOLD_CANDIDATES, 15)
    f_note = load_font(FONT_REG_CANDIDATES, 12)

    canvas = Image.new("RGB", (1920, 1080), (20, 24, 26))
    draw = ImageDraw.Draw(canvas)

    draw.rectangle([18, 12, 1902, 72], fill=(28, 34, 36), outline=(96, 110, 104), width=1)
    draw.text(
        (32, 18),
        "阶段 1 母版同视角 1:1 对照总览 · 开源写实武侠组装方案（听雨镇负剑态 & 苍木古窟拔剑态）",
        font=f_h1,
        fill=(234, 226, 208),
    )
    draw.text(
        (32, 46),
        "全部采用 400×400 零缩放原生像素并排：对比视觉母版、现有实机画面、v0.7.3 手捏模型与开源写实武侠组装候选",
        font=f_sub,
        fill=(168, 180, 174),
    )

    live_town = Image.open(os.path.join(baseline_dir, "live_town.png")).convert("RGB")
    live_cave = Image.open(os.path.join(baseline_dir, "live_cave.png")).convert("RGB")
    ig_p_v073 = Image.open(os.path.join(v073_dir, "ingame_250px_peaceful_v073.png")).convert("RGB")
    ig_p_os = Image.open(os.path.join(os_dir, "ingame_250px_peaceful_os.png")).convert("RGB")
    ig_c_v073 = Image.open(os.path.join(v073_dir, "ingame_250px_combat_v073.png")).convert("RGB")
    ig_c_os = Image.open(os.path.join(os_dir, "ingame_250px_combat_os.png")).convert("RGB")

    row_configs = [
        (
            88,
            [
                (crop_clamped(master_a, 780, 705, 400, 400), "① 母版 Master A · 听雨镇（角色 ≈ 250px）"),
                (crop_clamped(live_town, 835, 450, 400, 400), "② 现有实机 Live Town（角色仅 ≈ 105px）"),
                (ig_p_v073, "③ v0.7.3 公式手捏（同 35° 俯角 250px）"),
                (ig_p_os, "④ 开源写实武侠候选（同 35° 俯角 250px 负剑垂袖）"),
            ],
        ),
        (
            568,
            [
                (crop_clamped(master_b, 875, 485, 400, 400), "⑤ 母版 Master B · 苍木古窟（拔剑弓步）"),
                (crop_clamped(live_cave, 1485, 435, 400, 400), "⑥ 现有实机 Live Cave（角色偏小）"),
                (ig_c_v073, "⑦ v0.7.3 公式手捏（同 35° 俯角出鞘弓步）"),
                (ig_c_os, "⑧ 开源写实武侠候选（出鞘弓步 · 青铜菱纹古剑）"),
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

    sx0, sx1 = 1700, 1902
    draw.rectangle([sx0, 88, sx1, 1004], fill=(27, 33, 35), outline=(92, 106, 100), width=1)
    draw.rectangle([sx0, 88, sx1, 126], fill=(38, 48, 50))
    draw.text((sx0 + 10, 97), "开源资产来源与许可", font=f_sec, fill=(236, 226, 204))

    summary_lines = [
        "【全部商用合规开源】",
        "1. 头手与 1K 皮肤",
        "   Monk (creator4241)",
        "   许可证：CC-BY 4.0",
        "2. 交领武袍与束腰带",
        "   Samurai (brand_onart)",
        "   MD 布料解算褶皱",
        "   许可证：CC-BY 4.0",
        "3. 束发马尾 1K 发片",
        "   Ray II (ChamberSu1996)",
        "   许可证：CC-BY 4.0",
        "4. 乌革长靴 (皂靴)",
        "   Kirza Boots (unwave)",
        "   许可证：CC-BY 4.0",
        "5. 青铜菱纹剑与剑鞘",
        "   Ancient Chinese Sword",
        "   (Johanes Chendra)",
        "   许可证：CC-BY 4.0",
        "6. 亚麻与皮革 PBR",
        "   Poly Haven 扫描贴图",
        "   许可证：CC0 1.0",
        "7. 骨骼动作重定向",
        "   blender-kiln / Kimodo",
        "   Apache-2.0 / NVIDIA",
        "",
        "【阶段 1 验收决策】",
        "• 确认该开源写实武侠",
        "  基底后，先进入阶段 2",
        "  更新美术与技术文档，",
        "  阶段 3 正式入库并补齐",
        "  眨眼/飘带/材质调优。",
    ]
    ty = 138
    for line in summary_lines:
        is_hdr = line.startswith("【")
        col = (228, 204, 146) if is_hdr else (188, 198, 192)
        draw.text((sx0 + 10, ty), line, font=f_note, fill=col)
        ty += 26 if line else 12

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    canvas.save(out_path, optimize=True)
    print("Saved Stage 1 Open-Source Master A/B plate ->", out_path)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--v073-dir", required=True)
    parser.add_argument("--os-dir", required=True)
    parser.add_argument("--baseline-dir", required=True)
    parser.add_argument("--masters-dir", required=True)
    parser.add_argument("--out-dir", required=True)
    args = parser.parse_args()

    master_a = Image.open(os.path.join(args.masters_dir, "master_a_tingyu_town.png")).convert("RGB")
    master_b = Image.open(os.path.join(args.masters_dir, "master_b_cangmu_rtwp.png")).convert("RGB")

    build_plate_3views(
        args.v073_dir,
        args.os_dir,
        master_a,
        os.path.join(args.out_dir, "stage1_v073_vs_opensource_wuxia_3views_1080p.png"),
    )
    build_plate_master_ab(
        args.v073_dir,
        args.os_dir,
        args.baseline_dir,
        master_a,
        master_b,
        os.path.join(args.out_dir, "stage1_master_ab_opensource_overview_1080p.png"),
    )


if __name__ == "__main__":
    main()
