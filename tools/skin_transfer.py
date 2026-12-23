"""Project an unwrapped head texture from another character layout (here the
user's MetaHuman "Mason") onto a MakeHuman head.

Both are unwraps around the head, so points are compared in "angle around the
head, height" space and matched with a thin-plate spline through landmarks.
"""
import math
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Vector

# Landmarks on the MakeHuman head as (x, height below the crown) in metres, and
# the matching pixel in the 1024 px source texture (origin top-left).
FRONT = [
    ((-0.036, 0.113), (383, 389)), ((0.034, 0.113), (638, 389)),    # eyes
    ((0.000, 0.150), (511, 483)),                                    # nose tip
    ((-0.020, 0.155), (471, 512)), ((0.020, 0.155), (550, 512)),     # nostrils
    ((-0.026, 0.186), (427, 597)), ((0.026, 0.186), (597, 597)),     # mouth corners
    ((0.000, 0.180), (511, 560)), ((0.000, 0.196), (511, 637)),      # lips
    ((0.000, 0.228), (511, 731)),                                    # chin
    ((0.000, 0.100), (511, 344)), ((0.000, 0.046), (511, 190)),      # brow, forehead
]
RADIUS = 0.1        # turns angles into arc lengths comparable with heights
EAR_HEIGHT = 0.132  # below the crown
NECK = 0.31         # below the crown: where the face texture has faded out


def _spline(points: np.ndarray, values: np.ndarray):
    def kernel(a, b):
        d2 = ((a[:, None, :] - b[None, :, :]) ** 2).sum(-1)
        return 0.5 * d2 * np.log(d2 + 1e-12)

    n = len(points)
    poly = np.hstack([np.ones((n, 1)), points])
    system = np.zeros((n + 3, n + 3))
    system[:n, :n] = kernel(points, points) + np.eye(n) * 1e-7
    system[:n, n:] = poly
    system[n:, :n] = poly.T
    weights = np.linalg.solve(system, np.vstack([values, np.zeros((3, 2))]))

    def evaluate(query: np.ndarray) -> np.ndarray:
        return kernel(query, points) @ weights[:n] + np.hstack([np.ones((len(query), 1)), query]) @ weights[n:]

    return evaluate


def _pixels(image) -> np.ndarray:
    width, height = image.size
    data = np.empty(width * height * 4, dtype=np.float32)
    image.pixels.foreach_get(data)
    return data.reshape(height, width, 4)  # row 0 is the bottom of the image


def _skin_node(obj):
    for material in obj.data.materials:
        for node in material.node_tree.nodes:
            if node.type == "TEX_IMAGE" and node.image and "diffuse" in node.image.name.lower():
                return material, node
    raise RuntimeError("the body has no diffuse skin texture")


