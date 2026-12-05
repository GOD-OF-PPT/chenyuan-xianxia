from pathlib import Path
import hashlib
import json
import subprocess
import sys

p=Path(__file__).resolve().parent
folder=p.parent
source=folder/'prop_corrupt_sludge_barrel_source.glb'
expected='14ccaa3cc6280b8c39fd6d3ac70afcff5a0141276d3a9694d3561ea81136a457'
digest=lambda:hashlib.sha256(source.read_bytes()).hexdigest()
assert digest()==expected
subprocess.run([sys.executable,str(p/'audit_static.py'),str(source),str(folder/'qa_reproduced.json'),'60000'],check=True)
subprocess.run([sys.executable,str(p/'connectivity_static.py'),str(source),str(folder/'qa_connectivity_reproduced.json')],check=True)
report=json.loads((folder/'qa_connectivity_reproduced.json').read_text())
assert all(p['connected_components']==1 for p in report['primitives'])
geometry=json.loads((folder/'qa_reproduced.json').read_text())['geometry_observations']
assert all(g['boundary_edges_after_position_weld']==0 and g['nonmanifold_edges_after_position_weld']==0 for g in geometry)
assert digest()==expected
print('SOURCE_UNCHANGED',expected)
