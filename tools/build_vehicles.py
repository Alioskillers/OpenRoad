"""Model the game's cars in Blender and export them as glTF.

    blender -b --python tools/build_vehicles.py

Shapes come from data/vehicles.json. The bodies are original designs, lofted
from side profiles. Front of the car is Blender -Y, which becomes +Z in Godot
(the forward direction of VehicleBody3D).
"""
import json
import math
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "processed" / "vehicles"
WHEEL_WIDTH = 0.25
ARCH_GAP = 0.06


def material(name: str, colour, metallic=0.0, roughness=0.5, alpha=1.0, glow=0.0):
    found = bpy.data.materials.get(name)
    if found:
        return found
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*colour, 1.0)
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    if alpha < 1.0:
        shader.inputs["Alpha"].default_value = alpha
        mat.surface_render_method = "BLENDED"
    if glow > 0.0:
        shader.inputs["Emission Color"].default_value = (*colour, 1.0)
        shader.inputs["Emission Strength"].default_value = glow
    return mat


def materials() -> dict:
    return {
        "paint": material("paint", (0.5, 0.04, 0.03), 0.55, 0.22),
        "glass": material("glass", (0.03, 0.05, 0.07), 0.6, 0.04, alpha=0.38),
        "trim": material("trim", (0.025, 0.025, 0.028), 0.2, 0.55),
        "tyre": material("tyre", (0.015, 0.015, 0.016), 0.0, 0.92),
        "metal": material("metal", (0.6, 0.62, 0.65), 0.9, 0.28),
        "seat": material("seat", (0.05, 0.045, 0.042), 0.0, 0.8),
        "head": material("headlight", (1.0, 0.96, 0.85), 0.0, 0.15, glow=0.6),
        "tail": material("taillight", (0.7, 0.02, 0.01), 0.0, 0.2, glow=0.7),
        "plate": material("plate", (0.8, 0.8, 0.75), 0.0, 0.6),
    }


def profile(points, s: float) -> float:
    if s <= points[0][0]:
        return points[0][1]
    for (a, va), (b, vb) in zip(points, points[1:]):
        if s <= b:
            return va + (vb - va) * (s - a) / max(b - a, 1e-6)
    return points[-1][1]


def new_object(name: str, mesh_data: bmesh.types.BMesh, mats: list):
    bmesh.ops.recalc_face_normals(mesh_data, faces=mesh_data.faces)
    mesh = bpy.data.meshes.new(name)
    mesh_data.to_mesh(mesh)
    mesh_data.free()
    for mat in mats:
        mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    mesh.set_sharp_from_angle(angle=math.radians(38))
    return obj


def loft(name: str, sections: list, face_material, mats: list, cap_ends=True):
    """Join equal-length half sections (x >= 0) and mirror them."""
    work = bmesh.new()
    rings = []
    for y, half in sections:
        full = [(x, z) for x, z in half] + [(-x, z) for x, z in reversed(half) if x > 1e-6]
        rings.append([work.verts.new((x, y, z)) for x, z in full])
    count = len(rings[0])
    half_count = len(sections[0][1])
    for i, (a, b) in enumerate(zip(rings, rings[1:])):
        for k in range(count):
            following = (k + 1) % count
            if following == 0 and half[0][0] > 1e-6:
                continue  # an open section (the cabin) has no floor
            # Which strip of the half section this face belongs to.
            strip = k if k < half_count - 1 else 2 * half_count - 3 - k
            face = work.faces.new((a[k], a[following], b[following], b[k]))
            face.material_index = face_material(i, strip)
    if cap_ends:
        for ring in (rings[0], rings[-1]):  # nose and tail
            work.faces.new(ring).material_index = 0
    return new_object(name, work, mats)


