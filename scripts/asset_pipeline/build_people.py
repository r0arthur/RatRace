"""Generate original articulated adult characters and inexpensive distant meshes.

Run with Blender in background mode. Assets use one vertex-color material per
mesh part and contain no downloaded content. Y-up conversion is handled by glTF.
"""
import json
import math
import os
from pathlib import Path
import sys
import struct

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "game/assets/models/people"
OUTPUT.mkdir(parents=True, exist_ok=True)


def rgba(hex_color):
    values = [int(hex_color[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in values) + (1,)


def colored(obj, color):
    attr = obj.data.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="CORNER")
    attr.data.foreach_set("color", list(rgba(color)) * len(attr.data))
    obj.data.materials.clear()
    obj.data.materials.append(MATERIAL)
    return obj


def ellipsoid(at, scale, color, segments=16, rings=10):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, location=at)
    obj = bpy.context.object
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    for face in obj.data.polygons:
        face.use_smooth = True
    return colored(obj, color)


def box(at, size, color, bevel=0.012):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at)
    obj = bpy.context.object
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel:
        modifier = obj.modifiers.new("Soft edges", "BEVEL")
        modifier.width = bevel
        modifier.segments = 2
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    return colored(obj, color)


def garment(center, rings, color):
    """Continuous tapered cloth silhouette with soft normals and closed ends."""
    vertices = []
    faces = []
    segments = 16
    for z, width, depth in rings:
        vertices.extend((center[0] + width * math.cos(i * math.tau / segments),
                         center[1] + depth * math.sin(i * math.tau / segments), z)
                        for i in range(segments))
    faces.append(tuple(reversed(range(segments))))
    for level in range(len(rings) - 1):
        for i in range(segments):
            following = (i + 1) % segments
            faces.append((level * segments + i, level * segments + following,
                          (level + 1) * segments + following, (level + 1) * segments + i))
    faces.append(tuple((len(rings) - 1) * segments + i for i in range(segments)))
    mesh = bpy.data.meshes.new("TailoredCloth")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new("Clothing", mesh)
    bpy.context.collection.objects.link(obj)
    for face in mesh.polygons:
        face.use_smooth = len(face.vertices) == 4
    return colored(obj, color)


def part(name, objects, pivot, parent=None):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    bpy.context.scene.cursor.location = pivot
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    # All components use the same vertex-color material, allowing one surface.
    for face in obj.data.polygons:
        face.material_index = 0
    while len(obj.data.materials) > 1:
        obj.data.materials.pop(index=len(obj.data.materials) - 1)
    if parent:
        world = obj.matrix_world.copy()
        obj.parent = parent
        obj.matrix_world = world
    return obj


def export(path):
    options = {"filepath": str(path), "export_format": "GLB", "export_yup": True,
               "export_materials": "EXPORT", "export_animations": False}
    properties = bpy.ops.export_scene.gltf.get_rna_type().properties
    if "export_vertex_color" in properties:
        allowed = {item.identifier for item in properties["export_vertex_color"].enum_items}
        options["export_vertex_color"] = "ACTIVE" if "ACTIVE" in allowed else "MATERIAL"
    if "export_colors" in properties:
        options["export_colors"] = True
    bpy.ops.export_scene.gltf(**options)


