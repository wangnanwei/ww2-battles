"""Draws the small pictures that stand on the battle maps: Jiangnan houses (white walls, dark tile roofs with a ridge and
gable walls, some red-brown roofs), shop-houses, halls and sheds, temples, walled yards; broadleaf trees, willows, bamboo,
mulberry, cypress; grave mounds, haystacks, boats; and the things of a camp (tents, stacked rifles, crates, sandbags).

All drawn here by code, three picture pixels to one map pixel, lit from the upper left. The game puts them on the map
(scripts/ui/map_art.gd) with the places tools/map_art/paint.py chose. Nothing random at play time.

Run in the project folder:  python3 tools/map_art/atlas.py
  writes assets/map_art/atlas.png and assets/map_art/atlas.json, and /tmp/atlas_sheet.png to look at.
"""
import json, math, random, sys
import numpy as np, cv2, cairocffi as C

S = 3.0                      # picture pixels to one map pixel
LIGHT = (-0.6, -0.8)         # where the light comes from (upper left), unit vector in map space
CAMP = 4.0                   # camp things are drawn four times larger: they stand beside the soldiers, who are large
rng = random.Random(1937)

sprites = []                 # (name, surface, anchor_x, anchor_y, footprint w, footprint h)  anchor in map px inside the sprite


def new(w, h, k=1.0):
	"""A sprite canvas of w x h map pixels (k times larger: camp things are drawn at the soldiers' size); the context
	draws in the units of w and h."""
	W, H = int(math.ceil(w * S * k)), int(math.ceil(h * S * k))
	s = C.ImageSurface(C.FORMAT_ARGB32, W, H)
	c = C.Context(s)
	c.scale(S * k, S * k)
	c.set_line_join(C.LINE_JOIN_ROUND)
	c.set_line_cap(C.LINE_CAP_ROUND)
	return s, c


def col(c, t, a=1.0):
	c.set_source_rgba(t[0] / 255, t[1] / 255, t[2] / 255, a)


def poly(c, pts, t, a=1.0):
	c.move_to(*pts[0])
	for p in pts[1:]:
		c.line_to(*p)
	c.close_path()
	col(c, t, a)
	c.fill()


def line(c, p, q, t, w, a=1.0):
	c.move_to(*p)
	c.line_to(*q)
	col(c, t, a)
	c.set_line_width(w)
	c.stroke()


def mix(a, b, k):
	return tuple(a[i] * (1 - k) + b[i] * k for i in range(3))


def jit(t, j):
	return tuple(max(0, min(255, v + j)) for v in t)


def lin_grad(c, x0, y0, x1, y1, stops):
	g = C.LinearGradient(x0, y0, x1, y1)
	for k, t, a in stops:
		g.add_color_stop_rgba(k, t[0] / 255, t[1] / 255, t[2] / 255, a)
	return g


def add(name, s, ax, ay, fw, fh):
	sprites.append((name, s, ax, ay, fw, fh))


# ------------------------------------------------------------------------------------------------- houses
GREY = {"lit": (104, 106, 110), "dark": (64, 66, 71), "ridge": (214, 210, 198)}
RED = {"lit": (150, 100, 80), "dark": (104, 68, 56), "ridge": (196, 170, 150)}
WALL = (226, 222, 210)
WALL_SHADE = (176, 172, 162)
INK = (36, 34, 32)


def tiles(c, x0, y0, x1, y1, base, step, down):
	"""Rows of tiles running down a roof slope between (x0,y0) and (x1,y1); `down` +1 if the eave is below."""
	c.save()
	c.rectangle(x0, min(y0, y1), x1 - x0, abs(y1 - y0))
	c.clip()
	x = x0 + step * 0.5
	while x < x1:
		line(c, (x, y0), (x, y1), mix(base, (20, 20, 22), 0.45), 0.42, 0.55)
		line(c, (x + 0.45, y0), (x + 0.45, y1), mix(base, (255, 255, 255), 0.25), 0.22, 0.4)
		x += step
	# courses across the tiles, a little lighter where each overlaps the next
	y = min(y0, y1) + 1.1
	while y < max(y0, y1):
		line(c, (x0, y), (x1, y), mix(base, (255, 255, 255), 0.18), 0.18, 0.35)
		y += 1.5
	c.restore()


