#!/usr/bin/env python3
"""CP-03 / Painted Backdrop Spike: Gemini Backdrop Generator & Provenance Logger.

Features & Compliance Guards (AGENTS.md & docs/plans/painted-bg-spike.md):
1. Zero Third-Party Input Guard (Spec 0.4 & 6.2): Rejects any input image path unless it resides
   inside `assets_src/painted_bg/` or is registered in `docs/asset-manifest.json`.
2. Environment-Only API Key (Spec 0.5): Reads `GEMINI_API_KEY` or `GOOGLE_API_KEY` exclusively
   from environment variables; never writes secrets to logs, JSONL, or stdout.
3. Supports two deterministic modes:
   - `generate`: Calls Gemini REST API (`generativelanguage.googleapis.com`) for whole-zone
     composition drafts (`--mode composition`) or overlapping tile refinements (`--mode tiles`),
     appending every call to `gen_log.jsonl`.
   - `register`: Validates inputs, normalizes dimensions (`2400x1400` for compositions or exact
     tile crop size for tiles), and appends verified SHA-256 provenance records to `gen_log.jsonl`.
"""

from __future__ import annotations

import argparse
import base64
from datetime import datetime, timezone
import hashlib
import io
import json
import os
from pathlib import Path
import sys
import urllib.error
import urllib.request
from typing import Any

from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[2]
MANIFEST_PATH = REPO_ROOT / "docs" / "asset-manifest.json"
PAINTED_SRC_ROOT = (REPO_ROOT / "assets_src" / "painted_bg").resolve()

# Default 6-tile grid covering 2400x1400 with >= 25% overlap (each tile 960x840 map pixels:
# X steps: [0..960], [720..1680], [1440..2400] -> 240px (25.0%) horizontal overlap
# Y steps: [0..840], [560..1400]               -> 280px (33.3%) vertical overlap)
DEFAULT_TILES_2400x1400: list[dict[str, Any]] = [
    {"tile_id": "tile_r0_c0", "x": 0, "y": 0, "w": 960, "h": 840},
    {"tile_id": "tile_r0_c1", "x": 720, "y": 0, "w": 960, "h": 840},
    {"tile_id": "tile_r0_c2", "x": 1440, "y": 0, "w": 960, "h": 840},
    {"tile_id": "tile_r1_c0", "x": 0, "y": 560, "w": 960, "h": 840},
    {"tile_id": "tile_r1_c1", "x": 720, "y": 560, "w": 960, "h": 840},
    {"tile_id": "tile_r1_c2", "x": 1440, "y": 560, "w": 960, "h": 840},
]


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def load_registered_asset_paths() -> set[Path]:
    if not MANIFEST_PATH.exists():
        return set()
    with MANIFEST_PATH.open("r", encoding="utf-8") as fh:
        doc = json.load(fh)
    out: set[Path] = set()
    for entry in doc.get("assets", []):
        rel = entry.get("path", "")
        if rel:
            out.add((REPO_ROOT / rel).resolve())
        src_rel = entry.get("source_path", "")
        if src_rel:
            out.add((REPO_ROOT / src_rel).resolve())
    return out


def verify_owned_inputs(input_paths: list[Path]) -> list[dict[str, str]]:
    """Enforce Spec 0.4 & 6.2: every input file must live in assets_src/painted_bg/ or asset-manifest.json."""
    registered = load_registered_asset_paths()
    verified: list[dict[str, str]] = []
    for p in input_paths:
        rp = p.resolve()
        if not rp.exists():
            raise FileNotFoundError(f"Input image does not exist: {p}")
        in_painted_src = (rp == PAINTED_SRC_ROOT) or (PAINTED_SRC_ROOT in rp.parents)
        in_manifest = rp in registered
        if not (in_painted_src or in_manifest):
            raise PermissionError(
                f"COMPLIANCE BLOCK (Spec 0.4 / 6.2): Input '{p}' is neither under "
                f"assets_src/painted_bg/ nor registered in docs/asset-manifest.json. "
                f"Third-party screenshots are strictly forbidden."
            )
        rel_str = str(rp.relative_to(REPO_ROOT)).replace("\\", "/")
        verified.append({"path": rel_str, "sha256": sha256_file(rp)})
    return verified


def call_gemini_image_api(
    model_name: str,
    prompt_text: str,
    image_paths: list[Path],
    api_key: str,
) -> bytes:
    url = f"https://generativelanguage.googleapis.com/v1beta/models/{model_name}:generateContent?key={api_key}"
    parts: list[dict[str, Any]] = []
    for ip in image_paths:
        ext = ip.suffix.lower()
        mime = "image/png" if ext == ".png" else "image/jpeg"
        b64 = base64.b64encode(ip.read_bytes()).decode("ascii")
        parts.append({"inline_data": {"mime_type": mime, "data": b64}})
    parts.append({"text": prompt_text})

    payload = {
        "contents": [{"parts": parts}],
        "generationConfig": {"responseModalities": ["TEXT", "IMAGE"]},
    }
    req = urllib.request.Request(
        url,
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=180) as resp:
            body = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as err:
        # Redact URL query string so API key never appears in error messages
        raise RuntimeError(f"Gemini API HTTP {err.code}: {err.reason}") from None

    for cand in body.get("candidates", []):
        for part in cand.get("content", {}).get("parts", []):
            inline = part.get("inlineData") or part.get("inline_data")
            if inline and inline.get("data"):
                return base64.b64decode(inline["data"])
    raise RuntimeError("Gemini API response did not contain an inline image part.")


