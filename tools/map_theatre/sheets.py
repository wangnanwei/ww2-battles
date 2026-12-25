"""Lays the 1932 sheets (1:25000) on their own kilometre grid, in colour. 1 px = 3.2 m, upper left corner (72, 121.5) km.
Output /tmp/w_t/col.png, and masks: water (printed blue), houses (solid black, so without lettering), ink."""
import json, glob, cv2, numpy as np
O = '/tmp/w_t/'
F = json.load(open('/tmp/w_d/tmp/fit.json')); F.update(json.load(open('/tmp/w_map2/tmp/fit.json')))
src = lambda f: (glob.glob(f'/tmp/w_d/src/{f}.jpg') + glob.glob(f'/tmp/w_map2/src/{f}.jpg'))[0]
# ---- the sheet of Baoshan came in twelve pieces at 0.45 of its size
t = sorted(glob.glob('/tmp/claude-tool-results/064d9393*/mcp-remote-browser-blob-1798205[2]*'))
KEY = {(0, 0): '41cpmx', (1, 0): 't12lun', (2, 0): 'pai9z8', (3, 0): '81crir', (0, 1): '76aepu', (1, 1): 'sv6n8t', (2, 1): 'os4kog', (3, 1): '6sjc1r', (0, 2): 'fa39kd', (1, 2): 'w0cta2', (2, 2): '27hsc2', (3, 2): 'x0wozq'}
bs = np.full((2940, 4185, 3), 255, np.uint8)
for (i, j), k in KEY.items():
    a = cv2.imread(next(f for f in t if k in f))[6:986, 10:1090]; x = [0, 1080, 2160, 3105][i]; bs[j * 980:j * 980 + 980, x:x + 1080] = a
cv2.imwrite(O + 'bs.png', bs)
nx = cv2.imread(src('central_16'))


def refit(im, guess, xs, ys, r):
    """Finds the printed grid lines near where they are expected and fits a smooth map to their crossings."""
    g = cv2.cvtColor(im, cv2.COLOR_BGR2GRAY); bh = cv2.morphologyEx(g, cv2.MORPH_BLACKHAT, np.ones((9, 9), np.uint8)).astype(np.float32)
    P = []
    for X in xs:
        for Y in ys:
            u, v = guess(X, Y); u, v = int(round(u)), int(round(v)); L = 5 * r
            if not (L < u < g.shape[1] - L and L < v < g.shape[0] - L): continue
            c = np.minimum(bh[v - L:v + L, u - r:u + r], 60).mean(0); d = np.minimum(bh[v - r:v + r, u - L:u + L], 60).mean(1)
            if c.max() > 2.2 * np.median(c) + 2 and d.max() > 2.2 * np.median(d) + 2: P.append([X, Y, u - r + c.argmax() + .5, v - r + d.argmax() + .5])
    P = np.array(P); c0 = (np.mean(xs), np.mean(ys)); x, y = P[:, 0] - c0[0], P[:, 1] - c0[1]
    A = np.stack([np.ones_like(x), x, y, x * y, x * x, y * y], 1); keep = np.ones(len(P), bool)
    for _ in range(12):
        co = np.linalg.lstsq(A[keep], P[keep, 2:], rcond=None)[0]; e = np.hypot(*(A @ co - P[:, 2:]).T); lim = max(2.5, 2.5 * np.median(e[keep])); keep = e < lim
    print(len(P), keep.sum(), 'px', e[keep].mean(), e[keep].max()); return dict(c=c0, coef=co.tolist())


