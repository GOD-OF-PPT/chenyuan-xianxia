from pathlib import Path
import hashlib,json,subprocess,sys,tempfile
p=Path(__file__).resolve().parent;f=p.parent
offsets=json.loads((p/'ground_offsets.json').read_text())
with tempfile.TemporaryDirectory(prefix='shaman-master-reproduce-') as directory:
    target=Path(directory)/'enemy_miasma_shaman.glb'
    subprocess.run([sys.executable,str(p/'prepare_biped.py'),str(f/'enemy_miasma_shaman_rigged_raw.glb'),str(target),'idle,walk,run,slash',json.dumps(offsets)],check=True)
    actual=hashlib.sha256(target.read_bytes()).hexdigest()
    assert actual=='efb565862a36c2b18fc897f65eb7139e97125718598573c9a06cc03b10b49e59',actual
    print('BYTE_IDENTICAL',actual)
