"""Draws the ground for the fight at the Sihang Warehouse, with the colours and the grading of the approved sample.
Run from the project folder: python3 tools/sihang/paint.py   ->   battles/dachang_1937/sihang/ground.webp
About 6.5 px to the metre. Lanes, bridge and creek follow the 1937 map; the shapes of single houses are made up."""
import math, random, cv2, numpy as np, cairocffi as C

random.seed(524)
K = 1.5
W, H = 1920, 1080
s = C.ImageSurface(C.FORMAT_RGB24, int(W * K), int(H * K))
c = C.Context(s)
c.scale(K, K)
rgb = lambda h: tuple(int(h[i:i + 2], 16) / 255 for i in (1, 3, 5))


def poly(p, col, o=1.0):
    c.move_to(*p[0]); [c.line_to(*q) for q in p[1:]]; c.close_path(); c.set_source_rgba(*rgb(col), o); c.fill()


def rect(x, y, w, h, col, o=1.0): poly([(x, y), (x + w, y), (x + w, y + h), (x, y + h)], col, o)


def line(p, w, col, o=1.0):
    c.move_to(*p[0]); [c.line_to(*q) for q in p[1:]]; c.set_line_width(w); c.set_source_rgba(*rgb(col), o); c.stroke()


rect(0, 0, W, H, '#c8b88c')
for _ in range(1600):
    c.save(); c.translate(random.random() * W, random.random() * H); c.scale(random.uniform(8, 60), random.uniform(4, 22)); c.arc(0, 0, 1, 0, 7); c.restore()
    c.set_source_rgba(*rgb(random.choice(["#c9b986", "#dccfa8", "#b3a47c"])), .3); c.fill()


def street(x, y, w, h):
    rect(x - 4, y - 4, w + 8, h + 8, '#8f8159', .75); rect(x, y, w, h, '#dccfa4')
    for _ in range(int(w * h / 2600)):
        a, b = x + random.random() * w, y + random.random() * h
        rect(a, b, random.uniform(3, 16), random.uniform(1, 3), '#a99a72', .5)


for r in ((0, 372, W, 46), (0, 806, W, 48), (1082, 0, 62, 860), (540, 372, 60, 440), (300, 0, 34, 380), (760, 0, 34, 380), (0, 190, 1090, 26), (1330, 0, 30, 810), (1140, 560, 500, 26)): street(*r)

RO = [('#8b6a55', '#6f5242'), ('#77797a', '#5c5e60'), ('#9a7257', '#7b5843'), ('#6d6f73', '#54565b')]


