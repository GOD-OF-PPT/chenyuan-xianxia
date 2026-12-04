from pathlib import Path
import sys
from PIL import Image, ImageDraw

folder = Path(sys.argv[1])
frames = sorted(folder.glob('qa_rest_*.png'))
if not frames:
    raise SystemExit('No rendered frames found')
out = Image.new('RGB', (256 * len(frames), 374), (30, 34, 38))
draw = ImageDraw.Draw(out)
for i, path in enumerate(frames):
    frame = Image.open(path)
    frame.thumbnail((256, 342))
    out.paste(frame, (i * 256 + (256-frame.width)//2, 30))
    draw.text((i * 256 + 100, 10), f'{i*90} deg', fill='white')
out.save(folder / 'qa_turnaround.jpg', quality=92)
for clip in ('idle', 'walk', 'run', 'slash', 'back_idle', 'back_walk', 'back_run', 'back_slash'):
    paths = sorted(folder.glob(f'qa_{clip}_*.png'))
    if not paths:
        continue
    sheet = Image.new('RGB', (256 * len(paths), 370), (30, 34, 38))
    d = ImageDraw.Draw(sheet)
    for i, path in enumerate(paths):
        frame = Image.open(path)
        frame.thumbnail((256, 342))
        sheet.paste(frame, (i * 256 + (256-frame.width)//2, 24))
        d.text((i*256+80, 6), f'{clip} {i+1}/{len(paths)}', fill='white')
    sheet.save(folder/f'qa_{clip}_sheet.jpg', quality=92)
print(folder/'qa_turnaround.jpg')
