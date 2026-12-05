#!/usr/bin/env python3
"""
Single source of truth version synchronizer (TA-09 / C13).
Reads root `VERSION` (e.g. `0.9.2-slice`) and stamps/verifies:
- `project/project.godot` (`config/version`)
- `project/src/game_state/save_manager.gd` (`const GAME_BUILD`)
- `project/src/presentation/ui/title_screen.gd` (fallback version)
- `project/src/presentation/ui/gu_character_showcase.gd` (reads ProjectSettings dynamically)
- `tools/postprocess_web_export.py` (Web loader banner)
- `tools/qa_capture/stage_gh_pages_release.py` (review pages & gh-pages header)

Usage:
  python3 tools/sync_version.py          # synchronize all targets from VERSION
  python3 tools/sync_version.py --check  # exit 1 if any target is out of sync
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read_version() -> str:
    vp = ROOT / "VERSION"
    if not vp.is_file():
        raise RuntimeError(f"Missing root VERSION file: {vp}")
    ver = vp.read_text(encoding="utf-8").strip()
    if not re.match(r"^\d+\.\d+\.\d+(-[A-Za-z0-9._-]+)?$", ver):
        raise RuntimeError(f"Invalid VERSION format: {ver!r}")
    return ver


def apply_rules(ver: str, check_only: bool) -> list[str]:
    short_ver = ver.split("-")[0]  # e.g. 0.9.2
    targets: list[tuple[Path, list[tuple[str, str]]]] = [
        (
            ROOT / "project/project.godot",
            [(r'config/version="[^"]+"', f'config/version="{ver}"')],
        ),
        (
            ROOT / "project/src/game_state/save_manager.gd",
            [(r'const GAME_BUILD: String = "[^"]+"', f'const GAME_BUILD: String = "{ver}"')],
        ),
        (
            ROOT / "project/src/presentation/ui/title_screen.gd",
            [
                (
                    r'ProjectSettings\.get_setting\("application/config/version", "[^"]+"\)',
                    f'ProjectSettings.get_setting("application/config/version", "{ver}")',
                )
            ],
        ),
        (
            ROOT / "tools/postprocess_web_export.py",
            [(r"青岚境 v[0-9]+\.[0-9]+\.[0-9]+(?:-[A-Za-z0-9._-]+)?", f"青岚境 v{ver}")],
        ),
        (
            ROOT / "tools/qa_capture/stage_gh_pages_release.py",
            [
                (r"闭环核验台 · v[0-9]+\.[0-9]+\.[0-9]+", f"闭环核验台 · v{short_ver}"),
            ],
        ),
    ]

    mismatches: list[str] = []
    for path, rules in targets:
        orig = path.read_text(encoding="utf-8")
        cur = orig
        for pat, repl in rules:
            new_cur, cnt = re.subn(pat, repl, cur)
            if cnt == 0:
                mismatches.append(f"{path.relative_to(ROOT)}: pattern not found: {pat}")
            cur = new_cur
        if cur != orig:
            if check_only:
                mismatches.append(f"{path.relative_to(ROOT)}: out of sync with VERSION={ver}")
            else:
                path.write_text(cur, encoding="utf-8")
                print(f"SYNCED {path.relative_to(ROOT)} -> {ver}")
    return mismatches


def main() -> None:
    check_only = "--check" in sys.argv
    ver = read_version()
    mismatches = apply_rules(ver, check_only)
    if mismatches:
        for m in mismatches:
            print("VERSION_SYNC_ERR:", m, file=sys.stderr)
        sys.exit(1)
    print(f"VERSION_SYNC_OK: {ver} ({'checked' if check_only else 'synced'})")


if __name__ == "__main__":
    main()
