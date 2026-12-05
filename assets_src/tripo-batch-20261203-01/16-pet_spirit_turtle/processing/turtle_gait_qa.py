from pathlib import Path
import json,sys,re,numpy as np
from scipy.spatial.transform import Rotation,Slerp
sys.path.insert(0,str(Path(__file__).resolve().parent))
from audit import read,accessor
root=Path(sys.argv[1]).resolve().parent;model=Path(sys.argv[1]);g,b=read(model);nodes=g['nodes'];parents={c:i for i,n in enumerate(nodes) for c in n.get('children',[])};skin=g['skins'][0];joints=skin['joints'];names=[nodes[i].get('name','') for i in joints];pr=g['meshes'][0]['primitives'][0];a=pr['attributes'];pos=accessor(g,b,a['POSITION']);j=accessor(g,b,a['JOINTS_0']).astype(int);w=accessor(g,b,a['WEIGHTS_0']);inv=accessor(g,b,skin['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1)
def worlds(over={}):
 out={}
 def visit(i):
  if i in out:return out[i]
  n=nodes[i]
  if 'matrix'in n:m=np.array(n['matrix']).reshape(4,4).T
  else:
   m=np.eye(4);m[:3,:3]=Rotation.from_quat(over.get((i,'rotation'),n.get('rotation',[0,0,0,1]))).as_matrix()@np.diag(over.get((i,'scale'),n.get('scale',[1,1,1])));m[:3,3]=over.get((i,'translation'),n.get('translation',[0,0,0]))
  out[i]=visit(parents[i])@m if i in parents else m;return out[i]
 for i in range(len(nodes)):visit(i)
 return out
rw=worlds();forward=rw[next(i for i,n in enumerate(nodes) if n.get('name')=='tripo::Head_0')][:3,3]-rw[next(i for i,n in enumerate(nodes) if n.get('name')=='tripo::Spine_0')][:3,3];forward[1]=0;forward/=np.linalg.norm(forward)
restm=np.array([rw[i]@inv[k] for k,i in enumerate(joints)]);rest=np.einsum('nv,nvij,nj->ni',w,restm[j],np.c_[pos,np.ones(len(pos))])[:,:3];height=float(np.ptp(rest[:,1]));masks={};groups=['0_Left','0_Right','1_Left','1_Right']
for group in groups:
 bi=np.array([i for i,n in enumerate(names) if n.startswith('tripo::'+group+'_Limb_')]);mass=np.sum(np.isin(j,bi)*w,1);mask=mass>.65;cut=np.quantile(rest[mask,1],.15);mask&=rest[:,1]<=cut;masks[group]=np.flatnonzero(mask);assert mask.sum()>3
shell_mask=(rest[:,1]>.23)&(rest[:,0]>-.26)&(rest[:,0]<.30);shell_indices=np.flatnonzero(shell_mask);shell_indices=shell_indices[::max(1,len(shell_indices)//1200)];allinds=np.unique(np.concatenate(list(masks.values())+[shell_indices]));lookup={v:i for i,v in enumerate(allinds)};sub=[np.array([lookup[v] for v in masks[k]]) for k in groups];sj=j[allinds];sw=w[allinds];sh=np.c_[pos[allinds],np.ones(len(allinds))]
shell_lookup=np.array([lookup[v] for v in shell_indices]);shell_rest=rest[shell_indices];shell_pairs=np.array([(i,j) for i in range(0,len(shell_indices),max(1,len(shell_indices)//20)) for j in range(i+1,len(shell_indices),max(1,len(shell_indices)//20))]);pair_rest=np.linalg.norm(shell_rest[shell_pairs[:,0]]-shell_rest[shell_pairs[:,1]],axis=1);pair_good=pair_rest>.03;shell_pairs=shell_pairs[pair_good];pair_rest=pair_rest[pair_good];
summary={'candidate_sha256':__import__('hashlib').sha256(model.read_bytes()).hexdigest(),'height_m':height,'sole_vertex_counts':{k:len(v) for k,v in masks.items()},'contact_threshold_m':.008,'clips':[]};arrays={}
for anim in g['animations']:
 if anim['name'] not in ['idle','walk','run']:continue
 tracks=[];duration=0
 for ch in anim['channels']:
  sp=anim['samplers'][ch['sampler']];ts=accessor(g,b,sp['input']).ravel();vals=accessor(g,b,sp['output']);duration=max(duration,float(ts[-1]));tracks.append((ch['target']['node'],ch['target']['path'],ts,vals))
 times=np.linspace(0,duration,241);lows=[];centers=[];shell_ratios=[]
 for t in times:
  over={}
  for ni,path,ts,vals in tracks:
   k=int(np.clip(np.searchsorted(ts,t,side='right')-1,0,len(ts)-2));alpha=float(np.clip((t-ts[k])/(ts[k+1]-ts[k]),0,1)) if len(ts)>1 else 0
   value=vals[0] if len(ts)==1 else (Slerp(ts[k:k+2],Rotation.from_quat(vals[k:k+2]))([np.clip(t,ts[k],ts[k+1])]).as_quat()[0] if path=='rotation' else vals[k]*(1-alpha)+vals[k+1]*alpha)
   over[ni,path]=value
  ws=worlds(over);m=np.array([ws[ni]@inv[k] for k,ni in enumerate(joints)]);p=np.einsum('nv,nvij,nj->ni',sw,m[sj],sh)[:,:3];lows.append([float(p[s,1].min()) for s in sub]);centers.append([p[s].mean(0) for s in sub]);shell_xyz=p[shell_lookup];shell_ratios.append(np.linalg.norm(shell_xyz[shell_pairs[:,0]]-shell_xyz[shell_pairs[:,1]],axis=1)/pair_rest)
 lows=np.array(lows);centers=np.array(centers);contact=lows<=.008;support=contact.sum(1);trajectory=centers@forward
 row={'name':anim['name'],'duration':duration,'sample_count':241,'minimum_supporting_feet':int(support.min()),'maximum_supporting_feet':int(support.max()),'no_support_fraction':float(np.mean(support[:-1]==0)),'per_foot':[],'shell_marker_sample_count':len(shell_indices),'shell_pair_count':len(shell_pairs),'shell_pair_distance_ratio_range':[float(np.min(shell_ratios)),float(np.max(shell_ratios))]}
 for k,group in enumerate(groups):
  con=contact[:-1,k];changes=np.flatnonzero(con!=np.roll(con,1));row['per_foot'].append({'group':group,'contact_fraction':float(con.mean()),'lowest_y_range_m':[float(lows[:,k].min()),float(lows[:,k].max())],'forward_excursion_m':float(np.ptp(trajectory[:,k])),'max_step_displacement_m':float(np.linalg.norm(np.diff(centers[:,k],axis=0),axis=1).max()),'contact_transition_phases':(changes/240).round(4).tolist()})
 summary['clips'].append(row);arrays[anim['name']]={'times':times,'lows':lows,'centers':centers,'contact':contact}
(root/'foot_contact_review.json').write_text(json.dumps(summary,indent=2));np.savez(root/'foot_contact_samples.npz',**{clip+'_'+k:v for clip,data in arrays.items() for k,v in data.items()});print(json.dumps(summary,indent=2))
import matplotlib;matplotlib.use('Agg');import matplotlib.pyplot as plt
fig,axes=plt.subplots(2,2,figsize=(12,7),layout='constrained')
for col,clip in enumerate(['walk','run']):
 data=arrays[clip];ph=data['times']/data['times'][-1]
 for k,group in enumerate(groups):axes[0,col].plot(ph,data['lows'][:,k],label=group)
 axes[0,col].axhline(.008,color='black',ls='--',lw=.8);axes[0,col].set(title=clip+' per-foot sole heights',xlabel='Cycle phase',ylabel='World Y (m)');axes[0,col].legend(fontsize=7)
 axes[1,col].imshow(data['contact'][:-1].T,aspect='auto',interpolation='nearest',extent=[0,1,3.5,-.5],cmap='Greys');axes[1,col].set(yticks=range(4),yticklabels=groups,xlabel='Cycle phase',title='Foot contacts (black = sole ≤8mm)')
fig.savefig(root/'foot_contact_review.png',dpi=150)
