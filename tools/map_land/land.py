"""2026-12-26: replaced by tools/map_art/paint.py, which paints the maps anew and uses this file's way of finding the water
and the houses. Running this script now would put back the older picture (and a houses.json without map/objects.bin).

Makes the painted battlefields look like the Jiangnan water country: creeks and rivers with banks, reeds and willows and
water that is deeper in the middle; villages and towns of white-walled houses with dark tile roofs, a little denser than before.

It works on the pictures the older map scripts painted (tools/map, tools/map_luodian, tools/map_dachang, tools/map_hangzhouwan),
as they were at commit BASE: the old maps those scripts traced are no longer at hand, so the pictures are the source.
Running it twice gives the same result, because it always starts from BASE.

Run in the project folder:  python3 tools/map_land/land.py battles/luodian_1937
  writes battles/<battle>/map/a_*.webp and b_*.webp (the picture, sharp and half size),
         battles/<battle>/map/water.png (where the water is, a quarter size: the moving glint in the game reads it),
         battles/<battle>/map/houses.json (every house drawn: the game turns them to ruins where the fighting was).
A preview of a part only, nothing written into the project:  ... land.py battles/luodian_1937 x y w h /tmp/out.png
"""
import cv2, json, math, sys, subprocess, random, numpy as np, cairocffi as C

BASE = "6dab4bb"
FOLDER = sys.argv[1].rstrip("/")
BATTLE = FOLDER.split("/")[-1]
# how dense to make villages, how much of the city keeps red-brown roofs, how large reeds and willows are drawn
LOOK = {
	"shanghai_1937": {"city": 0.42, "extra": 0.22, "brown": 0.42, "plant": 1.0},
	"luodian_1937": {"city": 0.75, "extra": 0.6, "brown": 0.16, "plant": 1.0},
	"dachang_1937": {"city": 0.75, "extra": 0.55, "brown": 0.2, "plant": 1.0},
	"hangzhouwan_1937": {"city": 0.75, "extra": 0.5, "brown": 0.16, "plant": 0.8},
}[BATTLE]
rng = random.Random(1937)
nrng = np.random.default_rng(1937)


def picture():
	m = json.load(open(FOLDER + "/map.json"))
	W, H = m["size"]
	im = np.zeros((H, W, 3), np.uint8)
	for j in range(math.ceil(H / 1024)):
		for i in range(math.ceil(W / 1024)):
			raw = subprocess.run(["git", "show", f"{BASE}:{FOLDER}/map/a_{i}_{j}.webp"], capture_output=True, check=True).stdout
			t = cv2.imdecode(np.frombuffer(raw, np.uint8), cv2.IMREAD_COLOR)
			h, w = min(1024, H - j * 1024), min(1024, W - i * 1024)
			im[j * 1024:j * 1024 + h, i * 1024:i * 1024 + w] = t[:h, :w]
	return im


def noise(H, W, q, seed):
	g = np.random.default_rng(seed).standard_normal((H // q + 3, W // q + 3)).astype(np.float32)
	return cv2.resize(g, (W + q * 3 - (W + q * 3) % 1, H + q * 3), interpolation=cv2.INTER_CUBIC)[:H, :W]


def disk(r):
	return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))


def small_gone(m, least):
	k, lab, st, _ = cv2.connectedComponentsWithStats(m, connectivity=8)
	keep = np.zeros(k, np.uint8)
	keep[1:] = st[1:, 4] >= least
	return keep[lab]


full = len(sys.argv) < 7
im = picture()
if not full:
	x0, y0, w0, h0 = map(int, sys.argv[2:6])
	im = im[y0:y0 + h0, x0:x0 + w0].copy()
H, W = im.shape[:2]
print(BATTLE, W, H)

