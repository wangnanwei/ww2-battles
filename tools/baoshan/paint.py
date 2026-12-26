"""Draws the ground for the short level at the county town of Baoshan, in the colours and the grading of the Sihang
Warehouse's picture (tools/sihang/paint.py). Run from the project folder: python3 tools/baoshan/paint.py
-> battles/baoshan_1937/ground.webp (2880 x 1620, for a scene of 1920 x 1080; the right 380 lie under the panel).
A sketch, not a map: the old maps of the repo do not show the town closely enough. What the sources say is kept:
an earth wall, a shallow moat, the Yangtze mouth on the east with the Japanese warships, the street outside the
west gate. Where the gates are and how the streets run inside is made up 【推定】."""
import math, random, cv2, numpy as np, cairocffi as C

random.seed(583)
K = 1.5
W, H = 1920, 1080
s = C.ImageSurface(C.FORMAT_RGB24, int(W * K), int(H * K))
c = C.Context(s)
c.scale(K, K)
rgb = lambda h: tuple(int(h[i:i + 2], 16) / 255 for i in (1, 3, 5))
L, T, R, B = 360, 230, 960, 850          # the wall
GX, GY = (L + R) / 2, (T + B) / 2         # the gates sit in the middle of each side
COAST = [(1010, -10), (1060, 200), (1120, 420), (1160, 700), (1200, 1090)]


def poly(p, col, o=1.0):
    c.move_to(*p[0]); [c.line_to(*q) for q in p[1:]]; c.close_path(); c.set_source_rgba(*rgb(col), o); c.fill()


def rect(x, y, w, h, col, o=1.0): poly([(x, y), (x + w, y), (x + w, y + h), (x, y + h)], col, o)


def line(p, w, col, o=1.0):
    c.move_to(*p[0]); [c.line_to(*q) for q in p[1:]]; c.set_line_width(w); c.set_source_rgba(*rgb(col), o); c.stroke()


def blob(x, y, rx, ry, col, o):
    c.save(); c.translate(x, y); c.scale(rx, ry); c.arc(0, 0, 1, 0, 7); c.restore(); c.set_source_rgba(*rgb(col), o); c.fill()


# ---- the fields: paddies in strips, some still green, some cut
rect(0, 0, W, H, '#b9b088')
for _ in range(900):
    x, y = random.uniform(-40, W), random.uniform(-40, H)
    rect(x, y, random.uniform(50, 160), random.uniform(18, 44), random.choice(['#a1a86c', '#b7ab7c', '#8f9a62', '#c2b68a', '#9aa66a', '#b3a270']), .7)
for _ in range(1400):
    blob(random.random() * W, random.random() * H, random.uniform(8, 50), random.uniform(4, 18), random.choice(['#c9bd90', '#a39e72', '#b0a77b']), .25)
for _ in range(70):                       # field ditches
    x, y = random.uniform(0, W), random.uniform(0, H)
    line([(x, y), (x + random.uniform(-200, 200), y + random.uniform(-30, 30))], 2.2, '#5f7a74', .55)

# ---- the Yangtze mouth on the east, a dyke along the bank
bank = COAST + [(W + 10, 1090), (W + 10, -10)]
poly(bank, '#4d7885')
for i in range(4):
    poly([(x + 14 + i * 16, y) for x, y in COAST] + [(W + 10, 1090), (W + 10, -10)], '#2f4f5a', .12)
line(COAST, 16, '#8a7d5e'); line([(x - 6, y) for x, y in COAST], 5, '#a89a74', .9)
for _ in range(520):
    y = random.uniform(0, H); x0 = 1060 + y * 0.14 + 40
    x, w = random.uniform(x0, W), random.uniform(16, 80)
    c.move_to(x, y); c.curve_to(x + w / 6, y - 4, x + w / 3, y - 4, x + w / 2, y); c.curve_to(x + w * 2 / 3, y + 4, x + w * 5 / 6, y + 4, x + w, y)
    c.set_source_rgba(*rgb('#a9c8cb'), random.uniform(.12, .36)); c.set_line_width(1.6); c.stroke()

# ---- roads: west to Yuepu and Luodian, south to Wusong, along the dyke
for p, w in (([(0, 560), (200, 548), (L - 30, GY)], 30), ([(GX, B + 30), (650, 960), (600, H + 10)], 28), ([(GX, T - 30), (700, 120), (760, -10)], 22),
             ([(R + 30, GY), (1090, 520)], 20)):
    line(p, w + 8, '#8f8159', .7); line(p, w, '#d4c79e')


