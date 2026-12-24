"""Builds the ground of the yard as real relief and paints it with light.

    blender -b --python-exit-code 1 -P tools/ground/bake_tiles.py -- [NAME ...] [--quick]

Every kind of ground is a tile that repeats without a seam: earth, sand,
soil full of scrap, grass, and paving slabs. Each is modelled down to the
centimetre (see field.py), then drawn twice by Blender's path tracer from the
direction of the game's camera: once under the sky alone and once in the sun
alone. The two become one picture for the game, build/ground/NAME.png:

  colour   what the ground looks like in even light, with the dusk in its
           cracks and under its stones (sRGB)
  alpha    how much of the sun each spot gets and throws back, over
           SUN_RANGE; level open ground has the height of the sun, 0.74

so that the small shadows of stones and crumbs are there in the sun and gone
where something big throws its shade. NAME_look.png shows it in full light.
Pack the results with game/tools/pack_ground.gd.
"""

import math
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..", "light")]
import field
from field import blades, mix, place, rocks, smooth, turns
from sun_sky import PITCH, ROOT, SUN, add_sun_and_sky, as_bytes, log, make_mesh, painted, save_png, shoot, show, sky_on_white, start_cycles, sun_way, to_srgb, turned

SUN_RANGE = 1.5
# Edge of one paving slab in metres (terrain.gdshader has it too).
SLAB = 3.6
OUT = os.path.join(ROOT, "build", "ground")

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
quick = "--quick" in args
wanted = [a for a in args if not a.startswith("--")]


def grey(c):
    return np.asarray(c, np.float32)


def stones(t, count, small, large, tint, sunk=0.42, level=1, mask=None, power=2.4, lift=None):
    """Stones between two sizes (half their width in metres), most of them small."""
    rng = t.rng
    at = t.scatter(count, mask)
    n = len(at)
    r = (small ** -power + rng.random(n) * (large ** -power - small ** -power)) ** (-1.0 / power)
    y = t.read(t.height, at[:, 0], at[:, 1]) if lift is None else lift
    pos = np.stack([at[:, 0], y + r * (0.72 - sunk * 1.44) * rng.uniform(0.7, 1.3, n), at[:, 1]], axis=1)
    kinds = rocks(rng, 10, level)
    pick = rng.integers(0, len(kinds), n)
    bodies = []
    tint = np.asarray(tint, np.float32)
    for k, shape in enumerate(kinds):
        use = np.nonzero(pick == k)[0]
        if len(use) == 0:
            continue
        m = len(use)
        base = tint[rng.integers(0, len(tint), m)] * rng.uniform(0.75, 1.25, (m, 1))
        # Dusty on top, damp at the foot.
        up = np.clip(shape[0][:, 1] / 0.72, -1.0, 1.0)
        col = base[:, None, :] * (0.92 + 0.16 * up)[None, :, None]
        bodies.append(place(shape, pos[use], turns(rng, m, 0.7), r[use, None] * rng.uniform(0.75, 1.25, (m, 3)), col))
    return bodies


# --- The kinds of ground ----------------------------------------------------------
# Each fills t.height, t.colour and t.rough and returns loose bodies.

