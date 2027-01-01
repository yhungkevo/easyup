#!/usr/bin/env python3
"""Draws the black and gold easyup! app icon and builds assets/AppIcon.icns."""
import os
import shutil
import subprocess
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets")
S = 2048

FONT_CANDIDATES = [
    "/System/Library/Fonts/Supplemental/Didot.ttc",
    "/System/Library/Fonts/Supplemental/Baskerville.ttc",
    "/System/Library/Fonts/Supplemental/Georgia Bold.ttf",
    "/System/Library/Fonts/Supplemental/Times New Roman Bold.ttf",
    "/System/Library/Fonts/NewYork.ttf",
]


def vertical_gradient(size, top, bottom):
    grad = Image.new("RGB", (1, size))
    g = grad.load()
    for y in range(size):
        t = y / max(1, size - 1)
        g[0, y] = tuple(int(round(top[i] + (bottom[i] - top[i]) * t)) for i in range(3))
    return grad.resize((size, size), Image.BICUBIC)


def pick_font(size):
    for path in FONT_CANDIDATES:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size, index=0)
            except Exception:
                continue
    return ImageFont.load_default()


def main():
    os.makedirs(OUT, exist_ok=True)

    inset = int(S * 0.035)
    radius = int(S * 0.225)

    # Obsidian base.
    base = vertical_gradient(S, (30, 30, 34), (6, 6, 8)).convert("RGBA")

    # Soft warm gold light from the top right.
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse(
        [S * 0.42, -S * 0.30, S * 1.20, S * 0.62], fill=(201, 164, 92, 58)
    )
    glow = glow.filter(ImageFilter.GaussianBlur(S * 0.11))
    base.alpha_composite(glow)

    # A quiet sheen on the top edge.
    sheen = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(sheen).ellipse(
        [-S * 0.20, -S * 0.55, S * 0.95, S * 0.30], fill=(255, 255, 255, 26)
    )
    sheen = sheen.filter(ImageFilter.GaussianBlur(S * 0.09))
    base.alpha_composite(sheen)

    # Rounded square mask.
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle([inset, inset, S - inset, S - inset], radius=radius, fill=255)
    icon = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    icon.paste(base, (0, 0), mask)

    # Gold outer border and a fine inner hairline.
    border = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    bd = ImageDraw.Draw(border)
    w = int(S * 0.010)
    bd.rounded_rectangle(
        [inset + w // 2, inset + w // 2, S - inset - w // 2, S - inset - w // 2],
        radius=radius, outline=(214, 182, 112, 235), width=w,
    )
    inner = inset + int(S * 0.042)
    bd.rounded_rectangle(
        [inner, inner, S - inner, S - inner],
        radius=max(1, radius - int(S * 0.030)), outline=(255, 255, 255, 34), width=int(S * 0.003),
    )
    icon.alpha_composite(border)

    # Gold serif monogram.
    font = pick_font(int(S * 0.56))
    text = "e!"
    probe = ImageDraw.Draw(Image.new("RGBA", (8, 8)))
    left, top, right, bottom = probe.textbbox((0, 0), text, font=font)
    tw, th = right - left, bottom - top
    tx = (S - tw) / 2 - left
    ty = (S - th) / 2 - top - int(S * 0.012)

    text_mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(text_mask).text((tx, ty), text, font=font, fill=255)

    # Soft shadow behind the letters.
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    shadow_mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(shadow_mask).text((tx, ty + int(S * 0.014)), text, font=font, fill=170)
    shadow_mask = shadow_mask.filter(ImageFilter.GaussianBlur(S * 0.012))
    shadow.paste((0, 0, 0, 255), (0, 0), shadow_mask)
    icon.alpha_composite(shadow)

    # Brushed gold gradient through the text mask.
    gold = vertical_gradient(S, (242, 223, 174), (176, 137, 70)).convert("RGBA")
    icon.paste(gold, (0, 0), text_mask)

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
