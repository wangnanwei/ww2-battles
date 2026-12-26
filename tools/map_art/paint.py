"""Paints the four battlefields anew as a richly painted map seen from above: fields of different crops in strips with
raised ridges and paths between them (the season of each battle: green rice and cotton in August, ripe and cut rice
in October, stubble and young wheat in November), village ground of beaten earth with threshing floors, ponds,
grave mounds, haystacks, bamboo groves and trees, willows and reeds by the water, boats on the creeks, white-walled
houses with dark tile roofs, yards, shop streets in the towns, dense lanes in the city, temples where the map names one.

What is where comes from the pictures as they were before (commit BASE, the same start as tools/map_land/land.py, whose
water code is used unchanged here) and the houses tools/map_land/land.py found (commit SRC). Rivers, creeks, roads,
railways, towns and villages stay where they were; only the picture changes, the rules never read it.

The ground is baked into the tiles (map/a_*.webp full size, b_*.webp half size). Houses, trees and the other small
things are not: they are listed in map/objects.bin and drawn by the game from assets/map_art/atlas.png
(tools/map_art/atlas.py), so they stay sharp when the camera comes close. map/houses.json lists the houses for the
ruins (scripts/ui/ruins.gd), map/water.png where the water is (the ponds included).

Run in the project folder:  python3 tools/map_art/paint.py battles/luodian_1937        (two to five minutes)
A preview of a part, nothing written into the project:  ... paint.py battles/luodian_1937 x y w h /tmp/out.png
"""
import cv2, json, math, struct, subprocess, sys, random, numpy as np, cairocffi as C

BASE = "6dab4bb"
SRC = "fe0f5d0"
FOLDER = sys.argv[1].rstrip("/")
BATTLE = FOLDER.split("/")[-1]
SEASON = {"shanghai_1937": "aug", "luodian_1937": "sep", "dachang_1937": "oct", "hangzhouwan_1937": "nov"}[BATTLE]
FIELD = {"shanghai_1937": 1.0, "luodian_1937": 1.0, "dachang_1937": 1.0, "hangzhouwan_1937": 0.85}[BATTLE]   # size of the field strips
rng = random.Random(1937)
nrng = np.random.default_rng(1937)
M = json.load(open(FOLDER + "/map.json"))
W, H = M["size"]
full = len(sys.argv) < 7
if not full:
	X0, Y0, WW, HH = map(int, sys.argv[2:6])
else:
	X0, Y0, WW, HH = 0, 0, W, H
# a preview works on the piece asked for and a margin around it only: much quicker, a little different at the edges
CX0, CY0 = (max(0, X0 - 256), max(0, Y0 - 256)) if not full else (0, 0)
CX1, CY1 = (min(W, X0 + WW + 256), min(H, Y0 + HH + 256)) if not full else (W, H)


def git_bytes(commit, path):
	return subprocess.run(["git", "show", f"{commit}:{path}"], capture_output=True, check=True).stdout


def picture(commit):
	im = np.zeros((H, W, 3), np.uint8)
	for j in range(math.ceil(H / 1024)):
		for i in range(math.ceil(W / 1024)):
			t = cv2.imdecode(np.frombuffer(git_bytes(commit, f"{FOLDER}/map/a_{i}_{j}.webp"), np.uint8), cv2.IMREAD_COLOR)
			h, w = min(1024, H - j * 1024), min(1024, W - i * 1024)
			im[j * 1024:j * 1024 + h, i * 1024:i * 1024 + w] = t[:h, :w]
	return im


