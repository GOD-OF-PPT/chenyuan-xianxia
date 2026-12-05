from pathlib import Path
import sys,json,struct,hashlib,numpy as np
from scipy.spatial import cKDTree
sys.path.insert(0,str(Path(__file__).resolve().parent))
from audit import read,accessor
src,dst=map(Path,sys.argv[1:3]);g,b=read(src);data=bytearray(b);skin=g['skins'][0];nj=len(skin['joints']);badjoint=[i for i,n in enumerate(skin['joints']) if g['nodes'][n].get('name')=='neutral_bone'];assert len(badjoint)==1;neutral=badjoint[0];neutralnode=skin['joints'][neutral]
pr=g['meshes'][0]['primitives'][0];a=pr['attributes'];j=accessor(g,b,a['JOINTS_0']).astype(int);w=accessor(g,b,a['WEIGHTS_0']);pos=accessor(g,b,a['POSITION']);tri=accessor(g,b,pr['indices']).ravel().astype(int).reshape(-1,3);bad=((j==neutral)&(w>1e-7)).any(1);ids=np.flatnonzero(bad);assert len(ids)==7
healthy=np.flatnonzero(~bad);tree=cKDTree(pos[healthy]);groups={}
for vi in ids:groups.setdefault(tuple(np.rint(pos[vi]/1e-6).astype(int)),[]).append(int(vi))
changes=[]
for group in groups.values():
 near=np.unique(tri[np.any(np.isin(tri,group),axis=1)]);near=near[~bad[near]]
 if len(near)<3:
  _,k=tree.query(pos[group[0]],k=16);near=np.unique(np.r_[near,healthy[np.atleast_1d(k)]])
 full=np.zeros(nj,float)
 for vertex in near:
  for k,weight in zip(j[vertex],w[vertex]):
   if k!=neutral:full[k]+=weight
 assert full.sum()>0;take=np.argsort(full)[-4:][::-1];weights=full[take];weights/=weights.sum()
 for vi in group:j[vi]=take;w[vi]=weights
 changes.append({'vertices':group,'neighbors':near.tolist(),'joints':take.tolist(),'weights':weights.tolist()})
j[(j==neutral)&(w<1e-7)]=0;assert not np.any((j==neutral)&(w>1e-7));j[j>neutral]-=1
for aid,values in [(a['JOINTS_0'],j.astype(accessor(g,b,a['JOINTS_0']).dtype)),(a['WEIGHTS_0'],w.astype('<f4'))]:
 ac=g['accessors'][aid];v=g['bufferViews'][ac['bufferView']];off=v.get('byteOffset',0)+ac.get('byteOffset',0);width=values.shape[1]*values.dtype.itemsize;stride=v.get('byteStride',width)
 for i,row in enumerate(values):data[off+i*stride:off+i*stride+width]=row.tobytes()
 if 'min'in ac:ac['min']=values.min(0).tolist()
 if 'max'in ac:ac['max']=values.max(0).tolist()
# Remove matching inversebindmatrix element through a compact dedicated view.
ib=accessor(g,b,skin['inverseBindMatrices']);ib=np.delete(ib,neutral,0).astype('<f4');data+=b'\0'*(-len(data)%4);off=len(data);raw=ib.tobytes();data+=raw;g['bufferViews'].append({'buffer':0,'byteOffset':off,'byteLength':len(raw)});g['accessors'].append({'bufferView':len(g['bufferViews'])-1,'componentType':5126,'count':len(ib),'type':'MAT4'});skin['inverseBindMatrices']=len(g['accessors'])-1;skin['joints'].pop(neutral)
for anim in g.get('animations',[]):
 for ch in anim['channels']:
  assert ch['target']['node']!=neutralnode
  if ch['target']['node']>neutralnode:ch['target']['node']-=1
for scene in g['scenes']:scene['nodes']=[n-(n>neutralnode) for n in scene['nodes'] if n!=neutralnode]
for n in g['nodes']:
 if 'children'in n:n['children']=[v-(v>neutralnode) for v in n['children'] if v!=neutralnode]
for sk in g['skins']:
 sk['joints']=[n-(n>neutralnode) for n in sk['joints']]
 if 'skeleton'in sk:sk['skeleton']-=sk['skeleton']>neutralnode
g['nodes'].pop(neutralnode);g['buffers'][0]['byteLength']=len(data);report={'source_sha256':hashlib.sha256(src.read_bytes()).hexdigest(),'original_bones':nj,'final_bones':nj-1,'removed_joint':'neutral_bone','method':'Seven wronglystaticvertices inthreecoincidentUVpositiongroups receive consistent normalized healthyone-ring/nearest-neighbor weights. Allnode/skin/animationreferencesremapped;meshpositions/indices/UV/texturesunchanged.','changes':changes}
g['asset'].setdefault('extras',{})['neutral_weight_repair']=report;s=json.dumps(g,separators=(',',':')).encode();s+=b' '*(-len(s)%4);data+=b'\0'*(-len(data)%4);dst.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(s)+len(data))+struct.pack('<I4s',len(s),b'JSON')+s+struct.pack('<I4s',len(data),b'BIN\0')+data);report['output_sha256']=hashlib.sha256(dst.read_bytes()).hexdigest();dst.with_suffix('.neutral_fix.json').write_text(json.dumps(report,indent=2));print(json.dumps(report,indent=2))
