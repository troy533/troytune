"""Generate the app icon (1024x1024 PNG) from Scripts/icon-source.png.

Usage: python3 Scripts/make_icon_ios.py [output.png]
"""
import os
import sys

from PIL import Image, ImageFilter

SIZE = 1024


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    src = os.path.join(here, "icon-source.png")
    out_path = sys.argv[1] if len(sys.argv) > 1 else "AppIcon-1024.png"

    img = Image.open(src).convert("RGB")
    img = img.resize((SIZE, SIZE), Image.LANCZOS)
    img = img.filter(ImageFilter.UnsharpMask(radius=1.0, percent=80, threshold=2))
    img.save(out_path, "PNG", optimize=True)
    print("wrote", out_path, img.size)


if __name__ == "__main__":
    main()
