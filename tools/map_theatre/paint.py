"""Paints the whole theatre in the style of the battle maps, from the traced lines of the second and third battle, the masks of
sheets.py and points read off the sheets by hand. 1 px = 5 m, upper left corner (61, 124.5) km. Output: battles/theatre/*.webp"""
import json, math, random, sys, os, cv2, numpy as np, cairocffi as C
random.seed(1937); rg = np.random.default_rng(5)
P = 200; X0, Y0 = 61.0, 124.5; W, H = 47 * P, int(33.5 * P)
px = lambda q: [((x - X0) * P, (Y0 - y) * P) for x, y in q]
A = json.load(open('/tmp/w_map2/out/geo.json')); B = json.load(open('/tmp/w_d/out/geo.json')); G = json.load(open('/tmp/w/geo.json')); R = json.load(open('/home/claude/proj/battles/luodian_1937/region.json'))
ka = lambda q: px([(79 + x / 500, 121.5 - y / 500) for x, y in q]); kb = lambda q: px([(83.5 + x / 500, 106.5 - y / 500) for x, y in q])
kr = lambda q: px([(79.275 + x / 640, 121.319 - y / 640) for x, y in q])
# the 1937 map on the same grid, by four points that both show
F = np.float64([[1680, 430, 100.424, 100.22], [3163, 628, 104.32, 99.70], [3840, 915, 106.2, 99.15], [770, 2640, 98.7, 94.5]])
M37 = np.linalg.lstsq(np.c_[F[:, :2], np.ones(4)], F[:, 2:], rcond=None)[0]
kg = lambda q: px([tuple(np.array([x, y, 1]) @ M37) for x, y in q])
print('1937 -> km', M37, np.c_[F[:, :2], np.ones(4)] @ M37 - F[:, 2:])
if len(sys.argv) > 1: sys.exit()
line = lambda v: v['line'] if isinstance(v, dict) else v


def mask(polys=(), lines=(), w=1):
    m = np.zeros((H, W), np.uint8)
    for p in polys: cv2.fillPoly(m, [np.round(np.array(p)).astype(np.int32)], 1)
    for l in lines: cv2.polylines(m, [np.round(np.array(l)).astype(np.int32)], False, 1, w)
    return m