def earth(t):
    rng = t.rng
    broad = t.noise(9.0, 1.3, 1.2)
    mid = t.noise(1.5, 0.16, 0.8)
    fine = t.noise(0.17, 0.025, 0.4)
    # Trodden hard and smooth in some places, loose and crumbly in others.
    loose = smooth(-0.5, 0.7, t.noise(6.0, 0.5, 1.0) + 0.25 * t.noise(0.6, 0.08, 0.5))
    clods = smooth(1.0, 2.3, t.noise(0.26, 0.09, 0.3))
    crumbs = smooth(0.9, 2.2, t.noise(0.12, 0.045, 0.2))
    h = broad * 0.032 + mid * (0.010 + 0.012 * loose) + fine * (0.003 + 0.0035 * loose)
    h += clods * 0.034 * loose + crumbs * 0.020 * (0.25 + 0.75 * loose)
    # Where it dried out the ground has split into plates with curled rims.
    dry = smooth(0.45, 1.0, t.noise(9.0, 2.0, 1.0)) * (1.0 - 0.7 * loose)
    wx, wz = t.noise(1.6, 0.10, 0.9) * 0.055, t.noise(1.6, 0.10, 0.9) * 0.055
    rim, who = t.cells(int(t.span / 0.80), wx, wz)
    rim2, _ = t.cells(int(t.span / 0.33), wx * 1.3, wz * 1.3)
    split = (1.0 - smooth(0.004, 0.024, rim)) * dry
    split2 = (1.0 - smooth(0.002, 0.012, rim2)) * smooth(0.4, 0.9, dry) * 0.6
    h -= np.maximum(split * 0.055, split2 * 0.026)
    h += dry * (1.0 - smooth(0.0, 0.14, rim)) * 0.014
    t.height = h
    ragged = t.noise(0.7, 0.05, 0.6)
    damp = smooth(-0.35, 0.55, t.noise(8.0, 0.8, 1.1) + 0.22 * ragged)
    col = mix(grey((0.262, 0.164, 0.094)), grey((0.176, 0.104, 0.059)), damp)
    dust = smooth(0.55, 1.15, t.noise(4.5, 0.5, 1.0) + 0.30 * ragged - 0.25 * mid)
    col = mix(col, grey((0.335, 0.232, 0.143)), dust * 0.65)
    plate = rng.uniform(0.88, 1.12, who.max() + 1).astype(np.float32)[who]
    col *= (1.0 + (plate - 1.0) * dry)[..., None]
    col *= (1.0 + 0.10 * t.noise(0.30, 0.02, 0.2) + 0.09 * mid)[..., None]
    col *= (1.0 - 0.50 * split - 0.40 * split2)[..., None]
    col = mix(col, grey((0.290, 0.188, 0.112)), np.maximum(crumbs, clods * loose) * 0.45)
    t.colour, t.rough = col, np.full(h.shape, 0.94, np.float32)
    tint = [(0.270, 0.212, 0.158), (0.215, 0.168, 0.128), (0.330, 0.265, 0.198), (0.255, 0.155, 0.095), (0.185, 0.160, 0.140)]
    nests = 0.12 + 0.88 * loose * smooth(-0.8, 1.2, t.noise(3.0, 0.5, 0.8))
    return stones(t, 11000, 0.016, 0.060, tint, mask=nests) + stones(t, 420, 0.06, 0.13, tint, sunk=0.5, level=2, power=2.4, mask=nests)


def sand(t):
    rng = t.rng
    broad = t.noise(7.0, 1.0, 1.3)
    mid = t.noise(0.9, 0.10, 0.7)
    fine = t.noise(0.10, 0.022, 0.3)
    # Kicked up by feet and wheels in some places, worn smooth in others.
    loose = smooth(-0.4, 0.9, t.noise(5.0, 0.5, 1.0) + 0.25 * t.noise(0.6, 0.08, 0.5))
    lumps = smooth(0.9, 2.3, t.noise(0.24, 0.07, 0.3))
    h = broad * 0.022 + mid * (0.007 + 0.012 * loose) + fine * 0.0032 + lumps * 0.028 * loose
    # Ripples the wind left, here and there.
    waves = round(t.span * math.cos(0.5) / 0.26), round(t.span * math.sin(0.5) / 0.26)
    phase = 2.0 * math.pi * (t.x * waves[0] + t.z * waves[1]) / t.span + t.noise(3.0, 0.5, 1.0) * 1.6
    blown = smooth(0.5, 1.4, t.noise(6.0, 1.5, 1.0)) * (1.0 - loose)
    h += np.sin(phase) * 0.009 * blown
    t.height = h
    ragged = t.noise(0.7, 0.05, 0.6)
    col = mix(grey((0.440, 0.322, 0.196)), grey((0.335, 0.235, 0.138)), smooth(-0.4, 0.9, t.noise(7.0, 0.7, 1.1) + 0.2 * ragged))
    col = mix(col, grey((0.235, 0.152, 0.088)), smooth(1.0, 1.8, t.noise(3.0, 0.35, 0.9) + 0.25 * ragged) * 0.55)
    col *= (1.0 + 0.085 * t.noise(0.2, 0.02, 0.1) + 0.07 * mid)[..., None]
    t.colour, t.rough = col, np.full(h.shape, 0.95, np.float32)
    tint = [(0.360, 0.285, 0.205), (0.285, 0.228, 0.170), (0.430, 0.350, 0.255), (0.260, 0.175, 0.110), (0.210, 0.182, 0.155)]
    nests = 0.15 + 0.85 * loose
    return stones(t, 9000, 0.012, 0.042, tint, sunk=0.4, mask=nests) + stones(t, 260, 0.042, 0.10, tint, sunk=0.5, level=2, mask=nests)


