"""Train Lights' lit entities, built from the game's own train files into the payload. Usage, from
the repo's root (`mise build train-lights`, `mise check:payload train-lights`):
  python3 mods/train-lights/art/payload.py          builds them, unless the built ones are current
  python3 mods/train-lights/art/payload.py --check  exits 1 with one line unless they are current

Each lit entity is the game's train mesh and material, its colorization kept, with the base colour
and self-illumination (SI) textures replaced: the glass painted warm and self-lit, the locomotive's
cab showing console screens, its lamp lenses lit after the lamps' state. A lens's lit colour is its
base colour: the head states share one, white-lensed, and differ in SI alone; the rear state has its
own, red-lensed with a dark cab; by day the locomotive wears the game's base colour.

The build goes to art/work/ first and replaces the payload's generated folders in one move. The
stamp, art/work/payload.json, is written last: it holds a digest of the inputs (these scripts and
the game files they read) and of every file built, and a payload not matching it is not current."""

import hashlib, json, os, shutil, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, '..', '..', '..'))
sys.path[:0] = [os.path.join(ROOT, 'art'), HERE]

import numpy as np
from scipy import ndimage

import dds, fpk, hgrm

ID = 'TrainLights'
PAYLOAD = os.path.normpath(os.path.join(HERE, '..', 'mod'))
WORK = os.path.join(HERE, 'work')
STAMP = os.path.join(WORK, 'payload.json')
GENERATED = ('Entities', 'Materials', 'Textures', 'Fallbacks', 'SourceData')
SCRIPTS = [__file__, hgrm.__file__, fpk.__file__, dds.__file__]
SHOWN = os.path.relpath(PAYLOAD, ROOT)

# Each unit: the game's material, and the lit variants it comes in. The locomotive's: at the head
# all lit, with the roof lens dark, or the roof lens dark and the low lenses dimmed; at the rear;
# and by day, every lens dark.
UNITS = {
  'TrainEngine': ('Train_01', ('Head', 'HeadLow', 'HeadDim', 'Tail', 'Day')),
  'TrainCarPassenger': ('Train_CarPassenger', ('Lit',)),
}

WARM = np.array([255, 182, 92], dtype=np.float32)
GLOW = 132  # The glass's SI at full level.
SPILL = 28  # The SI on the frame right around the glass.
LENS = np.array([255, 250, 238], dtype=np.float32)
TAIL = np.array([255, 22, 10], dtype=np.float32)
CAB_DARK = np.array([30, 42, 58], dtype=np.float32)  # The cab's glass where no screen lights it.
# The dimmed low lenses' SI, giving the lit emission of a (215, 210, 200) lens at 110.
DIM = 93

# The locomotive's lamp lenses, by their triangles' centre on the model (metres): x range, |y|
# range, z range.
LENSES = {
  'low': ((4.2, 4.4), (1.05, 1.35), (1.25, 1.5)),
  'roof': ((2.95, 3.3), (0.0, 1.7), (3.1, 4.1)),
}

# Each locomotive variant's base colour (the head's, the rear's or the game's) and lens SI, roof
# then low.
LOCOMOTIVE = {
  'Head': ('head', 255, 255),
  'HeadLow': ('head', 0, 255),
  'HeadDim': ('head', 0, DIM),
  'Tail': ('tail', 0, 255),
  'Day': ('game', 0, 0),
}


def name(unit, variant=None):
  return f'{ID}_{unit}' + (f'_{variant}' if variant else '')


def entities():
  return [name(unit, variant) for unit, (_, variants) in UNITS.items() for variant in variants]


# -- Inputs ------------------------------------------------------------------------------------

def gather():
  """The game files the build reads, by name, and the inputs' digest."""
  files = fpk.find([f'{unit}_mesh.sub_0.hgrm' for unit in UNITS]
                   + [f'{material_name}.mtljson' for material_name, _ in UNITS.values()])
  for material_name, _ in UNITS.values():
    value = material(files, material_name)
    files.update(fpk.find([os.path.basename(value['BaseColor']), os.path.basename(value['SI'])]))

  digest = hashlib.sha256()
  for path in SCRIPTS:
    digest.update(sha(path).encode())
  for key in sorted(files):
    digest.update(key.encode() + b'\0' + files[key])
  return files, digest.hexdigest()


def material(files, material_name):
  """The game's material, parsed from the gathered files."""
  return json.loads(files[f'{material_name}.mtljson'])['$value'][0]


# -- Painting ----------------------------------------------------------------------------------

def smooth(e0, e1, x):
  t = np.clip((x - e0) / (e1 - e0), 0, 1)
  return t * t * (3 - 2 * t)


