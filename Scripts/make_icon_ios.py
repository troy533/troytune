"""Generate the YouTube Music app icon (1024x1024 PNG).

Usage: python3 Scripts/make_icon_ios.py [output.png]
"""
import math
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageOps

SIZE = 1024


def radial_background(size):
    # Pillow's radial gradient is 256x256 white-at-center, black-at-edge.
    g = Image.radial_gradient("L").resize((size, size), Image.BICUBIC)
    g = ImageOps.invert(g)  # white at the corner, black at the center
    return ImageOps.colorize(
        g,
        black=(64, 34, 148),   # near the center: purple glow
        white=(8, 10, 28),     # corners: deep navy
    )


def make_icon(size=SIZE):
    k = 4  # supersample factor for the vector shapes
    S = size * k
    f = S / 1024.0

    bg = radial_background(S).convert("RGBA")

    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = S / 2, S / 2

    # vinyl disc with a red -> violet gradient
    disc_r = 372 * f
    for i in range(int(disc_r), 0, -1):
        t = i / disc_r
        col = (
            int(255 * (1 - t) + 70 * t),
            int(96 * (1 - t) + 42 * t),
            int(80 * (1 - t) + 190 * t),
            255,
        )
        d.ellipse([cx - i, cy - i, cx + i, cy + i], fill=col)

    # groove rings
    for r in range(int(disc_r * 0.82), int(disc_r * 0.99), int(18 * f)):
        d.ellipse(
            [cx - r, cy - r, cx + r, cy + r],
            outline=(255, 255, 255, 22),
            width=max(2, int(3 * f)),
        )

    # outer neon ring
    ring_r = 446 * f
    d.ellipse(
        [cx - ring_r, cy - ring_r, cx + ring_r, cy + ring_r],
        outline=(92, 226, 255, 240),
        width=int(24 * f),
    )

    # dark inner circle
    inner_r = 232 * f
    d.ellipse(
        [cx - inner_r, cy - inner_r, cx + inner_r, cy + inner_r],
        fill=(13, 12, 36, 240),
    )

    # white play triangle
    d.polygon(
        [
            (cx - 78 * f, cy - 122 * f),
            (cx - 78 * f, cy + 122 * f),
            (cx + 150 * f, cy),
        ],
        fill=(255, 255, 255, 255),
    )

    # sound waves to the right of the play button
    for i, r in enumerate((154, 196, 238)):
        rr = r * f
        d.arc(
            [cx - rr, cy - rr, cx + rr, cy + rr],
            start=-40,
            end=40,
            fill=(255, 255, 255, 235 - i * 55),
            width=int((18 - i * 3) * f),
        )

    out = Image.alpha_composite(bg, layer).resize((size, size), Image.LANCZOS)
    out = out.convert("RGB").filter(
        ImageFilter.UnsharpMask(radius=1.2, percent=60, threshold=2)
    )
    return out


def main():
    out_path = sys.argv[1] if len(sys.argv) > 1 else "AppIcon-1024.png"
    icon = make_icon(SIZE)
    icon.save(out_path, "PNG", optimize=True)
    print("wrote", out_path, icon.size)


if __name__ == "__main__":
    main()
