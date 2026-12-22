"""Captures to the pieces store.py composes.
Usage: python3 mods/when-built/art/cut.py (after capture.sh)
Reads work/captures/, writes work/cuts/panel-<name>.png, work/cuts/notification.png and
work/scenes/<name>.jpg: each panel and the notification cut from its matte pair by the repo's
art/capture.py, each scene the clean capture as a JPEG."""

import os
import sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, f'{HERE}/../../../art')
from capture import cut
CAP, CUTS, SCENES = f'{HERE}/work/captures', f'{HERE}/work/cuts', f'{HERE}/work/scenes'
PANELS = ['site', 'built', 'DomeBasic', 'MartianUniversity', 'HydroponicFarm',
     'SmartApartmentsCCP1', 'FreightStation', 'UpgradedFarm']

def notification():
  """The "Construction Complete" row. In game its bar is about 80% opaque all along and fades out
    to the right, a smudge over a bright scene: here the bar keeps its own colour at full opacity up
    to the end of the text, then fades out over the game's own length."""
  a = np.asarray(cut(CAP, 'built', (0, 64, 640, 420)), dtype=np.float32)
  al = a[..., 3] / 255
  band = np.nonzero(al[:, int(al.shape[1] * .6)] > .25)[0]          # The bar's rows.
  top, bottom = max(band[0] - 16, 0), min(band[-1] + 16, al.shape[0])
  a, al = a[top:bottom], al[top:bottom]

  text_end = np.nonzero(((a[..., :3].mean(axis=2) > 215) & (al > .9)).any(axis=0))[0].max()
  start, end = text_end + 30, np.nonzero((al > .12).any(axis=0))[0].max()
  xs = np.arange(al.shape[1])
  fade = np.clip((end - xs) / (end - start), 0, 1)
  rows = (al[:, text_end + 8:start - 4].mean(axis=1) > .3)[:, None]
  shape = np.where(xs[None, :] >= start - 4, rows.astype(np.float32),
           np.clip((al - .12) / .2, 0, 1))

  colour = a[..., :3].copy()
  colour[:, start - 4:] = np.median(a[:, text_end + 8:start - 4, :3], axis=1, keepdims=True)
  out =Image.fromarray(np.dstack([colour, shape * fade[None, :] * 255]).astype(np.uint8), 'RGBA')
  return out.crop(out.getbbox())

os.makedirs(CUTS, exist_ok=True)
os.makedirs(SCENES, exist_ok=True)
for name in PANELS:
  cut(CAP, name, (1380, 64, 1920, 1015)).save(f'{CUTS}/panel-{name}.png')
notification().save(f'{CUTS}/notification.png')

for name in ('site', 'built', 'dome'):
  Image.open(f'{CAP}/{name}-clean.png').convert('RGB').save(f'{SCENES}/{name}.jpg', quality=92)

for d in (CUTS, SCENES):
  for n in sorted(os.listdir(d)):
    print(os.path.relpath(f'{d}/{n}', HERE), Image.open(f'{d}/{n}').size,
       os.path.getsize(f'{d}/{n}') // 1024, 'KB')
