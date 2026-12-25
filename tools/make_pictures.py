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


# ---------------------------------------------------------------- the pictures

def shanghai_0814():
    """August 14, afternoon: the general attack in the streets of Zhabei; M35 helmets behind sandbags, smoke over Hongkou."""
    p = Pic('#5d4a35', '#d49a5a', .8)
    p.clouds('#3a2e24', .35, 0, .5)
    for i, (x, hgt) in enumerate([(240, 280), (520, 330), (800, 250), (1030, 300)]):
        p.smoke(x, 320, hgt, 34, '#2b231d', .75, .4, seed=i)
    p.shape(city(330, -20, W + 20, 46, 3), '#5a4836')       # far lanes
    p.shape('<rect x="610" y="150" width="62" height="190" fill="white"/><rect x="626" y="128" width="30" height="26" fill="white"/>' + city(360, -20, W + 20, 56, 4), '#3a2f24')
    p.glow(640, 360, 160, '#ff9a40', .3, .45)
    p.shape(ruins(440, -40, 360, 52, 5) + ruins(440, 930, W + 40, 56, 6), '#1c1814')
    p.shape(ground(440, 3, 1), INK)
    p.shape(sandbags(380, 446, 420, 3, 22), INK)
    body = figure(470, 446, 150, 'crouch', 'm35', 'aim') + figure(640, 446, 150, 'crouch', 'm35', 'aim')
    body += figure(250, 450, 200, 'advance', 'm35', 'port') + figure(860, 452, 215, 'charge', 'm35', 'port') + figure(1030, 448, 190, 'advance', 'm35', 'port')
    p.shape(body, INK)
    p.finish('shanghai_0814')


def shanghai_0821():
    """August 21: light tanks and infantry push toward the Huishan wharf; Japanese warships on the Huangpu fire back."""
    p = Pic('#3f4448', '#b79a73', .66)
    p.clouds('#2b2c2d', .3, 0, .45)
    p.shape(ship(600, 300, 360) + ship(980, 296, 240, True), '#2e2c2a')
    p.glow(760, 268, 60, '#ffd08a', .9, .6)
    p.smoke(330, 300, 220, 30, '#262422', .7, .5, seed=7)
    p.smoke(1120, 300, 180, 26, '#262422', .6, .5, seed=8)
    p.shape('<rect x="0" y="300" width="1212" height="40" fill="white"/>', '#6f6455', .5)     # the river
    p.shape('<rect x="0" y="332" width="1212" height="10" fill="white"/>' + ''.join(
        f'<rect x="{x}" y="250" width="{w}" height="90" fill="white"/><rect x="{x + w * .2}" y="230" width="{w * .2}" height="25" fill="white"/>' for x, w in ((40, 170), (240, 120))), INK)
    p.shape(ground(452, 3, 3), INK)
    p.shape(tank(360, 456, 230) + tank(700, 452, 170), INK)
    p.shape(figure(210, 456, 190, 'advance', 'm35', 'port') + figure(640, 452, 170, 'advance', 'm35', 'port') + figure(1000, 458, 205, 'charge', 'm35', 'port'), INK)
    p.finish('shanghai_0821')


def luodian_0823():
    """August 23, dawn: Japanese troops land near Chuansha; warships on the Yangtze, small boats coming in."""
    p = Pic('#2c3540', '#c7a27a', .55)
    p.clouds('#1f262d', .35, 0, .45)
    p.glow(820, 260, 260, '#ffcf96', .45, .5)
    p.shape(ship(160, 262, 300) + ship(560, 258, 220) + ship(990, 262, 260, True), '#3a3a3c')
    p.shape('<rect x="0" y="262" width="1212" height="160" fill="white"/>', '#7d7366', .45)
    for i in range(30):      # light on the water
        x = rng.uniform(600, 1050); y = rng.uniform(270, 410)
        p.shape(f'<rect x="{x:.0f}" y="{y:.0f}" width="{rng.uniform(20, 70):.0f}" height="2" fill="white"/>', '#f3d3a2', .35)
    p.shape(boat(250, 330, 170, 7) + boat(640, 360, 200, 8) + boat(470, 300, 110, 5) + boat(900, 318, 140, 6), '#1c1b1a')
    p.shape(ground(452, 6, 11) + trees(450, 0, 240, 100, 12, .7), INK)
    p.shape(figure(1000, 454, 190, 'stand', 'm35', 'aim') + figure(1120, 456, 170, 'crouch', 'm35', 'aim') + sandbags(930, 462, 280, 2, 24), INK)
    p.finish('luodian_0823')


