"""Prepares what the animal figures wear and the picture they are painted with.

    blender -b --python-exit-code 1 -P tools/assets/bake_gear.py

Reads the sets of gear under assets/meshy, each one model that holds several
pieces side by side, and the colours of the four animals. Writes to
build/bake/figures:

  gear.glb   every piece as an object of its own under its name, turned so
             that it looks ahead along +X with +Z up, sized for a figure two
             units tall, around the point that is put on a bone. What nobody
             can see from outside is cut away, and the rest is thinned out.
             Its places in the picture are those in color.png.
  color.png  the colours of all of them in one picture, twice as wide as
             high: the animals where ANIMALS says, the sets where SETS says.
             Alpha is how much of a texel is paint of the gang, which the
             generator painted in magenta (see bake_maps.py).

After this, game/tools/bake_figures.gd builds the figures.
"""

import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bake_maps import read, shrink, smooth, write  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
MESHY = os.path.join(ROOT, "assets", "meshy")
OUT = os.path.join(ROOT, "build", "bake", "figures")

# Height of the picture in pixels, how many times as wide it is, and where the
# animals are in it: the lower left corner of their part and the edge of that,
# in parts of the height, v upwards. game/tools/bake_figures.gd knows the same
# places.
EDGE = 2048
WIDE = 2
ANIMALS = {
    "raccoon": (0.0, 0.5, 0.5),
    "crow": (1.0, 0.5, 0.5),
    "rat": (1.5, 0.5, 0.5),
    "opossum": (1.0, 0.0, 0.5),
}

# The sets, where their colours go in the picture, and their pieces from the
# one with the most triangles to the one with the fewest, as the file holds
# them. `size` is the width across the shoulders the piece gets (its height
# for what is upright, its length for what is long), `faces` how many
# triangles stay.
SETS = [
    {"model": "gear", "at": (0.5, 0.5, 0.5), "pieces": [
        {"name": "crate", "size": 0.74, "faces": 900},
        {"name": "cap", "size": 0.62, "faces": 460},
        {"name": "slingshot", "size": 0.86, "faces": 420},
        {"name": "pot", "size": 0.74, "faces": 380},
    ]},
    {"model": "gear_2", "at": (0.0, 0.0, 0.5), "pieces": [
        {"name": "mop", "size": 2.0, "faces": 560},
        {"name": "helmet", "size": 0.70, "faces": 460},
        {"name": "aviator", "size": 0.72, "faces": 480},
        {"name": "visor", "size": 0.70, "faces": 480},
    ]},
    {"model": "gear_3", "at": (0.5, 0.25, 0.25), "pieces": [
        {"name": "board", "size": 1.45, "faces": 420},
        {"name": "washer", "size": 1.2, "faces": 480},
        {"name": "toast", "size": 0.8, "faces": 260},
    ]},
    {"model": "ammo", "at": (0.75, 0.25, 0.25), "pieces": [
        {"name": "magnet", "size": 1.5, "faces": 620},
        {"name": "arm", "size": 3.1, "faces": 560},
        {"name": "bolt", "size": 0.5, "faces": 260},
    ]},
    # What the machines and the headquarters of a gang carry as its sign. They
    # are seen from above: `back` is how far a flat one leans back on its
    # foot, in degrees. Their steel is painted brighter by `steel`.
    {"model": "trims", "at": (1.5, 0.0, 0.5), "steel": 1.45, "pieces": [
        {"name": "mascot_opossum", "size": 1.0, "faces": 1300},
        {"name": "mascot_crow", "size": 1.0, "faces": 1300, "back": 34.0},
        {"name": "mascot_rat", "size": 1.0, "faces": 950, "back": 12.0},
        {"name": "mascot_raccoon", "size": 1.0, "faces": 620, "back": 24.0},
    ]},
]
# A loose bit with fewer triangles than this is a crumb of the generator.
CRUMB = 40


