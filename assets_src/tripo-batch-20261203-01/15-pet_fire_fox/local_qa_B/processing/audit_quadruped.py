from pathlib import Path
import json, sys
from audit import audit
report = audit(sys.argv[1], 121)
report['rig_type'] = 'Tripo quadruped'
report['limitations'][1] = 'Authored bone animation; no dynamic secondary-motion simulation or runtime terrain IK.'
Path(sys.argv[2]).write_text(json.dumps(report, indent=2)+'\n')
print(json.dumps({'file':report['file'],'bones':report['bones'],'errors':report['errors'],
 'clips':[{k:a[k] for k in ('name','duration','sampled_frames','endpoint_vertex_rms','lowest_vertex_y_range','p99_edge_stretch')} for a in report['animations']]}))
