"""Draws the loose things that lie about in a yard, each from all the sides it
may come to rest on, as small pictures the game strews over the ground.

    blender -b --python-exit-code 1 -P tools/ground/bake_pieces.py -- [--quick]

Everything is laid out on one large level field and drawn by the path tracer
from the direction of the game's camera: the things themselves under the sky
and in the sun, then the ground without them but with what they do to its
light. From that come two pictures of the same layout, cut to size and packed
(build/ground/):

  pieces.png        colour in even light (sRGB); alpha says where a thing is
  pieces_light.png  red: sunlight on the thing (over SUN_RANGE), or how much
                    of it is left on the ground beside it; green: how much
                    light of the sky is left on the ground
  pieces.json       where each picture lies, its size in metres, its anchor

Pack the results with game/tools/pack_ground.gd; lay_litter.py strews them.
"""

import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..", "light")]
import pieces
from sun_sky import PITCH, ROOT, SUN, add_sun_and_sky, as_bytes, log, matte, save_png, shoot, show, sky_on_white, start_cycles, sun_way, to_srgb

SUN_RANGE = 1.5
# Pixels per metre, and the width of the packed picture.
SHARP = 80
WIDTH = 2048
OUT = os.path.join(ROOT, "build", "ground")

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
quick = "--quick" in args
sharp = SHARP // 2 if quick else SHARP
width = WIDTH // 2 if quick else WIDTH

to_sun = sun_way()
scene = start_cycles()
sun, sky = add_sun_and_sky(scene, to_sun)
rng = np.random.default_rng(5)


def rests(me, scale, most):
    """The ways a thing can lie still: turns that put its middle lowest."""
    n = len(me.vertices)
    co = np.empty(n * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3) * scale
    k = 1500
    i = np.arange(k) + 0.5
    phi = np.arccos(1.0 - 2.0 * i / k)
    the = math.pi * (1.0 + math.sqrt(5.0)) * i
    d = np.stack([np.cos(the) * np.sin(phi), np.sin(the) * np.sin(phi), np.cos(phi)], axis=1)
    lo, hi = co.min(axis=0), co.max(axis=0)
    mid = co.mean(axis=0) * 0.5 + (lo + hi) * 0.25
    high = (co @ d.T).max(axis=0) - d @ mid
    near = d @ d.T > math.cos(0.30)
    low = np.where(near, high[None, :], 9e9).min(axis=1)
    best = np.nonzero(high <= low + 1e-6)[0]
    # Directions that say the same twice count once.
    keep = []
    for b in best[np.argsort(high[best])]:
        if all(d[b] @ d[c] < math.cos(0.35) for c in keep) and high[b] < high[best].min() * 2.4:
            keep.append(b)
    return [d[b] for b in keep[:most]], co


things = []  # [mesh, scale, turn, down, kind, sway, half x, half y]


def lay(kind, me, scale=1.0, poses=3, turns_each=2, sink=(0.02, 0.16), only=None, lean=0.10):
    """Adds pictures of a thing in several resting positions."""
    downs, co = rests(me, scale, poses) if only is None else (only, None)
    if co is None:
        n = len(me.vertices)
        co = np.empty(n * 3, np.float32)
        me.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3) * scale
    start = rng.random() * 2.0 * math.pi
    for i, down in enumerate(downs):
        for j in range(turns_each):
            q = Vector(down).rotation_difference(Vector((0.0, 0.0, -1.0)))
            yaw = Quaternion((0.0, 0.0, 1.0), start + (i * 0.37 + j / turns_each + rng.uniform(-0.08, 0.08)) * 2.0 * math.pi)
            w = rng.random() * 6.283
            tip = Quaternion((math.cos(w), math.sin(w), 0.0), rng.uniform(0.0, lean))
            turn = tip @ yaw @ q
            p = co @ np.array(turn.to_matrix()).T
            tall = float(p[:, 2].max() - p[:, 2].min())
            low = float(p[:, 2].min()) + tall * rng.uniform(*sink)
            things.append({"me": me, "scale": scale, "turn": turn, "lift": -low, "kind": kind,
                           "lo": p.min(axis=0), "hi": p.max(axis=0), "tall": tall - tall * sink[0]})


