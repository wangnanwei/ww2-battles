"""Paints the land south of the Suzhou Creek for the map of the theatre, down to Hangzhou Bay, and joins it to the northern
part that paint.py made; also the west up to Kunshan, which was only a sketch there. Rivers, lakes, roads, railways and the coast come from tools/map_hangzhouwan/out/geo.json (US Army
sheets), the coast east of them from the modern outline; villages are scattered, only for the look. 1 px = 5 m, left upper
corner (47, 124.5) km. The northern part is read from the tiles as they were in commit 2dcc8f9 (put them back first). Run from the project folder: python3 tools/map_theatre/paint_south.py"""
import glob, json, math, os, random, sys
import cv2, numpy as np, cairocffi as C

sys.path.insert(0, 'tools/hangzhouwan')
from region import S as FIT
random.seed(1937); rg = np.random.default_rng(7)
WEST, NW, SEAM, OLD = 2800, 9400, 6700, 2300     # width added in the west, size of the northern part, how much of it was a sketch
W, TOP, END, F = WEST + NW, 0, 19400, 200     # F: the parts run into each other over this many pixels
H = END - TOP
G = json.load(open('tools/map_hangzhouwan/out/geo.json')); REG = json.load(open('battles/luodian_1937/region.json'))
D = FIT[0] ** 2 + FIT[1] ** 2
lu = lambda q: [((x + 11696) / 3.2 + WEST, (y + 2036) / 3.2 - TOP) for x, y in q]            # Luodian map -> this picture


def hz(q):                      # base sheet -> fourth battle -> third -> second -> picture
    out = []
    for x, y in q:
        u, v = (x - 98) * 4 - FIT[2], (y - 92) * 4 - FIT[3]
        out.append(((FIT[0] * u + FIT[1] * v) / D + 2781, (FIT[0] * v - FIT[1] * u) / D + 9804))
    return lu(out)


def smooth(q, e=1.2):
    return [tuple(map(float, p)) for p in cv2.approxPolyDP(np.array(q, np.float32).reshape(-1, 1, 2), e, False).reshape(-1, 2)]


def mask(polys=(), lines=(), w=1):
    m = np.zeros((H, W), np.uint8)
    for p in polys: cv2.fillPoly(m, [np.round(np.array(p)).astype(np.int32)], 1)
    for l in lines: cv2.polylines(m, [np.round(np.array(l)).astype(np.int32)], False, 1, w)
    return m


big = [smooth(hz(G['wide'][n]['line'])) for n in ('黄浦江', '泖湖', '吴淞江', '青阳港')]
mid = [smooth(hz(G['wide'][n]['line'])) for n in ('圆泄泾', '大泖港', '吴淞江上游') if n in G['wide']]
road = [smooth(hz(q)) for q in G['motor'].values()]; lanes = [smooth(hz(q)) for q in G['path'].values()]; kmp = lambda q: [((x - 47) * 200, (124.5 - y) * 200) for x, y in q]; road.append(kmp([(74.0, 113.5), (72, 115.0), (68, 116.6), (64.4, 117.8)])); rail = [smooth(hz(q)) for q in G['rail'].values()]
def meet(q, dy):                # the last kilometres are bent a little, so that they meet the lines of the older sheets
    return [(x, y + dy * min(1, max(0, (x - 3700) / 1500))) if x < 5400 else (x, y) for x, y in q]


big[2] = meet(big[2], 190); rail[0] = meet(rail[0], 120)
creeks = [(smooth(hz(q)), w) for q, w in G['creek'] if len(q) > 3]
# the coast: the sheet where there is one, the modern outline further east
bay = hz(G['bay']); edge = max(p[0] for p in hz([[2055, 2600], [2055, 2700]]))
jx, jy = max(bay, key=lambda p: p[0])                      # the modern outline is moved a little to meet the sheet


def shore(p): return [(x, y - 170 * max(0, 1 - max(0, x - jx) / 2600) if y > 14000 else y) for x, y in lu(p)]