def glass_geometry(mesh, size, blue):
  """Height, forward and side position on the model (metres) of each glass texel, from the glass
  triangles rasterized into UV space, grown a few texels so mips and seams keep a value."""
  height, fwd, side = (np.full((size, size), np.nan, dtype=np.float32) for _ in range(3))
  for tri in mesh['tris']:
    uv = mesh['uv'][tri].copy()
    uv -= np.floor(uv.min(axis=0))
    centre = uv.mean(axis=0)
    if not blue[int(centre[1] % 1 * size) % size, int(centre[0] % 1 * size) % size]:
      continue

    px = uv * size
    x0, y0 = np.floor(px.min(axis=0)).astype(int)
    x1, y1 = np.ceil(px.max(axis=0)).astype(int)
    gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
    (ax, ay), (bx, by), (cx, cy) = px
    den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
    if abs(den) < 1e-9:
      continue

    w0 = ((by - cy) * (gx - cx) + (cx - bx) * (gy - cy)) / den
    w1 = ((cy - ay) * (gx - cx) + (ax - cx) * (gy - cy)) / den
    w2 = 1 - w0 - w1
    inside = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
    rows = gy[inside].astype(int) % size
    cols = gx[inside].astype(int) % size
    pos = mesh['pos'][tri]
    for out, axis in ((fwd, 0), (side, 1), (height, 2)):
      out[rows, cols] = (w0 * pos[0, axis] + w1 * pos[1, axis] + w2 * pos[2, axis])[inside]

  for _ in range(4):
    for out in (height, fwd, side):
      for shift in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        out[:] = np.where(np.isnan(out), np.roll(out, shift, axis=(0, 1)), out)
  return height, fwd, side


def lens_mask(mesh, size, box):
  """The texels under the triangles whose centre is in the box, by their UV bounds."""
  (x0, x1), (ay0, ay1), (z0, z1) = box
  mask = np.zeros((size, size), dtype=bool)
  for tri in mesh['tris']:
    x, y, z = mesh['pos'][tri].mean(axis=0)
    if not (x0 <= x <= x1 and ay0 <= abs(y) <= ay1 and z0 <= z <= z1):
      continue

    uv = mesh['uv'][tri] % 1 * size
    u0, v0 = np.floor(uv.min(axis=0)).astype(int)
    u1, v1 = np.ceil(uv.max(axis=0)).astype(int)
    mask[max(v0 - 1, 0):v1 + 2, max(u0 - 1, 0):u1 + 2] = True
  return mask


def cab(height, fwd, side, glass):
  """The locomotive's wraparound cab window, and its glow and colour: console screens on the dash
  line, their light rising into the dim cab, and the dash's lit rim."""
  window = glass & (np.nan_to_num(fwd, nan=0) > 1.7)
  z = np.nan_to_num(height, nan=0)
  z0, z1 = np.percentile(z[window], 2), np.percentile(z[window], 98)
  hc = np.clip((z - z0) / max(z1 - z0, 1e-3), 0, 1)
  # The angle around the wraparound, 0 dead ahead.
  around = np.arctan2(np.nan_to_num(side, nan=0), np.nan_to_num(fwd, nan=0) - 1.5)

  layers = []
  # Two screens either side of the centre, a smaller one at the far side, and an amber indicator.
  for at, width, tall, power, rgb in (
    (-0.30, 0.10, 0.05, 0.20, (120, 170, 190)),
    (0.12, 0.08, 0.045, 0.16, (110, 165, 185)),
    (0.50, 0.05, 0.035, 0.11, (120, 170, 190)),
    (-0.06, 0.018, 0.018, 0.14, (220, 150, 60)),
  ):
    panel = np.exp(-(((around - at) / width) ** 6) - (((hc - 0.13) / tall) ** 6))
    halo = 0.25 * np.exp(-(((around - at) / (width * 2)) ** 2) - (((hc - 0.13) / (tall * 3)) ** 2))
    layers.append((power * (panel + halo), rgb))

  rise = 0.09 * (1 - smooth(0.12, 0.9, hc)) * np.exp(-((around / 1.1) ** 2))
  shelf = 1 - 0.8 * (1 - smooth(0.04, 0.08, hc))
  rim = 0.035 * np.exp(-(((hc - 0.075) / 0.01) ** 2)) * np.exp(-((around / 0.7) ** 2))
  layers += [(rise * shelf, (80, 110, 130)), (rim, (120, 160, 180))]

  glow = sum(g for g, _ in layers)
  color = sum(g[..., None] * np.array(rgb, dtype=np.float32) for g, rgb in layers)
  hue = color / np.maximum(glow, 1e-6)[..., None]
  tone = CAB_DARK + (hue - CAB_DARK) * np.clip(glow / 0.18, 0, 1)[..., None]
  return window, glow, tone