S = .45
bsf = refit(bs, lambda X, Y: ((573 - 10) + (X - 95) * 281.5, (448 - 6) + (112.5 - Y) * 281.7), range(96, 107), range(104, 113), 12)
nxf = refit(nx, lambda X, Y: (1147 + (X - 72) * 625.9 + (99 - Y) * 1.5, 947 + (103.5 - Y) * 625), range(73, 84), range(95, 104), 26)
M = 312.5; X0, Y0 = 72.0, 121.5; W, H = int(34.5 * M), int(33 * M)
SH = [('ltz', None, F['ltz'], (72, 83.5, 112.5, 121.5)), ('jdc', None, F['jdc'], (72, 83.5, 103.5, 112.5)), ('ldz', None, F['ldz'], (83.5, 95, 112.5, 121.5)), ('ljh', None, F['ljh'], (83.5, 95, 103.5, 112.5)), ('bs', bs, bsf, (95, 106.5, 103.5, 112.5)),
      ('dc', None, F['dc'], (83.5, 95, 94.5, 103.5)), ('jw', None, F['jw'], (95, 106.5, 94.5, 103.5)), ('fh', None, F['fh'], (83.5, 95, 88.5, 94.5)), ('nx', nx, nxf, (72, 83.5, 94.5, 103.5))]
col = np.full((H, W, 3), 255, np.uint8); wat = np.zeros((H, W), np.uint8); hou = wat.copy(); ink = wat.copy(); has = wat.copy()
for k, im, f, (a, b, c, d) in SH:
    if im is None: im = cv2.imread(src(F[k]['file']))
    x0, x1, y0, y1 = [int(round(v)) for v in ((a - X0) * M, (b - X0) * M, (Y0 - d) * M, (Y0 - c) * M)]
    A, B = np.meshgrid(X0 + (np.arange(x0, x1) + .5) / M - f['c'][0], Y0 - (np.arange(y0, y1) + .5) / M - f['c'][1])
    v = np.zeros((*A.shape, 2), np.float32); co = np.array(f['coef'])
    for t_, z in zip((np.ones_like(A), A, B, A * B, A * A, B * B), co): v += (t_[..., None] * z).astype(np.float32)
    if k != 'bs': im = cv2.GaussianBlur(im, (0, 0), .8)
    q = cv2.remap(im, v[..., 0], v[..., 1], cv2.INTER_LINEAR, borderValue=(255, 255, 255))
    col[y0:y1, x0:x1] = q; has[y0:y1, x0:x1] = 1
    B_, G_, R_ = [q[..., i].astype(np.int16) for i in range(3)]
    paper = cv2.GaussianBlur(cv2.resize(cv2.dilate(q, np.ones((15, 15))), None, fx=.1, fy=.1), (0, 0), 6); paper = cv2.resize(paper, (q.shape[1], q.shape[0])).astype(np.int16).mean(2)
    br = cv2.GaussianBlur((B_ - R_).astype(np.float32), (0, 0), .7); base = cv2.resize(cv2.medianBlur(cv2.resize(br, None, fx=.1, fy=.1, interpolation=cv2.INTER_AREA).clip(-128, 127).__add__(128).astype(np.uint8), 21), (q.shape[1], q.shape[0])).astype(np.float32) - 128
    w = (br - base > 13) & (paper - q.astype(np.int16).mean(2) > 14); w = cv2.morphologyEx(w.astype(np.uint8), cv2.MORPH_OPEN, np.ones((2, 2), np.uint8)) > 0; wat[y0:y1, x0:x1] = w
    dark = ((paper - q.astype(np.int16).mean(2)) > 78) & ~w; ink[y0:y1, x0:x1] = dark
    hou[y0:y1, x0:x1] = cv2.morphologyEx(dark.astype(np.uint8), cv2.MORPH_OPEN, np.ones((3, 3), np.uint8)); print(k, w.mean(), dark.mean(), hou[y0:y1, x0:x1].mean())
cv2.imwrite(O + 'col.jpg', col, [1, 88]); np.savez_compressed(O + 'm.npz', wat=wat, hou=hou, ink=ink, has=has)
v = np.full((H, W, 3), 235, np.uint8); v[ink > 0] = (170, 170, 170); v[wat > 0] = (170, 110, 40); v[hou > 0] = (30, 30, 160); cv2.imwrite(O + 'v.jpg', cv2.resize(v, None, fx=.17, fy=.17, interpolation=cv2.INTER_AREA)); cv2.imwrite(O + 'v1.jpg', v[2600:3700, 7200:8800]); cv2.imwrite(O + 'v2.jpg', v[6200:7300, 2400:4000])
