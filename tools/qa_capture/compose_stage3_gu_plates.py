#!/usr/bin/env python3
"""Compose two 1920x1080 Stage 3 verification plates for protagonist Gu Changqing (strictly factual captions per AGENTS.md & AB-13):
1. stage3_gu_5views_and_details_1080p.png: Raw PR #46 vs Stage 3 Final across in-game 35° (~250px), half-body 20°, face front/side, back scabbard, and 5-finger sword grip.
2. stage3_master_ab_live_1080p.png: Master A (Tingyu Town) & Master B (Cangmu Cave) 1:1 400x400 + 2x pixel loupe vs live QinglanStage3D runtime.
"""
from __future__ import annotations

import argparse
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont

FONT_PATHS = [
    "/home/antigravity/GOD-OF-PPT/chenyuan-xianxia/project/assets/fonts/NotoSerifCJKsc-SemiBold.otf",
    "/home/antigravity/GOD-OF-PPT/chenyuan-xianxia/project/assets/fonts/NotoSerifCJKsc-Regular.otf",
    "/usr/share/fonts/opentype/noto/NotoSerifCJK-Bold.ttc",
    "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
]


def load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for fp in FONT_PATHS:
        if os.path.exists(fp):
            try:
                return ImageFont.truetype(fp, size)
            except Exception:
                pass
    return ImageFont.load_default()


