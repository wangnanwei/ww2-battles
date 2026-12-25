"""Paints battles/theatre/outer.webp: a coarse picture under the painted theatre that reaches east to the sea, so that all
of Shanghai, Pudong included, fits on the page. 1 px = 25.6 units of the map (40 m). Inside the painted part it is that
painting made smaller; east of it the coast comes from Natural Earth (battles/luodian_1937/region.json, as the painted part
uses it), the land and the water take the texture of plain parts of the painting. East of the Huangpu there are no old maps:
no creeks, villages or roads are drawn there. Run from the project folder: python3 tools/map_theatre/outer.py"""
import glob, json, re
import cv2, numpy as np
from PIL import Image

T = json.load(open('battles/theatre.json'))
X0, Y0, U, W, H = T['ground']                  # the painted part: corner, units per pixel, size
S = 25.6                                       # units per pixel of this picture
EAST = 46000                                   # the sea lies west of this everywhere south of the Yangtze
OX, OY = X0, Y0
OW, OH = int((EAST - OX) / S), int(H * U / S)
# the painted part at its half size, made smaller
bw, bh = (W + 1) // 2, (H + 1) // 2
half = np.zeros((bh, bw, 3), np.uint8)
for f in glob.glob('battles/theatre/b_*.webp'):
    i, j = map(int, re.findall(r'b_(\d+)_(\d+)', f)[0])
    t = np.array(Image.open(f).convert('RGB'))
    h, w = min(t.shape[0], bh - j * 1024), min(t.shape[1], bw - i * 1024)
    half[j * 1024:j * 1024 + h, i * 1024:i * 1024 + w] = t[:h, :w]
k = U * 2 / S                                  # size of a half-size pixel here
small = cv2.resize(half, (round(bw * k), round(bh * k)), interpolation=cv2.INTER_AREA)
# land and water east of it
R = json.load(open('battles/luodian_1937/region.json'))
land = np.zeros((OH, OW), np.uint8)
for p in R['land']:
    q = np.round((np.array(p, float) - [OX, OY]) / S).astype(np.int32)
    cv2.fillPoly(land, [q], 255)


rng = np.random.default_rng(1937)


def noise(sigma, size):
    """Smooth random field of unit spread."""
    n = cv2.GaussianBlur(rng.standard_normal(size).astype(np.float32), (0, 0), sigma)
    return n / (n.std() + 1e-6)


def texture(src, y0, x0, n, size):
    """Paper like that of a plain patch of the painting: its colour, its blotches and its fine grain, made anew
    rather than copied, so that nothing repeats."""
    p = src[y0:y0 + n, x0:x0 + n].astype(np.float32)
    mean = p.reshape(-1, 3).mean(0)
    lum = p.mean(2)
    big = cv2.GaussianBlur(lum, (0, 0), 12).std()
    fine = (lum - cv2.GaussianBlur(lum, (0, 0), 2)).std()
    shade = noise(14, size) * big * 0.7 + noise(40, size) * big * 0.7 + noise(0.8, size) * fine
    return np.clip(mean + shade[..., None] * (mean / mean.mean()), 0, 255)


# a plain stretch of land south-west of Shanghai, and the open water of Hangzhou Bay, picked by eye
LAND_AT, SEA_AT, N = (1800, 600), (2230, 1300), 180
L = texture(small, *LAND_AT, N, (OH, OW))
Wt = texture(small, *SEA_AT, N, (OH, OW))
# the coast of Natural Earth is a few straight strokes: round it off and let it wander a little
edge = cv2.GaussianBlur(land.astype(np.float32) / 255.0, (0, 0), 5) + noise(6, (OH, OW)) * 0.06
soft = np.clip((edge - 0.5) * 6 + 0.5, 0, 1)[..., None]
land = (soft[..., 0] > 0.5).astype(np.uint8) * 255
out = (L * soft + Wt * (1 - soft)).astype(np.uint8)
# a thin darker line along the shore, as the painting has
shore = cv2.morphologyEx(land, cv2.MORPH_GRADIENT, np.ones((3, 3), np.uint8)) > 0
out[shore] = (out[shore].astype(np.float32) * 0.82).astype(np.uint8)
# the painted part, its last column carried a little way east so that the seam fades
ext = cv2.copyMakeBorder(small, 0, OH - small.shape[0], 0, OW - small.shape[1], cv2.BORDER_REPLICATE).astype(np.float32)
fade = np.clip(1 - (np.arange(OW) - small.shape[1]) / 24.0, 0, 1)[None, :, None]
fade[:, :small.shape[1]] = 1
out = (ext * fade + out * (1 - fade)).astype(np.uint8)
Image.fromarray(out).save('battles/theatre/outer.webp', quality=82, method=6)
print('outer', OW, OH, 'corner', OX, OY, 'units per pixel', S)
