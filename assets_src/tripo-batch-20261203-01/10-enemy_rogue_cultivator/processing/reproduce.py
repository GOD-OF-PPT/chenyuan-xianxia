from pathlib import Path
import json, subprocess, sys
p=Path(__file__).resolve().parent;f=p.parent
offsets=json.loads((p/'ground_offsets.json').read_text())
subprocess.run([sys.executable,str(p/'prepare_biped.py'),str(f/'enemy_rogue_cultivator_rigged_raw.glb'),str(f/'enemy_rogue_cultivator.glb'),'idle,walk,run,slash',json.dumps(offsets)],check=True)
subprocess.run([sys.executable,str(p/'audit.py'),str(f/'enemy_rogue_cultivator.glb'),str(f/'qa_reproduced.json')],check=True)
