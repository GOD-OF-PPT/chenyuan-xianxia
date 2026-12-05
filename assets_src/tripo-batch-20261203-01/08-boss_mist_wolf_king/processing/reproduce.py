"""Rebuild the accepted master in an isolated directory and compare its SHA-256."""
from pathlib import Path
import hashlib
import subprocess
import sys
import tempfile

p = Path(__file__).resolve().parent
folder = p.parent
expected = '4a1b6213e65d2480f33d3b9d02a64071e4c763b8adc532191037921dbe4162ec'
with tempfile.TemporaryDirectory(prefix='wolf-master-reproduce-') as directory:
    target = Path(directory) / 'boss_mist_wolf_king.glb'
    subprocess.run([
        sys.executable, str(p / 'author_quadruped_ik.py'),
        str(folder / 'boss_mist_wolf_king_rigged_raw.glb'), str(target), 'wolf'
    ], check=True)
    actual = hashlib.sha256(target.read_bytes()).hexdigest()
    assert actual == expected, (expected, actual)
    print('BYTE_IDENTICAL', actual)
