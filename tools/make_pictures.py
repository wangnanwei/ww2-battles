"""Silhouette pictures for the key days of the four battles: black figures against a tinted sky, no faces.
Every shape is drawn here in code. Run from the project folder: python3 tools/make_pictures.py [name ...]
Writes assets/pictures/<name>.png (1212 x 484; shown at half size on the day card)."""
import cairosvg, io, math, sys, numpy as np, cv2
from PIL import Image

W, H = 1212, 484
OUT = 'assets/pictures/'
rng = np.random.default_rng(1937)


# ---------------------------------------------------------------- drawing helpers

def svg_mask(body):
    """An SVG fragment drawn in white on transparent -> float mask 0..1 of the picture size."""
    s = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}">{body}</svg>'
    im = Image.open(io.BytesIO(cairosvg.svg2png(bytestring=s.encode(), output_width=W, output_height=H))).convert('RGBA')
    return np.asarray(im).astype(np.float32)[..., 3] / 255


def noise(scales=((160, .5), (50, .3), (12, .2)), h=H, w=W):
    o = np.zeros((h, w), np.float32)
    for s, k in scales:
        o += cv2.resize(rng.standard_normal((h // s + 3, w // s + 3)).astype(np.float32), (w, h), interpolation=cv2.INTER_CUBIC) * k
    return o


def hexc(c):
    return np.array([int(c[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255


class Pic:
    def __init__(self, top, bottom, horizon=0.62):
        yy = np.linspace(0, 1, H, dtype=np.float32)[:, None, None]
        t = np.clip(yy / horizon, 0, 1) ** 1.3
        self.img = hexc(top) * (1 - t) + hexc(bottom) * t + np.zeros((H, W, 3), np.float32)
        self.sky_b = hexc(bottom)

    def clouds(self, color, amount=.25, low=0.0, high=0.6):
        n = noise(((220, .6), (70, .3), (20, .1)))
        yy = np.linspace(0, 1, H, dtype=np.float32)[:, None]
        m = np.clip((n - .1) * 1.4, 0, 1) * amount * np.clip((yy - low) / .1, 0, 1) * np.clip((high - yy) / .15, 0, 1)
        self.lay(m, color)

    def lay(self, mask, color, alpha=1.0):
        m = np.clip(mask * alpha, 0, 1)[..., None]
        self.img = self.img * (1 - m) + hexc(color) * m

    def shape(self, body, color, alpha=1.0, blur=0.0):
        m = svg_mask(body)
        if blur:
            m = cv2.GaussianBlur(m, (0, 0), blur)
        self.lay(m, color, alpha)

    def glow(self, x, y, r, color, power=1.0, squash=1.0):
        yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
        d = np.sqrt(((xx - x) / r) ** 2 + ((yy - y) / (r * squash)) ** 2)
        g = np.exp(-d * d * 2.2) * power
        self.img = 1 - (1 - self.img) * (1 - g[..., None] * hexc(color))      # screen

    def smoke(self, x, y, height, width, color, alpha=.75, lean=0.35, seed=0):
        """A rising column: soft puffs growing and fading upward, leaning with the wind."""
        r = np.random.default_rng(seed)
        m = np.zeros((H, W), np.float32)
        for i in range(70):
            u = i / 70
            cx = x + lean * height * u + r.normal() * width * .15 * (1 + u)
            cy = y - height * u
            rad = width * (.25 + 1.1 * u) * r.uniform(.7, 1.2)
            cv2.circle(m, (int(cx), int(cy)), int(rad), float((1 - u) ** .7 * r.uniform(.5, 1)), -1, lineType=cv2.LINE_AA)
        m = cv2.GaussianBlur(m, (0, 0), width * .35)
        m *= np.clip(noise(((40, .6), (12, .4))) * .5 + .8, 0, 1.3)
        self.lay(np.clip(m, 0, 1), color, alpha)

    def haze(self, y0, y1, color, alpha):
        yy = np.linspace(0, 1, H, dtype=np.float32)[:, None] * H
        m = np.clip(1 - np.abs(yy - (y0 + y1) / 2) / ((y1 - y0) / 2), 0, 1) ** 1.5 + np.zeros((H, W), np.float32)
        self.lay(m, color, alpha)

    def finish(self, name, tint=(1.0, .96, .88), grain=.035):
        im = self.img
        g = im.mean(2, keepdims=True)
        im = g + (im - g) * .8                       # a little less colour: old photographs
        im = im * np.array(tint, np.float32)
        yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
        v = 1 - .38 * (((xx - W / 2) / (W * .62)) ** 2 + ((yy - H / 2) / (H * .7)) ** 2)
        im = im * np.clip(v, 0, 1)[..., None]
        im = im + rng.standard_normal((H, W, 1)).astype(np.float32) * grain
        Image.fromarray((np.clip(im, 0, 1) * 255).astype(np.uint8)).save(OUT + name + '.png')
        print(OUT + name + '.png')


# ---------------------------------------------------------------- shapes

def cap(x1, y1, x2, y2, w1, w2):
    """A limb: a capsule from one joint to the next."""
    a = math.atan2(y2 - y1, x2 - x1); n = (-math.sin(a), math.cos(a)); r1, r2 = w1 / 2, w2 / 2
    return (f'<path d="M{x1+n[0]*r1:.1f} {y1+n[1]*r1:.1f} L{x2+n[0]*r2:.1f} {y2+n[1]*r2:.1f} A{r2} {r2} 0 0 0 {x2-n[0]*r2:.1f} {y2-n[1]*r2:.1f} '
            f'L{x1-n[0]*r1:.1f} {y1-n[1]*r1:.1f} A{r1} {r1} 0 0 0 {x1+n[0]*r1:.1f} {y1+n[1]*r1:.1f}z" fill="white"/>')


def poly(pts):
    return '<path d="M' + ' L'.join(f'{x:.1f} {y:.1f}' for x, y in pts) + 'z" fill="white"/>'


def circ(x, y, r):
    return f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r:.1f}" fill="white"/>'


def line(x1, y1, x2, y2, w):
    return f'<path d="M{x1:.1f} {y1:.1f} L{x2:.1f} {y2:.1f}" stroke="white" stroke-width="{w:.1f}" stroke-linecap="round"/>'


# Poses: joints in a figure 1.0 tall standing (feet at 0, head top at -1), x forward = +.
POSES = {
    'stand':   dict(neck=(0, -.80), hip=(0, -.47), kb=(-.02, -.24), fb=(-.03, 0), kf=(.03, -.24), ff=(.05, 0)),
    'advance': dict(neck=(.16, -.74), hip=(0, -.46), kb=(-.12, -.25), fb=(-.25, -.02), kf=(.14, -.27), ff=(.16, 0)),
    'charge':  dict(neck=(.22, -.70), hip=(0, -.44), kb=(-.16, -.22), fb=(-.32, -.06), kf=(.17, -.26), ff=(.22, 0)),
    'march':   dict(neck=(.05, -.80), hip=(0, -.47), kb=(-.06, -.24), fb=(-.12, 0), kf=(.07, -.24), ff=(.11, 0)),
    'crouch':  dict(neck=(.12, -.58), hip=(-.04, -.28), kb=(.12, -.22), fb=(.08, 0), kf=(-.02, -.02), ff=(-.2, 0)),
    'trudge':  dict(neck=(.10, -.76), hip=(0, -.46), kb=(-.05, -.24), fb=(-.09, 0), kf=(.06, -.25), ff=(.08, 0)),
}


def figure(x, y, h, pose='stand', head='m35', arms='port', flip=False, pack=True, straw=False, rifle=True, coat=False):
    """A soldier in profile, feet at (x, y), h pixels tall. arms: port (rifle across the chest), aim, slung, overhead, pole."""
    p = POSES[pose]; s = -1 if flip else 1
    J = lambda k: (x + s * p[k][0] * h, y + p[k][1] * h)
    neck, hip = J('neck'), J('hip')
    w = h * .112
    out = []
    # legs, with puttees: thinner at the shin
    for k, f in (('kb', 'fb'), ('kf', 'ff')):
        kn, ft = J(k), J(f)
        out += [cap(*hip, *kn, w * .62, w * .5), cap(*kn, *ft, w * .48, w * .36),
                poly([(ft[0] - s * w * .2, ft[1] - w * .25), (ft[0] + s * w * .55, ft[1] - w * .12), (ft[0] + s * w * .6, ft[1] + w * .05), (ft[0] - s * w * .25, ft[1] + w * .05)])]
    # body: tunic flaring a little at the hips; a long coat reaches the knees
    ax, ay = neck[0] - hip[0], neck[1] - hip[1]; L = math.hypot(ax, ay); nx, ny = -ay / L, ax / L
    low = 1.25 if coat else 1.0
    out.append(poly([(neck[0] + nx * w * .55, neck[1] + ny * w * .55), (neck[0] - nx * w * .5, neck[1] - ny * w * .5),
                     (hip[0] - nx * w * .62 - ax * .12 * low, hip[1] - ny * w * .62 - ay * .12 * low + (h * .12 if coat else 0)),
                     (hip[0] + nx * w * .62 - ax * .12 * low, hip[1] + ny * w * .62 - ay * .12 * low + (h * .12 if coat else 0))]))
    out.append(cap(*neck, *hip, w * 1.05, w * 1.15))
    # head and headgear
    hx, hy = neck[0] + (neck[0] - hip[0]) * .18 + s * h * .01, neck[1] - h * .09
    out.append(circ(hx, hy, h * .055))
    r = h * .064
    if head == 'm35':        # German helmet: dome, short visor, flared skirt at the back
        out.append(f'<path d="M{hx - s*r*1.25:.1f} {hy + r*.55:.1f} Q{hx - s*r*1.2:.1f} {hy - r*1.25:.1f} {hx + s*r*.25:.1f} {hy - r*1.05:.1f} '
                   f'Q{hx + s*r*1.15:.1f} {hy - r*.7:.1f} {hx + s*r*1.25:.1f} {hy + r*.05:.1f} L{hx + s*r*.95:.1f} {hy + r*.15:.1f} '
                   f'L{hx - s*r*.7:.1f} {hy + r*.25:.1f} Q{hx - s*r*1.1:.1f} {hy + r*.45:.1f} {hx - s*r*1.45:.1f} {hy + r*.75:.1f}z" fill="white"/>')
    elif head == 'jp':       # round helmet with a small rim
        out.append(f'<path d="M{hx - s*r*1.15:.1f} {hy + r*.35:.1f} Q{hx - s*r*1.1:.1f} {hy - r*1.2:.1f} {hx + s*r*.1:.1f} {hy - r*1.1:.1f} '
                   f'Q{hx + s*r*1.1:.1f} {hy - r*1.0:.1f} {hx + s*r*1.15:.1f} {hy + r*.3:.1f} L{hx + s*r*1.35:.1f} {hy + r*.45:.1f} L{hx - s*r*1.35:.1f} {hy + r*.45:.1f}z" fill="white"/>')
    elif head == 'cap':      # soft cap with a short peak
        out.append(poly([(hx - s * r * 1.05, hy - r * .1), (hx - s * r * .9, hy - r * 1.15), (hx + s * r * .8, hy - r * 1.1), (hx + s * r * 1.0, hy - r * .35),
                         (hx + s * r * 1.45, hy - r * .2), (hx + s * r * .9, hy + r * .05)]))
    if straw:               # straw hat hung on the back
        bx, by = neck[0] - s * w * .9, neck[1] + h * .05
        out.append(f'<ellipse cx="{bx:.1f}" cy="{by:.1f}" rx="{h*.04:.1f}" ry="{h*.15:.1f}" transform="rotate({s*-18} {bx:.1f} {by:.1f})" fill="white"/>')
    if pack:                # pack and blanket roll
        bx, by = neck[0] - s * w * .75 + (hip[0] - neck[0]) * .3, neck[1] + (hip[1] - neck[1]) * .3
        out.append(f'<rect x="{bx - w*.55:.1f}" y="{by - h*.06:.1f}" width="{w*1.1:.1f}" height="{h*.17:.1f}" rx="{w*.25:.1f}" '
                   f'transform="rotate({math.degrees(math.atan2(ax, -ay)):.1f} {bx:.1f} {by:.1f})" fill="white"/>')
    # arms and rifle
    sh = (neck[0] + (hip[0] - neck[0]) * .1, neck[1] + (hip[1] - neck[1]) * .1)
    if arms == 'port':
        hand1 = (sh[0] + s * h * .17, sh[1] + h * .12); hand2 = (sh[0] + s * h * .02, sh[1] + h * .26)
        el = (sh[0] + s * h * .04, sh[1] + h * .19)
        out += [cap(*sh, *el, w * .5, w * .42), cap(*el, *hand1, w * .42, w * .34), cap(*sh, *hand2, w * .48, w * .36)]
        if rifle:
            out += [line(hand2[0] - s * h * .08, hand2[1] + h * .07, hand1[0] + s * h * .26, hand1[1] - h * .26, h * .022)]
    elif arms == 'aim':
        hand1 = (sh[0] + s * h * .3, sh[1] + h * .02); hand2 = (sh[0] + s * h * .06, sh[1] + h * .02)
        out += [cap(*sh, sh[0] + s * h * .16, sh[1] + h * .09, w * .5, w * .4), cap(sh[0] + s * h * .16, sh[1] + h * .09, *hand1, w * .4, w * .34),
                cap(*sh, sh[0] - s * h * .02, sh[1] + h * .11, w * .48, w * .4), cap(sh[0] - s * h * .02, sh[1] + h * .11, *hand2, w * .4, w * .34)]
        if rifle:
            out.append(line(sh[0] - s * h * .05, sh[1] + h * .03, sh[0] + s * h * .62, sh[1] - h * .01, h * .024))
    elif arms == 'slung':   # rifle on the shoulder, muzzle up and back; the other arm swinging
        out += [cap(*sh, sh[0] + s * h * .06, sh[1] + h * .16, w * .5, w * .4), cap(sh[0] + s * h * .06, sh[1] + h * .16, sh[0] + s * h * .12, sh[1] + h * .3, w * .4, w * .32)]
        if rifle:
            out.append(line(sh[0] + s * h * .08, sh[1] + h * .18, sh[0] - s * h * .22, sh[1] - h * .42, h * .022))
    elif arms == 'overhead':  # wading: the rifle held up out of the water
        top = hy - h * .2
        for dx, ex in ((.16, .14), (-.1, -.13)):
            el = (sh[0] + s * h * ex, sh[1] - h * .06)
            out += [cap(*sh, *el, w * .5, w * .4), cap(*el, sh[0] + s * h * dx, top, w * .4, w * .32)]
        if rifle:
            out.append(line(sh[0] - s * h * .3, top + h * .01, sh[0] + s * h * .42, top - h * .02, h * .026))
    elif arms == 'pole':     # holding a flag pole upright
        out += [cap(*sh, sh[0] + s * h * .14, sh[1] + h * .08, w * .5, w * .38), cap(*sh, sh[0] + s * h * .12, sh[1] - h * .12, w * .48, w * .36)]
    return ''.join(out)


def tank(x, y, L, flip=False):
    """A light tank, side view (a small two-man tank of the 1930s): rounded track, low hull, small turret with a gun."""
    s = -1 if flip else 1; h = L * .42
    X = lambda u: x + s * u * L
    out = [f'<rect x="{min(X(0), X(1)):.1f}" y="{y - h * .42:.1f}" width="{L:.1f}" height="{h * .42:.1f}" rx="{h * .21:.1f}" fill="white"/>']
    out.append(poly([(X(.06), y - h * .38), (X(.12), y - h * .7), (X(.9), y - h * .7), (X(.98), y - h * .5), (X(.96), y - h * .38)]))
    out.append(poly([(X(.4), y - h * .68), (X(.44), y - h * 1.02), (X(.7), y - h * 1.02), (X(.76), y - h * .68)]))
    out.append(line(X(.72), y - h * .86, X(1.1), y - h * .88, L * .035))
    out.append(line(X(.2), y - h * .72, X(.16), y - h * 1.15, L * .01))    # aerial
    return ''.join(out)


def ship(x, y, L, flip=False):
    """A destroyer or cruiser on the horizon: hull, superstructure, two funnels, guns."""
    s = -1 if flip else 1; h = L * .12
    X = lambda u: x + s * u * L
    out = [poly([(X(0), y - h * .9), (X(.03), y), (X(.92), y), (X(1.0), y - h * 1.1), (X(.6), y - h * .95), (X(.2), y - h * .95)])]
    out.append(poly([(X(.35), y - h * .9), (X(.37), y - h * 2.2), (X(.47), y - h * 2.5), (X(.52), y - h * 2.2), (X(.6), y - h * .9)]))
    for u in (.42, .62):
        out.append(poly([(X(u), y - h * .9), (X(u + .01), y - h * 2.8), (X(u + .05), y - h * 2.8), (X(u + .06), y - h * .9)]))
    out.append(line(X(.47), y - h * 2.4, X(.47), y - h * 4.2, L * .006))
    for u in (.15, .82):
        out.append(poly([(X(u - .03), y - h * .9), (X(u - .02), y - h * 1.5), (X(u + .04), y - h * 1.5), (X(u + .05), y - h * .9)]))
        out.append(line(X(u), y - h * 1.3, X(u + .1 * (1 if u < .5 else -1) * -1 + .08), y - h * 1.45, L * .008))
    return ''.join(out)


def boat(x, y, L, men=6, flip=False):
    """A landing boat crowded with helmets."""
    s = -1 if flip else 1; h = L * .2
    X = lambda u: x + s * u * L
    out = [poly([(X(0), y - h * .9), (X(.08), y), (X(.85), y), (X(1.0), y - h * 1.15), (X(.95), y - h * 1.2)])]
    for i in range(men):
        u = .15 + i * .7 / max(1, men - 1)
        out.append(f'<ellipse cx="{X(u):.1f}" cy="{y - h * 1.1:.1f}" rx="{L * .035:.1f}" ry="{L * .03:.1f}" fill="white"/>')
    return ''.join(out)


def rowboat(x, y, L, men=3, flip=False):
    s = -1 if flip else 1; h = L * .14
    X = lambda u: x + s * u * L
    out = [poly([(X(0), y - h), (X(.1), y), (X(.9), y), (X(1.0), y - h * 1.1)])]
    for i in range(men):
        u = .25 + i * .4 / max(1, men - 1)
        out.append(f'<ellipse cx="{X(u):.1f}" cy="{y - h * 1.3:.1f}" rx="{L * .05:.1f}" ry="{L * .05:.1f}" fill="white"/>')
        out.append(f'<rect x="{X(u) - L * .045:.1f}" y="{y - h * 1.3:.1f}" width="{L * .09:.1f}" height="{h * .5:.1f}" fill="white"/>')
    out.append(figure(X(.82), y - h * .8, L * .42, 'stand', 'm35', 'pole', flip, pack=False))
    out.append(line(X(.95), y - h * 4.2, X(.6), y + h * 1.6, L * .012))    # a pole pushing the boat
    return ''.join(out)


def roofs(y, x0, x1, base, var, seed, town=True):
    """A row of low tiled houses and walls, with gaps; the skyline of a village or a lane of the city."""
    r = np.random.default_rng(seed); out = []; x = x0
    while x < x1:
        w = r.uniform(.6, 1.6) * base; hh = base * r.uniform(.45, .9) * var
        if town and r.random() < .7:            # gable roof
            out.append(poly([(x, y), (x, y - hh), (x + w * .5, y - hh - base * .35), (x + w, y - hh), (x + w, y)]))
        else:
            out.append(poly([(x, y), (x, y - hh * .7), (x + w, y - hh * .7), (x + w, y)]))
        x += w + (r.uniform(0, .5) * base if r.random() < .3 else 0)
    return ''.join(out)


def city(y, x0, x1, base, seed):
    """A Shanghai lane quarter: two-storey houses with curved gables, flat roofs with parapets, chimneys, poles and wires."""
    r = np.random.default_rng(seed); out = []; x = x0; poles = []
    while x < x1:
        w = r.uniform(.7, 1.5) * base; hh = base * r.uniform(.8, 1.3)
        k = r.random()
        if k < .45:      # a curved (horse-head) gable
            out.append(f'<path d="M{x:.1f} {y} L{x:.1f} {y - hh:.1f} Q{x + w * .1:.1f} {y - hh - base * .45:.1f} {x + w * .5:.1f} {y - hh - base * .5:.1f} '
                       f'Q{x + w * .9:.1f} {y - hh - base * .45:.1f} {x + w:.1f} {y - hh:.1f} L{x + w:.1f} {y}z" fill="white"/>')
        elif k < .75:    # a pitched roof seen along the ridge
            out.append(poly([(x, y), (x, y - hh), (x + w * .15, y - hh - base * .3), (x + w * .85, y - hh - base * .3), (x + w, y - hh), (x + w, y)]))
        else:            # flat roof with a parapet
            hh *= 1.3
            out.append(poly([(x, y), (x, y - hh), (x + w * .1, y - hh), (x + w * .1, y - hh - base * .1), (x + w * .9, y - hh - base * .1), (x + w * .9, y - hh), (x + w, y - hh), (x + w, y)]))
        if r.random() < .35:
            cx = x + w * r.uniform(.2, .8)
            out.append(f'<rect x="{cx:.1f}" y="{y - hh - base * .7:.1f}" width="{base * .1:.1f}" height="{base * .5:.1f}" fill="white"/>')
        if r.random() < .25:
            poles.append(x + w)
        x += w + (r.uniform(.05, .3) * base if r.random() < .25 else 0)
    for px in poles:
        out.append(line(px, y, px, y - base * 2.4, base * .05) + line(px - base * .25, y - base * 2.2, px + base * .25, y - base * 2.2, base * .04))
    for a, b in zip(poles, poles[1:]):
        out.append(f'<path d="M{a:.1f} {y - base * 2.2:.1f} Q{(a + b) / 2:.1f} {y - base * 1.9:.1f} {b:.1f} {y - base * 2.2:.1f}" stroke="white" stroke-width="1.2" fill="none"/>')
    return ''.join(out)


def ruins(y, x0, x1, base, seed):
    """Broken walls: jagged tops, empty windows, a bare beam or two."""
    r = np.random.default_rng(seed); out = []; x = x0
    while x < x1:
        w = r.uniform(.8, 1.8) * base; hh = base * r.uniform(.6, 1.6)
        pts = [(x, y)]
        n = int(r.integers(3, 7))
        for i in range(n + 1):
            pts.append((x + w * i / n, y - hh * r.uniform(.45, 1.0)))
        pts.append((x + w, y))
        out.append(poly(pts))
        if r.random() < .5:
            out.append(line(x + w * .3, y - hh * .9, x + w * .3 + r.uniform(-.5, .5) * base, y - hh * 1.4, base * .06))
        x += w + r.uniform(.2, 1.2) * base
    return ''.join(out)


def trees(y, x0, x1, size, seed, density=.5):
    r = np.random.default_rng(seed); out = []; x = x0
    while x < x1:
        if r.random() < density:
            s = size * r.uniform(.6, 1.3)
            out.append(line(x, y, x, y - s * .6, s * .07))
            for k in range(4):
                out.append(f'<ellipse cx="{x + r.uniform(-.25, .25) * s:.1f}" cy="{y - s * r.uniform(.6, 1.0):.1f}" rx="{s * r.uniform(.2, .35):.1f}" ry="{s * r.uniform(.15, .28):.1f}" fill="white"/>')
        x += size * r.uniform(.3, 1.2)
    return ''.join(out)


def ground(y, amp, seed, x0=0, x1=W):
    r = np.random.default_rng(seed); pts = [(x0, H)]
    for i in range(41):
        u = i / 40
        pts.append((x0 + (x1 - x0) * u, y + amp * (math.sin(u * 7 + seed) * .5 + r.uniform(-.5, .5))))
    pts.append((x1, H))
    return poly(pts)


def sandbags(x, y, w, rows=3, size=14):
    out = []
    for j in range(rows):
        k = 0
        xx = x + (size * .5 if j % 2 else 0)
        while xx < x + w - size * .3:
            out.append(f'<ellipse cx="{xx + size * .5:.1f}" cy="{y - size * .32 - j * size * .55:.1f}" rx="{size * .58:.1f}" ry="{size * .32:.1f}" fill="white"/>')
            xx += size * 1.02
    return ''.join(out)


def wire(x0, x1, y, h):
    out = []
    x = x0
    while x < x1:
        out.append(line(x, y, x - h * .2, y - h, 2.2))
        x += h * 1.4
    out.append(f'<path d="M{x0} {y - h * .8} ' + ' '.join(f'Q{x0 + (i + .5) * h * .7:.1f} {y - h * (1.05 if i % 2 else .6):.1f} {x0 + (i + 1) * h * .7:.1f} {y - h * .8:.1f}' for i in range(int((x1 - x0) / (h * .7)))) + '" stroke="white" stroke-width="1.2" fill="none"/>')
    return ''.join(out)


INK = '#0d0c0b'


# ---------------------------------------------------------------- more shapes: weather, aircraft, people who are not soldiers

def rain(p, angle=12, n=900, length=(30, 70), color='#c9ccd0', alpha=.28, seed=0, y0=0, y1=H):
    """Streaks of rain, slanting with the wind."""
    r = np.random.default_rng(seed); m = np.zeros((H, W), np.float32)
    dx = math.tan(math.radians(angle))
    for i in range(n):
        x = r.uniform(-60, W + 60); y = r.uniform(y0 - 40, y1); L = r.uniform(*length)
        cv2.line(m, (int(x), int(y)), (int(x + dx * L), int(y + L)), float(r.uniform(.4, 1)), 1, cv2.LINE_AA)
    p.lay(cv2.GaussianBlur(m, (0, 0), .7), color, alpha)


def plane(x, y, L, flip=False, tilt=0):
    """A twin-engined bomber of the 1930s seen from below and a little behind: long wing, fuselage, tail."""
    s = -1 if flip else 1
    X = lambda u, v: (x + s * u * L * math.cos(math.radians(tilt)) - v * L * math.sin(math.radians(tilt)), y + v * L + s * u * L * math.sin(math.radians(tilt)) * .3)
    out = [poly([X(-.5, -.02), X(.45, -.035), X(.52, 0), X(.45, .03), X(-.5, .025), X(-.55, 0)])]     # fuselage
    out.append(poly([X(.05, -.02), X(-.05, -.62), X(-.15, -.62), X(-.12, -.02), X(-.12, .02), X(-.15, .62), X(-.05, .62), X(.05, .02)]))   # wing
    out.append(poly([X(-.42, -.01), X(-.5, -.2), X(-.56, -.2), X(-.53, 0), X(-.56, .2), X(-.5, .2), X(-.42, .01)]))   # tail
    for v in (-.25, .25):
        out.append(poly([X(.12, v - .04), X(.12, v + .04), X(-.12, v + .03), X(-.12, v - .03)]))      # engines
    return ''.join(out)


def bust(x, y, s, hat='bare'):
    """A person seen from behind, head and shoulders: y is the bottom of the frame, s the width of the shoulders."""
    hy = y - s * 1.05; r = s * .2
    out = [f'<path d="M{x - s * .55:.1f} {y + 2} L{x - s * .52:.1f} {y - s * .6:.1f} Q{x - s * .5:.1f} {y - s * .82:.1f} {x - s * .2:.1f} {y - s * .86:.1f} '
           f'L{x + s * .2:.1f} {y - s * .86:.1f} Q{x + s * .5:.1f} {y - s * .82:.1f} {x + s * .52:.1f} {y - s * .6:.1f} L{x + s * .55:.1f} {y + 2}z" fill="white"/>',
           f'<rect x="{x - r * .55:.1f}" y="{hy:.1f}" width="{r * 1.1:.1f}" height="{s * .3:.1f}" fill="white"/>', circ(x, hy, r)]
    if hat == 'felt':        # a felt hat: crown and brim
        out.append(f'<ellipse cx="{x:.1f}" cy="{hy - r * .45:.1f}" rx="{r * 1.75:.1f}" ry="{r * .28:.1f}" fill="white"/>')
        out.append(f'<rect x="{x - r * .95:.1f}" y="{hy - r * 1.35:.1f}" width="{r * 1.9:.1f}" height="{r:.1f}" rx="{r * .3:.1f}" fill="white"/>')
    elif hat == 'cap':
        out.append(f'<ellipse cx="{x:.1f}" cy="{hy - r * .5:.1f}" rx="{r * 1.15:.1f}" ry="{r * .7:.1f}" fill="white"/>')
    elif hat == 'helmet':    # the back of a German-style helmet: dome and flared skirt
        out.append(f'<path d="M{x - r * 1.45:.1f} {hy + r * .55:.1f} Q{x - r * 1.3:.1f} {hy - r * 1.35:.1f} {x:.1f} {hy - r * 1.35:.1f} Q{x + r * 1.3:.1f} {hy - r * 1.35:.1f} {x + r * 1.45:.1f} {hy + r * .55:.1f}z" fill="white"/>')
    elif hat == 'straw':     # a wide conical straw hat
        out.append(poly([(x - r * 2.3, hy - r * .1), (x, hy - r * 1.6), (x + r * 2.3, hy - r * .1), (x, hy + r * .1)]))
    elif hat == 'bun':       # hair gathered at the back
        out.append(circ(x, hy + r * .55, r * .5))
    return ''.join(out)


def walker(x, y, h, flip=False, load='none', hat='straw', gown=True, child=False):
    """A civilian walking, in profile, with no face: a long gown or jacket, a load on the back or on a carrying pole."""
    if child:
        h *= .55
    body = figure(x, y, h, 'trudge', 'none', 'none', flip, pack=False, rifle=False, coat=gown)
    s = -1 if flip else 1
    p = POSES['trudge']
    neck = (x + s * p['neck'][0] * h, y + p['neck'][1] * h)
    hip = (x + s * p['hip'][0] * h, y + p['hip'][1] * h)
    hx, hy = neck[0] + (neck[0] - hip[0]) * .18 + s * h * .01, neck[1] - h * .09
    r = h * .064
    if hat == 'straw':
        body += poly([(hx - r * 2.1, hy - r * .2), (hx, hy - r * 1.7), (hx + r * 2.1, hy - r * .2), (hx, hy + r * .05)])
    elif hat == 'scarf':
        body += f'<ellipse cx="{hx - s * r * .3:.1f}" cy="{hy - r * .2:.1f}" rx="{r * 1.2:.1f}" ry="{r * 1.1:.1f}" fill="white"/>'
    elif hat == 'felt':
        body += f'<ellipse cx="{hx:.1f}" cy="{hy - r * .55:.1f}" rx="{r * 1.6:.1f}" ry="{r * .25:.1f}" fill="white"/>' + \
                f'<rect x="{hx - r * .85:.1f}" y="{hy - r * 1.4:.1f}" width="{r * 1.7:.1f}" height="{r * .95:.1f}" rx="{r * .3:.1f}" fill="white"/>'
    sh = (neck[0], neck[1] + h * .04)
    if load == 'pole':       # a carrying pole across the shoulder, a bundle or basket swinging at each end
        a, b = (sh[0] - s * h * .42, sh[1] + h * .02), (sh[0] + s * h * .42, sh[1] - h * .01)
        body += line(*a, *b, h * .02) + cap(*sh, sh[0] + s * h * .2, sh[1] + h * .02, h * .05, h * .04)
        for (ex, ey) in (a, b):
            body += line(ex, ey, ex, ey + h * .22, h * .008)
            body += f'<ellipse cx="{ex:.1f}" cy="{ey + h * .3:.1f}" rx="{h * .11:.1f}" ry="{h * .09:.1f}" fill="white"/>'
    elif load == 'bundle':   # a cloth bundle on the back, an arm up to hold it
        body += f'<ellipse cx="{sh[0] - s * h * .12:.1f}" cy="{sh[1] + h * .06:.1f}" rx="{h * .13:.1f}" ry="{h * .14:.1f}" fill="white"/>'
        body += cap(*sh, sh[0] - s * h * .05, sh[1] - h * .04, h * .05, h * .04)
    elif load == 'hand':     # arm down, holding a small case
        body += cap(*sh, sh[0] + s * h * .04, sh[1] + h * .3, h * .05, h * .04)
        body += f'<rect x="{sh[0] + s * h * .04 - h * .07:.1f}" y="{sh[1] + h * .3:.1f}" width="{h * .14:.1f}" height="{h * .1:.1f}" rx="{h * .01:.1f}" fill="white"/>'
    else:
        body += cap(*sh, sh[0] + s * h * .06, sh[1] + h * .28, h * .05, h * .04)
    return body


def cart(x, y, L, flip=False):
    """A two-wheeled handcart piled with household things."""
    s = -1 if flip else 1; X = lambda u: x + s * u * L
    out = [poly([(X(0), y - L * .32), (X(.75), y - L * .32), (X(.75), y - L * .22), (X(0), y - L * .22)])]
    out.append(f'<path d="M{X(.05):.1f} {y - L * .32:.1f} Q{X(.2):.1f} {y - L * .7:.1f} {X(.4):.1f} {y - L * .62:.1f} Q{X(.6):.1f} {y - L * .75:.1f} {X(.72):.1f} {y - L * .32:.1f}z" fill="white"/>')
    out.append(f'<circle cx="{X(.38):.1f}" cy="{y - L * .2:.1f}" r="{L * .2:.1f}" fill="none" stroke="white" stroke-width="{L * .03:.1f}"/>')
    out.append(line(X(.38), y - L * .4, X(.38), y, L * .02) + line(X(.18), y - L * .2, X(.58), y - L * .2, L * .02))
    out.append(line(X(.75), y - L * .27, X(1.05), y - L * .1, L * .025))       # the shafts
    return ''.join(out)


def temple(x, y, w):
    """A Jiangnan temple hall: a heavy roof with sweeping, upturned eaves and a ridge with end ornaments."""
    h = w * .55
    out = [f'<rect x="{x - w * .38:.1f}" y="{y - h * .45:.1f}" width="{w * .76:.1f}" height="{h * .45:.1f}" fill="white"/>']
    out.append(f'<path d="M{x - w * .58:.1f} {y - h * .52:.1f} Q{x - w * .45:.1f} {y - h * .5:.1f} {x - w * .36:.1f} {y - h * .62:.1f} L{x - w * .22:.1f} {y - h * .95:.1f} '
               f'L{x + w * .22:.1f} {y - h * .95:.1f} L{x + w * .36:.1f} {y - h * .62:.1f} Q{x + w * .45:.1f} {y - h * .5:.1f} {x + w * .58:.1f} {y - h * .52:.1f} '
               f'Q{x + w * .5:.1f} {y - h * .43:.1f} {x + w * .4:.1f} {y - h * .45:.1f} L{x - w * .4:.1f} {y - h * .45:.1f} Q{x - w * .5:.1f} {y - h * .43:.1f} {x - w * .58:.1f} {y - h * .52:.1f}z" fill="white"/>')
    out.append(f'<rect x="{x - w * .25:.1f}" y="{y - h * 1.0:.1f}" width="{w * .5:.1f}" height="{h * .07:.1f}" fill="white"/>')
    for k in (-1, 1):        # the ridge ends turn up a little
        out.append(poly([(x + k * w * .21, y - h * .93), (x + k * w * .27, y - h * 1.07), (x + k * w * .25, y - h * .93)]))
    return ''.join(out)


def flames(x0, x1, y, h, seed):
    """Tongues of fire along a roofline: a ragged edge rising and falling."""
    r = np.random.default_rng(seed); pts = [(x0, y)]
    x = x0
    while x < x1:
        w = r.uniform(.15, .45) * h
        pts += [(x + w * .3, y - h * r.uniform(.15, .45)), (x + w * .55, y - h * r.uniform(.5, 1.0)), (x + w * .8, y - h * r.uniform(.15, .4))]
        x += w
    pts.append((x1, y))
    return poly(pts)


def mirror(p, top, bottom, axis, alpha=.5, wobble=3.0):
    """The picture above `axis` reflected into the water below it, rippling and darker."""
    src = p.img.copy()
    for yy in range(top, bottom):
        sy = 2 * axis - yy
        if 0 <= sy < H:
            sh = int(math.sin(yy * .9) * wobble * (yy - top) / max(1, bottom - top))
            row = np.roll(src[sy], sh, axis=0)
            k = alpha * (1 - (yy - top) / max(1, bottom - top)) ** .7
            p.img[yy] = p.img[yy] * (1 - k) + row * k


# ---------------------------------------------------------------- the pictures

def shanghai_0813():
    """August 13: the Bazi Bridge over a creek in Zhabei, sandbags across it, a sentry; smoke rising beyond. Seen from the water."""
    p = Pic('#6d665a', '#cdb894', .7)
    p.clouds('#4d463c', .3, 0, .45)
    p.smoke(300, 300, 200, 22, '#3d362f', .55, .5, seed=81)
    p.smoke(980, 290, 170, 18, '#3d362f', .45, .5, seed=82)
    p.shape(city(300, -20, W + 20, 42, 83), '#5d554a')
    p.shape(city(330, -20, 420, 54, 84) + city(330, 800, W + 20, 54, 85), '#3a342d')
    p.shape('<rect x="0" y="330" width="1212" height="160" fill="white"/>', '#4b4a44', .85)          # the creek
    p.shape(''.join(f'<rect x="{x}" y="{y}" width="{w}" height="2" fill="white"/>' for x, y, w in ((60, 370, 180), (900, 380, 220), (320, 420, 140), (700, 440, 260))), '#a8a08a', .35)
    # the bridge: a flat stone span on piers, with a low parapet; the sandbag barricade on it
    br = '<path d="M330 300 L880 300 L880 318 L330 318z" fill="white"/>' + ''.join(f'<rect x="{x}" y="318" width="26" height="70" fill="white"/>' for x in (420, 560, 700))
    br += ''.join(f'<rect x="{330 + i * 22}" y="282" width="6" height="18" fill="white"/>' for i in range(26)) + '<rect x="330" y="280" width="550" height="5" fill="white"/>'
    br += '<path d="M250 340 L330 300 L330 318 L270 348z" fill="white"/><path d="M960 340 L880 300 L880 318 L940 348z" fill="white"/>'
    p.shape(br, '#1d1b18')
    p.shape(sandbags(560, 300, 150, 3, 16), INK)
    p.shape(figure(600, 250, 52, 'stand', 'm35', 'port') + figure(690, 252, 50, 'crouch', 'm35', 'aim'), INK)
    mirror(p, 330, 484, 322, .35, 4)
    r = np.random.default_rng(86)
    p.shape(''.join(line(x, 484, x + r.uniform(-25, 15), 484 - r.uniform(50, 150), 3) for x in range(0, 260, 7)) +
            ''.join(line(x, 484, x + r.uniform(-15, 25), 484 - r.uniform(30, 90), 3) for x in range(1000, 1212, 8)), INK)     # reeds on the near bank
    p.finish('shanghai_0813', tint=(1.0, .97, .9))


def shanghai_0814():
    """August 14: inside a house in Zhabei, a machine gun at a window behind sandbags; the street outside burning. Close."""
    p = Pic('#7a5536', '#e0a462', .9)
    for i, x in enumerate((360, 620, 860)):
        p.smoke(x, 330, 300, 40, '#2a211b', .8, .45, seed=90 + i)
    p.shape(city(360, 200, 1000, 60, 91), '#4a3a2c')
    p.glow(600, 360, 200, '#ff9a40', .55, .5)
    p.shape(ruins(420, 200, 1000, 70, 92), '#261f19')
    # the room: everything but the window is dark wall; a broken frame and a cross bar
    room = '<path d="M0 0 L1212 0 L1212 484 L0 484z M260 70 L950 70 L950 420 L260 420z" fill="white" fill-rule="evenodd"/>'
    room += '<rect x="596" y="70" width="18" height="350" fill="white"/><rect x="260" y="230" width="336" height="14" fill="white"/>'
    room += poly([(614, 244), (950, 236), (950, 252), (760, 262), (614, 258)])
    p.shape(room, '#16120f')
    p.shape(sandbags(250, 430, 710, 4, 34), '#0b0a09')
    # the gun on its tripod, the barrel with its jacket out over the sill
    gun = line(560, 318, 860, 300, 15) + line(860, 300, 900, 298, 7) + '<rect x="470" y="300" width="110" height="38" rx="6" fill="white"/>'
    gun += line(520, 336, 470, 420, 9) + line(530, 336, 590, 420, 9)
    p.shape(gun, '#0a0908')
    p.glow(905, 298, 26, '#ffd090', .9)
    p.shape(bust(330, 500, 190, 'helmet') + bust(1010, 510, 230, 'helmet'), '#050404')
    p.finish('shanghai_0814', tint=(1.0, .95, .88))


def shanghai_0815():
    """August 15–16: the typhoon. Soldiers wait under the eaves of a lane of terraced houses while the rain comes down. 【typhoon: 史实】"""
    p = Pic('#3e4246', '#7d8084', .5)
    p.clouds('#2a2d30', .55, 0, .5)
    # the lane in perspective: two rows of house fronts closing toward the end
    left = poly([(0, 0), (470, 160), (470, 380), (0, 484)])
    right = poly([(1212, 0), (740, 160), (740, 380), (1212, 484)])
    p.shape(left + right, '#3c3e40')
    eaves = ''.join(poly([(0, 40 + k), (470, 175 + k * .3), (470, 182 + k * .3), (0, 58 + k)]) for k in (0,))
    eaves += poly([(1212, 40), (740, 175), (740, 182), (1212, 58)])
    doors = ''.join(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="white"/>' for x, y, w, h in ((80, 140, 70, 230), (260, 200, 46, 150), (380, 235, 26, 110), (1060, 140, 70, 230), (900, 200, 46, 150), (800, 235, 26, 110)))
    p.shape(eaves, '#111111')
    p.shape(doors, '#0e0e0e', .8)
    p.shape('<path d="M470 380 L740 380 L1212 484 L0 484z" fill="white"/>', '#555a5e', .9)     # the wet flagstones
    p.shape(''.join(f'<path d="M{x} {y} L{x + w} {y}" stroke="white" stroke-width="2"/>' for x, y, w in ((420, 430, 160), (600, 455, 220), (520, 400, 90), (300, 470, 120))), '#b9c0c6', .35)
    men = figure(150, 400, 250, 'stand', 'm35', 'port', coat=True) + figure(250, 410, 240, 'crouch', 'm35', 'port') + figure(1060, 404, 250, 'stand', 'm35', 'slung', True, coat=True)
    men += figure(560, 382, 70, 'march', 'm35', 'slung') + figure(610, 384, 72, 'march', 'm35', 'slung') + figure(660, 380, 66, 'march', 'cap', 'slung')
    p.shape(men, '#050505')
    rain(p, 14, 1400, (30, 80), '#cfd5da', .32, seed=88)
    p.haze(160, 380, '#7f8488', .25)
    p.finish('shanghai_0815', tint=(.95, .97, 1.0), grain=.04)


def shanghai_0821():
    """August 21: seen from the ground, a light tank grinding forward in close-up, infantry crouched in its lee; warships on the Huangpu firing."""
    p = Pic('#3f4448', '#b79a73', .62)
    p.clouds('#2b2c2d', .3, 0, .4)
    p.shape(ship(700, 250, 260) + ship(1000, 248, 180, True), '#3a3836')
    p.glow(850, 222, 50, '#ffd08a', .9, .6)
    p.smoke(560, 250, 160, 24, '#262422', .6, .5, seed=97)
    p.shape('<rect x="0" y="250" width="1212" height="26" fill="white"/>', '#6f6455', .55)
    p.shape(''.join(f'<rect x="{x}" y="196" width="{w}" height="70" fill="white"/><rect x="{x + w * .3}" y="176" width="{w * .15}" height="24" fill="white"/>' for x, w in ((0, 150), (170, 110), (1080, 140))), '#2c2925')
    p.shape(ground(300, 2, 98), '#2a2622')
    p.shape(figure(330, 304, 48, 'advance', 'm35', 'port') + figure(380, 306, 46, 'advance', 'm35', 'port') + figure(1030, 306, 44, 'charge', 'm35', 'port'), '#1d1b19')
    p.shape(ground(392, 3, 99), '#151311')
    p.shape(tank(440, 396, 300), '#0a0a09')
    p.shape(''.join(circ(x, 383, 12) for x in (472, 526, 580, 634, 688)), '#26231f')     # road wheels
    p.smoke(380, 392, 90, 18, '#2a2622', .55, -.6, seed=96)           # exhaust and dust behind it
    p.shape(figure(110, 486, 250, 'crouch', 'm35', 'port') + figure(260, 492, 270, 'advance', 'm35', 'port') + figure(1000, 490, 240, 'crouch', 'm35', 'aim'), INK)
    p.finish('shanghai_0821')


def luodian_0823():
    """August 23, dawn: the mouth of the Yangtze seen from above the shore, crowded with ships to the horizon; shells bursting on the bank;
    a concrete pillbox in the near corner."""
    p = Pic('#2c3540', '#d6ae80', .38)
    p.clouds('#1f262d', .3, 0, .3)
    p.glow(760, 180, 300, '#ffd2a0', .5, .45)
    p.shape('<rect x="0" y="182" width="1212" height="200" fill="white"/>', '#8a7f70', .55)       # the wide river
    r = np.random.default_rng(23); body = ''
    for i in range(16):
        y = 186 + (i % 4) * 16 + r.uniform(0, 8); L = 50 + (y - 186) * 1.3
        body += ship(r.uniform(-40, 1180), y, L, r.random() < .4)
    p.shape(body, '#3a3a3c', .9)
    body = ''
    for i in range(10):
        y = 260 + r.uniform(0, 90); body += boat(r.uniform(80, 1100), y, 40 + (y - 260) * .5, 5)
    p.shape(body, '#24221f')
    for i, x in enumerate((180, 420, 690, 960)):
        p.smoke(x, 380, 130, 22, '#2a2622', .7, .6, seed=230 + i)
        p.glow(x, 380, 40, '#ffb070', .6, .6)
    p.shape(ground(380, 5, 231) + trees(384, 0, W, 46, 232, .5), '#151413')
    # the pillbox: a low concrete box with a dark slit, reeds in front
    p.shape('<path d="M760 484 L790 400 Q900 372 1040 380 Q1150 388 1212 400 L1212 484z" fill="white"/>', '#26231f')
    p.shape('<rect x="860" y="415" width="220" height="16" rx="5" fill="white"/>', '#050505')
    p.shape(''.join(line(x, 484, x + r.uniform(-20, 20), 484 - r.uniform(40, 110), 3) for x in range(0, 760, 9)), INK)
    p.finish('luodian_0823', tint=(1.0, .97, .92))


def luodian_0825():
    """August 25: a street of Luodian in ruins, broken walls on both sides, rubble; a soldier waits in a doorway. 【推定】"""
    p = Pic('#5b544a', '#b8a586', .55)
    p.smoke(600, 260, 260, 40, '#3b342d', .75, .3, seed=251)
    p.smoke(760, 250, 180, 26, '#3b342d', .5, .5, seed=252)
    # both rows of houses, broken, closing toward the end of the street
    lw = poly([(0, 484), (0, 60), (90, 90), (130, 50), (200, 120), (260, 110), (330, 170), (420, 190), (520, 240), (520, 320)])
    rw = poly([(1212, 484), (1212, 90), (1130, 70), (1080, 140), (980, 120), (930, 180), (840, 200), (760, 250), (690, 240), (690, 320)])
    p.shape(lw + rw, '#2b2621')
    holes = ''.join(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="white"/>' for x, y, w, h in ((60, 170, 50, 80), (210, 200, 34, 56), (350, 230, 20, 34), (1110, 180, 50, 80), (960, 210, 34, 56), (830, 240, 20, 34)))
    p.shape(holes, '#8f8471', .6)
    p.shape(line(150, 60, 260, 0, 8) + line(1000, 130, 1110, 30, 8) + line(300, 140, 380, 100, 5), '#2b2621')     # bare beams
    p.shape('<path d="M520 320 L690 320 L1212 484 L0 484z" fill="white"/>', '#4a443c')
    r = np.random.default_rng(25)
    rub = ''
    for i in range(40):
        side = r.random() < .5
        x = r.uniform(0, 420) if side else r.uniform(790, 1212); y = r.uniform(400, 484); w = r.uniform(10, 46)
        rub += poly([(x, y), (x + w * .3, y - w * r.uniform(.3, .7)), (x + w * .7, y - w * r.uniform(.2, .5)), (x + w, y)])
    rub += poly([(0, 484), (0, 430), (120, 410), (260, 440), (380, 484)]) + poly([(1212, 484), (1212, 420), (1080, 404), (960, 446), (840, 484)])
    p.shape(rub, '#1e1b18')
    p.shape('<rect x="1040" y="160" width="110" height="250" fill="white"/>', '#0a0908', .9)      # a dark doorway
    p.shape(figure(990, 452, 240, 'crouch', 'm35', 'port', True), '#030303')
    p.shape(figure(600, 330, 40, 'advance', 'm35', 'port') + figure(640, 332, 38, 'advance', 'm35', 'port'), '#1a1714')
    p.finish('luodian_0825', tint=(1.0, .97, .92))


def luodian_0827():
    """August 27: Japanese aircraft over Luodian, the town under smoke; seen from a trench just outside, men pressed against the parapet."""
    p = Pic('#7c8085', '#d9cab0', .6)
    p.clouds('#62666a', .25, 0, .4)
    body = ''
    for dx, dy in ((0, 0), (-90, 30), (90, 30), (-180, 60), (180, 60)):
        body += plane(640 + dx, 70 + dy, 70, tilt=-4)
    p.shape(body, '#24262a')
    for i, (x, hh) in enumerate(((260, 240), (470, 300), (700, 280), (930, 210))):
        p.smoke(x, 330, hh, 40, '#2c2926', .8, .25, seed=270 + i)
        p.glow(x, 330, 60, '#ffb070', .5, .5)
    p.shape(roofs(336, 120, 1080, 40, 1.0, 271) + trees(338, 0, W, 60, 272, .35), '#2a2724')
    p.shape(ground(340, 3, 273), '#3e3a33')
    # the trench: a dark earth bank across the whole foreground, helmets just showing over it
    p.shape('<path d="M0 484 L0 380 Q200 360 400 372 Q600 384 800 366 Q1000 352 1212 372 L1212 484z" fill="white"/>', '#3a352e')
    p.shape(bust(300, 470, 100, 'helmet') + bust(620, 478, 108, 'helmet') + bust(900, 472, 96, 'helmet'), '#030303')
    p.shape(line(330, 392, 470, 364, 6) + line(930, 392, 1060, 360, 6), '#030303')
    p.finish('luodian_0827', tint=(.98, .97, .95))


def luodian_0903():
    """The night of September 3: before the attack, two hands push a clip of five rounds into a rifle, lit by a flare. Close-up, no face."""
    p = Pic('#06080c', '#2a2d33', .7)
    p.glow(980, 60, 420, '#e8ecf0', .55, .9)
    p.glow(980, 60, 26, '#ffffff', 1.0)
    p.glow(200, 430, 300, '#ff7a2a', .35, .4)
    p.smoke(200, 430, 260, 40, '#141010', .6, .5, seed=301)
    # the rifle lies across the picture, a little tilted: stock, receiver with its bolt, forestock, barrel
    g = '<g transform="rotate(-9 600 330)">'
    rif = poly([(-30, 300), (250, 322), (340, 318), (340, 352), (250, 356), (-30, 412)])                    # butt and wrist
    rif += '<rect x="330" y="312" width="250" height="40" rx="8" fill="white"/>'                       # the receiver
    rif += '<rect x="570" y="318" width="430" height="30" rx="6" fill="white"/>'                       # the forestock
    rif += '<rect x="980" y="322" width="260" height="11" fill="white"/><rect x="860" y="314" width="14" height="40" fill="white"/>'    # barrel, band
    rif += line(520, 330, 560, 384, 11) + circ(564, 390, 15)                                           # the bolt handle
    p.shape(g + rif + '</g>', '#0b0a0a')
    rounds = ''.join(f'<rect x="{396 + i * 18}" y="236" width="13" height="78" rx="6" fill="white"/>' for i in range(5))
    p.shape(g + rounds + '<rect x="390" y="300" width="96" height="8" fill="white"/></g>', '#8d877c')           # brass in the flare's light
    # the right hand from above: sleeve from the top edge, the back of the hand, the thumb pressing the rounds down
    hand = '<path d="M520 -20 L760 -20 L600 196 L486 190z" fill="white"/>'
    hand += '<ellipse cx="520" cy="212" rx="70" ry="40" fill="white" transform="rotate(-12 520 212)"/>'
    hand += cap(470, 214, 440, 236, 30, 26)                                                           # thumb on the rounds
    hand += cap(560, 214, 610, 250, 26, 22) + cap(575, 200, 628, 232, 24, 20) + cap(585, 186, 636, 210, 22, 18)   # fingers over the far side
    # the left hand under the wrist of the stock, sleeve from the lower edge
    hand += '<path d="M120 520 L260 520 L330 400 L230 380z" fill="white"/>'
    hand += '<ellipse cx="282" cy="378" rx="62" ry="36" fill="white" transform="rotate(-20 282 378)"/>'
    hand += cap(250, 360, 268, 318, 22, 18) + cap(285, 356, 305, 318, 22, 18) + cap(318, 360, 336, 326, 20, 16)
    p.shape(g + hand + '</g>', '#040405')
    p.shape(g + cap(470, 214, 440, 236, 30, 26) + '<ellipse cx="520" cy="206" rx="60" ry="24" fill="white" transform="rotate(-12 520 206)"/></g>', '#8a8e96', .12)   # light on the knuckles
    p.finish('luodian_0903', tint=(.92, .95, 1.0))


def dachang_1015():
    """The night of October 15: the hall of the Dunwu Temple burning against the night; the counter-attack goes in small and dark below."""
    p = Pic('#07070b', '#3a2219', .7)
    p.glow(640, 330, 380, '#ff6a20', .75, .5)
    p.smoke(640, 250, 260, 44, '#140c09', .85, .45, seed=151)
    p.shape(trees(342, 0, 380, 70, 152, .6) + trees(342, 900, W, 70, 153, .6), '#0b0a0a')
    p.glow(640, 60, 200, '#ffb060', .6, .5)
    p.shape(flames(450, 830, 110, 110, 155), '#ff8a30', .8, blur=5)
    p.shape(flames(490, 790, 110, 60, 156), '#ffd080', .7, blur=3)
    p.shape(temple(640, 345, 500), '#090807')
    p.shape('<rect x="0" y="342" width="1212" height="150" fill="white"/>', '#140f0d', .95)
    p.shape('<path d="M0 372 Q400 366 700 376 T1212 370 L1212 382 Q900 388 600 390 T0 384z" fill="white"/>', '#7a4a30', .6)    # the creek
    body = ''.join(figure(x, y, hh, 'charge', 'cap', 'port') for x, y, hh in ((180, 420, 90), (300, 430, 96), (420, 416, 84), (840, 426, 92), (980, 418, 86)))
    p.shape(body, '#050405')
    p.shape(ground(452, 4, 154), '#050405')
    p.finish('dachang_1015', tint=(1.0, .93, .88))


def dachang_1021():
    """October 21, 8 p.m.: from behind, a Guangxi soldier waits on the parapet; across the creek the guns light the sky and the first men go over,
    straw hats on their backs."""
    p = Pic('#0b0b10', '#4a3329', .75)
    for x, k in ((560, .8), (800, 1.0), (1050, .7)):
        p.glow(x, 330, 150, '#ff8a3a', k * .8, .45)
    p.smoke(800, 330, 200, 30, '#120d0b', .7, .6, seed=211)
    p.shape(trees(336, 380, W, 50, 212, .55), '#0e0c0c')
    p.shape('<rect x="380" y="336" width="832" height="150" fill="white"/>', '#0d0b0c', .95)
    p.shape('<path d="M380 352 Q700 346 900 354 T1212 350 L1212 362 Q900 368 700 368 T380 364z" fill="white"/>', '#6a4a3c', .7)
    p.shape(''.join(figure(x, 352 + (i % 2) * 4, 52, 'charge', 'cap', 'port', straw=True) for i, x in enumerate((540, 610, 690, 760, 860, 950, 1060))), '#020203')
    # the near soldier, from behind, from the waist up: cap, rifle slung
    s = 300; x = 230; y = 484
    me = bust(x, y + 40, s, 'cap')
    p.shape(me, '#030303')
    p.shape(line(x + 90, y - 30, x + 220, y - s * 1.05, 9), '#030303')        # the slung rifle
    p.finish('dachang_1021', tint=(1.0, .94, .9))


def dachang_1026():
    """The night of October 26: the whole skyline of Zhabei and Dachang burning across the Suzhou Creek, and the fire again in the water;
    on the bridge, very small, the column crossing south."""
    p = Pic('#07070b', '#3a1f17', .55)
    p.glow(300, 260, 420, '#ff6a20', .6, .28)
    p.glow(860, 250, 380, '#ff7a30', .55, .28)
    for i, x in enumerate((120, 330, 560, 800, 1040)):
        p.smoke(x, 260, 230, 40, '#100b09', .85, .55, seed=261 + i)
    for i, (a, b) in enumerate(((0, 300), (340, 640), (660, 900), (930, 1212))):
        p.shape(flames(a, b, 262, 160, 264 + i), '#f0701e', .95, blur=4)
        p.shape(flames(a + 30, b - 30, 262, 80, 270 + i), '#ffd070', .85, blur=2)
    sky = city(270, -20, W + 20, 46, 262) + '<rect x="520" y="140" width="38" height="140" fill="white"/><rect x="530" y="120" width="18" height="24" fill="white"/>'
    sky += '<rect x="880" y="170" width="70" height="110" fill="white"/>'
    p.shape(sky, '#0d0908')
    p.shape('<rect x="0" y="282" width="1212" height="210" fill="white"/>', '#1a110e', .9)
    mirror(p, 282, 484, 280, .55, 5)
    bridge = '<rect x="0" y="330" width="1212" height="9" fill="white"/>' + ''.join(f'<rect x="{x}" y="336" width="8" height="50" fill="white"/>' for x in range(30, 1212, 120))
    p.shape(bridge, '#050404')
    p.shape(''.join(figure(1180 - i * 46, 330, 34, 'trudge', 'm35' if i % 3 else 'cap', 'slung', True) for i in range(26)), '#050404')
    p.shape(ground(470, 4, 263) + '<path d="M0 484 L0 440 Q120 430 260 452 L320 484z" fill="white"/>', INK)
    p.finish('dachang_1026', tint=(1.0, .93, .88))


def sihang_1029():
    """October 29: on the south bank of the Suzhou Creek a crowd watches; across the water, the national flag over the Sihang Warehouse."""
    p = Pic('#5b6670', '#dcd2c0', .65)
    p.clouds('#424a54', .3, 0, .4)
    p.smoke(1100, 220, 180, 30, '#3a3634', .5, .6, seed=291)
    wh = '<rect x="540" y="120" width="420" height="200" fill="white"/><rect x="540" y="104" width="420" height="18" fill="white"/>'
    p.shape(wh, '#2a2927')
    for j in range(4):
        for i in range(9):
            p.shape(f'<rect x="{556 + i * 45}" y="{136 + j * 44}" width="20" height="24" fill="white"/>', '#43403c', .8)
    p.shape(line(820, 106, 820, 30, 3), INK)
    p.shape('<path d="M822 32 Q852 26 884 36 T946 38 L946 78 Q916 72 884 80 T822 74z" fill="white"/>', '#5a2420')
    p.shape('<path d="M822 32 Q838 28 853 30 L854 54 Q838 52 822 55z" fill="white"/>', '#1f2638')
    p.shape(circ(838, 42, 4), '#cfcfc8', .8)
    p.shape(roofs(320, 380, 540, 40, 1.3, 292) + roofs(320, 960, W + 20, 44, 1.4, 293), '#33312e')
    p.shape('<rect x="0" y="320" width="1212" height="60" fill="white"/>', '#7a7266', .75)       # the creek
    mirror(p, 322, 380, 320, .3, 3)
    p.shape('<rect x="0" y="380" width="1212" height="110" fill="white"/>', '#4a4642')       # the near bank
    p.shape('<rect x="0" y="378" width="1212" height="6" fill="white"/>' + ''.join(f'<rect x="{x}" y="378" width="6" height="40" fill="white"/>' for x in range(20, 1212, 80)), '#0c0b0a')
    r = np.random.default_rng(29); crowd = ''
    hats = ['felt', 'felt', 'bare', 'cap', 'bun', 'straw', 'bare']
    for i in range(20):
        x = -20 + i * 64 + r.uniform(-14, 14); s = r.uniform(70, 92)
        crowd += bust(x, 474 + r.uniform(0, 16), s, hats[int(r.integers(0, len(hats)))])
    p.shape(crowd, '#1c1a18')
    crowd = ''
    for i in range(10):
        x = 40 + i * 128 + r.uniform(-20, 20); s = r.uniform(130, 160)
        crowd += bust(x, 580 + r.uniform(0, 20), s, hats[int(r.integers(0, len(hats)))])
    p.shape(crowd, '#070606')
    p.finish('sihang_1029', tint=(.98, .97, .95))


def hangzhouwan_1106():
    """The night of November 6: the 67th Army, just arrived from Henan, marches through the rain to Songjiang on a muddy road."""
    p = Pic('#07090c', '#1f2429', .55)
    p.glow(1000, 300, 260, '#ff8a40', .25, .3)          # Songjiang on fire far ahead 【推定】
    p.shape(trees(300, 0, W, 34, 1061, .3), '#14171a')
    p.shape('<rect x="0" y="300" width="1212" height="190" fill="white"/>', '#101316', .95)
    road = '<path d="M1212 310 L1212 330 L0 484 L0 400z" fill="white"/>'
    p.shape(road, '#2b2f33', .9)
    p.shape(''.join(f'<ellipse cx="{x}" cy="{y}" rx="{w}" ry="{w * .12:.1f}" fill="white"/>' for x, y, w in ((200, 440, 70), (520, 400, 50), (800, 362, 36), (1000, 336, 22), (380, 455, 40))), '#6f7a85', .45)    # puddles
    body = ''
    for i in range(20):
        u = i / 19
        x = 80 + u * 1100; y = 452 - u * 128; hh = 230 * (1 - u * .8)
        body += figure(x, y, hh, 'trudge', 'cap', 'slung', coat=True)
    p.shape(body, '#050607')
    rain(p, -10, 1800, (40, 90), '#aeb8c2', .3, seed=1062)
    p.finish('hangzhouwan_1106', tint=(.93, .96, 1.0))


def hangzhouwan_1109():
    """November 9: the roads west are jammed: families with bundles and carrying poles, handcarts and soldiers together; aircraft overhead.
    【推定】the scene is drawn from the accounts of blocked roads and bombing."""
    p = Pic('#6e6c68', '#b9b2a2', .55)
    p.clouds('#56544f', .35, 0, .45)
    p.shape(plane(380, 70, 60, tilt=6) + plane(470, 96, 54, tilt=6), '#2e2e2e')
    p.smoke(980, 290, 150, 26, '#3a3732', .6, .5, seed=1091)
    p.shape(trees(292, 0, W, 70, 1092, .45), '#5d5a54')
    p.shape(ground(300, 3, 1093), '#6a665d')
    p.shape('<path d="M0 330 L1212 300 L1212 330 L0 420z" fill="white"/>', '#8d877a', .8)
    far = ''
    for i in range(22):
        u = i / 21
        x = 60 + u * 1100; y = 380 - u * 66; hh = 110 * (1 - u * .7)
        far += walker(x, y, hh, True, ['pole', 'bundle', 'none', 'hand'][i % 4], ['straw', 'scarf', 'felt', 'straw'][i % 4], True, i % 7 == 3) if i % 3 else figure(x, y, hh, 'trudge', 'm35', 'slung', True)
    p.shape(far, '#2a2825')
    near = walker(180, 470, 230, True, 'pole', 'straw') + walker(420, 478, 220, True, 'bundle', 'scarf') + walker(470, 476, 220, True, 'none', 'bare', True, True)
    near += cart(640, 480, 260, True) + walker(900, 474, 230, True, 'hand', 'felt') + figure(1080, 480, 240, 'trudge', 'm35', 'slung', True, coat=True)
    p.shape(near, '#0f0e0d')
    p.finish('hangzhouwan_1109', tint=(.97, .97, .96), grain=.04)


def hangzhouwan_1105():
    """November 5, before dawn, in fog: the landing at Jinshanwei; boats run onto the mud flats below the sea wall."""
    p = Pic('#7c8388', '#c3c1b9', .5)
    p.haze(150, 420, '#b9b8b2', .5)
    p.shape(ship(80, 230, 280) + ship(760, 226, 340), '#8d8f8e')
    p.shape(boat(160, 330, 180, 8) + boat(560, 312, 150, 7) + boat(900, 340, 190, 8), '#5a5c5c')
    p.haze(280, 360, '#c4c3bc', .45)
    p.shape('<path d="M0 380 L1212 360 L1212 484 L0 484z" fill="white"/>', '#8a8679', .6)    # mud flats
    p.shape(boat(330, 420, 240, 9) + boat(780, 404, 180, 7, True), '#242322')
    body = ''
    for x, y, hh in ((450, 460, 170), (560, 470, 190), (690, 452, 160), (130, 470, 150)):
        body += figure(x, y, hh, 'advance', 'jp', 'port', flip=True)
    p.shape(body, '#191817')
    p.shape('<path d="M1000 484 L1060 300 L1212 290 L1212 484z" fill="white"/>', '#121110')       # the sea wall
    p.finish('hangzhouwan_1105', tint=(.97, .98, 1.0), grain=.03)


def hangzhouwan_1110():
    """The night of November 10: the rear guard crosses the creek at Baihegang, rifles held over the water, a flare above."""
    p = Pic('#04060a', '#1b2128', .55)
    p.glow(760, 60, 360, '#dfe6ee', .5, .9)
    p.glow(760, 60, 24, '#ffffff', 1.0)
    p.smoke(760, 52, 40, 5, '#c8ced4', .22, .2, seed=61)
    p.glow(140, 280, 160, '#ff7a30', .35, .4)
    p.shape(trees(290, 0, W, 70, 62, .6) + roofs(296, 40, 260, 36, 1.0, 63), '#090a0c')
    p.shape('<path d="M0 300 L1212 290 L1212 484 L0 484z" fill="white"/>', '#2c3540', .95)    # the creek
    for i in range(60):      # light on the water
        x = rng.uniform(300, 1200); y = rng.uniform(300, 470)
        p.shape(f'<rect x="{x:.0f}" y="{y:.0f}" width="{rng.uniform(10, 70):.0f}" height="2" fill="white"/>', '#b8c4d0', .3)
    p.shape(rowboat(820, 380, 260, 3), '#050608')
    body = ''
    for x, hh in ((180, 190), (360, 215), (560, 170), (1060, 200)):
        body += figure(x, 426 + hh * .42, hh, 'trudge', 'm35', 'overhead', pack=False)
    p.shape(body, '#030405')
    p.shape('<rect x="0" y="426" width="1212" height="60" fill="white"/>', '#1d252e', .93)     # the water over their legs
    p.shape(''.join(f'<path d="M{x - 70} 428 Q{x} 420 {x + 70} 428" stroke="white" stroke-width="2" fill="none"/>' for x in (180, 360, 560, 1060)), '#9fb0c0', .6)
    p.finish('hangzhouwan_1110', tint=(.92, .96, 1.0))


def hangzhouwan_1112():
    """November 12, under a grey sky: the long columns go west along the road toward Kunshan."""
    p = Pic('#4b4d4f', '#9d988c', .55)
    p.clouds('#3a3b3c', .45, 0, .5)
    p.shape(trees(300, 0, W, 80, 71, .45), '#6b6964')
    p.shape(ground(310, 4, 72), '#5c5a55')
    road = '<path d="M1212 330 L0 300 L0 330 L1212 400z" fill="white"/>'
    p.shape(road, '#8a8578', .8)
    body = ''
    for i in range(18):          # the column narrowing toward the horizon
        u = i / 17
        x = 1150 - u * 1100; y = 398 - u * 90; hh = 175 * (1 - u * .78)
        body += figure(x, y, hh, 'trudge', 'm35' if i % 4 else 'cap', 'slung', flip=True, coat=True)
    p.shape(body, '#1b1a19')
    p.shape(trees(484, 0, 260, 170, 73, .8), INK)
    p.finish('hangzhouwan_1112', tint=(.96, .97, .97), grain=.04)


ALL = [shanghai_0813, shanghai_0814, shanghai_0815, shanghai_0821, luodian_0823, luodian_0825, luodian_0827, luodian_0903, dachang_1015, dachang_1021, dachang_1026,
       sihang_1029, hangzhouwan_1105, hangzhouwan_1106, hangzhouwan_1109, hangzhouwan_1110, hangzhouwan_1112]

if __name__ == '__main__':
    import os
    os.makedirs(OUT, exist_ok=True)
    want = sys.argv[1:]
    for f in ALL:
        if not want or f.__name__ in want:
            f()
