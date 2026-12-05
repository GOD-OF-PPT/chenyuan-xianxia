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
species = 'fox'
profiles = {
 'wolf': dict(period=.80, duty=.28, gain=1.28, pitch=3., flex=2., flight=.025, tail=2.,
              phases={'1_Left':0.,'1_Right':.12,'0_Left':.50,'0_Right':.62}),
 'fox': dict(period=.66, duty=.28, gain=1.35, pitch=2.5, flex=1.2, flight=.025, tail=2.,
             phases={'1_Left':0.,'1_Right':.08,'0_Left':.52,'0_Right':.60}),
 'turtle': dict(period=1.15, duty=.62, gain=1.10, pitch=0., flex=0., flight=0., tail=.4,
                phases={'0_Left':0.,'1_Right':.25,'0_Right':.50,'1_Left':.75}),
}
profile = profiles[species]
profile.pop('gain',None)
profile.update({
 'wolf':dict(stride_ratio=.40,lift_ratio=.32,crouch_ratio=.06,toe_off=18.,fold=24.,forelean=-3.),
 'fox':dict(stride_ratio=.30,lift_ratio=.18,crouch_ratio=.03,toe_off=7.,fold=10.,forelean=-1.5),
 'turtle':dict(stride_ratio=.28,lift_ratio=.13,crouch_ratio=.01,toe_off=4.,fold=7.,forelean=0.)
}[species])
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
def worlds(tracks=None,frame=0,requested=None):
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
 for i in (range(len(nodes)) if requested is None else requested):visit(i)
 return out
def close_loop(values,path,phase):
 values=values.copy();strength=np.clip((phase-.94)/.06,0,1);strength=strength*strength*(3-2*strength)
 if path=='rotation':
  r=Rotation.from_quat(values);delta=r[-1].inv()*r[0]
  values=(r*Rotation.from_rotvec(strength[:,None]*delta.as_rotvec())).as_quat()
 else:values+=strength[:,None]*(values[0]-values[-1])
 values[-1]=values[0]
 return values

source_duration_original=duration
period_splines=[]
for ch in raw['channels']:
 if ch['target']['path']!='rotation' or '_Limb_' not in nodes[ch['target']['node']].get('name',''):continue
 sm=raw['samplers'][ch['sampler']];tt=accessor(g,binary,sm['input']).ravel();vv=accessor(g,binary,sm['output'])
 if len(tt)>2 and np.ptp(vv,axis=0).max()>.01:period_splines.append((tt,Slerp(tt,Rotation.from_quat(vv))))
period_candidates=np.arange(.35,min(1.45,duration*.70),1/240)
period_scores=[]
for candidate in period_candidates:
 query=np.linspace(.02,duration-candidate-.02,80);errors=[]
 for tt,spline in period_splines:
  qa=np.clip(query,tt[0],tt[-1]);qb=np.clip(query+candidate,tt[0],tt[-1])
  errors.extend((spline(qa).inv()*spline(qb)).magnitude().tolist())
 period_scores.append(float(np.sqrt(np.mean(np.square(errors)))))
best_period=int(np.argmin(period_scores))
detected_period=float(period_candidates[best_period]);period_fit_error=period_scores[best_period]
if period_fit_error<np.radians(8):duration=detected_period
print('SOURCE_WALK_PERIOD',source_duration_original,duration,float(np.degrees(period_fit_error)))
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
 if path=='rotation' and '_Limb_' not in nodes[ni].get('name',''):
  rr=Rotation.from_quat(sampled)
  if (rr[-1].inv()*rr[0]).magnitude()>np.radians(2):
   mean=rr.mean();delta=(mean.inv()*rr).as_rotvec()
   basis=np.stack([np.ones(len(phase)),np.cos(2*np.pi*phase),np.sin(2*np.pi*phase),np.cos(4*np.pi*phase),np.sin(4*np.pi*phase)],axis=1)
   fitted=basis@np.linalg.lstsq(basis,delta,rcond=None)[0]
   sampled=(mean*Rotation.from_rotvec(fitted)).as_quat()
 walk[ni,path]=close_loop(sampled,path,phase)
