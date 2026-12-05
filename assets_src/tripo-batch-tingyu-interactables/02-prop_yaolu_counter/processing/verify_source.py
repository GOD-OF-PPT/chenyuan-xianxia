from pathlib import Path
import hashlib,json,subprocess,sys
p=Path(__file__).resolve().parent;folder=p.parent;source=folder/'prop_yaolu_counter_source.glb'
expected='32ff29e64a090bf673fe8eb18f550590e74295e6ea263f9b9b2e3f75aa6409ee'
assert hashlib.sha256(source.read_bytes()).hexdigest()==expected
subprocess.run([sys.executable,str(p/'audit_static.py'),str(source),str(folder/'qa_reproduced.json'),'80000'],check=True)
assert hashlib.sha256(source.read_bytes()).hexdigest()==expected
print('SOURCE_UNCHANGED',expected)
