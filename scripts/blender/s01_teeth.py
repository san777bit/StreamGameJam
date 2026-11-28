LIB = r"C:\Users\pgrga\OneDrive\Документы\StreamGameJam\scripts\blender\claude_lib.py"
exec(open(LIB, encoding="utf-8").read())

# rows: (z, half_width, thickness, root_w, bourlette_w, chevron)
BASE_ROWS = [
    (0.00, 0.40, 0.05, 1.0, 0.0, 0.00),
    (0.12, 0.42, 0.10, 1.0, 0.0, 0.00),
    (0.24, 0.40, 0.13, 1.0, 0.35, 0.05),
    (0.31, 0.385, 0.14, 0.2, 1.0, 0.08),
    (0.42, 0.36, 0.13, 0.0, 0.25, 0.06),
    (0.55, 0.30, 0.11, 0.0, 0.0, 0.02),
    (0.68, 0.23, 0.085, 0.0, 0.0, 0.0),
    (0.80, 0.16, 0.06, 0.0, 0.0, 0.0),
    (0.91, 0.085, 0.035, 0.0, 0.0, 0.0),
]
US = [-1.0, -0.66, -0.33, 0.0, 0.33, 0.66, 1.0]

VARIANTS = {
    "tooth_a": dict(wmul=1.0, curve=0.0, chip=False, crack=False, root=False,
                    enamel=[(0.09, 0.07, 0.05), (0.24, 0.17, 0.10)], root_c=[(0.33, 0.22, 0.12), (0.55, 0.40, 0.24)],
                    bour=(0.11, 0.075, 0.045), edge=(0.03, 0.02, 0.015), speck=(0.6, 0.5, 0.38)),
    "tooth_b": dict(wmul=0.8, curve=0.10, chip=False, crack=False, root=False,
                    enamel=[(0.05, 0.07, 0.10), (0.17, 0.21, 0.27)], root_c=[(0.40, 0.30, 0.19), (0.60, 0.48, 0.32)],
                    bour=(0.09, 0.08, 0.075), edge=(0.015, 0.02, 0.03), speck=(0.55, 0.6, 0.65)),
    "tooth_c": dict(wmul=1.2, curve=0.0, chip=True, crack=False, root=False,
                    enamel=[(0.012, 0.013, 0.016), (0.06, 0.063, 0.072)], root_c=[(0.24, 0.17, 0.10), (0.40, 0.29, 0.17)],
                    bour=(0.045, 0.035, 0.028), edge=(0.004, 0.004, 0.005), speck=(0.45, 0.45, 0.42)),
    "tooth_d": dict(wmul=0.95, curve=0.0, chip=False, crack=True, root=True,
                    enamel=[(0.27, 0.23, 0.17), (0.47, 0.41, 0.31)], root_c=[(0.48, 0.36, 0.22), (0.70, 0.56, 0.38)],
                    bour=(0.20, 0.14, 0.08), edge=(0.12, 0.09, 0.06), speck=(0.15, 0.12, 0.09)),
}


def tooth_rows(p):
    rows = [list(r) for r in BASE_ROWS]
    if p["root"]:
        zs = [0.0, 0.17, 0.34, 0.42, 0.53, 0.64, 0.74, 0.84, 0.93]
        for r, z in zip(rows, zs):
            r[0] = z
    for i, r in enumerate(rows):
        if i >= 3:
            r[1] *= p["wmul"]
        else:
            r[1] *= (1 + (p["wmul"] - 1) * 0.6)
    return rows