UP = [(0.0, 0.0, -1.0)]
S = pieces.surface
rust = S("rust", (0.28, 0.115, 0.045), (0.15, 0.055, 0.025), 0.9, 0.85, 0.0, 4.0)
steel = S("steel", (0.36, 0.35, 0.34), (0.26, 0.105, 0.04), 0.75, 0.42, 0.85, 3.0)
dark = S("dark", (0.10, 0.10, 0.105), (0.22, 0.095, 0.04), 0.65, 0.5, 0.6, 3.5)
brass = S("brass", (0.52, 0.34, 0.11), (0.20, 0.16, 0.07), 0.7, 0.4, 0.85, 4.0)
teal = S("teal", (0.055, 0.29, 0.27), (0.25, 0.10, 0.04), 0.75, 0.55, 0.0, 3.0)
yellow = S("yellow", (0.62, 0.36, 0.035), (0.24, 0.10, 0.04), 0.75, 0.55, 0.0, 3.0)
red = S("red", (0.50, 0.065, 0.035), (0.20, 0.085, 0.04), 0.7, 0.55, 0.0, 3.0)
wood = S("wood", (0.36, 0.235, 0.13), (0.19, 0.12, 0.07), 0.8, 0.85, 0.0, 3.0, (0.35, 5.0, 5.0))
old_wood = S("old_wood", (0.27, 0.235, 0.195), (0.15, 0.125, 0.10), 0.9, 0.9, 0.0, 3.0, (0.35, 5.0, 5.0))
bone = S("bone", (0.66, 0.60, 0.48), (0.42, 0.34, 0.22), 0.6, 0.6, 0.0, 5.0)
apple = S("apple", (0.60, 0.46, 0.22), (0.42, 0.10, 0.04), 0.85, 0.6, 0.0, 3.0)
paper = S("paper", (0.66, 0.63, 0.55), (0.45, 0.39, 0.29), 0.7, 0.9, 0.0, 3.0, bump=0.05)
card = S("card", (0.40, 0.27, 0.155), (0.25, 0.165, 0.09), 0.7, 0.9, 0.0, 3.0, bump=0.05)

for kit in pieces.KITS:
    for me, scale in pieces.kit_parts(kit):
        lay("junk", me, scale, 3, 2 if not quick else 1)
log("kits: %d pictures" % len(things))
for mat, teeth, hole, thick, size in ((rust, 12, 0.30, 0.22, 0.42), (steel, 16, 0.22, 0.20, 0.34), (dark, 9, 0.34, 0.30, 0.30), (brass, 20, 0.45, 0.16, 0.26), (yellow, 10, 0.28, 0.26, 0.50)):
    lay("junk", *pieces.cog(teeth, hole, thick, mat, size), poses=1, turns_each=3, only=UP, lean=0.35, sink=(0.05, 0.35))
for mat, size in ((steel, 0.19), (rust, 0.25), (dark, 0.16), (brass, 0.15)):
    lay("bits", *pieces.nut(mat, size), poses=2, turns_each=2)
for mat, size in ((steel, 0.17), (rust, 0.21), (dark, 0.14)):
    lay("bits", *pieces.bolt(mat, size), poses=1, turns_each=4)
for mat, size in ((red, 0.12), (yellow, 0.11), (teal, 0.12), (steel, 0.11)):
    lay("bits", *pieces.cap(mat, size), poses=2, turns_each=2)
bend = [(0, 0, 0), (1.2, 0, 0), (1.9, 0.12, 0), (2.3, 0.45, 0), (2.42, 0.95, 0), (2.42, 1.9, 0)]
for mat, path, r, size in ((rust, [(0, 0, 0), (1, 0, 0), (2, 0, 0), (3.2, 0, 0)], 0.30, 0.42), (teal, bend, 0.26, 0.42), (dark, bend, 0.30, 0.34), (steel, [(0, 0, 0), (1, 0, 0), (2.4, 0, 0)], 0.24, 0.40)):
    lay("junk", *pieces.pipe(path, r, mat, size), poses=1, turns_each=4)
lay("junk", *pieces.girder(rust, 0.36), poses=2, turns_each=3)
lay("junk", *pieces.girder(yellow, 0.30, 3.0), poses=1, turns_each=3)
for i in range(6):
    lay("junk", *pieces.plank(rng, wood if i % 2 else old_wood, 1.0, rng.uniform(1.1, 1.9)), poses=1, turns_each=2, only=UP, lean=0.05)
