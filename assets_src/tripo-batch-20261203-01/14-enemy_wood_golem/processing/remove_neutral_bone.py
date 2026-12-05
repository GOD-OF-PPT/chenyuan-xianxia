from pathlib import Path
import json,struct,sys,hashlib,numpy as np
sys.path.insert(0,str(Path(__file__).resolve().parent))
from audit import read,accessor
src,dst=map(Path,sys.argv[1:3]);g,b=read(src);buf=bytearray(b);skin=g['skins'][0];assert len(skin['joints'])==66;neutral=65;node=skin['joints'][neutral];assert g['nodes'][node]['name']=='neutral_bone'
pr=g['meshes'][0]['primitives'][0];a=pr['attributes'];pos=accessor(g,b,a['POSITION']);j=accessor(g,b,a['JOINTS_0']).astype(int);w=accessor(g,b,a['WEIGHTS_0']);tri=accessor(g,b,pr['indices']).ravel().astype(int).reshape(-1,3);affected=np.flatnonzero(((j==neutral)&(w>1e-6)).any(1));assert len(affected)==1
for vi in affected:
 neighbors=np.unique(tri[(tri==vi).any(1)]);neighbors=neighbors[neighbors!=vi];assert len(neighbors)>0
 full=np.zeros(65,np.float64)
 for v in neighbors:
  for bone,weight in zip(j[v],w[v]):
   if bone<65:full[bone]+=weight
 assert full.sum()>0
 inds=np.argsort(full)[-4:][::-1];weights=full[inds];weights/=weights.sum();j[vi]=inds;w[vi]=weights
j[(j==65)&(w<1e-6)]=0;assert j.max()<65
for aid,values in [(a['JOINTS_0'],j.astype(accessor(g,b,a['JOINTS_0']).dtype)),(a['WEIGHTS_0'],w.astype('<f4'))]:
 ac=g['accessors'][aid];view=g['bufferViews'][ac['bufferView']];o=view.get('byteOffset',0)+ac.get('byteOffset',0);width=values.shape[1]*values.dtype.itemsize;stride=view.get('byteStride',width)
 for i,row in enumerate(values):buf[o+i*stride:o+i*stride+width]=row.tobytes()
 if 'min' in ac:ac['min']=values.min(0).tolist()
 if 'max' in ac:ac['max']=values.max(0).tolist()
skin['joints']=skin['joints'][:65];g['accessors'][skin['inverseBindMatrices']]['count']=65
# Remove unused neutral node and remap all node references; it has no animation channels.
for anim in g.get('animations',[]):
 for ch in anim['channels']:
  assert ch['target']['node']!=node
  if ch['target']['node']>node:ch['target']['node']-=1
for sc in g.get('scenes',[]):sc['nodes']=[n-(n>node) for n in sc.get('nodes',[]) if n!=node]
for n in g['nodes']:
 if 'children' in n:n['children']=[v-(v>node) for v in n['children'] if v!=node]
for sk in g['skins']:
 sk['joints']=[n-(n>node) for n in sk['joints']]
 if 'skeleton' in sk:sk['skeleton']-=sk['skeleton']>node
g['nodes'].pop(node)
g['asset'].setdefault('extras',{})['neutral_bone_cleanup']={'source_sha256':hashlib.sha256(src.read_bytes()).hexdigest(),'removed_bone':'neutral_bone','affected_vertex_indices':affected.tolist(),'method':'Single wrongly unanimated vertex inherited normalized one-ring neighbour Mixamo weights; removed extra neutral skin joint/node.65standard Mixamo bones retained;original mesh/texture unchanged.'}
payload=json.dumps(g,separators=(',',':')).encode();payload+=b' '*(-len(payload)%4);buf+=b'\0'*(-len(buf)%4);dst.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(payload)+len(buf))+struct.pack('<I4s',len(payload),b'JSON')+payload+struct.pack('<I4s',len(buf),b'BIN\0')+buf);print(g['asset']['extras']['neutral_bone_cleanup'])
