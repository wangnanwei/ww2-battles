"""The ground of the 3D sample of the Luodian battle (docs/改动记录.md, "罗店3D样板").

Run in the project folder:  python3 tools/map3d/make.py
Reads the painted battle map (battles/luodian_1937/map: the sharp tiles a_*.webp, which have no houses or trees on them,
and water.png) and writes battles/luodian_1937/map3d/:
  ground_far.webp  the whole map at a quarter of its size, laid over the 3D ground where no sharp tile is loaded
  height.bin       the height of the ground at an eighth of the map's size: "HGT1", width and height (32 bits each),
                   then one 16-bit number for each point, row by row, 0..65535 standing for LOW..HIGH map pixels: gentle
                   rises, villages a little higher, the creeks and the river sunk. Only a picture: the rules never read it.
Needs numpy and Pillow.
"""
import json, os
import numpy as np
from PIL import Image, ImageFilter

SRC = 'battles/luodian_1937/map'
OUT = 'battles/luodian_1937/map3d'
LOW, HIGH = -40.0, 40.0          # map pixels that 0 and 65535 stand for
TILE = 1024


def far_ground(w, h):
    big = Image.new('RGB', (w // 4, h // 4))
    for j in range((h + TILE - 1) // TILE):
        for i in range((w + TILE - 1) // TILE):
            t = Image.open(f'{SRC}/a_{i}_{j}.webp').convert('RGB')
            t = t.crop((0, 0, min(TILE, w - i * TILE), min(TILE, h - j * TILE)))
            t = t.resize((max(1, t.width // 4), max(1, t.height // 4)), Image.LANCZOS)
            big.paste(t, (i * TILE // 4, j * TILE // 4))
    big.save(f'{OUT}/ground_far.webp', quality=88, method=6)


def hex_center(m, c, r):
    rad = m['hex'] / 3 ** 0.5
    return (m['origin'][0] + m['hex'] * (c + 0.5 * (r & 1)), m['origin'][1] + rad * 1.5 * r)


def heights(m, w, h):
    sw, sh = w // 8, h // 8
    # terrain of each cell, spread smoothly: villages and towns stand a little higher, the beach and the river low
    lift = {'V': 5.0, 'T': 4.0, 'R': 1.5, 'D': 1.5, 'A': 0.0, 'C': -2.0, 'B': -4.0, 'W': -14.0}
    field = np.zeros((sh, sw), np.float32)
    weight = np.zeros((sh, sw), np.float32)
    yy, xx = np.mgrid[0:sh, 0:sw].astype(np.float32) * 8.0
    rad = m['hex'] / 3 ** 0.5
    for r, row in enumerate(m['terrain']):
        for c, k in enumerate(row):
            x, y = hex_center(m, c, r)
            x0, x1 = int(max(0, (x - 2 * rad) / 8)), int(min(sw, (x + 2 * rad) / 8))
            y0, y1 = int(max(0, (y - 2 * rad) / 8)), int(min(sh, (y + 2 * rad) / 8))
            if x0 >= x1 or y0 >= y1:
                continue
            d2 = (xx[y0:y1, x0:x1] - x) ** 2 + (yy[y0:y1, x0:x1] - y) ** 2
            g = np.exp(-d2 / (2 * (rad * 0.7) ** 2))
            field[y0:y1, x0:x1] += g * lift.get(k, 0.0)
            weight[y0:y1, x0:x1] += g
    field = field / np.maximum(weight, 1e-3)
    # gentle rolling ground: a few long waves, fixed (no chance drawn)
    rng = np.random.default_rng(1937)
    roll = np.zeros_like(field)
    for _ in range(14):
        k = rng.uniform(0.0006, 0.0022)
        a = rng.uniform(0, np.pi)
        ph = rng.uniform(0, 2 * np.pi)
        roll += np.sin((xx * np.cos(a) + yy * np.sin(a)) * k * 2 * np.pi + ph) * rng.uniform(0.8, 2.2)
    field += roll
    # the water sinks: the mask blurred twice, a narrow bank and a wide gentle slope
    water = Image.open(f'{SRC}/water.png').convert('L').resize((sw, sh), Image.BILINEAR)
    near = np.asarray(water.filter(ImageFilter.GaussianBlur(1.2)), np.float32) / 255.0
    wide = np.asarray(water.filter(ImageFilter.GaussianBlur(5)), np.float32) / 255.0
    field -= np.clip(near * 1.6, 0, 1) * 9.0 + wide * 5.0
    field = np.clip(field, LOW, HIGH)
    out = ((field - LOW) / (HIGH - LOW) * 65535.0).round().astype(np.uint16)
    with open(f'{OUT}/height.bin', 'wb') as f:
        f.write(b'HGT1' + np.array([sw, sh], '<u4').tobytes() + out.astype('<u2').tobytes())
    print('height', field.min(), field.max(), field.shape)


def main():
    m = json.load(open('battles/luodian_1937/map.json'))
    w, h = m['size']
    os.makedirs(OUT, exist_ok=True)
    far_ground(w, h)
    heights(m, w, h)


if __name__ == '__main__':
    main()