def shard_shapes(rng, count):
    """Flat broken pieces with a real edge."""
    out = []
    for _ in range(count):
        k = rng.integers(3, 7)
        ang = np.sort(rng.random(k) * 0.7 + np.arange(k)) * 2.0 * math.pi / k
        rad = rng.uniform(0.55, 1.0, k)
        rim = np.stack([np.cos(ang) * rad, np.sin(ang) * rad * rng.uniform(0.5, 1.0)], axis=1)
        thick = rng.uniform(0.05, 0.12)
        top = np.column_stack([rim[:, 0] * 0.94, np.full(k, thick), rim[:, 1] * 0.94])
        low = np.column_stack([rim[:, 0], np.zeros(k), rim[:, 1]])
        v = np.concatenate([top, low]).astype(np.float32)
        f = [(0, i + 1, i) for i in range(1, k - 1)]
        for i in range(k):
            j = (i + 1) % k
            f += [(i, j, k + j), (i, k + j, k + i)]
        out.append((v, np.array(f, np.int32)))
    return out


def ring(outer, inner, height, sides, hole):
    """A nut (few sides) or a washer (many), lying flat."""
    v, f = [], []
    for s, r_out, r_in in ((height, outer * 0.96, inner), (0.0, outer, inner)):
        for i in range(hole):
            a = 2.0 * math.pi * i / hole
            # The corners of a nut: the rim follows a polygon.
            w = 2.0 * math.pi / sides
            k = math.cos(w / 2.0) / math.cos((a % w) - w / 2.0) if sides < 12 else 1.0
            v.append((math.cos(a) * r_out * k, s, math.sin(a) * r_out * k))
            v.append((math.cos(a) * r_in, s, math.sin(a) * r_in))
    m = hole * 2
    for i in range(hole):
        a, b = i * 2, ((i + 1) % hole) * 2
        f += [(a, b + 1, b), (a, a + 1, b + 1), (a, b, m + b), (a, m + b, m + a), (a + 1, m + b + 1, b + 1), (a + 1, m + a + 1, m + b + 1)]
    return np.array(v, np.float32), np.array(f, np.int32)


def tube(path, r, sides=6):
    """A pipe or wire along a line of points."""
    path = np.asarray(path, float)
    v, f = [], []
    for i, p in enumerate(path):
        d = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
        d /= np.linalg.norm(d)
        a = np.cross(d, (0.0, 1.0, 0.0)) if abs(d[1]) < 0.9 else np.cross(d, (1.0, 0.0, 0.0))
        a /= np.linalg.norm(a)
        b = np.cross(d, a)
        rr = r[i] if hasattr(r, "__len__") else r
        for k in range(sides):
            w = 2.0 * math.pi * k / sides
            v.append(p + (a * math.cos(w) + b * math.sin(w)) * rr)
    for i in range(len(path) - 1):
        for k in range(sides):
            a, b = i * sides + k, i * sides + (k + 1) % sides
            f += [(a, a + sides, b + sides), (a, b + sides, b)]
    for i, c in ((0, 1), (len(path) - 1, -1)):
        for k in range(1, sides - 1):
            q = (i * sides, i * sides + k, i * sides + k + 1)
            f.append(q if c > 0 else q[::-1])
    return np.array(v, np.float32), np.array(f, np.int32)


BRIGHT = [(0.045, 0.235, 0.225), (0.50, 0.300, 0.035), (0.42, 0.070, 0.035), (0.46, 0.44, 0.39), (0.055, 0.130, 0.275), (0.34, 0.12, 0.035)]
METAL = [(0.24, 0.235, 0.23), (0.17, 0.165, 0.16), (0.23, 0.105, 0.05), (0.17, 0.075, 0.035), (0.33, 0.32, 0.31), (0.26, 0.19, 0.09)]