sea = 1 - mask([shore(p) for p in REG['land']])
sheet = mask([hz([[98, 92], [2058, 92], [2058, 3164], [98, 3164]])]); sea[sheet > 0] = 0; sea |= mask([bay]) & sheet
at_ = lambda q: [(x + WEST, y - TOP) for x, y in q]
sea |= mask([hz(p) for p in G['lakes'] if min(q[0] for q in hz(p)) < 6000 + WEST])
HP = at_([(8150, 6480), (8130, 6600), (8080, 6900), (7850, 7280), (7450, 7640), (7270, 8000), (7180, 8400), (7090, 8800), (7030, 9200), (7070, 9700), (7140, 10300), (7170, 10800), (7110, 11200), (6900, 11500), (6500, 11620), (6230, 11790)])
sea |= mask([], [cv2.approxPolyDP(np.array(HP, np.float32).reshape(-1, 1, 2), .1, False).reshape(-1, 2)], 88)              # the Huangpu between Shanghai and Minhang, from both sources
sea = cv2.morphologyEx(sea, cv2.MORPH_CLOSE, np.ones((9, 9), np.uint8))
print('masks', flush=True)
road = [q for q in ([p for p in q if not (0 <= p[1] < H and 0 <= p[0] < W and sea[int(p[1]), int(p[0])])] for q in road) if len(q) > 2]
rgb = lambda h: tuple(int(h[i:i + 2], 16) / 255 for i in (1, 3, 5))


def canvas(im=None):
    s = C.ImageSurface(C.FORMAT_RGB24, W, H) if im is None else C.ImageSurface.create_for_data(bytearray(np.dstack([im, np.full((H, W), 255, np.uint8)]).tobytes()), C.FORMAT_RGB24, W, H, W * 4)
    c = C.Context(s); c.set_line_cap(C.LINE_CAP_ROUND); c.set_line_join(C.LINE_JOIN_ROUND); return s, c


