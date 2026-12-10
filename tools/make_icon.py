"""Draw the SoI Path icon: SoI_Path/Media/icon.tga (128x128, 32-bit). A sprouting seed, a dashed route winding away
from it, and the guide's waypoint arrow at the end, on a dark rounded tile in the addon's purple -> teal palette (UI.lua ns.C / ns.Bar).
Used for the AddOns list (## IconTexture) and the logo in the guide window, hub and prompts. Bold shapes so it still
reads at 16-20 px. No dependencies: 4x4 supersampling, uncompressed TGA. --preview <png> also writes a PNG.
Usage: python -I tools/make_icon.py [--preview out.png]"""
import math, pathlib, struct, sys, zlib

S, N = 128, 4
OUT = pathlib.Path(__file__).resolve().parent.parent / "SoI_Path" / "Media" / "icon.tga"
PURPLE, TEAL = (0x6B, 0x4C, 0xFF), (0x2F, 0xD3, 0xC4)
DARK = (0x0B, 0x0E, 0x15)

def mix(a, b, t): return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))

# Tile: rounded square with a vertical dark gradient and a purple -> teal rim.
def tile_d(x, y, inset=4, r=24):
    qx, qy = abs(x - 64) - (64 - inset - r), abs(y - 64) - (64 - inset - r)
    return math.hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - r  # < 0 inside

# Path: cubic bezier from the seed (bottom left) up and across to the arrow (top right).
P = [(56, 86), (62, 58), (98, 92), (88, 48)]
def bez(t):
    u = 1 - t
    return tuple(u ** 3 * P[0][i] + 3 * u * u * t * P[1][i] + 3 * u * t * t * P[2][i] + t ** 3 * P[3][i] for i in range(2))
CURVE = [bez(i / 120) for i in range(121)]
ARC = [0.0]
for (x1, y1), (x2, y2) in zip(CURVE, CURVE[1:]): ARC.append(ARC[-1] + math.hypot(x2 - x1, y2 - y1))
PATH_HALF, DASH, GAP = 5.5, 12, 7  # a dashed route, so it reads as a trail, not a tail
def dashed(t):
    i = min(119, int(t * 120)); l = ARC[i] + (ARC[i + 1] - ARC[i]) * (t * 120 - i)
    return (l % (DASH + GAP)) < DASH
def path_d(x, y):
    best, bt = 1e9, 0
    for i, ((x1, y1), (x2, y2)) in enumerate(zip(CURVE, CURVE[1:])):
        dx, dy = x2 - x1, y2 - y1
        t = max(0.0, min(1.0, ((x - x1) * dx + (y - y1) * dy) / (dx * dx + dy * dy)))
        d = math.hypot(x - x1 - t * dx, y - y1 - t * dy)
        if d < best: best, bt = d, (i + t) / 120
    return best, bt

# Seed: a tilted ellipse at the start of the path, with a small highlight.
SEED_C, SEED_R, SEED_A = (32, 102), (14, 11), math.radians(-20)
GREEN = (0x5E, 0xE3, 0x8A)
# Leaf: the overlap of two circles (a vesica) sprouting up-right from the top of the seed.
LEAF_A, LEAF_B, LEAF_R = (26, 70), (50, 92), 23
def leaf_in(x, y, grow=0.0):
    return math.hypot(x - LEAF_A[0], y - LEAF_A[1]) < LEAF_R + grow and math.hypot(x - LEAF_B[0], y - LEAF_B[1]) < LEAF_R + grow
def seed_d(x, y, grow=0.0):
    dx, dy = x - SEED_C[0], y - SEED_C[1]
    c, s = math.cos(SEED_A), math.sin(SEED_A)
    u, v = dx * c + dy * s, -dx * s + dy * c
    return math.hypot(u / (SEED_R[0] + grow), v / (SEED_R[1] + grow)) - 1  # < 0 inside

# Arrow: the waypoint chevron (make_arrow.py's shape), pointing along the path's end.
ARROW = [(32, 4), (54, 56), (32, 44), (10, 56)]
tx, ty = P[3][0] - P[2][0], P[3][1] - P[2][1]
ang = math.atan2(tx, -ty)  # 0 = straight up
SC, TIP = 0.74, (88, 20)
def place(px, py):  # arrow box -> icon, rotated about the tip so the tip lands on TIP
    x, y = (px - 32) * SC, (py - 4) * SC
    c, s = math.cos(ang), math.sin(ang)
    return TIP[0] + x * c - y * s, TIP[1] + x * s + y * c