def box(name: str, size, at, mat, bevel=0.02, turn=None):
    work = bmesh.new()
    bmesh.ops.create_cube(work, size=1.0)
    bmesh.ops.scale(work, vec=size, verts=work.verts)
    if bevel > 0:
        bmesh.ops.bevel(work, geom=work.edges[:], offset=min(bevel, min(size) * 0.45), segments=2,
                        affect="EDGES", profile=0.7)
    if turn:
        bmesh.ops.rotate(work, verts=work.verts, matrix=turn, cent=(0, 0, 0))
    bmesh.ops.translate(work, vec=at, verts=work.verts)
    return new_object(name, work, [mat])


def body(spec: dict, mats: dict) -> list:
    length, half = spec["length"], spec["width"] * 0.5
    front = -length * 0.5
    radius = spec["wheel_radius"]
    arch = radius + ARCH_GAP
    # Axles are given as distance toward the front; the front is -Y.
    axles = [-a for a in spec["axles"]]

    def y_of(s):
        return front + s * length

    def s_of(y):
        return (y - front) / length

    def width_at(s):
        nose = max(0.0, 1.0 - s / 0.12) ** 2
        tail = max(0.0, (s - 0.9) / 0.1) ** 2
        return half * (1.0 - 0.17 * nose - 0.09 * tail)

    stations = {round(i / 40, 4) for i in range(41)} | {p[0] for p in spec["belt"]}
    for y in axles:  # extra cuts so the wheel arches are round
        stations |= {round(s_of(y + arch * math.cos(math.pi * i / 14)), 4) for i in range(15)}
    stations = sorted(s for s in stations if 0 <= s <= 1)

    lower = []
    for s in stations:
        y, w = y_of(s), width_at(s)
        bottom = spec["clearance"] + 0.1 * max(0.0, 1.0 - min(s, 1.0 - s) / 0.05)
        for axle in axles:
            if abs(y - axle) < arch:
                bottom = max(bottom, radius + math.sqrt(arch * arch - (y - axle) ** 2))
        belt = max(profile(spec["belt"], s), bottom + 0.11)
        middle = min(max((bottom + belt) * 0.5 + 0.04, bottom + 0.065), belt - 0.045)
        lower.append((y, [(0.0, bottom), (w * 0.72, bottom), (w * 0.965, bottom + 0.055), (w, middle),
                          (w * 0.975, max(middle, belt - 0.06)), (w * 0.9, belt), (w * 0.5, belt + 0.028),
                          (0.0, belt + 0.04)]))

    def lower_material(_i, strip):
        return 1 if strip <= 1 else 0  # black sill and underside

    parts = [loft("body", lower, lower_material, [mats["paint"], mats["trim"]])]

    cabin = spec["cabin"]
    first, last = cabin[0][0], cabin[-1][0]
    cuts = {p[0] for p in cabin} | {first + (last - first) * i / 24 for i in range(25)}
    for pillar in spec["pillars"]:
        cuts |= {pillar - 0.009, pillar + 0.009}
    cuts |= {cabin[1][0] - 0.012, cabin[-2][0] + 0.012}
    solid_from = spec.get("solid_from", 9.0)
    if "solid_from" in spec:
        cuts.add(solid_from)
    cuts = sorted(c for c in cuts if first <= c <= last)
    top = max(p[1] for p in cabin)

    upper = []
    for s in cuts:
        y, w = y_of(s), width_at(s) * 0.9
        belt = profile(spec["belt"], s)
        roof = max(profile(cabin, s), belt + 0.012)
        rise = min(1.0, (roof - belt) / max(top - belt, 0.1))
        upper.append((y, [(w, belt - 0.01), (w * 0.975, belt + 0.035), (w * (0.975 - 0.17 * rise), roof - 0.055 * rise),
                          (w * (0.93 - 0.2 * rise), roof), (0.0, roof + 0.022)]))

    def upper_material(i, strip):
        s = (cuts[i] + cuts[i + 1]) * 0.5
        if s > solid_from or strip == 0 or strip == 2:
            return 0
        sloping = s < cabin[1][0] - 0.006 or s > cabin[-2][0] + 0.006
        if strip == 3:
            return 1 if sloping else 0  # windscreen and rear window, else roof
        pillar = any(abs(s - p) < 0.009 for p in spec["pillars"]) \
            or abs(s - cabin[1][0]) < 0.012 or abs(s - cabin[-2][0]) < 0.012
        return 0 if pillar else 1

    parts.append(loft("cabin", upper, upper_material, [mats["paint"], mats["glass"]], cap_ends=False))

    nose_z = profile(spec["belt"], 0.02) - 0.1
    tail_z = profile(spec["belt"], 0.985) - 0.12
    nose_w, tail_w = width_at(0.0), width_at(1.0)
    for side in (-1, 1):
        parts.append(box("headlight", (0.34, 0.07, 0.11), (side * nose_w * 0.64, front - 0.005, nose_z), mats["head"], 0.03))
        parts.append(box("taillight", (0.3, 0.06, 0.13), (side * tail_w * 0.66, -front + 0.005, tail_z), mats["tail"], 0.025))
        mirror_s = cabin[0][0] + 0.035
        mirror = (side * (width_at(mirror_s) + 0.07), y_of(mirror_s), profile(spec["belt"], mirror_s) + 0.11)
        parts.append(box("mirror", (0.17, 0.1, 0.11), mirror, mats["paint"], 0.04))
        parts.append(box("mirror_arm", (0.1, 0.035, 0.035), (mirror[0] - side * 0.09, mirror[1], mirror[2] - 0.05), mats["trim"], 0.0))
        for s in (cabin[0][0] + 0.02, spec["pillars"][0] if spec["pillars"] else cabin[-2][0]):
            belt = profile(spec["belt"], s)
            low = spec["clearance"] + 0.1
            parts.append(box("door_seam", (0.008, 0.012, belt - low - 0.08),
                             (side * (width_at(s) * 0.992), y_of(s), (belt + low) * 0.5), mats["trim"], 0.0))
            parts.append(box("handle", (0.02, 0.13, 0.03),
                             (side * (width_at(s) * 0.99), y_of(s) + 0.22, belt - 0.11), mats["metal"], 0.008))
    low = spec["clearance"] + 0.17
    parts.append(box("grille", (nose_w * 0.85, 0.05, 0.16), (0, front - 0.008, nose_z - 0.14), mats["trim"], 0.02))
    for y, w in ((front + 0.03, nose_w), (-front - 0.03, tail_w)):
        parts.append(box("bumper", (w * 1.9, 0.14, 0.17), (0, y, low), mats["trim"], 0.06))
    parts.append(box("plate_front", (0.34, 0.015, 0.1), (0, front - 0.05, low), mats["plate"], 0.0))
    parts.append(box("plate_rear", (0.34, 0.015, 0.1), (0, -front + 0.05, low + 0.02), mats["plate"], 0.0))
    if "Strale" in spec["name"]:
        parts.append(box("spoiler", (half * 1.6, 0.24, 0.04), (0, -front - 0.18, profile(spec["belt"], 0.95) + 0.16), mats["paint"], 0.015))
        for side in (-1, 1):
            parts.append(box("spoiler_leg", (0.05, 0.12, 0.17), (side * half * 0.55, -front - 0.18, profile(spec["belt"], 0.95) + 0.08), mats["trim"], 0.0))
    parts += interior(spec, mats, y_of)
    return parts


