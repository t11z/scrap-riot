"""The sun and the sky of a yard in Blender, and what the tools that work
with them share: bake_light.py, and those under tools/ground.

All light is linear. A value of 1 on a white surface shows as white.
"""

import json
import math
import os
import struct
import time
import zlib

import bpy
import numpy as np
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))

# Light of the sun on a surface that faces it, and the colours of the sky:
# straight up, near the horizon, and near the horizon below the sun.
SUN = np.array([1.0, 0.86, 0.66]) * 2.35
SKY_TOP = np.array([0.30, 0.50, 0.92]) * 0.85
SKY_RIM = np.array([0.72, 0.80, 0.92]) * 0.75
SKY_GLOW = np.array([1.0, 0.82, 0.58]) * 1.1
# What a ray meets that goes past the edge of the ground.
BELOW = np.array([0.105, 0.085, 0.070]) * 1.2

# The game's camera looks north and this far down (CameraRig.PITCH).
PITCH = 0.925

# The game's axes are x right, y up, z towards the viewer; Blender's are
# x right, y away, z up.
TURN = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))

START = time.time()


def log(what):
    print("LIGHT %6.1f s  %s" % (time.time() - START, what), flush=True)


def turned(v):
    return np.stack([v[..., 0], -v[..., 2], v[..., 1]], axis=-1)


