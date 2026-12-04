"""Rebuild the accepted master in an isolated directory and compare its SHA-256."""
from pathlib import Path
import hashlib
import subprocess
import sys
import tempfile

p = Path(__file__).resolve().parent
folder = p.parent
expected = '96a7bb0ccfc62545312d8cf95129023ccfe7f90bfa0877f8bb64cefa42f2fcf2'
with tempfile.TemporaryDirectory(prefix='wolf-master-reproduce-') as directory:
    target = Path(directory) / 'enemy_rot_wolf.glb'
    subprocess.run([
        sys.executable, str(p / 'author_quadruped_ik.py'),
        str(folder / 'enemy_rot_wolf_rigged_raw.glb'), str(target), 'wolf'
    ], check=True)
    actual = hashlib.sha256(target.read_bytes()).hexdigest()
    assert actual == expected, (expected, actual)
    print('BYTE_IDENTICAL', actual)