def luodian_0903():
    """The night of September 3: the attack around Luodian; flares over the paddies, the town burning on the horizon."""
    p = Pic('#06080c', '#2a2d33', .8)
    p.glow(420, 80, 380, '#e8ecf0', .6, .9)
    p.glow(420, 80, 30, '#ffffff', 1.0)
    p.smoke(420, 70, 50, 6, '#cfd3d6', .25, .2, seed=21)
    p.glow(880, 392, 280, '#ff7a2a', .6, .35)
    p.smoke(880, 392, 240, 34, '#1a1410', .8, .5, seed=22)
    p.shape(ruins(395, 720, 1060, 34, 23) + roofs(398, 0, 600, 34, 1.0, 24, True) + trees(400, 0, W, 52, 25, .35), '#0b0b0c')
    p.shape('<rect x="0" y="398" width="1212" height="90" fill="white"/>', '#111317', .9)      # the fields
    p.shape(''.join(f'<rect x="{x}" y="{y}" width="{w}" height="2" fill="white"/>' for x, y, w in ((120, 408, 220), (500, 414, 300), (880, 406, 180), (300, 424, 160), (700, 430, 240))), '#8a93a0', .4)
    p.shape(wire(870, W + 20, 444, 24), '#050506')
    p.shape(ground(448, 3, 26), '#050507')
    p.shape(figure(250, 452, 200, 'charge', 'm35', 'port') + figure(470, 444, 160, 'advance', 'm35', 'port') + figure(660, 454, 205, 'charge', 'cap', 'port') +
            figure(110, 442, 140, 'advance', 'm35', 'port'), '#030304')
    p.finish('luodian_0903', tint=(.92, .95, 1.0))


def dachang_1021():
    """October 21, 8 p.m.: the Guangxi divisions go over for the counter-attack, straw hats on their backs, the guns lighting the sky."""
    p = Pic('#0b0b10', '#4a3329', .8)
    for x, k in ((160, .7), (420, .9), (760, .6), (1040, .8)):
        p.glow(x, 392, 190, '#ff8a3a', k * .75, .45)
    p.glow(600, 380, 560, '#a8442a', .3, .35)
    p.smoke(420, 392, 230, 30, '#120d0b', .7, .6, seed=31)
    p.smoke(1040, 392, 200, 26, '#120d0b', .6, .6, seed=32)
    p.shape(trees(398, 0, W, 60, 33, .55) + roofs(400, 300, 560, 34, 1.0, 34), '#0e0c0c')
    p.shape('<rect x="0" y="398" width="1212" height="90" fill="white"/>', '#0d0b0c', .92)
    p.shape('<path d="M0 412 Q300 406 600 414 T1212 408 L1212 420 Q900 424 600 428 T0 424z" fill="white"/>', '#6a4a3c', .7)   # the creek
    p.shape(ground(448, 3, 35), '#060607')
    body = ''
    for x, y, hh, pose in ((140, 452, 190, 'charge'), (330, 440, 150, 'advance'), (520, 456, 210, 'charge'), (720, 442, 160, 'advance'), (900, 454, 200, 'charge'), (1080, 440, 150, 'advance')):
        body += figure(x, y, hh, pose, 'cap', 'port', straw=True)
    p.shape(body, '#030304')
    p.finish('dachang_1021', tint=(1.0, .94, .9))