# ---- the great waters
WEST = [(95.0, 116.75), (96.3, 116.0), (97.6, 114.95), (98.9, 113.85), (100.28, 112.5), (100.7, 111.9), (101.02, 111.6), (101.34, 111.25), (101.5, 110.93), (101.73, 110.6), (101.74, 110.22), (102.1, 110.08), (102.2, 109.96), (101.87, 109.69), (101.71, 109.69), (101.62, 109.55), (101.27, 109.06), (101.1, 108.63), (101.0, 108.34), (100.92, 107.92), (100.7, 107.76), (100.84, 107.69), (100.87, 107.12), (100.93, 107.1), (101.12, 106.54), (101.44, 105.97), (101.73, 105.68), (102.19, 105.29), (102.97, 104.92), (103.5, 104.58), (103.89, 104.37), (104.53, 104.1), (104.9, 103.93), (105.43, 103.64), (106.0, 103.3), (106.45, 102.6), (106.6, 101.5), (106.6, 100.0), (106.45, 99.0)]
EAST = [(107.3, 99.0), (107.4, 100.4), (107.4, 101.8), (107.2, 102.9), (106.8, 103.6), (106.5, 103.86), (106.0, 104.28), (105.43, 104.53), (104.83, 104.92), (104.05, 105.24), (103.78, 105.37), (103.15, 105.74), (102.65, 106.0), (102.24, 106.29), (102.15, 106.38), (101.87, 106.66), (101.69, 107.0), (101.62, 107.21), (101.58, 107.49), (101.67, 107.72), (101.73, 107.88), (101.9, 108.13), (102.15, 108.45), (102.44, 108.61), (102.61, 108.67), (102.72, 108.86), (102.97, 108.95), (103.29, 108.98), (103.68, 108.93), (104.0, 109.01), (104.53, 108.99), (105.14, 109.07), (105.7, 109.03), (106.05, 108.89), (106.49, 108.68), (107.2, 108.3), (108.2, 107.9)]
land = mask([kr(p) for p in R['land']])
sea = (1 - land); near = np.zeros_like(sea); a = int((95 - X0) * P); b = int((Y0 - 112.5) * P); near[int((Y0 - 121.4) * P):, int((72 - X0) * P):] = 1
sea[near > 0] = 0                                                          # inside the sheets the old bank counts, not the modern one
sea |= mask([ka(A['river'][0])] + [px(WEST + EAST + [(108.2, 121.5), (95.0, 121.5)])])
islands = sorted(R['land'], key=len)[:-1]; m = mask([kr(p) for p in R['land'] if not any(q[0] < -20000 for q in p)]); m[:, :a] = 0; m[b:, :] = 0; sea[(m > 0) & (cv2.dilate(mask([], [px(WEST[:5])], 3), np.ones((301, 301), np.uint8)) == 0)] = 0
r37 = mask([kg(G['river'][0])]); r37[:int((Y0 - 99.3) * P)] = 0; r37 &= 1 - mask([kg(G['island'])]); sea |= r37
sea |= mask([px([(100.95, 91.85), (101.75, 91.55), (102.0, 90.8), (101.1, 90.8)])]); j = (slice(int((Y0 - 100.0) * P), int((Y0 - 97.5) * P)), slice(int((106 - X0) * P), W)); sea[j] = cv2.morphologyEx(sea[j], cv2.MORPH_CLOSE, np.ones((71, 71), np.uint8))
sea = cv2.morphologyEx(sea, cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8))
WZB = [(97.26, 106.14), (97.52, 106.34), (97.88, 106.41), (98.2, 106.5), (98.49, 106.6), (98.73, 106.82), (99.0, 106.98), (99.3, 107.1), (99.8, 107.33), (100.22, 107.47), (100.5, 107.63), (100.7, 107.74), (100.95, 107.78)]
SZH_W = [(61, 95.6), (64, 96.3), (67, 95.5), (70, 95.4), (72, 95.62), (72.7, 95.35), (73.0, 95.5), (73.6, 95.7), (74.6, 95.85), (75.2, 95.9), (75.9, 95.85), (76.5, 95.55), (77.4, 95.5), (78.2, 95.42), (78.6, 95.1), (79.1, 94.85), (79.6, 94.65), (80.3, 94.72), (80.6, 94.95), (80.9, 95.2), (81.3, 94.6), (82.0, 94.0), (82.8, 92.6), (83.52, 91.92)]
big = [kb(line(B['wide'][n])) for n in ('蕰藻浜东段', '苏州河西段', '苏州河东段')] + [px(WZB), px(SZH_W)]
big.append(px([(99.98, 93.42), (100.5, 93.45), (101.0, 93.3)]))
wide = [ka(line(v)) for v in A['wide_named'].values()] + [kb(line(v)) for n, v in B['wide'].items() if n not in ('蕰藻浜东段', '苏州河西段', '苏州河东段')]
wide += [px(q) for q in ([(72, 107.3), (72.9, 107.45), (74.5, 107.0), (75.4, 107.35), (76.0, 108.2), (76.6, 108.9), (77.3, 109.4), (78.2, 110.1), (79.2, 110.62)], [(78.1, 107.9), (79.5, 105.8), (80.05, 104.9), (80.72, 103.5), (81.3, 101.8), (81.9, 100.7), (82.5, 99.3), (83.3, 97.95)])]
creeks = [(ka(q), w) for q, w in A['creek']] + [(kb(q), w) for q, w in B['creek']]
# ---- roads and railways
road = [ka(A['named']['沪太公路']), px([(88.17, 108.01), (88.7, 107.2), (89.0, 106.7), (89.3, 106.17)]), ka(A['named']['罗嘉公路']), px([(79.0, 110.74), (78.4, 110.4), (77.9, 110.0)]), ka(A['named']['杨行公路'])] + [kb(line(v)) for v in B['motor'].values()]
road += [px(q) for q in ([(88.95, 106.75), (90.2, 107.05), (91.6, 107.0), (92.7, 107.35), (93.6, 107.75), (94.52, 108.03)],
                       [(95.0, 108.19), (95.6, 108.45), (96.0, 108.7), (96.55, 109.0), (97.1, 109.45), (97.6, 109.87), (98.0, 110.0), (98.45, 110.25), (98.95, 110.6), (99.6, 110.85), (100.3, 111.15), (101.15, 111.35)],
                       [(100.1, 111.85), (100.25, 111.4), (100.45, 110.9), (100.7, 110.55), (100.95, 110.3), (101.1, 109.95), (101.05, 109.2), (100.85, 108.5)], [(98.95, 110.6), (99.3, 109.95), (99.55, 109.4), (99.9, 108.6), (100.3, 108.5), (100.6, 108.1)],
                       [(101.0, 106.0), (101.27, 105.9), (101.73, 105.55), (102.19, 105.2), (102.97, 104.82), (103.5, 104.45), (103.9, 104.25), (104.3, 103.98), (104.65, 103.6), (105.05, 103.1), (105.2, 102.7), (105.1, 101.9), (105.25, 101.1), (105.15, 100.0), (105.45, 99.2), (105.9, 98.7), (106.2, 98.2), (106.3, 97.6)],
                       [(99.98, 99.26), (101.2, 99.62), (102.3, 99.9), (103.6, 100.35), (104.6, 100.6), (105.15, 100.62)], [(77.65, 108.6), (78.1, 107.9), (79.15, 106.05), (79.95, 104.9), (80.64, 103.5), (81.17, 101.86), (81.57, 100.86), (81.96, 100.0), (82.38, 99.44), (82.6, 98.9)],
                       [(82.6, 98.9), (83.2, 98.4), (83.5, 97.95)], [(77.0, 109.4), (75.5, 110.6), (74.2, 112.2), (74.0, 113.5), (72, 115.0), (68, 116.6), (64.4, 117.8)], [(100.6, 101.9), (101.8, 101.1), (102.3, 99.9), (101.6, 98.4), (100.8, 97.2), (100.0, 95.9)],
                       [(82.32, 121.5), (81.6, 122.6), (80.6, 123.6), (79.9, 124.2)])]