def soil(t):
    rng = t.rng
    broad = t.noise(6.0, 0.9, 1.1)
    mid = t.noise(0.9, 0.12, 0.8)
    fine = t.noise(0.14, 0.025, 0.4)
    crumbs = smooth(0.7, 2.2, t.noise(0.15, 0.05, 0.2))
    h = broad * 0.035 + mid * 0.017 + fine * 0.0045 + crumbs * 0.022
    t.height = h
    ragged = t.noise(0.6, 0.05, 0.6)
    col = mix(grey((0.128, 0.085, 0.054)), grey((0.066, 0.045, 0.031)), smooth(-0.7, 0.8, t.noise(5.0, 0.4, 1.0) + 0.25 * ragged))
    col = mix(col, grey((0.170, 0.068, 0.027)), smooth(0.9, 1.7, t.noise(2.4, 0.2, 0.8) + 0.3 * ragged) * 0.6)
    oil = smooth(1.75, 1.95, t.noise(5.0, 1.0, 1.2) + 0.10 * ragged)
    col = mix(col, grey((0.030, 0.025, 0.024)), oil * 0.75)
    col *= (1.0 + 0.10 * t.noise(0.2, 0.02, 0.1) + 0.06 * mid)[..., None]
    t.colour, t.rough = col, 0.92 - 0.40 * oil
    bodies = stones(t, 5200, 0.016, 0.075, [(0.175, 0.140, 0.108), (0.115, 0.090, 0.070), (0.225, 0.180, 0.138), (0.135, 0.075, 0.042)])
    bright, metal = np.array(BRIGHT, np.float32), np.array(METAL, np.float32)

    def strew(shapes, count, small, large, colours, flat=0.35, up=0.35, power=1.6):
        at = t.scatter(count)
        r = (small ** -power + rng.random(count) * (large ** -power - small ** -power)) ** (-1.0 / power)
        pos = np.stack([at[:, 0], t.read(t.height, at[:, 0], at[:, 1]) + r * up * rng.uniform(0.0, 0.6, count), at[:, 1]], axis=1)
        pick = rng.integers(0, len(shapes), count)
        for k, s in enumerate(shapes):
            use = np.nonzero(pick == k)[0]
            if len(use):
                c = colours[rng.integers(0, len(colours), len(use))] * rng.uniform(0.7, 1.2, (len(use), 1))
                bodies.append(place(s, pos[use], turns(rng, len(use), flat), r[use], c))

    shards = shard_shapes(rng, 14)
    strew(shards, 3000, 0.035, 0.14, bright)
    strew(shards, 4200, 0.035, 0.16, metal)
    strew([ring(1.0, 0.52, 0.55, 6, 24), ring(1.0, 0.50, 0.16, 24, 24)], 1300, 0.032, 0.085, metal, 0.4, 0.3)
    nails, wires, chips = [], [], []
    for _ in range(4):
        nails.append(tube([(-1, 0.10, 0), (0.85, 0.10, rng.uniform(-0.1, 0.1)), (0.87, 0.10, 0), (1.0, 0.10, 0)], [0.05, 0.05, 0.15, 0.15], 6))
    for _ in range(8):
        a = rng.random() * 6.28
        p = [np.zeros(3)]
        for _ in range(9):
            a += rng.uniform(-0.75, 0.75)
            p.append(p[-1] + np.array([math.cos(a), 0.0, math.sin(a)]) * 0.28)
        p = np.array(p) - np.mean(p, axis=0)
        p[:, 1] = 0.08 + 0.10 * np.sin(np.arange(10) * 0.9 + rng.random() * 6.0)
        wires.append(tube(p, 0.035, 5))
    for _ in range(5):
        w = rng.uniform(0.10, 0.22)
        v = np.array([(-1, 0.0, -w), (1, 0.0, -w * 0.6), (0.8, 0.0, w), (-0.9, 0.0, w), (-0.95, 0.09, -w * 0.9), (0.95, 0.09, -w * 0.5), (0.75, 0.09, w * 0.9), (-0.85, 0.09, w * 0.9)], np.float32)
        chips.append((v, np.array([(4, 6, 5), (4, 7, 6), (0, 5, 1), (0, 4, 5), (1, 6, 2), (1, 5, 6), (2, 7, 3), (2, 6, 7), (3, 4, 0), (3, 7, 4)], np.int32)))
    strew(nails, 1500, 0.06, 0.15, metal, 0.25, 0.1)
    strew(wires, 420, 0.13, 0.30, np.concatenate([metal[:3], bright[:3]]), 0.1, 0.05)
    strew(chips, 900, 0.06, 0.20, np.array([(0.34, 0.235, 0.14), (0.24, 0.155, 0.09), (0.40, 0.30, 0.19)], np.float32), 0.35, 0.1)
    return bodies