def house(l, d, roof, gable, door, rng, wall_h=None, two=False, shop=False):
	"""One house seen from above and a little from the front: the roof (two slopes, ridge, gable walls), and below the
	lower eave a strip of the front wall with doors and windows. Footprint l x d is the roof; the sprite is larger."""
	wh = wall_h if wall_h is not None else d * (0.36 if two else 0.26)
	pad = 2.0
	w, h = l + pad * 2 + 2, d + wh + pad * 2 + 1
	s, c = new(w, h)
	ox, oy = pad + 1, pad                   # top-left of the roof
	r = dict(roof)
	j = rng.uniform(-7, 7)
	lit, dark, ridge = jit(r["lit"], j), jit(r["dark"], j), r["ridge"]
	# front wall under the eave: plaster in half light, a dark eave shadow, plinth of grey stone, doors, windows
	fy = oy + d
	wall = jit(WALL_SHADE, rng.uniform(-6, 6))
	if shop:
		wall = jit((150, 112, 78), rng.uniform(-8, 8))           # wooden shop fronts
	poly(c, [(ox + 0.3, fy - 1), (ox + l - 0.3, fy - 1), (ox + l - 0.3, fy + wh), (ox + 0.3, fy + wh)], wall)
	c.set_source(lin_grad(c, 0, fy, 0, fy + wh, [(0, (30, 28, 26), 0.55), (0.5, (30, 28, 26), 0.08), (1, (30, 28, 26), 0.0)]))
	c.rectangle(ox + 0.3, fy - 1, l - 0.6, wh + 1)
	c.fill()
	line(c, (ox + 0.3, fy + wh - 0.35), (ox + l - 0.3, fy + wh - 0.35), (120, 116, 108), 0.7)
	if shop:
		x = ox + 1.2
		while x < ox + l - 2:
			ww = rng.uniform(3.2, 5.0)
			poly(c, [(x, fy + wh * 0.25), (x + ww - 0.6, fy + wh * 0.25), (x + ww - 0.6, fy + wh - 0.6), (x, fy + wh - 0.6)], jit((70, 48, 34), rng.uniform(-10, 10)))
			line(c, (x + ww * 0.5, fy + wh * 0.25), (x + ww * 0.5, fy + wh - 0.6), (40, 28, 20), 0.3, 0.7)
			x += ww
	else:
		for k in range(door):
			dx = ox + l * (0.5 if door == 1 else (k + 0.5) / door) + rng.uniform(-1.5, 1.5)
			poly(c, [(dx - 1.4, fy + wh * 0.18), (dx + 1.4, fy + wh * 0.18), (dx + 1.4, fy + wh - 0.6), (dx - 1.4, fy + wh - 0.6)], (52, 40, 32))
			line(c, (dx, fy + wh * 0.18), (dx, fy + wh - 0.6), (28, 22, 18), 0.25)
		x = ox + 3.0
		while x < ox + l - 3:
			if rng.random() < 0.45:
				poly(c, [(x - 0.9, fy + wh * 0.3), (x + 0.9, fy + wh * 0.3), (x + 0.9, fy + wh * 0.62), (x - 0.9, fy + wh * 0.62)], (60, 56, 52), 0.85)
			x += rng.uniform(4, 6)
	if two:          # the eave of the upper floor: a narrow roof strip across the front wall
		ey = fy + wh * 0.45
		poly(c, [(ox - 0.4, ey - 1.0), (ox + l + 0.4, ey - 1.0), (ox + l + 0.4, ey + 0.8), (ox - 0.4, ey + 0.8)], dark)
		line(c, (ox - 0.4, ey + 0.8), (ox + l + 0.4, ey + 0.8), INK, 0.35, 0.6)
	# roof: the eaves overhang a little and sweep up at the corners
	m = d * 0.5
	up = [(ox - 0.6, oy - 0.3), (ox + l + 0.6, oy - 0.3), (ox + l + 0.3, oy + m), (ox - 0.3, oy + m)]
	lo = [(ox - 0.3, oy + m), (ox + l + 0.3, oy + m), (ox + l + 0.7, oy + d + 0.2), (ox - 0.7, oy + d + 0.2)]
	poly(c, up, lit)
	c.set_source(lin_grad(c, 0, oy, 0, oy + m, [(0, (255, 255, 255), 0.0), (1, (255, 255, 255), 0.13)]))
	c.move_to(*up[0]); [c.line_to(*p) for p in up[1:]]; c.close_path(); c.fill()
	poly(c, lo, dark)
	c.set_source(lin_grad(c, 0, oy + m, 0, oy + d, [(0, (0, 0, 0), 0.18), (1, (0, 0, 0), 0.0)]))
	c.move_to(*lo[0]); [c.line_to(*p) for p in lo[1:]]; c.close_path(); c.fill()
	step = 1.25 if l < 60 else 1.6
	tiles(c, ox, oy, ox + l, oy + m, lit, step, 1)
	tiles(c, ox, oy + m, ox + l, oy + d, dark, step, 1)
	# weathering: patches of moss and darker tiles
	for k in range(int(l * d / 60)):
		x, y = ox + rng.uniform(1, l - 1), oy + rng.uniform(1, d - 1)
		c.arc(x, y, rng.uniform(0.8, 2.2), 0, 7)
		col(c, rng.choice([(40, 44, 36), (90, 96, 70), (30, 30, 30)]), rng.uniform(0.06, 0.16))
		c.fill()
	# ridge: a white lime ridge with upturned ends, its shadow on the dark slope
	line(c, (ox + 0.5, oy + m + 0.55), (ox + l - 0.5, oy + m + 0.55), (20, 20, 20), 0.9, 0.35)
	line(c, (ox + 0.2, oy + m), (ox + l - 0.2, oy + m), ridge, 1.05)
	line(c, (ox + 0.2, oy + m - 0.35), (ox + l - 0.2, oy + m - 0.35), (255, 255, 250), 0.35, 0.6)
	for e in (0, 1):
		x = ox + (0.6 if e == 0 else l - 0.6)
		c.move_to(x, oy + m)
		c.curve_to(x + (-1 if e == 0 else 1) * 1.0, oy + m, x + (-1 if e == 0 else 1) * 1.4, oy + m - 0.6, x + (-1 if e == 0 else 1) * 1.6, oy + m - 1.4)
		col(c, ridge)
		c.set_line_width(0.8)
		c.stroke()
	# eave line
	c.move_to(*lo[3]); c.line_to(*lo[2])
	col(c, INK, 0.65); c.set_line_width(0.45); c.stroke()
	c.move_to(*up[0]); c.line_to(*up[1])
	col(c, INK, 0.4); c.set_line_width(0.35); c.stroke()
	# gable walls: plain white ends, or stepped "horse-head" walls standing above the roof, with dark coping
	if gable:
		for e in (0, 1):
			x = ox + (0 if e == 0 else l)
			if gable == 2:            # stepped
				steps = [(oy - 0.9, oy + d * 0.3), (oy + d * 0.3, oy + d * 0.7), (oy + d * 0.7, oy + d + 0.9)]
				for a, b in steps:
					poly(c, [(x - 1.1, a), (x + 1.1, a), (x + 1.1, b), (x - 1.1, b)], WALL)
					line(c, (x - 1.1, a), (x + 1.1, a), (40, 40, 42), 0.8)
					line(c, (x + (1.1 if e else -1.1), a), (x + (1.1 if e else -1.1), b), (150, 146, 136), 0.4)
				line(c, (x - 1.4, oy + d * 0.3), (x + 1.4, oy + d * 0.3), (34, 34, 36), 0.7)
				line(c, (x - 1.4, oy + d * 0.7), (x + 1.4, oy + d * 0.7), (34, 34, 36), 0.7)
			else:
				poly(c, [(x - 0.9, oy - 0.6), (x + 0.9, oy - 0.6), (x + 0.9, oy + d + 0.6), (x - 0.9, oy + d + 0.6)], WALL)
				line(c, (x, oy - 0.4), (x, oy + d + 0.4), (60, 60, 62), 0.55)
				line(c, (x + (0.9 if e else -0.9), oy - 0.6), (x + (0.9 if e else -0.9), oy + d + 0.6), (150, 146, 136), 0.35)
			# the gable's end of the front wall, lit on the left, in shade on the right
			poly(c, [(x - 1.0, fy), (x + 1.0, fy), (x + 1.0, fy + wh), (x - 1.0, fy + wh)], WALL if e == 0 else WALL_SHADE)
	return s, ox + l / 2, oy + d / 2, l, d