APTS = [place(*p) for p in ARROW]
def in_poly(x, y, pts):
    hit = False
    for (x1, y1), (x2, y2) in zip(pts, pts[1:] + pts[:1]):
        if (y1 > y) != (y2 > y) and x < x1 + (y - y1) * (x2 - x1) / (y2 - y1): hit = not hit
    return hit
def poly_edge(x, y, pts):
    best = 1e9
    for (x1, y1), (x2, y2) in zip(pts, pts[1:] + pts[:1]):
        dx, dy = x2 - x1, y2 - y1
        t = max(0.0, min(1.0, ((x - x1) * dx + (y - y1) * dy) / (dx * dx + dy * dy)))
        best = min(best, math.hypot(x - x1 - t * dx, y - y1 - t * dy))
    return best

def over(dst, src, a):  # src over dst, premultiplied-free: dst = (rgb, alpha)
    (dr, da), sa = dst, a
    oa = sa + da * (1 - sa)
    if oa <= 0: return ((0, 0, 0), 0)
    return (tuple((src[i] * sa + dr[i] * da * (1 - sa)) / oa for i in range(3)), oa)

def sample(x, y):
    px = ((0, 0, 0), 0.0)
    td = tile_d(x, y)
    if td < 0:
        px = over(px, mix((0x17, 0x1D, 0x2C), DARK, y / S), 1.0)
        if td > -3:  # rim
            px = over(px, mix(PURPLE, TEAL, (x + (S - y)) / (2 * S)), 0.9)
    else:
        return px
    pd, pt = path_d(x, y)
    if pd < PATH_HALF + 1.6 and dashed(pt):  # dark outline, then the gradient dash
        px = over(px, DARK, 0.85)
    if pd < PATH_HALF and dashed(pt):
        px = over(px, mix(PURPLE, TEAL, pt), 1.0)
    if leaf_in(x, y, 1.6): px = over(px, DARK, 0.85)
    if leaf_in(x, y): px = over(px, GREEN, 1.0)
    sd = seed_d(x, y, 1.8)
    if sd < 0: px = over(px, DARK, 0.85)
    if seed_d(x, y) < 0:
        hl = seed_d(x + 4, y + 5, -7) < 0  # highlight towards the top left
        px = over(px, mix(PURPLE, (0xB9, 0xA6, 0xFF), 0.55) if hl else PURPLE, 1.0)
    if poly_edge(x, y, APTS) <= 1.6: px = over(px, (0x0B, 0x3B, 0x37), 1.0)
    elif in_poly(x, y, APTS): px = over(px, TEAL, 1.0)
    return px

rgba = []
for py in range(S):
    row = []
    for px_ in range(S):
        acc, aa = [0.0, 0.0, 0.0], 0.0
        for j in range(N):
            for i in range(N):
                (r, g, b), a = sample(px_ + (i + 0.5) / N, py + (j + 0.5) / N)
                acc = [acc[0] + r * a, acc[1] + g * a, acc[2] + b * a]; aa += a
        a = aa / N / N
        row.append(tuple(round(c / aa) if aa else 0 for c in acc) + (round(a * 255),))
    rgba.append(row)

# self-check: corners clear, tile solid, seed purple, arrow teal, path runs between them
def at(x, y): return rgba[y][x]
assert at(0, 0)[3] == 0 and at(S - 1, S - 1)[3] == 0, "corners are transparent"
assert at(64, 64)[3] == 255, "tile is solid"
assert at(*SEED_C)[2] > at(*SEED_C)[1], "seed is purple"
cx, cy = place(32, 24); assert at(round(cx), round(cy))[:3] == TEAL, "arrow is teal"
mx, my = bez(0.02); assert at(round(mx), round(my))[:3] != at(64, 120)[:3], "route is drawn"
lx, ly = (LEAF_A[0] + LEAF_B[0]) // 2, (LEAF_A[1] + LEAF_B[1]) // 2; assert at(lx, ly)[:3] == GREEN, "leaf is green"

OUT.parent.mkdir(parents=True, exist_ok=True)
header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, S, S, 32, 0x28)  # uncompressed, BGRA, top-left origin
OUT.write_bytes(header + bytes(v for row in rgba for (r, g, b, a) in row for v in (b, g, r, a)))
print("wrote", OUT)
if "--preview" in sys.argv:
    dst = pathlib.Path(sys.argv[sys.argv.index("--preview") + 1])
    raw = b"".join(b"\0" + bytes(v for p in row for v in p) for row in rgba)
    chunk = lambda t, x: struct.pack(">I", len(x)) + t + x + struct.pack(">I", zlib.crc32(t + x))
    dst.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", S, S, 8, 6, 0, 0, 0))
                    + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))
    print("preview", dst)