root_bone=names['tripo::Root']
walk[root_bone,'translation'][:,[0,2]]=rest_value(root_bone,'translation')[[0,2]]
# The generic source's body/tail rotations over-fold this fox's inferred joints.
# Keep anatomical root and translations fixed, limit secondary rotation excursions.
for key in list(walk):
 ni,path=key;name=nodes[ni].get('name','')
 if re.fullmatch(r'tripo::[01]_(?:Left|Right)_Limb_\d+',name):continue
 if path!='rotation' or name in ['tripo::Root','bone_23','bone_27']:
  walk[key][:]=rest_value(ni,path)
 else:
  rest_r=Rotation.from_quat(rest_value(ni,path));delta=(rest_r.inv()*Rotation.from_quat(walk[key])).as_rotvec();limit=np.radians(2. if 'Tail_'in name else 3.);norm=np.linalg.norm(delta,axis=1);delta*=np.minimum(1,limit/np.maximum(norm,1e-9))[:,None];walk[key]=(rest_r*Rotation.from_rotvec(delta)).as_quat()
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
# Keep inferred shoulder prefixes at rest; only actual IK limb segments articulate.
for group,bones in groups.items():
 ordered_nodes=[ni for _,ni in sorted(bones)]
 for ni in ordered_nodes[:-4] if len(ordered_nodes)>=4 else []:
  for path in ['rotation','translation','scale']:
   if (ni,path)in walk:walk[ni,path][:]=rest_value(ni,path)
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
run={key:np.tile(rest_value(*key),(len(run_phase),1)) for key in walk}
bend(run,'tripo::Spine_0',pitch_axis,profile['forelean']+profile['pitch']*np.sin(2*np.pi*run_phase))
bend(run,'tripo::Spine_1',pitch_axis,-profile['flex']*np.sin(2*np.pi*run_phase+.4))
bend(run,'tripo::Spine_2',pitch_axis,profile['flex']*.5*np.sin(2*np.pi*run_phase+.4))
bend(run,'tripo::Head_1',pitch_axis,-profile['forelean']*.6-profile['pitch']*.6*np.sin(2*np.pi*run_phase))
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

ground_notes={};diagnostics={}
rest_mats=np.array([rest_world[ni]@inverse[j] for j,ni in enumerate(skin['joints'])])
rest_h=np.c_[positions,np.ones(len(positions))]
rest_xyz=np.einsum('nv,nvij,nj->ni',weights,rest_mats[joint_indices],rest_h)[:,:3]
skin_lookup={ni:j for j,ni in enumerate(skin['joints'])}
def descendants(ni):
 result={ni}
 for child in nodes[ni].get('children',[]):result.update(descendants(child))
 return result
