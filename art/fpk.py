"""The game's packs (<game>/Packs/*.fpk). Usage:
  python3 art/fpk.py PACK list                    name, size, type and extra of every file
  python3 art/fpk.py PACK extract OUTDIR PREFIX...  the files under each prefix; a .dds becomes a
                                                    .png
From Python, `find(names)` returns the files of those names from every pack.
A pack is `FLPK`, a directory tree of 16-byte records each followed by its name, then the files; a
file is either raw or `ZSTD` + size + chunk size + chunk offsets + zstd frames.
UI images are BC7 DDS."""

import glob, io, os, struct, sys

try:
  from compression import zstd
  dec = zstd.decompress
except ImportError:
  import zstandard
  dec = lambda b: zstandard.ZstdDecompressor().decompress(b, max_output_size=1 << 28)

GAME = os.path.expanduser('~/.local/share/Steam/steamapps/common/Project Spark')

def walk(f, base, off, size, path, out):
  f.seek(base + off)
  blob = f.read(size)

  p = 0
  while p < len(blob):
    o, _hi, typ, nlen, sz = struct.unpack_from('<IHBBI', blob, p)
    name = blob[p + 12:p + 12 + nlen].decode('latin1')
    extra, = struct.unpack_from('<I', blob, p + 12 + nlen)
    p += 16 + nlen

    if typ == 1:
      walk(f, base, o, sz, path + name + '/', out)
    else:
      out.append((path + name, o, sz, typ, extra))

def read(f, o, sz):
  f.seek(o)
  data = f.read(sz)
  if data[:4] != b'ZSTD':
    return data

  usize, chunk = struct.unpack_from('<II', data, 4)
  n = -(-usize // chunk)
  offs = list(struct.unpack_from('<%dI' % n, data, 12)) + [len(data)]

  return b''.join(dec(data[offs[i]:offs[i + 1]])
          if data[offs[i]:offs[i] + 4] == b'\x28\xb5\x2f\xfd'
          else data[offs[i]:offs[i + 1]] for i in range(n))

def files(f):
  """Every file of an open pack, as (name, offset, size, type, extra)."""
  f.seek(0)
  _magic, _hsz, _ver, doff, _z, _dsize, rsize, _n = struct.unpack('<4sIIIIIII', f.read(32))
  out = []
  walk(f, doff, 0, rsize, '', out)
  return out

def find(names):
  """{name: bytes} for each name, a path inside its pack, searched in every pack of the game; raises
  naming the ones no pack holds."""
  found = {}
  for pack in sorted(glob.glob(os.path.join(GAME, 'Packs', '*.fpk'))):
    with open(pack, 'rb') as f:
      for name, o, sz, _typ, _extra in files(f):
        if name in names and name not in found:
          found[name] = read(f, o, sz)
    if len(found) == len(names):
      break

  missing = [name for name in names if name not in found]
  if missing:
    raise FileNotFoundError('not in the game\'s packs: ' + ', '.join(missing))
  return found

if __name__ == '__main__':
  pack, cmd = sys.argv[1], sys.argv[2]
  with open(pack, 'rb') as f:
    if cmd == 'list':
      for name, o, sz, typ, extra in files(f):
        print(f'{name}\t{sz}\t{typ:#x}\t{extra}')
    else:
      outdir, prefixes = sys.argv[3], tuple(sys.argv[4:])
      for name, o, sz, typ, extra in files(f):
        if name.startswith(prefixes):
          dst = os.path.join(outdir, name)
          os.makedirs(os.path.dirname(dst), exist_ok=True)

          data = read(f, o, sz)
          if name.endswith('.dds'):
            from PIL import Image
            Image.open(io.BytesIO(data)).save(dst[:-4] + '.png')
          else:
            with open(dst, 'wb') as g:
              g.write(data)
