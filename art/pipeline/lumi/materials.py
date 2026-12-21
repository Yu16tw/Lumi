"""Non-fur materials: skin, paws, eyes, ink, glow, mushroom, star, mist."""
import bpy

from . import palette as P

_cache = {}


def _new(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    return m, nt, out


def principled(name, color, rough=0.5, sss=0.0, sss_radius=(0.5, 0.3, 0.25), coat=0.0,
               coat_rough=0.05, spec=0.4, sheen=0.0, sheen_tint="#FFFFFF", emission=None,
               emission_strength=0.0, alpha=1.0, attr=None):
    key = (name,)
    if name in _cache:
        return _cache[name]
    m, nt, out = _new(name)
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    if attr:
        a = nt.nodes.new("ShaderNodeAttribute")
        a.attribute_name = attr
        nt.links.new(a.outputs["Color"], b.inputs["Base Color"])
    else:
        b.inputs["Base Color"].default_value = P.lin(color)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Specular IOR Level"].default_value = spec
    if sss:
        b.inputs["Subsurface Weight"].default_value = sss
        b.inputs["Subsurface Radius"].default_value = sss_radius
        b.inputs["Subsurface Scale"].default_value = 0.05
    if coat:
        b.inputs["Coat Weight"].default_value = coat
        b.inputs["Coat Roughness"].default_value = coat_rough
    if sheen:
        b.inputs["Sheen Weight"].default_value = sheen
        b.inputs["Sheen Tint"].default_value = P.lin(sheen_tint)
        b.inputs["Sheen Roughness"].default_value = 0.5
    if emission:
        b.inputs["Emission Color"].default_value = P.lin(emission)
        b.inputs["Emission Strength"].default_value = emission_strength
    if alpha < 1:
        b.inputs["Alpha"].default_value = alpha
    nt.links.new(b.outputs[0], out.inputs["Surface"])
    _cache[name] = m
    return m


def skin(name, color, attr=None):
    """Soft velvety skin used under fur and for bare face plates / paws."""
    return principled(name, color, rough=0.55, sss=0.25, coat=0.0, spec=0.3, sheen=0.4,
                      sheen_tint="#FFFFFF", attr=attr)


def paw(name, color):
    return principled(name, color, rough=0.5, sss=0.35, spec=0.35, sheen=0.5)


def pad(name, color=P.PAD):
    return principled(name, color, rough=0.35, sss=0.4, spec=0.5, coat=0.3, coat_rough=0.25)


def ink(name="Ink", color=P.INK):
    return principled(name, color, rough=0.35, spec=0.4)


def glossy_bit(name, color, rough=0.2):
    return principled(name, color, rough=rough, sss=0.2, coat=0.6, coat_rough=0.1)


def emissive(name, color, strength=4.0, shadow=False):
    if name in _cache:
        return _cache[name]
    m, nt, out = _new(name)
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = P.lin(color)
    em.inputs["Strength"].default_value = strength
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    _cache[name] = m
    return m


def soft_glow(name, color, strength=3.0, falloff=1.6):
    """Emissive that fades to transparent towards silhouette edges (halo look)."""
    if name in _cache:
        return _cache[name]
    m, nt, out = _new(name)
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.5
    inv = nt.nodes.new("ShaderNodeMath"); inv.operation = "SUBTRACT"
    inv.inputs[0].default_value = 1.0
    nt.links.new(lw.outputs["Facing"], inv.inputs[1])
    pw = nt.nodes.new("ShaderNodeMath"); pw.operation = "POWER"
    pw.inputs[1].default_value = falloff
    nt.links.new(inv.outputs[0], pw.inputs[0])
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = P.lin(color)
    em.inputs["Strength"].default_value = strength
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(pw.outputs[0], mix.inputs[0])
    nt.links.new(em.outputs[0], mix.inputs[1])
    nt.links.new(tr.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    _cache[name] = m
    return m


def eye(name, iris, iris_light, pupil="#1D1424", ring=P.INK, pupil_r=0.52, iris_r=0.86,
        sparkle=True):
    """Big glossy eye. Object-space XY of the (flattened) eye sphere drives a
    radial layout: pupil -> iris (dark top, light bottom, fine radial streaks)
    -> dark limbal ring. Strong clear coat picks up the studio softboxes as
    natural secondary highlights."""
    if name in _cache:
        return _cache[name]
    m, nt, out = _new(name)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Object"], sep.inputs[0])
    # radius in local XY
    sx = nt.nodes.new("ShaderNodeMath"); sx.operation = "MULTIPLY"
    nt.links.new(sep.outputs["X"], sx.inputs[0]); nt.links.new(sep.outputs["X"], sx.inputs[1])
    sy = nt.nodes.new("ShaderNodeMath"); sy.operation = "MULTIPLY"
    nt.links.new(sep.outputs["Y"], sy.inputs[0]); nt.links.new(sep.outputs["Y"], sy.inputs[1])
    ad = nt.nodes.new("ShaderNodeMath"); ad.operation = "ADD"
    nt.links.new(sx.outputs[0], ad.inputs[0]); nt.links.new(sy.outputs[0], ad.inputs[1])
    r = nt.nodes.new("ShaderNodeMath"); r.operation = "SQRT"
    nt.links.new(ad.outputs[0], r.inputs[0])

    # iris vertical gradient (top dark -> bottom light)
    vy = nt.nodes.new("ShaderNodeMapRange")
    vy.inputs["From Min"].default_value = 0.6
    vy.inputs["From Max"].default_value = -0.7
    nt.links.new(sep.outputs["Y"], vy.inputs["Value"])
    grad = nt.nodes.new("ShaderNodeValToRGB")
    grad.color_ramp.elements[0].color = P.lin(P.mix_hex(iris, "#1D1424", 0.35))
    grad.color_ramp.elements[1].color = P.lin(iris_light)
    e = grad.color_ramp.elements.new(0.45)
    e.color = P.lin(iris)
    nt.links.new(vy.outputs["Result"], grad.inputs["Fac"])

    # fine radial streaks via a wave on the angle
    at = nt.nodes.new("ShaderNodeMath"); at.operation = "ARCTAN2"
    nt.links.new(sep.outputs["Y"], at.inputs[0]); nt.links.new(sep.outputs["X"], at.inputs[1])
    sn = nt.nodes.new("ShaderNodeTexNoise")
    sn.inputs["Scale"].default_value = 9.0
    cmb = nt.nodes.new("ShaderNodeCombineXYZ")
    mul = nt.nodes.new("ShaderNodeMath"); mul.operation = "MULTIPLY"; mul.inputs[1].default_value = 4.0
    nt.links.new(at.outputs[0], mul.inputs[0])
    nt.links.new(mul.outputs[0], cmb.inputs[0])
    nt.links.new(r.outputs[0], cmb.inputs[1])
    nt.links.new(cmb.outputs[0], sn.inputs["Vector"])
    streak = nt.nodes.new("ShaderNodeMix"); streak.data_type = "RGBA"; streak.blend_type = "OVERLAY"
    streak.inputs["Factor"].default_value = 0.35
    nt.links.new(grad.outputs["Color"], streak.inputs["A"])
    nt.links.new(sn.outputs["Fac"], streak.inputs["B"])

    # radial layout ramp: pupil | iris | ring
    lay = nt.nodes.new("ShaderNodeValToRGB")
    cr = lay.color_ramp
    cr.interpolation = "LINEAR"
    cr.elements[0].position = pupil_r - 0.02
    cr.elements[0].color = (0, 0, 0, 1)
    cr.elements[1].position = pupil_r + 0.03
    cr.elements[1].color = (1, 1, 1, 1)
    e = cr.elements.new(iris_r - 0.03); e.color = (1, 1, 1, 1)
    e = cr.elements.new(iris_r + 0.05); e.color = (0, 0, 0, 1)
    nt.links.new(r.outputs[0], lay.inputs["Fac"])
    # ring vs pupil choose: inner black->pupil colour, outer -> ring colour
    sel = nt.nodes.new("ShaderNodeMix"); sel.data_type = "RGBA"
    gt = nt.nodes.new("ShaderNodeMath"); gt.operation = "GREATER_THAN"; gt.inputs[1].default_value = 0.7
    nt.links.new(r.outputs[0], gt.inputs[0])
    nt.links.new(gt.outputs[0], sel.inputs["Factor"])
    sel.inputs["A"].default_value = P.lin(pupil)
    sel.inputs["B"].default_value = P.lin(ring)
    fin = nt.nodes.new("ShaderNodeMix"); fin.data_type = "RGBA"
    nt.links.new(lay.outputs["Color"], fin.inputs["Factor"])
    nt.links.new(sel.outputs["Result"], fin.inputs["A"])
    nt.links.new(streak.outputs["Result"], fin.inputs["B"])

    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(fin.outputs["Result"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.25
    b.inputs["Coat Weight"].default_value = 1.0
    b.inputs["Coat Roughness"].default_value = 0.02
    b.inputs["Coat IOR"].default_value = 1.6
    b.inputs["Specular IOR Level"].default_value = 0.6
    # a touch of emission in the iris so it glows gently on small screens
    nt.links.new(streak.outputs["Result"], b.inputs["Emission Color"])
    em_mask = nt.nodes.new("ShaderNodeMath"); em_mask.operation = "MULTIPLY"
    em_mask.inputs[1].default_value = 0.18
    sepc = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(lay.outputs["Color"], sepc.inputs[0])
    nt.links.new(sepc.outputs[0], em_mask.inputs[0])
    nt.links.new(em_mask.outputs[0], b.inputs["Emission Strength"])
    nt.links.new(b.outputs[0], out.inputs["Surface"])
    _cache[name] = m
    return m


def mushroom_cap(name, cap, cap_dark, spot, seed=3.0):
    """Velvet-matte cap: no fur, subtle subsurface, cream spots, darker rim.
    Spots are generated with a Voronoi distance in object space."""
    if name in _cache:
        return _cache[name]
    m, nt, out = _new(name)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    vor = nt.nodes.new("ShaderNodeTexVoronoi")
    vor.feature = "F1"
    vor.inputs["Scale"].default_value = 3.2
    vor.inputs["Randomness"].default_value = 0.85
    if "W" in vor.inputs:
        pass
    nt.links.new(tc.outputs["Object"], vor.inputs["Vector"])
    spot_ramp = nt.nodes.new("ShaderNodeMapRange")
    spot_ramp.inputs["From Min"].default_value = 0.20
    spot_ramp.inputs["From Max"].default_value = 0.26
    nt.links.new(vor.outputs["Distance"], spot_ramp.inputs["Value"])
    # rim darkening by object Z
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Object"], sep.inputs[0])
    zr = nt.nodes.new("ShaderNodeMapRange")
    zr.inputs["From Min"].default_value = -0.1
    zr.inputs["From Max"].default_value = 0.6
    nt.links.new(sep.outputs["Z"], zr.inputs["Value"])
    base = nt.nodes.new("ShaderNodeMix"); base.data_type = "RGBA"
    nt.links.new(zr.outputs["Result"], base.inputs["Factor"])
    base.inputs["A"].default_value = P.lin(cap_dark)
    base.inputs["B"].default_value = P.lin(cap)
    col = nt.nodes.new("ShaderNodeMix"); col.data_type = "RGBA"
    nt.links.new(spot_ramp.outputs["Result"], col.inputs["Factor"])
    col.inputs["A"].default_value = P.lin(spot)
    nt.links.new(base.outputs["Result"], col.inputs["B"])
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(col.outputs["Result"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.55
    b.inputs["Subsurface Weight"].default_value = 0.35
    b.inputs["Subsurface Radius"].default_value = (0.6, 0.35, 0.25)
    b.inputs["Subsurface Scale"].default_value = 0.05
    b.inputs["Sheen Weight"].default_value = 0.6
    b.inputs["Sheen Roughness"].default_value = 0.4
    b.inputs["Coat Weight"].default_value = 0.15
    b.inputs["Coat Roughness"].default_value = 0.3
    nt.links.new(b.outputs[0], out.inputs["Surface"])
    _cache[name] = m
    return m


def gills(name, color):
    if name in _cache:
        return _cache[name]
    m, nt, out = _new(name)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Object"], sep.inputs[0])
    at = nt.nodes.new("ShaderNodeMath"); at.operation = "ARCTAN2"
    nt.links.new(sep.outputs["Y"], at.inputs[0]); nt.links.new(sep.outputs["X"], at.inputs[1])
    mul = nt.nodes.new("ShaderNodeMath"); mul.operation = "MULTIPLY"; mul.inputs[1].default_value = 22.0
    nt.links.new(at.outputs[0], mul.inputs[0])
    sn = nt.nodes.new("ShaderNodeMath"); sn.operation = "SINE"
    nt.links.new(mul.outputs[0], sn.inputs[0])
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = -1
    mr.inputs["To Min"].default_value = 0.78
    mr.inputs["To Max"].default_value = 1.0
    nt.links.new(sn.outputs[0], mr.inputs["Value"])
    mx = nt.nodes.new("ShaderNodeMix"); mx.data_type = "RGBA"; mx.blend_type = "MULTIPLY"
    mx.inputs["Factor"].default_value = 1.0
    mx.inputs["A"].default_value = P.lin(color)
    cmb = nt.nodes.new("ShaderNodeCombineXYZ")
    for i in range(3):
        nt.links.new(mr.outputs[0], cmb.inputs[i])
    nt.links.new(cmb.outputs[0], mx.inputs["B"])
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(mx.outputs["Result"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.7
    b.inputs["Subsurface Weight"].default_value = 0.3
    b.inputs["Subsurface Scale"].default_value = 0.03
    nt.links.new(b.outputs[0], out.inputs["Surface"])
    _cache[name] = m
    return m


def moon(name, color):
    """Glowing pearl-gold moon ornament."""
    return principled(name, color, rough=0.25, sss=0.5, coat=0.8, coat_rough=0.05,
                      emission=color, emission_strength=1.2)


def mist(name, color, density=1.2):
    """Volume mist (Misty's lower body)."""
    if name in _cache:
        return _cache[name]
    m, nt, out = _new(name)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 2.5
    noise.inputs["Detail"].default_value = 4.0
    nt.links.new(tc.outputs["Object"], noise.inputs["Vector"])
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Object"], sep.inputs[0])
    # fade out at the bottom and the edges of the box
    grad = nt.nodes.new("ShaderNodeMapRange")
    grad.inputs["From Min"].default_value = -1.0
    grad.inputs["From Max"].default_value = 0.4
    nt.links.new(sep.outputs["Z"], grad.inputs["Value"])
    sph = nt.nodes.new("ShaderNodeTexGradient")
    sph.gradient_type = "SPHERICAL"
    nt.links.new(tc.outputs["Object"], sph.inputs["Vector"])
    m1 = nt.nodes.new("ShaderNodeMath"); m1.operation = "MULTIPLY"
    nt.links.new(noise.outputs["Fac"], m1.inputs[0])
    nt.links.new(sph.outputs["Fac"], m1.inputs[1])
    m2 = nt.nodes.new("ShaderNodeMath"); m2.operation = "MULTIPLY"
    nt.links.new(m1.outputs[0], m2.inputs[0])
    nt.links.new(grad.outputs["Result"], m2.inputs[1])
    m3 = nt.nodes.new("ShaderNodeMath"); m3.operation = "MULTIPLY"; m3.inputs[1].default_value = density
    nt.links.new(m2.outputs[0], m3.inputs[0])
    vol = nt.nodes.new("ShaderNodeVolumePrincipled")
    vol.inputs["Color"].default_value = P.lin(color)
    vol.inputs["Emission Color"].default_value = P.lin(color)
    vol.inputs["Emission Strength"].default_value = 0.4
    nt.links.new(m3.outputs[0], vol.inputs["Density"])
    nt.links.new(vol.outputs[0], out.inputs["Volume"])
    _cache[name] = m
    return m


def reset_cache():
    _cache.clear()


def wing(name, root="#F6B6CF", mid="#FFE3C4", tip="#E2E4FF", edge="#FFFFFF", glow=1.3):
    """Glowing translucent pastel feather (Stella's wings). Object-space Y runs
    root (0) -> tip (1). Emission-led so it stays clean and luminous."""
    if name in _cache:
        return _cache[name]
    m, nt, out = _new(name)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Object"], sep.inputs[0])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = P.lin(root)
    ramp.color_ramp.elements[1].color = P.lin(tip)
    e = ramp.color_ramp.elements.new(0.42); e.color = P.lin(mid)
    nt.links.new(sep.outputs["Y"], ramp.inputs["Fac"])
    # rim (towards the blade edge, |x| large) is whiter
    ax = nt.nodes.new("ShaderNodeMath"); ax.operation = "ABSOLUTE"
    nt.links.new(sep.outputs["X"], ax.inputs[0])
    rim = nt.nodes.new("ShaderNodeMapRange")
    rim.inputs["From Min"].default_value = 0.08
    rim.inputs["From Max"].default_value = 0.28
    nt.links.new(ax.outputs[0], rim.inputs["Value"])
    col = nt.nodes.new("ShaderNodeMix"); col.data_type = "RGBA"
    nt.links.new(rim.outputs["Result"], col.inputs["Factor"])
    nt.links.new(ramp.outputs["Color"], col.inputs["A"])
    col.inputs["B"].default_value = P.lin(edge)
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(col.outputs["Result"], b.inputs["Base Color"])
    nt.links.new(col.outputs["Result"], b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = glow
    b.inputs["Roughness"].default_value = 0.35
    al = nt.nodes.new("ShaderNodeMapRange")
    al.inputs["To Min"].default_value = 0.72
    al.inputs["To Max"].default_value = 0.97
    nt.links.new(rim.outputs["Result"], al.inputs["Value"])
    nt.links.new(al.outputs[0], b.inputs["Alpha"])
    nt.links.new(b.outputs[0], out.inputs["Surface"])
    _cache[name] = m
    return m


def water_drop(name, core="#F2FFFF", edge="#5FD2F2", strength=3.2):
    """Glowing magic water drop: bright core, cyan rim, slightly see-through
    towards the silhouette so it reads as liquid light."""
    if name in _cache:
        return _cache[name]
    m, nt, out = _new(name)
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.45
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = P.lin(edge)
    ramp.color_ramp.elements[1].color = P.lin(core)
    ramp.color_ramp.elements[0].position = 0.25
    ramp.color_ramp.elements[1].position = 0.9
    nt.links.new(lw.outputs["Facing"], ramp.inputs[0])
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = strength
    nt.links.new(ramp.outputs[0], em.inputs["Color"])
    gl = nt.nodes.new("ShaderNodeBsdfGlossy")
    gl.inputs["Roughness"].default_value = 0.05
    add = nt.nodes.new("ShaderNodeAddShader")
    nt.links.new(em.outputs[0], add.inputs[0])
    nt.links.new(gl.outputs[0], add.inputs[1])
    # alpha: solid core, softer rim
    inv = nt.nodes.new("ShaderNodeMath"); inv.operation = "MULTIPLY_ADD"
    inv.inputs[1].default_value = 0.35
    inv.inputs[2].default_value = 0.65
    nt.links.new(lw.outputs["Facing"], inv.inputs[0])
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(inv.outputs[0], mix.inputs[0])
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(add.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    _cache[name] = m
    return m
