"""The game's DDS textures: decoding them to arrays, and writing them with the game's compressor,
`<game>/ModTools/hgnvcompress.exe`, run through the Proton that made the game's prefix. Its output
matches the game's textures header for header: a DX10 header and a full mip chain.
A fallback is the texture's mip tail from 64 pixels down, the size the game streams in first."""

import io, os, struct, subprocess, tempfile

import numpy as np
from PIL import Image

from fpk import GAME

PREFIX = os.path.expanduser('~/.local/share/Steam/steamapps/compatdata/3215050')
FALLBACK = 64

# hgnvcompress's options for each DXGI format the game's textures use.
FORMATS = {
  72: ['-bc1', '-srgb'],  # BC1_UNORM_SRGB.
  80: ['-bc4'],  # BC4_UNORM.
}

def header(data):
  """(width, height, mip count, DXGI format) of a DX10 DDS."""
  height, width = struct.unpack_from('<II', data, 12)
  mips, = struct.unpack_from('<I', data, 28)
  if data[84:88] != b'DX10':
    raise ValueError('not a DX10 DDS')
  dxgi, = struct.unpack_from('<I', data, 128)
  return width, height, mips, dxgi

def decode(data):
  """A DDS as a float32 array: RGB for BC1, one channel for BC4. Pillow knows BC1 only as
  non-sRGB (71); the texels are the same."""
  if header(data)[3] == 72:
    data = data[:128] + struct.pack('<I', 71) + data[132:]
  image = Image.open(io.BytesIO(data))
  return np.asarray(image if image.mode == 'L' else image.convert('RGB'), dtype=np.float32)

def wine():
  """The wine of the Proton that made the game's prefix, read from its config_info."""
  with open(os.path.join(PREFIX, 'config_info')) as f:
    fonts = f.read().splitlines()[1]
  return os.path.join(fonts.split('/share/fonts')[0], 'bin', 'wine')

def encode(pixels, dxgi):
  """A uint8 array as DDS bytes in a DXGI format of FORMATS."""
  options = FORMATS[dxgi]
  with tempfile.TemporaryDirectory() as tmp:
    source, out = os.path.join(tmp, 'in.png'), os.path.join(tmp, 'out.dds')
    Image.fromarray(pixels).save(source)
    env = dict(os.environ, WINEPREFIX=os.path.join(PREFIX, 'pfx'), WINEDEBUG='-all')
    exe = os.path.join(GAME, 'ModTools', 'hgnvcompress.exe')
    subprocess.run([wine(), exe, *options, '-dds10', '-silent', 'Z:' + source, 'Z:' + out],
                   env=env, check=True, stdout=subprocess.DEVNULL)
    with open(out, 'rb') as f:
      data = f.read()

  wrote = header(data)[3]
  if wrote != dxgi:
    raise RuntimeError(f'hgnvcompress wrote DXGI {wrote}, not {dxgi}')
  return data

def fallback(data):
  """The fallback of a square DX10 BC texture: its mips from FALLBACK pixels down."""
  width, _, mips, _ = header(data)
  block = 8  # Bytes per 4x4 block, BC1 and BC4 alike.
  offset, size, level = 148, width, 0
  while size > FALLBACK:
    offset += max(1, size // 4) ** 2 * block
    size //= 2
    level += 1

  head = bytearray(data[:148])
  struct.pack_into('<II', head, 12, FALLBACK, FALLBACK)
  struct.pack_into('<I', head, 28, mips - level)
  return bytes(head) + data[offset:]
