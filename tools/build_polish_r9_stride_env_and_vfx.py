#!/usr/bin/env python3
r"""
Polish R9 Grounded Scissor-Stride Locomotion, Interactive World Micro-Props, Song-Ming Ink-and-Mineral Spell VFX,
and Acoustic Footstep/Impact Foley Builder for 《尘缘问道》 (v0.1.9-slice).

1. Rebuilds `gu_changqing`, `pei_zhao`, and `shen_qinghe` sprite sheets (`run_se` & `run_ne`) with genuine
   4-phase scissor-pass locomotion (`Wide Stride A [/\ ] -> Upright Mid-Stance Knee-Pass [||] -> Reach ->
   Counter-Stride B [/\ ] -> Upright Mid-Stance Knee-Pass [||] -> Reach`), eliminating single-leg ice-skating.
2. Upgrades `enemy_rot_wolf`, `enemy_wood_golem`, `enemy_miasma_shaman`, `enemy_rogue_cultivator`, and `pet_fire_fox`
   so `run_se` alternates smoothly with compact grounded mid-trot poses (`r9_enemies_fox_trot_raw.jpg`), keeping wide
   lunges exclusively in `attack_1` / `attack_2` (3-pose combat progression).
3. Extracts 4 Song-Ming Gongbi world micro-detail & reactive props (`prop_wet_puddle_decal.png`,
   `prop_fallen_bamboo_scatter.png`, `prop_street_barrels_baskets.png`, `prop_cave_glow_moss.png`).
4. Extracts 8 Song-Ming Gongbi ink-wash & mineral-pigment spell VFX sprites (`vfx_cast_bagua_jade.png`,
   `vfx_lotus_aegis_dome.png`, `vfx_fire_lotus_wave.png`, `vfx_water_dragon_surge.png`, `vfx_metal_sword_array.png`,
   `vfx_wood_healing_lotus.png`, `vfx_earth_crag_burst.png`, `vfx_ink_impact_burst.png`) with silky zero-halo alpha
   and 0% fluorescent pixels.
5. Synthesizes 5 deterministic acoustic Foley & impact `.ogg` SFX (`sfx_step_wet_stone.ogg`, `sfx_step_moss_earth.ogg`,
   `sfx_step_cave_slate.ogg`, `sfx_skill_cast_seal.ogg`, `sfx_skill_heavy_impact.ogg`) with `.wav` masters in `assets_src/audio/`.
6. Registers all new/updated assets in `docs/asset-manifest.json` with exact SHA-256 and provenance.
"""

from __future__ import annotations

import hashlib
import json
import math
import subprocess
import sys
import wave
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageFilter
from scipy import signal

REPO_ROOT = Path(__file__).resolve().parents[1]
if str(REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))
if str(REPO_ROOT / "tools") not in sys.path:
    sys.path.insert(0, str(REPO_ROOT / "tools"))

import build_polish_r5_town as r5_town
import build_polish_r6_actors_and_town as r6_act
import build_polish_r7_combat_and_cave as r7_cave
from build_r2_polish_assets import isolate_sheet_components
from tools.e2e.visual_master_inspector import analyze_sprite_sheet_cells, count_fluorescent_pixels

LIC_R9 = "Original project artwork & acoustic foley generated & hand-refined for Chenyuan Wen Dao (Proprietary, all rights reserved)"


def extract_pose(
    im_rgb: np.ndarray,
    crop_box: tuple[int, int, int, int],
    bg_rgb: np.ndarray,
    tol: float = 21.0,
    pockets: list[tuple[float, float, float, float]] | None = None,
) -> Image.Image:
    return r7_cave.extract_clean_gongbi_pose(
        im_rgb,
        crop_box,
        bg_rgb,
        tol=tol,
        pocket_boxes_norm=pockets,
    )


def keep_main_alpha_components(im_rgba: Image.Image, min_ratio: float = 0.05, min_px: int = 28) -> Image.Image:
    arr = np.asarray(im_rgba.convert("RGBA")).copy()
    mask = (arr[..., 3] > 8).astype(np.uint8)
    num, lbl, stats, _ = cv2.connectedComponentsWithStats(mask)
    if num <= 1:
        return Image.fromarray(arr, mode="RGBA")
    max_area = int(stats[1:, cv2.CC_STAT_AREA].max())
    keep = np.zeros_like(mask, dtype=bool)
    for i in range(1, num):
        if int(stats[i, cv2.CC_STAT_AREA]) >= max(min_px, int(max_area * min_ratio)):
            keep |= lbl == i
    arr[~keep, 3] = 0
    ys, xs = np.where(arr[..., 3] > 8)
    if ys.size > 0:
        arr = arr[int(ys.min()) : int(ys.max()) + 1, int(xs.min()) : int(xs.max()) + 1]
    return Image.fromarray(arr, mode="RGBA")


