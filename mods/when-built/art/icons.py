"""The mod's own icons, drawn as SVG and rendered through inkscape.
Usage: python3 mods/when-built/art/icons.py
Writes mod/Images/{when_built,notification,notification_project,notification_upgrade,
notification_started,notification_stuck,upgrade_bell,upgrade_bell_on}.png and, 8x for the store
images, work/cuts/badge.png (the preview's logo glyph) and work/cuts/glyph-*.png (screenshot 4's).
strip.py draws the strip's bell and stamp from the shapes here."""

import os, subprocess, tempfile
import numpy as np
from PIL import Image, ImageColor
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
IMAGES = os.path.join(HERE, '..', 'mod', 'Images')

# A style copies one family of the game's glyphs: canvas, glyph scale and centre, outline colour,
# width (canvas px) and opacity, gradient stops and vector (glyph units), bevel.
#   gold: notification glyphs (84x72, drawn by the game over a circle): facets rising to a ridge,
#     opaque dark outline. The centre balances the crane-check in that circle.
#   steel: section header glyphs (72x62): flat, soft diagonal gradient, thin translucent halo.
#   cream: row glyphs (72x62): chiselled bevel, opaque dark outline.
STYLES = {
  'gold': dict(size=(84, 72), scale=50 / 48, centre=(42.5, 32.5), out='#502218', ow=3.2,
         stops=[(0, '#fff'), (1, '#fff')],
         chisel=[(-1, '#b05c20'), (-.6, '#cd7828'), (-.15, '#e9a339'), (.2, '#fcc446'),
             (.55, '#fff056'), (1, '#ffff68')]),
  'steel': dict(size=(72, 62), scale=44 / 48, centre=(36, 31), out='#0d1626', ow=1.0, halo=.6,
         stops=[(0, '#c4d0e4'), (1, '#8896ac')], grad=(10, 6, 38, 44)),
  'cream': dict(size=(72, 62), scale=44 / 48, centre=(36, 31), out='#17232f', ow=1.35,
         stops=[(0, '#c9b695'), (1, '#ac9a7b')], bright=[(0, '#d6c4a2'), (1, '#b8a585')],
         emboss=dict(width=1.6, hi=.22, lo=.28)),
}

# A motif is a list of layers drawn in a 48x48 box; each layer gets its own outline. Primitives:
# ('line', path, width), ('circle', cx, cy, r), ('path', d). paint='b' uses the style's brighter
# gradient (a check drawn over its glyph).
BELL = dict(prims=[('circle', 24, 6, 3), ('path', 'M18.5,39 A5.5,5.5 0 0 0 29.5,39 Z'),
          ('path', 'M24,7 C15.5,7 11.5,13.5 11.5,22 L11.5,29 L6,36.5 L42,36.5 L36.5,29 L36.5,22 C36.5,13.5 32.5,7 24,7 Z')])

# A rubber stamp: its handle, its block, and the line it leaves.
STAMP = dict(prims=[('circle', 24, 10, 7.5), ('path', 'M20.5,14 H27.5 L30,26 H18 Z'),
           ('path', 'M11,25 H37 A3,3 0 0 1 40,28 V35 H8 V28 A3,3 0 0 1 11,25 Z'),
           ('path', 'M6,40.5 H42 V45 H6 Z')])

# A crane reduced to mast, jib, foot and counterweight.
CRANE = dict(prims=[('line', 'M3,44 H18', 5.5), ('line', 'M10.5,44 V11', 5.5),
           ('line', 'M8,11 H44', 5.5), ('path', 'M2,8 H9 V20 H2 Z')])

# The rising steps of the build menu's Landscaping icon, their left sides on one slope.
def steps(*tops):
  """tops: each step's height in the box, from the left."""
  sides = [(1, 9.5), (12.5, 21.5), (24.5, 47)]  # Along the ground.
  lean = .37

  def step(left, right, top):
    shift = (44 - top) * lean
    far = right if right == 47 else right + shift
    return ('path', f'M{left},44 L{left + shift:.1f},{top} H{far:.1f} L{right},44 Z')

  return [dict(prims=[step(*side, top)]) for side, top in zip(sides, tops)]

