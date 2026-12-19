"""The store images.
Usage: python3 mods/when-built/art/store.py (after art/unpack.sh, icons.py and cut.py)
Writes mod/Images/preview.jpg and mod/Images/screenshot-1..4.jpg, all 1920x1080, and the square
mod/Images/preview-steam.jpg, each under the 1 MB the Steam upload allows.
Texts come from texts.txt."""

import os
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
WORK, OUT = f'{HERE}/work', f'{HERE}/../mod/Images'
# The game's files, which the repo's art/unpack.sh unpacks.
GAME = f'{HERE}/../../../art/work/game'
SECTIONS = f'{GAME}/IconsRemaster/Sections'
TITLE_BLUE, TEXT, SOFT, CREAM = ((150, 200, 255, 255), (240, 240, 244, 255), (205, 215, 235, 255),
                 (236, 222, 196, 255))

PANEL_W = 414               # An infopanel's width on a 1080p screen.
# The factory's centre in scenes/site.jpg and built.jpg, in 1080p coordinates.
BUILDING = (1008, 524)

def texts():
  """`key = text` lines; " / " is a line break."""
  out = {}
  for line in open(f'{HERE}/texts.txt', encoding='utf-8'):
    if '=' in line and not line.lstrip().startswith('#'):
      k, v = line.split('=', 1)
      out[k.strip()] = v.strip()

  return out

TEXTS = texts()

def font(size, bold=False):
  return ImageFont.truetype(f'{GAME}/libel-suit-{"bk" if bold else "rg"}.ttf', size)

def fitted(s, size, max_w=1840):
  """The font at size, or smaller if s would be wider than max_w."""
  while font(size).getlength(s) > max_w:
    size -= 2
  return font(size)

def text(canvas, xy, s, f, fill=TEXT, anchor='la'):
  d = ImageDraw.Draw(canvas)

  d.text((xy[0] + 2, xy[1] + 3), s, font=f, fill=(0, 0, 0, 190), anchor=anchor)
  d.text(xy, s, font=f, fill=fill, anchor=anchor)

def shade(canvas, box, a0, a1, horizontal=True):
  x0, y0, x1, y1 = box
  ramp = Image.linear_gradient('L').rotate(90 if horizontal else 0).resize((x1 - x0, y1 - y0))
  layer = Image.new('RGBA', (x1 - x0, y1 - y0), (6, 10, 22, 255))

  layer.putalpha(ramp.point(lambda v: int(a0 + (a1 - a0) * v / 255)))
  canvas.alpha_composite(layer, (x0, y0))

def cut(name):
  return Image.open(f'{WORK}/cuts/{name}.png').convert('RGBA')

def ui(im, k=1.0):
  """An interface cut at k times its size on a 1080p screen."""
  f = k * PANEL_W / cut('panel-site').width

  return im.resize((round(im.width * f), round(im.height * f)), Image.LANCZOS)

def scene(name, box, size):
  """The part of a scene given in 1920x1080 coordinates, resized to size."""
  im = Image.open(f'{WORK}/scenes/{name}.jpg').convert('RGBA')
  fx, fy = im.width / 1920, im.height / 1080

  return im.crop((round(box[0] * fx), round(box[1] * fy), round(box[2] * fx),
          round(box[3] * fy))).resize(size, Image.LANCZOS)

def background(name, size, focus=.5):
  """A night shot cover-cropped to size; focus is the horizontal centre of the crop, 0..1."""
  im = Image.open(f'{HERE}/backgrounds/{name}.jpg').convert('RGBA')
  w, h = size
  k = max(w / im.width, h / im.height)
  im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
  x, y = round((im.width - w) * focus), (im.height - h) // 2

  return im.crop((x, y, x + w, y + h))

def place(canvas, im, xy, shadow=140, dim=.74):
  """An interface cut as the game shows it: what lies under its translucent parts is blurred (and
    dimmed a little, for legibility on bright ground), over a soft drop shadow."""
  x, y = xy
  pad = 56
  solid = im.split()[3].point(lambda v: 255 if v > 90 else 0)

  sil = Image.new('RGBA', (im.width + 2 * pad, im.height + 2 * pad), (0, 0, 0, 0))
  sil.paste((0, 0, 0, shadow), (pad, pad + 8), solid)
  canvas.alpha_composite(sil.filter(ImageFilter.GaussianBlur(15)), (x - pad, y - pad))

  under =canvas.crop((x, y, x + im.width, y + im.height)).filter(ImageFilter.GaussianBlur(14))
  canvas.paste(ImageEnhance.Brightness(under).enhance(dim), (x, y),
         solid.filter(ImageFilter.GaussianBlur(1)))
  canvas.alpha_composite(im, (x, y))

