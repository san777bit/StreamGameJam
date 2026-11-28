"""Cut the user's UI art (assets/ui/src) into transparent PNGs in assets/ui.

Sources (any of png/webp/jpg, matched by name):
  logo*     -> logo.png          (white background removed)
  *sheet*   -> 12 elements of the 4x3 sheet (see SHEET_NAMES)
  diary*    -> diary_book.png    (open notebook)
  shark*    -> shark_sketch.png  (only background removed if it is white)
Run: python -I tools/ui_cut.py
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets" / "ui" / "src"
OUT = ROOT / "assets" / "ui"

SHEET_NAMES = [
    ["plate_green", "plate_yellow", "plate_red"],
    ["plate_green_oct", "plate_black", "paper_strip"],
    ["arrow_left", "arrow_right", "close_x"],
    ["notebook_icon", "radio_icon", "polaroid"],
]
WHITE = 232  # all channels above this = background


def find(*keys: str) -> Path | None:
    for p in sorted(SRC.iterdir()) if SRC.exists() else []:
        n = p.name.lower()
        if p.suffix.lower() in (".png", ".webp", ".jpg", ".jpeg") and any(k in n for k in keys):
            return p
    return None


def remove_white(img: Image.Image) -> Image.Image:
    """Flood-fill near-white from the borders and make it transparent."""
    img = img.convert("RGBA")
    a = np.asarray(img).copy()
    white = (a[..., 0] > WHITE) & (a[..., 1] > WHITE) & (a[..., 2] > WHITE)
    mask = Image.fromarray(np.where(white, 255, 0).astype(np.uint8), "L")
    w, h = mask.size
    seeds = [(x, y) for x in range(0, w, 16) for y in (0, h - 1)] + [(x, y) for y in range(0, h, 16) for x in (0, w - 1)]
    for s in seeds:
        if mask.getpixel(s) == 255:
            ImageDraw.floodfill(mask, s, 128, thresh=0)
    bg = np.asarray(mask) == 128
    a[bg, 3] = 0
    # soften the 1px fringe next to removed background
    edge = np.zeros_like(bg)
    edge[1:, :] |= bg[:-1, :]
    edge[:-1, :] |= bg[1:, :]
    edge[:, 1:] |= bg[:, :-1]
    edge[:, :-1] |= bg[:, 1:]
    edge &= ~bg
    a[edge, 3] = (a[edge, 3] * 0.6).astype(np.uint8)
    return Image.fromarray(a, "RGBA")


def ink_only(img: Image.Image) -> Image.Image:
    """Line drawing on white -> ink with alpha = darkness, so it sits on the paper like real ink."""
    g = np.asarray(img.convert("L")).astype(np.float32)
    alpha = np.clip((245.0 - g) * 1.5, 0, 255)
    out = np.zeros((*g.shape, 4), np.uint8)
    out[..., 0] = 52
    out[..., 1] = 36
    out[..., 2] = 26
    out[..., 3] = alpha.astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def bbox(img: Image.Image) -> Image.Image:
    solid = img.getchannel("A").point(lambda v: 255 if v > 60 else 0)
    return img.crop(solid.getbbox())


def fit(img: Image.Image, max_w: int = 0, max_h: int = 0) -> Image.Image:
    """Downscale to game size (keeps aspect)."""
    k = 1.0
    if max_w and img.width > max_w:
        k = min(k, max_w / img.width)
    if max_h and img.height > max_h:
        k = min(k, max_h / img.height)
    return img if k >= 1.0 else img.resize((round(img.width * k), round(img.height * k)), Image.LANCZOS)


def spans(profile: np.ndarray, min_gap: int, min_len: int) -> list[tuple[int, int]]:
    out, start, gap = [], None, 0
    for i, v in enumerate(profile):
        if v:
            if start is None:
                start = i
            gap = 0
        elif start is not None:
            gap += 1
            if gap >= min_gap:
                if i - gap - start >= min_len:
                    out.append((start, i - gap + 1))
                start, gap = None, 0
    if start is not None:
        out.append((start, len(profile)))
    return out


def cut_sheet(path: Path) -> None:
    img = remove_white(Image.open(path))
    alpha = np.asarray(img.getchannel("A")) > 20
    rows = spans(alpha.any(axis=1), 12, 30)
    print("sheet rows", rows)
    for r, (y0, y1) in enumerate(rows[: len(SHEET_NAMES)]):
        cols = spans(alpha[y0:y1].any(axis=0), 12, 30)
        print(" row", r, "cols", cols)
        for c, (x0, x1) in enumerate(cols[: len(SHEET_NAMES[r])]):
            el = bbox(img.crop((x0, y0, x1, y1)))
            el = fit(el, max_h=88 if r < 2 else 128)
            el.save(OUT / f"{SHEET_NAMES[r][c]}.png")
            print("  ", SHEET_NAMES[r][c], el.size)


PORTRAIT_ROWS = ["professor", "dina", "gena"]
PORTRAIT_MOODS = ["neutral", "happy", "worried", "scared"]


def cut_portraits(path: Path) -> None:
    """Fixed 3x4 grid (rows touch each other, so no gap detection)."""
    img = remove_white(Image.open(path))
    w, h = img.size
    for r in range(3):
        for c in range(4):
            cell = img.crop((c * w // 4, r * h // 3, (c + 1) * w // 4, (r + 1) * h // 3))
            el = fit(bbox(cell), max_h=256)
            name = f"portrait_{PORTRAIT_ROWS[r]}_{PORTRAIT_MOODS[c]}"
            el.save(OUT / f"{name}.png")
            print("  ", name, el.size)


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    done = 0
    p = find("shark")
    if p:
        im = fit(bbox(ink_only(Image.open(p))), max_h=900)
        im.save(OUT / "shark_sketch.png")
        print("shark_sketch", im.size, "<-", p.name)
        done += 1
    for keys, name in [(("logo",), "logo"), (("diary", "book"), "diary_book")]:
        p = find(*keys)
        if p:
            im = fit(bbox(remove_white(Image.open(p))), max_w=1200)
            im.save(OUT / f"{name}.png")
            print(name, im.size, "<-", p.name)
            done += 1
    p = find("portrait")
    if p:
        cut_portraits(p)
        done += 1
    p = find("sheet", "ui_")
    if p:
        cut_sheet(p)
        done += 1
    if done == 0:
        print("nothing found in", SRC)
    return 0


if __name__ == "__main__":
    sys.exit(main())
