from pathlib import Path
from PIL import Image,ImageDraw
import sys
folder=Path(sys.argv[1]);paths=sorted(folder.glob('qa_[0-7]_*.png'))
assert len(paths)==8
sheet=Image.new('RGB',(2048,820),(24,29,33));draw=ImageDraw.Draw(sheet)
for i,path in enumerate(paths):
    im=Image.open(path).convert('RGB');im.thumbnail((512,384))
    x=(i%4)*512;y=(i//4)*410
    sheet.paste(im,(x+(512-im.width)//2,y+25))
    draw.text((x+12,y+5),path.stem,fill='white')
sheet.save(folder/'qa_eight_views.jpg',quality=94)
print(folder/'qa_eight_views.jpg')
