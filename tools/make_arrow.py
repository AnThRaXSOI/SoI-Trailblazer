"""Draw the waypoint arrow styles as WoW textures: SoI_Path/Media/arrow*.tga (128x128, 32-bit).
The chevron is the mockup's SVG (path M32 4 L54 56 L32 44 L10 56 Z); the others are the same size so they swap in place.
Light fill, dark 2px outline, soft glow: the addon tints them (green ahead, gold aside, red behind).
No dependencies: rasterizes with 4x4 supersampling and writes an uncompressed TGA.
Usage: python -I tools/make_arrow.py"""
import math, pathlib, struct

S, SCALE, OFF = 128, 1.25, 24            # 64-unit SVG box -> 80 px, centred, 24 px margin for the glow
FILL, STROKE = (0xF2, 0xEE, 0xFF), (0x1A, 0x10, 0x2E)
HALF_STROKE, GLOW_SIGMA, GLOW_ALPHA = 1.0 * SCALE, 6.0, 0.7
MEDIA = pathlib.Path(__file__).resolve().parent.parent / "SoI_Path" / "Media"
STYLES = {  # file name: polygon in the 64-unit box, tip at the top
    "arrow": [(32, 4), (54, 56), (32, 44), (10, 56)],                                # chevron (the mockup's)
    "arrow_needle": [(32, 2), (41, 58), (32, 50), (23, 58)],                         # slim needle
    "arrow_classic": [(32, 4), (54, 30), (40, 30), (40, 60), (24, 60), (24, 30), (10, 30)],  # head and shaft
    "arrow_dart": [(32, 4), (56, 58), (8, 58)],                                      # solid dart
}


def draw(poly):
    pts = [(OFF + x * SCALE, OFF + y * SCALE) for x, y in poly]
    edges = list(zip(pts, pts[1:] + pts[:1]))

    def inside(x, y):
        hit = False
        for (x1, y1), (x2, y2) in edges:
            if (y1 > y) != (y2 > y) and x < x1 + (y - y1) * (x2 - x1) / (y2 - y1): hit = not hit
        return hit

    def edge_dist(x, y):
        best = 1e9
        for (x1, y1), (x2, y2) in edges:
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

    out = bytearray()
    for y in range(S):
        for x in range(S):
            a_s = min(1.0, shape[y][x])
            col = [FILL[c] * fill_c[y][x] + STROKE[c] * stroke_c[y][x] for c in range(3)]
            col = [v / a_s for v in col] if a_s > 0 else list(FILL)
            g = min(1.0, glow[y][x] * GLOW_ALPHA * 1.6)
            a = a_s + g * (1 - a_s)
            rgb = [(col[c] * a_s + FILL[c] * g * (1 - a_s)) / a if a > 0 else 0 for c in range(3)]
            out += bytes((round(rgb[2]), round(rgb[1]), round(rgb[0]), round(a * 255)))
    return out


def at(px, x, y): i = (y * S + x) * 4; return px[i + 2], px[i + 1], px[i], px[i + 3]


for name, poly in STYLES.items():
    px = draw(poly)
    # self-check: the body under the tip is solid, the corners transparent
    assert at(px, int(OFF + 32 * SCALE), int(OFF + 24 * SCALE)) == (*FILL, 255), f"{name}: body is solid"
    assert at(px, 0, 0)[3] == 0 and at(px, S - 1, S - 1)[3] == 0, f"{name}: corners are transparent"
    if name == "arrow": assert at(px, int(OFF + 32 * SCALE), int(OFF + 52 * SCALE))[3] < 200, "chevron notch is see-through"
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, S, S, 32, 0x28)  # uncompressed, BGRA, top-left origin
    (MEDIA / f"{name}.tga").write_bytes(header + bytes(px))
    print("wrote", name, len(header) + len(px), "bytes")
