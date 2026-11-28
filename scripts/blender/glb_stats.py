import json, struct, glob, os
d = r"C:\Users\pgrga\OneDrive\Документы\StreamGameJam\assets\models"
res = {}
for f in sorted(glob.glob(os.path.join(d, "*.glb"))):
    b = open(f, "rb").read()
    l = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + l])
    mn = [1e9] * 3; mx = [-1e9] * 3; tri = 0
    for n in j["nodes"]:
        if "mesh" not in n:
            continue
        t = n.get("translation", [0, 0, 0])
        for p in j["meshes"][n["mesh"]]["primitives"]:
            a = j["accessors"][p["attributes"]["POSITION"]]
            for i in range(3):
                mn[i] = min(mn[i], a["min"][i] + t[i]); mx[i] = max(mx[i], a["max"][i] + t[i])
            tri += j["accessors"][p["indices"]]["count"] // 3
    res[os.path.basename(f)] = (tri, [round(mx[i] - mn[i], 2) for i in range(3)], [round(v, 2) for v in mn], [round(v, 2) for v in mx])
    print(os.path.basename(f), res[os.path.basename(f)])