MOTIFS = {
  'sliders': [dict(prims=[('line', 'M6,10 H42', 6.5), ('line', 'M6,24 H42', 6.5),
              ('line', 'M6,38 H42', 6.5)]),
        dict(prims=[('circle', 16, 10, 7), ('circle', 33, 24, 7), ('circle', 21, 38, 7)])],
  'bell-ringing': [dict(prims=[('line', 'M5.6,8 Q.4,15.5 2,24.5', 3.6),
                 ('line', 'M42.4,8 Q47.6,15.5 46,24.5', 3.6)]), BELL],
  'bell': [BELL],
  'stamp': [STAMP],
  # The check hangs where the crane's load would.
  'crane-check': [CRANE,
          dict(prims=[('line', 'M24,30 L30,37 L43,21', 7)], paint='b')],
  'crane-warning': [CRANE, dict(prims=[('path', 'M29.5,17 H38.5 L36.5,33 H31.5 Z'),
                                       ('circle', 34, 40.5, 4.2)], paint='b')],
  # The check nests on the low steps, its outline on theirs.
  'steps-check': steps(29, 20, 8) + [dict(prims=[('line', 'M4,14.5 L11,21.5 L25,5.5', 7)],
                                          paint='b')],
  # The two chevrons of the game's upgrade glyphs, the check beside them.
  'upgrade-check': [dict(prims=[('path', 'M17,5 L32,20 V29 L17,14 L2,29 V20 Z'),
                  ('path', 'M17,20 L32,35 V44 L17,29 L2,44 V35 Z')]),
           dict(prims=[('line', 'M24,34 L31,41 L45,24', 7)], paint='b')],
  # The same chevrons centred, the sign of a start under their point.
  'upgrade-start': [dict(prims=[('path', 'M24,2 L41,15 V22.5 L24,9.5 L7,22.5 V15 Z'),
                  ('path', 'M24,13.5 L41,26.5 V34 L24,21 L7,34 V26.5 Z')]),
           dict(prims=[('path', 'M17.5,29.5 L33.5,38 L17.5,46.5 Z')], paint='b')],
  # Two sheets, as the game's Copy button.
  'copy': [dict(prims=[('path', 'M21,13 H37 A4,4 0 0 1 41,17 V39 A4,4 0 0 1 37,43 H21 A4,4 0 0 1 17,39 V17 A4,4 0 0 1 21,13 Z')]),
       dict(prims=[('path', 'M11,5 H27 A4,4 0 0 1 31,9 V31 A4,4 0 0 1 27,35 H11 A4,4 0 0 1 7,31 V9 A4,4 0 0 1 11,5 Z')],
          paint='b')],
  # The shelves and tray of the game's storage glyph.
  'depot': [dict(prims=[('path', 'M12,4.5 H36 V10.5 H12 Z'), ('path', 'M12,14.5 H36 V20.5 H12 Z'),
              ('path', 'M12,24.5 H36 V30.5 H12 Z'), ('path', 'M5,35.5 H43 L39,44 H9 Z')])],
}

# The When Built header's icon over a section's: the size mod/Code/Header.lua draws it at.
HEADER_SCALE = 1.275

OUTPUTS = {  # File: motif, style, scale of the rendering.
  f'{IMAGES}/when_built.png': ('sliders', 'steel', HEADER_SCALE),
  f'{IMAGES}/notification.png': ('crane-check', 'gold', 1),
  f'{IMAGES}/notification_project.png': ('steps-check', 'gold', 1),
  f'{IMAGES}/notification_upgrade.png': ('upgrade-check', 'gold', 1),
  f'{IMAGES}/notification_started.png': ('upgrade-start', 'gold', 1),
  f'{IMAGES}/notification_stuck.png': ('crane-warning', 'gold', 1),
  f'{IMAGES}/upgrade_bell.png': ('bell', 'cream', 1),
  f'{IMAGES}/upgrade_bell_on.png': ('bell-ringing', 'cream', 1),
  f'{HERE}/work/cuts/badge.png': ('crane-check', 'cream', 8),
  f'{HERE}/work/cuts/glyph-notify.png': ('bell-ringing', 'cream', 8),
  f'{HERE}/work/cuts/glyph-stuck.png': ('crane-warning', 'cream', 8),
  f'{HERE}/work/cuts/glyph-upgrade.png': ('upgrade-start', 'cream', 8),
  f'{HERE}/work/cuts/glyph-stamp.png': ('stamp', 'cream', 8),
  f'{HERE}/work/cuts/glyph-copy.png': ('copy', 'cream', 8),
  f'{HERE}/work/cuts/glyph-depot.png': ('depot', 'cream', 8),
}

def prim(p, paint, extra):
  """extra: added stroke width (outline pass), 0 for the fill pass."""
  join = 'stroke-linejoin="round" stroke-linecap="round"'
  stroke = paint if extra else 'none'

  if p[0] == 'path':
    return f'<path d="{p[1]}" fill="{paint}" stroke="{stroke}" stroke-width="{extra}" {join}/>'
  if p[0] == 'circle':
    return f'<circle cx="{p[1]}" cy="{p[2]}" r="{p[3]}" fill="{paint}" stroke="{stroke}" stroke-width="{extra}"/>'
  return f'<path d="{p[1]}" fill="none" stroke="{paint}" stroke-width="{p[2] + extra}" {join}/>'

