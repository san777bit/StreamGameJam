LIB = r"C:\Users\pgrga\OneDrive\Документы\StreamGameJam\scripts\blender\claude_lib.py"
exec(open(LIB, encoding="utf-8").read())

NAME = "jaw_frame"
ANCHOR = Vector((12.0, -6.0, 0.0))
WIDTH = 1.8
ZS = 0.365
BASE_Z = 0.28  # lowest point of the lower jaw

out = {}
with InWork():
    col = asset_col(NAME)
    isolate(NAME)
    bone = mat_noise("jaw_bone", [(0.3, (0.55, 0.47, 0.34)), (0.55, (0.66, 0.58, 0.43)), (0.8, (0.74, 0.67, 0.52))], scale=5, detail=5)
    wood = mat_noise("jaw_wood", [(0.2, (0.20, 0.11, 0.055)), (0.5, (0.30, 0.17, 0.085)), (0.8, (0.38, 0.22, 0.11))], scale=7, detail=2)
    metal = mat_flat("jaw_metal", (0.16, 0.16, 0.17), 0.6)

    lo = dup_user("Plane.001", col, "jaw_lower", keep_mods={"MIRROR"})
    up = dup_user("Plane.002", col, "jaw_upper", keep_mods={"MIRROR"})
    for o in (lo, up):
        apply_mods(o)
        o.data.transform(o.matrix_world)
        o.matrix_world = Matrix.Identity(4)
        o.data.materials.clear()
        o.data.materials.append(bone)
    pts = [v.co.copy() for o in (lo, up) for v in o.data.vertices]
    c = Vector(((min(p.x for p in pts) + max(p.x for p in pts)) / 2, (min(p.y for p in pts) + max(p.y for p in pts)) / 2, 0))
    w0 = max(p.y for p in pts) - min(p.y for p in pts)
    sx = WIDTH / w0
    M = Matrix.Scale(sx, 4, Vector((1, 0, 0))) @ Matrix.Scale(sx, 4, Vector((0, 1, 0))) @ Matrix.Scale(ZS, 4, Vector((0, 0, 1))) \
        @ Matrix.Rotation(math.radians(90), 4, "Z") @ Matrix.Translation(-c)
    for o in (lo, up):
        o.data.transform(M)
    lz = [v.co.z for v in lo.data.vertices]
    uz = [v.co.z for v in up.data.vertices]
    lo.data.transform(Matrix.Translation((0, 0, BASE_Z - min(lz))))
    lz = [v.co.z for v in lo.data.vertices]
    up.data.transform(Matrix.Translation((0, 0, (max(lz) + 0.10) - min(uz))))
    # extents
    allv = [v.co for o in (lo, up) for v in o.data.vertices]
    ymin = min(p.y for p in allv); ymax = max(p.y for p in allv)
    xmin = min(p.x for p in allv); xmax = max(p.x for p in allv)
    zmin = min(p.z for p in allv); zmax = max(p.z for p in allv)
    cx0 = (xmin + xmax) / 2
    ycen = (ymin + ymax) / 2
    zc = (zmin + zmax) / 2
    # ------------------------------------------------ sockets (local coords, anchor-relative; placed at ANCHOR later)
    sockets = []
    hx = WIDTH / 2 - 0.13
    for jaw, base_i, lower in ((lo, 0, True), (up, 12, False)):
        vs = [v.co for v in jaw.data.vertices]
        n = 12
        step = 2 * hx / (n - 1)
        for i in range(n):
            xi = cx0 - hx + step * i
            slab = [p for p in vs if abs(p.x - xi) <= step * 0.75]
            if lower:
                zt = max(p.z for p in slab); near = [p for p in slab if p.z >= zt - 0.035]
            else:
                zt = min(p.z for p in slab); near = [p for p in slab if p.z <= zt + 0.035]
            P = Vector((xi, sum(p.y for p in slab) / len(slab), sum(p.z for p in near) / len(near)))
            sgn = 1 if lower else -1
            hxn = (cx0 - xi) / hx
            d = Vector((0.35 * hxn, 0, sgn)).normalized()
            P = P - d * 0.012
            sockets.append((base_i + i, P, d, lower))
    # sort left->right inside each half (angle order already monotonic; enforce by x)
    for lowerflag, base_i in ((True, 0), (False, 12)):
        grp = sorted([s for s in sockets if s[3] == lowerflag], key=lambda s: s[1].x)
        for k, s in enumerate(grp):
            sockets[sockets.index(s)] = (base_i + k, s[1], s[2], s[3])
    # ------------------------------------------------ stand / frame parts (local coords, centred on ycen, x on cx0)
    parts = []
    post_x = (WIDTH / 2) + 0.12
    fz_top = zmax + 0.06
    parts.append(box("st_base", col, (2.1, 0.8, 0.06), (cx0, ycen, 0.03), mat=wood))
    for sgn in (-1, 1):
        parts.append(box("st_post%d" % sgn, col, (0.1, 0.1, fz_top), (cx0 + sgn * post_x, ycen, fz_top / 2), mat=wood))
        parts.append(box("st_foot%d" % sgn, col, (0.16, 0.5, 0.05), (cx0 + sgn * post_x, ycen, 0.085), mat=wood))
    parts.append(box("st_top", col, (2 * post_x + 0.1, 0.08, 0.07), (cx0, ycen, fz_top - 0.035), mat=wood))
    # central pedestal under lower jaw
    parts.append(cyl("st_ped", col, 0.07, 0.05, BASE_Z + 0.03 - 0.06, 8, (cx0, ycen, 0.06), mat=wood))
    # side struts from posts into the jaw ends (metal)
    for sgn in (-1, 1):
        for jaw in (lo, up):
            vs = [v.co for v in jaw.data.vertices]
            ext = max(vs, key=lambda p: p.x * sgn)
            L = abs(cx0 + sgn * post_x - ext.x)
            parts.append(box("st_strut", col, (L, 0.03, 0.03), ((cx0 + sgn * post_x + ext.x) / 2, ycen, ext.z), mat=metal))
    allobjs = [lo, up] + parts
    jaw = join(allobjs, NAME)
    jaw.location = ANCHOR
    bpy.context.view_layer.update()
    bake([jaw], NAME, size=512, island_margin=0.015, rough=0.8)
    # empties
    emp = []
    for idx, P, d, lower in sorted(sockets, key=lambda s: s[0]):
        e = bpy.data.objects.new("Socket_%02d" % idx, None)
        e.empty_display_type = "PLAIN_AXES"
        e.empty_display_size = 0.05
        tag(e, col)
        # local Z = d (growth), local Y = +Y world (so local -Y faces viewer/front)
        z = d
        y = Vector((0, 1, 0))
        x = y.cross(z).normalized()
        y = z.cross(x).normalized()
        m3 = Matrix(((x.x, y.x, z.x), (x.y, y.y, z.y), (x.z, y.z, z.z)))
        e.matrix_world = Matrix.Translation(P + ANCHOR) @ m3.to_4x4()
        t = (idx % 12 - 5.5) / 5.5
        e["size"] = round(0.2 - 0.08 * abs(t), 3)
        emp.append(e)
    bpy.context.view_layer.update()
    # preview with markers
    marks = []
    mm = mat_flat("mark_red", (0.9, 0.1, 0.1), 0.5)
    for e in emp:
        mk = cyl("mark", col, 0.03, 0.0, 0.12, 6, mat=mm)
        mk.matrix_world = e.matrix_world.copy()
        marks.append(mk)
    bpy.context.view_layer.update()
    render_preview(NAME, "jaw_frame_preview.png", objs=[jaw], view=(0.0, -1.0, 0.12), margin=1.1)
    render_preview(NAME, "jaw_frame_preview_angle.png", objs=[jaw], view=(0.7, -1.2, 0.5), margin=1.1)
    for mk in marks:
        bpy.data.objects.remove(mk, do_unlink=True)
    info = report([jaw])
    export_glb([jaw] + emp, NAME + ".glb", ANCHOR)
    out = info
    out["sockets"] = [(e.name, [round(v, 2) for v in (e.matrix_world.translation - ANCHOR)], e["size"]) for e in emp]
    checkpoint()
result = out