def character(name, skin, shirt, pants, hair, worker=False, security=False, narrow=False):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    width = 0.9 if narrow else 1.0
    pieces = [garment((0, 0), [(0.99, 0.18 * width, 0.12), (1.08, 0.19 * width, 0.13),
                               (1.27, 0.22 * width, 0.14), (1.40, 0.245 * width, 0.12),
                               (1.46, 0.19 * width, 0.1), (1.50, 0.067, 0.055)], shirt),
              ellipsoid((0, 0, 0.94), (0.19 * width, 0.12, 0.14), pants),
              box((0, -0.125, 1.02), (0.33 * width, 0.018, 0.03), "373b3d")]
    if worker:
        pieces.extend([box((0, -0.124, 1.27), (0.37 * width, 0.045, 0.4), "ce8c3e"),
                       box((0, -0.153, 1.16), (0.35 * width, 0.014, 0.024), "cbd3bd"),
                       box((0, -0.153, 1.35), (0.35 * width, 0.014, 0.024), "cbd3bd")])
    if security:
        pieces.extend([box((0, -0.12, 1.26), (0.36 * width, 0.06, 0.35), "293641"),
                       box((-0.11, -0.158, 1.35), (0.035, 0.014, 0.05), "a79466")])
    body = part("Torso", pieces, (0, 0, 1.0))
    head_parts = [ellipsoid((0, 0, 1.695), (0.095, 0.10, 0.133), skin, 24, 16),
                  ellipsoid((0, 0, 1.52), (0.048, 0.045, 0.09), skin),
                  ellipsoid((0, -0.113, 1.686), (0.021, 0.025, 0.037), skin),
                  ellipsoid((0, -0.109, 1.644), (0.027, 0.01, 0.006), "8d6258"),
                  ellipsoid((0, 0.013, 1.79), (0.097, 0.098, 0.065), hair)]
    for side in (-1, 1):
        head_parts.extend([ellipsoid((side * 0.094, 0, 1.69), (0.014, 0.022, 0.037), skin),
                           ellipsoid((side * 0.036, -0.094, 1.722), (0.024, 0.009, 0.009), "d6cabe"),
                           ellipsoid((side * 0.036, -0.102, 1.721), (0.008, 0.004, 0.008), "343a3c"),
                           box((side * 0.037, -0.091, 1.742), (0.05, 0.012, 0.009), hair, 0.002)])
    if worker or security:
        hat_color = "d1ac53" if worker else "253b4a"
        head_parts.extend([ellipsoid((0, 0, 1.814), (0.114, 0.116, 0.08), hat_color),
                           ellipsoid((0, -0.026, 1.78), (0.135, 0.149, 0.013), hat_color)])
    part("Head", head_parts, (0, 0, 1.55))
    for side, suffix in ((-1, "L"), (1, "R")):
        shoulder_x = side * 0.235 * width
        upper = part("Arm_" + suffix,
                     [garment((side * 0.27 * width, 0), [(1.075, 0.054, 0.054),
                                                         (1.15, 0.06, 0.065),
                                                         (1.36, 0.071, 0.075),
                                                         (1.425, 0.046, 0.052)], shirt)],
                     (shoulder_x, 0, 1.42))
        part("Forearm_" + suffix,
             [garment((side * 0.28 * width, -0.009), [(0.85, 0.04, 0.042),
                                                       (0.94, 0.048, 0.05),
                                                       (1.10, 0.056, 0.057)], shirt),
              ellipsoid((side * 0.28 * width, -0.013, 0.805), (0.045, 0.046, 0.07), skin)],
             (side * 0.28 * width, 0, 1.09), upper)
        leg = part("Leg_" + suffix,
                   [garment((side * 0.108, 0), [(0.46, 0.075, 0.075), (0.58, 0.084, 0.089),
                                                (0.83, 0.096, 0.102), (0.96, 0.085, 0.095)], pants)],
                   (side * 0.108, 0, 0.92))
        part("Knee_" + suffix,
             [garment((side * 0.11, 0.007), [(0.09, 0.065, 0.067), (0.18, 0.068, 0.07),
                                              (0.33, 0.075, 0.08), (0.50, 0.075, 0.075)], pants),
              box((side * 0.11, -0.055, 0.065), (0.15, 0.28, 0.105), "303333", 0.035)],
             (side * 0.11, 0, 0.49), leg)
    # The torso remains independent of the shoulder and hip pivots for gait.
    export(OUTPUT / (name + ".glb"))
    mesh_objects = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
    part("DistantHuman", mesh_objects, (0, 0, 0))
    obj = bpy.context.object
    decimate = obj.modifiers.new("Distant silhouette", "DECIMATE")
    decimate.ratio = 0.28
    bpy.ops.object.modifier_apply(modifier=decimate.name)
    export(OUTPUT / (name + "_lod.glb"))
    print("HUMAN_ASSET", name, flush=True)


bpy.ops.wm.read_factory_settings(use_empty=True)
MATERIAL = bpy.data.materials.new("HumanVertexColor")
MATERIAL.use_nodes = True
principled = MATERIAL.node_tree.nodes.get("Principled BSDF")
principled.inputs["Roughness"].default_value = 0.74
colors = MATERIAL.node_tree.nodes.new("ShaderNodeVertexColor")
colors.layer_name = "Col"
MATERIAL.node_tree.links.new(colors.outputs["Color"], principled.inputs["Base Color"])
character("civilian_01", "a57858", "596e78", "333d45", "302927")
character("civilian_02", "cb9e7d", "918878", "43585d", "614334", narrow=True)
character("civilian_03", "71513f", "596d58", "414547", "282a28")
character("worker", "aa7958", "66767e", "414a4e", "332c28", worker=True)
character("security", "775641", "344d60", "303d49", "262a29", security=True)
character("researcher", "ad805f", "81715a", "414f51", "44352d")
metrics = {}
for path in sorted(OUTPUT.glob("*.glb")):
    data = path.read_bytes()
    length = struct.unpack_from("<I", data, 12)[0]
    document = json.loads(data[20:20 + length])
    triangles = sum(document["accessors"][primitive["indices"]]["count"] // 3
                    for mesh in document["meshes"] for primitive in mesh["primitives"])
    metrics[path.name] = {"triangles": triangles, "bytes": len(data), "textures": 0}
manifest = {"origin": "Original project-generated geometry", "generator": "scripts/asset_pipeline/build_people.py",
            "author": "RatRace asset pipeline", "rights": "Project-owned generated assets; no third-party content",
            "external_assets": False, "units": "metres", "models": list(metrics), "metrics": metrics}
(OUTPUT / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
print("PEOPLE_BUILD_COMPLETE", OUTPUT, flush=True)
sys.stdout.flush()
os._exit(0)
