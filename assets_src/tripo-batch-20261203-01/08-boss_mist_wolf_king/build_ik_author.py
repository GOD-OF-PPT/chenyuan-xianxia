"""Build a standalone spatial-foot-trajectory variant, preserving the first draft."""
from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'author_quadruped.py').read_text()
s=s.replace('def worlds(tracks=None,frame=0):','def worlds(tracks=None,frame=0,requested=None):')
s=s.replace('for i in range(len(nodes)):visit(i)','for i in (range(len(nodes)) if requested is None else requested):visit(i)')
s=s.replace('phase=np.linspace(0,1,97);walk={}', '''source_duration_original=duration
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
phase=np.linspace(0,1,97);walk={}''')
s=s.replace('walk[ni,path]=close_loop(sampled,path,phase)', '''if path=='rotation' and '_Limb_' not in nodes[ni].get('name',''):
  rr=Rotation.from_quat(sampled)
  if (rr[-1].inv()*rr[0]).magnitude()>np.radians(2):
   mean=rr.mean();delta=(mean.inv()*rr).as_rotvec()
   basis=np.stack([np.ones(len(phase)),np.cos(2*np.pi*phase),np.sin(2*np.pi*phase),np.cos(4*np.pi*phase),np.sin(4*np.pi*phase)],axis=1)
   fitted=basis@np.linalg.lstsq(basis,delta,rcond=None)[0]
   sampled=(mean*Rotation.from_rotvec(fitted)).as_quat()
 walk[ni,path]=close_loop(sampled,path,phase)''')