def append_gen_log(log_path: Path, record: dict[str, Any]) -> None:
    log_path.parent.mkdir(parents=True, exist_ok=True)
    with log_path.open("a", encoding="utf-8") as fh:
        fh.write(json.dumps(record, ensure_ascii=False) + "\n")


def cmd_generate(args: argparse.Namespace) -> int:
    api_key = (os.environ.get("GEMINI_API_KEY") or os.environ.get("GOOGLE_API_KEY") or "").strip()
    if not api_key:
        print(
            "ERROR: Missing GEMINI_API_KEY / GOOGLE_API_KEY environment variable (Spec 0.5).",
            file=sys.stderr,
        )
        return 2

    zone_dir = REPO_ROOT / "assets_src" / "painted_bg" / args.zone
    wb_color = Path(args.whitebox).resolve() if args.whitebox else (zone_dir / "whitebox" / "color.png")
    style_refs = [Path(p).resolve() for p in args.style_ref]
    prompt_file = Path(args.prompt_file).resolve()
    if not prompt_file.exists():
        print(f"ERROR: Prompt template file not found: {prompt_file}", file=sys.stderr)
        return 2

    prompt_text = prompt_file.read_text(encoding="utf-8").strip()
    verified_inputs = verify_owned_inputs([wb_color] + style_refs)

    gen_dir = zone_dir / "gen"
    gen_dir.mkdir(parents=True, exist_ok=True)
    log_path = gen_dir / "gen_log.jsonl"

    if args.stage == "composition":
        for i in range(args.start_index, args.start_index + args.count):
            out_path = gen_dir / f"composition_{i:02d}.png"
            raw_bytes = call_gemini_image_api(args.model, prompt_text, [wb_color] + style_refs, api_key)
            with Image.open(io.BytesIO(raw_bytes)) as im:
                native_sz = list(im.size)
                rgb = im.convert("RGB")
                if rgb.size != (2400, 1400):
                    rgb = rgb.resize((2400, 1400), Image.Resampling.LANCZOS)
                rgb.save(out_path, format="PNG", optimize=True)
            rec = {
                "stage": "composition",
                "zone_id": args.zone,
                "candidate_id": f"composition_{i:02d}",
                "generated_at_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                "model": args.model,
                "prompt_file": str(prompt_file.relative_to(REPO_ROOT)),
                "prompt_sha256": sha256_file(prompt_file),
                "native_output_size": native_sz,
                "output_size": [2400, 1400],
                "inputs": verified_inputs,
                "third_party_inputs_used": False,
                "output_path": str(out_path.relative_to(REPO_ROOT)),
                "output_sha256": sha256_file(out_path),
            }
            append_gen_log(log_path, rec)
            print(f"[gen_backdrop] Generated {out_path.name} sha256={rec['output_sha256'][:16]}...")
    else:
        comp_path = Path(args.base_composition).resolve()
        comp_verified = verify_owned_inputs([comp_path])
        tiles_dir = gen_dir / "tiles"
        tiles_dir.mkdir(parents=True, exist_ok=True)
        wb_im = Image.open(wb_color).convert("RGB")
        comp_im = Image.open(comp_path).convert("RGB")
        for tspec in DEFAULT_TILES_2400x1400:
            tid = tspec["tile_id"]
            box = (tspec["x"], tspec["y"], tspec["x"] + tspec["w"], tspec["y"] + tspec["h"])
            wb_crop_p = tiles_dir / f"_{tid}_wb_input.png"
            comp_crop_p = tiles_dir / f"_{tid}_comp_input.png"
            wb_im.crop(box).save(wb_crop_p, format="PNG")
            comp_im.crop(box).save(comp_crop_p, format="PNG")
            tile_inputs = verify_owned_inputs([comp_crop_p, wb_crop_p] + style_refs)
            for v in range(1, args.count + 1):
                out_tile = tiles_dir / f"{tid}_v{v:02d}.png"
                raw_bytes = call_gemini_image_api(
                    args.model, prompt_text, [comp_crop_p, wb_crop_p] + style_refs, api_key
                )
                with Image.open(io.BytesIO(raw_bytes)) as tim:
                    native_sz = list(tim.size)
                    trgb = tim.convert("RGB")
                    if trgb.size != (tspec["w"], tspec["h"]):
                        trgb = trgb.resize((tspec["w"], tspec["h"]), Image.Resampling.LANCZOS)
                    trgb.save(out_tile, format="PNG", optimize=True)
                rec = {
                    "stage": "tile",
                    "zone_id": args.zone,
                    "tile_id": tid,
                    "tile_box": [tspec["x"], tspec["y"], tspec["w"], tspec["h"]],
                    "variant": v,
                    "generated_at_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                    "model": args.model,
                    "prompt_file": str(prompt_file.relative_to(REPO_ROOT)),
                    "prompt_sha256": sha256_file(prompt_file),
                    "native_output_size": native_sz,
                    "output_size": [tspec["w"], tspec["h"]],
                    "inputs": comp_verified + tile_inputs,
                    "third_party_inputs_used": False,
                    "output_path": str(out_tile.relative_to(REPO_ROOT)),
                    "output_sha256": sha256_file(out_tile),
                }
                append_gen_log(log_path, rec)
                print(f"[gen_backdrop] Generated {out_tile.name} sha256={rec['output_sha256'][:16]}...")
            wb_crop_p.unlink(missing_ok=True)
            comp_crop_p.unlink(missing_ok=True)
    return 0