for size in (0.34, 0.27):
    lay("bits", *pieces.fishbone(bone, size), poses=1, turns_each=4, only=UP, sink=(0.0, 0.05))
lay("bits", *pieces.core(apple, 0.20), poses=1, turns_each=4)
for i in range(5):
    lay("bits", *pieces.sheet(rng, paper if i < 3 else card, rng.uniform(0.55, 0.9), 0.55), poses=1, turns_each=2, only=UP, sink=(0.0, 0.05))
log("with what is made from numbers: %d pictures" % len(things))
STONE = [(0.30, 0.245, 0.19), (0.235, 0.19, 0.15), (0.355, 0.30, 0.235), (0.27, 0.175, 0.115), (0.215, 0.19, 0.17)]
flat = {"poses": 1, "turns_each": 1, "only": UP, "sink": (0.0, 0.0), "lean": 0.0}
for i in range(14):
    lay("stone", pieces.body("stone", [pieces.stone(rng, 0.10 + 0.30 * (i / 13.0) ** 1.6, STONE[i % 5])], 0.85, True), **flat)
for i in range(6):
    lay("gravel", pieces.body("gravel", pieces.gravel(rng, 26, 0.34, 0.085, STONE), 0.85), **flat)
for i in range(12):
    tall = 0.30 + 0.035 * i
    lay("tuft", pieces.body("tuft", [pieces.tuft(rng, 60 + 9 * i, tall, 0.05 + 0.012 * i)]), **flat)
for i in range(5):
    lay("clover", pieces.body("clover", pieces.clover(rng, 60 + 25 * i, 0.20 + 0.05 * i)), **flat)
for i in range(6):
    parts = [pieces.tuft(rng, 40, 0.26, 0.08)]
    look = [((0.72, 0.66, 0.52), (0.55, 0.30, 0.02), 9), ((0.66, 0.42, 0.02), (0.50, 0.22, 0.01), 12), ((0.42, 0.20, 0.50), (0.55, 0.40, 0.04), 8)][i % 3]
    for _ in range(rng.integers(3, 7)):
        a, r = rng.random() * 6.283, rng.uniform(0.02, 0.24)
        parts += pieces.flower(rng, (math.cos(a) * r, 0.0, math.sin(a) * r), rng.uniform(0.22, 0.46), look[2], look[0], look[1])
    lay("flower", pieces.body("flower", parts), **flat)
for i in range(4):
    lay("leaves", pieces.body("leaves", pieces.leaves(rng, 7 + 6 * i, 0.22 + 0.07 * i)), **flat)
log("with stones and weeds: %d pictures" % len(things))

# --- The field ----------------------------------------------------------------------

sp, cp = math.sin(PITCH), math.cos(PITCH)
# Where the picture of a thing ends, seen by the camera (x right, v up the
# picture, in metres): the thing itself and its shadow on the ground.
throw = np.array([-to_sun[0], to_sun[2]]) / to_sun[1]  # Shadow per metre of height: x, and y away from the viewer.
for t in things:
    lo, hi, tall = t["lo"], t["hi"], t["hi"][2] + t["lift"]
    x0 = min(lo[0], lo[0] + throw[0] * tall) - 0.16
    x1 = max(hi[0], hi[0] + throw[0] * tall) + 0.16
    y0 = min(lo[1], lo[1] + throw[1] * tall) - 0.20
    y1 = hi[1] + 0.20
    t["box"] = (x0, x1, y0 * sp, max(y1 * sp, hi[1] * sp + tall * cp + 0.10))
# Rows of about the same height, so that little room is lost.
order = sorted(range(len(things)), key=lambda i: things[i]["box"][3] - things[i]["box"][2])
field_w = 48.0
x, row_v, row_h = 0.0, 0.0, 0.0
gap = 0.45
for i in order:
    x0, x1, v0, v1 = things[i]["box"]
    if x + (x1 - x0) + gap > field_w:
        row_v += row_h + gap
        x, row_h = 0.0, 0.0
    things[i]["at"] = (x - x0 + gap * 0.5, row_v - v0 + gap * 0.5)
    x += x1 - x0 + gap
    row_h = max(row_h, v1 - v0)