s=s.replace("profile = profiles[species]", """profile = profiles[species]
profile.pop('gain',None)
profile.update({
 'wolf':dict(stride_ratio=.40,lift_ratio=.32,crouch_ratio=.06,toe_off=18.,fold=24.,forelean=-3.),
 'fox':dict(stride_ratio=.45,lift_ratio=.38,crouch_ratio=.08,toe_off=22.,fold=30.,forelean=-4.),
 'turtle':dict(stride_ratio=.28,lift_ratio=.13,crouch_ratio=.01,toe_off=4.,fold=7.,forelean=0.)
}[species])""")
start=s.index('run={key:sample_loop')
end=s.index("\nprimitive=g['meshes']",start)
s=s[:start]+'''run={key:np.tile(rest_value(*key),(len(run_phase),1)) for key in walk}
bend(run,'tripo::Spine_0',pitch_axis,profile['forelean']+profile['pitch']*np.sin(2*np.pi*run_phase))
bend(run,'tripo::Spine_1',pitch_axis,-profile['flex']*np.sin(2*np.pi*run_phase+.4))
bend(run,'tripo::Spine_2',pitch_axis,profile['flex']*.5*np.sin(2*np.pi*run_phase+.4))
bend(run,'tripo::Head_1',pitch_axis,-profile['forelean']*.6-profile['pitch']*.6*np.sin(2*np.pi*run_phase))
bend(run,'tripo::Tail_0',up,profile['tail']*np.sin(2*np.pi*run_phase+.6))
for key in run:run[key][-1]=run[key][0]
''' + s[end:]
start=s.index('ground_notes={}')
end=s.index('\noutput=bytearray(binary)',start)
ik=r'''
ground_notes={};diagnostics={}
rest_mats=np.array([rest_world[ni]@inverse[j] for j,ni in enumerate(skin['joints'])])
rest_h=np.c_[positions,np.ones(len(positions))]
rest_xyz=np.einsum('nv,nvij,nj->ni',weights,rest_mats[joint_indices],rest_h)[:,:3]
skin_lookup={ni:j for j,ni in enumerate(skin['joints'])}
legs={}
for group,listed in groups.items():
 ordered=[ni for _,ni in sorted(listed)]
 assert len(ordered)>=3
 if len(ordered)>=4:a,b,c,e=ordered[-4:]
 else:a,b,c=ordered;e=c
 assert parents[b]==a and parents[c]==b and (e==c or parents[e]==c)
 pa,pb,pc=(rest_world[n][:3,3] for n in (a,b,c));axis=pc-pa
 pole=pb-pa-axis*np.dot(pb-pa,axis)/np.dot(axis,axis)
 preferred=(up@rest_world[a][:3,:3])*0
 if species=='turtle':preferred=np.cross(up,forward)*(1 if 'Left' in group else -1)
 else:preferred=(-forward if group.startswith('0_') else forward)
 if np.linalg.norm(pole)<1e-6 or np.dot(pole,preferred)<0:pole=preferred
 elif species!='turtle':pole=pole+.5*np.linalg.norm(pole)*preferred
 l1=float(np.linalg.norm(rest_value(b,'translation')));l2=float(np.linalg.norm(rest_value(c,'translation')))
 foot_rotation=Rotation.from_matrix(rest_world[c][:3,:3])
 toe_offset=rest_value(e,'translation') if e!=c else np.zeros(3)
 toe=rest_world[e][:3,3].copy()
 joint_set=[skin_lookup[n] for n in set((c,e))]
 influence=np.sum(weights*np.isin(joint_indices,joint_set),axis=1)
 fm=(influence>.40)&(rest_xyz[:,1]<toe[1]+max(.025,.20*(l1+l2+np.linalg.norm(toe_offset))))
 if fm.sum()<20:
  joint_set=[skin_lookup[n] for n in ordered]
  influence=np.sum(weights*np.isin(joint_indices,joint_set),axis=1)
  fm=(influence>.35)&(rest_xyz[:,1]<toe[1]+.08)
 assert fm.sum()>10, 'Foot sample missing: '+group
 fh=np.c_[positions[fm],np.ones(fm.sum())]
 neutral_ankle=toe-foot_rotation.apply(toe_offset)
 baseline_h=np.linalg.norm((neutral_ankle-pa)[[0,2]])
 full_length=l1+l2+np.linalg.norm(toe_offset)
 max_half=min(full_length*profile['stride_ratio'],max(.005,.90*(l1+l2)-baseline_h)*.65)
 legs[group]=dict(a=a,b=b,c=c,e=e,pole=pole,l1=l1,l2=l2,foot_r=foot_rotation,
  toe_offset=toe_offset,toe=toe,sole_offset=toe[1]-rest_xyz[fm,1].min(),
  h=fh,j=joint_indices[fm],w=weights[fm],max_half=max_half,length=full_length)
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
 ws=worlds(tables,i);parent=parents.get(ni)
 parent_r=Rotation.from_matrix(ws[parent][:3,:3]) if parent is not None else Rotation.identity()
 tables[ni,'rotation'][i]=(parent_r.inv()*rotation).as_quat()
def aim_child(tables,i,ni,child,desired):
 ws=worlds(tables,i);r=Rotation.from_matrix(ws[ni][:3,:3])
 direction=ws[child][:3,3]-ws[ni][:3,3]
 set_world_rotation(tables,i,ni,align_vectors(direction,desired)*r)
def solve_leg(tables,i,leg,target,foot_r,refs):
 a,b,c,e=(leg[k] for k in ('a','b','c','e'))
 tables[a,'rotation'][i]=refs[a][i];tables[b,'rotation'][i]=refs[b][i]
 ws=worlds(tables,i);pa=ws[a][:3,3];goal=target-foot_r.apply(leg['toe_offset'])
 delta=goal-pa;distance=np.linalg.norm(delta);axis=delta/max(distance,1e-8)
 length=np.clip(distance,abs(leg['l1']-leg['l2'])+.0001,(leg['l1']+leg['l2'])*.985)
 goal=pa+axis*length;along=(length*length+leg['l1']**2-leg['l2']**2)/(2*length)
 pole=leg['pole']-axis*np.dot(leg['pole'],axis)
 if np.linalg.norm(pole)<1e-7:pole=up-axis*np.dot(up,axis)
 pole/=np.linalg.norm(pole)
 knee=pa+axis*along+pole*np.sqrt(max(0,leg['l1']**2-along**2))
 aim_child(tables,i,a,b,knee-pa)
 wb=worlds(tables,i);aim_child(tables,i,b,c,goal-wb[b][:3,3])
 set_world_rotation(tables,i,c,foot_r)
 return float(np.linalg.norm(worlds(tables,i)[e][:3,3]-target))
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
  toe=source_world[leg['e']][:3,3].copy();foot_r=Rotation.from_matrix(source_world[leg['c']][:3,:3])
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
  for iteration in range(4):
   tables[root_key][i]=rest_value(scene_root,'translation');base=worlds(tables,i)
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
    if iteration<3:targets[key][0][1]+=targets[key][3]-measured[key]
  root_values.append(body_y)
  frames.append({'phase':u,'root_y':body_y,'feet':{key:{'support':bool(targets[key][2]),'desired_sole_y':float(targets[key][3]),'actual_sole_y':measured[key],'toe_xyz':worlds(tables,i)[leg['e']][:3,3].tolist(),'reach_error':reach_errors[key]} for key,leg in legs.items()}})
 for values in tables.values():values[-1]=values[0]
 diagnostics[label]=frames
 ground_notes[label]={'method':'individual paw spatial targets and analytic two-link IK',
  'body_y_range':[float(min(root_values)),float(max(root_values))],
  'max_support_sole_error':max(abs(f['feet'][k]['actual_sole_y']-.003) for f in frames for k in legs if f['feet'][k]['support']),
  'max_reach_error':max(f['feet'][k]['reach_error'] for f in frames for k in legs),
  'contact_margin':.003,'common_half_stride':common_half if label=='run' else None,
  'virtual_forward_speed':virtual_speed if label=='run' else None}
plant(walk,phase,'walk');plant(idle,idle_phase,'idle');plant(run,run_phase,'run')
'''
ik=ik.replace('ws=worlds(tables,i);parent=parents.get(ni)','ws=worlds(tables,i,[ni]);parent=parents.get(ni)')
ik=ik.replace('ws=worlds(tables,i);r=Rotation.from_matrix(ws[ni]','ws=worlds(tables,i,[child]);r=Rotation.from_matrix(ws[ni]')
ik=ik.replace('ws=worlds(tables,i);pa=ws[a]','ws=worlds(tables,i,[a]);pa=ws[a]')
ik=ik.replace('wb=worlds(tables,i);aim_child','wb=worlds(tables,i,[b]);aim_child')
ik=ik.replace('worlds(tables,i)[e]','worlds(tables,i,[e])[e]')
ik=ik.replace('base=worlds(tables,i)','base=worlds(tables,i,[leg["a"] for leg in legs.values()])')
ik=ik.replace('worlds(tables,i)[leg[\'e\']]','ws[leg[\'e\']]')
s=s[:start]+ik+s[end:]
s=s.replace("'walk':'Tripo quadruped walk; loop/contact cleanup'", "'walk':'Tripo quadruped walk; loop and individual-paw IK contact cleanup'")
s=s.replace("'run':'Locally authored phased four-limb gait, stance/swing warp, increased excursion and coordinated body motion; species-specific aerial/crawl profile'", "'run':'Locally authored spatial stance/swing trajectories, analytic limb IK, paw roll, body flexion and species-specific aerial/crawl profile; not retimed walk'")
s=s.replace("g['asset'].setdefault('extras',{})['local_quadruped_animation_authoring']=recipe", "recipe['gait_method']='spatial paw targets + two-link IK'; recipe['source_walk_duration_original']=source_duration_original; recipe['source_walk_extracted_period']=duration; recipe['source_period_fit_error_degrees']=float(np.degrees(period_fit_error)); recipe['gait_diagnostics_file']=dst.with_suffix('.gait_diagnostics.json').name\ndst.with_suffix('.gait_diagnostics.json').write_text(json.dumps(diagnostics,indent=2)+'\\n')\ng['asset'].setdefault('extras',{})['local_quadruped_animation_authoring']=recipe")
(p/'author_quadruped_ik.py').write_text(s)
print(p/'author_quadruped_ik.py')
