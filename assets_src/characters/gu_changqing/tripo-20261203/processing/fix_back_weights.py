import sys,json,struct
from pathlib import Path
import numpy as np
from audit import read,accessor
src=Path(sys.argv[1]);dst=Path(sys.argv[2]);g,b=read(src);data=bytearray(b);attr=g['meshes'][0]['primitives'][0]['attributes'];pos=accessor(g,b,attr['POSITION']);j=accessor(g,b,attr['JOINTS_0']).astype(int);w=accessor(g,b,attr['WEIGHTS_0']);jointnodes=g['skins'][0]['joints'];names=[g['nodes'][n].get('name','') for n in jointnodes];spine=names.index('mixamorig:Spine2');arms=np.array([any(k in n for k in ['Arm','Shoulder','Hand']) for n in names]);full=np.zeros((len(pos),len(names)),np.float32)
for k in range(4):np.add.at(full,(np.arange(len(pos)),j[:,k]),w[:,k])
# Smooth central-back field: eliminate arm influence on the ponytail/back,
# preserving existing head/neck weighting and fading into actual shoulders.
factor=np.clip((0.13-abs(pos[:,0]))/.06,0,1)*np.clip((-pos[:,2]-.015)/.035,0,1)*np.clip((pos[:,1]-.58)/.04,0,1)*np.clip((.89-pos[:,1])/.05,0,1)
removed=full[:,arms]*factor[:,None];loss=removed.sum(axis=1);full[:,arms]-=removed;full[:,spine]+=loss
newj=np.argsort(full,axis=1)[:,-4:][:,::-1];neww=np.take_along_axis(full,newj,axis=1);neww/=neww.sum(axis=1,keepdims=True)
for aid,values in [(attr['JOINTS_0'],newj.astype(accessor(g,b,attr['JOINTS_0']).dtype)),(attr['WEIGHTS_0'],neww.astype('<f4'))]:
 a=g['accessors'][aid];v=g['bufferViews'][a['bufferView']];o=v.get('byteOffset',0)+a.get('byteOffset',0);raw=values.tobytes();data[o:o+len(raw)]=raw
 if 'min' in a:a['min']=values.min(axis=0).astype(float).tolist()
 if 'max' in a:a['max']=values.max(axis=0).astype(float).tolist()
g['asset'].setdefault('extras',{})['back_weight_adjustment']={'description':'Smoothly transfer central-back/ponytail arm contamination to Spine2, preserving original head and neck influence, avoiding a hard boundary on the connected mesh. No hair physics.','changed_vertices':int(np.sum(loss>1e-6)),'max_transferred_weight':float(loss.max())}
js=json.dumps(g,separators=(',',':')).encode();js+=b' '*((-len(js))%4);data+=b'\0'*((-len(data))%4);dst.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(js)+len(data))+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(data),b'BIN\0')+data);print(g['asset']['extras']['back_weight_adjustment'])