field_h = row_v + row_h + gap
for t in things:
    o = bpy.data.objects.new(t["kind"], t["me"])
    X, V = t["at"]
    o.matrix_world = Matrix.Translation((X, V / sp, t["lift"])) @ t["turn"].to_matrix().to_4x4() @ Matrix.Scale(t["scale"], 4)
    scene.collection.objects.link(o)
    t["o"] = o
FLOOR = 0.17
ground = bpy.data.meshes.new("floor")
ground.from_pydata([(-200, -200, 0), (300, -200, 0), (300, 300, 0), (-200, 300, 0)], [], [(0, 1, 2, 3)])
ground.materials.append(matte("floor", None, (FLOOR, FLOOR, FLOOR)))
floor = bpy.data.objects.new("floor", ground)
scene.collection.objects.link(floor)
cam = bpy.data.cameras.new("eye")
cam.type = "ORTHO"
cam.clip_end = 600.0
eye = bpy.data.objects.new("eye", cam)
scene.collection.objects.link(eye)
W, H = int(field_w * sharp), int(math.ceil(field_h * sharp))
cam.ortho_scale = max(W, H) / sharp
mid = np.array([W / sharp * 0.5, H / sharp * 0.5 / sp, 0.0])
eye.location = tuple(mid + 200.0 * np.array([0.0, -cp, sp]))
eye.rotation_euler = (math.pi / 2 - PITCH, 0.0, 0.0)
scene.camera = eye
scene.render.resolution_x, scene.render.resolution_y = W, H
scene.render.resolution_percentage = 100
log("field: %.1f x %.1f m, %d x %d pixels" % (field_w, field_h, W, H))

white, full = sky_on_white(to_sun), SUN * to_sun[1]
luma = np.array([0.3, 0.55, 0.15])
spp = 64 if quick else 320


def light(sunny):
    sun.hide_render = not sunny
    sky.inputs["Strength"].default_value = 0.0 if sunny else 1.0


floor.visible_camera = False
light(False)
dull = shoot(scene, os.path.join(OUT, "p1.exr"), spp, True)
light(True)
bright = shoot(scene, os.path.join(OUT, "p2.exr"), spp, True)
floor.visible_camera = True
for t in things:
    t["o"].visible_camera = False
light(False)
open_ = shoot(scene, os.path.join(OUT, "p3.exr"), spp)[..., :3] @ luma / (FLOOR * (white @ luma))
light(True)
left = shoot(scene, os.path.join(OUT, "p4.exr"), spp)[..., :3] @ luma / (FLOOR * (full @ luma))
for i in range(1, 5):
    os.remove(os.path.join(OUT, "p%d.exr" % i))
log("drawn")

cover = np.clip(dull[..., 3], 0.0, 1.0)
own = dull[..., :3] / white / np.maximum(cover, 1e-3)[..., None]
share = np.clip((bright[..., :3] / SUN @ luma) / np.maximum(dull[..., :3] / white @ luma, 1e-4), 0.0, SUN_RANGE)
open_, left = np.clip(open_, 0.0, 1.0), np.clip(left, 0.0, 1.0)
light_r = (share * cover + left * to_sun[1] * (1.0 - cover)) / SUN_RANGE
light_g = cover + open_ * (1.0 - cover)
weight = 1.0 - (1.0 - cover) * np.minimum(open_, left)

# --- Cutting and packing ----------------------------------------------------------------

cuts = []
for t in things:
    x0, x1, v0, v1 = t["box"]
    X, V = t["at"]
    a, b = int((X + x0 - 0.1) * sharp), int((X + x1 + 0.1) * sharp)
    c, d = int(H - (V + v1 + 0.1) * sharp), int(H - (V + v0 - 0.1) * sharp)
    a, b, c, d = max(a, 0), min(b, W), max(c, 0), min(d, H)
    seen = weight[c:d, a:b] > 0.045
    ys, xs = np.nonzero(seen.any(axis=1))[0], np.nonzero(seen.any(axis=0))[0]
    if len(ys) == 0:
        raise SystemExit("nothing to see of a %s" % t["kind"])
    a, b, c, d = a + xs[0], a + xs[-1] + 1, c + ys[0], c + ys[-1] + 1
    cuts.append((t, a, b, c, d))
