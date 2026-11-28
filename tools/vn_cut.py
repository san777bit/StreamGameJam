"""Cut the white background off the VN sprites (assets/ui/src/vn/*.png) -> assets/ui/vn/*.png.

python -I tools/vn_cut.py
Flood fill from all borders over near-white pixels (white shirt stripes are enclosed by ink lines
and do not touch the border). Edge pixels get
a soft alpha from their whiteness. Output is scaled to HEIGHT px tall.
"""
import os
import sys
from collections import deque

from PIL import Image, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "ui", "src", "vn")
DST = os.path.join(ROOT, "assets", "ui", "vn")
HEIGHT = 900
WHITE = 232


def cut(path: str, out: str) -> None:
    im = Image.open(path).convert("RGB")
    w, h = im.size
    px = im.load()
    bg = bytearray(w * h)
    q = deque()

    def white(x: int, y: int) -> bool:
        r, g, b = px[x, y]
        return r > WHITE and g > WHITE and b > WHITE

    for x in range(w):
        q.append((x, 0))
        q.append((x, h - 1))  # the waist cut is trousers, never white
    for y in range(h):
        q.append((0, y))
        q.append((w - 1, y))
    while q:
        x, y = q.popleft()
        i = y * w + x
        if bg[i] or not white(x, y):
            continue
        bg[i] = 1
        if x > 0:
            q.append((x - 1, y))
        if x < w - 1:
            q.append((x + 1, y))
        if y > 0:
            q.append((x, y - 1))
        if y < h - 1:
            q.append((x, y + 1))
    mask = Image.new("L", (w, h), 255)
    mp = mask.load()
    for y in range(h):
        for x in range(w):
            if bg[y * w + x]:
                mp[x, y] = 0
    # Soft 1 px edge so the ink line does not look cut out with scissors.
    mask = mask.filter(ImageFilter.GaussianBlur(0.8))
    rgba = im.convert("RGBA")
    rgba.putalpha(mask)
    s = HEIGHT / h
    rgba = rgba.resize((int(w * s), HEIGHT), Image.LANCZOS)
    rgba.save(out, optimize=True)


if __name__ == "__main__":
    os.makedirs(DST, exist_ok=True)
    for f in sorted(os.listdir(SRC)):
        if f.endswith(".png"):
            cut(os.path.join(SRC, f), os.path.join(DST, f))
            print("cut", f)
    sys.exit(0)
