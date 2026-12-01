"""
Generates 10 crisp 128x128 3D-sculpted emblem icons (transparent PNGs) for
Chesslatro piece abilities, gold currency, boss battles, and passive relics
using Blender 5.2.2 headless (Cycles CPU).
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_DIR = os.path.dirname(SCRIPT_DIR)
OUT_DIR = os.path.join(PROJECT_DIR, "assets", "icons")
os.makedirs(OUT_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def set_smooth(obj):
    if obj.type != "MESH":
        return
    obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))
    obj.data.update()


def make_mat(name, base_col, metallic=0.35, roughness=0.25, emission_col=None, emission_str=0.0):
    mat = bpy.data.materials.new(name)
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*base_col, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission_col is not None and emission_str > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emission_col, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_str
    return mat


def extrude_poly_2d(name, pts, depth=0.22, bevel=0.04, mat=None):
    curve_data = bpy.data.curves.new(name + "_Curve", type="CURVE")
    curve_data.dimensions = "2D"
    curve_data.fill_mode = "BOTH"
    curve_data.extrude = depth
    curve_data.bevel_depth = bevel
    curve_data.bevel_resolution = 3

    spline = curve_data.splines.new("POLY")
    spline.points.add(len(pts) - 1)
    for i, (x, y) in enumerate(pts):
        spline.points[i].co = (x, y, 0.0, 1.0)
    spline.use_cyclic_u = True

    obj = bpy.data.objects.new(name, curve_data)
    bpy.context.collection.objects.link(obj)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target="MESH")
    mesh_obj = bpy.context.active_object
    set_smooth(mesh_obj)
    if mat:
        mesh_obj.data.materials.append(mat)
    return mesh_obj


def setup_studio():
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 28
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 128
    scene.render.resolution_y = 128
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.exposure = 0.2

    world = bpy.data.worlds.new("IconWorld")
    scene.world = world
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.28, 0.30, 0.35, 1.0)
        bg.inputs[1].default_value = 0.55

    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 2.35
    cam = bpy.data.objects.new("Cam", cam_data)
    bpy.context.collection.objects.link(cam)
    cam.location = (0.0, -0.35, 5.0)
    d = Vector((0.0, 0.0, 0.0)) - cam.location
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam

    def add_light(name, loc, energy, size, col):
        ld = bpy.data.lights.new(name, type="AREA")
        ld.energy = energy
        ld.size = size
        ld.color = col
        lo = bpy.data.objects.new(name, ld)
        bpy.context.collection.objects.link(lo)
        lo.location = loc
        dd = Vector((0, 0, 0)) - Vector(loc)
        lo.rotation_euler = dd.to_track_quat("-Z", "Y").to_euler()

    add_light("Key", (-2.4, 2.2, 4.5), 240.0, 2.8, (1.0, 0.97, 0.92))
    add_light("Fill", (2.8, -1.8, 3.2), 130.0, 3.5, (0.85, 0.92, 1.0))
    add_light("Rim", (0.0, 3.4, 1.6), 220.0, 2.2, (1.0, 1.0, 1.0))


def add_outline(png_path):
    import numpy as np
    img = bpy.data.images.load(png_path, check_existing=False)
    w, h = img.size
    arr = np.array(img.pixels[:], dtype=np.float32).reshape((h, w, 4))
    bpy.data.images.remove(img)
    alpha = arr[:, :, 3]
    dil = alpha.copy()
    for dy in (-2, -1, 0, 1, 2):
        for dx in (-2, -1, 0, 1, 2):
            if dx * dx + dy * dy <= 5:
                dil = np.maximum(dil, np.roll(np.roll(alpha, dy, axis=0), dx, axis=1))
    mask = np.clip(dil - alpha, 0.0, 1.0)
    out = arr.copy()
    oa = mask * 0.88
    inv = 1.0 - alpha
    final_a = alpha + oa * inv
    safe = np.maximum(final_a, 1e-6)
    for c in range(3):
        out[:, :, c] = (arr[:, :, c] * alpha + 0.05 * oa * inv) / safe
    out[:, :, 3] = final_a
    res = bpy.data.images.new("Res", width=w, height=h, alpha=True)
    res.pixels.foreach_set(out.ravel())
    res.filepath_raw = png_path
    res.file_format = "PNG"
    res.save()
    bpy.data.images.remove(res)


def render_icon(filename, objs):
    path = os.path.join(OUT_DIR, filename)
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    add_outline(path)
    for o in objs:
        bpy.data.objects.remove(o, do_unlink=True)
    print(f"Rendered icon: {path}")


def main():
    clear_scene()
    setup_studio()

    m_gold = make_mat("Gold", (0.98, 0.76, 0.14), metallic=0.82, roughness=0.22, emission_col=(1.0, 0.75, 0.1), emission_str=0.25)
    m_cyan = make_mat("Cyan", (0.14, 0.84, 0.96), metallic=0.45, roughness=0.20, emission_col=(0.15, 0.85, 1.0), emission_str=0.35)
    m_bomb = make_mat("Bomb", (0.12, 0.13, 0.16), metallic=0.65, roughness=0.25)
    m_fire = make_mat("Fire", (1.0, 0.32, 0.06), metallic=0.1, roughness=0.3, emission_col=(1.0, 0.42, 0.08), emission_str=1.2)
    m_crimson = make_mat("Crimson", (0.92, 0.14, 0.22), metallic=0.55, roughness=0.22, emission_col=(0.95, 0.15, 0.20), emission_str=0.3)
    m_steel = make_mat("Steel", (0.30, 0.65, 0.98), metallic=0.75, roughness=0.20, emission_col=(0.25, 0.60, 1.0), emission_str=0.25)
    m_violet = make_mat("Violet", (0.68, 0.34, 0.98), metallic=0.35, roughness=0.22, emission_col=(0.68, 0.32, 1.0), emission_str=0.45)
    m_emerald = make_mat("Emerald", (0.16, 0.86, 0.48), metallic=0.35, roughness=0.14, emission_col=(0.15, 0.88, 0.45), emission_str=0.35)

    # 1. Swift (Lightning Bolt)
    bolt = extrude_poly_2d("Swift", [
        (0.18, 0.92), (-0.52, 0.04), (-0.04, 0.04),
        (-0.26, -0.92), (0.54, -0.02), (0.04, -0.02),
    ], depth=0.18, bevel=0.045, mat=m_gold)
    render_icon("icon_swift.png", [bolt])

    # 2. Extended (4-way Compass Star / Expansion Arrow)
    pts_star = []
    for i in range(8):
        ang = math.pi / 4.0 * i
        rad = 0.92 if i % 2 == 0 else 0.34
        pts_star.append((rad * math.cos(ang), rad * math.sin(ang)))
    star = extrude_poly_2d("Extended", pts_star, depth=0.16, bevel=0.04, mat=m_cyan)
    render_icon("icon_extended.png", [star])

    # 3. Volatile (Bomb + Glowing Fuse Spark)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.66, location=(-0.08, -0.14, 0.0), segments=28, ring_count=18)
    b_body = bpy.context.active_object
    set_smooth(b_body)
    b_body.data.materials.append(m_bomb)

    bpy.ops.mesh.primitive_cylinder_add(radius=0.20, depth=0.28, location=(0.30, 0.34, 0.0))
    b_cap = bpy.context.active_object
    b_cap.rotation_euler = (0.0, 0.0, math.radians(-42.0))
    b_cap.rotation_euler = (math.radians(90.0), math.radians(42.0), 0.0)
    set_smooth(b_cap)
    b_cap.data.materials.append(m_bomb)

    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.26, location=(0.56, 0.62, 0.12), segments=18, ring_count=12)
    b_spark = bpy.context.active_object
    set_smooth(b_spark)
    b_spark.data.materials.append(m_fire)
    render_icon("icon_explosive.png", [b_body, b_cap, b_spark])

    # 4. Vengeful (Spiked Thorns / Crossed Crimson Blades)
    blade1 = extrude_poly_2d("Blade1", [
        (-0.78, -0.78), (-0.56, -0.82), (0.82, 0.56), (0.78, 0.78), (0.56, 0.82), (-0.82, -0.56)
    ], depth=0.14, bevel=0.035, mat=m_crimson)
    blade2 = extrude_poly_2d("Blade2", [
        (-0.78, 0.78), (-0.82, 0.56), (0.56, -0.82), (0.78, -0.78), (0.82, -0.56), (-0.56, 0.82)
    ], depth=0.14, bevel=0.035, mat=m_crimson)
    render_icon("icon_vengeful.png", [blade1, blade2])

    # 5. Armored (Kite Shield)
    shield = extrude_poly_2d("Shield", [
        (0.0, 0.90), (0.74, 0.60), (0.64, -0.18), (0.0, -0.92), (-0.64, -0.18), (-0.74, 0.60)
    ], depth=0.20, bevel=0.055, mat=m_steel)
    render_icon("icon_shield.png", [shield])

    # 6. Midas / Gold Coin
    bpy.ops.mesh.primitive_cylinder_add(vertices=36, radius=0.82, depth=0.22, location=(0, 0, 0))
    coin = bpy.context.active_object
    set_smooth(coin)
    coin.data.materials.append(m_gold)
    diamond = extrude_poly_2d("CoinEmblem", [
        (0.0, 0.44), (0.34, 0.0), (0.0, -0.44), (-0.34, 0.0)
    ], depth=0.16, bevel=0.025, mat=m_fire)
    diamond.location.z = 0.08
    render_icon("icon_midas.png", [coin, diamond])

    # 7. Phantom / Ghost Wisp
    ghost = extrude_poly_2d("Ghost", [
        (0.0, 0.90), (0.54, 0.68), (0.68, 0.14), (0.66, -0.76),
        (0.32, -0.52), (0.0, -0.84), (-0.32, -0.52), (-0.66, -0.76),
        (-0.68, 0.14), (-0.54, 0.68)
    ], depth=0.18, bevel=0.06, mat=m_violet)
    eye1 = bpy.ops.mesh.primitive_uv_sphere_add(radius=0.13, location=(-0.22, 0.24, 0.24))
    e1 = bpy.context.active_object
    e1.data.materials.append(m_bomb)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.13, location=(0.22, 0.24, 0.24))
    e2 = bpy.context.active_object
    e2.data.materials.append(m_bomb)
    render_icon("icon_ghost.png", [ghost, e1, e2])

    # 8. Phoenix / Immortal Flame
    flame = extrude_poly_2d("Phoenix", [
        (0.0, 0.95), (0.34, 0.40), (0.62, 0.56), (0.72, -0.10),
        (0.46, -0.72), (0.0, -0.90), (-0.46, -0.72), (-0.72, -0.10),
        (-0.62, 0.56), (-0.34, 0.40)
    ], depth=0.16, bevel=0.045, mat=m_fire)
    core = extrude_poly_2d("PhoenixCore", [
        (0.0, 0.45), (0.28, -0.15), (0.0, -0.62), (-0.28, -0.15)
    ], depth=0.22, bevel=0.03, mat=m_gold)
    core.location.z = 0.06
    render_icon("icon_phoenix.png", [flame, core])

    # 9. Boss Crown
    crown = extrude_poly_2d("BossCrown", [
        (-0.78, -0.62), (0.78, -0.62), (0.86, 0.48), (0.42, 0.02),
        (0.0, 0.84), (-0.42, 0.02), (-0.86, 0.48)
    ], depth=0.20, bevel=0.045, mat=m_crimson)
    render_icon("icon_boss.png", [crown])

    # 10. Passive Relic Gem
    gem = extrude_poly_2d("RelicGem", [
        (0.0, 0.92), (0.72, 0.30), (0.50, -0.78), (-0.50, -0.78), (-0.72, 0.30)
    ], depth=0.22, bevel=0.06, mat=m_emerald)
    render_icon("icon_relic.png", [gem])

    print("All 10 Chesslatro emblem icons generated!")


if __name__ == "__main__":
    main()