def noise(h, w, q, seed):
	g = np.random.default_rng(seed).standard_normal((h // q + 3, w // q + 3)).astype(np.float32)
	return cv2.resize(g, ((w // q + 3) * q, (h // q + 3) * q), interpolation=cv2.INTER_CUBIC)[:h, :w]


def disk(r):
	return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))


def small_gone(m, least):
	k, lab, st, _ = cv2.connectedComponentsWithStats(m, connectivity=8)
	keep = np.zeros(k, np.uint8)
	keep[1:] = st[1:, 4] >= least
	return keep[lab]


def hsh(*a):
	"""A hash of integer arrays to [0, 1)."""
	h = np.uint64(1469598103934665603)
	for x in a:
		h = (h ^ (np.asarray(x).astype(np.int64).astype(np.uint64) + np.uint64(0x9E3779B97F4A7C15))) * np.uint64(1099511628211)
		h ^= h >> np.uint64(29)
	return ((h >> np.uint64(11)) & np.uint64((1 << 53) - 1)).astype(np.float64) / float(1 << 53)


# ================================================================================================ what is where
im = picture(BASE)[CY0:CY1, CX0:CX1].copy()
H, W = im.shape[:2]
print(BATTLE, W, H)
b, g, r = (im[..., i].astype(np.int16) for i in range(3))
L = (r * 30 + g * 59 + b * 11) // 100
# --- from tools/map_land/land.py, unchanged: water, roofs, roads, trees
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
ground = ((cv2.dilate(roof0, disk(3)) == 0) & (water0 == 0)).astype(np.float32)
bg = cv2.blur(L.astype(np.float32) * ground, (61, 61)) / np.maximum(cv2.blur(ground, (61, 61)), 1e-3)
del ground
light = ((L - bg) > 10).astype(np.uint8)
road = cv2.morphologyEx(light, cv2.MORPH_OPEN, disk(4)) & (water0 == 0)
road |= cv2.morphologyEx(((L - bg) > 20).astype(np.uint8), cv2.MORPH_OPEN, np.ones((3, 3), np.uint8)) & (water0 == 0)
roadish = cv2.morphologyEx(((L - bg) > 8).astype(np.uint8), cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
road &= (L > 128).astype(np.uint8)          # the roads are pale; a roof that is lighter than its dark street is not one
k_, lab, st, _ = cv2.connectedComponentsWithStats(road, connectivity=8)
long_ = np.zeros(k_, np.uint8)
long_[1:] = np.maximum(st[1:, 2], st[1:, 3]) >= 70          # roads run far; a light patch of ground does not
road = long_[lab]
del lab, st, long_
del light, bg
tree = small_gone(cv2.morphologyEx(((g - r > 6) & (L < 112) & (L > 55)).astype(np.uint8) & (water0 == 0), cv2.MORPH_OPEN, np.ones((3, 3), np.uint8)), 25)
# railways and other ink: very dark lines that are not roofs' dark sides
dark = ((L < 45) & (water0 == 0)).astype(np.uint8)        # the rails are two thin near-black lines
k_, lab, st, _ = cv2.connectedComponentsWithStats(dark, connectivity=8)
long_ = np.zeros(k_, np.uint8)
long_[1:] = (st[1:, 4] >= 150) & (np.maximum(st[1:, 2], st[1:, 3]) > 100)          # long lines, not the dark of a tree or a roof
rail = cv2.dilate(cv2.morphologyEx(long_[lab], cv2.MORPH_CLOSE, disk(7)), disk(3))
del dark, lab, st, long_
del b, g, r
din = cv2.distanceTransform(water0, cv2.DIST_L2, 3)
core = cv2.dilate((din >= 4.5).astype(np.uint8), disk(5))
thin = water0 & (core == 0)
keep_out = cv2.dilate(road, disk(2)) | cv2.dilate(roof0, disk(2))
thin = cv2.morphologyEx(thin, cv2.MORPH_CLOSE, disk(3))
water = water0 | (cv2.dilate(thin, disk(3)) & (keep_out == 0))
water = (cv2.GaussianBlur(water.astype(np.float32), (0, 0), 1.8) > 0.5).astype(np.uint8)
water = (water & ((keep_out == 0).astype(np.uint8))) | water0
del core, thin, keep_out, L
print("masks done")

# ================================================================================================ cells and their kinds
R = M["hex"] / math.sqrt(3.0)
OX, OY = M["origin"][0] - CX0, M["origin"][1] - CY0
ROWS = M["terrain"]
KINDS = M.get("types", {})


def cell_of(x, y):
	q = (x - OX) / R
	rr_ = (y - OY) / R
	fr = rr_ * 2.0 / 3.0
	fq = q / math.sqrt(3.0) - rr_ / 3.0
	fs = -fq - fr
	rq, rr, rs = np.round(fq), np.round(fr), np.round(fs)
	dq, dr, ds = np.abs(rq - fq), np.abs(rr - fr), np.abs(rs - fs)
	a = (dq > dr) & (dq > ds)
	bb = ~a & (dr > ds)
	rq = np.where(a, -rr - rs, rq)
	rr = np.where(bb, -rq - rs, rr)
	r_ = rr.astype(np.int64)
	col = rq.astype(np.int64) + (r_ - (r_ & 1)) // 2
	return col, r_


def terrain_of(x, y):
	"""Letter of the cell's terrain under map points (arrays); '.' outside the grid."""
	col, row = cell_of(np.asarray(x, np.float64), np.asarray(y, np.float64))
	out = np.full(col.shape, ord("."), np.uint8)
	for j, line in enumerate(ROWS):
		m = row == j
		if not m.any():
			continue
		codes = np.frombuffer(line.encode(), np.uint8)
		cc = col[m]
		ok = (cc >= 0) & (cc < len(codes))
		v = np.full(cc.shape, ord("."), np.uint8)
		v[ok] = codes[cc[ok]]
		out[m] = v
	return out


q = 4
yy4, xx4 = np.mgrid[0:math.ceil(H / q), 0:math.ceil(W / q)].astype(np.float32) * q + q / 2
T4 = terrain_of(xx4, yy4)
del yy4, xx4


def T(x, y):
	return T4[np.clip((np.asarray(y) / q).astype(int), 0, T4.shape[0] - 1), np.clip((np.asarray(x) / q).astype(int), 0, T4.shape[1] - 1)]


Tfull = cv2.resize(T4, (W, H), interpolation=cv2.INTER_NEAREST)
CITY = Tfull == ord("L")
TOWN = Tfull == ord("T")
HILL = Tfull == ord("H")
# open water, beach and the concessions keep the old picture
KEEP = np.isin(Tfull, np.frombuffer(b"WBX", np.uint8))
print("cells done")
KEEP = np.isin(Tfull, np.frombuffer(b"WBN", np.uint8))
FACTORY = Tfull == ord("F")
CONCESSION = Tfull == ord("X")
del Tfull

# ================================================================================================ houses
# the houses tools/map_land/land.py found (x, y, length, depth, angle in 1/1000 rad, kind 0 tile / 1 red-brown / 2 hall)
src_houses = json.loads(git_bytes(SRC, f"{FOLDER}/map/houses.json"))["houses"]
occ = np.zeros((H, W), np.uint8)          # what is taken: houses, yards, water, roads
occ[water > 0] = 1
occ[cv2.dilate(road, disk(3)) > 0] = 1
occ[rail > 0] = 1
occ[KEEP] = 1


def footprint(x, y, l, d, a, grow=0.0):
	ca, sa = math.cos(a), math.sin(a)
	return [(x + uu * ca - vv * sa, y + uu * sa + vv * ca) for uu, vv in
		((-l / 2 - grow, -d / 2 - grow), (l / 2 + grow, -d / 2 - grow), (l / 2 + grow, d / 2 + grow), (-l / 2 - grow, d / 2 + grow))]


def fp_mask(pts):
	p = np.round(np.array(pts)).astype(np.int32)
	x_, y_ = p.min(0)
	X, Y = p.max(0)
	if x_ < 1 or y_ < 1 or X >= W - 1 or Y >= H - 1:
		return None
	m = np.zeros((Y - y_ + 1, X - x_ + 1), np.uint8)
	cv2.fillPoly(m, [p - (x_, y_)], 1)
	return x_, y_, m


def free(pts, most=0.0):
	f = fp_mask(pts)
	if f is None:
		return False
	x_, y_, m = f
	return occ[y_:y_ + m.shape[0], x_:x_ + m.shape[1]][m > 0].mean() <= most


def take(pts, v=2):
	f = fp_mask(pts)
	if f is None:
		return
	x_, y_, m = f
	sub = occ[y_:y_ + m.shape[0], x_:x_ + m.shape[1]]
	sub[m > 0] = np.maximum(sub[m > 0], v)


def upright(a):
	"""The same house turned so that its front (the long side drawn with the wall) faces down the screen."""
	a = (a + math.pi) % (2 * math.pi) - math.pi
	if a > math.pi / 2:
		a -= math.pi
	elif a <= -math.pi / 2:
		a += math.pi
	return a


houses = []            # dicts: x y l d a kind sprite
yards = []
for h in src_houses:
	x, y, l, d, a1000, kind = h[:6]
	x, y = x - CX0, y - CY0
	if not (0 <= x < W and 0 <= y < H):
		continue
	a = upright(a1000 / 1000.0)
	xi, yi = int(min(max(x, 0), W - 1)), int(min(max(y, 0), H - 1))
	if rail[yi, xi] or water[yi, xi]:
		continue
	if KEEP[yi, xi]:
		continue
	houses.append({"x": float(x), "y": float(y), "l": float(l), "d": float(d), "a": a, "kind": int(kind)})
print("houses from before", len(houses))

URBAN = CITY | FACTORY | CONCESSION
# in the city of the first battle the cells of the big streets are city too where the old map had many houses
if BATTLE == "shanghai_1937":
	cnt = {}
	for h in houses:
		cc_, rr_ = cell_of(np.array([h["x"]]), np.array([h["y"]]))
		cnt[(int(cc_[0]), int(rr_[0]))] = cnt.get((int(cc_[0]), int(rr_[0])), 0) + 1
	yy_, xx_ = np.mgrid[0:H:q, 0:W:q]
	cc_, rr_ = cell_of(xx_ + q / 2.0, yy_ + q / 2.0)
	busy = np.zeros(cc_.shape, bool)
	for (a_, b_), n_ in cnt.items():
		if n_ >= 45:
			busy |= (cc_ == a_) & (rr_ == b_)
	busy &= (T4[:busy.shape[0], :busy.shape[1]] == ord("R"))
	URBAN |= cv2.resize(busy.astype(np.uint8), (W, H), interpolation=cv2.INTER_NEAREST) > 0
	del yy_, xx_, cc_, rr_, busy
old_houses = list(houses)
# the city is built anew in rows along its streets; its halls and factories stay where they were
houses = [h for h in houses if h["kind"] == 2 or not URBAN[int(min(h["y"], H - 1)), int(min(h["x"], W - 1))]]
road_far = cv2.distanceTransform((road == 0).astype(np.uint8), cv2.DIST_L2, 3)
kept_ = []
for h in houses:            # the old ones take their place first; one that lies over another is left out
	fp = footprint(h["x"], h["y"], h["l"], h["d"], h["a"], 0.0)
	f_ = fp_mask(fp)
	if f_ is None:
		continue
	x_, y_, m_ = f_
	if (occ[y_:y_ + m_.shape[0], x_:x_ + m_.shape[1]][m_ > 0] == 2).mean() > 0.08:
		continue
	kept_.append(h)
	take(footprint(h["x"], h["y"], h["l"], h["d"], h["a"], 1.0))
print("houses over others left out", len(houses) - len(kept_))
houses = kept_

# the direction of the rows nearby: from the houses around (an angle modulo half a turn)
oc = np.zeros(T4.shape, np.float32)
os_ = np.zeros(T4.shape, np.float32)
for h in old_houses:
	j, i = min(int(h["y"] / q), T4.shape[0] - 1), min(int(h["x"] / q), T4.shape[1] - 1)
	oc[j, i] += math.cos(2 * h["a"]) * h["l"]
	os_[j, i] += math.sin(2 * h["a"]) * h["l"]
oc = cv2.GaussianBlur(oc, (0, 0), 30)
os_ = cv2.GaussianBlur(os_, (0, 0), 30)
ROW_ANGLE = 0.5 * np.arctan2(os_, oc)
del oc, os_


def row_angle(x, y):
	return float(ROW_ANGLE[min(int(y / q), T4.shape[0] - 1), min(int(x / q), T4.shape[1] - 1)])


# the direction of the streets nearby (an angle modulo half a turn), for the rows of the city
r4 = cv2.GaussianBlur(cv2.resize(road, (T4.shape[1], T4.shape[0]), interpolation=cv2.INTER_AREA).astype(np.float32), (0, 0), 1.5)
gx4 = cv2.Sobel(r4, cv2.CV_32F, 1, 0, ksize=3)
gy4 = cv2.Sobel(r4, cv2.CV_32F, 0, 1, ksize=3)
jxx, jyy, jxy = (cv2.GaussianBlur(a_, (0, 0), 14) for a_ in (gx4 * gx4, gy4 * gy4, gx4 * gy4))
STREET_ANGLE = 0.5 * np.arctan2(2 * jxy, jxx - jyy) + math.pi / 2
del r4, gx4, gy4, jxx, jyy, jxy


def street_angle(x, y):
	return float(STREET_ANGLE[min(int(y / q), T4.shape[0] - 1), min(int(x / q), T4.shape[1] - 1)])


def infill(cells_mask, near_only, keep_share, city=False):
	"""Rows of houses with lanes between them wherever the town or city has free ground. In the city the rows run along
	the streets, the houses of a row stand wall to wall and share a roof colour, and every few rows a wider lane."""
	n0 = len(houses)
	ys, xs = np.nonzero(cells_mask[::q, ::q])
	if len(xs) == 0:
		return
	near = None
	if near_only:
		near = np.zeros((H // 8 + 1, W // 8 + 1), np.uint8)
		for h in houses:
			near[int(h["y"] / 8), int(h["x"] / 8)] = 1
		near = cv2.dilate(near, disk(5))
	cols, rows_ = cell_of(xs * q + q / 2.0, ys * q + q / 2.0)
	cells = sorted(set(zip(cols.tolist(), rows_.tolist())))
	for cc, rr in cells:
		cx = OX + M["hex"] * (cc + 0.5 * (rr & 1))
		cy = OY + R * 1.5 * rr
		a = row_angle(cx, cy)
		if city:           # the houses of the city face south: rows run east and west, more or less
			a = (a + math.pi / 4) % (math.pi / 2) - math.pi / 4
		ca, sa = math.cos(a), math.sin(a)
		pitch = rng.uniform(22.5, 25.5)
		v = -R
		row = 0
		while v < R:
			row += 1
			if row % rng.randint(4, 6) == 0:       # now and then a wider lane
				v += 6
			d = rng.uniform(17.5, 20.5)
			if city:
				pitch = d + rng.uniform(3.5, 5.0)
			u = -R + rng.uniform(0, 10)
			row_kind = 1 if rng.random() < 0.3 else 0
			row_two = rng.random() < 0.35
			while u < R:
				l = rng.choice([16, 18, 20, 22, 24, 26, 28, 30, 34]) * rng.uniform(0.95, 1.05)
				x, y = cx + (u + l / 2) * ca - v * sa, cy + (u + l / 2) * sa + v * ca
				u += l + ((0 if rng.random() < 0.85 else rng.uniform(3, 6)) if city else (0 if rng.random() < 0.55 else rng.uniform(1.5, 4)))
				if not (0 < x < W and 0 < y < H) or not cells_mask[int(y), int(x)]:
					continue
				if near is not None and not near[int(y / 8), int(x / 8)]:
					continue
				if rng.random() > keep_share:
					continue
				if city:
					fp = footprint(x, y, l - 1.0, d + 1.0, a, 0.0)
					if free(fp, 0.03):
						houses.append({"x": x, "y": y, "l": l, "d": d, "a": a, "kind": row_kind if rng.random() < 0.9 else 1 - row_kind, "new": True, "two": row_two})
						take(footprint(x, y, l - 0.8, d, a, 0.0))
					continue
				fp = footprint(x, y, l, d, a, 1.2)
				if free(fp):
					houses.append({"x": x, "y": y, "l": l, "d": d, "a": a, "kind": 1 if rng.random() < 0.4 else 0, "new": True})
					take(fp)
			v += pitch
	print("infill", len(houses) - n0)


infill(URBAN, False, 0.97, city=True)
infill(URBAN, False, 0.9, city=True)          # a second pass, the rows laid a little differently, fills the gaps
infill(TOWN, True, 0.7)

# what each house is drawn as: its sprite, a little difference in depth and turn
for h in houses:
	x, y = h["x"], h["y"]
	xi, yi = int(min(max(x, 0), W - 1)), int(min(max(y, 0), H - 1))
	urban, town = bool(URBAN[yi, xi]), bool(TOWN[yi, xi])
	street = road_far[yi, xi] < 20
	if h["kind"] == 2:
		L_ = min((48, 72, 100), key=lambda v: abs(v - h["l"]))
		h["sprite"] = f"{'factory' if urban or FACTORY[yi, xi] or BATTLE == 'shanghai_1937' else 'hall'}_{L_}"
		continue
	L_ = min((16, 24, 32, 40), key=lambda v: abs(v - h["l"]))
	k = rng.random()
	if (urban or town) and street and k < (0.6 if urban else 0.75):
		h["sprite"] = f"shop_{L_}_0"
	elif urban and h.get("new"):
		h["sprite"] = f"{'rowred' if h['kind'] == 1 else 'row'}_{L_}_{1 if h.get('two') else 0}"
	elif h["kind"] == 1:
		h["sprite"] = f"red_{L_}_{rng.randint(0, 1)}"
	else:
		h["sprite"] = f"house_{L_}_{rng.randint(0, 3)}"
	if not h.get("new"):
		h["d"] *= rng.uniform(0.86, 1.04)
		h["a"] += rng.uniform(-0.035, 0.035)
		h["x"] += rng.uniform(-1, 1)
		h["y"] += rng.uniform(-1, 1)

# walled yards in front of village houses where the ground is free
for h in houses:
	if h["kind"] == 2 or h["sprite"].startswith(("shop", "two")):
		continue
	xi, yi = int(h["x"]), int(h["y"])
	if URBAN[yi, xi] or rng.random() > (0.2 if TOWN[yi, xi] else 0.42):
		continue
	yd = rng.uniform(9, 13)
	l = h["l"] * rng.uniform(0.85, 1.0)
	vv = h["d"] / 2 + h["d"] * 0.26 + yd / 2 + 0.6
	ca, sa = math.cos(h["a"]), math.sin(h["a"])
	x, y = h["x"] - vv * sa, h["y"] + vv * ca
	fp = footprint(x, y, l, yd, h["a"], 0.5)
	if free(fp):
		L_ = min((16, 24, 32, 40), key=lambda v: abs(v - l))
		yards.append({"x": x, "y": y, "l": l, "d": yd, "a": h["a"], "sprite": f"yard_{L_}_{rng.randint(0, 1)}"})
		take(fp)
print("houses", len(houses), "yards", len(yards))

# temples where the map names one
temples = []
for p in M["places"]:
	if not any(ch in p["name"] for ch in "庙寺"):
		continue
	cc, rr = p["cell"]
	cx, cy = OX + M["hex"] * (cc + 0.5 * (rr & 1)), OY + R * 1.5 * rr
	best = None
	for k in range(400):
		ang, dist = rng.uniform(0, 2 * math.pi), 10 + k * 0.35
		x, y = cx + math.cos(ang) * dist, cy + math.sin(ang) * dist
		fp = footprint(x, y, 54, 54, 0, 2)
		if free(fp, 0.02):
			best = (x, y)
			break
	if best:
		temples.append({"x": best[0], "y": best[1], "name": p["name"]})
		take(footprint(best[0], best[1], 54, 54, 0, 2))
print("temples", [t["name"] for t in temples])

# ================================================================================================ village ground, ponds
S = np.zeros((H, W), np.uint8)
for h in houses:
	cv2.fillPoly(S, [np.round(np.array(footprint(h["x"], h["y"], h["l"], h["d"] * 1.3, h["a"], 7))).astype(np.int32)], 1)
for y_ in yards:
	cv2.fillPoly(S, [np.round(np.array(footprint(y_["x"], y_["y"], y_["l"], y_["d"], y_["a"], 4))).astype(np.int32)], 1)
for t in temples:
	cv2.fillPoly(S, [np.round(np.array(footprint(t["x"], t["y"], 60, 60, 0, 4))).astype(np.int32)], 1)
Sb_ = cv2.GaussianBlur(S.astype(np.float32), (0, 0), 6)
S = ((Sb_ + noise(H, W, 24, 31) * 0.1 > 0.32) & (Sb_ > 0.12)).astype(np.uint8)
del Sb_
S[URBAN] = 1
S[KEEP] = 0
S &= (water == 0).astype(np.uint8)

ponds = 0
k_, lab, st, cent = cv2.connectedComponentsWithStats(S, connectivity=8)
ring_ok = (cv2.dilate(S, disk(14)) > 0) & (cv2.dilate(S, disk(3)) == 0)
for i in range(1, k_):
	x_, y_, w_, h_, area = st[i]
	if area < 2500 or rng.random() > 0.55 or URBAN[int(cent[i][1]), int(cent[i][0])]:
		continue
	sub = ring_ok[max(0, y_ - 20):y_ + h_ + 20, max(0, x_ - 20):x_ + w_ + 20]
	py, px = np.nonzero(sub)
	if len(px) == 0:
		continue
	for tries in range(6):
		k = rng.randrange(len(px))
		x, y = px[k] + max(0, x_ - 20), py[k] + max(0, y_ - 20)
		rad = rng.uniform(7, 15)
		pts = [(x + math.cos(t) * rad * rng.uniform(0.7, 1.15) * 1.3, y + math.sin(t) * rad * rng.uniform(0.7, 1.15)) for t in np.linspace(0, 2 * math.pi, 11)[:-1]]
		box = footprint(x, y, rad * 3.2, rad * 2.4, 0, 3)
		if free(box) and not KEEP[int(y), int(x)]:
			p = np.round(np.array(pts)).astype(np.int32)
			cv2.fillPoly(water, [p], 1)
			take(box, 1)
			ponds += 1
			break
del lab
print("ponds", ponds)

# ================================================================================================ water, from land.py
f = im.astype(np.float32)
din = cv2.distanceTransform(water, cv2.DIST_L2, 3)
dout = cv2.distanceTransform(1 - water, cv2.DIST_L2, 3)
wide = cv2.dilate(din, disk(9))
creek = water0.astype(bool) & (din < 4)
mean = f[creek].mean(0) if creek.any() else np.array([92, 93, 77], np.float32)
grain = noise(H, W, 7, 1) * 0.035 + noise(H, W, 40, 2) * 0.03
new = (water > 0) & (water0 == 0)
f[new] = mean * (1 + grain[new, None])
wm = water > 0
e = np.clip(1 - (din - 1) / 4, 0, 1)[wm, None]
d = np.clip((din - 2.5) / 12, 0, 1)[wm, None]
d2 = np.clip((din - 20) / 160, 0, 1)[wm, None]
shallow = np.array([78, 104, 104], np.float32)
fw = f[wm]
fw = fw * (1 - 0.42 * e) + shallow * 0.42 * e
fw *= (1 - 0.2 * d) * (1 - 0.14 * d2)
fw[:, 0] *= (1 + 0.04 * d[:, 0])
f[wm] = fw
del fw, e, d, d2, grain, new, creek
f = np.clip(f, 0, 255).astype(np.uint8)          # the old picture with its water as drawn; kept small
del im
print("water done")

# ================================================================================================ fields
# crops of the season (RGB, texture): August green rice and cotton; September rice in ear; October ripe and cut rice,
# cotton being picked; November stubble, ploughed land and young wheat. Weights: how much of the land.
CROPS = {
	"rice": ((112, 134, 78), "rice"), "flood": ((106, 130, 92), "flood"), "ear": ((140, 146, 84), "rice"),
	"ripe": ((178, 156, 92), "ripe"), "stubble": ((176, 160, 118), "stubble"), "cotton": ((128, 138, 92), "cotton"),
	"cotton_late": ((148, 132, 100), "cotton"), "beans": ((100, 124, 72), "beans"), "veg": ((92, 116, 68), "veg"),
	"fallow": ((150, 128, 96), "fallow"), "wheat": ((138, 144, 96), "wheat"), "grass": ((136, 138, 98), "grass"),
	"mulberry": ((126, 134, 90), "grass"),
}
SEASONS = {
	"aug": {"rice": 30, "flood": 12, "cotton": 26, "beans": 11, "veg": 8, "fallow": 4, "grass": 5, "mulberry": 2},
	"sep": {"ear": 34, "rice": 6, "cotton": 27, "beans": 11, "veg": 9, "fallow": 4, "grass": 5, "mulberry": 2},
	"oct": {"ripe": 30, "stubble": 15, "cotton_late": 22, "veg": 8, "fallow": 12, "wheat": 4, "grass": 5, "mulberry": 2},
	"nov": {"stubble": 34, "fallow": 22, "wheat": 18, "veg": 10, "ripe": 4, "grass": 8, "mulberry": 2},
}[SEASON]
CROP_NAMES = list(SEASONS)
CROP_CUM = np.cumsum([SEASONS[k] for k in CROP_NAMES]) / sum(SEASONS.values())
CROP_RGB = np.array([CROPS[k][0] for k in CROP_NAMES], np.float32) * 0.78 + np.array([150, 146, 118], np.float32) * 0.22
CROP_TEX = [CROPS[k][1] for k in CROP_NAMES]
MULBERRY = CROP_NAMES.index("mulberry")

# which way the strips run: away from the nearest water (the fields lie at right angles to the creeks)
w4 = cv2.resize(water, (T4.shape[1], T4.shape[0]), interpolation=cv2.INTER_AREA)
d4 = cv2.GaussianBlur(cv2.distanceTransform((w4 == 0).astype(np.uint8), cv2.DIST_L2, 3), (0, 0), 6)
gx4 = cv2.Sobel(d4, cv2.CV_32F, 1, 0, ksize=5)
gy4 = cv2.Sobel(d4, cv2.CV_32F, 0, 1, ksize=5)
FLOW = np.arctan2(gy4, gx4)
FLOW_OK = (np.hypot(gx4, gy4) > 0.5) & (d4 < 70)
del w4, gx4, gy4

G = 170.0 * FIELD


def seed(i, j):
	return ((i + 0.5 + (hsh(i, j, 1) - 0.5) * 0.76) * G, (j + 0.5 + (hsh(i, j, 2) - 0.5) * 0.76) * G)


def block_angle(i, j):
	sx, sy = seed(i, j)
	jj = np.clip((sy / q).astype(int), 0, T4.shape[0] - 1)
	ii = np.clip((sx / q).astype(int), 0, T4.shape[1] - 1)
	near = FLOW_OK[jj, ii]
	a = np.where(near, FLOW[jj, ii], ROW_ANGLE[jj, ii] + math.pi / 2)
	return a + (hsh(i, j, 3) - 0.5) * 0.16


def fields(y0, y1):
	"""The fields in rows y0..y1: colour (float RGB), crop index, ridge and path strength (0..1) for the relief."""
	h = y1 - y0
	ys, xs = np.mgrid[y0:y1, 0:W].astype(np.float32)
	gi, gj = np.floor(xs / G).astype(np.int64), np.floor(ys / G).astype(np.int64)
	best = np.full((h, W), 1e9, np.float32)
	second = np.full((h, W), 1e9, np.float32)
	bi = np.zeros((h, W), np.int64)
	bj = np.zeros((h, W), np.int64)
	# the nearest seed and the distance to the border with the next one
	cand = []
	for di in (-1, 0, 1):
		for dj in (-1, 0, 1):
			ci, cj = gi + di, gj + dj
			sx, sy = seed(ci, cj)
			cand.append((ci, cj, sx.astype(np.float32), sy.astype(np.float32)))
	for ci, cj, sx, sy in cand:
		dd = (xs - sx) ** 2 + (ys - sy) ** 2
		closer = dd < best
		second = np.where(closer, best, np.minimum(second, dd))
		best = np.where(closer, dd, best)
		bi = np.where(closer, ci, bi)
		bj = np.where(closer, cj, bj)
	# distance to the bisector between the nearest and the second nearest: (d2^2 - d1^2) / (2 |s2 - s1|), about
	edge = (np.sqrt(second) - np.sqrt(best)) * 0.5
	del second, best, cand
	sx, sy = seed(bi, bj)
	ang = block_angle(bi, bj)
	ca, sa = np.cos(ang).astype(np.float32), np.sin(ang).astype(np.float32)
	u = (xs - sx) * ca + (ys - sy) * sa
	v = -(xs - sx) * sa + (ys - sy) * ca
	del xs, ys, ca, sa
	wid = (13 + hsh(bi, bj, 4) * 10).astype(np.float32) * FIELD
	k = np.floor(v / wid)
	fv = v / wid - k
	seg = ((50 + hsh(bi, bj, k, 5) * 90) * FIELD).astype(np.float32)
	uo = u + (hsh(bi, bj, k, 6) * 80).astype(np.float32)
	jx = np.floor(uo / seg)
	fu = uo / seg - jx
	ridge_d = np.minimum(np.minimum(fv, 1 - fv) * wid, np.minimum(fu, 1 - fu) * seg)
	# crops: most of a block alike, some strips different
	hb = hsh(bi, bj, 7)
	hp = hsh(bi, bj, k, jx, 8)
	pick = np.where(hp < 0.62, hb, hsh(bi, bj, k, jx, 9))
	crop = np.searchsorted(CROP_CUM, pick).clip(0, len(CROP_NAMES) - 1)
	col = CROP_RGB[crop].copy()
	tone = (hsh(bi, bj, k, jx, 10) - 0.5).astype(np.float32)
	col *= (1 + tone * 0.1)[..., None]
	col[..., 0] *= (1 + (hsh(bi, bj, k, jx, 11) - 0.5) * 0.06).astype(np.float32)
	# the texture of each crop: rows along the strip, speckle, furrows
	px = (hsh(np.floor(u * 1.3).astype(np.int64), np.floor(v * 1.3).astype(np.int64), 12).astype(np.float32) - 0.5) * 0.6       # weak: fine noise costs download size
	tex = np.zeros((h, W), np.float32)
	for ci, name in enumerate(CROP_NAMES):
		m = crop == ci
		if not m.any():
			continue
		t = CROP_TEX[ci]
		vv, uu, pp = v[m], u[m], px[m]
		if t in ("rice", "flood"):
			tex[m] = np.sin(vv * 2.3) * 0.05 + pp * 0.08
		elif t == "ripe":
			tex[m] = np.sin(vv * 2.0) * 0.04 + pp * 0.09
		elif t == "stubble":
			tex[m] = np.sin(vv * 2.1) * 0.08 + pp * 0.1
		elif t == "cotton":
			tex[m] = np.sin(vv * 1.9) * 0.08 + pp * 0.1
		elif t == "beans":
			tex[m] = np.sin(vv * 1.7) * 0.12 + np.sin(uu * 1.9) * 0.05 + pp * 0.08
		elif t == "veg":
			tex[m] = np.sin(vv * 1.4) * 0.16 + pp * 0.07
		elif t == "fallow":
			tex[m] = np.sin(vv * 1.6) * 0.1 + pp * 0.12
		elif t == "wheat":
			tex[m] = np.sin(vv * 2.4) * 0.1 + pp * 0.06
		else:
			tex[m] = pp * 0.12
	col *= (1 + tex)[..., None]
	# cotton bolls and the white of picked cotton; stubble's dark straw ends
	cot = np.isin(crop, [i for i, t in enumerate(CROP_TEX) if t == "cotton"])
	boll = cot & (px > 0.6 * {"aug": 0.488, "sep": 0.484, "oct": 0.465}.get(SEASON, 0.5))
	col[boll] = col[boll] * 0.35 + np.array([232, 230, 220], np.float32) * 0.65
	# the flooded paddies of August show the sky between the plants
	fl = crop == CROP_NAMES.index("flood") if "flood" in CROP_NAMES else np.zeros((h, W), bool)
	col[fl] = col[fl] * 0.82 + np.array([150, 170, 168], np.float32) * 0.18
	# ridges between the strips and paths along the borders of the blocks
	ridge = np.clip(1.25 - ridge_d / 0.9, 0, 1)
	# a block border is a path where both blocks agree on it (the sum and the product of the two blocks are the same
	# from either side), otherwise a ridge like the others
	nb = (hsh(bi, bj, 15) < 0.3)
	path = (np.clip(1.0 + (2.3 - edge) / 0.8, 0, 1) * nb).astype(np.float32)
	ridge = np.maximum(ridge, np.clip(1.25 - edge / 0.9, 0, 1))
	del edge, nb
	return col, crop.astype(np.uint8), ridge.astype(np.float32), path


EARTH = np.array([170, 156, 120], np.float32)
RIDGE = np.array([164, 154, 112], np.float32)
PATH = np.array([186, 172, 134], np.float32)
URB = np.array([128, 122, 108], np.float32)

# ================================================================================================ the ground
Sb = cv2.GaussianBlur(S.astype(np.float32), (0, 0), 2.0)
crop_map = np.zeros((H, W), np.uint8)
out = np.zeros((H, W, 3), np.float32)
height = np.zeros((H, W), np.float32)
lo_n = noise(H, W, 160, 41) * 0.045 + noise(H, W, 45, 42) * 0.03
warm = noise(H, W, 220, 43)
earth_n = noise(H, W, 6, 44) * 0.05 + noise(H, W, 18, 45) * 0.05
BAND = 512
for y0 in range(0, H, BAND):
	y1 = min(H, y0 + BAND)
	col, crop, ridge, path = fields(y0, y1)
	col = col[..., ::-1]                                 # to BGR like the rest
	rid = RIDGE[::-1] * (1 + earth_n[y0:y1, :, None] * 1.5)
	col = col * (1 - ridge[..., None] * 0.5) + rid * ridge[..., None] * 0.5
	pth = path
	col = col * (1 - pth[..., None]) + PATH[::-1] * (1 + earth_n[y0:y1, :, None]) * pth[..., None]
	sb = Sb[y0:y1, :, None]
	ground = EARTH[::-1] * (1 + earth_n[y0:y1, :, None] * 1.4)
	ground = np.where(URBAN[y0:y1, :, None], URB[::-1] * (1 + earth_n[y0:y1, :, None]), ground)
	col = col * (1 - sb) + ground * sb
	out[y0:y1] = col
	crop_map[y0:y1] = np.where(S[y0:y1] > 0, 255, crop)
	height[y0:y1] = ridge * 0.8 + pth * 0.5 * (1 - sb[..., 0])
	print("fields", y1, "/", H, end="\r")
print()
del Sb, earth_n
# the light over the land: soft broad differences, warmer and cooler stretches
out *= (1 + lo_n)[..., None]
out[..., 2] *= (1 + warm * 0.025)
out[..., 0] *= (1 - warm * 0.02)
del lo_n, warm

# what keeps the old picture: open water, beaches, the concessions, parks; the roads with their edges; railways;
# where roads cross the water (bridges)
roads_keep = cv2.dilate(road, disk(2)) > 0
bridge = (dout < 12) & (road_far < 7) & (water == 0)
for m in (roads_keep, rail > 0, bridge, KEEP):
	out[m] = f[m]
if not full and len(sys.argv) > 7:      # to look at what keeps the old picture
	dbg = np.dstack([roads_keep, rail > 0, bridge]).astype(np.uint8) * 255
	cv2.imwrite(sys.argv[7], dbg[Y0 - CY0:Y0 - CY0 + HH, X0 - CX0:X0 - CX0 + WW])
out[water > 0] = f[water > 0]
del roads_keep, bridge

# banks: darker wet earth along all water and an ink line at the waterline (as in land.py)
bw = np.clip(3.2 + wide * 0.45, 4, 9) * (1 + noise(H, W, 23, 3) * 0.22)
bank = np.clip(1 - dout / bw, 0, 1) ** 1.25 * (water == 0)
shield = cv2.dilate(road, disk(3)) | rail
bank *= (shield == 0)
bank *= np.clip(0.85 + noise(H, W, 11, 4) * 0.25, 0.4, 1.2)
earth = np.array([62, 92, 104], np.float32)
bm = bank > 0.01
out[bm] = out[bm] * (1 - 0.5 * bank[bm, None]) + earth * 0.5 * bank[bm, None]
ink = (dout > 0) & (dout <= 1.6) & (shield == 0)
out[ink] = out[ink] * 0.5 + np.array([38, 46, 52], np.float32) * 0.5
height -= bank * 0.5
del bank, bm, ink, bw, wide

# relief: everything raised is lit on the side toward the light (upper left) and dark on the other
hb = cv2.GaussianBlur(height, (0, 0), 0.7)
shade = hb - np.roll(np.roll(hb, 1, 0), 1, 1)
shade[KEEP | (water > 0)] = 0
out *= (1 + np.clip(shade, -1, 1) * 0.3)[..., None]
del hb, shade, height
print("ground done")

# ================================================================================================ trees, bamboo, graves ...
ATLAS = json.load(open("assets/map_art/atlas.json"))["sprites"]
things = {"low": [], "trees": []}       # (sprite, x, y, angle, scale x, scale y, tint rgba)
spots = []                              # trees so far, to keep them apart: a coarse grid of what is taken
tgrid = np.zeros((H // 4 + 1, W // 4 + 1), np.uint8)


def room(x, y, r):
	j0, j1 = max(0, int((y - r) / 4)), int((y + r) / 4) + 1
	i0, i1 = max(0, int((x - r) / 4)), int((x + r) / 4) + 1
	return tgrid[j0:j1, i0:i1].sum() == 0


def plant(name, x, y, scale, tint=(1, 1, 1, 1), gap=0.6, layer="trees", angle=0.0):
	r = ATLAS[name]["f"][0] * 0.5 * scale
	if not (2 < x < W - 2 and 2 < y < H - 2):
		return False
	if gap > 0 and not room(x, y, r * gap):
		return False
	things[layer].append((name, x, y, angle, scale, scale, tint))
	cv2.circle(tgrid, (int(x / 4), int(y / 4)), max(1, int(r * 0.7 / 4)), 1, -1)
	return True


def autumn(k):
	if SEASON == "oct":
		return (1.06, 1.0, 0.86, 1) if k < 0.3 else (1, 1, 1, 1)
	if SEASON == "nov":
		return (1.14, 0.98, 0.78, 1) if k < 0.45 else (1.04, 1.0, 0.9, 1)
	return (1, 1, 1, 1)


house_m = (occ == 2)
near_vil = cv2.distanceTransform((S == 0).astype(np.uint8), cv2.DIST_L2, 3)
# the trees of the old picture, where they stood
k_, lab, st, cent = cv2.connectedComponentsWithStats(tree, connectivity=8)
del lab
for i in range(1, k_):
	x, y = cent[i]
	area = st[i, 4]
	if water[int(y), int(x)] or rail[int(y), int(x)]:
		continue
	n = max(1, int(area / 400))         # a big blob was a wood: several trees
	for t_ in range(n):
		xx = x + (rng.uniform(-0.5, 0.5) * st[i, 2] if n > 1 else 0)
		yy = y + (rng.uniform(-0.5, 0.5) * st[i, 3] if n > 1 else 0)
		if not (0 < xx < W and 0 < yy < H):
			continue
		if house_m[int(yy), int(xx)]:
			continue
		r = math.sqrt(min(area, 400) / math.pi)
		k = rng.random()
		if HILL[int(yy), int(xx)]:
			name = f"cypress_{rng.randint(0, 1)}" if k < 0.35 else f"tree_{rng.randint(0, 4)}"
		elif dout[int(yy), int(xx)] < 9 and k < 0.5:
			name = f"willow_{rng.randint(0, 2)}"
		elif near_vil[int(yy), int(xx)] < 30 and k < 0.45:
			name = f"bamboo_{rng.randint(0, 4)}"
		else:
			name = f"tree_{rng.randint(0, 4)}"
		plant(name, xx, yy, float(np.clip(r / 9.5, 0.65, 1.25)) * rng.uniform(0.9, 1.1), autumn(rng.random()) if name.startswith("tree") else (1, 1, 1, 1), gap=0.5)
print("old trees", len(things["trees"]))

# bamboo groves behind the villages (mostly on their north side) and trees between the houses
k_, lab, st, cent = cv2.connectedComponentsWithStats(S, connectivity=8)
groves = trees_in = 0
for i in range(1, k_):
	x_, y_, w_, h_, area = st[i]
	if area < 600:
		continue
	cx, cy = cent[i]
	if URBAN[int(cy), int(cx)]:
		continue
	sub_lab = lab[y_:y_ + h_, x_:x_ + w_] == i
	n_h = max(1, int(area / 2500))
	pad = 12
	big = np.zeros((h_ + pad * 2, w_ + pad * 2), np.uint8)
	big[pad:pad + h_, pad:pad + w_] = sub_lab
	outer = (cv2.dilate(big, disk(10)) > 0) & (cv2.dilate(big, disk(2)) == 0)
	py, px = np.nonzero(outer)
	if len(px) == 0:
		continue
	px = px + x_ - pad
	py = py + y_ - pad
	north = (cy - py) / max(1.0, h_ / 2)          # > 0 on the north side
	wts = np.clip(0.25 + north, 0.05, 1.5)
	wts = wts / wts.sum()
	for c_ in range(max(1, int(n_h * 0.9))):
		k = nrng.choice(len(px), p=wts)
		gx_, gy_ = float(px[k]), float(py[k])
		for b_ in range(rng.randint(3, 8)):
			x, y = gx_ + rng.uniform(-11, 11), gy_ + rng.uniform(-9, 9)
			if 0 < x < W and 0 < y < H and occ[int(y), int(x)] == 0 and not KEEP[int(y), int(x)]:
				if plant(f"bamboo_{rng.randint(0, 4)}", x, y, rng.uniform(0.6, 0.95), gap=0.55):
					groves += 1
	# single trees in the gaps of the village
	gy, gx = np.nonzero(sub_lab & (occ[y_:y_ + h_, x_:x_ + w_] == 0))
	if len(gx):
		for t_ in range(max(1, int(area / 3500))):
			k = rng.randrange(len(gx))
			x, y = gx[k] + x_, gy[k] + y_
			name = f"tree_{rng.randint(0, 4)}" if rng.random() < 0.8 else f"cypress_{rng.randint(0, 1)}"
			if plant(name, x, y, rng.uniform(0.7, 1.05), autumn(rng.random()) if name.startswith("tree") else (1, 1, 1, 1), gap=0.6):
				trees_in += 1
del lab
print("bamboo", groves, "village trees", trees_in)

# willows along the banks, more of them near the villages
wy, wx = np.nonzero((dout > 3.5) & (dout < 8) & (occ == 0) & (road_far > 6) & (rail == 0) & ~KEEP)
willows = 0
for k in nrng.permutation(len(wx))[: len(wx) // 5]:
	x, y = float(wx[k]), float(wy[k])
	if rng.random() > (0.016 if near_vil[wy[k], wx[k]] < 60 else 0.0025):
		continue
	if plant(f"willow_{rng.randint(0, 2)}", x, y, rng.uniform(0.8, 1.15), gap=2.2):
		willows += 1
print("willows", willows)

# mulberry plots: low round bushes in rows
my, mx = np.nonzero((crop_map[::8, ::8] == MULBERRY) & (occ[::8, ::8] == 0) & (dout[::8, ::8] > 4) & (near_vil[::8, ::8] < 150))
mul = 0
for y, x in zip(my * 8, mx * 8):
	if rng.random() < 0.85 and plant(f"mulberry_{rng.randint(0, 2)}", x + rng.uniform(-1, 1), y + rng.uniform(-1, 1), rng.uniform(0.85, 1.1), gap=0.0, layer="low"):
		mul += 1
print("mulberry", mul)

# grave mounds in the fields not far from the villages, now and then a cypress beside them
fy_, fx_ = np.nonzero((crop_map[::5, ::5] < 255) & (occ[::5, ::5] == 0) & (near_vil[::5, ::5] > 25) & (near_vil[::5, ::5] < 160) & (dout[::5, ::5] > 6))
graves = 0
n_clusters = int(len(fx_) / 2200)
for c_ in range(n_clusters):
	k = rng.randrange(len(fx_))
	cx, cy = fx_[k] * 5.0, fy_[k] * 5.0
	for g_ in range(rng.randint(2, 6)):
		x, y = cx + rng.uniform(-9, 9), cy + rng.uniform(-7, 7)
		if 0 <= x < W and 0 <= y < H and occ[int(y), int(x)] == 0 and plant(f"grave_{rng.randint(0, 2)}", x, y, rng.uniform(0.8, 1.15), gap=0.9, layer="low"):
			graves += 1
	if rng.random() < 0.45:
		plant(f"cypress_{rng.randint(0, 1)}", cx + rng.uniform(-10, 10), cy - rng.uniform(6, 12), rng.uniform(0.8, 1.0), gap=0.6)
print("graves", graves)

# haystacks by the villages and, after the harvest, in the cut fields
HAY = {"aug": 0.05, "sep": 0.08, "oct": 0.3, "nov": 0.45}[SEASON]
hy, hx = np.nonzero((near_vil[::4, ::4] > 2) & (near_vil[::4, ::4] < 22) & (occ[::4, ::4] == 0) & (dout[::4, ::4] > 5))
hay = 0
for k in nrng.permutation(len(hx))[: int(len(hx) * HAY * 0.02)]:
	x, y = hx[k] * 4.0, hy[k] * 4.0
	for g_ in range(rng.randint(1, 3)):
		if plant(f"hay_{rng.randint(0, 2)}", x + rng.uniform(-5, 5), y + rng.uniform(-4, 4), rng.uniform(0.85, 1.15), gap=0.8, layer="low"):
			hay += 1
if SEASON in ("oct", "nov"):
	cut = [CROP_NAMES.index(c) for c in ("stubble", "ripe") if c in CROP_NAMES]
	sy_, sx_ = np.nonzero(np.isin(crop_map[::9, ::9], cut) & (occ[::9, ::9] == 0) & (dout[::9, ::9] > 5))
	for k in nrng.permutation(len(sx_))[: int(len(sx_) * (0.012 if SEASON == "oct" else 0.02))]:
		if plant(f"hay_{rng.randint(0, 2)}", sx_[k] * 9.0, sy_[k] * 9.0, rng.uniform(0.7, 0.95), gap=0.8, layer="low"):
			hay += 1
print("haystacks", hay)

# boats moored on the creeks near the villages, lying along the water
by, bx = np.nonzero((din[::3, ::3] >= 3.2) & (din[::3, ::3] <= 6.5) & (near_vil[::3, ::3] < 45) & ~KEEP[::3, ::3])
boats = 0
for k in nrng.permutation(len(bx))[: max(0, int(len(bx) * 0.004))]:
	x, y = bx[k] * 3, by[k] * 3
	if road_far[y, x] < 12:
		continue
	gy0 = float(din[min(H - 1, y + 2), x] - din[max(0, y - 2), x])
	gx0 = float(din[y, min(W - 1, x + 2)] - din[y, max(0, x - 2)])
	ang = math.atan2(gy0, gx0) + math.pi / 2
	if plant(f"boat_{rng.randint(0, 2)}", float(x), float(y), rng.uniform(0.75, 0.95), gap=3.0, layer="low", angle=ang):
		boats += 1
print("boats", boats)

# ================================================================================================ reeds, grain
out8 = np.clip(out, 0, 255).astype(np.uint8)
del out
bgrx = np.dstack([out8, np.full((H, W), 255, np.uint8)])
del out8
surf = C.ImageSurface.create_for_data(memoryview(bgrx.reshape(-1)), C.FORMAT_RGB24, W, H, W * 4)
c = C.Context(surf)
c.set_line_cap(C.LINE_CAP_ROUND)
patch = noise(H, W, 90, 7)
by, bx = np.nonzero((dout > 0.5) & (dout < 4.5) & (road_far > 5) & (rail == 0) & (patch > 0.2) & ~KEEP)
del patch
REED = [(122, 120, 78), (146, 138, 92), (104, 108, 70), (160, 150, 104)]
for k in nrng.choice(len(bx), size=min(len(bx), int(len(bx) * 0.025)), replace=False) if len(bx) else []:
	x, y = bx[k] + rng.uniform(-1, 1), by[k] + rng.uniform(-1, 1)
	for s_ in range(rng.randint(4, 8)):
		ox = rng.uniform(-3, 3)
		ang = -math.pi / 2 + rng.uniform(-0.55, 0.55)
		ln = rng.uniform(5, 10)
		c.move_to(x + ox, y)
		c.line_to(x + ox + math.cos(ang) * ln, y + math.sin(ang) * ln)
		t = rng.choice(REED)
		c.set_source_rgba(t[0] / 255, t[1] / 255, t[2] / 255, rng.uniform(0.5, 0.85))   # RGB24 is BGR in memory: colours given as BGR
		c.set_line_width(1.2)
		c.stroke()
# threshing floors: smooth beaten squares beside the village houses; after the harvest, grain spread out to dry
floors = 0
for h in houses:
	if h["kind"] == 2 or URBAN[int(h["y"]), int(h["x"])] or rng.random() > 0.12:
		continue
	ca, sa = math.cos(h["a"]), math.sin(h["a"])
	vv = h["d"] / 2 + 7 + rng.uniform(0, 8)
	uu = rng.uniform(-h["l"] / 2, h["l"] / 2)
	x, y = h["x"] + uu * ca - vv * sa, h["y"] + uu * sa + vv * ca
	l, d = rng.uniform(14, 24), rng.uniform(10, 16)
	fp = footprint(x, y, l, d, h["a"], 0)
	if not free(fp):
		continue
	c.move_to(*fp[0])
	for p_ in fp[1:]:
		c.line_to(*p_)
	c.close_path()
	grain_ = SEASON in ("oct", "nov") and rng.random() < 0.6
	t = (110, 170, 200) if grain_ else (150, 180, 196)        # BGR
	c.set_source_rgba(t[0] / 255, t[1] / 255, t[2] / 255, 0.75)
	c.fill()
	take(fp, 1)
	floors += 1
surf.flush()
img = bgrx[..., :3].copy()
del bgrx, surf, c
gn = 1 + noise(H, W, 2, 11) * 0.014 + noise(H, W, 9, 12) * 0.02
img = np.clip(img.astype(np.float32) * gn[..., None], 0, 255).astype(np.uint8)
del gn
print("reeds and floors", floors)

# ================================================================================================ what the game draws
houses.sort(key=lambda h: h["y"])
yards.sort(key=lambda h: h["y"])
things["trees"].sort(key=lambda t: t[2])
things["low"].sort(key=lambda t: t[2])
LX, LY = -0.6, -0.8


def instance(name, x, y, a, l, d, tint):
	"""One sprite standing on footprint l x d (map pixels) at x, y turned by a: the 16 numbers the game's MultiMesh takes."""
	s = ATLAS[name]
	fw, fh = s["f"]
	sx, sy = l / fw, d / fh
	sw, sh = s["s"]
	cx, cy = s["c"]
	ox, oy = (sw / 2 - cx) * sx, (sh / 2 - cy) * sy
	ca, sa = math.cos(a), math.sin(a)
	px, py = x + ox * ca - oy * sa, y + ox * sa + oy * ca
	X_ = (ca * sw * sx, sa * sw * sx)
	Y_ = (-sa * sh * sy, ca * sh * sy)
	if name not in USED:
		USED[name] = len(USED)
	return [X_[0], Y_[0], 0.0, px, X_[1], Y_[1], 0.0, py] + list(tint) + [float(USED[name]), 0.0, 0.0, 0.0]


USED = {}            # the sprites used, in the order of their numbers: the game finds each in assets/map_art/atlas.json


atlas_img = cv2.imread("assets/map_art/atlas.png", cv2.IMREAD_UNCHANGED)
AH, AW = atlas_img.shape[:2]
layers = {"shadow": [], "low": [], "houses": [], "trees": []}
for y_ in yards:
	layers["low"].append(instance(y_["sprite"], y_["x"], y_["y"], y_["a"], y_["l"], y_["d"], (1, 1, 1, 1)))
for t in things["low"]:
	name, x, y, a, sx, sy, tint = t
	fw, fh = ATLAS[name]["f"]
	layers["low"].append(instance(name, x, y, a, fw * sx, fh * sy, tint))
for h in houses:
	ca, sa = math.cos(h["a"]), math.sin(h["a"])
	face = sa * LX - ca * LY       # how much the upper roof slope faces the light
	k = 0.95 + 0.07 * face + rng.uniform(-0.04, 0.04)
	wall = 0.26 * h["d"]
	sxx, syy = h["x"] - wall * 0.5 * sa + 4.0, h["y"] + wall * 0.5 * ca + 3.5
	layers["shadow"].append(instance("shadow_rect", sxx, syy, h["a"], h["l"] + 4, h["d"] + wall + 3, (0.16, 0.13, 0.08, 0.42)))
	layers["houses"].append(instance(h["sprite"], h["x"], h["y"], h["a"], h["l"], h["d"], (k, k, k * 0.99, 1)))
for t in temples:
	layers["shadow"].append(instance("shadow_rect", t["x"] + 4, t["y"] + 4, 0, 54, 56, (0.16, 0.13, 0.08, 0.3)))
	fw, fh = ATLAS["temple"]["f"]
	layers["houses"].append(instance("temple", t["x"], t["y"], 0, fw, fh, (1, 1, 1, 1)))
for t in things["trees"]:
	name, x, y, a, sx, sy, tint = t
	fw, fh = ATLAS[name]["f"]
	layers["trees"].append(instance(name, x, y, a, fw * sx, fh * sy, tint))
print({k: len(v) for k, v in layers.items()})


def stamp(img, x0, y0, k=1.0, A=None, ak=3.0):
	"""Draws the sprites onto a picture as the game will: `img` shows the map from (x0, y0) at k picture pixels to a map
	pixel; A is the atlas at ak pixels to a map pixel (3 as drawn; smaller copies for the half-size picture)."""
	out = img.astype(np.float32)
	hh, ww = out.shape[:2]
	A = atlas_img.astype(np.float32) if A is None else A
	f_ = ak / 3.0
	for name in ("shadow", "low", "houses", "trees"):
		for v in layers[name]:
			r_ = ATLAS[NAMES[int(v[12])]]["r"]
			u0, v0, du, dv = r_[0] * f_, r_[1] * f_, r_[2] * f_, r_[3] * f_
			px, py = (v[3] - x0) * k, (v[7] - y0) * k
			Xv, Yv = np.array([v[0], v[4]]) * k, np.array([v[1], v[5]]) * k
			ex = abs(Xv).sum() + abs(Yv).sum()
			if px < -ex or py < -ex or px > ww + ex or py > hh + ex:
				continue
			src = np.float32([[u0, v0], [u0 + du, v0], [u0, v0 + dv]])
			p0 = np.array([px, py]) - Xv / 2 - Yv / 2
			dst = np.float32([p0, p0 + Xv, p0 + Yv])
			Mx = cv2.getAffineTransform(src, dst)
			cs = np.array([p0, p0 + Xv, p0 + Yv, p0 + Xv + Yv])
			bx0, by0 = int(max(0, cs[:, 0].min() - 1)), int(max(0, cs[:, 1].min() - 1))
			bx1, by1 = int(min(ww, cs[:, 0].max() + 2)), int(min(hh, cs[:, 1].max() + 2))
			if bx1 <= bx0 or by1 <= by0:
				continue
			Mx[:, 2] -= (bx0, by0)
			patch = cv2.warpAffine(A, Mx, (bx1 - bx0, by1 - by0), flags=cv2.INTER_LINEAR, borderValue=(0, 0, 0, 0))
			tint = np.array([v[10], v[9], v[8]], np.float32)            # BGR, as the atlas is read
			al = patch[..., 3:4] / 255.0 * v[11]
			rgb = patch[..., :3] * tint
			out[by0:by1, bx0:bx1] = out[by0:by1, bx0:bx1] * (1 - al) + rgb * al
	return np.clip(out, 0, 255).astype(np.uint8)


NAMES = list(USED)
if not full:
	piece = img[Y0 - CY0:Y0 - CY0 + HH, X0 - CX0:X0 - CX0 + WW]
	cv2.imwrite(sys.argv[6], stamp(piece, X0 - CX0, Y0 - CY0))
	if len(sys.argv) > 8:          # the half-size picture the game shows from far away
		hp = cv2.resize(piece, (WW // 2, HH // 2), interpolation=cv2.INTER_AREA)
		small = cv2.resize(atlas_img, (atlas_img.shape[1] // 4, atlas_img.shape[0] // 4), interpolation=cv2.INTER_AREA).astype(np.float32)
		cv2.imwrite(sys.argv[8], stamp(hp, X0 - CX0, Y0 - CY0, 0.5, small, 0.75))
	sys.exit()

# ================================================================================================ out
O = FOLDER + "/map"
# the half-size picture, shown from far away, has the houses, trees and the rest painted in: the game leaves out the
# sprites there (scripts/ui/map_ground.gd), so villages and towns still read at a glance and the far view stays light
half = cv2.resize(img, (W // 2, H // 2), interpolation=cv2.INTER_AREA)
small = cv2.resize(atlas_img, (atlas_img.shape[1] // 4, atlas_img.shape[0] // 4), interpolation=cv2.INTER_AREA).astype(np.float32)
for y in range(0, H // 2, 512):        # in bands, to keep the memory small
	y1 = min(H // 2, y + 512)
	half[y:y1] = stamp(half[y:y1], 0, y * 2.0, 0.5, small, 0.75)
	print("half", y1, end="\r")
print()
for tag, a in (("a", img), ("b", half)):
	h, w = a.shape[:2]
	for j in range(math.ceil(h / 1024)):
		for i in range(math.ceil(w / 1024)):
			cv2.imwrite(f"{O}/{tag}_{i}_{j}.webp", a[j * 1024:j * 1024 + 1032, i * 1024:i * 1024 + 1032], [cv2.IMWRITE_WEBP_QUALITY, 84 if tag == "a" else 88])
qw = cv2.resize(water.astype(np.float32) * 255, (math.ceil(W / 4), math.ceil(H / 4)), interpolation=cv2.INTER_AREA)
cv2.imwrite(f"{O}/water.png", qw.clip(0, 255).astype(np.uint8))
json.dump({"about": "every house on the map, in the order the game draws them (map/objects.bin, layer houses): x, y, length, depth "
	"(picture pixels), angle in thousandths of a radian, kind (0 tile roof, 1 red-brown roof, 2 hall)",
	"houses": [[round(h["x"]), round(h["y"]), round(h["l"]), round(h["d"]), round(h["a"] * 1000), h["kind"]] for h in houses]},
	open(f"{O}/houses.json", "w"), separators=(",", ":"))
with open(f"{O}/objects.bin", "wb") as fo:
	names = ["shadow", "low", "houses", "trees"]
	fo.write(b"MAP2")
	nm = json.dumps(NAMES).encode()
	fo.write(struct.pack("<i", len(nm)))
	fo.write(nm)
	fo.write(struct.pack("<i", len(names)))
	for n in names:
		arr = np.array(layers[n], np.float32).reshape(-1, 16)
		fo.write(struct.pack("<i", len(arr)))
		fo.write(arr.tobytes())
print("written", O)
