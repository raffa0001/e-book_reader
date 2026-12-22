#!/usr/bin/env python3
"""Rasterize tools/icon.svg into the Android launcher densities.

Source of truth: tools/icon.svg (unicorn head over an open book, cream
field). Each density is rendered straight from the vector, so no downscale
artifacts. Writes ic_launcher.png (legacy) and ic_launcher_foreground.png
(adaptive-icon layer) into mdpi..xxxhdpi.

Needs cairosvg plus the system libcairo:
    python3 -m venv .venv && .venv/bin/pip install cairosvg
    .venv/bin/python tools/make_icon.py
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "android" / "app" / "src" / "main" / "res"
SVG = Path(__file__).resolve().parent / "icon.svg"

SIZES = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}


def main() -> None:
    try:
        import cairosvg
    except ImportError:
        sys.exit(
            "cairosvg missing — create a venv and install it:\n"
            "  python3 -m venv .venv && .venv/bin/pip install cairosvg\n"
            "  .venv/bin/python tools/make_icon.py",
        )
    if not SVG.exists():
        sys.exit(f"missing icon source: {SVG}")

    for density, size in SIZES.items():
        png = cairosvg.svg2png(
            url=str(SVG), output_width=size, output_height=size
        )
        folder = RES / f"mipmap-{density}"
        folder.mkdir(parents=True, exist_ok=True)
        (folder / "ic_launcher.png").write_bytes(png)
        (folder / "ic_launcher_foreground.png").write_bytes(png)
        print(f"wrote mipmap-{density}/ic_launcher(.png|_foreground.png) {size}px")

    cairosvg.svg2png(
        url=str(SVG), write_to="/tmp/opencode/icon_preview.png",
        output_width=512, output_height=512,
    )
    print("preview: /tmp/opencode/icon_preview.png")


if __name__ == "__main__":
    main()
