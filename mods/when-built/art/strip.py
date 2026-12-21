"""The Notify When Built button of the When Built strip, on the game's own strip hexes.
Usage: python3 mods/when-built/art/strip.py           writes mod/Images/{notify,notify_on}.png
       python3 mods/when-built/art/strip.py --check   what the mod copies of the game's strip and
                                                      header images still holds, writing nothing
A strip sprite is 144x84: an idle and a hovered column, each a hex with its glyph baked in. The bell
is the one of icons.py, drawn at the strip's size with a shading of its own. The game's sprites are
read from its packs."""

import io, os, sys

import numpy as np
from PIL import Image, ImageColor
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, f'{HERE}/../../../art')

import fpk
from icons import BELL, IMAGES, prim, render

SPRITES = 'IconsRemaster/IPButtons'

# Sprites sharing the strip's see-through dark hex, their glyphs in different places.
PLAIN = ['normal_priority', 'high_priority', 'urgent_priority', 'specialization_all',
         'specialization_off', 'specialization_on', 'colonists_all', 'colonists_accept', 'tourist',
         'shuttle_transport_all', 'shuttle_transport_cargo', 'shuttle_transport_people', 'open',
         'close', 'link_drone_hub_extender', 'salvage_1']
TOGGLED, BLANK = 'turn_off', 'ip_buttons_on'  # Turn On/Off when on, and the blank green hex.

# The header images mod/Code/Header.lua borrows, and the size its frame boxes and margins suit.
HEADER = {'rollover_title_left': (128, 46), 'rollover_title_right': (316, 35),
          'rollover_background_2': (462, 254)}

# The bell on a strip column (72x84): the scale of the 48-unit box icons.py draws it in, and where
# that box's centre lands. The bell stays under the boxes of the game's strip glyphs, a solid shape
# weighing more than their open ones, its centre of mass where theirs sit: on the hex's axis, a
# little above its centre.
SCALE = 1.17
CENTRE = (36, 40.6)
# The outline's width as drawn, which samples down to that of the game's strip glyphs, and its
# colour, the one the game draws on each hex.
OUTLINE_WIDTH = 1.9
OUTLINES = {'plain': '#13212d', 'green': '#142c14'}
# The arcs of a ringing bell, close enough to it to clear the hex's rim.
ARCS = [('line', 'M8.1,8.5 Q3.4,15.5 4.9,24', 3.6), ('line', 'M39.9,8.5 Q44.6,15.5 43.1,24', 3.6)]

# The bell's shading, as the game's artists shade a rounded body (its route pins, its colonist's
# head and shoulders): each part goes from light at its top left to shade at its bottom right, a
# highlight follows the lit contour and a shadow the far one, both soft, and no line crosses the
# body. Tones are the luminance of a face colour, inside the game's range. Coordinates are the
# bell's, in the 48-unit box of icons.py.
LIGHTEST, DARKEST = 192, 130

# The tones each part runs through, from a point to another.
TONES = {
  'body': ((14, 12, 180), (34, 34, 154)),
  'clapper': ((20, 39, 172), (28, 45, 140)),
  'arcs': ((0, 8, 190), (0, 24, 150)),
}

# The lit contour: a crescent over the knob and the dome, widest on the left shoulder, then down
# the left side and along the lip's left slope. It ends on the contour, where the surface turns
# away.
HIGHLIGHT = ('M3,35.5 L9,2 L31,2 L30.45,8.63 C28.5,10 26.5,10.6 24,10.6'
             ' C19.5,10.8 16.1,15.5 16.1,22 L13.8,29.6 L9.8,34.5 Z')
# The knob's far side.
KNOB = 'M25.4,3 C26.6,4.6 26.6,6.4 25.8,7.4 L28.5,7 L29,2.5 Z'
# The far contour: down the right side from the shoulder, along the lip's right slope, then under
# the lip.
SHADOW = ('M34.55,13.05 L44,10 L44,38 L4,38 L4,34.9 L37,34.9 L32.9,29.3 L32.9,22'
          ' C32.9,19 33.4,16 34.55,13.05 Z')

# Each shape over the bell: its path, its tone and its blur.
SHAPES = [(HIGHLIGHT, LIGHTEST, .5), (KNOB, 162, .3), (SHADOW, 142, .5)]

# The game's hovered column redraws the idle glyph in place: its outline in one gold, whatever the
# hex's colour, and its face lighter by the same step on every channel. --check pins both.
HOVER_OUTLINE = (121, 105, 77)
HOVER_LIFT = 50

def sprites(names):
  """The game's strip sprites as float arrays, by name."""
  files = fpk.find([f'{SPRITES}/{name}.dds' for name in names])

  return {name: np.asarray(Image.open(io.BytesIO(files[f'{SPRITES}/{name}.dds'])).convert('RGBA'),
                           dtype=np.float32) for name in names}

