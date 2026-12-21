"""LUMI island buildings: shared kit for the 100 Cycles-rendered buildings.

Every building is rendered with the same isometric camera, the same sky and
sun and the same tone mapping (Khronos PBR Neutral), so the island reads as
one world. Geometry is built from soft, bevelled and subdivided pieces, then
dressed by a Geometry Nodes scatter (moss, flowers, pebbles, vine leaves).

Animation is driven by a single phase value: `phase` in [0, 1). Every moving
part is a periodic function of `2*pi*phase`, so frame N would equal frame 0
and the loop is seamless by construction.

Emissive parts (windows, lamps, crystals, water stars) live in the Cycles
light group "emit"; the renderer saves that light group as the night mask.
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

from . import geo
from . import materials as M
from . import palette as P
from . import world as W

TAU = 2 * math.pi
ISO_PITCH = 60.0          # camera tilt from vertical: 30 deg elevation = 2:1 tiles
ISO_YAW = 45.0
DIAMOND = 0.86            # footprint diamond width / image width
ANCHOR_Y = 0.72           # footprint centre, as a fraction of image height (from top)

EMIT_GROUP = "emit"
ENV_GROUP = "env"


# ---------------------------------------------------------------------------
# scene
# ---------------------------------------------------------------------------
def setup_render(res, samples, frame_seed=7):
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    cy = scn.cycles
    cy.device = "CPU"
    cy.samples = samples
    cy.use_adaptive_sampling = True
    cy.adaptive_threshold = 0.015
    cy.use_denoising = True
    cy.denoiser = "OPENIMAGEDENOISE"
    cy.denoising_prefilter = "ACCURATE"
    cy.seed = frame_seed
    cy.use_animated_seed = False
    cy.max_bounces = 10
    cy.diffuse_bounces = 3
    cy.glossy_bounces = 3
    cy.transmission_bounces = 8
    cy.transparent_max_bounces = 16
    cy.volume_bounces = 0
    cy.caustics_reflective = False
    cy.caustics_refractive = False
    cy.blur_glossy = 1.0
    cy.sample_clamp_indirect = 6.0
    cy.film_transparent_glass = True
    cy.film_transparent_roughness = 0.45
    scn.render.film_transparent = True
    scn.render.resolution_x = scn.render.resolution_y = res
    scn.render.resolution_percentage = 100
    scn.render.use_persistent_data = True
    scn.render.threads_mode = "AUTO"
    st = scn.render.image_settings
    st.file_format = "PNG"
    st.color_mode = "RGBA"
    st.color_depth = "8"
    scn.display_settings.display_device = "sRGB"
    vs = scn.view_settings
    vs.view_transform = "Khronos PBR Neutral"
    vs.look = "None"
    vs.exposure = 0.0
    vs.gamma = 1.0
    vl = scn.view_layers[0]
    vl.use_pass_combined = True
    for g in (EMIT_GROUP, ENV_GROUP):
        if g not in vl.lightgroups:
            vl.lightgroups.add(name=g)
    return scn


def iso_direction():
    p, y = math.radians(90 - ISO_PITCH), math.radians(ISO_YAW)
    return Vector((math.sin(y) * math.cos(p), -math.cos(y) * math.cos(p), math.sin(p)))


def iso_camera(n, res):
    """Orthographic 2:1 camera framing an n x n footprint centred on the origin.

    Returns the camera and the sprite metadata the game needs to place the
    picture on the grid (anchor = footprint centre in pixels, tile size)."""
    cd = bpy.data.cameras.new("IsoCam")
    cd.type = "ORTHO"
    cd.ortho_scale = n * math.sqrt(2) / DIAMOND
    cd.shift_y = ANCHOR_Y - 0.5
    cd.clip_start, cd.clip_end = 0.1, 200
    ob = bpy.data.objects.new("IsoCam", cd)
    geo.link(ob)
    ob.location = iso_direction() * 40
    ob.rotation_euler = (math.radians(ISO_PITCH), 0, math.radians(ISO_YAW))
    bpy.context.scene.camera = ob
    tile_w = DIAMOND * res / n
    meta = dict(anchor_px=[res / 2, ANCHOR_Y * res], tile_w_px=round(tile_w, 3),
                tile_h_px=round(tile_w / 2, 3), px_per_unit=round(res / cd.ortho_scale, 3))
    return ob, meta


def lights():
    """Shared island daylight: lavender-cream sky dome + warm key sun from the
    screen's upper left, so the front-left walls are lit and the right ones sit
    in soft lilac shade."""
    w = bpy.data.worlds.new("IslandSky")
    bpy.context.scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Normal"], sep.inputs[0])
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = -1.0
    nt.links.new(sep.outputs["Z"], mr.inputs["Value"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    cr.elements[0].position, cr.elements[0].color = 0.35, P.lin("#F6E7DA")
    cr.elements[1].position, cr.elements[1].color = 0.9, P.lin("#D9D2F2")
    cr.elements.new(0.6).color = P.lin("#F3E6F0")
    nt.links.new(mr.outputs["Result"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 0.85
    nt.links.new(bg.outputs[0], out.inputs["Surface"])
    w.lightgroup = ENV_GROUP

    cam_right = Vector((math.cos(math.radians(ISO_YAW)), math.sin(math.radians(ISO_YAW)), 0))
    d = (-0.62 * cam_right + 0.55 * iso_direction() + Vector((0, 0, 0.95))).normalized()
    ld = bpy.data.lights.new("Sun", "SUN")
    ld.energy = 3.4
    ld.color = P.lin3("#FFF0DC")
    ld.angle = math.radians(9)
    sun = bpy.data.objects.new("Sun", ld)
    geo.link(sun)
    sun.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sun.lightgroup = ENV_GROUP
    # soft cool rim from behind-right so silhouettes separate from the ground
    ld2 = bpy.data.lights.new("Rim", "SUN")
    ld2.energy = 0.7
    ld2.color = P.lin3("#D8E2FF")
    ld2.angle = math.radians(25)
    rim = bpy.data.objects.new("Rim", ld2)
    geo.link(rim)
    d2 = (0.7 * cam_right - 0.6 * iso_direction() + Vector((0, 0, 0.6))).normalized()
    rim.rotation_euler = (-d2).to_track_quat("-Z", "Y").to_euler()
    rim.lightgroup = ENV_GROUP
    return sun


def mark_emit(*obs):
    for o in obs:
        if isinstance(o, (list, tuple)):
            mark_emit(*o)
        elif o is not None:
            o.lightgroup = EMIT_GROUP


# ---------------------------------------------------------------------------
# materials: matte, softly varied, never plastic
# ---------------------------------------------------------------------------
_mats = {}


def _node(nt, kind, **inputs):
    n = nt.nodes.new(kind)
    for k, v in inputs.items():
        n.inputs[k].default_value = v
    return n


def stucco(name, hex_, rough=0.68, var=0.1, bump=0.35, scale=7.0, sheen=0.22, sss=0.04,
           shade_hex="#B58DA8", coat=0.0):
    """Matte painted plaster / clay: noise-varied colour + fine bump."""
    if name in _mats:
        return _mats[name]
    m, nt, out = M._new(name)
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    nz = _node(nt, "ShaderNodeTexNoise", Scale=scale, Detail=5.0, Roughness=0.55)
    nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
    mr = _node(nt, "ShaderNodeMapRange")
    mr.inputs["From Min"].default_value, mr.inputs["From Max"].default_value = 0.3, 0.72
    nt.links.new(nz.outputs["Fac"], mr.inputs["Value"])
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs["A"].default_value = P.lin(hex_)
    mix.inputs["B"].default_value = P.lin(P.mix_hex(hex_, shade_hex, 0.5))
    mv = _node(nt, "ShaderNodeMath")
    mv.operation = "MULTIPLY"
    mv.inputs[1].default_value = var
    nt.links.new(mr.outputs["Result"], mv.inputs[0])
    nt.links.new(mv.outputs[0], mix.inputs["Factor"])
    nt.links.new(mix.outputs["Result"], b.inputs["Base Color"])
    fine = _node(nt, "ShaderNodeTexNoise", Scale=scale * 6, Detail=3.0)
    nt.links.new(tc.outputs["Object"], fine.inputs["Vector"])
    bp = _node(nt, "ShaderNodeBump", Strength=bump * 0.25, Distance=0.02)
    nt.links.new(fine.outputs["Fac"], bp.inputs["Height"])
    nt.links.new(bp.outputs["Normal"], b.inputs["Normal"])
    b.inputs["Roughness"].default_value = rough
    b.inputs["Specular IOR Level"].default_value = 0.35
    if sheen:
        b.inputs["Sheen Weight"].default_value = sheen
        b.inputs["Sheen Tint"].default_value = P.lin("#FFFFFF")
        b.inputs["Sheen Roughness"].default_value = 0.5
    if sss:
        b.inputs["Subsurface Weight"].default_value = sss
        b.inputs["Subsurface Radius"].default_value = (0.6, 0.35, 0.3)
        b.inputs["Subsurface Scale"].default_value = 0.04
    if coat:
        b.inputs["Coat Weight"].default_value = coat
        b.inputs["Coat Roughness"].default_value = 0.25
    nt.links.new(b.outputs[0], out.inputs["Surface"])
    _mats[name] = m
    return m


def velvet(name, hex_, rough=0.85, sheen=0.7):
    """Moss, grass cushions, cloud puffs: soft, sheen-lit, no specular glare."""
    return stucco(name, hex_, rough=rough, var=0.16, bump=0.6, scale=14.0, sheen=sheen, sss=0.08,
                  shade_hex="#4F7F5A" if _greenish(hex_) else "#B39ACB")


def _greenish(h):
    r, g, b = P.hex_to_rgb(h)
    return g > r and g > b


def metal(name, hex_, rough=0.38):
    """Painted wrought iron / brushed brass: satin, not mirror."""
    if name in _mats:
        return _mats[name]
    m = M.principled(name, hex_, rough=rough, spec=0.45, coat=0.15, coat_rough=0.3)
    bs = [n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"][0]
    bs.inputs["Metallic"].default_value = 0.35
    _mats[name] = m
    return m


def glow(name, hex_, strength=4.0, base_hex=None):
    """Warm window / lamp glass. Emission strength is animated by the scene."""
    if name in _mats:
        return _mats[name]
    m = M.principled(name, base_hex or hex_, rough=0.35, sss=0.2, emission=hex_,
                     emission_strength=strength)
    _mats[name] = m
    return m


def emission_socket(mat):
    bs = [n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"]
    if bs:
        return bs[0].inputs["Emission Strength"]
    em = [n for n in mat.node_tree.nodes if n.type == "EMISSION"]
    return em[0].inputs["Strength"]


def frosted_glass(name, tint="#DDF3EA", rough=0.18, milk=0.2):
    """Thin greenhouse glass: see-through with a frosted pastel haze and a
    fresnel sheen. Shadow rays pass straight through, so sunlight reaches the
    plants inside (real refraction would need caustics and go dark)."""
    if name in _mats:
        return _mats[name]
    m, nt, out = M._new(name)
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    tl = _node(nt, "ShaderNodeBsdfTranslucent")
    tl.inputs["Color"].default_value = P.lin(P.mix_hex(tint, "#FFFFFF", 0.35))
    gl = _node(nt, "ShaderNodeBsdfGlossy")
    gl.inputs["Color"].default_value = P.lin("#FFFFFF")
    gl.inputs["Roughness"].default_value = rough
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.3
    fm = _node(nt, "ShaderNodeMath")
    fm.operation = "MULTIPLY"
    fm.inputs[1].default_value = 0.7
    nt.links.new(lw.outputs["Fresnel"], fm.inputs[0])
    m1 = nt.nodes.new("ShaderNodeMixShader")
    m1.inputs[0].default_value = milk
    nt.links.new(tr.outputs[0], m1.inputs[1])
    nt.links.new(tl.outputs[0], m1.inputs[2])
    m2 = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(fm.outputs[0], m2.inputs[0])
    nt.links.new(m1.outputs[0], m2.inputs[1])
    nt.links.new(gl.outputs[0], m2.inputs[2])
    lp = nt.nodes.new("ShaderNodeLightPath")
    tr2 = nt.nodes.new("ShaderNodeBsdfTransparent")
    m3 = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(lp.outputs["Is Shadow Ray"], m3.inputs[0])
    nt.links.new(m2.outputs[0], m3.inputs[1])
    nt.links.new(tr2.outputs[0], m3.inputs[2])
    nt.links.new(m3.outputs[0], out.inputs["Surface"])
    _mats[name] = m
    return m


def water(name, hex_="#A9E3F0", phase_rings=True, rings=7.0, strength=0.18):
    """Clear pastel water with radial ripples; `Phase Offset` is animated."""
    if name in _mats:
        return _mats[name]
    m, nt, out = M._new(name)
    b = _node(nt, "ShaderNodeBsdfPrincipled")
    b.inputs["Base Color"].default_value = P.lin(hex_)
    b.inputs["Roughness"].default_value = 0.06
    b.inputs["Transmission Weight"].default_value = 0.55
    b.inputs["IOR"].default_value = 1.33
    b.inputs["Subsurface Weight"].default_value = 0.0
    b.inputs["Emission Color"].default_value = P.lin(P.mix_hex(hex_, "#FFFFFF", 0.5))
    b.inputs["Emission Strength"].default_value = strength
    tc = nt.nodes.new("ShaderNodeTexCoord")
    wv = nt.nodes.new("ShaderNodeTexWave")
    wv.wave_type = "RINGS" if phase_rings else "BANDS"
    wv.inputs["Scale"].default_value = rings
    wv.inputs["Distortion"].default_value = 1.2
    wv.inputs["Detail"].default_value = 1.5
    nt.links.new(tc.outputs["Object"], wv.inputs["Vector"])
    bp = _node(nt, "ShaderNodeBump", Strength=0.22, Distance=0.02)
    nt.links.new(wv.outputs["Fac"], bp.inputs["Height"])
    nt.links.new(bp.outputs["Normal"], b.inputs["Normal"])
    nt.links.new(b.outputs[0], out.inputs["Surface"])
    m["wave"] = wv.name
    _mats[name] = m
    return m


def flowing(name, hex_="#C9F0F8", bands=9.0, alpha=0.75):
    """Falling water sheet: bands that slide along the stream (animated)."""
    if name in _mats:
        return _mats[name]
    m, nt, out = M._new(name)
    b = _node(nt, "ShaderNodeBsdfPrincipled")
    b.inputs["Base Color"].default_value = P.lin(hex_)
    b.inputs["Roughness"].default_value = 0.1
    b.inputs["Transmission Weight"].default_value = 0.4
    b.inputs["Emission Color"].default_value = P.lin("#E9FBFF")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    wv = nt.nodes.new("ShaderNodeTexWave")
    wv.wave_type = "BANDS"
    wv.bands_direction = "Z"
    wv.inputs["Scale"].default_value = bands
    wv.inputs["Distortion"].default_value = 2.0
    nt.links.new(tc.outputs["Object"], wv.inputs["Vector"])
    mr = _node(nt, "ShaderNodeMapRange")
    mr.inputs["From Min"].default_value, mr.inputs["From Max"].default_value = 0.2, 0.9
    mr.inputs["To Min"].default_value, mr.inputs["To Max"].default_value = 0.0, 0.6
    nt.links.new(wv.outputs["Fac"], mr.inputs["Value"])
    nt.links.new(mr.outputs["Result"], b.inputs["Emission Strength"])
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    mix.inputs[0].default_value = alpha
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(b.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    m["wave"] = wv.name
    _mats[name] = m
    return m


def set_wave_phase(mat, phase):
    wv = mat.node_tree.nodes[mat["wave"]]
    wv.inputs["Phase Offset"].default_value = -TAU * phase


def reset():
    _mats.clear()
    _scatter_coll.clear()
    M.reset_cache()


# ---------------------------------------------------------------------------
# geometry helpers
# ---------------------------------------------------------------------------
def soften(ob, bevel=0.03, segs=3, sub=1):
    """Bevel + Subdivision: every hard-surface piece gets rounded edges."""
    if bevel:
        bv = ob.modifiers.new("bevel", "BEVEL")
        bv.width = bevel
        bv.segments = segs
        bv.limit_method = "ANGLE"
        bv.harden_normals = False
    if sub:
        sd = ob.modifiers.new("subsurf", "SUBSURF")
        sd.levels = sd.render_levels = sub
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def box(name, size, loc, mat, bevel=0.04, rot=(0, 0, 0), sub=1):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    geo.link(ob)
    me.materials.append(mat)
    ob.scale = size
    ob.location = loc
    ob.rotation_euler = [math.radians(a) for a in rot]
    geo.apply_transform(ob)
    return soften(ob, bevel=bevel, sub=sub)


def tube(name, pts, r, mat, res=4, closed=False):
    """Round tube along a polyline (frames, bars, stems, rails)."""
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r
    cu.bevel_resolution = res
    cu.use_fill_caps = True
    sp = cu.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for p, c in zip(sp.points, pts):
        p.co = (c[0], c[1], c[2], 1.0)
    sp.use_cyclic_u = closed
    ob = bpy.data.objects.new(name, cu)
    geo.link(ob)
    cu.materials.append(mat)
    return ob


def smooth_tube(name, pts, r, mat, res=4, closed=False, taper=None):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r
    cu.bevel_resolution = res
    cu.use_fill_caps = True
    sp = cu.splines.new("NURBS")
    sp.points.add(len(pts) - 1)
    for i, (p, c) in enumerate(zip(sp.points, pts)):
        p.co = (c[0], c[1], c[2], 1.0)
        if taper is not None:
            p.radius = taper[i]
    sp.order_u = min(4, len(pts))
    sp.use_endpoint_u = True
    sp.use_cyclic_u = closed
    ob = bpy.data.objects.new(name, cu)
    geo.link(ob)
    cu.materials.append(mat)
    return ob


def arc_pts(center, radius, a0, a1, n, plane="xz"):
    cx, cy, cz = center
    out = []
    for a in np.linspace(math.radians(a0), math.radians(a1), n):
        u, v = radius * math.cos(a), radius * math.sin(a)
        out.append((cx + u, cy, cz + v) if plane == "xz" else (cx, cy + u, cz + v))
    return out


def blob(name, balls, mat, res=0.04, smooth=4):
    """Metaball blob from (loc, r) or (loc, r, scale) tuples: clouds, bushes."""
    b = geo.Blob(name, resolution=res)
    for item in balls:
        if len(item) == 2:
            b.ball(item[0], item[1], stiff=3.0)
        else:
            b.ellipsoid(item[0], item[1], item[2])
    ob = b.bake(smooth=smooth)
    ob.data.materials.append(mat)
    return ob


def star_mesh(name, r, mat, points=5, inner=0.5, depth=0.3):
    return W.puffy_star(name, r, mat, points=points, inner=inner, depth=depth)


def parent(children, par):
    bpy.context.view_layer.update()  # matrix_world is stale after .location edits
    for c in children:
        if c is None:
            continue
        mw = c.matrix_world.copy()
        c.parent = par
        c.matrix_parent_inverse = par.matrix_world.inverted()
        c.matrix_world = mw


def pivot(name, loc=(0, 0, 0)):
    return geo.empty(name, loc)


# ---------------------------------------------------------------------------
# Geometry Nodes scatter: moss, flowers, pebbles, vine leaves
# ---------------------------------------------------------------------------
def _sock(node, name, kind=None, out=False):
    socks = node.outputs if out else node.inputs
    for s in socks:
        if s.name == name and (kind is None or s.type == kind):
            return s
    raise KeyError(f"{node.bl_idname}.{name}")


_scatter_coll = {}


def scatter_collection(kind):
    """Template instances for the scatter, kept out of the render layer."""
    if kind in _scatter_coll:
        return _scatter_coll[kind]
    coll = bpy.data.collections.new(f"Scatter_{kind}")
    bpy.context.scene.collection.children.link(coll)
    rng = np.random.default_rng(len(kind) * 7)
    obs = []
    if kind == "moss":
        for i, hx in enumerate(("#9DCB6E", "#B5D88A", "#88BC63")):
            balls = [((0, 0, 0), 0.05, (1.0, 1.0, 0.55))]
            for _ in range(4):
                a = rng.uniform(0, TAU)
                balls.append(((math.cos(a) * 0.04, math.sin(a) * 0.04, 0.0), rng.uniform(0.026, 0.04),
                              (1.0, 1.0, 0.7)))
            obs.append(blob(f"Moss{i}", balls, velvet(f"BMoss{i}", hx), res=0.012, smooth=2))
    elif kind == "flowers":
        for i, (hx, cx) in enumerate((("#F6B3C9", "#FFE7A6"), ("#FFF1F4", "#F6C25E"),
                                      ("#C9B8F0", "#FFE7A6"), ("#F7CBB5", "#FFF2C0"))):
            f = W.flower_mesh(f"Flower{i}", hx, center_hex=cx, r=0.065)
            obs.append(f)
        # tiny leaf rosettes between the flowers
        obs.append(blob("Clover", [((0.03 * math.cos(a), 0.03 * math.sin(a), 0), 0.03, (1, 0.6, 0.3))
                                   for a in (0, 2.1, 4.2)], velvet("BClover", "#A3D06E"), res=0.01, smooth=2))
    elif kind == "pebbles":
        for i, hx in enumerate(("#E9DFD3", "#DCD3E6", "#F2E3D0")):
            obs.append(blob(f"Pebble{i}", [((0, 0, 0), 0.05, (1.0, 0.8, 0.5))],
                            stucco(f"BPebble{i}", hx, rough=0.75), res=0.015, smooth=2))
    elif kind == "leaves":
        for i, hx in enumerate(("#9FCF6A", "#B8DD86")):
            obs.append(blob(f"Leaf{i}", [((0, 0.02, 0), 0.04, (0.7, 1.0, 0.22))],
                            velvet(f"BLeaf{i}", hx, sheen=0.4), res=0.01, smooth=2))
    for o in obs:
        for c in o.users_collection:
            c.objects.unlink(o)
        coll.objects.link(o)
        o.location = (0, 0, 0)
    lc = bpy.context.view_layer.layer_collection.children[coll.name]
    lc.exclude = True
    _scatter_coll[kind] = coll
    return coll


def scatter(ob, kind, density=60.0, seed=0, min_nz=0.55, max_nz=1.01, scale=(0.7, 1.15),
            noise_scale=2.5, noise_lo=0.42, z_max=None, z_min=None, sink=0.0):
    """Add a Geometry Nodes modifier that sprinkles `kind` over the surface.

    Points are distributed on faces whose normal Z is in [min_nz, max_nz],
    masked by a noise field (so growth comes in organic clumps) and an
    optional height band; instances follow the surface normal with a random
    twist and size."""
    coll = scatter_collection(kind)
    ng = bpy.data.node_groups.new(f"GN_{kind}_{ob.name}", "GeometryNodeTree")
    ng.interface.new_socket("Geometry", in_out="INPUT", socket_type="NodeSocketGeometry")
    ng.interface.new_socket("Geometry", in_out="OUTPUT", socket_type="NodeSocketGeometry")
    N = ng.nodes
    L = ng.links.new
    gi, go = N.new("NodeGroupInput"), N.new("NodeGroupOutput")

    nrm = N.new("GeometryNodeInputNormal")
    sep = N.new("ShaderNodeSeparateXYZ")
    L(nrm.outputs["Normal"], sep.inputs[0])
    c1 = N.new("FunctionNodeCompare")
    c1.data_type, c1.operation = "FLOAT", "GREATER_THAN"
    L(sep.outputs["Z"], _sock(c1, "A", "VALUE"))
    _sock(c1, "B", "VALUE").default_value = min_nz
    c2 = N.new("FunctionNodeCompare")
    c2.data_type, c2.operation = "FLOAT", "LESS_THAN"
    L(sep.outputs["Z"], _sock(c2, "A", "VALUE"))
    _sock(c2, "B", "VALUE").default_value = max_nz
    nz = N.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = noise_scale
    nz.inputs["Detail"].default_value = 3.0
    c3 = N.new("FunctionNodeCompare")
    c3.data_type, c3.operation = "FLOAT", "GREATER_THAN"
    L(nz.outputs["Fac"], _sock(c3, "A", "VALUE"))
    _sock(c3, "B", "VALUE").default_value = noise_lo
    sel = c1.outputs[0]
    for c in (c2, c3):
        a = N.new("FunctionNodeBooleanMath")
        a.operation = "AND"
        L(sel, a.inputs[0])
        L(c.outputs[0], a.inputs[1])
        sel = a.outputs[0]
    if z_max is not None or z_min is not None:
        pos = N.new("GeometryNodeInputPosition")
        sp = N.new("ShaderNodeSeparateXYZ")
        L(pos.outputs["Position"], sp.inputs[0])
        for val, op in ((z_max, "LESS_THAN"), (z_min, "GREATER_THAN")):
            if val is None:
                continue
            c = N.new("FunctionNodeCompare")
            c.data_type, c.operation = "FLOAT", op
            L(sp.outputs["Z"], _sock(c, "A", "VALUE"))
            _sock(c, "B", "VALUE").default_value = val
            a = N.new("FunctionNodeBooleanMath")
            a.operation = "AND"
            L(sel, a.inputs[0])
            L(c.outputs[0], a.inputs[1])
            sel = a.outputs[0]

    dist = N.new("GeometryNodeDistributePointsOnFaces")
    dist.distribute_method = "RANDOM"
    L(gi.outputs[0], dist.inputs["Mesh"])
    L(sel, dist.inputs["Selection"])
    dist.inputs["Density"].default_value = density
    dist.inputs["Seed"].default_value = seed

    ci = N.new("GeometryNodeCollectionInfo")
    ci.transform_space = "ORIGINAL"
    ci.inputs["Collection"].default_value = coll
    ci.inputs["Separate Children"].default_value = True
    ci.inputs["Reset Children"].default_value = True

    inst = N.new("GeometryNodeInstanceOnPoints")
    L(dist.outputs["Points"], inst.inputs["Points"])
    L(ci.outputs[0], inst.inputs["Instance"])
    inst.inputs["Pick Instance"].default_value = True
    ri = N.new("FunctionNodeRandomValue")
    ri.data_type = "INT"
    _sock(ri, "Min", "INT").default_value = 0
    _sock(ri, "Max", "INT").default_value = 64
    _sock(ri, "Seed", "INT").default_value = seed + 3
    L(_sock(ri, "Value", "INT", out=True), inst.inputs["Instance Index"])
    L(dist.outputs["Rotation"], inst.inputs["Rotation"])
    rs = N.new("FunctionNodeRandomValue")
    rs.data_type = "FLOAT"
    _sock(rs, "Min", "VALUE").default_value = scale[0]
    _sock(rs, "Max", "VALUE").default_value = scale[1]
    _sock(rs, "Seed", "INT").default_value = seed + 5
    L(_sock(rs, "Value", "VALUE", out=True), inst.inputs["Scale"])

    tw = N.new("FunctionNodeRandomValue")
    tw.data_type = "FLOAT_VECTOR"
    _sock(tw, "Min", "VECTOR").default_value = (0, 0, 0)
    _sock(tw, "Max", "VECTOR").default_value = (0.25, 0.25, TAU)
    _sock(tw, "Seed", "INT").default_value = seed + 9
    rot = N.new("GeometryNodeRotateInstances")
    L(inst.outputs["Instances"], rot.inputs["Instances"])
    L(_sock(tw, "Value", "VECTOR", out=True), rot.inputs["Rotation"])
    rot.inputs["Local Space"].default_value = True
    last = rot.outputs["Instances"]
    if sink:
        tr = N.new("GeometryNodeTranslateInstances")
        L(last, tr.inputs["Instances"])
        tr.inputs["Translation"].default_value = (0, 0, -sink)
        tr.inputs["Local Space"].default_value = True
        last = tr.outputs["Instances"]

    join = N.new("GeometryNodeJoinGeometry")
    L(gi.outputs[0], join.inputs[0])
    L(last, join.inputs[0])
    L(join.outputs[0], go.inputs[0])
    mod = ob.modifiers.new(f"Scatter_{kind}", "NODES")
    mod.node_group = ng
    return mod


# ---------------------------------------------------------------------------
# shared building blocks
# ---------------------------------------------------------------------------
def plinth(n, kind="grass", h=0.16, inset=0.07, rim_hex="#EFE2D0", top_hex="#B7DB86", seed=1,
           flowers=True, round_=False):
    """Soft footprint base: a rounded slab of turf on a pale stone rim, dressed
    with GN moss and flowers. Keeps every building grounded on the grid."""
    s = n - 2 * inset
    if round_:
        rim = W.rcyl("PlinthRim", s / 2, h * 0.75, h * 0.3, (0, 0, -h * 0.15), stucco("BRim", rim_hex),
                     segs=72)
        top = W.rcyl("PlinthTop", s / 2 - 0.05, h * 0.5, h * 0.22, (0, 0, h * 0.2),
                     velvet("BTurf", top_hex) if kind == "grass" else stucco("BPave", top_hex, rough=0.72),
                     segs=72)
    else:
        rim = box("PlinthRim", (s, s, h * 0.75), (0, 0, h * 0.22), stucco("BRim", rim_hex),
                  bevel=h * 0.3, sub=2)
        top = box("PlinthTop", (s - 0.08, s - 0.08, h * 0.4), (0, 0, h * 0.55),
                  velvet("BTurf", top_hex) if kind == "grass" else stucco("BPave", top_hex, rough=0.72),
                  bevel=h * 0.18, sub=2)
    if kind == "grass":
        scatter(top, "moss", density=55 * n, seed=seed, min_nz=0.7, noise_lo=0.5, scale=(0.7, 1.3))
        if flowers:
            scatter(top, "flowers", density=26 * n, seed=seed + 1, min_nz=0.7, noise_lo=0.55,
                    scale=(0.75, 1.2))
    scatter(rim, "pebbles", density=30 * n, seed=seed + 2, min_nz=-0.2, max_nz=0.45, noise_lo=0.55,
            scale=(0.5, 0.9), sink=0.02)
    return [rim, top], h * 0.75


def window_round(name, loc, theta, R, w, h, glass_mat, frame_mat, z):
    return W.window(name, loc, theta, z, R, w, h, frame_mat, glass_mat)


def smoke_puffs(name, base, k=5, height=0.9, r=0.09, drift=(0.12, 0.05), mat=None):
    """K cloud puffs rising out of a chimney; returns an animator."""
    mat = mat or velvet("BSmoke", "#FFF6EE", sheen=0.9)
    puffs = []
    for i in range(k):
        o = blob(f"{name}{i}", [((0, 0, 0), r), ((r * 0.7, 0, r * 0.2), r * 0.7),
                                ((-r * 0.6, r * 0.2, r * 0.15), r * 0.65)], mat, res=r * 0.25, smooth=3)
        puffs.append(o)
    bx, by, bz = base

    def anim(ph):
        for i, o in enumerate(puffs):
            t = (ph + i / k) % 1.0
            s = math.sin(math.pi * t) ** 0.8
            o.location = (bx + drift[0] * t + 0.03 * math.sin(TAU * (t + i * 0.3)),
                          by + drift[1] * t, bz + height * t)
            sc = max(1e-3, s * (0.55 + 0.75 * t))
            o.scale = (sc, sc, sc)
    return puffs, anim


def breathe(mats, base, amp=0.22, offset=0.0, cycles=1):
    """Emission strength breathing; one sine period over the loop."""
    socks = [emission_socket(m) for m in mats]

    def anim(ph):
        v = base * (1.0 + amp * math.sin(TAU * cycles * ph + offset))
        for s in socks:
            s.default_value = v
    return anim


def twinkle(objs_mats, base, amp=0.5):
    """Per-object emission twinkle with different phases (same loop period)."""
    items = []
    for i, (o, m) in enumerate(objs_mats):
        items.append((emission_socket(m), (i * 0.37) % 1.0, 1 + (i % 2)))

    def anim(ph):
        for s, off, cyc in items:
            s.default_value = base * (1.0 + amp * math.sin(TAU * (cyc * ph + off)))
    return anim


def sway(objs, deg=6.0, axis=0, offset_step=0.17, cycles=1):
    base = [tuple(o.rotation_euler) for o in objs]

    def anim(ph):
        for i, o in enumerate(objs):
            r = list(base[i])
            r[axis] += math.radians(deg) * math.sin(TAU * (cycles * ph + i * offset_step))
            o.rotation_euler = r
    return anim


def bob(objs, amp=0.04, offset_step=0.23, spin=0.0, cycles=1):
    base = [(o.location.copy(), tuple(o.rotation_euler)) for o in objs]

    def anim(ph):
        for i, o in enumerate(objs):
            loc, rot = base[i]
            o.location = loc + Vector((0, 0, amp * math.sin(TAU * (cycles * ph + i * offset_step))))
            if spin:
                o.rotation_euler = (rot[0], rot[1], rot[2] + spin * ph)
    return anim


def motes(name, center, radius, height, k=8, r=0.022, hex_="#FFF3C4", strength=6.0, seed=3):
    """Rising sparkle particles (the 3D part of the effect; the game adds more
    with its 60 FPS particle layer)."""
    rng = np.random.default_rng(seed)
    mat = M.emissive(f"BMote_{hex_}", hex_, strength)
    obs, data = [], []
    for i in range(k):
        o = geo.uv_sphere(f"{name}{i}", r=r, seg=10, rings=6)
        o.data.materials.append(mat)
        obs.append(o)
        a = rng.uniform(0, TAU)
        rr = radius * math.sqrt(rng.uniform(0.15, 1.0))
        data.append((center[0] + rr * math.cos(a), center[1] + rr * math.sin(a), rng.uniform(0, 1)))
    mark_emit(obs)

    def anim(ph):
        for o, (x, y, off) in zip(obs, data):
            t = (ph + off) % 1.0
            s = math.sin(math.pi * t)
            o.location = (x + 0.04 * math.sin(TAU * (t + off)), y, center[2] + height * t)
            o.scale = (max(1e-3, s),) * 3
    return obs, anim


# ---------------------------------------------------------------------------
# Building record
# ---------------------------------------------------------------------------
class Built:
    def __init__(self, spec):
        self.spec = spec
        self.anims = []
        self.emit_objs = []

    def animate(self, phase):
        for a in self.anims:
            a(phase)