def transfer(body, source_path: Path, out_path: Path) -> None:
    mesh = body.data
    mesh.calc_loop_triangles()
    positions = np.array([body.matrix_world @ v.co for v in mesh.vertices])
    top = positions[:, 2].max()
    head = positions[(positions[:, 2] > top - 0.2) & (np.abs(positions[:, 0]) < 0.14)]
    axis_y = (head[:, 1].min() + head[:, 1].max()) * 0.5
    depsgraph = bpy.context.evaluated_depsgraph_get()

    def cylinder(x, y, z):
        return np.stack([np.arctan2(x, -(y - axis_y)) * RADIUS, z - top], axis=-1)

    control, target = [], []
    for (x, below), pixel in FRONT:
        hit, location, *_ = body.ray_cast(Vector((x, -2.0, top - below)), Vector((0, 1, 0)), depsgraph=depsgraph)
        y = location.y if hit else axis_y - RADIUS
        control.append(cylinder(x, y, top - below))
        target.append(pixel)
    half, back = math.pi / 2 * RADIUS, math.pi * RADIUS
    for side, ear_x, edge_x, crown_x in ((-1, 154, 0, 200), (1, 866, 1024, 824)):
        control += [(side * half, -EAR_HEIGHT), (side * back, -EAR_HEIGHT), (side * half, 0.0), (side * back, -NECK)]
        target += [(ear_x, 475), (edge_x, 475), (crown_x, 30), (edge_x, 960)]
    control += [(0.0, 0.0), (0.0, -NECK)]
    target += [(511, 5), (511, 960)]
    warp = _spline(np.array(control, dtype=float), np.array(target, dtype=float))

    material, node = _skin_node(body)
    original = node.image
    original.scale(2048, 2048)
    skin = _pixels(original).copy()
    source_image = bpy.data.images.load(str(source_path))
    source = _pixels(source_image)
    if source_image.is_float:
        # 16-bit files load as linear light; the skin texture is stored as sRGB.
        rgb = np.clip(source[..., :3], 0, 1)
        source[..., :3] = np.where(rgb <= 0.0031308, rgb * 12.92, 1.055 * np.power(rgb, 1 / 2.4) - 0.055)
    source_h, source_w = source.shape[:2]
    # The source has a pink strip painted in each closed eye (an eyeball edge in
    # its own layout). Cover it by blending the eyelid skin above and below.
    k = source_w / 1024
    top_row, bottom_row = source_h - 1 - int(378 * k), source_h - 1 - int(404 * k)
    for left, right in ((332, 442), (582, 692)):
        columns = slice(int(left * k), int(right * k))
        t = np.linspace(0, 1, top_row - bottom_row + 1)[:, None, None]
        source[bottom_row:top_row + 1, columns] = source[bottom_row, columns] * (1 - t) + source[top_row, columns] * t

    # Match the whole body's skin tone to the face, using the two cheeks.
    cheek = source[source_h - 540:source_h - 480, 640:700, :3].reshape(-1, 3).mean(0)
    cheek_uv = None
    hit, location, _normal, face = body.ray_cast(
        Vector((0.045, -2.0, top - 0.15)), Vector((0, 1, 0)), depsgraph=depsgraph)[:4]
    uvs = mesh.uv_layers.active.data
    if hit:
        cheek_uv = np.mean([uvs[i].uv for i in mesh.polygons[face].loop_indices], axis=0)
        u, v = int(cheek_uv[0] * 2047), int(cheek_uv[1] * 2047)
        own = skin[v - 12:v + 12, u - 12:u + 12, :3].reshape(-1, 3).mean(0)
        skin[..., :3] = np.clip(skin[..., :3] * (cheek / own), 0, 1)

    result = skin.copy()
    rng = np.random.default_rng(3)
    grain = rng.random((2048, 2048)).astype(np.float32)
    for triangle in mesh.loop_triangles:
        corners = positions[list(triangle.vertices)]
        if corners[:, 2].max() < top - NECK:
            continue
        uv = np.array([uvs[i].uv for i in triangle.loops]) * 2047.0
        low = np.floor(uv.min(0)).astype(int) - 1
        high = np.ceil(uv.max(0)).astype(int) + 1
        if (high - low).max() > 700:  # a seam, not a real triangle
            continue
        xs, ys = np.meshgrid(np.arange(low[0], high[0] + 1), np.arange(low[1], high[1] + 1))
        a, b, c = uv
        denominator = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(denominator) < 1e-9:
            continue
        w0 = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / denominator
        w1 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / denominator
        w2 = 1.0 - w0 - w1
        # A small margin past the edges hides seams between triangles.
        inside = (w0 > -0.06) & (w1 > -0.06) & (w2 > -0.06) & (xs >= 0) & (xs < 2048) & (ys >= 0) & (ys < 2048)
        if not inside.any():
            continue
        xs, ys = xs[inside], ys[inside]
        point = np.stack([w0[inside], w1[inside], w2[inside]], axis=1) @ corners
        sample = warp(cylinder(point[:, 0], point[:, 1], point[:, 2]))
        sx = np.clip(sample[:, 0], 0, 1023) * (source_w / 1024)
        sy = np.clip(sample[:, 1], 0, 1023) * (source_h / 1024)
        x0, y0 = sx.astype(int), sy.astype(int)
        x1, y1 = np.minimum(x0 + 1, source_w - 1), np.minimum(y0 + 1, source_h - 1)
        fx, fy = (sx - x0)[:, None], (sy - y0)[:, None]
        row0, row1 = source_h - 1 - y0, source_h - 1 - y1
        colour = ((source[row0, x0, :3] * (1 - fx) + source[row0, x1, :3] * fx) * (1 - fy)
                  + (source[row1, x0, :3] * (1 - fx) + source[row1, x1, :3] * fx) * fy)
        below = top - point[:, 2]
        weight = np.clip((NECK - below) / 0.06, 0, 1)[:, None]
        blended = colour * weight + skin[ys, xs, :3] * (1 - weight)
        # Shaved head: a faint shadow above the hairline and behind the ears.
        angle = np.abs(np.arctan2(point[:, 0], -(point[:, 1] - axis_y)))
        hairline = np.interp(angle, [0, 0.9, 1.5, 2.2, math.pi], [0.045, 0.06, 0.085, 0.17, 0.19])
        shaved = np.clip((hairline - below) / 0.012, 0, 1) * (0.2 + 0.28 * grain[ys, xs])
        blended = blended * (1 - shaved[:, None]) + np.array([0.1, 0.08, 0.07]) * shaved[:, None]
        result[ys, xs, :3] = blended

    baked = bpy.data.images.new("face_diffuse", 2048, 2048, alpha=True)
    result[..., 3] = 1.0
    baked.pixels.foreach_set(result.ravel())
    out_path.parent.mkdir(parents=True, exist_ok=True)
    baked.filepath_raw = str(out_path)
    baked.file_format = "PNG"
    baked.save()
    baked.pack()
    node.image = baked


