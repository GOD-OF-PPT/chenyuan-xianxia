#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-$(command -v godot || echo "$HOME/.local/bin/godot")}"

if [[ ! -x "$GODOT_BIN" ]]; then
  echo "Error: Godot 4.3 binary not found at $GODOT_BIN" >&2
  exit 1
fi

echo "==> [1/5] Verifying asset provenance & SHA-256 manifest..."
python3 "$ROOT_DIR/tools/manifest_guard.py" --check

TEMPLATES_SRC="${GODOT_TEMPLATES_DIR:-$HOME/.local/share/godot/export_templates}"
SCRATCH_PARENT="${CHENYUAN_SCRATCH_DIR:-$HOME/.gemini/jetski/scratch}"
mkdir -p "$SCRATCH_PARENT"
EXP_SCRATCH="$(mktemp -d "$SCRATCH_PARENT/export_builds.XXXXXX")"
cleanup_export_scratch() {
  rm -rf "$EXP_SCRATCH"
}
trap cleanup_export_scratch EXIT

run_isolated_export() {
  local tag="$1"
  shift
  local sub="$EXP_SCRATCH/$tag"
  mkdir -p "$sub/xdg_data/godot" "$sub/xdg_config" "$sub/xdg_cache" "$sub/tmp"
  if [[ -d "$TEMPLATES_SRC" ]]; then
    ln -sfn "$TEMPLATES_SRC" "$sub/xdg_data/godot/export_templates"
  fi
  XDG_DATA_HOME="$sub/xdg_data" \
  XDG_CONFIG_HOME="$sub/xdg_config" \
  XDG_CACHE_HOME="$sub/xdg_cache" \
  TMPDIR="$sub/tmp" \
  TEMP="$sub/tmp" \
  TMP="$sub/tmp" \
  "$@"
}

if [[ "${SKIP_IMPORT_WARMUP:-0}" != "1" ]]; then
  echo "==> [2/5] Warming project import cache sequentially..."
  run_isolated_export import_warmup "$GODOT_BIN" --headless --audio-driver Dummy --path "$ROOT_DIR/project" --import
else
  echo "==> [2/5] Skipping import warm-up (already warmed by import barrier)..."
fi

rm -rf "$ROOT_DIR/builds/web" "$ROOT_DIR/builds/linux" "$ROOT_DIR/builds/windows"
mkdir -p "$ROOT_DIR/builds/web" "$ROOT_DIR/builds/linux" "$ROOT_DIR/builds/windows"

echo "==> [3/5] Exporting Web WASM build (builds/web/index.html)..."
run_isolated_export web "$GODOT_BIN" --headless --audio-driver Dummy --path "$ROOT_DIR/project" --export-release "Web" "$ROOT_DIR/builds/web/index.html"
python3 "$ROOT_DIR/tools/postprocess_web_export.py"

python3 - "$ROOT_DIR/project" "$ROOT_DIR/builds/web" <<'PYEOF'
import json
import sys
from pathlib import Path

project_dir = Path(sys.argv[1])
web_dir = Path(sys.argv[2])
n_painted_zones = 0
painted_dir = project_dir / "data" / "painted_bg"
if painted_dir.is_dir():
    for jpath in sorted(painted_dir.glob("*.json")):
        try:
            doc = json.loads(jpath.read_text(encoding="utf-8"))
        except Exception:
            continue
        if not isinstance(doc, dict) or not bool(doc.get("enabled", False)):
            continue
        backdrop_ref = str(doc.get("backdrop", ""))
        if backdrop_ref.startswith("res://") and (project_dir / backdrop_ref[len("res://"):]).is_file():
            n_painted_zones += 1

limit_mib = 85 + 6 * n_painted_zones
limit_bytes = limit_mib * 1024 * 1024
pck = (web_dir / "index.pck").stat().st_size
wasm = (web_dir / "index.wasm").stat().st_size
total = pck + wasm
mib = total / (1024.0 * 1024.0)
print(
    f"==> Web bundle budget check: index.pck ({pck:,} B) + index.wasm ({wasm:,} B) = {mib:.2f} MiB "
    f"(limit < {limit_mib:.2f} MiB; active_painted_zones={n_painted_zones})"
)
if total >= limit_bytes:
    print(f"ERROR: Web bundle {mib:.2f} MiB exceeds {limit_mib:.2f} MiB budget ceiling!", file=sys.stderr)
    sys.exit(1)
PYEOF

echo "==> [4/5] Exporting Linux x86_64 standalone build (builds/linux/chenyuan-xianxia.x86_64)..."
run_isolated_export linux "$GODOT_BIN" --headless --audio-driver Dummy --path "$ROOT_DIR/project" --export-release "Linux" "$ROOT_DIR/builds/linux/chenyuan-xianxia.x86_64"
chmod +x "$ROOT_DIR/builds/linux/chenyuan-xianxia.x86_64"

echo "==> [5/5] Exporting Windows Desktop x86_64 build (builds/windows/chenyuan-xianxia.exe)..."
run_isolated_export windows "$GODOT_BIN" --headless --audio-driver Dummy --path "$ROOT_DIR/project" --export-release "Windows Desktop" "$ROOT_DIR/builds/windows/chenyuan-xianxia.exe"

echo "==> Export complete! Artifact summary:"
du -sh "$ROOT_DIR/builds/web" "$ROOT_DIR/builds/linux" "$ROOT_DIR/builds/windows"
