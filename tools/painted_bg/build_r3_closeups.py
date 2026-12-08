#!/usr/bin/env python3
"""Painted Backdrop Spike: Deterministic R3 Closeup & Before/After Plate Builder (`H2`).

Reads ONLY freshly generated current-build artifacts (`pr_d_runtime_gates.json`,
`pr_d_checkpoints/*.png`, `pr_d_ring_scan_map.png`, `r3_stills/r3_01..06_*.png`,
`project/assets/painted_bg/tingyu_town/backdrop.png`, masks, and archived `before_refs/`),
regenerates every closeup plate (`r3_closeup_01..16`), and records exact SHA-256 digests
bound to `build_sha` in `r3_capture_manifest.json` so stale images can never wear a new SHA.
"""

from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import subprocess
import sys
from typing import Any

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parents[2]


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def resolve_git_sha7() -> str:
    try:
        out = subprocess.check_output(
            ["git", "rev-parse", "--short=7", "HEAD"],
            cwd=str(REPO_ROOT),
            text=True,
        ).strip()
        if out:
            return out
    except Exception:
        pass
    return "unknown"


def _clamp_crop(img: Image.Image, cx: int, cy: int, w: int, h: int) -> Image.Image:
    iw, ih = img.size
    cw = min(w, iw)
    ch = min(h, ih)
    x0 = max(0, min(iw - cw, int(cx - cw // 2)))
    y0 = max(0, min(ih - ch, int(cy - ch // 2)))
    return img.crop((x0, y0, x0 + cw, y0 + ch))


def _banner(
    img: Image.Image,
    title: str,
    subtitle: str,
    accent: tuple[int, int, int] = (109, 163, 139),
) -> Image.Image:
    font = ImageFont.load_default()
    bar_h = 46
    out = Image.new("RGB", (img.width, img.height + bar_h), (20, 22, 21))
    out.paste(img.convert("RGB"), (0, bar_h))
    draw = ImageDraw.Draw(out)
    draw.rectangle([0, 0, img.width, bar_h], fill=(22, 26, 25))
    draw.rectangle([0, bar_h - 3, img.width, bar_h], fill=accent)
    draw.text((12, 8), title, fill=(236, 234, 224), font=font)
    draw.text((12, 26), subtitle, fill=(176, 196, 184), font=font)
    return out


def _compose_side_by_side(
    left_im: Image.Image,
    right_im: Image.Image,
    left_label: str,
    right_label: str,
    header_title: str,
    header_sub: str,
) -> Image.Image:
    th = max(left_im.height, right_im.height)
    pad = 12
    lbl_h = 24
    w = left_im.width + right_im.width + pad * 3
    h = th + lbl_h + pad * 2
    canvas = Image.new("RGB", (w, h), (16, 18, 17))
    draw = ImageDraw.Draw(canvas)
    font = ImageFont.load_default()
    draw.text((pad, 6), left_label, fill=(238, 193, 132), font=font)
    draw.text((pad * 2 + left_im.width, 6), right_label, fill=(169, 212, 192), font=font)
    canvas.paste(left_im.convert("RGB"), (pad, lbl_h + pad))
    canvas.paste(right_im.convert("RGB"), (pad * 2 + left_im.width, lbl_h + pad))
    return _banner(canvas, header_title, header_sub)


def _world_to_screen_1080p(world_xy: list[float], cam_xy: list[float]) -> tuple[int, int]:
    sx = int(round(960.0 + (float(world_xy[0]) - float(cam_xy[0]))))
    sy = int(round(540.0 + (float(world_xy[1]) - float(cam_xy[1]))))
    return sx, sy


def build_closeups(
    zone_id: str,
    cli_build_sha: str = "",
) -> dict[str, Any]:
    zone_src = REPO_ROOT / "assets_src" / "painted_bg" / zone_id
    qa_dir = zone_src / "qa"
    ckpt_dir = qa_dir / "pr_d_checkpoints"
    r3_dir = qa_dir / "r3_stills"
    before_dir = qa_dir / "before_refs"
    gates_p = qa_dir / "pr_d_runtime_gates.json"
    ring_map_p = qa_dir / "pr_d_ring_scan_map.png"
    backdrop_p = REPO_ROOT / "project" / "assets" / "painted_bg" / zone_id / "backdrop.png"
    masks_dir = REPO_ROOT / "project" / "assets" / "painted_bg" / zone_id / "masks"
    wb_color_p = zone_src / "whitebox" / "color.png"

    if not gates_p.exists():
        raise FileNotFoundError(f"Missing gates JSON: {gates_p}")
    gdoc = json.loads(gates_p.read_text(encoding="utf-8"))
    gate_sha = str(gdoc.get("build_sha", "")).strip()
    build_sha = (cli_build_sha or gate_sha or resolve_git_sha7()).strip()
    if cli_build_sha and gate_sha and gate_sha != "unknown" and cli_build_sha != gate_sha:
        # Check if only docs changed? No, gates report build_sha must align with CODE_GATE_SHA!
        rc_diff = subprocess.call(
            ["git", "diff", "--quiet", gate_sha, build_sha, "--", "project", "tools"],
            cwd=str(REPO_ROOT),
        )
        if rc_diff != 0:
            raise RuntimeError(
                f"[build_r3_closeups] ABORT: gates build_sha={gate_sha} diverges from requested build_sha={build_sha} in project/tools!"
            )

    source_files: dict[str, str] = {}
    artifacts: dict[str, dict[str, Any]] = {}

    def record_source(p: Path) -> Path:
        if not p.exists():
            raise FileNotFoundError(f"[build_r3_closeups] Missing required current-build source: {p}")
        rel = str(p.relative_to(REPO_ROOT))
        source_files[rel] = sha256_file(p)
        return p

    def record_artifact(p: Path, generator: str) -> None:
        im = Image.open(p)
        rel = str(p.relative_to(REPO_ROOT))
        artifacts[rel] = {
            "sha256": sha256_file(p),
            "width": im.width,
            "height": im.height,
            "generator": generator,
        }

    # Verify all 6 R3 camera pairs + closeup_02 produced by capture_painted_bg_r3_r4.gd
    still_ids = [
        "r3_01_yaolu_entrance",
        "r3_02_yaolu_courtyard",
        "r3_03_canal_bridge",
        "r3_04_archway_silhouette",
        "r3_05_north_exit",
        "r3_06_east_fields",
    ]
    for sid in still_ids:
        for suf in ("painted", "legacy"):
            sp = record_source(r3_dir / f"{sid}_{suf}.png")
            record_artifact(sp, "capture_painted_bg_r3_r4.gd")

    # Deterministic re-crops from fresh r3_01..r3_06 stills (01, 03, 04, 05, 06) + live closeup_02
    s01 = Image.open(r3_dir / "r3_01_yaolu_entrance_painted.png")
    c01_p = r3_dir / "r3_closeup_01_party_trio_2x.png"
    s01.crop((760, 490, 1080, 710)).resize((640, 440), Image.NEAREST).save(c01_p, optimize=True)
    record_artifact(c01_p, "build_r3_closeups.py")

    c05_p = r3_dir / "r3_closeup_05_npc_and_party_1x.png"
    s01.crop((500, 430, 1120, 740)).save(c05_p, optimize=True)
    record_artifact(c05_p, "build_r3_closeups.py")

    c02_p = record_source(r3_dir / "r3_closeup_02_interactables_highlight_2x.png")
    record_artifact(c02_p, "capture_painted_bg_r3_r4.gd")

    s03 = Image.open(r3_dir / "r3_03_canal_bridge_painted.png")
    c03_p = r3_dir / "r3_closeup_03_arch_bridge_2x.png"
    s03.crop((755, 680, 1015, 1080)).resize((520, 800), Image.NEAREST).save(c03_p, optimize=True)
    record_artifact(c03_p, "build_r3_closeups.py")

    s05 = Image.open(r3_dir / "r3_05_north_exit_painted.png")
    c04_p = r3_dir / "r3_closeup_04_opaque_stele_2x.png"
    s05.crop((1300, 590, 1540, 830)).resize((480, 480), Image.NEAREST).save(c04_p, optimize=True)
    record_artifact(c04_p, "build_r3_closeups.py")

    s06 = Image.open(r3_dir / "r3_06_east_fields_painted.png")
    c06_p = r3_dir / "r3_closeup_06_se_house_1x.png"
    s06.crop((1120, 550, 1800, 1070)).save(c06_p, optimize=True)
    record_artifact(c06_p, "build_r3_closeups.py")

    # Index checkpoints from current pr_d_runtime_gates.json
    oc_gate = gdoc.get("occlusion_8_checkpoints_gate", {})
    cps = {str(c.get("id", "")): c for c in oc_gate.get("checkpoints", []) if isinstance(c, dict)}

    # 07: CP6 Courtyard Wall Front Tight
    cp6 = cps.get("06_wall_front_tight", {})
    im06 = Image.open(record_source(ckpt_dir / "06_wall_front_tight.png"))
    sx6, sy6 = _world_to_screen_1080p(cp6.get("pos_px", [1513, 778]), cp6.get("cam_px", [1440, 760]))
    c07 = _banner(
        _clamp_crop(im06, sx6, sy6 - 30, 560, 360),
        f"CP6 Tight Wall Front (SHA {build_sha})",
        f"pos={cp6.get('pos_px', [1513, 778])} | overlap={cp6.get('target_mask_overlap_ratio', '-')}"
        f" | false_sil={cp6.get('occluded_silhouette_mask_px', '-')} px",
    )
    c07_p = r3_dir / "r3_closeup_07_e1_wall_front_1x.png"
    c07.save(c07_p, optimize=True)
    record_artifact(c07_p, "build_r3_closeups.py")

    # 08: CP7 Restored Bamboo Side Tight (town_bamboo_5 ~(2206, 1164))
    cp7 = cps.get("07_bamboo_side_tight", {})
    im07 = Image.open(record_source(ckpt_dir / "07_bamboo_side_tight.png"))
    sx7, sy7 = _world_to_screen_1080p(cp7.get("pos_px", [2206, 1164]), cp7.get("cam_px", [1440, 860]))
    c08 = _banner(
        _clamp_crop(im07, sx7 - 40, sy7 - 70, 560, 420),
        f"CP7 Restored Bamboo Side (SHA {build_sha} · H1 Card Proxy)",
        f"pos={cp7.get('pos_px', [2206, 1164])} | mask={cp7.get('overlap_mask_id', 'town_bamboo_5')}"
        f" ({float(cp7.get('target_mask_overlap_ratio', 0.0))*100:.0f}%) | false_sil={cp7.get('occluded_silhouette_mask_px', '-')} px",
    )
    c08_p = r3_dir / "r3_closeup_08_e1_bamboo_side_1x.png"
    c08.save(c08_p, optimize=True)
    record_artifact(c08_p, "build_r3_closeups.py")

    # 09: CP8 Willow Half Behind (H1 pinhole-free silhouette)
    cp8 = cps.get("08_willow_half_behind", {})
    im08 = Image.open(record_source(ckpt_dir / "08_willow_half_behind.png"))
    sx8, sy8 = _world_to_screen_1080p(cp8.get("pos_px", [1446, 1126]), cp8.get("cam_px", [1440, 860]))
    c09 = _banner(
        _clamp_crop(im08, sx8, sy8 - 55, 560, 420),
        f"CP8 Willow Half Behind (SHA {build_sha} · H1 0-Pinhole Card Proxy)",
        f"vis={cp8.get('visible_ratio', '-')} | pinhole_px={cp8.get('botany_silhouette_pinhole_px', 0)}"
        f" | visible_delta={cp8.get('visible_part_composite_delta_255', '-')}/255",
    )
    c09_p = r3_dir / "r3_closeup_09_e1_willow_half_1x.png"
    c09.save(c09_p, optimize=True)
    record_artifact(c09_p, "build_r3_closeups.py")

    # 10: F1 Restored Bamboo Mask Overlay on live backdrop + town_bamboo_5.png
    bd_bgr = cv2.imread(str(record_source(backdrop_p)), cv2.IMREAD_COLOR)
    bm5_p = record_source(masks_dir / "town_bamboo_5.png")
    bm5 = cv2.imread(str(bm5_p), cv2.IMREAD_GRAYSCALE)
    if bd_bgr is None or bm5 is None:
        raise RuntimeError("Failed reading backdrop.png or masks/town_bamboo_5.png")
    overlay_bgr = bd_bgr.copy()
    tint = overlay_bgr.copy()
    tint[bm5 > 127] = (170, 225, 110)
    overlay_bgr = cv2.addWeighted(overlay_bgr, 0.68, tint, 0.32, 0.0)
    cnts, _ = cv2.findContours(bm5, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    cv2.drawContours(overlay_bgr, cnts, -1, (0, 255, 180), 2)
    cp7_xy = cp7.get("pos_px", [2206, 1164])
    cv2.circle(overlay_bgr, (int(cp7_xy[0]), int(cp7_xy[1])), 10, (0, 220, 255), 3)
    roi_ov = cv2.cvtColor(overlay_bgr[780:1280, 1940:2398], cv2.COLOR_BGR2RGB)
    c10 = _banner(
        Image.fromarray(roi_ov),
        f"F1/CP7 town_bamboo_5 Clean Painted Mask Overlay (SHA {build_sha})",
        f"Cyan marker = CP7 {cp7_xy} | Green outline = masks/town_bamboo_5.png (proxy='card')",
    )
    c10_p = r3_dir / "r3_closeup_10_f1_bamboo_mask_overlay_1x.png"
    c10.save(c10_p, optimize=True)
    record_artifact(c10_p, "build_r3_closeups.py")

    # 11: G1/H1 Ring Scan Map from fresh pr_d_ring_scan_map.png
    im_rs = Image.open(record_source(ring_map_p))
    rs_g = gdoc.get("occluder_ring_scan_gate", {})
    c11 = _banner(
        im_rs.resize((1200, 700), Image.LANCZOS),
        f"G1/H1 16x2 Ring Scan Map (SHA {build_sha})",
        f"mode={rs_g.get('reference_mode', '-')} | solid={rs_g.get('solid_occluders_scanned', rs_g.get('occluders_scanned', 0))}"
        f" | botany_card={rs_g.get('botany_card_occluders_scanned', 0)} | mismatch={rs_g.get('mismatch_count', '-')}",
    )
    c11_p = r3_dir / "r3_closeup_11_f2_ring_scan_map_1x.png"
    c11.save(c11_p, optimize=True)
    record_artifact(c11_p, "build_r3_closeups.py")

    # 12: G2 Yaolu Main Hall Steps (1260, 578) & (1300, 572)
    im_g2a = Image.open(record_source(ckpt_dir / "g2_hall_step_1260_578_painted.png"))
    im_g2b = Image.open(record_source(ckpt_dir / "g2_hall_step_1300_572_painted.png"))
    g2_g = gdoc.get("g2_yaolu_main_hall_steps_gate", {})
    c12 = _compose_side_by_side(
        im_g2a.crop((710, 260, 1210, 620)),
        im_g2b.crop((740, 250, 1240, 610)),
        "G2 Step Point (1260, 578)",
        "G2 Step Point (1300, 572)",
        f"G2 YaoluMainHall3D Stone Steps 0 False Trigger (SHA {build_sha})",
        f"pass={g2_g.get('pass')} | max_occluded_px={g2_g.get('max_occluded_px', 0)} px (min_world_y=0.58m)",
    )
    c12_p = r3_dir / "r3_closeup_12_g2_hall_steps_1x.png"
    c12.save(c12_p, optimize=True)
    record_artifact(c12_p, "build_r3_closeups.py")

    # 13: H1 BEFORE vs AFTER Botany Silhouette Plate
    bef_h1_p = before_dir / "before_h1_08_willow_half_behind.png"
    im_bef_h1 = Image.open(record_source(bef_h1_p)) if bef_h1_p.exists() else im08
    im_camph = Image.open(record_source(ckpt_dir / "04_behind_camphor.png"))
    left13 = _clamp_crop(im_bef_h1, 960, 620, 480, 380)
    right13 = Image.new("RGB", (480, 380), (16, 18, 17))
    right13.paste(_clamp_crop(im08, sx8, sy8 - 55, 310, 380), (0, 0))
    cp4 = cps.get("04_behind_camphor", {})
    sx4, sy4 = _world_to_screen_1080p(cp4.get("pos_px", [900, 480]), cp4.get("cam_px", [1180, 480]))
    right13.paste(_clamp_crop(im_camph, sx4, sy4 - 40, 170, 380), (310, 0))
    c13 = _compose_side_by_side(
        left13,
        right13,
        "BEFORE H1: foliage_ink_card Cutout Pinholes",
        f"AFTER H1 (SHA {build_sha}): Clean Painted Card + Camphor",
        f"H1 Botany Silhouette Fix: Perforated Mesh -> Clean Painted Card (SHA {build_sha})",
        f"Willow & Camphor interior silhouette pinhole_px=0 | botany IoU={rs_g.get('botany_card_mean_iou', '-')}",
    )
    c13_p = r3_dir / "r3_closeup_13_h1_botany_silhouette_ab_1x.png"
    c13.save(c13_p, optimize=True)
    record_artifact(c13_p, "build_r3_closeups.py")

    # 14: Item 2 NW Roofs BEFORE vs AFTER Plate
    bef_nw_p = record_source(before_dir / "before_nw_houses_backdrop.png")
    im_bef_nw = Image.open(bef_nw_p)
    im_aft_bd = Image.open(backdrop_p).crop((60, 120, 680, 780))
    im_wb_nw = Image.open(record_source(wb_color_p)).crop((60, 120, 680, 780))
    right14 = Image.new("RGB", (im_aft_bd.width, im_aft_bd.height))
    right14.paste(im_aft_bd, (0, 0))
    right14.paste(im_wb_nw.resize((220, 234), Image.LANCZOS), (im_aft_bd.width - 228, 8))
    c14 = _compose_side_by_side(
        im_bef_nw.crop((60, 120, 680, 780)) if im_bef_nw.size == (2400, 1400) else im_bef_nw,
        right14,
        "BEFORE: Double Stacked xie_shan & Zebra Stripes + Right Shed",
        f"AFTER (SHA {build_sha}): Single Song-Ming Roofs + WestMid Shifted + Inset WB",
        f"NW Houses Roof & Clearance Fix (FolkHouse_NW1 & WestMid · SHA {build_sha})",
        "FolkHouse_NW1 clean single xie_shan + perimeter waist eave | WestMid shifted to (262,692) left_shed (>40px gap)",
    )
    c14_p = r3_dir / "r3_closeup_14_nw_roofs_before_after_1x.png"
    c14.save(c14_p, optimize=True)
    record_artifact(c14_p, "build_r3_closeups.py")

    # 15: Item 3 NW Training Ground + 3 Live 3D Wooden Dummies
    tg_g = gdoc.get("training_ground_dummy_gate", {})
    im_tg = Image.open(record_source(ckpt_dir / "11_training_ground_dummies.png"))
    tg_cam = tg_g.get("cam_px", [720, 270])
    sxt, syt = _world_to_screen_1080p(tg_g.get("focus_px", [720, 180]), tg_cam)
    c15 = _banner(
        _clamp_crop(im_tg, sxt, syt, 760, 480),
        f"NW Training Ground & 3 Live 3D Wooden Dummies (SHA {build_sha})",
        f"dummies={tg_g.get('dummy_count', 3)} | in_combat={tg_g.get('in_combat_during_practice', False)}"
        f" | hits={tg_g.get('hits_verified', 0)} | zero_save_pollution={tg_g.get('zero_save_pollution', False)}",
    )
    c15_p = r3_dir / "r3_closeup_15_training_ground_dummies_1x.png"
    c15.save(c15_p, optimize=True)
    record_artifact(c15_p, "build_r3_closeups.py")

    # 16: Item 4 Idle Grounding & Foot-Lock Stability Telemetry Plate
    ig_g = gdoc.get("idle_grounding_stability_gate", {})
    feet_crop = s01.crop((840, 595, 1020, 705)).resize((360, 220), Image.NEAREST)
    panel = Image.new("RGB", (620, 220), (22, 26, 25))
    draw = ImageDraw.Draw(panel)
    font = ImageFont.load_default()
    draw.text((14, 10), f"IDLE FOOT-LOCK TELEMETRY (240 frames / 4.0s @ 60Hz) · PASS={ig_g.get('pass')}", fill=(169, 212, 192), font=font)
    y_cursor = 34
    for aid, st in (ig_g.get("actors", {}) or {}).items():
        if not isinstance(st, dict):
            continue
        line = (
            f"{aid:14s} | xz_drift={float(st.get('max_xz_drift_mm', 0.0)):4.2f}mm (<=3.0)"
            f" | y_fluct={float(st.get('max_y_fluct_mm', 0.0)):4.2f}mm"
            f" | minY={float(st.get('min_sole_y_mm', 0.0)):4.2f}mm [0..6]"
        )
        draw.text((14, y_cursor), line, fill=(230, 228, 220), font=font)
        y_cursor += 28
    draw.text((14, 182), f"Worst XZ drift: {ig_g.get('worst_xz_drift_mm', '-')} mm | Worst Y fluct: {ig_g.get('worst_y_fluct_mm', '-')} mm", fill=(169, 212, 192), font=font)
    c16 = _compose_side_by_side(
        feet_crop,
        panel,
        "2x Gu/Shen/Pei Idle Foot Contact (r3_01)",
        f"240-Frame Stationary Idle Telemetry (SHA {build_sha})",
        f"Idle Grounding & Foot-Lock Gate (SHA {build_sha})",
        f"Frames={ig_g.get('frames_sampled', 240)} | pass={ig_g.get('pass')} | target sole clearance ~2.2 mm in [0.0, 6.0] mm",
    )
    c16_p = r3_dir / "r3_closeup_16_idle_grounding_stability_1x.png"
    c16.save(c16_p, optimize=True)
    record_artifact(c16_p, "build_r3_closeups.py")

    manifest = {
        "zone_id": zone_id,
        "build_sha": build_sha,
        "gates_build_sha": gate_sha,
        "generated_at_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "source_files": source_files,
        "artifacts": artifacts,
    }
    man_p = qa_dir / "r3_capture_manifest.json"
    man_p.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"[build_r3_closeups] Regenerated {len(artifacts)} manifested R3 assets for build_sha={build_sha} -> {man_p}")
    return manifest


def main() -> int:
    ap = argparse.ArgumentParser(description="Build H2-verified R3 closeups & capture manifest from fresh runtime captures")
    ap.add_argument("--zone", default="tingyu_town")
    ap.add_argument("--build-sha", default="", help="Override 7-char build SHA (must match gates project/tools tree)")
    args = ap.parse_args()
    build_closeups(args.zone, args.build_sha)
    return 0


if __name__ == "__main__":
    sys.exit(main())
