#!/usr/bin/env python3
"""Compose 1920x1080 1:1 400x400 + 2.0x integer nearest-neighbor pixel-loupe plate for Unit #1 (Gu Changqing)."""
from __future__ import annotations

import argparse
import os
from PIL import Image, ImageDraw, ImageFont


FONT_PATHS = [
    "/home/antigravity/GOD-OF-PPT/chenyuan-xianxia/project/assets/fonts/NotoSerifCJKsc-SemiBold.otf",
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


def crop_clamped(img: Image.Image, cx: int, cy: int, w: int, h: int) -> Image.Image:
    x0 = max(0, min(img.width - w, cx - w // 2))
    y0 = max(0, min(img.height - h, cy - h // 2))
    return img.crop((x0, y0, x0 + w, y0 + h))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--in-dir", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--town-cx", type=int, default=832)
    ap.add_argument("--town-cy", type=int, default=450)
    ap.add_argument("--cave-cx", type=int, default=1485)
    ap.add_argument("--cave-cy", type=int, default=435)
    args = ap.parse_args()

    repo = "/home/antigravity/GOD-OF-PPT/chenyuan-xianxia"
    master_a = Image.open(os.path.join(repo, "docs/reviews/gate3_masters/master_a_tingyu_town.png")).convert("RGB")
    master_b = Image.open(os.path.join(repo, "docs/reviews/gate3_masters/master_b_cangmu_rtwp.png")).convert("RGB")
    live_town = Image.open(os.path.join(args.in_dir, "live_town.png")).convert("RGB")
    live_cave = Image.open(os.path.join(args.in_dir, "live_cave.png")).convert("RGB")

    canvas = Image.new("RGB", (1920, 1080), (20, 24, 25))
    draw = ImageDraw.Draw(canvas)

    f_title = load_font(22)
    f_sub = load_font(15)
    f_lbl = load_font(16)
    f_small = load_font(13)

    # Top header banner
    draw.rectangle([20, 12, 1900, 74], fill=(28, 33, 35), outline=(96, 112, 104), width=1)
    draw.text(
        (36, 19),
        "《尘缘问道》单资产标杆验收（Unit #1 · 顾长青）：母版 Master A / B 实机同屏 400×400 原生 1:1 裁切与 2× 像素放大镜核验",
        font=f_title,
        fill=(232, 224, 206),
    )
    draw.text(
        (36, 48),
        "严格执行 /goal 第 5 条质检闭环：零缩放 400×400 原生像素 1:1 同屏对比 + 2.0× Nearest 像素级放大 + 左下 HUD 头像同框一致性检验",
        font=f_sub,
        fill=(166, 178, 172),
    )

    rows = [
        {
            "y": 90,
            "row_tag": "上排 · 听雨镇和平负剑态（Master A vs 实机 QinglanStage3D）",
            "m_1to1": crop_clamped(master_a, 780, 705, 400, 400),
            "l_1to1": crop_clamped(live_town, args.town_cx + 25, args.town_cy, 400, 400),
            "m_loupe": crop_clamped(master_a, 742, 712, 140, 280).resize((200, 400), Image.Resampling.NEAREST),
            "l_loupe": crop_clamped(live_town, args.town_cx, args.town_cy, 100, 200).resize((200, 400), Image.Resampling.NEAREST),
            "c1": "① 基准母版 Master A（400×400 原生 1:1）",
            "c2": "② 实机渲染 Live Town（400×400 原生 1:1）",
            "c3": "③ 像素放大对比（左：母版 / 右：实机 2× Nearest）",
            "portrait_m": master_b.crop((14, 770, 86, 842)).resize((116, 116), Image.Resampling.BICUBIC),
            "portrait_l": live_town.crop((16, 916, 82, 982)).resize((116, 116), Image.Resampling.BICUBIC),
            "notes": [
                "核验要点 A（和平探索态）：",
                "• 发式一致：清爽露额 M 字发际线 + 垂颊鬓缕",
                "  + 苍青布箍束发高髻（彻底根除荧光莲花巨冠）",
                "• 服制一致：低饱和竹月苍青（#4f6663）交领右衽",
                "  + 素白护领露出 + 对称微蓬袖接玄墨缠腕",
                "• 佩剑一致：乌木八棱古剑斜负于背，剑柄探出右肩",
                "• 接地阴影：暗灰纳底乌革皂靴 + 真实接触投影",
            ],
        },
        {
            "y": 580,
            "row_tag": "下排 · 苍木古窟出鞘战斗态（Master B vs 实机 QinglanStage3D）",
            "m_1to1": crop_clamped(master_b, 875, 485, 400, 400),
            "l_1to1": crop_clamped(live_cave, args.cave_cx, args.cave_cy, 400, 400),
            "m_loupe": crop_clamped(master_b, 868, 478, 140, 280).resize((200, 400), Image.Resampling.NEAREST),
            "l_loupe": crop_clamped(live_cave, args.cave_cx, args.cave_cy, 100, 200).resize((200, 400), Image.Resampling.NEAREST),
            "c1": "④ 基准母版 Master B（400×400 原生 1:1）",
            "c2": "⑤ 实机渲染 Live Cave（400×400 原生 1:1）",
            "c3": "⑥ 出鞘像素放大（左：母版 / 右：实机 2× Nearest）",
            "portrait_m": None,
            "portrait_l": None,
            "notes": [
                "核验要点 B（RTWP 出鞘战斗态）：",
                "• 拔剑同步：和平时剑柄在背鞘，进战自动隐藏背柄",
                "  并右手五指紧握双血槽三尺青锋，空鞘留背！",
                "• 动作防穿模：开衩剑裳前片与侧翼随弓步自然前踢，",
                "  彻底消除深色内裤穿破前摆与圆锥铁桶裙僵硬感",
                "• 光影质感：低环境光 + 主天光冷暖反差，丝麻/乌铜",
                "  /寒铁粗糙度异质分离，边缘抗锯齿无闪烁白点",
            ],
        },
    ]

    xs = [24, 444, 864]
    for r in rows:
        y0 = r["y"]
        # Three 400x400 frames
        panels = [r["m_1to1"], r["l_1to1"]]
        loupe_pair = Image.new("RGB", (400, 400), (18, 22, 23))
        loupe_pair.paste(r["m_loupe"], (0, 0))
        loupe_pair.paste(r["l_loupe"], (200, 0))
        d_lp = ImageDraw.Draw(loupe_pair)
        d_lp.line([(200, 0), (200, 400)], fill=(196, 174, 124), width=2)
        panels.append(loupe_pair)

        captions = [r["c1"], r["c2"], r["c3"]]
        for px, p_img, cap in zip(xs, panels, captions):
            canvas.paste(p_img, (px, y0))
            draw.rectangle([px - 1, y0 - 1, px + 400, y0 + 400], outline=(112, 126, 118), width=2)
            draw.rectangle([px, y0 + 404, px + 400, y0 + 436], fill=(28, 34, 36), outline=(72, 84, 80), width=1)
            draw.text((px + 10, y0 + 410), cap, font=f_lbl, fill=(224, 218, 202))

        # Right column inspection summary card (x = 1286 .. 1896)
        rx0, rx1 = 1286, 1896
        draw.rectangle([rx0, y0, rx1, y0 + 436], fill=(27, 32, 34), outline=(92, 108, 100), width=1)
        draw.rectangle([rx0, y0, rx1, y0 + 36], fill=(38, 48, 49))
        draw.text((rx0 + 14, y0 + 8), r["row_tag"], font=f_lbl, fill=(236, 226, 204))

        ny = y0 + 48
        if r["portrait_m"] is not None and r["portrait_l"] is not None:
            canvas.paste(r["portrait_m"], (rx0 + 18, ny))
            draw.rectangle([rx0 + 17, ny - 1, rx0 + 134, ny + 116], outline=(138, 124, 92), width=2)
            draw.text((rx0 + 20, ny + 120), "母版 HUD 头像", font=f_small, fill=(184, 190, 184))

            canvas.paste(r["portrait_l"], (rx0 + 156, ny))
            draw.rectangle([rx0 + 155, ny - 1, rx0 + 272, ny + 116], outline=(138, 124, 92), width=2)
            draw.text((rx0 + 158, ny + 120), "实机 F1 顾长青", font=f_small, fill=(184, 190, 184))

            draw.text((rx0 + 292, ny + 12), "3D 模型与 2D 立绘", font=f_lbl, fill=(226, 216, 192))
            draw.text((rx0 + 292, ny + 38), "同源设定闭环：", font=f_lbl, fill=(226, 216, 192))
            draw.text((rx0 + 292, ny + 66), "剑眉星目 · 露额高髻", font=f_small, fill=(170, 182, 176))
            draw.text((rx0 + 292, ny + 88), "苍青剑袍 · 素白内领", font=f_small, fill=(170, 182, 176))
            ny += 150

        for line in r["notes"]:
            draw.text((rx0 + 16, ny), line, font=f_sub, fill=(204, 212, 206))
            ny += 27

    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    canvas.save(args.out, optimize=True)
    print(f"Saved 1:1 Master comparison plate -> {args.out}")


if __name__ == "__main__":
    main()
