D = r"C:\Users\pgrga\OneDrive\Документы\StreamGameJam\scripts\blender"
exec(open(D + r"\claude_lib.py", encoding="utf-8").read())
exec(open(D + r"\claude_props.py", encoding="utf-8").read())
out = {}


def mk(variant):
    def build(col):
        if variant == "a":
            parts = plank_crate(col, 0.7, Matrix.Identity(4), 1.0, True, 1)
            lamp, fl = lamp_on(col, "cl_lamp", 0.4, (0, 0, 0.70))
        elif variant == "b":
            parts = plank_crate(col, 0.8, Matrix.Identity(4), 0.9, True, 2)
            parts += plank_crate(col, 0.55, Matrix.Translation((0.03, 0.0, 0.80)) @ Matrix.Rotation(math.radians(28), 4, "Z"), 1.15, False, 3)
            parts += rope_coil(col, Matrix.Translation((0.62, -0.55, 0.0)) @ Matrix.Rotation(0.6, 4, "Z"))
            lamp, fl = lamp_on(col, "cl_lamp", 0.4, (0.03, 0.0, 1.35))
        else:
            parts = plank_crate(col, 0.7, Matrix.Identity(4), 1.05, True, 4)
            parts += barrel(col, 0.27, 0.8, Matrix.Translation((0.72, 0.12, 0.0)))
            lamp, fl = lamp_on(col, "cl_lamp", 0.4, (0, 0, 0.70))
        parts.append(lamp)

        def extra(col, obj):
            return [add_empty("LightPoint", col, fl + Vector(AN[variant]), 0.06)]
        return parts, extra
    return build


AN = {"a": (24, 12, 0), "b": (27, 12, 0), "c": (30, 12, 0)}
for v in "abc":
    out["crate_lantern_" + v] = run_asset("crate_lantern_" + v, mk(v), AN[v], size=512, ground=False, view=(0.7, -1.3, 0.6))
checkpoint()
result = out
