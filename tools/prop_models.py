"""Objects modelled in Blender for places where no free scan exists.

Each function builds one object around the origin, standing on z=0, with its
front toward -Y. Used by tools/build_props.py.
"""
import math
import random
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

MATERIALS = Path(__file__).resolve().parent.parent / "assets" / "third_party" / "materials"


# --- materials ----------------------------------------------------------------

def mat(name, colour, metal=0.0, rough=0.5, alpha=1.0, glow=0.0):
    found = bpy.data.materials.get(name)
    if found:
        return found
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    shader = m.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*colour, 1.0)
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Roughness"].default_value = rough
    if alpha < 1.0:
        shader.inputs["Alpha"].default_value = alpha
        m.surface_render_method = "BLENDED"
    if glow > 0.0:
        shader.inputs["Emission Color"].default_value = (*colour, 1.0)
        shader.inputs["Emission Strength"].default_value = glow
    return m


def photo(name, texture_set, metal=0.0, rough=0.6):
    """A photographed surface, mapped one texture per metre."""
    found = bpy.data.materials.get(name)
    if found:
        return found
    m = mat(name, (1, 1, 1), metal, rough)
    nodes, links = m.node_tree.nodes, m.node_tree.links
    shader = nodes["Principled BSDF"]
    for kind, socket in (("Color", "Base Color"), ("NormalGL", None)):
        path = MATERIALS / texture_set / f"{kind}.jpg"
        if not path.exists():
            continue
        image = bpy.data.images.load(str(path))
        image.scale(512, 512)
        image.pack()
        node = nodes.new("ShaderNodeTexImage")
        node.image = image
        if socket:
            links.new(node.outputs["Color"], shader.inputs[socket])
        else:
            image.colorspace_settings.name = "Non-Color"
            bump = nodes.new("ShaderNodeNormalMap")
            links.new(node.outputs["Color"], bump.inputs["Color"])
            links.new(bump.outputs["Normal"], shader.inputs["Normal"])
    return m


def wood():
    return photo("wood", "Wood049", 0.0, 0.45)


def brushed():
    return photo("brushed_steel", "Metal032", 0.9, 0.35)


def steel():
    return mat("steel", (0.55, 0.57, 0.6), 0.95, 0.28)


def dark():
    return mat("dark_metal", (0.03, 0.033, 0.04), 0.7, 0.42)


def black():
    return mat("black_plastic", (0.012, 0.012, 0.014), 0.0, 0.4)


def white():
    return mat("white_enamel", (0.78, 0.79, 0.78), 0.1, 0.3)


def brass():
    return mat("brass", (0.72, 0.5, 0.17), 1.0, 0.24)


def gold():
    return mat("gold", (0.95, 0.66, 0.2), 1.0, 0.18)


def glass():
    return mat("glass", (0.5, 0.65, 0.7), 0.4, 0.03, alpha=0.16)


def screen():
    return mat("screen", (0.02, 0.08, 0.12), 0.3, 0.06, glow=0.5)


def lamp():
    return mat("lamp", (1.0, 0.93, 0.78), 0.0, 0.3, glow=2.5)


def marble():
    return mat("marble", (0.62, 0.59, 0.53), 0.05, 0.12)


# --- shapes -------------------------------------------------------------------

def _object(work, material, name="part", smooth=True):
    bmesh.ops.recalc_face_normals(work, faces=work.faces)
    # Box projection, one unit of texture per metre.
    uv = work.loops.layers.uv.verify()
    for face in work.faces:
        axis = max(range(3), key=lambda i: abs(face.normal[i]))
        for loop in face.loops:
            co = loop.vert.co
            loop[uv].uv = [(co.y, co.z), (co.x, co.z), (co.x, co.y)][axis]
    mesh = bpy.data.meshes.new(name)
    work.to_mesh(mesh)
    work.free()
    mesh.materials.append(material)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    if smooth:
        for polygon in mesh.polygons:
            polygon.use_smooth = True
        mesh.set_sharp_from_angle(angle=math.radians(40))
    return obj


def box(size, at, material, bevel=0.012, turn=None):
    work = bmesh.new()
    bmesh.ops.create_cube(work, size=1.0)
    bmesh.ops.scale(work, vec=size, verts=work.verts)
    if bevel > 0:
        bmesh.ops.bevel(work, geom=work.edges[:], offset=min(bevel, min(size) * 0.45), segments=2,
                        affect="EDGES", profile=0.7)
    if turn:
        bmesh.ops.rotate(work, verts=work.verts, matrix=turn, cent=(0, 0, 0))
    bmesh.ops.translate(work, vec=at, verts=work.verts)
    return _object(work, material)


def lathe(profile, at, material, segments=20, axis="z"):
    """Spin a (radius, height) outline about an axis."""
    work = bmesh.new()
    rings = []
    for i in range(segments):
        a = math.tau * i / segments
        rings.append([work.verts.new((r * math.cos(a), r * math.sin(a), z)) for r, z in profile])
    for i in range(segments):
        a, b = rings[i], rings[(i + 1) % segments]
        for k in range(len(profile) - 1):
            work.faces.new((a[k], b[k], b[k + 1], a[k + 1]))
    bmesh.ops.remove_doubles(work, verts=work.verts, dist=0.0001)
    if axis == "y":  # height runs toward the front
        bmesh.ops.rotate(work, verts=work.verts, matrix=Matrix.Rotation(math.pi / 2, 3, "X"), cent=(0, 0, 0))
    elif axis == "x":
        bmesh.ops.rotate(work, verts=work.verts, matrix=Matrix.Rotation(math.pi / 2, 3, "Y"), cent=(0, 0, 0))
    bmesh.ops.translate(work, vec=at, verts=work.verts)
    return _object(work, material)