def soften_eyebrows(objects) -> None:
    """The stock eyebrows are solid black; thin them out and warm them up."""
    done = set()
    for obj in objects:
        if "eyebrow" not in obj.name.lower():
            continue
        for material in obj.data.materials:
            for node in material.node_tree.nodes:
                if node.type == "TEX_IMAGE" and node.image and node.image.name not in done:
                    done.add(node.image.name)
                    data = _pixels(node.image)
                    data[..., :3] = data[..., :3] * 0.4 + np.array([0.3, 0.2, 0.15], np.float32) * 0.6
                    data[..., 3] *= 0.6
                    node.image.pixels.foreach_set(data.ravel())
                    node.image.pack()


# ---------------------------------------------------------------------------
# Likeness from a front-on reference render of the character. When the picture
# is present the head is reshaped to its proportions, the picture is projected
# onto the face, and a short haircut is added.

# Positions in the picture: pixels per metre come from the eye spacing.
EYE_SPACING = 0.070
REFERENCE_EYES = ((901.0, 394.5), (1084.0, 394.5))
EYES_BELOW = 0.113  # eye height under the crown of the unmodified head

# (x, height below crown): where it is on the stock head -> where Mason has it.
RESHAPE = [
    ((0.035, 0.113), (0.035, 0.113)), ((0.000, 0.147), (0.000, 0.155)), ((0.019, 0.155), (0.017, 0.162)),
    ((0.026, 0.186), (0.031, 0.194)), ((0.000, 0.179), (0.000, 0.184)), ((0.000, 0.186), (0.000, 0.194)),
    ((0.000, 0.197), (0.000, 0.208)), ((0.000, 0.232), (0.000, 0.254)), ((0.000, 0.098), (0.000, 0.092)),
    ((0.000, 0.000), (0.000, 0.000)), ((0.086, 0.113), (0.081, 0.113)), ((0.079, 0.186), (0.074, 0.194)),
    ((0.062, 0.220), (0.058, 0.233)), ((0.102, 0.132), (0.097, 0.123)), ((0.084, 0.060), (0.083, 0.060)),
    ((0.070, 0.265), (0.073, 0.275)), ((0.000, 0.340), (0.000, 0.340)), ((0.130, 0.340), (0.130, 0.340)),
    ((0.200, 0.200), (0.200, 0.200)),
]
HAIRLINE = ([0.0, 0.7, 1.05, 1.25, 1.38, 1.5, 1.85, 2.3, math.pi],
            [0.028, 0.033, 0.060, 0.108, 0.080, 0.074, 0.095, 0.165, 0.180])


def _crown(body) -> tuple:
    positions = np.array([body.matrix_world @ v.co for v in body.data.vertices])
    top = positions[:, 2].max()
    head = positions[(positions[:, 2] > top - 0.2) & (np.abs(positions[:, 0]) < 0.14)]
    return top, (head[:, 1].min() + head[:, 1].max()) * 0.5


def reshape(body, objects) -> None:
    top, _axis = _crown(body)
    source, target = [], []
    for before, after in RESHAPE:
        for side in ((1,) if before[0] == 0 else (1, -1)):
            source.append((before[0] * side * 10, before[1] * 10))
            target.append(((after[0] - before[0]) * side * 10, (after[1] - before[1]) * 10))
    move = _spline(np.array(source), np.array(target))
    for obj in objects:
        if obj.type != "MESH":
            continue
        matrix, inverse = obj.matrix_world, obj.matrix_world.inverted()
        points = np.array([matrix @ v.co for v in obj.data.vertices])
        below = top - points[:, 2]
        fade = np.clip((0.33 - below) / 0.05, 0, 1) * np.clip((0.19 - np.abs(points[:, 0])) / 0.05, 0, 1)
        chosen = np.nonzero(fade > 0)[0]
        if not len(chosen):
            continue
        offsets = move(np.stack([points[chosen, 0], below[chosen]], axis=1) * 10) / 10
        for index, (dx, dbelow), amount in zip(chosen, offsets, fade[chosen]):
            point = Vector(points[index]) + Vector((dx * amount, 0.0, -dbelow * amount))
            obj.data.vertices[index].co = inverse @ point
        obj.data.update()