# ---------------------------------------------------------------- what is where
b, g, r = (im[..., i].astype(np.int16) for i in range(3))
L = (r * 30 + g * 59 + b * 11) // 100
# water is bluish green; faint stretches of a creek count where they join a clear one
strong = ((g - r > 10) & (b - r > -8)).astype(np.uint8)
weak = cv2.morphologyEx(((g - r > 3) & (b - r > -16)).astype(np.uint8), cv2.MORPH_CLOSE, disk(2))
k_, lab = cv2.connectedComponents(weak, connectivity=8)
hit = np.zeros(k_, np.uint8)
hit[np.unique(lab[strong > 0])] = 1
hit[0] = 0
water0 = small_gone(hit[lab] | strong, 30)
del strong, weak, lab, hit
water0 = cv2.morphologyEx(water0, cv2.MORPH_CLOSE, disk(1))
roof0 = ((L < 100) & (g - r < 4)).astype(np.uint8) & (water0 == 0)
roof0 = small_gone(cv2.morphologyEx(roof0, cv2.MORPH_OPEN, np.ones((5, 5), np.uint8)), 120)
# roads are lighter than the fields around them; the dark roofs and the water are left out of "around"
ground = ((cv2.dilate(roof0, disk(3)) == 0) & (water0 == 0)).astype(np.float32)
bg = cv2.blur(L.astype(np.float32) * ground, (61, 61)) / np.maximum(cv2.blur(ground, (61, 61)), 1e-3)
del ground
light = ((L - bg) > 10).astype(np.uint8)
road = cv2.morphologyEx(light, cv2.MORPH_OPEN, disk(4)) & (water0 == 0)        # wide enough to be a road, not a light patch of field
road |= cv2.morphologyEx(((L - bg) > 20).astype(np.uint8), cv2.MORPH_OPEN, np.ones((3, 3), np.uint8)) & (water0 == 0)
roadish = cv2.morphologyEx(((L - bg) > 8).astype(np.uint8), cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
del light
tree = small_gone(cv2.morphologyEx(((g - r > 6) & (L < 112) & (L > 55)).astype(np.uint8) & (water0 == 0), cv2.MORPH_OPEN, np.ones((3, 3), np.uint8)), 25)
del b, g, r

# ---------------------------------------------------------------- water: creeks a little wider, so they read as water
din = cv2.distanceTransform(water0, cv2.DIST_L2, 3)
core = cv2.dilate((din >= 4.5).astype(np.uint8), disk(5))
thin = water0 & (core == 0)
keep_out = cv2.dilate(road, disk(2)) | cv2.dilate(roof0, disk(2))
thin = cv2.morphologyEx(thin, cv2.MORPH_CLOSE, disk(3))         # the old creeks are drawn thin and broken: join them up
water = water0 | (cv2.dilate(thin, disk(3)) & (keep_out == 0))
water = (cv2.GaussianBlur(water.astype(np.float32), (0, 0), 1.8) > 0.5).astype(np.uint8)    # smooth banks, no beads
water = (water & ((keep_out == 0).astype(np.uint8))) | water0
del core, thin
din = cv2.distanceTransform(water, cv2.DIST_L2, 3)
dout = cv2.distanceTransform(1 - water, cv2.DIST_L2, 3)
wide = cv2.dilate(din, disk(9))        # half the width of the water nearby
f = im.astype(np.float32)
# new water where there was land: the colour of the creeks, with a little life in it
creek = water0.astype(bool) & (din < 4)
mean = f[creek].mean(0) if creek.any() else np.array([92, 93, 77], np.float32)
grain = noise(H, W, 7, 1) * 0.035 + noise(H, W, 40, 2) * 0.03
new = (water > 0) & (water0 == 0)
f[new] = mean * (1 + grain[new, None])
# depth: the shallow edge is muddy and greener, the middle darker; big rivers darker still far from the shore
wm = water > 0
e = np.clip(1 - (din - 1) / 4, 0, 1)[wm, None]
d = np.clip((din - 2.5) / 12, 0, 1)[wm, None]
d2 = np.clip((din - 20) / 160, 0, 1)[wm, None]
shallow = np.array([78, 104, 104], np.float32)          # BGR: olive mud under shallow water
fw = f[wm]
fw = fw * (1 - 0.42 * e) + shallow * 0.42 * e
fw *= (1 - 0.2 * d) * (1 - 0.14 * d2)
fw[:, 0] *= (1 + 0.04 * d[:, 0])
f[wm] = fw
del fw, e, d, d2
# banks: a band of darker, wetter earth along every water, wider by wide water, and an ink line at the waterline
bw = np.clip(3.2 + wide * 0.45, 4, 9) * (1 + noise(H, W, 23, 3) * 0.22)
bank = np.clip(1 - dout / bw, 0, 1) ** 1.25 * (water == 0)
shield = cv2.dilate(road, disk(3)) | cv2.dilate(roof0, disk(1))
bank *= (shield == 0)
bank *= np.clip(0.85 + noise(H, W, 11, 4) * 0.25, 0.4, 1.2)
earth = np.array([56, 82, 98], np.float32)               # BGR: dark wet earth
bm = bank > 0.01
f[bm] = f[bm] * (1 - 0.55 * bank[bm, None]) + earth * 0.55 * bank[bm, None]
ink = (dout > 0) & (dout <= 1.6) & (shield == 0)
f[ink] = f[ink] * 0.5 + np.array([38, 46, 52], np.float32) * 0.5
del bank, bm, ink, bw

# ---------------------------------------------------------------- houses: find the old ones, clear them, draw the new ones
# where the houses stand close together over a wide area (the city, the big towns) they are left as they were painted;
# elsewhere they are drawn anew
k_, lab, st, cent = cv2.connectedComponentsWithStats(roof0, connectivity=8)
crowd = cv2.blur(roof0.astype(np.float32), (151, 151))
city_ids = np.zeros(k_, bool)
for i in range(1, k_):
	cx_, cy_ = int(cent[i][0]), int(cent[i][1])
	city_ids[i] = st[i, 4] > 8000 or crowd[cy_, cx_] > LOOK["city"]
keep = city_ids[lab].astype(np.uint8)
del crowd
print("blocks", k_ - 1, "left as painted", int(city_ids.sum()))
roof_wide = cv2.dilate(roof0 & (1 - keep), disk(2)) & (cv2.dilate(keep, disk(1)) == 0)
valid = ((roof_wide == 0) & (water == 0)).astype(np.float32)
for y in range(0, H, 1024):           # the ground under the old houses, from the ground around them
	a, z = max(0, y - 48), min(H, y + 1024 + 48)
	v = valid[a:z]
	fill = np.zeros_like(f[a:z])
	need = np.ones(v.shape, bool)
	for k in (41, 121, 361):          # wider and wider until there is ground to take the colour from
		s = cv2.blur(f[a:z] * v[..., None], (k, k))
		n = cv2.blur(v, (k, k))
		got = need & (n > 0.05)
		fill[got] = s[got] / n[got, None]
		need &= ~got
	fill[need] = f[a:z][v > 0].mean(0) if (v > 0).any() else 140
	m = roof_wide[y:min(H, y + 1024)] > 0
	f[y:min(H, y + 1024)][m] = fill[y - a:y - a + m.shape[0]][m]
del valid
old = im.copy()
im = np.clip(f, 0, 255).astype(np.uint8)
del f

occupied = (cv2.dilate(water, disk(3)) | cv2.dilate(road, disk(3)) | roof0).astype(np.uint8)
free_land = occupied == 0


def orientation(xs, ys):
	"""The direction of the rows in a block of houses, from the edges of the roofs (modulo a right angle)."""
	x_, y_ = xs.min(), ys.min()
	patch = L[y_:ys.max() + 1, x_:xs.max() + 1].astype(np.float32)
	gx = cv2.Sobel(patch, cv2.CV_32F, 1, 0, ksize=3)
	gy = cv2.Sobel(patch, cv2.CV_32F, 0, 1, ksize=3)
	m = np.zeros(patch.shape, bool)
	m[ys - y_, xs - x_] = True
	m = cv2.dilate(m.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
	a = np.arctan2(gy[m], gx[m])
	w = (gx[m] ** 2 + gy[m] ** 2)
	return math.atan2((w * np.sin(4 * a)).sum(), (w * np.cos(4 * a)).sum()) / 4


def rows_of(u, v, lum):
	"""Pitch and phase of the rows: each old house is a light upper half and a dark lower half."""
	v0 = int(math.floor(v.min()))
	n = int(math.ceil(v.max())) - v0 + 1
	idx = (v - v0).astype(int)
	cnt = np.bincount(idx, minlength=n).astype(np.float32)
	tot = np.bincount(idx, lum, minlength=n)
	prof = np.where(cnt > 2, tot / np.maximum(cnt, 1), np.nan)
	ok = ~np.isnan(prof)
	if ok.sum() < 30:
		return 25.0, float(v.min()), 0.0
	p = np.where(ok, prof - np.nanmean(prof), 0)
	best = (0, 25.0)
	for pitch in range(18, 49):
		if n < pitch * 1.6:
			break
		a, bb = p[:-pitch], p[pitch:]
		both = ok[:-pitch] & ok[pitch:]
		if both.sum() < 20:
			continue
		c = (a * bb)[both].mean() / (np.nanvar(prof) + 1e-3)
		if c > best[0]:
			best = (c, float(pitch))
	pitch = best[1] if best[0] > 0.25 else 25.0
	phase, score = 0.0, -1e9
	for ph in np.arange(0, pitch, 1.0):
		k = ((np.arange(n) - ph) % pitch) / pitch
		w = np.where(k < 0.4, 1.0, np.where(k < 0.8, -1.0, 0.0))
		s = (np.where(ok, prof, 0) * w * ok).sum()
		if s > score:
			phase, score = ph, s
	return pitch, v0 + phase, best[0]


kept = []
built = np.zeros((H, W), np.uint8)
houses = []        # x, y, length, depth, angle, kind (0 tile roof, 1 red-brown roof, 2 hall)
yards = []


def footprint(x, y, l, d, a, grow=0.0):
	ca, sa = math.cos(a), math.sin(a)
	pts = []
	for uu, vv in ((-l / 2 - grow, -d / 2 - grow), (l / 2 + grow, -d / 2 - grow), (l / 2 + grow, d / 2 + grow), (-l / 2 - grow, d / 2 + grow)):
		pts.append((x + uu * ca - vv * sa, y + uu * sa + vv * ca))
	return pts


def is_free(pts):
	m = np.zeros((1, 1), np.uint8)
	p = np.round(np.array(pts)).astype(np.int32)
	x_, y_ = p.min(0)
	X, Y = p.max(0)
	if x_ < 2 or y_ < 2 or X >= W - 2 or Y >= H - 2:
		return False
	m = np.zeros((Y - y_ + 1, X - x_ + 1), np.uint8)
	cv2.fillPoly(m, [p - (x_, y_)], 1)
	inside = m > 0
	return bool(free_land_u8[y_:Y + 1, x_:X + 1][inside].mean() > 0.97 and tree[y_:Y + 1, x_:X + 1][inside].mean() < 0.15)


def take(pts):
	cv2.fillPoly(free_land_u8, [np.round(np.array(pts)).astype(np.int32)], 0)


free_land_u8 = free_land.astype(np.uint8)
order = list(range(1, k_))
for i in order:
	x_, y_, w_, h_, area = st[i]
	ys, xs = np.nonzero(lab[y_:y_ + h_, x_:x_ + w_] == i)
	ys = ys + y_
	xs = xs + x_
	a = orientation(xs, ys)
	cx, cy = xs.mean(), ys.mean()
	ca, sa = math.cos(a), math.sin(a)
	u = (xs - cx) * ca + (ys - cy) * sa
	v = -(xs - cx) * sa + (ys - cy) * ca
	lum = L[ys, xs].astype(np.float32)
	pitch, phase, sure = rows_of(u, v, lum)
	if abs(a) > math.radians(38):          # the other axis may be the long one
		a2 = a - math.copysign(math.pi / 2, a)
		u2 = (xs - cx) * math.cos(a2) + (ys - cy) * math.sin(a2)
		v2 = -(xs - cx) * math.sin(a2) + (ys - cy) * math.cos(a2)
		p2, ph2, s2 = rows_of(u2, v2, lum)
		if s2 > sure:
			a, ca, sa, u, v, pitch, phase = a2, math.cos(a2), math.sin(a2), u2, v2, p2, ph2
	hall = pitch >= 31
	depth = pitch * (0.84 if hall else 0.8)
	city = area > 6000
	brown = LOOK["brown"] if city or BATTLE == "shanghai_1937" else LOOK["brown"] * 0.7
	umin, umax = math.floor(u.min()), math.ceil(u.max())
	nu = umax - umin + 1
	k0 = math.floor((v.min() - phase) / pitch) - 1
	k1 = math.ceil((v.max() - phase) / pitch) + 1
	rows = {}
	for k in range(k0, k1 + 1):
		top = phase + k * pitch
		band = (v >= top) & (v < top + depth)
		if band.sum() < 10:
			continue
		cover = np.bincount((u[band] - umin).astype(int), minlength=nu) / depth
		cover = np.convolve(cover, np.ones(5) / 5, "same")
		on = cover > 0.32
		spans = []
		s = None
		for j in range(nu + 1):
			if j < nu and on[j]:
				s = j if s is None else s
			elif s is not None:
				if j - s >= 9:
					spans.append((umin + s, umin + j))
				s = None
		if spans:
			rows[k] = spans
	if not rows:
		continue
	lo, hi = (60, 120) if hall else (22, 40)
	placed = []
	for k, spans in rows.items():
		vc = phase + k * pitch + depth / 2
		for s0, s1 in spans:
			t = s0
			while s1 - t >= lo * 0.55:
				l = min(rng.uniform(lo, hi), s1 - t)
				if s1 - (t + l) < lo * 0.55:
					l = s1 - t
				placed.append((t + l / 2, vc, l, k))
				t += l
	# a few more houses beside the block, where the ground is free: the villages grow denser
	if not hall and not city:
		ks = sorted(rows)
		for k in [ks[0] - 1] + ks + [ks[-1] + 1]:
			if rng.random() > LOOK["extra"] * 1.4:
				continue
			spans = rows.get(k) or rows.get(k + 1) or rows.get(k - 1)
			vc = phase + k * pitch + depth / 2
			for s0, s1 in spans:
				for side in (-1, 1):
					if rng.random() > LOOK["extra"]:
						continue
					l = rng.uniform(lo, hi)
					uc = (s0 - l / 2 - 2 if side < 0 else s1 + l / 2 + 2) if k in rows else rng.uniform(s0 + l / 2, max(s0 + l / 2, s1 - l / 2))
					x, y = cx + uc * ca - vc * sa, cy + uc * sa + vc * ca
					if is_free(footprint(x, y, l, depth, a, 0.5)):
						placed.append((uc, vc, l, k))
						take(footprint(x, y, l, depth, a, 2))
	if city_ids[i]:          # not drawn again: only noted, so that the game can ruin them
		for uc, vc, l, k in placed:
			x, y = cx + uc * ca - vc * sa, cy + uc * sa + vc * ca
			px = im[int(min(max(y, 0), H - 1)), int(min(max(x, 0), W - 1))].astype(int)
			kept.append((x, y, l - 0.5, depth, a, 2 if hall else 1 if px[2] - px[0] > 22 else 0))
		continue
	for uc, vc, l, k in placed:
		x, y = cx + uc * ca - vc * sa, cy + uc * sa + vc * ca
		fp = np.round(np.array(footprint(x, y, l, depth, a))).astype(np.int32)
		x1, y1 = fp.min(0)
		x2, y2 = fp.max(0)
		if x1 < 0 or y1 < 0 or x2 >= W or y2 >= H:
			continue
		mm = np.zeros((y2 - y1 + 1, x2 - x1 + 1), np.uint8)
		cv2.fillPoly(mm, [fp - (x1, y1)], 1)
		if built[y1:y2 + 1, x1:x2 + 1][mm > 0].mean() > 0.25:      # another block's house is there already
			continue
		built[y1:y2 + 1, x1:x2 + 1] |= mm
		kind = 2 if hall else (1 if rng.random() < brown else 0)
		houses.append((x, y, l - 0.5, depth, a, kind))
		take(footprint(x, y, l, depth, a, 1))
	# a walled yard in front of some houses of the last row, where the ground is free
	if not hall:
		last = max(rows)
		for uc, vc, l, k in placed:
			if k != last or rng.random() > (0.12 if city else 0.38):
				continue
			yd = rng.uniform(8, 13)
			vy = vc + depth / 2 + yd / 2 + 1.5
			x, y = cx + uc * ca - vy * sa, cy + uc * sa + vy * ca
			if is_free(footprint(x, y, l - 2, yd, a, 0)):
				yards.append((x, y, l, yd, a))
				take(footprint(x, y, l, yd, a, 1))
print("roofs then", int((roof0 & (1 - keep)).sum()), "now", int(sum(l * d for x, y, l, d, a, k in houses)), "houses", len(houses), "kept", len(kept), "yards", len(yards))

# ---------------------------------------------------------------- drawing
bgrx = np.dstack([im, np.full((H, W), 255, np.uint8)])
surf = C.ImageSurface.create_for_data(memoryview(bgrx.reshape(-1)), C.FORMAT_RGB24, W, H, W * 4)
c = C.Context(surf)
c.set_line_cap(C.LINE_CAP_ROUND)
c.set_line_join(C.LINE_JOIN_ROUND)


def rgb(t, o=1.0):
	c.set_source_rgba(t[0] / 255, t[1] / 255, t[2] / 255, o)


def poly(pts, col, o=1.0):
	c.move_to(*pts[0])
	for p in pts[1:]:
		c.line_to(*p)
	c.close_path()
	rgb(col, o)
	c.fill()


# reeds in clumps along the banks, thicker in some stretches than others
P = LOOK["plant"]
patch = noise(H, W, 90, 7)
by, bx = np.nonzero((dout > 0.5) & (dout < 4.5) & (shield == 0) & (tree == 0) & (patch > 0.25))
pick = nrng.choice(len(bx), size=min(len(bx), int(len(bx) * 0.02)), replace=False) if len(bx) else []
REED = [(122, 120, 78), (146, 138, 92), (104, 108, 70), (160, 150, 104)]
for k in pick:
	x, y = bx[k] + rng.uniform(-1, 1), by[k] + rng.uniform(-1, 1)
	for s in range(rng.randint(4, 8)):
		ox = rng.uniform(-3, 3) * P
		ang = -math.pi / 2 + rng.uniform(-0.55, 0.55)
		ln = rng.uniform(5, 11) * P
		c.move_to(x + ox, y)
		c.line_to(x + ox + math.cos(ang) * ln, y + math.sin(ang) * ln)
		rgb(rng.choice(REED), rng.uniform(0.55, 0.85))
		c.set_line_width(1.25)
		c.stroke()
print("reeds", len(pick))

# willows here and there on the banks, more of them by the villages
near_vil = cv2.dilate(roof0, disk(40)) > 0
bridges = cv2.dilate(cv2.morphologyEx(water, cv2.MORPH_CLOSE, disk(9)) & (water == 0), disk(14))     # land between two waters: bridges, dams
wy, wx = np.nonzero((dout > 3) & (dout < 7) & (shield == 0) & (tree == 0) & (cv2.dilate(roadish, disk(5)) == 0) & (bridges == 0))
willows = 0
taken = []
for k in nrng.permutation(len(wx))[: len(wx) // 6]:
	x, y = float(wx[k]), float(wy[k])
	if rng.random() > (0.035 if near_vil[wy[k], wx[k]] else 0.006):
		continue
	if any(abs(x - p) < 26 and abs(y - q) < 26 for p, q in taken[-40:]):
		continue
	taken.append((x, y))
	R_ = rng.uniform(8, 12.5) * P
	c.arc(x + 4.5, y + 5.5, R_ * 1.05, 0, 7)
	rgb((50, 44, 30), 0.3)
	c.fill()
	c.arc(x, y, R_, 0, 7)
	rgb((86, 98, 60), 0.92)
	c.fill()
	c.arc(x - R_ * 0.2, y - R_ * 0.25, R_ * 0.62, 0, 7)
	rgb((102, 114, 70), 0.8)
	c.fill()
	for s in range(int(R_ * 4)):         # long thin branches hanging down from the crown: a weeping look from above
		t = rng.uniform(0, 2 * math.pi)
		rr = R_ * math.sqrt(rng.uniform(0.05, 1.0))
		sx, sy = x + math.cos(t) * rr, y + math.sin(t) * rr * 0.9
		ln = rng.uniform(3, 7) * P
		c.move_to(sx, sy)
		c.line_to(sx + rng.uniform(-1, 1), sy + ln)
		rgb(rng.choice([(128, 140, 84), (112, 124, 72), (142, 150, 98), (74, 86, 52)]), rng.uniform(0.45, 0.8))
		c.set_line_width(1.0)
		c.stroke()
	willows += 1
print("willows", willows)

TILE = [((94, 93, 90), (68, 67, 66)), ((88, 88, 86), (63, 63, 62)), ((100, 98, 94), (73, 71, 69))]
RED = [((122, 98, 84), (94, 74, 64)), ((114, 94, 82), (88, 72, 62))]
HALL = [((112, 114, 116), (84, 86, 90)), ((104, 100, 94), (80, 76, 72))]
WALL = (194, 188, 171)
for x, y, l, d, a in yards:         # yards under the houses' shadows
	pts = footprint(x, y, l, d, a)
	poly(pts, (170, 160, 128), 0.55)
	ca, sa = math.cos(a), math.sin(a)
	gate = 0.18
	p0, p1, p2, p3 = pts
	segs = [(p0, p3), (p1, p2), (p3, (p3[0] + (p2[0] - p3[0]) * (0.5 - gate / 2), p3[1] + (p2[1] - p3[1]) * (0.5 - gate / 2))),
		((p3[0] + (p2[0] - p3[0]) * (0.5 + gate / 2), p3[1] + (p2[1] - p3[1]) * (0.5 + gate / 2)), p2)]
	for col, wdt, off in (((60, 56, 48), 2.6, 0.7), (WALL, 1.7, 0)):
		for p, q in segs:
			c.move_to(p[0] + off, p[1] + off)
			c.line_to(q[0] + off, q[1] + off)
		rgb(col, 0.9)
		c.set_line_width(wdt)
		c.stroke()
for x, y, l, d, a, kind in houses:        # shadows first, so that no roof is darkened by its neighbour
	poly([(p + 4.0, q + 5.0) for p, q in footprint(x, y, l, d, a, 0.5)], (58, 50, 36), 0.34)
for x, y, l, d, a, kind in houses:
	ca, sa = math.cos(a), math.sin(a)
	at = lambda uu, vv: (x + uu * ca - vv * sa, y + uu * sa + vv * ca)
	top, low = rng.choice(HALL if kind == 2 else RED if kind == 1 else TILE)
	j = rng.uniform(-5, 5)
	top = tuple(t + j for t in top)
	low = tuple(t + j for t in low)
	poly([at(-l / 2, -d / 2), at(l / 2, -d / 2), at(l / 2, 0), at(-l / 2, 0)], top)
	poly([at(-l / 2, 0), at(l / 2, 0), at(l / 2, d / 2), at(-l / 2, d / 2)], low)
	step = 2.7 if kind != 2 else 3.4         # rows of tiles running down from the ridge
	uu = -l / 2 + step
	while uu < l / 2 - 1:
		c.move_to(*at(uu, -d / 2 + 0.5))
		c.line_to(*at(uu, d / 2 - 0.5))
		uu += step
	rgb((30, 30, 32), 0.12)
	c.set_line_width(0.8)
	c.stroke()
	c.move_to(*at(-l / 2, 0))
	c.line_to(*at(l / 2, 0))
	rgb((178, 174, 164) if kind != 1 else (168, 150, 134), 0.85)
	c.set_line_width(1.6)
	c.stroke()
	poly([at(-l / 2, -d / 2), at(l / 2, -d / 2), at(l / 2, d / 2), at(-l / 2, d / 2)], (0, 0, 0), 0)
	c.move_to(*at(-l / 2, -d / 2))
	for p in (at(l / 2, -d / 2), at(l / 2, d / 2), at(-l / 2, d / 2)):
		c.line_to(*p)
	c.close_path()
	rgb((34, 32, 30), 0.45)
	c.set_line_width(0.9)
	c.stroke()
	if kind != 2:          # white gable walls standing a little above the roof at both ends, with a dark coping
		for e_ in (-1, 1):
			u0 = e_ * l / 2
			poly([at(u0 - 1.2, -d / 2 - 0.8), at(u0 + 1.2, -d / 2 - 0.8), at(u0 + 1.2, d / 2 + 0.8), at(u0 - 1.2, d / 2 + 0.8)], WALL, 0.92)
			c.move_to(*at(u0 + e_ * 1.2, -d / 2 - 0.8))
			c.line_to(*at(u0 + e_ * 1.2, d / 2 + 0.8))
			rgb((52, 52, 54), 0.5)
			c.set_line_width(1.0)
			c.stroke()
surf.flush()
im = bgrx[..., :3].copy()
del bgrx, surf, c
# trees that stood in the villages stay in front of the houses
tm = (cv2.dilate(roof0, disk(30)) > 0) & (tree > 0)
im[tm] = old[tm]
# the same fine grain as the rest of the picture over what was drawn, so that it does not look cleaner than the old map
changed = (np.abs(im.astype(np.int16) - old.astype(np.int16)).sum(2) > 6)
gn = 1 + noise(H, W, 2, 11) * 0.03 + noise(H, W, 9, 12) * 0.025
im[changed] = np.clip(im[changed].astype(np.float32) * gn[changed, None], 0, 255).astype(np.uint8)
del old

# ---------------------------------------------------------------- out
if not full:
	cv2.imwrite(sys.argv[6], im)
	sys.exit()
O = FOLDER + "/map"
half = cv2.resize(im, (W // 2, H // 2), interpolation=cv2.INTER_AREA)
for tag, a in (("a", im), ("b", half)):
	h, w = a.shape[:2]
	for j in range(math.ceil(h / 1024)):
		for i in range(math.ceil(w / 1024)):
			cv2.imwrite(f"{O}/{tag}_{i}_{j}.webp", a[j * 1024:j * 1024 + 1032, i * 1024:i * 1024 + 1032], [cv2.IMWRITE_WEBP_QUALITY, 92])
q = cv2.resize(water.astype(np.float32) * 255, (math.ceil(W / 4), math.ceil(H / 4)), interpolation=cv2.INTER_AREA)
cv2.imwrite(f"{O}/water.png", q.clip(0, 255).astype(np.uint8))
json.dump({"about": "every house on the map: x, y, length, depth (picture pixels), angle in thousandths of a radian, kind (0 tile roof, 1 red-brown roof, 2 hall)",
	"houses": [[round(x), round(y), round(l), round(d), round(a * 1000), k] for x, y, l, d, a, k in houses + kept]}, open(f"{O}/houses.json", "w"), separators=(",", ":"))
print("written", O)