legs={}
for group,listed in groups.items():
 ordered=[ni for _,ni in sorted(listed)]
 # Actual fox rear-left hip sits in named bone_23 above its 3 named limb joints.
 if group=='1_Left' and len(ordered)==3 and nodes[parents[ordered[0]]].get('name')=='bone_23':ordered=[parents[ordered[0]]]+ordered
 assert len(ordered)>=3
 if len(ordered)>=4:a,b,c,e=ordered[-4:]
 else:a,b,c=ordered;e=c
 assert parents[b]==a and parents[c]==b and (e==c or parents[e]==c)
 pa,pb,pc=(rest_world[n][:3,3] for n in (a,b,c));axis=pc-pa
 pole=pb-pa-axis*np.dot(pb-pa,axis)/np.dot(axis,axis)
 preferred=(up@rest_world[a][:3,:3])*0
 if species=='turtle':preferred=np.cross(up,forward)*(1 if 'Left' in group else -1)
 else:preferred=(-forward if group.startswith('0_') else forward)
 if np.linalg.norm(pole)<1e-6:pole=preferred
 # Preserve each actual rest-pose knee plane; forcing wolf's pole direction flips fox hips.
 l1=float(np.linalg.norm(rest_value(b,'translation')));l2=float(np.linalg.norm(rest_value(c,'translation')))
 foot_rotation=Rotation.from_matrix(rest_world[c][:3,:3])
 toe_offset=rest_value(e,'translation') if e!=c else np.zeros(3)
 toe=rest_world[e][:3,3].copy()
 joint_set=[skin_lookup[n] for n in descendants(c) if n in skin_lookup]
 influence=np.sum(weights*np.isin(joint_indices,joint_set),axis=1)
 fm=(influence>.40)&(rest_xyz[:,1]<toe[1]+max(.025,.20*(l1+l2+np.linalg.norm(toe_offset))))
 if fm.sum()<20:
  joint_set=[skin_lookup[n] for n in ordered]
  influence=np.sum(weights*np.isin(joint_indices,joint_set),axis=1)
  fm=(influence>.35)&(rest_xyz[:,1]<toe[1]+.08)
 assert fm.sum()>10, 'Foot sample missing: '+group
 virtual_toe=False
 if e==c and group=='1_Right':
  # The right hind chain ends at the ankle, unlike the left chain's real toe.
  # Derive a functional toe target from actual skinned sole geometry, not a new bone.
  c_mass=np.sum(weights*(joint_indices==skin_lookup[c]),axis=1);sole_mask=c_mass>.65
  low_cut=np.quantile(rest_xyz[sole_mask,1],.15);sole_mask&=rest_xyz[:,1]<=low_cut
  sole_center=rest_xyz[sole_mask].mean(0);sole_y=float(rest_xyz[sole_mask,1].min())
  left_tip=max(groups['1_Left'])[1];left_toe_y=float(rest_world[left_tip][1,3])
  toe=sole_center.copy();toe[1]=sole_y+left_toe_y
  toe_offset=foot_rotation.inv().apply(toe-rest_world[c][:3,3]);virtual_toe=True
 fh=np.c_[positions[fm],np.ones(fm.sum())]
 neutral_ankle=toe-foot_rotation.apply(toe_offset)
 baseline_h=np.linalg.norm((neutral_ankle-pa)[[0,2]])
 full_length=l1+l2+np.linalg.norm(toe_offset)
 max_half=min(full_length*profile['stride_ratio'],max(.005,.90*(l1+l2)-baseline_h)*.65)
 legs[group]=dict(a=a,b=b,c=c,e=e,pole=pole,l1=l1,l2=l2,foot_r=foot_rotation,
  toe_offset=toe_offset,toe=toe,sole_offset=toe[1]-rest_xyz[fm,1].min(),
  h=fh,j=joint_indices[fm],w=weights[fm],max_half=max_half,length=full_length,sole_vertices=np.flatnonzero(fm),ankle_descendants=joint_set,chain=ordered,virtual_toe=virtual_toe)
common_half=min(v['max_half'] for v in legs.values())
virtual_speed=2*common_half/(profile['period']*profile['duty'])
def align_vectors(a,b):
 a=a/np.linalg.norm(a);b=b/np.linalg.norm(b);cross=np.cross(a,b);length=np.linalg.norm(cross)
 if length<1e-9:
  if np.dot(a,b)>0:return Rotation.identity()
  axis=np.cross(a,up)
  if np.linalg.norm(axis)<1e-6:axis=np.cross(a,forward)
  return Rotation.from_rotvec(axis/np.linalg.norm(axis)*np.pi)
 return Rotation.from_rotvec(cross/length*np.arctan2(length,np.dot(a,b)))
def set_world_rotation(tables,i,ni,rotation):
 ws=worlds(tables,i,[ni]);parent=parents.get(ni)
 parent_r=Rotation.from_matrix(ws[parent][:3,:3]) if parent is not None else Rotation.identity()
 tables[ni,'rotation'][i]=(parent_r.inv()*rotation).as_quat()
def aim_child(tables,i,ni,child,desired):
 ws=worlds(tables,i,[child]);r=Rotation.from_matrix(ws[ni][:3,:3])
 direction=ws[child][:3,3]-ws[ni][:3,3]
 set_world_rotation(tables,i,ni,align_vectors(direction,desired)*r)
