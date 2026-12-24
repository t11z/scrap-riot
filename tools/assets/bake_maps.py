"""Turns the texture maps of a generated model into the maps the game uses.

    blender -b --python-exit-code 1 -P tools/assets/bake_maps.py -- NAME ...
    blender -b --python-exit-code 1 -P tools/assets/bake_maps.py -- --all

Reads assets/meshy/NAME/model.glb and writes to build/bake/NAME:

  color.png   the painted colour; alpha is how much of a texel is paint of the
              gang that holds the place. The generator paints those places in
              magenta; here they become grey, so that no magenta creeps out
              of them when the texture is made smaller or packed.
  normal.png  the relief that was taken off the detailed model
  orm.png     red: how open a spot lies (dirt and dusk gather in the corners),
              green: roughness, blue: bare metal; half the size of the others

How open a spot lies is worked out here by casting rays from the surface of
the model as it stands on the ground. Roughness and metal are read from the
colour, because the generator calls nearly everything half rough and nothing
metal: grey is bare steel, strong colours are car paint, browns are wood and
rust, near black is rubber, near white is enamel.

After this, game/tools/bake_models.gd packs the maps for the game.
"""

import os
import sys

import bpy
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SRC = os.path.join(ROOT, "assets", "meshy")
OUT = os.path.join(ROOT, "build", "bake")

# Edge of the colour and relief texture in pixels, and how far a corner
# shades its surroundings, as a part of the model's longest side.
MODELS = {
    "b_hq": (2048, 0.10),
    "b_press": (2048, 0.10),
    "b_garage": (2048, 0.10),
    "b_workshop": (2048, 0.10),
    "b_dish": (2048, 0.10),
    "b_fort": (2048, 0.10),
    "b_market": (2048, 0.10),
    "press_yard": (2048, 0.08),
    "wall_car": (2048, 0.12),
    "heap_a": (2048, 0.06),
    "heap_b": (2048, 0.06),
    "pillar": (1024, 0.15),
    "wall_cubes": (1024, 0.15),
    "wall_tires": (1024, 0.15),
    "wall_fridges": (1024, 0.15),
    "wall_drums": (1024, 0.15),
    "car": (1024, 0.12),
    "tire_pile": (1024, 0.15),
    "cubes": (1024, 0.15),
    "drums": (1024, 0.18),
    "fridge": (1024, 0.15),
    "gate_post": (512, 0.2),
    "flag_pole": (1024, 0.12),
    "cart": (1024, 0.15),
    "buggy": (1024, 0.12),
    "jammer": (1024, 0.12),
    "crane": (1024, 0.12),
    "drone": (1024, 0.15),
    "catapult": (1024, 0.12),
    "toaster": (1024, 0.15),
    "tower": (1024, 0.12),
    "barricade": (1024, 0.12),
    "boards": (1024, 0.10),
}

# Where grey is stone and not steel: a box in the model's own axes (z up),
# from its lowest corner to its highest.
STONE = {
    # The concrete in the tyre, without the spanner that lies on it.
    "flag_pole": ((-0.24, -0.24, -0.83), (0.24, 0.24, -0.745)),
}


def smooth(lo, hi, x):
    t = np.clip((x - lo) / (hi - lo), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def read(image):
    w, h = image.size
    buf = np.empty(w * h * 4, dtype=np.float32)
    image.pixels.foreach_get(buf)
    return buf.reshape(h, w, 4)


def shrink(a, edge, painted):
    """Averages blocks of pixels, painted colours as light."""
    while a.shape[0] > edge:
        if painted:
            a = np.power(np.maximum(a, 0.0), 2.2)
        a = (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]) * 0.25
        if painted:
            a = np.power(a, 1.0 / 2.2)
    return a


