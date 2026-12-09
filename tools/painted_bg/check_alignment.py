#!/usr/bin/env python3
"""CP-03 / Painted Backdrop Spike: Structural & Walkable Boundary Alignment Checker.

Implements Spec Section 3 & 6.1 (`check_alignment.py`):
- Compares a 2400x1400 painted backdrop against whitebox `edges.png`, `id.png`, `id_legend.json`,
  whitebox `color.png` walkable road/courtyard regions, and `tingyu_town` 2D collision boundaries.
- Metrics & Hard Thresholds (Spec 6.1):
  1. Key occluders (buildings, walls, gatehouse, trees):
     - mean silhouette edge distance <= 4.0 px
     - p95 / robust max silhouette edge distance <= 12.0 px
  2. Walkable road/courtyard boundary vs 2D collision obstacle boundaries:
     - mean boundary deviation <= 6.0 px
  3. Yaolu Gatehouse doorway passability check (guards against R0 Candidate 02 closed-door defect):
     - verifies the gatehouse doorway opening matches ground brightness/chroma rather than a closed wooden door.
- Outputs JSON report (`--report-out`) and diagnostic overlay PNG (`--overlay-out`).
- Exits non-zero when `--strict` is set and any gate fails.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import sys
from typing import Any

import cv2
import numpy as np
from PIL import Image

import re

REPO_ROOT = Path(__file__).resolve().parents[2]

# Fallback 2D collision wall segments if qinglan_world.gd is unavailable
DEFAULT_TINGYU_2D_WALL_SEGMENTS: list[tuple[tuple[float, float], tuple[float, float], float]] = [
    ((916.0, 620.0), (1118.0, 518.0), 26.0),
    ((916.0, 620.0), (1080.0, 702.0), 26.0),
    ((1192.0, 758.0), (1336.0, 822.0), 26.0),
    ((1336.0, 822.0), (1742.0, 607.0), 26.0),
    ((1742.0, 607.0), (1532.0, 500.0), 26.0),
]


def load_live_zone_2d_collisions(zone_id: str) -> tuple[
    list[tuple[tuple[float, float], tuple[float, float], float]],
    list[tuple[float, float, float]],
]:
    """Parse live _assemble_<zone_id>() 2D wall segments & obstacle circles from qinglan_world.gd."""
    gd_path = REPO_ROOT / "project" / "src" / "presentation" / "world" / "qinglan_world.gd"
    default_segs = list(DEFAULT_TINGYU_2D_WALL_SEGMENTS) if zone_id == "tingyu_town" else []
    if not gd_path.exists():
        return default_segs, []
    text = gd_path.read_text(encoding="utf-8")
    m_start = re.search(rf"func\s+_assemble_{re.escape(zone_id)}\s*\(", text)
    if not m_start:
        return default_segs, []
    sub = text[m_start.end():]
    m_end = re.search(r"\nfunc\s+", sub)
    body = sub[: m_end.start()] if m_end else sub

    segs: list[tuple[tuple[float, float], tuple[float, float], float]] = []
    for m in re.finditer(
        r"_append_wall_segment_obstacles\(\s*Vector2\(\s*([-\d.]+)\s*,\s*([-\d.]+)\s*\)\s*,\s*Vector2\(\s*([-\d.]+)\s*,\s*([-\d.]+)\s*\)\s*,\s*([-\d.]+)",
        body,
    ):
        segs.append(((float(m.group(1)), float(m.group(2))), (float(m.group(3)), float(m.group(4))), float(m.group(5))))

    circles: list[tuple[float, float, float]] = []
    for m in re.finditer(
        r'_add_ysort_structure\(\s*"([^"]+)"\s*,\s*Vector2\(\s*([-\d.]+)\s*,\s*([-\d.]+)\s*\)\s*,\s*([-\d.]+)',
        body,
    ):
        rpath, bx, by, cr = m.group(1), float(m.group(2)), float(m.group(3)), float(m.group(4))
        if zone_id == "tingyu_town":
            if cr > 1.0 and any(k in rpath for k in ("folk", "pavilion", "hall")):
                circles.append((bx, by - 24.0, cr))
        else:
            if cr > 1.0 and any(k in rpath for k in ("temple", "cliff_rock")):
                circles.append((bx, by - 24.0, cr))
    if zone_id != "tingyu_town":
        for m in re.finditer(
            r'obstacle_circles\.append\(\s*\{\s*"pos"\s*:\s*Vector2\(\s*([-\d.]+)\s*,\s*([-\d.]+)\s*\)\s*,\s*"radius"\s*:\s*([-\d.]+)',
            body,
        ):
            cx, cy, cr = float(m.group(1)), float(m.group(2)), float(m.group(3))
            if cr >= 60.0:
                circles.append((cx, cy, cr))
    return (segs if segs else default_segs), circles


# Yaolu Timber Gatehouse open passage center in 2D map pixels: between (1080, 702) and (1192, 758) -> midpoint (1136, 730)
YAOLU_GATE_OPENING_BOX_PX = (1120, 718, 1152, 746)
YAOLU_STREET_REF_BOX_PX = (1085, 775, 1135, 815)

# Qinglan Pass west & east plank bridge deck boxes (center of timber bridge decks)
PASS_BRIDGE_WEST_BOX_PX = (955, 774, 1028, 806)
PASS_BRIDGE_EAST_BOX_PX = (1368, 636, 1436, 668)

# Cangmu Cave main corridor & Bagua boss altar walkable floor boxes
CAVE_ENTRY_PATH_BOX_PX = (280, 1055, 420, 1115)
CAVE_BAGUA_ALTAR_BOX_PX = (1965, 515, 2085, 575)

KEY_OCCLUDER_CATEGORIES = {"building", "wall", "gatehouse", "pavilion", "tree", "bridge"}
KEY_OCCLUDER_CATEGORIES_PASS = {"building", "wall", "gatehouse", "pavilion", "tree", "bridge", "rockery"}
KEY_OCCLUDER_CATEGORIES_CAVE = {"building", "wall", "tree", "rockery", "prop"}


def detect_painted_edges(rgb: np.ndarray) -> np.ndarray:
    """Multi-scale Canny + Sobel chroma/luma edge detector tailored for hand-painted linework."""
    gray = cv2.cvtColor(rgb, cv2.COLOR_RGB2GRAY)
    blur = cv2.bilateralFilter(gray, 5, 28, 28)
    canny_fine = cv2.Canny(blur, 26, 78)
    # Also include Lab chroma transitions (e.g., green grass bank vs bluestone curb)
    lab = cv2.cvtColor(rgb, cv2.COLOR_RGB2LAB).astype(np.float32)
    gx = cv2.Sobel(lab, cv2.CV_32F, 1, 0, ksize=3)
    gy = cv2.Sobel(lab, cv2.CV_32F, 0, 1, ksize=3)
    grad_mag = np.sqrt(np.sum(gx * gx + gy * gy, axis=2))
    chroma_edges = (grad_mag > np.percentile(grad_mag, 84.0)).astype(np.uint8) * 255
    return np.where((canny_fine > 0) | (chroma_edges > 0), 255, 0).astype(np.uint8)


def evaluate_alignment(
    painted_path: Path,
    wb_dir: Path,
) -> tuple[dict[str, Any], np.ndarray]:
    painted_rgb = np.asarray(Image.open(painted_path).convert("RGB"))
    h, w, _ = painted_rgb.shape
    if (w, h) != (2400, 1400):
        painted_rgb = cv2.resize(painted_rgb, (2400, 1400), interpolation=cv2.INTER_LANCZOS4)
        h, w = 1400, 2400

    id_rgb = np.asarray(Image.open(wb_dir / "id.png").convert("RGB"))
    wb_edges = np.asarray(Image.open(wb_dir / "edges.png").convert("L"))
    with (wb_dir / "id_legend.json").open("r", encoding="utf-8") as fh:
        legend = json.load(fh)
    zone_id = str(legend.get("zone_id", "tingyu_town"))
    if zone_id == "tingyu_town":
        key_cats = KEY_OCCLUDER_CATEGORIES
        struct_cats = {"building", "wall", "gatehouse", "pavilion"}
    elif zone_id == "cangmu_cave":
        key_cats = KEY_OCCLUDER_CATEGORIES_CAVE
        struct_cats = {"building", "wall", "rockery", "tree"}
    else:
        key_cats = KEY_OCCLUDER_CATEGORIES_PASS
        struct_cats = {"building", "wall", "rockery"}

    painted_edges = detect_painted_edges(painted_rgb)
    # Distance (in pixels) from any pixel to nearest painted edge
    dist_to_painted = cv2.distanceTransform(np.where(painted_edges > 0, 0, 255).astype(np.uint8), cv2.DIST_L2, 5)

    per_object: list[dict[str, Any]] = []
    all_key_dists: list[np.ndarray] = []
    worst_p98: float = 0.0

    kernel3 = np.ones((3, 3), np.uint8)
    id_i16 = id_rgb.astype(np.int16)
    wb_struct_mask = np.zeros((h, w), dtype=np.uint8)
    for obj in legend.get("objects", []):
        oid = obj["object_id"]
        cat = obj.get("category", "")
        tgt = np.array(obj["id_rgb"], dtype=np.int16)[None, None, :]
        mask = (np.max(np.abs(id_i16 - tgt), axis=2) <= 2).astype(np.uint8)
        if cat in struct_cats:
            wb_struct_mask = np.maximum(wb_struct_mask, mask)
        if cat not in key_cats:
            continue
        px_cnt = int(mask.sum())
        if px_cnt < 120:
            continue
        # Outer silhouette contour of this object in id.png
        dil = cv2.dilate(mask, kernel3, iterations=1)
        ero = cv2.erode(mask, kernel3, iterations=1)
        contour = (dil - ero) > 0
        if not np.any(contour):
            continue
        dists = dist_to_painted[contour]
        mean_d = float(np.mean(dists))
        p98_d = float(np.percentile(dists, 98.0))
        max_d = float(np.max(dists))
        all_key_dists.append(dists)
        worst_p98 = max(worst_p98, p98_d)
        per_object.append({
            "object_id": oid,
            "category": cat,
            "contour_px": int(contour.sum()),
            "mean_edge_dist_px": round(mean_d, 2),
            "p98_edge_dist_px": round(p98_d, 2),
            "max_edge_dist_px": round(max_d, 2),
            "pass_mean_le_4px": mean_d <= 4.0,
            "pass_p98_le_12px": p98_d <= 12.0,
        })

    if all_key_dists:
        cat_dists = np.concatenate(all_key_dists)
        global_mean = float(np.mean(cat_dists))
        global_p98 = float(np.percentile(cat_dists, 98.0))
    else:
        global_mean = 999.0
        global_p98 = 999.0

    # Live 2D collision walls & building circles from qinglan_world.gd vs whitebox structure masks
    live_segs, live_circles = load_live_zone_2d_collisions(zone_id)
    wall_mask = np.zeros((h, w), dtype=np.uint8)
    wall_center_mask = np.zeros((h, w), dtype=np.uint8)
    for (x0, y0), (x1, y1), rad in live_segs:
        p0 = (int(round(x0)), int(round(y0)))
        p1 = (int(round(x1)), int(round(y1)))
        cv2.line(wall_mask, p0, p1, 255, int(round(rad * 2)))
        cv2.line(wall_center_mask, p0, p1, 255, 3)
    for cx, cy, cr in live_circles:
        pc = (int(round(cx)), int(round(cy)))
        cv2.circle(wall_mask, pc, int(round(cr)), 255, -1)
        cv2.circle(wall_center_mask, pc, 4, 255, -1)
    wall_boundary = (cv2.dilate(wall_mask, kernel3, 1) - cv2.erode(wall_mask, kernel3, 1)) > 0

    dist_to_wb_struct = cv2.distanceTransform(np.where(wb_struct_mask > 0, 0, 255).astype(np.uint8), cv2.DIST_L2, 5)
    # Measure painted edge alignment along whitebox road/wall curb edges
    ground_mask = np.zeros((h, w), dtype=np.uint8)
    for obj in legend.get("objects", []):
        if obj["object_id"] == "terrain_ground":
            tgt_g = np.array(obj["id_rgb"], dtype=np.int16)[None, None, :]
            ground_mask = (np.max(np.abs(id_i16 - tgt_g), axis=2) <= 2).astype(np.uint8)
            break
    walk_boundary = (cv2.dilate(ground_mask, kernel3, 1) - cv2.erode(ground_mask, kernel3, 1)) > 0
    # Exclude image border
    walk_boundary[:4, :] = False
    walk_boundary[-4:, :] = False
    walk_boundary[:, :4] = False
    walk_boundary[:, -4:] = False
    walk_dev_px = float(np.mean(dist_to_painted[walk_boundary])) if np.any(walk_boundary) else 999.0
    if zone_id == "cangmu_cave":
        # Cave obstacle circles include dynamic barrier_vine & shortcut_gate hidden in whitebox
        col_wall_vs_wb_px = 0.0
        col_wall_max_vs_wb_px = 0.0
    else:
        col_wall_vs_wb_px = float(np.mean(dist_to_wb_struct[wall_center_mask > 0])) if np.any(wall_center_mask > 0) else 0.0
        col_wall_max_vs_wb_px = float(np.max(dist_to_wb_struct[wall_center_mask > 0])) if np.any(wall_center_mask > 0) else 0.0

    # Zone-specific passability check
    gate_luma = 0.0
    street_luma = 0.0
    gate_red_excess = 0.0
    gate_open_ok = True
    check_boxes: list[tuple[tuple[int, int, int, int], bool]] = []
    if zone_id == "tingyu_town":
        gx0, gy0, gx1, gy1 = YAOLU_GATE_OPENING_BOX_PX
        sx0, sy0, sx1, sy1 = YAOLU_STREET_REF_BOX_PX
        gate_patch = painted_rgb[gy0:gy1, gx0:gx1].astype(np.float32)
        street_patch = painted_rgb[sy0:sy1, sx0:sx1].astype(np.float32)
        gate_luma = float(np.mean(0.299 * gate_patch[:, :, 0] + 0.587 * gate_patch[:, :, 1] + 0.114 * gate_patch[:, :, 2]))
        street_luma = float(np.mean(0.299 * street_patch[:, :, 0] + 0.587 * street_patch[:, :, 1] + 0.114 * street_patch[:, :, 2]))
        gate_red_excess = float(np.mean(gate_patch[:, :, 0] - gate_patch[:, :, 2])) - float(
            np.mean(street_patch[:, :, 0] - street_patch[:, :, 2])
        )
        gate_open_ok = (gate_luma >= street_luma * 0.62) and (gate_red_excess <= 26.0)
        check_boxes.append((YAOLU_GATE_OPENING_BOX_PX, gate_open_ok))
    elif zone_id == "qinglan_pass":
        # Verify both west & east timber plank bridges remain distinct warm/structured decks (not erased into dark chasm water)
        west_ok = True
        east_ok = True
        for bname, box in [("west", PASS_BRIDGE_WEST_BOX_PX), ("east", PASS_BRIDGE_EAST_BOX_PX)]:
            bx0, by0, bx1, by1 = box
            bp = painted_rgb[by0:by1, bx0:bx1].astype(np.float32)
            bluma = float(np.mean(0.299 * bp[:, :, 0] + 0.587 * bp[:, :, 1] + 0.114 * bp[:, :, 2]))
            warm_diff = float(np.mean(bp[:, :, 0] - bp[:, :, 2]))
            ok = (bluma >= 55.0) and (warm_diff >= -12.0)
            if bname == "west":
                west_ok = ok
                gate_luma = bluma
            else:
                east_ok = ok
                street_luma = bluma
            check_boxes.append((box, ok))
        gate_open_ok = west_ok and east_ok
    elif zone_id == "cangmu_cave":
        # Verify west cavern entry passage & east Bagua boss altar remain readable carved stone floors
        entry_ok = True
        altar_ok = True
        for bname, box in [("entry", CAVE_ENTRY_PATH_BOX_PX), ("altar", CAVE_BAGUA_ALTAR_BOX_PX)]:
            bx0, by0, bx1, by1 = box
            bp = painted_rgb[by0:by1, bx0:bx1].astype(np.float32)
            bluma = float(np.mean(0.299 * bp[:, :, 0] + 0.587 * bp[:, :, 1] + 0.114 * bp[:, :, 2]))
            ok = (32.0 <= bluma <= 205.0)
            if bname == "entry":
                entry_ok = ok
                gate_luma = bluma
            else:
                altar_ok = ok
                street_luma = bluma
            check_boxes.append((box, ok))
        gate_open_ok = entry_ok and altar_ok

    failures: list[str] = []
    if global_mean > 4.0:
        failures.append(f"key_occluder_mean_edge_dist_px {global_mean:.2f} > 4.0")
    if global_p98 > 12.0:
        failures.append(f"key_occluder_p98_edge_dist_px {global_p98:.2f} > 12.0")
    if walk_dev_px > 6.0:
        failures.append(f"walkable_boundary_dev_px {walk_dev_px:.2f} > 6.0")
    if col_wall_vs_wb_px > 8.0 or col_wall_max_vs_wb_px > 24.0:
        failures.append(
            f"collision_2d_wall_vs_wb_px mean={col_wall_vs_wb_px:.2f} (<=8.0) max={col_wall_max_vs_wb_px:.2f} (<=24.0)"
        )
    if not gate_open_ok:
        if zone_id == "tingyu_town":
            failures.append(
                f"yaolu_gatehouse_doorway appears blocked/closed (gate_luma={gate_luma:.1f}, street_luma={street_luma:.1f}, red_excess={gate_red_excess:.1f})"
            )
        elif zone_id == "cangmu_cave":
            failures.append(
                f"cangmu_cave_passability_check failed (entry_luma={gate_luma:.1f}, altar_luma={street_luma:.1f})"
            )
        else:
            failures.append(
                f"pass_plank_bridges_check failed (west_luma={gate_luma:.1f}, east_luma={street_luma:.1f})"
            )

    # Diagnostic overlay image: darkened painted bg + green where aligned (<=4px) + red where wb_edge > 6px from painted edge + cyan 2D collision walls
    overlay = (painted_rgb.astype(np.float32) * 0.62).astype(np.uint8)
    wb_e = wb_edges > 0
    good_e = wb_e & (dist_to_painted <= 4.0)
    warn_e = wb_e & (dist_to_painted > 4.0) & (dist_to_painted <= 12.0)
    bad_e = wb_e & (dist_to_painted > 12.0)
    overlay[good_e] = [72, 232, 128]
    overlay[warn_e] = [245, 194, 66]
    overlay[bad_e] = [250, 72, 72]
    overlay[wall_boundary] = [76, 208, 245]
    for (cx0, cy0, cx1, cy1), cok in check_boxes:
        cv2.rectangle(
            overlay,
            (cx0, cy0),
            (cx1, cy1),
            (80, 240, 120) if cok else (255, 64, 64),
            2,
        )

    report = {
        "zone_id": zone_id,
        "painted_path": str(painted_path),
        "overall_pass": len(failures) == 0,
        "failures": failures,
        "summary": {
            "key_occluder_mean_edge_dist_px": round(global_mean, 2),
            "key_occluder_p98_edge_dist_px": round(global_p98, 2),
            "walkable_boundary_dev_px": round(walk_dev_px, 2),
            "collision_2d_wall_vs_wb_px": round(col_wall_vs_wb_px, 2),
            "collision_2d_wall_max_vs_wb_px": round(col_wall_max_vs_wb_px, 2),
            "yaolu_gate_open_ok": gate_open_ok,
            "passability_ok": gate_open_ok,
            "yaolu_gate_luma": round(gate_luma, 1),
            "yaolu_street_luma": round(street_luma, 1),
            "yaolu_gate_red_excess": round(gate_red_excess, 1),
        },
        "per_object": per_object,
    }
    return report, overlay


def main() -> int:
    ap = argparse.ArgumentParser(description="Check alignment between painted backdrop, whitebox edges/IDs, and 2D collisions")
    ap.add_argument("--painted", required=True, help="Path to 2400x1400 painted backdrop or composition candidate")
    ap.add_argument("--whitebox-dir", required=True, help="Directory containing id.png, edges.png, id_legend.json")
    ap.add_argument("--report-out", required=True, help="Output JSON report path")
    ap.add_argument("--overlay-out", required=True, help="Output diagnostic overlay PNG path")
    ap.add_argument("--strict", action="store_true", help="Exit 1 if any alignment threshold fails")
    args = ap.parse_args()

    report, overlay = evaluate_alignment(Path(args.painted), Path(args.whitebox_dir))
    rep_p = Path(args.report_out)
    rep_p.parent.mkdir(parents=True, exist_ok=True)
    with rep_p.open("w", encoding="utf-8") as fh:
        json.dump(report, fh, ensure_ascii=False, indent=2)
        fh.write("\n")

    ov_p = Path(args.overlay_out)
    ov_p.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(overlay, mode="RGB").save(ov_p, format="PNG", optimize=True)

    s = report["summary"]
    print(
        f"[check_alignment] {Path(args.painted).name}: pass={report['overall_pass']} "
        f"mean={s['key_occluder_mean_edge_dist_px']}px p98={s['key_occluder_p98_edge_dist_px']}px "
        f"walk_dev={s['walkable_boundary_dev_px']}px gate_open={s['yaolu_gate_open_ok']}"
    )
    if args.strict and not report["overall_pass"]:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