def loose_parts(obj):
    """The object cut into its loose bits, the largest first."""
    me = obj.data
    n = len(me.vertices)
    co = np.empty(n * 3, np.float32)
    me.vertices.foreach_get("co", co)
    _, place = np.unique(np.round(co.reshape(-1, 3) * 20000).astype(np.int64), axis=0, return_inverse=True)
    place = place.ravel()
    corner = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", corner)
    tri = place[corner].reshape(-1, 3)
    root = np.arange(place.max() + 1)
    while True:
        before = root.copy()
        low = root[tri].min(1)
        for k in range(3):
            np.minimum.at(root, tri[:, k], low)
        root = root[root]
        if (before == root).all():
            break
    of_face = root[tri[:, 0]]
    ids, count = np.unique(of_face, return_counts=True)
    out = []
    for r in ids[np.argsort(-count)]:
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if of_face[f.index] != r], context="FACES")
        part = bpy.data.meshes.new("part")
        bm.to_mesh(part)
        bm.free()
        o = bpy.data.objects.new("part", part)
        bpy.context.scene.collection.objects.link(o)
        out.append(o)
    return out


def corners(obj):
    co = np.empty(len(obj.data.vertices) * 3, np.float32)
    obj.data.vertices.foreach_get("co", co)
    return co.reshape(-1, 3)


def faces(obj):
    """Normals and areas of the faces."""
    n = len(obj.data.polygons)
    normal = np.empty(n * 3, np.float32)
    area = np.empty(n, np.float32)
    obj.data.polygons.foreach_get("normal", normal)
    obj.data.polygons.foreach_get("area", area)
    return normal.reshape(-1, 3), area


def spin(degrees):
    return Matrix.Rotation(math.radians(degrees), 4, "Z")


def quarter_lean(obj):
    """How far the upright faces of a box are turned off the axes, in degrees."""
    n, area = faces(obj)
    side = np.abs(n[:, 2]) < 0.3
    a = np.arctan2(n[side, 1], n[side, 0]) * 4.0
    w = area[side]
    return math.degrees(math.atan2((np.sin(a) * w).sum(), (np.cos(a) * w).sum())) / 4.0


def drop_faces(obj, gone):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.faces[i] for i in np.nonzero(gone)[0]], context="FACES")
    bm.to_mesh(obj.data)
    bm.free()


def drop_unseen(obj, rays=96):
    """Cuts away the faces no ray from outside reaches."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    tree = BVHTree.FromBMesh(bm)
    i = np.arange(rays) + 0.5
    phi = np.arccos(1.0 - 2.0 * i / rays)
    theta = math.pi * (1.0 + 5.0 ** 0.5) * i
    ways = [Vector(v) for v in np.stack([np.cos(theta) * np.sin(phi), np.sin(theta) * np.sin(phi), np.cos(phi)], 1)]
    gone = np.zeros(len(bm.faces), bool)
    for f in bm.faces:
        spots = [f.calc_center_median()] + [f.calc_center_median().lerp(v.co, 0.8) for v in f.verts]
        seen = False
        for spot in spots:
            for way in ways:
                if way.dot(f.normal) <= 0.08:
                    continue
                if tree.ray_cast(spot + f.normal * 0.002 + way * 0.0005, way)[0] is None:
                    seen = True
                    break
            if seen:
                break
        gone[f.index] = not seen
    bm.free()
    drop_faces(obj, gone)
    return int(gone.sum())


def turn_out(obj):
    """Makes every closed bit of the surface face outwards."""
    weld(obj)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()


def weld(obj):
    """Joins the corners that the file splits where the texture is cut, so
    that thinning out does not tear the surface open there."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(obj.data)
    bm.free()


def thin_out(obj, want, spared=None):
    """`spared` says which places keep their corners: thin sticks would be
    the first thing to go."""
    have = len(obj.data.polygons)
    if have <= want:
        return
    if spared is not None:
        co = corners(obj)
        keep = np.array([spared(c) for c in co])
        stick = [p.index for p in obj.data.polygons if all(keep[v] for v in p.vertices)]
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        for p in obj.data.polygons:
            p.select = False
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_mode(type="FACE")
        bpy.ops.mesh.select_all(action="DESELECT")
        bpy.ops.object.mode_set(mode="OBJECT")
        for i in stick:
            obj.data.polygons[i].select = True
        before = set(bpy.data.objects)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.separate(type="SELECTED")
        bpy.ops.object.mode_set(mode="OBJECT")
        other = next(o for o in bpy.data.objects if o not in before)
        thin_out(obj, want - len(stick))
        bpy.ops.object.select_all(action="DESELECT")
        other.select_set(True)
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.join()
        weld(obj)
        return
    mod = obj.modifiers.new("thin", "DECIMATE")
    mod.ratio = want / have
    mod.use_collapse_triangulate = True
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)


