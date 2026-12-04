from pathlib import Path
import json, sys
from PIL import Image, ImageDraw
folder=Path(sys.argv[1]);q=json.loads((folder/'qa_authored_numeric.json').read_text())
durations={a['name']:a['duration'] for a in q['animations']}
comparison=Image.new('RGB',(2048,840),(22,26,30));cd=ImageDraw.Draw(comparison)
cd.text((20,15),'Actual orthographic side / flat ground | walk vs independently authored run | normalized phases',fill='white')
row=0
for side in (1,-1):
 for clip in ('walk','run'):
  paths=[folder/f'side_{clip}_{side}_{i}.png' for i in range(48)]
  assert all(p.exists() for p in paths)
  frames=[];contact=Image.new('RGB',(1920,1080),(22,26,30));draw=ImageDraw.Draw(contact)
  draw.text((20,18),f'{clip} side {side}: real GLB {durations[clip]:.6f}s, GIF preview 0.5x, ground grid 0.1 native units',fill='white')
  for i,path in enumerate(paths):
   im=Image.open(path).convert('RGB');gif=im.copy();gif.thumbnail((768,576));frames.append(gif.quantize(colors=256,method=Image.Quantize.FASTOCTREE))
   if i%2==0:
    n=i//2;x=(n%6)*320;y=60+(n//6)*240
    contact.paste(im.resize((320,240)),(x,y));draw.text((x+5,y+5),f'{i:02d}/48',fill='white')
  draw.text((20,1040),'Debug ground is a QA scene only; no plane/base is embedded in the model.',fill=(190,199,205))
  contact.save(folder/f'qa_side_{clip}_{side}_contact.jpg',quality=93)
  bounds=[round(i*durations[clip]*2*100/48)*10 for i in range(49)]
  ds=[max(20,bounds[i+1]-bounds[i]) for i in range(48)]
  frames[0].save(folder/f'qa_side_{clip}_{side}_slow.gif',save_all=True,append_images=frames[1:],duration=ds,loop=0,optimize=False)
  cd.text((8,43+row*192),f'{clip} side {side}',fill='white')
  for j in range(8):
   im=Image.open(paths[j*6]).convert('RGB').resize((256,192));comparison.paste(im,(j*256,60+row*192))
  row+=1
comparison.save(folder/'qa_side_ground_comparison.jpg',quality=94)
print(folder/'qa_side_ground_comparison.jpg')