pad = 2
cuts.sort(key=lambda q: -(q[4] - q[3]))
spots, px, py, tall = [], 0, 0, 0
for t, a, b, c, d in cuts:
    w, h = (b - a + pad * 2 + 3) // 4 * 4, (d - c + pad * 2 + 3) // 4 * 4
    if px + w > width:
        px, py, tall = 0, py + tall, 0
    spots.append((px, py, w, h))
    px += w
    tall = max(tall, h)
height = (py + tall + 3) // 4 * 4
one, two = np.zeros((height, width, 4), np.float32), np.zeros((height, width, 3), np.float32)
one[..., :3] = 0.1
two[..., 0], two[..., 1] = to_sun[1] / SUN_RANGE, 1.0
out = []
for (t, a, b, c, d), (px, py, w, h) in zip(cuts, spots):
    y0, y1, x0, x1 = c, d, a, b
    ox, oy = px + (w - (b - a)) // 2, py + (h - (d - c)) // 2
    rgb, al = own[c:d, a:b].copy(), cover[c:d, a:b]
    # What the thing does to the light around it ends at the picture's edge.
    ey = np.minimum(np.arange(d - c), np.arange(d - c)[::-1])
    ex = np.minimum(np.arange(b - a), np.arange(b - a)[::-1])
    fade = np.clip(np.minimum(ey[:, None], ex[None, :]) / (0.07 * sharp), 0.0, 1.0)
    fade = np.maximum(fade, al)
    # Colour bleeds outwards under the clear part, so no dark rim shows.
    known = al > 0.35
    rgb[~known] = 0.0
    know = known.astype(np.float32)
    for _ in range(10):
        s, n = np.zeros_like(rgb), np.zeros_like(know)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            s += np.roll(rgb * know[..., None], (dy, dx), axis=(0, 1))
            n += np.roll(know, (dy, dx), axis=(0, 1))
        fill = (know < 0.5) & (n > 0)
        rgb[fill] = s[fill] / n[fill][:, None]
        know[fill] = 1.0
    if known.any():
        rgb[know < 0.5] = rgb[known].mean(axis=0)
    one[oy:oy + d - c, ox:ox + b - a, :3] = to_srgb(rgb)
    one[oy:oy + d - c, ox:ox + b - a, 3] = al
    two[oy:oy + d - c, ox:ox + b - a, 0] = light_r[c:d, a:b] * fade + to_sun[1] / SUN_RANGE * (1.0 - fade)
    two[oy:oy + d - c, ox:ox + b - a, 1] = light_g[c:d, a:b] * fade + 1.0 - fade
    X, V = t["at"]
    # The rectangle in metres on the ground around the thing's own middle.
    left_m = (a - (ox - px)) / sharp - X
    top_m = (H - (c - (oy - py))) / sharp - V
    out.append({"kind": t["kind"], "uv": [int(px), int(py), int(w), int(h)], "x": float(left_m), "z": float(-top_m / sp), "w": float(w / sharp), "d": float(h / sharp / sp),
                "wide": float(max(t["hi"][0] - t["lo"][0], t["hi"][1] - t["lo"][1])), "tall": float(t["hi"][2] + t["lift"])})
save_png(os.path.join(OUT, "pieces.png"), np.concatenate([as_bytes(one[..., :3]), as_bytes(one[..., 3:])], axis=-1))
save_png(os.path.join(OUT, "pieces_light.png"), as_bytes(two))
json.dump({"sharp": sharp, "size": [int(width), int(height)], "pieces": out}, open(os.path.join(OUT, "pieces.json"), "w"))

# A look at all of them in full light on brown ground.
base = np.array([0.128, 0.085, 0.054])
lin = np.where(one[..., :3] < 0.04045, one[..., :3] / 12.92, ((one[..., :3] + 0.055) / 1.055) ** 2.4)
s = two[..., :1] * SUN_RANGE
lit = lin * (white + SUN * s) * one[..., 3:] + base * (white * two[..., 1:2] + SUN * s) * (1.0 - one[..., 3:])
save_png(os.path.join(OUT, "pieces_look.png"), as_bytes(show(lit)))
kinds = {}
for p in out:
    kinds[p["kind"]] = kinds.get(p["kind"], 0) + 1
log("%d pictures in %d x %d pixels: %s" % (len(out), width, height, kinds))
log("DONE")
