"""Puts the nursery illustration behind the real controls of a live-screen capture."""
import sys
from PIL import Image, ImageFilter, ImageDraw

TEXT = (0xF4, 0xF1, 0xEA)


def is_accent(pixel):
    r, g, b = pixel
    return abs(r - 0xF2) < 10 and abs(g - 0xB6) < 10 and abs(b - 0x6D) < 14


def picture_off_button(px, W, H, path):
    """Finds the lit "picture off" button: the lowest lit button of the rail.

    Returns its centre and radius. The rail is searched over its whole height, so
    the button is found wherever it sits, however many buttons the rail holds.
    """
    left = int(W * 0.8)
    # Lit rows in the rail's column, grouped into runs: one run per lit shape.
    lit = [any(is_accent(px[x, y]) for x in range(left, W)) for y in range(H)]
    runs, start = [], None
    for y in range(H + 1):
        if y < H and lit[y]:
            start = y if start is None else start
        elif start is not None:
            runs.append((start, y - 1))
            start = None
    discs = []
    for top, bottom in runs:
        xs = [x for y in range(top, bottom + 1) for x in range(left, W) if is_accent(px[x, y])]
        width, height = max(xs) - min(xs) + 1, bottom - top + 1
        # A lit button is a full disc with a dark glyph in it. The glyphs of the talk
        # and stop buttons share the colour, but are smaller and are not discs.
        if width >= 70 and abs(width - height) <= 0.06 * width and 0.5 <= len(xs) / (width * height) <= 0.9:
            discs.append(((min(xs) + max(xs)) / 2, (top + bottom) / 2, (width - 1) / 2))
    if not discs:
        raise SystemExit(
            f'No lit button found on the rail of {path}. The capture must come from the simulator, '
            'where the "picture off" button is lit, and show the whole rail.'
        )
    return discs[-1]


def composite(shot_path, scene_path, out_path, kind):
    im = Image.open(shot_path).convert("RGB")
    W, H = im.size
    scene = Image.open(scene_path).convert("RGB")
    assert scene.size == im.size, (scene.size, im.size)
    px = im.load()
    # The "picture off" button is lit in the captures (the simulator has no camera): show it idle.
    cx, cy, rad = picture_off_button(px, W, H, shot_path)
    rail = (0x25, 0x27, 0x2E)
    for y in range(int(cy - rad - 4), int(cy + rad + 5)):
        for x in range(int(cx - rad - 4), int(cx + rad + 5)):
            d = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5
            if d > rad + 3:
                continue
            if d > rad - 3:
                px[x, y] = rail
                continue
            a = 1 - max(0, min(1, (px[x, y][0] - 0x1A) / (0xF2 - 0x1A)))
            px[x, y] = tuple(int(rail[i] + (TEXT[i] - rail[i]) * a) for i in range(3))
    # Everything brighter than the empty picture area is a control.
    r, _, _ = im.split()
    raw = r.point(lambda v: 255 if v > 29 else 0)
    mask = raw.filter(ImageFilter.MaxFilter(21)).filter(ImageFilter.MinFilter(21))
    status_bar = 180 if kind == "phone" else 70
    mask.paste(raw.crop((0, 0, W, status_bar)), (0, 0))
    d = ImageDraw.Draw(mask)
    d.rectangle((W * 0.15, H * 0.35, W * 0.85, H * 0.65), fill=0)  # the "Audio only" notice
    if kind == "pad":
        d.rectangle((W - 90, H - 90, W, H), fill=0)
    mask = mask.filter(ImageFilter.GaussianBlur(1.2))
    Image.composite(im, scene, mask).save(out_path)


if __name__ == "__main__":
    composite(*sys.argv[1:5])
