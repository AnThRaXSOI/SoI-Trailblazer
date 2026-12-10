"""Draw the waypoint arrow from mock/mock.html as a WoW texture: SoI_Path/Media/arrow.tga (128x128, 32-bit).
Same shape as the mockup's SVG (path M32 4 L54 56 L32 44 L10 56 Z, teal fill, dark 2px outline, soft teal glow).
No dependencies: rasterizes with 4x4 supersampling and writes an uncompressed TGA.
Usage: python -I tools/make_arrow.py"""
import math, pathlib, struct

S, SCALE, OFF = 128, 1.25, 24            # 64-unit SVG box -> 80 px, centred, 24 px margin for the glow
POLY = [(32, 4), (54, 56), (32, 44), (10, 56)]
FILL, STROKE = (0x2F, 0xD3, 0xC4), (0x0B, 0x3B, 0x37)
HALF_STROKE, GLOW_SIGMA, GLOW_ALPHA = 1.0 * SCALE, 6.0, 0.7
OUT = pathlib.Path(__file__).resolve().parent.parent / "SoI_Path" / "Media" / "arrow.tga"
pts = [(OFF + x * SCALE, OFF + y * SCALE) for x, y in POLY]

def inside(x, y):
    hit = False
    for (x1, y1), (x2, y2) in zip(pts, pts[1:] + pts[:1]):
        if (y1 > y) != (y2 > y) and x < x1 + (y - y1) * (x2 - x1) / (y2 - y1): hit = not hit
    return hit

def edge_dist(x, y):
    best = 1e9
    for (x1, y1), (x2, y2) in zip(pts, pts[1:] + pts[:1]):
        dx, dy = x2 - x1, y2 - y1
        t = max(0.0, min(1.0, ((x - x1) * dx + (y - y1) * dy) / (dx * dx + dy * dy)))
        best = min(best, math.hypot(x - x1 - t * dx, y - y1 - t * dy))
    return best

N = 4
fill_c, stroke_c = [[0.0] * S for _ in range(S)], [[0.0] * S for _ in range(S)]
for py in range(S):
    for px in range(S):
        f = s = 0
        for j in range(N):
            for i in range(N):
                x, y = px + (i + 0.5) / N, py + (j + 0.5) / N
                if edge_dist(x, y) <= HALF_STROKE: s += 1
                elif inside(x, y): f += 1
        fill_c[py][px], stroke_c[py][px] = f / N / N, s / N / N
shape = [[fill_c[y][x] + stroke_c[y][x] for x in range(S)] for y in range(S)]

# glow = gaussian-blurred shape alpha (separable)
r = int(GLOW_SIGMA * 3)
k = [math.exp(-(i * i) / (2 * GLOW_SIGMA ** 2)) for i in range(-r, r + 1)]
k = [v / sum(k) for v in k]
def blur(rows):
    return [[sum(k[i + r] * row[min(S - 1, max(0, x + i))] for i in range(-r, r + 1)) for x in range(S)] for row in rows]
glow = blur(shape)                                                    # rows
glow = [list(c) for c in zip(*blur([list(c) for c in zip(*glow)]))]  # then columns

px_bytes = bytearray()
for y in range(S):
    for x in range(S):
        a_s = min(1.0, shape[y][x])
        col = [FILL[c] * fill_c[y][x] + STROKE[c] * stroke_c[y][x] for c in range(3)]
        col = [v / a_s for v in col] if a_s > 0 else list(FILL)
        g = min(1.0, glow[y][x] * GLOW_ALPHA * 1.6)
        a = a_s + g * (1 - a_s)
        rgb = [(col[c] * a_s + FILL[c] * g * (1 - a_s)) / a if a > 0 else 0 for c in range(3)]
        px_bytes += bytes((round(rgb[2]), round(rgb[1]), round(rgb[0]), round(a * 255)))

# self-check: tip is solid, the notch between the wings is clear, the outline is dark, edges are transparent
def at(x, y): i = (y * S + x) * 4; return px_bytes[i + 2], px_bytes[i + 1], px_bytes[i], px_bytes[i + 3]
assert at(int(OFF + 32 * SCALE), int(OFF + 20 * SCALE)) == (*FILL, 255), "arrow body is solid teal"
assert at(int(OFF + 32 * SCALE), int(OFF + 52 * SCALE))[3] < 200, "notch under the arrow is see-through"
assert at(0, 0)[3] == 0 and at(S - 1, S - 1)[3] == 0, "corners are transparent"

OUT.parent.mkdir(parents=True, exist_ok=True)
header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, S, S, 32, 0x28)  # uncompressed, BGRA, top-left origin
OUT.write_bytes(header + bytes(px_bytes))
print("wrote", OUT, len(header) + len(px_bytes), "bytes")