def solve_leg(tables,i,leg,target,foot_r,refs):
 a,b,c,e=(leg[k] for k in ('a','b','c','e'))
 tables[a,'rotation'][i]=refs[a][i];tables[b,'rotation'][i]=refs[b][i]
 ws=worlds(tables,i,[a]);pa=ws[a][:3,3];goal=target-foot_r.apply(leg['toe_offset'])
 delta=goal-pa;distance=np.linalg.norm(delta);axis=delta/max(distance,1e-8)
 length=np.clip(distance,abs(leg['l1']-leg['l2'])+.0001,(leg['l1']+leg['l2'])*.985)
 goal=pa+axis*length;along=(length*length+leg['l1']**2-leg['l2']**2)/(2*length)
 pole=leg['pole']-axis*np.dot(leg['pole'],axis)
 if np.linalg.norm(pole)<1e-7:pole=up-axis*np.dot(up,axis)
 pole/=np.linalg.norm(pole)
 # Keep the elbow/knee on the anatomical downward half of the IK circle.
 # This avoids a rear knee crossing above the fox's hip during recovery.
 down=-up+axis*np.dot(up,axis)
 if np.linalg.norm(down)>1e-8:
  down/=np.linalg.norm(down)
  if pole[1]>-.05 and down[1]<-1e-6:
   amount=(pole[1]+.05)/(-down[1]);pole=pole+amount*down;pole/=np.linalg.norm(pole)
 knee=pa+axis*along+pole*np.sqrt(max(0,leg['l1']**2-along**2))
 aim_child(tables,i,a,b,knee-pa)
 wb=worlds(tables,i,[b]);aim_child(tables,i,b,c,goal-wb[b][:3,3])
 set_world_rotation(tables,i,c,foot_r)
 ws_end=worlds(tables,i,[c,e]);endpoint=ws_end[c][:3,3]+Rotation.from_matrix(ws_end[c][:3,:3]).apply(leg['toe_offset']) if leg['virtual_toe'] else ws_end[e][:3,3]
 return float(np.linalg.norm(endpoint-target))
def smoothstep(x):x=np.clip(x,0,1);return x*x*(3-2*x)
def spatial_target(group,u,leg,label,source_world):
 toe=leg['toe'].copy();foot_r=leg['foot_r'];contact=True;desired=.003
 if label=='run':
  v=(u-profile['phases'][group])%1;d=profile['duty'];contact=v<d
  if contact:
   x=common_half*(1-2*v/d)
   pitch=profile['toe_off']*smoothstep((v/d-.55)/.45)
  else:
   q=(v-d)/(1-d);velocity=-virtual_speed*profile['period']*(1-d)
   x=(2*q**3-3*q*q+1)*(-common_half)+(q**3-2*q*q+q)*velocity+(-2*q**3+3*q*q)*common_half+(q**3-q*q)*velocity
   desired+=leg['length']*profile['lift_ratio']*np.sin(np.pi*q)**2
   pitch=profile['toe_off']*(1-smoothstep(q))+profile['fold']*np.sin(np.pi*q)**2
  desired+=flight_height(u)
  toe+=forward*x
  foot_r=Rotation.from_rotvec(-pitch_axis*np.radians(pitch))*foot_r
 elif label=='walk':
  source_toe=(source_world[leg['c']][:3,3]+Rotation.from_matrix(source_world[leg['c']][:3,:3]).apply(leg['toe_offset'])) if leg['virtual_toe'] else source_world[leg['e']][:3,3].copy();mean_toe=np.mean([(ws[leg['c']][:3,3]+Rotation.from_matrix(ws[leg['c']][:3,:3]).apply(leg['toe_offset'])) if leg['virtual_toe'] else ws[leg['e']][:3,3] for ws in walk_worlds[:-1]],axis=0)
  toe=leg['toe']+.65*(source_toe-mean_toe);foot_r=leg['foot_r']
  v=(u-landings[group])%1;d=stance[group];contact=v<d
  if not contact:desired+=.12*leg['length']*np.sin(np.pi*(v-d)/(1-d))**2
 toe[1]=desired+leg['sole_offset']
 return toe,foot_r,contact,desired