def build_tooth(name, p, col, loc):
    rows = tooth_rows(p)
    verts, zone, faces = [], [], []
    ring_idx = []
    for k, (z, hw, T, rw, bw, chev) in enumerate(rows):
        front, back = [], []
        for u in US:
            au = abs(u)
            zz = z + chev * (1 - au)
            if k == 0:
                zz = 0.08 * max(0.0, 1 - au / 0.35) + 0.05 * au ** 4
            x = u * hw
            f = max(0.0, 1 - u * u) ** 0.5
            edge = au ** 2 if k >= 3 else 0.0
            col_v = (rw, edge, bw)
            if au == 1.0:
                verts.append(Vector((x, 0.0, zz)))
                zone.append(col_v)
                idx = len(verts) - 1
                front.append(idx)
                back.append(idx)
            else:
                verts.append(Vector((x, -T * f * 0.55, zz)))
                zone.append(col_v)
                front.append(len(verts) - 1)
                verts.append(Vector((x, T * f, zz)))
                zone.append(col_v)
                back.append(len(verts) - 1)
        ring_idx.append((front, back))
    tip = len(verts)
    verts.append(Vector((0.0, 0.0, 1.0)))
    zone.append((0.0, 0.0, 0.0))
    for k in range(len(rows) - 1):
        for side in (0, 1):
            a, b = ring_idx[k][side], ring_idx[k + 1][side]
            for i in range(len(US) - 1):
                faces.append([a[i], a[i + 1], b[i + 1], b[i]])
    for side in (0, 1):
        a = ring_idx[-1][side]
        for i in range(len(US) - 1):
            faces.append([a[i], a[i + 1], tip])
    fr, bk = ring_idx[0]
    n = len(US)
    faces.append([fr[0], fr[1], bk[1]])
    for i in range(1, n - 2):
        faces.append([fr[i], fr[i + 1], bk[i + 1], bk[i]])
    faces.append([fr[n - 2], fr[n - 1], bk[n - 2]])

    # shape edits
    if p["curve"]:
        for v in verts:
            if v.z > 0.3:
                v.x += p["curve"] * ((v.z - 0.3) / 0.7) ** 2
    if p["chip"]:
        verts[tip] = Vector((0.05, 0.0, 0.90))
        f8, b8 = ring_idx[-1]
        for idx in set(f8[4:] + b8[4:]):
            verts[idx].z -= 0.05
            verts[idx].x -= 0.02
        f6, _ = ring_idx[6]
        verts[f6[0]].x += 0.06  # notch on left edge
    # dedupe faces that share edge vertices (edge columns)
    bm = bmesh.new()
    zl = bm.verts.layers.float_color.new("zone")
    bv = [bm.verts.new(v) for v in verts]
    for bvv, zc in zip(bv, zone):
        bvv[zl] = (zc[0], zc[1], zc[2], 1.0)
    for f in faces:
        vs = [bv[i] for i in f]
        if len(set(vs)) < 3:
            continue
        try:
            bm.faces.new(vs)
        except ValueError:
            pass
    bm.verts.ensure_lookup_table()
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    # normalise height to exactly 1.0, root bottom at z=0, centred
    zs = [v.co.z for v in bm.verts]
    zmin, zmax = min(zs), max(zs)
    for v in bm.verts:
        v.co.z = (v.co.z - zmin) / (zmax - zmin)
    xs = [v.co.x for v in bm.verts if v.co.z < 0.35]
    cx = (min(xs) + max(xs)) / 2
    for v in bm.verts:
        v.co.x -= cx
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    tag(o, col)
    me.materials.append(tooth_mat(name, p))
    flat(o)
    o.location = loc
    return o


