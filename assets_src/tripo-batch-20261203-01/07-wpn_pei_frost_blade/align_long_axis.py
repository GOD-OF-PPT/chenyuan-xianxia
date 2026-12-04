"""Bake a rigid sword alignment to +Y; preserve the separate source file."""
from pathlib import Path
import hashlib, json, struct, sys
import numpy as np
from scipy.spatial.transform import Rotation
sys.path.insert(0, str(Path(__file__).resolve().parent))
from audit import read, accessor

src, dst = map(Path, sys.argv[1:3])
g, binary = read(src)
assert len(g['nodes']) == len(g['meshes']) == len(g['scenes']) == 1
assert not g.get('skins') and not g.get('animations')
assert set(g['nodes'][0]) <= {'name', 'mesh'}
primitive = g['meshes'][0]['primitives'][0]
positions = accessor(g, binary, primitive['attributes']['POSITION'])
blade = positions[(positions[:, 1] > .02) & (positions[:, 1] < .55)]
axis = np.linalg.svd(blade - blade.mean(axis=0), full_matrices=False)[2][0]
axis *= 1 if axis[1] > 0 else -1
axis = axis / np.linalg.norm(axis)
up = np.array([0., 1., 0.])
cross = np.cross(axis, up)
angle = np.arctan2(np.linalg.norm(cross), np.dot(axis, up))
rotation = Rotation.from_rotvec(cross / np.linalg.norm(cross) * angle)
rotated = rotation.apply(positions)
tip = rotated[np.argmin(rotated[:, 1])]
data = bytearray(binary)
for semantic in ('POSITION', 'NORMAL', 'TANGENT'):
    if semantic not in primitive['attributes']:
        continue
    accessor_id = primitive['attributes'][semantic]
    a = g['accessors'][accessor_id]
    assert a['componentType'] == 5126 and not a.get('normalized')
    values = accessor(g, binary, accessor_id).astype(float)
    values[:, :3] = rotation.apply(values[:, :3])
    if semantic == 'POSITION':
        values[:, :3] -= tip
    view = g['bufferViews'][a['bufferView']]
    width = values.shape[1]
    target = np.ndarray(values.shape, dtype='<f4', buffer=data,
                        offset=view.get('byteOffset', 0) + a.get('byteOffset', 0),
                        strides=(view.get('byteStride', width * 4), 4))
    target[:] = values
    if 'min' in a:
        a['min'] = values.min(axis=0).tolist()
    if 'max' in a:
        a['max'] = values.max(axis=0).tolist()
binary = bytes(data)
g['asset'].setdefault('extras', {})['local_alignment'] = {
    'source': src.name,
    'source_sha256': hashlib.sha256(src.read_bytes()).hexdigest(),
    'method': 'PCA of straight lower blade; minimal rotation to +Y baked into positions/normals/tangents; origin at bottom tip',
    'rotation_degrees': float(np.degrees(angle)),
    'preserved': 'shape, topology, UVs, materials, textures and scale',
}
payload = json.dumps(g, separators=(',', ':')).encode()
payload += b' ' * (-len(payload) % 4)
dst.write_bytes(struct.pack('<4sII', b'glTF', 2, 28 + len(payload) + len(binary)) + struct.pack('<I4s', len(payload), b'JSON') + payload + struct.pack('<I4s', len(binary), b'BIN\0') + binary)
print(json.dumps(g['asset']['extras']['local_alignment']))