def inside(sheet):
  """The inside of each column's hex, clear of its rim."""
  shape = sheet[..., 3] > 0

  return np.concatenate([ndimage.binary_erosion(half, iterations=5)
                         for half in (shape[:, :72], shape[:, 72:])], axis=1)

def plain_hex(game):
  """The strip's blank hex, both columns: the rim from the sprite that covers each pixel least, a
  glyph and its outline being opaque, and the flat see-through fill inside."""
  stack = np.stack([game[name] for name in PLAIN])
  least = stack[..., 3].argmin(axis=0)
  sheet = np.take_along_axis(stack, least[None, ..., None], axis=0)[0]

  values, counts = np.unique(sheet[inside(sheet)], axis=0, return_counts=True)
  sheet[inside(sheet)] = values[counts.argmax()]

  return sheet

def green_hex(game):
  """The toggled-on hex, both columns: Turn On/Off's rim, and inside it the game's blank green hex
  at the opacity that button draws its own."""
  sheet = game[TOGGLED]
  blank = np.tile(game[BLANK], (1, 2, 1))
  blank[..., 3] *= sheet[6, 36, 3] / 255

  return np.where(inside(sheet)[..., None], blank, sheet)

def tone(lum):
  """The face colour of a luminance, held inside the game's range: its cream, the same step apart
  on every channel."""
  lum = min(max(lum, DARKEST), LIGHTEST)

  return '#%02x%02x%02x' % tuple(round(lum + c) for c in (24, 5, -28))

def drawing(ringing, outline):
  """The bell as SVG: its outline, its parts in their tones, then the shading shapes, kept inside
  the bell."""
  knob, clapper, body = BELL['prims']
  extra = 2 * OUTLINE_WIDTH / SCALE

  def gradient(name):
    (x1, y1, a), (x2, y2, b) = TONES[name]

    return (f'<linearGradient id="{name}" gradientUnits="userSpaceOnUse" x1="{x1}" y1="{y1}"'
            f' x2="{x2}" y2="{y2}"><stop offset="0" stop-color="{tone(a)}"/>'
            f'<stop offset="1" stop-color="{tone(b)}"/></linearGradient>')

  def shape(index, d, lum, blur):
    return (f'<filter id="blur{index}" x="-1" y="-1" width="3" height="3">'
            f'<feGaussianBlur stdDeviation="{blur}"/></filter>'
            f'<path d="{d}" fill="{tone(lum)}" filter="url(#blur{index})"/>')

  parts = [(arc, 'url(#arcs)') for arc in (ARCS if ringing else [])]
  parts += [(knob, 'url(#body)'), (clapper, 'url(#clapper)'), (body, 'url(#body)')]
  x, y = (centre - 24 * SCALE for centre in CENTRE)

  return (f'<svg xmlns="http://www.w3.org/2000/svg" width="72" height="84" viewBox="0 0 72 84">'
          f'<defs>{"".join(gradient(name) for name in TONES)}'
          f'<clipPath id="face">{prim(knob, "#fff", 0)}{prim(body, "#fff", 0)}</clipPath></defs>'
          f'<g transform="translate({x:.3f},{y:.3f}) scale({SCALE})">'
          f'{"".join(prim(part, outline, extra) for part, _ in parts)}'
          f'{"".join(prim(part, paint, 0) for part, paint in parts)}'
          f'<g clip-path="url(#face)">'
          f'{"".join(shape(i, *s) for i, s in enumerate(SHAPES))}</g></g></svg>')

def hovered(im, outline):
  """The glyph as the game's hovered column draws its own. A pixel is its face over its outline: the
  share of face in it, read against the nearest pixel of pure face, takes the lift, and the rest
  goes from the idle outline's colour to the hovered one's."""
  a = np.asarray(im, dtype=np.float32).copy()
  rgb = a[..., :3]
  dark = np.array(ImageColor.getrgb(outline), dtype=np.float32)

  face = (a[..., 3] > 250) & (rgb.mean(axis=2) > dark.mean() + 60)
  pure = ndimage.binary_erosion(face)
  _, (y, x) = ndimage.distance_transform_edt(~pure, return_indices=True)
  span = rgb[y, x] - dark
  share = ((rgb - dark) * span).sum(axis=2) / np.maximum((span * span).sum(axis=2), 1)
  share = np.where(pure, 1, np.clip(share, 0, 1))[..., None]

  a[..., :3] = np.clip(rgb + HOVER_LIFT * share
                       + (np.array(HOVER_OUTLINE) - dark) * (1 - share), 0, 255)

  return Image.fromarray(a.astype(np.uint8), 'RGBA')