def tooth_mat(name, p):
    m = bpy.data.materials.new(name + "_proc")
    m.use_nodes = True
    m["claude"] = 1
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tc = nt.nodes.new("ShaderNodeTexCoord")
    at = nt.nodes.new("ShaderNodeAttribute")
    at.attribute_name = "zone"
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(at.outputs["Color"], sep.inputs[0])
    R, G, B = sep.outputs[0], sep.outputs[1], sep.outputs[2]
    e0, e1 = p["enamel"]
    enamel = ramp(nt, noise(nt, 7.0, 6.0, tc=tc), [(0.35, e0), (0.5, tuple((a + b) / 2 for a, b in zip(e0, e1))), (0.68, e1)])
    # vertical streaks
    wv = nt.nodes.new("ShaderNodeTexWave")
    wv.bands_direction = "X"
    wv.inputs["Scale"].default_value = 18
    wv.inputs["Distortion"].default_value = 5
    nt.links.new(tc.outputs["Object"], wv.inputs["Vector"])
    streak = ramp(nt, wv.outputs["Fac"], [(0.0, (0, 0, 0)), (0.75, (0, 0, 0)), (1.0, (0.35, 0.35, 0.35))])
    enamel = mixc(nt, streak, enamel, p["edge"])
    edge_f = ramp(nt, G, [(0.45, (0, 0, 0)), (1.0, (0.85, 0.85, 0.85))])
    enamel = mixc(nt, edge_f, enamel, p["edge"])
    r0, r1 = p["root_c"]
    root = ramp(nt, noise(nt, 11.0, 5.0, tc=tc, distortion=0.4), [(0.3, r0), (0.7, r1)])
    base = mixc(nt, R, enamel, root)
    bour_n = ramp(nt, noise(nt, 20.0, 3.0, tc=tc), [(0.3, (0.6, 0.6, 0.6)), (0.7, (1, 1, 1))])
    bmul = nt.nodes.new("ShaderNodeMath")
    bmul.operation = "MULTIPLY"
    nt.links.new(B, bmul.inputs[0])
    sepb = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(bour_n, sepb.inputs[0])
    nt.links.new(sepb.outputs[0], bmul.inputs[1])
    base = mixc(nt, bmul.outputs[0], base, p["bour"])
    # mineral speckles
    sp = ramp(nt, noise(nt, 70.0, 2.0, tc=tc), [(0.0, (0, 0, 0)), (0.69, (0, 0, 0)), (0.71, (0.7, 0.7, 0.7)), (1.0, (0.7, 0.7, 0.7))], interp="CONSTANT")
    base = mixc(nt, sp, base, p["speck"])
    if p["crack"]:
        sx = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(tc.outputs["Object"], sx.inputs[0])
        # line x = 0.35*z - 0.12 (+ jitter)
        lin = nt.nodes.new("ShaderNodeMath"); lin.operation = "MULTIPLY_ADD"
        nt.links.new(sx.outputs["Z"], lin.inputs[0]); lin.inputs[1].default_value = -0.35; lin.inputs[2].default_value = 0.10
        jit = noise(nt, 25.0, 2.0, tc=tc)
        jm = nt.nodes.new("ShaderNodeMath"); jm.operation = "MULTIPLY_ADD"
        nt.links.new(jit, jm.inputs[0]); jm.inputs[1].default_value = 0.05
        nt.links.new(lin.outputs[0], jm.inputs[2])
        ad = nt.nodes.new("ShaderNodeMath"); ad.operation = "ADD"
        nt.links.new(sx.outputs["X"], ad.inputs[0]); nt.links.new(jm.outputs[0], ad.inputs[1])
        ab = nt.nodes.new("ShaderNodeMath"); ab.operation = "ABSOLUTE"
        nt.links.new(ad.outputs[0], ab.inputs[0])
        lt = nt.nodes.new("ShaderNodeMath"); lt.operation = "LESS_THAN"
        nt.links.new(ab.outputs[0], lt.inputs[0]); lt.inputs[1].default_value = 0.012
        zr = nt.nodes.new("ShaderNodeMapRange")
        nt.links.new(sx.outputs["Z"], zr.inputs["Value"])
        zr.inputs["From Min"].default_value = 0.42; zr.inputs["From Max"].default_value = 0.47
        zr2 = nt.nodes.new("ShaderNodeMapRange")
        nt.links.new(sx.outputs["Z"], zr2.inputs["Value"])
        zr2.inputs["From Min"].default_value = 0.88; zr2.inputs["From Max"].default_value = 0.82
        mm = nt.nodes.new("ShaderNodeMath"); mm.operation = "MULTIPLY"
        nt.links.new(zr.outputs[0], mm.inputs[0]); nt.links.new(zr2.outputs[0], mm.inputs[1])
        m2 = nt.nodes.new("ShaderNodeMath"); m2.operation = "MULTIPLY"
        nt.links.new(lt.outputs[0], m2.inputs[0]); nt.links.new(mm.outputs[0], m2.inputs[1])
        base = mixc(nt, m2.outputs[0], base, (0.03, 0.022, 0.015))
    nt.links.new(base, bsdf.inputs["Base Color"])
    return m


out = {}
with InWork():
    for i, (name, p) in enumerate(VARIANTS.items()):
        col = asset_col(name)
        isolate(name)
        anchor = Vector((12.0 + i * 1.5, 0.0, 0.0))
        o = build_tooth(name, p, col, anchor)
        bpy.context.view_layer.update()
        bake([o], name, size=256, island_margin=0.03, rough=0.35)
        a = o.data.color_attributes.get("zone")
        if a:
            o.data.color_attributes.remove(a)
        info = report([o])
        export_glb([o], name + ".glb", anchor)
        render_preview(name, name + "_preview.png", view=(0.55, -1.6, 0.35))
        out[name] = info
    checkpoint()
result = out
