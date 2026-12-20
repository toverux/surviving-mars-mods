"""Row icons from the game's top-bar button sprites.
Usage: python3 mods/when-built/art/buttons.py (after art/unpack.sh)
Writes mod/Images/Buttons/<name>.png: the glyph of each sprite, alone on a 72x62 section canvas.
A sprite (144x84) is two 72x84 columns, idle and rollover, each with an upright hex baked in.
Rows.lua BUTTON_BACKS lists the same names: a new one goes in both."""

import os
import numpy as np
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
# The game's files, which the repo's art/unpack.sh unpacks.
SRC = f'{HERE}/../../../art/work/game/IconsRemaster/IPButtons'
OUT = f'{HERE}/../mod/Images/Buttons'

PLAIN = ['normal_priority', 'high_priority', 'urgent_priority', 'specialization_all',
     'specialization_off', 'specialization_on', 'colonists_all', 'colonists_accept', 'tourist',
     'shuttle_transport_all', 'shuttle_transport_cargo', 'shuttle_transport_people', 'open',
     'close', 'link_drone_hub_extender']  # Translucent dark hex.
COLOURED = ['turn_off', 'turn_on', 'turn_warning', 'shuttle_allowed',
      'shuttle_forbidden', 'cancel']  # Opaque green, red or yellow hex.

def glyph(name):
  a = np.asarray(Image.open(f'{SRC}/{name}.png').convert('RGBA').crop((0, 0, 72, 84)),
          dtype=np.float32)
  r, g, b, al = a[..., 0], a[..., 1], a[..., 2], a[..., 3]

  if name in PLAIN:
    # The glyph and its outline are opaque, the hex is not.
    keep = np.clip((al - 150) / 90, 0, 1)
  else:
    # Keep the cream glyph by colour, then give it its thin dark outline back.
    cream = (g > .72 * r) & (b > .50 * r) & (r >= g - 12)
    keep = np.where(cream, np.clip((.3 * r + .59 * g + .11 * b - 70) / 40, 0, 1), 0)

  im = Image.fromarray(np.dstack([a[..., :3], keep * 255]).astype(np.uint8), 'RGBA')
  if name in COLOURED:
    halo = im.split()[3].filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(.5))
    back = Image.new('RGBA', im.size, (13, 22, 38, 0))
    back.putalpha(halo.point(lambda v: int(v * .75)))
    back.alpha_composite(im)
    im = back

  return im.crop(im.getbbox())

os.makedirs(OUT, exist_ok=True)
for name in PLAIN + COLOURED:
  g = glyph(name)

  k = min(1, 48 / g.width, 47 / g.height)
  if k < 1:
    g = g.resize((round(g.width * k), round(g.height * k)), Image.LANCZOS)

  canvas = Image.new('RGBA', (72, 62), (0, 0, 0, 0))
  canvas.alpha_composite(g, ((72 - g.width) // 2, (62 - g.height) // 2))
  canvas.save(f'{OUT}/{name}.png')
print(len(PLAIN + COLOURED), 'icons in mod/Images/Buttons')
