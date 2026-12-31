#!/usr/bin/env python3
"""Draws the app icon and builds assets/AppIcon.icns."""
import os
import shutil
import subprocess
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets")
S = 2048


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def diagonal_gradient(size, c1, c2, c3):
    small = 256
    grad = Image.new("RGB", (small, small))
    g = grad.load()
    for y in range(small):
        for x in range(small):
            t = (x + y) / (2 * (small - 1))
            if t < 0.5:
                c = lerp(c1, c2, t / 0.5)
            else:
                c = lerp(c2, c3, (t - 0.5) / 0.5)
            g[x, y] = c
    return grad.resize((size, size), Image.BICUBIC)


def stroke(draw, points, color, width):
    draw.line(points, fill=color, width=width, joint="curve")
    r = width / 2
    for (x, y) in (points[0], points[-1]):
        draw.ellipse([x - r, y - r, x + r, y + r], fill=color)


def main():
    os.makedirs(OUT, exist_ok=True)

    inset = int(S * 0.035)
    radius = int(S * 0.235)

    base = diagonal_gradient(S, (58, 132, 255), (103, 84, 255), (170, 66, 240)).convert("RGBA")

    # Glass sheen and a warm glow, both soft.
    sheen = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(sheen).ellipse(
        [-S * 0.25, -S * 0.55, S * 0.95, S * 0.45], fill=(255, 255, 255, 82)
    )
    sheen = sheen.filter(ImageFilter.GaussianBlur(S * 0.09))
    base.alpha_composite(sheen)

    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse(
        [S * 0.45, S * 0.45, S * 1.30, S * 1.25], fill=(255, 92, 170, 95)
    )
    glow = glow.filter(ImageFilter.GaussianBlur(S * 0.12))
    base.alpha_composite(glow)

    # Rounded square mask.
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle([inset, inset, S - inset, S - inset], radius=radius, fill=255)
    icon = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    icon.paste(base, (0, 0), mask)

    # Inner border: brighter on the top, softer on the bottom.
    border = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    w = int(S * 0.012)
    ImageDraw.Draw(border).rounded_rectangle(
        [inset + w // 2, inset + w // 2, S - inset - w // 2, S - inset - w // 2],
        radius=radius, outline=(255, 255, 255, 84), width=w,
    )
    icon.alpha_composite(border)

    # Down arrow geometry.
    cx = S // 2
    shaft_top = int(S * 0.300)
    shaft_bottom = int(S * 0.625)
    head_y = int(S * 0.505)
    half_w = int(S * 0.158)
    line_w = int(S * 0.102)

    def arrow(dy):
        return (
            [(cx, shaft_top + dy), (cx, shaft_bottom + dy)],
            [(cx - half_w, head_y + dy), (cx, shaft_bottom + int(S * 0.095) + dy), (cx + half_w, head_y + dy)],
        )

    # Soft shadow under the arrow.
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    for pts in arrow(int(S * 0.018)):
        stroke(sd, pts, (8, 12, 48, 130), line_w)
    shadow = shadow.filter(ImageFilter.GaussianBlur(S * 0.012))
    icon.alpha_composite(shadow)

    # Crisp white arrow.
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ad = ImageDraw.Draw(layer)
    for pts in arrow(0):
        stroke(ad, pts, (255, 255, 255, 255), line_w)
    icon.alpha_composite(layer)

    final = icon.resize((1024, 1024), Image.LANCZOS)
    final.save(os.path.join(OUT, "AppIcon-1024.png"))

    iconset = os.path.join(OUT, "AppIcon.iconset")
    shutil.rmtree(iconset, ignore_errors=True)
    os.makedirs(iconset)
    names = {
        16: ["icon_16x16.png"],
        32: ["icon_16x16@2x.png", "icon_32x32.png"],
        64: ["icon_32x32@2x.png"],
        128: ["icon_128x128.png"],
        256: ["icon_128x128@2x.png", "icon_256x256.png"],
        512: ["icon_256x256@2x.png", "icon_512x512.png"],
        1024: ["icon_512x512@2x.png"],
    }
    for size, files in names.items():
        img = final.resize((size, size), Image.LANCZOS)
        for name in files:
            img.save(os.path.join(iconset, name))

    subprocess.run(
        ["iconutil", "-c", "icns", iconset, "-o", os.path.join(OUT, "AppIcon.icns")],
        check=True,
    )
    shutil.rmtree(iconset)
    print("Wrote assets/AppIcon.icns")


if __name__ == "__main__":
    main()
