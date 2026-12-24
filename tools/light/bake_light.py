"""Works out the soft light of a yard: sky and light thrown back by things.

    godot --headless --path game --quit-after 3 --script res://tools/dump_yard.gd
    blender -b --python-exit-code 1 -P tools/light/bake_light.py -- [MAP] [--quick | --pack]
    godot --headless --path game --quit-after 3 --script res://tools/pack_light.gd

Nothing big in a yard ever moves, so the slow part of its light is worked out
once, here, with Blender's path tracer, and the game only looks it up. This
is the light for everything that stands or walks in the yard; the ground has
its light painted in already (see bake_tiles.py). The sun itself and the
shadows it casts are not part of it: the game works those out per picture.
`--pack` only does the last step again, from the results that are there.
What this writes to build/light/MAP:

  air.npy      how much soft light reaches each spot of the air above the
               ground, in cells: colour (3), which way it comes from (3) and
               how much open sky there is (1)
  around.npy   what a shiny thing in the middle of the yard mirrors: the yard
               and the sky all around, as a map of the world (height x width x 3)
  light.json   sizes and places of the two, and the strength of the sun
  *.bin        the first two as the bytes the game loads

All light is linear. A value of 1 on a white surface shows as white.
"""

import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sun_sky import ROOT, SUN, TURN, add_sun_and_sky, as_bytes, log, make_mesh, matte, picture, smooth, start_cycles, turned

# Average colours of the ground, for the light it throws back.
DIRT = np.array([0.215, 0.150, 0.098])
JUNK = np.array([0.105, 0.085, 0.070])
WEEDS = np.array([0.110, 0.130, 0.050])
ROAD = np.array([0.330, 0.255, 0.165])
SLABS = np.array([0.250, 0.235, 0.210])

# Metres per cell of the air.
CELL = np.array([1.5, 1.25, 1.5])
# The part of the world the cells fill: this much beyond the playing field,
# and from below the ground up to above the roofs.
AIR_MARGIN = 26.0
AIR_FLOOR = -0.6
AIR_LAYERS = 13

# The brightest light the bytes for the game can hold, for the air and for
# what is mirrored. (Kept in the shader as well: yard_light.gdshaderinc.)
AIR_RANGE = 1.5
AROUND_RANGE = 3.0
# Edge of the mirrored surroundings in pixels, one square for each of the six
# sides. Every level half the size is blurred for a rougher surface; from
# level AROUND_STEPS on for the roughest.
AROUND_EDGE = 128
AROUND_STEPS = 5

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
quick = "--quick" in args
names = [a for a in args if not a.startswith("--")]
MAP = names[0] if names else "duel_yard"
DIR = os.path.join(ROOT, "build", "light", MAP)

yard = json.load(open(os.path.join(DIR, "yard.json"), encoding="utf-8"))
size = yard["size"]
play = yard["play_half"]
to_sun = np.array(yard["to_sun"])

