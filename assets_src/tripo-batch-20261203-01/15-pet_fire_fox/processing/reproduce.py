"""Rebuild the accepted fox from original Studio raw40, without overwriting it."""
from pathlib import Path
import hashlib
import json
import shutil
import subprocess
import sys
import tempfile

p = Path(__file__).resolve().parent
folder = p.parent
expected = '3983e48a06dc9a98193f54f18459ca9e25805ab52575e736c4e0356eb986da6e'
raw_sha = '9eae4eda940775be0c3a3e147b4a404677f9b9bfaba123c95bd563e291dabf96'
fixed_sha = 'a451819623c2ae49a1e94fbf660a6056fd598aa958cf01d5b4d80c0d62ddef39'
digest = lambda path: hashlib.sha256(path.read_bytes()).hexdigest()
source = folder / 'pet_fire_fox_rigged_raw.glb'
assert digest(source) == raw_sha
assert digest(folder / 'pet_fire_fox.glb') == expected
with tempfile.TemporaryDirectory(prefix='fox-owner-reproduce-') as temporary:
    directory = Path(temporary)
    raw = directory / source.name
    shutil.copy2(source, raw)
    fixed = directory / 'pet_fire_fox_rigged39.glb'
    target = directory / 'fox_candidate.glb'
    subprocess.run([sys.executable, str(p / 'fix_neutral.py'), str(raw), str(fixed)], check=True)
    assert digest(fixed) == fixed_sha
    subprocess.run([sys.executable, str(p / 'author_fox_ik.py'), str(fixed), str(target)], check=True)
    actual = digest(target)
    assert actual == expected, (expected, actual)
    report = {
        'owner': 'A', 'helper': 'B', 'original_raw40_sha256': raw_sha,
        'neutral_corrected39_sha256': fixed_sha, 'final_sha256': actual,
        'byte_identical_reproduction': True,
        'pipeline': ['original raw40', 'seven active weight vertices corrected; neutral removed',
                     'actual asymmetric leg chains and virtual right toe IK; final39'],
        'scope': 'Isolated temporary replay using archived owner processing scripts; master/raw remain unchanged.'
    }
    (folder / 'reproduction_verification.json').write_text(json.dumps(report, indent=2) + '\n')
    print('BYTE_IDENTICAL', actual)