def _sample(image: np.ndarray, x: np.ndarray, y: np.ndarray) -> np.ndarray:
    """Bilinear lookup with y counted from the top."""
    height, width = image.shape[:2]
    x, y = np.clip(x, 0, width - 1.001), np.clip(y, 0, height - 1.001)
    x0, y0 = x.astype(int), y.astype(int)
    fx, fy = (x - x0)[:, None], (y - y0)[:, None]
    r0, r1 = height - 1 - y0, height - 2 - y0
    return ((image[r0, x0, :3] * (1 - fx) + image[r0, x0 + 1, :3] * fx) * (1 - fy)
            + (image[r1, x0, :3] * (1 - fx) + image[r1, x0 + 1, :3] * fx) * fy)


def _patch(image: np.ndarray, x: int, y: int, r: int = 14) -> np.ndarray:
    height = image.shape[0]
    return image[height - y - r:height - y + r, x - r:x + r, :3].reshape(-1, 3).mean(0)


def project_reference(body, reference_path: Path, out_path: Path) -> None:
    top, axis_y = _crown(body)
    mesh = body.data
    mesh.calc_loop_triangles()
    positions = np.array([body.matrix_world @ v.co for v in mesh.vertices])
    normals = np.array([v.normal for v in mesh.vertices])
    material, node = _skin_node(body)
    skin = _pixels(node.image).copy()
    picture = _pixels(bpy.data.images.load(str(reference_path)))
    scale = (REFERENCE_EYES[1][0] - REFERENCE_EYES[0][0]) / EYE_SPACING
    centre = (REFERENCE_EYES[0][0] + REFERENCE_EYES[1][0]) * 0.5

    # Tint the existing skin so it meets the picture without a visible step.
    cheek = (_patch(picture, 870, 480) + _patch(picture, 1115, 480)) * 0.5
    uvs = mesh.uv_layers.active.data
    depsgraph = bpy.context.evaluated_depsgraph_get()
    hit, _at, _normal, face = body.ray_cast(
        Vector((0.045, -2.0, top - 0.15)), Vector((0, 1, 0)), depsgraph=depsgraph)[:4]
    if hit:
        uv = np.mean([uvs[i].uv for i in mesh.polygons[face].loop_indices], axis=0)
        own = skin[int(uv[1] * 2047) - 12:int(uv[1] * 2047) + 12,
                   int(uv[0] * 2047) - 12:int(uv[0] * 2047) + 12, :3].reshape(-1, 3).mean(0)
        skin[..., :3] = np.clip(skin[..., :3] * (cheek / own), 0, 1)

    beard_colour = _patch(picture, 995, 725, 30)
    hair_colour = _patch(picture, 995, 90, 30)
    grain = np.random.default_rng(5).random((1024, 1024)).astype(np.float32)
    result = skin.copy()
    for triangle in mesh.loop_triangles:
        ids = list(triangle.vertices)
        corners = positions[ids]
        if corners[:, 2].max() < top - NECK:
            continue
        uv = np.array([uvs[i].uv for i in triangle.loops]) * 2047.0
        low, high = np.floor(uv.min(0)).astype(int) - 1, np.ceil(uv.max(0)).astype(int) + 1
        if (high - low).max() > 700:
            continue
        a, b, c = uv
        denominator = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(denominator) < 1e-9:
            continue
        xs, ys = np.meshgrid(np.arange(low[0], high[0] + 1), np.arange(low[1], high[1] + 1))
        w0 = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / denominator
        w1 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / denominator
        w2 = 1.0 - w0 - w1
        inside = (w0 > -0.06) & (w1 > -0.06) & (w2 > -0.06) & (xs >= 0) & (xs < 2048) & (ys >= 0) & (ys < 2048)
        if not inside.any():
            continue
        xs, ys = xs[inside], ys[inside]
        weights = np.stack([w0[inside], w1[inside], w2[inside]], axis=1)
        point, normal = weights @ corners, weights @ normals[ids]
        below = top - point[:, 2]
        facing = -normal[:, 1] / np.linalg.norm(normal, axis=1)
        px = centre + point[:, 0] * scale
        py = REFERENCE_EYES[0][1] + (below - EYES_BELOW) * scale
        photo = _sample(picture, px, py)
        front = np.clip((facing - 0.3) / 0.35, 0, 1) * np.clip((0.3 - below) / 0.03, 0, 1)
        grey = (np.ptp(photo, axis=1) < 0.035) & (photo[:, 0] > 0.18) & (photo[:, 0] < 0.45)
        front = np.where(grey, 0.0, front)  # studio backdrop behind the head

        angle = np.abs(np.arctan2(point[:, 0], -(point[:, 1] - axis_y)))
        noise = grain[ys // 2, xs // 2]
        beard_top = np.interp(angle, [0, 0.5, 1.0, 1.4, 1.65], [0.205, 0.195, 0.170, 0.135, 0.105])
        beard_low = np.interp(angle, [0, 0.8, 1.4, 1.65], [0.285, 0.265, 0.215, 0.165])
        beard = (np.clip((below - beard_top) / 0.012, 0, 1) * np.clip((beard_low - below) / 0.012, 0, 1)
                 * (angle < 1.65) * (0.45 + 0.5 * noise))
        hair = np.clip((np.interp(angle, *HAIRLINE) - below) / 0.008, 0, 1) * (0.75 + 0.25 * noise)
        painted = skin[ys, xs, :3]
        painted = painted + (beard_colour * (0.6 + 0.8 * noise[:, None]) - painted) * beard[:, None]
        painted = painted + (hair_colour * (0.6 + 0.8 * noise[:, None]) - painted) * hair[:, None]
        result[ys, xs, :3] = painted + (photo - painted) * front[:, None]

    result[..., 3] = 1.0
    baked = bpy.data.images.new("mason_skin", 2048, 2048, alpha=True)
    baked.pixels.foreach_set(result.ravel())
    baked.filepath_raw = str(out_path)
    baked.file_format = "PNG"
    baked.save()
    baked.pack()
    node.image = baked
    _haircut(body, hair_colour, top, axis_y)


def _haircut(body, colour: np.ndarray, top: float, axis_y: float) -> None:
    """A short crop: the scalp copied and pushed out a few millimetres."""
    hair = body.copy()
    hair.data = body.data.copy()
    hair.name = "short_hair"
    bpy.context.collection.objects.link(hair)
    matrix, inverse = hair.matrix_world, hair.matrix_world.inverted()

    def scalp_depth(point) -> float:
        angle = abs(math.atan2(point.x, -(point.y - axis_y)))
        return float(np.interp(angle, *HAIRLINE)) - (top - point.z)

    work = bmesh.new()
    work.from_mesh(hair.data)
    def trim(limit: float) -> None:
        centres = [(face, matrix @ face.calc_center_median()) for face in work.faces]
        bmesh.ops.delete(work, geom=[f for f, c in centres if scalp_depth(c) < limit
                                     or abs(c.x) > 0.089], context="FACES")  # leave the ears clear

    trim(-0.02)
    # Finer faces near the edge give a smooth hairline instead of steps.
    bmesh.ops.subdivide_edges(work, edges=work.edges[:], cuts=3, use_grid_fill=True)
    trim(0.001)
    work.normal_update()
    moves = []
    for vertex in work.verts:
        point = matrix @ vertex.co
        edge = min(max(scalp_depth(point) / 0.02, 0.0), 1.0)
        crown = min(max((0.06 - (top - point.z)) / 0.06, 0.0), 1.0)
        moves.append((vertex, inverse @ (point + vertex.normal * (0.0008 + edge * (0.0012 + 0.007 * crown)))))
    for vertex, moved in moves:
        vertex.co = moved
    layer = work.loops.layers.uv.active
    for face in work.faces:
        for loop in face.loops:
            loop[layer].uv *= 9.0
    work.to_mesh(hair.data)
    work.free()

    size = 256
    rng = np.random.default_rng(9)
    speckle = np.ones((size, size, 4), np.float32)
    speckle[..., :3] = colour * (0.6 + 1.5 * rng.random((size, size, 1)))
    image = bpy.data.images.new("hair_speckle", size, size, alpha=True)
    image.pixels.foreach_set(speckle.ravel())
    image.pack()
    material = bpy.data.materials.new("short_hair")
    material.use_nodes = True
    texture = material.node_tree.nodes.new("ShaderNodeTexImage")
    texture.image = image
    shader = material.node_tree.nodes["Principled BSDF"]
    shader.inputs["Roughness"].default_value = 0.85
    material.node_tree.links.new(texture.outputs["Color"], shader.inputs["Base Color"])
    hair.data.materials.clear()
    hair.data.materials.append(material)
    for polygon in hair.data.polygons:
        polygon.material_index = 0