def hexagon(back, glyph):
  """A glyph on one of the game's section hexes, backed with the hex's own colour: the game's
    hex is translucent."""
  h = Image.open(f'{SECTIONS}/ip_sections_{back}.png').convert('RGBA').resize(
    glyph.size, Image.LANCZOS)

  solid =Image.new('RGBA', h.size, tuple(h.getpixel((h.width // 2, h.height // 2))[:3]) + (255,))
  solid.putalpha(h.split()[3].point(lambda v: min(255, v * 3)))
  solid.alpha_composite(h)
  solid.alpha_composite(glyph)

  return solid

def recolour(icon, dark=(23, 35, 48), light=(226, 210, 178)):
  """One style for icons the game draws in several (steel, cream, coloured): each keeps its
    shading as a ramp from the outline colour to the row glyphs' cream."""
  a = np.asarray(icon.convert('RGBA'), dtype=np.float32)
  lum = a[..., :3] @ np.array([.3, .59, .11], dtype=np.float32)
  lo, hi = 45, np.percentile(lum[a[..., 3] > 128], 97)

  t = np.clip((lum - lo) / max(hi - lo, 1), 0, 1)[..., None]
  rgb = np.array(dark, dtype=np.float32) * (1 - t) + np.array(light, dtype=np.float32) * t

  return Image.fromarray(np.dstack([rgb, a[..., 3]]).astype(np.uint8), 'RGBA')

def preview():
  """16:9 like the screenshots: Paradox Mods covers it into a 16:9 frame, and the game's Mod Manager
    fits it into one."""
  c = background('dome-night-2', (1920, 1080), .3)
  shade(c, (0, 0, 1240, 1080), 215, 0)

  p = cut('panel-site')
  p = p.resize((round(p.width * 960 / p.height), 960), Image.LANCZOS)
  place(c, p, (1920 - p.width - 70, 60))

  badge = hexagon('on', cut('badge'))
  c.alpha_composite(badge.resize((230, round(230 * badge.height / badge.width)), Image.LANCZOS),
           (70, 70))
  title = fitted(TEXTS['title'], 236, max_w=1920 - p.width - 70 - 40 - (70 + 230 + 34))
  text(c, (70 + 230 + 34, 70 + 4 - title.size // 14), TEXTS['title'], title, TITLE_BLUE)

  # Each text as large as its widest line fits left of the panel, at most at the size given.
  room = 1920 - p.width - 70 - 40 - 76
  y = 400
  for key, size, bold, fill, gap in (('tagline', 120, False, TEXT, 1.1),
                     ('details', 84, True, SOFT, 1.2)):
    lines = TEXTS[key].split(' / ')
    size = min(fitted(l, size, max_w=room).size for l in lines)
    for l in lines:
      text(c, (76, y), l, font(size, bold), fill)
      y += round(size * gap)
    y += 70

  return c

def steam_preview():
  """Square, for Steam Workshop, which fits the preview into a square tile a few hundred pixels
    wide: a large title and tagline, and the When Built section's first rows at over twice their
    size in game. dev/release.lua uploads it to Steam in place of the 16:9 preview."""
  c = background('dome-night-2', (1080, 1080), .3)
  shade(c, (0, 0, 1080, 1080), 225, 60, horizontal=False)

  badge = hexagon('on', cut('badge'))
  c.alpha_composite(badge.resize((190, round(190 * badge.height / badge.width)), Image.LANCZOS),
           (60, 56))
  title = fitted(TEXTS['title'], 200, max_w=1080 - 60 - 190 - 30 - 50)
  text(c, (60 + 190 + 30, 56 + 2 - title.size // 14), TEXTS['title'], title, TITLE_BLUE)

  lines = TEXTS['tagline'].split(' / ')
  size = min(fitted(l, 84, max_w=950).size for l in lines)
  for i, l in enumerate(lines):
    text(c, (66, 300 + i * round(size * 1.15)), l, font(size))

  # The cut's rows from the When Built header to Turn On/Off, in its own pixels.
  p = cut('panel-site')
  p = p.crop((0, 455, p.width, 778))
  p = p.crop(p.getbbox())
  p = p.resize((960, round(p.height * 960 / p.width)), Image.LANCZOS)
  place(c, p, (60, 1080 - 56 - p.height))

  return c

def site_and_building():
  """Screenshot 1. Each half: the scene scaled so the building fills the room left of the panel,
    and the panel on top, larger than in game."""
  c = Image.new('RGBA', (1920, 1080), (10, 16, 32, 255))
  hw, hh, k = 930, 878, .93
  # Both panels at one size, as large as the taller one fits between y 80 and the scene's foot.
  tallest = max(ui(cut('panel-' + name)).height for name in ('site', 'built'))
  scale = min(1.3, (hh - 28) / tallest)

  for i, (name, label) in enumerate((('site', TEXTS['label_site']),
                    ('built', TEXTS['label_built']))):
    x = 20 + i * 950
    p = ui(cut('panel-' + name), scale)
    free = hw - p.width - 14
    x0, y0 = BUILDING[0] - (free / 2 + 6) / k, BUILDING[1] - hh / 2 / k
    c.alpha_composite(scene(name, (x0, y0, x0 + hw / k, y0 + hh / k), (hw, hh)), (x, 66))

    # Under the panel, whose banner covers the faint end of the fade.
    if name == 'built':
      place(c, ui(cut('notification'), 1.1), (982, 82), shadow=90, dim=1)
    place(c, p, (x + hw - 14 - p.width, 80))
    text(c, (x + 465, 8), label, font(46), TITLE_BLUE, 'ma')

  d = ImageDraw.Draw(c)
  d.polygon((950, 14, 984, 36, 950, 58), fill=TITLE_BLUE)
  d.rectangle((926, 29, 952, 43), fill=TITLE_BLUE)
  text(c, (960, 972), TEXTS['caption_1'], fitted(TEXTS['caption_1'], 54), anchor='ma')

  return c

def dome_site():
  """Screenshot 2. The panel as tall as the frame allows; the caption under the dome."""
  c = scene('dome', (0, 0, 1920, 1080), (1920, 1080))
  p = cut('panel-DomeBasic')
  p = ui(p, min(1.6, 1020 / (p.height * PANEL_W / p.width)))
  left = 1920 - 24 - p.width

  shade(c, (0, 910, 1920, 1080), 0, 235, horizontal=False)
  place(c, p, (left, (1080 - p.height) // 2))
  text(c, (left // 2, 984), TEXTS['caption_2'], fitted(TEXTS['caption_2'], 60, left - 80),
     anchor='ma')

  return c

def four_panels():
  """Screenshot 3."""
  c = background('dome-night-1', (1920, 1080))
  shade(c, (0, 0, 1920, 1080), 120, 120)

  panels = [ui(cut('panel-' + n))
       for n in ('MartianUniversity', 'HydroponicFarm', 'SmartApartmentsCCP1',
            'FreightStation')]
  gap = (1920 - sum(p.width for p in panels)) // 5
  x = gap
  for p in panels:
    place(c, p, (x, 70))
    x += p.width + gap

  shade(c, (0, 910, 1920, 1080), 0, 235, horizontal=False)
  text(c, (960, 984), TEXTS['caption_3'], fitted(TEXTS['caption_3'], 60), anchor='ma')

  return c

def not_covered():
  """Screenshot 4: the todo_N rows of texts.txt in two columns, each `game icon | text`."""
  c = background('dome-night-2', (1920, 1080), .3).filter(ImageFilter.GaussianBlur(6))
  shade(c, (0, 0, 1920, 1080), 170, 170)
  text(c, (120, 70), TEXTS['title_4'], font(120), TITLE_BLUE)
  text(c, (124, 222), TEXTS['sub_4'], font(50), SOFT)

  rows = [TEXTS[k].split('|', 1)
      for k in sorted((k for k in TEXTS if k.startswith('todo_')), key=lambda k: int(k[5:]))]
  per = (len(rows) + 1) // 2
  step = min(150, 680 // per)
  d = ImageDraw.Draw(c, 'RGBA')

  # One size for every label, the longest fitting its box with a margin.
  size = min(fitted(label.strip(), 46, 640).size for _, label in rows)

  for i, (icon, label) in enumerate(rows):
    x, y = 120 + (i // per) * 880, 350 + (i % per) * step
    d.rounded_rectangle((x + 50, y + 8, x + 820, y + 100), 10, fill=(22, 34, 62, 225),
              outline=(70, 92, 140, 255), width=2)

    glyph = recolour(
      Image.open(f'{SECTIONS}/{icon.strip()}.png').resize((72, 62), Image.LANCZOS))
    c.alpha_composite(hexagon('base', glyph).resize((126, 108), Image.LANCZOS), (x - 8, y))
    text(c, (x + 140, y + 54), label.strip(), font(size), CREAM, 'lm')

  return c

images = {'preview': (preview(), 92), 'preview-steam': (steam_preview(), 92),
     'screenshot-1': (site_and_building(), 88),
     'screenshot-2': (dome_site(), 88),
     'screenshot-3': (four_panels(), 88), 'screenshot-4': (not_covered(), 88)}

for name, (im, quality) in images.items():
  path = f'{OUT}/{name}.jpg'
  im.convert('RGB').save(path, quality=quality)

  kb = os.path.getsize(path) // 1024
  print(f'mod/Images/{name}.jpg', im.size, kb, 'KB', '' if kb < 1000 else 'OVER 1 MB')