def grass(t):
    rng = t.rng
    broad = t.noise(6.0, 0.9, 1.2)
    mid = t.noise(0.8, 0.12, 0.9)
    h = broad * 0.030 + mid * 0.013 + t.noise(0.13, 0.03, 0.3) * 0.004
    t.height = h
    moss = smooth(-0.6, 0.9, t.noise(2.5, 0.2, 0.8))
    col = mix(grey((0.165, 0.112, 0.068)), grey((0.075, 0.098, 0.028)), moss * 0.85)
    col *= (1.0 + 0.10 * t.noise(0.2, 0.02, 0.1))[..., None]
    t.colour, t.rough = col, np.full(h.shape, 0.93, np.float32)
    bodies = stones(t, 700, 0.02, 0.09, [(0.30, 0.27, 0.23), (0.22, 0.19, 0.16)])
    thick = smooth(-1.3, 0.8, t.noise(3.0, 0.35, 0.9))
    greens = np.array([(0.110, 0.185, 0.030), (0.150, 0.225, 0.040), (0.085, 0.150, 0.030), (0.195, 0.230, 0.050), (0.235, 0.215, 0.075)], np.float32)
    # Tufts of blades that share a root, a height and a shade of green.
    tufts = 9000 if quick else 26000
    root = t.scatter(tufts, 0.12 + 0.88 * thick)
    n = len(root)
    per = 11
    tall = (0.10 + 0.20 * t.read(thick, root[:, 0], root[:, 1])) * rng.uniform(0.6, 1.45, n)
    green = greens[np.minimum((rng.random(n) ** 1.5 * 5).astype(int), 4)] * rng.uniform(0.75, 1.25, (n, 1))
    y = t.read(t.height, root[:, 0], root[:, 1]) - 0.01
    at = np.stack([root[:, 0], y, root[:, 1]], axis=1)
    at = np.repeat(at, per, axis=0)
    at[:, (0, 2)] += rng.normal(0.0, 0.028, (n * per, 2))
    bodies.append(blades(rng, at, np.repeat(tall, per) * rng.uniform(0.55, 1.1, n * per), rng.uniform(0.012, 0.024, n * per), rng.uniform(0.05, 0.55, n * per), np.repeat(green, per, axis=0) * rng.uniform(0.85, 1.15, (n * per, 1))))
    # Clover: three round leaves on a short stalk, in patches.
    k = 9
    rim = [(0.0, 0.0, 0.0)] + [((0.5 + 0.5 * math.cos(a)) * 1.0, 0.10 * abs(math.sin(a)), 0.55 * math.sin(a)) for a in np.linspace(-math.pi, math.pi, k)[:-1]]
    leaf = np.array(rim, np.float32)
    lf = [(0, i, i % (k - 1) + 1) for i in range(1, k)]
    three_v, three_f = [], []
    for j in range(3):
        a = j * 2.0 * math.pi / 3.0
        rot = np.array([[math.cos(a), 0, -math.sin(a)], [0, 1, 0], [math.sin(a), 0, math.cos(a)]], np.float32)
        three_v.append(leaf @ rot.T)
        three_f += [tuple(q + j * k for q in f) for f in lf]
    clover = (np.concatenate(three_v), np.array(three_f, np.int32))
    patch = smooth(0.35, 0.9, t.noise(3.2, 0.5, 0.9))
    spots = t.scatter(9000 if quick else 24000, patch)
    m = len(spots)
    pos = np.stack([spots[:, 0], t.read(t.height, spots[:, 0], spots[:, 1]) + rng.uniform(0.06, 0.17, m), spots[:, 1]], axis=1)
    tone = np.array([(0.070, 0.150, 0.030), (0.095, 0.185, 0.040), (0.060, 0.125, 0.035)], np.float32)[rng.integers(0, 3, m)] * rng.uniform(0.75, 1.3, (m, 1))
    bodies.append(place(clover, pos, turns(rng, m, 0.55), rng.uniform(0.035, 0.070, m), tone))
    return bodies


