"""Author idle and species-specific run from a preserved Tripo quadruped rig.

Run changes footfall order, stance/swing timing, limb excursion, body flexion
and aerial phases. It is not a time-scaled copy of walk. Mesh, skin, UVs and
embedded PBR maps are retained. Final visual and numerical QA is mandatory.
"""
from pathlib import Path
import copy, hashlib, json, re, struct, sys
import numpy as np
from scipy.spatial.transform import Rotation, Slerp
sys.path.insert(0, str(Path(__file__).resolve().parent))
from audit import read, accessor

src, dst = map(Path, sys.argv[1:3])
species = sys.argv[3] if len(sys.argv)>3 else 'wolf'
profiles = {
 'wolf': dict(period=.80, duty=.28, gain=1.28, pitch=3., flex=2., flight=.025, tail=2.,
              phases={'1_Left':0.,'1_Right':.12,'0_Left':.50,'0_Right':.62}),
 'fox': dict(period=.60, duty=.26, gain=1.35, pitch=4., flex=2.5, flight=.032, tail=4.,
             phases={'1_Left':0.,'1_Right':.08,'0_Left':.52,'0_Right':.60}),
 'turtle': dict(period=1.15, duty=.62, gain=1.10, pitch=0., flex=0., flight=0., tail=.4,
                phases={'0_Left':0.,'1_Right':.25,'0_Right':.50,'1_Left':.75}),
}
profile = profiles[species]
g, binary = read(src)
nodes = g['nodes']; names={n.get('name',''):i for i,n in enumerate(nodes)}
parents={c:i for i,n in enumerate(nodes) for c in n.get('children',[])}
assert len(g['scenes'])==1 and len(g['scenes'][0]['nodes'])==1
scene_root=g['scenes'][0]['nodes'][0]
assert scene_root not in parents and 'matrix' not in nodes[scene_root]
assert np.allclose(nodes[scene_root].get('rotation',[0,0,0,1]),[0,0,0,1])
assert np.allclose(nodes[scene_root].get('scale',[1,1,1]),[1,1,1])
raw=next(a for a in g['animations'] if a.get('name','').endswith('walk'))
duration=max(float(accessor(g,binary,s['input'])[-1,0]) for s in raw['samplers'])

def rest_value(node,path):
 return np.array(nodes[node].get(path,{'translation':[0,0,0],'rotation':[0,0,0,1],'scale':[1,1,1]}[path]),float)
def worlds(tracks=None,frame=0):
 out={}
 def visit(i):
  if i in out:return out[i]
  n=nodes[i]
  if 'matrix' in n:m=np.array(n['matrix']).reshape(4,4).T
  else:
   def value(p):return tracks[i,p][frame] if tracks is not None and (i,p) in tracks else rest_value(i,p)
   m=np.eye(4);m[:3,:3]=Rotation.from_quat(value('rotation')).as_matrix()@np.diag(value('scale'));m[:3,3]=value('translation')
  out[i]=visit(parents[i])@m if i in parents else m
  return out[i]
 for i in range(len(nodes)):visit(i)
 return out
def close_loop(values,path,phase):
 values=values.copy();strength=np.clip((phase-.94)/.06,0,1);strength=strength*strength*(3-2*strength)
 if path=='rotation':
  r=Rotation.from_quat(values);delta=r[-1].inv()*r[0]
  values=(r*Rotation.from_rotvec(strength[:,None]*delta.as_rotvec())).as_quat()
 else:values+=strength[:,None]*(values[0]-values[-1])
 values[-1]=values[0]
 return values

phase=np.linspace(0,1,97);walk={}
for channel in raw['channels']:
 sampler=raw['samplers'][channel['sampler']];ni=channel['target']['node'];path=channel['target']['path']
 interpolation=sampler.get('interpolation','LINEAR')
 assert path in ('rotation','translation','scale') and interpolation in ('LINEAR','STEP')
 times=accessor(g,binary,sampler['input']).ravel();values=accessor(g,binary,sampler['output']).astype(float)
 query=np.clip(phase*duration,times[0],times[-1])
 if len(times)==1:sampled=np.tile(values,(len(phase),1))
 elif interpolation=='STEP':sampled=values[np.clip(np.searchsorted(times,query,side='right')-1,0,len(times)-1)]
 elif path=='rotation':sampled=Slerp(times,Rotation.from_quat(values))(query).as_quat()
 else:sampled=np.stack([np.interp(query,times,values[:,j]) for j in range(values.shape[1])],axis=1)
 walk[ni,path]=close_loop(sampled,path,phase)