def svg(motif, style):
  s = STYLES[style]
  w, h = s['size']
  k = s['scale']

  def gradient(name, stops):
    x1, y1, x2, y2 = s.get('grad', (0, 5, 0, 45))
    inner =''.join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in stops)
    return f'<linearGradient id="{name}" gradientUnits="userSpaceOnUse" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}">{inner}</linearGradient>'

  body = []
  for layer in MOTIFS[motif]:
    body.append(f'<g transform="{layer.get("transform", "")}"><g opacity="{s.get("halo", 1)}">'
          + ''.join(prim(p, s['out'], 2 * s['ow'] / k) for p in layer['prims']) + '</g>'
          + ''.join(prim(p, f'url(#{layer.get("paint", "g")})', 0)
               for p in layer['prims']) + '</g>')

  return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}"><defs>'
      f'{gradient("g", s["stops"])}{gradient("b", s.get("bright", s["stops"]))}</defs>'
      f'<g transform="translate({s["centre"][0] - 24 * k:.3f},{s["centre"][1] - 24 * k:.3f}) scale({k:.4f})">'
      f'{"".join(body)}</g></svg>')

def emboss(im, width, hi, lo):
  """A flat face inside a bevel `width` px wide (final px; im is 8x), lit from the top left. The
    face is every opaque pixel lighter than the outline, so shapes an outline separates each get
    their own bevel."""
  a = np.asarray(im, dtype=np.float32)
  face = (a[..., 3] > 200) & (a[..., :3].mean(axis=2) > 95)

  h = np.clip(ndimage.distance_transform_edt(face) / (width * 8), 0, 1)
  gy, gx = np.gradient(h)
  lit = ndimage.gaussian_filter(np.clip((gx * .45 + gy * .89) * width * 8, -1, 1), 1.5)
  gain = 1 + np.where(lit > 0, lit * hi, lit * lo)

  a[..., :3] = np.where(face[..., None], np.clip(a[..., :3] * gain[..., None], 0, 255),
             a[..., :3])
  return Image.fromarray(a.astype(np.uint8), 'RGBA')

def chisel(im, out, tones):
  """Facets rising from every edge of a face (white, in an `out` outline; im is 8x) to a ridge along
    its middle, lit from the top left and darker toward the bottom. `tones` colours them, from shade
    (-1) to light (1)."""
  a = np.asarray(im, dtype=np.float32)
  blue = ImageColor.getrgb(out)[2]
  cover = np.clip((a[..., 2] - blue) / (255 - blue), 0, 1)[..., None]

  h = ndimage.gaussian_filter(ndimage.distance_transform_edt(cover[..., 0] > .5), 3)
  gy, gx = np.gradient(h)
  fall = np.linspace(1, -1, a.shape[0])[:, None]
  tone = np.clip((gx * .45 + gy * .89) * .8 + fall * .35 + .05, -1, 1)

  levels = [t for t, _ in tones]
  colours = np.array([ImageColor.getrgb(c) for _, c in tones])
  facets = np.dstack([np.interp(tone, levels, colours[:, i]) for i in range(3)])

  a[..., :3] = a[..., :3] * (1 - cover) + facets * cover
  return Image.fromarray(a.astype(np.uint8), 'RGBA')

def render(drawing, width):
  """An SVG's text as an image, 8x its width."""
  with tempfile.TemporaryDirectory() as tmp:
    with open(f'{tmp}/icon.svg', 'w') as f:
      f.write(drawing)
    subprocess.run(['inkscape', '--export-type=png', f'--export-width={width * 8}',
                    f'{tmp}/icon.svg'], check=True, capture_output=True)

    return Image.open(f'{tmp}/icon.png').convert('RGBA')

if __name__ == '__main__':
  os.makedirs(f'{HERE}/work/cuts', exist_ok=True)

  for out, (motif, style, scale) in OUTPUTS.items():
    s = STYLES[style]
    im = render(svg(motif, style), s['size'][0])

    if 'emboss' in s:
      im = emboss(im, **s['emboss'])
    if 'chisel' in s:
      im = chisel(im, s['out'], s['chisel'])
    if scale != 8:
      im = im.resize([round(side * scale) for side in s['size']], Image.LANCZOS)

    im.save(out)
    print(os.path.relpath(out, os.path.join(HERE, '..')))