def house(x, y, w, h, o=1.0):
    """White walls and a dark tiled roof, a ridge line; seen from above a little from the south."""
    rect(x + 5, y + 7, w, h, '#3f3626', .4 * o)
    if random.random() < .82:
        rect(x, y, w, h, '#5d5f63', o); rect(x, y + h / 2, w, h / 2, '#4a4c50', o)
        for i in range(1, int(w // 6)): line([(x + i * 6, y), (x + i * 6, y + h)], .8, '#2e3034', .25 * o)
        rect(x, y + h / 2 - 1, w, 2, '#a9a9a2', .7 * o)
        rect(x - 3, y, 3, h, '#e4ddca', o); rect(x + w, y, 3, h, '#e4ddca', o)
    else:
        rect(x, y, w, h / 2, '#8b6a55', o); rect(x, y + h / 2, w, h / 2, '#6f5242', o); rect(x, y + h / 2 - 1, w, 2, '#c2ab8e', .6 * o)


def village(x, y, n, spread):
    for _ in range(n):
        a, b = x + random.uniform(-spread, spread), y + random.uniform(-spread * .6, spread * .6)
        house(a, b, random.uniform(26, 48), random.uniform(16, 22))
    for _ in range(n // 2):
        blob(x + random.uniform(-spread, spread), y + random.uniform(-spread * .7, spread * .7), random.uniform(10, 18), random.uniform(8, 14), '#55603f', .75)


# the street outside the west gate: houses along the road
for x in range(40, L - 70, 46):
    y = 548 + (x - 40) * (GY - 548) / (L - 110)
    house(x + random.uniform(-4, 4), y - 44 + random.uniform(-3, 3), random.uniform(34, 42), 22)
    house(x + random.uniform(-4, 4), y + 22 + random.uniform(-3, 3), random.uniform(34, 42), 22)
for x, y, n, sp in ((140, 200, 9, 60), (180, 900, 8, 55), (880, 990, 7, 50), (420, 70, 7, 55), (1100, 860, 4, 30)):
    village(x, y, n, sp)

# ---- the moat (shallow) and the earth wall
M = 58
for d, col, o in ((M + 6, '#7b6f55', 1), (M, '#5d8590', 1), (M - 8, '#4d7885', .6)):
    c.rectangle(L - d, T - d, R - L + 2 * d, B - T + 2 * d); c.rectangle(L - 30, T - 30, R - L + 60, B - T + 60); c.set_fill_rule(C.FILL_RULE_EVEN_ODD)
    c.set_source_rgba(*rgb(col), o); c.fill(); c.set_fill_rule(C.FILL_RULE_WINDING)
# inside the walls: the town
rect(L, T, R - L, B - T, '#bdb28a')
for p in ([(L, GY), (R, GY)], [(GX, T), (GX, B)], [(L + 80, T + 150), (R - 80, T + 150)], [(L + 80, B - 150), (R - 80, B - 150)]):
    line(p, 30, '#8f8159', .6); line(p, 24, '#dccfa4')
for x0, x1 in ((L + 34, GX - 22), (GX + 22, R - 34)):
    for y0, y1 in ((T + 40, T + 132), (T + 168, GY - 22), (GY + 22, B - 168), (B - 132, B - 40)):
        y = y0
        while y + 18 < y1:
            x = x0
            x += random.uniform(0, 14)
            while x + 24 < x1:
                w = min(random.uniform(26, 62), x1 - x)
                if random.random() < .86: house(x, y + random.uniform(-3, 3), w - random.uniform(4, 10), random.uniform(17, 22))
                x += w
            y += random.uniform(27, 33)
for _ in range(26):                        # trees in the yards
    blob(random.uniform(L + 40, R - 40), random.uniform(T + 40, B - 40), random.uniform(7, 13), random.uniform(6, 10), '#55603f', .8)
# the wall itself: rammed earth, a walk along the top, crenels on the outer edge
WT = 24
for a, b in (((L - WT / 2, T - WT / 2), (R + WT / 2, T - WT / 2)), ((R + WT / 2, T - WT / 2), (R + WT / 2, B + WT / 2)), ((R + WT / 2, B + WT / 2), (L - WT / 2, B + WT / 2)), ((L - WT / 2, B + WT / 2), (L - WT / 2, T - WT / 2))):
    pass
c.rectangle(L - WT, T - WT, R - L + 2 * WT, B - T + 2 * WT); c.rectangle(L, T, R - L, B - T); c.set_fill_rule(C.FILL_RULE_EVEN_ODD)
c.set_source_rgb(*rgb('#8a7552')); c.fill(); c.set_fill_rule(C.FILL_RULE_WINDING)
rect(L - WT, T - WT, R - L + 2 * WT, 6, '#a89064'); rect(L - WT, T - WT, 6, B - T + 2 * WT, '#a89064')
rect(L - WT, B + WT - 6, R - L + 2 * WT, 6, '#5e4c33'); rect(R + WT - 6, T - WT, 6, B - T + 2 * WT, '#5e4c33')
for i in range(int((R - L) / 16) + 3):          # crenels
    x = L - WT + i * 16
    rect(x, T - WT - 5, 8, 5, '#7a6646'); rect(x, B + WT, 8, 5, '#5e4c33')
for i in range(int((B - T) / 16) + 3):
    y = T - WT + i * 16
    rect(L - WT - 5, y, 5, 8, '#7a6646'); rect(R + WT, y, 5, 8, '#5e4c33')
# the gates: a gap with a gate tower and a little bridge over the moat
for gx, gy, vert in ((GX, T - WT / 2, 0), (GX, B + WT / 2, 0), (L - WT / 2, GY, 1), (R + WT / 2, GY, 1)):
    if vert:
        rect(gx - WT / 2 - M - 12, gy - 16, WT + 2 * M + 24, 32, '#cfc297')
        rect(gx - 22, gy - 36, 44, 72, '#3f3a33', .45); rect(gx - 20, gy - 32, 40, 64, '#6a6a68'); rect(gx - 20, gy - 2, 40, 4, '#a9a9a2')
        rect(gx - 4, gy - 12, 8, 24, '#1f1b16')
    else:
        rect(gx - 16, gy - WT / 2 - M - 12, 32, WT + 2 * M + 24, '#cfc297')
        rect(gx - 36, gy - 22, 72, 44, '#3f3a33', .45); rect(gx - 32, gy - 20, 64, 40, '#6a6a68'); rect(gx - 32, gy - 2, 64, 4, '#a9a9a2')
        rect(gx - 12, gy - 4, 24, 8, '#1f1b16')
# shell holes in the fields and against the east wall
for _ in range(60):
    x, y = random.uniform(0, 1100), random.uniform(0, H)
    if L - 40 < x < R + 40 and T - 40 < y < B + 40: continue
    blob(x, y, 7, 5, '#4a4036', .55); blob(x - 1, y - 1, 4, 3, '#2c2620', .5)
for _ in range(30):
    x, y = random.uniform(R + 30, 1090), random.uniform(T, B)
    blob(x, y, 6, 5, '#4a4036', .55)
s.flush()
im = np.frombuffer(s.get_data(), np.uint8).reshape(int(H * K), s.get_stride() // 4, 4)[:, :int(W * K), :3].astype(np.float32) / 255
h, w = im.shape[:2]
rg = np.random.default_rng(5)
nz = lambda q, k: cv2.resize(rg.standard_normal((h // q + 3, w // q + 3)).astype(np.float32), (w, h), interpolation=cv2.INTER_CUBIC) * k
n = .77 + .05 * (nz(160, .6) + nz(44, .5) + nz(11, .4) + nz(3, .35))
g = im.mean(2, keepdims=True); im = g + (im - g) * .55
e = cv2.GaussianBlur(im.mean(2), (0, 0), 1.6); r = cv2.Sobel(e, cv2.CV_32F, 1, 0) + cv2.Sobel(e, cv2.CV_32F, 0, 1)
im *= n[..., None]; im -= (np.clip(r, -.6, .6) * .05)[..., None]; im *= np.array([.93, .975, 1.], np.float32)
out = (im.clip(0, 1) * 255).astype(np.uint8)
cv2.imwrite('battles/baoshan_1937/ground.webp', out, [cv2.IMWRITE_WEBP_QUALITY, 90])
cv2.imwrite('/tmp/baoshan_ground.jpg', cv2.resize(out, (1920, 1080), interpolation=cv2.INTER_AREA))
