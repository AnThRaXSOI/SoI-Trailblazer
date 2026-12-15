"""Draw the UI glyphs: SoI_Path/Media/ui/<name>.tga, 64x64 white shapes on transparent, tinted in game with
SetVertexColor (gear for options, close, chevrons, search, check, and one per hub page). Signed-distance shapes with
4x4 supersampling, no dependencies. --preview <png> writes them all side by side on a dark strip.
Usage: python -I tools/make_glyphs.py [--preview out.png]"""
import math, pathlib, struct, sys, zlib

S, N = 64, 4
OUT = pathlib.Path(__file__).resolve().parent.parent / "SoI_Path" / "Media" / "ui"

# distance primitives (< 0 inside), in 0..64 canvas units
def circle(cx, cy, r): return lambda x, y: math.hypot(x - cx, y - cy) - r
def capsule(ax, ay, bx, by, r):
    def d(x, y):
        dx, dy = bx - ax, by - ay
        t = max(0.0, min(1.0, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)))
        return math.hypot(x - ax - t * dx, y - ay - t * dy) - r
    return d
def box(cx, cy, hw, hh, r=0.0, ang=0.0):
    c, s = math.cos(ang), math.sin(ang)
    def d(x, y):
        u, v = (x - cx) * c + (y - cy) * s, -(x - cx) * s + (y - cy) * c
        qx, qy = abs(u) - hw + r, abs(v) - hh + r
        return math.hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - r
    return d
def poly(*pts):
    def d(x, y):
        inside, best = False, 1e9
        for (x1, y1), (x2, y2) in zip(pts, pts[1:] + pts[:1]):
            if (y1 > y) != (y2 > y) and x < x1 + (y - y1) * (x2 - x1) / (y2 - y1): inside = not inside
            dx, dy = x2 - x1, y2 - y1
            t = max(0.0, min(1.0, ((x - x1) * dx + (y - y1) * dy) / (dx * dx + dy * dy)))
            best = min(best, math.hypot(x - x1 - t * dx, y - y1 - t * dy))
        return -best if inside else best
    return d
def union(*fs): return lambda x, y: min(f(x, y) for f in fs)
def cut(a, *bs): return lambda x, y: max(a(x, y), *(-b(x, y) for b in bs))
def ring(cx, cy, r, w): return cut(circle(cx, cy, r), circle(cx, cy, r - w))

def gear():
    teeth = [box(32 + 21 * math.cos(a), 32 + 21 * math.sin(a), 6, 5.5, 1.5, a) for a in (i * math.pi / 4 for i in range(8))]
    return cut(union(circle(32, 32, 19), *teeth), circle(32, 32, 8))

