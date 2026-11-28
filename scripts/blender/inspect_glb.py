import json, struct, glob, sys, os
d = r"C:\Users\pgrga\OneDrive\Документы\StreamGameJam\assets\models"
pat = sys.argv[1] if len(sys.argv) > 1 else "*.glb"
for f in sorted(glob.glob(os.path.join(d, pat))):
    b = open(f, "rb").read()
    l = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + l])
    ims = [(i.get("name"), "emb" if "bufferView" in i else i.get("uri")) for i in j.get("images", [])]
    mats = [(m["name"], m.get("doubleSided", False), "emis" if "emissiveFactor" in m else "") for m in j["materials"]]
    nodes = [n["name"] + ("*" if n.get("extras") else "") for n in j["nodes"]]
    print(os.path.basename(f), len(b) // 1024, "KB", ims, mats, len(nodes), nodes[:3])