def round_off(obj, angle=48.0):
    """Smooth shading, with hard edges where the surface breaks sharply."""
    if obj.data.has_custom_normals:
        bpy.context.view_layer.objects.active = obj
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    obj.data.shade_smooth()
    obj.data.set_sharp_from_angle(angle=math.radians(angle))


def extent(co, axis):
    return float(co[:, axis].max() - co[:, axis].min())


def middle(co):
    return Vector([float(v) for v in (co.max(0) + co.min(0)) * 0.5])


def lay_out(obj, name, size):
    """Turns a piece to look along +X, sizes it and moves its hold to the origin."""
    me = obj.data
    if name == "mop":
        # A long stick: its axis is where the corners spread most, and most of
        # them are in the rags. The stick comes inside out.
        turn_out(obj)
        co = corners(obj)
        axis = np.linalg.svd(co - co.mean(0), full_matrices=False)[2][0]
        along = (co - co.mean(0)) @ axis
        if along.max() > -along.min():
            axis = -axis
        me.transform(Vector([float(v) for v in axis]).rotation_difference(Vector((1, 0, 0))).to_matrix().to_4x4())
        co = corners(obj)
        s = size / extent(co, 0)
        x = float(co[:, 0].min()) + 0.36 * extent(co, 0)
        here = co[np.abs(co[:, 0] - x) < 0.08 * extent(co, 0)]
        hold = Vector((x, float(here[:, 1].mean()), float(here[:, 2].mean())))
    elif name in ("helmet", "aviator"):
        # Both look along -Y as they come.
        me.transform(spin(90.0))
        co = corners(obj)
        s = size / extent(co, 1)
        hold = middle(co)
        hold.z = float(co[:, 2].max()) - 0.46 * extent(co, 1)
    elif name in ("board", "washer", "toast"):
        me.transform(spin(90.0))
        co = corners(obj)
        s = size / extent(co, 0 if name == "board" else 1)
        hold = middle(co)
        if name == "board":
            hold.z = float(co[:, 2].min())
    elif name.startswith("mascot"):
        # They look along -Y as well and stand on a round foot.
        me.transform(spin(90.0))
        co = corners(obj)
        s = size / extent(co, 2)
        foot = co[co[:, 2] < co[:, 2].min() + 0.03]
        hold = middle(foot)
        hold.z = float(co[:, 2].min())
    elif name == "magnet":
        # It hangs from the topmost ring of its chain.
        co = corners(obj)
        s = size / extent(co, 2)
        top = co[co[:, 2] > co[:, 2].max() - 0.05 * extent(co, 2)]
        hold = Vector((float(top[:, 0].mean()), float(top[:, 1].mean()), float(co[:, 2].max())))
    elif name == "arm":
        # The tub at its end looks ahead, and it turns around a place near
        # the other end.
        me.transform(spin(180.0))
        co = corners(obj)
        s = size / extent(co, 0)
        x = float(co[:, 0].min()) + 0.24 * extent(co, 0)
        here = co[np.abs(co[:, 0] - x) < 0.08 * extent(co, 0)]
        hold = Vector((x, float((here[:, 1].max() + here[:, 1].min()) * 0.5), float((here[:, 2].max() + here[:, 2].min()) * 0.5)))
    elif name == "bolt":
        co = corners(obj)
        s = size / float((co.max(0) - co.min(0)).max())
        hold = middle(co)
    elif name == "crate":
        # Its straps are on the side of the back that carries it.
        me.transform(spin(-90.0 - quarter_lean(obj)))
        n, area = faces(obj)
        # The slats towards the back are the foremost large upright faces.
        # Everything before them is strap, and would stick in the animal.
        mid = np.array([p.center.x for p in me.polygons])
        slat = n[:, 0] > 0.95
        front = np.percentile(np.repeat(mid[slat], np.maximum(1, (area[slat] * 4000).astype(int))), 80)
        drop_faces(obj, np.array([max(me.vertices[v].co.x for v in p.vertices) > front + 0.012 for p in me.polygons]))
        co = corners(obj)
        used = np.unique([v for p in me.polygons for v in p.vertices])
        lo, hi = co[used].min(0), co[used].max(0)
        s = size / (hi[1] - lo[1])
        hold = Vector((hi[0], (lo[1] + hi[1]) * 0.5, (lo[2] + hi[2]) * 0.5))
    elif name == "cap":
        co = corners(obj)
        top = co[co[:, 2] > co[:, 2].max() - 0.03].mean(0)
        far = np.linalg.norm(co[:, :2] - top[:2], axis=1)
        peak = co[far > np.percentile(far, 97)].mean(0)
        me.transform(spin(-math.degrees(math.atan2(peak[1] - top[1], peak[0] - top[0]))))
        co = corners(obj)
        top = co[co[:, 2] > co[:, 2].max() - 0.03].mean(0)
        width = co[:, 1].max() - co[:, 1].min()
        s = size / width
        # Around the head it sits on: under the button, at the height of the band.
        hold = Vector((float(top[0]), float((co[:, 1].max() + co[:, 1].min()) * 0.5), float(np.percentile(co[:, 2], 12))))
    elif name == "slingshot":
        co = corners(obj)
        # The prongs lie across, the band hangs behind them.
        prongs = co[co[:, 2] > co[:, 2].max() - 0.12][:, :2]
        d = prongs - prongs.mean(0)
        axis = np.linalg.svd(d, full_matrices=False)[2][0]
        turn = math.degrees(math.atan2(axis[1], axis[0]))
        turn = (turn + 90.0) % 180.0 - 90.0
        me.transform(spin(90.0 - turn))
        co = corners(obj)
        s = size / (co[:, 2].max() - co[:, 2].min())
        grip = co[co[:, 2] < co[:, 2].min() + 0.25].mean(0)
        hold = Vector((float(grip[0]), float(grip[1]), float(co[:, 2].min() + 0.17)))
    else:
        # A saucepan upside down: its bottom looks up, its handle goes behind.
        # The welder's pot is the same with a window that goes ahead.
        n, area = faces(obj)
        flat = n[:, 2] > 0.8
        up = Vector((n[flat] * area[flat, None]).sum(0)).normalized()
        me.transform(up.rotation_difference(Vector((0, 0, 1))).to_matrix().to_4x4())
        co = corners(obj)
        cap = co[co[:, 2] > co[:, 2].max() - 0.06].mean(0)
        far = np.linalg.norm(co[:, :2] - cap[:2], axis=1)
        grip = co[far > far.max() - 0.12].mean(0)
        me.transform(spin((0.0 if name == "visor" else 180.0) - math.degrees(math.atan2(grip[1] - cap[1], grip[0] - cap[0]))))
        co = corners(obj)
        width = co[:, 1].max() - co[:, 1].min()
        s = size / width
        cap = co[co[:, 2] > co[:, 2].max() - 0.06].mean(0)
        body = co[np.abs(co[:, 0] - cap[0]) < width * 0.55]
        hold = Vector((float(cap[0]), float((co[:, 1].max() + co[:, 1].min()) * 0.5), float(body[:, 2].min())))
    me.transform(Matrix.Scale(s, 4) @ Matrix.Translation(-hold))


