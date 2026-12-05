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

if __name__ == '__main__':
    path=Path(sys.argv[1]);output=Path(sys.argv[2]);cap=int(sys.argv[3])
    report=inspect(path)
    doc,binary=glb(path)
    assert report['triangles']<=cap
    assert len(report['textures'])==3 and all(size==[4096,4096] for size in report['textures'])
    assert not report['skins'] and not report['animations']
    assert all(all(m.values()) for m in report['materials'])
    aigc={}
    def collect_aigc(value,path='root'):
        if isinstance(value,dict):
            for key,child in value.items():
                if 'aigc' in key.lower():aigc[path+'.'+key]=child
                collect_aigc(child,path+'.'+key)
        elif isinstance(value,list):
            for index,child in enumerate(value):collect_aigc(child,path+'['+str(index)+']')
    collect_aigc(doc)
    report.update(face_cap=cap,original_aigc=aigc,aigc_present=bool(aigc),
                  provider_asset_metadata=doc['asset'],source_unmodified=True,errors=[])
    if not aigc:
        report['provenance_observation']='Original Studio static GLB contains generator Tripo but no AIGC/ProduceID field. Original bytes are preserved; no metadata is fabricated. UI task identity and exact download filename/hash are recorded in the receipt.'
    geometry=[]
    for mesh in doc['meshes']:
        for primitive in mesh['primitives']:
            xyz=accessor(doc,binary,primitive['attributes']['POSITION'])
            ids=accessor(doc,binary,primitive['indices']).ravel().reshape(-1,3)
            triangles=xyz[ids]
            cross=np.cross(triangles[:,1]-triangles[:,0],triangles[:,2]-triangles[:,0])
            area=np.linalg.norm(cross,axis=1)*.5
            quantized=np.round(xyz/1e-6).astype(np.int64)
            _,welded=np.unique(quantized,axis=0,return_inverse=True)
            faces=welded[ids]
            edges=np.sort(np.concatenate([faces[:,[0,1]],faces[:,[1,2]],faces[:,[2,0]]]),axis=1)
            _,counts=np.unique(edges,axis=0,return_counts=True)
            ymin,ymax=float(xyz[:,1].min()),float(xyz[:,1].max())
            lower=triangles.mean(axis=1)[:,1] < ymin+.1*(ymax-ymin)
            geometry.append({'local_bounds_min':xyz.min(axis=0).tolist(),'local_bounds_max':xyz.max(axis=0).tolist(),
                'local_extent':np.ptp(xyz,axis=0).tolist(),'nondegenerate_triangles':int(np.sum(area>1e-12)),
                'weld_tolerance':1e-6,'boundary_edges_after_position_weld':int(np.sum(counts==1)),
                'nonmanifold_edges_after_position_weld':int(np.sum(counts>2)),
                'lower_band_triangles':int(lower.sum()),
                'lower_band_downward_facing_triangles':int(np.sum(lower&(cross[:,1]<-1e-12)))})
    report['geometry_observations']=geometry
    report['limitations']=['Source geometry is not altered. Boundary counts and lower-surface triangles supplement bottom-view inspection; they do not prove every cavity or accessory contact.','Target dimensions and runtime LODs are downstream handoff contracts, not applied to the original source.']
    output.write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
    print(json.dumps({k:report[k] for k in ('bytes','sha256','triangles','vertices','textures','skins','animations','geometry_observations')}))
