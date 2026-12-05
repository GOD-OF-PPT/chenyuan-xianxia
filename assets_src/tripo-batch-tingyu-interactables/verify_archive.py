"""Read-only integrity check for original Tingyu Tripo masters, stdlib only."""
from pathlib import Path
import hashlib
import json
import struct
import sys


def main(root):
    count, files, errors = 0, 0, []
    for record in sorted(root.glob('[0-9][0-9]-*/provenance.json')):
        try:
            q = json.loads(record.read_text())
            for name, expected in q['files'].items():
                path = (record.parent / name).resolve()
                assert path.is_relative_to(record.parent.resolve()), 'Escaping path'
                raw = path.read_bytes()
                assert len(raw) == expected['bytes'], 'Length mismatch ' + name
                assert hashlib.sha256(raw).hexdigest() == expected['sha256'], 'SHA mismatch ' + name
                if path.suffix == '.glb':
                    assert struct.unpack_from('<4sII', raw) == (b'glTF', 2, len(raw)), 'GLB header mismatch'
                files += 1
            raw = (record.parent / q['source_file']).read_bytes()
            assert hashlib.sha256(raw).hexdigest() == q['controller_acceptance']['sha256']
            count += 1
        except Exception as exc:
            errors.append({'record': str(record.relative_to(root)), 'error': str(exc)})
    manifest = json.loads((root / 'delivery-manifest.json').read_text())
    assert hashlib.sha256((root / 'input.txt').read_bytes()).hexdigest() == manifest['input_sha256']
    print(json.dumps({'assets_verified': count, 'files_verified': files, 'errors': errors,
                      'scope': 'Original source-master integrity; runtime dimensions/LODs and game integration remain separate.'}, ensure_ascii=False))
    return bool(errors) or not count


if __name__ == '__main__':
    sys.exit(main(Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parent))