def lean_back(obj, degrees, foot=0.09):
    """Bends what stands on a foot backwards, away from where it looks."""
    turn = Matrix.Rotation(math.radians(-degrees), 3, "Y")
    for v in obj.data.vertices:
        over = v.co.z - foot
        if over > 0.0:
            v.co = turn @ Vector((v.co.x, v.co.y, over)) + Vector((0.0, 0.0, foot))
    obj.data.update()


def painted(path, edge):
    """The colours of a model at this edge, and which of them are paint of the gang."""
    before = set(bpy.data.images)
    bpy.ops.import_scene.gltf(filepath=path)
    images = [i for i in bpy.data.images if i not in before and i.size[0] > 0]
    for mat in bpy.data.materials:
        if not mat.use_nodes:
            continue
        for node in mat.node_tree.nodes:
            if node.type != "BSDF_PRINCIPLED":
                continue
            for link in node.inputs["Base Color"].links:
                if link.from_node.type == "TEX_IMAGE" and link.from_node.image in images:
                    image = link.from_node.image
    colour = shrink(read(image)[..., :3], edge, True)
    r, g, b = colour[..., 0], colour[..., 1], colour[..., 2]
    top = np.maximum(np.maximum(r, g), b)
    lean = (np.minimum(r, b) - g) / np.maximum(top, 0.001)
    gang = smooth(0.07, 0.22, lean) * smooth(0.10, 0.22, top)
    colour = colour * (1.0 - gang[..., None]) + top[..., None] * gang[..., None]
    print("PAINTED %s: %d px, gang paint %.1f %%" % (os.path.basename(os.path.dirname(path)), image.size[0], float(gang.mean()) * 100.0))
    return colour, gang


