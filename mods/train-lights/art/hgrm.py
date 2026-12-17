"""The game's .hgrm render meshes: vertex positions in metres, first UV set, triangles and bounds.
A mesh is a header, a list of vertex attributes (name, format, byte offset), one interleaved vertex
buffer, 16-bit indices while it has fewer than 65536 vertices, then its bounds."""

import struct

import numpy as np

def load(data):
  p = 13
  count, = struct.unpack_from('<I', data, p)
  p += 4
  attrs = {}
  for _ in range(count):
    p += 1
    size, = struct.unpack_from('<I', data, p)
    name = data[p + 4:p + 4 + size].decode()
    p += 4 + size + 4
    size, = struct.unpack_from('<I', data, p)
    p += 4 + size
    _, offset = struct.unpack_from('<II', data, p)
    p += 9
    attrs[name] = offset

  _, stride, _, size = struct.unpack_from('<4I', data, p)
  p += 16
  vertices = np.frombuffer(data, np.uint8, size, p).reshape(-1, stride)
  p += size
  count, = struct.unpack_from('<I', data, p)
  p += 4
  wide = len(vertices) > 65535
  index = np.frombuffer(data, np.uint32 if wide else np.uint16, count, p)
  p += count * (4 if wide else 2)
  bounds = struct.unpack_from('<6f', data, p + 4)

  def field(name, n):
    offset = attrs[name]
    return vertices[:, offset:offset + 2 * n].copy().view(np.int16).astype(np.float64)

  # Positions are quantized to int16 over the bounds: each axis maps its extremes onto them.
  quantized = np.hstack([field('pos_xy', 2), field('pos_z', 1)])
  low, high = quantized.min(axis=0), quantized.max(axis=0)
  bmin, bmax = np.array(bounds[:3]), np.array(bounds[3:])
  scale = np.where(high > low, (bmax - bmin) / np.where(high > low, high - low, 1), 0)

  return {
    'pos': bmin + (quantized - low) * scale,
    'uv': field('tc1', 2) / 4000.0,
    'tris': index.reshape(-1, 3).astype(np.int64),
    'bmin': bmin,
    'bmax': bmax,
  }
