#!/usr/bin/env python3
"""Builds the app icon and disk image background from cards drawn by the engine.

Usage: make-icon.py <folder of rendered cards (PNG or PPM)>
Needs Pillow and NumPy. The results are committed, so building the app doesn't need this.
"""
import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

cards = Path(sys.argv[1])
root = Path(__file__).resolve().parent.parent
S = 2048

def squircle(size, box, n=5.0):
    y, x = np.mgrid[0:size, 0:size] + 0.5
    r = box / 2
    d = np.abs((x - size / 2) / r) ** n + np.abs((y - size / 2) / r) ** n
    return Image.fromarray((np.clip((1 - d) * r / n + 0.5, 0, 1) * 255).astype("uint8"))

def vertical(top, bottom, size):
    t = np.linspace(0, 1, size)[:, None, None]
    a = (np.array(top) * (1 - t) + np.array(bottom) * t) * np.ones((1, size, 1))
    return Image.fromarray(a.astype("uint8"))

def card(name, width):
    f = next(cards.glob(name + ".p*"))
    im = Image.open(f).convert("RGB").resize((width, round(width / 1.5851)), Image.LANCZOS)
    m = Image.new("L", im.size, 0)
    r = round(width * 0.045)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, im.width - 1, im.height - 1), r, fill=255)
    # A thin bright bevel, brighter on top.
    inner = Image.new("L", im.size, 0)
    ImageDraw.Draw(inner).rounded_rectangle((5, 5, im.width - 6, im.height - 6), r - 5, fill=255)
    edge = ImageChops.subtract(m, inner)
    fade = Image.linear_gradient("L").resize(im.size).point(lambda v: 235 - v * 3 // 4)
    im.paste(Image.new("RGB", im.size, (255, 255, 255)), mask=ImageChops.multiply(edge, fade))
    im.putalpha(m)
    return im

def place(canvas, im, centre, angle, shadow=0.62):
    r = im.rotate(angle, Image.BICUBIC, expand=True)
    at = (round(centre[0] - r.width / 2), round(centre[1] - r.height / 2))
    s = Image.new("L", canvas.size, 0)
    s.paste(r.getchannel("A").point(lambda v: int(v * shadow)), (at[0], at[1] + 44))
    canvas.paste((0, 0, 0), mask=s.filter(ImageFilter.GaussianBlur(46)))
    canvas.paste(r, at, r)

body = vertical((64, 67, 73), (13, 14, 16), S)
glow = Image.radial_gradient("L").resize((S * 2, S)).crop((S // 2, 0, S * 3 // 2, S)).point(lambda v: max(0, 110 - v))
body.paste((150, 156, 168), mask=ImageChops.offset(glow, 0, -S // 3))
place(body, card("twill-carbon", 1080), (1024, 775), 14)
place(body, card("platinum-titanium", 1130), (1024, 975), 14)
place(body, card("bullion", 1180), (1024, 1200), 14)

mask = squircle(S, S * 824 / 1024)
rim = ImageChops.subtract(mask, squircle(S, S * 824 / 1024 - 12))
body.paste((255, 255, 255), mask=ImageChops.multiply(rim, Image.linear_gradient("L").resize((S, S)).point(lambda v: 130 - v // 3)))
icon = Image.new("RGBA", (S, S))
drop = Image.new("RGBA", (S, S), (0, 0, 0, 255))
drop.putalpha(ImageChops.offset(mask, 0, 24).filter(ImageFilter.GaussianBlur(26)).point(lambda v: v * 3 // 10))
icon.alpha_composite(drop)
body.putalpha(mask)
icon.alpha_composite(body)
out = root / "App/Resources/Assets.xcassets/AppIcon.appiconset"
for s in (16, 32, 64, 128, 256, 512, 1024):
    icon.resize((s, s), Image.LANCZOS).save(out / f"icon_{s}.png", optimize=True)

bg = vertical((236, 237, 240), (206, 208, 213), 1320).crop((0, 0, 1320, 800))
d = ImageDraw.Draw(bg)
d.line([(590, 380), (722, 380)], fill=(120, 124, 132), width=6)
d.line([(696, 354), (724, 380), (696, 406)], fill=(120, 124, 132), width=6, joint="curve")
bg.save(root / "Tools/dmg-background.png", dpi=(144, 144), optimize=True)
