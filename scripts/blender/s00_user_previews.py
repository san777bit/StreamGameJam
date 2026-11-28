LIB = r"C:\Users\pgrga\OneDrive\Документы\StreamGameJam\scripts\blender\claude_lib.py"
exec(open(LIB, encoding="utf-8").read())

names = ["Cube", "ArchaeologicalSieves", "Cube.002", "lamp", "camp.004", "sleepplace", "geodown", "geomain",
         "Plane.001", "Plane.002", "flashlight_body"]
out = {}
with InWork():
    col = asset_col("zz_userprev")
    for n in names:
        src = bpy.data.objects[n]
        o = src.copy()  # shares mesh + materials, nothing of the original is changed
        o.parent = None
        o.matrix_world = src.matrix_world.copy()
        tag(o, col)
        if n == "flashlight_body":
            for ch in src.children:
                c2 = ch.copy(); c2.parent = None; c2.matrix_world = ch.matrix_world.copy(); tag(c2, col)
        bpy.context.view_layer.update()
        fn = "user_" + n.replace(".", "_") + ".png"
        render_preview("zz_userprev", fn)
        out[n] = fn
        for x in list(col.objects):
            bpy.data.objects.remove(x, do_unlink=True)
    # side + front views of the tooth and jaw for shape understanding
    for n, views in (("Cube", {"front": (0, -1, 0.05), "side": (1, 0, 0.05), "top": (0, -0.05, 1)}),
                     ("Plane.001", {"top": (0, -0.05, 1), "front": (0, -1, 0.1), "side": (1, 0, 0.1)}),
                     ("camp.004", {"front": (0, -1, 0.1), "side": (1, 0, 0.1)})):
        src = bpy.data.objects[n]
        o = src.copy(); o.matrix_world = src.matrix_world.copy(); tag(o, col)
        if n == "Plane.001":
            s2 = bpy.data.objects["Plane.002"].copy(); s2.matrix_world = bpy.data.objects["Plane.002"].matrix_world.copy(); tag(s2, col)
        bpy.context.view_layer.update()
        for k, v in views.items():
            fn = "user_%s_%s.png" % (n.replace(".", "_"), k)
            render_preview("zz_userprev", fn, view=v)
            out[n + k] = fn
        for x in list(col.objects):
            bpy.data.objects.remove(x, do_unlink=True)
    bpy.data.collections.remove(col)
result = out
