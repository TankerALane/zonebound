"""Make Media/icon.tga (64x64, 32-bit, uncompressed) from docs/zonebound_logo.png.

Trims to the logo's gold frame, makes the corners outside its rounded border transparent and
scales down. Needs Pillow. Run from the repo root: python scripts/make_icon.py
"""
from PIL import Image, ImageDraw

SRC = "docs/zonebound_logo.png"
OUT = "Media/icon.tga"
FRAME = (3, 3, 389, 389)   # the gold frame inside the 390x390 logo
RADIUS = 0.11              # corner radius as a share of the width

im = Image.open(SRC).convert("RGBA").crop(FRAME)
size = im.size[0] * 4
big = im.resize((size, size), Image.LANCZOS)
mask = Image.new("L", (size, size), 0)
ImageDraw.Draw(mask).rounded_rectangle((0, 0, size - 1, size - 1), radius=int(size * RADIUS), fill=255)
big.putalpha(mask)
big.resize((64, 64), Image.LANCZOS).save(OUT, compression=None)
print("Wrote", OUT)