def paint(unit, mesh, bc, em):
  """The unit's lit base colours by key, and each variant's base colour key ('game': the game's own)
  and SI."""
  blue = (bc[..., 2] - bc[..., 0]) > 70
  glass = ndimage.binary_dilation(blue, iterations=3)
  height, fwd, side = glass_geometry(mesh, bc.shape[0], blue)

  # Each pane lit at its own level, as a cabin at night is.
  panes, count = ndimage.label(glass)
  base = np.concatenate(([1.0], np.random.default_rng(3).uniform(0.9, 1.0, count)))[panes]

  # Brightest under the ceiling, falling toward the sill, darker where seat backs block the lamps.
  # Height runs over the body's whole glass band, so a window split over UV islands keeps one tone.
  h = np.clip((np.nan_to_num(height, nan=2.3) - 1.85) / 0.88, 0, 1)
  ceiling = 0.6 + 0.4 * smooth(0.2, 0.9, h)
  strip = 1 + 0.3 * np.exp(-(((h - 0.86) / 0.05) ** 2))
  seats = 1 - 0.5 * (1 - smooth(0.26, 0.38, h))
  level = np.clip(base * ceiling * strip * seats, 0, 1.15)
  tone = np.clip(WARM * (0.45 + 0.45 * level[..., None]), 0, 255)

  lit_bc = bc.copy()
  lit_bc[glass] = tone[glass]

  window = np.zeros_like(glass)
  if unit == 'TrainEngine':
    window, cab_glow, cab_tone = cab(height, fwd, side, glass)

  # A faint spill on the frame around the glass, so the glass does not read as a sticker.
  near = np.minimum(ndimage.distance_transform_edt(~glass), 16)
  spill = np.where(glass, 0, SPILL * np.exp(-near / 5.0) * (near < 16))

  def lit_em(cab_level):
    out = em.copy()
    out[glass] = np.clip(GLOW * np.where(window, cab_level, level), 0, 255)[glass]
    return out

  if unit != 'TrainEngine':
    return {'lit': lit_bc.astype(np.uint8)}, {'Lit': ('lit', np.maximum(lit_em(0), spill))}

  lenses = {lens: lens_mask(mesh, bc.shape[0], box) & (em > 100) for lens, box in LENSES.items()}

  # The rear locomotive's cab is empty, its console off.
  tail_bc = lit_bc.copy()
  tail_bc[window] = CAB_DARK
  tail_bc[lenses['low']] = TAIL

  head_bc = lit_bc
  head_bc[window] = cab_tone[window]
  for mask in lenses.values():
    head_bc[mask] = LENS

  variants = {}
  for variant, (key, roof, low) in LOCOMOTIVE.items():
    if key == 'game':
      out = em.copy()
    else:
      out = np.maximum(lit_em(0 if key == 'tail' else cab_glow), spill)
    out[lenses['roof']] = roof
    out[lenses['low']] = low
    variants[variant] = (key, out)
  return {'head': head_bc.astype(np.uint8), 'tail': tail_bc.astype(np.uint8)}, variants


# -- Writing -----------------------------------------------------------------------------------

def texture(out, file, pixels, game):
  """Writes a texture and its fallback, in the game texture's own format and mip chain."""
  data = dds.encode(pixels, dds.header(game)[3])
  if dds.header(data) != dds.header(game):
    raise RuntimeError(f'{file}: {dds.header(data)}, the game\'s {dds.header(game)}')
  for folder, content in (('Textures', data), ('Fallbacks/Textures', dds.fallback(data))):
    os.makedirs(os.path.join(out, folder), exist_ok=True)
    with open(os.path.join(out, folder, file), 'wb') as f:
      f.write(content)
  return f'Mod/{ID}/Textures/{file}'


def write_json(path, value):
  os.makedirs(os.path.dirname(path), exist_ok=True)
  with open(path, 'w') as f:
    json.dump({'$persist_version': 0, '$value': value}, f, indent='\t')


def entity(out, ent, mesh, refs):
  bmin, bmax = (list(mesh[key] * 100) for key in ('bmin', 'bmax'))
  write_json(os.path.join(out, 'Entities', f'{ent}.entjson'), {
    'strName': ent,
    'states': [{'name': 'idle', 'mesh_ref': 'mesh', 'category': 'All'}],
    'meshDescriptions': [{
      'id': 'mesh',
      'lods': [{
        'meshes_data': [{'mesh': refs['mesh'], 'material': refs['path']}],
        'boxMin': bmin,
        'boxMax': bmax,
        'bsCenter': [(a + b) / 2 for a, b in zip(bmin, bmax)],
        'bsRadius': sum((b - a) ** 2 for a, b in zip(bmin, bmax)) ** 0.5 / 2,
      }],
    }],
  })