def plant(tables,phases,label):
 root_key=(scene_root,'translation');tables[root_key]=np.tile(rest_value(scene_root,'translation'),(len(phases),1))
 refs={n:tables[n,'rotation'].copy() for leg in legs.values() for n in (leg['a'],leg['b'])}
 frames=[];root_values=[]
 for i,phase_value in enumerate(phases):
  u=float(phase_value)%1;source_world=walk_worlds[i] if label=='walk' else rest_world
  targets={k:spatial_target(k,u,leg,label,source_world) for k,leg in legs.items()}
  wanted=-min(v['length'] for v in legs.values())*profile['crouch_ratio']+flight_height(u)*.8 if label=='run' else 0.
  reach_errors={}
  for iteration in range(8):
   tables[root_key][i]=rest_value(scene_root,'translation');base=worlds(tables,i,[leg["a"] for leg in legs.values()])
   limits=[wanted]
   for key,leg in legs.items():
    target,foot_r,contact,desired=targets[key];ankle=target-foot_r.apply(leg['toe_offset']);pa=base[leg['a']][:3,3]
    horizontal=np.linalg.norm((ankle-pa)[[0,2]]);maximum=(leg['l1']+leg['l2'])*.98
    vertical=np.sqrt(max(.00000001,maximum*maximum-horizontal*horizontal))
    limits.append(float(ankle[1]+vertical-pa[1]))
   low=min(limits);body_y=low-np.log(np.exp(-1000*(np.array(limits)-low)).sum())/1000
   tables[root_key][i,1]+=body_y
   for key,leg in legs.items():reach_errors[key]=solve_leg(tables,i,leg,targets[key][0],targets[key][1],refs)
   ws=worlds(tables,i);mats=np.array([ws[ni]@inverse[j] for j,ni in enumerate(skin['joints'])])
   measured={}
   for key,leg in legs.items():
    points=np.einsum('nv,nvij,nj->ni',leg['w'],mats[leg['j']],leg['h'])[:,:3]
    measured[key]=float(points[:,1].min())
    if iteration<7:targets[key][0][1]+=targets[key][3]-measured[key]
  root_values.append(body_y)
  frames.append({'phase':u,'root_y':body_y,'feet':{key:{'support':bool(targets[key][2]),'desired_sole_y':float(targets[key][3]),'actual_sole_y':measured[key],'toe_xyz':ws[leg['e']][:3,3].tolist(),'reach_error':reach_errors[key]} for key,leg in legs.items()}})
 for values in tables.values():values[-1]=values[0]
 diagnostics[label]=frames
 ground_notes[label]={'method':'individual paw spatial targets and analytic two-link IK',
  'body_y_range':[float(min(root_values)),float(max(root_values))],
  'max_support_sole_error':max(abs(f['feet'][k]['actual_sole_y']-.003) for f in frames for k in legs if f['feet'][k]['support']),
  'max_reach_error':max(f['feet'][k]['reach_error'] for f in frames for k in legs),
  'contact_margin':.003,'common_half_stride':common_half if label=='run' else None,
  'virtual_forward_speed':virtual_speed if label=='run' else None}
plant(walk,phase,'walk');plant(idle,idle_phase,'idle');plant(run,run_phase,'run')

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
        'grounding':ground_notes,'provenance':{'walk':'Tripo sourcewalk singlecycle extracted; shoulder/body drift limited; soleXZ waveform rebased around actualbindfeet at65percentexcursion, footorientationconditioned, individualsoleIKcontactcleanup. Rawsourcepreserved.',
        'idle':'Locally authored bind-pose breathing, head and tail motion',
        'run':'Locally authored spatial stance/swing trajectories, analytic limb IK, paw roll, body flexion and species-specific aerial/crawl profile; not retimed walk'},
        'unchanged':'mesh geometry, skin weights, skeleton, UVs, textures and original AIGC metadata',
        'validation_status':'requires numerical and actual playback review'}
recipe['actual_fox_leg_chains']={k:{'nodes':[nodes[n].get('name') for n in v['chain']],'sole_vertex_count':len(v['sole_vertices']),'ankle_descendant_skin_joints':v['ankle_descendants'],'virtual_toe':v['virtual_toe'],'toe_offset':v['toe_offset'].tolist(),'full_chain_length_m':v['length']} for k,v in legs.items()};recipe['gait_method']='spatial paw targets + actual foxchain two-link IK'; recipe['source_walk_duration_original']=source_duration_original; recipe['source_walk_extracted_period']=duration; recipe['source_period_fit_error_degrees']=float(np.degrees(period_fit_error)); recipe['gait_diagnostics_file']=dst.with_suffix('.gait_diagnostics.json').name
dst.with_suffix('.gait_diagnostics.json').write_text(json.dumps(diagnostics,indent=2)+'\n')
g['asset'].setdefault('extras',{})['local_quadruped_animation_authoring']=recipe
payload=json.dumps(g,separators=(',',':')).encode();payload+=b' '*(-len(payload)%4)
dst.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(payload)+len(output))+struct.pack('<I4s',len(payload),b'JSON')+payload+struct.pack('<I4s',len(output),b'BIN\0')+output)
dst.with_suffix('.animation_recipe.json').write_text(json.dumps(recipe,indent=2)+'\n')
print(json.dumps({'output':str(dst),'profile':profile,'grounding':ground_notes}))
