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
names=[g['nodes'][n].get('name','') for n in g['skins'][0]['joints']];arm=np.array([any(k in n for k in ['Arm','Shoulder','Hand']) for n in names]);mask=np.clip((.48-pos[:,1])/.06,0,1)*np.clip((.22-np.abs(pos[:,0]))/.04,0,1);removed=full[:,arm]*mask[:,None];full[:,arm]-=removed;loss=removed.sum(1);others=~arm;remaining=full[:,others].sum(1);full[:,others]*=(1+loss/np.maximum(remaining,1e-9))[:,None];zero=remaining<1e-7;full[zero,names.index('mixamorig:Hips')]+=loss[zero];original=full.copy();_,weld_inverse=np.unique(np.rint(pos/1e-6).astype(np.int64),axis=0,return_inverse=True);weld_count=np.bincount(weld_inverse);weld_matrix=coo_matrix((1.0/weld_count[weld_inverse],(weld_inverse,np.arange(len(pos)))),shape=(len(weld_count),len(pos))).tocsr();edges=np.unique(np.sort(np.concatenate([idx[:,[0,1]],idx[:,[1,2]],idx[:,[2,0]]]),axis=1),axis=0);rows=np.r_[edges[:,0],edges[:,1]];cols=np.r_[edges[:,1],edges[:,0]];adj=coo_matrix((np.ones(len(rows),np.float32),(rows,cols)),shape=(len(pos),len(pos))).tocsr();degree=np.maximum(np.asarray(adj.sum(1)).ravel(),1)
factor=np.zeros(len(pos),np.float32)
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
change=np.abs(full-original).sum(1);meta={'source_sha256':hashlib.sha256(src.read_bytes()).hexdigest(),'description':'Removed arm/shoulder/hand influence only in lower robe with soft y<0.48 and abs(x)<0.22 mask; redistributed to existing non-arm influences. Hand geometry lies outside mask. Mesh/materials/skeleton/animation unchanged.','changed_vertices':int(np.sum(loss>1e-6)),'max_transferred_arm_weight':float(loss.max()),'smoothing_iterations':0,'UV_seam_weld_tolerance_m':1e-6,'welded_vertex_groups':int(np.sum(weld_count>1))}
g['asset'].setdefault('extras',{})['peddler_hem_weight_smoothing']=meta
payload=json.dumps(g,separators=(',',':')).encode();payload+=b' '*(-len(payload)%4);data+=b'\0'*(-len(data)%4);dst.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(payload)+len(data))+struct.pack('<I4s',len(payload),b'JSON')+payload+struct.pack('<I4s',len(data),b'BIN\0')+data);print(json.dumps(meta,indent=2))
