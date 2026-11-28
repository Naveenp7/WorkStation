"""Generates the Workstation brand assets (app icon, adaptive layers, splash, logo).
Run:  python tool/make_brand.py
"""
import os
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "brand")
INK = (20, 20, 20, 255)
WHITE = (255, 255, 255, 255)
ORANGE = (255, 90, 31, 255)
S = 4  # supersampling


def mark(size, color=WHITE):
    """The mark: a window/monitor frame with an orange status dot and two lines."""
    W = size * S
    im = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    stroke = int(W * 0.075)
    pad = int(W * 0.08)
    box = (pad, int(W * 0.14), W - pad, W - int(W * 0.14))
    d.rounded_rectangle(box, radius=int(W * 0.17), outline=color, width=stroke)
    # status dot
    cx, cy, r = int(W * 0.33), int(W * 0.39), int(W * 0.075)
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=ORANGE)
    # lines
    lh = int(W * 0.07)
    y1 = int(W * 0.56)
    d.rounded_rectangle((int(W * 0.26), y1, int(W * 0.74), y1 + lh), radius=lh // 2, fill=color)
    y2 = y1 + int(lh * 1.9)
    d.rounded_rectangle((int(W * 0.26), y2, int(W * 0.56), y2 + lh), radius=lh // 2, fill=color)
    return im.resize((size, size), Image.LANCZOS)


def tile(size, rounded=True):
    W = size * S
    im = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    if rounded:
        d.rounded_rectangle((0, 0, W - 1, W - 1), radius=int(W * 0.235), fill=INK)
    else:
        d.rectangle((0, 0, W, W), fill=INK)
    im = im.resize((size, size), Image.LANCZOS)
    m = mark(int(size * 0.62))
    off = (size - m.width) // 2
    im.alpha_composite(m, (off, off))
    return im


def centered(canvas, inner, scale):
    W = canvas
    im = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    t = inner(int(W * scale))
    off = (W - t.width) // 2
    im.alpha_composite(t, (off, off))
    return im


os.makedirs(OUT, exist_ok=True)
tile(1024, rounded=False).save(os.path.join(OUT, "icon.png"))           # iOS / legacy (OS masks it)
centered(1024, mark, 0.50).save(os.path.join(OUT, "icon_foreground.png"))  # adaptive foreground (safe zone)
centered(1024, lambda s: mark(s, INK), 0.50).save(os.path.join(OUT, "icon_monochrome.png"))
tile(512).save(os.path.join(OUT, "logo.png"))                            # in-app logo
centered(1152, tile, 0.50).save(os.path.join(OUT, "splash_android12.png"))
centered(768, tile, 0.42).save(os.path.join(OUT, "splash.png"))
print("ok")