def house(x, y, w, h):
    l, k = random.choice(RO)
    rect(x + 6, y + 8, w, h, '#4a3f2a', .42); rect(x, y, w, h / 2, l); rect(x, y + h / 2, w, h / 2, k); rect(x, y + h / 2 - 1, w, 2, '#c2ab8e', .6)
    for i in range(1, int(w // 9)): line([(x + i * 9, y), (x + i * 9, y + h)], .8, '#3c332a', .18)


def rubble(x, y, w, h, n):
    for _ in range(n):
        a, b, q = x + random.random() * w, y + random.random() * h, random.uniform(2, 8)
        poly([(a + q * math.cos(t + random.random()), b + q * .7 * math.sin(t + random.random())) for t in (0, 1.6, 3.1, 4.7)], random.choice(['#6f5242', '#8b7a5f', '#4a4036', '#9a8a6a', '#5c5247']), .85)


def ruin(x, y, w, h):
    """Burnt out: black floor, broken walls, beams."""
    rect(x + 5, y + 6, w, h, '#3a3226', .4); rect(x, y, w, h, '#574a3b')
    for _ in range(int(w * h / 260)):
        c.arc(x + random.random() * w, y + random.random() * h, random.uniform(3, 13), 0, 7); c.set_source_rgba(*rgb(random.choice(['#2c2620', '#3a3128', '#6b5a45'])), .35); c.fill()
    for _ in range(int(w / 16)):
        a, b, t = x + random.random() * w, y + random.random() * h, random.random() * 3
        line([(a, b), (a + 24 * math.cos(t), b + 24 * math.sin(t))], 3, '#241e18', .8)
    for a, b, d, e in ((x, y, w, 0), (x, y + h, w, 0), (x, y, 0, h), (x + w, y, 0, h)):
        t = 0.0
        while t < 1:
            q = min(1, t + random.uniform(.06, .3))
            if random.random() < .68: line([(a + d * t, b + e * t), (a + d * q, b + e * q)], 6, '#7d6b57'); line([(a + d * t, b + e * t - 2), (a + d * q, b + e * q - 2)], 2, '#b39f83', .8)
            t = q
    rubble(x - 8, y - 8, w + 16, h + 16, int(w * h / 240))


c.set_line_cap(C.LINE_CAP_BUTT)
for x0, x1 in ((6, 292), (342, 752), (802, 1074)):
    for y0, y1 in ((6, 182), (224, 364)):
        y = y0
        while y + 34 < y1:
            x = x0
            while x + 40 < x1:
                w = min(random.uniform(56, 118), x1 - x)
                (ruin if random.random() < .82 else house)(x, y, w - 9, 36)
                x += w
            y += 47
# east of Tibet Road: the settlement, untouched
for x0, x1 in ((1156, 1322), (1372, 1920)):
    for y0, y1 in ((6, 364), (430, 552), (596, 800)):
        y = y0
        while y + 28 < y1:
            x = x0
            while x + 30 < x1:
                w = min(random.uniform(38, 78), x1 - x); house(x, y, w - 4, 26); x += w
            y += 38
for y in (470, 520, 700, 750):          # sheds west of the bank's warehouse
    for x in (6, 74): (ruin if random.random() < .5 else house)(x, y, 58, 34)
# ---- the creek
rect(0, 854, W, 12, '#7b6f55'); rect(0, 866, W, 150, '#4d7885'); rect(0, 866, W, 14, '#2f4f5a', .5); rect(0, 1010, W, 10, '#7b6f55')
for _ in range(330):
    x, y, w = random.random() * W, random.uniform(884, 1006), random.uniform(16, 70)
    c.move_to(x, y); c.curve_to(x + w / 6, y - 4, x + w / 3, y - 4, x + w / 2, y); c.curve_to(x + w * 2 / 3, y + 4, x + w * 5 / 6, y + 4, x + w, y); c.set_source_rgba(*rgb('#a9c8cb'), random.uniform(.15, .42)); c.set_line_width(1.6); c.stroke()
street(0, 1024, W, 34)
x = 4
while x < W:
    w = random.uniform(46, 90); house(x, 1066, w - 5, 30); x += w
for x in (70, 250, 420, 1250, 1500, 1740):   # sampans by the far bank
    y = random.uniform(980, 996); poly([(x, y), (x + 14, y - 9), (x + 62, y - 9), (x + 78, y), (x + 62, y + 9), (x + 14, y + 9)], '#4b3d2b'); rect(x + 24, y - 7, 28, 14, '#8a7550')
# ---- the bridge
rect(1088, 862, 62, 168, '#20333a', .5); rect(1080, 848, 66, 184, '#8d8672'); rect(1086, 848, 54, 184, '#d8cba2')
for x in (1080, 1141): rect(x, 848, 5, 184, '#5d5747')
for y in range(856, 1030, 16): rect(1079, y, 7, 3, '#b8ae94'); rect(1140, y, 7, 3, '#b8ae94')
# ---- the two warehouses, flat roofs with a parapet, seen a little from the south


def big(x, y, w, h, tall, roof, wall, windows, name):
    poly([(x + w, y + 30), (x + w + 34, y + 62), (x + w + 34, y + h + tall + 14), (x + 20, y + h + tall + 14), (x + 20, y + h + tall)], '#3a3226', .5)
    rect(x, y, w, h, roof)
    for _ in range(int(w * h / 900)):
        c.save(); c.translate(x + random.random() * w, y + random.random() * h); c.scale(random.uniform(6, 34), random.uniform(4, 16)); c.arc(0, 0, 1, 0, 7); c.restore(); c.set_source_rgba(*rgb(random.choice(['#6f6a5c', '#9b9583', '#5d584c'])), .22); c.fill()
    for i in range(1, 7): line([(x + w * i / 7, y), (x + w * i / 7, y + h)], 1.2, '#4b463b', .45)
    for i in range(1, 4): line([(x, y + h * i / 4), (x + w, y + h * i / 4)], 1.2, '#4b463b', .45)
    for a in ((x, y, w, 9), (x, y, 9, h), (x + w - 9, y, 9, h), (x, y + h - 9, w, 9)): rect(*a, '#b5ae9b'); rect(a[0], a[1], a[2], 2, '#d6cfba', .8)
    rect(x + 9, y + 9, w - 18, 7, '#3f3a30', .4); rect(x + 9, y + 9, 7, h - 18, '#3f3a30', .4)
    rect(x, y + h, w, tall, wall); rect(x, y + h, w, 5, '#39342a', .55)
    n = int(w // 34)
    for j in range(windows):
        for i in range(n): rect(x + (i + .5) * w / n - 8, y + h + 10 + j * (tall - 8) / windows, 16, (tall - 8) / windows - 9, '#26221b'); rect(x + (i + .5) * w / n - 9, y + h + 10 + (j + 1) * (tall - 8) / windows - 9, 18, 2, '#c4bca6', .7)


big(130, 446, 380, 264, 66, '#857d6b', '#8d8067', 3, '')
big(620, 432, 420, 270, 92, '#8b8676', '#9a917c', 4, '')
rect(800, 758, 60, 36, '#1c1813'); rect(794, 752, 72, 6, '#c4bca6')
# stair head and water tank on the roof
for x, y, w, h in ((890, 470, 84, 56), (672, 470, 52, 44)):
    rect(x + 8, y + 10, w, h + 16, '#3a3226', .45); rect(x, y, w, h, '#a29b88'); rect(x, y + h, w, 16, '#6f6858'); rect(x, y, w, 3, '#d6cfba', .8)
rubble(520, 430, 96, 380, 330); rubble(600, 418, 470, 14, 60); rubble(110, 420, 420, 26, 70)
# a pillbox at the corner of the settlement, in the hands of the British
c.arc(1186, 392, 24, 0, 7); c.set_source_rgba(*rgb('#3a3226'), .4); c.fill(); c.arc(1180, 386, 24, 0, 7); c.set_source_rgb(*rgb('#a29b88')); c.fill(); c.arc(1180, 386, 13, 0, 7); c.set_source_rgb(*rgb('#6f6858')); c.fill()
s.flush()
im = np.frombuffer(s.get_data(), np.uint8).reshape(int(H * K), s.get_stride() // 4, 4)[:, :int(W * K), :3].astype(np.float32) / 255
h, w = im.shape[:2]
rg = np.random.default_rng(5)
nz = lambda q, k: cv2.resize(rg.standard_normal((h // q + 3, w // q + 3)).astype(np.float32), (w, h), interpolation=cv2.INTER_CUBIC) * k
n = .77 + .05 * (nz(160, .6) + nz(44, .5) + nz(11, .4) + nz(3, .35))
g = im.mean(2, keepdims=True); im = g + (im - g) * .55
e = cv2.GaussianBlur(im.mean(2), (0, 0), 1.6); r = cv2.Sobel(e, cv2.CV_32F, 1, 0) + cv2.Sobel(e, cv2.CV_32F, 0, 1)
im *= n[..., None]; im -= (np.clip(r, -.6, .6) * .05)[..., None]; im *= np.array([.93, .975, 1.], np.float32)
yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
burnt = np.clip(1 - yy / (h * .42), 0, 1) * np.clip((w * .60 - xx) / (w * .08), 0, 1)
im *= (1 - .22 * burnt)[..., None]
cv2.imwrite('battles/dachang_1937/sihang/ground.webp', (im.clip(0, 1) * 255).astype(np.uint8), [cv2.IMWRITE_WEBP_QUALITY, 90])
cv2.imwrite('/tmp/w/sihang.jpg', cv2.resize((im.clip(0, 1) * 255).astype(np.uint8), (1920, 1080), interpolation=cv2.INTER_AREA))
