"""Renders the Confluo launcher icon (straw hat over rolling waves) with Pillow.

Usage (from app/):  python tool/render_app_icon.py
Then:               dart run flutter_launcher_icons
"""
import math
import os

from PIL import Image, ImageDraw

SIZE = 1024
SS = 2  # supersampling factor for smooth edges
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "branding")

SHALLOWS = (127, 211, 245)
SEA = (30, 155, 215)
DEEP = (11, 95, 165)
FOAM = (234, 247, 253)
STRAW = (244, 196, 48)
STRAW_DARK = (224, 168, 0)
BAND = (215, 38, 61)


def wave(draw, s, y, amp, wavelength, phase, color):
    pts = [(0, s)]
    for x in range(0, s + 1, 4):
        pts.append((x, y + amp * math.sin(2 * math.pi * x / wavelength + phase)))
    pts.append((s, s))
    draw.polygon(pts, fill=color)


def hat(draw, s, cx, top, scale):
    k = s / 1024 * scale
    # back brim, crown, band, front brim lip
    draw.ellipse([cx - 400 * k, top + 190 * k, cx + 400 * k, top + 290 * k], fill=STRAW_DARK)
    draw.chord([cx - 215 * k, top, cx + 215 * k, top + 420 * k], 180, 360, fill=STRAW)
    draw.rectangle([cx - 215 * k, top + 150 * k, cx + 215 * k, top + 210 * k], fill=STRAW)
    draw.rectangle([cx - 217 * k, top + 150 * k, cx + 217 * k, top + 215 * k], fill=BAND)
    draw.chord([cx - 400 * k, top + 170 * k, cx + 400 * k, top + 320 * k], 0, 180, fill=STRAW)


def render(background=True, hat_scale=1.0):
    s = SIZE * SS
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if background:
        for y in range(s):  # vertical sky-to-sea gradient
            t = y / s
            c = tuple(int(SHALLOWS[i] + (SEA[i] - SHALLOWS[i]) * t) for i in range(3))
            d.line([(0, y), (s, y)], fill=c)
    hat(d, s, s / 2, s * 0.22, hat_scale)
    wave(d, s, s * 0.60, s * 0.03, s / 4, 0.0, FOAM)
    wave(d, s, s * 0.70, s * 0.028, s / 3.5, 1.4, SEA)
    wave(d, s, s * 0.82, s * 0.025, s / 3, 2.6, DEEP)
    return img.resize((SIZE, SIZE), Image.LANCZOS)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    render().convert("RGB").save(os.path.join(OUT, "app_icon.png"))
    # Android adaptive icons crop to the inner ~66%, so shrink the art.
    fg = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    inner = render(background=True).resize((int(SIZE * 0.66),) * 2, Image.LANCZOS)
    off = (SIZE - inner.width) // 2
    fg.paste(inner, (off, off))
    fg.save(os.path.join(OUT, "app_icon_foreground.png"))
    print("wrote", os.path.abspath(OUT))