GLYPHS = {
    "gear": gear(),
    "close": union(capsule(20, 20, 44, 44, 3.6), capsule(44, 20, 20, 44, 3.6)),
    "chevron": union(capsule(25, 17, 40, 32, 3.8), capsule(40, 32, 25, 47, 3.8)),  # points right
    "chevdown": union(capsule(17, 25, 32, 40, 3.8), capsule(32, 40, 47, 25, 3.8)),
    "search": union(ring(27, 27, 15, 5), capsule(38, 38, 50, 50, 4)),
    "check": union(capsule(16, 33, 27, 44, 4.2), capsule(27, 44, 49, 20, 4.2)),
    # hub pages
    "overview": cut(union(poly((32, 10), (54, 30), (10, 30)), box(32, 40, 16, 14, 2)), box(32, 46, 5, 9, 1.5)),  # house
    "leveling": union(capsule(18, 10, 18, 54, 3), poly((20, 12), (50, 20), (20, 34))),  # flag
    "class": cut(poly((32, 8), (52, 15), (50, 36), (32, 56), (14, 36), (12, 15)),  # shield with an inner outline
                 cut(poly((32, 14), (46, 19), (44, 35), (32, 49), (20, 35), (18, 19)),
                     poly((32, 18), (42, 22), (41, 34), (32, 45), (23, 34), (22, 22)))),
    "dungeons": cut(union(circle(32, 28, 18), box(32, 44, 11, 8, 2)),  # skull
                    circle(25, 27, 5), circle(39, 27, 5), poly((32, 33), (35, 39), (29, 39)),
                    box(28, 50, 1.2, 4), box(36, 50, 1.2, 4)),
    "professions": union(box(26, 22, 13, 7, 2, math.radians(-45)), capsule(30, 26, 50, 50, 3.5)),  # hammer
    "party": union(circle(22, 22, 8), circle(43, 24, 7),
                   cut(circle(22, 52, 16), box(22, 62, 20, 6)), cut(circle(43, 52, 13), box(43, 62, 18, 6))),
    "talents": union(*(capsule(32, 32, 32 + 20 * math.cos(a), 32 + 20 * math.sin(a), 3.4) for a in
                       (math.radians(-90 + 72 * i) for i in range(5))), circle(32, 32, 8)),  # a star burst
    "events": cut(union(box(32, 36, 20, 18, 3), capsule(22, 12, 22, 22, 3), capsule(42, 12, 42, 22, 3)),  # calendar
                  box(32, 40, 15, 11, 1.5), box(32, 25, 15, 2.5)),
    "reputations": union(circle(23, 25, 11), circle(41, 25, 11), poly((13, 30), (51, 30), (32, 52))),  # heart
    "settings": gear(),
    # on/off switch (Hub.lua Toggle): a 2:1 track in the middle half (tex coords y 0.25-0.75), its edge, the knob
    "pill": capsule(16, 32, 48, 32, 15.5),
    "pillring": cut(capsule(16, 32, 48, 32, 15.5), capsule(16, 32, 48, 32, 13.2)),
    "knob": circle(32, 32, 30),
    "info": union(ring(32, 32, 24, 4.5), circle(32, 20, 3.6), capsule(32, 29, 32, 44, 3.4)),  # an "i" in a ring
    "plus": union(capsule(32, 16, 32, 48, 3.8), capsule(16, 32, 48, 32, 3.8)),  # the guide window's new-tab button
    "grip": union(capsule(52, 22, 22, 52, 2.8), capsule(52, 34, 34, 52, 2.8), capsule(52, 46, 46, 52, 2.8)),  # resize corner
}

def render(f):
    out = []
    for py in range(S):
        row = []
        for px in range(S):
            a = 0.0
            for j in range(N):
                for i in range(N):
                    a += 1.0 if f(px + (i + 0.5) / N, py + (j + 0.5) / N) < 0 else 0.0
            row.append(round(a / (N * N) * 255))
        out.append(row)
    return out

alpha = {name: render(f) for name, f in GLYPHS.items()}
for name, rows in alpha.items():  # self-check: something drawn, corners clear
    assert rows[0][0] == 0 and rows[S - 1][S - 1] == 0 and sum(map(sum, rows)) > 255 * 150, name
assert alpha["gear"][32][32] == 0 and alpha["gear"][32][32 - 15] == 255, "gear has a hole and a body"

OUT.mkdir(parents=True, exist_ok=True)
header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, S, S, 32, 0x28)  # uncompressed BGRA, top-left origin
for name, rows in alpha.items():
    (OUT / f"{name}.tga").write_bytes(header + bytes(v for row in rows for a in row for v in (255, 255, 255, a)))
print("wrote", len(alpha), "glyphs to", OUT)

if "--preview" in sys.argv:
    dst = pathlib.Path(sys.argv[sys.argv.index("--preview") + 1])
    names = list(alpha)
    W, H, BG = S * len(names), S, (20, 24, 34)
    raw = b""
    for y in range(H):
        line = b"\0"
        for name in names:
            for x in range(S):
                a = alpha[name][y][x] / 255
                line += bytes(round(BG[k] + (232 - BG[k]) * a) for k in range(3))
        raw += line
    chunk = lambda t, x: struct.pack(">I", len(x)) + t + x + struct.pack(">I", zlib.crc32(t + x))
    dst.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0))
                    + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))
    print("preview", dst, "(" + ", ".join(names) + ")")