def hall(l, d, rng, kind):
	"""A big building: a factory hall with skylights (kind 'factory') or a warehouse / ancestral hall with a hipped roof."""
	wh = d * 0.22
	pad = 2.0
	s, c = new(l + pad * 2 + 2, d + wh + pad * 2 + 1)
	ox, oy = pad + 1, pad
	fy = oy + d
	poly(c, [(ox, fy - 1), (ox + l, fy - 1), (ox + l, fy + wh), (ox, fy + wh)], (150, 136, 120) if kind == "factory" else WALL_SHADE)
	c.set_source(lin_grad(c, 0, fy, 0, fy + wh, [(0, (20, 20, 20), 0.5), (1, (20, 20, 20), 0.0)]))
	c.rectangle(ox, fy - 1, l, wh + 1); c.fill()
	x = ox + 3
	while x < ox + l - 3:
		poly(c, [(x, fy + wh * 0.25), (x + 2.4, fy + wh * 0.25), (x + 2.4, fy + wh * 0.7), (x, fy + wh * 0.7)], (52, 54, 58), 0.85)
		x += 5.5
	if kind == "factory":     # saw-tooth roof: bays with a lit glazed side and a dark side
		n = max(3, int(d / 6))
		bh = d / n
		for k in range(n):
			y = oy + k * bh
			poly(c, [(ox, y), (ox + l, y), (ox + l, y + bh * 0.4), (ox, y + bh * 0.4)], jit((150, 160, 168), rng.uniform(-8, 8)))
			poly(c, [(ox, y + bh * 0.4), (ox + l, y + bh * 0.4), (ox + l, y + bh), (ox, y + bh)], jit((86, 90, 96), rng.uniform(-6, 6)))
			line(c, (ox, y + bh * 0.4), (ox + l, y + bh * 0.4), (230, 232, 230), 0.35, 0.7)
			line(c, (ox, y + bh), (ox + l, y + bh), INK, 0.4, 0.6)
			xx = ox + 1.5
			while xx < ox + l - 1:
				line(c, (xx, y + 0.3), (xx, y + bh * 0.38), (70, 80, 90), 0.25, 0.6)
				xx += 2.2
		c.rectangle(ox, oy, l, d); col(c, INK, 0.7); c.set_line_width(0.5); c.stroke()
	else:                      # hipped roof, a long ridge
		lit, dark = jit(GREY["lit"], rng.uniform(-6, 6)), jit(GREY["dark"], rng.uniform(-6, 6))
		m = d * 0.5
		inset = min(d * 0.45, l * 0.2)
		poly(c, [(ox - 0.8, oy - 0.6), (ox + l + 0.8, oy - 0.6), (ox + l - inset, oy + m), (ox + inset, oy + m)], lit)
		poly(c, [(ox + inset, oy + m), (ox + l - inset, oy + m), (ox + l + 0.8, oy + d + 0.6), (ox - 0.8, oy + d + 0.6)], dark)
		poly(c, [(ox - 0.8, oy - 0.6), (ox + inset, oy + m), (ox - 0.8, oy + d + 0.6)], mix(lit, (255, 255, 255), 0.1))
		poly(c, [(ox + l + 0.8, oy - 0.6), (ox + l - inset, oy + m), (ox + l + 0.8, oy + d + 0.6)], mix(dark, (0, 0, 0), 0.15))
		tiles(c, ox, oy - 0.6, ox + l, oy + m, lit, 1.6, 1)
		tiles(c, ox, oy + m, ox + l, oy + d + 0.6, dark, 1.6, 1)
		line(c, (ox + inset, oy + m), (ox + l - inset, oy + m), GREY["ridge"], 1.3)
		for p, q in (((ox - 0.8, oy - 0.6), (ox + inset, oy + m)), ((ox - 0.8, oy + d + 0.6), (ox + inset, oy + m)),
				((ox + l + 0.8, oy - 0.6), (ox + l - inset, oy + m)), ((ox + l + 0.8, oy + d + 0.6), (ox + l - inset, oy + m))):
			line(c, p, q, (190, 186, 176), 0.6, 0.8)
		line(c, (ox - 0.8, oy + d + 0.6), (ox + l + 0.8, oy + d + 0.6), INK, 0.5, 0.7)
	return s, ox + l / 2, oy + d / 2, l, d


def temple(rng):
	"""A village temple: a hall with upturned eaves and yellow walls, a gate hall in front, side rooms, a paved yard."""
	W, H = 64, 66
	s, c = new(W, H)
	cx = W / 2
	# the walled compound: ochre walls, paved yard
	poly(c, [(6, 8), (W - 6, 8), (W - 6, H - 6), (6, H - 6)], (176, 164, 140))
	for k in range(60):
		x, y = rng.uniform(8, W - 8), rng.uniform(10, H - 8)
		c.rectangle(x, y, 2.2, 1.2); col(c, (150, 140, 118), 0.4); c.fill()
	for p, q in (((6, 8), (W - 6, 8)), ((W - 6, 8), (W - 6, H - 6)), ((6, 8), (6, H - 6)), ((6, H - 6), (cx - 6, H - 6)), ((cx + 6, H - 6), (W - 6, H - 6))):
		line(c, (p[0] + 0.6, p[1] + 0.8), (q[0] + 0.6, q[1] + 0.8), (40, 34, 28), 2.2, 0.35)
		line(c, p, q, (196, 150, 84), 1.8)
		line(c, p, q, (70, 60, 56), 0.5, 0.8)

	def roof(x0, y0, l, d, lit, dark, wallc, wh):
		poly(c, [(x0, y0 + d - 1), (x0 + l, y0 + d - 1), (x0 + l, y0 + d + wh), (x0, y0 + d + wh)], wallc)
		c.set_source(lin_grad(c, 0, y0 + d, 0, y0 + d + wh, [(0, (20, 20, 20), 0.5), (1, (20, 20, 20), 0.0)]))
		c.rectangle(x0, y0 + d - 1, l, wh + 1); c.fill()
		for k in range(int(l / 4)):
			line(c, (x0 + 2 + k * 4, y0 + d + 0.5), (x0 + 2 + k * 4, y0 + d + wh - 0.3), (120, 40, 30), 0.9)
		m = d / 2
		# upswept corners
		c.move_to(x0 - 2.2, y0 - 1.8)
		c.curve_to(x0 + l * 0.3, y0 + 0.4, x0 + l * 0.7, y0 + 0.4, x0 + l + 2.2, y0 - 1.8)
		c.line_to(x0 + l - 1, y0 + m); c.line_to(x0 + 1, y0 + m); c.close_path()
		col(c, lit); c.fill()
		c.move_to(x0 + 1, y0 + m); c.line_to(x0 + l - 1, y0 + m)
		c.line_to(x0 + l + 2.2, y0 + d + 1.8)
		c.curve_to(x0 + l * 0.7, y0 + d - 0.4, x0 + l * 0.3, y0 + d - 0.4, x0 - 2.2, y0 + d + 1.8)
		c.close_path(); col(c, dark); c.fill()
		tiles(c, x0, y0, x0 + l, y0 + m, lit, 1.4, 1)
		tiles(c, x0, y0 + m, x0 + l, y0 + d, dark, 1.4, 1)
		line(c, (x0 + 1, y0 + m), (x0 + l - 1, y0 + m), (120, 54, 40), 1.4)
		line(c, (x0 + 1, y0 + m - 0.4), (x0 + l - 1, y0 + m - 0.4), (190, 120, 90), 0.4)
		for e in (x0 + 1, x0 + l - 1):
			c.arc(e, y0 + m, 1.2, 0, 7); col(c, (120, 54, 40)); c.fill()
		line(c, (x0 - 2.2, y0 + d + 1.8), (x0 + l + 2.2, y0 + d + 1.8), INK, 0.5, 0.7)

	roof(14, 12, 36, 16, (110, 108, 104), (70, 68, 66), (190, 150, 90), 4.5)        # main hall
	roof(cx - 8, H - 16, 16, 8, (106, 104, 100), (68, 66, 64), (190, 150, 90), 3.0)   # gate
	for x in (9, W - 17):                                                               # side rooms
		poly(c, [(x, 34), (x + 8, 34), (x + 8, 50), (x, 50)], (92, 92, 94))
		poly(c, [(x + 4, 34), (x + 8, 34), (x + 8, 50), (x + 4, 50)], (70, 70, 72))
		line(c, (x + 4, 34), (x + 4, 50), (200, 196, 186), 0.7)
	# incense burner in the yard
	c.arc(cx, 42, 2.0, 0, 7); col(c, (60, 50, 40)); c.fill()
	c.arc(cx - 0.6, 41.4, 0.9, 0, 7); col(c, (120, 100, 80)); c.fill()
	return s, W / 2, H / 2, W - 12, H - 14


