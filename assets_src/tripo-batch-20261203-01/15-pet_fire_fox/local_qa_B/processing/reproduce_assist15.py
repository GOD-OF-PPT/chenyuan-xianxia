from pathlib import Path
import sys,tempfile,subprocess,shutil,hashlib,json
root=Path(__file__).resolve().parent.parent;source=root/'pet_fire_fox_rigged_raw.glb';expected=root/'stable/fox_candidate.glb';digest=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert digest(source)=='9eae4eda940775be0c3a3e147b4a404677f9b9bfaba123c95bd563e291dabf96'
with tempfile.TemporaryDirectory(prefix='fox-assist15-reproduce-') as tmp:
 p=Path(tmp);raw=p/source.name;shutil.copy2(source,raw);fixed=p/'pet_fire_fox_rigged39.glb';output=p/'fox_candidate.glb'
 subprocess.run([sys.executable,str(root/'processing/fix_neutral.py'),str(raw),str(fixed)],check=True)
 subprocess.run([sys.executable,str(root/'processing/author_fox_ik.py'),str(fixed),str(output)],check=True)
 assert digest(output)==digest(expected),'Candidate replay differs'
 report={'source_sha256':digest(source),'fixed39_sha256':digest(fixed),'candidate_sha256':digest(output),'expected_sha256':digest(expected),'byte_identical_replay':True,'commands':[['fix_neutral.py',raw.name,fixed.name],['author_fox_ik.py',fixed.name,output.name]],'scope':'Temporarydirectoryreplayfromoriginalraw40throughsevenvertexneutralrepairto39bonecandidate;masterandAassetfilesnotmodified.'}
 (root/'reproduction_check.json').write_text(json.dumps(report,indent=2));print(json.dumps(report,indent=2))