def write(path, rgb, alpha=None):
    h, w = rgb.shape[:2]
    out = np.ones((h, w, 4), dtype=np.float32)
    out[..., :3] = np.clip(rgb, 0.0, 1.0)
    if alpha is not None:
        out[..., 3] = np.clip(alpha, 0.0, 1.0)
    image = bpy.data.images.new("out", w, h, alpha=alpha is not None, float_buffer=False)
    image.colorspace_settings.name = "Non-Color"
    # The colour of a texel must survive an alpha of nought.
    image.alpha_mode = "CHANNEL_PACKED"
    image.pixels.foreach_set(out.reshape(-1))
    image.filepath_raw = path
    image.file_format = "PNG"
    image.save()
    bpy.data.images.remove(image)


def surfaces(c):
    """Roughness and metal from the painted colour."""
    r, g, b = c[..., 0], c[..., 1], c[..., 2]
    top = np.maximum(np.maximum(r, g), b)
    low = np.minimum(np.minimum(r, g), b)
    span = top - low
    sat = span / np.maximum(top, 0.02)
    # Hue in degrees.
    hue = np.zeros_like(top)
    d = np.maximum(span, 1e-4)
    is_r = top == r
    is_g = (top == g) & ~is_r
    is_b = ~is_r & ~is_g
    hue[is_r] = (60.0 * ((g - b) / d))[is_r] % 360.0
    hue[is_g] = (60.0 * ((b - r) / d) + 120.0)[is_g]
    hue[is_b] = (60.0 * ((r - g) / d) + 240.0)[is_b]

    grey = 1.0 - smooth(0.10, 0.26, sat)
    steel = grey * smooth(0.22, 0.34, top) * (1.0 - smooth(0.74, 0.86, top))
    enamel = (1.0 - smooth(0.16, 0.34, sat)) * smooth(0.72, 0.84, top)
    rubber = (1.0 - smooth(0.16, 0.26, top))
    # Reddish to orange browns that are not bright: wood, rust, earth.
    warm = np.clip(1.0 - np.abs(((hue - 24.0 + 180.0) % 360.0) - 180.0) / 24.0, 0.0, 1.0)
    brown = smooth(0.0, 0.35, warm) * (1.0 - smooth(0.62, 0.80, top)) * (1.0 - grey)
    paint = smooth(0.26, 0.42, sat) * smooth(0.22, 0.36, top) * (1.0 - brown)

    rough = np.full_like(top, 0.72)
    rough = rough * (1.0 - paint) + 0.36 * paint
    rough = rough * (1.0 - steel) + 0.40 * steel
    rough = rough * (1.0 - enamel) + 0.28 * enamel
    rough = rough * (1.0 - brown) + 0.86 * brown
    rough = rough * (1.0 - rubber) + 0.66 * rubber
    metal = steel * 0.85
    return rough, metal


def texels_in(obj, box, edge):
    """1 for the texels of faces whose middle lies in a box."""
    mask = np.zeros((edge, edge), dtype=np.float32)
    places = obj.data.uv_layers.active.data
    low, high = box
    for face in obj.data.polygons:
        mid = obj.matrix_world @ face.center
        if not all(a <= v <= b for a, v, b in zip(low, mid, high)):
            continue
        at = [np.array(places[i].uv) * edge for i in face.loop_indices]
        for k in range(1, len(at) - 1):
            a, b, c = at[0], at[k], at[k + 1]
            x0, y0 = np.floor(np.minimum(np.minimum(a, b), c)).astype(int) - 1
            x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 1
            y, x = np.mgrid[max(y0, 0):min(y1, edge), max(x0, 0):min(x1, edge)] + 0.5
            turn = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
            if abs(turn) < 1e-9 or x.size == 0:
                continue
            u = ((b[0] - x) * (c[1] - y) - (b[1] - y) * (c[0] - x)) / turn
            v = ((c[0] - x) * (a[1] - y) - (c[1] - y) * (a[0] - x)) / turn
            # A texel more on each side, for the seams.
            room = 1.0 / max(abs(turn) ** 0.5, 1.0)
            hit = (u >= -room) & (v >= -room) & (1.0 - u - v >= -room)
            part = mask[max(y0, 0):min(y1, edge), max(x0, 0):min(x1, edge)]
            part[hit] = 1.0
    return mask


