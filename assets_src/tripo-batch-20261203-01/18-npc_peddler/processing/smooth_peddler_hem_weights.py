"""Smooth only the posterior knee/hem weight field; preserve original mesh and rig."""
import sys,json,struct,hashlib
from pathlib import Path
import numpy as np
from scipy.sparse import coo_matrix
sys.path.insert(0,str(Path(__file__).resolve().parent))
from audit import read,accessor
src,dst=map(Path,sys.argv[1:3]);g,b=read(src);data=bytearray(b);assert len(g['meshes'])==1 and len(g['meshes'][0]['primitives'])==1
pr=g['meshes'][0]['primitives'][0];attr=pr['attributes'];pos=accessor(g,b,attr['POSITION']);j=accessor(g,b,attr['JOINTS_0']).astype(int);w=accessor(g,b,attr['WEIGHTS_0']);idx=accessor(g,b,pr['indices']).ravel().astype(int).reshape(-1,3);nj=len(g['skins'][0]['joints']);full=np.zeros((len(pos),nj),np.float32)
for k in range(4):np.add.at(full,(np.arange(len(pos)),j[:,k]),w[:,k])
original=full.copy();_,weld_inverse=np.unique(np.rint(pos/1e-6).astype(np.int64),axis=0,return_inverse=True);weld_count=np.bincount(weld_inverse);weld_matrix=coo_matrix((1.0/weld_count[weld_inverse],(weld_inverse,np.arange(len(pos)))),shape=(len(weld_count),len(pos))).tocsr();edges=np.unique(np.sort(np.concatenate([idx[:,[0,1]],idx[:,[1,2]],idx[:,[2,0]]]),axis=1),axis=0);rows=np.r_[edges[:,0],edges[:,1]];cols=np.r_[edges[:,1],edges[:,0]];adj=coo_matrix((np.ones(len(rows),np.float32),(rows,cols)),shape=(len(pos),len(pos))).tocsr();degree=np.maximum(np.asarray(adj.sum(1)).ravel(),1)
factor=np.clip((pos[:,1]-.255)/.035,0,1)*np.clip((.57-pos[:,1])/.055,0,1)*np.clip((-pos[:,2]-.035)/.035,0,1)
for iteration in range(24):
 average=(adj@full)/degree[:,None];full=full*(1-factor[:,None]*.55)+average*(factor[:,None]*.55)
 full=np.where((factor>0)[:,None],(weld_matrix@full)[weld_inverse],full).astype(np.float32)
newj=np.argsort(full,axis=1)[:,-4:][:,::-1];neww=np.take_along_axis(full,newj,axis=1);neww/=neww.sum(1,keepdims=True)
assert np.isfinite(neww).all() and np.all(neww>=0)
for aid,values in [(attr['JOINTS_0'],newj.astype(accessor(g,b,attr['JOINTS_0']).dtype)),(attr['WEIGHTS_0'],neww.astype('<f4'))]:
 a=g['accessors'][aid];v=g['bufferViews'][a['bufferView']];assert a['componentType'] in (5121,5123,5126);o=v.get('byteOffset',0)+a.get('byteOffset',0);width=values.shape[1]*values.dtype.itemsize;stride=v.get('byteStride',width)
 for n,row in enumerate(values):data[o+n*stride:o+n*stride+width]=row.tobytes()
 if 'min' in a:a['min']=values.min(0).tolist()
 if 'max' in a:a['max']=values.max(0).tolist()
change=np.abs(full-original).sum(1);meta={'source_sha256':hashlib.sha256(src.read_bytes()).hexdigest(),'description':'24 graph-neighbour averaging iterations, strength0.55, soft posterior knee/hem region y0.255..0.57,z<-0.035 at original scale. All other vertex weights held fixed; positions/indices/materials/bones/animation unchanged.','changed_vertices':int(np.sum(change>1e-5)),'max_weight_L1_change':float(change.max()),'iterations':24,'UV_seam_weld_tolerance_m':1e-6,'welded_vertex_groups':int(np.sum(weld_count>1))}
g['asset'].setdefault('extras',{})['peddler_hem_weight_smoothing']=meta
payload=json.dumps(g,separators=(',',':')).encode();payload+=b' '*(-len(payload)%4);data+=b'\0'*(-len(data)%4);dst.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(payload)+len(data))+struct.pack('<I4s',len(payload),b'JSON')+payload+struct.pack('<I4s',len(data),b'BIN\0')+data);print(json.dumps(meta,indent=2))