def slabs(t):
    rng = t.rng
    cells = int(round(t.span / (SLAB * math.sqrt(2.0))))
    k = math.sqrt(0.5) / SLAB
    qx, qz = (t.x + t.z) * k, (t.z - t.x) * k
    cx, cz = np.floor(qx).astype(int), np.floor(qz).astype(int)
    fx, fz = qx - cx, qz - cz
    # The same slab may lie across the seam: name it by where its middle
    # falls once wrapped into the tile.
    mx, mz = (cx + 0.5) * SLAB * math.sqrt(0.5), (cz + 0.5) * SLAB * math.sqrt(0.5)
    wx, wz = np.mod(mx - mz + 1e-3, t.span), np.mod(mx + mz + 1e-3, t.span)
    half = SLAB * math.sqrt(0.5)
    who = np.round(wx / half).astype(int) % (cells * 2) + (np.round(wz / half).astype(int) % (cells * 2)) * (cells * 2)
    names = (cells * 2) ** 2
    u, v = (fx - 0.5) * SLAB, (fz - 0.5) * SLAB
    rag = t.noise(0.7, 0.05, 0.7)
    rim = SLAB * 0.5 - 0.030 - np.maximum(np.abs(u), np.abs(v)) + rag * 0.006
    corner = SLAB * 0.70 - (np.abs(u) + np.abs(v)) + SLAB * 0.255
    rim = np.minimum(rim, corner * 0.7071)
    # Bits have broken off the edges, more on some slabs.
    worn = rng.uniform(0.0, 1.0, names).astype(np.float32)[who]
    chip = smooth(1.0, 1.9, t.noise(0.55, 0.12, 0.6) + worn * 0.6)
    rim -= chip * 0.085 * (1.0 - smooth(0.0, 0.22, rim))
    # Cracks: straight breaks through some slabs, with branches.
    split = np.full(rim.shape, 9.0, np.float32)
    drop = np.zeros(rim.shape, np.float32)
    bent = t.noise(0.9, 0.05, 0.9) * 0.045
    for chance in (0.62, 0.30, 0.12):
        ang = rng.uniform(0.0, 2.0 * math.pi, names).astype(np.float32)
        off = rng.uniform(-0.9, 0.9, names).astype(np.float32)
        has = rng.random(names) < chance
        line = u * np.cos(ang)[who] + v * np.sin(ang)[who] + off[who] + bent
        start = (rng.random(names) < 0.55)[who]
        across = -u * np.sin(ang)[who] + v * np.cos(ang)[who]
        live = has[who] & (~start | (across > rng.uniform(-0.8, 0.6, names).astype(np.float32)[who]))
        split = np.where(live, np.minimum(split, np.abs(line)), split)
        drop += np.where(live & ~start & (line > 0), rng.uniform(-0.020, 0.0, names).astype(np.float32)[who], 0.0)
    crack = 1.0 - smooth(0.003, 0.016, split)
    # Each lies a little higher or lower and leans a little.
    base = rng.uniform(-0.018, 0.018, names).astype(np.float32)[who]
    lean = u * rng.normal(0.0, 0.0065, names).astype(np.float32)[who] + v * rng.normal(0.0, 0.0065, names).astype(np.float32)[who]
    face = t.noise(1.6, 0.2, 1.0) * 0.0022 + t.noise(0.12, 0.022, 0.2) * 0.0011
    pits = smooth(1.9, 2.7, t.noise(0.10, 0.035, 0.1)) * 0.009
    top = 0.085 + base + lean + drop + face - pits - crack * 0.045
    top -= (1.0 - smooth(0.0, 0.045, rim)) ** 2 * 0.020
    bed = 0.012 + t.noise(0.5, 0.05, 0.7) * 0.008 + t.noise(0.08, 0.025, 0.2) * 0.003
    on = smooth(-0.006, 0.006, rim)
    h = bed * (1.0 - on) + top * on
    t.height = h
    tone = rng.normal(1.0, 0.085, names).astype(np.float32)[who]
    warm = rng.random(names).astype(np.float32)[who]
    col = mix(grey((0.335, 0.322, 0.300)), grey((0.365, 0.325, 0.265)), warm) * tone[..., None]
    col *= (1.0 + 0.075 * t.noise(1.8, 0.15, 0.9) + 0.045 * t.noise(0.10, 0.02, 0.1))[..., None]
    # Rain has washed dirt towards the edges; damp marks and rust stay.
    grime = (1.0 - smooth(0.0, 0.60, rim + t.noise(0.6, 0.05, 0.6) * 0.09)) * 0.72
    col = mix(col, grey((0.185, 0.150, 0.110)), grime)
    stain = smooth(1.0, 2.0, t.noise(1.9, 0.25, 1.0))
    col = mix(col, grey((0.215, 0.195, 0.168)), stain * 0.40)
    rust = smooth(2.1, 3.0, t.noise(1.1, 0.06, 0.7))
    col = mix(col, grey((0.28, 0.150, 0.075)), rust * 0.5)
    col *= (1.0 - 0.55 * crack - 0.35 * smooth(0.0, 0.009, pits))[..., None]
    earthy = mix(grey((0.150, 0.102, 0.064)), grey((0.085, 0.100, 0.034)), smooth(0.0, 1.4, t.noise(1.4, 0.15, 0.8)))
    col = mix(earthy, col, on)
    t.colour, t.rough = col, 0.90 - 0.10 * on - stain * 0.12
    # Sand and small stones on top, grass and moss in the joints.
    bodies = stones(t, 2600, 0.010, 0.045, [(0.33, 0.28, 0.22), (0.26, 0.22, 0.18), (0.40, 0.35, 0.28)], sunk=0.25)
    joint = (1.0 - smooth(0.0, 0.035, rim)) * smooth(-0.1, 1.2, t.noise(1.7, 0.3, 0.9))
    joint = np.maximum(joint, crack * smooth(0.8, 1.6, t.noise(2.0, 0.3, 0.9)) * 0.5)
    root = t.scatter(9000, joint)
    n, per = len(root), 8
    at = np.stack([root[:, 0], np.minimum(t.read(h, root[:, 0], root[:, 1]), 0.05), root[:, 1]], axis=1)
    at = np.repeat(at, per, axis=0)
    at[:, (0, 2)] += rng.normal(0.0, 0.014, (n * per, 2))
    greens = np.array([(0.115, 0.185, 0.032), (0.155, 0.215, 0.045), (0.215, 0.205, 0.070)], np.float32)
    green = np.repeat(greens[rng.integers(0, 3, n)] * rng.uniform(0.8, 1.2, (n, 1)), per, axis=0)
    bodies.append(blades(rng, at, np.repeat(rng.uniform(0.05, 0.20, n), per) * rng.uniform(0.6, 1.1, n * per), rng.uniform(0.010, 0.018, n * per), rng.uniform(0.1, 0.7, n * per), green))
    return bodies


