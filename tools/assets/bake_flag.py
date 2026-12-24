"""Turns the pictures of cloth and emblem into the one texture of the flags.

    blender -b --python-exit-code 1 -P tools/assets/bake_flag.py

Reads assets/meshy/c_flag_cloth (a grey canvas, painted flat) and the faces
of the four gangs in MARKS (black on white) and writes
build/bake/flag_cloth/color.png, which tools/bake_models.gd packs:

  red    how bright the canvas is, one half is plain cloth
  green  the ink of the faces, a quarter of the picture for each in the
         order of Animals: two above, two below; the shader puts one of them
         where it belongs (flag.gdshader)
  blue   patches: one half for darker cloth, one for sailcloth
  alpha  the cloth itself, frayed at the free end and with a few holes
"""

import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bake_maps import OUT, SRC, read, smooth, write  # noqa: E402

SIZE = (512, 384)
MARKS = ["c_flag_mark", "c_mark_crow", "c_mark_rat", "c_mark_opossum"]

# Where the painted patches lie, in pixels of the picture of the cloth from
# its upper left corner, and what they are made of.
PATCHES = [
    (1.0, [(140, -9), (260, -9), (272, 88), (165, 113)]),
    (0.5, [(882, -9), (1036, -9), (1025, 95), (884, 86)]),
    (0.5, [(-9, 692), (150, 680), (160, 770), (130, 880), (-9, 880)]),
    (1.0, [(114, 771), (236, 749), (254, 880), (124, 880)]),
    (1.0, [(906, 781), (1007, 790), (1014, 880), (896, 880)]),
]
# Holes: the middle and half the size, in the same pixels.
HOLES = [(1071, 226, 15, 20), (1085, 470, 9, 14), (1080, 632, 16, 21)]


def picture(name):
    """Brightness of a picture, first row on top."""
    img = bpy.data.images.load(os.path.join(SRC, name, "image_0.png"))
    img.colorspace_settings.name = "Non-Color"
    a = read(img)[::-1, :, :3].mean(axis=2)
    bpy.data.images.remove(img)
    return a


def resize(a, size):
    """Averages over the pixels each new pixel covers."""
    w, h = size

    def along(b, count):
        n = b.shape[0]
        total = np.concatenate([np.zeros((1,) + b.shape[1:]), np.cumsum(b, axis=0)])
        edge = np.linspace(0.0, n, count + 1)
        low = np.minimum(edge.astype(int), n - 1)
        part = (edge - low)[(slice(None),) + (None,) * (b.ndim - 1)]
        at = total[low] + b[low] * part
        return np.diff(at, axis=0) * count / n

    return along(along(a, h).swapaxes(0, 1), w).swapaxes(0, 1)


def inside(shape, corners):
    """1 inside a polygon that bulges outwards."""
    h, w = shape
    y, x = np.mgrid[0:h, 0:w] + 0.5
    out = np.ones(shape)
    for (ax, ay), (bx, by) in zip(corners, corners[1:] + corners[:1]):
        out *= (bx - ax) * (y - ay) - (by - ay) * (x - ax) >= 0.0
    return out


def face(name):
    """The ink of a face, which fills its picture but for a narrow rim."""
    ink = 1.0 - smooth(0.35, 0.65, picture(name))
    rows = np.flatnonzero(ink.max(axis=1) > 0.5)
    cols = np.flatnonzero(ink.max(axis=0) > 0.5)
    middle = ((rows[0] + rows[-1]) // 2, (cols[0] + cols[-1]) // 2)
    half = int(max(rows[-1] - rows[0], cols[-1] - cols[0]) * 0.54)
    big = np.pad(ink, half)
    ink = big[middle[0]:middle[0] + 2 * half, middle[1]:middle[1] + 2 * half]
    return resize(ink, (SIZE[0] // 2, SIZE[1] // 2))


def main():
    cloth = picture("c_flag_cloth")
    h, w = cloth.shape
    plain = np.median(cloth[h // 3:h * 2 // 3, w // 3:w * 2 // 3])
    shade = np.clip(np.power(cloth / plain, 1.7) * 0.5, 0.0, 1.0)

    patch = np.zeros((h, w))
    for kind, corners in PATCHES:
        patch = np.where(inside((h, w), corners) > 0.0, kind, patch)

    # The free end is worn into teeth, deeper towards the lower corner.
    y, x = np.mgrid[0:h, 0:w].astype(float) + 0.5
    v = y / h
    rng = np.random.default_rng(7)
    knots = 34
    teeth = rng.random(knots + 1) ** 1.6 * np.where(np.arange(knots + 1) % 2, 1.0, 0.25)
    worn = np.interp(v[:, 0] * knots, np.arange(knots + 1), teeth) * 0.030
    worn += 0.012 * (1.0 + np.sin(v[:, 0] * 9.0 + 0.6)) + 0.075 * smooth(0.86, 1.0, v[:, 0])
    there = (x / w < 1.0 - worn[:, None]).astype(float)
    for cx, cy, rx, ry in HOLES:
        turn = np.arctan2(y - cy, x - cx)
        ragged = 1.0 + 0.28 * np.sin(turn * 5.0 + cx) + 0.18 * np.sin(turn * 9.0 + cy)
        there *= ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 > ragged ** 2

    faces = [face(name) for name in MARKS]
    ink = np.vstack([np.hstack(faces[:2]), np.hstack(faces[2:])])
    out = np.stack([resize(shade, SIZE), ink, resize(patch, SIZE)], axis=2)[::-1]
    folder = os.path.join(OUT, "flag_cloth")
    os.makedirs(folder, exist_ok=True)
    write(os.path.join(folder, "color.png"), out, resize(there, SIZE)[::-1])
    print("BAKED flag_cloth: %d x %d, plain cloth %.2f, ink %.0f %%, worn away %.1f %%" % (
        SIZE[0], SIZE[1], plain, ink.mean() * 100.0, (1.0 - there.mean()) * 100.0))


if __name__ == "__main__":
    main()