def build_r9_party_hero_sheets() -> list[dict[str, str]]:
    cw, ch, cols, rows_cnt = 352, 280, 6, 8
    foot_y = 248

    # Canonical standing poses (Rows 0 & 1)
    pf_src = REPO_ROOT / "assets_src/sprites/char_ref_party_pets_raw.jpg"
    pb_src = REPO_ROOT / "assets_src/sprites/char_ref_party_back_raw.jpg"
    im_pf_rgb = np.asarray(Image.open(pf_src).convert("RGB"), dtype=np.float32)
    im_pb_rgb = np.asarray(Image.open(pb_src).convert("RGB"), dtype=np.float32)
    bg_pf = np.median(im_pf_rgb[:20, :, :], axis=(0, 1))
    bg_pb = np.median(im_pb_rgb[:20, :, :], axis=(0, 1))

    pf_figs = isolate_sheet_components(str(pf_src), 5, shadow_y_start=640, strip_enclosed_cream=False)
    pb_figs = isolate_sheet_components(str(pb_src), 5, shadow_y_start=640, strip_enclosed_cream=False)

    gu_idle_se = r6_act.punch_specific_cream_pockets(
        pf_figs[0], bg_pf, [(0.12, 0.42, 0.34, 0.62), (0.32, 0.04, 0.56, 0.22)], tol=26.0
    )
    shen_idle_se = pf_figs[1]

    gu_idle_ne = r6_act.punch_specific_cream_pockets(
        pb_figs[0], bg_pb, [(0.08, 0.42, 0.28, 0.62), (0.72, 0.42, 0.92, 0.64)], tol=26.0
    )
    shen_idle_ne = pb_figs[1]
    pei_idle_ne_raw = r6_act.punch_specific_cream_pockets(pb_figs[2], bg_pb, [(0.48, 0.46, 0.68, 0.66)], tol=25.0)

    # Tint Pei Zhao's back-idle blade to warm antique bronze-gold matching his broadsword across all rows
    pei_ne_arr = np.asarray(pei_idle_ne_raw, dtype=np.float32).copy()
    h_ne, w_ne, _ = pei_ne_arr.shape
    yy_n, xx_n = np.meshgrid(np.arange(h_ne), np.arange(w_ne), indexing="ij")
    blade_mask = (xx_n > w_ne * 0.54) & (yy_n < h_ne * 0.66) & (pei_ne_arr[..., 3] > 20)
    luma_b = (0.299 * pei_ne_arr[..., 0] + 0.587 * pei_ne_arr[..., 1] + 0.114 * pei_ne_arr[..., 2]) / 255.0
    pei_ne_arr[blade_mask, 0] = np.clip(luma_b[blade_mask] * 212.0 + 18.0, 0, 235)
    pei_ne_arr[blade_mask, 1] = np.clip(luma_b[blade_mask] * 168.0 + 12.0, 0, 195)
    pei_ne_arr[blade_mask, 2] = np.clip(luma_b[blade_mask] * 102.0 + 8.0, 0, 132)
    pei_idle_ne = Image.fromarray(pei_ne_arr.astype(np.uint8), mode="RGBA")

    # R7 & R8 combat action poses (uncut weapons, crisp martial silhouettes)
    im_gu_r7 = np.asarray(Image.open(REPO_ROOT / "assets_src/sprites/r7_gu_multipose_raw.jpg").convert("RGB"))
    im_ps_r7 = np.asarray(Image.open(REPO_ROOT / "assets_src/sprites/r7_pei_shen_multipose_raw.jpg").convert("RGB"))
    im_tb_r7 = np.asarray(Image.open(REPO_ROOT / "assets_src/sprites/r7_gu_thrust_backrun_raw.jpg").convert("RGB"))
    im_gu_r8 = np.asarray(Image.open(REPO_ROOT / "assets_src/sprites/r8_gu_walk_combat_raw.jpg").convert("RGB"))
    im_pei_r8 = np.asarray(Image.open(REPO_ROOT / "assets_src/sprites/r8_pei_walk_combat_raw.jpg").convert("RGB"))
    im_sh_r8 = np.asarray(Image.open(REPO_ROOT / "assets_src/sprites/r8_shen_walk_combat_raw.jpg").convert("RGB"))

    bg_gu7 = np.median(im_gu_r7[:18, :18, :].astype(np.float32), axis=(0, 1))
    bg_ps7 = np.median(im_ps_r7[:18, :18, :].astype(np.float32), axis=(0, 1))
    bg_tb7 = np.median(im_tb_r7[:18, :18, :].astype(np.float32), axis=(0, 1))
    bg_gu8 = np.median(im_gu_r8[:20, :20, :].astype(np.float32), axis=(0, 1))
    bg_pei8 = np.median(im_pei_r8[:20, :20, :].astype(np.float32), axis=(0, 1))
    bg_sh8 = np.median(im_sh_r8[:20, :20, :].astype(np.float32), axis=(0, 1))

    gu_seal = extract_pose(
        im_gu_r7, (1018, 182, 1352, 646), bg_gu7, pockets=[(0.30, 0.04, 0.56, 0.22), (0.25, 0.62, 0.85, 0.96)]
    )
    gu_thrust = extract_pose(
        im_tb_r7, (46, 198, 558, 658), bg_tb7, pockets=[(0.30, 0.04, 0.58, 0.22), (0.12, 0.62, 0.76, 0.96)]
    )
    gu_chamber = extract_pose(
        im_gu_r8, (798, 174, 1052, 648), bg_gu8, pockets=[(0.22, 0.66, 0.82, 0.97), (0.28, 0.22, 0.56, 0.44)]
    )
    gu_cleave = extract_pose(im_gu_r8, (1048, 178, 1330, 646), bg_gu8, pockets=[(0.18, 0.64, 0.84, 0.97)])

    pei_guard_se = extract_pose(
        im_pei_r8, (78, 170, 292, 620), bg_pei8, pockets=[(0.12, 0.50, 0.42, 0.92), (0.26, 0.74, 0.72, 0.97)]
    )
    pei_high_windup = extract_pose(
        im_pei_r8, (1066, 164, 1356, 620), bg_pei8, pockets=[(0.22, 0.62, 0.82, 0.97), (0.24, 0.16, 0.58, 0.42)]
    )
    pei_slash = extract_pose(im_ps_r7, (356, 186, 774, 610), bg_ps7, pockets=[(0.18, 0.64, 0.72, 0.96)])

    shen_cast_r7 = extract_pose(
        im_ps_r7, (998, 152, 1352, 574), bg_ps7, pockets=[(0.04, 0.06, 0.46, 0.40), (0.06, 0.50, 0.36, 0.78)]
    )
    shen_mudra = extract_pose(
        im_sh_r8, (786, 164, 1000, 588), bg_sh8, pockets=[(0.06, 0.34, 0.34, 0.84), (0.72, 0.50, 0.96, 0.88)]
    )
    shen_release = extract_pose(
        im_sh_r8,
        (1010, 164, 1344, 582),
        bg_sh8,
        pockets=[(0.04, 0.18, 0.44, 0.50), (0.04, 0.52, 0.38, 0.88), (0.64, 0.46, 0.92, 0.88)],
    )
    shen_back_drive = extract_pose(im_tb_r7, (1058, 158, 1332, 664), bg_tb7, pockets=[(0.30, 0.74, 0.76, 0.97)])

    # ==================== R9 TRUE SCISSOR-PASS WALKING PLATES ====================
    im_gu_r9 = np.asarray(Image.open(REPO_ROOT / "assets_src/sprites/r9_gu_true_alt_stride_raw.jpg").convert("RGB"))
    im_pei_r9 = np.asarray(Image.open(REPO_ROOT / "assets_src/sprites/r9_pei_true_alt_stride_raw.jpg").convert("RGB"))
    im_sh_r9 = np.asarray(Image.open(REPO_ROOT / "assets_src/sprites/r9_shen_true_alt_stride_raw.jpg").convert("RGB"))
    im_bk_r9 = np.asarray(Image.open(REPO_ROOT / "assets_src/sprites/r9_back_true_alt_stride_raw.jpg").convert("RGB"))
    im_opp_r9 = np.asarray(Image.open(REPO_ROOT / "assets_src/sprites/r9_gu_shen_opposite_stride_raw.jpg").convert("RGB"))
    im_calm_r9 = np.asarray(Image.open(REPO_ROOT / "assets_src/sprites/r9_calm_opposite_walk_raw.jpg").convert("RGB"))

    bg_gu9 = np.median(im_gu_r9[:18, :18, :].astype(np.float32), axis=(0, 1))
    bg_pei9 = np.median(im_pei_r9[:18, :18, :].astype(np.float32), axis=(0, 1))
    bg_sh9 = np.median(im_sh_r9[:18, :18, :].astype(np.float32), axis=(0, 1))
    bg_bk9 = np.median(im_bk_r9[:18, :18, :].astype(np.float32), axis=(0, 1))
    bg_opp9 = np.median(im_opp_r9[:18, :18, :].astype(np.float32), axis=(0, 1))
    bg_calm9 = np.median(im_calm_r9[:18, :18, :].astype(np.float32), axis=(0, 1))

    # Gu SE 4-phase scissor gait:
    # - `gu_se_reach_a`: pushing off into heel strike
    # - `gu_se_stride_a`: wide heel-strike stride (left hand swung forward, robe flaring back)
    # - `gu_se_pass`: TRUE upright mid-stance passing step (`||` — standing boot vertical under hip, passing knee bent!)
    # - `gu_se_reach_b`: dark trouser leg swinging through slit, sword angled forward
    # - `gu_se_stride_b`: counter-stride (`r9_calm_opposite_walk [0]` — flat front boot, white inner slit lining, sword forward)
    gu_se_reach_a = extract_pose(
        im_gu_r9, (68, 152, 284, 640), bg_gu9, pockets=[(0.12, 0.52, 0.44, 0.92), (0.35, 0.70, 0.80, 0.96)]
    )
    gu_se_stride_a = extract_pose(
        im_gu_r9, (304, 152, 534, 642), bg_gu9, pockets=[(0.12, 0.52, 0.44, 0.92), (0.34, 0.70, 0.82, 0.96)]
    )
    gu_se_pass = extract_pose(
        im_gu_r9, (584, 152, 796, 648), bg_gu9, pockets=[(0.12, 0.52, 0.44, 0.92), (0.28, 0.74, 0.68, 0.96)]
    )
    gu_se_reach_b = extract_pose(
        im_gu_r9, (822, 152, 1050, 645), bg_gu9, pockets=[(0.12, 0.52, 0.44, 0.92), (0.34, 0.70, 0.82, 0.96)]
    )
    gu_se_stride_b = extract_pose(
        im_calm_r9, (146, 68, 426, 710), bg_calm9, pockets=[(0.08, 0.48, 0.40, 0.88), (0.32, 0.72, 0.78, 0.96)]
    )

    # Gu NE (3/4 back) 4-phase scissor gait:
    # - `gu_ne_stride_a`: right boot planted forward, left boot trailing back
    # - `gu_ne_pass`: narrow upright mid-stance passing step (`||` boots crossing under hips!)
    # - `gu_ne_stride_b`: TRUE opposite leg! Right boot lifted stepping forward, left boot planted behind (`r9_gu_shen_opposite_stride [2]`)
    gu_ne_stride_a = extract_pose(
        im_bk_r9, (28, 166, 266, 624), bg_bk9, pockets=[(0.08, 0.50, 0.36, 0.86), (0.26, 0.72, 0.78, 0.96)]
    )
    gu_ne_pass = extract_pose(
        im_bk_r9, (246, 166, 434, 630), bg_bk9, pockets=[(0.08, 0.50, 0.36, 0.86), (0.30, 0.76, 0.74, 0.97)]
    )
    gu_ne_stride_b = extract_pose(
        im_opp_r9, (780, 128, 1118, 670), bg_opp9, pockets=[(0.26, 0.66, 0.76, 0.96), (0.68, 0.54, 0.96, 0.92)]
    )

    # Pei SE 4-phase scissor gait (TRUE robe-slit swap + upright mid-stance passing!):
    # - `pei_se_stride_a`: ivory front robe hangs forward, FAR leg steps forward, NEAR leg trails behind (`r9_pei [0]`)
    # - `pei_se_pass`: upright mid-stance passing (`||` narrow `192px`, boots crossing right under pelvis! `r9_pei [2]`)
    # - `pei_se_reach_b`: NEAR dark-grey trouser leg swings forward outside robe slit (`r9_pei [1]`)
    # - `pei_se_stride_b`: full NEAR-leg heel-strike stride, left bracer forward (`r9_pei [3]`)
    pei_se_stride_a = extract_pose(
        im_pei_r9, (68, 172, 294, 608), bg_pei9, pockets=[(0.12, 0.50, 0.44, 0.92), (0.28, 0.70, 0.78, 0.96)]
    )
    pei_se_reach_b = extract_pose(
        im_pei_r9, (298, 172, 538, 618), bg_pei9, pockets=[(0.14, 0.52, 0.50, 0.94), (0.32, 0.68, 0.78, 0.96)]
    )
    pei_se_pass = extract_pose(
        im_pei_r9, (600, 172, 802, 625), bg_pei9, pockets=[(0.12, 0.50, 0.44, 0.92), (0.30, 0.76, 0.68, 0.97)]
    )
    pei_se_stride_b = extract_pose(
        im_pei_r9, (802, 172, 1054, 616), bg_pei9, pockets=[(0.14, 0.52, 0.52, 0.94), (0.32, 0.68, 0.80, 0.96)]
    )

    # Pei NE (3/4 back) 4-phase scissor gait:
    pei_ne_stride_a = extract_pose(
        im_bk_r9, (686, 156, 924, 626), bg_bk9, pockets=[(0.08, 0.52, 0.38, 0.84), (0.28, 0.72, 0.78, 0.96)]
    )
    pei_ne_pass = extract_pose(
        im_opp_r9, (1118, 120, 1364, 674), bg_opp9, pockets=[(0.26, 0.76, 0.68, 0.97), (0.64, 0.56, 0.96, 0.92)]
    )
    pei_ne_stride_b = extract_pose(
        im_calm_r9, (968, 68, 1334, 690), bg_calm9, pockets=[(0.24, 0.72, 0.74, 0.96), (0.64, 0.54, 0.96, 0.90)]
    )
    pei_ne_reach = extract_pose(
        im_bk_r9, (480, 156, 688, 626), bg_bk9, pockets=[(0.26, 0.72, 0.78, 0.96)]
    )

    # Shen SE 4-phase scissor gait (100% cohesive bun + intact cream sleeves from `r9_shen_true_alt_stride_raw.jpg`):
    sh_se_reach_a = extract_pose(im_sh_r9, (54, 166, 252, 584), bg_sh9)
    sh_se_pass = extract_pose(im_sh_r9, (566, 166, 756, 596), bg_sh9)
    sh_se_stride_a = extract_pose(
        im_sh_r9, (1062, 166, 1270, 590), bg_sh9, pockets=[(0.72, 0.50, 0.96, 0.86)]
    )

    # Shen NE (3/4 back) scissor gait (100% cohesive bun + cream blouse):
    sh_ne_stride_a = extract_pose(im_bk_r9, (948, 186, 1128, 630), bg_bk9)
    sh_ne_pass = extract_pose(im_bk_r9, (1158, 186, 1328, 626), bg_bk9)

    updates: list[dict[str, str]] = []

    # ==================== HERO 1: GU CHANGQING (`target_h = 162`) ====================
    gu_th = 162
    gu_is, gu_is_y = r7_cave.scale_pose_to_height(gu_idle_se, gu_th)
    gu_in, gu_in_y = r7_cave.scale_pose_to_height(gu_idle_ne, gu_th)

    gu_ra, gu_ra_y = r7_cave.scale_pose_to_height(gu_se_reach_a, 159)
    gu_sa, gu_sa_y = r7_cave.scale_pose_to_height(gu_se_stride_a, 158)
    gu_ps, gu_ps_y = r7_cave.scale_pose_to_height(gu_se_pass, 162)
    gu_rb, gu_rb_y = r7_cave.scale_pose_to_height(gu_se_reach_b, 159)
    gu_sb_raw, gu_sb_y = r7_cave.scale_pose_to_height(gu_se_stride_b, 158)
    # Match `gu_sb` (calm_opposite_walk) robe luminance/slate-jade tone to `gu_sa` so Frame 4 never flashes paler!
    gu_sb_arr = np.asarray(gu_sb_raw, dtype=np.float32)
    gu_sb_arr[..., 0] = np.clip(gu_sb_arr[..., 0] * 0.87, 0.0, 255.0)
    gu_sb_arr[..., 1] = np.clip(gu_sb_arr[..., 1] * 0.90, 0.0, 255.0)
    gu_sb_arr[..., 2] = np.clip(gu_sb_arr[..., 2] * 0.89, 0.0, 255.0)
    gu_sb = Image.fromarray(gu_sb_arr.astype(np.uint8), mode="RGBA")

    gu_na, gu_na_y = r7_cave.scale_pose_to_height(gu_ne_stride_a, 158)
    gu_np, gu_np_y = r7_cave.scale_pose_to_height(gu_ne_pass, 162)
    gu_nb_raw, gu_nb_y = r7_cave.scale_pose_to_height(gu_ne_stride_b, 158)
    gu_nb = gu_nb_raw.resize((max(32, int(round(gu_nb_raw.width * 0.86))), gu_nb_raw.height), Image.Resampling.LANCZOS)

    gu_ch, gu_ch_y = r7_cave.scale_pose_to_height(gu_chamber, 154)
    gu_cv, gu_cv_y = r7_cave.scale_pose_to_height(gu_cleave, 154)
    gu_tr, gu_tr_y = r7_cave.scale_pose_to_height(gu_thrust, 150, max_w=246)
    gu_sl, gu_sl_y = r7_cave.scale_pose_to_height(gu_seal, 156)

    gu_sheet = np.zeros((ch * rows_cnt, cw * cols, 4), dtype=np.uint8)
    for f in range(4):
        gu_sheet[0:ch, f * cw : (f + 1) * cw] = r6_act.render_canonical_idle_cell(gu_is, gu_is_y, cw, ch, foot_y, f, 4)
        gu_sheet[ch : 2 * ch, f * cw : (f + 1) * cw] = r6_act.render_canonical_idle_cell(gu_in, gu_in_y, cw, ch, foot_y, f, 4)

    # Row 2 (`run_se`): Stride A [/\ ] -> Upright Knee-Pass [||] -> Reach B -> Counter-Stride B [/\ ] -> Upright Knee-Pass [||] -> Reach A
    gu_run_se_specs = [
        (gu_sa, gu_sa_y, 1.5, 2.2, -4.0),
        (gu_ps, gu_ps_y, 0.0, 0.0, 0.0),
        (gu_rb, gu_rb_y, 1.0, -1.2, 2.5),
        (gu_sb, gu_sb_y, 1.5, -2.0, 4.0),
        (gu_ps, gu_ps_y, 0.0, 0.5, -1.0),
        (gu_ra, gu_ra_y, 1.0, 1.4, -2.5),
    ]
    for f, (im_p, sy_p, dx_p, rot_p, sw_p) in enumerate(gu_run_se_specs):
        gu_sheet[2 * ch : 3 * ch, f * cw : (f + 1) * cw] = r7_cave.place_pose_on_cell(
            im_p, sy_p, cw, ch, foot_y, dx_px=dx_p, rot_deg=rot_p, hem_sway_px=sw_p
        )

    # Row 3 (`run_ne`): Stride A [/\ ] -> Upright Pass [||] -> Opposite-Leg Stride B [/\ ] -> Settle B -> Upright Pass [||] -> Approach A
    gu_run_ne_specs = [
        (gu_na, gu_na_y, 1.0, 1.8, -3.5),
        (gu_np, gu_np_y, 0.0, 0.0, 0.0),
        (gu_nb, gu_nb_y, 1.0, -1.2, 2.5),
        (gu_nb, gu_nb_y, 0.5, 0.4, 1.0),
        (gu_np, gu_np_y, 0.0, 0.4, -1.0),
        (gu_na, gu_na_y, 0.5, 0.8, -2.0),
    ]
    for f, (im_p, sy_p, dx_p, rot_p, sw_p) in enumerate(gu_run_ne_specs):
        gu_sheet[3 * ch : 4 * ch, f * cw : (f + 1) * cw] = r7_cave.place_pose_on_cell(
            im_p, sy_p, cw, ch, foot_y, dx_px=dx_p, rot_deg=rot_p, hem_sway_px=sw_p
        )

    gu_atk1_specs = [
        (gu_ch, gu_ch_y, -5.0, -1.5, 1.5),
        (gu_tr, gu_tr_y, 9.0, 0.5, -3.0),
        (gu_tr, gu_tr_y, 15.0, 2.2, -4.5),
        (gu_cv, gu_cv_y, 8.0, 2.0, -2.0),
        (gu_sl, gu_sl_y, 2.0, 0.5, 0.0),
    ]
    for f, (im_p, sy_p, dx_p, rot_p, sw_p) in enumerate(gu_atk1_specs):
        gu_sheet[4 * ch : 5 * ch, f * cw : (f + 1) * cw] = r7_cave.place_pose_on_cell(
            im_p, sy_p, cw, ch, foot_y, dx_px=dx_p, rot_deg=rot_p, hem_sway_px=sw_p
        )

    gu_atk2_specs = [
        (gu_sl, gu_sl_y, -3.0, -1.5, 1.5),
        (gu_ch, gu_ch_y, -5.0, -2.0, 2.0),
        (gu_cv, gu_cv_y, 8.0, 1.5, -2.5),
        (gu_tr, gu_tr_y, 13.0, 2.5, -4.0),
        (gu_ra, gu_ra_y, 2.0, 0.0, 0.0),
    ]
    for f, (im_p, sy_p, dx_p, rot_p, sw_p) in enumerate(gu_atk2_specs):
        gu_sheet[5 * ch : 6 * ch, f * cw : (f + 1) * cw] = r7_cave.place_pose_on_cell(
            im_p, sy_p, cw, ch, foot_y, dx_px=dx_p, rot_deg=rot_p, hem_sway_px=sw_p
        )

    gu_cast_specs = [
        (gu_sl, gu_sl_y, 0.0, 0.0, -2.0),
        (gu_sl, gu_sl_y, 0.0, -1.0, 2.5),
        (gu_ch, gu_ch_y, -2.0, 0.0, -1.5),
        (gu_tr, gu_tr_y, 12.0, 0.5, -3.5),
        (gu_cv, gu_cv_y, 7.0, 1.5, -2.0),
        (gu_sl, gu_sl_y, 1.5, 0.0, 0.0),
    ]
    for f, (im_p, sy_p, dx_p, rot_p, sw_p) in enumerate(gu_cast_specs):
        gu_sheet[6 * ch : 7 * ch, f * cw : (f + 1) * cw] = r7_cave.place_pose_on_cell(
            im_p, sy_p, cw, ch, foot_y, dx_px=dx_p, rot_deg=rot_p, hem_sway_px=sw_p
        )

    gu_sheet[7 * ch : 8 * ch, 0:cw] = r7_cave.place_pose_on_cell(
        gu_ch, gu_ch_y, cw, ch, foot_y, dx_px=-8.0, rot_deg=-5.5, hem_sway_px=3.5, tint_rgb=(1.13, 0.92, 0.90)
    )
    gu_sheet[7 * ch : 8 * ch, cw : 2 * cw] = r7_cave.place_pose_on_cell(
        gu_sl, gu_sl_y, cw, ch, foot_y, dx_px=-4.0, rot_deg=-3.0, hem_sway_px=2.0, tint_rgb=(1.05, 0.96, 0.95)
    )
    gu_sheet[7 * ch : 8 * ch, 2 * cw : 3 * cw] = r7_cave.make_fallen_pose_cell(gu_idle_se, gu_th, cw, ch, foot_y, 74.0)
    gu_sheet[7 * ch : 8 * ch, 3 * cw : 4 * cw] = r7_cave.make_fallen_pose_cell(gu_idle_se, gu_th, cw, ch, foot_y, 82.0)

    # ==================== HERO 2: PEI ZHAO (`target_h = 166`) ====================
    pei_th = 166
    pei_is, pei_is_y = r7_cave.scale_pose_to_height(pei_guard_se, pei_th)
    pei_in, pei_in_y = r7_cave.scale_pose_to_height(pei_idle_ne, pei_th)

    pei_sa, pei_sa_y = r7_cave.scale_pose_to_height(pei_se_stride_a, 162)
    pei_ps, pei_ps_y = r7_cave.scale_pose_to_height(pei_se_pass, 166)
    pei_rb, pei_rb_y = r7_cave.scale_pose_to_height(pei_se_reach_b, 163)
    pei_sb, pei_sb_y = r7_cave.scale_pose_to_height(pei_se_stride_b, 162)

    pei_na, pei_na_y = r7_cave.scale_pose_to_height(pei_ne_stride_a, 162)
    pei_np, pei_np_y = r7_cave.scale_pose_to_height(pei_ne_pass, 166)
    pei_nb, pei_nb_y = r7_cave.scale_pose_to_height(pei_ne_stride_b, 162)
    pei_nr, pei_nr_y = r7_cave.scale_pose_to_height(pei_ne_reach, 163)

    pei_hw, pei_hw_y = r7_cave.scale_pose_to_height(pei_high_windup, 160, max_w=236)
    pei_sl, pei_sl_y = r7_cave.scale_pose_to_height(pei_slash, 154, max_w=246)

    pei_sheet = np.zeros((ch * rows_cnt, cw * cols, 4), dtype=np.uint8)
    for f in range(4):
        pei_sheet[0:ch, f * cw : (f + 1) * cw] = r6_act.render_canonical_idle_cell(pei_is, pei_is_y, cw, ch, foot_y, f, 4)
        pei_sheet[ch : 2 * ch, f * cw : (f + 1) * cw] = r6_act.render_canonical_idle_cell(pei_in, pei_in_y, cw, ch, foot_y, f, 4)

    # Row 2 (`run_se`): Far-Leg Lead (`pei_sa`) -> Upright Knee-Pass (`pei_ps`) -> Near-Leg Swing (`pei_rb`) ->
    #                   Near-Leg Lead (`pei_sb`) -> Upright Knee-Pass (`pei_ps`) -> Far-Leg Swing (`pei_sa`)
    pei_run_se_specs = [
        (pei_sa, pei_sa_y, 1.0, -1.5, 3.0),
        (pei_ps, pei_ps_y, 0.0, 0.0, 0.0),
        (pei_rb, pei_rb_y, 1.0, 1.2, -2.5),
        (pei_sb, pei_sb_y, 2.0, 2.4, -4.5),
        (pei_ps, pei_ps_y, 0.0, -0.4, 1.0),
        (pei_sa, pei_sa_y, 0.5, -0.8, 1.5),
    ]
    for f, (im_p, sy_p, dx_p, rot_p, sw_p) in enumerate(pei_run_se_specs):
        pei_sheet[2 * ch : 3 * ch, f * cw : (f + 1) * cw] = r7_cave.place_pose_on_cell(
            im_p, sy_p, cw, ch, foot_y, dx_px=dx_p, rot_deg=rot_p, hem_sway_px=sw_p
        )

    # Row 3 (`run_ne`): Stride A -> Upright Pass -> Counter-Stride B -> Settle -> Upright Pass -> Reach
    pei_run_ne_specs = [
        (pei_na, pei_na_y, 1.0, 1.8, -3.0),
        (pei_np, pei_np_y, 0.0, 0.0, 0.0),
        (pei_nb, pei_nb_y, 1.5, -1.5, 3.0),
        (pei_nb, pei_nb_y, 0.5, 0.4, 1.5),
        (pei_np, pei_np_y, 0.0, 0.4, -1.0),
        (pei_nr, pei_nr_y, 0.5, 0.8, -2.0),
    ]
    for f, (im_p, sy_p, dx_p, rot_p, sw_p) in enumerate(pei_run_ne_specs):
        pei_sheet[3 * ch : 4 * ch, f * cw : (f + 1) * cw] = r7_cave.place_pose_on_cell(
            im_p, sy_p, cw, ch, foot_y, dx_px=dx_p, rot_deg=rot_p, hem_sway_px=sw_p
        )

    pei_atk1_specs = [
        (pei_hw, pei_hw_y, -5.0, -2.0, 2.0),
        (pei_sl, pei_sl_y, 8.0, -1.5, -2.5),
        (pei_sl, pei_sl_y, 14.0, 2.5, -4.5),
        (pei_rb, pei_rb_y, 7.0, 4.0, -2.0),
        (pei_is, pei_is_y, 2.0, 0.5, 0.0),
    ]
    for f, (im_p, sy_p, dx_p, rot_p, sw_p) in enumerate(pei_atk1_specs):
        pei_sheet[4 * ch : 5 * ch, f * cw : (f + 1) * cw] = r7_cave.place_pose_on_cell(
            im_p, sy_p, cw, ch, foot_y, dx_px=dx_p, rot_deg=rot_p, hem_sway_px=sw_p
        )

    pei_atk2_specs = [
        (pei_is, pei_is_y, -3.0, -2.0, 1.5),
        (pei_hw, pei_hw_y, -4.0, -1.0, 2.0),
        (pei_sl, pei_sl_y, 13.0, 3.5, -4.5),
        (pei_sl, pei_sl_y, 8.0, 5.0, -2.5),
        (pei_rb, pei_rb_y, 2.0, 1.0, 0.0),
    ]
    for f, (im_p, sy_p, dx_p, rot_p, sw_p) in enumerate(pei_atk2_specs):
        pei_sheet[5 * ch : 6 * ch, f * cw : (f + 1) * cw] = r7_cave.place_pose_on_cell(
            im_p, sy_p, cw, ch, foot_y, dx_px=dx_p, rot_deg=rot_p, hem_sway_px=sw_p
        )

    pei_cast_specs = [
        (pei_hw, pei_hw_y, 0.0, 0.0, -1.5),
        (pei_hw, pei_hw_y, 0.0, -1.5, 2.0),
        (pei_hw, pei_hw_y, 0.0, 0.5, -2.5),
        (pei_sl, pei_sl_y, 12.0, 2.0, -4.0),
        (pei_rb, pei_rb_y, 6.0, 2.5, -1.5),
        (pei_is, pei_is_y, 1.5, 0.0, 0.0),
    ]
    for f, (im_p, sy_p, dx_p, rot_p, sw_p) in enumerate(pei_cast_specs):
        pei_sheet[6 * ch : 7 * ch, f * cw : (f + 1) * cw] = r7_cave.place_pose_on_cell(
            im_p, sy_p, cw, ch, foot_y, dx_px=dx_p, rot_deg=rot_p, hem_sway_px=sw_p
        )

    pei_sheet[7 * ch : 8 * ch, 0:cw] = r7_cave.place_pose_on_cell(
        pei_hw, pei_hw_y, cw, ch, foot_y, dx_px=-8.0, rot_deg=-5.5, hem_sway_px=3.5, tint_rgb=(1.13, 0.92, 0.90)
    )
    pei_sheet[7 * ch : 8 * ch, cw : 2 * cw] = r7_cave.place_pose_on_cell(
        pei_is, pei_is_y, cw, ch, foot_y, dx_px=-4.0, rot_deg=-3.0, hem_sway_px=2.0, tint_rgb=(1.05, 0.96, 0.95)
    )
    pei_sheet[7 * ch : 8 * ch, 2 * cw : 3 * cw] = r7_cave.make_fallen_pose_cell(pei_guard_se, pei_th, cw, ch, foot_y, 74.0)
    pei_sheet[7 * ch : 8 * ch, 3 * cw : 4 * cw] = r7_cave.make_fallen_pose_cell(pei_guard_se, pei_th, cw, ch, foot_y, 82.0)

    # ==================== HERO 3: SHEN QINGHE (`target_h = 152`) ====================
    shen_th = 152
    sh_is, sh_is_y = r7_cave.scale_pose_to_height(shen_idle_se, shen_th)
    sh_in, sh_in_y = r7_cave.scale_pose_to_height(shen_idle_ne, shen_th)

    sh_ra, sh_ra_y = r7_cave.scale_pose_to_height(sh_se_reach_a, 150)
    sh_sa, sh_sa_y = r7_cave.scale_pose_to_height(sh_se_stride_a, 149)
    sh_ps, sh_ps_y = r7_cave.scale_pose_to_height(sh_se_pass, 152)

    sh_na, sh_na_y = r7_cave.scale_pose_to_height(sh_ne_stride_a, 149)
    sh_np, sh_np_y = r7_cave.scale_pose_to_height(sh_ne_pass, 152)

    sh_md, sh_md_y = r7_cave.scale_pose_to_height(shen_mudra, 152)
    sh_c7, sh_c7_y = r7_cave.scale_pose_to_height(shen_cast_r7, 152, max_w=228)
    sh_rl, sh_rl_y = r7_cave.scale_pose_to_height(shen_release, 152, max_w=242)

    shen_sheet = np.zeros((ch * rows_cnt, cw * cols, 4), dtype=np.uint8)
    for f in range(4):
        shen_sheet[0:ch, f * cw : (f + 1) * cw] = r6_act.render_canonical_idle_cell(sh_is, sh_is_y, cw, ch, foot_y, f, 4)
        shen_sheet[ch : 2 * ch, f * cw : (f + 1) * cw] = r6_act.render_canonical_idle_cell(sh_in, sh_in_y, cw, ch, foot_y, f, 4)

    # Row 2 (`run_se`): Wide Stride (`sh_sa`) -> Upright Skirt-Pass (`sh_ps`) -> Counter Step (`sh_ra`) ->
    #                   Settle (`sh_ra`) -> Upright Skirt-Pass (`sh_ps`) -> Approach (`sh_sa`)
    shen_run_se_specs = [
        (sh_sa, sh_sa_y, 3.0, 4.0, -7.0),
        (sh_ps, sh_ps_y, 0.0, -0.5, 1.0),
        (sh_ra, sh_ra_y, -2.5, -3.8, 6.5),
        (sh_ra, sh_ra_y, -1.0, -1.5, 2.8),
        (sh_ps, sh_ps_y, 0.0, 0.8, -1.5),
        (sh_sa, sh_sa_y, 1.5, 2.0, -3.5),
    ]
    for f, (im_p, sy_p, dx_p, rot_p, sw_p) in enumerate(shen_run_se_specs):
        shen_sheet[2 * ch : 3 * ch, f * cw : (f + 1) * cw] = r7_cave.place_pose_on_cell(
            im_p, sy_p, cw, ch, foot_y, dx_px=dx_p, rot_deg=rot_p, hem_sway_px=sw_p
        )

    # Row 3 (`run_ne`): 100% cohesive bun + cream blouse Stride (`sh_na`) <-> Upright Skirt-Pass (`sh_np`)
    shen_run_ne_specs = [
        (sh_na, sh_na_y, 1.5, 2.4, -4.5),
        (sh_np, sh_np_y, 0.0, 0.0, 0.0),
        (sh_na, sh_na_y, -1.5, -2.2, 4.0),
        (sh_na, sh_na_y, -0.5, -0.8, 1.8),
        (sh_np, sh_np_y, 0.0, 0.5, -1.0),
        (sh_na, sh_na_y, 0.8, 1.2, -2.2),
    ]
    for f, (im_p, sy_p, dx_p, rot_p, sw_p) in enumerate(shen_run_ne_specs):
        shen_sheet[3 * ch : 4 * ch, f * cw : (f + 1) * cw] = r7_cave.place_pose_on_cell(
            im_p, sy_p, cw, ch, foot_y, dx_px=dx_p, rot_deg=rot_p, hem_sway_px=sw_p
        )

    shen_atk1_specs = [
        (sh_md, sh_md_y, -3.0, -1.5, 1.5),
        (sh_rl, sh_rl_y, 7.0, 2.0, -3.5),
        (sh_rl, sh_rl_y, 13.0, 5.5, -7.0),
        (sh_rl, sh_rl_y, 8.0, 3.0, -3.0),
        (sh_md, sh_md_y, 1.5, 0.0, 0.0),
    ]
    for f, (im_p, sy_p, dx_p, rot_p, sw_p) in enumerate(shen_atk1_specs):
        shen_sheet[4 * ch : 5 * ch, f * cw : (f + 1) * cw] = r7_cave.place_pose_on_cell(
            im_p, sy_p, cw, ch, foot_y, dx_px=dx_p, rot_deg=rot_p, hem_sway_px=sw_p
        )

    shen_atk2_specs = [
        (sh_sa, sh_sa_y, -3.0, -1.5, 1.5),
        (sh_md, sh_md_y, -2.0, -1.0, 2.0),
        (sh_rl, sh_rl_y, 12.0, 4.5, -6.0),
        (sh_rl, sh_rl_y, 7.5, 3.0, -3.0),
        (sh_ps, sh_ps_y, 1.5, 0.5, 0.0),
    ]
    for f, (im_p, sy_p, dx_p, rot_p, sw_p) in enumerate(shen_atk2_specs):
        shen_sheet[5 * ch : 6 * ch, f * cw : (f + 1) * cw] = r7_cave.place_pose_on_cell(
            im_p, sy_p, cw, ch, foot_y, dx_px=dx_p, rot_deg=rot_p, hem_sway_px=sw_p
        )

    shen_cast_specs = [
        (sh_md, sh_md_y, 0.0, 0.0, -2.0),
        (sh_md, sh_md_y, 0.0, -1.0, 2.5),
        (sh_c7, sh_c7_y, 2.0, -0.5, -2.0),
        (sh_rl, sh_rl_y, 10.0, 2.5, -4.5),
        (sh_c7, sh_c7_y, 5.0, 2.0, -2.0),
        (sh_md, sh_md_y, 1.0, 0.0, 0.0),
    ]
    for f, (im_p, sy_p, dx_p, rot_p, sw_p) in enumerate(shen_cast_specs):
        shen_sheet[6 * ch : 7 * ch, f * cw : (f + 1) * cw] = r7_cave.place_pose_on_cell(
            im_p, sy_p, cw, ch, foot_y, dx_px=dx_p, rot_deg=rot_p, hem_sway_px=sw_p
        )

    shen_sheet[7 * ch : 8 * ch, 0:cw] = r7_cave.place_pose_on_cell(
        sh_md, sh_md_y, cw, ch, foot_y, dx_px=-7.0, rot_deg=-5.0, hem_sway_px=3.5, tint_rgb=(1.13, 0.92, 0.90)
    )
    shen_sheet[7 * ch : 8 * ch, cw : 2 * cw] = r7_cave.place_pose_on_cell(
        sh_ps, sh_ps_y, cw, ch, foot_y, dx_px=-3.5, rot_deg=-2.5, hem_sway_px=2.0, tint_rgb=(1.05, 0.96, 0.95)
    )
    shen_sheet[7 * ch : 8 * ch, 2 * cw : 3 * cw] = r7_cave.make_fallen_pose_cell(shen_idle_se, shen_th, cw, ch, foot_y, 74.0)
    shen_sheet[7 * ch : 8 * ch, 3 * cw : 4 * cw] = r7_cave.make_fallen_pose_cell(shen_idle_se, shen_th, cw, ch, foot_y, 82.0)

    hero_bundles = [
        ("gu_changqing", gu_sheet, "assets_src/sprites/r9_gu_true_alt_stride_raw.jpg", 9.2),
        ("pei_zhao", pei_sheet, "assets_src/sprites/r9_pei_true_alt_stride_raw.jpg", 9.2),
        ("shen_qinghe", shen_sheet, "assets_src/sprites/r9_shen_true_alt_stride_raw.jpg", 9.2),
    ]
    for aid, sheet_arr, src_rel, run_fps in hero_bundles:
        sheet_clean = r6_act.clamp_song_ming_mineral_hsv(sheet_arr)
        assert count_fluorescent_pixels(sheet_clean) == 0, f"Fluorescent pixels in {aid}_sheet.png"

        rel_png = f"project/assets/sprites/{aid}_sheet.png"
        rel_json = f"project/assets/sprites/{aid}_sheet.json"
        abs_png = REPO_ROOT / rel_png
        abs_json = REPO_ROOT / rel_json
        Image.fromarray(sheet_clean, mode="RGBA").save(abs_png, format="PNG", optimize=False)

        meta = json.loads(abs_json.read_text(encoding="utf-8"))
        idle_cell = sheet_clean[0:ch, 0:cw]
        ys_i, xs_i = np.where(idle_cell[..., 3] >= 16)
        meta["head_top_px"] = int(max(68, foot_y - int(ys_i.min())))
        meta["rows"]["run_se"]["fps"] = run_fps
        meta["rows"]["run_ne"]["fps"] = run_fps
        abs_json.write_text(json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

        rep = analyze_sprite_sheet_cells(abs_png, abs_json, alpha_thresh=16)
        rows_rep = rep["rows"]
        idle_w = int(rows_rep["idle_se"]["max_w"])
        idle_h = int(rows_rep["idle_se"]["max_h"])
        atk_w = max(int(rows_rep["attack_1"]["max_w"]), int(rows_rep["attack_2"]["max_w"]))
        down_h = int(rows_rep["down"]["max_h"])
        ext_ratio = atk_w / max(1.0, float(idle_w))
        down_ratio = down_h / max(1.0, float(idle_h))
        run_iou = float(rows_rep["run_se"]["intra_row_min_iou"])
        idle_atk_iou = float(rep["pairwise_row_iou"]["idle_se:attack_1"])
        idle_cast_iou = float(rep["pairwise_row_iou"]["idle_se:cast_loop"])
        tot_border = int(rep["total_border_opaque_px"])
        print(
            f"  [R9 hero {aid}] idle={idle_w}x{idle_h}, atk_ext={ext_ratio:.2f}x, down={down_ratio:.2f}x, "
            f"run_iou={run_iou:.3f}, idle_atk_iou={idle_atk_iou:.3f}, idle_cast_iou={idle_cast_iou:.3f}, border={tot_border}"
        )
        assert ext_ratio >= 1.32, f"{aid} ext_ratio={ext_ratio:.3f} < 1.32"
        assert down_ratio <= 0.75, f"{aid} down_ratio={down_ratio:.3f} > 0.75"
        assert run_iou <= 0.66, f"{aid} run_iou={run_iou:.3f} > 0.66"
        assert idle_atk_iou <= 0.55, f"{aid} idle_atk_iou={idle_atk_iou:.3f} > 0.55"
        assert idle_cast_iou <= 0.70, f"{aid} idle_cast_iou={idle_cast_iou:.3f} > 0.70"
        assert tot_border == 0, f"{aid} border opaque px={tot_border}"

        updates.append(
            {
                "path": rel_png,
                "source_path": src_rel,
                "category": "sprite_sheet",
                "creation_method": (
                    f"Gemini Imagen (2026-11-28, Song-Ming Gongbi 4-phase scissor-pass walk plates {src_rel}, "
                    f"r9_back_true_alt_stride_raw.jpg, r9_calm_opposite_walk_raw.jpg & r8/r7 combat plates) + "
                    f"tools/build_polish_r9_stride_env_and_vfx.py grounded scissor-pass locomotion assembly ({aid})"
                ),
                "license": LIC_R9,
            }
        )
    return updates


def _pad_rgba_with_clean_margin(arr: np.ndarray, out_size: tuple[int, int], margin: int = 4) -> np.ndarray:
    """Fit RGBA array inside `(tw - 2*margin, th - 2*margin)` so all 4 edges have `margin` px of pure `alpha == 0`."""
    tw, th = out_size
    ys, xs = np.where(arr[..., 3] > 2)
    if ys.size > 0:
        arr = arr[int(ys.min()) : int(ys.max()) + 1, int(xs.min()) : int(xs.max()) + 1]
    ih, iw = arr.shape[:2]
    avail_w = max(8, tw - 2 * margin)
    avail_h = max(8, th - 2 * margin)
    sc = min(float(avail_w) / max(1.0, float(iw)), float(avail_h) / max(1.0, float(ih)))
    nw = max(4, min(avail_w, int(round(iw * sc))))
    nh = max(4, min(avail_h, int(round(ih * sc))))
    pil_rsz = Image.fromarray(arr, mode="RGBA").resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    canvas.paste(pil_rsz, ((tw - nw) // 2, (th - nh) // 2), pil_rsz)
    out = r6_act.clamp_song_ming_mineral_hsv(np.asarray(canvas, dtype=np.uint8))
    out[:margin, :, :] = 0
    out[-margin:, :, :] = 0
    out[:, :margin, :] = 0
    out[:, -margin:, :] = 0
    out[out[..., 3] == 0, :3] = 0
    return out


def _assert_zero_border_alpha(arr: np.ndarray, label: str) -> None:
    b_cnt = (
        int(np.count_nonzero(arr[0, :, 3]))
        + int(np.count_nonzero(arr[-1, :, 3]))
        + int(np.count_nonzero(arr[:, 0, 3]))
        + int(np.count_nonzero(arr[:, -1, 3]))
    )
    assert b_cnt == 0, f"{label} has {b_cnt} non-transparent border pixels!"


def build_r9_smooth_enemy_and_fox_gaits() -> list[dict[str, str]]:
    r"""
    Rebuilds BOTH `Row 2 (run_se)` AND `Row 3 (run_ne)` plus `Rows 4-5 (attack_1/2)` across `pet_fire_fox` and all 4
    enemies with 100% costume/tail/weapon-unified Song-Ming Gongbi stride (`/\`) & upright passing (`||`) frames!
    """
    frs_rel = "assets_src/sprites/r9_fox_rogue_shaman_gaits_raw.jpg"
    wg_rel = "assets_src/sprites/r9_wolf_golem_gaits_raw.jpg"
    trot_rel = "assets_src/sprites/r9_enemies_fox_trot_raw.jpg"
    lunge_rel = "assets_src/sprites/r8_enemies_fox_multipose_raw.jpg"

    im_frs = np.asarray(Image.open(REPO_ROOT / frs_rel).convert("RGB"))
    im_wg = np.asarray(Image.open(REPO_ROOT / wg_rel).convert("RGB"))
    im_tr = np.asarray(Image.open(REPO_ROOT / trot_rel).convert("RGB"))
    im_lg = np.asarray(Image.open(REPO_ROOT / lunge_rel).convert("RGB"))

    bg_frs = np.median(im_frs[:16, :16, :].astype(np.float32), axis=(0, 1))
    bg_wg = np.median(im_wg[:16, :16, :].astype(np.float32), axis=(0, 1))
    bg_tr = np.median(im_tr[:18, :18, :].astype(np.float32), axis=(0, 1))
    bg_lg = np.median(im_lg[:18, :18, :].astype(np.float32), axis=(0, 1))

    def _cut(
        im_s: np.ndarray,
        bg_s: np.ndarray,
        box: tuple[int, int, int, int],
        mirror: bool = False,
        strip_white_pockets: bool = True,
    ) -> Image.Image:
        c = keep_main_alpha_components(extract_pose(im_s, box, bg_s, tol=21.0), min_ratio=0.05)
        if strip_white_pockets:
            arr_c = np.asarray(c, dtype=np.uint8).copy()
            pure_w = (arr_c[..., 0] > 234) & (arr_c[..., 1] > 234) & (arr_c[..., 2] > 230)
            if np.any(pure_w):
                # Softly erode surrounding 1px white fringe around enclosed arm/staff pockets
                pw_dil = cv2.dilate(pure_w.astype(np.uint8) * 255, np.ones((3, 3), np.uint8), iterations=1) > 0
                fringe = pw_dil & (~pure_w) & (arr_c[..., 0] > 195) & (arr_c[..., 1] > 195)
                arr_c[pure_w, 3] = 0
                arr_c[fringe, 3] = (arr_c[fringe, 3].astype(np.float32) * 0.25).astype(np.uint8)
                arr_c[arr_c[..., 3] == 0, :3] = 0
                c = Image.fromarray(arr_c, mode="RGBA")
        if mirror:
            c = c.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        return c

    creature_defs = [
        {
            "aid": "pet_fire_fox",
            "src_rel": frs_rel,
            "se_stride": _cut(im_frs, bg_frs, (20, 26, 280, 272), strip_white_pockets=False),
            "se_pass": _cut(im_frs, bg_frs, (310, 28, 578, 262), strip_white_pockets=False),
            "ne_stride": _cut(im_frs, bg_frs, (612, 36, 888, 312), strip_white_pockets=False),
            "ne_pass": _cut(im_frs, bg_frs, (910, 36, 1168, 312), strip_white_pockets=False),
            "se_lunge": _cut(im_frs, bg_frs, (20, 26, 280, 272), strip_white_pockets=False),
            "h_se_s": 102,
            "h_se_p": 104,
            "h_ne_s": 112,
            "h_ne_p": 114,
            "h_lg": 104,
            "max_w": 182,
        },
        {
            "aid": "enemy_rogue_cultivator",
            "src_rel": frs_rel,
            "se_stride": _cut(im_frs, bg_frs, (56, 288, 272, 592)),
            "se_pass": _cut(im_frs, bg_frs, (366, 286, 532, 598)),
            "ne_stride": _cut(im_frs, bg_frs, (650, 286, 866, 592)),
            "ne_pass": _cut(im_frs, bg_frs, (980, 286, 1150, 594)),
            "se_lunge": _cut(im_wg, bg_wg, (1054, 50, 1336, 350)),
            "h_se_s": 152,
            "h_se_p": 156,
            "h_ne_s": 152,
            "h_ne_p": 156,
            "h_lg": 146,
            "max_w": 228,
        },
        {
            "aid": "enemy_miasma_shaman",
            "src_rel": frs_rel,
            "se_stride": _cut(im_frs, bg_frs, (58, 608, 284, 888)),
            "se_pass": _cut(im_frs, bg_frs, (364, 602, 538, 892)),
            "ne_stride": _cut(im_frs, bg_frs, (642, 600, 866, 892)),
            "ne_pass": _cut(im_frs, bg_frs, (952, 600, 1152, 888)),
            "se_lunge": _cut(im_lg, bg_lg, (976, 86, 1348, 378)),
            "h_se_s": 154,
            "h_se_p": 158,
            "h_ne_s": 154,
            "h_ne_p": 158,
            "h_lg": 154,
            "max_w": 222,
        },
        {
            "aid": "enemy_rot_wolf",
            "src_rel": wg_rel,
            "se_stride": _cut(im_tr, bg_tr, (20, 138, 428, 368)),
            "se_pass": _cut(im_wg, bg_wg, (18, 92, 332, 330)),
            "ne_stride": _cut(im_wg, bg_wg, (340, 56, 688, 346)),
            "ne_pass": _cut(im_wg, bg_wg, (718, 60, 1032, 318), mirror=True),
            "se_lunge": _cut(im_lg, bg_lg, (18, 134, 442, 362)),
            "h_se_s": 112,
            "h_se_p": 116,
            "h_ne_s": 122,
            "h_ne_p": 118,
            "h_lg": 114,
            "max_w": 212,
        },
        {
            "aid": "enemy_wood_golem",
            "src_rel": wg_rel,
            "se_stride": _cut(im_wg, bg_wg, (50, 394, 328, 736)),
            "se_pass": _cut(im_wg, bg_wg, (406, 390, 638, 748)),
            "ne_stride": _cut(im_wg, bg_wg, (730, 398, 1016, 744)),
            "ne_pass": _cut(im_wg, bg_wg, (1092, 398, 1330, 745), mirror=True),
            "se_lunge": _cut(im_lg, bg_lg, (538, 64, 918, 390)),
            "h_se_s": 176,
            "h_se_p": 180,
            "h_ne_s": 176,
            "h_ne_p": 180,
            "h_lg": 176,
            "max_w": 224,
        },
    ]

    updates: list[dict[str, str]] = []
    for cdef in creature_defs:
        aid = str(cdef["aid"])
        rel_png = f"project/assets/sprites/{aid}_sheet.png"
        rel_json = f"project/assets/sprites/{aid}_sheet.json"
        abs_png = REPO_ROOT / rel_png
        abs_json = REPO_ROOT / rel_json

        sheet = np.asarray(Image.open(abs_png).convert("RGBA")).copy()
        meta = json.loads(abs_json.read_text(encoding="utf-8"))
        cw = int(meta["cell_w"])
        ch = int(meta["cell_h"])
        fy = int(meta["foot_y"])
        mw = min(int(cdef["max_w"]), cw - 16)

        base_idle = Image.fromarray(sheet[0:ch, 0:cw].copy(), mode="RGBA")
        ys_b, xs_b = np.where(np.asarray(base_idle)[..., 3] > 12)
        base_crop = base_idle.crop((int(xs_b.min()), int(ys_b.min()), int(xs_b.max()) + 1, int(ys_b.max()) + 1))
        base_sy = fy - int(ys_b.min())

        se_s, se_s_y = r7_cave.scale_pose_to_height(cdef["se_stride"], int(cdef["h_se_s"]), max_w=mw)
        se_p, se_p_y = r7_cave.scale_pose_to_height(cdef["se_pass"], int(cdef["h_se_p"]), max_w=mw)
        ne_s, ne_s_y = r7_cave.scale_pose_to_height(cdef["ne_stride"], int(cdef["h_ne_s"]), max_w=mw)
        ne_p, ne_p_y = r7_cave.scale_pose_to_height(cdef["ne_pass"], int(cdef["h_ne_p"]), max_w=mw)
        lg_s, lg_s_y = r7_cave.scale_pose_to_height(cdef["se_lunge"], int(cdef["h_lg"]), max_w=mw)

        # Row 2 (`run_se`): Wide Stride [/\ ] -> Upright Pass [||] -> Counter Stride [/\ ] -> Settle -> Upright Pass [||] -> Reach
        run_se_specs = [
            (se_s, se_s_y, 2.5, 2.8, -4.5),
            (se_p, se_p_y, 0.0, 0.0, 0.0),
            (se_s, se_s_y, -2.0, -2.6, 4.5),
            (se_s, se_s_y, -0.8, -1.0, 2.0),
            (se_p, se_p_y, 0.0, 0.6, -1.2),
            (se_s, se_s_y, 1.2, 1.4, -2.5),
        ]
        for f, (im_p, sy_p, dx_p, rot_p, sw_p) in enumerate(run_se_specs):
            sheet[2 * ch : 3 * ch, f * cw : (f + 1) * cw] = r7_cave.place_pose_on_cell(
                im_p, sy_p, cw, ch, fy, dx_px=dx_p, rot_deg=rot_p, hem_sway_px=sw_p
            )

        # Row 3 (`run_ne`): True 3/4 Back-Right Stride [/\ ] <-> Upright Pass [||] (ZERO squeezed `idle_ne` statue!)
        run_ne_specs = [
            (ne_s, ne_s_y, 2.5, 2.8, -4.5),
            (ne_p, ne_p_y, 0.0, 0.0, 0.0),
            (ne_s, ne_s_y, -2.0, -2.6, 4.5),
            (ne_s, ne_s_y, -0.8, -1.0, 2.0),
            (ne_p, ne_p_y, 0.0, 0.6, -1.2),
            (ne_s, ne_s_y, 1.2, 1.4, -2.5),
        ]
        for f, (im_p, sy_p, dx_p, rot_p, sw_p) in enumerate(run_ne_specs):
            sheet[3 * ch : 4 * ch, f * cw : (f + 1) * cw] = r7_cave.place_pose_on_cell(
                im_p, sy_p, cw, ch, fy, dx_px=dx_p, rot_deg=rot_p, hem_sway_px=sw_p
            )

        # Rows 4 & 5 (`attack_1`, `attack_2`): 100% identity-coherent 3-pose progression (`se_p` chamber -> `lg_s` lunge -> `se_s` recovery)
        lg_tint = (0.86, 0.96, 0.92) if aid == "enemy_wood_golem" else (1.0, 1.0, 1.0)
        for r_atk, rot_add in ((4, 0.0), (5, 1.5)):
            atk_specs = [
                (se_p, se_p_y, -3.0, -2.0 + rot_add, 2.0, (1.0, 1.0, 1.0)),
                (lg_s, lg_s_y, 7.0, -0.5 + rot_add, -2.0, lg_tint),
                (lg_s, lg_s_y, 13.0, 2.8 + rot_add, -4.5, lg_tint),
                (se_s, se_s_y, 5.0, 2.2 + rot_add, -1.5, (1.0, 1.0, 1.0)),
                (base_crop, base_sy, 1.0, 0.0, 0.0, (1.0, 1.0, 1.0)),
            ]
            for f, (im_p, sy_p, dx_p, rot_p, sw_p, t_rgb) in enumerate(atk_specs):
                sheet[r_atk * ch : (r_atk + 1) * ch, f * cw : (f + 1) * cw] = r7_cave.place_pose_on_cell(
                    im_p, sy_p, cw, ch, fy, dx_px=dx_p, rot_deg=rot_p, hem_sway_px=sw_p, tint_rgb=t_rgb
                )

        sheet_clean = r6_act.clamp_song_ming_mineral_hsv(sheet)
        assert count_fluorescent_pixels(sheet_clean) == 0, f"Fluorescent px in {aid}"
        Image.fromarray(sheet_clean, mode="RGBA").save(abs_png, format="PNG", optimize=False)

        rep = analyze_sprite_sheet_cells(abs_png, abs_json, alpha_thresh=16)
        tot_border = int(rep["total_border_opaque_px"])
        run_se_iou = float(rep["rows"]["run_se"]["intra_row_min_iou"])
        run_ne_iou = float(rep["rows"]["run_ne"]["intra_row_min_iou"])
        idle_ne_mask = sheet_clean[ch : 2 * ch, 0:cw, 3] >= 16
        max_idle_ne_run_ne_iou = 0.0
        for f_chk in range(6):
            rn_mask = sheet_clean[3 * ch : 4 * ch, f_chk * cw : (f_chk + 1) * cw, 3] >= 16
            inter = float(np.count_nonzero(idle_ne_mask & rn_mask))
            uni = float(max(1, np.count_nonzero(idle_ne_mask | rn_mask)))
            max_idle_ne_run_ne_iou = max(max_idle_ne_run_ne_iou, inter / uni)

        print(
            f"  [R9 creature {aid}] run_se_iou={run_se_iou:.3f}, run_ne_iou={run_ne_iou:.3f}, "
            f"max_idle_ne_iou={max_idle_ne_run_ne_iou:.3f}, border={tot_border}"
        )
        assert tot_border == 0, f"{aid} border bleed={tot_border}"
        assert run_se_iou <= 0.68, f"{aid} run_se_iou={run_se_iou:.3f} > 0.68 (missing SE passing frame!)"
        assert run_ne_iou <= 0.68, f"{aid} run_ne_iou={run_ne_iou:.3f} > 0.68 (missing NE passing frame!)"
        assert max_idle_ne_run_ne_iou <= 0.68, f"{aid} run_ne too close to idle_ne ({max_idle_ne_run_ne_iou:.3f})!"

        updates.append(
            {
                "path": rel_png,
                "source_path": str(cdef["src_rel"]),
                "category": "sprite_sheet",
                "creation_method": (
                    f"Gemini Imagen (2026-11-28, Song-Ming Gongbi SE & NE 4-phase stride/pass sheets "
                    f"{frs_rel}, {wg_rel}, {trot_rel} & {lunge_rel}) + "
                    f"tools/build_polish_r9_stride_env_and_vfx.py unified SE/NE gait & attack assembly ({aid})"
                ),
                "license": LIC_R9,
            }
        )
    return updates


def build_r9_world_micro_props() -> list[dict[str, str]]:
    src_rel = "assets_src/world/r9_world_micro_props_raw.jpg"
    im_w = np.asarray(Image.open(REPO_ROOT / src_rel).convert("RGB"))
    bg_tl = np.median(im_w[12:30, 12:60, :].astype(np.float32), axis=(0, 1))
    bg_tr = np.median(im_w[12:30, 720:770, :].astype(np.float32), axis=(0, 1))
    bg_bl = np.median(im_w[405:425, 12:60, :].astype(np.float32), axis=(0, 1))
    bg_br = np.median(im_w[405:425, 720:770, :].astype(np.float32), axis=(0, 1))

    updates: list[dict[str, str]] = []

    # 1. `prop_wet_puddle_decal.png`: Extract organic reflective puddle water + floating bamboo leaves + feathered wet stone rim
    puddle_crop = im_w[30:352, 55:632].copy()
    puddle_cut = np.asarray(
        keep_main_alpha_components(r5_town.extract_exterior_cutout(puddle_crop, bg_tl, tol=21.0), min_ratio=0.15),
        dtype=np.float32,
    )
    ph, pw, _ = puddle_cut.shape
    yy_p, xx_p = np.meshgrid(np.linspace(-1.0, 1.0, ph), np.linspace(-1.0, 1.0, pw), indexing="ij")
    ell_r = np.sqrt((xx_p * 1.06) ** 2 + (yy_p * 1.12) ** 2)
    rgb_p = puddle_cut[..., :3]
    is_water_or_leaf = (rgb_p[..., 1] > 118.0) & ((rgb_p[..., 1] - rgb_p[..., 0]) > 6.0)
    rim_fade = np.clip((0.86 - ell_r) / 0.28, 0.0, 1.0)
    alpha_mult = np.where(is_water_or_leaf, np.clip(rim_fade * 1.25, 0.0, 0.90), rim_fade * 0.58)
    puddle_cut[..., 3] = np.clip(puddle_cut[..., 3] * alpha_mult, 0.0, 232.0)
    puddle_arr = _pad_rgba_with_clean_margin(puddle_cut.astype(np.uint8), (228, 124), margin=4)
    assert count_fluorescent_pixels(puddle_arr) == 0
    _assert_zero_border_alpha(puddle_arr, "prop_wet_puddle_decal.png")
    puddle_rel = "project/assets/world/prop_wet_puddle_decal.png"
    Image.fromarray(puddle_arr, mode="RGBA").save(REPO_ROOT / puddle_rel, format="PNG", optimize=False)
    updates.append(
        {
            "path": puddle_rel,
            "source_path": src_rel,
            "category": "world_prop",
            "creation_method": (
                "Gemini Imagen (2026-11-28, Song-Ming Gongbi 35-degree rainy bluestone puddle reflecting pale sky with "
                "floating bamboo leaves) + tools/build_polish_r9_stride_env_and_vfx.py organic wet-rim alpha feathering"
            ),
            "license": LIC_R9,
        }
    )

    # 2. `prop_fallen_bamboo_scatter.png`: Strip warm cream/tan sand (`R > G + 2` & `luma > 118`) while keeping green leaf highlights intact!
    leaves_crop_u8 = im_w[68:340, 768:1300].copy()
    ext_leaves = np.asarray(r5_town.extract_exterior_cutout(leaves_crop_u8, bg_tr, tol=22.0), dtype=np.uint8)
    leaves_crop = ext_leaves[..., :3].astype(np.float32)
    luma_lv = 0.299 * leaves_crop[..., 0] + 0.587 * leaves_crop[..., 1] + 0.114 * leaves_crop[..., 2]
    warm_sand = (leaves_crop[..., 0] > leaves_crop[..., 1] + 2.0) & (luma_lv > 118.0)
    neutral_paper = (np.abs(leaves_crop[..., 0] - leaves_crop[..., 1]) <= 2.0) & (luma_lv > 198.0)
    fg_leaves = (ext_leaves[..., 3] > 24) & (~warm_sand) & (~neutral_paper)
    fg_u8 = cv2.erode(fg_leaves.astype(np.uint8) * 255, np.ones((2, 2), np.uint8), iterations=1)
    fg_u8 = cv2.dilate(fg_u8, np.ones((2, 2), np.uint8), iterations=1)
    soft_a = cv2.GaussianBlur(fg_u8.astype(np.float32), (3, 3), 0.55)
    clean_rgb = leaves_crop.copy()
    edge_px = (soft_a > 4.0) & (soft_a < 210.0) & (clean_rgb[..., 0] > clean_rgb[..., 1])
    clean_rgb[edge_px, 0] = clean_rgb[edge_px, 1] * 0.88
    clean_rgb[edge_px, 2] = np.minimum(clean_rgb[edge_px, 2], clean_rgb[edge_px, 1] * 0.72)
    leaves_rgba = np.dstack([np.clip(clean_rgb, 0, 255).astype(np.uint8), np.clip(soft_a, 0, 255).astype(np.uint8)])
    leaves_arr = _pad_rgba_with_clean_margin(leaves_rgba, (216, 110), margin=4)
    assert count_fluorescent_pixels(leaves_arr) == 0
    _assert_zero_border_alpha(leaves_arr, "prop_fallen_bamboo_scatter.png")
    leaves_rel = "project/assets/world/prop_fallen_bamboo_scatter.png"
    Image.fromarray(leaves_arr, mode="RGBA").save(REPO_ROOT / leaves_rel, format="PNG", optimize=False)
    updates.append(
        {
            "path": leaves_rel,
            "source_path": src_rel,
            "category": "world_prop",
            "creation_method": (
                "Gemini Imagen (2026-11-28, Song-Ming Gongbi 35-degree scattered wet bamboo leaves, moss tufts & "
                "stepping stones) + tools/build_polish_r9_stride_env_and_vfx.py cutout"
            ),
            "license": LIC_R9,
        }
    )

    # 3. `prop_street_barrels_baskets.png`: Song wine jars, woven herb basket & oiled-paper bamboo umbrella (>=4px margin on all 4 sides)
    jars_cut = keep_main_alpha_components(
        r5_town.extract_exterior_cutout(im_w[418:726, 96:590], bg_bl, tol=21.0), min_ratio=0.08
    )
    jars_rel = "project/assets/world/prop_street_barrels_baskets.png"
    r5_town.save_grounded_rgba(jars_cut, 188, 126, jars_rel, shadow_alpha=68, pad_bot=4, lut_sat=0.92)
    jars_padded = _pad_rgba_with_clean_margin(np.asarray(Image.open(REPO_ROOT / jars_rel).convert("RGBA")), (196, 134), margin=4)
    _assert_zero_border_alpha(jars_padded, "prop_street_barrels_baskets.png")
    Image.fromarray(jars_padded, mode="RGBA").save(REPO_ROOT / jars_rel, format="PNG", optimize=False)
    updates.append(
        {
            "path": jars_rel,
            "source_path": src_rel,
            "category": "world_prop",
            "creation_method": (
                "Gemini Imagen (2026-11-28, Song-Ming Gongbi 35-degree clay wine jars, woven medicinal herb basket & "
                "oiled-paper bamboo umbrella) + tools/build_polish_r9_stride_env_and_vfx.py grounded cutout"
            ),
            "license": LIC_R9,
        }
    )

    # 4. `prop_cave_glow_moss.png`: Cavern mossy rock cluster with bioluminescent cyan-jade spirit mushrooms & crystals (>=4px margin)
    moss_cut = keep_main_alpha_components(
        r5_town.extract_exterior_cutout(im_w[412:744, 770:1304], bg_br, tol=21.0), min_ratio=0.08
    )
    moss_rel = "project/assets/world/prop_cave_glow_moss.png"
    r5_town.save_grounded_rgba(moss_cut, 204, 134, moss_rel, shadow_alpha=72, pad_bot=4, lut_sat=0.90)
    moss_padded = _pad_rgba_with_clean_margin(np.asarray(Image.open(REPO_ROOT / moss_rel).convert("RGBA")), (212, 142), margin=4)
    _assert_zero_border_alpha(moss_padded, "prop_cave_glow_moss.png")
    Image.fromarray(moss_padded, mode="RGBA").save(REPO_ROOT / moss_rel, format="PNG", optimize=False)
    updates.append(
        {
            "path": moss_rel,
            "source_path": src_rel,
            "category": "world_prop",
            "creation_method": (
                "Gemini Imagen (2026-11-28, Song-Ming Gongbi 35-degree damp cavern mossy rock cluster with glowing "
                "cyan-jade spirit mushrooms and celadon crystal buds) + tools/build_polish_r9_stride_env_and_vfx.py cutout"
            ),
            "license": LIC_R9,
        }
    )

    return updates


def extract_black_bg_vfx_rgba(
    im_rgb: np.ndarray,
    crop_box: tuple[int, int, int, int],
    out_size: tuple[int, int],
    preserve_dark_ink: bool = False,
    flip_h: bool = False,
    rotate_deg: float = 0.0,
    radial_mask: bool = False,
) -> np.ndarray:
    x0, y0, x1, y1 = crop_box
    sub = im_rgb[y0:y1, x0:x1].astype(np.float32)
    cmax = sub.max(axis=-1)
    luma = 0.299 * sub[..., 0] + 0.587 * sub[..., 1] + 0.114 * sub[..., 2]

    if preserve_dark_ink:
        raw_a = np.clip((cmax - 7.0) / 36.0, 0.0, 1.0) ** 0.72
        boost = np.where((raw_a > 0.04) & (luma > 38.0), 1.0 / np.maximum(raw_a, 0.42), 1.0)
        rgb_clean = np.clip(sub * boost[..., None], 0.0, 242.0)
    else:
        raw_a = np.clip((cmax - 9.0) / 48.0, 0.0, 1.0) ** 0.78
        boost = np.where(raw_a > 0.04, 1.0 / np.maximum(raw_a, 0.38), 1.0)
        rgb_clean = np.clip(sub * boost[..., None], 0.0, 242.0)

    bh, bw = raw_a.shape
    yy, xx = np.meshgrid(np.arange(bh, dtype=np.float32), np.arange(bw, dtype=np.float32), indexing="ij")
    edge_d = np.minimum(np.minimum(xx, bw - 1.0 - xx), np.minimum(yy, bh - 1.0 - yy))
    edge_fade = np.clip(edge_d / 10.0, 0.0, 1.0)
    if radial_mask:
        ny = (yy - bh * 0.5) / max(1.0, bh * 0.5)
        nx = (xx - bw * 0.5) / max(1.0, bw * 0.5)
        rr = np.sqrt(nx * nx + ny * ny)
        edge_fade = np.minimum(edge_fade, np.clip((0.96 - rr) / 0.08, 0.0, 1.0))

    alpha_u8 = np.round(np.clip(raw_a * edge_fade, 0.0, 1.0) * 255.0).astype(np.uint8)
    num_l, labels, stats, _ = cv2.connectedComponentsWithStats((alpha_u8 > 4).astype(np.uint8), connectivity=8)
    if num_l > 2:
        max_area = int(stats[1:, cv2.CC_STAT_AREA].max())
        min_keep = max(80, int(max_area * (0.12 if radial_mask else 0.004)))
        keep_m = np.zeros_like(alpha_u8, dtype=bool)
        for lid in range(1, num_l):
            if int(stats[lid, cv2.CC_STAT_AREA]) >= min_keep:
                keep_m |= labels == lid
        alpha_u8 = np.where(keep_m, alpha_u8, 0)

    rgba = np.dstack([rgb_clean.astype(np.uint8), alpha_u8])
    ys, xs = np.where(rgba[..., 3] > 6)
    if ys.size > 0:
        pad = 6
        ya = max(0, int(ys.min()) - pad)
        yb = min(bh, int(ys.max()) + 1 + pad)
        xa = max(0, int(xs.min()) - pad)
        xb = min(bw, int(xs.max()) + 1 + pad)
        rgba = rgba[ya:yb, xa:xb]

    pil_im = Image.fromarray(rgba, mode="RGBA")
    if flip_h:
        pil_im = pil_im.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    if abs(rotate_deg) > 0.1:
        pil_im = pil_im.rotate(rotate_deg, resample=Image.Resampling.BICUBIC, expand=True)

    out_arr = _pad_rgba_with_clean_margin(np.asarray(pil_im, dtype=np.uint8), out_size, margin=4)
    assert count_fluorescent_pixels(out_arr) == 0
    _assert_zero_border_alpha(out_arr, f"vfx_{out_size}")
    return out_arr


def build_r9_song_ming_vfx_sprites() -> list[dict[str, str]]:
    src_a = "assets_src/vfx/r9_vfx_spells_a_raw.jpg"
    src_b = "assets_src/vfx/r9_vfx_spells_b_raw.jpg"
    im_a = np.asarray(Image.open(REPO_ROOT / src_a).convert("RGB"))
    im_b = np.asarray(Image.open(REPO_ROOT / src_b).convert("RGB"))

    vfx_jobs = [
        (
            im_a,
            src_a,
            "project/assets/vfx/vfx_cast_bagua_jade.png",
            (148, 8, 650, 366),
            (256, 256),
            False,
            False,
            0.0,
            True,
            "celadon-jade and antique gold-leaf Taiji-Bagua under-foot spellcasting array",
        ),
        (
            im_a,
            src_a,
            "project/assets/vfx/vfx_lotus_aegis_dome.png",
            (790, 42, 1272, 362),
            (264, 212),
            False,
            False,
            0.0,
            False,
            "translucent 8-petal celadon-jade lotus shield dome with orbiting talisman swords",
        ),
        (
            im_a,
            src_a,
            "project/assets/vfx/vfx_fire_lotus_wave.png",
            (32, 404, 676, 744),
            (320, 208),
            True,
            False,
            0.0,
            False,
            "cinnabar-vermilion and gold-leaf lotus flame wave with dark Sumi-ink smoke curls",
        ),
        (
            im_a,
            src_a,
            "project/assets/vfx/vfx_water_dragon_surge.png",
            (706, 412, 1338, 746),
            (328, 196),
            False,
            False,
            0.0,
            False,
            "coiling indigo-azurite and white-foam frost-water dragon surge wave with ice crystals",
        ),
        (
            im_b,
            src_b,
            "project/assets/vfx/vfx_metal_sword_array.png",
            (96, 34, 598, 386),
            (312, 224),
            False,
            True,
            24.0,
            False,
            "crescent fan of 6 glowing silver-celadon and bronze-gold flying jian swords with wind-qi brush trails",
        ),
        (
            im_b,
            src_b,
            "project/assets/vfx/vfx_wood_healing_lotus.png",
            (776, 64, 1296, 360),
            (296, 192),
            False,
            False,
            0.0,
            False,
            "35-degree isometric blooming malachite-jade and warm-gold Qingnang lotus healing array",
        ),
        (
            im_b,
            src_b,
            "project/assets/vfx/vfx_earth_crag_burst.png",
            (108, 392, 580, 752),
            (272, 224),
            True,
            False,
            0.0,
            False,
            "35-degree isometric erupting ochre-gold and Sumi-ink stone crag spikes from cracked bronze ring",
        ),
        (
            im_b,
            src_b,
            "project/assets/vfx/vfx_ink_impact_burst.png",
            (804, 396, 1268, 752),
            (256, 232),
            True,
            False,
            0.0,
            False,
            "explosive calligraphic dry-brush white-gold X-slash impact burst with Sumi-ink splatters and sparks",
        ),
    ]

    updates: list[dict[str, str]] = []
    for im_src, src_rel, out_rel, box, sz, dark_ink, fh, rot_d, rad_m, desc in vfx_jobs:
        arr = extract_black_bg_vfx_rgba(
            im_src, box, sz, preserve_dark_ink=dark_ink, flip_h=fh, rotate_deg=rot_d, radial_mask=rad_m
        )
        if out_rel.endswith("vfx_cast_bagua_jade.png"):
            nl_b, _, st_b, _ = cv2.connectedComponentsWithStats((arr[..., 3] > 16).astype(np.uint8), connectivity=8)
            sig_c = [int(st_b[i, cv2.CC_STAT_AREA]) for i in range(1, nl_b) if int(st_b[i, cv2.CC_STAT_AREA]) > 10]
            assert len(sig_c) == 1, f"vfx_cast_bagua_jade.png has stray components: {sig_c}"
        Image.fromarray(arr, mode="RGBA").save(REPO_ROOT / out_rel, format="PNG", optimize=False)
        updates.append(
            {
                "path": out_rel,
                "source_path": src_rel,
                "category": "vfx",
                "creation_method": (
                    f"Gemini Imagen (2026-11-28, Song-Ming Gongbi ink-wash & mineral VFX sheet {src_rel}: {desc}) + "
                    f"tools/build_polish_r9_stride_env_and_vfx.py zero-halo luminance/ink matte & HSV mineral clamp"
                ),
                "license": LIC_R9,
            }
        )
    return updates


def _write_wav_and_encode_ogg(samples: np.ndarray, wav_abs: Path, ogg_abs: Path, sr: int = 44100, gain_db: float = -3.0) -> None:
    wav_abs.parent.mkdir(parents=True, exist_ok=True)
    ogg_abs.parent.mkdir(parents=True, exist_ok=True)
    peak = max(1e-5, float(np.max(np.abs(samples))))
    amp = (10.0 ** (gain_db / 20.0)) / peak
    pcm = np.clip(samples * amp * 32767.0, -32767.0, 32767.0).astype(np.int16)
    with wave.open(str(wav_abs), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())
    subprocess.run(
        ["oggenc", "-Q", "-q", "5", "-o", str(ogg_abs), str(wav_abs)],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )


def build_r9_acoustic_sfx() -> list[dict[str, str]]:
    sr = 44100
    rng = np.random.default_rng(202611289)
    updates: list[dict[str, str]] = []

    # 1. `sfx_step_wet_stone.ogg`: Crisp cloth/leather boot tap on wet Jiangnan bluestone + delicate water kiss
    dur1 = 0.17
    t1 = np.linspace(0.0, dur1, int(sr * dur1), endpoint=False)
    sole_thud = np.sin(2.0 * np.pi * (215.0 * np.exp(-t1 * 18.0) + 72.0) * t1) * np.exp(-t1 * 34.0) * 0.62
    stone_click = signal.lfilter(*signal.butter(2, [650.0 / (sr * 0.5), 2100.0 / (sr * 0.5)], btype="band"), rng.normal(0, 1, t1.size)) * np.exp(-t1 * 55.0) * 0.45
    water_kiss = signal.lfilter(*signal.butter(2, [2200.0 / (sr * 0.5), 5400.0 / (sr * 0.5)], btype="band"), rng.normal(0, 1, t1.size)) * np.exp(-np.maximum(0.0, t1 - 0.012) * 26.0) * (1.0 - np.exp(-t1 * 140.0)) * 0.34
    s_wet = sole_thud + stone_click + water_kiss

    # 2. `sfx_step_moss_earth.ogg`: Soft damp earth step + gentle bamboo-grass rustle
    dur2 = 0.18
    t2 = np.linspace(0.0, dur2, int(sr * dur2), endpoint=False)
    earth_thump = np.sin(2.0 * np.pi * (145.0 * np.exp(-t2 * 16.0) + 52.0) * t2) * np.exp(-t2 * 28.0) * 0.68
    grass_brush = signal.lfilter(*signal.butter(2, [950.0 / (sr * 0.5), 3200.0 / (sr * 0.5)], btype="band"), rng.normal(0, 1, t2.size)) * np.exp(-t2 * 22.0) * np.sin(np.minimum(1.0, t2 / 0.025) * np.pi * 0.5) * 0.36
    s_moss = earth_thump + grass_brush

    # 3. `sfx_step_cave_slate.ogg`: Resonant cavern slate tap with subtle short early reflection
    dur3 = 0.21
    t3 = np.linspace(0.0, dur3, int(sr * dur3), endpoint=False)
    slate_knock = (
        np.sin(2.0 * np.pi * (290.0 * np.exp(-t3 * 24.0) + 96.0) * t3) * np.exp(-t3 * 38.0) * 0.60
        + signal.lfilter(*signal.butter(2, [800.0 / (sr * 0.5), 2800.0 / (sr * 0.5)], btype="band"), rng.normal(0, 1, t3.size)) * np.exp(-t3 * 48.0) * 0.42
    )
    delay_px = int(0.029 * sr)
    cave_tail = np.zeros_like(slate_knock)
    cave_tail[delay_px:] = slate_knock[:-delay_px] * 0.24
    s_cave = slate_knock + cave_tail

    # 4. `sfx_skill_cast_seal.ogg`: Ethereal jade-bronze Bagua activation chime (D5-A5-D6 pentatonic harmonics + breath)
    dur4 = 0.44
    t4 = np.linspace(0.0, dur4, int(sr * dur4), endpoint=False)
    env4 = (1.0 - np.exp(-t4 * 90.0)) * np.exp(-t4 * 6.8)
    jade_tones = (
        0.52 * np.sin(2.0 * np.pi * 587.33 * t4)
        + 0.36 * np.sin(2.0 * np.pi * 880.00 * t4) * np.exp(-t4 * 2.5)
        + 0.24 * np.sin(2.0 * np.pi * 1174.66 * t4) * np.exp(-t4 * 4.5)
        + 0.14 * np.sin(2.0 * np.pi * 1760.00 * t4) * np.exp(-t4 * 8.0)
    ) * env4
    qi_swirl = signal.lfilter(*signal.butter(2, [500.0 / (sr * 0.5), 1850.0 / (sr * 0.5)], btype="band"), rng.normal(0, 1, t4.size)) * np.exp(-t4 * 9.5) * 0.16
    s_seal = jade_tones + qi_swirl

    # 5. `sfx_skill_heavy_impact.ogg`: Tanggu war-drum low impact + calligraphic sword-qi tear + bronze shimmer
    dur5 = 0.46
    t5 = np.linspace(0.0, dur5, int(sr * dur5), endpoint=False)
    drum_hit = np.sin(2.0 * np.pi * (168.0 * np.exp(-t5 * 19.0) + 54.0) * t5) * np.exp(-t5 * 12.0) * 0.78
    ink_tear = signal.lfilter(*signal.butter(2, [700.0 / (sr * 0.5), 3900.0 / (sr * 0.5)], btype="band"), rng.normal(0, 1, t5.size)) * np.exp(-t5 * 18.0) * 0.48
    bronze_ring = (
        0.28 * np.sin(2.0 * np.pi * 440.0 * t5) + 0.19 * np.sin(2.0 * np.pi * 659.25 * t5)
    ) * np.exp(-t5 * 9.0)
    s_impact = drum_hit + ink_tear + bronze_ring

    sfx_jobs = [
        ("sfx_step_wet_stone", s_wet, -10.5, "wet Jiangnan bluestone boot step & water droplet foley"),
        ("sfx_step_moss_earth", s_moss, -11.5, "damp mossy earth & bamboo leaf footstep foley"),
        ("sfx_step_cave_slate", s_cave, -10.5, "cavern slate stone boot tap with short reflection"),
        ("sfx_skill_cast_seal", s_seal, -6.5, "D-Yu pentatonic jade-bronze Bagua spell circle activation chime"),
        ("sfx_skill_heavy_impact", s_impact, -4.5, "Tanggu drum, ink-slash burst & bronze sword resonance impact"),
    ]
    for name, arr_s, gain_db, desc in sfx_jobs:
        src_rel = f"assets_src/audio/{name}_r9.wav"
        out_rel = f"project/assets/audio/sfx/{name}.ogg"
        _write_wav_and_encode_ogg(arr_s, REPO_ROOT / src_rel, REPO_ROOT / out_rel, sr=sr, gain_db=gain_db)
        updates.append(
            {
                "path": out_rel,
                "source_path": src_rel,
                "category": "sfx",
                "creation_method": (
                    f"Procedural acoustic physical-modeling & Butterworth-filtered foley synthesis in "
                    f"tools/build_polish_r9_stride_env_and_vfx.py ({desc}) + oggenc (vorbis-tools -q 5)"
                ),
                "license": LIC_R9,
            }
        )
    return updates


def update_manifest(entries: list[dict[str, str]]) -> None:
    manifest_path = REPO_ROOT / "docs/asset-manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    by_path = {item["path"]: item for item in manifest["assets"]}

    for spec in entries:
        rel = spec["path"]
        abs_f = REPO_ROOT / rel
        sha = hashlib.sha256(abs_f.read_bytes()).hexdigest()
        by_path[rel] = {
            "path": rel,
            "source_path": spec["source_path"],
            "category": spec["category"],
            "creation_method": spec["creation_method"],
            "license": spec["license"],
            "sha256": sha,
        }

    manifest["assets"] = [by_path[k] for k in sorted(by_path.keys())]
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"[build_polish_r9_stride_env_and_vfx] Updated {len(entries)} R9 assets cleanly (manifest={len(manifest['assets'])}).")


def main() -> int:
    all_updates: list[dict[str, str]] = []
    all_updates.extend(build_r9_party_hero_sheets())
    all_updates.extend(build_r9_smooth_enemy_and_fox_gaits())
    all_updates.extend(build_r9_world_micro_props())
    all_updates.extend(build_r9_song_ming_vfx_sprites())
    all_updates.extend(build_r9_acoustic_sfx())
    update_manifest(all_updates)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