# name: (what builds it, metres along its edge, pixels along its edge, seed)
TILES = {
    "earth": (earth, 24.0, 2048, 11),
    "sand": (sand, 24.0, 2048, 12),
    "soil": (soil, 24.0, 2048, 13),
    "grass": (grass, 24.0, 2048, 14),
    "slabs": (slabs, 6.0 * SLAB * math.sqrt(2.0), 2560, 15),
}


def build(name):
    make, span, edge, seed = TILES[name]
    n = int(round(span * (50 if quick else 100)))
    t = field.Tile(span, n, seed)
    bodies = make(t)
    log("%s: relief of %d x %d, %d loose bodies' corners" % (name, n, n, sum(len(b[0]) for b in bodies)))
    # The relief as a mesh; its last row and column are its first again.
    at = np.arange(n + 1, dtype=np.float32) * t.step
    xx, zz = np.meshgrid(at, at)
    wrap = lambda a: np.pad(a, [(0, 1), (0, 1)] + [(0, 0)] * (a.ndim - 2), mode="wrap")
    verts = np.stack([xx, wrap(t.height), zz], axis=-1).reshape(-1, 3)
    cols = np.concatenate([np.clip(wrap(t.colour), 0.004, 0.95), wrap(t.rough)[..., None]], axis=-1).reshape(-1, 4)
    i00 = (np.arange(n, dtype=np.int32)[:, None] * (n + 1) + np.arange(n, dtype=np.int32)[None, :]).ravel()
    idx = np.stack([i00, i00 + 1, i00 + n + 2, i00, i00 + n + 2, i00 + n + 1], axis=-1).ravel()
    meshes = [make_mesh(name, verts, idx, colours=cols)]
    if bodies:
        v, f, c = field.merge(bodies)
        shine = np.full((len(c), 1), 0.62, np.float32)
        meshes.append(make_mesh(name + "_loose", v, f.ravel(), colours=np.concatenate([np.clip(c, 0.004, 0.95), shine], axis=1)))
        meshes[-1].shade_flat()
    meshes[0].shade_smooth()

    scene = start_cycles_once()
    for o in [o for o in scene.collection.objects if o.type == "MESH" or o.type == "CAMERA"]:
        bpy.data.objects.remove(o)
    mat = painted(name)
    for me in meshes:
        me.materials.append(mat)
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                o = bpy.data.objects.new("%s %d %d" % (me.name, dx, dz), me)
                o.location = turned(np.array([dx * span, 0.0, dz * span]))
                scene.collection.objects.link(o)
    cam = bpy.data.cameras.new("eye")
    cam.type = "ORTHO"
    cam.ortho_scale = span
    cam.clip_end = 400.0
    eye = bpy.data.objects.new("eye", cam)
    scene.collection.objects.link(eye)
    back = 150.0
    eye.location = turned(np.array([span * 0.5, 0.0, span * 0.5]) + back * np.array([0.0, math.sin(PITCH), math.cos(PITCH)]))
    eye.rotation_euler = (math.pi / 2 - PITCH, 0.0, 0.0)
    scene.camera = eye
    width = edge // 2 if quick else edge
    height = int(round(width * math.sin(PITCH) / 4.0)) * 4
    scene.render.resolution_x, scene.render.resolution_y = width, height
    scene.render.resolution_percentage = 100
    # The height is rounded to whole blocks of four; the pixels make up for it.
    aspect = span * math.sin(PITCH) / height * width / span
    scene.render.pixel_aspect_x, scene.render.pixel_aspect_y = max(1.0, 1.0 / aspect), max(1.0, aspect)
    spp = 96 if quick else 512
    sun.hide_render = True
    sky.inputs["Strength"].default_value = 1.0
    dull = shoot(scene, os.path.join(OUT, name + "_sky.exr"), spp)[..., :3] / sky_on_white(to_sun)
    sun.hide_render = False
    sky.inputs["Strength"].default_value = 0.0
    bright = shoot(scene, os.path.join(OUT, name + "_sun.exr"), spp)[..., :3] / SUN
    luma = np.array([0.3, 0.55, 0.15])
    share = np.clip((bright @ luma) / np.maximum(dull @ luma, 1e-4) / SUN_RANGE, 0.0, 1.0)
    save_png(os.path.join(OUT, name + ".png"), np.concatenate([as_bytes(to_srgb(dull)), as_bytes(share)[..., None]], axis=-1))
    lit = dull * (sky_on_white(to_sun) + SUN * (share * SUN_RANGE)[..., None])
    save_png(os.path.join(OUT, name + "_look.png"), as_bytes(show(lit)))
    for part in ("_sky.exr", "_sun.exr"):
        os.remove(os.path.join(OUT, name + part))
    log("%s: %d x %d pixels, middle colour %s, middle sun %.2f" % (name, width, height, np.round(dull.reshape(-1, 3).mean(axis=0), 3).tolist(), float(share.mean() * SUN_RANGE)))


ready = None


def start_cycles_once():
    global ready, sun, sky
    if ready is None:
        ready = start_cycles()
        sun, sky = add_sun_and_sky(ready, to_sun)
    return bpy.context.scene


os.makedirs(OUT, exist_ok=True)
to_sun = sun_way()
sun = sky = None
start_cycles_once()
for name in (wanted or list(TILES)):
    build(name)
log("DONE")
