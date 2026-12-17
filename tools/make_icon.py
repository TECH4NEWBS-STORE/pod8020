# Pod8020 launcher icon in the stock Sailfish OS style (see Messages / Media player):
# a circle with one square corner, soft diagonal gradient, pale inner disc and a
# muted, flat glyph (a microphone). Drawn large and scaled down for smooth edges.
import os
import sys
from PIL import Image, ImageDraw, ImageChops

OUT = sys.argv[1] if len(sys.argv) > 1 else "."
S = 1032            # 86 * 12
K = S / 86.0        # template units -> pixels

OUTER_TL = (98, 170, 255)   # light blue, top-left
OUTER_BR = (66, 58, 196)    # indigo, bottom-right
INNER_TL = (226, 238, 255)
INNER_BR = (198, 214, 250)
GLYPH = (52, 66, 120)       # muted slate blue, like the Clock hands / Media player arrow
GRILLE = (104, 124, 186)


def gradient(size, c0, c1):
    """Diagonal gradient from top-left (c0) to bottom-right (c1)."""
    w, h = size
    g = Image.new("RGB", (w, h))
    px = g.load()
    for y in range(h):
        for x in range(w):
            t = (x + y) / float(w + h - 2)
            px[x, y] = tuple(int(c0[i] + (c1[i] - c0[i]) * t) for i in range(3))
    return g


def shape_mask():
    """Circle with the top-right corner left square."""
    m = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(m)
    d.ellipse([0, 0, S - 1, S - 1], fill=255)
    d.rounded_rectangle([S // 2, 0, S - 1, S // 2], radius=int(3 * K), fill=255)
    d.rectangle([S // 2, int(3 * K), S - 1, S // 2], fill=255)
    d.rectangle([S // 2, 0, S - int(3 * K), S // 2], fill=255)
    return m


def main():
    small = 258  # gradients are computed small and scaled up (fast, still smooth)
    outer = gradient((small, small), OUTER_TL, OUTER_BR).resize((S, S), Image.BICUBIC)
    icon = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    icon.paste(outer, (0, 0), shape_mask())

    # pale inner disc, slightly offset like the stock icons' inner faces
    r = int(33 * K)
    cx, cy = S // 2, S // 2
    inner = gradient((small, small), INNER_TL, INNER_BR).resize((2 * r, 2 * r), Image.BICUBIC)
    dm = Image.new("L", (2 * r, 2 * r), 0)
    ImageDraw.Draw(dm).ellipse([0, 0, 2 * r - 1, 2 * r - 1], fill=255)
    icon.paste(inner, (cx - r, cy - r), dm)

    d = ImageDraw.Draw(icon)
    u = K * 1.1  # glyph unit
    # microphone capsule
    cw, ch = 15 * u, 25 * u
    top = cy - 20.5 * u
    d.rounded_rectangle([cx - cw / 2, top, cx + cw / 2, top + ch], radius=cw / 2, fill=GLYPH)
    # grille slots
    for i in range(3):
        y = top + 7 * u + i * 4.2 * u
        d.rounded_rectangle([cx - 4.2 * u, y, cx + 4.2 * u, y + 1.6 * u], radius=0.8 * u, fill=GRILLE)
    # U-shaped holder
    hw = 12.5 * u
    d.arc([cx - hw, top + 6 * u, cx + hw, top + ch + 6.5 * u], start=0, end=180, fill=GLYPH, width=int(3.2 * u))
    d.rectangle([cx - hw, top + 10 * u, cx - hw + 3.2 * u, top + ch * 0.62 + 6 * u], fill=GLYPH)
    d.rectangle([cx + hw - 3.2 * u, top + 10 * u, cx + hw, top + ch * 0.62 + 6 * u], fill=GLYPH)
    # stem and base
    d.rectangle([cx - 1.6 * u, top + ch + 6 * u, cx + 1.6 * u, top + ch + 12 * u], fill=GLYPH)
    d.rounded_rectangle([cx - 9 * u, top + ch + 11 * u, cx + 9 * u, top + ch + 14.2 * u], radius=1.6 * u, fill=GLYPH)

    # keep everything inside the outer shape
    alpha = ImageChops.multiply(icon.split()[3], shape_mask())
    icon.putalpha(alpha)

    os.makedirs(os.path.join(OUT, "icons"), exist_ok=True)
    for size in (86, 108, 128, 172, 256):
        icon.resize((size, size), Image.LANCZOS).save(os.path.join(OUT, "icons", "%d.png" % size))
    icon.resize((256, 256), Image.LANCZOS).save(os.path.join(OUT, "logo-preview.png"))
    print("icons written to", os.path.join(OUT, "icons"))


if __name__ == "__main__":
    main()
