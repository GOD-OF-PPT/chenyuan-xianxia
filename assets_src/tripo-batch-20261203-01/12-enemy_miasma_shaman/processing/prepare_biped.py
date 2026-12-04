"""Keep requested clips, anchor locomotion, and close cyclic animation seams.

The original rig export is preserved separately. This does not change mesh,
textures, skin weights, skeleton, or model scale.
"""
import hashlib, json, struct, sys
from pathlib import Path
import numpy as np
from scipy.spatial.transform import Rotation

sys.path.insert(0, str(Path(__file__).resolve().parent))
from audit import read, accessor

src, dst = map(Path, sys.argv[1:3])
requested = sys.argv[3].split(',')
height_arg = sys.argv[4] if len(sys.argv) > 4 else '0'
height_offsets = json.loads(height_arg) if height_arg.startswith('{') else float(height_arg)
g, original_binary = read(src)
binary = bytearray(original_binary)
hips = [i for i, node in enumerate(g['nodes']) if node.get('name') == 'mixamorig:Hips']
assert len(hips) == 1, 'Expected Mixamo Hips'
hip = hips[0]
anchor = np.array(g['nodes'][hip].get('translation', [0, 0, 0]))
selected = []
changes = []

def add_values(source_accessor, values):
    binary.extend(b'\0' * (-len(binary) % 4))
    offset = len(binary)
    raw = values.astype('<f4').tobytes()
    binary.extend(raw)
    view_index = len(g['bufferViews'])
    g['bufferViews'].append({'buffer': 0, 'byteOffset': offset, 'byteLength': len(raw)})
    a = dict(g['accessors'][source_accessor])
    assert a['componentType'] == 5126 and 'sparse' not in a
    a['bufferView'] = view_index
    a['byteOffset'] = 0
    a['min'] = values.min(axis=0).tolist()
    a['max'] = values.max(axis=0).tolist()
    g['accessors'].append(a)
    return len(g['accessors']) - 1

for anim in g.get('animations', []):
    name = anim.get('name', '').lower()
    if name not in requested:
        continue
    anim['name'] = name
    height_offset = float(height_offsets.get(name, 0.0)) if isinstance(height_offsets, dict) else height_offsets
    corrections = []
    for channel in anim['channels']:
        sampler = dict(anim['samplers'][channel['sampler']])
        assert sampler.get('interpolation', 'LINEAR') in ('LINEAR', 'STEP')
        output = sampler['output']
        values = accessor(g, original_binary, output).astype(float)
        times = accessor(g, original_binary, sampler['input']).ravel()
        target = channel['target']
        changed = False
        if target['node'] == hip and target['path'] == 'translation':
            values[:, [0, 2]] = anchor[[0, 2]]
            values[:, 1] += height_offset
            changed = True
            corrections.append('hips XZ fixed to bind pose')
        if name in ('idle', 'walk', 'run') and len(times) > 1:
            window = min(0.20, float(times[-1] - times[0]) * 0.25)
            strength = np.clip((times - (times[-1] - window)) / window, 0, 1)
            strength = strength * strength * (3 - 2 * strength)
            if target['path'] == 'rotation':
                rotations = Rotation.from_quat(values)
                residual = rotations[-1].inv() * rotations[0]
                adjustment = Rotation.from_rotvec(strength[:, None] * residual.as_rotvec())
                values = (rotations * adjustment).as_quat()
            elif target['path'] in ('translation', 'scale'):
                values += strength[:, None] * (values[0] - values[-1])
            else:
                raise ValueError('Unsupported animation channel')
            values[-1] = values[0]
            changed = True
        if changed:
            sampler['output'] = add_values(output, values)
            anim['samplers'].append(sampler)
            channel['sampler'] = len(anim['samplers']) - 1
    selected.append(anim)
    changes.append({'clip': name, 'loop_closed': name in ('idle', 'walk', 'run'), 'changes': sorted(set(corrections))})

assert sorted(a['name'] for a in selected) == sorted(requested), 'Missing requested clip'
g['animations'] = selected
g['asset'].setdefault('extras', {})['batch_animation_cleanup'] = {
    'source': src.name,
    'source_sha256': hashlib.sha256(src.read_bytes()).hexdigest(),
    'changes': changes,
    'loop_method': 'smoothstep rotation/translation residual over final min(0.20s, quarter clip)',
    'mesh_and_weights': 'unchanged',
    'scale': 'unchanged',
    'flat_ground_height_offset': height_offsets,
}
binary.extend(b'\0' * (-len(binary) % 4))
g['buffers'][0]['byteLength'] = len(binary)
payload = json.dumps(g, separators=(',', ':')).encode()
payload += b' ' * (-len(payload) % 4)
dst.write_bytes(struct.pack('<4sII', b'glTF', 2, 28 + len(payload) + len(binary)) + struct.pack('<I4s', len(payload), b'JSON') + payload + struct.pack('<I4s', len(binary), b'BIN\0') + binary)
print(json.dumps({'output': str(dst), 'changes': changes}, indent=2))