def build_into(out, files):
  for unit, (material_name, _) in UNITS.items():
    game = material(files, material_name)
    bc_game = files[os.path.basename(game['BaseColor'])]
    em_game = files[os.path.basename(game['SI'])]
    mesh = hgrm.load(files[f'{unit}_mesh.sub_0.hgrm'])
    bcs, variants = paint(unit, mesh, dds.decode(bc_game), dds.decode(em_game))
    paths = {'game': game['BaseColor']}
    for key, pixels in bcs.items():
      paths[key] = texture(out, f'{name(unit)}_{key.title()}_BC.dds', pixels, bc_game)

    for variant, (key, em) in variants.items():
      ent = name(unit, variant)
      si_path = texture(out, f'{ent}_SI.dds', em.astype(np.uint8), em_game)
      value = dict(game, Name=ent, SI=si_path, BaseColor=paths[key])
      write_json(os.path.join(out, 'Materials', f'{ent}.mtljson'), [value])
      entity(out, ent, mesh, {'mesh': f'Meshes/{unit}_mesh.sub_0.hgrm',
                              'path': f'Mod/{ID}/Materials/{ent}.mtljson'})

  # The Mod Editor lists a mod's entities from its EntitySpecs when it saves the mod, as an upload
  # does: without them it would drop metadata.lua's 'entities'.
  os.makedirs(os.path.join(out, 'SourceData'))
  with open(os.path.join(out, 'SourceData', 'ArtSpec-mod.lua'), 'w') as f:
    for ent in entities():
      f.write(f"PlaceObj('EntitySpec', {{\n\tgroup = \"Default\",\n\tid = \"{ent}\",\n"
              f"\tsave_in = \"Mod/{ID}\",\n}})\n\n")


# -- Stamp -------------------------------------------------------------------------------------

def generated_files():
  """Every generated file in the payload, relative to it."""
  out = []
  for folder in GENERATED:
    for base, _, names in os.walk(os.path.join(PAYLOAD, folder)):
      out += [os.path.relpath(os.path.join(base, n), PAYLOAD) for n in names]
  return sorted(out)


def sha(path):
  with open(path, 'rb') as f:
    return hashlib.file_digest(f, 'sha256').hexdigest()


def metadata_entities():
  with open(os.path.join(PAYLOAD, 'metadata.lua')) as f:
    text = f.read()
  block = text.split("\t'entities', {", 1)
  if len(block) < 2:
    return []
  return [line.strip().strip('",') for line in block[1].split('\t},', 1)[0].splitlines()
          if line.strip()]


def problem(digest):
  """Why the payload is not current, or None."""
  if not os.path.exists(STAMP):
    return 'missing or half-built'
  with open(STAMP) as f:
    stamp = json.load(f)
  if stamp['inputs'] != digest:
    return 'stale: payload.py, its helpers or the game\'s train files changed'
  if generated_files() != sorted(stamp['files']):
    return 'half-built or edited: its files differ from the build\'s'
  for path, expected in stamp['files'].items():
    if sha(os.path.join(PAYLOAD, path)) != expected:
      return f'half-built or edited: {path}'
  if metadata_entities() != entities():
    return f'metadata.lua\'s entities are not {", ".join(entities())}'
  return None


def main():
  files, digest = gather()
  reason = problem(digest)

  if '--check' in sys.argv[1:]:
    if reason:
      print(f'FAIL payload: {SHOWN} lit entities {reason} (run: mise build train-lights)')
      return 1
    print('PASS payload')
    return 0

  if reason is None:
    print(f'{SHOWN}: lit entities current')
    return 0

  stage = os.path.join(WORK, 'payload')
  shutil.rmtree(stage, ignore_errors=True)
  os.makedirs(stage)
  build_into(stage, files)

  if os.path.exists(STAMP):
    os.remove(STAMP)
  for folder in GENERATED:
    shutil.rmtree(os.path.join(PAYLOAD, folder), ignore_errors=True)
    os.rename(os.path.join(stage, folder), os.path.join(PAYLOAD, folder))
  shutil.rmtree(stage)

  built = {path: sha(os.path.join(PAYLOAD, path)) for path in generated_files()}
  with open(STAMP, 'w') as f:
    json.dump({'inputs': digest, 'files': built}, f, indent=2)

  total = 0
  for path in built:
    size = os.path.getsize(os.path.join(PAYLOAD, path))
    total += size
    print(f'{size:>10,}  {path}')
  print(f'{total:>10,}  total')

  if metadata_entities() != entities():
    print(f'FAIL payload: list {", ".join(entities())} in {SHOWN}/metadata.lua\'s entities')
    return 1
  return 0


if __name__ == '__main__':
  sys.exit(main())