def yard(l, d, rng):
	"""A walled yard in front of a house: beaten earth, a white wall with dark coping, a gate, sometimes a well."""
	pad = 2.0
	s, c = new(l + pad * 2, d + pad * 2 + 2)
	ox, oy = pad, pad
	poly(c, [(ox, oy), (ox + l, oy), (ox + l, oy + d), (ox, oy + d)], jit((186, 172, 140), rng.uniform(-8, 8)), 0.9)
	for k in range(int(l * d / 20)):
		c.arc(ox + rng.uniform(1, l - 1), oy + rng.uniform(1, d - 1), rng.uniform(0.3, 1.0), 0, 7)
		col(c, rng.choice([(150, 136, 108), (204, 192, 164)]), 0.35); c.fill()
	if rng.random() < 0.5:
		x, y = ox + rng.uniform(3, l - 3), oy + rng.uniform(2.5, d - 2.5)
		c.arc(x, y, 1.3, 0, 7); col(c, (120, 116, 110)); c.fill()
		c.arc(x, y, 0.7, 0, 7); col(c, (30, 34, 40)); c.fill()
	g = rng.uniform(0.35, 0.65)
	gw = 3.2
	segs = [((ox, oy), (ox, oy + d)), ((ox + l, oy), (ox + l, oy + d)), ((ox, oy + d), (ox + l * g - gw / 2, oy + d)), ((ox + l * g + gw / 2, oy + d), (ox + l, oy + d))]
	for p, q in segs:     # the wall's lit top, its front face in shade below
		line(c, (p[0], p[1] + 0.9), (q[0], q[1] + 0.9), (150, 146, 136), 1.1)
		line(c, p, q, WALL, 1.1)
		line(c, (p[0], p[1] - 0.4), (q[0], q[1] - 0.4), (54, 54, 56), 0.45, 0.8)
	gx = ox + l * g
	poly(c, [(gx - gw / 2 - 0.6, oy + d - 1.3), (gx + gw / 2 + 0.6, oy + d - 1.3), (gx + gw / 2 + 0.6, oy + d + 0.4), (gx - gw / 2 - 0.6, oy + d + 0.4)], GREY["dark"])
	line(c, (gx - gw / 2 - 0.6, oy + d - 0.45), (gx + gw / 2 + 0.6, oy + d - 0.45), GREY["ridge"], 0.4)
	return s, ox + l / 2, oy + d / 2, l, d


# ------------------------------------------------------------------------------------------------- plants
def blob_crown(c, x, y, r, base, rng, lobes=7, dots=60, light=True):
	"""A broadleaf crown: overlapping lobes, darker beneath and lit toward the upper left, with leafy speckle."""
	pts = []
	for k in range(lobes):
		a = 2 * math.pi * k / lobes + rng.uniform(-0.3, 0.3)
		rr = r * rng.uniform(0.45, 0.62)
		pts.append((x + math.cos(a) * r * 0.5, y + math.sin(a) * r * 0.5, rr))
	pts.append((x, y, r * 0.62))
	dark = mix(base, (10, 20, 10), 0.5)
	for px, py, rr in pts:
		c.arc(px, py, rr, 0, 7); col(c, dark); c.fill()
	for px, py, rr in pts:
		c.arc(px - rr * 0.12, py - rr * 0.16, rr * 0.86, 0, 7); col(c, base); c.fill()
	for px, py, rr in pts:
		g = C.RadialGradient(px - rr * 0.45, py - rr * 0.5, 0, px - rr * 0.3, py - rr * 0.35, rr)
		hi = mix(base, (240, 236, 170), 0.45)
		g.add_color_stop_rgba(0, hi[0] / 255, hi[1] / 255, hi[2] / 255, 0.8)
		g.add_color_stop_rgba(1, hi[0] / 255, hi[1] / 255, hi[2] / 255, 0.0)
		c.arc(px - rr * 0.12, py - rr * 0.16, rr * 0.82, 0, 7); c.set_source(g); c.fill()
	for k in range(dots):
		a = rng.uniform(0, 2 * math.pi)
		rr = r * math.sqrt(rng.uniform(0, 0.8))
		px, py = x + math.cos(a) * rr, y + math.sin(a) * rr
		lit = (math.cos(a) * LIGHT[0] + math.sin(a) * LIGHT[1]) * rr / r
		t = mix(base, (230, 230, 160), 0.35) if lit > 0.1 else mix(base, (0, 10, 0), 0.4)
		c.arc(px, py, rng.uniform(0.35, 0.9), 0, 7); col(c, t, 0.55); c.fill()


