"""Scene, lighting, camera and render settings: the LUMI studio.

Every creature is rendered in the same studio so that lighting, exposure and
colour response match across the whole collection.
"""
import math

import bpy
from mathutils import Vector

from . import palette as P


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scn = bpy.context.scene
    scn.unit_settings.system = "METRIC"
    return scn


def configure_render(res=1024, samples=96, transparent=True, res_y=None):
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    cy = scn.cycles
    cy.device = "CPU"
    cy.samples = samples
    cy.use_adaptive_sampling = True
    cy.adaptive_threshold = 0.02
    cy.use_denoising = True
    cy.denoiser = "OPENIMAGEDENOISE"
    cy.max_bounces = 8
    cy.diffuse_bounces = 3
    cy.glossy_bounces = 3
    cy.transmission_bounces = 6
    cy.transparent_max_bounces = 16
    cy.volume_bounces = 1
    cy.caustics_reflective = False
    cy.caustics_refractive = False
    cy.blur_glossy = 1.0
    scn.cycles_curves.shape = "THICK"
    scn.cycles_curves.subdivisions = 2
    scn.render.resolution_x = res
    scn.render.resolution_y = res_y or res
    scn.render.resolution_percentage = 100
    scn.render.film_transparent = transparent
    scn.render.image_settings.file_format = "PNG"
    scn.render.image_settings.color_mode = "RGBA"
    scn.render.image_settings.color_depth = "8"
    scn.render.threads_mode = "AUTO"
    vs = scn.view_settings
    scn.display_settings.display_device = "sRGB"
    vs.view_transform = "AgX"
    vs.look = "AgX - Base Contrast"
    vs.exposure = 0.35
    vs.gamma = 1.0
    return scn


def world(top="#E9E3F6", bottom="#FFF4E8", strength=0.55):
    """Soft pastel sky dome: lavender from above, cream bounce from below."""
    w = bpy.data.worlds.new("LumiWorld")
    bpy.context.scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = -1.0
    mr.inputs["From Max"].default_value = 1.0
    nt.links.new(tc.outputs["Normal"], sep.inputs[0])
    nt.links.new(sep.outputs["Z"], mr.inputs["Value"])
    nt.links.new(mr.outputs["Result"], ramp.inputs["Fac"])
    ramp.color_ramp.elements[0].color = P.lin(bottom)
    ramp.color_ramp.elements[1].color = P.lin(top)
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = strength
    nt.links.new(bg.outputs[0], out.inputs[0])
    return w


def area_light(name, loc, target, power, size, color="#FFFFFF", shape="DISK",
               size_y=None, shadow=True, spec=1.0):
    ld = bpy.data.lights.new(name, "AREA")
    ld.energy = power
    ld.shape = shape
    ld.size = size
    if size_y is not None:
        ld.size_y = size_y
    ld.color = P.lin3(color)
    ld.use_shadow = shadow
    ld.specular_factor = spec
    ob = bpy.data.objects.new(name, ld)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = loc
    look_at(ob, target)
    return ob


def look_at(ob, target):
    d = Vector(target) - Vector(ob.location)
    ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def studio_lights(center=(0, 0, 0.9), scale=1.0, mood="day"):
    """Three-point pastel studio.

    key  : large warm-cream softbox, upper front-left (soft, wraps fur)
    fill : lavender/blue softbox, front-right, low intensity
    rim  : two cool-pink rims from behind; these make the fur halo glow
    top  : faint overhead to lift the crown of the fur
    """
    c = Vector(center)
    s = scale
    lights = []
    warm = "#FFF1E0" if mood == "day" else "#E6DDFF"
    lights.append(area_light("Key", c + Vector((-3.2, -4.6, 3.6)) * s, c, 900 * s * s,
                             4.5 * s, warm))
    lights.append(area_light("Fill", c + Vector((4.6, -3.2, 0.9)) * s, c, 260 * s * s,
                             5.0 * s, "#DCD6FA", spec=0.4))
    lights.append(area_light("RimL", c + Vector((-3.4, 4.2, 2.6)) * s, c, 700 * s * s,
                             2.6 * s, "#FFE9F1"))
    lights.append(area_light("RimR", c + Vector((3.6, 3.8, 1.8)) * s, c, 520 * s * s,
                             2.6 * s, "#E3EEFF"))
    lights.append(area_light("Top", c + Vector((0.0, 0.6, 5.0)) * s, c, 160 * s * s,
                             3.0 * s, "#FFFFFF", spec=0.3))
    return lights


def camera(name="Cam", loc=(0, -8, 1.2), target=(0, 0, 0.9), lens=85, ortho=None,
           dof=None):
    cd = bpy.data.cameras.new(name)
    cd.lens = lens
    cd.sensor_width = 36
    cd.clip_start = 0.05
    cd.clip_end = 200
    if ortho:
        cd.type = "ORTHO"
        cd.ortho_scale = ortho
    if dof:
        cd.dof.use_dof = True
        cd.dof.focus_distance = (Vector(loc) - Vector(target)).length
        cd.dof.aperture_fstop = dof
    ob = bpy.data.objects.new(name, cd)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = loc
    look_at(ob, target)
    bpy.context.scene.camera = ob
    return ob


def orbit_point(target, distance, yaw_deg, pitch_deg):
    """Camera position orbiting `target`.

    yaw 0 = looking from the front (-Y side), +yaw orbits to the creature's
    left side (camera moves toward +X), so yaw 45 is a classic 3/4 view.
    """
    t = Vector(target)
    yaw = math.radians(yaw_deg)
    pitch = math.radians(pitch_deg)
    x = math.sin(yaw) * math.cos(pitch) * distance
    y = -math.cos(yaw) * math.cos(pitch) * distance
    z = math.sin(pitch) * distance
    return t + Vector((x, y, z))


def set_camera(cam, target, distance, yaw, pitch, ortho_scale=None, lens=None):
    cam.location = orbit_point(target, distance, yaw, pitch)
    look_at(cam, target)
    if ortho_scale is not None:
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = ortho_scale
    elif lens is not None:
        cam.data.type = "PERSP"
        cam.data.lens = lens


def shadow_catcher(z=0.0, size=30):
    me = bpy.data.meshes.new("ShadowCatcher")
    s = size / 2
    me.from_pydata([(-s, -s, z), (s, -s, z), (s, s, z), (-s, s, z)], [], [(0, 1, 2, 3)])
    ob = bpy.data.objects.new("ShadowCatcher", me)
    bpy.context.scene.collection.objects.link(ob)
    ob.is_shadow_catcher = True
    ob.visible_glossy = False
    return ob


def render_to(path):
    scn = bpy.context.scene
    scn.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
