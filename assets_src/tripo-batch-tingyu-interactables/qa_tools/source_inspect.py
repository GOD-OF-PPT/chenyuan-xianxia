"""Independent on-disk structural audit; never mutates generator outputs."""
import hashlib
import io
import json
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent
BATCH = ROOT.parent
DT = {5120: 'i1', 5121: 'u1', 5122: '<i2', 5123: '<u2', 5125: '<u4', 5126: '<f4'}
WIDTH = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT2': 4, 'MAT3': 9, 'MAT4': 16}


def glb(path):
    data = path.read_bytes()
    assert struct.unpack_from('<4sII', data) == (b'glTF', 2, len(data)), 'Invalid GLB header/length'
    offset, doc, binary = 12, None, b''
    while offset < len(data):
        length, kind = struct.unpack_from('<II', data, offset)
        offset += 8
        assert offset + length <= len(data), 'Truncated chunk'
        chunk = data[offset:offset + length]
        if kind == 0x4e4f534a:
            assert doc is None, 'Duplicate JSON chunk'
            doc = json.loads(chunk)
        elif kind == 0x004e4942:
            binary = chunk
        offset += length
    assert doc is not None and offset == len(data)
    assert all('uri' not in v for v in doc.get('buffers', [])), 'External buffer'
    assert len(binary) >= doc['buffers'][0]['byteLength']
    return doc, binary


def accessor(doc, binary, index):
    item = doc['accessors'][index]
    assert 'sparse' not in item, 'Sparse accessor requires separate audit'
    view = doc['bufferViews'][item['bufferView']]
    dtype = np.dtype(DT[item['componentType']])
    width = WIDTH[item['type']]
    start = view.get('byteOffset', 0) + item.get('byteOffset', 0)
    stride = view.get('byteStride', width * dtype.itemsize)
    count = item['count']
    assert count > 0 and stride >= width * dtype.itemsize
    assert item.get('byteOffset', 0) + (count - 1) * stride + width * dtype.itemsize <= view['byteLength']
    values = np.ndarray((count, width), dtype=dtype, buffer=binary,
                        offset=start, strides=(stride, dtype.itemsize))
    assert np.isfinite(values).all(), 'Non-finite accessor'
    return values


def inspect(path):
    doc, binary = glb(path)
    nodes = doc.get('nodes', [])
    parents = {}
    for i, node in enumerate(nodes):
        assert not ('matrix' in node and any(k in node for k in ('translation', 'rotation', 'scale'))), 'Matrix/TRS conflict'
        for child in node.get('children', []):
            assert 0 <= child < len(nodes) and child != i, 'Invalid child node'
            assert child not in parents, 'Multiple node parents'
            parents[child] = i
        if 'mesh' in node:
            assert 0 <= node['mesh'] < len(doc.get('meshes', [])), 'Invalid mesh reference'
        if 'skin' in node:
            assert 0 <= node['skin'] < len(doc.get('skins', [])), 'Invalid skin reference'
    for i in range(len(nodes)):
        chain, cur = set(), i
        while cur in parents:
            assert cur not in chain, 'Cyclic node hierarchy'
            chain.add(cur)
            cur = parents[cur]
    for scene in doc.get('scenes', []):
        assert all(0 <= i < len(nodes) for i in scene.get('nodes', [])), 'Invalid scene node'
    for skin in doc.get('skins', []):
        joints = skin['joints']
        assert len(joints) == len(set(joints)) and all(0 <= i < len(nodes) for i in joints), 'Invalid skin joint references'
        if 'inverseBindMatrices' in skin:
            assert doc['accessors'][skin['inverseBindMatrices']]['count'] == len(joints), 'Inverse-bind count mismatch'
        if 'skeleton' in skin:
            assert 0 <= skin['skeleton'] < len(nodes), 'Invalid skeleton reference'
    for i in range(len(doc.get('accessors', []))):
        accessor(doc, binary, i)
    triangles, vertices = 0, 0
    for mesh in doc.get('meshes', []):
        for prim in mesh['primitives']:
            assert prim.get('mode', 4) == 4, 'Non-triangle topology'
            positions = accessor(doc, binary, prim['attributes']['POSITION'])
            vertices += len(positions)
            if 'indices' in prim:
                indices = accessor(doc, binary, prim['indices'])
                assert indices.max() < len(positions) and indices.min() >= 0
                count = len(indices)
            else:
                count = len(positions)
            assert count % 3 == 0
            triangles += count // 3
    assert triangles > 0
    textures = []
    for image in doc.get('images', []):
        assert 'bufferView' in image and 'uri' not in image, 'Non-embedded image'
        view = doc['bufferViews'][image['bufferView']]
        start = view.get('byteOffset', 0)
        payload = binary[start:start + view['byteLength']]
        with Image.open(io.BytesIO(payload)) as im:
            im.verify()
        with Image.open(io.BytesIO(payload)) as im:
            textures.append(list(im.size))
    materials = [{
        'base_color': 'baseColorTexture' in m.get('pbrMetallicRoughness', {}),
        'metallic_roughness': 'metallicRoughnessTexture' in m.get('pbrMetallicRoughness', {}),
        'normal': 'normalTexture' in m,
    } for m in doc.get('materials', [])]
    animation_names = []
    for animation in doc.get('animations', []):
        animation_names.append(animation.get('name'))
        for channel in animation['channels']:
            assert 0 <= channel['sampler'] < len(animation['samplers']), 'Invalid animation sampler'
            assert 0 <= channel['target']['node'] < len(nodes), 'Invalid animation target node'
        for sampler in animation['samplers']:
            times = accessor(doc, binary, sampler['input']).ravel()
            assert np.all(np.diff(times) > 0), 'Unordered animation times'
            assert times[-1] > 0, 'Zero duration animation'
    return {'bytes': path.stat().st_size, 'sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
            'triangles': triangles, 'vertices': vertices, 'textures': textures,
            'materials': materials, 'skins': [len(s['joints']) for s in doc.get('skins', [])],
            'animations': animation_names}