lanes = [ka(q) for q in A['minor_named'].values()] + [kb(line(v)) for v in B['solid'].values()] + [px([(74.7, 102.45), (75.0, 101.4), (75.6, 101.3), (76.0, 101.0)]), px([(73.0, 105.6), (74.3, 103.2), (74.7, 102.45)]), px([(74.2, 96.2), (75.0, 96.8), (76.2, 96.9), (77.4, 97.75), (78.6, 97.75), (80.2, 97.9), (81.3, 98.4), (82.6, 98.9)])]
rail = [kb(line(v)) for v in B['rail'].values()] + [px([(61, 103.1), (66, 101.95), (72, 100.5), (83.5, 97.64)]),
        px([(99.99, 103.22), (100.25, 103.64), (100.68, 104.23), (101.12, 105.15), (101.02, 105.72), (100.88, 106.25), (100.77, 106.85), (100.6, 107.1), (100.4, 107.42), (100.33, 107.85), (100.36, 108.0), (100.67, 108.2), (100.8, 108.4), (101.3, 109.36), (101.5, 109.83)])]
# ---- villages and towns
Z = np.load('/tmp/w_t/m.npz'); s = P / 312.5; wh = (int(Z['hou'].shape[1] * s), int(Z['hou'].shape[0] * s)); ox, oy = int((72 - X0) * P), int((Y0 - 121.5) * P)


def raster(a):
    o = np.zeros((H, W), np.float32); q = cv2.resize(a.astype(np.float32), wh, interpolation=cv2.INTER_AREA); h = min(H - oy, q.shape[0]); w = min(W - ox, q.shape[1]); o[oy:oy + h, ox:ox + w] = q[:h, :w]; return o