def back(s): s.flush(); return np.frombuffer(s.get_data(), np.uint8).reshape(H, s.get_stride() // 4, 4)[:, :W, :3].copy()


def stroke(c, q, w, col, o=1.0, dash=None):
    c.move_to(*q[0]); p = [q[0]] + list(q) + [q[-1]]
    for i in range(1, len(p) - 2):
        a, b, d, e = p[i - 1], p[i], p[i + 1], p[i + 2]; t = 6.5; c.curve_to(b[0] + (d[0] - a[0]) / t, b[1] + (d[1] - a[1]) / t, d[0] - (e[0] - b[0]) / t, d[1] - (e[1] - b[1]) / t, *d)
    c.set_source_rgba(*rgb(col), o); c.set_line_width(w); c.set_dash(dash or []); c.stroke(); c.set_dash([])


s, c = canvas(); c.set_source_rgb(*rgb('#d3c498')); c.paint()
for _ in range(33000):
    c.save(); c.translate(random.random() * W, random.random() * H); c.scale(random.uniform(8, 60), random.uniform(5, 24)); c.arc(0, 0, 1, 0, 7); c.restore(); c.set_source_rgba(*rgb(random.choice(["#c9b986", "#dccfa8", "#cdbf90"])), .35); c.fill()
COL = ['#b3ac78', '#c3b988', '#a5a670', '#cbbd8c', '#adaa74', '#bfae7c', '#9da46c', '#a8ad76', '#8f9a66']
for _ in range(540000):
    x, y = random.random() * W, random.random() * H; w, h = random.uniform(16, 52), random.uniform(9, 24)
    c.save(); c.translate(x, y); c.rotate(-.35 + .5 * math.sin(x / 900) + .4 * math.cos((y + TOP) / 800)); c.rectangle(-w / 2, -h / 2, w, h); c.restore(); c.set_source_rgba(*rgb(random.choice(COL)), .45); c.fill()
for q, w in creeks: stroke(c, q, 3.6, '#857a55', .35)
for q, w in creeks: stroke(c, q, 1.7, '#5c838b', .9)
for q in lanes: stroke(c, q, 5, '#8f8159', .55)
for q in lanes: stroke(c, q, 2.6, '#ddd1a8', .95)
for q in mid: stroke(c, q, 13, '#7b6f4c', .7)
for q in mid: stroke(c, q, 7.5, '#4f7884')
for q in big: stroke(c, q, 40, '#7b6f55', .95)
for q in big: stroke(c, q, 34, '#b8aa84', .95)
for q in big: stroke(c, q, 27, '#4d7885')
im = back(s); del s, c
rim = cv2.dilate(sea, np.ones((9, 9), np.uint8)) & (1 - sea); im[rim > 0] = (0x55, 0x6f, 0x7b)
d = np.clip(cv2.distanceTransform(sea, cv2.DIST_L2, 3) / 60, 0, 1); m = sea > 0
im[m] = (np.array([0x85, 0x78, 0x4d], np.float32) * (1.08 - .2 * d[m])[:, None]).astype(np.uint8); del d, m
s, c = canvas(im)
for _ in range(36000):
    x, y = random.random() * W, random.random() * H; w = random.uniform(10, 46)
    if sea[int(y), int(x)] and sea[int(y), min(W - 1, int(x + w))]: c.move_to(x, y); c.curve_to(x + w / 6, y - 2.6, x + w / 3, y - 2.6, x + w / 2, y); c.curve_to(x + w * 2 / 3, y + 2.6, x + w * 5 / 6, y + 2.6, x + w, y); c.set_source_rgba(*rgb('#a9c8cb'), random.uniform(.12, .34)); c.set_line_width(1.2); c.stroke()
for q in road: stroke(c, q, 11, '#7d6f4a', .85)
for q in road: stroke(c, q, 7, '#eee4c4')
for q in rail: stroke(c, q, 9, '#968a68', .9)
for q in rail: stroke(c, q, 6, '#1f1c18')
c.set_line_cap(C.LINE_CAP_BUTT)
for q in rail: stroke(c, q, 3.2, '#d8cda9', 1, [16, 16])
im = back(s); del s, c
print('ground', flush=True)
# ---- roofs
city = mask([at_([(6300, 6500), (8110, 6500), (8060, 6900), (7820, 7260), (7560, 7500), (7300, 7440), (7040, 7600), (6720, 7650), (6420, 7050)])]); far = cv2.erode(city, np.ones((241, 241), np.uint8))
city &= far | (rg.random((H // 40 + 1, W // 40 + 1)).repeat(40, 0).repeat(40, 1)[:H, :W] < .72).astype(np.uint8)
gx, gy = np.meshgrid(np.arange(W, dtype=np.float32), np.arange(H, dtype=np.float32)); st = (np.mod(gx * .95 + gy * .31, 52) < 3) | (np.mod(gy * .95 - gx * .31, 38) < 3); city[st] = 0; del st
vil = np.zeros((H, W), np.uint8)
TOWNS = [(0, 99999, 160, 230), (4408, 6832, 420, 620), (2456, 4368, 110, 190), (5608, 11792, 130, 200), (256, 144, 170, 260)] + [((np.mean([q[0] for q in p]) - 98) * 4, (np.mean([q[1] for q in p]) - 92) * 4, 60, 130) for p in G['town'].values()]
for x, y, n, w in TOWNS:          # the first are Songjiang, Qingpu, Jinshanwei and Kunshan
    p = hz([[x / 4 + 98, y / 4 + 92]])[0] if y < 99999 else kmp([(64.35, 117.8)])[0]
    for _ in range(n): t, r = random.random() * 6.3, math.sqrt(random.random()); u, v = p[0] + r * w * .55 * math.cos(t), p[1] + r * w * .2 * math.sin(t); cv2.rectangle(vil, (int(u) - random.randint(5, 13), int(v) - 3), (int(u) + random.randint(5, 13), int(v) + 3), 1, -1)
for _ in range(29000):
    x, y = random.randrange(20, W - 20), random.randrange(12, H - 12); cv2.ellipse(vil, (x, y), (random.randint(4, 15), random.randint(3, 6)), random.uniform(-50, 10), 0, 360, 1, -1)
bad = cv2.dilate(mask([], road + rail, 9) | sea | mask([], big, 40) | mask([], mid, 9), np.ones((3, 3), np.uint8))
RO = np.array([(0x55, 0x6a, 0x8b), (0x7a, 0x79, 0x77), (0x57, 0x72, 0x9a), (0x73, 0x6f, 0x6d), (0x5a, 0x80, 0x93)], np.uint8)
T = 1500; roof = np.zeros((T, W, 3), np.uint8); on = np.zeros((T, W), np.uint8); y = 0        # one sheet of roofs, repeated downwards
while y < T:
    x = random.randint(-8, 0)
    while x < W:
        w = random.randint(6, 13); k = RO[random.randrange(5)]; roof[y:y + 3, max(0, x):x + w - 1] = k; roof[y + 3:y + 5, max(0, x):x + w - 1] = k * .8; on[y:y + 5, max(0, x):x + w - 1] = 1; x += w
    y += 6
ang = cv2.resize(rg.standard_normal((25, 14)).astype(np.float32), (W, H), interpolation=cv2.INTER_CUBIC) * 26
my = np.mod(gy + ang + gx * .08 % 6, T - 2); mx = np.clip(gx - (gy % 2000) * .06, 0, W - 1); del ang, gx, gy
roof = cv2.remap(roof, mx, my, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT); on = cv2.remap(on * 255, mx, my, cv2.INTER_LINEAR); del mx, my
V = (vil | city) & (1 - bad); town = cv2.GaussianBlur((cv2.dilate(city, np.ones((9, 9), np.uint8)) & (1 - sea)) * 128, (0, 0), 2)
for a in range(0, H, 1000):
    b = slice(a, min(H, a + 1000)); f = im[b].astype(np.float32); g = town[b][..., None] / 255.0; f = f * (1 - g) + np.array([0x90, 0xbe, 0xcf]) * g
    k = V[b] * (on[b] / 255.0); sh = np.roll(k, (2, 2), (0, 1))[..., None] * .42; f = f * (1 - sh) + np.array([0x2a, 0x3f, 0x4a]) * sh; im[b] = (f * (1 - k[..., None]) + roof[b] * k[..., None]).astype(np.uint8)
del roof, on, town
for _ in range(218000):
    x, y = random.randrange(W), random.randrange(H)
    if bad[y, x] or city[y, x]: continue
    if not vil[max(0, y - 14):y + 14, max(0, x - 14):x + 14].any() and random.random() < .85: continue
    r = random.randint(2, 3); cv2.circle(im, (x + 1, y + 1), r, (0x2a, 0x3f, 0x4a), -1); cv2.circle(im, (x, y), r, (0x50, 0x81, 0x6f), -1); im[y - 1:y + 1, x - 1:x + 1] = (0x68, 0x9e, 0x8d)
print('roofs', flush=True)
# ---- grading, in bands
n = np.zeros((H, W), np.float32)
for q, k in ((300, .7), (110, .5), (30, .35), (4, .3)): n += cv2.resize(rg.standard_normal((H // q + 3, W // q + 3)).astype(np.float32), (W, H), interpolation=cv2.INTER_CUBIC) * k
out = im.copy()
for a in range(0, H, 1000):
    lo, hi = max(0, a - 8), min(H, a + 1008); f = im[lo:hi].astype(np.float32) / 255; g = f.mean(2, keepdims=True); f = g + (f - g) * .58; e = cv2.GaussianBlur(f.mean(2), (0, 0), 1.2)
    r = cv2.Sobel(e, cv2.CV_32F, 1, 0) + cv2.Sobel(e, cv2.CV_32F, 0, 1); f *= (.79 + .05 * n[lo:hi])[..., None]; f -= (np.clip(r, -.6, .6) * .05)[..., None]; f *= np.array([.93, .975, 1.], np.float32)
    out[a:min(H, a + 1000)] = (f.clip(0, 1) * 255).astype(np.uint8)[a - lo:a - lo + 1000]
# ---- the northern part, from its own tiles; north.png is kept so that this can be run again
N = '/tmp/t/north.png'
if not os.path.exists(N):
    north = np.zeros((SEAM, NW, 3), np.uint8)
    for p in glob.glob('battles/theatre/a_*.webp'):
        i, j = map(int, p[:-5].split('_')[-2:]); t = cv2.imread(p)[:1024, :1024]; north[j * 1024:j * 1024 + 1024, i * 1024:i * 1024 + 1024] = t[:max(0, SEAM - j * 1024), :max(0, NW - i * 1024)]
    cv2.imwrite(N, north)
north = cv2.imread(N); full = out
k = np.minimum(np.linspace(SEAM / F, 0, SEAM, dtype=np.float32)[:, None], np.linspace(-OLD / F, (NW - OLD) / F, NW, dtype=np.float32)[None]).clip(0, 1)[..., None]
full[:SEAM, WEST:] = (north * k + full[:SEAM, WEST:] * (1 - k)).astype(np.uint8)
cv2.imwrite('/tmp/t/s.jpg', cv2.resize(full, None, fx=.1, fy=.1, interpolation=cv2.INTER_AREA)); cv2.imwrite('/tmp/t/seam.jpg', cv2.resize(full[5900:7900], None, fx=.2, fy=.2, interpolation=cv2.INTER_AREA))
if '--write' in sys.argv:
    for tag, k in (('a', full), ('b', cv2.resize(full, (W // 2, END // 2), interpolation=cv2.INTER_AREA))):
        for j in range(math.ceil(k.shape[0] / 1024)):
            for i in range(math.ceil(k.shape[1] / 1024)): cv2.imwrite(f'battles/theatre/{tag}_{i}_{j}.webp', k[j * 1024:j * 1024 + 1032, i * 1024:i * 1024 + 1032], [cv2.IMWRITE_WEBP_QUALITY, 80])