def main(numbers):
    batch = json.loads((BATCH / 'batch.json').read_text())
    state = json.loads((ROOT / 'state.json').read_text())
    out = ROOT / 'audits'
    out.mkdir(exist_ok=True)
    for a in batch['assets']:
        if a['order'] not in numbers:
            continue
        folder = BATCH / f"{a['order']:02d}-{Path(a['file_name']).stem}"
        result = {'order': a['order'], 'status': a['status'], 'files': {}, 'errors': [],
                  'limitations': ['Structural checks do not establish visual quality or correct foot contact.']}
        expected = ['reference_front.png', Path(a['file_name']).stem + '_source.glb', a['file_name']]
        if a['rig'] != 'none':
            expected.append(Path(a['file_name']).stem + '_rigged_raw.glb')
        for name in expected:
            path = folder / name
            if not path.is_file():
                result['errors'].append('missing ' + name)
                continue
            try:
                if path.suffix == '.glb':
                    info = inspect(path)
                    assert info['triangles'] <= a['face_limit'], 'Triangle limit exceeded'
                    assert info['textures'] and all(v == [4096, 4096] for v in info['textures']), '4K texture requirement'
                    assert info['materials'] and all(all(v.values()) for v in info['materials']), 'Missing PBR texture'
                    if name == a['file_name']:
                        if a['rig'] == 'none':
                            assert not info['skins'] and not info['animations'], 'Unexpected static rig/animation'
                        else:
                            expected_bones = 65 if a['rig'] == 'mixamo_biped' else state.get('skeleton_expectations', {}).get(str(a['order']), {}).get('actual_bones', 41)
                            assert info['skins'] == [expected_bones], 'Skeleton mismatch'
                            assert set(a['animations']).issubset(info['animations']), 'Missing requested animation'
                    result['files'][name] = info
                else:
                    with Image.open(path) as im:
                        im.verify()
                    result['files'][name] = {'sha256': hashlib.sha256(path.read_bytes()).hexdigest()}
                recorded = a.get('files', {}).get(name, {}).get('sha256')
                if recorded:
                    assert recorded == result['files'][name]['sha256'], 'Receipt hash mismatch'
            except Exception as exc:
                result['errors'].append(f'{name}: {exc}')
        (out / f"{a['order']:02d}.json").write_text(json.dumps(result, indent=2) + '\n')
        print(json.dumps({'order': a['order'], 'errors': result['errors'], 'files': list(result['files'])}))


if __name__ == '__main__':
    main(set(map(int, sys.argv[1:])) or set(range(1, 25)))