traced = np.zeros((H, W), np.uint8); traced[int((Y0 - 121.5) * P):int((Y0 - 108) * P), int((79 - X0) * P):a] = 1; traced[int((Y0 - 106.5) * P):int((Y0 - 89.5) * P), int((83.5 - X0) * P):int((100 - X0) * P)] = 1
roads = mask([], road, 9) | mask([], rail, 9)
hou = Z['hou'].copy(); k, l, st, _ = cv2.connectedComponentsWithStats(hou); keep = (st[:, 4] >= 5) & (st[:, 4] < 4000); keep[0] = False; hou = keep[l].astype(np.uint8)
v = (cv2.dilate((raster(hou) > .22).astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5)))) * (1 - traced)
vil = mask([ka(q) for q in A['village'] + A['dense'] + list(A['town'].values())] + [kb(q) for q in B['village'] + B['block'] + B['tb']])
vil = cv2.dilate(vil, np.ones((3, 3), np.uint8)) & traced | v
ink = raster(cv2.boxFilter(Z['ink'].astype(np.float32), -1, (41, 41))); city = ((ink > .30) & (traced == 0)).astype(np.uint8)
south = np.zeros_like(city); south[int((Y0 - 99.8) * P):, int((98.0 - X0) * P):] = 1
UR = [[(97.9, 95.6), (98.8, 96.4), (100.3, 96.5), (102.0, 95.9), (103.6, 96.2), (104.9, 95.9), (105.7, 96.9), (106.3, 97.3), (106.2, 96.6), (105.2, 95.3), (104.0, 94.6), (102.3, 93.8), (101.0, 93.1), (99.9, 92.9), (98.0, 92.9)], [(95.2, 93.6), (97.0, 93.0), (100.4, 92.9), (100.9, 91.8), (101.2, 90.9), (95.3, 90.9)]]
city |= (mask([kg(q) for q in G['block']]) | mask([px(q) for q in UR]) & (rg.random((H // 24 + 1, W // 24 + 1)).repeat(24, 0).repeat(24, 1)[:H, :W] < .93)) & south
street = mask([], [kg(q) for q, _ in G['street']] + [kg(q) for q, _ in G['main']], 2) & south
TOWN = [(77.27, 109.2, .42), (74.05, 113.6, .34), (74.1, 96.2, .3), (100.0, 112.05, .42), (100.55, 107.95, .28), (64.35, 117.8, .55), (69.3, 101.1, .3), (79.7, 124.0, .25)]
for x, y, r in TOWN:
    for _ in range(int(90 * r / .3)):
        t, d = random.random() * 6.3, r * math.sqrt(random.random()); u, w_ = px([(x + d * math.cos(t), y + d * .8 * math.sin(t))])[0]; cv2.rectangle(vil, (int(u) - random.randint(5, 13), int(w_) - 3), (int(u) + random.randint(5, 13), int(w_) + 3), 1, -1)
far = np.ones((H, W), np.uint8); far[oy:, ox:int((106.5 - X0) * P)] = 0; far[int((Y0 - 94.5) * P):, :int((83.5 - X0) * P)] = 1; far[int((Y0 - 94.5) * P):, int((95 - X0) * P):] = 1
for _ in range(5200):          # beyond the sheets: villages as they usually lie, only for the look
    x, y = random.randrange(20, W - 20), random.randrange(12, H - 12)
    if far[y, x] and not city[y, x]: cv2.ellipse(vil, (x, y), (random.randint(4, 15), random.randint(3, 6)), random.uniform(-50, 10), 0, 360, 1, -1)
blue = raster(cv2.dilate(Z['wat'], np.ones((2, 2), np.uint8))); blue[traced > 0] = 0
# ---- painting
S = C.ImageSurface(C.FORMAT_RGB24, W, H); c = C.Context(S); rgb = lambda h: tuple(int(h[i:i + 2], 16) / 255 for i in (1, 3, 5))


def path(q, smooth=True):
    c.move_to(*q[0])
    if smooth and len(q) > 2:
        p = [q[0]] + list(q) + [q[-1]]
        for i in range(1, len(p) - 2):
            a_, b_, d, e = p[i - 1], p[i], p[i + 1], p[i + 2]; t = 6.5; c.curve_to(b_[0] + (d[0] - a_[0]) / t, b_[1] + (d[1] - a_[1]) / t, d[0] - (e[0] - b_[0]) / t, d[1] - (e[1] - b_[1]) / t, *d)
    else: [c.line_to(*x) for x in q[1:]]


def stroke(q, w, col, o=1.0, dash=None): path(q); c.set_source_rgba(*rgb(col), o); c.set_line_width(w); c.set_dash(dash or []); c.stroke(); c.set_dash([])


c.set_line_cap(C.LINE_CAP_ROUND); c.set_line_join(C.LINE_JOIN_ROUND); c.set_source_rgb(*rgb('#d3c498')); c.paint()
for _ in range(9000):
    c.save(); c.translate(random.random() * W, random.random() * H); c.scale(random.uniform(8, 60), random.uniform(5, 24)); c.arc(0, 0, 1, 0, 7); c.restore(); c.set_source_rgba(*rgb(random.choice(["#c9b986", "#dccfa8", "#cdbf90"])), .35); c.fill()
COL = ['#b3ac78', '#c3b988', '#a5a670', '#cbbd8c', '#adaa74', '#bfae7c', '#9da46c', '#a8ad76', '#8f9a66']
for _ in range(150000):
    x, y = random.random() * W, random.random() * H; a_ = -.35 + .5 * math.sin(x / 900) + .4 * math.cos(y / 800); w, h = random.uniform(16, 52), random.uniform(9, 24)
    c.save(); c.translate(x, y); c.rotate(a_); c.rectangle(-w / 2, -h / 2, w, h); c.restore(); c.set_source_rgba(*rgb(random.choice(COL)), .45); c.fill()
for q, w in creeks: stroke(q, 3.6, '#857a55', .35)
for q, w in creeks: stroke(q, 1.5 + w * .12, '#5c838b', .9)
for q in lanes: stroke(q, 5, '#8f8159', .55)
for q in lanes: stroke(q, 2.6, '#ddd1a8', .95)
S.flush(); im = np.frombuffer(S.get_data(), np.uint8).reshape(H, S.get_stride() // 4, 4).copy()
f = np.clip(blue * 1.6, 0, 1)[..., None] * .9; im[..., :3] = (im[..., :3] * (1 - f) + np.array([0x8b, 0x83, 0x5c]) * f).astype(np.uint8)
S2 = C.ImageSurface.create_for_data(bytearray(im.tobytes()), C.FORMAT_RGB24, W, H, S.get_stride()); c = C.Context(S2); c.set_line_cap(C.LINE_CAP_ROUND); c.set_line_join(C.LINE_JOIN_ROUND)
for q in wide: stroke(q, 13, '#7b6f4c', .7)
for q in wide: stroke(q, 7.5, '#4f7884')
for q in big: stroke(q, 25, '#7b6f55', .95)
for q in big: stroke(q, 20, '#b8aa84', .95)
for q in big: stroke(q, 14, '#4d7885')
S2.flush(); im = np.frombuffer(S2.get_data(), np.uint8).reshape(H, S2.get_stride() // 4, 4)[..., :3].copy()
edge = cv2.dilate(sea, np.ones((9, 9), np.uint8)) & (1 - sea); im[edge > 0] = (0x55, 0x6f, 0x7b)
d = np.clip(cv2.distanceTransform(sea, cv2.DIST_L2, 3) / 60, 0, 1)[..., None]; m = sea > 0; im[m] = (np.array([0x85, 0x78, 0x4d]) * (1.08 - .2 * d[m])).astype(np.uint8)
S3 = C.ImageSurface.create_for_data(bytearray(np.dstack([im, np.full((H, W), 255, np.uint8)]).tobytes()), C.FORMAT_RGB24, W, H, W * 4); c = C.Context(S3); c.set_line_cap(C.LINE_CAP_ROUND); c.set_line_join(C.LINE_JOIN_ROUND)
for _ in range(16000):
    x, y = random.random() * W, random.random() * H; w = random.uniform(10, 46)
    if sea[int(y), int(x)] and sea[int(y), min(W - 1, int(x + w))]: c.move_to(x, y); c.curve_to(x + w / 6, y - 2.6, x + w / 3, y - 2.6, x + w / 2, y); c.curve_to(x + w * 2 / 3, y + 2.6, x + w * 5 / 6, y + 2.6, x + w, y); c.set_source_rgba(*rgb('#a9c8cb'), random.uniform(.12, .34)); c.set_line_width(1.2); c.stroke()
for q in road: stroke(q, 11, '#7d6f4a', .85)
for q in road: stroke(q, 7, '#eee4c4')
for q in rail: stroke(q, 9, '#968a68', .9)
for q in rail: stroke(q, 6, '#1f1c18')
c.set_line_cap(C.LINE_CAP_BUTT)
for q in rail: stroke(q, 3.2, '#d8cda9', 1, [16, 16])
S3.flush(); im = np.frombuffer(S3.get_data(), np.uint8).reshape(H, W, 4)[..., :3].copy()
# ---- roofs: one pattern of small houses over the whole sheet, shown where there are villages and towns
bad = cv2.dilate(roads | sea | mask([], big, 18) | mask([], wide, 8), np.ones((3, 3), np.uint8)); roof = np.zeros((H, W, 3), np.uint8); on = np.zeros((H, W), np.uint8)
RO = np.array([(0x55, 0x6a, 0x8b), (0x7a, 0x79, 0x77), (0x57, 0x72, 0x9a), (0x73, 0x6f, 0x6d), (0x5a, 0x80, 0x93)], np.uint8)
y = 0
while y < H:
    x = random.randint(-8, 0)
    while x < W:
        w = random.randint(6, 13); col = RO[random.randrange(5)]; roof[y:y + 3, max(0, x):x + w - 1] = col; roof[y + 3:y + 5, max(0, x):x + w - 1] = col * .8; on[y:y + 5, max(0, x):x + w - 1] = 1; x += w
    y += 6
ang = cv2.resize(rg.standard_normal((9, 12)).astype(np.float32), (W, H), interpolation=cv2.INTER_CUBIC) * 26; xx = np.arange(W, dtype=np.float32)[None].repeat(H, 0); yy = np.arange(H, dtype=np.float32)[:, None].repeat(W, 1); my = np.clip(yy + ang + xx * .08 % 6, 0, H - 1).astype(np.float32); mx = np.clip(xx - yy * .06, 0, W - 1).astype(np.float32)
roof = cv2.remap(roof, mx, my, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT); on = cv2.remap(on.astype(np.float32), mx, my, cv2.INTER_LINEAR)
V = ((vil | city) & (1 - bad)); V[street > 0] = 0; ground = cv2.GaussianBlur((cv2.dilate(city, np.ones((9, 9), np.uint8)) & (1 - sea)).astype(np.float32), (0, 0), 2)[..., None] * .5
im = (im * (1 - ground) + np.array([0x90, 0xbe, 0xcf]) * ground)
a_ = V * on; sh = np.roll(a_, (2, 2), (0, 1))[..., None] * .42; im = im * (1 - sh) + np.array([0x2a, 0x3f, 0x4a]) * sh; im = im * (1 - a_[..., None]) + roof * a_[..., None]; im = im.astype(np.uint8)
for _ in range(60000):          # trees and bamboo round the villages
    x, y = random.randrange(W), random.randrange(H)
    if bad[y, x] or city[y, x] or (random.random() > .55 and True) and not vil[max(0, y - 9):y + 9, max(0, x - 9):x + 9].any(): continue
    if not vil[max(0, y - 14):y + 14, max(0, x - 14):x + 14].any() and random.random() < .8: continue
    r = random.randint(2, 3); cv2.circle(im, (x + 1, y + 1), r, (0x2a, 0x3f, 0x4a), -1); cv2.circle(im, (x, y), r, (0x50, 0x81, 0x6f), -1); im[y - 1:y + 1, x - 1:x + 1] = (0x68, 0x9e, 0x8d)
# ---- the same grading as the other maps
nz = lambda q, k: cv2.resize(rg.standard_normal((H // q + 3, W // q + 3)).astype(np.float32), (W, H), interpolation=cv2.INTER_CUBIC) * k
n = .79 + .05 * (nz(300, .7) + nz(110, .5) + nz(30, .35) + nz(4, .3)); f = im.astype(np.float32) / 255; g = f.mean(2, keepdims=True); f = g + (f - g) * .58; e = cv2.GaussianBlur(f.mean(2), (0, 0), 1.2)
r = cv2.Sobel(e, cv2.CV_32F, 1, 0) + cv2.Sobel(e, cv2.CV_32F, 0, 1); f *= n[..., None]; f -= (np.clip(r, -.6, .6) * .05)[..., None]; f *= np.array([.93, .975, 1.], np.float32); im = (f.clip(0, 1) * 255).astype(np.uint8)
cv2.imwrite('/tmp/w_t/theatre.png', im, [cv2.IMWRITE_PNG_COMPRESSION, 1]); cv2.imwrite('/tmp/w_t/t_s.jpg', cv2.resize(im, None, fx=.2, fy=.2, interpolation=cv2.INTER_AREA), [1, 88])
O = '/home/claude/proj/battles/theatre'; os.makedirs(O, exist_ok=True)
for tag, k in (('a', im), ('b', cv2.resize(im, (W // 2, H // 2), interpolation=cv2.INTER_AREA))):
    for j in range(math.ceil(k.shape[0] / 1024)):
        for i in range(math.ceil(k.shape[1] / 1024)): cv2.imwrite(f'{O}/{tag}_{i}_{j}.webp', k[j * 1024:j * 1024 + 1032, i * 1024:i * 1024 + 1032], [cv2.IMWRITE_WEBP_QUALITY, 82])