def shadow_blob(c, x, y, rx, ry, a=0.34):
	g = C.RadialGradient(x, y, 0, x, y, 1)
	m = C.Matrix(xx=rx, yy=ry, x0=x, y0=y)
	g = C.RadialGradient(0, 0, 0, 0, 0, 1)
	g.add_color_stop_rgba(0, 0.12, 0.1, 0.06, a)
	g.add_color_stop_rgba(0.7, 0.12, 0.1, 0.06, a * 0.7)
	g.add_color_stop_rgba(1, 0.12, 0.1, 0.06, 0)
	g.set_matrix(m.inverted() if hasattr(m, "inverted") else m)
	c.save()
	c.translate(x, y)
	c.scale(rx, ry)
	c.arc(0, 0, 1, 0, 7)
	c.restore()
	c.save()
	c.translate(x, y)
	c.scale(rx, ry)
	g2 = C.RadialGradient(0, 0, 0, 0, 0, 1)
	g2.add_color_stop_rgba(0, 0.12, 0.1, 0.06, a)
	g2.add_color_stop_rgba(0.65, 0.12, 0.1, 0.06, a * 0.75)
	g2.add_color_stop_rgba(1, 0.12, 0.1, 0.06, 0)
	c.set_source(g2)
	c.fill()
	c.restore()


def tree(r, base, rng):
	w = r * 2 + 10
	s, c = new(w, w)
	x, y = r + 3, r + 3
	shadow_blob(c, x + r * 0.55, y + r * 0.7, r * 1.05, r * 0.85)
	blob_crown(c, x, y, r, base, rng, lobes=rng.randint(6, 9), dots=int(r * r * 0.9))
	return s, x, y, r * 2, r * 2


def willow(r, rng):
	w = r * 2 + 12
	s, c = new(w, w + 4)
	x, y = r + 3, r + 3
	shadow_blob(c, x + r * 0.6, y + r * 0.8, r * 1.1, r * 0.9, 0.3)
	base = (118, 136, 70)
	c.arc(x, y, r * 0.8, 0, 7); col(c, mix(base, (20, 30, 10), 0.45)); c.fill()
	for k in range(int(r * 9)):       # long strands hanging from the crown
		a = rng.uniform(0, 2 * math.pi)
		rr = r * math.sqrt(rng.uniform(0.0, 0.9))
		sx, sy = x + math.cos(a) * rr, y + math.sin(a) * rr * 0.85
		ln = rng.uniform(2.5, 6.5)
		lit = (math.cos(a) * LIGHT[0] + math.sin(a) * LIGHT[1])
		t = rng.choice([(150, 164, 92), (132, 150, 80), (168, 178, 108)]) if lit > -0.2 else rng.choice([(86, 104, 54), (98, 116, 60)])
		c.move_to(sx, sy)
		c.curve_to(sx + rng.uniform(-0.6, 0.6), sy + ln * 0.4, sx + rng.uniform(-1, 1), sy + ln * 0.8, sx + rng.uniform(-1.2, 1.2), sy + ln)
		col(c, t, rng.uniform(0.55, 0.9)); c.set_line_width(rng.uniform(0.35, 0.6)); c.stroke()
	return s, x, y, r * 2, r * 2


def bamboo(r, rng):
	"""A clump of bamboo from above: many slender sprays of narrow leaves, bright yellow-green, fanning out."""
	w = r * 2 + 10
	s, c = new(w, w)
	x, y = r + 3, r + 3
	shadow_blob(c, x + r * 0.5, y + r * 0.6, r * 1.05, r * 0.9, 0.3)
	c.arc(x, y, r * 0.7, 0, 7); col(c, (60, 78, 36)); c.fill()
	for k in range(int(r * r * 2.2)):
		a = rng.uniform(0, 2 * math.pi)
		rr = r * math.sqrt(rng.uniform(0.0, 1.0))
		px, py = x + math.cos(a) * rr, y + math.sin(a) * rr
		la = a + rng.uniform(-0.6, 0.6)
		ln = rng.uniform(1.2, 2.6)
		lit = (math.cos(a) * LIGHT[0] + math.sin(a) * LIGHT[1]) * rr / r
		t = rng.choice([(170, 180, 96), (150, 168, 82), (186, 190, 112)]) if lit > 0 else rng.choice([(96, 120, 56), (114, 136, 64), (80, 100, 46)])
		c.move_to(px, py); c.line_to(px + math.cos(la) * ln, py + math.sin(la) * ln)
		col(c, t, rng.uniform(0.6, 0.95)); c.set_line_width(rng.uniform(0.45, 0.75)); c.stroke()
	return s, x, y, r * 2, r * 2


def cypress(r, rng):
	"""A cypress or pine by a grave or a temple: a small, dense, dark blue-green crown."""
	w = r * 2 + 8
	s, c = new(w, w)
	x, y = r + 3, r + 3
	shadow_blob(c, x + r * 0.7, y + r * 0.8, r * 1.1, r * 0.8, 0.4)
	blob_crown(c, x, y, r, (62, 88, 70), rng, lobes=rng.randint(5, 7), dots=int(r * r * 2.5))
	for k in range(int(r * 8)):        # needles: short dark strokes
		a = rng.uniform(0, 2 * math.pi); rr = r * math.sqrt(rng.uniform(0, 0.85))
		px, py = x + math.cos(a) * rr, y + math.sin(a) * rr
		c.move_to(px, py); c.line_to(px + math.cos(a) * 0.9, py + math.sin(a) * 0.9)
		col(c, (40, 60, 48), 0.5); c.set_line_width(0.3); c.stroke()
	return s, x, y, r * 2, r * 2


def mulberry(r, rng):
	w = r * 2 + 6
	s, c = new(w, w)
	x, y = r + 2, r + 2
	shadow_blob(c, x + r * 0.5, y + r * 0.6, r * 1.0, r * 0.8, 0.3)
	blob_crown(c, x, y, r, (96, 132, 62), rng, lobes=5, dots=int(r * r * 1.5))
	return s, x, y, r * 2, r * 2