def fit_box(img: Image.Image, w: int, h: int, bg=(26, 30, 31)) -> Image.Image:
    scale = min(w / img.width, h / img.height)
    nw = max(1, int(round(img.width * scale)))
    nh = max(1, int(round(img.height * scale)))
    resized = img.resize((nw, nh), Image.Resampling.LANCZOS)
    out = Image.new("RGB", (w, h), bg)
    out.paste(resized, ((w - nw) // 2, (h - nh) // 2))
    return out


def crop_clamped(img: Image.Image, cx: int, cy: int, w: int, h: int) -> Image.Image:
    x0 = max(0, min(img.width - w, cx - w // 2))
    y0 = max(0, min(img.height - h, cy - h // 2))
    return img.crop((x0, y0, x0 + w, y0 + h))


def build_studio_plate(raw_dir: str, s3_dir: str, out_path: str) -> None:
    canvas = Image.new("RGB", (1920, 1080), (19, 22, 23))
    draw = ImageDraw.Draw(canvas)

    f_title = load_font(21)
    f_sub = load_font(14)
    f_card = load_font(15)
    f_small = load_font(13)

    draw.rectangle([20, 12, 1900, 72], fill=(28, 33, 35), outline=(92, 108, 102), width=1)
    draw.text(
        (34, 18),
        "《尘缘问道》阶段 3 顾长青正式样片核验（Godot 4.3 gl_compatibility）：PR #46 原始导入 vs 阶段 3 着色器与刀剑挂载",
        font=f_title,
        fill=(232, 224, 206),
    )
    draw.text(
        (34, 46),
        "验收顺序：1. 实机 35° 正交视距（约 250px 和平负剑 / 出鞘挥砍） -> 2. 半身 20° -> 3. 面部去碎发黑影对比 + 背鞘与五指握剑挂点",
        font=f_sub,
        fill=(166, 178, 172),
    )

    # Top row (y=86..556): ① In-game Peaceful | ② In-game Combat | ③ Half-body Raw vs Stage3 | ④ Back Scabbard
    cards_top = [
        ("1A. 实机 35° 和平负剑 (~250px)", os.path.join(s3_dir, "s3_ingame_250px_peaceful.png"), 340, 420),
        ("1B. 实机 35° 正手拔剑斜劈", os.path.join(s3_dir, "s3_ingame_250px_combat.png"), 340, 420),
        ("2A. PR #46 原始半身 (未挂着色器)", os.path.join(raw_dir, "halfbody_20deg_pr46.png"), 250, 420),
        ("2B. 阶段 3 半身 (墨青调色+负剑)", os.path.join(s3_dir, "s3_halfbody_20deg.png"), 250, 420),
        ("2C. 背部 Spine2 乌木剑鞘贴合", os.path.join(s3_dir, "s3_back_scabbard.png"), 320, 420),
    ]
    x_cur = 24
    y_top = 86
    for label, pth, cw, ch in cards_top:
        im = Image.open(pth).convert("RGB")
        tile = fit_box(im, cw, ch)
        canvas.paste(tile, (x_cur, y_top))
        draw.rectangle([x_cur - 1, y_top - 1, x_cur + cw, y_top + ch], outline=(104, 118, 112), width=1)
        draw.rectangle([x_cur, y_top + ch + 4, x_cur + cw, y_top + ch + 34], fill=(28, 34, 36), outline=(70, 82, 78), width=1)
        draw.text((x_cur + 8, y_top + ch + 9), label, font=f_card, fill=(224, 218, 202))
        x_cur += cw + 18

    # Top-right factual technical summary box
    bx0, bx1 = x_cur, 1896
    draw.rectangle([bx0, y_top, bx1, y_top + 454], fill=(26, 31, 33), outline=(92, 108, 102), width=1)
    draw.rectangle([bx0, y_top, bx1, y_top + 34], fill=(38, 48, 49))
    draw.text((bx0 + 12, y_top + 7), "阶段 3 落地项如实核对", font=f_card, fill=(236, 226, 204))
    notes = [
        "• 导入契约：gu_changqing.glb.import",
        "  封装 2K 压缩纹理，.scn 体积 3.4 MiB，",
        "  零外部 .jpg 外泄，T1-F15-06 通过。",
        "• 面部阴影：npr_wuxia_character.gdshader",
        "  抑制额发投射在脸颊上的黑色条纹，",
        "  混合球面朝向法线保留五官明暗。",
        "• 刀剑挂点：Spine2 背负 0.78x 剑鞘，",
        "  和平态显剑柄，进战隐藏背柄并由",
        "  RightHand 正手五指弯曲握青锋古剑。",
        "• 动态交互：头颈注视跟随、周期眨眼、",
        "  马尾与下摆阻尼风动（凝时定格）。",
    ]
    ny = y_top + 44
    for ln in notes:
        draw.text((bx0 + 10, ny), ln, font=f_small, fill=(198, 208, 202))
        ny += 25

    # Bottom row (y=564..1058): Face Raw vs Stage 3 | Side Face | 5-Finger Sword Grip | Showcase Viewer UI
    cards_bot = [
        ("3A. PR #46 原始正脸 (额发黑影条纹)", os.path.join(raw_dir, "face_front_6deg_pr46.png"), 380, 444),
        ("3B. 阶段 3 正脸 (去碎发黑斑+轮廓抑制)", os.path.join(s3_dir, "s3_face_front_6deg.png"), 380, 444),
        ("3C. 阶段 3 侧颜 48° (发冠与乌发高光带)", os.path.join(s3_dir, "s3_face_side_48deg.png"), 380, 444),
        ("4A. RightHand 正手五指握持青锋剑柄", os.path.join(s3_dir, "s3_hand_sword_grip.png"), 360, 444),
        ("4B. 隔离交互鉴赏台 (360°旋转/切光/切动作)", os.path.join(s3_dir, "s3_showcase_viewer_1080p.png"), 300, 444),
    ]
    x_cur = 24
    y_bot = 564
    for label, pth, cw, ch in cards_bot:
        im = Image.open(pth).convert("RGB")
        tile = fit_box(im, cw, ch)
        canvas.paste(tile, (x_cur, y_bot))
        draw.rectangle([x_cur - 1, y_bot - 1, x_cur + cw, y_bot + ch], outline=(104, 118, 112), width=1)
        draw.rectangle([x_cur, y_bot + ch + 4, x_cur + cw, y_bot + ch + 34], fill=(28, 34, 36), outline=(70, 82, 78), width=1)
        draw.text((x_cur + 8, y_bot + ch + 9), label, font=f_card, fill=(224, 218, 202))
        x_cur += cw + 18

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    canvas.save(out_path, optimize=True)
    print("Saved studio plate ->", out_path)


def build_master_ab_plate(repo: str, s3_dir: str, out_path: str) -> None:
    master_a = Image.open(os.path.join(repo, "docs/reviews/gate3_masters/master_a_tingyu_town.png")).convert("RGB")
    master_b = Image.open(os.path.join(repo, "docs/reviews/gate3_masters/master_b_cangmu_rtwp.png")).convert("RGB")
    live_town = Image.open(os.path.join(s3_dir, "live_town.png")).convert("RGB")
    live_cave = Image.open(os.path.join(s3_dir, "live_cave.png")).convert("RGB")

    canvas = Image.new("RGB", (1920, 1080), (20, 24, 25))
    draw = ImageDraw.Draw(canvas)
    f_title = load_font(21)
    f_sub = load_font(14)
    f_lbl = load_font(15)

    draw.rectangle([20, 12, 1900, 72], fill=(28, 33, 35), outline=(96, 112, 104), width=1)
    draw.text(
        (36, 18),
        "《尘缘问道》阶段 3 实机场景核验：母版 Master A / B 与 QinglanStage3D 实机 400×400 原生 1:1 及 2× 放大对比",
        font=f_title,
        fill=(232, 224, 206),
    )
    draw.text(
        (36, 46),
        "单资产闸门说明：当前仅替换主角【顾长青】为 Tripo H3.5 正式样片；队友与狼王保持既有版本未改动，待按提示词手册顺序生成后替换",
        font=f_sub,
        fill=(166, 178, 172),
    )

    # Gu Changqing in live_town: pos=(1012,824), cam=(1140,825) -> screen x = 960 + (1012-1140) = 832, foot y ~ 539 -> center y ~ 465
    # Gu Changqing in live_cave: pos=(1852,522), cam=(1965,545) -> screen x = 960 + (1852-1965) = 847, foot y ~ 517 -> center y ~ 445
    rows = [
        (
            90,
            "上排 · 听雨镇和平负剑态（Master A vs 实机 QinglanStage3D）",
            crop_clamped(master_a, 780, 705, 400, 400),
            crop_clamped(live_town, 855, 468, 400, 400),
            crop_clamped(master_a, 742, 712, 140, 280).resize((200, 400), Image.Resampling.NEAREST),
            crop_clamped(live_town, 832, 468, 100, 200).resize((200, 400), Image.Resampling.NEAREST),
            [
                "实机听雨镇观察记录：",
                "• 顾长青在 1080p 标准视距下轮廓清晰，深墨青灰",
                "  外袍与青石雨街环境冷暖色调协调；",
                "• 和平探索态下右手无剑，乌木剑鞘与剑柄斜负于背；",
                "• 脚底接触阴影紧贴石板，无悬空或穿地；",
                "• 沈清禾仍为既有旧版模型（严守单资产闸门未触碰）。",
            ],
        ),
        (
            580,
            "下排 · 苍木古窟出鞘战斗态（Master B vs 实机 QinglanStage3D）",
            crop_clamped(master_b, 875, 485, 400, 400),
            crop_clamped(live_cave, 1435, 442, 400, 400),
            crop_clamped(master_b, 868, 478, 140, 280).resize((200, 400), Image.Resampling.NEAREST),
            crop_clamped(live_cave, 1392, 434, 100, 200).resize((200, 400), Image.Resampling.NEAREST),
            [
                "实机苍木古窟观察记录：",
                "• 进入 RTwP 战斗后自动切换为右手正手执青锋古剑，",
                "  背鞘剑柄同步隐藏，护体飞剑与立体刀光正常挂载；",
                "• 挥砍采样直立连斩区间并叠加单手剑势，无空手低头；",
                "• 头颈视线自动朝向锁定首领雾隐狼王方向；",
                "• 裴照与狼王保持既有版本，待下一批 Tripo 资产接入。",
            ],
        ),
    ]

    xs = [24, 444, 864]
    caps = ["母版 400×400 原生 1:1", "实机 400×400 原生 1:1", "2× Nearest 放大对比 (左母版 / 右实机)"]
    for y0, tag, m1, l1, ml, ll, rnotes in rows:
        loupe = Image.new("RGB", (400, 400), (18, 22, 23))
        loupe.paste(ml, (0, 0))
        loupe.paste(ll, (200, 0))
        ImageDraw.Draw(loupe).line([(200, 0), (200, 400)], fill=(196, 174, 124), width=2)
        for px, im_p, cp in zip(xs, [m1, l1, loupe], caps):
            canvas.paste(im_p, (px, y0))
            draw.rectangle([px - 1, y0 - 1, px + 400, y0 + 400], outline=(112, 126, 118), width=2)
            draw.rectangle([px, y0 + 404, px + 400, y0 + 436], fill=(28, 34, 36), outline=(72, 84, 80), width=1)
            draw.text((px + 10, y0 + 410), cp, font=f_lbl, fill=(224, 218, 202))

        rx0, rx1 = 1286, 1896
        draw.rectangle([rx0, y0, rx1, y0 + 436], fill=(27, 32, 34), outline=(92, 108, 100), width=1)
        draw.rectangle([rx0, y0, rx1, y0 + 36], fill=(38, 48, 49))
        draw.text((rx0 + 14, y0 + 8), tag, font=f_lbl, fill=(236, 226, 204))
        ny = y0 + 52
        for ln in rnotes:
            draw.text((rx0 + 16, ny), ln, font=f_sub, fill=(204, 212, 206))
            ny += 30

    canvas.save(out_path, optimize=True)
    print("Saved Master A/B live plate ->", out_path)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--raw-dir", default="/home/antigravity/.gemini/jetski/scratch/pr46_inspect/godot43_renders")
    ap.add_argument("--s3-dir", default="/home/antigravity/.gemini/jetski/scratch/stage3_gu_renders")
    ap.add_argument("--out-dir", required=True)
    args = ap.parse_args()

    repo = "/home/antigravity/GOD-OF-PPT/chenyuan-xianxia"
    build_studio_plate(
        args.raw_dir,
        args.s3_dir,
        os.path.join(args.out_dir, "stage3_gu_5views_and_details_1080p.png"),
    )
    build_master_ab_plate(
        repo,
        args.s3_dir,
        os.path.join(args.out_dir, "stage3_master_ab_live_1080p.png"),
    )


if __name__ == "__main__":
    main()