def interior(spec: dict, mats: dict, y_of) -> list:
    """Seats, dashboard and wheel. They show through the glass."""
    cabin = spec["cabin"]
    cowl = y_of(cabin[0][0])
    seat_y = -spec["seat_z"]
    base = spec["cabin"][0][1] - 0.36
    half = spec["width"] * 0.5
    parts = [box("dash", (half * 1.55, 0.3, 0.16), (0, cowl + 0.22, base + 0.3), mats["seat"], 0.06)]
    for side in (-1, 1):
        parts.append(box("seat", (0.46, 0.46, 0.14), (side * 0.38, seat_y + 0.02, base), mats["seat"], 0.06))
        parts.append(box("backrest", (0.46, 0.13, 0.58), (side * 0.38, seat_y + 0.31, base + 0.33), mats["seat"], 0.06,
                         turn=Matrix.Rotation(math.radians(-13), 3, "X")))
    bpy.ops.mesh.primitive_torus_add(major_radius=0.17, minor_radius=0.022, major_segments=28, minor_segments=8,
                                     location=(0.38, cowl + 0.46, base + 0.33), rotation=(math.radians(68), 0, 0))
    ring = bpy.context.object
    ring.name = "steering_wheel"
    ring.data.materials.append(mats["trim"])
    parts.append(ring)
    return parts


