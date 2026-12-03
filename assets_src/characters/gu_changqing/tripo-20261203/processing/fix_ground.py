import sys,json,struct
from pathlib import Path
import numpy as np
from scipy.spatial.transform import Rotation,Slerp
from audit import read,accessor
src=Path(sys.argv[1]);dst=Path(sys.argv[2]);g,b=read(src);data=bytearray(b);nodes=g['nodes'];parents={c:i for i,n in enumerate(nodes) for c in n.get('children',[])};skin=g['skins'][0];ib=accessor(g,b,skin['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1);prim=g['meshes'][0]['primitives'][0];attr=prim['attributes'];positions=accessor(g,b,attr['POSITION']);foot=positions[:,1]<0.12;pos=positions[foot];j=accessor(g,b,attr['JOINTS_0'])[foot].astype(int);w=accessor(g,b,attr['WEIGHTS_0'])[foot];hom=np.c_[pos,np.ones(len(pos))];hip=next(i for i,n in enumerate(nodes) if n.get('name')=='mixamorig:Hips');scale=float(nodes[g['scenes'][0]['nodes'][0]]['scale'][0]);summaries=[]
for anim in g['animations']:
 rootchannel=next(c for c in anim['channels'] if c['target']=={'node':hip,'path':'translation'});root_sampler=anim['samplers'][rootchannel['sampler']];keytimes=accessor(g,b,root_sampler['input']).ravel();tracks={}
 for c in anim['channels']:
  s=anim['samplers'][c['sampler']];t=accessor(g,b,s['input']).ravel();v=accessor(g,b,s['output']);path=c['target']['path'];ts=np.clip(keytimes,t[0],t[-1])
  if len(t)==1:out=np.tile(v,(len(keytimes),1))
  elif path=='rotation':out=Slerp(t,Rotation.from_quat(v))(ts).as_quat()
  else:out=np.stack([np.interp(ts,t,v[:,k]) for k in range(v.shape[1])],axis=1)
  tracks[c['target']['node'],path]=out
 corrections=[]
 for frame in range(len(keytimes)):
  world={}
  def visit(i):
   if i in world:return world[i]
   n=nodes[i]
   if 'matrix' in n:m=np.array(n['matrix']).reshape(4,4).T
   else:
    t=tracks[i,'translation'][frame] if (i,'translation') in tracks else n.get('translation',[0,0,0]);q=tracks[i,'rotation'][frame] if (i,'rotation') in tracks else n.get('rotation',[0,0,0,1]);ss=tracks[i,'scale'][frame] if (i,'scale') in tracks else n.get('scale',[1,1,1]);m=np.eye(4);m[:3,:3]=Rotation.from_quat(q).as_matrix()@np.diag(ss);m[:3,3]=t
   world[i]=visit(parents[i])@m if i in parents else m;return world[i]
  mats=np.array([visit(i)@ib[k] for k,i in enumerate(skin['joints'])]);p=np.einsum('nv,nvij,nj->ni',w,mats[j],hom)[:,:3];corrections.append(max(0,0.004-float(p[:,1].min())))
 values=accessor(g,b,root_sampler['output']);values[:,1]+=np.array(corrections)/scale;a=g['accessors'][root_sampler['output']];v=g['bufferViews'][a['bufferView']];offset=v.get('byteOffset',0)+a.get('byteOffset',0);raw=values.astype('<f4').tobytes();data[offset:offset+len(raw)]=raw
 if 'min' in a:a['min']=values.min(axis=0).astype(float).tolist()
 if 'max' in a:a['max']=values.max(axis=0).astype(float).tolist()
 summaries.append({'clip':anim['name'],'keyframes':len(keytimes),'max_height_correction_m':float(max(corrections))})
g['asset'].setdefault('extras',{})['ground_adjustment']={'description':'At each hip translation key, raise the root only as required to keep lowest foot vertex at least 4mm above flat ground. Flight phases preserved. No runtime terrain IK added.','clips':summaries}
js=json.dumps(g,separators=(',',':')).encode();js+=b' '*((-len(js))%4);data+=b'\0'*((-len(data))%4);dst.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(js)+len(data))+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(data),b'BIN\0')+data);print(json.dumps(summaries,indent=2))
