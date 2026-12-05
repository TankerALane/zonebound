"""Draw Media/icon.tga: a 64x64 placeholder (gold compass ring and needle crossed by a
leather strap) until the real zonebound_logo.png is converted. Plain Python, no Pillow.
Replace it with a 64x64 TGA made from the logo (see NOTES.md)."""
import math, os, struct

N = 64
GOLD = (224, 176, 64)
GOLD_DARK = (150, 105, 30)
STRAP = (120, 72, 38)
STRAP_EDGE = (80, 45, 22)
TEAL = (76, 211, 182)
NAVY = (14, 30, 46)

px = [[(0, 0, 0, 0)] * N for _ in range(N)]
c = (N - 1) / 2
for y in range(N):
    for x in range(N):
        dx, dy = x - c, y - c
        r = math.hypot(dx, dy)
        col = None
        if r <= 29:
            col = NAVY + (255,)
        if 24 <= r <= 29:
            col = (GOLD if r < 27.5 else GOLD_DARK) + (255,)
        # leather strap: a band along the diagonal, over the ring
        d = abs(dx + dy) / math.sqrt(2)
        if r <= 31 and d <= 6:
            col = (STRAP_EDGE if d > 4.8 else STRAP) + (255,)
        # needle: north half teal, south half gold, a thin diamond
        if abs(dx) * 5 + abs(dy) <= 21 and r < 22:
            col = (TEAL if dy < 0 else GOLD) + (255,)
        if r <= 2.2:
            col = GOLD_DARK + (255,)
        if col:
            px[y][x] = col

out = os.path.join(os.path.dirname(__file__), "..", "Media", "icon.tga")
os.makedirs(os.path.dirname(out), exist_ok=True)
with open(out, "wb") as f:
    # uncompressed true-color, 32 bpp, top-left origin (descriptor 0x28: 8 alpha bits + top origin)
    f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, N, N, 32, 0x28))
    for row in px:
        for (r, g, b, a) in row:
            f.write(bytes((b, g, r, a)))
print("wrote", os.path.normpath(out))