def openness(obj, edge, reach):
    """How open each spot of the model lies, as it stands on the ground."""
    scene = bpy.context.scene
    lo = min((obj.matrix_world @ v.co).z for v in obj.data.vertices)
    bpy.ops.mesh.primitive_plane_add(size=1000.0, location=(0, 0, lo))
    ground = bpy.context.object
    if scene.world is None:
        scene.world = bpy.data.worlds.new("world")
    scene.world.light_settings.distance = reach
    image = bpy.data.images.new("open", edge, edge, float_buffer=True)
    image.colorspace_settings.name = "Non-Color"
    for slot in obj.material_slots:
        nodes = slot.material.node_tree.nodes
        node = nodes.new("ShaderNodeTexImage")
        node.image = image
        nodes.active = node
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    scene.cycles.samples = 256
    bpy.ops.object.bake(type="AO", margin=12, margin_type="EXTEND")
    out = read(image)[..., 0].copy()
    bpy.data.objects.remove(ground)
    return out


def bake(name):
    edge, reach = MODELS[name]
    path = os.path.join(SRC, name, "model.glb")
    if not os.path.exists(path):
        print("skipped %s: %s is not there" % (name, path))
        return
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for kind in ("OPTIX", "CUDA", "HIP", "ONEAPI", "METAL"):
        try:
            prefs.compute_device_type = kind
        except TypeError:
            continue
        prefs.get_devices()
        usable = [d for d in prefs.devices if d.type == kind]
        if usable:
            for d in prefs.devices:
                d.use = d.type == kind
            scene.cycles.device = "GPU"
            break
    bpy.ops.import_scene.gltf(filepath=path)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active

    maps = {}
    mat = obj.material_slots[0].material
    tree = mat.node_tree
    bsdf = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")

    def image_behind(socket):
        todo = [l.from_node for l in socket.links]
        while todo:
            node = todo.pop()
            if node.type == "TEX_IMAGE":
                return node.image
            for s in node.inputs:
                todo.extend(l.from_node for l in s.links)
        return None

    maps["color"] = image_behind(bsdf.inputs["Base Color"])
    maps["normal"] = image_behind(bsdf.inputs["Normal"])
    size = max(obj.dimensions)
    openly = openness(obj, edge // 2, reach * size)

    colour = shrink(read(maps["color"])[..., :3], edge, True)
    r, g, b = colour[..., 0], colour[..., 1], colour[..., 2]
    top = np.maximum(np.maximum(r, g), b)
    lean = (np.minimum(r, b) - g) / np.maximum(top, 0.001)
    gang = smooth(0.07, 0.22, lean)
    rough, metal = surfaces(colour)
    rough = rough * (1.0 - gang) + 0.42 * gang
    metal = metal * (1.0 - gang)
    if name in STONE:
        stone = texels_in(obj, STONE[name], edge)
        rough = rough * (1.0 - stone) + 0.9 * stone
        metal = metal * (1.0 - stone)
    colour = colour * (1.0 - gang[..., None]) + top[..., None] * gang[..., None]

    out = os.path.join(OUT, name)
    os.makedirs(out, exist_ok=True)
    write(os.path.join(out, "color.png"), colour, gang)
    if maps["normal"] is not None:
        n = read(maps["normal"])[..., :3] * 2.0 - 1.0
        n = shrink(n, edge, False)
        n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-5)
        write(os.path.join(out, "normal.png"), n * 0.5 + 0.5)
    orm = np.stack([openly, shrink(rough[..., None], edge // 2, False)[..., 0], shrink(metal[..., None], edge // 2, False)[..., 0]], axis=2)
    write(os.path.join(out, "orm.png"), orm)
    print("BAKED %s: %d px, %d triangles, open %.2f, gang paint %.1f %%, metal %.1f %%" % (
        name, edge, sum(len(p.vertices) - 2 for p in obj.data.polygons), float(openly.mean()),
        float(gang.mean()) * 100.0, float(metal.mean()) * 100.0))


names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if names == ["--all"]:
    names = list(MODELS)
for wanted in names:
    if wanted not in MODELS:
        raise SystemExit("no model called %s" % wanted)
    bake(wanted)
