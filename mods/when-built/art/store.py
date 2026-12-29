"""The store images.
Usage: python3 mods/when-built/art/store.py [folder] (after art/unpack.sh, icons.py and cut.py)
Writes preview.jpg and screenshot-1..4.jpg, all 1920x1080, and the square preview-steam.jpg, each
under the 1 MB the Steam upload allows, into the folder given, by default the mod's mod/Images/.
Importing it writes nothing: each image is a function that returns it.
Texts come from texts.txt."""

import os
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
WORK, OUT = f'{HERE}/work', os.path.normpath(f'{HERE}/../mod/Images')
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

def snapped(name, height=1080):
  """A panel cut over the whole height of its frame, to place against its right edge. The game draws
    a soft shadow around the panel, blends its edges and lets the building's icon rise above the
    header: the cut is trimmed to where the header is solid, so no margin shows along the frame, nor
    the status the game raises over the header of a building that cannot work."""
  p = cut(name)
  alpha = np.asarray(p.split()[3])
  right = np.where((alpha > 150).mean(axis=0) > .9)[0].max()
  # The header reaches the panel's right edge; the foot, narrower, ends the solid rows.
  top = np.where(alpha[:, right] > 128)[0].min() + 1
  bottom = np.where((alpha > 150).any(axis=1))[0].max()
  p = p.crop((0, top, right + 1, bottom + 1))

  return p.resize((round(p.width * height / p.height), height), Image.LANCZOS)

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

# A section hex of the game (ip_sections_<back>.png): its edge colour, and the colours of its
# face from the top left to the bottom right.
HEXES = {
  'on': ((77, 166, 96), ((0, (44, 160, 90)), (.27, (35, 131, 75)), (.5, (32, 100, 60)),
              (.74, (27, 74, 46)), (1, (24, 52, 36)))),
  'base': ((86, 86, 80), ((0, (19, 31, 45)), (1, (19, 31, 45)))),
}

