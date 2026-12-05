"""Independent read-only GLB/triangle/4K/PBR/static check for source masters."""
from pathlib import Path
import json
import sys
from source_inspect import inspect


def main(root):
    manifest = json.loads((root / 'delivery-manifest.json').read_text())
    results, errors = [], []
    for item in manifest['assets']:
        try:
            path = root / item['source_file']
            info = inspect(path)
            assert info['sha256'] == item['sha256'], 'Source SHA differs'
            assert info['triangles'] <= item['face_limit'], 'Triangle cap exceeded'
            assert len(info['textures']) >= 3 and all(v == [4096, 4096] for v in info['textures']), '4K maps missing'
            assert info['materials'] and all(all(v.values()) for v in info['materials']), 'PBR slots missing'
            assert not info['skins'] and not info['animations'], 'Unexpected rig or animation'
            results.append({'asset_id': item['asset_id'], 'triangles': info['triangles'], 'passed': True})
        except Exception as exc:
            errors.append({'asset_id': item['asset_id'], 'error': str(exc)})
    print(json.dumps({'sources_checked': len(results), 'errors': errors, 'results': results,
                      'limits': 'Numerical/source integrity only; rendered quality, targetscale, runtimeLOD and game integration are separate.'}, ensure_ascii=False))
    return bool(errors) or not results


if __name__ == '__main__':
    sys.exit(main(Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent))
