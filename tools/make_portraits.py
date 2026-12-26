"""示意像：淞沪会战将领的头像，全部用代码画，不是照片，也不是任何人的真实相貌。
人物和军衔来自 battles/portraits.json（由 tools/portraits/data.py 生成）。每人一张：头和肩，
1937年前后国民革命军军官的样子：大檐帽（帽徽是青天白日），立翻领的军服，领章（将官、校官样式示意），武装带。
五官按人物的 id 换着画（脸型、眉眼、鼻子、嘴的宽窄都不一样），年纪按出生年份画（皱纹、鬓角的白发）。
画面是旧照片一样的棕褐色，右下角写着“示意像”。

在项目文件夹里运行：python3 tools/make_portraits.py [id ...]（约三分钟；只重做地图上的小圆头像：--badges）
写出 assets/portraits/<id>.png（480 x 600，游戏里缩小显示）和 assets/portraits/badge/<id>.png（地图上的小圆头像，128 x 128）。"""
import cairosvg, hashlib, io, json, math, os, sys
import numpy as np, cv2
from PIL import Image, ImageDraw, ImageFont

W, H = 480, 600
OUT = 'assets/portraits/'
FONT = 'assets/font_full.otf'


def mask(body, w=W, h=H):
    s = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}">{body}</svg>'
    im = Image.open(io.BytesIO(cairosvg.svg2png(bytestring=s.encode(), output_width=w, output_height=h))).convert('RGBA')
    return np.asarray(im).astype(np.float32)[..., 3] / 255


def blur(m, s):
    return cv2.GaussianBlur(m, (0, 0), s) if s > 0 else m


def pts(p):
    return ' '.join(f'{x:.1f},{y:.1f}' for x, y in p)


def smooth(p, closed=True):
    """A Catmull-Rom curve through the points, as an SVG path."""
    n = len(p)
    q = p + p[:3] if closed else [p[0]] + p + [p[-1]]
    d = f'M{q[1][0]:.1f},{q[1][1]:.1f} ' if closed else f'M{p[0][0]:.1f},{p[0][1]:.1f} '
    rng_ = range(1, n + 1) if closed else range(1, n)
    for i in rng_:
        p0, p1, p2, p3 = q[i - 1], q[i], q[i + 1], q[i + 2]
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        d += f'C{c1[0]:.1f},{c1[1]:.1f} {c2[0]:.1f},{c2[1]:.1f} {p2[0]:.1f},{p2[1]:.1f} '
    return d + ('Z' if closed else '')


