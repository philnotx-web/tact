#!/usr/bin/env python3
"""Renders the Tact app icon (a dot resting on a line) as AppIcon.png and AppIcon.icns.

Usage: python3 Support/make_icon.py   (needs Pillow: pip install pillow)
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

SCALE = 4                     # supersampling
SIZE = 1024 * SCALE
OUT = Path(__file__).resolve().parent


def squircle_mask(size, inset, exponent=5.0):
    """Superellipse mask approximating Apple's continuous-corner icon shape."""
    mask = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask)
    half = (size - 2 * inset) / 2
    cx = cy = size / 2
    points = []
    steps = 2048
    import math
    for i in range(steps):
        t = 2 * math.pi * i / steps
        ct, st = math.cos(t), math.sin(t)
        x = cx + half * (abs(ct) ** (2 / exponent)) * (1 if ct >= 0 else -1)
        y = cy + half * (abs(st) ** (2 / exponent)) * (1 if st >= 0 else -1)
        points.append((x, y))
    draw.polygon(points, fill=255)
    return mask


def vertical_gradient(size, top, bottom):
    grad = Image.new("RGB", (1, 256))
    for y in range(256):
        f = y / 255
        grad.putpixel((0, y), tuple(int(top[i] + (bottom[i] - top[i]) * f) for i in range(3)))
    return grad.resize((size, size), Image.BICUBIC)


def render():
    inset = 100 * SCALE
    canvas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    mask = squircle_mask(SIZE, inset)

    # Soft shadow below the body
    shadow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    shadow_mask = mask.filter(ImageFilter.GaussianBlur(18 * SCALE))
    shadow.paste((0, 0, 0, 90), (0, 10 * SCALE), shadow_mask)
    canvas = Image.alpha_composite(canvas, shadow)

    # Body: quiet silver gradient
    body = vertical_gradient(SIZE, (253, 253, 254), (224, 225, 230)).convert("RGBA")
    body.putalpha(mask)
    canvas = Image.alpha_composite(canvas, body)

    # Hairline edge
    edge = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    inner = squircle_mask(SIZE, inset + 3 * SCALE)
    ring = Image.eval(Image.composite(mask, Image.new("L", (SIZE, SIZE), 0), Image.eval(inner, lambda v: 255 - v)), lambda v: v)
    edge.paste((0, 0, 0, 38), (0, 0), ring)
    canvas = Image.alpha_composite(canvas, edge)

    # The mark: a dot resting on a line
    mark = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(mark)
    graphite = (29, 29, 31, 255)
    line_w, line_h = 470 * SCALE, 54 * SCALE
    line_y = 632 * SCALE
    line_x = (SIZE - line_w) // 2
    draw.rounded_rectangle([line_x, line_y, line_x + line_w, line_y + line_h], radius=line_h // 2, fill=graphite)
    dot_d = 214 * SCALE
    dot_cx = 566 * SCALE
    dot_bottom = line_y - 18 * SCALE
    draw.ellipse([dot_cx - dot_d // 2, dot_bottom - dot_d, dot_cx + dot_d // 2, dot_bottom], fill=graphite)

    # Subtle depth on the mark
    mark_shadow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    mark_shadow.paste((0, 0, 0, 60), (0, 8 * SCALE), mark.getchannel("A").filter(ImageFilter.GaussianBlur(10 * SCALE)))
    canvas = Image.alpha_composite(canvas, mark_shadow)
    canvas = Image.alpha_composite(canvas, mark)

    icon = canvas.resize((1024, 1024), Image.LANCZOS)
    icon.save(OUT / "AppIcon.png")
    icon.save(OUT / "AppIcon.icns", sizes=[(16, 16), (32, 32), (64, 64), (128, 128), (256, 256), (512, 512), (1024, 1024)])
    print("Wrote", OUT / "AppIcon.png", "and", OUT / "AppIcon.icns")


if __name__ == "__main__":
    render()