# ------------------------------------------------------------------------------------------------- small things
def grave(r, rng):
	w = r * 2 + 6
	s, c = new(w, w)
	x, y = r + 2, r + 2
	shadow_blob(c, x + r * 0.45, y + r * 0.5, r * 1.1, r * 0.9, 0.35)
	g = C.RadialGradient(x - r * 0.4, y - r * 0.45, 0, x, y, r)
	base = jit((150, 134, 96), rng.uniform(-10, 10))
	hi = mix(base, (240, 226, 180), 0.45)
	lo = mix(base, (40, 30, 20), 0.35)
	g.add_color_stop_rgb(0, hi[0] / 255, hi[1] / 255, hi[2] / 255)
	g.add_color_stop_rgb(1, lo[0] / 255, lo[1] / 255, lo[2] / 255)
	c.arc(x, y, r, 0, 7); c.set_source(g); c.fill()
	for k in range(int(r * 6)):         # grass over the mound
		a = rng.uniform(0, 2 * math.pi); rr = r * math.sqrt(rng.uniform(0.2, 1))
		c.arc(x + math.cos(a) * rr, y + math.sin(a) * rr, 0.35, 0, 7); col(c, (90, 104, 56), 0.5); c.fill()
	if rng.random() < 0.7:           # a small stone in front
		poly(c, [(x - 1.0, y + r * 0.6), (x + 1.0, y + r * 0.6), (x + 1.0, y + r * 0.6 + 1.4), (x - 1.0, y + r * 0.6 + 1.4)], (170, 168, 160))
		line(c, (x - 1.0, y + r * 0.6), (x + 1.0, y + r * 0.6), (220, 218, 210), 0.3)
	return s, x, y, r * 2, r * 2


def haystack(r, rng):
	w = r * 2 + 6
	s, c = new(w, w)
	x, y = r + 2, r + 2
	shadow_blob(c, x + r * 0.55, y + r * 0.6, r * 1.1, r * 0.85, 0.38)
	base = jit((196, 168, 102), rng.uniform(-10, 10))
	g = C.RadialGradient(x - r * 0.35, y - r * 0.4, 0, x, y, r)
	hi, lo = mix(base, (255, 246, 200), 0.4), mix(base, (80, 60, 30), 0.45)
	g.add_color_stop_rgb(0, hi[0] / 255, hi[1] / 255, hi[2] / 255)
	g.add_color_stop_rgb(1, lo[0] / 255, lo[1] / 255, lo[2] / 255)
	c.arc(x, y, r, 0, 7); c.set_source(g); c.fill()
	for k in range(int(r * 10)):        # straw running down from the top
		a = rng.uniform(0, 2 * math.pi)
		r0, r1 = r * rng.uniform(0.1, 0.5), r * rng.uniform(0.6, 1.0)
		c.move_to(x + math.cos(a) * r0, y + math.sin(a) * r0); c.line_to(x + math.cos(a) * r1, y + math.sin(a) * r1)
		col(c, rng.choice([hi, lo, base]), 0.4); c.set_line_width(0.3); c.stroke()
	c.arc(x, y, r * 0.22, 0, 7); col(c, mix(base, (90, 70, 40), 0.3)); c.fill()
	return s, x, y, r * 2, r * 2


def boat(l, rng):
	"""A sampan with an arched black awning, pointing along +x."""
	d = l * 0.32
	s, c = new(l + 6, d + 6)
	x0, y0 = 3, 3
	cy = y0 + d / 2
	c.move_to(x0, cy)
	c.curve_to(x0 + l * 0.2, y0, x0 + l * 0.8, y0, x0 + l, cy)
	c.curve_to(x0 + l * 0.8, y0 + d, x0 + l * 0.2, y0 + d, x0, cy)
	c.close_path()
	col(c, jit((120, 92, 62), rng.uniform(-10, 10))); c.fill_preserve()
	col(c, (40, 30, 22), 0.8); c.set_line_width(0.35); c.stroke()
	c.move_to(x0 + 1.5, cy); c.line_to(x0 + l - 1.5, cy); col(c, (160, 130, 90), 0.5); c.set_line_width(0.3); c.stroke()
	if rng.random() < 0.8:
		a0, a1 = l * rng.uniform(0.3, 0.4), l * rng.uniform(0.62, 0.72)
		poly(c, [(x0 + a0, y0 + d * 0.12), (x0 + a1, y0 + d * 0.12), (x0 + a1, y0 + d * 0.88), (x0 + a0, y0 + d * 0.88)], (40, 38, 36))
		for k in range(4):
			xx = x0 + a0 + (a1 - a0) * (k + 0.5) / 4
			line(c, (xx, y0 + d * 0.14), (xx, y0 + d * 0.86), (86, 82, 74), 0.25)
		line(c, (x0 + a0, y0 + d * 0.3), (x0 + a1, y0 + d * 0.3), (110, 106, 98), 0.3, 0.7)
	return s, x0 + l / 2, cy, l, d


# ------------------------------------------------------------------------------------------------- camp things
def tent(side, rng):
	"""A ridge tent seen from above and a little from the front, as the soldiers are: the sunlit back slope, the shaded
	front slope, the triangular end with its dark opening toward the viewer's left, guy lines and pegs, a shadow cast to
	the lower right. Chinese grey-green canvas; Japanese khaki shelter halves buttoned together (a seam down the middle)."""
	l, d, hgt = (15, 8, 4.5) if side == "cn" else (13, 7, 4.0)
	s, c = new(l + 10, d + hgt + 10, CAMP)
	x0, y0 = 5, 4 + hgt * 0.3        # the ground line of the back edge
	base = (124, 132, 108) if side == "cn" else (176, 154, 104)
	base = jit(base, rng.uniform(-8, 8))
	# shadow on the ground
	poly(c, [(x0 + 1, y0 + d), (x0 + l + 1, y0 + d), (x0 + l + 5, y0 + d + 3.5), (x0 + 5, y0 + d + 3.5)], (30, 24, 16), 0.35)
	ridge_y = y0 + d * 0.5 - hgt * 0.3   # seen mostly from above: the ridge a little above the middle
	back = [(x0 + 0.6, ridge_y), (x0 + l - 0.6, ridge_y), (x0 + l, y0), (x0, y0)]
	front = [(x0, y0 + d), (x0 + l, y0 + d), (x0 + l - 0.6, ridge_y), (x0 + 0.6, ridge_y)]
	poly(c, back, mix(base, (255, 250, 225), 0.3))
	poly(c, front, mix(base, (20, 20, 10), 0.22))
	c.set_source(lin_grad(c, 0, ridge_y, 0, y0 + d, [(0, (0, 0, 0), 0.0), (1, (0, 0, 0), 0.25)]))
	c.move_to(*front[0]); [c.line_to(*p_) for p_ in front[1:]]; c.close_path(); c.fill()
	for k in range(1, 4):         # the seams of the canvas
		xx = x0 + l * k / 4
		line(c, (xx, ridge_y + 0.3), (xx, y0 + d - 0.2), mix(base, (0, 0, 0), 0.35), 0.25, 0.6)
	if side == "jp":
		line(c, (x0 + l / 2, ridge_y), (x0 + l / 2, y0 + d), mix(base, (40, 30, 10), 0.5), 0.45, 0.8)
	line(c, (x0 + 0.6, ridge_y), (x0 + l - 0.6, ridge_y), mix(base, (255, 255, 240), 0.5), 0.6)
	# the end of the tent toward the left: a triangle in shade, the opening dark
	poly(c, [(x0 + 0.6, ridge_y), (x0, y0 + d), (x0 - 1.2, y0 + d * 0.5), (x0, y0)], mix(base, (0, 0, 0), 0.45))
	poly(c, [(x0 + 0.5, ridge_y + 1.0), (x0 - 0.2, y0 + d * 0.85), (x0 - 0.8, y0 + d * 0.5)], (24, 20, 16), 0.9)
	# poles, guy lines, pegs
	for px_, qx in ((x0 + 0.6, x0 - 3.5), (x0 + l - 0.6, x0 + l + 3.5)):
		line(c, (px_, ridge_y), (px_, ridge_y - 1.2), (90, 70, 50), 0.4)
		line(c, (px_, ridge_y), (qx, ridge_y - 0.5), (70, 64, 52), 0.25, 0.8)
		c.arc(qx, ridge_y - 0.5, 0.35, 0, 7); col(c, (60, 50, 40)); c.fill()
	return s, (x0 + l / 2) * CAMP, (y0 + d / 2) * CAMP, (l) * CAMP, (d) * CAMP


