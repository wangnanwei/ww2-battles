"""Makes battles/dachang_1937/region.json (the coast for the opening film) from the one of the second battle: same scale,
other corner. Near the city the modern outline lies about 0.9 km too far north of the old survey, so it is let down there."""
import json

r = json.load(open("battles/luodian_1937/region.json"))


def go(p):
    x, y = p[0] - 2781, p[1] - 9804
    return [round(x), round(y + 580 * min(1, max(0, (y - 3700) / 3078)))]


out = {k: [[go(p) for p in a] for a in r[k]] for k in ("land", "lakes", "rivers")}
out["wide"] = r["wide"]
json.dump(out, open("battles/dachang_1937/region.json", "w"), separators=(",", ":"))
if __name__ == "__main__":
    for n, a in dict(吴淞=(14190, 7850), 罗店=(4240, 5644), 嘉定=(-1140, 7129), 上海市区=(13000, 17500), 大场=(8900, 13400), 长江口=(38900, -7700), 杭州湾=(-5000, 47000), 太湖=(-58000, 18800), 刘家行=(6200, 9100)).items():
        print(n, go(a))
