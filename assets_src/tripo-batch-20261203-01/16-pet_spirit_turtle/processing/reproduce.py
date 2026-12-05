from pathlib import Path
import tempfile,shutil,subprocess,hashlib,json,sys
root=Path(__file__).resolve().parent.parent
raw=root/'pet_spirit_turtle_rigged_raw.glb';expected=root/'pet_spirit_turtle_candidate.glb'
with tempfile.TemporaryDirectory(prefix='turtle-reproduce-') as temp:
 d=Path(temp);source=d/raw.name;output=d/expected.name;shutil.copy2(raw,source)
 subprocess.run([sys.executable,str(root/'processing/author_turtle_ik.py'),str(source),str(output)],check=True)
 digest=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
 assert digest(output)==digest(expected),'Reproduced candidate bytes differ'
 shutil.copy2(output,root/'pet_spirit_turtle.glb')
 result={'source_sha256':digest(raw),'candidate_sha256':digest(expected),'final_sha256':digest(root/'pet_spirit_turtle.glb'),'byte_identical_replay':True,'commands':['author_turtle_ik.py pet_spirit_turtle_rigged_raw.glb pet_spirit_turtle_candidate.glb','Copy byte-identical verified candidate to pet_spirit_turtle.glb']}
 (root/'reproduction_check.json').write_text(json.dumps(result,indent=2));print(json.dumps(result))
