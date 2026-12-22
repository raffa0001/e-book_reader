#!/usr/bin/env python3
"""Draw the E-Books launcher icon (unicorn mascot over an open book).

The image-generation route was unavailable (no credits on the account), so
the icon is drawn with Pillow instead: flat vector-style shapes in the app's
sepia palette, rendered at 2048px and downscaled (LANCZOS) into the five
Android densities as both ic_launcher.png and ic_launcher_foreground.png.

Re-run after tweaking coordinates:  python3 tools/make_icon.py
Preview:  /tmp/opencode/icon_preview.png
"""
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "android" / "app" / "src" / "main" / "res"

S = 2048  # master render size; densities are downscaled from it

CREAM = "#F4ECD8"
BROWN = "#8B5E3C"
DARK_BROWN = "#6B4226"
WHITE = "#FFFFFF"
MUZZLE = "#EFD3C0"
TAN = "#C89B7B"
GOLD = "#D9A468"
PAGE = "#FFF9EF"
INK = "#3B2416"
OUTLINE = int(0.010 * S)


def _pts(coords):
    return [(x * S, y * S) for x, y in coords]


def draw_unicorn(d: ImageDraw.ImageDraw) -> None:
    # Mane blobs behind the head (right side).
    for cx, cy, r in ((0.66, 0.40, 0.060), (0.70, 0.48, 0.055), (0.66, 0.56, 0.050)):
        d.ellipse(
            [(cx - r) * S, (cy - r) * S, (cx + r) * S, (cy + r) * S],
            fill=DARK_BROWN,
        )
    # Horn: tapered spike with three chevrons for the spiral.
    d.polygon(_pts([(0.475, 0.34), (0.525, 0.34), (0.455, 0.14)]), fill=GOLD)
    for t in (0.30, 0.25, 0.20):
        w = 0.020 * (t - 0.12) / 0.22
        d.polygon(
            _pts([(0.475 - w, t + 0.015), (0.525 - w, t + 0.015), (0.505 - w, t - 0.015)]),
            fill=BROWN,
        )
    # Ear with inner tan triangle.
    d.polygon(
        _pts([(0.56, 0.34), (0.63, 0.25), (0.65, 0.36)]),
        fill=WHITE,
        outline=BROWN,
        width=OUTLINE,
    )
    d.polygon(_pts([(0.585, 0.33), (0.625, 0.28), (0.635, 0.345)]), fill=MUZZLE)
    # Head and muzzle (profile, facing left). The outline keeps the white
    # head legible against both the cream field and the book pages.
    d.ellipse(
        [0.37 * S, 0.31 * S, 0.67 * S, 0.57 * S],
        fill=WHITE,
        outline=BROWN,
        width=OUTLINE,
    )
    d.ellipse([0.315 * S, 0.44 * S, 0.485 * S, 0.565 * S], fill=MUZZLE)
    # Nostril and eye.
    d.ellipse([0.345 * S, 0.485 * S, 0.365 * S, 0.505 * S], fill=INK)
    d.ellipse([0.455 * S, 0.40 * S, 0.487 * S, 0.432 * S], fill=INK)
    d.ellipse([0.463 * S, 0.408 * S, 0.473 * S, 0.418 * S], fill=PAGE)


def draw_book(d: ImageDraw.ImageDraw) -> None:
    # Brown edge peeking behind the pages.
    edge = 0.014
    d.polygon(
        _pts([(0.5, 0.665), (0.20, 0.60), (0.18, 0.815), (0.5, 0.875)]), fill=BROWN
    )
    d.polygon(
        _pts([(0.5, 0.665), (0.80, 0.60), (0.82, 0.815), (0.5, 0.875)]), fill=BROWN
    )
    # Pages.
    d.polygon(_pts([(0.5, 0.68), (0.22, 0.62), (0.20, 0.80), (0.5, 0.86)]), fill=PAGE)
    d.polygon(_pts([(0.5, 0.68), (0.78, 0.62), (0.80, 0.80), (0.5, 0.86)]), fill=PAGE)
    # Spine.
    d.polygon(_pts([(0.488, 0.68), (0.512, 0.68), (0.512, 0.86), (0.488, 0.86)]), fill=BROWN)
    # Two quiet text lines per page.
    for x0, x1 in ((0.26, 0.44), (0.56, 0.74)):
        for y in (0.70, 0.75):
            d.line([(x0 * S, (y + 0.012) * S), (x1 * S, (y - 0.006) * S)], fill=TAN, width=int(0.008 * S))


def render() -> Image.Image:
    img = Image.new("RGB", (S, S), CREAM)
    d = ImageDraw.Draw(img)
    draw_unicorn(d)
    draw_book(d)
    return img


def main() -> None:
    master = render()
    master.save("/tmp/opencode/icon_preview.png")
    sizes = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    for density, size in sizes.items():
        small = master.resize((size, size), Image.LANCZOS)
        folder = RES / f"mipmap-{density}"
        folder.mkdir(parents=True, exist_ok=True)
        small.save(folder / "ic_launcher.png")
        small.save(folder / "ic_launcher_foreground.png")
        print(f"wrote mipmap-{density}/ic_launcher(.png|_foreground.png) {size}px")


if __name__ == "__main__":
    main()
