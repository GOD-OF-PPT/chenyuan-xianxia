#!/usr/bin/env python3
"""Helper invoked by render_whitebox.gd to emit 16-bit depth16.png, edges.png, and bbox-enriched id_legend.json."""

from __future__ import annotations

import json
import os
import sys

import cv2
import numpy as np


def main() -> int:
    if len(sys.argv) < 2:
        print("Usage: postprocess_whitebox.py <whitebox_out_dir>", file=sys.stderr)
        return 2
    out_dir = sys.argv[1]

    id_bgr = cv2.imread(os.path.join(out_dir, "id.png"), cv2.IMREAD_COLOR)
    if id_bgr is None:
        raise FileNotFoundError(f"Missing id.png in {out_dir}")
    id_rgb = cv2.cvtColor(id_bgr, cv2.COLOR_BGR2RGB)

    drg_p = os.path.join(out_dir, "_tmp_depth_rg.png")
    nrm_p = os.path.join(out_dir, "_tmp_normals.png")
    drg_bgr = cv2.imread(drg_p, cv2.IMREAD_COLOR)
    nrm_bgr = cv2.imread(nrm_p, cv2.IMREAD_COLOR)
    if drg_bgr is None or nrm_bgr is None:
        raise FileNotFoundError("Missing _tmp_depth_rg.png or _tmp_normals.png")

    drg_rgb = cv2.cvtColor(drg_bgr, cv2.COLOR_BGR2RGB)
    nrm_rgb = cv2.cvtColor(nrm_bgr, cv2.COLOR_BGR2RGB).astype(np.float32) / 255.0 * 2.0 - 1.0

    # Reconstruct genuine 16-bit linear orthographic depth (R=high byte, G=low byte)
    depth_u16 = (drg_rgb[:, :, 0].astype(np.uint16) << 8) | drg_rgb[:, :, 1].astype(np.uint16)
    cv2.imwrite(os.path.join(out_dir, "depth16.png"), depth_u16)

    # Discontinuity edges from object ID changes + normal discontinuities + depth jumps
    id_code = (
        (id_rgb[:, :, 0].astype(np.int32) << 16)
        | (id_rgb[:, :, 1].astype(np.int32) << 8)
        | id_rgb[:, :, 2].astype(np.int32)
    )
    id_edge = np.zeros(id_code.shape, dtype=bool)
    id_edge[:, 1:] |= id_code[:, 1:] != id_code[:, :-1]
    id_edge[1:, :] |= id_code[1:, :] != id_code[:-1, :]

    n_norm = np.linalg.norm(nrm_rgb, axis=2, keepdims=True)
    n_unit = np.where(n_norm > 1e-3, nrm_rgb / np.maximum(n_norm, 1e-6), 0.0)
    dot_x = np.sum(n_unit[:, 1:, :] * n_unit[:, :-1, :], axis=2)
    dot_y = np.sum(n_unit[1:, :, :] * n_unit[:-1, :, :], axis=2)
    nrm_edge = np.zeros(id_code.shape, dtype=bool)
    nrm_edge[:, 1:] |= dot_x < 0.80
    nrm_edge[1:, :] |= dot_y < 0.80

    depth_f = depth_u16.astype(np.float32) / 65535.0 * 50.0
    dep_edge = np.zeros(id_code.shape, dtype=bool)
    dep_edge[:, 1:] |= np.abs(depth_f[:, 1:] - depth_f[:, :-1]) > 0.24
    dep_edge[1:, :] |= np.abs(depth_f[1:, :] - depth_f[:-1, :]) > 0.24

    edges_u8 = np.where(id_edge | nrm_edge | dep_edge, 255, 0).astype(np.uint8)
    cv2.imwrite(os.path.join(out_dir, "edges.png"), edges_u8)

    legend_path = os.path.join(out_dir, "id_legend.json")
    with open(legend_path, "r", encoding="utf-8") as fh:
        doc = json.load(fh)
    id_i16 = id_rgb.astype(np.int16)
    for obj in doc.get("objects", []):
        tgt = np.array(obj["id_rgb"], dtype=np.int16)[None, None, :]
        m = np.max(np.abs(id_i16 - tgt), axis=2) <= 7
        ys, xs = np.where(m)
        if len(xs) > 0:
            actual_rgb = [int(id_rgb[ys[0], xs[0], c]) for c in range(3)]
            obj["id_rgb"] = actual_rgb
            obj["id_hex"] = "#%02x%02x%02x" % (actual_rgb[0], actual_rgb[1], actual_rgb[2])
            obj["pixel_count"] = int(len(xs))
            obj["bbox_px"] = [int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())]
            obj["mask_top_py"] = int(ys.min())
        else:
            obj["pixel_count"] = 0
    with open(legend_path, "w", encoding="utf-8") as fh:
        json.dump(doc, fh, ensure_ascii=False, indent=2)
        fh.write("\n")

    os.remove(drg_p)
    os.remove(nrm_p)
    return 0


if __name__ == "__main__":
    sys.exit(main())