def rifles(rng):
	"""Three rifles stacked in a pyramid, seen from above and a little in front."""
	s, c = new(10, 12, CAMP)
	x, y = 5, 6
	shadow_blob(c, x + 2, y + 3, 3.5, 2.2, 0.35)
	for a in (-0.9, 0.2, 1.3):
		for k in range(2):
			dx, dy = math.cos(a + k * math.pi) * 3.6, math.sin(a + k * math.pi) * 1.8 + 1.5
		bx, by = x + math.cos(a) * 3.4, y + 3 + math.sin(a) * 1.6
		line(c, (bx, by), (x, y - 2.5), (64, 42, 26), 0.75)
		line(c, (bx, by), (x + (bx - x) * 0.3, y - 2.5 + (by - y + 2.5) * 0.3), (40, 40, 44), 0.45)
	return s, (x) * CAMP, (y) * CAMP, (7) * CAMP, (7) * CAMP


def crate(rng, kind):
	s, c = new(9, 9, CAMP)
	x0, y0 = 2, 2
	base = (126, 104, 66) if kind == 0 else (92, 96, 74)
	base = jit(base, rng.uniform(-8, 8))
	poly(c, [(x0 + 1, y0 + 1.2), (x0 + 6.4, y0 + 1.2), (x0 + 6.4, y0 + 5.6), (x0 + 1, y0 + 5.6)], (30, 26, 20), 0.35)
	poly(c, [(x0, y0), (x0 + 5.4, y0), (x0 + 5.4, y0 + 3.2), (x0, y0 + 3.2)], mix(base, (255, 240, 200), 0.18))
	poly(c, [(x0, y0 + 3.2), (x0 + 5.4, y0 + 3.2), (x0 + 5.4, y0 + 4.6), (x0, y0 + 4.6)], mix(base, (0, 0, 0), 0.3))
	line(c, (x0 + 1.8, y0), (x0 + 1.8, y0 + 3.2), mix(base, (0, 0, 0), 0.35), 0.25)
	line(c, (x0 + 3.6, y0), (x0 + 3.6, y0 + 3.2), mix(base, (0, 0, 0), 0.35), 0.25)
	return s, (x0 + 2.7) * CAMP, (y0 + 2.3) * CAMP, (5.4) * CAMP, (4.6) * CAMP


def sandbag(side, rng):
	"""One sandbag from above: a soft pillow; Chinese hessian brown-grey, Japanese straw-coloured rice bags."""
	s, c = new(7, 5, CAMP)
	x, y = 3.5, 2.4
	base = jit((150, 136, 108) if side == "cn" else (184, 168, 120), rng.uniform(-10, 10))
	c.save(); c.translate(x + 0.5, y + 0.6); c.scale(2.7, 1.5); c.arc(0, 0, 1, 0, 7); c.restore()
	col(c, (30, 26, 20), 0.35); c.fill()
	c.save(); c.translate(x, y); c.scale(2.6, 1.45); c.arc(0, 0, 1, 0, 7); c.restore()
	g = C.LinearGradient(x - 2, y - 1.4, x + 1.5, y + 1.5)
	hi, lo = mix(base, (255, 250, 220), 0.3), mix(base, (40, 30, 20), 0.35)
	g.add_color_stop_rgb(0, hi[0] / 255, hi[1] / 255, hi[2] / 255)
	g.add_color_stop_rgb(1, lo[0] / 255, lo[1] / 255, lo[2] / 255)
	c.set_source(g); c.fill()
	line(c, (x - 2.2, y - 0.2), (x - 2.0, y + 0.4), lo, 0.3, 0.6)
	if side == "jp":
		line(c, (x - 0.8, y - 1.3), (x - 0.8, y + 1.3), lo, 0.25, 0.5)
		line(c, (x + 0.8, y - 1.3), (x + 0.8, y + 1.3), lo, 0.25, 0.5)
	return s, (x) * CAMP, (y) * CAMP, (5.2) * CAMP, (2.9) * CAMP


def pot(rng):
	"""A cooking pot on three stones over the fire, seen from above."""
	s, c = new(8, 8, CAMP)
	x, y = 4, 4
	for a in (0.5, 2.6, 4.7):
		c.arc(x + math.cos(a) * 2.3, y + math.sin(a) * 2.3, 0.9, 0, 7); col(c, (120, 116, 108)); c.fill()
	c.arc(x, y, 1.9, 0, 7); col(c, (30, 30, 30)); c.fill()
	c.arc(x - 0.3, y - 0.3, 1.4, 0, 7); col(c, (70, 66, 60)); c.fill()
	return s, (x) * CAMP, (y) * CAMP, (5) * CAMP, (5) * CAMP


def shadow_rect():
	"""A soft rectangle: the cast shadow of a house, tinted dark and turned with it by the game."""
	s, c = new(40, 40)
	for k in range(10):
		g = 4 - k * 0.4
		c.rectangle(4 + g, 4 + g, 32 - 2 * g, 32 - 2 * g)
		c.set_source_rgba(1, 1, 1, 0.1)
		c.fill()
	return s, 20, 20, 32, 32