def to_place(obj, at):
    """Moves the places of a piece in its own picture into the one of all."""
    layer = obj.data.uv_layers.active.data
    uv = np.empty(len(layer) * 2, np.float32)
    layer.foreach_get("uv", uv)
    uv = np.clip(uv.reshape(-1, 2), 0.0, 1.0) * at[2] + np.array(at[:2], np.float32)
    uv[:, 0] /= WIDE
    layer.foreach_set("uv", uv.reshape(-1))


def pieces_of(kit):
    """The pieces of a set that has just been read, ready for the figures."""
    whole = next(o for o in bpy.data.objects if o.type == "MESH" and "piece" not in o)
    bpy.ops.object.select_all(action="DESELECT")
    whole.select_set(True)
    bpy.context.view_layer.objects.active = whole
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    parts = [p for p in loose_parts(whole) if len(p.data.polygons) >= CRUMB]
    pieces = kit["pieces"]
    if len(parts) != len(pieces):
        raise SystemExit("%s has %d pieces, not %d" % (kit["model"], len(parts), len(pieces)))
    for o in [o for o in bpy.data.objects if "piece" not in o and o not in parts]:
        bpy.data.objects.remove(o)
    for obj, piece in zip(parts, pieces):
        obj.name = piece["name"]
        obj.data.name = piece["name"]
        obj["piece"] = True
        had = len(obj.data.polygons)
        lay_out(obj, piece["name"], piece["size"])
        if "back" in piece:
            lean_back(obj, piece["back"])
        unseen = drop_unseen(obj)
        weld(obj)
        thin_out(obj, piece["faces"], (lambda c: c[0] < 0.42) if piece["name"] == "mop" else None)
        # Rags are soft all over, which also makes them cheap to animate.
        round_off(obj, 180.0 if piece["name"] == "mop" else 48.0)
        to_place(obj, kit["at"])
        co = corners(obj)
        print("GEAR %-10s %d triangles, %d of them out of sight, %d kept, from %s to %s" % (
            piece["name"], had, unseen, len(obj.data.polygons), co.min(0).round(2), co.max(0).round(2)))


def main():
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    colour = np.zeros((EDGE, EDGE * WIDE, 3), np.float32)
    paint = np.zeros((EDGE, EDGE * WIDE), np.float32)

    def lay(path, at):
        edge = int(EDGE * at[2])
        c, g = painted(path, edge)
        x, y = int(EDGE * at[0]), int(EDGE * at[1])
        colour[y:y + edge, x:x + edge] = c
        paint[y:y + edge, x:x + edge] = g

    for name, at in ANIMALS.items():
        lay(os.path.join(MESHY, name + "_a1", "model.glb"), at)
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o)
        # The generator calls the materials of all models the same.
        for mat in list(bpy.data.materials):
            bpy.data.materials.remove(mat)
    for kit in SETS:
        lay(os.path.join(MESHY, kit["model"], "model.glb"), kit["at"])
        if "steel" in kit:
            x, y, edge = (int(EDGE * v) for v in kit["at"])
            part = colour[y:y + edge, x:x + edge]
            top, low = part.max(2), part.min(2)
            steel = (1.0 - smooth(0.10, 0.24, (top - low) / np.maximum(top, 0.001))) * smooth(0.16, 0.34, top) * (1.0 - paint[y:y + edge, x:x + edge])
            part *= (1.0 + (kit["steel"] - 1.0) * steel)[..., None]
            np.clip(part, 0.0, 1.0, out=part)
        pieces_of(kit)
    write(os.path.join(OUT, "color.png"), colour, paint)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "gear.glb"), export_format="GLB", export_materials="NONE",
                              export_normals=True, export_texcoords=True, export_yup=True)


main()