def smooth(lo, hi, x):
    t = np.clip((x - lo) / (hi - lo), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def sun_way(map_name="duel_yard"):
    """The way to the sun, as the game wrote it down (dump_yard.gd)."""
    path = os.path.join(ROOT, "build", "light", map_name, "yard.json")
    return np.array(json.load(open(path, encoding="utf-8"))["to_sun"])


def start_cycles():
    """An empty scene for the path tracer, on the graphics card if it can."""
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
        if any(d.type == kind for d in prefs.devices):
            for d in prefs.devices:
                d.use = d.type == kind
            scene.cycles.device = "GPU"
            break
    scene.cycles.max_bounces = 6
    scene.cycles.diffuse_bounces = 5
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.sample_clamp_indirect = 4.0
    return scene


def make_mesh(name, verts, indices, uvs=None, colours=None):
    """A mesh from corners in the game's axes and triangles in its order.
    `colours` are four numbers per corner: colour and roughness."""
    me = bpy.data.meshes.new(name)
    tris = indices.reshape(-1, 3)[:, ::-1]
    me.vertices.add(len(verts))
    me.vertices.foreach_set("co", turned(verts).astype(np.float32).ravel())
    me.loops.add(tris.size)
    me.loops.foreach_set("vertex_index", tris.astype(np.int32).ravel())
    me.polygons.add(len(tris))
    me.polygons.foreach_set("loop_start", np.arange(0, tris.size, 3, dtype=np.int32))
    if uvs is not None:
        layer = me.uv_layers.new(name="uv")
        per_loop = uvs[tris.ravel()].astype(np.float32).copy()
        per_loop[:, 1] = 1.0 - per_loop[:, 1]
        layer.data.foreach_set("uv", per_loop.ravel())
    if colours is not None:
        layer = me.attributes.new("col", "FLOAT_COLOR", "POINT")
        layer.data.foreach_set("color", colours.astype(np.float32).ravel())
    me.update()
    if len(tris) < 200000:
        me.validate()
    return me


def matte(name, image=None, colour=(0.5, 0.5, 0.5)):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    out = tree.nodes.new("ShaderNodeOutputMaterial")
    bsdf = tree.nodes.new("ShaderNodeBsdfDiffuse")
    bsdf.inputs["Color"].default_value = (*colour, 1.0)
    tree.links.new(bsdf.outputs[0], out.inputs[0])
    if image is not None:
        tex = tree.nodes.new("ShaderNodeTexImage")
        tex.image = image
        tree.links.new(tex.outputs[0], bsdf.inputs["Color"])
    return mat


def painted(name, specular=0.35):
    """A material that takes colour and roughness from the corners."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    out = tree.nodes.new("ShaderNodeOutputMaterial")
    bsdf = tree.nodes.new("ShaderNodeBsdfPrincipled")
    col = tree.nodes.new("ShaderNodeAttribute")
    col.attribute_name = "col"
    tree.links.new(col.outputs["Color"], bsdf.inputs["Base Color"])
    tree.links.new(col.outputs["Alpha"], bsdf.inputs["Roughness"])
    bsdf.inputs["Specular IOR Level"].default_value = specular
    tree.links.new(bsdf.outputs[0], out.inputs[0])
    return mat


def picture(path):
    """The numbers of an image file, rows from the top."""
    img = bpy.data.images.load(path)
    img.colorspace_settings.name = "Non-Color"
    w, h = img.size
    buf = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(buf)
    bpy.data.images.remove(img)
    return buf.reshape(h, w, 4)[::-1].copy()


def save_png(path, a):
    """Writes h x w x (1, 3 or 4) bytes as a picture."""
    a = np.asarray(a, np.uint8)
    if a.ndim == 2:
        a = a[..., None]
    h, w, c = a.shape
    raw = np.concatenate([np.zeros((h, 1), np.uint8), a.reshape(h, -1)], axis=1).tobytes()

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    kind = {1: 0, 3: 2, 4: 6}[c]
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, kind, 0, 0, 0))
                           + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))


def to_srgb(l):
    l = np.clip(l, 0.0, 1.0)
    return np.where(l < 0.0031308, l * 12.92, 1.055 * np.power(np.maximum(l, 1e-9), 1.0 / 2.4) - 0.055)


def as_bytes(a):
    return np.clip(np.round(a * 255.0), 0, 255).astype(np.uint8)


def show(l):
    """Light as the game shows it (yard_show in yard_light.gdshaderinc)."""
    x = np.maximum(l * 0.62 - 0.004, 0.0)
    return (x * (6.2 * x + 0.5)) / (x * (6.2 * x + 1.7) + 0.06)


def sky_picture(w, h, clouds, to_sun):
    """The sky all around as a map of the world, rows from the top."""
    v = (np.arange(h) + 0.5) / h
    u = (np.arange(w) + 0.5) / w
    lat = (0.5 - v) * math.pi
    lon = (u - 0.5) * 2.0 * math.pi
    lon, lat = np.meshgrid(lon, lat)
    # The way the pixel looks, in the game's axes: the middle looks north.
    d = np.stack([np.cos(lat) * np.sin(lon), np.sin(lat), -np.cos(lat) * np.cos(lon)], axis=-1)
    up = np.clip(d[..., 1], 0.0, 1.0)
    flat_sun = np.array([to_sun[0], 0.0, to_sun[2]])
    flat_sun /= np.linalg.norm(flat_sun)
    toward = np.clip((d @ flat_sun), -1.0, 1.0) * 0.5 + 0.5
    rim = np.power(1.0 - up, 3.0)[..., None]
    sky = SKY_TOP * (1.0 - rim) + SKY_RIM * rim
    glow = (np.power(toward, 3.0) * np.power(1.0 - up, 2.0))[..., None]
    sky = sky * (1.0 - glow * 0.75) + SKY_GLOW * glow * 0.75
    if clouds:
        rng = np.random.default_rng(7)
        # Clouds lie on a flat ceiling: look up where the ray meets it.
        q = d[..., (0, 2)] / np.maximum(d[..., 1:2], 0.06)
        cover = np.zeros(d.shape[:2])
        amp, freq = 1.0, 0.55
        for octave in range(6):
            grid = rng.random((64, 64))
            p = q * freq + rng.random(2) * 64.0
            i = np.floor(p).astype(int)
            f = p - i
            f = f * f * (3.0 - 2.0 * f)
            g = lambda ox, oy: grid[(i[..., 1] + oy) % 64, (i[..., 0] + ox) % 64]
            cover += amp * ((g(0, 0) * (1 - f[..., 0]) + g(1, 0) * f[..., 0]) * (1 - f[..., 1])
                            + (g(0, 1) * (1 - f[..., 0]) + g(1, 1) * f[..., 0]) * f[..., 1])
            amp *= 0.5
            freq *= 2.03
        cover = cover / 1.97
        dense = smooth(0.50, 0.68, cover) * smooth(0.02, 0.22, d[..., 1])
        light = 0.9 + 0.9 * np.power(toward, 2.0) - 0.45 * smooth(0.62, 0.8, cover)
        white = np.array([1.0, 0.95, 0.88]) * light[..., None]
        sky = sky * (1.0 - dense[..., None] * 0.85) + white * dense[..., None] * 0.85
    sky[d[..., 1] < 0.0] = BELOW
    return sky.astype(np.float32)


def sky_on_white(to_sun):
    """The light a level white surface under the open sky throws back."""
    sky = sky_picture(512, 256, True, to_sun).astype(np.float64)
    lat = (0.5 - (np.arange(256) + 0.5) / 256) * math.pi
    weight = np.maximum(np.sin(lat), 0.0) * np.cos(lat) * (math.pi / 256) * (2.0 * math.pi / 512)
    return (sky * weight[:, None, None]).sum(axis=(0, 1)) / math.pi


def add_sun_and_sky(scene, to_sun):
    """Returns the lamp of the sun and the background of the sky."""
    lamp = bpy.data.lights.new("sun", "SUN")
    lamp.angle = math.radians(1.2)
    strength = float(SUN.max())
    lamp.energy = strength * math.pi
    lamp.color = tuple(SUN / strength)
    sun = bpy.data.objects.new("sun", lamp)
    scene.collection.objects.link(sun)
    down = Vector(turned(-np.asarray(to_sun)))
    sun.rotation_euler = down.to_track_quat("-Z", "Y").to_euler()

    world = bpy.data.worlds.new("sky")
    scene.world = world
    world.use_nodes = True
    tree = world.node_tree
    tree.nodes.clear()
    wout = tree.nodes.new("ShaderNodeOutputWorld")
    back = tree.nodes.new("ShaderNodeBackground")
    tree.links.new(back.outputs[0], wout.inputs[0])
    sky = sky_picture(1024, 512, True, to_sun)
    simg = bpy.data.images.new("sky", 1024, 512, float_buffer=True)
    simg.colorspace_settings.name = "Non-Color"
    simg.pixels.foreach_set(np.concatenate([sky, np.ones(sky.shape[:2] + (1,), np.float32)], axis=-1)[::-1].ravel())
    env = tree.nodes.new("ShaderNodeTexEnvironment")
    env.image = simg
    # Blender's map of the world has +x at a quarter; ours has north, which
    # is Blender's +y, in the middle.
    coord = tree.nodes.new("ShaderNodeTexCoord")
    turn = tree.nodes.new("ShaderNodeMapping")
    turn.vector_type = "NORMAL"
    turn.inputs["Rotation"].default_value = (0.0, 0.0, math.radians(90.0))
    tree.links.new(coord.outputs["Generated"], turn.inputs["Vector"])
    tree.links.new(turn.outputs["Vector"], env.inputs["Vector"])
    tree.links.new(env.outputs[0], back.inputs[0])
    return sun, back


def shoot(scene, path, samples, transparent=False):
    """Renders the scene and returns its light, rows from the top."""
    scene.cycles.samples = samples
    scene.render.film_transparent = transparent
    scene.render.image_settings.file_format = "OPEN_EXR"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "32"
    scene.view_settings.view_transform = "Raw"
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return picture(path)