def dachang_1026():
    """The night of October 26: the army crosses the Suzhou Creek; Dachang and Zhabei burn behind."""
    p = Pic('#07070b', '#2a1f1d', .6)
    p.glow(300, 300, 360, '#ff6a20', .55, .3)
    p.glow(900, 300, 300, '#ff7a30', .45, .3)
    for i, x in enumerate((180, 420, 760, 1000)):
        p.smoke(x, 300, 250, 36, '#100b09', .8, .5, seed=40 + i)
    p.shape(roofs(305, -20, W + 20, 50, 1.4, 45) + '<rect x="560" y="200" width="40" height="110" fill="white"/>', '#0d0b0b')
    p.shape('<rect x="0" y="330" width="1212" height="90" fill="white"/>', '#3b2a22', .8)
    for i in range(40):      # fire on the water
        x = rng.uniform(100, 1100); y = rng.uniform(335, 415)
        p.shape(f'<rect x="{x:.0f}" y="{y:.0f}" width="{rng.uniform(10, 60):.0f}" height="2" fill="white"/>', '#ff9a50', .3)
    bridge = '<rect x="0" y="352" width="1212" height="12" fill="white"/>' + ''.join(f'<rect x="{x}" y="360" width="10" height="60" fill="white"/>' for x in range(40, 1212, 140))
    p.shape(bridge, INK)
    body = ''
    for i in range(14):
        x = 1180 - i * 84; hh = 92
        body += figure(x, 352, hh, 'trudge', 'm35' if i % 3 else 'cap', 'slung', True)
    p.shape(body, INK)
    p.shape(ground(450, 6, 46), INK)
    p.finish('dachang_1026', tint=(1.0, .93, .88))


def sihang_1029():
    """October 29: the national flag raised on the roof of the Sihang Warehouse, seen across the Suzhou Creek."""
    p = Pic('#55606a', '#d7cdbb', .7)
    p.clouds('#3e4650', .3, 0, .4)
    p.smoke(200, 250, 200, 40, '#3a3634', .6, .6, seed=51)
    p.shape('<rect x="300" y="120" width="560" height="300" fill="white"/><rect x="300" y="100" width="560" height="24" fill="white"/>', '#1d1c1b')
    for j in range(5):
        for i in range(10):
            p.shape(f'<rect x="{322 + i * 54}" y="{140 + j * 54}" width="24" height="30" fill="white"/>', '#3a3735', .8)
    p.shape(line(700, 102, 700, 10, 4), INK)
    p.shape('<path d="M702 12 Q745 4 790 16 T880 18 L880 74 Q835 66 790 76 T702 68z" fill="white"/>', '#5a2420')
    p.shape('<path d="M702 12 Q724 7 746 9 L748 40 Q725 38 702 42z" fill="white"/>', '#1f2638')
    p.shape(circ(724, 25, 6), '#cfcfc8', .8)
    p.shape(figure(660, 104, 42, 'stand', 'm35', 'pole') + figure(740, 104, 40, 'stand', 'm35', 'port'), INK)
    p.shape(roofs(430, -20, 300, 50, 1.6, 52) + roofs(430, 860, W + 20, 54, 1.5, 53), '#151413')
    p.shape('<rect x="0" y="430" width="1212" height="60" fill="white"/>', '#6a6256', .7)
    p.shape(ground(470, 4, 54), INK)
    p.finish('sihang_1029', tint=(.98, .97, .95))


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


ALL = [shanghai_0814, shanghai_0821, luodian_0823, luodian_0903, dachang_1021, dachang_1026, sihang_1029, hangzhouwan_1105, hangzhouwan_1110, hangzhouwan_1112]

if __name__ == '__main__':
    import os
    os.makedirs(OUT, exist_ok=True)
    want = sys.argv[1:]
    for f in ALL:
        if not want or f.__name__ in want:
            f()