class Canvas:
    """Values from 0 (black) to 1 (white); coloured like an old print at the end."""

    def __init__(self, rng):
        self.rng = rng
        yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
        d = np.sqrt(((xx - 240) / 300) ** 2 + ((yy - 250) / 360) ** 2)
        self.v = 0.80 - 0.42 * np.clip(d, 0, 1.3) ** 1.6
        self.v += self.noise(((90, .035), (25, .02)))
        self.xx, self.yy = xx, yy

    def noise(self, scales):
        o = np.zeros((H, W), np.float32)
        for s, k in scales:
            o += cv2.resize(self.rng.standard_normal((H // s + 3, W // s + 3)).astype(np.float32), (W, H), interpolation=cv2.INTER_CUBIC) * k
        return o

    def fill(self, m, value, alpha=1.0):
        m = np.clip(m * alpha, 0, 1)
        self.v = self.v * (1 - m) + value * m

    def shade(self, m, k):
        """Darken (k < 1) or lighten (k > 1) where the mask is."""
        m = np.clip(m, 0, 1)
        self.v = self.v * (1 - m) + np.clip(self.v * k, 0, 1) * m

    def shape(self, body, value, alpha=1.0, soft=0.0):
        m = blur(mask(body), soft)
        self.fill(m, value, alpha)
        return m


def jitter(r, a, b):
    return a + (b - a) * r.random()


def draw(person):
    seed = int(hashlib.md5(person['id'].encode()).hexdigest()[:8], 16)
    r = np.random.default_rng(seed)
    life = person.get('life', '')
    born = int(life[:4]) if life[:4].isdigit() else 0
    rank = person.get('rank', '')
    general = '将' in rank
    age = 1937 - born if born else (40 if general else 33)
    old = np.clip((age - 30) / 25, 0, 1)            # 0 young, 1 about 55 and older
    c = Canvas(r)

    # ---- the person's own proportions
    turn = jitter(r, -1, 1) * 0.30                  # a little to one side, as in studio portraits
    fw = jitter(r, 0.88, 1.10)                      # face width
    fl = jitter(r, 0.95, 1.07)                      # face length
    jaw = jitter(r, 0, 1)                           # 0 oval, 1 square
    cheek = jitter(r, 0, 1)
    cx = 240 + turn * 18
    fx = cx + turn * 10                             # the features shift further than the outline
    top, chin = 182, 182 + 218 * fl
    hw = 96 * fw                                    # half width at the cheekbones
    eye_y = 270 + (fl - 1) * 60
    sp = 39 * jitter(r, 0.95, 1.06)                 # half distance between the eyes
    nose_len = 62 * jitter(r, 0.92, 1.08)
    nose_w = 22 * jitter(r, 0.85, 1.15)
    mouth_y = eye_y + nose_len + 36 * jitter(r, 0.92, 1.1)
    mouth_w = 31 * jitter(r, 0.85, 1.12)
    brow_t = jitter(r, 6.5, 10.5)
    brow_tilt = jitter(r, -4, 9)
    lid = jitter(r, 0, 1)
    skin = 0.70 - 0.04 * r.random()
    near, far = (1 - turn * 0.9), (1 + turn * 0.9)   # the side turned away is drawn narrower

    # ---- body: tunic, shoulder straps, pockets, buttons, cross strap
    tun = 0.30
    body = smooth([(cx - 52, 410), (cx - 120, 440), (cx - 196, 486), (cx - 238, 560), (cx - 250, 640),
                   (cx + 250, 640), (cx + 238, 560), (cx + 196, 486), (cx + 120, 440), (cx + 52, 410)])
    m_body = c.shape(f'<path d="{body}"/>', tun)
    light = np.clip((cx + 60 - c.xx) / 380, 0, 1) * m_body       # light from the upper left
    c.shade(light * 0.6, 1.35)
    c.shade(m_body * np.clip((c.yy - 520) / 120, 0, 1), 0.8)
    for s in (-1, 1):                                            # seams and shoulder straps
        x0 = cx + s * 120
        c.shape(f'<path d="M{x0},{438} Q{cx + s * 175},{456} {cx + s * 214},{498}" stroke="black" stroke-width="3" fill="none"/>', 0.2, 0.7)
        c.shape(f'<polygon points="{pts([(cx + s * 128, 446), (cx + s * 200, 482), (cx + s * 192, 498), (cx + s * 122, 462)])}"/>', 0.26)
        c.shape(f'<circle cx="{cx + s * 136}" cy="{456}" r="5"/>', 0.62)
    for s in (-1, 1):                                            # chest pockets with flaps
        x0 = cx + s * 92
        c.shape(f'<rect x="{x0 - 40}" y="520" width="80" height="80" rx="4" stroke="black" stroke-width="2.5" fill="none"/>', 0.2, 0.6)
        c.shape(f'<path d="M{x0 - 44},518 L{x0 + 44},518 L{x0 + 42},542 L{x0},552 L{x0 - 42},542 Z"/>', 0.27)
        c.shape(f'<path d="M{x0 - 44},518 L{x0 + 44},518 L{x0 + 42},542 L{x0},552 L{x0 - 42},542 Z" stroke="black" stroke-width="2" fill="none"/>', 0.16, 0.7)
        c.shape(f'<circle cx="{x0}" cy="541" r="5"/>', 0.6)
    for y in (478, 530, 584):                                    # the row of buttons
        c.shape(f'<circle cx="{cx + 2}" cy="{y}" r="6"/>', 0.62)
        c.shape(f'<circle cx="{cx}" cy="{y - 2}" r="2.5"/>', 0.85, 0.7)
    c.shape(f'<line x1="{cx + 2}" y1="452" x2="{cx + 2}" y2="610" stroke="black" stroke-width="2"/>', 0.18, 0.5)
    strap = [(cx - 168, 470), (cx - 140, 462), (cx + 150, 612), (cx + 118, 612)]
    c.shape(f'<polygon points="{pts(strap)}"/>', 0.17)
    c.shape(f'<line x1="{cx - 150}" y1="463" x2="{cx + 140}" y2="612" stroke="black" stroke-width="2"/>', 0.42, 0.6)

    # ---- neck and collar
    nk = smooth([(cx - 44, 360), (cx + 44, 360), (cx + 48, 430), (cx, 448), (cx - 48, 430)])
    m_neck = c.shape(f'<path d="{nk}"/>', skin - 0.08)
    c.shade(m_neck * np.clip((420 - c.yy) / 60, 0, 1) * blur(mask(f'<path d="{nk}"/>'), 2), 0.72)
    c.shade(m_neck * np.clip((c.xx - cx) / 50, 0, 1), 0.85)
    for s in (-1, 1):                     # the turned-down collar, closed at the throat
        wing = [(cx + s * 2, 452), (cx + s * 56, 404), (cx + s * 76, 420), (cx + s * 66, 470), (cx + s * 8, 478)]
        c.shape(f'<polygon points="{pts(wing)}"/>', tun - 0.02 if s > 0 else tun + 0.06)
        c.shape(f'<polygon points="{pts(wing)}" stroke="black" stroke-width="2.4" fill="none" stroke-linejoin="round"/>', 0.14, 0.8)
        # collar tab: a gold patch for a general, with a line for field officers; triangles for the grade (a sketch)
        tab = [(cx + s * 22, 450), (cx + s * 56, 420), (cx + s * 64, 434), (cx + s * 30, 464)]
        c.shape(f'<polygon points="{pts(tab)}"/>', 0.74 if general else 0.5)
        c.shape(f'<polygon points="{pts(tab)}" stroke="black" stroke-width="1.6" fill="none"/>', 0.25, 0.8)
        if not general:
            c.shape(f'<line x1="{cx + s * 26}" y1="457" x2="{cx + s * 60}" y2="427" stroke="black" stroke-width="2"/>', 0.8, 0.9)
        n = {'上将': 3, '中将': 2, '少将': 1, '上校': 3, '中校': 2, '少校': 1}.get(rank, 1)
        for i in range(n):
            t = (i + 1) / (n + 1)
            px, py = cx + s * (26 + 32 * t), 457 - 30 * t
            c.shape(f'<polygon points="{pts([(px, py - 5), (px - 4.5, py + 3), (px + 4.5, py + 3)])}"/>', 0.25 if general else 0.82)

    # ---- ears
    for s, k in ((-1, near), (1, far)):
        ex = cx + s * (hw * k + 4)
        ear = smooth([(ex - s * 8, eye_y - 18), (ex + s * 12, eye_y - 12), (ex + s * 14, eye_y + 22), (ex + s * 4, eye_y + 44), (ex - s * 8, eye_y + 40)])
        c.shape(f'<path d="{ear}"/>', skin - 0.1)
        c.shape(f'<path d="M{ex + s * 2},{eye_y - 4} q{s * 8},{10} {s * 2},{34}" stroke="black" stroke-width="2.5" fill="none"/>', 0.35, 0.6, 1)

    # ---- face
    jx = hw * (0.55 + 0.25 * jaw)
    def side(s, k):
        return [(cx + s * hw * 0.88 * k, top), (cx + s * hw * k, eye_y - 6), (cx + s * hw * (0.97 - 0.04 * cheek) * k, eye_y + 46),
                (cx + s * jx * k + s * 6, chin - 52 + 22 * (1 - jaw)), (cx + s * (26 + 12 * jaw) * k, chin - 6)]
    outline = side(-1, near) + [(cx + turn * 6, chin + 2)] + side(1, far)[::-1]
    face = smooth(outline)
    m_face = c.shape(f'<path d="{face}"/>', skin)
    # light from the upper left: the far side, under the cheekbones and the jaw in shadow
    sh = np.clip((c.xx - (fx + 12)) / (hw * 0.9), 0, 1) ** 1.3
    c.shade(m_face * blur(sh, 6), 0.74)
    c.shade(m_face * blur(mask(f'<ellipse cx="{cx + hw * 0.72 * far}" cy="{eye_y + 60}" rx="{30}" ry="{34}"/>'), 14), 0.84 - 0.06 * cheek)
    c.shade(m_face * blur(mask(f'<ellipse cx="{cx - hw * 0.72 * near}" cy="{eye_y + 62}" rx="{20}" ry="{30}"/>'), 12), 0.93 - 0.05 * cheek)
    c.shade(m_face * blur(mask(f'<path d="M{cx - jx},{chin - 40} Q{cx},{chin + 26} {cx + jx},{chin - 40} L{cx + jx},{chin + 10} L{cx - jx},{chin + 10} Z"/>'), 9), 0.88)
    c.shade(m_face * np.clip((top + 52 - c.yy) / 52, 0, 1), 0.62)          # the shadow of the peak on the brow
    c.shade(m_face * blur(mask(f'<ellipse cx="{cx - 40}" cy="{eye_y - 30}" rx="40" ry="16"/>'), 12), 1.08)
    # the planes of the face: lit forehead, cheekbone and bridge of the nose on the near side
    c.shade(m_face * blur(mask(f'<ellipse cx="{cx - hw * 0.45 * near}" cy="{eye_y + 26}" rx="{24}" ry="{16}"/>'), 10), 1.10)
    c.shade(m_face * blur(mask(f'<ellipse cx="{fx - 2}" cy="{eye_y + nose_len * 0.45}" rx="7" ry="{nose_len * 0.4}"/>'), 5), 1.08)
    c.shade(m_face * blur(mask(f'<path d="M{cx + hw * far},{top} L{cx + hw * 0.55 * far},{top} Q{cx + hw * 0.62 * far},{eye_y + 60} {cx + jx * far},{chin} L{cx + hw * far + 20},{chin} Z"/>'), 16), 0.86)
    if old > 0.5:          # the cheeks fall in a little with the years
        for s_, k_ in ((-1, near), (1, far)):
            c.shade(m_face * blur(mask(f'<ellipse cx="{cx + s_ * hw * 0.62 * k_}" cy="{eye_y + 84}" rx="16" ry="24"/>'), 10), 1 - 0.1 * old)
    # outline of the face, faint
    c.shape(f'<path d="{face}" stroke="black" stroke-width="2.4" fill="none"/>', 0.3, 0.55, 0.8)

    # ---- hair at the temples, below the cap
    hair = 0.17 + 0.42 * old * r.random()
    for s, k in ((-1, near), (1, far)):
        hx = cx + s * hw * 0.92 * k
        burn = smooth([(hx - s * 6, top - 6), (hx + s * 8, top - 4), (hx + s * 7, eye_y - 22), (hx + s * 1, eye_y - 14), (hx - s * 6, top + 20)])
        c.shape(f'<path d="{burn}"/>', hair, 0.85, 1.6)

    # ---- eyes and brows
    for s, k in ((-1, near), (1, far)):
        ex, ey = fx + s * sp * k, eye_y
        ew = 17 * k
        c.shade(blur(mask(f'<ellipse cx="{ex}" cy="{ey - 2}" rx="{ew + 12}" ry="14"/>'), 7), 0.8)   # eye socket
        eye = f'M{ex - ew},{ey} Q{ex},{ey - 10 - 2 * lid} {ex + ew},{ey + 1} Q{ex},{ey + 7} {ex - ew},{ey} Z'
        m_eye = c.shape(f'<path d="{eye}"/>', 0.66)
        ix = ex + turn * 5
        c.fill(m_eye * mask(f'<circle cx="{ix}" cy="{ey}" r="6.8"/>'), 0.12)
        c.fill(m_eye * mask(f'<circle cx="{ix - 2}" cy="{ey - 2}" r="1.6"/>'), 0.85, 0.8)
        c.shape(f'<path d="M{ex - ew - 2},{ey + 1} Q{ex},{ey - 11 - 2 * lid} {ex + ew + 2},{ey + 1}" stroke="black" stroke-width="{3.2 + lid}" fill="none" stroke-linecap="round"/>', 0.1, 0.95)
        c.shape(f'<path d="M{ex - ew + 3},{ey - 8 - 2 * lid} Q{ex},{ey - 15 - 3 * lid} {ex + ew},{ey - 6}" stroke="black" stroke-width="1.6" fill="none"/>', 0.3, 0.45 + 0.3 * lid)
        c.shape(f'<path d="M{ex - ew + 4},{ey + 5} Q{ex},{ey + 10} {ex + ew - 2},{ey + 4}" stroke="black" stroke-width="1.5" fill="none"/>', 0.35, 0.5)
        if old > 0.45:      # lines at the corner of the eye
            for i in range(2):
                c.shape(f'<path d="M{ex + s * (ew + 4)},{ey + 2 + i * 6} l{s * 9},{3 + i * 4}" stroke="black" stroke-width="1.2" fill="none"/>', 0.35, 0.4 * old)
        by = ey - 22
        b0, b1 = ex - s * (ew - 2), ex + s * (ew + 8)
        tilt = brow_tilt * (1 if s < 0 else 1)
        brow = smooth([(b0, by + 3), (ex, by - 4 - tilt * 0.3), (b1, by + tilt * 0.6 - 1), (b1 - s * 2, by + tilt * 0.6 + brow_t * 0.45),
                       (ex, by - 4 - tilt * 0.3 + brow_t * 0.8), (b0, by + 3 + brow_t)])
        c.shape(f'<path d="{brow}"/>', 0.13, 0.92, 0.9)

    # ---- nose
    ny = eye_y + nose_len
    c.shape(f'<path d="M{fx + 8},{eye_y + 4} Q{fx + 14},{ny - 26} {fx + nose_w * 0.75},{ny - 4}" stroke="black" stroke-width="4" fill="none"/>', 0.3, 0.35, 3)
    c.shade(blur(mask(f'<ellipse cx="{fx + nose_w * 0.55}" cy="{ny - 14}" rx="{nose_w * 0.5}" ry="20"/>'), 7), 0.84)
    c.shade(blur(mask(f'<ellipse cx="{fx - 4}" cy="{ny - 10}" rx="7" ry="10"/>'), 4), 1.12)
    for s in (-1, 1):
        c.shape(f'<path d="M{fx + s * nose_w * 0.95},{ny - 12} Q{fx + s * (nose_w + 4)},{ny + 2} {fx + s * nose_w * 0.55},{ny + 4}" stroke="black" stroke-width="2.4" fill="none" stroke-linecap="round"/>', 0.22, 0.7)
        c.shape(f'<ellipse cx="{fx + s * nose_w * 0.42}" cy="{ny + 2}" rx="5.5" ry="2.8"/>', 0.12, 0.85, 0.6)
    c.shade(blur(mask(f'<ellipse cx="{fx + 4}" cy="{ny + 12}" rx="{nose_w}" ry="7"/>'), 5), 0.86)

    # ---- mouth
    my = mouth_y
    smile = jitter(r, -3.5, 0.5)
    c.shape(f'<path d="M{fx},{ny + 8} L{fx},{my - 6}" stroke="black" stroke-width="7" fill="none"/>', 0.3, 0.12, 3)    # philtrum
    c.shape(f'<path d="M{fx - mouth_w},{my + smile} Q{fx - mouth_w * 0.4},{my - 4} {fx},{my - 1} Q{fx + mouth_w * 0.4},{my - 4} {fx + mouth_w},{my + smile}" stroke="black" stroke-width="3.2" fill="none" stroke-linecap="round"/>', 0.12, 0.92)
    c.shade(blur(mask(f'<path d="M{fx - mouth_w * 0.9},{my - 1} Q{fx},{my - 12} {fx + mouth_w * 0.9},{my - 1} Z"/>'), 2), 0.82)
    c.shade(blur(mask(f'<ellipse cx="{fx + 2}" cy="{my + 9}" rx="{mouth_w * 0.6}" ry="5"/>'), 3), 1.08)
    c.shade(blur(mask(f'<ellipse cx="{fx + 3}" cy="{my + 20}" rx="{mouth_w * 0.55}" ry="5"/>'), 4), 0.82)
    lines = 0.15 + 0.6 * old
    for s in (-1, 1):            # the lines from the nose to the mouth
        c.shape(f'<path d="M{fx + s * (nose_w + 4)},{ny - 2} Q{fx + s * (mouth_w + 14)},{my - 16} {fx + s * (mouth_w + 10)},{my - 2}" stroke="black" stroke-width="2" fill="none" stroke-linecap="round"/>', 0.34, lines * 0.8, 1.5)
    c.shade(m_face * blur(mask(f'<ellipse cx="{fx + 2}" cy="{chin - 22}" rx="{18 + 10 * jaw}" ry="10"/>'), 6), 1.06)

    # ---- cap: crown, dark band, black peak, the sun badge; a little larger or smaller, a little tilted
    ct = 98 - jitter(r, -6, 10)
    cs, tilt_cap = jitter(r, 0.95, 1.05), jitter(r, -2.5, 2.5)
    g0 = f'<g transform="translate({cx},190) rotate({tilt_cap:.2f}) scale({cs:.3f}) translate({-cx},-190)">'
    shape0 = c.shape
    c.shape = lambda body, *a, **k: shape0(g0 + body + '</g>', *a, **k)
    crown = smooth([(cx - 150, 150), (cx - 120, ct + 2), (cx - 30, ct - 18), (cx + 70, ct - 16), (cx + 150, ct + 6), (cx + 158, 150),
                    (cx + 116, 186), (cx - 112, 186)])
    m_crown = c.shape(f'<path d="{crown}"/>', 0.34)
    c.shade(m_crown * np.clip((c.xx - cx) / 160, 0, 1), 0.8)
    c.shade(m_crown * blur(mask(f'<ellipse cx="{cx - 50}" cy="{ct + 6}" rx="70" ry="16"/>'), 12), 1.25)
    c.shape(f'<path d="M{cx - 128},{ct + 30} Q{cx},{ct + 14} {cx + 140},{ct + 32}" stroke="black" stroke-width="2" fill="none"/>', 0.22, 0.5)
    band = f'M{cx - 114},{160} Q{cx},{150} {cx + 118},{160} L{cx + 114},{192} Q{cx},{186} {cx - 110},{192} Z'
    c.shape(f'<path d="{band}"/>', 0.15)
    c.shape(f'<path d="M{cx - 112},{189} Q{cx},{182} {cx + 115},{189}" stroke="black" stroke-width="3" fill="none"/>', 0.55, 0.6)   # chin strap
    peak = f'M{cx - 112},{189} Q{cx},{180} {cx + 116},{189} Q{cx + 104},{214} {cx + 4},{222} Q{cx - 98},{216} {cx - 112},{189} Z'
    c.shape(f'<path d="{peak}"/>', 0.06)
    c.shape(f'<path d="M{cx - 80},{204} Q{cx - 10},{214} {cx + 50},{206}" stroke="white" stroke-width="3" fill="none"/>', 0.5, 0.45, 1.5)
    bx, by_ = cx + turn * 8, 136
    c.shape(f'<circle cx="{bx}" cy="{by_}" r="21"/>', 0.22)
    rays = []
    for i in range(12):
        a0 = i * math.tau / 12
        rays += [(bx + math.cos(a0 - 0.13) * 9, by_ + math.sin(a0 - 0.13) * 9), (bx + math.cos(a0) * 17, by_ + math.sin(a0) * 17),
                 (bx + math.cos(a0 + 0.13) * 9, by_ + math.sin(a0 + 0.13) * 9)]
    c.shape(f'<polygon points="{pts(rays)}"/>', 0.88)
    c.shape(f'<circle cx="{bx}" cy="{by_}" r="8.5"/>', 0.22)
    c.shape(f'<circle cx="{bx}" cy="{by_}" r="6.5"/>', 0.88)
    c.shape(f'<circle cx="{bx}" cy="{by_}" r="21.5" stroke="black" stroke-width="2" fill="none"/>', 0.75, 0.7)
    c.shape = shape0

    # ---- an old print: soft, grainy, sepia, an oval vignette, a thin border and the label
    z, dx, dy = jitter(r, 0.95, 1.06), jitter(r, -12, 12), jitter(r, -6, 14)     # the sitter a little nearer or further
    M = np.float32([[z, 0, (1 - z) * 240 + dx], [0, z, (1 - z) * 300 + dy]])
    v = cv2.warpAffine(c.v, M, (W, H), borderMode=cv2.BORDER_REFLECT)
    v = v * jitter(r, 0.94, 1.05)
    v = cv2.GaussianBlur(v, (0, 0), 0.7)
    v += c.noise(((2, .014), (6, .012)))
    yy, xx = c.yy, c.xx
    d = np.sqrt(((xx - 240) / 260) ** 2 + ((yy - 300) / 330) ** 2)
    v *= 1 - 0.32 * np.clip((d - 0.7) / 0.5, 0, 1)
    v = np.clip(v, 0, 1)
    dark, mid, lightc = np.array([38, 29, 22]), np.array([150, 124, 92]), np.array([238, 226, 200])
    t = v[..., None]
    rgb = np.where(t < 0.5, dark + (mid - dark) * (t / 0.5), mid + (lightc - mid) * ((t - 0.5) / 0.5))
    im = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8))
    g = ImageDraw.Draw(im)
    g.rectangle([9, 9, W - 10, H - 10], outline=(214, 200, 168), width=2)
    g.rectangle([15, 15, W - 16, H - 16], outline=(120, 100, 74), width=1)
    f = ImageFont.truetype(FONT, 22)
    label = '示意像'
    tw = g.textlength(label, font=f)
    g.rectangle([W - 34 - tw, H - 52, W - 22, H - 22], fill=(32, 26, 20))
    g.text((W - 28 - tw, H - 50), label, font=f, fill=(226, 210, 176))
    return im


def badge(im):
    """A round head for the map: the face and cap, a dark ring and a thin gold edge."""
    S = 128
    crop = im.crop((62, 78, 418, 434)).resize((S - 12, S - 12), Image.LANCZOS)
    out = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    g = ImageDraw.Draw(out)
    g.ellipse([0, 0, S - 1, S - 1], fill=(24, 20, 16, 255))
    m = Image.new('L', crop.size, 0)
    ImageDraw.Draw(m).ellipse([1, 1, crop.size[0] - 2, crop.size[1] - 2], fill=255)
    out.paste(crop, (6, 6), m)
    g.ellipse([1, 1, S - 2, S - 2], outline=(201, 162, 74, 255), width=4)
    g.ellipse([6, 6, S - 7, S - 7], outline=(40, 32, 24, 255), width=2)
    return out


def main():
    people = json.load(open('battles/portraits.json'))['people']
    if sys.argv[1:] == ['--badges']:       # only the round heads again, from the drawings already made
        for p in people:
            badge(Image.open(OUT + p['id'] + '.png').convert('RGB')).save(OUT + 'badge/' + p['id'] + '.png', optimize=True)
        return
    only = set(sys.argv[1:])
    os.makedirs(OUT + 'badge', exist_ok=True)
    for p in people:
        if only and p['id'] not in only:
            continue
        im = draw(p)
        im.save(OUT + p['id'] + '.png', optimize=True)
        badge(im).save(OUT + 'badge/' + p['id'] + '.png', optimize=True)
    print('drew', len(only) if only else len(people))


if __name__ == '__main__':
    main()
