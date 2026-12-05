import json,struct,sys
from pathlib import Path
import numpy as np
from scipy.spatial.transform import Rotation, Slerp
from audit import read,accessor
src=Path(sys.argv[1]);dst=Path(sys.argv[2]);g,b=read(src);binary=bytearray(b)
hip=next(i for i,n in enumerate(g['nodes']) if n.get('name')=='mixamorig:Hips');bind=np.array(g['nodes'][hip]['translation'])
changes=[]
def replace_accessor(i,values):
 a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];assert a['componentType']==5126 and not v.get('byteStride')
 offset=v.get('byteOffset',0)+a.get('byteOffset',0);data=values.astype('<f4').tobytes();binary[offset:offset+len(data)]=data
 if 'min' in a:a['min']=values.min(axis=0).astype(float).tolist()
 if 'max' in a:a['max']=values.max(axis=0).astype(float).tolist()
for anim in g['animations']:
 for channel in anim['channels']:
  target=channel['target'];sampler=anim['samplers'][channel['sampler']];i=sampler['output'];values=accessor(g,b,i).astype(float);times=accessor(g,b,sampler['input']).ravel()
  if target['node']==hip and target['path']=='translation':
   previous=values[0].copy();values[:,[0,2]]=bind[[0,2]];changes.append({'clip':anim['name'],'horizontal_offset_removed_m':(previous-bind)[[0,2]].tolist()})
  if anim['name']=='run' and target['path'] in ['rotation','translation','scale']:
   # Smoothly remove the loop mismatch during the final 0.20 seconds.
   strength=np.clip((times-(times[-1]-0.20))/0.20,0,1);strength=strength*strength*(3-2*strength)
   if target['path']=='rotation':
    rotation=Rotation.from_quat(values);residual=rotation[-1].inv()*rotation[0];correction=Rotation.from_rotvec(strength[:,None]*residual.as_rotvec());values=(rotation*correction).as_quat()
   else:values+=strength[:,None]*(values[0]-values[-1])
   values[-1]=values[0]
  replace_accessor(i,values)
prim=g['meshes'][0]['primitives'][0];pos=accessor(g,b,prim['attributes']['POSITION']);height=float(np.ptp(pos[:,1]));scale=1.78/height
for scene in g['scenes']:
 i=len(g['nodes']);g['nodes'].append({'name':'GuChangqing_Meters','children':scene['nodes'],'scale':[scale]*3});scene['nodes']=[i]
g['asset'].setdefault('extras',{})['local_adjustment']={'target_height_m':1.78,'scale':scale,'horizontal_animation_anchor':'bind-pose Hips XZ','loop_adjustment':'run: smoothstep quaternion/translation residual correction over final 0.20 seconds','source':src.name}
js=json.dumps(g,separators=(',',':')).encode();js+=b' '*((-len(js))%4);binary+=b'\0'*((-len(binary))%4)
output=struct.pack('<4sII',b'glTF',2,28+len(js)+len(binary))+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(binary),b'BIN\0')+binary;dst.write_bytes(output)
print(json.dumps({'file':str(dst),'scale':scale,'changes':changes},indent=2))
