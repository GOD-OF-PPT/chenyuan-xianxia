import json,struct,io,sys
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.spatial.transform import Rotation, Slerp
DT={5120:np.int8,5121:np.uint8,5122:np.int16,5123:np.uint16,5125:np.uint32,5126:np.float32}
SZ={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
def read(path):
 b=Path(path).read_bytes(); assert b[:4]==b'glTF'
 ver,total=struct.unpack_from('<II',b,4);assert ver==2 and total==len(b)
 n=struct.unpack_from('<I',b,12)[0];return json.loads(b[20:20+n]),b[28+n:]
def accessor(g,b,i):
 a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];dt=np.dtype(DT[a['componentType']]);width=SZ[a['type']];stride=v.get('byteStride',width*dt.itemsize)
 x=np.ndarray((a['count'],width),dtype=dt,buffer=b,offset=v.get('byteOffset',0)+a.get('byteOffset',0),strides=(stride,dt.itemsize)).copy()
 if a.get('normalized'):x=x.astype(float)/np.iinfo(dt).max
 return x
def audit(path,sample_count=31):
 g,b=read(path); nodes=g['nodes']; parents={c:i for i,n in enumerate(nodes) for c in n.get('children',[])};skin=g['skins'][0];ib=accessor(g,b,skin['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1)
 prim=g['meshes'][0]['primitives'][0];attr=prim['attributes'];pos=accessor(g,b,attr['POSITION']);j=accessor(g,b,attr['JOINTS_0']).astype(int);w=accessor(g,b,attr['WEIGHTS_0']);idx=accessor(g,b,prim['indices']).ravel().astype(int).reshape(-1,3)
 def worlds(overrides={}):
  done={}
  def visit(i):
   if i in done:return done[i]
   n=nodes[i]
   if 'matrix' in n:m=np.array(n['matrix']).reshape(4,4).T
   else:
    t=overrides.get((i,'translation'),n.get('translation',[0,0,0]));q=overrides.get((i,'rotation'),n.get('rotation',[0,0,0,1]));s=overrides.get((i,'scale'),n.get('scale',[1,1,1]));m=np.eye(4);m[:3,:3]=Rotation.from_quat(q).as_matrix()@np.diag(s);m[:3,3]=t
   done[i]=visit(parents[i])@m if i in parents else m;return done[i]
  for i in range(len(nodes)):visit(i)
  return done
 def skinned(world):
  mats=np.array([world[i]@ib[k] for k,i in enumerate(skin['joints'])]);h=np.c_[pos,np.ones(len(pos))];return np.einsum('nv,nvij,nj->ni',w,mats[j],h)[:,:3]
 rest=skinned(worlds());height=float(np.ptp(rest[:,1]));edges=np.unique(np.sort(np.concatenate([idx[:,[0,1]],idx[:,[1,2]],idx[:,[2,0]]]),axis=1),axis=0);restlen=np.linalg.norm(rest[edges[:,0]]-rest[edges[:,1]],axis=1);mask=restlen>height*0.0001;edges=edges[mask];restlen=restlen[mask]
 tail_skin_indices=[i for i,n in enumerate(skin['joints']) if 'Tail_' in nodes[n].get('name','')];tail_mass=np.sum(np.isin(j,tail_skin_indices)*w,axis=1);tail_vertices=np.flatnonzero(tail_mass>.5);tail_edges=(tail_mass[edges[:,0]]>.5)&(tail_mass[edges[:,1]]>.5)
 fail=[]
 if not np.isfinite(pos).all():fail.append('nonfinite positions')
 if j.max()>=len(skin['joints']) or j.min()<0:fail.append('invalid joint indices')
 weight_error=float(np.max(np.abs(w.sum(axis=1)-1)))
 if weight_error>0.001 or np.any(w<0):fail.append('invalid weights')
 summaries=[]
 for a in g.get('animations',[]):
  tracks=[];duration=0
  for c in a['channels']:
   s=a['samplers'][c['sampler']];times=accessor(g,b,s['input']).ravel();values=accessor(g,b,s['output']);duration=max(duration,float(times[-1]));typ=c['target']['path'];ni=c['target']['node']
   if not(np.isfinite(values).all() and np.all(np.diff(times)>0)):fail.append(a['name']+' invalid keyframes')
   tracks.append((ni,typ,times,values,s.get('interpolation','LINEAR')))
  def pose(t):
   o={}
   for ni,typ,times,values,interp in tracks:
    t1=float(np.clip(t,times[0],times[-1]));k=min(np.searchsorted(times,t1,side='right')-1,len(times)-2);k=max(0,k);f=(t1-times[k])/(times[k+1]-times[k]) if len(times)>1 else 0
    if len(times)==1:v=values[0]
    elif interp=='STEP':v=values[k]
    elif typ=='rotation':v=Slerp([times[k],times[k+1]],Rotation.from_quat(values[k:k+2]))([t1]).as_quat()[0]
    else:v=values[k]*(1-f)+values[k+1]*f
    o[ni,typ]=v
   return skinned(worlds(o))
  max_stretch=0;p99_stretch=0;bounds=[];min_heights=[];start=pose(0);end=pose(duration);tail_max=0;tail_p99=0;tail_step=0;tail_last=None;tail_bounds=[]
  for t in np.linspace(0,duration,sample_count):
   p=pose(float(t))
   if not np.isfinite(p).all():fail.append(a['name']+' nonfinite skin')
   stretch=np.linalg.norm(p[edges[:,0]]-p[edges[:,1]],axis=1)/restlen;tail_max=max(tail_max,float(stretch[tail_edges].max()));tail_p99=max(tail_p99,float(np.quantile(stretch[tail_edges],.99)));tail= p[tail_vertices];tail_bounds.append([tail.min(0).tolist(),tail.max(0).tolist()]);tail_step=max(tail_step,float(np.linalg.norm(tail-tail_last,axis=1).max())) if tail_last is not None else tail_step;tail_last=tail;max_stretch=max(max_stretch,float(stretch.max()));p99_stretch=max(p99_stretch,float(np.quantile(stretch,0.99)));bounds.append(np.ptp(p,axis=0).tolist());min_heights.append(float(p[:,1].min()))
  if np.max(bounds)>height*5:fail.append(a['name']+' runaway skin')
  roottracks=[v for ni,typ,t,v,ip in tracks if typ=='translation' and 'Hips' in nodes[ni].get('name','')]
  summaries.append({'name':a['name'],'duration':round(duration,4),'channels':len(tracks),'sampled_frames':31,'max_edge_stretch':round(max_stretch,3),'p99_edge_stretch':round(p99_stretch,3),'endpoint_vertex_rms':round(float(np.sqrt(np.mean((start-end)**2))),5),'lowest_vertex_y_range':[round(min(min_heights),5),round(max(min_heights),5)],'tail_vertex_count':len(tail_vertices),'tail_max_edge_ratio':tail_max,'tail_p99_edge_ratio':tail_p99,'tail_max_frame_vertex_displacement':tail_step,'tail_world_y_min':min(v[0][1] for v in tail_bounds),'hip_translation_span':np.ptp(roottracks[0],axis=0).round(5).tolist() if roottracks else None})
 for summary in summaries:summary['sampled_frames']=sample_count
 imgs=[]
 for im in g['images']:
  v=g['bufferViews'][im['bufferView']];data=b[v.get('byteOffset',0):v.get('byteOffset',0)+v['byteLength']];image=Image.open(io.BytesIO(data));imgs.append({'name':im.get('name'),'dimensions':list(image.size),'mime_type':im['mimeType']})
 return {'file':str(path),'vertices':len(pos),'triangles':len(idx),'bones':len(skin['joints']),'height_m':round(height,5),'max_weight_sum_error':weight_error,'unweighted_vertices':int(np.sum(w.sum(axis=1)==0)),'joint_index_range':[int(j.min()),int(j.max())],'textures':imgs,'animations':summaries,'errors':sorted(set(fail)),'limitations':['Numerical checks detect invalid data and extreme deformation, not all visual intersections.','No cloth or ponytail physics bones in the exported Mixamo rig.']}
if __name__=='__main__':
 result=audit(sys.argv[1],121);out=Path(sys.argv[2]);out.write_text(json.dumps(result,indent=2));print(json.dumps(result,indent=2))
