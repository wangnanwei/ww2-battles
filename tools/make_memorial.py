"""The two quiet pictures of the memorial for commanders and the fallen: silhouettes at dusk, no people, no faces.
fallen.png: a rifle planted in the ground with a steel helmet hung on it, white chrysanthemums at its foot.
honour.png: a torn flag on a pole above a line of sandbags (for the wounded who lived on).
Every shape is drawn here in code. Run from the project folder: python3 tools/make_memorial.py
Writes assets/memorial/<name>.png (560 x 720; shown at half size)."""
import cairosvg, io, math, numpy as np, cv2
from PIL import Image

W, H = 560, 720
OUT = 'assets/memorial/'
rng = np.random.default_rng(1937)


def mask(body):
    s = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}">{body}</svg>'
    im = Image.open(io.BytesIO(cairosvg.svg2png(bytestring=s.encode(), output_width=W, output_height=H))).convert('RGBA')
    return np.asarray(im).astype(np.float32)[..., 3] / 255


def hexc(c):
    return np.array([int(c[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255


def noise(scales, h=H, w=W):
    o = np.zeros((h, w), np.float32)
    for s, k in scales:
        o += cv2.resize(rng.standard_normal((h // s + 3, w // s + 3)).astype(np.float32), (w, h), interpolation=cv2.INTER_CUBIC) * k
    return o


class Pic:
    def __init__(self, top, mid, low, horizon=0.70):
        yy = np.linspace(0, 1, H, dtype=np.float32)[:, None, None]
        t = np.clip(yy / horizon, 0, 1)
        a = np.clip(t / 0.6, 0, 1) ** 1.2
        b = np.clip((t - 0.6) / 0.4, 0, 1) ** 1.5
        self.img = hexc(top) * (1 - a)[..., :] + hexc(mid) * a
        self.img = self.img * (1 - b) + hexc(low) * b
        self.img = self.img + np.zeros((H, W, 3), np.float32)

    def lay(self, m, color, alpha=1.0):
        m = np.clip(m * alpha, 0, 1)[..., None]
        self.img = self.img * (1 - m) + hexc(color) * m

    def shape(self, body, color, alpha=1.0, blur=0.0):
        m = mask(body)
        if blur:
            m = cv2.GaussianBlur(m, (0, 0), blur)
        self.lay(m, color, alpha)

    def glow(self, x, y, r, color, power=1.0, squash=1.0):
        yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
        d = np.sqrt(((xx - x) / r) ** 2 + ((yy - y) / (r * squash)) ** 2)
        g = np.exp(-d * d * 2.2) * power
        self.img = 1 - (1 - self.img) * (1 - g[..., None] * hexc(color))

    def clouds(self, color, amount, low, high):
        n = noise(((160, .6), (50, .3), (14, .1)))
        yy = np.linspace(0, 1, H, dtype=np.float32)[:, None]
        m = np.clip((n - .15) * 1.3, 0, 1) * amount * np.clip((yy - low) / .08, 0, 1) * np.clip((high - yy) / .12, 0, 1)
        self.lay(m, color)

    def finish(self, name):
        n = noise(((3, 1.0),)) * 0.010           # a little grain, like old film
        img = np.clip(self.img + n[..., None], 0, 1)
        yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
        v = 1 - 0.38 * (((xx - W / 2) / (W * .62)) ** 2 + ((yy - H * .55) / (H * .7)) ** 2)   # vignette
        img = img * np.clip(v, 0, 1)[..., None]
        Image.fromarray((img * 255).astype(np.uint8)).save(OUT + name + '.png')
        print(OUT + name + '.png')


def ground(p, y0, color):
    pts = [(0, H)]
    for i in range(0, W + 20, 20):
        pts.append((i, y0 + 6 * math.sin(i * 0.013) + 3 * math.sin(i * 0.05 + 1)))
    pts.append((W, H))
    p.shape('<polygon points="%s"/>' % ' '.join('%.1f,%.1f' % q for q in pts), color)


def ruins(p, y0, color, alpha):
    """A distant line of broken roofs and a bare tree."""
    body = ''
    x = 0
    while x < W:
        w = rng.uniform(26, 64)
        h = rng.uniform(12, 40)
        r = rng.random()
        if r < 0.4:      # a broken gable
            body += f'<polygon points="{x},{y0} {x},{y0 - h} {x + w * .3},{y0 - h - 14} {x + w * .45},{y0 - h - 2} {x + w * .6},{y0 - h + 6} {x + w},{y0 - h * .45} {x + w},{y0}"/>'
        elif r < 0.75:   # a roof with a jagged hole
            body += f'<polygon points="{x},{y0} {x},{y0 - h} {x + w * .5},{y0 - h - 16} {x + w},{y0 - h} {x + w},{y0} {x + w * .7},{y0} {x + w * .62},{y0 - h * .5} {x + w * .48},{y0 - h * .2} {x + w * .4},{y0}"/>'
        else:            # a wall with a chimney left standing
            body += f'<rect x="{x}" y="{y0 - h * .6}" width="{w}" height="{h * .6}"/><rect x="{x + w * .2}" y="{y0 - h - 12}" width="8" height="{h + 12}"/>'
        x += w + rng.uniform(4, 40)
    tx = W * .82     # a bare tree, its branches broken
    body += f'<path d="M{tx},{y0} L{tx + 3},{y0 - 70} M{tx + 2},{y0 - 40} L{tx - 18},{y0 - 66} M{tx + 3},{y0 - 52} L{tx + 22},{y0 - 80} M{tx + 1},{y0 - 62} L{tx - 8},{y0 - 92}" stroke="black" stroke-width="4" fill="none"/>'
    p.shape(body, color, alpha, blur=0.8)


def grass(p, y0, color, n=140):
    body = ''
    for i in range(n):
        x = rng.uniform(-10, W + 10)
        h = rng.uniform(14, 46)
        lean = rng.uniform(-12, 12)
        y = y0 + rng.uniform(-4, 14)
        body += f'<path d="M{x - 2.5},{y} Q{x + lean * .4},{y - h * .6} {x + lean},{y - h} Q{x + lean * .3 + 1},{y - h * .55} {x + 2.5},{y} Z"/>'
    p.shape(body, color)


def chrysanthemum(cx, cy, r):
    body = ''
    for k in range(22):
        a = k / 22 * math.tau
        x, y = cx + math.cos(a) * r * .55, cy + math.sin(a) * r * .55 * .75
        body += f'<ellipse cx="{x:.1f}" cy="{y:.1f}" rx="{r * .5:.1f}" ry="{r * .13:.1f}" transform="rotate({math.degrees(a):.1f} {x:.1f} {y:.1f})"/>'
    body += f'<ellipse cx="{cx}" cy="{cy}" rx="{r * .35}" ry="{r * .28}"/>'
    return body


def fallen():
    p = Pic('#15171c', '#3a3530', '#8a6a3e')
    p.clouds('#2a2826', .55, .05, .55)
    p.glow(W * .5, H * .70, 300, '#c08a4a', .55, .35)
    ruins(p, H * .70, '#2b2520', .85)
    ground(p, H * .72, '#16130f')
    cx = W * .5
    top = 250            # the top of the butt
    base = H * .80       # where the rifle goes into the earth
    rifle = (f'<polygon points="{cx - 20},{top} {cx + 20},{top} {cx + 13},{top + 120} {cx + 6},{top + 150} {cx + 5},{base} '
             f'{cx - 5},{base} {cx - 6},{top + 150} {cx - 16},{top + 128}"/>'
             f'<rect x="{cx - 9}" y="{top + 170}" width="18" height="10"/>'            # the band
             f'<rect x="{cx + 6}" y="{top + 150}" width="7" height="16"/>'             # the bolt
             f'<path d="M{cx - 4},{top + 165} q -22,20 -20,52" stroke="black" stroke-width="3" fill="none"/>')   # the sling
    # the helmet, hung on the butt: dome, the flared rim of the German pattern, a dark gap under the rim
    hy = top + 6
    helmet = (f'<path d="M{cx - 70},{hy + 22} C{cx - 70},{hy - 50} {cx - 38},{hy - 78} {cx + 2},{hy - 78} '
              f'C{cx + 44},{hy - 78} {cx + 72},{hy - 46} {cx + 72},{hy + 6} L{cx + 86},{hy + 30} L{cx + 50},{hy + 24} '
              f'L{cx + 44},{hy + 12} L{cx - 50},{hy + 14} L{cx - 58},{hy + 26} Z"/>')
    p.shape(rifle + helmet, '#0d0b09')
    p.shape(f'<path d="M{cx - 64},{hy - 4} C{cx - 56},{hy - 52} {cx - 20},{hy - 70} {cx + 10},{hy - 70}" stroke="white" stroke-width="3" fill="none"/>',
            '#8a6a3e', .35, blur=1.5)        # the last light on the dome
    grass(p, H * .82, '#0b0907', 170)
    flowers = ''
    for (dx, dy, r) in [(-58, 18, 22), (-24, 30, 26), (30, 26, 24), (64, 14, 19), (4, 44, 21), (-90, 36, 16), (94, 38, 17)]:
        flowers += chrysanthemum(cx + dx, base + dy, r)
    stems = ''.join(f'<path d="M{cx + dx},{base + dy + 4} q {dx * .1},30 {dx * .05},70" stroke="black" stroke-width="3" fill="none"/>' for dx, dy, r in
                    [(-58, 18, 0), (-24, 30, 0), (30, 26, 0), (64, 14, 0), (4, 44, 0), (-90, 36, 0), (94, 38, 0)])
    p.shape(stems, '#0b0907')
    p.shape(flowers, '#d9d2bf', .92)
    grass(p, H * .93, '#070605', 90)
    p.finish('fallen')


def honour():
    p = Pic('#14171c', '#36332e', '#7d6440')
    p.clouds('#2a2826', .5, .05, .55)
    p.glow(W * .42, H * .70, 300, '#b88446', .5, .35)
    ruins(p, H * .70, '#2b2520', .85)
    ground(p, H * .72, '#16130f')
    x0, ytop = W * .44, 150
    pole = f'<rect x="{x0 - 5}" y="{ytop}" width="10" height="{H * .84 - ytop}"/><circle cx="{x0}" cy="{ytop - 4}" r="9"/>'
    # a flag that has been through fire: torn at the fly, a hole or two
    fly = []
    for i in range(9):
        fly.append((x0 + 210 + rng.uniform(-30, 8), ytop + 14 + i * 18))
    flag = (f'<path d="M{x0 + 5},{ytop + 10} C{x0 + 70},{ytop - 4} {x0 + 140},{ytop + 26} {x0 + 214},{ytop + 10} '
            + ' '.join(f'L{x:.1f},{y:.1f}' for x, y in fly)
            + f' L{x0 + 190},{ytop + 176} C{x0 + 130},{ytop + 190} {x0 + 70},{ytop + 160} {x0 + 5},{ytop + 172} Z"/>')
    p.shape(pole + flag, '#0d0b09')
    p.shape(f'<circle cx="{x0 + 120}" cy="{ytop + 70}" r="9"/><circle cx="{x0 + 160}" cy="{ytop + 120}" r="6"/>', '#5a4632', .9)
    bags = ''
    for row, (y, n) in enumerate([(H * .745, 7), (H * .705, 6), (H * .665, 5)]):
        for i in range(n):
            x = W * .5 - n * 38 + i * 76 + (row % 2) * 4
            bags += f'<rect x="{x}" y="{y}" width="72" height="34" rx="14"/>'
    p.shape(bags, '#0f0c0a')
    grass(p, H * .86, '#0b0907', 160)
    grass(p, H * .94, '#070605', 90)
    p.finish('honour')


if __name__ == '__main__':
    fallen()
    honour()
