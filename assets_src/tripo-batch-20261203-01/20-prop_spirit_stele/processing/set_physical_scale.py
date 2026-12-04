from pathlib import Path
import sys,json,struct,hashlib
src,dst=map(Path,sys.argv[1:3]);factor=float(sys.argv[3]);assert factor>0
b=src.read_bytes();assert struct.unpack_from('<4sII',b)==(b'glTF',2,len(b));n=struct.unpack_from('<I',b,12)[0];g=json.loads(b[20:20+n]);tail=b[20+n:];assert not g.get('skins') and not g.get('animations')
scene=g['scenes'][g.get('scene',0)];roots=scene['nodes'];node=len(g['nodes']);g['nodes'].append({'name':'requested_physical_scale','scale':[factor]*3,'children':roots});scene['nodes']=[node]
g['asset'].setdefault('extras',{})['physical_scale_adjustment']={'source_sha256':hashlib.sha256(b).hexdigest(),'uniform_scale_factor':factor,'source_unchanged':True,'note':'Root transform only; embedded mesh, textures and authored geometry unchanged.'}
s=json.dumps(g,separators=(',',':')).encode();s+=b' '*(-len(s)%4);dst.write_bytes(struct.pack('<4sII',b'glTF',2,20+len(s)+len(tail))+struct.pack('<I4s',len(s),b'JSON')+s+tail);print(hashlib.sha256(dst.read_bytes()).hexdigest())
