from pathlib import Path
import json, sys
from PIL import Image, ImageDraw
folder=Path(sys.argv[1])
report=json.loads((folder/'qa_authored_numeric.json').read_text())
for clip in report['animations']:
 name=clip['name'];seconds=clip['duration']
 for view,prefix in [('front','qa_'),('back','qa_back_')]:
  paths=[folder/f'{prefix}{name}_{i}.png' for i in range(24)]
  assert all(p.exists() for p in paths)
  sheet=Image.new('RGB',(1920,1080),(24,28,32));draw=ImageDraw.Draw(sheet)
  draw.text((24,20),f'{name} / {view} | 24 actual Godot poses | {seconds:.4f} seconds',fill='white')
  frames=[]
  for i,path in enumerate(paths):
   image=Image.open(path).convert('RGB')
   tile=image.resize((320,240))
   x=(i%6)*320;y=60+(i//6)*240
   sheet.paste(tile,(x,y));draw.text((x+6,y+5),f'{i+1:02d}/24',fill='white')
   frame=image.copy();frame.thumbnail((768,576));frames.append(frame.quantize(colors=256,method=Image.Quantize.FASTOCTREE))
  draw.text((24,1040),'Studio quadruped skeleton/walk; local idle/run gait authoring and ground/loop cleanup. No runtime physics.',fill=(180,194,199))
  sheet.save(folder/f'qa_{name}_{view}_contact.jpg',quality=93)
  boundaries=[round(i*seconds*100/len(frames))*10 for i in range(len(frames)+1)]
  durations=[max(20,boundaries[i+1]-boundaries[i]) for i in range(len(frames))]
  frames[0].save(folder/f'qa_{name}_{view}.gif',save_all=True,append_images=frames[1:],duration=durations,loop=0,optimize=False)
print(folder)
