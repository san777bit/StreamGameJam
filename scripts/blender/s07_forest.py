D = r"C:\Users\pgrga\OneDrive\Документы\StreamGameJam\scripts\blender"
exec(open(D + r"\claude_lib.py", encoding="utf-8").read())
exec(open(D + r"\claude_props.py", encoding="utf-8").read())


def M_foliage(name, a, b, scale=3.0, k=0.6):
    d = lambda c: tuple(x * k for x in c)
    return mat_noise(name, [(0.4, d(a)), (0.6, d(b))], scale=scale * 0.6, detail=1, rough=0.9)


def M_bark(name, tone=1.0, grey=0.0):
    c0 = (0.12 * tone + grey, 0.07 * tone + grey, 0.04 * tone + grey)
    c1 = (0.26 * tone + grey, 0.16 * tone + grey, 0.09 * tone + grey)
    return mat_noise(name, [(0.35, c0), (0.65, c1)], scale=6, detail=2, rough=0.9)


def skirt_tier(name, col, z, h, R, seg, mat, rnd, rot, mid=0.72, droop=0.0):
    """two-ring cone: apex, mid ring, base ring (low poly spruce tier)."""
    bm = bmesh.new()
    apex = bm.verts.new((0, 0, z + h))
    mid_r, base_r = [], []
    for i in range(seg):
        a = 2 * math.pi * (i + rot) / seg
        j = 1 + rnd.uniform(-0.12, 0.12)
        base_r.append(bm.verts.new((math.cos(a) * R * j, math.sin(a) * R * j, z + rnd.uniform(-0.05, 0.05) * h)))
        mid_r.append(bm.verts.new((math.cos(a + 0.2) * R * mid * j, math.sin(a + 0.2) * R * mid * j, z + h * 0.52)))
    for i in range(seg):
        k = (i + 1) % seg
        bm.faces.new([apex, mid_r[i], mid_r[k]])
        bm.faces.new([mid_r[i], base_r[i], base_r[k], mid_r[k]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm_obj(name, col, bm, mat)


def pine(col, seed, trunk_h, trunk_r, tiers, seg, foliage, skirt=True, lean=0.0):
    rnd = random.Random(seed)
    bark = M_bark("pine_bark", 1.0)
    fol = M_foliage("pine_fol", *foliage)
    parts = [cyl("trunk", col, trunk_r, trunk_r * 0.55, trunk_h, 6, mat=bark)]
    for i, (z, h, R) in enumerate(tiers):
        parts.append(skirt_tier("tier%d" % i, col, z, h, R, seg, fol, rnd, rnd.random(), mid=0.7 if skirt else 0.9))
    if lean:
        for p in parts:
            for v in p.data.vertices:
                v.co.x += lean * (v.co.z / 10.0) ** 2 * 4
    return parts


def loft(name, col, path, radii, seg, mat):
    bm = bmesh.new()
    rings = []
    for i, (p, r) in enumerate(zip(path, radii)):
        p = Vector(p)
        t = (Vector(path[min(i + 1, len(path) - 1)]) - Vector(path[max(i - 1, 0)])).normalized()
        ref = Vector((1, 0, 0)) if abs(t.x) < 0.9 else Vector((0, 1, 0))
        u = t.cross(ref).normalized()
        w = t.cross(u).normalized()
        rings.append([bm.verts.new(p + (u * math.cos(2 * math.pi * k / seg) + w * math.sin(2 * math.pi * k / seg)) * r) for k in range(seg)])
    for i in range(len(rings) - 1):
        for k in range(seg):
            n = (k + 1) % seg
            if radii[i + 1] < 1e-4:
                bm.faces.new([rings[i][k], rings[i][n], rings[i + 1][0]])
            else:
                bm.faces.new([rings[i][k], rings[i][n], rings[i + 1][n], rings[i + 1][k]])
    bm.faces.new(rings[0][::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm_obj(name, col, bm, mat)


def dead_tree(col):
    bark = M_bark("dead_bark", 0.9, 0.05)
    path = [(0, 0, 0), (0.12, 0.05, 1.7), (-0.10, 0.0, 3.3), (0.08, -0.05, 4.9)]
    radii = [0.30, 0.22, 0.14, 0.0]
    parts = [loft("trunk", col, path, radii, 6, bark)]
    br = [((0.1, 0.03, 1.9), (1.2, 0.3, 2.9), 0.09, 0.9), ((-0.1, 0.0, 3.0), (-1.1, -0.2, 4.0), 0.07, 1.0),
          ((0.1, -0.03, 2.6), (-0.4, 1.1, 3.6), 0.06, 0.9), ((-0.05, 0.0, 3.8), (0.8, -0.7, 4.7), 0.05, 1.0),
          ((0.0, 0.02, 1.2), (0.7, -0.9, 1.9), 0.06, 1.0)]
    for i, (a, b, r, _) in enumerate(br):
        mid = ((a[0] + b[0]) / 2 + 0.1, (a[1] + b[1]) / 2, (a[2] + b[2]) / 2 + 0.2)
        parts.append(loft("br%d" % i, col, [a, mid, b], [r, r * 0.6, 0.0], 5, bark))
    return parts


def bush(col):
    fol = M_foliage("bush_fol", (0.06, 0.13, 0.04), (0.14, 0.26, 0.07), 5.0)
    parts = []
    for i, (x, y, z, r, s) in enumerate([(0, 0, 0.38, 0.45, 1), (0.38, 0.1, 0.30, 0.34, 2), (-0.32, 0.2, 0.30, 0.32, 3),
                                        (0.05, -0.34, 0.30, 0.33, 4), (0.0, 0.1, 0.62, 0.3, 5)]):
        parts.append(ico("b%d" % i, col, r, 1, (x, y, z), mat=fol, jitter=0.15, scale=(1, 1, 0.85), seed=s))
    return parts


def rock(col, spheres, mat_seed):
    mat = mat_noise("rock_m%d" % mat_seed, [(0.25, (0.10, 0.085, 0.075)), (0.5, (0.17, 0.145, 0.12)), (0.75, (0.25, 0.22, 0.18))],
                    scale=2.5, detail=6, rough=0.95)
    parts = []
    for i, (loc, r, sc, seed) in enumerate(spheres):
        o = ico("rk%d" % i, col, r, 2, loc, mat=mat, jitter=0.17, scale=sc, seed=seed)
        parts.append(o)
    # flatten bottoms
    for o in parts:
        zmin = o.location.z - 0.0
        for v in o.data.vertices:
            if v.co.z < -0.45 * max(sc for sc in (1,)) * 0 + (-0.5 * (o.dimensions.z) * 0.5 if False else -1e9):
                pass
    return parts


def flatten_and_ground(parts, floor_frac=0.35):
    zs = [o.location.z + v.co.z for o in parts for v in o.data.vertices]
    zmin, zmax = min(zs), max(zs)
    cut = zmin + (zmax - zmin) * 0.18
    for o in parts:
        for v in o.data.vertices:
            if o.location.z + v.co.z < cut:
                v.co.z = cut - o.location.z


def grass(col):
    rnd = random.Random(11)
    mat = mat_noise("grass_m", [(0.3, (0.10, 0.14, 0.03)), (0.8, (0.30, 0.36, 0.09))], scale=3, detail=1,
                    wave=dict(scale=2.2, distortion=0.3, detail=0, dir="Z", type="BANDS"))
    parts = []
    bm = bmesh.new()
    n = 5
    for i in range(n):
        a = math.pi * i / n * 1.6 + rnd.uniform(-0.2, 0.2)
        h = 0.35 if i == 0 else rnd.uniform(0.2, 0.33)
        w = 0.04
        d = Vector((math.cos(a), math.sin(a), 0))
        s = Vector((-d.y, d.x, 0))
        off = d * rnd.uniform(0.0, 0.03)
        lean = d * rnd.uniform(0.04, 0.10) * (h / 0.3)
        bl = bm.verts.new(off - s * w)
        br = bm.verts.new(off + s * w)
        ml = bm.verts.new(off + lean * 0.35 - s * w * 0.6 + Vector((0, 0, h * 0.55)))
        mr = bm.verts.new(off + lean * 0.35 + s * w * 0.6 + Vector((0, 0, h * 0.55)))
        tp = bm.verts.new(off + lean + Vector((0, 0, h)))
        bm.faces.new([bl, br, mr, ml])
        bm.faces.new([ml, mr, tp])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return [bm_obj("tuft", col, bm, mat)]


def run(name, build, anchor, size, view, **kw):
    return run_asset(name, build, anchor, size=size, view=view, **kw)


out = {}
Y = 30.0
out["pine_a"] = run("pine_a", lambda c: pine(c, 1, 3.0, 0.28, [(2.2, 3.2, 2.9), (4.4, 3.0, 2.4), (6.2, 2.8, 1.9), (7.8, 2.4, 1.4), (9.0, 2.0, 0.85)], 8,
                    ((0.04, 0.16, 0.09), (0.09, 0.30, 0.17))), (12, Y, 0), 256, (1.0, -1.4, 0.5), ground=True, margin=1.0)
out["pine_b"] = run("pine_b", lambda c: pine(c, 2, 4.0, 0.22, [(3.0, 3.0, 1.9), (4.8, 2.8, 1.7), (6.4, 2.6, 1.5), (7.9, 2.4, 1.3), (9.2, 2.2, 1.05), (10.4, 1.9, 0.8), (11.3, 1.5, 0.5)], 6,
                    ((0.03, 0.15, 0.14), (0.06, 0.28, 0.25))), (16, Y, 0), 256, (1.0, -1.4, 0.4), ground=True, margin=1.0)
out["pine_c"] = run("pine_c", lambda c: pine(c, 3, 1.8, 0.3, [(1.2, 2.5, 3.4), (3.0, 2.3, 2.6), (4.6, 2.0, 1.7)], 9,
                    ((0.07, 0.15, 0.05), (0.15, 0.27, 0.09)), lean=0.15), (21, Y, 0), 256, (1.0, -1.4, 0.4), ground=True, margin=1.0)
out["dead_tree"] = run("dead_tree", dead_tree, (26, Y, 0), 256, (1.0, -1.4, 0.3), ground=True, margin=1.0)
out["bush"] = run("bush", bush, (29, Y, 0), 256, (1.0, -1.4, 0.7), ground=True)


def rock_build(spheres, seed):
    def b(col):
        parts = rock(col, spheres, seed)
        flatten_and_ground(parts)
        return parts
    return b


out["rock_a"] = run("rock_a", rock_build([((0, 0, 0.9), 1.2, (1.0, 0.85, 0.75), 5), ((1.3, 0.5, 0.5), 0.75, (1.0, 0.9, 0.7), 6)], 1), (32, Y, 0), 256, (1.0, -1.4, 0.5), ground=True)
out["rock_b"] = run("rock_b", rock_build([((0, 0, 0.8), 1.5, (1.0, 0.75, 0.55), 8), ((-1.6, -0.6, 0.45), 0.8, (1.0, 1.0, 0.7), 9), ((1.3, 0.9, 0.35), 0.6, (1.0, 0.9, 0.7), 10)], 2), (37, Y, 0), 256, (1.0, -1.4, 0.5), ground=True)
out["grass_tuft"] = run("grass_tuft", grass, (41, Y, 0), 64, (1.0, -1.4, 0.8), double_sided=True, margin=1.0)
checkpoint()
result = out
