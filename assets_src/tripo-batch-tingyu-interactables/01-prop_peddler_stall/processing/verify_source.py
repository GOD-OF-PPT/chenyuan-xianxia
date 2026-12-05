from pathlib import Path
import hashlib,json,subprocess,sys
p=Path(__file__).resolve().parent;folder=p.parent;source=folder/'prop_peddler_stall_source.glb'
expected='d65144c00e8b341294a162b774fb4b8d8644b5ea2803f1746e4813a018d52c88'
assert hashlib.sha256(source.read_bytes()).hexdigest()==expected
subprocess.run([sys.executable,str(p/'audit_static.py'),str(source),str(folder/'qa_reproduced.json'),'80000'],check=True)
assert hashlib.sha256(source.read_bytes()).hexdigest()==expected
print('SOURCE_UNCHANGED',expected)
