"""Read-only verification of this portable Tripo master archive (stdlib only)."""
from pathlib import Path
import hashlib
import json
import struct
import sys


def _require(cond, message):
    if not cond:
        raise ValueError(message)


def verify(root):
    results, errors, file_count = [], [], 0
    for record in sorted(root.glob('[0-9][0-9]-*/provenance.json')):
        data = json.loads(record.read_text())
        folder = record.parent
        try:
            for name, expected in data['files'].items():
                path = (folder / name).resolve()
                _require(path.is_relative_to(folder.resolve()), 'Path escapes asset directory')
                _require(path.is_file(), 'Missing ' + name)
                raw = path.read_bytes()
                _require(len(raw) == expected['bytes'], 'Length mismatch ' + name)
                _require(hashlib.sha256(raw).hexdigest() == expected['sha256'], 'SHA-256 mismatch ' + name)
                file_count += 1
                if path.suffix == '.glb':
                    _require(struct.unpack_from('<4sII', raw) == (b'glTF', 2, len(raw)), 'Invalid GLB ' + name)
            final = folder / data['asset_file']
            digest = hashlib.sha256(final.read_bytes()).hexdigest()
            _require(digest == data['controller_acceptance']['sha256'], 'Acceptance SHA differs')
            _require(data['tools'] and all(data['tools']), 'Missing generation tools')
            _require(data['original_prompt'] and data['generated_date'], 'Missing source/date')
            _require((folder / 'LICENSE.md').is_file(), 'Missing license record')
            results.append({'asset': data['asset_file'], 'sha256': digest, 'passed': True})
        except Exception as exc:
            errors.append({'asset': data.get('asset_file', folder.name), 'error': str(exc)})
    expected_source = '43fc2e29d0965a665f789ab6c41821acc1a1459b496a89e35e5a27ee610aa674'
    if hashlib.sha256((root / 'input.txt').read_bytes()).hexdigest() != expected_source:
        errors.append({'file': 'input.txt', 'error': 'Frozen original-input SHA-256 differs'})
    report = {'assets_verified': len(results), 'files_verified': file_count,
              'errors': errors, 'results': results,
              'limits': 'Hashes and GLB headers verify archived integrity, not animation naturalness or runtime integration.'}
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return 1 if errors or not results else 0


if __name__ == '__main__':
    sys.exit(verify(Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parent))