def cyl(radius, height, at, material, segments=20, axis="z", bevel=0.008):
    b = min(bevel, radius * 0.4, height * 0.4)
    half = height / 2
    return lathe([(0.0, -half), (radius - b, -half), (radius, -half + b), (radius, half - b),
                  (radius - b, half), (0.0, half)], at, material, segments, axis)


def tube(points, radius, material, resolution=8):
    """A pipe or hose through the given points."""
    curve = bpy.data.curves.new("tube", "CURVE")
    curve.dimensions = "3D"
    spline = curve.splines.new("BEZIER")
    spline.bezier_points.add(len(points) - 1)
    for point, co in zip(spline.bezier_points, points):
        point.co = co
        point.handle_left_type = point.handle_right_type = "AUTO"
    curve.bevel_depth = radius
    curve.bevel_resolution = 2
    curve.resolution_u = resolution
    curve.use_fill_caps = True
    holder = bpy.data.objects.new("tube", curve)
    bpy.context.scene.collection.objects.link(holder)
    bpy.context.view_layer.update()
    mesh = bpy.data.meshes.new_from_object(holder.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(holder)
    mesh.materials.clear()
    mesh.materials.append(material)
    obj = bpy.data.objects.new("tube", mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def ring(major, minor, at, material, turn=None, segments=20, sides=8):
    work = bmesh.new()
    rings = []
    for i in range(segments):
        a = math.tau * i / segments
        rings.append([work.verts.new(((major + minor * math.cos(t)) * math.cos(a),
                                      (major + minor * math.cos(t)) * math.sin(a), minor * math.sin(t)))
                      for t in (math.tau * k / sides for k in range(sides))])
    for i in range(segments):
        a, b = rings[i], rings[(i + 1) % segments]
        for k in range(sides):
            work.faces.new((a[k], b[k], b[(k + 1) % sides], a[(k + 1) % sides]))
    if turn:
        bmesh.ops.rotate(work, verts=work.verts, matrix=turn, cent=(0, 0, 0))
    bmesh.ops.translate(work, vec=at, verts=work.verts)
    return _object(work, material)


def text(string, at, size, material):
    """Flat lettering facing -Y."""
    curve = bpy.data.curves.new("text", "FONT")
    curve.body = string
    curve.size = size
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    curve.resolution_u = 3
    holder = bpy.data.objects.new("text", curve)
    bpy.context.scene.collection.objects.link(holder)
    bpy.context.view_layer.update()
    mesh = bpy.data.meshes.new_from_object(holder.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(holder)
    mesh.transform(Matrix.Translation(at) @ Matrix.Rotation(math.pi / 2, 4, "X"))
    mesh.materials.clear()
    mesh.materials.append(material)
    obj = bpy.data.objects.new("text", mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def bottle(at, liquid, scale=1.0):
    lathe([(0.0, 0.0), (0.033 * scale, 0.0), (0.035 * scale, 0.13 * scale), (0.014 * scale, 0.19 * scale),
           (0.013 * scale, 0.215 * scale), (0.0, 0.215 * scale)], at, liquid, 8)
    cyl(0.036 * scale, 0.05 * scale, (at[0], at[1], at[2] + 0.075 * scale), white(), 8, bevel=0)


def drink_colours():
    return [mat(f"drink{i}", c, 0.2, 0.15) for i, c in enumerate(
        [(0.5, 0.02, 0.02), (0.02, 0.2, 0.55), (0.85, 0.35, 0.02), (0.03, 0.35, 0.1), (0.6, 0.55, 0.05),
         (0.12, 0.04, 0.02)])]


# --- the station --------------------------------------------------------------

def fuel_pump():
    red = mat("pump_red", (0.55, 0.03, 0.02), 0.35, 0.3)
    box((0.95, 0.55, 0.14), (0, 0, 0.07), dark(), 0.02)
    box((0.8, 0.44, 0.95), (0, 0, 0.62), white(), 0.04)
    box((0.82, 0.46, 0.1), (0, 0, 0.3), red, 0.015)
    box((0.74, 0.4, 0.55), (0, 0, 1.37), red, 0.05)
    box((0.86, 0.5, 0.2), (0, 0, 1.76), white(), 0.07)
    for face in (-1, 1):
        y = face * 0.205
        box((0.5, 0.02, 0.24), (0, y, 1.47), screen(), 0.006)
        for i, price in enumerate(("1.89", "2.04", "1.76")):
            x = -0.2 + i * 0.2
            box((0.15, 0.02, 0.11), (x, y, 1.21), black(), 0.008)
            if face < 0:
                text(price, (x, y - 0.012, 1.21), 0.055, lamp())
        for i in range(12):
            box((0.028, 0.012, 0.028), (-0.04 + (i % 3) * 0.04, face * 0.227, 0.98 - (i // 3) * 0.042), steel(), 0.006)
        if face < 0:
            text("HALCYON", (0, -0.253, 1.76), 0.09, red)
    for side, grip in ((-1, mat("grip_green", (0.02, 0.3, 0.1), 0.1, 0.4)), (1, black())):
        x = side * 0.43
        box((0.07, 0.2, 0.3), (x, 0, 0.98), dark(), 0.02)
        box((0.09, 0.07, 0.17), (x + side * 0.03, -0.02, 1.06), grip, 0.025)
        tube([(x + side * 0.03, -0.04, 1.11), (x + side * 0.05, -0.13, 1.16), (x + side * 0.05, -0.2, 1.12)], 0.016, steel())
        tube([(x + side * 0.03, 0.0, 0.98), (x + side * 0.16, 0.04, 0.5), (x + side * 0.1, 0.08, 0.2),
              (x + side * 0.02, 0.06, 0.55), (side * 0.38, 0.08, 1.6)], 0.022, black(), 14)


def pump_island():
    kerb = mat("island_concrete", (0.36, 0.35, 0.33), 0.0, 0.85)
    yellow = mat("safety_yellow", (0.85, 0.55, 0.02), 0.2, 0.4)
    box((2.3, 0.95, 0.14), (0, 0, 0.07), kerb, 0.06)
    for side in (-1, 1):
        x = side * 1.02
        tube([(x, -0.34, 0.1), (x, -0.34, 0.72), (x, -0.2, 0.86), (x, 0.2, 0.86), (x, 0.34, 0.72), (x, 0.34, 0.1)],
             0.045, yellow)


def forecourt_canopy():
    red = mat("pump_red", (0.55, 0.03, 0.02), 0.35, 0.3)
    box((20.0, 6.4, 0.42), (0, 0, 4.36), white(), 0.05)
    box((20.1, 6.5, 0.14), (0, 0, 4.45), red, 0.04)
    box((20.06, 6.46, 0.05), (0, 0, 4.2), steel(), 0.015)
    text("HALCYON FUEL", (0, -3.27, 4.31), 0.24, red)
    for x in range(-8, 9, 4):
        for y in (-1.7, 1.7):
            box((0.9, 0.55, 0.04), (x, y, 4.14), steel(), 0.01)
            box((0.76, 0.42, 0.03), (x, y, 4.125), lamp(), 0.006)
    for x in (-8.0, 8.0):
        cyl(0.17, 4.1, (x, 0, 2.05), white(), 24)
        cyl(0.26, 0.18, (x, 0, 0.09), steel(), 24)
        cyl(0.19, 0.5, (x, 0, 0.55), red, 24)


def price_sign():
    red = mat("pump_red", (0.55, 0.03, 0.02), 0.35, 0.3)
    cyl(0.09, 2.6, (-0.6, 0, 1.3), steel(), 16)
    cyl(0.09, 2.6, (0.6, 0, 1.3), steel(), 16)
    box((1.8, 0.2, 2.0), (0, 0, 3.4), white(), 0.08)
    box((1.82, 0.22, 0.5), (0, 0, 4.15), red, 0.05)
    text("HALCYON", (0, -0.115, 4.15), 0.27, white())
    for i, (label, price) in enumerate((("UNLEADED", "1.89"), ("PREMIUM", "2.04"), ("DIESEL", "1.76"))):
        z = 3.55 - i * 0.45
        text(label, (-0.34, -0.112, z), 0.14, black())
        box((0.62, 0.03, 0.3), (0.47, -0.1, z), black(), 0.01)
        text(price, (0.47, -0.125, z), 0.21, lamp())


# --- shops --------------------------------------------------------------------

def gondola():
    """A double-sided shelf unit. Shelf tops are at 0.16, 0.57, 0.98 and 1.39 m."""
    frame = mat("rack_grey", (0.42, 0.44, 0.45), 0.5, 0.4)
    strip = mat("price_strip", (0.8, 0.12, 0.08), 0.1, 0.4)
    ticket = mat("price_ticket", (0.85, 0.82, 0.6), 0.0, 0.6)
    box((1.2, 0.86, 0.12), (0, 0, 0.06), dark(), 0.015)
    box((1.2, 0.03, 1.66), (0, 0, 0.93), frame, 0.004)
    for x in (-0.59, 0.59):
        box((0.035, 0.07, 1.72), (x, 0, 0.92), dark(), 0.006)
    for level, top in enumerate((0.16, 0.57, 0.98, 1.39)):
        depth = 0.42 if level == 0 else 0.36
        for side in (-1, 1):
            box((1.18, depth, 0.025), (0, side * (depth / 2 + 0.015), top - 0.0125), frame, 0.004)
            box((1.18, 0.012, 0.045), (0, side * (depth + 0.018), top - 0.022), strip, 0.003)
            for i in range(5):
                box((0.085, 0.006, 0.03), (-0.44 + i * 0.22, side * (depth + 0.027), top - 0.022), ticket, 0.001)


def drinks_fridge():
    body = mat("fridge_body", (0.05, 0.06, 0.08), 0.5, 0.3)
    box((1.3, 0.05, 2.1), (0, 0.31, 1.05), body, 0.01)
    for x in (-0.63, 0.63):
        box((0.04, 0.66, 2.1), (x, 0, 1.05), body, 0.012)
    box((1.3, 0.66, 0.16), (0, 0, 0.08), body, 0.015)
    box((1.3, 0.66, 0.28), (0, 0, 1.96), body, 0.02)
    box((1.16, 0.015, 0.19), (0, -0.335, 1.96), mat("sign_blue", (0.03, 0.3, 0.75), 0.0, 0.3, glow=1.2), 0.004)
    text("COLD DRINKS", (0, -0.348, 1.96), 0.11, white())
    box((1.2, 0.02, 1.62), (0, 0.28, 0.98), mat("fridge_light", (0.75, 0.82, 0.86), 0.0, 0.5, glow=0.45), 0)
    colours = drink_colours()
    rng = random.Random(4)
    for level in range(4):
        z = 0.19 + level * 0.4
        box((1.22, 0.5, 0.012), (0, 0.02, z), steel(), 0.002)
        for i in range(12):
            bottle((-0.55 + i * 0.1, -0.12, z + 0.008), colours[(i // 3 + level * 2) % len(colours)], rng.uniform(1.15, 1.4))
    for x in (-0.31, 0.31):
        for dx in (-0.29, 0.29):
            box((0.035, 0.03, 1.66), (x + dx, -0.31, 0.99), steel(), 0.008)
        for z in (0.17, 1.81):
            box((0.61, 0.03, 0.035), (x, -0.31, z), steel(), 0.008)
        box((0.55, 0.008, 1.61), (x, -0.31, 0.99), glass(), 0)
        cyl(0.012, 0.5, (x + (0.23 if x < 0 else -0.23), -0.345, 1.0), steel(), 10)


def vending_machine():
    body = mat("vending_red", (0.45, 0.02, 0.02), 0.4, 0.3)
    box((0.95, 0.72, 1.9), (0, 0.02, 0.95), body, 0.06)
    box((0.62, 0.02, 1.35), (-0.11, -0.345, 1.15), black(), 0.01)
    colours = drink_colours()
    for level in range(5):
        z = 0.56 + level * 0.25
        box((0.6, 0.06, 0.012), (-0.11, -0.37, z), steel(), 0.002)
        for i in range(6):
            x = -0.36 + i * 0.1
            cyl(0.032, 0.12, (x, -0.372, z + 0.067), colours[(i + level) % len(colours)], 12)
            cyl(0.026, 0.008, (x, -0.372, z + 0.131), steel(), 12)
    box((0.64, 0.008, 1.37), (-0.11, -0.41, 1.15), glass(), 0)
    box((0.2, 0.03, 1.1), (0.33, -0.345, 1.2), dark(), 0.01)
    box((0.14, 0.015, 0.09), (0.33, -0.365, 1.62), screen(), 0.004)
    for i in range(12):
        box((0.032, 0.015, 0.032), (0.29 + (i % 3) * 0.042, -0.365, 1.48 - (i // 3) * 0.045), steel(), 0.006)
    box((0.09, 0.02, 0.012), (0.33, -0.365, 1.2), black(), 0.002)
    box((0.5, 0.03, 0.17), (-0.11, -0.345, 0.27), black(), 0.03)
    text("FIZZ", (-0.11, -0.345, 1.87), 0.1, white())


def atm():
    body = mat("atm_body", (0.04, 0.12, 0.3), 0.4, 0.3)
    box((0.75, 0.55, 1.75), (0, 0.04, 0.875), body, 0.05)
    box((0.62, 0.06, 0.5), (0, -0.25, 1.32), dark(), 0.02)
    box((0.36, 0.012, 0.27), (0, -0.287, 1.36), screen(), 0.006)
    for side in (-1, 1):
        for i in range(4):
            box((0.045, 0.012, 0.03), (side * 0.23, -0.287, 1.44 - i * 0.06), steel(), 0.005)
    box((0.62, 0.24, 0.06), (0, -0.33, 1.0), steel(), 0.015, Matrix.Rotation(math.radians(14), 3, "X"))
    for i in range(12):
        box((0.045, 0.038, 0.012), (-0.06 + (i % 3) * 0.06, -0.37 + (i // 3) * 0.045, 1.028 + (i // 3) * 0.011),
            black(), 0.004, Matrix.Rotation(math.radians(14), 3, "X"))
    box((0.2, 0.015, 0.018), (-0.17, -0.245, 0.83), black(), 0.003)
    box((0.14, 0.015, 0.018), (0.2, -0.245, 0.83), lamp(), 0.003)
    box((0.64, 0.04, 0.16), (0, -0.24, 1.66), mat("atm_sign", (0.8, 0.8, 0.82), 0.0, 0.3, glow=0.6), 0.008)
    text("MERIDIAN CASH", (0, -0.265, 1.66), 0.062, body)


def display_case():
    velvet = photo("velvet", "Fabric030", 0.0, 0.95)
    gems = [mat("ruby", (0.6, 0.01, 0.05), 0.6, 0.04, glow=0.25), mat("sapphire", (0.02, 0.1, 0.7), 0.6, 0.04, glow=0.25),
            mat("emerald", (0.01, 0.45, 0.15), 0.6, 0.04, glow=0.25), mat("diamond", (0.85, 0.92, 1.0), 0.9, 0.02, glow=0.3)]
    box((1.6, 0.75, 0.1), (0, 0, 0.05), dark(), 0.01)
    box((1.56, 0.72, 0.68), (0, 0, 0.44), wood(), 0.015)
    for i in range(3):
        box((0.44, 0.012, 0.48), (-0.5 + i * 0.5, -0.362, 0.44), wood(), 0.008)
        cyl(0.012, 0.012, (-0.34 + i * 0.5, -0.374, 0.5), brass(), 10, "y")
    box((1.62, 0.78, 0.035), (0, 0, 0.797), brass(), 0.01)
    box((1.5, 0.66, 0.03), (0, 0, 0.83), velvet, 0.008)
    for x in (-0.785, 0.785):
        for y in (-0.37, 0.37):
            box((0.022, 0.022, 0.34), (x, y, 0.98), brass(), 0.004)
    for y in (-0.37, 0.37):
        box((1.59, 0.022, 0.022), (0, y, 1.15), brass(), 0.004)
    for x in (-0.785, 0.785):
        box((0.022, 0.74, 0.022), (x, 0, 1.15), brass(), 0.004)
    for y in (-0.37, 0.37):
        box((1.56, 0.005, 0.31), (0, y, 0.985), glass(), 0)
    box((1.56, 0.74, 0.005), (0, 0, 1.155), glass(), 0)
    # Rings in rows, then two necklaces on busts.
    for i in range(6):
        for j in range(3):
            x, y = -0.66 + i * 0.1, -0.2 + j * 0.16
            box((0.045, 0.045, 0.03), (x, y, 0.86), velvet, 0.01)
            ring(0.018, 0.0045, (x, y, 0.89), gold(), Matrix.Rotation(math.pi / 2, 3, "X"), 14, 6)
            lathe([(0, 0), (0.009, 0.007), (0.006, 0.012), (0, 0.012)], (x, y, 0.904), gems[(i + j) % 4], 6)
    for x in (0.2, 0.55):
        lathe([(0.0, 0.0), (0.085, 0.0), (0.075, 0.07), (0.035, 0.13), (0.032, 0.2), (0.0, 0.2)], (x, 0.05, 0.845), velvet, 14)
        tilt = Matrix.Rotation(math.radians(58), 3, "X")
        ring(0.058, 0.0055, (x, 0.0, 0.965), gold(), tilt, 28, 6)
        lathe([(0, 0), (0.017, 0.014), (0.011, 0.024), (0, 0.024)], (x, -0.04, 0.905), gems[3 if x < 0.4 else 0], 8)


def shop_counter():
    """Two metres of counter; the customer side is -Y."""
    box((1.94, 0.6, 0.08), (0, 0.03, 0.04), dark(), 0.008)
    box((2.0, 0.66, 0.9), (0, 0, 0.53), wood(), 0.012)
    for i in range(4):
        box((0.42, 0.016, 0.7), (-0.735 + i * 0.49, -0.335, 0.53), wood(), 0.01)
    box((2.08, 0.78, 0.05), (0, -0.02, 1.005), marble(), 0.014)
    box((2.02, 0.02, 0.025), (0, -0.345, 0.13), brass(), 0.004)


def teller_counter():
    box((2.0, 0.66, 1.05), (0, 0, 0.525), marble(), 0.012)
    for i in range(3):
        box((0.56, 0.02, 0.76), (-0.65 + i * 0.65, -0.335, 0.52), wood(), 0.012)
    box((2.06, 0.8, 0.055), (0, -0.04, 1.078), mat("black_marble", (0.025, 0.025, 0.03), 0.1, 0.08), 0.014)
    for x in (-0.99, 0.0, 0.99):
        box((0.045, 0.045, 0.86), (x, 0, 1.53), brass(), 0.008)
    box((2.02, 0.05, 0.06), (0, 0, 1.99), brass(), 0.01)
    for x in (-0.5, 0.5):
        box((0.93, 0.008, 0.66), (x, 0, 1.6), glass(), 0)
        for i in range(9):
            cyl(0.007, 0.17, (x - 0.32 + i * 0.08, 0, 1.19), brass(), 8)
        box((0.3, 0.22, 0.012), (x, -0.16, 1.112), steel(), 0.005)
        box((0.36, 0.03, 0.24), (x, 0.2, 1.3), black(), 0.01)
        cyl(0.018, 0.1, (x, 0.22, 1.15), black(), 10)
    text("TELLER", (0, -0.36, 0.95), 0.09, brass())


def vault_door():
    frame = mat("vault_frame", (0.22, 0.23, 0.25), 0.9, 0.35)
    lathe([(1.3, -0.1), (1.62, -0.1), (1.62, 0.06), (1.55, 0.12), (1.36, 0.12), (1.3, 0.04)],
          (0, 0, 1.62), frame, 56, "y")
    cyl(1.3, 0.2, (0, -0.06, 1.62), brushed(), 56, "y", 0.04)
    for radius in (1.08, 0.72, 0.34):
        ring(radius, 0.028, (0, -0.17, 1.62), steel(), Matrix.Rotation(math.pi / 2, 3, "X"), 56, 8)
    for i in range(20):
        a = math.tau * i / 20
        cyl(0.042, 0.07, (1.19 * math.cos(a), -0.18, 1.62 + 1.19 * math.sin(a)), steel(), 12, "y")
    cyl(0.14, 0.2, (0, -0.25, 1.62), steel(), 24, "y")
    ring(0.4, 0.028, (0, -0.31, 1.62), brass(), Matrix.Rotation(math.pi / 2, 3, "X"), 40, 8)
    for i in range(6):
        a = math.tau * i / 6 + 0.3
        tip = (0.46 * math.cos(a), -0.31, 1.62 + 0.46 * math.sin(a))
        tube([(0, -0.31, 1.62), tip], 0.018, brass())
        cyl(0.034, 0.05, tip, brass(), 10, "y")
    for x, z in ((-0.55, 1.1), (0.55, 1.1)):
        cyl(0.11, 0.07, (x, -0.19, z), dark(), 28, "y")
        cyl(0.035, 0.09, (x, -0.2, z), brass(), 14, "y")
    for z in (0.95, 2.3):
        box((0.34, 0.16, 0.18), (-1.36, -0.12, z), frame, 0.03)
    cyl(0.07, 1.75, (-1.5, -0.14, 1.62), steel(), 16)


def reception_desk():
    """A curved front desk about four metres wide."""
    top = mat("black_marble", (0.025, 0.025, 0.03), 0.1, 0.08)
    for i in range(13):
        a = math.radians(-36 + i * 6)
        centre = Vector((3.4 * math.sin(a), 3.4 * (1 - math.cos(a)) - 0.3, 0))
        turn = Matrix.Rotation(a, 3, "Z")
        box((0.37, 0.3, 1.0), centre + Vector((0, 0, 0.56)), wood(), 0.008, turn)
        box((0.38, 0.32, 0.06), centre + Vector((0, 0, 0.04)), steel(), 0.006, turn)
        box((0.38, 0.46, 0.06), centre + Vector((0, 0.02, 1.09)), top, 0.012, turn)
        box((0.36, 0.01, 0.025), centre + turn @ Vector((0, -0.155, 0.2)), lamp(), 0.003, turn)
    for x in (-0.8, 0.8):
        box((0.5, 0.035, 0.32), (x, 0.35, 1.05), black(), 0.01)


def lift_doors():
    box((1.95, 0.1, 2.72), (0, 0.06, 1.36), dark(), 0.02)
    for x in (-0.405, 0.405):
        box((0.79, 0.05, 2.36), (x, -0.01, 1.2), brushed(), 0.008)
    for x in (-0.87, 0.87):
        box((0.1, 0.12, 2.5), (x, -0.02, 1.25), steel(), 0.015)
    box((1.84, 0.12, 0.1), (0, -0.02, 2.45), steel(), 0.015)
    box((0.5, 0.03, 0.14), (0, -0.04, 2.6), black(), 0.008)
    text("G", (-0.1, -0.058, 2.6), 0.1, lamp())
    text("▲", (0.1, -0.058, 2.6), 0.08, lamp())
    box((0.13, 0.03, 0.3), (1.1, 0.0, 1.15), steel(), 0.008)
    for z in (1.2, 1.1):
        cyl(0.028, 0.02, (1.1, -0.02, z), lamp(), 12, "y")


def gun_rack():
    """A slatted wall board with pegs; rifles hang on it in the game."""
    box((2.4, 0.06, 1.9), (0, 0.03, 1.45), dark(), 0.01)
    for i in range(12):
        box((2.34, 0.02, 0.145), (0, -0.008, 0.58 + i * 0.158), wood(), 0.006)
    for level in range(4):
        z = 0.82 + level * 0.4
        for x in (-0.75, -0.15, 0.45, 1.0):
            cyl(0.014, 0.12, (x, -0.075, z), steel(), 8, "y")
    for x in (-1.22, 1.22):
        box((0.05, 0.12, 1.98), (x, 0, 1.45), steel(), 0.008)
    box((2.5, 0.42, 0.5), (0, -0.16, 0.25), wood(), 0.02)
    for i in range(4):
        box((0.56, 0.015, 0.36), (-0.9 + i * 0.6, -0.375, 0.25), wood(), 0.008)
        cyl(0.012, 0.14, (-0.9 + i * 0.6, -0.392, 0.36), brass(), 10, "x")


def kitchen_unit():
    """2.4 m of base and wall cupboards with a sink and tap."""
    door = mat("cupboard", (0.55, 0.62, 0.58), 0.05, 0.35)
    box((2.4, 0.56, 0.1), (0, 0.03, 0.05), dark(), 0.008)
    box((2.4, 0.6, 0.76), (0, 0, 0.48), door, 0.008)
    for i in range(4):
        x = -0.9 + i * 0.6
        box((0.56, 0.018, 0.54), (x, -0.305, 0.39), door, 0.012)
        box((0.56, 0.018, 0.15), (x, -0.305, 0.76), door, 0.01)
        cyl(0.008, 0.18, (x, -0.33, 0.62), steel(), 8, "x")
        cyl(0.008, 0.18, (x, -0.33, 0.76), steel(), 8, "x")
    box((2.46, 0.66, 0.045), (0, -0.015, 0.885), wood(), 0.012)
    box((0.66, 0.44, 0.012), (-0.45, -0.02, 0.912), steel(), 0.006)
    box((0.54, 0.34, 0.006), (-0.45, -0.035, 0.92), dark(), 0.04)
    tube([(-0.45, 0.19, 0.91), (-0.45, 0.19, 1.18), (-0.45, 0.08, 1.24), (-0.45, -0.02, 1.16)], 0.018, steel())
    for x in (-0.33, -0.57):
        cyl(0.018, 0.045, (x, 0.2, 0.935), steel(), 10)
    box((2.4, 0.34, 0.68), (0, 0.13, 1.86), door, 0.01)
    for i in range(4):
        x = -0.9 + i * 0.6
        box((0.57, 0.018, 0.64), (x, -0.045, 1.86), door, 0.012)
        cyl(0.008, 0.14, (x + 0.22, -0.07, 1.62), steel(), 8, "x")
    for i in range(16):  # tiled splashback
        for j in range(3):
            box((0.147, 0.012, 0.147), (-1.125 + i * 0.15, 0.29, 0.99 + j * 0.15), white(), 0.006)


def rug():
    weave = mat("rug_red", (0.22, 0.03, 0.02), 0.0, 1.0)
    cream = mat("rug_cream", (0.55, 0.45, 0.3), 0.0, 1.0)
    for size, z, m in (((3.0, 2.1), 0.006, weave), ((2.72, 1.82), 0.009, cream), ((2.56, 1.66), 0.012, weave),
                       ((1.3, 0.8), 0.015, cream), ((1.14, 0.64), 0.018, weave)):
        box((*size, 0.008), (0, 0, z), m, 0.002)
    for i in range(70):
        for side in (-1, 1):
            box((0.09, 0.012, 0.005), (side * 1.54, -1.02 + i * 0.0296, 0.005), cream, 0)


def car_lift():
    yellow = mat("safety_yellow", (0.85, 0.55, 0.02), 0.2, 0.4)
    for side in (-1, 1):
        x = side * 1.55
        box((0.5, 0.75, 0.04), (x, 0, 0.02), dark(), 0.008)
        box((0.24, 0.3, 2.8), (x, 0, 1.42), yellow, 0.025)
        box((0.06, 0.1, 2.5), (x - side * 0.14, 0, 1.3), dark(), 0.008)
        box((0.26, 0.36, 0.34), (x - side * 0.13, 0, 0.42), dark(), 0.03)
        for dy in (-1, 1):
            tip = Vector((x - side * 0.82, dy * 0.66, 0.3))
            tube([(x - side * 0.2, dy * 0.12, 0.3), tip], 0.05, yellow)
            cyl(0.09, 0.07, (tip.x, tip.y, 0.37), black(), 16)
    box((0.34, 0.24, 0.55), (-1.83, 0, 1.3), dark(), 0.04)
    box((3.34, 0.07, 0.07), (0, 0, 2.84), yellow, 0.012)
    tube([(-1.55, 0.1, 2.8), (0, 0.1, 2.76), (1.55, 0.1, 2.8)], 0.012, black())


# --- the street ---------------------------------------------------------------

def street_lamp():
    post = mat("lamp_post", (0.035, 0.05, 0.055), 0.7, 0.4)
    lathe([(0.0, 0.0), (0.17, 0.0), (0.17, 0.06), (0.13, 0.12), (0.12, 0.6), (0.09, 0.66), (0.075, 0.72),
           (0.055, 4.6), (0.07, 4.64), (0.05, 4.7), (0.0, 4.7)], (0, 0, 0), post, 14)
    tube([(0, 0, 4.6), (0, -0.1, 5.15), (0, -0.55, 5.35), (0, -0.95, 5.2)], 0.035, post, 12)
    tube([(0, 0, 4.2), (0, -0.25, 4.75), (0, -0.55, 5.3)], 0.014, post, 10)
    lathe([(0.0, 0.14), (0.07, 0.13), (0.2, 0.02), (0.22, -0.03), (0.16, -0.04), (0.0, -0.04)], (0, -0.95, 5.14), post, 16)
    lathe([(0.0, -0.13), (0.09, -0.11), (0.14, -0.04), (0.0, -0.04)], (0, -0.95, 5.14), lamp(), 16)


def traffic_light():
    post = mat("lamp_post", (0.035, 0.05, 0.055), 0.7, 0.4)
    yellow = mat("signal_yellow", (0.75, 0.45, 0.01), 0.3, 0.4)
    cyl(0.14, 0.12, (0, 0, 0.06), post, 16)
    cyl(0.07, 3.3, (0, 0, 1.7), post, 16)
    box((0.36, 0.26, 1.02), (0, 0, 3.84), yellow, 0.06)
    colours = [("red_lit", (1.0, 0.05, 0.02), 3.0), ("amber_off", (0.22, 0.13, 0.01), 0.0),
               ("green_off", (0.01, 0.14, 0.05), 0.0)]
    for i, (name, colour, glow) in enumerate(colours):
        z = 4.15 - i * 0.31
        cyl(0.105, 0.03, (0, -0.135, z), black(), 20, "y")
        cyl(0.087, 0.035, (0, -0.15, z), mat(name, colour, 0.1, 0.15, glow=glow), 20, "y")
        for k in range(9):  # sun visor
            a = math.radians(10 + k * 20)
            box((0.042, 0.13, 0.008), (0.11 * math.cos(a), -0.2, z + 0.11 * math.sin(a)), black(), 0.002,
                Matrix.Rotation(math.pi / 2 - a, 3, "Y"))
    box((0.13, 0.09, 0.2), (0, -0.09, 1.15), yellow, 0.015)
    cyl(0.028, 0.02, (0, -0.14, 1.12), steel(), 12, "y")


def bus_shelter():
    post = mat("lamp_post", (0.035, 0.05, 0.055), 0.7, 0.4)
    for x in (-1.6, 1.6):
        for y in (-0.55, 0.6):
            cyl(0.045, 2.45, (x, y, 1.225), post, 12)
    box((3.55, 1.6, 0.09), (0, -0.02, 2.5), post, 0.03)
    box((3.4, 1.45, 0.03), (0, -0.02, 2.56), glass(), 0)
    for x in (-1.07, 0.0, 1.07):
        box((1.02, 0.012, 1.85), (x, 0.6, 1.22), glass(), 0)
    for x in (-1.6, 1.6):
        box((0.012, 0.95, 1.85), (x, 0.05, 1.22), glass(), 0)
    for i in range(4):
        box((2.4, 0.075, 0.035), (0, 0.22 + i * 0.09, 0.5), wood(), 0.008)
    for x in (-1.05, 0.0, 1.05):
        box((0.06, 0.34, 0.47), (x, 0.36, 0.235), post, 0.012)
    box((0.62, 0.04, 0.95), (-1.0, 0.57, 1.45), mat("poster", (0.06, 0.25, 0.5), 0.0, 0.4, glow=0.4), 0.008)
    text("METRO\nLINE 7", (-1.0, 0.545, 1.5), 0.13, white())
    box((0.9, 0.05, 0.2), (1.1, -0.79, 2.5), mat("poster", (0.06, 0.25, 0.5), 0.0, 0.4, glow=0.4), 0.01)
    text("BUS STOP", (1.1, -0.82, 2.5), 0.12, white())


def mailbox():
    blue = mat("mail_blue", (0.015, 0.08, 0.32), 0.4, 0.3)
    for x in (-0.2, 0.2):
        for y in (-0.17, 0.17):
            box((0.06, 0.06, 0.34), (x, y, 0.17), dark(), 0.01)
    box((0.54, 0.46, 0.66), (0, 0, 0.66), blue, 0.035)
    cyl(0.23, 0.54, (0, 0, 0.98), blue, 32, "x", 0.02)
    box((0.34, 0.02, 0.05), (0, -0.228, 1.04), black(), 0.008)
    box((0.38, 0.06, 0.025), (0, -0.235, 1.085), blue, 0.008)
    box((0.3, 0.012, 0.16), (0, -0.235, 0.72), white(), 0.004)
    text("POST", (0, -0.244, 0.72), 0.085, blue)


def parking_meter():
    body = mat("meter_grey", (0.16, 0.18, 0.2), 0.7, 0.35)
    cyl(0.035, 1.05, (0, 0, 0.525), steel(), 12)
    box((0.22, 0.16, 0.26), (0, 0, 1.18), body, 0.05)
    cyl(0.11, 0.155, (0, 0, 1.31), body, 24, "y", 0.02)
    box((0.13, 0.012, 0.08), (0, -0.082, 1.3), screen(), 0.004)
    box((0.04, 0.012, 0.012), (0.04, -0.084, 1.19), black(), 0.002)
    for x in (-0.05, 0.0):
        cyl(0.016, 0.012, (x, -0.084, 1.13), brass(), 10, "y")


def bicycle_rack():
    """A hoop stand with a bicycle leaning on it."""
    paint = mat("bike_paint", (0.03, 0.3, 0.28), 0.6, 0.28)
    for x in (-0.55, 0.55):
        tube([(x, 0.16, 0), (x, 0.16, 0.68), (x, 0.24, 0.8), (x, 0.32, 0.68), (x, 0.32, 0)], 0.028, steel())
    upright = Matrix.Rotation(math.pi / 2, 3, "X")
    for x in (-0.52, 0.52):
        ring(0.32, 0.019, (x, 0, 0.34), black(), upright, 32, 6)
        ring(0.295, 0.009, (x, 0, 0.34), steel(), upright, 32, 6)
        for i in range(12):
            a = math.tau * i / 12
            tube([(x, 0, 0.34), (x + 0.29 * math.cos(a), 0, 0.34 + 0.29 * math.sin(a))], 0.0025, steel(), 1)
    rear, front = Vector((-0.52, 0, 0.34)), Vector((0.52, 0, 0.34))
    crank, seat, head = Vector((-0.08, 0, 0.3)), Vector((-0.2, 0, 0.82)), Vector((0.34, 0, 0.8))
    for a, b in ((rear, crank), (rear, seat), (crank, seat), (crank, head), (seat, head), (head, front)):
        tube([a, b], 0.018, paint, 1)
    tube([head, (0.3, 0, 0.98), (0.34, 0, 1.0)], 0.014, steel())
    tube([(0.34, -0.22, 1.0), (0.34, 0.22, 1.0)], 0.013, black(), 1)
    box((0.22, 0.09, 0.045), (-0.21, 0, 0.87), black(), 0.02)
    cyl(0.085, 0.015, (crank.x, -0.03, crank.z), steel(), 20, "y")
    for side in (-1, 1):
        box((0.09, 0.07, 0.02), (crank.x + side * 0.07, side * 0.09, crank.z - side * 0.09), black(), 0.004)


def rope_barrier():
    for x in (-0.8, 0.8):
        lathe([(0, 0), (0.16, 0), (0.15, 0.03), (0.05, 0.06), (0.025, 0.1), (0.025, 0.92), (0.045, 0.94),
               (0.04, 0.99), (0, 1.01)], (x, 0, 0), brass(), 18)
    tube([(-0.77, 0, 0.93), (-0.4, 0, 0.77), (0, 0, 0.72), (0.4, 0, 0.77), (0.77, 0, 0.93)], 0.028,
         mat("rope_red", (0.3, 0.01, 0.02), 0.0, 0.9), 12)


def _awning(name, colour):
    cloth = mat(f"awning_{name}", colour, 0.0, 0.8)
    stripe = mat("awning_stripe", (0.78, 0.74, 0.62), 0.0, 0.8)
    slope = Matrix.Rotation(math.radians(24), 3, "X")
    count, wide = 12, 0.25
    for i in range(count):
        x = -count * wide / 2 + wide * (i + 0.5)
        m = cloth if i % 2 == 0 else stripe
        box((wide, 1.1, 0.025), Vector((x, -0.5, 0.245)), m, 0.004, slope)
        # Scalloped hem.
        box((wide, 0.02, 0.14), (x, -1.0, -0.05), m, 0.003)
        cyl(wide / 2, 0.018, (x, -1.0, -0.12), m, 16, "y", 0.002)
    for x in (-1.45, 1.45):
        tube([(x, 0.0, -0.05), (x, -0.98, 0.02)], 0.014, dark(), 1)
        tube([(x, 0.0, 0.46), (x, -0.98, 0.02)], 0.014, dark(), 1)


def awning_red():
    _awning("red", (0.45, 0.04, 0.03))


def awning_green():
    _awning("green", (0.03, 0.22, 0.13))


def awning_blue():
    _awning("blue", (0.03, 0.1, 0.32))


MODELS = {f.__name__: f for f in (
    fuel_pump, pump_island, forecourt_canopy, price_sign, gondola, drinks_fridge, vending_machine, atm,
    display_case, shop_counter, teller_counter, vault_door, reception_desk, lift_doors, gun_rack, kitchen_unit,
    rug, car_lift, street_lamp, traffic_light, bus_shelter, mailbox, parking_meter, bicycle_rack, rope_barrier,
    awning_red, awning_green, awning_blue)}