def cmd_register(args: argparse.Namespace) -> int:
    """Validate compliance of inputs, normalize candidate image size, and record in gen_log.jsonl."""
    input_paths = [Path(p).resolve() for p in args.inputs]
    verified_inputs = verify_owned_inputs(input_paths)
    prompt_file = Path(args.prompt_file).resolve()
    if not prompt_file.exists():
        print(f"ERROR: Prompt file missing: {prompt_file}", file=sys.stderr)
        return 2

    src_img_path = Path(args.raw_image).resolve()
    if not src_img_path.exists():
        print(f"ERROR: Raw image missing: {src_img_path}", file=sys.stderr)
        return 2
    raw_sha = sha256_file(src_img_path)

    dst_path = Path(args.output).resolve()
    dst_path.parent.mkdir(parents=True, exist_ok=True)
    target_w, target_h = int(args.width), int(args.height)

    with Image.open(src_img_path) as im:
        native_sz = list(im.size)
        rgb = im.convert("RGB")
        if rgb.size != (target_w, target_h):
            rgb = rgb.resize((target_w, target_h), Image.Resampling.LANCZOS)
        rgb.save(dst_path, format="PNG", optimize=True)

    log_path = REPO_ROOT / "assets_src" / "painted_bg" / args.zone / "gen" / "gen_log.jsonl"
    rec = {
        "stage": args.stage,
        "zone_id": args.zone,
        "candidate_id": dst_path.stem,
        "generated_at_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "model": args.model,
        "prompt_file": str(prompt_file.relative_to(REPO_ROOT)),
        "prompt_sha256": sha256_file(prompt_file),
        "prompt_key": args.prompt_key,
        "native_output_size": native_sz,
        "output_size": [target_w, target_h],
        "inputs": verified_inputs,
        "third_party_inputs_used": False,
        "raw_artifact_sha256": raw_sha,
        "output_path": str(dst_path.relative_to(REPO_ROOT)),
        "output_sha256": sha256_file(dst_path),
    }
    append_gen_log(log_path, rec)
    print(f"[gen_backdrop] Registered {dst_path.name} ({target_w}x{target_h}) sha256={rec['output_sha256'][:16]}...")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="Gemini Painted Backdrop Generator & Provenance Logger")
    sub = ap.add_subparsers(dest="subcmd", required=True)

    g_p = sub.add_parser("generate", help="Call Gemini REST API using env GEMINI_API_KEY")
    g_p.add_argument("--zone", default="tingyu_town")
    g_p.add_argument("--stage", choices=["composition", "tiles"], default="composition")
    g_p.add_argument("--whitebox", default="")
    g_p.add_argument("--base-composition", default="")
    g_p.add_argument("--style-ref", action="append", required=True)
    g_p.add_argument("--prompt-file", required=True)
    g_p.add_argument("--model", default="gemini-2.5-flash-image-preview")
    g_p.add_argument("--count", type=int, default=10)
    g_p.add_argument("--start-index", type=int, default=1)

    r_p = sub.add_parser("register", help="Verify owned inputs and register generated image into gen_log.jsonl")
    r_p.add_argument("--zone", default="tingyu_town")
    r_p.add_argument("--stage", choices=["composition", "tile", "patch"], default="composition")
    r_p.add_argument("--raw-image", required=True)
    r_p.add_argument("--output", required=True)
    r_p.add_argument("--inputs", nargs="+", required=True)
    r_p.add_argument("--prompt-file", required=True)
    r_p.add_argument("--prompt-key", default="default")
    r_p.add_argument("--model", default="Gemini Image Generation (generate_image)")
    r_p.add_argument("--width", type=int, default=2400)
    r_p.add_argument("--height", type=int, default=1400)

    args = ap.parse_args()
    if args.subcmd == "generate":
        return cmd_generate(args)
    return cmd_register(args)


if __name__ == "__main__":
    sys.exit(main())