root_bone=names['tripo::Root']
walk[root_bone,'translation'][:,[0,2]]=rest_value(root_bone,'translation')[[0,2]]
if species=='turtle':
 for key in walk:
  if key[1]=='rotation' and ('Spine_' in nodes[key[0]].get('name','') or nodes[key[0]].get('name')=='tripo::Head_0'):
   walk[key][:]=rest_value(*key)

def sample_loop(key,phases):
 values=walk[key];query=np.mod(phases,1.)
 if key[1]=='rotation':return Slerp(phase,Rotation.from_quat(values))(query).as_quat()
 return np.stack([np.interp(query,phase,values[:,j]) for j in range(values.shape[1])],axis=1)

rest_world=worlds();spine=names['tripo::Spine_0'];front=names['tripo::Head_0']
forward=rest_world[front][:3,3]-rest_world[spine][:3,3];forward[1]=0;forward/=np.linalg.norm(forward)
up=np.array([0.,1.,0.]);pitch_axis=np.cross(forward,up);pitch_axis/=np.linalg.norm(pitch_axis)
groups={}
for name,ni in names.items():
 match=re.fullmatch(r'tripo::([01]_(?:Left|Right))_Limb_(\d+)',name)
 if match:groups.setdefault(match[1],[]).append((int(match[2]),ni))
assert set(groups)==set(profile['phases']), 'Need four explicit quadruped limb chains'
landings={};stance={}
walk_worlds=[worlds(walk,i) for i in range(len(phase))]
for group,bones in groups.items():
 tip=max(bones)[1];points=np.array([w[tip][:3,3] for w in walk_worlds]);height=points[:,1]
 low=height.min()+.45*np.ptp(height);score=points@forward-4*np.maximum(0,height-low)
 landing=int(np.argmax(score[:-1]));landings[group]=phase[landing]
 off=1
 while off<len(phase)-1 and height[(landing+off)%(len(phase)-1)]<=low:off+=1
 stance[group]=float(np.clip(off/(len(phase)-1),.35,.68))

def bend(tables,name,axis,degrees):
 if name not in names:return
 ni=names[name];key=(ni,'rotation')
 if key not in tables:return
 local_axis=rest_world[ni][:3,:3].T@axis;local_axis/=np.linalg.norm(local_axis)
 tables[key]=(Rotation.from_quat(tables[key])*Rotation.from_rotvec(np.radians(degrees)[:,None]*local_axis)).as_quat()

idle_phase=np.linspace(0,1,97)
idle={key:np.tile(rest_value(*key),(len(idle_phase),1)) for key in walk}
wave=np.sin(2*np.pi*idle_phase)
if species!='turtle':
 bend(idle,'tripo::Spine_1',pitch_axis,.35*wave)
 bend(idle,'tripo::Spine_2',pitch_axis,-.20*wave)
bend(idle,'tripo::Head_1',up,(.4 if species=='turtle' else .7)*wave)
for j in range(4):
 bend(idle,f'tripo::Tail_{j}',up,(.25 if species=='turtle' else 1.5/(j+1))*np.sin(2*np.pi*idle_phase-j*.35))
for key in idle:idle[key][-1]=idle[key][0]

run_phase=np.linspace(0,1,97)
run={key:sample_loop(key,run_phase) for key in walk}
for group,bones in groups.items():
 local=np.mod(run_phase-profile['phases'][group],1.)
 duty=profile['duty'];source_stance=stance[group]
 warped=np.where(local<duty,local/duty*source_stance,
                 source_stance+(local-duty)/(1-duty)*(1-source_stance))+landings[group]
 for _,ni in bones:
  for path in ('translation','rotation','scale'):
   key=(ni,path)
   if key not in run:continue
   values=sample_loop(key,warped)
   if path=='rotation':
    mean=Rotation.from_quat(walk[key]).mean();delta=(mean.inv()*Rotation.from_quat(values)).as_rotvec()
    values=(mean*Rotation.from_rotvec(delta*profile['gain'])).as_quat()
   run[key]=values
bend(run,'tripo::Spine_0',pitch_axis,profile['pitch']*np.sin(2*np.pi*run_phase))
bend(run,'tripo::Spine_1',pitch_axis,-profile['flex']*np.sin(2*np.pi*run_phase+.4))
bend(run,'tripo::Spine_2',pitch_axis,profile['flex']*.5*np.sin(2*np.pi*run_phase+.4))
bend(run,'tripo::Head_1',pitch_axis,-profile['pitch']*.6*np.sin(2*np.pi*run_phase))
bend(run,'tripo::Tail_0',up,profile['tail']*np.sin(2*np.pi*run_phase+.6))
for key in run:run[key][-1]=run[key][0]

