"""Read-only positional-weld connectivity observations for a static source GLB."""
from pathlib import Path
import json
import sys
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from audit_static import glb,accessor

path=Path(sys.argv[1]);output=Path(sys.argv[2]);doc,binary=glb(path)
result={'source_file':str(path),'weld_tolerance':1e-6,'primitives':[]}
for mi,mesh in enumerate(doc['meshes']):
    for pi,primitive in enumerate(mesh['primitives']):
        points=accessor(doc,binary,primitive['attributes']['POSITION'])
        faces=accessor(doc,binary,primitive['indices']).ravel().reshape(-1,3)
        unique,first,inverse=np.unique(np.round(points/1e-6).astype(np.int64),axis=0,return_index=True,return_inverse=True)
        triangles=inverse[faces]
        edges=np.concatenate([triangles[:,[0,1]],triangles[:,[1,2]],triangles[:,[2,0]]])
        graph=coo_matrix((np.ones(len(edges)),(edges[:,0],edges[:,1])),shape=(len(unique),len(unique)))
        count,labels=connected_components(graph,directed=False)
        rows=[]
        for label in range(count):
            subset=points[first[labels==label]]
            if not len(subset):continue
            rows.append({'welded_vertices':int(len(subset)),
                         'triangles':int(np.sum(labels[triangles[:,0]]==label)),
                         'bounds_min':subset.min(0).tolist(),'bounds_max':subset.max(0).tolist()})
        result['primitives'].append({'mesh':mi,'primitive':pi,'connected_components':count,
                                     'components':sorted(rows,key=lambda r:r['triangles'],reverse=True)})
result['limitations']='Position-weld topology supplements actual multiview inspection; disconnected touching surfaces may be visually grouped, and adjacency alone does not prove useful silhouette or base contact.'
output.write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps({'primitives':[{'components':p['connected_components'],'largest_triangle_counts':[c['triangles'] for c in p['components'][:8]]} for p in result['primitives']]}))