def pack():
    """Turns the results into the bytes the game loads."""
    air = np.load(os.path.join(DIR, "air.npy"))
    # x runs fastest, then z, then the layers from the ground up.
    light = np.concatenate([np.sqrt(np.clip(air[..., 0:3] / AIR_RANGE, 0.0, 1.0)), air[..., 6:7]], axis=-1)
    as_bytes(light).tofile(os.path.join(DIR, "air_light.bin"))
    way = np.concatenate([air[..., 3:6] * 0.5 + 0.5, np.ones(air.shape[:3] + (1,), np.float32)], axis=-1)
    as_bytes(way).tofile(os.path.join(DIR, "air_way.bin"))

    env = np.load(os.path.join(DIR, "around.npy")).astype(np.float64)
    levels = [env]
    while levels[-1].shape[0] > 8:
        e = levels[-1]
        levels.append((e[0::2, 0::2] + e[1::2, 0::2] + e[0::2, 1::2] + e[1::2, 1::2]) * 0.25)

    def look(d, level):
        e = levels[min(level, len(levels) - 1)]
        h, w = e.shape[:2]
        x = (np.arctan2(d[..., 0], -d[..., 2]) / (2.0 * math.pi) + 0.5) * w - 0.5
        y = (0.5 - np.arcsin(np.clip(d[..., 1], -1.0, 1.0)) / math.pi) * h - 0.5
        x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
        fx, fy = (x - x0)[..., None], (y - y0)[..., None]
        ya, yb = np.clip(y0, 0, h - 1), np.clip(y0 + 1, 0, h - 1)
        xa, xb = x0 % w, (x0 + 1) % w
        return (e[ya, xa] * (1 - fx) + e[ya, xb] * fx) * (1 - fy) + (e[yb, xa] * (1 - fx) + e[yb, xb] * fx) * fy

    out = bytearray()
    for face in range(6):
        edge, level = AROUND_EDGE, 0
        while edge >= 1:
            t, u = np.meshgrid((np.arange(edge) + 0.5) / edge * 2.0 - 1.0, (np.arange(edge) + 0.5) / edge * 2.0 - 1.0, indexing="ij")
            one = np.ones_like(t)
            d = np.stack([(one, -t, -u), (-one, -t, u), (u, one, t), (u, -one, -t), (u, -t, one), (-u, -t, -one)][face], axis=-1)
            d /= np.linalg.norm(d, axis=-1, keepdims=True)
            rough = min(level / float(AROUND_STEPS), 1.0)
            if level == 0:
                c = look(d, 1 if env.shape[0] > AROUND_EDGE * 2 else 0)
            else:
                # The mirror directions of a rough surface, weighted as they
                # count (the usual GGX spread).
                k = 256
                i = np.arange(k)
                r1 = (i + 0.5) / k
                bits = i.astype(np.uint32)
                bits = ((bits & 0x55555555) << 1) | ((bits & 0xAAAAAAAA) >> 1)
                bits = ((bits & 0x33333333) << 2) | ((bits & 0xCCCCCCCC) >> 2)
                bits = ((bits & 0x0F0F0F0F) << 4) | ((bits & 0xF0F0F0F0) >> 4)
                bits = ((bits & 0x00FF00FF) << 8) | ((bits & 0xFF00FF00) >> 8)
                bits = ((bits << 16) | (bits >> 16)).astype(np.uint32)
                r2 = bits / 4294967296.0
                a = rough * rough
                cos_h = np.sqrt((1.0 - r2) / (1.0 + (a * a - 1.0) * r2))
                sin_h = np.sqrt(1.0 - cos_h * cos_h)
                phi = 2.0 * math.pi * r1
                up = np.where(np.abs(d[..., 1:2]) < 0.99, np.array([0.0, 1.0, 0.0]), np.array([1.0, 0.0, 0.0]))
                tx = np.cross(up, d)
                tx /= np.linalg.norm(tx, axis=-1, keepdims=True)
                ty = np.cross(d, tx)
                total = np.zeros(d.shape)
                weight = np.zeros(d.shape[:2] + (1,))
                for j in range(k):
                    h = tx * (sin_h[j] * math.cos(phi[j])) + ty * (sin_h[j] * math.sin(phi[j])) + d * cos_h[j]
                    dh = (d * h).sum(axis=-1, keepdims=True)
                    l = 2.0 * dh * h - d
                    nl = (l * d).sum(axis=-1, keepdims=True)
                    w = np.maximum(nl, 0.0)
                    total += look(l, 2 + level // 2) * w
                    weight += w
                c = total / np.maximum(weight, 1e-6)
            c = np.concatenate([np.sqrt(np.clip(c / AROUND_RANGE, 0.0, 1.0)), np.ones(c.shape[:2] + (1,))], axis=-1)
            out += as_bytes(c).tobytes()
            edge //= 2
            level += 1
    open(os.path.join(DIR, "around.bin"), "wb").write(bytes(out))
    log("packed: air %d + %d bytes, surroundings %d bytes" % (light.size, way.size, len(out)))


if "--pack" in args:
    pack()
    sys.exit(0)

scene = start_cycles()

# --- The yard -----------------------------------------------------------------

meshes = {}
for model in yard["models"]:
    raw = open(os.path.join(DIR, model + ".bin"), "rb").read()
    nv, ni = np.frombuffer(raw, np.uint32, 2)
    at = 8
    verts = np.frombuffer(raw, np.float32, nv * 3, at).reshape(-1, 3)
    at += int(nv) * 12
    uvs = np.frombuffer(raw, np.float32, nv * 2, at).reshape(-1, 2)
    at += int(nv) * 8
    indices = np.frombuffer(raw, np.int32, ni, at)
    me = make_mesh(model, verts, indices, uvs)
    path = os.path.join(ROOT, "build", "bake", model, "color.png")
    image = bpy.data.images.load(path)
    image.alpha_mode = "NONE"
    me.materials.append(matte(model, image))
    meshes[model] = me
for i, place in enumerate(yard["places"]):
    a = place["at"]
    m = Matrix(((a[0], a[3], a[6], a[9]), (a[1], a[4], a[7], a[10]), (a[2], a[5], a[8], a[11]), (0, 0, 0, 1)))
    o = bpy.data.objects.new("%s_%d" % (place["model"], i), meshes[place["model"]])
    scene.collection.objects.link(o)
    o.matrix_world = TURN @ m @ TURN.inverted()
log("%d things placed" % len(yard["places"]))


# The ground: its real shape, and roughly its colours.
gx, gz = yard["grid"]
cell = yard["cell"]
heights = np.fromfile(os.path.join(DIR, "heights.bin"), np.float32).reshape(gz, gx)
xs = -size[0] * 0.5 + np.arange(gx) * cell
zs = -size[1] * 0.5 + np.arange(gz) * cell
gxx, gzz = np.meshgrid(xs, zs)
gverts = np.stack([gxx, heights, gzz], axis=-1).reshape(-1, 3)
guvs = np.stack([gxx / size[0] + 0.5, gzz / size[1] + 0.5], axis=-1).reshape(-1, 2)
i00 = (np.arange(gz - 1)[:, None] * gx + np.arange(gx - 1)[None, :]).ravel()
gidx = np.stack([i00, i00 + 1, i00 + gx + 1, i00, i00 + gx + 1, i00 + gx], axis=-1).ravel()
ctrl = picture(os.path.join(ROOT, "game", "maps", MAP + "_ctrl.png"))
sect = picture(os.path.join(ROOT, "game", "maps", MAP + "_sectors.png"))
gc = np.broadcast_to(DIRT, ctrl.shape[:2] + (3,)).copy()


def lay(over, amount):
    global gc
    gc = gc * (1.0 - amount[..., None]) + over * amount[..., None]


litter = sect[..., 2]
if litter.shape != ctrl.shape[:2]:
    ry = (np.arange(ctrl.shape[0]) * litter.shape[0] // ctrl.shape[0])
    rx = (np.arange(ctrl.shape[1]) * litter.shape[1] // ctrl.shape[1])
    litter = litter[ry][:, rx]
lay(JUNK, smooth(0.30, 0.62, litter))
lay(WEEDS, smooth(0.15, 0.7, ctrl[..., 2]))
lay(ROAD, smooth(0.40, 0.60, ctrl[..., 0]))
lay(SLABS, smooth(0.35, 0.65, ctrl[..., 1]))
gimg = bpy.data.images.new("ground_colour", gc.shape[1], gc.shape[0], float_buffer=True)
gimg.colorspace_settings.name = "Non-Color"
gimg.pixels.foreach_set(np.concatenate([gc, np.ones(gc.shape[:2] + (1,))], axis=-1)[::-1].astype(np.float32).ravel())
ground_mesh = make_mesh("ground", gverts, gidx, guvs)
ground_mat = matte("ground", gimg)
ground_mesh.materials.append(ground_mat)
ground = bpy.data.objects.new("ground", ground_mesh)
scene.collection.objects.link(ground)
for p in ground_mesh.polygons:
    p.use_smooth = True
# Level ground all around, lower than the deepest dip, so that nothing shines
# from below.
far = 900.0
deep = float(heights.min()) - 0.1
fverts = np.array([[-far, deep, -far], [far, deep, -far], [far, deep, far], [-far, deep, far]], np.float32)
fmesh = make_mesh("far", fverts, np.array([0, 1, 2, 0, 2, 3]))
fmesh.materials.append(matte("far", None, tuple(JUNK)))
scene.collection.objects.link(bpy.data.objects.new("far", fmesh))

# --- Sun and sky ---------------------------------------------------------------

sun, _ = add_sun_and_sky(scene, to_sun)
log("sky painted")


def bake_soft(obj, target, samples):
    """Runs `target` for light thrown back and for the open sky, and returns
    the two results of `target`'s reader."""
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    scene.cycles.samples = samples
    out = []
    for passes, sun_on in (({"INDIRECT"}, True), ({"DIRECT"}, False)):
        sun.hide_render = not sun_on
        out.append(target(passes))
    sun.hide_render = False
    return out


# --- The air's light -----------------------------------------------------------

nx = int(math.ceil((play[0] + AIR_MARGIN) * 2.0 / CELL[0]))
nz = int(math.ceil((play[1] + AIR_MARGIN) * 2.0 / CELL[2]))
ny = AIR_LAYERS
origin = np.array([-nx * CELL[0] * 0.5, AIR_FLOOR, -nz * CELL[2] * 0.5])
cx = origin[0] + (np.arange(nx) + 0.5) * CELL[0]
cy = origin[1] + (np.arange(ny) + 0.5) * CELL[1]
cz = origin[2] + (np.arange(nz) + 0.5) * CELL[2]
yy, zz, xx = np.meshgrid(cy, cz, cx, indexing="ij")
spots = np.stack([xx, yy, zz], axis=-1).reshape(-1, 3)
count = len(spots)

# Which spots lie inside something or under the ground: a ray from there
# meets the back of a surface first.
deps = bpy.context.evaluated_depsgraph_get()
inside = np.zeros(count, bool)
bspots = turned(spots)
probes = [Vector((0.05, 0.03, 1.0)).normalized(), Vector((0.9, 0.35, 0.25)).normalized(), Vector((-0.7, -0.6, 0.35)).normalized()]
ground_at = np.empty(count)
fx = np.clip((spots[:, 0] - xs[0]) / cell, 0, gx - 1.001)
fz = np.clip((spots[:, 2] - zs[0]) / cell, 0, gz - 1.001)
ix, iz = fx.astype(int), fz.astype(int)
tx, tz = fx - ix, fz - iz
ground_at = (heights[iz, ix] * (1 - tx) + heights[iz, ix + 1] * tx) * (1 - tz) + (heights[iz + 1, ix] * (1 - tx) + heights[iz + 1, ix + 1] * tx) * tz
under = spots[:, 1] < ground_at + 0.05
for i in range(count):
    if under[i]:
        inside[i] = True
        continue
    votes = 0
    p = Vector(bspots[i])
    for k, d in enumerate(probes):
        hit, _, normal, _, _, _ = scene.ray_cast(deps, p, d, distance=40.0)
        if hit and normal.dot(d) > 0.0:
            votes += 1
        if k == 0 and not hit:
            break  # Nothing overhead: out in the open.
    inside[i] = votes >= 2
log("air: %d x %d x %d cells, %.1f %% inside something" % (nx, ny, nz, inside.mean() * 100.0))

# One speck of a triangle per spot and direction; the light that reaches it
# is stored at its corners. The specks themselves are invisible to light.
axes = np.array([[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]], float)
use = np.nonzero(~inside)[0]
speck = 0.01
corners = np.empty((len(use), 6, 3, 3), np.float32)
for a, n in enumerate(axes):
    t = np.array([0.0, 1.0, 0.0]) if abs(n[1]) < 0.5 else np.array([1.0, 0.0, 0.0])
    b = np.cross(n, t)
    for k in range(3):
        ang = k * 2.0 * math.pi / 3.0
        corners[:, a, k] = spots[use] + speck * (math.cos(ang) * t + math.sin(ang) * b)
cverts = corners.reshape(-1, 3)
cidx = np.arange(len(cverts), dtype=np.int32).reshape(-1, 3)
air_mesh = make_mesh("air", cverts, cidx.ravel())
# Make sure each speck faces the way it is meant to.
normals = np.empty(len(air_mesh.polygons) * 3, np.float32)
air_mesh.polygons.foreach_get("normal", normals)
want = np.tile(turned(axes), (len(use), 1))
agree = (normals.reshape(-1, 3) * want).sum(axis=1)
if agree.mean() < 0.0:
    air_mesh.flip_normals()
air_mesh.materials.append(matte("air", None, (1.0, 1.0, 1.0)))
air_mesh.color_attributes.new("light", "FLOAT_COLOR", "CORNER")
air_mesh.color_attributes.active_color = air_mesh.color_attributes["light"]
air = bpy.data.objects.new("air", air_mesh)
scene.collection.objects.link(air)
# One flag stays on: Cycles drops a thing that no ray at all can see, and
# there is no smoke here that could send rays of this last kind.
for flag in ("visible_camera", "visible_diffuse", "visible_glossy", "visible_transmission", "visible_shadow"):
    setattr(air, flag, False)
loops = len(air_mesh.loops)
flipped = agree.mean() < 0.0


def air_target(passes):
    bpy.ops.object.bake(type="DIFFUSE", pass_filter=passes, target="VERTEX_COLORS")
    buf = np.empty(loops * 4, np.float32)
    air_mesh.color_attributes["light"].data.foreach_get("color", buf)
    return buf.reshape(len(use), 6, 3, 4)[..., :3].mean(axis=2)


thrown, open_sky = bake_soft(air, air_target, 32 if quick else 256)
soft = thrown + open_sky
LUMA = np.array([0.3, 0.55, 0.15])
level = soft.mean(axis=1)
lum = soft @ LUMA
mean = np.maximum(lum.mean(axis=1), 1e-4)
way = np.stack([(lum[:, 0] - lum[:, 1]), (lum[:, 2] - lum[:, 3]), (lum[:, 4] - lum[:, 5])], axis=-1) * 0.5 / mean[:, None]
sees = (open_sky @ LUMA).mean(axis=1)
sky_free = float(np.percentile(sees, 98))
full = np.zeros((count, 7), np.float32)
full[use, 0:3] = level
full[use, 3:6] = np.clip(way, -1.0, 1.0)
full[use, 6] = np.clip(sees / sky_free, 0.0, 1.0)
grid = full.reshape(ny, nz, nx, 7)
# Spots inside things take over what their neighbours have, so that the
# light does not fade towards a wall.
known = (~inside).reshape(ny, nz, nx).astype(np.float32)
for _ in range(6):
    total = np.zeros_like(grid)
    weight = np.zeros_like(known)
    for axis in range(3):
        for step in (-1, 1):
            shifted = np.roll(grid * known[..., None], step, axis=axis)
            seen = np.roll(known, step, axis=axis)
            edge = [slice(None)] * 3
            edge[axis] = 0 if step == 1 else -1
            shifted[tuple(edge)] = 0.0
            seen[tuple(edge)] = 0.0
            total += shifted
            weight += seen
    fill = (known < 0.5) & (weight > 0.0)
    grid[fill] = total[fill] / weight[fill][:, None]
    known[fill] = 1.0
np.save(os.path.join(DIR, "air.npy"), grid.astype(np.float32))
bpy.data.objects.remove(air)
log("air: brightest %.3f, middle %.3f, %d spots measured" % (float(level.max()), float(np.median(level)), len(use)))

# --- What shiny things mirror ----------------------------------------------------

cam = bpy.data.cameras.new("eye")
cam.type = "PANO"
cam.panorama_type = "EQUIRECTANGULAR"
eye = bpy.data.objects.new("eye", cam)
scene.collection.objects.link(eye)
eye.location = (0.0, 0.0, 7.0)
# What stands right in front of the eye would show in everything that shines.
for o in list(scene.collection.objects):
    if o.type == "MESH" and o.name not in ("ground", "far") and o.location.to_2d().length < 28.0:
        o.hide_render = True
eye.rotation_euler = (math.pi / 2, 0.0, 0.0)
scene.camera = eye
scene.render.resolution_x = 512 if quick else 1024
scene.render.resolution_y = scene.render.resolution_x // 2
scene.cycles.samples = 64 if quick else 256
scene.cycles.use_denoising = True
scene.render.image_settings.file_format = "OPEN_EXR"
scene.render.image_settings.color_mode = "RGB"
scene.view_settings.view_transform = "Raw"
path = os.path.join(DIR, "around.exr")
scene.render.filepath = path
bpy.ops.render.render(write_still=True)
shot = bpy.data.images.load(path)
w, h = shot.size
buf = np.empty(w * h * 4, np.float32)
shot.pixels.foreach_get(buf)
np.save(os.path.join(DIR, "around.npy"), buf.reshape(h, w, 4)[::-1, :, :3].copy())
log("surroundings: %d x %d" % (w, h))

json.dump({
    "map": MAP,
    "sun": SUN.tolist(),
    "to_sun": to_sun.tolist(),
    "air_cells": [nx, ny, nz],
    "air_origin": origin.tolist(),
    "air_cell": CELL.tolist(),
    "around_edge": AROUND_EDGE,
}, open(os.path.join(DIR, "light.json"), "w", encoding="utf-8"), indent=1)
pack()
log("DONE")