def lathe(work: bmesh.types.BMesh, outline: list, segments: int, material_index: int) -> None:
    """Spin an (x, radius) outline around the X axis."""
    rings = []
    for i in range(segments):
        angle = math.tau * i / segments
        rings.append([work.verts.new((x, r * math.cos(angle), r * math.sin(angle))) for x, r in outline])
    for i in range(segments):
        a, b = rings[i], rings[(i + 1) % segments]
        for k in range(len(outline) - 1):
            work.faces.new((a[k], a[k + 1], b[k + 1], b[k])).material_index = material_index


def wheel(name: str, radius: float, side: int, mats: dict):
    work = bmesh.new()
    w = WHEEL_WIDTH * 0.5
    rim = radius * 0.66
    lathe(work, [(-w, rim), (-w, radius - 0.045), (-w * 0.75, radius - 0.008), (-w * 0.3, radius),
                 (w * 0.3, radius), (w * 0.75, radius - 0.008), (w, radius - 0.045), (w, rim)], 36, 0)
    outer = side * w
    # Rim lip, then a dished centre behind the spokes.
    lathe(work, [(outer * 0.92, rim), (outer * 1.0, rim - 0.015), (outer * 0.9, rim - 0.035), (outer * 0.25, rim - 0.05),
                 (outer * 0.25, 0.001)], 36, 1)
    lathe(work, [(outer * 0.25, 0.075), (outer * 0.92, 0.06), (outer * 0.98, 0.001)], 20, 1)
    for i in range(5):
        spoke = bmesh.new()
        bmesh.ops.create_cube(spoke, size=1.0)
        bmesh.ops.scale(spoke, vec=(0.03, 0.055, rim - 0.06), verts=spoke.verts)
        bmesh.ops.translate(spoke, vec=(outer * 0.74, 0, (rim - 0.06) * 0.5 + 0.045), verts=spoke.verts)
        bmesh.ops.rotate(spoke, verts=spoke.verts, matrix=Matrix.Rotation(math.tau * i / 5, 3, "X"), cent=(0, 0, 0))
        mapping = {v: work.verts.new(v.co) for v in spoke.verts}
        for face in spoke.faces:
            work.faces.new([mapping[v] for v in face.verts]).material_index = 1
        spoke.free()
    return new_object(name, work, [mats["tyre"], mats["metal"]])


def join(objects: list, name: str):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    objects[0].name = name
    return objects[0]


def build(kind: str, spec: dict) -> None:
    bpy.ops.wm.read_homefile(use_empty=True)
    mats = materials()
    join(body(spec, mats), "body")
    track = spec["width"] * 0.5 - WHEEL_WIDTH * 0.5 - 0.01
    for axle, end in zip(spec["axles"], "fr"):
        # +X is the car's left once it faces +Z in the game.
        for side, hand in ((1, "l"), (-1, "r")):
            obj = wheel(f"wheel_{end}{hand}", spec["wheel_radius"], side, mats)
            obj.location = Vector((side * track, -axle, spec["wheel_radius"]))
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT / f"{kind}.glb"), export_format="GLB", export_yup=True,
                              export_apply=True)
    triangles = 0
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            obj.data.calc_loop_triangles()
            triangles += len(obj.data.loop_triangles)
    print(f"BUILT {kind}: {triangles} triangles")


def main() -> None:
    for kind, spec in json.loads((ROOT / "data" / "vehicles.json").read_text()).items():
        build(kind, spec)


if __name__ == "__main__":
    main()