primitive=g['meshes'][0]['primitives'][0];attrs=primitive['attributes'];skin=g['skins'][0]
positions=accessor(g,binary,attrs['POSITION']);joint_indices=accessor(g,binary,attrs['JOINTS_0']).astype(int)
weights=accessor(g,binary,attrs['WEIGHTS_0']);inverse=accessor(g,binary,skin['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1)
threshold=min(rest_world[min(v)[1]][1,3] for v in groups.values())*.42
mask=positions[:,1]<threshold
assert mask.sum()>100, 'No foot sample vertices'
foot_h=np.c_[positions[mask],np.ones(mask.sum())];foot_j=joint_indices[mask];foot_w=weights[mask]
def flight_height(u):
 if not profile['flight']:return 0.
 # Aerial gaps are derived from the authored four footfall intervals.
 contacts=any((u-start)%1 < profile['duty'] for start in profile['phases'].values())
 if contacts:return 0.
 starts=sorted(profile['phases'].values());ends=sorted((s+profile['duty'])%1 for s in starts)
 previous=min(((u-e)%1,e) for e in ends)[1];following=min(((s-u)%1,s) for s in starts)[1]
 gap=(following-previous)%1;part=(u-previous)%1
 return profile['flight']*np.sin(np.pi*part/gap)**2 if gap>1e-6 else 0.
ground_notes={}
def ground(tables,phases,label):
 key=(scene_root,'translation');tables[key]=np.tile(rest_value(scene_root,'translation'),(len(phases),1))
 correction=[]
 for i,u in enumerate(phases):
  ws=worlds(tables,i);mats=np.array([ws[ni]@inverse[j] for j,ni in enumerate(skin['joints'])])
  points=np.einsum('nv,nvij,nj->ni',foot_w,mats[foot_j],foot_h)[:,:3]
  desired=.003+(flight_height(float(u)%1) if label=='run' else 0.)
  delta=desired-float(points[:,1].min());tables[key][i,1]+=delta;correction.append(delta)
 tables[key][-1]=tables[key][0]
 ground_notes[label]={'translation_correction_range':[float(min(correction)),float(max(correction))],
                      'contact_margin':.003,'aerial_height':profile['flight'] if label=='run' else 0.}
ground(walk,phase,'walk');ground(idle,idle_phase,'idle');ground(run,run_phase,'run')

output=bytearray(binary)
def add_accessor(values,kind):
 values=np.asarray(values,dtype='<f4');output.extend(b'\0'*(-len(output)%4));offset=len(output);data=values.tobytes();output.extend(data)
 view=len(g['bufferViews']);g['bufferViews'].append({'buffer':0,'byteOffset':offset,'byteLength':len(data)})
 aid=len(g['accessors']);g['accessors'].append({'bufferView':view,'componentType':5126,'count':len(values),'type':kind,'min':values.min(axis=0).tolist(),'max':values.max(axis=0).tolist()})
 return aid
animations=[]
for label,tables,length,phases in [('idle',idle,4.,idle_phase),('walk',walk,duration,phase),('run',run,profile['period'],run_phase)]:
 ti=add_accessor((phases*length)[:,None],'SCALAR');anim={'name':label,'samplers':[],'channels':[]}
 for (ni,path),values in tables.items():
  oi=add_accessor(values,'VEC4' if path=='rotation' else 'VEC3');sampler=len(anim['samplers'])
  anim['samplers'].append({'input':ti,'output':oi,'interpolation':'LINEAR'})
  anim['channels'].append({'sampler':sampler,'target':{'node':ni,'path':path}})
 animations.append(anim)
g['animations']=animations;output.extend(b'\0'*(-len(output)%4));g['buffers'][0]['byteLength']=len(output)
recipe={'source':src.name,'source_sha256':hashlib.sha256(src.read_bytes()).hexdigest(),'species':species,
        'profile':profile,'source_landing_phases':landings,'source_stance_fractions':stance,
        'grounding':ground_notes,'provenance':{'walk':'Tripo quadruped walk; loop/contact cleanup',
        'idle':'Locally authored bind-pose breathing, head and tail motion',
        'run':'Locally authored phased four-limb gait, stance/swing warp, increased excursion and coordinated body motion; species-specific aerial/crawl profile'},
        'unchanged':'mesh geometry, skin weights, skeleton, UVs, textures and original AIGC metadata',
        'validation_status':'requires numerical and actual playback review'}
g['asset'].setdefault('extras',{})['local_quadruped_animation_authoring']=recipe
payload=json.dumps(g,separators=(',',':')).encode();payload+=b' '*(-len(payload)%4)
dst.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(payload)+len(output))+struct.pack('<I4s',len(payload),b'JSON')+payload+struct.pack('<I4s',len(output),b'BIN\0')+output)
dst.with_suffix('.animation_recipe.json').write_text(json.dumps(recipe,indent=2)+'\n')
print(json.dumps({'output':str(dst),'profile':profile,'grounding':ground_notes}))