# ------------------------------------------------------------------------------------------------- the sheet
def make():
	add("shadow_rect", *shadow_rect())
	# village houses: four lengths, plain and stepped gables, grey tiles; red-brown tiles; two-storey; shop fronts
	for L in (16, 24, 32, 40):
		for v in range(4):
			add(f"house_{L}_{v}", *house(L, 20, GREY, 2 if v % 2 else 1, 1 if L < 24 else rng.randint(1, 2), rng))
		for v in range(2):
			add(f"red_{L}_{v}", *house(L, 20, RED, 1, 1 if L < 24 else 2, rng))
		add(f"two_{L}_0", *house(L, 20, GREY, 2, 2, rng, two=True))
		for v in range(2):        # terraces of the city: no gable walls between the houses of a row
			add(f"row_{L}_{v}", *house(L, 20, GREY, 0, 1 if L < 24 else 2, rng, two=v == 1))
			add(f"rowred_{L}_{v}", *house(L, 20, RED, 0, 1 if L < 24 else 2, rng, two=v == 1))
		add(f"shop_{L}_0", *house(L, 20, GREY if L % 16 else RED, 1, 0, rng, two=True, shop=True))
	for L in (48, 72, 100):
		add(f"hall_{L}", *hall(L, 36, rng, "hipped"))
		add(f"factory_{L}", *hall(L, 36, rng, "factory"))
	add("temple", *temple(rng))
	for L in (16, 24, 32, 40):
		for v in range(2):
			add(f"yard_{L}_{v}", *yard(L, 12, rng))
	for v in range(5):
		add(f"tree_{v}", *tree(rng.uniform(9, 12), rng.choice([(86, 110, 58), (74, 100, 56), (98, 116, 62), (80, 96, 50), (92, 108, 52)]), rng))
	for v in range(3):
		add(f"willow_{v}", *willow(rng.uniform(8, 10), rng))
	for v in range(5):
		add(f"bamboo_{v}", *bamboo(rng.uniform(8, 11), rng))
	for v in range(2):
		add(f"cypress_{v}", *cypress(rng.uniform(5, 6.5), rng))
	for v in range(3):
		add(f"mulberry_{v}", *mulberry(rng.uniform(3.2, 4.2), rng))
	for v in range(3):
		add(f"grave_{v}", *grave(rng.uniform(3.6, 4.8), rng))
	for v in range(3):
		add(f"hay_{v}", *haystack(rng.uniform(3.4, 4.6), rng))
	for v in range(3):
		add(f"boat_{v}", *boat(rng.uniform(15, 19), rng))
	for side in ("cn", "jp"):
		for v in range(2):
			add(f"tent_{side}_{v}", *tent(side, rng))
		for v in range(3):
			add(f"bag_{side}_{v}", *sandbag(side, rng))
	add("rifles", *rifles(rng))
	for v in range(2):
		add(f"crate_{v}", *crate(rng, v))
	add("pot", *pot(rng))


def unpremultiply(s):
	a = np.frombuffer(s.get_data(), np.uint8).reshape(s.get_height(), s.get_stride() // 4, 4)[:, :s.get_width()].astype(np.float32)
	al = a[..., 3:4]
	rgb = np.where(al > 0, a[..., :3] * 255.0 / np.maximum(al, 1), 0)
	out = np.dstack([rgb[..., 2], rgb[..., 1], rgb[..., 0], al[..., 0]])       # BGRA premultiplied -> RGBA straight
	return np.clip(out, 0, 255).astype(np.uint8)


def bleed(img):
	"""Colour under the transparent edge taken from the nearest drawn pixels, so that no dark fringe shows when scaled."""
	rgb = img[..., :3].astype(np.float32)
	has = (img[..., 3] > 0).astype(np.float32)
	acc, w = rgb * has[..., None], has.copy()
	for k in range(6):
		acc2 = cv2.blur(acc, (3, 3))
		w2 = cv2.blur(w, (3, 3))
		fill = (w == 0) & (w2 > 0)
		acc[fill] = acc2[fill] / w2[fill, None]
		w[fill] = 1
	img[..., :3] = np.where(img[..., 3:4] > 0, img[..., :3], np.clip(acc, 0, 255).astype(np.uint8))
	return img


def pack():
	pics = [(n, bleed(unpremultiply(s)), ax, ay, fw, fh) for n, s, ax, ay, fw, fh in sprites]
	W = 2048
	order = sorted(range(len(pics)), key=lambda i: -pics[i][1].shape[0])
	x = y = row = 0
	pos = {}
	G = 6
	for i in order:
		h, w = pics[i][1].shape[:2]
		if x + w + G > W:
			x, y, row = 0, y + row + G, 0
		pos[i] = (x + G // 2, y + G // 2)
		x += w + G
		row = max(row, h)
	H = 1 << math.ceil(math.log2(y + row + G))
	sheet = np.zeros((H, W, 4), np.uint8)
	meta = {}
	for i, (n, img, ax, ay, fw, fh) in enumerate(pics):
		px, py = pos[i]
		h, w = img.shape[:2]
		sheet[py:py + h, px:px + w] = img
		# region in the sheet (pixels), the footprint's centre inside the sprite and the sprite's size (map pixels),
		# and the footprint it was drawn for (map pixels)
		meta[n] = {"r": [px, py, w, h], "c": [round(ax, 3), round(ay, 3)], "s": [round(w / S, 3), round(h / S, 3)], "f": [round(fw, 3), round(fh, 3)]}
	sheet = bleed(sheet)
	return sheet, meta


if __name__ == "__main__":
	make()
	sheet, meta = pack()
	import os
	os.makedirs("assets/map_art", exist_ok=True)
	cv2.imwrite("assets/map_art/atlas.png", cv2.cvtColor(sheet, cv2.COLOR_RGBA2BGRA))
	json.dump({"about": "regions of assets/map_art/atlas.png: r = x, y, w, h in the sheet; c = footprint centre inside the sprite, "
		"s = sprite size, f = footprint drawn, all in map pixels (the sheet has 3 pixels to one map pixel)", "scale": S, "sprites": meta},
		open("assets/map_art/atlas.json", "w"), indent=0, separators=(",", ":"))
	# a sheet to look at, on a field colour, twice as large
	bg = np.full(sheet.shape[:3], 0, np.uint8)
	bg[..., :3] = (150, 160, 120)
	a = sheet[..., 3:4] / 255.0
	look = (sheet[..., :3] * a + bg[..., :3] * (1 - a)).astype(np.uint8)
	cv2.imwrite("/tmp/atlas_sheet.png", cv2.cvtColor(look, cv2.COLOR_RGB2BGR))
	print(len(sprites), "sprites", sheet.shape)