def hexagon(back, glyph, width):
  """A glyph on a section hex `width` wide. The hex is drawn here after the game's, which is 72
    pixels wide and blurs when enlarged."""
  k = 4
  w, h = width * k, round(width * 62 / 72) * k
  edge, stops = HEXES[back]

  def mask(bx, by):
    m = Image.new('L', (w, h), 0)
    ImageDraw.Draw(m).polygon(
      [((.5 + (x - .5) * (1 - 2 * bx)) * w, (.5 + (y - .5) * (1 - 2 * by)) * h)
       for x, y in ((0, .5), (.25, 0), (.75, 0), (1, .5), (.75, 1), (.25, 1))], fill=255)

    return m

  t = np.linspace(0, .45, w)[None, :] + np.linspace(0, .55, h)[:, None]
  face = np.dstack([np.interp(t, [o for o, _ in stops], [c[i] for _, c in stops])
            for i in range(3)]).astype(np.uint8)

  im = Image.new('RGBA', (w, h), (0, 0, 0, 0))
  im.paste(edge + (255,), (0, 0), mask(0, 0))
  im.paste(Image.fromarray(face, 'RGB'), (0, 0), mask(2.3 / 72, 2 / 62))
  im = im.resize((w // k, h // k), Image.LANCZOS)
  im.alpha_composite(glyph.resize(im.size, Image.LANCZOS))

  return im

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

  p = snapped('panel-site')
  place(c, p, (1920 - p.width, 0))

  c.alpha_composite(hexagon('on', cut('badge'), 230), (70, 70))
  title = fitted(TEXTS['title'], 236, max_w=1920 - p.width - 40 - (70 + 230 + 34))
  text(c, (70 + 230 + 34, 70 + 4 - title.size // 14), TEXTS['title'], title, TITLE_BLUE)

  # Each text as large as its widest line fits left of the panel, at most at the size given.
  room = 1920 - p.width - 40 - 76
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
    wide: a large title and tagline, and the When Built header, its strip, and the first two rows
    under them at over twice their size in game. dev/release.lua uploads it to Steam in place of the
    16:9 preview."""
  c = background('dome-night-2', (1080, 1080), .3)
  shade(c, (0, 0, 1080, 1080), 225, 60, horizontal=False)

  c.alpha_composite(hexagon('on', cut('badge'), 190), (60, 56))
  title = fitted(TEXTS['title'], 200, max_w=1080 - 60 - 190 - 30 - 50)
  text(c, (60 + 190 + 30, 56 + 2 - title.size // 14), TEXTS['title'], title, TITLE_BLUE)

  lines = TEXTS['tagline'].split(' / ')
  size = min(fitted(l, 84, max_w=950).size for l in lines)
  for i, l in enumerate(lines):
    text(c, (66, 300 + i * round(size * 1.15)), l, font(size))

  # The cut's rows from the When Built header's icon to the second row under its strip, in the cut's
  # own pixels. The icon rises above the header's bar: right of the icon, what shows there belongs
  # to the section above, and goes.
  p = cut('panel-UpgradedFarm')
  p = p.crop((0, 409, p.width, 811))
  p.paste((0, 0, 0, 0), (114, 0, p.width, 4))
  p = p.crop(p.getbbox())
  p = p.resize((960, round(p.height * 960 / p.width)), Image.LANCZOS)
  place(c, p, (60, 1080 - 56 - p.height))

  return c

def site_and_building():
  """Screenshot 1. Each half: the panel over the scene's whole height, against its right edge, and
    the scene scaled so the building fills the room left of the panel."""
  c = Image.new('RGBA', (1920, 1080), (10, 16, 32, 255))
  hw, hh, k = 930, 878, .93

  for i, (name, label) in enumerate((('site', TEXTS['label_site']),
                    ('built', TEXTS['label_built']))):
    x = 20 + i * 950
    p = snapped('panel-' + name, hh)
    free = hw - p.width
    x0, y0 = BUILDING[0] - free / 2 / k, BUILDING[1] - hh / 2 / k
    c.alpha_composite(scene(name, (x0, y0, x0 + hw / k, y0 + hh / k), (hw, hh)), (x, 66))

    if name == 'built':
      place(c, ui(cut('notification'), 1.1), (982, 82), shadow=90, dim=1)
    place(c, p, (x + free, 66))
    text(c, (x + 465, 8), label, font(46), TITLE_BLUE, 'ma')

  d = ImageDraw.Draw(c)
  d.polygon((950, 14, 984, 36, 950, 58), fill=TITLE_BLUE)
  d.rectangle((926, 29, 952, 43), fill=TITLE_BLUE)
  text(c, (960, 972), TEXTS['caption_1'], fitted(TEXTS['caption_1'], 54), anchor='ma')

  return c

def dome_site():
  """Screenshot 2. The panel over the frame's whole height, against its right edge; the caption
    under the dome."""
  c = scene('dome', (0, 0, 1920, 1080), (1920, 1080))
  p = snapped('panel-DomeBasic')
  left = 1920 - p.width

  shade(c, (0, 910, 1920, 1080), 0, 235, horizontal=False)
  place(c, p, (left, 0))
  text(c, (left // 2, 984), TEXTS['caption_2'], fitted(TEXTS['caption_2'], 60, left - 80),
     anchor='ma')

  return c

def four_panels():
  """Screenshot 3."""
  c = background('dome-night-1', (1920, 1080))
  shade(c, (0, 0, 1920, 1080), 120, 120)

  # All four at one size, as large as the tallest fits between y 70 and the caption's shade.
  names = ('MartianUniversity', 'HydroponicFarm', 'SmartApartmentsCCP1', 'FreightStation')
  tallest = max(ui(cut('panel-' + n)).height for n in names)
  scale = min(1.08, (910 - 70 - 12) / tallest)
  panels = [ui(cut('panel-' + n), scale) for n in names]
  gap = (1920 - sum(p.width for p in panels)) // 5
  x = gap
  for p in panels:
    place(c, p, (x, 70))
    x += p.width + gap

  shade(c, (0, 910, 1920, 1080), 0, 235, horizontal=False)
  text(c, (960, 984), TEXTS['caption_3'], fitted(TEXTS['caption_3'], 60), anchor='ma')

  return c

def rows(prefix):
  """The `<prefix>N = a | b...` lines of texts.txt, in the order of N."""
  keys = sorted((k for k in TEXTS if k.startswith(prefix)), key=lambda k: int(k[len(prefix):]))

  return [[part.strip() for part in TEXTS[k].split('|')] for k in keys]

def wrapped(s, f, max_w):
  """s in lines no wider than max_w."""
  lines = ['']
  for word in s.split():
    longer = (lines[-1] + ' ' + word).strip()
    if f.getlength(longer) > max_w and lines[-1]:
      lines.append(word)
    else:
      lines[-1] = longer

  return lines

def balanced(s, f, max_w):
  """s in as few lines as max_w allows, then as even as those lines can be, so that none ends on
    one word under a full line."""
  count = len(wrapped(s, f, max_w))
  while max_w > 40 and len(wrapped(s, f, max_w - 10)) == count:
    max_w -= 10

  return wrapped(s, f, max_w)

def column(canvas, xy, lines, f, fill):
  """Lines from xy down. Returns the y under the last."""
  x, y = xy
  for line in lines:
    text(canvas, (x, y), line, f, fill)
    y += round(f.size * 1.2)

  return y

def section_icon(name):
  """A section icon of the game for hexagon(), in the row glyphs' style. The game draws these off
    centre, and a few larger than the others: each is centred here, and one too large is reduced
    to the room the others take."""
  icon = recolour(Image.open(f'{SECTIONS}/{name}.png'))
  # Nearly transparent pixels reach the corner of these files: only what shows is measured.
  icon = icon.crop(icon.getchannel('A').point(lambda v: 255 if v > 32 else 0).getbbox())
  k = max(1, icon.width / 62, icon.height / 50)

  canvas = Image.new('RGBA', (round(72 * k), round(62 * k)), (0, 0, 0, 0))
  canvas.alpha_composite(icon, ((canvas.width - icon.width) // 2,
                  (canvas.height - icon.height) // 2))

  return canvas

def included_and_safe():
  """Screenshot 4. The also_N rows of texts.txt in two columns, each `glyph | title | detail` beside
    its glyph, one of icons.py's work/cuts/glyph-*.png. Under them a panel of two lines: the safe_N
    rows, each `game icon | title`, and the call for reports."""
  c = background('dome-night-2', (1920, 1080), .3).filter(ImageFilter.GaussianBlur(6))
  shade(c, (0, 0, 1920, 1080), 170, 170)
  d = ImageDraw.Draw(c, 'RGBA')
  left, right, edge = 70, 1850, (70, 92, 140, 255)

  text(c, (left, 36), TEXTS['title_also'], font(96), TITLE_BLUE)

  also = rows('also_')
  top, bottom, w = 172, 796, (right - left - 40) // 2
  h = (bottom - top) // ((len(also) + 1) // 2)
  gap = 30
  hexw = min(186, round((h - 48) * 72 / 62))
  hexh = round(hexw * 62 / 72)
  room = w - hexw - gap

  def laid(size):
    """Every row's title and detail lines at a title size, with the height they take."""
    f, small = font(size), font(round(size * .72))
    texts = [(balanced(title, f, room), balanced(detail, small, room))
         for _, title, detail in also]

    return [(t, s, len(t) * round(f.size * 1.2) + 10 + len(s) * round(small.size * 1.2))
            for t, s in texts]

  # One text size for every row: the largest at which the fullest one holds its text.
  size = 56
  while max(height for _, _, height in laid(size)) > h - 28:
    size -= 2

  for i, ((glyph, _, _), (title, detail, height)) in enumerate(zip(also, laid(size))):
    x, y = (left, right - w)[i % 2], top + i // 2 * h
    c.alpha_composite(hexagon('on', cut('glyph-' + glyph), hexw), (x, y + (h - hexh) // 2))

    x += hexw + gap
    under = column(c, (x, y + (h - height) // 2), title, font(size), CREAM)
    column(c, (x, under + 10), detail, font(round(size * .72)), SOFT)

  # The panel's two lines, on either side of a rule: their titles, then what each says, both
  # starting past the wider title.
  top, bottom = 828, 1044
  rule = (top + bottom) // 2
  upper, lower = (top + rule) // 2, (rule + bottom) // 2
  heads = font(56)
  start = left + 100 + round(max(heads.getlength(TEXTS[k]) for k in ('title_safe', 'title_report')))
  end = right - 40

  d.rounded_rectangle((left, top, right, bottom), 14, fill=(8, 14, 30, 200), outline=edge, width=2)
  d.line((left + 40, rule, end, rule), fill=edge, width=2)
  text(c, (left + 40, upper), TEXTS['title_safe'], heads, TITLE_BLUE, 'lm')
  text(c, (left + 40, lower), TEXTS['title_report'], heads, TITLE_BLUE, 'lm')

  # The safe rows spread evenly over their line, at the largest size that keeps them apart.
  safe = rows('safe_')
  iconw = 80

  def spare(size):
    """The room left between two rows at a text size."""
    used = sum(iconw + 14 + font(size).getlength(title) for _, title in safe)

    return (end - start - used) / max(len(safe) - 1, 1)

  size = 38
  while spare(size) < 24:
    size -= 2

  x = start
  for icon, title in safe:
    c.alpha_composite(hexagon('base', section_icon(icon), iconw),
              (x, upper - round(iconw * 62 / 72) // 2))
    text(c, (x + iconw + 14, upper), title, font(size), CREAM, 'lm')
    x += iconw + 14 + round(font(size).getlength(title) + spare(size))

  text(c, (start, lower), TEXTS['report'], fitted(TEXTS['report'], 38, end - start), SOFT, 'lm')

  return c

IMAGES = {
  'preview': (preview, 92),
  'preview-steam': (steam_preview, 92),
  'screenshot-1': (site_and_building, 88),
  'screenshot-2': (dome_site, 88),
  'screenshot-3': (four_panels, 88),
  'screenshot-4': (included_and_safe, 88),
}

def save(im, path, quality):
  im.convert('RGB').save(path, quality=quality)

  kb = os.path.getsize(path) // 1024
  print(path, im.size, kb, 'KB', '' if kb < 1000 else 'OVER 1 MB')

def main(out=OUT):
  os.makedirs(out, exist_ok=True)

  for name, (draw, quality) in IMAGES.items():
    save(draw(), f'{out}/{name}.jpg', quality)

if __name__ == '__main__':
  main(*sys.argv[1:2])
