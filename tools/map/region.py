"""Makes battles/shanghai_1937/region.json: the coast from Hangzhou Bay to the Yangtze for the opening film.
Source: Natural Earth 1:10m (public domain), geojson files in the folder given as the argument.
Coordinates are those of the battle map: 1 unit = 1.25 m, origin at its top left corner (UTM 51N 352366.9, 3465551.1)."""
import json, sys
from pyproj import Transformer
from shapely.geometry import shape, box, LineString
from shapely.ops import unary_union
D = sys.argv[1]
T = Transformer.from_crs(4326, 32651, always_xy=True)
M = 1.25
W = box(119.3, 29.6, 123.6, 32.7)


def px(lon, lat):
    e, n = T.transform(lon, lat)
    return [round((e - 352366.9) / M, 0), round((3465551.1 - n) / M, 0)]


def load(name, keep=lambda p: True):
    return [shape(f["geometry"]).buffer(0) if "Poly" in f["geometry"]["type"] else shape(f["geometry"])
            for f in json.load(open(f"{D}/{name}.json"))["features"] if f["geometry"] and keep(f["properties"])]


def rings(g):
    gs = getattr(g, "geoms", [g])
    return [[px(*c[:2]) for c in p.exterior.coords[:-1]] for p in gs if p.geom_type == "Polygon" and p.area > 2e-5]


land = unary_union([g.intersection(W) for g in load("ne_10m_land") + load("ne_10m_minor_islands") if g.intersects(W)])
lakes = unary_union([g.intersection(W) for g in load("ne_10m_lakes") if g.intersects(W)])
rivers = []
for g in load("ne_10m_rivers_lake_centerlines"):
    g = g.intersection(W)
    for l in getattr(g, "geoms", [g]):
        if l.geom_type == "LineString" and len(l.coords) > 1:
            rivers.append([px(*c[:2]) for c in l.coords])
# The Huangpu as the battle map has it: it leaves that map at (8700, 0) and (3700, 8114).
low = max((r for r in rivers if any(y < -6000 and 0 < x < 9000 for x, y in r)), key=len)
rivers.remove(low)
low = low if low[0][1] > low[-1][1] else low[::-1]
i = next(k for k, (x, y) in enumerate(low) if y < 0 and x > 5000)
rivers.append([[8700, 60]] + [[x + 1000 * (1 - min(1, -y / 5500)), y] for x, y in low[i:]])
rivers.append([q for q in low[:i] if q[0] < 0] + [[0, 6350]])                         # Suzhou Creek, to the west edge
rivers.append([[3700, 8060]] + [px(*q) for q in [(121.500, 31.205), (121.485, 31.188), (121.463, 31.170), (121.452, 31.120),
              (121.470, 31.045), (121.420, 31.005), (121.380, 30.995), (121.230, 30.975), (121.130, 30.985)]])   # upstream, simplified by hand
json.dump({"land": rings(land), "lakes": rings(lakes), "rivers": rivers}, open("battles/shanghai_1937/region.json", "w"), separators=(",", ":"))
print(len(rings(land)), sum(map(len, rings(land))), len(rings(lakes)), len(rivers))
for n, a in dict(吴淞口=(121.505, 31.395), 川沙口=(121.335, 31.475), 真如=(121.405, 31.253), 大场=(121.410, 31.293), 上海=(121.48, 31.235), 杭州=(120.16, 30.25), 杭州湾=(121.2, 30.4), 长江口=(121.9, 31.6)).items():
    print(n, px(*a))
