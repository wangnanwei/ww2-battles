"""Makes battles/luodian_1937/region.json from the coast of the first battle's film: the same data, moved into the
coordinates of the Luodian map (1 unit = 1.5625 m). The place of the old map on the globe is found by laying its bank of
the Yangtze over the modern one, starting from the approximate position of Luodian (121.341 E, 31.414 N)."""
import json, math
from pyproj import Transformer

T = Transformer.from_crs(4326, 32651, always_xy=True)
A = "battles/shanghai_1937/region.json"
F = "battles/luodian_1937/"
S = 1.25 / 1.5625
e, n = T.transform(121.341, 31.414)
luo = [(e - 352366.9) / 1.25 * S, (3465551.1 - n) / 1.25 * S]
m = json.load(open(F + "map.json"))
p = next(p for p in m["places"] if p["id"] == "luodian")["pos"]
dx, dy = p[0] - luo[0], p[1] - luo[1]
r = json.load(open(A))
H, R = 320, 320 / math.sqrt(3)
rows = m["terrain"]
bank = []
for y, row in enumerate(rows):
    for x, k in enumerate(row):
        if k == "B":
            bank.append((80 + H * (x + 0.5 * (y & 1)) + 150, 101.61 + R * 1.5 * y - 90))      # its river side
pts = []
for a in r["land"]:
    q = [(x * S + dx, y * S + dy) for x, y in a]
    for (x1, y1), (x2, y2) in zip(q, q[1:] + q[:1]):
        k = max(1, int(math.dist((x1, y1), (x2, y2)) / 200))
        if min(x1, x2) < 14000 and max(x1, x2) > -4000 and min(y1, y2) < 9000 and max(y1, y2) > -6000:
            pts += [(x1 + (x2 - x1) * i / k, y1 + (y2 - y1) * i / k) for i in range(k)]


def off(sx, sy):
    return sum(min(math.dist((bx, by), (x + sx, y + sy)) for x, y in pts) for bx, by in bank) / len(bank)


# only across the bank (to the north-east or south-west): along it nothing can be told
best = min(range(-6000, 6001, 100), key=lambda d: off(d * 0.62, -d * 0.78))
print("沿岸对齐：移动 %d 单位（约 %.1f 公里），平均误差 %.0f 米" % (best, best * 1.5625 / 1000, off(best * 0.62, -best * 0.78) * 1.5625))
dx += best * 0.62
dy -= best * 0.78
go = lambda a: [[round(x * S + dx), round(y * S + dy)] for x, y in a]
out = {k: [go(a) for a in r[k]] for k in ("land", "lakes", "rivers")}
# the part of the rivers that the map of the first battle covers in its own film, by hand from that map
out["rivers"].append(go([[8700, 60], [8950, 1500], [8900, 3200], [8300, 4700], [6900, 5800], [5000, 5900], [3750, 6250], [3500, 7000], [3700, 8060]]))
out["rivers"].append(go([[0, 6350], [1500, 6500], [2600, 6250], [3700, 6300]]))
out["wide"] = [3, 5, 6]
json.dump(out, open(F + "region.json", "w"), separators=(",", ":"))
for name, a in dict(吴淞=(121.497, 31.376), 宝山=(121.493, 31.407), 浏河=(121.265, 31.51), 嘉定=(121.245, 31.383), 上海市区=(121.48, 31.24), 大场=(121.411, 31.297), 长江口=(121.9, 31.6), 杭州湾=(121.2, 30.4), 太湖=(120.2, 31.2), 常熟=(120.745, 31.65), 刘家行=(121.37, 31.365)).items():
    e, n = T.transform(*a)
    print(name, round((e - 352366.9) / 1.25 * S + dx), round((3465551.1 - n) / 1.25 * S + dy))
