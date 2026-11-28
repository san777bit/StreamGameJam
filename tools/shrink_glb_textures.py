"""Downscale textures embedded in .glb files to at most MAX px (in place).

python tools/shrink_glb_textures.py 1024 assets/models/camp/*.glb assets/characters/*/*.glb
Re-lays out the BIN chunk (every bufferView 4-byte aligned); accessors keep their offsets
inside their views. Re-import in Godot afterwards (godot --headless --path . --import).
"""
import io
import json
import struct
import sys

from PIL import Image


def shrink(path: str, max_px: int) -> str:
    data = open(path, "rb").read()
    magic, version, _ = struct.unpack("<III", data[:12])
    if magic != 0x46546C67:
        return "not glb"
    jlen, jtype = struct.unpack("<II", data[12:20])
    gltf = json.loads(data[20:20 + jlen])
    off = 20 + jlen
    blen, btype = struct.unpack("<II", data[off:off + 8])
    bin_data = data[off + 8:off + 8 + blen]
    views = gltf.get("bufferViews", [])
    chunks = [bin_data[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]] for v in views]
    changed = []
    for img in gltf.get("images", []):
        vi = img.get("bufferView")
        if vi is None:
            continue
        im = Image.open(io.BytesIO(chunks[vi]))
        if max(im.size) <= max_px:
            continue
        old = im.size
        im = im.resize((max(1, im.width * max_px // max(im.size)), max(1, im.height * max_px // max(im.size))), Image.LANCZOS)
        out = io.BytesIO()
        if img.get("mimeType") == "image/jpeg":
            im.convert("RGB").save(out, "JPEG", quality=88)
        else:
            im.save(out, "PNG", optimize=True)
        chunks[vi] = out.getvalue()
        changed.append(f"{old[0]}->{im.width}")
    if not changed:
        return "ok (no change)"
    new_bin = bytearray()
    for v, c in zip(views, chunks):
        while len(new_bin) % 4:
            new_bin.append(0)
        v["byteOffset"] = len(new_bin)
        v["byteLength"] = len(c)
        new_bin += c
    while len(new_bin) % 4:
        new_bin.append(0)
    gltf["buffers"][0]["byteLength"] = len(new_bin)
    jbytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    while len(jbytes) % 4:
        jbytes += b" "
    total = 12 + 8 + len(jbytes) + 8 + len(new_bin)
    out = struct.pack("<III", 0x46546C67, 2, total) + struct.pack("<II", len(jbytes), 0x4E4F534A) + jbytes
    out += struct.pack("<II", len(new_bin), 0x004E4942) + bytes(new_bin)
    open(path, "wb").write(out)
    return f"{len(data) // 1024} KB -> {len(out) // 1024} KB ({', '.join(changed)})"


if __name__ == "__main__":
    max_px = int(sys.argv[1])
    for p in sys.argv[2:]:
        print(p, shrink(p, max_px))
