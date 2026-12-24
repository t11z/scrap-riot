"""The loose things that lie about in a yard, one builder for each. What the
generated kits lack is made here from numbers: cogs, nuts, bolts, pipes,
planks, bones, stones, tufts of grass."""

import math
import os

import bpy
import numpy as np

from field import ball, blades, merge, place, rocks, turns
from sun_sky import ROOT, make_mesh, painted

# Pieces of the kits by where they lie in them, seen from above (x to the
# right, y up the picture, both in the kit's own measure), and how they are
# used: how often one turns up, and how high it may stand.
KITS = {
    "kit_metal": 2.5,
    "kit_home": 2.5,
    "kit_street": 3.4,
}
# These stay out: the pad looks like that of a real console, the two crossed
# boards like something else.
SKIP = {("kit_home", 0.335, -0.811), ("kit_street", -0.673, 0.434)}


def kit_parts(kit):
    """The loose pieces of a kit as meshes with the kit's own surface."""
    path = os.path.join(ROOT, "assets", "meshy", kit, "model.glb")
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    body = [o for o in new if o.type == "MESH"][0]
    me = body.data
    n = len(me.vertices)
    co = np.empty(n * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    loops = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", loops)
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    nor = np.empty(len(me.loops) * 3, np.float32)
    me.corner_normals.foreach_get("vector", nor)
    nor = nor.reshape(-1, 3)
    _, same = np.unique(np.round(co * 20000).astype(np.int64), axis=0, return_inverse=True)
    same = same.ravel()
    tri = same[loops].reshape(-1, 3)
    group = np.arange(same.max() + 1)
    while True:
        low = group[tri].min(axis=1)
        old = group.copy()
        for k in range(3):
            np.minimum.at(group, tri[:, k], low)
        group = group[group]
        if (group == old).all():
            break
    of = group[tri[:, 0]]
    out = []
    ids, count = np.unique(of, return_counts=True)
    # Pieces that stand on one another belong together: the crushed can came
    # out as a body and two rings.
    mids = []
    for g in ids:
        p = co[np.unique(loops[(np.nonzero(of == g)[0][:, None] * 3 + np.arange(3)).ravel()])]
        mids.append((p.max(axis=0) + p.min(axis=0))[:2] * 0.5)
    for i in np.argsort(-count):
        for j in range(len(ids)):
            if ids[j] != ids[i] and count[j] <= count[i] and np.hypot(*(mids[i] - mids[j])) < 0.03:
                of[of == ids[j]] = ids[i]
                ids[j] = ids[i]
    ids, count = np.unique(of, return_counts=True)
    for g, c in zip(ids, count):
        if c < 60:
            continue
        faces = np.nonzero(of == g)[0]
        ls = (faces[:, None] * 3 + np.arange(3)).ravel()
        used, idx = np.unique(loops[ls], return_inverse=True)
        p = co[used]
        mid = (p.max(axis=0) + p.min(axis=0)) * 0.5
        if any(k == kit and abs(mid[0] - x) < 0.02 and abs(mid[1] - y) < 0.02 for k, x, y in SKIP):
            continue
        part = bpy.data.meshes.new("%s_%d" % (kit, len(out)))
        part.vertices.add(len(used))
        part.vertices.foreach_set("co", (p - mid).ravel())
        part.loops.add(len(ls))
        part.loops.foreach_set("vertex_index", idx.astype(np.int32).ravel())
        part.polygons.add(len(faces))
        part.polygons.foreach_set("loop_start", np.arange(0, len(ls), 3, dtype=np.int32))
        layer = part.uv_layers.new(name="UVMap")
        layer.data.foreach_set("uv", uv[ls].ravel())
        part.update()
        part.shade_smooth()
        part.normals_split_custom_set(nor[ls].tolist())
        part.materials.append(me.materials[0])
        out.append((part, KITS[kit]))
    for o in new:
        bpy.data.objects.remove(o)
    return out


# --- Surfaces --------------------------------------------------------------------

def surface(name, colour, other, share, rough, metal=0.0, grain=6.0, stretch=(1.0, 1.0, 1.0), bump=0.25):
    """One colour worn through to another in blotches."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    t = mat.node_tree
    t.nodes.clear()
    out = t.nodes.new("ShaderNodeOutputMaterial")
    bsdf = t.nodes.new("ShaderNodeBsdfPrincipled")
    co = t.nodes.new("ShaderNodeTexCoord")
    mp = t.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = stretch
    big = t.nodes.new("ShaderNodeTexNoise")
    big.inputs["Scale"].default_value = grain
    big.inputs["Detail"].default_value = 6.0
    fine = t.nodes.new("ShaderNodeTexNoise")
    fine.inputs["Scale"].default_value = grain * 6.0
    fine.inputs["Detail"].default_value = 4.0
    ramp = t.nodes.new("ShaderNodeMapRange")
    ramp.inputs["From Min"].default_value = 0.62 - share * 0.35
    ramp.inputs["From Max"].default_value = 0.70 - share * 0.35
    mix = t.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs["A"].default_value = (*colour, 1.0)
    mix.inputs["B"].default_value = (*other, 1.0)
    tone = t.nodes.new("ShaderNodeMix")
    tone.data_type = "RGBA"
    tone.blend_type = "MULTIPLY"
    tone.inputs["Factor"].default_value = 1.0
    span = t.nodes.new("ShaderNodeMapRange")
    span.inputs["To Min"].default_value = 0.55
    span.inputs["To Max"].default_value = 1.45
    hill = t.nodes.new("ShaderNodeBump")
    hill.inputs["Strength"].default_value = bump
    hill.inputs["Distance"].default_value = 0.02
    met = t.nodes.new("ShaderNodeMapRange")
    met.inputs["To Min"].default_value = metal
    met.inputs["To Max"].default_value = 0.0
    link = t.links.new
    link(co.outputs["Object"], mp.inputs["Vector"])
    link(mp.outputs[0], big.inputs["Vector"])
    link(mp.outputs[0], fine.inputs["Vector"])
    link(big.outputs[0], ramp.inputs["Value"])
    link(ramp.outputs[0], mix.inputs["Factor"])
    link(fine.outputs[0], span.inputs["Value"])
    link(mix.outputs["Result"], tone.inputs["A"])
    link(span.outputs[0], tone.inputs["B"])
    link(tone.outputs["Result"], bsdf.inputs["Base Color"])
    link(fine.outputs[0], hill.inputs["Height"])
    link(hill.outputs[0], bsdf.inputs["Normal"])
    link(ramp.outputs[0], met.inputs["Value"])
    link(met.outputs[0], bsdf.inputs["Metallic"])
    bsdf.inputs["Roughness"].default_value = rough
    link(bsdf.outputs[0], out.inputs[0])
    return mat


def solid(name, verts, faces, mat, scale=1.0, sharp=True):
    """A piece from corners and faces of any number of sides, edges broken."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in np.asarray(verts, float)], [], [tuple(f) for f in faces])
    me.materials.append(mat)
    me.update()
    if sharp:
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        m = o.modifiers.new("edge", "BEVEL")
        size = max(o.dimensions) if max(o.dimensions) > 0 else 1.0
        m.width = 0.012 * size
        m.segments = 2
        m.limit_method = "ANGLE"
        m.harden_normals = False
        done = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        bpy.data.objects.remove(o)
        me = done
    else:
        me.shade_smooth()
    return me, scale


def prism(outline, height, hole=None):
    """An outline drawn up to a height, with a hole of as many corners."""
    k = len(outline)
    v = [(x, y, 0.0) for x, y in outline] + [(x, y, height) for x, y in outline]
    if hole is None:
        f = [tuple(range(k))[::-1], tuple(range(k, 2 * k))]
        f += [(i, (i + 1) % k, k + (i + 1) % k, k + i) for i in range(k)]
        return v, f
    v += [(x, y, 0.0) for x, y in hole] + [(x, y, height) for x, y in hole]
    f = []
    for i in range(k):
        j = (i + 1) % k
        f += [(i, j, k + j, k + i), (k + i, k + j, 3 * k + j, 3 * k + i), (3 * k + i, 3 * k + j, 2 * k + j, 2 * k + i), (2 * k + i, 2 * k + j, j, i)]
    return v, f


def cog(teeth, hole, thick, mat, size):
    rim, inner = [], []
    for i in range(teeth):
        for part, r in ((0.00, 0.80), (0.22, 0.80), (0.32, 1.0), (0.68, 1.0), (0.78, 0.80)):
            a = (i + part) / teeth * 2.0 * math.pi
            rim.append((math.cos(a) * r, math.sin(a) * r))
            inner.append((math.cos(a) * hole, math.sin(a) * hole))
    v, f = prism(rim, thick, inner)
    return solid("cog", v, f, mat, size)


def nut(mat, size):
    rim, inner = [], []
    for i in range(24):
        a = i / 24.0 * 2.0 * math.pi
        w = math.pi / 3.0
        r = math.cos(w / 2.0) / math.cos((a % w) - w / 2.0)
        rim.append((math.cos(a) * r, math.sin(a) * r))
        inner.append((math.cos(a) * 0.55, math.sin(a) * 0.55))
    v, f = prism(rim, 0.62, inner)
    return solid("nut", v, f, mat, size)


def bolt(mat, size, length=2.6):
    v, f = prism([(math.cos(i * math.pi / 3.0) * 0.62, math.sin(i * math.pi / 3.0) * 0.62) for i in range(6)], 0.42)
    k, turns_ = 14, int(length / 0.09)
    base = len(v)
    for j in range(turns_ + 1):
        r = 0.30 if j % 2 else 0.255
        if j < 5:
            r = 0.27
        for i in range(k):
            a = i / k * 2.0 * math.pi
            v.append((math.cos(a) * r, math.sin(a) * r, 0.42 + j * 0.09))
    for j in range(turns_):
        for i in range(k):
            a, b = base + j * k + i, base + j * k + (i + 1) % k
            f.append((a, b, b + k, a + k))
    f.append(tuple(base + turns_ * k + i for i in range(k)))
    me = solid("bolt", v, f, mat, size)
    return me


def pipe(path, r, mat, size, wall=0.82):
    """A hollow pipe along a line of points, with a collar at both ends."""
    path = np.asarray(path, float)
    k = 18
    rings = []
    ends = [(0, 1.28), (0, 1.28)]
    prev = None
    frames = []
    for i in range(len(path)):
        d = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
        d /= np.linalg.norm(d)
        if prev is None:
            a = np.cross(d, (0.0, 0.0, 1.0)) if abs(d[2]) < 0.9 else np.cross(d, (1.0, 0.0, 0.0))
        else:
            a = prev - d * (prev @ d)
        a /= np.linalg.norm(a)
        prev = a
        frames.append((path[i], a, np.cross(d, a), d))

    def ring(at, along, radius):
        p, a, b, d = at
        return [tuple(p + d * along + (a * math.cos(w) + b * math.sin(w)) * radius) for w in np.arange(k) / k * 2.0 * math.pi]

    first, last = frames[0], frames[-1]
    rings.append(ring(first, 0.05, r * wall))
    rings.append(ring(first, 0.0, r * wall))
    rings.append(ring(first, 0.0, r * 1.30))
    rings.append(ring(first, r * 0.5, r * 1.30))
    rings.append(ring(first, r * 0.5, r))
    for fr in frames[1:-1]:
        rings.append(ring(fr, 0.0, r))
    rings.append(ring(last, -r * 0.5, r))
    rings.append(ring(last, -r * 0.5, r * 1.30))
    rings.append(ring(last, 0.0, r * 1.30))
    rings.append(ring(last, 0.0, r * wall))
    rings.append(ring(last, -0.4, r * wall))
    v = [p for q in rings for p in q]
    f = []
    for j in range(len(rings) - 1):
        for i in range(k):
            a, b = j * k + i, j * k + (i + 1) % k
            f.append((a, b, b + k, a + k))
    f.append(tuple(range(k))[::-1])
    f.append(tuple((len(rings) - 1) * k + i for i in range(k)))
    return solid("pipe", v, f, mat, size)


def girder(mat, size, length=4.0):
    w, h, t = 0.42, 0.5, 0.10
    prof = [(-w, -h), (w, -h), (w, -h + t), (t / 2, -h + t), (t / 2, h - t), (w, h - t), (w, h), (-w, h), (-w, h - t), (-t / 2, h - t), (-t / 2, -h + t), (-w, -h + t)]
    v = [(x, y, 0.0) for x, y in prof] + [(x, y, length + 0.25 * math.sin(i * 2.4)) for i, (x, y) in enumerate(prof)]
    k = len(prof)
    f = [(i, (i + 1) % k, k + (i + 1) % k, k + i) for i in range(k)]
    for s in (0, k):
        q = [(0, 1, 2, 11), (10, 3, 4, 9), (8, 5, 6, 7)]
        f += [tuple(s + i for i in (g[::-1] if s == 0 else g)) for g in q]
    return solid("girder", v, f, mat, size)


def plank(rng, mat, size, length):
    w, t = rng.uniform(0.13, 0.20), rng.uniform(0.035, 0.055)
    n = 9
    left = [(-length / 2 + rng.uniform(-0.10, 0.06), -w + 2 * w * i / (n - 1)) for i in range(n)]
    right = [(length / 2 + rng.uniform(-0.06, 0.10), w - 2 * w * i / (n - 1)) for i in range(n)]
    v, f = prism(left + right, t)
    v = [(x, y, z + 0.03 * math.sin(x * 1.3)) for x, y, z in v]
    return solid("plank", v, f, mat, size)


def cap(mat, size):
    rim, inner = [], []
    for i in range(42):
        a = i / 42.0 * 2.0 * math.pi
        r = 1.0 if i % 2 else 0.92
        rim.append((math.cos(a) * r, math.sin(a) * r))
        inner.append((math.cos(a) * 0.80, math.sin(a) * 0.80))
    k = len(rim)
    v = [(x, y, 0.0) for x, y in rim] + [(x * 0.86, y * 0.86, 0.34) for x, y in inner] + [(x * 0.93, y * 0.93, 0.0) for x, y in rim] + [(x * 0.80, y * 0.80, 0.28) for x, y in inner]
    f = [tuple(range(k, 2 * k)), tuple(range(3 * k, 4 * k))[::-1]]
    for i in range(k):
        j = (i + 1) % k
        f += [(i, j, k + j, k + i), (2 * k + j, 2 * k + i, 3 * k + i, 3 * k + j), (j, i, 2 * k + i, 2 * k + j)]
    return solid("cap", v, f, mat, size, sharp=False)


def strands(lines, mat, size, name, k=8):
    """Round bars along lines: [(points, radius or radii), ...]."""
    v, f = [], []
    for path, r in lines:
        path = np.asarray(path, float)
        base = len(v)
        for i, p in enumerate(path):
            d = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
            d /= np.linalg.norm(d)
            a = np.cross(d, (0.0, 0.0, 1.0)) if abs(d[2]) < 0.9 else np.cross(d, (1.0, 0.0, 0.0))
            a /= np.linalg.norm(a)
            b = np.cross(d, a)
            rr = r[i] if hasattr(r, "__len__") else r
            for w in np.arange(k) / k * 2.0 * math.pi:
                v.append(tuple(p + (a * math.cos(w) + b * math.sin(w)) * rr))
        for j in range(len(path) - 1):
            for i in range(k):
                a, b = base + j * k + i, base + j * k + (i + 1) % k
                f.append((a, b, b + k, a + k))
        f.append(tuple(base + i for i in range(k))[::-1])
        f.append(tuple(base + (len(path) - 1) * k + i for i in range(k)))
    return solid(name, v, f, mat, size, sharp=False)


def fishbone(mat, size):
    lines = [([(x, 0.0, 0.10 + 0.03 * math.sin(x * 3)) for x in np.linspace(-1.0, 1.0, 14)], np.linspace(0.055, 0.03, 14))]
    for i, x in enumerate(np.linspace(-0.55, 0.72, 8)):
        reach = 0.44 - 0.035 * i
        for s in (-1.0, 1.0):
            lines.append(([(x + 0.18 * t, s * reach * t, 0.10 + 0.10 * math.sin(t * 2.6)) for t in np.linspace(0.0, 1.0, 6)], np.linspace(0.034, 0.012, 6)))
    for s in (-1.0, 0.0, 1.0):
        lines.append(([(1.0, 0.0, 0.10), (1.22, s * 0.16, 0.10), (1.40, s * 0.34, 0.09)], [0.035, 0.03, 0.012]))
    # The head: a flat wedge with an eye.
    lines.append(([(-1.0, 0.0, 0.10), (-1.12, 0.0, 0.11), (-1.32, 0.0, 0.11), (-1.55, 0.0, 0.10), (-1.72, 0.0, 0.09)], [0.05, 0.22, 0.27, 0.19, 0.03]))
    return strands(lines, mat, size, "fishbone")


def core(mat, size):
    """What is left of an apple."""
    prof = [(0.0, -0.62), (0.26, -0.60), (0.40, -0.48), (0.30, -0.28), (0.17, 0.0), (0.22, 0.26), (0.38, 0.44), (0.30, 0.58), (0.08, 0.52), (0.0, 0.50)]
    k = 18
    v, f = [], []
    for r, z in prof:
        for w in np.arange(k) / k * 2.0 * math.pi:
            q = r * (1.0 + 0.08 * math.sin(w * 3.0 + z * 4.0))
            v.append((math.cos(w) * q, math.sin(w) * q, z))
    for j in range(len(prof) - 1):
        for i in range(k):
            a, b = j * k + i, j * k + (i + 1) % k
            f.append((a, b, b + k, a + k))
    return solid("core", v, f, mat, size, sharp=False)


def sheet(rng, mat, size, bend):
    """A sheet of paper or card, curled a little."""
    n = 14
    w, h = 0.5, 0.36
    a, b, c = rng.uniform(-bend, bend, 3)
    v = []
    for j in range(n):
        for i in range(n):
            x, y = i / (n - 1) - 0.5, j / (n - 1) - 0.5
            z = 0.03 + a * x * x * 1.5 + b * y * y * 1.5 + c * x * y + 0.02 * math.sin(x * 9.0 + c * 40.0) * bend * 4.0
            v.append((x * 2 * w, y * 2 * h, abs(z)))
    f = [(j * n + i, j * n + i + 1, (j + 1) * n + i + 1, (j + 1) * n + i) for j in range(n - 1) for i in range(n - 1)]
    return solid("sheet", v, f, mat, size, sharp=False)


# --- What grows, and stones ---------------------------------------------------------

def body(name, parts, rough=0.7, smooth=False):
    v, f, c = merge(parts)
    me = make_mesh(name, v, f.ravel(), colours=np.concatenate([np.clip(c, 0.004, 0.95), np.full((len(c), 1), rough, np.float32)], axis=1))
    me.materials.append(paint())
    me.shade_smooth() if smooth else me.shade_flat()
    return me


_paint = None


def paint():
    global _paint
    if _paint is None:
        _paint = painted("pieces")
    return _paint


GREENS = np.array([(0.120, 0.200, 0.032), (0.165, 0.245, 0.045), (0.090, 0.160, 0.032), (0.215, 0.245, 0.060), (0.255, 0.225, 0.085)], np.float32)


def tuft(rng, blades_, tall, spread, dry=0.15):
    at = np.zeros((blades_, 3), np.float32)
    r = np.abs(rng.normal(0.0, spread, blades_))
    a = rng.random(blades_) * 6.283
    at[:, 0], at[:, 2] = r * np.cos(a), r * np.sin(a)
    pick = np.where(rng.random(blades_) < dry, 4, np.minimum((rng.random(blades_) * 4).astype(int), 3))
    col = GREENS[pick] * rng.uniform(0.75, 1.25, (blades_, 1))
    lean = np.clip(r / max(spread, 1e-3) * 0.28 + rng.uniform(0.0, 0.25, blades_), 0.0, 0.9)
    return blades(rng, at, tall * rng.uniform(0.45, 1.1, blades_), rng.uniform(0.022, 0.042, blades_), lean, col, bend=0.7, parts=5)


def flower(rng, at, tall, petals, colour, heart):
    """A stalk with a head of petals that looks up."""
    stalk = blades(rng, np.array([at], np.float32), np.array([tall]), np.array([0.02]), np.array([0.05]), np.array([(0.10, 0.17, 0.03)], np.float32), bend=0.12)
    top = stalk[0][-1]
    v, f, c = [], [], []
    for i in range(petals):
        a = i / petals * 2.0 * math.pi
        d, s = np.array([math.cos(a), 0.0, math.sin(a)]), np.array([-math.sin(a), 0.0, math.cos(a)])
        b = len(v)
        for q in (d * 0.015, d * 0.055 - s * 0.022 + (0, 0.012, 0), d * 0.095 + (0, 0.004, 0), d * 0.055 + s * 0.022 + (0, 0.012, 0)):
            v.append(top + q)
            c.append(colour)
        f += [(b, b + 2, b + 1), (b, b + 3, b + 2)]
    bv, bf = ball(1)
    mid = (bv * np.array([0.026, 0.014, 0.026]) + top + np.array([0, 0.012, 0])).astype(np.float32)
    return [stalk, (np.array(v, np.float32), np.array(f, np.int32), np.array(c, np.float32)), (mid, bf, np.tile(np.array(heart, np.float32), (len(mid), 1)))]


def clover(rng, count, spread):
    k = 9
    rim = [(0.0, 0.0, 0.0)] + [(0.5 + 0.5 * math.cos(a), 0.10 * abs(math.sin(a)), 0.55 * math.sin(a)) for a in np.linspace(-math.pi, math.pi, k)[:-1]]
    leaf = np.array(rim, np.float32)
    lf = [(0, i, i % (k - 1) + 1) for i in range(1, k)]
    v, f = [], []
    for j in range(3):
        a = j * 2.0 * math.pi / 3.0
        rot = np.array([[math.cos(a), 0, -math.sin(a)], [0, 1, 0], [math.sin(a), 0, math.cos(a)]], np.float32)
        v.append(leaf @ rot.T)
        f += [tuple(q + j * k for q in t) for t in lf]
    shape = (np.concatenate(v), np.array(f, np.int32))
    p = rng.normal(0.0, spread, (count, 2))
    pos = np.stack([p[:, 0], rng.uniform(0.05, 0.20, count) * np.exp(-(p ** 2).sum(axis=1) / (spread * spread * 6.0)) + 0.03, p[:, 1]], axis=1)
    tone = np.array([(0.075, 0.160, 0.032), (0.105, 0.200, 0.044), (0.065, 0.135, 0.038)], np.float32)[rng.integers(0, 3, count)] * rng.uniform(0.75, 1.3, (count, 1))
    return [place(shape, pos, turns(rng, count, 0.5), rng.uniform(0.05, 0.10, count), tone)]


def leaves(rng, count, spread):
    """Fallen leaves, in the colours of autumn."""
    k = 12
    rim = [(0.0, 0.05, 0.0)]
    for i in range(k):
        a = i / k * 2.0 * math.pi
        r = 0.55 + 0.45 * abs(math.cos(a * 2.5))
        rim.append((math.cos(a) * r, 0.10 * r * r, math.sin(a) * r * 0.75))
    shape = (np.array(rim, np.float32), np.array([(0, i + 1, (i + 1) % k + 1) for i in range(k)], np.int32))
    p = rng.normal(0.0, spread, (count, 2))
    pos = np.stack([p[:, 0], rng.uniform(0.01, 0.05, count), p[:, 1]], axis=1)
    tone = np.array([(0.34, 0.115, 0.020), (0.42, 0.215, 0.030), (0.26, 0.070, 0.022), (0.22, 0.125, 0.050), (0.30, 0.250, 0.055)], np.float32)[rng.integers(0, 5, count)] * rng.uniform(0.7, 1.2, (count, 1))
    return [place(shape, pos, turns(rng, count, 0.45), rng.uniform(0.06, 0.12, count), tone)]


def stone(rng, size, tint):
    shape = rocks(rng, 1, 4)[0]
    v = shape[0].copy()
    for _ in range(26):
        d = rng.standard_normal(3)
        d /= np.linalg.norm(d)
        f = rng.uniform(3.0, 11.0)
        v += (v / np.linalg.norm(v, axis=1, keepdims=True)) * (np.sin(v @ d * f + rng.random() * 6.0) * 0.045 / f)[:, None]
    up = np.clip(v[:, 1] / 0.72, -1.0, 1.0)
    col = np.asarray(tint, np.float32)[None] * (0.90 + 0.16 * up)[:, None] * (1.0 + 0.10 * np.sin(v @ np.array([7.0, 3.0, 5.0])))[:, None]
    turn = turns(rng, 1, 0.5)
    at = np.array([[0.0, size * rng.uniform(0.18, 0.40), 0.0]], np.float32)
    return place((v.astype(np.float32), shape[1]), at, turn, np.array([size], np.float32), col[None].astype(np.float32))


def gravel(rng, count, spread, large, tints):
    p = rng.normal(0.0, spread, (count, 2))
    far = np.sqrt((p ** 2).sum(axis=1)) / spread
    r = large * rng.uniform(0.25, 1.0, count) ** 1.6 * np.clip(1.25 - 0.35 * far, 0.25, 1.0)
    pos = np.stack([p[:, 0], r * 0.35, p[:, 1]], axis=1)
    shapes = rocks(rng, 5, 2)
    pick = rng.integers(0, 5, count)
    out = []
    tints = np.asarray(tints, np.float32)
    for i, s in enumerate(shapes):
        use = np.nonzero(pick == i)[0]
        if len(use):
            out.append(place(s, pos[use], turns(rng, len(use), 0.8), r[use], tints[rng.integers(0, len(tints), len(use))] * rng.uniform(0.75, 1.25, (len(use), 1))))
    return out
