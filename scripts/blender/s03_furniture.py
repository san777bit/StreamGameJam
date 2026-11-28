D = r"C:\Users\pgrga\OneDrive\Документы\StreamGameJam\scripts\blender"
exec(open(D + r"\claude_lib.py", encoding="utf-8").read())
exec(open(D + r"\claude_props.py", encoding="utf-8").read())

out = {}
Y = 12.0
out["cot_a"] = run_asset("cot_a", lambda c: build_cot(c, "a"), (12, Y, 0), size=512, view=(0.5, -1.4, 0.7))
out["cot_b"] = run_asset("cot_b", lambda c: build_cot(c, "b"), (15, Y, 0), size=512, view=(0.5, -1.4, 0.7))
out["cot_c"] = run_asset("cot_c", lambda c: build_cot(c, "c"), (18, Y, 0), size=512, view=(0.5, -1.4, 0.7))
out["camp_table"] = run_asset("camp_table", build_table, (12, Y + 3, 0), size=256, ground=True)
out["camp_chair"] = run_asset("camp_chair", build_chair, (14, Y + 3, 0), size=256, ground=True, view=(0.9, -1.1, 0.6))
out["book"] = run_asset("book", build_book, (16, Y + 3, 0), size=256, view=(0.3, -1.0, 1.2))


def hl_build(col):
    parts, flame = build_hanging_lantern(col)

    def extra(col, obj):
        return [add_empty("LightPoint", col, Vector((19, Y + 3, 0)) + flame, 0.05)]
    return parts, extra


out["hanging_lantern"] = run_asset("hanging_lantern", hl_build, (19, Y + 3, 0), size=256, view=(0.8, -1.2, -0.1))
checkpoint()
result = out
