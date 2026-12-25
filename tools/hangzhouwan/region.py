"""Makes battles/hangzhouwan_1937/region.json (coast and rivers for the films) from the one of the third battle.
The two maps are tied together at Jiading, Dachang, Zhenru and Beixinjing; the rest differs by up to about 160 m."""
import json, os

S = [2.42387072e-01, -9.75975286e-03, 5.66117779e+03, 8.23543736e+02]


def go(p):                      # map of the third battle -> map of the fourth
    return [round(S[0] * p[0] - S[1] * p[1] + S[2]), round(S[0] * p[1] + S[1] * p[0] + S[3])]


def lu(p):                      # map of the second battle -> map of the fourth
    return go([p[0] - 2781, p[1] - 9804])


if __name__ == "__main__":
    r = json.load(open("battles/dachang_1937/region.json"))
    out = {k: [[go(p) for p in a] for a in r[k]] for k in ("land", "lakes", "rivers")}
    out["wide"] = r["wide"]
    json.dump(out, open("battles/hangzhouwan_1937/region.json", "w"), separators=(",", ":"))