def button(back, ringing, outline):
  sheet = Image.fromarray(back.astype(np.uint8), 'RGBA')
  idle = render(drawing(ringing, outline), 72)

  for column, im in enumerate((idle, hovered(idle, outline))):
    sheet.alpha_composite(im.reduce(8), (72 * column, 0))

  return sheet

def build():
  game = sprites([*PLAIN, TOGGLED, BLANK])

  button(plain_hex(game), False, OUTLINES['plain']).save(f'{IMAGES}/notify.png')
  button(green_hex(game), True, OUTLINES['green']).save(f'{IMAGES}/notify_on.png')
  print('notify.png, notify_on.png in mod/Images')

class Unread(Exception):
  """A sprite of the game this script no longer reads: which, and what to do."""

def measure(name, sheet, back='plain'):
  """What hovering does to a sprite's glyph: its hovered outline's colour, and its face's lift."""
  idle, hover = sheet[:, :72], sheet[:, 72:]
  opaque = (idle[..., 3] > 250) & (hover[..., 3] > 250) & inside(sheet)[:, :72]
  dark = np.array(ImageColor.getrgb(OUTLINES[back]), dtype=np.float32)

  outline = opaque & (np.abs(idle[..., :3] - dark).max(axis=2) < 8)
  face = ndimage.binary_erosion(opaque & (idle[..., :3].mean(axis=2) > dark.mean() + 60))
  # A face near white has no room for the whole lift.
  face &= idle[..., :3].max(axis=2) < 255 - HOVER_LIFT

  for part, mask in (('outline', outline), ('face', face)):
    if not mask.any():
      raise Unread(f"the {part} of the strip's {name} is no longer found, by the colour of its "
                   f"idle outline: look at the sprite and set OUTLINES['{back}'], art/strip.py, "
                   'and run it')

  return (np.median(hover[outline][:, :3], axis=0),
          np.median((hover - idle)[face][:, :3]))

def restyled(game):
  """The Notify images whose hex is not the one the game draws now, read where no bell reaches: the
  rim and the edge of the fill."""
  names = []

  for name, back in (('notify', plain_hex(game)), ('notify_on', green_hex(game))):
    back = back.astype(np.uint8)
    bare = (back[..., 3] > 0) & ~ndimage.binary_erosion(inside(back), iterations=2)
    ours = np.asarray(Image.open(f'{IMAGES}/{name}.png').convert('RGBA'))

    if not np.array_equal(ours[bare], back[bare]):
      names.append(name)

  return names

def check():
  """The lines saying what the game changed and what to do, empty when nothing."""
  lines = []

  try:
    game = sprites([*PLAIN, TOGGLED, BLANK])

    for name, sheet in game.items():
      if sheet.shape[:2] != (84, 72 if name == BLANK else 144):
        raise Unread(f"the strip's {name} is now {sheet.shape[1]}x{sheet.shape[0]}: redo the "
                     "Notify images at the game's size, art/strip.py")

    for name in restyled(game):
      lines.append(f"the hex of the game's strip buttons is no longer {name}.png's: run "
                   'art/strip.py and compare the Notify button with the ones beside it')

    measures = [measure(name, game[name]) for name in PLAIN]
    measures.append(measure(TOGGLED, game[TOGGLED], 'green'))
    outline = np.median([outline for outline, _ in measures], axis=0)
    lift = np.median([lift for _, lift in measures])

    if np.abs(outline - HOVER_OUTLINE).max() > 4:
      lines.append(f"a hovered strip button's outline is now {tuple(int(c) for c in outline)}, not "
                   f'{HOVER_OUTLINE}: set HOVER_OUTLINE, art/strip.py, and run it')
    if abs(lift - HOVER_LIFT) > 4:
      lines.append(f"a hovered strip button's face is now {lift:.0f} lighter, not {HOVER_LIFT}: "
                   'set HOVER_LIFT, art/strip.py, and run it')
  except Unread as error:
    lines.append(str(error))
  except FileNotFoundError as error:
    lines.append(f"the strip's sprites are {error}: check PLAIN, art/strip.py, and the button "
                 'icons the mod names, mod/Code/Header.lua')

  for name, size in HEADER.items():
    file = f'CommonRemaster/{name}.dds'

    try:
      now = Image.open(io.BytesIO(fpk.find([file])[file])).size
    except FileNotFoundError:
      now = None

    if now != size:
      state = f'now {now}, not {size}' if now else 'gone'
      lines.append(f"the main header's image {name} is {state}: "
                   "compare the When Built bar with a building's header, fix DrawBar, "
                   'mod/Code/Header.lua, then HEADER, art/strip.py')

  return lines

if __name__ == '__main__':
  if '--check' in sys.argv[1:]:
    problems = check()
    print('FAIL strip images\n' + '\n'.join(problems) if problems else
          "PASS strip images: the game's hexes, hovered buttons and header images")
    sys.exit(1 if problems else 0)

  build()
